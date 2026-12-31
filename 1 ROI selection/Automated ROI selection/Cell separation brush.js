//////////////////////////////////////////////////////////////////////////////
// FluoroMAP - Cell separation brush
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// THE PAINTBRUSH ON CELL SEPARATION'S SCREEN, AND IT IS NOT A TOOL. It is a
// listener attached to that one image window in place of the window's own mouse
// handling, so whatever tool the toolbar has selected does nothing there and the
// toolbar is never changed. It comes off again when the operator presses OK.
// See the guidelines, "Cell separation's brush", and IJM Book of Laws.md, "Taking over
// one window's mouse and keys".
//
// IT PAINTS ONLY WHERE THE CELL MASK IS, and every pixel it paints is written
// into a hidden cut layer the same size. That layer IS the cut mask: Cell
// separation subtracts it from the cell mask, so a loop drawn on the black shows
// nothing and cuts nothing, and every mark that appears is a cut. CTRL+Z (CMD+Z
// on a Mac) takes back the most recent stroke, again and again.
// ALT HELD WIDENS THE STROKE to WIDE px (OPTION on a Mac, which Java reports as
// ALT), for clearing an area rather than drawing a line. It is an ordinary cut
// and it undoes the same way.
//
// LOADED, NEVER RUN. Cell separation and Quality check read this file once per
// run, from the root the main menu passes them, and evaluate it once a session
// into a script engine kept for it (KeptScriptCall), which every later call is
// handed alone; where no engine can be kept, each call evaluates the file with
// the call appended. Evaluated on its own it defines SeparationBrush and does
// nothing else. Keep it that way: anything else at the top level would run
// whenever the file is evaluated.
//
// THE PAINT SCREEN'S WINDOW CALLS IN WHILE IT IS ATTACHED: brighten
// scales the picture as first drawn and puts it under the cuts, and recolor
// changes the
// paint and redraws the cuts in it. Cell separation evaluates this file ahead of
// "Thresholding windows.js" for that.
//
// NO STATE IN THE FILE'S OBJECTS, ONLY ON THE VIEW. A kept engine keeps
// SeparationBrush from one image to the next, so nothing may be written into
// it, or into any other global, after the file is evaluated. The pristine
// pixels, the undo stack, the listeners, the paint color, the error text and the
// counters are properties of the view's ImagePlus, under "FluoroMAP.brush.". The undo stack is
// a java.util.ArrayDeque of int[] records, which push and pop without the
// remove(int)/remove(Object) overload an ArrayList would put in front of an
// engine.
//
// WRITTEN TO THE INTERSECTION OF RHINO AND NASHORN, as the main menu is: var
// only, Packages.* rather than Java.type, interface adapters built from object
// literals with every method present, constants read off the class that declares
// them, and pure ASCII.
//
//////////////////////////////////////////////////////////////////////////////

var SeparationBrush = {};

SeparationBrush.WM = Packages.ij.WindowManager;
SeparationBrush.IE = Packages.java.awt.event.InputEvent;
SeparationBrush.KE = Packages.java.awt.event.KeyEvent;
SeparationBrush.SYS = Packages.java.lang.System;
SeparationBrush.KEY = "FluoroMAP.brush.";

// The stamp is WIDTH pixels square: brush=2, the width of the toolbar paintbrush.
SeparationBrush.WIDTH = 2;

// ALT WIDENS THE BRUSH TO THIS, held down, for clearing an area rather than
// drawing a line. It is a cut like any other - the pixels go into the same cut
// layer and onto the same undo stack - so CTRL+Z takes a wide stroke back
// exactly as it takes a thin one.
SeparationBrush.WIDE = 50;

SeparationBrush.num = function (imp, name) {
	var v = imp.getProperty(SeparationBrush.KEY + name);
	if (v == null) { return 0; }
	return parseFloat("" + v);
};

SeparationBrush.put = function (imp, name, value) {
	imp.setProperty(SeparationBrush.KEY + name, "" + value);
};

SeparationBrush.idOf = function (o) {
	return SeparationBrush.SYS.identityHashCode(o);
};

/* The paint color a stroke takes: the last one recolor put on the view, else
 * the one attach was given, which attach puts there too. Read once at each
 * press, so a color chosen on the screen takes effect from the next stroke.
 */
