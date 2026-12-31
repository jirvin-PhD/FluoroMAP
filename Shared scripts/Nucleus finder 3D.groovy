// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Nucleus finder 3D - Image processing's nucleus finder (Seeded split.groovy's
 * regions; guidelines, *The nucleus finder*) made 3D, for a column of z planes
 * that holds many nuclei: an organoid, an embryo, a thick tissue section.
 *
 * EVERY STEP IS THE 2D ONE, with 26 neighbours for 8 and every length in xy
 * pixels: the z step enters only as s, the voxel's depth over its width, so a
 * length spans as many microns in z as in x and y, and a stack of one plane
 * gives regions' answer exactly. Nuclei stacked in z are parted
 * because every distance is in microns, not planes. The 2D finder run plane by
 * plane and joined by overlap was rejected: two nuclei stacked in z with
 * overlapping footprints would join into one tall object.
 *
 * Reached as the other helpers are: compiled into FluoroMAP-helpers.jar by
 * ship.sh, kept in ImageJ's property store (fluoromap.nucfinder3d.obj), called
 * through call() with the arguments in the system property
 * fluoromap.nucfinder3d.args (read and cleared). Every answer starts OK| or
 * ERROR|. Image IDs are ImagePlus IDs; a hidden batch-mode image is found by
 * ID from any thread. A stack is a z stack only: no channels, no frames. Its
 * calibration gives s; a stack of more than one plane must carry a voxel
 * width and depth.
 *
 * Commands (fields separated by |; a number may be a decimal or
 * String.format("%a") hex, which Double.parseDouble reads exactly):
 *   regions3d|<32-bit landscape stack id>|<16-bit out stack id>|<min voxels>|<smallest radius px>|<level>|<extent>|<split px>|<trim px>|<sigma px>|<blur px>|<open px>|<background>
 *       the nucleus finder on a z stack. The landscape is the nucleus
 *       channel's 2*sqrt stack, unblurred; the finder blurs it (a Gaussian of
 *       blur px, z blur px / s: blur3d) and opens it (a minimum then a
 *       maximum over the ball of open px, none under 0.5: rank3d), which
 *       Image processing does to the 2D landscape before regions. Then
 *       regions' steps, each in 3D (below), and every 26-connected region of
 *       at least min voxels labelled 1..K into out, in the raster order (z,
 *       y, x) of its first voxel. The background the outlines stand on is
 *       the number given, on the landscape's scale (the stack's field
 *       background, 2*sqrt of FluoroMAP.Background.Stack.Channel<N>), or with
 *       NaN the median of the opened landscape, as regions takes it
 *       (the field background is the one to use for a column
 *       crowded with nuclei, whose median is a nucleus). The smallest radius
 *       sets the dark surfaces' ball (CUT_SHARE of it), as regions takes
 *       CUT_SHARE x sqrt(min px / pi). sigma px must be above 0
 *       OK|<regions>|<threshold>|<typical radius px>|<regions the split parted>|<the extent used>
 *       as regions answers: the threshold is the local mean's average over
 *       the stack + level; the typical radius the median over the regions of
 *       each one's largest distance-map value (xy pixels); the extent the
 *       measured one with extent < 0, 0 with no candidate
 *   regions3d|...|<background>|<stages id>
 *       the same, each stage's mask also written as 0/255 into the 8-bit
 *       stack of REGION_STAGES x planes slices, the landscape's size, stage s
 *       in slices (s - 1) x planes + 1 to s x planes: the threshold with
 *       cavities filled, the extent, the trim, the split, the regions kept
 *   chain3d|<32-bit channel stack id>|<16-bit out stack id>|<background>|<blur px>|<sigma px>|<local intensity>|<seed>|<global %>|<bridging px>|<bridging floor>|<smoothing px>|<fill level>|<fill cap px>|<split px>|<min voxels>
 *       Image processing's cell mask chain (guidelines, *The cell mask
 *       chain*) run on a z column of nuclei, then a distance-map split. The channel
 *       is the nucleus channel as acquired, 32-bit; the background is on
 *       its scale (the stack's field background). Each setting is the
 *       chain's, with lengths in xy pixels as the caller makes them from
 *       the calibration: Gaussian blur px (CellPreprocess's 1.5 px), the
 *       local mean's sigma (OpenCV's from Detail size), Local intensity
 *       (CellOffset), Seed strength (CellSeedLevel, 0 off), Global
 *       intensity as stored (CellGlobalPct, 100 off), Pixel bridging's
 *       radius (round(CellCloseUm / pixel), 0 off), Min bridging brightness
 *       (CellHazeFrac, 0 off), Smoothing (CellMedianPx, 0 off), Hole fill
 *       brightness (CellFillLevel), the hole cap (CELL_FILL_UM2 in plane
 *       pixels), the split's prominence (0 off) and the smallest nucleus.
 *       Both of the chain's modes run here (the supplement, Cell
 *       thresholding two modes): fine, Detail a few um and Local intensity
 *       low, or broad, Detail the column's width (its local mean then
 *       reaches past the stack's depth in z) and Local intensity high with
 *       the seed under it.
 *       Every nucleus of at least min voxels labelled 1..K into out, in the
 *       raster order (z, y, x) of its first voxel
 *       OK|<nuclei>|<voxels the hole fill added>|<the split's seeds>|<the channel's median inside the mask>
 *   chain3d|...|<min voxels>|<stages id>
 *       the same, each stage's mask also written as 0/255 into the 8-bit
 *       stack of CHAIN_STAGES x planes slices, stage s in slices
 *       (s - 1) x planes + 1 to s x planes: the threshold, the seeded
 *       gate, Global intensity, the bridging, the smoothing, the hole
 *       fill, the nuclei kept
 *   chain3d|...|<min voxels>|<stages id or 0>|<column id or 0>|<edge>|<keep>
 *       the same, for a measurement routine's selection (Many nuclei 3D's
 *       nuclei). The column is an 8-bit stack of the channel's
 *       size, the selection's outline filled on every plane, or 0 for none.
 *       THE SELECTION-ONLY RULE: every filter runs on the whole stack, every
 *       statistic inside the column (Global intensity's range, Min bridging
 *       brightness's range, the hole fill's median). The nuclei are found
 *       over the whole stack, then clipped to the column: a nucleus the
 *       outline cuts keeps the part inside, and is dropped when that part is
 *       under min voxels, or with edge 1 (Exclude the nuclei the outline
 *       cuts). keep 1 keeps the channel's local-mean difference for the next
 *       chain3d on the same stack, blur and sigma (Smart settings' pages at
 *       other Local intensities), and the mask before the split for split3d,
 *       with its distance map once a split has measured it; keep 0 lets them
 *       go. The answer gains the nuclei the outline cut that
 *       were kept, those it cut that were left out (every one with edge 1,
 *       else those whose part inside is under min voxels), and a line per
 *       nucleus:
 *       OK|<nuclei>|<hole fill voxels>|<seeds>|<median>|<cut, kept>|<cut, left out>
 *       <label>,<first plane>,<last plane>,<1 when the outline cut it>
 *       lines joined by "\n", planes from 1
 *   split3d|<16-bit out stack id>|<split px>|<min voxels>
 *       the split alone, at another prominence, on the mask the last chain3d
 *       with keep 1 kept, clipped to its column with its edge: Smart
 *       settings' Split more and Split less pages. Answers as that chain3d,
 *       its hole fill voxels and median the kept chain's
 *   clip3d|<16-bit label stack id>|<column id or 0>|<min voxels>|<edge>
 *       labels another program found (Cellpose's, in Many nuclei 3D)
 *       given chain3d's clip, in place: those
 *       under min voxels dropped and the rest numbered 1..K in the raster
 *       order (z, y, x) of their first voxel (renumber), then clipped to the
 *       column with the edge as chain3d clips its nuclei (clipOut, the one
 *       method both run). No split and no hole fill: Cellpose builds each
 *       object from its flows and fills its holes itself. Answers as chain3d
 *       with a column, its hole fill voxels and seeds 0 and its median NaN:
 *       OK|<nuclei>|0|0|NaN|<cut, kept>|<cut, left out>
 *       <label>,<first plane>,<last plane>,<1 when the outline cut it>
 *   forget3d
 *       lets go of what keep kept                             OK|
 *   blur3d|<32-bit stack id>|<sigma px>
 *       the stack blurred in place, z sigma px / s (blur3d)   OK|
 *   rank3d|<32-bit stack id>|<radius px>|<0 minimum, 1 maximum>
 *       the stack filtered in place (rank3d)                  OK|
 *   edm3d|<8-bit 0/255 stack id>|<32-bit out stack id>
 *       the distance map of the 255 voxels into out (edmOf)   OK|<largest value>
 *   maxima3d|<32-bit distance map stack id>|<prominence>|<8-bit out stack id>
 *       its maxima at the prominence as single points, 255 in out (maxima)
 *                                                              OK|<points>
 * The last four are the finder's building blocks, each answerable alone so
 * a test can hold each to ImageJ's own on one plane.
 *
 * THE STEPS IN 3D:
 *   blur       ImageJ's GaussianBlur on each plane (sigma, accuracy 0.0002, as
 *              Process > Filters > Gaussian Blur on a 32-bit image), then
 *              blur1Direction along z on each xz plane at sigma / s
 *   rank       RankFilters' disc made a ball: its radius widened as
 *              RankFilters widens it, r2 = floor(r^2) + 1, the voxels at
 *              (dx, dy, dz) with dx^2 + dy^2 + (dz s)^2 <= r2. On a plane it
 *              is RankFilters' own disc. On a 0/255 mask (the bridging's
 *              closing, the trim's opening) the same ball by distances
 *              (within): on each plane the exact squared distance in xy
 *              pixels to the nearest voxel of the kind looked for, and a
 *              voxel reached where that distance is inside the ball's disc
 *              at some plane offset. The same voxels as the Maximum and
 *              Minimum over the ball, in a time that does not grow with the
 *              radius; where the ball's rows are not those discs (checked
 *              row by row) the rank filters run instead
 *   threshold  the voxels standing level over the landscape's local mean (the
 *              landscape blurred at sigma, z sigma / s), cavities filled: the
 *              background no 6-connected path joins to the stack's faces (its
 *              four sides, and its two ends when it has more than one plane,
 *              so a plane is filled as regions fills a field's holes). A
 *              nucleolus fills; a lumen open to a face does not
 *   outline    regions' parts (parted, 26 neighbours), each grown at the
 *              extent of its own height over the background (extend, own
 *              zones by the nearest candidate in xy pixels, z x s), the
 *              extent measured where the column's nucleus edges are steepest
 *              (steepest: the gradient with its z term over s, off the
 *              stack's faces), and the leftover rule (leftover)
 *   trim       each region opened over the ball of trim px, pieces under
 *              TRIM_DIM of its brightest piece's height dropped (trimmed)
 *   split      the dark surfaces cut (darkLines: the landscape closed over the
 *              ball of CUT_SHARE x the smallest radius; a cut piece whose box
 *              spans under the ball's width goes back, its z span counted
 *              (z1 - z0) x s), then the distance map in xy pixels, z x s
 *              (Felzenszwalb and Huttenlocher's, exact), its maxima at split
 *              px by MaximumFinder's rule (maxima), and Meyer's flood back
 *              over the uncut region; pieces under min voxels merged into the
 *              neighbour they share the most faces with
 *   size       26-connected regions of at least min voxels
 *
 * MEMORY. Like regions, every step holds whole-stack buffers: about 60 bytes
 * a voxel at the peak (the parts' sort and the distance map's doubles). A
 * column of 1000 x 1000 x 100 voxels would want about 6 GB.
 * keep 1 holds the local-mean
 * difference (4 bytes a voxel) and the mask (1), and once a split has run on
 * it, that mask's distance map and levels (8 more) until forget3d.
 *
 * @CompileStatic; no array subscripts in per-voxel or per-object loops: Groovy
 * 4 compiles a[i] to INVOKEDYNAMIC even when static (rulebook). Every per-voxel
 * loop is in a static method a slab calls: an inner class reads what it
 * captures through a groovy.lang.Reference, a cast at every read. Groovy computes
 * float arithmetic in double, so where MaximumFinder computes in float each
 * result is cast back to float, which gives Java's float result for the
 * values a distance map holds (the exact sum or product of two such floats
 * fits in a double).
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.ImageStack
import ij.Prefs
import ij.WindowManager
import ij.measure.Calibration
import ij.plugin.filter.GaussianBlur
import ij.process.FloatProcessor
import java.nio.ByteBuffer
import java.nio.DoubleBuffer
import java.nio.FloatBuffer
import java.nio.IntBuffer
import java.nio.LongBuffer
import java.nio.ShortBuffer
import java.util.Arrays
import java.util.concurrent.Callable
import java.util.concurrent.ExecutionException
import java.util.concurrent.Future
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ThreadFactory
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

@CompileStatic
class FluoroMapNucleusFinder3D {

	static final String ARGS = "fluoromap.nucfinder3d.args"
	static final int NLEV = 65536
	static final byte FG = (byte) 255
	// regions' own numbers, each the same here (Seeded split.groovy says why)
	static final double TRIM_DIM = 0.5d
	static final double CUT_DEPTH = 0.05d
	static final double CUT_SHARE = 0.5d
	static final double OUTLINE_LOW = 0.15d
	static final double OUTLINE_BIN = 0.05d
	static final int OUTLINE_MIN_PX = 30
	static final double OUTLINE_CLAMP_LO = 0.2d
	static final double OUTLINE_CLAMP_HI = 0.95d
	static final double OUTLINE_FALLBACK = 0.5d
	static final double OUTLINE_PRIOR = 2.0d
	static final int REGION_STAGES = 5
	static final double PEAK_SHARE = 1.0d / 3.0d
	static final double LEFTOVER_FIT = 0.85d
	// the cell mask chain's own numbers (Image processing: GLOBAL_SEEN_SHARE,
	// FILL_EDGE_LEVEL, FILL_HOLE_SHARE), each the same here; chain3d's stages
	static final double GLOBAL_SEEN_SHARE = 0.2d
	static final double FILL_EDGE_LEVEL = 0.3d
	static final double FILL_HOLE_SHARE = 0.5d
	static final int CHAIN_STAGES = 7
	// MaximumFinder's: half a pixel's diagonal, the most a distance map's true
	// ridge stands over a pixel's value; a diagonal step; its point flags
	static final float EDM_HALF_DIAG = 0.70710677f
	static final float SQRT2F = 1.4142135f
	static final int MF_MAXIMUM = 1
	static final int MF_LISTED = 2
	static final int MF_PROCESSED = 4
	static final int MF_MAX_AREA = 8
	static final int MF_EQUAL = 16
	static final int MF_MAX_POINT = 32
	/* The 26 neighbours in MaximumFinder's order: its eight directions on the
	 * plane (up, up-right, right, down-right, down, down-left, left, up-left),
	 * then the plane below (straight down, then the eight), then the plane
	 * above. The order decides which points a maximum's flood lists before it
	 * meets a higher one, so on a plane it must be MaximumFinder's.
	 */
	static final IntBuffer NBX = IntBuffer.wrap([0, 1, 1, 1, 0, -1, -1, -1, 0, 0, 1, 1, 1, 0, -1, -1, -1, 0, 0, 1, 1, 1, 0, -1, -1, -1] as int[])
	static final IntBuffer NBY = IntBuffer.wrap([-1, -1, 0, 1, 1, 1, 0, -1, 0, -1, -1, 0, 1, 1, 1, 0, -1, 0, -1, -1, 0, 1, 1, 1, 0, -1] as int[])
	static final IntBuffer NBZ = IntBuffer.wrap([0, 0, 0, 0, 0, 0, 0, 0, -1, -1, -1, -1, -1, -1, -1, -1, -1, 1, 1, 1, 1, 1, 1, 1, 1, 1] as int[])

	// A stack's shape: w x h x d voxels, s its voxel's depth over its width
	static final class Vol {
		final int w
		final int h
		final int d
		final int wh
		final int n
		final double s
		Vol(int w, int h, int d, double s) {
			this.w = w
			this.h = h
			this.d = d
			this.wh = w * h
			this.n = w * h * d
			this.s = s
		}
	}

	// ---------------------------------------------------------------- threads

	/* The per-voxel stages run on a fixed pool of ImageJ's thread count
	 * (Edit > Options > Memory & Threads, Prefs.getThreads()), made when first
	 * needed and made again when that count changes; its idle threads end
	 * after POOL_IDLE_S. A stage cuts its items (voxels, rows, lines or
	 * planes) into slabs, one task a slab, and waits for them all; no slab
	 * starts another stage. Every output item is written by one slab only, and
	 * what the slabs add up is a count, or a minimum or maximum taken in slab
	 * order with the first of equal values kept, as the one loop kept it. So
	 * the result is the same at any thread count. What depends on order (the
	 * labelling, the floods, the maxima's flood, the merges, each nucleus's
	 * hole fill) stays on the calling thread.
	 */
	static final int POOL_IDLE_S = 30
	static final int VOX_GRAIN = 65536
	static ThreadPoolExecutor workers = null
	static int workerCount = 0

	static abstract class Slabs {
		abstract void slab(int a, int b, int t)
	}

	static final class SlabTask implements Callable<Object> {
		final Slabs body
		final int a
		final int b
		final int t
		SlabTask(Slabs body, int a, int b, int t) {
			this.body = body
			this.a = a
			this.b = b
			this.t = t
		}
		Object call() {
			body.slab(a, b, t)
			return null
		}
	}

	static int threads() {
		int t = Prefs.getThreads()
		return t < 1 ? 1 : t
	}

	static synchronized ThreadPoolExecutor workersOf(int nt) {
		if (workers == null || workerCount != nt) {
			if (workers != null) workers.shutdown()
			ThreadPoolExecutor p = new ThreadPoolExecutor(nt, nt, (long) POOL_IDLE_S, TimeUnit.SECONDS, new LinkedBlockingQueue<Runnable>(),
				new ThreadFactory() {
					Thread newThread(Runnable r) {
						Thread th = new Thread(r, "FluoroMAP nucleus finder 3D")
						th.setDaemon(true)
						return th
					}
				})
			p.allowCoreThreadTimeOut(true)
			workers = p
			workerCount = nt
		}
		return workers
	}

	// How many slabs count items are cut into: one under grain items, else up to three a thread
	static int slabCount(int count, int grain) {
		int nt = threads()
		if (nt <= 1 || count <= grain) return 1
		long most = Math.floorDiv((long) count + (long) grain - 1L, (long) grain)
		return (int) Math.min(most, (long) (3 * nt))
	}

	// One slab of planes or so a thread: for stages whose slabs each need a plane's scratch
	static int slabsOfPlanes(int count) {
		return Math.max(1, Math.min(count, threads()))
	}

	// Rows of w voxels to a slab: VOX_GRAIN voxels or so
	static int rowGrain(Vol g) {
		return Math.max(1, Math.floorDiv(VOX_GRAIN, Math.max(g.w, 1)))
	}

	/* body over count items in ns slabs, slab t holding items
	 * [count t / ns, count (t + 1) / ns); a single slab runs on the calling
	 * thread
	 */
	static void par(int count, int ns, Slabs body) {
		if (ns <= 1 || count <= 1) {
			body.slab(0, count, 0)
			return
		}
		ThreadPoolExecutor ex = workersOf(threads())
		ArrayList<Future<Object>> fs = new ArrayList<Future<Object>>(ns)
		for (int t = 0; t < ns; t++) {
			int a = (int) Math.floorDiv((long) count * (long) t, (long) ns)
			int b = (int) Math.floorDiv((long) count * (long) (t + 1), (long) ns)
			fs.add(ex.submit(new SlabTask(body, a, b, t)))
		}
		Throwable err = null
		for (Future<Object> f : fs) {
			try {
				f.get()
			} catch (ExecutionException e) {
				if (err == null) err = e.getCause()
			}
		}
		if (err != null) throw err
	}

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP nucleus finder 3D (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.split("\\|", -1)
			if (t[0] == "nop") return "OK"
			if (t[0] == "regions3d" && (t.length == 13 || t.length == 14))
				return regions3d(id(t[1]), id(t[2]), (int) num(t[3]), num(t[4]), num(t[5]), num(t[6]), num(t[7]), num(t[8]), num(t[9]),
					num(t[10]), num(t[11]), num(t[12]), t.length == 14 ? id(t[13]) : 0)
			if (t[0] == "chain3d" && (t.length == 16 || t.length == 17))
				return chain3d(id(t[1]), id(t[2]), num(t[3]), num(t[4]), num(t[5]), num(t[6]), num(t[7]), num(t[8]), num(t[9]),
					num(t[10]), num(t[11]), num(t[12]), num(t[13]), num(t[14]), (int) num(t[15]), t.length == 17 ? id(t[16]) : 0,
					0, 0, false, false)
			if (t[0] == "chain3d" && t.length == 20)
				return chain3d(id(t[1]), id(t[2]), num(t[3]), num(t[4]), num(t[5]), num(t[6]), num(t[7]), num(t[8]), num(t[9]),
					num(t[10]), num(t[11]), num(t[12]), num(t[13]), num(t[14]), (int) num(t[15]), id(t[16]),
					id(t[17]), (int) num(t[18]), num(t[19]) != 0.0d, true)
			if (t[0] == "split3d" && t.length == 4) return split3d(id(t[1]), num(t[2]), (int) num(t[3]))
			if (t[0] == "clip3d" && t.length == 5) return clip3d(id(t[1]), id(t[2]), (int) num(t[3]), num(t[4]) != 0.0d ? 1 : 0)
			if (t[0] == "forget3d" && t.length == 1) { forget(); return "OK|" }
			if (t[0] == "blur3d" && t.length == 3) return blurCmd(id(t[1]), num(t[2]))
			if (t[0] == "rank3d" && t.length == 4) return rankCmd(id(t[1]), num(t[2]), num(t[3]) != 0.0d)
			if (t[0] == "edm3d" && t.length == 3) return edmCmd(id(t[1]), id(t[2]))
			if (t[0] == "maxima3d" && t.length == 4) return maximaCmd(id(t[1]), num(t[2]), id(t[3]))
			return "ERROR|unknown command [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	static int id(String s) { return (int) Double.parseDouble(s.trim()) }
	static double num(String s) { return Double.parseDouble(s.trim()) }

	static ImagePlus img(int id, String what) {
		ImagePlus imp = WindowManager.getImage(id)
		if (imp == null) throw new IllegalArgumentException("no image with ID " + id + " (" + what + ")")
		return imp
	}

	// A z stack's shape; s from its calibration, 1 on one plane
	static Vol volOf(ImagePlus imp) {
		if (imp.getNChannels() > 1 || imp.getNFrames() > 1)
			throw new IllegalArgumentException(imp.getTitle() + " has channels or frames: the finder reads one z stack")
		int d = imp.getStackSize()
		double s = 1.0d
		if (d > 1) {
			Calibration c = imp.getCalibration()
			if (!(c.pixelWidth > 0.0d) || !(c.pixelDepth > 0.0d))
				throw new IllegalArgumentException(imp.getTitle() + " carries no voxel width and depth")
			s = c.pixelDepth / c.pixelWidth
		}
		return new Vol(imp.getWidth(), imp.getHeight(), d, s)
	}

	// Whether imp has g's shape and the bit depth asked
	static boolean sameShape(ImagePlus imp, Vol g, int depth) {
		return imp.getBitDepth() == depth && imp.getWidth() == g.w && imp.getHeight() == g.h && imp.getStackSize() == g.d
	}

	// A 32-bit stack's voxels, copied
	static FloatBuffer floatsIn(ImagePlus imp, Vol g, String what) {
		if (imp.getBitDepth() != 32) throw new IllegalArgumentException(what + " " + imp.getTitle() + " is not 32-bit")
		ImageStack st = imp.getStack()
		FloatBuffer V = FloatBuffer.allocate(g.n)
		float[] a = V.array()
		for (int z = 0; z < g.d; z++) System.arraycopy(st.getPixels(z + 1), 0, a, z * g.wh, g.wh)
		return V
	}

	static void floatsOut(FloatBuffer V, ImagePlus imp, Vol g) {
		ImageStack st = imp.getStack()
		float[] a = V.array()
		for (int z = 0; z < g.d; z++) System.arraycopy(a, z * g.wh, st.getPixels(z + 1), 0, g.wh)
	}

	// An 8-bit stack as a 0/255 mask (anything over 0 is 255), copied
	static ByteBuffer maskIn(ImagePlus imp, Vol g) {
		ImageStack st = imp.getStack()
		ByteBuffer M = ByteBuffer.allocate(g.n)
		for (int z = 0; z < g.d; z++) {
			ByteBuffer P = ByteBuffer.wrap((byte[]) st.getPixels(z + 1))
			int o = z * g.wh
			for (int i = 0; i < g.wh; i++) M.put(o + i, P.get(i) != (byte) 0 ? FG : (byte) 0)
		}
		return M
	}

	static void bytesOut(ByteBuffer M, ImagePlus imp, Vol g) {
		ImageStack st = imp.getStack()
		byte[] a = M.array()
		for (int z = 0; z < g.d; z++) System.arraycopy(a, z * g.wh, st.getPixels(z + 1), 0, g.wh)
	}

	// ---------------------------------------------------------------- regions3d

	String regions3d(int lid, int oid, int minVox, double minRadPx, double level, double extent, double splitPx, double trimPx, double sigmaPx,
			double blurPx, double openPx, double bgGiven, int sid) {
		if (!(sigmaPx > 0.0d)) return "ERROR|the local mean's sigma must be above 0, not " + sigmaPx
		ImagePlus limp = img(lid, "nuclear landscape")
		Vol g = volOf(limp)
		int n = g.n
		FloatBuffer V = floatsIn(limp, g, "the nuclear landscape")
		ImagePlus oimp = img(oid, "nucleus regions")
		if (!sameShape(oimp, g, 16)) return "ERROR|the nucleus region stack must be 16-bit and the landscape's size"
		ImagePlus simp = null
		if (sid != 0) {
			simp = img(sid, "nucleus stages")
			if (simp.getBitDepth() != 8 || simp.getWidth() != g.w || simp.getHeight() != g.h || simp.getStackSize() != REGION_STAGES * g.d)
				return "ERROR|the nucleus stages must be 8-bit, the landscape's size, " + REGION_STAGES + " x its planes slices"
		}
		// the landscape blurred and opened, as Image processing makes the 2D one (SpNucLandscape)
		if (blurPx > 0.0d) blur3d(V, g, blurPx, blurPx / g.s)
		if (openPx >= 0.5d) V = rank3d(rank3d(V, g, openPx, false), g, openPx, true)
		double lo = Double.POSITIVE_INFINITY, hi = Double.NEGATIVE_INFINITY
		int m = 0
		for (int i = 0; i < n; i++) {
			float f = V.get(i)
			if (Float.isNaN(f) || Float.isInfinite(f)) continue
			if (f < lo) lo = f
			if (f > hi) hi = f
			m++
		}
		clearLabels(oimp, g)
		if (!(hi > lo)) return "OK|0|0|0|0"
		// the background: the one given, or the median of every finite value
		double bg = bgGiven
		if (Double.isNaN(bg)) {
			FloatBuffer S = FloatBuffer.allocate(m)
			int j = 0
			for (int i = 0; i < n; i++) {
				float f = V.get(i)
				if (!Float.isNaN(f) && !Float.isInfinite(f)) { S.put(j, f); j++ }
			}
			bg = (double) median(S, m)
		}
		// the local threshold: level over the landscape's Gaussian local mean
		ByteBuffer M = ByteBuffer.allocate(n)
		FloatBuffer L = FloatBuffer.allocate(n)
		System.arraycopy(V.array(), 0, L.array(), 0, n)
		blur3d(L, g, sigmaPx, sigmaPx / g.s)
		double lsum = 0.0d
		int ln = 0
		for (int i = 0; i < n; i++) {
			float f = V.get(i)
			float lm = L.get(i)
			// the difference as a float, as ImageJ's Subtract leaves it
			float dd = (float) ((double) f - (double) lm)
			M.put(i, (!Float.isNaN(f) && (double) dd >= level) ? FG : (byte) 0)
			if (!Float.isNaN(lm)) { lsum += (double) lm; ln++ }
		}
		L = null
		double thr = (ln > 0 ? lsum / (double) ln : bg) + level
		M = filled(M, g)
		if (simp != null) stageOut(simp, 1, M, g)
		IntBuffer C = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int k = labelComponents(M, C, q, g)
		if (extent < 0.0d) extent = k > 0 ? steepest(V, C, k, g, bg, minVox) : 0.0d
		double used = k > 0 ? extent : 0.0d
		if (extent > 0.0d && k > 0) {
			// each nucleus outlined at its own height (regions says why)
			ByteBuffer T = M
			IntBuffer P = IntBuffer.allocate(n)
			int np = parted(V, T, g, PEAK_SHARE * level, P)
			M = extend(V, P, np, g, bg, extent)
			P = null
			M = leftover(V, T, M, g, bg, extent, minVox, trimPx)
			C = IntBuffer.allocate(n)
			k = labelComponents(M, C, q, g)
		}
		if (simp != null) stageOut(simp, 2, M, g)
		if (trimPx >= 0.5d && k > 0) {
			M = trimmed(M, C, k, V, g, bg, trimPx)
			C = IntBuffer.allocate(n)
			k = labelComponents(M, C, q, g)
		}
		if (simp != null) stageOut(simp, 3, M, g)
		IntBuffer pre = null
		int kPre = 0
		if (splitPx > 0.0d && k > 0) {
			pre = C
			kPre = k
			M = shapeSplit(M, C, k, V, g, bg, splitPx, minVox, CUT_SHARE * minRadPx)
			C = IntBuffer.allocate(n)
			k = labelComponents(M, C, q, g)
		}
		if (simp != null) stageOut(simp, 4, M, g)
		IntBuffer vol = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) { int c = C.get(i); if (c > 0) vol.put(c, vol.get(c) + 1) }
		IntBuffer relab = IntBuffer.allocate(k + 1)
		int kept = 0
		for (int c = 1; c <= k; c++) {
			if (vol.get(c) >= minVox) { kept++; relab.put(c, kept) }
		}
		if (kept > 65535) return "ERROR|more than 65535 nucleus regions"
		IntBuffer O = IntBuffer.allocate(n)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c > 0) O.put(i, relab.get(c))
		}
		ImageStack ost = oimp.getStack()
		for (int z = 0; z < g.d; z++) {
			ShortBuffer S = ShortBuffer.wrap((short[]) ost.getPixels(z + 1))
			int o = z * g.wh
			for (int i = 0; i < g.wh; i++) S.put(i, (short) O.get(o + i))
		}
		oimp.updateAndDraw()
		ByteBuffer K = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) if (O.get(i) > 0) K.put(i, FG)
		if (simp != null) {
			stageOut(simp, REGION_STAGES, K, g)
			simp.updateAndDraw()
		}
		// the typical radius: the median over the regions of each one's largest distance-map value
		double rad = 0.0d
		if (kept > 0) {
			FloatBuffer E = edmOf(K, g)
			FloatBuffer mx = FloatBuffer.allocate(kept + 1)
			for (int i = 0; i < n; i++) {
				int v = O.get(i)
				if (v > 0 && E.get(i) > mx.get(v)) mx.put(v, E.get(i))
			}
			FloatBuffer R = FloatBuffer.allocate(kept)
			for (int v = 1; v <= kept; v++) R.put(v - 1, mx.get(v))
			rad = (double) median(R, kept)
		}
		// the regions the split parted: those holding two or more of the kept
		int parted = 0
		if (pre != null && kept > 0) {
			IntBuffer from = IntBuffer.allocate(kept + 1)
			IntBuffer pieces = IntBuffer.allocate(kPre + 1)
			for (int i = 0; i < n; i++) {
				int v = O.get(i)
				if (v == 0 || from.get(v) != 0) continue
				int p = pre.get(i)
				from.put(v, p)
				if (p > 0) pieces.put(p, pieces.get(p) + 1)
			}
			for (int p = 1; p <= kPre; p++) if (pieces.get(p) > 1) parted++
		}
		return "OK|" + kept + "|" + String.format("%a", thr) + "|" + String.format("%a", rad) + "|" + parted +
			"|" + String.format("%a", used)
	}

	// ---------------------------------------------------------------- chain3d

	/* The cell mask chain on a z column (the command's notes above), each 2D
	 * step made 3D with 26 neighbours for 8 and every length in xy pixels, z
	 * x s: the blur and the local mean as blur3d; the seeded gate and Global
	 * intensity's pieces 26-connected; the bridging a Maximum then a Minimum
	 * over rank3d's ball (closedMask, by distances); the smoothing the median
	 * of the 0/255 mask over the same ball (majority); the hole fill plane by
	 * plane, as on a field, so a
	 * nucleus's hollow middle at its own height is judged against the field
	 * background as Image processing judges a cell's. Then the split.
	 */
	/* What keep 1 keeps (chain3d's notes): the local-mean difference, for the
	 * channel stack, blur and sigma it was made from, and the mask before the
	 * split with its column, edge, hole fill voxels and median, for split3d,
	 * with what every split of that mask shares (SplitKeep). The instance
	 * lives in ImageJ's property store, so these outlast a call.
	 */
	FloatBuffer cacheD = null
	int cacheRid = 0
	double cacheBlur = Double.NaN
	double cacheSigma = Double.NaN
	int cacheW = 0
	int cacheH = 0
	int cacheDepth = 0
	ByteBuffer keptM = null
	ByteBuffer keptCol = null
	Vol keptG = null
	int keptEdge = 0
	int keptAdded = 0
	double keptMed = Double.NaN
	SplitKeep keptSplit = null

	/* What every split of one mask shares, only the prominence changing
	 * between Smart settings' Split more and Split less pages: the mask's
	 * distance map and the flood's levels over it, each made by the first
	 * split that needs it. Let go with the mask.
	 */
	static final class SplitKeep {
		FloatBuffer E = null
		IntBuffer alt = null
	}

	void forget() {
		cacheD = null
		cacheRid = 0
		keptM = null
		keptCol = null
		keptG = null
		keptSplit = null
	}

	String chain3d(int rid, int oid, double bgRaw, double blurPx, double sigmaPx, double offset, double seed, double globalPct, double closePx,
			double haze, double smoothPx, double fillLevel, double fillCapPx, double splitPx, int minVox, int sid,
			int cid, int edge, boolean keep, boolean routine) {
		if (!(sigmaPx > 0.0d)) return "ERROR|the local mean's sigma must be above 0, not " + sigmaPx
		ImagePlus rimp = img(rid, "nucleus channel")
		Vol g = volOf(rimp)
		int n = g.n
		ImagePlus oimp = img(oid, "nucleus labels")
		if (!sameShape(oimp, g, 16)) return "ERROR|the nucleus label stack must be 16-bit and the channel's size"
		ImagePlus simp = null
		if (sid != 0) {
			simp = img(sid, "chain stages")
			if (simp.getBitDepth() != 8 || simp.getWidth() != g.w || simp.getHeight() != g.h || simp.getStackSize() != CHAIN_STAGES * g.d)
				return "ERROR|the chain stages must be 8-bit, the channel's size, " + CHAIN_STAGES + " x its planes slices"
		}
		ByteBuffer COL = null
		if (cid != 0) {
			ImagePlus cimp = img(cid, "selection column")
			if (!sameShape(cimp, g, 8)) return "ERROR|the selection column must be 8-bit and the channel's size"
			COL = maskIn(cimp, g)
		}
		boolean hit = keep && cacheD != null && cacheRid == rid && cacheBlur == blurPx && cacheSigma == sigmaPx &&
			cacheW == g.w && cacheH == g.h && cacheDepth == g.d
		// what an earlier column kept is let go before this one's buffers are made
		keptM = null
		keptCol = null
		keptG = null
		keptSplit = null
		if (!hit) cacheD = null
		FloatBuffer R = floatsIn(rimp, g, "the nucleus channel")
		clearLabels(oimp, g)
		// CellPreprocess: Square Root (0 at or under 0), then x 2, each a float as ImageJ leaves it
		FloatBuffer P = FloatBuffer.allocate(n)
		sqrtTwice(R, P, n)
		// the blur, the local mean, the difference, Local intensity
		FloatBuffer D
		if (hit) {
			D = cacheD
		} else {
			D = FloatBuffer.allocate(n)
			System.arraycopy(P.array(), 0, D.array(), 0, n)
			if (blurPx > 0.0d) blur3d(D, g, blurPx, blurPx / g.s)
			FloatBuffer LM = FloatBuffer.allocate(n)
			System.arraycopy(D.array(), 0, LM.array(), 0, n)
			blur3d(LM, g, sigmaPx, sigmaPx / g.s)
			lessMean(D, LM, n)
			LM = null
			if (keep) {
				cacheD = D
				cacheRid = rid
				cacheBlur = blurPx
				cacheSigma = sigmaPx
				cacheW = g.w
				cacheH = g.h
				cacheDepth = g.d
			}
		}
		ByteBuffer M = ByteBuffer.allocate(n)
		atLeast(D, offset, M, n)
		if (simp != null) stageOut(simp, 1, M, g)
		IntBuffer C = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		// the seeded gate: a component stays when one voxel of it reaches the seed
		if (seed > 0.0d) {
			int k = labelComponents(M, C, q, g)
			FloatBuffer top = FloatBuffer.allocate(k + 1)
			for (int c = 0; c <= k; c++) top.put(c, Float.NEGATIVE_INFINITY)
			for (int i = 0; i < n; i++) {
				int c = C.get(i)
				if (c > 0 && D.get(i) > top.get(c)) top.put(c, D.get(i))
			}
			seedGate(M, C, top, seed, n)
		}
		D = null
		if (simp != null) stageOut(simp, 2, M, g)
		// Global intensity: the channel over globalPct of its range, each 26-connected
		// piece kept when GLOBAL_SEEN_SHARE of it is in the mask or at the top
		if (globalPct < 100.0d) {
			DoubleBuffer lh = rangeIn(R, COL, n)
			double lo = lh.get(0), hi = lh.get(1)
			double sub = subMaxIn(R, COL, n, hi)
			double cut = sub <= lo ? hi : Math.max(sub - (100.0d - globalPct) / 100.0d * (sub - lo), lo + (sub - lo) / 1000.0d)
			ByteBuffer G = ByteBuffer.allocate(n)
			// a column of one value, or with no number in it, has no range, so adds nothing
			boolean any = lo < hi && atLeast(R, cut, G, n)
			if (any) {
				Arrays.fill(C.array(), 0)
				int k = labelComponents(G, C, q, g)
				IntBuffer cnt = IntBuffer.allocate(k + 1)
				IntBuffer seen = IntBuffer.allocate(k + 1)
				for (int i = 0; i < n; i++) {
					int c = C.get(i)
					if (c == 0) continue
					cnt.put(c, cnt.get(c) + 1)
					if (M.get(i) == FG || (double) R.get(i) == hi) seen.put(c, seen.get(c) + 1)
				}
				globalKeep(M, C, cnt, seen, n)
			}
		}
		if (simp != null) stageOut(simp, 3, M, g)
		// the bridging: a Maximum then a Minimum over the ball (closedMask), ORed back,
		// its additions kept only where the preprocessed channel stands over the floor
		if (closePx >= 0.5d) {
			ByteBuffer CL = closedMask(M, g, closePx)
			double hz = Double.NEGATIVE_INFINITY
			if (haze > 0.0d) {
				DoubleBuffer plh = rangeIn(P, COL, n)
				double plo = plh.get(0), phi = plh.get(1)
				double ptop = subMaxIn(P, COL, n, phi)
				hz = plo + haze * (ptop - plo)
				if (hz <= plo) hz = plo + (phi - plo) / 1000.0d
				// a column with no number in it has no range, so the bridging adds nothing
				if (!(plo <= phi)) hz = Double.POSITIVE_INFINITY
			}
			bridgeAdds(M, CL, P, haze > 0.0d, hz, n)
		}
		P = null
		if (simp != null) stageOut(simp, 4, M, g)
		if (smoothPx >= 0.5d) M = majority(M, g, smoothPx)
		if (simp != null) stageOut(simp, 5, M, g)
		// the bounded hole fill, judged against the background and the channel's median inside the mask
		// (and inside the column, when there is one)
		int added = 0
		double med = Double.NaN
		DoubleBuffer mm = maskMedian(R, M, COL, n)
		int m = (int) mm.get(0)
		if (m > 0) {
			med = mm.get(1)
			// With no background read nothing is filled. Asked by name: under
			// @CompileStatic "med > NaN" is true, unlike Java
			if (!Double.isNaN(bgRaw) && med > bgRaw) {
				double cutE = bgRaw + fillLevel * (med - bgRaw)
				double cutO = bgRaw + Math.max(FILL_EDGE_LEVEL, fillLevel) * (med - bgRaw)
				added = fillPlanes(M, R, g, cutE, cutO, fillCapPx)
			}
		}
		if (simp != null) stageOut(simp, 6, M, g)
		C = null
		q = null
		R = null
		SplitKeep sk = null
		if (keep) {
			keptM = M
			keptCol = COL
			keptG = g
			keptEdge = edge
			keptAdded = added
			keptMed = med
			sk = new SplitKeep()
			keptSplit = sk
		}
		return labelsOut(M, g, splitPx, minVox, COL, edge, oimp, simp, added, med, routine, sk)
	}

	/* split3d: the kept mask split again at splitPx, into oid */
	String split3d(int oid, double splitPx, int minVox) {
		if (keptM == null || keptG == null) return "ERROR|no mask is kept: run chain3d with keep 1 first"
		Vol g = keptG
		ImagePlus oimp = img(oid, "nucleus labels")
		if (!sameShape(oimp, g, 16)) return "ERROR|the nucleus label stack must be 16-bit and the kept mask's size"
		clearLabels(oimp, g)
		if (keptSplit == null) keptSplit = new SplitKeep()
		return labelsOut(keptM, g, splitPx, minVox, keptCol, keptEdge, oimp, null, keptAdded, keptMed, true, keptSplit)
	}

	/* The split and the labels, chain3d's and split3d's: the split (chainSplit),
	 * the pieces under min voxels dropped, the rest numbered by first voxel,
	 * each nucleus's holes filled plane by plane, then the clip and the
	 * answer (clipOut). M is read, never written, so split3d can reuse it,
	 * and sk (null for none) keeps what every split of M shares.
	 */
	static String labelsOut(ByteBuffer M, Vol g, double splitPx, int minVox, ByteBuffer COL, int edge, ImagePlus oimp, ImagePlus simp,
			int added, double med, boolean routine, SplitKeep sk) {
		int n = g.n
		IntBuffer L = IntBuffer.allocate(n)
		IntBuffer C = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int seeds = chainSplit(M, C, q, g, splitPx, minVox, L, sk)
		C = null
		q = null
		IntBuffer relab = renumber(L, n, minVox)
		int kept = relab.get(0)
		if (kept > 65535) return "ERROR|more than 65535 nuclei"
		fillObjectHoles(L, kept, g)
		return clipOut(L, g, kept, minVox, COL, edge, oimp, simp, added, seeds, med, routine)
	}

	/* clip3d: the labels in lid (another program's, numbered as it numbers
	 * them) renumbered by first voxel with those under min voxels dropped,
	 * then clipped to the column (0 for none) and answered as chain3d's
	 * (clipOut), back into lid
	 */
	String clip3d(int lid, int cid, int minVox, int edge) {
		ImagePlus limp = img(lid, "nucleus labels")
		if (limp.getBitDepth() != 16) return "ERROR|the nucleus label stack must be 16-bit"
		Vol g = volOf(limp)
		ByteBuffer COL = null
		if (cid != 0) {
			ImagePlus cimp = img(cid, "selection column")
			if (!sameShape(cimp, g, 8)) return "ERROR|the selection column must be 8-bit and the labels' size"
			COL = maskIn(cimp, g)
		}
		IntBuffer L = labelsIn(limp, g)
		IntBuffer relab = renumber(L, g.n, minVox)
		return clipOut(L, g, relab.get(0), minVox, COL, edge, limp, null, 0, 0, Double.NaN, true)
	}

	/* THE CLIP AND THE ANSWER, chain3d's, split3d's and clip3d's: with a column,
	 * each of L's nuclei (1..kept) clipped to it: one with a voxel outside it
	 * is cut, keeps its part inside, and is dropped with edge 1; a part inside
	 * under min voxels is dropped; the rest numbered again by first voxel.
	 * Into oimp (and the stages' last). One method for all three, so the clip
	 * of Cellpose's nuclei is the finder's own
	 */
	static String clipOut(IntBuffer L, Vol g, int kept, int minVox, ByteBuffer COL, int edge, ImagePlus oimp, ImagePlus simp,
			int added, int seeds, double med, boolean routine) {
		int n = g.n
		ByteBuffer cut = ByteBuffer.allocate(kept + 1)
		int leftOut = 0
		if (COL != null && kept > 0) {
			ByteBuffer was = ByteBuffer.allocate(kept + 1)
			IntBuffer inside = IntBuffer.allocate(kept + 1)
			for (int i = 0; i < n; i++) {
				int a = L.get(i)
				if (a == 0) continue
				if (COL.get(i) != FG) { was.put(a, (byte) 1); L.put(i, 0) }
				else inside.put(a, inside.get(a) + 1)
			}
			// a nucleus the outline cut that is left out: every one with edge 1, else its part inside under the smallest nucleus
			for (int a = 1; a <= kept; a++) {
				if (was.get(a) != (byte) 1 || inside.get(a) == 0) continue
				if (edge == 1 || inside.get(a) < minVox) leftOut++
			}
			if (edge == 1) {
				for (int i = 0; i < n; i++) {
					int a = L.get(i)
					if (a > 0 && was.get(a) == (byte) 1) L.put(i, 0)
				}
			}
			IntBuffer again = renumber(L, n, minVox)
			int top = again.limit() - 1
			kept = again.get(0)
			cut = ByteBuffer.allocate(kept + 1)
			for (int a = 1; a <= top; a++) {
				int b = again.get(a)
				if (b > 0) cut.put(b, was.get(a))
			}
		}
		labelsToStack(L, oimp, g)
		oimp.updateAndDraw()
		if (simp != null) {
			stageOut(simp, CHAIN_STAGES, maskOfLabels(L, n), g)
			simp.updateAndDraw()
		}
		String head = "OK|" + kept + "|" + added + "|" + seeds + "|" + String.format("%a", med)
		if (!routine) return head
		// each nucleus's first and last plane, and whether the outline cut it
		IntBuffer z0 = IntBuffer.allocate(kept + 1), z1 = IntBuffer.allocate(kept + 1)
		for (int a = 1; a <= kept; a++) { z0.put(a, g.d); z1.put(a, -1) }
		for (int i = 0; i < n; i++) {
			int a = L.get(i)
			if (a == 0) continue
			int z = Math.floorDiv(i, g.wh)
			if (z < z0.get(a)) z0.put(a, z)
			if (z > z1.get(a)) z1.put(a, z)
		}
		int cutN = 0
		StringBuilder sb = new StringBuilder()
		for (int a = 1; a <= kept; a++) {
			int c = cut.get(a) == (byte) 1 ? 1 : 0
			cutN += c
			sb.append("\n").append(a).append(",").append(z0.get(a) + 1).append(",").append(z1.get(a) + 1).append(",").append(c)
		}
		return head + "|" + cutN + "|" + leftOut + sb.toString()
	}

	/* L's labels under minVox voxels dropped and the rest numbered 1..K in
	 * the raster order of each one's first voxel, in place. Returns the map,
	 * old label to new (0 dropped), its slot 0 holding K.
	 */
	static IntBuffer renumber(IntBuffer L, int n, int minVox) {
		int top = 0
		for (int i = 0; i < n; i++) { int a = L.get(i); if (a > top) top = a }
		IntBuffer vol = IntBuffer.allocate(top + 1)
		for (int i = 0; i < n; i++) { int a = L.get(i); if (a > 0) vol.put(a, vol.get(a) + 1) }
		IntBuffer relab = IntBuffer.allocate(top + 1)
		int kept = 0
		for (int i = 0; i < n; i++) {
			int a = L.get(i)
			if (a <= 0) continue
			if (vol.get(a) < minVox) { L.put(i, 0); continue }
			if (relab.get(a) == 0) { kept++; relab.put(a, kept) }
			L.put(i, relab.get(a))
		}
		relab.put(0, kept)
		return relab
	}

	// ---------------------------------------------------------------- chain3d's voxel passes

	// CellPreprocess on R into P: Square Root (0 at or under 0), then x 2, each a float as ImageJ leaves it
	static void sqrtTwice(FloatBuffer R, FloatBuffer P, int n) {
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { sqrtTwiceSlab(R, P, a, b) }
		})
	}

	static void sqrtTwiceSlab(FloatBuffer R, FloatBuffer P, int i0, int i1) {
		for (int i = i0; i < i1; i++) {
			float r = R.get(i)
			float sq = Float.isNaN(r) ? Float.NaN : (r > 0.0f ? (float) Math.sqrt((double) r) : 0.0f)
			P.put(i, (float) ((double) sq * 2.0d))
		}
	}

	// D less its local mean LM, in place, each a float
	static void lessMean(FloatBuffer D, FloatBuffer LM, int n) {
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { lessMeanSlab(D, LM, a, b) }
		})
	}

	static void lessMeanSlab(FloatBuffer D, FloatBuffer LM, int i0, int i1) {
		for (int i = i0; i < i1; i++) D.put(i, (float) ((double) D.get(i) - (double) LM.get(i)))
	}

	// 255 into M where V is at or over cut (M's other voxels untouched); whether any is
	static boolean atLeast(FloatBuffer V, double cut, ByteBuffer M, int n) {
		int ns = slabCount(n, VOX_GRAIN)
		ByteBuffer any = ByteBuffer.allocate(ns)
		par(n, ns, new Slabs() {
			void slab(int a, int b, int t) { if (atLeastSlab(V, cut, M, a, b)) any.put(t, (byte) 1) }
		})
		for (int t = 0; t < ns; t++) if (any.get(t) != (byte) 0) return true
		return false
	}

	static boolean atLeastSlab(FloatBuffer V, double cut, ByteBuffer M, int i0, int i1) {
		boolean any = false
		for (int i = i0; i < i1; i++) {
			if ((double) V.get(i) >= cut) {
				M.put(i, FG)
				any = true
			}
		}
		return any
	}

	// The seeded gate's cut: a component whose top (labels in C) is under the seed leaves M
	static void seedGate(ByteBuffer M, IntBuffer C, FloatBuffer top, double seed, int n) {
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { seedGateSlab(M, C, top, seed, a, b) }
		})
	}

	static void seedGateSlab(ByteBuffer M, IntBuffer C, FloatBuffer top, double seed, int i0, int i1) {
		for (int i = i0; i < i1; i++) {
			int c = C.get(i)
			if (c > 0 && !((double) top.get(c) >= seed)) M.put(i, (byte) 0)
		}
	}

	// Global intensity's pieces (labels in C) with GLOBAL_SEEN_SHARE of them seen, into M
	static void globalKeep(ByteBuffer M, IntBuffer C, IntBuffer cnt, IntBuffer seen, int n) {
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { globalKeepSlab(M, C, cnt, seen, a, b) }
		})
	}

	static void globalKeepSlab(ByteBuffer M, IntBuffer C, IntBuffer cnt, IntBuffer seen, int i0, int i1) {
		for (int i = i0; i < i1; i++) {
			int c = C.get(i)
			if (c > 0 && (double) seen.get(c) >= GLOBAL_SEEN_SHARE * (double) cnt.get(c)) M.put(i, FG)
		}
	}

	// The bridging's additions into M: the closing's voxels (CL 255) not in M, where P stands at or over hz (with haze)
	static void bridgeAdds(ByteBuffer M, ByteBuffer CL, FloatBuffer P, boolean haze, double hz, int n) {
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { bridgeAddsSlab(M, CL, P, haze, hz, a, b) }
		})
	}

	static void bridgeAddsSlab(ByteBuffer M, ByteBuffer CL, FloatBuffer P, boolean haze, double hz, int i0, int i1) {
		for (int i = i0; i < i1; i++) {
			if (M.get(i) == FG || CL.get(i) != FG) continue
			if (haze && !((double) P.get(i) >= hz)) continue
			M.put(i, FG)
		}
	}

	/* The least and the largest value of V that is not NaN inside the column
	 * K (every voxel with none): +infinity and -infinity when there is none
	 */
	static DoubleBuffer rangeIn(FloatBuffer V, ByteBuffer K, int n) {
		int ns = slabCount(n, VOX_GRAIN)
		DoubleBuffer part = DoubleBuffer.allocate(2 * ns)
		par(n, ns, new Slabs() {
			void slab(int a, int b, int t) { rangeSlab(V, K, part, t, a, b) }
		})
		double lo = Double.POSITIVE_INFINITY, hi = Double.NEGATIVE_INFINITY
		for (int t = 0; t < ns; t++) {
			if (part.get(2 * t) < lo) lo = part.get(2 * t)
			if (part.get(2 * t + 1) > hi) hi = part.get(2 * t + 1)
		}
		DoubleBuffer out = DoubleBuffer.allocate(2)
		out.put(0, lo)
		out.put(1, hi)
		return out
	}

	static void rangeSlab(FloatBuffer V, ByteBuffer K, DoubleBuffer part, int t, int i0, int i1) {
		double lo = Double.POSITIVE_INFINITY, hi = Double.NEGATIVE_INFINITY
		for (int i = i0; i < i1; i++) {
			float f = V.get(i)
			if (Float.isNaN(f)) continue
			if (K != null && K.get(i) != FG) continue
			if ((double) f < lo) lo = (double) f
			if ((double) f > hi) hi = (double) f
		}
		part.put(2 * t, lo)
		part.put(2 * t + 1, hi)
	}

	// The largest finite value under top inside the column K (every voxel with none), as subMax
	static double subMaxIn(FloatBuffer V, ByteBuffer K, int n, double top) {
		int ns = slabCount(n, VOX_GRAIN)
		DoubleBuffer part = DoubleBuffer.allocate(ns)
		par(n, ns, new Slabs() {
			void slab(int a, int b, int t) { part.put(t, subMaxSlab(V, K, top, a, b)) }
		})
		double sub = Double.NEGATIVE_INFINITY
		for (int t = 0; t < ns; t++) if (part.get(t) > sub) sub = part.get(t)
		return sub == Double.NEGATIVE_INFINITY ? top : sub
	}

	// The largest finite value under top (CellSubMax: the top itself when none is)
	static double subMax(FloatBuffer V, int n, double top) {
		return subMaxIn(V, null, n, top)
	}

	static double subMaxSlab(FloatBuffer V, ByteBuffer K, double top, int i0, int i1) {
		double sub = Double.NEGATIVE_INFINITY
		for (int i = i0; i < i1; i++) {
			if (K != null && K.get(i) != FG) continue
			float f = V.get(i)
			if (Float.isNaN(f)) continue
			if ((double) f < top && (double) f > sub) sub = (double) f
		}
		return sub
	}

	/* The median of R over the voxels of M (255) that are not NaN, inside
	 * the column COL when there is one, as median() takes it from them
	 * sorted: [their count, the median] (NaN with none). By selection, not a
	 * sort: each value's bits made a key that orders as Arrays.sort orders
	 * floats (-0 before 0), the k-th found from a count of the keys' top 16
	 * bits, then of the bottom 16 within its bin.
	 */
	static DoubleBuffer maskMedian(FloatBuffer R, ByteBuffer M, ByteBuffer COL, int n) {
		int ns = Math.min(slabCount(n, VOX_GRAIN), threads())
		IntBuffer hist = keyCounts(R, M, COL, n, -1, ns)
		long m = 0L
		for (int b = 0; b < 65536; b++) m += (long) hist.get(b)
		DoubleBuffer out = DoubleBuffer.allocate(2)
		out.put(0, (double) m)
		out.put(1, Double.NaN)
		if (m == 0L) return out
		int mi = (int) m
		int k1 = Math.floorDiv(mi, 2)
		float hiV = kthValue(R, M, COL, n, hist, k1, ns)
		if ((mi & 1) == 1) {
			out.put(1, (double) hiV)
		} else {
			float loV = kthValue(R, M, COL, n, hist, k1 - 1, ns)
			out.put(1, (double) (float) (0.5d * ((double) loV + (double) hiV)))
		}
		return out
	}

	// The k-th smallest (from 0) of maskMedian's values, from the count of their keys' top 16 bits
	static float kthValue(FloatBuffer R, ByteBuffer M, ByteBuffer COL, int n, IntBuffer hist, int k, int ns) {
		int cum = 0, bin = 0
		while (bin < 65535 && k >= cum + hist.get(bin)) {
			cum += hist.get(bin)
			bin++
		}
		IntBuffer low = keyCounts(R, M, COL, n, bin, ns)
		int r = k - cum, c2 = 0, lo = 0
		while (lo < 65535 && r >= c2 + low.get(lo)) {
			c2 += low.get(lo)
			lo++
		}
		int key = (bin << 16) | lo
		return Float.intBitsToFloat(key < 0 ? key ^ Integer.MIN_VALUE : ~key)
	}

	// The count of maskMedian's keys by their top 16 bits (bin -1), or by their bottom 16 within top bits bin
	static IntBuffer keyCounts(FloatBuffer R, ByteBuffer M, ByteBuffer COL, int n, int bin, int ns) {
		IntBuffer part = IntBuffer.allocate(ns * 65536)
		par(n, ns, new Slabs() {
			void slab(int a, int b, int t) { keyCountSlab(R, M, COL, bin, part, t * 65536, a, b) }
		})
		IntBuffer sum = IntBuffer.allocate(65536)
		for (int t = 0; t < ns; t++) {
			int o = t * 65536
			for (int b = 0; b < 65536; b++) sum.put(b, sum.get(b) + part.get(o + b))
		}
		return sum
	}

	static void keyCountSlab(FloatBuffer R, ByteBuffer M, ByteBuffer COL, int bin, IntBuffer part, int o, int i0, int i1) {
		for (int i = i0; i < i1; i++) {
			if (M.get(i) != FG) continue
			float f = R.get(i)
			if (Float.isNaN(f)) continue
			if (COL != null && COL.get(i) != FG) continue
			int bits = Float.floatToRawIntBits(f)
			int key = bits >= 0 ? bits ^ Integer.MIN_VALUE : ~bits
			int top = key >>> 16
			if (bin < 0) {
				part.put(o + top, part.get(o + top) + 1)
			} else if (top == bin) {
				int lo = key & 0xffff
				part.put(o + lo, part.get(o + lo) + 1)
			}
		}
	}

	// The labels into the 16-bit stack, plane by plane
	// A 16-bit label stack's labels, unsigned (clip3d)
	static IntBuffer labelsIn(ImagePlus imp, Vol g) {
		ImageStack st = imp.getStack()
		IntBuffer L = IntBuffer.allocate(g.n)
		for (int z = 0; z < g.d; z++) {
			ShortBuffer SB = ShortBuffer.wrap((short[]) st.getPixels(z + 1))
			int o = z * g.wh
			for (int i = 0; i < g.wh; i++) L.put(o + i, SB.get(i) & 0xffff)
		}
		return L
	}

	static void labelsToStack(IntBuffer L, ImagePlus oimp, Vol g) {
		ImageStack ost = oimp.getStack()
		ArrayList<ShortBuffer> planes = new ArrayList<ShortBuffer>(g.d)
		for (int z = 0; z < g.d; z++) planes.add(ShortBuffer.wrap((short[]) ost.getPixels(z + 1)))
		par(g.d, slabsOfPlanes(g.d), new Slabs() {
			void slab(int a, int b, int t) {
				for (int z = a; z < b; z++) labelsToPlane(L, planes.get(z), z * g.wh, g.wh)
			}
		})
	}

	static void labelsToPlane(IntBuffer L, ShortBuffer SB, int o, int wh) {
		for (int i = 0; i < wh; i++) SB.put(i, (short) L.get(o + i))
	}

	// 255 where L holds a label
	static ByteBuffer maskOfLabels(IntBuffer L, int n) {
		ByteBuffer K = ByteBuffer.allocate(n)
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { maskOfLabelsSlab(L, K, a, b) }
		})
		return K
	}

	static void maskOfLabelsSlab(IntBuffer L, ByteBuffer K, int i0, int i1) {
		for (int i = i0; i < i1; i++) if (L.get(i) > 0) K.put(i, FG)
	}

	/* The median of the 0/255 mask over rank3d's ball of radius r (widened as
	 * rank3d widens it): 255 where more than half the ball's voxels are, the
	 * ball's count odd. Past the stack's faces each voxel reads its nearest
	 * face voxel, as RankFilters pads a plane with its edge pixels. Each row
	 * of the ball summed from the row's prefix counts; a row of the output
	 * whose ball reaches no 255 stays 0 unread.
	 */
	static ByteBuffer majority(ByteBuffer M, Vol g, double radius) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh, n = g.n
		double r = radius
		if (r >= 1.5d && r < 1.75d) r = 1.75d
		else if (r >= 2.5d && r < 2.85d) r = 2.85d
		int r2 = (int) (r * r) + 1
		int kr = (int) Math.sqrt((double) r2 + 1e-10d)
		int kz = 0
		while (kz + 1 < d && (double) ((kz + 1) * (kz + 1)) * g.s * g.s <= (double) r2) kz++
		int most = (2 * kz + 1) * (2 * kr + 1)
		IntBuffer RZ = IntBuffer.allocate(most), RY = IntBuffer.allocate(most), RW = IntBuffer.allocate(most)
		int rows = 0, total = 0
		for (int dz = -kz; dz <= kz; dz++) {
			for (int dy = -kr; dy <= kr; dy++) {
				double u = (double) r2 - (double) (dz * dz) * g.s * g.s - (double) (dy * dy)
				if (u < 0.0d) continue
				int hw = (int) Math.sqrt(u + 1e-9d)
				RZ.put(rows, dz)
				RY.put(rows, dy)
				RW.put(rows, hw)
				rows++
				total += 2 * hw + 1
			}
		}
		int need = Math.floorDiv(total, 2) + 1
		IntBuffer PS = IntBuffer.allocate(d * h * (w + 1))
		ByteBuffer rowAny = ByteBuffer.allocate(d * h)
		ByteBuffer out = ByteBuffer.allocate(n)
		majorityRun(M, PS, rowAny, out, g, RZ, RY, RW, rows, kz, kr, need)
		return out
	}

	// majority's two passes over the rows (z, y): each row's prefix counts, then each output row
	static void majorityRun(ByteBuffer M, IntBuffer PS, ByteBuffer rowAny, ByteBuffer out, Vol g, IntBuffer RZ, IntBuffer RY, IntBuffer RW,
			int rows, int kz, int kr, int need) {
		int nr = g.d * g.h
		int ns = slabCount(nr, rowGrain(g))
		par(nr, ns, new Slabs() {
			void slab(int a, int b, int t) { prefixRows(M, PS, rowAny, g, a, b) }
		})
		par(nr, ns, new Slabs() {
			void slab(int a, int b, int t) { majorityRows(PS, rowAny, out, g, RZ, RY, RW, rows, kz, kr, need, a, b) }
		})
	}

	// Rows r0..r1-1 (r = z h + y) of M: the count of 255 up to each x, and whether the row holds one
	static void prefixRows(ByteBuffer M, IntBuffer PS, ByteBuffer rowAny, Vol g, int r0, int r1) {
		int w = g.w, w1 = g.w + 1
		for (int r = r0; r < r1; r++) {
			int b = r * w1, o = r * w, acc = 0
			for (int x = 0; x < w; x++) {
				if (M.get(o + x) == FG) acc++
				PS.put(b + x + 1, acc)
			}
			if (acc > 0) rowAny.put(r, (byte) 1)
		}
	}

	// majority's output rows r0..r1-1 (r = z h + y)
	static void majorityRows(IntBuffer PS, ByteBuffer rowAny, ByteBuffer out, Vol g, IntBuffer RZ, IntBuffer RY, IntBuffer RW,
			int rows, int kz, int kr, int need, int r0, int r1) {
		int w = g.w, h = g.h, d = g.d, w1 = g.w + 1
		for (int r = r0; r < r1; r++) {
			int z = Math.floorDiv(r, h), y = r - z * h
			boolean near = false
			for (int zz = Math.max(z - kz, 0); zz <= Math.min(z + kz, d - 1) && !near; zz++) {
				for (int yy = Math.max(y - kr, 0); yy <= Math.min(y + kr, h - 1); yy++) {
					if (rowAny.get(zz * h + yy) != (byte) 0) { near = true; break }
				}
			}
			if (!near) continue
			int o = r * w
			for (int x = 0; x < w; x++) {
				int cnt = 0
				for (int k = 0; k < rows; k++) {
					int zz = z + RZ.get(k), yy = y + RY.get(k)
					if (zz < 0) zz = 0
					if (zz > d - 1) zz = d - 1
					if (yy < 0) yy = 0
					if (yy > h - 1) yy = h - 1
					int b = (zz * h + yy) * w1
					int hw = RW.get(k)
					int a = x - hw, e = x + hw
					int a0 = a < 0 ? 0 : a, e0 = e > w - 1 ? w - 1 : e
					cnt += PS.get(b + e0 + 1) - PS.get(b + a0)
					if (a < 0) cnt += -a * PS.get(b + 1)
					if (e > w - 1) cnt += (e - w + 1) * (PS.get(b + w) - PS.get(b + w - 1))
				}
				if (cnt >= need) out.put(o + x, FG)
			}
		}
	}

	/* The bounded hole fill on each plane, as Image processing's FillHolesUpTo
	 * on a field: the background no 4-connected path joins to the plane's
	 * sides is enclosed, the rest open; each kind's 8-connected regions are
	 * judged whole, filled when at most capPx pixels and FILL_HOLE_SHARE of
	 * them stand at or over the cut (cutE enclosed, cutO open), a region open
	 * to three or more of the plane's sides never (the field's background).
	 * Fills M in place; returns the voxels added.
	 */
	static int fillPlanes(ByteBuffer M, FloatBuffer R, Vol g, double cutE, double cutO, double capPx) {
		int ns = slabsOfPlanes(g.d)
		IntBuffer part = IntBuffer.allocate(ns)
		par(g.d, ns, new Slabs() {
			void slab(int a, int b, int t) { part.put(t, fillPlaneRange(M, R, g, cutE, cutO, capPx, a, b)) }
		})
		int added = 0
		for (int t = 0; t < ns; t++) added += part.get(t)
		return added
	}

	// fillPlanes on planes z0..z1-1, with scratch of its own; returns the voxels added
	static int fillPlaneRange(ByteBuffer M, FloatBuffer R, Vol g, double cutE, double cutO, double capPx, int z0, int z1) {
		int w = g.w, h = g.h, wh = g.wh
		ByteBuffer reach = ByteBuffer.allocate(wh)
		IntBuffer lab = IntBuffer.allocate(wh)
		IntBuffer q = IntBuffer.allocate(wh)
		IntBuffer cnt = IntBuffer.allocate(wh + 1)
		IntBuffer ok = IntBuffer.allocate(wh + 1)
		ByteBuffer sides = ByteBuffer.allocate(wh + 1)
		ByteBuffer open = ByteBuffer.allocate(wh + 1)
		int added = 0
		for (int z = z0; z < z1; z++) {
			int o = z * wh
			boolean any = false
			for (int i = 0; i < wh; i++) if (M.get(o + i) == FG) { any = true; break }
			if (!any) continue
			// the background reached from the sides, 4-connected
			for (int i = 0; i < wh; i++) { reach.put(i, (byte) 0); lab.put(i, 0) }
			int tail = 0
			for (int i = 0; i < wh; i++) {
				if (M.get(o + i) == FG) continue
				int y = Math.floorDiv(i, w), x = i - y * w
				if (x == 0 || y == 0 || x == w - 1 || y == h - 1) { reach.put(i, (byte) 1); q.put(tail++, i) }
			}
			int head = 0
			while (head < tail) {
				int j = q.get(head++)
				int y = Math.floorDiv(j, w), x = j - y * w
				if (x > 0) { int u = j - 1; if (M.get(o + u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
				if (x < w - 1) { int u = j + 1; if (M.get(o + u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
				if (y > 0) { int u = j - w; if (M.get(o + u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
				if (y < h - 1) { int u = j + w; if (M.get(o + u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
			}
			// each kind's regions, 8-connected within the kind
			int k = 0
			for (int i = 0; i < wh; i++) {
				if (M.get(o + i) == FG || lab.get(i) != 0) continue
				k++
				byte kind = reach.get(i)
				lab.put(i, k)
				cnt.put(k, 0)
				ok.put(k, 0)
				sides.put(k, (byte) 0)
				open.put(k, kind)
				double cut = kind == (byte) 1 ? cutO : cutE
				int hd = 0, tl = 0
				q.put(tl++, i)
				int sd = 0
				while (hd < tl) {
					int j = q.get(hd++)
					cnt.put(k, cnt.get(k) + 1)
					if ((double) R.get(o + j) >= cut) ok.put(k, ok.get(k) + 1)
					int y = Math.floorDiv(j, w), x = j - y * w
					if (y == 0) sd |= 1
					if (y == h - 1) sd |= 2
					if (x == 0) sd |= 4
					if (x == w - 1) sd |= 8
					for (int dy = -1; dy <= 1; dy++) {
						int yy = y + dy
						if (yy < 0 || yy >= h) continue
						for (int dx = -1; dx <= 1; dx++) {
							int xx = x + dx
							if (xx < 0 || xx >= w) continue
							int u = yy * w + xx
							if (M.get(o + u) == FG || lab.get(u) != 0 || reach.get(u) != kind) continue
							lab.put(u, k)
							q.put(tl++, u)
						}
					}
				}
				sides.put(k, (byte) Integer.bitCount(sd))
			}
			for (int i = 0; i < wh; i++) {
				int c = lab.get(i)
				if (c == 0) continue
				if ((double) cnt.get(c) > capPx) continue
				if (!((double) ok.get(c) >= FILL_HOLE_SHARE * (double) cnt.get(c))) continue
				if (open.get(c) == (byte) 1 && sides.get(c) >= (byte) 3) continue
				M.put(o + i, FG)
				added++
			}
		}
		return added
	}

	/* The split: the distance map of M (xy pixels, z x s), its maxima at the
	 * prominence (maxima; none at 0) seeding Meyer's flood from the deepest
	 * down over M; a component no maximum reached keeps a label of its own;
	 * pieces under minVox merged into the neighbour they share the most faces
	 * with (mergeSmall). The labels go into L, the roots' numbers; returns
	 * the seeds. The distance map and the levels come from sk when it holds
	 * them, and go into it when it is there to keep them.
	 */
	static int chainSplit(ByteBuffer M, IntBuffer C, IntBuffer q, Vol g, double prom, int minVox, IntBuffer L, SplitKeep sk) {
		int n = g.n
		int seeds = 0
		if (prom > 0.0d) {
			FloatBuffer E = sk != null && sk.E != null ? sk.E : edmOf(M, g)
			if (sk != null) sk.E = E
			ByteBuffer pts = maxima(E, g, prom)
			for (int i = 0; i < n; i++) {
				if (pts.get(i) == FG && M.get(i) == FG) { seeds++; L.put(i, seeds) }
			}
			pts = null
			if (seeds > 0) {
				IntBuffer alt = sk != null && sk.alt != null ? sk.alt : levels(E, M, n, true)
				if (sk != null) sk.alt = alt
				E = null
				flood(M, alt, L, g, null, null, null)
			}
		}
		Arrays.fill(C.array(), 0)
		labelComponents(M, C, q, g)
		int nextLab = seeds
		IntBuffer own = IntBuffer.allocate(n + 1)
		for (int i = 0; i < n; i++) {
			if (M.get(i) != FG || L.get(i) != 0) continue
			int c = C.get(i)
			if (own.get(c) == 0) { nextLab++; own.put(c, nextLab) }
			L.put(i, own.get(c))
		}
		IntBuffer parent = IntBuffer.allocate(nextLab + 1)
		for (int a = 0; a <= nextLab; a++) parent.put(a, a)
		if (minVox > 0 && nextLab > 0) mergeSmall(L, parent, g, nextLab, minVox)
		toRoots(L, parent, nextLab, n)
		return seeds
	}

	// Every label of L made its root in parent (the roots found first, then read in parallel)
	static void toRoots(IntBuffer L, IntBuffer parent, int top, int n) {
		IntBuffer rootOf = IntBuffer.allocate(top + 1)
		for (int a = 1; a <= top; a++) rootOf.put(a, root(parent, a))
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { mapLabels(L, rootOf, a, b) }
		})
	}

	// L's labels over 0 in i0..i1-1 through map
	static void mapLabels(IntBuffer L, IntBuffer map, int i0, int i1) {
		for (int i = i0; i < i1; i++) {
			int a = L.get(i)
			if (a > 0) L.put(i, map.get(a))
		}
	}

	/* Each nucleus's holes filled plane by plane, nucleus 1 first: on each
	 * plane of its box, the voxels not its own that no 4-connected path of
	 * such voxels joins to the box's sides, where no nucleus is.
	 */
	static void fillObjectHoles(IntBuffer L, int k, Vol g) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh, n = g.n
		if (k == 0) return
		IntBuffer x0 = IntBuffer.allocate(k + 1), x1 = IntBuffer.allocate(k + 1)
		IntBuffer y0 = IntBuffer.allocate(k + 1), y1 = IntBuffer.allocate(k + 1)
		IntBuffer z0 = IntBuffer.allocate(k + 1), z1 = IntBuffer.allocate(k + 1)
		for (int a = 1; a <= k; a++) { x0.put(a, w); y0.put(a, h); z0.put(a, d); x1.put(a, -1); y1.put(a, -1); z1.put(a, -1) }
		for (int i = 0; i < n; i++) {
			int a = L.get(i)
			if (a == 0) continue
			int z = Math.floorDiv(i, wh), rr = i - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
			if (x < x0.get(a)) x0.put(a, x)
			if (x > x1.get(a)) x1.put(a, x)
			if (y < y0.get(a)) y0.put(a, y)
			if (y > y1.get(a)) y1.put(a, y)
			if (z < z0.get(a)) z0.put(a, z)
			if (z > z1.get(a)) z1.put(a, z)
		}
		ByteBuffer reach = ByteBuffer.allocate(wh)
		IntBuffer q = IntBuffer.allocate(wh)
		for (int a = 1; a <= k; a++) {
			int bx0 = x0.get(a), bx1 = x1.get(a), by0 = y0.get(a), by1 = y1.get(a)
			int bw = bx1 - bx0 + 1, bh = by1 - by0 + 1
			for (int z = z0.get(a); z <= z1.get(a); z++) {
				int o = z * wh
				boolean mine = false
				for (int y = by0; y <= by1 && !mine; y++) for (int x = bx0; x <= bx1; x++) if (L.get(o + y * w + x) == a) { mine = true; break }
				if (!mine) continue
				for (int i = 0; i < bw * bh; i++) reach.put(i, (byte) 0)
				int tail = 0
				for (int by = 0; by < bh; by++) {
					for (int bx = 0; bx < bw; bx++) {
						if (bx != 0 && by != 0 && bx != bw - 1 && by != bh - 1) continue
						int b = by * bw + bx
						if (L.get(o + (by0 + by) * w + bx0 + bx) == a || reach.get(b) != (byte) 0) continue
						reach.put(b, (byte) 1)
						q.put(tail++, b)
					}
				}
				int head = 0
				while (head < tail) {
					int b = q.get(head++)
					int by = Math.floorDiv(b, bw), bx = b - by * bw
					for (int e = 0; e < 4; e++) {
						int nx = bx + (e == 0 ? -1 : (e == 1 ? 1 : 0)), ny = by + (e == 2 ? -1 : (e == 3 ? 1 : 0))
						if (nx < 0 || nx >= bw || ny < 0 || ny >= bh) continue
						int u = ny * bw + nx
						if (reach.get(u) != (byte) 0 || L.get(o + (by0 + ny) * w + bx0 + nx) == a) continue
						reach.put(u, (byte) 1)
						q.put(tail++, u)
					}
				}
				for (int by = 0; by < bh; by++) {
					for (int bx = 0; bx < bw; bx++) {
						int i = o + (by0 + by) * w + bx0 + bx
						if (reach.get(by * bw + bx) == (byte) 0 && L.get(i) == 0) L.put(i, a)
					}
				}
			}
		}
	}

	static void clearLabels(ImagePlus oimp, Vol g) {
		ImageStack ost = oimp.getStack()
		for (int z = 0; z < g.d; z++) Arrays.fill((short[]) ost.getPixels(z + 1), (short) 0)
		oimp.updateAndDraw()
	}

	// One stage of the mask into its planes of the stages' stack
	static void stageOut(ImagePlus simp, int s, ByteBuffer M, Vol g) {
		ImageStack st = simp.getStack()
		byte[] a = M.array()
		for (int z = 0; z < g.d; z++) System.arraycopy(a, z * g.wh, st.getPixels((s - 1) * g.d + z + 1), 0, g.wh)
	}

	// The median of the first m values (sorts them in place), as regions takes it
	static float median(FloatBuffer R, int m) {
		float[] arr = R.array()
		Arrays.sort(arr, 0, m)
		if ((m & 1) == 1) return R.get((int) (m / 2))
		return (float) (0.5d * ((double) R.get((int) (m / 2) - 1) + (double) R.get((int) (m / 2))))
	}

	// ---------------------------------------------------------------- the building blocks' commands

	String blurCmd(int sid, double sigma) {
		ImagePlus imp = img(sid, "stack to blur")
		Vol g = volOf(imp)
		FloatBuffer V = floatsIn(imp, g, "the stack to blur")
		blur3d(V, g, sigma, sigma / g.s)
		floatsOut(V, imp, g)
		imp.updateAndDraw()
		return "OK|"
	}

	String rankCmd(int sid, double radius, boolean isMax) {
		ImagePlus imp = img(sid, "stack to filter")
		Vol g = volOf(imp)
		FloatBuffer V = floatsIn(imp, g, "the stack to filter")
		floatsOut(rank3d(V, g, radius, isMax), imp, g)
		imp.updateAndDraw()
		return "OK|"
	}

	String edmCmd(int mid, int oid) {
		ImagePlus mimp = img(mid, "mask")
		Vol g = volOf(mimp)
		if (mimp.getBitDepth() != 8) return "ERROR|the mask must be 8-bit"
		ImagePlus oimp = img(oid, "distance map")
		if (!sameShape(oimp, g, 32)) return "ERROR|the distance map must be 32-bit and the mask's size"
		FloatBuffer E = edmOf(maskIn(mimp, g), g)
		floatsOut(E, oimp, g)
		oimp.updateAndDraw()
		float top = 0.0f
		for (int i = 0; i < g.n; i++) if (E.get(i) > top) top = E.get(i)
		return "OK|" + String.format("%a", (double) top)
	}

	String maximaCmd(int eid, double prom, int oid) {
		ImagePlus eimp = img(eid, "distance map")
		Vol g = volOf(eimp)
		FloatBuffer E = floatsIn(eimp, g, "the distance map")
		ImagePlus oimp = img(oid, "maxima")
		if (!sameShape(oimp, g, 8)) return "ERROR|the maxima stack must be 8-bit and the distance map's size"
		ByteBuffer P = maxima(E, g, prom)
		bytesOut(P, oimp, g)
		oimp.updateAndDraw()
		int c = 0
		for (int i = 0; i < g.n; i++) if (P.get(i) == FG) c++
		return "OK|" + c
	}

	// ---------------------------------------------------------------- blur and rank

	/* The stack blurred in place: ImageJ's GaussianBlur on each plane at sxy
	 * (accuracy 0.0002, as Gaussian Blur on a 32-bit image), then along z on
	 * each xz plane at sz (blur1Direction), none on one plane or at sz 0.
	 * ImageJ shares each call's lines among its own threads. An xz plane at a
	 * time keeps a line's values near each other: the stack read as one image
	 * wh wide, each column a line, gives the same values ten times slower.
	 */
	static void blur3d(FloatBuffer V, Vol g, double sxy, double sz) {
		GaussianBlur gb = new GaussianBlur()
		float[] a = V.array()
		if (sxy > 0.0d) {
			FloatProcessor fp = new FloatProcessor(g.w, g.h)
			float[] p = (float[]) fp.getPixels()
			for (int z = 0; z < g.d; z++) {
				System.arraycopy(a, z * g.wh, p, 0, g.wh)
				gb.blurGaussian(fp, sxy, sxy, 0.0002d)
				System.arraycopy(p, 0, a, z * g.wh, g.wh)
			}
		}
		if (g.d > 1 && sz > 0.0d) {
			FloatProcessor fz = new FloatProcessor(g.w, g.d)
			FloatBuffer P = FloatBuffer.wrap((float[]) fz.getPixels())
			for (int y = 0; y < g.h; y++) {
				for (int z = 0; z < g.d; z++) {
					int o = z * g.wh + y * g.w
					for (int x = 0; x < g.w; x++) P.put(z * g.w + x, V.get(o + x))
				}
				gb.blur1Direction(fz, sz, 0.0002d, false, 0)
				for (int z = 0; z < g.d; z++) {
					int o = z * g.wh + y * g.w
					for (int x = 0; x < g.w; x++) V.put(o + x, P.get(z * g.w + x))
				}
			}
		}
	}

	/* RankFilters' minimum or maximum made 3D. Its radius widened as
	 * RankFilters widens it (1.5 to 1.75 is 1.75, 2.5 to 2.85 is 2.85), r2 =
	 * floor(r^2) + 1, and the voxels at (dx, dy, dz) with dx^2 + dy^2 +
	 * (dz s)^2 <= r2: on each plane offset a disc whose row dy reaches
	 * (int) sqrt(r2 - (dz s)^2 - dy^2 + 1e-10), at dz 0 RankFilters' own.
	 * Past the stack's edges nothing is read, which for a minimum or maximum is
	 * RankFilters' padding with the edge's own pixels (the padded pixel is one
	 * the disc already holds). A NaN voxel stays NaN and is read by no other.
	 * Each row's extreme over a half width is van Herk's; returns a new buffer.
	 * In bands of rows, one band a slab: a band reads the source rows its
	 * ball reaches, plane by plane, and writes its own rows of every plane,
	 * each voxel taking its candidates in the order the whole stack would
	 * give them (source plane, then plane offset, then row offset).
	 */
	static FloatBuffer rank3d(FloatBuffer V, Vol g, double radius, boolean isMax) {
		int h = g.h, n = g.n
		int r2 = ballR2(radius)
		int kr = (int) Math.sqrt((double) r2 + 1e-10d)
		int kz = ballKz(g, r2)
		int rows = 2 * kr + 1
		IntBuffer HW = IntBuffer.allocate((kz + 1) * rows)
		IntBuffer widthAt = IntBuffer.allocate(kr + 1)
		for (int k = 0; k <= kr; k++) widthAt.put(k, -1)
		IntBuffer widths = IntBuffer.allocate(kr + 1)
		int nW = 0
		for (int az = 0; az <= kz; az++) {
			double t = (double) r2 - (double) (az * az) * g.s * g.s
			for (int dy = -kr; dy <= kr; dy++) {
				int hw = rowHalf(t, dy)
				HW.put(az * rows + dy + kr, hw)
				if (hw >= 0 && widthAt.get(hw) < 0) { widthAt.put(hw, nW); widths.put(nW, hw); nW++ }
			}
		}
		FloatBuffer out = FloatBuffer.allocate(n)
		rankRun(V, out, g, kz, kr, HW, widthAt, widths, nW, isMax)
		return out
	}

	// rank3d's radius widened as RankFilters widens it, and r2 = floor(r^2) + 1
	static int ballR2(double radius) {
		double r = radius
		if (r >= 1.5d && r < 1.75d) r = 1.75d
		else if (r >= 2.5d && r < 2.85d) r = 2.85d
		return (int) (r * r) + 1
	}

	// The ball's reach in planes: the most az with (az s)^2 <= r2, short of the stack's depth
	static int ballKz(Vol g, int r2) {
		int kz = 0
		if (g.d > 1) {
			while (kz + 1 < g.d && (double) ((kz + 1) * (kz + 1)) * g.s * g.s <= (double) r2) kz++
		}
		return kz
	}

	// The ball's half width on row dy of a plane offset whose (az s)^2 leaves t = r2 - (az s)^2: -1 for none
	static int rowHalf(double t, int dy) {
		double u = t - (double) (dy * dy)
		return u >= 0.0d ? (int) Math.sqrt(u + 1e-10d) : -1
	}

	// rank3d over bands of rows, then its NaNs back
	static void rankRun(FloatBuffer V, FloatBuffer out, Vol g, int kz, int kr, IntBuffer HW, IntBuffer widthAt, IntBuffer widths, int nW,
			boolean isMax) {
		int ns = Math.max(1, Math.min(threads(), Math.floorDiv(g.h, 16)))
		par(g.h, ns, new Slabs() {
			void slab(int a, int b, int t) { rankBand(V, out, g, kz, kr, HW, widthAt, widths, nW, isMax, a, b) }
		})
		par(g.n, slabCount(g.n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { nanBack(V, out, a, b) }
		})
	}

	// rank3d's rows y0..y1-1 of every plane
	static void rankBand(FloatBuffer V, FloatBuffer out, Vol g, int kz, int kr, IntBuffer HW, IntBuffer widthAt, IntBuffer widths, int nW,
			boolean isMax, int y0, int y1) {
		int w = g.w, h = g.h, wh = g.wh, rows = 2 * kr + 1
		float neutral = isMax ? Float.NEGATIVE_INFINITY : Float.POSITIVE_INFINITY
		// the band's own output, copied into out at the end: written in place
		// through out, the scatter below ran three times slower on one thread
		int ow = (y1 - y0) * w
		FloatBuffer B = FloatBuffer.allocate(g.d * ow)
		for (int i = 0; i < g.d * ow; i++) B.put(i, neutral)
		int s0 = Math.max(y0 - kr, 0), s1 = Math.min(y1 + kr, h)
		int bh = s1 - s0, bwh = bh * w
		FloatBuffer H = FloatBuffer.allocate(nW * bwh)
		int padLen = w + 2 * kr
		FloatBuffer pad = FloatBuffer.allocate(padLen)
		FloatBuffer pre = FloatBuffer.allocate(padLen)
		FloatBuffer suf = FloatBuffer.allocate(padLen)
		for (int zs = 0; zs < g.d; zs++) {
			for (int wi = 0; wi < nW; wi++) slideRows(V, zs * wh + s0 * w, w, bh, widths.get(wi), isMax, neutral, H, wi * bwh, pad, pre, suf)
			for (int dz = -kz; dz <= kz; dz++) {
				int z = zs - dz
				if (z < 0 || z >= g.d) continue
				int az = dz < 0 ? -dz : dz
				for (int dy = -kr; dy <= kr; dy++) {
					int hw = HW.get(az * rows + dy + kr)
					if (hw < 0) continue
					int src0 = widthAt.get(hw) * bwh
					int ya = Math.max(y0, -dy), yb = Math.min(y1, h - dy)
					for (int y = ya; y < yb; y++) {
						int src = src0 + (y + dy - s0) * w
						int dst = z * ow + (y - y0) * w
						for (int x = 0; x < w; x++) {
							float hv = H.get(src + x)
							float o = B.get(dst + x)
							if (isMax ? hv > o : hv < o) B.put(dst + x, hv)
						}
					}
				}
			}
		}
		float[] ba = B.array(), oa = out.array()
		for (int z = 0; z < g.d; z++) System.arraycopy(ba, z * ow, oa, z * wh + y0 * w, ow)
	}

	// NaN in out wherever V is NaN, voxels i0..i1-1
	static void nanBack(FloatBuffer V, FloatBuffer out, int i0, int i1) {
		for (int i = i0; i < i1; i++) if (Float.isNaN(V.get(i))) out.put(i, Float.NaN)
	}

	// Each row of the plane at off: its extreme over [x - k, x + k] into H at
	// hoff (van Herk's: blocks of 2k + 1 over the row padded k each side with
	// the neutral value, which a NaN counts as)
	static void slideRows(FloatBuffer V, int off, int w, int h, int k, boolean isMax, float neutral, FloatBuffer H, int hoff,
			FloatBuffer pad, FloatBuffer pre, FloatBuffer suf) {
		int L = w + 2 * k
		int W = 2 * k + 1
		for (int y = 0; y < h; y++) {
			int row = off + y * w
			for (int i = 0; i < L; i++) {
				float v = neutral
				if (i >= k && i < k + w) {
					v = V.get(row + i - k)
					if (Float.isNaN(v)) v = neutral
				}
				pad.put(i, v)
			}
			for (int i = 0; i < L; i++) {
				float v = pad.get(i)
				if (i % W != 0) {
					float u = pre.get(i - 1)
					if (isMax ? u > v : u < v) v = u
				}
				pre.put(i, v)
			}
			for (int i = L - 1; i >= 0; i--) {
				float v = pad.get(i)
				if (i != L - 1 && (i + 1) % W != 0) {
					float u = suf.get(i + 1)
					if (isMax ? u > v : u < v) v = u
				}
				suf.put(i, v)
			}
			int hrow = hoff + y * w
			for (int x = 0; x < w; x++) {
				float a = suf.get(x), b = pre.get(x + 2 * k)
				H.put(hrow + x, (isMax ? a > b : a < b) ? a : b)
			}
		}
	}

	// ---------------------------------------------------------------- a mask over the ball

	/* rank3d's minimum or maximum of a 0/255 mask (255 its voxels that are
	 * 255, 0 the rest) asks only whether the ball of a voxel holds a 0 or a
	 * 255 inside the stack. rank3d's ball is, plane offset by plane offset, a
	 * disc: at az planes away (az up to kz) the pixels dx^2 + dy^2 <= T(az),
	 * T an integer (ballDiscs, which checks this against rank3d's own rows).
	 * So: for each plane the squared distance in xy from each pixel to the
	 * plane's nearest pixel of the kind asked (planeDist, exact in integers),
	 * and a voxel's ball holds one when, on some plane az away inside the
	 * stack, that distance is at most T(az) (within). Two such passes are
	 * rank3d's minimum then maximum (or maximum then minimum) of the mask,
	 * voxel for voxel, at a cost that no longer grows with the ball.
	 */

	/* The ball of radius px as discs: T(az) for az 0..kz, each the squared
	 * radius of the disc dx^2 + dy^2 <= T(az) that is exactly rank3d's rows at
	 * az planes away (rowHalf, every row dy from -kr to kr, none past kr).
	 * null when one is no such disc, or the plane is too large for int
	 * squared distances: then the callers run rank3d itself.
	 */
	static IntBuffer ballDiscs(Vol g, double radius) {
		if ((long) g.w * (long) g.w + (long) g.h * (long) g.h > (long) (Integer.MAX_VALUE >> 2)) return null
		int r2 = ballR2(radius)
		int kr = (int) Math.sqrt((double) r2 + 1e-10d)
		int kz = ballKz(g, r2)
		IntBuffer T = IntBuffer.allocate(kz + 1)
		for (int az = 0; az <= kz; az++) {
			double t = (double) r2 - (double) (az * az) * g.s * g.s
			int top = -1
			for (int dy = -kr; dy <= kr; dy++) {
				int hw = rowHalf(t, dy)
				if (hw >= 0 && hw * hw + dy * dy > top) top = hw * hw + dy * dy
			}
			if (top < 0 || (kr + 1) * (kr + 1) <= top) return null
			for (int dy = -kr; dy <= kr; dy++) {
				int left = top - dy * dy
				int want = left >= 0 ? isqrt(left) : -1
				if (want != rowHalf(t, dy)) return null
			}
			T.put(az, top)
		}
		return T
	}

	// The integer square root: the largest s with s^2 <= v (v >= 0)
	static int isqrt(int v) {
		int s = (int) Math.sqrt((double) v)
		while (s > 0 && s * s > v) s--
		while ((s + 1) * (s + 1) <= v) s++
		return s
	}

	/* 1 for each voxel whose ball (T: ballDiscs) holds, inside the stack, a
	 * voxel of M that equals v (eq) or does not (!eq); 0 elsewhere
	 */
	static ByteBuffer within(ByteBuffer M, byte v, boolean eq, IntBuffer T, Vol g) {
		int d = g.d, n = g.n
		IntBuffer DT = IntBuffer.allocate(n)
		ByteBuffer has = ByteBuffer.allocate(d)
		par(d, slabsOfPlanes(d), new Slabs() {
			void slab(int a, int b, int t) { planeDist(M, v, eq, DT, has, g, a, b) }
		})
		ByteBuffer out = ByteBuffer.allocate(n)
		int nr = d * g.h
		par(nr, slabCount(nr, rowGrain(g)), new Slabs() {
			void slab(int a, int b, int t) { withinRows(DT, has, T, out, g, a, b) }
		})
		return out
	}

	/* Planes z0..z1-1: DT the squared distance in xy from each pixel to the
	 * plane's nearest pixel of M that equals v (eq) or not (!eq), exact;
	 * has 1 for a plane that holds one (else DT is not written). Down each
	 * column the distance to the nearest such pixel, then along each row the
	 * lower envelope of the columns' parabolas (Felzenszwalb and
	 * Huttenlocher's), in integers.
	 */
	static void planeDist(ByteBuffer M, byte v, boolean eq, IntBuffer DT, ByteBuffer has, Vol g, int z0, int z1) {
		int w = g.w, h = g.h, wh = g.wh
		int none = w + h
		IntBuffer G = IntBuffer.allocate(wh)
		IntBuffer vx = IntBuffer.allocate(w)
		LongBuffer zn = LongBuffer.allocate(w + 1)
		LongBuffer zd = LongBuffer.allocate(w + 1)
		for (int z = z0; z < z1; z++) {
			if (columnDist(M, v, eq, G, z * wh, w, h, none)) {
				has.put(z, (byte) 1)
				for (int y = 0; y < h; y++) rowEnvelope(G, y * w, w, none, DT, z * wh + y * w, vx, zn, zd)
			}
		}
	}

	/* The plane at o: G each pixel's distance down or up its column to the
	 * nearest pixel of the kind asked, none (or more) where its column holds
	 * none. Returns whether the plane holds one.
	 */
	static boolean columnDist(ByteBuffer M, byte v, boolean eq, IntBuffer G, int o, int w, int h, int none) {
		boolean any = false
		for (int x = 0; x < w; x++) {
			boolean on = (M.get(o + x) == v) == eq
			if (on) any = true
			G.put(x, on ? 0 : none)
		}
		for (int y = 1; y < h; y++) {
			int r = y * w
			for (int x = 0; x < w; x++) {
				boolean on = (M.get(o + r + x) == v) == eq
				if (on) {
					any = true
					G.put(r + x, 0)
				} else {
					int up = G.get(r - w + x) + 1
					G.put(r + x, up < none ? up : none)
				}
			}
		}
		if (!any) return false
		for (int y = h - 2; y >= 0; y--) {
			int r = y * w
			for (int x = 0; x < w; x++) {
				int dn = G.get(r + w + x) + 1
				if (dn < G.get(r + x)) G.put(r + x, dn)
			}
		}
		return true
	}

	/* One row: DT(x) = min over the row's pixels i whose column holds one of
	 * (x - i)^2 + G(i)^2. The parabolas' crossings kept as fractions
	 * zn / zd (zd > 0) and compared by cross-multiplying, so every step is
	 * exact; a row with no such pixel is left as it is (planeDist writes
	 * only planes that hold one, and then every row has one).
	 */
	static void rowEnvelope(IntBuffer G, int go, int w, int none, IntBuffer DT, int dto, IntBuffer vx, LongBuffer zn, LongBuffer zd) {
		int k = -1
		for (int q = 0; q < w; q++) {
			int gq = G.get(go + q)
			if (gq >= none) continue
			long fq = (long) gq * (long) gq + (long) q * (long) q
			long sn = 0L, sd = 1L
			while (k >= 0) {
				int vk = vx.get(k)
				int gv = G.get(go + vk)
				sn = fq - ((long) gv * (long) gv + (long) vk * (long) vk)
				sd = 2L * (long) (q - vk)
				// the crossing with the last parabola at or before the last one's own start: that one is hidden
				if (k > 0 && sn * zd.get(k) <= zn.get(k) * sd) {
					k--
					continue
				}
				break
			}
			k++
			vx.put(k, q)
			zn.put(k, sn)
			zd.put(k, sd)
		}
		if (k < 0) return
		int j = 0
		for (int x = 0; x < w; x++) {
			while (j < k && zn.get(j + 1) < (long) x * zd.get(j + 1)) j++
			int vj = vx.get(j)
			int gj = G.get(go + vj)
			DT.put(dto + x, (x - vj) * (x - vj) + gj * gj)
		}
	}

	// within's rows r0..r1-1 (r = z h + y): 1 where a plane az away inside the stack is at most T(az) off
	static void withinRows(IntBuffer DT, ByteBuffer has, IntBuffer T, ByteBuffer out, Vol g, int r0, int r1) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh
		int kz = T.limit() - 1
		for (int r = r0; r < r1; r++) {
			int z = Math.floorDiv(r, h), y = r - z * h
			int o = r * w
			for (int az = 0; az <= kz; az++) {
				int t = T.get(az)
				for (int side = 0; side < 2; side++) {
					if (side == 1 && az == 0) continue
					int zz = side == 0 ? z - az : z + az
					if (zz < 0 || zz >= d || has.get(zz) == (byte) 0) continue
					int src = zz * wh + y * w
					for (int x = 0; x < w; x++) if (DT.get(src + x) <= t) out.put(o + x, (byte) 1)
				}
			}
		}
	}

	/* A 0/255 mask closed over rank3d's ball of radius r (a maximum then a
	 * minimum, as rank3d gives them on the mask as 0 and 255): 255 where the
	 * closing is, in a new buffer
	 */
	static ByteBuffer closedMask(ByteBuffer M, Vol g, double r) {
		int n = g.n
		IntBuffer T = ballDiscs(g, r)
		if (T == null) {
			FloatBuffer F = toFloats(M, n)
			return overHalf(rank3d(rank3d(F, g, r, true), g, r, false), n)
		}
		// the maximum: 1 where the ball holds a 255; the minimum of that: 0 where the ball holds a 0 of it
		ByteBuffer dil = within(M, FG, true, T, g)
		return zeroWhere(within(dil, (byte) 0, true, T, g), n)
	}

	// A 0/255 mask opened over rank3d's ball of radius r (a minimum then a maximum): 255 where the opening is
	static ByteBuffer opened(ByteBuffer M, Vol g, double r) {
		int n = g.n
		IntBuffer T = ballDiscs(g, r)
		if (T == null) {
			FloatBuffer F = toFloats(M, n)
			return overHalf(rank3d(rank3d(F, g, r, false), g, r, true), n)
		}
		// the minimum: 1 where the ball holds a voxel that is not 255 (eroded away); the maximum of what is left
		ByteBuffer cut = within(M, FG, false, T, g)
		return fgWhere(within(cut, (byte) 0, true, T, g), n)
	}

	// The mask as floats, 255 and 0
	static FloatBuffer toFloats(ByteBuffer M, int n) {
		FloatBuffer F = FloatBuffer.allocate(n)
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { toFloatsSlab(M, F, a, b) }
		})
		return F
	}

	static void toFloatsSlab(ByteBuffer M, FloatBuffer F, int i0, int i1) {
		for (int i = i0; i < i1; i++) F.put(i, M.get(i) == FG ? 255.0f : 0.0f)
	}

	// 255 where F is over 127
	static ByteBuffer overHalf(FloatBuffer F, int n) {
		ByteBuffer B = ByteBuffer.allocate(n)
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { overHalfSlab(F, B, a, b) }
		})
		return B
	}

	static void overHalfSlab(FloatBuffer F, ByteBuffer B, int i0, int i1) {
		for (int i = i0; i < i1; i++) if (F.get(i) > 127.0f) B.put(i, FG)
	}

	// 255 where H is 0
	static ByteBuffer zeroWhere(ByteBuffer H, int n) {
		ByteBuffer B = ByteBuffer.allocate(n)
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { whereSlab(H, B, true, a, b) }
		})
		return B
	}

	// 255 where H is not 0
	static ByteBuffer fgWhere(ByteBuffer H, int n) {
		ByteBuffer B = ByteBuffer.allocate(n)
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { whereSlab(H, B, false, a, b) }
		})
		return B
	}

	// 255 in B where H is 0 (zero) or not 0 (!zero), voxels i0..i1-1
	static void whereSlab(ByteBuffer H, ByteBuffer B, boolean zero, int i0, int i1) {
		for (int i = i0; i < i1; i++) if ((H.get(i) == (byte) 0) == zero) B.put(i, FG)
	}

	// ---------------------------------------------------------------- labelling and filling

	// 26-connected components of the mask's 255 into C (1..k), numbered in the
	// raster order (z, y, x) of each one's first voxel. Returns k.
	static int labelComponents(ByteBuffer M, IntBuffer C, IntBuffer q, Vol g) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh, n = g.n
		int k = 0
		for (int i = 0; i < n; i++) {
			if (M.get(i) != FG || C.get(i) != 0) continue
			k++
			int head = 0, tail = 0
			C.put(i, k)
			q.put(tail++, i)
			while (head < tail) {
				int j = q.get(head++)
				int z = Math.floorDiv(j, wh), rr = j - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
				for (int dz = -1; dz <= 1; dz++) {
					int zz = z + dz
					if (zz < 0 || zz >= d) continue
					for (int dy = -1; dy <= 1; dy++) {
						int yy = y + dy
						if (yy < 0 || yy >= h) continue
						for (int dx = -1; dx <= 1; dx++) {
							int xx = x + dx
							if (xx < 0 || xx >= w) continue
							int u = zz * wh + yy * w + xx
							if (M.get(u) == FG && C.get(u) == 0) { C.put(u, k); q.put(tail++, u) }
						}
					}
				}
			}
		}
		return k
	}

	/* The mask with every cavity filled: background that no 6-connected path of
	 * background joins to the stack's faces (the dual of 26-connected objects)
	 * set to 255, in a new buffer. The faces are the four sides, and the two
	 * ends when the stack has more than one plane: a stack's end cuts as a
	 * field's edge does, and a lumen open to it is no cavity; on one plane
	 * every voxel is on an end, so there only the sides count, and the plane
	 * is filled as regions fills a field (4-connected to the edge).
	 */
	static ByteBuffer filled(ByteBuffer M, Vol g) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh, n = g.n
		boolean ends = d > 1
		ByteBuffer reach = ByteBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int tail = 0
		for (int i = 0; i < n; i++) {
			if (M.get(i) == FG) continue
			int z = Math.floorDiv(i, wh), rr = i - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
			if (x == 0 || x == w - 1 || y == 0 || y == h - 1 || (ends && (z == 0 || z == d - 1))) {
				reach.put(i, (byte) 1)
				q.put(tail++, i)
			}
		}
		int head = 0
		while (head < tail) {
			int j = q.get(head++)
			int z = Math.floorDiv(j, wh), rr = j - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
			if (x > 0) { int u = j - 1; if (M.get(u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
			if (x < w - 1) { int u = j + 1; if (M.get(u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
			if (y > 0) { int u = j - w; if (M.get(u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
			if (y < h - 1) { int u = j + w; if (M.get(u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
			if (z > 0) { int u = j - wh; if (M.get(u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
			if (z < d - 1) { int u = j + wh; if (M.get(u) != FG && reach.get(u) == (byte) 0) { reach.put(u, (byte) 1); q.put(tail++, u) } }
		}
		ByteBuffer out = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) out.put(i, (M.get(i) == FG || reach.get(i) == (byte) 0) ? FG : (byte) 0)
		return out
	}

	// Whether voxel i of M or one of its 26 neighbours is 255
	static boolean touches(ByteBuffer M, int i, Vol g) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh
		int z = Math.floorDiv(i, wh), rr = i - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
		for (int dz = -1; dz <= 1; dz++) {
			int zz = z + dz
			if (zz < 0 || zz >= d) continue
			for (int dy = -1; dy <= 1; dy++) {
				int yy = y + dy
				if (yy < 0 || yy >= h) continue
				for (int dx = -1; dx <= 1; dx++) {
					int xx = x + dx
					if (xx < 0 || xx >= w) continue
					if (M.get(zz * wh + yy * w + xx) == FG) return true
				}
			}
		}
		return false
	}

	static int root(IntBuffer parent, int a) {
		int r = a
		while (parent.get(r) != r) r = parent.get(r)
		while (parent.get(a) != r) { int nx = parent.get(a); parent.put(a, r); a = nx }
		return r
	}

	// ---------------------------------------------------------------- the outline

	/* regions' parts (parted), 26 neighbours: every voxel of T taken brightest
	 * first (then by index), one with no part beside it starting one, its peak;
	 * where two parts meet, the one whose peak stands under hd over the meeting
	 * voxel joins the one with the brighter peak; each voxel joins the part of
	 * its brightest neighbour taken before it. Writes the parts into P, 1..np
	 * in the raster order of their first voxel; returns np.
	 */
	static int parted(FloatBuffer V, ByteBuffer T, Vol g, double hd, IntBuffer P) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh, n = g.n
		int m = 0
		for (int i = 0; i < n; i++) if (T.get(i) == FG && !Float.isNaN(V.get(i))) m++
		LongBuffer K = LongBuffer.allocate(m)
		int j = 0
		for (int i = 0; i < n; i++) {
			if (T.get(i) != FG || Float.isNaN(V.get(i))) continue
			int s = Float.floatToIntBits(V.get(i))
			if (s < 0) s = s ^ 0x7fffffff
			K.put(j, ((((long) Integer.MAX_VALUE) - (long) s) << 31) | (long) i)
			j++
		}
		Arrays.sort(K.array())
		IntBuffer parent = IntBuffer.allocate(n)
		IntBuffer rank = IntBuffer.allocate(n)
		for (int i = 0; i < n; i++) parent.put(i, -1)
		IntBuffer roots = IntBuffer.allocate(26)
		for (int t = 0; t < m; t++) {
			int i = (int) (K.get(t) & 0x7fffffffL)
			double v = (double) V.get(i)
			int z = Math.floorDiv(i, wh), rr = i - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
			int c = 0
			int up = -1
			for (int dz = -1; dz <= 1; dz++) {
				int zz = z + dz
				if (zz < 0 || zz >= d) continue
				for (int dy = -1; dy <= 1; dy++) {
					int yy = y + dy
					if (yy < 0 || yy >= h) continue
					for (int dx = -1; dx <= 1; dx++) {
						int xx = x + dx
						if (xx < 0 || xx >= w || (dx == 0 && dy == 0 && dz == 0)) continue
						int jj = zz * wh + yy * w + xx
						if (parent.get(jj) < 0) continue
						if (up < 0 || rank.get(jj) < rank.get(up)) up = jj
						int r = root(parent, jj)
						boolean dup = false
						for (int a = 0; a < c; a++) if (roots.get(a) == r) dup = true
						if (!dup) { roots.put(c, r); c++ }
					}
				}
			}
			rank.put(i, t)
			if (c == 0) { parent.put(i, i); continue }
			int r0 = roots.get(0)
			for (int a = 1; a < c; a++) if (rank.get(roots.get(a)) < rank.get(r0)) r0 = roots.get(a)
			for (int a = 0; a < c; a++) {
				int r = roots.get(a)
				if (r == r0) continue
				int pk = (int) (K.get(rank.get(r)) & 0x7fffffffL)
				if ((double) V.get(pk) - v < hd) parent.put(r, r0)
			}
			parent.put(i, root(parent, up))
		}
		IntBuffer lab = IntBuffer.allocate(n)
		int np = 0
		for (int i = 0; i < n; i++) {
			P.put(i, 0)
			if (parent.get(i) < 0) continue
			int r = root(parent, i)
			int l = lab.get(r)
			if (l == 0) { np++; l = np; lab.put(r, l) }
			P.put(i, l)
		}
		return np
	}

	// regions' extend with own zones: the parts grown, as a 0/255 mask with cavities filled
	static ByteBuffer extend(FloatBuffer V, IntBuffer C, int k, Vol g, double bg, double extent) {
		int n = g.n
		IntBuffer L = grown(V, C, k, g, bg, extent, true)
		ByteBuffer out = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) out.put(i, L.get(i) > 0 ? FG : (byte) 0)
		return filled(out, g)
	}

	/* regions' grown: each candidate's floor bg + extent x (its 95th percentile
	 * - bg); its voxels at or above the floor seed a flood, bright first, over
	 * every voxel at or above the floor of the label reaching it. With own,
	 * each label grows only in its own zone: its region of C, and outside every
	 * region the voxels nearest to it. A NaN voxel is never flooded.
	 */
	static IntBuffer grown(FloatBuffer V, IntBuffer C, int k, Vol g, double bg, double extent, boolean own) {
		int n = g.n
		IntBuffer area = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) { int c = C.get(i); if (c > 0) area.put(c, area.get(c) + 1) }
		IntBuffer at = IntBuffer.allocate(k + 2)
		for (int c = 1; c <= k; c++) at.put(c + 1, at.get(c) + area.get(c))
		int tot = at.get(k + 1)
		FloatBuffer vals = FloatBuffer.allocate(Math.max(tot, 1))
		IntBuffer fillAt = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c == 0) continue
			vals.put(at.get(c) + fillAt.get(c), V.get(i))
			fillAt.put(c, fillAt.get(c) + 1)
		}
		float[] arr = vals.array()
		FloatBuffer floors = FloatBuffer.allocate(k + 1)
		for (int c = 1; c <= k; c++) {
			int a = at.get(c), b = at.get(c + 1)
			Arrays.sort(arr, a, b)
			int p = a + (int) Math.floor(0.95d * (double) (b - a - 1))
			double top = (double) vals.get(p)
			floors.put(c, (float) (bg + extent * (top - bg)))
		}
		IntBuffer L = IntBuffer.allocate(n)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c > 0 && V.get(i) >= floors.get(c)) L.put(i, c)
		}
		ByteBuffer all = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) all.put(i, Float.isNaN(V.get(i)) ? (byte) 0 : FG)
		IntBuffer alt = levels(V, all, n, true)
		IntBuffer zone = null
		if (own) {
			zone = IntBuffer.allocate(n)
			ByteBuffer F0 = ByteBuffer.allocate(n)
			for (int i = 0; i < n; i++) if (C.get(i) > 0) F0.put(i, FG)
			DoubleBuffer D2 = DoubleBuffer.allocate(n)
			IntBuffer NI = IntBuffer.allocate(n)
			nearest(F0, g, D2, NI)
			for (int i = 0; i < n; i++) {
				int c = C.get(i)
				if (c == 0 && NI.get(i) >= 0) c = C.get(NI.get(i))
				zone.put(i, c)
			}
		}
		flood(all, alt, L, g, V, floors, zone)
		return L
	}

	/* regions' steepest: the share of each nucleus's own height at which the
	 * column's nucleus edges are steepest, its gradient's z term a central
	 * difference over s, read off the stack's faces (its four sides, and its
	 * ends when it has more than one plane; on one plane the z term is 0).
	 * Each candidate of at least minVox grown at OUTLINE_LOW; binned by level
	 * as a share of its height, the bin whose mean gradient over the height is
	 * largest, refined by a parabola, clamped, pulled toward OUTLINE_FALLBACK by
	 * n / (n + OUTLINE_PRIOR).
	 */
	static double steepest(FloatBuffer V, IntBuffer C, int k, Vol g, double bg, int minVox) {
		int w = g.w, h = g.h, wh = g.wh, n = g.n
		IntBuffer area = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) { int c = C.get(i); if (c > 0) area.put(c, area.get(c) + 1) }
		IntBuffer keep = IntBuffer.allocate(k + 1)
		int m = 0
		for (int c = 1; c <= k; c++) if (area.get(c) >= minVox) { m++; keep.put(c, m) }
		if (m == 0) return OUTLINE_FALLBACK
		IntBuffer K = IntBuffer.allocate(n)
		for (int i = 0; i < n; i++) { int c = C.get(i); if (c > 0) K.put(i, keep.get(c)) }
		FloatBuffer top = p95Of(V, K, m, n)
		IntBuffer L = grown(V, K, m, g, bg, OUTLINE_LOW, false)
		int nb = (int) Math.round(1.0d / OUTLINE_BIN)
		int b0 = (int) Math.round(OUTLINE_LOW / OUTLINE_BIN)
		DoubleBuffer sums = DoubleBuffer.allocate(nb)
		IntBuffer cnts = IntBuffer.allocate(nb)
		boolean stack = g.d > 1
		int z0 = stack ? 1 : 0, z1 = stack ? g.d - 2 : 0
		for (int z = z0; z <= z1; z++) {
			for (int y = 1; y < h - 1; y++) {
				for (int x = 1; x < w - 1; x++) {
					int i = z * wh + y * w + x
					int c = L.get(i)
					if (c == 0) continue
					double hgt = (double) top.get(c) - bg
					if (!(hgt > 1e-6d)) hgt = 1e-6d
					double gx = 0.5d * ((double) V.get(i + 1) - (double) V.get(i - 1))
					double gy = 0.5d * ((double) V.get(i + w) - (double) V.get(i - w))
					double gz = stack ? 0.5d * ((double) V.get(i + wh) - (double) V.get(i - wh)) / g.s : 0.0d
					double s = ((double) V.get(i) - bg) / hgt
					int b = (int) Math.floor(s / OUTLINE_BIN)
					if (b < b0 || b >= nb) continue
					sums.put(b, sums.get(b) + Math.sqrt(gx * gx + gy * gy + gz * gz) / hgt)
					cnts.put(b, cnts.get(b) + 1)
				}
			}
		}
		DoubleBuffer mean = DoubleBuffer.allocate(nb)
		int best = 0
		for (int b = 0; b < nb; b++) {
			mean.put(b, cnts.get(b) >= OUTLINE_MIN_PX ? sums.get(b) / (double) cnts.get(b) : -1.0d)
			if (mean.get(b) > mean.get(best)) best = b
		}
		if (!(mean.get(best) > 0.0d)) return OUTLINE_FALLBACK
		double share = ((double) best + 0.5d) * OUTLINE_BIN
		if (best > 0 && best < nb - 1 && mean.get(best - 1) > 0.0d && mean.get(best + 1) > 0.0d) {
			double a = mean.get(best - 1), bm = mean.get(best), cm = mean.get(best + 1)
			double den = a - 2.0d * bm + cm
			if (den < 0.0d) share += OUTLINE_BIN * 0.5d * (a - cm) / den
		}
		share = Math.min(Math.max(share, OUTLINE_CLAMP_LO), OUTLINE_CLAMP_HI)
		return OUTLINE_FALLBACK + (share - OUTLINE_FALLBACK) * (double) m / ((double) m + OUTLINE_PRIOR)
	}

	/* regions' leftover: what the outlines E left of the candidates T, opened
	 * over the ball of radius r, in 26-connected pieces; each piece of at least
	 * minVox outlined at the extent of its own height, less every voxel
	 * touching E, is a nucleus when it keeps minVox voxels and a ball of
	 * LEFTOVER_FIT x the typical radius fits in it (the median over E's objects
	 * of at least minVox of each one's largest distance-map value). Returns E
	 * with them added, each with its cavities filled.
	 */
	static ByteBuffer leftover(FloatBuffer V, ByteBuffer T, ByteBuffer E, Vol g, double bg, double extent, int minVox, double r) {
		int n = g.n
		ByteBuffer B = ByteBuffer.allocate(n)
		boolean any = false
		for (int i = 0; i < n; i++) {
			boolean on = T.get(i) == FG && E.get(i) != FG
			B.put(i, on ? FG : (byte) 0)
			if (on) any = true
		}
		if (!any) return E
		if (r >= 0.5d) B = opened(B, g, r)
		ByteBuffer O = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) O.put(i, (B.get(i) == FG && T.get(i) == FG && E.get(i) != FG) ? FG : (byte) 0)
		IntBuffer P = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int np = labelComponents(O, P, q, g)
		if (np == 0) return E
		IntBuffer C = IntBuffer.allocate(n)
		int k = labelComponents(E, C, q, g)
		IntBuffer cArea = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) { int c = C.get(i); if (c > 0) cArea.put(c, cArea.get(c) + 1) }
		FloatBuffer ED = edmOf(E, g)
		FloatBuffer cMax = FloatBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) { int c = C.get(i); if (c > 0 && ED.get(i) > cMax.get(c)) cMax.put(c, ED.get(i)) }
		int nBig = 0
		for (int c = 1; c <= k; c++) if (cArea.get(c) >= minVox) nBig++
		if (nBig == 0) return E
		FloatBuffer R = FloatBuffer.allocate(nBig)
		int j = 0
		for (int c = 1; c <= k; c++) if (cArea.get(c) >= minVox) { R.put(j, cMax.get(c)); j++ }
		double need = LEFTOVER_FIT * (double) median(R, nBig)
		FloatBuffer top = p95Of(V, P, np, n)
		IntBuffer area = IntBuffer.allocate(np + 1)
		for (int i = 0; i < n; i++) { int p = P.get(i); if (p > 0) area.put(p, area.get(p) + 1) }
		FloatBuffer floors = FloatBuffer.allocate(np + 1)
		for (int p = 1; p <= np; p++) floors.put(p, (float) (bg + extent * ((double) top.get(p) - bg)))
		ByteBuffer NB = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) {
			int p = P.get(i)
			if (p == 0 || area.get(p) < minVox) continue
			float f = V.get(i)
			if (Float.isNaN(f) || f < floors.get(p)) continue
			if (touches(E, i, g)) continue
			NB.put(i, FG)
		}
		FloatBuffer ND = edmOf(NB, g)
		IntBuffer cnt = IntBuffer.allocate(np + 1)
		FloatBuffer pMax = FloatBuffer.allocate(np + 1)
		for (int i = 0; i < n; i++) {
			if (NB.get(i) != FG) continue
			int p = P.get(i)
			cnt.put(p, cnt.get(p) + 1)
			if (ND.get(i) > pMax.get(p)) pMax.put(p, ND.get(i))
		}
		ByteBuffer A = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) {
			if (NB.get(i) != FG) continue
			int p = P.get(i)
			if (cnt.get(p) >= minVox && (double) pMax.get(p) >= need) A.put(i, FG)
		}
		A = filled(A, g)
		ByteBuffer out = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) out.put(i, (E.get(i) == FG || A.get(i) == FG) ? FG : (byte) 0)
		return out
	}

	// Each of labels 1..k of L: its 95th percentile of V, as regions takes it
	static FloatBuffer p95Of(FloatBuffer V, IntBuffer L, int k, int n) {
		IntBuffer area = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) { int c = L.get(i); if (c > 0) area.put(c, area.get(c) + 1) }
		IntBuffer at = IntBuffer.allocate(k + 2)
		for (int c = 1; c <= k; c++) at.put(c + 1, at.get(c) + area.get(c))
		FloatBuffer vals = FloatBuffer.allocate(Math.max(at.get(k + 1), 1))
		IntBuffer fillAt = IntBuffer.allocate(k + 1)
		for (int i = 0; i < n; i++) {
			int c = L.get(i)
			if (c == 0) continue
			vals.put(at.get(c) + fillAt.get(c), V.get(i))
			fillAt.put(c, fillAt.get(c) + 1)
		}
		float[] arr = vals.array()
		FloatBuffer out = FloatBuffer.allocate(k + 1)
		for (int c = 1; c <= k; c++) {
			int a = at.get(c), b = at.get(c + 1)
			Arrays.sort(arr, a, b)
			out.put(c, vals.get(a + (int) Math.floor(0.95d * (double) (b - a - 1))))
		}
		return out
	}

	// ---------------------------------------------------------------- the trim

	/* regions' trim: the regions of M (labelled 1..k in C) opened over the ball
	 * of radius r, kept inside M; of the pieces that leaves, those under
	 * TRIM_DIM of their region's brightest piece's height (95th percentile -
	 * bg) dropped. Returns a 0/255 mask.
	 */
	static ByteBuffer trimmed(ByteBuffer M, IntBuffer C, int k, FloatBuffer V, Vol g, double bg, double r) {
		int n = g.n
		ByteBuffer B = opened(M, g, r)
		ByteBuffer O = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) O.put(i, (B.get(i) == FG && M.get(i) == FG) ? FG : (byte) 0)
		IntBuffer P = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int np = labelComponents(O, P, q, g)
		ByteBuffer out = ByteBuffer.allocate(n)
		if (np == 0) return out
		FloatBuffer top = p95Of(V, P, np, n)
		IntBuffer owner = IntBuffer.allocate(np + 1)
		for (int i = 0; i < n; i++) { int p = P.get(i); if (p > 0) owner.put(p, C.get(i)) }
		DoubleBuffer best = DoubleBuffer.allocate(k + 1)
		for (int p = 1; p <= np; p++) {
			int c = owner.get(p)
			double v = (double) top.get(p) - bg
			if (v > best.get(c)) best.put(c, v)
		}
		ByteBuffer keep = ByteBuffer.allocate(np + 1)
		for (int p = 1; p <= np; p++) {
			double v = (double) top.get(p) - bg
			if (v >= TRIM_DIM * best.get(owner.get(p))) keep.put(p, (byte) 1)
		}
		for (int i = 0; i < n; i++) { int p = P.get(i); if (p > 0 && keep.get(p) == (byte) 1) out.put(i, FG) }
		return out
	}

	// ---------------------------------------------------------------- the split

	/* regions' shape split: the dark surfaces across the objects of M cut
	 * (darkLines), the distance map of the cut mask, its maxima at the
	 * prominence seeding a flood from the peaks down over M, the cut surfaces
	 * last; an object no maximum reached keeps a label of its own; pieces
	 * under minVox merge into the neighbour they share the most faces with.
	 * Returns the pieces as a 0/255 mask, a voxel's width between neighbours.
	 */
	static ByteBuffer shapeSplit(ByteBuffer M, IntBuffer C, int k, FloatBuffer V, Vol g, double bg, double prom, int minVox, double cutR) {
		int n = g.n
		ByteBuffer S = darkLines(M, C, k, V, g, bg, cutR)
		FloatBuffer edm = edmOf(S, g)
		ByteBuffer pts = maxima(edm, g, prom)
		IntBuffer L = IntBuffer.allocate(n)
		int seeds = 0
		for (int i = 0; i < n; i++) {
			if (pts.get(i) == FG && M.get(i) == FG) { seeds++; L.put(i, seeds) }
		}
		IntBuffer alt = levels(edm, M, n, true)
		flood(M, alt, L, g, null, null, null)
		int nextLab = seeds
		IntBuffer own = IntBuffer.allocate(n + 1)
		for (int i = 0; i < n; i++) {
			if (M.get(i) != FG || L.get(i) != 0) continue
			int c = C.get(i)
			if (own.get(c) == 0) { nextLab++; own.put(c, nextLab) }
			L.put(i, own.get(c))
		}
		IntBuffer parent = IntBuffer.allocate(nextLab + 1)
		for (int a = 0; a <= nextLab; a++) parent.put(a, a)
		if (minVox > 0) mergeSmall(L, parent, g, nextLab, minVox)
		for (int i = 0; i < n; i++) { int a = L.get(i); if (a > 0) L.put(i, root(parent, a)) }
		ByteBuffer out = ByteBuffer.allocate(n)
		drawPieces(L, out, g)
		return out
	}

	/* regions' dark lines, as surfaces: the landscape closed (a maximum then a
	 * minimum over the ball of radius r), less the landscape, is how far each
	 * voxel lies under the bright on either side of it; a voxel of a region
	 * lying more than CUT_DEPTH of that region's height under it is on a dark
	 * surface and leaves the mask, the cavities that leaves filled again (a
	 * nucleolus is enclosed and comes back), and a cut piece whose box spans
	 * under 2r goes back too (a notch): its diagonal from its x and y spans
	 * in voxels and its z span as (z1 - z0) x s, so a piece on one plane is
	 * judged by its xy span alone, as on a field. Returns the cut mask, inside M.
	 */
	static ByteBuffer darkLines(ByteBuffer M, IntBuffer C, int k, FloatBuffer V, Vol g, double bg, double r) {
		int w = g.w, wh = g.wh, n = g.n
		ByteBuffer S = ByteBuffer.allocate(n)
		if (r < 0.5d || k == 0) {
			for (int i = 0; i < n; i++) S.put(i, M.get(i))
			return S
		}
		FloatBuffer Z = rank3d(rank3d(V, g, r, true), g, r, false)
		FloatBuffer top = p95Of(V, C, k, n)
		for (int i = 0; i < n; i++) {
			int c = C.get(i)
			if (c == 0 || M.get(i) != FG) continue
			double hgt = (double) top.get(c) - bg
			if (!(hgt > 0.0d)) hgt = 1e-6d
			double under = (double) Z.get(i) - (double) V.get(i)
			if (!(under > CUT_DEPTH * hgt)) S.put(i, FG)
		}
		S = filled(S, g)
		for (int i = 0; i < n; i++) if (M.get(i) != FG) S.put(i, (byte) 0)
		ByteBuffer R = ByteBuffer.allocate(n)
		for (int i = 0; i < n; i++) if (M.get(i) == FG && S.get(i) != FG) R.put(i, FG)
		IntBuffer P = IntBuffer.allocate(n)
		IntBuffer q = IntBuffer.allocate(n)
		int np = labelComponents(R, P, q, g)
		if (np == 0) return S
		IntBuffer x0 = IntBuffer.allocate(np + 1), x1 = IntBuffer.allocate(np + 1)
		IntBuffer y0 = IntBuffer.allocate(np + 1), y1 = IntBuffer.allocate(np + 1)
		IntBuffer z0 = IntBuffer.allocate(np + 1), z1 = IntBuffer.allocate(np + 1)
		for (int p = 1; p <= np; p++) { x0.put(p, w); y0.put(p, g.h); z0.put(p, g.d); x1.put(p, -1); y1.put(p, -1); z1.put(p, -1) }
		for (int i = 0; i < n; i++) {
			int p = P.get(i)
			if (p == 0) continue
			int z = Math.floorDiv(i, wh), rr = i - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
			if (x < x0.get(p)) x0.put(p, x)
			if (x > x1.get(p)) x1.put(p, x)
			if (y < y0.get(p)) y0.put(p, y)
			if (y > y1.get(p)) y1.put(p, y)
			if (z < z0.get(p)) z0.put(p, z)
			if (z > z1.get(p)) z1.put(p, z)
		}
		ByteBuffer back = ByteBuffer.allocate(np + 1)
		for (int p = 1; p <= np; p++) {
			double dx = (double) (x1.get(p) - x0.get(p) + 1), dy = (double) (y1.get(p) - y0.get(p) + 1)
			double dz = (double) (z1.get(p) - z0.get(p)) * g.s
			if (Math.sqrt(dx * dx + dy * dy + dz * dz) < 2.0d * r) back.put(p, (byte) 1)
		}
		for (int i = 0; i < n; i++) { int p = P.get(i); if (p > 0 && back.get(p) == (byte) 1) S.put(i, FG) }
		return S
	}

	/* Merges every piece under minVox into the neighbour it shares the most
	 * 26-adjacent voxel pairs with (then the larger, then the lower label),
	 * smallest first, as regions' mergeSmall does with no nucleus rule (the
	 * finder's pieces are nuclei). Returns the merges.
	 */
	static int mergeSmall(IntBuffer L, IntBuffer parent, Vol g, int nLab, int minVox) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh, n = g.n
		IntBuffer area = IntBuffer.allocate(nLab + 1)
		for (int i = 0; i < n; i++) { int a = L.get(i); if (a > 0) area.put(a, area.get(a) + 1) }
		// borders: each 26-adjacent pair counted once (the 13 neighbours after a voxel in raster order)
		HashMap<Integer, HashMap<Integer, Integer>> nb = new HashMap<Integer, HashMap<Integer, Integer>>()
		for (int i = 0; i < n; i++) {
			int a = L.get(i)
			if (a <= 0) continue
			int z = Math.floorDiv(i, wh), rr = i - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
			if (x < w - 1) addBorder(nb, a, L.get(i + 1))
			if (y < h - 1) {
				int dn = i + w
				if (x > 0) addBorder(nb, a, L.get(dn - 1))
				addBorder(nb, a, L.get(dn))
				if (x < w - 1) addBorder(nb, a, L.get(dn + 1))
			}
			if (z < d - 1) {
				for (int dy = -1; dy <= 1; dy++) {
					int yy = y + dy
					if (yy < 0 || yy >= h) continue
					for (int dx = -1; dx <= 1; dx++) {
						int xx = x + dx
						if (xx < 0 || xx >= w) continue
						addBorder(nb, a, L.get((z + 1) * wh + yy * w + xx))
					}
				}
			}
		}
		PriorityQueue<Long> pq = new PriorityQueue<Long>()
		for (int a = 1; a <= nLab; a++) {
			int ar = area.get(a)
			if (ar > 0 && ar < minVox) pq.add(Long.valueOf(((long) ar << 32) | (long) a))
		}
		int merges = 0
		while (!pq.isEmpty()) {
			long e = pq.poll().longValue()
			int a = (int) (e & 0xffffffffL), ar = (int) (e >>> 32)
			if (parent.get(a) != a || area.get(a) != ar) continue
			if (ar >= minVox) break
			HashMap<Integer, Integer> na = nb.get(Integer.valueOf(a))
			if (na == null || na.isEmpty()) continue
			int best = -1, bestB = -1, bestA = -1
			for (Map.Entry<Integer, Integer> en : na.entrySet()) {
				int b = en.getKey().intValue(), bl = en.getValue().intValue(), ba = area.get(b)
				if (bl > bestB || (bl == bestB && (ba > bestA || (ba == bestA && b < best)))) { best = b; bestB = bl; bestA = ba }
			}
			if (best < 0) continue
			parent.put(a, best)
			area.put(best, area.get(best) + ar)
			area.put(a, 0)
			HashMap<Integer, Integer> nbest = nb.get(Integer.valueOf(best))
			nbest.remove(Integer.valueOf(a))
			for (Map.Entry<Integer, Integer> en : na.entrySet()) {
				int c = en.getKey().intValue()
				if (c == best) continue
				int cl = en.getValue().intValue()
				HashMap<Integer, Integer> nc = nb.get(Integer.valueOf(c))
				nc.remove(Integer.valueOf(a))
				Integer old = nc.get(Integer.valueOf(best))
				nc.put(Integer.valueOf(best), Integer.valueOf(cl + (old == null ? 0 : old.intValue())))
				Integer ob = nbest.get(Integer.valueOf(c))
				nbest.put(Integer.valueOf(c), Integer.valueOf(cl + (ob == null ? 0 : ob.intValue())))
			}
			nb.remove(Integer.valueOf(a))
			merges++
			int nar = area.get(best)
			if (nar < minVox) pq.add(Long.valueOf(((long) nar << 32) | (long) best))
		}
		return merges
	}

	static void addBorder(HashMap<Integer, HashMap<Integer, Integer>> nb, int a, int b) {
		if (b <= 0 || b == a) return
		bump(nb, a, b)
		bump(nb, b, a)
	}

	static void bump(HashMap<Integer, HashMap<Integer, Integer>> nb, int a, int b) {
		HashMap<Integer, Integer> m = nb.get(Integer.valueOf(a))
		if (m == null) { m = new HashMap<Integer, Integer>(); nb.put(Integer.valueOf(a), m) }
		Integer old = m.get(Integer.valueOf(b))
		m.put(Integer.valueOf(b), Integer.valueOf(old == null ? 1 : old.intValue() + 1))
	}

	// The labelled pieces of L into out as 0/255, less the voxels of a label
	// with a 26-neighbour of a higher one, so no two pieces are 26-connected
	static void drawPieces(IntBuffer L, ByteBuffer out, Vol g) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh, n = g.n
		for (int i = 0; i < n; i++) {
			int a = L.get(i)
			boolean on = a > 0
			if (on) {
				int z = Math.floorDiv(i, wh), rr = i - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
				for (int dz = -1; dz <= 1 && on; dz++) {
					int zz = z + dz
					if (zz < 0 || zz >= d) continue
					for (int dy = -1; dy <= 1 && on; dy++) {
						int yy = y + dy
						if (yy < 0 || yy >= h) continue
						for (int dx = -1; dx <= 1; dx++) {
							int xx = x + dx
							if (xx < 0 || xx >= w) continue
							if (L.get(zz * wh + yy * w + xx) > a) { on = false; break }
						}
					}
				}
			}
			out.put(i, on ? FG : (byte) 0)
		}
	}

	// ---------------------------------------------------------------- floods

	// The landscape as levels 0..NLEV-1 over its range inside the mask; negate
	// floods the bright end first. Outside the mask, and NaN, the top level.
	static IntBuffer levels(FloatBuffer V, ByteBuffer M, int n, boolean negate) {
		int ns = slabCount(n, VOX_GRAIN)
		DoubleBuffer part = DoubleBuffer.allocate(2 * ns)
		par(n, ns, new Slabs() {
			void slab(int a, int b, int t) { levelRangeSlab(V, M, negate, part, t, a, b) }
		})
		double lo = Double.POSITIVE_INFINITY, hi = Double.NEGATIVE_INFINITY
		for (int t = 0; t < ns; t++) {
			if (part.get(2 * t) < lo) lo = part.get(2 * t)
			if (part.get(2 * t + 1) > hi) hi = part.get(2 * t + 1)
		}
		IntBuffer A = IntBuffer.allocate(n)
		double low = lo, span = hi - lo
		par(n, ns, new Slabs() {
			void slab(int a, int b, int t) { levelSlab(V, M, negate, low, span, A, a, b) }
		})
		return A
	}

	static void levelRangeSlab(FloatBuffer V, ByteBuffer M, boolean negate, DoubleBuffer part, int t, int i0, int i1) {
		double lo = Double.POSITIVE_INFINITY, hi = Double.NEGATIVE_INFINITY
		for (int i = i0; i < i1; i++) {
			if (M.get(i) != FG) continue
			float f = V.get(i)
			if (Float.isNaN(f)) continue
			double v = negate ? -(double) f : (double) f
			if (v < lo) lo = v
			if (v > hi) hi = v
		}
		part.put(2 * t, lo)
		part.put(2 * t + 1, hi)
	}

	static void levelSlab(FloatBuffer V, ByteBuffer M, boolean negate, double lo, double span, IntBuffer A, int i0, int i1) {
		for (int i = i0; i < i1; i++) {
			if (M.get(i) != FG) { A.put(i, NLEV - 1); continue }
			float f = V.get(i)
			if (Float.isNaN(f) || !(span > 0.0d)) { A.put(i, Float.isNaN(f) ? NLEV - 1 : 0); continue }
			double v = negate ? -(double) f : (double) f
			int lev = (int) ((v - lo) / span * (double) (NLEV - 1))
			if (lev < 0) lev = 0
			if (lev > NLEV - 1) lev = NLEV - 1
			A.put(i, lev)
		}
	}

	/* Meyer's flood from the labelled voxels of L, inside the mask, 26
	 * neighbours (z, then y, then x, each -1 to 1). With floors, a voxel joins
	 * label k only at vals >= floors[k]; with own, a voxel own labels (over 0)
	 * is entered only by that label. Every seed voxel is queued at level 0.
	 */
	static void flood(ByteBuffer M, IntBuffer alt, IntBuffer L, Vol g, FloatBuffer vals, FloatBuffer floors, IntBuffer own) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh, n = g.n
		HQueue Q = new HQueue(n)
		for (int i = 0; i < n; i++) if (L.get(i) > 0) Q.push(i, 0)
		// the 26 offsets in the loops' order, for a voxel off the stack's faces
		IntBuffer OFF = IntBuffer.allocate(26)
		int ne = 0
		for (int dz = -1; dz <= 1; dz++) for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) {
			if (dx == 0 && dy == 0 && dz == 0) continue
			OFF.put(ne, dz * wh + dy * w + dx)
			ne++
		}
		while (true) {
			int p = Q.pop()
			if (p < 0) break
			int k = L.get(p)
			int z = Math.floorDiv(p, wh), rr = p - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
			if (x > 0 && x < w - 1 && y > 0 && y < h - 1 && z > 0 && z < d - 1) {
				floodInner(M, alt, L, Q, OFF, p, k, vals, floors, own)
				continue
			}
			for (int dz = -1; dz <= 1; dz++) {
				int zz = z + dz
				if (zz < 0 || zz >= d) continue
				for (int dy = -1; dy <= 1; dy++) {
					int yy = y + dy
					if (yy < 0 || yy >= h) continue
					for (int dx = -1; dx <= 1; dx++) {
						int xx = x + dx
						if (xx < 0 || xx >= w || (dx == 0 && dy == 0 && dz == 0)) continue
						int j = zz * wh + yy * w + xx
						if (M.get(j) != FG || L.get(j) != 0) continue
						if (own != null) { int b = own.get(j); if (b != 0 && b != k) continue }
						if (floors != null && vals.get(j) < floors.get(k)) continue
						L.put(j, k)
						Q.push(j, alt.get(j))
					}
				}
			}
		}
	}

	// flood's step from a voxel p off the stack's faces: its 26 neighbours in flood's order
	static void floodInner(ByteBuffer M, IntBuffer alt, IntBuffer L, HQueue Q, IntBuffer OFF, int p, int k, FloatBuffer vals, FloatBuffer floors,
			IntBuffer own) {
		for (int e = 0; e < 26; e++) {
			int j = p + OFF.get(e)
			if (M.get(j) != FG || L.get(j) != 0) continue
			if (own != null) { int b = own.get(j); if (b != 0 && b != k) continue }
			if (floors != null && vals.get(j) < floors.get(k)) continue
			L.put(j, k)
			Q.push(j, alt.get(j))
		}
	}

	// A hierarchical queue: one first-in-first-out list per level; a push below
	// the level being drained goes in at that level.
	static final class HQueue {
		IntBuffer head, tail, next
		int cur = 0, size = 0
		HQueue(int n) {
			head = IntBuffer.allocate(NLEV)
			tail = IntBuffer.allocate(NLEV)
			next = IntBuffer.allocate(n)
			for (int i = 0; i < NLEV; i++) { head.put(i, -1); tail.put(i, -1) }
		}
		void push(int p, int level) {
			int lev = level < cur ? cur : level
			next.put(p, -1)
			int t = tail.get(lev)
			if (t < 0) head.put(lev, p)
			else next.put(t, p)
			tail.put(lev, p)
			size++
		}
		int pop() {
			if (size == 0) return -1
			while (head.get(cur) < 0) cur++
			int p = head.get(cur)
			int nx = next.get(p)
			head.put(cur, nx)
			if (nx < 0) tail.put(cur, -1)
			size--
			return p
		}
	}

	// ---------------------------------------------------------------- distances

	/* For each voxel the squared distance, in xy pixels with z x s, to the
	 * nearest voxel of F (255), and which voxel that is: Felzenszwalb and
	 * Huttenlocher's lower envelope along z, then y, then x, a tie going to the
	 * lower coordinate, as Seeded split's nearest (whose first pass, a scan
	 * down each column, gives the envelope's answer). D2 is +infinity and NI
	 * -1 with none.
	 */
	static void nearest(ByteBuffer F, Vol g, DoubleBuffer D2, IntBuffer NI) {
		int n = g.n
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { nearestSeed(F, D2, NI, a, b) }
		})
		envelopes(D2, NI, g)
	}

	static void nearestSeed(ByteBuffer F, DoubleBuffer D2, IntBuffer NI, int i0, int i1) {
		for (int i = i0; i < i1; i++) {
			boolean on = F.get(i) == FG
			D2.put(i, on ? 0.0d : Double.POSITIVE_INFINITY)
			NI.put(i, on ? i : -1)
		}
	}

	/* nearest's three passes, each line alone (along z through every (x, y),
	 * then along y in each plane, then along x), each pass's lines shared out
	 * in slabs, each slab with its own scratch. NI null: the distances alone.
	 */
	static void envelopes(DoubleBuffer D2, IntBuffer NI, Vol g) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh
		if (d > 1) {
			par(wh, slabCount(wh, Math.max(1, Math.floorDiv(VOX_GRAIN, d))), new Slabs() {
				void slab(int a, int b, int t) { envelopeLines(D2, NI, g, 0, a, b) }
			})
		}
		par(d * w, slabCount(d * w, Math.max(1, Math.floorDiv(VOX_GRAIN, h))), new Slabs() {
			void slab(int a, int b, int t) { envelopeLines(D2, NI, g, 1, a, b) }
		})
		par(d * h, slabCount(d * h, rowGrain(g)), new Slabs() {
			void slab(int a, int b, int t) { envelopeLines(D2, NI, g, 2, a, b) }
		})
	}

	// Lines l0..l1-1 of one pass: 0 along z (line o = y w + x), 1 along y (line z w + x), 2 along x (line z h + y)
	static void envelopeLines(DoubleBuffer D2, IntBuffer NI, Vol g, int pass, int l0, int l1) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh
		int most = Math.max(w, Math.max(h, d))
		DoubleBuffer f = DoubleBuffer.allocate(most)
		IntBuffer fa = IntBuffer.allocate(most)
		IntBuffer v = IntBuffer.allocate(most)
		DoubleBuffer zb = DoubleBuffer.allocate(most + 1)
		for (int l = l0; l < l1; l++) {
			if (pass == 0) {
				envelope(D2, NI, l, wh, d, g.s * g.s, f, fa, v, zb)
			} else if (pass == 1) {
				int z = Math.floorDiv(l, w)
				envelope(D2, NI, z * wh + (l - z * w), w, h, 1.0d, f, fa, v, zb)
			} else {
				int z = Math.floorDiv(l, h)
				envelope(D2, NI, z * wh + (l - z * h) * w, 1, w, 1.0d, f, fa, v, zb)
			}
		}
	}

	// One line of nearest: L voxels from off, stride apart, spacing sqrt(a2); A null for the distances alone
	static void envelope(DoubleBuffer D, IntBuffer A, int off, int stride, int L, double a2, DoubleBuffer f, IntBuffer fa, IntBuffer v,
			DoubleBuffer zb) {
		boolean idx = A != null
		for (int q = 0; q < L; q++) {
			f.put(q, D.get(off + q * stride))
			if (idx) fa.put(q, A.get(off + q * stride))
		}
		int k = -1
		double s = 0.0d
		for (int q = 0; q < L; q++) {
			double fq = f.get(q)
			if (Double.isInfinite(fq)) continue
			if (k < 0) {
				k = 0
				v.put(0, q)
				zb.put(0, Double.NEGATIVE_INFINITY)
				zb.put(1, Double.POSITIVE_INFINITY)
				continue
			}
			while (true) {
				int vk = v.get(k)
				double fv = f.get(vk)
				s = ((fq + a2 * (double) q * (double) q) - (fv + a2 * (double) vk * (double) vk)) / (2.0d * a2 * (double) q - 2.0d * a2 * (double) vk)
				if (s <= zb.get(k)) { k--; continue }
				break
			}
			k++
			v.put(k, q)
			zb.put(k, s)
			zb.put(k + 1, Double.POSITIVE_INFINITY)
		}
		if (k < 0) return
		int kk = 0
		for (int p = 0; p < L; p++) {
			while (zb.get(kk + 1) < (double) p) kk++
			int vq = v.get(kk)
			D.put(off + p * stride, a2 * (double) (p - vq) * (double) (p - vq) + f.get(vq))
			if (idx) A.put(off + p * stride, fa.get(vq))
		}
	}

	/* The distance map of a 0/255 mask: each 255 voxel's distance to the
	 * nearest 0 voxel, in xy pixels with z x s, exact, as a float; past the
	 * stack's faces is not background (ImageJ's EDM.makeFloatEDM(mask, 0,
	 * false) on a plane). A mask with no background gives every voxel the
	 * stack's diagonal. nearest's distances, without which voxel is nearest.
	 */
	static FloatBuffer edmOf(ByteBuffer M, Vol g) {
		int n = g.n
		DoubleBuffer D2 = DoubleBuffer.allocate(n)
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { edmSeed(M, D2, a, b) }
		})
		envelopes(D2, null, g)
		double far = Math.sqrt((double) g.w * (double) g.w + (double) g.h * (double) g.h + (double) g.d * (double) g.d * g.s * g.s)
		FloatBuffer E = FloatBuffer.allocate(n)
		par(n, slabCount(n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { edmRoot(M, D2, E, far, a, b) }
		})
		return E
	}

	// The background (not 255) at 0, the rest at +infinity
	static void edmSeed(ByteBuffer M, DoubleBuffer D2, int i0, int i1) {
		for (int i = i0; i < i1; i++) D2.put(i, M.get(i) == FG ? Double.POSITIVE_INFINITY : 0.0d)
	}

	static void edmRoot(ByteBuffer M, DoubleBuffer D2, FloatBuffer E, double far, int i0, int i1) {
		for (int i = i0; i < i1; i++) {
			if (M.get(i) != FG) continue
			double d2 = D2.get(i)
			E.put(i, (float) (Double.isInfinite(d2) ? far : Math.sqrt(d2)))
		}
	}

	// ---------------------------------------------------------------- maxima

	/* MaximumFinder.findMaxima(edm, prominence, NO_THRESHOLD, SINGLE_POINTS,
	 * false, true) made 3D, line for line from ImageJ 1.54p's bytecode, the
	 * eight directions made the 26 neighbours (NBX, NBY, NBZ): a distance map's
	 * maxima, each standing at least the prominence over every path to a higher
	 * one, as single points (255; 0 elsewhere). Its true ridge heights
	 * (trueHeights), its sort of the candidates by height in 2e9 steps, its
	 * flood of each from the highest down within the prominence, a sorting
	 * error redone, and the point of a plateau nearest the mean of its equal
	 * points (z x s), the first in the flood's list on a tie.
	 */
	static ByteBuffer maxima(FloatBuffer E, Vol g, double prom) {
		int n = g.n
		ByteBuffer out = ByteBuffer.allocate(n)
		int ns = slabCount(n, VOX_GRAIN)
		FloatBuffer part = FloatBuffer.allocate(2 * ns)
		par(n, ns, new Slabs() {
			void slab(int a, int b, int t) { floatRangeSlab(E, part, t, a, b) }
		})
		float gMin = Float.MAX_VALUE, gMax = -Float.MAX_VALUE
		for (int t = 0; t < ns; t++) {
			if (part.get(2 * t) < gMin) gMin = part.get(2 * t)
			if (part.get(2 * t + 1) > gMax) gMax = part.get(2 * t + 1)
		}
		if (!(gMax > gMin)) return out
		FloatBuffer TE = trueHeights(E, g)
		ByteBuffer types = ByteBuffer.allocate(n)
		IntBuffer cnt = IntBuffer.allocate(ns)
		float low = gMin
		par(n, ns, new Slabs() {
			void slab(int a, int b, int t) { cnt.put(t, candidateSlab(E, TE, types, low, g, a, b)) }
		})
		int nMax = 0
		IntBuffer at = IntBuffer.allocate(ns)
		for (int t = 0; t < ns; t++) { at.put(t, nMax); nMax += cnt.get(t) }
		if (nMax == 0) return out
		float span = (float) (gMax - gMin)
		float vFactor = (float) (2.0e9d / (double) span)
		LongBuffer MP = LongBuffer.allocate(nMax)
		par(n, ns, new Slabs() {
			void slab(int a, int b, int t) { candidateList(TE, types, low, vFactor, MP, at.get(t), a, b) }
		})
		Arrays.sort(MP.array())
		maximaFlood(E, TE, types, MP, nMax, g, prom)
		par(n, ns, new Slabs() {
			void slab(int a, int b, int t) { maxPointSlab(types, out, a, b) }
		})
		return out
	}

	static void floatRangeSlab(FloatBuffer E, FloatBuffer part, int t, int i0, int i1) {
		float lo = Float.MAX_VALUE, hi = -Float.MAX_VALUE
		for (int i = i0; i < i1; i++) {
			float v = E.get(i)
			if (v < lo) lo = v
			if (v > hi) hi = v
		}
		part.put(2 * t, lo)
		part.put(2 * t + 1, hi)
	}

	/* Marks MaximumFinder's candidates in [i0, i1): no neighbour higher in both
	 * the distance and the true height; their count. */
	static int candidateSlab(FloatBuffer E, FloatBuffer TE, ByteBuffer types, float gMin, Vol g, int i0, int i1) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh
		int c = 0
		for (int i = i0; i < i1; i++) {
			float v = E.get(i)
			if (v == gMin) continue
			float vTrue = TE.get(i)
			int z = Math.floorDiv(i, wh), rr = i - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
			boolean isMax = true
			for (int e = 0; e < 26; e++) {
				int xx = x + NBX.get(e), yy = y + NBY.get(e), zz = z + NBZ.get(e)
				if (xx < 0 || xx >= w || yy < 0 || yy >= h || zz < 0 || zz >= d) continue
				int j = zz * wh + yy * w + xx
				if (E.get(j) > v && TE.get(j) > vTrue) { isMax = false; break }
			}
			if (isMax) { types.put(i, (byte) MF_MAXIMUM); c++ }
		}
		return c
	}

	static void candidateList(FloatBuffer TE, ByteBuffer types, float gMin, float vFactor, LongBuffer MP, int at, int i0, int i1) {
		int im = at
		for (int i = i0; i < i1; i++) {
			if (types.get(i) != (byte) MF_MAXIMUM) continue
			float above = (float) (TE.get(i) - gMin)
			int iValue = (int) (float) (above * vFactor)
			MP.put(im, (((long) iValue) << 32) | (long) i)
			im++
		}
	}

	static void maxPointSlab(ByteBuffer types, ByteBuffer out, int i0, int i1) {
		for (int i = i0; i < i1; i++) if ((types.get(i) & MF_MAX_POINT) != 0) out.put(i, FG)
	}

	/* The flood of each candidate from the highest down, in order: serial. */
	static void maximaFlood(FloatBuffer E, FloatBuffer TE, ByteBuffer types, LongBuffer MP, int nMax, Vol g, double prom) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh, n = g.n
		float maxSortingError = (float) (1.1f * EDM_HALF_DIAG)
		float tol = (float) prom
		IntBuffer pList = IntBuffer.allocate(n)
		// each neighbour's offset, for a point off the stack's faces (no bounds to check)
		IntBuffer NOFF = IntBuffer.allocate(26)
		for (int e = 0; e < 26; e++) NOFF.put(e, NBZ.get(e) * wh + NBY.get(e) * w + NBX.get(e))
		for (int iMax = nMax - 1; iMax >= 0; iMax--) {
			int offset0 = (int) MP.get(iMax)
			if ((types.get(offset0) & MF_PROCESSED) != 0) continue
			int z0 = Math.floorDiv(offset0, wh), r0 = offset0 - z0 * wh, y0 = Math.floorDiv(r0, w), x0 = r0 - y0 * w
			float v0 = TE.get(offset0)
			while (true) {
				pList.put(0, offset0)
				types.put(offset0, (byte) (types.get(offset0) | (MF_EQUAL | MF_LISTED)))
				int listLen = 1
				int listI = 0
				boolean sortingError = false
				boolean maxPossible = true
				double xEq = (double) x0, yEq = (double) y0, zEq = (double) z0
				int nEq = 1
				while (true) {
					int offset = pList.get(listI)
					int z = Math.floorDiv(offset, wh), rr = offset - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
					boolean inner = x > 0 && x < w - 1 && y > 0 && y < h - 1 && z > 0 && z < d - 1
					for (int e = 0; e < 26; e++) {
						int x2 = x + NBX.get(e), y2 = y + NBY.get(e), z2 = z + NBZ.get(e)
						int offset2
						if (inner) offset2 = offset + NOFF.get(e)
						else {
							if (x2 < 0 || x2 >= w || y2 < 0 || y2 >= h || z2 < 0 || z2 >= d) continue
							offset2 = z2 * wh + y2 * w + x2
						}
						if ((types.get(offset2) & MF_LISTED) != 0) continue
						if (E.get(offset2) <= 0.0f) continue
						if ((types.get(offset2) & MF_PROCESSED) != 0) { maxPossible = false; break }
						float v2 = TE.get(offset2)
						if (v2 > (float) (v0 + maxSortingError)) { maxPossible = false; break }
						else if (v2 >= (float) (v0 - tol)) {
							if (v2 > v0) {
								sortingError = true
								offset0 = offset2
								v0 = v2
								x0 = x2
								y0 = y2
								z0 = z2
							}
							pList.put(listLen, offset2)
							listLen++
							types.put(offset2, (byte) (types.get(offset2) | MF_LISTED))
							if (v2 == v0) {
								types.put(offset2, (byte) (types.get(offset2) | MF_EQUAL))
								xEq += (double) x2
								yEq += (double) y2
								zEq += (double) z2
								nEq++
							}
						}
					}
					listI++
					if (listI >= listLen) break
				}
				if (sortingError) {
					for (int a = 0; a < listLen; a++) types.put(pList.get(a), (byte) 0)
					continue
				}
				int resetMask = ~(maxPossible ? MF_LISTED : (MF_LISTED | MF_EQUAL))
				xEq /= (double) nEq
				yEq /= (double) nEq
				zEq /= (double) nEq
				double minDist2 = 1e20d
				int nearestI = 0
				for (int a = 0; a < listLen; a++) {
					int offset = pList.get(a)
					int z = Math.floorDiv(offset, wh), rr = offset - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
					types.put(offset, (byte) (types.get(offset) & resetMask))
					types.put(offset, (byte) (types.get(offset) | MF_PROCESSED))
					if (maxPossible) {
						types.put(offset, (byte) (types.get(offset) | MF_MAX_AREA))
						if ((types.get(offset) & MF_EQUAL) != 0) {
							double ez = (zEq - (double) z) * g.s
							double dist2 = (xEq - (double) x) * (xEq - (double) x) + (yEq - (double) y) * (yEq - (double) y) + ez * ez
							if (dist2 < minDist2) { minDist2 = dist2; nearestI = a }
						}
					}
				}
				if (maxPossible) {
					int offset = pList.get(nearestI)
					types.put(offset, (byte) (types.get(offset) | MF_MAX_POINT))
				}
				break
			}
		}
	}

	/* MaximumFinder's trueEdmHeight for every voxel: a voxel on the stack's
	 * sides, or at 0, keeps its value; otherwise, over each pair of opposite
	 * neighbours (its four on the plane, then the nine through the planes
	 * above and below where both are in the stack), the height the ridge can
	 * reach there (their mean plus the step where the voxel stands at least as
	 * high as both, else the lower plus the step; the step 1, sqrt(2), or the
	 * distance in xy pixels with z x s), the least of them and v + half a
	 * pixel's diagonal; v itself where the voxel is no ridge in any pair.
	 */
	static FloatBuffer trueHeights(FloatBuffer E, Vol g) {
		FloatBuffer T = FloatBuffer.allocate(g.n)
		FloatBuffer zStep = FloatBuffer.allocate(9)
		for (int e = 0; e < 9; e++) {
			int dx = NBX.get(8 + e), dy = NBY.get(8 + e)
			zStep.put(e, (float) Math.sqrt((double) (dx * dx + dy * dy) + g.s * g.s))
		}
		par(g.n, slabCount(g.n, VOX_GRAIN), new Slabs() {
			void slab(int a, int b, int t) { trueHeightSlab(E, T, zStep, g, a, b) }
		})
		return T
	}

	static void trueHeightSlab(FloatBuffer E, FloatBuffer T, FloatBuffer zStep, Vol g, int i0, int i1) {
		int w = g.w, h = g.h, d = g.d, wh = g.wh
		for (int i = i0; i < i1; i++) {
			float v = E.get(i)
			int z = Math.floorDiv(i, wh), rr = i - z * wh, y = Math.floorDiv(rr, w), x = rr - y * w
			if (x == 0 || y == 0 || x == w - 1 || y == h - 1 || v == 0.0f) { T.put(i, v); continue }
			float trueH = (float) (v + EDM_HALF_DIAG)
			boolean ridgeOrMax = false
			for (int e = 0; e < 4; e++) {
				int o = NBY.get(e) * w + NBX.get(e)
				float v1 = E.get(i + o)
				float v2 = E.get(i - o)
				float hh
				if (v >= v1 && v >= v2) {
					ridgeOrMax = true
					hh = (float) ((float) (v1 + v2) / 2.0f)
				} else {
					hh = Math.min(v1, v2)
				}
				hh = (float) (hh + (e % 2 == 0 ? 1.0f : SQRT2F))
				if (trueH > hh) trueH = hh
			}
			if (d > 1 && z > 0 && z < d - 1) {
				for (int e = 0; e < 9; e++) {
					int o = wh + NBY.get(8 + e) * w + NBX.get(8 + e)
					float v1 = E.get(i + o)
					float v2 = E.get(i - o)
					float hh
					if (v >= v1 && v >= v2) {
						ridgeOrMax = true
						hh = (float) ((float) (v1 + v2) / 2.0f)
					} else {
						hh = Math.min(v1, v2)
					}
					hh = (float) (hh + zStep.get(e))
					if (trueH > hh) trueH = hh
				}
			}
			if (!ridgeOrMax) trueH = v
			T.put(i, trueH)
		}
	}
}
