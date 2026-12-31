// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// FluoroMAP's measurement-routine windows, shown by Mito morphology and Puncta
// count. Four windows, the first two each built on the pattern of one in
// Setup's "Thresholding windows.js":
//
//   MeasurePreview.show(spec) a routine's manual preview: its settings beside
//   MeasurePreview.build(spec) its outline. On ThresholdPreview's pattern. Puncta
//                             count's is kept up across its renders by PreviewLive.
//   MeasureSetup.show(spec)   a routine's first screen: the channel or channels,
//   MeasureSetup.build(spec)  then how the settings are found. On
//                             MethodChoice's pattern.
//   BenchRound.show(spec)     the Smart settings bench: two cells, a column per
//   BenchRound.build(spec)    setting, marked by clicking. The block's
//                             GdShowBench. One painted picture, each row's own
//                             controls over it and the rest in a strip under it.
//                             Kept up across its renders by BenchLive, as the
//                             segmentation preview's pane is by FieldPaneLive.
//   BenchMany.show(spec)      View many cells: one setting on several cells,
//   BenchMany.build(spec)     for looking only. The block's GdBenchMany.
//
// show() puts the window up, waits on it and returns its answers as text;
// build() does everything but showing it, so a test can drive the same objects.
// MeasureWindows, next, holds what the windows share. BenchView, which draws the
// two bench windows' pictures and is not a window, is in "Thresholding
// windows.js", where Setup's field windows draw with it too.
//
// NOT STANDALONE. This file is evaluated AFTER "Thresholding windows.js", in one
// eval: it uses SmartRound's button, section, strings and run (the window's
// placement, its raise and its wait), BenchView, and FieldView and FieldSide (the
// column of controls left of the pictures, the pages, the room on screen). See GdWindowsLoad and GdWindowsCall in the
// Smart settings block, which every routine that shows these windows carries.
//
// A WINDOW OF ITS OWN, a JFrame with ImageJ's icon, never a dialog owned by
// ImageJ, so it has a taskbar button and a place in Alt-Tab, as Setup's windows
// do. Closing it answers CANCEL, and the routine stops.
//
// NOTHING IS RECALLED INTO A WINDOW. Each is built from its spec and nothing
// else, so its labels need none of the growing prefixes an ImageJ dialog does.
//
// ES5 floor, both engines (rulebook, Which JavaScript engine answers): var only,
// object-literal adapters, Packages.* names, and Color(int) - never
// Color(int,int,int), which Rhino resolves to the float constructor.
var MeasureWindows = {
	RED: 0xC00000,
	HINT: 0x555555,
	// A toggle that is on: SmartRound's grey button restyled as ChannelDisplay
	// marks its chosen view, pale blue with a blue edge
	CHOSEN: 0xD5E5F5,

	// The frame every window here is, with the close handled: closing answers
	// CANCEL. T needs answer, reply and latch.
	frame: function(T, title) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var dlg = new sw.JFrame("" + title);
		var ijFrame = Packages.ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) dlg.setIconImage(ijFrame.getIconImage());
		}
		dlg.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		// An interface with every method present, not WindowAdapter: an abstract
		// class is not built the same way on both engines
		var none = function(e) {};
		dlg.addWindowListener(new awt.event.WindowListener({
			windowClosing: function(e) {
				// A kept window (T.queue, BenchLive) closes whenever it is closed, greyed
				// or not: the macro takes CANCEL from the queue now, or when it next
				// comes back to the window
				if (T.queue != null) {
					T.queue.offer("CANCEL");
					dlg.dispose();
					return;
				}
				if (T.answer != null) return;
				T.answer = "CANCEL";
				T.reply.set("CANCEL");
				T.latch.countDown();
			},
			windowOpened: none, windowClosed: none, windowIconified: none,
			windowDeiconified: none, windowActivated: none, windowDeactivated: none
		}));
		T.dialog = dlg;
		return dlg;
	},

	// The answer state every window starts from
	state: function(spec) {
		return { spec: spec, answer: null, buttons: {}, fields: [],
			reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
			latch: new Packages.java.util.concurrent.CountDownLatch(1),
			events: { restretched: 0, refused: 0 } };
	},

	// The root panel, a column, as Setup's windows lay theirs out
	root: function(bg) {
		var sw = Packages.javax.swing;
		var root = new sw.JPanel();
		root.setLayout(new sw.BoxLayout(root, sw.BoxLayout.Y_AXIS));
		root.setBackground(bg);
		root.setBorder(sw.BorderFactory.createEmptyBorder(12, 14, 14, 14));
		return root;
	},

	// A row along the left, no gap of its own, so it starts flush with the
	// sections above it
	line: function(bg) {
		var awt = Packages.java.awt;
		var p = new Packages.javax.swing.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
		p.setBackground(bg);
		p.setAlignmentX(0);
		return p;
	},

	label: function(text, size, color) {
		var awt = Packages.java.awt;
		var l = new Packages.javax.swing.JLabel("" + text);
		l.setFont(new awt.Font("SansSerif", awt.Font.PLAIN, size));
		if (color != 0) l.setForeground(new awt.Color(color));
		l.setAlignmentX(0);
		return l;
	},

	// A toggle's look, on or off: on is ChannelDisplay's chosen view (one
	// pixel more edge, one less padding, so the same size as when off)
	toggle: function(b, on, padV) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var R = SmartRound;
		// padV above and below the words, as SmartRound.button's
		var p = (padV != null) ? padV : 10;
		if (on) {
			b.setBackground(new awt.Color(this.CHOSEN));
			b.setForeground(new awt.Color(R.BLUE));
			b.setBorder(sw.BorderFactory.createCompoundBorder(
				sw.BorderFactory.createLineBorder(new awt.Color(R.BLUE), 2),
				sw.BorderFactory.createEmptyBorder((p - 1) | 0, 17, (p - 1) | 0, 17)));
		} else {
			b.setBackground(new awt.Color(R.GREY));
			b.setForeground(new awt.Color(0x1A1A1A));
			b.setBorder(sw.BorderFactory.createCompoundBorder(
				sw.BorderFactory.createLineBorder(new awt.Color(0xA8A8A8), 1),
				sw.BorderFactory.createEmptyBorder(p | 0, 18, p | 0, 18)));
		}
	},

	// The listener every answering button gets: the first press wins, and the
	// window's own answers() builds the text. A kept window (T.queue) puts it on
	// its queue instead, and on a press it stays up for waits greyed, its busy line
	// that press's (the window's busyFor), until T.update
	press: function(T, owner, label) {
		return new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.answer != null) return;
			T.answer = owner.answers(T, label);
			if (T.queue != null) {
				var bt = owner.busyFor(T.spec, label);
				if (bt != "") T.busy(true, bt);
				T.queue.put("" + T.answer);
				return;
			}
			T.reply.set("" + T.answer);
			T.latch.countDown();
		} });
	},

	// The Brightness section: SmartRound's, plus spec.channel. A channel above 0
	// is made current and drawn before its range is set, as ChannelDisplay does
	// (a composite copies the current channel's stored range at the next draw).
	// Returns null, and sets T.bright, when spec.lo holds fewer than two steps:
	// a picture with no presses to make (an RGB one) has no section.
	brightness: function(T, spec, bg) {
		var awt = Packages.java.awt;
		var R = SmartRound;
		var steps = spec.lo.length;
		T.bright = spec.bright;
		if (T.bright < 0) T.bright = 0;
		if (T.bright > steps - 1) T.bright = steps - 1;
		if (steps < 2) {
			T.bright = 0;
			return null;
		}
		var imp = (spec.image != 0) ? Packages.ij.WindowManager.getImage(spec.image) : null;
		T.imp = imp;
		var ch = (spec.channel) ? spec.channel : 0;
		var bs = R.section("Brightness", bg, 13);
		bs.setLayout(new awt.FlowLayout(awt.FlowLayout.LEFT, 8, 0));
		var bUp = R.button(spec.labels.brighter, 0, 13);
		var bReset = R.button(spec.labels.reset, 0, 13);
		bs.add(bUp);
		bs.add(bReset);
		T.buttons.brighter = bUp;
		T.buttons.reset = bReset;
		T.setBright = function(step) {
			if (step < 0) step = 0;
			if (step > steps - 1) step = steps - 1;
			T.bright = step;
			bUp.setEnabled(step < steps - 1);
			bReset.setEnabled(step > 0);
			if (imp != null) {
				if (ch > 0) {
					imp.setC(ch);
					imp.updateAndDraw();
				}
				imp.setDisplayRange(spec.lo[step], spec.hi[step]);
				imp.updateAndDraw();
			}
			T.events.restretched++;
		};
		bUp.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) { T.setBright(T.bright + 1); } }));
		bReset.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) { T.setBright(0); } }));
		bUp.setEnabled(T.bright < steps - 1);
		bReset.setEnabled(T.bright > 0);
		return bs;
	},

	// One line, ; between values: a separator, an equals sign or a line break
	// typed into a field would otherwise be read as structure
	clean: function(text) {
		return ("" + text).replace(/[\r\n=;]/g, "");
	},

	// A kept window to the front, as SmartRound.place raises a new one, where it is
	raise: function(T) {
		T.dialog.setAlwaysOnTop(true);
		T.dialog.toFront();
		T.dialog.setAlwaysOnTop(false);
	},

	/* A WINDOW KEPT UP ACROSS THE MACRO'S RENDERS: FieldPaneLive's mechanism, whose
	 * head in "Thresholding windows.js" has the reasoning. Every eval starts from
	 * nothing [rulebook], so what a later eval reaches is Java, in ImageJ's object
	 * store under a property of the window's own: a HashMap of the frame, the queue
	 * its presses put answers on, and update and say, Consumers the first eval made,
	 * which call that eval's own functions. update runs on the macro's thread, so
	 * it reads any new masks there (owner.model, when the window has one), as a
	 * first showing does, and changes the window on the event thread. Any press but
	 * those owner.kept names closes it, as does closing it; spec.fresh closes any
	 * left up. say, close and drop are FieldPaneLive's, called on this object. The
	 * window itself gives T.busy, T.update, and its busyFor and kept.
	 */
	live: function(prop, owner, focus) {
		return {
			PROP: prop,

			show: function(spec) {
				if (("" + spec.scripted) != "") return "" + spec.scripted;
				var IJ = Packages.ij.IJ;
				var live = IJ.getProperty(this.PROP);
				if (live != null && spec.fresh === true) {
					this.drop(live);
					live = null;
				}
				if (live != null) {
					if (live.get("frame").isDisplayable()) {
						live.get("update").accept(JSON.stringify(spec));
						// The new picture kept clear of the window, as at its first showing
						if (spec.room != null) {
							var kept = live.get("frame");
							Packages.javax.swing.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function() { PictureRoom.fit(kept, spec.room); } }));
						}
					}
					return this.next(live, spec);
				}
				if (Packages.java.awt.GraphicsEnvironment.isHeadless()) return "HEADLESS";
				var sw = Packages.javax.swing;
				var queue = new Packages.java.util.concurrent.LinkedBlockingQueue();
				var box = { T: null };
				sw.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function() {
					var T = owner.build(spec);
					T.queue = queue;
					box.T = T;
					SmartRound.place(T, spec, focus);
				} }));
				var map = this.keep(box.T);
				IJ.setProperty(this.PROP, map);
				return this.next(map, spec);
			},

			// What a later eval reaches of the built window T
			keep: function(T) {
				var sw = Packages.javax.swing;
				var map = new Packages.java.util.HashMap();
				map.put("frame", T.dialog);
				map.put("queue", T.queue);
				map.put("update", new Packages.java.util.function.Consumer({ accept: function(json) {
					var s2 = JSON.parse("" + json);
					var M2 = (owner.model != null) ? owner.model(s2) : null;
					sw.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function() { T.update(s2, M2); } }));
				} }));
				map.put("say", new Packages.java.util.function.Consumer({ accept: function(text) {
					sw.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function() { T.busy(true, "" + text); } }));
				} }));
				return map;
			},

			// The next press from the kept window
			next: function(live, spec) {
				var answer;
				try {
					answer = "" + live.get("queue").take();
				} catch (e) {
					// The macro was aborted while the window was up
					answer = "CANCEL";
				}
				if (!owner.kept(answer, spec)) this.drop(live);
				return answer;
			},

			say: function(text) { return FieldPaneLive.say.call(this, text); },
			close: function() { return FieldPaneLive.close.call(this); },
			drop: function(live) { return FieldPaneLive.drop.call(this, live); }
		};
	}
};

// A ROUTINE'S MANUAL PREVIEW. ThresholdPreview's layout:
//   red lines      only when something is wrong
//   This cell      what the render found, then a smaller key in grey
//   the fields     in their headed sections; a row can be a checkbox
//   Preview        Re-render overlay and Assess different image, blue, then
//                  the routine's own dropdown (spec.choice, Puncta count's
//                  folder), since it says where Assess different image draws
//   View           (spec.swap only) its two buttons (below), which are live
//   Brightness     SmartRound's presses, on spec.image (and spec.channel)
//   toggle         (spec.hide) Hide puncta, live
//   a small button (spec.labels.steps only) the debug walk through the
//                  thresholding steps, as on Setup's preview; it answers, and
//                  the routine renders once more, stopping after each step
//   one row        the finish (green), then the routine's other ways off
//                  (spec.labels.others, grey)
// Every field is read back as typed whatever button is pressed.
//
// HIDE (spec.hide): a toggle above the bottom row, marked while on, that takes
// every overlay entry of spec.image whose name starts with spec.hide.prefix off
// it, to show the signal under them. It answers nothing, and each render opens
// with them shown.
//
// TWO VIEWS OF ONE PICTURE (spec.swap: Mito morphology's
// network and object views). One button in the View row, its words the view
// it opens, swaps the picture at once: no render, and the window stays.
// The routine drew both views on the picture, keeps every entry of the overlay
// in the image's property fluoromap.preview.views, as a Java array, and leaves
// on the overlay only the view it opens on. An entry named neither of
// swap.names shows in both views. The list stays on the image, so a window
// built again over the same picture still has both. A second button beside it,
// Hide overlay and then Show overlay (swap.hide), takes the view's entries off
// to show the signal under them, as FieldView's object mask button does, leaving
// an entry named neither. A press of the swap brings them back, in the view it
// opens, and every showing opens with them shown. Only for a window built on
// every showing: a kept window (spec.fresh) would need its update to read the
// list again.
//
// KEPT UP ACROSS ITS RENDERS (spec.fresh present; PreviewLive, below).
// labels.rerender
// and labels.next answer the macro and leave the window up, every control off,
// the press's line (labels.busy, labels.busyNext) under Preview's buttons. Its next
// showing goes into it: its red lines, This cell, field values and units,
// the folder, the picture it acts on. What is typed stays where the cursor is. A
// spec without fresh, Mito's, is built and closed on every showing.
//
// TWO WAYS OF WORKING, EACH WITH FIELDS OF ITS OWN (spec.modes: Other structure's
// Local and Global thresholds). A section above the fields with a button per
// way, the one in force marked, its sentence, and under it the way's own fields:
// a section with mode k is drawn there, with no heading of its own, only while
// way k is marked. The ways' fields share one place, as tall as the tallest, so
// the window keeps its size. Pressing the other way shows its fields
// and answers as Re-render overlay does, so the picture follows. The fields of
// both ways are always built and always answered.
//
// THE SPEC, one JavaScript object literal:
//   title       the window's title
//   warnings, summary, key, sections
//               red lines ([] for none); This cell's lines ([] for no section);
//               smaller grey lines under them; and the fields,
//               [{ heading, rows: [{ label, value, unit, hint, check }] }], where
//               a row with check true is a checkbox ticked when value is true,
//               answering 1 or 0, one with items ({ label, items, index, hint })
//               a dropdown answering its index, and any other row is a text field.
//               A section's mode, optional, is the way it belongs to (modes)
//   modes       optional: { heading, items, texts, index }, the ways' buttons,
//               the sentence shown for each, and the one in force
//   hide        optional: { label, prefix, beside }. beside true puts the toggle on
//               the bottom row, after the ways off, for a window with little height
//               to spare
//   swap        optional, the View section: { image, names: [two], labels: [two],
//               hide: [two], keys: [[...], [...]], at }. image the picture's ID;
//               names the overlay entries of each view (a name starting with
//               it); labels the button's words while each view shows, so
//               labels[0] names view 1; hide the second button's words while
//               the view shows and while it is hidden; keys the grey lines
//               under This selection in each view (spec.key is the ones for
//               at); at the view shown first
//   depth       optional, for a stack: { at }, the picture in 3D as well as by
//               planes, one button swapping them (PreviewDepth); at 1 opens in 3D.
//               Nothing where the picture carries no 3D
//   choice      optional: { label, items, index }, the dropdown under Preview's
//               buttons
//   frames      optional, for a time series: { n, home, at, middle, press, busy },
//               a slider under them that goes to another frame (BenchFrames has
//               the words): let go, the window answers with press and stays up
//               under busy
//   labels      { rerender, next, accept, others: [...], brighter, reset,
//               steps }, steps optional, and busy and busyNext with spec.fresh
//   fresh       optional: true a new window, closing any left up, false this
//               showing into the one kept up
//   image, channel, lo, hi, bright   the picture brightness acts on, the
//               channel made current first (0 for none), and every step's range
//   x, y        where the window goes
//   scripted    "" for the operator; anything else is returned as it stands,
//               with no window built (a harness answers for the operator)
//
// THE ANSWER, lines joined by "\n":
//   button=<the button's text>   bright=<step>
//   values=<every row's text, or 1 or 0, or index, in spec order, by ;>
// and with spec.modes, mode=<index>, with spec.swap, swap=<the view shown>, with
// spec.choice, choice=<index>, and with spec.frames, frame=<the slider's>.
// CANCEL alone when the window was closed, HEADLESS when there is no screen.
var MeasurePreview = {
	build: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var W = MeasureWindows;
		var R = SmartRound;
		var self = this;
		var k;
		var T = W.state(spec);
		T.checks = [];
		var dlg = W.frame(T, spec.title);
		var bg = new awt.Color(0xF0F0F0);
		var font = new awt.Font("SansSerif", awt.Font.PLAIN, 13);
		var hintFont = new awt.Font("SansSerif", awt.Font.PLAIN, 12);
		var root = W.root(bg);
		T.root = root;
		T.imp = (spec.image != 0) ? Packages.ij.WindowManager.getImage(spec.image) : null;

		// The label and unit columns one width in every section, so the fields and
		// hints line up (ThresholdPreview's rule)
		var fm = new sw.JLabel("").getFontMetrics(font);
		var hfm = new sw.JLabel("").getFontMetrics(hintFont);
		var cols = this.columns(spec, fm, hfm);

		// The red lines, This cell and the fields
		T.rows = this.fieldRows(T, spec, root, bg, font, hintFont, cols.label, cols.unit, hfm);

		// Preview: the everyday pair, large and blue, then the routine's dropdown
		// under them
		var ps = R.section("Preview", bg, 15);
		var prow = ps;
		var timed = spec.frames != undefined && spec.frames != null;
		if (spec.choice != null || timed) {
			ps.setLayout(new sw.BoxLayout(ps, sw.BoxLayout.Y_AXIS));
			prow = new sw.JPanel();
			prow.setBackground(bg);
			prow.setAlignmentX(0);
		}
		prow.setLayout(new awt.GridLayout(1, 2, 12, 0));
		var bRender = R.button(spec.labels.rerender, R.BLUE, 15);
		var bNext = R.button(spec.labels.next, R.BLUE, 15);
		bRender.addActionListener(W.press(T, self, spec.labels.rerender));
		bNext.addActionListener(W.press(T, self, spec.labels.next));
		prow.add(bRender);
		prow.add(bNext);
		T.choice = null;
		if (spec.choice != null) {
			var crow = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 6, 0));
			crow.setBackground(bg);
			crow.setAlignmentX(0);
			var cl = new sw.JLabel("" + spec.choice.label);
			cl.setFont(font);
			var cb = new sw.JComboBox(R.strings(spec.choice.items));
			cb.setFont(font);
			if (spec.choice.index >= 0 && spec.choice.index < spec.choice.items.length) cb.setSelectedIndex(spec.choice.index);
			crow.add(cl);
			crow.add(cb);
			ps.add(prow);
			ps.add(sw.Box.createVerticalStrut(8));
			ps.add(crow);
			T.choice = cb;
		}
		// The frames of a time series, under them
		T.frames = null;
		if (timed) {
			if (spec.choice == null) ps.add(prow);
			T.frames = BenchFrames.slider(spec.frames, font, bg, function(at, done) {
				if (done && at != spec.frames.at && T.answer == null) W.press(T, self, spec.frames.press).actionPerformed(null);
			});
			T.frames.panel.setAlignmentX(0);
			// In line with the dropdown's label over it
			T.frames.panel.setBorder(sw.BorderFactory.createEmptyBorder(0, 6, 0, 0));
			ps.add(sw.Box.createVerticalStrut(8));
			ps.add(T.frames.panel);
		}
		root.add(ps);
		T.buttons.rerender = bRender;
		T.buttons.next = bNext;
		// A kept window's line: room for it always, so nothing moves
		T.status = null;
		if (spec.fresh != null) {
			root.add(sw.Box.createVerticalStrut(4));
			T.status = W.label(" ", 13, W.HINT);
			root.add(T.status);
		}
		root.add(sw.Box.createVerticalStrut(8));

		// View: the swap between the picture's two views, and Hide overlay
		if (spec.swap != undefined && spec.swap != null) {
			var vs = R.section("View", bg, 13);
			vs.setLayout(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
			this.viewButtons(T, spec, vs, bg);
			root.add(vs);
			root.add(sw.Box.createVerticalStrut(8));
		}

		// View: the planes and 3D of a stack, and Hide beside them
		var solid = (spec.depth != undefined && spec.depth != null) ? R.section("View", bg, 13) : null;
		if (solid != null) {
			solid.setLayout(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
			PreviewDepth.attach(T, spec, solid, this.model(spec));
			solid.add(sw.Box.createHorizontalStrut(8));
			root.add(solid);
			root.add(sw.Box.createVerticalStrut(8));
		}

		var bsec = W.brightness(T, spec, bg);
		if (bsec != null) {
			root.add(bsec);
			root.add(sw.Box.createVerticalStrut(8));
		}
		if (T.imp == undefined) T.imp = (spec.image != 0) ? Packages.ij.WindowManager.getImage(spec.image) : null;

		// Hide: a toggle on a line of its own, above the ways off
		T.hidden = false;
		T.hideRois = [];
		var beside = spec.hide != undefined && spec.hide != null && spec.hide.beside === true;
		if (spec.hide != undefined && spec.hide != null && !beside) this.hideToggle(T, spec, root, bg, solid);

		// The debug walk, small, as on Setup's preview: renders this image once
		// more, stopping after each thresholding step (spec.labels.steps; none
		// without it)
		if (spec.labels.steps != undefined && ("" + spec.labels.steps) != "") {
			var drow = W.line(bg);
			var bSteps = R.button(spec.labels.steps, 0, 12);
			bSteps.setBorder(sw.BorderFactory.createCompoundBorder(
				sw.BorderFactory.createLineBorder(new awt.Color(0xA8A8A8), 1),
				sw.BorderFactory.createEmptyBorder(5, 10, 5, 10)));
			bSteps.addActionListener(W.press(T, self, spec.labels.steps));
			drow.add(bSteps);
			root.add(drow);
			T.buttons.steps = bSteps;
			root.add(sw.Box.createVerticalStrut(8));
		}
		root.add(sw.Box.createVerticalStrut(6));

		// The ways off this screen, one row along the bottom: the finish first,
		// green, then the routine's others, grey
		var arow = W.line(bg);
		var bAccept = R.button(spec.labels.accept, R.GREEN, 14);
		bAccept.addActionListener(W.press(T, self, spec.labels.accept));
		arow.add(bAccept);
		T.buttons.accept = bAccept;
		T.buttons.others = [];
		for (k = 0; k < spec.labels.others.length; k++) {
			var bo = R.button(spec.labels.others[k], 0, 13);
			bo.addActionListener(W.press(T, self, spec.labels.others[k]));
			arow.add(sw.Box.createHorizontalStrut(10));
			arow.add(bo);
			T.buttons.others.push(bo);
		}
		if (beside) {
			arow.add(sw.Box.createHorizontalStrut(10));
			this.hideToggle(T, spec, root, bg, arow);
		}
		root.add(arow);

		/* A KEPT WINDOW BETWEEN RENDERS (PreviewLive). T.busy(true, text): every
		 * control off and text under Preview's buttons while the macro works;
		 * T.busy(false) puts them back. T.update(s2): the next showing into this
		 * window, its fields filled again in place, so the one being typed in keeps
		 * the focus, and the picture's overlay read afresh with every object shown.
		 */
		T.busy = function(on, text) {
			if (on) T.lastFocus = dlg.getMostRecentFocusOwner();
			if (T.status != null) T.status.setText(on ? ("" + text) : " ");
			for (var bk in T.buttons) {
				var bv = T.buttons[bk];
				if (bv == null) continue;
				if (bk == "others" || bk == "modes") {
					for (var bo = 0; bo < bv.length; bo++) bv[bo].setEnabled(!on);
				} else {
					bv.setEnabled(!on);
				}
			}
			for (var pf = 0; pf < T.fields.length; pf++) T.fields[pf].setEnabled(!on);
			for (var pc = 0; pc < T.checks.length; pc++) T.checks[pc].setEnabled(!on);
			if (T.choice != null) T.choice.setEnabled(!on);
			if (T.frames != null) T.frames.on(!on);
			if (T.depth != null && T.depth.now == null) T.depth.button.setEnabled(false);
		};
		T.update = function(s2, solid) {
			var before = T.imp;
			for (var sk in s2) spec[sk] = s2[sk];
			self.fieldsAgain(T.rows, spec, bg, self.columns(spec, fm, hfm).unit);
			if (T.showMode != undefined) T.showMode(spec.modes.index);
			T.imp = (spec.image != 0) ? Packages.ij.WindowManager.getImage(spec.image) : null;
			if (T.choice != null && spec.choice != null) {
				if (spec.choice.index >= 0 && spec.choice.index < spec.choice.items.length) T.choice.setSelectedIndex(spec.choice.index | 0);
			}
			if (T.frames != null) T.frames.set(spec.frames);
			T.answer = null;
			T.busy(false);
			if (T.readOverlay != undefined) {
				T.readOverlay();
				T.setHidden(false);
			}
			if (T.depth != null) T.depth.set(solid, before === T.imp || before != null && before.equals(T.imp));
			T.events.updated = (T.events.updated == undefined) ? 1 : T.events.updated + 1;
			dlg.pack();
			if (dlg.isVisible()) {
				// A red line makes it taller: its last row stays on the screen
				var full = Packages.java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
				var on = R.screenAt(dlg.getX(), dlg.getY(), full);
				var lowest = Math.max(on.y, on.y + on.height - dlg.getHeight());
				if (dlg.getY() > lowest) dlg.setLocation(dlg.getX(), lowest | 0);
				W.raise(T);
				((T.lastFocus != null) ? T.lastFocus : bRender).requestFocusInWindow();
			}
		};

		// Enter is Re-render overlay
		dlg.getRootPane().setDefaultButton(bRender);
		dlg.setContentPane(root);
		dlg.pack();
		return T;
	},

	// The red lines, This cell and the sections into the window. Returns the
	// rows, { field } or { check } each, in spec order.
	fieldRows: function(T, spec, root, bg, font, hintFont, labelW, unitW, hfm) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var W = MeasureWindows;
		var R = SmartRound;
		var k, j;
		var rows = [];
		var head = new sw.JPanel();
		head.setLayout(new sw.BoxLayout(head, sw.BoxLayout.Y_AXIS));
		head.setBackground(bg);
		head.setAlignmentX(0);
		this.headLines(head, spec, bg);
		root.add(head);
		rows.head = head;
		// The sections of the ways, one place for them all
		var ways = null;
		if (spec.modes != undefined && spec.modes != null) {
			ways = new sw.JPanel(new awt.CardLayout());
			ways.setBackground(bg);
			ways.setAlignmentX(0);
			ways.setBorder(sw.BorderFactory.createEmptyBorder(6, 0, 0, 0));
			this.modeButtons(T, spec, root, bg, ways);
		}
		for (k = 0; k < spec.sections.length; k++) {
			var sec = spec.sections[k];
			var own = ways != null && sec.mode != undefined && sec.mode != null;
			var sp = own ? new sw.JPanel() : R.section(sec.heading, bg, 13);
			if (own) sp.setBackground(bg);
			sp.setLayout(new awt.GridBagLayout());
			var c = new awt.GridBagConstraints();
			c.insets = new awt.Insets(2, 4, 2, 6);
			c.anchor = awt.GridBagConstraints.WEST;
			for (j = 0; j < sec.rows.length; j++) {
				var row = sec.rows[j];
				c.gridy = j;
				var h = new sw.JLabel("" + row.hint);
				h.setFont(hintFont);
				h.setForeground(new awt.Color(W.HINT));
				if (row.items != undefined && row.items != null) {
					// A dropdown takes the field and unit columns
					var dl = new sw.JLabel("" + row.label);
					dl.setFont(font);
					dl.setPreferredSize(new awt.Dimension(labelW + 2, dl.getPreferredSize().height));
					var dd = new sw.JComboBox(R.strings(row.items));
					dd.setFont(font);
					if (row.index >= 0 && row.index < row.items.length) dd.setSelectedIndex(row.index | 0);
					c.gridx = 0; sp.add(dl, c);
					c.gridx = 1; c.gridwidth = 2; sp.add(dd, c);
					c.gridwidth = 1;
					c.gridx = 3; c.weightx = 1; sp.add(h, c);
					c.weightx = 0;
					rows.push({ list: dd });
					T.checks.push(dd);
					continue;
				}
				if (row.check) {
					// The box and its label take the label, field and unit columns
					var cbx = new sw.JCheckBox("" + row.label, row.value == true);
					cbx.setFont(font);
					cbx.setBackground(bg);
					cbx.setMargin(new awt.Insets(0, 0, 0, 0));
					c.gridx = 0; c.gridwidth = 3; sp.add(cbx, c);
					c.gridwidth = 1;
					c.gridx = 3; c.weightx = 1; sp.add(h, c);
					c.weightx = 0;
					rows.push({ check: cbx });
					T.checks.push(cbx);
					continue;
				}
				var l = new sw.JLabel("" + row.label);
				l.setFont(font);
				l.setPreferredSize(new awt.Dimension(labelW + 2, l.getPreferredSize().height));
				var f = new sw.JTextField("" + row.value, 5);
				f.setFont(font);
				var u = new sw.JLabel("" + row.unit);
				u.setFont(hintFont);
				u.setPreferredSize(new awt.Dimension(unitW + 2, u.getPreferredSize().height));
				c.gridx = 0; sp.add(l, c);
				c.gridx = 1; sp.add(f, c);
				c.insets = new awt.Insets(2, 4, 2, Math.max(0, 6 - hfm.stringWidth(" ")));
				c.gridx = 2; sp.add(u, c);
				c.insets = new awt.Insets(2, 4, 2, 6);
				c.gridx = 3; c.weightx = 1; sp.add(h, c);
				c.weightx = 0;
				rows.push({ field: f, unit: u });
				T.fields.push(f);
			}
			sp.setAlignmentX(0);
			if (own) {
				// At the top of the place, so a shorter one is not spread over it
				var card = new sw.JPanel(new awt.BorderLayout());
				card.setBackground(bg);
				card.add(sp, awt.BorderLayout.NORTH);
				ways.add(card, "way" + sec.mode);
				continue;
			}
			root.add(sp);
			root.add(sw.Box.createVerticalStrut(8));
		}
		if (ways != null) T.showMode(spec.modes.index);
		return rows;
	},

	// The ways' section (spec.modes): their buttons, the one in force marked, and
	// its sentence. ways is the place their fields share
	modeButtons: function(T, spec, root, bg, ways) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var W = MeasureWindows;
		var ms = SmartRound.section(spec.modes.heading, bg, 13);
		ms.setLayout(new sw.BoxLayout(ms, sw.BoxLayout.Y_AXIS));
		ms.setAlignmentX(0);
		var mrow = new sw.JPanel(new awt.GridLayout(1, spec.modes.items.length | 0, 12, 0));
		mrow.setBackground(bg);
		mrow.setAlignmentX(0);
		var say = W.label(" ", 12, W.HINT);
		T.buttons.modes = [];
		T.showMode = function(k) {
			T.mode = k | 0;
			for (var b = 0; b < T.buttons.modes.length; b++) W.toggle(T.buttons.modes[b], b == T.mode, 7);
			say.setText("" + spec.modes.texts[T.mode]);
			ways.getLayout().show(ways, "way" + T.mode);
		};
		var press = function(k) {
			return new awt.event.ActionListener({ actionPerformed: function(e) {
				if (T.answer != null || T.mode == k) return;
				T.showMode(k);
				T.buttons.rerender.doClick();
			} });
		};
		for (var i = 0; i < spec.modes.items.length; i++) {
			var mb = SmartRound.button(spec.modes.items[i], 0, 14);
			mb.addActionListener(press(i));
			mrow.add(mb);
			T.buttons.modes.push(mb);
		}
		ms.add(mrow);
		ms.add(sw.Box.createVerticalStrut(6));
		ms.add(say);
		ms.add(ways);
		root.add(ms);
		root.add(sw.Box.createVerticalStrut(8));
	},

	// The label and unit columns' widths across the sections
	columns: function(spec, fm, hfm) {
		var out = { label: 0, unit: 0 };
		for (var k = 0; k < spec.sections.length; k++) {
			for (var j = 0; j < spec.sections[k].rows.length; j++) {
				var rw = spec.sections[k].rows[j];
				if (rw.check) continue;
				var lw = fm.stringWidth("" + rw.label);
				if (lw > out.label) out.label = lw;
				if (rw.items != undefined && rw.items != null) continue;
				var uw = hfm.stringWidth("" + rw.unit);
				if (uw > out.unit) out.unit = uw;
			}
		}
		return out;
	},

	// The red lines and This cell, on a panel of their own: their number
	// changes from render to render, where the fields' does not
	headLines: function(head, spec, bg) {
		var sw = Packages.javax.swing;
		var W = MeasureWindows;
		var R = SmartRound;
		var k;
		head.removeAll();
		for (k = 0; k < spec.warnings.length; k++) {
			head.add(W.label(spec.warnings[k], 13, W.RED));
			head.add(sw.Box.createVerticalStrut(4));
		}
		if (spec.warnings.length > 0) head.add(sw.Box.createVerticalStrut(6));
		if (spec.summary.length > 0) {
			var ss = R.section("This selection", bg, 13);
			ss.setLayout(new sw.BoxLayout(ss, sw.BoxLayout.Y_AXIS));
			for (k = 0; k < spec.summary.length; k++) ss.add(W.label(spec.summary[k], 13, 0));
			if (spec.key.length > 0) ss.add(sw.Box.createVerticalStrut(4));
			for (k = 0; k < spec.key.length; k++) ss.add(W.label(spec.key[k], 12, W.HINT));
			head.add(ss);
			head.add(sw.Box.createVerticalStrut(8));
		}
		head.revalidate();
	},

	// The next render, into the rows in place: a field not moved keeps its
	// cursor, and a unit takes the column's new width
	fieldsAgain: function(rows, spec, bg, unitW) {
		var awt = Packages.java.awt;
		this.headLines(rows.head, spec, bg);
		var at = 0;
		for (var k = 0; k < spec.sections.length; k++) {
			for (var j = 0; j < spec.sections[k].rows.length; j++) {
				var row = spec.sections[k].rows[j];
				var r = rows[at];
				at++;
				if (r == null) continue;
				if (r.check != undefined) {
					r.check.setSelected(row.value == true);
					continue;
				}
				if (r.list != undefined) {
					r.list.setSelectedIndex(row.index | 0);
					continue;
				}
				if (("" + r.field.getText()) != ("" + row.value)) r.field.setText("" + row.value);
				r.unit.setText("" + row.unit);
				r.unit.setPreferredSize(new awt.Dimension((unitW + 2) | 0, r.unit.getPreferredSize().height | 0));
			}
		}
	},

	// Hide: the entries named spec.hide.prefix... are taken off the image's
	// overlay while it is on and put back when it goes off. The overlay is filled
	// again from the list read off it, in its order, never by contains or remove:
	// an Overlay finds a selection by its shape [rulebook], and two entries can
	// share one
	hideToggle: function(T, spec, root, bg, row) {
		var awt = Packages.java.awt;
		var W = MeasureWindows;
		var hideAt = "" + spec.hide.prefix;
		T.readOverlay = function() {
			T.ov = (T.imp != null) ? T.imp.getOverlay() : null;
			T.overlayAll = [];
			T.hideRois = [];
			if (T.ov == null) return;
			var all = T.ov.toArray();
			for (var i = 0; i < all.length; i++) {
				var nm = all[i].getName();
				var isHide = nm != null && ("" + nm).indexOf(hideAt) == 0;
				T.overlayAll.push({ roi: all[i], hide: isHide });
				if (isHide) T.hideRois.push(all[i]);
			}
		};
		T.syncOverlay = function() {
			if (T.ov == null) return;
			T.ov.clear();
			for (var j = 0; j < T.overlayAll.length; j++) {
				var e = T.overlayAll[j];
				if (e.hide && T.hidden) continue;
				T.ov.add(e.roi);
			}
			T.imp.draw();
		};
		var orow = (row != null) ? row : W.line(bg);
		var bh = SmartRound.button(spec.hide.label, 0, 13);
		W.toggle(bh, false);
		orow.add(bh);
		T.buttons.hide = bh;
		if (row == null) {
			root.add(orow);
			root.add(Packages.javax.swing.Box.createVerticalStrut(8));
		}
		T.setHidden = function(on) {
			T.hidden = on;
			W.toggle(bh, on);
			T.syncOverlay();
			if (T.depth != null) T.depth.paint();
		};
		bh.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			T.setHidden(!T.hidden);
		} }));
		T.readOverlay();
	},

	// A button as wide as the longer of its two words, so nothing beside it moves
	// when its words change (FieldView.maskButton's rule). It opens on words[0]
	twoWords: function(words) {
		var b = SmartRound.button(words[1], 0, 13);
		var d = b.getPreferredSize();
		b.setText("" + words[0]);
		var d2 = b.getPreferredSize();
		b.setPreferredSize(new Packages.java.awt.Dimension(Math.max(d.width, d2.width) | 0, Math.max(d.height, d2.height) | 0));
		return b;
	},

	/* The swap between a picture's two views and Hide overlay (spec.swap, at the
	 * head of this object), into the View row. Both buttons act through one
	 * filling of the overlay, so they cannot disagree: from the list the routine
	 * kept on the image, in its order, never by contains or remove, since an
	 * Overlay finds a selection by its shape [rulebook]. An entry is only ever left
	 * out, so each view comes back exactly as it was drawn. A swap shows the view
	 * it names, so it brings a hidden overlay back: pressing it and seeing nothing
	 * change would read as a dead button.
	 */
	viewButtons: function(T, spec, row, bg) {
		var awt = Packages.java.awt;
		var self = this;
		var sv = spec.swap;
		var imp = Packages.ij.WindowManager.getImage(Math.round(sv.image) | 0);
		var all = (imp != null) ? imp.getProperty("fluoromap.preview.views") : null;
		var bSwap = this.twoWords(sv.labels);
		var bHide = this.twoWords(sv.hide);
		bSwap.setText("" + sv.labels[sv.at]);
		T.swapAt = sv.at;
		T.overlayOff = false;
		var fill = function() {
			var ov = (imp != null) ? imp.getOverlay() : null;
			if (ov == null || all == null) return;
			var other = "" + sv.names[1 - T.swapAt];
			var shown = "" + sv.names[T.swapAt];
			ov.clear();
			for (var i = 0; i < all.length; i++) {
				var nm = all[i].getName();
				if (nm != null) {
					if (("" + nm).indexOf(other) == 0) continue;
					if (T.overlayOff && ("" + nm).indexOf(shown) == 0) continue;
				}
				ov.add(all[i]);
			}
			imp.draw();
		};
		T.setSwap = function(at) {
			T.swapAt = at;
			T.overlayOff = false;
			bHide.setText("" + sv.hide[0]);
			bSwap.setText("" + sv.labels[at]);
			spec.key = sv.keys[at];
			self.headLines(T.rows.head, spec, bg);
			T.rows.head.repaint();
			fill();
		};
		T.setOverlayOff = function(off) {
			T.overlayOff = off;
			bHide.setText("" + sv.hide[off ? 1 : 0]);
			fill();
		};
		bSwap.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.answer != null) return;
			T.setSwap(1 - T.swapAt);
		} }));
		bHide.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.answer != null) return;
			T.setOverlayOff(!T.overlayOff);
		} }));
		T.buttons.swap = bSwap;
		T.buttons.hideOverlay = bHide;
		row.add(bSwap);
		row.add(Packages.javax.swing.Box.createHorizontalStrut(8));
		row.add(bHide);
		// A window built again over a picture left hidden opens with its overlay on
		fill();
	},

	rowValues: function(rows) {
		var W = MeasureWindows;
		var v = [];
		for (var k = 0; k < rows.length; k++) {
			if (rows[k].check != undefined) v.push(rows[k].check.isSelected() ? "1" : "0");
			else if (rows[k].list != undefined) v.push("" + rows[k].list.getSelectedIndex());
			else v.push(W.clean(rows[k].field.getText()));
		}
		return v.join(";");
	},

	answers: function(T, pressed) {
		var out = "button=" + pressed
			+ "\nbright=" + T.bright
			+ "\nvalues=" + this.rowValues(T.rows);
		if (T.mode != undefined) out = out + "\nmode=" + T.mode;
		if (T.swapAt != undefined) out = out + "\nswap=" + T.swapAt;
		if (T.choice != null) out = out + "\nchoice=" + T.choice.getSelectedIndex();
		if (T.frames != null) out = out + "\nframe=" + T.frames.at;
		return out;
	},

	// The line a kept window waits under after a press it stays up for; "" for
	// any other, which closes it
	busyFor: function(spec, label) {
		var l = "" + label;
		if (l == ("" + spec.labels.rerender)) return "" + spec.labels.busy;
		if (l == ("" + spec.labels.next)) return "" + spec.labels.busyNext;
		if (spec.frames != undefined && spec.frames != null && l == ("" + spec.frames.press)) return "" + spec.frames.busy;
		return "";
	},

	// Whether an answer is one of those presses
	kept: function(answer, spec) {
		var a = "" + answer;
		if (spec.frames != undefined && spec.frames != null && a.indexOf("button=" + spec.frames.press + "\n") == 0) return true;
		return a.indexOf("button=" + spec.labels.rerender + "\n") == 0 || a.indexOf("button=" + spec.labels.next + "\n") == 0;
	},

	// What a showing reads of its picture beside the spec, on the macro's thread for
	// a window kept up: its 3D, or null
	model: function(spec) {
		if (spec.depth == undefined || spec.depth == null || spec.image == 0) return null;
		return PreviewDepth.of(Packages.ij.WindowManager.getImage(spec.image));
	},

	show: function(spec) {
		if (spec.fresh != null) return PreviewLive.show(spec);
		return SmartRound.run(spec, function(s) { return MeasurePreview.build(s); }, "rerender");
	}
};

