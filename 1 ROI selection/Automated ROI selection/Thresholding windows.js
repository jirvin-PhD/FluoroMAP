// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// FluoroMAP's thresholding windows, in the automated Image processing: the local
// thresholding preview's settings beside its outline (ThresholdPreview), the
// method choice (MethodChoice), the preview's debug walk (StepWindow), and,
// at the end of this file, Smart settings' painted pictures - the round, the
// smallest cell area and View many images (FieldRound, FieldSizes,
// FieldMany). One file, so they share their buttons and their wait
// (SmartRound, next). The Hand-drawn Image processing's channel display window
// (ChannelDisplay) is here for the same reason: it is built on the preview's
// pattern. So are Cell separation's paint screen window (SeparationWindow),
// built on the channel display's, and the manual branch's Draw ROIs window
// (DrawWindow), built on the paint screen's. BenchView, the Puncta count
// bench's painter, sits before the field windows, which draw with it.
//
// Loaded from the root the main menu passes, and evaluated through
// eval("script") with one call appended, as the channel table is - see
// GdWindowsLoad and GdWindowsCall in the Smart settings block, which Image
// processing, Mito morphology and Puncta count carry and which evaluates it
// ahead of "Shared scripts/Measurement windows.js". Cell separation
// (LoadSeparationWindow, SeparationWindowCall, the brush's file ahead of this
// one) and Draw ROIs (LoadDrawWindow, DrawWindowCall) evaluate it once a session
// into a script engine kept for it (KeptScriptCall) and hand each call to that.
// So no window keeps state in this file's objects: a call's own lives in the
// objects it builds, and anything lasting on an ImagePlus. The entry points:
//
//   ThresholdPreview.show(spec)  puts the preview's window up, waits on it, and
//                                returns its answers as text
//   ThresholdPreview.build(spec) everything but showing it, so a test can
//                                drive the same objects
//   MethodChoice.show(spec)      the same, for a choice of ways on, one button
//   MethodChoice.build(spec)     each: Cell separation's start window
//   ChannelChoice.show(spec)     the same, for the thresholding channel and
//   ChannelChoice.build(spec)    method, Image processing's first question
//                                (it does not show MethodChoice)
//   StepWindow.show(spec)        the same, for the preview's debug walk
//   StepWindow.build(spec)       through the thresholding steps
//   ChannelDisplay.show(spec)    the same, for the Hand-drawn Image
//   ChannelDisplay.build(spec)   processing's channel display
//   SeparationWindow.show(spec)  the same, for Cell separation's paint
//   SeparationWindow.build(spec) screen
//   DrawWindow.show(spec)        the same, for Draw ROIs in the manual
//   DrawWindow.build(spec)       branch
//   FieldRound.show(spec)        the same, for a Smart settings round
//   FieldRound.build(spec)
//   FieldSizes.show(spec)        the same, for the smallest cell area
//   FieldSizes.build(spec)
//   FieldMany.show(spec)         the same, for View many images
//   FieldMany.build(spec)
//
// SmartRound, first, holds what every window here shares - its buttons,
// sections, strings, brightness section and run (the placement, the raise and
// the wait) - and is no window itself, the round being FieldRound.
// The head comment of each window describes its own spec and
// answer.
//
// BUTTONS, NOT A DROPDOWN AND CHECKBOXES (too many answers
// on a screen to keep them in lists and boxes). Every way on is a button.
//
// A WINDOW OF ITS OWN, a JFrame, not a dialog owned by ImageJ (a
// window that can be clicked to and Alt-Tabbed to). An owned dialog
// gets no taskbar button and no place in Alt-Tab on Windows; a frame gets both,
// under ImageJ's icon. The cost is that it does not float above ImageJ's
// windows, so it is placed clear of the image it goes with.
//
// BRIGHTNESS IS LIVE, ON spec.image (SmartRound.brightness, the preview's).
// Brighter (the macro's words) moves one step up the list of display ranges the macro
// measured, and Reset goes back to the first. Nothing here computes a range:
// spec.lo and spec.hi hold one per step, so there is one stretch in the
// pipeline. The list runs until the range has all but collapsed, so in
// practice there is no last press; the button greys only there. The step
// reached is answered, so the next screen opens at it. The field windows step
// the same list on their own picture (FieldGrid).
//
// ES5 floor, both engines (rulebook, Which JavaScript engine answers): var only,
// object-literal adapters, Packages.* names, Graphics calls whose numeric
// overloads are int only, and Color(int) - never Color(int,int,int), which
// Rhino resolves to the float constructor.
var SmartRound = {
	BLUE: 0x0067C0,
	GREEN: 0x2E7D32,
	GREY: 0xE4E4E4,
	// The object mask button's own fill, a dark slate: it stands out without
	// reading as Enter's blue or Accept's green
	SLATE: 0x455A64,

	// BasicButtonUI, because the platform look ignores a button's colors.
	// fill 0 is the grey secondary button. padV and padH, the room round its words
	// (10 and 18 when not given), are narrower where many share a column (FieldSide)
	button: function(label, fill, size, padV, padH) {
		var pv = (padV > 0) ? padV : 10, ph = (padH > 0) ? padH : 18;
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var b = new sw.JButton("" + label);
		b.setUI(new sw.plaf.basic.BasicButtonUI());
		b.setFont(new awt.Font("SansSerif", awt.Font.BOLD, size));
		var filled = fill != 0;
		var bg = filled ? fill : this.GREY;
		var edge = filled ? fill : 0xA8A8A8;
		b.setBackground(new awt.Color(bg));
		b.setForeground(new awt.Color(filled ? 0xFFFFFF : 0x1A1A1A));
		b.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(edge), 1),
			sw.BorderFactory.createEmptyBorder(pv | 0, ph | 0, pv | 0, ph | 0)));
		b.setOpaque(true);
		b.setFocusPainted(false);
		b.setCursor(awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR));
		return b;
	},

	// A grey button in the look of something chosen, or back to its own: pale blue,
	// a blue edge one pixel wider and padding one less, so it stays the same size
	chosen: function(b, on, padV) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var pv = ((padV > 0) ? padV : 10) | 0;
		b.setBackground(new awt.Color(on ? ChannelChoice.CHOSEN : this.GREY));
		b.setForeground(new awt.Color(on ? this.BLUE : 0x1A1A1A));
		b.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(on ? this.BLUE : 0xA8A8A8), on ? 2 : 1),
			on ? sw.BorderFactory.createEmptyBorder((pv - 1) | 0, 17, (pv - 1) | 0, 17) : sw.BorderFactory.createEmptyBorder(pv, 18, pv, 18)));
	},

	/* SETTINGS A CLICK FLIPS (spec.toggles: [{ key, label, tip, on }]; the automated
	 * Image processing's Remove isolated nuclei and Neighbors meet at dim edges): the
	 * grey button off, the chosen look on. A click changes its
	 * button and nothing else: it is no way off the window, and each one's state
	 * goes out with whichever press answers, as <key>=1 or <key>=0
	 * (toggleAnswers). Sets T.toggles, one { key, button, on(), moved(),
	 * drawnAt(on) } a button, and T.buttons.toggle0, toggle1 and so on, and
	 * returns them on a line of the given gap, or null for a spec with none. With
	 * padV they are stacked instead, each as wide as the column they go in, padV
	 * above and below their words (FieldSide).
	 * moved() and drawnAt(on) are for a window that draws with the setting
	 * (FieldPane): off the state last drawn, and a new render.
	 */
	toggles: function(T, spec, bg, gap, padV) {
		T.toggles = [];
		if (spec.toggles == null || spec.toggles.length == 0) return null;
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var stacked = padV > 0;
		var line = new sw.JPanel(stacked ? new awt.GridLayout(spec.toggles.length | 0, 1, 0, gap | 0) : new awt.FlowLayout(awt.FlowLayout.LEFT, gap, 0));
		line.setBackground(bg);
		line.setAlignmentX(0);
		for (var k = 0; k < spec.toggles.length; k++) {
			var one = this.toggleOne(spec.toggles[k], padV);
			if (k > 0 && !stacked) line.add(sw.Box.createHorizontalStrut(8));
			line.add(one.button);
			T.buttons["toggle" + k] = one.button;
			T.toggles.push(one);
		}
		return line;
	},

	toggleOne: function(def, padV) {
		var self = this;
		var b = this.button(def.label, 0, 13, padV);
		if (("" + def.tip) != "") b.setToolTipText("" + def.tip);
		var state = def.on === true;
		var drawn = state;
		this.chosen(b, state, padV);
		b.addActionListener(new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) {
			state = !state;
			self.chosen(b, state, padV);
		} }));
		return { key: ("" + def.key).replace(/[^A-Za-z0-9]/g, ""), button: b,
			on: function() { return state; },
			moved: function() { return state != drawn; },
			drawnAt: function(on) {
				state = on === true;
				drawn = state;
				self.chosen(b, state, padV);
			} };
	},

	// The toggles' answers, a line each, [] with none
	toggleAnswers: function(T) {
		var out = [];
		for (var k = 0; k < T.toggles.length; k++) out.push(T.toggles[k].key + "=" + (T.toggles[k].on() ? "1" : "0"));
		return out;
	},

	// A section: a panel under a bold heading, inside a thin frame
	section: function(heading, bg, size) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var p = new sw.JPanel();
		p.setBackground(bg);
		var tb = sw.BorderFactory.createTitledBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(0xC4C4C4), 1), "" + heading);
		tb.setTitleFont(new awt.Font("SansSerif", awt.Font.BOLD, size));
		tb.setTitleColor(new awt.Color(0x1A1A1A));
		p.setBorder(sw.BorderFactory.createCompoundBorder(tb,
			sw.BorderFactory.createEmptyBorder(6, 10, 10, 10)));
		p.setAlignmentX(0);
		return p;
	},

	strings: function(js) {
		var a = Packages.java.lang.reflect.Array.newInstance(Packages.java.lang.Class.forName("java.lang.String"), js.length);
		for (var i = 0; i < js.length; i++) { a[i] = "" + js[i]; }
		return a;
	},

	// The Brightness section, shared by both windows: Darker and Brighter
	// step spec.image through spec.lo and spec.hi, Reset goes back to
	// step 0, and T.bright is the step reached, answered as bright=; negative is
	// darker. Step s is entry s + spec.zero (0 when absent, which is
	// the ladder without darker steps). Decrease is there only with
	// spec.labels.darker. Sets T.imp, T.bright, T.setBright and
	// T.buttons.brighter, .darker and .reset. Opening changes nothing on the
	// image: the macro has already put it at spec.bright.
	brightness: function(T, spec, bg) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var zero = (spec.zero != null) ? spec.zero : 0;
		var first = -zero;
		var last = spec.lo.length - 1 - zero;
		T.bright = spec.bright;
		if (T.bright < first) T.bright = first;
		if (T.bright > last) T.bright = last;
		var imp = (spec.image != 0) ? Packages.ij.WindowManager.getImage(spec.image) : null;
		T.imp = imp;
		var bs = this.section("Brightness", bg, 13);
		bs.setLayout(new awt.FlowLayout(awt.FlowLayout.LEFT, 8, 0));
		var bDown = (spec.labels.darker != null) ? this.button(spec.labels.darker, 0, 13) : null;
		var bUp = this.button(spec.labels.brighter, 0, 13);
		var bReset = this.button(spec.labels.reset, 0, 13);
		if (bDown != null) bs.add(bDown);
		bs.add(bUp);
		bs.add(bReset);
		T.buttons.darker = bDown;
		T.buttons.brighter = bUp;
		T.buttons.reset = bReset;
		var greys = function() {
			if (bDown != null) bDown.setEnabled(T.bright > first);
			bUp.setEnabled(T.bright < last);
			bReset.setEnabled(T.bright != 0);
		};
		// The image at a step, and the buttons greyed where they can go no
		// further
		T.setBright = function(step) {
			if (step < first) step = first;
			if (step > last) step = last;
			T.bright = step;
			greys();
			if (imp != null) {
				imp.setDisplayRange(spec.lo[step + zero], spec.hi[step + zero]);
				imp.updateAndDraw();
			}
			T.events.restretched++;
		};
		if (bDown != null) bDown.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) { T.setBright(T.bright - 1); } }));
		bUp.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) { T.setBright(T.bright + 1); } }));
		bReset.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) { T.setBright(0); } }));
		greys();
		return bs;
	},

	// Shared by every window here. build(spec) makes the window; focus names the
	// button Enter starts on. Built, shown and taken down on the event thread;
	// the macro's thread waits on the latch meanwhile, so the image stays usable
	run: function(spec, build, focus) {
		if (("" + spec.scripted) != "") return "" + spec.scripted;
		if (Packages.java.awt.GraphicsEnvironment.isHeadless()) return "HEADLESS";
		var sw = Packages.javax.swing;
		var box = { T: null };
		var self = this;
		sw.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function() {
			var T = build(spec);
			box.T = T;
			self.place(T, spec, focus);
		} }));
		var T = box.T;
		try {
			T.latch.await();
		} catch (e) {
			// The macro was aborted while the window was up
			T.reply.compareAndSet(null, "CANCEL");
		}
		var dlg = T.dialog;
		sw.SwingUtilities.invokeLater(new Packages.java.lang.Runnable({ run: function() { dlg.dispose(); } }));
		var answer = T.reply.get();
		if (answer == null) answer = "CANCEL";
		return "" + answer;
	},

	// A built window placed as its spec says, shown, raised and its focus button
	// focused: on the event thread (run, FieldPaneLive)
	place: function(T, spec, focus) {
		var x = spec.x;
		// spec.center: across the usable screen by the window's real width,
		// as Setup centers the channel table (TableLeft)
		var area = Packages.java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
		if (spec.center) {
			x = area.x + Math.max(0, Math.floor((area.width - T.dialog.getWidth()) / 2));
		}
		// spec.above: the window's bottom edge 8 px above that screen y, now its
		// real height is known (otherwise the method choice sits at
		// the top of the screen, far from the picture it is chosen beside).
		// Never above the usable screen; no above, or 0, keeps spec.y.
		var y = spec.y;
		if (spec.above && spec.above > 0) {
			y = Math.max(area.y, spec.above - T.dialog.getHeight() - 8);
		}
		// spec.beside: just left of spec.image's window, 8 px from it, tops
		// level (the channel display beside its preview).
		// The window's real bounds, not where the macro asked it to go: ImageJ
		// fits an image window to the picture. Never off the left of the
		// usable screen; no window keeps spec.x and spec.y.
		if (spec.beside && spec.image != 0) {
			var bimp = Packages.ij.WindowManager.getImage(spec.image);
			var bwin = (bimp != null) ? bimp.getWindow() : null;
			if (bwin != null) {
				x = Math.max(area.x, bwin.getX() - T.dialog.getWidth() - 8);
				y = bwin.getY();
			}
		}
		// Its bottom and right edges on the screen it opens on, wherever it can
		// fit: its last row is the one that goes on, and a window built taller
		// than the room below its picture left that row under the screen's edge
		var on = this.screenAt(x, y, area);
		y = Math.max(on.y, Math.min(y, on.y + on.height - T.dialog.getHeight()));
		x = Math.max(on.x, Math.min(x, on.x + on.width - T.dialog.getWidth()));
		T.dialog.setLocation(x, y);
		T.dialog.setVisible(true);
		// A round can take minutes, and the operator may be in another program:
		// on Windows toFront alone only flashes the taskbar button, so the
		// window is put on top and back, as GdRaiseDialog does for a dialog
		T.dialog.setAlwaysOnTop(true);
		T.dialog.toFront();
		T.dialog.setAlwaysOnTop(false);
		// spec.room: the picture beside the window kept clear of it (PictureRoom)
		if (spec.room != null) PictureRoom.fit(T.dialog, spec.room);
		// A window with no button of that name keeps its default: a throw here,
		// after the window is up, left it standing and answered nothing
		if (T.buttons[focus] != null) T.buttons[focus].requestFocusInWindow();
		if (T.keysTo != null) T.keysTo();
	},

	// The usable part of the screen that holds a point: the main one's (area),
	// or another's when the picture a window opens beside was moved there
	screenAt: function(x, y, area) {
		if (area.contains(x | 0, y | 0)) return area;
		var awt = Packages.java.awt;
		var devs = awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getScreenDevices();
		for (var d = 0; d < devs.length; d++) {
			var conf = devs[d].getDefaultConfiguration();
			var b = conf.getBounds();
			if (!b.contains(x | 0, y | 0)) continue;
			var ins = awt.Toolkit.getDefaultToolkit().getScreenInsets(conf);
			return new awt.Rectangle(b.x + ins.left, b.y + ins.top, b.width - ins.left - ins.right, b.height - ins.top - ins.bottom);
		}
		return area;
	},

	// The keyboard to an image's picture, whose keys a window beside it only
	// names: a new window, or a press in one, leaves the keyboard with itself
	keysTo: function(imp) {
		var win = (imp != null) ? imp.getWindow() : null;
		if (win != null && win.getCanvas() != null) win.getCanvas().requestFocus();
	}
};

// A WINDOW'S PICTURE KEPT CLEAR OF IT, so no preview opens behind its
// window. spec.room is { key, image, titles }: the
// picture is image, an ImageJ ID, or with none the first of titles with a
// window on screen, so the macro selects nothing to name it. The window sits at
// the left, its picture at the right, and on a narrow screen the two met (a
// 1536-wide screen: a window 893 wide over a picture placed at 60% of the
// width). The window's real right edge is kept in the Java property
// fluoromap.room.<key>, for this Fiji session only, so the macro places the
// pictures it opens later past it (MitoRoomLeft in Mito morphology reads it),
// and a picture already up that reaches under the window is narrowed to
// start 8 px past it, its top and right edge kept (ImageJ fits the window to
// the picture's new zoom, so its right edge is set again after). A picture
// that would be left under 160 px wide stays as it is.
var PictureRoom = {
	GAP: 8,
	LEAST: 160,

	fit: function(dlg, room) {
		if (dlg == null || room == null) return;
		var right = dlg.getX() + dlg.getWidth();
		if (room.key != null && ("" + room.key) != "") Packages.java.lang.System.setProperty("fluoromap.room." + room.key, "" + right);
		var WM = Packages.ij.WindowManager;
		var win = null;
		if (room.image != null && Number(room.image) != 0) {
			var imp = WM.getImage(Number(room.image) | 0);
			if (imp != null) win = imp.getWindow();
		} else if (room.titles != null) {
			for (var i = 0; i < room.titles.length && win == null; i++) {
				var timp = WM.getImage("" + room.titles[i]);
				var twin = (timp != null) ? timp.getWindow() : null;
				if (twin != null && twin.isShowing()) win = twin;
			}
		}
		if (win == null || !win.isShowing()) return;
		var left = right + this.GAP;
		if (win.getX() >= left) return;
		var edge = win.getX() + win.getWidth();
		if (edge - left < this.LEAST) return;
		var y = win.getY();
		win.setLocationAndSize(left, y, edge - left, win.getHeight());
		win.setLocation(Math.max(left, edge - win.getWidth()), y);
	}
};

// THE LOCAL THRESHOLDING PREVIEW'S WINDOW. The settings fields sit in their
// three headed sections, and every way on is a button:
//   Preview         Re-render overlay, Assess different image (blue)
//   Brightness      Darker, Brighter, Reset (the macro's words):
//                   SmartRound's, on the preview
//   a debug button  Walk through thresholding steps, for the next render only
//   one row         Accept settings and continue (green), then Smart settings
//                   and Save and exit (grey)
// The fields are read back as typed whatever button is pressed; the macro
// parses and bounds them, as it did the dialog's.
//
// THE SPEC, one JavaScript object literal:
//   title     the window's title
//   warnings  red lines at the top, [] for none
//   sections  [{ heading, rows: [{ label, value, unit, hint }] }], in order;
//             value is the field's text as the macro formats it. A row
//             with items is a dropdown instead, { label, key, items,
//             index }: its label in the label column, the dropdown from
//             the field column on, across the rest of the row, so no
//             column widens (the nucleus path's Nuclei at the image edge)
//   labels    { rerender, next, steps, exit, smart, accept, brighter, darker,
//             reset }
//   image, lo, hi, zero, bright   as SmartRound's: the preview's ID, its display
//             range at every brightness step, and where step 0 sits in them
//   x, y      where the window goes
//   beside    optional: just left of the image's window, tops level, as
//             SmartRound.run places it, x and y kept when it has none
//   toggles   optional: settings a click flips, SmartRound.toggles's, on a line
//             of their own under the sections
//   moved     the red line shown, in place of an answer, when accept is pressed
//             with a field or dropdown changed since the picture was drawn
//   scripted  as SmartRound's
//
// THE ANSWER, lines joined by "\n":
//   button=<the button's text>
//   bright=<step>
//   values=<every field's text, in spec order, joined by ;>
//   <key>=<index> for each dropdown row, in spec order, after them
//   <key>=<1 or 0> for each toggle, in spec order, last
// CANCEL alone when the window was closed, HEADLESS when there is no screen.
var ThresholdPreview = {
	build: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var ij = Packages.ij;
		var self = this;
		var R = SmartRound;
		var k, j;
		// drawn: the values the picture on screen was drawn with, a field each
		var T = { spec: spec, answer: null, buttons: {}, fields: [], drawn: [], choices: [],
			reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
			latch: new Packages.java.util.concurrent.CountDownLatch(1),
			events: { restretched: 0 } };

		var dlg = new sw.JFrame("" + spec.title);
		// ImageJ's icon on the taskbar button, not Java's
		var ijFrame = ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) dlg.setIconImage(ijFrame.getIconImage());
		}
		dlg.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		T.dialog = dlg;
		var bg = new awt.Color(0xF0F0F0);
		var font = new awt.Font("SansSerif", awt.Font.PLAIN, 13);
		var hintFont = new awt.Font("SansSerif", awt.Font.PLAIN, 12);

		var root = new sw.JPanel();
		root.setLayout(new sw.BoxLayout(root, sw.BoxLayout.Y_AXIS));
		root.setBackground(bg);
		root.setBorder(sw.BorderFactory.createEmptyBorder(12, 14, 14, 14));
		T.root = root;

		// Warnings only when something is wrong, so no red means nothing to read
		for (k = 0; k < spec.warnings.length; k++) {
			var w = new sw.JLabel("" + spec.warnings[k]);
			w.setFont(font);
			w.setForeground(new awt.Color(0xC00000));
			w.setAlignmentX(0);
			root.add(w);
			root.add(sw.Box.createVerticalStrut(4));
		}
		if (spec.warnings.length > 0) root.add(sw.Box.createVerticalStrut(6));

		// The settings: label, field, unit, what it does. One grid per section,
		// with the label and unit columns one width in all three, so the fields
		// and hints line up. Each column as wide as its widest text and no wider
		// (the window carries no space it does not need); the
		// hints, the widest column, set the window's width
		var labelW = 0, unitW = 0;
		var fm = new sw.JLabel("").getFontMetrics(font);
		var hfm = new sw.JLabel("").getFontMetrics(hintFont);
		for (k = 0; k < spec.sections.length; k++) {
			for (j = 0; j < spec.sections[k].rows.length; j++) {
				var lw = fm.stringWidth("" + spec.sections[k].rows[j].label);
				if (lw > labelW) labelW = lw;
				// A dropdown row has no unit
				var uw = (spec.sections[k].rows[j].items != null) ? 0 : hfm.stringWidth("" + spec.sections[k].rows[j].unit);
				if (uw > unitW) unitW = uw;
			}
		}
		for (k = 0; k < spec.sections.length; k++) {
			var sec = spec.sections[k];
			var sp = R.section(sec.heading, bg, 13);
			sp.setLayout(new awt.GridBagLayout());
			var c = new awt.GridBagConstraints();
			c.insets = new awt.Insets(2, 4, 2, 6);
			c.anchor = awt.GridBagConstraints.WEST;
			for (j = 0; j < sec.rows.length; j++) {
				var row = sec.rows[j];
				var l = new sw.JLabel("" + row.label);
				l.setFont(font);
				l.setPreferredSize(new awt.Dimension(labelW + 2, l.getPreferredSize().height));
				// A dropdown row: from the field column to the row's end, which the
				// hints make wide enough, so no column of the grid widens for it
				if (row.items != null) {
					var cb = new sw.JComboBox(R.strings(row.items));
					cb.setFont(font);
					if (row.index >= 0 && row.index < row.items.length) cb.setSelectedIndex(row.index);
					c.gridy = j;
					c.gridx = 0; sp.add(l, c);
					c.gridx = 1; c.gridwidth = awt.GridBagConstraints.REMAINDER; sp.add(cb, c);
					c.gridwidth = 1;
					T.choices.push({ key: ("" + row.key).replace(/[^A-Za-z0-9]/g, ""), box: cb, drawn: cb.getSelectedIndex() });
					continue;
				}
				// 5 columns: the widest value the macro writes is "100.0" or "0.150",
				// and a column is an "m", wider than any digit
				var f = new sw.JTextField("" + row.value, 5);
				f.setFont(font);
				var u = new sw.JLabel("" + row.unit);
				u.setFont(hintFont);
				u.setPreferredSize(new awt.Dimension(unitW + 2, u.getPreferredSize().height));
				var h = new sw.JLabel("" + row.hint);
				h.setFont(hintFont);
				h.setForeground(new awt.Color(0x555555));
				c.gridy = j;
				c.gridx = 0; sp.add(l, c);
				c.gridx = 1; sp.add(f, c);
				// One space less between unit and hint, taken off
				// the unit's right inset rather than its width, which would clip it
				c.insets = new awt.Insets(2, 4, 2, Math.max(0, 6 - hfm.stringWidth(" ")));
				c.gridx = 2; sp.add(u, c);
				c.insets = new awt.Insets(2, 4, 2, 6);
				c.gridx = 3; c.weightx = 1; sp.add(h, c);
				c.weightx = 0;
				T.fields.push(f);
				T.drawn.push("" + row.value);
			}
			root.add(sp);
			root.add(sw.Box.createVerticalStrut(8));
		}

		var press = function(label) {
			return new awt.event.ActionListener({ actionPerformed: function(e) {
				if (T.answer != null) return;
				T.answer = self.answers(T, label);
				T.reply.set("" + T.answer);
				T.latch.countDown();
			} });
		};
		var line = function() {
			// No gap of its own, so a row starts flush with the sections above it
			var p = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
			p.setBackground(bg);
			p.setAlignmentX(0);
			return p;
		};

		// Settings a click flips, under the settings they sit with
		var togs = R.toggles(T, spec, bg, 0);
		if (togs != null) {
			root.add(togs);
			root.add(sw.Box.createVerticalStrut(8));
		}

		// Preview: the everyday answers, the large blue pair in the middle
		var ps = R.section("Preview", bg, 15);
		ps.setLayout(new awt.GridLayout(1, 2, 12, 0));
		var bRender = R.button(spec.labels.rerender, R.BLUE, 15);
		var bNext = R.button(spec.labels.next, R.BLUE, 15);
		bRender.addActionListener(press(spec.labels.rerender));
		bNext.addActionListener(press(spec.labels.next));
		ps.add(bRender);
		ps.add(bNext);
		root.add(ps);
		T.buttons.rerender = bRender;
		T.buttons.next = bNext;
		root.add(sw.Box.createVerticalStrut(8));

		// Brightness, as on the round window, acting on the preview itself
		root.add(R.brightness(T, spec, bg));
		root.add(sw.Box.createVerticalStrut(8));

		// The debug view, small, under the pair it is a variant of
		var drow = line();
		var bSteps = R.button(spec.labels.steps, 0, 12);
		bSteps.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(0xA8A8A8), 1),
			sw.BorderFactory.createEmptyBorder(5, 10, 5, 10)));
		bSteps.addActionListener(press(spec.labels.steps));
		drow.add(bSteps);
		root.add(drow);
		T.buttons.steps = bSteps;
		root.add(sw.Box.createVerticalStrut(14));

		// The ways off this screen, one row along the bottom:
		// the finish first, green, then Smart settings and Save and exit
		var arow = line();
		var bAccept = R.button(spec.labels.accept, R.GREEN, 14);
		var bSmart = R.button(spec.labels.smart, 0, 13);
		var bExit = R.button(spec.labels.exit, 0, 13);
		// What is accepted is what is drawn: a value typed and not rendered yet
		// was never seen, and one out of range would be changed without a word
		var accept = press(spec.labels.accept);
		var movedLine = new sw.JLabel(spec.moved == null ? "" : "" + spec.moved);
		movedLine.setFont(font);
		movedLine.setForeground(new awt.Color(0xC00000));
		movedLine.setAlignmentX(0);
		movedLine.setBorder(sw.BorderFactory.createEmptyBorder(8, 0, 0, 0));
		movedLine.setVisible(false);
		T.movedLine = movedLine;
		bAccept.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (spec.moved != null && self.moved(T)) {
				if (!movedLine.isVisible()) {
					movedLine.setVisible(true);
					dlg.pack();
				}
				return;
			}
			accept.actionPerformed(e);
		} }));
		bSmart.addActionListener(press(spec.labels.smart));
		bExit.addActionListener(press(spec.labels.exit));
		arow.add(bAccept);
		arow.add(sw.Box.createHorizontalStrut(10));
		arow.add(bSmart);
		arow.add(sw.Box.createHorizontalStrut(10));
		arow.add(bExit);
		root.add(arow);
		root.add(movedLine);
		T.buttons.accept = bAccept;
		T.buttons.smart = bSmart;
		T.buttons.exit = bExit;

		// Enter is Re-render overlay
		dlg.getRootPane().setDefaultButton(bRender);
		var none = function(e) {};
		dlg.addWindowListener(new awt.event.WindowListener({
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
		dlg.pack();
		return T;
	},

	// True when a field or dropdown no longer says what the picture was drawn
	// with. Numbers by value, so 5 and 5.00 are the same
	moved: function(T) {
		var k;
		for (k = 0; k < T.fields.length; k++) {
			var now = ("" + T.fields[k].getText()).replace(/^\s+|\s+$/g, "");
			if (now === T.drawn[k]) continue;
			if (now === "" || !(Number(now) === Number(T.drawn[k]))) return true;
		}
		for (k = 0; k < T.choices.length; k++) if (T.choices[k].box.getSelectedIndex() !== T.choices[k].drawn) return true;
		return false;
	},

	answers: function(T, pressed) {
		var v = [];
		// One line, ; between fields (a delimiter the macro's split never merges,
		// so an emptied field keeps its place): a separator, an equals sign or a
		// line break typed into a field would be read as structure
		for (var k = 0; k < T.fields.length; k++) v.push(("" + T.fields[k].getText()).replace(/[\r\n=;]/g, ""));
		var out = "button=" + pressed + "\nbright=" + T.bright + "\nvalues=" + v.join(";");
		for (var q = 0; q < T.choices.length; q++) out = out + "\n" + T.choices[q].key + "=" + T.choices[q].box.getSelectedIndex();
		var tog = SmartRound.toggleAnswers(T);
		for (var ta = 0; ta < tog.length; ta++) out = out + "\n" + tog[ta];
		return out;
	},

	show: function(spec) {
		return SmartRound.run(spec, function(s) { return ThresholdPreview.build(s); }, "rerender");
	}
};

// THE THRESHOLDING METHOD CHOICE (two buttons, not the
// Threshold with dropdown). One large button per method, side by side, each
// with its line of description under it; the first is the default, filled blue,
// and Enter presses it. A search left part way adds a third, first, button to
// resume it.
//
// THE SPEC, one JavaScript object literal:
//   title     the window's title
//   choices   [{ label, note }], in order; note may be ""
//   x, y      where the window goes
//   center    optional: centered across the usable screen, overriding x
//   above     optional: a screen y the window's bottom sits 8 px above, once
//             its height is known, overriding y (any window run() shows)
//   message   optional: what the program before said, in a white box above
//             the buttons, lines split on "\n", the first in bold, a line of
//             " " a gap (Segmentation's start window, after Image processing
//             went straight on into it: End of run.js's STRAIGHT ON)
//   scripted  as SmartRound's
//
// THE ANSWER: button=<the button's text>; CANCEL when the window was closed,
// HEADLESS when there is no screen.
var MethodChoice = {
	WIDTH: 260,

	// spec.message as a white box, or null for none. Plain labels, one a line:
	// the message is hand-wrapped by the program that wrote it
	messageBox: function(text) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var L = ("" + text).replace(/\r/g, "").split("\n");
		var any = false;
		for (var i = 0; i < L.length; i++) {
			if (L[i].replace(/\s+/g, "") != "") any = true;
		}
		if (!any) return null;
		var box = new sw.JPanel();
		box.setLayout(new sw.BoxLayout(box, sw.BoxLayout.Y_AXIS));
		box.setBackground(new awt.Color(0xFFFFFF));
		box.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(0xC4C4C4), 1),
			sw.BorderFactory.createEmptyBorder(10, 14, 12, 14)));
		box.setAlignmentX(0);
		var first = true;
		for (var j = 0; j < L.length; j++) {
			if (L[j].replace(/\s+/g, "") == "") {
				box.add(sw.Box.createVerticalStrut(8));
				continue;
			}
			var l = new sw.JLabel("" + L[j]);
			l.setFont(new awt.Font("SansSerif", first ? awt.Font.BOLD : awt.Font.PLAIN, first ? 14 : 13));
			l.setForeground(new awt.Color(first ? 0x1A1A1A : 0x333333));
			l.setAlignmentX(0);
			if (!first) box.add(sw.Box.createVerticalStrut(2));
			box.add(l);
			first = false;
		}
		box.setMaximumSize(new awt.Dimension(32767, box.getPreferredSize().height));
		return box;
	},

	build: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var ij = Packages.ij;
		var R = SmartRound;
		var k;
		var T = { spec: spec, answer: null, buttons: [], notes: [],
			reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
			latch: new Packages.java.util.concurrent.CountDownLatch(1) };

		var dlg = new sw.JFrame("" + spec.title);
		var ijFrame = ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) dlg.setIconImage(ijFrame.getIconImage());
		}
		dlg.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		T.dialog = dlg;
		var bg = new awt.Color(0xF0F0F0);

		var root = new sw.JPanel(new awt.GridLayout(1, spec.choices.length, 16, 0));
		root.setBackground(bg);
		root.setBorder(sw.BorderFactory.createEmptyBorder(16, 16, 16, 16));
		T.root = root;
		var press = function(label) {
			return new awt.event.ActionListener({ actionPerformed: function(e) {
				if (T.answer != null) return;
				T.answer = "button=" + label;
				T.reply.set("" + T.answer);
				T.latch.countDown();
			} });
		};
		for (k = 0; k < spec.choices.length; k++) {
			var ch = spec.choices[k];
			var col = new sw.JPanel();
			col.setLayout(new sw.BoxLayout(col, sw.BoxLayout.Y_AXIS));
			col.setBackground(bg);
			var b = R.button(ch.label, (k == 0) ? R.BLUE : 0, 15);
			b.setAlignmentX(0);
			b.setMaximumSize(new awt.Dimension(32767, b.getPreferredSize().height));
			b.addActionListener(press(ch.label));
			col.add(b);
			// Wrapped to the column; escaped, since a JLabel reads <html> as markup
			var text = ("" + ch.note).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
			var note = new sw.JLabel("<html><div style='width: " + this.WIDTH + "px'>" + text + "</div></html>");
			note.setFont(new awt.Font("SansSerif", awt.Font.PLAIN, 13));
			note.setForeground(new awt.Color(0x333333));
			note.setAlignmentX(0);
			col.add(sw.Box.createVerticalStrut(8));
			col.add(note);
			col.add(sw.Box.createVerticalGlue());
			root.add(col);
			T.buttons.push(b);
			T.notes.push(note);
		}
		dlg.getRootPane().setDefaultButton(T.buttons[0]);
		var none = function(e) {};
		dlg.addWindowListener(new awt.event.WindowListener({
			windowClosing: function(e) {
				if (T.answer != null) return;
				T.answer = "CANCEL";
				T.reply.set("CANCEL");
				T.latch.countDown();
			},
			windowOpened: none, windowClosed: none, windowIconified: none,
			windowDeiconified: none, windowActivated: none, windowDeactivated: none
		}));
		// What the program before said, above the buttons, inside the same margin
		T.message = this.messageBox(spec.message == null ? "" : spec.message);
		if (T.message != null) {
			var outer = new sw.JPanel();
			outer.setLayout(new sw.BoxLayout(outer, sw.BoxLayout.Y_AXIS));
			outer.setBackground(bg);
			outer.setBorder(sw.BorderFactory.createEmptyBorder(16, 16, 16, 16));
			root.setBorder(sw.BorderFactory.createEmptyBorder(0, 0, 0, 0));
			root.setAlignmentX(0);
			outer.add(T.message);
			outer.add(sw.Box.createVerticalStrut(14));
			outer.add(root);
			T.root = outer;
		}
		dlg.setContentPane(T.root);
		dlg.pack();
		// SmartRound.run focuses a button by name
		T.buttons.first = T.buttons[0];
		return T;
	},

	show: function(spec) {
		return SmartRound.run(spec, function(s) { return MethodChoice.build(s); }, "first");
	}
};

