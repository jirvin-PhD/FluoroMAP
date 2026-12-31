// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Label colours - every object of a 0/255 mask in a colour of its own.
 *
 * The splitting search's painted windows (Image processing's algorithmic
 * segmentation) and Cell separation's paint screen outline each object in a
 * colour of its own, so the cells a split parted, and what the operator is
 * about to save as separate cells, can be told apart at a glance. An object is the
 * 8-connected component of the mask's 255 pixels, the particle Analyze
 * Particles and Cell separation's ROIs take, so a colour is a cell as it will
 * be saved. Two objects are NEIGHBOURS when any of their pixels lie within 2 px
 * of each other (Chebyshev), so the pieces either side of a one-pixel split
 * line (Seeded split.groovy) count as touching; neighbours never share a
 * colour. Each object takes the first palette colour, from a start that steps
 * with its number, that no neighbour already numbered took, so the colours
 * vary across a field and stay distinct where it matters. Objects are
 * numbered in raster order, so colours(ip) and outlines(ip) give a mask the
 * same colours every time.
 *
 * A FIELD'S LATER RENDERS KEEP ITS OBJECTS' COLOURS (colours swapping
 * after a render made the changes hard to follow).
 * outlinesAfter(ip, field) colours a mask from the last mask drawn on the
 * same field, then keeps it in its place; outlinesFrom(ip, field) colours
 * from it and keeps nothing. The field is the caller's key for it (the
 * windows pass the ID of the picture the panels are painted on). An object
 * takes the colour of the kept object it overlaps most, when that kept object
 * overlaps it more than any other object does (the mutual best, ties to the
 * lower number), so a merge keeps the larger part's colour and a split gives
 * it to the larger piece. Those colours are given largest overlap first, and
 * one a neighbour already holds is not given, so neighbours still never share
 * a colour. Every object left takes the first-render rule above. With nothing
 * kept for the field (its first render, another field, another size), that
 * rule is the whole of it: colours(ip)'s colours exactly. That rule alone
 * would recolour nearly every object after any change: an object's number
 * moves whenever one before it in raster order appears, goes or moves, and
 * its start moves with it. One field is kept at a time: an int per pixel and
 * a palette place per object, until the next outlinesAfter or forget().
 *
 * The palette holds no black (the background, left clear) and no white (the
 * size disc).
 *
 * HOW IT IS REACHED: the macro's LabelColoursLoad compiles this file once per
 * ImageJ session with a GroovyClassLoader and keeps one instance in ImageJ's
 * property store (fluoromap.labelcolours.obj), as every compiled helper is kept
 * (IJM Book of Laws, "Compiled speed from a macro, with nothing to install"). The
 * kept mask lives on that instance, so it outlives every script eval. A
 * window script (Thresholding windows.js, FieldView.colours) takes the
 * instance from the store and calls outlinesAfter or outlinesFrom (outlines
 * where it gives no field) for one outline shape per colour, the one its
 * windows draw; colours(ip) gives the int[] of RGB colours, one per pixel, 0
 * where there is no object, coloursAfter and coloursFrom the same for a
 * field, and objects(ip) the count. Instance methods: Nashorn does not reach a
 * static method through an instance. A macro (Cell separation's
 * LabelColoursCall) puts "overlay <maskID> <targetID>" in
 * fluoromap.labelcolours.args, and toString() strokes colours(ip)'s outlines
 * onto the target's overlay, which the paint screen then burns in with
 * Flatten.
 *
 * @CompileStatic and no array subscripts in the per-pixel or per-object loops:
 * Groovy 4 compiles a[i] to an INVOKEDYNAMIC even when static (Size
 * gate.groovy's header). Buffers' get and put are plain virtual calls, and the
 * neighbours and overlaps are sorted longs, not boxed collections.
 *
 * No underscore in this file's name: under plugins/ Fiji would make it a menu
 * command.
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.WindowManager
import ij.gui.Overlay
import ij.gui.Roi
import ij.gui.ShapeRoi
import ij.plugin.filter.ThresholdToSelection
import ij.process.ByteProcessor
import ij.process.ImageProcessor
import java.awt.Color
import java.awt.Shape
import java.awt.geom.AffineTransform
import java.awt.geom.Path2D
import java.nio.ByteBuffer
import java.nio.IntBuffer
import java.nio.LongBuffer

@CompileStatic
class FluoroMapLabelColours {

	// How far apart two objects may be and still be neighbours, in pixels
	static final int REACH = 2
	// Steps the first colour tried from one object to the next; coprime with
	// the palette's length, so every colour is a start
	static final int STRIDE = 5

	/* Distinct, bright enough on a dark field, none black or white: red,
	 * green, yellow, blue, orange, purple, cyan, lime, pink, teal, lavender,
	 * brown, mint, apricot. Fourteen, which STRIDE must not divide. */
	static final int[] PALETTE = [0xE6194B, 0x3CB44B, 0xFFE119, 0x4363D8, 0xF58231,
		0x911EB4, 0x42D4F4, 0xBFEF45, 0xFABED4, 0x469990, 0xDCBEFF, 0x9A6324,
		0xAAFFC3, 0xFFD8B1] as int[]

	static final String ARGS = "fluoromap.labelcolours.args"
	// The outline's width, as the yellow outline Cell separation drew before
	static final float STROKE = 2.0f
	/* An overlap run packs an object's number, a kept object's and the run's
	 * length into one long, 21 bits each: a mask with this many objects or
	 * more, or a kept one, is coloured as a first render */
	static final int CARRY_MAX = 1 << 21
	static final int RUN_MAX = (1 << 21) - 1

	// The last mask drawn on a field (outlinesAfter): its key, each pixel's
	// object, each object's palette place, its size and its object count
	private String keptField = ""
	private IntBuffer keptLab = IntBuffer.allocate(0)
	private IntBuffer keptPick = IntBuffer.allocate(1)
	private int keptW = 0
	private int keptH = 0
	private int keptN = 0

	/* The macro's way in, as every compiled helper's (Size gate.groovy):
	 *     call("java.lang.System.setProperty", ARGS, "overlay <maskID> <targetID>");
	 *     r = call("ij.IJ.getProperty", "fluoromap.labelcolours.obj");
	 * puts every object's outline on the target's overlay in its own colour,
	 * one ShapeRoi per colour, STROKE wide, and answers "OK|<objects>" or
	 * "ERROR|why". Both images found by ID, batch-mode ones too. The arguments
	 * are cleared as they are read, so printing this object does nothing. */
	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP label colours (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.trim().split(" +")
			if (t.length != 3 || t[0] != "overlay") return "ERROR|expected overlay maskID targetID, got [" + a + "]"
			return overlay((int) Double.parseDouble(t[1]), (int) Double.parseDouble(t[2]))
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	static String overlay(int maskId, int targetId) {
		ImagePlus mask = WindowManager.getImage(maskId)
		ImagePlus target = WindowManager.getImage(targetId)
		if (mask == null) return "ERROR|no mask with ID " + maskId
		if (target == null) return "ERROR|no image with ID " + targetId
		if (mask.getBitDepth() != 8) return "ERROR|" + mask.getTitle() + " is not 8-bit"
		if (mask.getWidth() != target.getWidth() || mask.getHeight() != target.getHeight())
			return "ERROR|the mask is not the size of the image its outlines are drawn on"
		ImageProcessor ip = mask.getProcessor()
		int w = ip.getWidth(), h = ip.getHeight()
		IntBuffer lab = IntBuffer.allocate(w * h)
		int n = label(ip, lab)
		int[] rgb = colour(lab, w, h, n)
		Map<Integer, Shape> shapes = trace(lab, rgb, w, h, n)
		Overlay ov = target.getOverlay()
		if (ov == null) {
			ov = new Overlay()
			target.setOverlay(ov)
		}
		for (Map.Entry<Integer, Shape> e : shapes.entrySet()) {
			ShapeRoi r = new ShapeRoi(e.getValue())
			r.setStrokeColor(new Color(e.getKey().intValue()))
			r.setStrokeWidth(STROKE)
			ov.add(r)
		}
		return "OK|" + n
	}

	// For a window script: the colours, one per pixel, 0 off every object
	int[] colours(ImageProcessor ip) {
		return paint(ip)
	}

	/* For a window script: the objects' outlines, one java.awt.Shape per colour
	 * in use, in the mask's pixel coordinates, keyed by the colour as RGB, in
	 * the order the colours first appear in raster order. Every object of one
	 * colour is in that colour's shape; objects that share a colour are never
	 * neighbours, so no two outlines of one colour run together. Traced as
	 * Create Selection traces (ThresholdToSelection), holes included, so an
	 * outline is the cell mask chain's outline drawn per colour. */
	Map<Integer, Shape> outlines(ImageProcessor ip) {
		int w = ip.getWidth(), h = ip.getHeight()
		IntBuffer lab = IntBuffer.allocate(w * h)
		int n = label(ip, lab)
		int[] rgb = colour(lab, w, h, n)
		return trace(lab, rgb, w, h, n)
	}

	// For a window script: how many objects the mask holds
	int objects(ImageProcessor ip) {
		IntBuffer lab = IntBuffer.allocate(ip.getWidth() * ip.getHeight())
		return label(ip, lab)
	}

	/* For a window script: outlines(ip)'s shapes, the colours carried from the
	 * last mask kept for field, and this mask kept in its place: a render the
	 * next one carries from (the segmentation preview's panel, a round's
	 * current panel) */
	Map<Integer, Shape> outlinesAfter(ImageProcessor ip, String field) {
		int w = ip.getWidth(), h = ip.getHeight()
		IntBuffer lab = IntBuffer.allocate(w * h)
		int n = label(ip, lab)
		IntBuffer pick = carried(lab, w, h, n, field)
		keep(field, lab, pick, w, h, n)
		return trace(lab, painted(lab, pick), w, h, n)
	}

	// The same, keeping nothing: a round's other panels, coloured from its current one
	Map<Integer, Shape> outlinesFrom(ImageProcessor ip, String field) {
		int w = ip.getWidth(), h = ip.getHeight()
		IntBuffer lab = IntBuffer.allocate(w * h)
		int n = label(ip, lab)
		return trace(lab, painted(lab, carried(lab, w, h, n, field)), w, h, n)
	}

	// outlinesAfter's colours, one per pixel, 0 off every object
	int[] coloursAfter(ImageProcessor ip, String field) {
		int w = ip.getWidth(), h = ip.getHeight()
		IntBuffer lab = IntBuffer.allocate(w * h)
		int n = label(ip, lab)
		IntBuffer pick = carried(lab, w, h, n, field)
		keep(field, lab, pick, w, h, n)
		return painted(lab, pick)
	}

	// outlinesFrom's colours, one per pixel, 0 off every object
	int[] coloursFrom(ImageProcessor ip, String field) {
		int w = ip.getWidth(), h = ip.getHeight()
		IntBuffer lab = IntBuffer.allocate(w * h)
		int n = label(ip, lab)
		return painted(lab, carried(lab, w, h, n, field))
	}

	// Nothing kept: the next render of any field is a first render
	void forget() {
		keptField = ""
		keptLab = IntBuffer.allocate(0)
		keptPick = IntBuffer.allocate(1)
		keptW = 0
		keptH = 0
		keptN = 0
	}

	void keep(String field, IntBuffer lab, IntBuffer pick, int w, int h, int n) {
		keptField = field
		keptLab = lab
		keptPick = pick
		keptW = w
		keptH = h
		keptN = n
	}

	/* Each object's palette place: carried from the mask kept for field when
	 * it is that field's and this size, then the first-render rule for the
	 * rest */
	IntBuffer carried(IntBuffer lab, int w, int h, int count, String field) {
		IntBuffer near = neighbours(lab, w, h, count)
		IntBuffer pick = unpicked(count)
		boolean same = field != null && field.equals(keptField) && w == keptW && h == keptH
		if (same && count > 0 && keptN > 0 && count < CARRY_MAX && keptN < CARRY_MAX)
			carry(lab, keptLab, keptPick, keptN, count, near, pick)
		choose(near, pick, count)
		return pick
	}

	/* Each object traced inside its own bounding box, so the field is walked
	 * about once however many colours there are (one layer per colour over
	 * the whole field cost 14 passes, 300 ms on 2048 x 2048), and appended to
	 * its colour's path. */
	static Map<Integer, Shape> trace(IntBuffer lab, int[] rgb, int w, int h, int count) {
		Map<Integer, Shape> out = new LinkedHashMap<Integer, Shape>()
		if (count == 0) return out
		int n = w * h
		IntBuffer px = IntBuffer.wrap(rgb)
		IntBuffer x0 = IntBuffer.allocate(count + 1), y0 = IntBuffer.allocate(count + 1)
		IntBuffer x1 = IntBuffer.allocate(count + 1), y1 = IntBuffer.allocate(count + 1)
		IntBuffer col = IntBuffer.allocate(count + 1)
		for (int o = 1; o <= count; o++) { x0.put(o, w); y0.put(o, h); x1.put(o, -1); y1.put(o, -1) }
		for (int i = 0; i < n; i++) {
			int a = lab.get(i)
			if (a == 0) continue
			int y = Math.floorDiv(i, w)
			int x = i - y * w
			if (x < x0.get(a)) x0.put(a, x)
			if (x > x1.get(a)) x1.put(a, x)
			if (y < y0.get(a)) y0.put(a, y)
			if (y > y1.get(a)) y1.put(a, y)
			col.put(a, px.get(i))
		}
		Map<Integer, Path2D.Double> paths = new LinkedHashMap<Integer, Path2D.Double>()
		ThresholdToSelection tts = new ThresholdToSelection()
		for (int o = 1; o <= count; o++) {
			int bx = x0.get(o), by = y0.get(o)
			int bw = x1.get(o) - bx + 1, bh = y1.get(o) - by + 1
			if (bw <= 0 || bh <= 0) continue
			ByteProcessor bp = new ByteProcessor(bw, bh)
			ByteBuffer bb = ByteBuffer.wrap((byte[]) bp.getPixels())
			for (int yy = 0; yy < bh; yy++) {
				int row = (by + yy) * w + bx
				for (int xx = 0; xx < bw; xx++) {
					if (lab.get(row + xx) == o) bb.put(yy * bw + xx, (byte) 255)
				}
			}
			bp.setThreshold(255, 255, ImageProcessor.NO_LUT_UPDATE)
			Roi r = tts.convert(bp)
			if (r == null) continue
			ShapeRoi s = new ShapeRoi(r)
			AffineTransform at = AffineTransform.getTranslateInstance(bx + s.getXBase(), by + s.getYBase())
			int c = col.get(o)
			Path2D.Double p = paths.get(c)
			if (p == null) {
				p = new Path2D.Double()
				paths.put(c, p)
			}
			p.append(at.createTransformedShape(s.getShape()), false)
		}
		for (Map.Entry<Integer, Path2D.Double> e : paths.entrySet()) out.put(e.getKey(), (Shape) e.getValue())
		return out
	}

	static int[] paint(ImageProcessor ip) {
		int w = ip.getWidth(), h = ip.getHeight()
		IntBuffer lab = IntBuffer.allocate(w * h)
		int n = label(ip, lab)
		return colour(lab, w, h, n)
	}

	/* Numbers every 8-connected component of the 255 pixels 1, 2, ... in
	 * raster order of its first pixel, into lab (0 elsewhere). Returns the
	 * count. An 8-bit mask only; anything else numbers nothing. */
	static int label(ImageProcessor ip, IntBuffer lab) {
		if (!(ip.getPixels() instanceof byte[])) return 0
		int w = ip.getWidth(), h = ip.getHeight(), n = w * h
		ByteBuffer p = ByteBuffer.wrap((byte[]) ip.getPixels())
		byte fg = (byte) 255
		IntBuffer q = IntBuffer.allocate(Math.max(n, 1))
		int count = 0
		for (int i = 0; i < n; i++) {
			if (p.get(i) != fg) continue
			if (lab.get(i) != 0) continue
			count++
			int head = 0, tail = 0
			lab.put(i, count)
			q.put(tail++, i)
			while (head < tail) {
				int j = q.get(head++)
				int y = Math.floorDiv(j, w)
				int x = j - y * w
				for (int dy = -1; dy <= 1; dy++) {
					int yy = y + dy
					if (yy < 0 || yy >= h) continue
					for (int dx = -1; dx <= 1; dx++) {
						int xx = x + dx
						if (xx < 0 || xx >= w) continue
						int k = yy * w + xx
						if (p.get(k) != fg) continue
						if (lab.get(k) != 0) continue
						lab.put(k, count)
						q.put(tail++, k)
					}
				}
			}
		}
		return count
	}

	// The colour of every pixel, the first-render rule: its object's, 0 off every object
	static int[] colour(IntBuffer lab, int w, int h, int count) {
		IntBuffer pick = unpicked(count)
		choose(neighbours(lab, w, h, count), pick, count)
		return painted(lab, pick)
	}

	// Each pixel its object's palette colour, 0 off every object
	static int[] painted(IntBuffer lab, IntBuffer pick) {
		int n = lab.capacity()
		IntBuffer out = IntBuffer.allocate(Math.max(n, 1))
		IntBuffer pal = IntBuffer.wrap(PALETTE)
		for (int i = 0; i < n; i++) {
			int a = lab.get(i)
			if (a != 0) out.put(i, pal.get(pick.get(a)))
		}
		return out.array()
	}

	// Every object's palette place, -1 for none yet
	static IntBuffer unpicked(int count) {
		IntBuffer pick = IntBuffer.allocate(count + 1)
		for (int o = 0; o <= count; o++) pick.put(o, -1)
		return pick
	}

	/* Every object with no palette place yet, in object order, takes the first
	 * colour, from a start that steps with its number, that no neighbour
	 * holding one has. With none placed before, that is every neighbour
	 * numbered before it. */
	static void choose(IntBuffer near, IntBuffer pick, int count) {
		int np = PALETTE.length
		for (int o = 1; o <= count; o++) {
			if (pick.get(o) >= 0) continue
			long used = usedBy(near, pick, o)
			int start = Math.floorMod(o * STRIDE, np)
			int chosen = start
			for (int t = 0; t < np; t++) {
				int k = (start + t) % np
				if (((used >> k) & 1L) == 0L) { chosen = k; break }
			}
			pick.put(o, chosen)
		}
	}

	// The palette places object o's placed neighbours hold, a bit each
	static long usedBy(IntBuffer near, IntBuffer pick, int o) {
		long used = 0L
		int end = near.get(o + 1)
		for (int j = near.get(o); j < end; j++) {
			int k = pick.get(near.get(j))
			if (k >= 0) used = used | (1L << k)
		}
		return used
	}

	/* Every object's neighbours: object o's are entries near.get(o) to
	 * near.get(o + 1) - 1 of near itself (entries 0 to count + 1 are those
	 * starts). Found by looking REACH pixels forward of each object pixel, the
	 * half window, so each pair is met from one side. */
	static IntBuffer neighbours(IntBuffer lab, int w, int h, int count) {
		return adjacency(nearPairs(lab, w, h), count)
	}

	// Every pair of objects within REACH as lo << 32 | hi, a repeat of the one before left out
	static LongBuffer nearPairs(IntBuffer lab, int w, int h) {
		int n = w * h
		LongBuffer keys = LongBuffer.allocate(1024)
		int m = 0
		long last = -1L
		for (int i = 0; i < n; i++) {
			int a = lab.get(i)
			if (a == 0) continue
			int y = Math.floorDiv(i, w)
			int x = i - y * w
			for (int dy = 0; dy <= REACH; dy++) {
				int yy = y + dy
				if (yy >= h) continue
				for (int dx = -REACH; dx <= REACH; dx++) {
					if (dy == 0 && dx <= 0) continue
					int xx = x + dx
					if (xx < 0 || xx >= w) continue
					int b = lab.get(yy * w + xx)
					if (b == 0 || b == a) continue
					long key = (((long) Math.min(a, b)) << 32) | (long) Math.max(a, b)
					if (key == last) continue
					last = key
					if (m == keys.capacity()) keys = grown(keys)
					keys.put(m++, key)
				}
			}
		}
		keys.limit(m)
		return keys
	}

	// The pairs sorted and each kept once, then laid out per object
	static IntBuffer adjacency(LongBuffer keys, int count) {
		int m = keys.limit()
		Arrays.sort(keys.array(), 0, m)
		IntBuffer deg = IntBuffer.allocate(count + 1)
		int u = 0
		long prev = -1L
		for (int j = 0; j < m; j++) {
			long key = keys.get(j)
			if (key == prev) continue
			prev = key
			keys.put(u++, key)
			int lo = (int) (key >>> 32), hi = (int) (key & 0xFFFFFFFFL)
			deg.put(lo, deg.get(lo) + 1)
			deg.put(hi, deg.get(hi) + 1)
		}
		IntBuffer near = IntBuffer.allocate(count + 2 + 2 * u)
		IntBuffer next = IntBuffer.allocate(count + 1)
		int at = count + 2
		for (int o = 0; o <= count; o++) {
			near.put(o, at)
			next.put(o, at)
			at += deg.get(o)
		}
		near.put(count + 1, at)
		for (int j = 0; j < u; j++) {
			long key = keys.get(j)
			int lo = (int) (key >>> 32), hi = (int) (key & 0xFFFFFFFFL)
			near.put(next.get(lo), hi)
			next.put(lo, next.get(lo) + 1)
			near.put(next.get(hi), lo)
			next.put(hi, next.get(hi) + 1)
		}
		return near
	}

	static LongBuffer grown(LongBuffer b) {
		return LongBuffer.wrap(Arrays.copyOf(b.array(), b.capacity() * 2))
	}

	/* The kept colours given where they carry: to each object matched to a
	 * kept one (matches), largest overlap first, unless a neighbour already
	 * holds that colour */
	static void carry(IntBuffer lab, IntBuffer kept, IntBuffer keptPick, int keptN, int count, IntBuffer near, IntBuffer pick) {
		IntBuffer best = matches(overlaps(lab, kept), count, keptN)
		LongBuffer order = byOverlap(best, count)
		int m = order.limit()
		for (int t = 0; t < m; t++) {
			int a = (int) (order.get(t) & 0xFFFFFFFFL)
			int k = keptPick.get(best.get(a))
			if (((usedBy(near, pick, a) >> k) & 1L) == 0L) pick.put(a, k)
		}
	}

	/* The pixels each object shares with each kept object, a run at a time,
	 * as a << 42 | b << 21 | length, sorted; the buffer's limit their count */
	static LongBuffer overlaps(IntBuffer lab, IntBuffer kept) {
		int n = lab.capacity()
		LongBuffer runs = LongBuffer.allocate(1024)
		int m = 0, ra = 0, rb = 0, rc = 0
		for (int i = 0; i <= n; i++) {
			int a = 0, b = 0
			if (i < n) {
				a = lab.get(i)
				b = kept.get(i)
				if (a == 0 || b == 0) { a = 0; b = 0 }
			}
			if (a != ra || b != rb || rc == RUN_MAX) {
				if (rc > 0) {
					if (m == runs.capacity()) runs = grown(runs)
					runs.put(m++, (((long) ra) << 42) | (((long) rb) << 21) | (long) rc)
				}
				ra = a
				rb = b
				rc = 0
			}
			if (a != 0) rc++
		}
		runs.limit(m)
		Arrays.sort(runs.array(), 0, m)
		return runs
	}

	/* Entry a (1 to count): the kept object object a shares most pixels with,
	 * when no other object shares more with that kept one, else 0. Entry
	 * count + 1 + a: those pixels. Ties go to the lower number either way. */
	static IntBuffer matches(LongBuffer runs, int count, int keptN) {
		IntBuffer best = IntBuffer.allocate(2 * count + 2)
		IntBuffer back = IntBuffer.allocate(keptN + 1), backN = IntBuffer.allocate(keptN + 1)
		int m = runs.limit(), j = 0
		while (j < m) {
			long pair = runs.get(j) >>> 21
			int c = 0
			while (j < m && (runs.get(j) >>> 21) == pair) {
				c += (int) (runs.get(j) & RUN_MAX)
				j++
			}
			int a = (int) (pair >>> 21), b = (int) (pair & RUN_MAX)
			if (c > best.get(count + 1 + a)) {
				best.put(a, b)
				best.put(count + 1 + a, c)
			}
			if (c > backN.get(b)) {
				back.put(b, a)
				backN.put(b, c)
			}
		}
		for (int a = 1; a <= count; a++) {
			int b = best.get(a)
			if (b > 0 && back.get(b) != a) best.put(a, 0)
		}
		return best
	}

	// The matched objects, largest overlap first, then by number; the buffer's limit their count
	static LongBuffer byOverlap(IntBuffer best, int count) {
		LongBuffer order = LongBuffer.allocate(count + 1)
		int m = 0
		for (int a = 1; a <= count; a++) {
			if (best.get(a) > 0) order.put(m++, (((long) (Integer.MAX_VALUE - best.get(count + 1 + a))) << 32) | (long) a)
		}
		order.limit(m)
		Arrays.sort(order.array(), 0, m)
		return order
	}
}
