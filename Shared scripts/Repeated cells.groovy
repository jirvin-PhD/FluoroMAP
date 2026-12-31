/*
 * FluoroMAP's repeated cells check: a cell photographed twice, in two images of
 * one condition whose fields overlap, is found from its saved selections, and
 * the copy to move out of the analysis is named. Nothing is moved here: the
 * caller (Cell separation's RepeatedCellsCheck) moves the files.
 *
 * WHY NOT THE OUTLINES. Two acquisitions are not segmented alike: one real
 * repeat's two outlines overlap only 15%. What is the same in both is the
 * detail inside the cell, the mitochondria, the texture of the nucleus, the
 * camera's view of the same few microns. So two copies are compared by the
 * fine detail of their pixels, at the place the two fields overlap.
 *
 * HOW:
 *   1  Each image's saved crops are put back at their FluoroMAP.Cell.Box in a
 *      coarse field (the long side at most 256 coarse pixels), log intensity,
 *      band-passed (Gaussian 0.5 minus 1.2 coarse pixels), each channel scaled
 *      by its spread inside the outlines, clipped at 4, summed, kept inside the
 *      outlines only.
 *   2  For each image and each of the NEAR (3) images after it in natural
 *      order of their names (the order a folder lists them in, which is the
 *      order they were photographed in when the names count up), the masked
 *      normalised correlation at every shift, by FFT (ImageJ's FHT): a cell
 *      photographed again more than three images later is not looked for. Up to 6 shifts by each of three
 *      rankings are kept: r times the root of the overlap, and r where the
 *      overlap is at least a quarter, or an eighth, of the median cell.
 *   3  At each kept shift, every two cells lying at least half over each other
 *      are compared from their own crops at half resolution, on one pixel grid
 *      (a crop's corner on an odd pixel moves the detail half a pixel, which
 *      costs the true pair 0.4 of its score), band-passed (Gaussian 1.2 minus
 *      6), searched 2 half-pixels each way: the Pearson correlation inside both
 *      outlines, averaged over the channels.
 *   4  A pair is the same cell only when ALL of these hold:
 *        detail match      >= CUT (0.8)
 *        detail compared   >= NMIN (3000) half-resolution pixels inside both
 *                             outlines, about 12,000 pixels of the image: small
 *                             cells match unrelated cells at 0.99 below 1200
 *        the smaller copy  >= SHMIN (0.75) inside the other
 *        the whole field   every other cell lying wholly inside the area both
 *                          photographs share, and large enough to be compared
 *                          (4 x NMIN pixels), is matched at the same shift too:
 *                          two fields that overlap show the same cells
 *        a lone pair       with no other such cell in that area, nothing
 *                          confirms the shift, so the detail compared must
 *                          be >= LONE (5000) half-resolution pixels: unrelated
 *                          cells of a diffuse stain match at 0.83 over 3,400
 *   5  A cell matched to two cells of one image, or a group holding two cells
 *      of one image, is left alone. In a group (a cell photographed three
 *      times) one copy is kept: one the image edge does not cut (its box ends
 *      more than EDGE (8) pixels from every side of the field), then the
 *      larger, then the first photographed (image names in natural order).
 *
 * Two images at a time on up to 8 threads, half the processors, each with its
 * own buffers (about 6 MB a thread at a 512 FFT). Each image's three spectra
 * are made once, when its first pair needs them, and let go after its last.
 *
 * Never a measurement: only the saved pixels and where each crop sat.
 *
 * Commands (arguments in fluoromap.repeatedcells.args, read and cleared;
 * answers through toString()):
 *   nop                                   OK|
 *   check|<folder>   folder: a condition's Individual Selections/, ending in /
 *       OK|<cells looked at>|<images>|<pairs compared>|<repeats>
 *       then one line a copy to move: <moved file>\t<kept file>\t<why>\t<match>
 *       SKIP|<why>  the condition is one the check leaves alone: one image,
 *                   cells too small to compare, selections not 2D stills or
 *                   without their place in the field
 *   scores|<folder>  as check, then one line a cell pair compared:
 *       #\t<a>\t<b>\t<match>\t<compared>\t<inside>\t<shared others>\t<unmatched>\t<dx>\t<dy>
 *
 * Reached as the other helpers are, from FluoroMAP-helpers.jar, kept in
 * ImageJ's property store and called through a call(), but loaded by its
 * caller's own RepeatedCellsLoad, which never stops the run:
 *   old = call("java.lang.System.setProperty", "fluoromap.repeatedcells.args", "check|" + folder);
 *   out = call("ij.IJ.getProperty", "fluoromap.repeatedcells.obj");
 *
 * Per-pixel loops read and write through NIO buffers, never a[i], and each
 * method stays well under 8000 bytes of bytecode (the guidelines, Compiled
 * helpers).
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.ImageStack
import ij.gui.Overlay
import ij.gui.Roi
import ij.io.Opener
import ij.plugin.filter.GaussianBlur
import ij.process.FHT
import ij.process.FloatProcessor
import ij.process.ImageProcessor
import java.awt.Rectangle
import java.nio.ByteBuffer
import java.nio.FloatBuffer
import java.nio.IntBuffer
import java.util.regex.Matcher
import java.util.regex.Pattern

@CompileStatic
class FluoroMapRepeatedCells {

	static final String ARGS = "fluoromap.repeatedcells.args"
	static final double CUT = 0.8d
	static final int NMIN = 3000
	static final int LONE = 5000
	static final double SHMIN = 0.75d
	static final int COARSE = 256
	static int NEAR = 3 //a harness may widen it, to test every pair
	static final int TOP = 6
	static final int MARGIN = 4
	static final int EDGE = 8
	static final Pattern NAME = Pattern.compile("^Selection (\\d+) (.+)\\.(zip|tif)\$", Pattern.CASE_INSENSITIVE)

	static class Cell {
		String file
		String image
		int sel
		int x, y, w, h
		int area
		int index
		boolean edge
		Field field
	}

	static class Field {
		String name
		int order
		int W, H
		int wc, hc
		List<Cell> cells = new ArrayList<Cell>()
		float[] co
		float[] m
		int[] lab
		int[] size
		FHT fa, fa2, fm
		int pending
	}

	static class Detail {
		float[][] fi
		byte[] mask
		int w, h, count
	}

	static class Match {
		Cell a, b
		double r
		int n
		double sh
		int dx, dy
		int inside, unmatched
	}

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP repeated cells (no arguments set)"
		System.clearProperty(ARGS)
		try {
			int bar = a.indexOf('|')
			String cmd = bar < 0 ? a : a.substring(0, bar)
			if (cmd == "nop") return "OK|"
			if ((cmd == "check" || cmd == "scores") && bar > 0) return new FluoroMapRepeatedCells().run(a.substring(bar + 1), cmd == "scores")
			return "ERROR|unknown command [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	//------------------------------------------------------------------------
	// One condition
	//------------------------------------------------------------------------

	List<Field> fields = new ArrayList<Field>()
	List<Cell> cells = new ArrayList<Cell>()
	List<Match> compared = Collections.synchronizedList(new ArrayList<Match>())
	int fc = 1
	int S = 0
	int nc = 0
	String skip = null

	String run(String folder, boolean scores) {
		if (!folder.endsWith("/")) folder = folder + "/"
		gather(folder)
		if (skip != null) return "SKIP|" + skip
		if (fields.size() < 2) return "SKIP|one image"
		for (Field f : fields) {
			build(folder, f)
			if (skip != null) return "SKIP|" + skip
		}
		if (comparable() < 2) return "SKIP|cells too small to compare"
		size()
		List<Match> links = new ArrayList<Match>()
		int pairs = compareAll(folder, links)
		for (Field f : fields) release(f)
		List<String> lines = decide(links)
		StringBuilder sb = new StringBuilder()
		sb.append("OK|").append(cells.size()).append('|').append(fields.size()).append('|').append(pairs).append('|').append(lines.size())
		for (String l : lines) sb.append('\n').append(l)
		if (scores) {
			for (Match q : compared) {
				sb.append("\n#\t").append(q.a.file).append('\t').append(q.b.file).append('\t').append(String.format(Locale.ROOT, "%.4f", q.r))
				sb.append('\t').append(q.n).append('\t').append(String.format(Locale.ROOT, "%.3f", q.sh)).append('\t').append(q.inside)
				sb.append('\t').append(q.unmatched).append('\t').append(q.dx).append('\t').append(q.dy)
			}
		}
		return sb.toString()
	}

	//Images holding a cell large enough to be compared (4 x NMIN pixels): with
	//fewer than two, no pair can pass, and the FFTs are not made
	int comparable() {
		int k = 0
		for (Field f : fields) {
			for (Cell c : f.cells) {
				if (c.area >= 4 * NMIN) {
					k++
					break
				}
			}
		}
		return k
	}

	//The kept selections, grouped by their image, in natural order of image
	//names: the first photographed first. Subfolders are never looked in.
	void gather(String folder) {
		File[] files = new File(folder).listFiles()
		if (files == null) {
			skip = "no folder"
			return
		}
		Map<String, Field> byName = new HashMap<String, Field>()
		for (File fl : files) {
			if (!fl.isFile()) continue
			Matcher mt = NAME.matcher(fl.getName())
			if (!mt.matches()) continue
			Cell c = new Cell()
			c.file = fl.getName()
			c.sel = Integer.parseInt(mt.group(1))
			c.image = mt.group(2)
			Field f = byName.get(c.image)
			if (f == null) {
				f = new Field()
				f.name = c.image
				byName.put(c.image, f)
				fields.add(f)
			}
			f.cells.add(c)
			c.field = f
		}
		Collections.sort(fields, new Comparator<Field>() {
			int compare(Field p, Field q) { return natural(p.name, q.name) }
		})
		for (int i = 0; i < fields.size(); i++) {
			Field f = fields.get(i)
			f.order = i
			Collections.sort(f.cells, new Comparator<Cell>() {
				int compare(Cell p, Cell q) { return Integer.compare(p.sel, q.sel) }
			})
			for (Cell c : f.cells) {
				c.index = cells.size()
				cells.add(c)
			}
		}
	}

	//Digits compared as numbers, so Snap-9 comes before Snap-10
	static int natural(String a, String b) {
		int i = 0, j = 0
		while (i < a.length() && j < b.length()) {
			char x = a.charAt(i), y = b.charAt(j)
			if (Character.isDigit(x) && Character.isDigit(y)) {
				int i2 = i, j2 = j
				while (i2 < a.length() && Character.isDigit(a.charAt(i2))) i2++
				while (j2 < b.length() && Character.isDigit(b.charAt(j2))) j2++
				String p = a.substring(i, i2).replaceFirst("^0+(?=.)", ""), q = b.substring(j, j2).replaceFirst("^0+(?=.)", "")
				if (p.length() != q.length()) return Integer.compare(p.length(), q.length())
				int k = p.compareTo(q)
				if (k != 0) return k
				i = i2
				j = j2
			} else {
				if (x != y) return Character.compare(x, y)
				i++
				j++
			}
		}
		return Integer.compare(a.length() - i, b.length() - j)
	}

	//------------------------------------------------------------------------
	// Reading a crop
	//------------------------------------------------------------------------

	static ImagePlus open(String path) {
		if (path.toLowerCase().endsWith(".zip")) return new Opener().openZip(path)
		return new Opener().openImage(path)
	}

	static int[] ints(String s, int n) {
		if (s == null) return null
		String[] p = s.trim().split(",")
		if (p.length < n) return null
		int[] out = new int[n]
		IntBuffer o = IntBuffer.wrap(out)
		for (int i = 0; i < n; i++) o.put(i, Integer.parseInt(p[i].trim()))
		return out
	}

	//The outline as one byte a pixel of the crop, 1 inside: overlay entry 0
	static byte[] outline(ImagePlus imp) {
		int w = imp.getWidth(), h = imp.getHeight()
		byte[] mk = new byte[w * h]
		Overlay ov = imp.getOverlay()
		if (ov == null || ov.size() == 0) return null
		Roi roi = ov.get(0)
		Rectangle r = roi.getBounds()
		ImageProcessor rm = roi.getMask()
		fillMask(ByteBuffer.wrap(mk), w, h, r, rm == null ? null : ByteBuffer.wrap((byte[]) rm.getPixels()))
		return mk
	}

	static void fillMask(ByteBuffer mk, int w, int h, Rectangle r, ByteBuffer rm) {
		int rx = r.@x, ry = r.@y, rw = r.@width, rh = r.@height
		for (int j = 0; j < rh; j++) {
			int y = ry + j
			if (y < 0 || y >= h) continue
			for (int i = 0; i < rw; i++) {
				int x = rx + i
				if (x < 0 || x >= w) continue
				if (rm == null || rm.get(j * rw + i) != (byte) 0) mk.put(y * w + x, (byte) 1)
			}
		}
	}

	static float[] channel(ImagePlus imp, int c) {
		ImageStack st = imp.getStack()
		ImageProcessor ip = st.getProcessor(c + 1)
		return (float[]) ip.convertToFloatProcessor().getPixels()
	}

	static int count(byte[] mk) {
		ByteBuffer b = ByteBuffer.wrap(mk)
		int n = 0
		for (int i = 0; i < mk.length; i++) if (b.get(i) != (byte) 0) n++
		return n
	}

	//------------------------------------------------------------------------
	// The coarse field of one image
	//------------------------------------------------------------------------

	void build(String folder, Field f) {
		float[][] sum = null
		float[] cnt = null, oc = null
		int[] lab = null
		for (Cell c : f.cells) {
			ImagePlus imp = open(folder + c.file)
			if (imp == null) {
				skip = "a selection that does not open"
				return
			}
			if (imp.getNSlices() > 1 || imp.getNFrames() > 1) {
				skip = "not 2D stills"
				return
			}
			int[] box = ints((String) imp.getProp("FluoroMAP.Cell.Box"), 4)
			if (box == null) {
				skip = "selections saved before their position in the field was recorded"
				return
			}
			if (sum == null) start(f, imp)
			if (skip != null) return
			if (sum == null) {
				int k = f.wc * f.hc
				sum = new float[nc][k]
				cnt = new float[k]
				oc = new float[k]
				lab = new int[k]
			}
			if (imp.getNChannels() != nc) {
				skip = "selections with different channels"
				return
			}
			c.x = box[0]; c.y = box[1]; c.w = imp.getWidth(); c.h = imp.getHeight()
			c.edge = c.x <= EDGE || c.y <= EDGE || c.x + c.w >= f.W - EDGE || c.y + c.h >= f.H - EDGE
			byte[] mk = outline(imp)
			if (mk == null) {
				skip = "a selection with no outline"
				return
			}
			c.area = count(mk)
			for (int ch = 0; ch < nc; ch++) {
				addChannel(FloatBuffer.wrap(sum[ch]), FloatBuffer.wrap(channel(imp, ch)), c, f, fc)
			}
			addMask(FloatBuffer.wrap(cnt), FloatBuffer.wrap(oc), IntBuffer.wrap(lab), ByteBuffer.wrap(mk), c, f, fc)
			imp.close()
		}
		finish(f, sum, cnt, oc, lab)
	}

	//The field's size, from the first crop: the camera's, less the alignment's
	//crop from each side (FluoroMAP.Field.Crop); the coarse scale is the
	//condition's, from the first image's
	void start(Field f, ImagePlus imp) {
		int[] cam = ints((String) imp.getProp("FluoroMAP.Field.CameraSize"), 2)
		int[] crop = ints((String) imp.getProp("FluoroMAP.Field.Crop"), 2)
		if (cam == null) {
			skip = "selections with no record of their field's size"
			return
		}
		f.W = cam[0] - (crop == null ? 0 : 2 * crop[0])
		f.H = cam[1] - (crop == null ? 0 : 2 * crop[1])
		if (nc == 0) {
			nc = imp.getNChannels()
			fc = Math.max(1, (int) Math.ceil(Math.max(f.W, f.H) / (double) COARSE))
		}
		f.wc = f.W.intdiv(fc) + 1
		f.hc = f.H.intdiv(fc) + 1
	}

	static void addChannel(FloatBuffer sum, FloatBuffer px, Cell c, Field f, int fc) {
		for (int j = 0; j < c.h; j++) {
			int gy = c.y + j
			if (gy < 0 || gy >= f.H) continue
			int row = gy.intdiv(fc) * f.wc
			for (int i = 0; i < c.w; i++) {
				int gx = c.x + i
				if (gx < 0 || gx >= f.W) continue
				float v = px.get(j * c.w + i)
				int b = row + gx.intdiv(fc)
				sum.put(b, sum.get(b) + (float) Math.log(Math.max(v, 0f) + 50d))
			}
		}
	}

	//How many pixels each coarse pixel holds, how many inside an outline, and
	//the cell whose outline holds the coarse pixel's middle
	static void addMask(FloatBuffer cnt, FloatBuffer oc, IntBuffer lab, ByteBuffer mk, Cell c, Field f, int fc) {
		int mid = fc.intdiv(2)
		for (int j = 0; j < c.h; j++) {
			int gy = c.y + j
			if (gy < 0 || gy >= f.H) continue
			int row = gy.intdiv(fc) * f.wc
			boolean my = gy % fc == mid
			for (int i = 0; i < c.w; i++) {
				int gx = c.x + i
				if (gx < 0 || gx >= f.W) continue
				int b = row + gx.intdiv(fc)
				cnt.put(b, cnt.get(b) + 1f)
				if (mk.get(j * c.w + i) != (byte) 0) {
					oc.put(b, oc.get(b) + 1f)
					if (my && gx % fc == mid) lab.put(b, c.index + 1)
				}
			}
		}
	}

	void finish(Field f, float[][] sum, float[] cnt, float[] oc, int[] lab) {
		int k = f.wc * f.hc
		f.m = new float[k]
		f.co = new float[k]
		f.lab = lab
		inside(FloatBuffer.wrap(oc), FloatBuffer.wrap(f.m), fc * fc)
		for (int ch = 0; ch < nc; ch++) {
			float[] v = sum[ch]
			mean(FloatBuffer.wrap(v), FloatBuffer.wrap(cnt))
			FloatProcessor a = new FloatProcessor(f.wc, f.hc, v)
			FloatProcessor b = (FloatProcessor) a.duplicate()
			GaussianBlur gb = new GaussianBlur()
			gb.blurGaussian(a, 0.5d, 0.5d, 0.002d)
			gb.blurGaussian(b, 1.2d, 1.2d, 0.002d)
			addBand(FloatBuffer.wrap(f.co), FloatBuffer.wrap((float[]) a.getPixels()), FloatBuffer.wrap((float[]) b.getPixels()), FloatBuffer.wrap(f.m))
		}
		times(FloatBuffer.wrap(f.co), FloatBuffer.wrap(f.m))
		f.size = new int[cells.size() + 1]
		IntBuffer sz = IntBuffer.wrap(f.size), lb = IntBuffer.wrap(lab)
		for (int i = 0; i < k; i++) {
			int q = lb.get(i)
			if (q > 0) sz.put(q, sz.get(q) + 1)
		}
	}

	static void inside(FloatBuffer oc, FloatBuffer m, int px) {
		for (int i = 0; i < oc.capacity(); i++) m.put(i, oc.get(i) > 0.5f * px ? 1f : 0f)
	}

	//Each coarse pixel's mean log intensity; one no crop reaches takes the
	//covered pixels' 5th percentile
	static void mean(FloatBuffer v, FloatBuffer cnt) {
		int n = 0
		for (int i = 0; i < v.capacity(); i++) if (cnt.get(i) > 0f) n++
		float[] got = new float[Math.max(n, 1)]
		FloatBuffer g = FloatBuffer.wrap(got)
		n = 0
		for (int i = 0; i < v.capacity(); i++) {
			if (cnt.get(i) > 0f) {
				v.put(i, (float) (v.get(i) / cnt.get(i)))
				g.put(n, v.get(i))
				n++
			}
		}
		Arrays.sort(got, 0, Math.max(n, 1))
		float fill = g.get(Math.min(Math.max(n - 1, 0), (int) Math.floor(0.05d * Math.max(n - 1, 0))))
		for (int i = 0; i < v.capacity(); i++) if (cnt.get(i) <= 0f) v.put(i, fill)
	}

	//The band (narrow minus wide), scaled by its spread inside the outlines,
	//clipped at 4, added to the field
	static void addBand(FloatBuffer co, FloatBuffer a, FloatBuffer b, FloatBuffer m) {
		double s = 0d, s2 = 0d
		int n = 0
		for (int i = 0; i < co.capacity(); i++) {
			if (m.get(i) <= 0f) continue
			double q = a.get(i) - b.get(i)
			s += q
			s2 += q * q
			n++
		}
		double sd = n > 1 ? Math.sqrt(Math.max(s2 / n - (s / n) * (s / n), 0d)) : 1d
		if (sd < 1e-9d) sd = 1d
		for (int i = 0; i < co.capacity(); i++) {
			double q = (a.get(i) - b.get(i)) / sd
			if (q > 4d) q = 4d
			if (q < -4d) q = -4d
			co.put(i, co.get(i) + (float) q)
		}
	}

	static void times(FloatBuffer a, FloatBuffer m) {
		for (int i = 0; i < a.capacity(); i++) a.put(i, a.get(i) * m.get(i))
	}

	//------------------------------------------------------------------------
	// Two fields: the shifts at which they could overlap
	//------------------------------------------------------------------------

	//One FFT size for the condition: a power of two holding two fields side by side
	void size() {
		int need = 0
		for (Field f : fields) need = Math.max(need, 2 * Math.max(f.wc, f.hc))
		S = 2
		while (S < need) S = S * 2
	}

	FHT spectrum(Field f, int which) {
		float[] p = new float[S * S]
		FloatBuffer o = FloatBuffer.wrap(p), co = FloatBuffer.wrap(f.co), m = FloatBuffer.wrap(f.m)
		for (int y = 0; y < f.hc; y++) {
			for (int x = 0; x < f.wc; x++) {
				int i = y * f.wc + x
				float v = which == 0 ? co.get(i) : which == 1 ? co.get(i) * co.get(i) : m.get(i)
				o.put(y * S + x, v)
			}
		}
		FHT h = new FHT(new FloatProcessor(S, S, p))
		h.transform()
		return h
	}

	//Each image and the NEAR images after it, on the threads
	int compareAll(String folder, List<Match> links) {
		int threads = Math.max(1, Math.min(8, Runtime.getRuntime().availableProcessors().intdiv(2)))
		java.util.concurrent.ExecutorService pool = java.util.concurrent.Executors.newFixedThreadPool(threads)
		List<java.util.concurrent.Future<List<Match>>> jobs = new ArrayList<java.util.concurrent.Future<List<Match>>>()
		int n = fields.size()
		for (int i = 0; i < n; i++) {
			for (int j = i + 1; j < n && j <= i + NEAR; j++) {
				fields.get(i).pending++
				fields.get(j).pending++
			}
		}
		try {
			for (int i = 0; i < n; i++) {
				for (int j = i + 1; j < n && j <= i + NEAR; j++) {
					final Field A = fields.get(i), B = fields.get(j)
					final String fo = folder
					jobs.add(pool.submit(new java.util.concurrent.Callable<List<Match>>() {
						List<Match> call() {
							try {
								return pairOf(fo, A, B)
							} finally {
								done(A)
								done(B)
							}
						}
					}))
				}
			}
			for (java.util.concurrent.Future<List<Match>> jb : jobs) links.addAll(jb.get())
		} finally {
			pool.shutdownNow()
		}
		return jobs.size()
	}

	void spectra(Field f) {
		if (f.fa != null) return
		f.fa = spectrum(f, 0)
		f.fa2 = spectrum(f, 1)
		f.fm = spectrum(f, 2)
	}

	//The field's three spectra, made by the first pair that needs them
	FHT[] spectraOf(Field f) {
		synchronized (f) {
			spectra(f)
			return [f.fa, f.fa2, f.fm] as FHT[]
		}
	}

	//A pair of the field's is done: after its last, its spectra are let go
	void done(Field f) {
		synchronized (f) {
			f.pending--
			if (f.pending <= 0) release(f)
		}
	}

	void release(Field f) {
		f.fa = null
		f.fa2 = null
		f.fm = null
	}

	//sum over p of a(p + s) b(p): B's pixel p laid on A's pixel p + s
	static float[] correlate(FHT a, FHT b) {
		FHT c = a.conjugateMultiply(b)
		c.inverseTransform()
		return (float[]) c.getPixels()
	}

	List<Match> pairOf(String folder, Field A, Field B) {
		FHT[] sa = spectraOf(A), sb = spectraOf(B)
		float[] c = correlate(sa[0], sb[0])
		float[] a2 = correlate(sa[1], sb[2])
		float[] b2 = correlate(sa[2], sb[1])
		float[] n = correlate(sa[2], sb[2])
		float[] r = new float[S * S]
		ratio(FloatBuffer.wrap(r), FloatBuffer.wrap(c), FloatBuffer.wrap(a2), FloatBuffer.wrap(b2), FloatBuffer.wrap(n))
		double med = median(A, B) / (double) (fc * fc)
		Set<Long> shifts = new LinkedHashSet<Long>()
		top(shifts, FloatBuffer.wrap(r), FloatBuffer.wrap(n), 12d, true)
		top(shifts, FloatBuffer.wrap(r), FloatBuffer.wrap(n), Math.max(12d, 0.25d * med), false)
		top(shifts, FloatBuffer.wrap(r), FloatBuffer.wrap(n), Math.max(12d, 0.12d * med), false)
		Map<Long, Match> best = new LinkedHashMap<Long, Match>()
		Map<String, Detail> details = new HashMap<String, Detail>()
		for (Long s : shifts) {
			int sx = (int) (s.longValue() >> 32), sy = (int) s.longValue()
			atShift(folder, A, B, sx, sy, best, details)
		}
		return new ArrayList<Match>(best.values())
	}

	static void ratio(FloatBuffer r, FloatBuffer c, FloatBuffer a2, FloatBuffer b2, FloatBuffer n) {
		for (int i = 0; i < r.capacity(); i++) {
			double d = Math.sqrt(Math.max((double) a2.get(i) * b2.get(i), 1d))
			r.put(i, (float) (c.get(i) / d))
		}
	}

	static double median(Field A, Field B) {
		List<Integer> a = new ArrayList<Integer>()
		for (Cell c : A.cells) a.add(c.area)
		for (Cell c : B.cells) a.add(c.area)
		Collections.sort(a)
		int k = a.size()
		if (k == 0) return 0d
		return k % 2 == 1 ? (double) a.get(k.intdiv(2)) : 0.5d * (a.get(k.intdiv(2) - 1) + a.get(k.intdiv(2)))
	}

	//Up to TOP shifts by one ranking, each peak's 5 x 5 neighbourhood put out
	//of the running before the next. byRoot: r times the root of the overlap,
	//over an overlap of floor; otherwise r alone, at an overlap of floor or more
	void top(Set<Long> out, FloatBuffer r, FloatBuffer n, double floor, boolean byRoot) {
		float[] z = new float[S * S]
		FloatBuffer zb = FloatBuffer.wrap(z)
		for (int i = 0; i < z.length; i++) {
			double nn = n.get(i)
			boolean ok = byRoot ? nn > floor : nn >= floor
			zb.put(i, ok ? (float) (byRoot ? r.get(i) * Math.sqrt(nn) : r.get(i)) : -1f)
		}
		for (int k = 0; k < TOP; k++) {
			int at = argmax(zb)
			if (zb.get(at) <= 0.05f) break
			int y = at.intdiv(S), x = at % S
			int sx = x >= S.intdiv(2) ? x - S : x
			int sy = y >= S.intdiv(2) ? y - S : y
			out.add(((long) sx << 32) | (sy & 0xffffffffL))
			for (int q = -2; q <= 2; q++) {
				for (int p = -2; p <= 2; p++) zb.put(((y + q + S) % S) * S + ((x + p + S) % S), -9f)
			}
		}
	}

	static int argmax(FloatBuffer z) {
		int at = 0
		float best = z.get(0)
		for (int i = 1; i < z.capacity(); i++) {
			float v = z.get(i)
			if (v > best) {
				best = v
				at = i
			}
		}
		return at
	}

	//------------------------------------------------------------------------
	// One shift: the cells it lays over each other, compared from their crops
	//------------------------------------------------------------------------

	//Cell pairs whose coarse outlines lie at least half over each other
	static List<int[]> overlapping(Field A, Field B, int sx, int sy) {
		Map<Long, Integer> k = new HashMap<Long, Integer>()
		IntBuffer la = IntBuffer.wrap(A.lab), lb = IntBuffer.wrap(B.lab)
		for (int y = Math.max(0, sy); y < Math.min(A.hc, sy + B.hc); y++) {
			for (int x = Math.max(0, sx); x < Math.min(A.wc, sx + B.wc); x++) {
				int i = la.get(y * A.wc + x), j = lb.get((y - sy) * B.wc + (x - sx))
				if (i == 0 || j == 0) continue
				Long key = ((long) i << 32) | j
				Integer was = k.get(key)
				k.put(key, was == null ? 1 : was + 1)
			}
		}
		List<int[]> out = new ArrayList<int[]>()
		IntBuffer za = IntBuffer.wrap(A.size), zb = IntBuffer.wrap(B.size)
		for (Map.Entry<Long, Integer> e : k.entrySet()) {
			int i = (int) (e.getKey().longValue() >> 32), j = (int) e.getKey().longValue()
			if (e.getValue() >= 0.5d * Math.min(za.get(i), zb.get(j))) out.add([i - 1, j - 1] as int[])
		}
		return out
	}

	void atShift(String folder, Field A, Field B, int sx, int sy, Map<Long, Match> best, Map<String, Detail> details) {
		int X = sx * fc, Y = sy * fc
		List<Match> here = new ArrayList<Match>()
		for (int[] ij : overlapping(A, B, sx, sy)) {
			Match q = fine(folder, cells.get(ij[0]), cells.get(ij[1]), X, Y, details)
			if (q != null) here.add(q)
		}
		if (here.isEmpty()) return
		guard(A, B, X, Y, here)
		for (Match q : here) {
			compared.add(q)
			Long key = ((long) q.a.index << 32) | q.b.index
			Match was = best.get(key)
			if (q.unmatched == 0 && passes(q) && (was == null || q.r > was.r)) best.put(key, q)
		}
	}

	//Same cell: the pair agrees and, alone in the shared area, has LONE compared
	static boolean passes(Match q) {
		return agrees(q) && q.n >= (q.inside == 0 ? LONE : NMIN)
	}

	//The pair's own detail agrees: what the whole-field test asks of the others
	static boolean agrees(Match q) {
		return q.r >= CUT && q.n >= NMIN && q.sh >= SHMIN
	}

	//The whole field: every other cell wholly inside the area both
	//photographs share, at this shift, has its match here too
	static void guard(Field A, Field B, int X, int Y, List<Match> here) {
		int x0 = Math.max(0, X) + MARGIN, x1 = Math.min(A.W, X + B.W) - MARGIN
		int y0 = Math.max(0, Y) + MARGIN, y1 = Math.min(A.H, Y + B.H) - MARGIN
		Set<Cell> matched = new HashSet<Cell>()
		for (Match q : here) {
			if (agrees(q)) {
				matched.add(q.a)
				matched.add(q.b)
			}
		}
		for (Match q : here) {
			int in = 0, un = 0
			for (Cell c : A.cells) {
				if (c == q.a || c.area < 4 * NMIN || c.x < x0 || c.y < y0 || c.x + c.w > x1 || c.y + c.h > y1) continue
				in++
				if (!matched.contains(c)) un++
			}
			for (Cell c : B.cells) {
				if (c == q.b || c.area < 4 * NMIN || c.x + X < x0 || c.y + Y < y0 || c.x + X + c.w > x1 || c.y + Y + c.h > y1) continue
				in++
				if (!matched.contains(c)) un++
			}
			q.inside = in
			q.unmatched = un
		}
	}

	//------------------------------------------------------------------------
	// Two cells, at half resolution, from their own crops
	//------------------------------------------------------------------------

	//The crop's detail from (px, py) on: log intensity, 2 x 2 means, the band
	//(Gaussian 1.2 minus 6 half pixels); the outline where 3 of 4 pixels are in
	Detail detail(String folder, Cell c, int px, int py, Map<String, Detail> details) {
		String key = c.file + "|" + px + "|" + py
		Detail d = details.get(key)
		if (d != null) return d
		ImagePlus imp = open(folder + c.file)
		if (imp == null) return null
		byte[] mk = outline(imp)
		if (mk == null) return null
		d = new Detail()
		d.w = (c.w - px).intdiv(2)
		d.h = (c.h - py).intdiv(2)
		if (d.w < 8 || d.h < 8) return null
		d.fi = new float[nc][]
		for (int ch = 0; ch < nc; ch++) {
			float[] h = new float[d.w * d.h]
			halve(FloatBuffer.wrap(channel(imp, ch)), FloatBuffer.wrap(h), c.w, px, py, d.w, d.h)
			FloatProcessor a = new FloatProcessor(d.w, d.h, h)
			FloatProcessor b = (FloatProcessor) a.duplicate()
			GaussianBlur gb = new GaussianBlur()
			gb.blurGaussian(a, 1.2d, 1.2d, 0.002d)
			gb.blurGaussian(b, 6d, 6d, 0.002d)
			minus(FloatBuffer.wrap((float[]) a.getPixels()), FloatBuffer.wrap((float[]) b.getPixels()))
			d.fi[ch] = (float[]) a.getPixels()
		}
		d.mask = new byte[d.w * d.h]
		d.count = halveMask(ByteBuffer.wrap(mk), ByteBuffer.wrap(d.mask), c.w, px, py, d.w, d.h)
		imp.close()
		details.put(key, d)
		return d
	}

	static void halve(FloatBuffer src, FloatBuffer dst, int w, int px, int py, int w2, int h2) {
		for (int y = 0; y < h2; y++) {
			int r0 = (py + 2 * y) * w + px, r1 = r0 + w
			for (int x = 0; x < w2; x++) {
				double s = Math.log(Math.max(src.get(r0 + 2 * x), 0f) + 50d) + Math.log(Math.max(src.get(r0 + 2 * x + 1), 0f) + 50d)
				s += Math.log(Math.max(src.get(r1 + 2 * x), 0f) + 50d) + Math.log(Math.max(src.get(r1 + 2 * x + 1), 0f) + 50d)
				dst.put(y * w2 + x, (float) (s / 4d))
			}
		}
	}

	static int halveMask(ByteBuffer src, ByteBuffer dst, int w, int px, int py, int w2, int h2) {
		int n = 0
		for (int y = 0; y < h2; y++) {
			int r0 = (py + 2 * y) * w + px, r1 = r0 + w
			for (int x = 0; x < w2; x++) {
				int k = src.get(r0 + 2 * x) + src.get(r0 + 2 * x + 1) + src.get(r1 + 2 * x) + src.get(r1 + 2 * x + 1)
				if (k >= 3) {
					dst.put(y * w2 + x, (byte) 1)
					n++
				}
			}
		}
		return n
	}

	static void minus(FloatBuffer a, FloatBuffer b) {
		for (int i = 0; i < a.capacity(); i++) a.put(i, a.get(i) - b.get(i))
	}

	//Cell b of B against cell a of A, B's field moved X, Y full pixels onto A's
	Match fine(String folder, Cell a, Cell b, int X, int Y, Map<String, Detail> details) {
		int bx = b.x + X, by = b.y + Y
		int pbx = Math.floorMod(bx - a.x, 2), pby = Math.floorMod(by - a.y, 2)
		Detail da = detail(folder, a, 0, 0, details)
		Detail db = detail(folder, b, pbx, pby, details)
		if (da == null || db == null) return null
		int ox = (bx + pbx - a.x).intdiv(2), oy = (by + pby - a.y).intdiv(2)
		Match best = null
		for (int q = -2; q <= 2; q++) {
			for (int p = -2; p <= 2; p++) {
				Match m = at(da, db, ox + p, oy + q)
				if (m != null && (best == null || m.r > best.r)) {
					best = m
					best.dx = X + 2 * p
					best.dy = Y + 2 * q
				}
			}
		}
		if (best == null) return null
		best.a = a
		best.b = b
		return best
	}

	//B's half-resolution crop laid at x, y on A's: the correlation inside both
	//outlines, averaged over the channels
	Match at(Detail A, Detail B, int x, int y) {
		int x0 = Math.max(0, x), x1 = Math.min(A.w, x + B.w), y0 = Math.max(0, y), y1 = Math.min(A.h, y + B.h)
		if (x1 - x0 < 8 || y1 - y0 < 8) return null
		int n = both(ByteBuffer.wrap(A.mask), ByteBuffer.wrap(B.mask), A.w, B.w, x, y, x0, x1, y0, y1)
		if (n < 60) return null
		double s = 0d
		for (int ch = 0; ch < nc; ch++) s += pearson(FloatBuffer.wrap(A.fi[ch]), FloatBuffer.wrap(B.fi[ch]), ByteBuffer.wrap(A.mask), ByteBuffer.wrap(B.mask), A.w, B.w, x, y, x0, x1, y0, y1)
		Match m = new Match()
		m.r = s / nc
		m.n = n
		m.sh = n / (double) Math.max(1, Math.min(A.count, B.count))
		return m
	}

	static int both(ByteBuffer ma, ByteBuffer mb, int wa, int wb, int x, int y, int x0, int x1, int y0, int y1) {
		int n = 0
		for (int j = y0; j < y1; j++) {
			for (int i = x0; i < x1; i++) {
				if (ma.get(j * wa + i) != (byte) 0 && mb.get((j - y) * wb + (i - x)) != (byte) 0) n++
			}
		}
		return n
	}

	static double pearson(FloatBuffer fa, FloatBuffer fb, ByteBuffer ma, ByteBuffer mb, int wa, int wb, int x, int y, int x0, int x1, int y0, int y1) {
		double su = 0d, sv = 0d, suu = 0d, svv = 0d, suv = 0d
		int n = 0
		for (int j = y0; j < y1; j++) {
			for (int i = x0; i < x1; i++) {
				int ia = j * wa + i, ib = (j - y) * wb + (i - x)
				if (ma.get(ia) == (byte) 0 || mb.get(ib) == (byte) 0) continue
				double u = fa.get(ia), v = fb.get(ib)
				su += u; sv += v; suu += u * u; svv += v * v; suv += u * v
				n++
			}
		}
		if (n == 0) return 0d
		double cuv = suv - su * sv / n, cuu = suu - su * su / n, cvv = svv - sv * sv / n
		double d = Math.sqrt(Math.max(cuu, 0d) * Math.max(cvv, 0d))
		return d > 0d ? cuv / d : 0d
	}

	//------------------------------------------------------------------------
	// Which copy goes
	//------------------------------------------------------------------------

	//Links that pass, one to one between two images; then groups, one copy kept
	//in each: a cell matched to two in one image, or a group holding two cells
	//of one image, is left alone
	List<String> decide(List<Match> links) {
		Map<String, Integer> per = new HashMap<String, Integer>()
		for (Match q : links) {
			bump(per, q.a.index + ">" + q.b.field.order)
			bump(per, q.b.index + ">" + q.a.field.order)
		}
		int[] parent = new int[cells.size()]
		IntBuffer pa = IntBuffer.wrap(parent)
		for (int i = 0; i < parent.length; i++) pa.put(i, i)
		Map<Integer, Double> score = new HashMap<Integer, Double>()
		for (Match q : links) {
			if (per.get(q.a.index + ">" + q.b.field.order) > 1 || per.get(q.b.index + ">" + q.a.field.order) > 1) continue
			union(pa, q.a.index, q.b.index)
			Double was = score.get(q.a.index)
			if (was == null || q.r < was) score.put(q.a.index, q.r)
			was = score.get(q.b.index)
			if (was == null || q.r < was) score.put(q.b.index, q.r)
		}
		Map<Integer, List<Cell>> groups = new LinkedHashMap<Integer, List<Cell>>()
		for (Cell c : cells) {
			if (!score.containsKey(c.index)) continue
			int root = find(pa, c.index)
			List<Cell> g = groups.get(root)
			if (g == null) {
				g = new ArrayList<Cell>()
				groups.put(root, g)
			}
			g.add(c)
		}
		List<String> lines = new ArrayList<String>()
		for (List<Cell> g : groups.values()) keepOne(g, score, lines)
		return lines
	}

	static void bump(Map<String, Integer> m, String k) {
		Integer was = m.get(k)
		m.put(k, was == null ? 1 : was + 1)
	}

	static int find(IntBuffer pa, int i) {
		while (pa.get(i) != i) i = pa.get(i)
		return i
	}

	static void union(IntBuffer pa, int i, int j) {
		int a = find(pa, i), b = find(pa, j)
		if (a != b) pa.put(Math.max(a, b), Math.min(a, b))
	}

	//The copy kept: one the image edge does not cut, then the larger when the
	//edge cuts every copy, then the first photographed
	static void keepOne(List<Cell> g, Map<Integer, Double> score, List<String> lines) {
		Set<Field> seen = new HashSet<Field>()
		for (Cell c : g) {
			if (!seen.add(c.field)) return
		}
		Cell keep = g.get(0)
		for (Cell c : g) if (better(c, keep)) keep = c
		for (Cell c : g) {
			if (c == keep) continue
			String why = c.edge && !keep.edge ? "More complete copy kept: the image edge cuts this one" : c.edge ? "Larger copy kept: the image edge cuts both" : "First photograph kept"
			lines.add(c.file + "\t" + keep.file + "\t" + why + "\t" + String.format(Locale.ROOT, "%.3f", Math.min(score.get(c.index), score.get(keep.index))))
		}
	}

	static boolean better(Cell c, Cell k) {
		if (c.edge != k.edge) return !c.edge
		if (c.edge && c.area != k.area) return c.area > k.area
		if (c.field.order != k.field.order) return c.field.order < k.field.order
		return c.sel < k.sel
	}
}
