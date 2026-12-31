//////////////////////////////////////////////////////////////////////////////
// FluoroMAP main menu - MANIFEST CHECK
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// Every `file` path in the manifest is hand-written, and a wrong one fails the
// way this repository calls silent: the launcher renders a full menu of buttons
// and one of them resolves to nothing. Nothing errors until an operator clicks
// it, which is the worst possible moment to find out.
//
// This asserts, for every entry:
//   - every `file` exists on disk
//   - every id is unique across the whole manifest
//   - every writesStage names a key that is in stageOrder
//   - every progressFile is in the folder DocFile() files it under, and is a
//     DocFile() name in the entry's own macro
//   - no entry has an empty label, blurb or detail - the launcher is the only
//     operator-facing surface, so blank text is a defect, not a cosmetic gap
//   - an ordered group's blurbs do not restate required / optional
//   - every group, every link but the footer one, and the manifest itself
//     carries a non-empty `info` / `experimentInfo` - what a home-screen
//     Info segment shows for a thing that is not a step
//   - the manifest carries a non-empty `experimentNextStep` - the message shown
//     once an experiment has been chosen
//   - every link carries exactly one of `url` (https) and `app` (a folder
//     build.R builds)
//   - `agent` has an id unique across the manifest and every text its screen
//     shows, and its message names {guide} and {fiji} once each and no other
//     token
//   - every `next` names an entry, a group or a link, and none is on an
//     external entry
//   - `straightOn` is true where it is set, on an entry whose `next` is a step
//   - no group carries `tabs` and no entry a `tab`: the launcher draws none
//   - in every group with dataTypes, every type names a selection folder and
//     a `none`, every entry names one measure and one type and no two the
//     same pair, no planned pair has a program, and every measure has a
//     program or a plan; a measure's id is unique across every group; each
//     group's grid and the pairs still to build are printed
//   - every `record` is unique and is the name its macro gives
//     WriteMeasurementEntry, and every entry whose macro writes an entry
//     carries one (Repeat analysis finds a routine by it)
//   - `repeat` has an id unique across the manifest, a label, a blurb and
//     info; its `start` is an entry of an ordered group, and its `app` a link
//     to an app
//
// RUN IT AFTER ANY EDIT TO THE MANIFEST, and after anything that moves, renames
// or renumbers a macro. Renumbering the folders is exactly the change that
// breaks every path at once.
//
// ---------------------------------------------------------------------------
// HOW TO RUN
//
// From this folder, with the JavaScript engine Fiji already ships. One line,
// and it needs no ImageJ session:
//
//   cd "0 Main menu"
//   "<Fiji.app>/java/win64/<jre>/bin/java" \
//       -cp "<Fiji.app>/jars/rhino-1.7.14.jar" \
//       org.mozilla.javascript.tools.shell.Main -f "Check manifest.js"
//
// Rhino is used rather than the engine that answers inside Fiji, on purpose:
// the manifest must parse on the OLDEST engine it could ever meet. A .js file can go
// to Nashorn on this build, and Nashorn was removed from
// the JDK in Java 15 - so the fallback is Rhino, and Rhino is the floor worth
// testing against. A manifest that only Nashorn accepts is a manifest with an
// expiry date on it.
//
// Exits non-zero on any problem, so it can be wired into a staging script.
//////////////////////////////////////////////////////////////////////////////

// Relative to this folder. Run from "0 Main menu/".
var ROOT = "..";

eval(readFile(ROOT + "/0 Main menu/FluoroMAP menu manifest.js"));

var m    = FLUOROMAP_MANIFEST;
var ids  = {};
var bad  = 0;
var n    = 0;
var records = {};
var measureGroup = {};     // a measure's id: the group it is in
var cardCount = { screens: 0, all: 0, run: 0, planned: 0, not: 0 };   // the measure cards, every type

function ok(condition, message) {
	if (!condition) { print("  FAIL: " + message); bad++; }
}

ok(m.schema === 1, "manifest schema is not 1 - the launcher expects 1");
ok(m.stageOrder && m.stageOrder.length > 0, "stageOrder is missing or empty");