// THE THRESHOLDING CHANNEL AND METHOD (a button per
// channel in place of the dialog's dropdown, built on Setup's channel table,
// then merged with the method choice). Image processing's first question, in
// one window.
//
// At the top, under spec.question, one button per channel that can be
// thresholded, side by side and all one width, each naming the channel, what
// it shows, and its color as a dot; exactly one is chosen, drawn pale blue
// with a blue edge. Choosing one moves spec.image to that
// channel at once, so the operator sees what they are choosing. With no
// channels in the spec, the question and the row are left out.
//
// Below, in a white box of their own under spec.methodsTitle (set
// apart from the channels), the ways on: one large button per
// method, side by side, each with its line of description under it, as
// MethodChoice draws them; the first is filled blue and on Enter. A search left part way is offered as a resume
// button, first (spec.resume 0), usable only while the channel it was
// searching on is chosen (spec.resumeAt): on any other channel it is greyed,
// and the blue fill and Enter move to the method after it.
//
// SEVERAL CHANNELS AT ONCE (spec.most, for Cellpose-SAM's
// more channels). With spec.most above 0 a press turns a channel on or off,
// rather than choosing it alone, and any number up to spec.most can be on. A
// channel given as fixed is on and greyed, the pale blue drawn faded, and a
// press does nothing: Cellpose's channel to segment and nucleus channel. Once
// spec.most are on, a press on a channel that is off turns it on and turns off
// the one turned on longest ago, so with room for one more the choice moves
// freely from channel to channel, and no channel is ever locked out.
// A press on a channel that is on turns it off. A press that
// turns a channel on moves the picture to it, as choosing one does. Fixed
// channels count toward spec.most.
//
// THE SPEC, one JavaScript object literal:
//   title     the window's title
//   question  the line over the channels
//   channels  [{ label, shows, c, rgb, off, fixed, on }]: the button's two
//             lines; c is the channel's slot in spec.image, 0 for none; rgb is
//             its color as one number, or -1 for no dot; off true draws it
//             greyed, and a press does nothing (Cellpose's nucleus screen).
//             With spec.most: fixed true, on and greyed; on true, on as the
//             window opens. May be empty
//   most      optional: the most channels on at once, fixed ones included,
//             for several at once (above); 0 or none for one
//   chosen    the index chosen as the window opens
//   methods   [{ label, note }], in order; note may be ""
//   methodsTitle  the heading inside the methods' box; "" for none
//   widthFrac optional: the window at least this fraction of the usable
//             screen's width
//   below     optional: spec.image's window placed under this one (placeImage)
//   resume    0 when methods[0] is the resume button, -1 for none
//   resumeAt  the channel index on which it can be pressed
//   image     the preview's ImagePlus ID, or 0 for none
//   x, y      where the window goes with no picture on screen
//   beside    true: just left of the picture, tops level (SmartRound.run)
//   scripted  as SmartRound's
//
// THE ANSWER, lines joined by "\n":
//   button=<the method button's text>
//   channel=<the index chosen; 0 with no channels>
//   channels=<with spec.most: the index of every channel on, fixed ones
//            included, in order, a comma between>
// CANCEL when the window was closed, HEADLESS when there is no screen.
//
// Opening changes nothing on the image: the macro has already put it on the
// chosen channel.
var ChannelChoice = {
	CHOSEN: 0xD5E5F5,
	// A fixed channel (several at once): the chosen look, faded
	FIXED: 0xE6ECF2,
	FIXED_EDGE: 0xA9BCCF,
	NOTE_W: 210,

	build: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var ij = Packages.ij;
		var self = this;
		var R = SmartRound;
		var k;
		var T = { spec: spec, answer: null, buttons: {}, channels: [], methods: [], notes: [],
			chosen: spec.chosen,
			reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
			latch: new Packages.java.util.concurrent.CountDownLatch(1),
			events: { swapped: 0 } };
		if (!(T.chosen >= 0 && T.chosen < spec.channels.length)) T.chosen = 0;
		// Several at once (SEVERAL CHANNELS AT ONCE): which are on, the fixed ones
		// first and then those given on, in order, while there is room. T.order
		// holds the ones that are on and not fixed, in the order they came on:
		// its first gives way when a press finds spec.most on
		T.most = (spec.most > 0) ? spec.most : 0;
		T.many = T.most > 0;
		T.on = [];
		T.order = [];
		for (k = 0; k < spec.channels.length; k++) T.on.push(T.many && spec.channels[k].fixed === true);
		for (k = 0; k < spec.channels.length; k++) {
			var startOn = spec.channels[k].on === true && spec.channels[k].off !== true;
			if (T.many && startOn && !T.on[k] && self.count(T) < T.most) {
				T.on[k] = true;
				T.order.push(k);
			}
		}

		var dlg = new sw.JFrame("" + spec.title);
		var ijFrame = ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) dlg.setIconImage(ijFrame.getIconImage());
		}
		dlg.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		T.dialog = dlg;
		var bg = new awt.Color(0xF0F0F0);
		T.imp = (spec.image != 0) ? ij.WindowManager.getImage(spec.image) : null;

		var root = new sw.JPanel();
		root.setLayout(new sw.BoxLayout(root, sw.BoxLayout.Y_AXIS));
		root.setBackground(bg);
		root.setBorder(sw.BorderFactory.createEmptyBorder(16, 16, 16, 16));
		T.root = root;

		// The channels, all one width: GridLayout
		if (spec.channels.length > 0) {
			var q = new sw.JLabel("" + spec.question);
			q.setFont(new awt.Font("SansSerif", awt.Font.BOLD, 15));
			q.setForeground(new awt.Color(0x1A1A1A));
			q.setAlignmentX(0);
			root.add(q);
			root.add(sw.Box.createVerticalStrut(12));
			// Two rows from 6 channels: one row of them is wider than a small screen
			var row = new sw.JPanel(new awt.GridLayout((spec.channels.length > 5) ? 2 : 1, 0, 10, 10));
			row.setBackground(bg);
			row.setAlignmentX(0);
			// A greyed channel is drawn grey and refuses its press here, never
			// setEnabled(false), whose look the platform decides (guidelines, The main menu)
			var pick = function(n) {
				return new awt.event.ActionListener({ actionPerformed: function(e) {
					if (spec.channels[n].off === true) return;
					if (T.many) T.flip(n);
					else T.pick(n);
				} });
			};
			for (k = 0; k < spec.channels.length; k++) {
				var b = R.button("", 0, 14);
				b.setFont(new awt.Font("SansSerif", awt.Font.PLAIN, 14));
				if (spec.channels[k].rgb >= 0) {
					b.setIcon(this.dot(spec.channels[k].rgb));
					b.setIconTextGap(10);
				}
				b.addActionListener(pick(k));
				if (!T.many) this.style(b, spec.channels[k], k == T.chosen);
				row.add(b);
				T.channels.push(b);
			}
			if (T.many) this.restyle(T);
			root.add(row);
			root.add(sw.Box.createVerticalStrut(22));
		}

		// The ways on, in a white box of their own under their own heading, so
		// they read apart from the channels: a column each, the button, then its
		// line under it
		var white = new awt.Color(0xFFFFFF);
		var box = new sw.JPanel();
		box.setLayout(new sw.BoxLayout(box, sw.BoxLayout.Y_AXIS));
		box.setBackground(white);
		box.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(0xC4C4C4), 1),
			sw.BorderFactory.createEmptyBorder(14, 16, 16, 16)));
		box.setAlignmentX(0);
		T.box = box;
		if (("" + spec.methodsTitle) != "" && spec.methodsTitle != null) {
			var mq = new sw.JLabel("" + spec.methodsTitle);
			mq.setFont(new awt.Font("SansSerif", awt.Font.BOLD, 15));
			mq.setForeground(new awt.Color(0x1A1A1A));
			mq.setAlignmentX(0);
			box.add(mq);
			box.add(sw.Box.createVerticalStrut(12));
		}
		var mrow = new sw.JPanel(new awt.GridLayout(1, spec.methods.length, 16, 0));
		mrow.setBackground(white);
		mrow.setAlignmentX(0);
		var press = function(label) {
			return new awt.event.ActionListener({ actionPerformed: function(e) {
				if (T.answer != null) return;
				T.answer = self.answers(T, label);
				T.reply.set("" + T.answer);
				T.latch.countDown();
			} });
		};
		// The buttons first, so the lines can wrap to the widest: GridLayout makes
		// every column that wide
		var noteW = this.NOTE_W;
		for (k = 0; k < spec.methods.length; k++) {
			var mb = R.button(spec.methods[k].label, (k == 0) ? R.BLUE : 0, 15);
			mb.setAlignmentX(0);
			mb.setMaximumSize(new awt.Dimension(32767, mb.getPreferredSize().height));
			mb.addActionListener(press(spec.methods[k].label));
			T.methods.push(mb);
			noteW = Math.max(noteW, mb.getPreferredSize().width - 2);
		}
		for (k = 0; k < spec.methods.length; k++) {
			var m = spec.methods[k];
			var col = new sw.JPanel();
			col.setLayout(new sw.BoxLayout(col, sw.BoxLayout.Y_AXIS));
			col.setBackground(white);
			col.add(T.methods[k]);
			var note = new sw.JLabel(this.noteHtml(m.note, noteW));
			note.setFont(new awt.Font("SansSerif", awt.Font.PLAIN, 13));
			note.setForeground(new awt.Color(0x333333));
			note.setAlignmentX(0);
			col.add(sw.Box.createVerticalStrut(8));
			col.add(note);
			col.add(sw.Box.createVerticalGlue());
			mrow.add(col);
			T.notes.push(note);
		}
		box.add(mrow);
		root.add(box);
		T.mrow = mrow;
		var rp = dlg.getRootPane();
		rp.setDefaultButton(T.methods[0]);
		// SmartRound.run focuses a button by name
		T.buttons.first = T.methods[0];

		// The resume button, first, usable only on its own channel; greyed, it
		// hands the blue fill, Enter and the focus to the method after it
		var paint = function(b, blue) {
			b.setBackground(new awt.Color(blue ? R.BLUE : R.GREY));
			b.setForeground(new awt.Color(blue ? 0xFFFFFF : 0x1A1A1A));
			b.setBorder(sw.BorderFactory.createCompoundBorder(
				sw.BorderFactory.createLineBorder(new awt.Color(blue ? R.BLUE : 0xA8A8A8), 1),
				sw.BorderFactory.createEmptyBorder(10, 18, 10, 18)));
		};
		T.resumable = function() {
			if (spec.resume != 0 || T.methods.length < 2) return;
			var on = T.chosen == spec.resumeAt;
			T.methods[0].setEnabled(on);
			paint(T.methods[0], on);
			paint(T.methods[1], !on);
			var dflt = on ? T.methods[0] : T.methods[1];
			rp.setDefaultButton(dflt);
			T.buttons.first = dflt;
		};

		// Every channel button redrawn chosen or not; with draw, the picture
		// moved to the chosen channel
		T.pick = function(n, draw) {
			if (T.answer != null) return;
			if (draw === undefined) draw = true;
			T.chosen = n;
			for (var a = 0; a < T.channels.length; a++) self.style(T.channels[a], spec.channels[a], a == n);
			T.resumable();
			if (draw && T.imp != null && spec.channels[n].c > 0) {
				T.imp.setC(spec.channels[n].c);
				T.imp.updateAndDraw();
				T.events.swapped++;
			}
		};
		T.resumable();

		// Several at once: a channel turned on or off, never a fixed one. Turned
		// on while spec.most are on, the one on longest gives way to it (with
		// none to give way, every one on being fixed, nothing changes). Turned
		// on, the picture moves to it
		T.flip = function(n) {
			if (T.answer != null) return;
			var ch = spec.channels[n];
			if (ch.fixed === true || ch.off === true) return;
			var at = T.order.indexOf(n);
			if (T.on[n]) {
				T.on[n] = false;
				if (at >= 0) T.order.splice(at, 1);
			} else {
				if (self.count(T) >= T.most) {
					if (T.order.length == 0) return;
					T.on[T.order.shift()] = false;
				}
				T.on[n] = true;
				T.order.push(n);
			}
			T.chosen = n;
			self.restyle(T);
			if (T.on[n] && T.imp != null && ch.c > 0) {
				T.imp.setC(ch.c);
				T.imp.updateAndDraw();
				T.events.swapped++;
			}
		};

		var none = function(e) {};
		dlg.addWindowListener(new awt.event.WindowListener({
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
		dlg.pack();
		this.widen(T, spec);
		this.placeImage(T, spec);
		return T;
	},

	// A method's line as a table, not a div: a div reports a wider preferred
	// width than it wraps to [rulebook, a script-host window]. Escaped, since a
	// JLabel reads <html> as markup
	noteHtml: function(note, w) {
		var text = ("" + note).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
		if (text == "") return " ";
		return "<html><table width=" + w + " cellpadding=0 cellspacing=0><tr><td>" + text + "</td></tr></table></html>";
	},

	// spec.widthFrac of the usable screen's width at least (a
	// much wider window), the method lines rewrapped to the wider columns.
	// GridLayout gives every column the same width, so one width fits all
	widen: function(T, spec) {
		var awt = Packages.java.awt;
		if (!(spec.widthFrac > 0)) return;
		var area = awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
		var want = Math.round(area.width * spec.widthFrac);
		var dlg = T.dialog;
		if (dlg.getWidth() >= want) return;
		// Every panel inside the root grows by what the window does
		var extra = want - dlg.getWidth();
		var rootW = T.root.getWidth() + extra;
		var m = T.methods.length;
		var colW = Math.floor((T.mrow.getWidth() + extra - 16 * (m - 1)) / m);
		for (var k = 0; k < m; k++) T.notes[k].setText(this.noteHtml(spec.methods[k].note, colW - 2));
		var pref = T.root.getPreferredSize();
		T.root.setPreferredSize(new awt.Dimension(Math.max(pref.width, rootW) | 0, pref.height | 0));
		dlg.pack();
	},

	// spec.below: the preview's window under this one, across the usable screen
	// and as tall as fits, then centered on its real width, as Setup puts its
	// representative image under the channel table. Placed here because the
	// script knows its own window's height and the usable screen; the window is
	// placed where SmartRound.run's spec.center puts it, at spec.y. Nothing to
	// place without a window
	placeImage: function(T, spec) {
		if (!spec.below || T.imp == null) return;
		var win = T.imp.getWindow();
		if (win == null) return;
		var area = Packages.java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
		var top = spec.y + T.dialog.getHeight() + 8;
		if (top > area.y + area.height * 0.5) top = area.y + area.height * 0.5;
		var h = area.y + area.height - top;
		win.setLocationAndSize(area.x | 0, top | 0, area.width | 0, h | 0);
		var x = area.x + Math.max(0, Math.floor((area.width - win.getWidth()) / 2));
		win.setLocation(x | 0, top | 0);
		T.events.placed = 1;
	},

	// A channel's button, chosen (pale blue, a blue edge one pixel wider and
	// padding one less, so it stays the same size) or not (the grey button).
	// Fixed (several at once): on and greyed, the pale blue and its edge faded
	// and the words grey. many: a press on a chosen one turns it off, so it
	// keeps the hand
	style: function(b, ch, on, many) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var R = SmartRound;
		var esc = function(s) { return ("" + s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); };
		var off = ch.off === true;
		var fixed = ch.fixed === true;
		var sub = off ? "#A8A8A8" : (fixed ? "#93A4B5" : (on ? "#1F5C99" : "#555555"));
		var head = "<b>" + esc(ch.label) + "</b>";
		if (off) head = "<font color=#A8A8A8>" + head + "</font>";
		if (fixed) head = "<font color=#7F92A6>" + head + "</font>";
		var html = "<html>" + head;
		if (("" + ch.shows) != "") html += "<br><font color=" + sub + ">" + esc(ch.shows) + "</font>";
		b.setText(html + "</html>");
		R.chosen(b, on || fixed);
		if (off) b.setBackground(new awt.Color(0xEDEDED));
		if (fixed) {
			b.setBackground(new awt.Color(this.FIXED));
			b.setBorder(sw.BorderFactory.createCompoundBorder(
				sw.BorderFactory.createLineBorder(new awt.Color(this.FIXED_EDGE), 2),
				sw.BorderFactory.createEmptyBorder(9, 17, 9, 17)));
		}
		var still = off || fixed || (on && many !== true);
		b.setCursor(still ? awt.Cursor.getDefaultCursor() : awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR));
	},

	// Several at once: how many channels are on
	count: function(T) {
		var n = 0;
		for (var a = 0; a < T.on.length; a++) if (T.on[a]) n++;
		return n;
	},

	// Several at once: every channel button redrawn, on or not. One that is
	// off stays pressable however many are on (T.flip)
	restyle: function(T) {
		for (var a = 0; a < T.channels.length; a++) this.style(T.channels[a], T.spec.channels[a], T.on[a], true);
	},

	// The channel's color as a dot, ringed so white and yellow show on grey
	dot: function(rgb) {
		var awt = Packages.java.awt;
		var s = 14;
		return new Packages.javax.swing.Icon({
			getIconWidth: function() { return s; },
			getIconHeight: function() { return s; },
			paintIcon: function(comp, g, x, y) {
				g.setRenderingHint(awt.RenderingHints.KEY_ANTIALIASING, awt.RenderingHints.VALUE_ANTIALIAS_ON);
				g.setColor(new awt.Color(rgb));
				g.fillOval(x + 1, y + 1, s - 2, s - 2);
				g.setColor(new awt.Color(0x6A6A6A));
				g.drawOval(x + 1, y + 1, s - 3, s - 3);
			}
		});
	},

	answers: function(T, pressed) {
		var out = "button=" + pressed + "\nchannel=" + T.chosen;
		if (!T.many) return out;
		var on = [];
		for (var a = 0; a < T.on.length; a++) if (T.on[a]) on.push(a);
		return out + "\nchannels=" + on.join(",");
	},

	show: function(spec) {
		return SmartRound.run(spec, function(s) { return ChannelChoice.build(s); }, "first");
	}
};

// THE DEBUG WALK THROUGH THE THRESHOLDING STEPS (a dialog
// grew and shrank with each step's text, so its OK moved
// under the pointer and a click meant for it landed on Skip). One size for
// every step: the two lines are a fixed width, cut short with "..." if ever
// longer, so the buttons stand in the same place each time. Previous step and
// Next step at the right, Next the blue default on Enter; Skip to the outline
// alone at the left, away from them.
//
// THE SPEC, one JavaScript object literal:
//   title     the window's title (the step, and how far along)
//   last      the first line: the step shown and what it did
//   next      the second line: the step that follows
//   first     true on the first step, where Previous step is greyed
//   labels    { previous, next, skip }
//   x, y      where the window goes
//   scripted  as SmartRound's
//
// THE ANSWER: button=<the button's text>; CANCEL when the window was closed,
// HEADLESS when there is no screen.
var StepWindow = {
	TEXT_WIDTH: 520,
	// As wide as its longer line needs, up to this
	TEXT_MOST: 760,

	build: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var ij = Packages.ij;
		var R = SmartRound;
		var T = { spec: spec, answer: null, buttons: {}, lines: [],
			reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
			latch: new Packages.java.util.concurrent.CountDownLatch(1) };

		var dlg = new sw.JFrame("" + spec.title);
		var ijFrame = ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) dlg.setIconImage(ijFrame.getIconImage());
		}
		dlg.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		dlg.setResizable(false);
		T.dialog = dlg;
		var bg = new awt.Color(0xF0F0F0);
		var font = new awt.Font("SansSerif", awt.Font.PLAIN, 14);

		var root = new sw.JPanel();
		root.setLayout(new sw.BoxLayout(root, sw.BoxLayout.Y_AXIS));
		root.setBackground(bg);
		root.setBorder(sw.BorderFactory.createEmptyBorder(14, 16, 14, 16));
		T.root = root;

		// Plain text, not HTML, so a long line is cut rather than wrapped onto a
		// second row that would push the buttons down
		var texts = ["" + spec.last, "" + spec.next];
		var wide = this.TEXT_WIDTH;
		for (var m = 0; m < texts.length; m++) {
			var ml = new sw.JLabel(texts[m]);
			ml.setFont(font);
			wide = Math.max(wide, Math.min(this.TEXT_MOST, ml.getPreferredSize().width));
		}
		for (var k = 0; k < texts.length; k++) {
			var l = new sw.JLabel(texts[k]);
			l.setFont(font);
			var d = new awt.Dimension(wide | 0, l.getPreferredSize().height);
			l.setPreferredSize(d);
			l.setMinimumSize(d);
			l.setMaximumSize(d);
			l.setAlignmentX(0);
			if (k > 0) root.add(sw.Box.createVerticalStrut(6));
			root.add(l);
			T.lines.push(l);
		}
		root.add(sw.Box.createVerticalStrut(16));

		var press = function(label) {
			return new awt.event.ActionListener({ actionPerformed: function(e) {
				if (T.answer != null) return;
				T.answer = "button=" + label;
				T.reply.set("" + T.answer);
				T.latch.countDown();
			} });
		};
		var row = new sw.JPanel(new awt.BorderLayout(0, 0));
		row.setBackground(bg);
		row.setAlignmentX(0);
		var bSkip = R.button(spec.labels.skip, 0, 13);
		var nav = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.RIGHT, 0, 0));
		nav.setBackground(bg);
		var bPrev = R.button(spec.labels.previous, 0, 14);
		var bNext = R.button(spec.labels.next, R.BLUE, 14);
		bSkip.addActionListener(press(spec.labels.skip));
		bPrev.addActionListener(press(spec.labels.previous));
		bNext.addActionListener(press(spec.labels.next));
		bPrev.setEnabled(!spec.first);
		nav.add(bPrev);
		nav.add(sw.Box.createHorizontalStrut(10));
		nav.add(bNext);
		row.add(bSkip, awt.BorderLayout.WEST);
		row.add(nav, awt.BorderLayout.EAST);
		// The row as wide as the text, so the window's width is the text's alone
		var rd = new awt.Dimension(wide | 0, row.getPreferredSize().height);
		row.setPreferredSize(rd);
		row.setMaximumSize(rd);
		root.add(row);
		T.buttons.skip = bSkip;
		T.buttons.previous = bPrev;
		T.buttons.next = bNext;

		dlg.getRootPane().setDefaultButton(bNext);
		var none = function(e) {};
		dlg.addWindowListener(new awt.event.WindowListener({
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
		dlg.pack();
		return T;
	},

	show: function(spec) {
		return SmartRound.run(spec, function(s) { return StepWindow.build(s); }, "next");
	}
};

// THE COMPOSITE RENDER'S LIVE PICTURES (Composite render.groovy).
// A screen with brightness buttons shows an RGB picture the render
// painted, carrying a copy of the composite it came from and the factor it was
// painted at. A press moves the copy's ranges and repaints the picture through
// the render the macro loaded (fluoromap.composite.obj), so no press needs the
// macro. A picture carrying no copy is not one of these, and is set as before.
var CompositeView = {
	KEY: "FluoroMAP.composite.source",

	carries: function(imp) {
		return imp != null && imp.getProperty(this.KEY) != null;
	},

	// Channel c (0 up) at ranges[c].lo to .hi, a null entry left as it is, then
	// the picture repainted. "" when it was, or what went wrong.
	repaint: function(imp, ranges) {
		var r = Packages.ij.IJ.getProperty("fluoromap.composite.obj");
		if (r == null) return "the composite render is not loaded";
		for (var c = 0; c < ranges.length; c++) {
			if (ranges[c] == null) continue;
			var a = "" + r.range(imp, c + 1, ranges[c].lo, ranges[c].hi);
			if (a != "OK") return a;
		}
		var b = "" + r.redraw(imp);
		return (b == "OK") ? "" : b;
	}
};

// THE CHANNEL DISPLAY WINDOW, in the Hand-drawn Image processing (buttons, not
// the Channel display dialog's lists and its
// Finished box). Laid out as the local thresholding preview's window:
//   Preview      View new image (blue)
//   Brightness   a row per included channel: Decrease brightness, Increase
//                brightness, Reset, and the press the channel is at
//   last         Finished, process all images with current display (green)
//
// BRIGHTNESS IS LIVE, ON spec.image, ONE CHANNEL AT A TIME. A press moves that
// channel one press brighter or darker and Reset puts it back on press 0,
// Standard. The presses are the Smart settings round's: press 1 is
// ImageJ's Auto when its floor is lower, then up to 28 narrowing the top, and
// 6 darker. Nothing is rendered ahead: each channel carries its display range
// at every press (c.lo, c.hi), measured by the macro on the preview, and a
// press only puts one on the channel. A channel the preview does not show (c.c
// 0: an RGB source, whose range would be its pixels)
// still steps, since the press is what its saved images carry, and touches no
// image.
//
// THE SPEC, one JavaScript object literal:
//   title     the window's title
//   channels  [{ label, step, first, last, c, lo, hi }], one per included
//             channel: step the press it opens at (0 is Standard, negative
//             darker), first and last its darkest and brightest press, c the
//             preview's channel it is (1 up, 0 for none), lo and hi its range
//             at every press from first ([] when c is 0)
//   image     the preview's ImagePlus ID, or 0 for none
//   labels    { next, done, brighter, darker, reset }
//   x, y      where the window goes with no preview on screen
//   beside    true: just left of the preview, tops level (SmartRound.run)
//   scripted  as SmartRound's
//
// THE ANSWER, lines joined by "\n":
//   button=<the button's text>
//   steps=<every channel's press, in spec order, joined by ,>
// CANCEL alone when the window was closed, HEADLESS when there is no screen.
var ChannelDisplay = {
	// What the row shows for press s
	label: function(s) {
		if (s == 0) return "Standard";
		if (s > 0) return "Brighter " + s;
		return "Darker " + (-s);
	},

	build: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var ij = Packages.ij;
		var self = this;
		var R = SmartRound;
		var k;
		var T = { spec: spec, answer: null, buttons: {}, rows: [],
			reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
			latch: new Packages.java.util.concurrent.CountDownLatch(1),
			events: { restretched: 0 } };

		var dlg = new sw.JFrame("" + spec.title);
		var ijFrame = ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) dlg.setIconImage(ijFrame.getIconImage());
		}
		dlg.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		T.dialog = dlg;
		var bg = new awt.Color(0xF0F0F0);
		var font = new awt.Font("SansSerif", awt.Font.PLAIN, 13);
		var hintFont = new awt.Font("SansSerif", awt.Font.PLAIN, 12);
		T.imp = (spec.image != 0) ? ij.WindowManager.getImage(spec.image) : null;

		var root = new sw.JPanel();
		root.setLayout(new sw.BoxLayout(root, sw.BoxLayout.Y_AXIS));
		root.setBackground(bg);
		root.setBorder(sw.BorderFactory.createEmptyBorder(12, 14, 14, 14));
		T.root = root;

		var press = function(label) {
			return new awt.event.ActionListener({ actionPerformed: function(e) {
				if (T.answer != null) return;
				T.answer = self.answers(T, label);
				T.reply.set("" + T.answer);
				T.latch.countDown();
			} });
		};

		// Preview: View new image
		var ps = R.section("Preview", bg, 15);
		ps.setLayout(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
		var bNext = R.button(spec.labels.next, R.BLUE, 15);
		bNext.addActionListener(press(spec.labels.next));
		ps.add(bNext);
		T.buttons.next = bNext;
		root.add(ps);
		root.add(sw.Box.createVerticalStrut(8));

		// Brightness: label, the two buttons, the press. The press's column is as
		// wide as the widest any row reaches, so a press never resizes the window
		var bs = R.section("Brightness", bg, 13);
		bs.setLayout(new awt.GridBagLayout());
		var c = new awt.GridBagConstraints();
		c.insets = new awt.Insets(2, 4, 2, 8);
		c.anchor = awt.GridBagConstraints.WEST;
		var hfm = new sw.JLabel("").getFontMetrics(hintFont);
		var stepW = hfm.stringWidth(this.label(0));
		for (k = 0; k < spec.channels.length; k++) {
			var ends = [spec.channels[k].first, spec.channels[k].last];
			for (var e0 = 0; e0 < 2; e0++) {
				var sw0 = hfm.stringWidth(this.label(ends[e0]));
				if (sw0 > stepW) stepW = sw0;
			}
		}
		for (k = 0; k < spec.channels.length; k++) {
			T.rows.push(this.row(T, spec, k, bs, c, font, hintFont, stepW));
		}
		root.add(bs);
		root.add(sw.Box.createVerticalStrut(14));
		if (T.rows.length > 0) T.buttons.brighter = T.rows[0].up;

		// Finished, last and on its own at the bottom left, as Accept outlines is
		var arow = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
		arow.setBackground(bg);
		arow.setAlignmentX(0);
		var bDone = R.button(spec.labels.done, R.GREEN, 14);
		bDone.addActionListener(press(spec.labels.done));
		arow.add(bDone);
		root.add(arow);
		T.buttons.done = bDone;
		// SmartRound.run focuses a button by name: View new image, never Finished,
		// which Space would press
		T.buttons.first = T.buttons.next;

		// Enter is View new image, the one press that changes nothing kept
		dlg.getRootPane().setDefaultButton(T.buttons.next);
		var none = function(e) {};
		dlg.addWindowListener(new awt.event.WindowListener({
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
		dlg.pack();
		return T;
	},

	// One channel's row, in a function of its own so each row's listeners keep
	// their own channel (ES5 has no block scope). Returns { down, up, reset, name,
	// step, set }; set(s, draw) moves the row to step s, and draw puts that
	// step's range on the preview.
	row: function(T, spec, k, panel, c, font, hintFont, stepW) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var R = SmartRound;
		var ch = spec.channels[k];
		var first = ch.first;
		var last = ch.last;
		var self = this;
		var imp = T.imp;
		var W = { step: 0 };
		var l = new sw.JLabel("" + ch.label);
		l.setFont(font);
		var bDown = R.button(spec.labels.darker, 0, 13);
		var bUp = R.button(spec.labels.brighter, 0, 13);
		var bReset = R.button(spec.labels.reset, 0, 13);
		var name = new sw.JLabel(this.label(0));
		name.setFont(hintFont);
		name.setForeground(new awt.Color(0x555555));
		name.setPreferredSize(new awt.Dimension(stepW + 2, name.getPreferredSize().height));
		c.gridy = k;
		c.gridx = 0; panel.add(l, c);
		c.gridx = 1; panel.add(bDown, c);
		c.gridx = 2; panel.add(bUp, c);
		c.gridx = 3; panel.add(bReset, c);
		c.gridx = 4; c.weightx = 1; panel.add(name, c);
		c.weightx = 0;
		W.down = bDown;
		W.up = bUp;
		W.reset = bReset;
		W.name = name;
		// THE CHANNEL IS MADE CURRENT AND DRAWN BEFORE ITS RANGE IS SET. A
		// composite on screen copies the current channel's range from its own
		// per-channel store whenever the current channel changes, at the next
		// draw, so a range set before that draw would be overwritten by the old
		// one [read from the 1.54p bytecode: CompositeImage.updateImage, and
		// setDisplayRange leaves that store alone when there is a window]
		W.set = function(s, draw) {
			if (s < first) s = first;
			if (s > last) s = last;
			W.step = s;
			bDown.setEnabled(s > first);
			bUp.setEnabled(s < last);
			bReset.setEnabled(s != 0);
			name.setText(self.label(s));
			if (draw && imp != null && ch.c > 0) {
				if (CompositeView.carries(imp)) {
					// The render's picture: this channel's range on its copy, repainted
					var rs = [];
					for (var q = 0; q < ch.c; q++) rs.push(null);
					rs[ch.c - 1] = { lo: ch.lo[s - first], hi: ch.hi[s - first] };
					var f = CompositeView.repaint(imp, rs);
					if (f != "") T.events.fault = f;
				} else {
					imp.setC(ch.c);
					imp.updateAndDraw();
					imp.setDisplayRange(ch.lo[s - first], ch.hi[s - first]);
					imp.updateAndDraw();
				}
				T.events.restretched++;
			}
		};
		bDown.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) { W.set(W.step - 1, true); } }));
		bUp.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) { W.set(W.step + 1, true); } }));
		bReset.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) { W.set(0, true); } }));
		// Opening changes nothing on the image: the macro has already put every
		// channel at its step
		W.set(ch.step, false);
		return W;
	},

	answers: function(T, pressed) {
		var s = [];
		for (var k = 0; k < T.rows.length; k++) s.push(T.rows[k].step);
		return "button=" + pressed + "\nsteps=" + s.join(",");
	},

	show: function(spec) {
		return SmartRound.run(spec, function(s) { return ChannelDisplay.build(s); }, "first");
	}
};

