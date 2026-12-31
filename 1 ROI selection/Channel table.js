// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// FluoroMAP's channel table: Setup's first screen, a row per channel.
//
// Loaded by both Setup macros from the root the main menu passes, and
// evaluated through eval("script") with one call appended - see LoadChannelTable
// and ChannelTableCall in either Setup. The entry points:
//
//   ChannelTable.prepare(spec)      puts spec's colors and stretches on the
//                                   (still hidden) image; returns the
//                                   window's size and the usable screen,
//                                   for placing the table and the image
//   ChannelTable.open(spec)         puts the screen up and returns "OPEN"
//   ChannelTable.await()            waits on it; returns its answers as text
//   ChannelTable.show(spec)         open and await in one call
//   ChannelTable.transmitted(path)  "0,1,0": which channels the file's own
//                                   metadata calls transmitted light, or "" when
//                                   it says nothing
//
// THE SCREEN IS ITS OWN WINDOW, a Swing frame the macro waits on
// (a button per way on, and no OK or Cancel, which an ImageJ dialog cannot
// drop). The macro's thread waits on a latch until a button is pressed or the
// window is closed; the window is modeless, so the image stays usable while it
// is up, as it did in the ImageJ dialog [TESTED, GUI]. Closing the
// window ends Setup without saving, as Cancel did.
//
// A FRAME, NOT A DIALOG OWNED BY IMAGEJ (these windows
// could not be clicked to or Alt-Tabbed to). On Windows an owned dialog has no
// taskbar button and no place in Alt-Tab; a frame has both, under ImageJ's
// icon. It does not float above ImageJ's windows, so it can go behind one;
// the taskbar brings it back.
//
// THE BOXES AND BUTTONS ARE DRAWN HERE, not taken from the look and feel, so
// their size and color do not depend on Fiji's theme.
//
// LIVE, ON spec.image: a color recolors that channel at once, and a Channel
// type answer of Brightfield restretches it at once, between the two ranges
// the macro measured with its own autoBrightnessContrastFor. Nothing here
// computes a range or a color, and nothing here knows the Channel type words:
// the ranges, the palette and the answers' labels all come in on the spec, so
// there is one stretch, one palette and one vocabulary in the pipeline. The acquisition LUTs are kept on the image the first
// time it is seen, so "Unchanged" can always go back to them.
//
// NOTHING ON SCREEN CHANGES WHEN THE TABLE OPENS. prepare() puts the table's
// state on the image while the macro still has it hidden, so the picture is
// shown once, finished; show() only changes the image when the operator changes
// a row.
//
// CHANNEL TYPE is a dropdown per channel: what the channel holds (whole cells,
// nuclei, brightfield, anything else), answered for every included channel
// before Setup goes on. It replaced a brightfield checkbox, so Brightfield is
// one of its answers (spec.brightIndex). The thresholding channel's answer is
// what the outlines are drawn around. Answered as list positions, never words.
// Its first entry, "Select", is not an answer: while an included row's closed
// box shows it, it is red (redWhenUnchosen), and the line under the table says
// nothing about it.
//
// ITS OPEN LIST SHOWS AN EXAMPLE PICTURE AND A SENTENCE PER ANSWER (so
// the operator sees what each one expects), both from the spec
// (spec.contentPictures, file paths; spec.contentLines), so the macro decides
// both. The closed box keeps only its words, and keeps its size (pictured). A
// picture that will not read is a grey tile, never a failure.
//
// CHANNEL IDENTITY, the last column, and EXPERIMENT DESCRIPTION, the box under
// the table, are the operator's own words (spec.identity, spec.description),
// both optional: an empty box shows a grey "optional", painted by its border
// (hintBorder), which is never its text. Each crosses back as one line: a line
// break typed or pasted becomes a space, and Enter in the description adds
// none.
//
// A BRIGHTFIELD ROW CANNOT BE THE THRESHOLDING CHANNEL, handled as an excluded
// row is: its circle is greyed and cannot be picked, a choice already on it
// stays where it is, greyed, and the red line names it.
//
// The answers are not checked here beyond the red "Select" and the red line
// under the table. The macro checks them after a button, as it always has, and
// opens the table again.
//
// ES5 floor, both engines (rulebook, Which JavaScript engine answers): var only,
// object-literal adapters, Packages.* names, Graphics calls whose numeric
// overloads are int only, and Color(int) - never Color(int,int,int), which
// Rhino resolves to the float constructor.
var ChannelTable = {
	BOX: 20,
	BLUE: 0x0067C0,
	LUT_KEY: "FluoroMAP channel table LUTs",

	HEAD_INCLUDE: "Include channel",
	HEAD_CONTENT: "Channel type",
	HEAD_MARKER: "Thresholding channel",
	HEAD_COLOR: "Color",
	HEAD_IDENTITY: "Channel identity",
	HEAD_DESCRIPTION: "Experiment description",
	HINT: "optional",
	// A Channel type example's square in the open list, and the words on the
	// tile drawn where there is no picture
	PICTURE: 72,
	NO_PICTURE: ["example", "to come"],

	strings: function(js) {
		var a = Packages.java.lang.reflect.Array.newInstance(Packages.java.lang.Class.forName("java.lang.String"), js.length);
		for (var i = 0; i < js.length; i++) { a[i] = "" + js[i]; }
		return a;
	},

	// A drawn box: square for a checkbox, round for the thresholding channel. Blue and
	// ticked when on, grey when the row is not included.
	icon: function(round, on, enabled) {
		var awt = Packages.java.awt;
		var s = this.BOX, blue = this.BLUE;
		return new Packages.javax.swing.Icon({
			getIconWidth: function() { return s; },
			getIconHeight: function() { return s; },
			paintIcon: function(comp, g, x, y) {
				g.setRenderingHint(awt.RenderingHints.KEY_ANTIALIASING, awt.RenderingHints.VALUE_ANTIALIAS_ON);
				var fill = 0xFFFFFF, edge = 0x8A8A8A;
				if (on) { fill = blue; edge = blue; }
				if (!enabled) { fill = on ? 0xA8A8A8 : 0xEDEDED; edge = 0xC4C4C4; }
				g.setColor(new awt.Color(fill));
				if (round) g.fillOval(x + 1, y + 1, s - 2, s - 2); else g.fillRoundRect(x + 1, y + 1, s - 2, s - 2, 6, 6);
				g.setColor(new awt.Color(edge));
				g.setStroke(new awt.BasicStroke(1.2));
				if (round) g.drawOval(x + 1, y + 1, s - 3, s - 3); else g.drawRoundRect(x + 1, y + 1, s - 3, s - 3, 6, 6);
				if (on) {
					g.setColor(new awt.Color(0xFFFFFF));
					if (round) {
						g.fillOval(x + 6, y + 6, s - 12, s - 12);
					} else {
						g.setStroke(new awt.BasicStroke(2.4));
						g.drawLine(x + 5, y + 10, x + 8, y + 14);
						g.drawLine(x + 8, y + 14, x + 15, y + 6);
					}
				}
			}
		});
	},

	toggle: function(round, selected, bg) {
		var sw = Packages.javax.swing;
		var b = round ? new sw.JRadioButton() : new sw.JCheckBox();
		b.setIcon(this.icon(round, false, true));
		b.setSelectedIcon(this.icon(round, true, true));
		b.setDisabledIcon(this.icon(round, false, false));
		b.setDisabledSelectedIcon(this.icon(round, true, false));
		b.setSelected(selected);
		b.setBackground(bg);
		b.setFocusPainted(false);
		return b;
	},

	// A way on. BasicButtonUI, because the platform look ignores a button's
	// colors; the primary one is filled.
	button: function(label, primary) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var b = new sw.JButton("" + label);
		b.setUI(new sw.plaf.basic.BasicButtonUI());
		b.setFont(new awt.Font("SansSerif", awt.Font.BOLD, 14));
		var fill = primary ? this.BLUE : 0xE4E4E4;
		var edge = primary ? this.BLUE : 0xA8A8A8;
		b.setBackground(new awt.Color(fill));
		b.setForeground(new awt.Color(primary ? 0xFFFFFF : 0x1A1A1A));
		b.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(edge), 1),
			sw.BorderFactory.createEmptyBorder(10, 18, 10, 18)));
		b.setOpaque(true);
		b.setFocusPainted(false);
		b.setCursor(awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR));
		return b;
	},

	// Column names on one line (a wider window rather than names
	// broken over two lines)
	headLabel: function(text, font) {
		var sw = Packages.javax.swing;
		var l = new sw.JLabel("" + text);
		l.setFont(font);
		l.setHorizontalAlignment(sw.SwingConstants.CENTER);
		return l;
	},

	// The grey hint an empty text box shows, drawn by its border: a script
	// cannot subclass the box to paint it, and a hint put in as text would be
	// answered as text. Its insets are the box's margins.
	hintBorder: function(hint, top, side) {
		var awt = Packages.java.awt;
		var font = new awt.Font("SansSerif", awt.Font.ITALIC, 13);
		var grey = new awt.Color(0x9A9A9A);
		return new Packages.javax.swing.border.Border({
			getBorderInsets: function(comp) { return new awt.Insets(top, side, top, side); },
			isBorderOpaque: function() { return false; },
			paintBorder: function(comp, g, x, y, w, h) {
				if (comp.getDocument().getLength() > 0) return;
				var g2 = g.create();
				g2.setRenderingHint(awt.RenderingHints.KEY_TEXT_ANTIALIASING, awt.RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
				g2.setFont(font);
				g2.setColor(grey);
				g2.drawString("" + hint, (x + side) | 0, (y + top + g2.getFontMetrics().getAscent()) | 0);
				g2.dispose();
			}
		});
	},

	// A text box with the hint while it is empty: the whole box is repainted on
	// every edit, or the first letter typed would leave the rest of the hint
	hinted: function(box, text, font) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		box.setFont(font);
		box.setText("" + text);
		box.setBackground(new awt.Color(0xFFFFFF));
		box.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(0xA8A8A8), 1),
			this.hintBorder(this.HINT, 4, 6)));
		var again = function(e) { box.repaint(); };
		box.getDocument().addDocumentListener(new sw.event.DocumentListener({
			insertUpdate: again, removeUpdate: again, changedUpdate: again
		}));
		return box;
	},

	// What a text box answers: one line, trimmed, so it can cross as a key=value
	// line and be stored as one. Every run of white space is one space: \s
	// holds the line breaks, the tab and the two Unicode line separators
	// The closed box red while it shows the first entry, "Select", on a row that
	// is included: an excluded row needs no answer and is greyed anyway. The
	// look and feel paints the closed box in the box's foreground and the open
	// list in the list's, which follows the box's, so the renderer puts the
	// list's entries back in ink and only the box itself turns red
	redWhenUnchosen: function(box, included) {
		var awt = Packages.java.awt;
		var ink = box.getForeground(), red = new awt.Color(0xC00000);
		var base = box.getRenderer();
		box.setRenderer(new Packages.javax.swing.ListCellRenderer({
			getListCellRendererComponent: function(list, value, index, sel, focus) {
				var c = base.getListCellRendererComponent(list, value, index, sel, focus);
				if (index >= 0 && !sel) c.setForeground(ink);
				return c;
			}
		}));
		var tint = function() {
			box.setForeground((box.getSelectedIndex() == 0 && included()) ? red : ink);
		};
		box.addItemListener(new awt.event.ItemListener({ itemStateChanged: function(e) { tint(); } }));
		tint();
		return tint;
	},

	oneLine: function(text) {
		return ("" + text).replace(/\s+/g, " ").replace(/^ | $/g, "");
	},

	html: function(text) {
		return ("" + text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
	},

	// A Channel type example: the picture's central square, drawn from the file
	// at the size it is shown, so a picture with more pixels than the square
	// stays sharp on a scaled display. Read once, as the table is built; a path
	// that is empty or will not read gives the grey tile
	picture: function(path) {
		var awt = Packages.java.awt;
		var s = this.PICTURE, words = this.NO_PICTURE;
		var img = null;
		try {
			if (("" + path) != "") img = Packages.javax.imageio.ImageIO.read(new Packages.java.io.File("" + path));
		} catch (e) {
			img = null;
		}
		var side = 0, sx = 0, sy = 0;
		if (img != null) {
			side = Math.min(img.getWidth(), img.getHeight());
			sx = Math.floor((img.getWidth() - side) / 2);
			sy = Math.floor((img.getHeight() - side) / 2);
		}
		return new Packages.javax.swing.Icon({
			getIconWidth: function() { return s; },
			getIconHeight: function() { return s; },
			paintIcon: function(comp, g, x, y) {
				var g2 = g.create();
				g2.setRenderingHint(awt.RenderingHints.KEY_INTERPOLATION, awt.RenderingHints.VALUE_INTERPOLATION_BICUBIC);
				g2.setRenderingHint(awt.RenderingHints.KEY_TEXT_ANTIALIASING, awt.RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
				if (img != null) {
					g2.drawImage(img, x | 0, y | 0, (x + s) | 0, (y + s) | 0, sx | 0, sy | 0, (sx + side) | 0, (sy + side) | 0, null);
				} else {
					g2.setColor(new awt.Color(0xE4E4E4));
					g2.fillRect(x | 0, y | 0, s | 0, s | 0);
					g2.setColor(new awt.Color(0x8A8A8A));
					g2.setFont(new awt.Font("SansSerif", awt.Font.ITALIC, 11));
					var fm = g2.getFontMetrics();
					for (var k = 0; k < words.length; k++) {
						var tw = fm.stringWidth(words[k]);
						g2.drawString(words[k], (x + (s - tw) / 2) | 0, (y + s / 2 - 6 + 14 * k) | 0);
					}
				}
				g2.setColor(new awt.Color(0xA8A8A8));
				g2.drawRect(x | 0, y | 0, (s - 1) | 0, (s - 1) | 0);
				g2.dispose();
			}
		});
	},

	// The first entry, "Select", has no picture: as wide as one, so its word
	// lines up with the others, and no taller than its text
	spacer: function() {
		var s = this.PICTURE;
		return new Packages.javax.swing.Icon({
			getIconWidth: function() { return s; },
			getIconHeight: function() { return 1; },
			paintIcon: function(comp, g, x, y) {}
		});
	},

	// The open list's entries with their pictures and sentences, over
	// redWhenUnchosen's renderer, so Select keeps its ink in the list. The
	// closed box is drawn, and sized, from the renderer at index -1 (rulebook, A
	// combo box is sized and drawn closed from its renderer at index -1): there
	// it keeps only its words, so the table's rows are as tall and as wide as
	// without the pictures. A selected entry's sentence takes the selection's
	// ink, whatever the look and feel makes it. Nothing without both lists in
	// the spec, one entry per label.
	pictured: function(box, spec) {
		var sw = Packages.javax.swing;
		var pics = spec.contentPictures, says = spec.contentLines;
		if (pics == null || says == null) return;
		if (pics.length != spec.contentLabels.length || says.length != spec.contentLabels.length) return;
		var self = this, icons = [], k;
		for (k = 0; k < pics.length; k++) icons.push((k == 0) ? this.spacer() : this.picture(pics[k]));
		var base = box.getRenderer();
		box.setRenderer(new sw.ListCellRenderer({
			getListCellRendererComponent: function(list, value, index, sel, focus) {
				var c = base.getListCellRendererComponent(list, value, index, sel, focus);
				if (!(c instanceof sw.JLabel)) return c;
				if (index < 0) {
					c.setIcon(null);
					return c;
				}
				c.setIcon(icons[index]);
				c.setIconTextGap(10);
				var text = "<html><b>" + self.html(value) + "</b>";
				if (("" + says[index]) != "") {
					var line = self.html(says[index]);
					text += "<br>" + (sel ? line : "<font color='#666666'>" + line + "</font>");
				}
				c.setText(text + "</html>");
				return c;
			}
		}));
		this.widePopup(box);
	},

	// The open list as wide as its widest entry: Swing opens it as wide as the
	// box. The popup sizes its list after the box's own popup listeners have
	// run, so this listens on the popup itself, which hears it after that and
	// before its window is made (rulebook, A combo box's open list is as wide as
	// the box). Returns the popup, or null under a look and feel whose popup is
	// not a JPopupMenu holding a JScrollPane, where the list stays as it was.
	widePopup: function(box) {
		var sw = Packages.javax.swing, awt = Packages.java.awt;
		var popup = box.getUI().getAccessibleChild(box, 0);
		if (!(popup instanceof sw.JPopupMenu)) return null;
		var scroll = null, k;
		for (k = 0; k < popup.getComponentCount(); k++) {
			if (popup.getComponent(k) instanceof sw.JScrollPane) scroll = popup.getComponent(k);
		}
		if (scroll == null) return null;
		var list = popup.getList();
		var none = function(e) {};
		popup.addPopupMenuListener(new sw.event.PopupMenuListener({
			popupMenuWillBecomeVisible: function(e) {
				var ins = scroll.getInsets();
				var want = list.getPreferredSize().width + ins.left + ins.right;
				if (box.getItemCount() > box.getMaximumRowCount()) want += scroll.getVerticalScrollBar().getPreferredSize().width;
				var d = scroll.getPreferredSize();
				if (want <= d.width) return;
				var wide = new awt.Dimension(want | 0, d.height | 0);
				scroll.setPreferredSize(wide);
				scroll.setMinimumSize(wide);
				scroll.setMaximumSize(wide);
			},
			popupMenuWillBecomeInvisible: none, popupMenuCanceled: none
		}));
		return popup;
	},

	// The image the table previews, its acquisition LUTs, and the one function
	// that puts a channel's color and range on it
	imageState: function(spec) {
		var ij = Packages.ij;
		var awt = Packages.java.awt;
		var self = this;
		var S = { live: false };
		var imp = (spec.image != "") ? ij.WindowManager.getImage(spec.image) : null;
		S.imp = imp;
		S.live = (imp != null && spec.kneeLo.length == spec.n && imp.getNChannels() == spec.n);
		if (!S.live) { S.apply = function(n, colorIndex, bf, moveTo) {}; S.show = function(n) {}; return S; }
		var kept = imp.getProperty(this.LUT_KEY);
		if (kept == null) {
			kept = new Packages.java.util.ArrayList();
			for (var i = 0; i < spec.n; i++) {
				var lut0 = imp.isComposite() ? imp.getChannelLut(i + 1) : imp.getProcessor().getLut();
				kept.add(lut0.clone());
			}
			imp.setProperty(this.LUT_KEY, kept);
		}
		// moveTo leaves the image on the channel, so the operator sees what they
		// just changed; otherwise it goes back to the channel it was showing
		S.apply = function(n, colorIndex, bf, moveTo) {
			var was = imp.getC();
			var lut = (colorIndex <= 0) ? kept.get(n).clone() : ij.process.LUT.createLutFromColor(new awt.Color(spec.rgb[colorIndex]));
			// The display gamma the macros' StyleForAppraisal gives a fluorescence
			// channel; a brightfield one is shown straight
			lut = self.curve(lut, bf ? 1 : 0.5);
			imp.setC(n + 1);
			if (imp.isComposite()) imp.setChannelLut(lut, n + 1); else imp.getProcessor().setLut(lut);
			if (bf) imp.setDisplayRange(spec.autoLo[n], spec.autoHi[n]);
			else imp.setDisplayRange(spec.kneeLo[n], spec.kneeHi[n]);
			if (!moveTo) imp.setC(was);
			imp.updateAndDraw();
		};
		// Only moves the image to the channel, changing nothing on it
		S.show = function(n) {
			imp.setC(n + 1);
			imp.updateAndDraw();
		};
		return S;
	},

	// The display gamma in a LUT, as autoBrightnessCurve in the macros' shared
	// block puts it: entry i takes the colour (i/255)^gamma of the way from entry
	// 0 to entry 255, so the channel keeps its two end colours; gamma 1 is the
	// straight ramp. A LUT that does not run along the line between its ends
	// (Fire, a label LUT), or a constant one, comes back as it was.
	curve: function(lut, gamma) {
		var B = Packages.java.lang.Byte.TYPE;
		var A = Packages.java.lang.reflect.Array;
		var rb = A.newInstance(B, 256), gb = A.newInstance(B, 256), bb = A.newInstance(B, 256);
		lut.getReds(rb);
		lut.getGreens(gb);
		lut.getBlues(bb);
		var r = [], g = [], b = [], i;
		for (i = 0; i < 256; i++) { r.push(rb[i] & 0xFF); g.push(gb[i] & 0xFF); b.push(bb[i] & 0xFF); }
		var d = [r[255] - r[0], g[255] - g[0], b[255] - b[0]];
		var w = Math.max(Math.abs(d[0]), Math.abs(d[1]), Math.abs(d[2]));
		if (w < 8) return lut;
		var lead = (Math.abs(d[0]) == w) ? r : ((Math.abs(d[1]) == w) ? g : b);
		var dl = (Math.abs(d[0]) == w) ? d[0] : ((Math.abs(d[1]) == w) ? d[1] : d[2]);
		var last = 0;
		for (i = 0; i < 256; i++) {
			var t = (lead[i] - lead[0]) / dl;
			if (t < last - 0.02) return lut;
			last = t;
			if (Math.abs(r[i] - (r[0] + d[0] * t)) > 2) return lut;
			if (Math.abs(g[i] - (g[0] + d[1] * t)) > 2) return lut;
			if (Math.abs(b[i] - (b[0] + d[2] * t)) > 2) return lut;
		}
		var ro = A.newInstance(B, 256), go = A.newInstance(B, 256), bo = A.newInstance(B, 256);
		for (i = 0; i < 256; i++) {
			var p = Math.pow(i / 255, gamma);
			var rv = Math.round(r[0] + d[0] * p), gv = Math.round(g[0] + d[1] * p), bv = Math.round(b[0] + d[2] * p);
			ro[i] = (rv > 127) ? rv - 256 : rv;
			go[i] = (gv > 127) ? gv - 256 : gv;
			bo[i] = (bv > 127) ? bv - 256 : bv;
		}
		var out = new Packages.ij.process.LUT(ro, go, bo);
		out.min = lut.min;
		out.max = lut.max;
		return out;
	},

	paletteIndex: function(spec, name) {
		for (var k = 0; k < spec.palette.length; k++) { if (("" + spec.palette[k]) == ("" + name)) return k; }
		return 0;
	},

	// Returns "w,h,x,y,W,H": the window's width and height in pixels, measured on
	// a copy that is built and never shown, then the screen's usable area (the
	// screen less the taskbar or dock), so the macro can center the table at the
	// top and give the image everything under it.
	prepare: function(spec) {
		var S = this.imageState(spec);
		if (S.live) {
			for (var i = 0; i < spec.n; i++) {
				S.apply(i, this.paletteIndex(spec, spec.colors[i]), spec.content[i] == spec.brightIndex, false);
			}
		}
		// No window can be built without a screen; 0 sends the macro to the
		// ordinary placement
		if (Packages.java.awt.GraphicsEnvironment.isHeadless()) return "0";
		var T = this.build(spec);
		var w = T.dialog.getWidth();
		var h = T.dialog.getHeight();
		T.dialog.dispose();
		var a = Packages.java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
		return "" + w + "," + h + "," + a.x + "," + a.y + "," + a.width + "," + a.height;
	},

	// Everything but showing it, so a test can drive the same objects
	build: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var ij = Packages.ij;
		var self = this;
		var i, k;
		// The answer is kept twice: T.answer for a test driving these objects, and
		// T.reply, a Java object, for await(), which runs in a later script call
		// and can reach only what Java holds
		var T = { spec: spec, rows: [], choices: [], buttons: [], answer: null,
			reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
			latch: new Packages.java.util.concurrent.CountDownLatch(1),
			events: { greyed: 0, recolored: 0, restretched: 0, moved: 0 } };
		var hasMarker = spec.marker > 0;
		var S = this.imageState(spec);
		T.live = S.live;
		T.imp = S.imp;

		var dlg = new sw.JFrame("" + spec.title);
		// ImageJ's icon on the taskbar button, not Java's
		var ijFrame = ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) dlg.setIconImage(ijFrame.getIconImage());
		}
		// The window's own close is handled below, as the way out without saving
		dlg.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		T.dialog = dlg;
		var bg = new awt.Color(0xF0F0F0);
		var headFont = new awt.Font("SansSerif", awt.Font.BOLD, 13);
		var rowFont = new awt.Font("SansSerif", awt.Font.PLAIN, 13);

		var root = new sw.JPanel();
		root.setLayout(new sw.BoxLayout(root, sw.BoxLayout.Y_AXIS));
		root.setBackground(bg);
		root.setBorder(sw.BorderFactory.createEmptyBorder(12, 12, 14, 12));
		T.root = root;

		var t = new sw.JPanel(new awt.GridBagLayout());
		t.setBackground(bg);
		t.setAlignmentX(0);
		T.panel = t;
		var c = new awt.GridBagConstraints();
		c.insets = new awt.Insets(5, 12, 5, 12);
		c.anchor = awt.GridBagConstraints.CENTER;
		var heads = ["", this.HEAD_INCLUDE, this.HEAD_CONTENT];
		if (hasMarker) heads.push(this.HEAD_MARKER);
		heads.push(this.HEAD_COLOR);
		heads.push(this.HEAD_IDENTITY);
		for (k = 0; k < heads.length; k++) {
			c.gridx = k; c.gridy = 0;
			t.add(this.headLabel(heads[k], headFont), c);
		}
		// Enter in a channel's identity goes to the next box, never to the
		// first button: a name typed and entered must not end the screen
		var onEnter = function(box) {
			return new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) { box.transferFocus(); } });
		};
		var ids = spec.identity || [];
		var group = new sw.ButtonGroup();
		for (i = 0; i < spec.n; i++) {
			var r = {
				n: i,
				inc: this.toggle(false, spec.include[i] == 1, bg),
				content: new sw.JComboBox(this.strings(spec.contentLabels)),
				mark: hasMarker ? this.toggle(true, spec.marker == i + 1, bg) : null,
				color: new sw.JComboBox(this.strings(spec.palette)),
				identity: this.hinted(new sw.JTextField(14), (i < ids.length) ? ids[i] : "", rowFont)
			};
			r.identity.addActionListener(onEnter(r.identity));
			// An index the list does not hold opens on the first entry, "not
			// chosen", rather than throwing
			var ci = spec.content[i];
			if (!(ci >= 0 && ci < spec.contentLabels.length)) ci = 0;
			r.content.setSelectedIndex(ci);
			r.content.setFont(rowFont);
			r.tint = this.redWhenUnchosen(r.content, (function(row) { return function() { return row.inc.isSelected(); }; })(r));
			this.pictured(r.content, spec);
			r.was = { content: ci };
			if (hasMarker) group.add(r.mark);
			r.color.setSelectedIndex(this.paletteIndex(spec, spec.colors[i]));
			r.color.setFont(rowFont);
			c.gridy = i + 1;
			c.gridx = 0; c.anchor = awt.GridBagConstraints.WEST;
			var nl = new sw.JLabel("Channel " + (i + 1));
			nl.setFont(rowFont);
			t.add(nl, c);
			c.anchor = awt.GridBagConstraints.CENTER;
			var col = 1;
			c.gridx = col++; t.add(r.inc, c);
			c.gridx = col++; t.add(r.content, c);
			if (hasMarker) { c.gridx = col++; t.add(r.mark, c); }
			c.gridx = col++; t.add(r.color, c);
			c.gridx = col; t.add(r.identity, c);
			T.rows.push(r);
		}
		var note = new sw.JLabel(" ");
		note.setFont(rowFont);
		note.setForeground(new awt.Color(0xC00000));
		c.gridx = 0; c.gridy = spec.n + 1; c.gridwidth = heads.length;
		c.anchor = awt.GridBagConstraints.WEST;
		t.add(note, c);
		T.note = note;
		root.add(t);

		// The experiment description under the table, as wide as the table: its
		// box asks for one column, so it never widens the window, and the
		// layout stretches it. Five lines tall, wrapped at words; Tab leaves it
		// and Enter adds nothing, since what crosses back is one line.
		var dp = new sw.JPanel(new awt.BorderLayout(0, 4));
		dp.setBackground(bg);
		dp.setAlignmentX(0);
		dp.setBorder(sw.BorderFactory.createEmptyBorder(10, 12, 0, 12));
		var dl = new sw.JLabel(this.HEAD_DESCRIPTION);
		dl.setFont(headFont);
		dp.add(dl, awt.BorderLayout.NORTH);
		var area = this.hinted(new sw.JTextArea(5, 1), (spec.description != null) ? spec.description : "", rowFont);
		area.setLineWrap(true);
		area.setWrapStyleWord(true);
		area.setFocusTraversalKeys(awt.KeyboardFocusManager.FORWARD_TRAVERSAL_KEYS, null);
		area.setFocusTraversalKeys(awt.KeyboardFocusManager.BACKWARD_TRAVERSAL_KEYS, null);
		// Consumed as it is pressed, so neither a line break nor the default
		// button gets it
		var noKey = function(e) {};
		area.addKeyListener(new Packages.java.awt.event.KeyListener({
			keyPressed: function(e) { if (e.getKeyCode() == Packages.java.awt.event.KeyEvent.VK_ENTER) e.consume(); },
			keyReleased: noKey, keyTyped: noKey
		}));
		// The line on the scroll pane, not the box, so it stays put as the text
		// scrolls
		area.setBorder(this.hintBorder(this.HINT, 4, 6));
		var scroll = new sw.JScrollPane(area, sw.ScrollPaneConstants.VERTICAL_SCROLLBAR_AS_NEEDED, sw.ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
		scroll.setBorder(sw.BorderFactory.createLineBorder(new awt.Color(0xA8A8A8), 1));
		dp.add(scroll, awt.BorderLayout.CENTER);
		root.add(dp);
		T.description = area;

		// The fields under the table, in order: a message, or a choice that is a
		// setting (a way on is a button, not a choice)
		for (k = 0; k < spec.fields.length; k++) {
			var f = spec.fields[k];
			var line = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 12, 2));
			line.setBackground(bg);
			line.setAlignmentX(0);
			if (f.kind == "message") {
				var ml = new sw.JLabel("<html>" + ("" + f.text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/\n/g, "<br>") + "</html>");
				ml.setFont(new awt.Font("SansSerif", awt.Font.PLAIN, f.size));
				line.add(ml);
			}
			if (f.kind == "choice") {
				var cl = new sw.JLabel("" + f.label);
				cl.setFont(rowFont);
				var cb = new sw.JComboBox(this.strings(f.items));
				cb.setSelectedItem("" + f.value);
				cb.setFont(rowFont);
				line.add(cl);
				line.add(cb);
				T.choices.push(cb);
			}
			root.add(line);
		}

		// The ways on, one button each, the first filled, all in one row and all
		// one width (a wider window rather than two rows)
		var bp = new sw.JPanel(new awt.GridLayout(1, spec.buttons.length, 10, 10));
		bp.setBackground(bg);
		bp.setBorder(sw.BorderFactory.createEmptyBorder(14, 12, 0, 12));
		bp.setAlignmentX(0);
		var onPress = function(label) {
			return new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) {
				if (T.answer != null) return;
				T.answer = self.answers(T, label);
				T.reply.set("" + T.answer);
				T.latch.countDown();
			} });
		};
		for (k = 0; k < spec.buttons.length; k++) {
			var b = this.button(spec.buttons[k], k == 0);
			b.addActionListener(onPress(spec.buttons[k]));
			bp.add(b);
			T.buttons.push(b);
		}
		root.add(bp);
		if (T.buttons.length > 0) dlg.getRootPane().setDefaultButton(T.buttons[0]);
		// An interface with every method present, not WindowAdapter: an abstract
		// class is not built the same way on both engines
		var none = function(e) {};
		dlg.addWindowListener(new Packages.java.awt.event.WindowListener({
			windowClosing: function(e) {
				if (T.answer != null) return;
				T.answer = "CANCEL";
				T.reply.set("CANCEL");
				T.latch.countDown();
			},
			windowOpened: none, windowClosed: none, windowIconified: none,
			windowDeiconified: none, windowActivated: none, windowDeactivated: none
		}));
		dlg.setContentPane(root);

		// Whether a row's Channel type answer is Brightfield
		T.bright = function(r) {
			return r.content.getSelectedIndex() == spec.brightIndex;
		};
		T.check = function() {
			var msg = " ", m = -1, a, b2;
			if (hasMarker) {
				for (a = 0; a < T.rows.length; a++) { if (T.rows[a].mark.isSelected()) m = a; }
				if (m >= 0 && !T.rows[m].inc.isSelected()) msg = "The thresholding channel is not included.";
				else if (m >= 0 && T.bright(T.rows[m])) msg = "The thresholding channel is brightfield.";
			}
			for (a = 0; a < T.rows.length && msg == " "; a++) {
				if (!T.rows[a].inc.isSelected() || T.rows[a].color.getSelectedIndex() == 0) continue;
				for (b2 = a + 1; b2 < T.rows.length; b2++) {
					if (!T.rows[b2].inc.isSelected()) continue;
					//By position in the list: a String from Java can arrive wrapped
					//on Rhino, where == between two of them compares objects
					if (T.rows[b2].color.getSelectedIndex() == T.rows[a].color.getSelectedIndex()) {
						msg = "Channels " + (a + 1) + " and " + (b2 + 1) + " are both " + T.rows[a].color.getSelectedItem() + ".";
						break;
					}
				}
			}
			T.note.setText(msg);
		};
		// Moves the image to the row's channel, except while a row is being
		// excluded: unticking Include clears Channel type too, which restretches
		// a brightfield channel, and that must not pan
		T.excluding = false;
		T.apply = function(r) {
			S.apply(r.n, r.color.getSelectedIndex(), T.bright(r), !T.excluding);
		};
		// Ticking Include or the thresholding channel moves the image to that
		// channel; unticking moves nothing. Ticking
		// Include moves once: the Channel type the row gets back is quiet
		T.restoring = false;
		T.show = function(r) {
			if (T.restoring) return;
			S.show(r.n);
			T.events.moved++;
		};
		// The thresholding channel can be picked only on an included row that is
		// not brightfield
		T.markable = function(r) {
			if (r.mark != null) r.mark.setEnabled(r.inc.isSelected() && !T.bright(r));
		};
		// An excluded row is cleared - Channel type back to not chosen - and
		// re-including it brings it back. Its identity is greyed and kept as
		// typed.
		T.greyRow = function(r) {
			var on = r.inc.isSelected();
			if (!on) {
				r.was.content = r.content.getSelectedIndex();
				T.excluding = true;
				try {
					r.content.setSelectedIndex(0);
				} finally {
					T.excluding = false;
				}
			} else {
				T.restoring = true;
				try {
					r.content.setSelectedIndex(r.was.content);
				} finally {
					T.restoring = false;
				}
				T.show(r);
			}
			r.content.setEnabled(on);
			r.tint();
			T.markable(r);
			r.color.setEnabled(on);
			r.identity.setEnabled(on);
			T.events.greyed++;
			T.check();
		};
		var SELECTED = Packages.java.awt.event.ItemEvent.SELECTED;
		var onChange = function(fn, r) {
			return new Packages.java.awt.event.ItemListener({ itemStateChanged: function(e) { fn(r); } });
		};
		var onPick = function(fn, r) {
			return new Packages.java.awt.event.ItemListener({ itemStateChanged: function(e) { if (e.getStateChange() == SELECTED) fn(r); } });
		};
		// Rows that start excluded start greyed, BEFORE the listeners, so greying
		// them cannot touch the image: prepare() already put the table on it. A
		// brightfield row starts with its thresholding circle greyed
		for (i = 0; i < T.rows.length; i++) {
			if (!T.rows[i].inc.isSelected()) T.greyRow(T.rows[i]);
			T.markable(T.rows[i]);
		}
		T.events.greyed = 0;
		for (i = 0; i < T.rows.length; i++) {
			var row = T.rows[i];
			row.inc.addItemListener(onChange(T.greyRow, row));
			row.content.addItemListener(onPick(function(r) { T.apply(r); T.events.restretched++; T.markable(r); T.check(); }, row));
			if (row.mark != null) {
				row.mark.addItemListener(onChange(function(r) { T.check(); }, row));
				row.mark.addItemListener(onPick(T.show, row));
			}
			row.color.addItemListener(onPick(function(r) { T.apply(r); T.events.recolored++; T.check(); }, row));
		}
		T.check();
		dlg.pack();
		return T;
	},

	answers: function(T, pressed) {
		var col = function(f) {
			var s = [], k;
			for (k = 0; k < T.rows.length; k++) { s.push(f(T.rows[k])); }
			return s;
		};
		var marker = 0, k;
		for (k = 0; k < T.rows.length; k++) { if (T.rows[k].mark != null && T.rows[k].mark.isSelected()) marker = k + 1; }
		var out = [];
		out.push("include=" + col(function(r) { return r.inc.isSelected() ? 1 : 0; }).join(","));
		out.push("content=" + col(function(r) { return r.content.getSelectedIndex(); }).join(","));
		out.push("marker=" + marker);
		out.push("color=" + col(function(r) { return "" + r.color.getSelectedItem(); }).join("|"));
		// A line each, since the operator's words may hold any separator
		for (k = 0; k < T.rows.length; k++) out.push("identity" + (k + 1) + "=" + this.oneLine(T.rows[k].identity.getText()));
		out.push("description=" + this.oneLine(T.description.getText()));
		var choices = [];
		for (k = 0; k < T.choices.length; k++) { choices.push("" + T.choices[k].getSelectedItem()); }
		out.push("choices=" + choices.join("|"));
		out.push("button=" + pressed);
		return out.join("\n");
	},

	// THE SCREEN IS TWO CALLS, open() and await(), so the macro can show the image
	// between them (the table appears before the
	// picture). open() puts the window up and returns at once; await() finds it
	// again by the latch on its root pane and waits for a button. Each is its own
	// eval, so nothing JavaScript survives from one to the other: the window, the
	// latch and the reply are Java objects. A macro aborted between the two
	// leaves the window up with nobody waiting; closing it is harmless.
	PENDING_KEY: "FluoroMAP channel table latch",
	REPLY_KEY: "FluoroMAP channel table reply",

	// "OPEN" once the window is up, or what show() would answer without one
	open: function(spec) {
		// A harness answers for the operator: see ChannelTableScripted in Setup
		if (spec.scripted != "") return spec.scripted;
		if (Packages.java.awt.GraphicsEnvironment.isHeadless()) return "HEADLESS";
		var self = this;
		var sw = Packages.javax.swing;
		// Built and shown on the event thread, as every Swing window should be
		sw.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function() {
			var T = self.build(spec);
			var rp = T.dialog.getRootPane();
			rp.putClientProperty(self.PENDING_KEY, T.latch);
			rp.putClientProperty(self.REPLY_KEY, T.reply);
			T.dialog.setLocation(spec.x, spec.y);
			T.dialog.setVisible(true);
			// It comes up after the representative image and its metadata are
			// read, which on a large file is a wait under ImageJ's progress bar,
			// and the operator may be in another program: on Windows toFront alone
			// only flashes the taskbar button, so the window is put on top and
			// back, as SmartRound.run does
			T.dialog.setAlwaysOnTop(true);
			T.dialog.toFront();
			T.dialog.setAlwaysOnTop(false);
			if (T.buttons.length > 0) T.buttons[0].requestFocusInWindow();
		} }));
		return "OPEN";
	},

	// The answers of the table open() put up, once a button is pressed or the
	// window closed; CANCEL if there is no such table
	await: function() {
		var sw = Packages.javax.swing;
		var ws = Packages.java.awt.Window.getWindows();
		var dlg = null;
		for (var i = 0; i < ws.length; i++) {
			if (ws[i] instanceof sw.JFrame && ws[i].isDisplayable()) {
				if (ws[i].getRootPane().getClientProperty(this.PENDING_KEY) != null) dlg = ws[i];
			}
		}
		if (dlg == null) return "CANCEL";
		var rp = dlg.getRootPane();
		var latch = rp.getClientProperty(this.PENDING_KEY);
		var reply = rp.getClientProperty(this.REPLY_KEY);
		// The picture the macro showed since open() took the focus; the table
		// takes it back, so Enter is the first button again
		sw.SwingUtilities.invokeLater(new Packages.java.lang.Runnable({ run: function() {
			dlg.toFront();
			var first = rp.getDefaultButton();
			if (first != null) first.requestFocusInWindow();
		} }));
		try {
			latch.await();
		} catch (e) {
			// The macro was aborted while the table was up
			reply.compareAndSet(null, "CANCEL");
		}
		// Unmarked before it goes, so a later await can never find a finished table
		rp.putClientProperty(this.PENDING_KEY, null);
		sw.SwingUtilities.invokeLater(new Packages.java.lang.Runnable({ run: function() { dlg.dispose(); } }));
		var answer = reply.get();
		if (answer == null) answer = "CANCEL";
		return "" + answer;
	},

	// Both in one call, for a caller with nothing to do in between
	show: function(spec) {
		var opened = this.open(spec);
		if (opened != "OPEN") return opened;
		return this.await();
	},

	// IlluminationType from the OME model Bio-Formats fills, series 0. Readers
	// that do not record it leave it null, and so does a file that will not open:
	// "" then, and the macro marks no channel Brightfield.
	transmitted: function(path) {
		var reader = null;
		try {
			reader = new Packages.loci.formats.ImageReader();
			var meta = Packages.loci.formats.MetadataTools.createOMEXMLMetadata();
			reader.setMetadataStore(meta);
			reader.setId(path);
			var n = meta.getChannelCount(0), out = [], known = 0, c;
			for (c = 0; c < n; c++) {
				var it = meta.getChannelIlluminationType(0, c);
				if (it != null) known++;
				out.push((it != null && ("" + it) == "Transmitted") ? 1 : 0);
			}
			reader.close();
			if (known == 0) return "";
			return out.join(",");
		} catch (e) {
			if (reader != null) { try { reader.close(); } catch (e2) {} }
			return "";
		}
	}
};