// The home screen's logo. A missing one costs only the logo, so this is a
// warning in effect - but it is the sort of file a staging script forgets to
// ship, and nothing else would ever mention it.
if (m.logo) {
	var logoFile = new java.io.File(ROOT + "/" + m.logo);
	ok(logoFile.exists(), "logo is missing (the home screen will render without it): " + m.logo);
	print("LOGO   " + (logoFile.exists() ? "ok " : "?? ") + m.logo
	      + "   -> must be on the staging ship list");
}
ok(!m.tagline || m.tagline.length > 0, "tagline is present but empty");
ok(m.experimentInfo && m.experimentInfo.length > 0,
   "experimentInfo is missing or empty - it is what the home screen's " +
   "experiment Info button shows");
/* The folder structure drawn over it. The launcher draws the lines from the
 * levels, so a row two levels under the one before it would hang from nothing.
 */
var map = m.experimentMap;
ok(map && map.title && map.warning && map.rows && map.rows.length > 0,
   "experimentMap has no title, warning or rows - the experiment's Info would not show the file structure");
if (map && map.rows) {
	for (var mr = 0; mr < map.rows.length; mr++) {
		var R = map.rows[mr];
		var over = mr === 0 ? null : map.rows[mr - 1];
		ok(R.label && (R.kind === "folder" || R.kind === "image"),
		   "experimentMap row " + mr + " has no label, or a kind that is not folder or image: " + R.kind);
		ok(over === null ? R.level === 0 : R.level >= 1 && R.level <= over.level + 1,
		   "experimentMap row " + mr + " (" + R.label + ") is at level " + R.level + ", under nothing");
		ok(over === null || R.level <= over.level || over.kind === "folder",
		   "experimentMap row " + mr + " (" + R.label + ") is inside an image");
	}
}
/* The message raised once an experiment folder is chosen. The launcher guards
 * on it, so an empty one costs the message silently - which is exactly the
 * class of defect this file exists to make loud.
 */
ok(m.experimentNextStep && m.experimentNextStep.length > 0,
   "experimentNextStep is missing or empty - nothing would be shown after an " +
   "experiment is chosen, and the chooser would just close");

// Membership set, so an unknown stage key is caught by name rather than by the
// launcher silently annotating nothing and looking like an empty experiment.
var stages = {};
for (var s = 0; s < m.stageOrder.length; s++) stages[m.stageOrder[s]] = true;