SeparationBrush.paintOf = function (view, fallback) {
	var v = view.getProperty(SeparationBrush.KEY + "paint");
	if (v == null) { return fallback; }
	return 0xff000000 | (parseInt("" + v) & 0xffffff);
};

SeparationBrush.isIn = function (arr, o) {
	for (var i = 0; i < arr.length; i++) {
		if (SeparationBrush.idOf(arr[i]) == SeparationBrush.idOf(o)) { return true; }
	}
	return false;
};

/* The three images and what the brush keeps on the view, gathered for one call,
 * or null when any image is gone. The pristine copy of the view and the undo
 * stack are made on the first call, which is attach, before anything is painted.
 */
SeparationBrush.state = function (viewID, maskID, cutID, paintRGB) {
	var B = SeparationBrush;
	var view = B.WM.getImage(viewID);
	var mask = B.WM.getImage(maskID);
	var cut = B.WM.getImage(cutID);
	if (view == null || mask == null || cut == null) { return null; }
	var s = {};
	s.view = view;
	s.mask = mask;
	s.cut = cut;
	s.vp = view.getProcessor();
	s.mp = mask.getProcessor();
	s.cp = cut.getProcessor();
	s.w = view.getWidth();
	s.h = view.getHeight();
	s.paint = 0xff000000 | (paintRGB & 0xffffff);
	var pr = view.getProperty(B.KEY + "pristine");
	if (pr == null) {
		var px = s.vp.getPixels();
		pr = Packages.java.util.Arrays.copyOf(px, px.length);
		view.setProperty(B.KEY + "pristine", pr);
	}
	s.pristine = pr;
	var st = view.getProperty(B.KEY + "stack");
	if (st == null) {
		st = new Packages.java.util.ArrayDeque();
		view.setProperty(B.KEY + "stack", st);
	}
	s.stack = st;
	s.painted = B.num(view, "painted");
	s.strokes = B.num(view, "strokes");
	s.undoneStrokes = B.num(view, "undoneStrokes");
	s.undonePixels = B.num(view, "undonePixels");
	s.events = B.num(view, "events");
	s.totalMicros = B.num(view, "totalMicros");
	s.maxMicros = B.num(view, "maxMicros");
	return s;
};

SeparationBrush.save = function (s) {
	var B = SeparationBrush;
	B.put(s.view, "painted", s.painted);
	B.put(s.view, "strokes", s.strokes);
	B.put(s.view, "undoneStrokes", s.undoneStrokes);
	B.put(s.view, "undonePixels", s.undonePixels);
	B.put(s.view, "events", s.events);
	B.put(s.view, "totalMicros", Math.round(s.totalMicros));
	B.put(s.view, "maxMicros", Math.round(s.maxMicros));
};

/* The only place paint is written. The mask test comes first, so nothing outside
 * the mask is ever touched. A pixel already painted is left out of this stroke's
 * record: it belongs to the stroke that painted it, and undoing this one must
 * not take it.
 */
// W defaults to WIDTH when it is not passed. A CALL TO segment WITH SIX
// ARGUMENTS, and an undefined W here would make the loop bound NaN and paint
// nothing at all, silently.
SeparationBrush.stamp = function (s, px, py, rec, W) {
	if (W == null) { W = SeparationBrush.WIDTH; }
	var x0 = px - (W >> 1);
	var y0 = py - (W >> 1);
	for (var y = y0; y < y0 + W; y++) {
		if (y < 0 || y >= s.h) { continue; }
		for (var x = x0; x < x0 + W; x++) {
			if (x < 0 || x >= s.w) { continue; }
			if (s.mp.get(x, y) != 255) { continue; }
			if (s.cp.get(x, y) == 255) { continue; }
			s.cp.set(x, y, 255);
			s.vp.set(x, y, s.paint);
			s.painted++;
			rec.push(y * s.w + x);
		}
	}
};

// Every point between the last mouse position and this one, so a fast drag
// leaves a continuous line rather than a trail of dots.
SeparationBrush.segment = function (s, xa, ya, xb, yb, rec, W) {
	if (W == null) { W = SeparationBrush.WIDTH; }
	var dx = xb - xa;
	var dy = yb - ya;
	var n = Math.max(Math.abs(dx), Math.abs(dy));
	if (n == 0) { SeparationBrush.stamp(s, xa, ya, rec, W); return; }
	for (var i = 0; i <= n; i++) {
		SeparationBrush.stamp(s, Math.round(xa + dx * i / n), Math.round(ya + dy * i / n), rec, W);
	}
};

