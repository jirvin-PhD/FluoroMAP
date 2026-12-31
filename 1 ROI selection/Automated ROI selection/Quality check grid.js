//////////////////////////////////////////////////////////////////////////////
// FluoroMAP - Quality check grid
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// ONE PICTURE PER PAGE, NOT ONE WINDOW PER CELL. Quality check opens a page of
// cells hidden, styles each one for appraisal, and hands their IDs to build(),
// which renders every cell to RGB, scales them all by ONE shared factor, and
// lays them out as tiles of a single grid image the size QualityPage.size()
// gives. The outline saved with each cell is burned in on top, and every tile
// carries a scale bar in the strip along its bottom. Quality check saves each
// page to disk.
//
// THE PAGE IS SHOWN IN A WINDOW OF ITS OWN (QualityPage, at the end of this
// file), built as Smart settings' round is: the page
// panels above, a strip of buttons below, centred and as large as the screen
// allows. The window reads the saved page and owns the click on it; nothing of
// the page comes on screen in ImageJ, and no ImageJ window's mouse is taken
// over. QualityPage needs "Thresholding windows.js" evaluated first; the rest of
// this file does not.
//
// SEPARATING A CELL USES THE BRUSH ITSELF. separationView() draws the picture
// and the mask Cell separation's brush paints on, and particles() finds the
// cells left once the cut is taken out. The brush file is unchanged.
//
// LOADED, NEVER RUN. Quality check reads this file once per run, from the root
// the main menu passes it, and evaluates it with one call appended. Evaluated on
// its own it defines QualityGrid and QualityPage and does nothing else. Keep it
// that way: anything else at the top level would run on every call.
//
// NOTHING SURVIVES BETWEEN EVALUATIONS BUT WHAT IS KEPT ON THE IMAGES OR IN THE
// ANSWER. The tile rectangles are a property of the grid's ImagePlus, under
// "FluoroMAP.qc.", as a string, because each call is a fresh evaluation; the
// page window hands its marks back in its answer.
//
// WRITTEN TO THE INTERSECTION OF RHINO AND NASHORN, as the brush is: var only,
// Packages.* rather than Java.type, interface adapters built from object literals
// with every method present, and pure ASCII. Where an int and a float overload
// share an arity Rhino calls the float one, so every Java call here has one
// overload at its arity, or is given an argument only one overload can take.
//////////////////////////////////////////////////////////////////////////////

var QualityGrid = {};

QualityGrid.WM = Packages.ij.WindowManager;
QualityGrid.KEY = "FluoroMAP.qc.";

// Layout, in grid pixels. The page window shows the grid at 100%, so these are
// screen pixels.
QualityGrid.GAP = 6;        // between tiles, and round the edge of the grid
QualityGrid.PAD = 4;        // inside a tile, round the picture
QualityGrid.STRIP = 20;     // along the bottom of each tile, for the scale bar
QualityGrid.BAR_H = 3;      // the bar's thickness
QualityGrid.FONT = 12;      // the bar's label
QualityGrid.OUTLINE = 2;    // the burned-in outline's width

QualityGrid.GAP_RGB = 0x404040;

/* WHAT AN IMAGE WINDOW ADDS ROUND ITS PICTURE, for the separation screen's
 * window (placeWork): borders, the title bar and ImageJ's info line.
 * ESTIMATES, not measurements, and the only two numbers to change if that
 * window ever runs off the screen or leaves a margin.
 */
QualityGrid.WIN_W = 40;
QualityGrid.WIN_H = 90;

// The largest zoom the separation screen uses on a small cell
QualityGrid.MAX_ZOOM = 8;

QualityGrid.str = function (imp, name) {
	var v = imp.getProperty(QualityGrid.KEY + name);
	if (v == null) { return ""; }
	return "" + v;
};

QualityGrid.put = function (imp, name, value) {
	imp.setProperty(QualityGrid.KEY + name, "" + value);
};

// 1, 2 and 5 times a power of ten, the lengths a bar shortens through when the
// one asked for will not fit in a tile. Each candidate is rounded to twelve
// significant figures, because a power of ten built from a logarithm is not
// exact: niceBelow(10) came back as 5.000000000000001.
QualityGrid.niceBelow = function (v) {
	var p = Math.pow(10, Math.floor(Math.log(v) / Math.LN10));
	var steps = [5, 2, 1, 0.5];
	for (var i = 0; i < steps.length; i++) {
		var cand = parseFloat((steps[i] * p).toPrecision(12));
		if (cand < v) { return cand; }
	}
	return parseFloat((p / 5).toPrecision(12));
};

// A length as its label shows it: no trailing zeros, at most three decimals.
QualityGrid.lengthText = function (v) {
	var t = "" + (Math.round(v * 1000) / 1000);
	return t;
};

/* THE CELL AS THE SCREEN WOULD PAINT IT, read straight off the image at the
 * display ranges the macro just set. The selection goes and the overlay is
 * hidden, so the outline is not drawn twice.
 *
 * PAINTED BY THE COMPOSITE RENDER (Composite render.groovy), the
 * instance Quality check loads: each channel painted alone
 * through its own LUT and range, the colours summed as ImageJ's composite sums
 * them, then the whole cell scaled down once so the 99.5th percentile of each
 * pixel's largest component inside the outline (overlay entry 0; the whole
 * picture without one) is 255 (never brightened), and a pixel still past 255
 * scaled down whole, keeping its hue. ImageJ's composite clips each component
 * on its own, so where two channels are bright every mix turns yellow or
 * white: a pink cluster over an orange cell went yellow-white. A cell no
 * channel pushes past full brightness is exactly ImageJ's sum.
 */
