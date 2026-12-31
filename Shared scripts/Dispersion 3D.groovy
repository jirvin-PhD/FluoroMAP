// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Dispersion 3D - one 3D selection's dispersion statistics, compiled: what
 * Dispersion 3D's MeasureOne built plane by plane in the macro, for every region
 * (the whole column, In and Outside a mask) and channel, in one call.
 *
 * WHY. The routine spent 87% of its time in the macro interpreter: on every
 * plane the mask's two regions traced and added to the overlay (the block's
 * MaskRegions), each region selected on each channel, a 65,536-bin histogram
 * read (BuildHistogram) and summed into the region's in a macro loop, then each
 * region's histogram walked again for the clipped mean, the Gini coefficient
 * and the half-signal volume. About 1.6 s a four-channel 36-plane selection.
 *
 * THE NUMBERS ARE THE ROUTINE'S, IN ITS ORDER:
 *   the regions   the outline, Original Image's overlay entry 0, filled; In its
 *                 pixels where the mask's plane is 255 (8-bit) or nonzero
 *                 (16-bit), Outside where it is 0, as MaskRegions' set algebra
 *                 gives them; a region empty on a plane adds nothing there
 *   each plane    a region's values on a channel, gathered in the order ImageJ
 *                 walks a selection, measured by ImageStatistics with no
 *                 calibration (getRawStatistics' count, mean, SD, min and max),
 *                 and pooled into the region's through every plane by
 *                 Dispersion3DPool's arithmetic (Chan's), term for term
 *   the histogram the region's values counted at their own value through every
 *                 plane, at 8 and 16 bits; at 32 bits none is kept and the
 *                 region's histogram is marked failed, as BuildHistogram refuses
 *                 a 32-bit image
 *   the readouts  with b the channel's background (0 for none), w = max(v - b, 0):
 *                 the mean of w (b 0: the pooled mean), the Gini coefficient
 *                 with (n - 1) in its denominator, and the share of the voxels
 *                 holding half the signal walking down from the brightest,
 *                 ShiftedVoxelMean's, GiniFromVoxels' and
 *                 HalfSignalVolumeFromVoxels' sums in their order; NaN when the
 *                 histogram failed, there is one voxel or none, or the mean of
 *                 w is not above 0 (Dispersion3DOfRegion decides what is shown)
 *
 * Command (arguments in fluoromap.dispersion3d.args, read and cleared; the
 * answer through toString()):
 *   measure|<image id>|<mask id, 0 for none>|<slots>|<want>|<stat>|<backgrounds>
 *          slots: each channel's slot in the image, comma-separated, in the
 *          routine's order; want and stat: three 0/1 for the whole column, In
 *          and Outside (a region measured, a statistic ticked for it);
 *          backgrounds: one a channel, comma-separated. Region r is
 *          part x channels + the channel's place.
 *            OK|<regions>
 *            <r>,<n>,<mean>,<M2>,<lo>,<hi>,<histogram 1/0>,<mean of w>,<Gini>,<half-signal volume>
 *          one line a region after the first, joined by "\n", each double as
 *          Double.toString writes it, which parseFloat reads back exactly
 *
 * Reached as the other helpers are: from FluoroMAP-helpers.jar by the block's
 * CompiledLoad (Dispersion3DLoad, which a harness may point at a root of its own
 * through Dispersion3DRoot, as Objects3DLoad does), kept in ImageJ's property
 * store, called through Dispersion3DCall's call().
 *
 * @CompileStatic; no array subscripts in the per-pixel loops (outlineList,
 * splitByMask8, splitByMask16, gather8, gather16, gather32, count8, count16)
 * or the histogram walks (shiftedMean, gini, half): Groovy 4 compiles a[i] to
 * INVOKEDYNAMIC even when static (IJM Book of Laws, Performance). After any edit,
 * check with ASM's Textifier that they hold none, and that the numbers have
 * not moved.
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.ImageStack
import ij.WindowManager
import ij.gui.Overlay
import ij.gui.Roi
import ij.measure.Measurements
import ij.process.ByteProcessor
import ij.process.FloatProcessor
import ij.process.ImageProcessor
import ij.process.ImageStatistics
import ij.process.ShortProcessor
import java.nio.ByteBuffer
import java.nio.FloatBuffer
import java.nio.IntBuffer
import java.nio.ShortBuffer

