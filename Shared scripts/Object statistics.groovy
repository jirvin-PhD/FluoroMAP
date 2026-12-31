// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Object statistics - every labelled object's values in one pass, compiled:
 * what Intensity 3D's Per object measured an object at a time.
 *
 * WHY. Per object took each label of the flat label image in turn: setThreshold
 * on that one value, Create Selection over the whole image, then the selection
 * pasted on each channel's flat image and five getValue calls. Create Selection
 * traces the whole image for every object, so it cost 22-25 ms an object with
 * four channels, 93% of the routine's time, growing with the object count
 * (885 objects a cell made a cell
 * 20.7 s). One pass here groups every object's pixels at once.
 *
 * THE VALUES ARE IMAGEJ'S OWN. A selection's Area, Mean, Median, StdDev and
 * RawIntDen depend only on the values of the pixels inside it, so each object's
 * values are gathered, in the order ImageJ walks a selection (rows top to bottom,
 * left to right within a row), into an image one pixel high, and measured there
 * with ImageStatistics.getStatistics and the channel image's own calibration:
 * the class the selection's statistics come from. RawIntDen is pixelCount x
 * umean, as the Analyzer writes it. The answer carries each double as
 * Double.toString writes it, which parseFloat reads back exactly.
 *
 * Command (arguments in fluoromap.objectstats.args, read and cleared; the answer
 * through toString()):
 *   stats|<labels id>|<channel id>[,<channel id>...]
 *          <labels id> a 16-bit image of one plane, 0 the background and each
 *          object one value; each channel an image of one plane, its size,
 *          8-, 16- or 32-bit. A row for every label present, lowest first,
 *          and in it a row for every channel in the order given:
 *            OK|<objects>|<rows>
 *            <label>,<channel's place in the list, from 0>,<Area>,<Mean>,<Median>,<StdDev>,<RawIntDen>
 *          one line each after the first, joined by "\n"
 *   labels3d|<labels id>|<raw id>|<raw slot>
 *          <labels id> a 16-bit label stack, 0 the background; <raw id> a stack
 *          of its width, height and planes, one frame, read at channel slot
 *          <raw slot>. Puncta count 3D's P3Objects, plane by plane: each label
 *          present on a plane adds its pixels' count, their x and y summed (a
 *          pixel's column and row, Roi.getContainedPoints'), the plane number
 *          times the count, and the plane's RawIntDen of its raw values
 *          (pixelCount x umean, ImageStatistics on the values gathered in a
 *          selection's walking order, getValue's number), added plane after
 *          plane. A row for every label with a voxel, lowest first:
 *            OK|<labels>
 *            <label>,<voxels>,<sum of x>,<sum of y>,<sum of plane x count>,<summed raw>
 *   trim
 *          gives back the working space kept between calls, so a large
 *          stack's is not held after the program that measured it ends
 *          (the block's HelpersTrim, at the end of a run)   OK|
 *
 * Reached as the other helpers are: from FluoroMAP-helpers.jar by the block's
 * CompiledLoad (ObjectStatsCall in Intensity 3D and Puncta count 3D), kept in
 * ImageJ's property store, called through ObjectStatsCall's call().
 *
 * @CompileStatic; no array subscripts in the per-pixel and per-object loops
 * (stats, labels3d, tally, place, gather16, gather8, gather32, highest,
 * offsets, sumXY, addPlane): Groovy 4
 * compiles a[i] to INVOKEDYNAMIC even when static (IJM Book of Laws, Performance).
 * After any edit, check with ASM's Textifier that they hold none, and that the
 * statistics have not moved.
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.WindowManager
import ij.measure.Calibration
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
class FluoroMapObjectStats {

	static final String ARGS = "fluoromap.objectstats.args"
	static final int FLAGS = Measurements.AREA | Measurements.MEAN | Measurements.MEDIAN | Measurements.STD_DEV | Measurements.MIN_MAX

	// Working space, kept between calls and grown when an image holds more
	int[] count = new int[0]
	int[] first = new int[0]
	int[] cursor = new int[0]
	int[] at = new int[0]

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP object statistics (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.split("\\|", -1)
			if (t[0] == "nop") return "OK|"
			if (t[0] == "trim") {
				count = new int[0]; first = new int[0]; cursor = new int[0]; at = new int[0]
				return "OK|"
			}
			if (t[0] == "stats" && t.length == 3)
				return stats(num(t[1]), t[2])
			if (t[0] == "labels3d" && t.length == 4)
				return labels3d(num(t[1]), num(t[2]), num(t[3]))
			return "ERROR|unknown command [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	static int num(String s) {
		return (int) Double.parseDouble(s.trim())
	}

	String stats(int labId, String chanList) {
		ImagePlus limp = WindowManager.getImage(labId)
		if (limp == null) return "ERROR|no label image " + labId
		if (limp.getBitDepth() != 16 || limp.getStackSize() != 1) return "ERROR|the labels are not one 16-bit plane"
		int w = limp.getWidth(), h = limp.getHeight(), n = w * h
		/* The channels as a chain of typed links, so the per-object loop reads a
		 * channel with no subscript and no cast (a List's get() compiles to an
		 * INVOKEDYNAMIC cast)
		 */
		Chan head = null, tail = null
		int nc = 0
		for (String id : chanList.split(",")) {
			ImagePlus cimp = WindowManager.getImage(num(id))
			if (cimp == null) return "ERROR|no channel image " + id
			if (cimp.getStackSize() != 1 || cimp.getWidth() != w || cimp.getHeight() != h)
				return "ERROR|channel image " + id + " is not one plane of the labels' size"
			int b = cimp.getBitDepth()
			if (b != 8 && b != 16 && b != 32) return "ERROR|channel image " + id + " is " + b + "-bit"
			Chan ch = new Chan(cimp.getProcessor(), cimp.getCalibration(), nc)
			if (head == null) head = ch
			else tail.next = ch
			tail = ch
			nc++
		}
		ShortBuffer L = ShortBuffer.wrap((short[]) limp.getProcessor().getPixels())
		int top = highest(L, n)
		if (count.length < top + 1) {
			count = new int[top + 1]
			first = new int[top + 1]
			cursor = new int[top + 1]
		}
		if (at.length < n) at = new int[n]
		IntBuffer C = IntBuffer.wrap(count), F = IntBuffer.wrap(first), U = IntBuffer.wrap(cursor), A = IntBuffer.wrap(at)
		tally(L, n, C, top)
		offsets(C, F, U, top)
		place(L, n, U, A)

		StringBuilder sb = new StringBuilder(64 + 96 * nc * Math.max(top, 1))
		int objects = 0, rows = 0
		for (int v = 1; v <= top; v++) {
			int c = C.get(v)
			if (c == 0) continue
			objects++
			int off = F.get(v)
			for (Chan ch = head; ch != null; ch = ch.next) {
				ImageProcessor vp = gather(ch, A, off, c)
				ImageStatistics s = ImageStatistics.getStatistics(vp, FLAGS, ch.cal)
				double raw = ((double) s.pixelCount) * s.umean
				sb.append('\n').append(v).append(',').append(ch.place).append(',')
				sb.append(String.valueOf(s.area)).append(',').append(String.valueOf(s.mean)).append(',')
				sb.append(String.valueOf(s.median)).append(',').append(String.valueOf(s.stdDev)).append(',')
				sb.append(String.valueOf(raw))
				rows++
			}
		}
		return "OK|" + objects + "|" + rows + sb.toString()
	}

	String labels3d(int labId, int rawId, int slot) {
		ImagePlus limp = WindowManager.getImage(labId)
		if (limp == null) return "ERROR|no label image " + labId
		if (limp.getBitDepth() != 16) return "ERROR|the labels are not 16-bit"
		ImagePlus rimp = WindowManager.getImage(rawId)
		if (rimp == null) return "ERROR|no raw image " + rawId
		int w = limp.getWidth(), h = limp.getHeight(), n = w * h, nz = limp.getStackSize()
		if (rimp.getWidth() != w || rimp.getHeight() != h || rimp.getNSlices() != nz || rimp.getNFrames() != 1)
			return "ERROR|the raw image is not the labels' size and planes"
		if (slot < 1 || slot > rimp.getNChannels()) return "ERROR|no channel slot " + slot
		int rd = rimp.getBitDepth()
		if (rd != 8 && rd != 16 && rd != 32) return "ERROR|a " + rd + "-bit raw image"
		ij.ImageStack ls = limp.getStack(), rs = rimp.getStack()
		int top = 0
		for (int z = 1; z <= nz; z++) top = Math.max(top, highest(ShortBuffer.wrap((short[]) ls.getPixels(z)), n))
		if (count.length < top + 1) {
			count = new int[top + 1]
			first = new int[top + 1]
			cursor = new int[top + 1]
		}
		if (at.length < n) at = new int[n]
		// Each label's sums through the planes: voxels, x, y, plane x count, raw
		double[] vox = new double[top + 1], sx = new double[top + 1], sy = new double[top + 1]
		double[] sz = new double[top + 1], sum = new double[top + 1]
		java.nio.DoubleBuffer V = java.nio.DoubleBuffer.wrap(vox), X = java.nio.DoubleBuffer.wrap(sx), Y = java.nio.DoubleBuffer.wrap(sy)
		java.nio.DoubleBuffer Z = java.nio.DoubleBuffer.wrap(sz), S = java.nio.DoubleBuffer.wrap(sum)
		IntBuffer C = IntBuffer.wrap(count), F = IntBuffer.wrap(first), U = IntBuffer.wrap(cursor), A = IntBuffer.wrap(at)
		XY xy = new XY()
		for (int z = 1; z <= nz; z++) {
			ShortBuffer L = ShortBuffer.wrap((short[]) ls.getPixels(z))
			tally(L, n, C, top)
			offsets(C, F, U, top)
			place(L, n, U, A)
			Chan ch = new Chan(rs.getProcessor(rimp.getStackIndex(slot, z, 1)), null, 0)
			for (int v = 1; v <= top; v++) {
				int c = C.get(v)
				if (c == 0) continue
				int off = F.get(v)
				sumXY(A, off, c, w, xy)
				ImageStatistics s = ImageStatistics.getStatistics(gather(ch, A, off, c), Measurements.AREA | Measurements.MEAN, null)
				addPlane(V, X, Y, Z, S, v, c, xy, z, ((double) s.pixelCount) * s.umean)
			}
		}
		StringBuilder sb = new StringBuilder(64 + 80 * Math.max(top, 1))
		int labels = 0
		for (int v = 1; v <= top; v++) {
			if (V.get(v) == 0d) continue
			labels++
			sb.append('\n').append(v).append(',').append(String.valueOf(V.get(v))).append(',').append(String.valueOf(X.get(v)))
			sb.append(',').append(String.valueOf(Y.get(v))).append(',').append(String.valueOf(Z.get(v))).append(',').append(String.valueOf(S.get(v)))
		}
		return "OK|" + labels + sb.toString()
	}

	// The x and y of one label's pixels on a plane, summed
	static void sumXY(IntBuffer A, int off, int c, int w, XY xy) {
		double x = 0d, y = 0d
		for (int j = 0; j < c; j++) {
			int i = A.get(off + j)
			x += (i % w)
			y += (i.intdiv(w))
		}
		xy.x = x
		xy.y = y
	}

	// One plane's share of a label, added as P3Objects adds it
	static void addPlane(java.nio.DoubleBuffer V, java.nio.DoubleBuffer X, java.nio.DoubleBuffer Y, java.nio.DoubleBuffer Z,
			java.nio.DoubleBuffer S, int v, int c, XY xy, int z, double raw) {
		X.put(v, X.get(v) + xy.x)
		Y.put(v, Y.get(v) + xy.y)
		V.put(v, V.get(v) + c)
		Z.put(v, Z.get(v) + ((double) c) * z)
		S.put(v, S.get(v) + raw)
	}

	@CompileStatic
	static class XY {
		double x, y
	}

	// The highest label in the image
	static int highest(ShortBuffer L, int n) {
		int top = 0
		for (int i = 0; i < n; i++) {
			int v = L.get(i) & 0xffff
			if (v > top) top = v
		}
		return top
	}

	// Each label's pixel count into C (0..top)
	static void tally(ShortBuffer L, int n, IntBuffer C, int top) {
		for (int v = 0; v <= top; v++) C.put(v, 0)
		for (int i = 0; i < n; i++) {
			int v = L.get(i) & 0xffff
			if (v == 0) continue
			C.put(v, C.get(v) + 1)
		}
	}

	// Where each label's run of pixel indices starts in A, and a cursor at each start
	static void offsets(IntBuffer C, IntBuffer F, IntBuffer U, int top) {
		int sum = 0
		for (int v = 0; v <= top; v++) {
			F.put(v, sum)
			U.put(v, sum)
			if (v > 0) sum += C.get(v)
		}
	}

	// Every labelled pixel's index into its label's run, in raster order
	static void place(ShortBuffer L, int n, IntBuffer U, IntBuffer A) {
		for (int i = 0; i < n; i++) {
			int v = L.get(i) & 0xffff
			if (v == 0) continue
			int p = U.get(v)
			A.put(p, i)
			U.put(v, p + 1)
		}
	}

	// One object's values, in the order gathered, as an image one pixel high of the channel's depth
	static ImageProcessor gather(Chan ch, IntBuffer A, int off, int c) {
		if (ch.depth == 16) {
			short[] dst = new short[c]
			gather16(ch.s16, ShortBuffer.wrap(dst), A, off, c)
			return new ShortProcessor(c, 1, dst, null)
		}
		if (ch.depth == 8) {
			byte[] dst = new byte[c]
			gather8(ch.s8, ByteBuffer.wrap(dst), A, off, c)
			return new ByteProcessor(c, 1, dst, null)
		}
		float[] dst = new float[c]
		gather32(ch.s32, FloatBuffer.wrap(dst), A, off, c)
		return new FloatProcessor(c, 1, dst, null)
	}

	static void gather16(ShortBuffer S, ShortBuffer D, IntBuffer A, int off, int c) {
		for (int j = 0; j < c; j++) D.put(j, S.get(A.get(off + j)))
	}

	static void gather8(ByteBuffer S, ByteBuffer D, IntBuffer A, int off, int c) {
		for (int j = 0; j < c; j++) D.put(j, S.get(A.get(off + j)))
	}

	static void gather32(FloatBuffer S, FloatBuffer D, IntBuffer A, int off, int c) {
		for (int j = 0; j < c; j++) D.put(j, S.get(A.get(off + j)))
	}

	/* One channel: its pixels as a buffer of its depth (the pixel array's cast
	 * made once, here), its calibration, its place in the command's list, the
	 * next channel
	 */
	@CompileStatic
	static class Chan {
		int depth
		ShortBuffer s16
		ByteBuffer s8
		FloatBuffer s32
		Calibration cal
		int place
		Chan next

		Chan(ImageProcessor ip, Calibration cal, int place) {
			this.depth = ip.getBitDepth()
			Object px = ip.getPixels()
			if (depth == 16) s16 = ShortBuffer.wrap((short[]) px)
			else if (depth == 8) s8 = ByteBuffer.wrap((byte[]) px)
			else s32 = FloatBuffer.wrap((float[]) px)
			this.cal = cal
			this.place = place
		}
	}
}