for (var g = 0; g < m.groups.length; g++) {
	var G = m.groups[g];
	print("GROUP " + G.label
	      + "  (branch=" + G.branch
	      + ", ordered=" + G.ordered
	      + ", " + G.entries.length + " entries)");

	ok(!ids[G.id], "duplicate group id: " + G.id);
	ids[G.id] = true;
	ok(G.info && G.info.length > 0,
	   "group " + G.id + " has no info (shown on the home screen's Info button)");

	// What its choices run on, and the buttons at the foot of its screen
	if (G.installs) {
		var I = G.installs;
		var helperFile = ROOT + "/Shared scripts/" + I.helper.file;
		ok(new java.io.File(helperFile).exists(), "group " + G.id + "'s installs names no helper file: " + I.helper.file);
		ok(("" + readFile(helperFile)).indexOf("class " + I.helper.cls + " ") >= 0,
		   "group " + G.id + "'s installs names a class its helper does not hold: " + I.helper.cls);
		ok(!!I.helper.prop && !!I.unread, "group " + G.id + "'s installs has no property or no unread");
		var answers = ["gpu", "cpu", "undecided", "none"];
		for (var a = 0; a < answers.length; a++)
			ok(!!I.says[answers[a]], "group " + G.id + "'s installs has no words for " + answers[a]);
		for (var t = 0; t < I.tools.length; t++) {
			var T = I.tools[t];
			ok(!!T.id && !!T.label && !!T.command && !!T.says && T.ask && T.ask.length > 0,
			   "group " + G.id + "'s tool " + (t + 1) + " has no id, label, command, says or question");
			ok(!ids[T.id], "duplicate tool id: " + T.id);
			ids[T.id] = true;
		}
	}

	for (var e = 0; e < G.entries.length; e++) {
		var E = G.entries[e];
		n++;

		ok(!ids[E.id], "duplicate entry id: " + E.id);
		ids[E.id] = true;

		// An "external" entry runs a separate application, so it has no macro of
		// its own - it has a project file and a program instead.
		var external = (E.kind === "external");
		var target   = external ? E.projectFile : E.file;
		var f = new java.io.File(ROOT + "/" + target);
		ok(!!target, "entry has neither file nor projectFile: " + E.id);
		ok(f.exists(), "missing " + (external ? "project" : "macro")
		               + " for '" + E.id + "': " + target);

		if (external) {
			ok(!!E.program && !!E.program.name, "external entry without program.name: " + E.id);
			ok(!!E.program && E.program.candidates && E.program.candidates.length > 0,
			   "external entry with no program candidates: " + E.id);
			ok(!!E.program && !!E.program.args, "external entry with no args: " + E.id);
		}

		ok(E.label && E.blurb && E.detail && E.detail.length > 0,
		   "empty label, blurb or detail on " + E.id);

		/* The line and the Optional tag say whether a step is required: a blurb
		 * that still opens with "Required:" says it twice, in two places that can
		 * disagree. Ordered groups only - in the measurement group "Required:"
		 * on the CellProfiler export means "run this first".
		 */
		if (G.ordered === true) {
			ok(!/^(Required|Conditional|Optional)\s*:/.test("" + E.blurb),
			   "blurb restates required/optional on " + E.id);
		}

		if (E.writesStage) ok(stages[E.writesStage],
		                      "unknown writesStage on " + E.id + ": " + E.writesStage);

		/* A wrong progressFile is the silent kind: the in-progress mark simply
		 * never shows. So it must sit in the folder DocFile() files that suffix
		 * under, and be a DocFile() name in the entry's own macro.
		 */
		if (E.progressFile) {
			var pf = "" + E.progressFile;
			var pfSlash = pf.indexOf("/");
			var pfDir = pf.substring(0, pfSlash + 1);
			var pfName = pf.substring(pfSlash + 1);
			var wantDir = "?";
			if (/progress\.txt$/.test(pfName)) wantDir = "Staging/";
			if (/ledger\.txt$/.test(pfName)) wantDir = "Manifests/";
			ok(pfDir === wantDir, "progressFile on " + E.id + " is under '" + pfDir
			   + "', but DocFile files it under '" + wantDir + "'");
			ok(!!E.writesStage, "progressFile on an entry with no writesStage: " + E.id);
			//A ledger is never deleted, so it would read as in progress forever
			ok(!/ledger\.txt$/.test(pfName), "a ledger is never deleted, so it cannot be " + E.id + "'s progressFile");
			if (f.exists() && !external) {
				var pfSrc = "" + readFile(ROOT + "/" + target);
				ok(pfSrc.indexOf("DocFile(\"" + pfName + "\")") >= 0,
				   "progressFile on " + E.id + " is not a DocFile() name in its macro: " + pfName);
			}
		}

		/* A routine's record name is how Repeat analysis finds it again from a
		 * finished analysis's Measurement settings.txt. One that is not the
		 * name its macro writes is the silent kind: the repeat says the menu
		 * does not run that measurement, and leaves it out. An entry whose
		 * macro writes an entry and carries no record is left out the same way.
		 */
		if (f.exists() && !external) {
			var rSrc = "" + readFile(ROOT + "/" + target);
			var writesEntry = rSrc.indexOf("WriteMeasurementEntry(\"") >= 0;
			ok(!writesEntry || typeof E.record !== "undefined",
			   "entry " + E.id + " writes a Measurement record entry but carries no record");
			if (typeof E.record !== "undefined") {
				ok(rSrc.indexOf("WriteMeasurementEntry(\"" + E.record + "\"") >= 0,
				   "record on " + E.id + " is not the name its macro gives WriteMeasurementEntry: " + E.record);
			}
			/* A measurement's `result` is its own folder, `_Measurement - ` and the
			 * MeasureName its macro declares: Repeat analysis finds the routine that
			 * saves a mask's folder by it (StepSaves). A routine whose record is a
			 * prefix names its folder at run time, one per structure or per channel,
			 * and is held to naming that part in its result, <structure name> or
			 * <channel>. Nor is a staged entry, whose result is what its
			 * done mark reads (the CellProfiler exports' image folders, HasRun)
			 */
			var mDecl = /\nvar MeasureName = "([^"]*)";/.exec(rSrc);
			var recPrefix = typeof E.record === "string" && E.record.length > 3 && E.record.substring(E.record.length - 3) === " - ";
			if (E.measure && mDecl !== null && !recPrefix && E.staged !== true) {
				ok(("" + E.result) === "_Measurement - " + mDecl[1] + "/",
				   "result on " + E.id + " is not its macro's folder, _Measurement - " + mDecl[1] + "/: " + E.result);
			}
			if (E.measure && recPrefix && E.staged !== true) {
				ok(/^_Measurement - [^<>]*<[a-z ]+>[^<>]*\/$/.test("" + E.result),
				   "result on " + E.id + " does not name the part its record ends in: " + E.result);
			}
		}
		if (typeof E.record !== "undefined") {
			ok(typeof E.record === "string" && E.record !== "", "empty record on " + E.id);
			ok(!records.hasOwnProperty(E.record), "record " + E.record + " on both " + records[E.record] + " and " + E.id);
			records[E.record] = E.id;
		}

		print("   " + (f.exists() ? "ok " : "?? ")
		      + (E.measure ? "<" + E.measure + ":" + E.data + "> " : "")
		      + (E.section ? "[" + E.section + "] " : "")
		      + E.label
		      + (external ? "   [external]" : "")
		      + (E.writesStage ? " -> " + E.writesStage : "")
		      + (E.result ? "  => " + E.result : "")
		      + (E.progressFile ? "  ~ " + E.progressFile : ""));
	}

	// The launcher starts a new heading when the section CHANGES, so entries
	// sharing a section must be contiguous. Split them and you get the same
	// heading twice - which renders without error and looks like a mistake
	// nobody made on purpose.
	var seenSections = {};
	var runSection = null;
	for (var s2 = 0; s2 < G.entries.length; s2++) {
		var sec = G.entries[s2].section ? G.entries[s2].section : null;
		if (sec === runSection) continue;
		ok(sec === null || !seenSections[sec],
		   "section '" + sec + "' is split into non-adjacent runs in group " + G.id);
		if (sec !== null) seenSections[sec] = true;
		runSection = sec;
	}

	// A sectionNotes key that matches no live section renders NOTHING, and says
	// nothing about having done so - the launcher looks the note up by name and
	// a miss is undefined. Rename a section and forget its key, and the warning
	// that used to sit under that heading quietly leaves the screen. Nothing
	// else in the pipeline would notice.
	if (G.sectionNotes) {
		for (var sn in G.sectionNotes) {
			if (!G.sectionNotes.hasOwnProperty(sn)) continue;
			ok(!!seenSections[sn],
			   "sectionNotes key '" + sn + "' matches no section in group "
			   + G.id + " - the note will not render");
		}
	}
	// The same silent miss for sectionNeeds: a renamed section loses its tag
	if (G.sectionNeeds) {
		for (var sd in G.sectionNeeds) {
			if (!G.sectionNeeds.hasOwnProperty(sd)) continue;
			ok(!!seenSections[sd],
			   "sectionNeeds key '" + sd + "' matches no section in group "
			   + G.id + " - the tag will not render");
		}
	}

	// The launcher draws no tabs, so a `tabs` or a `tab` left in the menu file
	// would be read by nothing, without a word
	ok(typeof G.tabs === "undefined", "tabs in group " + G.id + " - the launcher draws no tabs");
	for (var e4 = 0; e4 < G.entries.length; e4++) {
		ok(typeof G.entries[e4].tab === "undefined",
		   "tab on entry " + G.entries[e4].id + " of group " + G.id + " - the launcher draws no tabs");
	}

	/* A group with dataTypes draws its measures, a card each on every type, and
	 * a card runs the entry whose measure and data name it and the type. An
	 * entry naming no measure or no type is on no card at all, two entries for
	 * one pair leave one of them unreachable, and a planned pair that has a
	 * program reads "Not built yet" nowhere and says the wrong thing here. All
	 * render without a word. The grid is printed, and every planned pair as
	 * the programs still to build. Measure ids are unique across the groups:
	 * a greyed card's Info is named for its measure (MeasureInfo), and one id
	 * on two screens would be one measure drawn twice.
	 */
	if (G.dataTypes) {
		cardCount.screens++;
		ok(G.ordered !== true, "dataTypes on ordered group " + G.id + " - only an unordered group draws them");
		ok(G.dataTypes.length > 0, "dataTypes is present but empty in group " + G.id);
		var dtLabel = {};
		for (var d = 0; d < G.dataTypes.length; d++) {
			var DT = G.dataTypes[d];
			ok(!!DT.id && !!DT.label, "data type without id or label in group " + G.id);
			ok(!dtLabel.hasOwnProperty(DT.id), "duplicate data type id in group " + G.id + ": " + DT.id);
			dtLabel[DT.id] = DT.label;
			ok(DT.folders && DT.folders.length > 0, "data type " + DT.id + " names no selection folder - it is never available");
			ok(!!DT.none, "data type " + DT.id + " has no `none` - a press on it greyed would say nothing");
		}
		ok(G.measures && G.measures.length > 0, "group " + G.id + " has dataTypes but no measures - no card would be drawn");
		var msById = {};
		var msSections = {};
		var msRun = null;
		for (var mi = 0; G.measures && mi < G.measures.length; mi++) {
			var MS = G.measures[mi];
			ok(!!MS.id && !!MS.label && !!MS.blurb, "measure without id, label or blurb in group " + G.id);
			ok(!msById.hasOwnProperty(MS.id), "duplicate measure id in group " + G.id + ": " + MS.id);
			ok(!measureGroup.hasOwnProperty(MS.id) || measureGroup[MS.id] === G.id,
			   "measure id " + MS.id + " in both group " + measureGroup[MS.id] + " and group " + G.id);
			if (!measureGroup.hasOwnProperty(MS.id)) measureGroup[MS.id] = G.id;
			msById[MS.id] = MS;
			ok(typeof MS.needs === "undefined" || (typeof MS.needs === "string" && MS.needs !== ""),
			   "measure " + MS.id + " has an empty needs - the tag would be blank");
			ok(typeof MS.detail === "undefined" || (MS.detail instanceof Array && MS.detail.length > 0),
			   "measure " + MS.id + " has a detail that is not a list of lines");
			ok(MS.planned instanceof Array, "measure " + MS.id + " carries no planned list");
			for (var pi = 0; MS.planned && pi < MS.planned.length; pi++) {
				ok(dtLabel.hasOwnProperty(MS.planned[pi]), "measure " + MS.id + " plans a type that is not one: " + MS.planned[pi]);
			}
			var msSec = MS.section ? MS.section : null;
			if (msSec !== msRun) {
				ok(msSec === null || !msSections[msSec],
				   "section '" + msSec + "' is split into non-adjacent runs of measures in group " + G.id);
				if (msSec !== null) msSections[msSec] = true;
				msRun = msSec;
			}
		}
		var pairs = {};
		for (var e6 = 0; e6 < G.entries.length; e6++) {
			var DE = G.entries[e6];
			ok(msById.hasOwnProperty(DE.measure), "entry " + DE.id + " names no measure of group " + G.id + " (" + DE.measure + ") - it is on no card");
			ok(dtLabel.hasOwnProperty(DE.data), "entry " + DE.id + " names no data type of group " + G.id + " (" + DE.data + ") - it is on no card");
			ok(typeof DE.section === "undefined", "section on entry " + DE.id + " - its measure's is the one drawn");
			var pk = DE.measure + "|" + DE.data;
			ok(!pairs.hasOwnProperty(pk), "two programs for " + DE.measure + " on " + DE.data + ": " + pairs[pk] + " and " + DE.id);
			pairs[pk] = DE.id;
			var DM = msById[DE.measure];
			if (DM && DM.planned) {
				for (var pj = 0; pj < DM.planned.length; pj++) {
					ok(DM.planned[pj] !== DE.data, "measure " + DE.measure + " plans " + DE.data + ", which " + DE.id + " already runs");
				}
			}
		}
		var toBuild = [];
		for (var mk = 0; G.measures && mk < G.measures.length; mk++) {
			var GM = G.measures[mk];
			var cells = [];
			var any = false;
			for (var dk = 0; dk < G.dataTypes.length; dk++) {
				var tid = G.dataTypes[dk].id;
				var isPlanned = false;
				for (var pk2 = 0; GM.planned && pk2 < GM.planned.length; pk2++) if (GM.planned[pk2] === tid) isPlanned = true;
				cardCount.all++;
				if (pairs.hasOwnProperty(GM.id + "|" + tid)) { cells.push(tid + "=" + pairs[GM.id + "|" + tid]); any = true; cardCount.run++; }
				else if (isPlanned) { cells.push(tid + "=planned"); toBuild.push(GM.label + " on " + dtLabel[tid]); any = true; cardCount.planned++; }
				else { cells.push(tid + "=-"); cardCount.not++; }
			}
			ok(any, "measure " + GM.id + " has no program and none planned - a card greyed on every type");
			print("   measure " + GM.label + (GM.section ? " [" + GM.section + "]" : "") + ": " + cells.join(", "));
		}
		print("   still to build (" + toBuild.length + "): " + toBuild.join("; "));
	} else {
		ok(!G.measures, "measures in group " + G.id + ", which has no dataTypes - they are never drawn");
		for (var e7 = 0; e7 < G.entries.length; e7++) {
			ok(typeof G.entries[e7].measure === "undefined" && typeof G.entries[e7].data === "undefined",
			   "measure or data on entry " + G.entries[e7].id + " of group " + G.id + ", which has no dataTypes");
		}
	}
}

