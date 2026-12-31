// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Size gate - Analyze Particles' size filter without Analyze Particles.
 *
 * Removes, in place, every particle of a binary 8-bit mask whose pixel count is
 * outside [lo, hi], where "particle" means exactly what the Analyze Particles
 * COMMAND (ImageJ 1.54p, read from the bytecode, checked in the GUI) takes it
 * to mean:
 *
 *   8-connected: the 8-connected component. Its size is its own pixel count,
 *     holes excluded; a component in another's hole is its own particle.
 *
 *   4-connected (`four`): the command's dialog turns Include holes on whenever
 *     `four` is given (showDialog: wandMode 4 ORs INCLUDE_HOLES into options).
 *     So the particle is everything inside the 4-connected OUTER outline: holes
 *     filled, specks inside it absorbed, and the size is that filled area. The
 *     output carries the filled particle. gate4 runs ImageJ's own Wand and
 *     PolygonFiller per particle, as the command does, so the outline and fill
 *     rules are ImageJ's, not a copy of them.
 *     ⚠ The CLASS is different: new ParticleAnalyzer(FOUR_CONNECTED, ...) ORs
 *     INCLUDE_HOLES into a local only, so it does not fill holes.
 *
 * Foreground as ParticleAnalyzer.setThresholdLevels decides it: a threshold if
 * one is set; otherwise 255, unless Black background is off AND the LUT is
 * normal, when it is 0.
 *
 * Evidence: 11 of 11 masks pixel-identical to the
 * command in the GUI, and faster at every object count measured.
 *
 * HOW A MACRO REACHES IT, and no other way (IJM Book of Laws, "Compiled speed from a
 * macro, with nothing to install"): the macro's SizeGateLoad compiles this file
 * once per ImageJ session with a GroovyClassLoader and keeps one instance in
 * ImageJ's property store; SizeGate then runs a gate with two call()s, the
 * arguments in a system property and the work done by toString(). An eval per
 * gate would cost 230-440 ms; the call()s cost 0.045 ms.
 *
 * @CompileStatic, so this is ordinary JVM bytecode: a script engine walks
 * pixels 50-100x slower on this machine, which loses to the class it replaces.
 *
 * No underscore in this file's name: under plugins/ Fiji would make it a menu
 * command.
 */
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.Prefs
import ij.WindowManager
import ij.process.ImageProcessor
import ij.process.ByteProcessor
import ij.process.PolygonFiller
import ij.gui.Wand
import ij.gui.Roi
import ij.gui.PolygonRoi
import java.awt.Rectangle
import java.nio.ByteBuffer
import java.nio.IntBuffer

@CompileStatic
class FluoroMapSizeGate {

	static final byte MARK = (byte) 1   // walked; neither 0 nor 255

	/* The macro's call() runs a static method and returns toString() of what it
	 * gave back, so with this object kept in ImageJ's store,
	 *     call("java.lang.System.setProperty", ARGS, "lo hi conn");
	 *     r = call("ij.IJ.getProperty", <key>);
	 * gates the current image. The arguments are cleared as they are read, so
	 * anything else that prints this object gates nothing.
	 */
	static final String ARGS = "fluoromap.sizegate.args"

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP size gate (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.trim().split(" +")
			if (t.length != 3) return "ERROR|expected lo hi conn, got [" + a + "]"
			return gate(Double.parseDouble(t[0]), Double.parseDouble(t[1]), (int) Double.parseDouble(t[2]))
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	// For call("FluoroMapSizeGate.gateArgs", lo, hi, conn) once the class is on
	// ImageJ's classpath, which is the release route (a compiled jar; see the
	// guidelines' Known gaps): call() hands every argument over as a String.
	static String gateArgs(String lo, String hi, String conn) {
		try {
			return gate(Double.parseDouble(lo), Double.parseDouble(hi), (int) Double.parseDouble(conn))
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	/* ⚠ NO ARRAY SUBSCRIPTS IN THE PIXEL LOOPS. Under @CompileStatic, Groovy 4
	 * compiles p[i] to an INVOKEDYNAMIC through IndyInterface.staticArrayAccess
	 * (it allows negative indices), and on this machine that held every gate at
	 * about 185 ms on 5 Mpx whatever the object count, three times the class it
	 * replaces on a cell mask. ByteBuffer/IntBuffer get and put are ordinary
	 * virtual calls that HotSpot inlines to the array access. */

	// "OK|particles|kept|removed|pixelsRemoved" or "ERROR|why"
	static String gate(double lo, double hi, int conn) {
		ImagePlus imp = WindowManager.getCurrentImage()
		if (imp == null) return "ERROR|no image open"
		if (imp.getBitDepth() != 8) return "ERROR|" + imp.getTitle() + " is not 8-bit"
		if (imp.getRoi() != null) return "ERROR|" + imp.getTitle() + " has a selection; Analyze Particles would clip to it"
		if (conn != 4 && conn != 8) return "ERROR|connectivity must be 4 or 8, not " + conn
		ImageProcessor ip = imp.getProcessor()
		int w = ip.getWidth(), h = ip.getHeight(), n = w * h
		int[] hist = ip.getHistogram()
		int n0 = hist[0], n255 = hist[255]
		if (n0 + n255 != n) return "ERROR|" + imp.getTitle() + " is not a 0/255 mask"
		int fgv = foreground(imp, ip)
		if (fgv < 0) return "ERROR|the threshold selects both or neither of 0 and 255"
		byte fg = (byte) fgv, bg = (byte) (255 - fgv)
		int nfg = fgv == 255 ? n255 : n0
		ByteBuffer p = ByteBuffer.wrap((byte[]) ip.getPixels())
		long[] c = conn == 8 ? gate8(p, w, n, fg, bg, lo, hi, nfg) : gate4(p, w, h, fgv, fg, bg, lo, hi, nfg)
		imp.updateAndDraw()
		return "OK|" + c[0] + "|" + c[1] + "|" + c[2] + "|" + c[3]
	}

	// One pass. A kept component is left MARK and put back to fg when the scan
	// reaches each pixel: the seed is the component's first pixel in raster
	// order, so every other pixel of it is still ahead of the scan.
	static long[] gate8(ByteBuffer p, int w, int n, byte fg, byte bg, double lo, double hi, int nfg) {
		IntBuffer q = IntBuffer.allocate(Math.max(nfg, 1))
		long comps = 0, kept = 0, gone = 0, gonepx = 0
		for (int i = 0; i < n; i++) {
			byte v = p.get(i)
			if (v == MARK) { p.put(i, fg); continue }
			if (v != fg) continue
			comps++
			int area = flood8(p, q, i, w, n, fg)
			if (area < lo || area > hi) {
				for (int k = 0; k < area; k++) p.put(q.get(k), bg)
				gone++
				gonepx += area
			} else {
				p.put(i, fg)
				kept++
			}
		}
		long[] r = new long[4]
		r[0] = comps; r[1] = kept; r[2] = gone; r[3] = gonepx
		return r
	}

	// 8-connected component of start: pixels set MARK, listed in q. Returns its size.
	static int flood8(ByteBuffer p, IntBuffer q, int start, int w, int n, byte fg) {
		int head = 0, tail = 0
		p.put(start, MARK)
		q.put(tail++, start)
		while (head < tail) {
			int j = q.get(head++)
			int x = j - Math.floorDiv(j, w) * w
			int xa = x > 0 ? j - 1 : j, xb = x < w - 1 ? j + 1 : j
			for (int k = xa; k <= xb; k++) {
				if (k >= w) { int u = k - w; if (p.get(u) == fg) { p.put(u, MARK); q.put(tail++, u) } }
				if (p.get(k) == fg) { p.put(k, MARK); q.put(tail++, k) }
				int d = k + w
				if (d < n && p.get(d) == fg) { p.put(d, MARK); q.put(tail++, d) }
			}
		}
		return tail
	}

	/* The command's `four`, particle by particle as ParticleAnalyzer.analyze and
	 * analyzeParticle do it with Include holes on: scan a working copy in raster
	 * order; at each foreground pixel trace the 4-connected outline; the particle
	 * is the polygon's mask, or its whole box when the box is one pixel wide or
	 * tall; erase that from the working copy; draw it if its size is in range.
	 * Everything inside an outline goes with it, so each pixel is met once. */
	static long[] gate4(ByteBuffer p, int w, int h, int fgv, byte fg, byte bg, double lo, double hi, int nfg) {
		int n = w * h
		byte[] pa = p.array()
		byte[] sa = (byte[]) pa.clone()
		ByteProcessor sp = new ByteProcessor(w, h, sa)       // scanned, erased particle by particle
		ByteBuffer s = ByteBuffer.wrap(sa)
		ByteProcessor op = new ByteProcessor(w, h)           // the output, drawn particle by particle
		op.setValue(bg & 0xff)
		op.fill()
		op.setValue(fgv)
		int erase = fgv == 255 ? 64 : 192                    // the class's fillColor: outside the level
		Wand wand = new Wand(sp)
		PolygonFiller pf = new PolygonFiller()
		long comps = 0, kept = 0, gone = 0
		for (int i = 0; i < n; i++) {
			if (s.get(i) != fg) continue
			int y = Math.floorDiv(i, w)
			int x = i - y * w
			wand.autoOutline(x, y, (double) fgv, (double) fgv, Wand.FOUR_CONNECTED)
			if (wand.npoints == 0) continue                  // the class logs "wand error" and moves on
			PolygonRoi roi = new PolygonRoi(wand.xpoints, wand.ypoints, wand.npoints, Roi.TRACED_ROI)
			Rectangle r = roi.getBounds()
			int rw = r.@width, rh = r.@height     // the int fields: r.width is getWidth(), a double
			ImageProcessor mask = null
			long area
			if (rw > 1 && rh > 1) {
				pf.setPolygon(roi.getXCoordinates(), roi.getYCoordinates(), roi.getNCoordinates())
				mask = pf.getMask(rw, rh)
				ByteBuffer m = ByteBuffer.wrap((byte[]) mask.getPixels())
				int mn = rw * rh
				area = 0
				for (int k = 0; k < mn; k++) if (m.get(k) != (byte) 0) area++
			} else area = (long) rw * rh
			comps++
			if (area >= lo && area <= hi) {
				op.setRoi(r)
				op.fill(mask)
				kept++
			} else gone++
			sp.setRoi(r)
			sp.setValue(erase)
			sp.fill(mask)
		}
		System.arraycopy((byte[]) op.getPixels(), 0, pa, 0, n)
		long left = 0
		for (int i = 0; i < n; i++) if (p.get(i) == fg) left++
		long[] res = new long[4]
		res[0] = comps; res[1] = kept; res[2] = gone; res[3] = nfg - left
		return res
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
