// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Flat field - the flat-field correction of one plane, compiled: what
 * FlatFieldRun.correct (1 ROI selection/Flat-field run.js) applies to every z
 * and t plane of each corrected channel. Its only correction: the script's own
 * per-pixel loop is gone.
 *
 * WHY. The script's loop took about 65 ms a 2464 x 2056 plane warm and 0.2-0.4 s
 * on a run's first planes; this takes about 26 ms and is warm after a plane
 * (24
 * camera-size planes at 16 and 8 bits, every pixel and every count the
 * script's).
 *
 * THE CORRECTION, as FlatFieldBaSiC.applyPlane (Flat-field estimation.js, the
 * port verified against numpy) computes it, in one pass written into the plane:
 *   v = (raw - dark) / flat + level, in double precision, the flat and dark
 *       the camera's (float pixels, W wide), (ox, oy) where the plane's pixel
 *       (0, 0) sat on the camera
 *   a raw 0 is kept 0 (a pixel the camera never read)
 *   a raw value equal to the plane's maximum is set, after the pass, to the
 *       highest corrected value of the plane, rounded and capped at the depth's
 *       ceiling: a saturated pixel stays the brightest
 *   every other value is rounded half up (floor(v + 0.5)), raised to 1 when
 *       below 1 (so it is never read as unread), capped at 255 or 65535
 *   the highest corrected value counts every pixel, zeros and maxima included
 * 8- and 16-bit only. Returns the counts, as doubles: zeros kept, maximum
 * pixels set, the value they were set to, pixels raised to 1, pixels capped.
 *
 * Reached through ImageJ's property store: Setup's FlatFieldLoad calls the
 * block's CompiledLoad("Flat field.groovy", "FluoroMapFlatField", "flatfield",
 * ...), the two utilities their FlatFieldHelperLoad, and Flat-field run.js takes
 * the instance (fluoromap.flatfield.obj) and calls applyInPlace on each plane.
 *
 * @CompileStatic; no array subscripts in the per-pixel loops (rows16, rows8,
 * writeTops16, writeTops8): Groovy 4 compiles a[i] to INVOKEDYNAMIC even when
 * static (IJM Book of Laws, Performance). After any edit, check with ASM's Textifier
 * that they hold none, and that the output has not moved.
 */
import groovy.transform.CompileStatic
import ij.measure.Measurements
import ij.process.ImageProcessor
import ij.process.ImageStatistics
import java.nio.ByteBuffer
import java.nio.FloatBuffer
import java.nio.IntBuffer
import java.nio.ShortBuffer

@CompileStatic
class FluoroMapFlatField {

	// Working space: the indices of a plane's maximum pixels, grown when a plane is larger
	int[] tops = new int[0]

	String toString() {
		return "FluoroMAP flat-field correction (applyInPlace)"
	}

	double[] applyInPlace(ImageProcessor ip, float[] flat, float[] dark, int W, double level, int ox, int oy) {
		int w = ip.getWidth(), h = ip.getHeight(), depth = ip.getBitDepth()
		if (depth != 8 && depth != 16) throw new IllegalArgumentException("a " + depth + "-bit plane cannot be flat-field corrected")
		double top = ImageStatistics.getStatistics(ip, Measurements.MIN_MAX, null).max
		if (tops.length < w * h) tops = new int[w * h]
		Pass ps = new Pass()
		if (depth == 16)
			rows16(ShortBuffer.wrap((short[]) ip.getPixels()), w, h, FloatBuffer.wrap(flat), FloatBuffer.wrap(dark), W, level, ox, oy, top, IntBuffer.wrap(tops), ps)
		else
			rows8(ByteBuffer.wrap((byte[]) ip.getPixels()), w, h, FloatBuffer.wrap(flat), FloatBuffer.wrap(dark), W, level, ox, oy, top, IntBuffer.wrap(tops), ps)
		double ceiling = depth == 16 ? 65535d : 255d
		double topOut = Math.min(Math.floor(ps.hi + 0.5d), ceiling)
		if (depth == 16) writeTops16(ShortBuffer.wrap((short[]) ip.getPixels()), IntBuffer.wrap(tops), ps.nTop, topOut)
		else writeTops8(ByteBuffer.wrap((byte[]) ip.getPixels()), IntBuffer.wrap(tops), ps.nTop, topOut)
		double[] out = new double[5]
		out[0] = ps.zeros
		out[1] = ps.nTop
		out[2] = topOut
		out[3] = ps.ones
		out[4] = ps.clamped
		return out
	}

	static void rows16(ShortBuffer P, int w, int h, FloatBuffer F, FloatBuffer D, int W, double level, int ox, int oy, double top, IntBuffer T, Pass ps) {
		double hi = Double.NEGATIVE_INFINITY
		long zeros = 0, ones = 0, clamped = 0
		int nTop = 0
		for (int y = 0; y < h; y++) {
			int base = y * w, cam = (y + oy) * W + ox
			for (int x = 0; x < w; x++) {
				int r = P.get(base + x) & 0xffff
				double v = (r - (double) D.get(cam + x)) / (double) F.get(cam + x) + level
				if (v > hi) hi = v
				if (r == 0) { zeros++; continue }
				if (r == top) { T.put(nTop, base + x); nTop++; continue }
				v = Math.floor(v + 0.5d)
				if (v < 1d) { v = 1d; ones++ }
				else if (v > 65535d) { v = 65535d; clamped++ }
				P.put(base + x, (short) ((int) v))
			}
		}
		ps.hi = hi
		ps.zeros = zeros
		ps.ones = ones
		ps.clamped = clamped
		ps.nTop = nTop
	}

	static void rows8(ByteBuffer P, int w, int h, FloatBuffer F, FloatBuffer D, int W, double level, int ox, int oy, double top, IntBuffer T, Pass ps) {
		double hi = Double.NEGATIVE_INFINITY
		long zeros = 0, ones = 0, clamped = 0
		int nTop = 0
		for (int y = 0; y < h; y++) {
			int base = y * w, cam = (y + oy) * W + ox
			for (int x = 0; x < w; x++) {
				int r = P.get(base + x) & 0xff
				double v = (r - (double) D.get(cam + x)) / (double) F.get(cam + x) + level
				if (v > hi) hi = v
				if (r == 0) { zeros++; continue }
				if (r == top) { T.put(nTop, base + x); nTop++; continue }
				v = Math.floor(v + 0.5d)
				if (v < 1d) { v = 1d; ones++ }
				else if (v > 255d) { v = 255d; clamped++ }
				P.put(base + x, (byte) ((int) v))
			}
		}
		ps.hi = hi
		ps.zeros = zeros
		ps.ones = ones
		ps.clamped = clamped
		ps.nTop = nTop
	}

	// The maximum pixels, all set to the plane's highest corrected value
	static void writeTops16(ShortBuffer P, IntBuffer T, int n, double value) {
		short s = (short) ((int) value)
		for (int i = 0; i < n; i++) P.put(T.get(i), s)
	}

	static void writeTops8(ByteBuffer P, IntBuffer T, int n, double value) {
		byte b = (byte) ((int) value)
		for (int i = 0; i < n; i++) P.put(T.get(i), b)
	}

	// What one pass found: the highest corrected value, the three counts, the maximum pixels set aside
	@CompileStatic
	static class Pass {
		double hi = Double.NEGATIVE_INFINITY
		long zeros, ones, clamped
		int nTop
	}
}