// CELL SEPARATION'S PAINT SCREEN WINDOW (buttons, not the
// Manual segmentation dialog's Paint color and Brightness lists and its
// Discard box). Beside the picture being cut, laid out as the channel display:
//   the line     which image of how many
//   Directions   what the brush does, a table of action and effect
//   Brightness   Decrease brightness, Increase brightness and Reset, presses
//                with no names
//   Paint color  one plain dropdown, not a section: a minor setting
//   last row     Save outlines (green) at the left; Save no outlines (grey) at
//                the right, away from it
//
// BRIGHTNESS AND COLOR ARE LIVE, AND NEITHER LOSES A STROKE. Both are the
// brush's: a brightness press goes to its brighten, which scales the picture as
// first drawn by 1 / factor and puts the result under the cuts already made, and
// a color goes to its recolor. So this file is evaluated with "Cell separation
// brush.js" ahead of it - see SeparationWindowCall in Cell separation. The first
// thing either answers that is not success is kept and answered as fault=, since
// a listener's exception is otherwise lost on the event thread.
//
// THE PRESSES ARE THE OTHER SCREENS': up to 28 brighter
// and 6 darker, each scaling the picture as drawn, never a hidden copy redrawn
// (too slow, and Reset would not come back). Reset
// goes to press 0, which is that picture exactly. The picture is baked, so
// press 1 is not ImageJ's Auto here as it is on the live screens.
//
// NOTHING HERE KEEPS THE KEYBOARD. Space held over the picture pans it, and with
// a button here focused the same Space would press that button. The window still
// becomes the active one when it opens and on a press, so the picture is given
// the keyboard back each time (keysTo).
//
// THE SPEC, one JavaScript object literal:
//   title     the window's title
//   progress  the line at the top
//   help      [[action, effect], ...], the Directions table
//   image     the picture being cut, its ImagePlus ID, or 0 for none
//   factors   each press's factor, the darkest first; a press shows the
//             picture as drawn times 1 / factor
//   zero      where press 0 (factor 1) is in factors
//   bright    the press to open at, negative darker; the macro draws press 0,
//             and another press is put on the picture as the window is built
//   colors    [{ name, rgb }], the paint colors
//   color     the index of the color in use
//   labels    { done, discard, brighter, darker, reset, color }
//   x, y      where the window goes with no picture on screen
//   beside    true: just left of the picture, tops level (SmartRound.run)
//   scripted  as SmartRound's
//
// THE ANSWER, lines joined by "\n":
//   button=<the button's text>
//   bright=<press>, negative for a darker one
//   color=<index>
//   fault=<what went wrong drawing a press or a color, or nothing>
// CANCEL alone when the window or the picture's window was closed, HEADLESS
// when there is no screen.
var SeparationWindow = {
	HELP_WIDTH: 350,

	build: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var ij = Packages.ij;
		var self = this;
		var R = SmartRound;
		var k;
		var T = { spec: spec, answer: null, buttons: {}, fault: "",
			bright: 0, color: 0,
			reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
			latch: new Packages.java.util.concurrent.CountDownLatch(1),
			events: { repainted: 0, recolored: 0 } };

		var dlg = new sw.JFrame("" + spec.title);
		var ijFrame = ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) dlg.setIconImage(ijFrame.getIconImage());
		}
		dlg.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		dlg.setResizable(false);
		T.dialog = dlg;
		var bg = new awt.Color(0xF0F0F0);
		var font = new awt.Font("SansSerif", awt.Font.PLAIN, 13);

		var root = new sw.JPanel();
		root.setLayout(new sw.BoxLayout(root, sw.BoxLayout.Y_AXIS));
		root.setBackground(bg);
		root.setBorder(sw.BorderFactory.createEmptyBorder(12, 14, 14, 14));
		T.root = root;

		var press = function(label) {
			return new awt.event.ActionListener({ actionPerformed: function(e) {
				if (T.answer != null) return;
				T.answer = self.answers(T, label);
				T.reply.set("" + T.answer);
				T.latch.countDown();
			} });
		};

		var line = new sw.JLabel("" + spec.progress);
		line.setFont(new awt.Font("SansSerif", awt.Font.BOLD, 14));
		line.setAlignmentX(0);
		root.add(line);
		root.add(sw.Box.createVerticalStrut(8));

		var hs = R.section("Directions", bg, 13);
		hs.setLayout(new awt.BorderLayout(0, 0));
		var help = new sw.JLabel(this.helpHtml(spec.help));
		help.setFont(font);
		hs.add(help, awt.BorderLayout.CENTER);
		T.help = help;
		root.add(hs);
		root.add(sw.Box.createVerticalStrut(8));

		var bs = R.section("Brightness", bg, 13);
		bs.setLayout(new awt.FlowLayout(awt.FlowLayout.LEFT, 8, 0));
		var bDown = R.button(spec.labels.darker, 0, 13);
		var bUp = R.button(spec.labels.brighter, 0, 13);
		var bReset = R.button(spec.labels.reset, 0, 13);
		bs.add(bDown);
		bs.add(bUp);
		bs.add(bReset);
		T.buttons.darker = bDown;
		T.buttons.brighter = bUp;
		T.buttons.reset = bReset;
		var zero = (spec.zero != null) ? spec.zero : 0;
		var first = -zero;
		var last = spec.factors.length - 1 - zero;
		T.setBright = function(s, draw) {
			if (s < first) s = first;
			if (s > last) s = last;
			T.bright = s;
			bDown.setEnabled(s > first);
			bUp.setEnabled(s < last);
			bReset.setEnabled(s != 0);
			if (draw) self.repaint(T, s + zero);
		};
		bDown.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.bright > first) T.setBright(T.bright - 1, true);
		} }));
		bUp.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.bright < last) T.setBright(T.bright + 1, true);
		} }));
		bReset.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.bright != 0) T.setBright(0, true);
		} }));
		// The macro draws the picture at press 0 only. Another press, carried
		// from the last image, is put on it here; at press 0 opening changes nothing
		T.setBright(spec.bright, spec.bright != 0);
		root.add(bs);
		root.add(sw.Box.createVerticalStrut(8));

		// Paint color, one plain row: a label and a dropdown
		var crow = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
		crow.setBackground(bg);
		crow.setAlignmentX(0);
		crow.setBorder(sw.BorderFactory.createEmptyBorder(0, 4, 0, 0));
		var cl = new sw.JLabel("" + spec.labels.color + "  ");
		cl.setFont(font);
		var names = [];
		for (k = 0; k < spec.colors.length; k++) names.push(spec.colors[k].name);
		var combo = new sw.JComboBox(R.strings(names));
		combo.setFont(font);
		if (spec.color >= 0 && spec.color < names.length) combo.setSelectedIndex(spec.color);
		T.color = combo.getSelectedIndex();
		combo.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			var i = combo.getSelectedIndex();
			if (i < 0 || i == T.color) return;
			T.color = i;
			self.recolor(T, i);
		} }));
		crow.add(cl);
		crow.add(combo);
		crow.setMaximumSize(new awt.Dimension(32767, crow.getPreferredSize().height));
		T.colorBox = combo;
		root.add(crow);
		root.add(sw.Box.createVerticalStrut(14));

		// Save outlines at the left, as Finished is on the channel display; Save
		// no outlines at the far right, so a slip cannot reach it
		var arow = new sw.JPanel(new awt.BorderLayout(12, 0));
		arow.setBackground(bg);
		arow.setAlignmentX(0);
		var bDone = R.button(spec.labels.done, R.GREEN, 14);
		var bDiscard = R.button(spec.labels.discard, 0, 14);
		bDone.addActionListener(press(spec.labels.done));
		bDiscard.addActionListener(press(spec.labels.discard));
		arow.add(bDone, awt.BorderLayout.WEST);
		arow.add(bDiscard, awt.BorderLayout.EAST);
		arow.setMaximumSize(new awt.Dimension(32767, arow.getPreferredSize().height));
		root.add(arow);
		T.buttons.done = bDone;
		T.buttons.discard = bDiscard;
		T.buttons.first = bUp;
		// After the window's own activation, which would take the keyboard back
		T.keysTo = function() {
			sw.SwingUtilities.invokeLater(new Packages.java.lang.Runnable({ run: function() {
				if (spec.image != 0) R.keysTo(Packages.ij.WindowManager.getImage(spec.image));
			} }));
		};

		var all = [bDown, bUp, bReset, bDone, bDiscard, combo];
		for (k = 0; k < all.length; k++) all[k].setFocusable(false);

		var none = function(e) {};
		var cancel = function(e) {
			if (T.answer != null) return;
			T.answer = "CANCEL";
			T.reply.set("CANCEL");
			T.latch.countDown();
		};
		T.cancel = cancel;
		dlg.addWindowListener(new awt.event.WindowListener({
			windowClosing: cancel,
			windowOpened: none, windowClosed: none, windowIconified: none,
			windowDeiconified: none, windowActivated: none, windowDeactivated: none
		}));
		// The picture's own window closed is the same as this one closed: there is
		// nothing left to paint on, and the macro would otherwise wait on a window
		// that can only fail. Once answered it does nothing, so the macro closing
		// the picture afterwards is no second answer
		var vimp = (spec.image != 0) ? ij.WindowManager.getImage(spec.image) : null;
		var vwin = (vimp != null) ? vimp.getWindow() : null;
		if (vwin != null) {
			vwin.addWindowListener(new awt.event.WindowListener({
				windowClosed: function(e) {
					if (T.answer != null) return;
					cancel(e);
					dlg.setVisible(false);
				},
				windowOpened: none, windowClosing: none, windowIconified: none,
				windowDeiconified: none, windowActivated: none, windowDeactivated: none
			}));
		}
		dlg.setContentPane(root);
		dlg.pack();
		return T;
	},

	// The Directions table: the action bold, the effect beside it, wrapped to the
	// table's width. A table, not a div: a div's width wraps the text and still
	// asks for more room than it uses (rulebook, A script-host window)
	helpHtml: function(rows) {
		var esc = function(s) {
			return ("" + s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
		};
		var h = "<html><table width=" + this.HELP_WIDTH + " cellpadding=2 cellspacing=0>";
		for (var i = 0; i < rows.length; i++) {
			h += "<tr><td valign=top nowrap><b>" + esc(rows[i][0]) + "</b></td><td width=8></td>"
				+ "<td valign=top>" + esc(rows[i][1]) + "</td></tr>";
		}
		return h + "</table></html>";
	},

	// i is the index into spec.factors, the press plus spec.zero
	repaint: function(T, i) {
		var spec = T.spec;
		if (spec.image == 0) return;
		var a;
		try { a = "" + SeparationBrush.brighten(spec.image, spec.factors[i]); } catch (e) { a = "" + e; }
		if (a == "brightened") T.events.repainted++;
		else if (T.fault == "") T.fault = "brightness: " + a;
		SmartRound.keysTo(Packages.ij.WindowManager.getImage(spec.image));
	},

	recolor: function(T, i) {
		var spec = T.spec;
		if (spec.image == 0) return;
		var a;
		try { a = "" + SeparationBrush.recolor(spec.image, spec.colors[i].rgb); } catch (e) { a = "" + e; }
		if (a == "recolored") T.events.recolored++;
		else if (T.fault == "") T.fault = "paint color: " + a;
		SmartRound.keysTo(Packages.ij.WindowManager.getImage(spec.image));
	},

	answers: function(T, pressed) {
		return "button=" + pressed + "\nbright=" + T.bright + "\ncolor=" + T.color
			+ "\nfault=" + ("" + T.fault).replace(/[\r\n]/g, " ");
	},

	show: function(spec) {
		return SmartRound.run(spec, function(s) { return SeparationWindow.build(s); }, "first");
	}
};

// DRAW ROIS' WINDOW, in the manual branch (a window of buttons,
// on the paint screen's pattern). Beside the
// reference image the operator draws on:
//   the line     which image of how many
//   Directions   how a selection is drawn and added, a table
//   Brightness   Decrease brightness, Increase brightness and Reset, steps
//                with no names
//   last row     Save selections (green) at the left; Save no selections (grey)
//                at the right, away from it
//
// THE DRAWING IS IMAGEJ'S OWN. The toolbar draws on the image and B adds the
// selection to its overlay, as before; the macro reads the overlay after the
// window is answered. Save no selections answers with its own label and the
// macro clears the overlay.
//
// BRIGHTNESS IS LIVE, ON THE REFERENCE IMAGE, DARKER AS WELL AS BRIGHTER
// IN THE OTHER SCREENS' PRESSES. One row of
// buttons moves every channel together: each channel carries its range at
// every press (spec.channels[c].lo and .hi, measured by the macro) and its own
// press to start from (start, Image processing's display screen's), and the
// row's press s puts each channel at its start + s, held to its own darkest
// and brightest. Reset goes back to s 0, every channel at its own press.
//
// A REFERENCE PAINTED BY THE COMPOSITE RENDER (Composite render.groovy, which
// Draw ROIs uses) is an RGB picture carrying a copy of the
// composite: a press moves the copy's ranges through the render's range() and
// repaints the picture with its redraw(), at the factor it was painted at.
// Otherwise each composite
// channel is made current and drawn before its range is set, as ChannelDisplay
// does: on a windowed composite the drawn range is the per-channel processor's,
// which takes the main processor's range only for the current channel at a draw
// [read from the 1.54p bytecode, CompositeImage.setDisplayRange and updateImage].
// The channel on show is put back after. An RGB image the render did not paint
// has no range to set without rewriting its pixels, so the macro sends it no
// channels and its brightness buttons are greyed. Only the screen changes: the
// selections are cut from another image.
//
// NOTHING HERE TAKES THE KEYBOARD, so B, Space and the arrow keys reach the
// image as they always did once the operator has clicked it.
//
// THE SPEC, one JavaScript object literal:
//   title     the window's title
//   progress  the line at the top
//   help      [[action, effect], ...], the Directions table
//   image     the reference image's ImagePlus ID, or 0 for none
//   channels  [{ lo, hi, start }], one per channel of the image in channel
//             order: its range at every press from first, and its own press
//             (0 when absent); [] for an RGB image the render did not paint
//   first     the darkest press, negative
//   last      the brightest press any channel has
//   bright    the row's press to open at, put on the image as the window is
//             built; negative is darker
//   labels    { done, discard, brighter, darker, reset }
//   x, y      where the window goes with no image on screen
//   beside    true: just left of the image, tops level (SmartRound.run)
//   scripted  as SmartRound's
//
// THE ANSWER, lines joined by "\n":
//   button=<the button's text>
//   bright=<press>, negative for a darker one
//   fault=<what went wrong setting a brightness, or nothing>
// CANCEL alone when the window or the image's window was closed, HEADLESS when
// there is no screen.
var DrawWindow = {
	build: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var ij = Packages.ij;
		var self = this;
		var R = SmartRound;
		var k;
		var T = { spec: spec, answer: null, buttons: {}, fault: "", bright: 0,
			reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
			latch: new Packages.java.util.concurrent.CountDownLatch(1),
			events: { restretched: 0 } };

		var dlg = new sw.JFrame("" + spec.title);
		var ijFrame = ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) dlg.setIconImage(ijFrame.getIconImage());
		}
		dlg.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		dlg.setResizable(false);
		T.dialog = dlg;
		var bg = new awt.Color(0xF0F0F0);
		var font = new awt.Font("SansSerif", awt.Font.PLAIN, 13);
		T.imp = (spec.image != 0) ? ij.WindowManager.getImage(spec.image) : null;

		var root = new sw.JPanel();
		root.setLayout(new sw.BoxLayout(root, sw.BoxLayout.Y_AXIS));
		root.setBackground(bg);
		root.setBorder(sw.BorderFactory.createEmptyBorder(12, 14, 14, 14));
		T.root = root;

		var press = function(label) {
			return new awt.event.ActionListener({ actionPerformed: function(e) {
				if (T.answer != null) return;
				T.answer = self.answers(T, label);
				T.reply.set("" + T.answer);
				T.latch.countDown();
			} });
		};

		var line = new sw.JLabel("" + spec.progress);
		line.setFont(new awt.Font("SansSerif", awt.Font.BOLD, 14));
		line.setAlignmentX(0);
		root.add(line);
		root.add(sw.Box.createVerticalStrut(8));

		var hs = R.section("Directions", bg, 13);
		hs.setLayout(new awt.BorderLayout(0, 0));
		var help = new sw.JLabel(SeparationWindow.helpHtml(spec.help));
		help.setFont(font);
		hs.add(help, awt.BorderLayout.CENTER);
		T.help = help;
		root.add(hs);
		root.add(sw.Box.createVerticalStrut(8));

		var bs = R.section("Brightness", bg, 13);
		bs.setLayout(new awt.FlowLayout(awt.FlowLayout.LEFT, 8, 0));
		var bDown = R.button(spec.labels.darker, 0, 13);
		var bUp = R.button(spec.labels.brighter, 0, 13);
		var bReset = R.button(spec.labels.reset, 0, 13);
		bs.add(bDown);
		bs.add(bUp);
		bs.add(bReset);
		T.buttons.darker = bDown;
		T.buttons.brighter = bUp;
		T.buttons.reset = bReset;
		var first = spec.first;
		var last = spec.last;
		// With an image that has no range to set, the buttons stay grey
		var live = T.imp == null || (spec.channels.length > 0
			&& (T.imp.getBitDepth() != 24 || CompositeView.carries(T.imp)));
		T.setBright = function(s, draw) {
			if (s < first) s = first;
			if (s > last) s = last;
			if (!live) s = 0;
			T.bright = s;
			bDown.setEnabled(live && s > first);
			bUp.setEnabled(live && s < last);
			bReset.setEnabled(live && s != 0);
			if (draw) {
				self.stretch(T, s);
				SmartRound.keysTo(T.imp);
			}
		};
		bDown.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.bright > first) T.setBright(T.bright - 1, true);
		} }));
		bUp.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.bright < last) T.setBright(T.bright + 1, true);
		} }));
		bReset.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.bright != 0) T.setBright(0, true);
		} }));
		T.setBright(spec.bright, spec.bright != 0);
		root.add(bs);
		root.add(sw.Box.createVerticalStrut(14));

		var arow = new sw.JPanel(new awt.BorderLayout(12, 0));
		arow.setBackground(bg);
		arow.setAlignmentX(0);
		var bDone = R.button(spec.labels.done, R.GREEN, 14);
		var bDiscard = R.button(spec.labels.discard, 0, 14);
		bDone.addActionListener(press(spec.labels.done));
		bDiscard.addActionListener(press(spec.labels.discard));
		arow.add(bDone, awt.BorderLayout.WEST);
		arow.add(bDiscard, awt.BorderLayout.EAST);
		arow.setMaximumSize(new awt.Dimension(32767, arow.getPreferredSize().height));
		root.add(arow);
		T.buttons.done = bDone;
		T.buttons.discard = bDiscard;
		T.buttons.first = bUp;
		// After the window's own activation, which would take the keyboard back
		T.keysTo = function() {
			sw.SwingUtilities.invokeLater(new Packages.java.lang.Runnable({ run: function() { R.keysTo(T.imp); } }));
		};

		var all = [bDown, bUp, bReset, bDone, bDiscard];
		for (k = 0; k < all.length; k++) all[k].setFocusable(false);

		var none = function(e) {};
		var cancel = function(e) {
			if (T.answer != null) return;
			T.answer = "CANCEL";
			T.reply.set("CANCEL");
			T.latch.countDown();
		};
		T.cancel = cancel;
		dlg.addWindowListener(new awt.event.WindowListener({
			windowClosing: cancel,
			windowOpened: none, windowClosed: none, windowIconified: none,
			windowDeiconified: none, windowActivated: none, windowDeactivated: none
		}));
		// The image's own window closed is the same as this one closed
		var vwin = (T.imp != null) ? T.imp.getWindow() : null;
		if (vwin != null) {
			vwin.addWindowListener(new awt.event.WindowListener({
				windowClosed: function(e) {
					if (T.answer != null) return;
					cancel(e);
					dlg.setVisible(false);
				},
				windowOpened: none, windowClosing: none, windowIconified: none,
				windowDeiconified: none, windowActivated: none, windowDeactivated: none
			}));
		}
		dlg.setContentPane(root);
		dlg.pack();
		return T;
	},

	// Every channel at its own press plus s, held to its own darkest and brightest
	stretch: function(T, s) {
		var imp = T.imp;
		var chs = T.spec.channels;
		if (imp == null || chs.length == 0) return;
		try {
			if (CompositeView.carries(imp)) {
				var cv = [];
				for (var v = 0; v < chs.length; v++) {
					var iv = this.index(T, v, s);
					cv.push({ lo: chs[v].lo[iv], hi: chs[v].hi[iv] });
				}
				var f = CompositeView.repaint(imp, cv);
				if (f != "") throw f;
				T.events.restretched++;
				return;
			}
			if (imp.getBitDepth() == 24) return;
			var comp = imp.isComposite();
			var shown = imp.getC();
			var n = comp ? imp.getNChannels() : 1;
			for (var c = 0; c < chs.length && c < n; c++) {
				var i = this.index(T, c, s);
				if (comp) {
					imp.setC(c + 1);
					imp.updateAndDraw();
				}
				imp.setDisplayRange(chs[c].lo[i], chs[c].hi[i]);
				imp.updateAndDraw();
			}
			if (comp) {
				imp.setC(shown);
				imp.updateAndDraw();
			}
			T.events.restretched++;
		} catch (e) {
			if (T.fault == "") T.fault = "brightness: " + e;
		}
	},

	// Where channel c's lists hold its press start + s, held to their ends
	index: function(T, c, s) {
		var ch = T.spec.channels[c];
		var start = (ch.start == undefined) ? 0 : ch.start;
		var i = start + s - T.spec.first;
		if (i > ch.lo.length - 1) i = ch.lo.length - 1;
		if (i < 0) i = 0;
		return i;
	},

	answers: function(T, pressed) {
		return "button=" + pressed + "\nbright=" + T.bright
			+ "\nfault=" + ("" + T.fault).replace(/[\r\n]/g, " ");
	},

	show: function(spec) {
		return SmartRound.run(spec, function(s) { return DrawWindow.build(s); }, "first");
	}
};

