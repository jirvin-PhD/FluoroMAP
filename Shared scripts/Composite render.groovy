// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.

/* Composite render - the channels of a composite added together without
 * blowing out.
 *
 * ImageJ's composite adds the channels' colours and clips each of red, green
 * and blue at 255 on its own, so where two channels are bright every mix turns
 * yellow or white: a pink cluster over an orange cell marker vanished.
 * Here each channel is painted alone through its own LUT and display range,
 * exactly as ImageJ paints it, and the colours are summed; then
 *   1. the whole picture is multiplied by one factor, at most 1, which the
 *      caller gives (top() measures the usual one: 255 over the 99.5th
 *      percentile of each pixel's largest component inside the cells, the
 *      0.5% the pipeline's white points allow), and
 *   2. a pixel still past 255 in a component is scaled down whole, all three
 *      components by one factor, so it keeps its hue.
 * A picture no channel pushes past full brightness at factor 1 is exactly
 * ImageJ's composite. Step 1 alone keeps the texture of a cell's bright part,
 * which step 2 alone flattened to one brightness.
 *
 * WHERE IT IS USED: Quality check's grid (auto(), the factor from the cell's
 * own outline); Cell separation's paint screen, the automated Image
 * processing's display screen and Draw ROIs' reference (into, the factor
 * measured with every channel at press 0, so a brightness press stays a
 * brightness press instead of being undone by the factor). A live screen keeps
 * the composite on the RGB view it painted (KEY_SOURCE, a copy no window holds,
 * so leaving batch mode does not show it), and its window moves one channel's
 * range with range() and repaints with redraw().
 *
 * HOW IT IS REACHED: the macro's CompositeRenderLoad (CompiledLoad) keeps one
 * instance in ImageJ's property store (fluoromap.composite.obj); a macro puts
 * a command in fluoromap.composite.args and reads toString():
 *     top <srcID> <maskID>               OK|<top>: the 99.5th percentile of
 *                                        each pixel's largest summed component
 *                                        inside the mask's 255 pixels (maskID
 *                                        0: every pixel), at least 1
 *     into <srcID> <dstID> <factor> <k>  paints src into the RGB image dst, the
 *                                        same size, at factor, and gives dst
 *                                        src's calibration; k 1 keeps a copy
 *                                        of src and the factor on dst for
 *                                        redraw(). OK|
 * A window script takes the instance from the store and calls its methods.
 * Instance methods: Nashorn does not reach a static method through an instance.
 *
 * @CompileStatic and no array subscripts in the per-pixel loops: Groovy 4
 * compiles a[i] to an INVOKEDYNAMIC even when static (Size gate.groovy's
 * header). Buffers' get and put are plain virtual calls.
 *
 * No underscore in this file's name: under plugins/ Fiji would make it a menu
 * command.
 */
import groovy.transform.CompileStatic
import ij.CompositeImage
import ij.ImagePlus
import ij.ImageStack
import ij.WindowManager
import ij.gui.Roi
import ij.plugin.Duplicator
import ij.process.ByteProcessor
import ij.process.ColorProcessor
import ij.process.ImageProcessor
import ij.process.LUT
import java.nio.ByteBuffer
import java.nio.IntBuffer

@CompileStatic
class FluoroMapCompositeRender {