QualityGrid.render = function (imp) {
	imp.deleteRoi();
	imp.setHideOverlay(true);
	var r = Packages.ij.IJ.getProperty("fluoromap.composite.obj");
	if (r == null) { throw "the composite render is not loaded"; }
	var ov = imp.getOverlay();
	var roi = (ov != null && ov.size() > 0) ? ov.get(0) : null;
	return r.auto(imp, roi);
};

/* A cell's outline burned in: yellow, OUTLINE wide, over a black stroke one
 * pixel wider each side, so it stands clear over any colour the cell is,
 * yellow included.
 */
QualityGrid.drawOutline = function (ip, roi) {
	var Q = QualityGrid;
	var Color = Packages.java.awt.Color;
	ip.setColor(Color.black);
	ip.setLineWidth(Q.OUTLINE + 2);
	roi.drawPixels(ip);
	ip.setColor(Color.yellow);
	ip.setLineWidth(Q.OUTLINE);
	roi.drawPixels(ip);
	ip.setLineWidth(1);
};

/* An outline's parts, each a closed polygon in the cell's own pixels. One for
 * every outline Segmentation traces; a selection drawn by hand with Shift or Alt
 * held can have several parts or a hole, and its points read as one polygon run
 * from one part to the next, which drew a line joining them.
 */
QualityGrid.partsOf = function (roi) {
	if (roi.getType() != Packages.ij.gui.Roi.COMPOSITE) { return [roi.getFloatPolygon()]; }
	var parts = roi.getRois();
	var out = [];
	for (var i = 0; i < parts.length; i++) { out.push(parts[i].getFloatPolygon()); }
	return out;
};

/* THE PAGE. Returns "built", or the reason it was not. Marks are never drawn
 * into it: the page window paints them over it (QualityPage.paint).
 *
 * gridID   an RGB image the size QualityPage.size() gave, made by the macro
 * ids      the page's cells, as comma-separated image IDs, in manifest order;
 *          each already styled for appraisal and hidden in batch mode
 * bar      the scale bar's length, in microns; 0 or less draws none
 *
 * EVERY CELL IS SCALED BY THE SAME FACTOR, in microns, so a cell twice the size
 * of another shows twice the size. The factor is the largest at which every cell
 * on the page fits its tile, over every column count; the column count that
 * allows the largest factor is the layout. A page where any cell carries no
 * calibration is scaled in pixels instead, and its bars are labelled in pixels.
 *
 * THE CELL IMAGES ARE CHANGED (see render). The macro closes them straight
 * after, unsaved.
 */
QualityGrid.build = function (gridID, ids, bar) {
	var Q = QualityGrid;
	var Color = Packages.java.awt.Color;
	var grid = Q.WM.getImage(gridID);
	if (grid == null) { return "no grid"; }
	if (grid.getBitDepth() != 24) { return "the grid is not RGB"; }
	var parts = ("" + ids).split(",");
	var n = parts.length;

	var cells = [];
	var calibrated = true;
	for (var i = 0; i < n; i++) {
		var imp = Q.WM.getImage(parseInt(parts[i], 10));
		if (imp == null) { return "no image for cell " + (i + 1) + " of the page"; }
		var c = {};
		var ov = imp.getOverlay();
		c.polys = (ov != null && ov.size() > 0) ? Q.partsOf(ov.get(0)) : [];
		var cal = imp.getCalibration();
		var unit = "" + cal.getUnit();
		if (unit == "pixel" || unit == "pixels" || unit == "") { calibrated = false; }
		c.pw = cal.pixelWidth;
		c.ph = cal.pixelHeight;
		c.w = imp.getWidth();
		c.h = imp.getHeight();
		c.rgb = Q.render(imp);
		cells.push(c);
	}
	if (!calibrated) {
		for (var i = 0; i < n; i++) { cells[i].pw = 1; cells[i].ph = 1; }
	}

	var W = grid.getWidth();
	var H = grid.getHeight();
	var best = null;
	for (var cols = 1; cols <= n; cols++) {
		var rows = Math.ceil(n / cols);
		var tw = Math.floor((W - Q.GAP * (cols + 1)) / cols);
		var th = Math.floor((H - Q.GAP * (rows + 1)) / rows);
		var aw = tw - 2 * Q.PAD;
		var ah = th - Q.STRIP - 2 * Q.PAD;
		if (aw < 8 || ah < 8) { continue; }
		var s = -1;
		for (var i = 0; i < n; i++) {
			var si = Math.min(aw / (cells[i].w * cells[i].pw), ah / (cells[i].h * cells[i].ph));
			if (s < 0 || si < s) { s = si; }
		}
		if (best == null || s > best.s) {
			best = { cols: cols, rows: rows, tw: tw, th: th, aw: aw, ah: ah, s: s };
		}
	}
	if (best == null) { return "the screen is too small for " + n + " cells at a time"; }

	var gp = grid.getProcessor();
	gp.resetRoi();
	gp.setColor(new Color(Q.GAP_RGB));
	gp.fill();

	/* The bar is the same on every tile, since the scale is. Shortened through
	 * 5, 2 and 1 times a power of ten until it fits beside its label, and the
	 * label always says the length drawn, never the length asked for.
	 */
	var barLen = bar;
	var barPx = 0;
	var barText = "";
	var font = new Packages.java.awt.Font("SansSerif", Packages.java.awt.Font.PLAIN, Q.FONT);
	gp.setFont(font);
	gp.setAntialiasedText(true);
	var unitText = calibrated ? String.fromCharCode(181) + "m" : "px";
	if (barLen > 0) {
		for (var guard = 0; guard < 40; guard++) {
			barPx = Math.max(1, Math.round(barLen * best.s));
			barText = Q.lengthText(barLen) + " " + unitText;
			if (barPx + 6 + gp.getStringWidth(barText) <= best.aw) { break; }
			barLen = Q.niceBelow(barLen);
		}
	}

	var tiles = [];
	for (var i = 0; i < n; i++) {
		var c = cells[i];
		var tx = Q.GAP + (i % best.cols) * (best.tw + Q.GAP);
		var ty = Q.GAP + Math.floor(i / best.cols) * (best.th + Q.GAP);
		tiles.push(tx + "," + ty + "," + best.tw + "," + best.th);
		gp.setColor(Color.black);
		gp.setRoi(tx, ty, best.tw, best.th);
		gp.fill();
		gp.resetRoi();

		var dw = Math.max(1, Math.round(c.w * c.pw * best.s));
		var dh = Math.max(1, Math.round(c.h * c.ph * best.s));
		c.rgb.setInterpolationMethod(Packages.ij.process.ImageProcessor.BILINEAR);
		var scaled = c.rgb.resize(dw, dh, true);
		var dx = tx + Q.PAD + Math.floor((best.aw - dw) / 2);
		var dy = ty + Q.PAD + Math.floor((best.ah - dh) / 2);
		gp.insert(scaled, dx, dy);

		/* The outline from the cell's own overlay, scaled point by point with
		 * the picture. Traced outlines run along pixel edges, 0 to the width, so
		 * the same factor carries them onto the scaled picture's edges.
		 */
		for (var p = 0; p < c.polys.length; p++) {
			var poly = c.polys[p];
			var sx = dw / c.w;
			var sy = dh / c.h;
			var fp = new Packages.ij.process.FloatPolygon();
			for (var k = 0; k < poly.npoints; k++) {
				fp.addPoint(dx + poly.xpoints[k] * sx, dy + poly.ypoints[k] * sy);
			}
			var outline = new Packages.ij.gui.PolygonRoi(fp, Packages.ij.gui.Roi.POLYGON);
			Q.drawOutline(gp, outline);
		}

		if (barText != "") {
			var bx = tx + Q.PAD;
			var by = ty + best.th - Math.floor(Q.STRIP / 2) - 1;
			gp.setColor(Color.white);
			gp.setRoi(bx, by, barPx, Q.BAR_H);
			gp.fill();
			gp.resetRoi();
			gp.drawString(barText, bx + barPx + 6, by + Math.floor(Q.FONT / 2) + 2);
		}
	}

	Q.put(grid, "tiles", tiles.join(";"));
	Q.put(grid, "scale", best.s);
	Q.put(grid, "bar", barText);
	return "built";
};

