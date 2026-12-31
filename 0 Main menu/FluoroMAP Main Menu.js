//////////////////////////////////////////////////////////////////////////////
// FluoroMAP - MAIN MENU
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// The single entry point to the pipeline: the shipped update site puts only
// this file in the menu bar, so this window is the only route in.
//
// It renders "FluoroMAP menu manifest.js" and knows nothing about what the
// entries mean. Every edit to what the operator sees is an edit to that file.
//
// READS FluoroMAP Config.txt (ImageJ's preferences folder, ConfigPath) for the
// experiment root, and _FluoroMAP Documentation/FluoroMAP stage counts.txt in
// the experiment's _FluoroMAP Results (ResultsRoot) for progress marks, with
// each tracked entry's progressFile beside it for the in-progress mark.
//
// **IT ANNOTATES. IT DOES NOT GATE.** Nothing here refuses to run because a
// previous stage is missing. Every macro checks its own inputs; a second gate
// here would be a second authority on pipeline order and the two would drift.
//
// ONE MACRO AT A TIME, guarded on the busy flag rather than the button, because
// ImageJ state is process-wide - ROI Manager, Results, batch mode, current
// image - so two stages at once would corrupt each other rather than erroring.
//
// EVERY MACRO RUNS ON ITS OWN THREAD. IJ.runMacroFile is synchronous on the
// CALLING thread; from a button callback it would own the EDT for the whole
// stage and deadlock any dialog the macro opens. Also, a
// child's exit() returns control here without killing this window and does not
// leak batch mode. See IJM Book of Laws.md, "Running a macro from a script host".
//
// WRITTEN TO THE INTERSECTION OF RHINO AND NASHORN. No let, no const, no arrow
// functions, no trailing commas, Packages.* rather than importClass - a .js file can be
// dispatched to Nashorn on a build that also bundles Rhino.
//
// > **NEVER READ A CONSTANT OFF A CLASS THAT ONLY INHERITS IT.**
// > `JFrame.DISPOSE_ON_CLOSE` is declared on the WindowConstants INTERFACE.
// > Rhino resolves it to 2; **Nashorn returns `undefined`**, which reaches
// > setDefaultCloseOperation as 0 - DO_NOTHING_ON_CLOSE - and the close button
// > silently stops working. It compiles clean on both. Name the declaring type.
//
// Set ROOT_OVERRIDE below to the repository root (trailing slash) to run from
// the Script Editor. Leave it "" for the installed layout.
//////////////////////////////////////////////////////////////////////////////

var ROOT_OVERRIDE = "";

var IJ       = Packages.ij.IJ;
var JFile    = Packages.java.io.File;
var JThread  = Packages.java.lang.Thread;
var JRunly   = Packages.java.lang.Runnable;
var JProcess = Packages.java.lang.ProcessBuilder;
var JArrayList = Packages.java.util.ArrayList;
var JReader  = Packages.java.io.BufferedReader;
var JStreamR = Packages.java.io.InputStreamReader;
var Swing    = Packages.javax.swing;
var Awt      = Packages.java.awt;
var JClass   = Packages.java.lang.Class;
var SwingU   = Swing.SwingUtilities;

var MANIFEST_REL  = "0 Main menu/FluoroMAP menu manifest.js";

// The Info button's icon - chrome the launcher draws, so it lives here rather
// than in the manifest. Reached through AssetPath, like the manifest's logo.
var INFO_ICON_REL = "0 Main menu/Info icon.png";

// Where an installation keeps the two images, under their own file names: the
// Updater carries no .png under plugins/, so ship.sh puts them here instead of
// in the mirrored tree. See AssetPath().
var IMAGES_INSTALLED_REL = "images/FluoroMAP/";

// Where an installation keeps a manifest entry's projectFile (the CellProfiler
// pipeline), under its own file name: the Updater carries no .cpproj under
// plugins/. Chosen by layout, as the apps' bundle is. See ProjectPath().
var PROJECTS_INSTALLED_REL = "lib/FluoroMAP/";

// Under the results root, where DocFile() in the segmentation block files the
// stage counts and the progress files (DocPath). Hand-written here and there:
// move one, move the other.
var DOC_REL = "_FluoroMAP Documentation/";

// Under the results root, where Setup's options sheet writes the dark reference
// it measures (DarkChooseAndMeasure) and where Setup and both Image processing
// macros read it (DocPath + "Dark reference/"); here only KeepMeasuredDarkFolder
// reads it. Hand-written here and there: move one, move the others.
var DARK_REFERENCE_REL = DOC_REL + "Dark reference/";

// The analysis apps: the server that hands them to a browser, and the bundle it
// serves. The bundle is BUILD OUTPUT, so where it is depends on which layout
// FindRoot found, never on which candidate happens to exist - a stale build
// left in a checkout must not shadow the installed apps, or the other way round.
// See AppUrl().
var APP_SERVER_REL     = "0 Main menu/App server.js";
var APPS_CHECKOUT_REL  = "3 Shiny apps/Exporting/build/apps/";
var APPS_INSTALLED_REL = "lib/FluoroMAP/Apps/";
// The one app given a save token (AppUrl), by its manifest `app` id.
var SAVING_APP         = "measurement-processing";

// The agent skill's guide, which the footer's agent button points an AI agent
// at. By layout, as the apps' bundle is. See AgentGuide().
var AGENT_GUIDE_CHECKOUT_REL  = "Agent skill/fluoromap/SKILL.md";
var AGENT_GUIDE_INSTALLED_REL = "lib/FluoroMAP/agent skill/fluoromap/SKILL.md";

// Repeat analysis: its flow and windows, evaluated when the button is pressed
// or its crash marker is found (RepeatModule), as App server.js is when an app
// is opened, so a fault in it costs that button and nothing else.
var REPEAT_REL         = "0 Main menu/Repeat analysis.js";

// Widgets and state reached from more than one function. Declared here because a
// function that assigns to an undeclared enclosing name creates a global in some
// engines and throws in others - neither is what you want to find out at runtime.
var frame, contentPanel, scrollPane, backButton, runLabel, barDock;
var agentSlot = null;       // the footer's agent button and its gap, where the skill is installed
var MENU_FRAME_NAME = "FluoroMAP main menu";   // AnotherMenuOpen
var JAVA_NEEDED = 21;       // the Java the helpers' jar is built for; ship.sh compares the two
var ROOT       = "";
var FROM_CHECKOUT = false;  // set by FindRoot: ROOT is a repository, not an install
var manifest   = null;
var config     = {};
var stageCount = {};
var recordedBranch = "";
var busy       = false;
var navStack   = [];
var repeatModule = null;    // Repeat analysis.js's handle, once evaluated (RepeatModule)

Main();

// ===========================================================================
// startup
// ===========================================================================

function Main() {
	var java = JavaVersion();
	if (java > 0 && java < JAVA_NEEDED) {
		Fatal("FluoroMAP needs Java " + JAVA_NEEDED + " or newer, and this Fiji runs Java " + java + "."
		      + "\n\nTo use FluoroMAP, download Fiji Latest from fiji.sc and install FluoroMAP in it."
		      + "\nFiji Stable will not work, because it still runs Java 8.");
		return;
	}

	ROOT = FindRoot();
	if (ROOT === null) return;          // FindRoot already explained itself

	var src = ReadFile(ROOT + MANIFEST_REL);
	if (src === null) {
		Fatal("The menu file could not be read:\n\n" + ROOT + MANIFEST_REL);
		return;
	}
	// eval, not the host's load(): eval is core JavaScript, load() is a property
	// of whichever engine answered, and which one that is is not fixed.
	eval(src);
	manifest = FLUOROMAP_MANIFEST;

	ReadState();

	/* THE WINDOW IS BUILT ON THE EDT, NOT ON THIS THREAD. Measured: what
	 * runs this file: SciJava-<id>-Thread-N, with isEventDispatchThread() false.
	 * Swing components may only be touched from the EDT, and once the resize
	 * listener gave the EDT its own reason to call Render(), two threads
	 * interleaving removeAll() and add() on the same panel drew every component
	 * in the window twice.
	 */
	SwingU.invokeLater(new JRunly({
		run: function () {
			BuildWindow();
			/* Before OfferResume, so a resumed run starts on a quiet screen.
			 * On the EDT because it hides a Swing window. */
			ConsoleSilence();
			Navigate({ kind: "home" });
			/* LAST, and on the EDT with the window already up.
			 *
			 * It can raise a modal dialog and can start a program, so it must not
			 * run before there is a parent to own the dialog or a menu to come back
			 * to. Called from here rather than from Main() for the same reason
			 * BuildWindow is: this is the EDT, and Main() is not.
			 */
			OfferResume();
		}
	}));
}

/* TRACKING IS OPT-IN: every entry of an ordered group, plus anything an
 * unordered group flags `staged`. The measurement routines are UNTRACKED. What
 * a tracked entry shows is MarkKind's, drawn by PaintMark.
 *
 * THE BRANCH TEST IS THE POINT OF IsTracked. The stage-counts file has no
 * branch tag and both ROI groups read it, so without this the branch you did
 * NOT use would show the other one's work as its own. Two exceptions: an
 * entry flagged `shared` (Setup, the same for both branches) is tracked in
 * both groups, and before any Image processing has started a run (no
 * manifest names a branch: Branch()) both groups are tracked, since no branch
 * has work yet.
 */
function IsTracked(group, entry) {
	var b = Branch();
	if (group.branch !== null && b !== "" && group.branch !== b && entry.shared !== true) return false;
	return group.ordered === true || entry.staged === true;
}

/* The Java this Fiji runs, as one number: 8 for "1.8", 21 for "21". 0 when it
 * cannot be read, which Main lets through.
 *
 * Main asks before anything else. The compiled helpers load only on the Java
 * they were built for or a newer one, and a macro cannot tell that failure from
 * a missing jar, so it would tell the operator to update FluoroMAP instead.
 */
function JavaVersion() {
	var v = "" + Packages.java.lang.System.getProperty("java.specification.version");
	var n = parseInt(v.indexOf("1.") === 0 ? v.substring(2) : v, 10);
	return isNaN(n) ? 0 : n;
}

// Tries the override first, then the installed layout. Never guesses silently:
// if neither holds the manifest it names both paths, because a launcher that
// fails quietly leaves an operator with no route in and nothing to report.
//
// The installed layout is plugins/FluoroMAP/, where ship.sh stages the tree and
// the update site installs it: plugins/ is the one directory whose Updater
// filter carries .ijm, .js and .txt together, and the compiled helpers' jar
// must sit one level under it to be on Fiji's class path.
function FindRoot() {
	var tried = [];
	if (ROOT_OVERRIDE !== "") tried.push(EnsureSlash("" + ROOT_OVERRIDE));
	tried.push(EnsureSlash("" + IJ.getDirectory("imagej")) + "plugins/FluoroMAP/");

	for (var i = 0; i < tried.length; i++) {
		if (new JFile(tried[i] + MANIFEST_REL).exists()) {
			FROM_CHECKOUT = (i === 0 && ROOT_OVERRIDE !== "");
			return tried[i];
		}
	}
	Fatal("FluoroMAP could not find its menu file.\n\nLooked in:\n  "
	      + tried.join("\n  ")
	      + "\n\nTo run it from the repository, set ROOT_OVERRIDE at the top of"
	      + "\nFluoroMAP Main Menu.js to the repository folder.");
	return null;
}

/* THE TWO IMAGES, AND NOTHING ELSE: the Info icon and the manifest's logo. A
 * repository has each in its tree; an installation has it under
 * images/FluoroMAP/ by its file name. Repository first, then the installation.
 *
 * NOTHING ELSE MAY USE IT. A macro or script reached through a fallback lets a
 * stale copy shadow the installed one without anyone being told; a missing image
 * costs a drawn icon or no logo, and the caller already handles both.
 */
function AssetPath(rel) {
	if (new JFile(ROOT + rel).exists()) return ROOT + rel;
	return EnsureSlash("" + IJ.getDirectory("imagej")) + IMAGES_INSTALLED_REL + FileNameOf(rel);
}

/* A manifest entry's projectFile, by the layout FindRoot found - never by which
 * candidate exists, as for the apps' bundle: the repository's copy in a
 * repository, lib/FluoroMAP/<its file name> in an installation.
 */
function ProjectPath(rel) {
	if (FROM_CHECKOUT) return ROOT + rel;
	return EnsureSlash("" + IJ.getDirectory("imagej")) + PROJECTS_INSTALLED_REL + FileNameOf(rel);
}

function FileNameOf(rel) {
	var s = "" + rel;
	return s.substring(s.lastIndexOf("/") + 1);
}

// ===========================================================================
// state
// ===========================================================================

function ReadState() {
	config     = ParseKeyValues(ReadFile(ConfigPath()));
	stageCount = {};
	recordedBranch = "";

	var root = ExperimentRoot();
	if (root === "") return;
	// Where DocFile() in the segmentation block files it
	stageCount = ParseKeyValues(ReadFile(
		ResultsRoot(root) + DOC_REL + "FluoroMAP stage counts.txt"));
	recordedBranch = RecordedBranch(root);
}

function ExperimentRoot() {
	if (!config.FilePath) return "";
	return EnsureSlash(config.FilePath);
}

/* THE RESULTS FOLDER'S NAME for the experiment folder root, the macros'
 * ResultsFolderName: "_FluoroMAP Results - " and the experiment folder's own
 * name, without the characters a Windows folder name cannot hold, or
 * "_FluoroMAP Results" alone when nothing is left. Move one, move the other:
 * a name-table test in verify.sh runs both.
 */