/* REPAINTS ONLY THE BOX THIS SEGMENT COULD HAVE TOUCHED, not the whole canvas.
 *
 * ImagePlus.draw(x, y, w, h) converts image coordinates with the canvas's
 * magnification and calls ImageCanvas.repaint(x, y, w, h), so the blit is
 * clipped to the box. updateAndDraw() blits the whole canvas, which on a
 * 2464 x 2056 field is the one per-event cost that scales with the IMAGE rather
 * than with the stroke.
 *
 * NOTHING HAS TO BE RE-UPLOADED FOR THIS TO BE CORRECT. ColorProcessor caches a
 * BufferedImage whose DataBufferInt wraps the live pixels int[] - the same array
 * s.vp.set() writes into - so the displayed image already holds the new paint
 * and the repaint only has to draw it.
 *
 * repaint() is ASYNCHRONOUS: it queues a paint rather than doing one, so this
 * saving does not appear in clock()'s numbers. It comes off the EDT, which is
 * where a fast drag actually falls behind.
 *
 * The box is derived from the two endpoints rather than tracked per pixel:
 * stamp covers [p - (W >> 1), p - (W >> 1) + W - 1] about each point, and every
 * intermediate point segment visits lies between the endpoints. PAD is for the
 * rounding in screenX/screenY, which at magnification below 1 can otherwise
 * leave a seam at the edge of the clip.
 */
SeparationBrush.PAD = 2;

SeparationBrush.drawSegment = function (s, xa, ya, xb, yb, W) {
	var lo = (W >> 1) + SeparationBrush.PAD;
	var hi = W - (W >> 1) - 1 + SeparationBrush.PAD;
	var x0 = Math.min(xa, xb) - lo;
	var y0 = Math.min(ya, yb) - lo;
	var x1 = Math.max(xa, xb) + hi;
	var y1 = Math.max(ya, yb) + hi;
	if (x0 < 0) { x0 = 0; }
	if (y0 < 0) { y0 = 0; }
	if (x1 > s.w - 1) { x1 = s.w - 1; }
	if (y1 > s.h - 1) { y1 = s.h - 1; }
	if (x1 < x0 || y1 < y0) { return; }
	s.view.draw(x0, y0, x1 - x0 + 1, y1 - y0 + 1);
};

// A finished stroke goes on the stack as an int[] of pixel indices. A stroke that
// painted nothing does not, so CTRL+Z always takes back something visible.
SeparationBrush.endStroke = function (s, rec) {
	if (rec.length == 0) { return 0; }
	var arr = Packages.java.lang.reflect.Array.newInstance(Packages.java.lang.Integer.TYPE, rec.length);
	for (var i = 0; i < rec.length; i++) { arr[i] = rec[i]; }
	s.stack.push(arr);
	s.strokes++;
	return rec.length;
};

// Exactly the pixels one stroke painted: cut layer back to 0, view pixel back to
// the pristine copy.
SeparationBrush.undo = function (s) {
	if (s.stack.isEmpty()) { return 0; }
	var arr = s.stack.pop();
	for (var i = 0; i < arr.length; i++) {
		var idx = arr[i];
		s.cp.set(idx, 0);
		s.vp.set(idx, s.pristine[idx]);
	}
	s.undoneStrokes++;
	s.undonePixels += arr.length;
	return arr.length;
};

/* WARMED BEFORE IT IS ATTACHED, so the operator's first stroke is not the one
 * that waits. The engine compiles a function, and links each Java call in it,
 * the first time it runs: measured headless, the first stroke cost 290 ms and
 * the first undo 45 ms under Nashorn, against 17 to 31 ms and 8 ms after.
 * Quality check's grid does the same for its click.
 *
 * TWO PARTS, AND NEITHER TOUCHES WHAT THE OPERATOR WILL CUT.
 *  1. The painting code - segment, stamp, drawSegment, endStroke, undo - on a
 *     scratch state of the same Java types, 8 px square, mask all 255, so every
 *     branch that paints runs. The real view, mask, cut layer and undo stack are
 *     never passed in.
 *  2. The handlers themselves, on the real window, at a pixel whose stamp lies
 *     wholly OUTSIDE the mask: stamp skips every pixel there, so nothing is
 *     painted, nothing is cut and an empty stroke is not put on the stack (see
 *     endStroke). A press, a drag, a release, a move, and a key that is not
 *     CTRL+Z, which the key handler leaves alone. Skipped when no corner of the
 *     picture qualifies.
 * The counters the handlers keep are put back afterwards, and anything recorded
 * through fail() is dropped. Speed only, so it can never stop an attach.
 */