// BENCHVIEW, the bench's painter (Puncta count's BenchRound and BenchMany, in
// "Shared scripts/Measurement windows.js"), here so Setup's
// field windows below draw with the same text, frames and marks: that
// file is always evaluated after this one, in one eval, and finds it here.
var BenchView = {
	PAD: 16,
	GAP: 10,
	M: 6,
	BORDER: 5,
	ROW_GAP: 14,
	// The smallest tile the bench's Show all draws (BenchRound.column)
	MIN_TILE: 150,
	BG: 0xF0F0F0,
	INK: 0x1A1A1A,
	SOFT: 0x505050,
	FRAME: 0xC8C8C8,
	RED: 0xC00000,
	VOID: 0x202020,
	MAGENTA: 0xFF00FF,
	EDGE: 0xFFFF00,
	LENS: 0x00E5FF,
	// Index 1 Refine, 2 Refine upwards, 3 Refine downwards: frame and tab, and
	// the tab's ink (dark on the yellow)
	MARKS: [0, 0x1FA12F, 0xF2C200, 0xC62828],
	MARK_INK: [0, 0xFFFFFF, 0x1A1A1A, 0xFFFFFF],
	// Screen pixels an object is drawn across, per magnification level; 0 is
	// the whole cell. FALLBACK: screen pixels per picture pixel when the
	// object's size is unknown
	LEVELS: [0, 4, 7, 11, 16],
	FALLBACK: [0, 1, 2, 3, 4],
	DEFAULT_LEVEL: 2,
	// A picture's gain on screen: its own, never below 1 (its whole range)
	gainOf: function(base) {
		return (base != null && base >= 1) ? base : 1;
	},
	// The curve after the gain, the judging screens' gamma:
	// dim objects read brighter
	GAMMA: 0.5,
	STAMP_BG: 0xB0000000,

	str: function(v) { return (v == null) ? "" : ("" + v); },

	font: function(bold, size) {
		var awt = Packages.java.awt;
		return new awt.Font("SansSerif", bold ? awt.Font.BOLD : awt.Font.PLAIN, size);
	},

	// int32 coordinates, so neither engine has to choose between drawString's
	// int and float overloads (Alignment choice, text)
	text: function(g, s, x, y) { g.drawString("" + s, x | 0, y | 0); },

	inside: function(q, x, y) { return x >= q.x && x < q.x + q.w && y >= q.y && y < q.y + q.h; },

	// A frame t pixels thick just inside q
	frame: function(g, q, t) {
		g.fillRect(q.x | 0, q.y | 0, q.w | 0, t | 0);
		g.fillRect(q.x | 0, (q.y + q.h - t) | 0, q.w | 0, t | 0);
		g.fillRect(q.x | 0, q.y | 0, t | 0, q.h | 0);
		g.fillRect((q.x + q.w - t) | 0, q.y | 0, t | 0, q.h | 0);
	},

	// A label in a solid box inside q's bottom left corner
	tab: function(g, q, label, colour, ink) {
		var awt = Packages.java.awt;
		var f = this.font(true, 13);
		g.setFont(f);
		var fm = g.getFontMetrics(f);
		var w = fm.stringWidth(label) + 10, h = fm.getHeight() + 4;
		g.setColor(new awt.Color(colour));
		g.fillRect(q.x | 0, (q.y + q.h - h) | 0, w | 0, h | 0);
		g.setColor(new awt.Color(ink));
		this.text(g, label, q.x + 5, q.y + q.h - h + 2 + fm.getAscent());
	},

	// A label in a dark box inside q's top left corner
	stamp: function(g, q, label) {
		var awt = Packages.java.awt;
		var f = this.font(true, 12);
		g.setFont(f);
		var fm = g.getFontMetrics(f);
		var w = Math.min(q.w, fm.stringWidth(label) + 8), h = Math.min(q.h, fm.getHeight() + 2);
		// | 0: past int range, which Rhino refuses; the same 32 bits as an int32
		g.setColor(new awt.Color(this.STAMP_BG | 0, true));
		g.fillRect(q.x | 0, q.y | 0, w | 0, h | 0);
		g.setColor(new awt.Color(0xFFFFFF));
		this.text(g, label, q.x + 4, q.y + 1 + fm.getAscent());
	},

	// A painted button, grey, for the page buttons in the picture
	button: function(g, q, label, live) {
		var awt = Packages.java.awt;
		g.setColor(new awt.Color(live ? 0xE4E4E4 : 0xEAEAEA));
		g.fillRoundRect(q.x | 0, q.y | 0, q.w | 0, q.h | 0, 8, 8);
		g.setColor(new awt.Color(live ? 0xA8A8A8 : 0xD0D0D0));
		g.drawRoundRect(q.x | 0, q.y | 0, (q.w - 1) | 0, (q.h - 1) | 0, 8, 8);
		var f = this.font(true, 13);
		g.setFont(f);
		var fm = g.getFontMetrics(f);
		g.setColor(new awt.Color(live ? this.INK : 0xA0A0A0));
		this.text(g, label, q.x + Math.floor((q.w - fm.stringWidth(label)) / 2), q.y + Math.floor((q.h - fm.getHeight()) / 2) + fm.getAscent());
	},

	measurer: function() {
		var BI = Packages.java.awt.image.BufferedImage;
		var g = new BI(1, 1, BI.TYPE_INT_RGB).createGraphics();
		g.setRenderingHint(Packages.java.awt.RenderingHints.KEY_TEXT_ANTIALIASING, Packages.java.awt.RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
		return g;
	},

	ints: function(n) { return Packages.java.lang.reflect.Array.newInstance(Packages.java.lang.Integer.TYPE, n); },

	// An 8-bit image's pixels, or null when the ID finds nothing of that type
	bytes: function(id) {
		if (id == null || Math.round(id) == 0) return null;
		var imp = Packages.ij.WindowManager.getImage(Math.round(id) | 0);
		if (imp == null) return null;
		if (imp.getType() != Packages.ij.ImagePlus.GRAY8) return null;
		return { w: imp.getWidth(), h: imp.getHeight(), px: imp.getProcessor().getPixels() };
	},

	// A cell: its picture and its region, one size, and the region's pixel
	// count and centroid (the picture's middle without a region)
	cell: function(baseId, regionId) {
		var b = this.bytes(baseId);
		var r = this.bytes(regionId);
		if (b == null) return null;
		if (r == null || r.w != b.w || r.h != b.h) r = null;
		var C = { w: b.w, h: b.h, base: b.px, region: (r != null) ? r.px : null, regionPx: 0,
			cx: Math.floor(b.w / 2), cy: Math.floor(b.h / 2) };
		if (C.region != null) {
			var rp = C.region, W = C.w, k = 0, sx = 0, sy = 0;
			for (var y = 0; y < C.h; y++) {
				var row = y * W;
				for (var x = 0; x < W; x++) {
					if (rp[row + x] != 0) { k++; sx += x; sy += y; }
				}
			}
			C.regionPx = k;
			if (k > 0) { C.cx = Math.round(sx / k); C.cy = Math.round(sy / k); }
		}
		return C;
	},

	// A mask's pixels when it is the cell's size, else null
	maskOf: function(id, C) {
		var m = this.bytes(id);
		if (m == null || C == null) return null;
		if (m.w != C.w || m.h != C.h) return null;
		return m.px;
	},

	// Whether (x, y) is outside the region: off the picture counts as outside
	outside: function(rp, W, H, x, y) {
		if (x < 0 || y < 0 || x >= W || y >= H) return true;
		return rp[y * W + x] == 0;
	},

	/* The rectangle x0, y0, sw x sh of cell C (it may run off the picture) as an
	 * ow x oh picture. Each output pixel covers a block of source pixels and
	 * takes: magenta when the mask holds any of them, yellow when the region's
	 * edge runs through them, else the brightest of them, grey, times gain
	 * and through GAMMA (grey on every Smart settings screen, as the cell
	 * thresholding's rounds: grey reads better than green). A
	 * one-pixel block is on the edge when it is in the region and a neighbour
	 * is not. Off the picture is VOID. With paint, the rectangle's own colors
	 * (sw x sh, 0 for none; BenchRound.paint), a mask pixel takes its color there
	 * in place of magenta.
	 */
	compose: function(C, mask, x0, y0, sw, sh, ow, oh, gain, hide, paint) {
		var BI = Packages.java.awt.image.BufferedImage;
		ow = Math.max(1, ow | 0);
		oh = Math.max(1, oh | 0);
		var out = this.ints(ow * oh);
		var W = C.w, H = C.h, bp = C.base, rp = C.region;
		var mp = hide ? null : mask;
		var VOID = this.VOID, MAG = this.MAGENTA, EDGE = this.EDGE;
		// The grey levels on screen: times gain, then the judging screens' gamma
		var lut = this.ints(256);
		for (var lv = 0; lv < 256; lv++) lut[lv] = Math.round(255 * Math.pow(Math.min(1, lv * gain / 255), this.GAMMA)) | 0;
		for (var oy = 0; oy < oh; oy++) {
			var ya = y0 + Math.floor(oy * sh / oh);
			var yb = y0 + Math.floor((oy + 1) * sh / oh);
			if (yb <= ya) yb = ya + 1;
			for (var ox = 0; ox < ow; ox++) {
				var xa = x0 + Math.floor(ox * sw / ow);
				var xb = x0 + Math.floor((ox + 1) * sw / ow);
				if (xb <= xa) xb = xa + 1;
				var v = -1, inR = false, outR = false, m = false, own = 0;
				for (var sy = ya; sy < yb; sy++) {
					if (sy < 0 || sy >= H) continue;
					var row = sy * W;
					for (var sx = xa; sx < xb; sx++) {
						if (sx < 0 || sx >= W) continue;
						var i = row + sx;
						var b = bp[i] & 0xFF;
						if (b > v) v = b;
						if (rp != null) {
							if (rp[i] != 0) inR = true; else outR = true;
						}
						if (mp != null) {
							if (mp[i] != 0) {
								m = true;
								if (paint != null && own == 0) own = paint[(sy - y0) * sw + sx - x0] & 0xFFFFFF;
							}
						}
					}
				}
				var c;
				if (v < 0) c = VOID;
				else if (m) c = (own != 0) ? own : MAG;
				else {
					if (inR && !outR && (xb - xa) == 1 && (yb - ya) == 1) {
						if (this.outside(rp, W, H, xa - 1, ya) || this.outside(rp, W, H, xa + 1, ya)
							|| this.outside(rp, W, H, xa, ya - 1) || this.outside(rp, W, H, xa, ya + 1)) outR = true;
					}
					if (inR && outR) c = EDGE;
					else c = lut[v] * 0x010101;
				}
				out[oy * ow + ox] = c | 0;
			}
		}
		var img = new BI(ow, oh, BI.TYPE_INT_RGB);
		img.setRGB(0, 0, ow, oh, out, 0, ow);
		return img;
	},

	// Cell C's whole picture fitted inside a box w x h, aspect kept: the
	// rectangle it takes there, {x, y, w, h}, offsets from the box
	fit: function(C, w, h) {
		var s = Math.min(w / C.w, h / C.h);
		var fw = Math.max(1, Math.floor(C.w * s)), fh = Math.max(1, Math.floor(C.h * s));
		return { x: Math.floor((w - fw) / 2), y: Math.floor((h - fh) / 2), w: fw, h: fh };
	},

	/* Where a lens of side `side` holds the most SEPARATE objects of mask mp:
	 * counted, not sampled (a sampled grid misses small, sparse objects), and
	 * counted as objects, not pixels (widefield LysoTracker: by
	 * pixels the lens started on the perinuclear clump, fused and saturated,
	 * the worst place to judge from). Each object is counted once whatever its
	 * size by the Euler number of its 2 x 2 pixel patterns, 4-connected as the
	 * labels are: (patterns with one pixel set - patterns with three + 2 x the
	 * two diagonal patterns) / 4, each pattern booked to the block of q pixels
	 * it starts in, q an eighth of the side, so the search is the same size at
	 * any scale. The region's centroid when the mask is empty or absent. The
	 * centre, [x, y], in C's pixels.
	 */
	densest: function(C, mp, side) {
		var W = C.w, H = C.h;
		if (mp == null) return [C.cx, C.cy];
		var q = Math.max(1, Math.round(side / 8));
		var gw = Math.ceil(W / q), gh = Math.ceil(H / q);
		var cnt = new Float64Array(gw * gh);
		var total = 0, x, y;
		// Every 2 x 2 pattern, the picture's edge counted as empty, so an
		// object touching it still counts once
		for (y = -1; y < H; y++) {
			var gr = Math.floor(Math.max(0, y) / q) * gw;
			for (x = -1; x < W; x++) {
				var a = (y >= 0 && x >= 0 && mp[y * W + x] != 0) ? 1 : 0;
				var b = (y >= 0 && x + 1 < W && mp[y * W + x + 1] != 0) ? 1 : 0;
				var c = (y + 1 < H && x >= 0 && mp[(y + 1) * W + x] != 0) ? 1 : 0;
				var d = (y + 1 < H && x + 1 < W && mp[(y + 1) * W + x + 1] != 0) ? 1 : 0;
				var k = a + b + c + d;
				var e = 0;
				if (k == 1) e = 1;
				else if (k == 3) e = -1;
				else if (k == 2 && a == d) e = 2;
				if (e != 0) { cnt[gr + Math.floor(Math.max(0, x) / q)] += e / 4; total += e / 4; }
			}
		}
		if (total < 0.5) return [C.cx, C.cy];
		// Sums over every window of kw x kh cells, from the integral image
		var kw = Math.max(1, Math.min(gw, Math.round(side / q)));
		var kh = Math.max(1, Math.min(gh, Math.round(side / q)));
		var I = new Float64Array((gw + 1) * (gh + 1));
		for (y = 0; y < gh; y++) {
			var acc = 0;
			for (x = 0; x < gw; x++) {
				acc += cnt[y * gw + x];
				I[(y + 1) * (gw + 1) + x + 1] = I[y * (gw + 1) + x + 1] + acc;
			}
		}
		var best = -1, bx = 0, by = 0;
		for (y = 0; y + kh <= gh; y++) {
			for (x = 0; x + kw <= gw; x++) {
				var s = I[(y + kh) * (gw + 1) + x + kw] - I[y * (gw + 1) + x + kw] - I[(y + kh) * (gw + 1) + x] + I[y * (gw + 1) + x];
				if (s > best) { best = s; bx = x; by = y; }
			}
		}
		return [Math.min(W - 1, Math.floor((bx + kw / 2) * q)), Math.min(H - 1, Math.floor((by + kh / 2) * q))];
	},

	// The lens rectangle of side ls about centre [cx, cy], kept on the picture
	// where the picture is the larger
	lensRect: function(C, centre, ls) {
		var x0 = Math.round(centre[0] - ls / 2), y0 = Math.round(centre[1] - ls / 2);
		if (C.w >= ls) x0 = Math.max(0, Math.min(C.w - ls, x0)); else x0 = Math.floor((C.w - ls) / 2);
		if (C.h >= ls) y0 = Math.max(0, Math.min(C.h - ls, y0)); else y0 = Math.floor((C.h - ls) / 2);
		return { x: x0, y: y0, w: ls, h: ls };
	},

	// A count's unit, one of it singular: 1 punctum, 2 puncta
	ONE: { puncta: "punctum", nuclei: "nucleus", mitochondria: "mitochondrion", objects: "object", cells: "cell" },
	countOf: function(n, unit) {
		var k = Math.round(n), u = "" + unit;
		if (k == 1 && this.ONE[u] != undefined) u = this.ONE[u];
		return k + " " + u;
	},
	// A caption's two lines: the count, then the count per 100 um2 of the cell, or
	// with area the share of the cell outlined, what marks by area go by
	captionLines: function(objects, pixels, unit, C, pixelUm, area) {
		var a = [];
		if (objects >= 0) a.push(this.countOf(objects, unit));
		else a.push(Math.round(pixels) + " px");
		if (area === true && C != null && C.regionPx > 0) {
			a.push((100 * pixels / C.regionPx).toFixed(1) + "% outlined");
			return a;
		}
		if (objects >= 0 && pixelUm > 0 && C != null && C.regionPx > 0) {
			var um2 = C.regionPx * pixelUm * pixelUm;
			a.push((100 * objects / um2).toFixed(2) + " per 100 um" + String.fromCharCode(178));
		} else {
			a.push("");
		}
		return a;
	}
};

// SETUP'S SMART SETTINGS PICTURES (Setup's cell
// thresholding brought to the Puncta count bench). Three windows, each one
// painted picture of a field and the outlines drawn on it, in place of a stack
// of frames beside a window of buttons:
//
//   FieldRound.show(spec)    a round: a panel per outline, each clicked to
//   FieldRound.build(spec)   mark it Refine, Refine
//                            upwards or Refine downwards. GdShowPainted. With
//                            spec.pane, Image processing's segmentation
//                            preview (SpPaneShow), FieldPane's window.
//   FieldSizes.show(spec)    the smallest cell area: a panel per size, its
//   FieldSizes.build(spec)   disc drawn on the field. GdPickSizePanels.
//   FieldMany.show(spec)     View many images: one setting on several fields;
//   FieldMany.build(spec)    a click marks one, and Refine selected image makes
//                            it the field the search works on. GuidedViewMany.
//
// FieldView, first, paints them; FieldGrid builds the first two, which are one
// layout with two kinds of panel. BenchView (above) lends its text, frame and
// tab helpers. show() reads every picture and outline on the calling
// thread, the macro's, before the window is built on the event thread; build()
// takes a model, or reads one itself, so a test can drive the same objects.
//
// THE WHOLE FIELD, IN EVERY PANEL (no magnification;
// a spec with lens magnifies, FieldView's THE LENS).
// Every panel is the same picture of the whole field, so the outlines compare
// at a glance, with no letters on them; the current settings' panel says so
// under it. A round has no panel of the signal alone: the
// object mask button, first of the view's, takes the outlines off every panel
// to show the signal under them, and puts them back.
//
// THE PICTURES GET THE SCREEN. Every control and every word
// that is not a picture's caption is in one column on the left (FieldSide), and
// the pictures take the rest, top to bottom. Panels too many to be judged at one
// go come over pages (FieldView.grid and pager), never smaller than MIN_SIDE
// allows, and Show all puts them on one page when the operator wants that.
//
// THE FIELD IS READ, NEVER SHOWN. The macro keeps the field and every outline
// hidden in batch mode and hands their ImagePlus IDs over; WindowManager finds
// a hidden image by ID from any thread while batch mode is on (ij 1.54p:
// Interpreter.batchMode and imageTable are static). Nothing here changes an
// image.
//
// OUTLINES ARE SHAPES, NOT PIXELS. Each outline mask is traced once into a
// java.awt.Shape in the field's pixel coordinates (ThresholdToSelection, the
// command behind Create Selection, so the outline is the one the stack showed)
// and drawn with a transform: a whole field shrunk eight times keeps every
// outline two screen pixels wide, which a picture of the mask shrunk with the
// field would not. The field's picture is shrunk by ImageJ's own resize and
// painted through the field's LUT at the brightness step in force; a round's
// and View many images' in grey (FieldView.field's grey), the size screen's
// in the colour the operator
// gave the channel; the outlines are in the colour
// chosen on the round's Outline color dropdown (a channel
// recoloured green would mislead, a DAPI one most of all).
//
// A SPEC WITH colours: true OUTLINES EACH OBJECT IN A COLOUR OF ITS OWN (the
// splitting search's: one outline colour does not show
// which touching cells a split parted, and filled objects hid the cells under
// them). Each mask's objects are coloured once by Shared scripts/Label
// colours.groovy, no two neighbours alike, and traced as one shape per colour
// (FieldView.colours), drawn as an outline is, two screen pixels wide, with no
// Outline color dropdown. A round's colours carry from the field's last render
// (FieldGrid.model: colours swapping after a render hid
// what changed), so a cell keeps its colour from render to render and is one
// colour on every panel; View many images colours each field on its own. The
// object mask button (spec.hideMask, then
// spec.showMask, FieldView's own words when absent), on every round and View
// many images, takes the objects or outlines off every panel to show the
// pixels under them and puts them back; each window opens with them shown. The cells the split
// excluded at the image edge are filled in light red under the outlines, read
// off the mask's overlay (FieldView.colours), and go with them.
//
// ES5 floor, both engines (rulebook, Which JavaScript engine answers): var only,
// object-literal adapters, Packages.* names, int coordinates (| 0), constants
// read off the class that declares them, Color(int) only.
var FieldView = {
	OUTLINE: 0xFFFF00,
	DISC: 0xFFFFFF,
	CHOSEN: 0x1FA12F,
	// The cells excluded at the image edge: light red at about 35% opacity, and
	// the overlay region's name Seeded split.groovy gives them (its EDGE_ROI)
	EXCLUDED: 0x5AFF4040,
	EDGE: "FluoroMAP excluded at the edge",
	// and the region its nonuc gives the objects removed for their nucleus count
	NONUC: "FluoroMAP excluded for its nucleus count",
	// The nuclei a split read, tinted blue at about 35% under the outlines,
	// and the region its shownuc gives them (NUCLEI_ROI)
	NUCLEUS: 0x5A3C78FF,
	NUCLEI: "FluoroMAP nuclei",
	// The note's size (larger than the captions, in lines) in
	// the quality check's window. A field window's column has its own (FieldSide.LOOKS)
	NOTE_SIZE: 17,

	str: function(v) { return (v == null) ? "" : ("" + v); },

	/* The field behind an ImagePlus ID: its processor and its LUT, 256 colours,
	 * read once; null when the ID finds nothing. The channel keeps the colour
	 * the operator gave it (a green DAPI would mislead); the outline colour is
	 * what the operator changes instead (outlineRgb).
	 */
	field: function(id, grey) {
		if (id == null || Math.round(id) == 0) return null;
		var imp = Packages.ij.WindowManager.getImage(Math.round(id) | 0);
		if (imp == null) return null;
		var ip = imp.getProcessor();
		var lut = BenchView.ints(256);
		var cm = ip.getColorModel();
		var indexed = (cm instanceof Packages.java.awt.image.IndexColorModel);
		for (var i = 0; i < 256; i++) {
			var c = indexed ? (cm.getRGB(i) & 0xFFFFFF) : ((i << 16) | (i << 8) | i);
			// grey: the entry's brightest of red, green and blue, as Image
			// processing's PreviewGrey, so the gamma's curve is kept
			if (grey === true) {
				var v = Math.max((c >> 16) & 0xFF, Math.max((c >> 8) & 0xFF, c & 0xFF));
				c = (v << 16) | (v << 8) | v;
			}
			lut[i] = c;
		}
		return { ip: ip, w: ip.getWidth(), h: ip.getHeight(), lut: lut };
	},

	/* The outline colour in force: spec.outlines, [{ name, rgb }], the choices
	 * the macro offers, and S.outline the one chosen; yellow when the spec
	 * offers none.
	 */
	outlineRgb: function(spec, S) {
		var o = spec.outlines;
		if (o == null || o.length == 0) return this.OUTLINE;
		var k = (S.outline >= 0 && S.outline < o.length) ? S.outline : 0;
		return o[k].rgb;
	},

	// The outline colour the window opens on, by position, 0 if out of range
	outlineAt: function(spec) {
		var o = spec.outlines;
		if (o == null || !(spec.outline >= 0) || spec.outline >= o.length) return 0;
		return Math.round(spec.outline);
	},

	/* The Outline color dropdown, opening on S.outline; a change repaints the
	 * window at once and answers nothing. null when the spec offers no choice.
	 */
	outlineBox: function(spec, S, redraw) {
		var o = spec.outlines;
		if (o == null || o.length == 0) return null;
		var names = [];
		for (var k = 0; k < o.length; k++) names.push(o[k].name);
		var box = new Packages.javax.swing.JComboBox(SmartRound.strings(names));
		box.setFont(new Packages.java.awt.Font("SansSerif", Packages.java.awt.Font.PLAIN, 13));
		box.setSelectedIndex(S.outline | 0);
		box.addActionListener(new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) {
			var k = box.getSelectedIndex();
			if (k < 0 || k == S.outline) return;
			S.outline = k;
			redraw();
		} }));
		return box;
	},

	// A 0/255 mask's outline as a Shape in its own pixel coordinates; null for
	// an empty mask or an ID that finds nothing. Traced on a copy, so the mask
	// keeps no threshold
	shape: function(id) {
		if (id == null || Math.round(id) == 0) return null;
		var imp = Packages.ij.WindowManager.getImage(Math.round(id) | 0);
		if (imp == null) return null;
		var ip = imp.getProcessor().duplicate();
		ip.setThreshold(255, 255, Packages.ij.process.ImageProcessor.NO_LUT_UPDATE);
		var roi = new Packages.ij.plugin.filter.ThresholdToSelection().convert(ip);
		if (roi == null) return null;
		var s = new Packages.ij.gui.ShapeRoi(roi);
		var at = Packages.java.awt.geom.AffineTransform.getTranslateInstance(s.getXBase(), s.getYBase());
		return at.createTransformedShape(s.getShape());
	},

	/* A 0/255 mask's objects' outlines, each object's in its own colour, no two
	 * neighbours alike: [{ rgb, shape }], one shape per colour in the mask's
	 * pixel coordinates; [] for an empty mask, null for an ID that finds
	 * nothing. For a window drawn in colours (spec.colours, the splitting
	 * search's). Shared scripts/Label colours.groovy traces them, the instance
	 * the macro compiled into ImageJ's property store (LabelColoursLoad).
	 * Without it this throws: a panel with no outlines drawn would read as
	 * nothing found. With a field (the key a field's renders share,
	 * FieldGrid.model's), the colours carry from the last mask kept for it,
	 * through the helper's outlinesAfter, which keeps this mask in its place,
	 * when keep is true, else its outlinesFrom; without one, outlines(ip), the
	 * mask's colours alone.
	 */
	colours: function(id, field, keep) {
		if (id == null || Math.round(id) == 0) return null;
		var imp = Packages.ij.WindowManager.getImage(Math.round(id) | 0);
		if (imp == null) return null;
		var lc = Packages.ij.IJ.getProperty("fluoromap.labelcolours.obj");
		if (lc == null) throw "the object colours helper (Label colours.groovy) is not loaded";
		var out = [];
		/* The cells the split excluded at the image edge are no longer in the
		 * mask: Seeded split.groovy's edge leaves them on its overlay as one
		 * region named EDGE, filled in light red first, so
		 * the kept cells' outlines lie over it. A cell kept at the edge is drawn
		 * as any other. The objects its nonuc removed for their nucleus count are
		 * a region named NONUC, filled the same way.
		 * The nuclei the split read are a region named NUCLEI, tinted blue,
		 * so the seeds can be judged with the cells they made.
		 */
		var ov = imp.getOverlay();
		if (ov != null) {
			for (var r = 0; r < ov.size(); r++) {
				var roi = ov.get(r | 0);
				var rn = (roi == null) ? "" : this.str(roi.getName());
				if (rn != this.EDGE && rn != this.NONUC && rn != this.NUCLEI) continue;
				var s = new Packages.ij.gui.ShapeRoi(roi);
				var at = Packages.java.awt.geom.AffineTransform.getTranslateInstance(s.getXBase(), s.getYBase());
				var tint = (rn == this.NUCLEI) ? this.NUCLEUS : this.EXCLUDED;
				out.push({ rgb: tint, shape: at.createTransformedShape(s.getShape()), fill: true });
			}
		}
		var ip = imp.getProcessor();
		var traced = (field == null) ? lc.outlines(ip)
			: ((keep === true) ? lc.outlinesAfter(ip, "" + field) : lc.outlinesFrom(ip, "" + field));
		var it = traced.entrySet().iterator();
		while (it.hasNext()) {
			var e = it.next();
			out.push({ rgb: e.getKey().intValue(), shape: e.getValue() });
		}
		return out;
	},

	// A field's shape for its boxes, width over height, kept between 1:2 and 2:1
	aspect: function(F) {
		if (F == null || !(F.h > 0)) return 1;
		return Math.max(0.5, Math.min(2, F.w / F.h));
	},

	/* The whole field fitted in a box bw x bh: { img, x, y, w, h, s }, the
	 * picture's offset in the box, its size and its screen pixels per field
	 * pixel. ImageJ resizes, averaging as it shrinks (nearest neighbour where a
	 * small field is enlarged, so a pixel stays a pixel); each value is put
	 * through the brightness range lo..hi and the field's LUT.
	 */
	picture: function(F, bw, bh, lo, hi) {
		var BI = Packages.java.awt.image.BufferedImage;
		var IP = Packages.ij.process.ImageProcessor;
		var s = Math.min(bw / F.w, bh / F.h);
		var ow = Math.max(1, Math.floor(F.w * s)), oh = Math.max(1, Math.floor(F.h * s));
		var cp = F.ip.duplicate();
		cp.setInterpolationMethod(s >= 1 ? IP.NONE : IP.BILINEAR);
		var r = cp.resize(ow | 0, oh | 0, s < 1);
		var out = BenchView.ints(ow * oh);
		var span = (hi > lo) ? (hi - lo) : 1;
		var lut = F.lut;
		for (var k = 0; k < ow * oh; k++) {
			var i = Math.floor((r.getf(k | 0) - lo) * 256 / span);
			if (i < 0) i = 0;
			if (i > 255) i = 255;
			out[k] = lut[i];
		}
		var img = new BI(ow | 0, oh | 0, BI.TYPE_INT_RGB);
		img.setRGB(0, 0, ow | 0, oh | 0, out, 0, ow | 0);
		return { img: img, x: Math.floor((bw - ow) / 2), y: Math.floor((bh - oh) / 2), w: ow, h: oh, s: s };
	},

	/* The region the outlines are judged inside (a measurement routine's cell:
	 * spec.region, a 0/255 mask's ImagePlus ID, traced by shape), drawn on
	 * picture P in box B one screen pixel wide in REGION, under the outlines and
	 * whether or not they are hidden, so the operator sees where the cell ends.
	 * Nothing when the spec gives none.
	 */
	REGION: 0xFFFF00,

	/* Where picture P in box B puts the field's pixels on screen: P's offset in
	 * the box, its screen pixels per field pixel, and, for a lens (lensPicture),
	 * the lens's corner (P.ox, P.oy) taken off first. Every outline, region and
	 * object is drawn through it, so they lie on the picture at any magnification.
	 */
	place: function(P, B) {
		var at = new Packages.java.awt.geom.AffineTransform();
		at.translate(B.x + P.x, B.y + P.y);
		at.scale(P.s, P.s);
		if (P.ox != null) at.translate(-P.ox, -P.oy);
		return at;
	},

	edge: function(g, shape, P, B) {
		if (shape == null) return;
		var at = this.place(P, B);
		var old = g.getClip();
		g.setClip(B.x | 0, B.y | 0, B.w | 0, B.h | 0);
		g.setColor(new Packages.java.awt.Color(this.REGION));
		g.setStroke(new Packages.java.awt.BasicStroke(1));
		g.draw(at.createTransformedShape(shape));
		g.setClip(old);
	},

	// An outline drawn on picture P in box B, clipped to the box, in colour rgb
	outline: function(g, shape, P, B, rgb) {
		if (shape == null) return;
		var awt = Packages.java.awt;
		var at = this.place(P, B);
		var old = g.getClip();
		g.setClip(B.x | 0, B.y | 0, B.w | 0, B.h | 0);
		g.setColor(new awt.Color((rgb != null) ? rgb : this.OUTLINE));
		g.setStroke(new awt.BasicStroke(2));
		g.draw(at.createTransformedShape(shape));
		g.setStroke(new awt.BasicStroke(1));
		g.setClip(old);
	},

	// Every object's outline in its own colour, Q from colours(), drawn on
	// picture P in box B as an outline is: two screen pixels wide at any shrink.
	// An entry marked fill (the cells excluded at the edge) is filled instead
	objects: function(g, Q, P, B) {
		if (Q == null) return;
		for (var k = 0; k < Q.length; k++) {
			if (Q[k].fill === true) this.filled(g, Q[k].shape, P, B, Q[k].rgb);
			else this.outline(g, Q[k].shape, P, B, Q[k].rgb);
		}
	},

	// A shape filled on picture P in box B, clipped to the box, in rgb with its
	// alpha byte (Color(int, boolean): the one two-argument constructor)
	filled: function(g, shape, P, B, argb) {
		if (shape == null) return;
		var at = this.place(P, B);
		var old = g.getClip();
		g.setClip(B.x | 0, B.y | 0, B.w | 0, B.h | 0);
		g.setColor(new Packages.java.awt.Color(argb | 0, true));
		g.fill(at.createTransformedShape(shape));
		g.setClip(old);
	},

	// The object mask button's words when a spec gives none
	HIDE_MASK: "Hide object mask",
	SHOW_MASK: "Show object mask",

	/* The column's object mask button, on every round and View many images
	 * (with the signal panel gone it is how the signal is
	 * seen, so it is the view's first button, the size of the round's main
	 * ones, in a fill of its own): it reads spec.hideMask while the objects or
	 * outlines are shown and spec.showMask while they are hidden, sized for the
	 * longer of the two; a press flips S.hide and redraws, and answers nothing */
	maskButton: function(spec, S, redraw, padV) {
		var hideWords = (this.str(spec.hideMask) != "") ? this.str(spec.hideMask) : this.HIDE_MASK;
		var showWords = (this.str(spec.showMask) != "") ? this.str(spec.showMask) : this.SHOW_MASK;
		var b = SmartRound.button(showWords, SmartRound.SLATE, 15, padV);
		var d = b.getPreferredSize();
		b.setText(hideWords);
		var d2 = b.getPreferredSize();
		b.setPreferredSize(new Packages.java.awt.Dimension(Math.max(d.width, d2.width) | 0, Math.max(d.height, d2.height) | 0));
		b.addActionListener(new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) {
			S.hide = !S.hide;
			b.setText(S.hide ? showWords : hideWords);
			redraw();
		} }));
		// The object view's button brings the objects back before it shows them
		S.unhide = function() {
			S.hide = false;
			b.setText(hideWords);
		};
		return b;
	},

	/* THE OBJECT VIEW (spec.objectView: { labels: [the words while the single
	 * color shows, the words while the objects show], at: 1 to open on the
	 * objects }, an option no shipped search sets).
	 * One filled color for every panel's mask, or a press later each
	 * object filled in a color of its own, no render and no answer. colours:
	 * true wins over it, and has no button. Display only.
	 */
	hasObjectView: function(spec) { return spec.objectView != null && spec.colours !== true; },
	objectsAt: function(spec) { return this.hasObjectView(spec) && spec.objectView.at == 1; },

	/* The button, after the object mask button, sized for the longer of its
	 * words; null when the spec has no object view. A press while the objects are
	 * hidden shows the view it names. The Outline color dropdown does nothing
	 * while the objects show, so it is greyed.
	 */
	objectButton: function(spec, T, S, padV) {
		if (!this.hasObjectView(spec)) return null;
		var showWords = this.str(spec.objectView.labels[0]), oneWords = this.str(spec.objectView.labels[1]);
		var b = SmartRound.button(oneWords, SmartRound.SLATE, 15, padV);
		var d = b.getPreferredSize();
		b.setText(showWords);
		var d2 = b.getPreferredSize();
		b.setPreferredSize(new Packages.java.awt.Dimension(Math.max(d.width, d2.width) | 0, Math.max(d.height, d2.height) | 0));
		b.setText(S.objects ? oneWords : showWords);
		b.addActionListener(new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) {
			S.objects = !S.objects;
			b.setText(S.objects ? oneWords : showWords);
			if (S.hide && S.unhide != null) S.unhide();
			if (T.outline != null) T.outline.setEnabled(!S.objects);
			T.redraw();
		} }));
		return b;
	},

	// Every object filled opaque in its own colour, Q from colours(), on picture
	// P in box B: an entry already marked fill carries its own alpha
	objectsFilled: function(g, Q, P, B) {
		if (Q == null) return;
		for (var k = 0; k < Q.length; k++) {
			this.filled(g, Q[k].shape, P, B, (Q[k].fill === true) ? Q[k].rgb : (0xFF000000 | Q[k].rgb));
		}
	},

	// What a window's answer says of the object view, a line; "" with none
	objectAnswer: function(spec, S) {
		return this.hasObjectView(spec) ? ("\nobjectview=" + (S.objects ? 1 : 0)) : "";
	},

	/* THE LENS (spec.lens, an option no shipped search sets), for objects too
	 * small to judge at the panel's size. Every panel
	 * shows the same square of the field, magnified, as the Puncta bench's tiles
	 * do (BenchRound's head in Measurement windows.js), at the level chosen on
	 * the column's Magnification dropdown: Whole selection, then one, two, three
	 * or four screen pixels a field pixel (BenchView.FALLBACK, as Mito
	 * morphology 3D's pages), or with spec.lens.objectPx an object drawn about
	 * BenchView.LEVELS[z] screen pixels across, as the bench counts them. The
	 * boxes are square, so the room a tall or a wide selection left empty goes
	 * to the panels.
	 *
	 * A round (FieldGrid) shows the whole field in the column, the
	 * square drawn on it in cyan: a press or a drag there moves the square. A
	 * drag on any panel moves it too, on every panel at once, so the panels stay
	 * one view of one place; a click with no drag still marks. The size screen
	 * (FieldGrid, kind "sizes"; a disc the size of a mitochondrion is a tiny dot
	 * on the whole selection) is laid out and moved the same way, a click with
	 * no drag choosing: each panel's disc is drawn at the panel's scale, on a
	 * dark plate (FieldView.disc), so it is the size of the objects magnified
	 * beside it. With no outline drawn yet, its square starts where the field's
	 * bright pieces are densest (brightBytes). View many images
	 * (FieldMany) gives each field its own square, started where that field's
	 * objects are densest, and a drag on a field moves its own.
	 *
	 * A magnified panel is the field one to one (full) drawn through place()'s
	 * transform, nearest neighbour, so a field pixel is a block and every
	 * outline lies on its pixels exactly; a square larger than its box (a coarse
	 * level on a small screen) is shrunk by ImageJ, averaging, as picture()
	 * shrinks a whole field.
	 *
	 * DISPLAY ONLY: no render reads the level or the square. Both are answered
	 * (zoom=, and the round's and the size screen's lens=x,y), so the routine can
	 * hand them back on the next showing.
	 *
	 * spec.lens: { zoom (the level to open at; -1 or absent for
	 * BenchView.DEFAULT_LEVEL), at ([x, y], a round's or the size screen's
	 * square's centre in the field's pixels; -1 puts it where the current
	 * settings' objects, or the size screen's bright pieces, are densest,
	 * BenchView.densest), objectPx (optional, how wide an object is in
	 * the field's pixels) }.
	 */
	lensOn: function(spec) { return spec.lens != null && spec.colours !== true; },

	// The level a window opens at
	lensZoom: function(spec) {
		var z = (spec.lens != null && spec.lens.zoom != null) ? Math.round(spec.lens.zoom) : -1;
		return (z >= 0 && z < BenchView.LEVELS.length) ? z : BenchView.DEFAULT_LEVEL;
	},

	/* The square's side in field F's pixels at level z for boxes `side` wide:
	 * the whole field at level 0, and never more than it; never under 8 pixels
	 */
	lensSide: function(spec, F, side, z) {
		var V = BenchView;
		var whole = Math.max(F.w, F.h);
		if (!(z > 0) || z >= V.LEVELS.length) return whole;
		var op = (spec.lens != null && spec.lens.objectPx > 0) ? spec.lens.objectPx : 0;
		var perPx = (op > 0) ? V.LEVELS[z] / op : V.FALLBACK[z];
		return Math.max(8, Math.min(whole, Math.round(side / perPx)));
	},

	/* The centre the square about c is kept at: on the field where the field is
	 * the larger, in its middle where it is the smaller, so a drag past an edge
	 * leaves nothing to drag back
	 */
	lensKeep: function(F, c, ls) {
		var q = BenchView.lensRect(F, c, ls);
		return [q.x + Math.floor(ls / 2), q.y + Math.floor(ls / 2)];
	},

	/* The pixels of field F in the brighter half of the range shown, lo..hi, as
	 * a mask densest() reads (non-zero an object), inside the region's pixels
	 * rp when given: the size screen's start, which has no outline to start on
	 * (lensStart's bright)
	 */
	brightBytes: function(F, lo, hi, rp) {
		var n = F.w * F.h, cut = lo + (hi - lo) / 2;
		var mp = new Uint8Array(n);
		for (var k = 0; k < n; k++) {
			if (rp != null && rp[k] == 0) continue;
			if (F.ip.getf(k | 0) >= cut) mp[k] = 1;
		}
		return mp;
	},

	/* Where a square of side ls starts on field F: where the objects of mask
	 * maskId are densest, counted as objects (BenchView.densest), else, given
	 * bright ([lo, hi], the range shown), where the field's bright pieces are
	 * densest (brightBytes), else at the centroid of the region regionId, else
	 * the field's middle. The mask and region are 8-bit and F's size, or
	 * ignored.
	 */
	lensStart: function(F, maskId, regionId, ls, bright) {
		var V = BenchView;
		var C = { w: F.w, h: F.h, cx: Math.floor(F.w / 2), cy: Math.floor(F.h / 2) };
		var r = V.bytes(regionId);
		if (r != null && r.w == F.w && r.h == F.h) {
			var rp = r.px, k = 0, sx = 0, sy = 0;
			for (var y = 0; y < F.h; y++) {
				var row = y * F.w;
				for (var x = 0; x < F.w; x++) {
					if (rp[row + x] != 0) { k++; sx += x; sy += y; }
				}
			}
			if (k > 0) { C.cx = Math.round(sx / k); C.cy = Math.round(sy / k); }
		}
		var m = V.bytes(maskId);
		var mp = (m != null && m.w == F.w && m.h == F.h) ? m.px : null;
		if (mp == null && bright != null) {
			var rIn = (r != null && r.w == F.w && r.h == F.h) ? r.px : null;
			mp = this.brightBytes(F, bright[0], bright[1], rIn);
		}
		return this.lensKeep(F, V.densest(C, mp, ls), ls);
	},

	// Field F one to one at the brightness lo..hi, each value mapped as picture() maps it
	full: function(F, lo, hi) {
		var BI = Packages.java.awt.image.BufferedImage;
		var n = F.w * F.h;
		var out = BenchView.ints(n);
		var span = (hi > lo) ? (hi - lo) : 1;
		var lut = F.lut, ip = F.ip;
		for (var k = 0; k < n; k++) {
			var i = Math.floor((ip.getf(k | 0) - lo) * 256 / span);
			if (i < 0) i = 0;
			if (i > 255) i = 255;
			out[k] = lut[i];
		}
		var img = new BI(F.w | 0, F.h | 0, BI.TYPE_INT_RGB);
		img.setRGB(0, 0, F.w | 0, F.h | 0, out, 0, F.w | 0);
		return img;
	},

	/* Square q of field F (it may run off the field) in a box bw x bh, as a
	 * picture drawPicture() draws and place() lays outlines on: { full or img,
	 * x: 0, y: 0, w, h, s, ox, oy }, s the screen pixels per field pixel and ox,
	 * oy the square's corner. Magnified, full is the field one to one, kept in
	 * one slot of the cache (cache[fullKey]) and read again only when the
	 * brightness moves; shrunk, img is the part on the field averaged by ImageJ
	 * into the box, off the field VOID.
	 */
	lensPicture: function(F, q, bw, bh, lo, hi, cache, fullKey) {
		var s = Math.min(bw / q.w, bh / q.h);
		var P = { x: 0, y: 0, w: bw, h: bh, s: s, ox: q.x, oy: q.y };
		if (s >= 1) {
			var at = lo + "|" + hi;
			if (cache[fullKey] == null || cache[fullKey].at != at) cache[fullKey] = { at: at, img: this.full(F, lo, hi) };
			P.full = cache[fullKey].img;
			return P;
		}
		var BI = Packages.java.awt.image.BufferedImage;
		var IP = Packages.ij.process.ImageProcessor;
		var img = new BI(bw | 0, bh | 0, BI.TYPE_INT_RGB);
		var g = img.createGraphics();
		g.setColor(new Packages.java.awt.Color(BenchView.VOID));
		g.fillRect(0, 0, bw | 0, bh | 0);
		var x0 = Math.max(0, q.x), y0 = Math.max(0, q.y);
		var x1 = Math.min(F.w, q.x + q.w), y1 = Math.min(F.h, q.y + q.h);
		var ow = Math.round((x1 - x0) * s), oh = Math.round((y1 - y0) * s);
		if (ow >= 1 && oh >= 1) {
			var cp = F.ip.duplicate();
			cp.setRoi(x0 | 0, y0 | 0, (x1 - x0) | 0, (y1 - y0) | 0);
			var cr = cp.crop();
			cr.setInterpolationMethod(IP.BILINEAR);
			var r = cr.resize(ow | 0, oh | 0, true);
			var out = BenchView.ints(ow * oh);
			var span = (hi > lo) ? (hi - lo) : 1;
			for (var k = 0; k < ow * oh; k++) {
				var i = Math.floor((r.getf(k | 0) - lo) * 256 / span);
				if (i < 0) i = 0;
				if (i > 255) i = 255;
				out[k] = F.lut[i];
			}
			var part = new BI(ow | 0, oh | 0, BI.TYPE_INT_RGB);
			part.setRGB(0, 0, ow | 0, oh | 0, out, 0, ow | 0);
			g.drawImage(part, Math.round((x0 - q.x) * s) | 0, Math.round((y0 - q.y) * s) | 0, null);
		}
		g.dispose();
		P.img = img;
		return P;
	},

	/* Picture P in box B: a lens's full field through place(), nearest
	 * neighbour and clipped to the box, on VOID; any other at its offset
	 */
	drawPicture: function(g, P, B) {
		if (P.full == null) {
			g.drawImage(P.img, (B.x + P.x) | 0, (B.y + P.y) | 0, null);
			return;
		}
		var RH = Packages.java.awt.RenderingHints;
		g.setColor(new Packages.java.awt.Color(BenchView.VOID));
		g.fillRect(B.x | 0, B.y | 0, B.w | 0, B.h | 0);
		var old = g.getClip();
		var oldI = g.getRenderingHint(RH.KEY_INTERPOLATION);
		g.setClip(B.x | 0, B.y | 0, B.w | 0, B.h | 0);
		g.setRenderingHint(RH.KEY_INTERPOLATION, RH.VALUE_INTERPOLATION_NEAREST_NEIGHBOR);
		g.drawImage(P.full, this.place(P, B), null);
		if (oldI != null) g.setRenderingHint(RH.KEY_INTERPOLATION, oldI);
		g.setClip(old);
	},

	// The Magnification dropdown's words: how wide an object is drawn, or the screen pixels a field pixel
	ZOOM_LABEL: "Magnification",
	// Under a round's overview while the panels are magnified
	OVER_HINT: "Click or drag to move the cyan square",
	zoomNames: function(spec) {
		var V = BenchView;
		var sizes = ["", "Small", "Medium", "Large", "Largest"];
		var known = spec.lens != null && spec.lens.objectPx > 0;
		var unit = (spec.lens != null && this.str(spec.lens.unit) != "") ? this.str(spec.lens.unit) : "objects";
		var out = [];
		for (var z = 0; z < V.LEVELS.length; z++) {
			if (z == 0) out.push("Whole selection");
			else if (known) out.push(sizes[z] + " (" + unit + " about " + V.LEVELS[z] + " px)");
			else out.push(sizes[z] + " (" + V.FALLBACK[z] + "x)");
		}
		return out;
	},

	/* The Magnification dropdown, opening on S.zoom: a change sets S.zoom, keeps
	 * every square's centre, and calls changed(); it answers nothing
	 */
	zoomBox: function(spec, S, changed) {
		var box = new Packages.javax.swing.JComboBox(SmartRound.strings(this.zoomNames(spec)));
		box.setFont(new Packages.java.awt.Font("SansSerif", Packages.java.awt.Font.PLAIN, 13));
		box.setSelectedIndex(S.zoom | 0);
		box.setToolTipText("How large each panel draws the selection. Drag a panel to look around it");
		box.addActionListener(new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) {
			var z = box.getSelectedIndex();
			if (z < 0 || z == S.zoom) return;
			S.zoom = z;
			changed();
		} }));
		return box;
	},

	/* The mouse on a picture with a lens. h.box(x, y): the box under the point,
	 * -1 none; h.over(x, y): whether it is on the overview, which moves the
	 * square on a press and on every drag (h.overAt); h.zoomed(): whether a drag
	 * on a box has anything to move. A press and release within 6 px on a box is
	 * a click (h.click), as clickable() has it; further, a drag on a box moves
	 * that box's square: h.panStart(b) once as the drag starts, then h.pan(b, dx,
	 * dy), the screen pixels moved since the press. The cursor is a hand over
	 * anything that answers, and the tooltip says what a press there does.
	 */
	lensMouse: function(view, h) {
		var awt = Packages.java.awt;
		var M = { at: null, box: -1, over: false, moved: false, tip: "" };
		var hand = awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR);
		var move = awt.Cursor.getPredefinedCursor(awt.Cursor.MOVE_CURSOR);
		var plain = awt.Cursor.getDefaultCursor();
		var tip = function(t) {
			if (t == M.tip) return;
			M.tip = t;
			view.setToolTipText((t == "") ? null : t);
		};
		view.addMouseListener(new awt.event.MouseListener({
			mousePressed: function(e) {
				M.at = [e.getX(), e.getY()];
				M.box = h.box(e.getX(), e.getY());
				M.over = h.over(e.getX(), e.getY());
				M.moved = false;
				if (M.over) h.overAt(e.getX(), e.getY());
			},
			mouseReleased: function(e) {
				var a = M.at;
				M.at = null;
				if (a == null || M.over || M.moved) return;
				if (Math.abs(a[0] - e.getX()) > 6 || Math.abs(a[1] - e.getY()) > 6) return;
				if (M.box >= 0) h.click(e.getX(), e.getY());
			},
			mouseClicked: function(e) {}, mouseEntered: function(e) {}, mouseExited: function(e) {}
		}));
		view.addMouseMotionListener(new awt.event.MouseMotionListener({
			mouseMoved: function(e) {
				var b = h.box(e.getX(), e.getY());
				if (h.over(e.getX(), e.getY())) {
					view.setCursor(hand);
					tip(h.zoomed() ? "Click or drag to move the area every panel shows" : "");
				} else if (b >= 0) {
					view.setCursor(hand);
					tip(h.zoomed() ? "Click to mark this panel. Drag to move the area shown" : "");
				} else {
					view.setCursor(plain);
					tip("");
				}
			},
			mouseDragged: function(e) {
				if (M.at == null) return;
				if (M.over) {
					h.overAt(e.getX(), e.getY());
					return;
				}
				if (M.box < 0 || !h.zoomed()) return;
				var dx = e.getX() - M.at[0], dy = e.getY() - M.at[1];
				if (!M.moved && Math.abs(dx) <= 6 && Math.abs(dy) <= 6) return;
				if (!M.moved) {
					M.moved = true;
					view.setCursor(move);
					h.panStart(M.box);
				}
				h.pan(M.box, dx, dy);
			}
		}));
	},

	/* A redraw run once the events already queued are handled, however many
	 * moves asked for it, so a drag never queues more redraws than it can show
	 */
	soon: function(redraw) {
		var S = { on: false };
		return function() {
			if (S.on) return;
			S.on = true;
			Packages.javax.swing.SwingUtilities.invokeLater(new Packages.java.lang.Runnable({ run: function() {
				S.on = false;
				redraw();
			} }));
		};
	},

	/* The size disc, an area of discPx field pixels drawn at the picture's
	 * scale in the picture's top left corner, white and filled as the preview
	 * draws it (DrawSizeDisc), clipped to the box. A chosen panel is framed, the
	 * disc left plain. With plate, on a dark square DISC_PAD wider each side:
	 * a magnified panel's corner is inside the selection, where the disc would
	 * otherwise sit on bright objects (the size screen's lens).
	 */
	DISC_PAD: 4,
	disc: function(g, discPx, P, B, plate) {
		if (!(discPx > 0)) return;
		var awt = Packages.java.awt;
		var d = Math.max(3, Math.round(2 * Math.sqrt(discPx / Math.PI) * P.s));
		var x = B.x + P.x + 6, y = B.y + P.y + 6;
		var old = g.getClip();
		g.setClip(B.x | 0, B.y | 0, B.w | 0, B.h | 0);
		if (plate === true) {
			var pd = this.DISC_PAD;
			g.setColor(new awt.Color(BenchView.VOID));
			g.fillRect((x - pd) | 0, (y - pd) | 0, (d + 2 * pd) | 0, (d + 2 * pd) | 0);
		}
		g.setColor(new awt.Color(this.DISC));
		g.fillOval(x | 0, y | 0, d | 0, d | 0);
		g.setClip(old);
	},

	// A caption under a box: lines centred, a line cut with an ellipsis when it
	// is wider than the box
	caption: function(g, lines, x, w, y) {
		var V = BenchView;
		g.setColor(new Packages.java.awt.Color(V.INK));
		g.setFont(V.font(true, 13));
		var fm = g.getFontMetrics();
		for (var li = 0; li < lines.length; li++) {
			var t = this.str(lines[li]);
			var full = t;
			while (t.length > 4 && fm.stringWidth(t) > w) t = t.substring(0, t.length - 2);
			if (t != full) t = t.substring(0, t.length - 1) + "...";
			V.text(g, t, x + Math.floor((w - fm.stringWidth(t)) / 2), y + li * fm.getHeight());
		}
	},

	// A caption's two parts on the lines L gives it: joined on one, or one under the other
	capLines: function(parts, L) {
		if (L.capLines > 1) return parts;
		var full = [];
		for (var k = 0; k < parts.length; k++) { if (this.str(parts[k]) != "") full.push(this.str(parts[k])); }
		return [full.join(", ")];
	},

	// A setting's hint in its two parts: the unit in brackets it starts with, which
	// goes beside the field, and what the setting does, which goes under it
	hintParts: function(text) {
		var m = /^\s*(\([^)]*\))\s*(.*)$/.exec(this.str(text));
		return (m != null) ? [m[1], m[2]] : ["", this.str(text)];
	},

	// Text broken at spaces into lines no wider than w, in the caption's font,
	// or in font when one is given
	wrap: function(text, w, font) {
		var V = BenchView;
		var g = V.measurer();
		var fm = g.getFontMetrics((font != null) ? font : V.font(true, 13));
		var words = this.str(text).split(" ");
		var out = [], line = "";
		for (var k = 0; k < words.length; k++) {
			var t = (line == "") ? words[k] : line + " " + words[k];
			if (line != "" && fm.stringWidth(t) > w) {
				out.push(line);
				line = words[k];
			} else {
				line = t;
			}
		}
		if (line != "") out.push(line);
		g.dispose();
		return out;
	},

	// "12 objects" and "8.4% outlined", from the macro's counts
	counts: function(objects, pixels, F) {
		var a = [];
		if (objects >= 0) a.push((objects == 1) ? "1 object" : (Math.round(objects) + " objects"));
		else a.push("");
		if (pixels >= 0 && F != null && F.w * F.h > 0) a.push((100 * pixels / (F.w * F.h)).toFixed(1) + "% outlined");
		else a.push("");
		return a;
	},

	// The usable screen under a window whose top is at spec.y, its title bar off.
	// spec.usableW is a width to lay out for in place of this screen's,
	// spec.usableH the bottom of the screen, so a test lays out the same
	// on any monitor
	area: function(spec) {
		var area = Packages.java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
		var top = (spec.y != null) ? spec.y : area.y;
		var wide = (spec.usableW > 0) ? spec.usableW : Math.floor(area.width * 0.98) - 16;
		var bottom = (spec.usableH > 0) ? spec.usableH : area.y + area.height;
		return { w: wide, h: bottom - top - 40 - 8 };
	},

	// A label for the column
	label: function(text) {
		var awt = Packages.java.awt;
		var l = new Packages.javax.swing.JLabel("" + text);
		l.setFont(new awt.Font("SansSerif", awt.Font.PLAIN, 13));
		return l;
	},

	// The frame every window here is: closing it answers CANCEL, or does what
	// T.closed says (FieldMany's Close window)
	frame: function(T, title) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var dlg = new sw.JFrame("" + title);
		var ijFrame = Packages.ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) dlg.setIconImage(ijFrame.getIconImage());
		}
		dlg.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		var none = function(e) {};
		dlg.addWindowListener(new awt.event.WindowListener({
			windowClosing: function(e) {
				/* A kept pane (T.queue) closes whenever it is closed, greyed or not: the
				 * macro takes CANCEL from the queue now, or when it next comes back
				 * to the window
				 */
				if (T.queue != null) {
					T.queue.offer("CANCEL");
					dlg.dispose();
					return;
				}
				if (T.answer != null) return;
				if (T.closed != null) {
					T.closed();
					return;
				}
				T.answer = "CANCEL";
				T.reply.set("CANCEL");
				T.latch.countDown();
			},
			windowOpened: none, windowClosed: none, windowIconified: none,
			windowDeiconified: none, windowActivated: none, windowDeactivated: none
		}));
		T.dialog = dlg;
		dlg.setResizable(false);
		return dlg;
	},

	state: function(spec) {
		return { spec: spec, answer: null, buttons: {},
			reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
			latch: new Packages.java.util.concurrent.CountDownLatch(1),
			events: { refused: 0, redrawn: 0, fields: 0 } };
	},

	// A listener on a button
	on: function(b, f) {
		b.addActionListener(new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) { f(); } }));
	},

	// The picture as a label that answers clicks: f(x, y) on a release over the
	// point the press went down on, and a hand where hit(x, y) is true
	clickable: function(view, hit, f) {
		var awt = Packages.java.awt;
		var S = { at: null };
		view.addMouseListener(new awt.event.MouseListener({
			mousePressed: function(e) { S.at = [e.getX(), e.getY()]; },
			mouseReleased: function(e) {
				var a = S.at;
				S.at = null;
				if (a == null) return;
				if (Math.abs(a[0] - e.getX()) > 6 || Math.abs(a[1] - e.getY()) > 6) return;
				f(e.getX(), e.getY());
			},
			mouseClicked: function(e) {}, mouseEntered: function(e) {}, mouseExited: function(e) {}
		}));
		var hand = awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR);
		var plain = awt.Cursor.getDefaultCursor();
		view.addMouseMotionListener(new awt.event.MouseMotionListener({
			mouseMoved: function(e) { view.setCursor(hit(e.getX(), e.getY()) ? hand : plain); },
			mouseDragged: function(e) {}
		}));
	},

	/* The boxes of n panels in availW x availH, each in the field's shape
	 * (aspect, width over height), with capLines lines of caption under each (1
	 * if not given): the column count that gives the largest box, at most
	 * maxCols. Nothing is painted but the panels: the title is the window's
	 * and every word is the column's (FieldSide).
	 *
	 * PAGES, NOT SMALLER PANELS: with many previews on one page each is too
	 * small to judge.
	 * While a panel's area is under MIN_SIDE squared, or on a short screen under
	 * the square of MIN_SHARE of the height, the panels are split over one page
	 * more, down to two a page, each page filled before the next. onePage true
	 * puts them all on one page at whatever size that leaves (the pager's Show
	 * all). L.boxes has a box for every panel, by the panel's own index, with
	 * the page it is on; L.per is the panels a page and L.pages the pages.
	 */
	MIN_SIDE: 370,
	MIN_SHARE: 0.42,
	grid: function(n, availW, availH, aspect, maxCols, capLines, onePage) {
		var V = BenchView;
		var g = V.measurer();
		var fC = g.getFontMetrics(V.font(true, 13));
		var PAD = V.PAD, GAP = V.GAP;
		var a = (aspect > 0) ? aspect : 1;
		var capN = (capLines > 0) ? capLines : 1;
		var capH = 6 + capN * fC.getHeight();
		var fit = function(m) {
			// The widest layout until one has room
			var wide = Math.min(m, maxCols);
			var best = { w: 0, h: 0, cols: wide, rows: Math.ceil(m / wide) };
			for (var cols = 1; cols <= wide; cols++) {
				var rows = Math.ceil(m / cols);
				var tw = Math.floor((availW - 2 * PAD - (cols - 1) * GAP) / cols);
				var th = Math.floor((availH - 2 * PAD - rows * capH - (rows - 1) * V.ROW_GAP) / rows);
				var bw = Math.min(tw, Math.floor(th * a));
				var bh = Math.floor(bw / a);
				if (bw > 0 && bh > 0 && bw * bh > best.w * best.h) best = { w: bw, h: bh, cols: cols, rows: rows };
			}
			if (best.w < 60) best.w = 60;
			if (best.h < 60) best.h = 60;
			return best;
		};
		var many = Math.max(1, n);
		var per = many, best = fit(per);
		var least = Math.min(this.MIN_SIDE, this.MIN_SHARE * availH);
		for (var pg = 2; onePage !== true && per > 2 && best.w * best.h < least * least; pg++) {
			per = Math.max(2, Math.ceil(many / pg));
			best = fit(per);
		}
		// Every place on a page filled before the next page starts
		per = Math.min(many, best.cols * best.rows);
		var L = { bw: best.w, bh: best.h, cols: best.cols, rows: best.rows, capLines: capN, per: per, pages: Math.ceil(many / per),
			boxes: [], caps: [], over: null, capAscent: fC.getAscent() };
		L.gridW = best.cols * L.bw + (best.cols - 1) * GAP;
		L.gridH = best.rows * (L.bh + capH) + (best.rows - 1) * V.ROW_GAP;
		for (var b = 0; b < n; b++) {
			var at = b % per;
			var r = Math.floor(at / best.cols), c = at % best.cols;
			var by = PAD + r * (L.bh + capH + V.ROW_GAP);
			L.boxes.push({ x: PAD + c * (L.bw + GAP), y: by, w: L.bw, h: L.bh, page: Math.floor(b / per) });
			L.caps.push(by + L.bh + 6 + fC.getAscent());
		}
		L.width = 2 * PAD + L.gridW;
		L.height = 2 * PAD + L.gridH;
		g.dispose();
		return L;
	},

	// The narrowest box a caption is one line under; a narrower one takes two
	CAP_ONE: 300,

	// A blank picture of L's size to draw the panels on
	canvas: function(L) {
		var awt = Packages.java.awt;
		var BI = Packages.java.awt.image.BufferedImage;
		var RH = Packages.java.awt.RenderingHints;
		var img = new BI(L.width | 0, L.height | 0, BI.TYPE_INT_RGB);
		var g = img.createGraphics();
		g.setColor(new awt.Color(BenchView.BG));
		g.fillRect(0, 0, L.width | 0, L.height | 0);
		g.setRenderingHint(RH.KEY_TEXT_ANTIALIASING, RH.VALUE_TEXT_ANTIALIAS_ON);
		g.setRenderingHint(RH.KEY_ANTIALIASING, RH.VALUE_ANTIALIAS_ON);
		return { img: img, g: g };
	},

	// Whether panel c is on the page shown
	shown: function(L, S, c) { return L.pages < 2 || L.boxes[c].page == S.page; },

	// Which of L's boxes on the page shown holds (x, y), or -1
	boxAt: function(L, S, x, y) {
		for (var b = 0; b < L.boxes.length; b++) {
			if (this.shown(L, S, b) && BenchView.inside(L.boxes[b], x, y)) return b;
		}
		return -1;
	},

	// The segmentation preview (spec.pane) and its View many images (spec.bare): no note
	bare: function(spec) { return spec.pane != null || spec.bare === true; },

	/* The panels centred in a picture at least w x h:
	 * the column beside them is the taller when
	 * they are few and wide
	 */
	centre: function(L, w, h) {
		if (w > L.width) L.width = w;
		if (h > L.height) L.height = h;
		var dx = Math.floor((L.width - 2 * BenchView.PAD - L.gridW) / 2);
		var dy = Math.floor((L.height - 2 * BenchView.PAD - L.gridH) / 2);
		for (var b = 0; b < L.boxes.length; b++) {
			L.boxes[b].x += dx;
			L.boxes[b].y += dy;
			L.caps[b] += dy;
		}
	},

	/* THE PAGES (a window whose panels grid() split): in the column, which panels
	 * are shown and of how many, Previous and Next, and Show all, which puts
	 * every panel on one page, smaller, and back. Page Up and Page Down flip
	 * too. A line under them says which page the mark is on while another is
	 * shown. what is the panels' word (Panels, Images, Sizes, Columns), and few
	 * true leaves Show all out, for a window whose one page would be too small.
	 *
	 * pager() adds the section to the column; pages() gives the built window its
	 * T.flip(d), T.toPage(p) and T.showAll(on), T.pagesSay() keeping the words
	 * and the buttons right after every one of them and every click. LA is the
	 * one-page layout, the size of the paged one L, so the window stays as it is.
	 * marked() is the panel marked or chosen, -1 none. Display only: nothing here
	 * is answered.
	 */
	pager: function(side, T, n, what, few) {
		var sw = Packages.javax.swing;
		var line = this.label(" ");
		line.setFont(BenchView.font(true, 13));
		var bPrev = side.button("Previous", 0, 13, 8), bNext = side.button("Next", 0, 13, 8);
		var bAll = (few === true) ? null : side.button("Show all " + n, 0, 13, 8);
		var where = this.label(" ");
		where.setForeground(new Packages.java.awt.Color(BenchView.SOFT));
		side.add(line);
		side.add(side.pair((bAll != null) ? [bPrev, bNext, bAll] : [bPrev, bNext]), 5);
		side.add(where, 4);
		T.buttons.previous = bPrev;
		T.buttons.following = bNext;
		T.buttons.all = bAll;
		T.pageLine = line;
		T.pageMark = where;
		T.pageWhat = what;
	},

	pages: function(T, S, L, LA, marked) {
		var self = this;
		T.pagesSay = function() {};
		T.toPage = function(p) {};
		T.flip = function(d) {};
		T.showAll = function(on) {};
		if (LA == null) return;
		var n = L.boxes.length;
		T.pagesSay = function() {
			var a = S.page * L.per + 1, b = Math.min(n, (S.page + 1) * L.per);
			T.pageLine.setText(S.all ? ("All " + n + " " + T.pageWhat.toLowerCase())
				: (T.pageWhat + " " + a + "-" + b + " of " + n + " (page " + (S.page + 1) + " of " + L.pages + ")"));
			var m = marked();
			var off = !S.all && m >= 0 && L.boxes[m].page != S.page;
			T.pageMark.setText(off ? ("The one you clicked is on page " + (L.boxes[m].page + 1)) : " ");
			T.buttons.previous.setEnabled(!S.all && S.page > 0);
			T.buttons.following.setEnabled(!S.all && S.page < L.pages - 1);
			if (T.buttons.all != null) T.buttons.all.setText(S.all ? "Show larger" : ("Show all " + n));
		};
		T.toPage = function(p) {
			var q = Math.max(0, Math.min(L.pages - 1, Math.round(p)));
			if (S.all || q == S.page) return;
			S.page = q;
			T.redraw();
		};
		T.flip = function(d) { T.toPage(S.page + d); };
		T.showAll = function(on) {
			S.all = on === true;
			T.L = S.all ? LA : L;
			if (T.rezoom != null) T.rezoom();
			else T.redraw();
		};
		this.on(T.buttons.previous, function() { T.flip(-1); });
		this.on(T.buttons.following, function() { T.flip(1); });
		if (T.buttons.all != null) this.on(T.buttons.all, function() { T.showAll(!S.all); });
		this.pageKey(T, "PAGE_UP", -1);
		this.pageKey(T, "PAGE_DOWN", 1);
		T.pagesSay();
	},

	// Key stroke flips by d pages, wherever the focus is in the window
	pageKey: function(T, stroke, d) {
		var sw = Packages.javax.swing;
		var name = "FieldView.flip" + d;
		var root = T.dialog.getRootPane();
		root.getInputMap(sw.JComponent.WHEN_IN_FOCUSED_WINDOW).put(sw.KeyStroke.getKeyStroke("" + stroke), "" + name);
		root.getActionMap().put("" + name, new sw.Action({
			actionPerformed: function(e) { T.flip(d); },
			getValue: function(k) { return null; },
			putValue: function(k, v) {},
			setEnabled: function(b) {},
			isEnabled: function() { return true; },
			accept: function(s) { return true; },
			addPropertyChangeListener: function(l) {},
			removePropertyChangeListener: function(l) {}
		}));
	},

	/* What a mask's overlay tints, for a legend under the picture: the nuclei
	 * (NUCLEI) and the cells excluded (EDGE, NONUC), each named once, read off the
	 * overlay as colours() reads it, so the legend says only what the picture shows
	 */
	legend: function(id) {
		var out = [];
		if (id == null || Math.round(id) == 0) return out;
		var imp = Packages.ij.WindowManager.getImage(Math.round(id) | 0);
		var ov = (imp == null) ? null : imp.getOverlay();
		if (ov == null) return out;
		var has = {};
		for (var r = 0; r < ov.size(); r++) {
			var roi = ov.get(r | 0);
			has[(roi == null) ? "" : this.str(roi.getName())] = true;
		}
		if (has[this.NUCLEI] === true) out.push({ rgb: this.NUCLEUS, label: "Nuclei" });
		var why = [];
		if (has[this.EDGE] === true) why.push("at the image edge");
		if (has[this.NONUC] === true) why.push("without exactly one nucleus");
		if (why.length > 0) out.push({ rgb: this.EXCLUDED, label: "Excluded " + why.join(" or ") });
		return out;
	},

	/* One caption line under a box, centred: text, then each legend item as a
	 * swatch of its tint (painted over the window's grey, as on the picture
	 * over a dark field it reads lighter) and its words
	 */
	captionLegend: function(g, text, items, x, w, y) {
		var V = BenchView;
		var awt = Packages.java.awt;
		g.setFont(V.font(true, 13));
		var fm = g.getFontMetrics();
		var S = 12, GAPI = 24;
		var total = fm.stringWidth(this.str(text));
		for (var k = 0; k < items.length; k++) total += GAPI + S + 6 + fm.stringWidth(items[k].label);
		var at = x + Math.floor((w - total) / 2);
		g.setColor(new awt.Color(V.INK));
		V.text(g, this.str(text), at, y);
		at += fm.stringWidth(this.str(text));
		for (var j = 0; j < items.length; j++) {
			at += GAPI;
			var top = y - fm.getAscent() + Math.floor((fm.getAscent() - S) / 2) + 1;
			g.setColor(new awt.Color(V.VOID));
			g.fillRect(at | 0, top | 0, S, S);
			g.setColor(new awt.Color(items[j].rgb | 0, true));
			g.fillRect(at | 0, top | 0, S, S);
			at += S + 6;
			g.setColor(new awt.Color(V.SOFT));
			V.text(g, items[j].label, at, y);
			at += fm.stringWidth(items[j].label);
		}
	},

	/* The column's status line, for a refusal, a warning or a busy line: wrapped
	 * to w, with room for the longest of texts, so nothing under it moves when it
	 * changes. say(text, grey) puts a line in red, or in grey while drawing;
	 * o.text is the line in force.
	 */
	status: function(texts, w, bg) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var font = new awt.Font("SansSerif", awt.Font.PLAIN, 13);
		var n = 1;
		for (var k = 0; k < texts.length; k++) n = Math.max(n, this.wrap(texts[k], w - 14, font).length);
		var p = new sw.JPanel(new awt.GridLayout(n | 0, 1, 0, 0));
		p.setBackground(bg);
		var rows = [];
		for (var r = 0; r < n; r++) {
			var l = new sw.JLabel(" ");
			l.setFont(font);
			p.add(l);
			rows.push(l);
		}
		var self = this;
		var o = { label: p, rows: rows, text: "" };
		o.say = function(text, grey) {
			o.text = self.str(text);
			var lines = self.wrap(o.text, w - 14, font);
			// A line longer than any named: what is left over stays on the last row
			if (lines.length > n) lines = lines.slice(0, n - 1).concat([lines.slice(n - 1).join(" ")]);
			for (var i = 0; i < n; i++) {
				rows[i].setForeground(new awt.Color(grey ? 0x555555 : BenchView.RED));
				rows[i].setText((i < lines.length && lines[i] != "") ? lines[i] : " ");
			}
		};
		return o;
	}
};