// Kept up across its renders: MeasureWindows.live's head
var PreviewLive = MeasureWindows.live("fluoromap.measure.preview", MeasurePreview, "rerender");

// A ROUTINE'S FIRST SCREEN: which channel, then how the settings
// are found. The channels are toggles in a section of their own; the methods
// are MethodChoice's large buttons with a line of description under each, the
// first filled blue and on Enter.
//   spec.multi false   one channel, as Mito morphology and Puncta count ask:
//                      pressing one marks it and unmarks the rest. Puncta
//                      count's opens with none marked until one is chosen
//   spec.multi true    any number: each toggles
// A method pressed with none on is not an answer; the red line under the
// channels says so.
// Either way a pressed channel is shown on spec.image at once (its slice c),
// so the cell beside the window answers the question.
//   spec.pick          a section of its own above the channels, the same
//                      channels as buttons, exactly one marked (Subcellular
//                      compartments' nuclei channel): pressing one marks it,
//                      unmarks the rest and shows its slice
//
// THE SPEC, one JavaScript object literal:
//   title       the window's title
//   message     a line above everything (whose settings the window opened
//               on, the measurement block's AppliedNote), or absent
//   pick        { heading, index }, the one-of section above, or absent
//   heading     the channels' section heading
//   channels    [{ label, c }], c the image's slice for it (0: none)
//   on          [true or false, ...], which are on as the window opens
//   multi       as above
//   noneText    the red line for a method pressed with no channel on
//   choice      { label, items, index }, a dropdown under the channels, or null
//   choice2     the same, a second dropdown under it; may be absent
//   masks       { label, text, items, subs, index, alert }, a time-series
//               thresholding program's Masks row (the measurement block's
//               FixedMaskSetupSpec), a section over the methods: its sentence,
//               a button per item with one chosen and its sub under it, and
//               the alert in red under them, "" for none; may be absent
//   methods     [{ label, note }], in order; the first is the default
//   image       the cell's ImagePlus ID, or 0 for none
//   x, y        where the window goes
//   scripted    as MeasurePreview's
//
// THE ANSWER, lines joined by "\n":
//   button=<the method's text>   channels=<1 or 0 per channel, joined by ,>
//   choice=<index, or -1>   choice2=<index, or -1>
//   pick=<the marked channel's index>, only with spec.pick
//   masks=<the chosen item's index>, only with spec.masks
// CANCEL alone when the window was closed, HEADLESS when there is no screen.
var MeasureSetup = {
	NOTE_WIDTH: 250,
	// The Masks row's sentence and red line, two methods' notes and their gap
	// wide, and the line under each of its buttons
	MASKS_WIDTH: 516,
	MASKS_SUB_WIDTH: 200,

	build: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var W = MeasureWindows;
		var R = SmartRound;
		var self = this;
		var k;
		var T = W.state(spec);
		T.on = [];
		T.toggles = [];
		T.methods = [];
		var dlg = W.frame(T, spec.title);
		var bg = new awt.Color(0xF0F0F0);
		var font = new awt.Font("SansSerif", awt.Font.PLAIN, 13);
		var root = W.root(bg);
		root.setBorder(sw.BorderFactory.createEmptyBorder(12, 16, 16, 16));
		T.root = root;
		T.imp = (spec.image != 0) ? Packages.ij.WindowManager.getImage(spec.image) : null;

		if (spec.message != undefined && spec.message != null && ("" + spec.message) != "") {
			root.add(W.label(spec.message, 13, 0));
			root.add(sw.Box.createVerticalStrut(12));
		}

		// The one-of channel, above the channels: one is always marked, the
		// handed-in index or the first
		T.pickOn = [];
		T.picks = [];
		if (spec.pick != undefined && spec.pick != null) {
			var at = (spec.pick.index >= 0 && spec.pick.index < spec.channels.length) ? spec.pick.index : 0;
			var ps = R.section(spec.pick.heading, bg, 13);
			ps.setLayout(new sw.BoxLayout(ps, sw.BoxLayout.Y_AXIS));
			var prow = W.line(bg);
			ps.add(prow);
			for (k = 0; k < spec.channels.length; k++) {
				T.pickOn.push(k == at);
				T.picks.push(this.pickChannel(T, spec, k, prow, k > 0));
			}
			root.add(ps);
			root.add(sw.Box.createVerticalStrut(12));
		}

		// The channels: a row of toggles, then the routine's dropdown
		var cs = R.section(spec.heading, bg, 13);
		cs.setLayout(new sw.BoxLayout(cs, sw.BoxLayout.Y_AXIS));
		var crow = W.line(bg);
		cs.add(crow);
		for (k = 0; k < spec.channels.length; k++) {
			T.on.push(spec.on[k] == true);
			T.toggles.push(this.channel(T, spec, k, crow, k > 0));
		}
		T.choice = null;
		if (spec.choice != null) {
			var drow = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 6, 0));
			drow.setBackground(bg);
			drow.setAlignmentX(0);
			var dl = new sw.JLabel("" + spec.choice.label);
			dl.setFont(font);
			var db = new sw.JComboBox(R.strings(spec.choice.items));
			db.setFont(font);
			if (spec.choice.index >= 0 && spec.choice.index < spec.choice.items.length) db.setSelectedIndex(spec.choice.index);
			drow.add(dl);
			drow.add(db);
			cs.add(sw.Box.createVerticalStrut(10));
			cs.add(drow);
			T.choice = db;
		}
		// A second dropdown under the first (Puncta count's bench: the folder its
		// second row is drawn from), or null for none
		T.choice2 = null;
		if (spec.choice2 != null) {
			var drow2 = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 6, 0));
			drow2.setBackground(bg);
			drow2.setAlignmentX(0);
			var dl2 = new sw.JLabel("" + spec.choice2.label);
			dl2.setFont(font);
			var db2 = new sw.JComboBox(R.strings(spec.choice2.items));
			db2.setFont(font);
			if (spec.choice2.index >= 0 && spec.choice2.index < spec.choice2.items.length) db2.setSelectedIndex(spec.choice2.index);
			drow2.add(dl2);
			drow2.add(db2);
			cs.add(sw.Box.createVerticalStrut(6));
			cs.add(drow2);
			T.choice2 = db2;
		}
		// The red line for no channel: room for it always, so nothing moves. A
		// window for one channel that opens with one marked keeps one marked, so
		// there it is never added
		var warn = W.label(" ", 13, W.RED);
		var anyOn = false;
		for (k = 0; k < T.on.length; k++) if (T.on[k]) anyOn = true;
		if (spec.multi || !anyOn) {
			cs.add(sw.Box.createVerticalStrut(4));
			cs.add(warn);
		}
		T.warn = warn;
		root.add(cs);
		root.add(sw.Box.createVerticalStrut(12));

		// THE MASKS ROW, a time-series thresholding
		// program's, over the methods since it is asked before any tuning: its
		// sentence, a row of buttons with one chosen and a line under each, and
		// its red line under them, a warning that refuses nothing. Absent
		// (spec.masks null), nothing is drawn and nothing answered
		T.masksOn = [];
		T.masks = [];
		if (spec.masks != undefined && spec.masks != null) {
			var mk = spec.masks;
			var mAt = 0;
			if (mk.index >= 0 && mk.index < mk.items.length) mAt = mk.index | 0;
			var msec = R.section(mk.label, bg, 13);
			msec.setLayout(new sw.BoxLayout(msec, sw.BoxLayout.Y_AXIS));
			if (mk.text != undefined && mk.text != null && ("" + mk.text) != "") {
				msec.add(this.note(mk.text, font, 0x333333, this.MASKS_WIDTH));
				msec.add(sw.Box.createVerticalStrut(8));
			}
			var mrow = W.line(bg);
			for (k = 0; k < mk.items.length; k++) {
				T.masksOn.push(k == mAt);
				T.masks.push(this.maskChoice(T, mk, k, mrow, k > 0, font));
			}
			msec.add(mrow);
			if (mk.alert != undefined && mk.alert != null && ("" + mk.alert) != "") {
				msec.add(sw.Box.createVerticalStrut(6));
				msec.add(this.note(mk.alert, font, W.RED, this.MASKS_WIDTH));
			}
			root.add(msec);
			root.add(sw.Box.createVerticalStrut(12));
		}

		// The methods, side by side, each with its note
		var ms = new sw.JPanel(new awt.GridLayout(1, spec.methods.length, 16, 0));
		ms.setBackground(bg);
		ms.setAlignmentX(0);
		for (k = 0; k < spec.methods.length; k++) {
			var m = spec.methods[k];
			var col = new sw.JPanel();
			col.setLayout(new sw.BoxLayout(col, sw.BoxLayout.Y_AXIS));
			col.setBackground(bg);
			var b = R.button(m.label, (k == 0) ? R.BLUE : 0, 15);
			b.setAlignmentX(0);
			b.setMaximumSize(new awt.Dimension(32767, b.getPreferredSize().height));
			b.addActionListener(this.method(T, m.label));
			col.add(b);
			// Wrapped to the column; escaped, since a JLabel reads <html> as markup
			var text = ("" + m.note).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
			var note = new sw.JLabel("<html><div style='width: " + this.NOTE_WIDTH + "px'>" + text + "</div></html>");
			note.setFont(font);
			note.setForeground(new awt.Color(0x333333));
			note.setAlignmentX(0);
			col.add(sw.Box.createVerticalStrut(8));
			col.add(note);
			col.add(sw.Box.createVerticalGlue());
			ms.add(col);
			T.methods.push(b);
		}
		root.add(ms);
		T.buttons.first = T.methods[0];

		dlg.getRootPane().setDefaultButton(T.methods[0]);
		dlg.setContentPane(root);
		dlg.pack();
		return T;
	},

	// One channel's toggle, in a function of its own so its listener keeps its
	// own index (ES5 has no block scope)
	channel: function(T, spec, k, row, gap) {
		var awt = Packages.java.awt;
		var W = MeasureWindows;
		var R = SmartRound;
		var b = R.button(spec.channels[k].label, 0, 13);
		W.toggle(b, T.on[k]);
		if (gap) row.add(Packages.javax.swing.Box.createHorizontalStrut(8));
		row.add(b);
		b.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (spec.multi) {
				T.on[k] = !T.on[k];
			} else {
				for (var i = 0; i < T.on.length; i++) T.on[i] = (i == k);
			}
			for (var j = 0; j < T.toggles.length; j++) W.toggle(T.toggles[j], T.on[j]);
			T.warn.setText(" ");
			MeasureSetup.slice(T, spec.channels[k].c);
		} }));
		return b;
	},

	// One button of the one-of section: pressing it marks it alone
	pickChannel: function(T, spec, k, row, gap) {
		var awt = Packages.java.awt;
		var W = MeasureWindows;
		var R = SmartRound;
		var b = R.button(spec.channels[k].label, 0, 13);
		W.toggle(b, T.pickOn[k]);
		if (gap) row.add(Packages.javax.swing.Box.createHorizontalStrut(8));
		row.add(b);
		b.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			for (var i = 0; i < T.pickOn.length; i++) T.pickOn[i] = (i == k);
			for (var j = 0; j < T.picks.length; j++) W.toggle(T.picks[j], T.pickOn[j]);
			MeasureSetup.slice(T, spec.channels[k].c);
		} }));
		return b;
	},

	// One button of the Masks row and the line under it, in a column of its
	// own: pressing it marks it alone, and answers nothing
	maskChoice: function(T, mk, k, row, gap, font) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var W = MeasureWindows;
		var R = SmartRound;
		var col = new sw.JPanel();
		col.setLayout(new sw.BoxLayout(col, sw.BoxLayout.Y_AXIS));
		col.setBackground(row.getBackground());
		col.setAlignmentY(0);
		var b = R.button(mk.items[k], 0, 13);
		W.toggle(b, T.masksOn[k]);
		b.setAlignmentX(0);
		col.add(b);
		var sub = "";
		if (mk.subs != undefined && mk.subs != null && k < mk.subs.length) sub = "" + mk.subs[k];
		if (sub != "") {
			col.add(sw.Box.createVerticalStrut(4));
			col.add(this.note(sub, font, W.HINT, this.MASKS_SUB_WIDTH));
		}
		if (gap) row.add(sw.Box.createHorizontalStrut(16));
		row.add(col);
		b.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			for (var i = 0; i < T.masksOn.length; i++) T.masksOn[i] = (i == k);
			for (var j = 0; j < T.masks.length; j++) W.toggle(T.masks[j], T.masksOn[j]);
		} }));
		return b;
	},

	// Wrapped text of a width, escaped, since a JLabel reads <html> as markup
	note: function(text, font, color, width) {
		var sw = Packages.javax.swing;
		var t = ("" + text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
		var l = new sw.JLabel("<html><div style='width: " + width + "px'>" + t + "</div></html>");
		l.setFont(font);
		l.setForeground(new Packages.java.awt.Color(color));
		l.setAlignmentX(0);
		return l;
	},

	// A pressed channel's slice c on the cell beside the window (0: none)
	slice: function(T, c) {
		if (T.imp != null && c > 0) {
			if (c <= T.imp.getNChannels()) {
				T.imp.setC(c);
				T.imp.updateAndDraw();
			}
		}
	},

	method: function(T, label) {
		var self = this;
		return new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.answer != null) return;
			var any = false;
			for (var i = 0; i < T.on.length; i++) if (T.on[i]) any = true;
			if (!any) {
				T.warn.setText("" + T.spec.noneText);
				T.events.refused++;
				return;
			}
			T.answer = self.answers(T, label);
			T.reply.set("" + T.answer);
			T.latch.countDown();
		} });
	},

	answers: function(T, pressed) {
		var f = [];
		for (var i = 0; i < T.on.length; i++) f.push(T.on[i] ? "1" : "0");
		var out = "button=" + pressed
			+ "\nchannels=" + f.join(",")
			+ "\nchoice=" + ((T.choice != null) ? T.choice.getSelectedIndex() : -1)
			+ "\nchoice2=" + ((T.choice2 != null) ? T.choice2.getSelectedIndex() : -1);
		if (T.picks.length > 0) {
			var at = 0;
			for (var p = 0; p < T.pickOn.length; p++) if (T.pickOn[p]) at = p;
			out = out + "\npick=" + at;
		}
		if (T.masks.length > 0) {
			var ma = 0;
			for (var q = 0; q < T.masksOn.length; q++) if (T.masksOn[q]) ma = q;
			out = out + "\nmasks=" + ma;
		}
		return out;
	},

	show: function(spec) {
		return SmartRound.run(spec, function(s) { return MeasureSetup.build(s); }, "first");
	}
};

/* THE WHOLE SELECTIONS IN THE COLUMN. The 3D plane pages'
 * controls stand in one column on the left, as the segmentation windows' do
 * (FieldSide, in "Thresholding windows.js"), and each row's whole selection
 * stands in it too, under the view controls it goes with: its label,
 * the picture with the lens on it, where a click moves the lens, and right of
 * the picture the row's own controls. Beside the tiles it took a tile's room, or
 * more, from every row.
 *
 * beside() fits the column and the pictures to each other (FieldSide.beside),
 * the whole selections at the largest of SIDES, one row's or two rows', that
 * leaves the column its roomy look, else the largest after it that fits the
 * screen at all.
 * T.over[r] is row r's picture and T.overFit[r] its size, null for a row with
 * nothing to show.
 */
var RowCells = {
	SIDES: [[220, 160, 120], [165, 124, 96]],
	// A row with no controls has the column's width for its picture
	ALONE: 1.5,

	beside: function(spec, rows, bg, lay, fill) {
		var sides = this.SIDES[(rows > 1) ? 1 : 0], F = null;
		var at = function(s) { return function(side, L) { fill(side, L, s); }; };
		for (var k = 0; k < sides.length; k++) {
			F = FieldSide.beside(spec, bg, lay, at(sides[k]));
			if (!F.side.look.close || (k > 0 && F.side.height() <= F.room.h)) break;
		}
		return F;
	},

	// Row r's part of the column: C the whole selection's size (w, h), or null, fitted in s x s
	row: function(side, T, r, label, C, s, controls) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var some = controls.length > 0;
		if (!some) s = Math.min(FieldSide.W, Math.floor(this.ALONE * s));
		var f = (C != null) ? BenchView.fit(C, s, s) : null;
		var name = FieldView.label(BenchView.str(label));
		name.setFont(BenchView.font(true, 13));
		// A long file name is cut, never the column widened for it
		name.setPreferredSize(new awt.Dimension(Math.min(FieldSide.W, name.getPreferredSize().width) | 0, name.getPreferredSize().height | 0));
		name.setToolTipText(BenchView.str(label));
		side.add(name);
		var over = new sw.JLabel();
		over.setHorizontalAlignment(sw.SwingConstants.LEFT);
		over.setVerticalAlignment(sw.SwingConstants.TOP);
		over.setPreferredSize(new awt.Dimension(s | 0, ((f != null) ? f.h : 1) | 0));
		T.over[r] = (f != null) ? over : null;
		T.overFit[r] = (f != null) ? { w: f.w, h: f.h } : null;
		var p = new sw.JPanel(new awt.BorderLayout(8, 0));
		p.setBackground(side.bg);
		p.add(over, awt.BorderLayout.WEST);
		if (some) {
			var c = new sw.JPanel();
			c.setLayout(new sw.BoxLayout(c, sw.BoxLayout.Y_AXIS));
			c.setBackground(side.bg);
			for (var k = 0; k < controls.length; k++) {
				if (k > 0) c.add(sw.Box.createVerticalStrut(6));
				controls[k].setAlignmentX(0);
				controls[k].setMaximumSize(new awt.Dimension(32767, controls[k].getPreferredSize().height | 0));
				c.add(controls[k]);
			}
			p.add(c, awt.BorderLayout.CENTER);
		}
		side.add(p, 4);
	},

	// The point x, y of row r's picture in the selection's own pixels, or null off it
	at: function(T, r, C, x, y) {
		var f = T.overFit[r];
		if (f == null || C == null || x < 0 || y < 0 || x >= f.w || y >= f.h) return null;
		return [Math.floor(x * C.w / f.w), Math.floor(y * C.h / f.h)];
	},

	// A click on row r's picture puts its lens there (T.overClick), while live() allows it
	listen: function(T, live) {
		var awt = Packages.java.awt;
		var hand = awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR);
		var one = function(r) {
			var go = function(e) { if (live()) T.overClick(r, e.getX(), e.getY()); };
			T.over[r].setCursor(hand);
			T.over[r].setToolTipText("Click where the magnified view should look");
			T.over[r].addMouseListener(new awt.event.MouseListener({
				mousePressed: function(e) {},
				mouseReleased: go,
				mouseClicked: function(e) {}, mouseEntered: function(e) {}, mouseExited: function(e) {}
			}));
		};
		for (var r = 0; r < T.over.length; r++) { if (T.over[r] != null) one(r); }
	},

	// The window's content: the column left of the pictures, comp, h tall
	root: function(T, bg, side, comp, h) {
		var root = new Packages.javax.swing.JPanel(new Packages.java.awt.BorderLayout());
		root.setBackground(bg);
		T.side = side;
		root.add(side.panel(h), Packages.java.awt.BorderLayout.WEST);
		root.add(comp, Packages.java.awt.BorderLayout.CENTER);
		return root;
	},

	/* A picture's rectangles (the window's L) moved to the middle of a
	 * picture w x h, which L is from then on
	 */
	centre: function(L, w, h) {
		var dx = Math.floor((w - L.width) / 2), dy = Math.floor((h - L.height) / 2);
		var mv = function(q) {
			if (q == null) return;
			if (q.x != undefined) q.x += dx;
			q.y += dy;
		};
		for (var r = 0; r < L.rows.length; r++) {
			var R = L.rows[r];
			R.labelX += dx;
			R.labelY += dy;
			var all = [R.band, R.judge, R.v3].concat(R.tiles, (R.captions != null) ? R.captions : [],
				(R.caps != null) ? R.caps : [], (R.strips != null) ? R.strips : [], (R.stripCaps != null) ? R.stripCaps : []);
			for (var k = 0; k < all.length; k++) mv(all[k]);
		}
		L.width = w;
		L.height = h;
	}
};

/* A Z-STACK'S TILES IN 3D (BenchRound and BenchMany). A routine whose base
 * says how deep its planes are (base) gives the window a button, Show planes and
 * Show 3D. In 3D a tile shows the lens's piece of the stack through the compiled
 * renderer (Render 3D.groovy): the objects over the signal, each in a color of
 * its own, as tubes along their center lines where the routine hands those over
 * (mask), else as surfaces. The tiles are still pictures, all from one angle, so
 * they compare setting by setting: a second button (look) swaps the tubes for the
 * surfaces, and Render in 3D (BenchPopup) opens a row to be turned. They open in
 * 3D unless the base says otherwise.
 *
 * WHAT A ROUTINE HANDS OVER rides on its images, as a property of each, so it
 * follows an image the search renames and goes when nothing holds the image:
 *   base(id, depth, squash, planes)   depth a plane's step over the pixel size;
 *                     squash what the 3D picture draws z shorter by, for the
 *                     microscope's stretch along z (1 for true spacing); planes
 *                     true to open on the planes
 *   mask(id, labels, lines, places, step)   optional. labels a 16-bit stack of the
 *                     mask's planes, each object's number; without it touching
 *                     objects share a color. lines an 8-bit stack of their center
 *                     lines, 255 on a line and 1 to 254 on a piece left with none;
 *                     places each of its planes' place among the mask's, from 1;
 *                     step the depth of its planes over the pixel size
 * Both answer "1", or "0" where the image is not open. The labels and lines may
 * be closed afterwards.
 */
