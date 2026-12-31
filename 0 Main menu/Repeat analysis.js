//////////////////////////////////////////////////////////////////////////////
// FluoroMAP - REPEAT ANALYSIS
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// The main menu's Repeat analysis: runs a finished
// analysis again on the experiment open in the menu, with the settings that
// analysis kept in its _FluoroMAP Documentation/Repeat analysis settings/
// (guidelines, Repeat analysis settings). Four ways on, chosen on the start
// window: Run start to finish runs Setup, Image processing, Segmentation and
// every measurement it ran, one after another; Run segmentation only runs the
// same steps and stops before the measurements; Run measurements only runs the
// measurements alone, on the selections the experiment already has; Apply
// settings only seeds the config and copies the dark reference and the flat
// field, and runs nothing. An analysis segmented by hand (HandSegmented: drawn
// in Draw ROIs, or cut in Segmentation) takes all four: a way that segments
// stops at the hand step for the operator and runs every step around it.
//
// A MEASUREMENT IS REPEATED ONCE FOR EVERY RUN IT HAD (RoutineSteps): Puncta
// count on two channels, or Intensity on whole selections and again in a mask,
// are steps of their own, in the order the first analysis ran them.
//
// EVALUATED WHEN IT IS NEEDED, NOT AT STARTUP: the launcher's RepeatModule()
// reads this file when the button is pressed, or when the repeat's crash
// marker is found as the menu opens, so a fault here costs this button and
// nothing else, as a fault in App server.js costs the two apps. The file is
// one function expression called at once; its value is the launcher's handle.
//
// IT RUNS IN THE LAUNCHER'S SCOPE. The launcher evaluates it with eval(), so
// it calls the launcher's own functions rather than restating them:
// ExperimentRoot, ResultsFolderName, IsResultsFolder, ConfigPath, ReadFile,
// ReadFileUtf8, EnsureSlash, FolderName, FindEntryById, FindLinkById,
// RunEntry, SetBusy, ReadState, Render, OpenLink, MeasuredRoot, FoldersHolding,
// WriteExperimentToConfig and the repeat marker's four functions, and it reads
// manifest, frame, ROOT, DOC_REL, DARK_REFERENCE_REL and SELECTION_FOLDERS.
//
// THE CHAIN. The menu runs each program through RunEntry, as a press on its
// card does, with the ImageJ property FluoroMAP.repeat set (REPEAT_KEY:
// source, state, overwrite, record, run - SetRepeatKey). End of run.js, seeing
// it, opens no window: it leaves "repeat" in FluoroMAP.proceed and its message
// in FluoroMAP.carry. RunEntry's `finally` hands both here (StepEnded):
// "repeat" means the program finished, so Done.<step> is written and the next
// step starts; anything else - exit(), an abort, an error, a window with
// nothing to go on to - stops the chain where it is and keeps its progress,
// except that a measurement may be left out and the chain go on (AskGoOn).
//
// THE PROGRESS FILE, Staging/Repeat analysis progress.txt in the experiment's
// documentation, key=value, every write to a temporary file then a rename
// (WriteAtomic), so a crash mid-write leaves the old file whole:
//   Format, Source (the settings folder), SourceCompleted (its
//   SegmentationCompleted), Mode (MODE_ALL, MODE_SEGMENT or MODE_MEASURE), Started,
//   Overwrite, Rerun.<folder>=1|0, Started.<step>, Done.<step>, Said.<step>
//   (the step's message, its line breaks escaped: Flatten), Skipped.<step> (a
//   measurement that stopped, left out: AskGoOn), Checkpoint=qc|skip|none
//   (none: nothing for the optional step to check, so it was not asked), and
//   Done.MP.<folder>, reserved for Measurement processing.
// Removed when the repeat ends; Records/Repeat analysis record.txt is written.
//
// RESUMING walks the steps from the top and skips a Done. step only while the
// disk agrees (StepOnDisk), since a record is believed only as far as the disk
// agrees; the first step that fails is where it resumes, with state=resume if
// it had started. The config is seeded again first, and nothing already
// answered is asked again.
//
// ES5 FOR BOTH ENGINES (rulebook, Which JavaScript engine answers): var only,
// Packages.* names, object-literal adapters, every Java constant read off its
// declaring type, Color(int), f["delete"](), and every drawString coordinate
// an int32.
//////////////////////////////////////////////////////////////////////////////