/* THE COLUMN, so the pictures have the rest of the screen:
 * a field window's controls and words, all of them, in one column on
 * the left, and its pictures in everything right of it, top to bottom. Under
 * the pictures, as they were, the controls took a fifth to a third of the
 * screen's height across its whole width, most of it empty; a screen is wide,
 * and the pictures are short of height.
 *
 * Every window's column reads top to bottom in one order: the note and the red
 * line, the pages when there are any (FieldView.pager), the ways on with the
 * one Enter presses first, a rule, the view (Hide object mask first, then
 * Brightness, Outline color, Magnification), a rule, the settings. The
 * segmentation preview has no note and starts with its settings, since
 * Re-render masks draws them. At the foot, against the bottom of the window and
 * clear of the rest: the ways back, then the green button that accepts.
 *
 * make(bg, look) starts one: add(c, gap) and foot(c, gap) stack components as
 * wide as the column, rule() draws a line between groups, words(), table(),
 * button(), pair() and wrapped() make what goes in. TWO LOOKS: the roomy one,
 * and for a screen it is too tall for a close one, its note smaller, its buttons
 * thinner and each setting's hint a tooltip. Taller than the screen even so,
 * what is above the foot scrolls, and the foot stays in sight.
 *
 * beside(spec, bg, lay, fill) fits the column and the pictures to each other:
 * lay(w, h) lays the pictures out in the room left, and fill(side, L) fills a
 * column, called once a look, so it makes its components afresh. Returns {
 * side, L, room, h }, h the height the window has.
 */