function ResultsFolderName(root) {
	var name = "" + root;
	if (name.charAt(name.length - 1) === "/") name = name.substring(0, name.length - 1);
	if (name.charAt(name.length - 1) === "\\") name = name.substring(0, name.length - 1);
	name = name.substring(Math.max(name.lastIndexOf("/"), name.lastIndexOf("\\")) + 1);
	name = name.replace(/[\/\\:*?"<>|]/g, "");
	return name === "" ? "_FluoroMAP Results" : "_FluoroMAP Results - " + name;
}

/* WHERE SEGMENTATION'S DOCUMENTS ARE: the results folder in the folder chosen,
 * named for it (ResultsFolderName), when it holds one, the folder chosen
 * otherwise, so a _FluoroMAP Results folder someone shared, chosen as the
 * experiment, shows its own marks. Every segmentation stage makes the folder
 * as it starts, so its stage counts, progress files, branch and dark record
 * are there from the first stage on. Worked out on every read and never
 * stored: segmentation makes the folder after the experiment is chosen.
 */
function ResultsRoot(root) {
	var res = root + ResultsFolderName(root) + "/";
	if (new JFile(res).isDirectory()) return res;
	return root;
}

/* WHERE THE MEASUREMENTS ARE, the measurement block's rule
 * (ResolveResultsPath): the results folder (ResultsFolderName) once
 * segmentation has saved into it - a Segmentation record at its top, or a
 * condition folder holding one of SELECTION_FOLDERS - the folder chosen
 * otherwise. So an experiment segmented before results folders existed, which
 * a stage has since given an empty one, still shows the results its routines
 * write beside its condition folders. Move one, move the other: verify.sh's
 * results_folder compares the names.
 */
var SELECTION_FOLDERS = ["Individual Selections", "3D Selections", "Timecourse Selections", "FRAP Series"];

function MeasuredRoot(root) {
	var at = root + ResultsFolderName(root) + "/";
	var res = new JFile(at);
	if (!res.isDirectory()) return root;
	if (new JFile(res, "_Segmentation record.txt").isFile()) return at;
	var subs = res.listFiles();
	if (subs === null) return root;
	for (var i = 0; i < subs.length; i++) {
		if (!subs[i].isDirectory()) continue;
		var name = "" + subs[i].getName();
		if (name.charAt(0) === "." || /^_?fluoromap documentation$/i.test(name)) continue;
		for (var k = 0; k < SELECTION_FOLDERS.length; k++) {
			if (new JFile(subs[i], SELECTION_FOLDERS[k]).isDirectory()) return at;
		}
	}
	return root;
}

function Branch() {
	return recordedBranch;
}

/* THE EXPERIMENT'S BRANCH: the Branch= stamp on the first line of Image
 * processing's manifest, which the branch's Image processing writes as it
 * starts a run (the macros' RecordedBranch), "" without one. Read from the
 * experiment rather than the config, which choosing the experiment again
 * replaces.
 */
function RecordedBranch(root) {
	var text = ReadFile(ResultsRoot(root) + DOC_REL + "Manifests/Image processing manifest.csv");
	if (text === null) return "";
	var meta = "," + ("" + text).split("\n")[0].replace(/\r/g, "") + ",";
	var at = meta.indexOf(",Branch=");
	if (at < 0) return "";
	var rest = meta.substring(at + 8);
	return rest.substring(0, rest.indexOf(","));
}

// key=value per line, which is the format of both files. A line without "=" is
// skipped rather than guessed at.
function ParseKeyValues(text) {
	var out = {};
	if (text === null) return out;
	var lines = ("" + text).split("\n");
	for (var i = 0; i < lines.length; i++) {
		var line = lines[i].replace(/\r/g, "");
		if (line === "") continue;
		var cut = line.indexOf("=");
		if (cut < 1) continue;
		out[line.substring(0, cut)] = line.substring(cut + 1);
	}
	return out;
}

// ===========================================================================
// window frame
// ===========================================================================

function BuildWindow() {
	// Nothing finds this window by its title, so the title can change freely
	frame = new Swing.JFrame("" + manifest.title + " - Main Menu");
	frame.setName(MENU_FRAME_NAME);     // how another main menu finds this one
	// WindowConstants, not JFrame: see the engine note in the header. JFrame only
	// inherits this constant, and Nashorn does not resolve an inherited one.
	frame.setDefaultCloseOperation(Swing.WindowConstants.DISPOSE_ON_CLOSE);
	frame.setLayout(new Awt.BorderLayout(0, 0));
	BuildCover();

	contentPanel = new Swing.JPanel();
	contentPanel.setLayout(new Swing.BoxLayout(contentPanel, Swing.BoxLayout.Y_AXIS));
	contentPanel.setBorder(Swing.BorderFactory.createEmptyBorder(12, 16, 16, 16));
	// The ground is set, not inherited, everywhere a panel shows: Setup's grey
	// whatever Fiji's theme is. See the colors at the head of the widgets.
	contentPanel.setBackground(Rgb(BG));
	frame.getContentPane().setBackground(Rgb(BG));

	scrollPane = new Swing.JScrollPane(contentPanel);
	scrollPane.setBorder(Swing.BorderFactory.createEmptyBorder(0, 0, 0, 0));
	scrollPane.getViewport().setBackground(Rgb(BG));
	scrollPane.getVerticalScrollBar().setUnitIncrement(16);
	scrollPane.setPreferredSize(new Awt.Dimension(720, 520));

	/* NOTHING HERE EVER SCROLLS SIDEWAYS. No screen has real horizontal extent, so
	 * a horizontal bar never means "more to see" - it means something computed its
	 * width wrong. Off, so that shows as clipping instead.
	 *
	 * ScrollPaneConstants, NOT JScrollPane. JScrollPane only INHERITS these -
	 * Nashorn returns undefined, which reaches this setter as 0, not a valid
	 * policy. Same trap as DISPOSE_ON_CLOSE; see the header.
	 */
	scrollPane.setHorizontalScrollBarPolicy(
		Swing.ScrollPaneConstants.HORIZONTAL_SCROLLBAR_NEVER);
	scrollPane.setVerticalScrollBarPolicy(
		Swing.ScrollPaneConstants.VERTICAL_SCROLLBAR_AS_NEEDED);

	frame.add(scrollPane, Awt.BorderLayout.CENTER);

	/* A SCREEN'S DARK BAR HAS ITS OWN STRIP ABOVE THE FOOTER, outside the scroll
	 * pane, so it cannot be cut off at any window height. Render fills it on a
	 * screen that has a bar and hides it on every other (FillBarDock).
	 */
	barDock = new Swing.JPanel(new Awt.BorderLayout(0, 0));
	barDock.setBackground(Rgb(BG));
	barDock.setBorder(Swing.BorderFactory.createEmptyBorder(6, 16, 10, 16));
	var south = new Swing.JPanel(new Awt.BorderLayout(0, 0));
	south.setBackground(Rgb(BG));
	south.add(barDock, Awt.BorderLayout.NORTH);
	south.add(BuildFooter(), Awt.BorderLayout.CENTER);
	frame.add(south, Awt.BorderLayout.SOUTH);
	InstallEscapeAsBack();      // after the footer: the binding calls its button

	frame.pack();               // lay the contents out before overriding the size
	PlaceWindow();
	InstallResizeHandler();
	InstallConsoleRestore();
	frame.setVisible(true);
}

/* ESCAPE IS THE BACK BUTTON. doClick() rather than GoBack(), so the key and the
 * button are one action; on the home screen GoBack's own guard makes both do
 * nothing (Back is never setEnabled(false) - see GreyButton). It never closes the
 * window. WHEN_IN_FOCUSED_WINDOW, because focus lands on whichever button was
 * pressed last.
 *
 * registerKeyboardAction rather than InputMap/ActionMap: it takes an
 * ActionListener, an INTERFACE, which both engines adapt from an object literal.
 * The map form wants AbstractAction, an abstract CLASS, which they do not agree
 * on. The KeyStroke comes from its STRING form - getKeyStroke(int, int) sits in
 * an overload set that also has (Character, int).
 */
function InstallEscapeAsBack() {
	var esc = Swing.KeyStroke.getKeyStroke("ESCAPE");
	if (esc === null) return;               // unparseable - go without the shortcut

	frame.getRootPane().registerKeyboardAction(
		new Awt.event.ActionListener({
			actionPerformed: function (e) { backButton.doClick(); }
		}),
		esc,
		Swing.JComponent.WHEN_IN_FOCUSED_WINDOW);
}

/* EVERY LABEL'S WIDTH IS BAKED IN AT RENDER TIME, SO A RESIZE HAS TO RE-RENDER -
 * Swing HTML cannot express "as wide as my parent". Guarded on a real change of
 * at least 8px; height ignored outright.
 *
 * ComponentListener is an INTERFACE with four methods and an object literal must
 * supply all four on both engines. ComponentAdapter needs only one but is an
 * abstract CLASS, which is where Rhino and Nashorn part company.
 */
function InstallResizeHandler() {
	var lastWidth = { px: -1 };

	frame.addComponentListener(new Awt.event.ComponentListener({
		componentResized: function (e) {
			var w = scrollPane.getViewport().getWidth();
			if (w <= 0 || Math.abs(w - lastWidth.px) < 8) return;
			lastWidth.px = w;
			Render();
		},
		componentMoved:  function (e) {},
		componentShown:  function (e) {},
		componentHidden: function (e) {}
	}));
}

/* A FIXED SIZE, IN JAVA'S UNITS - measured with Frame.getWidth()/getHeight() on
 * the running menu, not read from Windows: Fiji's JVM is not DPI-aware, so the
 * two disagree on a scaled display. Capped at the usable screen so a small
 * monitor still shows the footer. Tall enough for the home screen and every
 * group's screen with no scrollbar, and short enough for a 1536 x 864 screen.
 * Check both after adding a card.
 *
 * getMaximumWindowBounds() rather than Toolkit.getScreenSize(): it excludes the
 * taskbar, so the footer and its Back button do not end up underneath it, and it
 * returns the bounds' ORIGIN, which a taskbar docked left or top moves.
 */
var MENU_WIDTH  = 840;
var MENU_HEIGHT = 816;

function TargetBounds() {
	var b = Awt.GraphicsEnvironment.getLocalGraphicsEnvironment()
	           .getMaximumWindowBounds();
	return { x: b.x, y: b.y,
	         w: Math.min(MENU_WIDTH, b.width),
	         h: Math.min(MENU_HEIGHT, b.height) };
}

function PlaceWindow() {
	var t = TargetBounds();
	frame.setBounds(t.x, t.y, t.w, t.h);
}

/* THE WIDTH IS MEASURED, NOT DERIVED FROM THE FRAME. Swing's HTML has no
 * percentage layout, so every wrapped label needs a pixel width - and computing
 * it from the frame minus a guess at the chrome was wrong by a few pixels, which
 * is all it takes: the content panel overhung its own viewport, producing a
 * horizontal scrollbar and pushing the logo off the edge. The viewport knows its
 * own width. Ask it, at RENDER time.
 */
function ContentWidth() {
	if (scrollPane === null) return 560;
	var vp = scrollPane.getViewport().getWidth();
	if (vp <= 0) return 560;

	// less contentPanel's own 16px left and right border, and a little slack so
	// a rounding difference cannot put us back over the edge.
	return Math.max(240, vp - 32 - 6);
}

// Back's label. U+2039 is in WGL4, so in every font a label here can get.
var BACK_HTML = "<b>&#8249; Back</b>";

/* THE FOOTER, ON EVERY SCREEN: Back at the left, what is running in the middle,
 * and at the right the Hub, which is documentation for the whole pipeline and so
 * is reachable from anywhere. Beside the Hub, where the agent skill is installed
 * (AgentGuide), the agent button (ShowAgentButton).
 *
 * A 1 px strip along the top rather than a MatteBorder: createMatteBorder has a
 * Color and an Icon overload of the same arity.
 */
function BuildFooter() {
	var south = new Swing.JPanel(new Awt.BorderLayout(10, 0));
	south.setBackground(Rgb(BG));
	south.setBorder(Swing.BorderFactory.createEmptyBorder(10, 16, 12, 16));

	backButton = GreyButton(BACK_HTML, false);
	backButton.addActionListener(OnPress(GoBack));
	south.add(backButton, Awt.BorderLayout.WEST);

	/* WHAT IS RUNNING, WHILE IT RUNS - a readout of the busy flag, not a message
	 * anyone posts to, which is what makes "it clears the moment the run ends"
	 * true. It cannot see a macro run from the Script Editor: there is no reliable
	 * way to ask ImageJ whether any macro is running anywhere.
	 *
	 * A SPACE, not "", when idle - an empty JLabel has no height and the footer
	 * would jump every time a run started.
	 */
	runLabel = new Swing.JLabel(" ");
	runLabel.setFont(Face(13));
	runLabel.setForeground(Rgb(INK));
	runLabel.setIconTextGap(8);
	south.add(runLabel, Awt.BorderLayout.CENTER);

	var east = new Swing.JPanel(new Awt.FlowLayout(Awt.FlowLayout.RIGHT, 0, 0));
	east.setOpaque(false);
	agentSlot = null;
	if (AgentGuide() !== null) {
		var ab = GreyButton("<b>" + Escape(manifest.agent.label) + "</b>", true);
		ab.addActionListener(MakeNavListener({ kind: "agent" }));
		agentSlot = new Swing.JPanel(new Awt.FlowLayout(Awt.FlowLayout.LEFT, 0, 0));
		agentSlot.setOpaque(false);
		agentSlot.add(ab);
		agentSlot.add(Swing.Box.createHorizontalStrut(8));
		east.add(agentSlot);
	}
	var hub = FooterLink();
	if (hub !== null) {
		var hb = GreyButton("<b>" + Escape(hub.label) + "</b>&#160;&#160;<font color='"
			+ Hex(SOFT) + "'>" + Escape(hub.blurb) + "</font>", true);
		hb.setIcon(GlyphIcon("browser", INK));
		hb.setHorizontalTextPosition(Swing.SwingConstants.LEFT);
		hb.setIconTextGap(8);
		hb.addActionListener(OnPress(function () { OpenLink(hub); }));
		east.add(hb);
	}
	south.add(east, Awt.BorderLayout.EAST);

	var rule = new Swing.JPanel();
	rule.setBackground(Rgb(0xD6D6D6));
	rule.setPreferredSize(new Awt.Dimension(1, 1));
	var footer = new Swing.JPanel(new Awt.BorderLayout(0, 0));
	footer.add(rule, Awt.BorderLayout.NORTH);
	footer.add(south, Awt.BorderLayout.CENTER);
	return footer;
}

/* The agent button is away on the screen it opens, and while a step runs: the
 * longest step's name needs its room. Render and SetBusy both ask, so neither
 * brings back what the other hid.
 */
function ShowAgentButton() {
	if (agentSlot === null) return;
	var top = navStack.length > 0 ? navStack[navStack.length - 1] : null;
	agentSlot.setVisible(!busy && (top === null || top.kind !== "agent"));
}

// The manifest's footer link - the Hub - or null when it names none
function FooterLink() {
	for (var i = 0; i < manifest.links.length; i++) {
		if (manifest.links[i].footer) return manifest.links[i];
	}
	return null;
}

// ===========================================================================
// navigation
// ===========================================================================

/* Every screen change re-reads the state, so there is no refresh button. */
function Navigate(screen) {
	ReadState();
	navStack.push(screen);
	AskInstalls();
	Render();
}

function GoBack() {
	if (navStack.length < 2) return;
	ReadState();
	navStack.pop();
	AskInstalls();
	Render();
}

function Render() {
	/* setVisible(true) queues componentResized, and the resize listener calls
	 * back in here when it runs - before Navigate() has put anything on the stack.
	 * Without this the first thing the window did on opening was read
	 * navStack[-1] and dereference undefined.
	 */
	if (navStack.length === 0) return;

	// First, so the scroll pane is its final height when the scrollbar is settled
	FillBarDock();

	/* LAID OUT AT MOST TWICE, because the scrollbar decides the width afterwards.
	 * Every width on a screen is ContentWidth() at the moment it is built, which
	 * is the viewport's width as the LAST screen left it: a long screen built
	 * after a short one was laid out 17 px too wide once its own scrollbar
	 * appeared, and its right edge was clipped (measured: 698 px of
	 * content in a 687 px viewport), while a short one after a long one stopped
	 * 17 px short. validate() settles the scrollbar now, and a change means one
	 * more build at the new width. It cannot flap: narrower only makes a screen
	 * taller, so a scrollbar that appeared stays, and wider only makes it
	 * shorter, so one that went stays gone.
	 */
	for (var pass = 0; pass < 2; pass++) {
		var width = ContentWidth();
		contentPanel.removeAll();

		var screen = navStack[navStack.length - 1];
		if      (screen.kind === "home")      RenderHome();
		else if (screen.kind === "group")     RenderGroup(screen);
		else if (screen.kind === "entry")     RenderEntry(screen.entry, screen.group);
		else if (screen.kind === "home-info") RenderHomeInfo(screen);
		else if (screen.kind === "agent")     RenderAgent();

		contentPanel.revalidate();
		scrollPane.validate();
		if (ContentWidth() === width) break;
	}

	GreyEnabled(backButton, BACK_HTML, navStack.length > 1);
	ShowAgentButton();
	contentPanel.repaint();
}

// ===========================================================================
// screen: home
// ===========================================================================

/* THE HOME SCREEN IS THE PIPELINE, A NUMBERED LINE:
 * Experiment, Segmentation, Measurements and Analysis
 * apps, 1 to 4 down the left under the logo and tagline, on the same line the
 * group screens draw their steps on. THE NUMBERS ARE ORDER AND NOTHING ELSE: no
 * row carries a done or started mark. Those are the
 * group screens' to show.
 *
 * Two things are off the line because they are not stages. Repeat analysis has
 * its own bar under it (DarkBar). The Hub is documentation, so it is in the
 * footer, on every screen (FooterLink).
 *
 * The section names are also the group screens' breadcrumbs.
 */
var SECTION_EXPERIMENT = "Experiment";
var SECTION_SEGMENT    = "Segmentation";
var SECTION_MEASURE    = "Measurements";
var SECTION_APPS       = "Analysis apps";

var HOME_ROW_GAP = 16;      // under a row of the line
var CARD_ROW_GAP = 8;       // between cards side by side

function RenderHome() {
	var avail = ContentWidth();
	var w = avail - GUTTER_W - 10;      // 10: LineRow's gap after the gutter

	var segGroups = [];
	var measureGroups = [];
	for (var g = 0; g < manifest.groups.length; g++) {
		if (manifest.groups[g].barOf) continue;     // opened from a screen's bar
		if (manifest.groups[g].branch === null) measureGroups.push(manifest.groups[g]);
		else                                    segGroups.push(manifest.groups[g]);
	}
	var apps = [];
	for (var k = 0; k < manifest.links.length; k++) {
		if (!manifest.links[k].footer) apps.push(manifest.links[k]);
	}

	contentPanel.add(Banner());
	contentPanel.add(Gap(26));
	contentPanel.add(HomeRow(1, SECTION_EXPERIMENT,
		"Select folder containing folders full of images",
		ExperimentCard(w), w, avail, true, false));
	contentPanel.add(HomeRow(2, SECTION_SEGMENT,
		"Define cells/selections and save an ROI set per image. Choose one per experiment",
		CardRow(segGroups, GroupCard, w), w, avail, false, false));
	contentPanel.add(HomeRow(3, SECTION_MEASURE,
		"Batch-measure all cells/selections",
		CardRow(measureGroups, GroupCard, w), w, avail, false, false));
	contentPanel.add(HomeRow(4, SECTION_APPS,
		"Process data, run statistics, and create plots. Runs locally in the browser",
		CardRow(apps, LinkCard, w), w, avail, false, true));
}

/* ONE ROW OF THE LINE: its number, its heading with the note after it, and under
 * them `content`, which the caller made `w` wide.
 */
function HomeRow(n, title, note, content, w, avail, first, last) {
	var body = new Swing.JPanel();
	body.setLayout(new Swing.BoxLayout(body, Swing.BoxLayout.Y_AXIS));
	body.setOpaque(false);
	body.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	body.add(SectionHeading(title, note, w, null));
	body.add(Gap(SECTION_HEAD_GAP));
	body.add(content);
	var h = body.getPreferredSize().height;
	body.setPreferredSize(new Awt.Dimension(w, h));
	body.setMaximumSize(new Awt.Dimension(w, h));
	var gap = last ? 0 : HOME_ROW_GAP;
	return LineRow(NumberGutter(n, h + gap, Math.round(MARK_D / 2), first, last),
		null, body, gap, avail);
}

/* CARDS SIDE BY SIDE ACROSS `width`, one per item, each from make(item, its
 * width): equal widths, the last taking the pixel or two of remainder, and equal
 * heights so the row reads as one row. One item is one full-width card.
 */
function CardRow(items, make, width) {
	var n = items.length;
	var each = Math.floor((width - CARD_ROW_GAP * (n - 1)) / n);
	var cards = [];
	for (var i = 0; i < n; i++) {
		cards.push(make(items[i], (i === n - 1) ? width - (each + CARD_ROW_GAP) * (n - 1) : each));
	}
	EqualHeights(cards);

	var row = new Swing.JPanel();
	row.setLayout(new Swing.BoxLayout(row, Swing.BoxLayout.X_AXIS));
	row.setOpaque(false);
	row.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	for (var k = 0; k < n; k++) {
		if (k > 0) row.add(Swing.Box.createHorizontalStrut(CARD_ROW_GAP));
		row.add(cards[k]);
	}
	var h = row.getPreferredSize().height;
	row.setPreferredSize(new Awt.Dimension(width, h));
	row.setMaximumSize(new Awt.Dimension(width, h));
	return row;
}

/* A DARK BAR IS A DIFFERENT KIND OF ACTION FROM A CARD, so it is drawn
 * differently: across the window, off the cards. Two screens have one
 * (BarOfScreen).
 *
 * The home screen's is Repeat analysis, with its own arrow. A card is one stage
 * of the pipeline; the bar runs every stage from a finished analysis's settings.
 * Pressing it opens the folder chooser for that analysis (StartRepeat).
 *
 * Measurement selection's is External programs: a group
 * whose barOf names that screen, its label alone. No icon: it opens a page of
 * this window, not another program. A chevron says so, as on a card. The page
 * opens on the type of data Measurement selection is showing (BarredScreen).
 *
 * Each keeps its Info. The strip is outside the scroll pane (BuildWindow). The
 * width is the strip's, read here, for the same reason every width is read at
 * render time.
 */
var SLATE       = 0x33414F;   // the bar's ground
var SLATE_HOVER = 0x405163;   // under the mouse
var SLATE_DOWN  = 0x25303B;   // under the pressed mouse
var SLATE_SOFT  = 0xD7DEE5;   // its second line
var SLATE_RULE  = 0x5A6875;   // before its Info segment
var REPEAT_ICON_D = 22;       // the arrow, and the gap after it
var REPEAT_ICON_GAP = 12;

function FillBarDock() {
	var o = BarOfScreen(navStack[navStack.length - 1]);
	barDock.removeAll();
	barDock.setVisible(o !== null);
	if (o !== null) barDock.add(DarkBar(o, frame.getContentPane().getWidth() - 32), Awt.BorderLayout.CENTER);
	frame.getContentPane().validate();
	barDock.repaint();
}

// What the showing screen's bar says and does, or null for a screen with none
function BarOfScreen(top) {
	if (top.kind === "home") {
		if (!manifest.repeat) return null;
		return {
			label: manifest.repeat.label,
			blurb: manifest.repeat.blurb,
			icon: RepeatIcon(0xFFFFFF, REPEAT_ICON_D),
			listener: OnPress(StartRepeat),
			info: { kind: "home-info", subject: "repeat" }
		};
	}
	if (top.kind !== "group") return null;
	var sub = GroupBarredFrom(top.group);
	if (sub === null) return null;
	return {
		label: sub.label,
		glyph: "open",
		listener: OnPress(function () { Navigate(BarredScreen(top, sub)); }),
		info: { kind: "home-info", subject: "group", group: sub }
	};
}

// The group this group's screen opens from its bar, or null
function GroupBarredFrom(group) {
	for (var g = 0; g < manifest.groups.length; g++) {
		if (manifest.groups[g].barOf === group.id) return manifest.groups[g];
	}
	return null;
}

/* THE SCREEN A BAR OPENS STARTS ON THE TYPE OF DATA ITS OWN IS SHOWING,
 * when both draw the type bar: read at the press, from the screen the bar is
 * on, as ShownDataType draws it. A screen object of its own, so a type pressed
 * there changes that screen alone, and Back finds the screen it came from on
 * its own type, as it was.
 */
function BarredScreen(top, sub) {
	var screen = { kind: "group", group: sub };
	if (top.group.dataTypes && top.group.dataTypes.length > 0 && sub.dataTypes && sub.dataTypes.length > 0) {
		screen.data = ShownDataType(top, DataTypesFound(top.group)).id;
	}
	return screen;
}

function DarkBar(o, width) {
	var tailW = (o.glyph ? GLYPH_W : 0) + INFO_W + 1;
	var iconW = o.icon ? REPEAT_ICON_D + REPEAT_ICON_GAP : 0;
	var main = FlatButton();
	main.setFont(Face(15));
	main.setForeground(Rgb(0xFFFFFF));
	if (o.icon) {
		main.setIcon(o.icon);
		main.setIconTextGap(REPEAT_ICON_GAP);
	}
	main.setBorder(Swing.BorderFactory.createEmptyBorder(9, 14, 9, 8));
	var html = "<b>" + Escape(o.label) + "</b>";
	if (o.blurb) {
		html += "<br><span style='font-size:87%;color:" + Hex(SLATE_SOFT) + "'>" + Escape(o.blurb) + "</span>";
	}
	main.setText(HtmlBox(Math.max(120, width - tailW - 14 - 8 - iconW), html));
	main.addActionListener(o.listener);

	var bar = new Swing.JPanel(new Awt.BorderLayout(0, 0));
	bar.setBackground(Rgb(SLATE));
	bar.add(main, Awt.BorderLayout.CENTER);

	var tail = new Swing.JPanel();
	tail.setLayout(new Swing.BoxLayout(tail, Swing.BoxLayout.X_AXIS));
	tail.setOpaque(false);
	var hot = [main];
	if (o.glyph) {
		var glyph = new Swing.JLabel(GlyphIcon(o.glyph, 0xFFFFFF));
		glyph.setHorizontalAlignment(Swing.SwingConstants.CENTER);
		glyph.setCursor(Awt.Cursor.getPredefinedCursor(Awt.Cursor.HAND_CURSOR));
		Pin(glyph, GLYPH_W, 10, true);
		hot.push(glyph);
		tail.add(glyph);
	}
	AddInfoSegment(tail, o.info, SLATE_RULE);
	bar.add(tail, Awt.BorderLayout.EAST);
	for (var i = 0; i < hot.length; i++) {
		hot[i].addMouseListener(BarHover(bar, main, i > 0));
	}
	return bar;
}

// A factory, as HoverListener is, so each listener holds its own bar. The glyph
// forwards its click to the button: a JLabel does nothing when clicked.
function BarHover(bar, main, forward) {
	return new Awt.event.MouseListener({
		mouseEntered:  function (e) { bar.setBackground(Rgb(SLATE_HOVER)); },
		mouseExited:   function (e) { bar.setBackground(Rgb(SLATE)); },
		mousePressed:  function (e) { bar.setBackground(Rgb(SLATE_DOWN)); },
		mouseReleased: function (e) { bar.setBackground(Rgb(SLATE_HOVER)); },
		mouseClicked:  function (e) { if (forward) main.doClick(); }
	});
}

/* ONE CARD, THE FULL WIDTH OF ITS ROW, with the experiment's Info on it
 * (RenderHomeInfo, manifest.experimentInfo). It chooses the experiment folder
 * and nothing else: the representative image is chosen in Setup,
 * and the darkfield images are chosen and measured on Setup's
 * options sheet.
 *
 * THE CARD NAMES WHAT IS CHOSEN. Without it nothing on any screen
 * would say which experiment the menu was pointed at; the folder's name is on the
 * card and its full path is the card's tooltip.
 */
function ExperimentCard(width) {
	var current = ExperimentRoot();
	var chosen  = (current !== "");

	return Card({
		width: width,
		html: CardHtml({
			title: chosen ? "Change experiment" : "Start a new experiment",
			subHtml: chosen
				? "Current: <font color='" + Hex(INK) + "'><b>" + Escape(FolderName(current)) + "</b></font>"
				: "Choose the folder containing your experiment<br>Setup then asks for one representative image"
		}),
		tip: chosen ? current : null,
		info: { kind: "home-info", subject: "experiment" },
		listener: OnPress(StartNewExperiment)
	});
}

// The last folder of a path, without its trailing slash
function FolderName(path) {
	var p = ("" + path).replace(/[\\\/]+$/, "");
	var cut = Math.max(p.lastIndexOf("/"), p.lastIndexOf("\\"));
	return (cut >= 0) ? p.substring(cut + 1) : p;
}

/* THE DARKFIELD FOLDER IS MARKED BY A FILE INSIDE IT, not by a config key.
 * Setup's options sheet writes it (DarkChooseAndMeasure in Setup) once the
 * folder's images are measured, and its text ends "To change it, use the
 * Darkfield images row of Setup's Experiment settings." The menu removes
 * markers as an experiment is chosen (KeepMeasuredDarkFolder), and writes one
 * only in a repeat, which skips Setup's options sheet: Repeat analysis.js's
 * MarkDarkFolder, on the experiment's folder named as the copied dark record
 * names analysis 1's, in Setup's words. Every macro that walks the condition folders asks
 * IsReservedFolder, which in both shared blocks checks for this file, so a
 * folder carrying it is never analyzed as a condition, and Setup finds the
 * folder the same way. The file travels with the experiment, and Setup has no
 * key to carry through its rewrite of the config. The name is restated in the
 * two blocks' IsReservedFolder, in Setup (FLATFIELD_MARKER) and in Flat-field
 * run.js (FlatFieldRun.MARKER): change one, change all.
 */
var DARK_MARKER = "FluoroMAP darkfield images.txt";

/* TRUE WHEN A FOLDER IS A RESULTS FOLDER BY ITS NAME: its own name, less any
 * trailing separator, starts "_FluoroMAP Results" in any case, as every name
 * ResultsFolderName gives does, or the same without the underscore, as an
 * earlier version named it. The name is all there is: nothing inside the
 * folder says what it is. The blocks' IsResultsFolder and IsReservedFolder
 * test the same prefix: change one, change all. Repeat analysis calls it too.
 */
function IsResultsFolder(path) {
	var name = ("" + path).replace(/[\\\/]+$/, "");
	name = name.substring(Math.max(name.lastIndexOf("/"), name.lastIndexOf("\\")) + 1);
	return /^_?fluoromap results/i.test(name);
}

/* CHOOSING AN EXPERIMENT CLEARS ITS DARKFIELD FOLDER,
 * unless the experiment's documentation already holds that folder's dark
 * reference: a Dark reference.txt whose DarkfieldFolder names the marked
 * folder. A marker that arrived any other way - a darkfield folder copied in
 * from another experiment with its marker - goes, and the operator chooses the
 * folder again on Setup's options sheet. The record is not touched.
 */
function KeepMeasuredDarkFolder(root) {
	// THE RECORD IN THE RESULTS TREE, the markers in the experiment folder. Read
	// anywhere else, no record is found, and every marker goes on every choice.
	var rec = ParseKeyValues(ReadFileUtf8(ResultsRoot(root) + DARK_REFERENCE_REL + "Dark reference.txt"));
	var subs = new JFile(root).listFiles();
	if (subs === null) return;
	// _FluoroMAP Results under an older name: found by its name, as IsReservedFolder finds it
	for (var r = 0; r < subs.length && !rec.DarkfieldFolder; r++) {
		if (!subs[r].isDirectory() || !IsResultsFolder("" + subs[r].getName())) continue;
		rec = ParseKeyValues(ReadFileUtf8(EnsureSlash("" + subs[r].getPath()) + DARK_REFERENCE_REL + "Dark reference.txt"));
	}
	var measured = rec.DarkfieldFolder ? "" + rec.DarkfieldFolder : "";
	/* THE FOLDER, NOT ITS SPELLING. Windows and macOS hold "Darkfield" and
	 * "darkfield" as one folder, and compared as text its marker is deleted,
	 * after which the dark images read as a condition. Another case keeps the
	 * marker, unless a folder spelled exactly as the record names it is there.
	 */
	var exact = false;
	for (var j = 0; j < subs.length; j++) {
		if (("" + subs[j].getName()) === measured) exact = true;
	}
	for (var i = 0; i < subs.length; i++) {
		var m = new JFile(subs[i], DARK_MARKER);
		if (!subs[i].isDirectory() || !m.isFile()) continue;
		var name = "" + subs[i].getName();
		var same = name === measured
			|| (!exact && measured !== "" && name.toLowerCase() === measured.toLowerCase());
		if (!same) m["delete"]();
	}
}

/* ImageJ's own folder chooser, not Swing's, so the operator sees the same
 * window here as in Setup. The folder alone: the representative image is
 * chosen in Setup's first window.
 */
function StartNewExperiment() {
	// One config for every window: another experiment written into it would be
	// read by the program still running
	if (busy || RefuseRunning("choosing another experiment")) return;
	var chooser = new Packages.ij.io.DirectoryChooser("Select experiment folder");
	var folder  = chooser.getDirectory();
	if (folder === null || ("" + folder) === "") {
		return;
	}
	folder = EnsureSlash("" + folder);

	// Written straight through to the config, so the choice survives closing this
	// window. A config that could not be written is said, never passed over: the
	// next step would read no experiment and send the operator back here.
	var written = WriteExperimentToConfig(folder);
	if (written !== "") {
		Swing.JOptionPane.showMessageDialog(frame,
			"FluoroMAP could not save the experiment you chose.\n\n" + written,
			"FluoroMAP", Swing.JOptionPane.WARNING_MESSAGE);
		return;
	}
	KeepMeasuredDarkFolder(folder);

	ReadState();
	Render();

	/* AFTER Render, not before. The dialog is modal, so anything drawn later
	 * would be drawn behind it and the message would be dismissed onto a screen
	 * that had not caught up.
	 *
	 * Guarded like the tagline, and for the same reason: the text is the
	 * manifest's, and a manifest without it should cost the message and nothing
	 * else. What it says, and why it names no branch, is documented there.
	 */
	if (manifest.experimentNextStep && manifest.experimentNextStep.length > 0) {
		Swing.JOptionPane.showMessageDialog(
			frame,
			manifest.experimentNextStep.join("\n"),
			"FluoroMAP",
			Swing.JOptionPane.INFORMATION_MESSAGE);
	}
}

/* ONE KEY, AND NEVER ONE OF SETUP'S. That omission is the entire safety
 * mechanism: Setup's reuse test requires its own channel count
 * (ChannelsDetected), so a config without it can never pass and can never reach
 * ReadSettingsFile with most of its keys absent; with no RepresentativeImage,
 * Setup's first window asks for one. So a config holding FilePath alone reads
 * as "an experiment is chosen, Setup has not run yet".
 *
 * The measurement programs read FilePath and nothing else,
 * so it is all they need: an experiment chosen here can be measured without
 * running Setup on it again.
 *
 * REPEAT ANALYSIS IS THE ONE OTHER WRITER, and writes Setup's keys on purpose:
 * Repeat analysis.js's SeedConfig patches in a finished analysis's config keys
 * with FilePath, by the block's ConfigPatch rules. Those settings carry their
 * provenance - the analysis they were chosen on - which is what this rebuild
 * guards against losing.
 */
function WriteExperimentToConfig(folder) {
	/* ALWAYS A REBUILD - the file is replaced outright. Preserving the other keys
	 * when the folder is unchanged is wrong: every segmentation setting here was
	 * tuned by eye against ONE representative image of ONE experiment, so
	 * pointing Setup at a folder again leaves numbers with no provenance.
	 *
	 * THE FOLDER MAY NOT EXIST YET. ImageJ makes its preferences folder only when
	 * it saves its preferences on quitting, so on a profile where Fiji has never
	 * quit it is missing, and IJ.saveString into it fails - returning the error
	 * as text, not throwing (read in the 1.54p class files; seen with an empty
	 * user.home). So the folder is made first, and what saveString
	 * returns is the answer: "" for written, the reason otherwise.
	 */
	// Nothing in this file writes to the Log. That belongs to the macros.
	var path = ConfigPath();
	var dir = new Packages.java.io.File(path).getParentFile();
	if (dir != null && !dir.isDirectory()) dir.mkdirs();
	var err = IJ.saveString("FilePath=" + folder + "\n", path);
	if (err != null && ("" + err) !== "") return "" + err + "\n\n" + path;
	if (!new Packages.java.io.File(path).isFile()) return "Nothing was written to\n" + path;
	return "";
}

/* ImageJ's preferences folder, beside IJ_Prefs.txt: the folder every macro's
 * ConfigPath names, which the macro language and this engine resolve alike.
 * Not the temp folder, which Windows Storage Sense and macOS
 * empty, taking an experiment's settings with them.
 */
function ConfigPath() {
	return "" + IJ.getDirectory("preferences") + "FluoroMAP Config.txt";
}

// ===========================================================================
// the crash marker
// ===========================================================================
/* A file that exists ONLY while a program is running.
 *
 * Written immediately before IJ.runMacroFile and deleted in that call's
 * `finally`. So it survives exactly one event: the JVM dying while a program
 * was mid-run. Everything else clears it, because `finally` runs whether the
 * macro exited normally, was aborted with Escape, or threw:
 *
 *   operator cancels the macro     runMacroFile returns  -> finally -> deleted
 *   macro calls exit()             returns               -> finally -> deleted
 *   macro throws                   returns               -> finally -> deleted
 *   operator closes THIS window    DISPOSE_ON_CLOSE only; the macro's thread
 *                                  keeps running          -> finally -> deleted
 *   ImageJ is force-quit mid-run   nothing runs           -> MARKER SURVIVES
 *   ImageJ crashes mid-run         nothing runs           -> MARKER SURVIVES
 *
 * The last two are deliberately not separated. From inside the JVM they are
 * indistinguishable, and they mean the same thing to the operator: a program was
 * interrupted part way and the work it was doing is unfinished.
 *
 * It holds the entry id, which is never shown - the prompt offers to resume
 * without naming anything, because somebody who has just had ImageJ vanish knows
 * what they were running. The id is only how the entry is found again.
 *
 * TWO FIJIS SHARE IT, since it lives in the ImageJ temp directory, so its
 * second line says which process wrote it (ProcessStamp). While that process is
 * alive the marker is live, not a crash's, and nothing starts here: both use one
 * config (MarkerAlive, RefuseRunning).
 */
function MarkerPath() {
	return "" + IJ.getDirectory("temp") + "FluoroMAP running.txt";
}

function MarkerWrite(entry) {
	IJ.saveString("" + entry.id + "\n" + ProcessStamp(), MarkerPath());
}

/* This process as a marker's second line, "pid=<id> <start in ms>": the start
 * tells it from a later process given the same id. "" where Java cannot say.
 */
function ProcessStamp() {
	try {
		var p = Packages.java.lang.ProcessHandle.current();
		return "pid=" + p.pid() + " " + p.info().startInstant().get().toEpochMilli() + "\n";
	} catch (e) {
		return "";
	}
}

// Whether another process that is still running wrote the marker at path
function MarkerAlive(path) {
	try {
		var raw = ReadFile(path);
		if (raw === null) return false;
		var said = /\npid=([0-9]+) ([0-9]+)/.exec("\n" + ("" + raw).replace(/\r/g, ""));
		if (said === null || said[0] + "\n" === "\n" + ProcessStamp()) return false;
		var found = Packages.java.lang.ProcessHandle.of(Packages.java.lang.Long.parseLong(said[1]));
		if (!found.isPresent() || !found.get().isAlive()) return false;
		return ("" + found.get().info().startInstant().get().toEpochMilli()) === said[2];
	} catch (e) {
		return false;
	}
}

function RunningInAnotherFiji() {
	return MarkerAlive(MarkerPath()) || MarkerAlive(RepeatMarkerPath());
}

var OTHER_FIJI = "FluoroMAP is running in another Fiji window. The two share their\nsettings, so ";

/* Says why nothing may start now, and true: a program or a repeat runs, from
 * another menu window or in another Fiji. what is the thing refused, as in
 * "Wait for it to finish before <what>." step for a program's own start, which
 * this window's repeat makes for each of its steps.
 */
function RefuseRunning(what, step) {
	var why = "";
	if (RunningNow()) why = "A step started from another FluoroMAP menu window is still\nrunning.\n\n";
	// Between two steps of a repeat no program runs, but the repeat does
	else if (RepeatRunningNow() && !(step === true && RepeatActiveHere())) why = "A repeat analysis is still running.\n\n";
	if (why !== "") {
		IJ.error("FluoroMAP", why + "Wait for it to finish before " + what + ".");
		return true;
	}
	if (RunningInAnotherFiji()) {
		IJ.error("FluoroMAP", OTHER_FIJI + "wait for it to finish before " + what + ".");
		return true;
	}
	return false;
}

// Called from a `finally`, so it must not throw whatever state it finds.
function MarkerClear() {
	var f = new JFile(MarkerPath());
	if (f.exists()) f["delete"]();
}

/* A PROGRAM IS RUNNING IN THIS IMAGEJ, from any menu window: an ImageJ property
 * set beside the marker and taken in the same `finally`. The marker is a file
 * and outlives the JVM, which is its job; this does not, which is this one's.
 * A second menu opened while a program ran (the first looks frozen under the
 * program's windows, so it gets closed and opened again) read the live marker
 * as a crash, deleted it and offered to run the program again beside itself,
 * and its own busy flag, which is per window, let it start any other.
 */
var RUNNING_KEY = "FluoroMAP.running";

function RunningSet(entry) {
	try { IJ.setProperty(RUNNING_KEY, "" + entry.id); } catch (e) {}
}

// Called from a `finally`, so it must not throw.
function RunningClear() {
	try { IJ.setProperty(RUNNING_KEY, null); } catch (e) {}
}

function RunningNow() {
	try {
		var v = IJ.getProperty(RUNNING_KEY);
		return v !== null && typeof v !== "undefined" && ("" + v) !== "";
	} catch (e) {
		return false;
	}
}

/* NO SESSION-WIDE SCALE REACHES A PROGRAM. A Global Set Scale - Setup's
 * pixel-size override, which its Save and exit and any Cancel leave in force,
 * or one the operator ticked - makes every image a program opens report that
 * scale instead of its own, and a selection saved under it keeps it (rulebook, *A
 * global `Set Scale` overrides every image's own calibration*). Cleared before
 * every run, before anything is open; Setup puts its override back itself
 * before it opens an image. Wrapped: a build where this fails must still run
 * the program.
 */
function ClearGlobalScale() {
	try {
		new Packages.ij.ImagePlus().setGlobalCalibration(null);
	} catch (e) {}
}

/* The id left behind by a run that never finished, or "" if there is none.
 *
 * `delete` is a RESERVED WORD in JavaScript, so the method is reached through
 * bracket notation - f["delete"]() rather than f.delete(). Every engine tested
 * calls the dotted form too [rulebook], but it failed once on an older Java 8
 * Nashorn, and then the file would silently never be cleared.
 */
function MarkerRead() {
	return FirstLine(ReadFile(MarkerPath()));
}

// A marker's first line, trimmed; "" for no file. The first line alone: a
// marker is one line, and anything after it is not part of what it names.
function FirstLine(raw) {
	if (raw === null) return "";
	return ("" + raw).split("\n")[0].replace(/\r/g, "").replace(/^\s+|\s+$/g, "");
}

/* THE REPEAT'S OWN CRASH MARKER: "FluoroMAP repeat running.txt" in the ImageJ
 * temp directory, holding the experiment folder, while a Repeat analysis chain
 * runs - written as it starts or resumes, deleted when it ends or stops
 * normally (Repeat analysis.js). Its own file, because the program marker
 * comes and goes with each step and End of run.js deletes that one as its
 * window opens; nothing but the repeat deletes this one, so it outlives the
 * steps and survives only the JVM dying. OfferResume checks it first.
 */
function RepeatMarkerPath() {
	return "" + IJ.getDirectory("temp") + "FluoroMAP repeat running.txt";
}

function RepeatMarkerWrite(root) {
	try { IJ.saveString("" + root + "\n" + ProcessStamp(), RepeatMarkerPath()); } catch (e) {}
}

function RepeatMarkerRead() {
	return FirstLine(ReadFile(RepeatMarkerPath()));
}

// Called on every way out of a repeat, so it must not throw
function RepeatMarkerClear() {
	try {
		var f = new JFile(RepeatMarkerPath());
		if (f.exists()) f["delete"]();
	} catch (e) {}
}

/* A REPEAT IS RUNNING IN THIS IMAGEJ, as RUNNING_KEY says a program is: the
 * experiment folder, set beside the repeat's marker and cleared with it. Its
 * steps come and go, so between two of them RUNNING_KEY is clear while this
 * is not, and a second menu window must neither start a step nor read the
 * repeat's live marker as a crash.
 */
var REPEAT_RUNNING_KEY = "FluoroMAP.repeat.running";

function RepeatRunningSet(root) {
	try { IJ.setProperty(REPEAT_RUNNING_KEY, "" + root); } catch (e) {}
}

function RepeatRunningClear() {
	try { IJ.setProperty(REPEAT_RUNNING_KEY, null); } catch (e) {}
}

function RepeatRunningNow() {
	try {
		var v = IJ.getProperty(REPEAT_RUNNING_KEY);
		return v !== null && typeof v !== "undefined" && ("" + v) !== "";
	} catch (e) {
		return false;
	}
}

// This window's repeat is running, or one of its steps is
function RepeatActiveHere() {
	return repeatModule !== null && repeatModule.active() === true;
}

function RepeatOwnsStep() {
	return repeatModule !== null && repeatModule.owns() === true;
}

/* Repeat analysis.js, evaluated: its handle, or null after saying why. Read
 * afresh on each press, so an edited file is the one that runs, except while
 * its repeat is running, whose state the handle holds.
 */
function RepeatModule() {
	if (RepeatActiveHere()) return repeatModule;
	try {
		var src = ReadFileUtf8(ROOT + REPEAT_REL);
		if (src === null) throw "missing: " + ROOT + REPEAT_REL;
		repeatModule = eval(src);
		return repeatModule;
	} catch (e) {
		IJ.error("FluoroMAP", "Repeat analysis could not be started.\n\n" + e);
		return null;
	}
}

// The Repeat analysis card, on the event thread
function StartRepeat() {
	if (busy) return;
	if (RefuseRunning("starting a repeat")) return;
	var R = RepeatModule();
	if (R !== null) R.press();
}

// The repeat's marker, accepted at startup: the chain continued on the
// experiment it names, which Repeat analysis.js opens by seeding the config
function ResumeRepeat(root) {
	var R = RepeatModule();
	if (R !== null) R.resumeFrom(EnsureSlash(root));
}

/* THE CONSOLE IS SILENCED WHILE THE MENU IS OPEN, AND RE-ARMED WHEN IT CLOSES.
 *
 * Fiji's Console is a plain javax.swing.JFrame that no ImageJ API can reach -
 * see IJM Book of Laws.md, "The console is not an ImageJ window, and only stderr opens
 * it". It is PURELY A READOUT: its entire menu is
 * Edit > Clear, and nothing outside its own package consumes what it holds.
 * What it does do is OPEN ITSELF on every line that reaches stderr, which
 * during a pass means roiManager("reset")'s EDT exceptions taking the screen
 * over and over.
 *
 * The lever is SwingConsolePane.setWindow(null). show() returns immediately on
 * a null window while append() keeps recording, so the pop-up stops and NOTHING
 * IS LOST - the text is all there when the window comes back. Measured,
 * including reading the suppressed lines out of the window after the
 * restore.
 *
 * IT IS RE-ARMED ON CLOSE, and that is the point rather than an afterthought.
 * While it is silenced, Window > Console does nothing at all, because
 * ShowConsole's whole body is that same show(). A menu item that silently does
 * nothing is the exact trap the rulebook flags about close("Console"), and it is
 * not one to ship switched on permanently for everybody who installs this.
 * Silent while the menu is open, ordinary the moment it is shut.
 *
 * EVERY CALL IS WRAPPED. A build with no SciJava context, no Swing UI or no
 * console pane must cost nothing: this is screen tidiness and it may never be
 * the reason a pipeline fails to start. That wrapping is the whole reason this
 * lives in the launcher rather than in a macro - IJM has no try/catch, so there
 * the same code would abort a pass.
 */

// The Console's window, from the pane it shows, or null. Not looked for among
// the open windows: one the operator closed by its x is disposed, and is still
// the window the pane needs back.
function ConsoleFrame(pane) {
	return SwingU.getWindowAncestor(pane.getComponent());
}

// true while a main menu other than this one is open. isDisplayable(), because
// Window.getWindows() holds disposed windows until they are collected.
function AnotherMenuOpen() {
	var ws = Awt.Window.getWindows();
	for (var i = 0; i < ws.length; i++) {
		if (ws[i].equals(frame) || !ws[i].isDisplayable()) continue;
		if (("" + ws[i].getName()) === MENU_FRAME_NAME) return true;
	}
	return false;
}

/* Class.forName through the CONTEXT's own classloader, not UIService.class:
 * Nashorn resolves .class on a type object and Rhino does not, so neither
 * engine's shortcut is portable. Both were measured on this form.
 */
function ConsolePane() {
	var c = Packages.net.imagej.legacy.IJ1Helper.getLegacyContext();
	if (c === null || typeof c === "undefined") return null;
	var uiSvc = c.service(
		JClass.forName("org.scijava.ui.UIService", true, c.getClass().getClassLoader()));
	if (uiSvc === null) return null;
	var ui = uiSvc.getDefaultUI();
	if (ui === null) return null;
	return ui.getConsolePane();
}

function ConsoleSilence() {
	try {
		var pane = ConsolePane();
		if (pane === null || typeof pane === "undefined") return;
		pane.setWindow(null);
		var f = ConsoleFrame(pane);
		if (f !== null) f.setVisible(false);
	} catch (e) {
		// No context, no UI, or no console pane. Nothing to silence, and
		// nothing worth telling the operator about a window they did not ask
		// for.
	}
}

/* Re-arms the pop-up. It does NOT force the window open: the console should be
 * left behaving exactly as it would have, which means appearing on the next
 * line that reaches stderr and not before.
 *
 * NOT WHILE ANOTHER MAIN MENU IS OPEN. Nothing stops an operator opening a
 * second one, and closing either would open the console over the other's work.
 * The last one closed gives it back.
 */
function ConsoleRestore() {
	try {
		if (AnotherMenuOpen()) return;
		var pane = ConsolePane();
		if (pane === null || typeof pane === "undefined") return;
		var f = ConsoleFrame(pane);
		if (f === null) return;
		pane.setWindow(f);
	} catch (e) {
		// Same as above. A console that cannot be restored was never silenced.
	}
}

/* WindowListener is an INTERFACE with seven methods, and an object literal must
 * supply all seven on both engines - the same rule InstallResizeHandler
 * documents for ComponentListener's four. WindowAdapter would need only one and
 * is an abstract CLASS, which is where the engines part company.
 *
 * windowClosed, not windowClosing: the frame is DISPOSE_ON_CLOSE, closing fires
 * first and disposal follows, and the console should come back only once the
 * menu is actually gone.
 */
function InstallConsoleRestore() {
	frame.addWindowListener(new Awt.event.WindowListener({
		windowOpened:      function (e) { },
		windowClosing:     function (e) { },
		windowClosed:      function (e) { ConsoleRestore(); },
		windowIconified:   function (e) { },
		windowDeiconified: function (e) { },
		windowActivated:   function (e) { },
		windowDeactivated: function (e) { }
	}));
}

// The entry an id names, or null. Walks the same groups the menu renders, so an
// id that the manifest does not hold resolves to nothing rather than to
// a stale path.
function FindEntryById(id) {
	if (id === "") return null;
	for (var g = 0; g < manifest.groups.length; g++) {
		var entries = manifest.groups[g].entries;
		if (!entries) continue;
		for (var e = 0; e < entries.length; e++) {
			if (entries[e].id === id) return entries[e];
		}
	}
	return null;
}

/* Offered once, at startup, over a window that has already been built.
 *
 * The marker is cleared whichever way the operator answers - declining has to
 * mean the question is gone, or a crash weeks ago nags at every launch.
 *
 * No detail is offered and none is stored beyond the id. "Resume the program
 * that was running" is the whole question; naming the stage would invite the
 * operator to decide whether it NEEDS resuming, which is not a judgement this
 * window is entitled to make - the programs ask their own resume questions, and
 * each one knows what it left behind.
 */
function OfferResume() {
	// A program running now, from another menu window: its marker is live
	if (RunningNow()) return;
	// A repeat running now, from another menu window: its marker is live too
	if (RepeatRunningNow()) return;
	// Running in another Fiji: said, and its marker left alone
	if (RunningInAnotherFiji()) {
		Swing.JOptionPane.showMessageDialog(frame,
			OTHER_FIJI + "work in that window, or wait for it to finish.",
			"FluoroMAP", Swing.JOptionPane.WARNING_MESSAGE);
		return;
	}

	/* THE REPEAT'S MARKER FIRST. A crash inside a repeat leaves both markers;
	 * resuming the program alone would leave the rest of the chain unrun, so
	 * the repeat is offered, and the program's marker goes with it: the
	 * resumed chain starts that program again itself. Both go whichever way
	 * the operator answers; the repeat's progress file stays, so pressing
	 * Repeat analysis later still continues it.
	 */
	var repeatRoot = RepeatMarkerRead();
	if (repeatRoot !== "") {
		RepeatMarkerClear();
		MarkerClear();
		var again = Swing.JOptionPane.showConfirmDialog(
			frame,
			"ImageJ closed unexpectedly while a repeat analysis was running on\n"
				+ FolderName(repeatRoot) + ".\n\n"
				+ "Continue the repeat from where it stopped?",
			"FluoroMAP",
			Swing.JOptionPane.YES_NO_OPTION);
		if (again === Swing.JOptionPane.YES_OPTION) ResumeRepeat(repeatRoot);
		return;
	}

	var id = MarkerRead();
	if (id === "") return;

	var entry = FindEntryById(id);
	MarkerClear();
	if (entry === null) return;      // unknown id; nothing to offer

	var answer = Swing.JOptionPane.showConfirmDialog(
		frame,
		"ImageJ closed unexpectedly while a program was running.\n\n"
			+ "Resume the program that was running?",
		"FluoroMAP",
		Swing.JOptionPane.YES_NO_OPTION);

	if (answer === Swing.JOptionPane.YES_OPTION) RunEntry(entry);
}

/* A segmentation or measurement group, by the name its home card carries:
 * homeLabel and homeBlurb where the manifest gives them, its label otherwise.
 * The experiment's branch (Branch(): the stamp on Image processing's manifest)
 * carries the Current experiment tag; the stage counts are read for that branch
 * alone (see IsTracked), so it is the one whose progress its own screen shows.
 */
function GroupCard(group, width) {
	var current = (group.branch !== null && group.branch === Branch());
	return Card({
		width: width,
		html: CardHtml({
			title: group.homeLabel ? group.homeLabel : group.label,
			sub: group.homeBlurb ? group.homeBlurb : null,
			foot: current ? Tag("Current experiment", BLUE, CHOSEN) : null
		}),
		glyph: "open",
		info: { kind: "home-info", subject: "group", group: group },
		listener: MakeNavListener({ kind: "group", group: group })
	});
}

// An analysis app. No glyph: it runs from this machine, not out on the web
function LinkCard(link, width) {
	return Card({
		width: width,
		html: CardHtml({ title: link.label, sub: link.blurb }),
		info: { kind: "home-info", subject: "link", link: link },
		listener: OnPress(function () { OpenLink(link); })
	});
}

// ===========================================================================
// screen: home info
// ===========================================================================

/* THE HOME SCREEN'S VERSION OF RenderEntry, for the experiment, a group and a
 * browser link. group.info IS NOT group.note - `note` is the one-line
 * instruction on the group's OWN screen; `info` is read before opening it.
 */
function RenderHomeInfo(screen) {
	var title, blurb, infoLines;

	if (screen.subject === "experiment") {
		title     = SECTION_EXPERIMENT;
		blurb     = "";
		infoLines = manifest.experimentInfo;

	} else if (screen.subject === "group") {
		var g = screen.group;
		title     = g.label;
		blurb     = g.note ? g.note : "";
		infoLines = g.info;

	} else if (screen.subject === "repeat") {
		title     = manifest.repeat.label;
		blurb     = manifest.repeat.blurb;
		infoLines = manifest.repeat.info;

	} else { // "link"
		var l = screen.link;
		title     = l.label;
		blurb     = l.blurb;
		infoLines = l.info;
	}

	ScreenHeader(["Home", "Info"], title, blurb);
	contentPanel.add(Gap(14));
	if (screen.subject === "experiment" && manifest.experimentMap) {
		contentPanel.add(FolderMap(manifest.experimentMap, ContentWidth()));
		contentPanel.add(Gap(14));
	}
	contentPanel.add(ReadingPanel(infoLines, ContentWidth()));
}

/* THE FOLDER STRUCTURE, DRAWN (manifest.experimentMap): its title, its warning
 * on amber across the panel, and the tree. Nothing runs on an experiment built
 * any other way, so it is above the text and seen without scrolling.
 *
 * Drawn, not typed: a tree of characters needs a fixed-width font and the box
 * characters, and the manifest is read in the JVM's default encoding, which
 * holds neither to one look on every system.
 */
var MAP_ROW_H  = 25;
var MAP_STEP   = 34;    // one level in
var MAP_GLYPH  = 18;
var MAP_NOTE_X = 250;   // where the notes start, level with each other

function FolderMap(map, width) {
	var inner = width - 2 - 36;
	var box = new Swing.JPanel();
	box.setLayout(new Swing.BoxLayout(box, Swing.BoxLayout.Y_AXIS));
	box.setBackground(Rgb(CARD));
	box.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	box.setBorder(Swing.BorderFactory.createCompoundBorder(
		Swing.BorderFactory.createLineBorder(Rgb(FRAME), 1),
		Swing.BorderFactory.createEmptyBorder(14, 18, 16, 18)));
	box.add(TextLabel("<b>" + Escape(map.title) + "</b>", inner, Face(18), INK));
	box.add(Gap(8));

	var warning = TextLabel("<b>" + Escape(map.warning) + "</b>", inner - 24, Face(15), AMBER_INK);
	warning.setOpaque(true);
	warning.setBackground(Rgb(NEEDS_BG));
	warning.setBorder(Swing.BorderFactory.createEmptyBorder(7, 12, 7, 12));
	warning.setMaximumSize(new Awt.Dimension(inner, warning.getPreferredSize().height));
	box.add(warning);
	box.add(Gap(12));

	for (var i = 0; i < map.rows.length; i++) {
		var row = new Swing.JPanel(new Awt.BorderLayout(0, 0));
		row.setOpaque(false);
		row.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
		var name = new Swing.JLabel("<html><b>" + Escape(map.rows[i].label) + "</b></html>");
		name.setFont(Face(15));
		name.setForeground(Rgb(INK));
		name.setIcon(MapIcon(map.rows, i));
		name.setIconTextGap(8);
		name.setPreferredSize(new Awt.Dimension(MAP_NOTE_X, MAP_ROW_H));
		row.add(name, Awt.BorderLayout.WEST);
		var note = new Swing.JLabel(map.rows[i].note ? "" + map.rows[i].note : "");
		note.setFont(Face(15));
		note.setForeground(Rgb(SOFT));
		row.add(note, Awt.BorderLayout.CENTER);
		row.setPreferredSize(new Awt.Dimension(inner, MAP_ROW_H));
		row.setMaximumSize(new Awt.Dimension(inner, MAP_ROW_H));
		box.add(row);
	}
	var h = box.getPreferredSize().height;
	box.setPreferredSize(new Awt.Dimension(width, h));
	box.setMaximumSize(new Awt.Dimension(width, h));
	return box;
}

// Whether a row at `level` follows row i under the same parent, so the line
// down from that parent goes on past row i
function MapGoesOn(rows, i, level) {
	for (var k = i + 1; k < rows.length && rows[k].level >= level; k++) {
		if (rows[k].level === level) return true;
	}
	return false;
}

/* One row's lines and its picture. Each parent's line runs down from the middle
 * of its picture, whole rows high, so the rows' lines join into one. Every
 * Graphics call with int arguments only, as in PaintMark.
 */
function MapIcon(rows, i) {
	var level = rows[i].level;
	var s = MAP_GLYPH;
	return new Swing.Icon({
		getIconWidth:  function () { return level * MAP_STEP + s; },
		getIconHeight: function () { return MAP_ROW_H; },
		paintIcon: function (c, g, x, y) {
			var oldColor  = g.getColor();
			var oldStroke = g.getStroke();
			g.setRenderingHint(Awt.RenderingHints.KEY_ANTIALIASING,
			                    Awt.RenderingHints.VALUE_ANTIALIAS_ON);
			var mid = y + Math.round(MAP_ROW_H / 2);
			var top = mid - Math.round(s / 2);
			var half = Math.round(s / 2);
			g.setColor(Rgb(MUTED));
			for (var k = 1; k <= level; k++) {
				var lx = x + (k - 1) * MAP_STEP + half - 1;
				var on = MapGoesOn(rows, i, k);
				if (k === level) {
					g.fillRect(lx, y, 2, (on ? MAP_ROW_H : mid - y + 1));
					g.fillRect(lx, mid - 1, MAP_STEP - half - 2, 2);
				} else if (on) {
					g.fillRect(lx, y, 2, MAP_ROW_H);
				}
			}
			// Down from this row's own picture, when something is in it
			if (i + 1 < rows.length && rows[i + 1].level > level) {
				g.fillRect(x + level * MAP_STEP + half - 1, top + s - 1, 2, y + MAP_ROW_H - (top + s - 1));
			}
			PaintMapGlyph(g, rows[i].kind, x + level * MAP_STEP, top);
			g.setColor(oldColor);
			g.setStroke(oldStroke);
		}
	});
}

// An 18 px folder, or a picture: a frame with a hill and a sun
function PaintMapGlyph(g, kind, x, y) {
	g.setStroke(new Awt.BasicStroke(1.6, Awt.BasicStroke.CAP_ROUND, Awt.BasicStroke.JOIN_ROUND));
	if (kind === "folder") {
		var folder = new Awt.Polygon();
		var at = [[1, 3], [7, 3], [9, 5], [17, 5], [17, 15], [1, 15]];
		for (var i = 0; i < at.length; i++) folder.addPoint(x + at[i][0], y + at[i][1]);
		g.setColor(Rgb(NEEDS_BG));
		g.fillPolygon(folder);
		g.setColor(Rgb(SLATE));
		g.drawPolygon(folder);
		return;
	}
	g.setColor(Rgb(CARD_DOWN));
	g.fillRect(x + 1, y + 2, 16, 14);
	g.setColor(Rgb(SLATE));
	var hill = new Awt.Polygon();
	var up = [[2, 15], [7, 8], [10, 12], [12, 10], [16, 15]];
	for (var k = 0; k < up.length; k++) hill.addPoint(x + up[k][0], y + up[k][1]);
	g.fillPolygon(hill);
	g.fillOval(x + 11, y + 4, 4, 4);
	g.drawRect(x + 1, y + 2, 16, 14);
}

// ===========================================================================
// screen: use with an AI agent
// ===========================================================================

/* The agent skill's guide on this computer, by the layout FindRoot found, or
 * null where there is none.
 *
 * NO GUIDE, NO BUTTON. The message sends an agent to this file by its path, and
 * an agent that does not find it goes on without it.
 */
function AgentGuide() {
	var path = FROM_CHECKOUT ? ROOT + AGENT_GUIDE_CHECKOUT_REL
	                         : EnsureSlash("" + IJ.getDirectory("imagej")) + AGENT_GUIDE_INSTALLED_REL;
	return new JFile(path).exists() ? path : null;
}

// The message with this computer's paths, as this system writes them
function AgentMessage(guide) {
	var text = manifest.agent.message.join("\n");
	text = Substitute(text, "{guide}", NativePath(guide));
	return Substitute(text, "{fiji}", NativePath(IJ.getDirectory("imagej")));
}

function NativePath(path) {
	return "" + new JFile("" + path).getAbsolutePath();
}

/* THE MESSAGE IS A TEXT AREA, the one text here that can be selected: a copy
 * can fail, when another program holds the clipboard, and the operator can still
 * take the message by hand. It is laid out at its real width before its height
 * is read, because a wrapped text area's height depends on its width, and its
 * caret goes to the top, so the screen does not open scrolled to its end.
 */
function RenderAgent() {
	var a = manifest.agent;
	var avail = ContentWidth();
	var guide = AgentGuide();
	if (guide === null) { ScreenHeader(["Home"], a.title, "Run Help > Update to restore its guide"); return; }
	var message = AgentMessage(guide);

	ScreenHeader(["Home", a.label], a.title, "");
	for (var i = 0; i < a.notes.length; i++) {
		contentPanel.add(Gap(8));
		// Short of the full width: on a scaled screen a line that just fits is
		// drawn a little wider than it was measured, and loses its last letter
		contentPanel.add(TextLabel(Escape(a.notes[i]), avail - 16, Face(14), 0x333333));
	}

	var inner = avail - 2 - 36;
	var area = new Swing.JTextArea();
	area.setText(message);
	area.setEditable(false);
	area.setLineWrap(true);
	area.setWrapStyleWord(true);
	area.setFont(Face(14));
	area.setForeground(Rgb(INK));
	area.setBackground(Rgb(CARD));
	area.setBorder(Swing.BorderFactory.createEmptyBorder(0, 0, 0, 0));
	area.setCaretPosition(0);
	area.setSize(new Awt.Dimension(inner, 2000));
	var panel = new Swing.JPanel(new Awt.BorderLayout(0, 0));
	panel.setBackground(Rgb(CARD));
	panel.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	panel.setBorder(Swing.BorderFactory.createCompoundBorder(
		Swing.BorderFactory.createLineBorder(Rgb(FRAME), 1),
		Swing.BorderFactory.createEmptyBorder(14, 18, 16, 18)));
	panel.add(area, Awt.BorderLayout.CENTER);
	var h = area.getPreferredSize().height + 2 + 30;
	panel.setPreferredSize(new Awt.Dimension(avail, h));
	panel.setMaximumSize(new Awt.Dimension(avail, h));
	contentPanel.add(Gap(14));
	contentPanel.add(panel);

	var said = new Swing.JLabel(" ");
	said.setFont(Face(14));
	said.setForeground(Rgb(SOFT));
	said.setIconTextGap(6);
	var b = GreyButton("<b>" + Escape(a.copy) + "</b>", true);
	b.addActionListener(OnPress(function () {
		var done = CopyText(message);
		said.setText(done ? a.copied : a.notCopied);
		said.setIcon(done ? MarkIcon("done", 16) : null);
	}));
	var row = new Swing.JPanel(new Awt.BorderLayout(12, 0));
	row.setOpaque(false);
	row.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	row.add(b, Awt.BorderLayout.WEST);
	row.add(said, Awt.BorderLayout.CENTER);
	row.setMaximumSize(new Awt.Dimension(avail, row.getPreferredSize().height));
	contentPanel.add(Gap(14));
	contentPanel.add(row);
}

// Whether it was copied. setContents throws while another program holds the
// clipboard.
function CopyText(text) {
	try {
		SystemClipboard().setContents(new Awt.datatransfer.StringSelection("" + text), null);
		return true;
	} catch (e) {
		return false;
	}
}

function SystemClipboard() {
	return Awt.Toolkit.getDefaultToolkit().getSystemClipboard();
}

// ===========================================================================
// screen: a group's steps
// ===========================================================================

function RenderGroup(screen) {
	var group = screen.group;
	ScreenHeader(["Home", group.branch !== null ? SECTION_SEGMENT : SECTION_MEASURE],
		group.label, group.note ? group.note : "");
	contentPanel.add(Gap(16));
	if (group.ordered === true) {
		RenderSteps(group);
		if (group.installs) {
			contentPanel.add(Gap(16));
			contentPanel.add(InstallTools(group, ContentWidth()));
		}
	} else if (group.dataTypes && group.dataTypes.length > 0) {
		var found = DataTypesFound(group);
		var type = ShownDataType(screen, found);
		contentPanel.add(DataTypeBar(screen, type, found));
		if (!found[type.id] && ExperimentRoot() !== "") {
			contentPanel.add(Gap(8));
			contentPanel.add(TextLabel(Tag(type.none, AMBER_INK, NEEDS_BG), ContentWidth(), Face(14), INK));
		}
		contentPanel.add(Gap(12));
		RenderSectioned(group.measures, function (m, w) { return MeasureCard(group, m, type, w); });
	} else {
		RenderSections(group, group.entries);
	}
}

/* THE TYPE OF DATA CHOOSES THE PROGRAM, in Measurement selection and in
 * External programs: Single slice, Z-stacks, T-series and Z-stacks +
 * T-series. A row of equal buttons, one
 * per manifest `dataTypes` entry, the chosen one
 * pale blue with a blue edge and blue words, as the options sheet draws a
 * chosen button (a blue overlay on a grey button, not a solid
 * blue one). A type is available when the experiment
 * has selections of it (DataTypesFound): unavailable, its button is greyed,
 * and a press says its `none` and changes nothing. The choice is the screen's
 * own state, `screen.data`, so Back from an Info screen returns to it, a
 * press changes this screen alone, and a screen opened afresh starts on the
 * default, or on the type carried from the screen whose bar opened it
 * (BarredScreen). Pressing a type redraws the screen in place rather than
 * navigating, so Back leaves the screen, not the last type.
 */
var TYPE_GAP = 6;

function DataTypeBar(screen, shown, found) {
	var avail = ContentWidth();
	var types = screen.group.dataTypes;
	var bar = new Swing.JPanel(new Awt.GridLayout(1, types.length, TYPE_GAP, 0));
	bar.setOpaque(false);
	bar.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	for (var i = 0; i < types.length; i++) {
		bar.add(DataTypeButton(screen, types[i], types[i] === shown, found[types[i].id] === true));
	}
	var h = bar.getPreferredSize().height;
	bar.setPreferredSize(new Awt.Dimension(avail, h));
	bar.setMaximumSize(new Awt.Dimension(avail, h));
	return bar;
}

/* The chosen type is drawn chosen whether or not it has selections: with none of any
 * type it is still the type whose programs the cards run, and the amber tag
 * under the bar says it has none. The chosen one's edge is a pixel wider
 * and its padding a pixel less, so the four are one size.
 */
function DataTypeButton(screen, type, on, can) {
	var b = GreyButton("<b>" + Escape(type.label) + "</b>", can || on);
	var pad = Swing.BorderFactory.createEmptyBorder(7, 8, 7, 8);
	if (on) {
		// Chosen as the options sheet draws a chosen button: pale blue, blue
		// words, a blue edge one pixel wider and the padding one less, so it
		// stays the size of the others
		b.setBackground(Rgb(PICKED));
		b.setBorder(Swing.BorderFactory.createCompoundBorder(
			Swing.BorderFactory.createLineBorder(Rgb(BLUE), 2),
			Swing.BorderFactory.createEmptyBorder(6, 7, 6, 7)));
		b.setCursor(Awt.Cursor.getPredefinedCursor(Awt.Cursor.DEFAULT_CURSOR));
		b.setText("<html><font color='" + Hex(BLUE) + "'><b>" + Escape(type.label) + "</b></font></html>");
	} else if (can) {
		b.setBorder(Swing.BorderFactory.createCompoundBorder(
			Swing.BorderFactory.createLineBorder(Rgb(EDGE), 1), pad));
		b.addActionListener(OnPress(function () {
			screen.data = type.id;
			ReadState();
			Render();
		}));
	} else {
		b.setBorder(Swing.BorderFactory.createCompoundBorder(
			Swing.BorderFactory.createLineBorder(Rgb(FRAME), 1), pad));
		b.setToolTipText("" + type.none);
		b.addActionListener(OnPress(function () { IJ.showMessage("FluoroMAP", "" + type.none); }));
	}
	return b;
}

/* The type showing: the one chosen, while it has selections; else the first,
 * the default, when it has them; else the first that has them; else the
 * first. So Single slice is the default on every experiment that holds
 * single-slice selections, and an experiment of time series alone opens on
 * its own type.
 */
function ShownDataType(screen, found) {
	var types = screen.group.dataTypes;
	for (var i = 0; i < types.length; i++) {
		if (types[i].id === screen.data && found[types[i].id] === true) return types[i];
	}
	if (found[types[0].id] === true) return types[0];
	for (var j = 0; j < types.length; j++) {
		if (found[types[j].id] === true) return types[j];
	}
	return types[0];
}

/* WHICH TYPES THE EXPERIMENT HAS SELECTIONS OF, read from the disk on every
 * render, never from the config: { <type id>: true or false }. A type is
 * there when a condition folder of the measurement root (MeasuredRoot, where
 * the routines walk) holds one of its `folders` with a selection in it. The
 * condition folders are the ones MeasuredRoot reads: dot folders, the
 * documentation folder and a results folder are none. All false with no
 * experiment chosen.
 */
function DataTypesFound(group) {
	var found = {};
	var types = group.dataTypes;
	var folders = [];
	for (var t = 0; t < types.length; t++) {
		found[types[t].id] = false;
		folders = folders.concat(types[t].folders);
	}
	var root = ExperimentRoot();
	if (root === "") return found;
	var held = FoldersHolding(MeasuredRoot(root), folders);
	for (var k = 0; k < types.length; k++) {
		for (var f = 0; f < types[k].folders.length; f++) {
			if (held["" + types[k].folders[f]] === true) found[types[k].id] = true;
		}
	}
	return found;
}

/* Which of these selection folders hold a selection in some condition folder
 * of dir, a measurement root: { <folder>: true }, a folder with none left out.
 * Repeat analysis asks it too, for the folder each measurement reads.
 */
function FoldersHolding(dir, folders) {
	var held = {};
	var subs = new JFile(dir).listFiles();
	if (subs === null) return held;
	for (var i = 0; i < subs.length; i++) {
		if (!subs[i].isDirectory()) continue;
		var name = "" + subs[i].getName();
		//No condition: a dot folder, the documentation or a results folder, a
		//measurement's own folder, an app's saved results
		if (name.charAt(0) === "." || /^_?fluoromap (documentation$|results)|^_measurement - |^_results - /i.test(name)) continue;
		for (var f = 0; f < folders.length; f++) {
			var folder = "" + folders[f];
			if (held[folder] !== true && HoldsSelection(new JFile(subs[i], folder))) held[folder] = true;
		}
	}
	return held;
}

/* True when the folder holds a selection file, a .zip or an older .tif, the
 * measurement block's IsSelectionFile, a dot file never. Read through a
 * directory stream that stops at the first, so a folder of thousands of
 * selections costs one name.
 */
function HoldsSelection(dir) {
	if (!dir.isDirectory()) return false;
	var stream = null;
	try {
		stream = Packages.java.nio.file.Files.newDirectoryStream(dir.toPath());
		var it = stream.iterator();
		while (it.hasNext()) {
			var name = ("" + it.next().getFileName()).toLowerCase();
			if (name.charAt(0) === ".") continue;
			if (/\.(zip|tif)$/.test(name)) return true;
		}
		return false;
	} catch (e) {
		return false;
	} finally {
		if (stream !== null) stream.close();
	}
}

/* ONE MEASURE'S CARD ON ONE TYPE. With a program for the type, the card runs
 * it: the measure's label, the program's blurb, the program's Info. Without
 * one it is greyed and runs nothing: "Not built yet" when the type is in the
 * measure's `planned`, "Not for <type>" otherwise, and its Info lists the
 * types the measure runs on (MeasureInfo).
 */
function MeasureCard(group, measure, type, width) {
	var entry = MeasureEntry(group, measure.id, type.id);
	if (entry !== null) {
		var kind = IsTracked(group, entry) ? MarkKind(group, entry) : "none";
		return Card({
			width: width,
			// A measure's needs: the amber tag after its label (the 2D
			// colocalization example's Needs CellProfiler)
			html: CardHtml({ title: measure.label, sub: entry.blurb,
			                 tag: measure.needs ? Tag(measure.needs, AMBER_INK, NEEDS_BG) : null }),
			font: Face(14),
			mark: (kind !== "none") ? kind : null,
			edge: (kind === "progress") ? AMBER : FRAME,
			info: { kind: "entry", entry: entry, group: group },
			listener: MakeRunListener(entry)
		});
	}
	var planned = Planned(measure, type.id);
	var said = planned
		? measure.label + " is not built yet for " + type.label + "."
		: measure.label + " does not run on " + type.label + ".";
	var info = { kind: "entry", entry: MeasureInfo(group, measure), group: group };
	var press = OnPress(function () { IJ.showMessage("FluoroMAP", said); });
	var card = Card({
		width: width,
		html: GreyedHtml(measure.label, planned ? "Not built yet" : "Not for " + type.label),
		font: Face(14),
		info: info,
		listener: press
	});
	// As tall as a card that runs, so no card moves when the type changes
	EqualHeights([card, Card({ width: width, html: CardHtml({ title: measure.label, sub: measure.blurb }),
		font: Face(14), info: info, listener: press })]);
	return card;
}

// The entry that is the measure's program for the type, or null
function MeasureEntry(group, measureId, typeId) {
	for (var i = 0; i < group.entries.length; i++) {
		var e = group.entries[i];
		if (e.measure === measureId && e.data === typeId) return e;
	}
	return null;
}

function Planned(measure, typeId) {
	var p = measure.planned ? measure.planned : [];
	for (var i = 0; i < p.length; i++) {
		if (p[i] === typeId) return true;
	}
	return false;
}

/* A greyed card's Info, as an entry for RenderEntry: the measure's label and
 * blurb, its `detail` when it has one (cp_measure's, before its programs are
 * built), then the types it runs on, each with its program's name, the types
 * it is still to be built for, and the types it does not apply to.
 */
function MeasureInfo(group, measure) {
	var built = [], planned = [], not = [];
	var types = group.dataTypes;
	for (var i = 0; i < types.length; i++) {
		var e = MeasureEntry(group, measure.id, types[i].id);
		if (e !== null) built.push("- " + types[i].label + ": " + e.label);
		else if (Planned(measure, types[i].id)) planned.push("- " + types[i].label);
		else not.push("- " + types[i].label);
	}
	var lines = measure.detail ? measure.detail.slice(0) : [];
	if (built.length > 0) lines = lines.concat(lines.length > 0 ? [""] : [], ["## Runs on"], built);
	if (planned.length > 0) lines = lines.concat(lines.length > 0 ? [""] : [], ["## Not built yet"], planned);
	if (not.length > 0) lines = lines.concat(lines.length > 0 ? [""] : [], ["## Does not apply to"], not);
	return { id: "measure-" + measure.id, label: measure.label, blurb: measure.blurb, detail: lines };
}

// A card that runs nothing: its label greyed, a grey tag on the line under it.
// Its description is in its Info (MeasureInfo)
function GreyedHtml(label, tag) {
	return "<span style='color:" + Hex(MUTED) + "'><b>" + Escape(label) + "</b></span>"
	     + "<br>" + Tag(tag, SOFT, GREY);
}

/* AN ORDERED GROUP IS A LINE OF STEPS (without Required and Blinded tags and
 * without a Run
 * arrow on each card). Each step's mark sits on a line down the left.
 */
var STEP_GAP = 10;          // between two rows of the line

function RenderSteps(group) {
	var avail = ContentWidth();

	var shown = [];
	for (var i = 0; i < group.entries.length; i++) {
		var E = group.entries[i];
		// A hidden step is on the line for next and straightOn alone: never drawn
		if (E.hidden !== true) shown.push(E);
	}

	for (var r = 0; r < shown.length; r++) {
		var first = (r === 0);
		var last  = (r === shown.length - 1);
		contentPanel.add(shown[r].choices ? ChoiceRow(group, shown[r], avail, first, last)
			: StepRow(group, shown[r], avail, first, last));
	}

	if (AnyTracked(group)) {
		contentPanel.add(Gap(14));
		contentPanel.add(MarkLegend(avail));
	}
}

/* ONE STEP ON THE LINE. MakeRunListener is a FACTORY: a closure reading a loop
 * variable directly would give every card the LAST entry of the loop - one
 * shared binding, captured by reference. Every card would work, and every one
 * would run the wrong macro.
 */
function StepRow(group, entry, avail, first, last) {
	var kind  = MarkKind(group, entry);
	var cardW = avail - GUTTER_W - 10;
	var card  = Card({
		width: cardW,
		html: StepHtml(entry, kind),
		edge: (kind === "progress") ? AMBER : FRAME,
		info: { kind: "entry", entry: entry, group: group },
		listener: MakeRunListener(entry)
	});
	var h   = card.getPreferredSize().height;
	var gap = last ? 0 : STEP_GAP;
	return LineRow(GutterIcon(kind, h + gap, Math.round(h / 2), first, last),
		MarkTip(kind), card, gap, avail);
}

/* A STEP WITH CHOICES: its name and line, then one card per choice side by side
 * in the manifest's order, then a line under them. NO CHOICE IS THE DEFAULT
 * (Cellpose's models): every card has the same blue edge,
 * none is tagged, and none is on Enter, so a person always clicks one. A card
 * runs the step with its id (choicePick, HandoffSet). The mark on the line is
 * the step's own (MarkKind), as StepRow's is. In a group with `installs` a
 * tag after each card's title says what its choice runs on (InstallTag).
 */
function ChoiceRow(group, entry, avail, first, last) {
	var kind = MarkKind(group, entry);
	var boxW = avail - GUTTER_W - 10;
	var box = new Swing.JPanel();
	box.setLayout(new Swing.BoxLayout(box, Swing.BoxLayout.Y_AXIS));
	box.setBackground(Rgb(0xFFFFFF));
	box.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	box.setBorder(Swing.BorderFactory.createCompoundBorder(
		Swing.BorderFactory.createLineBorder(Rgb(kind === "progress" ? AMBER : FRAME), 1),
		Swing.BorderFactory.createEmptyBorder(10, 14, 12, 14)));
	var inner = boxW - 2 - 28;
	box.add(TextLabel("<b>" + Escape(entry.label) + "</b>", inner, Face(16), INK));
	box.add(Gap(3));
	box.add(TextLabel(Escape(entry.blurb), inner, Face(14), SOFT));
	box.add(Gap(10));
	var n = entry.choices.length;
	var row = new Swing.JPanel(new Awt.GridLayout(1, n, 10, 0));
	row.setOpaque(false);
	row.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	var cw = Math.floor((inner - 10 * (n - 1)) / n);
	for (var k = 0; k < n; k++) {
		var runsOn = InstallTag(group, entry.choices[k].id);
		row.add(Card({
			width: cw,
			html: CardHtml({ title: entry.choices[k].label, tag: runsOn.tag, sub: entry.choices[k].note }),
			tip: runsOn.tip,
			edge: BLUE,
			listener: MakeChoiceListener(entry, entry.choices[k].id)
		}));
	}
	var rh = row.getPreferredSize().height;
	row.setPreferredSize(new Awt.Dimension(inner, rh));
	row.setMaximumSize(new Awt.Dimension(inner, rh));
	box.add(row);
	if (kind === "progress") {
		box.add(Gap(6));
		box.add(TextLabel("<b>" + MarkTip("progress") + "</b>", inner, Face(13), AMBER_INK));
	}
	var h = box.getPreferredSize().height;
	box.setPreferredSize(new Awt.Dimension(boxW, h));
	box.setMaximumSize(new Awt.Dimension(boxW, h));
	var gap = last ? 0 : STEP_GAP;
	return LineRow(GutterIcon(kind, h + gap, Math.round(h / 2), first, last),
		MarkTip(kind), box, gap, avail);
}

// A FACTORY, as MakeRunListener is: a closure on the loop's variable would give
// every card the last choice
function MakeChoiceListener(entry, id) {
	return new Awt.event.ActionListener({
		actionPerformed: function (e) {
			choicePick = "" + id;
			try { RunEntry(entry); } finally { choicePick = ""; }
		}
	});
}

function LineRow(icon, tip, body, gapBelow, avail) {
	var row = new Swing.JPanel(new Awt.BorderLayout(10, 0));
	row.setOpaque(false);
	row.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);

	var gutter = new Swing.JLabel(icon);
	gutter.setVerticalAlignment(Swing.SwingConstants.TOP);
	if (tip !== null) gutter.setToolTipText(tip);
	row.add(gutter, Awt.BorderLayout.WEST);

	var col = new Swing.JPanel();
	col.setLayout(new Swing.BoxLayout(col, Swing.BoxLayout.Y_AXIS));
	col.setOpaque(false);
	col.add(body);
	if (gapBelow > 0) col.add(Gap(gapBelow));
	row.add(col, Awt.BorderLayout.CENTER);

	var h = row.getPreferredSize().height;
	row.setPreferredSize(new Awt.Dimension(avail, h));
	row.setMaximumSize(new Awt.Dimension(avail, h));
	return row;
}

/* A step's label: its name, an Optional tag where the manifest says so, its
 * line, and a line in amber while it is started and not finished - the one
 * state whose mark does not explain itself.
 */
function StepHtml(entry, kind) {
	return CardHtml({
		title: entry.label,
		tag:  entry.optional ? Tag("Optional", SOFT, GREY) : null,
		sub:  entry.blurb,
		foot: (kind === "progress")
			? "<span style='font-size:80%;color:" + Hex(AMBER_INK) + "'><b>"
			  + MarkTip("progress") + "</b></span>"
			: null
	});
}

function AnyTracked(group) {
	for (var i = 0; i < group.entries.length; i++) {
		if (IsTracked(group, group.entries[i])) return true;
	}
	return false;
}

// The three marks a tracked group can show, and what each means
function MarkLegend(avail) {
	var row = new Swing.JPanel(new Awt.FlowLayout(Awt.FlowLayout.LEFT, 0, 0));
	row.setOpaque(false);
	row.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	row.setBorder(Swing.BorderFactory.createEmptyBorder(0, GUTTER_W + 10, 0, 0));
	var items = [["done", "Already run"], ["progress", "Started, not finished"], ["todo", "Not run yet"]];
	for (var i = 0; i < items.length; i++) {
		if (i > 0) row.add(Swing.Box.createHorizontalStrut(18));
		var l = new Swing.JLabel(items[i][1], MarkIcon(items[i][0], 14), Swing.SwingConstants.LEFT);
		l.setFont(Face(12));
		l.setForeground(Rgb(SOFT));
		l.setIconTextGap(6);
		row.add(l);
	}
	var h = row.getPreferredSize().height;
	row.setPreferredSize(new Awt.Dimension(avail, h));
	row.setMaximumSize(new Awt.Dimension(avail, h));
	return row;
}

/* AN UNORDERED GROUP - the measurement routines - IS A GRID. Three
 * cards a row inside each section's frame, so a whole set
 * of routines fits on the screen at once; no line, since the routines are
 * independent, not steps.
 * `entries` is the group's entries. A section's `sectionNeeds` - what it
 * needs that an ordinary experiment does not have - is a tag on its heading.
 *
 * A heading is emitted when the section CHANGES, not once per distinct value,
 * so entries sharing a section must sit together in the manifest. Splitting them
 * repeats the heading rather than erroring - which is why the manifest says so
 * beside the field.
 */
var GRID_GAP  = 8;
var GRID_COLS = 3;

function RenderSections(group, entries) {
	RenderSectioned(entries, function (e, w) { return GridCard(group, e, w); }, group);
}

/* The headings and grids for `items`, each item's card from make(item, width):
 * a group's entries (GridCard), or a group's measures on one type of data
 * (MeasureCard). `group` carries the sectionNotes and sectionNeeds, when the
 * items are its entries.
 */
function RenderSectioned(items, make, group) {
	var avail = ContentWidth();
	var i = 0;
	var first = true;
	while (i < items.length) {
		var section = items[i].section ? items[i].section : null;
		var run = [];
		while (i < items.length
		       && (items[i].section ? items[i].section : null) === section) {
			run.push(items[i]);
			i++;
		}

		if (!first) contentPanel.add(Gap(12));
		first = false;

		if (section === null) {
			contentPanel.add(CardGrid(run, make, avail));
		} else {
			var note  = (group && group.sectionNotes) ? group.sectionNotes[section] : null;
			var needs = (group && group.sectionNeeds) ? group.sectionNeeds[section] : null;
			var s = Section(section, note, avail, needs);
			s.panel.add(CardGrid(run, make, s.width));
			contentPanel.add(CloseSection(s, avail));
		}
	}
}

/* Rows of GRID_COLS, each row as tall as its tallest card. A last row with
 * fewer keeps the columns' width rather than stretching across the row, so the
 * columns read as columns.
 */
function CardGrid(items, make, width) {
	var colW = Math.floor((width - GRID_GAP * (GRID_COLS - 1)) / GRID_COLS);
	var grid = new Swing.JPanel();
	grid.setLayout(new Swing.BoxLayout(grid, Swing.BoxLayout.Y_AXIS));
	grid.setOpaque(false);
	grid.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);

	for (var i = 0; i < items.length; i += GRID_COLS) {
		if (i > 0) grid.add(Gap(GRID_GAP));
		var row = new Swing.JPanel();
		row.setLayout(new Swing.BoxLayout(row, Swing.BoxLayout.X_AXIS));
		row.setOpaque(false);
		row.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
		var cards = [];
		for (var c = i; c < Math.min(i + GRID_COLS, items.length); c++) cards.push(make(items[c], colW));
		EqualHeights(cards);
		for (var d = 0; d < cards.length; d++) {
			if (d > 0) row.add(Swing.Box.createHorizontalStrut(GRID_GAP));
			row.add(cards[d]);
		}
		row.add(Swing.Box.createHorizontalGlue());
		var h = row.getPreferredSize().height;
		row.setPreferredSize(new Awt.Dimension(width, h));
		row.setMaximumSize(new Awt.Dimension(width, h));
		grid.add(row);
	}

	var gh = grid.getPreferredSize().height;
	grid.setPreferredSize(new Awt.Dimension(width, gh));
	grid.setMaximumSize(new Awt.Dimension(width, gh));
	return grid;
}