var BenchDepth = {
	KEY: "fluoromap.depth",
	WORDS: ["Show planes", "Show 3D"],
	// The other button's, where a window's own spec names none: which picture of the two
	VIEWS: ["Show object view", "Show network view"],
	HINT_ONE: "Drag to turn, scroll to zoom",
	// The opening tilt in degrees, 0 looking down on the cell. The renderer's own
	// suits a wide panel, and leaves a square tile half empty
	TILT: 30,
	PER_DEGREE: 2,
	// Planes shown past the first and last with an object on them
	MARGIN: 1,

	// The image of an ID, or the ImagePlus it is given
	imageOf: function(id) {
		if (id != null && typeof id == "object") return id;
		return (id != null && Math.round(id) != 0) ? Packages.ij.WindowManager.getImage(Math.round(id) | 0) : null;
	},

	// A stack holding the same pixels, good after the image has closed
	held: function(id, type) {
		var imp = this.imageOf(id);
		if (imp == null || imp.getType() != type) return null;
		var st = imp.getStack(), all = [];
		for (var z = 1; z <= imp.getStackSize(); z++) all.push(st.getPixels(z | 0));
		return this.stackOf(all, imp.getWidth(), imp.getHeight());
	},
	stackOf: function(pixels, w, h) {
		var st = new Packages.ij.ImageStack(w | 0, h | 0);
		for (var z = 0; z < pixels.length; z++) st.addSlice("", pixels[z]);
		return st;
	},

	base: function(id, depth, squash, planes) {
		var imp = this.imageOf(id);
		if (imp == null) return "0";
		var m = new Packages.java.util.HashMap();
		m.put("depth", "" + depth);
		m.put("squash", "" + squash);
		m.put("planes", (planes === true) ? "1" : "0");
		imp.setProperty(this.KEY, m);
		return "1";
	},

	mask: function(id, labels, lines, places, step) {
		var imp = this.imageOf(id), IP = Packages.ij.ImagePlus;
		if (imp == null) return "0";
		var m = new Packages.java.util.HashMap(), lab = this.held(labels, IP.GRAY16), lin = this.held(lines, IP.GRAY8);
		if (lab != null) m.put("labels", lab);
		if (lin != null && places != null && places.length == lin.getSize()) {
			var at = Packages.java.lang.reflect.Array.newInstance(Packages.java.lang.Double.TYPE, places.length | 0);
			for (var j = 0; j < places.length; j++) at[j] = Number(places[j]);
			m.put("lines", lin);
			m.put("places", at);
			m.put("step", "" + step);
		}
		imp.setProperty(this.KEY, m);
		return "1";
	},

	renderer: function() { return PlaneRound.renderer3d(); },

	/* One selection's part of the model: C its cell (stacked), baseId its image
	 * and list its masks, [{ id, planes }], planes their pixels with the projection
	 * first, from the one the others take their objects' colors from. Null when the
	 * routine hands nothing over, or with no renderer.
	 */
	row: function(C, baseId, list, from) {
		var imp = this.imageOf(baseId), R3 = this.renderer();
		if (C == null || C.planes == null || imp == null || R3 == null) return null;
		var about = imp.getProperty(this.KEY), IP = Packages.ij.ImagePlus, BP = Packages.ij.process.ByteProcessor;
		if (about == null) return null;
		var n = C.planes.length - 1, lo = 0, hi = 0, all = [];
		for (var k = 0; k < list.length; k++) {
			var P = list[k].planes;
			if (P == null || P.length != n + 1) { all.push(null); continue; }
			var its = this.imageOf(list[k].id).getProperty(this.KEY);
			var lab = (its != null) ? its.get("labels") : null, lin = (its != null) ? its.get("lines") : null;
			if (lab != null && (lab.getSize() != n || lab.getWidth() != C.w || lab.getHeight() != C.h)) lab = null;
			if (lab == null || lin != null && (lin.getWidth() != C.w || lin.getHeight() != C.h)) lin = null;
			all.push({ labels: lab, objects: (lab != null) ? lab : this.stackOf(P.slice(1), C.w, C.h), lines: lin,
				places: (lin != null) ? its.get("places") : null, step: (lin != null) ? Number(its.get("step")) : 0 });
			for (var z = 1; z <= n; z++) {
				if (z >= lo && z <= hi && lo > 0) continue;
				if (!(new BP(C.w | 0, C.h | 0, P[z]).getStats().max > 0)) continue;
				if (lo == 0 || z < lo) lo = z;
				if (z > hi) hi = z;
			}
		}
		if (lo == 0) { lo = 1; hi = n; }
		var like = null;
		for (var m = 0; m < all.length; m++) {
			if (all[m] == null || all[m].labels == null) continue;
			if (like == null || m == from) like = all[m];
		}
		for (var u = 0; like != null && u < all.length; u++) {
			if (all[u] == null || all[u].labels == null || all[u] === like) continue;
			all[u].labels = this.matched(all[u].labels, like.labels);
			all[u].objects = all[u].labels;
		}
		return { R3: R3, depth: Number(about.get("depth")), squash: Math.max(1, Number(about.get("squash"))), planes: ("" + about.get("planes")) == "1",
			base: this.stackOf(C.planes.slice(1), C.w, C.h), region: (C.region != null) ? this.stackOf([C.region], C.w, C.h) : null,
			z1: Math.max(1, lo - this.MARGIN), z2: Math.min(n, hi + this.MARGIN), cols: all };
	},

	/* Labels lab renumbered after labels ref, the same cell's under other settings,
	 * so an object keeps its color from column to column: each takes the number of
	 * the ref object it shares most voxels with, the largest claim first, and one
	 * whose number is taken, or that meets none, gets a number past them all. A
	 * new stack. One pass over the voxels, both numbers in one 16-bit value: the
	 * MOST largest objects of each, the smaller ones left with numbers of their own.
	 */
	MOST: 250,
	matched: function(lab, ref) {
		var ij = Packages.ij, A = Packages.java.lang.reflect.Array, INT = Packages.java.lang.Integer.TYPE, k;
		var a = this.flat(lab), b = this.flat(ref), na = this.largest(a), nb = this.largest(b), K = nb.list.length + 1;
		var ta = A.newInstance(INT, 65536), tb = A.newInstance(INT, 65536);
		for (k = 0; k < na.list.length; k++) ta[na.list[k]] = (k + 1) * K;
		for (k = 0; k < nb.list.length; k++) tb[nb.list[k]] = k + 1;
		var pair = a.duplicate();
		pair.applyTable(ta);
		b.applyTable(tb);
		pair.copyBits(b, 0, 0, ij.process.Blitter.ADD);
		var h = pair.getHistogram(), claims = [];
		for (var i = 0; i < na.list.length; i++) {
			for (var j = 1; j < K; j++) {
				var at = (i + 1) * K + j;
				if (at < h.length && h[at] > 0) claims.push({ mine: na.list[i], its: nb.list[j - 1], n: h[at] });
			}
		}
		claims.sort(function(x, y) { return y.n - x.n; });
		var to = A.newInstance(INT, 65536), given = {}, taken = {}, next = nb.top;
		for (k = 0; k < claims.length; k++) {
			var c = claims[k];
			if (given[c.mine] === true || taken[c.its] === true) continue;
			to[c.mine] = c.its;
			given[c.mine] = true;
			taken[c.its] = true;
		}
		for (k = 1; k <= na.top; k++) { if (given[k] !== true) to[k] = ++next; }
		a.applyTable(to);
		var out = new ij.ImageStack(lab.getWidth(), lab.getHeight()), H = lab.getHeight();
		for (var z = 0; z < lab.getSize(); z++) {
			a.setRoi(0, (z * H) | 0, lab.getWidth(), H);
			out.addSlice("", a.crop().getPixels());
		}
		return out;
	},
	// A label stack as one tall 16-bit picture, its planes under one another
	flat: function(st) {
		var tall = new Packages.ij.process.ShortProcessor(st.getWidth(), (st.getHeight() * st.getSize()) | 0);
		for (var z = 0; z < st.getSize(); z++) tall.insert(st.getProcessor((z + 1) | 0), 0, (z * st.getHeight()) | 0);
		return tall;
	},
	// Its numbers, { list: the MOST with the most voxels, top: the highest }
	largest: function(tall) {
		var h = tall.getHistogram(), all = [];
		for (var v = 1; v < h.length; v++) { if (h[v] > 0) all.push([v, h[v]]); }
		var top = (all.length > 0) ? all[all.length - 1][0] : 0, list = [];
		all.sort(function(x, y) { return y[1] - x[1]; });
		for (var k = 0; k < all.length && k < this.MOST; k++) list.push(all[k][0]);
		return { list: list, top: top };
	},

	// Whether any row has a 3D picture, and whether the tiles open on the planes
	has: function(D) {
		for (var r = 0; D != null && r < D.length; r++) { if (D[r] != null) return true; }
		return false;
	},
	opens: function(D) {
		for (var r = 0; r < D.length; r++) { if (D[r] != null && D[r].planes) return false; }
		return this.has(D);
	},

	// The part of lens rectangle q that lies on cell C
	within: function(C, q) {
		var x = Math.max(0, q.x), y = Math.max(0, q.y);
		return { x: x, y: y, w: Math.max(1, Math.min(C.w, q.x + q.w) - x), h: Math.max(1, Math.min(C.h, q.y + q.h) - y) };
	},
	cut: function(st, q) {
		return new Packages.ij.ImagePlus("", st.crop(q.x | 0, q.y | 0, 0, q.w | 0, q.h | 0, st.getSize() | 0));
	},

	/* Labels lab, cut to the lens, less each object with no center line inside it:
	 * the edge of one whose line runs outside, which the renderer would draw as a
	 * lump beside the tubes. An object that has no line anywhere is marked in lines
	 * (1 to 254) and stays.
	 */
	lined: function(lab, lin, places) {
		var ij = Packages.ij, n = lab.getStackSize(), top = 0, seen = {}, z;
		for (z = 1; z <= n; z++) top = Math.max(top, lab.getStack().getProcessor(z | 0).getStats().max);
		if (!(top > 0)) return lab;
		for (var j = 0; j < places.length; j++) {
			var on = lin.getStack().getProcessor((j + 1) | 0), near = Math.floor(Number(places[j]));
			if (!(on.getStats().max > 0)) continue;
			for (var s = 0; s < 2; s++) {
				if (near + s < 1 || near + s > n) continue;
				var ip = lab.getStack().getProcessor((near + s) | 0);
				ip.setMask(on);
				var h = ip.getHistogram();
				for (var v = 1; v < h.length && v <= top; v++) { if (h[v] > 0) seen[v] = true; }
				ip.setMask(null);
			}
		}
		var keep = Packages.java.lang.reflect.Array.newInstance(Packages.java.lang.Integer.TYPE, 65536);
		for (var k in seen) keep[k | 0] = k | 0;
		for (z = 1; z <= n; z++) lab.getStack().getProcessor(z | 0).applyTable(keep);
		return lab;
	},

	/* Mask column c of D in 3D, w x h, at lens rectangle q: its network, tubes
	 * along the center lines, or with objects true each object's surface, which is
	 * all there is of a mask with no lines. H is the row's kept view, signal, scenes
	 * and pictures, made again when the lens moves (its angle stays) and drawn again
	 * when the view has turned.
	 */
	frame: function(D, H, c, q, w, h, gain, hide, objects) {
		var K = D.cols[c], key = q.x + "|" + q.y + "|" + q.w + "|" + q.h;
		if (K == null) return null;
		var net = K.lines != null && objects !== true, at = net ? c : c + D.cols.length;
		var zs = D.depth / D.squash;
		if (H.view == null) {
			H.view = D.R3.view();
			H.view.turn(0, (H.view.getEl() - this.TILT) * this.PER_DEGREE);
		}
		if (H.key != key) {
			H.key = key;
			H.base = this.cut(D.base, q);
			H.signal = D.R3.signal(H.base, (D.region != null) ? this.cut(D.region, q) : null, D.z1 | 0, D.z2 | 0, zs);
			H.signal.setBox(null);
			H.view.setScale(H.scale);
			H.scale = -1;
			H.scenes = [];
			H.drawn = [];
		}
		if (H.scenes[at] === undefined) {
			H.scenes[at] = this.scene(D, K, H.base, q, net);
			H.scenes[at].setBox(null);
		}
		var as = H.turned + "|" + w + "|" + h + "|" + (hide ? 1 : 0), was = H.drawn[at];
		if (was != null && was.as == as) return was.img;
		// The renderer paints into one image of its own, so a tile keeps a copy
		var BI = Packages.java.awt.image.BufferedImage, img = (was != null && was.img.getWidth() == w && was.img.getHeight() == h) ? was.img : new BI(w | 0, h | 0, BI.TYPE_INT_RGB);
		var g = img.createGraphics();
		g.drawImage(H.view.render(H.scenes[at], H.signal, w | 0, h | 0, 1, gain, !hide), 0, 0, null);
		g.dispose();
		H.drawn[at] = { as: as, img: img };
		return img;
	},

	// What mask column K of D is drawn from at lens rectangle q, over base, the signal's piece there: net its tubes, else its surfaces
	scene: function(D, K, base, q, net) {
		var ob = this.cut(K.objects, q), zs = D.depth / D.squash;
		if (!net) return D.R3.scene(ob, base, D.z1 | 0, D.z2 | 0, zs);
		var ln = this.cut(K.lines, q);
		return D.R3.tubes(this.lined(ob, ln, K.places), ln, base, D.z1 | 0, D.z2 | 0, zs, K.places, K.step / D.squash);
	},

	// A row's kept view before its first picture; scale the zoom that one opens at, -1 to fit
	fresh: function() { return { view: null, scale: -1, key: "", base: null, signal: null, scenes: [], drawn: [], turned: 0 }; },
	turn: function(H, dx, dy) {
		if (H.view == null) return;
		H.view.turn(dx, dy);
		H.turned++;
	},
	zoom: function(H, notches, w, h) {
		if (H.view == null) return;
		H.view.zoom(notches, w / 2, h / 2, w | 0, h | 0);
		H.turned++;
	},

	/* Plane p of mask column c inside q as colors, one a pixel, 0 off every
	 * object, for compose: each object the color its 3D picture has, so a pair of
	 * pieces that share one join on another plane. Null without labels.
	 */
	paint: function(D, c, p, q) {
		var K = (D != null) ? D.cols[c] : null, ij = Packages.ij;
		if (K == null || K.labels == null) return null;
		var here = new ij.process.ShortProcessor(q.w | 0, q.h | 0);
		here.insert(K.labels.getProcessor(p | 0), -q.x | 0, -q.y | 0);
		var A = Packages.java.lang.reflect.Array, T = Packages.java.lang.Integer.TYPE;
		var hues = A.newInstance(T, 65536), top = here.getStats().max, out = A.newInstance(T, (q.w * q.h) | 0), px = here.getPixels();
		for (var v = 1; v <= top; v++) {
			var hu = v * 0.6180339887;
			hues[v] = Packages.java.awt.Color.HSBtoRGB(hu - Math.floor(hu), 0.55, 0.95) & 0xFFFFFF;
		}
		for (var i = 0; i < out.length; i++) { if (px[i] != 0) out[i] = hues[px[i] & 0xFFFF]; }
		return out;
	},

	// The plane with the most of mask column c inside q, from 1; 0 with none
	fullest: function(D, c, q) {
		var K = (D != null) ? D.cols[c] : null, best = 0, most = 0;
		if (K == null) return 0;
		for (var z = 1; z <= K.objects.getSize(); z++) {
			var ip = K.objects.getProcessor(z | 0);
			ip.setRoi(q.x | 0, q.y | 0, q.w | 0, q.h | 0);
			var h = ip.getHistogram(), n = q.w * q.h - h[0];
			if (n > most) { most = n; best = z; }
		}
		return best;
	},

	// The button, in the bench's look or plain beside a preview's gray ones; press
	// follows S.three's change
	button: function(S, press, padV, plain) { return this.swap(S, "three", [this.WORDS[1], this.WORDS[0]], press, padV, plain); },
	// The swap between the two pictures (S.objects), null when no mask has center
	// lines. For the 3D alone: enabled(on) as S.three goes
	look: function(D, S, press, padV, plain) {
		var lined = false;
		for (var r = 0; r < D.length; r++) {
			for (var c = 0; D[r] != null && c < D[r].cols.length; c++) { if (D[r].cols[c] != null && D[r].cols[c].lines != null) lined = true; }
		}
		return lined ? this.swap(S, "objects", this.VIEWS, press, padV, plain) : null;
	},
	// A button that turns S[key] on and off, words[0] on it while off, sized for the longer
	swap: function(S, key, words, press, padV, plain) {
		var b = SmartRound.button(words[1], (plain === true) ? 0 : SmartRound.SLATE, (plain === true) ? 13 : 15, padV), d = b.getPreferredSize();
		b.setText(words[0]);
		var d2 = b.getPreferredSize();
		b.setPreferredSize(new Packages.java.awt.Dimension((Math.max(d.width, d2.width) + 4) | 0, Math.max(d.height, d2.height) | 0));
		b.setText(S[key] ? words[1] : words[0]);
		FieldView.on(b, function() {
			S[key] = !S[key];
			b.setText(S[key] ? words[1] : words[0]);
			press();
		});
		return b;
	}
};

/* A ROW IN 3D, IN A WINDOW OF ITS OWN (the bench on z-stacks, where the routine
 * hands it over). A button at the right end of the row's heading, Render in 3D,
 * opens the row's whole selection at the settings of the column picked, or at the
 * current ones while none is (picked): inside a box with distances along its edges,
 * the signal in gray and each object in a color of its own, the color it has in
 * every column (BenchDepth.row).
 *
 * FOR LOOKING ONLY. Drag to turn, right-drag or Shift-drag to move, scroll to zoom
 * on the cursor, and close it by its button, its corner or Escape. It answers
 * nothing and marks nothing, and the bench stays live beside it. It turns about
 * the point at the middle of the picture (P.at, in the scene's own coordinates),
 * so a corner zoomed in on stays in sight while it is turned. Hide overlay leaves
 * the signal and the box, in this window alone, until Show overlay.
 *
 * Kept up while the bench goes on (follow, refill): another column picked goes into
 * it from the same side, and so do the row's next pictures after a press, at the same
 * place while the row is on the same selection. It belongs to the bench's window and
 * closes with it.
 *
 * WHAT IT IS DRAWN FROM: the bench's own planes, and a property, KEY, on two images.
 *   on a row's base    a map: squash, what z is drawn squashed by (its spacing is
 *                      the image's own calibration)
 *   on a column's mask a list, a plane each: its objects by number, 0 off them, as
 *                      16-bit values, the high byte first, deflated. Held packed,
 *                      since a round holds them for every column of both rows
 * A mask without it still shows, with touching objects in one color.
 * A row whose tiles are 3D pictures (BenchDepth) needs neither: its window is drawn
 * from what they are, in the view they show, its networks or its objects, and goes
 * to the other with them.
 */
var BenchPopup = {
	KEY: "fluoromap.popup",
	BUTTON: "Render in 3D",
	CLOSE: "Close",
	HIDE: ["Hide overlay", "Show overlay"],
	HINT: "Drag to turn, right-drag to move, scroll to zoom",
	// Room over and under a selection for the words of its box's axes
	WORDS: 20,
	// How far out the whole selection can be zoomed, as a share of the zoom that fits it, and how far in, in screen pixels a pixel
	FAR: 0.5,
	NEAR: 60,

	// n 16-bit values from their deflated bytes, the high byte first
	unpack: function(packed, n) {
		var io = Packages.java.io, A = Packages.java.lang.reflect.Array;
		var bytes = A.newInstance(Packages.java.lang.Byte.TYPE, (2 * n) | 0), px = A.newInstance(Packages.java.lang.Short.TYPE, n | 0);
		var from = new io.DataInputStream(new Packages.java.util.zip.InflaterInputStream(new io.ByteArrayInputStream(packed)));
		from.readFully(bytes);
		from.close();
		Packages.java.nio.ByteBuffer.wrap(bytes).asShortBuffer().get(px);
		return px;
	},

	/* What row r's window is drawn from, read once with the bench's model: solid, what
	 * its tiles' 3D pictures are drawn from, where they are ones, else null without a
	 * stack, without KEY on its base, or without the renderer. numbers are the columns'
	 * packed objects, null for one that has none.
	 */
	of: function(C, base, masks, solid) {
		if (solid != null) return { solid: solid, cal: BenchDepth.imageOf(base).getCalibration().copy() };
		var imp = BenchDepth.imageOf(base), about = (imp != null) ? imp.getProperty(this.KEY) : null;
		if (C == null || C.planes == null || about == null || BenchDepth.renderer() == null) return null;
		var numbers = [];
		for (var c = 0; c < masks.length; c++) {
			var m = BenchDepth.imageOf(masks[c]);
			numbers.push((m != null) ? m.getProperty(this.KEY) : null);
		}
		return { squash: Math.max(1, Number(about.get("squash"))), cal: imp.getCalibration().copy(), numbers: numbers };
	},

	// Row r's signal and what its scenes are made of: { D, signal, base, box, drawn }, drawn the scenes made so far (scene)
	scenes: function(M, r) {
		var C = M.cells[r], K = M.popup[r], IP = Packages.ij.ImagePlus, n = C.planes.length - 1, list = [], c, z;
		var cal = K.cal, depth = (cal.pixelWidth > 0 && cal.pixelDepth > 0) ? cal.pixelDepth / cal.pixelWidth : 1;
		var base = new IP("", BenchDepth.stackOf(C.planes.slice(1), C.w, C.h));
		base.setCalibration(cal);
		if (K.solid == null) BenchDepth.base(base, depth, K.squash, true);
		for (c = 0; K.solid == null && c < M.deep[r].length; c++) {
			var P = M.deep[r][c], stand = null;
			if (P != null) {
				stand = new IP("", BenchDepth.stackOf(P.slice(1), C.w, C.h));
				var packed = K.numbers[c];
				if (packed != null && packed.size() == n) {
					var px = [];
					for (z = 0; z < n; z++) px.push(this.unpack(packed.get(z | 0), C.w * C.h));
					BenchDepth.mask(stand, new IP("", BenchDepth.stackOf(px, C.w, C.h)), null, null, 0);
				}
			}
			list.push({ id: stand, planes: P });
		}
		// Every column is read, since an object's color is matched across them
		var D = (K.solid != null) ? K.solid : BenchDepth.row(C, base, list, Math.max(0, M.dense[r]));
		if (D == null) return null;
		var region = (D.region != null) ? new IP("", D.region) : null;
		var out = { D: D, signal: D.R3.signal(base, region, D.z1 | 0, D.z2 | 0, D.depth / D.squash), base: base, drawn: {} };
		out.box = out.signal.getBox();
		return out;
	},
	// Column c's scene in N (scenes), made once: its objects, or without objects its network where it has one. Null without a mask
	scene: function(N, c, objects) {
		var D = N.D, K = D.cols[c], net = K != null && K.lines != null && objects !== true, key = c + (net ? "n" : "o");
		if (K == null) return null;
		if (N.drawn[key] == null) N.drawn[key] = BenchDepth.scene(D, K, N.base, { x: 0, y: 0, w: D.base.getWidth(), h: D.base.getHeight() }, net);
		return N.drawn[key];
	},
	// The column on show: the one picked, else the current settings' own, else the first
	picked: function(spec, S) {
		if (S.col >= 0 && S.col < spec.columns.length) return S.col;
		for (var c = 0; c < spec.columns.length; c++) { if (spec.columns[c].current == true) return c; }
		return 0;
	},

	// The view of a selection not looked at yet: from above, a little tilted, all of it in sight
	fresh: function(P) {
		P.view = P.now.D.R3.view();
		P.view.turn(0, (P.view.getEl() - BenchDepth.TILT) * BenchDepth.PER_DEGREE);
		P.at = [0, 0, 0];
		P.scale = -1;
	},
	/* The view's scale and place from P.scale and P.at, for a panel w x h: the point
	 * P.at in the middle. A new size keeps how far in it is.
	 */
	aim: function(P, w, h) {
		var v = P.view, fit = v.fitBox(P.now.box, w | 0, Math.max(40, h - this.WORDS) | 0);
		if (P.scale > 0 && P.size != null && (P.size.w != w || P.size.h != h)) P.scale = P.scale * fit / P.size.fit;
		P.size = { w: w, h: h, fit: fit };
		if (!(P.scale > 0)) P.scale = fit;
		P.scale = Math.max(this.FAR * fit, Math.min(Math.max(fit, this.NEAR), P.scale));
		var a = P.at, R = this.rows(v);
		v.setScale(P.scale);
		v.setPanX(-P.scale * (R[0][0] * a[0] + R[0][1] * a[1] + R[0][2] * a[2]));
		v.setPanY(-P.scale * (R[1][0] * a[0] + R[1][1] * a[1] + R[1][2] * a[2]));
	},
	// The scene's directions that run right and down the screen
	rows: function(v) {
		return [[v.getR00(), v.getR01(), v.getR02()], [v.getR10(), v.getR11(), v.getR12()]];
	},
	/* The middle moved by x, y screen pixels at scale s, and kept inside the box. Any
	 * point on its line of sight is the same place on screen: it takes the one halfway
	 * through the box, and only a line that misses the box is brought back to it.
	 */
	shift: function(P, x, y, s) {
		var R = this.rows(P.view), b = P.now.box, low = [-b.getHx(), -b.getHy(), b.getZ0()], high = [b.getHx(), b.getHy(), b.getZ1()], a = P.at, k;
		var u = R[0], v = R[1], d = [u[1] * v[2] - u[2] * v[1], u[2] * v[0] - u[0] * v[2], u[0] * v[1] - u[1] * v[0]], from = -1e9, to = 1e9;
		for (k = 0; k < 3; k++) {
			a[k] += (x * u[k] + y * v[k]) / s;
			if (Math.abs(d[k]) < 1e-9) {
				if (a[k] < low[k] || a[k] > high[k]) to = -1e9;
				continue;
			}
			var t1 = (low[k] - a[k]) / d[k], t2 = (high[k] - a[k]) / d[k];
			from = Math.max(from, Math.min(t1, t2));
			to = Math.min(to, Math.max(t1, t2));
		}
		for (k = 0; k < 3; k++) a[k] = Math.max(low[k], Math.min(high[k], a[k] + ((from <= to) ? d[k] * (from + to) / 2 : 0)));
	},
	turn: function(P, dx, dy) { P.view.turn(dx, dy); },
	move: function(P, dx, dy) { this.shift(P, -dx, -dy, P.scale); },
	// notches of the wheel, about the point x, y from the panel's middle
	zoom: function(P, notches, x, y) {
		var was = P.scale, fit = P.size.fit;
		P.scale = Math.max(this.FAR * fit, Math.min(Math.max(fit, this.NEAR), was * Math.pow(1.15, -notches)));
		this.shift(P, x / was - x / P.scale, y / was - y / P.scale, 1);
	},

	/* The picture, W x H: the row's words and the hint on top, then column P.col with
	 * its letter, and its count under it, without its objects while P.hide. Sets P.panel, its rectangle. The signal is on
	 * its own brightest, which is how the renderer reads it, and not on the tiles' gain
	 * besides.
	 */
	render: function(P, spec, M, r, W, H) {
		var V = BenchView, awt = Packages.java.awt, cv = FieldView.canvas({ width: W, height: H }), g = cv.g, PAD = V.PAD, c = P.col;
		g.setFont(V.font(true, 14));
		var fT = g.getFontMetrics();
		g.setColor(new awt.Color(V.INK));
		V.text(g, P.words, PAD, PAD + fT.getAscent());
		g.setFont(V.font(false, 13));
		var fH = g.getFontMetrics();
		g.setColor(new awt.Color(V.SOFT));
		V.text(g, this.HINT, PAD, PAD + fT.getHeight() + 2 + fH.getAscent());
		g.setFont(V.font(true, 13));
		var fC = g.getFontMetrics(), top = PAD + fT.getHeight() + 2 + fH.getHeight() + 8;
		var q = P.panel = { x: PAD, y: top, w: Math.max(40, W - 2 * PAD), h: Math.max(40, H - top - fC.getHeight() - 8) };
		this.aim(P, q.w, q.h);
		g.drawImage(P.view.render(this.scene(P.now, c, P.objects), P.now.signal, q.w | 0, q.h | 0, 1, 1, P.hide !== true), q.x | 0, q.y | 0, null);
		V.stamp(g, q, V.str(spec.columns[c].label));
		var words = BenchRound.caption(spec, M, r, c)[0];
		g.setColor(new awt.Color(V.INK));
		g.setFont(V.font(true, 13));
		V.text(g, words, q.x + Math.floor((q.w - fC.stringWidth(words)) / 2), q.y + q.h + 4 + fC.getAscent());
		g.dispose();
		return cv.img;
	},
	// The window's first size over a bench W x H: the selection's own shape, no more than three fifths of the width, so a column can be picked beside it
	room: function(box, W, H) {
		var wide = box.getHx() / Math.max(1e-6, box.getHy()), most = Math.max(400, H - 140), OVER = 110;
		var w = Math.max(700, Math.min(Math.round(0.6 * W), Math.round((most - OVER) * wide)));
		return { w: w, h: Math.max(400, Math.min(most, Math.round(w / wide) + OVER)) };
	},

	// Row r's words over its pictures, its frame with them on a time series
	words: function(spec, M, r) {
		var F = M.frames[r];
		return BenchView.str(spec.rows[r].label) + ((F != null) ? ", " + BenchFrames.name(F, F.at).toLowerCase() : "");
	},

	/* The window of row r, over the bench's (T.dialog), or that one brought forward
	 * when it is up. T.popups holds them by row.
	 */
	open: function(T, spec, M, r) {
		var up = T.popups[r];
		if (up != null && up.window.isDisplayable()) {
			up.window.toFront();
			return;
		}
		var P = this.make(T, spec, M, r);
		if (P == null) return;
		T.popups[r] = P;
		P.window.setVisible(true);
	},

	// It, not on screen yet, or null with nothing to draw
	make: function(T, spec, M, r) {
		var awt = Packages.java.awt, sw = Packages.javax.swing, self = this;
		var P = { now: null, view: null, at: [0, 0, 0], scale: -1, size: null, panel: null, words: "", col: 0, objects: false, hide: false };
		var d = new sw.JDialog(T.dialog, this.BUTTON + ": row " + (r + 1), false);
		var bg = new awt.Color(BenchView.BG), view = new sw.JLabel();
		P.window = d;
		P.label = view;
		P.paint = function() {
			P.col = self.picked(spec, T.S);
			P.objects = T.S.objects === true;
			P.picture = self.render(P, spec, M, r, Math.max(200, view.getWidth()), Math.max(160, view.getHeight()));
			view.setIcon(new sw.ImageIcon(P.picture));
		};
		// The row's pictures in force, the view kept where the row is on the same selection
		P.fill = function(same) {
			T.dialog.setCursor(awt.Cursor.getPredefinedCursor(awt.Cursor.WAIT_CURSOR));
			try {
				P.now = (M.popup[r] != null) ? self.scenes(M, r) : null;
			} finally {
				T.dialog.setCursor(awt.Cursor.getDefaultCursor());
			}
			if (P.now == null) return false;
			P.words = self.words(spec, M, r);
			if (P.view == null || !same) self.fresh(P);
			return true;
		};
		if (!P.fill(false)) return null;
		var room = this.room(P.now.box, T.dialog.getWidth(), T.dialog.getHeight());
		view.setPreferredSize(new awt.Dimension(room.w | 0, room.h | 0));
		var drag = null;
		view.addMouseListener(new awt.event.MouseListener({
			mousePressed: function(e) { drag = { x: e.getX(), y: e.getY(), move: sw.SwingUtilities.isRightMouseButton(e) || e.isShiftDown() }; },
			mouseReleased: function(e) { drag = null; },
			mouseClicked: function(e) {}, mouseEntered: function(e) {}, mouseExited: function(e) {}
		}));
		view.addMouseMotionListener(new awt.event.MouseMotionListener({
			mouseMoved: function(e) {},
			mouseDragged: function(e) {
				if (drag == null) return;
				var dx = e.getX() - drag.x, dy = e.getY() - drag.y;
				drag.x = e.getX();
				drag.y = e.getY();
				if (drag.move) self.move(P, dx, dy);
				else self.turn(P, dx, dy);
				P.paint();
			}
		}));
		view.addMouseWheelListener(new awt.event.MouseWheelListener({ mouseWheelMoved: function(e) {
			// About the cursor where it is over the picture, else about the middle
			var q = P.panel, over = BenchView.inside(q, e.getX(), e.getY());
			self.zoom(P, e.getPreciseWheelRotation(), over ? e.getX() - q.x - q.w / 2 : 0, over ? e.getY() - q.y - q.h / 2 : 0);
			P.paint();
		} }));
		view.addComponentListener(new awt.event.ComponentListener({
			componentResized: function(e) { P.paint(); }, componentMoved: function(e) {}, componentShown: function(e) {}, componentHidden: function(e) {}
		}));
		P.close = function() { d.dispose(); };
		var foot = new sw.JPanel(new awt.BorderLayout()), b = SmartRound.button(this.CLOSE, 0, 13, 6);
		foot.setBackground(bg);
		foot.setBorder(sw.BorderFactory.createEmptyBorder(0, BenchView.PAD, 12, BenchView.PAD));
		P.hider = BenchDepth.swap(P, "hide", this.HIDE, function() { P.paint(); }, 6, true);
		foot.add(P.hider, awt.BorderLayout.WEST);
		foot.add(b, awt.BorderLayout.EAST);
		FieldView.on(b, P.close);
		var root = new sw.JPanel(new awt.BorderLayout());
		root.setBackground(bg);
		root.add(view, awt.BorderLayout.CENTER);
		root.add(foot, awt.BorderLayout.SOUTH);
		d.setContentPane(root);
		d.setDefaultCloseOperation(sw.WindowConstants.DISPOSE_ON_CLOSE);
		d.getRootPane().setDefaultButton(b);
		d.getRootPane().registerKeyboardAction(new awt.event.ActionListener({ actionPerformed: function(e) { P.close(); } }),
			sw.KeyStroke.getKeyStroke("ESCAPE"), sw.JComponent.WHEN_IN_FOCUSED_WINDOW);
		d.pack();
		d.setLocationRelativeTo(T.dialog);
		return P;
	},

	// The windows up drawn again where another column was picked, or the tiles went to their other view
	follow: function(T, spec) {
		for (var r = 0; r < T.popups.length; r++) {
			var P = T.popups[r];
			if (P != null && P.window.isDisplayable() && (P.col != this.picked(spec, T.S) || P.objects !== (T.S.objects === true))) P.paint();
		}
	},

	// The bench's next showing into the windows up: same(r), whether row r is on the selection it was on
	refill: function(T, same) {
		for (var r = 0; r < T.popups.length; r++) {
			var P = T.popups[r];
			if (P == null) continue;
			if (!P.window.isDisplayable()) { T.popups[r] = null; continue; }
			if (P.fill(same(r))) P.paint();
			else P.close();
		}
	}
};

/* THE FRAMES OF A TIME SERIES, a slider over the row's tiles (the bench), or beside
 * the settings (MeasurePreview, spec.frames). A window opens on one frame of each
 * series, or on its mean over time, the one the settings are compared on. The slider
 * goes to any other. While it is dragged the signal follows it, every plane at once,
 * from a strip of small pictures read with the series; let go, the window asks the
 * routine for that frame, waits greyed, and shows it by planes with the row's own
 * settings outlined on it and their counts. It changes no setting and no mark, and a
 * new round opens where the first did.
 *
 * WHAT THE BENCH READS, a map on a row's base as its property KEY, all text but
 * strip and what show adds:
 *   n, home    how many frames, and the one the row opens on, 0 the mean over time
 *   stay       1 when every frame has the same outlines (one mask for every frame)
 *   middle     1 when home is the series' middle frame, for its words
 *   strip      an ImageStack, 8-bit, a frame each, as the base is stretched, its
 *              maximum projection; absent, the pictures wait for the frame itself
 *   press      the button the window answers with when a frame is asked for, one of the
 *              bench's own the routine handles, with the frame in Java's property ASKED
 *              as "<row, from 1>|<frame>". The answer carries framestep= too
 *   at, planes, masks, numbers, objects, pixels
 *              (show) the frame on show in place of home: its planes, the projection
 *              first, each column's mask as the bench's own are, its objects by number
 *              (BenchPopup), and its counts. Without masks the row's own stay
 */