var FieldSide = {
	W: 350,
	LOOKS: [{ note: 17, pad: 10, gap: 8, rule: 13, close: false }, { note: 14, pad: 6, gap: 5, rule: 8, close: true }],

	make: function(bg, look) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var K = this.LOOKS[look], W = this.W, PAD = BenchView.PAD, FV = FieldView;
		var stack = function() {
			var p = new sw.JPanel();
			p.setLayout(new sw.BoxLayout(p, sw.BoxLayout.Y_AXIS));
			p.setBackground(bg);
			return p;
		};
		var o = { look: K, bg: bg, top: stack(), bottom: stack(), ruled: false, scrolls: false };
		var put = function(p, c, gap) {
			if (p.getComponentCount() > 0) {
				var space = sw.Box.createRigidArea(new awt.Dimension(0, ((gap != null) ? gap : K.gap) | 0));
				space.setAlignmentX(0);
				p.add(space);
			}
			c.setAlignmentX(0);
			// As wide as the column, and no taller than it asks to be
			c.setMaximumSize(new awt.Dimension(32767, c.getPreferredSize().height | 0));
			p.add(c);
			return c;
		};
		var line = function() {
			var r = new sw.JSeparator();
			r.setForeground(new awt.Color(0xC4C4C4));
			return r;
		};
		o.add = function(c, gap) {
			if (c == null) return null;
			if (o.ruled) {
				o.ruled = false;
				put(o.top, line(), K.rule);
				gap = K.rule;
			}
			return put(o.top, c, gap);
		};
		o.foot = function(c, gap) {
			if (c == null) return null;
			if (o.bottom.getComponentCount() == 0) {
				put(o.bottom, line());
				gap = K.rule;
			}
			return put(o.bottom, c, gap);
		};
		// Drawn once something follows it: never first, last, or two together
		o.rule = function() { if (o.top.getComponentCount() > 0) o.ruled = true; };
		// Text wrapped to the column, a label a line, in size and colour rgb
		o.words = function(text, size, rgb, bold) {
			var p = stack();
			var font = BenchView.font(bold === true, size);
			var lines = FV.wrap(text, W - 14, font);
			for (var k = 0; k < lines.length; k++) {
				var l = new sw.JLabel(lines[k]);
				l.setFont(font);
				l.setForeground(new awt.Color(rgb));
				// As wide as the column: a screen scale that draws a line a little wider than it was measured cuts nothing
				l.setMaximumSize(new awt.Dimension(32767, l.getPreferredSize().height | 0));
				p.add(l);
			}
			return p;
		};
		o.button = function(label, fill, size, padH) { return SmartRound.button(label, fill, size, K.pad, padH); };
		// Buttons side by side, one width each, filling the column
		o.pair = function(list) {
			var p = new sw.JPanel(new awt.GridLayout(1, list.length | 0, 6, 0));
			p.setBackground(bg);
			for (var k = 0; k < list.length; k++) p.add(list[k]);
			return p;
		};
		var flow = function() {
			var p = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
			p.setBackground(bg);
			return p;
		};
		// Components at their own widths, as many to a row as fit
		o.wrapped = function(list) {
			var p = stack(), row = null, used = 0;
			for (var k = 0; k < list.length; k++) {
				var w = list[k].getPreferredSize().width;
				if (row == null || used + 6 + w > W) {
					if (row != null) p.add(sw.Box.createVerticalStrut(6));
					row = flow();
					row.setAlignmentX(0);
					p.add(row);
					used = 0;
				} else {
					row.add(sw.Box.createHorizontalStrut(6));
					used += 6;
				}
				row.add(list[k]);
				used += w;
			}
			return p;
		};
		/* Rows of a label and what it names, the labels one width: rows is [{
		 * label, parts: [components], hint }], a null row skipped. The hint is a
		 * line under its row, or on the close look its tooltip.
		 */
		o.table = function(rows) {
			var labW = 0, made = [], k;
			for (k = 0; k < rows.length; k++) {
				if (rows[k] == null) continue;
				var lab = FV.label(FV.str(rows[k].label));
				labW = Math.max(labW, lab.getPreferredSize().width);
				made.push({ def: rows[k], lab: lab });
			}
			for (k = 0; k < made.length; k++) {
				var m = made[k];
				m.lab.setPreferredSize(new awt.Dimension(labW | 0, m.lab.getPreferredSize().height | 0));
				var row = new sw.JPanel(new awt.BorderLayout(8, 0));
				row.setBackground(bg);
				row.add(m.lab, awt.BorderLayout.WEST);
				var parts = flow();
				for (var j = 0; j < m.def.parts.length; j++) {
					if (j > 0) parts.add(sw.Box.createHorizontalStrut(5));
					parts.add(m.def.parts[j]);
				}
				row.add(parts, awt.BorderLayout.CENTER);
				o.add(row);
				if (FV.str(m.def.hint) == "") continue;
				if (K.close) {
					m.lab.setToolTipText(FV.str(m.def.hint));
					for (var t = 0; t < m.def.parts.length; t++) m.def.parts[t].setToolTipText(FV.str(m.def.hint));
				} else {
					o.add(o.words(m.def.hint, 12, 0x555555), 2);
				}
			}
		};
		o.width = function() { return Math.max(W, Math.max(o.top.getPreferredSize().width, o.bottom.getPreferredSize().width)); };
		o.height = function() { return 2 * PAD + o.top.getPreferredSize().height + K.rule + o.bottom.getPreferredSize().height; };
		/* The column as one component, h tall: what is above the foot in a scroll
		 * pane when it does not fit
		 */
		o.panel = function(h) {
			var p = new sw.JPanel(new awt.BorderLayout());
			p.setBackground(bg);
			p.setBorder(sw.BorderFactory.createEmptyBorder(PAD, PAD, PAD, 0));
			var above = o.top, wide = o.width();
			if (o.height() > h) {
				var sp = new sw.JScrollPane(o.top);
				sp.setBorder(sw.BorderFactory.createEmptyBorder(0, 0, 0, 0));
				sp.setHorizontalScrollBarPolicy(sw.ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
				sp.getVerticalScrollBar().setUnitIncrement(24);
				sp.getViewport().setBackground(bg);
				wide += FieldSide.BAR;
				o.top.setBorder(sw.BorderFactory.createEmptyBorder(0, 0, 0, 6));
				sp.setPreferredSize(new awt.Dimension(wide | 0, Math.max(60, h - 2 * PAD - K.rule - o.bottom.getPreferredSize().height) | 0));
				above = sp;
				o.scrolls = true;
			}
			p.add(above, awt.BorderLayout.NORTH);
			p.add(o.bottom, awt.BorderLayout.SOUTH);
			p.setPreferredSize(new awt.Dimension((wide + PAD) | 0, h | 0));
			return p;
		};
		return o;
	},

	// What a scroll bar takes from the column when what is above the foot scrolls,
	// the clear space beside it included
	BAR: 24,

	beside: function(spec, bg, lay, fill) {
		var room = FieldView.area(spec);
		var w = this.W, side = null, L = null;
		for (var t = 0; t < 4; t++) {
			L = lay(room.w - w - BenchView.PAD, room.h);
			for (var k = 0; k < this.LOOKS.length; k++) {
				side = this.make(bg, k);
				fill(side, L);
				if (side.height() <= room.h) break;
			}
			// A column that has to scroll takes its bar's width too
			var need = side.width() + ((side.height() > room.h) ? this.BAR : 0);
			if (need <= w) break;
			w = need;
		}
		return { side: side, L: L, room: room, h: Math.max(L.height, Math.min(room.h, side.height())) };
	},

	/* The window: the column on the left, the pictures' label view right of it,
	 * its picture held to its top left corner, where every click is measured from
	 */
	root: function(T, bg, side, view, h) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		view.setHorizontalAlignment(sw.SwingConstants.LEFT);
		view.setVerticalAlignment(sw.SwingConstants.TOP);
		var root = new sw.JPanel(new awt.BorderLayout());
		root.setBackground(bg);
		T.side = side;
		root.add(side.panel(h), awt.BorderLayout.WEST);
		root.add(view, awt.BorderLayout.CENTER);
		return root;
	}
};

/* THE ROUND AND THE SIZE SCREEN: ONE GRID of panels, each the same whole field
 * with one outline (a round) or one size disc (the size screen) on it. Neither
 * has a box of the signal alone: a round has none, its
 * object mask button showing the signal instead, and with it the size disc it
 * carried; on the size screen every panel is the signal with a disc.
 *
 * spec.kind "round": a click marks a panel, as the bench marks a column - the
 * first click Refine (green), the next Refine upwards (yellow: more of the
 * image outlined), the next Refine downwards (red: less), then Refine again; a
 * click on another panel moves the mark there, at Refine. The tab names are
 * spec.labels.marks, the search's own (the nucleus step's second and third
 * are Split more and Split less: more nuclei, fewer). One panel is marked
 * at a time, since the search moves from one setting. The current settings'
 * panel says so in its caption; no panel carries a letter.
 * spec.kind "sizes": a click chooses a panel, framed green: its disc is the size.
 */
var FieldGrid = {
	MAX_COLS: 7,
	MARK_INK: [0, 0xFFFFFF, 0x1A1A1A, 0xFFFFFF],

	// What the window draws from, read on the calling thread: the field, and
	// each panel's outline, or its objects in their colours (spec.colours)
	model: function(spec) {
		// A round's picture in grey under its outlines; the size screen keeps
		// the channel's colour
		var M = { F: FieldView.field(spec.source, spec.kind == "round"), shapes: [], colours: [] };
		// The region every box shows (spec.region; a measurement routine's cell), on the size screen too
		M.region = (spec.region != null) ? FieldView.shape(spec.region) : null;
		var round = spec.kind == "round";
		var inColour = round && spec.colours === true;
		/* In colours, the panels carry their colours from the field's last
		 * render, keyed by the picture's ID (spec.source, open as long as the
		 * field is): the current settings' panel, else the first, is coloured
		 * first and kept for the next render, the rest from it. So a cell is
		 * one colour on every panel, and keeps it when the next render, or the
		 * next round, draws it again.
		 */
		var cols = [];
		if (inColour && spec.panels.length > 0) {
			var key = (spec.source == null) ? null : "" + Math.round(spec.source);
			var kp = FieldGrid.keptPanel(spec);
			cols[kp] = FieldView.colours(spec.panels[kp].mask, key, true);
			for (var c = 0; c < spec.panels.length; c++) {
				if (c != kp) cols[c] = FieldView.colours(spec.panels[c].mask, key, false);
			}
		}
		var objectView = round && FieldView.hasObjectView(spec);
		if (objectView && spec.panels.length > 0) cols = FieldGrid.objectColours(spec);
		for (var k = 0; k < spec.panels.length; k++) {
			M.shapes.push((round && !inColour) ? FieldView.shape(spec.panels[k].mask) : null);
			M.colours.push((inColour || objectView) ? cols[k] : null);
		}
		// A pane's one panel says under it what its tints are (FieldView.legend)
		M.legend = (spec.pane != null && spec.panels.length > 0) ? FieldView.legend(spec.panels[0].mask) : [];
		return M;
	},

	/* The object view's colours, one entry per panel. Each panel is coloured from
	 * the one before it in order of area, outward from the current settings' panel
	 * each way, so an object keeps one color across the panels that have it, also
	 * when the current settings' panel does not; where it cannot (a neighbour
	 * holds that color, or the object split or merged) it takes another. The
	 * current settings' panel is kept last, for the next round to carry from.
	 */
	objectColours: function(spec) {
		var key = (spec.source == null) ? null : "" + Math.round(spec.source);
		var kp = this.keptPanel(spec), order = [], cols = [], t;
		for (var k = 0; k < spec.panels.length; k++) order.push(k);
		order.sort(function(a, b) { return (spec.panels[a].pixels - spec.panels[b].pixels) || (a - b); });
		var at = order.indexOf(kp);
		var keep = function(p) { return FieldView.colours(spec.panels[p].mask, key, true); };
		cols[kp] = keep(kp);
		for (t = at + 1; t < order.length; t++) cols[order[t]] = keep(order[t]);
		if (at > 0) keep(kp);
		for (t = at - 1; t >= 0; t--) cols[order[t]] = keep(order[t]);
		if (order.length > 1) keep(kp);
		return cols;
	},

	// The panel a round's colours are kept from: the current settings', else the first
	keptPanel: function(spec) {
		for (var k = 0; k < spec.panels.length; k++) {
			if (spec.panels[k].current === true) return k;
		}
		return 0;
	},

	/* Boxes ahead of the panels: none, not even a round's signal alone. The column's
	 * object mask button shows the signal under every panel instead, and the
	 * size disc it carried, a reminder of the cutoff the size panels chose, went
	 * with it. Kept, at 0, so a box index is still a panel index plus lead.
	 */
	lead: function(spec) { return 0; },

	// Whether a round or the size screen magnifies (FieldView's THE LENS): never a pane
	lens: function(spec) { return (spec.kind == "round" || spec.kind == "sizes") && spec.pane == null && FieldView.lensOn(spec); },

	/* The boxes, one per panel, over as many pages as keep a panel large enough
	 * to judge (FieldView.grid), or all on one with onePage; square with a lens.
	 * The caption is one line, two under boxes too narrow for one
	 */
	layout: function(spec, n, availW, availH, aspect, onePage) {
		var a = this.lens(spec) ? 1 : aspect;
		var L = FieldView.grid(n + this.lead(spec), availW, availH, a, this.MAX_COLS, 1, onePage);
		if (spec.kind == "round" && spec.pane == null && L.bw < FieldView.CAP_ONE) {
			L = FieldView.grid(n + this.lead(spec), availW, availH, a, this.MAX_COLS, 2, onePage);
		}
		return L;
	},

	// The state the window opens with
	state: function(spec, M) {
		var S = { col: -1, mark: 0, bright: 0, warn: FieldView.str(spec.warning), chosen: -1, cache: {}, page: 0, all: false,
			outline: FieldView.outlineAt(spec), hide: false, objects: FieldView.objectsAt(spec) };
		/* A lens's level, and its centre where the spec gives one; placed on the
		 * current settings' objects once the layout is known (placeLens)
		 */
		if (this.lens(spec)) {
			S.zoom = FieldView.lensZoom(spec);
			var at = spec.lens.at;
			S.lens = (at != null && at.length == 2 && at[0] >= 0 && at[1] >= 0) ? [Math.round(at[0]), Math.round(at[1])] : null;
		}
		if (spec.kind == "sizes" && spec.size != null && spec.size >= 0 && spec.size < spec.panels.length) S.chosen = Math.round(spec.size);
		// The size the custom panel opens drawn at, as its field shows it
		if (spec.kind == "sizes" && spec.custom != null && Number(spec.custom.value) > 0) S.customAt = "" + spec.custom.value;
		// A round shown again after View many images opens with its mark
		if (spec.kind == "round" && spec.mark != null && spec.mark >= 0 && spec.mark < spec.panels.length
			&& spec.markKind >= 1 && spec.markKind <= 3) {
			S.col = Math.round(spec.mark);
			S.mark = Math.round(spec.markKind);
		}
		var zero = (spec.zero != null) ? spec.zero : 0;
		S.zero = zero;
		S.first = -zero;
		S.last = (spec.lo != null) ? spec.lo.length - 1 - zero : 0;
		S.bright = (spec.bright != null) ? Math.round(spec.bright) : 0;
		if (S.bright < S.first) S.bright = S.first;
		if (S.bright > S.last) S.bright = S.last;
		return S;
	},

	// The panel marked (a round) or chosen (the size screen), -1 none
	picked: function(spec, S) { return (spec.kind == "round") ? S.col : S.chosen; },

	// A click on panel c: the mark moves there at Refine, or steps on it
	// through spec.cycle kinds (3 when absent; 1 keeps it at Refine)
	nextMark: function(S, c, spec) {
		var n = (spec != null && spec.cycle != null && spec.cycle >= 1 && spec.cycle <= 3) ? Math.round(spec.cycle) : 3;
		if (c != S.col) {
			S.col = c;
			S.mark = 1;
			return;
		}
		S.mark = (S.mark % n) + 1;
	},

	// The brightness step in force as the picture's range, [lo, hi]
	range: function(spec, S) {
		if (spec.lo != null && spec.lo.length > 0) return [spec.lo[S.bright + S.zero], spec.hi[S.bright + S.zero]];
		return [0, 255];
	},

	/* The field's picture at the step in force, one for every box: the whole
	 * field, cached by its box's size too (Show all draws smaller ones), or with
	 * a lens magnified, the square in force (FieldView.lensPicture; only its
	 * one-to-one field is cached, so a drag keeps nothing)
	 */
	picture: function(spec, M, L, S) {
		var r = this.range(spec, S);
		if (this.lens(spec) && S.zoom > 0 && S.lens != null) {
			var ls = FieldView.lensSide(spec, M.F, L.bw, S.zoom);
			return FieldView.lensPicture(M.F, BenchView.lensRect(M.F, S.lens, ls), L.bw, L.bh, r[0], r[1], S.cache, "full");
		}
		var key = "b|" + S.bright + "|" + L.bw + "|" + L.bh;
		if (S.cache[key] == null) S.cache[key] = FieldView.picture(M.F, L.bw, L.bh, r[0], r[1]);
		return S.cache[key];
	},

	/* A lens's centre where the spec gave none: on the current settings' objects
	 * (FieldView.lensStart, the panel the colours keep, keptPanel), and on the
	 * size screen, which has none, on the field's bright pieces at the
	 * brightness shown; and kept on the field, as every move keeps it
	 * (FieldView.lensKeep)
	 */
	placeLens: function(spec, M, L, S) {
		if (!this.lens(spec) || M.F == null) return;
		var ls = FieldView.lensSide(spec, M.F, L.bw, (S.zoom > 0) ? S.zoom : BenchView.DEFAULT_LEVEL);
		if (S.lens == null) {
			var round = spec.kind == "round";
			var kp = (round && spec.panels.length > 0) ? spec.panels[this.keptPanel(spec)].mask : null;
			S.lens = FieldView.lensStart(M.F, kp, spec.region, ls, round ? null : this.range(spec, S));
		} else {
			S.lens = FieldView.lensKeep(M.F, S.lens, ls);
		}
	},

	/* THE OVERVIEW: the whole field, in the column under the view it steers, at
	 * the column's width or OVER_MAX high, whichever its shape reaches first, the
	 * window growing to the screen's height for it, and OVER_MIN high with no room
	 * for more. L.over is its box, at the corner of a picture of its own
	 * (overRender), so the panels have everything right of the column.
	 */
	OVER_MIN: 150,
	OVER_MAX: 330,
	overBox: function(F, w, h) {
		var tall = Math.max(this.OVER_MIN, Math.min(this.OVER_MAX, h));
		return { x: 0, y: 0, w: Math.floor(w), h: Math.max(1, Math.floor(Math.min(tall, w * F.h / F.w))) };
	},
	// The height of its caption's two lines under it
	OVER_CAP: 40,

	// The overview's picture, the whole field fitted at the top of its box, cached per step
	overPicture: function(spec, M, L, S) {
		var key = "o|" + S.bright;
		if (S.cache[key] == null) {
			var r = this.range(spec, S);
			var P = FieldView.picture(M.F, L.over.w, L.over.h, r[0], r[1]);
			P.y = 0;
			S.cache[key] = P;
		}
		return S.cache[key];
	},

	/* The point of the field under (x, y) on the overview, kept inside it, or
	 * null off the overview's picture
	 */
	overAt: function(spec, M, L, S, x, y) {
		if (L.over == null || M.F == null) return null;
		var P = this.overPicture(spec, M, L, S);
		var B = { x: L.over.x + P.x, y: L.over.y + P.y, w: P.w, h: P.h };
		if (!BenchView.inside(B, x, y)) return null;
		return [Math.min(M.F.w - 1, Math.floor((x - B.x) / P.s)), Math.min(M.F.h - 1, Math.floor((y - B.y) / P.s))];
	},

	/* The overview: the whole field, its region's edge, the square magnified on
	 * every panel in cyan (none at Whole selection), and under it what it is and
	 * what a press there does
	 */
	overview: function(g, spec, M, L, S) {
		var V = BenchView, FV = FieldView;
		var awt = Packages.java.awt;
		var P = this.overPicture(spec, M, L, S);
		var B = { x: L.over.x + P.x, y: L.over.y + P.y, w: P.w, h: P.h };
		g.drawImage(P.img, B.x | 0, B.y | 0, null);
		var P0 = { x: 0, y: 0, s: P.s };
		FV.edge(g, M.region, P0, B);
		var zoomed = S.zoom > 0 && S.lens != null;
		if (zoomed) {
			var ls = FV.lensSide(spec, M.F, L.bw, S.zoom);
			var q = V.lensRect(M.F, S.lens, ls);
			// The part of the square on the field, so all four sides show
			var x0 = Math.max(0, q.x), y0 = Math.max(0, q.y);
			var x1 = Math.min(M.F.w, q.x + q.w), y1 = Math.min(M.F.h, q.y + q.h);
			var old = g.getClip();
			g.setClip(B.x | 0, B.y | 0, B.w | 0, B.h | 0);
			g.setColor(new awt.Color(V.LENS));
			g.setStroke(new awt.BasicStroke(2));
			var rx = B.x + x0 * P.s, ry = B.y + y0 * P.s;
			var rw = Math.max(4, (x1 - x0) * P.s), rh = Math.max(4, (y1 - y0) * P.s);
			g.drawRect((rx + 1) | 0, (ry + 1) | 0, (rw - 2) | 0, (rh - 2) | 0);
			g.setStroke(new awt.BasicStroke(1));
			g.setClip(old);
		}
		var cy = B.y + B.h + 6 + L.capAscent;
		g.setColor(new awt.Color(V.INK));
		g.setFont(V.font(true, 13));
		var fm = g.getFontMetrics();
		var t1 = "Whole selection";
		V.text(g, t1, L.over.x + Math.floor((L.over.w - fm.stringWidth(t1)) / 2), cy);
		if (zoomed) {
			g.setColor(new awt.Color(V.SOFT));
			g.setFont(V.font(false, 12));
			var fs = g.getFontMetrics();
			V.text(g, FV.OVER_HINT, L.over.x + Math.floor((L.over.w - fs.stringWidth(FV.OVER_HINT)) / 2), cy + fm.getHeight());
		}
	},

	// The overview and its caption as the picture the column shows
	overRender: function(spec, M, L, S) {
		var H = FieldView.canvas({ width: L.over.w, height: L.over.h + this.OVER_CAP });
		if (M.F != null) this.overview(H.g, spec, M, L, S);
		H.g.dispose();
		return H.img;
	},

	// The panels of the page shown; every word around them is the column's
	render: function(spec, M, L, S) {
		var V = BenchView;
		var awt = Packages.java.awt;
		var H = FieldView.canvas(L);
		var g = H.g;
		if (M.F == null) {
			g.dispose();
			return H.img;
		}
		var P = this.picture(spec, M, L, S);
		var lead = this.lead(spec);
		var rgb = FieldView.outlineRgb(spec, S);
		for (var c = 0; c < spec.panels.length; c++) {
			if (!FieldView.shown(L, S, c + lead)) continue;
			var B = L.boxes[c + lead];
			var pan = spec.panels[c];
			g.setColor(new awt.Color(V.VOID));
			g.fillRect(B.x | 0, B.y | 0, B.w | 0, B.h | 0);
			FieldView.drawPicture(g, P, B);
			if (spec.kind == "round") {
				FieldView.edge(g, M.region, P, B);
				if (!S.hide) {
					if (spec.colours === true) FieldView.objects(g, M.colours[c], P, B);
					else if (S.objects === true) FieldView.objectsFilled(g, M.colours[c], P, B);
					else if (spec.fill === true) FieldView.filled(g, M.shapes[c], P, B, 0xFF000000 | rgb);
					else FieldView.outline(g, M.shapes[c], P, B, rgb);
				}
				// The size circle, when the pane's button shows it, at the size last drawn
				if (spec.pane != null && S.disc === true) FieldView.disc(g, spec.discPx, P, B);
				if (c == S.col && S.mark > 0) {
					g.setColor(new awt.Color(V.MARKS[S.mark]));
					V.frame(g, B, V.BORDER);
					V.tab(g, B, FieldView.str(spec.labels.marks[S.mark]), V.MARKS[S.mark], this.MARK_INK[S.mark]);
				}
				var cap = FieldView.counts(pan.objects, pan.pixels, M.F);
				if (pan.current == true) cap[0] = FieldView.str(spec.labels.current) + ", " + cap[0];
				/* A pane's one panel: its counts and what its tints are, on one
				 * line; what it was drawn with is on the sliders (FieldPane.slider)
				 */
				if (spec.pane != null) FieldView.captionLegend(g, cap[0] + ", " + cap[1], M.legend, B.x, B.w, L.caps[c + lead]);
				else FieldView.caption(g, FieldView.capLines(cap, L), B.x, B.w, L.caps[c + lead]);
			} else {
				// The selection's edge when the routine gives one, then the disc, on a plate when magnified
				FieldView.edge(g, M.region, P, B);
				FieldView.disc(g, pan.px, P, B, this.lens(spec));
				if (c == S.chosen) {
					g.setColor(new awt.Color(FieldView.CHOSEN));
					V.frame(g, B, V.BORDER);
				}
				FieldView.caption(g, [FieldView.str(pan.label)], B.x, B.w, L.caps[c + lead]);
			}
		}
		g.dispose();
		return H.img;
	},

	// The size screen's typed-size panel: spec.custom.at, the first panel when the spec gives none
	customAt: function(spec) {
		if (spec.custom == null) return -1;
		var at = (spec.custom.at != null) ? Math.round(spec.custom.at) : 0;
		return (at >= 0 && at < spec.panels.length) ? at : 0;
	},

	// The panel under (x, y), 0-based, or -1; always -1 on a pane, which has no marks
	hit: function(spec, M, L, S, x, y) {
		if (M.F == null) return -1;
		if (spec.pane != null) return -1;
		var b = FieldView.boxAt(L, S, x, y);
		var lead = this.lead(spec);
		return (b >= lead) ? b - lead : -1;
	},

	answers: function(T, pressed) {
		var S = T.S, spec = T.spec;
		var out = ["button=" + pressed];
		if (spec.kind == "round") {
			out.push("mark=" + ((S.mark > 0) ? S.col : -1));
			out.push("kind=" + ((S.col >= 0) ? S.mark : 0));
			out.push("bright=" + S.bright);
			// No outline settings on a round built with edits: false
			if (T.smooth != null) {
				out.push("smooth=" + ("" + T.smooth.getText()).replace(/[\r\n=]/g, ""));
				out.push("size=" + T.size.getSelectedIndex());
			}
			// A search's own outline settings (spec.fields), each as <key>=<text>
			if (T.fields != null) {
				for (var fa = 0; fa < T.fields.length; fa++)
					out.push(T.fields[fa].key + "=" + ("" + T.fields[fa].field.getText()).replace(/[\r\n=]/g, ""));
			}
			if (T.globalPct != null) out.push("global=" + ("" + T.globalPct.getText()).replace(/[\r\n=]/g, ""));
			out.push("outline=" + S.outline);
			if (T.choice != null) out.push(("" + spec.choice.key).replace(/[^A-Za-z0-9]/g, "") + "=" + T.choice.getSelectedIndex());
			out = out.concat(SmartRound.toggleAnswers(T));
			// The lens's level and centre, display only (FieldView's THE LENS)
			if (this.lens(spec)) {
				out.push("zoom=" + S.zoom);
				if (S.lens != null) out.push("lens=" + Math.round(S.lens[0]) + "," + Math.round(S.lens[1]));
			}
		} else {
			out.push("size=" + S.chosen);
			if (spec.custom != null) out.push("custom=" + ((S.customAt == null) ? "" : S.customAt));
			// The lens's level and centre, display only, as a round answers them
			if (this.lens(spec)) {
				out.push("zoom=" + S.zoom);
				if (S.lens != null) out.push("lens=" + Math.round(S.lens[0]) + "," + Math.round(S.lens[1]));
			}
		}
		return out.join("\n") + FieldView.objectAnswer(spec, S);
	},

	/* A round's or the size screen's column (FieldSide), top to bottom: the
	 * note, the red line, the pages; on a round Refine current image, then
	 * Refine new image and View many images; the view; the settings, the
	 * search's own dropdown first (spec.choice), then its fields, or Global
	 * intensity, Smoothing and Minimum object size, then its toggles; and at the
	 * foot the ways back and Accept. The size screen has the typed size in place
	 * of the ways on. Sets T's components; what they do is build's.
	 */
	column: function(side, L, spec, T, S) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var R = SmartRound, FV = FieldView;
		var bg = side.bg, K = side.look;
		var font = new awt.Font("SansSerif", awt.Font.PLAIN, 13);
		var round = spec.kind == "round";
		var lensMode = this.lens(spec);
		T.buttons = {};
		if (FV.str(spec.note) != "") side.add(side.words(spec.note, K.note, BenchView.INK));
		var said = [spec.warning, spec.noMark, spec.noGreen];
		if (spec.choice != null) said.push(spec.choice.moved);
		if (spec.custom != null) said.push(spec.custom.bad, spec.custom.first);
		T.status = FV.status(said, FieldSide.W, bg);
		T.status.say(S.warn, false);
		side.add(T.status.label);
		if (L.pages > 1) FV.pager(side, T, spec.panels.length, round ? "Panels" : "Sizes");

		if (round) {
			T.buttons.refine = side.button(spec.labels.refine, R.BLUE, 15);
			T.buttons.next = side.button(spec.labels.next, R.BLUE, 14, 8);
			T.buttons.many = side.button(spec.labels.many, 0, 14, 8);
			side.add(T.buttons.refine, K.rule);
			side.add(side.pair([T.buttons.next, T.buttons.many]), 6);
		}
		/* THE TYPED SIZE (spec.custom: a size no circle offers).
		 * Panel spec.custom.at is its circle: the button, or Enter in the field,
		 * redraws that circle at the size typed and chooses the panel. The field
		 * shows the size of the panel chosen, as the window
		 * opens and on every click (showChosen, build's).
		 */
		if (!round && spec.custom != null) {
			T.custom = new sw.JTextField(FV.str(spec.custom.value), 7);
			S.shownSize = FV.str(spec.custom.value).replace(/^\s+|\s+$/g, "");
			T.custom.setFont(font);
			T.buttons.custom = side.button(spec.custom.button, 0, 13, 12);
			side.table([{ label: spec.custom.field, parts: [T.custom, FV.label(FV.str(spec.custom.unit)), T.buttons.custom], hint: "" }]);
		}

		// THE VIEW: the object mask first (with no signal panel it is how the
		// signal is seen), then what else changes the picture and nothing saved
		if (round || lensMode) side.rule();
		var view = [];
		if (round) {
			T.buttons.mask = side.add(FV.maskButton(spec, S, function() { T.redraw(); }, K.pad));
			var bObjects = FV.objectButton(spec, T, S, K.pad);
			if (bObjects != null) {
				T.buttons.objectView = bObjects;
				side.add(bObjects, 6);
			}
			var small = function(label) { return side.button(label, 0, 13, 10); };
			T.buttons.darker = small(spec.labels.darker);
			T.buttons.brighter = small(spec.labels.brighter);
			T.buttons.reset = small(spec.labels.reset);
			view.push({ label: "Brightness", parts: [T.buttons.darker, T.buttons.brighter, T.buttons.reset] });
			// A round drawn in one colour chooses it
			var oBox = (spec.colours !== true) ? FV.outlineBox(spec, S, function() { T.redraw(); }) : null;
			if (oBox != null) {
				T.outline = oBox;
				oBox.setEnabled(!S.objects);
				view.push({ label: FV.str(spec.labels.outline), parts: [oBox] });
			}
		}
		if (lensMode) {
			T.zoom = FV.zoomBox(spec, S, function() { T.rezoom(); });
			view.push({ label: FV.ZOOM_LABEL, parts: [T.zoom] });
		}
		side.table(view);
		// The overview's place, at its least height until build knows the window's
		T.over = null;
		if (lensMode && T.M.F != null) {
			T.over = new sw.JLabel();
			T.over.setHorizontalAlignment(sw.SwingConstants.LEFT);
			T.over.setVerticalAlignment(sw.SwingConstants.TOP);
			T.over.setPreferredSize(new awt.Dimension(FieldSide.W, (this.OVER_MIN + this.OVER_CAP) | 0));
			side.add(T.over, 10);
		}

		if (round) this.settings(side, spec, T, font);

		// THE FOOT: the search's ways back (spec.returns, the segmentation step's),
		// then the green button
		T.ways = round ? FieldPane.returnsLine(spec, side, T) : null;
		if (T.ways != null) side.foot(T.ways.line);
		T.buttons.done = side.button(spec.labels.done, R.GREEN, 15, 8);
		side.foot(T.buttons.done, K.rule);
	},

	/* A round's settings, under a rule of their own: the search's own dropdown
	 * (spec.choice; the nucleus path's Nuclei at the image edge), answered as
	 * <key>=<index> with every press and applied from the next round; the outline
	 * settings, the cell search's or the search's own (spec.fields), none with
	 * edits: false; and the settings a click flips (SmartRound.toggles), stacked.
	 */
	settings: function(side, spec, T, font) {
		var sw = Packages.javax.swing;
		var R = SmartRound, FV = FieldView;
		side.rule();
		T.choice = null;
		if (spec.choice != null) {
			var cBox = new sw.JComboBox(R.strings(spec.choice.items));
			cBox.setFont(font);
			if (spec.choice.index >= 0 && spec.choice.index < spec.choice.items.length) cBox.setSelectedIndex(spec.choice.index);
			side.add(FV.label(FV.str(spec.choice.label)));
			side.add(cBox, 4);
			T.choice = cBox;
		}
		var rows = [];
		var entry = function(label, comp, hint) {
			var h = FV.hintParts(hint);
			rows.push({ label: label, parts: (h[0] != "") ? [comp, FV.label(h[0])] : [comp], hint: h[1] });
		};
		if (spec.edits !== false && spec.fields != null) {
			T.fields = [];
			for (var fo = 0; fo < spec.fields.length; fo++) {
				var fdef = spec.fields[fo];
				var fBox = new sw.JTextField("" + fdef.value, (fdef.columns != null) ? (fdef.columns | 0) : 5);
				fBox.setFont(font);
				entry(FV.str(fdef.label), fBox, fdef.hint);
				T.fields.push({ key: ("" + fdef.key).replace(/[^A-Za-z0-9]/g, ""), field: fBox });
			}
		} else if (spec.edits !== false) {
			// Global intensity, when the search sends it: a threshold, not an
			// outline setting, so ahead of them
			if (spec.globalPct != null) {
				T.globalPct = new sw.JTextField("" + spec.globalPct, 6);
				T.globalPct.setFont(font);
				entry("Global intensity", T.globalPct, spec.hintGlobal);
			}
			T.smooth = new sw.JTextField("" + spec.smooth, 6);
			T.smooth.setFont(font);
			entry("Smoothing", T.smooth, spec.hintSmooth);
			T.size = new sw.JComboBox(R.strings(spec.sizes));
			T.size.setFont(font);
			if (spec.size >= 0 && spec.size < spec.sizes.length) T.size.setSelectedIndex(spec.size);
			entry("Minimum object size", T.size, "");
		}
		side.table(rows);
		side.add(R.toggles(T, spec, side.bg, 6, side.look.pad));
	},

	build: function(spec, M) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var V = BenchView;
		var FV = FieldView;
		var self = this;
		if (M == null) M = this.model(spec);
		var T = FV.state(spec);
		var dlg = FV.frame(T, spec.title);
		var bg = new awt.Color(V.BG);
		var S = this.state(spec, M);
		T.S = S;
		T.M = M;
		T.toggles = [];
		var round = spec.kind == "round";
		var lensMode = this.lens(spec);
		var aspect = FV.aspect(M.F);

		// The column and the panels, each fitted to the other
		var W = FieldSide.beside(spec, bg, function(w, h) { return self.layout(spec, spec.panels.length, w, h, aspect); },
			function(side, L) { self.column(side, L, spec, T, S); });
		var side = W.side, L = W.L, over = T.over, overAt = null;
		if (over != null) {
			var rest = side.height() - this.OVER_MIN;
			overAt = this.overBox(M.F, side.width(), W.room.h - rest);
			var oh = overAt.h + this.OVER_CAP;
			over.setPreferredSize(new awt.Dimension(side.width() | 0, oh | 0));
			over.setMaximumSize(new awt.Dimension(32767, oh | 0));
			// Its column measured again: one never laid out keeps its first height
			side.top.invalidate();
			W.h = Math.max(L.height, Math.min(W.room.h, side.height()));
		}
		FV.centre(L, L.width, W.h);
		var LA = null;
		if (L.pages > 1) {
			LA = this.layout(spec, spec.panels.length, L.width, L.height, aspect, true);
			FV.centre(LA, L.width, L.height);
		}
		T.L = L;
		// Opened with a mark, on its page
		var p0 = this.picked(spec, S);
		if (p0 >= 0) S.page = L.boxes[p0].page;

		if (over != null) {
			L.over = overAt;
			if (LA != null) LA.over = overAt;
			this.placeLens(spec, M, L, S);
			over.setIcon(new sw.ImageIcon(this.overRender(spec, M, L, S)));
		}
		var view = new sw.JLabel(new sw.ImageIcon(this.render(spec, M, L, S)));
		var redraw = function() {
			T.events.redrawn++;
			view.setIcon(new sw.ImageIcon(self.render(spec, M, T.L, S)));
			if (over != null) over.setIcon(new sw.ImageIcon(self.overRender(spec, M, T.L, S)));
			T.pagesSay();
		};
		T.redraw = redraw;
		T.view = view;
		FV.pages(T, S, L, LA, function() { return self.picked(spec, S); });
		var finish = function(label) {
			if (T.answer != null) return;
			T.answer = self.answers(T, label);
			T.reply.set("" + T.answer);
			T.latch.countDown();
		};
		var warn = function(line) {
			S.warn = "" + line;
			T.status.say(S.warn, false);
		};
		var refuse = function(line) {
			warn(line);
			T.events.refused++;
		};
		var bDown = T.buttons.darker, bUp = T.buttons.brighter, bReset = T.buttons.reset, bDone = T.buttons.done;
		var greys = function() {
			if (bDown == null) return;
			bDown.setEnabled(S.bright > S.first);
			bUp.setEnabled(S.bright < S.last);
			bReset.setEnabled(S.bright != 0);
		};
		T.greys = greys;
		greys();
		var fCustom = (T.custom != null) ? T.custom : null;
		if (round) {
			FV.on(T.buttons.refine, function() { if (S.col < 0) refuse(spec.noMark); else finish(spec.labels.refine); });
			FV.on(bDone, function() {
				if (S.col < 0 || S.mark != 1) refuse(spec.noGreen);
				// The panels were drawn with the dropdown as it opened
				else if (T.choice != null && T.choice.getSelectedIndex() != spec.choice.index) refuse(FV.str(spec.choice.moved));
				else finish(spec.labels.done);
			});
			FV.on(T.buttons.many, function() { finish(spec.labels.many); });
			FV.on(T.buttons.next, function() { finish(spec.labels.next); });
			if (T.ways != null) {
				for (var rk = 0; rk < T.ways.list.length; rk++) {
					(function(it) { FV.on(it.button, function() { finish(it.answer); }); })(T.ways.list[rk]);
				}
			}
			FV.on(bDown, function() { if (S.bright > S.first) { S.bright--; greys(); redraw(); } });
			FV.on(bUp, function() { if (S.bright < S.last) { S.bright++; greys(); redraw(); } });
			FV.on(bReset, function() { if (S.bright != 0) { S.bright = 0; greys(); redraw(); } });
		} else {
			// What the custom panel shows is what it answers: a size typed and not drawn is refused
			var cAt = self.customAt(spec);
			var customText = function() { return ("" + fCustom.getText()).replace(/^\s+|\s+$/g, ""); };
			FV.on(bDone, function() {
				if (S.chosen < 0) refuse(spec.noGreen);
				else if (fCustom != null && S.chosen == cAt && (S.customAt == null || customText() != S.customAt)) refuse(FV.str(spec.custom.first));
				else if (fCustom != null && customText() != "" && customText() != S.shownSize) refuse(FV.str(spec.custom.first));
				else finish(spec.labels.done);
			});
			if (fCustom != null) {
				// A plain decimal above 0 is drawn: "1e2" or "0x10" would read as a number here and not in the macro
				var customDraw = function() {
					var t = customText();
					var v = /^(\d+\.?\d*|\.\d+)$/.test(t) ? Number(t) : NaN;
					if (!(v > 0) || !isFinite(v)) {
						refuse(FV.str(spec.custom.bad));
						return;
					}
					S.customAt = t;
					S.shownSize = t;
					spec.panels[cAt].px = Math.max(1, Math.round(v / spec.custom.area));
					spec.panels[cAt].label = FV.str(spec.custom.label) + ", " + t + " " + FV.str(spec.custom.unit);
					S.chosen = cAt;
					// Its circle is what the press drew, so its page comes up
					S.page = L.boxes[cAt].page;
					warn("");
					redraw();
				};
				FV.on(T.buttons.custom, customDraw);
				FV.on(fCustom, customDraw);
			}
		}
		/* The typed-size field shows the chosen panel's size: a size panel's
		 * value, the custom panel's size drawn. A panel with no size to show
		 * (the custom panel before anything is drawn, a spec with no values)
		 * leaves what is typed.
		 */
		var showChosen = function() {
			if (fCustom == null || S.chosen < 0 || S.chosen >= spec.panels.length) return;
			var t = (S.chosen == self.customAt(spec)) ? S.customAt : spec.panels[S.chosen].value;
			if (t == null || ("" + t) == "") return;
			S.shownSize = "" + t;
			fCustom.setText(S.shownSize);
		};
		T.showChosen = showChosen;
		showChosen();
		T.click = function(x, y) {
			var c = self.hit(spec, M, T.L, S, x, y);
			if (c < 0) return;
			if (round) self.nextMark(S, c, spec);
			else {
				S.chosen = c;
				showChosen();
			}
			// The page Show larger goes back to has what was clicked on it
			if (S.all) S.page = L.boxes[c].page;
			warn("");
			redraw();
		};
		if (over != null) {
			/* THE LENS MOVES (FieldView's THE LENS): the overview sets its centre,
			 * a drag on a panel moves it by the field pixels dragged, and a new
			 * level keeps it; each kept on the field. T.lensTo, T.pan and T.rezoom
			 * redraw at once, for a test; the mouse's moves redraw once per turn
			 * of the event loop (FieldView.soon).
			 */
			var squareSide = function() { return FV.lensSide(spec, M.F, T.L.bw, S.zoom); };
			var moveTo = function(c) { S.lens = FV.lensKeep(M.F, c, squareSide()); };
			var panFrom = null;
			T.lensTo = function(fx, fy) { moveTo([fx, fy]); redraw(); };
			T.pan = function(dx, dy) {
				var s = T.L.bw / squareSide();
				moveTo([S.lens[0] - dx / s, S.lens[1] - dy / s]);
				redraw();
			};
			T.rezoom = function() { moveTo(S.lens); redraw(); };
			var later = FV.soon(redraw);
			var zoomed = function() { return S.zoom > 0; };
			var none = function() {};
			FV.lensMouse(view, {
				box: function(x, y) { return self.hit(spec, M, T.L, S, x, y); },
				over: function(x, y) { return false; },
				zoomed: zoomed,
				click: T.click,
				overAt: none,
				panStart: function(b) { panFrom = [S.lens[0], S.lens[1]]; },
				pan: function(b, dx, dy) {
					var s = T.L.bw / squareSide();
					moveTo([panFrom[0] - dx / s, panFrom[1] - dy / s]);
					later();
				}
			});
			FV.lensMouse(over, {
				box: function(x, y) { return -1; },
				over: function(x, y) { return self.overAt(spec, M, T.L, S, x, y) != null; },
				zoomed: zoomed,
				click: none,
				overAt: function(x, y) {
					if (!(S.zoom > 0)) return;
					var p = self.overAt(spec, M, T.L, S, x, y);
					if (p == null) return;
					moveTo(p);
					later();
				},
				panStart: none,
				pan: none
			});
		} else {
			FV.clickable(view, function(x, y) { return self.hit(spec, M, T.L, S, x, y) >= 0; }, T.click);
		}
		dlg.setContentPane(FieldSide.root(T, bg, side, view, W.h));
		dlg.getRootPane().setDefaultButton(round ? T.buttons.refine : bDone);
		dlg.pack();
		return T;
	}
};