// Every screen's measure cards, on every type: the counts the guidelines'
// Known gaps give
print("MEASURE CARDS  " + cardCount.all + " on " + cardCount.screens + " screens: " + cardCount.run + " run a program, "
      + cardCount.planned + " not built yet, " + cardCount.not + " do not apply");

// The analysis apps. They run nothing, so a bad one fails differently from a bad
// macro path - the operator gets a browser pointed at nothing, or no browser at
// all - but it fails just as quietly.
//
// An `app` link must name a folder build.R builds (APP_SUBDIRS). That is checked
// against build.R's text, not against a built bundle: the bundle is gitignored
// build output, so a fresh clone has none, and its absence is only reported.
var BUILD_R = ROOT + "/3 Shiny apps/Exporting/build.R";
var buildSrc = "" + readFile(BUILD_R);
var APPS_DIR = ROOT + "/3 Shiny apps/Exporting/build/apps/";
var footers = 0;
print("LINKS  (" + m.links.length + ")");
for (var L = 0; L < m.links.length; L++) {
	var K = m.links[L];
	ok(!ids[K.id], "duplicate link id: " + K.id);
	ids[K.id] = true;
	ok(!!K.label && !!K.blurb, "link missing label or blurb: " + K.id);
	// A footer link has no Info button, so it needs no info
	ok(K.footer || (K.info && K.info.length > 0),
	   "link " + K.id + " has no info (shown on the home screen's Info button)");
	if (K.footer) footers++;
	ok(!!K.url !== !!K.app, "link " + K.id + " needs exactly one of url and app");
	if (K.app) {
		ok(/^[a-z0-9-]+$/.test("" + K.app),
		   "link app is not a plain folder name: " + K.id + " -> " + K.app);
		ok(buildSrc.indexOf("= \"" + K.app + "\"") >= 0,
		   "link app is not one of APP_SUBDIRS in build.R: " + K.id + " -> " + K.app);
		var built = new java.io.File(APPS_DIR + K.app + "/index.html").exists();
		print("   ok " + K.label + "   => app " + K.app
		      + (built ? "" : "   (not built in this checkout)"));
	} else {
		ok(/^https:\/\/.+/.test("" + K.url),
		   "link url is not https: " + K.id + " -> " + K.url);
		print("   ok " + K.label + "   => " + K.url);
	}
}

