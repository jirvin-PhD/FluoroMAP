// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Dice store - the Smart settings block's duplicate test (GdKeepIfNew) from
 * packed masks, in place of one imageCalculator AND per comparison.
 *
 * Every survivor is
 * kept as a bit set, the candidate is packed once per GdKeepIfNew, and each
 * comparison is a popcount of an AND. The value is GdDice's own double: the
 * AND image's 8-bit mean is (255 x common) / n, exact, and the macro evaluates
 * 2 x (n x mean / 255) / (|A| + |B|) left to right; this does the same
 * operations in the same order. Tested on 3,924 comparisons on 8 Puncta images,
 * every one equal to GdDice as a double.
 *
 * Anything it cannot answer exactly it answers MISS, and the block runs GdDice:
 * a survivor it does not hold, one whose pixel count is not the count the block
 * gives, or a mask that is not strictly 0/255 (where a bitwise AND and "both
 * set" differ).
 *
 * Packing is lazy: a mask is packed the first time a comparison needs it, so a
 * candidate no survivor comes close to in pixel count costs two calls and no
 * pass over its pixels (Mito's round compares few).
 *
 * Commands (arguments in fluoromap.dicestore.args, read and cleared; answers
 * through toString()):
 *   clear                      forget every survivor               OK|
 *   cur|<image id>             the candidate (8-bit), packed later  OK|
 *   keep|<name>                keep the candidate as name           OK|
 *   dice|<name>|<ca>|<cb>      OK|<dice, hex>|common px, or MISS|why
 *
 * Reached as the size gate and the seeded table are: compiled once per ImageJ
 * session by the block's GdDiceStoreLoad, kept in ImageJ's property store,
 * called through GdDiceStoreCall's call().
 *
 * @CompileStatic; no array subscripts in the per-pixel or per-word loops:
 * Groovy 4 compiles a[i] to INVOKEDYNAMIC even when static (IJM Book of Laws,
 * Performance). After any edit, compile it and check with ASM's Textifier
 * that packBits and andCount hold no INVOKEDYNAMIC, then re-run the checks.
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.WindowManager
import ij.process.ByteProcessor
import ij.process.ImageProcessor
import java.nio.ByteBuffer
import java.nio.LongBuffer

@CompileStatic
class FluoroMapDiceStore {

	static final String ARGS = "fluoromap.dicestore.args"

	// a mask: its image, and its bits once packed
	static class Mask {
		int id
		long[] bits = null
		long px = 0
		int n = 0
		boolean binary = false
	}

	HashMap<String, Mask> kept = new HashMap<String, Mask>()
	Mask cur = null

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP Dice store (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.split("\\|", -1)
			if (t[0] == "clear") { kept.clear(); cur = null; return "OK|" }
			if (t[0] == "cur" && t.length == 2) {
				cur = new Mask()
				cur.id = (int) Double.parseDouble(t[1].trim())
				return "OK|"
			}
			if (t[0] == "keep" && t.length == 2) {
				if (cur == null) kept.remove(t[1])
				else kept.put(t[1], cur)
				return "OK|"
			}
			if (t[0] == "dice" && t.length == 4) {
				Mask other = kept.get(t[1])
				if (other == null) return "MISS|no survivor " + t[1]
				if (cur == null) return "MISS|no candidate"
				String why = pack(cur)
				if (why != null) return "MISS|" + why
				why = pack(other)
				if (why != null) return "MISS|" + why
				if (other.n != cur.n) return "MISS|sizes differ"
				double ca = Double.parseDouble(t[2].trim()), cb = Double.parseDouble(t[3].trim())
				if ((double) cur.px != ca || (double) other.px != cb) return "MISS|counts differ"
				long common = andCount(LongBuffer.wrap(cur.bits), LongBuffer.wrap(other.bits), cur.bits.length)
				double n = (double) cur.n
				double mean = (255.0d * common) / n
				double inter = (n * mean) / 255.0d
				double d = 2.0d * inter / (ca + cb)
				return "OK|" + String.format("%a", d) + "|" + common
			}
			return "ERROR|unknown command [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	// packs m once; null when it is a usable 0/255 mask, else why not
	static String pack(Mask m) {
		if (m.bits == null) {
			ImagePlus imp = WindowManager.getImage(m.id)
			if (imp == null) return "no image " + m.id
			ImageProcessor ip = imp.getProcessor()
			if (!(ip instanceof ByteProcessor)) return "not 8-bit"
			int n = ip.getWidth() * ip.getHeight()
			ByteBuffer p = ByteBuffer.wrap((byte[]) ip.getPixels())
			long[] bits = new long[(n + 63).intdiv(64)]
			m.binary = binary(p, n)
			m.px = packBits(p, LongBuffer.wrap(bits), n)
			m.n = n
			m.bits = bits
		}
		return m.binary ? null : "not strictly 0/255"
	}

	static boolean binary(ByteBuffer p, int n) {
		for (int i = 0; i < n; i++) {
			byte v = p.get(i)
			if (v != (byte) 0 && v != (byte) 255) return false
		}
		return true
	}

	static long packBits(ByteBuffer p, LongBuffer b, int n) {
		long px = 0
		int words = (n + 63).intdiv(64)
		for (int w = 0; w < words; w++) {
			long v = 0L
			int i0 = w * 64
			int i1 = Math.min(n, i0 + 64)
			for (int i = i0; i < i1; i++) {
				if (p.get(i) != (byte) 0) v |= (1L << (i - i0))
			}
			b.put(w, v)
			px += Long.bitCount(v)
		}
		return px
	}

	static long andCount(LongBuffer a, LongBuffer b, int words) {
		long c = 0
		for (int w = 0; w < words; w++) c += Long.bitCount(a.get(w) & b.get(w))
		return c
	}
}