SeparationBrush.clearAt = function (s, x, y, W) {
	var x0 = x - (W >> 1);
	var y0 = y - (W >> 1);
	for (var yy = y0; yy < y0 + W; yy++) {
		for (var xx = x0; xx < x0 + W; xx++) {
			if (xx < 0 || yy < 0 || xx >= s.w || yy >= s.h) { continue; }
			if (s.mp.get(xx, yy) == 255) { return false; }
		}
	}
	return true;
};

SeparationBrush.warm = function (s, c, h, k, errKey) {
	var B = SeparationBrush;
	try {
		var n = 8;
		var f = {};
		f.vp = new Packages.ij.process.ColorProcessor(n, n);
		f.view = new Packages.ij.ImagePlus("", f.vp);
		f.mp = new Packages.ij.process.ByteProcessor(n, n);
		f.mp.setValue(255);
		f.mp.fill();
		f.cp = new Packages.ij.process.ByteProcessor(n, n);
		f.w = n;
		f.h = n;
		f.paint = s.paint;
		var fpx = f.vp.getPixels();
		f.pristine = Packages.java.util.Arrays.copyOf(fpx, fpx.length);
		f.stack = new Packages.java.util.ArrayDeque();
		f.painted = 0;
		f.strokes = 0;
		f.undoneStrokes = 0;
		f.undonePixels = 0;
		var rec = [];
		B.segment(f, 1, 1, 6, 5, rec, B.WIDTH);
		B.segment(f, 6, 1, 1, 5, rec, B.WIDE);
		B.drawSegment(f, 1, 1, 6, 5, B.WIDTH);
		B.endStroke(f, rec);
		B.undo(f);
	} catch (scratchErr) {}

	var kept = [s.painted, s.strokes, s.undoneStrokes, s.undonePixels, s.events, s.totalMicros, s.maxMicros];
	try {
		var corners = [[0, 0], [s.w - 1, 0], [0, s.h - 1], [s.w - 1, s.h - 1]];
		var sx = -1;
		var sy = -1;
		for (var i = 0; i < corners.length && sx < 0; i++) {
			var cx = c.screenX(corners[i][0]);
			var cy = c.screenY(corners[i][1]);
			var ox = c.offScreenX(cx);
			var oy = c.offScreenY(cy);
			if (B.clearAt(s, ox, oy, B.WIDTH)) { sx = cx; sy = cy; }
		}
		if (sx >= 0) {
			var ME = Packages.java.awt.event.MouseEvent;
			var when = Packages.java.lang.System.currentTimeMillis();
			h.mousePressed(new ME(c, ME.MOUSE_PRESSED, when, 0, sx, sy, 1, false));
			h.mouseDragged(new ME(c, ME.MOUSE_DRAGGED, when, 0, sx, sy, 1, false));
			h.mouseReleased(new ME(c, ME.MOUSE_RELEASED, when, 0, sx, sy, 1, false));
			h.mouseMoved(new ME(c, ME.MOUSE_MOVED, when, 0, sx, sy, 0, false));
		}
		var KE = Packages.java.awt.event.KeyEvent;
		k.keyPressed(new KE(c, KE.KEY_PRESSED, Packages.java.lang.System.currentTimeMillis(), 0, KE.VK_A, KE.CHAR_UNDEFINED));
		k.keyReleased(new KE(c, KE.KEY_RELEASED, Packages.java.lang.System.currentTimeMillis(), 0, KE.VK_A, KE.CHAR_UNDEFINED));
	} catch (handlerErr) {}
	s.painted = kept[0];
	s.strokes = kept[1];
	s.undoneStrokes = kept[2];
	s.undonePixels = kept[3];
	s.events = kept[4];
	s.totalMicros = kept[5];
	s.maxMicros = kept[6];
	B.save(s);
	var props = s.view.getProperties();
	if (props != null) { props.remove(errKey); }
};