// The launcher puts the first footer link in the footer and draws no other
// link anywhere, so a second one would vanish without a word
ok(footers <= 1, footers + " footer links - only the first is shown");

/* The agent button's screen. A token the launcher does not fill, or one it
 * fills once and the message holds twice, reaches the agent as "{guide}" and
 * nothing here errors.
 */
print("AGENT");
ok(!!m.agent, "no agent - the footer's agent button has no text");
if (m.agent) {
	var AG = m.agent;
	ok(!!AG.id && !ids[AG.id], "agent has no id, or another's: " + AG.id);
	ids[AG.id] = true;
	ok(!!AG.label && !!AG.title && !!AG.copy && !!AG.copied && !!AG.notCopied, "agent is missing a text");
	ok(AG.notes && AG.notes.length > 0, "agent has no notes");
	var agText = AG.message ? AG.message.join("\n") : "";
	ok(agText.split("{guide}").length === 2, "agent.message does not name {guide} exactly once");
	ok(agText.split("{fiji}").length === 2, "agent.message does not name {fiji} exactly once");
	ok(agText.replace("{guide}", "").replace("{fiji}", "").search(/[{}]/) < 0,
	   "agent.message holds a token the launcher does not fill");
	print("   ok " + AG.label + (new java.io.File(ROOT + "/Agent skill/fluoromap/SKILL.md").exists()
	      ? "" : "   (no agent skill in this checkout, so no button)"));
}