var BenchFrames = {
	KEY: "fluoromap.frames",
	ASKED: "fluoromap.frames.asked",
	// How long the wheel rests on a frame, in milliseconds, before it is asked for
	REST: 450,

	// Row base id's frames: n of them, home, stay, middle, strip a stack's ID (0 none), press
	base: function(id, n, home, stay, middle, strip, press) {
		var imp = BenchDepth.imageOf(id), its = BenchDepth.held(strip, Packages.ij.ImagePlus.GRAY8);
		if (imp == null) return "0";
		var m = new Packages.java.util.HashMap();
		m.put("n", "" + n);
		m.put("home", "" + home);
		m.put("stay", stay ? "1" : "0");
		m.put("middle", middle ? "1" : "0");
		m.put("press", "" + press);
		if (its != null) m.put("strip", its);
		imp.setProperty(this.KEY, m);
		return "1";
	},

	/* Row base id on frame at: planes its picture's ID, masks the columns' IDs ([] where
	 * the row's own hold), objects and pixels their counts. Everything is held here, so
	 * the images may be closed after. planes 0 goes back to home.
	 */
	show: function(id, at, planes, masks, objects, pixels) {
		var imp = BenchDepth.imageOf(id), m = (imp != null) ? imp.getProperty(this.KEY) : null, HM = Packages.java.util.HashMap, k;
		if (m == null) return "0";
		var F = new HM(m), old = ["at", "planes", "masks", "numbers", "objects", "pixels"];
		for (k = 0; k < old.length; k++) F.remove(old[k]);
		var its = BenchDepth.held(planes, Packages.ij.ImagePlus.GRAY8);
		if (its != null) {
			var all = new HM(), numbers = new HM();
			for (k = 0; k < masks.length; k++) {
				var one = BenchDepth.held(masks[k], Packages.ij.ImagePlus.GRAY8), its2 = BenchDepth.imageOf(masks[k]);
				if (one == null) return "0";
				all.put("" + k, one);
				if (its2.getProperty(BenchPopup.KEY) != null) numbers.put("" + k, its2.getProperty(BenchPopup.KEY));
			}
			F.put("at", "" + at);
			F.put("planes", its);
			if (masks.length > 0) {
				F.put("masks", all);
				F.put("numbers", numbers);
				F.put("objects", objects.join(","));
				F.put("pixels", pixels.join(","));
			}
		}
		imp.setProperty(this.KEY, F);
		return "1";
	},

	// A stack's pixels, plane by plane
	pixelsOf: function(st) {
		var all = [];
		for (var z = 1; z <= st.getSize(); z++) all.push(st.getPixels(z | 0));
		return all;
	},

	// The frames of the row on base id, or null. columns is how many masks it has
	of: function(id, columns) {
		var imp = BenchDepth.imageOf(id), m = (imp != null) ? imp.getProperty(this.KEY) : null;
		if (m == null) return null;
		var num = function(k) { return Math.round(Number("" + m.get(k))); }, strip = m.get("strip");
		var F = { n: num("n"), home: num("home"), stay: num("stay") == 1, middle: num("middle") == 1, press: "" + m.get("press"),
			strip: (strip != null) ? this.pixelsOf(strip) : null, planes: null, masks: null, numbers: null, objects: null, pixels: null };
		F.at = F.home;
		if (m.get("planes") == null) return F;
		F.at = num("at");
		F.planes = this.pixelsOf(m.get("planes"));
		if (m.get("masks") == null) return F;
		F.masks = [];
		F.numbers = [];
		for (var c = 0; c < columns; c++) {
			var one = m.get("masks").get("" + c);
			F.masks.push((one != null) ? this.pixelsOf(one) : null);
			F.numbers.push(m.get("numbers").get("" + c));
		}
		F.objects = ("" + m.get("objects")).split(",");
		F.pixels = ("" + m.get("pixels")).split(",");
		return F;
	},

	// Frame at's picture while the slider passes it, or null; first is the row's own projection, for the mean
	passing: function(F, at, first) {
		if (at == 0) return first;
		return (F.strip != null && at <= F.strip.length) ? F.strip[at - 1] : null;
	},

	name: function(F, at) {
		if (at == 0) return "Mean of " + F.n + " frames";
		return "Frame " + at + " of " + F.n + ((F.middle && at == F.home) ? ", the middle one" : "");
	},

	/* The slider with its words on its left. move(at, done) as it goes, done once it is
	 * let go or the wheel has rested. Returns { panel, bar, at, set, on }: set(F) shows
	 * F.at without a move, on(live) is whether it can be used.
	 */
	slider: function(F, font, bg, move) {
		var awt = Packages.java.awt, sw = Packages.javax.swing, self = this;
		var K = { at: F.at, F: F, quiet: false }, first = (F.home == 0) ? 0 : 1;
		var p = new sw.JPanel(new awt.BorderLayout(8, 0)), words = new sw.JLabel("");
		p.setBackground(bg);
		words.setFont(font);
		var bar = new sw.JSlider(first | 0, Math.max(first, F.n) | 0, F.at | 0);
		// As the plane slider's: gray, and not painted behind it
		bar.setOpaque(false);
		bar.setBackground(new awt.Color(0xA0A0A0));
		bar.setFocusable(false);
		bar.setToolTipText("Drag to another frame of the time series, or scroll over it");
		bar.setPreferredSize(new awt.Dimension(160, bar.getPreferredSize().height | 0));
		var fit = function() {
			var wide = 0, all = [K.F.home, K.F.n];
			words.setPreferredSize(null);
			for (var k = 0; k < all.length; k++) {
				words.setText(self.name(K.F, all[k]));
				wide = Math.max(wide, words.getPreferredSize().width);
			}
			words.setPreferredSize(new awt.Dimension((wide + 4) | 0, words.getPreferredSize().height | 0));
			words.setText(self.name(K.F, K.at));
		};
		fit();
		bar.addChangeListener(new Packages.javax.swing.event.ChangeListener({ stateChanged: function(e) {
			if (K.quiet) return;
			var at = bar.getValue(), done = !bar.getValueIsAdjusting();
			if (at == K.at && !done) return;
			K.at = at;
			words.setText(self.name(K.F, at));
			move(at, done);
		} }));
		var rest = new sw.Timer(this.REST | 0, new awt.event.ActionListener({ actionPerformed: function(e) { bar.setValueIsAdjusting(false); } }));
		rest.setRepeats(false);
		p.addMouseWheelListener(new awt.event.MouseWheelListener({ mouseWheelMoved: function(e) {
			if (!bar.isEnabled() || e.getWheelRotation() == 0) return;
			bar.setValueIsAdjusting(true);
			bar.setValue((bar.getValue() + ((e.getWheelRotation() > 0) ? 1 : -1)) | 0);
			rest.restart();
		} }));
		p.add(words, awt.BorderLayout.WEST);
		p.add(bar, awt.BorderLayout.CENTER);
		K.panel = p;
		K.bar = bar;
		K.words = words;
		K.set = function(F2) {
			rest.stop();
			K.quiet = true;
			K.F = F2;
			K.at = F2.at;
			bar.setMinimum((F2.home == 0) ? 0 : 1);
			bar.setMaximum(F2.n | 0);
			bar.setValueIsAdjusting(false);
			bar.setValue(F2.at | 0);
			fit();
			K.quiet = false;
		};
		K.on = function(live) {
			if (!live) rest.stop();
			bar.setEnabled(live);
		};
		return K;
	},

	// The frame asked for on row r (from 0), left where the routine reads it
	ask: function(r, at) {
		Packages.java.lang.System.setProperty(this.ASKED, (r + 1) + "|" + at);
	}
};

/* THE SAME FOR ONE SELECTION WITH THE SETTINGS BESIDE IT (MeasurePreview,
 * spec.depth). The routine leaves on its picture, a stack in a window of its own
 * with the projection first, the property KEY: a map of base, region and mask, a
 * bench row's three images as ImagePluses, each with what BenchDepth hands over.
 * The settings' window then has the bench's button, Show planes and Show 3D. The
 * 3D picture is a window over the planes' own, its size, which stays out of sight
 * meanwhile, and closing it goes back to the planes. It is turned and brought
 * nearer as the bench's tiles are, and keeps its angle, and its objects their
 * colors, from one re-render to the next. A picture's planes are first shown at
 * the one with the most outlined.
 */
var PreviewDepth = {
	KEY: "fluoromap.depth.picture",

	// The 3D picture of image imp, { D, C }, or null when it carries none
	of: function(imp) {
		var m = (imp != null) ? imp.getProperty(this.KEY) : null;
		if (m == null) return null;
		var pix = function(a) {
			var all = [];
			for (var z = 1; a != null && z <= a.getStackSize(); z++) all.push(a.getStack().getPixels(z | 0));
			return all;
		};
		var base = m.get("base"), region = m.get("region"), mask = m.get("mask");
		var C = { w: base.getWidth(), h: base.getHeight(), planes: pix(base), region: (region != null) ? pix(region)[0] : null };
		var D = BenchDepth.row(C, base, [{ id: mask, planes: pix(mask) }], 0);
		return (D != null) ? { D: D, C: C } : null;
	},

	/* The button into preview window T's View row, and the picture's window behind
	 * it, up once T is (its place is known then). T.depth.set(found) is the next
	 * render's picture.
	 */
	attach: function(T, spec, row, found) {
		var awt = Packages.java.awt, sw = Packages.javax.swing;
		var P = { three: spec.depth.at != 0 && found != null, objects: false, now: found, H: BenchDepth.fresh(), frame: null, view: null, flat: false };
		var pane = function() { return P.frame.getContentPane(); };
		P.paint = function() {
			if (P.frame == null || !P.frame.isVisible() || P.now == null) return;
			var w = Math.max(64, pane().getWidth()), h = Math.max(64, pane().getHeight()), C = P.now.C;
			var img = BenchDepth.frame(P.now.D, P.H, 0, { x: 0, y: 0, w: C.w, h: C.h }, w, h, 1, T.hidden === true, P.objects);
			P.view.setIcon(new sw.ImageIcon(img));
			P.view.repaint();
		};
		P.sync = function() {
			var win = (T.imp != null) ? T.imp.getWindow() : null;
			if (P.three && P.now != null) {
				if (P.frame == null) PreviewDepth.window(P, T, win);
				P.frame.setVisible(true);
				if (win != null) win.setVisible(false);
				pane().validate();
				P.paint();
				return;
			}
			if (P.now != null && T.imp != null && !P.flat) {
				P.flat = true;
				var most = BenchDepth.fullest(P.now.D, 0, { x: 0, y: 0, w: P.now.C.w, h: P.now.C.h });
				if (T.imp.getCurrentSlice() == 1 && most > 0) T.imp.setSlice((most + 1) | 0);
			}
			if (win != null && !win.isVisible()) {
				win.setVisible(true);
				if (spec.room != null) PictureRoom.fit(T.dialog, spec.room);
			}
			if (P.frame != null) P.frame.setVisible(false);
			MeasureWindows.raise(T);
		};
		P.look = BenchDepth.look((found != null) ? [found.D] : [], P, function() { P.paint(); }, 0, true);
		// The network and the object view are the 3D's, so their button is there with it
		P.button = BenchDepth.button(P, function() {
			if (P.look != null) P.look.setVisible(P.three);
			P.sync();
		}, 0, true);
		P.button.setEnabled(found != null);
		// The next picture: the same angle, and the same zoom on the same selection
		P.set = function(next, same) {
			var was = P.H.view, scale = (was != null) ? was.getScale() : -1, whole = P.now;
			P.H = BenchDepth.fresh();
			P.H.view = was;
			P.now = next;
			if (same && whole != null && next != null && whole.C.w == next.C.w && whole.C.h == next.C.h) {
				var K = next.D.cols[0], before = whole.D.cols[0];
				P.H.scale = scale;
				if (K.labels != null && before.labels != null && K.labels.getSize() == before.labels.getSize()) K.objects = K.labels = BenchDepth.matched(K.labels, before.labels);
			} else P.flat = false;
			P.sync();
		};
		P.close = function() { if (P.frame != null) P.frame.dispose(); P.frame = null; };
		T.depth = P;
		T.buttons.depth = P.button;
		T.buttons.look = P.look;
		row.add(P.button);
		if (P.look != null) {
			P.look.setVisible(P.three);
			row.add(sw.Box.createHorizontalStrut(8));
			row.add(P.look);
		}
		T.dialog.addWindowListener(new awt.event.WindowListener({
			windowOpened: function(e) { P.sync(); }, windowClosed: function(e) { P.close(); }, windowClosing: function(e) {},
			windowActivated: function(e) {}, windowDeactivated: function(e) {}, windowIconified: function(e) {}, windowDeiconified: function(e) {}
		}));
		return P;
	},

	// The picture's window, over the planes' window win
	window: function(P, T, win) {
		var awt = Packages.java.awt, sw = Packages.javax.swing;
		var f = new sw.JFrame("" + T.imp.getTitle()), ij = Packages.ij.IJ.getInstance();
		if (ij != null && ij.getIconImage() != null) f.setIconImage(ij.getIconImage());
		f.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		f.setAutoRequestFocus(false);
		var view = new sw.JLabel();
		view.setOpaque(true);
		view.setBackground(new awt.Color(BenchView.VOID));
		view.setToolTipText(BenchDepth.HINT_ONE);
		f.setContentPane(new sw.JPanel(new awt.BorderLayout()));
		f.getContentPane().add(view, awt.BorderLayout.CENTER);
		if (win != null) f.setBounds(win.getBounds());
		else f.setSize(900, 700);
		P.frame = f;
		P.view = view;
		var at = null;
		view.addMouseListener(new awt.event.MouseListener({
			mousePressed: function(e) { at = { x: e.getX(), y: e.getY() }; }, mouseReleased: function(e) { at = null; },
			mouseClicked: function(e) {}, mouseEntered: function(e) {}, mouseExited: function(e) {}
		}));
		view.addMouseMotionListener(new awt.event.MouseMotionListener({
			mouseMoved: function(e) {},
			mouseDragged: function(e) {
				if (at == null) return;
				BenchDepth.turn(P.H, e.getX() - at.x, e.getY() - at.y);
				at = { x: e.getX(), y: e.getY() };
				P.paint();
			}
		}));
		view.addMouseWheelListener(new awt.event.MouseWheelListener({ mouseWheelMoved: function(e) {
			BenchDepth.zoom(P.H, e.getPreciseWheelRotation(), view.getWidth(), view.getHeight());
			P.paint();
		} }));
		view.addComponentListener(new awt.event.ComponentListener({
			componentResized: function(e) { P.paint(); }, componentMoved: function(e) {}, componentShown: function(e) {}, componentHidden: function(e) {}
		}));
		f.addWindowListener(new awt.event.WindowListener({
			windowClosing: function(e) { P.button.doClick(); }, windowOpened: function(e) {}, windowClosed: function(e) {},
			windowActivated: function(e) {}, windowDeactivated: function(e) {}, windowIconified: function(e) {}, windowDeiconified: function(e) {}
		}));
	}
};