/* THE TAKEOVER. Returns "attached", or the reason it did not.
 *
 * The canvas comes off its own mouse and mouse-motion listener lists and the
 * brush goes in its place, so no tool sees a click on this window. Presses and
 * drags paint, at WIDE px while ALT is held and WIDTH px otherwise; with SPACE
 * held they go to the canvas, which pans. Moves only tell the canvas where the
 * mouse is, so + zooms about it. Enter, exit and click reach nothing.
 *
 * Keys: the brush's key listener goes AHEAD of ImageJ's on the canvas and on the
 * window, and ImageJ.keyPressed returns at once for a consumed event. CTRL+Z or
 * CMD+Z is consumed, pressed or released, and undoes one stroke; with SHIFT it is
 * consumed and ignored, since there is no redo. Every other key is left alone,
 * which is what keeps zoom and SPACE-drag working.
 *
 * An exception inside a listener is swallowed by the event thread, so each
 * listener records the first one caught, for error() to report. Focus is
 * requested on every press, so the window has the keyboard after a stroke.
 */
SeparationBrush.attach = function (viewID, maskID, cutID, paintRGB) {
	var B = SeparationBrush;
	var s = B.state(viewID, maskID, cutID, paintRGB);
	if (s == null) { return "no image"; }
	if (s.view.getBitDepth() != 24) { return "the view is not RGB"; }
	if (s.mask.getBitDepth() != 8) { return "the mask is not 8-bit"; }
	if (s.cut.getBitDepth() != 8) { return "the cut layer is not 8-bit"; }
	if (s.mask.getWidth() != s.w || s.mask.getHeight() != s.h) { return "the mask is not the size of the view"; }
	if (s.cut.getWidth() != s.w || s.cut.getHeight() != s.h) { return "the cut layer is not the size of the view"; }
	if (s.view.getProperty(B.KEY + "ml") != null) { return "already attached"; }
	var c = s.view.getCanvas();
	if (c == null) { return "no canvas"; }
	var win = s.view.getWindow();
	var ijf = Packages.ij.IJ.getInstance();
	var seg = B.segment;
	var drawSeg = B.drawSegment;
	var endStroke = B.endStroke;
	var undo = B.undo;
	var save = B.save;
	var sys = B.SYS;
	var ij = Packages.ij.IJ;
	var errKey = B.KEY + "error";
	var vkZ = B.KE.VK_Z;
	var cmdMask = B.IE.CTRL_DOWN_MASK | B.IE.META_DOWN_MASK;
	var shiftMask = B.IE.SHIFT_DOWN_MASK;
	/* The width this event paints at, read off the event itself rather than
	 * tracked as state, so ALT pressed or released part way through a drag takes
	 * effect on the next point with nothing to get out of step.
	 */
	var altMask = B.IE.ALT_DOWN_MASK;
	var widthFor = function (e) {
		if ((e.getModifiersEx() & altMask) != 0) { return B.WIDE; }
		return B.WIDTH;
	};
	var last = { x: 0, y: 0, pass: false, down: false, rec: [] };
	var clock = function (t0) {
		var dt = (sys.nanoTime() - t0) / 1000;
		s.events++;
		s.totalMicros += dt;
		if (dt > s.maxMicros) { s.maxMicros = dt; }
	};
	var fail = function (err) {
		if (s.view.getProperty(errKey) == null) { s.view.setProperty(errKey, "" + err); }
	};
	var isUndoKey = function (e) {
		return e.getKeyCode() == vkZ && (e.getModifiersEx() & cmdMask) != 0;
	};
	var h = {
		mousePressed: function (e) {
			var t0 = sys.nanoTime();
			try {
				c.requestFocus();
				if (ij.spaceBarDown()) { last.pass = true; c.mousePressed(e); return; }
				last.pass = false;
				last.down = true;
				s.paint = B.paintOf(s.view, s.paint);
				last.rec = [];
				var x = c.offScreenX(e.getX());
				var y = c.offScreenY(e.getY());
				var pw = widthFor(e);
				seg(s, x, y, x, y, last.rec, pw);
				last.x = x;
				last.y = y;
				drawSeg(s, x, y, x, y, pw);
				clock(t0);
			} catch (err) { fail(err); }
		},
		mouseDragged: function (e) {
			var t0 = sys.nanoTime();
			try {
				if (last.pass) { c.mouseDragged(e); return; }
				if (!last.down) { return; }
				var x = c.offScreenX(e.getX());
				var y = c.offScreenY(e.getY());
				var dw = widthFor(e);
				//Held before last.x/last.y move, so the box covers where the
				//stroke came FROM as well as where it got to.
				var fx = last.x;
				var fy = last.y;
				seg(s, fx, fy, x, y, last.rec, dw);
				last.x = x;
				last.y = y;
				drawSeg(s, fx, fy, x, y, dw);
				clock(t0);
			} catch (err) { fail(err); }
		},
		mouseReleased: function (e) {
			try {
				if (last.pass) { c.mouseReleased(e); last.pass = false; return; }
				if (last.down) { endStroke(s, last.rec); last.down = false; last.rec = []; }
				save(s);
			} catch (err) { fail(err); }
		},
		mouseMoved: function (e) {
			try {
				var sx = e.getX();
				var sy = e.getY();
				c.setCursor(sx, sy, c.offScreenX(sx), c.offScreenY(sy));
			} catch (err) { fail(err); }
		},
		mouseClicked: function (e) {},
		mouseEntered: function (e) {},
		mouseExited: function (e) {}
	};
	var k = {
		keyPressed: function (e) {
			try {
				if (!isUndoKey(e)) { return; }
				e.consume();
				if (last.down) { return; }
				if ((e.getModifiersEx() & shiftMask) != 0) { return; }
				/* STAYS A WHOLE-CANVAS REPAINT, deliberately. An undo restores a whole
				 * stroke, whose pixels can span the image, and it fires once per key
				 * press rather than once per drag event. A clipped repaint here would
				 * need the stroke bounding box for no gain worth having.
				 */
				if (undo(s) > 0) { s.view.updateAndDraw(); }
				save(s);
			} catch (err) { fail(err); }
		},
		keyReleased: function (e) {
			try { if (isUndoKey(e)) { e.consume(); } } catch (err) { fail(err); }
		},
		keyTyped: function (e) {}
	};
	B.warm(s, c, h, k, errKey);
	var ml = new Packages.java.awt.event.MouseListener(h);
	var mml = new Packages.java.awt.event.MouseMotionListener(h);
	var kl = new Packages.java.awt.event.KeyListener(k);
	c.removeMouseListener(c);
	c.removeMouseMotionListener(c);
	c.addMouseListener(ml);
	c.addMouseMotionListener(mml);
	var comps = [c, win];
	for (var i = 0; i < comps.length; i++) {
		var comp = comps[i];
		if (comp == null) { continue; }
		var hadIJ = ijf != null && B.isIn(comp.getKeyListeners(), ijf);
		if (hadIJ) { comp.removeKeyListener(ijf); }
		comp.addKeyListener(kl);
		if (hadIJ) { comp.addKeyListener(ijf); }
	}
	s.view.setProperty(B.KEY + "ml", ml);
	s.view.setProperty(B.KEY + "mml", mml);
	s.view.setProperty(B.KEY + "kl", kl);
	B.put(s.view, "paint", paintRGB & 0xffffff);
	return "attached";
};

