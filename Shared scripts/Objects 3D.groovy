// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Objects 3D - connected regions of a 3D mask, compiled: the labelling Find
 * Connected Regions (VIB) gives, the passes Mitochondrial morphology 3D builds
 * on a labelling (the seeded gate, the cavity fill and the cut of its mask
 * into objects), each with no window, and Puncta count 3D's growth of seed
 * labels through a mask.
 *
 * WHY. Find Connected Regions makes a full pass over every voxel of the stack
 * after each region it finds, kept or dropped, and another for each region it
 * keeps (VIB-lib 2.2.0's util.FindConnectedRegions.run, read from its
 * bytecode). On a 3D selection (about 300 x 300 x 36) that is 0.5-3 s
 * a labelling, four labellings a selection, and 80% of a Smart settings round.
 * One flood per region here is a few milliseconds.
 *
 * THE LABELLING IS FIND CONNECTED REGIONS', with the arguments the routines
 * pass (one image of all regions, values over 100, no same-value test, no
 * point selection, no subtraction, no limit), read from its bytecode:
 *   a region   voxels with value > 100, connected through the 6 face
 *              neighbours, or all 26 with diagonal; no wrap at the stack's
 *              edges; channels and frames would count as planes
 *   numbered   in order of each region's first voxel in raster order (z, then
 *              y, then x), 1..N with no gaps: a region of fewer than <min>
 *              voxels is dropped and takes no number
 *   the image  16-bit, 0 outside every region, the input's calibration, the
 *              class's own label LUT (backgroundAndSpectrum) and display range
 *              0..max(N, 255); a label past 65535 wraps, as the class's does;
 *              made with no region too (all 0, calibrated), as the class
 *              makes it
 * Two side effects of the class are not copied: it clears the Results table on
 * every call, and it opens a message window past 32767 regions. Neither 3D
 * routine reads the Results table until its rows are written at the end.
 * Masks only: every command refuses a mask that is not 8-bit 0/255, so the
 * class's float path and its treatment of other values never arise. The
 * routines' masks all come from Convert to Mask.
 *
 * Commands (arguments in fluoromap.objects3d.args, read and cleared; answers
 * through toString()):
 *   label|<mask id>|<diagonal 0/1>|<min>|<title>
 *          the class's all-regions image as a new image titled <title>, shown
 *          (hidden in batch mode)                     OK|<image id>|<highest label>
 *   gate|<mask id>|<seed id>|<diagonal 0/1>|<min>|<out id>
 *          writes into <out id> (8-bit, the mask's size) 255 on every region of
 *          <min> voxels or more that holds a seed voxel (255 in the 0/255 seed
 *          mask), 0 elsewhere: Mt3GateByLabels' labelling, its per-label voxel
 *          and seed counts and its Convert to Mask, in one pass
 *                                                     OK|<kept regions>|<kept voxels>
 *   grow|<labels id>|<mask id>
 *          grows the labels (16-bit, the mask's size) in place through the mask
 *          in passes: in each, every mask voxel still 0 takes the largest
 *          label among its 6 face neighbours as they stood when the pass
 *          began, until a pass adds nothing. Puncta count 3D's split, which
 *          was a loop of Maximum 3D of radius 1 (the 6 face neighbours)
 *          onto the unlabelled mask voxels, a whole-stack pass each time
 *                                                     OK|<passes>|<voxels added>
 *   cavities|<mask id>
 *          fills in place the background (value <= 100 in the mask: over 100
 *          once Inverted) that no 6-connected path of background joins to a
 *          face of the stack: Mt3FillCavities3D's labelling of the inverted
 *          mask, regions on a face dropped, the rest ORed back. Its one
 *          quirk is copied: with fewer than 2 background regions it fills
 *          nothing                                    OK|<voxels added>
 *   cut|<mask id>|<seed id>|<min>|<title>
 *          the mask (0/255) cut into objects, as a new 16-bit image titled
 *          <title>, shown (hidden in batch mode): Mitochondrial morphology 3D's
 *          step 5c, its plain-text form (cut=1):
 *            1 the seed mask's regions (0/255, inside the mask), labelled as
 *              Find Connected Regions labels them, 26-connected, every region
 *              kept: 1..s
 *            2 grown through the mask in passes: every mask voxel still 0
 *              takes the largest label among its 26 neighbours as they stood
 *              when the pass began, until a pass adds nothing (a loop of
 *              Maximum 3D of radius 1.74, all 26, onto the unlabelled mask)
 *            3 mask voxels no label reached, labelled 26-connected after the
 *              highest label, in Find Connected Regions' order
 *            4 a label of fewer than <min> voxels set to 0, then 2 and 3 again,
 *              3 numbering after the highest label left: a piece under the
 *              Size cutoff joins the neighbours it touches
 *          Labels are not renumbered, so a value can be missing; refused past
 *          65535 labels, where the plain text's 16-bit sum and Find Connected
 *          Regions' labels part ways                  OK|<image id>|<objects>
 *   trim
 *          gives back the working space kept between calls, so a large
 *          stack's is not held after the program that measured it ends
 *          (the block's HelpersTrim, at the end of a run)   OK|
 *
 * Reached as the measurement block's size gate is: compiled once per ImageJ
 * session by Objects3DLoad, kept in ImageJ's property store, called through
 * Objects3DCall's call() (both hand-copied into the two 3D routines).
 *
 * @CompileStatic; no array subscripts in the per-voxel loops: Groovy 4 compiles
 * a[i] to INVOKEDYNAMIC even when static (IJM Book of Laws, Performance). After any
 * edit, compile it and check with ASM's Textifier that the per-voxel methods
 * (binary, labelAll, flood6, take, flood26, clearLab, gather, scatter,
 * markSeeded, labelled, offerAround, offerAround26, offer, commit, grow26,
 * orphans, pieceSizes, dropSmall, highest and the paint loops) hold no
 * INVOKEDYNAMIC, then re-run the checks, including those for grow and cut.
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.ImageStack
import ij.WindowManager
import ij.process.ShortProcessor
import java.nio.ByteBuffer
import java.nio.IntBuffer
import java.nio.ShortBuffer
import util.FindConnectedRegions as VibRegions

@CompileStatic
class FluoroMapObjects3D {

	static final String ARGS = "fluoromap.objects3d.args"

	// Working space, kept between calls and grown when a stack is larger
	byte[] vox = new byte[0]
	int[] lab = new int[0]
	int[] queue = new int[0]
	int[] sizeBuf = new int[0]

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP objects 3D (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.split("\\|", -1)
			if (t[0] == "nop") return "OK|"
			if (t[0] == "trim") {
				vox = new byte[0]; lab = new int[0]; queue = new int[0]; sizeBuf = new int[0]
				return "OK|"
			}
			if (t[0] == "label" && t.length == 5)
				return label(num(t[1]), num(t[2]) == 1, num(t[3]), t[4])
			if (t[0] == "gate" && t.length == 6)
				return gate(num(t[1]), num(t[2]), num(t[3]) == 1, num(t[4]), num(t[5]))
			if (t[0] == "grow" && t.length == 3)
				return grow(num(t[1]), num(t[2]))
			if (t[0] == "cavities" && t.length == 2)
				return cavities(num(t[1]))
			if (t[0] == "cut" && t.length == 5)
				return cut(num(t[1]), num(t[2]), num(t[3]), t[4])
			return "ERROR|unknown command [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	static int num(String s) {
		return (int) Double.parseDouble(s.trim())
	}

	// The mask's voxels into vox (flat, raster order), refused unless 8-bit 0/255
	String load(ImagePlus imp) {
		if (imp == null) return "no such image"
		if (imp.getBitDepth() != 8) return imp.getTitle() + " is not 8-bit"
		ImageStack st = imp.getStack()
		int w = st.getWidth(), h = st.getHeight(), d = st.getSize(), plane = w * h
		long nl = (long) plane * d
		if (nl > 1000000000L) return imp.getTitle() + " is too large"
		int n = (int) nl
		if (vox.length < n) {
			vox = new byte[n]
			lab = new int[n]
			queue = new int[n]
			sizeBuf = new int[n + 1]
		}
		for (int z = 0; z < d; z++) {
			byte[] p = (byte[]) st.getPixels(z + 1)
			System.arraycopy(p, 0, vox, z * plane, plane)
		}
		if (!binary(ByteBuffer.wrap(vox), n)) return imp.getTitle() + " is not a 0/255 mask"
		return ""
	}

	static boolean binary(ByteBuffer v, int n) {
		for (int i = 0; i < n; i++) {
			int b = v.get(i) & 0xff
			if (b != 0 && b != 255) return false
		}
		return true
	}

	/* Labels the regions of vox (value > 100) into lab in the class's numbering:
	 * a region's number is given when the raster scan meets its first voxel;
	 * one smaller than min is flooded with -1 and takes no number. Returns the
	 * regions kept; sizes[k] gets each kept region's voxels when sizes is not
	 * null. lab must be 0 on entry over the first n voxels.
	 */
	int labelAll(int w, int h, int d, boolean diag, int min, IntBuffer sizes) {
		int n = w * h * d
		ByteBuffer v = ByteBuffer.wrap(vox)
		IntBuffer L = IntBuffer.wrap(lab)
		IntBuffer q = IntBuffer.wrap(queue)
		int k = 0
		for (int i = 0; i < n; i++) {
			if ((v.get(i) & 0xff) <= 100 || L.get(i) != 0) continue
			int c = diag ? flood26(v, L, q, i, w, h, d, k + 1) : flood6(v, L, q, i, w, h, d, k + 1, 100, true)
			if (c >= min) {
				k++
				if (sizes != null) sizes.put(k, c)
			} else {
				for (int j = 0; j < c; j++) L.put(q.get(j), -1)
			}
		}
		return k
	}

	/* One region from voxel s, 6-connected, numbered lab; the region's voxels
	 * are left in q[0..count). above: the region is voxels over cut, else
	 * voxels at or under it.
	 */
	static int flood6(ByteBuffer v, IntBuffer L, IntBuffer q, int s, int w, int h, int d, int lab, int cut, boolean above) {
		int plane = w * h
		int head = 0, tail = 0
		L.put(s, lab)
		q.put(tail++, s)
		while (head < tail) {
			int i = q.get(head++)
			int z = Math.floorDiv(i, plane)
			int r = i - z * plane
			int y = Math.floorDiv(r, w)
			int x = r - y * w
			if (x > 0) tail = take(v, L, q, i - 1, tail, lab, cut, above)
			if (x < w - 1) tail = take(v, L, q, i + 1, tail, lab, cut, above)
			if (y > 0) tail = take(v, L, q, i - w, tail, lab, cut, above)
			if (y < h - 1) tail = take(v, L, q, i + w, tail, lab, cut, above)
			if (z > 0) tail = take(v, L, q, i - plane, tail, lab, cut, above)
			if (z < d - 1) tail = take(v, L, q, i + plane, tail, lab, cut, above)
		}
		return tail
	}

	static int take(ByteBuffer v, IntBuffer L, IntBuffer q, int j, int tail, int lab, int cut, boolean above) {
		if (L.get(j) != 0) return tail
		int b = v.get(j) & 0xff
		if (above ? b <= cut : b > cut) return tail
		L.put(j, lab)
		q.put(tail, j)
		return tail + 1
	}

	// One region from voxel s, 26-connected (voxels over 100), numbered lab
	static int flood26(ByteBuffer v, IntBuffer L, IntBuffer q, int s, int w, int h, int d, int lab) {
		int plane = w * h
		int head = 0, tail = 0
		L.put(s, lab)
		q.put(tail++, s)
		while (head < tail) {
			int i = q.get(head++)
			int z = Math.floorDiv(i, plane)
			int r = i - z * plane
			int y = Math.floorDiv(r, w)
			int x = r - y * w
			int z0 = z > 0 ? z - 1 : z, z1 = z < d - 1 ? z + 1 : z
			int y0 = y > 0 ? y - 1 : y, y1 = y < h - 1 ? y + 1 : y
			int x0 = x > 0 ? x - 1 : x, x1 = x < w - 1 ? x + 1 : x
			for (int zz = z0; zz <= z1; zz++) {
				for (int yy = y0; yy <= y1; yy++) {
					int row = zz * plane + yy * w
					for (int xx = x0; xx <= x1; xx++) {
						int j = row + xx
						if (L.get(j) != 0) continue
						if ((v.get(j) & 0xff) <= 100) continue
						L.put(j, lab)
						q.put(tail++, j)
					}
				}
			}
		}
		return tail
	}

	static void clearLab(IntBuffer L, int n) {
		for (int i = 0; i < n; i++) L.put(i, 0)
	}

	String label(int maskId, boolean diag, int min, String title) {
		ImagePlus imp = WindowManager.getImage(maskId)
		String why = load(imp)
		if (why != "") return "ERROR|" + why
		ImageStack st = imp.getStack()
		int w = st.getWidth(), h = st.getHeight(), d = st.getSize(), plane = w * h, n = plane * d
		clearLab(IntBuffer.wrap(lab), n)
		int k = labelAll(w, h, d, diag, min, null)
		ImageStack out = new ImageStack(w, h)
		IntBuffer L = IntBuffer.wrap(lab)
		for (int z = 0; z < d; z++) {
			short[] p = new short[plane]
			scatter(L, ShortBuffer.wrap(p), z * plane, plane)
			out.addSlice("", new ShortProcessor(w, h, p, null))
		}
		int lutN = Math.min(k, 255)
		out.setColorModel(VibRegions.backgroundAndSpectrum(lutN))
		ImagePlus res = new ImagePlus(title, out)
		res.getProcessor().setColorModel(VibRegions.backgroundAndSpectrum(lutN))
		res.getProcessor().setMinAndMax(0.0d, (double) Math.max(k, 255))
		res.setCalibration(imp.getCalibration())
		res.show()
		return "OK|" + res.getID() + "|" + k
	}

	// Plane z's labels as 16-bit: kept labels as the class writes them (i2s), dropped (-1) and background 0
	static void scatter(IntBuffer L, ShortBuffer p, int from, int plane) {
		for (int i = 0; i < plane; i++) {
			int l = L.get(from + i)
			if (l > 0) p.put(i, (short) l)
			else p.put(i, (short) 0)
		}
	}

	String gate(int maskId, int seedId, boolean diag, int min, int outId) {
		ImagePlus imp = WindowManager.getImage(maskId)
		ImagePlus simp = WindowManager.getImage(seedId)
		ImagePlus oimp = WindowManager.getImage(outId)
		if (simp == null) return "ERROR|no seed image " + seedId
		if (oimp == null) return "ERROR|no output image " + outId
		String why = load(imp)
		if (why != "") return "ERROR|" + why
		ImageStack st = imp.getStack(), ss = simp.getStack(), os = oimp.getStack()
		int w = st.getWidth(), h = st.getHeight(), d = st.getSize(), plane = w * h, n = plane * d
		if (ss.getWidth() != w || ss.getHeight() != h || ss.getSize() != d || simp.getBitDepth() != 8)
			return "ERROR|the seed mask is not an 8-bit stack of the mask's size"
		for (int z = 0; z < d; z++) {
			if (!binary(ByteBuffer.wrap((byte[]) ss.getPixels(z + 1)), plane)) return "ERROR|the seed mask is not 0/255"
		}
		if (os.getWidth() != w || os.getHeight() != h || os.getSize() != d || oimp.getBitDepth() != 8)
			return "ERROR|the output is not an 8-bit stack of the mask's size"
		IntBuffer L = IntBuffer.wrap(lab)
		clearLab(L, n)
		IntBuffer sizes = IntBuffer.wrap(sizeBuf)
		int k = labelAll(w, h, d, diag, min, sizes)
		// seeded[l] = 1 when a voxel of region l is 255 in the seed mask
		IntBuffer seeded = IntBuffer.allocate(k + 1)
		for (int z = 0; z < d; z++) {
			byte[] sp = (byte[]) ss.getPixels(z + 1)
			markSeeded(L, ByteBuffer.wrap(sp), seeded, z * plane, plane)
		}
		long keptVox = 0
		int kept = 0
		for (int l = 1; l <= k; l++) {
			if (seeded.get(l) == 1) {
				kept++
				keptVox += sizes.get(l)
			}
		}
		for (int z = 0; z < d; z++) {
			byte[] op = (byte[]) os.getPixels(z + 1)
			paintSeeded(L, ByteBuffer.wrap(op), seeded, z * plane, plane)
		}
		return "OK|" + kept + "|" + keptVox
	}

	static void markSeeded(IntBuffer L, ByteBuffer sp, IntBuffer seeded, int from, int plane) {
		for (int i = 0; i < plane; i++) {
			int l = L.get(from + i)
			if (l > 0 && (sp.get(i) & 0xff) == 255) seeded.put(l, 1)
		}
	}

	static void paintSeeded(IntBuffer L, ByteBuffer op, IntBuffer seeded, int from, int plane) {
		for (int i = 0; i < plane; i++) {
			int l = L.get(from + i)
			if (l > 0 && seeded.get(l) == 1) op.put(i, (byte) -1)
			else op.put(i, (byte) 0)
		}
	}

	/* Each pass visits only the voxels the last pass labelled (the first: every
	 * labelled voxel): a voxel still 0 at a pass's start has no labelled
	 * neighbour from an earlier pass, or it would have been labelled then. A
	 * voxel offered labels holds minus the largest until the pass ends, so the
	 * pass reads only the labels it began with. queue and sizeBuf hold the two
	 * passes' voxel lists.
	 */
	String grow(int labId, int maskId) {
		ImagePlus limp = WindowManager.getImage(labId)
		ImagePlus mimp = WindowManager.getImage(maskId)
		if (limp == null) return "ERROR|no label image " + labId
		String why = load(mimp)
		if (why != "") return "ERROR|" + why
		ImageStack ls = limp.getStack(), ms = mimp.getStack()
		int w = ms.getWidth(), h = ms.getHeight(), d = ms.getSize(), plane = w * h, n = plane * d
		if (ls.getWidth() != w || ls.getHeight() != h || ls.getSize() != d || limp.getBitDepth() != 16)
			return "ERROR|the labels are not a 16-bit stack of the mask's size"
		ByteBuffer v = ByteBuffer.wrap(vox)
		IntBuffer L = IntBuffer.wrap(lab)
		for (int z = 0; z < d; z++) {
			short[] p = (short[]) ls.getPixels(z + 1)
			gather(L, ShortBuffer.wrap(p), z * plane, plane)
		}
		IntBuffer cur = IntBuffer.wrap(queue), nxt = IntBuffer.wrap(sizeBuf)
		int nc = labelled(L, cur, n)
		int passes = 0, added = 0
		while (nc > 0) {
			passes++
			int nn = 0
			for (int f = 0; f < nc; f++) nn = offerAround(v, L, nxt, cur.get(f), nn, w, h, d)
			commit(L, nxt, nn)
			added += nn
			IntBuffer t = cur
			cur = nxt
			nxt = t
			nc = nn
		}
		for (int z = 0; z < d; z++) {
			short[] p = (short[]) ls.getPixels(z + 1)
			scatter(L, ShortBuffer.wrap(p), z * plane, plane)
		}
		return "OK|" + passes + "|" + added
	}

	// Plane z's 16-bit labels into lab, unsigned
	static void gather(IntBuffer L, ShortBuffer p, int from, int plane) {
		for (int i = 0; i < plane; i++) L.put(from + i, p.get(i) & 0xffff)
	}

	// The labelled voxels' indices into q; returns how many
	static int labelled(IntBuffer L, IntBuffer q, int n) {
		int k = 0
		for (int i = 0; i < n; i++) {
			if (L.get(i) > 0) {
				q.put(k, i)
				k++
			}
		}
		return k
	}

	// Voxel i's label offered to its 6 face neighbours; nn counts the voxels first offered one this pass
	static int offerAround(ByteBuffer v, IntBuffer L, IntBuffer nxt, int i, int nn, int w, int h, int d) {
		int plane = w * h
		int z = Math.floorDiv(i, plane)
		int r = i - z * plane
		int y = Math.floorDiv(r, w)
		int x = r - y * w
		int l = L.get(i)
		int c = nn
		if (x > 0) c = offer(v, L, nxt, i - 1, c, l)
		if (x < w - 1) c = offer(v, L, nxt, i + 1, c, l)
		if (y > 0) c = offer(v, L, nxt, i - w, c, l)
		if (y < h - 1) c = offer(v, L, nxt, i + w, c, l)
		if (z > 0) c = offer(v, L, nxt, i - plane, c, l)
		if (z < d - 1) c = offer(v, L, nxt, i + plane, c, l)
		return c
	}

	// A mask voxel still 0 takes -l, or keeps the larger of -l and the -label it holds
	static int offer(ByteBuffer v, IntBuffer L, IntBuffer nxt, int j, int nn, int l) {
		int c = L.get(j)
		if (c > 0) return nn
		if (c < 0) {
			if (l > -c) L.put(j, -l)
			return nn
		}
		if ((v.get(j) & 0xff) <= 100) return nn
		L.put(j, -l)
		nxt.put(nn, j)
		return nn + 1
	}

	// The pass's offers made labels
	static void commit(IntBuffer L, IntBuffer nxt, int nn) {
		for (int f = 0; f < nn; f++) {
			int j = nxt.get(f)
			L.put(j, -L.get(j))
		}
	}

	/* The header's cut. The seed mask is loaded first and labelled, then the
	 * mask over it: the seeds' load sizes the buffers for this stack, so the
	 * mask's load keeps lab. queue and sizeBuf hold a growth pass's two voxel
	 * lists, queue a flood's.
	 */
	String cut(int maskId, int seedId, int min, String title) {
		ImagePlus mimp = WindowManager.getImage(maskId)
		ImagePlus simp = WindowManager.getImage(seedId)
		if (mimp == null) return "ERROR|no mask image " + maskId
		if (simp == null) return "ERROR|no seed image " + seedId
		ImageStack ms = mimp.getStack(), ss = simp.getStack()
		int w = ms.getWidth(), h = ms.getHeight(), d = ms.getSize(), plane = w * h, n = plane * d
		if (ss.getWidth() != w || ss.getHeight() != h || ss.getSize() != d)
			return "ERROR|the seed mask is not the mask's size"
		String why = load(simp)
		if (why != "") return "ERROR|" + why
		IntBuffer L = IntBuffer.wrap(lab)
		clearLab(L, n)
		int s = labelAll(w, h, d, true, 1, null)
		why = load(mimp)
		if (why != "") return "ERROR|" + why
		ByteBuffer v = ByteBuffer.wrap(vox)
		if (outside(v, L, n) > 0) return "ERROR|a seed voxel lies outside the mask"
		IntBuffer q = IntBuffer.wrap(queue), q2 = IntBuffer.wrap(sizeBuf)
		grow26(v, L, q, q2, w, h, d, n)
		int top = orphans(v, L, q, w, h, d, n, s)
		// Pieces under the Size cutoff give their voxels back to their neighbours
		IntBuffer sizes = IntBuffer.allocate(top + 1)
		pieceSizes(L, sizes, n)
		IntBuffer drop = IntBuffer.allocate(top + 1)
		int dropped = 0
		for (int l = 1; l <= top; l++) {
			int c = sizes.get(l)
			if (c > 0 && c < min) {
				drop.put(l, 1)
				dropped++
			}
		}
		if (dropped > 0) {
			dropSmall(L, drop, n)
			grow26(v, L, q, q2, w, h, d, n)
			top = orphans(v, L, q, w, h, d, n, highest(L, n))
		}
		if (top > 65535) return "ERROR|more than 65535 objects"
		sizes = IntBuffer.allocate(top + 1)
		pieceSizes(L, sizes, n)
		int objects = 0
		for (int l = 1; l <= top; l++) {
			if (sizes.get(l) > 0) objects++
		}
		ImageStack out = new ImageStack(w, h)
		for (int z = 0; z < d; z++) {
			short[] p = new short[plane]
			scatter(L, ShortBuffer.wrap(p), z * plane, plane)
			out.addSlice("", new ShortProcessor(w, h, p, null))
		}
		ImagePlus res = new ImagePlus(title, out)
		res.getProcessor().setMinAndMax(0.0d, (double) Math.max(top, 255))
		res.setCalibration(mimp.getCalibration())
		res.show()
		return "OK|" + res.getID() + "|" + objects
	}

	// Labelled voxels outside the mask (value <= 100)
	static int outside(ByteBuffer v, IntBuffer L, int n) {
		int k = 0
		for (int i = 0; i < n; i++) {
			if (L.get(i) != 0 && (v.get(i) & 0xff) <= 100) k++
		}
		return k
	}

	/* grow's passes with the 26 neighbours: each pass visits the voxels the last
	 * one labelled (the first: every labelled voxel), and a voxel offered labels
	 * holds minus the largest until the pass ends. Returns the passes.
	 */
	static int grow26(ByteBuffer v, IntBuffer L, IntBuffer cur, IntBuffer nxt, int w, int h, int d, int n) {
		int nc = labelled(L, cur, n)
		int passes = 0
		while (nc > 0) {
			passes++
			int nn = 0
			for (int f = 0; f < nc; f++) nn = offerAround26(v, L, nxt, cur.get(f), nn, w, h, d)
			commit(L, nxt, nn)
			IntBuffer t = cur
			cur = nxt
			nxt = t
			nc = nn
		}
		return passes
	}

	// Voxel i's label offered to its 26 neighbours (itself, labelled, takes nothing)
	static int offerAround26(ByteBuffer v, IntBuffer L, IntBuffer nxt, int i, int nn, int w, int h, int d) {
		int plane = w * h
		int z = Math.floorDiv(i, plane)
		int r = i - z * plane
		int y = Math.floorDiv(r, w)
		int x = r - y * w
		int l = L.get(i)
		int c = nn
		int z0 = z > 0 ? z - 1 : z, z1 = z < d - 1 ? z + 1 : z
		int y0 = y > 0 ? y - 1 : y, y1 = y < h - 1 ? y + 1 : y
		int x0 = x > 0 ? x - 1 : x, x1 = x < w - 1 ? x + 1 : x
		for (int zz = z0; zz <= z1; zz++) {
			for (int yy = y0; yy <= y1; yy++) {
				int row = zz * plane + yy * w
				for (int xx = x0; xx <= x1; xx++) c = offer(v, L, nxt, row + xx, c, l)
			}
		}
		return c
	}

	/* Mask voxels still 0, labelled 26-connected from from + 1 in raster order of
	 * each region's first voxel, as Find Connected Regions numbers them on their
	 * own mask; returns the highest label then.
	 */
	static int orphans(ByteBuffer v, IntBuffer L, IntBuffer q, int w, int h, int d, int n, int from) {
		int k = from
		for (int i = 0; i < n; i++) {
			if ((v.get(i) & 0xff) <= 100 || L.get(i) != 0) continue
			k++
			flood26(v, L, q, i, w, h, d, k)
		}
		return k
	}

	static void pieceSizes(IntBuffer L, IntBuffer sizes, int n) {
		for (int i = 0; i < n; i++) {
			int l = L.get(i)
			if (l > 0) sizes.put(l, sizes.get(l) + 1)
		}
	}

	static void dropSmall(IntBuffer L, IntBuffer drop, int n) {
		for (int i = 0; i < n; i++) {
			int l = L.get(i)
			if (l > 0 && drop.get(l) == 1) L.put(i, 0)
		}
	}

	static int highest(IntBuffer L, int n) {
		int m = 0
		for (int i = 0; i < n; i++) {
			int l = L.get(i)
			if (l > m) m = l
		}
		return m
	}

	String cavities(int maskId) {
		ImagePlus imp = WindowManager.getImage(maskId)
		String why = load(imp)
		if (why != "") return "ERROR|" + why
		ImageStack st = imp.getStack()
		int w = st.getWidth(), h = st.getHeight(), d = st.getSize(), plane = w * h, n = plane * d
		ByteBuffer v = ByteBuffer.wrap(vox)
		IntBuffer L = IntBuffer.wrap(lab)
		IntBuffer q = IntBuffer.wrap(queue)
		clearLab(L, n)
		// Background on a face, and all background joined to it, is marked 1
		int onFace = 0
		for (int z = 0; z < d; z++) {
			for (int y = 0; y < h; y++) {
				for (int x = 0; x < w; x++) {
					if (z != 0 && z != d - 1 && y != 0 && y != h - 1 && x != 0 && x != w - 1) continue
					int i = z * plane + y * w + x
					if (L.get(i) != 0 || (v.get(i) & 0xff) > 100) continue
					onFace += flood6(v, L, q, i, w, h, d, 1, 100, false)
				}
			}
		}
		// The rest of the background: cavities, each a region of its own (2, 3, ...)
		int regions = 0, added = 0
		for (int i = 0; i < n; i++) {
			if (L.get(i) != 0 || (v.get(i) & 0xff) > 100) continue
			regions++
			added += flood6(v, L, q, i, w, h, d, regions + 1, 100, false)
		}
		if (added == 0) return "OK|0"
		// Mt3FillCavities3D fills nothing when the inverted mask has under 2 regions
		if (onFace == 0 && regions < 2) return "OK|0"
		for (int z = 0; z < d; z++) {
			byte[] p = (byte[]) st.getPixels(z + 1)
			paintCavities(L, ByteBuffer.wrap(p), z * plane, plane)
		}
		return "OK|" + added
	}

	static void paintCavities(IntBuffer L, ByteBuffer p, int from, int plane) {
		for (int i = 0; i < plane; i++) {
			if (L.get(from + i) > 1) p.put(i, (byte) -1)
		}
	}
}