/* Repeat analysis: the home screen's last card, and where its chain starts.
 * A `start` that names no step leaves a repeat with no programs to run, and
 * an `app` that names no app link opens nothing at its end - both silently.
 */
print("REPEAT");
ok(!!m.repeat, "no repeat - the Repeat analysis card would not be drawn");
if (m.repeat) {
	var RP = m.repeat;
	ok(!!RP.id, "repeat has no id");
	ok(!ids[RP.id], "duplicate id: repeat " + RP.id);
	ids[RP.id] = true;
	ok(!!RP.label && !!RP.blurb, "repeat missing label or blurb");
	ok(RP.info && RP.info.length > 0, "repeat has no info (shown on its card's Info button)");
	var rpStart = FindEntry("" + RP.start);
	var rpOrdered = false;
	for (var g4 = 0; g4 < m.groups.length; g4++) {
		for (var e5 = 0; e5 < m.groups[g4].entries.length; e5++) {
			if (m.groups[g4].entries[e5] === rpStart && m.groups[g4].ordered === true) rpOrdered = true;
		}
	}
	ok(rpStart !== null && rpOrdered, "repeat.start is not an entry of an ordered group: " + RP.start);
	var rpApp = null;
	for (var L2 = 0; L2 < m.links.length; L2++) {
		if (m.links[L2].id === RP.app) rpApp = m.links[L2];
	}
	ok(rpApp !== null && !!rpApp.app, "repeat.app is not a link to an app: " + RP.app);
	var rpChain = [];
	for (var rpE = rpStart, rpN = 0; rpE !== null && rpN < 32; rpN++) {
		rpChain.push(rpE.label);
		rpE = rpE.next ? FindEntry(rpE.next) : null;
	}
	print("   " + RP.label + ": " + rpChain.join(" -> ") + " -> each routine by record -> "
	      + (rpApp !== null ? rpApp.label : "??"));
	var rNames = [];
	for (var rn in records) { if (records.hasOwnProperty(rn)) rNames.push(rn); }
	print("   records: " + rNames.length + " (" + rNames.join(", ") + ")");
}