(function () {

var JFile   = Packages.java.io.File;
var JSystem = Packages.java.lang.System;
var JThread = Packages.java.lang.Thread;
var JRunly  = Packages.java.lang.Runnable;
var Swing   = Packages.javax.swing;
var Awt     = Packages.java.awt;
var IJ      = Packages.ij.IJ;

// What a finished analysis keeps, under its documentation folder (DocFile in
// the segmentation block, AssembleMeasurementRecord in the measurement block)
var SETTINGS_FOLDER = "Repeat analysis settings";
var SEG_FILE        = "Segmentation settings.txt";
var MEAS_FILE       = "Measurement settings.txt";
// MEAS_FILE copied into the open experiment's own settings folder, for its
// routines' windows to open on (the measurement block's AppliedSettingsLines)
var APPLIED_FILE    = "Applied measurement settings.txt";
// The header of Segmentation settings.txt (WriteSegmentationSettings): every
// other key with no "." is a config key, written as its stage patches it
// (RebuiltBy, on an analysis whose cells were rebuilt)
var HEADER_KEYS = ["Format", "FluoroMAP", "Software", "Source", "SegmentedBy", "SegmentationCompleted", "RebuiltBy"];
// The splitting methods that run with no window: Cell separation's
// SplitMethodAutomatic, restated (Refusal)
var SPLIT_AUTOMATIC = ["Nuclei", "NucleusSplit", "Cellpose", "CellposeBorders"];
// The splitting methods FluoroMAP had and removed, by their SplitMethod token:
// Image processing's SplitRemovedName, restated (Refusal)
var SPLIT_REMOVED = { "Shape": "By shape", "Dim": "By dim borders", "Membrane": "By membrane" };
// The ways of joining time series FluoroMAP had and removed, in the words
// Setup's record held them (Refusal)
var SERIES_REMOVED = ["Group by filename prefix", "One series per condition folder"];
// Under DOC_REL in the experiment's results folder. DocFile files a
// "progress.txt" in Staging/ and a "record.txt" in Records/, so these are
// where the macros' own rules would put them.
var PROGRESS_REL = "Staging/Repeat analysis progress.txt";
var RECORD_REL   = "Records/Repeat analysis record.txt";
// Measurement processing's saves (App server.js, SAVE_DIR), in the results folder
var MP_DIR  = "_RESULTS - Measurement processing";
// Where saves went before that name: an experiment may still hold them
var MP_DIR_EARLIER = "Measurement processing";
var MP_FILE = "Settings.json";
// End of run.js's REPEAT_KEY and REPEAT_DONE: move one, move the other
var REPEAT_KEY  = "FluoroMAP.repeat";
var REPEAT_DONE = "repeat";
// The progress window's own keys: the window in ImageJ's object store, and a
// system property a program may post "<state>|<detail>" to for the step
// running (review: the operator's turn), as a step list's rows are posted
var WINDOW_KEY = "FluoroMAP.repeat.window";
var NOW_PROP   = "fluoromap.repeat.now";
var SHEET_REL  = "Shared scripts/Options sheet.js";
// Folders the search may visit before it gives up and says so
var WALK_LIMIT = 20000;
// Image processing's trail entry (RecordStageSection: ordinal 4)
var IP_TRAIL    = /^4 Image processing ([0-9]{14}) trail\.txt$/;
var ROUTINE_KEY = /^Routine\.([0-9]+)$/;
var RUN_KEY     = /^Run\.([0-9]+)$/;
var QC_MARK     = "\nQuality check (";

var TITLE            = "Repeat analysis";
var BUTTON_RUN       = "Run start to finish";
var BUTTON_SEGMENT   = "Run segmentation only";
var BUTTON_MEASURE   = "Run measurements only";
var BUTTON_APPLY     = "Apply settings only";
var BUTTON_APPLY_HERE = "Apply settings";
// The macros' repeat refusals name BUTTON_OVERWRITE: change them with it
var BUTTON_KEEP      = "Keep and exit";
var BUTTON_OVERWRITE = "Overwrite and continue";
var CHOICE_QC        = "Run the quality check";
var CHOICE_SKIP      = "Go on to the measurements";
// The same answer where no measurement comes after the quality check
var CHOICE_FINISH    = "Finish without it";
var CHOICE_STOP      = "Stop here";
var CHOICE_GO_ON     = "Go on without it";
var BUTTON_CANCEL    = "Cancel";
var BUTTON_CONTINUE  = "Continue";
// A measurement left out, as its row in the progress window says it
var LEFT_OUT         = "left out";
// The progress file's Mode: Run start to finish, Run segmentation only, Run
// measurements only
var MODE_ALL     = "hands off";
var MODE_SEGMENT = "segmentation only";
var MODE_MEASURE = "measurements only";
// What a type of data's selections are called in a sentence, by the
// manifest's type ids (FLUOROMAP_DATA_TYPES)
var KIND_WORDS = { single: "single-slice", z: "z-stack", t: "time series", zt: "z-stack time series" };
// The one folder of selections a single program reads alone: FRAP and FDAP,
// whose record this is. No other program reads it (KindFolders)
var FRAP_RECORD = "FRAP and FDAP";
var FRAP_FOLDER = "FRAP Series";
// Setup's Channel type answers by the config's ChannelContent<n>, where the
// two differ
var CONTENT_WORDS = { Cell: "Whole cell" };
// How wide a sentence may run before it wraps, in pixels: in the window before
// Run measurements only (CheckSpec), and in a part's card on the start window
var LINE_W = 780;
var PART_W = 400;
// The most measurements the start window's card lists before it scrolls, a
// row's height, and the height of everything else in the window at its fullest:
// a screen with less room lists fewer (PartRoom)
var PART_ROWS = 12;
var PART_ROW_H = 23;
var PART_REST = 580;

// ===========================================================================
// small pieces
// ===========================================================================

function Str(v) { return (v === null || typeof v === "undefined") ? "" : "" + v; }
function Trim(s) { return Str(s).replace(/^\s+|\s+$/g, ""); }
function SplitLines(text) { return Str(text).replace(/\r/g, "").split("\n"); }
function Pad2(n) { return (n < 10 ? "0" : "") + n; }

// "YYYY-MM-DD HH:MM:SS" in local time, as the macros' TimeStamp writes it
function StampOf(d) {
	return d.getFullYear() + "-" + Pad2(d.getMonth() + 1) + "-" + Pad2(d.getDate()) + " "
	     + Pad2(d.getHours()) + ":" + Pad2(d.getMinutes()) + ":" + Pad2(d.getSeconds());
}
function NowStamp() { return StampOf(new Date()); }
// A stamp as a person reads it, on the 12-hour clock: "YYYY-MM-DD h:MM:SS PM".
// For words only: a stamp that code reads back stays as StampOf wrote it, since
// its digits are what orders two of them (NotBefore).
function ShownStamp(stamp) {
	var s = Str(stamp);
	if (!/^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}(:[0-9]{2})?$/.test(s)) return s;
	var hour = parseInt(s.substring(11, 13), 10);
	return s.substring(0, 11) + ((hour % 12 === 0) ? 12 : hour % 12) + s.substring(13) + (hour >= 12 ? " PM" : " AM");
}
function ClockOf(stamp) { return ShownStamp(Str(stamp).substring(0, 16)).substring(11); }

/* A time is not before another: both as their 14 digits (a stamp, or a trail
 * entry's name), compared as text, which orders equal-length digit strings as
 * numbers. False when either is not a whole stamp.
 */
function NotBefore(a, b) {
	var x = Str(a).replace(/[^0-9]/g, ""), y = Str(b).replace(/[^0-9]/g, "");
	if (x.length !== 14 || y.length !== 14) return false;
	return x >= y;
}

function IsFile(p) { return new JFile(p).isFile(); }
function IsDir(p) { return new JFile(p).isDirectory(); }

function Canonical(p) {
	try { return "" + new JFile(p).getCanonicalPath(); }
	catch (e) { return "" + new JFile(p).getAbsolutePath(); }
}

function ParentOf(p) {
	var f = new JFile(Str(p)).getParentFile();
	return (f == null) ? "" : EnsureSlash("" + f.getPath());
}

// A file's or folder's modified time as a stamp; "" when it has none
function ModifiedStamp(p) {
	var ms = parseFloat("" + new JFile(p).lastModified());
	return (ms > 0) ? StampOf(new Date(ms)) : "";
}

// key=value lines, the FIRST value of a key kept, as GetStoredParameter reads
function KeyValues(text) {
	var out = {};
	var lines = SplitLines(text);
	for (var i = 0; i < lines.length; i++) {
		var eq = lines[i].indexOf("=");
		if (eq < 1) continue;
		var k = lines[i].substring(0, eq);
		if (Object.prototype.hasOwnProperty.call(out, k)) continue;
		out[k] = lines[i].substring(eq + 1);
	}
	return out;
}

function Get(o, k) { return Object.prototype.hasOwnProperty.call(o, k) ? Str(o[k]) : ""; }

// "a", "a and b", "a, b and c"
function AndList(list) {
	if (list.length === 0) return "";
	if (list.length === 1) return Str(list[0]);
	return list.slice(0, list.length - 1).join(", ") + " and " + list[list.length - 1];
}

// The files in a folder whose names match, sorted; none for no folder
function Matching(dir, pattern) {
	var out = [];
	var subs = new JFile(dir).listFiles();
	if (subs == null) return out;
	for (var i = 0; i < subs.length; i++) {
		var name = "" + subs[i].getName();
		if (subs[i].isFile() && pattern.test(name)) out.push(name);
	}
	out.sort();
	return out;
}

/* THE EXPERIMENT'S RESULTS FOLDER, by name, whether or not it exists yet: the
 * repeat writes its progress there before Setup has made it. ResultsRoot would
 * answer the experiment folder itself until then. A _FluoroMAP Results folder
 * chosen as the experiment is its own.
 */
function ResultsDir(root) {
	if (IsResultsFolder(root)) return EnsureSlash(root);
	return root + ResultsFolderName(root) + "/";
}

/* WHERE A REPEAT WORKS: Run measurements only where the measurement programs
 * read and write (the launcher's MeasuredRoot), which is the folder chosen
 * itself when its condition folders hold the selections; otherwise the results
 * folder, made or not.
 */
function RunDir(root, mode) {
	return (mode === MODE_MEASURE) ? MeasuredRoot(root) : ResultsDir(root);
}

function ProgressIn(rr) { return rr + DOC_REL + PROGRESS_REL; }

function ProgressPath(root) {
	return ProgressIn(ResultsDir(root));
}

// Every place a repeat on this experiment may have kept its progress (RunDir)
function ProgressPaths(root) {
	var out = [ProgressPath(root)];
	var measured = ProgressIn(MeasuredRoot(root));
	if (measured !== out[0]) out.push(measured);
	return out;
}

function DropProgress(root) {
	var paths = ProgressPaths(root);
	for (var i = 0; i < paths.length; i++) {
		var f = new JFile(paths[i]);
		if (f.exists()) f["delete"]();
	}
}

// ===========================================================================
// writing: a temporary file, then a rename over the old one
// ===========================================================================

function SaveUtf8(path, text) {
	var out = null;
	try {
		out = new Packages.java.io.FileOutputStream(path);
		out.write(new Packages.java.lang.String(Str(text)).getBytes(Packages.java.nio.charset.StandardCharsets.UTF_8));
		return "";
	} catch (e) {
		return "" + e;
	} finally {
		if (out !== null) { try { out.close(); } catch (e2) { } }
	}
}

// A Java CopyOption[], built rather than left to the engines' varargs
function CopyOptions(list) {
	var arr = Packages.java.lang.reflect.Array.newInstance(
		Packages.java.lang.Class.forName("java.nio.file.CopyOption"), list.length);
	for (var i = 0; i < list.length; i++) arr[i] = list[i];
	return arr;
}

/* The rename. ATOMIC_MOVE first, so a reader sees the old file or the new one
 * and never a half; a file system that cannot (AtomicMoveNotSupported, or a
 * target it will not replace atomically) gets REPLACE_EXISTING, still one
 * rename. "" when it moved, the reason otherwise.
 */
function MoveOver(from, to) {
	var Files = Packages.java.nio.file.Files;
	var Opt = Packages.java.nio.file.StandardCopyOption;
	try {
		Files.move(from.toPath(), to.toPath(), CopyOptions([Opt.ATOMIC_MOVE]));
		return "";
	} catch (e) {
		try {
			Files.move(from.toPath(), to.toPath(), CopyOptions([Opt.REPLACE_EXISTING]));
			return "";
		} catch (e2) {
			try { from["delete"](); } catch (e3) { }
			return "" + e2;
		}
	}
}

/* Every file the repeat writes goes through here: written beside its place as
 * <name>.tmp, then renamed over it, its folder made first. viaImageJ writes as
 * the macros' File.saveString does (the config, which they read back); the
 * rest are UTF-8, read back with ReadFileUtf8. "" when written.
 */
function WriteAtomic(path, text, viaImageJ) {
	try {
		var target = new JFile(path);
		var dir = target.getParentFile();
		if (dir != null && !dir.isDirectory()) dir.mkdirs();
		var tmp = new JFile(path + ".tmp");
		var err;
		if (viaImageJ) {
			err = IJ.saveString(Str(text), "" + tmp.getPath());
			err = (err == null) ? "" : Str(err);
		} else {
			err = SaveUtf8("" + tmp.getPath(), text);
		}
		if (err !== "") return err + "\n" + tmp.getPath();
		if (!tmp.isFile()) return "Nothing was written to\n" + tmp.getPath();
		return MoveOver(tmp, target);
	} catch (e) {
		return "" + e;
	}
}

// ===========================================================================
// the folder search and the finished analysis
// ===========================================================================

/* DOWN FROM THE FOLDER CHOSEN, for every folder named exactly Repeat analysis
 * settings that holds Segmentation settings.txt. A folder whose name starts
 * with "." is not entered (a save in progress, a system folder). A match is
 * not entered either. A folder reached twice (a junction pointing back up) is
 * walked once, and past WALK_LIMIT folders the search stops and says so.
 *
 * ownDir, the open experiment's results folder: a match inside it is set
 * aside in `own`, so choosing the folder that holds both replicates finds the
 * one to repeat, and a search that finds only the experiment's own says that.
 */
function FindSettings(start, ownDir) {
	var res = { found: [], own: [], error: "" };
	var sep = "" + JFile.separator;
	var own = (Str(ownDir) !== "") ? Canonical(ownDir) + sep : "";
	// A Java map, not a script object: in the menu's engine, kept for the
	// session, Nashorn loses keys from an object past 511 built again with
	// each key looked up before it is set, so a later press skipped folders
	// never walked
	var seen = new Packages.java.util.HashMap();
	var visited = 0;
	var stack = [new JFile(Str(start))];
	while (stack.length > 0) {
		var dir = stack.pop();
		if (!dir.isDirectory()) continue;
		var key = Canonical("" + dir.getPath());
		if (seen.containsKey(key)) continue;
		seen.put(key, "");
		visited++;
		if (visited > WALK_LIMIT) {
			res.error = "The folder chosen holds more than " + WALK_LIMIT + " folders, too many to search:\n\n"
			          + start + "\n\nChoose a folder nearer the analysis to repeat.";
			return res;
		}
		if (("" + dir.getName()) === SETTINGS_FOLDER && new JFile(dir, SEG_FILE).isFile()) {
			var p = EnsureSlash("" + dir.getPath());
			if (own !== "" && (key + sep).indexOf(own) === 0) res.own.push(p);
			else res.found.push(p);
			continue;
		}
		var subs = dir.listFiles();
		if (subs == null) continue;
		for (var i = subs.length - 1; i >= 0; i--) {
			if (!subs[i].isDirectory()) continue;
			if (("" + subs[i].getName()).charAt(0) === ".") continue;
			stack.push(subs[i]);
		}
	}
	res.found.sort();
	res.own.sort();
	return res;
}

// A settings file this version cannot read, which bars every way on. text is
// one of the two files, null for a Measurement settings.txt that is not there
function Refusal(text, path) {
	if (text === null) return "";
	var format = Get(KeyValues(text), "Format");
	if (format === "") {
		return "This settings file is incomplete, so it cannot be used. It has no Format line:\n\n" + path;
	}
	if (format !== "1") {
		return "This analysis's settings are in a newer format (Format " + format
		     + ") than this version of FluoroMAP can read:\n\n" + path;
	}
	return "";
}

/* A SEGMENTATION THIS VERSION CANNOT REPEAT, which bars every way on but Run
 * measurements only, which segments nothing: { says: the message, note: the
 * line under a greyed button }, null when it can.
 */
function SegmentationRefusal(seg) {
	/* A way of joining time series FluoroMAP no longer has is refused by name
	 * (warn, never fall back): Setup would otherwise join by sub-folder
	 * instead, or find nothing to join, and say nothing.
	 */
	var grouping = Get(seg, "Series.SeriesGrouping");
	if (SERIES_REMOVED.indexOf(grouping) >= 0) {
		return { says: "This analysis joined its time series by \"" + grouping + "\", which FluoroMAP no longer has.\n\n"
			+ "Its segmentation cannot be repeated. Run a new analysis, with each time series in a sub-folder of its condition folder.",
			note: "It joined its time series by \"" + grouping + "\", which FluoroMAP no longer has" };
	}
	/* A splitting method or option FluoroMAP no longer has is refused by name
	 * (warn, never fall back), its settings run or only applied: either
	 * would seed a method Image processing refuses. SPLIT_REMOVED restates Image
	 * processing's SplitRemovedName.
	 */
	var gone = Get(SPLIT_REMOVED, Get(seg, "SplitMethod"));
	if (gone === "" && Get(seg, "SplitUseNuclei") === "1") gone = "with Nuclei-assisted borders";
	if (gone !== "") {
		return { says: "This analysis split touching objects " + gone + ", which FluoroMAP no longer has.\n\n"
			+ "Its segmentation cannot be repeated. Run a new analysis and choose By nuclei, Cellpose borders, By hand or Cellpose.",
			note: "It split touching objects " + gone + ", which FluoroMAP no longer has" };
	}
	return null;
}

/* HOW THE FINISHED ANALYSIS WAS SEGMENTED BY HAND, if it was (hand
 * segmentation bars only the hand step, never the settings
 * and automated steps around it): "drawn", its outlines drawn in Draw ROIs;
 * "cut", its touching objects left to be cut by hand in Segmentation (a
 * SplitMethod outside SPLIT_AUTOMATIC, Cell separation's SplitMethodAutomatic
 * restated: any other value, absent included, opens its start window); "" when
 * its segmentation ran by itself. A way that segments runs the drawn branch's
 * chain (ChainEntries) and stops at the hand step for the operator, everything
 * before and after it run as for any analysis.
 */
function HandSegmented(seg) {
	if (Get(seg, "SegmentedBy") === "Draw ROIs") return "drawn";
	if (SPLIT_AUTOMATIC.indexOf(Get(seg, "SplitMethod")) < 0) return "cut";
	return "";
}

// A FRAP or FDAP analysis, by the region shape its Image processing was given
function FrapAnalysis(A) {
	var shape = Get(A.seg, "BleachShape");
	return A.hand === "drawn" && shape !== "" && shape !== "Disabled";
}

/* THE HAND STEP, in the start window's words, "" for none: Draw ROIs (on a
 * FRAP or FDAP setup, by its BleachShape, the confirmation of each series's
 * regions), or Segmentation's paint screen where the first analysis cut by hand
 * (Separation.Mode=hand, Cell separation's SeparationRepeatSettings), its start
 * window where it kept no answer, and nothing where it saved every object whole
 * (Separation.Mode=auto), which a repeat does again with no window.
 */
function HandStep(A) {
	if (A.hand === "drawn") return FrapAnalysis(A) ? "You confirm the regions on each series" : "You draw the outlines on the new images";
	if (A.hand !== "cut") return "";
	var mode = Get(A.seg, "Separation.Mode");
	if (mode === "auto") return "";
	return (mode === "hand") ? "You cut touching objects by hand" : "You choose how to separate touching objects";
}

/* What the repeat needs from the finished analysis, read once. src is its
 * settings folder, with its slash. The settings folder's parent is that
 * analysis's documentation folder, and its grandparent the analysis's results
 * folder, which holds its records and Measurement processing's saves.
 */
function ReadAnalysis(src) {
	var A = { src: EnsureSlash(src), segText: null, seg: {}, measText: null, meas: {},
	          routines: [], missing: [], mp: [], name: "", docDir: "", resDir: "", refusal: "", noSeg: null, hand: "" };
	A.segText = ReadFile(A.src + SEG_FILE);
	A.docDir = ParentOf(A.src);
	A.resDir = (A.docDir !== "") ? ParentOf(A.docDir) : "";
	if (A.segText === null) {
		A.refusal = "The settings file cannot be found:\n\n" + A.src + SEG_FILE;
		return A;
	}
	A.seg = KeyValues(A.segText);
	A.name = Trim(Get(A.seg, "Source"));
	if (A.name === "") A.name = FolderName(A.resDir);
	A.measText = ReadFile(A.src + MEAS_FILE);
	A.meas = KeyValues(A.measText);
	var r = RoutineSteps(A.measText);
	A.routines = r.steps;
	A.missing = r.missing;
	A.mp = (A.resDir !== "") ? MpResults(A.resDir + MP_DIR + "/").concat(MpResults(A.resDir + MP_DIR_EARLIER + "/")) : [];
	A.refusal = Refusal(A.segText, A.src + SEG_FILE);
	if (A.refusal === "") A.refusal = Refusal(A.measText, A.src + MEAS_FILE);
	A.noSeg = SegmentationRefusal(A.seg);
	A.hand = HandSegmented(A.seg);
	return A;
}

// The settings folder still holds the analysis a repeat started from: the
// same SegmentationCompleted, so it has not been segmented again since
function SourceStill(src, completed) {
	if (Str(src) === "" || !IsFile(src + SEG_FILE)) return false;
	return Get(KeyValues(ReadFile(src + SEG_FILE)), "SegmentationCompleted") === Str(completed);
}

// ===========================================================================
// the measurement routines it ran, and the chain
// ===========================================================================

/* The entry whose `record` is the name a routine's Measurement record entry
 * carries (WriteMeasurementEntry's first argument), or null: a routine the
 * menu does not run. Check manifest.js holds each record to its macro.
 */
/* The entry that writes the record `name`: its `record` exactly, or, for an
 * entry whose `record` ends " - " (Other structure's "Other structure - ",
 * one record per structure the operator names, or Puncta count's
 * "Puncta count - ", one per channel), any longer name starting with it, so
 * each structure and each channel is a step of its own.
 */
function EntryForRecord(name) {
	var byPrefix = null;
	for (var g = 0; g < manifest.groups.length; g++) {
		var entries = manifest.groups[g].entries;
		if (!entries) continue;
		for (var e = 0; e < entries.length; e++) {
			var rec = Str(entries[e].record);
			if (rec === name) return entries[e];
			var isPrefix = rec.length > 3 && rec.substring(rec.length - 3) === " - ";
			if (isPrefix && byPrefix === null && name.length > rec.length && name.indexOf(rec) === 0) byPrefix = entries[e];
		}
	}
	return byPrefix;
}

/* EVERY RUN THE FIRST ANALYSIS MEASURED WITH, in the order they ran: a step for
 * each section of Measurement settings.txt (the measurement block's
 * AssembleMeasurementRecord), a Routine.<n> line, the record name, then
 * Run.<n>, the run's own name, then its settings. A program run on two channels,
 * in two masks, or on whole selections and in a mask has a section for each,
 * so each is a step. A step:
 *   record, run   the two names. run is "" in a file from before runs had one
 *   entry         the manifest entry that writes the record
 *   mask          the mask it measured in ("Nuclear_Mask"), "" for none
 *   thresholds    Colocalization's channel thresholds taken from masks
 *   needs         every mask it reads: { folder, mask }
 *   fixed         a run that only saved one mask for every frame
 * The names no entry carries are in `missing`, each once.
 */
function RoutineSteps(measText) {
	var out = { steps: [], missing: [] };
	var secs = MeasurementRuns(measText);
	var seen = {};
	for (var j = 0; j < secs.length; j++) {
		var s = secs[j];
		var key = "r" + (s.run !== "" ? s.run : s.record);
		if (s.record === "" || seen[key] === true) continue;
		seen[key] = true;
		s.entry = EntryForRecord(s.record);
		if (s.entry !== null) out.steps.push(s);
		else if (out.missing.indexOf(s.record) < 0) out.missing.push(s.record);
	}
	out.steps = OrderByMasks(out.steps);
	return out;
}

/* Measurement settings.txt's sections, in order of n, read in file order so
 * each key belongs to the Routine line above it. A mask is a value
 * "<folder>|<mask>" (the measurement block's MaskRepeatValue), under
 * <prefix>.Mask for the one the run measured in and <prefix>.Mask.Channel<n>
 * for a Colocalization threshold.
 */
function MeasurementRuns(measText) {
	var secs = [], now = null;
	var lines = SplitLines(measText);
	for (var i = 0; i < lines.length; i++) {
		var eq = lines[i].indexOf("=");
		if (eq < 1) continue;
		var key = lines[i].substring(0, eq);
		var value = Trim(lines[i].substring(eq + 1));
		var m = ROUTINE_KEY.exec(key);
		if (m !== null) {
			now = { n: parseInt(m[1], 10), record: value, run: "", entry: null, mask: "", thresholds: [], needs: [], fixed: false };
			secs.push(now);
			continue;
		}
		if (now === null) continue;
		if (RUN_KEY.exec(key) !== null) { now.run = value; continue; }
		if (/\.Masks$/.test(key) && value === "fixed") now.fixed = true;
		var at = /\.Mask(\.Channel[0-9]+)?$/.exec(key);
		var held = /^(_Measurement - [^|]+)\|(.+)$/.exec(value);
		if (at === null || held === null) continue;
		now.needs.push({ folder: held[1], mask: held[2] });
		if (at[1]) now.thresholds.push(held[2]);
		else now.mask = held[2];
	}
	secs.sort(function (a, b) { return a.n - b.n; });
	return secs;
}

/* A MEASUREMENT IN ANOTHER ONE'S MASK RUNS AFTER IT: the block's
 * MaskRepeatApply stops a repeat whose mask is not saved yet. The step that
 * saves a folder's masks is the one whose own folder that is, with no mask in
 * its name (StepFolder's base). A mask for every frame at once
 * (<mask>_Fixed) comes from the run that saved it, and never from the
 * program's other runs, nor theirs from it.
 */
function StepSaves(step, need) {
	if (StepBase(step) !== need.folder) return false;
	return step.fixed === /_Fixed$/.test(need.mask);
}

/* The folder a step's masks go in, and its results when it measures in no
 * mask: its entry's `result`, or, for an entry whose record is a prefix (Other
 * structure's, Puncta count's), its `result` with what follows the prefix in
 * the step's own record put in place of its <part> ("Other structure T - ER"
 * is _Measurement - ER T, "Puncta count - Channel2" _Measurement -
 * Puncta_Channel2). "" for a program that writes into the condition folders,
 * the CellProfiler exports.
 */
function StepBase(step) {
	var res = Str(step.entry.result).replace(/\/$/, "");
	if (res.indexOf("_Measurement - ") !== 0) return "";
	var from = res.indexOf("<"), to = res.indexOf(">");
	if (from < 0 || to < from) return res;
	var rec = Str(step.entry.record);
	return res.substring(0, from) + Str(step.record).substring(rec.length) + res.substring(to + 1);
}

/* The folder a step's results go in: its base, and what its run's name adds to
 * its record name, the mask it measured in (the block's MeasureEntryName and
 * MeasureFolderName add the same).
 */
function StepFolder(step) {
	var base = StepBase(step);
	if (base === "" || step.fixed || Str(step.run).indexOf(step.record) !== 0) return base;
	return base + step.run.substring(step.record.length);
}

/* THE ORDER, the one the measurements ran in, except that a step waits for a
 * mask a step in the list saves: each time, the first step left whose every
 * mask has had a step that saves it placed already, or has none in the list.
 * One that saves it is enough: with Puncta count on Channel 1, on Channel 2 in
 * Channel 1's mask, then on Channel 1 again in Channel 2's, every step's mask
 * is there when it runs, though each channel's program also runs after. A
 * cycle places its first step left, and the repeat then stops on its mask
 * with the program's own message.
 */
function OrderByMasks(steps) {
	var left = steps.slice(0);
	var out = [];
	function Saved(list, need) {
		for (var p = 0; p < list.length; p++) {
			if (StepSaves(list[p], need)) return true;
		}
		return false;
	}
	while (left.length > 0) {
		var pick = 0;
		for (var i = 0; i < left.length; i++) {
			var waits = false;
			for (var w = 0; w < left[i].needs.length; w++) {
				var need = left[i].needs[w];
				if (!Saved(out, need) && Saved(left, need)) waits = true;
			}
			if (!waits) { pick = i; break; }
		}
		out.push(left.splice(pick, 1)[0]);
	}
	return out;
}

// A mask's name as a person reads it: "Puncta mask Channel2"
function MaskWords(mask) {
	return Str(mask).replace(/_/g, " ").replace(/\bMask\b/, "mask");
}

/* What the windows and the record call a step: its card's label, or its record
 * for a program with a record per structure or per channel ("Other structure -
 * ER"), then the mask it measured in and any channel thresholds from masks, so
 * two runs of one program read apart.
 */
function RunLabel(step) {
	var rec = Str(step.entry.record);
	var label = (rec.length > 3 && rec.substring(rec.length - 3) === " - ") ? "" + step.record : "" + step.entry.label;
	if (step.fixed) return label + ", one mask for every frame";
	if (step.mask !== "") label += " in " + MaskWords(step.mask);
	if (step.thresholds.length > 0) {
		var from = [];
		for (var i = 0; i < step.thresholds.length; i++) from.push(MaskWords(step.thresholds[i]));
		label += ", thresholds from " + AndList(from);
	}
	return label;
}

function RunLabels(steps) {
	var out = [];
	for (var i = 0; i < steps.length; i++) out.push(RunLabel(steps[i]));
	return out;
}

/* THE PROGRAMS BEFORE THE MEASUREMENTS, from the manifest: its repeat.start,
 * then each entry's `next` while that names an entry. The manifest says what
 * comes next and nowhere else does: Setup, Image processing, Segmentation,
 * Quality check, whose next is a screen. An analysis drawn by hand (hand
 * "drawn", HandSegmented) starts instead at the Hand-drawn segmentation's
 * first entry (BranchStartId): Setup, Image processing, Draw ROIs, Quality
 * check.
 */
function ChainEntries(hand) {
	var out = [];
	var id = (manifest.repeat && manifest.repeat.start) ? "" + manifest.repeat.start : "";
	if (Str(hand) === "drawn") id = BranchStartId("Manual");
	for (var guard = 0; id !== "" && guard < 32; guard++) {
		var e = FindEntryById(id);
		if (e === null) break;
		out.push(e);
		id = e.next ? "" + e.next : "";
	}
	return out;
}

/* The first entry of the ordered group whose branch is `branch` (Manual, the
 * Hand-drawn segmentation's, the Branch= stamp its Image processing writes),
 * "" when the manifest has none: where a repeat of an analysis drawn by hand
 * starts, its chain then following each entry's next as from repeat.start.
 */
function BranchStartId(branch) {
	for (var g = 0; g < manifest.groups.length; g++) {
		var grp = manifest.groups[g];
		if (Str(grp.branch) !== branch || grp.ordered !== true) continue;
		if (grp.entries && grp.entries.length > 0) return "" + grp.entries[0].id;
	}
	return "";
}

function AppLink() {
	return (manifest.repeat && manifest.repeat.app) ? FindLinkById("" + manifest.repeat.app) : null;
}

/* The steps, in order: the chain (an `optional` entry is asked about first:
 * the checkpoint), every measurement run, and Measurement processing when a
 * saved result is ticked. Run measurements only (mode) has no chain, and Run
 * segmentation only nothing after it. key names the step in the progress file:
 * the entry's label for the chain, the run's name for a measurement (its record
 * name in a file with no run names), the app's label. hand is the analysis's
 * HandSegmented, which picks the chain.
 */
function PlanSteps(routines, withApp, hand, mode) {
	var steps = [];
	var chain = (mode === MODE_MEASURE) ? [] : ChainEntries(hand);
	if (mode === MODE_SEGMENT) { routines = []; withApp = false; }
	for (var i = 0; i < chain.length; i++) {
		steps.push({ key: "" + chain[i].label, label: "" + chain[i].label, entry: chain[i],
		             kind: chain[i].optional === true ? "optional" : "program" });
	}
	for (var j = 0; j < routines.length; j++) {
		var r = routines[j];
		steps.push({ key: r.run !== "" ? r.run : r.record, label: RunLabel(r), record: r.record, run: r.run,
		             entry: r.entry, kind: "routine" });
	}
	var link = withApp ? AppLink() : null;
	if (link !== null) steps.push({ key: "" + link.label, label: "" + link.label, link: link, kind: "app" });
	return steps;
}

// ===========================================================================
// the progress file
// ===========================================================================

function PNew() { return { keys: [], vals: [] }; }

function PFind(P, k) {
	for (var i = 0; i < P.keys.length; i++) {
		if (P.keys[i] === k) return i;
	}
	return -1;
}

function PHas(P, k) { return PFind(P, k) >= 0; }
function PGet(P, k) { var i = PFind(P, k); return (i < 0) ? "" : P.vals[i]; }

// A key already there keeps its place and takes the value; a new one goes last.
// A value is one line.
function PSet(P, k, v) {
	var val = Str(v).replace(/[\r\n]+/g, " ");
	var i = PFind(P, k);
	if (i < 0) { P.keys.push(k); P.vals.push(val); }
	else P.vals[i] = val;
}

function PDel(P, k) {
	for (var i = P.keys.length - 1; i >= 0; i--) {
		if (P.keys[i] === k) { P.keys.splice(i, 1); P.vals.splice(i, 1); }
	}
}

function PParse(text) {
	var P = PNew();
	var lines = SplitLines(text);
	for (var i = 0; i < lines.length; i++) {
		var eq = lines[i].indexOf("=");
		if (eq < 1) continue;
		var k = lines[i].substring(0, eq);
		if (PHas(P, k)) continue;
		P.keys.push(k);
		P.vals.push(lines[i].substring(eq + 1));
	}
	return P;
}

function PText(P) {
	var out = "";
	for (var i = 0; i < P.keys.length; i++) out += P.keys[i] + "=" + P.vals[i] + "\n";
	return out;
}

/* A step's message on one line: a backslash doubled, a line break written
 * as backslash n. Unflatten undoes it exactly.
 */
function Flatten(text) {
	return Str(text).replace(/\r/g, "").replace(/\\/g, "\\\\").replace(/\n/g, "\\n");
}

function Unflatten(text) {
	var s = Str(text), out = "";
	for (var i = 0; i < s.length; i++) {
		var c = s.charAt(i);
		if (c === "\\" && i + 1 < s.length) {
			var d = s.charAt(i + 1);
			if (d === "n") { out += "\n"; i++; continue; }
			if (d === "\\") { out += "\\"; i++; continue; }
		}
		out += c;
	}
	return out;
}

function ReadProgress(root) {
	var paths = ProgressPaths(root);
	for (var i = 0; i < paths.length; i++) {
		var t = ReadFileUtf8(paths[i]);
		if (t !== null) return PParse(t);
	}
	return null;
}

function AnyRerun(P) {
	for (var i = 0; i < P.keys.length; i++) {
		if (P.keys[i].indexOf("Rerun.") === 0 && P.vals[i] === "1") return true;
	}
	return false;
}

// ===========================================================================
// seeding the config, and the dark reference and flat field
// ===========================================================================

function IsHeaderKey(k) {
	for (var i = 0; i < HEADER_KEYS.length; i++) {
		if (HEADER_KEYS[i] === k) return true;
	}
	return false;
}

/* Every config line of Segmentation settings.txt: a key with no "." that is
 * not a header key, as its stage patched it into the config. Not FilePath,
 * which is the open experiment's.
 */
function ConfigLines(segText) {
	var out = [];
	var lines = SplitLines(segText);
	for (var i = 0; i < lines.length; i++) {
		var eq = lines[i].indexOf("=");
		if (eq < 1) continue;
		var k = lines[i].substring(0, eq);
		if (k.indexOf(".") >= 0 || IsHeaderKey(k) || k === "FilePath") continue;
		out.push(lines[i]);
	}
	return out;
}

/* THE BLOCK'S ConfigPatch, IN JAVASCRIPT: the first value of a patched key
 * wins; an old line of a patched key keeps its place and takes the new value,
 * a second old line of it goes; every other old line stays, empty ones
 * dropped; patched keys not there go at the end. A key is matched with its
 * "=", as GetStoredParameter matches it. oldText null for no file.
 */
function PatchText(oldText, patchLines) {
	var keys = [], news = [], done = [];
	for (var i = 0; i < patchLines.length; i++) {
		var line = Str(patchLines[i]).replace(/\r/g, "");
		var eq = line.indexOf("=");
		if (eq < 1) continue;
		var seen = false;
		for (var j = 0; j < keys.length; j++) {
			if (line.indexOf(keys[j]) === 0) seen = true;
		}
		if (seen) continue;
		keys.push(line.substring(0, eq + 1));
		news.push(line);
		done.push(false);
	}
	var out = "";
	if (oldText !== null && typeof oldText !== "undefined") {
		var old = SplitLines(oldText);
		for (var o = 0; o < old.length; o++) {
			if (old[o] === "") continue;
			var hit = -1;
			for (var h = 0; h < keys.length; h++) {
				if (old[o].indexOf(keys[h]) === 0) hit = h;
			}
			if (hit < 0) { out += old[o] + "\n"; continue; }
			if (done[hit]) continue;
			out += news[hit] + "\n";
			done[hit] = true;
		}
	}
	for (var n = 0; n < keys.length; n++) {
		if (!done[n]) out += news[n] + "\n";
	}
	return out;
}

/* THE NEW EXPERIMENT'S CONFIG FROM THE FINISHED ANALYSIS: FilePath, the open
 * experiment, and the analysis's config lines. A NEW FILE, not a patch over the
 * config there: a step the analysis left Off has no line saying so
 * (SetupAlignment, SetupSeries, SetupDrift), so an On left by an earlier run on
 * this experiment would align, join or register images the analysis never did.
 * Only the experiment's own RepresentativeImage and the bead offsets Setup last
 * calculated on it (LastOffsets..., which it offers) are carried over. goOn, for a
 * repeat that continues: its own steps have written the config since, so it is
 * patched by the block's rules while it is still this experiment's. "" when
 * written, the reason otherwise.
 */
function SeedConfig(root, src, goOn) {
	var text = ReadFile(src + SEG_FILE);
	if (text === null) return "The settings file cannot be found:\n" + src + SEG_FILE;
	var path = ConfigPath();
	var now = ReadFile(path);
	var held = (now === null) ? {} : ParseKeyValues(now);
	var mine = Get(held, "FilePath") !== "" && EnsureSlash(Get(held, "FilePath")) === EnsureSlash(root);
	var patch = ["FilePath=" + root].concat(ConfigLines(text));
	if (mine && Get(held, "RepresentativeImage") !== "") patch.push("RepresentativeImage=" + Get(held, "RepresentativeImage"));
	for (var key in held) {
		if (mine && key.indexOf("LastOffsets") === 0) patch.push(key + "=" + held[key]);
	}
	return WriteAtomic(path, PatchText((mine && goOn === true) ? now : null, patch), true);
}

function CopyOne(from, to) {
	var t = new JFile(to);
	var dir = t.getParentFile();
	if (dir != null && !dir.isDirectory()) dir.mkdirs();
	Packages.java.nio.file.Files.copy(new JFile(from).toPath(), t.toPath(),
		CopyOptions([Packages.java.nio.file.StandardCopyOption.REPLACE_EXISTING]));
}

/* THE DARK REFERENCE AND THE FLAT FIELD, UNCHANGED (decision 2): from the
 * finished analysis's documentation folder into the open experiment's, each
 * file that is there, folders made as needed:
 *   Dark reference/Dark reference.txt and Dark reference Channel<d>.tif
 *   Manifests/Flat field choice.txt
 *   Diagnostics/Flat field/Flat field Channel<c>.tif
 * and the finished analysis's Measurement settings.txt as Repeat analysis
 * settings/Applied measurement settings.txt, which the measurement routines'
 * windows open on when no repeat is running them (AppliedSettingsLines). An
 * analysis with no measurement settings leaves none, so one an earlier
 * Repeat analysis copied is deleted, and nothing else in the experiment is
 * deleted. The results folder is made bare: its name alone keeps it from
 * being read as a condition.
 *
 * AN ANALYSIS REBUILT BY REBUILD CELLS (its settings' RebuiltBy) corrected its
 * cells as the rebuild chose, which its flat-field choice does not say: the
 * copied choice's first line is the settings' Flat.Channels (RebuiltChoice),
 * so a rebuild that turned the correction off is repeated without it.
 */
function CopyDocs(A, root) {
	var res = { lines: [], error: "" };
	var from = A.docDir, to = ResultsDir(root) + DOC_REL;
	var dark = DARK_REFERENCE_REL.substring(DOC_REL.length);
	try {
		var darkRecord = IsFile(from + dark + "Dark reference.txt");
		if (darkRecord) CopyOne(from + dark + "Dark reference.txt", to + dark + "Dark reference.txt");
		if (darkRecord) {
			var darkName = ParseKeyValues(ReadFileUtf8(from + dark + "Dark reference.txt")).DarkfieldFolder;
			var marked = MarkDarkFolder(root, darkName);
			if (marked !== "") res.lines.push(marked);
		}
		var darkImages = Matching(from + dark, /^Dark reference Channel[0-9]+\.tif$/);
		for (var i = 0; i < darkImages.length; i++) CopyOne(from + dark + darkImages[i], to + dark + darkImages[i]);
		var choice = IsFile(from + "Manifests/Flat field choice.txt");
		if (choice) CopyOne(from + "Manifests/Flat field choice.txt", to + "Manifests/Flat field choice.txt");
		if (choice && Get(A.seg, "RebuiltBy") !== "" && Object.prototype.hasOwnProperty.call(A.seg, "Flat.Channels")) {
			var rebuilt = RebuiltChoice(ReadFileUtf8(to + "Manifests/Flat field choice.txt"), Get(A.seg, "Flat.Channels"));
			var rbErr = WriteAtomic(to + "Manifests/Flat field choice.txt", rebuilt, false);
			if (rbErr !== "") throw "the flat-field choice could not be written: " + rbErr;
			res.lines.push("Flat field: as the rebuild left " + A.name + ", " + (rebuilt.split("\n")[0].indexOf("=1") >= 0 ? "corrected" : "not corrected") + ".");
		}
		var flat = Matching(from + "Diagnostics/Flat field/", /^Flat field Channel[0-9]+\.tif$/);
		for (var j = 0; j < flat.length; j++) {
			CopyOne(from + "Diagnostics/Flat field/" + flat[j], to + "Diagnostics/Flat field/" + flat[j]);
		}
		if (!darkRecord && darkImages.length === 0) res.lines.push("Dark reference: " + A.name + " has none, so none was copied.");
		else res.lines.push("Dark reference: copied from " + A.name + ", "
			+ (darkRecord ? "its record and " : "") + darkImages.length + " channel image" + (darkImages.length === 1 ? "" : "s") + ".");
		if (!choice && flat.length === 0) res.lines.push("Flat field: " + A.name + " has none, so none was copied.");
		else res.lines.push("Flat field: copied from " + A.name + ", "
			+ (choice ? "its choice and " : "") + flat.length + " channel image" + (flat.length === 1 ? "" : "s") + ".");
		res.lines.push(CopyApplied(A, to));
	} catch (e) {
		res.error = "" + e;
	}
	return res;
}

// The finished analysis's Measurement settings.txt into the documentation
// folder `to`, as CopyDocs says; the line for the record
function CopyApplied(A, to) {
	var applied = to + SETTINGS_FOLDER + "/" + APPLIED_FILE;
	if (IsFile(A.src + MEAS_FILE)) {
		CopyOne(A.src + MEAS_FILE, applied);
		return "Measurement settings: copied from " + A.name + ".";
	}
	var stale = new JFile(applied);
	if (stale.exists()) stale["delete"]();
	return "Measurement settings: " + A.name + " has none, so the measurement programs open on their own defaults.";
}

/* A flat-field choice's text, as Setup writes Manifests/Flat field choice.txt
 * (its first line the channels, "1=1,2=0", then its record's lines), with the
 * first line a rebuilt analysis's Flat.Channels: its lines kept while a
 * channel is still corrected, one line saying so when none is.
 */
function RebuiltChoice(text, first) {
	var t = Str(text).replace(/\r/g, "");
	var cut = t.indexOf("\n");
	var rest = (cut < 0) ? "" : t.substring(cut + 1);
	if (Str(first).indexOf("=1") < 0) rest = "  Flat-field correction: none, as the rebuild left the first analysis\n";
	return Str(first) + "\n" + rest;
}

/* THE OPEN EXPERIMENT'S OWN DARKFIELD FOLDER, if it has one named as the
 * finished analysis's dark record names its own (DarkfieldFolder): marked with
 * DARK_MARKER and Setup's words, as Setup's options sheet marks one
 * (DarkChooseAndMeasure in Setup), because a repeat skips that sheet and an
 * unmarked folder of dark images is analyzed as a condition. Its images are
 * not measured: the copied dark reference stands (decision 2), and since it
 * names this folder, KeepMeasuredDarkFolder keeps the marker when the
 * experiment is chosen again. The words restate Setup's: change both. A line
 * for the report, "" when there is no such folder or it is marked already.
 */
function MarkDarkFolder(root, name) {
	var n = Str(name).replace(/[\\\/]+$/, "");
	var cut = Math.max(n.lastIndexOf("/"), n.lastIndexOf("\\"));
	if (cut >= 0) n = n.substring(cut + 1);
	if (n === "") return "";
	var dir = new JFile(EnsureSlash(root) + n);
	if (!dir.isDirectory()) return "";
	var marker = new JFile(dir, DARK_MARKER);
	if (marker.isFile()) return "";
	var err = WriteAtomic("" + marker.getPath(),
		"This folder holds darkfield images: FluoroMAP reads the camera's dark level from it.\n"
		+ "FluoroMAP does not analyze it as a condition while this file is here.\n"
		+ "To change it, use the Darkfield images row of Setup's Experiment settings.\n", true);
	if (err !== "") return "Darkfield folder " + n + ": could not be marked (" + err.split("\n")[0] + ").";
	return "Darkfield folder: " + n + " marked as darkfield images, so it is not analyzed as a condition. "
		+ "The dark reference copied from the finished analysis is used.";
}

/* RESULTS ALREADY THERE: the results folder holds a Segmentation record,
 * stage counts (a stage has run), or a condition folder of selections. Then
 * Run start to finish asks Keep and exit or Overwrite and continue, once.
 */
function HasResults(root) {
	var rr = ResultsDir(root);
	if (!IsDir(rr)) return false;
	if (IsFile(rr + "_Segmentation record.txt")) return true;
	if (IsFile(rr + DOC_REL + "FluoroMAP stage counts.txt")) return true;
	var subs = new JFile(rr).listFiles();
	if (subs == null) return false;
	for (var i = 0; i < subs.length; i++) {
		if (!subs[i].isDirectory()) continue;
		var name = "" + subs[i].getName();
		if (name.charAt(0) === "." || /^_?fluoromap documentation$/i.test(name)) continue;
		for (var k = 0; k < SELECTION_FOLDERS.length; k++) {
			if (new JFile(subs[i], SELECTION_FOLDERS[k]).isDirectory()) return true;
		}
	}
	return false;
}

// ===========================================================================
// Measurement processing's saved results
// ===========================================================================

/* JSON, from the engine when it has it (Rhino 1.7.14 and Nashorn both do),
 * from ParseJsonFallback otherwise. null for text that is not JSON.
 */
function ParseJson(text) {
	if (text === null || typeof text === "undefined") return null;
	var t = Str(text);
	if (t.charCodeAt(0) === 0xFEFF) t = t.substring(1);
	if (typeof JSON !== "undefined" && JSON !== null && typeof JSON.parse === "function") {
		try { return JSON.parse(t); } catch (e) { return null; }
	}
	return ParseJsonFallback(t);
}

// A JSON reader for an engine without one: the whole grammar, nothing more
function ParseJsonFallback(text) {
	var s = Str(text);
	var i = 0;
	function Fail() { throw "not JSON at " + i; }
	function Space() {
		while (i < s.length) {
			var c = s.charAt(i);
			if (c === " " || c === "\t" || c === "\n" || c === "\r") i++;
			else break;
		}
	}
	function Word(w, v) {
		if (s.substring(i, i + w.length) !== w) Fail();
		i += w.length;
		return v;
	}
	function Num() {
		var m = /^-?(0|[1-9][0-9]*)(\.[0-9]+)?([eE][+\-]?[0-9]+)?/.exec(s.substring(i, i + 64));
		if (m === null || m[0] === "") Fail();
		i += m[0].length;
		return parseFloat(m[0]);
	}
	function Text() {
		i++;
		var out = "";
		while (true) {
			if (i >= s.length) Fail();
			var c = s.charAt(i++);
			if (c === "\"") return out;
			if (c !== "\\") { out += c; continue; }
			var e = s.charAt(i++);
			if (e === "n") out += "\n";
			else if (e === "t") out += "\t";
			else if (e === "r") out += "\r";
			else if (e === "b") out += "\b";
			else if (e === "f") out += "\f";
			else if (e === "\"" || e === "\\" || e === "/") out += e;
			else if (e === "u") {
				var h = s.substring(i, i + 4);
				if (!/^[0-9a-fA-F]{4}$/.test(h)) Fail();
				out += String.fromCharCode(parseInt(h, 16));
				i += 4;
			} else Fail();
		}
	}
	function List() {
		i++;
		var a = [];
		Space();
		if (s.charAt(i) === "]") { i++; return a; }
		while (true) {
			a.push(Value());
			Space();
			var c = s.charAt(i++);
			if (c === "]") return a;
			if (c !== ",") Fail();
		}
	}
	function Obj() {
		i++;
		var o = {};
		Space();
		if (s.charAt(i) === "}") { i++; return o; }
		while (true) {
			Space();
			if (s.charAt(i) !== "\"") Fail();
			var k = Text();
			Space();
			if (s.charAt(i++) !== ":") Fail();
			o[k] = Value();
			Space();
			var c = s.charAt(i++);
			if (c === "}") return o;
			if (c !== ",") Fail();
		}
	}
	function Value() {
		Space();
		var c = s.charAt(i);
		if (c === "{") return Obj();
		if (c === "[") return List();
		if (c === "\"") return Text();
		if (c === "t") return Word("true", true);
		if (c === "f") return Word("false", false);
		if (c === "n") return Word("null", null);
		return Num();
	}
	try {
		var v = Value();
		Space();
		return (i === s.length) ? v : null;
	} catch (e) {
		return null;
	}
}

function JsonText(v) {
	if (typeof v === "string") return v;
	if (typeof v === "number" && isFinite(v)) return "" + v;
	return "";
}

function JsonCount(v) {
	return (typeof v === "number" && isFinite(v)) ? "" + Math.round(v) : "";
}

// "YYYY-MM-DDTHH:MM:SSZ", UTC, as local "YYYY-MM-DD HH:MM"
function LocalFromUtc(s) {
	var ms = Date.UTC(parseInt(s.substring(0, 4), 10), parseInt(s.substring(5, 7), 10) - 1,
		parseInt(s.substring(8, 10), 10), parseInt(s.substring(11, 13), 10),
		parseInt(s.substring(14, 16), 10), parseInt(s.substring(17, 19), 10));
	return StampOf(new Date(ms)).substring(0, 16);
}

/* ONE SAVED RESULT: what identifies it on the start window (decision 18) -
 * the measurement, the experiment title and date it was saved with, when it
 * was saved (exported_at, shown in local time, or the folder's own time
 * marked approximate for an older save) and its sources with their cells.
 */
function MpItem(folder, name) {
	var it = { folder: name, measurement: "", title: "", date: "", saved: "", approx: false,
	           sources: [], readable: false };
	var j = ParseJson(ReadFileUtf8(folder + MP_FILE));
	if (j !== null && typeof j === "object") {
		it.readable = true;
		it.measurement = JsonText(j.selected_measurement);
		it.title = JsonText(j.experiment_title);
		it.date = JsonText(j.experiment_date);
		var src = j.sources;
		if (src && typeof src === "object" && typeof src.length === "number") {
			for (var k = 0; k < src.length; k++) {
				var one = src[k];
				if (!one || typeof one !== "object") continue;
				it.sources.push({ file: JsonText(one.file), cells: JsonCount(one.n_cells) });
			}
		}
		var at = JsonText(j.exported_at);
		if (/^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$/.test(at)) it.saved = LocalFromUtc(at);
	}
	if (it.saved === "") {
		it.saved = ModifiedStamp(folder).substring(0, 16);
		it.approx = true;
	}
	return it;
}

// Every saved result in one of an analysis's Measurement processing save folders, by folder name;
// a folder whose name starts with "." (a save in progress) is not listed
function MpResults(dir) {
	var out = [];
	var subs = new JFile(dir).listFiles();
	if (subs == null) return out;
	var names = [];
	for (var i = 0; i < subs.length; i++) {
		var name = "" + subs[i].getName();
		if (!subs[i].isDirectory() || name.charAt(0) === ".") continue;
		if (!new JFile(subs[i], MP_FILE).isFile()) continue;
		names.push(name);
	}
	names.sort();
	for (var n = 0; n < names.length; n++) out.push(MpItem(dir + names[n] + "/", names[n]));
	return out;
}

function MpHead(it) {
	if (!it.readable) return it.folder;
	return (it.measurement !== "") ? it.measurement : it.folder;
}

function MpText(it) {
	if (!it.readable) return "Its Settings.json could not be read. Folder: " + it.folder;
	var parts = [];
	var titled = (it.title !== "") ? it.title : "Untitled";
	parts.push(titled + (it.date !== "" ? ", dated " + it.date : "") + ".");
	parts.push("Saved " + ShownStamp(it.saved) + (it.approx ? ", the folder's time (approximate)." : "."));
	var src = [];
	for (var k = 0; k < it.sources.length; k++) {
		src.push(it.sources[k].file + (it.sources[k].cells !== "" ? " (" + it.sources[k].cells + " cells)" : ""));
	}
	if (src.length > 0) parts.push("From " + AndList(src) + ".");
	parts.push("Folder: " + it.folder);
	return parts.join("\n");
}

// ===========================================================================
// is a step done: the progress file AND the disk
// ===========================================================================

function RecordText(rr) { return ReadFile(rr + "_Segmentation record.txt"); }

// The record's "Completed <time>" line: the cell set's identity
function RecordCompleted(text) {
	var lines = SplitLines(text);
	for (var i = 0; i < lines.length; i++) {
		if (lines[i].indexOf("Completed ") === 0) return Trim(lines[i].substring(10));
	}
	return "";
}

// The time in the record's "Quality check (<time>)" heading (AppendQualityCheckLine)
function QualityCheckTime(text) {
	var t = Str(text);
	var at = t.indexOf(QC_MARK);
	if (at < 0) return "";
	var rest = t.substring(at + QC_MARK.length);
	var close = rest.indexOf(")");
	return (close < 0) ? "" : rest.substring(0, close);
}

function TrailNotBefore(dir, since) {
	var subs = new JFile(dir).listFiles();
	if (subs == null) return false;
	for (var i = 0; i < subs.length; i++) {
		var m = IP_TRAIL.exec("" + subs[i].getName());
		if (m !== null && NotBefore(m[1], since)) return true;
	}
	return false;
}

// When the step started in this repeat, or the repeat itself
function SinceOf(P, key) {
	var s = PGet(P, "Started." + key);
	return (s !== "") ? s : PGet(P, "Started");
}

/* WHAT A FINISHED STEP LEAVES ON DISK, by the stage the entry records
 * (writesStage), for the step's own run - nothing older than it started:
 *   Setup              the prepared images ledger, and no step owed
 *                      (Staging/Prepared images progress.txt absent)
 *   Image processing   a trail entry, 4 Image processing <time> trail.txt
 *   Segmentation       _Segmentation record.txt, Completed then or later
 *   Quality check      the record's Quality check (<time>) section
 *   a measurement      its run's entry in Measurement Settings/, Against the
 *                      current record, written then or later
 *                      (RoutineEntryOnDisk)
 * The app never counts as done: a resume that reaches it opens it again.
 */
function StepOnDisk(step, P, rr) {
	var since = SinceOf(P, step.key);
	if (since === "") return false;
	var doc = rr + DOC_REL;
	if (step.kind === "routine") return RoutineEntryOnDisk(doc + "Measurement Settings/", step.record, step.run, RecordCompleted(RecordText(rr)), since);
	if (step.kind === "app" || !step.entry) return false;
	var stage = Str(step.entry.writesStage);
	if (stage === "PreparedOutputs") {
		return IsFile(doc + "Manifests/Prepared images ledger.txt")
		    && !new JFile(doc + "Staging/Prepared images progress.txt").exists();
	}
	if (stage === "ProcessedOutputs") return TrailNotBefore(doc + "Trail/", since);
	if (stage === "CellsSaved") {
		var c = RecordCompleted(RecordText(rr));
		return c !== "" && NotBefore(c, since);
	}
	if (stage === "CellsKept") {
		var q = QualityCheckTime(RecordText(rr));
		return q !== "" && NotBefore(q, since);
	}
	return false;
}

/* Whether a measurement step left its entry: a file in the Measurement
 * Settings folder `dir`, "<run> entry.txt" (the measurement block's
 * MeasureEntryName), so another run of the same program is never taken for
 * it, whose Routine= is the record, Against= the current Segmentation record's
 * Completed ("" for selections with no record, as the block writes it),
 * written at `since` or later. run "", in a file from before runs had names,
 * takes any entry of the record, read by its Routine= line and never its name
 * alone: "Intensity 3D entry.txt" starts with "Intensity" too.
 */
function RoutineEntryOnDisk(dir, record, run, completed, since) {
	var files = new JFile(dir).listFiles();
	if (files === null) return false;
	for (var i = 0; i < files.length; i++) {
		var name = "" + files[i].getName();
		if (name.indexOf(record) !== 0 || name.substring(name.length - 10) !== " entry.txt") continue;
		if (run !== "" && name !== run + " entry.txt") continue;
		var f = "" + files[i].getPath();
		var kv = KeyValues(ReadFile(f));
		if (Trim(Get(kv, "Routine")) !== record || Get(kv, "Against") !== completed) continue;
		if (NotBefore(ModifiedStamp(f), since)) return true;
	}
	return false;
}

// The optional step passed over: skip, the operator's answer, or none, when
// there was nothing for it to check (Checkable)
function PassedOver(P) {
	var cp = PGet(P, "Checkpoint");
	return cp === "skip" || cp === "none";
}

// Whether any step after steps[i] has started
function LaterStarted(steps, P, i) {
	for (var j = i + 1; j < steps.length; j++) {
		if (PHas(P, "Started." + steps[j].key)) return true;
	}
	return false;
}

/* WHERE A REPEAT RESUMES: the first step not done - its Done. line and the
 * disk both, the optional step passed over, or a measurement left out
 * (AskGoOn) - with state=resume if it had started. at is steps.length when
 * every step is done. An optional step
 * with no answer and a later step started is passed too: a repeat of an analysis
 * drawn by hand, started when that chain had no quality check, whose
 * measurements would otherwise all run again.
 */
function ResumePlan(steps, P, rr) {
	var plan = { at: steps.length, state: "fresh", kept: [] };
	for (var i = 0; i < steps.length; i++) {
		var s = steps[i];
		var done = false;
		if (PHas(P, "Skipped." + s.key)) done = true;
		else if (s.kind === "optional" && PassedOver(P)) done = true;
		else if (s.kind === "optional" && PGet(P, "Checkpoint") === "" && LaterStarted(steps, P, i)) done = true;
		else if (PHas(P, "Done." + s.key) && StepOnDisk(s, P, rr)) done = true;
		if (!done) {
			plan.at = i;
			plan.state = PHas(P, "Started." + s.key) ? "resume" : "fresh";
			return plan;
		}
		plan.kept.push(i);
	}
	return plan;
}

/* What the resumed step and every step after it had is gone from the file:
 * they run again on what the steps before them now leave, so their old Done.
 * lines describe nothing. The resumed step keeps its Started. line, which
 * makes it resume.
 */
function ResumeTidy(P, steps, at) {
	if (at < steps.length) {
		PDel(P, "Done." + steps[at].key);
		PDel(P, "Said." + steps[at].key);
	}
	for (var j = at + 1; j < steps.length; j++) {
		PDel(P, "Skipped." + steps[j].key);
		PDel(P, "Started." + steps[j].key);
		PDel(P, "Done." + steps[j].key);
		PDel(P, "Said." + steps[j].key);
	}
}

// ===========================================================================
// the closing report's comparisons
// ===========================================================================

/* SELECTIONS PER CONDITION, from the cell position map (Diagnostics/Cell
 * positions.csv: a row per selection saved). A row whose selection Quality
 * check moved to Rejected Images, or Segmentation moved to Repeated cells as a
 * cell photographed twice, is not counted. The images are the fields
 * with a selection. ok false when there is no map.
 */
function SelectionCounts(rr) {
	var res = { ok: false, order: [], conds: {} };
	var text = ReadFile(rr + DOC_REL + "Diagnostics/Cell positions.csv");
	if (text === null) return res;
	var lines = SplitLines(text);
	var head = lines[0].split(",");
	var ci = -1, ii = -1, si = -1;
	for (var h = 0; h < head.length; h++) {
		if (head[h] === "Condition") ci = h;
		if (head[h] === "Image") ii = h;
		if (head[h] === "Selection") si = h;
	}
	if (ci < 0 || ii < 0 || si < 0) return res;
	res.ok = true;
	for (var i = 1; i < lines.length; i++) {
		if (lines[i] === "") continue;
		var f = lines[i].split(",");
		if (f.length <= Math.max(ci, Math.max(ii, si))) continue;
		var cond = f[ci], image = f[ii], sel = f[si];
		if (IsFile(rr + cond + "/Individual Selections/Rejected Images/" + sel)) continue;
		if (IsFile(rr + cond + "/Individual Selections/Repeated cells/" + sel)) continue;
		var key = "c" + cond;
		// images a Java map: a condition past 511 images counted again in the
		// menu's engine lost images on Nashorn, as FindSettings' seen lost
		// folders
		if (!res.conds[key]) { res.conds[key] = { name: cond, images: new Packages.java.util.HashMap(), nImages: 0, selections: 0 }; res.order.push(cond); }
		var C = res.conds[key];
		C.selections++;
		if (!C.images.containsKey(image)) { C.images.put(image, ""); C.nImages++; }
	}
	return res;
}

function CountWords(S, cond) {
	var C = S.conds["c" + cond];
	if (!C) return "none";
	var per = (C.nImages > 0) ? (C.selections / C.nImages).toFixed(1) : "0";
	return C.nImages + " image" + (C.nImages === 1 ? "" : "s") + ", " + C.selections + " selection"
	     + (C.selections === 1 ? "" : "s") + ", " + per + " per image";
}

function SelectionComparison(firstRr, thisRr) {
	var a = SelectionCounts(firstRr), b = SelectionCounts(thisRr);
	if (!a.ok || !b.ok) {
		return ["Not determinable: " + (!a.ok ? "the first analysis" : "this analysis")
			+ " has no cell position map (_FluoroMAP Documentation, Diagnostics, Cell positions.csv)."];
	}
	var names = a.order.slice(0);
	for (var i = 0; i < b.order.length; i++) {
		if (names.indexOf(b.order[i]) < 0) names.push(b.order[i]);
	}
	var out = [];
	for (var n = 0; n < names.length; n++) {
		out.push(names[n] + ": first analysis " + CountWords(a, names[n]) + ". This analysis " + CountWords(b, names[n]) + ".");
	}
	if (out.length === 0) out.push("Neither analysis has a selection in its cell position map.");
	return out;
}

/* THE HAND WORK THE REPEAT DOES NOT DO AGAIN, as the first analysis's record
 * says it: the outlines drawn in Draw ROIs (hand "drawn"), Segmentation's cuts
 * on the paint screen (the record does not count them), each made again on the
 * new images where the repeat stopped for them, and Quality check's rejected
 * and separated.
 */
function HandEdits(firstRr, hand) {
	var out = [];
	var text = Str(RecordText(firstRr));
	if (Str(hand) === "drawn") {
		out.push("The first analysis's outlines were drawn by hand in Draw ROIs. They are not repeated. The outlines here were drawn on the new images.");
	}
	if (text.indexOf("Separation: Separate by hand") >= 0) {
		out.push("The first analysis separated objects by hand on the paint screen. Its cuts are not repeated. The cuts here were made on the new images.");
	}
	var at = text.indexOf(QC_MARK);
	if (at >= 0) {
		var qc = text.substring(at);
		var rej = /Selections rejected: ([0-9]+) of ([0-9]+)/.exec(qc);
		var sep = /Selections separated: ([0-9]+)/.exec(qc);
		var words = [];
		if (rej !== null) words.push(rej[1] + " of " + rej[2] + " selections rejected");
		if (sep !== null) words.push(sep[1] + " separated");
		if (words.length > 0) out.push("The first analysis's quality check had " + words.join(" and ") + ". Those decisions are not repeated.");
	}
	if (out.length === 0) out.push("No hand edits are recorded in the first analysis's Segmentation record.");
	return out;
}

function ReportText(r, ended) {
	var A = r.A, P = r.P;
	var out = "FluoroMAP - Repeat analysis record\n\n";
	out += "Settings from " + A.name + ", Segmentation record completed " + ShownStamp(PGet(P, "SourceCompleted")) + "\n";
	out += "    " + r.src + "\n";
	out += "Applied to " + FolderName(r.root) + "\n";
	out += "    " + r.root + "\n";
	out += "Started " + ShownStamp(PGet(P, "Started")) + ", ended " + ShownStamp(ended) + "\n";
	if (r.resumed) out += "Stopped part way and resumed\n";
	if (r.mode === MODE_MEASURE) {
		out += "Measurements only, on the selections this experiment already had. Setup, Image processing, Segmentation and the quality check were not run\n";
	}
	if (r.mode === MODE_SEGMENT) out += "Segmentation only. No measurement was run\n";

	out += "\nSteps\n";
	for (var i = 0; i < r.steps.length; i++) {
		var s = r.steps[i];
		var line = "  " + s.label + ": ";
		if (s.kind === "optional" && PGet(P, "Checkpoint") === "skip") line += "skipped, as chosen after " + r.steps[i - 1].label;
		else if (s.kind === "optional" && PGet(P, "Checkpoint") === "none") line += "skipped, nothing for it to check";
		else if (s.kind === "app") line += r.appOpened ? "opened" : "not opened";
		else if (PHas(P, "Skipped." + s.key)) line += "stopped before it finished, and left out " + ShownStamp(PGet(P, "Skipped." + s.key));
		else if (PHas(P, "Done." + s.key)) {
			line += "done " + ShownStamp(PGet(P, "Done." + s.key));
			if (PHas(P, "Started." + s.key)) line += ", started " + ShownStamp(PGet(P, "Started." + s.key));
		} else line += "not run";
		out += line + "\n";
	}

	out += "\nNot repeated\n";
	var none = out.length;
	// Hand edits are the segmentation's, which Run measurements only leaves alone
	var hand = (r.mode === MODE_MEASURE) ? [] : HandEdits(A.resDir, A.hand);
	for (var h = 0; h < hand.length; h++) out += "  " + hand[h] + "\n";
	for (var o = 0; o < r.left.length; o++) out += "  " + r.left[o].label + ": " + r.left[o].why + ".\n";
	for (var q = 0; q < r.steps.length; q++) {
		if (PHas(P, "Skipped." + r.steps[q].key)) out += "  " + r.steps[q].label + ": stopped before it finished, and left out.\n";
	}
	if (r.mode === MODE_SEGMENT && A.routines.length > 0) {
		out += "  " + AndList(RunLabels(A.routines)) + ": " + BUTTON_MEASURE + " runs "
		     + (A.routines.length === 1 ? "this measurement" : "these measurements") + " on the new selections.\n";
	}
	if (r.mode !== MODE_SEGMENT && A.missing.length > 0) {
		out += "  " + AndList(A.missing) + ": the main menu does not run "
		     + (A.missing.length === 1 ? "this measurement" : "these measurements") + ".\n";
	}
	var reruns = [];
	for (var k = 0; k < P.keys.length; k++) {
		if (P.keys[k].indexOf("Rerun.") === 0 && P.vals[k] === "1") reruns.push(P.keys[k].substring(6));
	}
	if (reruns.length > 0) {
		out += "  Measurement processing: FluoroMAP cannot rerun saved results yet. Run these again there by hand:\n";
		// Each named as the first analysis saved it, so it can be found there
		for (var m = 0; m < reruns.length; m++) {
			var item = null;
			for (var mi = 0; mi < A.mp.length; mi++) { if (A.mp[mi].folder === reruns[m]) item = A.mp[mi]; }
			if (item === null) { out += "    " + reruns[m] + "\n"; continue; }
			out += "    " + MpHead(item) + "\n";
			var about = SplitLines(MpText(item));
			for (var ml = 0; ml < about.length; ml++) out += "      " + about[ml] + "\n";
		}
	}
	if (out.length === none) out += "  Nothing. Every measurement of the first analysis was run\n";

	if (r.notices.length > 0) {
		out += "\nNotices\n";
		for (var n = 0; n < r.notices.length; n++) out += "  " + r.notices[n] + "\n";
	}

	out += "\nSelections per condition\n";
	var cmp = SelectionComparison(A.resDir, r.rr);
	for (var c = 0; c < cmp.length; c++) out += "  " + cmp[c] + "\n";

	out += "\nMessages from each step\n";
	var said = 0;
	for (var j = 0; j < r.steps.length; j++) {
		var key = "Said." + r.steps[j].key;
		if (!PHas(P, key)) continue;
		said++;
		out += "\n  " + r.steps[j].label + "\n";
		var lines = SplitLines(Unflatten(PGet(P, key)));
		for (var l = 0; l < lines.length; l++) out += "    " + lines[l] + "\n";
	}
	if (said === 0) out += "  No messages\n";
	return out;
}

// ===========================================================================
// the windows
// ===========================================================================

function MenuOpen() {
	try { return frame !== null && typeof frame !== "undefined" && frame.isDisplayable(); }
	catch (e) { return false; }
}

function Face(style, size) {
	var name = "SansSerif";
	var names = Awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getAvailableFontFamilyNames();
	for (var i = 0; i < names.length; i++) {
		if (("" + names[i]) === "Segoe UI") { name = "Segoe UI"; break; }
	}
	return new Awt.Font(name, style, size);
}

// Options sheet.js, evaluated into this call: its object, or "ERROR|<why>"
function LoadSheet() {
	try {
		var src = ReadFileUtf8(ROOT + SHEET_REL);
		if (src === null) return "ERROR|missing " + ROOT + SHEET_REL;
		return eval(src + "\nOptionsSheet;");
	} catch (e) {
		return "ERROR|" + e;
	}
}

/* THE PROGRESS WINDOW: a copy of the step list's look (OptionsSheet.steps), a
 * row per step - waiting, running, review (waiting for you), done, skipped,
 * stopped - owned by the menu and updated by it, on the event thread, as the
 * chain moves. Never focused. At the top of the screen, just right of the
 * place Setup's and Image processing's step lists take beside the ImageJ
 * toolbar (Options sheet.js, stepsBuild), growing down, so the two sit side by
 * side while a program runs (place). Its timer reads NOW_PROP for the step
 * running, so a program can mark its row as the operator's turn. As wide as
 * its longest label up to MOST_W (width), since a run's label names its mask,
 * and with more rows than the screen has room for, a run of them around the
 * step last changed (span).
 */
var Win = {
	BG: 0xF0F0F0, INK: 0x1A1A1A, SOFT: 0x505050, MUTED: 0x8A8A8A,
	BLUE: 0x0067C0, GREEN: 0x107C10, AMBER: 0x9D5D00, RED: 0xC42B1C,
	STATES: ["waiting", "running", "review", "done", "skipped", "stopped"],
	// The gap each side of the step list, as Options sheet.js's STEPS_GAP
	GAP: 4,
	// The step list's width inside its frame, as Options sheet.js draws it
	LIST_W: 400,
	// This window's width: at least and at most
	LEAST_W: 380, MOST_W: 620,
	// A row's height, the first one's top, and the room under the last
	ROW_H: 28, ROW_TOP: 46, ROW_FOOT: 12,
	H: null,

	/* The rows shown of n, most at a time, with row `at` near the middle; pure.
	 * { from, to }: to is the first not shown.
	 */
	span: function (n, most, at) {
		if (n <= most) return { from: 0, to: n };
		var from = Math.max(0, Math.min(n - most, at - Math.floor(most / 2)));
		return { from: from, to: from + most };
	},

	// How wide the labels need it, with room beside each for its detail
	width: function (labels) {
		var g = new Awt.image.BufferedImage(1, 1, Awt.image.BufferedImage.TYPE_INT_RGB).createGraphics();
		var fm = g.getFontMetrics(Face(Awt.Font.BOLD, 14));
		var most = 0;
		for (var i = 0; i < labels.length; i++) most = Math.max(most, fm.stringWidth(Str(labels[i])));
		g.dispose();
		return Math.max(this.LEAST_W, Math.min(this.MOST_W, most + 170));
	},

	// text, cut short with "..." to be no wider than w pixels
	clip: function (fm, text, w) {
		if (fm.stringWidth(text) <= w) return text;
		var n = text.length;
		while (n > 1 && fm.stringWidth(text.substring(0, n) + "...") > w) n--;
		return text.substring(0, n) + "...";
	},

	/* WHERE THE WINDOW GOES, in pixels; pure. toolbarW is the ImageJ toolbar's
	 * width, or a negative with no toolbar showing. Worked from the toolbar's
	 * width and not where it is now: every program of the chain pins it to 0,0
	 * as it starts (RaiseMainWindow), and only then opens its step list, at the
	 * toolbar's right edge plus the gap, level with the top. With no toolbar
	 * showing, or no room beside the list, the bottom right of the usable screen,
	 * growing up, where it cannot meet the list at either of its places.
	 */
	place: function (areaX, areaY, areaW, areaH, toolbarW, frameW, frameH, width) {
		if (toolbarW >= 0) {
			// frameW less this window's own width: the frame's edges, the list's too
			var x = toolbarW + this.GAP + this.LIST_W + frameW - width + this.GAP;
			if (x + frameW <= areaX + areaW) return { x: x, y: Math.max(0, areaY), keep: "top" };
		}
		return { x: areaX + areaW - frameW - 24, y: areaY + areaH - frameH - 24, keep: "bottom" };
	},

	known: function (st) {
		for (var i = 0; i < this.STATES.length; i++) {
			if (this.STATES[i] === st) return true;
		}
		return false;
	},

	open: function (title, labels, states, details) {
		this.close();
		if (Awt.GraphicsEnvironment.isHeadless()) return;
		var self = this;
		var old = IJ.getProperty(WINDOW_KEY);
		if (old != null) {
			try { old.get("timer").stop(); old.get("frame").dispose(); } catch (e) { }
			IJ.setProperty(WINDOW_KEY, null);
		}
		var H = new Packages.java.util.HashMap();
		var L = new Packages.java.util.ArrayList(), S = new Packages.java.util.ArrayList(), D = new Packages.java.util.ArrayList();
		for (var i = 0; i < labels.length; i++) {
			L.add(Str(labels[i]));
			S.add(this.known(Str(states[i])) ? Str(states[i]) : "waiting");
			D.add(Str(details[i]));
		}
		H.put("title", Str(title));
		H.put("labels", L);
		H.put("states", S);
		H.put("details", D);
		H.put("live", "-1");
		H.put("seen", "");
		var area = Awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
		H.put("width", "" + this.width(labels));
		// 60 for the window's own frame and a little room
		H.put("most", "" + Math.max(5, Math.floor((area.height - this.ROW_TOP - this.ROW_FOOT - 60) / this.ROW_H)));
		H.put("at", "0");
		var f = new Swing.JFrame(Str(title));
		var ijFrame = IJ.getInstance();
		if (ijFrame != null && ijFrame.getIconImage() != null) f.setIconImage(ijFrame.getIconImage());
		f.setDefaultCloseOperation(Swing.WindowConstants.DO_NOTHING_ON_CLOSE);
		f.setFocusableWindowState(false);
		f.setAutoRequestFocus(false);
		var label = new Swing.JLabel();
		H.put("label", label);
		f.getContentPane().add(label);
		H.put("frame", f);
		this.render(H);
		f.pack();
		var toolbarW = (ijFrame != null && ijFrame.isShowing()) ? ijFrame.getWidth() : -1;
		var at = this.place(area.x, area.y, area.width, area.height, toolbarW, f.getWidth(), f.getHeight(), parseInt("" + H.get("width"), 10));
		f.setLocation(at.x | 0, at.y | 0);
		H.put("keep", at.keep);
		f.setVisible(true);
		var timer = new Swing.Timer(250, new Awt.event.ActionListener({ actionPerformed: function (e) {
			self.tick(H);
		} }));
		timer.setRepeats(true);
		H.put("timer", timer);
		timer.start();
		IJ.setProperty(WINDOW_KEY, H);
		this.H = H;
	},

	set: function (k, state, detail) {
		var H = this.H;
		if (H == null) return;
		if (k < 0 || k >= H.get("labels").size()) return;
		var st = this.known(Str(state)) ? Str(state) : "waiting";
		var was = "" + H.get("states").get(k);
		H.get("states").set(k, st);
		H.get("details").set(k, Str(detail));
		H.put("at", "" + k);
		if (st === "running") H.put("live", "" + k);
		else if (("" + H.get("live")) === ("" + k)) H.put("live", "-1");
		this.render(H);
		this.fit(H);
		if (st !== was) this.raise(H);
	},

	// On the event thread: a program's post for the step running
	tick: function (H) {
		try {
			var live = parseInt("" + H.get("live"), 10);
			if (isNaN(live) || live < 0) return;
			var v = JSystem.getProperty(NOW_PROP);
			if (v == null) return;
			v = "" + v;
			if (v === ("" + H.get("seen"))) return;
			H.put("seen", v);
			var bar = v.indexOf("|");
			var st = (bar < 0) ? v : v.substring(0, bar);
			if (st !== "running" && st !== "review") return;
			var was = "" + H.get("states").get(live);
			H.get("states").set(live, st);
			H.get("details").set(live, (bar < 0) ? "" : v.substring(bar + 1));
			this.render(H);
			if (st !== was) this.raise(H);
		} catch (e) {
			// Never let a tick throw on the event thread
		}
	},

	// In front as a step starts or ends, while ImageJ is the program in use
	raise: function (H) {
		var f = H.get("frame");
		if (f == null || !f.isShowing()) return;
		var active = Awt.KeyboardFocusManager.getCurrentKeyboardFocusManager().getActiveWindow();
		if (active == null) return;
		f.setAlwaysOnTop(true);
		f.toFront();
		f.setAlwaysOnTop(false);
	},

	// Refitted to its rows, the edge it was placed by kept (place)
	fit: function (H) {
		var f = H.get("frame");
		if (f == null) return;
		var bottom = f.getY() + f.getHeight();
		var size = f.getPreferredSize();
		var y = (("" + H.get("keep")) === "top") ? f.getY() : (bottom - size.height);
		f.setBounds(f.getX() | 0, y | 0, size.width | 0, size.height | 0);
		f.validate();
	},

	render: function (H) {
		var labels = H.get("labels");
		var n = labels.size();
		var w = parseInt("" + H.get("width"), 10), rh = this.ROW_H, top = this.ROW_TOP;
		var show = this.span(n, parseInt("" + H.get("most"), 10), parseInt("" + H.get("at"), 10));
		var img = new Awt.image.BufferedImage(w | 0, (top + rh * (show.to - show.from) + this.ROW_FOOT) | 0, Awt.image.BufferedImage.TYPE_INT_RGB);
		var g = img.createGraphics();
		g.setRenderingHint(Awt.RenderingHints.KEY_ANTIALIASING, Awt.RenderingHints.VALUE_ANTIALIAS_ON);
		g.setRenderingHint(Awt.RenderingHints.KEY_TEXT_ANTIALIASING, Awt.RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
		g.setColor(new Awt.Color(this.BG));
		g.fillRect(0, 0, img.getWidth(), img.getHeight());
		g.setColor(new Awt.Color(this.INK));
		g.setFont(Face(Awt.Font.BOLD, 15));
		g.drawString("" + H.get("title"), 16 | 0, 28 | 0);
		for (var i = show.from; i < show.to; i++) {
			var st = "" + H.get("states").get(i);
			var dt = "" + H.get("details").get(i);
			var y = top + rh * (i - show.from);
			var cx = 16, cy = y + 6, d = 13;
			// An end row stands for itself and the rows past it that do not fit
			var past = 0, where = "";
			if (i === show.from && show.from > 0) { past = show.from + 1; where = " above"; }
			if (i === show.to - 1 && show.to < n) { past = n - show.to + 1; where = " below"; }
			if (past > 0) {
				g.setColor(new Awt.Color(this.MUTED));
				g.setFont(Face(Awt.Font.PLAIN, 13));
				g.drawString(past + " more" + where, (cx + d + 10) | 0, (y + 17) | 0);
				continue;
			}
			var ink = this.INK;
			if (st === "waiting") {
				g.setColor(new Awt.Color(this.MUTED));
				g.setStroke(new Awt.BasicStroke(1.5));
				g.drawOval((cx + 1) | 0, (cy + 1) | 0, (d - 2) | 0, (d - 2) | 0);
				ink = this.SOFT;
			} else if (st === "skipped") {
				g.setColor(new Awt.Color(this.MUTED));
				g.fillRect(cx | 0, (cy + 6) | 0, d | 0, 2);
				ink = this.MUTED;
			} else {
				var fill = this.BLUE;
				if (st === "done") fill = this.GREEN;
				if (st === "review") fill = this.AMBER;
				if (st === "stopped") fill = this.RED;
				g.setColor(new Awt.Color(fill));
				g.fillOval(cx | 0, cy | 0, d | 0, d | 0);
				if (st !== "done") ink = fill;
			}
			g.setColor(new Awt.Color(ink));
			if (st === "review" && dt === "") dt = "waiting for you";
			var room = w - 16 - (cx + d + 10);
			if (dt !== "") {
				g.setFont(Face(Awt.Font.PLAIN, 13));
				var tw = g.getFontMetrics().stringWidth(dt);
				g.drawString(dt, (w - 16 - tw) | 0, (y + 17) | 0);
				room -= tw + 12;
			}
			g.setFont(Face((st === "running" || st === "review") ? Awt.Font.BOLD : Awt.Font.PLAIN, 14));
			g.drawString(this.clip(g.getFontMetrics(), "" + labels.get(i), room), (cx + d + 10) | 0, (y + 17) | 0);
		}
		g.dispose();
		H.get("label").setIcon(new Swing.ImageIcon(img));
	},

	close: function () {
		var H = this.H;
		this.H = null;
		if (H == null) return;
		try { H.get("timer").stop(); } catch (e) { }
		try { H.get("frame").dispose(); } catch (e2) { }
		if (IJ.getProperty(WINDOW_KEY) == H) IJ.setProperty(WINDOW_KEY, null);
	}
};

/* THE CLOSING REPORT, shown: the record's text in a window to read and close.
 * A frame, like every script-built window here, in Setup's materials.
 */
function ReportWindow(title, text) {
	if (Awt.GraphicsEnvironment.isHeadless()) return;
	var f = new Swing.JFrame(Str(title));
	var ijFrame = IJ.getInstance();
	if (ijFrame != null && ijFrame.getIconImage() != null) f.setIconImage(ijFrame.getIconImage());
	f.setDefaultCloseOperation(Swing.WindowConstants.DISPOSE_ON_CLOSE);
	var area = new Swing.JTextArea(Str(text));
	area.setEditable(false);
	area.setLineWrap(true);
	area.setWrapStyleWord(true);
	area.setFont(Face(Awt.Font.PLAIN, 13));
	area.setForeground(new Awt.Color(Win.INK));
	area.setBorder(Swing.BorderFactory.createEmptyBorder(12, 14, 12, 14));
	area.setCaretPosition(0);
	var sp = new Swing.JScrollPane(area);
	sp.setPreferredSize(new Awt.Dimension(680, 560));
	sp.setHorizontalScrollBarPolicy(Swing.ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
	var close = new Swing.JButton("Close");
	close.setUI(new Swing.plaf.basic.BasicButtonUI());
	close.setFont(Face(Awt.Font.BOLD, 14));
	close.setBackground(new Awt.Color(Win.BLUE));
	close.setForeground(new Awt.Color(0xFFFFFF));
	close.setOpaque(true);
	close.setFocusPainted(false);
	close.setBorder(Swing.BorderFactory.createCompoundBorder(
		Swing.BorderFactory.createLineBorder(new Awt.Color(Win.BLUE), 1),
		Swing.BorderFactory.createEmptyBorder(9, 16, 9, 16)));
	close.addActionListener(new Awt.event.ActionListener({ actionPerformed: function (e) { f.dispose(); } }));
	var south = new Swing.JPanel(new Awt.FlowLayout(Awt.FlowLayout.LEFT, 0, 0));
	south.setBackground(new Awt.Color(Win.BG));
	south.setBorder(Swing.BorderFactory.createEmptyBorder(12, 16, 14, 16));
	south.add(close);
	var root = new Swing.JPanel(new Awt.BorderLayout(0, 0));
	root.setBackground(new Awt.Color(Win.BG));
	root.add(sp, Awt.BorderLayout.CENTER);
	root.add(south, Awt.BorderLayout.SOUTH);
	f.setContentPane(root);
	f.getRootPane().setDefaultButton(close);
	f.pack();
	var area2 = Awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
	f.setLocation((area2.x + Math.max(0, Math.floor((area2.width - f.getWidth()) / 2))) | 0,
	              (area2.y + Math.max(0, Math.floor((area2.height - f.getHeight()) / 3))) | 0);
	f.setVisible(true);
	f.setAlwaysOnTop(true);
	f.toFront();
	f.setAlwaysOnTop(false);
}

/* EVERYTHING THE REPEAT SHOWS OR ASKS GOES THROUGH HERE, so a test can
 * answer for the operator. choice waits on its window, so it is called off
 * the event thread (Hooks.async); the rest on it.
 */
var UI = {
	choice: function (spec) {
		var s = LoadSheet();
		if (typeof s === "string") return s;
		return "" + (spec.parts ? s.present(spec, function (x) { return StartBuild(s, x); }) : s.choice(spec));
	},
	message: function (text, warn) {
		Swing.JOptionPane.showMessageDialog(MenuOpen() ? frame : null, Str(text), "FluoroMAP",
			warn ? Swing.JOptionPane.WARNING_MESSAGE : Swing.JOptionPane.INFORMATION_MESSAGE);
	},
	chooseFolder: function () {
		var chosen = new Packages.ij.io.DirectoryChooser("Choose the finished analysis to repeat").getDirectory();
		return (chosen == null) ? "" : Str(chosen);
	},
	progressOpen: function (title, labels, states, details) { Win.open(title, labels, states, details); },
	progressSet: function (k, state, detail) { Win.set(k, state, detail); },
	progressClose: function () { Win.close(); },
	report: function (title, text) { ReportWindow(title, text); }
};

var Hooks = {
	ui: UI,
	/* work() on a thread of its own, then then(answer) on the event thread: a
	 * window that waits on a latch may not hold the event thread it needs
	 */
	async: function (work, then) {
		new JThread(new JRunly({ run: function () {
			var result;
			try { result = work(); } catch (e) { result = "ERROR|" + e; }
			var answer = result;
			Swing.SwingUtilities.invokeLater(new JRunly({ run: function () { then(answer); } }));
		} })).start();
	}
};

// ===========================================================================
// the start window
// ===========================================================================

/* WHAT RUN MEASUREMENTS ONLY HAS TO WORK WITH: whether each measurement of the
 * first analysis has selections of its type here, read from the disk.
 * { root: where they are, can: the steps that can run, left: { label, why } for
 * each that cannot, any: whether there is any selection at all }
 */
function MeasuresHere(root, steps) {
	var out = { root: MeasuredRoot(root), can: [], left: [], any: false };
	var types = DataTypes();
	var all = [];
	for (var t = 0; t < types.length; t++) all = all.concat(types[t].folders);
	var held = FoldersHolding(out.root, all);
	for (var h = 0; h < all.length; h++) { if (held["" + all[h]] === true) out.any = true; }
	for (var i = 0; i < steps.length; i++) {
		var folders = StepReads(steps[i]);
		var here = folders.length === 0;
		for (var f = 0; f < folders.length; f++) { if (held["" + folders[f]] === true) here = true; }
		if (here) out.can.push(steps[i]);
		else out.left.push({ label: RunLabel(steps[i]), why: "this experiment has no " + KindWords(steps[i]) + " selections" });
	}
	return out;
}

// The manifest's types of data, which every group with them shares
function DataTypes() {
	for (var g = 0; g < manifest.groups.length; g++) {
		if (manifest.groups[g].dataTypes) return manifest.groups[g].dataTypes;
	}
	return [];
}

/* The folders of selections a measurement reads: its data type's, except that
 * FRAP and FDAP reads FRAP Series alone and no other time series program does.
 * [] for an entry of no type, which is then never held back
 */
function StepReads(step) {
	if (step.record === FRAP_RECORD) return [FRAP_FOLDER];
	var types = DataTypes(), out = [];
	for (var t = 0; t < types.length; t++) {
		if (types[t].id !== Str(step.entry.data)) continue;
		for (var f = 0; f < types[t].folders.length; f++) {
			if (types[t].folders[f] !== FRAP_FOLDER) out.push("" + types[t].folders[f]);
		}
	}
	return out;
}

function KindWords(step) {
	return (step.record === FRAP_RECORD) ? "FRAP or FDAP" : Str(KIND_WORDS[Str(step.entry.data)]);
}

/* WHY A PART CANNOT BE RUN, the line under its greyed button; "" when it can.
 * segment also bars Run start to finish and Apply settings only, which need the
 * segmentation. measure: Run measurements only (MeasuresHere).
 */
function WaysOn(root, A) {
	var W = { segment: "", measure: "", here: MeasuresHere(root, A.routines) };
	if (IsResultsFolder(root)) W.segment = "The folder open here is a _FluoroMAP Results folder. This needs the experiment folder, with its images";
	else if (A.noSeg !== null) W.segment = A.noSeg.note;
	if (A.routines.length === 0) W.measure = A.name + " has no measurements to repeat";
	else if (!W.here.any) W.measure = "This experiment has no selections yet";
	else if (W.here.can.length === 0) {
		var kinds = [];
		for (var i = 0; i < A.routines.length; i++) {
			var k = KindWords(A.routines[i]);
			if (kinds.indexOf(k) < 0) kinds.push(k);
		}
		W.measure = "The measurements of " + A.name + " need " + AndList(kinds) + " selections, and this experiment has none";
	}
	return W;
}

/* THE START WINDOW, what it says; StartBuild draws it. An analysis has two
 * parts, so the window is drawn as two: a card for the segmentation, with each
 * of its steps and what it asks of the operator, and one for the measurements,
 * with every run to repeat. Each card holds the button that runs that part
 * alone. Under both, Run start to finish, then Apply settings only.
 *
 *   note      two lines, the analysis and the experiment
 *   parts     the two cards: { head, rows, foot, choice }. rows:
 *             { head, text, yours }, head "" for a line with no step beside it,
 *             yours for one the operator has to act on; foot the lines under
 *             them, { text, yours }, which never scroll; choice the index of the
 *             card's button
 *   choices   the four ways on, in order, as Options sheet.js's choice has them:
 *             { label, note, off }. One that cannot be taken here (WaysOn) is
 *             off, with why in its note
 *
 * Every saved Measurement processing result is rerun (all Rerun.<folder>=1).
 */
function StartSpec(root, A) {
	var W = WaysOn(root, A);
	var barred = W.segment !== "";
	var how = (HandStep(A) === "") ? "Automated run" : "Automated except for the step done by hand";
	return {
		title: TITLE,
		note: "Settings from " + A.name + "\nApplied to " + FolderName(root),
		parts: [
			{ head: "Segmentation", rows: SegmentRows(A), foot: [{ text: "Not repeated: hand edits", yours: false }], choice: 1 },
			{ head: "Measurements", rows: MeasureRows(A), foot: MeasureFoot(A), choice: 2 }
		],
		choices: [
			{ label: BUTTON_RUN, off: barred, note: barred ? "Needs the segmentation, which cannot run here"
				: "Applies a previous analysis identically to a new image set. " + how },
			{ label: BUTTON_SEGMENT, off: barred, note: barred ? W.segment
				: "Segments this experiment's images exactly as the previous analysis did, and measures nothing. " + how },
			{ label: BUTTON_MEASURE, off: W.measure !== "", note: W.measure !== "" ? W.measure
				: "Measures the selections this experiment already has, exactly as the previous analysis did. Automated run" },
			{ label: BUTTON_APPLY, off: barred, note: barred ? "Needs the segmentation's settings, which cannot be used here"
				: "Applies previous settings as new defaults. Manual run" }
		]
	};
}

/* The segmentation card's rows: the chain's steps (ChainEntries), each with what
 * it asks. Setup shows the focus selectors where the first analysis picked by
 * hand (Z.AutoFocus=0), and its two reviews only where the new images need one:
 * excluded images, and, for an analysis that aligned its channels, outliers
 * (Global offsets have no outlier review: a repeat applies the first analysis's,
 * and asks only when they do not fit, Setup's GlobalSource). A FRAP or FDAP
 * analysis has no row for the quality check, which does not show its series.
 */
function SegmentRows(A) {
	var out = [], chain = ChainEntries(A.hand);
	for (var i = 0; i < chain.length; i++) {
		var label = "" + chain[i].label;
		if (chain[i].optional === true) {
			if (!FrapAnalysis(A)) out.push({ head: label, text: "You choose whether to run it", yours: true });
			continue;
		}
		if (i === 0) {
			var asks = "Automated. Asks only if images may need excluding";
			if (Get(A.seg, "SetupAlignment") === "On") {
				asks += (Get(A.seg, "SetupAlignOffsets") === "Global") ? " or the first analysis's offsets do not fit" : " or a channel has alignment outliers";
			}
			if (Get(A.seg, "Z.AutoFocus") === "0") out.push({ head: label, text: "You pick each stack's in-focus slices", yours: true });
			out.push({ head: out.length > 0 ? "" : label, text: asks, yours: false });
			continue;
		}
		// The step that saves the selections is the one done by hand
		var hand = (Str(chain[i].writesStage) === "CellsSaved") ? HandStep(A) : "";
		out.push({ head: label, text: hand !== "" ? hand : "Automated", yours: hand !== "" });
	}
	return out;
}

// The measurement card's rows: every run to repeat
function MeasureRows(A) {
	var out = [], labels = RunLabels(A.routines);
	if (labels.length === 0) labels = ["None"];
	for (var i = 0; i < labels.length; i++) out.push({ head: "", text: labels[i], yours: false });
	return out;
}

// Under them, Measurement processing's saved results, which are the operator's
// to rerun, and the measurements the menu does not run
function MeasureFoot(A) {
	var out = [], heads = [];
	for (var k = 0; k < A.mp.length; k++) heads.push(MpHead(A.mp[k]));
	if (heads.length > 0) {
		out.push({ yours: true, text: "Measurement processing: you rerun "
			+ (heads.length <= 3 ? AndList(heads) : "its " + heads.length + " saved results") + " by hand at the end" });
	}
	if (A.missing.length > 0) out.push({ yours: false, text: "Not repeated: " + AndList(A.missing) });
	return out;
}

/* THE START WINDOW, DRAWN, as Options sheet.js draws its choice: S is that
 * sheet, whose present() shows it and waits, and whose colors, faces and buttons
 * these are. The answer is button=<label>, or CLOSED. The first way on that can
 * be taken is filled and on Enter. A row of the operator's is amber, as the step
 * waiting for them is in the progress window. A card neither its own button nor
 * Run start to finish can use is grey. A long list of measurements scrolls.
 */
function StartBuild(S, spec) {
	var T = { answer: null, buttons: [], notes: [], cards: [], scrolls: [],
		reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
		latch: new Packages.java.util.concurrent.CountDownLatch(1) };
	var f = new Swing.JFrame(spec.title), ijFrame = IJ.getInstance();
	if (ijFrame != null && ijFrame.getIconImage() != null) f.setIconImage(ijFrame.getIconImage());
	f.setDefaultCloseOperation(Swing.WindowConstants.DO_NOTHING_ON_CLOSE);
	T.frame = f;
	var room = PartRoom(Awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds().height);
	T.fill = -1;
	for (var c = spec.choices.length - 1; c >= 0; c--) if (!spec.choices[c].off) T.fill = c;
	var root = Stack(S.BG, 18, 20);
	root.add(S.label(spec.title, S.face(Awt.Font.BOLD, 18), S.INK));
	root.add(Swing.Box.createVerticalStrut(8));
	var lines = SplitLines(spec.note);
	for (var n = 0; n < lines.length; n++) root.add(Wrapped(S, lines[n], S.face(Awt.Font.PLAIN, 14), S.INK, 2 * PART_W));
	root.add(Swing.Box.createVerticalStrut(16));

	var row = new Swing.JPanel(new Awt.GridLayout(1, spec.parts.length, 16, 0));
	row.setBackground(new Awt.Color(S.BG));
	row.setAlignmentX(0);
	for (var p = 0; p < spec.parts.length; p++) {
		var part = spec.parts[p];
		var dead = spec.choices[part.choice].off && spec.choices[0].off;
		var top = Stack(S.CARD, 0, 0);
		var scrolls = part.rows.length > room;
		top.add(S.label(part.head + (scrolls ? " (" + part.rows.length + ")" : ""), S.face(Awt.Font.BOLD, 15), dead ? S.MUTED : S.INK));
		top.add(Swing.Box.createVerticalStrut(10));
		var rows = PartRows(S, part.rows, dead);
		top.add(scrolls ? Scrolled(S, T, rows, room) : rows);
		for (var u = 0; u < part.foot.length; u++) {
			top.add(Swing.Box.createVerticalStrut(u > 0 ? 5 : 12));
			top.add(Wrapped(S, part.foot[u].text, S.face(Awt.Font.PLAIN, 13), dead ? S.MUTED : (part.foot[u].yours ? S.AMBER : S.SOFT), PART_W));
		}
		// The button at the card's foot, so the two stand level
		var card = new Swing.JPanel(new Awt.BorderLayout(0, 16));
		card.setBackground(new Awt.Color(S.CARD));
		card.setBorder(Swing.BorderFactory.createCompoundBorder(
			Swing.BorderFactory.createLineBorder(new Awt.Color(S.FRAME), 1),
			Swing.BorderFactory.createEmptyBorder(14, 16, 14, 16)));
		card.add(top, Awt.BorderLayout.NORTH);
		card.add(WayOn(S, T, spec, part.choice, S.CARD, PART_W), Awt.BorderLayout.SOUTH);
		T.cards.push(card);
		row.add(card);
	}
	// One height for the lines under the cards' buttons, so the buttons stay level
	var tall = 0;
	for (var h = 0; h < spec.parts.length; h++) tall = Math.max(tall, T.notes[spec.parts[h].choice].getPreferredSize().height);
	for (var e = 0; e < spec.parts.length; e++) {
		var under = T.notes[spec.parts[e].choice];
		under.setVerticalAlignment(Swing.SwingConstants.TOP);
		under.setPreferredSize(new Awt.Dimension(under.getPreferredSize().width, tall | 0));
	}
	root.add(row);
	for (var w = 0; w < spec.choices.length; w++) {
		if (T.buttons[w]) continue;
		root.add(Swing.Box.createVerticalStrut(16));
		root.add(WayOn(S, T, spec, w, S.BG, 2 * PART_W));
	}
	if (T.fill >= 0) {
		f.getRootPane().setDefaultButton(T.buttons[T.fill]);
		T.focus = T.buttons[T.fill];
	}
	var none = function (ev) { };
	f.addWindowListener(new Awt.event.WindowListener({
		windowClosing: function (ev) { S.finish(T, "CLOSED"); },
		windowOpened: none, windowClosed: none, windowIconified: none,
		windowDeiconified: none, windowActivated: none, windowDeactivated: none
	}));
	f.setContentPane(root);
	f.pack();
	return T;
}

// A column on the color bg, with room above and below it, and at its sides
function Stack(bg, down, side) {
	var p = new Swing.JPanel();
	p.setLayout(new Swing.BoxLayout(p, Swing.BoxLayout.Y_AXIS));
	p.setBackground(new Awt.Color(bg));
	p.setBorder(Swing.BorderFactory.createEmptyBorder(down, side, down, side));
	p.setAlignmentX(0);
	return p;
}

// text on one line, wrapped at `most` pixels where it is wider
function Wrapped(S, text, font, color, most) {
	var plain = S.label(text, font, color);
	if (plain.getPreferredSize().width <= most) return plain;
	return S.label("<html><table width=" + most + " cellpadding=0 cellspacing=0><tr><td>" + S.escape(text) + "</td></tr></table></html>", font, color);
}

// Way on k: its button as wide as what holds it, and the line under it
function WayOn(S, T, spec, k, bg, most) {
	var way = spec.choices[k], col = Stack(bg, 0, 0);
	var b = S.button(way.label, k === T.fill);
	b.setFont(S.face(Awt.Font.BOLD, 15));
	b.setAlignmentX(0);
	b.setMaximumSize(new Awt.Dimension(32767, b.getPreferredSize().height));
	if (way.off) {
		S.paintButton(b, false, false);
		b.setFocusable(false);
		b.setCursor(Awt.Cursor.getDefaultCursor());
	} else b.addActionListener(S.choicePress(T, way.label));
	T.buttons[k] = b;
	T.notes[k] = Wrapped(S, way.note, S.face(Awt.Font.PLAIN, 13), S.SOFT, most);
	col.add(b);
	col.add(Swing.Box.createVerticalStrut(8));
	col.add(T.notes[k]);
	return col;
}

/* A card's rows, a step's name beside what it asks, or, with no step named, a
 * line of its own across the card.
 */
function PartRows(S, rows, dead) {
	var grid = new Swing.JPanel(new Awt.GridBagLayout());
	grid.setBackground(new Awt.Color(S.CARD));
	grid.setAlignmentX(0);
	var bold = S.face(Awt.Font.BOLD, 13), plain = S.face(Awt.Font.PLAIN, 13);
	var names = [], widest = 0;
	for (var i = 0; i < rows.length; i++) {
		names.push(S.label(rows[i].head, bold, dead ? S.MUTED : S.INK));
		if (rows[i].head !== "") widest = Math.max(widest, names[i].getPreferredSize().width + 20);
	}
	for (var k = 0; k < rows.length; k++) {
		var ins = new Awt.Insets(k > 0 ? 5 : 0, 0, 0, 0);
		var at = new Awt.GridBagConstraints();
		at.gridy = k;
		at.gridx = 0;
		at.anchor = Awt.GridBagConstraints.NORTHWEST;
		at.insets = ins;
		if (widest > 0) {
			grid.add(names[k], at);
			at = new Awt.GridBagConstraints();
			at.gridy = k;
			at.gridx = 1;
			at.anchor = Awt.GridBagConstraints.NORTHWEST;
			at.insets = new Awt.Insets(k > 0 ? 5 : 0, 20, 0, 0);
		}
		at.weightx = 1.0;
		grid.add(Wrapped(S, rows[k].text, plain, dead ? S.MUTED : (rows[k].yours ? S.AMBER : S.SOFT), PART_W - widest), at);
	}
	grid.setMaximumSize(new Awt.Dimension(32767, grid.getPreferredSize().height));
	return grid;
}

// How many rows a card shows on a screen with `high` pixels to use; pure
function PartRoom(high) {
	return Math.max(5, Math.min(PART_ROWS, Math.floor((high - PART_REST) / PART_ROW_H)));
}

// rows in a scroll pane as tall as `room` of them
function Scrolled(S, T, rows, room) {
	var sp = new Swing.JScrollPane(rows, Swing.ScrollPaneConstants.VERTICAL_SCROLLBAR_ALWAYS, Swing.ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
	sp.setBorder(Swing.BorderFactory.createEmptyBorder());
	sp.getViewport().setBackground(new Awt.Color(S.CARD));
	sp.getVerticalScrollBar().setUnitIncrement(16);
	sp.setAlignmentX(0);
	var size = new Awt.Dimension((rows.getPreferredSize().width + sp.getVerticalScrollBar().getPreferredSize().width) | 0, (PART_ROW_H * room) | 0);
	sp.setPreferredSize(size);
	sp.setMaximumSize(new Awt.Dimension(32767, size.height));
	T.scrolls.push(sp);
	return sp;
}

/* RESULTS ALREADY THERE, asked once a way that segments is pressed: Keep and
 * exit first, so Enter changes nothing. No program asks again. Run segmentation
 * only leaves the measurements already here on the disk, made on the selections
 * it replaces (measured, HasMeasurements), and says so.
 */
function KeepSpec(mode, measured) {
	var over = "Run every step and replace the results";
	if (mode === MODE_SEGMENT) {
		over = "Run the segmentation and replace the selections";
		if (measured) over += ". The measurements here are kept, but they describe the old selections";
	}
	return {
		title: TITLE,
		note: "This experiment already has results",
		choices: [
			{ label: BUTTON_KEEP, note: "Run nothing and keep these results" },
			{ label: BUTTON_OVERWRITE, note: over }
		]
	};
}

// Whether a measurement has left its folder here, "_Measurement - <name>"
function HasMeasurements(root) {
	var subs = new JFile(ResultsDir(root)).listFiles();
	if (subs === null) return false;
	for (var i = 0; i < subs.length; i++) {
		if (subs[i].isDirectory() && ("" + subs[i].getName()).indexOf("_Measurement - ") === 0) return true;
	}
	return false;
}

/* The measurements whose results are here already, by label: a step's own entry
 * file or results folder. A run that only saves one mask for every frame has
 * no results, and a program with no folder of its own (the CellProfiler
 * exports) has only the entry.
 */
function MeasuredAlready(rr, steps) {
	var out = [];
	for (var i = 0; i < steps.length; i++) {
		var s = steps[i];
		var entry = rr + DOC_REL + "Measurement Settings/" + (s.run !== "" ? s.run : s.record) + " entry.txt";
		var folder = s.fixed ? "" : StepFolder(s);
		if (IsFile(entry) || (folder !== "" && IsDir(rr + folder))) out.push(RunLabel(s));
	}
	return out;
}

/* HOW THIS EXPERIMENT'S CHANNELS DIFFER from the first analysis's, a sentence
 * each: the measurements read their channels by number, so a channel that
 * holds something else is measured as if it were the first analysis's. Both
 * sides are the settings files' Setup answers; [] when this experiment has
 * none, as selections with no record do. An identity is compared only where
 * both have one, since Setup does not require it.
 */
function ChannelDifferences(A, rr) {
	var text = ReadFile(rr + DOC_REL + SETTINGS_FOLDER + "/" + SEG_FILE);
	if (text === null) return [];
	var here = KeyValues(text), out = [];
	var n1 = Get(A.seg, "ChannelsDetected"), n2 = Get(here, "ChannelsDetected");
	if (n1 !== "" && n2 !== "" && n1 !== n2) {
		out.push("This experiment's images have " + n2 + " channel" + (n2 === "1" ? "" : "s") + ", and " + A.name + "'s have " + n1);
	}
	var most = Math.min(parseInt(n1, 10), parseInt(n2, 10));
	for (var c = 1; c <= most; c++) {
		var was = ContentWord(Get(A.seg, "ChannelContent" + c)), now = ContentWord(Get(here, "ChannelContent" + c));
		if (was !== "" && now !== "" && was !== now) {
			out.push("Channel " + c + " is " + now + " here and " + was + " in " + A.name);
			continue;
		}
		was = Get(A.seg, "ChannelIdentity" + c);
		now = Get(here, "ChannelIdentity" + c);
		if (was !== "" && now !== "" && was.toLowerCase() !== now.toLowerCase()) {
			out.push("Channel " + c + " is " + now + " here and " + was + " in " + A.name);
		}
	}
	var t1 = SegmentedType(A.seg), t2 = SegmentedType(here);
	if (t1 !== "" && t2 !== "" && t1 !== t2) {
		out.push("The selections here are of the type " + t2 + ", and " + A.name + "'s are " + t1);
	}
	return out;
}

function ContentWord(v) { return Get(CONTENT_WORDS, v) !== "" ? CONTENT_WORDS[v] : v; }

// What was segmented: Draw ROIs' own answer, or the segmented channel's type
function SegmentedType(seg) {
	if (Get(seg, "SegmentedBy") === "Draw ROIs") return ContentWord(Get(seg, "SegmentedObject"));
	return ContentWord(Get(seg, "ChannelContent" + Get(seg, "CellMaskChannel")));
}

/* BEFORE RUN MEASUREMENTS ONLY, one window with whatever the operator should
 * know, or null for nothing to say: the results it replaces, the measurements
 * it leaves out, the channels that differ. The first button changes nothing
 * and is the one on Enter; no program asks again.
 */
function CheckSpec(A, here, already, differ) {
	var items = [];
	if (already.length > 0) items.push({ head: "Results replaced", text: AndList(already) });
	for (var o = 0; o < here.left.length; o++) {
		items.push({ head: "Not measured", text: here.left[o].label + ". " + here.left[o].why.charAt(0).toUpperCase() + here.left[o].why.substring(1) });
	}
	for (var d = 0; d < differ.length; d++) items.push({ head: "Channels differ", text: differ[d] });
	if (items.length === 0) return null;
	return {
		title: TITLE,
		note: already.length > 0 ? "This experiment already has results from " + (already.length === 1 ? "one of these measurements" : already.length + " of these measurements")
			: "Check this before the measurements run",
		list: { head: "", items: items, foot: "", wrap: LINE_W },
		choices: already.length > 0
			? [{ label: BUTTON_KEEP, note: "Run nothing and keep these results" },
			   { label: BUTTON_OVERWRITE, note: "Run the measurements and replace these results" }]
			: [{ label: BUTTON_CANCEL, note: "Run nothing" },
			   { label: BUTTON_CONTINUE, note: "Run the measurements that can run here" }]
	};
}

/* APPLY SETTINGS ONLY ON AN EXPERIMENT WITH RESULTS: the dark reference and the
 * flat field in its documentation folder are the ones those results were made
 * with, and CopyDocs replaces them. Cancel first, so Enter changes nothing.
 */
function ApplySpec(A) {
	return {
		title: TITLE,
		note: "This experiment already has results",
		choices: [
			{ label: BUTTON_CANCEL, note: "Change nothing" },
			{ label: BUTTON_APPLY_HERE, note: "Replaces this experiment's dark reference and flat field with those of " + A.name }
		]
	};
}

// ===========================================================================
// the flow
// ===========================================================================

var run = null;

// A program of a running repeat is running now: RunEntry's `finally` hands its
// ending here
function Owns() { return run !== null && run.running !== null; }
function Active() { return run !== null; }

/* The repeat's key for the program about to run: where analysis 1's settings
 * are, fresh or resumed, whether to overwrite, and for a measurement its
 * record name, so a program that writes several records, such as
 * Other structure's one per structure, takes the one being repeated, and the
 * run's own name, so a program run twice takes that run's settings (the
 * measurement block's RepeatValue("record") and RepeatSettingsLines).
 */
function SetRepeatKey(state, step) {
	try {
		IJ.setProperty(REPEAT_KEY, "source=" + run.src + "\nstate=" + state + "\noverwrite=" + PGet(run.P, "Overwrite")
			+ "\nrecord=" + Str(step.record) + (Str(step.run) !== "" ? "\nrun=" + step.run : ""));
	} catch (e) { }
}

function ClearRepeatKey() {
	try { IJ.setProperty(REPEAT_KEY, null); } catch (e) { }
}

function SaveProgress() {
	return WriteAtomic(ProgressIn(run.rr), PText(run.P), false);
}

function Repaint() {
	try { ReadState(); Render(); } catch (e) { }
}

function StepIndex(step) {
	if (run === null) return -1;
	for (var i = 0; i < run.steps.length; i++) {
		if (run.steps[i] === step) return i;
	}
	return -1;
}

/* THE BUTTON, on the event thread. The experiment open in the menu is the one
 * the settings are applied to (decision 14); the folder chosen only finds the
 * analysis they come from.
 */
function Press() {
	if (run !== null) return;
	var ui = Hooks.ui;
	var root = ExperimentRoot();
	if (root === "") {
		ui.message("Choose the experiment folder first. This is the experiment to repeat the analysis on, and it holds the images.", false);
		return;
	}
	if (!IsDir(root)) { ui.message("The experiment folder cannot be found:\n\n" + root, true); return; }
	var misnamed = MisnamedResults(root);
	if (misnamed !== "") { ui.message(misnamed, true); return; }
	var folder = ui.chooseFolder();
	if (folder === "") return;
	folder = EnsureSlash(folder);
	// Off the event thread: a folder high up on a network drive takes a while
	SetBusy(true, TITLE);
	Hooks.async(function () {
		return FindSettings(folder, ResultsDir(root));
	}, function (walk) {
		SetBusy(false);
		OnFound(root, folder, walk);
	});
}

/* AN EXPERIMENT WHOSE RESULTS FOLDER HAS ANOTHER NAME, usually because the
 * experiment folder was renamed since: every program refuses it (Setup's
 * MisnamedResultsMessage), but only while no folder has the right name, and a
 * repeat makes that folder before any program runs. So it is refused here
 * first, in the same words. "" when there is nothing to say.
 */
function MisnamedResults(root) {
	var want = ResultsDir(root);
	if (IsDir(want)) return "";
	var subs = new JFile(root).listFiles();
	if (subs === null) return "";
	for (var i = 0; i < subs.length; i++) {
		if (!subs[i].isDirectory() || !IsResultsFolder("" + subs[i].getPath())) continue;
		return "This experiment folder holds a _FluoroMAP Results folder under another name:\n\n" + subs[i].getName()
			+ "\n\nFluoroMAP names that folder after the experiment folder it is in, which makes it\n\n" + FolderName(want)
			+ "\n\nIf this experiment folder was renamed after its analysis, give that folder this name to go on with it."
			+ "\nIf that folder came from another experiment, move it out of this experiment folder.";
	}
	return "";
}

// What the search found: a refusal, an unfinished repeat, or the start window
function OnFound(root, folder, walk) {
	var ui = Hooks.ui;
	if (walk === null || typeof walk !== "object") { ui.message("The folder could not be searched.\n\n" + Str(walk), true); return; }
	if (walk.error !== "") { ui.message(walk.error, true); return; }
	if (walk.found.length === 0) {
		if (walk.own.length > 0) {
			ui.message("The only finished analysis in\n\n" + folder + "\n\nis this experiment's own:\n\n" + walk.own[0]
				+ "\n\nChoose the folder of the analysis to repeat.", true);
		} else {
			ui.message("No finished analysis was found in\n\n" + folder
				+ "\n\nChoose the experiment folder, or the _FluoroMAP Results folder, of an analysis whose segmentation has finished.", true);
		}
		return;
	}
	if (walk.found.length > 1) {
		var shown = walk.found.slice(0, 10);
		if (walk.found.length > 10) shown.push("and " + (walk.found.length - 10) + " more");
		ui.message("More than one finished analysis was found in\n\n" + folder + "\n\n" + shown.join("\n")
			+ "\n\nChoose a folder that holds only the analysis to repeat.", true);
		return;
	}
	var A = ReadAnalysis(walk.found[0]);
	if (A.refusal !== "") { ui.message(A.refusal, true); return; }
	var P = ReadProgress(root);
	if (P !== null) { AskResume(root, A, P); return; }
	ShowStart(root, A, false);
}

// The mode a progress file was written in
function ModeOf(P) {
	var m = PGet(P, "Mode");
	return (m === MODE_MEASURE || m === MODE_SEGMENT) ? m : MODE_ALL;
}

/* A REPEAT STOPPED PART WAY ON THIS EXPERIMENT. The same analysis chosen:
 * Continue the repeat or Start over. Another: Continue the repeat of <A> or
 * Start over with <B>. One whose settings changed since or are gone cannot be
 * continued.
 */
function AskResume(root, A, P) {
	var ui = Hooks.ui;
	var stored = PGet(P, "Source");
	var storedOk = SourceStill(stored, PGet(P, "SourceCompleted"));
	var same = storedOk && Canonical(stored) === Canonical(A.src);
	var storedName = storedOk ? ReadAnalysis(stored).name : FolderName(ParentOf(ParentOf(stored)));
	var keepLabel = "", overLabel = "", note = "";
	var choices = [];
	var what = "A repeat of ";
	if (ModeOf(P) === MODE_MEASURE) what = "A repeat of the measurements of ";
	if (ModeOf(P) === MODE_SEGMENT) what = "A repeat of the segmentation of ";
	if (same) {
		keepLabel = "Continue the repeat";
		overLabel = "Start over";
		note = what + A.name + " on this experiment stopped part way.";
	} else if (storedOk) {
		keepLabel = "Continue the repeat of " + storedName;
		overLabel = "Start over with " + A.name;
		note = what + storedName + " on this experiment stopped part way.\nThe folder chosen holds " + A.name + ".";
	} else {
		overLabel = "Start over with " + A.name;
		note = "A repeat on this experiment stopped part way, and the settings it used\nhave changed since, or are gone:\n" + stored;
	}
	if (keepLabel !== "") choices.push({ label: keepLabel, note: "Go on from the step it stopped at, with the settings it started with" });
	choices.push({ label: overLabel, note: "Begin again from the start window" });
	if (keepLabel === "") choices.push({ label: "Leave it", note: "Change nothing" });
	SetBusy(true, TITLE);
	Hooks.async(function () {
		return ui.choice({ title: TITLE, note: note, choices: choices });
	}, function (answer) {
		SetBusy(false);
		var a = Str(answer);
		if (keepLabel !== "" && a === "button=" + keepLabel) { ResumeChain(root, stored, P); return; }
		if (a === "button=" + overLabel) { ShowStart(root, A, true); return; }
		if (a.indexOf("ERROR|") === 0) ui.message("The Repeat analysis window could not be shown.\n\n" + a.substring(6), true);
	});
}

/* THE REPEAT'S CRASH MARKER, ACCEPTED as the menu opened: the experiment it
 * names, with no folder chooser - the settings are the ones it started from.
 */
function ResumeFrom(root) {
	if (run !== null) return;
	var ui = Hooks.ui;
	var P = ReadProgress(root);
	if (P === null) {
		ui.message("There is no repeat to continue on\n\n" + root + "\n\nIt finished, or its progress was removed.", false);
		return;
	}
	var stored = PGet(P, "Source");
	if (!SourceStill(stored, PGet(P, "SourceCompleted"))) {
		ui.message("The repeat on " + FolderName(root) + " cannot go on: the settings it used have changed since, or are gone:\n\n"
			+ stored + "\n\nPress Repeat analysis to start it over.", true);
		return;
	}
	ResumeChain(root, stored, P);
}

/* EVERY RESUME, before it runs anything, in the way it was started (Mode): the
 * config put in place again (another experiment may have replaced it), the
 * steps walked against the disk, the later steps' old lines gone, and nothing
 * asked that was answered - no Keep or Overwrite question, the start window's
 * answers and the checkpoint read back.
 */
function ResumeChain(root, src, P) {
	var ui = Hooks.ui;
	var A = ReadAnalysis(src);
	if (A.refusal !== "") { ui.message(A.refusal, true); return; }
	var mode = ModeOf(P);
	if (mode !== MODE_MEASURE && A.noSeg !== null) { ui.message(A.noSeg.says, true); return; }
	var here = Runnable(root, A, mode);
	if (mode === MODE_MEASURE && here.can.length === 0) {
		ui.message("The repeat cannot go on: this experiment no longer has the selections it was measuring.\n\n" + here.root, true);
		return;
	}
	var steps = PlanSteps(here.can, AnyRerun(P), A.hand, mode);
	var rr = RunDir(root, mode);
	var plan = ResumePlan(steps, P, rr);
	ResumeTidy(P, steps, plan.at);
	var err = (mode === MODE_MEASURE) ? PointConfig(root) : SeedConfig(root, src, true);
	if (err !== "") { ui.message("The repeat could not go on: its settings could not be put in place.\n\n" + err, true); return; }
	// The first step still to run: the copies are made again, since the repeat
	// may have stopped before the first ones were whole
	var copied = { lines: [], error: "" };
	if (plan.at === 0) copied = CopiesFor(A, root, mode);
	if (copied.error !== "") { ui.message("The repeat could not go on.\n\n" + copied.error, true); return; }
	err = WriteAtomic(ProgressIn(rr), PText(P), false);
	if (err !== "") { ui.message("The repeat could not go on: its progress could not be saved.\n\n" + err, true); return; }
	Repaint();
	var where = (plan.at < steps.length) ? steps[plan.at].label : "its end";
	var notices = copied.lines.concat(["Resumed at " + where + ", " + ShownStamp(NowStamp()) + "."]);
	if (mode === MODE_MEASURE) notices = notices.concat(DifferenceNotices(A, rr));
	BeginRun(root, A, steps, P, plan.at, plan.kept, notices, true, here.left);
}

/* The measurements this way of running runs, as MeasuresHere gives them: from
 * the top every one, since the selections are still to be made, and a program
 * that then finds none of its type stops and is asked about (AskGoOn). None in
 * Run segmentation only.
 */
function Runnable(root, A, mode) {
	if (mode === MODE_MEASURE) return MeasuresHere(root, A.routines);
	if (mode === MODE_SEGMENT) return { root: ResultsDir(root), can: [], left: [], any: true };
	return { root: ResultsDir(root), can: A.routines, left: [], any: true };
}

/* RUN MEASUREMENTS ONLY SEEDS NO CONFIG: a measurement program reads FilePath
 * and nothing else, and this experiment's own segmentation settings stay as
 * they are. FilePath is written only when another experiment is open in the
 * config, as choosing this one would write it. "" when it is in place.
 */
function PointConfig(root) {
	var now = ReadFile(ConfigPath());
	var held = (now === null) ? {} : ParseKeyValues(now);
	if (Get(held, "FilePath") !== "" && EnsureSlash(Get(held, "FilePath")) === EnsureSlash(root)) return "";
	return Str(WriteExperimentToConfig(root));
}

/* The copies each way of running makes: all of CopyDocs', or only the
 * measurement settings, for the programs opened by hand afterward, since a
 * dark reference and a flat field belong to a segmentation.
 */
function CopiesFor(A, root, mode) {
	if (mode !== MODE_MEASURE) return CopyDocs(A, root);
	var res = { lines: [], error: "" };
	try { res.lines.push(CopyApplied(A, RunDir(root, mode) + DOC_REL)); }
	catch (e) { res.error = "" + e; }
	return res;
}

function DifferenceNotices(A, rr) {
	var out = ChannelDifferences(A, rr);
	for (var i = 0; i < out.length; i++) out[i] = out[i] + ".";
	return out;
}

// A choice window asked off the event thread, its answer handed to then()
function AskChoice(spec, then) {
	SetBusy(true, TITLE);
	Hooks.async(function () {
		return Hooks.ui.choice(spec);
	}, function (answer) {
		SetBusy(false);
		then(Str(answer));
	});
}

// "" for an answer that is a button or a close, else what the operator is told
function ChoiceFault(answer) {
	if (answer.indexOf("ERROR|") === 0 || answer === "HEADLESS") return "The Repeat analysis window could not be shown.\n\n" + answer;
	return "";
}

/* The start window, or, with no way on open, why: the segmentation's reason
 * where it has one, since the other is then of no use, and the measurements'.
 */
function ShowStart(root, A, replace) {
	var W = WaysOn(root, A);
	if (W.segment !== "" && W.measure !== "") {
		var says = (A.noSeg !== null) ? A.noSeg.says : "The folder open in the menu is a _FluoroMAP Results folder:\n\n" + root
			+ "\n\nThe segmentation needs the experiment folder itself, with its images.";
		Hooks.ui.message(says + "\n\nIts measurements cannot be repeated here either: " + W.measure + ".", true);
		return;
	}
	AskChoice(StartSpec(root, A), function (answer) { OnStart(root, A, replace, answer); });
}

function OnStart(root, A, replace, answer) {
	var ui = Hooks.ui;
	var fault = ChoiceFault(answer);
	if (fault !== "") { ui.message(fault, true); return; }
	if (answer === "button=" + BUTTON_APPLY) {
		if (!HasResults(root)) { ApplyOnly(root, A, replace); return; }
		AskChoice(ApplySpec(A), function (go) {
			var fault1 = ChoiceFault(go);
			if (fault1 !== "") { ui.message(fault1, true); return; }
			if (go === "button=" + BUTTON_APPLY_HERE) ApplyOnly(root, A, replace);
		});
		return;
	}
	if (answer === "button=" + BUTTON_MEASURE) { OnMeasure(root, A); return; }
	if (answer !== "button=" + BUTTON_RUN && answer !== "button=" + BUTTON_SEGMENT) return;
	var mode = (answer === "button=" + BUTTON_SEGMENT) ? MODE_SEGMENT : MODE_ALL;
	if (!HasResults(root)) { StartChain(root, A, "0", mode); return; }
	AskChoice(KeepSpec(mode, HasMeasurements(root)), function (keep) {
		var fault2 = ChoiceFault(keep);
		if (fault2 !== "") { ui.message(fault2, true); return; }
		if (keep === "button=" + BUTTON_OVERWRITE) { StartChain(root, A, "1", mode); return; }
		if (keep === "button=" + BUTTON_KEEP) ui.message("Nothing was run, and this experiment's results have not changed.", false);
	});
}

// RUN MEASUREMENTS ONLY, pressed: started, after CheckSpec where it has
// something to say
function OnMeasure(root, A) {
	var ui = Hooks.ui;
	var here = MeasuresHere(root, A.routines);
	var already = MeasuredAlready(here.root, here.can);
	var check = CheckSpec(A, here, already, ChannelDifferences(A, here.root));
	if (check === null) { StartChain(root, A, "0", MODE_MEASURE); return; }
	AskChoice(check, function (go) {
		var fault = ChoiceFault(go);
		if (fault !== "") { ui.message(fault, true); return; }
		if (go === "button=" + BUTTON_OVERWRITE) { StartChain(root, A, "1", MODE_MEASURE); return; }
		if (go === "button=" + BUTTON_CONTINUE) { StartChain(root, A, "0", MODE_MEASURE); return; }
		if (go === "button=" + BUTTON_KEEP) ui.message("Nothing was run, and this experiment's results have not changed.", false);
	});
}

/* APPLY SETTINGS ONLY (decision 17): the config seeded and the two copies
 * made, then nothing runs. Measurement processing is not touched. Running it
 * again does the same. The message is the
 * same for every analysis: what was copied, or found missing, stays out of
 * it, and only a copy that failed is said.
 */
function ApplyOnly(root, A, replace) {
	var ui = Hooks.ui;
	var err = SeedConfig(root, A.src);
	if (err !== "") { ui.message("The settings could not be put in place.\n\n" + err, true); return; }
	var copied = CopyDocs(A, root);
	if (replace) DropProgress(root);
	Repaint();
	var text = "Settings from " + A.name + " applied as new defaults for this experiment. Run segmentation and measurements manually";
	if (copied.error !== "") text += "\n\nCopying stopped part way:\n" + copied.error;
	ui.message(text, copied.error !== "");
}

/* EVERY WAY OF RUNNING, FROM ITS FIRST STEP: the progress file first, so a
 * crash from here on is resumable, and any other repeat's on this experiment
 * goes; then the config and the copies, or only what the measurements need
 * (PointConfig, CopiesFor). A start that fails before any program runs leaves
 * no progress file behind. Every saved Measurement processing result is marked
 * to rerun, unless nothing is measured.
 */
function StartChain(root, A, overwrite, mode) {
	var ui = Hooks.ui;
	var here = Runnable(root, A, mode);
	var rr = RunDir(root, mode);
	var steps = PlanSteps(here.can, A.mp.length > 0, A.hand, mode);
	var P = PNew();
	PSet(P, "Format", "1");
	PSet(P, "Source", A.src);
	PSet(P, "SourceCompleted", Get(A.seg, "SegmentationCompleted"));
	PSet(P, "Mode", mode);
	PSet(P, "Started", NowStamp());
	PSet(P, "Overwrite", overwrite);
	for (var k = 0; k < A.mp.length && mode !== MODE_SEGMENT; k++) PSet(P, "Rerun." + A.mp[k].folder, "1");
	var path = ProgressIn(rr);
	DropProgress(root);
	var err = WriteAtomic(path, PText(P), false);
	if (err !== "") { ui.message("The repeat could not start: its progress could not be saved.\n\n" + path + "\n\n" + err, true); return; }
	var copied = { lines: [], error: "" };
	err = (mode === MODE_MEASURE) ? PointConfig(root) : SeedConfig(root, A.src);
	if (err === "") {
		copied = CopiesFor(A, root, mode);
		err = copied.error;
	}
	if (err !== "") {
		var pf = new JFile(path);
		if (pf.exists()) pf["delete"]();
		ui.message("The repeat could not start.\n\n" + err, true);
		return;
	}
	var notices = copied.lines.slice(0);
	var against = Get(A.meas, "MeasuredAgainst");
	if (mode !== MODE_SEGMENT && against !== "" && against !== Get(A.seg, "SegmentationCompleted")) {
		notices.push("The first analysis's measurements used the selections of Segmentation record " + ShownStamp(against)
			+ ", not the " + ShownStamp(Get(A.seg, "SegmentationCompleted")) + " its settings describe.");
	}
	if (mode === MODE_MEASURE) notices = notices.concat(DifferenceNotices(A, rr));
	else if (Get(A.seg, "RebuiltBy") !== "") {
		notices.push("The first analysis's cells were rebuilt, so its flat-field correction and channel alignment are repeated as the rebuild left them.");
	}
	notices.push("Settings written by FluoroMAP " + Get(A.seg, "FluoroMAP") + ".");
	Repaint();
	BeginRun(root, A, steps, P, 0, [], notices, false, here.left);
}

// left: the measurements with no selections here (MeasuresHere)
function BeginRun(root, A, steps, P, at, kept, notices, resumed, left) {
	var mode = ModeOf(P);
	run = { root: root, rr: RunDir(root, mode), mode: mode, A: A, src: A.src, steps: steps, P: P, at: at,
	        running: null, notices: notices, resumed: resumed, left: left, appOpened: false };
	RepeatMarkerWrite(root);
	RepeatRunningSet(root);
	var labels = [], states = [], details = [];
	for (var i = 0; i < steps.length; i++) {
		var was = kept.indexOf(i) >= 0;
		var passed = was && steps[i].kind === "optional" && !PHas(P, "Done." + steps[i].key);
		var out = was && PHas(P, "Skipped." + steps[i].key);
		labels.push(steps[i].label);
		states.push(passed || out ? "skipped" : (was ? "done" : "waiting"));
		details.push(out ? LEFT_OUT : (passed ? SkippedWords(P) : (was ? "done before" : "")));
	}
	Hooks.ui.progressOpen(TITLE, labels, states, details);
	Advance();
}

// Why the optional step was passed over, as its row says it
function SkippedWords(P) {
	return PGet(P, "Checkpoint") === "none" ? "nothing to check" : "not chosen";
}

/* Whether the quality check has anything to show: a selection in a condition's
 * Individual Selections/, the one folder it reads. Time series and FRAP series
 * are saved elsewhere, and on them alone the program stops with nothing found,
 * which would stop the repeat.
 */
function Checkable(rr) {
	var subs = new JFile(rr).listFiles();
	if (subs === null) return false;
	for (var i = 0; i < subs.length; i++) {
		if (!subs[i].isDirectory()) continue;
		var name = "" + subs[i].getName();
		if (name.charAt(0) === "." || /^_?fluoromap documentation$/i.test(name)) continue;
		var files = new JFile(subs[i], "Individual Selections").listFiles();
		if (files === null) continue;
		for (var k = 0; k < files.length; k++) {
			if (files[k].isFile() && /\.zip$/i.test("" + files[k].getName())) return true;
		}
	}
	return false;
}

/* THE NEXT STEP, on the event thread: the checkpoint before the optional step
 * until it is answered (once per repeat, and not asked with nothing for that step to
 * check: Checkable), the app when it is reached, and
 * otherwise a program; the end once the steps are run.
 */
function Advance() {
	if (run === null) return;
	if (!MenuOpen()) { Stop("closed", null, ""); return; }
	while (run.at < run.steps.length) {
		var step = run.steps[run.at];
		if (step.kind === "optional") {
			if (PGet(run.P, "Checkpoint") === "") {
				if (Checkable(run.rr)) { AskCheckpoint(); return; }
				PSet(run.P, "Checkpoint", "none");
				var err = SaveProgress();
				if (err !== "") { Stop("write", step, err); return; }
			}
			if (PassedOver(run.P)) {
				Hooks.ui.progressSet(run.at, "skipped", SkippedWords(run.P));
				run.at++;
				continue;
			}
		}
		if (step.kind === "app") {
			OpenApp(step);
			run.at++;
			continue;
		}
		RunStep(step);
		return;
	}
	Finish();
}

function RunStep(step) {
	var key = step.key;
	var state = PHas(run.P, "Started." + key) ? "resume" : "fresh";
	// The first start is kept: what the step wrote before a stop is still this repeat's (StepOnDisk)
	if (state === "fresh") PSet(run.P, "Started." + key, NowStamp());
	var err = SaveProgress();
	if (err !== "") { Stop("write", step, err); return; }
	SetRepeatKey(state, step);
	try { JSystem.clearProperty(NOW_PROP); } catch (e) { }
	Hooks.ui.progressSet(run.at, "running", state === "resume" ? "resumed" : "");
	run.running = step;
	var started = false;
	try { started = (RunEntry(step.entry) === true); } catch (e2) { started = false; }
	if (!started && run !== null) {
		run.running = null;
		ClearRepeatKey();
		Stop("refused", step, "");
	}
}

/* A STEP'S PROGRAM HAS RETURNED (RunEntry's `finally`, on the event thread).
 * proceed is "repeat" when its end-of-run window was reached: the step is
 * done, written down with what it said, and the next starts. Anything else -
 * exit(), an abort, an error, a window with nothing to go on to - stops here,
 * and for a measurement asks whether to go on without it (AskGoOn): nothing
 * after a measurement needs it, except one that measures in its mask.
 */
function StepEnded(proceed, carry) {
	if (run === null || run.running === null) return;
	var step = run.running;
	run.running = null;
	ClearRepeatKey();
	try { JSystem.clearProperty(NOW_PROP); } catch (e) { }
	if (Str(proceed) !== REPEAT_DONE) {
		if (step.kind === "routine") AskGoOn(step);
		else Stop("ended", step, "");
		return;
	}
	PSet(run.P, "Done." + step.key, NowStamp());
	PSet(run.P, "Said." + step.key, Flatten(carry));
	var err = SaveProgress();
	if (err !== "") { Stop("write", step, err); return; }
	Hooks.ui.progressSet(run.at, "done", ClockOf(PGet(run.P, "Done." + step.key)));
	run.at++;
	Advance();
}

/* A MEASUREMENT THAT STOPPED, after its own message: a channel, a mask or a
 * type of selection the new experiment does not have stops it every time, so
 * the repeat would come back to it on every resume and never reach the rest.
 * Stop here, on Enter, keeps it as the step to go on from. Go on without it
 * writes Skipped.<step>, which a resume passes over and the record names.
 */
function AskGoOn(step) {
	var at = run.at;
	var more = false;
	for (var i = at + 1; i < run.steps.length; i++) { if (run.steps[i].kind === "routine") more = true; }
	Hooks.ui.progressSet(at, "stopped", "");
	SetBusy(true, TITLE);
	Hooks.async(function () {
		return Hooks.ui.choice({
			title: TITLE,
			note: step.label + " stopped before it finished",
			choices: [
				{ label: CHOICE_STOP, note: "Keep the finished steps. Press Repeat analysis later to go on from this measurement" },
				{ label: CHOICE_GO_ON, note: more ? "Leave it out and run the other measurements" : "Leave it out and finish the repeat" }
			]
		});
	}, function (answer) {
		SetBusy(false);
		if (run === null) return;
		var a = Str(answer);
		if (a === "button=" + CHOICE_STOP || a === "CLOSED") { Stop("quiet", step, ""); return; }
		if (a !== "button=" + CHOICE_GO_ON) { Stop("ended", step, ""); return; }
		PSet(run.P, "Skipped." + step.key, NowStamp());
		var err = SaveProgress();
		if (err !== "") { Stop("write", step, err); return; }
		Hooks.ui.progressSet(at, "skipped", LEFT_OUT);
		run.at++;
		Advance();
	});
}

/* THE CHECKPOINT AFTER SEGMENTATION OR DRAW ROIS (decision 3): asked once per
 * repeat, its answer kept as Checkpoint=qc|skip, so a resume does not ask it
 * again. Its words follow whether a measurement comes after it.
 */
function AskCheckpoint() {
	var at = run.at;
	var step = run.steps[at];
	var before = run.steps[at - 1].label;
	var more = false;
	for (var i = at + 1; i < run.steps.length; i++) { if (run.steps[i].kind === "routine") more = true; }
	Hooks.ui.progressSet(at, "review", "");
	SetBusy(true, TITLE);
	Hooks.async(function () {
		return Hooks.ui.choice({
			title: TITLE,
			note: before + " has finished.\nRun the quality check" + (more ? " before the measurements?" : "?"),
			choices: [
				{ label: CHOICE_QC, note: "Look over the selections yourself, and reject or separate any that are wrong" },
				{ label: more ? CHOICE_SKIP : CHOICE_FINISH, note: (more ? "Measure" : "Keep") + " the selections as " + before + " left them" }
			]
		});
	}, function (answer) {
		SetBusy(false);
		if (run === null) return;
		var a = Str(answer);
		if (a === "button=" + CHOICE_QC) PSet(run.P, "Checkpoint", "qc");
		else if (a === "button=" + (more ? CHOICE_SKIP : CHOICE_FINISH)) PSet(run.P, "Checkpoint", "skip");
		// Closed by its X: the operator's choice to stop, so no warning
		else if (a === "CLOSED") { Stop("quiet", step, ""); return; }
		else { Stop("checkpoint", step, (a.indexOf("ERROR|") === 0) ? a.substring(6) : ""); return; }
		var err = SaveProgress();
		if (err !== "") { Stop("write", step, err); return; }
		Hooks.ui.progressSet(at, "waiting", "");
		Advance();
	});
}

// Measurement processing, opened as its card opens it: its replay mode is not
// built yet, so the closing report says to rerun the ticked results by hand
function OpenApp(step) {
	try {
		// OpenLink says why itself
		if (OpenLink(step.link) !== true) throw "it did not start";
		run.appOpened = true;
		Hooks.ui.progressSet(run.at, "done", "opened");
	} catch (e) {
		run.notices.push("Measurement processing could not be opened: " + e);
		Hooks.ui.progressSet(run.at, "skipped", "not opened");
	}
}

/* THE CHAIN STOPS: the progress file is kept, so pressing Repeat analysis
 * again continues from here; the repeat's marker and properties go, since
 * this is a normal stop and not a crash.
 */
function Stop(why, step, detail) {
	if (run === null) return;
	var label = (step !== null) ? step.label : "";
	var path = ProgressIn(run.rr);
	var text;
	if (why === "ended") text = label + " stopped before it finished, or could not go on to the next step.";
	else if (why === "closed") text = "The main menu was closed.";
	else if (why === "checkpoint") text = "The quality check question could not be shown." + (detail !== "" ? "\n\n" + detail : "");
	else if (why === "refused") text = label + " could not be started.";
	else if (why === "write") text = "Its progress could not be saved:\n" + path + "\n\n" + detail;
	else text = Str(detail);
	var k = (step !== null) ? StepIndex(step) : -1;
	if (k >= 0) Hooks.ui.progressSet(k, "stopped", "");
	ClearRepeatKey();
	RepeatMarkerClear();
	RepeatRunningClear();
	run = null;
	// "quiet": the operator stopped it themselves, so nothing is said
	if (why !== "quiet") Hooks.ui.message("The repeat stopped" + (label !== "" ? " at " + label : "") + ".\n\n" + text
		+ "\n\nThe finished steps are kept. Press Repeat analysis again to continue from where it stopped.", true);
	Hooks.ui.progressClose();
	Repaint();
}

/* THE END: the record written to Records/, the progress file gone, the
 * marker and properties gone, and the record shown.
 */
function Finish() {
	var r = run;
	// Said here and not at the start, which a resume does not go through
	if (r.mode === MODE_SEGMENT && HasMeasurements(r.root)) {
		r.notices.push("The measurements already here were made on the selections this segmentation replaced. Measure again to describe the new ones.");
	}
	var text = ReportText(r, NowStamp());
	var recPath = r.rr + DOC_REL + RECORD_REL;
	var err = WriteAtomic(recPath, text, false);
	var pf = new JFile(ProgressIn(r.rr));
	if (pf.exists()) pf["delete"]();
	ClearRepeatKey();
	RepeatMarkerClear();
	RepeatRunningClear();
	run = null;
	Hooks.ui.progressClose();
	Repaint();
	Hooks.ui.report(TITLE + " - " + FolderName(r.root), text + "\n"
		+ (err === "" ? "Saved in " + recPath : "The record could not be saved:\n" + recPath + "\n" + err) + "\n");
}

return {
	// the launcher's handle
	press: Press,
	resumeFrom: ResumeFrom,
	owns: Owns,
	active: Active,
	stepEnded: StepEnded,
	hooks: Hooks,
	// the parts, for a test
	findSettings: FindSettings,
	readAnalysis: ReadAnalysis,
	handSegmented: HandSegmented,
	handStep: HandStep,
	branchStartId: BranchStartId,
	sourceStill: SourceStill,
	configLines: ConfigLines,
	patchText: PatchText,
	seedConfig: SeedConfig,
	copyDocs: CopyDocs,
	rebuiltChoice: RebuiltChoice,
	markDarkFolder: MarkDarkFolder,
	hasResults: HasResults,
	checkable: Checkable,
	writeAtomic: WriteAtomic,
	keyValues: KeyValues,
	pNew: PNew, pParse: PParse, pText: PText, pGet: PGet, pSet: PSet, pDel: PDel, pHas: PHas,
	flatten: Flatten,
	unflatten: Unflatten,
	progressPath: ProgressPath,
	progressIn: ProgressIn,
	runDir: RunDir,
	measuresHere: MeasuresHere,
	waysOn: WaysOn,
	measuredAlready: MeasuredAlready,
	channelDifferences: ChannelDifferences,
	checkSpec: CheckSpec,
	runLabel: RunLabel,
	stepFolder: StepFolder,
	orderByMasks: OrderByMasks,
	readProgress: ReadProgress,
	resultsDir: ResultsDir,
	mpResults: MpResults,
	mpText: MpText,
	parseJson: ParseJson,
	parseJsonFallback: ParseJsonFallback,
	localFromUtc: LocalFromUtc,
	shownStamp: ShownStamp,
	clockOf: ClockOf,
	entryForRecord: EntryForRecord,
	routineSteps: RoutineSteps,
	chainEntries: ChainEntries,
	planSteps: PlanSteps,
	stepOnDisk: StepOnDisk,
	resumePlan: ResumePlan,
	resumeTidy: ResumeTidy,
	notBefore: NotBefore,
	selectionCounts: SelectionCounts,
	handEdits: HandEdits,
	startSpec: StartSpec,
	startBuild: StartBuild,
	partRoom: PartRoom,
	hasMeasurements: HasMeasurements,
	keepSpec: KeepSpec,
	startChain: StartChain,
	onStart: OnStart,
	ui: UI,
	progressWindow: Win,
	loadSheet: LoadSheet,
	state: function () { return run; }
};

})();