/* THE SEGMENTATION PREVIEW'S WINDOW (spec.pane; FieldRound routes it here).
 * One panel, the field split at the settings drawn, centred, with its counts
 * and what its tints are under it, and no head: nothing is painted above it.
 * interface for clarity"). Its column (FieldSide), top to bottom:
 *
 *   settings   every slider (FieldPane.slider): its label, the value it is at
 *              with its unit, the slider, a short hint, and "drawn at ..." in
 *              amber while it is off the value drawn; what the removed note said
 *              is each slider's tooltip. Under them each number to type
 *              (FieldPane.field), each dropdown (FieldPane.choice), and the
 *              toggles, when the spec has any
 *   preview    Re-render masks (blue, Enter), which draws them, the status line
 *              under it: a refusal in red, or in grey the press's busy line
 *              (labels.busy, busyNext, busyMany) while the kept window waits for
 *              its next render. Then View new image and View many images
 *   view       Hide object mask (slate) and Brightness: Darker, Brighter, Reset
 *   leave      at the foot, "Return to:" and a button for each of spec.returns,
 *              then Accept settings and continue, green and larger, the one main
 *              action
 *
 * THE SPEC is FieldRound's pane spec (its head) with pane: { sliders: [{ key,
 * label, values, at, digits, zero, unit, hint, tip }], fields: [{ key, label,
 * value, unit, hint, tip, show, hide }] (optional), choices: [{ key, label,
 * items, index, tip }] (optional), moved }, returns: [{ label,
 * answer, tip }] and returnsLabel, labels.many, labels.busyNext and
 * labels.busyMany, toggles (SmartRound.toggles, optional), discPx (the size
 * cutoff drawn, in field pixels), and no note. THE ANSWER: button=<the button's
 * text, or a return's answer>, bright=, then each slider's <key>=<value>, each
 * field's <key>=<text> when it was moved, each dropdown's <key>=<index>, then
 * each toggle's <key>=<1 or 0>. Accept is refused, its line in the status, while
 * a slider, a field, a dropdown or a toggle
 * is off what was drawn; nothing else needs anything. Kept up for the whole
 * preview by FieldPaneLive.
 */
var FieldPane = {
	/* The busy line a kept pane waits under after a press it stays up for:
	 * labels.busy after Re-render masks, labels.busyNext after View new image,
	 * labels.busyMany after View many images; "" for any other, which closes
	 * it (FieldPaneLive.next)
	 */
	busyFor: function(spec, label) {
		var FV = FieldView, l = "" + label;
		if (l == FV.str(spec.labels.rerender)) return FV.str(spec.labels.busy);
		if (l == FV.str(spec.labels.next)) return FV.str(spec.labels.busyNext);
		if (l == FV.str(spec.labels.many)) return FV.str(spec.labels.busyMany);
		return "";
	},

	answers: function(T, pressed) {
		var out = ["button=" + pressed, "bright=" + T.S.bright];
		for (var sa = 0; sa < T.sliders.length; sa++) out.push(T.sliders[sa].key + "=" + T.sliders[sa].value().toFixed(6));
		for (var fa = 0; fa < T.typed.length; fa++) {
			if (T.typed[fa].moved()) out.push(T.typed[fa].key + "=" + T.typed[fa].text());
		}
		for (var ca = 0; ca < T.picks.length; ca++) out.push(T.picks[ca].key + "=" + T.picks[ca].box.getSelectedIndex());
		out = out.concat(SmartRound.toggleAnswers(T));
		return out.join("\n");
	},

	/* "Return to:" and under it a grey button for each of spec.returns, as many to
	 * a row as the column side holds: { line, list: [{ button, answer }] }, or
	 * null when the spec has none. Each button reads its label and answers its
	 * answer; its tip is its tooltip.
	 */
	returnsLine: function(spec, side, T) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var FV = FieldView;
		if (spec.returns == null || spec.returns.length == 0) return null;
		var line = new sw.JPanel(new awt.BorderLayout(0, 4));
		line.setBackground(side.bg);
		var lab = new sw.JLabel(FV.str(spec.returnsLabel));
		lab.setFont(new awt.Font("SansSerif", awt.Font.BOLD, 13));
		line.add(lab, awt.BorderLayout.NORTH);
		var list = [], row = [];
		for (var k = 0; k < spec.returns.length; k++) {
			var it = spec.returns[k];
			var b = side.button(FV.str(it.label), 0, 13, 10);
			if (FV.str(it.tip) != "") b.setToolTipText(FV.str(it.tip));
			row.push(b);
			T.buttons["return" + k] = b;
			list.push({ button: b, answer: FV.str(it.answer) });
		}
		line.add(side.wrapped(row), awt.BorderLayout.CENTER);
		return { line: line, list: list };
	},

	/* A setting's block in the column: rows stacked, its name in bold on the
	 * first (named), what it was last drawn at in amber (drawnLabel, as wide as
	 * the widest of words, so nothing moves)
	 */
	block: function(bg, rows) {
		var sw = Packages.javax.swing;
		var p = new sw.JPanel();
		p.setLayout(new sw.BoxLayout(p, sw.BoxLayout.Y_AXIS));
		p.setBackground(bg);
		for (var k = 0; k < rows.length; k++) {
			if (rows[k] == null) continue;
			rows[k].setAlignmentX(0);
			p.add(rows[k]);
		}
		return p;
	},
	named: function(text) {
		var lab = FieldView.label(FieldView.str(text));
		lab.setFont(BenchView.font(true, 13));
		return lab;
	},
	hinted: function(text, hintFont) {
		var hint = new Packages.javax.swing.JLabel(FieldView.str(text));
		hint.setFont(hintFont);
		hint.setForeground(new Packages.java.awt.Color(0x555555));
		return hint;
	},
	drawnLabel: function(words) {
		var awt = Packages.java.awt;
		var l = new Packages.javax.swing.JLabel("");
		l.setFont(new awt.Font("SansSerif", awt.Font.ITALIC, 12));
		l.setForeground(new awt.Color(0x8A5A00));
		var wide = 0;
		for (var k = 0; k < words.length; k++) {
			l.setText("" + words[k]);
			wide = Math.max(wide, l.getPreferredSize().width);
		}
		l.setPreferredSize(new awt.Dimension(wide | 0, l.getPreferredSize().height | 0));
		l.setText("");
		return l;
	},
	// One row: west at its left, east at its right, middle (or null) between them
	across: function(bg, west, middle, east) {
		var awt = Packages.java.awt;
		var p = new Packages.javax.swing.JPanel(new awt.BorderLayout(8, 0));
		p.setBackground(bg);
		p.add(west, awt.BorderLayout.WEST);
		if (middle != null) p.add(middle, awt.BorderLayout.CENTER);
		if (east != null) p.add(east, awt.BorderLayout.EAST);
		return p;
	},

	/* One slider (spec.pane.sliders[k], def), three rows of the column: its
	 * label, "drawn at <value>" in amber while the slider is off the value
	 * drawn, and the value it is at (def.digits decimals and def.unit, or
	 * def.zero's words at the first position), each as wide as the widest it can
	 * show so nothing moves; the slider over def.values' positions, snapping to
	 * each and opening at def.at; the hint. def.tip is the label's and the
	 * slider's tooltip. Returns { line, box, text, key, at, value(), moved(),
	 * drawnAt(k) }.
	 */
	slider: function(def, bg, hintFont) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var FV = FieldView;
		var vals = def.values;
		var n = vals.length;
		var at = Math.round(def.at);
		if (!(at >= 0)) at = 0;
		if (at > n - 1) at = n - 1;
		var digits = (def.digits != null) ? Math.round(def.digits) : 2;
		var unit = FV.str(def.unit);
		var words = function(k) {
			if (k == 0 && FV.str(def.zero) != "") return FV.str(def.zero);
			return Number(vals[k]).toFixed(digits) + unit;
		};
		var drawnWords = function(k) { return "drawn at " + words(k); };
		var lab = this.named(def.label);
		var box = new sw.JSlider(0, Math.max(1, n - 1), at);
		box.setBackground(bg);
		box.setMinorTickSpacing(1);
		box.setPaintTicks(true);
		box.setSnapToTicks(true);
		if (FV.str(def.tip) != "") {
			lab.setToolTipText(FV.str(def.tip));
			box.setToolTipText(FV.str(def.tip));
		}
		var text = this.named("");
		var wide = 0, all = [];
		for (var k = 0; k < n; k++) {
			text.setText(words(k));
			wide = Math.max(wide, text.getPreferredSize().width);
			all.push(drawnWords(k));
		}
		text.setPreferredSize(new awt.Dimension(wide | 0, text.getPreferredSize().height | 0));
		text.setHorizontalAlignment(sw.SwingConstants.RIGHT);
		var hint = this.hinted(def.hint, hintFont);
		var drawn = this.drawnLabel(all);
		drawn.setHorizontalAlignment(sw.SwingConstants.RIGHT);
		var line = this.block(bg, [this.across(bg, lab, drawn, text), box, this.across(bg, hint, null, null)]);
		var o = { line: line, box: box, text: text, hint: hint, drawn: drawn, key: ("" + def.key).replace(/[^A-Za-z0-9]/g, ""), at: at,
			value: function() { return Number(vals[Math.min(box.getValue(), n - 1)]); },
			moved: function() { return box.getValue() != o.at; } };
		var show = function() {
			text.setText(words(box.getValue()));
			drawn.setText(o.moved() ? drawnWords(o.at) : "");
		};
		box.addChangeListener(new sw.event.ChangeListener({ stateChanged: function(e) { show(); } }));
		show();
		// A kept pane drawn again (T.update): the position it was drawn at, and the slider there
		o.drawnAt = function(k) {
			o.at = Math.max(0, Math.min(n - 1, Math.round(k)));
			box.setValue(o.at);
			show();
		};
		return o;
	},

	/* One number to type (spec.pane.fields[k], def), two rows of the column: its
	 * label, the box at def.value, its unit, and at the right the button beside
	 * it (def.show and def.hide, its two sets of words; made by the caller, added
	 * here when given); then the hint, and "drawn at <value>" in amber while what
	 * is typed is a number other than the one drawn. Only a plain decimal counts
	 * as typed: anything else, blank included, is as if nothing were typed, and
	 * the next render puts the drawn value back. Comparing numbers, so 300
	 * against a drawn 300.0 has not moved and the value saved keeps its own
	 * precision. Returns { line, box, key, text(), moved(), drawnAt(text) }.
	 */
	field: function(def, bg, hintFont, beside) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var FV = FieldView;
		var PLAIN = /^[+-]?([0-9]+[.]?[0-9]*|[.][0-9]+)$/;
		var unit = FV.str(def.unit);
		var lab = this.named(def.label);
		var box = new sw.JTextField(FV.str(def.value), 6);
		box.setFont(new awt.Font("SansSerif", awt.Font.PLAIN, 13));
		if (FV.str(def.tip) != "") {
			lab.setToolTipText(FV.str(def.tip));
			box.setToolTipText(FV.str(def.tip));
		}
		var hint = this.hinted(def.hint, hintFont);
		var drawn = this.drawnLabel(["drawn at 999999.9 " + unit]);
		drawn.setHorizontalAlignment(sw.SwingConstants.RIGHT);
		var typed = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
		typed.setBackground(bg);
		var o = { line: null, box: box, drawn: drawn, hint: hint, unit: FV.label(unit), key: ("" + def.key).replace(/[^A-Za-z0-9]/g, ""), shown: FV.str(def.value),
			text: function() {
				var t = ("" + box.getText()).replace(/^\s+|\s+$/g, "");
				return PLAIN.test(t) ? t : "";
			},
			moved: function() {
				var t = o.text();
				return t != "" && Number(t) != Number(o.shown);
			} };
		typed.add(box);
		typed.add(sw.Box.createHorizontalStrut(5));
		typed.add(o.unit);
		// Level with the button's middle
		if (beside != null) typed.getLayout().setVgap(Math.max(0, Math.floor((beside.getPreferredSize().height - typed.getPreferredSize().height) / 2)) | 0);
		o.line = this.block(bg, [this.across(bg, lab, typed, beside), sw.Box.createVerticalStrut(3), this.across(bg, hint, null, drawn)]);
		var show = function() { drawn.setText(o.moved() ? "drawn at " + o.shown + " " + unit : ""); };
		box.getDocument().addDocumentListener(new sw.event.DocumentListener({
			insertUpdate: function(e) { show(); },
			removeUpdate: function(e) { show(); },
			changedUpdate: function(e) { show(); } }));
		// A kept pane drawn again (T.update): the value it was drawn at, and the box at it
		o.drawnAt = function(text) {
			o.shown = "" + text;
			box.setText(o.shown);
			show();
		};
		return o;
	},

	/* One dropdown (spec.pane.choices[k], def), three rows of the column: its
	 * label, the box over def.items opening at def.index, then "drawn at <item>"
	 * in amber while it is off the item drawn, its room kept so nothing moves.
	 * def.tip is the label's and the box's tooltip. Returns { line, box, drawn,
	 * key, at, moved(), drawnAt(k) }.
	 */
	choice: function(def, bg) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var FV = FieldView;
		var n = def.items.length;
		var within = function(k) { return Math.max(0, Math.min(n - 1, Math.round(k))); };
		var lab = this.named(def.label);
		var box = new sw.JComboBox(SmartRound.strings(def.items));
		box.setFont(new awt.Font("SansSerif", awt.Font.PLAIN, 13));
		box.setSelectedIndex(within(def.index) | 0);
		if (FV.str(def.tip) != "") {
			lab.setToolTipText(FV.str(def.tip));
			box.setToolTipText(FV.str(def.tip));
		}
		var drawnWords = function(k) { return "drawn at " + FV.str(def.items[k]); };
		var all = [];
		for (var k = 0; k < n; k++) all.push(drawnWords(k));
		var drawn = this.drawnLabel(all);
		var line = this.block(bg, [this.across(bg, lab, null, null), sw.Box.createVerticalStrut(3), box, this.across(bg, drawn, null, null)]);
		var o = { line: line, box: box, drawn: drawn, key: ("" + def.key).replace(/[^A-Za-z0-9]/g, ""), at: within(def.index),
			moved: function() { return box.getSelectedIndex() != o.at; } };
		var show = function() { drawn.setText(o.moved() ? drawnWords(o.at) : ""); };
		box.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) { show(); } }));
		// A kept pane drawn again (T.update): the item it was drawn at, and the box at it
		o.drawnAt = function(k) {
			o.at = within(k);
			box.setSelectedIndex(o.at | 0);
			show();
		};
		return o;
	},

	/* The button that shows or hides the size circle: def.show's words while it is
	 * hidden, def.hide's while it is shown, as wide as the wider so the line does
	 * not move. Hidden when a window opens. A view, as Hide object mask is: it saves
	 * nothing, answers nothing and needs no render.
	 */
	discButton: function(def, S, redraw, side) {
		var FV = FieldView;
		var showWords = FV.str(def.show), hideWords = FV.str(def.hide);
		var b = side.button(hideWords, 0, 13, 10);
		var d = b.getPreferredSize();
		b.setText(showWords);
		var d2 = b.getPreferredSize();
		b.setPreferredSize(new Packages.java.awt.Dimension(Math.max(d.width, d2.width) | 0, Math.max(d.height, d2.height) | 0));
		S.disc = false;
		b.addActionListener(new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) {
			S.disc = !S.disc;
			b.setText(S.disc ? hideWords : showWords);
			redraw();
		} }));
		return b;
	},

	/* The preview's column (FieldSide), top to bottom: the settings, every
	 * slider, number, dropdown and toggle; Re-render masks, which draws them,
	 * with the status line under it, then View new image and View many images;
	 * the view; and at the foot the ways back and Accept
	 */
	column: function(side, spec, T, S) {
		var awt = Packages.java.awt;
		var R = SmartRound, FV = FieldView;
		var bg = side.bg, K = side.look;
		var hintFont = new awt.Font("SansSerif", awt.Font.PLAIN, 12);
		var redraw = function() { T.redraw(); };
		var apart = K.close ? 6 : 12;
		T.buttons = {};
		T.sliders = [];
		for (var sm = 0; sm < spec.pane.sliders.length; sm++) {
			var S1 = this.slider(spec.pane.sliders[sm], bg, hintFont);
			side.add(S1.line, apart);
			T.sliders.push(S1);
		}
		T.typed = [];
		var paneFields = (spec.pane.fields != null) ? spec.pane.fields : [];
		for (var fm = 0; fm < paneFields.length; fm++) {
			var fdef = paneFields[fm], fBeside = null;
			if (FV.str(fdef.show) != "") {
				fBeside = this.discButton(fdef, S, redraw, side);
				T.buttons["disc" + fm] = fBeside;
			}
			var F1 = this.field(fdef, bg, hintFont, fBeside);
			side.add(F1.line, apart);
			T.typed.push(F1);
		}
		T.picks = [];
		var paneChoices = (spec.pane.choices != null) ? spec.pane.choices : [];
		for (var cm = 0; cm < paneChoices.length; cm++) {
			var C1 = this.choice(paneChoices[cm], bg);
			side.add(C1.line, apart);
			T.picks.push(C1);
		}
		side.add(R.toggles(T, spec, bg, 6, K.pad), 6);

		// The preview's own presses, and the status line under the one that draws
		side.rule();
		T.buttons.rerender = side.add(side.button(spec.labels.rerender, R.BLUE, 15));
		T.status = FV.status([spec.pane.moved, spec.labels.busy, spec.labels.busyNext, spec.labels.busyMany], FieldSide.W, bg);
		side.add(T.status.label, 5);
		T.buttons.next = side.button(spec.labels.next, 0, 14, 8);
		T.buttons.many = side.button(spec.labels.many, 0, 14, 8);
		side.add(side.pair([T.buttons.next, T.buttons.many]), 5);

		// The view: the object mask and the brightness, which change nothing saved
		side.rule();
		T.buttons.mask = side.add(FV.maskButton(spec, S, redraw, K.pad));
		T.buttons.darker = side.button(spec.labels.darker, 0, 13, 10);
		T.buttons.brighter = side.button(spec.labels.brighter, 0, 13, 10);
		T.buttons.reset = side.button(spec.labels.reset, 0, 13, 10);
		side.table([{ label: "Brightness", parts: [T.buttons.darker, T.buttons.brighter, T.buttons.reset] }]);

		// Leaving: the ways back, then Accept
		T.ways = this.returnsLine(spec, side, T);
		if (T.ways != null) side.foot(T.ways.line);
		T.buttons.done = side.button(spec.labels.done, R.GREEN, 17, 8);
		side.foot(T.buttons.done, K.rule);
	},

	build: function(spec, M) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var V = BenchView;
		var FV = FieldView;
		var G = FieldGrid;
		var self = this;
		if (M == null) M = G.model(spec);
		var T = FV.state(spec);
		var dlg = FV.frame(T, spec.title);
		var bg = new awt.Color(V.BG);
		var S = G.state(spec, M);
		T.S = S;
		T.M = M;
		var aspect = FV.aspect(M.F);
		var W = FieldSide.beside(spec, bg, function(w, h) { return G.layout(spec, spec.panels.length, w, h, aspect); },
			function(side, L) { self.column(side, spec, T, S); });
		var L = W.L;
		T.L = L;
		FV.centre(L, L.width, W.h);
		var status = T.status;
		var bDown = T.buttons.darker, bUp = T.buttons.brighter, bReset = T.buttons.reset;
		var pic = new sw.JLabel(new sw.ImageIcon(G.render(spec, M, L, S)));
		T.view = pic;
		var redraw = function() {
			T.events.redrawn++;
			pic.setIcon(new sw.ImageIcon(G.render(spec, M, L, S)));
		};
		T.redraw = redraw;
		/* The answer. A kept pane (T.queue, FieldPaneLive) puts it on its queue
		 * instead, and on a press it stays up for (Re-render masks, View new
		 * image, View many images) waits greyed, its busy line that press's
		 * (FieldPane.busyFor), until T.update.
		 */
		var finish = function(label) {
			if (T.answer != null) return;
			T.answer = self.answers(T, label);
			if (T.queue != null) {
				var bt = self.busyFor(spec, label);
				if (bt != "") T.busy(true, bt);
				T.queue.put("" + T.answer);
				return;
			}
			T.reply.set("" + T.answer);
			T.latch.countDown();
		};
		var refuse = function(line) {
			S.warn = "" + line;
			status.say(S.warn, false);
			T.events.refused++;
		};
		var greys = function() {
			bDown.setEnabled(S.bright > S.first);
			bUp.setEnabled(S.bright < S.last);
			bReset.setEnabled(S.bright != 0);
		};
		T.greys = greys;
		greys();
		/* A KEPT PANE BETWEEN RENDERS AND FIELDS (FieldPaneLive). T.busy(true,
		 * text): every control off and text (labels.busy when none) in the
		 * status line while the macro draws again or opens the next field;
		 * T.busy(false) puts them back, the brightness as its presses allow.
		 * T.update(s2, M2): the new render into this window, its panel and its
		 * legend, the positions the sliders were drawn at, ready for the next
		 * press. A render of another field (another source) brings its picture
		 * and its brightness ladder too, fitted into the same box: the window
		 * keeps its size and place, and a field of another shape is centred in
		 * it, the dark round it. The sliders keep their positions and steps (the
		 * ranges are the preview's, measured once).
		 */
		T.busy = function(on, text) {
			S.busy = on;
			S.warn = on ? FV.str((text != null) ? text : spec.labels.busy) : "";
			status.say(S.warn, true);
			for (var bk in T.buttons) {
				if (T.buttons[bk] != null) T.buttons[bk].setEnabled(!on);
			}
			for (var bs = 0; bs < T.sliders.length; bs++) T.sliders[bs].box.setEnabled(!on);
			for (var bt = 0; bt < T.typed.length; bt++) T.typed[bt].box.setEnabled(!on);
			for (var bc = 0; bc < T.picks.length; bc++) T.picks[bc].box.setEnabled(!on);
			if (!on) greys();
			redraw();
		};
		T.update = function(s2, M2) {
			var another = Math.round(s2.source) != Math.round(spec.source);
			spec.panels = s2.panels;
			M.colours = M2.colours;
			M.shapes = M2.shapes;
			M.legend = M2.legend;
			if (another) {
				spec.source = s2.source;
				spec.lo = s2.lo;
				spec.hi = s2.hi;
				spec.zero = s2.zero;
				M.F = M2.F;
				S.cache = {};
				S.zero = (s2.zero != null) ? s2.zero : 0;
				S.first = -S.zero;
				S.last = (s2.lo != null) ? s2.lo.length - 1 - S.zero : 0;
				S.bright = (s2.bright != null) ? Math.round(s2.bright) : 0;
				if (S.bright < S.first) S.bright = S.first;
				if (S.bright > S.last) S.bright = S.last;
				T.events.fields++;
			}
			if (s2.pane != null) {
				for (var su = 0; su < T.sliders.length && su < s2.pane.sliders.length; su++) T.sliders[su].drawnAt(s2.pane.sliders[su].at);
				if (s2.pane.fields != null) {
					for (var fu = 0; fu < T.typed.length && fu < s2.pane.fields.length; fu++) T.typed[fu].drawnAt(FV.str(s2.pane.fields[fu].value));
				}
				if (s2.pane.choices != null) {
					for (var cu = 0; cu < T.picks.length && cu < s2.pane.choices.length; cu++) T.picks[cu].drawnAt(s2.pane.choices[cu].index);
				}
			}
			spec.discPx = s2.discPx;
			if (s2.toggles != null) {
				for (var tu = 0; tu < T.toggles.length && tu < s2.toggles.length; tu++) T.toggles[tu].drawnAt(s2.toggles[tu].on);
			}
			T.answer = null;
			T.busy(false);
			// Another field: the window comes to the front, as a new one would
			if (another && dlg.isVisible()) {
				dlg.setAlwaysOnTop(true);
				dlg.toFront();
				dlg.setAlwaysOnTop(false);
			}
		};
		FV.on(T.buttons.rerender, function() { finish(spec.labels.rerender); });
		FV.on(T.buttons.next, function() { finish(spec.labels.next); });
		FV.on(T.buttons.many, function() { finish(spec.labels.many); });
		// What is accepted is what was drawn
		FV.on(T.buttons.done, function() {
			if (T.sliders.some(function(s) { return s.moved(); }) || T.typed.some(function(f) { return f.moved(); }) || T.picks.some(function(c) { return c.moved(); }) || T.toggles.some(function(t) { return t.moved(); })) refuse(FV.str(spec.pane.moved));
			else finish(spec.labels.done);
		});
		if (T.ways != null) {
			for (var rk = 0; rk < T.ways.list.length; rk++) {
				(function(it) { FV.on(it.button, function() { finish(it.answer); }); })(T.ways.list[rk]);
			}
		}
		FV.on(bDown, function() { if (S.bright > S.first) { S.bright--; greys(); redraw(); } });
		FV.on(bUp, function() { if (S.bright < S.last) { S.bright++; greys(); redraw(); } });
		FV.on(bReset, function() { if (S.bright != 0) { S.bright = 0; greys(); redraw(); } });
		// A click on the panel marks nothing
		T.click = function(x, y) {};
		dlg.setContentPane(FieldSide.root(T, bg, W.side, pic, W.h));
		dlg.getRootPane().setDefaultButton(T.buttons.rerender);
		dlg.pack();
		return T;
	}
};