// THE SMART SETTINGS BENCH. Two cells judged together: a
// row per cell, a column per setting the round shows, fewest objects on the
// left. Each tile is the same small region of its cell, the LENS, magnified:
// the objects filled magenta on the grey signal, the cell's edge yellow.
// Each row starts with its whole cell, its lens drawn on it, and a click there
// moves the lens. "Hide
// puncta" shows the signal under the fills; there is no signal-alone column.
//
// THE MARKS ARE PER TILE, ON ONE COLUMN (refining one
// column for more objects could only ever give more in every image). A first
// click on a column marks every tile in it Refine (green). Each click after on
// one of its tiles steps that tile alone: Refine upwards (yellow, more
// objects), Refine downwards (red, fewer), Refine again. A click on another
// column moves the mark there, every tile at Refine. Accept takes a column
// whose tiles are all Refine.
//
// NO BRIGHTNESS BUTTONS: each row's picture keeps its
// cell's whole range and is shown at its opening gain (rows[r].gain), the
// usual stretch, through the judging screens' gamma 0.5 (BenchView.GAMMA).
//
// MAGNIFICATION IS COUNTED IN OBJECTS, NOT PIXELS (cells
// come at wildly different scales). Each level says how wide an object is
// drawn on screen (LEVELS: about 4, 7, 11 or 16 px), from spec.objectPx, so a
// confocal at 0.05 um/px and a widefield at 0.65 um/px show their puncta the
// same size; the lens is the square of the cell that takes. It is never more
// than the whole cell, and "Whole cell" is a level of its own: a lens larger
// than its tile is shrunk keeping every object (compose), so nothing vanishes
// at any scale. With objectPx unknown, the levels fall back to 1, 2, 3 and 4
// screen pixels per picture pixel.
//
// EVERY COLUMN IS ON SHOW, at a size that can be judged: the macro renders only
// as many settings as holds() says the screen fits, so there are no pages.
//
// THE FORM: the title, the note and the red line in rows on top, each row's
// whole cell as large as a tile and left of its tiles, with the row's own
// controls under it (its folder list, on a bench that has folders, and its New
// selection button), and every other button in one strip under the pictures. The
// window keeps one size, and its tiles theirs, for the whole search (open).
//
// A Z-STACK'S OR A SERIES' ROW HAS A HEADING (head): over its tiles a frame slider,
// for a time series (BenchFrames), and Render in 3D, for a z-stack whose routine
// hands over what it takes (BenchPopup). A row with neither has only its words.
//
// THE GRID IS ONE PICTURE drawn here, as Alignment choice's is, so nothing in
// it depends on Fiji's theme and a test can save exactly what is shown. The
// controls beside it are Swing, SmartRound's buttons. The tiles are composed
// here from images the macro already holds, never baked by it: each row's
// picture (8-bit, shown grey), its region (0/255) and every column's mask
// (0/255), all one size. A magnified tile is drawn nearest neighbour, since
// pixels are what is judged; a picture smaller than life (the whole cell)
// keeps an object or an edge in every output pixel that covers one, so
// nothing small vanishes in the shrink (BenchView.compose).
//
// LAYOUT, RENDER, HIT AND THE MARKS ARE PURE (model, layout, render, hit,
// nextMark), so a headless test draws exactly the picture the window shows.
//
// ONE WINDOW FOR THE WHOLE SEARCH (BenchLive, below). Run, either
// New selection and View many answer the macro and leave the window up, greyed:
// every control off, the picture deaf to clicks, the columns still on show and
// the press's line in grey where a refusal goes. Its next showing goes into it.
// Accept closes it, and so does closing it, greyed or not.
//
// THE SPEC, one JavaScript object literal:
//   title, note   the window's title and the instruction line
//   fresh         true: a new window, closing any left up. False: this showing
//                 goes into the window kept up since the last press
//   warning       red text shown from the start ("" for none)
//   rows          [{ label, base, region, gain }], two, or one with nothing to
//                 compare it with; base and region ImagePlus IDs; gain what the
//                 picture is multiplied by on screen (its range may hold more
//                 than it shows; 1 when absent). A Z-STACK'S base and masks are
//                 stacks of one size, slice 1 the maximum projection and then
//                 every plane, and its region one plane: each row then has a
//                 slider that shows all planes or one
//   pixelUm       the pixel size in um, 0 for none (no density line)
//   unit          what a column counts, "puncta"
//   columns       [{ label, current, masks: [id, id], objects: [n, n],
//                 pixels: [n, n] }]; current true for the settings in force
//   area          true: the marks go by outlined area, so a caption gives the
//                 share of the selection outlined in place of the density
//   objectView    { labels: [the words while magenta shows, the words while the
//                 colors show], at: 1 to open on the colors }: a button that
//                 fills each object in a color of its own (FieldView's object
//                 view); absent for none
//   folders       the folder names, with folder1 and folder2 each row's index;
//                 absent on a blind bench (every measurement's but Puncta
//                 count's), which has no folder lists
//   objectPx      how wide an object is in the pictures' pixels (Puncta: the
//                 smallest punctum drawn, else the background radius in
//                 force); 0 when unknown
//   lens          [[x, y], [x, y]], each row's lens centre in its picture's
//                 pixels; -1 puts it where the objects of the column in force
//                 are densest (model, BenchView.densest)
//   zoom          an index into LEVELS
//   marked        [column, mark of row 1, mark of row 2] the window opens
//                 with; [-1, 0, 0] for none
//   labels        { run, new1, new2, many, accept, busy, busyNew, busyMany }:
//                 the buttons ("" for none, new1, new2 and many only), then the
//                 grey line each press the window stays up for waits under (Run,
//                 either New selection, View many)
//   marks         the marks' names, index 1 to 3
//   noMark, noGreen   the red lines for Run with no mark, Accept on a column
//                 not Refine in every row
//   center, y     the window goes centred across, its top at y
//   scripted      as MeasurePreview's
//
// THE ANSWER, lines joined by "\n": button=, column= (-1 none), mark1= and
// mark2= (each row's mark on the column: 0 none, 1 Refine, 2 up, 3 down),
// folder1=, folder2= (-1 without folders), zoom=, lens1=x,y and lens2=x,y, and objectview= (1 the colors) with an object view. CANCEL alone
// when the window was closed, HEADLESS when there is no screen.
var BenchRound = {
	/* What the window draws from, read once: each row's cell, every column's
	 * two masks, and per row the column the lens starts on (dense: it starts
	 * where that column's objects are densest). That is the column in force
	 * (spec.columns[c].current), the settings being judged from; else the
	 * middle column by that row's count. Not the busiest: the loosest column's
	 * objects crowd where the signal is brightest and noisiest (the
	 * widefield set: a saturated blob).
	 */
	model: function(spec) {
		var V = BenchView;
		var M = { cells: [], masks: [], deep: [], dense: [], solid: [], popup: [], frames: [] };
		for (var r = 0; r < spec.rows.length; r++) {
			var C = this.stacked(V.cell(spec.rows[r].base, spec.rows[r].region), spec.rows[r].base);
			// A row on another frame of its series: that frame's planes, masks and counts
			var F = (C != null) ? BenchFrames.of(spec.rows[r].base, spec.columns.length) : null;
			if (F != null) {
				F.first = C.base;
				if (F.planes != null && C.planes != null) {
					C.planes = F.planes;
					C.base = F.planes[0];
				}
			}
			M.frames.push(F);
			M.cells.push(C);
			var mr = [], cur = -1, have = [], deep = [];
			for (var c = 0; c < spec.columns.length; c++) {
				var mp = (C != null && C.planes != null) ? this.planesOf(spec.columns[c].masks[r]) : null;
				if (F != null && F.masks != null) {
					mp = F.masks[c];
					spec.columns[c].objects[r] = Number(F.objects[c]);
					spec.columns[c].pixels[r] = Number(F.pixels[c]);
				}
				deep.push(mp);
				mr.push((mp != null) ? mp[0] : V.maskOf(spec.columns[c].masks[r], C));
				if (mr[c] == null) continue;
				if (spec.columns[c].current == true) cur = c;
				var n = spec.columns[c].objects[r];
				if (!(n >= 0)) n = spec.columns[c].pixels[r];
				have.push({ c: c, n: n });
			}
			if (cur < 0 && have.length > 0) {
				have.sort(function(a, b) { return a.n - b.n; });
				cur = have[Math.floor(have.length / 2)].c;
			}
			M.masks.push(mr);
			M.deep.push(deep);
			M.dense.push(cur);
			var list = [];
			for (var k = 0; k < deep.length; k++) list.push({ id: spec.columns[k].masks[r], planes: deep[k] });
			M.solid.push(BenchDepth.row(C, spec.rows[r].base, list, cur));
			var ids = [];
			for (var i = 0; i < list.length; i++) ids.push(list[i].id);
			var pop = BenchPopup.of(C, spec.rows[r].base, ids, M.solid[r]);
			if (pop != null && F != null && F.numbers != null) pop.numbers = F.numbers;
			M.popup.push(pop);
		}
		return M;
	},

	/* A Z-STACK'S PLANES. planesOf: an 8-bit stack's pixels, slice by slice,
	 * the first the maximum projection; null for an image of one slice.
	 * stacked: cell C with them (C.planes), its picture the projection, which
	 * is what the lens, the edge and every size are read from. planeAt: C as
	 * plane p shows it, 0 the projection.
	 */
	planesOf: function(id) {
		if (id == null || Math.round(id) == 0) return null;
		var imp = Packages.ij.WindowManager.getImage(Math.round(id) | 0);
		if (imp == null || imp.getType() != Packages.ij.ImagePlus.GRAY8 || imp.getStackSize() < 2) return null;
		var st = imp.getStack(), all = [];
		for (var z = 1; z <= imp.getStackSize(); z++) all.push(st.getPixels(z | 0));
		return all;
	},
	stacked: function(C, id) {
		var P = (C != null) ? this.planesOf(id) : null;
		if (P != null) {
			C.planes = P;
			C.base = P[0];
		}
		return C;
	},
	planeAt: function(C, p) {
		if (!(p > 0) || C == null || C.planes == null) return C;
		return { w: C.w, h: C.h, base: C.planes[p], region: C.region };
	},
	planeName: function(C, p) {
		return (p > 0) ? "Plane " + p + " of " + (C.planes.length - 1) : "All planes";
	},

	/* Every rectangle of the picture, for an area of availW x availH. On top the
	 * title, the note and the red line (L.titleY, noteY, warnY); then a band per
	 * row, its label over it: the row's whole cell (R.ov the box, R.ovFit the
	 * picture in it, R.ctrl the place under it for its controls, ctrlH high), then
	 * its tiles side by side, each with its caption under it, on one line where the
	 * widest fits a tile and on two where not. The whole cell's box is a tile's
	 * size, or wider, for a wide cell, where the tiles leave room. For a z-stack,
	 * whose row has a plane slider too, the box is shorter than a tile by what the
	 * controls take past a caption's height, so the tiles are as tall as the row
	 * lets them. L.T is a tile's side. With all true every column is laid out, at whatever size that leaves;
	 * else L.per of them, as many as leave a tile FieldView.MIN_SIDE wide, or
	 * nearly (NEAR) as large as two rows of them can be on a shorter screen. With
	 * headH, the height a row's heading needs, R.head is its place, from the end of
	 * the longest label or from the first tile, the same in every row. Text positions are baselines.
	 */
	NEAR: 0.9,
	layout: function(spec, M, availW, availH, all, ctrlH, headH) {
		var V = BenchView;
		var g = V.measurer();
		var fL = g.getFontMetrics(V.font(true, 14)), fC = g.getFontMetrics(V.font(true, 13));
		var fT = g.getFontMetrics(V.font(true, 18)), fN = g.getFontMetrics(V.font(false, 14));
		var n = Math.max(1, spec.columns.length), nRows = Math.max(1, spec.rows.length);
		var PAD = V.PAD, GAP = V.GAP, M6 = V.M, OVGAP = 2 * GAP, near = this.NEAR, r, c;
		var topH = fT.getHeight() + 2 * (4 + fN.getHeight()) + 8;
		var labelH = fL.getHeight() + 4;
		if (headH > 0) labelH = Math.max(labelH, headH + 6);
		var widest = 0, deep = false;
		for (r = 0; r < nRows; r++) {
			if (M.cells[r] != null && M.cells[r].planes != null) deep = true;
			for (c = 0; c < spec.columns.length; c++) widest = Math.max(widest, fC.stringWidth(this.caption(spec, M, r, c).join(", ")));
		}
		var fitted = function(capLines) {
			// Under the tiles their captions, under the whole cell its controls
			var words = 6 + capLines * fC.getHeight(), capH = deep ? words : Math.max(words, 6 + ctrlH);
			var th = Math.floor((availH - 2 * PAD - topH - nRows * (labelH + 2 * M6 + capH) - (nRows - 1) * V.ROW_GAP) / nRows);
			var side = function(k) { return Math.min(th, Math.floor((availW - 2 * PAD - 2 * M6 - OVGAP - (k - 1) * GAP) / (k + 1))); };
			var least = Math.min(FieldView.MIN_SIDE, near * th), k = n;
			while (all !== true && k > 1 && side(k) < least) k--;
			return { T: Math.max(40, side(k)), per: k, capH: capH, capLines: capLines };
		};
		var F = fitted(1);
		if (widest > F.T) F = fitted(2);
		var T = F.T, per = F.per;
		var tilesW = 2 * M6 + per * T + (per - 1) * GAP, ovW = T;
		var ovH = deep ? Math.max(40, Math.min(T, T + F.capH - 6 - ctrlH)) : T;
		for (r = 0; r < nRows; r++) { if (M.cells[r] != null) ovW = Math.max(ovW, Math.ceil(ovH * M.cells[r].w / M.cells[r].h)); }
		ovW = Math.max(T, Math.min(ovW, availW - 2 * PAD - tilesW - OVGAP));
		var bandW = tilesW + ovW + OVGAP;
		// Wide enough for every line on top, so a round of few columns cuts none
		var lines = [spec.note, spec.warning, spec.noMark, spec.noGreen], textW = fT.stringWidth(V.str(spec.title));
		for (var k = 0; k < lines.length; k++) textW = Math.max(textW, fN.stringWidth(V.str(lines[k])));
		var L = { T: T, per: per, rows: [], capLines: F.capLines, width: Math.max(2 * PAD + bandW, Math.min(availW, 2 * PAD + textW)) };
		L.titleY = PAD + fT.getAscent();
		L.noteY = PAD + fT.getHeight() + 4 + fN.getAscent();
		L.warnY = L.noteY + fN.getHeight() + 4;
		var y = PAD + topH, hx = PAD + M6 + ovW + OVGAP;
		for (r = 0; r < nRows; r++) hx = Math.max(hx, PAD + fL.stringWidth(V.str(spec.rows[r].label)) + 24);
		for (r = 0; r < nRows; r++) {
			var R = { labelX: PAD, labelY: y + Math.floor((labelH - 4 - fL.getHeight()) / 2) + fL.getAscent(), tiles: [], captions: [], ovFit: null, head: null };
			if (headH > 0) R.head = { x: hx, y: y, h: headH };
			y += labelH;
			R.band = { x: PAD, y: y, w: bandW, h: 2 * M6 + T + F.capH };
			R.ov = { x: PAD + M6, y: y + M6, w: ovW, h: ovH };
			if (M.cells[r] != null) {
				var of = V.fit(M.cells[r], ovW, ovH);
				R.ovFit = { x: R.ov.x + of.x, y: R.ov.y + of.y, w: of.w, h: of.h };
			}
			R.ctrl = { x: R.ov.x, y: y + M6 + ovH + 6, w: ovW, h: ctrlH };
			for (var s = 0; s < per; s++) {
				var tx = PAD + M6 + ovW + OVGAP + s * (T + GAP);
				R.tiles.push({ x: tx, y: y + M6, w: T, h: T });
				R.captions.push({ x: tx, w: T, y: y + M6 + T + 6 + fC.getAscent() });
			}
			L.rows.push(R);
			y += R.band.h + V.ROW_GAP;
		}
		L.height = y - V.ROW_GAP + PAD;
		g.dispose();
		return L;
	},

	/* How many columns the window shows at once on this screen, up to most, for a
	 * round not rendered yet (the block's GdFitCount): laid out as the round's
	 * own will be, from its words and its rows, with each row's selection square
	 * and wide captions. deep true says the rows will be z-stacks, with a plane
	 * slider each, and popup true that each will have its Render in 3D. 0 with no
	 * screen.
	 */
	holds: function(spec, most, deep, popup) {
		if (Packages.java.awt.GraphicsEnvironment.isHeadless()) return 0;
		var q = this.squares(spec, most, deep), S = this.state(q.spec);
		for (var r = 0; popup === true && r < q.spec.rows.length; r++) q.M.popup.push({});
		return this.open(q.spec, q.M, { S: S, M: q.M, redraw: function() {} }, S, false).L.per;
	},

	/* The spec with n columns of wide captions in place of its own, and a model
	 * with each row's selection square, to lay out a round not rendered yet:
	 * { spec, M }, a z-stack's square with planes where deep is true. MOST and LEAST are the block's GD_MAXSHOW and GD_FITMIN, the
	 * most and the fewest columns a round is made for.
	 */
	MOST: 12,
	LEAST: 3,
	squares: function(spec, n, deep) {
		var s2 = {}, M = { cells: [], masks: [], deep: [], dense: [], popup: [], frames: [] };
		for (var k in spec) s2[k] = spec[k];
		s2.columns = [];
		for (var c = 0; c < n; c++) s2.columns.push({ label: "", current: false, masks: [0, 0], objects: [888, 888], pixels: [8888, 8888] });
		for (var r = 0; r < s2.rows.length; r++) {
			M.cells.push({ w: 100, h: 100, regionPx: 10000, planes: (deep === true) ? new Array(100) : null });
			M.masks.push([]);
			M.deep.push([]);
			M.dense.push(-1);
		}
		return { spec: s2, M: M };
	},

	// Column c's words under row r's tile: the count, then the density, or the
	// share outlined, where there is one
	caption: function(spec, M, r, c) {
		var col = spec.columns[c];
		var a = BenchView.captionLines(col.objects[r], col.pixels[r], BenchView.str(spec.unit), M.cells[r], spec.pixelUm, spec.area);
		return (a[1] != "") ? a : [a[0]];
	},

	/* Row r's lens side in its cell's pixels at level z: the square that draws
	 * an object LEVELS[z] screen pixels across in a tile of side T (an object
	 * spec.objectPx picture pixels wide), or FALLBACK[z] screen pixels a
	 * picture pixel when the object's size is unknown. Never more than the whole
	 * cell, which level 0 is; never under 8 pixels.
	 */
	lensSide: function(spec, M, L, z, r) {
		var V = BenchView;
		var C = M.cells[r];
		var whole = (C != null) ? Math.max(C.w, C.h) : L.T;
		if (z <= 0 || z >= V.LEVELS.length) return whole;
		var screenPerPx = (spec.objectPx != null && spec.objectPx > 0) ? V.LEVELS[z] / spec.objectPx : V.FALLBACK[z];
		var ls = Math.round(L.T / screenPerPx);
		return Math.max(8, Math.min(whole, ls));
	},

	// Every row's lens centre still at -1 put where the objects of the row's
	// starting column (model) are densest
	placeLenses: function(spec, M, L, S) {
		for (var r = 0; r < M.cells.length; r++) {
			if (M.cells[r] == null) continue;
			if (S.lens[r][0] < 0 || S.lens[r][1] < 0) {
				var mp = (M.dense[r] >= 0) ? M.masks[r][M.dense[r]] : null;
				S.lens[r] = BenchView.densest(M.cells[r], mp, this.lensSide(spec, M, L, S.zoom, r));
			}
		}
	},

	// The state the window opens with, from the spec. S.marks holds each row's
	// mark on column S.col (0 none)
	state: function(spec) {
		var V = BenchView;
		var S = { col: -1, marks: [], zoom: V.DEFAULT_LEVEL, hide: false, objects: FieldView.objectsAt(spec),
			lens: [], plane: [], frame: [], held: [], three: false, warn: V.str(spec.warning), cache: {}, ovCache: {}, shapes: [] };
		if (spec.zoom != null && spec.zoom >= 0 && spec.zoom < V.LEVELS.length) S.zoom = Math.round(spec.zoom);
		for (var r = 0; r < spec.rows.length; r++) {
			var l = (spec.lens != null && spec.lens[r] != null) ? spec.lens[r] : [-1, -1];
			S.lens.push([Math.round(l[0]), Math.round(l[1])]);
			S.plane.push(0);
			S.frame.push(0);
			S.held.push(BenchDepth.fresh());
			S.marks.push(0);
		}
		if (spec.marked != null) {
			var c = Math.round(spec.marked[0]), all = true;
			for (var k = 0; k < S.marks.length; k++) {
				var m = (spec.marked[k + 1] != null) ? Math.round(spec.marked[k + 1]) : 0;
				if (!(m >= 1 && m <= 3)) all = false;
			}
			if (c >= 0 && c < spec.columns.length && all) {
				S.col = c;
				for (var k2 = 0; k2 < S.marks.length; k2++) S.marks[k2] = Math.round(spec.marked[k2 + 1]);
			}
		}
		return S;
	},

	// A click on row r's tile in column c: another column takes the mark, every
	// row at Refine; the marked column steps that row's tile alone, Refine, up,
	// down, Refine again
	nextMark: function(S, c, r) {
		if (c != S.col) {
			S.col = c;
			for (var k = 0; k < S.marks.length; k++) S.marks[k] = 1;
			return;
		}
		S.marks[r] = (S.marks[r] % 3) + 1;
	},

	// Whether a column is marked, and whether every row of it is Refine
	isMarked: function(S) { return S.col >= 0; },
	allRefine: function(S) {
		if (S.col < 0) return false;
		for (var k = 0; k < S.marks.length; k++) { if (S.marks[k] != 1) return false; }
		return true;
	},

	// What is under x, y of the picture: {kind: "tile", r, c}, {kind: "ov", r, x, y}
	// in the whole cell's pixels, or null
	hit: function(spec, M, L, S, x, y) {
		for (var r = 0; r < L.rows.length; r++) {
			var R = L.rows[r], f = R.ovFit;
			if (f != null && BenchView.inside(f, x, y)) {
				return { kind: "ov", r: r, x: Math.floor((x - f.x) * M.cells[r].w / f.w), y: Math.floor((y - f.y) * M.cells[r].h / f.h) };
			}
			for (var s = 0; s < R.tiles.length; s++) {
				if (!BenchView.inside(R.tiles[s], x, y)) continue;
				return (s < spec.columns.length) ? { kind: "tile", r: r, c: s } : null;
			}
		}
		return null;
	},

	/* Column c's objects on row r in the rectangle q of the cell, each filled in
	 * its own color, as q.w x q.h color values (0 off every object), for compose;
	 * null while the window shows magenta. A row's colors are traced once, for
	 * every column together, so an object keeps its color from column to column
	 * (FieldGrid.objectColours).
	 */
	paint: function(spec, S, r, c, q) {
		if (S.objects !== true || S.hide) return null;
		if (S.shapes[r] == null) {
			var P = { source: spec.rows[r].base, panels: [] };
			for (var k = 0; k < spec.columns.length; k++) {
				P.panels.push({ mask: spec.columns[k].masks[r], pixels: spec.columns[k].pixels[r], current: spec.columns[k].current });
			}
			S.shapes[r] = FieldGrid.objectColours(P);
		}
		var Q = S.shapes[r][c];
		if (Q == null) return null;
		var BI = Packages.java.awt.image.BufferedImage;
		var img = new BI(q.w | 0, q.h | 0, BI.TYPE_INT_RGB);
		var g = img.createGraphics();
		FieldView.objectsFilled(g, Q, { x: 0, y: 0, w: q.w, h: q.h, s: 1, ox: q.x, oy: q.y }, { x: 0, y: 0, w: q.w, h: q.h });
		g.dispose();
		return img.getRGB(0, 0, q.w | 0, q.h | 0, null, 0, q.w | 0);
	},

	/* One tile, cached: column c's lens. Composed at the lens's own size and
	 * drawn nearest neighbour when the lens is the smaller; composed at the
	 * tile's size, keeping every object, when the lens is the larger (a coarse
	 * camera, or Whole cell).
	 */
	tile: function(spec, M, L, S, r, c) {
		var V = BenchView;
		var p = S.plane[r];
		var by = this.passed(M, S, r);
		if (by != null) {
			var lp = this.lensSide(spec, M, L, S.zoom, r), qp = V.lensRect(by, S.lens[r], lp), op = Math.min(lp, L.T);
			return V.compose(by, M.frames[r].stay ? M.masks[r][c] : null, qp.x, qp.y, qp.w, qp.h, op, op, V.gainOf(spec.rows[r].gain), S.hide, null);
		}
		if (this.solid(M, S, r)) {
			var at = BenchDepth.within(M.cells[r], V.lensRect(M.cells[r], S.lens[r], this.lensSide(spec, M, L, S.zoom, r)));
			return BenchDepth.frame(M.solid[r], S.held[r], c, at, L.T, L.T, V.gainOf(spec.rows[r].gain), S.hide, S.objects);
		}
		var key = r + "|" + c + "|" + L.T + "|" + S.zoom + "|" + (S.hide ? 1 : 0) + (S.objects === true ? "o" : "") + "|" + S.lens[r][0] + "|" + S.lens[r][1] + "|" + p;
		if (S.cache[key] != null) return S.cache[key];
		var C = this.planeAt(M.cells[r], p);
		if (C == null) return null;
		var mask = (p > 0 && M.deep[r][c] != null) ? M.deep[r][c][p] : M.masks[r][c];
		var ls = this.lensSide(spec, M, L, S.zoom, r);
		var q = V.lensRect(C, S.lens[r], ls);
		var out = Math.min(ls, L.T);
		var img = V.compose(C, mask, q.x, q.y, q.w, q.h, out, out, V.gainOf(spec.rows[r].gain), S.hide, (p > 0) ? this.painted(M, S, r, c, p, q) : this.paint(spec, S, r, c, q));
		S.cache[key] = img;
		return img;
	},

	/* Row r's cell as the frame its slider is passing shows it, every plane at once,
	 * while that is not the frame its pictures are of; else null, and null where there
	 * is no small picture of it. Its outlines are drawn where one mask holds for every
	 * frame, and are left off until the frame is opened where each has its own.
	 */
	passed: function(M, S, r) {
		var F = (M.frames != null) ? M.frames[r] : null, C = M.cells[r];
		if (F == null || C == null || S.frame[r] == F.at) return null;
		var px = BenchFrames.passing(F, S.frame[r], F.first);
		return (px != null) ? { w: C.w, h: C.h, base: px, region: C.region } : null;
	},

	// Whether row r's tiles are drawn in 3D now
	solid: function(M, S, r) { return S.three === true && M.solid[r] != null; },
	// The object view on one plane of a stack: the colors of the 3D tiles
	painted: function(M, S, r, c, p, q) {
		return (S.objects === true && !S.hide) ? BenchDepth.paint(M.solid[r], c, p, q) : null;
	},

	/* The button's press. Going to the planes puts a row whose slider has not
	 * been moved on the plane with the most outlined under its lens, in the column
	 * its lens was placed by.
	 */
	flat: function(spec, M, L, S) {
		for (var r = 0; r < M.cells.length; r++) {
			if (M.solid[r] == null || S.plane[r] > 0 || S.three) continue;
			var q = BenchDepth.within(M.cells[r], BenchView.lensRect(M.cells[r], S.lens[r], this.lensSide(spec, M, L, S.zoom, r)));
			S.plane[r] = BenchDepth.fullest(M.solid[r], Math.max(0, M.dense[r]), q);
		}
	},

	// Row r's whole cell, w x h, no objects on it, and its lens
	overRender: function(spec, M, L, S, r, w, h) {
		var V = BenchView;
		var awt = Packages.java.awt;
		var C = this.planeAt(M.cells[r], S.plane[r]), by = this.passed(M, S, r);
		var key = r + "|" + w + "|" + h + "|" + S.plane[r];
		if (by == null && S.ovCache[key] == null) S.ovCache[key] = V.compose(C, null, 0, 0, C.w, C.h, w, h, V.gainOf(spec.rows[r].gain), false);
		var img = new awt.image.BufferedImage(w | 0, h | 0, awt.image.BufferedImage.TYPE_INT_RGB);
		var g = img.createGraphics();
		g.drawImage((by != null) ? V.compose(by, null, 0, 0, C.w, C.h, w, h, V.gainOf(spec.rows[r].gain), false) : S.ovCache[key], 0, 0, null);
		var q = V.lensRect(C, S.lens[r], this.lensSide(spec, M, L, S.zoom, r));
		var sx = w / C.w, sy = h / C.h;
		g.setColor(new awt.Color(V.LENS));
		g.setStroke(new awt.BasicStroke(2));
		g.drawRect((q.x * sx) | 0, (q.y * sy) | 0, Math.max(2, q.w * sx) | 0, Math.max(2, q.h * sy) | 0);
		g.dispose();
		return img;
	},

	// Row r's tiles onto the picture, each with its letter and its mark
	tiles: function(g, spec, M, L, S, r) {
		var V = BenchView, awt = Packages.java.awt, R = L.rows[r];
		for (var c = 0; c < R.tiles.length && c < spec.columns.length; c++) {
			var q = R.tiles[c];
			var t = this.tile(spec, M, L, S, r, c);
			if (t != null) g.drawImage(t, q.x | 0, q.y | 0, q.w | 0, q.h | 0, null);
			else { g.setColor(new awt.Color(V.VOID)); g.fillRect(q.x | 0, q.y | 0, q.w | 0, q.h | 0); }
			V.stamp(g, q, V.str(spec.columns[c].label));
			// This row's own mark on the marked column
			var mk = (c == S.col) ? S.marks[r] : 0;
			if (mk > 0) {
				g.setColor(new awt.Color(V.MARKS[mk]));
				V.frame(g, q, V.BORDER);
				V.tab(g, q, V.str(spec.marks[mk]), V.MARKS[mk], V.MARK_INK[mk]);
			}
		}
	},

	// The picture: the lines on top, then each row's whole cell and its tiles
	render: function(spec, M, L, S) {
		var V = BenchView;
		var awt = Packages.java.awt;
		var g0 = FieldView.canvas(L), g = g0.g;
		g.setColor(new awt.Color(V.INK));
		g.setFont(V.font(true, 18));
		V.text(g, V.str(spec.title), V.PAD, L.titleY);
		g.setFont(V.font(false, 14));
		V.text(g, V.str(spec.note), V.PAD, L.noteY);
		g.setColor(new awt.Color((S.busy === true) ? 0x555555 : V.RED));
		V.text(g, V.str(S.warn), V.PAD, L.warnY);
		for (var r = 0; r < L.rows.length; r++) {
			var R = L.rows[r], o = R.ovFit;
			if (o != null) g.drawImage(this.overRender(spec, M, L, S, r, o.w, o.h), o.x | 0, o.y | 0, null);
			else { g.setColor(new awt.Color(V.VOID)); g.fillRect(R.ov.x | 0, R.ov.y | 0, R.ov.w | 0, R.ov.h | 0); }
			g.setColor(new awt.Color(V.INK));
			g.setFont(V.font(true, 14));
			V.text(g, V.str(spec.rows[r].label), R.labelX, R.labelY);
			g.setColor(new awt.Color(V.FRAME));
			V.frame(g, R.band, 1);
			this.tiles(g, spec, M, L, S, r);
			for (var c = 0; c < R.tiles.length && c < spec.columns.length; c++) {
				// No count while a frame with outlines of its own is passed
				if (this.passed(M, S, r) != null && !M.frames[r].stay) continue;
				var words = this.caption(spec, M, r, c);
				if (L.capLines == 1) words = [words.join(", ")];
				g.setColor(new awt.Color(V.INK));
				g.setFont(V.font(true, 13));
				var fm = g.getFontMetrics();
				var p = R.captions[c];
				for (var li = 0; li < words.length; li++) {
					V.text(g, words[li], p.x + Math.floor((p.w - fm.stringWidth(words[li])) / 2), p.y + li * fm.getHeight());
				}
			}
		}
		g.dispose();
		return g0.img;
	},

	answers: function(T, pressed) {
		var S = T.S;
		var l = [];
		for (var r = 0; r < S.lens.length; r++) l.push("\nlens" + (r + 1) + "=" + Math.round(S.lens[r][0]) + "," + Math.round(S.lens[r][1]));
		var m = [];
		for (var k = 0; k < S.marks.length; k++) m.push("\nmark" + (k + 1) + "=" + ((S.col >= 0) ? S.marks[k] : 0));
		return "button=" + pressed
			+ "\ncolumn=" + S.col
			+ m.join("")
			+ "\nfolder1=" + ((T.f1 != null) ? T.f1.getSelectedIndex() : -1)
			+ "\nfolder2=" + ((T.f2 != null) ? T.f2.getSelectedIndex() : -1)
			+ "\nzoom=" + S.zoom
			+ l.join("")
			+ FieldView.objectAnswer(T.spec, S);
	},

	/* Every control, made afresh (T.buttons, T.f1, T.f2, T.zoom); what they do is
	 * build's. A folder list or a button the spec leaves out is null. Returns the
	 * strip under the pictures: View many selections, Hide, the object view and the
	 * magnification on the left, Run next round and Accept on the right. The rest
	 * go over the picture, under each row's whole cell (under, sheet).
	 */
	strip: function(spec, M, T, S) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var R = SmartRound, V = BenchView, FV = FieldView, b = spec.labels, pad = 8, unit = V.str(spec.unit);
		var bg = new awt.Color(V.BG), font = new awt.Font("SansSerif", awt.Font.PLAIN, 13), B = {};
		// The red line is on top, in the picture (render)
		T.status = { text: "", say: function(text) { this.text = V.str(text); } };
		T.buttons = B;
		var given = function(words, size, padH) { return (V.str(words) != "") ? R.button(words, 0, size, pad, padH) : null; };
		B.run = R.button(b.run, R.BLUE, 15, pad);
		B.many = given(b.many, 14, 8);
		B.hide = FV.maskButton({ hideMask: "Hide " + unit, showMask: "Show " + unit }, S, function() { T.redraw(); }, pad);
		B.objects = FV.objectButton(spec, T, S, pad);
		B.depth = BenchDepth.has(M.solid) ? BenchDepth.button(S, function() { T.flat(); }, pad) : null;
		T.zoom = new sw.JComboBox(R.strings(FV.zoomNames({ lens: { objectPx: spec.objectPx, unit: spec.unit } })));
		T.zoom.setFont(font);
		T.zoom.setSelectedIndex(S.zoom | 0);
		var folderBox = function(index) {
			if (spec.folders == null) return null;
			var cb = new sw.JComboBox(R.strings(spec.folders));
			cb.setFont(font);
			cb.setToolTipText("The folder New selection takes a selection from");
			if (index >= 0 && index < spec.folders.length) cb.setSelectedIndex(index | 0);
			return cb;
		};
		T.f1 = folderBox(spec.folder1);
		T.f2 = folderBox(spec.folder2);
		B.new1 = given(b.new1, 13, 6);
		B.new2 = given(b.new2, 13, 6);
		B.accept = R.button(b.accept, R.GREEN, 15, pad, 8);
		T.planes = [];
		for (var pr = 0; pr < spec.rows.length; pr++) T.planes.push(this.planeSlider(M, T, S, pr, font));
		T.heads = [];
		for (var hr = 0; hr < spec.rows.length; hr++) T.heads.push(this.head(M, T, hr, font, bg));
		// Still hidden after a frame was opened (T.update)
		if (S.hide) B.hide.setText("Show " + unit);
		var line = function(list) {
			var p = new sw.JPanel(new awt.GridBagLayout());
			p.setBackground(bg);
			for (var k = 0; k < list.length; k++) {
				if (list[k] == null) continue;
				if (p.getComponentCount() > 0) p.add(sw.Box.createHorizontalStrut(8));
				p.add(list[k]);
			}
			return p;
		};
		var strip = new sw.JPanel(new awt.BorderLayout(24, 0));
		strip.setBackground(bg);
		strip.setBorder(sw.BorderFactory.createEmptyBorder(0, V.PAD, V.PAD, V.PAD));
		strip.add(line([B.many, B.hide, B.depth, B.objects, FV.label(FV.ZOOM_LABEL), T.zoom]), awt.BorderLayout.WEST);
		strip.add(line([B.run, B.accept]), awt.BorderLayout.EAST);
		return strip;
	},

	// Row r's heading, over its tiles: { frames, popup }, its frame slider and its
	// Render in 3D, null where it has none
	head: function(M, T, r, font, bg) {
		var H = { frames: null, popup: null };
		if (M.frames != null && M.frames[r] != null) H.frames = BenchFrames.slider(M.frames[r], font, bg, function(at, done) { T.toFrame(r, at, done); });
		if (M.popup != null && M.popup[r] != null) {
			H.popup = SmartRound.button(BenchPopup.BUTTON, 0, 13, 3, 10);
			H.popup.setToolTipText("Opens this row in 3D at the settings picked, to turn and move around in");
			FieldView.on(H.popup, function() { BenchPopup.open(T, T.spec, M, r); });
			T.buttons["popup" + (r + 1)] = H.popup;
		}
		return H;
	},

	/* Row r's plane slider, its words on its left: All planes, then each plane.
	 * Null with one plane. Every tile of the row and its whole cell show the plane
	 * at once, and T.toPlane(r, p) is the slider's and the mouse wheel's one way in.
	 */
	planeSlider: function(M, T, S, r, font) {
		var C = M.cells[r];
		if (C == null || C.planes == null) return null;
		var awt = Packages.java.awt, sw = Packages.javax.swing, self = this, n = C.planes.length - 1;
		var p = new sw.JPanel(new awt.BorderLayout(6, 0));
		p.setBackground(new awt.Color(BenchView.BG));
		var words = new sw.JLabel(this.planeName(C, n));
		words.setFont(font);
		words.setPreferredSize(new awt.Dimension((words.getPreferredSize().width + 4) | 0, words.getPreferredSize().height | 0));
		words.setText(this.planeName(C, S.plane[r]));
		var bar = new sw.JSlider(0, n | 0, S.plane[r] | 0);
		// Fiji's own theme draws the track in the slider's background color, so that is gray and not painted behind it
		bar.setOpaque(false);
		bar.setBackground(new awt.Color(0xA0A0A0));
		bar.setFocusable(false);
		bar.setToolTipText("Shows all planes at once, or one plane at a time. The mouse wheel over a picture does the same");
		bar.setPreferredSize(new awt.Dimension(60, bar.getPreferredSize().height | 0));
		bar.addChangeListener(new Packages.javax.swing.event.ChangeListener({ stateChanged: function(e) {
			var at = bar.getValue();
			if (at == S.plane[r]) return;
			S.plane[r] = at;
			words.setText(self.planeName(C, at));
			T.redraw();
		} }));
		p.add(words, awt.BorderLayout.WEST);
		p.add(bar, awt.BorderLayout.CENTER);
		// Moved to plane at, already in S, with no redraw of its own
		var show = function(at) {
			bar.setValue(at | 0);
			words.setText(self.planeName(C, at));
		};
		return { panel: p, bar: bar, last: n, show: show };
	},

	// Row r's own controls, top to bottom under its whole cell, UNDER_GAP apart:
	// its plane slider, its folder list and its New selection button, those it has
	UNDER_GAP: 4,
	under: function(T, r) {
		var slide = (T.planes != null && T.planes[r] != null) ? T.planes[r].panel : null;
		var two = (r == 0) ? [slide, T.f1, T.buttons.new1] : [slide, T.f2, T.buttons.new2], have = [];
		for (var k = 0; r < 2 && k < two.length; k++) { if (two[k] != null) have.push(two[k]); }
		return have;
	},

	/* The bench laid out in the screen's room: { L, strip }. With all false
	 * L.per is how many of the spec's columns the window should hold (holds).
	 * THE WINDOW KEEPS ONE SIZE FOR THE WHOLE SEARCH (T.keep): the room's width,
	 * and the height the columns the screen holds take, whatever a round has. A
	 * round of fewer columns has tiles the same size and room to their right, so
	 * between rounds the window never moves and a picture never changes scale.
	 */
	open: function(spec, M, T, S, all) {
		var strip = this.strip(spec, M, T, S), room = FieldView.area(spec), h = room.h - strip.getPreferredSize().height;
		var own = this.under(T, 0), under = (own.length > 0) ? (own.length - 1) * this.UNDER_GAP : 0;
		for (var k = 0; k < own.length; k++) under += own[k].getPreferredSize().height;
		var head = 0;
		for (var r = 0; r < T.heads.length; r++) {
			var H = T.heads[r];
			if (H.popup != null) head = Math.max(head, H.popup.getPreferredSize().height);
			if (H.frames != null) head = Math.max(head, H.frames.panel.getPreferredSize().height);
		}
		if (!all) return { L: this.layout(spec, M, room.w, h, false, under, head), strip: strip };
		if (T.keep == null) {
			var deep = T.planes != null && T.planes[0] != null, full = this.squares(spec, this.MOST, deep), n = this.layout(full.spec, full.M, room.w, h, false, under, head).per;
			full = this.squares(spec, Math.max(this.LEAST, n, spec.columns.length), deep);
			var K = this.layout(full.spec, full.M, room.w, h, true, under, head);
			T.keep = { w: Math.max(room.w, strip.getPreferredSize().width), h: K.height };
		}
		var L = this.layout(spec, M, T.keep.w, T.keep.h, true, under, head);
		L.width = T.keep.w;
		L.height = T.keep.h;
		return { L: L, strip: strip };
	},

	build: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var W = MeasureWindows;
		var R = SmartRound;
		var FV = FieldView;
		var self = this;
		var T = W.state(spec);
		var dlg = W.frame(T, spec.title);
		dlg.setResizable(false);
		var bg = new awt.Color(BenchView.BG);
		var M = this.model(spec);
		var S = this.state(spec);
		S.three = BenchDepth.opens(M.solid);
		T.S = S;
		T.M = M;
		T.popups = [];
		/* The answer. A kept window (T.queue, BenchLive) puts it on its queue
		 * instead, and on a press it stays up for waits greyed, its busy line that
		 * press's (busyFor), until T.update. step, { row, at }: the press is a frame
		 * asked for (BenchFrames), not the button named.
		 */
		var finish = function(label, step) {
			if (T.answer != null) return;
			T.answer = self.answers(T, label) + ((step != null) ? "\nframestep=" + (step.row + 1) + "|" + step.at : "");
			T.pressed = (step != null) ? "frame" : "" + label;
			if (T.queue != null) {
				var bt = (step != null) ? "Opening " + BenchFrames.name(M.frames[step.row], step.at).toLowerCase() + "..." : self.busyFor(spec, label);
				if (bt != "") T.busy(true, bt);
				T.queue.put("" + T.answer);
				return;
			}
			T.reply.set("" + T.answer);
			T.latch.countDown();
		};
		var refuse = function(line) {
			S.warn = "" + line;
			T.events.refused++;
			T.redraw();
		};
		var live = function() { return S.busy !== true; };
		var hand = awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR);
		var plain = awt.Cursor.getDefaultCursor();
		T.click = function(x, y) {
			var h = self.hit(spec, M, T.L, S, x, y);
			if (h == null || !live()) return;
			if (h.kind == "ov") {
				S.lens[h.r] = [h.x, h.y];
			} else {
				self.nextMark(S, h.c, h.r);
				S.warn = "";
			}
			T.redraw();
		};
		// Show planes or Show 3D pressed
		T.flat = function() {
			self.flat(spec, M, T.L, S);
			for (var r = 0; r < T.planes.length; r++) { if (T.planes[r] != null) T.planes[r].show(S.plane[r]); }
			T.redraw();
		};
		// Row r's frame slider at frame at: its signal follows, and once let go (done) the
		// routine is asked for that frame
		T.toFrame = function(r, at, done) {
			var F = M.frames[r];
			if (F == null || !live()) return;
			S.frame[r] = at;
			T.redraw();
			if (!done || at == F.at) return;
			BenchFrames.ask(r, at);
			finish(F.press, { row: r, at: at });
		};
		// Row r to plane p, 0 all of them, kept in range; nothing with one plane
		T.toPlane = function(r, p) {
			var P = T.planes[r];
			if (P != null) P.bar.setValue(Math.max(0, Math.min(P.last, p)) | 0);
		};
		/* The pictures, each row's controls and the strip, made for the round in
		 * force: on building, and afresh by T.update, since a round may hold fewer
		 * columns
		 */
		var construct = function() {
			for (var fr = 0; fr < S.frame.length; fr++) S.frame[fr] = (M.frames[fr] != null) ? M.frames[fr].at : 0;
			var F = self.open(spec, M, T, S, true);
			T.L = F.L;
			self.placeLenses(spec, M, F.L, S);
			var view = new sw.JLabel();
			T.view = view;
			T.redraw = function() {
				T.picture = self.render(spec, M, T.L, S);
				view.setIcon(new sw.ImageIcon(T.picture));
				T.status.say(S.warn);
				BenchPopup.follow(T, spec);
			};
			T.redraw();

			var B = T.buttons, zb = T.zoom;
			FV.on(B.run, function() { if (!self.isMarked(S)) refuse(spec.noMark); else finish(spec.labels.run); });
			FV.on(B.accept, function() { if (!self.allRefine(S)) refuse(spec.noGreen); else finish(spec.labels.accept); });
			if (B.many != null) FV.on(B.many, function() { finish(spec.labels.many); });
			if (B.new1 != null) FV.on(B.new1, function() { finish(spec.labels.new1); });
			if (B.new2 != null) FV.on(B.new2, function() { finish(spec.labels.new2); });
			zb.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
				var zi = zb.getSelectedIndex();
				if (zi >= 0 && zi != S.zoom) { S.zoom = zi; T.redraw(); }
			} }));

			// The picture: acts on release over what the press went down on
			var keyAt = function(e) {
				var h = live() ? self.hit(spec, M, T.L, S, e.getX(), e.getY()) : null;
				return (h == null) ? "" : h.kind + "_" + h.r + "_" + h.c;
			};
			view.addMouseListener(new awt.event.MouseListener({
				mousePressed: function(e) { S.pressedOn = keyAt(e); },
				mouseReleased: function(e) {
					var k = keyAt(e), was = S.pressedOn;
					S.pressedOn = null;
					if (k != "" && k == was) T.click(e.getX(), e.getY());
				},
				mouseClicked: function(e) {}, mouseEntered: function(e) {}, mouseExited: function(e) {}
			}));
			view.addMouseMotionListener(new awt.event.MouseMotionListener({
				mouseMoved: function(e) { view.setCursor((keyAt(e) != "") ? hand : plain); },
				mouseDragged: function(e) {}
			}));
			// The wheel over a picture that shows a plane steps its row's planes
			view.addMouseWheelListener(new awt.event.MouseWheelListener({ mouseWheelMoved: function(e) {
				var h = live() ? self.hit(spec, M, T.L, S, e.getX(), e.getY()) : null;
				if (h != null && !(h.kind == "tile" && self.solid(M, S, h.r))) T.toPlane(h.r, S.plane[h.r] + ((e.getWheelRotation() > 0) ? 1 : -1));
			} }));
			dlg.setContentPane(self.sheet(T, bg, view, F.strip));
			dlg.getRootPane().setDefaultButton(B.run);
		};
		/* A KEPT WINDOW BETWEEN RENDERS (BenchLive). T.busy(true, text): every
		 * control off, the picture deaf to clicks, and text in grey where a refusal
		 * goes, while the macro works; T.busy(false) puts them back. T.update(s2,
		 * M2): the next showing into this window: its title, rows, columns, marks
		 * and view, everything in it made again (construct), Hide back off, as a new
		 * round opens with its objects shown, but not after a frame was opened, and on
		 * screen raised as a new window is, since a round can take minutes. A row's 3D
		 * window that is up takes its next pictures.
		 */
		T.busy = function(on, text) {
			S.busy = on;
			S.warn = on ? BenchView.str(text) : BenchView.str(spec.warning);
			for (var bk in T.buttons) {
				if (T.buttons[bk] != null) T.buttons[bk].setEnabled(!on);
			}
			if (T.f1 != null) T.f1.setEnabled(!on);
			if (T.f2 != null) T.f2.setEnabled(!on);
			for (var bp = 0; bp < T.planes.length; bp++) { if (T.planes[bp] != null) T.planes[bp].bar.setEnabled(!on); }
			for (var bh = 0; bh < T.heads.length; bh++) { if (T.heads[bh].frames != null) T.heads[bh].frames.on(!on); }
			T.zoom.setEnabled(!on);
			T.redraw();
		};
		T.update = function(s2, M2) {
			var was = S.plane, fresh = [spec.labels.new1, spec.labels.new2], three = S.three, hidden = S.hide;
			for (var sk in s2) spec[sk] = s2[sk];
			M.cells = M2.cells;
			M.masks = M2.masks;
			M.deep = M2.deep;
			M.dense = M2.dense;
			M.solid = M2.solid;
			M.popup = M2.popup;
			M.frames = M2.frames;
			var S2 = self.state(spec);
			for (var st in S2) S[st] = S2[st];
			if (T.pressed == "frame") S.hide = hidden;
			// A row on the same selection stays on its plane
			for (var pl = 0; pl < S.plane.length; pl++) {
				var deep = (M.cells[pl] != null && M.cells[pl].planes != null) ? M.cells[pl].planes.length - 1 : 0;
				if (T.pressed != BenchView.str(fresh[pl]) && was[pl] <= deep) S.plane[pl] = was[pl];
			}
			// Planes or 3D holds for the search
			S.three = three && BenchDepth.has(M.solid);
			construct();
			T.answer = null;
			T.busy(false);
			T.events.updated = (T.events.updated == undefined) ? 1 : T.events.updated + 1;
			dlg.setTitle("" + spec.title);
			var w0 = dlg.getWidth(), h0 = dlg.getHeight();
			dlg.pack();
			if (dlg.isVisible()) {
				// Where the operator left it, unless the round changed its size
				if (dlg.getWidth() == w0 && dlg.getHeight() == h0) {
					W.raise(T);
					T.buttons.run.requestFocusInWindow();
				} else {
					R.place(T, spec, "run");
				}
			}
			BenchPopup.refill(T, function(r) { return T.pressed != BenchView.str(fresh[r]); });
		};
		construct();
		dlg.pack();
		return T;
	},

	// The window: the picture, each row's own controls over it under its whole
	// cell, and the strip below
	sheet: function(T, bg, view, strip) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var L = T.L;
		// A layer is set before the add, since add(c, n) reads n as a position
		var pane = new sw.JLayeredPane();
		pane.setOpaque(true);
		pane.setBackground(bg);
		pane.setPreferredSize(new awt.Dimension(L.width | 0, L.height | 0));
		pane.setLayer(view, 0);
		pane.add(view);
		view.setBounds(0, 0, L.width | 0, L.height | 0);
		for (var r = 0; r < L.rows.length; r++) {
			var own = this.under(T, r), q = L.rows[r].ctrl, y = q.y;
			for (var k = 0; k < own.length; k++) {
				var h = own[k].getPreferredSize().height;
				pane.setLayer(own[k], 100);
				pane.add(own[k]);
				own[k].setBounds(q.x | 0, y | 0, q.w | 0, h | 0);
				y += h + this.UNDER_GAP;
			}
			this.over(T, r, pane);
		}
		var root = new sw.JPanel(new awt.BorderLayout());
		root.setBackground(bg);
		root.add(pane, awt.BorderLayout.CENTER);
		root.add(strip, awt.BorderLayout.SOUTH);
		return root;
	},

	// Row r's heading put over its tiles: Render in 3D at the window's right edge, so a
	// round of few columns leaves it where it was, and the frame slider from the first
	// tile up to it, FRAMES_W wide at most
	FRAMES_W: 640,
	over: function(T, r, pane) {
		var H = T.heads[r], q = T.L.rows[r].head, right = T.L.width - BenchView.PAD;
		if (q == null) return;
		var put = function(c, x, w) {
			var h = Math.min(q.h, c.getPreferredSize().height);
			pane.setLayer(c, 100);
			pane.add(c);
			c.setBounds(x | 0, (q.y + Math.floor((q.h - h) / 2)) | 0, Math.max(1, w) | 0, h | 0);
		};
		if (H.popup != null) {
			var w = H.popup.getPreferredSize().width;
			put(H.popup, right - w, w);
			right -= w + 24;
		}
		if (H.frames != null) put(H.frames.panel, q.x, Math.min(this.FRAMES_W, right - q.x));
	},

	// The line a kept window waits under after a press it stays up for; "" for
	// Accept, which closes it
	busyFor: function(spec, label) {
		var V = BenchView, b = spec.labels, l = V.str(label);
		if (l == V.str(b.run)) return V.str(b.busy);
		if (l == V.str(b.new1) || l == V.str(b.new2)) return V.str(b.busyNew);
		if (l == V.str(b.many)) return V.str(b.busyMany);
		return "";
	},

	// Whether an answer is one of those presses
	kept: function(answer, spec) {
		var V = BenchView, b = spec.labels, a = "" + answer;
		var k = [b.run, b.new1, b.new2, b.many];
		for (var i = 0; i < k.length; i++) {
			if (V.str(k[i]) != "" && a.indexOf("button=" + V.str(k[i]) + "\n") == 0) return true;
		}
		// A frame of a row asked for, whichever button it answers with
		return a.indexOf("\nframestep=") > 0;
	},

	show: function(spec) {
		return BenchLive.show(spec);
	}
};

// Kept up for the whole search: MeasureWindows.live's head. The masks it still
// shows while the macro renders are its own references to their pixels, good after
// their images have closed. The macro's side is the block's GdBenchAsk, GdBenchSay
// and GdBenchClose
var BenchLive = MeasureWindows.live("fluoromap.bench.window", BenchRound, "run");

