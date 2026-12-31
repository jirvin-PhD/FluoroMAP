// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Seeded object table - one labelling of a mask, then any size and brightness
 * cutoff rendered or counted without labelling again. 4- or 8-connected.
 *
 * Its users:
 *   Mito morphology   MitoGateObjects: 8-connected, the size gate and the
 *                     whole-object brightness cutoff in one pass - 0 pixels
 *                     different from the Analyze Particles route on 384 cell x
 *                     setting cases and 1,536 candidates
 *   Puncta count      DetectPuncta step 4 and Smart settings' PpLStage/PpFinish:
 *                     4-connected, the whole-object brightness cutoff - 333 of
 *                     333 image x cutoff cases identical to LabelSeeds and its
 *                     floods, step 4 43x faster
 *   Cell mask chain   CellSeedGate, in the automated Setup and Image
 *                     processing: 8-connected, the whole-object brightness
 *                     cutoff at CellSeedNW noise widths, no size gate;
 *                     FillHoleSplit (FillHolesUpTo): 8-connected parts of
 *                     holes, seeded by the mask grown a pixel, render at 255
 * Reached as the size gate is: compiled once per ImageJ session by the
 * measurement block's SeedTableLoad, kept in ImageJ's property store, called
 * through SeedTableCall's call() with the arguments in a system property.
 *
 * 4-connected is a plain 4-connected component, holes not filled: what Puncta
 * count's LabelSeeds floods (floodFill is 4-connected). It is NOT Analyze
 * Particles' `four`, which also fills holes - that is Size gate.groovy's 4.
 *
 * Object and keep rules (from the 1.54p class files, then fixtures):
 *   object  = connected component of the mask's foreground (holes not counted)
 *   kept    = pixelCount >= min and <= max, the size string read as the
 *             command's dialog reads it, divided by the LABELLED mask's pixel
 *             width x height; and, with the cutoff on, some pixel of the seed
 *             image with (float) cut <= v <= (float) 1e30 (Convert to Mask on
 *             a 32-bit image compares floats. On a 16-bit seed setThreshold
 *             first rounds the cut to a whole number, half up, so a cut of
 *             100.4 keeps an object whose largest value is 100 there and not
 *             here. Every caller's seed with a cut is 32-bit).
 * The second test is the same as "the object's largest seed value v with
 * v <= (float) 1e30, NaN left out, is >= (float) cut", which is what the table
 * keeps per object: its area and that maximum (-Infinity when it has none).
 *
 * Commands, through toString() (the arguments in the system property
 * fluoromap.seedtable.args, read and cleared):
 *   label|<seed id>[|<4 or 8>]    labels the current 0/255 mask (8 if omitted);
 *                                 keeps the table  OK|objects|foreground px|conn
 *   render|<size>|<cut>           writes the kept objects as 255, all else 0, into
 *                                 the current 8-bit image (same size as the
 *                                 labelled one)  OK|kept objects|kept px
 *   price|<size>|<cut>[;...]      counts only: OK|objects,px;objects,px;...
 *   share|<size>|<image id>|<cut>|<share>
 *                                 writes into the current 8-bit image, as render
 *                                 does, the objects in the size range with at
 *                                 least <share> of their pixels at or above
 *                                 <cut> (and at most 1e30) in the image <image
 *                                 id>, 8-, 16- or 32-bit, the labelled size;
 *                                 the labelling's own seed is not read
 *                                 OK|kept objects|kept px
 *   clear                         forgets the labelling, so nothing it held stays
 *                                 in memory until the next label  OK|0
 * <size> is the command's size= text, e.g. "0.15-Infinity"; <cut> is
 * String.format("%a", cut), the double exactly, or "off" for no brightness
 * cutoff. ONE labelling is held at a time: a caller that labels, then renders
 * later, must know nobody labelled in between (Puncta count's SeedTableOwner).
 *
 * @CompileStatic; no array subscripts in per-pixel or per-object loops: Groovy 4
 * compiles a[i] to INVOKEDYNAMIC even when static (rulebook). After any edit,
 * compile it and check with ASM's Textifier that labelAll, flood4, flood8, max32,
 * max16, paint, above8, above16 and above32 hold no INVOKEDYNAMIC, then re-run the checks.
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.Prefs
import ij.WindowManager
import ij.process.ImageProcessor
import ij.util.Tools
import java.nio.ByteBuffer
import java.nio.FloatBuffer
import java.nio.IntBuffer
import java.nio.ShortBuffer

@CompileStatic
class FluoroMapSeededTable {

	static final String ARGS = "fluoromap.seedtable.args"

	int w = 0, h = 0, nObj = 0, conn = 8
	double unitSquared = 1.0d
	boolean seeded = false
	IntBuffer lab = null      // label per pixel, 0 = background
	IntBuffer area = null     // per label, index 1..nObj
	FloatBuffer maxv = null   // per label

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP seeded table (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.split("\\|", -1)
			if (t[0] == "label" && t.length == 2) return label((int) Double.parseDouble(t[1].trim()), 8)
			if (t[0] == "label" && t.length == 3) return label((int) Double.parseDouble(t[1].trim()), (int) Double.parseDouble(t[2].trim()))
			if (t[0] == "clear" && t.length == 1) {
				lab = null; area = null; maxv = null; nObj = 0; seeded = false
				return "OK|0"
			}
			if (lab == null) return "ERROR|no labeling yet"
			if (t[0] == "render" && t.length == 3) return render(t[1], t[2].trim())
			if (t[0] == "share" && t.length == 5)
				return share(t[1], (int) Double.parseDouble(t[2].trim()), Double.parseDouble(t[3].trim()), Double.parseDouble(t[4].trim()))
			if (t[0] == "price") {
				String[] pairs = a.substring(6).split(";")
				StringBuilder sb = new StringBuilder("OK|")
				for (int k = 0; k < pairs.length; k++) {
					String[] u = pairs[k].split("\\|", -1)
					if (u.length != 2) return "ERROR|price wants size|cut pairs, got [" + pairs[k] + "]"
					long[] r = count(range(u[0]), cutOf(u[1].trim()))
					if (k > 0) sb.append(";")
					sb.append(r[0]).append(",").append(r[1])
				}
				return sb.toString()
			}
			return "ERROR|unknown command [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	// The size range in pixels, as the command's dialog makes it, on the labelled mask's calibration.
	double[] range(String spec) {
		String[] mm = Tools.split(spec, " -")
		double mins = mm.length >= 1 ? Tools.parseDouble(mm[0]) : 0.0d
		double maxs = mm.length == 2 ? Tools.parseDouble(mm[1]) : Double.NaN
		double lo = Double.isNaN(mins) ? 0.0d : mins / unitSquared
		double hi = Double.isNaN(maxs) ? Double.POSITIVE_INFINITY : maxs / unitSquared
		if (lo < 0.0d) lo = 0.0d
		if (hi < lo) hi = Double.POSITIVE_INFINITY
		double[] r = new double[2]
		r[0] = lo; r[1] = hi
		return r
	}

	// The cut as the float the threshold compares against; "off" is -Infinity, which every object passes.
	float cutOf(String s) {
		if (s == "off") return Float.NEGATIVE_INFINITY
		if (!seeded) throw new IllegalStateException("a cut was given but the labeling had no seed image")
		return (float) Double.parseDouble(s)
	}

	String label(int seedId, int cn) {
		if (cn != 4 && cn != 8) return "ERROR|connectivity must be 4 or 8, not " + cn
		ImagePlus imp = WindowManager.getCurrentImage()
		if (imp == null) return "ERROR|no image open"
		if (imp.getBitDepth() != 8) return "ERROR|" + imp.getTitle() + " is not 8-bit"
		if (imp.getRoi() != null) return "ERROR|" + imp.getTitle() + " has a selection"
		ImageProcessor ip = imp.getProcessor()
		int ww = ip.getWidth(), hh = ip.getHeight(), n = ww * hh
		int[] hist = ip.getHistogram()
		if (hist[0] + hist[255] != n) return "ERROR|" + imp.getTitle() + " is not a 0/255 mask"
		int fgv = foreground(imp, ip)
		if (fgv < 0) return "ERROR|the threshold selects both or neither of 0 and 255"
		int nfg = fgv == 255 ? hist[255] : hist[0]
		FloatBuffer sf = null
		ShortBuffer ss = null
		if (seedId != 0) {
			ImagePlus simp = WindowManager.getImage(seedId)
			if (simp == null) return "ERROR|no image with ID " + seedId
			if (simp.getWidth() != ww || simp.getHeight() != hh) return "ERROR|the seed image is another size"
			Object px = simp.getProcessor().getPixels()
			if (px instanceof float[]) sf = FloatBuffer.wrap((float[]) px)
			else if (px instanceof short[]) ss = ShortBuffer.wrap((short[]) px)
			else return "ERROR|the seed image must be 16- or 32-bit"
		}
		IntBuffer L = IntBuffer.allocate(n)
		IntBuffer A = IntBuffer.allocate(nfg + 1)
		FloatBuffer M = FloatBuffer.allocate(nfg + 1)
		IntBuffer q = IntBuffer.allocate(Math.max(nfg, 1))
		int k = labelAll(ByteBuffer.wrap((byte[]) ip.getPixels()), L, A, M, q, ww, n, (byte) fgv, sf, ss, (float) 1e30d, cn)
		// Kept at the object count: sized for every foreground pixel, they held
		// eight bytes for each until the next labelling
		IntBuffer AK = IntBuffer.allocate(k + 1)
		FloatBuffer MK = FloatBuffer.allocate(k + 1)
		for (int o = 1; o <= k; o++) { AK.put(o, A.get(o)); MK.put(o, M.get(o)) }
		w = ww; h = hh; nObj = k; conn = cn
		unitSquared = imp.getCalibration().pixelWidth * imp.getCalibration().pixelHeight
		seeded = seedId != 0
		lab = L; area = AK; maxv = MK
		return "OK|" + k + "|" + nfg + "|" + cn
	}

	static int labelAll(ByteBuffer p, IntBuffer L, IntBuffer A, FloatBuffer M, IntBuffer q, int w, int n, byte fg,
			FloatBuffer sf, ShortBuffer ss, float chi, int cn) {
		int k = 0
		for (int i = 0; i < n; i++) {
			if (p.get(i) != fg || L.get(i) != 0) continue
			k++
			int a = cn == 8 ? flood8(p, L, q, i, w, n, fg, k) : flood4(p, L, q, i, w, n, fg, k)
			A.put(k, a)
			float m = Float.NEGATIVE_INFINITY
			if (sf != null) m = max32(sf, q, a, chi)
			else if (ss != null) m = max16(ss, q, a, chi)
			M.put(k, m)
		}
		return k
	}

	// The 8-connected object of start, labelled k in L and listed in q. Returns its size.
	static int flood8(ByteBuffer p, IntBuffer L, IntBuffer q, int start, int w, int n, byte fg, int k) {
		int head = 0, tail = 0
		L.put(start, k)
		q.put(tail++, start)
		while (head < tail) {
			int j = q.get(head++)
			int x = j - Math.floorDiv(j, w) * w
			int xa = x > 0 ? j - 1 : j, xb = x < w - 1 ? j + 1 : j
			for (int m = xa; m <= xb; m++) {
				if (m >= w) { int u = m - w; if (p.get(u) == fg && L.get(u) == 0) { L.put(u, k); q.put(tail++, u) } }
				if (p.get(m) == fg && L.get(m) == 0) { L.put(m, k); q.put(tail++, m) }
				int d = m + w
				if (d < n && p.get(d) == fg && L.get(d) == 0) { L.put(d, k); q.put(tail++, d) }
			}
		}
		return tail
	}

	// The 4-connected object of start: left, right, up, down only.
	static int flood4(ByteBuffer p, IntBuffer L, IntBuffer q, int start, int w, int n, byte fg, int k) {
		int head = 0, tail = 0
		L.put(start, k)
		q.put(tail++, start)
		while (head < tail) {
			int j = q.get(head++)
			int x = j - Math.floorDiv(j, w) * w
			if (x > 0) { int u = j - 1; if (p.get(u) == fg && L.get(u) == 0) { L.put(u, k); q.put(tail++, u) } }
			if (x < w - 1) { int u = j + 1; if (p.get(u) == fg && L.get(u) == 0) { L.put(u, k); q.put(tail++, u) } }
			if (j >= w) { int u = j - w; if (p.get(u) == fg && L.get(u) == 0) { L.put(u, k); q.put(tail++, u) } }
			if (j + w < n) { int u = j + w; if (p.get(u) == fg && L.get(u) == 0) { L.put(u, k); q.put(tail++, u) } }
		}
		return tail
	}

	static float max32(FloatBuffer s, IntBuffer q, int a, float chi) {
		float m = Float.NEGATIVE_INFINITY
		for (int k = 0; k < a; k++) {
			float v = s.get(q.get(k))
			if (v <= chi && v > m) m = v     // NaN fails both
		}
		return m
	}

	static float max16(ShortBuffer s, IntBuffer q, int a, float chi) {
		float m = Float.NEGATIVE_INFINITY
		for (int k = 0; k < a; k++) {
			float v = (float) (s.get(q.get(k)) & 0xffff)
			if (v <= chi && v > m) m = v
		}
		return m
	}

	// [kept objects, kept px]
	long[] count(double[] r, float c) {
		long[] out = new long[2]
		long ko = 0, kp = 0
		double lo = r[0], hi = r[1]
		for (int o = 1; o <= nObj; o++) {
			int a = area.get(o)
			if (a >= lo && a <= hi && maxv.get(o) >= c) { ko++; kp += a }
		}
		out[0] = ko; out[1] = kp
		return out
	}

	String render(String sizeSpec, String cutS) {
		ImagePlus imp = WindowManager.getCurrentImage()
		if (imp == null) return "ERROR|no image open"
		if (imp.getBitDepth() != 8) return "ERROR|" + imp.getTitle() + " is not 8-bit"
		ImageProcessor ip = imp.getProcessor()
		if (ip.getWidth() != w || ip.getHeight() != h) return "ERROR|" + imp.getTitle() + " is not the labeled size"
		double[] r = range(sizeSpec)
		float c = cutOf(cutS)
		ByteBuffer keep = ByteBuffer.allocate(nObj + 1)
		long ko = 0, kp = 0
		double lo = r[0], hi = r[1]
		for (int o = 1; o <= nObj; o++) {
			int a = area.get(o)
			if (a >= lo && a <= hi && maxv.get(o) >= c) { keep.put(o, (byte) 255); ko++; kp += a }
		}
		paint(ByteBuffer.wrap((byte[]) ip.getPixels()), lab, keep, w * h)
		imp.updateAndDraw()
		return "OK|" + ko + "|" + kp
	}

	/* The objects in the size range with at least sh of their pixels at or above
	 * cut in the image sid. A pixel counts with (float) cut <= v <= (float) 1e30,
	 * as the seed's cutoff compares, which is Convert to Mask's rule on a 32-bit
	 * image, so NaN never counts.
	 */
	String share(String sizeSpec, int sid, double cut, double sh) {
		ImagePlus imp = WindowManager.getCurrentImage()
		if (imp == null) return "ERROR|no image open"
		if (imp.getBitDepth() != 8) return "ERROR|" + imp.getTitle() + " is not 8-bit"
		ImageProcessor ip = imp.getProcessor()
		if (ip.getWidth() != w || ip.getHeight() != h) return "ERROR|" + imp.getTitle() + " is not the labeled size"
		ImagePlus simp = WindowManager.getImage(sid)
		if (simp == null) return "ERROR|no image with ID " + sid
		if (simp.getWidth() != w || simp.getHeight() != h) return "ERROR|the share image is another size"
		if (Double.isNaN(sh)) return "ERROR|the share is not a number"
		float lo = (float) cut, chi = (float) 1e30d
		int n = w * h
		IntBuffer cnt = IntBuffer.allocate(nObj + 1)
		Object px = simp.getProcessor().getPixels()
		if (px instanceof float[]) above32(FloatBuffer.wrap((float[]) px), lab, cnt, n, lo, chi)
		else if (px instanceof short[]) above16(ShortBuffer.wrap((short[]) px), lab, cnt, n, lo, chi)
		else if (px instanceof byte[]) above8(ByteBuffer.wrap((byte[]) px), lab, cnt, n, lo, chi)
		else return "ERROR|the share image must be 8-, 16- or 32-bit gray"
		double[] r = range(sizeSpec)
		ByteBuffer keep = ByteBuffer.allocate(nObj + 1)
		long ko = 0, kp = 0
		double rlo = r[0], rhi = r[1]
		for (int o = 1; o <= nObj; o++) {
			int a = area.get(o)
			if (a >= rlo && a <= rhi && cnt.get(o) >= sh * a) { keep.put(o, (byte) 255); ko++; kp += a }
		}
		paint(ByteBuffer.wrap((byte[]) ip.getPixels()), lab, keep, n)
		imp.updateAndDraw()
		return "OK|" + ko + "|" + kp
	}

	static void above32(FloatBuffer s, IntBuffer L, IntBuffer cnt, int n, float lo, float chi) {
		for (int i = 0; i < n; i++) {
			int o = L.get(i)
			if (o == 0) continue
			float v = s.get(i)
			if (v >= lo && v <= chi) cnt.put(o, cnt.get(o) + 1)     // NaN fails both
		}
	}

	static void above16(ShortBuffer s, IntBuffer L, IntBuffer cnt, int n, float lo, float chi) {
		for (int i = 0; i < n; i++) {
			int o = L.get(i)
			if (o == 0) continue
			float v = (float) (s.get(i) & 0xffff)
			if (v >= lo && v <= chi) cnt.put(o, cnt.get(o) + 1)
		}
	}

	static void above8(ByteBuffer s, IntBuffer L, IntBuffer cnt, int n, float lo, float chi) {
		for (int i = 0; i < n; i++) {
			int o = L.get(i)
			if (o == 0) continue
			float v = (float) (s.get(i) & 0xff)
			if (v >= lo && v <= chi) cnt.put(o, cnt.get(o) + 1)
		}
	}

	static void paint(ByteBuffer p, IntBuffer L, ByteBuffer keep, int n) {
		for (int i = 0; i < n; i++) p.put(i, keep.get(L.get(i)))
	}

	static int foreground(ImagePlus imp, ImageProcessor ip) {
		double t1 = ip.getMinThreshold(), t2 = ip.getMaxThreshold()
		if (t1 == ImageProcessor.NO_THRESHOLD) {
			if (!Prefs.blackBackground && !imp.isInvertedLut()) return 0
			return 255
		}
		boolean has0 = t1 <= 0 && 0 <= t2, has255 = t1 <= 255 && 255 <= t2
		if (has0 == has255) return -1
		return has255 ? 255 : 0
	}
}