// The tile rectangles build() laid out, for the macro to keep with the page.
QualityGrid.tilesOf = function (gridID) {
	var grid = QualityGrid.WM.getImage(gridID);
	if (grid == null) { return "no image"; }
	return QualityGrid.str(grid, "tiles");
};

/* THE SEPARATION SCREEN'S PICTURE AND MASK, for one cell marked separate.
 * Returns "ready", or the reason not.
 *
 * cellID   the cell, styled for appraisal, hidden
 * viewID   an RGB image the cell's size: gets the cell, its outline in yellow
 *          at 2 px and the size disc, as Cell separation's screen draws them
 * maskID   an 8-bit image the cell's size: gets 255 inside the outline, which is
 *          where the brush may paint
 * minPx    the size cutoff, in pixels, which the disc shows
 *
 * The mask is the outline filled, which for a traced outline is exactly the
 * pixels Analyze Particles found the cell as.
 */
QualityGrid.separationView = function (cellID, viewID, maskID, minPx) {
	var Q = QualityGrid;
	var Color = Packages.java.awt.Color;
	var cell = Q.WM.getImage(cellID);
	var view = Q.WM.getImage(viewID);
	var mask = Q.WM.getImage(maskID);
	if (cell == null || view == null || mask == null) { return "no image"; }
	if (view.getBitDepth() != 24) { return "the view is not RGB"; }
	if (mask.getBitDepth() != 8) { return "the mask is not 8-bit"; }
	var w = cell.getWidth();
	var h = cell.getHeight();
	if (view.getWidth() != w || view.getHeight() != h || mask.getWidth() != w || mask.getHeight() != h) {
		return "the view or the mask is not the cell's size";
	}
	var ov = cell.getOverlay();
	if (ov == null || ov.size() == 0) { return "the cell has no outline"; }
	var roi = ov.get(0);

	var vp = view.getProcessor();
	vp.insert(Q.render(cell), 0, 0);
	Q.drawOutline(vp, roi);
	var d = 2 * Math.sqrt(minPx / Math.PI);
	var m = Math.round(w * 0.02);
	vp.setColor(Color.white);
	vp.fill(new Packages.ij.gui.OvalRoi(m, m, d, d));

	var mp = mask.getProcessor();
	mp.setValue(255);
	mp.fill(roi);
	return "ready";
};

/* The separation screen's window, zoomed to the largest ImageJ zoom level that
 * fits right of the dialog column, up to MAX_ZOOM, and placed top right. A cell
 * is a crop, often a few hundred pixels, and painting a cut at 100% on that is
 * the hard way. The brush maps every press through the canvas, so it paints the
 * same pixels at any zoom. Returns the zoom, or the reason there is none.
 */
