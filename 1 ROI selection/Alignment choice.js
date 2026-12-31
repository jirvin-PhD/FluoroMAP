// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// FluoroMAP's alignment choice: Channel offset correction's picture of the two
// kinds of match, and the operator's pick between them.
//
// Setup's alignment step measures, for one channel, two candidate shifts
// per image: the correlation's maximum ("structure matches structure") and
// its minimum ("structure fills gaps"). Which one is right for a channel is a
// judgement made by eye, so the macro builds the pictures (RGB, batch mode,
// already cropped and colored: reference green, channel magenta) and hands
// their IDs here. The same window, in review mode, is the outlier review: one
// field per column, unshifted over shifted, and a mark per field. Loaded
// like the channel table: evaluated through eval("script") with one call
// appended. The entry points:
//
//   AlignmentChoice.show(spec)               puts the window up, waits on it,
//                                            and returns the answer as text
//   AlignmentChoice.layout(spec, W, H)       the scale and every rectangle, for
//                                            a usable screen area of W x H
//   AlignmentChoice.render(spec, L, row)     the window's whole content as a
//                                            BufferedImage, row selected (-1 none)
//   AlignmentChoice.hitRow(L, x, y)          0, 1 or -1: the row whose tile is at
//                                            x, y of the content
//   AlignmentChoice.hitColumn(L, x, y)       the column whose tile, in either
//                                            row, is at x, y, or -1
//   AlignmentChoice.hitButton(L, x, y)       the button at x, y, or -1
//
// The last five are pure and run headless, so a test drives the same layout and
// painting the window shows.
//
// THE SPEC, one JavaScript object literal:
//   title     the window's title
//   mode      absent for the row choice, or "review": the outlier review, a
//             column per field, marked by clicking either of its tiles
//   heading   the line at the top ("Channel 3 onto Channel 1"); may be absent
//             or "", which takes no space (the title can carry it instead)
//   note      one line of instruction under the heading, in ink; may be absent
//             or "", which takes no space
//   reason    the line under those, the recommendation and why; may be ""
//   rows      a label per row; row 0 the maximum correlation, row 1 the
//             minimum. Review mode: row 0 the field unshifted, row 1 the same
//             field at its outlier shift, the bands REVIEW_ROW_GAP apart in
//             one frame, a divider between columns, and the labels turned to
//             run up a gutter on the left
//   tiles     tiles[r][c], ImagePlus IDs, 1 or more columns, every row the
//             same count
//   captions  captions[r][c], the text under each tile; "\n" starts another
//             line, and a row's caption area is as tall as its longest. A
//             review row whose captions are all "" has no caption area
//   stamps    stamps[r][c], drawn inside the tile's top left corner; may be absent
//   columns   the grid's width in tiles, when a page may hold fewer; may be absent
//   preselect 0, 1, or -1 for no row selected at first; not read in review mode
//   buttons   two or more labels: the first takes the selected row and is live
//             only while a row is selected; the rest are always live. Review
//             mode: one or more, all live, the first the default (Enter)
//   recommend the index of a later button the program recommends - Apply
//             neither alignment, for a channel with no clear shift - drawn as the
//             default, and taken by Enter, while no row is selected; may be
//             absent; not read in review mode
//   viewFrom  the index k of the first view button (1 <= k < buttons.length):
//             buttons k and after are a second group to the right of the
//             first, VIEW_GAP apart from it, so paging reads apart from
//             deciding; absent, or out of range, is one group
//   marks     review mode: one per column on the page, 0 Align (framed
//             green), 2 Do not align (framed amber), 1 Exclude (framed red and
//             washed red), 3 the fourth answer where spec.fill offers it
//             (framed purple). A click steps 0 -> 2 -> 1 -> 0
//             (nextReviewMark), and 3 -> 0 -> 2 -> 1 -> 3 where 3 is offered;
//             there is no unmarked state
//   fixed     review mode, may be absent: one per column, 1 where Align is not
//             offered (the field's shift is not a measurement). Such a column
//             steps 2 -> 1 -> 2 (3 -> 2 -> 1 -> 3 where 3 is offered), and a
//             mark of 0 for it reads as 2
//   fill      review mode, may be absent: one per column, 1 where the fourth
//             answer, mark 3, is offered (the drift review's nearest clear
//             frame). A mark of 3 for a column without it reads as 0
//   markLabels review mode: the labels for marks 0, 1, 2 and 3, drawn on both
//             tiles; absent is ["Align", "Exclude", "Do not align",
//             "Nearest clear frame"]
//   scripted  "" for the operator; anything else is returned as it stands,
//             with no window built (a harness answers for the operator)
//
// THE ANSWER, lines joined by "\n":
//   row=0 | row=1 | row=-1          the row selected when the window went
//   marks=0,2,1,...                 review mode, in place of row=: the marks
//                                   per column as they stand, closed or not
//   button=<the button's text>      or button=CLOSED when the window was closed
// and HEADLESS alone when there is no screen to show it on.
//
// THE WINDOW IS ITS OWN, a Swing frame the macro waits on, as the channel
// table is: the macro's thread waits on a latch until a button is pressed or
// the window is closed, so the images stay usable meanwhile. Built, shown and
// changed on the event thread.
//
// A FRAME, NOT A DIALOG OWNED BY IMAGEJ (these windows
// could not be clicked to or Alt-Tabbed to). On Windows an owned dialog has no
// taskbar button and no place in Alt-Tab; a frame has both, under ImageJ's
// icon. It does not float above ImageJ's windows, so it can go behind one;
// the taskbar brings it back.
//
// EVERYTHING IN IT IS ONE PICTURE drawn here: the text, the tiles, the
// selection and both buttons, shown in a JLabel and redrawn on a change. So
// nothing depends on Fiji's theme, and the picture a test saves is the window.
// The tiles are drawn at one shared scale, nearest neighbour, never smoothed:
// pixels are what the operator is judging.
//
// ES5 floor, both engines (rulebook, Which JavaScript engine answers): var only,
// object-literal adapters, Packages.* names, Graphics calls whose numeric
// overloads are int only, Color(int) and Color(int, boolean) - never
// Color(int,int,int), which Rhino resolves to the float constructor.
var AlignmentChoice = {
	// Share of the usable screen the window may take
	FIT: 0.92,
	// The window's frame and title bar, allowed for when fitting
	CHROME_W: 16,
	CHROME_H: 40,

	PAD: 20,
	GAP: 14,
	MARGIN: 10,
	BORDER: 4,
	// The selected row's frame: thicker than a review mark's, inside MARGIN
	SELECT_BORDER: 7,
	ROW_GAP: 16,
	// Review mode: the raw band right over the aligned one, and the gutter
	// their turned labels run up: the label font's height plus this
	REVIEW_ROW_GAP: 4,
	GUTTER_PAD: 10,
	// Review mode: the grey line between one field's column and the next
	DIVIDER_W: 2,
	BUTTON_H: 42,
	BUTTON_GAP: 12,
	// Between the decision buttons and the view buttons (spec.viewFrom)
	VIEW_GAP: 40,

	BG: 0xF0F0F0,
	INK: 0x1A1A1A,
	SOFT: 0x505050,
	FRAME: 0xC8C8C8,
	GREEN: 0x1FA12F,
	// The selected row's tab, on its first tile, as a review mark's label
	// (a tab and a thick frame in place of a green wash,
	// which would colour the pixels being judged)
	SELECT_LABEL: "Align",
	// Review mode's Exclude: a red frame, a red wash, a red label
	RED: 0xC62828,
	RED_TINT: 0x50C62828,
	// Do not align: an amber frame and label, no wash, so the field still reads
	AMBER: 0xB86E00,
	BLUE: 0x0067C0,
	// The fourth answer: a purple frame and label, no wash
	PURPLE: 0x7B3FA0,

	// THE WINDOW'S TYPE (the text under the tiles was small
	// and spidery). Segoe UI, Windows' own interface face, where it is
	// installed; SansSerif elsewhere. The captions and the two lines
	// under the heading are 16, the captions in Segoe UI Semibold (bold
	// SansSerif without it), so a thin face at 13 does not carry them.
	families: null,
	hasFamily: function(name) {
		if (this.families == null) {
			this.families = {};
			var f = Packages.java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getAvailableFontFamilyNames();
			for (var i = 0; i < f.length; i++) this.families["" + f[i]] = true;
		}
		return this.families[name] === true;
	},
	face: function(style, size) {
		var awt = Packages.java.awt;
		return new awt.Font(this.hasFamily("Segoe UI") ? "Segoe UI" : "SansSerif", style, size);
	},
	headFont: function() { return this.face(Packages.java.awt.Font.BOLD, 20); },
	reasonFont: function() { return this.face(Packages.java.awt.Font.PLAIN, 16); },
	labelFont: function() { return this.face(Packages.java.awt.Font.BOLD, 16); },
	captionFont: function() {
		var awt = Packages.java.awt;
		if (this.hasFamily("Segoe UI Semibold")) return new awt.Font("Segoe UI Semibold", awt.Font.PLAIN, 16);
		return new awt.Font("SansSerif", awt.Font.BOLD, 15);
	},
	buttonFont: function() { return this.face(Packages.java.awt.Font.BOLD, 14); },
	stampFont: function() { return this.face(Packages.java.awt.Font.BOLD, 15); },
	// A stamp's box: black at alpha 0xB0, so the text reads on any tile
	STAMP_BG: 0xB0000000,
	STAMP_INK: 0xFFFFFF,
	STAMP_PAD: 6,

	str: function(v) { return (v == null) ? "" : ("" + v); },

	// A caption's lines: a "\n" in it starts another
	captionLines: function(spec, r, c) {
		var cap = (spec.captions != null && spec.captions[r] != null) ? this.str(spec.captions[r][c]) : "";
		return cap.split("\n");
	},

	// The tile's picture as a BufferedImage, or null when the ID finds nothing
	picture: function(id) {
		var ij = Packages.ij;
		var imp = ij.WindowManager.getImage(Math.round(id) | 0);
		if (imp == null) return null;
		var ip = imp.getProcessor();
		if (imp.getType() != ij.ImagePlus.COLOR_RGB) ip = ip.convertToRGB();
		var w = ip.getWidth(), h = ip.getHeight();
		var img = new Packages.java.awt.image.BufferedImage(w, h, Packages.java.awt.image.BufferedImage.TYPE_INT_RGB);
		img.setRGB(0, 0, w, h, ip.getPixels(), 0, w);
		return img;
	},

	// Every tile's picture, read once: P[r][c], null where the ID finds nothing
	pictures: function(spec) {
		var P = [], r, c;
		for (r = 0; r < spec.tiles.length; r++) {
			P.push([]);
			for (c = 0; c < spec.tiles[r].length; c++) { P[r].push(this.picture(spec.tiles[r][c])); }
		}
		return P;
	},

	// A graphics context to measure text with, no screen needed
	measurer: function() {
		var img = new Packages.java.awt.image.BufferedImage(1, 1, Packages.java.awt.image.BufferedImage.TYPE_INT_RGB);
		var g = img.createGraphics();
		g.setRenderingHint(Packages.java.awt.RenderingHints.KEY_TEXT_ANTIALIASING, Packages.java.awt.RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
		return g;
	},

	// The scale and every rectangle of the content, for a usable screen area of
	// screenW x screenH. Rectangles are {x, y, w, h} in the content's pixels;
	// text positions are baselines. winX and winY center the window in the area,
	// allowing CHROME for its frame.
	layout: function(spec, screenW, screenH, pics) {
		var g = this.measurer();
		var P = (pics != null) ? pics : this.pictures(spec);
		var nRows = spec.tiles.length;
		var nCols = 0, r, c;
		for (r = 0; r < nRows; r++) { if (spec.tiles[r].length > nCols) nCols = spec.tiles[r].length; }
		// A fixed width, so a short last page keeps the window its size
		if (spec.columns != null && Math.round(spec.columns) > nCols) nCols = Math.round(spec.columns);
		// One cell size for every tile, the largest picture; a smaller one is
		// centered in it
		var cellW = 0, cellH = 0;
		for (r = 0; r < nRows; r++) {
			for (c = 0; c < P[r].length; c++) {
				if (P[r][c] == null) continue;
				if (P[r][c].getWidth() > cellW) cellW = P[r][c].getWidth();
				if (P[r][c].getHeight() > cellH) cellH = P[r][c].getHeight();
			}
		}
		if (cellW == 0 || cellH == 0) { cellW = 100; cellH = 100; }

		var fmH = g.getFontMetrics(this.headFont());
		var fmR = g.getFontMetrics(this.reasonFont());
		var fmL = g.getFontMetrics(this.labelFont());
		var fmC = g.getFontMetrics(this.captionFont());
		var fmB = g.getFontMetrics(this.buttonFont());
		var heading = this.str(spec.heading), note = this.str(spec.note), reason = this.str(spec.reason);
		var hasNote = note != "", hasReason = reason != "";
		var rev = this.reviewMode(spec);
		// The widest caption line in each column, which a column never gets
		// narrower than
		var capW = [];
		for (c = 0; c < nCols; c++) {
			var mw = 0;
			for (r = 0; r < nRows; r++) {
				var cl = this.captionLines(spec, r, c);
				for (var ci = 0; ci < cl.length; ci++) {
					var cw = fmC.stringWidth(cl[ci]);
					if (cw > mw) mw = cw;
				}
			}
			capW.push(mw);
		}
		// Each row's caption area in lines, its longest caption's. A row always
		// has one, except a review row whose captions are all empty, which has
		// none, so the raw tile sits right over the aligned one
		var capLines = [];
		for (r = 0; r < nRows; r++) {
			var nl = 0, any = false;
			for (c = 0; c < spec.tiles[r].length; c++) {
				var rl = this.captionLines(spec, r, c);
				if (rl.length > nl) nl = rl.length;
				if (rl.join("") != "") any = true;
			}
			if (rev && !any) nl = 0;
			else if (nl < 1) nl = 1;
			capLines.push(nl);
		}
		// Review mode: the row labels run up a gutter left of the grid
		var gutterW = rev ? fmL.getHeight() + this.GUTTER_PAD : 0;
		// Buttons all one width, the widest label's
		var nB = spec.buttons.length, bw = 0, k;
		for (k = 0; k < nB; k++) {
			var tw = fmB.stringWidth(this.str(spec.buttons[k]));
			if (tw > bw) bw = tw;
		}
		bw = bw + 48;
		var buttonsW = nB * bw + (nB - 1) * this.BUTTON_GAP;
		// The view group's wider gap replaces one ordinary gap
		if (this.viewStart(spec) > 0) buttonsW += this.VIEW_GAP - this.BUTTON_GAP;
		// The widest row label: the window is never narrower, so a page of one
		// or two tiles does not run "Maximum correlation (...)" off its edge
		var labelW = 0;
		for (var lr = 0; lr < nRows; lr++) {
			var lt = (spec.rows != null) ? this.str(spec.rows[lr]) : "";
			var lw = fmL.stringWidth(lt);
			if (lw > labelW) labelW = lw;
		}

		// What does not scale
		var M = this.MARGIN, PAD = this.PAD, GAP = this.GAP;
		// The lines over the grid, 4 px apart, each only when it has text; none at
		// all and the grid starts at PAD
		var topH = 0, nTop = 0;
		if (heading != "") { topH += fmH.getHeight(); nTop++; }
		if (hasNote) { topH += (nTop > 0 ? 4 : 0) + fmR.getHeight(); nTop++; }
		if (hasReason) { topH += (nTop > 0 ? 4 : 0) + fmR.getHeight(); nTop++; }
		if (nTop > 0) topH += 14;
		var rowGap = rev ? this.REVIEW_ROW_GAP : this.ROW_GAP;
		var rowsH = 0;
		for (r = 0; r < nRows; r++) {
			rowsH += (rev ? 0 : fmL.getHeight() + 6) + M + (capLines[r] > 0 ? 6 + capLines[r] * fmC.getHeight() : 0) + M;
		}
		var fixedH = PAD + topH + rowsH + (nRows - 1) * rowGap + this.ROW_GAP + this.BUTTON_H + PAD;
		var fixedW = 2 * PAD + gutterW + 2 * M + (nCols - 1) * GAP;
		var maxW = Math.floor(this.FIT * screenW) - this.CHROME_W;
		var maxH = Math.floor(this.FIT * screenH) - this.CHROME_H;
		var s = Math.min((maxW - fixedW) / (nCols * cellW), (maxH - fixedH) / (nRows * cellH));
		if (!(s > 0.01)) s = 0.01;
		s = Math.floor(s * 1000) / 1000;

		// Captions wider than their tiles widen a column; shrink until the grid
		// fits (text wider than the screen is not something a scale can fix)
		var L = null;
		for (var tries = 0; tries < 60; tries++) {
			L = this.place(spec, s, nRows, nCols, cellW, cellH, P, capW, bw, buttonsW, fmH, fmR, fmL, fmC, topH, hasReason, heading, reason, labelW, note, capLines, gutterW);
			if (2 * PAD + gutterW + L.bandW <= maxW || s <= 0.01) break;
			s = Math.max(0.01, Math.floor(s * 0.95 * 1000) / 1000);
		}
		g.dispose();
		L.screenW = screenW;
		L.screenH = screenH;
		L.winW = L.width + this.CHROME_W;
		L.winH = L.height + this.CHROME_H;
		L.winX = Math.floor((screenW - L.winW) / 2);
		L.winY = Math.floor((screenH - L.winH) / 2);
		L.fits = (L.winW <= Math.floor(this.FIT * screenW)) && (L.winH <= Math.floor(this.FIT * screenH));
		return L;
	},

	// Every rectangle at scale s
	place: function(spec, s, nRows, nCols, cellW, cellH, P, capW, bw, buttonsW, fmH, fmR, fmL, fmC, topH, hasReason, heading, reason, labelW, note, capLines, gutterW) {
		var hasNote = note != "", hasHeading = heading != "";
		var rev = this.reviewMode(spec);
		var M = this.MARGIN, PAD = this.PAD, GAP = this.GAP;
		var tileCellW = Math.floor(cellW * s), tileCellH = Math.floor(cellH * s);
		var colW = [], c, r;
		var bandW = 2 * M + (nCols - 1) * GAP;
		for (c = 0; c < nCols; c++) {
			colW.push(Math.max(tileCellW, capW[c]));
			bandW += colW[c];
		}
		// Review mode's labels run up the gutter, so their length sets no width
		var width = Math.max(2 * PAD + gutterW + bandW, 2 * PAD + (hasHeading ? fmH.stringWidth(heading) : 0), 2 * PAD + (hasNote ? fmR.stringWidth(note) : 0), 2 * PAD + (hasReason ? fmR.stringWidth(reason) : 0), 2 * PAD + buttonsW, 2 * PAD + (rev ? 0 : labelW));
		// The grid, and the gutter left of it, centered when the text or buttons
		// are wider
		var bandX = Math.floor((width - gutterW - bandW) / 2) + gutterW;
		// A label starts with its band, or further left when the band is the
		// narrower, so it always ends inside the window
		var labelX = Math.min(bandX, Math.floor((width - labelW) / 2));
		var L = { scale: s, cellW: tileCellW, cellH: tileCellH, bandW: bandW, rows: [], buttons: [] };
		// Each line over the grid 4 px under the one before; the first at PAD
		var y = PAD, first = true;
		L.headingX = PAD;
		L.headingY = y + fmH.getAscent();
		if (hasHeading) { y += fmH.getHeight(); first = false; }
		// The note, when there is one, pushes the reason down a line
		if (hasNote) {
			L.noteX = PAD;
			L.noteY = y + (first ? 0 : 4) + fmR.getAscent();
			y += (first ? 0 : 4) + fmR.getHeight();
			first = false;
		}
		L.reasonX = PAD;
		L.reasonY = y + (first ? 0 : 4) + fmR.getAscent();
		y = PAD + topH;
		for (r = 0; r < nRows; r++) {
			var R = { labelX: labelX, labelY: y + fmL.getAscent(), tiles: [], captions: [] };
			// Review mode has no label line; its label goes in the gutter
			if (!rev) y += fmL.getHeight() + 6;
			var bandY = y;
			var ty = bandY + M;
			var x = bandX + M;
			for (c = 0; c < spec.tiles[r].length; c++) {
				var pic = P[r][c];
				var tw = (pic != null) ? Math.floor(pic.getWidth() * s) : tileCellW;
				var th = (pic != null) ? Math.floor(pic.getHeight() * s) : tileCellH;
				if (tw < 1) tw = 1;
				if (th < 1) th = 1;
				var tx = x + Math.floor((colW[c] - tw) / 2);
				var tyc = ty + Math.floor((tileCellH - th) / 2);
				R.tiles.push({ x: tx, y: tyc, w: tw, h: th });
				R.captions.push({ x: x, w: colW[c], y: ty + tileCellH + 6 + fmC.getAscent() });
				x += colW[c] + GAP;
			}
			var bandH = M + tileCellH + (capLines[r] > 0 ? 6 + capLines[r] * fmC.getHeight() : 0) + M;
			R.band = { x: bandX, y: bandY, w: bandW, h: bandH };
			// Review mode: the label's center, in the gutter level with the band
			if (rev) {
				R.labelX = bandX - Math.floor(gutterW / 2);
				R.labelY = bandY + Math.floor(bandH / 2);
			}
			L.rows.push(R);
			// Review mode's two bands sit close; the buttons keep their gap
			y = bandY + bandH + ((rev && r < nRows - 1) ? this.REVIEW_ROW_GAP : this.ROW_GAP);
		}
		// Review mode: a raw tile and its alignment are one field, so one frame
		// round both bands, and a divider in each gap between columns from the
		// raw tiles' top to the captions' bottom, so a column reads as a unit
		if (rev && nRows > 0) {
			var top = L.rows[0].band, bot = L.rows[nRows - 1].band;
			L.frame = { x: top.x, y: top.y, w: top.w, h: bot.y + bot.h - top.y };
			L.dividers = [];
			var cc = L.rows[0].captions;
			for (c = 0; c + 1 < cc.length; c++) {
				var dx = cc[c].x + cc[c].w + Math.floor((GAP - this.DIVIDER_W) / 2);
				L.dividers.push({ x: dx, y: top.y + M, w: this.DIVIDER_W, h: bot.y + bot.h - M - (top.y + M) });
			}
		}
		var bx = Math.floor((width - buttonsW) / 2);
		var vf = this.viewStart(spec);
		for (var k = 0; k < spec.buttons.length; k++) {
			var vx = (vf > 0 && k >= vf) ? this.VIEW_GAP - this.BUTTON_GAP : 0;
			L.buttons.push({ x: bx + k * (bw + this.BUTTON_GAP) + vx, y: y, w: bw, h: this.BUTTON_H });
		}
		y += this.BUTTON_H + PAD;
		L.width = width;
		L.height = y;
		return L;
	},

	// drawString has an int and a float overload at one arity; Nashorn refuses
	// to choose when one coordinate arrives as an Integer and the other as a
	// Double, so both go in as int32
	text: function(g, s, x, y) { g.drawString("" + s, x | 0, y | 0); },

	inside: function(q, x, y) { return x >= q.x && x < q.x + q.w && y >= q.y && y < q.y + q.h; },

	// The first view button (spec.viewFrom), or -1 for one group: index 0 always
	// decides, so the view group starts at 1 at the earliest
	viewStart: function(spec) {
		var k = (spec.viewFrom != null) ? Math.round(spec.viewFrom) : -1;
		if (k >= 1 && spec.buttons != null && k < spec.buttons.length) return k;
		return -1;
	},

	reviewMode: function(spec) { return spec.mode != null && ("" + spec.mode) == "review"; },

	// Review mode: is Align withheld for column i (spec.fixed)
	isFixed: function(spec, i) {
		return spec.fixed != null && i < spec.fixed.length && Math.round(spec.fixed[i]) == 1;
	},

	// Review mode: is the fourth answer, mark 3, offered for column i (spec.fill)
	isFill: function(spec, i) {
		return spec.fill != null && i < spec.fill.length && Math.round(spec.fill[i]) == 1;
	},

	// Review mode: column i's mark, 0, 1, 2 or 3. Anything else reads as 0,
	// Align, 3 where it is not offered too, and Align on a fixed column reads
	// as 2, so a mark is always one offered
	reviewMarkOf: function(spec, i) {
		var m = (spec.marks != null && i < spec.marks.length) ? Math.round(spec.marks[i]) : 0;
		if (m != 1 && m != 2 && m != 3) m = 0;
		if (m == 3 && !this.isFill(spec, i)) m = 0;
		if (m == 0 && this.isFixed(spec, i)) m = 2;
		return m;
	},

	// A click's step: Align, then Do not align, then Exclude, then back; a fixed
	// column only between Do not align and Exclude. Where the fourth answer is
	// offered it comes first: 3, then Align, Do not align and Exclude
	nextReviewMark: function(m, fixed, fill) {
		var seq = fixed ? [2, 1] : [0, 2, 1];
		if (fill) seq = fixed ? [3, 2, 1] : [3, 0, 2, 1];
		for (var k = 0; k < seq.length; k++) {
			if (seq[k] == m) return seq[(k + 1) % seq.length];
		}
		return seq[0];
	},

	reviewLabel: function(spec, m) {
		var d = ["Align", "Exclude", "Do not align", "Nearest clear frame"];
		var v = (spec.markLabels != null && m < spec.markLabels.length) ? this.str(spec.markLabels[m]) : "";
		return (v != "") ? v : d[m];
	},

	// The button drawn as the default and taken by Enter, or -1: the first while
	// it is live, else a recommended later one (spec.recommend). In review mode
	// every button is live, so the first
	defaultButton: function(spec, selected) {
		if (this.reviewMode(spec) || selected >= 0) return 0;
		var rb = (spec.recommend != null) ? Math.round(spec.recommend) : -1;
		if (rb > 0 && spec.buttons != null && rb < spec.buttons.length) return rb;
		return -1;
	},

	// The row whose tile is under x, y; -1 over a gap, a label, a caption or text
	hitRow: function(L, x, y) {
		for (var r = 0; r < L.rows.length; r++) {
			for (var c = 0; c < L.rows[r].tiles.length; c++) {
				if (this.inside(L.rows[r].tiles[c], x, y)) return r;
			}
		}
		return -1;
	},

	// The column whose tile, in either row, is under x, y; -1 elsewhere
	hitColumn: function(L, x, y) {
		for (var r = 0; r < L.rows.length; r++) {
			for (var c = 0; c < L.rows[r].tiles.length; c++) {
				if (this.inside(L.rows[r].tiles[c], x, y)) return c;
			}
		}
		return -1;
	},

	hitButton: function(L, x, y) {
		for (var k = 0; k < L.buttons.length; k++) { if (this.inside(L.buttons[k], x, y)) return k; }
		return -1;
	},

	// A frame t pixels thick just inside q, from four filled strips
	frame: function(g, q, t) {
		g.fillRect(q.x, q.y, q.w, t);
		g.fillRect(q.x, q.y + q.h - t, q.w, t);
		g.fillRect(q.x, q.y, t, q.h);
		g.fillRect(q.x + q.w - t, q.y, t, q.h);
	},

	// A label in a solid box of `colour`, white on it, inside q's bottom left
	// corner: a review mark's name, or the selected row's Align
	tab: function(g, q, label, colour) {
		var awt = Packages.java.awt;
		var RH = Packages.java.awt.RenderingHints;
		g.setRenderingHint(RH.KEY_ANTIALIASING, RH.VALUE_ANTIALIAS_ON);
		g.setFont(this.stampFont());
		var fm = g.getFontMetrics(this.stampFont());
		var p = this.STAMP_PAD;
		var w = fm.stringWidth(label) + 2 * p, h = fm.getHeight() + p;
		g.setColor(new awt.Color(colour));
		g.fillRect(q.x, q.y + q.h - h, w, h);
		g.setColor(new awt.Color(0xFFFFFF));
		this.text(g, label, q.x + p, q.y + q.h - h + Math.floor(p / 2) + fm.getAscent());
		g.setRenderingHint(RH.KEY_ANTIALIASING, RH.VALUE_ANTIALIAS_OFF);
	},

	// The first button is filled and live only while a row is selected; the
	// second is always live
	drawButton: function(g, q, label, primary, live, fm) {
		var awt = Packages.java.awt;
		var fill, edge, ink;
		if (primary && live) { fill = this.BLUE; edge = this.BLUE; ink = 0xFFFFFF; }
		else if (primary) { fill = 0xD9D9D9; edge = 0xC4C4C4; ink = 0x8A8A8A; }
		else { fill = 0xE4E4E4; edge = 0xA8A8A8; ink = this.INK; }
		g.setColor(new awt.Color(fill));
		g.fillRoundRect(q.x, q.y, q.w, q.h, 8, 8);
		g.setColor(new awt.Color(edge));
		g.drawRoundRect(q.x, q.y, q.w - 1, q.h - 1, 8, 8);
		g.setColor(new awt.Color(ink));
		var tx = q.x + Math.floor((q.w - fm.stringWidth(label)) / 2);
		var ty = q.y + Math.floor((q.h - fm.getHeight()) / 2) + fm.getAscent();
		this.text(g, label, tx, ty);
	},

	// The window's whole content with row `selected` selected (-1 none)
	render: function(spec, L, selected, pics) {
		var awt = Packages.java.awt;
		var BI = Packages.java.awt.image.BufferedImage;
		var RH = Packages.java.awt.RenderingHints;
		var P = (pics != null) ? pics : this.pictures(spec);
		var img = new BI(L.width, L.height, BI.TYPE_INT_RGB);
		var g = img.createGraphics();
		g.setColor(new awt.Color(this.BG));
		g.fillRect(0, 0, L.width, L.height);
		g.setRenderingHint(RH.KEY_TEXT_ANTIALIASING, RH.VALUE_TEXT_ANTIALIAS_ON);
		g.setRenderingHint(RH.KEY_ANTIALIASING, RH.VALUE_ANTIALIAS_ON);
		g.setRenderingHint(RH.KEY_INTERPOLATION, RH.VALUE_INTERPOLATION_NEAREST_NEIGHBOR);
		g.setRenderingHint(RH.KEY_RENDERING, RH.VALUE_RENDER_SPEED);

		if (this.str(spec.heading) != "") {
			g.setColor(new awt.Color(this.INK));
			g.setFont(this.headFont());
			this.text(g, this.str(spec.heading), L.headingX, L.headingY);
		}
		// The instruction in ink, the recommendation softer under it
		if (this.str(spec.note) != "") {
			g.setColor(new awt.Color(this.INK));
			g.setFont(this.reasonFont());
			this.text(g, this.str(spec.note), L.noteX, L.noteY);
		}
		if (this.str(spec.reason) != "") {
			g.setColor(new awt.Color(this.SOFT));
			g.setFont(this.reasonFont());
			this.text(g, this.str(spec.reason), L.reasonX, L.reasonY);
		}
		var fmC = g.getFontMetrics(this.captionFont());
		var rev = this.reviewMode(spec);
		var r, c;
		for (r = 0; r < L.rows.length; r++) {
			var R = L.rows[r];
			// Review mode selects no row; its marks are per column
			var on = !rev && (r == selected);
			g.setColor(new awt.Color(on ? this.GREEN : this.INK));
			g.setFont(this.labelFont());
			var lab = (spec.rows != null) ? this.str(spec.rows[r]) : "";
			if (rev) {
				// Turned a quarter counter-clockwise, reading bottom to top, centered
				// on labelX, labelY. Under rotate(-90 deg) about that point, text
				// runs up the screen and its descent side faces right
				var fmLab = g.getFontMetrics();
				var saved = g.getTransform();
				g.rotate(-Math.PI / 2, R.labelX, R.labelY);
				this.text(g, lab, R.labelX - Math.floor(fmLab.stringWidth(lab) / 2), R.labelY + Math.floor((fmLab.getAscent() - fmLab.getDescent()) / 2));
				g.setTransform(saved);
			} else {
				this.text(g, lab, R.labelX, R.labelY);
			}
			// The tiles, unsmoothed
			g.setRenderingHint(RH.KEY_ANTIALIASING, RH.VALUE_ANTIALIAS_OFF);
			for (c = 0; c < R.tiles.length; c++) {
				var q = R.tiles[c];
				if (P[r][c] != null) {
					g.drawImage(P[r][c], q.x, q.y, q.w, q.h, null);
				} else {
					g.setColor(new awt.Color(0x606060));
					g.fillRect(q.x, q.y, q.w, q.h);
				}
				var st = (spec.stamps != null && spec.stamps[r] != null) ? this.str(spec.stamps[r][c]) : "";
				if (st != "") {
					g.setRenderingHint(RH.KEY_ANTIALIASING, RH.VALUE_ANTIALIAS_ON);
					g.setFont(this.stampFont());
					var fmS = g.getFontMetrics(this.stampFont());
					var sp = this.STAMP_PAD;
					var sw = Math.min(q.w, fmS.stringWidth(st) + 2 * sp), sh = Math.min(q.h, fmS.getHeight() + sp);
					// | 0: 0xB0000000 is past int range, which Rhino refuses; the
					// same 32 bits as an int32
					g.setColor(new awt.Color(this.STAMP_BG | 0, true));
					g.fillRect(q.x, q.y, sw | 0, sh | 0);
					g.setColor(new awt.Color(this.STAMP_INK));
					this.text(g, st, q.x + sp, q.y + Math.floor(sp / 2) + fmS.getAscent());
					g.setRenderingHint(RH.KEY_ANTIALIASING, RH.VALUE_ANTIALIAS_OFF);
				}
				// Review mode: both tiles of a column framed in its mark's colour,
				// the Exclude ones washed red, and the mark named bottom left on both
				if (rev) {
					var mk = this.reviewMarkOf(spec, c);
					if (mk == 1) {
						g.setColor(new awt.Color(this.RED_TINT, true));
						g.fillRect(q.x, q.y, q.w, q.h);
					}
					var mc = mk == 1 ? this.RED : (mk == 2 ? this.AMBER : (mk == 3 ? this.PURPLE : this.GREEN));
					g.setColor(new awt.Color(mc));
					this.frame(g, q, this.BORDER);
					this.tab(g, q, this.reviewLabel(spec, mk), mc);
				}
				// The selected row's tab, on its first tile only
				if (on && c == 0) this.tab(g, q, this.SELECT_LABEL, this.GREEN);
			}
			// The row's frame: thin grey, or the thick solid green of the
			// selection. Review mode draws one frame round both rows instead, below
			if (on) {
				g.setColor(new awt.Color(this.GREEN));
				this.frame(g, R.band, this.SELECT_BORDER);
			} else if (!rev) {
				g.setColor(new awt.Color(this.FRAME));
				this.frame(g, R.band, 1);
			}
			g.setRenderingHint(RH.KEY_ANTIALIASING, RH.VALUE_ANTIALIAS_ON);
			g.setColor(new awt.Color(this.INK));
			g.setFont(this.captionFont());
			// A caption line by line, each centered under its tile
			for (c = 0; c < R.captions.length; c++) {
				var cl = this.captionLines(spec, r, c);
				var p = R.captions[c];
				for (var li = 0; li < cl.length; li++) {
					this.text(g, cl[li], p.x + Math.floor((p.w - fmC.stringWidth(cl[li])) / 2), p.y + li * fmC.getHeight());
				}
			}
		}
		// Review mode: the one frame round both rows and the column dividers
		if (rev && L.frame != null) {
			g.setColor(new awt.Color(this.FRAME));
			this.frame(g, L.frame, 1);
			for (var dv = 0; dv < L.dividers.length; dv++) {
				var D = L.dividers[dv];
				g.fillRect(D.x, D.y, D.w, D.h);
			}
		}
		var fmB = g.getFontMetrics(this.buttonFont());
		g.setFont(this.buttonFont());
		var dk = this.defaultButton(spec, selected);
		for (var k = 0; k < L.buttons.length; k++) {
			this.drawButton(g, L.buttons[k], this.str(spec.buttons[k]), k == 0 || k == dk, rev || k != 0 || selected >= 0, fmB);
		}
		g.dispose();
		return img;
	},

	answer: function(row, button) { return "row=" + row + "\nbutton=" + button; },

	// Review mode's answer: every column's mark as it stands, then the button
	reviewAnswer: function(spec, button) {
		var m = [];
		var n = (spec.tiles != null && spec.tiles.length > 0) ? spec.tiles[0].length : 0;
		for (var i = 0; i < n; i++) m.push(this.reviewMarkOf(spec, i));
		return "marks=" + m.join(",") + "\nbutton=" + button;
	},

	// The answer for a window that went without a button
	closedAnswer: function(spec) {
		return this.reviewMode(spec) ? this.reviewAnswer(spec, "CLOSED") : this.answer(-1, "CLOSED");
	},

	// Puts the window up and waits on it. Called from the macro's thread, never
	// the event thread, which it would block.
	show: function(spec) {
		// A harness answers for the operator, as ChannelTableScripted does
		if (spec.scripted != null && ("" + spec.scripted) != "") return "" + spec.scripted;
		if (Packages.java.awt.GraphicsEnvironment.isHeadless()) return "HEADLESS";
		var self = this;
		var sw = Packages.javax.swing;
		var awt = Packages.java.awt;
		// Java objects, so the answer crosses from the event thread intact
		var reply = new Packages.java.util.concurrent.atomic.AtomicReference();
		var latch = new Packages.java.util.concurrent.CountDownLatch(1);
		var holder = { dialog: null };
		sw.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function() {
			try {
				holder.dialog = self.build(spec, reply, latch);
			} catch (e) {
				reply.compareAndSet(null, "ERROR|" + e);
				latch.countDown();
			}
		} }));
		try {
			latch.await();
		} catch (e) {
			// The macro was aborted while the window was up
			reply.compareAndSet(null, self.closedAnswer(spec));
		}
		if (holder.dialog != null) {
			var d = holder.dialog;
			sw.SwingUtilities.invokeLater(new Packages.java.lang.Runnable({ run: function() { d.dispose(); } }));
		}
		var a = reply.get();
		if (a == null) a = self.closedAnswer(spec);
		return "" + a;
	},

	// The window, built and shown; on the event thread only
	build: function(spec, reply, latch) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var ij = Packages.ij;
		var self = this;
		var area = awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
		var P = this.pictures(spec);
		var L = this.layout(spec, area.width, area.height, P);
		var rev = this.reviewMode(spec);
		var pre = Math.round(spec.preselect);
		var S = { selected: !rev && (pre == 0 || pre == 1) && pre < L.rows.length ? pre : -1, done: false, pressedOn: null };
		// A click writes the column's new mark here
		if (rev && spec.marks == null) spec.marks = [];

		var dlg = new sw.JFrame(this.str(spec.title));
		// ImageJ's icon on the taskbar button, not Java's
		var ijFrame = ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) dlg.setIconImage(ijFrame.getIconImage());
		}
		dlg.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		dlg.setResizable(false);
		var view = new sw.JLabel(new sw.ImageIcon(this.render(spec, L, S.selected, P)));
		view.setBorder(sw.BorderFactory.createEmptyBorder(0, 0, 0, 0));
		var redraw = function() { view.setIcon(new sw.ImageIcon(self.render(spec, L, S.selected, P))); };
		var finish = function(button) {
			if (S.done) return;
			S.done = true;
			reply.compareAndSet(null, rev ? self.reviewAnswer(spec, button) : self.answer(S.selected, button));
			latch.countDown();
		};
		var press = function(k) {
			if (k == 0 && S.selected < 0 && !rev) return;
			finish(self.str(spec.buttons[k]));
		};
		// What is under the pointer: a row's tile (a column's, in review mode),
		// a button, or nothing
		var target = function(e) {
			var b = self.hitButton(L, e.getX(), e.getY());
			if (b >= 0) return "b" + b;
			if (rev) {
				var col = self.hitColumn(L, e.getX(), e.getY());
				if (col >= 0) return "c" + col;
				return "";
			}
			var r = self.hitRow(L, e.getX(), e.getY());
			if (r >= 0) return "r" + r;
			return "";
		};
		// Acts on release over what the press went down on, as a button does
		view.addMouseListener(new Packages.java.awt.event.MouseListener({
			mousePressed: function(e) { S.pressedOn = target(e); },
			mouseReleased: function(e) {
				var t = target(e);
				var was = S.pressedOn;
				S.pressedOn = null;
				if (t == "" || t != was) return;
				if (t.charAt(0) == "c") {
					var mc = parseInt(t.substring(1), 10);
					spec.marks[mc] = self.nextReviewMark(self.reviewMarkOf(spec, mc), self.isFixed(spec, mc), self.isFill(spec, mc));
					redraw();
				} else if (t.charAt(0) == "r") {
					var r = parseInt(t.substring(1), 10);
					S.selected = (S.selected == r) ? -1 : r;
					redraw();
				} else {
					press(parseInt(t.substring(1), 10));
				}
			},
			mouseClicked: function(e) {}, mouseEntered: function(e) {}, mouseExited: function(e) {}
		}));
		var hand = awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR);
		var plain = awt.Cursor.getDefaultCursor();
		view.addMouseMotionListener(new Packages.java.awt.event.MouseMotionListener({
			mouseMoved: function(e) {
				var t = target(e);
				var live = t != "" && !(t == "b0" && S.selected < 0 && !rev);
				view.setCursor(live ? hand : plain);
			},
			mouseDragged: function(e) {}
		}));
		// Enter is the default button: the first while it is live (always, in
		// review mode), or the recommended one while no row is selected
		dlg.getRootPane().registerKeyboardAction(new Packages.java.awt.event.ActionListener({
			actionPerformed: function(e) {
				var dk = self.defaultButton(spec, S.selected);
				if (dk >= 0) press(dk);
			}
		}), sw.KeyStroke.getKeyStroke("ENTER"), sw.JComponent.WHEN_IN_FOCUSED_WINDOW);
		// An interface with every method present, not WindowAdapter: an abstract
		// class is not built the same way on both engines
		var none = function(e) {};
		dlg.addWindowListener(new Packages.java.awt.event.WindowListener({
			windowClosing: function(e) { finish("CLOSED"); },
			windowOpened: none, windowClosed: none, windowIconified: none,
			windowDeiconified: none, windowActivated: none, windowDeactivated: none
		}));
		var root = new sw.JPanel(new awt.BorderLayout());
		root.setBackground(new awt.Color(this.BG));
		root.add(view, awt.BorderLayout.CENTER);
		dlg.setContentPane(root);
		dlg.pack();
		// Centered in the usable area by the window's real size
		dlg.setLocation(area.x + Math.floor((area.width - dlg.getWidth()) / 2), area.y + Math.floor((area.height - dlg.getHeight()) / 2));
		dlg.setVisible(true);
		// To the front after a long load: on Windows toFront alone only flashes
		// the taskbar button while another program has focus, so on top for a
		// moment (as Thresholding windows.js does)
		dlg.setAlwaysOnTop(true);
		dlg.toFront();
		dlg.setAlwaysOnTop(false);
		return dlg;
	}
};