@CompileStatic
class FluoroMapDispersion3D {

	static final String ARGS = "fluoromap.dispersion3d.args"
	// getRawStatistics(n, mean, min, max, std)'s measurements
	static final int FLAGS = Measurements.AREA | Measurements.MEAN | Measurements.MIN_MAX | Measurements.STD_DEV

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP dispersion 3D (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.split("\\|", -1)
			if (t[0] == "nop") return "OK|"
			if (t[0] == "measure" && t.length == 7)
				return measure(num(t[1]), num(t[2]), t[3], t[4], t[5], t[6])
			return "ERROR|unknown command [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	static int num(String s) {
		return (int) Double.parseDouble(s.trim())
	}

	String measure(int imgId, int maskId, String slotText, String wantText, String statText, String bgText) {
		ImagePlus imp = WindowManager.getImage(imgId)
		if (imp == null) return "ERROR|no image " + imgId
		if (imp.getNFrames() != 1) return "ERROR|the selection has frames"
		int w = imp.getWidth(), h = imp.getHeight(), nZ = imp.getNSlices(), depth = imp.getBitDepth()
		if (depth != 8 && depth != 16 && depth != 32) return "ERROR|a " + depth + "-bit selection"
		Overlay ov = imp.getOverlay()
		if (ov == null || ov.size() == 0) return "ERROR|the selection has no outline"
		Roi outline = ov.get(0)
		ByteProcessor ob = new ByteProcessor(w, h)
		ob.setValue(255)
		ob.fill(outline)
		ImageStack mst = null
		int md = 0
		if (maskId != 0) {
			ImagePlus mimp = WindowManager.getImage(maskId)
			if (mimp == null) return "ERROR|no mask image " + maskId
			if (mimp.getWidth() != w || mimp.getHeight() != h || mimp.getStackSize() != nZ)
				return "ERROR|the mask is not the selection's size and planes"
			md = mimp.getBitDepth()
			if (md != 8 && md != 16) return "ERROR|a " + md + "-bit mask"
			mst = mimp.getStack()
		}
		String[] slots = slotText.split(",")
		String[] wants = wantText.split(",")
		String[] stats = statText.split(",")
		String[] bgs = bgText.split(",")
		int nc = slots.length
		if (wants.length != 3 || stats.length != 3 || bgs.length != nc) return "ERROR|the arguments do not fit [" + wantText + "|" + statText + "|" + bgText + "]"

		// The regions, part-major: a typed chain, so no loop below reads a subscript
		Region first = null, last = null
		for (int p = 0; p < 3; p++) {
			for (int k = 0; k < nc; k++) {
				Region g = new Region()
				g.part = p
				g.slot = num(slots[k])
				g.bg = Double.parseDouble(bgs[k])
				g.want = wants[p].trim() == "1"
				g.histOk = stats[p].trim() == "1"
				if (g.histOk && depth != 32) g.counts = new int[depth == 16 ? 65536 : 256]
				if (first == null) first = g
				else last.next = g
				last = g
			}
		}
		ImageStack st = imp.getStack()
		int n = w * h
		int[] i0 = new int[n], i1 = new int[n], i2 = new int[n]
		IntBuffer I0 = IntBuffer.wrap(i0), I1 = IntBuffer.wrap(i1), I2 = IntBuffer.wrap(i2)
		ByteBuffer O = ByteBuffer.wrap((byte[]) ob.getPixels())
		int n0 = outlineList(O, n, I0)
		for (int z = 1; z <= nZ; z++) {
			int n1 = 0, n2 = 0
			if (mst != null) {
				if (md == 8) n1 = splitByMask8(ByteBuffer.wrap((byte[]) mst.getPixels(z)), I0, n0, I1, I2)
				else n1 = splitByMask16(ShortBuffer.wrap((short[]) mst.getPixels(z)), I0, n0, I1, I2)
				n2 = lastOutside
			}
			for (Region g = first; g != null; g = g.next) {
				if (!g.want) continue
				IntBuffer I = g.part == 0 ? I0 : (g.part == 1 ? I1 : I2)
				int np = g.part == 0 ? n0 : (g.part == 1 ? n1 : n2)
				if (g.part > 0 && np == 0) continue
				ImageProcessor cp = st.getProcessor(imp.getStackIndex(g.slot, z, 1))
				ImageProcessor vp = gather(cp, depth, I, np)
				ImageStatistics s = ImageStatistics.getStatistics(vp, FLAGS, null)
				pool(g, (double) s.pixelCount, s.mean, s.stdDev, s.min, s.max)
				if (g.histOk) {
					if (depth == 32) { g.histOk = false; g.counts = null }
					else if (depth == 16) count16(ShortBuffer.wrap((short[]) cp.getPixels()), I, np, IntBuffer.wrap(g.counts))
					else count8(ByteBuffer.wrap((byte[]) cp.getPixels()), I, np, IntBuffer.wrap(g.counts))
				}
			}
		}

		StringBuilder sb = new StringBuilder()
		int r = 0
		for (Region g = first; g != null; g = g.next) {
			double shifted = Double.NaN, gi = Double.NaN, hf = Double.NaN
			if (g.histOk && g.counts != null && g.n > 0) {
				IntBuffer C = IntBuffer.wrap(g.counts)
				int lo = (int) g.lo, hi = (int) g.hi
				shifted = g.mean
				if (g.bg != 0d) shifted = shiftedMean(C, g.n, lo, hi, g.bg)
				if (g.n > 1d && shifted > 0d) {
					gi = gini(C, g.n, shifted, lo, hi, g.bg)
					hf = half(C, g.n, shifted, lo, hi, g.bg)
				}
			}
			sb.append('\n').append(r).append(',').append(String.valueOf(g.n)).append(',').append(String.valueOf(g.mean))
			sb.append(',').append(String.valueOf(g.m2)).append(',').append(String.valueOf(g.lo)).append(',').append(String.valueOf(g.hi))
			sb.append(',').append(g.histOk ? "1" : "0").append(',').append(String.valueOf(shifted))
			sb.append(',').append(String.valueOf(gi)).append(',').append(String.valueOf(hf))
			r++
		}
		return "OK|" + r + sb.toString()
	}