/* THE ROUND (GdShowPainted, the Smart settings block's painted round).
 *
 * THE SPEC: kind "round", title, note, warning ("" none), source (the field's
 * ImagePlus ID), lo, hi, zero, bright (SmartRound's brightness ladder),
 * panels: [{ current (true for the current settings), mask (an outline mask's
 * ID), objects, pixels }], discPx (the size cutoff the outlines were rendered
 * with, in field pixels; read, not drawn), mark, markKind (the mark to open with, after View
 * many images; -1 and 0 for none), smooth, sizes, size, hintSmooth, unitSize
 * (the outline settings: Smoothing's text as the macro formats it, the Minimum
 * object size names and the current one's index, and the text after each;
 * Fill holes is not a setting), globalPct and hintGlobal (Global intensity's text and
 * the text after it, on a row of its own above them; the cell search alone
 * sends them), noMark, noGreen (the red lines of a refusal), labels: {
 * refine, next, done, many, brighter, darker, reset, signal and disc (read,
 * not drawn), current, outline (the colour
 * dropdown's label), marks: ["", Refine, Refine upwards, Refine downwards],
 * or the search's own names for the same three (the block's GdMarkNames) },
 * outlines: [{ name, rgb }] (the outline colours offered) and outline (the one
 * to open on), returns and returnsLabel (the search's ways back: the label,
 * "Return to:", and a grey button for each of returns: [{ label, answer, tip
 * }], at the foot of the column above Accept, each answered as
 * button=<answer> and needing no mark, its tip its tooltip; absent or [] for
 * none: FieldPane.returnsLine), center, x, y, scripted ("" for the operator;
 * anything else is returned as it stands, with no window built).
 *
 * A SEARCH WITH NO OUTLINE SETTINGS (Image processing's splitting search and
 * nucleus step) adds, through its own spec fields: edits: false (no Smoothing
 * or Minimum object size line, and no smooth=, size= in the answer); cycle: 1 (a click marks Refine only, the splitting search's;
 * 3, the default, steps through upwards and downwards too, the nucleus step's
 * Split more and Split less); roundNote and roundNoMark (its own words for
 * note and noMark); colours: true (each panel's objects outlined in colours
 * of their own, no Outline color dropdown); hideMask and showMask (the object
 * mask button's two labels; every round has the button, answering nothing,
 * with FieldView's own words when these are absent); choice: { key, label,
 * items, index, moved } (a dropdown of its own, first of the settings, the
 * nucleus path's Nuclei at the image edge, answered as
 * <key>=<index> with every press; it applies from the next round, so Accept
 * is refused with the line moved while it differs from index); fill: true
 * (each panel's mask filled, opaque, in the Outline color, where it is
 * otherwise outlined: small
 * objects reading better filled; colours: true wins over it); objectView
 * (FieldView.objectButton: each object filled in a color of its own at a press,
 * answered as objectview=<1 or 0> with every press). A spec without them is the
 * cell search's round, unchanged.
 *
 * A SEARCH JUDGED INSIDE A REGION (Subcellular compartments' nucleus search,
 * on one cell) adds region: a 0/255 mask's ImagePlus ID, the cell, whose edge
 * every box draws one pixel wide in yellow (FieldView.edge), under the
 * outlines and kept when they are hidden.
 *
 * A SEARCH WITH OUTLINE SETTINGS OF ITS OWN (the nucleus search's Smoothing
 * and Roundness) adds fields: [{ key, label, value, hint, columns }], and
 * edits not false: a row each in place of Smoothing and Minimum object size,
 * a label, a text field opening on value (columns wide, 5 if none) and the
 * hint, its unit after the field and the rest under it; each answered as <key>=<text> (the key's letters and
 * digits) in place of smooth= and size=. A spec without fields is the cell
 * search's line, unchanged.
 *
 * A SEARCH CARRYING SETTINGS IT DOES NOT VARY (the cell search's Remove isolated
 * nuclei and Neighbors meet at dim edges) adds toggles
 * (SmartRound.toggles): buttons a click flips, stacked under the settings, each
 * answered as <key>=<1 or 0> with every press.
 *
 * A SEARCH JUDGED MAGNIFIED adds lens: { zoom, at,
 * objectPx } (FieldView's THE LENS): square panels of one square of the field,
 * magnified, a drag on a panel moving the square. The Magnification dropdown
 * is the last of the view's rows, and under it in the column is the whole
 * field, where a press or a drag moves the square too. Answered as zoom=<level> and lens=<x>,<y> with every press.
 * colours: true wins over it, and a pane has none.
 *
 * A PANE, NOT A SEARCH (Image processing's segmentation preview, spec.pane):
 * built by FieldPane, whose head gives its spec and answer, and kept up across
 * Re-render masks by FieldPaneLive.
 *
 * THE ANSWER, lines joined by "\n": button=, mark= (the panel marked, 0-based,
 * -1 none), kind= (1 Refine, 2 upwards, 3 downwards, 0 none), bright=,
 * smooth=, size= (by position) or each field's <key>=, global= (with globalPct), outline= (the colour, by position), zoom= and lens= (with lens). CANCEL when closed, HEADLESS with no screen.
 * Refine current image needs a mark and Accept a Refine mark; either refused
 * puts its red line in the status line under the note, and the window stays up.
 * The pages are the window's own: nothing about them is answered. Enter is Refine
 * current image.
 */
var FieldRound = {
	show: function(spec) {
		if (("" + spec.scripted) != "") return "" + spec.scripted;
		this.own(spec);
		if (spec.pane != null) return FieldPaneLive.show(spec);
		var M = FieldGrid.model(spec);
		return SmartRound.run(spec, function(s) { return FieldGrid.build(s, M); }, this.focus(spec));
	},
	// A pane is the segmentation preview's own window (FieldPane)
	build: function(spec) { this.own(spec); return (spec.pane != null) ? FieldPane.build(spec, null) : FieldGrid.build(spec, null); },
	// A search's own words in place of the block's
	own: function(spec) {
		if (spec.roundNote != null) spec.note = spec.roundNote;
		if (spec.roundNoMark != null) spec.noMark = spec.roundNoMark;
	},
	// The button Enter starts on: Re-render masks on a pane, Refine current image on a round
	focus: function(spec) { return (spec.pane != null) ? "rerender" : "refine"; },
	/* Whether an answer is one a kept pane stays up for: Re-render masks, View
	 * new image or View many images (FieldPane.busyFor)
	 */
	kept: function(answer, spec) {
		var a = "" + answer, k = [spec.labels.rerender, spec.labels.next, spec.labels.many];
		for (var i = 0; i < k.length; i++) {
			if (FieldView.str(k[i]) != "" && a.indexOf("button=" + FieldView.str(k[i]) + "\n") == 0) return true;
		}
		return false;
	}
};

/* ONE PANE KEPT UP FOR THE WHOLE PREVIEW (the window does not close and reopen
 * every time a new image has to be re-rendered). Re-render masks, View new
 * image and View many images answer the macro and leave the window up,
 * greyed (T.busy, its line the press's), while the macro draws again, opens
 * the next field or shows other fields; the macro's next showing of a pane
 * finds it and puts the new render in (T.update), of the same field or
 * another, and the window waits on its queue again. Any other press closes
 * it, as does closing it, greyed or not (CANCEL). spec.fresh true, the
 * preview's first showing, closes any pane left up and opens a new one.
 * say(text) puts a busy line on it while the macro works (another field
 * opening, View many images up); close() closes it when the preview ends
 * with it up, answering CANCEL when the operator had closed it meanwhile.
 *
 * EVERY eval STARTS FROM NOTHING [rulebook], so what a later eval reaches is Java,
 * in ImageJ's object store under PROP: a HashMap of the frame, the queue its
 * presses put answers on (a LinkedBlockingQueue), and update and say,
 * Consumers the first eval made, which take the new spec as JSON or the line
 * and call that eval's own functions [rulebook: What an eval builds outlives it].
 * update runs on the caller's thread, the macro's, so it reads the new masks
 * there, as show() does, and changes the window on the event thread.
 */
var FieldPaneLive = {
	PROP: "fluoromap.segmentation.pane",

	show: function(spec) {
		var IJ = Packages.ij.IJ;
		var live = IJ.getProperty(this.PROP);
		if (live != null && spec.fresh === true) {
			this.drop(live);
			live = null;
		}
		if (live != null) {
			if (live.get("frame").isDisplayable()) live.get("update").accept(JSON.stringify(spec));
			return this.next(live, spec);
		}
		if (Packages.java.awt.GraphicsEnvironment.isHeadless()) return "HEADLESS";
		var sw = Packages.javax.swing;
		var M = FieldGrid.model(spec);
		var queue = new Packages.java.util.concurrent.LinkedBlockingQueue();
		var box = { T: null };
		sw.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function() {
			var T = FieldPane.build(spec, M);
			T.queue = queue;
			box.T = T;
			SmartRound.place(T, spec, FieldRound.focus(spec));
		} }));
		var map = this.keep(box.T);
		IJ.setProperty(this.PROP, map);
		return this.next(map, spec);
	},

	// What a later eval reaches of the built pane T: its frame, its queue, update and say
	keep: function(T) {
		var sw = Packages.javax.swing;
		var map = new Packages.java.util.HashMap();
		map.put("frame", T.dialog);
		map.put("queue", T.queue);
		map.put("update", new Packages.java.util.function.Consumer({ accept: function(json) {
			var s2 = JSON.parse("" + json);
			FieldRound.own(s2);
			var M2 = FieldGrid.model(s2);
			sw.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function() { T.update(s2, M2); } }));
		} }));
		map.put("say", new Packages.java.util.function.Consumer({ accept: function(text) {
			sw.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function() { T.busy(true, "" + text); } }));
		} }));
		return map;
	},

	// The next press from the kept window: it stays up on the presses it is kept for, and goes otherwise
	next: function(live, spec) {
		var answer;
		try {
			answer = "" + live.get("queue").take();
		} catch (e) {
			// The macro was aborted while the window was up
			answer = "CANCEL";
		}
		if (!FieldRound.kept(answer, spec)) this.drop(live);
		return answer;
	},

	// A busy line on the kept window, while the macro works with it up; nothing when none is up
	say: function(text) {
		var live = Packages.ij.IJ.getProperty(this.PROP);
		if (live == null || !live.get("frame").isDisplayable()) return "";
		live.get("say").accept("" + text);
		return "";
	},

	/* The kept window closed when the preview ends with it up (View many
	 * images' Accept, the fields run out): CANCEL when the operator closed it
	 * meanwhile, so the run stops as on any other closing; "" otherwise
	 */
	close: function() {
		var live = Packages.ij.IJ.getProperty(this.PROP);
		if (live == null) return "";
		var out = "", q = live.get("queue"), a = q.poll();
		while (a != null) {
			if (("" + a) == "CANCEL") out = "CANCEL";
			a = q.poll();
		}
		this.drop(live);
		return out;
	},

	// The kept window closed, and forgotten
	drop: function(live) {
		var frame = live.get("frame");
		Packages.javax.swing.SwingUtilities.invokeLater(new Packages.java.lang.Runnable({ run: function() { frame.dispose(); } }));
		Packages.ij.IJ.setProperty(this.PROP, null);
	}
};

/* THE SMALLEST CELL AREA (GdPickSizePanels): a panel per size, its disc in the
 * top left corner at the field's scale, the field behind every one alike, and
 * no signal box (each panel is the signal). A click chooses a panel, framed
 * green; the button takes it.
 *
 * THE SPEC: kind "sizes", title, note, warning, source, lo, hi, zero, bright
 * (the brightness the round screens are at; no buttons here), panels: [{
 * label, px (the disc's area in field pixels), value (optional: the size as
 * the typed-size field shows it) }], size (the panel chosen to start with, -1
 * for none), noGreen, labels: { done }, center, x, y, scripted.
 * custom (optional; every size screen's, GdSizeCustom): { label, field, unit,
 * button, value (the size drawn on the custom panel to start with, "" for
 * none), area (one pixel's area), at (the custom panel's place, 0 when
 * absent: Cellpose's is first, the Smart settings block's last, so every
 * size keeps its panel), bad (the red line for a size that is no plain
 * decimal above 0), first (for the custom panel chosen with no size drawn, or
 * a size typed and not drawn) }: panel at is then the custom panel, its px 0
 * until a size is drawn. The field shows the chosen panel's size as the
 * window opens and on every click: a size panel's value, the custom panel's
 * size drawn. region (optional): a 0/255 mask's ID, its edge drawn on every
 * panel as a round draws it. lens (optional, as on a
 * round): FieldView's THE LENS, the panels square and magnified, each disc at
 * its panel's scale on a dark plate, Magnification and the whole field in the
 * column under the typed size.
 *
 * THE ANSWER: button=, size= (the panel chosen), custom= (the size drawn on
 * the custom panel, "" for none, only with spec.custom), zoom= and lens=
 * (with spec.lens). CANCEL, HEADLESS.
 */
var FieldSizes = {
	show: function(spec) {
		if (("" + spec.scripted) != "") return "" + spec.scripted;
		var M = FieldGrid.model(spec);
		return SmartRound.run(spec, function(s) { return FieldGrid.build(s, M); }, "done");
	},
	build: function(spec) { return FieldGrid.build(spec, null); }
};

/* VIEW MANY IMAGES (GuidedViewMany, Image processing's): one setting on several fields, each whole,
 * fitted, its outline and size disc drawn. A click marks a field Refine, framed
 * green as a round marks a panel, and a click on another moves the mark; Refine
 * selected image makes the marked field the one the search works on, and
 * Accept outlines takes the setting shown as it is, since this is often the
 * last look before finishing. With labels.close, Close window and the window's
 * own x go back to the window it was opened from; without
 * it closing the window answers CANCEL. Blind: a field is numbered, never named.
 *
 * THE SPEC: title, note (the setting shown, in words), fields: [{ label,
 * source, lo, hi, mask, objects, pixels, discPx, region (optional: the
 * field's cell as a 0/255 mask's ID, its edge drawn as the round draws
 * spec.region) }], noPick (the red line for
 * Refine selected image with no field marked), outlines and outline (as the
 * round's), labels: { others, refine, done, mark (the marked field's tab),
 * outline, close (optional: the button above Accept that closes this window
 * alone, and what its x answers) }, colours, fill, objectView, hideMask, showMask (as the round's), bare (true: no
 * note, the refusal in a status line under the buttons it is about, and Accept
 * at 17 pt, the segmentation preview's), lens: { zoom,
 * objectPx } (FieldView's THE LENS: square boxes, each field's own square
 * started where its objects are densest and moved by a drag on it, the
 * Magnification dropdown last of the view's rows), center, x, y, scripted.
 *
 * THE ANSWER: button=, field= (the field marked, 0-based, -1 none), outline=,
 * objectview= (with spec.objectView), zoom= (with spec.lens). Refine
 * selected image needs a field marked, refused in red otherwise; Accept outlines,
 * Ten other images and Close window need nothing. CANCEL, HEADLESS. Enter is
 * Refine selected image.
 */
var FieldMany = {
	MAX_COLS: 5,

	model: function(spec) {
		var M = { fields: [], shapes: [], colours: [], regions: [] };
		var inColour = spec.colours === true;
		var coloured = inColour || FieldView.hasObjectView(spec);
		for (var k = 0; k < spec.fields.length; k++) {
			M.fields.push(FieldView.field(spec.fields[k].source, true));
			// Each field's region (fields[k].region; a measurement routine's cell), or none
			M.regions.push((spec.fields[k].region != null) ? FieldView.shape(spec.fields[k].region) : null);
			M.shapes.push(inColour ? null : FieldView.shape(spec.fields[k].mask));
			M.colours.push(coloured ? FieldView.colours(spec.fields[k].mask) : null);
		}
		return M;
	},

	/* The boxes, one per field, over as many pages as keep a field large enough to
	 * judge, or all on one with onePage (FieldView.grid); square with a lens
	 * (FieldView's THE LENS). Captions as a round's
	 */
	layout: function(spec, n, availW, availH, aspect, onePage) {
		var a = FieldView.lensOn(spec) ? 1 : aspect;
		var L = FieldView.grid(n, availW, availH, a, this.MAX_COLS, 1, onePage);
		if (L.bw < FieldView.CAP_ONE) L = FieldView.grid(n, availW, availH, a, this.MAX_COLS, 2, onePage);
		return L;
	},

	/* Field k's picture in a box w x h: whole, cached, or with a lens magnified,
	 * the field's own square (only its one-to-one field cached)
	 */
	picture: function(spec, M, S, k, w, h) {
		var F = M.fields[k];
		if (F == null) return null;
		if (FieldView.lensOn(spec) && S.zoom > 0 && S.lens[k] != null) {
			var ls = FieldView.lensSide(spec, F, w, S.zoom);
			return FieldView.lensPicture(F, BenchView.lensRect(F, S.lens[k], ls), w, h, spec.fields[k].lo, spec.fields[k].hi, S.cache, "f|" + k);
		}
		var key = k + "|" + w + "|" + h;
		if (S.cache[key] == null) S.cache[key] = FieldView.picture(F, w, h, spec.fields[k].lo, spec.fields[k].hi);
		return S.cache[key];
	},

	// Every field's square where its own objects are densest (FieldView.lensStart)
	placeLenses: function(spec, M, L, S) {
		S.lens = [];
		for (var k = 0; k < spec.fields.length; k++) {
			var F = M.fields[k];
			if (F == null) { S.lens.push(null); continue; }
			var ls = FieldView.lensSide(spec, F, L.bw, (S.zoom > 0) ? S.zoom : BenchView.DEFAULT_LEVEL);
			S.lens.push(FieldView.lensStart(F, spec.fields[k].mask, spec.fields[k].region, ls));
		}
	},

	// The fields of the page shown; every word around them is the column's
	render: function(spec, M, L, S) {
		var V = BenchView;
		var awt = Packages.java.awt;
		var H = FieldView.canvas(L);
		var g = H.g;
		for (var j = 0; j < spec.fields.length; j++) {
			if (!FieldView.shown(L, S, j)) continue;
			var B = L.boxes[j];
			var f = spec.fields[j];
			g.setColor(new awt.Color(V.VOID));
			g.fillRect(B.x | 0, B.y | 0, B.w | 0, B.h | 0);
			var P = this.picture(spec, M, S, j, B.w, B.h);
			if (P != null) {
				FieldView.drawPicture(g, P, B);
				FieldView.edge(g, M.regions[j], P, B);
				if (!S.hide) {
					if (spec.colours === true) FieldView.objects(g, M.colours[j], P, B);
					else if (S.objects === true) FieldView.objectsFilled(g, M.colours[j], P, B);
					else if (spec.fill === true) FieldView.filled(g, M.shapes[j], P, B, 0xFF000000 | FieldView.outlineRgb(spec, S));
					else FieldView.outline(g, M.shapes[j], P, B, FieldView.outlineRgb(spec, S));
				}
				FieldView.disc(g, f.discPx, P, B);
			}
			if (j == S.chosen) {
				g.setColor(new awt.Color(V.MARKS[1]));
				V.frame(g, B, V.BORDER);
				V.tab(g, B, FieldView.str(spec.labels.mark), V.MARKS[1], FieldGrid.MARK_INK[1]);
			}
			var cm = FieldView.counts(f.objects, f.pixels, M.fields[j]);
			FieldView.caption(g, FieldView.capLines([FieldView.str(f.label), cm[0] + ", " + cm[1]], L), B.x, B.w, L.caps[j]);
		}
		g.dispose();
		return H.img;
	},

	answers: function(T, pressed, field) {
		var z = FieldView.lensOn(T.spec) ? ("\nzoom=" + T.S.zoom) : "";
		return "button=" + pressed + "\nfield=" + field + "\noutline=" + T.S.outline + FieldView.objectAnswer(T.spec, T.S) + z;
	},

	/* Its column (FieldSide), top to bottom: the note and the red line, the pages;
	 * Refine selected image, then the button for other fields, the red line under
	 * them when there is no note (bare); the view; and Accept at the foot, larger
	 * when bare, as the preview's
	 */
	column: function(side, L, spec, T, S) {
		var R = SmartRound, FV = FieldView;
		var K = side.look;
		var bare = FV.bare(spec);
		T.buttons = {};
		var noted = !bare && FV.str(spec.note) != "";
		T.status = FV.status([spec.noPick], FieldSide.W, side.bg);
		if (noted) {
			side.add(side.words(spec.note, K.note, BenchView.INK));
			side.add(T.status.label);
		}
		if (L.pages > 1) FV.pager(side, T, spec.fields.length, "Images");
		T.buttons.refine = side.add(side.button(spec.labels.refine, R.BLUE, 15), K.rule);
		T.buttons.others = side.add(side.button(spec.labels.others, 0, 14), 6);
		if (!noted) side.add(T.status.label);
		side.rule();
		T.buttons.mask = side.add(FV.maskButton(spec, S, function() { T.redraw(); }, K.pad));
		var bObjects = FV.objectButton(spec, T, S, K.pad);
		if (bObjects != null) {
			T.buttons.objectView = bObjects;
			side.add(bObjects, 6);
		}
		var view = [];
		var oBox = (spec.colours !== true) ? FV.outlineBox(spec, S, function() { T.redraw(); }) : null;
		if (oBox != null) {
			T.outline = oBox;
			oBox.setEnabled(!S.objects);
			view.push({ label: FV.str(spec.labels.outline), parts: [oBox] });
		}
		if (FV.lensOn(spec)) {
			T.zoom = FV.zoomBox(spec, S, function() { T.rezoom(); });
			view.push({ label: FV.ZOOM_LABEL, parts: [T.zoom] });
		}
		side.table(view);
		var closes = FV.str(spec.labels.close) != "";
		if (closes) T.buttons.close = side.foot(side.button(spec.labels.close, 0, 14));
		T.buttons.done = side.button(spec.labels.done, R.GREEN, bare ? 17 : 15, 8);
		side.foot(T.buttons.done, closes ? K.rule : null);
	},

	build: function(spec, M) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var V = BenchView;
		var FV = FieldView;
		var self = this;
		if (M == null) M = this.model(spec);
		var T = FV.state(spec);
		var dlg = FV.frame(T, spec.title);
		var bg = new awt.Color(V.BG);
		var S = { cache: {}, chosen: -1, warn: "", page: 0, all: false, outline: FV.outlineAt(spec), hide: false, objects: FV.objectsAt(spec) };
		var lensMode = FV.lensOn(spec);
		if (lensMode) {
			S.zoom = FV.lensZoom(spec);
			S.lens = [];
		}
		T.S = S;
		T.M = M;
		var aspect = FV.aspect(M.fields[0]);
		var W = FieldSide.beside(spec, bg, function(w, h) { return self.layout(spec, spec.fields.length, w, h, aspect); },
			function(side, L) { self.column(side, L, spec, T, S); });
		var L = W.L;
		FV.centre(L, L.width, W.h);
		var LA = null;
		if (L.pages > 1) {
			LA = this.layout(spec, spec.fields.length, L.width, L.height, aspect, true);
			FV.centre(LA, L.width, L.height);
		}
		T.L = L;
		if (lensMode) this.placeLenses(spec, M, L, S);
		var view = new sw.JLabel(new sw.ImageIcon(this.render(spec, M, L, S)));
		T.view = view;
		var redraw = function() {
			T.events.redrawn++;
			view.setIcon(new sw.ImageIcon(self.render(spec, M, T.L, S)));
			T.pagesSay();
		};
		T.redraw = redraw;
		FV.pages(T, S, L, LA, function() { return S.chosen; });
		var finish = function(label, field) {
			if (T.answer != null) return;
			T.answer = self.answers(T, label, field);
			T.reply.set("" + T.answer);
			T.latch.countDown();
		};
		FV.on(T.buttons.others, function() { finish(spec.labels.others, -1); });
		if (T.buttons.close != null) {
			T.closed = function() { finish(spec.labels.close, -1); };
			FV.on(T.buttons.close, T.closed);
		}
		FV.on(T.buttons.refine, function() {
			if (S.chosen < 0) {
				S.warn = FV.str(spec.noPick);
				T.events.refused++;
				T.status.say(S.warn, false);
			} else {
				finish(spec.labels.refine, S.chosen);
			}
		});
		FV.on(T.buttons.done, function() { finish(spec.labels.done, -1); });
		T.click = function(x, y) {
			var k = FV.boxAt(T.L, S, x, y);
			if (k < 0) return;
			S.chosen = k;
			if (S.all) S.page = L.boxes[k].page;
			S.warn = "";
			T.status.say("", false);
			redraw();
		};
		if (lensMode) {
			/* Each field's square moves alone, by a drag on that field, and a new
			 * level keeps every centre (FieldView's THE LENS); T.pan and T.rezoom
			 * redraw at once, for a test
			 */
			var squareSide = function(k) { return FV.lensSide(spec, M.fields[k], T.L.bw, S.zoom); };
			var keep = function(k, c) { if (M.fields[k] != null) S.lens[k] = FV.lensKeep(M.fields[k], c, squareSide(k)); };
			var panFrom = null;
			T.pan = function(k, dx, dy) {
				var s = T.L.bw / squareSide(k);
				keep(k, [S.lens[k][0] - dx / s, S.lens[k][1] - dy / s]);
				redraw();
			};
			T.rezoom = function() {
				for (var k = 0; k < S.lens.length; k++) { if (S.lens[k] != null) keep(k, S.lens[k]); }
				redraw();
			};
			var later = FV.soon(redraw);
			FV.lensMouse(view, {
				box: function(x, y) { return FV.boxAt(T.L, S, x, y); },
				over: function(x, y) { return false; },
				zoomed: function() { return S.zoom > 0; },
				click: T.click,
				overAt: function(x, y) {},
				panStart: function(k) { panFrom = (S.lens[k] != null) ? [S.lens[k][0], S.lens[k][1]] : null; },
				pan: function(k, dx, dy) {
					if (panFrom == null) return;
					var s = T.L.bw / squareSide(k);
					keep(k, [panFrom[0] - dx / s, panFrom[1] - dy / s]);
					later();
				}
			});
		} else {
			FV.clickable(view, function(x, y) { return FV.boxAt(T.L, S, x, y) >= 0; }, T.click);
		}
		dlg.setContentPane(FieldSide.root(T, bg, W.side, view, W.h));
		dlg.getRootPane().setDefaultButton(T.buttons.refine);
		dlg.pack();
		return T;
	},

	show: function(spec) {
		if (("" + spec.scripted) != "") return "" + spec.scripted;
		var M = this.model(spec);
		return SmartRound.run(spec, function(s) { return FieldMany.build(s, M); }, "refine");
	}
};
