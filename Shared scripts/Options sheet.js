// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// FluoroMAP's options sheet, and the step list it becomes (a table with a
// button/dropdown on the left and
// a descriptor of what it does on the right, so the big decisions are one
// screen instead of separate windows and yes/no questions).
//
// Loaded from the root the main menu passes and evaluated through
// eval("script") with one call appended, as every script-built window is. Two
// modes:
//
//   OptionsSheet.show(spec)   THE SHEET. Puts the window up, waits on it, and
//                             returns the answer as text (below). A row per
//                             option: its control on the left, what it does on
//                             the right; buttons under them.
//   OptionsSheet.choice(spec) A CHOICE OF WAYS ON, asked before a sheet: large
//                             buttons side by side, a line under each (its
//                             spec is at choiceBuild)
//   OptionsSheet.steps(spec)  THE STEP LIST. Puts a list of steps up and
//                             returns at once; the macro then reports each
//                             step's state with call() alone - no eval per
//                             update - and the list follows. It
//                             closes itself when the macro that opened it is
//                             done, however it ended.
//   OptionsSheet.stepsClose(why)  closes a step list from a later eval
//
// THE SCRIPT COLLECTS, THE MACRO DECIDES (guidelines, Operator windows). It
// holds no FluoroMAP knowledge: every label, every sentence and every rule
// about which row depends on which comes in the spec. A row button answers the
// window with every value as it stands, and the macro does the work and shows
// the sheet again with what changed.
//
// THE SPEC for show(), one JavaScript object literal:
//   title      the window's title, and the heading in it
//   heading    optional: false leaves the heading out (Setup's Experiment
//              settings)
//   note       lines under the heading, "\n" between them; "" for none
//   banner     one amber line over the rows, for something the operator
//              should know before answering; "" for none
//   refuse     a red line under the note, for a sheet shown again after the
//              macro refused an answer; "" for none
//   rows       [ row, ... ], each an object with
//     key        the answer's name for the row (letters and digits)
//     kind       button | choice | check | number | locked | info | section |
//                option | buttons | ticks | pairs
//                (buttons: a choice drawn as a row of buttons, one chosen,
//                in place of a dropdown. Across both
//                columns, the head and sentence over the row; a press
//                chooses, pale blue with a blue edge, and answers nothing.
//                Answered as key=<index>, as a choice is)
//                (section: head alone, a heading across both columns over
//                the rows after it, with no control, no sentence and no
//                answer, unless whole says its heading ticks its rows)
//                (ticks: a readout with several boxes (a measurement's
//                Total, In mask and Outside mask). Across both
//                columns: the boxes in columns of TICK_W px on the left,
//                one column per box, each box in the same place down the
//                sheet, then the head and sentence beside them. Only a box
//                ticks: a click on the words does nothing, as three boxes
//                would make it a guess, unless whole says the words tick
//                the row. Answered as key=<1 or 0 per box,
//                joined by ","> in box order, as a buttons row of several
//                is)
//                (pairs: a list the operator adds to and takes from (a
//                measurement routine's ratios). A
//                row per pair, its boxes in the ticks rows' columns, then
//                words[0], a dropdown, words[1], a dropdown and a minus
//                button that takes it away; under them a plus button that
//                adds one. The window grows and shrinks with the list, and
//                scrolls once it is taller than the screen. Across both
//                columns, its text over the list and no head: a section
//                over it names it, whose tickHeads show while there is a
//                pair. Answered as key=<id>/<id>:<1 or 0 per box, joined by
//                ",">, a pair each, joined by ";", "" for none. A checking
//                button is refused, in red, while a pair is unfinished)
//                (option: one of the sheet's ways on, picked rather than
//                pressed. A card across both columns,
//                a radio mark, head and sentence; a click anywhere on it
//                picks it, blue, and answers nothing. One pick per sheet,
//                answered as pick=<key> with whichever button is pressed;
//                a greyed option cannot be picked, and a pick that becomes
//                greyed is dropped)
//     head       the row's name, bold, on the right
//     text       the sentence under it
//     texts      choice or buttons: one sentence per item, in item order;
//                check: two, off then on. An empty one, or none, falls back
//                to text
//     label      button: the button's text
//     label2, key2  button: a second button on the row, answering
//                button=row:<key2>, beside the first when both fit the
//                control column and under it when not; greyed with its row
//                (one row per thing: a folder's Change... and Clear)
//     whole      ticks: true makes a click on the head or sentence tick
//                every live box of the row, or untick them all when every
//                live box is ticked already, with the hand over the words
//                (cp_measure's families, so a section is one click).
//                Nothing on a greyed row or one with
//                no live box. Without it the words take no click.
//                section: true makes a click on the heading tick every live
//                box of the ticks rows under it, up to the next section, that
//                are not greyed, or untick them all when every one is ticked
//                already, with the hand over the heading and the section's
//                text as a sentence under its head; nothing, and the
//                sentence grey, when those rows have no box to tick
//                (cp_measure's Intensity and Shape)
//     ok         button or info: true once what it stands for is done (a
//                darkfield folder measured), which a row that needs it reads
//     alert      a red line under the sentence, for what the row lacks (Setup's
//                pixel size on an uncalibrated image); "" for none. Not shown
//                while greyed. It refuses nothing: required does
//     items      choice: the dropdown's items; buttons: the buttons' text
//     index      choice: the item it opens on; 0 by convention means "not
//                chosen" when the row is required; buttons: the one chosen,
//                -1 for none (answered as key=-1; its sentence is text)
//     multi      buttons: true makes the row a choice of several (a
//                measurement routine's channels): a press turns its button on
//                or off, any number on, none to start unless on says so.
//                Answered as key=<1 or 0 per button, joined by ","> in item
//                order; satisfied while one is on; required refuses a
//                checking button while none is; its sentence is text. A
//                greyed button is turned off
//     on         buttons with multi: per button, true (or 1) for on as it opens
//     subs       buttons: a second, quieter line per button; "" for none
//     rgb        buttons: a color dot per button, one number each; -1 for none
//     itemNeeds  buttons: per button, what it needs, as needs reads it; ""
//                always live. A greyed button cannot be chosen, and a choice
//                greyed later moves to the first live button
//     image      buttons: an ImagePlus ID; choosing button k shows channel
//                slots[k] of it (0, or no image, shows nothing)
//     slots      buttons: that channel per button
//     value      check: true or false; number: the text it opens on
//     units      number: a dropdown of units right of the field, answered as
//                <key>Unit=<index>; one unit is a word there, with nothing
//                to choose and no answer; none without
//     unit       number: the unit it opens on, an index into units
//     digits     number: true takes a whole number, 0 or above: a point, a
//                sign or a letter typed or pasted is taken straight back out,
//                for a setting the run would round (a median's radius)
//     checkText  check: the word beside the box, "On" when absent (Setup's
//                Metadata agreement check says "Scan")
//     across     check: true draws the row across both columns, the box
//                right beside its head with no word of its own, and a click
//                on the head or the sentence ticks it too (the box next to what
//                it turns on, in a sheet whose other
//                rows are across, a measurement routine's). Answered as a
//                check is
//     indent     true sets the row in by INDENT px, under the row it belongs
//                to: a setting that needs the one above it, so it reads as
//                that one's child and not only as greyed (a measurement
//                routine's field background, under the readouts
//                it changes, and every such row). A two-column row
//                sets its control and its words in, each column keeping its
//                width; a check across or a buttons row sets the whole row
//                in. Under ticks rows (one anywhere above it) it is set in to
//                their words instead, an across check's box under their
//                heads. Not for a section, option or ticks row. Nothing else
//                differs
//     values     ticks: per box, true (or 1) for ticked as it opens; one box
//                per value
//     live       ticks: per box, false (or 0) for a box that does not apply
//                (the mask boxes of a run with no mask): greyed, unticked
//                whatever values says, it cannot be ticked and it answers 0.
//                Without it, or past its end, a box is live
//     pairs: items are what each dropdown offers, live the boxes that apply
//                (as a ticks row's), values the boxes a new pair opens with,
//                and also
//       pairs    [ { a, b, values }, ... ] the list as it opens, a and b ids
//                (one no item has is not chosen yet)
//       ids      per item, what the answer calls it; its place without
//       words    the word before each dropdown, ["Divide", "by"]
//       none     what a dropdown says before it is chosen, "Choose..." without
//       addText, dropText   the plus and minus buttons' tooltips
//       pickText, sameText, twiceText, boxText   the red line for a pair with
//                a dropdown not chosen, with the same item twice, listed
//                twice, or with no box ticked
//       within, at, withinText   the key of a buttons row of several, the
//                button there each item stands for, and the red line for a
//                pair whose first item's button is off, %s in it the item
//     tickHeads  section: a heading per box column, ["Total", "In mask",
//                "Outside mask"], each centred over its column on the
//                heading's line, wrapping to a second line when it must; the
//                section's own head then starts over the rows' words. A
//                heading whose column has no live box in the ticks rows under
//                the section is greyed. None without
//     needs     the key of another row this one needs; until that row is
//                satisfied (a button or info row ok, a check ticked, a choice
//                past its first item, a number not empty, a locked or buttons
//                row always, an option picked, a ticks row with a live box
//                ticked, a pairs row with one in any pair) this row is greyed
//                and its sentence is
//                needsText. Keys joined by "|" need any one of them, and
//                "output=1" needs the buttons or choice row output on its
//                item 1, the items counted from 0. A greyed
//                ticks row greys every box, keeping and answering them as
//                they were, as a greyed check does
//     use        option: what the way on is for, in a column of its own to
//                the right of the sentence; "" for none
//     useHead    section: a header over that column, once, on the heading's
//                right ("For"); "" for none
//     needsText  the sentence while it is greyed
//     required   choice: a button with check set is refused, in red, while the
//                row is live and still on its first item; buttons: while it
//                is live with none chosen; button: while it is live and not ok
//     requiredText  the red line for that; "Choose <head> first." without one
//   pick       the option row's key picked to start with; "" or none, none
//   pickText   the red line for a checking button pressed with option rows
//              and none picked; "Choose one first." without one
//   buttons    [ { label, check }, ... ] under the rows; the first is filled
//              blue and on Enter. check: true refuses while a required row is
//              unanswered, or while option rows have none picked. A plain
//              string is a button with check false
//   x, y       where the window goes; centered a third of the way down without
//   middle     optional: true centres it on the usable screen, across and
//              down, in place of a third of the way down (the measurement
//              routines' mask window); x and y win over it
//   above      a screen y: centered across, its bottom 8 px above it (on the
//              picture the macro shows under it); x and y win over it
//   scripted   "" for the operator; anything else is returned as it stands
//              and no window is built (a harness answers for the operator)
//
// THE ANSWER, lines joined by "\n", read by the macro with GetStoredParameter:
//   <key>=<value>  for every choice and buttons row (the item's index; with
//                  multi, a 1 or 0 per button joined by ","), check
//                  (1 or 0), ticks row (a 1 or 0 per box joined by ",", in
//                  box order, 0 for a box not live: r3=1,0,1), pairs row
//                  (ratios=1/2:1,0,0;3/2:1,1,1), number (the
//                  text as typed, line breaks dropped) and locked row (1)
//   <key>Unit=<i>  for a number row with two units or more, the unit chosen
//   pick=<key>     with option rows: the one picked, "" for none
//   button=<label> the button pressed; button=row:<key> for a row's button
// CLOSED alone when the window was closed; HEADLESS with no screen.
//
// THE SPEC for steps():
//   title      the window's title, and the heading in it
//   rows       [ "label", ... ], the steps in order
//   states     [ "waiting" | "hidden", ... ], each row's first state; without,
//              every row waiting
//   x, y       where it goes; without, just right of the ImageJ toolbar at the
//              top of the screen, or the bottom left with no room there
//   period     the poll in ms; 150 without
//   scripted   anything but "" builds nothing and returns "SCRIPTED"
// The macro reports a step by setting the system property
// "fluoromap.steps.row<k>" (k from 0) to "<state>|<detail>":
//   old = call("java.lang.System.setProperty", "fluoromap.steps.row2", "running|45%");
// State is waiting, running, review (the operator's turn), done, skipped or
// hidden; detail is a short note ("45%", "12 of 340 flagged"), "" for none. A
// hidden row is not drawn: a step the operator did not choose, or one this run
// turns out not to need, has no line, and posting it any
// other state brings it in. The window keeps its top edge as rows come and
// go, so it grows downward from beside the toolbar (its bottom edge, growing
// up, where it fell back to the bottom left). Each row
// has its own property, so a step that starts and ends between two polls still
// shows where it ended. The list comes to the front whenever a step's state
// changes - a step starting or ending, not its detail - while an ImageJ window
// is active (stepsRaise), but not as a row is hidden. It never takes the keyboard focus
// (setFocusableWindowState(false)), and it closes itself within one poll of the
// macro that opened it being done - a normal end, exit(), an abort or an error
// (rulebook, Running a macro from a script host).
//
// A FRAME, NOT A DIALOG OWNED BY IMAGEJ, like every script-built window here
// (guidelines, Script-built windows are frames), drawn in Setup's materials:
// End of run.js's palette and button. ES5 for both engines (rulebook, Which
// JavaScript engine answers): var only, Packages.* names, object-literal
// adapters, Color(int), Java collections for anything held between calls, and
// every drawString coordinate an int32 (x | 0), since Nashorn refuses a call
// that mixes an int with a double where drawString has int and float overloads.