// A routine's card. A tracked one (entry.staged) carries its mark before its
// title, where the mockup had a run arrow; the rest carry nothing there.
function GridCard(group, entry, width) {
	var kind = IsTracked(group, entry) ? MarkKind(group, entry) : "none";
	return Card({
		width: width,
		html: StepHtml(entry, kind),
		font: Face(14),
		mark: (kind !== "none") ? kind : null,
		edge: (kind === "progress") ? AMBER : FRAME,
		info: { kind: "entry", entry: entry, group: group },
		listener: MakeRunListener(entry)
	});
}

// Gives every card the tallest one's height, so a row reads as one row
function EqualHeights(cards) {
	var h = 0;
	for (var i = 0; i < cards.length; i++) h = Math.max(h, cards[i].getPreferredSize().height);
	for (var j = 0; j < cards.length; j++) {
		var w = cards[j].getPreferredSize().width;
		cards[j].setPreferredSize(new Awt.Dimension(w, h));
		cards[j].setMaximumSize(new Awt.Dimension(w, h));
	}
}

function MakeRunListener(entry) {
	return new Awt.event.ActionListener({
		actionPerformed: function (e) { RunEntry(entry); }
	});
}

/* False whenever the experiment cannot be read, so an unconfigured install shows
 * a clean list rather than claiming everything is unfinished. RecordStageCount
 * CLEARS every key after the one it writes, so re-running an early stage
 * un-ticks everything downstream without this knowing about pipeline order.
 */