// VIEW MANY CELLS (one setting on several cells of each
// folder, so the operator can tell whether it holds beyond the two on the
// bench). For looking only: one button back, and closing goes back too. Each
// cell is shown whole, fitted, objects magenta, edge yellow; a click on a cell
// shows it alone as large as the window allows, and another click goes back
// to them all. The cells take the whole window but its last line, which holds
// Hide overlay, the note and the button back. Hide overlay, then Show overlay,
// takes the objects off every cell, or off the one shown alone, to show the
// signal under them; the cell's edge stays. Every showing opens with them on.
//
// THE SPEC: title, note (the setting shown, in words, or its column on a blind
// bench), unit, pixelUm, area (as the bench's), rows (the rows' labels, "" for a
// row with none and no room taken for it), cells: [{ row, name, base, region,
// mask, objects, pixels }], labels: { back }, center, y, scripted. THE ANSWER:
// button=<back's label>;
// CANCEL when closed, HEADLESS with no screen.
var BenchMany = {
	MAX_COLS: 5,

	model: function(spec) {
		var V = BenchView;
		var M = { cells: [], masks: [], solid: [] };
		for (var k = 0; k < spec.cells.length; k++) {
			// A z-stack's selection shown as its maximum projection
			var C = BenchRound.stacked(V.cell(spec.cells[k].base, spec.cells[k].region), spec.cells[k].base);
			var mp = (C != null && C.planes != null) ? BenchRound.planesOf(spec.cells[k].mask) : null;
			M.cells.push(C);
			M.masks.push((mp != null) ? mp[0] : V.maskOf(spec.cells[k].mask, C));
			M.solid.push(BenchDepth.row(C, spec.cells[k].base, [{ id: spec.cells[k].mask, planes: mp }], 0));
		}
		return M;
	},

	LINE: 760,

	// The width a cell's count and density take on one line, the widest of them
	countWide: function(spec, M, fm) {
		var w = 0;
		for (var k = 0; k < spec.cells.length; k++) w = Math.max(w, fm.stringWidth(this.words(spec, M, k).slice(1).join(", ")));
		return w;
	},

	// Cell k's caption: its name, its count, and its density, or its share
	// outlined, where there is one
	words: function(spec, M, k) {
		var V = BenchView, c = spec.cells[k];
		var a = V.captionLines(c.objects, (spec.area === true) ? c.pixels : -1, V.str(spec.unit), M.cells[k], spec.pixelUm, spec.area);
		return (a[1] != "") ? [V.str(c.name)].concat(a) : [V.str(c.name), a[0]];
	},

	// least the width its last line needs, when more than LINE
	layout: function(spec, M, availW, availH, least) {
		var V = BenchView;
		var g = V.measurer();
		var fL = g.getFontMetrics(V.font(true, 14)), fC = g.getFontMetrics(V.font(true, 13));
		var nRows = spec.rows.length, k, r;
		var per = [];
		for (r = 0; r < nRows; r++) per.push([]);
		for (k = 0; k < spec.cells.length; k++) {
			var rr = Math.round(spec.cells[k].row) - 1;
			if (rr >= 0 && rr < nRows) per[rr].push(k);
		}
		var cols = 1;
		for (r = 0; r < nRows; r++) cols = Math.max(cols, per[r].length);
		cols = Math.min(cols, this.MAX_COLS);
		var PAD = V.PAD, GAP = V.GAP, M6 = V.M;
		var labelH = [], labelsH = 0;
		for (r = 0; r < nRows; r++) {
			labelH.push((V.str(spec.rows[r]) != "") ? fL.getHeight() + 4 : 0);
			labelsH += labelH[r];
		}
		// A name's line, then the count and the density on one where they fit
		var fitted = function(lines) {
			var capH = 6 + lines * fC.getHeight();
			var fixedH = 2 * PAD + labelsH + nRows * (2 * M6 + capH) + (nRows - 1) * V.ROW_GAP;
			var side = Math.floor(Math.min((availW - 2 * PAD - 2 * M6 - (cols - 1) * GAP) / cols, (availH - fixedH) / Math.max(1, nRows)));
			return { T: Math.max(40, side), capH: capH, lines: lines };
		};
		var F = fitted(2);
		if (this.countWide(spec, M, fC) > F.T) F = fitted(3);
		var T = F.T, capH = F.capH;
		var bandW = 2 * M6 + cols * T + (cols - 1) * GAP;
		var L = { T: T, cols: cols, per: per, rows: [], tiles: [], capLines: F.lines };
		// Wide enough for the note's line beside the buttons
		L.width = Math.max(2 * PAD + bandW, Math.min(availW, Math.max(this.LINE, least | 0)));
		var y = PAD;
		for (r = 0; r < nRows; r++) {
			var R = { labelY: y + fL.getAscent() };
			y += labelH[r];
			R.band = { x: PAD, y: y, w: bandW, h: 2 * M6 + T + capH };
			for (var s = 0; s < per[r].length && s < cols; s++) {
				var kk = per[r][s];
				var tx = PAD + M6 + s * (T + GAP);
				L.tiles[kk] = { x: tx, y: y + M6, w: T, h: T, capX: tx, capY: y + M6 + T + 6 + fC.getAscent() };
			}
			L.rows.push(R);
			y += R.band.h + V.ROW_GAP;
		}
		L.height = y - V.ROW_GAP + PAD;
		// One cell alone: the whole picture's room, less a caption
		L.big = { x: PAD, y: PAD, w: L.width - 2 * PAD, h: L.height - 2 * PAD - capH };
		g.dispose();
		return L;
	},

	// Cell k fitted into a box w x h, cached by its size and whether its objects show
	picture: function(spec, M, S, k, w, h) {
		var V = BenchView;
		var key = k + "|" + w + "|" + h + "|" + (S.hide ? 1 : 0);
		if (S.three === true && M.solid[k] != null) {
			var all = { x: 0, y: 0, w: M.cells[k].w, h: M.cells[k].h };
			return { img: BenchDepth.frame(M.solid[k], S.held[k], 0, all, w, h, V.gainOf(spec.cells[k].gain), S.hide, S.objects), f: { x: 0, y: 0, w: w, h: h } };
		}
		if (S.cache[key] != null) return S.cache[key];
		var C = M.cells[k];
		if (C == null) return null;
		var f = V.fit(C, w, h);
		var img = { img: V.compose(C, M.masks[k], 0, 0, C.w, C.h, f.w, f.h, V.gainOf(spec.cells[k].gain), S.hide), f: f };
		S.cache[key] = img;
		return img;
	},

	hit: function(L, S, x, y) {
		var V = BenchView;
		if (S.big >= 0) return V.inside(L.big, x, y) ? S.big : -1;
		for (var k = 0; k < L.tiles.length; k++) {
			if (L.tiles[k] != null && V.inside(L.tiles[k], x, y)) return k;
		}
		return -1;
	},

	caption: function(g, spec, M, k, x, w, y, lines) {
		var V = BenchView;
		var all = this.words(spec, M, k);
		if (lines == 2) all = [all[0], all.slice(1).join(", ")];
		g.setColor(new Packages.java.awt.Color(V.INK));
		g.setFont(V.font(true, 13));
		var fm = g.getFontMetrics();
		for (var li = 0; li < all.length; li++) {
			var t = all[li];
			// A name wider than its tile is cut, with an ellipsis
			while (t.length > 4 && fm.stringWidth(t) > w) t = t.substring(0, t.length - 2);
			if (t != all[li]) t = t.substring(0, t.length - 1) + "...";
			V.text(g, t, x + Math.floor((w - fm.stringWidth(t)) / 2), y + li * fm.getHeight());
		}
	},

	render: function(spec, M, L, S) {
		var V = BenchView;
		var awt = Packages.java.awt;
		var H = FieldView.canvas(L), g = H.g;
		var fC = g.getFontMetrics(V.font(true, 13));
		if (S.big >= 0) {
			var b = L.big;
			var p = this.picture(spec, M, S, S.big, b.w, b.h);
			if (p != null) g.drawImage(p.img, (b.x + p.f.x) | 0, (b.y + p.f.y) | 0, null);
			this.caption(g, spec, M, S.big, b.x, b.w, b.y + b.h + 6 + fC.getAscent(), 2);
			g.dispose();
			return H.img;
		}
		for (var r = 0; r < L.rows.length; r++) {
			var R = L.rows[r];
			g.setColor(new awt.Color(V.INK));
			g.setFont(V.font(true, 14));
			V.text(g, V.str(spec.rows[r]), V.PAD, R.labelY);
			g.setColor(new awt.Color(V.FRAME));
			V.frame(g, R.band, 1);
		}
		for (var k = 0; k < L.tiles.length; k++) {
			var q = L.tiles[k];
			if (q == null) continue;
			var pic = this.picture(spec, M, S, k, q.w, q.h);
			if (pic != null) g.drawImage(pic.img, (q.x + pic.f.x) | 0, (q.y + pic.f.y) | 0, null);
			else { g.setColor(new awt.Color(V.VOID)); g.fillRect(q.x | 0, q.y | 0, q.w | 0, q.h | 0); }
			this.caption(g, spec, M, k, q.capX, q.w, q.capY, L.capLines);
		}
		g.dispose();
		return H.img;
	},

	build: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var W = MeasureWindows;
		var R = SmartRound;
		var V = BenchView;
		var self = this;
		var T = W.state(spec);
		var dlg = W.frame(T, spec.title);
		dlg.setResizable(false);
		var bg = new awt.Color(V.BG);
		var M = this.model(spec);
		var S = { big: -1, cache: {}, three: BenchDepth.opens(M.solid), objects: false, hide: false, held: [] };
		for (var hk = 0; hk < spec.cells.length; hk++) S.held.push(BenchDepth.fresh());
		T.S = S;
		// One line under the cells: the views' buttons, the note, wrapped to what the buttons leave it, and Back
		var room = FieldView.area(spec);
		var bBack = R.button(spec.labels.back, R.BLUE, 15), bDepth = null, bLook = null;
		var bHide = BenchDepth.swap(S, "hide", BenchPopup.HIDE, function() { redraw(); });
		T.buttons.back = bBack;
		T.buttons.hide = bHide;
		var backH = bBack.getPreferredSize().height, backW = bBack.getPreferredSize().width + bHide.getPreferredSize().width + V.PAD;
		if (BenchDepth.has(M.solid)) {
			// The network and the object view are the 3D's, so their button is there with it
			bDepth = BenchDepth.button(S, function() {
				if (bLook != null) bLook.setVisible(S.three);
				redraw();
			});
			bLook = BenchDepth.look(M.solid, S, function() { redraw(); });
			T.buttons.depth = bDepth;
			T.buttons.look = bLook;
			backW += bDepth.getPreferredSize().width + 8;
			if (bLook != null) {
				backW += bLook.getPreferredSize().width + 8;
				bLook.setVisible(S.three);
			}
		}
		var L = null, lines = [], font = V.font(false, 15), stripH = backH;
		for (var pass = 0; pass < 2; pass++) {
			L = this.layout(spec, M, room.w, room.h - stripH - V.PAD, backW + 3 * V.PAD + 200);
			lines = FieldView.wrap(V.str(spec.note), Math.max(200, L.width - 3 * V.PAD - backW), font);
			stripH = Math.max(backH, lines.length * 21);
		}
		T.L = L;
		var strip = new sw.JPanel(new awt.BorderLayout(V.PAD, 0));
		strip.setBackground(bg);
		strip.setBorder(sw.BorderFactory.createEmptyBorder(0, V.PAD, V.PAD, V.PAD));
		var note = new sw.JPanel(new awt.GridLayout(lines.length | 0, 1, 0, 0));
		note.setBackground(bg);
		for (var n = 0; n < lines.length; n++) {
			var nl = new sw.JLabel(lines[n]);
			nl.setFont(font);
			nl.setForeground(new awt.Color(V.INK));
			note.add(nl);
		}
		strip.add(note, awt.BorderLayout.CENTER);
		var views = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
		views.setBackground(bg);
		views.add(bHide);
		if (bDepth != null) {
			views.add(sw.Box.createHorizontalStrut(8));
			views.add(bDepth);
			if (bLook != null) {
				views.add(sw.Box.createHorizontalStrut(8));
				views.add(bLook);
			}
		}
		strip.add(views, awt.BorderLayout.WEST);
		strip.add(bBack, awt.BorderLayout.EAST);
		var view = new sw.JLabel(new sw.ImageIcon(this.render(spec, M, L, S)));
		var redraw = function() { view.setIcon(new sw.ImageIcon(self.render(spec, M, L, S))); };
		bBack.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.answer != null) return;
			T.answer = "button=" + spec.labels.back;
			T.reply.set("" + T.answer);
			T.latch.countDown();
		} }));
		view.addMouseListener(new awt.event.MouseListener({
			mousePressed: function(e) { S.pressedOn = self.hit(L, S, e.getX(), e.getY()); },
			mouseReleased: function(e) {
				var k = self.hit(L, S, e.getX(), e.getY());
				var was = S.pressedOn;
				S.pressedOn = null;
				if (k < 0 || k != was) return;
				S.big = (S.big >= 0) ? -1 : k;
				redraw();
			},
			mouseClicked: function(e) {}, mouseEntered: function(e) {}, mouseExited: function(e) {}
		}));
		var hand = awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR);
		var plain = awt.Cursor.getDefaultCursor();
		view.addMouseMotionListener(new awt.event.MouseMotionListener({
			mouseMoved: function(e) { view.setCursor((self.hit(L, S, e.getX(), e.getY()) >= 0) ? hand : plain); },
			mouseDragged: function(e) {}
		}));
		var root = new sw.JPanel(new awt.BorderLayout());
		root.setBackground(bg);
		root.add(view, awt.BorderLayout.CENTER);
		root.add(strip, awt.BorderLayout.SOUTH);
		dlg.getRootPane().setDefaultButton(bBack);
		dlg.setContentPane(root);
		dlg.pack();
		return T;
	},

	show: function(spec) {
		return SmartRound.run(spec, function(s) { return BenchMany.build(s); }, "back");
	}
};