	// Outside's count on the last plane split (splitByMask8/16 return In's)
	int lastOutside = 0

	// The outline's pixels, in raster order
	static int outlineList(ByteBuffer O, int n, IntBuffer I0) {
		int k = 0
		for (int i = 0; i < n; i++) {
			if (O.get(i) == (byte) 0) continue
			I0.put(k, i)
			k++
		}
		return k
	}

	/* The outline's pixels split by the mask's plane, in raster order: In where it
	 * is 255, Outside where it is 0, any other value in neither, as MaskRegions'
	 * AND and Subtract on 0/255 images followed by a threshold at 255 give them
	 */
	int splitByMask8(ByteBuffer M, IntBuffer I0, int n0, IntBuffer I1, IntBuffer I2) {
		int a = 0, b = 0
		for (int j = 0; j < n0; j++) {
			int i = I0.get(j)
			int v = M.get(i) & 0xff
			if (v == 255) { I1.put(a, i); a++ }
			else if (v == 0) { I2.put(b, i); b++ }
		}
		lastOutside = b
		return a
	}

	// A 16-bit mask's plane, made 0/255 first as MaskRegions makes it: nonzero is In
	int splitByMask16(ShortBuffer M, IntBuffer I0, int n0, IntBuffer I1, IntBuffer I2) {
		int a = 0, b = 0
		for (int j = 0; j < n0; j++) {
			int i = I0.get(j)
			if (M.get(i) != (short) 0) { I1.put(a, i); a++ }
			else { I2.put(b, i); b++ }
		}
		lastOutside = b
		return a
	}