function HasRun(entry) {
	if (ExperimentRoot() === "") return false;
	if (entry.writesStage) return stageCount[entry.writesStage] !== undefined;
	if (entry.result)      return ResultExists(MeasuredRoot(ExperimentRoot()), "" + entry.result);
	return false;
}

/* An entry's result under the results root. One led by "<condition>/" is
 * written in each condition (the CellProfiler export's CellProfiler Images/),
 * so it is there when any folder of the results root holds the rest: read at
 * the root, as every other result is, its done mark could never appear.
 */
var PER_CONDITION = "<condition>/";

function ResultExists(root, result) {
	if (result.indexOf(PER_CONDITION) !== 0) return new JFile(root + result).exists();
	var rest = result.substring(PER_CONDITION.length);
	var subs = new JFile(root).listFiles();
	if (subs === null) return false;
	for (var i = 0; i < subs.length; i++) {
		if (!subs[i].isDirectory()) continue;
		if (new JFile(subs[i], rest).exists()) return true;
	}
	return false;
}

/* STARTED AND NOT FINISHED: the entry's progressFile is on disk. A sidecar is
 * deleted as its stage finishes, so while it exists the stage is part way
 * through, even over a stage count left by an earlier finished run. See
 * progressFile in the manifest.
 *
 * Read fresh on every render rather than in ReadState: it is one exists() per
 * tracked entry, and the files come and go while a program runs.
 */