// THE 3D PLANE PAGES: Smart settings for a 3D measurement
// routine, the bench's twin for a z stack. ONE CANDIDATE PER PAGE: a page
// shows several z planes of the same cell or cells, each with that page's
// settings' mask, and the layout (every tile, the lens, the magnification) is
// the same on every page, so flipping pages compares candidates in place.
// Previous and Next in the column of controls flip, and so do the Left and
// Right arrow keys and Page Up and Page Down; a flip back draws from tiles already
// composed.
//
// A ROW PER CELL, one or two, a band each. On the left the OVERVIEW: the
// cell's maximum over the plane range, its outline yellow and the lens drawn
// on it, with the two side views' cuts across the lens; a click there moves
// the row's lens, as on the bench. Under it the row's own buttons
// (spec.rowButtons). Then a GRID of PLANE TILES, one per plane shown, each the
// lens on that plane painted as the bench paints a tile: the signal grey at
// the row's gain through BenchView's gamma, the page's mask magenta, the
// outline's edge yellow; where two different labels of a 16-bit label mask
// touch, a yellow line on the higher label's side, so a split shows; the edge
// of the row's exclude region cyan, over everything. Each tile is captioned
// with its plane and its height over the first plane of the range. With the
// grid the two SIDE VIEWS through the lens centre: XZ (x across, at the lens
// centre's y) and YZ (y across, at its x), every plane of the range from the
// top down, painted the same way, z stretched by zScale, nearest neighbour,
// as magnified as their boxes allow up to SIDE_ZOOM times the tiles'
// magnification; a short grey tick left of a side view marks each plane whose
// tile is on show. Under the grid or beside it, whichever leaves the tiles larger
// (layout): a range of 20 planes is wider than tall at the tiles'
// magnification, a 36-plane one about square.
// WITH spec.sides false (Mito morphology 3D) there are no
// side views and the tiles take their room (layoutPlain); with spec.view3d
// too, the 3D panel stands first among the tiles, at a tile's size or a block
// of them (state3d).
//
// THE CONTROLS ARE A COLUMN LEFT OF THE PICTURES (column(), FieldSide),
// each row's whole selection in it with the row's own buttons
// (RowCells), so the pictures have the rest of the screen. A review picture
// (spec.review) has no column: its title, note, page bar and overviews are
// painted (picture).
//
// THE PLANES: spec.planes per row, else the planes where any page's mask has
// a voxel, one more each side, within the stack (the whole stack when no
// mask has one). Past MAX_PLANES, every second plane, the first and last
// kept. The side views and the overview take every plane of the range.
//
// PLANES IN SETS, NOT SMALLER TILES (with many previews
// they become too small to judge). Where all the tiles together would come out
// under MIN_PLANE, the window shows them a set at a time (inSets, onShow), with
// Previous planes and Next planes in the column. It opens on the middle set. A
// flip to another page keeps the set, so a plane is still compared in place. A
// review picture shows every tile.
//
// LAYOUT (layout): the tile side and the grid's columns that give the largest
// tile in the screen's room with the side views at least at the tiles'
// magnification; the room left over goes to the side views, then in a review
// picture to the overview. The side views' boxes are sized at the opening magnification and
// kept, so nothing moves when it changes.
//
// MARKS (spec.marks true), the bench's, per row, on one page: a first click
// on a row's tiles or side views marks every row of the page shown Refine;
// each click after on a row of that page steps that row alone, Refine,
// upwards, downwards, Refine again; a click on another page moves the marks
// there, every row at Refine. Off the marked page a line under Previous and
// Next says where the marks are.
//
// BRIGHTNESS: each row's picture is the macro's linear 8-bit at the row's
// gain through the gamma. Increase brightness multiplies every row's gain by
// 1/0.72 a press (the pipeline's press, Auto-brightness and the display gamma
// in the guidelines), up to BRIGHT_MAX presses; Reset brightness goes back.
//
// BUILT FROM THE BENCH'S PIECES: SmartRound.run (the placement, the raise, the
// wait, scripted and HEADLESS), MeasureWindows.frame (closing answers CANCEL),
// BenchRound.lensSide (the magnification levels, counted in objects), and
// BenchView's fonts, frames, buttons, fit, lensRect, densest, LEVELS and
// colours. The tiles are composed here (compose), since the bench's draws no
// label or exclude edge; each is cut first, with a pixel of border, into
// typed arrays (view), so one path serves a plane and a side view alike.
// show() reads the images on the calling thread, the macro's, before the
// window is built on the event thread.
//
// THE SPEC, one JavaScript object literal:
//   title, note, warning   the header, as the bench's ("" for no warning)
//   rows     [{ label, base, region, exclude, gain, zScale }]: base an 8-bit
//            stack (the channel, linear from the routine's display range),
//            region an 8-bit plane of its size, 255 inside the outline;
//            exclude, optional, an 8-bit stack of its size, 255 inside a
//            region the run leaves out or counts only inside; gain as the
//            bench's; zScale the voxel depth over the pixel width (from
//            base's calibration when absent)
//   pages    [{ label, sub, current, masks: [ID per row], objects: [n per
//            row], tubes, tubeZ }]: masks 8-bit 0/255 or 16-bit label stacks
//            of base's size. tubes and tubeZ, optional, for the 3D panel's
//            network view (state3d): tubes an ID per row (0 for none) of an
//            8-bit stack on the skeleton's grid, base's width and height, 255
//            a centre-line voxel and 1-254 a voxel of a piece left with none;
//            tubeZ per row where each of its planes lies among base's,
//            1-based
//   page     the page to open on; default the page marked current, else 0
//   planes   optional [[first, last] per row], 1-based
//   lens     optional [[x, y] per row] in the cell's pixels; -1, -1 puts it
//            where the current page's mask has the most edge (densest)
//   zoom, objectPx, unit   as the bench's (unit "objects" when absent), but
//            Whole selection (0) only with sides false (firstLevel)
//   bright   optional, the brightness step to open at
//   marks    true for marks; markLabels optional, their names at 1 to 3
//   rowButtons [{ key, label }], beside each row's whole selection
//   buttons  [{ key, label, fill, group }], the ways on; fill "blue",
//            "green" or "grey", by default the first blue, key "accept" green,
//            the rest grey; Enter is the first. group, optional, a heading in
//            bold before a run of buttons that share it (Many nuclei 3D's "Re-render
//            objects"), the runs a gap apart. A green one stands at the foot of
//            the column
//   fields   optional [{ key, label, value, units, group }], typed fields on
//            the column among the ways on: a field's label, its box holding
//            value as text and its units after it, under the heading of its
//            group's first button, or before every button when no button has
//            its group. The macro reads and checks what is typed (Many nuclei 3D's
//            Smoothing, which applies from the next render)
//   labels   optional { hide, brighter, reset, zoom, hide3d, objects3d,
//            network3d, reset3d }, the
//            controls' words
//   sides    false for no side views: layoutPlain, the tiles taking their room
//   maxPlanes optional, the planes tiled before every second one (MAX_PLANES)
//   filledOnly true for no tile of a plane that holds no object where the
//            lens looks (Mito morphology 3D): the range
//            without its MARGIN, and the tiles filled in order with the planes
//            where some page's mask reaches inside the lens, the same on every
//            page, redone when the lens moves (shownPlanes)
//   view3d   true for the 3D panel (shown only when the macro has loaded
//            Render 3D.groovy: fluoromap.render3d.obj in ImageJ's properties;
//            see state3d): with sides false first among the tiles
//            (layoutPlain); with the side views, a square at the band's left,
//            the tiles and side views beside it (layout3d)
//   axial    optional, the axial blur ratio in force: the 3D panel offers z
//            squashed by it (the default) as well as true spacing
//   objectView optional, with pages' tubes: 1 opens the 3D panel on the
//            object view, else it opens on the network view
//   x, y, center, above, beside (with image)   SmartRound.run's placement
//   scripted as every window's
//
// THE ANSWER, lines joined by "\n": button=<key>, page=<the page shown,
// 0-based>, row=<the row of a row button, 0-based; -1 for another's>, a
// line <key>=<text as typed> per field, then
// with marks markpage=<the marked page, -1 none> and mark1=, mark2= (none,
// refine, up or down, a line per row), then bright=<presses>, zoom=<level>,
// lens1=x,y (and lens2=x,y), hide=0|1, and with the network view
// objectview=0|1 (the 3D panel's view left on). CANCEL when the window was
// closed, HEADLESS with no screen.
//
// PlaneRound.snapshot(spec, page, path, w, h) paints a page as the window
// would lay it out on a w x h screen (a 48 px taskbar off its height), its
// controls included, into a PNG, and shows nothing. It answers
// "OK|<width>x<height>" or "ERROR|<what failed>".
var PlaneRound = {
	MAX_PLANES: 16,
	MARGIN: 1,
	CYAN: 0x00FFFF,
	COUNT: 0x0067C0,
	GAPY: 6,
	BRIGHT_STEP: 1 / 0.72,
	BRIGHT_MAX: 12,
	TASKBAR: 48,
	MARK_KEYS: ["none", "refine", "up", "down"],
	MARK_NAMES: ["", "Refine", "Refine upwards", "Refine downwards"],

	// An ID's stack: 8-bit only (bits 8) or 8- or 16-bit (bits 16), with its
	// planes read once each (planeOf); null when the ID finds nothing of that
	// type
	stackOf: function(id, bits) {
		if (id == null || !(Math.abs(id) >= 1)) return null;
		var ij = Packages.ij;
		var imp = ij.WindowManager.getImage(Math.round(id) | 0);
		if (imp == null) return null;
		var t = imp.getType();
		var eight = t == ij.ImagePlus.GRAY8, sixteen = t == ij.ImagePlus.GRAY16;
		if (!eight && !(bits == 16 && sixteen)) return null;
		return { imp: imp, stack: imp.getStack(), w: imp.getWidth(), h: imp.getHeight(),
			nz: imp.getStackSize(), label: sixteen, planes: {} };
	},

	planeOf: function(s, z) {
		var p = s.planes[z];
		if (p == null) {
			p = s.stack.getPixels(z | 0);
			s.planes[z] = p;
		}
		return p;
	},

	// Whether plane z holds any voxel: ImageJ's statistics, compiled speed
	anyVoxel: function(s, z) {
		return s.stack.getProcessor(z | 0).getStats().max > 0;
	},

	// The maximum over planes a to b, as a pixel array
	project: function(s, a, b) {
		if (a >= b) return this.planeOf(s, a);
		var ij = Packages.ij;
		var zp = new ij.plugin.ZProjector(new ij.ImagePlus("PlaneRound projection", s.stack));
		zp.setMethod(ij.plugin.ZProjector.MAX_METHOD);
		zp.setStartSlice(a | 0);
		zp.setStopSlice(b | 0);
		zp.doProjection();
		return zp.getProjection().getProcessor().getPixels();
	},

	unitOf: function(u) {
		var s = ("" + u).toLowerCase();
		var micro = String.fromCharCode(181) + "m";
		if (s == "micron" || s == "microns" || s == "um" || s == micro) return "um";
		if (s == "" || s == "pixel" || s == "pixels") return "";
		return "" + u;
	},

	/* What the window draws from, read once: per row the cell (its stack, its
	 * outline's pixels and centroid, its exclude stack, calibration, zScale,
	 * gain), its plane range, the planes tiled and the planes of the side views,
	 * and the overview's projection; per row and page the mask's stack, and
	 * with the network view its centre lines ({ s: the stack, z: a Java
	 * double[] of its planes' places }, M.tubes; M.hasTubes when a page has
	 * any). M.current is the page marked current, -1 none.
	 */
	model: function(spec) {
		var M = { rows: [], masks: [], tubes: [], hasTubes: false, current: -1 };
		var r, k;
		for (k = 0; k < spec.pages.length; k++) {
			if (spec.pages[k].current === true && M.current < 0) M.current = k;
		}
		for (r = 0; r < spec.rows.length; r++) {
			var row = spec.rows[r];
			var R = this.stackOf(row.base, 8);
			if (R != null) this.cellOf(R, row);
			var mr = [], tr = [];
			for (k = 0; k < spec.pages.length; k++) {
				var ms = null;
				if (R != null && spec.pages[k].masks != null) {
					ms = this.stackOf(spec.pages[k].masks[r], 16);
					if (ms != null && (ms.w != R.w || ms.h != R.h || ms.nz != R.nz)) ms = null;
				}
				mr.push(ms);
				var tl = (ms != null) ? this.tubesOf(spec.pages[k], r, R) : null;
				if (tl != null) M.hasTubes = true;
				tr.push(tl);
			}
			M.rows.push(R);
			M.masks.push(mr);
			M.tubes.push(tr);
			if (R != null) {
				R.range = this.range(spec, M, r);
				R.tiles = this.tilePlanes(R.range[0], R.range[1], spec.maxPlanes);
				R.strip = [];
				for (var z = R.range[0]; z <= R.range[1]; z++) R.strip.push(z);
				R.proj = this.project(R, R.range[0], R.range[1]);
			}
		}
		return M;
	},

	// Page p's centre lines on row r ({ s, z }), or null: an 8-bit stack of
	// the cell's width and height with a place for each of its planes
	tubesOf: function(p, r, R) {
		if (p.tubes == null || p.tubeZ == null || p.tubeZ[r] == null) return null;
		var s = this.stackOf(p.tubes[r], 8);
		if (s == null || s.w != R.w || s.h != R.h || s.nz != p.tubeZ[r].length) return null;
		var z = Packages.java.lang.reflect.Array.newInstance(Packages.java.lang.Double.TYPE, s.nz | 0);
		for (var j = 0; j < s.nz; j++) z[j] = Number(p.tubeZ[r][j]);
		return { s: s, z: z };
	},

	cellOf: function(R, row) {
		var V = BenchView;
		var C = V.cell(row.base, row.region);
		R.region = C.region;
		R.regionPx = C.regionPx;
		R.cx = C.cx;
		R.cy = C.cy;
		var ex = (row.exclude != null) ? this.stackOf(row.exclude, 8) : null;
		R.excl = (ex != null && ex.w == R.w && ex.h == R.h && ex.nz == R.nz) ? ex : null;
		var cal = R.imp.getCalibration();
		R.unit = this.unitOf(cal.getUnit());
		R.pd = (R.unit != "" && cal.pixelDepth > 0) ? cal.pixelDepth : 0;
		if (row.zScale != null && row.zScale > 0) R.zScale = row.zScale;
		else R.zScale = (R.pd > 0 && cal.pixelWidth > 0) ? R.pd / cal.pixelWidth : 1;
		R.gain = V.gainOf(row.gain);
	},

	// Row r's plane range, [first, last], 1-based: spec.planes, else the
	// planes where any page's mask has a voxel, MARGIN more each side (none
	// with spec.filledOnly), within the stack; the whole stack when none has one
	range: function(spec, M, r) {
		var R = M.rows[r];
		if (spec.planes != null && spec.planes[r] != null) {
			var a = Math.round(spec.planes[r][0]), b = Math.round(spec.planes[r][1]);
			if (b < a) { var t = a; a = b; b = t; }
			return [Math.max(1, Math.min(R.nz, a)), Math.max(1, Math.min(R.nz, b))];
		}
		var lo = 0, hi = 0, z;
		for (var k = 0; k < M.masks[r].length; k++) {
			var ms = M.masks[r][k];
			if (ms == null) continue;
			var f = 0;
			for (z = 1; z <= R.nz; z++) {
				if (this.anyVoxel(ms, z)) { f = z; break; }
			}
			if (f == 0) continue;
			var l = f;
			for (z = R.nz; z > f; z--) {
				if (this.anyVoxel(ms, z)) { l = z; break; }
			}
			if (lo == 0 || f < lo) lo = f;
			if (l > hi) hi = l;
		}
		if (lo == 0) return [1, R.nz];
		var mg = (spec.filledOnly === true) ? 0 : this.MARGIN;
		return [Math.max(1, lo - mg), Math.min(R.nz, hi + mg)];
	},

	/* The planes row r's tiles show, in order: R.tiles; with spec.filledOnly
	 * the planes of the range where some page's mask has a voxel inside lens
	 * rectangle lq, every one when they fit the tiles, else as many as the
	 * tiles hold, evenly spaced, the first and last kept. The same on every
	 * page, so flipping pages compares a plane in place; tiles left over draw
	 * nothing. R.tiles when no page has a voxel there. Kept in S.cache, which
	 * fresh() empties when the lens or the magnification moves.
	 */
	shownPlanes: function(spec, M, S, r, lq) {
		var R = M.rows[r];
		if (spec.filledOnly !== true) return R.tiles;
		var key = "p|" + r;
		var hit = S.cache.get(key);
		if (hit != null) return hit;
		var have = [];
		for (var z = R.range[0]; z <= R.range[1]; z++) {
			for (var k = 0; k < M.masks[r].length; k++) {
				var ms = M.masks[r][k];
				if (ms != null && this.anyIn(ms, z, lq)) {
					have.push(z);
					break;
				}
			}
		}
		var slots = R.tiles.length, out = have;
		if (have.length == 0) out = R.tiles;
		else if (have.length > slots) {
			out = [];
			for (var i = 0; i < slots; i++) out.push(have[Math.round(i * (have.length - 1) / Math.max(1, slots - 1))]);
		}
		S.cache.put(key, out);
		return out;
	},

	/* The window's layout, make(n) being the layout of n tiles a row: every
	 * tile, or while a tile is under MIN_PLANE one set more, down to
	 * SET_LEAST planes a set. L.n is the tiles a set and L.sets the most
	 * sets a row can need.
	 */
	MIN_PLANE: 180,
	SET_LEAST: 6,
	inSets: function(M, make) {
		var most = 1;
		for (var r = 0; r < M.rows.length; r++) {
			if (M.rows[r] != null) most = Math.max(most, M.rows[r].tiles.length);
		}
		for (var sets = 1; ; sets++) {
			var L = make(Math.ceil(most / sets));
			L.sets = Math.ceil(most / L.n);
			if (L.T >= this.MIN_PLANE || Math.ceil(most / (sets + 1)) < this.SET_LEAST) return L;
		}
	},

	// The sets there are where the lenses are now; S.set put within them, on
	// the middle one before any was chosen
	setsNow: function(spec, M, L, S) {
		var most = 1;
		this.fresh(S);
		for (var r = 0; r < M.rows.length; r++) {
			if (M.rows[r] != null) most = Math.max(most, this.shownPlanes(spec, M, S, r, BenchView.lensRect(M.rows[r], S.lens[r], this.lensSide(spec, M, L, S.zoom, r))).length);
		}
		var n = Math.ceil(most / L.n);
		S.set = (S.set < 0) ? Math.floor((n - 1) / 2) : Math.min(S.set, n - 1);
		return n;
	},

	// The planes of row r on show, of shown, all it has: the set's. A row's
	// last set is a whole one, taking planes of the set before it
	onShow: function(L, S, shown) {
		var a = Math.max(0, Math.min(Math.max(0, S.set) * L.n, shown.length - L.n));
		return shown.slice(a, a + L.n);
	},

	// Whether plane z of stack s holds a voxel inside rectangle q (clipped to
	// the plane): ImageJ's statistics on the rectangle, compiled speed
	anyIn: function(s, z, q) {
		var x0 = Math.max(0, q.x | 0), y0 = Math.max(0, q.y | 0);
		var x1 = Math.min(s.w, (q.x + q.w) | 0), y1 = Math.min(s.h, (q.y + q.h) | 0);
		if (x1 <= x0 || y1 <= y0) return false;
		var ip = s.stack.getProcessor(z | 0);
		ip.setRoi((x0 | 0), (y0 | 0), (x1 - x0) | 0, (y1 - y0) | 0);
		var mx = ip.getStats().max;
		ip.resetRoi();
		return mx > 0;
	},

	// The planes tiled: all of a to b, or past maxP (spec.maxPlanes, else
	// MAX_PLANES) every second one, a and b kept
	tilePlanes: function(a, b, maxP) {
		var out = [], z;
		var cap = (maxP != null && maxP > 0) ? maxP : this.MAX_PLANES;
		if (b - a + 1 <= cap) {
			for (z = a; z <= b; z++) out.push(z);
			return out;
		}
		for (z = a; z <= b; z += 2) out.push(z);
		if (out[out.length - 1] != b) out.push(b);
		return out;
	},

	// The state the window opens with
	state: function(spec, M) {
		var V = BenchView;
		var S = { page: 0, zoom: V.DEFAULT_LEVEL, hide: false, bright: 0, lens: [], marks: [], markPage: -1, set: -1,
			warn: V.str(spec.warning), cache: new Packages.java.util.HashMap(), ctx: "", ovCache: {} };
		var n = spec.pages.length;
		var p = (spec.page != null) ? Math.round(spec.page) : -1;
		if (p >= 0 && p < n) S.page = p;
		else if (M != null && M.current >= 0) S.page = M.current;
		if (spec.zoom != null && spec.zoom >= this.firstLevel(spec) && spec.zoom < V.LEVELS.length) S.zoom = Math.round(spec.zoom);
		if (spec.bright != null && spec.bright >= 0) S.bright = Math.min(this.BRIGHT_MAX, Math.round(spec.bright));
		for (var r = 0; r < spec.rows.length; r++) {
			var l = (spec.lens != null && spec.lens[r] != null) ? spec.lens[r] : [-1, -1];
			S.lens.push([Math.round(l[0]), Math.round(l[1])]);
			S.marks.push(0);
		}
		return S;
	},

	/* The Magnification dropdown's first level: Whole selection (0) only with
	 * no side views (sides false). layout sizes the side views' boxes at the
	 * opening magnification, so on Whole selection they would draw smaller
	 * than their boxes, so that view is not offered there. A spec asking for
	 * level 0 beside side views opens at the default level.
	 */
	firstLevel: function(spec) {
		return (spec.sides === false) ? 0 : 1;
	},

	// Row r's gain at the brightness step in force
	gainOf: function(M, S, r) {
		return M.rows[r].gain * Math.pow(this.BRIGHT_STEP, S.bright);
	},

	// Screen pixels per picture pixel at level z, as BenchRound.lensSide counts
	// them; the opening level's for Whole selection
	screenPerPx: function(spec, z) {
		var V = BenchView;
		if (z <= 0 || z >= V.LEVELS.length) z = V.DEFAULT_LEVEL;
		return (spec.objectPx != null && spec.objectPx > 0) ? V.LEVELS[z] / spec.objectPx : V.FALLBACK[z];
	},

	lensSide: function(spec, M, L, z, r) {
		return BenchRound.lensSide(spec, { cells: M.rows }, L, z, r);
	},

	// Every row's lens still at -1 put where the current page's mask is
	// busiest (densest)
	placeLenses: function(spec, M, L, S) {
		for (var r = 0; r < M.rows.length; r++) {
			var R = M.rows[r];
			if (R == null) continue;
			if (S.lens[r][0] >= 0 && S.lens[r][1] >= 0) continue;
			var k = (M.current >= 0) ? M.current : S.page;
			var ms = (k < M.masks[r].length) ? M.masks[r][k] : null;
			S.lens[r] = this.densest(R, ms, this.lensSide(spec, M, L, S.zoom, r));
		}
	},

	/* The centre, [x, y] in the cell's pixels, of the window of side `side`
	 * holding the most mask EDGE, summed over the planes tiled; the outline's
	 * centroid with no mask or no edge. Edge, not BenchView.densest's count of
	 * objects: that count is an Euler number, objects less holes, and a 3D
	 * network is one object full of holes, projected or not (the count goes
	 * negative, so the lens would fall back to the
	 * centroid, the nucleus). Edge still leaves a fused clump, all inside and
	 * little rim, for finer structure. Compiled: each plane's 0/1 mask through
	 * ImageJ's Find Edges, added up, then averaged down to a grid an eighth of
	 * the side, where the window is searched as BenchView.densest searches it.
	 */
	densest: function(R, ms, side) {
		var ij = Packages.ij;
		if (ms == null) return [R.cx, R.cy];
		var W = R.w, H = R.h, t, x, y;
		var acc = new ij.process.FloatProcessor(W | 0, H | 0);
		for (t = 0; t < R.tiles.length; t++) {
			var fp = ms.stack.getProcessor(R.tiles[t] | 0).convertToFloatProcessor();
			fp.max(1);
			fp.findEdges();
			acc.copyBits(fp, 0, 0, ij.process.Blitter.ADD);
		}
		var q = Math.max(1, Math.round(side / 8));
		var gw = Math.max(1, Math.ceil(W / q)), gh = Math.max(1, Math.ceil(H / q));
		var cnt = acc.resize(gw | 0, gh | 0, true).getPixels();
		var total = 0;
		for (t = 0; t < gw * gh; t++) total += cnt[t];
		if (!(total > 0)) return [R.cx, R.cy];
		var kw = Math.max(1, Math.min(gw, Math.round(side / q)));
		var kh = Math.max(1, Math.min(gh, Math.round(side / q)));
		var I = new Float64Array((gw + 1) * (gh + 1));
		for (y = 0; y < gh; y++) {
			var run = 0;
			for (x = 0; x < gw; x++) {
				run += cnt[y * gw + x];
				I[(y + 1) * (gw + 1) + x + 1] = I[y * (gw + 1) + x + 1] + run;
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

	pageText: function(spec, k) {
		var V = BenchView;
		var p = spec.pages[k];
		var t = "Page " + (k + 1) + " of " + spec.pages.length + " - " + V.str(p.label);
		if (V.str(p.sub) != "") t += " - " + V.str(p.sub);
		if (p.current === true) t += " (current)";
		return t;
	},

	markedText: function(spec, k) {
		return "Your marks are on page " + (k + 1) + " (" + BenchView.str(spec.pages[k].label) + ")";
	},

	markName: function(spec, m) {
		if (spec.markLabels != null && spec.markLabels[m] != null) return BenchView.str(spec.markLabels[m]);
		return this.MARK_NAMES[m];
	},

	countText: function(spec, k, r) {
		var o = spec.pages[k].objects;
		var n = (o != null && o[r] != null) ? o[r] : -1;
		if (!(n >= 0)) return "";
		var unit = (spec.unit != null && ("" + spec.unit) != "") ? "" + spec.unit : "objects";
		return BenchView.countOf(n, unit);
	},

	planeText: function(R, z) {
		var t = "z " + z;
		if (R.pd > 0) t += "  " + ((z - R.range[0]) * R.pd).toFixed((R.pd < 0.1) ? 2 : 1) + " " + R.unit;
		return t;
	},

	/* The picture's rectangles for a picture area of availW x availH, the same
	 * on every page: the tile side T, the grid's columns, each row's band,
	 * overview, row buttons (ctrlH tall), tiles, captions and side-view boxes,
	 * and the page bar. Text positions are baselines. zoom is the opening
	 * magnification, which sizes the side views' boxes; they keep that size.
	 *
	 * First the largest tile: every column count, with the side views at the
	 * tiles' magnification either beside the grid (one over the other, a tile
	 * wide, or side by side, two) or under it, side by side. Then what room is
	 * left goes to the side views, up to SIDE_ZOOM times the tiles'
	 * magnification, beside: one over the other
	 * or side by side, whichever magnifies more; and what they leave to the
	 * overview, up to 1.6 tiles.
	 *
	 * bare true is the window's: no header, page bar or overview, which stand in
	 * its column (column()). Without it, a review picture's, which has no column
	 * (picture()): all of them drawn, the overview left of the tiles. per is
	 * the most tiles a row, when not all (inSets).
	 */
	SIDE_ZOOM: 3,
	layout: function(spec, M, availW, availH, ctrlH, zoom, bare, per) {
		var V = BenchView;
		var g = V.measurer();
		var fH = g.getFontMetrics(V.font(true, 18)), fN = g.getFontMetrics(V.font(false, 14));
		var fP = g.getFontMetrics(V.font(true, 15)), fL = g.getFontMetrics(V.font(true, 14));
		var fC = g.getFontMetrics(V.font(false, 12));
		var PAD = V.PAD, GAP = V.GAP, M6 = V.M, OVGAP = 2 * V.GAP, GY = this.GAPY;
		var nRows = spec.rows.length, r, k;
		// An overview's place beside the tiles: one, or none in the window
		var ov = (bare === true) ? 0 : 1;
		var n = 1, zN = 0;
		for (r = 0; r < nRows; r++) {
			if (M.rows[r] == null) continue;
			n = Math.max(n, M.rows[r].tiles.length);
			zN = Math.max(zN, M.rows[r].strip.length * M.rows[r].zScale);
		}
		if (per != null) n = Math.min(n, per);
		var zl = (zoom > 0 && zoom < V.LEVELS.length) ? zoom : V.DEFAULT_LEVEL;
		var pageH = Math.max(32, fP.getHeight() + 12);
		var topH = fH.getHeight() + 4 + fN.getHeight() + 4 + fN.getHeight() + 8 + pageH + 6;
		if (ov == 0) topH = 0;
		var labelH = fL.getHeight() + 6;
		var capH = 4 + fC.getHeight();
		var ctrlPart = (ctrlH > 0) ? ctrlH + 6 : 0;
		var fixedH = 2 * PAD + topH + nRows * (labelH + 2 * M6) + (nRows - 1) * V.ROW_GAP;
		var bandMax = Math.floor((availH - fixedH) / Math.max(1, nRows));
		// A side view's height at the tiles' magnification (its width is a tile's)
		var sNat = Math.ceil(zN * this.screenPerPx(spec, zl));
		var best = null;
		var consider = function(c) {
			if (best == null || c.T > best.T || (c.T == best.T && c.gr < best.gr)) best = c;
		};
		for (var cols = 1; cols <= n; cols++) {
			var gr = Math.ceil(n / cols);
			var gridFixed = 2 * PAD + 2 * M6 + ov * OVGAP + (cols - 1) * GAP;
			var th = Math.floor((bandMax - gr * capH - (gr - 1) * GY) / gr);
			for (var sc = 1; sc <= 2; sc++) {
				// One over the other only where both fit the band
				if (sc == 1 && 2 * (sNat + capH) + GY > bandMax) continue;
				var tw = Math.floor((availW - gridFixed - OVGAP - (sc - 1) * GAP) / (cols + ov + sc));
				consider({ T: Math.min(tw, th, bandMax - ctrlPart), cols: cols, gr: gr, under: false });
			}
			if (cols >= 2) {
				var sUnder = GY + Math.min(sNat, Math.floor(bandMax / 2)) + capH;
				var tu = Math.floor((availW - gridFixed) / (cols + ov));
				var thu = Math.floor((bandMax - sUnder - gr * capH - (gr - 1) * GY) / gr);
				consider({ T: Math.min(tu, thu, bandMax - ctrlPart), cols: cols, gr: gr, under: true });
			}
		}
		var T = Math.max(40, best.T);
		var cols = best.cols;
		var gridW = cols * T + (cols - 1) * GAP;
		var blockH = best.gr * (T + capH) + (best.gr - 1) * GY;
		// Each row's lens side and side-view height at the opening magnification;
		// the magnification a pair of boxes gives every row, and the room the
		// side views then take
		var lsOf = [], zOf = [];
		for (r = 0; r < nRows; r++) {
			if (M.rows[r] == null) continue;
			lsOf.push(this.lensSide(spec, M, { T: T }, zl, r));
			zOf.push(M.rows[r].strip.length * M.rows[r].zScale);
		}
		var cap = this.SIDE_ZOOM;
		var fitZ = function(bw, bh) {
			var z = -1;
			for (var i = 0; i < lsOf.length; i++) {
				var zi = Math.min(bw / lsOf[i], bh / zOf[i], cap * T / lsOf[i]);
				if (z < 0 || zi < z) z = zi;
			}
			return (z > 0) ? z : 1;
		};
		var sizeAt = function(z) {
			var w = 1, h = 1;
			for (var i = 0; i < lsOf.length; i++) {
				w = Math.max(w, Math.ceil(lsOf[i] * z));
				h = Math.max(h, Math.ceil(zOf[i] * z));
			}
			return { w: w, h: h };
		};
		var band, stack = false, sz, z, left;
		var fixedNoStrips = 2 * PAD + 2 * M6 + ov * (T + OVGAP) + gridW;
		if (best.under) {
			z = fitZ(Math.floor((gridW - OVGAP) / 2), bandMax - blockH - GY - capH);
			sz = sizeAt(z);
			band = Math.max(blockH + GY + sz.h + capH, T + ctrlPart);
			left = availW - fixedNoStrips;
		} else {
			var wcol = availW - fixedNoStrips - OVGAP;
			var zSide = fitZ(Math.floor((wcol - GAP) / 2), bandMax - capH);
			var zStack = fitZ(wcol, Math.floor((bandMax - 2 * capH - GY) / 2));
			stack = zStack > zSide;
			z = stack ? zStack : zSide;
			sz = sizeAt(z);
			band = Math.max(blockH, T + ctrlPart, stack ? 2 * (sz.h + capH) + GY : sz.h + capH);
			left = wcol - (stack ? sz.w : 2 * sz.w + GAP);
		}
		var ovS = (ov == 0) ? 0 : T + Math.max(0, Math.min(left, band - ctrlPart - T, Math.floor(0.6 * T)));
		var gx0 = 2 * M6 + ov * (ovS + OVGAP);
		var bandW = best.under ? gx0 + Math.max(gridW, 2 * sz.w + OVGAP) : gx0 + gridW + OVGAP + (stack ? sz.w : 2 * sz.w + GAP);
		var L = { T: T, cols: cols, gr: best.gr, under: best.under, stack: stack, n: n, ovS: ovS, capH: capH, sideZoom: z, rows: [] };
		L.width = 2 * PAD + bandW;
		var y = PAD;
		if (ov == 1) {
			// At least as wide as the header, and the page bar at its widest
			var pageW = 0, hintW = 0;
			for (k = 0; k < spec.pages.length; k++) {
				pageW = Math.max(pageW, fP.stringWidth(this.pageText(spec, k)));
				if (spec.marks === true) hintW = Math.max(hintW, fN.stringWidth(this.markedText(spec, k)));
			}
			var bw = 110;
			var barW = pageW + 16 + 2 * bw + 8 + ((hintW > 0) ? 16 + hintW : 0);
			var textW = Math.max(fH.stringWidth(V.str(spec.title)), fN.stringWidth(V.str(spec.note)), fN.stringWidth(V.str(spec.warning)));
			L.width = Math.max(L.width, 2 * PAD + textW, 2 * PAD + barW);
			L.headY = y + fH.getAscent();
			y += fH.getHeight() + 4;
			L.noteY = y + fN.getAscent();
			y += fN.getHeight() + 4;
			L.warnY = y + fN.getAscent();
			y += fN.getHeight() + 8;
			var bh = pageH - 4;
			L.pageTextY = y + Math.floor((bh - fP.getHeight()) / 2) + fP.getAscent();
			L.prev = { x: PAD + pageW + 16, y: y, w: bw, h: bh };
			L.next = { x: L.prev.x + bw + 8, y: y, w: bw, h: bh };
			L.hintX = L.next.x + bw + 16;
			L.hintY = y + Math.floor((bh - fN.getHeight()) / 2) + fN.getAscent();
			y += pageH + 6;
		}
		for (r = 0; r < nRows; r++) {
			var RL = { labelX: PAD, labelY: y + fL.getAscent(), tiles: [], caps: [], strips: [], stripCaps: [] };
			y += labelH;
			RL.band = { x: PAD, y: y, w: bandW, h: 2 * M6 + band };
			var top = y + M6;
			if (ov == 1) {
				RL.ov = { x: PAD + M6, y: top, w: ovS, h: ovS };
				RL.ovFit = (M.rows[r] != null) ? V.fit(M.rows[r], ovS, ovS) : { x: 0, y: 0, w: ovS, h: ovS };
			}
			var gx = PAD + gx0 - M6;
			for (k = 0; k < n; k++) {
				var tx = gx + (k % cols) * (T + GAP), ty = top + Math.floor(k / cols) * (T + capH + GY);
				RL.tiles.push({ x: tx, y: ty, w: T, h: T });
				RL.caps.push({ x: tx, w: T, y: ty + T + 3 + fC.getAscent() });
			}
			// The side views: under the grid side by side, or beside it side by
			// side or one over the other
			for (var s = 0; s < 2; s++) {
				var bx, by;
				if (best.under) { bx = gx + s * (sz.w + OVGAP); by = top + blockH + GY; }
				else if (stack) { bx = gx + gridW + OVGAP; by = top + s * (sz.h + capH + GY); }
				else { bx = gx + gridW + OVGAP + s * (sz.w + GAP); by = top; }
				RL.strips.push({ x: bx, y: by, w: sz.w, h: sz.h });
				RL.stripCaps.push({ x: bx, w: sz.w, y: by + sz.h + 3 + fC.getAscent() });
			}
			// Where a click marks the row: its tiles and side views
			var jx = Math.max(RL.band.x, gx - GAP);
			RL.judge = { x: jx, y: RL.band.y, w: RL.band.x + RL.band.w - jx, h: RL.band.h };
			L.rows.push(RL);
			y += RL.band.h + V.ROW_GAP;
		}
		L.height = y - V.ROW_GAP + PAD;
		g.dispose();
		return L;
	},

	/* The window's layout with no side views (spec.sides false). Each row's band
	 * is a grid of equal squares filled in order: the 3D panel (has3d) first, a
	 * block of k x k of them in the top left corner, then the plane tiles, right of
	 * it and under it. Two rows' bands stand one over the other or side by side.
	 * Every arrangement is tried, and the one with the largest tile wins, a panel
	 * a square larger being worth BLOCK of the tile's side. The rectangles are
	 * layout's, with no side views; RL.v3 is the panel's. per is layout's.
	 */
	BLOCK: 0.1,
	layoutPlain: function(spec, M, availW, availH, has3d, per) {
		var V = BenchView;
		var g = V.measurer();
		var fL = g.getFontMetrics(V.font(true, 14)), fC = g.getFontMetrics(V.font(false, 12));
		var PAD = V.PAD, GAP = V.GAP, M6 = V.M, GY = this.GAPY;
		var nRows = spec.rows.length, r, n = 1;
		for (r = 0; r < nRows; r++) {
			if (M.rows[r] != null) n = Math.max(n, M.rows[r].tiles.length);
		}
		if (per != null) n = Math.min(n, per);
		var labelH = fL.getHeight() + 6, capH = 4 + fC.getHeight();
		var best = null;
		for (var across = 1; across <= Math.min(2, nRows); across++) {
			var down = Math.ceil(nRows / across);
			var bw = Math.floor((availW - 2 * PAD - (across - 1) * V.ROW_GAP) / across) - 2 * M6;
			var bh = Math.floor((availH - 2 * PAD - (down - 1) * V.ROW_GAP) / down) - labelH - 2 * M6;
			for (var k = has3d ? 1 : 0; k <= (has3d ? 3 : 0); k++) {
				for (var cols = Math.max(1, k); cols <= n + k; cols++) {
					var gr = Math.max(k, Math.ceil((n + k * k) / cols));
					var Tc = Math.floor(Math.min((bw - (cols - 1) * GAP) / cols, (bh - gr * capH - (gr - 1) * GY) / gr));
					var worth = Tc * (1 + this.BLOCK * Math.max(0, k - 1));
					if (best == null || worth > best.worth) best = { T: Tc, k: k, cols: cols, gr: gr, across: across, worth: worth };
				}
			}
		}
		var T = Math.max(40, best.T), B = best.k;
		var bandW = 2 * M6 + best.cols * T + (best.cols - 1) * GAP;
		var bandH = 2 * M6 + best.gr * (T + capH) + (best.gr - 1) * GY;
		var L = { T: T, cols: best.cols, gr: best.gr, block: B, across: best.across, under: false, stack: false, n: n, ovS: 0, capH: capH, sideZoom: 0, rows: [], v3: has3d };
		for (r = 0; r < nRows; r++) {
			var bx = PAD + (r % best.across) * (bandW + V.ROW_GAP);
			var by = PAD + Math.floor(r / best.across) * (labelH + bandH + V.ROW_GAP);
			var RL = { labelX: bx, labelY: by + fL.getAscent(), tiles: [], caps: [], strips: [], stripCaps: [] };
			RL.band = { x: bx, y: by + labelH, w: bandW, h: bandH };
			RL.judge = { x: bx, y: by + labelH, w: bandW, h: bandH };
			var gx = bx + M6, top = by + labelH + M6;
			if (B > 0) RL.v3 = { x: gx, y: top, w: B * T + (B - 1) * GAP, h: B * T + (B - 1) * (capH + GY) };
			for (var c = 0; RL.tiles.length < n; c++) {
				var i = c % best.cols, j = Math.floor(c / best.cols);
				if (i < B && j < B) continue;
				var tx = gx + i * (T + GAP), ty = top + j * (T + capH + GY);
				RL.tiles.push({ x: tx, y: ty, w: T, h: T });
				RL.caps.push({ x: tx, w: T, y: ty + T + 3 + fC.getAscent() });
			}
			L.rows.push(RL);
		}
		L.width = 2 * PAD + best.across * bandW + (best.across - 1) * V.ROW_GAP;
		var deep = Math.ceil(nRows / best.across);
		L.height = 2 * PAD + deep * (labelH + bandH) + (deep - 1) * V.ROW_GAP;
		g.dispose();
		return L;
	},

	/* The window's layout with the side views and the 3D panel (spec.view3d with
	 * the sides on; Many nuclei 3D's pages): layout's own rectangles, laid
	 * out in the width the panel leaves and moved right past it. The panel
	 * (RL.v3) is a square at the left of each row's band, no taller than the
	 * band, at one of VIEW_SHARES of the picture's width: the one with the
	 * largest tile, the panel's own side counting for BLOCK of itself, as in
	 * layoutPlain.
	 */
	VIEW_SHARES: [0.4, 0.34, 0.28, 0.22],
	layout3d: function(spec, M, availW, availH, zoom, per) {
		var V = BenchView;
		var OVGAP = 2 * V.GAP, M6 = V.M;
		var L = null, side = 0, worth = -1, r, k;
		for (var v = 0; v < this.VIEW_SHARES.length; v++) {
			var D3 = Math.max(160, Math.floor(this.VIEW_SHARES[v] * availW));
			var Lv = this.layout(spec, M, availW - D3 - OVGAP, availH, 0, zoom, true, per);
			var sv = D3;
			for (r = 0; r < Lv.rows.length; r++) sv = Math.min(sv, Lv.rows[r].band.h - 2 * M6);
			var wv = Lv.T + this.BLOCK * sv;
			if (wv <= worth) continue;
			L = Lv;
			side = sv;
			worth = wv;
		}
		var dx = side + OVGAP;
		var mv = function(q) { if (q != null) q.x += dx; };
		for (r = 0; r < L.rows.length; r++) {
			var RL = L.rows[r];
			RL.v3 = { x: RL.band.x + M6, y: RL.band.y + M6, w: side, h: side };
			mv(RL.judge);
			for (k = 0; k < RL.tiles.length; k++) { mv(RL.tiles[k]); mv(RL.caps[k]); }
			for (k = 0; k < RL.strips.length; k++) { mv(RL.strips[k]); mv(RL.stripCaps[k]); }
			RL.band.w += dx;
			L.width = Math.max(L.width, RL.band.x + RL.band.w + V.PAD);
		}
		L.v3 = true;
		return L;
	},

	// A review picture's usable area on screen, stripH taken off it
	area: function(spec, stripH, screen) {
		var a = (screen != null) ? screen : Packages.java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
		var top = (screen == null && spec.y != null) ? spec.y : a.y;
		return { w: Math.floor(a.width * 0.98) - 16, h: a.y + a.height - top - 40 - stripH - 8 };
	},

	// What is under x, y of the window's picture: {kind: "row", r} on a row's
	// tiles and side views when there are marks, or null
	hit: function(spec, M, L, S, x, y) {
		var V = BenchView;
		for (var r = 0; r < L.rows.length; r++) {
			var RL = L.rows[r], R = M.rows[r];
			if (R == null) continue;
			if (spec.marks === true && V.inside(RL.judge, x, y)) return { kind: "row", r: r };
		}
		return null;
	},

	// A click on row r of the page shown: a page not marked takes the marks,
	// every row at Refine; on the marked page row r steps alone
	nextMark: function(S, r) {
		if (S.markPage != S.page) {
			S.markPage = S.page;
			for (var k = 0; k < S.marks.length; k++) S.marks[k] = 1;
			return;
		}
		S.marks[r] = (S.marks[r] % 3) + 1;
	},

	flip: function(spec, S, d) {
		var p = S.page + d;
		if (p < 0 || p >= spec.pages.length) return false;
		S.page = p;
		return true;
	},

	// What a click does, on a row or on a whole selection ({kind: "ov", r, x, y}
	// in the cell's pixels); true when the picture changed
	apply: function(spec, M, L, S, h) {
		if (h == null) return false;
		if (h.kind == "ov") {
			S.lens[h.r] = [h.x, h.y];
			return true;
		}
		if (h.kind == "row") {
			this.nextMark(S, h.r);
			return true;
		}
		return false;
	},

	/* The arrays compose reads, w x h with a pixel of border all round: base
	 * the grey level (-1 off the picture), region 0/1, mask the label (0
	 * none), excl 0/1; null where not drawn.
	 */
	view: function(w, h, reg, mask, excl) {
		var n = w * h;
		return { w: w, h: h, base: new Int16Array(n), region: reg ? new Uint8Array(n) : null,
			mask: mask ? new Int32Array(n) : null, excl: excl ? new Uint8Array(n) : null, lab: false, cut: -1 };
	},

	// Rectangle q of one plane: bp its picture, mp its mask (labels when lab),
	// ep its exclude plane. The outline is the same on every plane, so its
	// view is cut once per rectangle (outlineView)
	rectView: function(R, bp, mp, ep, q, hide, lab) {
		var W = R.w, H = R.h, pw = q.w + 2, ph = q.h + 2;
		if (hide) { mp = null; ep = null; }
		var P = this.view(pw, ph, false, mp != null, ep != null);
		P.region = hide ? null : this.outlineView(R, q, -1, 0);
		P.lab = mp != null && lab;
		var base = P.base, mask = P.mask, excl = P.excl;
		var xa = Math.max(0, q.x - 1), xb = Math.min(W, q.x + q.w + 1);
		for (var j = 0; j < ph; j++) {
			var y = q.y - 1 + j, o = j * pw - (q.x - 1);
			if (y < 0 || y >= H || xa >= xb) {
				for (var t = 0; t < pw; t++) base[j * pw + t] = -1;
				continue;
			}
			for (var x0 = q.x - 1; x0 < xa; x0++) base[o + x0] = -1;
			for (var x1 = xb; x1 < q.x + q.w + 1; x1++) base[o + x1] = -1;
			var row = y * W;
			for (var x = xa; x < xb; x++) base[o + x] = bp[row + x] & 0xFF;
			if (mask != null) { for (x = xa; x < xb; x++) mask[o + x] = mp[row + x] & 0xFFFF; }
			if (excl != null) { for (x = xa; x < xb; x++) { if (ep[row + x] != 0) excl[o + x] = 1; } }
		}
		return P;
	},

	// The outline's view of rectangle q (axis -1), or of a side view through
	// q (axis 0 or 1, nP planes, the same on every one), cut once and kept on
	// the row
	outlineView: function(R, q, axis, nP) {
		if (R.region == null) return null;
		var key = q.x + "|" + q.y + "|" + q.w + "|" + q.h + "|" + nP;
		// One kept per kind, by axis: a rectangle, an XZ and a YZ
		if (R.outlines == null) R.outlines = {};
		var hit = R.outlines[axis];
		if (hit != null && hit.key == key) return hit.a;
		var W = R.w, H = R.h, rp = R.region, a, j, t, x, y;
		if (axis < 0) {
			var pw = q.w + 2, ph = q.h + 2;
			a = new Uint8Array(pw * ph);
			for (j = 0; j < ph; j++) {
				y = q.y - 1 + j;
				if (y < 0 || y >= H) continue;
				for (t = 0; t < pw; t++) {
					x = q.x - 1 + t;
					if (x >= 0 && x < W && rp[y * W + x] != 0) a[j * pw + t] = 1;
				}
			}
		} else {
			var cx = Math.max(0, Math.min(W - 1, q.x + Math.floor(q.w / 2)));
			var cy = Math.max(0, Math.min(H - 1, q.y + Math.floor(q.h / 2)));
			var sw = ((axis == 0) ? q.w : q.h) + 2;
			var line = new Uint8Array(sw);
			for (t = 0; t < sw; t++) {
				x = (axis == 0) ? q.x - 1 + t : cx;
				y = (axis == 0) ? cy : q.y - 1 + t;
				if (x >= 0 && y >= 0 && x < W && y < H && rp[y * W + x] != 0) line[t] = 1;
			}
			a = new Uint8Array(sw * (nP + 2));
			for (j = 0; j < nP + 2; j++) {
				for (t = 0; t < sw; t++) a[j * sw + t] = line[t];
			}
		}
		R.outlines[axis] = { key: key, a: a };
		return a;
	},

	// A side view through lens q's centre: axis 0 XZ (x across, at the
	// centre's y), 1 YZ (y across, at its x); every plane of the range from the
	// top down, the end planes repeated into the border, so the range's ends
	// draw no edge
	sideView: function(R, ms, q, axis, hide) {
		var W = R.w, H = R.h, planes = R.strip, nP = planes.length;
		var cx = Math.max(0, Math.min(W - 1, q.x + Math.floor(q.w / 2)));
		var cy = Math.max(0, Math.min(H - 1, q.y + Math.floor(q.h / 2)));
		var len = (axis == 0) ? q.w : q.h, pw = len + 2, ph = nP + 2;
		var useM = !hide && ms != null, useE = !hide && R.excl != null;
		var P = this.view(pw, ph, false, useM, useE);
		P.region = hide ? null : this.outlineView(R, q, axis, nP);
		P.lab = useM && ms.label;
		P.cut = (axis == 0) ? cy : cx;
		var base = P.base, mask = P.mask, excl = P.excl;
		for (var j = 0; j < ph; j++) {
			var z = planes[Math.max(0, Math.min(nP - 1, j - 1))];
			var bp = this.planeOf(R, z);
			var mp = useM ? this.planeOf(ms, z) : null;
			var ep = useE ? this.planeOf(R.excl, z) : null;
			var o = j * pw;
			for (var t = 0; t < pw; t++, o++) {
				var x = (axis == 0) ? q.x - 1 + t : cx;
				var y = (axis == 0) ? cy : q.y - 1 + t;
				if (x < 0 || y < 0 || x >= W || y >= H) { base[o] = -1; continue; }
				var i = y * W + x;
				base[o] = bp[i] & 0xFF;
				if (mask != null) mask[o] = mp[i] & 0xFFFF;
				if (excl != null && ep[i] != 0) excl[o] = 1;
			}
		}
		return P;
	},

	lut: function(gain) {
		var lut = new Int32Array(256);
		for (var lv = 0; lv < 256; lv++) lut[lv] = Math.round(255 * Math.pow(Math.min(1, lv * gain / 255), BenchView.GAMMA));
		return lut;
	},

	// Whether a 4-neighbour of view pixel i is outside array a
	near: function(a, i, W) {
		return a[i - 1] == 0 || a[i + 1] == 0 || a[i - W] == 0 || a[i + W] == 0;
	},

	// Whether a 4-neighbour of view pixel i holds a lower non-zero label than
	// lv: a split, drawn on the higher label's side only
	split: function(mp, i, W, lv) {
		var b = mp[i - 1];
		if (b != 0 && b < lv) return true;
		b = mp[i + 1];
		if (b != 0 && b < lv) return true;
		b = mp[i - W];
		if (b != 0 && b < lv) return true;
		b = mp[i + W];
		return b != 0 && b < lv;
	},

	/* View P's inside as an ow x oh picture, as BenchView.compose draws a
	 * tile. Each output pixel covers a block of view pixels and takes, in
	 * order: cyan where the exclude region's edge runs through it, yellow
	 * where two labels meet, magenta where the mask holds any of it, yellow
	 * where the outline's edge runs through it, else the brightest of it,
	 * grey, times gain, through the gamma; VOID off the picture. A one-pixel
	 * block is on an edge when it is inside and a neighbour is not. hide draws
	 * the signal alone.
	 */
	compose: function(P, ow, oh, gain, hide) {
		var V = BenchView;
		var BI = Packages.java.awt.image.BufferedImage;
		ow = Math.max(1, ow | 0);
		oh = Math.max(1, oh | 0);
		var W = P.w, sw = P.w - 2, sh = P.h - 2;
		var out = V.ints(ow * oh);
		var bp = P.base;
		var rp = hide ? null : P.region, mp = hide ? null : P.mask, ep = hide ? null : P.excl;
		var lab = mp != null && P.lab;
		var lut = this.lut(gain);
		var VOID = V.VOID, MAG = V.MAGENTA, EDGE = V.EDGE, CYAN = this.CYAN;
		for (var oy = 0; oy < oh; oy++) {
			var ya = 1 + Math.floor(oy * sh / oh), yb = 1 + Math.floor((oy + 1) * sh / oh);
			if (yb <= ya) yb = ya + 1;
			for (var ox = 0; ox < ow; ox++) {
				var xa = 1 + Math.floor(ox * sw / ow), xb = 1 + Math.floor((ox + 1) * sw / ow);
				if (xb <= xa) xb = xa + 1;
				var v = -1, inR = false, outR = false, inE = false, outE = false, m = 0, le = false;
				for (var sy = ya; sy < yb; sy++) {
					var row = sy * W;
					for (var sx = xa; sx < xb; sx++) {
						var i = row + sx;
						var b = bp[i];
						if (b < 0) continue;
						if (b > v) v = b;
						if (rp != null) { if (rp[i] != 0) inR = true; else outR = true; }
						if (ep != null) { if (ep[i] != 0) inE = true; else outE = true; }
						if (mp != null) {
							var lv = mp[i];
							if (lv != 0) { if (m == 0) m = lv; else if (lv != m) le = true; }
						}
					}
				}
				var c = VOID;
				if (v >= 0) {
					if (xb - xa == 1 && yb - ya == 1) {
						var i0 = ya * W + xa;
						if (inR && this.near(rp, i0, W)) outR = true;
						if (inE && this.near(ep, i0, W)) outE = true;
						if (lab && m != 0 && this.split(mp, i0, W, m)) le = true;
					}
					if (inE && outE) c = CYAN;
					else if (lab && le) c = EDGE;
					else if (m != 0) c = MAG;
					else if (inR && outR) c = EDGE;
					else c = lut[v] * 0x010101;
				}
				out[oy * ow + ox] = c | 0;
			}
		}
		var img = new BI(ow, oh, BI.TYPE_INT_RGB);
		img.setRGB(0, 0, ow, oh, out, 0, ow);
		return img;
	},

	// The cache is good while the magnification, the brightness, Hide and
	// every lens stay as they were. A Java map, not a script object: emptied
	// and filled again with the same keys, each looked up before it is put,
	// a script object past 511 tiles served another tile's picture on
	// Nashorn. It holds script values too, side() and
	// shownPlanes()'s: put and read in the window's own engine, they come back
	// as put, on the calling thread and the event thread alike (part E)
	fresh: function(S) {
		var ctx = S.zoom + "|" + S.bright + "|" + (S.hide ? 1 : 0) + "|" + S.lens.join(";");
		if (ctx != S.ctx) {
			S.cache = new Packages.java.util.HashMap();
			S.ctx = ctx;
		}
	},

	/* Page k's tile of plane z in row r, cached: composed at the lens's own
	 * size and drawn nearest neighbour where the lens is the smaller, at the
	 * tile's size keeping every object where it is the larger (as the bench's)
	 */
	tile: function(spec, M, L, S, k, r, z) {
		this.fresh(S);
		var key = "t|" + k + "|" + r + "|" + z;
		var hit = S.cache.get(key);
		if (hit != null) return hit;
		var R = M.rows[r];
		var ms = M.masks[r][k];
		var ls = this.lensSide(spec, M, L, S.zoom, r);
		var q = BenchView.lensRect(R, S.lens[r], ls);
		var mp = (ms != null) ? this.planeOf(ms, z) : null;
		var ep = (R.excl != null) ? this.planeOf(R.excl, z) : null;
		var P = this.rectView(R, this.planeOf(R, z), mp, ep, q, S.hide, ms != null && ms.label);
		var out = Math.min(ls, L.T);
		var img = this.compose(P, out, out, this.gainOf(M, S, r), S.hide);
		S.cache.put(key, img);
		return img;
	},

	// Page k's side view of row r on axis 0 (XZ) or 1 (YZ), cached: the
	// picture, the size it is drawn at in its box, and where it cuts
	side: function(spec, M, L, S, k, r, axis) {
		this.fresh(S);
		var key = "s|" + k + "|" + r + "|" + axis;
		var hit = S.cache.get(key);
		if (hit != null) return hit;
		var R = M.rows[r];
		var ls = this.lensSide(spec, M, L, S.zoom, r);
		var q = BenchView.lensRect(R, S.lens[r], ls);
		var P = this.sideView(R, M.masks[r][k], q, axis, S.hide);
		var box = L.rows[r].strips[axis];
		var nP = R.strip.length;
		var zs = Math.min(box.w / ls, box.h / (nP * R.zScale), this.SIDE_ZOOM * L.T / ls);
		var ow = Math.max(1, Math.round(ls * zs)), oh = Math.max(1, Math.round(nP * R.zScale * zs));
		var img = this.compose(P, Math.min(ls, ow), Math.min(nP, oh), this.gainOf(M, S, r), S.hide);
		var out = { img: img, w: ow, h: oh, cut: P.cut, zoom: zs };
		S.cache.put(key, out);
		return out;
	},

	// Row r's overview, fitted, its outline drawn, at the brightness in force
	overview: function(spec, M, L, S, r) {
		var key = r + "|" + S.bright;
		if (S.ovCache[key] != null) return S.ovCache[key];
		var R = M.rows[r];
		var f = L.rows[r].ovFit;
		var P = this.rectView(R, R.proj, null, null, { x: 0, y: 0, w: R.w, h: R.h }, false, false);
		var img = this.compose(P, f.w, f.h, this.gainOf(M, S, r), false);
		S.ovCache[key] = img;
		return img;
	},

	render: function(spec, M, L, S) {
		var V = BenchView;
		var awt = Packages.java.awt;
		var BI = Packages.java.awt.image.BufferedImage;
		var RH = Packages.java.awt.RenderingHints;
		this.fresh(S);
		var img = new BI(L.width | 0, L.height | 0, BI.TYPE_INT_RGB);
		var g = img.createGraphics();
		g.setColor(new awt.Color(V.BG));
		g.fillRect(0, 0, L.width | 0, L.height | 0);
		g.setRenderingHint(RH.KEY_TEXT_ANTIALIASING, RH.VALUE_TEXT_ANTIALIAS_ON);
		g.setRenderingHint(RH.KEY_INTERPOLATION, RH.VALUE_INTERPOLATION_NEAREST_NEIGHBOR);
		if (L.headY != null) this.head(g, spec, L, S);
		for (var r = 0; r < L.rows.length; r++) this.row(g, spec, M, L, S, r);
		g.dispose();
		return img;
	},

	// A review picture's title, note, red line and page bar
	head: function(g, spec, L, S) {
		var V = BenchView;
		var awt = Packages.java.awt;
		g.setColor(new awt.Color(V.INK));
		g.setFont(V.font(true, 18));
		V.text(g, V.str(spec.title), V.PAD, L.headY);
		g.setFont(V.font(false, 14));
		V.text(g, V.str(spec.note), V.PAD, L.noteY);
		if (S.warn != "") {
			g.setColor(new awt.Color(V.RED));
			V.text(g, S.warn, V.PAD, L.warnY);
		}
		g.setColor(new awt.Color(V.INK));
		g.setFont(V.font(true, 15));
		V.text(g, this.pageText(spec, S.page), V.PAD, L.pageTextY);
		V.button(g, L.prev, "Previous", S.page > 0);
		V.button(g, L.next, "Next", S.page < spec.pages.length - 1);
		if (spec.marks === true && S.markPage >= 0 && S.markPage != S.page) {
			g.setColor(new awt.Color(V.SOFT));
			g.setFont(V.font(false, 14));
			V.text(g, this.markedText(spec, S.markPage), L.hintX, L.hintY);
		}
	},

	// One row's band on the page shown
	row: function(g, spec, M, L, S, r) {
		var V = BenchView;
		var awt = Packages.java.awt;
		var RL = L.rows[r], R = M.rows[r], k = S.page;
		var fl = V.font(true, 14);
		g.setFont(fl);
		g.setColor(new awt.Color(V.INK));
		var name = V.str(spec.rows[r].label);
		V.text(g, name, RL.labelX, RL.labelY);
		var x = RL.labelX + g.getFontMetrics(fl).stringWidth(name) + 18;
		var cnt = this.countText(spec, k, r);
		if (cnt != "") {
			g.setColor(new awt.Color(this.COUNT));
			V.text(g, cnt, x, RL.labelY);
			x += g.getFontMetrics(fl).stringWidth(cnt) + 18;
		}
		var mk = (spec.marks === true && S.markPage == k) ? S.marks[r] : 0;
		if (mk > 0) {
			var ft = V.font(true, 13);
			g.setFont(ft);
			var fm = g.getFontMetrics(ft);
			var mn = this.markName(spec, mk);
			g.setColor(new awt.Color(V.MARKS[mk]));
			g.fillRect(x | 0, (RL.labelY - fm.getAscent() - 2) | 0, (fm.stringWidth(mn) + 12) | 0, (fm.getHeight() + 3) | 0);
			g.setColor(new awt.Color(V.MARK_INK[mk]));
			V.text(g, mn, x + 6, RL.labelY);
		}
		g.setColor(new awt.Color((mk > 0) ? V.MARKS[mk] : V.FRAME));
		V.frame(g, RL.band, (mk > 0) ? 4 : 1);
		if (R == null) {
			g.setColor(new awt.Color(V.VOID));
			var none = (RL.ov != null) ? RL.ov : RL.band;
			g.fillRect(none.x | 0, none.y | 0, none.w | 0, none.h | 0);
			return;
		}
		var ls = this.lensSide(spec, M, L, S.zoom, r);
		var lq = V.lensRect(R, S.lens[r], ls);
		if (RL.ov != null) this.drawOverview(g, spec, M, L, S, r, lq, RL.ov.x + RL.ovFit.x, RL.ov.y + RL.ovFit.y);
		var tiled = {};
		g.setFont(V.font(false, 12));
		var fc = g.getFontMetrics();
		var shown = this.onShow(L, S, this.shownPlanes(spec, M, S, r, lq));
		for (var t = 0; t < shown.length; t++) {
			var q = RL.tiles[t], z = shown[t];
			tiled[z] = true;
			g.drawImage(this.tile(spec, M, L, S, k, r, z), q.x | 0, q.y | 0, q.w | 0, q.h | 0, null);
			var cap = this.planeText(R, z), p = RL.caps[t];
			g.setColor(new awt.Color(V.INK));
			V.text(g, cap, p.x + Math.floor((p.w - fc.stringWidth(cap)) / 2), p.y);
		}
		if (RL.v3 != null) {
			var q3 = RL.v3;
			var f3 = (S.v3 != null && S.v3draw === true) ? this.frame3d(spec, M, S, r, q3.w, q3.h) : null;
			if (f3 != null) g.drawImage(f3, q3.x | 0, q3.y | 0, null);
			else {
				g.setColor(new awt.Color(0x141414));
				g.fillRect(q3.x | 0, q3.y | 0, q3.w | 0, q3.h | 0);
			}
		}
		for (var a = 0; a < RL.strips.length; a++) {
			var box = RL.strips[a];
			var sv = this.side(spec, M, L, S, k, r, a);
			var bx = box.x + Math.floor((box.w - sv.w) / 2);
			g.drawImage(sv.img, bx | 0, box.y | 0, sv.w | 0, sv.h | 0, null);
			// A tick at each plane whose tile is on show
			g.setColor(new awt.Color(V.SOFT));
			var nP = R.strip.length;
			for (var zi = 0; zi < nP; zi++) {
				if (tiled[R.strip[zi]] !== true) continue;
				g.fillRect((bx - 6) | 0, (box.y + Math.floor((zi + 0.5) * sv.h / nP)) | 0, 4, 1);
			}
			var sc = ((a == 0) ? "XZ at y " : "YZ at x ") + sv.cut;
			var sp = RL.stripCaps[a];
			g.setColor(new awt.Color(V.INK));
			V.text(g, sc, sp.x + Math.floor((sp.w - fc.stringWidth(sc)) / 2), sp.y);
		}
	},

	// Row r's overview for the window's column, a picture of its own
	overRender: function(spec, M, L, S, r) {
		var f = L.rows[r].ovFit;
		var BI = Packages.java.awt.image.BufferedImage;
		var img = new BI(f.w | 0, f.h | 0, BI.TYPE_INT_RGB);
		var g = img.createGraphics();
		var lq = BenchView.lensRect(M.rows[r], S.lens[r], this.lensSide(spec, M, L, S.zoom, r));
		this.drawOverview(g, spec, M, L, S, r, lq, 0, 0);
		g.dispose();
		return img;
	},

	// The overview at ox, oy, the lens on it, and the side views' cuts across the lens
	drawOverview: function(g, spec, M, L, S, r, lq, ox, oy) {
		var V = BenchView;
		var awt = Packages.java.awt;
		var RL = L.rows[r], R = M.rows[r];
		g.drawImage(this.overview(spec, M, L, S, r), ox | 0, oy | 0, null);
		var sx = RL.ovFit.w / R.w, sy = RL.ovFit.h / R.h;
		g.setColor(new awt.Color(V.LENS));
		g.setStroke(new awt.BasicStroke(2));
		g.drawRect((ox + lq.x * sx) | 0, (oy + lq.y * sy) | 0, Math.max(2, lq.w * sx) | 0, Math.max(2, lq.h * sy) | 0);
		g.setStroke(new awt.BasicStroke(1));
		var cx = Math.max(0, Math.min(R.w - 1, lq.x + Math.floor(lq.w / 2)));
		var cy = Math.max(0, Math.min(R.h - 1, lq.y + Math.floor(lq.h / 2)));
		var x0 = ox + Math.max(0, lq.x) * sx, x1 = ox + Math.min(R.w, lq.x + lq.w) * sx;
		var y0 = oy + Math.max(0, lq.y) * sy, y1 = oy + Math.min(R.h, lq.y + lq.h) * sy;
		g.drawLine(x0 | 0, (oy + (cy + 0.5) * sy) | 0, x1 | 0, (oy + (cy + 0.5) * sy) | 0);
		g.drawLine((ox + (cx + 0.5) * sx) | 0, y0 | 0, (ox + (cx + 0.5) * sx) | 0, y1 | 0);
	},

	// The compiled renderer (Render 3D.groovy) the macro loaded, or null
	renderer3d: function() {
		var o = Packages.ij.IJ.getProperty("fluoromap.render3d.obj");
		return (o == null) ? null : o;
	},

	/* THE 3D PANEL (spec.view3d true, the renderer loaded): in each row's
	 * band, first among the tiles (layoutPlain) or left of them with the side
	 * views (layout3d), the page shown's mask drawn in 3D over the cell's signal, through the compiled renderer. It is drawn
	 * again with every redraw of the pages (another page, brightness), so each
	 * page shows its own settings, from the angle the last one was left at.
	 * Drag to turn (a turntable), scroll to zoom about the cursor, right- or
	 * Shift-drag to move, double-click to reset. The renderer draws a box
	 * around the stack with distance ticks on x, y and z, turning with the
	 * cell (Render 3D.groovy, THE BOX). Its controls in the column: Hide
	 * overlay (the signal alone), colour by object (the default,
	 * it shows where a setting joins mitochondria into one
	 * network) or by height in the cell, z squashed by spec.axial (the
	 * default) or at true spacing, Reset 3D view. A row's signal is built once
	 * per z setting and a page's scene once per page, view and z setting
	 * (0.1-0.5 s, on the event thread), and kept. Blind as the pages: nothing
	 * in it names a setting.
	 *
	 * THE NETWORK VIEW (pages with tubes, M.hasTubes):
	 * the page's objects as tubes along its centre lines, the renderer's
	 * tubes(), each tube its object's colour; an object with no centre line,
	 * or with a piece of its mask left with none, drawn as its mask. The
	 * default; the button after Hide overlay names the view it opens,
	 * Show object view while the tubes show and Show network view while the
	 * objects show, and brings a hidden overlay back. The tubes are 1.5 voxels
	 * of the skeleton's grid at the ratio in force across (the renderer's
	 * TUBE_RADIUS): round with z squashed by it, taller by it at true spacing.
	 * A page or row with no centre lines draws its objects in either view.
	 */
	state3d: function(spec, R3, M) {
		var A = (spec.axial != null && spec.axial > 0) ? spec.axial : 0;
		var tubes = M != null && M.hasTubes === true;
		return { R3: R3, A: A, colour: 1, squash: (A > 0) ? 1 : 0, overlay: true, scenes: {}, signals: {}, views: [],
			tubes: tubes, net: (tubes && spec.objectView != 1) ? 1 : 0 };
	},

	// Row r's frame, w x h: the page shown's scene over the row's signal, as
	// S.v3 says; null with no renderer state
	frame3d: function(spec, M, S, r, w, h) {
		var D = S.v3, R = M.rows[r];
		if (D == null || R == null) return null;
		if (D.views[r] == null) D.views[r] = D.R3.view();
		var zs = (D.squash == 1 && D.A > 0) ? R.zScale / D.A : R.zScale;
		var gk = r + "|" + D.squash;
		if (D.signals[gk] == null) {
			var reg = this.stackOf(spec.rows[r].region, 8);
			D.signals[gk] = D.R3.signal(R.imp, (reg != null) ? reg.imp : null, R.range[0] | 0, R.range[1] | 0, zs);
		}
		var tl = (D.net == 1 && M.tubes[r] != null) ? M.tubes[r][S.page] : null;
		var sk = r + "|" + S.page + "|" + D.squash + ((tl != null) ? "|net" : "");
		if (D.scenes[sk] === undefined) {
			var ms = (M.masks[r] != null) ? M.masks[r][S.page] : null;
			if (ms == null) D.scenes[sk] = null;
			else if (tl != null) {
				// A grid voxel's height in scene units: 1 with z squashed by the ratio, the ratio at true spacing
				var gz = (D.squash != 1 && D.A > 0) ? D.A : 1;
				D.scenes[sk] = D.R3.tubes(ms.imp, tl.s.imp, R.imp, R.range[0] | 0, R.range[1] | 0, zs, tl.z, gz);
			} else D.scenes[sk] = D.R3.scene(ms.imp, R.imp, R.range[0] | 0, R.range[1] | 0, zs);
		}
		return D.views[r].render(D.scenes[sk], D.signals[gk], w | 0, h | 0, D.colour | 0, this.gainOf(M, S, r), D.overlay === true);
	},

	// The panels over the picture: one label per row at RL.v3, live
	panels3d: function(spec, M, L, S, T, pane) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var self = this;
		var D = S.v3;
		T.p3 = { labels: [], imgs: [] };
		var paint = function(r) {
			var q = L.rows[r].v3, lbl = T.p3.labels[r];
			if (q == null || lbl == null) return;
			var img = self.frame3d(spec, M, S, r, q.w, q.h);
			if (img == null) return;
			if (T.p3.imgs[r] !== img) {
				lbl.setIcon(new sw.ImageIcon(img));
				T.p3.imgs[r] = img;
			} else lbl.repaint();
		};
		T.p3.paint = function() { for (var r = 0; r < L.rows.length; r++) paint(r); };
		var mk = function(r) {
			var q = L.rows[r].v3;
			var lbl = new sw.JLabel();
			lbl.setOpaque(true);
			lbl.setBackground(new awt.Color(0x141414));
			lbl.setBounds(q.x | 0, q.y | 0, q.w | 0, q.h | 0);
			lbl.setToolTipText("Drag to turn, scroll to zoom, right-drag to move, double-click to reset");
			var st = { mode: "", lx: 0, ly: 0 };
			var view = function() {
				if (D.views[r] == null) D.views[r] = D.R3.view();
				return D.views[r];
			};
			lbl.addMouseListener(new awt.event.MouseListener({
				mousePressed: function(e) {
					st.lx = e.getX();
					st.ly = e.getY();
					st.mode = (sw.SwingUtilities.isRightMouseButton(e) || e.isShiftDown()) ? "pan" : "turn";
				},
				mouseReleased: function(e) { st.mode = ""; },
				mouseClicked: function(e) {
					if (e.getClickCount() == 2) { view().reset(); paint(r); }
				},
				mouseEntered: function(e) {}, mouseExited: function(e) {}
			}));
			lbl.addMouseMotionListener(new awt.event.MouseMotionListener({
				mouseDragged: function(e) {
					if (st.mode == "") return;
					var dx = e.getX() - st.lx, dy = e.getY() - st.ly;
					st.lx = e.getX();
					st.ly = e.getY();
					if (st.mode == "pan") view().pan(dx, dy);
					else view().turn(dx, dy);
					paint(r);
				},
				mouseMoved: function(e) {}
			}));
			lbl.addMouseWheelListener(new awt.event.MouseWheelListener({
				mouseWheelMoved: function(e) {
					view().zoom(e.getPreciseWheelRotation(), e.getX(), e.getY(), q.w | 0, q.h | 0);
					paint(r);
				}
			}));
			pane.setLayer(lbl, 50);
			pane.add(lbl);
			return lbl;
		};
		for (var r = 0; r < L.rows.length; r++) T.p3.labels.push((L.rows[r].v3 != null) ? mk(r) : null);
	},

	answers: function(T, key, row) {
		var S = T.S, spec = T.spec;
		var out = ["button=" + key, "page=" + S.page, "row=" + row];
		var r;
		if (T.fields != null) {
			for (r = 0; r < T.fields.length; r++) out.push(T.fields[r].key + "=" + ("" + T.fields[r].box.getText()).replace(/[\r\n]/g, " "));
		}
		if (spec.marks === true) {
			out.push("markpage=" + S.markPage);
			for (r = 0; r < S.marks.length; r++) out.push("mark" + (r + 1) + "=" + this.MARK_KEYS[(S.markPage >= 0) ? S.marks[r] : 0]);
		}
		out.push("bright=" + S.bright);
		out.push("zoom=" + S.zoom);
		for (r = 0; r < S.lens.length; r++) out.push("lens" + (r + 1) + "=" + Math.round(S.lens[r][0]) + "," + Math.round(S.lens[r][1]));
		out.push("hide=" + (S.hide ? 1 : 0));
		if (S.v3 != null && S.v3.tubes === true) out.push("objectview=" + ((S.v3.net == 1) ? 0 : 1));
		return out.join("\n");
	},

	// A way on's colour: spec's fill, else the first blue, accept green, the
	// rest grey
	fillOf: function(b, j) {
		var f = BenchView.str(b.fill);
		if (f == "blue") return SmartRound.BLUE;
		if (f == "green") return SmartRound.GREEN;
		if (f == "grey") return 0;
		if (j == 0) return SmartRound.BLUE;
		if (BenchView.str(b.key) == "accept") return SmartRound.GREEN;
		return 0;
	},

	// The arrow keys and Page Up / Page Down flip, wherever the focus is in
	// the window. An Action written out in full: every method present, as
	// MeasureWindows.frame writes its listener
	keys: function(dlg, T) {
		var sw = Packages.javax.swing;
		var im = dlg.getRootPane().getInputMap(sw.JComponent.WHEN_IN_FOCUSED_WINDOW);
		var am = dlg.getRootPane().getActionMap();
		var bind = function(stroke, name, d) {
			im.put(sw.KeyStroke.getKeyStroke("" + stroke), "" + name);
			am.put("" + name, new sw.Action({
				actionPerformed: function(e) { T.flip(d); },
				getValue: function(k) { return null; },
				putValue: function(k, v) {},
				setEnabled: function(b) {},
				isEnabled: function() { return true; },
				accept: function(s) { return true; },
				addPropertyChangeListener: function(l) {},
				removePropertyChangeListener: function(l) {}
			}));
		};
		bind("LEFT", "PlaneRound.previous", -1);
		bind("PAGE_UP", "PlaneRound.previous", -1);
		bind("RIGHT", "PlaneRound.next", 1);
		bind("PAGE_DOWN", "PlaneRound.next", 1);
		T.keyNames = { LEFT: "PlaneRound.previous", PAGE_UP: "PlaneRound.previous", RIGHT: "PlaneRound.next", PAGE_DOWN: "PlaneRound.next" };
	},

	/* The window's column (FieldSide), top to bottom: the note, the warning, the
	 * page shown with Previous and Next, and where the marks are; the set of
	 * planes on show with its own two, where there is more than one; the ways on,
	 * each group under its heading with its typed fields; a rule, Hide outlines,
	 * the brightness and the magnification; a rule, the 3D panel's controls when
	 * there is one; a rule, each row's whole selection with its own buttons
	 * (RowCells); and at the foot the green way on. Sets T's components; what
	 * they do is build's.
	 */
	column: function(side, L, spec, T, S, s) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var W = MeasureWindows, R = SmartRound, V = BenchView, FV = FieldView;
		var K = side.look, D = S.v3, self = this, i, k, r;
		var font = new awt.Font("SansSerif", awt.Font.PLAIN, 13);
		var labels = (spec.labels != null) ? spec.labels : {};
		var word = function(key, d) { return (labels[key] != null) ? "" + labels[key] : d; };
		var bold = function(text, size) {
			var l = FV.label(text);
			l.setFont(V.font(true, size));
			return l;
		};
		T.buttons = {};
		T.ways = {};
		T.fields = [];
		T.rowButtons = [];
		T.over = [];
		T.overFit = [];
		if (V.str(spec.note) != "") side.add(side.words(spec.note, K.note, V.INK));
		if (S.warn != "") side.add(side.words(S.warn, 13, V.RED));

		T.pageLine = bold(" ", 14);
		side.add(T.pageLine, K.rule);
		T.buttons.previous = side.button("Previous", 0, 13, 8);
		T.buttons.following = side.button("Next", 0, 13, 8);
		side.add(side.pair([T.buttons.previous, T.buttons.following]), 5);
		T.pageMark = null;
		if (spec.marks === true) {
			T.pageMark = FV.label(" ");
			T.pageMark.setForeground(new awt.Color(V.SOFT));
			side.add(T.pageMark, 4);
		}

		// The set of planes on show, where they do not all fit at once (inSets)
		T.setLine = null;
		if (L.sets > 1) {
			T.setLine = bold(" ", 14);
			side.add(T.setLine, K.rule);
			T.buttons.lower = side.button("Previous planes", 0, 13, 8);
			T.buttons.higher = side.button("Next planes", 0, 13, 8);
			side.add(side.pair([T.buttons.lower, T.buttons.higher]), 5);
		}

		// The ways on, a run of buttons with one group under its heading and its
		// fields; the fields no button's group names come first
		var ways = (spec.buttons != null) ? spec.buttons : [];
		var fields = (spec.fields != null) ? spec.fields : [];
		var green = [], first = null, named = {};
		for (k = 0; k < ways.length; k++) named["g" + V.str(ways[k].group)] = true;
		var typed = function(wanted) {
			var rows = [];
			for (i = 0; i < fields.length; i++) {
				var f = fields[i];
				if (!wanted(V.str(f.group))) continue;
				var tf = new sw.JTextField(V.str(f.value), 4);
				tf.setFont(font);
				tf.setHorizontalAlignment(sw.SwingConstants.RIGHT);
				rows.push({ label: V.str(f.label), parts: (V.str(f.units) != "") ? [tf, FV.label(V.str(f.units))] : [tf], hint: "" });
				T.fields.push({ key: W.clean(f.key), box: tf });
			}
			side.table(rows);
		};
		typed(function(g) { return named["g" + g] !== true; });
		k = 0;
		while (k < ways.length) {
			var group = V.str(ways[k].group), rest = [];
			if (group != "") side.add(bold(group, 13), K.rule);
			typed(function(g) { return g == group; });
			for (; k < ways.length && V.str(ways[k].group) == group; k++) {
				var fill = this.fillOf(ways[k], k);
				var b = side.button(ways[k].label, fill, (fill == 0) ? 14 : 15, 8);
				T.ways[W.clean(ways[k].key)] = b;
				if (first == null) first = b;
				if (fill == R.GREEN) green.push(b);
				else rest.push(b);
			}
			for (i = 0; i < rest.length; i++) {
				// Two after the first stand side by side
				if (i == 1 && rest.length == 3) {
					side.add(side.pair([rest[1], rest[2]]), 6);
					break;
				}
				side.add(rest[i], (i == 0 && group == "") ? K.rule : 6);
			}
		}

		side.rule();
		var hide = word("hide", "Hide outlines");
		T.buttons.hide = side.add(FV.maskButton({ hideMask: hide, showMask: hide.replace(/^Hide/, "Show") }, S, function() { T.redraw(); }, K.pad));
		T.buttons.brighter = side.button(word("brighter", "Brighter"), 0, 13, 10);
		T.buttons.reset = side.button(word("reset", "Reset"), 0, 13, 10);
		T.zoom = new sw.JComboBox(R.strings(FV.zoomNames({ lens: { objectPx: spec.objectPx, unit: spec.unit } }).slice(this.firstLevel(spec))));
		T.zoom.setFont(font);
		T.zoom.setSelectedIndex((S.zoom - this.firstLevel(spec)) | 0);
		side.table([{ label: "Brightness", parts: [T.buttons.brighter, T.buttons.reset], hint: "" },
			{ label: word("zoom", FV.ZOOM_LABEL), parts: [T.zoom], hint: "" }]);

		if (D != null) {
			side.rule();
			side.add(bold("3D view", 13));
			T.buttons.hide3d = side.button(word("hide3d", "Hide overlay"), 0, 13, 8);
			W.toggle(T.buttons.hide3d, !D.overlay, K.pad);
			T.buttons.reset3d = side.button(word("reset3d", "Reset 3D view"), 0, 13, 8);
			if (D.tubes) {
				// The network view's swap, naming the view it opens (state3d)
				T.viewWords = [word("objects3d", "Show object view"), word("network3d", "Show network view")];
				T.buttons.view3d = side.button(T.viewWords[(D.net == 1) ? 0 : 1], 0, 13, 8);
				side.add(side.pair([T.buttons.hide3d, T.buttons.view3d]), 5);
				side.add(T.buttons.reset3d, 6);
			} else side.add(side.pair([T.buttons.hide3d, T.buttons.reset3d]), 5);
			T.combo3d = new sw.JComboBox(R.strings(["Color by object", "Color by height in the cell"]));
			T.combo3d.setFont(font);
			T.combo3d.setSelectedIndex((D.colour == 1) ? 0 : 1);
			side.add(T.combo3d, 6);
			T.zcombo3d = null;
			if (D.A > 0) {
				T.zcombo3d = new sw.JComboBox(R.strings(["z squashed by the blur ratio", "z at true spacing"]));
				T.zcombo3d.setFont(font);
				T.zcombo3d.setSelectedIndex((D.squash == 1) ? 0 : 1);
				side.add(T.zcombo3d, 6);
			}
			side.add(side.words("Drag to turn, scroll to zoom, right-drag to move", 12, V.SOFT), 4);
		}

		side.rule();
		var own = (spec.rowButtons != null) ? spec.rowButtons : [];
		for (r = 0; r < spec.rows.length; r++) {
			var list = [];
			for (k = 0; k < own.length; k++) list.push(side.button(own[k].label, 0, 13, 6));
			T.rowButtons.push(list);
			RowCells.row(side, T, r, spec.rows[r].label, this.sizeOf(T.M, r), s, list);
		}

		for (k = 0; k < green.length; k++) side.foot(green[k], (k == 0) ? K.rule : 6);
		T.buttons["default"] = (first != null) ? first : T.buttons.hide;
	},

	// Row r's selection as RowCells takes it, null for a row with nothing to show
	sizeOf: function(M, r) { return (M.rows[r] != null) ? M.rows[r] : null; },

	// The model is read when not handed in; screen ({x, y, width, height})
	// stands in for the screen's usable bounds (a snapshot's)
	build: function(spec, M, screen) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var W = MeasureWindows;
		var V = BenchView;
		var FV = FieldView;
		var self = this;
		if (M == null) M = this.model(spec);
		var T = W.state(spec);
		T.events.redrawn = 0;
		var dlg = W.frame(T, spec.title);
		dlg.setResizable(false);
		var bg = new awt.Color(V.BG);
		var S = this.state(spec, M);
		T.S = S;
		T.M = M;
		// The 3D panel, where the macro asked for it and loaded the renderer
		var R3 = (spec.view3d === true) ? this.renderer3d() : null;
		var has3d = R3 != null;
		if (has3d) S.v3 = this.state3d(spec, R3, M);
		var finish = function(key, row) {
			if (T.answer != null) return;
			T.answer = self.answers(T, key, row);
			T.reply.set("" + T.answer);
			T.latch.countDown();
		};

		var place = (screen == null) ? spec : { y: screen.y, usableW: Math.floor(screen.width * 0.98) - 16, usableH: screen.y + screen.height };
		var F = RowCells.beside(place, spec.rows.length, bg, function(w, h) {
			return self.inSets(M, function(n) {
				if (spec.sides === false) return self.layoutPlain(spec, M, w, h, has3d, n);
				return has3d ? self.layout3d(spec, M, w, h, S.zoom, n) : self.layout(spec, M, w, h, 0, S.zoom, true, n);
			});
		}, function(side, L, s) { self.column(side, L, spec, T, S, s); });
		var L = F.L;
		RowCells.centre(L, L.width, F.h);
		// The overviews are the column's, drawn at the size they have there
		for (var r = 0; r < L.rows.length; r++) L.rows[r].ovFit = T.overFit[r];
		T.L = L;
		this.placeLenses(spec, M, L, S);

		// The picture on the bottom layer, the 3D panels over it; a layer set
		// before the add, since add(c, n) reads n as a position
		var view = new sw.JLabel();
		var pane = new sw.JLayeredPane();
		pane.setOpaque(true);
		pane.setBackground(bg);
		pane.setPreferredSize(new awt.Dimension(L.width | 0, L.height | 0));
		view.setBounds(0, 0, L.width | 0, L.height | 0);
		pane.setLayer(view, 0);
		pane.add(view);
		T.view = view;
		if (has3d) this.panels3d(spec, M, L, S, T, pane);
		var B = T.buttons;
		var redraw = function() {
			T.events.redrawn++;
			var sets = self.setsNow(spec, M, L, S);
			view.setIcon(new sw.ImageIcon(self.render(spec, M, L, S)));
			if (T.setLine != null) {
				T.setLine.setText("Planes, set " + (S.set + 1) + " of " + sets);
				B.lower.setEnabled(S.set > 0);
				B.higher.setEnabled(S.set < sets - 1);
			}
			for (var o = 0; o < T.over.length; o++) {
				if (T.over[o] != null) T.over[o].setIcon(new sw.ImageIcon(self.overRender(spec, M, L, S, o)));
			}
			T.pageLine.setText(self.pageText(spec, S.page));
			B.previous.setEnabled(S.page > 0);
			B.following.setEnabled(S.page < spec.pages.length - 1);
			if (T.pageMark != null) T.pageMark.setText((S.markPage >= 0 && S.markPage != S.page) ? self.markedText(spec, S.markPage) : " ");
			B.brighter.setEnabled(S.bright < self.BRIGHT_MAX);
			B.reset.setEnabled(S.bright > 0);
			if (T.p3 != null) T.p3.paint();
		};
		T.redraw = redraw;
		redraw();
		if (has3d) {
			var D = S.v3;
			var fresh = function() {
				for (var vr = 0; vr < D.views.length; vr++) if (D.views[vr] != null) D.views[vr].reset();
				T.p3.paint();
			};
			var pad = F.side.look.pad;
			FV.on(B.hide3d, function() { D.overlay = !D.overlay; W.toggle(B.hide3d, !D.overlay, pad); T.p3.paint(); });
			if (B.view3d != null) {
				// The view it names, with the overlay on: pressing it and seeing nothing would read as a dead button
				FV.on(B.view3d, function() {
					D.net = 1 - D.net;
					B.view3d.setText("" + T.viewWords[(D.net == 1) ? 0 : 1]);
					if (!D.overlay) { D.overlay = true; W.toggle(B.hide3d, false, pad); }
					T.p3.paint();
				});
			}
			T.combo3d.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
				var c = (T.combo3d.getSelectedIndex() == 1) ? 0 : 1;
				if (c != D.colour) { D.colour = c; T.p3.paint(); }
			} }));
			if (T.zcombo3d != null) T.zcombo3d.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
				var q = (T.zcombo3d.getSelectedIndex() == 0) ? 1 : 0;
				if (q != D.squash) { D.squash = q; fresh(); }
			} }));
			FV.on(B.reset3d, fresh);
		}
		for (var key in T.ways) (function(key) { FV.on(T.ways[key], function() { finish(key, -1); }); })(key);
		for (var rr = 0; rr < T.rowButtons.length; rr++) {
			for (var j = 0; j < T.rowButtons[rr].length; j++) {
				(function(b, own, row) { FV.on(b, function() { finish(own, row); }); })(T.rowButtons[rr][j], W.clean(spec.rowButtons[j].key), rr);
			}
		}
		FV.on(B.brighter, function() { if (S.bright < self.BRIGHT_MAX) { S.bright++; redraw(); } });
		FV.on(B.reset, function() { if (S.bright > 0) { S.bright = 0; redraw(); } });
		var z0 = this.firstLevel(spec);
		T.zoom.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			var zi = T.zoom.getSelectedIndex();
			if (zi >= 0 && zi + z0 != S.zoom) { S.zoom = zi + z0; redraw(); }
		} }));
		T.flip = function(d) { if (self.flip(spec, S, d)) redraw(); };
		FV.on(B.previous, function() { T.flip(-1); });
		FV.on(B.following, function() { T.flip(1); });
		if (T.setLine != null) {
			FV.on(B.lower, function() { if (S.set > 0) { S.set--; redraw(); } });
			FV.on(B.higher, function() { S.set++; redraw(); });
		}
		T.click = function(x, y) { if (self.apply(spec, M, L, S, self.hit(spec, M, L, S, x, y))) redraw(); };
		T.overClick = function(r, x, y) {
			var p = RowCells.at(T, r, M.rows[r], x, y);
			if (p != null && self.apply(spec, M, L, S, { kind: "ov", r: r, x: p[0], y: p[1] })) redraw();
		};
		RowCells.listen(T, function() { return true; });
		this.keys(dlg, T);

		// The picture acts on release over what the press went down on
		var keyAt = function(e) {
			var h = self.hit(spec, M, L, S, e.getX(), e.getY());
			return (h == null) ? "" : h.kind + h.r;
		};
		view.addMouseListener(new awt.event.MouseListener({
			mousePressed: function(e) { S.pressedOn = keyAt(e); },
			mouseReleased: function(e) {
				var k = keyAt(e), was = S.pressedOn;
				S.pressedOn = null;
				if (k != "" && k == was) T.click(e.getX(), e.getY());
			},
			mouseClicked: function(e) {}, mouseEntered: function(e) {}, mouseExited: function(e) {}
		}));
		var hand = awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR);
		var plain = awt.Cursor.getDefaultCursor();
		view.addMouseMotionListener(new awt.event.MouseMotionListener({
			mouseMoved: function(e) { view.setCursor((keyAt(e) != "") ? hand : plain); },
			mouseDragged: function(e) {}
		}));

		T.root = RowCells.root(T, bg, F.side, pane, F.h);
		dlg.getRootPane().setDefaultButton(B["default"]);
		dlg.setContentPane(T.root);
		dlg.pack();
		return T;
	},

	show: function(spec) {
		if (("" + spec.scripted) != "") return "" + spec.scripted;
		if (Packages.java.awt.GraphicsEnvironment.isHeadless()) return "HEADLESS";
		var M = this.model(spec);
		return SmartRound.run(spec, function(s) { return PlaneRound.build(s, M, null); }, "default");
	},

	layoutAll: function(c) {
		c.doLayout();
		var kids = c.getComponents();
		for (var i = 0; i < kids.length; i++) {
			if (kids[i] instanceof Packages.java.awt.Container) this.layoutAll(kids[i]);
		}
	},

	// Page k as the window draws it on a screen whose usable bounds are
	// screen: the window's content, controls and picture, built and never shown;
	// the picture alone where there is no screen to build on, or for a review
	// picture (spec.review), which has no buttons to press
	picture: function(spec, M, k, screen) {
		var BI = Packages.java.awt.image.BufferedImage;
		if (Packages.java.awt.GraphicsEnvironment.isHeadless() || spec.review === true) {
			var S = this.state(spec, M);
			if (k >= 0 && k < spec.pages.length) S.page = k;
			var room = this.area(spec, 60, screen);
			var L = this.layout(spec, M, room.w, room.h, 0, S.zoom);
			this.placeLenses(spec, M, L, S);
			return this.render(spec, M, L, S);
		}
		var T = this.build(spec, M, screen);
		if (k >= 0 && k < spec.pages.length) T.S.page = k;
		T.redraw();
		var root = T.root;
		var d = root.getPreferredSize();
		root.setSize(d);
		this.layoutAll(root);
		var img = new BI(d.width | 0, d.height | 0, BI.TYPE_INT_RGB);
		var g = img.createGraphics();
		root.printAll(g);
		g.dispose();
		T.dialog.dispose();
		return img;
	},

	snapshot: function(spec, k, path, w, h) {
		try {
			var M = this.model(spec);
			var screen = { x: 0, y: 0, width: w | 0, height: Math.max(200, (h | 0) - this.TASKBAR) };
			var img = this.picture(spec, M, Math.round(k), screen);
			var f = new Packages.java.io.File("" + path);
			var dir = f.getParentFile();
			if (dir != null) {
				dir.mkdirs();
				if (!dir.isDirectory()) return "ERROR|no folder " + dir.getPath();
			}
			Packages.javax.imageio.ImageIO.write(img, "png", f);
			return "OK|" + img.getWidth() + "x" + img.getHeight();
		} catch (e) {
			return "ERROR|" + ("" + e).replace(/[\r\n]/g, " ");
		}
	}
};