	static final String ARGS = "fluoromap.composite.args"
	// What a live view carries: the composite it was painted from, and the factor
	static final String KEY_SOURCE = "FluoroMAP.composite.source"
	static final String KEY_FACTOR = "FluoroMAP.composite.factor"
	// The share of the pixels counted that may stand above the top
	static final double TAIL = 0.005
	// The alpha byte of an RGB pixel; 0xff000000 is a long to Groovy
	static final int OPAQUE = -16777216

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP composite render (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.trim().split(" +")
			if (t.length == 3 && t[0] == "top") {
				ImagePlus src = WindowManager.getImage(id(t[1]))
				if (src == null) return "ERROR|no image with ID " + t[1]
				ImageProcessor mask = null
				if (id(t[2]) != 0) {
					ImagePlus m = WindowManager.getImage(id(t[2]))
					if (m == null) return "ERROR|no mask with ID " + t[2]
					if (m.getBitDepth() != 8) return "ERROR|the mask is not 8-bit"
					if (m.getWidth() != src.getWidth() || m.getHeight() != src.getHeight())
						return "ERROR|the mask is not the image's size"
					mask = m.getProcessor()
				}
				return "OK|" + topOf(sums(src), src.getWidth(), src.getHeight(), mask, null)
			}
			if (t.length == 5 && t[0] == "into") {
				ImagePlus src = WindowManager.getImage(id(t[1]))
				ImagePlus dst = WindowManager.getImage(id(t[2]))
				if (src == null) return "ERROR|no image with ID " + t[1]
				if (dst == null) return "ERROR|no image with ID " + t[2]
				if (dst.getBitDepth() != 24) return "ERROR|the picture painted into is not RGB"
				if (dst.getWidth() != src.getWidth() || dst.getHeight() != src.getHeight())
					return "ERROR|the picture painted into is not the image's size"
				double f = Double.parseDouble(t[3])
				paint(src, f, dst.getProcessor())
				// The picture is the image's, in its units
				dst.setCalibration(src.getCalibration().copy())
				if (id(t[4]) == 1) keep(src, f, dst)
				return "OK|"
			}
			return "ERROR|expected top srcID maskID, or into srcID dstID factor keep; got [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	static int id(String s) {
		return (int) Double.parseDouble(s)
	}

	/* For Quality check's grid: the picture at the factor that brings the
	 * 99.5th percentile inside roi (null: every pixel) to 255, never above 1 */
	ColorProcessor auto(ImagePlus src, Roi roi) {
		IntBuffer[] s = sums(src)
		double top = topOf(s, src.getWidth(), src.getHeight(), null, roi)
		double f = 255.0d / top
		if (f > 1.0d) f = 1.0d
		ColorProcessor out = new ColorProcessor(src.getWidth(), src.getHeight())
		fill(s, f, out)
		return out
	}

	// The picture at factor f
	ColorProcessor render(ImagePlus src, double f) {
		ColorProcessor out = new ColorProcessor(src.getWidth(), src.getHeight())
		paint(src, f, out)
		return out
	}

	/* For a live window: channel c (1 up) of the composite the view carries put
	 * at lo..hi. Answers "OK", or why not. */
	String range(ImagePlus view, int c, double lo, double hi) {
		Object o = view.getProperty(KEY_SOURCE)
		if (!(o instanceof ImagePlus)) return "the picture carries no channels"
		ImagePlus src = (ImagePlus) o
		if (src instanceof CompositeImage) {
			CompositeImage ci = (CompositeImage) src
			if (c < 1 || c > ci.getNChannels()) return "no channel " + c
			// The live LUT, as setDisplayRange writes it, with no window to sync
			LUT lut = ci.getChannelLut(c)
			lut.min = lo
			lut.max = hi
		} else {
			if (c != 1) return "no channel " + c
			src.getProcessor().setMinAndMax(lo, hi)
		}
		return "OK"
	}

	// For a live window: the view repainted from the composite it carries
	String redraw(ImagePlus view) {
		Object o = view.getProperty(KEY_SOURCE)
		if (!(o instanceof ImagePlus)) return "the picture carries no channels"
		Object fo = view.getProperty(KEY_FACTOR)
		double f = (fo instanceof Double) ? ((Double) fo).doubleValue() : 1.0d
		paint((ImagePlus) o, f, view.getProcessor())
		view.updateAndDraw()
		return "OK"
	}

	static void keep(ImagePlus src, double f, ImagePlus dst) {
		Roi roi = src.getRoi()
		src.deleteRoi()
		ImagePlus copy = new Duplicator().run(src, 1, src.getNChannels(), src.getZ(), src.getZ(), src.getT(), src.getT())
		if (roi != null) src.setRoi(roi)
		if (src instanceof CompositeImage && copy instanceof CompositeImage) {
			((CompositeImage) copy).copyLuts(src)
		}
		dst.setProperty(KEY_SOURCE, copy)
		dst.setProperty(KEY_FACTOR, Double.valueOf(f))
	}

	static void paint(ImagePlus src, double f, ImageProcessor out) {
		fill(sums(src), f, out)
	}