function InProgress(entry) {
	if (!entry.progressFile) return false;
	var root = ExperimentRoot();
	if (root === "") return false;
	if (!new JFile(ResultsRoot(root) + DOC_REL + entry.progressFile).exists()) return false;
	return true;
}

// ===========================================================================
// screen: one step
// ===========================================================================

/* ONE STEP'S INFO.
 * Under the title, where the step sits and what state it is in; then its one
 * line; then the manifest's account, set as text to read (InfoHtml).
 *
 * NO RUN BUTTON HERE. This screen explains; the group screen runs. One button
 * per action, in one place. NOR A HUB BUTTON: the Hub is
 * in the footer of every screen. A per-step tutorial, entry.helpUrl, is the one
 * button an Info screen can carry.
 */
function RenderEntry(entry, group) {
	var avail = ContentWidth();
	ScreenHeader(["Home", group.label, "Info"], entry.label, "");

	var facts = StepFacts(group, entry, avail);
	if (facts !== null) {
		contentPanel.add(Gap(6));
		contentPanel.add(facts);
	}
	contentPanel.add(Gap(8));
	contentPanel.add(TextLabel(StepSummary(entry), avail, Face(14), 0x333333));
	contentPanel.add(Gap(14));
	contentPanel.add(ReadingPanel(entry.detail, avail));

	if (entry.helpUrl) {
		var help = { id: "help-" + entry.id, url: entry.helpUrl };
		var label = "<b>" + Escape(entry.helpLabel ? entry.helpLabel : "Watch the tutorial") + "</b>";
		if (entry.helpBlurb) label += "&#160;&#160;<font color='" + Hex(SOFT) + "'>"
		                            + Escape(entry.helpBlurb) + "</font>";
		var b = GreyButton(label, true);
		b.setIcon(GlyphIcon("browser", INK));
		b.setHorizontalTextPosition(Swing.SwingConstants.LEFT);
		b.setIconTextGap(8);
		b.addActionListener(OnPress(function () { OpenLink(help); }));
		var row = new Swing.JPanel(new Awt.FlowLayout(Awt.FlowLayout.LEFT, 0, 0));
		row.setOpaque(false);
		row.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
		row.add(b);
		row.setMaximumSize(new Awt.Dimension(avail, row.getPreferredSize().height));
		contentPanel.add(Gap(14));
		contentPanel.add(row);
	}
}

function StepSummary(entry) {
	return Escape(entry.blurb);
}

/* The line under a step's title: its place on the line - "Step 2 of 4" -
 * Optional where the manifest says so, and for a tracked step its mark and what the mark
 * means. null for a step with none of these: an untracked measurement routine.
 */
function StepFacts(group, entry, avail) {
	var words = [];
	if (group.ordered === true) {
		var n = 0, k = 0;
		for (var i = 0; i < group.entries.length; i++) {
			// Cellpose's Segmentation, run by itself and never shown
			if (group.entries[i].hidden === true) continue;
			n++;
			if (group.entries[i] === entry) k = n;
		}
		words.push("Step " + k + " of " + n);
	}
	if (entry.optional) words.push("Optional");
	var kind = IsTracked(group, entry) ? MarkKind(group, entry) : null;
	if (words.length === 0 && kind === null) return null;

	var row = new Swing.JPanel(new Awt.FlowLayout(Awt.FlowLayout.LEFT, 0, 0));
	row.setOpaque(false);
	row.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	if (words.length > 0) {
		var text = new Swing.JLabel(words.join("   |   "));
		text.setFont(Face(13));
		text.setForeground(Rgb(SOFT));
		row.add(text);
	}
	if (kind !== null) {
		if (words.length > 0) row.add(Swing.Box.createHorizontalStrut(16));
		var said = (kind === "done" || kind === "progress") ? MarkTip(kind) : "Not run yet for this experiment";
		var state = new Swing.JLabel(said, MarkIcon(kind, 16), Swing.SwingConstants.LEFT);
		state.setFont(Face(13));
		state.setForeground(Rgb(SOFT));
		state.setIconTextGap(6);
		row.add(state);
	}
	row.setMaximumSize(new Awt.Dimension(avail, row.getPreferredSize().height));
	return row;
}

// ===========================================================================
// running
// ===========================================================================