QualityGrid.placeWork = function (viewID, colW) {
	var Q = QualityGrid;
	var view = Q.WM.getImage(viewID);
	if (view == null) { return "no image"; }
	var win = view.getWindow();
	if (win == null) { return "no window"; }
	var ic = win.getCanvas();
	var ij = Packages.ij.IJ.getInstance();
	if (ij == null) { return "no ImageJ window"; }
	var m = Packages.ij.gui.GUI.getMaxWindowBounds(ij);
	var aw = m.width - colW - Q.WIN_W;
	var ah = m.height - Q.WIN_H;
	var iw = view.getWidth();
	var ih = view.getHeight();
	var IC = Packages.ij.gui.ImageCanvas;
	var mag = 1.0;
	for (var g = 0; g < 40; g++) {
		var up = IC.getHigherZoomLevel(mag);
		if (up <= mag || up > Q.MAX_ZOOM || iw * up > aw || ih * up > ah) { break; }
		mag = up;
	}
	for (var g = 0; g < 40; g++) {
		if (iw * mag <= aw && ih * mag <= ah) { break; }
		var dn = IC.getLowerZoomLevel(mag);
		if (dn >= mag) { break; }
		mag = dn;
	}
	ic.setMagnification(mag);
	ic.setSourceRect(new Packages.java.awt.Rectangle(0, 0, iw, ih));
	ic.setSize(Math.floor(iw * mag), Math.floor(ih * mag));
	win.pack();
	win.setLocation(m.x + m.width - win.getWidth(), m.y);
	return "" + mag;
};

/* THE CELLS LEFT ONCE THE CUT IS TAKEN OUT. Returns "<cells>|<cut pixels>".
 *
 * The cut layer is what the brush wrote: 255 where it painted, and it painted
 * only inside the mask. Nothing painted returns "0|0" and touches nothing, so
 * the caller can keep the cell as it was. Otherwise the cut comes off the mask
 * (Subtract clamps at 0, which on 0/255 masks is set difference, as Cell
 * separation's ApplyCuts relies on) and the particle analyzer finds every piece
 * of at least minPx pixels, 8-connected, as Cell separation's Analyze Particles
 * call does. Their outlines become the mask's overlay, in the analyzer's order,
 * for the macro to crop by.
 *
 * NO ROI MANAGER IS INVOLVED. The analyzer's OVERLAY option puts every particle
 * on the analyzed image's own overlay, replacing what was there (ij-1.54p), so
 * the batch-mode manager the rulebook warns about is never reached, and a fresh
 * results table keeps the system one out of it. It also runs headless, which a
 * manager does not.
 */
QualityGrid.particles = function (maskID, cutID, minPx) {
	var Q = QualityGrid;
	var mask = Q.WM.getImage(maskID);
	var cut = Q.WM.getImage(cutID);
	if (mask == null || cut == null) { return "no image"; }
	var cp = cut.getProcessor();
	var cutPx = cp.getHistogram()[255];
	if (cutPx == 0) { return "0|0"; }
	var mp = mask.getProcessor();
	var whole = mp.duplicate();
	mp.copyBits(cp, 0, 0, Packages.ij.process.Blitter.SUBTRACT);
	mp.setThreshold(255, 255, Packages.ij.process.ImageProcessor.NO_LUT_UPDATE);
	mask.setOverlay(new Packages.ij.gui.Overlay());
	var PA = Packages.ij.plugin.filter.ParticleAnalyzer;
	var pa = new PA(PA.SHOW_NONE | PA.OVERLAY, 0, new Packages.ij.measure.ResultsTable(), minPx, Packages.java.lang.Double.POSITIVE_INFINITY);
	pa.setHideOutputImage(true);
	pa.analyze(mask, mp);
	mp.resetThreshold();
	var ov = mask.getOverlay();
	var n = ov == null ? 0 : ov.size();
	if (n > 0) { mask.setOverlay(Q.keepHoles(ov, whole)); }
	return n + "|" + cutPx;
};

/* THE HOLES DRAWN IN THE SELECTION STAY OUT OF ITS PIECES. The analyzer gives a
 * piece's outer edge alone, so one round a hole the operator left out by hand
 * would take it back in. Each outline that covers pixels the selection never
 * held (whole, the mask before the cut) becomes the part of it the selection
 * held. Paint inside a piece is not a hole: it was the selection's, and the
 * piece keeps it, as before. An outline with none is passed on as it was, so
 * Segmentation's own selections, which have no holes, are cut as they always were.
 */
QualityGrid.keepHoles = function (ov, whole) {
	var out = new Packages.ij.gui.Overlay();
	var k;
	for (k = 0; k < ov.size(); k++) {
		var roi = ov.get(k);
		var inside = new Packages.ij.process.ByteProcessor(whole.getWidth(), whole.getHeight());
		inside.setValue(255);
		inside.fill(roi);
		var full = inside.getHistogram()[255];
		inside.copyBits(whole, 0, 0, Packages.ij.process.Blitter.AND);
		if (inside.getHistogram()[255] == full) {
			out.add(roi);
			continue;
		}
		inside.setThreshold(255, 255, Packages.ij.process.ImageProcessor.NO_LUT_UPDATE);
		out.add(new Packages.ij.plugin.filter.ThresholdToSelection().convert(inside));
	}
	return out;
};

