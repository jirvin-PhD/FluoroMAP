// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Render 3D - a picture of a 3D mask from any angle, compiled: the 3D view of
 * Mitochondrial morphology 3D's Smart settings pages (PlaneRound's 3D panel).
 * For looking only; nothing measured reads it.
 *
 * WHY OUR OWN. The 3D Viewer needs OpenGL drivers and its own window; Volume
 * Viewer and 3D Project cannot be turned with the mouse inside our window.
 * This draws the mask's surface voxels as lit points with a depth
 * buffer straight into a BufferedImage: no window of its own, no GPU, a
 * 640 x 480 frame in about 10 ms on a 300 x 300 x 36 selection, and the
 * network view's in about 11 ms on a 650 x 420 x 36 one, so the
 * picture follows a drag.
 *
 * THE SCENE (scene(mask, base, zFirst, zLast, zScale), a nested Scene),
 * built once per page:
 *   the points  every mask voxel with a face neighbour outside the mask (or
 *               off the stack), at its centre; x and y in pixel widths, z in
 *               planes times zScale (the voxel depth over the pixel width, or
 *               that over the axial blur ratio to squash z), all from the
 *               centre of the stack's width and height and of planes
 *               zFirst..zLast (1-based), so every page of a row shares it
 *   the normal  minus the occupancy gradient over the 26 neighbours, its z
 *               part over zScale, unit length
 *   height      the plane over zFirst..zLast, 0 to 1 (the colour by height)
 *   signal      the base stack's 8-bit value there over 255
 *   object      a mask of 0/255: its 26-connected objects, numbered in raster
 *               order (z, then y, then x); a 16-bit label mask: its labels
 * A mask voxel is any value above 0. The base stack must match the mask's size.
 *
 * THE TUBES (tubes(mask, lines, base, zFirst, zLast, zScale, zmap, gridZ), a
 * Scene; the network view: the objects view is cluttered
 * and right and wrong cuts hard to tell apart): the page's objects as smooth
 * tubes along the centre lines the routine measures. lines is 8-bit on the
 * skeleton's grid (the mask's width and height, zmap.length planes): 255 a
 * centre-line voxel, 1-254 a voxel of a piece of the mask the skeleton left
 * with none; zmap[j] is where grid plane j lies among the mask's planes,
 * 1-based. Built once per page, as Figure 1's tube pictures are:
 *   the label  each centre-line voxel its object's, read on the mask's plane
 *              the grid plane lies nearer, else the other; one in no object
 *              takes a neighbour's on the lines, and one with none is left
 *              out (strays)
 *   the joins  each voxel to its 26-neighbours on the lines; no pruning
 *   smoothing  every voxel with two joins or more moved half way to its
 *              neighbours' mean, three times (TUBE_SMOOTH), ends fixed
 *   the balls  one on each voxel and eight a grid voxel along each join
 *              (TUBE_STEPS), each the label of the end it lies nearer, an
 *              ellipsoid TUBE_RADIUS (1.5) pixel widths across and 1.5 x
 *              gridZ tall (gridZ a grid plane's height in scene units: 1 with
 *              z squashed by the ratio the grid was made at, that ratio at
 *              true spacing), so the tube is round on the grid it was found on
 *   as a mask  an object with no centre-line voxel, or with a voxel of a
 *              piece left with none, drawn as its surface points as THE
 *              SCENE's (tubeObjects, maskObjects, lostObjects count them)
 * Each ball's height and signal are the mask voxel nearest it. No faint mask
 * behind the tubes.
 *
 * THE SIGNAL (signal(base, region, zFirst, zLast, zScale), a nested Signal),
 * built once per row: the base's planes zFirst..zLast taken 2 x 2 in the
 * plane (each block's brightest voxel), inside the region, every block of 16
 * and over, centred as the scenes are; top, the blocks' 99.5th percentile.
 *
 * THE VIEW (view(), a nested View): a rotation (rows: screen right, screen
 * down, toward the eye), a scale (screen pixels per pixel width, fitted on
 * the first frame as turned then: to the box, below, or with none to 90% of
 * it on the signal where there is one), a pan. A turntable: turn(dx, dy), 0.5 degree a pixel dragged, spins
 * the cell about its own vertical by dx and tilts it by dy, a drag down
 * turning its top toward the eye (0 looks down on it, 90 sees it edge on);
 * it opens tilted 55 degrees. THE TILT STOPS AT 0 AND 90 (a drag one way
 * only ever turns it one way). The picture has no
 * perspective, so a flat cell turned on past either one shrinks and grows
 * back, or past 90 grows back from its underside, which reads as turning back
 * under a drag that has not changed, and past 180 it is upside down, a
 * sideways drag spinning it against the cursor. So the cell is never seen
 * from below. zoom(notches, x, y, w, h) scales by 1.15 a
 * notch about the screen point under the cursor; pan(dx, dy) moves; reset()
 * goes back. The view is kept across pages, so flipping pages compares them
 * from one angle.
 *
 * THE FRAME (render(scene, signal, w, h, colour, gain, overlay)): the signal
 * as its brightest block along each line of sight, grey: 205 x (value / top x
 * the tiles' gain)^0.8, so the brightest along a line (which a single plane
 * rarely is) stays under the overlay's colours, on background 0x141414; with overlay, over it the mask, each
 * point a square splat of max(2, ceil(scale x max(1, 0.6 zStep + 0.4)))
 * pixels, or as wide as a voxel turned across the screen, since squares set on a
 * turned grid leave gaps between them; nearest to the eye wins, lit by a light up-left of the eye
 * (ambient 0.25) and dimmed with depth, coloured by height (blue low, yellow
 * high), by object (a hue each, golden-angle steps), or by the signal. A
 * tube scene's balls go in after its points, each pixel by pixel at its own
 * depth and normal as turned (drawBalls), into the same depth buffer, lit,
 * dimmed and coloured as the points, and never under 2 px across. The
 * image is the view's own, reused frame to frame and replaced when the size
 * changes.
 *
 * THE BOX (a nested Box, built with the signal and with each scene from the
 * base's calibration; drawBox, on every frame, overlay or not): thin grey
 * edges around the stack, its whole width and height and the planes from
 * zFirst to zLast (plane centre to plane centre), so it turns, zooms and
 * moves with the cell. Being convex and around everything drawn, it needs no
 * depth buffer: the 3 edges behind (both faces turned away) go on under the
 * mask, the outline's 6 over it, and the 3 in front over it, faint. Ticks
 * with distances on one outline edge per axis, pointing out of the box:
 * x at the bottom, y on the left, z on the right (the outline edges whose
 * middles lie furthest that way on screen), none on an edge under 4 px on
 * screen (an axis seen end on). Distances from the stack's left, top and
 * first plane (the 0 of the planes' tiles), in its unit (um for microns;
 * pixels and planes when uncalibrated), the true depth even with z
 * squashed; ticks at 1, 2 or 5 x 10^n, at least 40 px apart and their
 * numbers 6 px; an edge too short for two such ticks gets its two ends,
 * numbered 0 and its length (the 0 left bare when both will not fit), so a
 * squashed z still reads. The axis's name
 * and unit along the edge, outside the numbers. With a box the first frame
 * fits the box's corners, to 80% of it, leaving room for the numbers.
 * boxTicks is the last frame's ticks, for a test.
 *
 * @CompileStatic, and no array subscripts in the per-voxel and per-point
 * loops: Groovy 4 compiles a[i] to INVOKEDYNAMIC even when static (IJM Book of Laws,
 * Performance); java.nio buffers instead. Check
 * that the per-voxel and per-point methods hold no INVOKEDYNAMIC.
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.ImageStack
import java.awt.BasicStroke
import java.awt.Color
import java.awt.Font
import java.awt.FontMetrics
import java.awt.Graphics2D
import java.awt.RenderingHints
import java.awt.geom.Line2D
import java.awt.image.BufferedImage
import java.awt.image.DataBufferInt
import java.nio.ByteBuffer
import java.nio.DoubleBuffer
import java.nio.FloatBuffer
import java.nio.IntBuffer
import java.nio.ShortBuffer

@CompileStatic
class FluoroMapRender3D {

	String toString() {
		return "FluoroMAP render 3D"
	}

	View view() {
		return new View()
	}

	// zFirst..zLast (1-based) are the planes the scene is centred on and its
	// heights run over: the same for every page of a row
	Scene scene(ImagePlus mask, ImagePlus base, int zFirst, int zLast, double zScale) {
		Scene s = new Scene()
		if (mask == null) { s.why = "no mask"; return s }
		ImageStack ms = mask.getStack()
		int w = ms.getWidth(), h = ms.getHeight(), d = ms.getSize(), plane = w * h
		if ((long) plane * d > 400000000L) { s.why = "the selection is too large to draw"; return s }
		int n = plane * d
		int bits = mask.getBitDepth()
		if (bits != 8 && bits != 16) { s.why = "the mask is not 8- or 16-bit"; return s }
		// Occupancy (0/1) and, for a label mask, the labels
		byte[] occ = new byte[n]
		int[] lab = new int[n]
		ByteBuffer ob = ByteBuffer.wrap(occ)
		IntBuffer lb = IntBuffer.wrap(lab)
		boolean labelled = bits == 16
		for (int z = 0; z < d; z++) {
			if (labelled) copyLabels(ShortBuffer.wrap((short[]) ms.getPixels(z + 1)), ob, lb, z * plane, plane)
			else copyMask(ByteBuffer.wrap((byte[]) ms.getPixels(z + 1)), ob, z * plane, plane)
		}
		if (!labelled) s.objects = labelAll(ob, lb, IntBuffer.wrap(new int[n]), w, h, d)
		else s.objects = maxLabel(lb, n)
		// The base's 8-bit planes, flat
		byte[] sig = new byte[n]
		if (base != null && base.getBitDepth() == 8 && base.getWidth() == w && base.getHeight() == h && base.getStackSize() == d) {
			ImageStack bs = base.getStack()
			for (int z = 0; z < d; z++) System.arraycopy((byte[]) bs.getPixels(z + 1), 0, sig, z * plane, plane)
		}
		double zs = (zScale > 0) ? zScale : 1.0d
		int a = Math.max(1, Math.min(d, zFirst)), b = Math.max(a, Math.min(d, zLast))
		s.cx = (w - 1) / 2.0d
		s.cy = (h - 1) / 2.0d
		s.cz = ((a - 1) + (b - 1)) / 2.0d
		s.zStep = zs
		s.zLo = a - 1
		s.zSpan = Math.max(1, b - a)
		s.box = boxOf((base != null) ? base : mask, w, h, a, b, zs)
		int count = surfaceCount(ob, lb, null, w, h, d)
		s.n = count
		if (count == 0) { s.why = "this page's mask is empty"; return s }
		s.x = FloatBuffer.allocate(count); s.y = FloatBuffer.allocate(count); s.z = FloatBuffer.allocate(count)
		s.nx = FloatBuffer.allocate(count); s.ny = FloatBuffer.allocate(count); s.nz = FloatBuffer.allocate(count)
		s.height = FloatBuffer.allocate(count); s.signal = FloatBuffer.allocate(count); s.obj = IntBuffer.allocate(count)
		s.radius = surfaceFill(ob, lb, ByteBuffer.wrap(sig), null, w, h, d, s)
		return s
	}

	// THE NETWORK VIEW's scene (the header, THE TUBES): the page's objects as
	// tubes along its centre lines. lines is 8-bit on the skeleton's grid, the
	// mask's width and height and zmap.length planes: 255 a centre-line voxel,
	// 1-254 a voxel of a piece of the mask left with none; zmap[j] is where
	// grid plane j lies among the mask's planes, 1-based. gridZ is a grid
	// voxel's height in scene units, so a tube is TUBE_RADIUS across and
	// TUBE_RADIUS x gridZ tall
	static final double TUBE_RADIUS = 1.5d
	static final int TUBE_SMOOTH = 3
	static final int TUBE_STEPS = 8
	Scene tubes(ImagePlus mask, ImagePlus lines, ImagePlus base, int zFirst, int zLast, double zScale, double[] zmap, double gridZ) {
		Scene s = new Scene()
		if (mask == null) { s.why = "no mask"; return s }
		ImageStack ms = mask.getStack()
		int w = ms.getWidth(), h = ms.getHeight(), d = ms.getSize(), plane = w * h
		if (lines == null || lines.getBitDepth() != 8 || lines.getWidth() != w || lines.getHeight() != h) { s.why = "no center lines"; return s }
		ImageStack ls = lines.getStack()
		int nj = ls.getSize()
		if (zmap == null || zmap.length != nj) { s.why = "the center lines' planes are not placed"; return s }
		if ((long) plane * Math.max(d, nj) > 400000000L) { s.why = "the selection is too large to draw"; return s }
		int n = plane * d, ng = plane * nj
		int bits = mask.getBitDepth()
		if (bits != 8 && bits != 16) { s.why = "the mask is not 8- or 16-bit"; return s }
		byte[] occ = new byte[n]
		int[] lab = new int[n]
		ByteBuffer ob = ByteBuffer.wrap(occ)
		IntBuffer lb = IntBuffer.wrap(lab)
		boolean labelled = bits == 16
		for (int z = 0; z < d; z++) {
			if (labelled) copyLabels(ShortBuffer.wrap((short[]) ms.getPixels(z + 1)), ob, lb, z * plane, plane)
			else copyMask(ByteBuffer.wrap((byte[]) ms.getPixels(z + 1)), ob, z * plane, plane)
		}
		if (!labelled) s.objects = labelAll(ob, lb, IntBuffer.wrap(new int[n]), w, h, d)
		else s.objects = maxLabel(lb, n)
		byte[] sig = new byte[n]
		if (base != null && base.getBitDepth() == 8 && base.getWidth() == w && base.getHeight() == h && base.getStackSize() == d) {
			ImageStack bs = base.getStack()
			for (int z = 0; z < d; z++) System.arraycopy((byte[]) bs.getPixels(z + 1), 0, sig, z * plane, plane)
		}
		ByteBuffer sb = ByteBuffer.wrap(sig)
		double zs = (zScale > 0) ? zScale : 1.0d
		int a = Math.max(1, Math.min(d, zFirst)), b = Math.max(a, Math.min(d, zLast))
		s.cx = (w - 1) / 2.0d
		s.cy = (h - 1) / 2.0d
		s.cz = ((a - 1) + (b - 1)) / 2.0d
		s.zStep = zs
		s.zLo = a - 1
		s.zSpan = Math.max(1, b - a)
		s.box = boxOf((base != null) ? base : mask, w, h, a, b, zs)
		s.rx = TUBE_RADIUS
		s.rz = TUBE_RADIUS * ((gridZ > 0) ? gridZ : 1.0d)
		// The grid's planes: each one's place, and the mask's plane it lies
		// nearer and the other, 0-based, as Mitochondrial morphology 3D's Per
		// object reads them (Mt3WriteObjects)
		byte[] lin = new byte[ng]
		for (int j = 0; j < nj; j++) System.arraycopy((byte[]) ls.getPixels(j + 1), 0, lin, j * plane, plane)
		ByteBuffer gb = ByteBuffer.wrap(lin)
		DoubleBuffer zm = DoubleBuffer.wrap(zmap)
		IntBuffer near = IntBuffer.allocate(nj), other = IntBuffer.allocate(nj)
		planesOf(zm, nj, d, near, other)
		// The centre-line voxels, in raster order, each its object's label
		int nv = countValue(gb, ng, 255)
		IntBuffer idx = IntBuffer.allocate(Math.max(1, nv)), vl = IntBuffer.allocate(Math.max(1, nv))
		linesFill(gb, ng, idx)
		lineLabels(idx, nv, lb, near, other, plane, s.objects, vl)
		// Flags per object: 1 a centre-line voxel, 2 a voxel in a piece left
		// with no centre line, 4 a voxel at all
		ByteBuffer flag = ByteBuffer.allocate(s.objects + 1)
		present(lb, n, flag)
		lostFlags(gb, ng, lb, near, other, plane, s.objects, flag)
		// The joins: each voxel to its 26-neighbours on the lines, once
		IntBuffer ja = IntBuffer.allocate(Math.max(1, 13 * nv)), jb = IntBuffer.allocate(Math.max(1, 13 * nv))
		int nJ = joinsFill(idx, nv, w, h, nj, ja, jb)
		// A voxel in no object takes a neighbour's on the lines; one with
		// none is left out with its joins
		s.strays = adoptLabels(ja, jb, nJ, vl, nv)
		lineFlags(vl, nv, flag)
		// Drawn as tubes: an object with a centre-line voxel and no piece left
		// with none; every other object present is drawn as its mask
		ByteBuffer tube = ByteBuffer.allocate(s.objects + 1), asMask = ByteBuffer.allocate(s.objects + 1)
		objectKinds(flag, s.objects, tube, asMask, s)
		// The positions on the grid, smoothed: each voxel with two neighbours
		// or more moved half way to their mean, TUBE_SMOOTH times
		DoubleBuffer px = DoubleBuffer.allocate(Math.max(1, nv)), py = DoubleBuffer.allocate(Math.max(1, nv)), pg = DoubleBuffer.allocate(Math.max(1, nv))
		gridPositions(idx, nv, w, plane, px, py, pg)
		IntBuffer use = IntBuffer.allocate(Math.max(1, nJ))
		int nU = keptJoins(ja, jb, nJ, vl, tube, use)
		smoothLines(ja, jb, use, nU, nv, px, py, pg, TUBE_SMOOTH)
		// The balls: one on each voxel drawn and TUBE_STEPS a voxel along each
		// join, each the label of the voxel it lies nearer
		int nb = ballCount(ja, jb, use, nU, vl, tube, nv, px, py, pg)
		s.lines = countDrawn(vl, tube, nv)
		s.joins = nU
		s.nb = nb
		double far = 1
		if (nb > 0) {
			s.bx = FloatBuffer.allocate(nb); s.by = FloatBuffer.allocate(nb); s.bz = FloatBuffer.allocate(nb)
			s.bheight = FloatBuffer.allocate(nb); s.bsignal = FloatBuffer.allocate(nb); s.bobj = IntBuffer.allocate(nb)
			far = ballFill(ja, jb, use, nU, vl, tube, nv, px, py, pg, zm, nj, sb, w, h, d, s)
		}
		// Every other object as its mask's surface points, as the object view
		int count = surfaceCount(ob, lb, asMask, w, h, d)
		s.n = count
		if (count > 0) {
			s.x = FloatBuffer.allocate(count); s.y = FloatBuffer.allocate(count); s.z = FloatBuffer.allocate(count)
			s.nx = FloatBuffer.allocate(count); s.ny = FloatBuffer.allocate(count); s.nz = FloatBuffer.allocate(count)
			s.height = FloatBuffer.allocate(count); s.signal = FloatBuffer.allocate(count); s.obj = IntBuffer.allocate(count)
			far = Math.max(far, surfaceFill(ob, lb, sb, asMask, w, h, d, s))
		}
		s.radius = far
		s.hue = hues(s.objects)
		if (count == 0 && nb == 0) s.why = "this page's mask is empty"
		return s
	}

	// Each grid plane's place (1-based) to the mask's plane it lies nearer
	// and the other, 0-based and within the stack
	static void planesOf(DoubleBuffer zm, int nj, int d, IntBuffer near, IntBuffer other) {
		for (int j = 0; j < nj; j++) {
			double mv = zm.get(j)
			int mf = (int) Math.floor(mv)
			int ma = (mv - mf < 0.5d) ? mf : mf + 1
			int mb = (ma == mf) ? mf + 1 : mf
			ma = Math.max(1, Math.min(d, ma))
			mb = Math.max(1, Math.min(d, mb))
			near.put(j, ma - 1)
			other.put(j, mb - 1)
		}
	}

	// Grid voxel p of plane j's object: the nearer plane's label, else the
	// other's, else 0
	static int labelAt(IntBuffer lab, IntBuffer near, IntBuffer other, int plane, int objects, int j, int p) {
		int v = lab.get(near.get(j) * plane + p)
		if (v < 1 || v > objects) v = lab.get(other.get(j) * plane + p)
		return (v >= 1 && v <= objects) ? v : 0
	}

	static int countValue(ByteBuffer v, int n, int value) {
		int c = 0
		for (int i = 0; i < n; i++) if ((v.get(i) & 0xff) == value) c++
		return c
	}

	static void linesFill(ByteBuffer g, int n, IntBuffer idx) {
		int k = 0
		for (int i = 0; i < n; i++) if ((g.get(i) & 0xff) == 255) idx.put(k++, i)
	}

	static void lineLabels(IntBuffer idx, int nv, IntBuffer lab, IntBuffer near, IntBuffer other, int plane, int objects, IntBuffer vl) {
		for (int i = 0; i < nv; i++) {
			int q = idx.get(i)
			int j = q.intdiv(plane)
			vl.put(i, labelAt(lab, near, other, plane, objects, j, q - j * plane))
		}
	}

	// Flag 4 on every object the mask holds
	static void present(IntBuffer lab, int n, ByteBuffer flag) {
		for (int i = 0; i < n; i++) {
			int l = lab.get(i)
			if (l > 0) flag.put(l, (byte) (flag.get(l) | 4))
		}
	}

	// Flag 1 on the objects the centre-line voxels lie in
	static void lineFlags(IntBuffer vl, int nv, ByteBuffer flag) {
		for (int i = 0; i < nv; i++) {
			int l = vl.get(i)
			if (l > 0) flag.put(l, (byte) (flag.get(l) | 1))
		}
	}

	// Flag 2 on the objects a piece left with no centre line lies in
	static void lostFlags(ByteBuffer g, int n, IntBuffer lab, IntBuffer near, IntBuffer other, int plane, int objects, ByteBuffer flag) {
		for (int i = 0; i < n; i++) {
			int v = g.get(i) & 0xff
			if (v == 0 || v == 255) continue
			int j = i.intdiv(plane)
			int l = labelAt(lab, near, other, plane, objects, j, i - j * plane)
			if (l > 0) flag.put(l, (byte) (flag.get(l) | 2))
		}
	}

	// The index of key among idx's first nv (ascending), or -1
	static int find(IntBuffer idx, int nv, int key) {
		int lo = 0, hi = nv - 1
		while (lo <= hi) {
			int mid = (lo + hi) >>> 1
			int v = idx.get(mid)
			if (v < key) lo = mid + 1
			else if (v > key) hi = mid - 1
			else return mid
		}
		return -1
	}

	// Each voxel joined to each 26-neighbour after it in raster order (z, y,
	// x), so every pair once; the number of joins
	static int joinsFill(IntBuffer idx, int nv, int w, int h, int nj, IntBuffer ja, IntBuffer jb) {
		int plane = w * h, k = 0
		for (int i = 0; i < nv; i++) {
			int q = idx.get(i)
			int z = q.intdiv(plane), r = q - z * plane, y = r.intdiv(w), x = r - y * w
			for (int dz = 0; dz <= 1; dz++) {
				int zz = z + dz
				if (zz >= nj) continue
				for (int dy = -1; dy <= 1; dy++) {
					int yy = y + dy
					if (yy < 0 || yy >= h) continue
					if (dz == 0 && dy < 0) continue
					for (int dx = -1; dx <= 1; dx++) {
						int xx = x + dx
						if (xx < 0 || xx >= w) continue
						if (dz == 0 && dy == 0 && dx <= 0) continue
						int t = find(idx, nv, zz * plane + yy * w + xx)
						if (t < 0) continue
						ja.put(k, i)
						jb.put(k, t)
						k++
					}
				}
			}
		}
		return k
	}

	// Voxels in no object take a joined neighbour's label until none changes;
	// the number left with none
	static int adoptLabels(IntBuffer ja, IntBuffer jb, int nJ, IntBuffer vl, int nv) {
		boolean changed = true
		while (changed) {
			changed = false
			for (int k = 0; k < nJ; k++) {
				int a = ja.get(k), b = jb.get(k)
				int la = vl.get(a), lbv = vl.get(b)
				if (la == 0 && lbv > 0) { vl.put(a, lbv); changed = true }
				else if (lbv == 0 && la > 0) { vl.put(b, la); changed = true }
			}
		}
		int left = 0
		for (int i = 0; i < nv; i++) if (vl.get(i) == 0) left++
		return left
	}

	// From the flags: tube 1 for objects drawn as tubes, asMask 1 for the
	// rest present; how many of each, and as masks for a piece left with
	// none, into s
	static void objectKinds(ByteBuffer flag, int objects, ByteBuffer tube, ByteBuffer asMask, Scene s) {
		int nt = 0, nm = 0, nl = 0
		for (int l = 1; l <= objects; l++) {
			int f = flag.get(l)
			if ((f & 4) == 0) continue
			if ((f & 1) != 0 && (f & 2) == 0) { tube.put(l, (byte) 1); nt++ }
			else {
				asMask.put(l, (byte) 1)
				nm++
				if ((f & 2) != 0) nl++
			}
		}
		s.tubeObjects = nt
		s.maskObjects = nm
		s.lostObjects = nl
	}

	static void gridPositions(IntBuffer idx, int nv, int w, int plane, DoubleBuffer px, DoubleBuffer py, DoubleBuffer pg) {
		for (int i = 0; i < nv; i++) {
			int q = idx.get(i)
			int z = q.intdiv(plane), r = q - z * plane, y = r.intdiv(w), x = r - y * w
			px.put(i, x); py.put(i, y); pg.put(i, z)
		}
	}

	// The joins both of whose voxels are drawn as tubes, into use; how many
	static int keptJoins(IntBuffer ja, IntBuffer jb, int nJ, IntBuffer vl, ByteBuffer tube, IntBuffer use) {
		int k = 0
		for (int i = 0; i < nJ; i++) {
			int la = vl.get(ja.get(i)), lbv = vl.get(jb.get(i))
			if (la == 0 || lbv == 0) continue
			if (tube.get(la) == (byte) 0 || tube.get(lbv) == (byte) 0) continue
			use.put(k++, i)
		}
		return k
	}

	static int countDrawn(IntBuffer vl, ByteBuffer tube, int nv) {
		int c = 0
		for (int i = 0; i < nv; i++) {
			int l = vl.get(i)
			if (l > 0 && tube.get(l) != (byte) 0) c++
		}
		return c
	}

	// rounds times, every voxel with two joins or more moved half way to the
	// mean of its joined neighbours (their places before the round); ends and
	// lone voxels stay
	static void smoothLines(IntBuffer ja, IntBuffer jb, IntBuffer use, int nU, int nv, DoubleBuffer px, DoubleBuffer py, DoubleBuffer pg, int rounds) {
		IntBuffer deg = IntBuffer.allocate(Math.max(1, nv))
		DoubleBuffer sx = DoubleBuffer.allocate(Math.max(1, nv)), sy = DoubleBuffer.allocate(Math.max(1, nv)), sg = DoubleBuffer.allocate(Math.max(1, nv))
		for (int k = 0; k < nU; k++) {
			int u = use.get(k)
			int a = ja.get(u), b = jb.get(u)
			deg.put(a, deg.get(a) + 1)
			deg.put(b, deg.get(b) + 1)
		}
		for (int round = 0; round < rounds; round++) {
			for (int i = 0; i < nv; i++) { sx.put(i, 0d); sy.put(i, 0d); sg.put(i, 0d) }
			for (int k = 0; k < nU; k++) {
				int u = use.get(k)
				int a = ja.get(u), b = jb.get(u)
				sx.put(a, sx.get(a) + px.get(b)); sy.put(a, sy.get(a) + py.get(b)); sg.put(a, sg.get(a) + pg.get(b))
				sx.put(b, sx.get(b) + px.get(a)); sy.put(b, sy.get(b) + py.get(a)); sg.put(b, sg.get(b) + pg.get(a))
			}
			for (int i = 0; i < nv; i++) {
				int dg = deg.get(i)
				if (dg < 2) continue
				px.put(i, 0.5d * px.get(i) + 0.5d * sx.get(i) / dg)
				py.put(i, 0.5d * py.get(i) + 0.5d * sy.get(i) / dg)
				pg.put(i, 0.5d * pg.get(i) + 0.5d * sg.get(i) / dg)
			}
		}
	}

	// A join's steps: TUBE_STEPS a grid voxel of its length, 2 at least
	static int stepsOf(DoubleBuffer px, DoubleBuffer py, DoubleBuffer pg, int a, int b) {
		double dx = px.get(b) - px.get(a), dy = py.get(b) - py.get(a), dg = pg.get(b) - pg.get(a)
		return Math.max(2, (int) Math.ceil(Math.sqrt(dx * dx + dy * dy + dg * dg) * TUBE_STEPS))
	}

	static int ballCount(IntBuffer ja, IntBuffer jb, IntBuffer use, int nU, IntBuffer vl, ByteBuffer tube, int nv, DoubleBuffer px, DoubleBuffer py, DoubleBuffer pg) {
		int c = countDrawn(vl, tube, nv)
		for (int k = 0; k < nU; k++) {
			int u = use.get(k)
			c += stepsOf(px, py, pg, ja.get(u), jb.get(u)) - 1
		}
		return c
	}

	// Grid plane g (fractional) to its place among the mask's planes, 0-based,
	// linear between the grid planes' places
	static double planeAt(DoubleBuffer zm, int nj, double g) {
		if (nj == 1) return zm.get(0) - 1d
		double gg = Math.max(0d, Math.min(nj - 1d, g))
		int j0 = Math.min(nj - 2, (int) Math.floor(gg))
		double t = gg - j0
		return zm.get(j0) + t * (zm.get(j0 + 1) - zm.get(j0)) - 1d
	}

	// One ball at grid place (x, y, g) into s at i; its distance from the centre
	static double ballPut(Scene s, int i, double x, double y, double g, int label, DoubleBuffer zm, int nj, ByteBuffer sig, int w, int h, int d) {
		double zp = planeAt(zm, nj, g)
		double bx = x - s.cx, by = y - s.cy, bz = (zp - s.cz) * s.zStep
		s.bx.put(i, (float) bx); s.by.put(i, (float) by); s.bz.put(i, (float) bz)
		s.bheight.put(i, (float) Math.max(0d, Math.min(1d, (zp - s.zLo) / s.zSpan)))
		int vx = Math.max(0, Math.min(w - 1, (int) Math.round(x)))
		int vy = Math.max(0, Math.min(h - 1, (int) Math.round(y)))
		int vz = Math.max(0, Math.min(d - 1, (int) Math.round(zp)))
		s.bsignal.put(i, (float) ((sig.get((vz * h + vy) * w + vx) & 0xff) / 255.0d))
		s.bobj.put(i, label)
		return Math.sqrt(bx * bx + by * by + bz * bz)
	}

	// The balls into s: one on each voxel drawn, then along each join;
	// returns the farthest one's distance from the centre
	static double ballFill(IntBuffer ja, IntBuffer jb, IntBuffer use, int nU, IntBuffer vl, ByteBuffer tube, int nv,
			DoubleBuffer px, DoubleBuffer py, DoubleBuffer pg, DoubleBuffer zm, int nj, ByteBuffer sig, int w, int h, int d, Scene s) {
		int i = 0
		double far = 1
		for (int v = 0; v < nv; v++) {
			int l = vl.get(v)
			if (l == 0 || tube.get(l) == (byte) 0) continue
			far = Math.max(far, ballPut(s, i++, px.get(v), py.get(v), pg.get(v), l, zm, nj, sig, w, h, d))
		}
		for (int k = 0; k < nU; k++) {
			int u = use.get(k)
			int a = ja.get(u), b = jb.get(u)
			int steps = stepsOf(px, py, pg, a, b)
			int la = vl.get(a), lbv = vl.get(b)
			for (int t = 1; t < steps; t++) {
				double f = t / (double) steps
				double x = px.get(a) + f * (px.get(b) - px.get(a))
				double y = py.get(a) + f * (py.get(b) - py.get(a))
				double g = pg.get(a) + f * (pg.get(b) - pg.get(a))
				far = Math.max(far, ballPut(s, i++, x, y, g, (f <= 0.5d) ? la : lbv, zm, nj, sig, w, h, d))
			}
		}
		return far
	}

	// Each object's colour by object (a hue each, golden-angle steps), as the
	// points take theirs
	static IntBuffer hues(int objects) {
		IntBuffer t = IntBuffer.allocate(objects + 1)
		for (int id = 0; id <= objects; id++) {
			double hu = id * 0.6180339887d
			t.put(id, java.awt.Color.HSBtoRGB((float) (hu - Math.floor(hu)), 0.55f, 0.95f))
		}
		return t
	}

	// The cell's signal for the view's grey layer: the base's 8-bit planes
	// zFirst..zLast, taken 2 x 2 in the plane (each block's brightest voxel, at
	// the block's centre), inside the region (an 8-bit plane, 255 inside; all
	// of it with no region), every block of SIGNAL_FLOOR and over. Centred as
	// scene centres a page, so the two lie on each other
	static final int SIGNAL_FLOOR = 16
	Signal signal(ImagePlus base, ImagePlus region, int zFirst, int zLast, double zScale) {
		Signal g = new Signal()
		if (base == null || base.getBitDepth() != 8) return g
		ImageStack bs = base.getStack()
		int w = bs.getWidth(), h = bs.getHeight(), d = bs.getSize(), plane = w * h
		byte[] reg = new byte[plane]
		ByteBuffer rb = ByteBuffer.wrap(reg)
		if (region != null && region.getBitDepth() == 8 && region.getWidth() == w && region.getHeight() == h)
			System.arraycopy((byte[]) region.getStack().getPixels(1), 0, reg, 0, plane)
		else Arrays.fill(reg, (byte) 1)
		double zs = (zScale > 0) ? zScale : 1.0d
		int a = Math.max(1, Math.min(d, zFirst)), b = Math.max(a, Math.min(d, zLast))
		g.cx = (w - 1) / 2.0d
		g.cy = (h - 1) / 2.0d
		g.cz = ((a - 1) + (b - 1)) / 2.0d
		g.zStep = zs
		g.box = boxOf(base, w, h, a, b, zs)
		int bw = (w + 1).intdiv(2), bh = (h + 1).intdiv(2), nb = bw * bh * (b - a + 1)
		byte[] val = new byte[nb]
		ByteBuffer vb = ByteBuffer.wrap(val)
		for (int z = a - 1; z <= b - 1; z++)
			blocks(ByteBuffer.wrap((byte[]) bs.getPixels(z + 1)), rb, vb, w, h, bw, bh, (z - (a - 1)) * bw * bh)
		int count = countAtLeast(vb, nb, SIGNAL_FLOOR)
		g.n = count
		if (count == 0) return g
		int[] hist = new int[256]
		histogram(vb, nb, IntBuffer.wrap(hist))
		g.top = Math.max(SIGNAL_FLOOR + 1, percentileOf(hist, count, 0.995d, SIGNAL_FLOOR)) / 255.0d
		g.x = FloatBuffer.allocate(count); g.y = FloatBuffer.allocate(count); g.z = FloatBuffer.allocate(count)
		g.value = FloatBuffer.allocate(count)
		g.radius = signalFill(vb, bw, bh, b - a + 1, a - 1, g)
		return g
	}

	// Each 2 x 2 block's brightest voxel inside the region, into out at off
	static void blocks(ByteBuffer src, ByteBuffer reg, ByteBuffer out, int w, int h, int bw, int bh, int off) {
		for (int by = 0; by < bh; by++) for (int bx = 0; bx < bw; bx++) {
			int m = 0
			for (int dy = 0; dy < 2; dy++) for (int dx = 0; dx < 2; dx++) {
				int x = 2 * bx + dx, y = 2 * by + dy
				if (x >= w || y >= h) continue
				int p = y * w + x
				if (reg.get(p) == (byte) 0) continue
				m = Math.max(m, src.get(p) & 0xff)
			}
			out.put(off + by * bw + bx, (byte) m)
		}
	}

	static void histogram(ByteBuffer v, int n, IntBuffer hist) {
		for (int i = 0; i < n; i++) {
			int b = v.get(i) & 0xff
			hist.put(b, hist.get(b) + 1)
		}
	}

	// The level under which share q of the blocks of floor and over lie
	static int percentileOf(int[] hist, int count, double q, int floor) {
		IntBuffer hb = IntBuffer.wrap(hist)
		long want = (long) Math.ceil(q * count), seen = 0
		for (int b = floor; b < 256; b++) {
			seen += hb.get(b)
			if (seen >= want) return b
		}
		return 255
	}

	static int countAtLeast(ByteBuffer v, int n, int floor) {
		int c = 0
		for (int i = 0; i < n; i++) if ((v.get(i) & 0xff) >= floor) c++
		return c
	}

	static double signalFill(ByteBuffer v, int bw, int bh, int nz, int z0, Signal g) {
		int i = 0
		double far = 1
		for (int z = 0; z < nz; z++) for (int by = 0; by < bh; by++) for (int bx = 0; bx < bw; bx++) {
			int val = v.get((z * bh + by) * bw + bx) & 0xff
			if (val < SIGNAL_FLOOR) continue
			double px = 2 * bx + 0.5d - g.cx, py = 2 * by + 0.5d - g.cy, pz = (z + z0 - g.cz) * g.zStep
			g.x.put(i, (float) px); g.y.put(i, (float) py); g.z.put(i, (float) pz)
			g.value.put(i, (float) (val / 255.0d))
			double r = Math.sqrt(px * px + py * py + pz * pz)
			if (r > far) far = r
			i++
		}
		return far
	}

	static void copyMask(ByteBuffer src, ByteBuffer occ, int off, int plane) {
		for (int i = 0; i < plane; i++) occ.put(off + i, (byte) ((src.get(i) != (byte) 0) ? 1 : 0))
	}

	static void copyLabels(ShortBuffer src, ByteBuffer occ, IntBuffer lab, int off, int plane) {
		for (int i = 0; i < plane; i++) {
			int v = src.get(i) & 0xffff
			occ.put(off + i, (byte) ((v > 0) ? 1 : 0))
			lab.put(off + i, v)
		}
	}

	static int maxLabel(IntBuffer lab, int n) {
		int m = 0
		for (int i = 0; i < n; i++) m = Math.max(m, lab.get(i))
		return m
	}

	// 26-connected objects of the occupancy, numbered from 1 in raster order
	static int labelAll(ByteBuffer occ, IntBuffer lab, IntBuffer queue, int w, int h, int d) {
		int n = w * h * d, next = 0
		for (int i = 0; i < n; i++) {
			if (occ.get(i) == (byte) 0 || lab.get(i) != 0) continue
			next++
			flood26(occ, lab, queue, w, h, d, i, next)
		}
		return next
	}

	static void flood26(ByteBuffer occ, IntBuffer lab, IntBuffer queue, int w, int h, int d, int seed, int id) {
		int plane = w * h, head = 0, tail = 0
		lab.put(seed, id)
		queue.put(tail++, seed)
		while (head < tail) {
			int p = queue.get(head++)
			int z = p.intdiv(plane), r = p - z * plane, y = r.intdiv(w), x = r - y * w
			for (int dz = -1; dz <= 1; dz++) {
				int zz = z + dz
				if (zz < 0 || zz >= d) continue
				for (int dy = -1; dy <= 1; dy++) {
					int yy = y + dy
					if (yy < 0 || yy >= h) continue
					for (int dx = -1; dx <= 1; dx++) {
						int xx = x + dx
						if (xx < 0 || xx >= w) continue
						int q = zz * plane + yy * w + xx
						if (occ.get(q) == (byte) 0 || lab.get(q) != 0) continue
						lab.put(q, id)
						queue.put(tail++, q)
					}
				}
			}
		}
	}

	static boolean inMask(ByteBuffer occ, int w, int h, int d, int x, int y, int z) {
		if (x < 0 || y < 0 || z < 0 || x >= w || y >= h || z >= d) return false
		return occ.get((z * h + y) * w + x) != (byte) 0
	}

	static boolean onSurface(ByteBuffer occ, int w, int h, int d, int x, int y, int z) {
		return !inMask(occ, w, h, d, x - 1, y, z) || !inMask(occ, w, h, d, x + 1, y, z)
			|| !inMask(occ, w, h, d, x, y - 1, z) || !inMask(occ, w, h, d, x, y + 1, z)
			|| !inMask(occ, w, h, d, x, y, z - 1) || !inMask(occ, w, h, d, x, y, z + 1)
	}

	// The surface voxels, of the objects keep marks (indexed by label; null
	// for all)
	static int surfaceCount(ByteBuffer occ, IntBuffer lab, ByteBuffer keep, int w, int h, int d) {
		int c = 0
		for (int z = 0; z < d; z++) for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
			int p = (z * h + y) * w + x
			if (occ.get(p) == (byte) 0) continue
			if (keep != null && keep.get(lab.get(p)) == (byte) 0) continue
			if (onSurface(occ, w, h, d, x, y, z)) c++
		}
		return c
	}

	// The points into s, of the objects keep marks (null for all); returns
	// the farthest point's distance from the centre
	static double surfaceFill(ByteBuffer occ, IntBuffer lab, ByteBuffer sig, ByteBuffer keep, int w, int h, int d, Scene s) {
		int i = 0
		double far = 1, zs = s.zStep
		for (int z = 0; z < d; z++) for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
			int p = (z * h + y) * w + x
			if (occ.get(p) == (byte) 0) continue
			if (keep != null && keep.get(lab.get(p)) == (byte) 0) continue
			if (!onSurface(occ, w, h, d, x, y, z)) continue
			double gx = 0, gy = 0, gz = 0
			for (int dz = -1; dz <= 1; dz++) for (int dy = -1; dy <= 1; dy++) for (int dx = -1; dx <= 1; dx++) {
				if (inMask(occ, w, h, d, x + dx, y + dy, z + dz)) { gx -= dx; gy -= dy; gz -= dz }
			}
			gz = gz / zs
			double gl = Math.sqrt(gx * gx + gy * gy + gz * gz)
			if (gl == 0) { gz = 1; gl = 1 }
			double px = x - s.cx, py = y - s.cy, pz = (z - s.cz) * zs
			s.x.put(i, (float) px); s.y.put(i, (float) py); s.z.put(i, (float) pz)
			s.nx.put(i, (float) (gx / gl)); s.ny.put(i, (float) (gy / gl)); s.nz.put(i, (float) (gz / gl))
			s.height.put(i, (float) Math.max(0d, Math.min(1d, (z - s.zLo) / (double) s.zSpan)))
			s.signal.put(i, (float) ((sig.get(p) & 0xff) / 255.0d))
			s.obj.put(i, lab.get(p))
			double r = Math.sqrt(px * px + py * py + pz * pz)
			if (r > far) far = r
			i++
		}
		return far
	}

	// The box around a w x h stack's planes a..b (1-based), z drawn zs pixel
	// widths a plane, in imp's calibration
	static Box boxOf(ImagePlus imp, int w, int h, int a, int b, double zs) {
		Box x = new Box()
		x.hx = w / 2.0d
		x.hy = h / 2.0d
		x.z1 = (b - a) / 2.0d * zs
		x.z0 = -x.z1
		ij.measure.Calibration cal = imp.getCalibration()
		String u = cal.getUnit()
		String low = (u == null) ? "" : u.toLowerCase()
		boolean scaled = cal.scaled() && cal.pixelWidth > 0 && cal.pixelHeight > 0 && low != "pixel" && low != "pixels" && low != ""
		if (scaled) {
			x.unitX = cal.pixelWidth
			x.unitY = cal.pixelHeight
			String micro = String.valueOf((char) 0xB5) + "m"
			x.unit = (low == "micron" || low == "microns" || low == "um" || low == micro) ? "um" : u
		}
		if (scaled && cal.pixelDepth > 0) {
			x.unitZ = cal.pixelDepth / zs
			x.zUnit = x.unit
		} else x.unitZ = 1.0d / zs
		return x
	}

	// Scene coordinates: x from -hx to hx, y from -hy to hy, z from z0 to z1;
	// unitX, unitY and unitZ the distance a scene unit is along each
	static class Box {
		double hx = 0, hy = 0, z0 = 0, z1 = 0
		double unitX = 1, unitY = 1, unitZ = 1
		String unit = "pixels", zUnit = "planes"

		String toString() {
			return "box " + (2 * hx * unitX) + " x " + (2 * hy * unitY) + " " + unit + ", " + ((z1 - z0) * unitZ) + " " + zUnit
		}
	}

	static class Scene {
		int n = 0
		int objects = 0
		String why = ""
		double cx, cy, cz, zStep = 1, zLo = 0, zSpan = 1, radius = 1
		Box box = null
		FloatBuffer x, y, z, nx, ny, nz, height, signal
		IntBuffer obj
		// The network view's (tubes()): nb balls, rx across and rz tall in
		// scene units, each its object, height and signal; hue, each object's
		// colour by object
		int nb = 0
		double rx = 0, rz = 0
		FloatBuffer bx, by, bz, bheight, bsignal
		IntBuffer bobj
		IntBuffer hue = null
		// What tubes() drew, for a test: the centre-line voxels drawn, those
		// in no object and with no neighbour in one (left out), the joins
		// drawn, the objects drawn as tubes, as their mask, and as their mask
		// for a piece left with no centre line
		int lines = 0, strays = 0, joins = 0, tubeObjects = 0, maskObjects = 0, lostObjects = 0

		String toString() {
			if (why != "") return why
			if (nb == 0) return n + " surface points, " + objects + " objects"
			return nb + " balls on " + lines + " center-line voxels (" + tubeObjects + " objects), " + n + " surface points (" + maskObjects + " objects)"
		}
	}

	static class Signal {
		int n = 0
		double cx, cy, cz, zStep = 1, radius = 1, top = 1
		Box box = null
		FloatBuffer x, y, z, value

		String toString() {
			return n + " signal blocks"
		}
	}

	static class View {
		static final double TILT = 55.0d
		// The tilt's two stops: looking down on the cell, and edge on
		static final double TILT_TOP = 0.0d
		static final double TILT_EDGE = 90.0d
		static final double DEG_PER_PX = 0.5d
		static final double NOTCH = 1.15d
		static final int BG = 0x141414

		double r00, r01, r02, r10, r11, r12, r20, r21, r22
		double scale = -1
		double panX = 0, panY = 0
		BufferedImage img = null
		float[] zbuf = new float[0]

		View() {
			reset()
		}

		String toString() {
			return "FluoroMAP 3D view"
		}

		// A turntable: az about the cell's own vertical (its z), then el tilts
		// it toward the eye about the screen's horizontal; el 0 looks down on
		// the cell, 90 sees it edge on, and a drag keeps it between them (turn)
		double az = 0, el = TILT

		// The opening view: tilted, the top of the cell (high planes) toward the eye
		void reset() {
			az = 0
			el = TILT
			rotation()
			scale = -1
			panX = 0
			panY = 0
		}

		// A drag: dx spins the cell about its vertical (the near side follows the
		// cursor); dy tilts it, a drag down turning its top toward the eye (toward
		// the view from above), as if pulling its near edge;
		// 0.5 degree a pixel. The tilt stops at 0 (from above) and 90 (edge on),
		// so a drag one way only ever turns the cell one way (the header, THE VIEW)
		void turn(double dx, double dy) {
			az -= dx * DEG_PER_PX
			el -= dy * DEG_PER_PX
			az = az - 360d * Math.floor(az / 360d)
			el = Math.max(TILT_TOP, Math.min(TILT_EDGE, el))
			rotation()
		}

		// The rows from az and el: Rx(el) times Rz(az)
		void rotation() {
			double a = Math.toRadians(az), ca = Math.cos(a), sa = Math.sin(a)
			double e = Math.toRadians(el), ce = Math.cos(e), se = Math.sin(e)
			r00 = ca; r01 = -sa; r02 = 0
			r10 = ce * sa; r11 = ce * ca; r12 = -se
			r20 = se * sa; r21 = se * ca; r22 = ce
		}

		// Positive notches zoom out (the wheel toward the person), about (x, y)
		void zoom(double notches, double x, double y, int w, int h) {
			if (scale <= 0) return
			double f = Math.pow(NOTCH, -notches)
			double ns = Math.max(0.05d, Math.min(200d, scale * f))
			f = ns / scale
			double mx = x - w / 2.0d, my = y - h / 2.0d
			panX = mx * (1 - f) + f * panX
			panY = my * (1 - f) + f * panY
			scale = ns
		}

		void pan(double dx, double dy) {
			panX += dx
			panY += dy
		}

		int[] grey = new int[0]

		// The frame: the signal (g, may be null) as its brightest along each line
		// of sight, grey at gain through gamma 0.5; over it, with overlay, the
		// page's mask (s, may be null) coloured 0 by height, 1 by object, 2 by
		// the signal, nearest to the eye in front
		BufferedImage render(Scene s, Signal g, int w, int h, int colour, double gain, boolean overlay) {
			w = Math.max(16, w)
			h = Math.max(16, h)
			if (img == null || img.getWidth() != w || img.getHeight() != h) {
				img = new BufferedImage(w, h, BufferedImage.TYPE_INT_RGB)
				zbuf = new float[w * h]
				grey = new int[w * h]
			}
			int[] rgb = ((DataBufferInt) img.getRaster().getDataBuffer()).getData()
			Arrays.fill(zbuf, Float.NEGATIVE_INFINITY)
			Arrays.fill(grey, 0)
			boolean hasG = g != null && g.n > 0, hasS = s != null && (s.n > 0 || s.nb > 0)
			Box bx = (g != null && g.box != null) ? g.box : ((s != null) ? s.box : null)
			if (scale <= 0) {
				if (bx != null) scale = fitBox(bx, w, h)
				else if (hasG) scale = fitPoints(g.x, g.y, g.z, g.n, w, h)
				else if (hasS && s.n > 0) scale = fitPoints(s.x, s.y, s.z, s.n, w, h)
				else if (hasS) scale = fitPoints(s.bx, s.by, s.bz, s.nb, w, h)
			}
			double rad = hasG ? g.radius : (hasS ? s.radius : 1d)
			// Turned across the screen, the grid leaves gaps between squares as wide as one
			// voxel or block, so each is drawn as wide as a turned one is, up to its diagonal
			double across = Math.max(Math.abs(r00) + Math.abs(r01), Math.abs(r10) + Math.abs(r11))
			boolean askew = across > 1.001d
			if (hasG) {
				int sideG = Math.max(2, (int) Math.ceil(scale * Math.max(askew ? 2d * across : 2d, 0.6d * g.zStep + 0.4d)) + (askew ? 1 : 0))
				drawSignal(g, IntBuffer.wrap(grey), w, h, sideG, gain)
			}
			toRgb(IntBuffer.wrap(grey), IntBuffer.wrap(rgb), w * h)
			boxTicks = ""
			if (bx != null) drawBox(bx, w, h, true)
			if (overlay && hasS) {
				int side = Math.max(2, (int) Math.ceil(scale * Math.max(askew ? across : 1d, 0.6d * s.zStep + 0.4d)) + (askew ? 1 : 0))
				if (s.n > 0) draw(s, IntBuffer.wrap(rgb), FloatBuffer.wrap(zbuf), w, h, side, colour, gain, rad)
				if (s.nb > 0) drawBalls(s, IntBuffer.wrap(rgb), FloatBuffer.wrap(zbuf), w, h, colour, gain, rad)
			}
			if (bx != null) drawBox(bx, w, h, false)
			return img
		}

		// The scale that fits the box's corners, as turned now, in 80% of the frame
		double fitBox(Box b, int w, int h) {
			double mx = 1, my = 1
			for (int k = 0; k < 8; k++) {
				double px = ((k & 1) == 0) ? -b.hx : b.hx
				double py = ((k & 2) == 0) ? -b.hy : b.hy
				double pz = ((k & 4) == 0) ? b.z0 : b.z1
				mx = Math.max(mx, Math.abs(r00 * px + r01 * py + r02 * pz))
				my = Math.max(my, Math.abs(r10 * px + r11 * py + r12 * pz))
			}
			return Math.min(0.4d * w / mx, 0.4d * h / my)
		}

		// The last frame's ticks: per axis "x 0-10 by 2 um" or "x none", ";" between
		String boxTicks = ""

		static final Color BOX_EDGE = new Color(0xA0, 0xA0, 0xA0, 200)
		static final Color BOX_BACK = new Color(0xA0, 0xA0, 0xA0, 110)
		static final Color BOX_FRONT = new Color(0xA0, 0xA0, 0xA0, 70)
		static final Color BOX_TEXT = new Color(0xC8, 0xC8, 0xC8)

		// Axis a's (0 x, 1 y, 2 z) row of the rotation: screen right, down, toward the eye
		double rotX(int a) { return (a == 0) ? r00 : ((a == 1) ? r01 : r02) }
		double rotY(int a) { return (a == 0) ? r10 : ((a == 1) ? r11 : r12) }
		double rotD(int a) { return (a == 0) ? r20 : ((a == 1) ? r21 : r22) }

		// Axis a's low and high ends in scene coordinates
		static double lowOf(Box b, int a) { return (a == 0) ? -b.hx : ((a == 1) ? -b.hy : b.z0) }
		static double highOf(Box b, int a) { return (a == 0) ? b.hx : ((a == 1) ? b.hy : b.z1) }

		// Edge e (0-11) runs along axis e / 4 at the other two axes' ends
		// (e & 1, e & 2: 0 low, 1 high, the two axes in x, y, z order). Its
		// kind: 0 behind (both its faces turned away), 1 on the outline, 2 in
		// front (a face seen edge on counts as turned away)
		int edgeKind(int e) {
			int a = e.intdiv(4), p = (a == 0) ? 1 : 0, q = (a == 2) ? 1 : 2
			double fp = rotD(p) * (((e & 1) == 0) ? -1d : 1d)
			double fq = rotD(q) * (((e & 2) == 0) ? -1d : 1d)
			int front = ((fp > 1e-9d) ? 1 : 0) + ((fq > 1e-9d) ? 1 : 0)
			return front
		}

		// Edge e's end (end 0 at its axis's low end), in scene coordinates, coordinate c
		static double edgeAt(Box b, int e, int end, int c) {
			int a = e.intdiv(4), p = (a == 0) ? 1 : 0, q = (a == 2) ? 1 : 2
			if (c == a) return (end == 0) ? lowOf(b, a) : highOf(b, a)
			if (c == p) return ((e & 1) == 0) ? lowOf(b, p) : highOf(b, p)
			return ((e & 2) == 0) ? lowOf(b, q) : highOf(b, q)
		}

		double screenX(Box b, int e, int end, double ox) {
			return ox + scale * (r00 * edgeAt(b, e, end, 0) + r01 * edgeAt(b, e, end, 1) + r02 * edgeAt(b, e, end, 2))
		}

		double screenY(Box b, int e, int end, double oy) {
			return oy + scale * (r10 * edgeAt(b, e, end, 0) + r11 * edgeAt(b, e, end, 1) + r12 * edgeAt(b, e, end, 2))
		}

		// under: the edges behind, before the mask; else the outline, the edges
		// in front and the ticks, after it
		void drawBox(Box b, int w, int h, boolean under) {
			double ox = w / 2.0d + panX, oy = h / 2.0d + panY
			Graphics2D g2 = img.createGraphics()
			try {
				g2.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON)
				g2.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING, RenderingHints.VALUE_TEXT_ANTIALIAS_ON)
				g2.setStroke(new BasicStroke(1.0f))
				for (int e = 0; e < 12; e++) {
					int k = edgeKind(e)
					if (under != (k == 0)) continue
					g2.setColor((k == 0) ? BOX_BACK : ((k == 1) ? BOX_EDGE : BOX_FRONT))
					g2.draw(new Line2D.Double(screenX(b, e, 0, ox), screenY(b, e, 0, oy), screenX(b, e, 1, ox), screenY(b, e, 1, oy)))
				}
				if (under) return
				g2.setFont(new Font("SansSerif", Font.PLAIN, 11))
				for (int a = 0; a < 3; a++) {
					// The outline edge along a whose middle lies furthest down (x),
					// left (y) or right (z) on screen; ties to the lower
					int best = -1
					double bestScore = 0
					for (int e = 4 * a; e < 4 * a + 4; e++) {
						if (edgeKind(e) != 1) continue
						double mx = (screenX(b, e, 0, ox) + screenX(b, e, 1, ox)) / 2d - ox
						double my = (screenY(b, e, 0, oy) + screenY(b, e, 1, oy)) / 2d - oy
						double score = (a == 0) ? my - 0.001d * mx : ((a == 1) ? -mx + 0.001d * my : mx + 0.001d * my)
						if (best < 0 || score > bestScore) { best = e; bestScore = score }
					}
					String t = (best < 0) ? "none" : ticks(g2, b, best, a, ox, oy)
					boxTicks += ((a == 0) ? "x " : ((a == 1) ? "; y " : "; z ")) + t
				}
			} finally {
				g2.dispose()
			}
		}

		// 1, 2 or 5 x 10^n, the smallest at least raw
		static double niceStep(double raw) {
			double p = Math.pow(10d, Math.floor(Math.log10(raw)))
			double f = raw / p
			return ((f <= 1.0001d) ? 1d : ((f <= 2.0001d) ? 2d : ((f <= 5.0001d) ? 5d : 10d))) * p
		}

		static String tickText(double v, double step) {
			int dec = (step >= 0.999d) ? 0 : (int) Math.ceil(-Math.log10(step) - 1e-9d)
			return String.format(Locale.ROOT, "%." + dec + "f", v)
		}

		// Edge e's ticks and numbers, and axis a's name, pointing out of the box;
		// what was drawn, for boxTicks
		String ticks(Graphics2D g2, Box b, int e, int a, double ox, double oy) {
			double x0 = screenX(b, e, 0, ox), y0 = screenY(b, e, 0, oy)
			double x1 = screenX(b, e, 1, ox), y1 = screenY(b, e, 1, oy)
			double len = Math.sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0))
			if (len < 4d) return "none"
			double ex = (x1 - x0) / len, ey = (y1 - y0) / len
			// Out of the box: across the edge, away from the box's middle on screen
			double nx = -ey, ny = ex
			double mx = (x0 + x1) / 2d - ox, my = (y0 + y1) / 2d - oy
			if (nx * mx + ny * my < 0) { nx = -nx; ny = -ny }
			double unitPer = (a == 0) ? b.unitX : ((a == 1) ? b.unitY : b.unitZ)
			double total = (highOf(b, a) - lowOf(b, a)) * unitPer
			if (!(total > 0)) return "none"
			FontMetrics fm = g2.getFontMetrics()
			double th = fm.getAscent() - fm.getDescent()
			// The finest step whose ticks stand 40 px apart and whose numbers 6 px
			// apart along the edge; with fewer than two ticks at it, the ends
			double step = niceStep(total / 20d)
			for (int tries = 0; tries < 12; tries++) {
				String widest = tickText(Math.floor(total / step + 1e-9d) * step, step)
				double need = Math.max(40d, Math.abs(ex) * fm.stringWidth(widest) + Math.abs(ey) * th + 6d)
				if (step / total * len >= need) break
				step = niceStep(step * 1.5d)
			}
			boolean ends = Math.floor(total / step + 1e-9d) < 1d
			double endStep = (total >= 10d) ? 1d : 0.1d
			int count = ends ? 2 : (int) Math.floor(total / step + 1e-9d) + 1
			// At the ends, the far end's number alone when both do not fit
			boolean zeroText = true
			if (ends) {
				String far = tickText(total, endStep)
				double room = Math.abs(ex) * (fm.stringWidth("0") + fm.stringWidth(far)) / 2d + Math.abs(ey) * th + 6d
				zeroText = len >= room
			}
			double reach = 0
			for (int k = 0; k < count; k++) {
				double v = ends ? ((k == 0) ? 0d : total) : k * step
				double f = v / total
				double sx = x0 + (x1 - x0) * f, sy = y0 + (y1 - y0) * f
				g2.setColor(BOX_EDGE)
				g2.draw(new Line2D.Double(sx, sy, sx + nx * 5d, sy + ny * 5d))
				if (ends && k == 0 && !zeroText) continue
				String txt = (ends && k == 0) ? "0" : tickText(v, ends ? endStep : step)
				double tw = fm.stringWidth(txt)
				double half = Math.abs(nx) * tw / 2d + Math.abs(ny) * th / 2d
				reach = Math.max(reach, 2d * half)
				double lx = sx + nx * (8d + half), ly = sy + ny * (8d + half)
				g2.setColor(BOX_TEXT)
				g2.drawString(txt, (float) (lx - tw / 2d), (float) (ly + th / 2d))
			}
			// The name, along the edge, outside the numbers, never upside down
			String unit = (a == 2) ? b.zUnit : b.unit
			String name = ((a == 0) ? "x" : ((a == 1) ? "y" : "z")) + " (" + unit + ")"
			double ang = Math.atan2(ey, ex)
			if (ang > Math.PI / 2d + 1e-9d) ang -= Math.PI
			else if (ang < -Math.PI / 2d - 1e-9d) ang += Math.PI
			double off = 8d + reach + 5d + th / 2d
			double cx = ox + mx + nx * off, cy = oy + my + ny * off
			java.awt.geom.AffineTransform keep = g2.getTransform()
			g2.translate(cx, cy)
			g2.rotate(ang)
			g2.setColor(BOX_TEXT)
			g2.drawString(name, (float) (-fm.stringWidth(name) / 2d), (float) (th / 2d))
			g2.setTransform(keep)
			if (ends) return "ends 0 and " + tickText(total, endStep) + " " + unit + (zeroText ? "" : ", 0 unlabeled")
			return "0-" + tickText((count - 1) * step, step) + " by " + tickText(step, step) + " " + unit + ", " + count + " ticks"
		}

		// The background with the grey layer over it
		static void toRgb(IntBuffer grey, IntBuffer rgb, int n) {
			for (int i = 0; i < n; i++) {
				int v = Math.max(0x14, grey.get(i))
				rgb.put(i, (v << 16) | (v << 8) | v)
			}
		}

		void drawSignal(Signal g, IntBuffer grey, int w, int h, int side, double gain) {
			double ox = w / 2.0d + panX, oy = h / 2.0d + panY
			int half = side.intdiv(2)
			int n = g.n
			for (int i = 0; i < n; i++) {
				double px = g.x.get(i), py = g.y.get(i), pz = g.z.get(i)
				int X0 = (int) Math.floor(ox + (r00 * px + r01 * py + r02 * pz) * scale) - half
				int Y0 = (int) Math.floor(oy + (r10 * px + r11 * py + r12 * pz) * scale) - half
				if (X0 >= w || Y0 >= h || X0 + side <= 0 || Y0 + side <= 0) continue
				int v = (int) (205d * Math.pow(Math.min(1d, g.value.get(i) / g.top * gain), 0.8d))
				int ya = Math.max(0, Y0), yb = Math.min(h, Y0 + side)
				int xa = Math.max(0, X0), xb = Math.min(w, X0 + side)
				for (int yy = ya; yy < yb; yy++) {
					int row = yy * w
					for (int xx = xa; xx < xb; xx++) {
						int k = row + xx
						if (v > grey.get(k)) grey.put(k, v)
					}
				}
			}
		}

		// The scale that fits the points, seen as they are turned now, in 90% of
		// the frame, about the shared centre (the signal's where there is one, so
		// every page of a row is framed the same)
		double fitPoints(FloatBuffer x, FloatBuffer y, FloatBuffer z, int n, int w, int h) {
			double mx = 1, my = 1
			for (int i = 0; i < n; i++) {
				double px = x.get(i), py = y.get(i), pz = z.get(i)
				mx = Math.max(mx, Math.abs(r00 * px + r01 * py + r02 * pz))
				my = Math.max(my, Math.abs(r10 * px + r11 * py + r12 * pz))
			}
			return Math.min(0.45d * w / mx, 0.45d * h / my)
		}

		void draw(Scene s, IntBuffer rgb, FloatBuffer zb, int w, int h, int side, int colour, double gain, double radius) {
			double ox = w / 2.0d + panX, oy = h / 2.0d + panY
			// The light, in screen space (right, down, toward the eye), up and left of the eye
			double lx = -0.35d, ly = -0.45d, lz = 0.82d
			double ll = Math.sqrt(lx * lx + ly * ly + lz * lz)
			lx /= ll; ly /= ll; lz /= ll
			double rad = Math.max(1d, radius)
			int half = side.intdiv(2)
			int n = s.n
			for (int i = 0; i < n; i++) {
				double px = s.x.get(i), py = s.y.get(i), pz = s.z.get(i)
				double sx = r00 * px + r01 * py + r02 * pz
				double sy = r10 * px + r11 * py + r12 * pz
				double dz = r20 * px + r21 * py + r22 * pz
				int X0 = (int) Math.floor(ox + sx * scale) - half
				int Y0 = (int) Math.floor(oy + sy * scale) - half
				if (X0 >= w || Y0 >= h || X0 + side <= 0 || Y0 + side <= 0) continue
				double qx = s.nx.get(i), qy = s.ny.get(i), qz = s.nz.get(i)
				double ex = r00 * qx + r01 * qy + r02 * qz
				double ey = r10 * qx + r11 * qy + r12 * qz
				double ez = r20 * qx + r21 * qy + r22 * qz
				double lam = Math.max(0d, ex * lx + ey * ly + ez * lz)
				double shade = (0.25d + 0.75d * lam) * (0.78d + 0.22d * Math.max(-1d, Math.min(1d, dz / rad)))
				int cr, cg, cb
				if (colour == 1) {
					int id = s.obj.get(i)
					double hu = id * 0.6180339887d
					double hue = hu - Math.floor(hu)
					int c = java.awt.Color.HSBtoRGB((float) hue, 0.55f, 0.95f)
					cr = (c >> 16) & 0xff; cg = (c >> 8) & 0xff; cb = c & 0xff
				} else if (colour == 2) {
					double v = Math.pow(Math.min(1d, s.signal.get(i) * gain), 0.5d)
					cr = (int) (255 * v); cg = cr; cb = cr
				} else {
					double v = s.height.get(i)
					cr = (int) (255 * Math.min(1d, 0.15d + 1.2d * v)); cg = (int) (255 * (0.25d + 0.65d * v)); cb = (int) (255 * Math.max(0d, 0.95d - 0.9d * v))
				}
				int col = (((int) Math.min(255d, cr * shade)) << 16) | (((int) Math.min(255d, cg * shade)) << 8) | ((int) Math.min(255d, cb * shade))
				float zz = (float) dz
				int ya = Math.max(0, Y0), yb = Math.min(h, Y0 + side)
				int xa = Math.max(0, X0), xb = Math.min(w, X0 + side)
				for (int yy = ya; yy < yb; yy++) {
					int row = yy * w
					for (int xx = xa; xx < xb; xx++) {
						int k = row + xx
						if (zz > zb.get(k)) {
							zb.put(k, zz)
							rgb.put(k, col)
						}
					}
				}
			}
		}

		// The network view's balls (the header, THE TUBES): each an ellipsoid
		// s.rx across and s.rz tall in scene units, drawn pixel by pixel at
		// its own depth and normal as turned now (q K q = 1, K the rotation
		// times diag(1/rx^2, 1/rx^2, 1/rz^2) times its transpose, solved for
		// the depth nearest the eye at each pixel centre), nearest to the eye
		// wins against the points and every other ball, lit and coloured as
		// the points are
		void drawBalls(Scene s, IntBuffer rgb, FloatBuffer zb, int w, int h, int colour, double gain, double radius) {
			double ox = w / 2.0d + panX, oy = h / 2.0d + panY
			double lx = -0.35d, ly = -0.45d, lz = 0.82d
			double ll = Math.sqrt(lx * lx + ly * ly + lz * lz)
			lx /= ll; ly /= ll; lz /= ll
			double rad = Math.max(1d, radius)
			// Never under 2 px across on screen, as a point's splat, so a large
			// cell zoomed out keeps its tubes
			double grow = Math.max(1d, 1d / (scale * s.rx))
			double rx = s.rx * grow, rz = s.rz * grow
			double ia = 1d / (rx * rx), ib = 1d / (rz * rz)
			double k00 = (r00 * r00 + r01 * r01) * ia + r02 * r02 * ib
			double k01 = (r00 * r10 + r01 * r11) * ia + r02 * r12 * ib
			double k02 = (r00 * r20 + r01 * r21) * ia + r02 * r22 * ib
			double k11 = (r10 * r10 + r11 * r11) * ia + r12 * r12 * ib
			double k12 = (r10 * r20 + r11 * r21) * ia + r12 * r22 * ib
			double k22 = (r20 * r20 + r21 * r21) * ia + r22 * r22 * ib
			// The outline's reach across and down the screen, in pixels
			double ex = scale * Math.sqrt((r00 * r00 + r01 * r01) * rx * rx + r02 * r02 * rz * rz)
			double ey = scale * Math.sqrt((r10 * r10 + r11 * r11) * rx * rx + r12 * r12 * rz * rz)
			// A row's span: qa ux^2 + qb ux + qc >= 0, qb and qc from its uy
			double qa = k02 * k02 - k22 * k00
			double qb1 = 2d * (k02 * k12 - k22 * k01), qc2 = k12 * k12 - k22 * k11
			double inv = 1d / scale
			int nb = s.nb
			IntBuffer hue = s.hue
			for (int i = 0; i < nb; i++) {
				double px = s.bx.get(i), py = s.by.get(i), pz = s.bz.get(i)
				double sx = ox + (r00 * px + r01 * py + r02 * pz) * scale
				double sy = oy + (r10 * px + r11 * py + r12 * pz) * scale
				if (sx + ex < 0 || sx - ex > w || sy + ey < 0 || sy - ey > h) continue
				double cd = r20 * px + r21 * py + r22 * pz
				int cr, cg, cb
				if (colour == 1) {
					int c = hue.get(s.bobj.get(i))
					cr = (c >> 16) & 0xff; cg = (c >> 8) & 0xff; cb = c & 0xff
				} else if (colour == 2) {
					double v = Math.pow(Math.min(1d, s.bsignal.get(i) * gain), 0.5d)
					cr = (int) (255 * v); cg = cr; cb = cr
				} else {
					double v = s.bheight.get(i)
					cr = (int) (255 * Math.min(1d, 0.15d + 1.2d * v)); cg = (int) (255 * (0.25d + 0.65d * v)); cb = (int) (255 * Math.max(0d, 0.95d - 0.9d * v))
				}
				int ya = Math.max(0, (int) Math.ceil(sy - ey - 0.5d)), yb = Math.min(h - 1, (int) Math.floor(sy + ey - 0.5d))
				for (int yy = ya; yy <= yb; yy++) {
					double uy = (yy + 0.5d - sy) * inv
					double qb = qb1 * uy, qc = qc2 * uy * uy + k22
					double dq = qb * qb - 4d * qa * qc
					if (dq < 0) continue
					double rq = Math.sqrt(dq)
					// qa < 0 (K is positive definite), so this is the left end
					double u0 = (-qb + rq) / (2d * qa), u1 = (-qb - rq) / (2d * qa)
					int xa = Math.max(0, (int) Math.ceil(sx + u0 * scale - 0.5d)), xb = Math.min(w - 1, (int) Math.floor(sx + u1 * scale - 0.5d))
					double by = k12 * uy, cy = k11 * uy * uy - 1d, dy2 = 2d * k01 * uy
					double nyx = k01 * uy
					int row = yy * w
					for (int xx = xa; xx <= xb; xx++) {
						double ux = (xx + 0.5d - sx) * inv
						double bv = k02 * ux + by
						double disc = bv * bv - k22 * (k00 * ux * ux + dy2 * ux + cy)
						if (disc < 0) disc = 0
						double sq = Math.sqrt(disc)
						double ud = (sq - bv) / k22
						double dz = cd + ud
						int k = row + xx
						if (dz <= zb.get(k)) continue
						double nx = k00 * ux + nyx + k02 * ud
						double ny = k01 * ux + k11 * uy + k12 * ud
						double nl = Math.sqrt(nx * nx + ny * ny + sq * sq)
						double lam = (nl > 0) ? Math.max(0d, (nx * lx + ny * ly + sq * lz) / nl) : 0d
						double shade = (0.25d + 0.75d * lam) * (0.78d + 0.22d * Math.max(-1d, Math.min(1d, dz / rad)))
						zb.put(k, (float) dz)
						rgb.put(k, (((int) Math.min(255d, cr * shade)) << 16) | (((int) Math.min(255d, cg * shade)) << 8) | ((int) Math.min(255d, cb * shade)))
					}
				}
			}
		}
	}
}