/* THE PICTURE UNDER THE CUTS, BRIGHTENED OR DIMMED (the paint
 * screen's brightness buttons). The picture as
 * first drawn is kept on the view the first time ("original", copied from the
 * pristine copy, which holds no paint), and every call starts from it: each of
 * R, G and B times 1 / factor, through one lookup table
 * (ColorProcessor.applyTable, compiled speed), clipped at 255. A factor over 1
 * dims. Factor 1 is the original exactly. The result becomes the pristine copy
 * and the view, and every cut on the undo stack is painted back over it, so the
 * strokes and CTRL+Z both survive. The arrays are written in place: the
 * listeners hold them, not copies.
 *
 * On a picture drawn from a stretch, 1 / factor moves its top as a press
 * does (the macros' BrightPressRange) for every pixel the stretch did not
 * clip: the stretch maps its floor to 0. A dimmed pixel the stretch clipped
 * stays at its clipped value, scaled.
 *
 * Called by the screen's window on the event thread, as the strokes run, so it
 * cannot land part way through one, and by the macro once after attach, to open
 * at the step the last image was left on. Returns "brightened", or the reason it
 * did not.
 */
SeparationBrush.brighten = function (viewID, factor) {
	var B = SeparationBrush;
	var view = B.WM.getImage(viewID);
	if (view == null) { return "no image"; }
	if (view.getBitDepth() != 24) { return "the view is not RGB"; }
	var pr = view.getProperty(B.KEY + "pristine");
	if (pr == null) { return "not attached"; }
	if (!(factor > 0)) { return "no such brightness step: " + factor; }
	var org = view.getProperty(B.KEY + "original");
	if (org == null) {
		org = Packages.java.util.Arrays.copyOf(pr, pr.length);
		view.setProperty(B.KEY + "original", org);
	}
	B.SYS.arraycopy(org, 0, pr, 0, pr.length);
	if (factor != 1) {
		var lut = Packages.java.lang.reflect.Array.newInstance(Packages.java.lang.Integer.TYPE, 256);
		for (var i = 0; i < 256; i++) { lut[i] = Math.min(255, Math.round(i / factor)) | 0; }
		new Packages.ij.process.ColorProcessor(view.getWidth(), view.getHeight(), pr).applyTable(lut);
	}
	var vp = view.getProcessor();
	B.SYS.arraycopy(pr, 0, vp.getPixels(), 0, pr.length);
	B.paintCuts(view, vp);
	view.updateAndDraw();
	return "brightened";
};