/* THE PAGE'S WINDOW: the picture build() made, shown in a
 * window of its own built as Smart settings' round is - the note at the top,
 * the page under it at 100%, and a strip of buttons along the bottom - centred
 * on the screen and as large as the screen allows. Built from SmartRound,
 * FieldView and BenchView, so it is evaluated after "Thresholding windows.js",
 * which defines them; Quality check's PageCall evaluates both.
 *
 * A CLICK ON A TILE STEPS ITS MARK: once Reject (red), twice Separate (yellow:
 * two objects the outline did not split), a third time no mark. A mark is a
 * frame round the tile and a tab in its top left corner naming it, painted over
 * the page, never into it, so nothing of the cell is tinted and taking a mark
 * off puts back exactly the picture build() made. The tab is at the top: the
 * scale bar is along the bottom. Nothing here moves a file: the macro reads the
 * marks from the answer and records them.
 *
 * TWO STRIPS. While the settings are open (spec.settings), Selections per page
 * and Scale bar are dropdowns on the left, and a change answers the window at
 * once, so the macro draws the page again; the ways on are Draw next page
 * (blue) and Accept settings and draw all pages (green, rightmost). Above them
 * is a dropdown of colors per channel and Recolor channels (grey): a color
 * changed answers nothing, and the button answers so the macro draws the page
 * again in them. With two channels or more each also has a Hide or Show button
 * (grey, left of its name), which answers at once, as a setting changed does,
 * so the macro draws the page again without the channel or with it. The last
 * channel showing cannot be hidden: its press answers nothing, and the red line
 * under the note says why. Once accepted the dropdowns and those buttons are
 * gone and the way on is Next page (blue). Previous page (grey) is there from
 * the second page on, and the last page's one way on is Finish (green).
 *
 * THE SPEC: title, note, warning ("" none), page (the page's TIFF, a path),
 * tiles (as tilesOf gave them), marks (one character per tile: 0 none, 1
 * reject, 2 separate), settings, sizes (selections per page, the choices) and
 * size (the one in force, by position), bars (scale bar lengths, 0 none), bar
 * (by position) and unit (what a bar's length is in), channels (the name of each
 * color dropdown, [] for none), colorNames (their choices), colors (the choice
 * each opens on, by position) and hidden (1 for a channel hidden, 0 for one
 * shown, by position), first, last, labels: { previous, draw, accept, next,
 * finish, redraw, recolor, hide, show, lastShown (the red line), size, bar,
 * none, marks: ["", reject, separate] }, center, x, y, scripted.
 *
 * THE ANSWER, lines joined by "\n": button= (the button's label, or
 * labels.redraw for a dropdown changed or a channel's Hide or Show), marks=,
 * size= and bar= (by position; as the spec gave them once the settings are
 * closed), and colors= and hidden= (by position, comma-separated, likewise),
 * left out with no channels. CANCEL when the window is closed, HEADLESS with no
 * screen; a reason, and no window, when the page cannot be read or the marks do
 * not match its tiles. Enter is the blue button, or Finish on the last page.
 */
