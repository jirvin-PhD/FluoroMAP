// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
// Started inside Fiji by run_fluoromap.py, which hands over the folders and choices below. Presses Repeat analysis in FluoroMAP's own main menu, answers its
// questions, writes everything it is told to log.txt, and draws the outlines when the run ends.
var FM = ("" + Packages.java.lang.System.getenv("FLUOROMAP_RUN")).split("|"), FM_WORK = FM[1], FM_ROOT = FM[2], FM_EXP = FM[3], FM_FROM = FM[4], FM_WAY = FM[5], FM_MIN = +FM[6], FM_CHANNEL = +FM[7], FM_NUCLEI = +FM[8], FM_INSTALL = FM[9], FM_PERSON = FM[10];
Packages.java.lang.System.setProperty("appose.envs-dir", FM[11]);
var JF = Packages.java.io.File, SU = Packages.javax.swing.SwingUtilities, OPEN_AT = {};
function slurp(p) { return "" + new Packages.java.lang.String(Packages.java.nio.file.Files.readAllBytes(new JF(p).toPath()), "UTF-8"); }
function say(s) { var w = new Packages.java.io.OutputStreamWriter(new Packages.java.io.FileOutputStream(FM_WORK + "log.txt", true), "UTF-8"); w.write(("" + s).replace(/\s*\n\s*/g, " / ") + "\n"); w.close(); }
eval(slurp(FM_ROOT + "0 Main menu/FluoroMAP Main Menu.js").replace(/var ROOT_OVERRIDE = "[^"]*";/, 'var ROOT_OVERRIDE = "' + FM_ROOT + '";'));
function wordsOf(c) {
	var out = "", kids = c.getComponents();
	for (var i = 0; i < kids.length; i++) {
		var k = kids[i];
		if (k instanceof Packages.ij.gui.MultiLineLabel) { try { var f = k.getClass().getDeclaredField("lines"); f.setAccessible(true); var l = f.get(k); for (var j = 0; j < l.length; j++) out += " " + l[j]; } catch (e) {} }
		else if (k.getText) out += " " + k.getText(); else if (k.getLabel) out += " " + k.getLabel();
		if (k.getComponents) out += wordsOf(k);
	}
	return out;
}
var ended = false, stopped = "", ANSWERS = [FM_WAY, "Go on to the measurements", "Overwrite and continue", "Finish without it", "Stop here", "Continue"];
function hook(R) {
	var real = R.hooks.ui, names = [];
	R.hooks.ui = {
		choice: function (spec) {
			var a = "CLOSED", all = [];
			for (var k = 0; k < spec.choices.length; k++) all.push(spec.choices[k].label + (spec.choices[k].off ? " (not available)" : ""));
			for (var w = 0; w < ANSWERS.length && a === "CLOSED"; w++) for (k = 0; k < spec.choices.length; k++) if (spec.choices[k].label === ANSWERS[w] && !spec.choices[k].off) a = "button=" + ANSWERS[w];
			say("QUESTION " + spec.note + " | choices: " + all.join(", ") + " | answered: " + a.replace("button=", ""));
			if (a === "button=Stop here" || a === "CLOSED") stopped = "FluoroMAP asked something this runner could not answer: " + spec.note;
			return a;
		},
		message: function (t) { say("MESSAGE " + t); ended = true; },
		chooseFolder: function () { return FM_FROM; },
		progressOpen: function (t, l, s, d) { names = l; say("STEPS " + l.join(", ")); real.progressOpen(t, l, s, d); },
		progressSet: function (k, s, d) { if (s !== "running") say("STEP " + (names[k] || k) + ": " + s); if (s === "stopped" && stopped === "") stopped = "the step " + names[k] + " stopped"; real.progressSet(k, s, d); },
		progressClose: function () { real.progressClose(); },
		report: function (t, x) { say("REPORT " + x); ended = true; }
	};
}
// Drift correction and channel alignment show what they measured with FluoroMAP's own answer on Enter. Each of their
// windows is pictured, answered with it and named in the log, so that what was decided can be looked at
var OWN = /^(Time drift|Channel alignment|Drift correction: frames to check|Channel [0-9]+: outlier alignments)/, shots = 0;
function answered(w, t) {
	if (FM_PERSON === "1" || !OWN.test(t) || !w.getRootPane) return false;
	var root = w.getRootPane(), b = root.getDefaultButton(), enter = root.getActionForKeyStroke(Packages.javax.swing.KeyStroke.getKeyStroke("ENTER"));
	if (b === null ? enter === null : !/^Apply offsets$/.test("" + b.getText())) return false;
	var file = ++shots + " " + t.replace(/[^\w ]/g, "") + ".png", img = new Packages.java.awt.image.BufferedImage(root.getWidth(), root.getHeight(), 1);
	SU.invokeAndWait(new Packages.java.lang.Runnable({ run: function () { root.paint(img.getGraphics()); if (b !== null) b.doClick(); else enter.actionPerformed(null); } }));
	new JF(FM_WORK + "windows").mkdirs(); Packages.javax.imageio.ImageIO.write(img, "png", new JF(FM_WORK + "windows/" + file)); say("ANSWERED " + t + ", with FluoroMAP's own answer. Its picture: windows/" + file); return true;
}
// A window that stays open 15 s with nobody to answer it ends the run, its words in the log. With a person at the screen
// it is left to them, and the log says what it asks
function presses(c) { var k = c.getComponents(); for (var i = 0; i < k.length; i++) if (k[i] instanceof Packages.javax.swing.JButton ? k[i].isShowing() && k[i].isEnabled() && ("" + k[i].getText()).trim() !== "" : k[i].getComponents && presses(k[i])) return true; return false; }
new Packages.java.util.Timer(true).schedule(new Packages.java.util.TimerTask({ run: function () { try {
	var ws = Packages.java.awt.Window.getWindows(), now = new Date().getTime();
	for (var i = 0; i < ws.length; i++) {
		var w = ws[i]; if (!w.isShowing() || !w.getTitle) continue;
		var t = "" + w.getTitle(), id = Packages.java.lang.System.identityHashCode(w), dialog = w instanceof Packages.java.awt.Dialog;
		if (/ImageJ|Main Menu|^Repeat analysis$|^Log$|^ROI Manager$/.test(t) && !dialog) continue;
		if (!OPEN_AT[id]) { OPEN_AT[id] = now; continue; }
		if (OPEN_AT[id] > 0 && now - OPEN_AT[id] >= 1000 && answered(w, t)) { OPEN_AT[id] = -1; continue; }
		if (OPEN_AT[id] < 0 || now - OPEN_AT[id] < (dialog ? 1500 : 15000)) continue;
		OPEN_AT[id] = -1;
		if (dialog || OWN.test(t) || w instanceof Packages.javax.swing.JFrame && !/^(Console|Exception|Results)$/.test(t) && presses(w)) { var words = t + ":" + wordsOf(w).replace(/<[^>]*>/g, " ").replace(/\s+/g, " "); if (FM_PERSON === "1") say("PERSON " + words); else { stopped = "a window needs a person: " + t; say("WINDOW " + words); if (dialog) w.dispose(); } }
	}
} catch (e) {} } }), 1000, 500);
// Where to look in a stack or series: [plane, frame] pairs, four frames of a series, four planes of a stack, or the one image
function views(imp) {
	var Z = imp.getNSlices(), T = imp.getNFrames(), out = []; if (T < 2 && Z < 2) return [[1, 1]];
	[0, 1, 2, 3].forEach(function (i) { var v = T > 1 ? [Math.ceil(Z / 2), 1 + Math.round(i * (T - 1) / 3)] : [1 + Math.round((0.1 + i * 0.8 / 3) * (Z - 1)), 1]; if (out.length === 0 || "" + out[out.length - 1] !== "" + v) out.push(v); }); return out;
}
function viewName(imp, v) { return (imp.getNFrames() > 1 ? "frame " + v[1] + " of " + imp.getNFrames() : "") + (imp.getNFrames() > 1 && imp.getNSlices() > 1 ? ", " : "") + (imp.getNSlices() > 1 ? "plane " + v[0] + " of " + imp.getNSlices() : ""); }
// One channel for a picture: brightness on a log scale, so dim ground, dim cells and bright spots can all be told apart.
// Several views share one scale, so a signal that fades or lies in few planes is seen to
function grays(imp, c, low, high, at) { return toned(at.map(function (v) { return imp.getStack().getProcessor(imp.getStackIndex(Math.min(c, imp.getNChannels()), v[0], v[1])); }), low, high); }
function toned(ips, low, high) {
	var fs = ips.map(function (ip) { return ip.duplicate().convertToFloat(); }), lo = 1e30, hi = -1e30;
	fs.forEach(function (f) { var p = f.duplicate().getPixels(); Packages.java.util.Arrays.sort(p); lo = Math.min(lo, p[Math.floor((p.length - 1) * low / 100)]); hi = Math.max(hi, p[Math.floor((p.length - 1) * high / 100)]); });
	return fs.map(function (f) { f.subtract(lo); f.multiply(25 / (hi > lo ? hi - lo : 1)); f.add(1); f.min(1); f.max(26); f.log(); f.setMinAndMax(0, Math.log(26)); return f.convertToByte(true); });
}
function gray(imp, c, low, high) { return grays(imp, c, low, high, [[Math.ceil(imp.getNSlices() / 2), 1]])[0]; }
// The image a selection was drawn on. FluoroMAP deletes its converted copies when the outlines are saved, so the original
// is opened again, found by the run's own ledger. at: which columns of "Cell positions.csv" place a cell in it.
// ch: where an original channel number sits in it (a converted copy holds only the channels in use)
var SETTINGS = {}; if (FM_WAY !== "look" && FM_WAY !== "prepare") slurp(FM_FROM + "Repeat analysis settings/Segmentation settings.txt").split(/\r?\n/).forEach(function (l) { var e = l.indexOf("="); if (e > 0) SETTINGS[l.substring(0, e)] = l.substring(e + 1); });
function picture(res, c, im) {
	var stem = im.replace(/\.[^.]*$/, ""), src = new JF(FM_EXP + c + "/" + im), imp = null, led = new JF(res, "_FluoroMAP Documentation/Manifests/Conversion ledger.txt"), L = led.isFile() ? slurp("" + led.getPath()).split(/\r?\n/) : [];
	for (var i = 0; i < L.length; i++) { var rel = L[i].split("\t")[0]; if (rel.indexOf(c + "/") !== 0) continue; var own = rel.substring(c.length + 1).replace(/(\.ome)?\.[^.\/]*$/i, "").replace(/\/(?=[^\/]*$)/, " - "); if (safe(own) === stem || own === stem) { stem = own; src = new JF(FM_EXP + rel); break; } }
	var tif = new JF(FM_EXP + c + "/Temp/TIFFs/" + stem + ".tif"), made = tif.isFile(); if (made) src = tif;
	try { if (made) imp = Packages.ij.IJ.openImage("" + src.getPath()); else if (src.isFile()) imp = Packages.loci.plugins.BF.openImagePlus("" + src.getPath())[0]; } catch (e) { say("OUTLINES could not open " + src.getName() + ": " + e); }
	if (imp === null) return null; if (!made) steady(res, c, stem, imp);
	function ch(n) { return Math.min(made ? slot(n) : n, imp.getNChannels()); }
	return { imp: imp, stem: stem, ch: ch, at: made ? 3 : 7 };
}
// A drift-corrected series: every frame of the original moved onto the first by what FluoroMAP moved it, or its outlines
// would seem to miss the cells
function steady(res, c, stem, imp) {
	var f = new JF(res, "_FluoroMAP Documentation/Manifests/Frame drift manifest.csv"), T = imp.getNFrames(); if (!f.isFile() || T < 2) return;
	slurp("" + f.getPath()).split(/\r?\n/).forEach(function (l) {
		var q = l.split(","); if (q[0] !== safe(c) || q.length < 7 || q[1].replace(/^.*\//, "").replace(/\.[^.]*$/, "") !== safe(stem) || +q[4] > T || (+q[5] === 0 && +q[6] === 0)) return;
		for (var k = 1; k <= imp.getNChannels(); k++) for (var z = 1; z <= imp.getNSlices(); z++) {
			var ip = imp.getStack().getProcessor(imp.getStackIndex(k, z, +q[4])), to = ip.createProcessor(ip.getWidth(), ip.getHeight()); to.setValue(ip.getStatistics().min); to.fill(); to.insert(ip, +q[5], +q[6]); ip.insert(to, 0, 0);
		}
	});
}
// What the cells were outlined on: a z stack flattened as the settings flatten it, and a series laid over itself, brightest on top
function flat(imp) { return overTime(overDepth(imp)); }
function overDepth(imp) { return imp.getNSlices() < 2 ? imp : Packages.ij.plugin.ZProjector.run(imp, (/^Mean/.test(SETTINGS["Z.ZMethod"]) ? "avg" : "max") + (imp.getNFrames() > 1 ? " all" : "")); }
function overTime(imp) {
	if (imp.getNFrames() < 2) return imp; var all = new Packages.ij.ImagePlus("", imp.getStack()); all.setDimensions(imp.getNChannels(), imp.getNFrames(), 1); all.setOpenAsHyperStack(true); return Packages.ij.plugin.ZProjector.run(all, "max");
}
// FluoroMAP's own tables leave commas and quotation marks out of names. safe: a name as they have it, and real: as it is on the disk
function safe(q) { return ("" + q).replace(/,/g, "_").replace(/"/g, ""); }
function real(dir, q) { if (new JF(dir, q).exists()) return q; var all = files(new JF(dir)); for (var i = 0; i < all.length; i++) if (safe(all[i].getName()) === q) return "" + all[i].getName(); return q; }
// Where a selection is saved, by what it holds. depth: with its planes
function saved(res, c, name, depth) {
	var all = depth ? ["3D Selections/", "Timecourse 3D Selections/"] : ["Individual Selections/", "Timecourse Selections/", "FRAP Series/"];
	for (var i = 0; i < all.length; i++) { var f = new JF(res, c + "/" + all[i] + name); if (f.isFile()) return Packages.ij.IJ.openImage("" + f.getPath()); } return null;
}
// A saved selection's outline, on frame t when it has one for every frame
function edgeOf(sel, t) {
	if (sel === null) return null; var ov = sel.getOverlay(), roi = sel.getRoi(); if (ov === null || ov.size() === 0) return roi; if (ov.size() === 1) return roi === null ? ov.get(0) : roi;
	for (var i = 0; i < ov.size(); i++) { var r = ov.get(i), at = r.hasHyperStackPosition() ? r.getTPosition() : Math.ceil(r.getPosition() / Math.max(1, sel.getNChannels() * sel.getNSlices())); if (+at === t) return r; } return roi === null ? ov.get(0) : roi;
}
// Small images are drawn larger, so an edge can be judged
// Names in the order a person would list them, 2 before 10
function byName(a, b) {
	var p = ("" + a).toLowerCase().match(/\d+|\D+/g) || [], q = ("" + b).toLowerCase().match(/\d+|\D+/g) || [];
	for (var i = 0; i < Math.min(p.length, q.length); i++) { if (p[i] === q[i]) continue; var m = parseInt(p[i], 10), n = parseInt(q[i], 10); return !isNaN(m) && !isNaN(n) && m !== n ? m - n : p[i] < q[i] ? -1 : 1; }
	return p.length - q.length;
}
// Many images can't be looked at one by one: each small, twelve to a sheet, with the same lines on it
var SHEETS = {}; function small(kind, ip, k, label, lines) {
	var z = 480 / Math.max(ip.getWidth(), ip.getHeight()), t = ip.resize(Math.max(1, Math.round(ip.getWidth() * z)), Math.max(1, Math.round(ip.getHeight() * z)), true), ov = new Packages.ij.gui.Overlay(), im = new Packages.ij.ImagePlus("", dimmed(t)); lines.forEach(function (l) { put(ov, l[0], z * k, l[1], l[2], l[3]); }); im.setOverlay(ov); (SHEETS[kind] = SHEETS[kind] || []).push([im.flatten().getProcessor(), label]);
}
// For the person's yes: a part of up to two images a condition, or of two frames of its first series, as it is and with what was found. The place is where the most cells lie, never where the most was found
var ASKED = {}, ASKED_SIDE = {};
function toApprove(kind, c, stem, at_, base, cells, draw) {
	if (cells.length === 0) return; var W = base.getWidth(), H = base.getHeight(), wide = share(cells.map(function (q) { return Math.sqrt(q.w * q.h); }), 0.5), side = Math.min(W, H, ASKED_SIDE[kind] = ASKED_SIDE[kind] || Math.round(Math.max(120, Math.min(600, 3.2 * wide)))), at = densest(cells, W, H, side), z = Math.max(1, Math.min(8, Math.round(600 / side))); // one size for all of them
	var cut = evened(part(base, at[0], at[1], side, side)), mine = (ASKED[kind] = ASKED[kind] || {}), two = [stretched(larger(cut[0], z), "").flatten().getProcessor(), draw(cut[0], z, at[0], at[1]).getProcessor(), c + " - " + stem + at_, cut[1]]; (mine[c] = mine[c] || [])[mine[c].length === 0 ? 0 : 1] = two;
}
function approvals() {
	Object.keys(ASKED).forEach(function (kind) {
		var by = ASKED[kind], cs = Object.keys(by).sort(byName), rows = [], big = cs.length > 4; cs.forEach(function (c) { by[c].slice(0, big && !/, frame /.test(by[c][0][2]) ? 1 : 2).forEach(function (q) { rows.push(q); }); }); var w = 0; rows.forEach(function (q) { w = Math.max(w, q[0].getWidth()); });
		for (var i = 0; i < rows.length; i += 8) {
			var tiles = [], words = []; rows.slice(i, i + 8).forEach(function (q) { [0, 1].forEach(function (j) { var box = new Packages.ij.process.ColorProcessor(w, w); box.setColor(Packages.java.awt.Color.WHITE); box.fill(); box.insert(q[j], 0, 0); tiles.push(box); }); words.push(q[2] + ", as it is" + (q[3] ? ", dim parts brightened" : ""), "outlines (yellow), what was found (magenta)"); });
			var file = "To approve - " + kind + (rows.length > 8 ? " " + (i / 8 + 1) : "") + ".png"; grid(tiles, words, words.length > 4 ? 4 : 2, FM_WORK + "outlines/" + file); say("SHOW outlines/" + file + ": a part of " + rows.slice(i, i + 8).length + (/, frame /.test(rows[0][2]) ? " frames" : " images") + ", as it is and with what was found. This is the picture for the person's yes, together with the outlines");
		}
	});
}
function sheets(images) {
	if (images > 6) Object.keys(SHEETS).forEach(function (kind) { var all = SHEETS[kind].sort(function (a, b) { return byName(a[1], b[1]); }), w = 0, h = 0; all.forEach(function (q) { w = Math.max(w, q[0].getWidth()); h = Math.max(h, q[0].getHeight()); }); for (var i = 0; i < all.length; i += 12) grid(all.slice(i, i + 12).map(function (q) { var box = new Packages.ij.process.ColorProcessor(w, h); box.insert(q[0], 0, 0); return box; }), all.slice(i, i + 12).map(function (q) { return q[1]; }), 4, FM_WORK + "outlines/sheets/" + kind + " " + (i / 12 + 1) + ".png"); });
	if (images > 6 && Object.keys(SHEETS).length > 0) say("SHEETS all " + images + " images are in outlines/sheets/ too, twelve to a picture");
}
function sizeOf(imp) { return Math.max(1, Math.min(4, Math.round(1536 / Math.max(imp.getWidth(), imp.getHeight())))); }
function larger(ip, k) { ip.setInterpolationMethod(1); return k === 1 ? ip : ip.resize(ip.getWidth() * k, ip.getHeight() * k); }
// The channel a saved mask was found on, from the measurement settings, or the outlines' own channel when they do not say
var FOUND_ON = {}; (function () {
	var f = new JF(FM_FROM + "Repeat analysis settings/Measurement settings.txt"); if (!f.isFile()) return;
	slurp("" + f.getPath()).split(/\r?\n/).forEach(function (l) {
		var m = /^([A-Za-z]+)[0-9A-Z]*\.(?:(\w+)\.)?(?:Nuclear)?Channel=([0-9]+)$/.exec(l); if (m === null) return;
		var n = { NuclearMorphology: "Nuclear_Mask", ManyNuclei: "Many_Nuclei_Mask", MitoMorphology: "Mitochondrial_Mask", Nellie: "Nellie_Mitochondrial_Mask" }[m[1].replace(/(3D)?T?$/, "")]; FOUND_ON[n ? n : m[2] + "_Mask"] = +m[3];
	});
})();
// Where channel n sits in a converted image or a selection, which hold only the channels in use
function slot(n) { var at = 0; for (var k = 1; k <= n; k++) if (SETTINGS["ChannelUsed" + k] !== "0") at++; return Math.max(1, at); }
// A picture made darker, so that thin colored lines show on its brightest parts too
function dimmed(ip) { ip = ip.duplicate(); ip.multiply(0.72); return ip; }
function put(ov, roi, k, x, y, color) { var r = Packages.ij.plugin.RoiScaler.scale(roi, k, k, false); r.setLocation(k * x, k * y); r.setStrokeColor(color); ov.add(r); }
function stretched(ip, title) { ip.setColorModel(ip.getDefaultColorModel()); var i = new Packages.ij.ImagePlus(title, ip); Packages.ij.IJ.run(i, "Enhance Contrast", "saturated=0.5"); return i; }
// A part of an image for judging small things in it. Where a few bright cells or spots would leave the rest dark, the dim parts are brightened: [picture, whether they were]
function evened(ip) {
	var q = stretched(ip.duplicate(), "").getProcessor(), lo = q.getMin(), hi = q.getMax(), f = q.convertToFloat(); f.subtract(lo); f.multiply(1 / (hi > lo ? hi - lo : 1)); f.min(0); f.max(1);
	var p = f.duplicate().getPixels(); Packages.java.util.Arrays.sort(p); var dark = p[Math.floor(p.length / 2)] < 0.2; if (dark) f.sqrt(); f.setMinAndMax(0, 1); return [f.convertToByte(true), dark];
}
// Pictures side by side, cols to a row, each with its words above it
function grid(tiles, labels, cols, file) {
	var IJp = Packages.ij, tw = tiles[0].getWidth(), th = tiles[0].getHeight(), page = new IJp.process.ColorProcessor(cols * (tw + 10) - 10, Math.ceil(tiles.length / cols) * (th + 28)); page.setColor(Packages.java.awt.Color.WHITE); page.fill(); page.setColor(Packages.java.awt.Color.BLACK); page.setFont(new Packages.java.awt.Font("SansSerif", 0, 18)); page.setAntialiasedText(true);
	for (var i = 0; i < tiles.length; i++) { if (tiles[i] === null) continue; var x = (i % cols) * (tw + 10), y = Math.floor(i / cols) * (th + 28); page.insert(tiles[i], x, y + 26); for (var q = 18; q > 9; q--) { page.setFont(new Packages.java.awt.Font("SansSerif", 0, q)); if (page.getStringWidth(labels[i]) <= tw - 4) break; } page.drawString(labels[i], x + 4, y + 23); }
	new JF(file).getParentFile().mkdirs(); IJp.IJ.saveAs(new IJp.ImagePlus("", page), "PNG", file);
}
// The outlines of a mask's objects. The mask numbers them, and where two touch a line one pixel wide is left out between them,
// or they would share one outline
function rimOf(ip) {
	var W = ip.getWidth(), H = ip.getHeight(), p = ip.getPixels(), to = new Packages.ij.process.ByteProcessor(W, H), q = to.getPixels();
	for (var y = 0, i = 0; y < H; y++) for (var x = 0; x < W; x++, i++) { var v = p[i]; if (v !== 0 && !(x < W - 1 && p[i + 1] !== 0 && p[i + 1] !== v) && !(y < H - 1 && p[i + W] !== 0 && p[i + W] !== v)) q[i] = -1; }
	to.setThreshold(1, 255, 2); return new Packages.ij.plugin.filter.ThresholdToSelection().convert(to);
}
// How many pixels of a mask are in an object
function inked(ip) { if (+ip.getBitDepth() !== 32) return ip.getPixelCount() - ip.getHistogram()[0]; var p = ip.getPixels(), n = 0; for (var i = 0; i < p.length; i++) if (p[i] !== 0) n++; return n; }
function maskOn(mk, z, t) { return rimOf(mk.getStack().getProcessor(mk.getStackIndex(1, Math.min(z, mk.getNSlices()), Math.min(t, mk.getNFrames())))); }
// Every object of a saved mask on one frame, by the numbers the mask gives them: its middle, and its size in pixels on its largest plane
function centers(mk, t) {
	var W = mk.getWidth(), Z = mk.getNSlices(), all = [], out = [];
	for (var z = 1; z <= Z; z++) {
		var ip = mk.getStack().getProcessor(mk.getStackIndex(1, z, t)); if (+ip.getStatistics().max === 0) continue; var p = ip.getPixels(), N = p.length, bits = +ip.getBitDepth(), here = [];
		for (var i = 0; i < N; i++) { var v = bits === 8 ? p[i] & 255 : bits === 16 ? p[i] & 65535 : Math.round(p[i]); if (v === 0) continue; var o = here[v]; if (!o) o = here[v] = { x: 0, y: 0, n: 0 }; o.x += i % W; o.y += Math.floor(i / W); o.n++; }
		for (var k in here) { var a = here[k], b = all[k]; if (!b) b = all[k] = { x: 0, y: 0, z: 0, n: 0, a: 0 }; b.x += a.x; b.y += a.y; b.z += z * a.n; b.n += a.n; b.a = Math.max(b.a, a.n); }
	}
	for (k in all) { b = all[k]; out.push({ x: b.x / b.n, y: b.y / b.n, z: b.z / b.n, a: b.a }); } return out;
}
// How many objects a mask holds on each frame, their widths, and how far each moves to the next frame: from its middle to the
// nearest one there, when each is the other's nearest. A long series is read on pairs of frames spread over it
function tally(mk) {
	var T = mk.getNFrames(), most = Math.max(4, Math.floor(6e7 / (mk.getWidth() * mk.getHeight() * mk.getNSlices()))), frames = [], out = { frames: [], n: [], widths: [], steps: [] }, cal = mk.getCalibration(), deep = +cal.pixelDepth / +cal.pixelWidth, was = null;
	for (var i = 0; i < Math.min(T, most); i++) { var f = T <= most ? i + 1 : 1 + Math.round(Math.floor(i / 2) * (T - 2) / Math.max(1, Math.floor(most / 2) - 1)) + i % 2; if (f <= T && frames.indexOf(f) < 0) frames.push(f); }
	frames.sort(function (a, b) { return a - b; }).forEach(function (f, q) {
		var now = centers(mk, f); out.frames.push(f); out.n.push(now.length); now.forEach(function (o) { out.widths.push(2 * Math.sqrt(o.a / Math.PI)); });
		if (q > 0 && frames[q - 1] === f - 1 && now.length * was.length > 0 && now.length * was.length < 4e6) {
			var to = [], back = [], best = []; for (var j = 0; j < now.length; j++) best[j] = 1e30;
			for (i = 0; i < was.length; i++) { var low = 1e30; for (j = 0; j < now.length; j++) { var dx = was[i].x - now[j].x, dy = was[i].y - now[j].y, dz = (was[i].z - now[j].z) * deep, d = dx * dx + dy * dy + dz * dz; if (d < low) { low = d; to[i] = j; } if (d < best[j]) { best[j] = d; back[j] = i; } } if (back[to[i]] === i) was[i].d = low; }
			for (i = 0; i < was.length; i++) if (back[to[i]] === i) { var u = was[i], v = now[to[i]]; out.steps.push(Math.sqrt((u.x - v.x) * (u.x - v.x) + (u.y - v.y) * (u.y - v.y) + (u.z - v.z) * (u.z - v.z) * deep * deep)); }
		}
		was = now;
	}); return out;
}
function share(all, q) { var s = all.slice().sort(function (a, b) { return a - b; }); return s[Math.floor((s.length - 1) * q)]; }
// Seconds between frames: what the settings type in, or else what the image says
function gapOf(imp) {
	var per = { ms: 0.001, msec: 0.001, s: 1, sec: 1, second: 1, seconds: 1, min: 60, minute: 60, minutes: 60, h: 3600, hr: 3600, hour: 3600, hours: 3600 }, cal = imp.getCalibration(), typed = +SETTINGS.FrameIntervalOverride;
	return typed > 0 ? typed * (per[("" + SETTINGS.FrameIntervalUnit).toLowerCase()] || 1) : cal.frameInterval > 0 ? +cal.frameInterval * (per["" + cal.getTimeUnit()] || 1) : 0;
}
// The place in an image that holds the most objects, as a square of a given side
function densest(at, W, H, side) {
	var best = [0, 0], most = 0; for (var i = 0; i < at.length; i++) { var x0 = Math.floor(Math.max(0, Math.min(W - side, at[i].x - side / 2))), y0 = Math.floor(Math.max(0, Math.min(H - side, at[i].y - side / 2))), n = 0; for (var j = 0; j < at.length; j++) if (at[j].x > x0 && at[j].y > y0 && at[j].x < x0 + side && at[j].y < y0 + side) n++; if (n > most) { most = n; best = [x0, y0]; } } return best;
}
function part(ip, x, y, w, h) { ip.setRoi(x, y, w, h); var c = ip.crop(); ip.resetRoi(); return c; }
// The middle-sized cell of a stack or series, four planes or frames of it: plain above, with its outline and what was found
// below. Of an outline much larger than its objects, such as a whole field, the place that holds the most of them
function strip(res, c, name, mk, on, file) {
	var sel = saved(res, c, name, mk.getNSlices() > 1); if (sel === null) return; var at = views(mk), W = sel.getWidth(), H = sel.getHeight(), X = 0, Y = 0, n = 0, tiles = [], words = [];
	if (380 / Math.max(W, H) < 0.75) {
		var most = []; at.forEach(function (v) { var q = centers(mk, v[1]); if (q.length > most.length) most = q; }); if (most.length > 0) { var side = Math.round(Math.min(W, H, Math.max(120, Math.min(500, 8 * share(most.map(function (o) { return 2 * Math.sqrt(o.a / Math.PI); }), 0.5))))), p0 = densest(most, W, H, side); X = p0[0]; Y = p0[1]; W = H = side; }
	}
	var z = Math.max(0.25, Math.min(8, 380 / Math.max(W, H)));
	if (mk.getNSlices() > 1 && mk.getNFrames() < 2) { // the planes that hold most of it, not empty ones above and below
		var sums = []; for (var k = 1; k <= mk.getNSlices(); k++) { n += inked(mk.getStack().getProcessor(k)); sums.push(n); }
		if (n > 0) at = [0.05, 0.35, 0.65, 0.95].map(function (q) { for (var k = 0; sums[k] < q * n; k++); return [k + 1, 1]; }).filter(function (v, i, all) { return i === 0 || v[0] !== all[i - 1][0]; });
	}
	on = Math.min(slot(on), sel.getNChannels());
	var plain = grays(sel, on, 0.2, 99.7, at).map(function (g) { return larger(part(g, X, Y, W, H), 1).resize(Math.round(W * z), Math.round(H * z), true); });
	plain.forEach(function (g, i) { tiles.push(new Packages.ij.ImagePlus("", g).flatten().getProcessor()); words.push(viewName(mk, at[i])); });
	plain.forEach(function (g, i) { var ov = new Packages.ij.gui.Overlay(), e = edgeOf(sel, at[i][1]), m = maskOn(mk, at[i][0], at[i][1]); if (e !== null) put(ov, e, z, e.getBounds().x - X, e.getBounds().y - Y, Packages.java.awt.Color.YELLOW); if (m !== null) put(ov, m, z, m.getBounds().x - X, m.getBounds().y - Y, Packages.java.awt.Color.MAGENTA); var im = new Packages.ij.ImagePlus("", dimmed(g)); im.setOverlay(ov); tiles.push(im.flatten().getProcessor()); words.push(""); });
	grid(tiles, words, at.length, file);
}
// Every object of a saved mask on one frame, each with an outline of its own, because in a flat picture several lie over one
// another. From above, or from the side with a row for each plane. The mask is read at w x h pixels, about the size it is drawn at
function bodies(mk, t, zs, w, h, side) {
	var all = {}, W = mk.getWidth(); zs.forEach(function (z) {
		var ip = mk.getStack().getProcessor(mk.getStackIndex(1, z, t)); if (+ip.getStatistics().max === 0) return; if (w !== W) { ip.setInterpolationMethod(0); ip = ip.resize(w, h); }
		var p = ip.getPixels(), bits = +ip.getBitDepth(), N = w * h; for (var i = 0; i < N; i++) {
			var v = p[i]; if (v === 0) continue; v = bits === 8 ? v & 255 : bits === 16 ? v & 65535 : Math.round(v); var x = i % w, y = side ? z - 1 : Math.floor(i / w), o = all[v];
			if (!o) o = all[v] = { x0: x, x1: x, y0: y, y1: y, set: new Packages.java.util.BitSet() }; if (x < o.x0) o.x0 = x; if (x > o.x1) o.x1 = x; if (y < o.y0) o.y0 = y; if (y > o.y1) o.y1 = y; o.set.set(y * w + x);
		}
	});
	return Object.keys(all).map(function (k) {
		var o = all[k], wide = o.x1 - o.x0 + 1, high = o.y1 - o.y0 + 1, ip = new Packages.ij.process.ByteProcessor(wide, high), q = ip.getPixels(); for (var i = o.set.nextSetBit(0); i >= 0; i = o.set.nextSetBit(i + 1)) q[(Math.floor(i / w) - o.y0) * wide + i % w - o.x0] = -1;
		ip.setThreshold(255, 255, 2); var roi = new Packages.ij.plugin.filter.ThresholdToSelection().convert(ip), b = roi.getBounds(); return { no: +k, roi: roi, x: o.x0 + b.x, y: o.y0 + b.y, w: wide, h: high };
	});
}
// A gray picture enlarged kx by ky times, with every object's outline in a color of its own, and its number in the mask where there is room for one
function colored(g, kx, ky, list) {
	var im = new Packages.ij.ImagePlus("", dimmed(larger(g, 1).resize(Math.max(1, Math.round(g.getWidth() * kx)), Math.max(1, Math.round(g.getHeight() * ky)), true))), ov = new Packages.ij.gui.Overlay(), font = new Packages.java.awt.Font("SansSerif", 1, 11);
	list.forEach(function (o) {
		var color = Packages.java.awt.Color.getHSBColor((o.no * 0.618) % 1, 0.85, 1), roi = Packages.ij.plugin.RoiScaler.scale(o.roi, kx, ky, false); roi.setLocation(kx * o.x, ky * o.y); roi.setStrokeColor(color); ov.add(roi); if (o.w * kx < 24 || o.h * ky < 16) return;
		var no = new Packages.ij.gui.TextRoi(kx * (o.x + o.w / 2) - 3 * ("" + o.no).length, ky * (o.y + o.h / 2) - 7, "" + o.no, font); no.setStrokeColor(color); ov.add(no);
	});
	im.setOverlay(ov); return im.flatten().getProcessor();
}
// What was found in one cell or field through its whole depth: from above and from the side on every frame, twelve at most,
// and plane by plane on the frame that holds the most, or on every frame of a cell named with --cells
function inDepth(res, c, name, mk, on, file) {
	var sel = saved(res, c, name, true); if (sel === null) return; on = Math.min(slot(on), sel.getNChannels()); var W = sel.getWidth(), H = sel.getHeight(), Z = mk.getNSlices(), T = mk.getNFrames(), cal = sel.getCalibration(), high = cal.pixelWidth > 0 && cal.pixelDepth > 0 ? +cal.pixelDepth / +cal.pixelWidth : 1, zs = []; for (var z = 1; z <= Z; z++) zs.push(z);
	function fit(one) { var k = Math.min(1, one / Math.max(W, H)), w = Math.max(1, Math.round(W * k)), h = Math.max(1, Math.round(H * k)); return { w: w, h: h, z: one / Math.max(w, h), row: Math.min(high * one / Math.max(W, H), one / Z) }; }
	function plane(z, t, f) { var ip = sel.getStack().getProcessor(sel.getStackIndex(on, z, t)); return f.w === W ? ip : ip.resize(f.w, f.h, true); }
	var a = fit(T > 1 ? 480 : 960), tiles = [], words = [], most = -1, full = 1, fs = T > 1 ? evenly(12, T) : [1], base = file.replace(/\.png$/, "");
	fs.forEach(function (t) {
		var top = null, side = new Packages.ij.process.FloatProcessor(a.w, Z), q = side.getPixels(); zs.forEach(function (z) {
			var ip = plane(z, t, a), p = ip.convertToFloat().getPixels(), N = a.w * a.h, at = (z - 1) * a.w; for (var i = 0; i < a.w; i++) q[at + i] = p[i]; for (i = a.w; i < N; i++) { var v = p[i], j = at + i % a.w; if (v > q[j]) q[j] = v; } if (top === null) top = ip.duplicate(); else top.copyBits(ip, 0, 0, Packages.ij.process.Blitter.MAX);
		});
		var up = bodies(mk, t, zs, a.w, a.h, false), g = toned([top, side], 5, 99.7), one = colored(g[0], a.z, a.z, up), two = colored(g[1], a.z, a.row, bodies(mk, t, zs, a.w, a.h, true)), both = new Packages.ij.process.ColorProcessor(one.getWidth(), one.getHeight() + 6 + two.getHeight()); both.setColor(Packages.java.awt.Color.WHITE); both.fill(); both.insert(one, 0, 0); both.insert(two, 0, one.getHeight() + 6);
		if (up.length > most) { most = up.length; full = t; } tiles.push(both); words.push((T > 1 ? "frame " + t + " of " + T + ": " : "") + up.length + " found" + (tiles.length === 1 ? ", from above and below it from the side" : ""));
	});
	for (var i = 0; i < tiles.length; i += 8) grid(tiles.slice(i, i + 8), words.slice(i, i + 8), Math.min(4, tiles.length), base + (tiles.length > 8 ? ", frames " + fs[i] + " to " + fs[Math.min(i + 7, fs.length - 1)] : "") + ".png");
	if (most < 1) return; var b = fit(480); (NAMED.length > 0 && T > 1 ? evenly(40, T) : [full]).forEach(function (t) {
		var held = zs.filter(function (z) { return +mk.getStack().getProcessor(mk.getStackIndex(1, z, t)).getStatistics().max > 0; }); if (held.length === 0) return; var from = Math.max(1, held[0] - 1), to = Math.min(Z, held[held.length - 1] + 1), at = evenly(16, to - from + 1).map(function (q) { return q + from - 1; });
		var gs = toned(at.map(function (z) { return plane(z, t, b); }), 5, 99.8); grid(gs.map(function (g, i) { return colored(g, b.z, b.z, bodies(mk, t, [at[i]], b.w, b.h, false)); }), at.map(function (z) { return viewName(mk, [z, t]); }), 4, base + ", planes" + (T > 1 ? " of frame " + t : "") + ".png");
	});
}
// A cell and what is around it, enlarged: plain, and with the lines that draw(picture, zoom, left, top) puts on it
function beside(base, g, draw, file) {
	var least = NAMED.length > 0 ? Math.round(Math.max(60, 1.4 * Math.max(g.w, g.h))) : 200, W = base.getWidth(), H = base.getHeight(), w = Math.min(W, Math.max(g.w, least)), h = Math.min(H, Math.max(g.h, least)), x0 = Math.max(0, Math.min(W - w, Math.round(g.x + g.w / 2 - w / 2))), y0 = Math.max(0, Math.min(H - h, Math.round(g.y + g.h / 2 - h / 2))), z = Math.max(1, Math.min(NAMED.length > 0 ? 16 : 8, Math.floor(1000 / Math.max(w, h))));
	var cut = part(base, x0, y0, w, h), two = new Packages.ij.process.ColorProcessor(w * z * 2 + 10, h * z); two.setColor(Packages.java.awt.Color.WHITE); two.fill(); two.insert(stretched(larger(cut, z), "").flatten().getProcessor(), 0, 0); two.insert(draw(cut, z, x0, y0).getProcessor(), w * z + 10, 0); new JF(file).getParentFile().mkdirs(); Packages.ij.IJ.saveAs(new Packages.ij.ImagePlus("", two), "PNG", file);
}
// A small part of one cell, much enlarged, plain and with what was found, to judge single spots, tubules and gaps. The place,
// the plane and the frame are where the image itself has the most detail inside the outline, never where something was found,
// so that every round of settings on the same outlines shows the same spot
function detail(res, c, g, on, name, file) {
	var mk = Packages.ij.IJ.openImage("" + g.file.getPath()), sel = saved(res, c, g.name, mk.getNSlices() > 1); if (sel === null) return; on = Math.min(slot(on), sel.getNChannels());
	var W = sel.getWidth(), H = sel.getHeight(), Z = sel.getNSlices(), T = sel.getNFrames(), best = null, most = -1, X = 0, Y = 0;
	function some(n, top) { var out = []; for (var i = 0; i < Math.min(n, top); i++) out.push(n <= top ? i + 1 : 1 + Math.round(i * (n - 1) / (top - 1))); return out; }
	function spread(ip, roi) { ip.setRoi(roi); var s = ip.getStatistics(); ip.resetRoi(); return s; }
	some(T, 8).forEach(function (t) { var e = edgeOf(sel, t); if (e === null) e = new Packages.ij.gui.Roi(new Packages.java.awt.Rectangle(0, 0, W, H)); some(Z, T > 1 ? 9 : 80).forEach(function (z) { var ip = sel.getStack().getProcessor(sel.getStackIndex(on, z, t)), s = +spread(ip, e).stdDev; if (best === null || s > best.s) best = { s: s, ip: ip, e: e, z: z, t: t }; }); });
	var side = Math.max(100, Math.min(200, Math.round(Math.max(W, H) / 3))); if (/Nucle/.test(name)) { var ws = centers(mk, Math.min(best.t, mk.getNFrames())).map(function (o) { return 2 * Math.sqrt(o.a / Math.PI); }); if (ws.length > 0) side = Math.max(side, Math.round(3 * share(ws, 0.5))); }
	var w = Math.min(W, side), h = Math.min(H, side), all = new Packages.ij.gui.ShapeRoi(best.e), step = Math.max(1, Math.floor(side / 4)), k = Math.max(1, Math.min(8, Math.floor(800 / Math.max(w, h))));
	for (var y = 0; y <= H - h; y += Math.max(1, Math.min(step, H - h - y || 1))) for (var x = 0; x <= W - w; x += Math.max(1, Math.min(step, W - w - x || 1))) { var in_ = new Packages.ij.gui.ShapeRoi(new Packages.ij.gui.Roi(new Packages.java.awt.Rectangle(x, y, w, h))).and(all), b = in_.getBounds(); if (b.width === 0 || b.height === 0) continue; var s = spread(best.ip, in_), v = s.stdDev * Math.sqrt(s.pixelCount / (w * h)); if (v > most) { most = v; X = x; Y = y; } }
	var cut = stretched(larger(part(best.ip, X, Y, w, h), k), "").flatten().getProcessor(), ov = new Packages.ij.gui.Overlay(), e = best.e.getBounds(), m = maskOn(mk, best.z, best.t), im = new Packages.ij.ImagePlus("", dimmed(cut)), cal = sel.getCalibration(); put(ov, best.e, k, e.x - X, e.y - Y, Packages.java.awt.Color.YELLOW); if (m !== null) put(ov, m, k, m.getBounds().x - X, m.getBounds().y - Y, Packages.java.awt.Color.MAGENTA); im.setOverlay(ov);
	grid([cut, im.flatten().getProcessor()], [w + " pixels wide" + (/^(µm|um|micron|microns|micrometer)$/i.test("" + cal.getUnit()) ? " = " + (w * cal.pixelWidth).toFixed(1) + " um" : ""), viewName(sel, [best.z, best.t])], 2, file);
}
// The cells named with --cells, each as the first three columns of a results table name it: condition/image/number
var NAMED = (FM[12] || "").split(";").map(function (q) { var m = /^\s*([^\/]+)\/(.+)\/(\d+)\s*$/.exec(q); return m === null ? "" : m[1] + "/Selection " + m[3] + " " + m[2].replace(/\//g, " - ") + ".zip"; }).filter(function (q) { return q !== ""; }), shownOf = {};
function named(c, name) { var yes = NAMED.indexOf(c + "/" + name) >= 0; if (yes) shownOf[c + "/" + name] = 1; return yes; }
// What a measurement found (its saved masks) drawn on the channel it was found on: cells yellow, objects magenta, and the cells
// it found nothing in orange. One
// picture of the whole image, at least twice its size, and a close-up of a middle-sized cell with and without the outlines.
// Of a stack the whole image is shown on the plane that holds most of what was found, of a series on such a frame
function objects(res, c, rows, P) {
	var imp = P.imp, stem = P.stem, ms = res.listFiles(), IJp = Packages.ij, k = Math.max(2, sizeOf(imp)), Y = Packages.java.awt.Color.YELLOW, M = Packages.java.awt.Color.MAGENTA; if (Math.max(imp.getWidth(), imp.getHeight()) > 2000) k = 1;
	for (var m = 0; m < ms.length; m++) {
		var sets = new JF(ms[m], "Masks").listFiles(); if (sets === null) continue;
		for (var q = 0; q < sets.length; q++) {
			var name = "" + sets[q].getName(), ch = /Channel([0-9]+)/.exec(name), of = FOUND_ON[name.replace(/_Fixed$/, "")], on = ch !== null ? +ch[1] : of ? of : /Nucle/.test(name) && FM_NUCLEI > 0 ? FM_NUCLEI : 0, got = [], sums = [], bare = []; if (on === 0) continue; // a mask of an earlier run, on a channel these settings don't name
			for (var s = 0; s < rows.length; s++) {
				var f = new JF(sets[q], c + "/" + rows[s][2]); if (!f.isFile()) { bare.push(rows[s]); continue; }
				var mk = IJp.IJ.openImage("" + f.getPath()); if (mk === null) continue; var Z = mk.getNSlices(), T = mk.getNFrames(), deep = Z > 1 || T > 1;
				if (deep) for (var t = 1; t <= T; t += Math.max(1, Math.floor(T / 40))) { if (!sums[t]) sums[t] = []; for (var z = 1; z <= Z; z++) sums[t][z] = (sums[t][z] || 0) + inked(mk.getStack().getProcessor(mk.getStackIndex(1, z, t))); }
				got.push({ file: f, name: rows[s][2], x: +rows[s][P.at], y: +rows[s][P.at + 1], w: mk.getWidth(), h: mk.getHeight(), deep: deep, planes: Z, mk: deep ? null : mk });
			}
			if (got.length + bare.length === 0) continue;
			var plane = 1, frame = 1, top = -1; sums.forEach(function (q, t) { var all = q.reduce(function (a, b) { return a + b; }, 0); if (all > top) { top = all; frame = t; } }); if (top >= 0) sums[frame].forEach(function (q, z) { if (q > (sums[frame][plane] || 0)) plane = z; });
			got.forEach(function (g) { var mk = g.mk === null ? IJp.IJ.openImage("" + g.file.getPath()) : g.mk; g.mk = null; g.edge = edgeOf(saved(res, c, g.name, false), frame); g.ex = g.x + (g.edge === null ? 0 : g.edge.getBounds().x); g.ey = g.y + (g.edge === null ? 0 : g.edge.getBounds().y); g.roi = maskOn(mk, plane, frame); var b = g.roi === null ? null : g.roi.getBounds(); g.rx = b === null ? 0 : g.x + b.x; g.ry = b === null ? 0 : g.y + b.y; });
			bare = bare.map(function (r) { var sel = saved(res, c, r[2], false), e = edgeOf(sel, frame); return sel === null ? null : { name: r[2], edge: e, x: +r[P.at] + (e === null ? 0 : e.getBounds().x), y: +r[P.at + 1] + (e === null ? 0 : e.getBounds().y) }; }).filter(function (b) { return b !== null; }); // a cell that was rejected since is still listed, and its file is gone
			if (got.length + bare.length === 0) continue;
			var through_ = got.some(function (g) { return g.planes > 1; }), on_ = !through_ && imp.getNSlices() > 1 ? P.flat || (P.flat = overDepth(imp)) : imp, base = on_.getStack().getProcessor(on_.getStackIndex(P.ch(on), Math.min(plane, on_.getNSlices()), Math.min(frame, on_.getNFrames()))).duplicate(), file = c + " - " + stem + " - " + name + ".png";
			if (NAMED.length > 0) { got = got.filter(function (g) { return named(c, g.name); }); bare = []; } else var stats = objectsSay(got, name, on, c + "/" + stem, [through_ ? "plane " + plane : "", imp.getNFrames() > 1 ? "frame " + frame : ""].filter(function (q) { return q !== ""; }).join(", "), imp, bare);
			var drawOf = function (got, bare) { return function (ip, z, dx, dy) { var ov = new IJp.gui.Overlay(); for (var i = 0; i < got.length; i++) { var g = got[i]; if (g.edge !== null) put(ov, g.edge, z, g.ex - dx, g.ey - dy, Y); if (g.roi !== null) put(ov, g.roi, z, g.rx - dx, g.ry - dy, M); } bare.forEach(function (b) { if (b.edge !== null) put(ov, b.edge, z, b.x - dx, b.y - dy, new Packages.java.awt.Color(255, 110, 0)); }); var im = new IJp.ImagePlus(stem, dimmed(stretched(larger(ip, z), stem).flatten().getProcessor())); im.setOverlay(ov); return im.flatten(); }; }, draw = drawOf(got, bare);
			if (NAMED.length > 0) { got.forEach(function (g) { var f = FM_WORK + "outlines/cells/" + c + " - " + g.name.replace(/\.zip$/, "") + " - " + name; if (g.planes > 1) inDepth(res, c, g.name, IJp.IJ.openImage("" + g.file.getPath()), on, f + " - depth.png"); if (g.deep) strip(res, c, g.name, IJp.IJ.openImage("" + g.file.getPath()), on, f + ".png"); else beside(base, g, draw, f + ".png"); detail(res, c, g, on, name, f + " - detail.png"); }); continue; }
			IJp.IJ.saveAs(draw(base, k, 0, 0), "PNG", FM_WORK + "outlines/" + file);
			var on2 = []; got.forEach(function (g) { if (g.edge !== null) on2.push([g.edge, g.ex, g.ey, Y]); if (g.roi !== null) on2.push([g.roi, g.rx, g.ry, M]); }); bare.forEach(function (b) { if (b.edge !== null) on2.push([b.edge, b.x, b.y, new Packages.java.awt.Color(255, 110, 0)]); }); small(name, stretched(base.duplicate(), stem).flatten().getProcessor(), 1, c + " - " + stem, on2);
			var cells_ = got.map(function (g) { return g.edge === null ? null : [g.ex, g.ey, g.edge.getBounds()]; }).concat(bare.map(function (b) { return b.edge === null ? null : [b.x, b.y, b.edge.getBounds()]; })).filter(function (q) { return q !== null; }).map(function (q) { return { x: q[0] + q[2].width / 2, y: q[1] + q[2].height / 2, w: q[2].width, h: q[2].height }; }), Tn = imp.getNFrames();
			if (Tn < 2) toApprove(name, c, stem, through_ ? ", plane " + plane : "", base, cells_, draw);
			else if (!(ASKED[name] && ASKED[name][c])) [1, frame === 1 ? Tn : frame].forEach(function (t) { // its first frame too, which shows whether things are found before there are any
				if (t === frame) { toApprove(name, c, stem, ", frame " + t, base, cells_, draw); return; }
				var then = got.map(function (g) { var e = edgeOf(saved(res, c, g.name, false), t), m = maskOn(IJp.IJ.openImage("" + g.file.getPath()), plane, t), b = m === null ? null : m.getBounds(), n = e === null ? null : e.getBounds(); return { edge: e, ex: g.x + (n === null ? 0 : n.x), ey: g.y + (n === null ? 0 : n.y), roi: m, rx: b === null ? 0 : g.x + b.x, ry: b === null ? 0 : g.y + b.y }; });
				toApprove(name, c, stem, ", frame " + t, on_.getStack().getProcessor(on_.getStackIndex(P.ch(on), Math.min(plane, on_.getNSlices()), t)).duplicate(), cells_, drawOf(then, bare));
			});
			if (got.length === 0) continue; // no cell of this image has any
			var mid = got.slice().sort(function (a, b) { return a.w * a.h - b.w * b.h; })[Math.floor(got.length / 2)];
			if (mid.deep) strip(res, c, mid.name, IJp.IJ.openImage("" + mid.file.getPath()), on, FM_WORK + "outlines/close-ups/" + file); else beside(base, mid, draw, FM_WORK + "outlines/close-ups/" + file);
			detail(res, c, mid, on, name, FM_WORK + "outlines/details/" + file); if (mid.planes > 1) inDepth(res, c, mid.name, IJp.IJ.openImage("" + mid.file.getPath()), on, FM_WORK + "outlines/depth/" + file);
			if (imp.getNFrames() > 1) events(res, c, name, on, got, stats, P);
		}
	}
}
// Rows added to a table in outlines/, its cells named as in FluoroMAP's results
function table(file, head, rows) {
	var f = new JF(FM_WORK + "outlines/" + file), fresh = !f.isFile(), w = new Packages.java.io.OutputStreamWriter(new Packages.java.io.FileOutputStream(f, true), "UTF-8"); if (fresh) w.write(head + "\n");
	rows.forEach(function (r) { w.write(r.map(function (q) { q = "" + q; return /[",]/.test(q) ? '"' + q.replace(/"/g, '""') + '"' : q; }).join(",") + "\n"); }); w.close();
}
// How many objects a mask holds, and, over time, how far they move, which is what object tracking has to be told
function objectsSay(got, name, on, where, drawn, imp, bare) {
	var sum = [], each = [], all = { widths: [], steps: [] }, um = 0; got.forEach(function (g) {
		var mk = Packages.ij.IJ.openImage("" + g.file.getPath()), t = tally(mk), cal = mk.getCalibration(); if (/^(µm|um|micron|microns|micrometer)$/i.test("" + cal.getUnit())) um = +cal.pixelWidth; t.frames.forEach(function (f, i) { sum[f] = (sum[f] || 0) + t.n[i]; }); each.push(t.n[0]); all.widths = all.widths.concat(t.widths); all.steps = all.steps.concat(t.steps);
	});
	var T = imp.getNFrames(), jump = 0, when = 0, wide = all.widths.length > 0 ? share(all.widths, 0.5) : 0, line = "OBJECTS " + where + ", " + name + " on channel " + on + ": "; for (var f = 2; f <= T; f++) if (sum[f] !== undefined && sum[f - 1] !== undefined && Math.abs(sum[f] - sum[f - 1]) > jump) { jump = Math.abs(sum[f] - sum[f - 1]); when = f; }
	each.sort(function (a, b) { return a - b; }); var none = each.filter(function (q) { return q === 0; }).length;
	if (got.length === 0) line += "nothing in this image";
	else if (T > 1 && /_Fixed$/.test(name)) line += sum[1] + ", the same mask on every frame";
	else if (T > 1) line += (T <= 24 ? "on each frame " + evenly(T, T).map(function (f) { return sum[f]; }).join(", ") : sum[1] + " on the first frame, " + sum[T] + " on the last. outlines/Objects per frame.csv has them all") + (when > 0 ? ". The largest change from one frame to the next is " + jump + ", at frame " + when : "");
	else line += sum[1] + (got.length > 1 ? " in " + got.length + " selections, " + each[0] + " to " + each[each.length - 1] + " in each" + (none > 0 ? ", none in " + none : "") : " in one selection");
	if (T > 1 && got.length > 0) { var cut = where.indexOf("/"), rows = []; sum.forEach(function (v, f) { rows.push([name, where.slice(0, cut), where.slice(cut + 1), f, v]); }); table("Objects per frame.csv", "Mask,Condition,Image,Frame,Objects", rows); }
	if (bare.length > 0) {
		line += ". " + bare.length + " of " + (got.length + bare.length) + " cells have none. They are drawn in orange and listed in outlines/Nothing found.csv";
		var at = where.indexOf("/"); table("Nothing found.csv", "Mask,Condition,Image,Selection", bare.map(function (b) { var m = /^Selection (\d+) /.exec("" + b.name); return [name, where.slice(0, at), where.slice(at + 1), m === null ? ("" + b.name).replace(/\.zip$/, "") : m[1]]; }));
	}
	say(line + (wide > 0 ? ". The middle one is " + (um > 0 ? (wide * um).toFixed(wide * um < 10 ? 1 : 0) + " um" : wide.toFixed(0) + " px") + " wide" : "") + (drawn !== "" && got.length > 0 ? ". Drawn on " + drawn : ""));
	var gap = gapOf(imp); if (T > 1 && um > 0 && gap > 0 && all.steps.length >= 50 && !/Mito|^Nuclear_Mask|_Fixed$/.test(name)) {
		var far = share(all.steps, 0.99) * um, reach = 1.5 * far, own = 1.25 * wide * um, speed = function (r) { return "SpeedUmPerS=" + (+(r / gap).toPrecision(2)); };
		say("MOVES " + where + ", " + name + ": from one frame to the next the middle one moves " + (share(all.steps, 0.5) * um).toPrecision(2) + " um, and 99 of 100 less than " + far.toPrecision(2) + " um. This is for object tracking only: to follow them by nearest, look 1.5 times that far: " + speed(reach) + (/Many_Nuclei/.test(name) && own > reach ? ". To count divisions, look 1.25 nucleus widths far: " + speed(own) : ""));
	}
	return { wide: wide, um: um };
}
// What object tracking counted as a split, a join or a division: up to 24 of an image, each from two frames before to two
// after, plain and with the mask's outlines. A mask that cuts one object in two makes a false one, and only a look tells
function events(res, c, name, on, got, stats, P) {
	var dirs = files(res).filter(function (d) { return ("" + d.getName()).indexOf("_Measurement - Object_Tracking") === 0 && ("" + d.getName()).indexOf(name) > 0; }), imp = P.imp, T = imp.getNFrames(), Zs = imp.getNSlices(), IJp = Packages.ij; if (stats.um === 0 || stats.wide === 0) return;
	dirs.forEach(function (d) {
		var csv = files(d).filter(function (f) { return / Events\.csv$/.test("" + f.getName()); })[0]; if (!csv) return;
		var L = slurp("" + csv.getPath()).split(/\r?\n/), H = L[0].split(","), col = function (n) { return H.indexOf(n); }, hits = [], kinds = {};
		L.slice(1).forEach(function (l) { var q = l.split(","); if (q.length !== H.length || +q[col("Event_Counted")] !== 1) return; got.forEach(function (g) { var end = " " + c + " " + g.name.replace(/\.zip$/, ""); if (q[0].slice(-end.length) === end) { hits.push({ g: g, no: q[col("Event_Number")], f: +q[col("Frame")], x: +q[col("Centroid_X_um")] / stats.um, y: +q[col("Centroid_Y_um")] / stats.um }); var k = { Division: "divisions", Fission: "splits", Fusion: "joins" }[q[col("Event_Type")]]; kinds[k] = (kinds[k] || 0) + 1; hits[hits.length - 1].now = k === "joins" ? "now one" : "now two"; } }); });
		if (hits.length === 0) return; var many = Math.min(24, hits.length), side = Math.round(Math.min(imp.getWidth(), imp.getHeight(), Math.max(40, 5 * stats.wide))), z = 150 / side, open = {}, tiles = [], words = [], page = 0, base = "outlines/events/" + c + " - " + P.stem + " - " + name;
		for (var i = 0; i < many; i++) {
			var e = hits[many < 2 ? 0 : Math.round(i * (hits.length - 1) / (many - 1))], x = Math.round(Math.max(0, Math.min(imp.getWidth() - side, e.x - side / 2))), y = Math.round(Math.max(0, Math.min(imp.getHeight() - side, e.y - side / 2))), key = "" + e.g.file.getPath(), mk = open[key] || (open[key] = IJp.IJ.openImage(key)), fs = [e.f - 2, e.f - 1, e.f, e.f + 1, e.f + 2].filter(function (f) { return f >= 1 && f <= T; });
			var plain = toned(fs.map(function (f) { return part(planes(imp, P.ch(on), f), x, y, side, side); }), 0.2, 99.7).map(function (g) { return larger(g, 1).resize(150, 150, true); }), blank = new IJp.process.ColorProcessor(150, 150), drawn = plain.map(function (g, j) {
				var ov = new IJp.gui.Overlay(), m = planes(mk, 1, fs[j]), all = m.createProcessor(side, side); all.insert(m, e.g.x - x, e.g.y - y); var r = rimOf(all); if (r !== null) put(ov, r, z, r.getBounds().x, r.getBounds().y, Packages.java.awt.Color.MAGENTA); var im = new IJp.ImagePlus("", dimmed(g)); im.setOverlay(ov); return im.flatten().getProcessor();
			});
			[0, 1].forEach(function (w) { for (var j = 0; j < 5; j++) { var p = (w === 0 ? plain : drawn)[j]; tiles.push(p === undefined ? blank : w === 0 ? new IJp.ImagePlus("", p).flatten().getProcessor() : p); words.push(p === undefined ? "" : (w === 0 && j === 0 ? "no. " + e.no + ", frame " : "") + fs[j] + (fs[j] === e.f ? ", " + e.now : "")); } });
			if (tiles.length === 120 || i === many - 1) { grid(tiles, words, 10, FM_WORK + base + " " + (++page) + ".png"); tiles = []; words = []; }
		}
		say("EVENTS " + c + "/" + P.stem + ", " + name + ": " + Object.keys(kinds).map(function (k) { return kinds[k] + " " + k; }).join(" and ") + " counted, " + many + " of them drawn in outlines/events/. Count how many are real before you report the number");
	});
}
function files(d) { var a = d.listFiles(), out = []; for (var i = 0; a !== null && i < a.length; i++) out.push(a[i]); return out; }
function planes(imp, ch, f) { var out = null; for (var z = 1; z <= imp.getNSlices(); z++) { var ip = imp.getStack().getProcessor(imp.getStackIndex(ch, z, f)); if (out === null) out = ip.duplicate(); else out.copyBits(ip, 0, 0, Packages.ij.process.Blitter.MAX); } return out; }
// Small cells can't be judged on a picture of the whole image: the place with the most outlines, enlarged, plain and with them
function closeup(rgb, k, cells, file) {
	var IJp = Packages.ij, ws = cells.map(function (c) { return c.w; }).sort(function (a, b) { return a - b; }), typ = ws[Math.floor(ws.length / 2)]; if (typ * k >= 150) return;
	var W = rgb.getWidth() / k, H = rgb.getHeight() / k, side = Math.floor(Math.min(W, H, Math.max(80, typ * 9))), at = null, most = 0;
	for (var i = 0; i < cells.length; i++) {
		var x0 = Math.floor(Math.max(0, Math.min(W - side, cells[i].x + cells[i].w / 2 - side / 2))), y0 = Math.floor(Math.max(0, Math.min(H - side, cells[i].y + cells[i].h / 2 - side / 2))), n = 0;
		for (var j = 0; j < cells.length; j++) { var cx = cells[j].x + cells[j].w / 2 - x0, cy = cells[j].y + cells[j].h / 2 - y0; if (cx > 0 && cy > 0 && cx < side && cy < side) n++; }
		if (n > most) { most = n; at = [x0, y0]; }
	}
	var z = 760 / side, ov = new IJp.gui.Overlay(), cut = rgb.duplicate(); cut.setRoi(at[0] * k, at[1] * k, side * k, side * k); cut = cut.crop(); cut.setInterpolationMethod(1); cut = cut.resize(760, 760);
	for (i = 0; i < cells.length; i++) { var c = cells[i]; if (c.x + c.w > at[0] && c.y + c.h > at[1] && c.x < at[0] + side && c.y < at[1] + side) put(ov, c.roi, z, c.x - at[0], c.y - at[1], Packages.java.awt.Color.YELLOW); }
	var with_ = new IJp.ImagePlus("", cut.duplicate()); with_.setOverlay(ov); var two = new IJp.process.ColorProcessor(1530, 760); two.setColor(Packages.java.awt.Color.WHITE); two.fill(); two.insert(cut, 0, 0); two.insert(with_.flatten().getProcessor(), 770, 0);
	new JF(FM_WORK + "outlines/close-ups").mkdirs(); IJp.IJ.saveAs(new IJp.ImagePlus("", two), "PNG", FM_WORK + "outlines/close-ups/" + file);
}
// Four frames of a series with the outlines on each, to see whether cells or the whole field move out of them
function through(P, cells, file) {
	var imp = P.imp, W = imp.getWidth(), H = imp.getHeight(), z = Math.min(4, 760 / Math.max(W, H)), at = views(imp);
	var tiles = grays(imp, P.ch(FM_CHANNEL), 0.2, 99.7, at).map(function (g, i) {
		var ov = new Packages.ij.gui.Overlay(); cells.forEach(function (c) { var r = c.sel === null ? c.roi : edgeOf(c.sel, at[i][1]), b = r.getBounds(); put(ov, r, z, c.X + b.x, c.Y + b.y, Packages.java.awt.Color.YELLOW); });
		var im = new Packages.ij.ImagePlus("", larger(g, 1).resize(Math.round(W * z), Math.round(H * z), true)); im.setOverlay(ov); return im.flatten().getProcessor();
	});
	grid(tiles, at.map(function (v) { return viewName(imp, v); }), 2, file);
}
// The pictures of a brief, for make_brief.py. A line of its plan has a name for the pictures, a cell by condition, image and number
// (or #number, an object of its mask), the frames to show, and for each measurement the channels measured, "=", and the folder of
// the mask found there. Drawn are the whole image with every outline, and the cell enlarged, plain and with what was found. All
// conditions have one scale, and each channel one brightness range, so they can be compared by eye
function forBrief(res, by, order) {
	var IJp = Packages.ij, C = Packages.java.awt.Color, Box = Packages.java.awt.Rectangle, to = FM_WORK + "brief/", jobs = [], reach = {}, list = [], plan = [], last = "", P = null; new JF(to).mkdirs(); IJp.io.FileSaver.setJpegQuality(90);
	function micron(cal) { return /^(µm|um|micron|microns|micrometer)$/i.test("" + cal.getUnit()) ? +cal.pixelWidth : 0; }
	function save(cp, um, file) { // um: how wide one of its pixels is, for a scale bar
		var w = cp.getWidth(), h = cp.getHeight(), len = um > 0 ? [2000, 1000, 500, 200, 100, 50, 20, 10, 5, 2, 1, 0.5].filter(function (b) { return b / um <= w * 0.3; })[0] : 0;
		if (len > 0) { var px = Math.round(len / um), says = len + " \u00b5m", size = Math.max(14, Math.round(w / 30)); cp.setAntialiasedText(true); cp.setFont(new Packages.java.awt.Font("SansSerif", 1, size)); var tw = cp.getStringWidth(says), wide = Math.max(px, tw) + 20, high = size + 26; cp.setColor(new C(0, 0, 0)); cp.setRoi(w - wide - 10, h - high - 10, wide, high); cp.multiply(0.35); cp.resetRoi(); cp.setColor(C.WHITE); cp.setRoi(w - 10 - Math.round((wide + px) / 2), h - 24, px, 6); cp.fill(); cp.resetRoi(); cp.drawString(says, w - 10 - Math.round((wide + tw) / 2), h - 28); }
		new IJp.io.FileSaver(new IJp.ImagePlus("", / - whole\.jpg$/.test(file) ? cp : fitted(cp))).saveAsJpeg(to + file);
	}
	function lined(ip, z, lines) { var ov = new IJp.gui.Overlay(), im = new IJp.ImagePlus("", ip); lines.forEach(function (l) { put(ov, l[0], z, l[1], l[2], l[3]); ov.get(ov.size() - 1).setStrokeWidth(l[4]); }); im.setOverlay(ov); return im.flatten().getProcessor(); }
	function on(m, z, t) { return m.getStack().getProcessor(m.getStackIndex(1, Math.min(z, m.getNSlices()), Math.min(t, m.getNFrames()))); }
	function ink(ip) { var f = ip.duplicate().convertToFloat(); f.multiply(255); f.max(255); return f.convertToByte(false); } // white where a mask holds an object
	function mean(ip) { return +ip.getStatistics().mean; }
	function thick(ip) { var a = mean(ip), e = ip.duplicate(); e.filter(3); var rim = a - mean(e); return rim > 0 ? 2 * a / rim : 0; } // about how wide the objects are, from their area and their edge
	function object(m, n) { // where object n of a mask is largest: its box, plane and frame
		var got = null; for (var t = 1; t <= m.getNFrames(); t++) for (var z = 1; z <= m.getNSlices(); z++) { var ip = on(m, z, t).duplicate(); if (+ip.getStatistics().max < n) continue; ip.setThreshold(n, n, 2); var r = new IJp.plugin.filter.ThresholdToSelection().convert(ip); if (r === null) continue; var a = +r.getStatistics().area; if (got === null || a > got.a) got = { a: a, roi: r, box: r.getBounds(), z: z, t: t }; } return got;
	}
	function bleached(e, T) { return [e, e + 1, e + 1 + Math.round((T - e - 1) / 3), T].filter(function (f, i, all) { return f <= T && all.indexOf(f) === i; }); } // the last frame before the bleach, the first after it, and two as the signal comes back
	function open(dir, c, name) { var f = dir === "" ? null : new JF(dir, c + "/" + name); return f !== null && f.isFile() ? IJp.IJ.openImage("" + f.getPath()) : null; }
	// first what every cell needs, for the scale
	slurp(FM[14]).split(/\r?\n/).forEach(function (l) {
		var q = l.split("\t"), one = null, row; if (q.length < 6) return; var key = order.filter(function (o) { var p = o.split("|"); return p[0] === q[1] && p[1].replace(/\.[^.]*$/, "") === safe(q[2]); })[0], layers = q.slice(5).map(function (v) { var i = v.indexOf("="); return { ch: v.substring(0, i).split(",").map(Number), dir: v.substring(i + 1) }; });
		if (key !== undefined && q[3].charAt(0) === "#") for (var i = 0; i < by[key].length && one === null; i++) { var m = open(layers[0].dir, q[1], by[key][i][2]); if (m !== null) one = object(m, +q[3].substring(1)); if (one !== null) row = by[key][i]; }
		else if (key !== undefined) row = by[key].filter(function (r) { return ("" + r[2]).indexOf("Selection " + q[3] + " ") === 0; })[0];
		if (row === undefined) { say("PROBLEM  " + q[1] + "/" + q[2] + "/" + q[3] + " is not among the saved outlines"); return; }
		var sel = saved(res, q[1], row[2], false), cap = 1e9, T = sel === null ? 1 : sel.getNFrames(), fs = T < 2 ? [1] : q[4].charAt(0) === "x" ? bleached(+q[4].substring(1), T) : one !== null ? [one.t] : views(sel).map(function (v) { return v[1]; });
		layers.forEach(function (y) { y.mk = open(y.dir, q[1], row[2]); y.z = one !== null ? one.z : 1; if (y.mk === null) return; var top = -1; for (var z = 1; z <= y.mk.getNSlices(); z++) { var n = 0; fs.forEach(function (t) { n += inked(on(y.mk, z, t)); }); if (one === null && n > top || one !== null && z === one.z) { top = n; y.z = z; } }
			var w = 0; fs.forEach(function (t) { w = Math.max(w, thick(ink(on(y.mk, y.z, t)))); }); if (w > 0 && one === null) cap = Math.min(cap, Math.max(200, 110 * w)); });
		plan.push({ need: Math.max(120, one !== null ? 5 * Math.max(+one.box.width, +one.box.height) : 1.5 * Math.max(+row[5], +row[6])), cap: cap, um: sel === null ? 0 : micron(sel.getCalibration()), id: q[0], c: q[1], key: key, row: row, sel: sel, fs: fs, layers: layers, one: one });
	});
	var real = plan.every(function (p) { return p.um > 0; }), wide = 0, least = 1e30; plan.forEach(function (p) { p.unit = real ? p.um : 1; wide = Math.max(wide, p.need * p.unit); least = Math.min(least, p.cap * p.unit); }); wide = Math.min(wide, least); // in micrometres when every image says how large its pixels are
	function usual(p, w, h) { // in a cell too large for the picture, the part whose share of finds comes closest to the whole cell's
		var y = p.layers.filter(function (v) { return v.mk !== null; })[0], t = p.fs[Math.floor(p.fs.length / 2)], area = new IJp.process.ByteProcessor(p.sel.getWidth(), p.sel.getHeight()), e = edgeOf(p.sel, t), W = area.getWidth(), H = area.getHeight(), tries = []; area.setValue(255); if (e === null) area.fill(); else area.fill(e); w = Math.min(w, W); h = Math.min(h, H);
		var dots = y === undefined ? area : ink(on(y.mk, y.z, t)), all = mean(dots) / Math.max(mean(area), 1e-9), step = Math.max(1, Math.round(Math.max(w, h) / 4)), at = function (n, most) { var out = []; for (var i = 0; i < most; i += step) out.push(i); out.push(most); return out; };
		at(0, H - h).forEach(function (v) { at(0, W - w).forEach(function (u) { area.setRoi(u, v, w, h); dots.setRoi(u, v, w, h); var s = mean(area); tries.push([u, v, s, Math.abs(mean(dots) / Math.max(s, 1e-9) - all)]); }); }); area.resetRoi(); dots.resetRoi();
		var full = 0; tries.forEach(function (v) { full = Math.max(full, v[2]); }); return tries.filter(function (v) { return v[2] >= 0.75 * full; }).sort(function (a, b) { return a[3] - b[3] || b[2] - a[2]; })[0];
	}
	plan.forEach(function (p) {
		if (p.key !== last) { P = picture(res, p.c, p.key.split("|")[1]); last = p.key; } if (P === null) { say("PROBLEM  the image of " + p.key.replace("|", "/") + " could not be opened"); return; }
		var imp = P.imp, W = imp.getWidth(), H = imp.getHeight(), T = imp.getNFrames(), Z = imp.getNSlices(), X = +p.row[P.at], Y = +p.row[P.at + 1], cw = +p.row[5], ch = +p.row[6], um = p.um, side = Math.round(wide / p.unit), w = Math.min(W, side), h = Math.min(H, side), some = p.one === null && Math.max(cw, ch) > side, mid = p.one !== null ? [X + p.one.box.x + p.one.box.width / 2, Y + p.one.box.y + p.one.box.height / 2] : [X + cw / 2, Y + ch / 2];
		if (some) { var u = usual(p, w, h); mid = [X + u[0] + Math.min(w, cw) / 2, Y + u[1] + Math.min(h, ch) / 2]; } var x0 = Math.max(0, Math.min(W - w, Math.round(mid[0] - w / 2))), y0 = Math.max(0, Math.min(H - h, Math.round(mid[1] - h / 2))), all = [], cells = p.fs.map(function () { return []; }), hits = [];
		by[p.key].forEach(function (r) {
			var x = +r[P.at], y = +r[P.at + 1], s = r === p.row ? p.sel : saved(res, p.c, r[2], false), e = edgeOf(s, p.fs[0]); if (e === null) return; all.push([e, x + e.getBounds().x, y + e.getBounds().y, C.YELLOW, 1.6]); if (x >= x0 + w || y >= y0 + h || x + +r[5] <= x0 || y + +r[6] <= y0) return;
			hits.push([r, x, y]); p.fs.forEach(function (t, i) { var a = edgeOf(s, t); if (a !== null) cells[i].push([a, x + a.getBounds().x - x0, y + a.getBounds().y - y0, C.YELLOW, r === p.row && p.one === null ? 3.6 : 1.5]); if (r === p.row && p.one !== null && t === p.one.t) cells[i].push([p.one.roi, x + p.one.box.x - x0, y + p.one.box.y - y0, C.MAGENTA, 4]); });
		});
		// the whole image, as its outlines were judged
		var k = 1200 / Math.max(W, H), one = flat(imp), base = gray(one, P.ch(FM_CHANNEL), 0.2, 99.7), blue = base.duplicate(); if (FM_NUCLEI > 0 && FM_NUCLEI !== FM_CHANNEL) { var n = gray(one, P.ch(FM_NUCLEI), 60, 99.5); n.multiply(0.45); blue.copyBits(n, 0, 0, 3); }
		base = larger(base, 1).resize(Math.round(W * k), Math.round(H * k), true); blue = larger(blue, 1).resize(Math.round(W * k), Math.round(H * k), true); var rgb = new IJp.process.ColorProcessor(base.getWidth(), base.getHeight()); rgb.setRGB(base.getPixels(), base.getPixels(), blue.getPixels());
		var boxed = Math.max(w, h) < 0.8 * Math.max(W, H); if (boxed) all.push([new IJp.gui.Roi(new Box(0, 0, w, h)), x0, y0, C.WHITE, 3]); save(lined(rgb, k, all), um / k, p.id + " - whole.jpg"); list.push([p.id, "whole", 0, "", 0, p.fs[0], p.id + " - whole.jpg", "", by[p.key].length, Z, T, boxed ? 1 : 0, some ? 1 : 0, gapOf(imp)]);
		p.layers.forEach(function (y, j) {
			var deep = y.mk !== null && y.mk.getNSlices() > 1, plane = deep ? y.z : 0;
			if (y.mk === null && y.ch.length > 1 && Z > 1) { var sums = []; y.ch.forEach(function (n) { var v = [], top = 1e-9; for (var z = 1; z <= Z; z++) { v.push(0); p.fs.forEach(function (t) { var ip = imp.getStack().getProcessor(imp.getStackIndex(P.ch(n), z, t)); ip.setRoi(X, Y, cw, ch); v[z - 1] += mean(ip); ip.resetRoi(); }); top = Math.max(top, v[z - 1]); } v.forEach(function (q, i) { sums[i] = (sums[i] || 0) + q / top; }); }); plane = 1 + sums.indexOf(Math.max.apply(null, sums)); } // two stains in one projection seem to overlap where one lies above the other
			var from = plane > 0 ? imp : overDepth(imp), finds = p.fs.map(function () { return []; });
			hits.forEach(function (q) { var m = q[0] === p.row ? y.mk : open(y.dir, p.c, q[0][2]); if (m === null) return; p.fs.forEach(function (t, i) { var o = maskOn(m, Math.max(1, plane), t); if (o !== null) finds[i].push([o, q[1] + o.getBounds().x - x0, q[2] + o.getBounds().y - y0, C.MAGENTA, 1.6]); }); });
			y.ch.forEach(function (n) { p.fs.forEach(function (t, i) {
				var ip = from.getStack().getProcessor(from.getStackIndex(Math.min(P.ch(n), from.getNChannels()), Math.min(Math.max(1, plane), from.getNSlices()), t)), v = ip.duplicate().convertToFloat().getPixels(), cut = part(ip, x0, y0, w, h).convertToFloat(), q = cut.duplicate().getPixels(); if (cut === ip) cut = cut.duplicate(); Packages.java.util.Arrays.sort(v); Packages.java.util.Arrays.sort(q);
				var r = n + (plane > 0 ? "z" : ""), R = reach[r] || (reach[r] = [1e30, -1e30]); R[0] = Math.min(R[0], v[Math.floor(v.length * 0.01)]); R[1] = Math.max(R[1], q[Math.floor((q.length - 1) * 0.998)]); jobs.push({ id: p.id, m: j + 1, n: n, t: t, r: r, cut: cut, lines: cells[i].concat(finds[i]), um: um, z: plane, Z: Z, T: T, some: some ? 1 : 0, found: finds[i].length, gap: gapOf(imp), unit: p.unit });
			}); });
		});
	});
	// a picture that shows less than the widest one is drawn at the same scale, with white beside it
	var full = 0; jobs.forEach(function (j) { full = Math.max(full, j.cut.getWidth() * j.unit); }); function fitted(ip) { if (ip.getWidth() >= 758) return ip; var to = new IJp.process.ColorProcessor(760, ip.getHeight()); to.setColor(C.WHITE); to.fill(); to.insert(ip, 0, 0); return to; }
	var pairs = {}, name = function (j, what) { return j.id + "." + j.m + " - " + what + (j.T > 1 ? " - frame " + j.t : ""); }; jobs.forEach(function (j) {
		var r = reach[j.r], g = j.cut, z = 760 * j.unit / full; g.setMinAndMax(r[0], Math.max(r[1], r[0] + 1e-6)); g = larger(g.convertToByte(true), 1).resize(Math.round(g.getWidth() * z), Math.round(g.getHeight() * z), true); var base = name(j, "channel " + j.n);
		save(new IJp.ImagePlus("", g).flatten().getProcessor(), j.um / z, base + ".jpg"); save(lined(g, z, j.lines), j.um / z, base + " - outlined.jpg"); list.push([j.id, "cell", j.m, j.n, j.z, j.t, base + ".jpg", base + " - outlined.jpg", j.found, j.Z, j.T, 0, j.some, j.gap]); var key = j.id + "|" + j.m + "|" + j.t; (pairs[key] = pairs[key] || []).push([g, j, z]);
	});
	Object.keys(pairs).forEach(function (key) { // two channels measured against each other, in one picture: magenta and green, and white where both are bright
		var two = pairs[key], a = two[0], j = a[1]; if (two.length !== 2) return; var cp = new IJp.process.ColorProcessor(a[0].getWidth(), a[0].getHeight()), base = name(j, "both"); cp.setRGB(a[0].getPixels(), two[1][0].getPixels(), a[0].getPixels());
		save(lined(cp, a[2], j.lines), j.um / a[2], base + ".jpg"); list.push([j.id, "both", j.m, j.n + "," + two[1][1].n, j.z, j.t, base + ".jpg", "", j.found, j.Z, j.T, 0, j.some, j.gap]);
	});
	var w = new Packages.java.io.OutputStreamWriter(new Packages.java.io.FileOutputStream(to + "pictures.txt"), "UTF-8"); list.forEach(function (l) { w.write(l.join("\t") + "\n"); }); w.close(); say("BRIEF " + list.length + " pictures drawn");
}
// Every saved selection drawn on its image, the nuclei tinted blue: one picture with lines, and one in filled/ with every
// cell colored in, since a gap that cells enclose looks like a cell when only lines are drawn
function outlines() {
	var res = null, kids = new JF(FM_EXP).listFiles();
	for (var i = 0; i < kids.length; i++) if (("" + kids[i].getName()).indexOf("_FluoroMAP Results") === 0) res = kids[i];
	var csv = res === null ? null : new JF(res, "_FluoroMAP Documentation/Diagnostics/Cell positions.csv");
	if (csv === null || !csv.isFile()) { say("OUTLINES none: no selections were saved"); return; }
	var rows = slurp("" + csv.getPath()).split(/\r?\n/), by = {}, order = [], areas = [], um = 0, near = [], nearAt = [];
	var on_ = {}, disk = function (dir, q) { var k = dir + "|" + q; return on_[k] === undefined ? (on_[k] = real(dir, q)) : on_[k]; }, kept = ["Individual Selections", "Timecourse Selections", "FRAP Series"];
	for (i = 1; i < rows.length; i++) { var f = rows[i].split(","); if (f.length < 5) continue; f[0] = disk(FM_EXP, f[0]); if (f[2].indexOf("_") >= 0) kept.some(function (d) { var got = real(new JF(res, f[0] + "/" + d), f[2]), yes = new JF(res, f[0] + "/" + d + "/" + got).isFile(); if (yes) f[2] = got; return yes; }); var key = f[0] + "|" + f[1]; if (!by[key]) { by[key] = []; order.push(key); } by[key].push(f); }
	order.sort(byName); if ((FM[14] || "") !== "") { forBrief(res, by, order); return; } if (NAMED.length === 0) new JF(FM_WORK + "outlines/filled").mkdirs();
	for (var o = 0; o < order.length; o++) {
		var c = order[o].split("|")[0], im = order[o].split("|")[1]; if (NAMED.length > 0 && !by[order[o]].some(function (r) { return named(c, r[2]); })) continue; var P = picture(res, c, im); if (P === null) { say("OUTLINES could not open " + im); continue; }
		if (NAMED.length > 0) {
			var top_ = overDepth(P.imp), on0 = top_.getStack().getProcessor(top_.getStackIndex(P.ch(FM_CHANNEL), 1, 1)); by[order[o]].forEach(function (r) { if (!named(c, r[2])) return; var e = edgeOf(saved(res, c, r[2], false), 1); if (e === null) { say("PROBLEM  " + c + "/" + r[2] + " has no saved outline"); return; }
				beside(on0, { x: +r[P.at], y: +r[P.at + 1], w: +r[5], h: +r[6] }, function (ip, z, dx, dy) { var ov = new Packages.ij.gui.Overlay(), i = new Packages.ij.ImagePlus("", dimmed(stretched(larger(ip, z), "").flatten().getProcessor())); put(ov, e, z, +r[P.at] + e.getBounds().x - dx, +r[P.at + 1] + e.getBounds().y - dy, Packages.java.awt.Color.YELLOW); i.setOverlay(ov); return i.flatten(); }, FM_WORK + "outlines/cells/" + c + " - " + ("" + r[2]).replace(/\.zip$/, "") + " - channel " + FM_CHANNEL + ".png"); });
			objects(res, c, by[order[o]], P); continue;
		}
		var stem = P.stem, imp = flat(P.imp), k = sizeOf(imp), g = gray(imp, P.ch(FM_CHANNEL), 0.2, 99.7), blue = g.duplicate(), ov = new Packages.ij.gui.Overlay(), full = new Packages.ij.gui.Overlay(), n = 0;
		if (FM_NUCLEI > 0 && FM_NUCLEI !== FM_CHANNEL) { var u = gray(imp, P.ch(FM_NUCLEI), 60, 99.5); u.multiply(0.45); blue.copyBits(u, 0, 0, 3); }
		g = larger(g, k); blue = larger(blue, k); var rgb = new Packages.ij.process.ColorProcessor(g.getWidth(), g.getHeight()); rgb.setRGB(g.getPixels(), g.getPixels(), blue.getPixels()); var one = new Packages.ij.ImagePlus(stem, rgb), cells = [], from = areas.length;
		for (var s = 0; s < by[order[o]].length; s++) {
			var r = by[order[o]][s], sel = saved(res, c, r[2], false); if (sel === null) continue;
			var roi = edgeOf(sel, 1); if (roi === null) continue; areas.push(+roi.getStatistics().area); var box = roi.getBounds(), cal = sel.getCalibration(), one_ = { roi: roi, sel: sel.getOverlay() !== null && sel.getOverlay().size() > 1 ? sel : null, X: +r[P.at], Y: +r[P.at + 1], x: +r[P.at] + box.x, y: +r[P.at + 1] + box.y, w: +box.width, h: +box.height }; cells.push(one_); if (/^(µm|um|micron|microns|micrometer)$/i.test("" + cal.getUnit())) um = +cal.pixelWidth;
			var gap = Math.min(one_.x, one_.y, imp.getWidth() - one_.x - one_.w, imp.getHeight() - one_.y - one_.h); if (gap > 0 && gap <= Math.max(2, Math.min(5, 0.04 * Math.max(one_.w, one_.h)))) { near.push(c + "/" + ("" + r[2]).replace(/\.zip$/, "")); nearAt.push([r[3], r[4], r[5], r[6]]); }
			roi = Packages.ij.plugin.RoiScaler.scale(roi, k, k, false); roi.setLocation(k * one_.x, k * one_.y); var tint = roi.clone(), hue = Packages.java.awt.Color.getHSBColor((n * 0.618) % 1, 1, 1); tint.setFillColor(new Packages.java.awt.Color(hue.getRed(), hue.getGreen(), hue.getBlue(), 90)); full.add(tint); roi.setStrokeColor(Packages.java.awt.Color.YELLOW); roi.setStrokeWidth(1); ov.add(roi); n++;
		}
		if (cells.length > 0) closeup(rgb, k, cells, c + " - " + stem + ".png"); small("Outlines", rgb, k, c + " - " + stem, cells.map(function (q) { return [q.roi, q.x, q.y, Packages.java.awt.Color.YELLOW]; }));
		if (P.imp.getNFrames() > 1) through(P, cells, FM_WORK + "outlines/frames/" + c + " - " + stem + ".png");
		objects(res, c, by[order[o]], P);
		var here = areas.slice(from).sort(function (a, b) { return a - b; }); one.setOverlay(full); Packages.ij.IJ.saveAs(one.flatten(), "PNG", FM_WORK + "outlines/filled/" + c + " - " + stem + ".png"); one.setOverlay(ov); Packages.ij.IJ.saveAs(one.flatten(), "PNG", FM_WORK + "outlines/" + c + " - " + stem + ".png"); say("OUTLINES " + c + "/" + im + ": " + n + " selections" + (here.length > 0 ? ", the middle one " + (2 * Math.sqrt(here[Math.floor(here.length / 2)] / Math.PI)).toFixed(0) + " px across" : ""));
	}
	if (NAMED.length > 0) { say("CELLS " + Object.keys(shownOf).length + " of the " + NAMED.length + " cells named are drawn in outlines/cells/"); NAMED.forEach(function (q) { if (!shownOf[q]) say("PROBLEM  no cell is saved as " + q + ". Name it as the first three columns of a results table do, condition/image/number"); }); return; }
	sheets(order.length); approvals();
	var led = new JF(res, "_FluoroMAP Documentation/Manifests/Conversion ledger.txt"), went = led.isFile() ? slurp("" + led.getPath()).split(/\r?\n/).map(function (l) { return l.split("\t")[0]; }).filter(function (q) { return q.indexOf("/") > 0; }) : [], none = went.filter(function (q) { var c = q.slice(0, q.indexOf("/")), stem = q.slice(q.indexOf("/") + 1).replace(/(\.ome)?\.[^.\/]*$/i, "").replace(/\/(?=[^\/]*$)/, " - "); return !order.some(function (o) { return o.split("|")[0] === c && o.split("|")[1].replace(/\.[^.]*$/, "") === safe(stem); }); });
	if (none.length > 0) say("PROBLEM  no outline was saved in " + none.length + " of " + went.length + " images: " + none.slice(0, 12).join(", ") + (none.length > 12 ? ", ..." : "") + ". Look at them, and find out why before you go on");
	if (areas.length > 0) { areas.sort(function (a, b) { return a - b; }); var mid = 2 * Math.sqrt(areas[Math.floor(areas.length / 2)] / Math.PI); say("SIZE the middle outline is " + mid.toFixed(0) + " px across" + (um > 0 ? ", " + (mid * um).toFixed(1) + " um" : "")); }
	var ms_ = new JF(FM_FROM + "Repeat analysis settings/Measurement settings.txt"); if (um > 0 && ms_.isFile()) slurp("" + ms_.getPath()).split(/\r?\n/).forEach(function (l) { // settings for finer images than these
		var m = /^PunctaCountT?\.C\d+\.MinUm2=([\d.]+)\s*$/.exec(l); if (m !== null && +m[1] < 1.5 * um * um) say("CHECK " + l.trim() + " lets a single bright pixel count as a spot, because one pixel is " + (um * um).toPrecision(2) + " um2 here. Four pixels are " + (4 * um * um).toPrecision(2) + " um2. Where to start, in references/2d-puncta.md, has values for this pixel size");
	});
	if (near.length > 0 && SETTINGS.SplitEdge !== "Keep") table("Near the edge.csv", "Condition,Image,Selection,X,Y,Width,Height", near.map(function (q, i) { var m = /^([^\/]+)\/Selection (\d+) (.*)$/.exec(q); return (m === null ? [q, "", ""] : [m[1], m[3], m[2]]).concat(nearAt[i]); }));
	if (near.length > 0 && SETTINGS.SplitEdge !== "Keep" && !/^(Circle|Rectangle|Variable)$/.test(SETTINGS.BleachShape || "")) say("EDGE " + near.length + " of " + areas.length + " outlines stop just short of the image's edge and may be cut off cells, which SplitEdge can't see: " + near.slice(0, 6).join(", ") + (near.length > 6 ? ", ..." : "") + ". outlines/Near the edge.csv lists them all. If the person wants whole cells only, scripts/leave_out.py takes that file as --edge and leaves them out of the results");
}
// What this run would download by itself, the first time it uses Cellpose, Nellie or cp_measure. FluoroMAP asks nobody in
// a repeat, so without --install the run ends here and says how much it is
function downloads() {
	var f = new JF(FM_FROM + "Repeat analysis settings/Measurement settings.txt"), M = FM_WAY !== "Run segmentation only" && f.isFile() ? slurp("" + f.getPath()) : "", need = [], out = [], m;
	if (FM_WAY !== "Run measurements only" && /^Cellpose/.test("" + SETTINGS.SplitMethod)) need.push(SETTINGS.CellposeModel ? SETTINGS.CellposeModel : "sam");
	if ((m = /ManyMethod=(sam|cyto3)/.exec(M)) !== null && need.indexOf(m[1]) < 0) need.push(m[1]);
	if (/(^|\n)Routine\.[0-9]+=[^\n]*\(Nellie\)/.test(M)) need.push("nellie"); if (/(^|\n)Routine\.[0-9]+=cp_measure/.test(M)) need.push("cpmeasure");
	for (var i = 0; i < need.length; i++) {
		var k = need[i], cp = k === "sam" || k === "cyto3", H = cp ? ["Cellpose.groovy", "FluoroMapCellpose", "cellpose", k === "sam" ? "Cellpose-SAM" : "Cellpose's cyto3"] : k === "nellie" ? ["Nellie.groovy", "FluoroMapNellie", k, "Nellie"] : ["CpMeasure.groovy", "FluoroMapCpMeasure", k, "cp_measure"];
		var h = HelperOf({ file: H[0], cls: H[1], prop: H[2] }); if (h.obj === null) continue;
		Packages.java.lang.System.setProperty("fluoromap." + H[2] + ".args", "status|" + ROOT + (cp ? "|" + k : "")); var a = ("" + h.obj).split("|"); if (a[1] === "install" && +a[2] > 0) out.push(H[3] + ", about " + a[2] + " MB");
	}
	return out;
}
// Whether Cellpose can be used here, and on what: FluoroMAP's own answer, the one its menu shows on the two models' cards
function cellpose() {
	var h = HelperOf({ file: "Cellpose.groovy", cls: "FluoroMapCellpose", prop: "cellpose" }); if (h.obj === null) { say("CELLPOSE could not be asked: " + h.why); return; }
	var hw = ("" + h.obj.answer("hardware")).split("|"), card = /^(rocm|cuda|mps)$/.test(hw[1]) ? hw[3] : "", models = [["sam", "Cellpose-SAM"], ["cyto3", "cyto3"]];
	for (var i = 0; i < models.length; i++) {
		var a = ("" + h.obj.answer("runs|" + ROOT + "|" + models[i][0])).split("|");
		say("CELLPOSE " + models[i][1] + ": " + (a[1] === "gpu" ? "installed, runs on GPU (" + a[2] + ")" : a[1] === "cpu" ? "installed, runs on CPU only (" + a[2] + "), so start with a threshold" : a[1] === "undecided" ? "installed, tests GPU against CPU on its next run (" + a[2] + ")" : a[1] === "none" ? "not installed, " + ("" + h.obj.answer("status|" + ROOT + "|" + models[i][0])).split("|")[2] + " MB to download. " + (card !== "" ? "This computer has a GPU it can use (" + card + ")" : "No GPU it can use (" + hw[6] + "), so start with a threshold") : "status not available (" + a[1] + ")"));
		if (i === 0 && a[1] === "none" && card !== "") say("ASK whether Cellpose may be downloaded, the size above, or whether the person prefers a threshold");
	}
}
// The other two tools FluoroMAP downloads when a measurement first needs them
function tools() {
	[["Nellie.groovy", "FluoroMapNellie", "nellie", "Nellie"], ["CpMeasure.groovy", "FluoroMapCpMeasure", "cpmeasure", "cp_measure"]].forEach(function (H) {
		var h = HelperOf({ file: H[0], cls: H[1], prop: H[2] }); if (h.obj === null) return;
		Packages.java.lang.System.setProperty("fluoromap." + H[2] + ".args", "status|" + ROOT); var a = ("" + h.obj).split("|"); say("TOOL " + H[3] + ": " + (a[1] === "install" && +a[2] > 0 ? "not installed, " + a[2] + " MB to download when a measurement needs it" : "installed"));
	});
}
// What a file says about the microscope: its channels' names, colors and exposures, the kind of light, the lens, and when
// the image was taken. A microscope's own files hold it, and converted ones mostly don't
function told(path) {
	var out = { how: "", when: "" }, r = new Packages.loci.formats.ImageReader(), U = Packages.ome.units.UNITS;
	function get(f) { try { var v = f(); return v === null || v === undefined ? "" : "" + v; } catch (e) { return ""; } }
	try {
		var m = Packages.loci.formats.MetadataTools.createOMEXMLMetadata(), ways = {}, all = []; r.setMetadataStore(m); r.setId(path);
		for (var c = 0; c < m.getChannelCount(0); c++) {
			var name = get(function () { return m.getChannelName(0, c); }), nm = get(function () { return Math.round(m.getChannelEmissionWavelength(0, c).value(U.NANOMETER).doubleValue()); }), ms = get(function () { return +m.getPlaneExposureTime(0, r.getIndex(0, c, 0)).value(U.MILLISECOND).doubleValue().toPrecision(3); }), way = get(function () { return m.getChannelAcquisitionMode(0, c); }); if (way !== "" && way !== "Other") ways[way] = 1;
			if (name !== "" || nm !== "" || ms !== "") all.push("channel " + (c + 1) + (name !== "" ? ' "' + name + '"' : "") + (nm !== "" ? " " + nm + " nm" : "") + (ms !== "" ? ", " + ms + " ms" : ""));
		}
		var g = r.getGlobalMetadata(), it = g.keySet().iterator(); while (it.hasNext()) { var k = "" + it.next(), v = "" + g.get(k); if (/^Modality( |$)/.test(k) && v.length < 80) ways[v] = 1; if (/^\d{1,4}[\/.-]\d{1,2}[\/.-]\d{1,4}\s+\d{1,2}:\d{2}/.test(v) && v.length < 30) out.when = v; }
		var lens = [get(function () { return m.getObjectiveModel(0, 0); }), get(function () { return +m.getObjectiveNominalMagnification(0, 0) + "x"; }), get(function () { return "NA " + (+m.getObjectiveLensNA(0, 0)); }), get(function () { return m.getObjectiveImmersion(0, 0); })].filter(function (q) { return q !== "" && !/^(0x|NaNx|NA 0|Other)$/.test(q); });
		if (Object.keys(ways).length > 0) all.push(Object.keys(ways).join(", ")); if (lens.length > 0) all.push("lens " + (get(function () { return m.getObjectiveModel(0, 0); }) !== "" ? lens[0] : lens.join(" "))); out.how = all.join("; "); var d = get(function () { return m.getImageAcquisitionDate(0); }); if (d !== "") out.when = d.replace("T", " "); out.when = out.when.replace(/\s+/g, " ").replace(/(:\d{2}):\d{2}(\.\d+)?/, "$1");
	} catch (e) {}
	try { r.close(); } catch (e) {} return out;
}
// The channels of one image side by side, each with its number and a red ruler. z: picture pixels for each image pixel
function sheet(tiles, z, pw, what) {
	var IJp = Packages.ij, C = tiles.length, cols = C < 2 ? 1 : C < 5 ? 2 : 3, tw = tiles[0].getWidth(), th = tiles[0].getHeight(), page = new IJp.process.ColorProcessor(cols * (tw + 10) - 10, Math.ceil(C / cols) * (th + 34));
	var bar = [2000, 1000, 500, 200, 100, 50, 20, 10].filter(function (b) { return b * z <= tw / 3; })[0], bw = Math.round(bar * z); page.setColor(Packages.java.awt.Color.WHITE); page.fill(); page.setFont(new Packages.java.awt.Font("SansSerif", 0, 18)); page.setAntialiasedText(true);
	for (var i = 0; i < C; i++) {
		var x = (i % cols) * (tw + 10), y = Math.floor(i / cols) * (th + 34); page.insert(new IJp.ImagePlus("", tiles[i]).flatten().getProcessor(), x, y + 28); page.setColor(Packages.java.awt.Color.BLACK); page.drawString("channel " + (i + 1) + what, x + 4, y + 24);
		page.setColor(Packages.java.awt.Color.RED); page.setRoi(x + tw - bw - 10, y + 12, bw, 5); page.fill(); page.resetRoi(); page.drawString(bar + " pixels" + (pw > 0 ? " = " + (bar * pw).toFixed(pw * bar < 10 ? 1 : 0) + " um" : ""), x + tw - bw - 10 - 230, y + 24);
	}
	return new IJp.ImagePlus("", page);
}
function sized(ip, x, y, w, h, z) { ip.setRoi(x, y, w, h); var c = ip.crop(); ip.resetRoi(); c.setInterpolationMethod(1); return c.resize(Math.round(w * z), Math.round(h * z), true); }
var NOT_IMAGES = /^\.|\.(txt|csv|tsv|md|ini|json|xml|zip|log|docx?|xlsx?|pdf|db|roi|ijm|py)$/i;
// How many images a file holds, as FluoroMAP counts them. It takes files of one image only
function imagesIn(path) { var r = new Packages.loci.formats.ImageReader(); try { r.setId(path); return +r.getSeriesCount(); } finally { r.close(); } }
// Which files an image was made from, for the table that goes with the new images
function from(image, files) { var w = new Packages.java.io.OutputStreamWriter(new Packages.java.io.FileOutputStream(FM_WORK + "tmp/made.txt", true), "UTF-8"); w.write(image + "\t" + files + "\n"); w.close(); }
// A size of exactly 1 um is what Bio-Formats makes up for a file that states none. Written into a new file it would pass for a real one
function unknown(cal) { if (+cal.pixelWidth === 1 && +cal.pixelHeight === 1) cal.setUnit("pixel"); return cal; }
// Does the file itself say that a pixel is 1 um wide, as Fiji writes when it saves an image whose size it never knew? FluoroMAP then keeps that size
function saysOne(f) {
	if (/\.tiff?$/i.test("" + f.getName()) && !/\.ome\.tiff?$/i.test("" + f.getName())) try { var i = new Packages.ij.io.TiffDecoder(f.getParent() + "/", f.getName()).getTiffInfo()[0]; new Packages.ij.io.FileOpener(i).decodeDescriptionString(i); return !/^(pixels?)?$/.test(i.unit === null ? "" : ("" + i.unit).trim()); } catch (e) { return false; }
	var r = new Packages.loci.formats.ImageReader(); try { var m = Packages.loci.formats.MetadataTools.createOMEXMLMetadata(); r.setMetadataStore(m); r.setId("" + f.getPath()); return m.getPixelsPhysicalSizeX(0) !== null; } catch (e) { return false; } finally { r.close(); }
}
// The pages of a file as --pages names them, the one that changes fastest first: with "2 channels, slices" the channels of a slice follow each other.
// Channels that the file knows stay when --pages names none
var PAGES = FM[15] ? FM[15].split(",").map(function (q) { var m = /(\d*)\s*(channel|slice|frame)/.exec(q); return { n: +m[1], of: m[2] }; }) : null;
function paged(imp) {
	var P = imp.getStackSize(); if (PAGES === null || P < 2) return imp;
	var all = imp.getNChannels() > 1 && !PAGES.some(function (q) { return q.of === "channel"; }) ? [{ n: imp.getNChannels(), of: "channel" }].concat(PAGES) : PAGES, known = 1, by = { channel: 1, slice: 1, frame: 1 }, step = {}, s = 1, st = imp.getStack();
	all.forEach(function (q) { known *= q.n || 1; }); all.forEach(function (q) { by[q.of] = q.n || Math.floor(P / known); step[q.of] = s; s *= by[q.of]; }); if (s !== P) throw "its " + P + " pages can't be " + all.map(function (q) { return (q.n ? q.n + " " : "") + q.of + "s"; }).join(", ");
	var to = new Packages.ij.ImageStack(imp.getWidth(), imp.getHeight()); for (var t = 0; t < by.frame; t++) for (var z = 0; z < by.slice; z++) for (var c = 0; c < by.channel; c++) { var p = 1 + t * (step.frame || 0) + z * (step.slice || 0) + c * (step.channel || 0); to.addSlice(st.getSliceLabel(p), st.getProcessor(p)); }
	var out = new Packages.ij.ImagePlus("" + imp.getTitle(), to); out.setCalibration(imp.getCalibration().copy()); out.setDimensions(by.channel, by.slice, by.frame); return out;
}
// A copy of the experiment that FluoroMAP can read: one file for each image, with all its channels in it
function prepare() {
	var to = FM_WORK + new JF(FM_EXP).getName() + "/", plan = slurp(FM_WORK + "tmp/plan.txt").split(/\r?\n/), taken = {}, made = 0, pages = {}, nio = Packages.java.nio.file.Files; new JF(to).mkdirs();
	plan.forEach(function (l) { l.split("\t").slice(4).forEach(function (f) { taken[f] = 1; }); });
	(function walk(dir, rel) {
		var fs = files(dir).sort(function (a, b) { return "" + a.getName() < "" + b.getName() ? -1 : 1; });
		fs.forEach(function (f) {
			var name = "" + f.getName(); if (f.isDirectory()) { if (!/^[_.]/.test(name)) walk(f, rel + name + "/"); return; } if (NOT_IMAGES.test(name) || taken[rel + name]) return;
			try {
				var n = imagesIn("" + f.getPath()); if (FM[13] === "1") { if (n > 1) say("PROBLEM  " + rel + name + " holds " + n + " images. Run --do prepare without --each-frame first, and then with it on the new copy"); else made += apart(f, to + rel, rel + name); return; }
				if (n < 2 && rel === "") { say("PROBLEM  " + name + " is in no condition folder, so it was left out"); return; }
				if (n < 2 && PAGES !== null) {
					var was = Packages.loci.plugins.BF.openImagePlus("" + f.getPath())[0]; if (was.getStackSize() > 1) {
						var now = paged(was), as = name.replace(/(\.ome)?\.[^.]*$/i, "") + ".tif", kind = now.getNChannels() + " channels, " + now.getNSlices() + " slices, " + now.getNFrames() + " time points"; unknown(now.getCalibration()); now.setOpenAsHyperStack(true); new JF(to + rel).mkdirs(); Packages.ij.IJ.saveAsTiff(now, to + rel + as); from(rel + as, rel + name); made++; (pages[kind] = pages[kind] || []).push(rel + name); return;
					}
				}
				if (n < 2) { new JF(to + rel).mkdirs(); nio.copy(f.toPath(), new JF(to + rel + name).toPath(), Packages.java.nio.file.StandardCopyOption.REPLACE_EXISTING); from(rel + name, rel + name); made++; return; }
				made += cutUp(f, to + (rel === "" ? name.replace(/(\.ome)?\.[^.]*$/i, "") + "/" : rel), rel + name);
			} catch (e) { say("PROBLEM  " + rel + name + " could not be read: " + e); }
		});
	})(new JF(FM_EXP), "");
	plan.forEach(function (l) { var q = l.split("\t"); if (q.length > 4 && +q[1] > 0) try { joinUp(q.slice(4), +q[1], +q[2], +q[3], to + q[0]); from(q[0], q.slice(4).join("\t")); made++; } catch (e) { say("PROBLEM  " + q[0] + " could not be put together: " + e); } });
	Object.keys(pages).forEach(function (k) { say("PAGES " + pages[k].length + " images are now " + k + ": " + pages[k].slice(0, 6).join(", ") + (pages[k].length > 6 ? ", ..." : "")); });
	if (made === 0) stopped = "no image found"; else ended = true; say("PREPARED " + made + " images in " + to);
}
// Every frame of a series in a file of its own. They are read one at a time, so a long series fits
function apart(f, to, says) {
	var IJp = Packages.ij, O = Java.type("loci.plugins.in.ImporterOptions"), o = new O(); o.setId("" + f.getPath()); o.setVirtual(true); var imp = paged(Packages.loci.plugins.BF.openImagePlus(o)[0]), C = imp.getNChannels(), Z = imp.getNSlices(), T = imp.getNFrames(), cal = unknown(imp.getCalibration().copy()), stem = ("" + f.getName()).replace(/(\.ome)?\.[^.]*$/i, ""), gap = gapOf(imp); new JF(to).mkdirs(); cal.frameInterval = 0;
	for (var t = 1; t <= T; t++) {
		var st = new IJp.ImageStack(imp.getWidth(), imp.getHeight()), no = "" + t; while (no.length < ("" + T).length) no = "0" + no; for (var z = 1; z <= Z; z++) for (var c = 1; c <= C; c++) st.addSlice("", imp.getStack().getProcessor(imp.getStackIndex(c, z, t)).duplicate());
		var name = stem + (T > 1 ? " - frame " + no : "") + ".tif", one = new IJp.ImagePlus(name, st); one.setDimensions(C, Z, 1); one.setOpenAsHyperStack(C * Z > 1); one.setCalibration(cal); IJp.IJ.saveAsTiff(one, to + name); from(says.replace(/[^\/]*$/, "") + name, says + ", frame " + t);
	}
	imp.close(); say("FRAMES " + says + " into " + T + " images" + (gap > 0 ? ", " + (+gap.toPrecision(5)) + " s apart. Frame n was taken (n - 1) x " + (+gap.toPrecision(5)) + " s after the first" : ", with no time between frames in the file")); return T;
}
// Every image of a file that holds several, in a file of its own, with what the microscope recorded about it
function cutUp(f, to, says) {
	var F = Packages.loci.formats, svc = new Packages.loci.common.services.ServiceFactory().getInstance(Java.type("loci.formats.services.OMEXMLService").class), r = new F.ImageReader(), all = svc.createOMEXMLMetadata(), used = {}, names = [], kinds = {}; new JF(to).mkdirs();
	r.setFlattenedResolutions(false); r.setMetadataStore(all); r.setId("" + f.getPath()); var stem = ("" + f.getName()).replace(/(\.ome)?\.[^.]*$/i, ""), n = r.getSeriesCount();
	try {
		for (var i = 0; i < n; i++) {
			r.setSeries(i); var called = ("" + (all.getImageName(i) || "")).replace(("" + f.getName()), "").replace(/[\\\/:*?"<>|#,]+/g, " ").replace(/\s+/g, " ").trim(), name = stem + " - " + (called === "" ? i + 1 : /^\d+$/.test(called) ? +called : called); if (used[name.toLowerCase()]) name += " (" + (i + 1) + ")"; used[name.toLowerCase()] = 1; names.push(name);
			var one = svc.createOMEXMLMetadata(svc.getOMEXML(svc.asRetrieve(all))), root = one.getRoot(), keep = root.getImage(i); while (root.sizeOfImageList() > 0) root.removeImage(root.getImage(0)); while (root.sizeOfPlateList() > 0) root.removePlate(root.getPlate(0)); root.addImage(keep); one.setRoot(root);
			var tmp = new JF(to + name + ".ome.tif"), out = new JF(to + name + ".tif"), w = new F.out.OMETiffWriter(); tmp["delete"](); w.setMetadataRetrieve(one); w.setBigTiff(true); w.setInterleaved(r.isInterleaved()); w.setId("" + tmp.getPath());
			for (var p = 0; p < r.getImageCount(); p++) w.saveBytes(p, r.openBytes(p)); w.close(); out["delete"](); if (!tmp.renameTo(out)) throw "it could not be written to " + out; from(("" + out.getPath()).replace(/\\/g, "/").substring((FM_WORK + new JF(FM_EXP).getName() + "/").length), says + ", image " + (i + 1) + " in it");
			var kind = r.getSizeC() + " channels, " + r.getSizeZ() + " slices, " + r.getSizeT() + " time points, " + r.getSizeX() + " x " + r.getSizeY() + " px"; (kinds[kind] = kinds[kind] || []).push(name);
		}
	} finally { r.close(); }
	Object.keys(kinds).forEach(function (k) { say("CUT " + says + " into " + kinds[k].length + " images of " + k + ": " + kinds[k].slice(0, 40).join(", ") + (kinds[k].length > 40 ? ", ..." : "")); }); return n;
}
// Files that hold one channel, plane or frame each, put together into one
function joinUp(list, C, Z, T, path) {
	var IJp = Packages.ij, stack = null, cal = null, one = null;
	for (var t = 0; t < T; t++) {
		var part = list.slice(t * C * Z, (t + 1) * C * Z).map(function (f) { // a file may hold several channels itself, and slices or time points when these aren't files of their own
			var imp = paged(Packages.loci.plugins.BF.openImagePlus(FM_EXP + f)[0]), d = [imp.getWidth(), imp.getHeight(), imp.getNChannels(), imp.getNSlices(), imp.getNFrames(), imp.getBitDepth()];
			if (one === null) { one = d; cal = unknown(imp.getCalibration().copy()); stack = new IJp.ImageStack(d[0], d[1]); }
			if (d.join() !== one.join()) throw f + " differs from " + list[0] + " (" + [d, one].map(function (q) { return q[0] + " x " + q[1] + " px, " + q[2] + " channels, " + q[3] + " slices, " + q[4] + " time points, " + q[5] + "-bit"; }).join(" against ") + ")";
			if (Z > 1 && d[3] > 1) throw "each of its files holds " + d[3] + " slices already"; if (T > 1 && d[4] > 1) throw "each of its files holds " + d[4] + " time points already"; return imp;
		});
		for (var u = 1; u <= one[4]; u++) for (var z = 0; z < Z; z++) for (var q = 1; q <= one[3]; q++) for (var c = 0; c < C; c++) for (var k = 1; k <= one[2]; k++) { var imp = part[z * C + c]; stack.addSlice(list[(t * Z + z) * C + c], imp.getStack().getProcessor(imp.getStackIndex(k, q, u))); }
	}
	var out = new IJp.ImagePlus("" + new JF(path).getName(), stack); out.setDimensions(C * one[2], Z * one[3], T * one[4]); out.setOpenAsHyperStack(true); out.setCalibration(cal); new JF(path).getParentFile().mkdirs(); IJp.IJ.saveAsTiff(out, path);
}
// Several planes or frames of every channel side by side, each channel in rows of its own
function abreast(of, at, what, pw, file) {
	var W = of.getWidth(), H = of.getHeight(), few = [], says = [], zz = Math.min(4, 380 / Math.max(W, H)), cols = Math.min(4, at.length);
	for (var k = 1; k <= Math.min(of.getNChannels(), 5); k++) {
		grays(of, k, 0.2, 99.7, at).forEach(function (g, i) {
			var t = new Packages.ij.ImagePlus("", sized(g, 0, 0, W, H, zz)).flatten().getProcessor(), bar = [2000, 1000, 500, 200, 100, 50, 20, 10].filter(function (b) { return b * zz <= t.getWidth() / 3; })[0];
			if (i === 0) { t.setColor(Packages.java.awt.Color.RED); t.setRoi(10, t.getHeight() - 16, Math.round(bar * zz), 5); t.fill(); t.resetRoi(); }
			few.push(t); says.push("channel " + k + ", " + viewName(of, at[i]) + what + (i === 0 ? ", red " + bar + " px" + (pw > 0 ? " = " + (bar * pw).toFixed(bar * pw < 10 ? 1 : 0) + " um" : "") : ""));
		});
		while (few.length % cols !== 0) { few.push(null); says.push(""); }
	}
	grid(few, says, cols, file);
}
// Numbers spread evenly from the first to the last, without repeats
function evenly(n, last) { var out = []; for (var i = 0; i < n; i++) { var v = 1 + Math.round(i * (last - 1) / (n - 1)); if (out[out.length - 1] !== v) out.push(v); } return out; }
// The largest step in a series of brightnesses, when it is far larger than the others: after which frame, and by what share
function stepIn(m) {
	if (m.length < 6) return null; var d = [], best = 0; for (var i = 1; i < m.length; i++) { d.push(Math.abs(m[i] - m[i - 1])); if (d[i - 1] > d[best]) best = i - 1; }
	var mid = share(d, 0.5), next = d.slice().sort(function (a, b) { return b - a; })[1]; return d[best] > 8 * mid && d[best] > 2 * next && d[best] > 0.005 * m[best] ? { at: best + 1, by: (m[best + 1] - m[best]) / m[best] } : null;
}
// What somebody wrote into an ImageJ TIFF, which can say where an image comes from. The name of the software that wrote it doesn't
function written(f) { try { var i = new Packages.ij.io.TiffDecoder(f.getParent() + "/", f.getName()).getTiffInfo()[0].info; return i === null ? "" : ("" + i).replace(/\s+/g, " ").trim().replace(/^Software: [^:=]{1,60}$/, ""); } catch (e) { return ""; } }
// Does a TIFF say what its pages are? Without a word from ImageJ or OME in it, Bio-Formats takes them for time points
function silent(f) { if (!/\.tiff?$/i.test("" + f.getName())) return false; try { var i = new Packages.ij.io.TiffDecoder(f.getParent() + "/", f.getName()).getTiffInfo(); return i.length > 1 && !/ImageJ=|<OME|SizeC=/.test("" + i[0].description); } catch (e) { return false; } }
// Before any settings: pictures of up to three images a condition, what the files say, and what only the person can answer
function look() {
	var IJp = Packages.ij, conds = new JF(FM_EXP).listFiles(), n = 0, kinds = {}, order = [], clip = {}, full = {}, nosize = 0, claim = [], unsure = {}, nostep = 0, notime = 0, stacks = 0, series = 0, left = 0, made = 0, hit = {}, hows = {}, whens = {}, spent = 0, t0 = new Date().getTime(); Packages.java.util.Arrays.sort(conds); new JF(FM_WORK + "images/close-ups").mkdirs();
	var loose = files(new JF(FM_EXP)).filter(function (f) { return f.isFile() && !NOT_IMAGES.test("" + f.getName()); }); loose.slice(0, 20).forEach(function (f) { try { var many = imagesIn("" + f.getPath()); if (many > 1) say("PROBLEM  " + f.getName() + " holds " + many + " images. Make one file of each with --do prepare, then sort those into a folder for each condition with scripts/sort_images.py"); } catch (e) {} }); var every = 0, noted = {}, leaps = {}, reach_ = {}, dims = []; for (var i = 0; i < conds.length; i++) if (conds[i].isDirectory() && !/^[_.]/.test("" + conds[i].getName())) every += files(conds[i]).filter(function (f) { return f.isFile() && !NOT_IMAGES.test("" + f.getName()); }).length;
	var list = new JF(FM_WORK + "tmp/look.txt"), groups = []; // the images of a folder that isn't sorted yet, by the folder they lie in
	if (list.isFile()) { slurp("" + list.getPath()).split(/\r?\n/).forEach(function (l) { var q = l.split("\t"); if (q.length > 1) groups.push([q[0], q.slice(1).map(function (p) { return new JF(FM_EXP + p); })]); }); every = 0; groups.forEach(function (g) { every += g[1].length; }); }
	else for (var i = 0; i < conds.length; i++) { var c = "" + conds[i].getName(); if (!conds[i].isDirectory() || /^[_.]/.test(c)) continue; var all = conds[i].listFiles(); Packages.java.util.Arrays.sort(all); groups.push([c, files(conds[i]).length === 0 ? [] : Java.from(all).filter(function (f) { return f.isFile() && !NOT_IMAGES.test("" + f.getName()); })]); }
	for (i = 0; i < groups.length; i++) {
		c = groups[i][0]; var fs = groups[i][1], j;
		if (fs.length === 0) continue; say("FOLDER " + c + ": " + fs.length + " images" + (every > 12 && fs.length > 3 ? ", with pictures of the first, the middle and the last" : ""));
		for (j = 0; j < fs.length; j++) {
			var shown = every <= 12 || fs.length <= 3 || j === 0 || j === Math.floor(fs.length / 2) || j === fs.length - 1; if (!shown && new Date().getTime() - t0 > 90000) { left++; continue; }
			var name = "" + fs[j].getName(), imp = null; if (!/\.(tiff?|png|jpe?g|bmp|gif)$/i.test(name) || /\.ome\.tiff?$/i.test(name)) try { var many = imagesIn("" + fs[j].getPath()); if (many > 1) say("PROBLEM  " + c + "/" + name + " holds " + many + " images, and FluoroMAP leaves such a file out. Make a copy with one file for each image, with --do prepare"); } catch (e) {} try { imp = Packages.loci.plugins.BF.openImagePlus("" + fs[j].getPath())[0]; } catch (e) { say("IMAGE " + c + "/" + name + " could not be opened: " + e); continue; }
			var W = imp.getWidth(), H = imp.getHeight(), C = imp.getNChannels(), cal = imp.getCalibration(), micron = /^(µm|um|micron|microns|micrometer)$/i.test("" + cal.getUnit()), pw = micron && !(+cal.pixelWidth === 1 && +cal.pixelHeight === 1) ? +cal.pixelWidth : 0, words = [], Z = imp.getNSlices(), T = imp.getNFrames(), per = { ms: 0.001, msec: 0.001, s: 1, sec: 1, seconds: 1, min: 60, minutes: 60, h: 3600, hours: 3600 }["" + cal.getTimeUnit()], gap = T > 1 && cal.frameInterval > 0 ? +cal.frameInterval * (per ? per : 1) : 0, step = Z > 1 && micron && +cal.pixelDepth !== 1 ? +cal.pixelDepth : 0; n++; if (C === 1 && Z * T > 1) { var mute = silent(fs[j]); if (mute || Z * T < 6) { var key_ = (mute ? "1" : "0") + (Z * T) + (Z > 1 ? " slices" : " time points"); (unsure[key_] = unsure[key_] || []).push(c + "/" + name); } } if (pw === 0) nosize++; if (pw === 0 && micron && saysOne(fs[j])) claim.push("" + fs[j].getPath()); if (Z > 1) { stacks++; if (step === 0) nostep++; } if (T > 1) { series++; if (gap === 0) notime++; }
			var top_ = overDepth(imp), whole = overTime(top_), leap = null, high_ = 0; // clipped by FluoroMAP's own rule: the brightest value with all planes and frames laid over each other, and 0 on the worst frame
			for (var k = 1; k <= C; k++) {
				var p = whole.getStack().getProcessor(whole.getStackIndex(k, 1, 1)).duplicate().convertToFloat().getPixels(); Packages.java.util.Arrays.sort(p);
				var N = p.length, top = p[N - 1], z0 = 0, z1 = 0, means = []; while (z1 < N && p[N - 1 - z1] === top) z1++; for (var t = 1; t <= T; t++) { var ip = top_.getStack().getProcessor(top_.getStackIndex(k, 1, t)); if (ip.getBitDepth() === 8 || ip.getBitDepth() === 16) z0 = Math.max(z0, ip.getHistogram()[0]); means.push(+ip.getStatistics().mean); }
				var st = stepIn(means); if (st !== null) { var key = "channel " + k + (st.by < 0 ? " gets dimmer" : " gets brighter") + " all at once from frame " + st.at + " to " + (st.at + 1); (leaps[key] = leaps[key] || []).push([c + "/" + name, 100 * Math.abs(st.by)]); if (Math.abs(st.by) > high_) { high_ = Math.abs(st.by); leap = st.at; } }
				words.push("channel " + k + " from " + p[0] + " to " + top + ", darkest tenth up to " + p[Math.floor(N / 10)] + ", middle " + p[Math.floor(N / 2)]); (reach_[k] = reach_[k] || []).push([c + "/" + name, +p[Math.floor(N * 0.999)] - +p[Math.floor(N / 10)]]); if (top === (imp.getBitDepth() === 8 ? 255 : 65535)) full[k] = (full[k] || 0) + 1;
				[["sat" + k, z1, "channel " + k + " at its brightest value"], ["zero" + k, z0, "channel " + k + " at 0"]].forEach(function (q) { var share = 100 * q[1] / N; if (share > 0.05 && top > 0) { var o = clip[q[0]] || (clip[q[0]] = { n: 0, most: 0, say: q[2] }); o.n++; o.most = Math.max(o.most, share); hit[c + "/" + name] = 1; } });
			}
			var kind = C + " channels, " + Z + " slices" + (step > 0 ? " " + (+step.toPrecision(3)) + " um apart" : Z > 1 ? " with no z step" : "") + ", " + T + " time points" + (gap > 0 ? " " + (+gap.toPrecision(3)) + " s apart" : T > 1 ? " with no time between them" : "") + ", " + imp.getBitDepth() + "-bit, " + W + " x " + H + " px, " + (pw > 0 ? pw.toFixed(4) + " um a pixel, " + (W * pw).toFixed(0) + " um wide" : "no pixel size"); if (!kinds[kind]) { kinds[kind] = []; order.push(kind); } kinds[kind].push(c + "/" + name); if (/\.(tiff?|png|jpe?g|bmp|gif)$/i.test(name)) made++;
			if (shown || spent < 30000) { var t1 = new Date().getTime(), mic = told("" + fs[j].getPath()); spent += new Date().getTime() - t1; if (mic.how !== "") (hows[mic.how] = hows[mic.how] || []).push(c + "/" + name); if (mic.when !== "") (whens[c] = whens[c] || []).push(mic.when); var note = /\.tiff?$/i.test(name) ? written(fs[j]) : ""; if (note !== "") (noted[note] = noted[note] || []).push(c + "/" + name); }
			if (!shown) continue;
			var what = Z > 1 ? ", flattened" : "";
			var all_ = [], tile = C < 2 ? 1500 : C < 5 ? 750 : 500, z = Math.min(tile / Math.max(W, H), 4), file = c + " - " + name.replace(/\.[^.]*$/, "") + ".png"; for (k = 1; k <= C; k++) all_.push(gray(top_, k, 0.2, 99.7));
			IJp.IJ.saveAs(sheet(all_.map(function (g) { return sized(g, 0, 0, W, H, z); }), z, pw, what), "PNG", FM_WORK + "images/" + file);
			if (T > 1) abreast(Z > 1 ? top_ : imp, evenly(C < 3 ? 8 : 4, T).concat(leap === null ? [] : [leap, leap + 1]).sort(function (a, b) { return a - b; }).filter(function (t, i, all) { return i === 0 || t !== all[i - 1]; }).map(function (t) { return [1, t]; }), what, pw, FM_WORK + "images/frames/" + file);
			if (Z > 1) abreast(imp, [0.1, 0.1 + 0.8 / 3, 0.1 + 1.6 / 3, 0.9].map(function (q) { return [1 + Math.round(q * (Z - 1)), T]; }).filter(function (v, i, all) { return i === 0 || v[0] !== all[i - 1][0]; }), "", pw, FM_WORK + "images/planes/" + file);
			if (Math.min(W, H) > 200) { // the brightest square, enlarged, so the width of a small cell can be read
				var s = Math.min(400, Math.floor(Math.min(W, H) / 2)), most = -1, at = [0, 0]; for (var y = 0; y <= H - s; y += Math.max(1, Math.min(100, H - s))) for (var x = 0; x <= W - s; x += Math.max(1, Math.min(100, W - s))) { var m = 0; all_.forEach(function (g) { g.setRoi(x, y, s, s); m += g.getStatistics().mean; g.resetRoi(); }); if (m > most) { most = m; at = [x, y]; } }
				IJp.IJ.saveAs(sheet(all_.map(function (g) { return sized(g, at[0], at[1], s, s, tile / s); }), tile / s, pw, what), "PNG", FM_WORK + "images/close-ups/" + file);
			}
			say("IMAGE " + c + "/" + name + ": gray levels of " + words.join("; "));
		}
	}
	if (n > 0 && order.length === 1) say("ALIKE all " + n + " images opened: " + order[0]);
	else order.slice(0, 8).forEach(function (q) { say("DIFFERENT " + kinds[q].length + " of " + n + " images: " + q + " (" + kinds[q].slice(0, 3).join(", ") + (kinds[q].length > 3 ? ", ..." : "") + ")"); });
	if (left > 0) say("NOT OPENED " + left + " more images, to save time");
	var how = Object.keys(hows); how.slice(0, 6).forEach(function (q) { say("MICROSCOPE " + hows[q].length + " images (" + hows[q].slice(0, 4).join(", ") + (hows[q].length > 4 ? ", ..." : "") + "): " + q); }); if (Object.keys(whens).length > 0) say("TAKEN " + Object.keys(whens).slice(0, 24).map(function (q) { var w = whens[q]; return q + ": " + w[0] + (w.length > 1 && w[w.length - 1] !== w[0] ? " to " + w[w.length - 1] : ""); }).join("; "));
	if (n > 0 && how.length === 0) say("MICROSCOPE nothing in the files says how they were taken"); Object.keys(noted).slice(0, 3).forEach(function (q) { say("WRITTEN in " + noted[q].length + " images (" + noted[q].slice(0, 2).join(", ") + (noted[q].length > 2 ? ", ..." : "") + "): " + q.slice(0, 400) + (q.length > 400 ? " ..." : "")); });
	Object.keys(leaps).slice(0, 8).forEach(function (q) { var l = leaps[q], by = l.map(function (w) { return w[1]; }).sort(function (a, b) { return a - b; }), num = function (v) { return v < 10 ? v.toFixed(1) : v.toFixed(0); }; say("JUMP " + q + ", the whole field by " + num(by[0]) + (by.length > 1 ? " to " + num(by[by.length - 1]) : "") + "%, in " + l.length + " of " + series + " series (" + l.slice(0, 3).map(function (w) { return w[0]; }).join(", ") + (l.length > 3 ? ", ..." : "") + "). Find out what happened there: a bleach, something added, the focus lost? images/frames/ shows both frames"); });
	Object.keys(reach_).forEach(function (k) { var l = reach_[k].sort(function (a, b) { return a[1] - b[1]; }), lo = Math.max(l[0][1], 1), hi = l[l.length - 1]; if (hi[1] > 4 * lo) dims.push("channel " + k + " stands " + (hi[1] / lo).toFixed(0) + " times higher above its ground in " + hi[0] + " than in " + l[0][0]); });
	if (dims.length > 0) say("ASK whether all images were taken with the same light and exposure: the brightest part of " + dims.slice(0, 3).join(", and of ") + ". If they were not, brightness can't be compared between them, and a dimmer image seems to hold less than it does");
	if (how.length > 1) say("ASK why the images were taken in different ways, as the MICROSCOPE lines show. With another exposure or light, brightness can't be compared between them");
	var like = {}; order.forEach(function (q) { like[q.replace(/, \d+ x \d+ px/, "").replace(/, \d+ um wide$/, "")] = 1; }); if (Object.keys(like).length > 1) say("ASK why the images differ, and which belong in the analysis"); else if (order.length > 1) say("SIZES the images differ only in how many pixels they have. That is fine, and they can go in one run");
	Object.keys(unsure).slice(0, 4).forEach(function (q) { var mute = q.charAt(0) === "1", what = q.substring(1), num = what.replace(/ .*/, ""), l = unsure[q]; say("ASK what the " + num + " pages of each file are, in " + l.length + " of " + n + " images (" + l.slice(0, 3).join(", ") + (l.length > 3 ? ", ..." : "") + "): " + (mute ? "nothing in the file says it, and FluoroMAP takes them for " : "the file says ") + what.replace(/^\d+ /, "") + (mute ? "" : ", but so few are often the channels of one image") + ". If they are something else, make a copy that says so first, with --do prepare --pages " + (+num < 6 ? "channels" : "slices")); });
	if (nosize > 0) say("ASK how wide one pixel is in um: " + nosize + " of " + n + " images hold no pixel size. Store it as PixelSizeOverrideXUm");
	if (claim.length > 0) say("LINES " + claim.length + " of these say 1 um, which Fiji writes when it knows no size, and FluoroMAP would keep that. Store these lines beside PixelSizeOverrideXUm, so that yours is used: Reference.RepresentativeImage=" + claim[0].replace(/\\/g, "/") + " | Reference.MetadataColumns=PixelX,PixelY,MetadataFrom | Reference.Metadata=1.00000,1.00000,info | AgreementSkip=pixel");
	if (nostep > 0) say("ASK how far apart the slices are in um: " + nostep + " of " + stacks + " z stacks hold no z step. Store it as ZStepOverrideUm. Nothing can be measured in 3D without it");
	if (notime > 0) say("ASK how much time passes between frames: " + notime + " of " + series + " series do not hold it. Store it as FrameIntervalOverride and FrameIntervalUnit");
	var cut = Object.keys(clip).sort(); if (cut.length > 0) say("ASK whether to keep images with clipped pixels: " + cut.map(function (q) { return clip[q].say + " in " + clip[q].n + " of " + n + " images (up to " + clip[q].most.toFixed(2) + "% of the pixels)"; }).join(", ") + ". Store the answer as " + cut.map(function (q) { return "Exclusion." + q + "=keep"; }).join(", ") + ", or =exclude to leave them out, which would leave " + (n - Object.keys(hit).length) + " of the " + n + " images. Clipping hardly matters in a channel that only finds the cells. In one that is measured, the clipped parts read wrong");
	var ends = Object.keys(full).filter(function (q) { return full[q] === n && n > 1 && made > 0; }); if (ends.length > 0) say("ASK whether all images were converted with the same brightness range: every one reaches the file's highest possible value in channel " + ends.join(", ") + ". If each was stretched on its own, brightness can't be compared between them. A ratio inside each cell, such as nucleus to cytoplasm, still can");
	cellpose(); tools();
	if (n === 0) { stopped = "no image that FluoroMAP can take. scripts/sort_images.py says how to lay them out"; } else ended = true;
}
new Packages.java.lang.Thread(new Packages.java.lang.Runnable({ run: function () {
	try {
		for (var i = 0; i < 300 && (frame === null || !frame.isShowing()); i++) Packages.java.lang.Thread.sleep(100);
		if (FM_WAY === "look") { var t1 = new Date().getTime(); look(); say("END " + (ended ? "finished" : "stopped: " + stopped) + ", " + Math.round((new Date().getTime() - t1) / 1000) + " s"); Packages.java.lang.Runtime.getRuntime().halt(0); }
		if (FM_WAY === "prepare") { t1 = new Date().getTime(); prepare(); say("END " + (ended ? "finished" : "stopped: " + stopped) + ", " + Math.round((new Date().getTime() - t1) / 1000) + " s"); Packages.java.lang.Runtime.getRuntime().halt(0); }
		if (FM_WAY === "pictures") { t1 = new Date().getTime(); outlines(); say("END finished, " + Math.round((new Date().getTime() - t1) / 1000) + " s"); Packages.java.lang.Runtime.getRuntime().halt(0); }
		var get = FM_INSTALL === "1" ? [] : downloads(); if (get.length > 0) { say("END stopped: this run would download and install " + get.join(" and ") + ". Ask the person first. With their yes, run it again with --install, and with --minutes 120 for a slow connection"); Packages.java.lang.Runtime.getRuntime().halt(0); }
		SU.invokeAndWait(new Packages.java.lang.Runnable({ run: function () { IJ.saveString("FilePath=" + FM_EXP + "\n", ConfigPath()); ReadState(); Render(); repeatModule = null; hook(RepeatModule()); repeatModule.press(); } }));
		var t0 = new Date().getTime(), at = 0;
		while (!ended && new Date().getTime() - t0 < FM_MIN * 60000) { if (stopped !== "") { if (at === 0) at = new Date().getTime(); if (new Date().getTime() - at > 2500) break; } Packages.java.lang.Thread.sleep(200); }
		Packages.java.lang.Thread.sleep(500);
		try { outlines(); } catch (e) { say("OUTLINES failed: " + e); }
		say("END " + (stopped !== "" ? "stopped: " + stopped : ended ? "finished" : "out of time") + ", " + Math.round((new Date().getTime() - t0) / 1000) + " s");
	} catch (e) { say("END failed: " + e); }
	Packages.java.lang.Runtime.getRuntime().halt(0);
} })).start();
