// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Morphometry 3D - every object's 3D shape in a label stack, compiled: its
 * volume, surface area, sphericity, inertia-ellipsoid axes and convex-hull
 * solidity, in the stack's own voxel sizes, which may differ in z.
 *
 * WHY. Nuclei on z stacks measures 3D shape, and no
 * ImageJ command a macro can run headless gives these with anisotropic voxels.
 * The work is per voxel and per object, so it is compiled, as the other
 * helpers are.
 *
 * THE READOUTS, tested on analytic spheres, ellipsoids, a shell,
 * two joined balls and a torus, drawn at several sizes and at z-to-xy voxel
 * ratios 1, 2 and 3:
 *   volume       the object's voxels x the voxel's volume
 *   surface area Crofton's formula over 13 directions: the object's boundary
 *                crossings counted along the 3 axes (its voxel faces) and the
 *                10 diagonals of a voxel's 3 x 3 x 3 neighbourhood, each
 *                direction d weighted by w_d, its share of the unit sphere (its
 *                Voronoi cell among the 26 directions, worked out for the
 *                voxel sizes), and by the voxel's volume over its step length:
 *                  S = 2 x sum over d of w_d x crossings_d x voxel volume / step_d
 *                A crossing is a pair of voxels one step apart, one in the
 *                object and one not; outside the stack is not the object, and
 *                a cavity's wall counts. Marching cubes on the mask read up to
 *                9%, 15% and 19% high at z-to-xy ratios 1, 2 and 3, and the voxel
 *                faces alone 3.4% low on a flattened nucleus at every size and
 *                ratio
 *   sphericity   pi^(1/3) (6 V)^(2/3) / S, 1 for a ball
 *   axes         the inertia ellipsoid's three full axis lengths, longest
 *                first: 2 sqrt(5 lambda) for each eigenvalue lambda of the
 *                covariance of the voxel centres in calibrated units, so a
 *                solid ellipsoid of semi-axes a, b, c gives 2a, 2b, 2c. Each
 *                centred moment n S_ab - S_a S_b is worked out exactly (128-bit)
 *                and the eigenvalues by Jacobi rotations; no term is added for
 *                a voxel's own extent, which read high
 *   hull voxels  the voxels whose centres lie inside or on the convex hull of
 *                the object's voxel centres, the object's own among them
 *   solidity     voxels / hull voxels: exactly 1 for any convex body sampled
 *                at the voxel centres, at any size and voxel shape (the hull of
 *                the centres a convex body holds holds no other centre), below
 *                1 for dents, cavities and holes. The hull is built in voxel
 *                units with exact 64-bit integer arithmetic, so a centre on a
 *                hull face is counted without rounding. A flat object (its
 *                centres on one plane) has the hull of that plane; a line of
 *                voxels the segment's
 *   planes       the object's first and last plane, from 1: an object on the
 *                stack's first or last plane runs past the stack, and every
 *                readout is of the part inside
 *
 * Command (arguments in fluoromap.morphometry3d.args, read and cleared; the
 * answer through toString()):
 *   shape|<labels id>
 *          <labels id> an 8- or 16-bit stack of one channel and one frame, 0
 *          the background and each other value one object; its calibration
 *          (pixel width, pixel height, voxel depth) is the voxel size. A row
 *          for every label with a voxel, lowest first:
 *            OK|<objects>|<unit>
 *            <label>,<voxels>,<volume>,<surface area>,<sphericity>,<axis 1>,<axis 2>,<axis 3>,<hull voxels>,<solidity>,<first plane>,<last plane>
 *          one line each after the first, joined by "\n", each double as
 *          Double.toString writes it, which parseFloat reads back exactly
 *   weights|<pixel width>|<pixel height>|<voxel depth>
 *          the 13 directions' weights for those voxel sizes, in the order
 *          x, y, z, xy, x-y, xz, x-z, yz, y-z, xyz, xy-z, x-yz, -xyz
 *            OK|<w x>,<w y>,...
 *   trim
 *          gives back the working space kept between calls, so a large
 *          stack's is not held after the program that measured it ends
 *          (the block's HelpersTrim, at the end of a run)   OK|
 *
 * Reached as the other helpers are: from FluoroMAP-helpers.jar by the block's
 * CompiledLoad, kept in ImageJ's property store, called through a call():
 *   CompiledLoad("Morphometry 3D.groovy", "FluoroMapMorphometry3D", "morphometry3d", "3D shape measurements");
 *   old = call("java.lang.System.setProperty", "fluoromap.morphometry3d.args", "shape|" + id);
 *   out = call("ij.IJ.getProperty", "fluoromap.morphometry3d.obj");
 * and an answer that does not start OK| stops the caller.
 *
 * @CompileStatic; no array subscripts in the per-voxel and per-object methods
 * (copy8, copy16, moments, crossings, candidates, inside, bucket, measureAll,
 * mulSub, eigen, rotate, and every method of Hull): Groovy 4 compiles a[i] to
 * INVOKEDYNAMIC even when static (IJM Book of Laws, Performance). The weights, worked
 * out once a call, may use them. After any edit, check with ASM's Textifier
 * that those methods hold none and every method is under 8000 bytes, and that
 * the readouts have not moved.
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.ImageStack
import ij.WindowManager
import ij.measure.Calibration
import java.nio.ByteBuffer
import java.nio.DoubleBuffer
import java.nio.IntBuffer
import java.nio.LongBuffer
import java.nio.ShortBuffer

@CompileStatic
class FluoroMapMorphometry3D {

	static final String ARGS = "fluoromap.morphometry3d.args"
	static final int ND = 13
	static final int NM = 10
	// One direction of each opposite pair, in voxel steps
	static final int[] SX = [1, 0, 0, 1, 1, 1, 1, 0, 0, 1, 1, 1, -1] as int[]
	static final int[] SY = [0, 1, 0, 1, -1, 0, 0, 1, 1, 1, 1, -1, 1] as int[]
	static final int[] SZ = [0, 0, 1, 0, 0, 1, -1, 1, -1, 1, -1, 1, 1] as int[]

	// Working space, kept between calls and grown when a stack is larger
	int[] lab = new int[0]
	long[] mom = new long[0]
	int[] cross = new int[0]
	int[] planes = new int[0]
	int[] cand = new int[0]
	int[] candLab = new int[0]
	int[] candAt = new int[0]
	int[] sorted = new int[0]
	int[] offs = new int[ND]
	Hull hull = new Hull()

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP morphometry 3D (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.split("\\|", -1)
			if (t[0] == "nop") return "OK|"
			if (t[0] == "trim") {
				lab = new int[0]; mom = new long[0]; cross = new int[0]; planes = new int[0]
				cand = new int[0]; candLab = new int[0]; candAt = new int[0]; sorted = new int[0]
				return "OK|"
			}
			if (t[0] == "shape" && t.length == 2) return shape((int) Double.parseDouble(t[1].trim()))
			if (t[0] == "weights" && t.length == 4) {
				double[] w = weights(Double.parseDouble(t[1].trim()), Double.parseDouble(t[2].trim()), Double.parseDouble(t[3].trim()))
				if (w == null) return "ERROR|the voxel sizes are not all above 0"
				StringBuilder sb = new StringBuilder("OK|")
				for (int d = 0; d < ND; d++) {
					if (d > 0) sb.append(',')
					sb.append(String.valueOf(w[d]))
				}
				return sb.toString()
			}
			return "ERROR|unknown command [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	static boolean good(double v) {
		return v > 0d && !Double.isInfinite(v) && !Double.isNaN(v)
	}

	String shape(int id) {
		ImagePlus imp = WindowManager.getImage(id)
		if (imp == null) return "ERROR|no label image " + id
		return measure(imp)
	}

	String measure(ImagePlus imp) {
		if (imp.getNChannels() != 1) return "ERROR|the labels have " + imp.getNChannels() + " channels"
		if (imp.getNFrames() != 1) return "ERROR|the labels have " + imp.getNFrames() + " frames"
		int depth = imp.getBitDepth()
		if (depth != 8 && depth != 16) return "ERROR|the labels are " + depth + "-bit"
		Calibration cal = imp.getCalibration()
		double vx = cal.pixelWidth, vy = cal.pixelHeight, vz = cal.pixelDepth
		if (!good(vx) || !good(vy) || !good(vz)) return "ERROR|the voxel size is not set [" + vx + ", " + vy + ", " + vz + "]"
		int w = imp.getWidth(), h = imp.getHeight(), nz = imp.getStackSize()
		int W = w + 2, H = h + 2, D = nz + 2
		long total = (long) W * (long) H * (long) D
		if (total > 2000000000L) return "ERROR|the stack is too large [" + w + " x " + h + " x " + nz + "]"
		int T = (int) total
		if (lab.length < T) lab = new int[T]
		IntBuffer L = IntBuffer.wrap(lab)
		java.util.Arrays.fill(lab, 0, T, 0)
		ImageStack st = imp.getStack()
		int top = 0
		for (int z = 0; z < nz; z++) {
			int base = ((z + 1) * H + 1) * W + 1
			int t = depth == 16 ? copy16(ShortBuffer.wrap((short[]) st.getPixels(z + 1)), L, base, w, h, W)
				: copy8(ByteBuffer.wrap((byte[]) st.getPixels(z + 1)), L, base, w, h, W)
			if (t > top) top = t
		}
		int nl = top + 1
		if (mom.length < nl * NM) mom = new long[nl * NM]
		if (cross.length < nl * ND) cross = new int[nl * ND]
		if (planes.length < nl * 2) planes = new int[nl * 2]
		if (candAt.length < nl + 1) candAt = new int[nl + 1]
		java.util.Arrays.fill(mom, 0, nl * NM, 0L)
		java.util.Arrays.fill(cross, 0, nl * ND, 0)
		java.util.Arrays.fill(planes, 0, nl * 2, 0)
		java.util.Arrays.fill(candAt, 0, nl + 1, 0)
		LongBuffer M = LongBuffer.wrap(mom)
		IntBuffer C = IntBuffer.wrap(cross), P = IntBuffer.wrap(planes)
		IntBuffer O = IntBuffer.wrap(offs)
		IntBuffer DXs = IntBuffer.wrap(SX), DYs = IntBuffer.wrap(SY), DZs = IntBuffer.wrap(SZ)
		for (int d = 0; d < ND; d++) O.put(d, DXs.get(d) + DYs.get(d) * W + DZs.get(d) * W * H)
		moments(L, M, P, w, h, nz, W, H)
		for (int d = 0; d < ND; d++) crossings(L, C, T, O.get(d), d)
		int nc = candidates(L, O, w, h, nz, W, H)
		bucket(nc, nl)
		double[] wt = weights(vx, vy, vz)
		double[] per = new double[ND]
		double v1 = vx * vy * vz
		for (int d = 0; d < ND; d++) {
			double sx = DXs.get(d) * vx, sy = DYs.get(d) * vy, sz = DZs.get(d) * vz
			per[d] = 2d * wt[d] * v1 / Math.sqrt(sx * sx + sy * sy + sz * sz)
		}
		StringBuilder sb = new StringBuilder()
		int objects = measureAll(sb, nl, M, C, P, DoubleBuffer.wrap(per), vx, vy, vz, W, H)
		String unit = cal.getUnit()
		if (unit == null) unit = ""
		return "OK|" + objects + "|" + unit + sb.toString()
	}

	// One plane's 16-bit labels into the padded stack; the highest label met
	static int copy16(ShortBuffer S, IntBuffer L, int base, int w, int h, int W) {
		int top = 0
		for (int y = 0; y < h; y++) {
			int r = y * w, o = base + y * W
			for (int x = 0; x < w; x++) {
				int v = S.get(r + x) & 0xffff
				L.put(o + x, v)
				if (v > top) top = v
			}
		}
		return top
	}

	static int copy8(ByteBuffer S, IntBuffer L, int base, int w, int h, int W) {
		int top = 0
		for (int y = 0; y < h; y++) {
			int r = y * w, o = base + y * W
			for (int x = 0; x < w; x++) {
				int v = S.get(r + x) & 0xff
				L.put(o + x, v)
				if (v > top) top = v
			}
		}
		return top
	}

	/* Each label's voxel count and its centres' sums in voxel units (x, y, z,
	 * the squares and the cross products, exactly, as longs), and its first and
	 * last plane, from 1
	 */
	static void moments(IntBuffer L, LongBuffer M, IntBuffer P, int w, int h, int nz, int W, int H) {
		for (int z = 0; z < nz; z++) {
			for (int y = 0; y < h; y++) {
				int o = ((z + 1) * H + y + 1) * W + 1
				for (int x = 0; x < w; x++) {
					int a = L.get(o + x)
					if (a == 0) continue
					int k = a * NM
					M.put(k, M.get(k) + 1L)
					M.put(k + 1, M.get(k + 1) + x)
					M.put(k + 2, M.get(k + 2) + y)
					M.put(k + 3, M.get(k + 3) + z)
					M.put(k + 4, M.get(k + 4) + (long) x * x)
					M.put(k + 5, M.get(k + 5) + (long) y * y)
					M.put(k + 6, M.get(k + 6) + (long) z * z)
					M.put(k + 7, M.get(k + 7) + (long) x * y)
					M.put(k + 8, M.get(k + 8) + (long) x * z)
					M.put(k + 9, M.get(k + 9) + (long) y * z)
					if (P.get(a * 2) == 0) P.put(a * 2, z + 1)
					P.put(a * 2 + 1, z + 1)
				}
			}
		}
	}

	/* The crossings along one direction: every pair of voxels one step o apart
	 * in the padded stack whose labels differ adds one to each nonzero label of
	 * the two. The border of zeros makes the stack's edge a boundary, and a pair
	 * that wraps a row or a plane has both voxels in the border.
	 */
	static void crossings(IntBuffer L, IntBuffer C, int T, int o, int d) {
		int lo = o < 0 ? -o : 0
		int hi = o < 0 ? T : T - o
		for (int p = lo; p < hi; p++) {
			int a = L.get(p)
			int b = L.get(p + o)
			if (a == b) continue
			if (a != 0) C.put(a * ND + d, C.get(a * ND + d) + 1)
			if (b != 0) C.put(b * ND + d, C.get(b * ND + d) + 1)
		}
	}

	/* The voxels that can be corners of their object's hull: a voxel with both
	 * neighbours along one of the 13 directions in its own object lies inside a
	 * segment of the object's centres, so it is no corner. The rest, in raster
	 * order, with their labels; their count
	 */
	int candidates(IntBuffer L, IntBuffer O, int w, int h, int nz, int W, int H) {
		int k = 0
		IntBuffer K = IntBuffer.wrap(cand), KL = IntBuffer.wrap(candLab), A = IntBuffer.wrap(candAt)
		for (int z = 0; z < nz; z++) {
			for (int y = 0; y < h; y++) {
				int o = ((z + 1) * H + y + 1) * W + 1
				for (int x = 0; x < w; x++) {
					int p = o + x
					int a = L.get(p)
					if (a == 0) continue
					if (inside(L, O, p, a)) continue
					if (k == cand.length) {
						growCand(k)
						K = IntBuffer.wrap(cand)
						KL = IntBuffer.wrap(candLab)
					}
					K.put(k, p)
					KL.put(k, a)
					A.put(a, A.get(a) + 1)
					k++
				}
			}
		}
		return k
	}

	static boolean inside(IntBuffer L, IntBuffer O, int p, int a) {
		for (int d = 0; d < ND; d++) {
			int o = O.get(d)
			if (L.get(p + o) == a && L.get(p - o) == a) return true
		}
		return false
	}

	void growCand(int k) {
		int n = Math.max(1024, k * 2)
		int[] c = new int[n], l = new int[n]
		System.arraycopy(cand, 0, c, 0, k)
		System.arraycopy(candLab, 0, l, 0, k)
		cand = c
		candLab = l
	}

	// The candidates grouped by label, each label's in raster order: candAt[a] is where label a's begin
	void bucket(int nc, int nl) {
		if (sorted.length < nc) sorted = new int[Math.max(nc, 1024)]
		IntBuffer A = IntBuffer.wrap(candAt), K = IntBuffer.wrap(cand), KL = IntBuffer.wrap(candLab), S = IntBuffer.wrap(sorted)
		int run = 0
		for (int a = 0; a < nl; a++) {
			int c = A.get(a)
			A.put(a, run)
			run += c
		}
		A.put(nl, run)
		IntBuffer U = IntBuffer.wrap(new int[nl])
		for (int i = 0; i < nc; i++) {
			int a = KL.get(i)
			int at = A.get(a) + U.get(a)
			S.put(at, K.get(i))
			U.put(a, U.get(a) + 1)
		}
	}

	// One row for each label with a voxel, lowest first; the number of rows
	int measureAll(StringBuilder sb, int nl, LongBuffer M, IntBuffer C, IntBuffer P, DoubleBuffer PER, double vx, double vy, double vz, int W, int H) {
		int rows = 0
		IntBuffer A = IntBuffer.wrap(candAt), S = IntBuffer.wrap(sorted)
		double v1 = vx * vy * vz
		for (int a = 1; a < nl; a++) {
			int k = a * NM
			long n = M.get(k)
			if (n == 0L) continue
			double vol = n * v1
			double surf = 0d
			for (int d = 0; d < ND; d++) surf += C.get(a * ND + d) * PER.get(d)
			double sph = Math.cbrt(Math.PI) * Math.pow(6d * vol, 2d / 3d) / surf
			// the covariance, each n S_ab - S_a S_b worked out exactly (a flat object's is exactly 0 across)
			double n2 = (double) n * (double) n
			long sx = M.get(k + 1), sy = M.get(k + 2), sz = M.get(k + 3)
			double cxx = mulSub(n, M.get(k + 4), sx, sx) / n2 * vx * vx
			double cyy = mulSub(n, M.get(k + 5), sy, sy) / n2 * vy * vy
			double czz = mulSub(n, M.get(k + 6), sz, sz) / n2 * vz * vz
			double cxy = mulSub(n, M.get(k + 7), sx, sy) / n2 * vx * vy
			double cxz = mulSub(n, M.get(k + 8), sx, sz) / n2 * vx * vz
			double cyz = mulSub(n, M.get(k + 9), sy, sz) / n2 * vy * vz
			Eigen e = eigen(cxx, cyy, czz, cxy, cxz, cyz)
			int from = A.get(a), cnt = A.get(a + 1) - from
			hull.load(S, from, cnt, W, H)
			long hv = hull.count()
			double sol = n / (double) hv
			sb.append('\n').append(a).append(',').append(n).append(',').append(String.valueOf(vol))
			sb.append(',').append(String.valueOf(surf)).append(',').append(String.valueOf(sph))
			sb.append(',').append(String.valueOf(axis(e.e1))).append(',').append(String.valueOf(axis(e.e2)))
			sb.append(',').append(String.valueOf(axis(e.e3))).append(',').append(hv).append(',').append(String.valueOf(sol))
			sb.append(',').append(P.get(a * 2)).append(',').append(P.get(a * 2 + 1))
			rows++
		}
		return rows
	}

	static double axis(double lambda) {
		return lambda > 0d ? 2d * Math.sqrt(5d * lambda) : 0d
	}

	/* a b - c d, exactly as 128 bits, then rounded once to a double: the
	 * centred moment n S_ab - S_a S_b, which a double difference of the raw
	 * sums would lose to cancellation
	 */
	static double mulSub(long a, long b, long c, long d) {
		long h1 = Math.multiplyHigh(a, b), l1 = a * b
		long h2 = Math.multiplyHigh(c, d), l2 = c * d
		long lo = l1 - l2
		long hi = h1 - h2 - (Long.compareUnsigned(l1, l2) < 0 ? 1L : 0L)
		// within a long (the usual case) the low word is the value; joining the words there would cancel
		if ((hi == 0L && lo >= 0L) || (hi == -1L && lo < 0L)) return (double) lo
		double low = (double) (lo >>> 1) * 2d + (double) (lo & 1L)
		return hi * 18446744073709551616d + low
	}

	/* The eigenvalues of a symmetric 3 x 3 matrix, largest first, by cyclic
	 * Jacobi rotations (Numerical Recipes' jacobi), accurate to rounding for
	 * close eigenvalues, where the cubic's trigonometric solution is not
	 */
	static Eigen eigen(double a11, double a22, double a33, double a12, double a13, double a23) {
		DoubleBuffer A = DoubleBuffer.wrap(new double[9])
		A.put(0, a11)
		A.put(4, a22)
		A.put(8, a33)
		A.put(1, a12)
		A.put(3, a12)
		A.put(2, a13)
		A.put(6, a13)
		A.put(5, a23)
		A.put(7, a23)
		for (int sweep = 0; sweep < 64; sweep++) {
			if (A.get(1) == 0d && A.get(2) == 0d && A.get(5) == 0d) break
			rotate(A, 0, 1, sweep > 3)
			rotate(A, 0, 2, sweep > 3)
			rotate(A, 1, 2, sweep > 3)
		}
		double x = A.get(0), y = A.get(4), z = A.get(8), t
		if (x < y) { t = x; x = y; y = t }
		if (y < z) { t = y; y = z; z = t }
		if (x < y) { t = x; x = y; y = t }
		Eigen e = new Eigen()
		e.e1 = x
		e.e2 = y
		e.e3 = z
		return e
	}

	// One rotation zeroing A[p][q]; late, an element too small to change either diagonal is set to 0
	static void rotate(DoubleBuffer A, int p, int q, boolean late) {
		double apq = A.get(p * 3 + q)
		if (apq == 0d) return
		double app = A.get(p * 4), aqq = A.get(q * 4)
		double g = 100d * Math.abs(apq)
		if (late && Math.abs(app) + g == Math.abs(app) && Math.abs(aqq) + g == Math.abs(aqq)) {
			A.put(p * 3 + q, 0d)
			A.put(q * 3 + p, 0d)
			return
		}
		double theta = (aqq - app) / (2d * apq)
		double t = Math.abs(theta) > 1e150d ? 0.5d / theta : 1d / (Math.abs(theta) + Math.sqrt(theta * theta + 1d))
		if (theta < 0d && Math.abs(theta) <= 1e150d) t = -t
		double c = 1d / Math.sqrt(t * t + 1d), s = t * c
		A.put(p * 4, app - t * apq)
		A.put(q * 4, aqq + t * apq)
		A.put(p * 3 + q, 0d)
		A.put(q * 3 + p, 0d)
		int r = 3 - p - q
		double arp = A.get(r * 3 + p), arq = A.get(r * 3 + q)
		double nrp = c * arp - s * arq, nrq = s * arp + c * arq
		A.put(r * 3 + p, nrp)
		A.put(p * 3 + r, nrp)
		A.put(r * 3 + q, nrq)
		A.put(q * 3 + r, nrq)
	}

	/* The 13 directions' Crofton weights for these voxel sizes: each the area of
	 * the Voronoi cell of its direction and of its opposite among the 26 on the
	 * unit sphere, over 4 pi. A cell is cut out in the plane tangent to its
	 * direction, where every bisecting great circle is a straight line (the
	 * gnomonic projection), starting from a square that holds the 54.7 degree
	 * cap every cell lies in, then mapped back to the sphere and summed as the
	 * solid angles of a fan of spherical triangles from the direction.
	 */
	static double[] weights(double vx, double vy, double vz) {
		if (!good(vx) || !good(vy) || !good(vz)) return null
		double[] ux = new double[ND], uy = new double[ND], uz = new double[ND]
		for (int d = 0; d < ND; d++) {
			double x = SX[d] * vx, y = SY[d] * vy, z = SZ[d] * vz
			double l = Math.sqrt(x * x + y * y + z * z)
			ux[d] = x / l
			uy[d] = y / l
			uz[d] = z / l
		}
		double[] w = new double[ND]
		for (int i = 0; i < ND; i++) w[i] = cellWeight(i, ux, uy, uz)
		return w
	}

	static double cellWeight(int i, double[] ux, double[] uy, double[] uz) {
		double cx = ux[i], cy = uy[i], cz = uz[i]
		// e1, e2: an orthonormal pair across the direction
		double ax = Math.abs(cx) < 0.6d ? 1d : 0d, ay = ax == 0d && Math.abs(cy) < 0.6d ? 1d : 0d
		double az = ax == 0d && ay == 0d ? 1d : 0d
		double e1x = cy * az - cz * ay, e1y = cz * ax - cx * az, e1z = cx * ay - cy * ax
		double l1 = Math.sqrt(e1x * e1x + e1y * e1y + e1z * e1z)
		e1x /= l1
		e1y /= l1
		e1z /= l1
		double e2x = cy * e1z - cz * e1y, e2y = cz * e1x - cx * e1z, e2z = cx * e1y - cy * e1x
		double[] ps = [-2d, 2d, 2d, -2d] as double[]
		double[] pt = [-2d, -2d, 2d, 2d] as double[]
		int n = 4
		for (int j = 0; j < ND; j++) {
			if (j == i) continue
			for (int s = 0; s < 2; s++) {
				double sg = s == 0 ? 1d : -1d
				double mx = cx - sg * ux[j], my = cy - sg * uy[j], mz = cz - sg * uz[j]
				// m . (c + s e1 + t e2) >= 0, with m . c = 1 - sg (c . u_j)
				double al = mx * cx + my * cy + mz * cz
				double be = mx * e1x + my * e1y + mz * e1z
				double ga = mx * e2x + my * e2y + mz * e2z
				double[] ns = new double[n * 2 + 2], nt = new double[n * 2 + 2]
				int m = 0
				for (int k = 0; k < n; k++) {
					int k2 = k + 1 == n ? 0 : k + 1
					double fa = al + be * ps[k] + ga * pt[k]
					double fb = al + be * ps[k2] + ga * pt[k2]
					if (fa >= 0d) {
						ns[m] = ps[k]
						nt[m] = pt[k]
						m++
					}
					if ((fa >= 0d) != (fb >= 0d)) {
						double f = fa / (fa - fb)
						ns[m] = ps[k] + f * (ps[k2] - ps[k])
						nt[m] = pt[k] + f * (pt[k2] - pt[k])
						m++
					}
				}
				ps = ns
				pt = nt
				n = m
			}
		}
		double omega = 0d
		for (int k = 0; k < n; k++) {
			int k2 = k + 1 == n ? 0 : k + 1
			double bx = cx + ps[k] * e1x + pt[k] * e2x, by = cy + ps[k] * e1y + pt[k] * e2y, bz = cz + ps[k] * e1z + pt[k] * e2z
			double gx = cx + ps[k2] * e1x + pt[k2] * e2x, gy = cy + ps[k2] * e1y + pt[k2] * e2y, gz = cz + ps[k2] * e1z + pt[k2] * e2z
			double lb = Math.sqrt(bx * bx + by * by + bz * bz), lg = Math.sqrt(gx * gx + gy * gy + gz * gz)
			bx /= lb
			by /= lb
			bz /= lb
			gx /= lg
			gy /= lg
			gz /= lg
			double trip = cx * (by * gz - bz * gy) - cy * (bx * gz - bz * gx) + cz * (bx * gy - by * gx)
			double den = 1d + (cx * bx + cy * by + cz * bz) + (bx * gx + by * gy + bz * gz) + (gx * cx + gy * cy + gz * cz)
			omega += 2d * Math.atan2(Math.abs(trip), den)
		}
		return omega / (2d * Math.PI)
	}

	@CompileStatic
	static class Eigen {
		double e1, e2, e3
	}

	/* The convex hull of one object's candidate voxel centres, in voxel units,
	 * exact: every coordinate an int, every plane's normal and offset a long
	 * (a stack under 4096 voxels a side keeps them far from overflow), and a
	 * point above a face only when its plane's value is strictly positive.
	 * QuickHull: a tetrahedron, each other point kept by the first face it is
	 * above, then each face's furthest point added in turn, the faces it sees
	 * removed and the horizon joined to it, their points handed to the new
	 * faces. count() gives the lattice points inside or on the hull.
	 */
	@CompileStatic
	static class Hull {
		int n
		int[] xs = new int[0], ys = new int[0], zs = new int[0], nxt = new int[0]
		IntBuffer X, Y, Z, NX
		// faces: vertices, the faces across edges ab, bc, ca, alive, the visit mark, the first outside point
		int cap = 0, nf = 0, stamp = 0
		int[] fa, fb, fc, nb0, nb1, nb2, alive, mark, head
		long[] pa, pb, pc, pd
		IntBuffer FA, FB, FC, N0, N1, N2, AL, MK, HD
		LongBuffer PA, PB, PC, PD
		// scratch: the faces seen, the search stack, the horizon, each vertex's new faces, the points to hand on
		int[] seen = new int[0], stk = new int[0], hu = new int[0], hv = new int[0], hf = new int[0], hg = new int[0]
		int[] sface = new int[0], eface = new int[0], pool = new int[0]
		IntBuffer SEEN, STK, HU, HV, HF, HG, SF, EF, POOL
		int minX, maxX, minY, maxY, minZ, maxZ

		void load(IntBuffer S, int from, int cnt, int W, int H) {
			n = cnt
			if (xs.length < cnt) {
				int c = Math.max(cnt, 1024)
				xs = new int[c]
				ys = new int[c]
				zs = new int[c]
				nxt = new int[c]
				sface = new int[c]
				eface = new int[c]
				pool = new int[c]
			}
			X = IntBuffer.wrap(xs)
			Y = IntBuffer.wrap(ys)
			Z = IntBuffer.wrap(zs)
			NX = IntBuffer.wrap(nxt)
			SF = IntBuffer.wrap(sface)
			EF = IntBuffer.wrap(eface)
			POOL = IntBuffer.wrap(pool)
			int WH = W * H
			for (int i = 0; i < cnt; i++) {
				int p = S.get(from + i)
				int z = Math.floorDiv(p, WH)
				int r = p - z * WH
				int y = Math.floorDiv(r, W)
				X.put(i, r - y * W - 1)
				Y.put(i, y - 1)
				Z.put(i, z - 1)
			}
			extremes()
		}

		void extremes() {
			minX = Integer.MAX_VALUE
			maxX = Integer.MIN_VALUE
			minY = Integer.MAX_VALUE
			maxY = Integer.MIN_VALUE
			minZ = Integer.MAX_VALUE
			maxZ = Integer.MIN_VALUE
			for (int i = 0; i < n; i++) {
				int x = X.get(i), y = Y.get(i), z = Z.get(i)
				if (x < minX) minX = x
				if (x > maxX) maxX = x
				if (y < minY) minY = y
				if (y > maxY) maxY = y
				if (z < minZ) minZ = z
				if (z > maxZ) maxZ = z
			}
		}

		// The lattice points inside or on the hull of the loaded points
		long count() {
			if (n <= 1) return n
			int p0 = 0
			for (int i = 1; i < n; i++) {
				if (lexLess(i, p0)) p0 = i
			}
			int p1 = -1
			long best = 0L
			for (int i = 0; i < n; i++) {
				long dx = X.get(i) - X.get(p0), dy = Y.get(i) - Y.get(p0), dz = Z.get(i) - Z.get(p0)
				long d2 = dx * dx + dy * dy + dz * dz
				if (d2 > best) { best = d2; p1 = i }
			}
			if (p1 < 0) return 1L
			long ux = X.get(p1) - X.get(p0), uy = Y.get(p1) - Y.get(p0), uz = Z.get(p1) - Z.get(p0)
			int p2 = -1
			best = 0L
			long mx = 0L, my = 0L, mz = 0L
			for (int i = 0; i < n; i++) {
				long vx = X.get(i) - X.get(p0), vy = Y.get(i) - Y.get(p0), vz = Z.get(i) - Z.get(p0)
				long cx = uy * vz - uz * vy, cy = uz * vx - ux * vz, cz = ux * vy - uy * vx
				long c2 = cx * cx + cy * cy + cz * cz
				if (c2 > best) { best = c2; p2 = i; mx = cx; my = cy; mz = cz }
			}
			if (p2 < 0) return gcd(gcd(Math.abs(ux), Math.abs(uy)), Math.abs(uz)) + 1L
			int p3 = -1
			best = 0L
			for (int i = 0; i < n; i++) {
				long v = mx * (X.get(i) - X.get(p0)) + my * (Y.get(i) - Y.get(p0)) + mz * (Z.get(i) - Z.get(p0))
				if (Math.abs(v) > best) { best = Math.abs(v); p3 = i }
			}
			if (p3 < 0) return planar(p0, mx, my, mz)
			build(p0, p1, p2, p3)
			return rows()
		}

		boolean lexLess(int i, int j) {
			if (X.get(i) != X.get(j)) return X.get(i) < X.get(j)
			if (Y.get(i) != Y.get(j)) return Y.get(i) < Y.get(j)
			return Z.get(i) < Z.get(j)
		}

		static long gcd(long a, long b) {
			while (b != 0L) {
				long t = a % b
				a = b
				b = t
			}
			return a
		}

		void ensureFaces(int need) {
			if (need <= cap) return
			int c = Math.max(need * 2, 256)
			fa = grow(fa, c, nf)
			fb = grow(fb, c, nf)
			fc = grow(fc, c, nf)
			nb0 = grow(nb0, c, nf)
			nb1 = grow(nb1, c, nf)
			nb2 = grow(nb2, c, nf)
			alive = grow(alive, c, nf)
			mark = grow(mark, c, nf)
			head = grow(head, c, nf)
			pa = growL(pa, c, nf)
			pb = growL(pb, c, nf)
			pc = growL(pc, c, nf)
			pd = growL(pd, c, nf)
			// the scratch kept too: a step grows the faces after it has found its horizon
			seen = grow(seen, c, Math.min(seen.length, c))
			stk = grow(stk, c, Math.min(stk.length, c))
			hu = grow(hu, c * 3, Math.min(hu.length, c * 3))
			hv = grow(hv, c * 3, Math.min(hv.length, c * 3))
			hf = grow(hf, c * 3, Math.min(hf.length, c * 3))
			hg = grow(hg, c * 3, Math.min(hg.length, c * 3))
			cap = c
			FA = IntBuffer.wrap(fa)
			FB = IntBuffer.wrap(fb)
			FC = IntBuffer.wrap(fc)
			N0 = IntBuffer.wrap(nb0)
			N1 = IntBuffer.wrap(nb1)
			N2 = IntBuffer.wrap(nb2)
			AL = IntBuffer.wrap(alive)
			MK = IntBuffer.wrap(mark)
			HD = IntBuffer.wrap(head)
			PA = LongBuffer.wrap(pa)
			PB = LongBuffer.wrap(pb)
			PC = LongBuffer.wrap(pc)
			PD = LongBuffer.wrap(pd)
			SEEN = IntBuffer.wrap(seen)
			STK = IntBuffer.wrap(stk)
			HU = IntBuffer.wrap(hu)
			HV = IntBuffer.wrap(hv)
			HF = IntBuffer.wrap(hf)
			HG = IntBuffer.wrap(hg)
		}

		static int[] grow(int[] a, int c, int keep) {
			int[] b = new int[c]
			if (a != null && keep > 0) System.arraycopy(a, 0, b, 0, keep)
			return b
		}

		static long[] growL(long[] a, int c, int keep) {
			long[] b = new long[c]
			if (a != null && keep > 0) System.arraycopy(a, 0, b, 0, keep)
			return b
		}

		// A face a, b, c, its normal (b - a) x (c - a) pointing out, n . x <= offset inside
		int addFace(int a, int b, int c) {
			int f = nf
			nf++
			FA.put(f, a)
			FB.put(f, b)
			FC.put(f, c)
			long ux = X.get(b) - X.get(a), uy = Y.get(b) - Y.get(a), uz = Z.get(b) - Z.get(a)
			long vx = X.get(c) - X.get(a), vy = Y.get(c) - Y.get(a), vz = Z.get(c) - Z.get(a)
			long nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx
			PA.put(f, nx)
			PB.put(f, ny)
			PC.put(f, nz)
			PD.put(f, nx * X.get(a) + ny * Y.get(a) + nz * Z.get(a))
			AL.put(f, 1)
			MK.put(f, 0)
			HD.put(f, -1)
			N0.put(f, -1)
			N1.put(f, -1)
			N2.put(f, -1)
			return f
		}

		long dist(int f, int p) {
			return PA.get(f) * X.get(p) + PB.get(f) * Y.get(p) + PC.get(f) * Z.get(p) - PD.get(f)
		}

		void build(int p0, int p1, int p2, int p3) {
			nf = 0
			stamp = 0
			ensureFaces(64)
			// the tetrahedron, each face turned so the fourth corner is inside
			tetraFace(p0, p1, p2, p3)
			tetraFace(p0, p3, p1, p2)
			tetraFace(p0, p2, p3, p1)
			tetraFace(p1, p3, p2, p0)
			for (int f = 0; f < 4; f++) link(f, 0, 4)
			for (int i = 0; i < n; i++) {
				if (i == p0 || i == p1 || i == p2 || i == p3) continue
				assign(i, 0, 4)
			}
			for (int f = 0; f < nf; f++) {
				if (AL.get(f) == 0 || HD.get(f) < 0) continue
				addPoint(f)
			}
		}

		void tetraFace(int a, int b, int c, int inner) {
			int f = addFace(a, b, c)
			if (dist(f, inner) > 0L) {
				nf--
				addFace(a, c, b)
			}
		}

		// Faces lo..hi-1's neighbours, from the faces in that range sharing each edge reversed
		void link(int f, int lo, int hi) {
			int a = FA.get(f), b = FB.get(f), c = FC.get(f)
			for (int g = lo; g < hi; g++) {
				if (g == f) continue
				int ga = FA.get(g), gb = FB.get(g), gc = FC.get(g)
				if (hasEdge(ga, gb, gc, b, a)) N0.put(f, g)
				if (hasEdge(ga, gb, gc, c, b)) N1.put(f, g)
				if (hasEdge(ga, gb, gc, a, c)) N2.put(f, g)
			}
		}

		static boolean hasEdge(int a, int b, int c, int u, int v) {
			return (a == u && b == v) || (b == u && c == v) || (c == u && a == v)
		}

		// Point i into the outside list of the first face lo..hi-1 it is strictly above, if any
		boolean assign(int i, int lo, int hi) {
			for (int f = lo; f < hi; f++) {
				if (AL.get(f) == 0) continue
				if (dist(f, i) > 0L) {
					NX.put(i, HD.get(f))
					HD.put(f, i)
					return true
				}
			}
			return false
		}

		int furthest(int f) {
			int best = -1
			long bd = 0L
			for (int i = HD.get(f); i >= 0; i = NX.get(i)) {
				long d = dist(f, i)
				if (d > bd) { bd = d; best = i }
			}
			return best
		}

		// Adds face f's furthest outside point to the hull
		void addPoint(int f) {
			int p = furthest(f)
			stamp++
			int nv = visible(f, p)
			int nh = horizonFaces(nv, p)
			int first = nf
			ensureFaces(nf + nh)
			for (int k = 0; k < nh; k++) {
				int u = HU.get(k), v = HV.get(k), h = HF.get(k), g = HG.get(k)
				int F = addFace(u, v, p)
				N0.put(F, h)
				if (N0.get(h) == g) N0.put(h, F)
				else if (N1.get(h) == g) N1.put(h, F)
				else N2.put(h, F)
				SF.put(u, F)
				EF.put(v, F)
			}
			for (int F = first; F < nf; F++) {
				N1.put(F, SF.get(FB.get(F)))
				N2.put(F, EF.get(FA.get(F)))
			}
			reassign(nv, p, first)
		}

		// The faces p is strictly above, found from face f through their edges; their count
		int visible(int f, int p) {
			int nv = 0, top = 0
			MK.put(f, stamp)
			STK.put(top, f)
			top++
			while (top > 0) {
				top--
				int g = STK.get(top)
				SEEN.put(nv, g)
				nv++
				for (int e = 0; e < 3; e++) {
					int h = e == 0 ? N0.get(g) : (e == 1 ? N1.get(g) : N2.get(g))
					if (MK.get(h) == stamp) continue
					if (dist(h, p) > 0L) {
						MK.put(h, stamp)
						STK.put(top, h)
						top++
					}
				}
			}
			return nv
		}

		/* The horizon: each edge of a face seen whose neighbour is not seen,
		 * in the seen face's turn (u to v), with the neighbour h and the seen
		 * face g; their count
		 */
		int horizonFaces(int nv, int p) {
			int nh = 0
			for (int k = 0; k < nv; k++) {
				int g = SEEN.get(k)
				for (int e = 0; e < 3; e++) {
					int h = e == 0 ? N0.get(g) : (e == 1 ? N1.get(g) : N2.get(g))
					if (MK.get(h) == stamp) continue
					int u = e == 0 ? FA.get(g) : (e == 1 ? FB.get(g) : FC.get(g))
					int v = e == 0 ? FB.get(g) : (e == 1 ? FC.get(g) : FA.get(g))
					HU.put(nh, u)
					HV.put(nh, v)
					HF.put(nh, h)
					HG.put(nh, g)
					nh++
				}
			}
			return nh
		}

		// The seen faces removed, and their outside points but p handed to the new faces first..nf-1
		void reassign(int nv, int p, int first) {
			int np = 0
			for (int k = 0; k < nv; k++) {
				int g = SEEN.get(k)
				AL.put(g, 0)
				for (int i = HD.get(g); i >= 0; i = NX.get(i)) {
					if (i == p) continue
					POOL.put(np, i)
					np++
				}
				HD.put(g, -1)
			}
			for (int k = 0; k < np; k++) assign(POOL.get(k), first, nf)
		}

		/* The lattice points of the hull: for each row of the points' bounds
		 * (y, z), the whole x from every live face's plane, nx x <= d - ny y - nz z,
		 * by floor and ceiling division, exact
		 */
		long rows() {
			int m = 0
			for (int f = 0; f < nf; f++) {
				if (AL.get(f) == 0) continue
				PA.put(m, PA.get(f))
				PB.put(m, PB.get(f))
				PC.put(m, PC.get(f))
				PD.put(m, PD.get(f))
				m++
			}
			nf = 0
			long total = 0L
			for (int z = minZ; z <= maxZ; z++) {
				for (int y = minY; y <= maxY; y++) {
					long lo = Long.MIN_VALUE, hi = Long.MAX_VALUE
					boolean empty = false
					for (int f = 0; f < m; f++) {
						long nx = PA.get(f)
						long r = PD.get(f) - PB.get(f) * y - PC.get(f) * z
						if (nx > 0L) {
							long b = Math.floorDiv(r, nx)
							if (b < hi) hi = b
						} else if (nx < 0L) {
							long b = -Math.floorDiv(-r, nx)
							if (b > lo) lo = b
						} else if (r < 0L) {
							empty = true
							break
						}
					}
					if (!empty && hi >= lo) total += hi - lo + 1L
				}
			}
			return total
		}

		/* A flat set: its centres on the plane m . x = m . p0. Projected along the
		 * axis where |m| is largest, the 2D hull's lattice points that lift to a
		 * lattice point of the plane
		 */
		long planar(int p0, long mx0, long my0, long mz0) {
			long g = gcd(gcd(Math.abs(mx0), Math.abs(my0)), Math.abs(mz0))
			long mx = Math.floorDiv(mx0, g), my = Math.floorDiv(my0, g), mz = Math.floorDiv(mz0, g)
			long c = mx * X.get(p0) + my * Y.get(p0) + mz * Z.get(p0)
			long ax = Math.abs(mx), ay = Math.abs(my), az = Math.abs(mz)
			// u, v: the two kept coordinates, mu and mv their coefficients; mk the dropped one's
			long mu, mv, mk
			if (az >= ax && az >= ay) {
				PU = X
				PV = Y
				mu = mx
				mv = my
				mk = mz
			} else if (ay >= ax) {
				PU = X
				PV = Z
				mu = mx
				mv = mz
				mk = my
			} else {
				PU = Y
				PV = Z
				mu = my
				mv = mz
				mk = mx
			}
			int h = polygon(PU, PV)
			return planarCount(h, mu, mv, mk, c)
		}

		/* The 2D hull of the points (U, V), counter-clockwise, by Andrew's monotone
		 * chain, its corners into SEEN as point indices; their count
		 */
		int polygon(IntBuffer U, IntBuffer V) {
			// the points sorted by (u, v): an insertion sort on an index list
			ensureFaces(n + 2)
			for (int i = 0; i < n; i++) STK.put(i, i)
			for (int i = 1; i < n; i++) {
				int t = STK.get(i)
				int j = i - 1
				while (j >= 0 && uvLess(U, V, t, STK.get(j))) {
					STK.put(j + 1, STK.get(j))
					j--
				}
				STK.put(j + 1, t)
			}
			if (SEEN.capacity() < 2 * n + 2) {
				seen = new int[2 * n + 2]
				SEEN = IntBuffer.wrap(seen)
			}
			int k = 0
			for (int i = 0; i < n; i++) {
				int q = STK.get(i)
				while (k >= 2 && turn(U, V, SEEN.get(k - 2), SEEN.get(k - 1), q) <= 0L) k--
				SEEN.put(k, q)
				k++
			}
			int lower = k + 1
			for (int i = n - 2; i >= 0; i--) {
				int q = STK.get(i)
				while (k >= lower && turn(U, V, SEEN.get(k - 2), SEEN.get(k - 1), q) <= 0L) k--
				SEEN.put(k, q)
				k++
			}
			return k - 1
		}

		static boolean uvLess(IntBuffer U, IntBuffer V, int i, int j) {
			if (U.get(i) != U.get(j)) return U.get(i) < U.get(j)
			return V.get(i) < V.get(j)
		}

		static long turn(IntBuffer U, IntBuffer V, int a, int b, int c) {
			long ex = U.get(b) - U.get(a), ey = V.get(b) - V.get(a)
			long fx = U.get(c) - U.get(a), fy = V.get(c) - V.get(a)
			return ex * fy - ey * fx
		}

		// The kept coordinates of a flat set, set by planar()
		IntBuffer PU, PV

		/* The polygon's lattice points (u, v) inside or on it whose dropped
		 * coordinate (c - mu u - mv v) / mk is a whole number
		 */
		long planarCount(int h, long mu, long mv, long mk, long c) {
			IntBuffer U = PU, V = PV
			int vlo = Integer.MAX_VALUE, vhi = Integer.MIN_VALUE
			for (int i = 0; i < h; i++) {
				int v = V.get(SEEN.get(i))
				if (v < vlo) vlo = v
				if (v > vhi) vhi = v
			}
			long total = 0L
			long amk = Math.abs(mk)
			for (int v = vlo; v <= vhi; v++) {
				long lo = Long.MIN_VALUE, hi = Long.MAX_VALUE
				boolean empty = false
				for (int i = 0; i < h; i++) {
					int a = SEEN.get(i), b = SEEN.get(i + 1 == h ? 0 : i + 1)
					long ex = U.get(b) - U.get(a), ey = V.get(b) - V.get(a)
					// inside: ex (v - va) - ey (u - ua) >= 0, so ey u <= ex (v - va) + ey ua
					long r = ex * (v - V.get(a)) + ey * U.get(a)
					if (ey > 0L) {
						long q = Math.floorDiv(r, ey)
						if (q < hi) hi = q
					} else if (ey < 0L) {
						long q = -Math.floorDiv(-r, ey)
						if (q > lo) lo = q
					} else if (ex * (v - V.get(a)) < 0L) {
						empty = true
						break
					}
				}
				if (empty || hi < lo) continue
				if (amk == 1L) {
					total += hi - lo + 1L
					continue
				}
				for (long u = lo; u <= hi; u++) {
					if (Math.floorMod(c - mu * u - mv * v, amk) == 0L) total++
				}
			}
			return total
		}
	}
}