	/* The channels' colours summed, as red, green and blue buffers. Each channel
	 * painted as ImageJ paints it: its plane at the current slice and frame,
	 * through its own LUT at its own range. */
	static IntBuffer[] sums(ImagePlus src) {
		int w = src.getWidth(), h = src.getHeight(), n = w * h
		IntBuffer r = IntBuffer.allocate(n), g = IntBuffer.allocate(n), b = IntBuffer.allocate(n)
		if (src.getBitDepth() == 24) {
			add(new ColorProcessor(src.getProcessor().createImage()), r, g, b, n)
		} else if (src instanceof CompositeImage) {
			CompositeImage ci = (CompositeImage) src
			ImageStack st = ci.getStack()
			int nc = ci.getNChannels()
			for (int c = 1; c <= nc; c++) {
				/* The channel's own LUT, not a copy, and its range: setDisplayRange
				 * writes the range into it, and getDisplayRangeMin reads it back
				 * from it [read from the 1.54p bytecode, CompositeImage] */
				LUT lut = ci.getChannelLut(c)
				ImageProcessor ip = st.getProcessor(ci.getStackIndex(c, ci.getZ(), ci.getT())).duplicate()
				ip.setColorModel(lut)
				ip.setMinAndMax(lut.min, lut.max)
				add(new ColorProcessor(ip.createImage()), r, g, b, n)
			}
		} else {
			add(new ColorProcessor(src.getProcessor().createImage()), r, g, b, n)
		}
		return [r, g, b] as IntBuffer[]
	}

	static void add(ColorProcessor cp, IntBuffer r, IntBuffer g, IntBuffer b, int n) {
		IntBuffer px = IntBuffer.wrap((int[]) cp.getPixels())
		for (int i = 0; i < n; i++) {
			int p = px.get(i)
			r.put(i, r.get(i) + ((p >> 16) & 255))
			g.put(i, g.get(i) + ((p >> 8) & 255))
			b.put(i, b.get(i) + (p & 255))
		}
	}

	/* The 99.5th percentile of each pixel's largest component, counted where
	 * mask is 255 (or inside roi; every pixel with neither): the lowest value
	 * with no more than TAIL of them above it. At least 1.
	 *
	 * The roi is filled into a mask once, never asked pixel by pixel: a traced
	 * outline's contains() walks every vertex, which cost 0.5-4.6 s a cell on
	 * Hyper7's crops against 10-30 ms filled, the same pixels counted. */
	static double topOf(IntBuffer[] s, int w, int h, ImageProcessor mask, Roi roi) {
		IntBuffer r = s[0], g = s[1], b = s[2]
		int n = w * h
		if (mask == null && roi != null) {
			ByteProcessor filled = new ByteProcessor(w, h)
			filled.setValue(255.0d)
			filled.fill(roi)
			mask = filled
		}
		ByteBuffer mb = (mask == null) ? null : ByteBuffer.wrap((byte[]) mask.getPixels())
		int most = 0
		for (int i = 0; i < n; i++) {
			int m = Math.max(r.get(i), Math.max(g.get(i), b.get(i)))
			if (m > most) most = m
		}
		IntBuffer counts = IntBuffer.allocate(most + 1)
		long seen = 0
		for (int i = 0; i < n; i++) {
			if (mb != null) {
				if ((mb.get(i) & 255) != 255) continue
			}
			int m = Math.max(r.get(i), Math.max(g.get(i), b.get(i)))
			counts.put(m, counts.get(m) + 1)
			seen++
		}
		double allow = seen * TAIL
		long above = 0
		int top = most
		while (top > 1 && above + counts.get(top) <= allow) {
			above += counts.get(top)
			top--
		}
		return (double) Math.max(1, top)
	}

	static void fill(IntBuffer[] s, double f, ImageProcessor out) {
		IntBuffer r = s[0], g = s[1], b = s[2]
		IntBuffer op = IntBuffer.wrap((int[]) out.getPixels())
		int n = op.capacity()
		for (int i = 0; i < n; i++) {
			double m = Math.max(r.get(i), Math.max(g.get(i), b.get(i))) * f
			double k = (m > 255.0d) ? f * 255.0d / m : f
			int rr = (int) Math.round(r.get(i) * k)
			int gg = (int) Math.round(g.get(i) * k)
			int bb = (int) Math.round(b.get(i) * k)
			op.put(i, OPAQUE | (rr << 16) | (gg << 8) | bb)
		}
	}
}