	static ImageProcessor gather(ImageProcessor cp, int depth, IntBuffer I, int np) {
		if (depth == 16) {
			short[] d = new short[np]
			gather16(ShortBuffer.wrap((short[]) cp.getPixels()), ShortBuffer.wrap(d), I, np)
			return new ShortProcessor(np, 1, d, null)
		}
		if (depth == 8) {
			byte[] d = new byte[np]
			gather8(ByteBuffer.wrap((byte[]) cp.getPixels()), ByteBuffer.wrap(d), I, np)
			return new ByteProcessor(np, 1, d, null)
		}
		float[] d = new float[np]
		gather32(FloatBuffer.wrap((float[]) cp.getPixels()), FloatBuffer.wrap(d), I, np)
		return new FloatProcessor(np, 1, d, null)
	}

	static void gather16(ShortBuffer S, ShortBuffer D, IntBuffer I, int np) {
		for (int j = 0; j < np; j++) D.put(j, S.get(I.get(j)))
	}

	static void gather8(ByteBuffer S, ByteBuffer D, IntBuffer I, int np) {
		for (int j = 0; j < np; j++) D.put(j, S.get(I.get(j)))
	}

	static void gather32(FloatBuffer S, FloatBuffer D, IntBuffer I, int np) {
		for (int j = 0; j < np; j++) D.put(j, S.get(I.get(j)))
	}

	static void count16(ShortBuffer S, IntBuffer I, int np, IntBuffer C) {
		for (int j = 0; j < np; j++) {
			int v = S.get(I.get(j)) & 0xffff
			C.put(v, C.get(v) + 1)
		}
	}

	static void count8(ByteBuffer S, IntBuffer I, int np, IntBuffer C) {
		for (int j = 0; j < np; j++) {
			int v = S.get(I.get(j)) & 0xff
			C.put(v, C.get(v) + 1)
		}
	}

	// Dispersion3DPool, term for term
	static void pool(Region g, double qN, double qMean, double qSd, double qLo, double qHi) {
		if (qN < 1d) return
		double qM2 = 0d
		if (qN > 1d) qM2 = qSd * qSd * (qN - 1d)
		if (g.n == 0d) {
			g.n = qN
			g.mean = qMean
			g.m2 = qM2
			g.lo = qLo
			g.hi = qHi
			return
		}
		double qAll = g.n + qN
		double qDelta = qMean - g.mean
		g.m2 = g.m2 + qM2 + qDelta * qDelta * g.n * qN / qAll
		g.mean = g.mean + qDelta * qN / qAll
		g.n = qAll
		if (qLo < g.lo) g.lo = qLo
		if (qHi > g.hi) g.hi = qHi
	}

	// ShiftedVoxelMean: the mean of w over the region's nVox voxels
	static double shiftedMean(IntBuffer C, double nVox, int mn, int mx, double bg) {
		double sm = 0d
		for (int v = mn; v <= mx; v++) {
			double c = C.get(v)
			if (c <= 0d) continue
			double w = v - bg
			if (w < 0d) w = 0d
			sm += c * w
		}
		return sm / nVox
	}

	// GiniFromVoxels, the sample form
	static double gini(IntBuffer C, double nVox, double meanVal, int mn, int mx, double bg) {
		double cum = 0d, s = 0d
		for (int v = mn; v <= mx; v++) {
			double c = C.get(v)
			if (c <= 0d) continue
			double w = v - bg
			if (w < 0d) w = 0d
			s += (2d * (c * cum + c * (c + 1d) / 2d) - c * (nVox + 1d)) * w
			cum += c
		}
		return s / (meanVal * nVox * (nVox - 1d))
	}

	// HalfSignalVolumeFromVoxels: walking down from the brightest, the last value taken in part
	static double half(IntBuffer C, double nVox, double meanVal, int mn, int mx, double bg) {
		double total = meanVal * nVox
		double running = 0d, used = 0d
		for (int v = mx; v >= mn; v--) {
			double c = C.get(v)
			if (c <= 0d) continue
			double w = v - bg
			if (w <= 0d) continue
			if (running + c * w >= total / 2d) {
				used += (total / 2d - running) / w
				break
			}
			running += c * w
			used += c
		}
		return used / nVox
	}

	// One region: its part and channel slot, background, what is asked of it, and what the planes pooled
	@CompileStatic
	static class Region {
		int part
		int slot
		double bg
		boolean want
		boolean histOk
		int[] counts
		double n, mean, m2, lo, hi
		Region next
	}
}