// carried: what the step before said, when it went straight on into this one
// (CarryTake); absent from a press on a card. true when the macro's thread was
// started, false when it was refused (said why) or the entry is external:
// Repeat analysis stops its chain on false rather than wait for an ending
// that will not come.
function RunEntry(entry, carried) {
	// The guard is on the flag, not on a disabled button: navigating to another
	// step would have given you a fresh, enabled Run button otherwise.
	if (busy) {
		IJ.error("FluoroMAP", "Another step is still running.\n\n"
		         + "Wait for it to finish before starting another. "
		         + "The bottom of the menu window shows which step it is.");
		return false;
	}
	if (RefuseRunning("starting another step", true)) return false;

	if (IsExternal(entry)) { RunExternal(entry); return false; }

	var path = ROOT + entry.file;
	if (!new JFile(path).exists()) {
		IJ.error("FluoroMAP", "The program for this step is missing:\n\n"
		         + path + "\n\nThe installation is incomplete. Update FluoroMAP, then start the step again.");
		return false;
	}

	SetBusy(true, entry.label);

	// What the program's end-of-run window offers next - see HandoffSet
	HandoffSet(entry, carried);

	/* The crash marker goes down BEFORE the thread starts, and comes up in that
	 * thread's `finally`. Written here rather than inside the runnable so that a
	 * failure to write cannot leave a thread running with no marker - the wrong
	 * way round for a file whose whole job is to outlive a crash. See MarkerPath.
	 *
	 * Only macro entries are marked. An external program is another process; if
	 * ImageJ dies while CellProfiler is open, CellProfiler is unaffected and
	 * there is nothing here to resume.
	 */
	MarkerWrite(entry);
	RunningSet(entry);

	ClearGlobalScale();
	ConsoleSilence();           // again, in case something gave it back since

	// ON ITS OWN THREAD, ALWAYS. Called straight from this callback the macro
	// would own the EDT until it finished, freezing this window and deadlocking
	// any dialog the macro itself opens - measured.
	new JThread(new JRunly({
		run: function () {
			var proceed = "";
			var carry = "";
			/* THE CLEAR IS IN A `finally`. It used to sit after the call, so a macro
			 * that threw left busy true for the rest of the session - every Run button
			 * refusing, and a "Running ..." label that never went away.
			 *
			 * The return value is not read: it cannot distinguish a deliberate exit()
			 * from an error, so no honest verdict could be built from it.
			 */
			try {
				/* THE ROOT GOES IN AS THE MACRO'S ARGUMENT. Cell separation loads its
				 * paintbrush from it, so the macro and the brush always come from the
				 * same tree; every other macro ignores it. Nothing else about the run
				 * changes: the interpreter only stores it for getArgument().
				 */
				IJ.runMacroFile(path, ROOT);
			} finally {
				/* FIRST in the finally, before anything that touches a widget.
				 * This is the line that makes the marker mean "interrupted"
				 * rather than "ran at some point": every ordinary end of a run
				 * passes through here, including an abort and an exception.
				 */
				MarkerClear();
				RunningClear();
				// Taken whatever happened, so no answer outlives its run
				proceed = HandoffTake();
				carry = CarryTake();
				// Back onto the EDT for anything that touches a widget.
				SwingU.invokeLater(new JRunly({
					run: function () {
						ReadState();
						SetBusy(false);
						AskInstalls();
						Render();
						/* A REPEAT'S STEP GOES BACK TO THE REPEAT, never to
						 * ProceedTo: it writes the step down and starts the
						 * next, or stops the chain when the program did not
						 * finish (Repeat analysis.js, StepEnded).
						 */
						if (RepeatOwnsStep()) {
							repeatModule.stepEnded(proceed, carry);
							return;
						}
						// LAST: the next step starts from an idle menu, through
						// the same RunEntry as a press on its card
						if (proceed !== "") ProceedTo(proceed, carry);
					}
				}));
			}
		}
	})).start();
	return true;
}

// ===========================================================================
// what a group's choices run on
// ===========================================================================
/* A GROUP WITH `installs` (Cellpose segmentation) says on
 * each choice's card what it runs on - the GPU, the CPU, not decided yet, not
 * installed - and has a button for each of its `tools` at the foot of its
 * screen. The words are the manifest's. The answer is the compiled helper's
 * that the programs themselves ask, by the tests a run makes, so a card cannot
 * say one thing and the run do another. It annotates, as the marks do: a helper
 * that cannot be reached costs the tag and refuses nothing.
 *
 * READ OFF THE EDT, whenever such a screen is come to and when a program or a
 * tool ends, since the first read asks Windows for the graphics cards
 * (nvidia-smi can take seconds). The screen draws at once with what was read
 * last, no tag on the first visit, and again only if the answer changed. Never
 * while a program runs.
 */
var installSaid = {};   // a group's id: { why, text, of: { a choice's id: [what, why] } }
var installAsk  = 0;    // counts the reads, so only the last one asked for is shown

function AskInstalls() {
	var top = navStack[navStack.length - 1];
	if (top.kind !== "group" || !top.group.installs || busy || RunningNow()) return;
	var group = top.group;
	var ask = ++installAsk;
	// Loaded here, on the EDT, so it is in the store before a card can be pressed
	var helper = HelperOf(group.installs.helper);
	if (helper.obj === null) {
		installSaid[group.id] = { why: helper.why, text: "", of: {} };
		return;
	}
	new JThread(new JRunly({
		run: function () {
			var said = ReadInstalls(group, helper.obj);
			SwingU.invokeLater(new JRunly({
				run: function () {
					if (ask !== installAsk) return;
					var had = installSaid[group.id];
					installSaid[group.id] = said;
					if (had && had.why === said.why && had.text === said.text) return;
					var now = navStack[navStack.length - 1];
					if (frame.isDisplayable() && now.kind === "group" && now.group === group) Render();
				}
			}));
		}
	})).start();
}

// The helper's answer for every choice in the group. Off the EDT: no widget here
function ReadInstalls(group, helper) {
	var said = { why: "", text: "", of: {} };
	try {
		for (var e = 0; e < group.entries.length; e++) {
			var choices = group.entries[e].choices;
			for (var k = 0; choices && k < choices.length; k++) {
				var a = "" + helper.answer("runs|" + ROOT + "|" + choices[k].id);
				var t = a.split("|");
				said.text += a + "\n";
				said.of[choices[k].id] = (t[0] === "OK") ? [t[1], t[2] === "-" ? "" : t[2]] : ["", t[1]];
			}
		}
	} catch (err) {
		said.why = "" + err;
	}
	return said;
}

// A card's tag, and its tooltip: the graphics card, or why it is the CPU
function InstallTag(group, id) {
	var said = installSaid[group.id];
	if (!group.installs || !said) return { tag: null, tip: null };
	var one = said.of[id];
	var words = one ? group.installs.says[one[0]] : null;
	var why = one ? one[1] : said.why;
	return {
		tag: Tag(words ? words : group.installs.unread, SOFT, GREY),
		tip: why === "" ? null : why.charAt(0).toUpperCase() + why.substring(1)
	};
}

/* THE COMPILED HELPER, loaded as the macros' CompiledLoad loads it: the one
 * instance in ImageJ's property store, under the key CompiledLoad gives it, so
 * the menu and the programs ask the same one and share its worker. Move one,
 * move the other. { obj, why }: obj null with why when it cannot be loaded.
 */
function HelperOf(h) {
	try {
		var path = ROOT + "Shared scripts/" + h.file;
		var stamp = ReadFile(ROOT + "Build.txt");
		stamp = (stamp === null) ? "" : stamp.replace(/^\s+|\s+$/g, "");
		var src = new JFile(path);
		var key = "jar " + (stamp !== "" ? stamp : path + " " + src.length() + " " + src.lastModified());
		var store = "fluoromap." + h.prop;
		var have = IJ.getProperty(store + ".obj");
		if (have !== null && ("" + IJ.getProperty(store + ".key")) === key) return { obj: have, why: "" };
		var loader = IJ.getClassLoader();
		var build = null;
		try { build = JClass.forName("FluoroMapBuild", true, loader); } catch (e0) {}
		if (build === null) return { obj: null, why: "FluoroMAP's helper file is not installed in this Fiji" };
		if (stamp !== "") {
			if (("" + build.getField("STAMP").get(null)) !== stamp)
				return { obj: null, why: "FluoroMAP's helper file is from another version" };
		} else if (("|" + build.getField("SOURCES").get(null) + "|").indexOf("|" + h.file + "=" + Sha256(path) + "|") < 0) {
			return { obj: null, why: h.file + " in this Fiji was not built from this repository" };
		}
		have = JClass.forName(h.cls, true, loader).newInstance();
		IJ.setProperty(store + ".obj", have);
		IJ.setProperty(store + ".key", key);
		return { obj: have, why: "" };
	} catch (e) {
		return { obj: null, why: "" + e };
	}
}

function Sha256(path) {
	var d = Packages.java.security.MessageDigest.getInstance("SHA-256").digest(
		Packages.java.nio.file.Files.readAllBytes(new JFile(path).toPath()));
	var h = "";
	for (var i = 0; i < d.length; i++) {
		var b = d[i] & 255;
		h += (b < 16 ? "0" : "") + b.toString(16);
	}
	return h;
}

// The group's buttons, level with the step cards, at the foot of its screen
function InstallTools(group, avail) {
	var row = new Swing.JPanel(new Awt.FlowLayout(Awt.FlowLayout.LEFT, 0, 0));
	row.setOpaque(false);
	row.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	row.setBorder(Swing.BorderFactory.createEmptyBorder(0, GUTTER_W + 10, 0, 0));
	for (var i = 0; i < group.installs.tools.length; i++) {
		var tool = group.installs.tools[i];
		if (i > 0) row.add(Swing.Box.createHorizontalStrut(10));
		var b = GreyButton("<b>" + Escape(tool.label) + "</b>", true);
		b.addActionListener(MakeToolListener(group, tool));
		row.add(b);
	}
	var h = row.getPreferredSize().height;
	row.setPreferredSize(new Awt.Dimension(avail, h));
	row.setMaximumSize(new Awt.Dimension(avail, h));
	return row;
}

// A FACTORY, as MakeRunListener is
function MakeToolListener(group, tool) {
	return OnPress(function () { RunTool(group, tool); });
}

/* A TOOL ASKS, THEN RUNS ITS COMMAND ON THE HELPER, off the EDT, as a step
 * runs: the menu covered, and RUNNING_KEY set, so no menu window starts a
 * program on what is being deleted. No crash marker: there is nothing to resume.
 * Its first word answered picks what to say after, from the tool's `says`, {}
 * standing for the answer's second; nothing for a word not there, since the
 * cards already show it.
 */
function RunTool(group, tool) {
	if (busy) return;
	if (RefuseRunning("starting another step")) return;
	var helper = HelperOf(group.installs.helper);
	if (helper.obj === null) {
		IJ.error("FluoroMAP", tool.label + " could not be started.\n\n" + helper.why);
		return;
	}
	if (!Sure(tool.ask)) return;

	SetBusy(true, tool.label);
	RunningSet(tool);
	new JThread(new JRunly({
		run: function () {
			var said = "ERROR|";
			try {
				said = "" + helper.obj.answer(tool.command);
			} catch (e) {
				said = "ERROR|" + e;
			} finally {
				RunningClear();
				SwingU.invokeLater(new JRunly({
					run: function () {
						SetBusy(false);
						AskInstalls();
						Render();
						var words = ToolWords(tool, said);
						if (words !== "") Swing.JOptionPane.showMessageDialog(frame, words,
							"FluoroMAP", Swing.JOptionPane.WARNING_MESSAGE);
					}
				}));
			}
		}
	})).start();
}

function ToolWords(tool, said) {
	var t = said.split("|");
	if (t[0] === "ERROR") return tool.label + " did not finish.\n\n" + said.substring(6);
	return tool.says[t[0]] ? tool.says[t[0]].join("\n").split("{}").join(t[1]) : "";
}

// Yes or No, with No on Enter and on the window's close: what these undo is not
// put back by a second press. A Java array, which both engines pass as Object[]
function Sure(lines) {
	var words = Packages.java.lang.reflect.Array.newInstance(JClass.forName("java.lang.Object"), 2);
	words[0] = "Yes";
	words[1] = "No";
	return Swing.JOptionPane.showOptionDialog(frame, lines.join("\n"), "FluoroMAP",
		Swing.JOptionPane.YES_NO_OPTION, Swing.JOptionPane.WARNING_MESSAGE, null, words, "No") === 0;
}

// ===========================================================================
// the end-of-run handoff
// ===========================================================================
/* A PROGRAM'S LAST WINDOW CAN START THE NEXT STEP (the end
 * of a program should feel like a pipeline). "Shared scripts/End of run.js" is
 * that window: Proceed to <step>, blue, and Accept and close.
 *
 * THE MENU STARTS THE NEXT STEP, NOT THE PROGRAM. A macro that ran the next
 * macro itself would run it inside its own run: this window would still say the
 * first program was running, the crash marker would name the wrong entry, and
 * the next macro would get no root. So the window only leaves the step's id
 * (PROCEED_KEY), and once the program has returned the menu goes there through
 * ProceedTo - RunEntry for a step, as if its card had been pressed.
 *
 * THE MANIFEST SAYS WHAT COMES NEXT: each entry's `next`. Handed to the program
 * before it starts (NEXT_KEY), with the later steps on its line for Setup's
 * map, and taken back in RunEntry's `finally` whatever happened - so a program
 * started from Fiji's own menu finds nothing, and offers no Proceed. Both keys
 * are ImageJ properties, IJ.setProperty with null to remove one [TESTED, rulebook,
 * Every eval("script") starts from nothing]. The format is in End of run.js.
 *
 * IT STAYS INSIDE THE RULE. It offers, it does not gate: Accept and close
 * costs nothing, and the step that starts checks its own inputs as always.
 *
 * PAST AN OPTIONAL STEP. When `next` is an entry marked
 * optional, a `past` line names what follows it, and the window offers both:
 * blue past the optional step, white to it, with no Accept and close.
 *
 * STRAIGHT ON (Image processing straight into
 * Segmentation). An entry with `straightOn` hands over `straight 1`, and its
 * end-of-run window goes on with no window at all: it leaves the step's id as
 * Proceed does, and its message in CARRY_KEY. CarryTake takes that with the
 * run, and the step it goes to is started with it in BEFORE_KEY, for its first
 * window to show; the run's `finally` removes it, so nothing outlives the run
 * it was meant for.
 */
var NEXT_KEY    = "FluoroMAP.next";
var PROCEED_KEY = "FluoroMAP.proceed";
var CARRY_KEY   = "FluoroMAP.carry";
var BEFORE_KEY  = "FluoroMAP.before";
/* A STEP WITH CHOICES (Cellpose segmentation's model cards) RUNS WITH THE ONE
 * PRESSED, its id in this property for the program to take (Image processing's
 * CellposeChoiceTake), set by HandoffSet only for that run and removed by
 * HandoffTake. choicePick holds the press between the card and RunEntry.
 */
var CHOICE_KEY  = "FluoroMAP.choice";
var choicePick  = "";

// The group holding an entry, or null
function GroupOf(entry) {
	for (var g = 0; g < manifest.groups.length; g++) {
		var entries = manifest.groups[g].entries;
		if (!entries) continue;
		for (var e = 0; e < entries.length; e++) {
			if (entries[e] === entry) return manifest.groups[g];
		}
	}
	return null;
}

function FindGroupById(id) {
	for (var g = 0; g < manifest.groups.length; g++) {
		if (manifest.groups[g].id === id) return manifest.groups[g];
	}
	return null;
}

function FindLinkById(id) {
	for (var l = 0; l < manifest.links.length; l++) {
		if (manifest.links[l].id === id) return manifest.links[l];
	}
	return null;
}

// What a `next` id is called on its button: an entry's label, a group's (its
// screen), or a link's (an analysis app). "" for an id that names nothing.
function NextLabel(id) {
	var entry = FindEntryById(id);
	if (entry !== null) return "" + entry.label;
	var group = FindGroupById(id);
	if (group !== null) return "" + group.label;
	var link = FindLinkById(id);
	if (link !== null) return "" + link.label;
	return "";
}

function EndOfRunHandoff(entry) {
	var lines = [];
	if (entry.next) {
		var label = NextLabel(entry.next);
		if (label !== "") lines.push("next\t" + entry.next + "\t" + label);
		if (label !== "" && entry.straightOn === true) lines.push("straight\t1");
		// An optional next (Quality check): the window offers what follows it too
		var nextEntry = FindEntryById(entry.next);
		if (nextEntry !== null && nextEntry.optional === true && nextEntry.next) {
			var pastLabel = NextLabel(nextEntry.next);
			if (pastLabel !== "") lines.push("past\t" + nextEntry.next + "\t" + pastLabel);
		}
	}
	var group = GroupOf(entry);
	// Setup's map: the steps after it in its group, for its end-of-run window
	if (group !== null && group.ordered === true) {
		var after = false;
		for (var e = 0; e < group.entries.length; e++) {
			var E = group.entries[e];
			if (after && E.hidden !== true) lines.push("step\t" + E.id + "\t" + E.label);
			if (E === entry) after = true;
		}
	}
	return lines.join("\n");
}

// Wrapped: a handoff that cannot be written costs the Proceed button and never
// the run. carried, when the step before went straight on into this one, is
// what it said; anything else leaves no BEFORE_KEY
function HandoffSet(entry, carried) {
	try {
		IJ.setProperty(PROCEED_KEY, null);
		IJ.setProperty(CARRY_KEY, null);
		IJ.setProperty(BEFORE_KEY, (typeof carried === "string" && carried !== "") ? carried : null);
		IJ.setProperty(NEXT_KEY, EndOfRunHandoff(entry));
		// A step with choices run with no press (a resume after a crash) hands on
		// "kept": the program goes on with the choice its run started with
		IJ.setProperty(CHOICE_KEY, entry.choices ? (choicePick !== "" ? choicePick : "kept") : null);
	} catch (e) {
	}
}

// The id the window left, or "", with both keys removed. Called from a
// `finally`, so it must not throw.
function HandoffTake() {
	var id = "";
	try {
		var v = IJ.getProperty(PROCEED_KEY);
		if (v !== null && typeof v !== "undefined") id = "" + v;
		IJ.setProperty(PROCEED_KEY, null);
		IJ.setProperty(NEXT_KEY, null);
		IJ.setProperty(CHOICE_KEY, null);
	} catch (e) {
	}
	return id;
}

// The message a straight-on ending left for the next step, or "", with it and
// this run's own BEFORE_KEY removed. Called from a `finally`, so it must not
// throw.
function CarryTake() {
	var text = "";
	try {
		var v = IJ.getProperty(CARRY_KEY);
		if (v !== null && typeof v !== "undefined") text = "" + v;
		IJ.setProperty(CARRY_KEY, null);
		IJ.setProperty(BEFORE_KEY, null);
	} catch (e) {
	}
	return text;
}

/* Where Proceed goes, on the EDT, once the program has returned. A step runs,
 * from its group's screen, with what the step before carried (CarryTake); a
 * group (Measurement selection) opens its screen; a link (Measurement
 * processing) opens its app. Nothing, if this window was closed while the
 * program ran.
 */
function ProceedTo(id, carried) {
	if (!frame.isDisplayable()) return;
	var entry = FindEntryById(id);
	// A step with choices is not run for the operator: its page opens, and a
	// card runs it (Setup's Proceed to Cellpose model)
	if (entry !== null && entry.choices) {
		ShowGroup(GroupOf(entry));
		frame.toFront();
		return;
	}
	if (entry !== null) {
		ShowGroup(GroupOf(entry));
		RunEntry(entry, carried);
		return;
	}
	var group = FindGroupById(id);
	if (group !== null) {
		ShowGroup(group);
		frame.toFront();
		return;
	}
	var link = FindLinkById(id);
	if (link !== null) OpenLink(link);
}

// A group's screen, unless it is already the one showing
function ShowGroup(group) {
	if (group === null) return;
	var top = navStack[navStack.length - 1];
	if (top && top.kind === "group" && top.group === group) return;
	Navigate({ kind: "group", group: group });
}

// ===========================================================================
// running an external program
// ===========================================================================

function IsExternal(entry) {
	return entry.kind === "external";
}

// First candidate that exists, or null. The caller names every path it tried:
// "CellProfiler is not installed" is useless to somebody who installed it
// somewhere the manifest does not list.
function ResolveProgram(entry) {
	var c = entry.program.candidates;
	for (var i = 0; i < c.length; i++) {
		if (new JFile(c[i]).exists()) return c[i];
	}
	return null;
}

/* String.replace with a string pattern treats $& and $' in the REPLACEMENT as
 * special. Paths are user-named and this is not worth being clever about, so
 * substitute by index instead.
 */
function Substitute(s, token, value) {
	var at = s.indexOf(token);
	if (at < 0) return s;
	return s.substring(0, at) + value + s.substring(at + token.length);
}

function RunExternal(entry) {
	var root = ExperimentRoot();
	if (root === "") {
		// Not a pipeline-order gate - there is literally no input path to pass.
		IJ.error("FluoroMAP", "No experiment is chosen, so " + entry.program.name
		         + " has nothing to read.\n\nChoose your experiment folder on the home screen first.");
		return;
	}

	var project = ProjectPath(entry.projectFile);
	if (!new JFile(project).exists()) {
		IJ.error("FluoroMAP", "The CellProfiler pipeline file is missing:\n\n" + project);
		return;
	}

	/* NOTHING IS BLOCKED HERE. CellProfiler is where a baked-in output path gets
	 * fixed, so refusing to open it would lock the operator out of the repair.
	 */
	var exe = ResolveProgram(entry);
	if (exe === null) {
		IJ.error("FluoroMAP", entry.program.name + " was not found.\n\nLooked in:\n  "
		         + entry.program.candidates.join("\n  ")
		         + "\n\nInstall it there, then try again.");
		return;
	}

	// An argument VECTOR, never a joined command line. Every path here has spaces
	// in it - the FluoroMAP root does and so does the experiment folder - and a
	// joined string hands the splitting back to a shell that will get it wrong.
	var argv = new JArrayList();
	argv.add(exe);
	for (var i = 0; i < entry.program.args.length; i++) {
		var a = entry.program.args[i];
		a = Substitute(a, "{project}", project);
		a = Substitute(a, "{experiment}", root);
		a = Substitute(a, "{results}", MeasuredRoot(root));
		argv.add(a);
	}

	if (entry.program.detach) { StartDetached(entry, argv); return; }

	SetBusy(true, entry.label + " in " + entry.program.name);

	new JThread(new JRunly({
		run: function () {
			var why = null;
			try {
				var pb = new JProcess(argv);
				pb.redirectErrorStream(true);          // one stream, in order
				var proc = pb.start();

				/* DRAINED AND DISCARDED. This loop cannot be deleted: a process whose
				 * output pipe fills blocks forever waiting for someone to read it, and
				 * waitFor() below would be that someone. The READ is the body.
				 */
				var reader = new JReader(new JStreamR(proc.getInputStream()));
				while (reader.readLine() != null) { /* drained, not kept */ }
				proc.waitFor();
			} catch (e) {
				why = "" + e;
			} finally {
				var failed = why;
				SwingU.invokeLater(new JRunly({
					run: function () {
						ReadState();
						SetBusy(false);
						Render();
						if (failed !== null) {
							IJ.error("FluoroMAP", entry.program.name
							         + " could not be started.\n\n" + failed);
						}
					}
				}));
			}
		}
	})).start();
}

/* Start it and let go - for a program the operator WORKS IN there is no exit
 * code worth waiting for. inheritIO() is not cosmetic: a process whose output
 * nobody reads blocks once the pipe fills, and handing the streams to the
 * parent's leaves no pipe to fill.
 */