/* The paint color from the next stroke on, and every cut already made redrawn
 * in it. Returns "recolored", or the reason it did not.
 */
SeparationBrush.recolor = function (viewID, paintRGB) {
	var B = SeparationBrush;
	var view = B.WM.getImage(viewID);
	if (view == null) { return "no image"; }
	if (view.getProperty(B.KEY + "pristine") == null) { return "not attached"; }
	B.put(view, "paint", paintRGB & 0xffffff);
	B.paintCuts(view, view.getProcessor());
	view.updateAndDraw();
	return "recolored";
};

// Every pixel on the undo stack, which is every cut, in the current paint. The
// records are disjoint (see stamp), so this is the cut layer exactly.
SeparationBrush.paintCuts = function (view, vp) {
	var B = SeparationBrush;
	var st = view.getProperty(B.KEY + "stack");
	if (st == null) { return 0; }
	var paint = B.paintOf(view, 0xffff00ff);
	var n = 0;
	var it = st.iterator();
	while (it.hasNext()) {
		var arr = it.next();
		for (var i = 0; i < arr.length; i++) { vp.set(arr[i], paint); }
		n += arr.length;
	}
	return n;
};

// Puts the window's own handling back. Returns "detached", or the reason it
// could not: "no image" or "no canvas" when the window was closed first.
SeparationBrush.detach = function (viewID) {
	var B = SeparationBrush;
	var view = B.WM.getImage(viewID);
	if (view == null) { return "no image"; }
	var c = view.getCanvas();
	if (c == null) { return "no canvas"; }
	var ml = view.getProperty(B.KEY + "ml");
	var mml = view.getProperty(B.KEY + "mml");
	var kl = view.getProperty(B.KEY + "kl");
	if (ml != null) { c.removeMouseListener(ml); }
	if (mml != null) { c.removeMouseMotionListener(mml); }
	if (kl != null) {
		c.removeKeyListener(kl);
		var win = view.getWindow();
		if (win != null) { win.removeKeyListener(kl); }
	}
	if (!B.isIn(c.getMouseListeners(), c)) { c.addMouseListener(c); }
	if (!B.isIn(c.getMouseMotionListeners(), c)) { c.addMouseMotionListener(c); }
	var props = view.getProperties();
	if (props != null) {
		props.remove(B.KEY + "ml");
		props.remove(B.KEY + "mml");
		props.remove(B.KEY + "kl");
	}
	return "detached";
};

// The first exception a listener caught, or "" if none did.
SeparationBrush.error = function (viewID) {
	var view = SeparationBrush.WM.getImage(viewID);
	if (view == null) { return "no image"; }
	var v = view.getProperty(SeparationBrush.KEY + "error");
	if (v == null) { return ""; }
	return "" + v;
};