/* Every `next` names an entry, a group or a link. One that names nothing is the
 * silent kind: the launcher hands over no next step, and the program's
 * end-of-run window simply has no Proceed button. Checked here, after the
 * links, because their ids are collected last. An external entry's program is
 * not a macro and opens no end-of-run window, so a `next` on one is dead.
 */
print("NEXT");
function FindEntry(id) {
	for (var g3 = 0; g3 < m.groups.length; g3++) {
		for (var e3 = 0; e3 < m.groups[g3].entries.length; e3++) {
			if (m.groups[g3].entries[e3].id === id) return m.groups[g3].entries[e3];
		}
	}
	return null;
}
for (var g2 = 0; g2 < m.groups.length; g2++) {
	for (var e2 = 0; e2 < m.groups[g2].entries.length; e2++) {
		var N = m.groups[g2].entries[e2];
		/* straightOn goes on with no window, and only a step's first window
		 * shows what the program said: on a group or a link it would be lost
		 */
		if (typeof N.straightOn !== "undefined") {
			ok(N.straightOn === true, "straightOn on " + N.id + " is not true");
			ok(typeof N.next !== "undefined" && FindEntry(N.next) !== null,
			   "straightOn on " + N.id + " without a next that is a step");
		}
		if (typeof N.next === "undefined") continue;
		ok(!!ids[N.next], "next on " + N.id + " names nothing: " + N.next);
		ok(N.next !== N.id, "next on " + N.id + " names itself");
		ok(N.kind !== "external", "next on an external entry, which has no end-of-run window: " + N.id);
		print("   " + N.id + " -> " + N.next);
	}
}

print("");
print(n + " entries and " + m.links.length + " links checked, " + bad + " problems");
if (bad > 0) quit(1);