function StartDetached(entry, argv) {

	new JThread(new JRunly({
		run: function () {
			var ok = true, why = "";
			try {
				var pb = new JProcess(argv);
				pb.inheritIO();
				pb.start();
			} catch (e) {
				ok = false;
				why = "" + e;
			}

			var started = ok;
			SwingU.invokeLater(new JRunly({
				run: function () {
					if (!started) {
						IJ.error("FluoroMAP", entry.program.name
						         + " could not be started.\n\n" + why);
					}
				}
			}));
		}
	})).start();
}

// ===========================================================================

/* THE ONE WRITER OF THE RUNNING LABEL, THE BUSY FLAG AND THE COVER - all change
 * in one call, so there is no window in which they disagree. MUST BE CALLED ON
 * THE EDT; both run paths call it from inside invokeLater.
 */
function SetBusy(state, what) {
	busy = state;
	// A SPACE when idle, never "" - an empty JLabel collapses to no height and
	// the footer would jump every time a run started and stopped. A busy call
	// with no `what` shows the space too.
	runLabel.setText((state && what)
		? "<html>Running <b>" + Escape(what) + "</b> ...</html>"
		: " ");
	runLabel.setIcon((state && what) ? DotIcon(AMBER, 10) : null);
	ShowAgentButton();
	frame.getGlassPane().setVisible(state);
	// Off the keyboard while a step runs, so a focused button cannot be pressed
	// with Space or Enter either (IJM Book of Laws: setFocusableWindowState(false) keeps a
	// frame off the keyboard); on again the moment it ends.
	frame.setFocusableWindowState(!state);
}

/* THE COVER: WHILE A STEP RUNS THE MENU TAKES NO CLICK. ImageJ's state is
 * process-wide, so a second program, or a menu screen acted on mid-run, would
 * corrupt the one running; the operator ends the step first. A transparent glass
 * pane over the whole window, shown by SetBusy, takes every click, press and
 * hover and carries the wait cursor. The frame's own cursor was not enough: each
 * button sets the hand cursor on itself, and the component under the pointer
 * wins, so the buttons showed through and still pressed.
 *
 * Its listeners do nothing; having them is what makes the pane the target of
 * every click and move, and so of the cursor. The wheel is left alone, so the
 * screen still scrolls while a step runs. MouseListener and MouseMotionListener
 * are INTERFACES, each method supplied, as InstallConsoleRestore's WindowListener
 * is: MouseAdapter is a class, where the engines part company.
 */
function BuildCover() {
	var cover = new Swing.JPanel();
	cover.setOpaque(false);
	var take = function (e) { e.consume(); };
	cover.addMouseListener(new Awt.event.MouseListener({
		mouseClicked:  take,
		mousePressed:  take,
		mouseReleased: take,
		mouseEntered:  take,
		mouseExited:   take
	}));
	cover.addMouseMotionListener(new Awt.event.MouseMotionListener({
		mouseDragged: take,
		mouseMoved:   take
	}));
	cover.setCursor(Awt.Cursor.getPredefinedCursor(Awt.Cursor.WAIT_CURSOR));
	// The frame's own glass pane, hidden until SetBusy shows it
	frame.setGlassPane(cover);
}

// JavaScript HAS try/catch, unlike the macro language - so the browser handoff
// can fail without taking the window with it. The URL is shown if it cannot be
// opened. An `app` link is one of the analysis apps, served from this machine;
// a `url` link is a web page. Whether it opened.
function OpenLink(link) {
	var url = link.app ? AppUrl(link.app) : link.url;
	if (url === null) return false;      // AppUrl already explained itself
	try {
		IJ.runPlugIn("ij.plugin.BrowserLauncher", url);
		return true;
	} catch (e) {
		IJ.error("FluoroMAP", "Could not open a browser.\n\nOpen this address "
		         + "yourself:\n\n" + url);
		return false;
	}
}

/* The address of one analysis app, starting the server if this Fiji session has
 * none. null, after saying why, if the app is missing or the server cannot start.
 *
 * App server.js is read and evaluated on every click rather than once at
 * startup, so a fault in it costs the two app links and nothing else in the
 * menu. Its hash goes along as the version: a server started by an older copy
 * of the file is replaced, not reused.
 *
 * MEASUREMENT PROCESSING CARRIES A SAVE TOKEN (?save=<token>) when the
 * experiment the config names right now has a _FluoroMAP Results folder: the
 * server's grant() binds the token to that folder, and the app's Save to
 * experiment sends it back (App server.js, "THE SAVE DOOR"). The config is read
 * at the click, not from the menu's last ReadState, so the token names the
 * experiment the menu shows. No token, and the app works as before with
 * Download alone; a fault making one costs Save and nothing else. Only this app
 * gets one (Multi-replicate analysis is out of scope).
 */
function AppUrl(app) {
	var dir = FROM_CHECKOUT ? ROOT + APPS_CHECKOUT_REL
	                        : EnsureSlash("" + IJ.getDirectory("imagej")) + APPS_INSTALLED_REL;
	var page = dir + app + "/index.html";
	if (!new JFile(page).exists()) {
		IJ.error("FluoroMAP", "The analysis app is missing:\n\n" + page
		         + (FROM_CHECKOUT
		            ? "\n\nBuild it with build_apps() in 3 Shiny apps/Exporting/build.R."
		            : "\n\nRun Help > Update to restore it."));
		return null;
	}
	try {
		var src = ReadFile(ROOT + APP_SERVER_REL);
		if (src === null) throw "missing: " + ROOT + APP_SERVER_REL;
		var server = eval(src);
		var url = server.ensure(dir, "" + new Packages.java.lang.String(src).hashCode()) + app + "/";
		if (app === SAVING_APP) {
			try {
				var experiment = ParseKeyValues(ReadFile(ConfigPath())).FilePath;
				var token = experiment ? server.grant(EnsureSlash(experiment)) : null;
				if (token !== null && token !== undefined) url += "?save=" + token;
			} catch (ignored) { }
		}
		return url;
	} catch (e) {
		IJ.error("FluoroMAP", "The analysis apps could not be started.\n\n" + e);
		return null;
	}
}

// ===========================================================================
// widgets
// ===========================================================================

/* THE MENU'S MATERIALS ARE SETUP'S.
 * Every button here is drawn with BasicButtonUI in the
 * colors below rather than taken from the look and feel, as the channel table,
 * the thresholding windows and the alignment choice already are, so the menu
 * and the windows it opens look like one program whatever Fiji's theme is. The
 * values are the ones those files use; keep them in step.
 */
var BG        = 0xF0F0F0;   // the window's ground
var CARD      = 0xFFFFFF;
var CARD_DOWN = 0xEAF1F8;   // a card under the pressed mouse
var INK       = 0x1A1A1A;
var SOFT      = 0x505050;   // second lines, notes
var MUTED     = 0x8A8A8A;   // disabled text, the not-run ring
var FRAME     = 0xC4C4C4;   // card edges, section frames, the step line
var EDGE      = 0xA8A8A8;   // a grey button's edge
var GREY      = 0xE4E4E4;   // a grey button
var GREY_OFF  = 0xD9D9D9;   // a grey button that cannot be pressed
var DIVIDER   = 0xE2E2E2;   // between a card and its Info segment
var ICON      = 0x6A6A6A;   // the drawn glyphs
var BLUE      = 0x0067C0;   // a hovered card's edge; the current-experiment tag
var CHOSEN    = 0xD5E5F5;   // the current-experiment tag's ground
var PICKED    = 0xE5F1FB;   // a chosen button's ground, as the options sheet's
var GREEN     = 0x2E7D32;   // done
var AMBER     = 0xD08A00;   // started and not finished
var AMBER_INK = 0x8A5A00;   // amber as text, dark enough to read

// Color(int), never Color(int, int, int): Rhino resolves the three-int call to
// the float constructor. See the ES5 note at the head of Channel table.js.
function Rgb(c) {
	return new Awt.Color(c);
}

// The same color as an HTML attribute value
function Hex(c) {
	var s = (c & 0xFFFFFF).toString(16);
	while (s.length < 6) s = "0" + s;
	return "#" + s;
}

/* ============================ TYPE =========================================
 *
 * Segoe UI, Windows' own interface face, where it is installed, and the look
 * and feel's label face elsewhere - the alignment choice picks its face the
 * same way. Sizes are fixed, as in Setup's windows, not offsets from the look
 * and feel's size:
 *
 *     banner title        26, bold by <b>
 *     screen title        21, bold by <b>
 *     section heading     15, bold by <b>, its note after it at 87%
 *     card title          15 (14 in the conditional box), second line 87%
 *     notes, tagline      14
 *     Info text           15
 *     breadcrumb, legend  12
 *
 * BUILT WITH THE Font CONSTRUCTOR, NOT deriveFont(). Font has both
 * deriveFont(float size) and deriveFont(int style), and a bare JavaScript number
 * is a double either could claim - the style overload would silently set a STYLE
 * of 14 and leave the size alone. Font(String, int, int) has one signature.
 */
var FACE_NAME = null;

function FaceName() {
	if (FACE_NAME !== null) return FACE_NAME;
	FACE_NAME = "" + BaseFont().getName();
	var names = Awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getAvailableFontFamilyNames();
	for (var i = 0; i < names.length; i++) {
		if (("" + names[i]) === "Segoe UI") { FACE_NAME = "Segoe UI"; break; }
	}
	return FACE_NAME;
}

function Face(size) {
	return new Awt.Font(FaceName(), Awt.Font.PLAIN, size);
}

function FaceBold(size) {
	return new Awt.Font(FaceName(), Awt.Font.BOLD, size);
}

// Belt and braces: a look-and-feel that hands back no label font would
// otherwise put null into setFont and leave the component unpainted.
function BaseFont() {
	var f = new Swing.JLabel().getFont();
	return (f === null) ? new Awt.Font("SansSerif", Awt.Font.PLAIN, 12) : f;
}

/* ============================ BUTTONS ======================================
 *
 * A BUTTON THE LOOK AND FEEL DOES NOT PAINT. The platform look ignores a
 * button's colors, so every button here is BasicButtonUI, as in Setup's
 * windows - and the UI goes on FIRST: installing it resets the font, colors
 * and border to the look and feel's, so anything set before it is lost.
 * Transparent and with no focus ring; a card or GreyButton gives it a ground.
 */
function FlatButton() {
	var b = new Swing.JButton();
	b.setUI(new Swing.plaf.basic.BasicButtonUI());
	b.setContentAreaFilled(false);
	b.setOpaque(false);
	b.setFocusPainted(false);
	b.setHorizontalAlignment(Swing.SwingConstants.LEFT);
	b.setCursor(Awt.Cursor.getPredefinedCursor(Awt.Cursor.HAND_CURSOR));
	return b;
}

/* Setup's grey secondary button: Back, the Hub, a step's tutorial. `html` is
 * the label's markup, written by GreyEnabled.
 *
 * "OFF" IS DRAWN, NOT setEnabled(false). A disabled button's HTML is painted in
 * the look and feel's disabled color whatever the markup says - a pale blue
 * here, measured, that read as a broken button rather than a resting
 * one. So an off button stays enabled, wears the off colors, and is told to do
 * nothing: Back by GoBack's own guard on the stack, which Escape reaches too.
 */
function GreyButton(html, on) {
	var b = FlatButton();
	b.setContentAreaFilled(true);
	b.setOpaque(true);
	b.setHorizontalAlignment(Swing.SwingConstants.CENTER);
	b.setFont(Face(14));
	GreyEnabled(b, html, on);
	return b;
}

function GreyEnabled(b, html, on) {
	b.setBackground(Rgb(on ? GREY : GREY_OFF));
	b.setBorder(Swing.BorderFactory.createCompoundBorder(
		Swing.BorderFactory.createLineBorder(Rgb(on ? EDGE : FRAME), 1),
		Swing.BorderFactory.createEmptyBorder(7, 16, 7, 16)));
	b.setCursor(Awt.Cursor.getPredefinedCursor(
		on ? Awt.Cursor.HAND_CURSOR : Awt.Cursor.DEFAULT_CURSOR));
	b.setText("<html><font color='" + Hex(on ? INK : MUTED) + "'>" + html + "</font></html>");
}

function OnPress(fn) {
	return new Awt.event.ActionListener({
		actionPerformed: function (e) { fn(); }
	});
}

function MakeNavListener(screen) {
	return new Awt.event.ActionListener({
		actionPerformed: function (e) { Navigate(screen); }
	});
}

/* ============================ CARDS ========================================
 *
 * EVERY ACTION ON EVERY SCREEN IS A CARD, but a screen's dark bar (DarkBar):
 * a white panel with a thin edge, a button filling it, and on its right an
 * optional glyph, a chevron for a screen it opens, and an optional Info segment
 * behind a divider. A step's card has no glyph: pressing it runs the step.
 *
 * Options:
 *   width     the card's whole width, edge included
 *   html      the label's markup - CardHtml, which escapes the manifest's text
 *   listener  what pressing it does
 *   info      the screen its Info segment opens; absent for none
 *   glyph     "open"; absent for none
 *   edge      the edge's color when not hovered; default FRAME
 *   font      default Face(15)
 *   tip       a tooltip on the card's button
 *   mark      a MarkKind drawn before the title (a tracked measurement routine);
 *             absent for none
 *
 * THE INFO SEGMENT IS ITS OWN BUTTON, so pressing it opens the Info screen and
 * never does what pressing the card does.
 *
 * THE CALLER SAYS HOW WIDE. The label is laid out in a table of exactly the
 * width left over (HtmlBox) and the card's height is read back from it, so a
 * card grows with its text and never asks for more width than it was given.
 */
var GLYPH_W     = 24;
var INFO_W      = 38;
var INFO_ICON_D = 18;
var CARD_MARK_D = 16;      // a mark before a card's title, and the gap after it
var CARD_MARK_GAP = 8;

function Card(o) {
	var edge  = o.edge ? o.edge : FRAME;
	var tailW = (o.glyph ? GLYPH_W : 0) + (o.info ? INFO_W + 1 : 0);
	var padR  = (tailW > 0) ? 6 : 12;
	var mainW = o.width - 2 - tailW;          // 2: the card's edge, both sides
	var markW = o.mark ? CARD_MARK_D + CARD_MARK_GAP : 0;

	var main = FlatButton();
	main.setFont(o.font ? o.font : Face(15));
	main.setForeground(Rgb(INK));
	main.setVerticalAlignment(Swing.SwingConstants.TOP);
	main.setBorder(Swing.BorderFactory.createEmptyBorder(9, 12, 9, padR));
	main.setText(HtmlBox(Math.max(120, mainW - 12 - padR - markW), o.html));
	if (o.mark) {
		// Level with the title's line: the text's top against the icon's top
		main.setIcon(MarkIcon(o.mark, CARD_MARK_D));
		main.setIconTextGap(CARD_MARK_GAP);
		main.setVerticalTextPosition(Swing.SwingConstants.TOP);
		if (MarkTip(o.mark) !== null && !o.tip) main.setToolTipText(MarkTip(o.mark));
	}
	if (o.tip) main.setToolTipText("" + o.tip);
	main.addActionListener(o.listener);

	var card = new Swing.JPanel(new Awt.BorderLayout(0, 0));
	card.setBackground(Rgb(CARD));
	card.setBorder(Swing.BorderFactory.createLineBorder(Rgb(edge), 1));
	card.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	card.add(main, Awt.BorderLayout.CENTER);

	var hot = [main];
	if (tailW > 0) {
		var tail = new Swing.JPanel();
		tail.setLayout(new Swing.BoxLayout(tail, Swing.BoxLayout.X_AXIS));
		tail.setOpaque(false);
		if (o.glyph) {
			var glyph = new Swing.JLabel(GlyphIcon(o.glyph, ICON));
			glyph.setHorizontalAlignment(Swing.SwingConstants.CENTER);
			glyph.setCursor(Awt.Cursor.getPredefinedCursor(Awt.Cursor.HAND_CURSOR));
			Pin(glyph, GLYPH_W, 10, true);
			hot.push(glyph);
			tail.add(glyph);
		}
		if (o.info) AddInfoSegment(tail, o.info, DIVIDER);
		card.add(tail, Awt.BorderLayout.EAST);
	}
	for (var i = 0; i < hot.length; i++) {
		hot[i].addMouseListener(HoverListener(card, edge, main, i > 0));
	}

	var h = card.getPreferredSize().height;
	card.setPreferredSize(new Awt.Dimension(o.width, h));
	card.setMaximumSize(new Awt.Dimension(o.width, h));
	return card;
}

// A divider in `rule`'s color, then the Info button that opens `screen`
function AddInfoSegment(tail, screen, rule) {
	var div = new Swing.JPanel();
	div.setBackground(Rgb(rule));
	Pin(div, 1, 10, true);
	tail.add(div);
	var info = FlatButton();
	// A border of its own: BasicButtonUI's default draws an outline
	info.setBorder(Swing.BorderFactory.createEmptyBorder(0, 0, 0, 0));
	info.setIcon(InfoButtonIcon(INFO_ICON_D));
	info.setForeground(Rgb(ICON));      // the drawn fallback uses it
	info.setHorizontalAlignment(Swing.SwingConstants.CENTER);
	info.setToolTipText("Info");
	info.addActionListener(MakeNavListener(screen));
	Pin(info, INFO_W, 10, true);
	tail.add(info);
}

/* THE EDGE GOES BLUE UNDER THE MOUSE and the card darkens while it is pressed,
 * the only feedback a pressed BasicButtonUI button gets, since it paints nothing
 * for "pressed" itself. A factory, so each card's listener holds its own card.
 * MouseListener is an INTERFACE, so an object literal with all five methods
 * works on both engines. The glyph forwards its click to the button: a JLabel
 * does nothing when clicked.
 */
function HoverListener(card, edge, main, forward) {
	var normal = Swing.BorderFactory.createLineBorder(Rgb(edge), 1);
	var lit    = Swing.BorderFactory.createLineBorder(Rgb(BLUE), 1);
	return new Awt.event.MouseListener({
		mouseEntered:  function (e) { card.setBorder(lit); },
		mouseExited:   function (e) { card.setBorder(normal); card.setBackground(Rgb(CARD)); },
		mousePressed:  function (e) { card.setBackground(Rgb(CARD_DOWN)); },
		mouseReleased: function (e) { card.setBackground(Rgb(CARD)); },
		mouseClicked:  function (e) { if (forward) main.doClick(); }
	});
}

/* A card's label: the title in bold, a tag after it on its line, and under it
 * the second line in the soft ink at 87% of the card's size. Options:
 *   title    plain text
 *   tag      markup after the title (Tag)
 *   sub      plain text; a "\n" in it breaks the line
 *   subHtml  markup, in place of sub
 *   foot     markup on a third line
 */
function CardHtml(o) {
	var body = "<b>" + Escape(o.title) + "</b>";
	if (o.tag) body += "&#160;&#160;" + o.tag;
	var sub = "";
	if (o.sub) sub += Escape(o.sub).replace(/\n/g, "<br>");
	if (o.subHtml) sub += o.subHtml;
	if (sub !== "") {
		body += "<br><span style='font-size:87%;color:" + Hex(SOFT) + "'>" + sub + "</span>";
	}
	if (o.foot) body += "<br>" + o.foot;
	return body;
}

/* A small tag inside a card's label: the current experiment's branch, an
 * optional step. A span with a ground, in the label's own HTML, so it sits on
 * the title's line without a component of its own.
 */
function Tag(text, fg, bg) {
	return "<span style='font-size:80%;background-color:" + Hex(bg) + ";color:" + Hex(fg) + "'>"
	     + "&#160;<b>" + Escape(text) + "</b>&#160;</span>";
}

// Fixes a component's width and preferred height; `tall` leaves the height free
// to stretch, for the pieces that fill a card's height.
function Pin(c, w, h, tall) {
	c.setPreferredSize(new Awt.Dimension(w, h));
	c.setMinimumSize(new Awt.Dimension(w, h));
	c.setMaximumSize(new Awt.Dimension(w, tall ? Packages.java.lang.Integer.MAX_VALUE : h));
}

/* ============================ ICONS ========================================
 *
 * THE INFO ICON IS THE SHIPPED PNG, "Info icon.png".
 * InfoButtonIcon is the one place that decides; an Info
 * button is navigation, so a missing or broken PNG falls back to InfoIcon, the
 * same glyph drawn in the button's foreground, rather than leaving the button
 * blank. Returns null on anything short of a clean load - including a file that
 * exists but is not a readable image, which loads as a zero-size icon rather
 * than throwing.
 */
function InfoButtonIcon(size) {
	var shipped = LoadInfoIcon(size);
	return shipped !== null ? shipped : InfoIcon(size);
}

function LoadInfoIcon(size) {
	var path = AssetPath(INFO_ICON_REL);
	if (!new JFile(path).exists()) return null;

	var icon = new Swing.ImageIcon(path);
	if (icon.getIconWidth() <= 0 || icon.getIconHeight() <= 0) return null;

	return new Swing.ImageIcon(
		icon.getImage().getScaledInstance(size, size, Awt.Image.SCALE_SMOOTH));
}

/* THE FALLBACK, NOT THE ICON ITSELF. Shapes rather than a character because
 * U+24D8 renders as a missing-glyph box where absent.
 *
 * Icon IS AN INTERFACE WITH THREE METHODS and an object literal must supply all
 * three on both engines. Old Color and Stroke are restored: paintIcon gets the
 * SAME Graphics the button's chrome is about to use, not a copy.
 */
function InfoIcon(size) {
	return new Swing.Icon({
		getIconWidth:  function () { return size; },
		getIconHeight: function () { return size; },
		paintIcon: function (c, g, x, y) {
			var oldColor  = g.getColor();
			var oldStroke = g.getStroke();

			g.setRenderingHint(Awt.RenderingHints.KEY_ANTIALIASING,
			                    Awt.RenderingHints.VALUE_ANTIALIAS_ON);
			g.setColor(c.getForeground());

			// The ring fills the icon, less half its own stroke
			g.setStroke(new Awt.BasicStroke(Math.max(1.4, size / 12)));
			g.drawOval(x + 1, y + 1, size - 3, size - 3);

			var cx   = x + Math.round(size / 2) - 1;
			var dotD = Math.max(2, Math.round(size * 0.13));
			var dotY = y + Math.round(size * 0.29);
			g.fillOval(cx - Math.round(dotD / 2), dotY - Math.round(dotD / 2), dotD, dotD);

			var stemTop    = y + Math.round(size * 0.42);
			var stemBottom = y + Math.round(size * 0.75);
			g.fillRoundRect(cx - Math.round(dotD / 2), stemTop,
			                 dotD, stemBottom - stemTop, dotD, dotD);

			g.setColor(oldColor);
			g.setStroke(oldStroke);
		}
	});
}