var QualityPage = {
	// Lines of note the window keeps room for, whatever the note says: every
	// page of a run is built at one size before its note is known
	NOTE_LINES: 2,
	// Round the window, inside the usable screen
	MARGIN: 8,
	// The most of a channel's name a color dropdown's label shows
	CHANNEL_CHARS: 28,
	// A hidden channel's name
	HIDDEN_INK: 0x8A8A8A,

	str: function(v) { return (v == null) ? "" : ("" + v); },

	// The mark colours, by state: 1 reject, the round's Refine downwards red; 2
	// separate, its Refine upwards yellow; and the ink on each tab
	markRgb: function(st) { return (st == 1) ? BenchView.MARKS[3] : BenchView.MARKS[2]; },
	markInk: function(st) { return (st == 1) ? BenchView.MARK_INK[3] : BenchView.MARK_INK[2]; },

	// The tiles build() laid out, as [{ x, y, w, h }]
	tiles: function(text) {
		var out = [];
		var t = this.str(text).split(";");
		for (var i = 0; i < t.length; i++) {
			var r = t[i].split(",");
			if (r.length != 4) continue;
			out.push({ x: parseInt(r[0], 10), y: parseInt(r[1], 10), w: parseInt(r[2], 10), h: parseInt(r[3], 10) });
		}
		return out;
	},

	// The head's height: the note's lines and the red line under them, in the
	// fonts FieldView paints a round's with
	headH: function() {
		var V = BenchView;
		var g = V.measurer();
		var fT = g.getFontMetrics(V.font(false, FieldView.NOTE_SIZE));
		var fN = g.getFontMetrics(V.font(false, 14));
		var h = V.PAD + this.NOTE_LINES * fT.getHeight() + 4 + fN.getHeight() + 8;
		g.dispose();
		return h;
	},

	/* WHAT A WINDOW ADDS ROUND ITS CONTENTS, measured: a frame made as
	 * FieldView.frame makes it, given its platform peer by addNotify and never
	 * shown, then disposed: a frame has no insets before its peer exists.
	 * The fallback, Windows 11's own, is used only where that
	 * gives none.
	 */
	insets: function() {
		var out = { left: 8, right: 8, top: 31, bottom: 8 };
		var f = null;
		try {
			f = new Packages.javax.swing.JFrame("FluoroMAP");
			f.setResizable(false);
			f.addNotify();
			var ins = f.getInsets();
			if (ins != null && ins.top > 0) out = { left: ins.left, right: ins.right, top: ins.top, bottom: ins.bottom };
		} catch (e) {}
		if (f != null) f.dispose();
		return out;
	},

	/* THE SIZE OF PAGE TO BUILD, as "width,height,top": the picture between
	 * the head and the strip of a window that fills the usable screen less
	 * MARGIN all round, and where that window's top goes. spec is a page's spec
	 * with the settings open and neither first nor last, so its strip holds
	 * every control a strip can.
	 */
	size: function(spec) {
		var area = Packages.java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
		var T = FieldView.state(spec);
		var stripH = this.strip(spec, T).getPreferredSize().height;
		var ins = this.insets();
		var M = this.MARGIN;
		var w = area.width - 2 * M - ins.left - ins.right;
		var h = area.height - 2 * M - ins.top - ins.bottom - this.headH() - stripH;
		return [Math.floor(w), Math.floor(h), area.y + M].join(",");
	},

	// The page read from its file, on the calling thread: { img, w, h, tiles },
	// or null when the file is not an RGB picture
	model: function(spec) {
		var BI = Packages.java.awt.image.BufferedImage;
		var imp = Packages.ij.IJ.openImage(this.str(spec.page));
		if (imp == null) return null;
		if (imp.getBitDepth() != 24) { imp.flush(); return null; }
		var ip = imp.getProcessor();
		var w = ip.getWidth(), h = ip.getHeight();
		var img = new BI(w | 0, h | 0, BI.TYPE_INT_RGB);
		img.setRGB(0, 0, w | 0, h | 0, ip.getPixels(), 0, w | 0);
		imp.flush();
		return { img: img, w: w, h: h, tiles: this.tiles(spec.tiles) };
	},

	// A label in a solid box inside q's top left corner, as the round's tab is
	// in the bottom left
	tab: function(g, q, label, colour, ink) {
		var V = BenchView;
		var awt = Packages.java.awt;
		var f = V.font(true, 13);
		g.setFont(f);
		var fm = g.getFontMetrics(f);
		var w = fm.stringWidth(label) + 10, h = fm.getHeight() + 4;
		g.setColor(new awt.Color(colour));
		g.fillRect(q.x | 0, q.y | 0, w | 0, h | 0);
		g.setColor(new awt.Color(ink));
		V.text(g, label, q.x + 5, q.y + 2 + fm.getAscent());
	},

	// The window's picture, drawn again into S.canvas: the note and the red
	// line, the page, and every mark over it
	paint: function(spec, M, S) {
		var V = BenchView;
		var awt = Packages.java.awt;
		var RH = awt.RenderingHints;
		var g = S.canvas.createGraphics();
		g.setRenderingHint(RH.KEY_TEXT_ANTIALIASING, RH.VALUE_TEXT_ANTIALIAS_ON);
		g.setColor(new awt.Color(V.BG));
		g.fillRect(0, 0, M.w | 0, S.headH | 0);
		var noteFont = V.font(false, FieldView.NOTE_SIZE);
		var fT = g.getFontMetrics(noteFont);
		var fN = g.getFontMetrics(V.font(false, 14));
		var notes = FieldView.wrap(spec.note, M.w - 2 * V.PAD, noteFont).slice(0, this.NOTE_LINES);
		g.setColor(new awt.Color(V.INK));
		g.setFont(noteFont);
		for (var i = 0; i < notes.length; i++) V.text(g, notes[i], V.PAD, V.PAD + fT.getAscent() + i * fT.getHeight());
		if (S.warn != "") {
			g.setColor(new awt.Color(V.RED));
			g.setFont(V.font(false, 14));
			V.text(g, S.warn, V.PAD, V.PAD + this.NOTE_LINES * fT.getHeight() + 4 + fN.getAscent());
		}
		g.drawImage(M.img, 0, S.headH | 0, null);
		for (var t = 0; t < M.tiles.length; t++) {
			var st = parseInt(S.marks.charAt(t), 10);
			if (!(st == 1 || st == 2)) continue;
			var r = M.tiles[t];
			var q = { x: r.x, y: r.y + S.headH, w: r.w, h: r.h };
			g.setColor(new awt.Color(this.markRgb(st)));
			V.frame(g, q, V.BORDER);
			this.tab(g, q, this.str(spec.labels.marks[st]), this.markRgb(st), this.markInk(st));
		}
		g.dispose();
	},

	// The tile under a point on the window's picture, or -1. The picture is
	// centred in its label, so the label's spare room comes off first
	hit: function(M, S, view, x, y) {
		var ox = Math.floor((view.getWidth() - S.canvas.getWidth()) / 2);
		var oy = Math.floor((view.getHeight() - S.canvas.getHeight()) / 2);
		var px = x - ox, py = y - oy - S.headH;
		for (var t = 0; t < M.tiles.length; t++) {
			if (BenchView.inside(M.tiles[t], px, py)) return t;
		}
		return -1;
	},

	// Steps tile t's mark: none, reject, separate, none
	cycle: function(S, t) {
		var now = (parseInt(S.marks.charAt(t), 10) + 1) % 3;
		S.marks = S.marks.substring(0, t) + now + S.marks.substring(t + 1);
	},

	/* A channel's Hide or Show: the grey button, as tall as the dropdown beside
	 * it, and one width whichever word it carries, so a press cannot move the
	 * strip's rows and every page of the run stays one size.
	 */
	showButton: function(spec, off) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var b = SmartRound.button(spec.labels.hide, 0, 13);
		b.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(0xA8A8A8), 1),
			sw.BorderFactory.createEmptyBorder(3, 10, 3, 10)));
		var wide = b.getPreferredSize();
		b.setText("" + spec.labels.show);
		var other = b.getPreferredSize();
		b.setPreferredSize(new awt.Dimension(Math.max(wide.width, other.width) | 0, wide.height | 0));
		b.setText("" + (off ? spec.labels.show : spec.labels.hide));
		return b;
	},

	/* THE COLOR ROWS, while the settings are open: a labelled dropdown per
	 * channel, each with its Hide or Show button when there are two channels or
	 * more, then Recolor channels. Started on a new row whenever the next would
	 * pass the width a window can have, so a window with many channels is taller,
	 * never wider than the screen; size() measures this same strip. Sets T.colors,
	 * T.hidden, T.buttons.channel0, channel1 and so on, and T.buttons.recolor.
	 */
	colorRows: function(spec, T, font) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var R = SmartRound;
		var V = BenchView;
		var FV = FieldView;
		var bg = new awt.Color(V.BG);
		var area = awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
		var ins = this.insets();
		var room = area.width - 2 * this.MARGIN - ins.left - ins.right - 2 * V.PAD;
		var out = new sw.JPanel();
		out.setLayout(new sw.BoxLayout(out, sw.BoxLayout.Y_AXIS));
		out.setBackground(bg);
		out.setBorder(sw.BorderFactory.createEmptyBorder(0, 0, 6, 0));
		var row = null, used = 0;
		var place = function(item) {
			var w = item.getPreferredSize().width + 12;
			if (row == null || used + w > room) {
				row = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 6, 2));
				row.setBackground(bg);
				row.setAlignmentX(0);
				out.add(row);
				used = 0;
			}
			row.add(item);
			used += w;
		};
		var names = [];
		for (var n = 0; n < spec.colorNames.length; n++) names.push(this.str(spec.colorNames[n]));
		T.colors = [];
		T.hidden = [];
		for (var c = 0; c < spec.channels.length; c++) {
			var name = this.str(spec.channels[c]);
			if (name.length > this.CHANNEL_CHARS) name = name.substring(0, this.CHANNEL_CHARS - 3) + "...";
			var box = new sw.JComboBox(R.strings(names));
			box.setFont(font);
			box.setMaximumRowCount(names.length | 0);
			if (spec.colors[c] >= 0 && spec.colors[c] < names.length) box.setSelectedIndex(spec.colors[c] | 0);
			var item = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 4, 0));
			item.setBackground(bg);
			var off = (spec.hidden[c] == 1);
			if (spec.channels.length > 1) {
				T.buttons["channel" + c] = this.showButton(spec, off);
				item.add(T.buttons["channel" + c]);
			}
			var who = FV.label(name + ":");
			if (off) who.setForeground(new awt.Color(this.HIDDEN_INK));
			item.add(who);
			item.add(box);
			place(item);
			T.colors.push(box);
			T.hidden.push(off);
		}
		T.buttons.recolor = R.button(spec.labels.recolor, 0, 15);
		place(T.buttons.recolor);
		return out;
	},

	/* THE STRIP: the settings' dropdowns on the left while they are open, the
	 * ways on on the right, the one most pressed rightmost but for Accept, which
	 * ends the settings, and the color rows above them. Sets T.buttons, T.size,
	 * T.bar, T.colors, T.hidden and T.enter, the button Enter presses.
	 */
	strip: function(spec, T) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var R = SmartRound;
		var V = BenchView;
		var FV = FieldView;
		var bg = new awt.Color(V.BG);
		var font = new awt.Font("SansSerif", awt.Font.PLAIN, 13);
		var left = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 6, 0));
		left.setBackground(bg);
		T.size = null;
		T.bar = null;
		T.colors = null;
		T.hidden = null;
		var rows = null;
		if (spec.settings === true && spec.channels != null && spec.channels.length > 0) rows = this.colorRows(spec, T, font);
		if (spec.settings === true) {
			var sizes = [];
			for (var k = 0; k < spec.sizes.length; k++) sizes.push("" + Math.round(spec.sizes[k]));
			var cSize = new sw.JComboBox(R.strings(sizes));
			cSize.setFont(font);
			if (spec.size >= 0 && spec.size < sizes.length) cSize.setSelectedIndex(spec.size | 0);
			left.add(FV.label(this.str(spec.labels.size) + ":"));
			left.add(cSize);
			var bars = [];
			for (var b = 0; b < spec.bars.length; b++) {
				bars.push((spec.bars[b] > 0) ? (spec.bars[b] + " " + this.str(spec.unit)) : this.str(spec.labels.none));
			}
			var cBar = new sw.JComboBox(R.strings(bars));
			cBar.setFont(font);
			if (spec.bar >= 0 && spec.bar < bars.length) cBar.setSelectedIndex(spec.bar | 0);
			left.add(sw.Box.createHorizontalStrut(14));
			left.add(FV.label(this.str(spec.labels.bar) + ":"));
			left.add(cBar);
			T.size = cSize;
			T.bar = cBar;
		}
		var right = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.RIGHT, 10, 0));
		right.setBackground(bg);
		if (spec.first !== true) {
			T.buttons.previous = R.button(spec.labels.previous, 0, 15);
			right.add(T.buttons.previous);
		}
		if (spec.last === true) {
			T.buttons.finish = R.button(spec.labels.finish, R.GREEN, 15);
			right.add(T.buttons.finish);
			T.enter = "finish";
		} else if (spec.settings === true) {
			T.buttons.draw = R.button(spec.labels.draw, R.BLUE, 15);
			T.buttons.accept = R.button(spec.labels.accept, R.GREEN, 15);
			right.add(T.buttons.draw);
			right.add(T.buttons.accept);
			T.enter = "draw";
		} else {
			T.buttons.next = R.button(spec.labels.next, R.BLUE, 15);
			right.add(T.buttons.next);
			T.enter = "next";
		}
		var strip = new sw.JPanel(new awt.BorderLayout());
		strip.setBackground(bg);
		strip.setBorder(sw.BorderFactory.createEmptyBorder(0, V.PAD, V.PAD, V.PAD));
		if (rows != null) strip.add(rows, awt.BorderLayout.NORTH);
		strip.add(left, awt.BorderLayout.WEST);
		strip.add(right, awt.BorderLayout.EAST);
		return strip;
	},

	answers: function(T, pressed) {
		var spec = T.spec;
		var size = (T.size != null) ? T.size.getSelectedIndex() : Math.round(spec.size);
		var bar = (T.bar != null) ? T.bar.getSelectedIndex() : Math.round(spec.bar);
		var out = ["button=" + pressed, "marks=" + T.S.marks, "size=" + size, "bar=" + bar];
		if (spec.channels != null && spec.channels.length > 0) {
			var colors = [];
			var hidden = [];
			for (var c = 0; c < spec.channels.length; c++) {
				colors.push((T.colors != null) ? T.colors[c].getSelectedIndex() : Math.round(spec.colors[c]));
				hidden.push((T.hidden != null) ? (T.hidden[c] ? 1 : 0) : Math.round(spec.hidden[c]));
			}
			out.push("colors=" + colors.join(","));
			out.push("hidden=" + hidden.join(","));
		}
		return out.join("\n");
	},

	build: function(spec, M) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var BI = Packages.java.awt.image.BufferedImage;
		var V = BenchView;
		var FV = FieldView;
		var self = this;
		if (M == null) M = this.model(spec);
		var T = FV.state(spec);
		var dlg = FV.frame(T, spec.title);
		var bg = new awt.Color(V.BG);
		var S = { marks: this.str(spec.marks), warn: this.str(spec.warning), headH: this.headH() };
		S.canvas = new BI(M.w | 0, (S.headH + M.h) | 0, BI.TYPE_INT_RGB);
		T.S = S;
		T.M = M;
		this.paint(spec, M, S);
		var view = new sw.JLabel(new sw.ImageIcon(S.canvas));
		view.setBorder(sw.BorderFactory.createEmptyBorder(0, 0, 0, 0));
		var strip = this.strip(spec, T);
		var sp = strip.getPreferredSize();
		strip.setPreferredSize(new awt.Dimension(Math.max(M.w, sp.width) | 0, sp.height | 0));
		var redraw = function() {
			T.events.redrawn++;
			self.paint(spec, M, S);
			view.repaint();
		};
		T.redraw = redraw;
		var finish = function(label) {
			if (T.answer != null) return;
			T.answer = self.answers(T, label);
			T.reply.set("" + T.answer);
			T.latch.countDown();
		};
		var names = ["previous", "draw", "accept", "next", "finish", "recolor"];
		for (var n = 0; n < names.length; n++) {
			(function(name) {
				var b = T.buttons[name];
				if (b != null) FV.on(b, function() { finish(spec.labels[name]); });
			})(names[n]);
		}
		// A setting changed answers at once, so the page is drawn again with it.
		// Added after each dropdown opened on its value, so opening answers nothing.
		// The color dropdowns have no listener: they wait for Recolor channels
		var changed = function(box, was) {
			box.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
				if (box.getSelectedIndex() != was) finish(spec.labels.redraw);
			} }));
		};
		if (T.size != null) changed(T.size, T.size.getSelectedIndex());
		if (T.bar != null) changed(T.bar, T.bar.getSelectedIndex());
		// A channel's Hide or Show answers at once too, so the page is drawn again
		// without it or with it. The last channel showing cannot be hidden: the
		// press answers nothing and the red line says why
		var flip = function(c) {
			var showing = 0;
			for (var k = 0; k < T.hidden.length; k++) if (!T.hidden[k]) showing++;
			if (!T.hidden[c] && showing <= 1) {
				S.warn = self.str(spec.labels.lastShown);
				redraw();
				return;
			}
			T.hidden[c] = !T.hidden[c];
			finish(spec.labels.redraw);
		};
		if (T.hidden != null) {
			for (var h = 0; h < T.hidden.length; h++) {
				(function(c) {
					var b = T.buttons["channel" + c];
					if (b != null) FV.on(b, function() { flip(c); });
				})(h);
			}
		}
		T.click = function(x, y) {
			var t = self.hit(M, S, view, x, y);
			if (t < 0) return;
			self.cycle(S, t);
			redraw();
		};
		FV.clickable(view, function(x, y) { return self.hit(M, S, view, x, y) >= 0; }, T.click);
		var root = new sw.JPanel(new awt.BorderLayout());
		root.setBackground(bg);
		root.add(view, awt.BorderLayout.CENTER);
		root.add(strip, awt.BorderLayout.SOUTH);
		dlg.getRootPane().setDefaultButton(T.buttons[T.enter]);
		dlg.setContentPane(root);
		dlg.pack();
		return T;
	},

	show: function(spec) {
		if (this.str(spec.scripted) != "") return this.str(spec.scripted);
		var M = this.model(spec);
		if (M == null) return "the page could not be read";
		if (this.str(spec.marks).length != M.tiles.length) return "marks for " + this.str(spec.marks).length + " selections, but " + M.tiles.length + " tiles";
		var focus = (spec.last === true) ? "finish" : ((spec.settings === true) ? "draw" : "next");
		return SmartRound.run(spec, function(s) { return QualityPage.build(s, M); }, focus);
	}
};