var OptionsSheet = {
	BG: 0xF0F0F0,
	CARD: 0xFFFFFF,
	INK: 0x1A1A1A,
	SOFT: 0x505050,
	MUTED: 0x8A8A8A,
	FRAME: 0xC4C4C4,
	EDGE: 0xA8A8A8,
	GREY: 0xE4E4E4,
	BLUE: 0x0067C0,
	RED: 0xC42B1C,
	GREEN: 0x107C10,
	AMBER: 0x9D5D00,

	// The control column and the sentence column, in pixels
	CONTROL_W: 200,
	TEXT_W: 430,
	// How far an indented row (indent) sits in
	INDENT: 28,
	// A ticks row's box columns: each this wide, wide enough for "In mask" on
	// one line and "Outside mask" on two, and the gap before the words
	TICK_W: 60,
	TICK_GAP: 8,
	// A picked option's card
	PICKED: 0xE5F1FB,

	// The held step list, in ImageJ's object store
	STEPS_KEY: "FluoroMAP.steps",
	// What the macro posts for step k: ROW_PROP + k
	ROW_PROP: "fluoromap.steps.row",
	PERIOD: 150,
	// The step list's gap from the toolbar's right edge, in px
	STEPS_GAP: 4,
	STATES: ["waiting", "running", "review", "done", "skipped", "hidden"],

	str: function(v) { return (v == null) ? "" : ("" + v); },
	escape: function(s) {
		return ("" + s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
	},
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

	// ================= the model: pure, runs in any shell =================

	// The spec read into plain values, every field defaulted, so the rules below
	// never meet an undefined
	model: function(spec) {
		var M = { title: this.str(spec.title), note: this.str(spec.note),
			heading: spec.heading !== false, banner: this.str(spec.banner),
			refuse: this.str(spec.refuse), rows: [], buttons: [],
			pick: this.str(spec.pick), pickText: this.str(spec.pickText) };
		var rows = spec.rows ? spec.rows : [];
		for (var i = 0; i < rows.length; i++) {
			var s = rows[i];
			var r = {
				key: this.str(s.key), kind: this.str(s.kind), head: this.str(s.head),
				label: this.str(s.label), text: this.str(s.text), texts: [], items: [],
				index: 0, value: false, ok: s.ok === true,
				needs: this.str(s.needs), needsText: this.str(s.needsText), use: this.str(s.use), useHead: this.str(s.useHead),
				required: s.required === true, requiredText: this.str(s.requiredText),
				label2: this.str(s.label2), key2: this.str(s.key2), checkText: this.str(s.checkText),
				alert: this.str(s.alert)
			};
			var k;
			if (s.texts) { for (k = 0; k < s.texts.length; k++) r.texts.push(this.str(s.texts[k])); }
			if (s.items) { for (k = 0; k < s.items.length; k++) r.items.push(this.str(s.items[k])); }
			if (r.kind == "choice" || r.kind == "buttons") {
				var ix = parseInt(s.index, 10);
				// A buttons row may open with none chosen; a choice always has one
				var none = (r.kind == "buttons" && ix == -1);
				if (!none && (isNaN(ix) || ix < 0 || ix >= r.items.length)) ix = 0;
				r.index = ix;
			}
			// A buttons row of several: each button on or off, index unused
			r.multi = (r.kind == "buttons" && s.multi === true);
			if (r.multi) {
				r.index = -1;
				r.on = [];
				for (k = 0; k < r.items.length; k++) {
					var o = (s.on && k < s.on.length) ? s.on[k] : false;
					r.on.push(o === true || o == 1);
				}
			}
			// A buttons row's per-button fields, one per item, defaulted
			if (r.kind == "buttons") {
				r.subs = []; r.rgb = []; r.itemNeeds = []; r.slots = [];
				for (k = 0; k < r.items.length; k++) {
					r.subs.push((s.subs && k < s.subs.length) ? this.str(s.subs[k]) : "");
					var dot = (s.rgb && k < s.rgb.length) ? parseInt(s.rgb[k], 10) : -1;
					r.rgb.push(isNaN(dot) ? -1 : dot);
					r.itemNeeds.push((s.itemNeeds && k < s.itemNeeds.length) ? this.str(s.itemNeeds[k]) : "");
					var sl = (s.slots && k < s.slots.length) ? parseInt(s.slots[k], 10) : 0;
					r.slots.push(isNaN(sl) ? 0 : sl);
				}
				var im = parseInt(s.image, 10);
				r.image = isNaN(im) ? 0 : im;
			}
			if (r.kind == "check") r.value = s.value === true;
			r.across = (r.kind == "check" && s.across === true);
			r.indent = (s.indent === true && r.kind != "section" && r.kind != "option" && r.kind != "ticks");
			// A ticks row: a box per value, each live unless live says not; a
			// box not live is off whatever it opened on
			if (r.kind == "ticks") {
				r.values = [];
				r.live = [];
				var nv = s.values ? s.values.length : 0;
				for (k = 0; k < nv; k++) {
					var lv = (s.live && k < s.live.length) ? s.live[k] : true;
					r.live.push(lv === true || lv == 1);
					var tv = s.values[k];
					r.values.push(r.live[k] && (tv === true || tv == 1));
				}
			}
			if (r.kind == "pairs") this.pairsModel(r, s);
			r.whole = ((r.kind == "ticks" || r.kind == "section") && s.whole === true);
			// A section's headings over the ticks rows' box columns
			if (r.kind == "section") {
				r.tickHeads = [];
				if (s.tickHeads) { for (k = 0; k < s.tickHeads.length; k++) r.tickHeads.push(this.str(s.tickHeads[k])); }
			}
			if (r.kind == "number") {
				r.value = this.str(s.value);
				r.units = [];
				if (s.units) { for (k = 0; k < s.units.length; k++) r.units.push(this.str(s.units[k])); }
				var ui = parseInt(s.unit, 10);
				r.unit = (isNaN(ui) || ui < 0 || ui >= r.units.length) ? 0 : ui;
				r.digits = (s.digits === true);
			}
			M.rows.push(r);
		}
		var bs = spec.buttons ? spec.buttons : [];
		for (var b = 0; b < bs.length; b++) {
			var x = bs[b];
			if (typeof x == "string" || x instanceof String) M.buttons.push({ label: "" + x, check: false });
			else M.buttons.push({ label: this.str(x.label), check: x.check === true });
		}
		this.keepPick(M);
		this.keepItems(M);
		return M;
	},

	// A pairs row's own fields, defaulted. A pair is { a, b, values }: a and b
	// each an item's place, -1 for one not chosen, and a box per live entry
	pairsModel: function(r, s) {
		var k;
		r.ids = []; r.at = []; r.live = []; r.open = []; r.pairs = [];
		for (k = 0; k < r.items.length; k++) {
			r.ids.push((s.ids && k < s.ids.length) ? this.str(s.ids[k]) : ("" + k));
			var at = (s.at && k < s.at.length) ? parseInt(s.at[k], 10) : k;
			r.at.push(isNaN(at) ? -1 : at);
		}
		var n = s.live ? s.live.length : 1;
		for (k = 0; k < n; k++) r.live.push(!s.live || s.live[k] === true || s.live[k] == 1);
		r.open = this.pairBoxes(r, s.values);
		var ps = s.pairs ? s.pairs : [];
		for (k = 0; k < ps.length; k++) {
			r.pairs.push({ a: this.pairItem(r, ps[k].a), b: this.pairItem(r, ps[k].b), values: this.pairBoxes(r, ps[k].values) });
		}
		r.words = [this.str(s.words ? s.words[0] : ""), this.str(s.words ? s.words[1] : "")];
		r.none = this.str(s.none) != "" ? this.str(s.none) : "Choose...";
		r.addText = this.str(s.addText);
		r.dropText = this.str(s.dropText);
		r.pickText = this.str(s.pickText) != "" ? this.str(s.pickText) : "Choose both, or remove the row.";
		r.sameText = this.str(s.sameText) != "" ? this.str(s.sameText) : "Choose two different ones, or remove the row.";
		r.twiceText = this.str(s.twiceText) != "" ? this.str(s.twiceText) : "The same row is listed twice. Remove one.";
		r.boxText = this.str(s.boxText) != "" ? this.str(s.boxText) : "Tick a box, or remove the row.";
		r.within = this.str(s.within);
		r.withinText = this.str(s.withinText) != "" ? this.str(s.withinText) : "Choose %s first.";
	},

	// The place of the item called id, -1 for none
	pairItem: function(r, id) {
		for (var k = 0; k < r.ids.length; k++) if (r.ids[k] == this.str(id)) return k;
		return -1;
	},

	// A box per entry of a pairs row, from values: one not live is off
	pairBoxes: function(r, values) {
		var out = [];
		for (var k = 0; k < r.live.length; k++) {
			var v = (values && k < values.length) ? values[k] : false;
			out.push(r.live[k] && (v === true || v == 1));
		}
		return out;
	},

	// Whether row i is a live pairs row, with pair p in it when p is given
	pairLive: function(M, i, p) {
		if (i < 0 || i >= M.rows.length || M.rows[i].kind != "pairs") return false;
		if (p != null && (p < 0 || p >= M.rows[i].pairs.length)) return false;
		return this.enabled(M, i);
	},

	// A pair added to the end of pairs row i, nothing chosen in it, its boxes
	// as a new pair opens; false, and nothing changed, when the row is greyed
	pairAdd: function(M, i) {
		if (!this.pairLive(M, i, null)) return false;
		var r = M.rows[i];
		r.pairs.push({ a: -1, b: -1, values: r.open.slice(0) });
		return true;
	},

	// Pair p taken out of row i, the others left as they are
	pairDrop: function(M, i, p) {
		if (!this.pairLive(M, i, p)) return false;
		M.rows[i].pairs.splice(p, 1);
		return true;
	},

	// Side "a" or "b" of pair p set to item k, -1 for none
	pairPick: function(M, i, p, side, k) {
		if (!this.pairLive(M, i, p)) return false;
		if (k < -1 || k >= M.rows[i].items.length) return false;
		M.rows[i].pairs[p][side] = k;
		return true;
	},

	// Box k of pair p set to on; a box not live refuses it
	pairTick: function(M, i, p, k, on) {
		if (!this.pairLive(M, i, p)) return false;
		var r = M.rows[i];
		if (k < 0 || k >= r.live.length || !r.live[k]) return false;
		r.pairs[p].values[k] = (on === true);
		return true;
	},

	// How many live boxes of a pair are ticked
	pairCount: function(r, pair) {
		var n = 0;
		for (var k = 0; k < r.live.length; k++) if (r.live[k] && pair.values[k]) n++;
		return n;
	},

	// "" when every pair of row i is finished; otherwise the red line for the
	// first that is not
	pairsWhy: function(M, i) {
		var r = M.rows[i];
		var other = (r.within != "") ? this.find(M, r.within) : -1;
		for (var p = 0; p < r.pairs.length; p++) {
			var q = r.pairs[p];
			if (q.a < 0 || q.b < 0) return r.pickText;
			if (q.a == q.b) return r.sameText;
			for (var o = 0; o < p; o++) {
				if (r.pairs[o].a == q.a && r.pairs[o].b == q.b) return r.twiceText;
			}
			if (this.pairCount(r, q) == 0) return r.boxText;
			if (other >= 0 && M.rows[other].multi && M.rows[other].on[r.at[q.a]] !== true) {
				return r.withinText.split("%s").join(r.items[q.a]);
			}
		}
		return "";
	},

	// The list as the answer gives it, "1/2:1,0,0;3/2:1,1,1"
	pairsText: function(r) {
		var out = [];
		for (var p = 0; p < r.pairs.length; p++) {
			var q = r.pairs[p];
			var bs = [];
			for (var k = 0; k < r.live.length; k++) bs.push((r.live[k] && q.values[k]) ? "1" : "0");
			out.push((q.a < 0 ? "" : r.ids[q.a]) + "/" + (q.b < 0 ? "" : r.ids[q.b]) + ":" + bs.join(","));
		}
		return out.join(";");
	},

	// Whether button k of buttons row i can be chosen
	itemLive: function(M, i, k) {
		return this.needsMet(M, M.rows[i].itemNeeds[k]);
	},

	// Every buttons row's choice moved to its first live button when its own
	// is greyed; left where it is when none is live, or none is chosen
	keepItems: function(M) {
		for (var i = 0; i < M.rows.length; i++) {
			var r = M.rows[i];
			if (r.kind != "buttons") continue;
			// A row of several: a greyed button is turned off, the rest kept
			if (r.multi) {
				for (var g = 0; g < r.items.length; g++) {
					if (r.on[g] && !this.itemLive(M, i, g)) r.on[g] = false;
				}
				continue;
			}
			if (r.index < 0) continue;
			if (r.index < r.items.length && this.itemLive(M, i, r.index)) continue;
			for (var k = 0; k < r.items.length; k++) {
				if (this.itemLive(M, i, k)) { r.index = k; break; }
			}
		}
	},

	// Button k of buttons row i chosen; false, and nothing changed, when the
	// row or the button is greyed
	chooseItem: function(M, i, k) {
		if (i < 0 || i >= M.rows.length) return false;
		var r = M.rows[i];
		if (r.kind != "buttons" || k < 0 || k >= r.items.length) return false;
		if (!this.enabled(M, i) || !this.itemLive(M, i, k)) return false;
		if (r.multi) {
			r.on[k] = !r.on[k];
			return true;
		}
		r.index = k;
		return true;
	},

	// How many buttons of a row of several are on
	onCount: function(r) {
		var n = 0;
		for (var k = 0; k < r.on.length; k++) if (r.on[k]) n++;
		return n;
	},

	// How many live boxes of a ticks row are ticked
	tickCount: function(r) {
		var n = 0;
		for (var k = 0; k < r.values.length; k++) if (r.live[k] && r.values[k]) n++;
		return n;
	},

	// Box k of ticks row i set to on; false, and nothing changed, when the
	// row is greyed or the box is not live
	setTick: function(M, i, k, on) {
		if (i < 0 || i >= M.rows.length) return false;
		var r = M.rows[i];
		if (r.kind != "ticks" || k < 0 || k >= r.values.length) return false;
		if (!this.enabled(M, i) || !r.live[k]) return false;
		r.values[k] = (on === true);
		return true;
	},

	// How many boxes of a ticks row are live
	liveCount: function(r) {
		var n = 0;
		for (var k = 0; k < r.live.length; k++) if (r.live[k]) n++;
		return n;
	},

	// A whole ticks row i (whole) at a click on its words: every live box
	// ticked, or every one unticked when all are ticked already; false, and
	// nothing changed, when the row is not whole, is greyed or has no live box
	tickWhole: function(M, i) {
		if (i < 0 || i >= M.rows.length) return false;
		var r = M.rows[i];
		if (r.kind != "ticks" || !r.whole) return false;
		if (!this.enabled(M, i)) return false;
		var n = this.liveCount(r);
		if (n == 0) return false;
		var on = this.tickCount(r) < n;
		for (var k = 0; k < r.values.length; k++) if (r.live[k]) r.values[k] = on;
		return true;
	},

	// The ticks rows under section row i: every one after it up to the next
	// section
	sectionRows: function(M, i) {
		var out = [];
		for (var j = i + 1; j < M.rows.length && M.rows[j].kind != "section"; j++) {
			if (M.rows[j].kind == "ticks") out.push(j);
		}
		return out;
	},

	// What a whole section's heading reaches: the ticks rows under it that are
	// not greyed, and of their live boxes how many there are and how many are
	// ticked, { rows, boxes, ticked }
	sectionReach: function(M, i) {
		var rows = [], n = 0, on = 0;
		var all = this.sectionRows(M, i);
		for (var q = 0; q < all.length; q++) {
			if (!this.enabled(M, all[q])) continue;
			rows.push(all[q]);
			var r = M.rows[all[q]];
			for (var k = 0; k < r.values.length; k++) {
				if (!r.live[k]) continue;
				n++;
				if (r.values[k]) on++;
			}
		}
		return { rows: rows, boxes: n, ticked: on };
	},

	// A whole section i at a click on its heading: every live box of the ticks
	// rows it reaches ticked, or every one unticked when all are ticked
	// already; false, and nothing changed, when the row is not a whole
	// section or reaches no box
	sectionWhole: function(M, i) {
		if (i < 0 || i >= M.rows.length) return false;
		var sec = M.rows[i];
		if (sec.kind != "section" || !sec.whole) return false;
		var reach = this.sectionReach(M, i);
		if (reach.boxes == 0) return false;
		var on = reach.ticked < reach.boxes;
		for (var q = 0; q < reach.rows.length; q++) {
			var r = M.rows[reach.rows[q]];
			for (var k = 0; k < r.values.length; k++) if (r.live[k]) r.values[k] = on;
		}
		return true;
	},

	// The width of a ticks row's boxes and the gap before its words: where
	// its words, and the section head over them, start
	ticksW: function(n) { return n * this.TICK_W + this.TICK_GAP; },

	// How far row i is set in: none unless indent; under ticks rows, to their
	// words, so an across check's box sits under their heads; INDENT
	// otherwise
	indentOf: function(M, i) {
		if (!M.rows[i].indent) return 0;
		for (var j = i - 1; j >= 0; j--) {
			if (M.rows[j].kind == "ticks") return this.ticksW(M.rows[j].values.length);
		}
		return this.INDENT;
	},

	// Whether the sheet has option rows, so answers pick=
	hasOptions: function(M) {
		for (var i = 0; i < M.rows.length; i++) {
			if (M.rows[i].kind == "option") return true;
		}
		return false;
	},

	// The pick dropped when it names no live option row
	keepPick: function(M) {
		if (M.pick == "") return;
		var i = this.find(M, M.pick);
		if (i < 0 || M.rows[i].kind != "option" || !this.enabled(M, i)) M.pick = "";
	},

	// Option row i picked; false, and nothing changed, when it is greyed
	pickRow: function(M, i) {
		if (i < 0 || i >= M.rows.length) return false;
		if (M.rows[i].kind != "option" || !this.enabled(M, i)) return false;
		M.pick = M.rows[i].key;
		return true;
	},

	find: function(M, key) {
		for (var i = 0; i < M.rows.length; i++) {
			if (M.rows[i].key == key) return i;
		}
		return -1;
	},

	// Whether the row named key lets a row that needs it act. An unknown key
	// never does: a misspelt dependency shows as a greyed row, not a live one
	satisfied: function(M, key) {
		// "output=1": the buttons or choice row output while its item 1 is chosen
		var eq = key.indexOf("=");
		if (eq > 0) {
			var j = this.find(M, key.substring(0, eq));
			if (j < 0 || (M.rows[j].kind != "buttons" && M.rows[j].kind != "choice")) return false;
			return !M.rows[j].multi && M.rows[j].index == parseInt(key.substring(eq + 1), 10);
		}
		var i = this.find(M, key);
		if (i < 0) return false;
		var r = M.rows[i];
		if (r.kind == "button" || r.kind == "info") return r.ok;
		if (r.kind == "check") return r.value === true;
		if (r.kind == "choice") return r.index > 0;
		if (r.kind == "number") return this.str(r.value).replace(/\s+/g, "") != "";
		if (r.kind == "locked") return true;
		if (r.kind == "option") return M.pick == r.key;
		// A row of several while one is on; otherwise always one chosen
		if (r.kind == "buttons" && r.multi) return this.onCount(r) > 0;
		if (r.kind == "buttons") return r.items.length > 0;
		// A ticks row while one of its live boxes is ticked
		if (r.kind == "ticks") return this.tickCount(r) > 0;
		// A pairs row while a live box of any pair is ticked
		if (r.kind == "pairs") {
			for (var p = 0; p < r.pairs.length; p++) if (this.pairCount(r, r.pairs[p]) > 0) return true;
		}
		return false;
	},

	// Whether a row's needs are met: "" always; "a|b" when any of the keys is
	// satisfied, so a row can serve several picked options
	needsMet: function(M, needs) {
		if (needs == "") return true;
		var keys = needs.split("|");
		for (var k = 0; k < keys.length; k++) {
			if (this.satisfied(M, keys[k])) return true;
		}
		return false;
	},

	enabled: function(M, i) {
		var r = M.rows[i];
		if (r.kind == "locked" || r.kind == "info") return false;
		return this.needsMet(M, r.needs);
	},

	// The sentence on the right, as the row stands
	describe: function(M, i) {
		var r = M.rows[i];
		if (r.needs != "") {
			if (!this.needsMet(M, r.needs) && r.needsText != "") return r.needsText;
		}
		if (r.kind == "choice" || r.kind == "buttons") {
			if (r.index >= 0 && r.index < r.texts.length && r.texts[r.index] != "") return r.texts[r.index];
		}
		if (r.kind == "check" && r.texts.length == 2) {
			var t = r.texts[r.value ? 1 : 0];
			if (t != "") return t;
		}
		return r.text;
	},

	// "" when button b may answer; otherwise the red line
	refusal: function(M, b) {
		if (b < 0 || b >= M.buttons.length) return "";
		if (!M.buttons[b].check) return "";
		if (this.hasOptions(M) && M.pick == "") return M.pickText != "" ? M.pickText : "Choose one first.";
		for (var i = 0; i < M.rows.length; i++) {
			var r = M.rows[i];
			if (r.kind == "pairs" && this.enabled(M, i)) {
				var why = this.pairsWhy(M, i);
				if (why != "") return why;
			}
			if (!r.required) continue;
			if (r.kind != "choice" && r.kind != "buttons" && r.kind != "button") continue;
			if (!this.enabled(M, i)) continue;
			if (r.kind == "choice" && r.index > 0) continue;
			if (r.kind == "buttons" && r.multi) {
				if (this.onCount(r) > 0) continue;
			} else if (r.kind == "buttons" && r.index >= 0) continue;
			if (r.kind == "button" && r.ok) continue;
			if (r.requiredText != "") return r.requiredText;
			return (r.kind == "button" ? "Set " : "Choose ") + r.head + " first.";
		}
		return "";
	},

	clean: function(v) { return this.str(v).replace(/[\r\n]+/g, " "); },

	// The answer text for a press: what the macro reads back
	answer: function(M, pressed) {
		var out = [];
		for (var i = 0; i < M.rows.length; i++) {
			var r = M.rows[i];
			if (r.key == "") continue;
			if (r.kind == "buttons" && r.multi) {
				var ons = [];
				for (var k = 0; k < r.on.length; k++) ons.push(r.on[k] ? "1" : "0");
				out.push(r.key + "=" + ons.join(","));
			}
			else if (r.kind == "choice" || r.kind == "buttons") out.push(r.key + "=" + r.index);
			// A ticks row: a 1 or 0 per box, a box not live always 0
			if (r.kind == "ticks") {
				var ts = [];
				for (var t = 0; t < r.values.length; t++) ts.push((r.live[t] && r.values[t]) ? "1" : "0");
				out.push(r.key + "=" + ts.join(","));
			}
			if (r.kind == "pairs") out.push(r.key + "=" + this.pairsText(r));
			if (r.kind == "check") out.push(r.key + "=" + (r.value ? 1 : 0));
			if (r.kind == "number") {
				out.push(r.key + "=" + this.clean(r.value));
				if (r.units.length > 1) out.push(r.key + "Unit=" + r.unit);
			}
			if (r.kind == "locked") out.push(r.key + "=1");
		}
		if (this.hasOptions(M)) out.push("pick=" + M.pick);
		out.push("button=" + pressed);
		return out.join("\n");
	},

	// ================= the sheet =================

	label: function(text, font, color) {
		var l = new Packages.javax.swing.JLabel(text == "" ? " " : text);
		l.setFont(font);
		l.setForeground(new Packages.java.awt.Color(color));
		l.setAlignmentX(0);
		return l;
	},

	// A fixed-width sentence: the table form, since a div's width wraps the
	// text but still asks for a wider layout (rulebook, A script-host window)
	// w the table's width, TEXT_W without. alert, when given, a bold red line
	// under the sentence (the row's alert)
	sentence: function(head, text, greyed, w, alert) {
		var html = "<html><table width=" + ((w > 0) ? w : this.TEXT_W) + " cellpadding=0 cellspacing=0><tr><td>"
			+ "<b>" + this.escape(head) + "</b>";
		if (text != "") html = html + "<br>" + this.escape(text).replace(/\n/g, "<br>");
		if (this.str(alert) != "") {
			var red = "000000" + this.RED.toString(16);
			html = html + "<br><font color=#" + red.substring(red.length - 6) + "><b>"
				+ this.escape(alert).replace(/\n/g, "<br>") + "</b></font>";
		}
		html = html + "</td></tr></table></html>";
		var l = this.label(html, this.face(Packages.java.awt.Font.PLAIN, 13), greyed ? this.MUTED : this.INK);
		return l;
	},

	button: function(label, filled) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var b = new sw.JButton("" + label);
		b.setUI(new sw.plaf.basic.BasicButtonUI());
		b.setFont(this.face(awt.Font.BOLD, 14));
		b.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(filled ? this.BLUE : this.EDGE), 1),
			sw.BorderFactory.createEmptyBorder(9, 16, 9, 16)));
		b.setOpaque(true);
		b.setFocusPainted(false);
		b.setCursor(awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR));
		this.paintButton(b, filled, true);
		return b;
	},

	// A greyed button is drawn grey and refuses its press in the listener, never
	// setEnabled(false), whose look the platform decides (guidelines, The main menu)
	paintButton: function(b, filled, live) {
		var awt = Packages.java.awt;
		if (!live) {
			b.setBackground(new awt.Color(this.GREY));
			b.setForeground(new awt.Color(this.MUTED));
			return;
		}
		b.setBackground(new awt.Color(filled ? this.BLUE : this.GREY));
		b.setForeground(new awt.Color(filled ? 0xFFFFFF : this.INK));
	},

	// Everything but showing it, so a test drives the same objects
	build: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var self = this;
		var M = this.model(spec);
		var T = { M: M, answer: null, cells: [], controls: [], buttons: [], cards: [], uses: [], items: [], imps: [], seconds: [],
			ticks: [], tickHeads: [], wholeHeads: [], lists: [],
			reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
			latch: new Packages.java.util.concurrent.CountDownLatch(1) };

		var f = new sw.JFrame(M.title);
		var ijFrame = Packages.ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) f.setIconImage(ijFrame.getIconImage());
		}
		f.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		T.frame = f;
		var bg = new awt.Color(this.BG);
		var root = new sw.JPanel();
		root.setLayout(new sw.BoxLayout(root, sw.BoxLayout.Y_AXIS));
		root.setBackground(bg);
		root.setBorder(sw.BorderFactory.createEmptyBorder(18, 20, 18, 20));

		var above = false;
		if (M.heading) {
			root.add(this.label(M.title, this.face(awt.Font.BOLD, 18), this.INK));
			above = true;
		}
		if (M.note != "") {
			if (above) root.add(sw.Box.createVerticalStrut(8));
			var nl = M.note.replace(/\r/g, "").split("\n");
			for (var n = 0; n < nl.length; n++) root.add(this.label(nl[n], this.face(awt.Font.PLAIN, 14), this.INK));
			above = true;
		}
		// The banner: one amber line, only when the macro has something to say
		if (M.banner != "") {
			if (above) root.add(sw.Box.createVerticalStrut(8));
			T.banner = this.label(M.banner, this.face(awt.Font.BOLD, 13), this.AMBER);
			root.add(T.banner);
			above = true;
		}
		if (above) root.add(sw.Box.createVerticalStrut(6));
		T.red = this.label(M.refuse == "" ? " " : M.refuse, this.face(awt.Font.BOLD, 13), this.RED);
		root.add(T.red);
		root.add(sw.Box.createVerticalStrut(8));

		// The rows: a white card, a control and a sentence each
		var card = new sw.JPanel(new awt.GridBagLayout());
		card.setBackground(new awt.Color(this.CARD));
		card.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(this.FRAME), 1),
			sw.BorderFactory.createEmptyBorder(6, 12, 6, 12)));
		card.setAlignmentX(0);
		for (var i = 0; i < M.rows.length; i++) {
			if (M.rows[i].kind == "section") {
				T.controls.push(null);
				T.cells.push(null);
				var heads = (M.rows[i].tickHeads.length > 0) ? this.tickHeadStrip(T, i) : null;
				var sec = this.heading(M.rows[i].head, M.rows[i].useHead, heads);
				if (M.rows[i].whole) this.wholeHeading(T, i, sec, heads != null ? M.rows[i].tickHeads.length : 0);
				card.add(sec, this.across(i, i == 0 ? 6 : 20, 2));
				continue;
			}
			if (M.rows[i].kind == "ticks") {
				var tr = this.tickRow(T, i);
				T.controls.push(tr.strip);
				T.cells.push(tr.cell);
				card.add(tr.panel, this.across(i, 8, 8));
				continue;
			}
			if (M.rows[i].kind == "pairs") {
				var pp = this.pairsPanel(T, i);
				T.controls.push(pp.add);
				T.cells.push(pp.cell);
				card.add(pp.panel, this.across(i, 8, 8));
				continue;
			}
			if (M.rows[i].kind == "option") {
				var oc = this.optionCard(T, i);
				T.controls.push(oc.radio);
				T.cells.push(oc.cell);
				T.cards[i] = oc.panel;
				card.add(oc.panel, this.across(i, 4, 4));
				continue;
			}
			if (M.rows[i].kind == "buttons") {
				var br = this.buttonRow(T, i);
				T.controls.push(br.strip);
				T.cells.push(br.cell);
				var bg2 = this.across(i, 8, 8);
				if (M.rows[i].indent) bg2.insets = new Packages.java.awt.Insets(8, this.indentOf(M, i), 8, 0);
				card.add(br.panel, bg2);
				continue;
			}
			if (M.rows[i].across) {
				var ca = this.checkAcross(T, i);
				T.controls.push(ca.box);
				T.cells.push(ca.cell);
				var cg = this.across(i, 8, 8);
				if (M.rows[i].indent) cg.insets = new Packages.java.awt.Insets(8, this.indentOf(M, i), 8, 0);
				card.add(ca.panel, cg);
				continue;
			}
			var c = this.control(T, i);
			T.controls.push(c);
			// An indented row (indent): its control and its words each set in,
			// the control's room that much less, so the columns keep their place
			var ind = this.indentOf(M, i);
			var room = this.CONTROL_W - ind;
			var gl = new awt.GridBagConstraints();
			gl.gridx = 0; gl.gridy = i;
			gl.anchor = awt.GridBagConstraints.NORTHWEST;
			gl.insets = new awt.Insets(8, ind, 8, 16);
			var holder = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
			holder.setOpaque(false);
			var holdH = (c == null) ? 1 : c.getPreferredSize().height;
			if (c != null) holder.add(c);
			// A button row's second button (label2, answering row:<key2>): beside
			// the first when both fit the column, under it when they do not
			var c2 = this.second(T, i);
			T.seconds[i] = c2;
			if (c2 != null) {
				var both = c.getPreferredSize().width + 8 + c2.getPreferredSize().width;
				if (both <= room) {
					holder.add(sw.Box.createHorizontalStrut(8));
				} else {
					holder.setLayout(new sw.BoxLayout(holder, sw.BoxLayout.Y_AXIS));
					c.setAlignmentX(0);
					c2.setAlignmentX(0);
					holder.add(sw.Box.createVerticalStrut(6));
					holdH = holdH + 6 + c2.getPreferredSize().height;
				}
				holder.add(c2);
			}
			// Set in, a control wider than its room keeps its width, so it is
			// never cut off: the column then widens by what it lacks
			var holdW = this.CONTROL_W;
			if (ind > 0) {
				holdW = room;
				if (c != null && c.getPreferredSize().width > holdW) holdW = c.getPreferredSize().width;
			}
			holder.setPreferredSize(new awt.Dimension(holdW, holdH));
			card.add(holder, gl);
			var gr = new awt.GridBagConstraints();
			gr.gridx = 1; gr.gridy = i;
			gr.anchor = awt.GridBagConstraints.NORTHWEST;
			gr.insets = new awt.Insets(8, ind, 8, 0);
			var cell = new sw.JPanel(new awt.BorderLayout());
			cell.setOpaque(false);
			card.add(cell, gr);
			T.cells.push(cell);
		}
		// An empty third column takes any width the note gives the card, so the
		// rows keep to its left edge instead of floating in the middle
		var spare = new awt.GridBagConstraints();
		spare.gridx = 2; spare.gridy = 0; spare.weightx = 1;
		var gap = new sw.JPanel();
		gap.setOpaque(false);
		gap.setPreferredSize(new awt.Dimension(0, 0));
		card.add(gap, spare);
		root.add(card);
		// Kept for fitHeight, which scrolls the rows of a sheet taller than the screen
		T.card = card;
		T.root = root;
		root.add(sw.Box.createVerticalStrut(16));

		var row = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
		row.setBackground(bg);
		row.setAlignmentX(0);
		for (var b = 0; b < M.buttons.length; b++) {
			var bt = this.button(M.buttons[b].label, b == 0);
			this.onPress(T, bt, b);
			if (b > 0) row.add(sw.Box.createHorizontalStrut(12));
			row.add(bt);
			T.buttons.push(bt);
		}
		root.add(row);
		if (T.buttons.length > 0) f.getRootPane().setDefaultButton(T.buttons[0]);

		var none = function(e) {};
		f.addWindowListener(new awt.event.WindowListener({
			windowClosing: function(e) { self.finish(T, "CLOSED"); },
			windowOpened: none, windowClosed: none, windowIconified: none,
			windowDeiconified: none, windowActivated: none, windowDeactivated: none
		}));
		f.setContentPane(root);
		this.refresh(T);
		f.pack();
		return T;
	},

	// A section's heading: blue and bold over a rule, more room above it
	// than a row has unless it opens the card. useHead, when given, heads the
	// option cards' use column below, once, its text where the column's starts
	// (the card's 12 px edge and padding on the right). heads, when given, is
	// the ticks rows' column headings (tickHeadStrip), on the left, so the
	// section's own head starts over the rows' words, every word sitting on
	// the rule
	heading: function(text, useHead, heads) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var h = new sw.JPanel(new awt.BorderLayout());
		h.setOpaque(false);
		h.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createMatteBorder(0, 0, 1, 0, new awt.Color(this.FRAME)),
			sw.BorderFactory.createEmptyBorder(0, 0, 4, 0)));
		var hl = this.label(text, this.face(awt.Font.BOLD, 15), this.BLUE);
		h.add(hl, awt.BorderLayout.CENTER);
		if (heads != null) {
			hl.setVerticalAlignment(sw.SwingConstants.BOTTOM);
			h.add(heads, awt.BorderLayout.WEST);
		}
		if (this.str(useHead) != "") {
			var u = this.label(this.str(useHead), this.face(awt.Font.BOLD, 13), this.SOFT);
			u.setVerticalAlignment(sw.SwingConstants.BOTTOM);
			u.setBorder(sw.BorderFactory.createEmptyBorder(0, 0, 0, 12));
			u.setPreferredSize(new awt.Dimension(this.USE_W + 12, u.getPreferredSize().height));
			h.add(u, awt.BorderLayout.EAST);
		}
		return h;
	},

	// A whole section's heading (whole): its head with the section's text as a
	// sentence under it, the two one panel taking the click, which ticks the
	// rows under it (sectionWhole) and answers nothing. Its hand and the
	// sentence's grey are set by refresh (paintWholeHead)
	wholeHeading: function(T, i, sec, nHeads) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var self = this;
		var hl = sec.getComponent(0);
		sec.remove(hl);
		var col = new sw.JPanel(new awt.BorderLayout(0, 2));
		col.setOpaque(false);
		col.add(hl, awt.BorderLayout.NORTH);
		var w = this.acrossTextW() - (nHeads > 0 ? this.ticksW(nHeads) : 0);
		var html = "<html><table width=" + w + " cellpadding=0 cellspacing=0><tr><td>"
			+ this.escape(T.M.rows[i].text).replace(/\n/g, "<br>") + "</td></tr></table></html>";
		var line = this.label(html, this.face(awt.Font.PLAIN, 13), this.SOFT);
		col.add(line, awt.BorderLayout.SOUTH);
		sec.add(col, awt.BorderLayout.CENTER);
		var none = function(e) {};
		col.addMouseListener(new awt.event.MouseListener({
			mousePressed: function(e) {
				if (T.answer != null) return;
				if (self.sectionWhole(T.M, i)) self.refresh(T);
			},
			mouseClicked: none, mouseReleased: none, mouseEntered: none, mouseExited: none
		}));
		T.wholeHeads[i] = { panel: col, line: line };
	},

	// A whole section's heading as the model stands: the hand and the
	// sentence in its own colour while it reaches a box, no hand and the
	// sentence grey when not
	paintWholeHead: function(T, i) {
		var awt = Packages.java.awt;
		var h = T.wholeHeads[i];
		var any = this.sectionReach(T.M, i).boxes > 0;
		h.panel.setCursor(any ? awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR) : awt.Cursor.getDefaultCursor());
		h.line.setForeground(new awt.Color(any ? this.SOFT : this.MUTED));
	},

	// Where a section's heading or an option's card goes in the card: row i,
	// both columns, top and bottom pixels of room
	across: function(i, top, bottom) {
		var awt = Packages.java.awt;
		var gs = new awt.GridBagConstraints();
		gs.gridx = 0; gs.gridy = i; gs.gridwidth = 2;
		gs.anchor = awt.GridBagConstraints.NORTHWEST;
		gs.fill = awt.GridBagConstraints.HORIZONTAL;
		gs.insets = new awt.Insets(top, 0, bottom, 0);
		return gs;
	},

	// The width of an option's use column, and of the sentence beside it: the
	// two columns less the radio mark, the card's padding and any use column
	// (its width, its 1 px rule, 12 px inside it and the card's 10 px gap),
	// so every card is one width
	USE_W: 220,
	optionTextW: function(hasUse) { return this.CONTROL_W + 16 + this.TEXT_W - 64 - (hasUse ? this.USE_W + 23 : 0); },

	// An option's use column: what it is for, quieter than its sentence,
	// behind a rule; the section's useHead heads the column once
	useLabel: function(text, greyed) {
		var html = "<html><table width=" + this.USE_W + " cellpadding=0 cellspacing=0><tr><td>"
			+ this.escape(text) + "</td></tr></table></html>";
		return this.label(html, this.face(Packages.java.awt.Font.PLAIN, 13), greyed ? this.MUTED : this.SOFT);
	},

	// An option row's card: a radio mark, then its head and sentence (filled
	// by refresh). A press anywhere on it picks it; a greyed one does nothing.
	// The mark takes no focus, so Enter stays on the first button
	optionCard: function(T, i) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var self = this;
		var p = new sw.JPanel(new awt.BorderLayout(10, 0));
		p.setOpaque(true);
		var rb = new sw.JRadioButton();
		rb.setOpaque(false);
		rb.setFocusable(false);
		var west = new sw.JPanel(new awt.BorderLayout());
		west.setOpaque(false);
		west.add(rb, awt.BorderLayout.NORTH);
		p.add(west, awt.BorderLayout.WEST);
		var cell = new sw.JPanel(new awt.BorderLayout());
		cell.setOpaque(false);
		p.add(cell, awt.BorderLayout.CENTER);
		if (T.M.rows[i].use != "") {
			var use = new sw.JPanel(new awt.BorderLayout());
			use.setOpaque(false);
			use.setBorder(sw.BorderFactory.createCompoundBorder(
				sw.BorderFactory.createMatteBorder(0, 1, 0, 0, new awt.Color(this.FRAME)),
				sw.BorderFactory.createEmptyBorder(0, 12, 0, 0)));
			p.add(use, awt.BorderLayout.EAST);
			T.uses[i] = use;
		}
		var pick = function() {
			if (self.pickRow(T.M, i)) T.red.setText(" ");
			self.refresh(T);
		};
		var none = function(e) {};
		p.addMouseListener(new awt.event.MouseListener({
			mousePressed: function(e) { pick(); },
			mouseClicked: none, mouseReleased: none, mouseEntered: none, mouseExited: none
		}));
		rb.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) { pick(); } }));
		return { panel: p, radio: rb, cell: cell };
	},

	// An option's card as the model stands: picked blue with a heavier edge,
	// otherwise white; the padding takes up the edge so nothing moves
	paintOption: function(T, i, live) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var p = T.cards[i];
		var picked = T.M.pick == T.M.rows[i].key;
		p.setBackground(new awt.Color(picked ? this.PICKED : this.CARD));
		var t = picked ? 2 : 1;
		p.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(picked ? this.BLUE : this.FRAME), t),
			sw.BorderFactory.createEmptyBorder(10 - t, 12 - t, 10 - t, 12 - t)));
		p.setCursor(live ? awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR) : awt.Cursor.getDefaultCursor());
		T.controls[i].setSelected(picked);
		T.controls[i].setEnabled(live);
	},

	// A buttons row: across both columns, its head and sentence (filled by
	// refresh) over a strip of buttons all one width, kept to the left. A press
	// chooses and answers nothing; a greyed row or button refuses it in the
	// listener, as a greyed row button does. Choosing a button with a slot shows
	// that channel of the row's image
	buttonRow: function(T, i) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var self = this;
		var r = T.M.rows[i];
		var p = new sw.JPanel(new awt.BorderLayout(0, 8));
		p.setOpaque(false);
		var cell = new sw.JPanel(new awt.BorderLayout());
		cell.setOpaque(false);
		p.add(cell, awt.BorderLayout.NORTH);
		var grid = new sw.JPanel(new awt.GridLayout(1, Math.max(1, r.items.length), 8, 0));
		grid.setOpaque(false);
		var strip = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
		strip.setOpaque(false);
		strip.add(grid);
		p.add(strip, awt.BorderLayout.CENTER);
		T.imps[i] = (r.image != 0) ? Packages.ij.WindowManager.getImage(r.image) : null;
		T.shown = 0;
		var items = [];
		var press = function(k) {
			return new awt.event.ActionListener({ actionPerformed: function(e) {
				if (T.answer != null) return;
				if (!self.chooseItem(T.M, i, k)) return;
				var imp = T.imps[i];
				var slot = r.slots[k];
				if (imp != null && slot > 0 && slot <= imp.getNChannels()) {
					imp.setC(slot);
					imp.updateAndDraw();
					T.shown++;
				}
				self.refresh(T);
			} });
		};
		for (var k = 0; k < r.items.length; k++) {
			var b = new sw.JButton(" ");
			b.setUI(new sw.plaf.basic.BasicButtonUI());
			b.setFont(this.face(awt.Font.PLAIN, 13));
			b.setOpaque(true);
			b.setFocusable(false);
			b.setHorizontalAlignment(sw.SwingConstants.LEFT);
			if (r.rgb[k] >= 0) {
				b.setIcon(this.dot(r.rgb[k]));
				b.setIconTextGap(10);
			}
			b.addActionListener(press(k));
			grid.add(b);
			items.push(b);
		}
		T.items[i] = items;
		return { panel: p, strip: strip, cell: cell };
	},

	// A check row across both columns (across): the box with no word of its
	// own, then its head and sentence beside it (filled by refresh). A press on
	// the box, or a click on the words, ticks or unticks it; a greyed row does
	// nothing. The box takes no focus, so Enter stays on the first button
	CHECK_GAP: 6,
	checkAcross: function(T, i) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var self = this;
		var r = T.M.rows[i];
		var p = new sw.JPanel(new awt.BorderLayout(this.CHECK_GAP, 0));
		p.setOpaque(false);
		var ch = new sw.JCheckBox("", r.value);
		ch.setOpaque(false);
		ch.setFocusable(false);
		ch.setBorder(sw.BorderFactory.createEmptyBorder(0, 0, 0, 0));
		ch.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			r.value = ch.isSelected() == true;
			self.refresh(T);
		} }));
		var west = new sw.JPanel(new awt.BorderLayout());
		west.setOpaque(false);
		west.add(ch, awt.BorderLayout.NORTH);
		p.add(west, awt.BorderLayout.WEST);
		var cell = new sw.JPanel(new awt.BorderLayout());
		cell.setOpaque(false);
		p.add(cell, awt.BorderLayout.CENTER);
		var none = function(e) {};
		p.addMouseListener(new awt.event.MouseListener({
			mousePressed: function(e) {
				if (T.answer != null) return;
				if (!self.enabled(T.M, i)) return;
				ch.doClick();
			},
			mouseClicked: none, mouseReleased: none, mouseEntered: none, mouseExited: none
		}));
		p.setCursor(awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR));
		T.checkW = ch.getPreferredSize().width + this.CHECK_GAP;
		return { panel: p, box: ch, cell: cell };
	},

	// A ticks row: across both columns, a box per value in a column of TICK_W
	// each, centred and level with the head, then the head and sentence
	// (filled by refresh). Only a box ticks: the words take no click, unless
	// the row is whole, when a press on them ticks or unticks every live box
	// (tickWhole). A box not live, or a greyed row, refuses its press, and
	// refresh puts every box back as the model stands. The boxes take no
	// focus, so Enter stays on the first button
	tickRow: function(T, i) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var self = this;
		var r = T.M.rows[i];
		var n = r.values.length;
		var p = new sw.JPanel(new awt.BorderLayout(0, 0));
		p.setOpaque(false);
		var strip = new sw.JPanel(new awt.GridLayout(1, Math.max(1, n), 0, 0));
		strip.setOpaque(false);
		var boxes = [];
		var press = function(k, ch) {
			return new awt.event.ActionListener({ actionPerformed: function(e) {
				if (T.answer == null) self.setTick(T.M, i, k, ch.isSelected() == true);
				self.refresh(T);
			} });
		};
		for (var k = 0; k < n; k++) {
			var ch = new sw.JCheckBox("", r.values[k]);
			ch.setOpaque(false);
			ch.setFocusable(false);
			ch.setBorder(sw.BorderFactory.createEmptyBorder(0, 0, 0, 0));
			ch.addActionListener(press(k, ch));
			var col = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.CENTER, 0, 0));
			col.setOpaque(false);
			col.setPreferredSize(new awt.Dimension(this.TICK_W, ch.getPreferredSize().height));
			col.add(ch);
			strip.add(col);
			boxes.push(ch);
		}
		var west = new sw.JPanel(new awt.BorderLayout());
		west.setOpaque(false);
		west.setBorder(sw.BorderFactory.createEmptyBorder(0, 0, 0, this.TICK_GAP));
		west.add(strip, awt.BorderLayout.NORTH);
		p.add(west, awt.BorderLayout.WEST);
		var cell = new sw.JPanel(new awt.BorderLayout());
		cell.setOpaque(false);
		p.add(cell, awt.BorderLayout.CENTER);
		if (r.whole) {
			var none = function(e) {};
			cell.addMouseListener(new awt.event.MouseListener({
				mousePressed: function(e) {
					if (T.answer != null) return;
					if (self.tickWhole(T.M, i)) self.refresh(T);
				},
				mouseClicked: none, mouseReleased: none, mouseEntered: none, mouseExited: none
			}));
		}
		T.ticks[i] = boxes;
		return { panel: p, strip: strip, cell: cell };
	},

	// Section row i's headings over the ticks rows' box columns (tickHeads):
	// each TICK_W wide, centred, wrapping to a second line when it must, all
	// sitting on the rule; then the gap before the words. A heading whose
	// column has no live box in the ticks rows under this section is greyed
	tickHeadStrip: function(T, i) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var M = T.M;
		var heads = M.rows[i].tickHeads;
		var strip = new sw.JPanel(new awt.GridLayout(1, heads.length, 0, 0));
		strip.setOpaque(false);
		strip.setBorder(sw.BorderFactory.createEmptyBorder(0, 0, 0, this.TICK_GAP));
		var labels = [];
		var tall = 0;
		for (var k = 0; k < heads.length; k++) {
			var any = false, dead = true;
			for (var j = i + 1; j < M.rows.length && M.rows[j].kind != "section"; j++) {
				if (M.rows[j].kind != "ticks" && M.rows[j].kind != "pairs") continue;
				any = true;
				if (k < M.rows[j].live.length && M.rows[j].live[k]) dead = false;
			}
			var html = "<html><table width=" + this.TICK_W + " cellpadding=0 cellspacing=0><tr><td align=center>"
				+ this.escape(heads[k]) + "</td></tr></table></html>";
			var l = this.label(html, this.face(awt.Font.BOLD, 13), (any && dead) ? this.MUTED : this.SOFT);
			l.setHorizontalAlignment(sw.SwingConstants.CENTER);
			l.setVerticalAlignment(sw.SwingConstants.BOTTOM);
			tall = Math.max(tall, l.getPreferredSize().height);
			labels.push(l);
		}
		for (var q = 0; q < labels.length; q++) {
			labels[q].setPreferredSize(new awt.Dimension(this.TICK_W, tall | 0));
			strip.add(labels[q]);
		}
		T.tickHeads[i] = labels;
		return strip;
	},

	// A pairs row: its text, the list and the plus button, all starting where
	// the ticks rows' words do. The buttons take no focus, so Enter stays on
	// the first button
	pairsPanel: function(T, i) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var self = this;
		var r = T.M.rows[i];
		var left = this.ticksW(r.live.length);
		var p = new sw.JPanel();
		p.setLayout(new sw.BoxLayout(p, sw.BoxLayout.Y_AXIS));
		p.setOpaque(false);
		var cell = new sw.JPanel(new awt.BorderLayout());
		cell.setOpaque(false);
		cell.setAlignmentX(0);
		cell.setBorder(sw.BorderFactory.createEmptyBorder(0, left, 0, 0));
		p.add(cell);
		var list = new sw.JPanel();
		list.setLayout(new sw.BoxLayout(list, sw.BoxLayout.Y_AXIS));
		list.setOpaque(false);
		list.setAlignmentX(0);
		p.add(list);
		var foot = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
		foot.setOpaque(false);
		foot.setAlignmentX(0);
		foot.setBorder(sw.BorderFactory.createEmptyBorder(8, left, 0, 0));
		var add = this.pairButton("+", this.GREEN, r.addText);
		add.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.answer != null || !self.pairAdd(T.M, i)) return;
			self.pairsChanged(T, i);
			add.scrollRectToVisible(new awt.Rectangle(0, 0, add.getWidth(), add.getHeight()));
		} }));
		foot.add(add);
		p.add(foot);
		T.lists[i] = { panel: list, rows: [] };
		this.pairsFill(T, i);
		return { panel: p, add: add, cell: cell };
	},

	// A small square button with one sign on it, plus or minus
	pairButton: function(sign, color, tip) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var b = new sw.JButton(sign);
		b.setUI(new sw.plaf.basic.BasicButtonUI());
		b.setFont(this.face(awt.Font.BOLD, 16));
		b.setBorder(sw.BorderFactory.createLineBorder(new awt.Color(this.EDGE), 1));
		b.setOpaque(true);
		b.setBackground(new awt.Color(this.GREY));
		b.setForeground(new awt.Color(color));
		b.setFocusable(false);
		b.setCursor(awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR));
		var size = new awt.Dimension(28, 26);
		b.setPreferredSize(size);
		b.setMinimumSize(size);
		b.setMaximumSize(size);
		if (this.str(tip) != "") b.setToolTipText(this.str(tip));
		return b;
	},

	// The list drawn anew from the model, a row per pair; the section's box
	// headings show only while there is one, their room kept so nothing moves
	pairsFill: function(T, i) {
		var L = T.lists[i];
		L.panel.removeAll();
		L.rows = [];
		var r = T.M.rows[i];
		for (var p = 0; p < r.pairs.length; p++) {
			var one = this.pairRow(T, i, p);
			L.panel.add(Packages.javax.swing.Box.createVerticalStrut(8));
			L.panel.add(one.panel);
			L.rows.push(one);
		}
		for (var j = i - 1; j >= 0; j--) {
			if (T.M.rows[j].kind != "section") continue;
			var heads = T.tickHeads[j];
			if (heads != null && this.sectionRows(T.M, j).length == 0) {
				for (var h = 0; h < heads.length; h++) heads[h].setVisible(r.pairs.length > 0);
			}
			break;
		}
	},

	// Pair p's row: its boxes in the ticks rows' columns, then the two
	// dropdowns with their words and the minus button. A long item is cut
	// short in the dropdown and whole in its tooltip, so the sheet keeps its
	// width
	pairRow: function(T, i, p) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var self = this;
		var r = T.M.rows[i];
		var n = r.live.length;
		var font = this.face(awt.Font.PLAIN, 13);
		var row = new sw.JPanel();
		row.setLayout(new sw.BoxLayout(row, sw.BoxLayout.X_AXIS));
		row.setOpaque(false);
		row.setAlignmentX(0);
		var boxes = [];
		var tick = function(k, ch) {
			return new awt.event.ActionListener({ actionPerformed: function(e) {
				if (T.answer == null && self.pairTick(T.M, i, p, k, ch.isSelected() == true)) T.red.setText(" ");
				self.refresh(T);
			} });
		};
		for (var k = 0; k < n; k++) {
			var ch = new sw.JCheckBox("", r.pairs[p].values[k]);
			ch.setOpaque(false);
			ch.setFocusable(false);
			ch.setBorder(sw.BorderFactory.createEmptyBorder(0, 0, 0, 0));
			ch.addActionListener(tick(k, ch));
			var col = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.CENTER, 0, 0));
			col.setOpaque(false);
			col.add(ch);
			var cs = new awt.Dimension(this.TICK_W, ch.getPreferredSize().height);
			col.setPreferredSize(cs);
			col.setMinimumSize(cs);
			col.setMaximumSize(cs);
			row.add(col);
			boxes.push(ch);
		}
		row.add(sw.Box.createHorizontalStrut(this.TICK_GAP));
		var word1 = this.label(r.words[0], font, this.INK);
		var word2 = this.label(r.words[1], font, this.INK);
		var room = this.acrossTextW() - this.ticksW(n) - word1.getPreferredSize().width - word2.getPreferredSize().width - 32 - 28;
		var w = Math.max(80, Math.floor(room / 2));
		var a = this.pairCombo(T, i, p, "a", w);
		var b = this.pairCombo(T, i, p, "b", w);
		var drop = this.pairButton("\u2212", this.RED, r.dropText);
		drop.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.answer != null || !self.pairDrop(T.M, i, p)) return;
			self.pairsChanged(T, i);
		} }));
		var parts = [word1, a, word2, b, drop];
		for (var q = 0; q < parts.length; q++) {
			if (q > 0) row.add(sw.Box.createHorizontalStrut(8));
			parts[q].setAlignmentY(0.5);
			row.add(parts[q]);
		}
		return { panel: row, boxes: boxes, a: a, b: b, drop: drop };
	},

	// One dropdown of a pair, w px wide: the row's none first, then its items
	pairCombo: function(T, i, p, side, w) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var self = this;
		var r = T.M.rows[i];
		var items = Packages.java.lang.reflect.Array.newInstance(Packages.java.lang.Class.forName("java.lang.String"), r.items.length + 1);
		items[0] = r.none;
		for (var k = 0; k < r.items.length; k++) items[k + 1] = r.items[k];
		var cb = new sw.JComboBox(items);
		cb.setFont(this.face(awt.Font.PLAIN, 13));
		var size = new awt.Dimension(w | 0, cb.getPreferredSize().height | 0);
		cb.setPreferredSize(size);
		cb.setMinimumSize(size);
		cb.setMaximumSize(size);
		cb.setSelectedIndex((r.pairs[p][side] + 1) | 0);
		cb.setToolTipText(cb.getSelectedItem());
		cb.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.answer != null) return;
			if (self.pairPick(T.M, i, p, side, cb.getSelectedIndex() - 1)) T.red.setText(" ");
			cb.setToolTipText(cb.getSelectedItem());
			self.refresh(T);
		} }));
		return cb;
	},

	// A pair added or taken away: the list drawn anew, the rows that need it,
	// and the window fitted to it
	pairsChanged: function(T, i) {
		T.red.setText(" ");
		this.pairsFill(T, i);
		this.refresh(T);
		this.refit(T);
	},

	// A pairs row as the model stands: its text, each box ticked or not, and
	// everything greyed with the row
	paintPairs: function(T, i) {
		var awt = Packages.java.awt;
		var r = T.M.rows[i];
		var live = this.enabled(T.M, i);
		var cell = T.cells[i];
		cell.removeAll();
		var w = this.acrossTextW() - this.ticksW(r.live.length);
		cell.add(this.label("<html><table width=" + w + " cellpadding=0 cellspacing=0><tr><td>"
			+ this.escape(this.describe(T.M, i)).replace(/\n/g, "<br>") + "</td></tr></table></html>",
			this.face(awt.Font.PLAIN, 13), live ? this.INK : this.MUTED), awt.BorderLayout.CENTER);
		cell.revalidate();
		cell.repaint();
		var hand = awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR);
		var rows = T.lists[i].rows;
		for (var p = 0; p < rows.length; p++) {
			for (var k = 0; k < r.live.length; k++) {
				var on = live && r.live[k];
				rows[p].boxes[k].setSelected(r.live[k] && r.pairs[p].values[k]);
				rows[p].boxes[k].setEnabled(on);
				rows[p].boxes[k].setCursor(on ? hand : awt.Cursor.getDefaultCursor());
			}
			rows[p].a.setEnabled(live);
			rows[p].b.setEnabled(live);
		}
	},

	// The window fitted again to rows that grew or shrank while it is up: its
	// rows out of the scroll pane, the window packed, and the rows scrolled
	// again only if they are still taller than the screen, where they stood.
	// The top edge stays, raised only to keep the bottom on the screen
	refit: function(T) {
		if (T.card == null || T.root == null) return;
		var f = T.frame;
		var at = 0;
		if (T.scroll != null) {
			at = T.scroll.getVerticalScrollBar().getValue();
			var kids = T.root.getComponents();
			for (var k = 0; k < kids.length; k++) {
				if (kids[k] == T.scroll) {
					T.root.remove(k | 0);
					T.root.add(T.card, k | 0);
					break;
				}
			}
			T.scroll = null;
		}
		f.pack();
		if (T.fitH > 0) this.fitHeight(T, T.fitH);
		if (T.scroll != null) T.scroll.getVerticalScrollBar().setValue(at);
		if (T.area != null) {
			var end = T.area.y + T.area.height;
			if (f.getY() + f.getHeight() > end) f.setLocation(f.getX(), Math.max(T.area.y, end - f.getHeight() - 8) | 0);
		}
		f.repaint();
	},

	// Button k of buttons row i as the model stands: chosen (pale blue, a blue
	// edge one pixel wider and the padding one less, so it stays one size),
	// live, or greyed. A greyed row keeps its choice visible, in grey
	paintItem: function(T, i, k, rowLive) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var r = T.M.rows[i];
		var b = T.items[i][k];
		var live = rowLive && this.itemLive(T.M, i, k);
		var on = r.multi ? r.on[k] : (r.index == k);
		var ink = !live ? this.MUTED : (on ? this.BLUE : this.INK);
		var sub = !live ? this.MUTED : (on ? 0x1F5C99 : this.SOFT);
		var hex = function(c) { var s = "000000" + c.toString(16); return "#" + s.substring(s.length - 6); };
		var html = "<html><b>" + this.escape(r.items[k]) + "</b>";
		if (r.subs[k] != "") html = html + "<br><font color=" + hex(sub) + ">" + this.escape(r.subs[k]) + "</font>";
		b.setText(html + "</html>");
		b.setBackground(new awt.Color((on && live) ? this.PICKED : this.GREY));
		b.setForeground(new awt.Color(ink));
		var edge = on ? (live ? this.BLUE : this.MUTED) : this.EDGE;
		b.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(edge), on ? 2 : 1),
			on ? sw.BorderFactory.createEmptyBorder(7, 13, 7, 13) : sw.BorderFactory.createEmptyBorder(8, 14, 8, 14)));
		// A row of several keeps the hand on a button that is on: a press turns it off
		var pressable = live && (r.multi || !on);
		b.setCursor(pressable ? awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR) : awt.Cursor.getDefaultCursor());
	},

	// A color as a dot, ringed so white and yellow show on grey
	dot: function(rgb) {
		var awt = Packages.java.awt;
		var s = 14;
		return new Packages.javax.swing.Icon({
			getIconWidth: function() { return s; },
			getIconHeight: function() { return s; },
			paintIcon: function(comp, g, x, y) {
				g.setRenderingHint(awt.RenderingHints.KEY_ANTIALIASING, awt.RenderingHints.VALUE_ANTIALIAS_ON);
				g.setColor(new awt.Color(rgb));
				g.fillOval((x + 1) | 0, (y + 1) | 0, s - 2, s - 2);
				g.setColor(new awt.Color(0x6A6A6A));
				g.drawOval((x + 1) | 0, (y + 1) | 0, s - 3, s - 3);
			}
		});
	},

	// The sentence width of a row across both columns
	acrossTextW: function() { return this.CONTROL_W + 16 + this.TEXT_W; },

	// A row's control, wired to the model; null for an info row
	control: function(T, i) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var self = this;
		var r = T.M.rows[i];
		var font = this.face(awt.Font.PLAIN, 13);
		if (r.kind == "button") {
			var b = this.button(r.label, false);
			b.setFont(this.face(awt.Font.BOLD, 13));
			b.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
				if (!self.enabled(T.M, i)) return;
				self.finish(T, self.answer(T.M, "row:" + r.key));
			} }));
			return b;
		}
		if (r.kind == "choice") {
			// Class.forName, as the shipped windows build a String[] on both engines
			var items = Packages.java.lang.reflect.Array.newInstance(Packages.java.lang.Class.forName("java.lang.String"), r.items.length);
			for (var k = 0; k < r.items.length; k++) items[k] = r.items[k];
			var cb = new sw.JComboBox(items);
			cb.setFont(font);
			cb.setSelectedIndex(r.index);
			cb.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
				r.index = cb.getSelectedIndex();
				self.refresh(T);
			} }));
			return cb;
		}
		if (r.kind == "check" || r.kind == "locked") {
			var word = (r.checkText != "") ? r.checkText : "On";
			var ch = new sw.JCheckBox(r.kind == "locked" ? "Always" : word, r.kind == "locked" ? true : r.value);
			ch.setFont(font);
			ch.setOpaque(false);
			if (r.kind == "check") {
				ch.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
					r.value = ch.isSelected() == true;
					self.refresh(T);
				} }));
			}
			return ch;
		}
		if (r.kind == "number") {
			var tf = new sw.JTextField(this.str(r.value), 8);
			tf.setFont(font);
			// digits: anything but a digit comes straight back out, after the
			// edit that put it there (a listener may not change its document),
			// the caret kept where it was among the digits
			var keepDigits = function() {
				if (!r.digits) return;
				if (("" + tf.getText()).replace(/[0-9]/g, "") == "") return;
				sw.SwingUtilities.invokeLater(new Packages.java.lang.Runnable({ run: function() {
					var t = "" + tf.getText();
					var d = t.replace(/[^0-9]/g, "");
					if (d == t) return;
					var at = tf.getCaretPosition();
					var cut = t.substring(0, at).replace(/[0-9]/g, "").length;
					tf.setText(d);
					tf.setCaretPosition(Math.max(0, Math.min(d.length, at - cut)));
				} }));
			};
			tf.getDocument().addDocumentListener(new Packages.javax.swing.event.DocumentListener({
				insertUpdate: function(e) { r.value = "" + tf.getText(); keepDigits(); self.refresh(T); },
				removeUpdate: function(e) { r.value = "" + tf.getText(); self.refresh(T); },
				changedUpdate: function(e) { r.value = "" + tf.getText(); self.refresh(T); }
			}));
			if (r.units.length == 0) return tf;
			// The units beside the field, one control: a panel of the two. One
			// unit is a word, as there is nothing to choose
			var ub;
			if (r.units.length == 1) ub = this.label(r.units[0], font, this.INK);
			else {
				var us = Packages.java.lang.reflect.Array.newInstance(Packages.java.lang.Class.forName("java.lang.String"), r.units.length);
				for (var u = 0; u < r.units.length; u++) us[u] = r.units[u];
				ub = new sw.JComboBox(us);
				ub.setFont(font);
				ub.setSelectedIndex(r.unit);
				ub.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
					r.unit = ub.getSelectedIndex();
					self.refresh(T);
				} }));
			}
			tf.setColumns(5);
			var pair = new sw.JPanel(new awt.BorderLayout(4, 0));
			pair.setOpaque(false);
			pair.add(tf, awt.BorderLayout.CENTER);
			pair.add(ub, awt.BorderLayout.EAST);
			return pair;
		}
		return null;
	},

	// A button row's second button, from label2, answering row:<key2>; null
	// without one. Greyed and live with its row, as the first is
	second: function(T, i) {
		var r = T.M.rows[i];
		if (r.kind != "button" || r.label2 == "" || r.key2 == "") return null;
		var self = this;
		var b = this.button(r.label2, false);
		b.setFont(this.face(Packages.java.awt.Font.BOLD, 13));
		b.addActionListener(new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) {
			if (!self.enabled(T.M, i)) return;
			self.finish(T, self.answer(T.M, "row:" + r.key2));
		} }));
		return b;
	},

	// Each row's greying and sentence, as the model now stands
	refresh: function(T) {
		var M = T.M;
		// A pick a changed choice has greyed is dropped first, then a greyed
		// button's choice moved
		this.keepPick(M);
		this.keepItems(M);
		for (var i = 0; i < M.rows.length; i++) {
			var r = M.rows[i];
			if (r.kind == "section") {
				if (r.whole && T.wholeHeads[i] != null) this.paintWholeHead(T, i);
				continue;
			}
			if (r.kind == "pairs") {
				this.paintPairs(T, i);
				continue;
			}
			var live = this.enabled(M, i);
			var c = T.controls[i];
			if (r.kind == "option") this.paintOption(T, i, live);
			else if (r.kind == "buttons") {
				for (var k = 0; k < r.items.length; k++) this.paintItem(T, i, k, live);
			}
			// Each box as the model stands: ticked or not, greyed with its row or
			// when not live, the hand only on a box that ticks
			else if (r.kind == "ticks") {
				for (var t = 0; t < r.values.length; t++) {
					var tb = T.ticks[i][t];
					var tl = live && r.live[t];
					tb.setSelected(r.live[t] && r.values[t]);
					tb.setEnabled(tl);
					tb.setCursor(tl ? Packages.java.awt.Cursor.getPredefinedCursor(Packages.java.awt.Cursor.HAND_CURSOR)
						: Packages.java.awt.Cursor.getDefaultCursor());
				}
				// A whole row's words: the hand while a press on them ticks
				if (r.whole) {
					var wl = live && this.liveCount(r) > 0;
					T.cells[i].setCursor(wl ? Packages.java.awt.Cursor.getPredefinedCursor(Packages.java.awt.Cursor.HAND_CURSOR)
						: Packages.java.awt.Cursor.getDefaultCursor());
				}
			}
			else if (c != null) {
				if (r.kind == "button") {
					this.paintButton(c, false, live);
					if (T.seconds[i] != null) this.paintButton(T.seconds[i], false, live);
				}
				else if (r.kind != "locked") {
					c.setEnabled(live);
					// A number with units is a panel of two: each greyed with it
					if (r.kind == "number" && r.units.length > 0) {
						var kids = c.getComponents();
						for (var q = 0; q < kids.length; q++) kids[q].setEnabled(live);
					}
				}
				else c.setEnabled(false);
			}
			var cell = T.cells[i];
			cell.removeAll();
			var greyed = !live && r.kind != "info" && r.kind != "locked";
			var w = (r.kind == "option") ? this.optionTextW(r.use != "") : ((r.kind == "buttons") ? this.acrossTextW() : this.TEXT_W);
			// An indented row: what it is set in less, so the right edge stays
			// where the rows above have it
			if (r.kind != "option") w = w - this.indentOf(M, i);
			// A check across both columns: the box's width less, so it lines up with the rows above
			if (r.across) w = this.acrossTextW() - T.checkW - this.indentOf(M, i);
			// A ticks row: its box columns and gap less
			if (r.kind == "ticks") w = this.acrossTextW() - this.ticksW(r.values.length);
			cell.add(this.sentence(r.head, this.describe(M, i), greyed, w, greyed ? "" : r.alert), Packages.java.awt.BorderLayout.CENTER);
			if (T.uses[i] != null) {
				T.uses[i].removeAll();
				T.uses[i].add(this.useLabel(r.use, greyed), Packages.java.awt.BorderLayout.CENTER);
				T.uses[i].revalidate();
			}
			cell.revalidate();
			cell.repaint();
		}
	},

	onPress: function(T, bt, b) {
		var self = this;
		bt.addActionListener(new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) {
			var why = self.refusal(T.M, b);
			if (why != "") {
				T.red.setText(why);
				return;
			}
			self.finish(T, self.answer(T.M, T.M.buttons[b].label));
		} }));
	},

	finish: function(T, answer) {
		if (T.answer != null) return;
		T.answer = answer;
		T.reply.set("" + answer);
		T.latch.countDown();
	},

	show: function(spec) {
		var self = this;
		return this.present(spec, function(s) { return self.build(s); });
	},

	// ================= the choice =================

	// A CHOICE OF WAYS ON, in MethodChoice's format (Thresholding windows.js): under the heading, one large button per way on, side
	// by side, a short line under each, the first filled blue and on Enter.
	// For a question asked before the sheet: Setup's first window, the
	// representative image.
	//   title     the window's title, and the heading in it
	//   heading   optional: false leaves the heading out, so the buttons
	//             open the window (Setup's first window)
	//   note      lines under the heading, "\n" between them; "" for none
	//   list      optional: { head, items: [ { head, text }, ... ], foot }, a
	//             white box between the note and the buttons. Its head in bold,
	//             then a line per item, the item's head in bold and its text
	//             beside it, the texts in one column; foot a line under them,
	//             past a rule, "" for none,
	//             "\n" between lines, and with no items the box is the foot
	//             alone. wrap, optional: the widest a text or a foot line may
	//             be, in pixels, before it wraps; none wraps without it
	//   choices   [ { label, note, off }, ... ], in order; note may be "", and
	//             then the button has no line under it. off, optional: true for
	//             a way on this experiment has no use for: drawn grey, a press
	//             does nothing, and its note says why
	//   fill      optional: the index of the button filled blue and on Enter,
	//             0 without (a routine's window opening on the choice an
	//             earlier analysis made, Repeat analysis's applied settings),
	//             or the first button not off when that one is
	//   neutral   optional: true recommends no way on (a
	//             mask is an option, not a recommendation). Every button drawn
	//             alike, unfilled with the blue edge, as the main menu draws a
	//             step's choices; none on Enter, the focus on none, fill ignored
	//   x, y      as the sheet's
	//   middle    as the sheet's
	//   scripted  as the sheet's
	// THE ANSWER: button=<label>; CLOSED when the window was closed; HEADLESS
	// with no screen.
	CHOICE_W: 260,

	// spec.list as a white box, or null for no items
	choiceList: function(list) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var items = (list && list.items) ? list.items : [];
		var foot = list ? this.str(list.foot) : "";
		if (items.length == 0 && foot == "") return null;
		var wrap = list ? parseInt(list.wrap, 10) : 0;
		if (isNaN(wrap)) wrap = 0;
		var bg = new awt.Color(this.CARD);
		var p = new sw.JPanel();
		p.setLayout(new sw.BoxLayout(p, sw.BoxLayout.Y_AXIS));
		p.setBackground(bg);
		p.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(this.FRAME), 1),
			sw.BorderFactory.createEmptyBorder(14, 16, 14, 16)));
		p.setAlignmentX(0);
		var head = this.str(list.head);
		if (head != "") {
			p.add(this.label(head, this.face(awt.Font.BOLD, 15), this.INK));
			p.add(sw.Box.createVerticalStrut(10));
		}
		var grid = new sw.JPanel(new awt.GridBagLayout());
		grid.setBackground(bg);
		grid.setAlignmentX(0);
		var names = [], widest = 0;
		for (var h = 0; h < items.length; h++) {
			names.push(this.label(this.str(items[h].head), this.face(awt.Font.BOLD, 13), this.INK));
			widest = Math.max(widest, names[h].getPreferredSize().width);
		}
		// The room beside the widest head, 24 between the two columns
		var beside = (wrap > 0) ? wrap - widest - 24 : 0;
		for (var k = 0; k < items.length; k++) {
			var top = (k > 0) ? 6 : 0;
			var c = new awt.GridBagConstraints();
			c.gridx = 0;
			c.gridy = k;
			// Beside a wrapped text, its head stands at the first line
			c.anchor = (wrap > 0) ? awt.GridBagConstraints.NORTHWEST : awt.GridBagConstraints.WEST;
			c.insets = new awt.Insets(top, 0, 0, 24);
			grid.add(names[k], c);
			var d = new awt.GridBagConstraints();
			d.gridx = 1;
			d.gridy = k;
			d.anchor = awt.GridBagConstraints.WEST;
			d.weightx = 1.0;
			d.insets = new awt.Insets(top, 0, 0, 0);
			grid.add(this.choiceLine(this.str(items[k].text), beside), d);
		}
		grid.setMaximumSize(new awt.Dimension(32767, grid.getPreferredSize().height));
		if (items.length > 0) p.add(grid);
		if (foot != "") {
			if (items.length > 0) {
				var rule = new sw.JPanel();
				rule.setBackground(new awt.Color(this.FRAME));
				rule.setAlignmentX(0);
				rule.setPreferredSize(new awt.Dimension(1, 1));
				rule.setMaximumSize(new awt.Dimension(32767, 1));
				p.add(sw.Box.createVerticalStrut(12));
				p.add(rule);
				p.add(sw.Box.createVerticalStrut(10));
			}
			var fl = foot.replace(/\r/g, "").split("\n");
			for (var m = 0; m < fl.length; m++) {
				if (m > 0) p.add(sw.Box.createVerticalStrut(4));
				p.add(this.choiceLine(fl[m], wrap));
			}
		}
		return p;
	},

	// One line of the white box: as it is, or, wider than `most` pixels,
	// wrapped at that width. most 0 never wraps
	choiceLine: function(text, most) {
		var font = this.face(Packages.java.awt.Font.PLAIN, 13);
		var plain = this.label(text, font, this.SOFT);
		if (!(most > 0) || plain.getPreferredSize().width <= most) return plain;
		return this.label("<html><table width=" + Math.floor(most) + " cellpadding=0 cellspacing=0><tr><td>"
			+ this.escape(text) + "</td></tr></table></html>", font, this.SOFT);
	},

	choiceBuild: function(spec) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var self = this;
		var T = { answer: null, buttons: [], notes: [],
			reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
			latch: new Packages.java.util.concurrent.CountDownLatch(1) };
		var title = this.str(spec.title);
		var f = new sw.JFrame(title);
		var ijFrame = Packages.ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) f.setIconImage(ijFrame.getIconImage());
		}
		f.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		T.frame = f;
		var bg = new awt.Color(this.BG);
		var root = new sw.JPanel();
		root.setLayout(new sw.BoxLayout(root, sw.BoxLayout.Y_AXIS));
		root.setBackground(bg);
		root.setBorder(sw.BorderFactory.createEmptyBorder(18, 20, 18, 20));
		var above = false;
		if (spec.heading !== false) {
			root.add(this.label(title, this.face(awt.Font.BOLD, 18), this.INK));
			above = true;
		}
		var note = this.str(spec.note);
		if (note != "") {
			if (above) root.add(sw.Box.createVerticalStrut(8));
			var nl = note.replace(/\r/g, "").split("\n");
			for (var n = 0; n < nl.length; n++) root.add(this.label(nl[n], this.face(awt.Font.PLAIN, 14), this.INK));
			above = true;
		}
		if (above) root.add(sw.Box.createVerticalStrut(16));
		var list = this.choiceList(spec.list);
		if (list != null) {
			root.add(list);
			root.add(sw.Box.createVerticalStrut(18));
		}
		var choices = spec.choices ? spec.choices : [];
		var fill = parseInt(spec.fill, 10);
		if (isNaN(fill) || fill < 0 || fill >= choices.length) fill = 0;
		// A button that is off is never the one on Enter: the first live one is,
		// and none with every button off
		if (choices.length > 0 && choices[fill].off === true) {
			fill = -1;
			for (var v = choices.length - 1; v >= 0; v--) if (choices[v].off !== true) fill = v;
		}
		// spec.neutral: no button filled, none on Enter (below)
		var neutral = spec.neutral === true;
		if (neutral) fill = -1;
		T.fill = fill;
		var row = new sw.JPanel(new awt.GridLayout(1, Math.max(1, choices.length), 16, 0));
		row.setBackground(bg);
		row.setAlignmentX(0);
		for (var k = 0; k < choices.length; k++) {
			var label = this.str(choices[k].label);
			var col = new sw.JPanel();
			col.setLayout(new sw.BoxLayout(col, sw.BoxLayout.Y_AXIS));
			col.setBackground(bg);
			var b = this.button(label, k == fill);
			// Neutral: every button alike, unfilled with the blue edge, as the
			// main menu draws a step's choices when none is the default
			if (neutral) b.setBorder(sw.BorderFactory.createCompoundBorder(
				sw.BorderFactory.createLineBorder(new awt.Color(this.BLUE), 1),
				sw.BorderFactory.createEmptyBorder(9, 16, 9, 16)));
			b.setFont(this.face(awt.Font.BOLD, 15));
			b.setAlignmentX(0);
			b.setMaximumSize(new awt.Dimension(32767, b.getPreferredSize().height));
			// Off: greyed, and no listener, so a press does nothing
			if (choices[k].off === true) {
				this.paintButton(b, false, false);
				b.setFocusable(false);
				b.setCursor(awt.Cursor.getDefaultCursor());
			} else b.addActionListener(this.choicePress(T, label));
			col.add(b);
			// A button whose note is "" has no line under it (the mask window's)
			var line = null;
			var cnote = this.str(choices[k].note);
			if (cnote != "") {
				line = this.label("<html><table width=" + this.CHOICE_W + " cellpadding=0 cellspacing=0><tr><td>"
					+ this.escape(cnote) + "</td></tr></table></html>",
					this.face(awt.Font.PLAIN, 13), this.SOFT);
				col.add(sw.Box.createVerticalStrut(8));
				col.add(line);
			} else {
				// Still CHOICE_W wide, so the buttons keep their width. Left
				// aligned as the button is: BoxLayout stretches neither when
				// their alignments differ
				var room = sw.Box.createHorizontalStrut(this.CHOICE_W);
				room.setAlignmentX(0);
				col.add(room);
			}
			col.add(sw.Box.createVerticalGlue());
			row.add(col);
			T.buttons.push(b);
			T.notes.push(line);
		}
		root.add(row);
		if (fill >= 0 && T.buttons.length > 0) {
			f.getRootPane().setDefaultButton(T.buttons[fill]);
			// present() focuses it, so Enter and the focus are one button
			T.focus = T.buttons[fill];
		}
		// Neutral: present() focuses the window's panel, so neither Enter nor
		// the space bar presses a button for the operator
		if (fill < 0) {
			root.setFocusable(true);
			T.focus = root;
		}
		var none = function(e) {};
		f.addWindowListener(new awt.event.WindowListener({
			windowClosing: function(e) { self.finish(T, "CLOSED"); },
			windowOpened: none, windowClosed: none, windowIconified: none,
			windowDeiconified: none, windowActivated: none, windowDeactivated: none
		}));
		f.setContentPane(root);
		f.pack();
		return T;
	},

	choicePress: function(T, label) {
		var self = this;
		return new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) {
			self.finish(T, "button=" + label);
		} });
	},

	choice: function(spec) {
		var self = this;
		return this.present(spec, function(s) { return self.choiceBuild(s); });
	},

	// A SHEET TALLER THAN maxH SCROLLS ITS ROWS (a measurement
	// routine's setup sheet with many settings is taller than a laptop's
	// screen). The card of rows goes into a scroll pane cut to the height that
	// brings the window to maxH, its heading, note and buttons kept in view, so
	// Measure is never off the screen. A sheet that fits is left alone and
	// drawn exactly as it always was. Returns true when it scrolled. Called by
	// present() with the screen's usable height; a test calls it with any.
	fitHeight: function(T, maxH) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		if (T.card == null || T.root == null) return false;
		var f = T.frame;
		// The height the window wants, from its content: the window system has
		// already cut a frame taller than the screen to the screen. The frame's
		// own wanted height counts too: the content's alone came out short of it,
		// and a measures sheet 974 high on a 960 screen was left whole
		var ins = f.getInsets();
		var full = Math.max(f.getPreferredSize().height, T.root.getPreferredSize().height + ins.top + ins.bottom);
		if (!(maxH > 0) || full <= maxH) return false;
		var over = full - maxH;
		var cardSize = T.card.getPreferredSize();
		var viewH = Math.max(160, cardSize.height - over);
		// The card's place first: the scroll pane takes it out of the root
		var kids = T.root.getComponents();
		var at = -1;
		for (var k = 0; k < kids.length; k++) if (kids[k] == T.card) at = k;
		if (at < 0) return false;
		var sp = new sw.JScrollPane(T.card, sw.ScrollPaneConstants.VERTICAL_SCROLLBAR_AS_NEEDED,
			sw.ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
		sp.setBorder(sw.BorderFactory.createEmptyBorder());
		sp.getViewport().setBackground(new awt.Color(this.BG));
		sp.getVerticalScrollBar().setUnitIncrement(16);
		sp.setAlignmentX(0);
		var w = cardSize.width + sp.getVerticalScrollBar().getPreferredSize().width;
		var size = new awt.Dimension(w | 0, viewH | 0);
		sp.setPreferredSize(size);
		sp.setMaximumSize(size);
		T.root.add(sp, at);
		T.scroll = sp;
		f.pack();
		// What the cut did not foresee, cut again once
		var still = Math.max(f.getHeight(), f.getPreferredSize().height) - maxH;
		if (still > 0 && viewH > 160) {
			viewH = Math.max(160, viewH - still);
			size = new awt.Dimension(w | 0, viewH | 0);
			sp.setPreferredSize(size);
			sp.setMaximumSize(size);
			f.pack();
		}
		return true;
	},

	// A SHEET'S PICTURE KEPT CLEAR OF IT: PictureRoom's rule in "Thresholding
	// windows.js", which a sheet, loaded alone, cannot reach. spec.room is
	// { key, image, titles }: the picture is image, an ImageJ ID, or with none
	// the first of titles with a window on screen. The sheet's right edge is
	// kept in the Java property fluoromap.room.<key>, and the picture, if it
	// reaches under the sheet, is narrowed to start 8 px past it, its top and
	// right edge kept, unless that leaves it under 160 px wide
	room: function(f, room) {
		if (f == null || room == null) return;
		var right = f.getX() + f.getWidth();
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
		var left = right + 8;
		if (win.getX() >= left) return;
		var edge = win.getX() + win.getWidth();
		if (edge - left < 160) return;
		var y = win.getY();
		win.setLocationAndSize(left, y, edge - left, win.getHeight());
		win.setLocation(Math.max(left, edge - win.getWidth()), y);
	},

	// Where a window w by h goes on the usable screen area (present(), once its
	// size is known): centred across, its top a third of the way down; with
	// spec.middle its centre on the screen's (the mask
	// window in the middle of the screen); its bottom on the picture under it
	// with spec.above; at spec.x, spec.y when both are given. Never past the
	// bottom of the screen: raised as far as it must be. Pure, so a test reads
	// where a window would go without showing it
	place: function(spec, area, w, h) {
		var x = area.x + Math.max(0, Math.floor((area.width - w) / 2));
		var y = area.y + Math.max(0, Math.floor((area.height - h) / 3));
		if (spec.middle === true) y = area.y + Math.max(0, Math.floor((area.height - h) / 2));
		if (spec.above != null && Number(spec.above) > 0) y = Math.max(area.y, Number(spec.above) - h - 8);
		if (spec.x != null && spec.y != null) { x = spec.x; y = spec.y; }
		if (y + h > area.y + area.height) y = Math.max(area.y, area.y + area.height - h - 8);
		return { x: x | 0, y: y | 0 };
	},

	// Built by make, shown and taken down on the event thread; the macro's
	// thread waits on the latch meanwhile, as End of run.js's does
	present: function(spec, make) {
		if (this.str(spec.scripted) != "") return this.str(spec.scripted);
		if (Packages.java.awt.GraphicsEnvironment.isHeadless()) return "HEADLESS";
		var sw = Packages.javax.swing;
		var self = this;
		var box = { T: null, err: "" };
		sw.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function() {
			try {
				var T = make(spec);
				box.T = T;
				var f = T.frame;
				var area = Packages.java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
				// A sheet taller than the screen scrolls its rows (fitHeight); one
				// that fits is drawn as it always was. A sheet placed at spec.y
				// fits below it, so a tall one scrolls rather than rising over the
				// windows above it, the ImageJ bar and the main menu,
				// unless that leaves it under half the screen
				var fitH = area.height - 16;
				if (spec.x != null && spec.y != null) {
					var below = area.y + area.height - Number(spec.y) - 8;
					if (below >= area.height / 2) fitH = below;
				}
				self.fitHeight(T, fitH);
				// Kept for refit, when a pairs row grows
				T.fitH = fitH;
				T.area = area;
				var at = self.place(spec, area, f.getWidth(), f.getHeight());
				f.setLocation(at.x, at.y);
				f.setVisible(true);
				// The operator may be in another program: toFront alone only
				// flashes the taskbar button on Windows
				f.setAlwaysOnTop(true);
				f.toFront();
				f.setAlwaysOnTop(false);
				// spec.room: the picture beside the sheet kept clear of it (room)
				if (spec.room != null) self.room(f, spec.room);
				if (T.focus != null) T.focus.requestFocusInWindow();
				else if (T.buttons.length > 0) T.buttons[0].requestFocusInWindow();
			} catch (e) {
				box.err = "" + e;
			}
		} }));
		if (box.err != "") return "ERROR|" + box.err;
		var T = box.T;
		try {
			T.latch.await();
		} catch (e) {
			// The macro was aborted while the window was up
			T.reply.compareAndSet(null, "CLOSED");
		}
		var f = T.frame;
		// Gone before the macro hears the answer, so a sheet shown again after a
		// refusal never sits beside the last one
		sw.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function() { f.dispose(); } }));
		var answer = T.reply.get();
		if (answer == null) answer = "CLOSED";
		return "" + answer;
	},

	// ================= the step list =================

	steps: function(spec) {
		try {
			if (this.str(spec.scripted) != "") return "SCRIPTED";
			if (Packages.java.awt.GraphicsEnvironment.isHeadless()) return "HEADLESS";
			var ij = Packages.ij;
			var self = this;
			var old = ij.IJ.getProperty(this.STEPS_KEY);
			if (old != null) this.closeHeld(old, "reopened");
			var H = this.stepsHeld(spec);
			var labels = H.get("labels");
			var period = parseInt(spec.period, 10);
			if (isNaN(period) || period < 20) period = this.PERIOD;
			var box = { err: "" };
			Packages.javax.swing.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function() {
				try {
					self.stepsBuild(H, spec, period);
				} catch (e) {
					box.err = "" + e;
				}
			} }));
			if (box.err != "") return "ERROR|" + box.err;
			ij.IJ.setProperty(this.STEPS_KEY, H);
			return "OK|" + labels.size();
		} catch (e) {
			return "ERROR|" + e;
		}
	},

	// What the list holds, from the spec: a row each, in its first state
	// (waiting, or hidden when spec.states says so), each row's property cleared
	stepsHeld: function(spec) {
		var sys = Packages.java.lang.System;
		var H = new Packages.java.util.HashMap();
		var labels = new Packages.java.util.ArrayList();
		var states = new Packages.java.util.ArrayList();
		var details = new Packages.java.util.ArrayList();
		var seen = new Packages.java.util.ArrayList();
		var rows = spec.rows ? spec.rows : [];
		var first = spec.states ? spec.states : [];
		for (var i = 0; i < rows.length; i++) {
			labels.add(this.str(rows[i]));
			states.add((this.str(first[i]) == "hidden") ? "hidden" : "waiting");
			details.add("");
			seen.add("");
			sys.clearProperty(this.ROW_PROP + i);
		}
		H.put("title", this.str(spec.title));
		H.put("labels", labels);
		H.put("states", states);
		H.put("details", details);
		H.put("seen", seen);
		H.put("closed", "");
		// The macro whose eval this is: done() is true however it ended
		H.put("interp", Packages.ij.macro.Interpreter.getInstance());
		return H;
	},

	stepsBuild: function(H, spec, period) {
		var awt = Packages.java.awt;
		var sw = Packages.javax.swing;
		var self = this;
		var f = new sw.JFrame(H.get("title"));
		var ijFrame = Packages.ij.IJ.getInstance();
		if (ijFrame != null) {
			if (ijFrame.getIconImage() != null) f.setIconImage(ijFrame.getIconImage());
		}
		f.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		// A list of steps never asks for the keyboard: it must not take focus from
		// the dialog or the image the operator is answering
		f.setFocusableWindowState(false);
		f.setAutoRequestFocus(false);
		var label = new sw.JLabel();
		H.put("label", label);
		f.getContentPane().add(label);
		this.stepsRender(H);
		f.pack();
		// Just right of the ImageJ toolbar, level with its top, growing down: clear
		// of the Log (the left column, under the
		// toolbar). The middle of the screen is where
		// dialogs open, and a list there sits under both dialogs put up
		// beside it. With no toolbar showing, or no room beside it, the bottom
		// left of the usable screen, growing up
		var area = awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
		var x = area.x + 24;
		var y = area.y + area.height - f.getHeight() - 24;
		var keep = "bottom";
		if (ijFrame != null && ijFrame.isShowing()) {
			var bx = ijFrame.getX() + ijFrame.getWidth() + this.STEPS_GAP;
			if (bx + f.getWidth() <= area.x + area.width) {
				x = bx;
				y = Math.max(ijFrame.getY(), area.y);
				keep = "top";
			}
		}
		if (spec.x != null && spec.y != null) { x = spec.x; y = spec.y; keep = "top"; }
		f.setLocation(x | 0, y | 0);
		f.setVisible(true);
		H.put("frame", f);
		// The edge held as rows are shown or hidden (stepsFit): the bottom, as
		// placed here; the top, where the spec placed it
		H.put("keep", keep);
		var timer = new sw.Timer(period | 0, new awt.event.ActionListener({ actionPerformed: function(e) {
			self.stepsTick(H);
		} }));
		timer.setRepeats(true);
		H.put("timer", timer);
		timer.start();
	},

	// On the event thread: read each row's property, repaint on any change,
	// close once the macro is done
	stepsTick: function(H) {
		try {
			var sys = Packages.java.lang.System;
			var n = H.get("labels").size();
			var changed = false;
			// A step's state changed - it started, or it ended - not its detail
			var moved = false;
			// A row came in or went out
			var resized = false;
			for (var k = 0; k < n; k++) {
				var v = sys.getProperty(this.ROW_PROP + k);
				if (v == null) continue;
				v = "" + v;
				if (v == ("" + H.get("seen").get(k))) continue;
				H.get("seen").set(k, v);
				var bar = v.indexOf("|");
				var st = (bar < 0) ? v : v.substring(0, bar);
				var dt = (bar < 0) ? "" : v.substring(bar + 1);
				var known = false;
				for (var s = 0; s < this.STATES.length; s++) {
					if (this.STATES[s] == st) known = true;
				}
				if (!known) st = "waiting";
				var was = "" + H.get("states").get(k);
				if (st != was && st != "hidden") moved = true;
				if ((st == "hidden") != (was == "hidden")) resized = true;
				H.get("states").set(k, st);
				H.get("details").set(k, dt);
				changed = true;
			}
			if (changed) this.stepsRender(H);
			if (resized) this.stepsFit(H);
			if (moved) this.stepsRaise(H);
			var it = H.get("interp");
			if (it != null) {
				if (it.done()) this.closeHeld(H, "macro done");
			}
		} catch (e) {
			// Never let a tick throw on the event thread; the list stays as it was
		}
	},

	// On the event thread: the list in front as a step starts or ends, since
	// images and the Log opened during a step bury it. Only
	// while ImageJ is the program in use - some ImageJ window active - so it
	// never covers another program; the always-on-top flip is what reorders it
	// on Windows, where toFront alone only flashes the taskbar button. Never
	// focused (setFocusableWindowState(false)), so the dialog being answered
	// keeps the keyboard.
	stepsRaise: function(H) {
		var f = H.get("frame");
		if (f == null) return;
		if (!f.isShowing()) return;
		var active = Packages.java.awt.KeyboardFocusManager.getCurrentKeyboardFocusManager().getActiveWindow();
		if (active == null) return;
		f.setAlwaysOnTop(true);
		f.toFront();
		f.setAlwaysOnTop(false);
	},

	// On the event thread: the window refitted to the rows now shown, its kept
	// edge where it was (stepsBuild). One setBounds, so the window is never
	// drawn at its new size in its old place
	stepsFit: function(H) {
		var f = H.get("frame");
		if (f == null) return;
		var bottom = f.getY() + f.getHeight();
		var size = f.getPreferredSize();
		var y = f.getY();
		if (("" + H.get("keep")) == "bottom") y = bottom - size.height;
		f.setBounds(f.getX() | 0, y | 0, size.width | 0, size.height | 0);
		f.validate();
	},

	stepsRender: function(H) {
		var awt = Packages.java.awt;
		var labels = H.get("labels");
		var n = labels.size();
		// The rows drawn: every one but the hidden
		var shown = 0;
		for (var i = 0; i < n; i++) {
			if (("" + H.get("states").get(i)) != "hidden") shown++;
		}
		var w = 400, rh = 28, top = 46;
		var img = new awt.image.BufferedImage(w | 0, (top + rh * shown + 12) | 0, awt.image.BufferedImage.TYPE_INT_RGB);
		var g = img.createGraphics();
		g.setRenderingHint(awt.RenderingHints.KEY_ANTIALIASING, awt.RenderingHints.VALUE_ANTIALIAS_ON);
		g.setRenderingHint(awt.RenderingHints.KEY_TEXT_ANTIALIASING, awt.RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
		g.setColor(new awt.Color(this.BG));
		g.fillRect(0, 0, img.getWidth(), img.getHeight());
		g.setColor(new awt.Color(this.INK));
		g.setFont(this.face(awt.Font.BOLD, 15));
		g.drawString("" + H.get("title"), 16 | 0, 28 | 0);
		var at = 0;
		for (var i = 0; i < n; i++) {
			var st = "" + H.get("states").get(i);
			if (st == "hidden") continue;
			var dt = "" + H.get("details").get(i);
			var y = top + rh * at;
			at++;
			var cx = 16, cy = y + 6, d = 13;
			var ink = this.INK;
			if (st == "waiting") {
				g.setColor(new awt.Color(this.MUTED));
				g.setStroke(new awt.BasicStroke(1.5));
				g.drawOval((cx + 1) | 0, (cy + 1) | 0, (d - 2) | 0, (d - 2) | 0);
				ink = this.SOFT;
			} else if (st == "skipped") {
				g.setColor(new awt.Color(this.MUTED));
				g.fillRect(cx | 0, (cy + 6) | 0, d | 0, 2);
				ink = this.MUTED;
			} else {
				var fill = (st == "done") ? this.GREEN : ((st == "review") ? this.AMBER : this.BLUE);
				g.setColor(new awt.Color(fill));
				g.fillOval(cx | 0, cy | 0, d | 0, d | 0);
				if (st != "done") ink = fill;
			}
			g.setColor(new awt.Color(ink));
			g.setFont(this.face((st == "running" || st == "review") ? awt.Font.BOLD : awt.Font.PLAIN, 14));
			g.drawString("" + labels.get(i), (cx + d + 10) | 0, (y + 17) | 0);
			if (dt != "") {
				g.setFont(this.face(awt.Font.PLAIN, 13));
				var fm = g.getFontMetrics();
				var tw = fm.stringWidth(dt);
				g.drawString(dt, (w - 16 - tw) | 0, (y + 17) | 0);
			}
		}
		g.dispose();
		H.get("label").setIcon(new Packages.javax.swing.ImageIcon(img));
	},

	// Runs on the event thread (from the timer) or hands itself to it
	closeHeld: function(H, why) {
		if (("" + H.get("closed")) != "") return;
		H.put("closed", "" + why);
		var t = H.get("timer");
		if (t != null) t.stop();
		var f = H.get("frame");
		var run = new Packages.java.lang.Runnable({ run: function() { if (f != null) f.dispose(); } });
		if (Packages.javax.swing.SwingUtilities.isEventDispatchThread()) run.run();
		else Packages.javax.swing.SwingUtilities.invokeAndWait(run);
		if (Packages.ij.IJ.getProperty(this.STEPS_KEY) == H) Packages.ij.IJ.setProperty(this.STEPS_KEY, null);
	},

	stepsClose: function(why) {
		try {
			var H = Packages.ij.IJ.getProperty(this.STEPS_KEY);
			if (H == null) return "NONE";
			this.closeHeld(H, this.str(why));
			return "OK";
		} catch (e) {
			return "ERROR|" + e;
		}
	}
};