// A card's glyph, 16 px: "open", a chevron, or "browser", an arrow leaving a
// box. Drawn, for the same reason as the Info glyph.
function GlyphIcon(kind, color) {
	var s = 16;
	return new Swing.Icon({
		getIconWidth:  function () { return s; },
		getIconHeight: function () { return s; },
		paintIcon: function (c, g, x, y) {
			var oldColor  = g.getColor();
			var oldStroke = g.getStroke();
			g.setRenderingHint(Awt.RenderingHints.KEY_ANTIALIASING,
			                    Awt.RenderingHints.VALUE_ANTIALIAS_ON);
			g.setColor(Rgb(color));
			g.setStroke(new Awt.BasicStroke(1.8, Awt.BasicStroke.CAP_ROUND, Awt.BasicStroke.JOIN_ROUND));
			if (kind === "open") {
				g.drawLine(x + 6, y + 3, x + 11, y + 8);
				g.drawLine(x + 11, y + 8, x + 6, y + 13);
			} else {
				g.drawLine(x + 9, y + 2, x + 14, y + 2);
				g.drawLine(x + 14, y + 2, x + 14, y + 7);
				g.drawLine(x + 14, y + 2, x + 7, y + 9);
				g.drawLine(x + 12, y + 10, x + 12, y + 14);
				g.drawLine(x + 12, y + 14, x + 2, y + 14);
				g.drawLine(x + 2, y + 14, x + 2, y + 4);
				g.drawLine(x + 2, y + 4, x + 6, y + 4);
			}
			g.setColor(oldColor);
			g.setStroke(oldStroke);
		}
	});
}

/* Repeat analysis's arrow: most of a circle, its head at the start of the arc,
 * pointing clockwise into the gap. Every Graphics call with int arguments only,
 * as in PaintMark.
 */
function RepeatIcon(color, s) {
	return new Swing.Icon({
		getIconWidth:  function () { return s; },
		getIconHeight: function () { return s; },
		paintIcon: function (c, g, x, y) {
			var oldColor  = g.getColor();
			var oldStroke = g.getStroke();
			g.setRenderingHint(Awt.RenderingHints.KEY_ANTIALIASING,
			                    Awt.RenderingHints.VALUE_ANTIALIAS_ON);
			g.setColor(Rgb(color));
			g.setStroke(new Awt.BasicStroke(Math.max(1.8, s / 10),
				Awt.BasicStroke.CAP_ROUND, Awt.BasicStroke.JOIN_ROUND));
			var d = s - 5;
			g.drawArc(x + 2, y + 2, d, d, 40, 290);

			// The arc's end at 40 degrees, and the way clockwise from there
			var th = 40 * Math.PI / 180;
			var px = x + 2 + d / 2 + (d / 2) * Math.cos(th);
			var py = y + 2 + d / 2 - (d / 2) * Math.sin(th);
			var tx = Math.sin(th), ty = Math.cos(th);
			var barbs = [220, 125];     // degrees off that way, back along the arc
			for (var i = 0; i < barbs.length; i++) {
				var q = barbs[i] * Math.PI / 180;
				g.drawLine(Math.round(px), Math.round(py),
					Math.round(px + s * 0.32 * (tx * Math.cos(q) - ty * Math.sin(q))),
					Math.round(py + s * 0.32 * (tx * Math.sin(q) + ty * Math.cos(q))));
			}
			g.setColor(oldColor);
			g.setStroke(oldStroke);
		}
	});
}

// A filled dot, for the footer's running readout
function DotIcon(color, d) {
	return new Swing.Icon({
		getIconWidth:  function () { return d; },
		getIconHeight: function () { return d; },
		paintIcon: function (c, g, x, y) {
			var oldColor = g.getColor();
			g.setRenderingHint(Awt.RenderingHints.KEY_ANTIALIASING,
			                    Awt.RenderingHints.VALUE_ANTIALIAS_ON);
			g.setColor(Rgb(color));
			g.fillOval(x, y, d, d);
			g.setColor(oldColor);
		}
	});
}

/* ============================ MARKS ========================================
 *
 * DRAWN, NOT CHARACTERS. U+25CF and U+25CB are the
 * one filled and hollow pair every font a Swing label here
 * can get has at one width, and "in progress" could only be the filled one in
 * amber, because no half-filled circle is in Segoe UI, Tahoma or Arial. Drawn,
 * they owe nothing to the font:
 *
 *     done       a green disc with a tick
 *     progress   an amber ring, half filled
 *     todo       an empty ring
 *     node       a plain dot on the step line, for the branch the experiment
 *                is not using - the stage counts carry no branch tag (see
 *                IsTracked), so its progress is not known, and an empty ring
 *                would claim "not run"
 *     none       nothing: an untracked measurement routine
 */
function MarkKind(group, entry) {
	if (!IsTracked(group, entry)) return (group.ordered === true) ? "node" : "none";
	if (InProgress(entry)) return "progress";
	if (HasRun(entry)) return "done";
	return "todo";
}

// The tooltip a mark carries. Not run has none: an empty ring in a list of
// steps already says "not yet", and a tooltip would only repeat it.
function MarkTip(kind) {
	if (kind === "done") return "Already run for this experiment";
	if (kind === "progress") return "Started for this experiment and not finished";
	return null;
}

// Every Graphics call with int arguments only: the numeric overloads are int,
// and a fractional coordinate is rounded here rather than left to the engine
function PaintMark(g, kind, cx, cy, d) {
	if (kind === "none") return;
	var oldColor  = g.getColor();
	var oldStroke = g.getStroke();
	g.setRenderingHint(Awt.RenderingHints.KEY_ANTIALIASING,
	                    Awt.RenderingHints.VALUE_ANTIALIAS_ON);
	var r = Math.round(d / 2);
	var x = cx - r, y = cy - r, w = 2 * r;
	var line = Math.max(1.4, d / 14);

	if (kind === "done") {
		g.setColor(Rgb(GREEN));
		g.fillOval(x, y, w, w);
		g.setColor(Rgb(0xFFFFFF));
		g.setStroke(new Awt.BasicStroke(Math.max(1.6, d / 11),
			Awt.BasicStroke.CAP_ROUND, Awt.BasicStroke.JOIN_ROUND));
		g.drawLine(Math.round(cx - d * 0.21), Math.round(cy + d * 0.02),
		           Math.round(cx - d * 0.06), Math.round(cy + d * 0.17));
		g.drawLine(Math.round(cx - d * 0.06), Math.round(cy + d * 0.17),
		           Math.round(cx + d * 0.22), Math.round(cy - d * 0.15));
	} else if (kind === "progress") {
		g.setColor(Rgb(0xFFFFFF));
		g.fillOval(x, y, w, w);
		g.setColor(Rgb(AMBER));
		var inset = Math.round(d * 0.18);
		g.fillArc(x + inset, y + inset, w - 2 * inset, w - 2 * inset, 90, -180);
		g.setStroke(new Awt.BasicStroke(line * 1.3));
		g.drawOval(x + 1, y + 1, w - 2, w - 2);
	} else if (kind === "todo") {
		g.setColor(Rgb(BG));
		g.fillOval(x, y, w, w);
		g.setColor(Rgb(MUTED));
		g.setStroke(new Awt.BasicStroke(line));
		g.drawOval(x + 1, y + 1, w - 2, w - 2);
	} else {                                        // node
		var n = Math.max(4, Math.round(d / 3));
		g.setColor(Rgb(FRAME));
		g.fillOval(cx - Math.round(n / 2), cy - Math.round(n / 2), n, n);
	}
	g.setColor(oldColor);
	g.setStroke(oldStroke);
}

function MarkIcon(kind, d) {
	return new Swing.Icon({
		getIconWidth:  function () { return d; },
		getIconHeight: function () { return d; },
		paintIcon: function (c, g, x, y) {
			PaintMark(g, kind, x + Math.round(d / 2), y + Math.round(d / 2), d);
		}
	});
}

/* ONE ROW OF THE LINE, A STEP'S OR THE HOME SCREEN'S: the line through the row's
 * whole height, stopping at the mark on the first row and the last, and the mark
 * on it at cy, which paint(g, cx, my) draws.
 *
 * ONE Icon PER ROW rather than one line painted behind the list: Icon is an
 * interface, which both engines build from an object literal, where painting a
 * panel means extending a class, which they do not agree on. The row's height
 * includes the gap under its card, so the line runs on into the next row.
 */
var GUTTER_W     = 36;
var MARK_D       = 26;

function LineIcon(h, cy, first, last, paint) {
	return new Swing.Icon({
		getIconWidth:  function () { return GUTTER_W; },
		getIconHeight: function () { return h; },
		paintIcon: function (c, g, x, y) {
			var oldColor = g.getColor();
			var top    = first ? y + cy : y;
			var bottom = last  ? y + cy : y + h;
			g.setColor(Rgb(FRAME));
			if (bottom > top) g.fillRect(x + Math.round(GUTTER_W / 2) - 1, top, 2, bottom - top);
			g.setColor(oldColor);
			paint(g, x + Math.round(GUTTER_W / 2), y + cy);
		}
	});
}

// A step's mark on the line, level with the middle of its card
function GutterIcon(kind, h, cy, first, last) {
	return LineIcon(h, cy, first, last, function (g, cx, my) {
		PaintMark(g, kind, cx, my, MARK_D);
	});
}

// A home row's number on the line, level with its heading
function NumberGutter(n, h, cy, first, last) {
	return LineIcon(h, cy, first, last, function (g, cx, my) {
		PaintNumber(g, n, cx, my, MARK_D);
	});
}

/* A number in a ring. Its ground covers the line behind it, as a not-run ring's
 * does. KEY_ANTIALIASING also smooths the digit: no text hint is set, and the
 * default one follows it.
 */
function PaintNumber(g, n, cx, cy, d) {
	var oldColor  = g.getColor();
	var oldStroke = g.getStroke();
	var oldFont   = g.getFont();
	g.setRenderingHint(Awt.RenderingHints.KEY_ANTIALIASING,
	                    Awt.RenderingHints.VALUE_ANTIALIAS_ON);
	var r = Math.round(d / 2);
	g.setColor(Rgb(BG));
	g.fillOval(cx - r, cy - r, 2 * r, 2 * r);
	g.setColor(Rgb(MUTED));
	g.setStroke(new Awt.BasicStroke(Math.max(1.4, d / 14)));
	g.drawOval(cx - r + 1, cy - r + 1, 2 * r - 2, 2 * r - 2);
	g.setColor(Rgb(INK));
	g.setFont(FaceBold(13));
	var fm = g.getFontMetrics();
	var t = "" + n;
	g.drawString(t, cx - Math.round(fm.stringWidth(t) / 2),
		cy + Math.round((fm.getAscent() - fm.getDescent()) / 2));
	g.setFont(oldFont);
	g.setColor(oldColor);
	g.setStroke(oldStroke);
}

/* ============================ LAYOUT =======================================
 *
 * A SECTION IS A HEADING AND WHAT SITS UNDER IT, WITH NO FRAME: a frame round
 * every group crowds the screens.
 * Returns { panel, width }: the panel to stack the section's contents
 * into, and the width they have. `note` is an optional line in the soft ink,
 * after the heading on its line, and `needs` an optional amber tag between them
 * (a measurement section's sectionNeeds). CloseSection pins the finished panel
 * to the column. The home screen's rows use the heading alone (HomeRow).
 */
var NEEDS_BG = 0xF6E7C8;
var SECTION_HEAD_GAP = 5;   // under a heading

function SectionHeading(title, note, width, needs) {
	var html = "<b>" + Escape(title) + "</b>";
	if (needs) html += "&#160;&#160;" + Tag(needs, AMBER_INK, NEEDS_BG);
	if (note && note !== "") {
		html += "&#160;&#160;&#160;<span style='font-size:87%;color:" + Hex(SOFT) + "'>"
		      + Escape(note) + "</span>";
	}
	return TextLabel(html, width, Face(15), INK);
}

function Section(title, note, avail, needs) {
	var p = new Swing.JPanel();
	p.setLayout(new Swing.BoxLayout(p, Swing.BoxLayout.Y_AXIS));
	p.setOpaque(false);
	p.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	p.add(SectionHeading(title, note, avail, needs));
	p.add(Gap(SECTION_HEAD_GAP));
	return { panel: p, width: avail };
}

function CloseSection(s, avail) {
	var h = s.panel.getPreferredSize().height;
	s.panel.setPreferredSize(new Awt.Dimension(avail, h));
	s.panel.setMaximumSize(new Awt.Dimension(avail, h));
	return s.panel;
}

// A wrapped label `width` wide, in one font and color. `html` is markup, so
// Escape() whatever came from the manifest or a folder name first.
function TextLabel(html, width, font, color) {
	var l = new Swing.JLabel(HtmlBox(width, html));
	l.setFont(font);
	l.setForeground(Rgb(color));
	l.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	l.setMaximumSize(new Awt.Dimension(width, l.getPreferredSize().height));
	return l;
}

/* THE TOP OF EVERY SCREEN BUT HOME: where it is, what it is, and its one line.
 * The breadcrumb is a readout - Back and Escape are the way out. `crumbs` are
 * plain text, escaped here and joined with a single right angle quote, which
 * is in every font a label here can get (WGL4). The caller adds the gap under.
 */
function ScreenHeader(crumbs, title, note) {
	var avail = ContentWidth();
	var trail = [];
	for (var i = 0; i < crumbs.length; i++) trail.push(Escape(crumbs[i]));
	contentPanel.add(TextLabel(trail.join(" &#8250; "), avail, Face(12), SOFT));
	contentPanel.add(Gap(2));
	contentPanel.add(TextLabel("<b>" + Escape(title) + "</b>", avail, Face(21), INK));
	if (note && note !== "") {
		contentPanel.add(Gap(2));
		contentPanel.add(TextLabel(Escape(note), avail, Face(14), SOFT));
	}
}

/* The home screen's logo, title and tagline. A missing or unreadable image costs
 * the logo and nothing else.
 */
var TAGLINE_W = 540;

function Banner() {
	// BorderLayout rather than a horizontal BoxLayout: CENTER takes whatever
	// width is left after EAST has claimed what it needs, so the logo keeps its
	// size and the text reflows around it.
	var GAP   = 20;
	var avail = ContentWidth();

	// The logo is loaded FIRST, because how much room the text gets depends on
	// how much the logo actually took - and a logo that failed to load gives its
	// share back to the text rather than leaving a hole.
	var icon  = LoadLogo(avail);
	var logoW = (icon === null) ? 0 : icon.getIconWidth();

	var panel = new Swing.JPanel(new Awt.BorderLayout(GAP, 0));
	panel.setOpaque(false);
	panel.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);

	// At most TAGLINE_W: the full width left the tagline's last word on a line alone
	var textW = Math.min(TAGLINE_W, Math.max(200, avail - logoW - GAP - 4));

	// Title and tagline in the CENTER column, between glue so the pair sits
	// level with the middle of the logo
	var column = new Swing.JPanel();
	column.setLayout(new Swing.BoxLayout(column, Swing.BoxLayout.Y_AXIS));
	column.setOpaque(false);
	column.add(Swing.Box.createVerticalGlue());
	column.add(TextLabel("<b>" + Escape(manifest.title) + "</b>", textW, Face(26), INK));
	if (manifest.tagline && manifest.tagline.length > 0) {
		column.add(Gap(4));
		column.add(TextLabel(Escape(manifest.tagline.join("\n")).replace(/\n/g, "<br>"),
			textW, Face(14), SOFT));
	}
	column.add(Swing.Box.createVerticalGlue());
	panel.add(column, Awt.BorderLayout.CENTER);

	// Centered in all the room right of the text, not against the window's edge
	if (icon !== null) {
		var logo = new Swing.JLabel(icon);
		logo.setHorizontalAlignment(Swing.SwingConstants.CENTER);
		logo.setPreferredSize(new Awt.Dimension(avail - textW - GAP, icon.getIconHeight()));
		panel.add(logo, Awt.BorderLayout.EAST);
	}

	// Both dimensions pinned. Height so BoxLayout does not stretch it into the
	// space below; width so nothing this panel contains can make it demand more
	// room than the column it sits in.
	var h = panel.getPreferredSize().height;
	panel.setMaximumSize(new Awt.Dimension(avail, h));
	panel.setPreferredSize(new Awt.Dimension(avail, h));
	return panel;
}

/* `avail` is a CEILING, not the target. The manifest asks for a width and gets
 * it on any normal window; on a narrow one a fixed width would starve the
 * tagline. Capping at 40% makes the logo yield, which is right - it is
 * decoration.
 */
function LoadLogo(avail) {
	if (!manifest.logo) return null;

	var path = AssetPath(manifest.logo);
	if (!new JFile(path).exists()) return null;

	var icon = new Swing.ImageIcon(path);
	// A file that exists but is not a readable image loads as a zero-size icon
	// rather than throwing, so the size is the test.
	if (icon.getIconWidth() <= 0 || icon.getIconHeight() <= 0) return null;

	var w = manifest.logoWidth ? manifest.logoWidth : 140;
	if (avail) w = Math.min(w, Math.round(avail * 0.4));
	if (w < 40) return null;              // too small to read; drop it entirely

	var h = Math.round(icon.getIconHeight() * (w / icon.getIconWidth()));
	return new Swing.ImageIcon(
		icon.getImage().getScaledInstance(w, h, Awt.Image.SCALE_SMOOTH));
}

/* A FIXED-WIDTH BLOCK OF HTML, VIA A TABLE - NOT A DIV. Swing's HTML is 3.2 and
 * `width` on a div does not do what it appears to. Measured, content given 252px:
 *
 *     no width constraint             510 px preferred
 *     <div style='width:252px'>       357 px      <-- wraps, but still asks 357
 *     <table width=252>               282 px      <-- 252 + margins, correct
 *
 * The div DOES wrap, which is why it looked right on screen while reporting a
 * preferred width far past its column - the content panel added that up and
 * overhung its own viewport. The table form pins preferred width to the table
 * width and grows in height instead.
 */
function HtmlBox(width, body) {
	return "<html><table width=" + width + " cellpadding=0 cellspacing=0>"
	     + "<tr><td>" + body + "</td></tr></table></html>";
}

function Gap(px) {
	return Swing.Box.createVerticalStrut(px);
}

/* ============================ INFO TEXT ====================================
 *
 * AN INFO PANEL IS TEXT TO READ. Not a
 * JTextArea: one face, one weight, every line alike. Each line of a manifest
 * block is a paragraph, and three marks at the start of a line give it a
 * shape (documented beside entry.detail in the manifest):
 *
 *     ## Heading      a small heading over what follows
 *     1. text         a numbered stage, the number hanging
 *     - text          a bullet, hanging; "-text" with no space too
 *
 * and **text** anywhere is bold, for the name of a button. A "" line, or a
 * "\n" ending a line, leaves a wider gap before the next paragraph.
 *
 * A JLabel, not a text component, so the menu's own scroll pane stays the only
 * one on the screen. The cost is that the text cannot be selected and copied,
 * which the JTextArea allowed.
 */
function InfoHtml(lines) {
	var parts = ("" + lines.join("\n")).split("\n");
	var out = "";
	var gap = 0;
	var first = true;
	for (var i = 0; i < parts.length; i++) {
		var p = parts[i].replace(/^\s+|\s+$/g, "");
		if (p === "") {
			if (!first) gap = 14;
			continue;
		}
		var top = first ? 0 : gap;
		var m;
		if (p.indexOf("## ") === 0) {
			out += "<div style='margin-top:" + (first ? 0 : 18) + "px'>"
			     + "<span style='font-size:85%;color:" + Hex(SOFT) + "'><b>"
			     + Inline(p.substring(3).toUpperCase()) + "</b></span></div>";
			gap = 4;
		} else if ((m = /^(\d+)\.\s+(.*)$/.exec(p)) !== null) {
			out += Hanging(top, m[1] + ".", m[2]);
			gap = 6;
		} else if ((m = /^-\s*(.*)$/.exec(p)) !== null) {
			out += Hanging(top, "&#8226;", m[1]);
			gap = 4;
		} else {
			out += "<div style='margin-top:" + top + "px'>" + Inline(p) + "</div>";
			gap = 6;
		}
		first = false;
	}
	return out;
}

// A numbered stage or a bullet: the mark in its own narrow column, so a wrapped
// line starts under the text rather than under the mark
function Hanging(top, mark, text) {
	return "<div style='margin-top:" + top + "px'>"
	     + "<table width='100%' cellpadding=0 cellspacing=0><tr>"
	     + "<td valign=top width=22><b>" + mark + "</b></td>"
	     + "<td valign=top>" + Inline(text) + "</td></tr></table></div>";
}

function Inline(text) {
	return Escape(text).replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>");
}

function ReadingPanel(lines, width) {
	var panel = new Swing.JPanel(new Awt.BorderLayout(0, 0));
	panel.setBackground(Rgb(CARD));
	panel.setAlignmentX(Awt.Component.LEFT_ALIGNMENT);
	panel.setBorder(Swing.BorderFactory.createCompoundBorder(
		Swing.BorderFactory.createLineBorder(Rgb(FRAME), 1),
		Swing.BorderFactory.createEmptyBorder(14, 18, 16, 18)));
	panel.add(TextLabel(InfoHtml(lines), width - 2 - 36, Face(15), INK),
		Awt.BorderLayout.CENTER);
	var h = panel.getPreferredSize().height;
	panel.setPreferredSize(new Awt.Dimension(width, h));
	panel.setMaximumSize(new Awt.Dimension(width, h));
	return panel;
}

// ===========================================================================
// helpers
// ===========================================================================

function ReadFile(path) {
	if (!new JFile(path).exists()) return null;
	return "" + IJ.openAsString(path);
}

/* A file a script wrote in UTF-8 (Flat-field run.js writes the dark reference
 * so), read as UTF-8. IJ.openAsString reads in the JVM's default, which on a
 * Java 8 Fiji is not UTF-8, so a folder name with an accent read back as
 * another name. null when there is no file, as ReadFile.
 */
function ReadFileUtf8(path) {
	var f = new JFile(path);
	if (!f.exists()) return null;
	return "" + new Packages.java.lang.String(Packages.java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8");
}

function EnsureSlash(p) {
	var s = ("" + p).replace(/\\/g, "/");
	return (s.length > 0 && s.charAt(s.length - 1) === "/") ? s : s + "/";
}

// Labels are HTML, so any text from the manifest or from a folder name is markup
// until it is escaped. An experiment folder is named by a person.
function Escape(s) {
	return ("" + s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}

// The dialog alone - this file writes nothing to the Log.
function Fatal(message) {
	IJ.error("FluoroMAP", message);
}
