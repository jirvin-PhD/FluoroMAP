// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Colocalization - Pearson's correlation, Manders' M1 and M2, and the Pearson of
 * the pixels where both count, of two channels over the pixels inside a mask, in
 * two passes of sums; and Costes' thresholds for them.
 *
 * A pixel is inside when the mask is not 0 there. The two channels are given as
 * an image and a channel (the C position, 1-based); they may be one image's two
 * channels or two images'. Every z plane is read, so a stack and a mask stack
 * of the same depth work as a plane and a mask do. Frame 1 only. 8, 16 and
 * 32-bit channels are read as their values (getf); RGB is refused.
 *
 * Each channel value has an offset taken off it as it is read, a = A - offA and
 * b = B - offB. The pixels are not changed: this is the field background coming
 * off the numbers. Pearson is the same whatever the offsets.
 *
 * Pass 1, over the inside pixels:
 *   n, the sums of a and of b, so the means
 *   a pixel COUNTS in channel A when a > tA (rule `above`) or a >= tA (rule
 *   `atleast`), the same for B; with rule `none` nothing counts and M1, M2 are NaN
 *   sumA   = sum of a over the pixels where A counts      (nA of them)
 *   sumB   = sum of b over the pixels where B counts      (nB)
 *   sumAAB = sum of a over the pixels where both count    (nAB)
 *   sumBAB = sum of b over the pixels where both count
 * Pass 2, the centred sums against those means:
 *   sAA = sum (a - meanA)^2, sBB = sum (b - meanB)^2, sAB = sum (a - meanA)(b - meanB)
 *   and over the pixels where both count, against their own means
 *   (sumAAB / nAB, sumBAB / nAB): uAA, uBB, uAB the same way
 * Then
 *   Pearson = sAB / sqrt(sAA * sBB)            NaN when either channel is flat
 *   M1 = sumAAB / sumA, M2 = sumBAB / sumB     NaN when nothing counts in that channel
 *   rAbove = uAB / sqrt(uAA * uBB)             the Pearson of the pixels where both
 *                                              count; NaN with rule none, under 3
 *                                              such pixels (two always give 1 or
 *                                              -1), or either flat there.
 *                                              Coloc 2's "above threshold" Pearson
 *                                              takes pixels above EITHER threshold
 *
 * M1 with rule `above` and tA = tB = 0 is Manders' original coefficient on
 * background-subtracted pixels: the share of A's intensity lying where B is
 * above its background. With rule `atleast` and offsets 0 it is CellProfiler
 * 4.2.8's MeasureColocalization within objects: tA a share of the object's
 * maximum, and the denominator thresholded too.
 *
 * Two passes, not one: the centred sums are formed against the means rather
 * than as n*sum(a*a) - sum(a)^2, which loses digits on a dim, flat channel.
 * Everything accumulates in double.
 *
 * COSTES' THRESHOLD (costes; Costes et al. 2004, Biophys J 86:3993), over the
 * same inside pixels, every z plane pooled, on the raw values (no offset):
 *   1. The line. The orthogonal regression of B on A (the major axis, as
 *      Coloc 2 fits it): B = m A + c, with
 *        vAA = n sum(A^2) - sum(A)^2, vBB the same for B,
 *        vAB = n sum(AB) - sum(A) sum(B)   (each exact in integers, then one
 *                                           rounding to a double)
 *        d = vBB - vAA, root = sqrt(d^2 + 4 vAB^2)
 *        m = (d + root) / (2 vAB) when d >= 0, else 2 vAB / (root - d)
 *        c = meanB - m meanA
 *      The line is the same whichever channel is called A. No line, and no
 *      threshold, when vAB <= 0 (the channels' Pearson is not above 0:
 *      status `negative`) or when a channel is flat inside the mask (`flat`).
 *   2. The walk. One channel's threshold W steps down one grey level at a
 *      time, the other's is the line's value there: A walks when m <= 1, B
 *      when m > 1, so each step moves the other threshold by at most one level.
 *      Walking A: tA = t, tB = m t + c. Walking B: tB = t, tA = k t + q with
 *      k = 1/m, q = -c/m. t runs from the walking channel's largest value
 *      inside the mask down to 0.
 *   3. Which pixels. A pixel is ABOVE at t when a > tA AND b > tB, strictly in
 *      both; every other pixel is BELOW. So a pixel exactly at a threshold, a
 *      tie, is below. M1 and M2 at the thresholds (pair, rule `above`, offsets
 *      0) count exactly the pixels above in each channel.
 *   4. The stop. The threshold is the FIRST t from the top at which the
 *      Pearson of the pixels below is 0 or less (status `found`). A t at
 *      which the pixels below are fewer than 2, or flat in a channel, has no
 *      Pearson and the walk goes on. If the Pearson below never reaches 0 by
 *      t = 0 (status `never`: identical channels, or a shared structure down
 *      to the floor), there is no threshold: tA, tB and r are NaN.
 *   Exact, not sampled: every t is tried. A pixel goes above at the largest t
 *   at which it passes both tests, its entry e; the pixels are binned by e
 *   (one pass), and the above set's sums at t are the bins from the top down
 *   to t, so the pixels below at t are the whole mask's sums less those.
 *   Every sum is a whole number held in a long, and the sign of
 *   n sum(AB) - sum(A) sum(B) is taken in 128 bits, so the stop is decided
 *   without rounding; only the Pearson reported is rounded, once. The
 *   below set changes only at a t some pixel enters at, so only those t are
 *   evaluated, and the answer is the same as evaluating every t.
 *   8 and 16-bit only: a 32-bit channel has no grey levels to step through,
 *   and answers status `float`, no threshold. The sums are exact while the
 *   mask holds fewer than 2^31 pixels; a larger one is refused.
 *   What it differs from in Coloc 2 3.1.0: Coloc 2 rounds the
 *   line's threshold to a whole number, counts a pixel below when a < tA OR
 *   b < tB (so a pixel at a threshold is neither below nor above), and stops
 *   when the Pearson below drops under 1e-4 or rises from one step to the
 *   next, or at the walking threshold 1; its default, Bisection, halves
 *   instead of stepping. Its thresholded Manders count b >= tB, over the
 *   whole mask's sum of A.
 *
 * Commands, in fluoromap.coloc.args, | between fields (image IDs are the macro's
 * getImageID, negative):
 *   pair|<idA>|<chanA>|<idB>|<chanB>|<maskId>|<offA>|<offB>|<tA>|<tB>|<rule>
 *     -> OK|n|meanA|meanB|sAA|sBB|sAB|pearson|nA|sumA|nB|sumB|nAB|sumAAB|sumBAB|m1|m2|rAbove
 *   range|<id>|<chan>|<maskId>
 *     -> OK|n|min|max     the raw values inside the mask, no offset
 *   costes|<idA>|<chanA>|<idB>|<chanB>|<maskId>
 *     -> OK|n|m|c|walk|tA|tB|rBelow|nBelow|status
 *        walk A or B (- when there is no line), status found, never,
 *        negative, flat, float or empty; tA, tB, rBelow NaN and nBelow 0
 *        unless found
 * Offsets and thresholds are given as String.format("%a", x), the double exactly
 * (rulebook, "A number crosses into a call() as text"); a plain decimal reads too.
 * Numbers come back as Double.toString, which parses back to the same double.
 * n of 0 answers OK with NaN for everything else. Anything wrong answers
 * ERROR|<why>, and the macro stops on it.
 *
 * HOW A MACRO REACHES IT (IJM Book of Laws, "Compiled speed from a macro, with nothing
 * to install"): ColocalizationLoad, one CompiledLoad line, keeps one instance in
 * ImageJ's property store; ColocalizationCall puts the command in
 * fluoromap.coloc.args and asks the store for fluoromap.coloc.obj, whose
 * toString() runs it. The arguments are cleared as they are read.
 *
 * ⚠ NO ARRAY SUBSCRIPTS IN THE PIXEL LOOPS (pair, range, costesSums,
 * costesBins, costesWalk). Under @CompileStatic Groovy 4 compiles a[i] to an
 * INVOKEDYNAMIC; the loops read through ImageProcessor.get and getf, and the
 * bins through LongBuffer and IntBuffer, ordinary virtual calls. After any
 * edit, check with ASM's Textifier that those methods hold none, and that
 * every method is under 8000 bytes.
 *
 * No underscore in this file's name: under plugins/ Fiji would make it a menu
 * command.
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.ImageStack
import ij.WindowManager
import ij.process.ImageProcessor
import java.math.BigInteger
import java.nio.IntBuffer
import java.nio.LongBuffer

@CompileStatic
class FluoroMapColocalization {

	static final String ARGS = "fluoromap.coloc.args"

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP colocalization (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.split("\\|", -1)
			if (t[0] == "pair") {
				if (t.length != 11) return "ERROR|pair takes 10 fields, got [" + a + "]"
				return pair(id(t[1]), num(t[2]), id(t[3]), num(t[4]), id(t[5]),
					Double.parseDouble(t[6]), Double.parseDouble(t[7]),
					Double.parseDouble(t[8]), Double.parseDouble(t[9]), t[10])
			}
			if (t[0] == "range") {
				if (t.length != 4) return "ERROR|range takes 3 fields, got [" + a + "]"
				return range(id(t[1]), num(t[2]), id(t[3]))
			}
			if (t[0] == "costes") {
				if (t.length != 6) return "ERROR|costes takes 5 fields, got [" + a + "]"
				return costes(id(t[1]), num(t[2]), id(t[3]), num(t[4]), id(t[5]))
			}
			return "ERROR|no command " + t[0]
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	static int id(String s) { return (int) Double.parseDouble(s.trim()) }
	static int num(String s) { return (int) Double.parseDouble(s.trim()) }

	// The image, or why not
	static String check(ImagePlus imp, int ref, int chan, String what) {
		if (imp == null) return what + " (image " + ref + ") is not open"
		if (imp.getBitDepth() == 24) return what + " " + imp.getTitle() + " is RGB"
		if (chan < 1 || chan > imp.getNChannels()) return what + " " + imp.getTitle() + " has no channel " + chan
		return ""
	}

	static String checkMask(ImagePlus mask, int ref, ImagePlus imp) {
		if (mask == null) return "the mask (image " + ref + ") is not open"
		if (mask.getBitDepth() != 8) return "the mask " + mask.getTitle() + " is not 8-bit"
		if (mask.getWidth() != imp.getWidth() || mask.getHeight() != imp.getHeight())
			return "the mask " + mask.getTitle() + " is not the size of " + imp.getTitle()
		if (mask.getStackSize() != imp.getNSlices())
			return "the mask " + mask.getTitle() + " has " + mask.getStackSize() + " planes for " + imp.getNSlices() + " z planes"
		return ""
	}

	static ImageProcessor plane(ImagePlus imp, int chan, int z) {
		return imp.getStack().getProcessor(imp.getStackIndex(chan, z, 1))
	}

	static String pair(int idA, int chanA, int idB, int chanB, int maskId,
			double offA, double offB, double tA, double tB, String rule) {
		ImagePlus ia = WindowManager.getImage(idA)
		ImagePlus ib = WindowManager.getImage(idB)
		ImagePlus im = WindowManager.getImage(maskId)
		String why = check(ia, idA, chanA, "channel A")
		if (why == "") why = check(ib, idB, chanB, "channel B")
		if (why == "") why = checkMask(im, maskId, ia)
		if (why == "") why = checkMask(im, maskId, ib)
		if (why != "") return "ERROR|" + why
		int mode
		if (rule == "above") mode = 1
		else if (rule == "atleast") mode = 2
		else if (rule == "none") mode = 0
		else return "ERROR|no threshold rule " + rule

		int nz = ia.getNSlices()
		int npx = ia.getWidth() * ia.getHeight()
		ImageStack ms = im.getStack()

		// Pass 1: count, plain sums, Manders' sums
		long n = 0, nA = 0, nB = 0, nAB = 0
		double sa = 0, sb = 0, sumA = 0, sumB = 0, sumAAB = 0, sumBAB = 0
		for (int z = 1; z <= nz; z++) {
			ImageProcessor pa = plane(ia, chanA, z)
			ImageProcessor pb = plane(ib, chanB, z)
			ImageProcessor pm = ms.getProcessor(z)
			for (int i = 0; i < npx; i++) {
				if (pm.get(i) == 0) continue
				double a = (double) pa.getf(i) - offA
				double b = (double) pb.getf(i) - offB
				n++
				sa += a
				sb += b
				boolean ca = false, cb = false
				if (mode == 1) { ca = a > tA; cb = b > tB }
				else if (mode == 2) { ca = a >= tA; cb = b >= tB }
				if (ca) { nA++; sumA += a }
				if (cb) { nB++; sumB += b }
				if (ca && cb) { nAB++; sumAAB += a; sumBAB += b }
			}
		}
		double nan = Double.NaN
		if (n == 0) return "OK|0|" + nan + "|" + nan + "|" + nan + "|" + nan + "|" + nan + "|" + nan +
			"|0|" + nan + "|0|" + nan + "|0|" + nan + "|" + nan + "|" + nan + "|" + nan + "|" + nan
		double ma = sa / n, mb = sb / n
		double ua = (nAB > 0) ? sumAAB / nAB : 0.0d
		double ub = (nAB > 0) ? sumBAB / nAB : 0.0d

		// Pass 2: the centred sums, over every inside pixel and over those where both count
		double sAA = 0, sBB = 0, sAB = 0, uAA = 0, uBB = 0, uAB = 0
		for (int z = 1; z <= nz; z++) {
			ImageProcessor pa = plane(ia, chanA, z)
			ImageProcessor pb = plane(ib, chanB, z)
			ImageProcessor pm = ms.getProcessor(z)
			for (int i = 0; i < npx; i++) {
				if (pm.get(i) == 0) continue
				double a = (double) pa.getf(i) - offA
				double b = (double) pb.getf(i) - offB
				double da = a - ma
				double db = b - mb
				sAA += da * da
				sBB += db * db
				sAB += da * db
				boolean ca = false, cb = false
				if (mode == 1) { ca = a > tA; cb = b > tB }
				else if (mode == 2) { ca = a >= tA; cb = b >= tB }
				if (ca && cb) {
					double ea = a - ua
					double eb = b - ub
					uAA += ea * ea
					uBB += eb * eb
					uAB += ea * eb
				}
			}
		}
		double r = (sAA > 0 && sBB > 0) ? sAB / Math.sqrt(sAA * sBB) : nan
		double m1 = (mode != 0 && nA > 0) ? sumAAB / sumA : nan
		double m2 = (mode != 0 && nB > 0) ? sumBAB / sumB : nan
		double rAbove = (mode != 0 && nAB >= 3 && uAA > 0 && uBB > 0) ? uAB / Math.sqrt(uAA * uBB) : nan
		return "OK|" + n + "|" + Double.toString(ma) + "|" + Double.toString(mb) +
			"|" + Double.toString(sAA) + "|" + Double.toString(sBB) + "|" + Double.toString(sAB) +
			"|" + Double.toString(r) +
			"|" + nA + "|" + Double.toString(sumA) + "|" + nB + "|" + Double.toString(sumB) +
			"|" + nAB + "|" + Double.toString(sumAAB) + "|" + Double.toString(sumBAB) +
			"|" + Double.toString(m1) + "|" + Double.toString(m2) + "|" + Double.toString(rAbove)
	}

	static String range(int idI, int chan, int maskId) {
		ImagePlus ii = WindowManager.getImage(idI)
		ImagePlus im = WindowManager.getImage(maskId)
		String why = check(ii, idI, chan, "the channel")
		if (why == "") why = checkMask(im, maskId, ii)
		if (why != "") return "ERROR|" + why
		int nz = ii.getNSlices()
		int npx = ii.getWidth() * ii.getHeight()
		ImageStack ms = im.getStack()
		long n = 0
		double lo = Double.POSITIVE_INFINITY, hi = Double.NEGATIVE_INFINITY
		for (int z = 1; z <= nz; z++) {
			ImageProcessor pv = plane(ii, chan, z)
			ImageProcessor pm = ms.getProcessor(z)
			for (int i = 0; i < npx; i++) {
				if (pm.get(i) == 0) continue
				double v = (double) pv.getf(i)
				n++
				if (v < lo) lo = v
				if (v > hi) hi = v
			}
		}
		if (n == 0) return "OK|0|" + Double.NaN + "|" + Double.NaN
		return "OK|" + n + "|" + Double.toString(lo) + "|" + Double.toString(hi)
	}

	// ------------------------------------------------------------------ costes

	// The first pass's whole-number sums over the inside pixels, and each channel's range
	@CompileStatic
	static final class Sums {
		public long n
		public long sa
		public long sb
		public long saa
		public long sbb
		public long sab
		public int amin
		public int amax
		public int bmin
		public int bmax
	}

	static String costes(int idA, int chanA, int idB, int chanB, int maskId) {
		ImagePlus ia = WindowManager.getImage(idA)
		ImagePlus ib = WindowManager.getImage(idB)
		ImagePlus im = WindowManager.getImage(maskId)
		String why = check(ia, idA, chanA, "channel A")
		if (why == "") why = check(ib, idB, chanB, "channel B")
		if (why == "") why = checkMask(im, maskId, ia)
		if (why == "") why = checkMask(im, maskId, ib)
		if (why != "") return "ERROR|" + why
		if (ia.getBitDepth() == 32 || ib.getBitDepth() == 32) return costesNone(0L, "float")
		long size = (long) ia.getWidth() * (long) ia.getHeight() * (long) ia.getNSlices()
		if (size >= 2147483648L) return "ERROR|" + ia.getTitle() + " has " + size + " pixels, too many for Costes' threshold's exact sums"
		Sums s = costesSums(ia, chanA, ib, chanB, im)
		if (s.n == 0L) return costesNone(0L, "empty")

		// 1. The line, from the exact sums
		double vAA = detValue(s.n, s.saa, s.sa, s.sa)
		double vBB = detValue(s.n, s.sbb, s.sb, s.sb)
		double vAB = detValue(s.n, s.sab, s.sa, s.sb)
		if (vAA <= 0.0d || vBB <= 0.0d) return costesNone(s.n, "flat")
		if (vAB <= 0.0d) return costesNone(s.n, "negative")
		double d = vBB - vAA
		double root = Math.sqrt(d * d + 4.0d * vAB * vAB)
		double m = (d >= 0.0d) ? (d + root) / (2.0d * vAB) : (2.0d * vAB) / (root - d)
		double meanA = (double) s.sa / (double) s.n
		double meanB = (double) s.sb / (double) s.n
		double c = meanB - m * meanA

		// 2. Which channel walks, and the other's line in its terms: o = k w + q
		boolean walkA = m <= 1.0d
		double k = walkA ? m : 1.0d / m
		double q = walkA ? c : -c / m
		int wmax = walkA ? s.amax : s.bmax
		int omin = walkA ? s.bmin : s.amin
		int omax = walkA ? s.bmax : s.amax
		IntBuffer entry = costesEntries(k, q, omin, omax, wmax)
		LongBuffer bins = costesBins(ia, chanA, ib, chanB, im, walkA, wmax, entry, omin)
		return costesWalk(s, bins, wmax, walkA, k, q, m, c)
	}

	static String costesNone(long n, String status) {
		String nan = Double.toString(Double.NaN)
		return "OK|" + n + "|" + nan + "|" + nan + "|-|" + nan + "|" + nan + "|" + nan + "|0|" + status
	}

	// Pass 1: the count, the sums of A, B, A^2, B^2 and AB, and both channels' ranges
	static Sums costesSums(ImagePlus ia, int chanA, ImagePlus ib, int chanB, ImagePlus im) {
		int nz = ia.getNSlices()
		int npx = ia.getWidth() * ia.getHeight()
		ImageStack ms = im.getStack()
		long n = 0, sa = 0, sb = 0, saa = 0, sbb = 0, sab = 0
		int amin = Integer.MAX_VALUE, amax = -1, bmin = Integer.MAX_VALUE, bmax = -1
		for (int z = 1; z <= nz; z++) {
			ImageProcessor pa = plane(ia, chanA, z)
			ImageProcessor pb = plane(ib, chanB, z)
			ImageProcessor pm = ms.getProcessor(z)
			for (int i = 0; i < npx; i++) {
				if (pm.get(i) == 0) continue
				int a = pa.get(i)
				int b = pb.get(i)
				n++
				sa += a
				sb += b
				saa += (long) a * (long) a
				sbb += (long) b * (long) b
				sab += (long) a * (long) b
				if (a < amin) amin = a
				if (a > amax) amax = a
				if (b < bmin) bmin = b
				if (b > bmax) bmax = b
			}
		}
		Sums s = new Sums()
		s.n = n
		s.sa = sa
		s.sb = sb
		s.saa = saa
		s.sbb = sbb
		s.sab = sab
		s.amin = amin
		s.amax = amax
		s.bmin = bmin
		s.bmax = bmax
		return s
	}

	/* For each value o of the other channel, omin to omax: the largest whole t
	 * at which o > k t + q, the test of step 3. From floor((o - q) / k), then
	 * moved until that test itself agrees, so a pixel's entry and the reported
	 * threshold are the same double. k > 0, so the test holds for every t below
	 * that. Held to -1 (above at no t of the walk) and wmax.
	 */
	static IntBuffer costesEntries(double k, double q, int omin, int omax, int wmax) {
		IntBuffer e = IntBuffer.allocate(omax - omin + 1)
		for (int o = omin; o <= omax; o++) {
			double f = Math.floor(((double) o - q) / k)
			long t
			if (f > (double) wmax) t = (long) wmax
			else if (f < -2.0d) t = -2L
			else t = (long) f
			while (t >= -1L && !((double) o > k * (double) t + q)) t--
			while (t < (long) wmax && (double) o > k * (double) (t + 1L) + q) t++
			if (t < -1L) t = -1L
			e.put(o - omin, (int) t)
		}
		return e
	}

	/* Pass 2: every inside pixel binned by its entry e = min(w - 1, the other
	 * channel's entry), the largest t at which it is above in both. Six longs a
	 * bin: count, sum A, sum B, sum A^2, sum B^2, sum AB. A pixel above at no t
	 * of the walk (e < 0) is in no bin: it is below throughout.
	 */
	static LongBuffer costesBins(ImagePlus ia, int chanA, ImagePlus ib, int chanB, ImagePlus im,
			boolean walkA, int wmax, IntBuffer entry, int omin) {
		LongBuffer bins = LongBuffer.allocate(6 * (wmax + 1))
		int nz = ia.getNSlices()
		int npx = ia.getWidth() * ia.getHeight()
		ImageStack ms = im.getStack()
		for (int z = 1; z <= nz; z++) {
			ImageProcessor pa = plane(ia, chanA, z)
			ImageProcessor pb = plane(ib, chanB, z)
			ImageProcessor pm = ms.getProcessor(z)
			for (int i = 0; i < npx; i++) {
				if (pm.get(i) == 0) continue
				int a = pa.get(i)
				int b = pb.get(i)
				int w = walkA ? a : b
				int o = walkA ? b : a
				int e = entry.get(o - omin)
				if (w - 1 < e) e = w - 1
				if (e < 0) continue
				int j = 6 * e
				bins.put(j, bins.get(j) + 1L)
				bins.put(j + 1, bins.get(j + 1) + (long) a)
				bins.put(j + 2, bins.get(j + 2) + (long) b)
				bins.put(j + 3, bins.get(j + 3) + (long) a * (long) a)
				bins.put(j + 4, bins.get(j + 4) + (long) b * (long) b)
				bins.put(j + 5, bins.get(j + 5) + (long) a * (long) b)
			}
		}
		return bins
	}

	/* The walk, t from wmax down to 0. The above set at t is every bin from
	 * the top to t, gathered as t falls; the pixels below are the whole mask's
	 * sums less those. Only a t that a bin enters at changes the pixels below,
	 * so only those are evaluated. A below set of fewer than 2 pixels, or flat
	 * in a channel, only shrinks from there and never has a Pearson again, so
	 * the walk ends.
	 */
	static String costesWalk(Sums s, LongBuffer bins, int wmax, boolean walkA, double k, double q, double m, double c) {
		long un = 0, ua = 0, ub = 0, uaa = 0, ubb = 0, uab = 0
		for (int t = wmax; t >= 0; t--) {
			int j = 6 * t
			long cn = bins.get(j)
			if (cn == 0L) continue
			un += cn
			ua += bins.get(j + 1)
			ub += bins.get(j + 2)
			uaa += bins.get(j + 3)
			ubb += bins.get(j + 4)
			uab += bins.get(j + 5)
			long nb = s.n - un
			if (nb < 2L) break
			long xa = s.sa - ua
			long xb = s.sb - ub
			long xaa = s.saa - uaa
			long xbb = s.sbb - ubb
			long xab = s.sab - uab
			if (detSign(nb, xaa, xa, xa) <= 0) break
			if (detSign(nb, xbb, xb, xb) <= 0) break
			if (detSign(nb, xab, xa, xb) <= 0) return costesFound(s.n, m, c, walkA, k, q, t, nb, xa, xb, xaa, xbb, xab)
		}
		String nan = Double.toString(Double.NaN)
		return "OK|" + s.n + "|" + Double.toString(m) + "|" + Double.toString(c) + "|" + (walkA ? "A" : "B") +
			"|" + nan + "|" + nan + "|" + nan + "|0|never"
	}

	static String costesFound(long n, double m, double c, boolean walkA, double k, double q, int t,
			long nb, long xa, long xb, long xaa, long xbb, long xab) {
		double r = detValue(nb, xab, xa, xb) / Math.sqrt(detValue(nb, xaa, xa, xa) * detValue(nb, xbb, xb, xb))
		double tw = (double) t
		double to = k * tw + q
		double tA = walkA ? tw : to
		double tB = walkA ? to : tw
		return "OK|" + n + "|" + Double.toString(m) + "|" + Double.toString(c) + "|" + (walkA ? "A" : "B") +
			"|" + Double.toString(tA) + "|" + Double.toString(tB) + "|" + Double.toString(r) + "|" + nb + "|found"
	}

	// x y - u v exactly, rounded once to a double (BigInteger.doubleValue rounds to nearest)
	static double detValue(long x, long y, long u, long v) {
		BigInteger p = BigInteger.valueOf(x).multiply(BigInteger.valueOf(y))
		return p.subtract(BigInteger.valueOf(u).multiply(BigInteger.valueOf(v))).doubleValue()
	}

	/* The sign of x y - u v, all four whole numbers at least 0, from the 128-bit
	 * products: -1, 0 or 1, with no rounding. The low 64 bits wrap, the high
	 * come from mulHigh, less a borrow when the low words subtract past 0.
	 */
	static int detSign(long x, long y, long u, long v) {
		long p = x * y
		long r = u * v
		long borrow = (Long.compareUnsigned(p, r) < 0) ? 1L : 0L
		long hi = mulHigh(x, y) - mulHigh(u, v) - borrow
		if (hi < 0L) return -1
		if (hi > 0L) return 1
		if (p == r) return 0
		return 1
	}

	// The high 64 bits of the signed 128-bit product x y: Hacker's Delight 8-2, as Java 9's Math.multiplyHigh
	static long mulHigh(long x, long y) {
		long x1 = x >> 32
		long x2 = x & 0xFFFFFFFFL
		long y1 = y >> 32
		long y2 = y & 0xFFFFFFFFL
		long z2 = x2 * y2
		long t = x1 * y2 + (z2 >>> 32)
		long z1 = t & 0xFFFFFFFFL
		long z0 = t >> 32
		z1 += x2 * y1
		return x1 * y1 + z0 + (z1 >> 32)
	}
}
