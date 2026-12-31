//////////////////////////////////////////////////////////////////////////////
// FluoroMAP - 3.5 Optional quality check
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// Rapid assessment of individual cells with deletion of poorly segmented ones.
// Cells are pooled across all conditions and presented in the order chosen on
// the window the check opens on - smallest to largest outline, largest to
// smallest, or random - with no file's name shown.
// A page of cells is shown as one grid in a window of its own; click a bad cell
// once to reject it (red), twice if it is two cells the outline did not split
// (yellow), a third time to clear it, and press a button on the window's strip
// to resolve the page. The first pages are drawn one at a time, while the page
// size, the scale bar, the channels shown and their colors can still change;
// then every page is drawn before the rest are shown. After the last page,
// every yellow cell goes through Cell separation's paintbrush and is saved as
// the cells it was cut into. See
// "Quality check grid.js", which builds the grid and its window, FileOpener
// and SeparateMarked.
//
// Order is set once, when the manifest is built, and written to it; the
// manifest is authoritative from that point on. A resume asks nothing and
// measures nothing.
//
// During a run:
//   QC manifest.csv    written once, holds the order
//   QC progress.txt    append-only, one line per cell per page resolved; a page
//                      resolved again after "Previous page" appends again, and the
//                      LAST line for a cell is its decision (ReadProgress)
//   Quality check separation ledger.txt
//                      append-only, a Started and a Done line round every cell
//                      separation saves, naming the new files
// Appending is the only mutation during the pages. A separation saves its new
// cells between its ledger lines, so a crash part way is undone on resume.
// Rejected files, and the originals of separated cells, are moved in a single
// pass after the last separation, so a crash never leaves the folder in a state
// the manifest disagrees with.
//
// Formatting mirrors 3_Cell_separation.ijm.
//////////////////////////////////////////////////////////////////////////////

/////////////////////////// initialize variables ////////////////////////////
// Declared at the top: anything read inside a function has to live here.
	var FilePath;
	var StoredParameters;
	var DocPath;
	var DocManifests;
	var DocStaging;
	var DocExclusions;
	var DocDiagnostics;
	var DocRecords;
	//Holds one file per stage run, assembled into the Segmentation record and
	//pruned when it is written. Scaffolding, not a record.
	var DocTrail;
	/* Any incomplete-input warning the operator chose to continue past, kept
	 * so the trail entry can carry it into the Segmentation record. A warning
	 * that can be clicked away and forgotten makes the document unreliable
	 * and silent about being unreliable - see ConfirmDespite.
	 */
	var PartialNote = "";
	//Required by the shared helper block at the end of this file, which is
	//byte-identical in every macro and declares its dependencies the same way
	var ExcludedNames;
	//Slice position of each original channel, set by EnsureChannelLabels.
	//Required by the shared block: ActualChannel indexes it and does not guard.
	var channelPosition;
	//1 when a condition's sub-folders are read as time series - see ConditionSourceEntries
	var SeriesFoldersOn = 0;
	//Config channels Setup marked brightfield - see ChannelIsBrightfield
	var BrightfieldChannels = "";
	//The memory checks' share of the free heap, and their last reading (the block's MemoryCanUse, MemoryFits)
	var MEMORY_SHARE = 0.9;
	var MemoryHave = -1;
	//G1's region in bytes, -2 until HeapRegionBytes reads it once a run
	var HeapRegion = -2;
	//Width of the ImageJ main window in pixels, measured by RaiseMainWindow.
	//Required by the shared block: PlaceTopOperatorDialog reads it, and a
	//function that writes an undeclared enclosing-scope scalar silently creates
	//a local instead - no error, no effect.
	var MainWindowW = 0;
	var MainWindowH = 0;
	var CellsToOpen;
	var ManifestPath;
	var ProgressPath;
	var RelPaths;
	var Status;
	var MetaLine;
	/* THE ORDER THE SELECTIONS ARE SHOWN IN, asked on the
	 * window this check opens on when it builds a selection list (OrderWindow)
	 * and fixed by the list from then on. The three are the window's buttons,
	 * the list's Order= and the record's words; ORDER_GO is the blue button
	 * that goes on. QcOrder is the one in force, "" for a list that names
	 * none. OrderScripted is a harness's answer in the operator's place, the
	 * text OptionsSheet.show would return, "" for the window.
	 */
	var ORDER_SMALL = "Smallest to largest";
	var ORDER_LARGE = "Largest to smallest";
	var ORDER_RANDOM = "Random";
	var ORDER_GO = "Start quality check";
	var QcOrder = "";
	var OrderScripted = "";
	//The order window's script, Setup's options sheet - see SheetLoad
	var SHEET_REL = "Shared scripts/Options sheet.js";
	var SheetSource = "";
	/* Which cell set the manifest was built on - see CurrentCellSet - and the
	 * one line the startup dialog shows when that has changed and the check
	 * starts over.
	 */
	var CellSet = "";
	var CellSetNote = "";
	var CellsMoved = 0;
	//Rejects RestoreRejected could not move back, said by StartNewRun
	var RestoreFailed = 0;
	//Cells that survived the check. Written to the stage counts so the main
	//menu can mark this step complete - see CellsKeptCount.
	var CellsKept = 0;
	//Every terminal dialog in the pipeline ends by naming the macro that comes
	//next. Held in one variable so a macro's several completion paths cannot
	//drift apart.
	var MoveFailures = 0;
	/* THE TWO SETTINGS ON THE PAGE WINDOW'S STRIP: the
	 * selections a page shows, at most 30 (50 left each too small to judge),
	 * and the scale bar on every tile, in microns, 0 none. Every session opens
	 * on PAGE_SIZE_AT and BAR_AT, by position, and neither is stored: both are
	 * display only. See FileOpener.
	 */
	var PAGE_SIZES = newArray(6, 9, 12, 15, 20, 30);
	var PAGE_SIZE_AT = 3;
	var BAR_LENGTHS = newArray(0, 2, 5, 10, 20, 50);
	var BAR_AT = 3;
	var PageSizeAt = 3;
	var BarAt = 3;
	var ScaleBarUm = 10;
	/* THE CHANNEL COLORS ON THE PAGE WINDOW'S STRIP: a
	 * dropdown for each channel Setup included, a position in ColorNames(),
	 * every one opening on 0, Unchanged, the color the selection was saved in.
	 * ColorChosenAt is what the dropdowns say, handed back by every press so
	 * the next window opens on it. ColorShownAt is what pages are drawn in:
	 * Recolor channels and Accept copy the one onto the other. Display only,
	 * as the two settings above are: nothing is stored and no file takes a
	 * color. See RecolorShown.
	 */
	var ColorChannels = newArray(0);
	var ColorChannelNames = newArray(0);
	var ColorChosenAt = newArray(0);
	var ColorShownAt = newArray(0);
	/* WHICH CHANNELS THE PAGES SHOW, by the same positions: 1 hidden, 0 shown,
	 * every one opening shown. A Hide or Show button on the strip answers at
	 * once, so this is both what the buttons say and what pages are drawn with.
	 * Display only, as the colors are: nothing is stored and no file is touched.
	 * See HideChannels.
	 */
	var ChannelHiddenAt = newArray(0);
	// The grid - see LoadQualityGrid and "Quality check grid.js"
	var GRID_REL = "1 ROI selection/Automated ROI selection/Quality check grid.js";
	//The file's text, read once per run. Every call evaluates all of it.
	var GridSource = "";
	//The page window's materials, Smart settings' (SmartRound, FieldView,
	//BenchView) - see PageCall
	var WINDOWS_REL = "1 ROI selection/Automated ROI selection/Thresholding windows.js";
	var WindowsSource = "";
	//The page window's buttons, as its answer names them. QC_REDRAW is no
	//button: the window answers it when a setting on its strip changes.
	var QC_PREVIOUS = "Previous page";
	var QC_DRAW = "Draw next page";
	var QC_ACCEPT = "Accept settings and draw all pages";
	var QC_NEXT = "Next page";
	var QC_FINISH = "Finish";
	var QC_REDRAW = "Redraw page";
	var QC_RECOLOR = "Recolor channels";
	//The progress readout's step while pages are drawn - see PreparePage
	var PpShown = 0;
	// Cell separation's brush, for cells marked yellow - see SeparateMarked
	var BRUSH_REL = "1 ROI selection/Automated ROI selection/Cell separation brush.js";
	var BrushSource = "";
	//The size cutoff, from the config, which a separated piece must reach.
	//NaN when the config has none, and on a hand-drawn set; only a separation
	//needs it.
	var CellSizeUm2 = NaN;
	/* WHICH SEGMENTATION MADE THE SET, from the experiment's branch
	 * (ReadSettingsFile). HandDrawn is 1 when Draw ROIs saves its selections, 0
	 * when Segmentation does, thresholded or Cellpose's alike. StageName is that
	 * step as every message here names it, and SetManifest its image list, whose
	 * Created= stamp is the set's identity (CurrentCellSet).
	 */
	var HandDrawn = 0;
	var StageName = "Segmentation";
	var SetManifest = "Cell separation manifest.csv";
	var SetProgress = "Cell separation progress.txt";
	/* THE SMALLEST PIECE A CUT MAY LEAVE OF A HAND-DRAWN SELECTION, as a share of
	 * that selection's own area. Drawing sets no size cutoff, and one left in the
	 * config by another branch describes other selections. Some floor is needed:
	 * a brush stroke leaves slivers along the outline, and each would be saved as
	 * a selection. A share follows what was drawn, whatever it is, and shows as
	 * the white circle on the separation screen, as the cutoff does.
	 */
	var HAND_PIECE_SHARE = 0.05;
	//The separation ledger - see SeparateMarked and UndoSeparations
	var SeparationLedgerPath = "";
	//The pages, built before the first is shown - see PreparePages
	var PageDir = "";
	var PageTiles = newArray(0);
	//Cells separated, and the cells they became, for the record and the summary
	var CellsSeparated = 0;
	var PiecesMade = 0;
	/* THE COLUMN ON THE LEFT KEPT FOR THE SEPARATION SCREEN'S DIALOG, in
	 * pixels, and its picture is zoomed to fit the screen to its right. A pixel
	 * figure because a dialog's width is a pixel figure that does not scale
	 * with the screen. An ESTIMATE: the widest row is the paint instructions,
	 * near 350 px. If the dialog ever lands on the picture, this is the number
	 * to change.
	 */
	var QC_COLUMN = 420;
	//The page's size, and the page window's top, from QualityPage.size
	var GridW = 0;
	var GridH = 0;
	var PageTop = 0;

/* Nothing from a previous macro survives into this one.
 *
 * Every window this pipeline works with is addressed by title, and the titles
 * repeat from macro to macro - "Original Image" above all. A run that ended
 * early, was stopped by the operator, or simply left its last image on screen
 * hands those titles to the next macro, where selectImage() finds the old window
 * and a whole pass is assembled from the previous stage's pixels. No error is
 * raised anywhere along the way.
 *
 * this macro is not handed an image. It opens every image it works on, from
 * disk, and reads nothing about what was open when it started - so there is
 * nothing here that closing could take away.
 *
 * It is also what makes setBatchMode("exit and display") predictable: that call
 * reveals every hidden image, so one left hidden by a killed run would appear
 * beside the image the operator is meant to be looking at.
 *
 * first, and nothing image-dependent before it. close("*") is safe with no
 * images open, but setColor() and resetThreshold() both throw "There are no
 * images open" [rulebook] - so this stays above anything that touches pixels.
 */
close("*");

// Read stored parameters
StoredParameters = ConfigPath();
ReadSettingsFile();
//Before anything is built or resumed, so an incomplete installation stops the
//run before a manifest exists rather than at the first page
LoadQualityGrid();
//Pinned top-left and raised at the start of every operation - it carries the
//progress bar, and it is the one window nothing else in this pipeline places.
RaiseMainWindow();

/* Stage-named, to match the manifests written by 1.1 and 3. "QC" was overloaded
 * three ways in this pipeline - macro 2's saturation QC record and 1.3's QC
 * visualization mode are unrelated to these files.
 */
EnsureDocFolder();
ManifestPath = DocFile("Quality check manifest.csv");
ProgressPath = DocFile("Quality check progress.txt");
SeparationLedgerPath = DocFile("Quality check separation ledger.txt");

/* Is the step that made the selections finished, and still current? Selections
 * saved after this check would not be in it. In a repeat no one is there to
 * continue past it, so it stops the run.
 */
SetNote = SourceCompleteness(StageName, SetManifest, SetProgress, "CellsSaved");
if (SetNote != "") {
	snRepeat = RepeatValue("source");
	if (snRepeat != "") exit(SetNote + "\n \nThe rest of the repeat analysis runs without you, so it cannot continue\npast this and stops here.");
	SetNote = ConfirmDespite(SetNote);
}

//Build a new manifest or resume an existing one
PrepareRun();

/* NOTHING IS ASKED HERE. The page size and the scale bar are on the page
 * window's strip, and the first pages are drawn one at a time until they are
 * accepted - see FileOpener. Page size can change freely between sessions:
 * the manifest fixes the order, and pages are only slices of it.
 */

//Nothing left over from a previous macro should sit alongside the grid
close("*");

//The page window's color dropdowns, one for each channel Setup included
ReadColorChannels();

//Serve the pending cells a page at a time
FileOpener();

//Every cell marked yellow, through Cell separation's brush
SeparateMarked();

ConsolidateManifest();
CheckLine = SetCheckLine();
MoveRejected();
/* Recorded after the move, and it is what marks this step complete in the main
 * menu - this stage wrote no stage count at all before, so it showed as unrun
 * however many times it had finished.
 *
 * The number is what SURVIVED the check rather than what it was handed, because
 * that is what the measurement routines will find in Individual Selections. Assigned
 * first as house style.
 */
CellsKept = CellsKeptCount();
RecordStageCount("CellsKept", CellsKept);

/* Appended to the Segmentation record rather than written as a trail entry.
 *
 * This program runs AFTER the record is minted - it is downstream of the stage
 * that mints it - so it has no place in the traceback. Nothing else about it
 * needs recording: it applies no settings of its own; it removes cells, and
 * splits cells with the size cutoff Image processing set, or on a hand-drawn set
 * down to HAND_PIECE_SHARE of the selection cut, which its section says. See
 * AppendQualityCheckLine, which writes the section's heading with the time it
 * ran, and makes a second QC pass replace its own section rather than leaving
 * two contradictory counts in the document.
 *
 * Rejected is counted from the decisions, not from the files moved: a separated
 * cell's original is moved with the rejects, and is not one.
 *
 * Assigned first as house style; a call may not lead a concatenation.
 */
qcLine = QualityRecordLines();
AppendQualityCheckLine(qcLine);
//The order, for a later analysis to offer as its default (Repeat analysis)
if (QcOrder != "") RepeatSettingsPatch("QC.Order", QcOrder);

setBatchMode(false);
//A separated cell's original is moved with the rejects, so the moved count
//includes it; this line says how many of those there were
SeparatedLine = "";
if (CellsSeparated > 0) SeparatedLine = "\n" + d2s(CellsSeparated, 0) + " marked as two objects were separated into " + d2s(PiecesMade, 0);
//The Log holds the stage-count warning as well as any move failures. Closing it
//unconditionally would discard them before the operator saw the summary.
//MoveFailures still gates this: RestoreRejected and MoveRejected print per
//file failures that have no CSV of their own yet.
if (MoveFailures == 0) close("Log");
endMsg = AssessedWords();
endMsg = endMsg + SeparatedLine + CheckLine;
EndOfRun("Quality check complete", endMsg, "", "");
exit;


/////////////////////////// file opener and sorter /////////////////////////////
/* ONE PAGE AT A TIME, IN A WINDOW OF ITS OWN, UNTIL THE SETTINGS ARE ACCEPTED;
 * THEN EVERY PAGE BUILT BEFORE THE REST ARE SHOWN.
 *
 * A page is one picture: PreparePage opens the page's cells hidden, styles each
 * for appraisal exactly as the old tiled windows were, has QualityGrid.build
 * render them onto one grid image at one shared scale, outlines and scale bars
 * burned in, and saves it to PageDir. ShowPage shows it in QualityPage's window,
 * centred and as large as the screen allows, the page above and the buttons
 * below, built as Smart settings' round is. Nothing of it comes on screen in
 * ImageJ.
 *
 * THE SETTINGS ARE ON THE PAGES THEMSELVES. The run opens on the first page
 * alone, drawn at PAGE_SIZE_AT and BAR_AT, with Selections per page and Scale
 * bar on the window's strip; a change draws the page again with it, from the
 * same selection. Draw next page records the page and draws the next one alone.
 * Accept settings and draw all pages records the page and draws every page at
 * the settings accepted, with a percentage in the Log; every page after that,
 * back or forward, opens from disk in a moment.
 *
 * THE CHANNEL COLORS ARE ON THE STRIP TOO, BUT A CHANGE TO ONE DOES NOTHING
 * YET. Recolor channels draws the page shown again in the
 * colors the dropdowns say, and the pages drawn one at a time after it stay in
 * them. No other page is touched until Accept, which draws every page in what
 * the dropdowns say then, whether or not Recolor channels was pressed for it.
 * Display only: see RecolorShown.
 *
 * EACH CHANNEL CAN BE HIDDEN THERE TOO. A Hide or Show button answers at once,
 * as a setting changed does: the same cells are drawn again without the channel
 * or with it, nothing recorded, and every later page and the separation screen
 * keep what the buttons say. Display only: see HideChannels.
 *
 * EVERY BUTTON RECORDS THE PAGE: no mark Keep, red Reject, yellow Separate.
 * Separate is not final - SeparateMarked takes those cells through the brush
 * once every page is done. A setting changed records nothing: the marks are
 * held by cell (fiHeld) and come back on the cells still on the page drawn
 * again.
 *
 * WHICH CELLS A PAGE HOLDS. Before Accept a page is the CellsToOpen pending
 * cells from fiB on, so Previous page steps back by the size in force. At
 * Accept the pages become fixed slices of the cells still pending when this run
 * started, cut so that one begins at the first cell not yet shown (PageStarts):
 * the first slice may be short. Previous page reaches every one of them with
 * its recorded decisions marked, and its press records that page again. Pages
 * finished in an earlier session are not reachable: their cells are no longer
 * pending.
 *
 * CLOSING THE WINDOW STOPS THE PROGRAM, as closing a Smart settings window
 * does. Nothing on the page it showed is recorded, so starting this program
 * over resumes on it.
 */
function FileOpener() {
	fiPending = newArray(0);
	for (q = 0; q < RelPaths.length; q++) {
		if (Status[q] == "Pending") fiPending = Array.concat(fiPending, q);
	}
	if (fiPending.length == 0) return;
	fiBefore = RelPaths.length - fiPending.length;
	//The mark each pending cell shows, by its place in fiPending: "0" none, "1"
	//reject, "2" separate; the last it was given, recorded or not
	fiHeld = newArray(fiPending.length);
	for (j = 0; j < fiPending.length; j++) fiHeld[j] = "0";

	MeasureScreen();
	PageDir = getDirectory("temp") + "FluoroMAP Quality check pages/";
	ClearPages();
	File.makeDirectory(PageDir);
	PageSizeAt = PAGE_SIZE_AT;
	BarAt = BAR_AT;
	CellsToOpen = PAGE_SIZES[PageSizeAt];
	ScaleBarUm = BAR_LENGTHS[BarAt];
	fiAccepted = false;
	fiStarts = newArray(0);
	//The red line on the window: the reason a check started over, on the first
	//page shown, and nothing after
	fiWarn = CellSetNote;
	//The order in words, on every page's note (OrderNote)
	fiOrder = OrderNote();
	fiB = 0;
	fiPage = 0;
	while (fiB < fiPending.length) {
		fiFirst = false;
		if (fiAccepted) {
			fiB = fiStarts[fiPage];
			fiLast = fiPending.length;
			if (fiPage + 1 < fiStarts.length) fiLast = fiStarts[fiPage + 1];
			fiPath = PageDir + "Page " + d2s(fiPage, 0) + ".tif";
			fiTiles = PageTiles[fiPage];
			if (fiPage == 0) fiFirst = true;
		} else {
			fiLast = minOf(fiB + CellsToOpen, fiPending.length);
			fiPath = PageDir + "Page being set.tif";
			PpShown = 0;
			print("\\Clear");
			fiTiles = PreparePage(fiPending, fiB, fiLast, fiPath, 0, 2 * (fiLast - fiB));
			close("Log");
			if (fiB == 0) fiFirst = true;
		}
		fiEnd = false;
		if (fiLast == fiPending.length) fiEnd = true;
		fiMarks = "";
		for (j = fiB; j < fiLast; j++) fiMarks = fiMarks + fiHeld[j];
		fiFrom = fiBefore + fiB + 1;
		fiTo = fiBefore + fiLast;
		fiWhich = "Selections " + d2s(fiFrom, 0) + "-" + d2s(fiTo, 0);
		if (fiFrom == fiTo) fiWhich = "Selection " + d2s(fiTo, 0);
		fiNote = fiWhich + " of " + d2s(RelPaths.length, 0) + fiOrder + " "
			+ "Click a selection once to reject it (red), twice if it is two objects (yellow), a third time to clear it.";
		if (!fiAccepted) fiNote = fiNote + " Choose the page size, scale bar, channels and colors at the bottom left, then accept them to draw the pages.";
		fiSettings = true;
		if (fiAccepted) fiSettings = false;
		fiSpec = PageSpec(fiNote, fiWarn, fiPath, fiTiles, fiMarks, fiSettings, fiFirst, fiEnd);
		fiAnswer = PageCall("'' + QualityPage.show(" + fiSpec + ");");
		fiWarn = "";

		if (fiAnswer == "CANCEL") exit("Quality check stopped: its window was closed.\n \n"
			+ "Nothing has been recorded for selections " + d2s(fiFrom, 0) + "-" + d2s(fiTo, 0) + ", so starting this\n"
			+ "program over resumes on them. Every page before them is kept.");
		if (fiAnswer == "HEADLESS") exit("Quality check needs a screen, because you judge its pages by eye.");
		fiLines = split(fiAnswer, "\n");
		fiButton = GetStoredParameter(fiLines, "button");
		fiGot = GetStoredParameter(fiLines, "marks");
		if (fiButton == "") exit("Quality check could not show the page with selections " + d2s(fiFrom, 0) + "-" + d2s(fiTo, 0) + ".\n \n"
			+ "Nothing has been recorded for this page, so starting this program\nover resumes on it.\n \nDetails for a bug report: [" + fiAnswer + ""
			+ "]");
		if (lengthOf(fiGot) != fiLast - fiB) exit("The page window returned marks for " + lengthOf(fiGot) + " selections on a page of " + (fiLast - fiB) + ".\n \n"
			+ "Nothing has been recorded for this page.");
		for (i = 0; i < fiLast - fiB; i++) fiHeld[fiB + i] = substring(fiGot, i, i + 1);
		ReadChosenColors(fiLines);
		ReadHiddenChannels(fiLines);

		//The colors chosen, on the page shown: the same cells from fiB, nothing recorded
		if (fiButton == QC_RECOLOR) {
			ShowChosenColors();
			continue;
		}

		//A setting changed or a channel hidden or shown: the same cells from fiB,
		//drawn again, nothing recorded
		if (fiButton == QC_REDRAW) {
			fiSize = parseInt(GetStoredParameter(fiLines, "size"));
			fiBar = parseInt(GetStoredParameter(fiLines, "bar"));
			if (!isNaN(fiSize)) {
				if (fiSize >= 0) {
					if (fiSize < PAGE_SIZES.length) PageSizeAt = fiSize;
				}
			}
			if (!isNaN(fiBar)) {
				if (fiBar >= 0) {
					if (fiBar < BAR_LENGTHS.length) BarAt = fiBar;
				}
			}
			CellsToOpen = PAGE_SIZES[PageSizeAt];
			ScaleBarUm = BAR_LENGTHS[BarAt];
			continue;
		}
		fiKnown = false;
		if (fiButton == QC_PREVIOUS) fiKnown = true;
		if (fiButton == QC_DRAW) fiKnown = true;
		if (fiButton == QC_ACCEPT) fiKnown = true;
		if (fiButton == QC_NEXT) fiKnown = true;
		if (fiButton == QC_FINISH) fiKnown = true;
		if (!fiKnown) exit("The page window gave an answer FluoroMAP cannot read: [" + fiButton + "].\n \n"
			+ "Nothing has been recorded for this page.");

		for (i = 0; i < fiLast - fiB; i++) {
			fiState = fiHeld[fiB + i];
			decision = "Keep";
			if (fiState == "1") decision = "Reject";
			if (fiState == "2") decision = "Separate";
			row = fiPending[fiB + i];
			Status[row] = decision;
			File.append(row + "," + RelPaths[row] + "," + decision, ProgressPath);
		}

		if (fiButton == QC_ACCEPT) {
			fiAccepted = true;
			ShowChosenColors();
			fiStarts = PageStarts(fiLast, fiPending.length, CellsToOpen);
			PrepareAllPages(fiPending, fiStarts);
			fiPage = 0;
			for (k = 0; k < fiStarts.length; k++) {
				if (fiStarts[k] == fiLast) fiPage = k;
			}
			//Accept is not offered on the last page, so a page starts at fiLast
			if (fiLast >= fiPending.length) fiB = fiPending.length;
			continue;
		}
		if (fiButton == QC_PREVIOUS) {
			if (fiAccepted) {
				if (fiPage > 0) fiPage = fiPage - 1;
			} else {
				fiB = maxOf(0, fiB - CellsToOpen);
			}
			continue;
		}
		//Draw next page, Next page or Finish
		if (fiAccepted) {
			fiPage = fiPage + 1;
			if (fiPage >= fiStarts.length) fiB = fiPending.length;
		} else {
			fiB = fiLast;
		}
	}
	ClearPages();
}

/* The page starts once the settings are accepted: slices of psSize over psN
 * pending cells, one starting at psAt, the first cell not yet shown. The
 * slices before it are cut back from there, so the first may be short.
 */
function PageStarts(psAt, psN, psSize) {
	psOut = newArray(0);
	psFrom = psAt % psSize;
	if (psFrom > 0) psOut = Array.concat(psOut, 0);
	for (ps = psFrom; ps < psN; ps = ps + psSize) psOut = Array.concat(psOut, ps);
	return psOut;
}

/* The page window's spec (QualityPage, "Quality check grid.js"). Every string
 * goes through EndOfRunQuote, the shared block's quoting, so a path's
 * backslashes and any quote reach the script as written.
 */
function PageSpec(psNote, psWarn, psPath, psTiles, psMarks, psSettings, psFirst, psLast) {
	psSizes = "";
	for (k = 0; k < PAGE_SIZES.length; k++) {
		if (k > 0) psSizes = psSizes + ", ";
		psSizes = psSizes + d2s(PAGE_SIZES[k], 0);
	}
	psBars = "";
	for (k = 0; k < BAR_LENGTHS.length; k++) {
		if (k > 0) psBars = psBars + ", ";
		psBars = psBars + d2s(BAR_LENGTHS[k], 0);
	}
	psChannels = "";
	psColors = "";
	psHidden = "";
	for (k = 0; k < ColorChannelNames.length; k++) {
		if (k > 0) psChannels = psChannels + ", ";
		if (k > 0) psColors = psColors + ", ";
		if (k > 0) psHidden = psHidden + ", ";
		psChannels = psChannels + EndOfRunQuote(ColorChannelNames[k]);
		psColors = psColors + d2s(ColorChosenAt[k], 0);
		psHidden = psHidden + d2s(ChannelHiddenAt[k], 0);
	}
	psColorList = ColorNames();
	psColorNames = "";
	for (k = 0; k < psColorList.length; k++) {
		if (k > 0) psColorNames = psColorNames + ", ";
		psColorNames = psColorNames + EndOfRunQuote(psColorList[k]);
	}
	psS = "false";
	if (psSettings) psS = "true";
	psF = "false";
	if (psFirst) psF = "true";
	psL = "false";
	if (psLast) psL = "true";
	psUnit = fromCharCode(181) + "m";
	psLabels = "{previous: " + EndOfRunQuote(QC_PREVIOUS) + ", draw: " + EndOfRunQuote(QC_DRAW)
		+ ", accept: " + EndOfRunQuote(QC_ACCEPT) + ", next: " + EndOfRunQuote(QC_NEXT)
		+ ", finish: " + EndOfRunQuote(QC_FINISH) + ", redraw: " + EndOfRunQuote(QC_REDRAW)
		+ ", recolor: " + EndOfRunQuote(QC_RECOLOR)
		+ ", hide: 'Hide', show: 'Show', lastShown: 'Keep at least one channel shown'"
		+ ", size: 'Selections per page', bar: 'Scale bar', none: 'None'"
		+ ", marks: ['', 'Reject', 'Separate']}";
	psSpec = "{title: 'Quality check', note: " + EndOfRunQuote(psNote) + ", warning: " + EndOfRunQuote(psWarn)
		+ ", page: " + EndOfRunQuote(psPath) + ", tiles: " + EndOfRunQuote(psTiles) + ", marks: " + EndOfRunQuote(psMarks)
		+ ", settings: " + psS + ", sizes: [" + psSizes + "], size: " + d2s(PageSizeAt, 0)
		+ ", bars: [" + psBars + "], bar: " + d2s(BarAt, 0) + ", unit: " + EndOfRunQuote(psUnit)
		+ ", channels: [" + psChannels + "], colorNames: [" + psColorNames + "], colors: [" + psColors + "], hidden: [" + psHidden + "]"
		+ ", first: " + psF + ", last: " + psL + ", labels: " + psLabels
		+ ", center: true, x: 0, y: " + d2s(PageTop, 0) + ", scripted: ''}";
	return psSpec;
}

/* The page's size and the page window's top, measured once a run: the screen
 * does not change part way through one. See QualityPage.size, which measures a
 * strip with every control on it, so every page of the run is one size.
 */
function MeasureScreen() {
	msSpec = PageSpec("", "", "", "", "", true, false, false);
	msSize = PageCall("'' + QualityPage.size(" + msSpec + ");");
	msParts = split(msSize, ",");
	if (msParts.length != 3) exit("Quality check could not measure the screen to size its pages.\n \n"
		+ "Details for a bug report: [" + msSize + "]");
	GridW = parseInt(msParts[0]);
	GridH = parseInt(msParts[1]);
	PageTop = parseInt(msParts[2]);
}

/* EVERY PAGE, BUILT AND SAVED, once the settings are accepted: page k holds
 * paPending[paStarts[k]] up to the next start. Only one page's cells are ever
 * open at once. The saved pages carry no mark and no filename: they are
 * pixels, and the order is the manifest's.
 *
 * TWO STEPS A CELL, so 100% means the last page is saved. A cell counts once
 * when it is opened and styled, and again when the page holding it is built
 * and saved. Counting openings alone reached 100% with the last page still to
 * draw, a few seconds of a finished readout over a run still working.
 */
function PrepareAllPages(paPending, paStarts) {
	PageTiles = newArray(paStarts.length);
	PpShown = 0;
	paDone = 0;
	paSteps = 2 * paPending.length;
	print("\\Clear");
	for (pa = 0; pa < paStarts.length; pa++) {
		paLast = paPending.length;
		if (pa + 1 < paStarts.length) paLast = paStarts[pa + 1];
		paPath = PageDir + "Page " + d2s(pa, 0) + ".tif";
		paTiles = PreparePage(paPending, paStarts[pa], paLast, paPath, paDone, paSteps);
		PageTiles[pa] = paTiles;
		paDone = paDone + 2 * (paLast - paStarts[pa]);
	}
	//The readout has done its job
	close("Log");
}

/* ONE PAGE, BUILT AND SAVED: ppPending[ppB] up to ppLast, at CellsToOpen's
 * layout and ScaleBarUm, saved to ppPath. Returns its tile rectangles
 * (QualityGrid.tilesOf). ppDone and ppSteps place it on the progress readout,
 * two steps a cell (PrepareAllPages).
 *
 * In ImageJ's temp folder, not the experiment: it is display scaffolding,
 * rebuilt on every run, and ClearPages removes it once the last page is
 * resolved. A run stopped part way leaves it behind, and the next run clears
 * it first.
 */
function PreparePage(ppPending, ppB, ppLast, ppPath, ppDone, ppSteps) {
	ppIDs = "";
	ppOpened = newArray(0);
	/* Batch mode is entered so open() never creates a titled window: the
	 * cells are never shown, only the grid built from them, and a cell's
	 * real filename must not reach a title bar even for an instant.
	 */
	setBatchMode(true);
	for (j = ppB; j < ppLast; j++) {
		row = ppPending[j];
		//Assigned first: a user function call cannot be an argument to a
		//built-in, only the right-hand side of a bare `=`
		cellFile = CellPath(RelPaths[row]);
		open(cellFile);
		rename("");
		/* AN ASSERTION, a backstop: an individual cell is a crop of an image
		 * Setup flattened, so a stack here means an image bypassed Image
		 * processing's and Cell separation's guards.
		 * Indexed, not named - this macro blanks titles for blinding, and
		 * naming a file in the abort message would undo that for the rest of
		 * the pass.
		 */
		zWhich = "selection " + d2s(row, 0) + " on the selection list";
		zAdvice = "Then re-run Image processing and " + StageName + ", and start this\nquality check over.";
		RejectZStack(zWhich, zAdvice);
		//At the display Image processing saved, in grey: the grid burns
		//in exactly what this sets
		StyleSavedDisplay();
		RecolorShown();
		HideChannels();
		// Identity is tracked by image ID, not title. Titles are blanked for
		// blinding and are therefore not unique.
		ppOpened = Array.concat(ppOpened, getImageID());
		if (ppIDs != "") ppIDs = ppIDs + ",";
		ppIDs = ppIDs + d2s(getImageID(), 0);
		PpShown = ReportProgressStep(ppDone + j - ppB + 1, ppSteps, PpShown, "Preparing the quality check", "prepared");
	}
	newImage("Quality check", "RGB black", GridW, GridH, 1);
	ppGrid = getImageID();
	ppCall = "QualityGrid.build(" + d2s(ppGrid, 0) + ", '" + ppIDs + "', " + d2s(ScaleBarUm, 6) + ");";
	ppAnswer = GridCall(ppCall);
	if (ppAnswer != "built") exit("Quality check could not draw the page with selections " + (RelPaths.length - ppPending.length + ppB + 1) + "-" + (RelPaths.length - ppPending.length + ppLast) + ".\n \n"
		+ "Nothing has been recorded for this page, so starting this program\nover resumes on it.\n \nDetails for a bug report: [" + ppAnswer + ""
		+ "]");
	ppTiles = GridCall("QualityGrid.tilesOf(" + d2s(ppGrid, 0) + ");");
	for (i = 0; i < ppOpened.length; i++) {
		selectImage(ppOpened[i]);
		close();
	}
	selectImage(ppGrid);
	saveAs("Tiff", ppPath);
	close();
	PpShown = ReportProgressStep(ppDone + 2 * (ppLast - ppB), ppSteps, PpShown, "Preparing the quality check", "prepared");
	setBatchMode(false);
	return ppTiles;
}

//Deletes the saved pages and their folder. Only files this run's pages use the
//names of are ever there, so everything in it goes.
function ClearPages() {
	if (PageDir == "") return;
	if (!File.isDirectory(PageDir)) return;
	cpFiles = getFileList(PageDir);
	for (cp = 0; cp < cpFiles.length; cp++) ok = File.delete(PageDir + cpFiles[cp]);
	ok = File.delete(PageDir);
}

/* THE CELL AT THE SAVED IMAGES' RULE, on the current
 * image. Each channel keeps the floor its file carries (the field's background,
 * from Image processing's CellDisplayBase) and takes its white point the way
 * Image processing took the field's: the 99.5th percentile of the pixels inside
 * the outline above that floor (CellCeiling, CellDisplayBase's rule on this
 * cell). So a cell brighter than the field's cells comes down to the white
 * point the field's saved image gave them, and a dimmer one comes up to it. In
 * each channel's own colour, through the display gamma as every judging screen
 * is. A brightfield channel, a 32-bit one, a cell with no outline, and a
 * channel with nothing inside the outline above the floor keep the file's range.
 *
 * The channels are added as a composite adds them; the grid's render scales
 * down any pixel whose sum passes full brightness, keeping its hue
 * (QualityGrid.render), so overlapping channels do not blow out to yellow or
 * white. Grey would lose the colour that tells one channel's structure from another's
 * (an unexpected cluster in one channel could not be seen); the
 * brightest grey channel alone hid every other.
 *
 * Display only: no pixel changes, and nothing is saved from the styled cell
 * (SavePieces reopens the file). An RGB cell is left as it is. Leaves no
 * selection: Duplicate would crop to one.
 */
function StyleSavedDisplay() {
	run("Select None");
	if (bitDepth() == 24) return;
	getDimensions(ssdW, ssdH, ssdC, ssdZ, ssdT);
	ssdOutline = 0;
	if (Overlay.size > 0) ssdOutline = 1;
	for (ssdS = 1; ssdS <= ssdC; ssdS++) {
		//Stack.setChannel clamps on a single-image window
		if (ssdC > 1) Stack.setChannel(ssdS);
		getMinAndMax(ssdLo, ssdHi);
		ssdCh = PlaneChannel(ssdS);
		ssdBright = ChannelIsBrightfield(ssdCh);
		if (ssdBright != 1) {
			if (ssdOutline == 1) {
				ssdCeil = CellCeiling(ssdS, ssdLo);
				if (!isNaN(ssdCeil)) ssdHi = ssdCeil;
			}
		}
		setMinAndMax(ssdLo, ssdHi);
		if (ssdBright != 1) autoBrightnessCurve(0.5);
	}
	if (ssdC > 1) {
		Stack.setChannel(1);
		Property.set("CompositeProjection", "Sum");
		Stack.setDisplayMode("composite");
	}
}

/* The dropdowns the page window shows: every channel Setup included, by its
 * config number, named as the Segmentation record names it. Every one opens on
 * Unchanged and shown (newArray fills with 0).
 */
function ReadColorChannels() {
	rccLines = split(File.openAsString(StoredParameters), "\n");
	rccN = parseInt(GetStoredParameter(rccLines, "ChannelsDetected"));
	if (isNaN(rccN)) return;
	for (rccI = 1; rccI <= rccN; rccI++) {
		rccUsed = GetStoredParameter(rccLines, "ChannelUsed" + rccI);
		if (parseInt(rccUsed) != 1) continue;
		rccName = "Channel " + d2s(rccI, 0);
		rccWho = GetStoredParameter(rccLines, "ChannelIdentity" + rccI);
		if (rccWho != "") rccName = rccName + " (" + rccWho + ")";
		ColorChannels = Array.concat(ColorChannels, rccI);
		ColorChannelNames = Array.concat(ColorChannelNames, rccName);
	}
	ColorChosenAt = newArray(ColorChannels.length);
	ColorShownAt = newArray(ColorChannels.length);
	ChannelHiddenAt = newArray(ColorChannels.length);
}

/* What the window's dropdowns said, kept whatever was pressed, so the next
 * window opens on them. An answer with no colors= (a page with no dropdowns)
 * or one that does not fit leaves them as they were.
 */
function ReadChosenColors(rccLines) {
	rccText = GetStoredParameter(rccLines, "colors");
	if (rccText == "") return;
	rccParts = split(rccText, ",");
	if (rccParts.length != ColorChosenAt.length) return;
	rccList = ColorNames();
	for (rccI = 0; rccI < rccParts.length; rccI++) {
		rccV = parseInt(rccParts[rccI]);
		if (isNaN(rccV)) continue;
		if (rccV < 0 || rccV >= rccList.length) continue;
		ColorChosenAt[rccI] = rccV;
	}
}

/* Which channels the window's buttons left hidden, kept whatever was pressed.
 * An answer with no hidden= (a page with no channels), one that does not fit,
 * or one hiding every channel leaves them as they were: the window refuses to
 * hide the last channel, and a page must never come up black.
 */
function ReadHiddenChannels(rhcLines) {
	rhcText = GetStoredParameter(rhcLines, "hidden");
	if (rhcText == "") return;
	rhcParts = split(rhcText, ",");
	if (rhcParts.length != ChannelHiddenAt.length) return;
	rhcShown = 0;
	for (rhcI = 0; rhcI < rhcParts.length; rhcI++) {
		if (parseInt(rhcParts[rhcI]) != 1) rhcShown++;
	}
	if (rhcShown == 0) return;
	for (rhcI = 0; rhcI < rhcParts.length; rhcI++) {
		ChannelHiddenAt[rhcI] = 0;
		if (parseInt(rhcParts[rhcI]) == 1) ChannelHiddenAt[rhcI] = 1;
	}
}

//What the dropdowns say becomes what the pages are drawn in, by element so the
//two arrays stay two arrays
function ShowChosenColors() {
	for (sccI = 0; sccI < ColorChosenAt.length; sccI++) ColorShownAt[sccI] = ColorChosenAt[sccI];
}

/* THE CURRENT CELL IN THE COLORS ColorShownAt HOLDS, after
 * StyleSavedDisplay has set its ranges. A channel on Unchanged, and one no
 * dropdown names, keeps the color the file carries. The rest get the Setup
 * palette's ramp and, unless brightfield, the display gamma StyleSavedDisplay
 * gave the color they had. A channel is found by the config number on its plane
 * (PlaneChannel), so a selection whose channels were compacted is colored
 * right.
 *
 * Display only: a LUT changes no pixel, the page is a temporary picture, and
 * nothing is saved from the styled cell (SavePieces reopens the file). The range
 * is read before the LUT and put back after it, as autoBrightnessCurve does.
 */
function RecolorShown() {
	if (bitDepth() == 24) return;
	rsList = ColorNames();
	getDimensions(rsW, rsH, rsC, rsZ, rsT);
	for (rsS = 1; rsS <= rsC; rsS++) {
		//Stack.setChannel clamps on a single-image window
		if (rsC > 1) Stack.setChannel(rsS);
		rsCh = PlaneChannel(rsS);
		rsAt = -1;
		for (rsI = 0; rsI < ColorChannels.length; rsI++) {
			if (ColorChannels[rsI] == rsCh) rsAt = rsI;
		}
		if (rsAt < 0) continue;
		rsName = rsList[ColorShownAt[rsAt]];
		if (rsName == "Unchanged") continue;
		getMinAndMax(rsLo, rsHi);
		ApplyNamedLut(rsName);
		setMinAndMax(rsLo, rsHi);
		if (ChannelIsBrightfield(rsCh) != 1) autoBrightnessCurve(0.5);
	}
	if (rsC > 1) Stack.setChannel(1);
}

/* THE CURRENT CELL WITH THE CHANNELS ChannelHiddenAt HOLDS BLACKED OUT, after
 * RecolorShown. A hidden channel takes a LUT black at every level, so the
 * composite render adds nothing for it and it plays no part in the cell's
 * scaling: the picture is the one the other channels alone would give. A channel
 * no button names stays shown. A channel is found by the config number on its
 * plane (PlaneChannel), as RecolorShown finds it.
 *
 * Display only, as RecolorShown is: a LUT changes no pixel, the page is a
 * temporary picture, and nothing is saved from the styled cell (SavePieces
 * reopens the file).
 */
function HideChannels() {
	if (bitDepth() == 24) return;
	getDimensions(hcW, hcH, hcC, hcZ, hcT);
	hcBlack = newArray(256);
	for (hcS = 1; hcS <= hcC; hcS++) {
		//Stack.setChannel clamps on a single-image window
		if (hcC > 1) Stack.setChannel(hcS);
		hcCh = PlaneChannel(hcS);
		hcAt = -1;
		for (hcI = 0; hcI < ColorChannels.length; hcI++) {
			if (ColorChannels[hcI] == hcCh) hcAt = hcI;
		}
		if (hcAt < 0) continue;
		if (ChannelHiddenAt[hcAt] != 1) continue;
		getMinAndMax(hcLo, hcHi);
		setLut(hcBlack, hcBlack, hcBlack);
		setMinAndMax(hcLo, hcHi);
	}
	if (hcC > 1) Stack.setChannel(1);
}

/* The white point of channel slot ccSlot of the current cell, inside its outline
 * (overlay entry 0), as CellDisplayBase takes the field's inside the cells: the
 * lowest value with no more than 0.5% of the pixels above ccFloor above it, the
 * top value left out (the crop's, where its saturated pixels sit). NaN on a
 * plane that is not 8- or 16-bit, or with nothing inside above the floor.
 * Leaves no selection and the cell at ccSlot.
 */
function CellCeiling(ccSlot, ccFloor) {
	ccDepth = bitDepth();
	if (ccDepth != 8 && ccDepth != 16) return NaN;
	getDimensions(ccW, ccH, ccC, ccZ, ccT);
	run("Select None");
	getRawStatistics(ccN, ccMean, ccMin, ccTop);
	Overlay.activateSelection(0);
	//The entry may carry a position, and activating it would move the channel
	if (ccC > 1) Stack.setChannel(ccSlot);
	ccBins = 65536;
	if (ccDepth == 8) ccBins = 256;
	getHistogram(ccVals, ccCounts, ccBins);
	run("Select None");
	ccLo = round(ccFloor);
	if (ccLo < 0) ccLo = 0;
	ccAbove = 0;
	for (ccV = ccLo + 1; ccV < ccTop; ccV++) ccAbove = ccAbove + ccCounts[ccV];
	if (ccAbove == 0) return NaN;
	ccAllow = ccAbove * 0.005;
	ccTail = 0;
	ccCeil = ccTop - 1;
	for (ccV = ccTop - 1; ccV > ccLo + 1; ccV--) {
		if (ccTail + ccCounts[ccV] <= ccAllow) {
			ccTail = ccTail + ccCounts[ccV];
			ccCeil = ccV - 1;
		} else {
			ccV = ccLo;
		}
	}
	if (ccCeil <= ccLo) ccCeil = ccLo + 1;
	return ccCeil;
}

/////////////////////////// separating marked cells /////////////////////////////
/* EVERY CELL MARKED YELLOW GOES THROUGH CELL SEPARATION'S BRUSH, after the last
 * page, in manifest order.
 *
 * The screen is Cell separation's paint screen on one cell: the cell as the
 * grid showed it, its outline in yellow, the size disc top left, and the same
 * brush - the same file, attached the same way - painting a cut layer only
 * inside the cell's own outline. Then what Cell separation does next: the cut
 * comes off the mask, and every piece at least the size cutoff becomes a cell,
 * cropped from the cell file by its own outline and saved exactly as Cell
 * separation's Save does (Duplicate, Add Selection, TIFF). A hand-drawn set has
 * no size cutoff: its pieces must reach HAND_PIECE_SHARE of the selection cut.
 *
 *   painted, pieces found   Separated: the pieces are saved as new cells, and
 *                           the original goes to Rejected Images with the
 *                           rejects
 *   painted, no piece left  Reject: everything was smaller than the cutoff
 *   nothing painted         Keep: the cell stays exactly as it was
 *   Discard ticked          Reject
 *
 * NEW CELLS TAKE THE NEXT FREE NUMBERS for their source image, after every name
 * in Individual Selections and Rejected Images, so the filename contract holds and no
 * name is reused. Which cell each came from is in the separation ledger, not the
 * name.
 *
 * THE LEDGER MAKES IT RESUMABLE AND UNDOABLE. A "Started" line naming the new
 * files is written before the first is saved, and a "Done" line after the last.
 * A resume finding Started without Done deletes those files and does the cell
 * again; one finding Done records the cell as Separated without showing it.
 * "Restore images and start over" deletes every file the ledger names, before
 * the rejects - originals included - come back. See UndoSeparations.
 */
function SeparateMarked() {
	smRows = newArray(0);
	for (q = 0; q < RelPaths.length; q++) {
		if (Status[q] == "Separate") smRows = Array.concat(smRows, q);
	}
	if (smRows.length == 0) return;
	if (HandDrawn == 0) {
		if (isNaN(CellSizeUm2)) exit("The size cutoff is missing from the saved settings, and the selections\n"
			+ "you marked cannot be separated without it:\n" + StoredParameters + "\n \n"
			+ "Re-run Setup, then start this program over. Every decision so far is kept.");
	}
	for (sm = 0; sm < smRows.length; sm++) {
		row = smRows[sm];
		smDecision = SeparateOne(row, sm + 1, smRows.length);
		Status[row] = smDecision;
		File.append(row + "," + RelPaths[row] + "," + smDecision, ProgressPath);
	}
}

/* One cell marked Separate, through the brush. Returns Keep, Reject or Separated
 * - see SeparateMarked for which is which.
 *
 * ALL IN BATCH MODE, with the picture shown by "show", as Cell separation's
 * screen is: the brush needs the mask and the cut layer reachable by ID, and
 * leaving batch mode would discard them [TESTED, rulebook, Window management].
 */
function SeparateOne(soRow, soK, soTotal) {
	soRel = RelPaths[soRow];
	soCut = lastIndexOf(soRel, "/") + 1;
	soFolder = ResultsRoot();
	soFolder = soFolder + substring(soRel, 0, soCut) + "Individual Selections/";
	soName = substring(soRel, soCut);
	soPath = soFolder + soName;
	soWhich = "selection " + d2s(soRow, 0) + " on the selection list";

	//A separation finished before an interruption is not done twice
	soDone = LedgerNames(soRel, "Done");
	if (soDone != "") return "Separated";
	//A separation interrupted part way leaves files no one recorded; they go
	soStarted = LedgerNames(soRel, "Started");
	if (soStarted != "") {
		soOld = split(soStarted, ";");
		soTwins = ResultsRoot();
		soTwins = soTwins + substring(soRel, 0, soCut) + "3D Selections/";
		for (i = 0; i < soOld.length; i++) {
			if (File.exists(soFolder + soOld[i])) ok = File.delete(soFolder + soOld[i]);
			if (File.exists(soTwins + soOld[i])) ok = File.delete(soTwins + soOld[i]);
		}
		//Their rows in the cell position map go with them: this pass may save fewer, or none
		soOldBase = SelectionBaseName(soName);
		soOldCond = substring(soRel, 0, maxOf(0, soCut - 1));
		if (soOldBase != "") CellPositionsDrop(soOldCond, soOldBase + ".tif", soStarted);
	}
	if (!File.exists(soPath)) exit("A selection marked for separation is no longer on disk:\n"
		+ soWhich + "\n \n"
		+ "Start this program over and choose Restore images and start over.");
	soBase = SelectionBaseName(soName);
	if (soBase == "") exit("A selection marked for separation is not named Selection <n> <image>.zip:\n"
		+ soWhich + "\n \n"
		+ "Its pieces could not be named. Nothing has been changed for this selection.");

	setBatchMode(true);
	open(soPath);
	rename("");
	soCell = getImageID();
	zAdvice = "Then re-run Image processing and " + StageName + ", and start this\nquality check over.";
	RejectZStack(soWhich, zAdvice);
	if (HandDrawn == 1) {
		//A share of the pixels inside the outline, so no calibration is needed
		soInside = 0;
		if (Overlay.size > 0) {
			Overlay.activateSelection(0);
			getRawStatistics(soInside);
			run("Select None");
		}
		soMinPx = round(HAND_PIECE_SHARE * soInside);
	} else {
		getPixelSize(soUnit, soPw, soPh);
		soCal = true;
		if (soUnit == "pixel") soCal = false;
		if (soUnit == "pixels") soCal = false;
		if (soUnit == "") soCal = false;
		if (soPw <= 0) soCal = false;
		if (soPh <= 0) soCal = false;
		if (!soCal) exit("A selection marked for separation has no pixel size:\n"
			+ soWhich + "\n \n"
			+ "The size cutoff is in microns and cannot be applied without one.");
		soMinPx = round(CellSizeUm2 / (soPw * soPh));
	}
	if (soMinPx < 1) soMinPx = 1;
	//As the grid shows it
	StyleSavedDisplay();
	RecolorShown();
	HideChannels();
	soW = getWidth();
	soH = getHeight();
	newImage("Separate objects", "RGB black", soW, soH, 1);
	soView = getImageID();
	newImage("Separation mask", "8-bit black", soW, soH, 1);
	soMask = getImageID();
	newImage("Separation cut", "8-bit black", soW, soH, 1);
	soCutID = getImageID();
	soCall = "QualityGrid.separationView(" + d2s(soCell, 0) + ", " + d2s(soView, 0) + ", " + d2s(soMask, 0) + ", " + d2s(soMinPx, 0) + ");";
	soAnswer = GridCall(soCall);
	if (soAnswer != "ready") exit("The separation screen could not be drawn for this selection:\n"
		+ soWhich + "\n \n"
		+ "Nothing has been changed for this selection.\n \nDetails for a bug report: [" + soAnswer + "]");

	selectImage(soView);
	setBatchMode("show");
	WaitForCanvas(soView);
	//Zoomed to fit and placed by the window itself, which sets the largest zoom
	//that fits right of the dialog column. A failure leaves the window
	//where ImageJ put it, which is still usable.
	soAnswer = GridCall("QualityGrid.placeWork(" + d2s(soView, 0) + ", " + d2s(QC_COLUMN, 0) + ");");
	//Magenta, the brush's paint on Cell separation's screen
	soCall = "SeparationBrush.attach(" + d2s(soView, 0) + ", " + d2s(soMask, 0) + ", " + d2s(soCutID, 0) + ", 16711935);";
	soAnswer = BrushCall(soCall);
	if (soAnswer != "attached") exit("The paintbrush could not be attached to this selection:\n"
		+ soWhich + "\n \n"
		+ "Nothing has been changed for this selection, so starting this\nprogram over resumes on it.\n \nDetails for a bug report: [" + soAnswer + ""
		+ "]");
	selectImage(soView);
	run("Select None");

	Dialog.createNonBlocking("Separate objects");
	Dialog.addMessage("Selection " + soK + " of " + soTotal + " marked as two objects");
	Dialog.addMessage("Paint tool selected: \nPaint between touching objects to separate them \nCross out pieces to be smaller than top left white circle to remove them \nCtrl/Cmd + Z to undo last stroke \nAlt/Option + drag for a wide brush to clear areas");
	Dialog.addCheckbox("Discard this selection - save none of it", false);
	PlaceOperatorDialog();
	Dialog.show();
	soDiscard = Dialog.getCheckbox();

	soAnswer = BrushCall("SeparationBrush.detach(" + d2s(soView, 0) + ");");
	if (soAnswer != "detached") exit("The paintbrush could not be taken off this selection, which usually\n"
		+ "means its window was closed before OK:\n"
		+ soWhich + "\n \n"
		+ "Nothing has been changed for this selection, so starting this\nprogram over resumes on it.\n \nDetails for a bug report: [" + soAnswer + ""
		+ "]");
	selectImage(soView);
	setBatchMode("hide");
	soAnswer = BrushCall("SeparationBrush.error(" + d2s(soView, 0) + ");");
	if (soAnswer != "") exit("The paintbrush failed on this selection, so its cuts may be incomplete:\n"
		+ soWhich + "\n \n"
		+ soAnswer + "\n \n"
		+ "Nothing has been changed for this selection.");
	selectImage(soView);
	close();
	selectImage(soCell);
	close();

	if (soDiscard) {
		CloseSeparation(soMask, soCutID);
		return "Reject";
	}
	soCall = "QualityGrid.particles(" + d2s(soMask, 0) + ", " + d2s(soCutID, 0) + ", " + d2s(soMinPx, 0) + ");";
	soAnswer = GridCall(soCall);
	soParts = split(soAnswer, "|");
	if (soParts.length != 2) exit("The cut could not be applied to this selection:\n"
		+ soWhich + "\n \n"
		+ "Nothing has been changed for this selection.\n \nDetails for a bug report: [" + soAnswer + "]");
	soPieces = parseInt(soParts[0]);
	soPainted = parseInt(soParts[1]);
	if (soPainted == 0) {
		CloseSeparation(soMask, soCutID);
		return "Keep";
	}
	if (soPieces == 0) {
		CloseSeparation(soMask, soCutID);
		return "Reject";
	}

	SavePieces(soRel, soMask, soPieces);
	CloseSeparation(soMask, soCutID);
	return "Separated";
}

/* THE PIECES OF ONE SEPARATED CELL, SAVED AS CELLS, between the ledger's two
 * lines. spMask is the separation mask, holding one outline per piece on its
 * overlay in the analyzer's order (QualityGrid.particles). Leaves batch mode on
 * and the mask open.
 *
 * Cropped from the cell file as saved, not from the styled copy, so every piece
 * keeps the LUTs and display range Image processing gave the cell. Its outline
 * goes first: Duplicate carries an overlay onto the copy, and index 0 must be
 * the piece's own outline [guidelines, the overlay is the contract]. Each piece
 * crosses from the mask by Roi.copy and Roi.paste, which place it exactly where
 * it is [TESTED, rulebook, Selections]. From there it is Cell separation's Save:
 * Duplicate, Add Selection, ZIP.
 */
function SavePieces(spRel, spMask, spPieces) {
	spCut = lastIndexOf(spRel, "/") + 1;
	spFolder = ResultsRoot();
	spFolder = spFolder + substring(spRel, 0, spCut) + "Individual Selections/";
	spName = substring(spRel, spCut);
	spBase = SelectionBaseName(spName);
	spNext = NextSelectionNumber(spFolder, spBase);
	spNames = newArray(spPieces);
	spList = "";
	for (i = 0; i < spPieces; i++) {
		spNames[i] = "Selection " + d2s(spNext + i, 0) + " " + spBase + ".zip";
		if (i > 0) spList = spList + ";";
		spList = spList + spNames[i];
	}
	File.append("Started\t" + spRel + "\t" + spList, SeparationLedgerPath);
	//A resumed separation saves these names again: their old rows go first
	spCond = substring(spRel, 0, maxOf(0, spCut - 1));
	spImage = spBase + ".tif";
	CellPositionsDrop(spCond, spImage, spList);

	setBatchMode(true);
	open(spFolder + spName);
	rename("");
	spSrc = getImageID();
	//A cell cut before macro 3 dropped the field's Info would hand it to every
	//piece: dropped here as StampSelectionKind drops it [TESTED]
	setMetadata("Info", "");
	Overlay.remove;
	run("Select None");
	/* The cell's place in its field, which every piece's place is read from,
	 * and which the pieces would otherwise inherit as their own. A cell cut
	 * before the cell position map has none, and neither do its pieces.
	 */
	spBox = Property.get("FluoroMAP.Cell.Box");
	spBoxXY = split(spBox, ",");
	for (i = 0; i < spPieces; i++) {
		selectImage(spMask);
		Overlay.activateSelection(i);
		Roi.copy;
		selectImage(spSrc);
		Roi.paste;
		//The piece's place in the cell, off the cell: the copy's own reads (0,0)
		Roi.getBounds(spPx, spPy, spPw, spPh);
		run("Duplicate...", "duplicate");
		run("Add Selection...");
		if (spBoxXY.length == 4) {
			spAtX = parseInt(spBoxXY[0]) + maxOf(0, spPx);
			spAtY = parseInt(spBoxXY[1]) + maxOf(0, spPy);
			StampCellPosition(spAtX, spAtY, spCond, spImage, spNames[i], "Quality check");
		} else {
			Property.set("FluoroMAP.Cell.Box", "");
		}
		saveAs("ZIP", spFolder + spNames[i]);
		close();
	}
	selectImage(spSrc);
	close();
	SavePieceTwins(spRel, spMask, spPieces, spNames, spBoxXY);
	File.append("Done\t" + spRel + "\t" + spList, SeparationLedgerPath);
}

/* EACH PIECE'S 3D TWIN, cut from its parent's the way the piece was cut from the
 * parent (Segmentation's keep z): the parent's 3D selection under the same name
 * in 3D Selections/, the same box, so each piece's outline falls in the same place
 * on it. Without them the pieces are measured in 2D and silently not in 3D, and
 * MoveRejected takes the parent's own twin away.
 *
 * The parent's background stamps stay, copied with every other: the z stack's
 * field background (FluoroMAP.Background.Stack) is the field's, read outside
 * every outline, so it is each piece's too; and the column reading of a parent
 * cut before it (FluoroMAP.Background3D) was read outside the whole parent, so
 * no piece's neighbour is in it. Its padding stays too, since a piece's band
 * lies inside its parent's. A parent with no twin gives its pieces none.
 */
function SavePieceTwins(sptRel, sptMask, sptPieces, sptNames, sptBoxXY) {
	sptCut = lastIndexOf(sptRel, "/") + 1;
	sptDir = ResultsRoot();
	sptDir = sptDir + substring(sptRel, 0, sptCut) + "3D Selections/";
	sptParent = sptDir + substring(sptRel, sptCut);
	if (!File.exists(sptParent)) return;
	open(sptParent);
	rename("");
	sptTwin = getImageID();
	setMetadata("Info", "");
	Overlay.remove;
	run("Select None");
	sptP = Property.get("FluoroMAP.Column.X0");
	sptX0 = parseInt(sptP);
	sptP = Property.get("FluoroMAP.Column.Y0");
	sptY0 = parseInt(sptP);
	for (i = 0; i < sptPieces; i++) {
		selectImage(sptMask);
		Overlay.activateSelection(i);
		Roi.copy;
		selectImage(sptTwin);
		Roi.paste;
		Roi.getBounds(sptPx, sptPy, sptPw, sptPh);
		run("Duplicate...", "duplicate");
		run("Add Selection...");
		//On every plane: Add Selection ties it to the current one [rulebook, Overlays]
		Overlay.setPosition(0, 0, 0);
		run("Select None");
		if (!isNaN(sptX0)) Property.set("FluoroMAP.Column.X0", d2s(sptX0 + sptPx, 0));
		if (!isNaN(sptY0)) Property.set("FluoroMAP.Column.Y0", d2s(sptY0 + sptPy, 0));
		sptBox = "";
		if (sptBoxXY.length == 4) sptBox = d2s(parseInt(sptBoxXY[0]) + maxOf(0, sptPx), 0) + "," + d2s(parseInt(sptBoxXY[1]) + maxOf(0, sptPy), 0) + "," + d2s(getWidth(), 0) + "," + d2s(getHeight(), 0);
		Property.set("FluoroMAP.Cell.Box", sptBox);
		saveAs("ZIP", sptDir + sptNames[i]);
		close();
		selectImage(sptTwin);
		run("Select None");
	}
	selectImage(sptTwin);
	close();
}

function CloseSeparation(csMask, csCut) {
	selectImage(csMask);
	close();
	selectImage(csCut);
	close();
	setBatchMode(false);
}

/* WHERE A SELECTION SAT IN ITS FIELD (the cell position map), stamped on the
 * current image - the crop about to be saved - and written as one row of
 * Diagnostics/Cell positions.csv, whose header CellPositionsDrop has
 * written. scpX, scpY are the selection's bounds on the source, read before
 * the Duplicate (the copy's own read (0,0) [rulebook, Selections]), clipped to
 * the field as Duplicate clips; the box's size is the crop's own.
 *   FluoroMAP.Cell.Box  "x,y,w,h": the crop's place in the field as segmented
 * The row's CameraX, CameraY add the field's crop (FluoroMAP.Field.Crop, which
 * the crop inherited from its field), and on a series the drift correction
 * registered, its drift's crop from the left and the top
 * (FluoroMAP.Field.DriftCrop): the place its frame 1 sat; Shifts names each channel the alignment
 * moved, "<N>:<dx>:<dy>" (a joined series: its first acquisition's, a series
 * aligned frame by frame: its frame 1's), whose camera position is CameraX -
 * dx, CameraY - dy, whole pixels or with Sub-pixel alignment decimals. A
 * field Image processing stamped no field keys on leaves both blank.
 */
function StampCellPosition(scpX, scpY, scpCond, scpImage, scpName, scpSaved) {
	scpX = maxOf(0, scpX);
	scpY = maxOf(0, scpY);
	scpBox = d2s(scpX, 0) + "," + d2s(scpY, 0) + "," + d2s(getWidth(), 0) + "," + d2s(getHeight(), 0);
	Property.set("FluoroMAP.Cell.Box", scpBox);
	scpCamX = "";
	scpCamY = "";
	scpCrop = Property.get("FluoroMAP.Field.Crop");
	scpXY = split(scpCrop, ",");
	scpDc = Property.get("FluoroMAP.Field.DriftCrop");
	scpDcXY = split(scpDc, ",");
	scpDl = 0;
	scpDt = 0;
	if (scpDcXY.length == 4) {
		scpDl = parseInt(scpDcXY[0]);
		scpDt = parseInt(scpDcXY[1]);
	}
	if (scpXY.length == 2) {
		scpCamX = d2s(scpX + parseInt(scpXY[0]) + scpDl, 0);
		scpCamY = d2s(scpY + parseInt(scpXY[1]) + scpDt, 0);
	}
	//Image processing stamps channels 1 to ChannelsDetected, so the first absent key ends them
	scpShifts = "";
	scpN = 1;
	scpS = Property.get("FluoroMAP.Field.Shift.Channel1");
	while (scpS != "") {
		scpFirst = split(scpS, " ");
		scpXY = split(scpFirst[0], ",");
		if (scpXY.length == 2) {
			//Read as decimals: a Sub-pixel shift of 0.4 moved the channel
			if (parseFloat(scpXY[0]) != 0 || parseFloat(scpXY[1]) != 0) {
				if (scpShifts != "") scpShifts = scpShifts + " ";
				scpShifts = scpShifts + d2s(scpN, 0) + ":" + scpXY[0] + ":" + scpXY[1];
			}
		}
		scpN++;
		scpS = Property.get("FluoroMAP.Field.Shift.Channel" + scpN);
	}
	//Assigned first: a string-returning user call may not lead a concatenation [rulebook, The parser]
	scpCondCell = CsvSafe(scpCond);
	scpImageCell = CsvSafe(scpImage);
	scpNameCell = CsvSafe(scpName);
	scpRow = scpCondCell + "," + scpImageCell + "," + scpNameCell + "," + scpBox + "," + scpCamX + "," + scpCamY + "," + scpShifts + "," + scpSaved;
	AppendDocRow("Cell positions.csv", scpRow);
}

/* The cell position map's header, written when the file is new, and its rows
 * for selections about to be saved again dropped: cpdNames, joined by ";", of
 * field cpdImage in condition cpdCond, or every row of that field when "". A
 * field served again after an interrupted save, or a separation undone, then
 * leaves no row naming a file that is gone or written twice.
 */
function CellPositionsDrop(cpdCond, cpdImage, cpdNames) {
	cpdFile = "Cell positions.csv";
	EnsureDocCsvHeader(cpdFile, "Condition,Image,Selection,X,Y,Width,Height,CameraX,CameraY,Shifts,Saved");
	cpdPath = DocFile(cpdFile);
	cpdText = File.openAsString(cpdPath);
	cpdCondCell = CsvSafe(cpdCond);
	cpdImageCell = CsvSafe(cpdImage);
	/* One search of the whole file first, so a field with no row - every field
	 * of a fresh run - costs one read, not a split of every row: the map grows
	 * with the experiment and this runs once per field. indexOf is
	 * case-sensitive, as a path is.
	 */
	cpdLead = cpdCondCell + "," + cpdImageCell + ",";
	if (indexOf(cpdText, "\n" + cpdLead) < 0) return;
	cpdLines = split(cpdText, "\n");
	cpdList = newArray(0);
	if (cpdNames != "") cpdList = split(cpdNames, ";");
	cpdKeep = newArray(cpdLines.length);
	cpdDropped = 0;
	for (cpd = 1; cpd < cpdLines.length; cpd++) {
		cpdOne = replace(cpdLines[cpd], "\r", "");
		cpdKeep[cpd] = 1;
		if (cpdOne == "") cpdKeep[cpd] = 0;
		if (!startsWith(cpdOne, cpdLead)) continue;
		cpdHit = 0;
		if (cpdList.length == 0) cpdHit = 1;
		cpdF = split(cpdOne, ",");
		for (cpdN = 0; cpdN < cpdList.length; cpdN++) {
			cpdNameCell = CsvSafe(cpdList[cpdN]);
			if (cpdF.length < 3) continue;
			//Compared with its case: == between strings ignores case
			if (lengthOf(cpdF[2]) != lengthOf(cpdNameCell)) continue;
			if (startsWith(cpdF[2], cpdNameCell)) cpdHit = 1;
		}
		if (cpdHit == 1) {
			cpdKeep[cpd] = 0;
			cpdDropped++;
		}
	}
	if (cpdDropped == 0) return;
	cpdHead = replace(cpdLines[0], "\r", "");
	cpdOut = cpdHead + "\n";
	for (cpd = 1; cpd < cpdLines.length; cpd++) {
		if (cpdKeep[cpd] == 0) continue;
		cpdOne = replace(cpdLines[cpd], "\r", "");
		cpdOut = cpdOut + cpdOne + "\n";
	}
	WaitUntilWritable(cpdPath);
	File.saveString(cpdOut, cpdPath);
}

/* The image part of a selection filename, "Selection <n> <image>.zip" ->
 * "<image>", or "" when the name does not follow the contract. SelectionNumberOf
 * reads the <n> through this function, so the two cannot disagree about where
 * the prefix ends: NextSelectionNumber once read the number at a fixed offset,
 * and an offset left over from another prefix reads every name as no number,
 * numbers a separated piece 1, and saves it over an existing selection.
 */
function SelectionBaseName(cbName) {
	if (!startsWith(cbName, "Selection ")) return "";
	if (!endsWith(toLowerCase(cbName), ".zip")) return "";
	cbSpace = indexOf(cbName, " ", 10);
	if (cbSpace < 11) return "";
	cbNum = substring(cbName, 10, cbSpace);
	if (!matches(cbNum, "[0-9]+")) return "";
	cbOut = substring(cbName, cbSpace + 1, lengthOf(cbName) - 4);
	return cbOut;
}

//The <n> of "Selection <n> <image>.zip", or NaN when the name does not follow it
function SelectionNumberOf(snName) {
	snBase = SelectionBaseName(snName);
	if (snBase == "") return NaN;
	snNum = parseInt(substring(snName, 10, indexOf(snName, " ", 10)));
	return snNum;
}

/* One past the highest <n> any "Selection <n> <base>.zip" holds in this
 * Individual Selections folder, its Rejected Images or its Repeated cells
 * (Segmentation's copies of cells photographed twice), so a new selection
 * reuses no name, including the name of one rejected or moved aside earlier, or
 * of a piece deleted by "Restore images and start over".
 */
function NextSelectionNumber(ncFolder, ncBase) {
	ncMax = 0;
	ncDirs = newArray(ncFolder, ncFolder + "Rejected Images/", ncFolder + "Repeated cells/");
	for (nd = 0; nd < ncDirs.length; nd++) {
		if (!File.isDirectory(ncDirs[nd])) continue;
		ncFiles = getFileList(ncDirs[nd]);
		for (nf = 0; nf < ncFiles.length; nf++) {
			ncB = SelectionBaseName(ncFiles[nf]);
			if (ncB != ncBase) continue;
			ncNum = SelectionNumberOf(ncFiles[nf]);
			if (isNaN(ncNum)) continue;
			if (ncNum > ncMax) ncMax = ncNum;
		}
	}
	//The numbers of pieces a restore deleted: results measured before it may name them (UndoSeparations)
	if (File.exists(SeparationLedgerPath)) {
		ncRoot = ResultsRoot();
		ncLines = split(File.openAsString(SeparationLedgerPath), "\n\r");
		for (nd = 0; nd < ncLines.length; nd++) {
			ncParts = split(ncLines[nd], "\t");
			if (ncParts.length != 4) continue;
			ncUsed = ncRoot + ncParts[1] + "Individual Selections/";
			if (ncUsed != ncFolder) continue;
			if (ncParts[2] != ncBase) continue;
			ncNum = parseInt(ncParts[3]);
			if (ncNum > ncMax) ncMax = ncNum;
		}
	}
	return ncMax + 1;
}

/* The new filenames the ledger's last <kind> line for a cell names, joined by
 * ";", or "". kind is Started or Done.
 */
function LedgerNames(lnRel, lnKind) {
	if (!File.exists(SeparationLedgerPath)) return "";
	lnLines = split(File.openAsString(SeparationLedgerPath), "\n\r");
	lnOut = "";
	for (ln = 0; ln < lnLines.length; ln++) {
		lnParts = split(lnLines[ln], "\t");
		if (lnParts.length != 3) continue;
		if (lnParts[0] != lnKind) continue;
		if (lnParts[1] != lnRel) continue;
		lnOut = lnParts[2];
	}
	return lnOut;
}

/* How many new cells the separations of this manifest made: every Done line
 * whose cell is recorded Separated. Read by CellsKeptCount.
 */
function SeparatedPieces() {
	spTotal = 0;
	for (sp = 0; sp < RelPaths.length; sp++) {
		if (Status[sp] != "Separated") continue;
		spNames = LedgerNames(RelPaths[sp], "Done");
		if (spNames == "") continue;
		spList = split(spNames, ";");
		spTotal = spTotal + spList.length;
	}
	return spTotal;
}

/* THE UNDO, for "Restore images and start over": every file the ledger names is
 * deleted, from Individual Selections or from Rejected Images if a later pass
 * moved it there, and the ledger goes, but for the highest number each image's
 * pieces had (a line of four parts, Used, which only NextSelectionNumber reads).
 * The originals are in Rejected Images, or
 * still in Individual Selections if the run stopped before the move, and
 * RestoreRejected brings
 * them back, so the set is the one Cell separation saved.
 */
function UndoSeparations() {
	if (!File.exists(SeparationLedgerPath)) return;
	usLines = split(File.openAsString(SeparationLedgerPath), "\n\r");
	usKeep = "";
	for (us = 0; us < usLines.length; us++) {
		usParts = split(usLines[us], "\t");
		if (usParts.length == 4) usKeep = usKeep + usLines[us] + "\n";
		if (usParts.length != 3) continue;
		usTop = 0;
		usCut = lastIndexOf(usParts[1], "/") + 1;
		usFolder = ResultsRoot();
		usFolder = usFolder + substring(usParts[1], 0, usCut) + "Individual Selections/";
		usNames = split(usParts[2], ";");
		//Their rows in the cell position map go with them
		usName = substring(usParts[1], usCut);
		usBase = SelectionBaseName(usName);
		usCond = substring(usParts[1], 0, maxOf(0, usCut - 1));
		if (usBase != "") CellPositionsDrop(usCond, usBase + ".tif", usParts[2]);
		usTwins = ResultsRoot();
		usTwins = usTwins + substring(usParts[1], 0, usCut) + "3D Selections/";
		for (un = 0; un < usNames.length; un++) {
			usNum = SelectionNumberOf(usNames[un]);
			if (usNum > usTop) usTop = usNum;
			if (File.exists(usFolder + usNames[un])) ok = File.delete(usFolder + usNames[un]);
			if (File.exists(usFolder + "Rejected Images/" + usNames[un])) ok = File.delete(usFolder + "Rejected Images/" + usNames[un]);
			if (File.exists(usTwins + usNames[un])) ok = File.delete(usTwins + usNames[un]);
			if (File.exists(usTwins + "Rejected Images/" + usNames[un])) ok = File.delete(usTwins + "Rejected Images/" + usNames[un]);
		}
		//Once, though a separation has a line where it starts and one where it is done
		usLine = "Used\t" + substring(usParts[1], 0, usCut) + "\t" + usBase + "\t" + d2s(usTop, 0) + "\n";
		if (usTop > 0 && indexOf(usKeep, usLine) < 0) usKeep = usKeep + usLine;
	}
	ok = File.delete(SeparationLedgerPath);
	if (usKeep != "") File.saveString(usKeep, SeparationLedgerPath);
}

/* Reads the grid and Cell separation's brush from the root the main menu passes,
 * once per run.
 *
 * THERE IS NO FALLBACK PATH, for the reason Cell separation's brush has none: a
 * second place to look is how a stale copy shadows the installed one without
 * anyone being told. Started any other way, this stops and says to start it
 * from the menu.
 */
function LoadQualityGrid() {
	lqgRoot = getArgument();
	if (lqgRoot == "") exit("Start Quality check from the FluoroMAP main menu.\n \n"
		+ ""
		+ "It cannot find its page grid when it is started any other way.");
	if (!endsWith(lqgRoot, "/")) lqgRoot = lqgRoot + "/";
	lqgPath = lqgRoot + GRID_REL;
	if (!File.exists(lqgPath)) exit("Quality check's grid is missing:\n" + lqgPath + "\n \n"
		+ "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
	GridSource = File.openAsString(lqgPath);
	lqgAnswer = GridCall("'' + typeof QualityGrid;");
	if (lqgAnswer != "object") exit("Quality check's grid could not be loaded:\n" + lqgPath + "\n \n"
		+ "Details for a bug report: [" + lqgAnswer + "]");
	lqgPath = lqgRoot + WINDOWS_REL;
	if (!File.exists(lqgPath)) exit("Quality check's page window is missing:\n" + lqgPath + "\n \n"
		+ "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
	WindowsSource = File.openAsString(lqgPath);
	lqgAnswer = PageCall("'' + typeof QualityPage + ' ' + typeof SmartRound + ' ' + typeof FieldView;");
	if (lqgAnswer != "object object object") exit("Quality check's page window could not be loaded:\n" + lqgPath + "\n \n"
		+ "Details for a bug report: [" + lqgAnswer + "]");
	lqgPath = lqgRoot + BRUSH_REL;
	if (!File.exists(lqgPath)) exit("Segmentation's paintbrush is missing:\n" + lqgPath + "\n \n"
		+ "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
	BrushSource = File.openAsString(lqgPath);
	lqgAnswer = BrushCall("'' + typeof SeparationBrush;");
	if (lqgAnswer != "object") exit("Segmentation's paintbrush could not be loaded:\n" + lqgPath + "\n \n"
		+ "Details for a bug report: [" + lqgAnswer + "]");
	//The order window's, loaded now so a broken installation stops before anything is asked
	SheetLoad();
	//The grid paints every cell with it (QualityGrid.render)
	CompositeRenderLoad();
}

/* The sheet's script, read once per run from the root the main menu passes and
 * checked with typeof (Operator windows, How a script window is loaded).
 */
function SheetLoad() {
	if (SheetSource != "") return;
	shRoot = getArgument();
	if (shRoot == "") exit("Start this from the FluoroMAP main menu.\n \n"
		+ ""
		+ "It cannot find its windows when it is started any other way.");
	shRoot = replace(shRoot, "\\\\", "/");
	if (!endsWith(shRoot, "/")) shRoot = shRoot + "/";
	shPath = shRoot + SHEET_REL;
	if (!File.exists(shPath)) exit("A window script is missing:\n" + shPath + "\n \n"
		+ "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
	SheetSource = File.openAsString(shPath);
	shType = eval("script", SheetSource + "\n'' + (typeof OptionsSheet);");
	if (shType != "object") exit("The options window could not be loaded:\n" + shPath + "\n \n"
		+ "Details for a bug report: [" + shType + "]");
}

//One call into the sheet: its text with the call appended, inside a try
function SheetCall(scCode) {
	SheetLoad();
	shcOut = eval("script", SheetSource + "\n(function() { try { return '' + " + scCode + "; } catch (e) { return 'ERROR|' + e; } })();");
	return shcOut;
}

/* The composite render (Composite render.groovy): a composite's channels added
 * without blowing out. Loaded once a session from the helpers' jar.
 * Hand-copied, byte-identical, in every macro that paints with it (verify.sh).
 */
function CompositeRenderLoad() {
	CompiledLoad("Composite render.groovy", "FluoroMapCompositeRender", "composite", "composite render");
}

//One call into the grid: the file's text with the call appended, evaluated. The
//whole file goes in every time - see GridSource.
function GridCall(gcCall) {
	gcCode = GridSource + "\n" + gcCall;
	gcOut = eval("script", gcCode);
	return gcOut;
}

//One call into the page window: Thresholding windows.js, whose SmartRound,
//FieldView and BenchView the window is built from, then the grid's file, then
//the call. Both files go in every time - see GridSource.
function PageCall(pcCall) {
	pcCode = WindowsSource + "\n" + GridSource + "\n" + pcCall;
	pcOut = eval("script", pcCode);
	return pcOut;
}

//One call into the brush, through the engine kept for its file (KeptScriptCall)
function BrushCall(bcCall) {
	bcOut = KeptScriptCall("brush", BrushSource, bcCall);
	return bcOut;
}

/* ONE SCRIPT ENGINE PER SCRIPT FILE, KEPT FOR THE SESSION. eval("script")
 * starts a new engine every time, so a window or brush call compiled its whole
 * file again before running its one line, on every image: a 264 KB window
 * script took 0.58 s a call that way, against 0.11 s handed to an engine kept
 * for the session [rulebook, Every eval("script") starts from nothing].
 *
 * The first call makes the engine as eval("script") makes its own (ECMAScript,
 * the mozilla_compat load and ImageJ's JavaScript imports), evaluates kscSource
 * into it once and keeps it in ImageJ's store for objects under
 * fluoromap.<kscName>.engine, keyed on the text's length and hash: a file
 * edited since is evaluated again into a new one. Every later call hands it
 * kscCall alone. The text and the call reach the engine as system properties,
 * so neither is quoted into a script.
 *
 * Returns what the call returns, as a string, "" for nothing, as eval("script")
 * does; or "ERROR|" and the exception, caught inside the call [rulebook]. Where
 * no engine can be made or the text does not evaluate in one, that is
 * remembered for the text, and every call evaluates the text with the call
 * appended in eval("script")'s own engine, as before.
 *
 * NOTHING CARRIES FROM ONE IMAGE TO THE NEXT. These scripts keep what a call
 * needs on the images it acts on (the brush's FluoroMAP.brush.* properties)
 * and in each window's own objects, never in the file's globals, so an engine
 * that has served one image serves the next as a new one would.
 *
 * TWO THREADS IN ONE ENGINE. The brush's listeners run on the event thread in
 * the brush's engine while the macro's detach and error calls enter it, and
 * both only read the file's objects; the paint screen's window has an engine
 * of its own, as each call had before. The call goes through one system
 * property per engine name, which two programs running at once could cross;
 * the main menu runs one at a time.
 *
 * Hand-copied, byte-identical, in Draw ROIs, Cell separation and Quality
 * check (verify.sh).
 */
function KeptScriptCall(kscName, kscSource, kscCall) {
	kscKey = "fluoromap." + kscName;
	//Assigned: a bare call() prints what it returns to the Log
	kscOld = call("java.lang.System.setProperty", kscKey + ".source", kscSource);
	kscOld = call("java.lang.System.setProperty", kscKey + ".call", kscCall);
	kscCode = "(function () {"
		+ " var J = Packages.java.lang.System; var P = Packages.ij.IJ;"
		+ " var src = J.getProperty('" + kscKey + ".source');"
		+ " var want = '' + src.length() + ':' + src.hashCode();"
		+ " var have = '' + P.getProperty('" + kscKey + ".key');"
		+ " if (have == 'none:' + want) return 'NOENGINE';"
		+ " var e = P.getProperty('" + kscKey + ".engine');"
		+ " if (e == null || have != want) {"
		+ "  P.setProperty('" + kscKey + ".engine', null);"
		+ "  try {"
		+ "   e = new Packages.javax.script.ScriptEngineManager().getEngineByName('ECMAScript');"
		+ "   if (e == null) throw 'no engine';"
		+ "   e.eval('load(\"nashorn:mozilla_compat.js\");' + Packages.ij.plugin.frame.Editor.getJSPrefix('') + src);"
		+ "  } catch (err) { P.setProperty('" + kscKey + ".key', 'none:' + want); return 'NOENGINE'; }"
		+ "  P.setProperty('" + kscKey + ".engine', e);"
		+ "  P.setProperty('" + kscKey + ".key', want);"
		+ " }"
		+ " try { var r = e.eval(J.getProperty('" + kscKey + ".call')); return (r == null) ? '' : '' + r; }"
		+ " catch (err) { return 'ERROR|' + err; }"
		+ "})();";
	kscOut = eval("script", kscCode);
	if (kscOut == "NOENGINE") kscOut = eval("script", kscSource + "\n" + kscCall);
	return kscOut;
}

/* Blocks until the grid's window has a canvas, or gives up after 3 s.
 *
 * HAND-COPIED FROM CELL SEPARATION, where it waits for the brush's window, and
 * kept identical. Leaving batch mode does not guarantee the window is built by
 * the time the next line runs. Not a GridCall: that would re-evaluate the whole
 * grid file on every poll. Giving up rather than looping forever leaves attach's
 * "no canvas" to report it.
 */
function WaitForCanvas(wfcID) {
	wfcJS = "var imp = WindowManager.getImage(" + d2s(wfcID, 0) + ");"
	      + "'' + (imp != null && imp.getCanvas() != null);";
	wfcT0 = getTime();
	while (getTime() - wfcT0 < 3000) {
		wfcOut = eval("script", wfcJS);
		if (wfcOut == "true") return;
		wait(20);
	}
}


/////////////////////////// blinding functions /////////////////////////////
// Decide between a fresh run and a resumed one. Written as a function so each
// branch can return rather than falling through into the one below it. In a
// repeat no question is asked: each is answered from it (RepeatRunAnswer).
function PrepareRun() {
	//A progress file with no manifest belongs to one that is gone: read against
	//the new manifest on a resume, its lines would record decisions on cells the
	//operator never saw
	if (!File.exists(ManifestPath)) {
		if (File.exists(ProgressPath)) ok = File.delete(ProgressPath);
		BuildManifest();
		return;
	}

	ReadManifest();
	ReadProgress();

	/* ⚠ IS THIS STILL THE SAME CELL SET? Asked before anything else, and
	 * answered from the Segmentation record rather than from the file names.
	 *
	 * Cell names restart at Cell 1 for each source image, so after Cell
	 * separation is overwritten this manifest names files that exist but are
	 * different cells. Nothing failed: Exit moved whichever new cells shared a
	 * name with an old reject into Rejected Images/, and Restore brought the old
	 * set's rejects back in among the new one.
	 *
	 * A manifest from another cell set starts over WITHOUT RestoreRejected. The
	 * rejects on disk are not this manifest's to restore. A manifest written
	 * before CellSet was recorded carries none and is resumed as before - there
	 * is no way to tell, and restarting it would strand its rejects.
	 */
	pmWas = ManifestCellSet(MetaLine);
	pmNow = CurrentCellSet();
	if (pmWas != "") {
		if (pmWas != pmNow) {
			/* Another branch's set still on disk also reads as a change. It stops
			 * here, before the list and the ledger that describe that set go
			 */
			pmRel = SelectionList("Individual Selections/");
			if (pmRel.length > 0) RequireSetOfBranch(pmRel[0]);
			//The old set's separations are not this set's to undo: its files went
			//with it when Cell separation or Draw ROIs was overwritten
			if (File.exists(SeparationLedgerPath)) ok = File.delete(SeparationLedgerPath);
			ResetManifest();
			BuildManifest();
			CellSetNote = "The selections have changed since the last quality check, so it starts over.";
			return;
		}
	}
	AddNewSelections();

	completed = 0;
	for (q = 0; q < RelPaths.length; q++) {
		//Separate is a decision still waiting for its separation, not a finished one
		if (Status[q] != "Pending") {
			if (Status[q] != "Separate") completed++;
		}
	}

	/* Nothing has been assessed yet, so "resume" and "start over" are the same
	 * action and there is no decision to put in front of the operator. Drop
	 * straight into the first page, matching 3_Cell_separation.ijm.
	 */
	if (completed == 0) return;

	if (completed >= RelPaths.length) {
		/* In a repeat, answered from it (RepeatRunAnswer): a resume finds its
		 * check done, and ends as Exit does
		 */
		qcAnswer = RepeatRunAnswer(true);
		if (qcAnswer == "stop") RepeatStop("Quality check");
		qcChoice = "Exit";
		if (qcAnswer == "overwrite") qcChoice = "Restore images and start over";
		if (qcAnswer == "") {
			Dialog.create("Quality check already complete");
			Dialog.addMessage("All " + RelPaths.length + " selections on the selection list have been assessed.");
			//Default is the non-destructive option. It was "Restore images and
			//start over", so pressing OK reflexively discarded a finished pass.
			Dialog.addChoice("Action", newArray("Exit", "Restore images and start over"), "Exit");
			Dialog.show();
			qcChoice = Dialog.getChoice();
		}
		if (startsWith(qcChoice, "Exit")) {
			ConsolidateManifest();
			/* Cross-checked on this path too. It is the one an operator takes
			 * when re-opening a finished run to confirm it, which is exactly
			 * when the audit line is most wanted.
			 */
			CheckLine = SetCheckLine();
			MoveRejected();
			//Recorded on this path too. It is the one an operator takes to confirm a
			//finished run, and a step that reads as unrun is exactly what they came
			//to check. CellsKeptCount is why this is correct here - see its header.
			CellsKept = CellsKeptCount();
			RecordStageCount("CellsKept", CellsKept);
			//A Segmentation resumed since writes its record again, without this check's section
			qcLine = QualityRecordLines();
			AppendQualityCheckLine(qcLine);
			//Kept when a file could not be moved, which only the Log names
			if (MoveFailures == 0) close("Log");
			endMsg = AssessedWords();
			endMsg = endMsg + CheckLine;
			EndOfRun("Quality check complete", endMsg, "", "");
			exit;
		}
		StartNewRun();
		return;
	}

	//In a repeat, answered from it (RepeatRunAnswer)
	qcAnswer = RepeatRunAnswer(true);
	if (qcAnswer == "stop") RepeatStop("Quality check");
	if (qcAnswer == "resume") return;
	if (qcAnswer == "overwrite") {
		StartNewRun();
		return;
	}
	Dialog.create("Resume quality check");
	Dialog.addMessage(completed + " of " + RelPaths.length + " selections already assessed.");
	Dialog.addChoice("Action", newArray("Resume", "Restore images and start over"), "Resume");
	Dialog.show();
	if (Dialog.getChoice() != "Resume") StartNewRun();
}

/* A KEEP, RESUME OR OVERWRITE QUESTION IN A REPEAT (Repeat analysis), answered
 * from the main menu's property (RepeatValue) and never asked:
 *   ""           no repeat runs: the question is asked as ever
 *   "resume"     this step started in this repeat and did not finish
 *                (state=resume), and the question offers to resume or to
 *                finish (rraCanResume true)
 *   "overwrite"  the operator chose to overwrite what is on disk
 *                (overwrite=1); and a resume the question cannot offer, since
 *                what a resumed step finds on disk is this repeat's own
 *   "stop"       neither: results on disk the main menu did not ask about,
 *                which RepeatStop stops on
 * Hand-copied, byte-identical with RepeatStop, in both Image processing
 * macros (the Hand-drawn one's PrepareRun and SettleBranch are this one's,
 * and a repeat never runs it), Cell separation and Quality check.
 */
function RepeatRunAnswer(rraCanResume) {
	rraSource = RepeatValue("source");
	if (rraSource == "") return "";
	rraState = RepeatValue("state");
	if (rraState == "resume") {
		if (rraCanResume) return "resume";
		return "overwrite";
	}
	rraOver = RepeatValue("overwrite");
	if (rraOver == "1") return "overwrite";
	return "stop";
}

/* The stop RepeatRunAnswer's "stop" means: rsStage's results are on disk, and
 * the repeat may not overwrite them. The main menu asks about results before a
 * repeat starts, so this is a fault: the repeat stops here, and the menu says
 * where.
 */
function RepeatStop(rsStage) {
	exit("This experiment already has " + rsStage + " results on disk, and this\n"
		+ "Repeat analysis was not told to overwrite them, so it stops here.\n \n"
		+ "Run Repeat analysis again and choose Overwrite and continue to replace\n"
		+ "them, or leave them as they are.");
}

/* The check's section out of the Segmentation record: its rejects are back in the
 * set and measured, so the numbers it holds are no longer the set's. A new check
 * writes its own when it ends (AppendQualityCheckLine).
 */
function DropQualityCheckSection() {
	dqsPath = ProcessingRecordPath();
	if (!File.exists(dqsPath)) return;
	dqsText = File.openAsString(dqsPath);
	dqsAt = indexOf(dqsText, "\nQuality check ");
	if (dqsAt < 0) return;
	WaitUntilWritable(dqsPath);
	File.saveString(substring(dqsText, 0, dqsAt), dqsPath);
}

/* A true reset. Rejected cells are pulled back into Individual Selections before the
 * pool is rebuilt, so the fresh manifest covers the complete set rather than
 * whatever survived the previous pass.
 */
function StartNewRun() {
	//Before the restore, which brings the separated originals back with the rejects
	UndoSeparations();
	RestoreRejected();
	/* The kept count went with the check it counted: every reject is back, so
	 * left in place it showed this check done in the main menu, and the record
	 * a number of rejects that are being measured again, until a new pass ends.
	 */
	DeleteStageCount("CellsKept");
	DropQualityCheckSection();
	ResetManifest();
	BuildManifest();
	close("Log");
	if (RestoreFailed > 0) {
		showMessage("Quality check", d2s(RestoreFailed, 0) + " of the rejected selections could not be moved back into Individual Selections:\n"
			+ "a file of the same name is already there, or the folder cannot be written.\n \n"
			+ "They stay in Rejected Images/, so neither this check nor any measurement\n"
			+ "includes them. To include them, move them back by hand and start the\n"
			+ "check over.");
		RestoreFailed = 0;
	}
}

//A selection list's <condition>/<file>, in that condition's folder in _FluoroMAP Results
function CellPath(rel) {
	cut = lastIndexOf(rel, "/") + 1;
	cpRoot = ResultsRoot();
	return cpRoot + substring(rel, 0, cut) + "Individual Selections/" + substring(rel, cut);
}

/* THE SELECTIONS SAVED SINCE THE LIST WAS MADE, added to it as not yet assessed.
 * Segmentation or Draw ROIs resumed for an image left out as too large, one
 * stopped part way, or images added to the list, saves more into the same set,
 * so its date stays and the list would never name them, while the measurements
 * read them all. The pieces this check cut are left out: the ledger holds them.
 * They are put in the list's own order among those not assessed yet (OrderPending).
 */
function AddNewSelections() {
	ansAll = SelectionList("Individual Selections/");
	if (ansAll.length == 0) return;
	ansHave = "\n" + String.join(RelPaths, "\n") + "\n";
	if (File.exists(SeparationLedgerPath)) {
		ansRows = split(File.openAsString(SeparationLedgerPath), "\n\r");
		for (ans = 0; ans < ansRows.length; ans++) {
			ansParts = split(ansRows[ans], "\t");
			if (ansParts.length != 3) continue;
			ansFolder = substring(ansParts[1], 0, lastIndexOf(ansParts[1], "/") + 1);
			ansNames = split(ansParts[2], ";");
			for (anj = 0; anj < ansNames.length; anj++) ansHave = ansHave + ansFolder + ansNames[anj] + "\n";
		}
	}
	ansNew = newArray(0);
	for (ans = 0; ans < ansAll.length; ans++) {
		if (indexOf(ansHave, "\n" + ansAll[ans] + "\n") < 0) ansNew = Array.concat(ansNew, ansAll[ans]);
	}
	if (ansNew.length == 0) return;
	RequireSetOfBranch(ansNew[0]);
	ansWas = RelPaths.length;
	ansStatus = newArray(ansNew.length);
	for (ans = 0; ans < ansNew.length; ans++) ansStatus[ans] = "Pending";
	RelPaths = Array.concat(RelPaths, ansNew);
	Status = Array.concat(Status, ansStatus);
	OrderPending();
	MetaLine = replace(MetaLine, "Total=" + ansWas + ",", "Total=" + RelPaths.length + ",");
	ConsolidateManifest();
	//The check is no longer finished, so nothing may read it as done
	DeleteStageCount("CellsKept");
	ansWords = RecordCount(ansNew.length, "selection was", "selections were");
	CellSetNote = ansWords + " saved since the last quality check and added to it.";
}

/* The selections not assessed yet, put in the list's order again after more
 * joined them, behind those that are: at the end in folder order they would
 * group by condition, in a check that says its order is random. A list that
 * names no order is left as it is.
 */
function OrderPending() {
	if (QcOrder == "") return;
	opKeep = newArray(0);
	opKeepS = newArray(0);
	opRel = newArray(0);
	for (op = 0; op < RelPaths.length; op++) {
		opOne = RelPaths[op];
		opWas = Status[op];
		if (opWas == "Pending") {
			opRel = Array.concat(opRel, opOne);
		} else {
			opKeep = Array.concat(opKeep, opOne);
			opKeepS = Array.concat(opKeepS, opWas);
		}
	}
	if (opRel.length < 2) return;
	Array.sort(opRel);
	opOrder = OrderOf(opRel, getTime());
	for (op = 0; op < opRel.length; op++) {
		opOne = opRel[opOrder[op]];
		opKeep = Array.concat(opKeep, opOne);
		opKeepS = Array.concat(opKeepS, "Pending");
	}
	RelPaths = opKeep;
	Status = opKeepS;
}

/* The identity of the cell set on disk: the Created= stamp of the manifest of
 * the step that made it (SetManifest: Cell separation's, or Draw ROIs' for a
 * hand-drawn set), as digits - the run that cut these selections. It changes
 * exactly when the set's members can: both steps build a new manifest when they
 * start a new set (a fresh run, Overwrite, a manifest with nothing done), and
 * keep it while they resume or finish an interrupted run.
 *
 * Not the Segmentation record's Completed stamp. There is no record while Cell
 * separation is part way, so two different sets part way both read the same
 * "none" and passed as one: decisions made on one set moved the other's
 * same-named cells. A new stamp over cells only cut again from their fields
 * would start the check over and delete its
 * separation ledger, and a later restore would bring the separated originals back
 * beside their pieces.
 *
 * "none" when that manifest is gone or carries no Created=. This
 * pass never touches that manifest, so running it does not change the identity
 * it is compared against.
 */
function CurrentCellSet() {
	ccsPath = DocFile(SetManifest);
	if (!File.exists(ccsPath)) return "none";
	ccsLines = split(File.openAsString(ccsPath), "\n");
	if (ccsLines.length == 0) return "none";
	ccsMeta = replace(ccsLines[0], "\r", "");
	ccsAt = indexOf(ccsMeta, "Created=");
	if (ccsAt < 0) return "none";
	ccsMade = substring(ccsMeta, ccsAt + 8);
	ccsComma = indexOf(ccsMade, ",");
	if (ccsComma >= 0) ccsMade = substring(ccsMade, 0, ccsComma);
	ccsDigits = OnlyDigits(ccsMade);
	if (ccsDigits == "") return "none";
	return ccsDigits;
}

//The CellSet a manifest was built on, or "" from a manifest written before
//the field existed. Split on commas: no field in this header contains one.
function ManifestCellSet(meta) {
	mcsParts = split(meta, ",");
	for (mcs = 0; mcs < mcsParts.length; mcs++) {
		if (startsWith(mcsParts[mcs], "CellSet=")) {
			mcsOut = substring(mcsParts[mcs], 8);
			return mcsOut;
		}
	}
	return "";
}

//The .zip files of every condition's slSub, as <condition>/<file>, pooled across
//conditions in folder order. Individual Selections/ is what this check can show
function SelectionList(slSub) {
	slRoot = ResultsRoot();
	slFolders = newArray(0);
	if (File.isDirectory(slRoot)) slFolders = CleanFileList(slRoot);
	slOut = newArray(0);
	for (f = 0; f < slFolders.length; f++) {
		if (!endsWith(slFolders[f], "/")) continue;
		//Assigned first as house style; a call inside an if() is legal [TESTED]
		resSkip = IsReservedFolder(slFolders[f]);
		if (resSkip) continue;
		cellFolder = slRoot + slFolders[f] + slSub;
		if (!File.isDirectory(cellFolder)) continue;
		files = CleanFileList(cellFolder);
		for (g = 0; g < files.length; g++) {
			//Subfolders come back with a trailing "/", so "Rejected Images/"
			//is skipped by this filter rather than needing a special case.
			//Case-insensitive, to agree with every other file filter in the set
			if (!endsWith(toLowerCase(files[g]), ".zip")) continue;
			slOut = Array.concat(slOut, slFolders[f] + files[g]);
		}
	}
	return slOut;
}

/* THE SELECTIONS ON DISK ARE THIS BRANCH'S, or the check stops. Every branch
 * saves to Individual Selections/, and the experiment's branch changes as soon
 * as another branch's Image processing runs, before the step that replaces the
 * set: until then the set on disk is the last branch's, and its separations
 * would be cut by this one's rule (SeparateOne). Told by the first selection's
 * FluoroMAP.Outline stamp: Hand-drawn is Draw ROIs', and Thresholded and
 * Cellpose, both Cell separation's, go on alike. A selection saved before the
 * stamp existed carries none and is judged as before. Opened in batch mode:
 * outside it the window would carry the file's real name, and this pass is
 * blinded.
 *
 * Through CellPath: rsbRel is <condition>/<file>, and the file sits in the
 * condition's Individual Selections/. ResultsRoot() + rsbRel names no file,
 * whose length reads 0, so the check never ran.
 */
function RequireSetOfBranch(rsbRel) {
	rsbPath = CellPath(rsbRel);
	rsbStamp = "";
	if (File.length(rsbPath) > 0) {
		rsbWas = is("Batch Mode");
		setBatchMode(true);
		open(rsbPath);
		rsbId = getImageID();
		rsbStamp = Property.get("FluoroMAP.Outline");
		selectImage(rsbId);
		close();
		if (!rsbWas) setBatchMode(false);
	}
	if (rsbStamp == "") return;
	rsbHand = 0;
	if (rsbStamp == "Hand-drawn") rsbHand = 1;
	if (rsbHand == HandDrawn) return;
	rsbBranch = RecordedBranch();
	rsbNow = BranchName(rsbBranch);
	exit("The selections on disk were made in " + rsbStamp + " segmentation, and Image processing\n"
		+ "has since run for " + rsbNow + " segmentation.\n \n"
		+ "Run " + StageName + " to replace them, or measure them as they are.");
}

// Collection pass. Pools every selection across every condition, orders them
// as the start window says, writes the manifest.
function BuildManifest() {
	rel = SelectionList("Individual Selections/");
	if (rel.length == 0) {
		waitForUser("No selections found", "No selections were found in the Individual Selections folders in _FluoroMAP Results. Nothing to assess.");
		exit;
	}
	//This branch's own set, or the check stops here
	RequireSetOfBranch(rel[0]);

	/* THE ORDER, AS THE START WINDOW SAYS (OrderWindow),
	 * pooled across conditions:
	 *   Smallest to largest, Largest to smallest   by the area of each
	 *       selection's outline (SelectionAreas). Errors gather at the ends of
	 *       the size range - fragments and debris small, joined objects large -
	 *       and a page holding one size is drawn at a scale that suits it, since
	 *       every tile on a page shares one scale (QualityGrid.build). Largest
	 *       first ranks the areas negated, so equal areas keep path order there
	 *       too.
	 *   Random   shuffled by a seed the manifest records, nothing measured.
	 * Sorted by path first: Array.rankPositions keeps equal keys in the order it
	 * was given [TESTED], so equal areas keep a defined order and the
	 * recorded seed describes a defined starting order. The manifest then fixes
	 * the order, so a resume asks and measures nothing.
	 */
	Array.sort(rel);
	QcOrder = OrderWindow();
	bmSeed = getTime();
	bmOrder = OrderOf(rel, bmSeed);

	RelPaths = newArray(rel.length);
	for (g = 0; g < rel.length; g++) RelPaths[g] = rel[bmOrder[g]];

	Status = newArray(rel.length);
	for (g = 0; g < rel.length; g++) Status[g] = "Pending";

	//The cell set this pass judges - see PrepareRun
	CellSet = CurrentCellSet();
	MetaLine = "Order=" + QcOrder;
	if (QcOrder == ORDER_RANDOM) MetaLine = MetaLine + ",Seed=" + d2s(bmSeed, 0);
	MetaLine = MetaLine + ",Total=" + rel.length + ",CellSet=" + CellSet + ",Created=" + TimeStamp();

	out = MetaLine + "\n";
	out = out + "Index,RelativePath,Status\n";
	for (g = 0; g < RelPaths.length; g++) {
		out = out + g + "," + RelPaths[g] + ",Pending\n";
	}
	WaitUntilWritable(ManifestPath);
	File.saveString(out, ManifestPath);
}

//The positions of the selections orRel, sorted by path, in the order chosen (QcOrder): BuildManifest
function OrderOf(orRel, orSeed) {
	orKeys = newArray(orRel.length);
	if (QcOrder == ORDER_RANDOM) {
		random("seed", orSeed);
		for (orAt = 0; orAt < orRel.length; orAt++) orKeys[orAt] = random;
	} else {
		orAreas = SelectionAreas(orRel);
		for (orAt = 0; orAt < orRel.length; orAt++) {
			orKeys[orAt] = orAreas[orAt];
			if (QcOrder == ORDER_LARGE) orKeys[orAt] = -orAreas[orAt];
		}
	}
	orOrder = Array.rankPositions(orKeys);
	return orOrder;
}

/* The area of each selection's outline, by the paths in saRel: overlay entry
 * 0, the outline Segmentation saved, through getValue("Area"), so in the
 * selection's own calibrated units (pixels where it carries none). A selection
 * with no outline is measured whole. One that is empty or does not open reads
 * 0, and so comes first.
 *
 * Opened in batch mode, as PreparePage opens them: outside it a window would
 * carry the file's real name, and this pass is blinded. Batch mode is left as
 * it was found. One open a selection, with a percentage in the Log.
 */
function SelectionAreas(saRel) {
	saOut = newArray(saRel.length);
	saWas = is("Batch Mode");
	setBatchMode(true);
	saShown = 0;
	for (sa = 0; sa < saRel.length; sa++) {
		saOut[sa] = 0;
		saPath = CellPath(saRel[sa]);
		if (File.length(saPath) > 0) {
			saBefore = nImages;
			open(saPath);
			if (nImages > saBefore) {
				run("Select None");
				if (Overlay.size > 0) Overlay.activateSelection(0);
				saOut[sa] = getValue("Area");
				close();
			}
		}
		saShown = ReportProgressStep(sa + 1, saRel.length, saShown, "Measuring the selections", "measured");
	}
	if (!saWas) setBatchMode(false);
	return saOut;
}

/* THE WINDOW THIS CHECK OPENS ON when it builds a selection list:
 * the order the selections are shown in, as Setup's z window
 * draws its focus channel (Options sheet.js, a buttons row). The three orders
 * are buttons in a row, Smallest to largest chosen to start with (in a
 * repeat, analysis 1's order: OrderStartIndex); a press
 * chooses one, pale blue with a blue edge, and answers nothing, so they can be
 * clicked between freely; the chosen one's sentence shows over the row. Start
 * quality check, blue and on Enter at the bottom, goes on with the one chosen.
 * Asked only for a new list: a resume keeps the order its list was built in.
 * Closing the window stops the program before anything is measured or
 * written. Returns the order chosen.
 */
function OrderWindow() {
	owSpec = OrderSpec(OrderScripted);
	owOut = SheetCall("OptionsSheet.show(" + owSpec + ")");
	if (owOut == "CLOSED") exit;
	if (owOut == "HEADLESS") exit("Quality check needs a screen, because you judge its pages by eye.");
	owLines = split(owOut, "\n");
	owButton = GetStoredParameter(owLines, "button");
	owAt = parseInt(GetStoredParameter(owLines, "order"));
	if (owButton != ORDER_GO) owAt = -1;
	if (owAt == 0) return ORDER_SMALL;
	if (owAt == 1) return ORDER_LARGE;
	if (owAt == 2) return ORDER_RANDOM;
	exit("Quality check's start window gave an answer FluoroMAP cannot read:\n \n[" + owOut + "]");
}

/* The start window's spec, for OptionsSheet.show: one buttons row, the order,
 * opening on Smallest to largest, or in a repeat on analysis 1's order
 * (OrderStartIndex), and Start quality check under it. With no
 * x and y the sheet sits centred a third of the way down. osScripted is "" for
 * the operator, or the answer a harness gives in their place. Every string
 * goes through EndOfRunQuote, as PageSpec's do.
 */
function OrderSpec(osScripted) {
	osItems = "[" + EndOfRunQuote(ORDER_SMALL) + ", " + EndOfRunQuote(ORDER_LARGE) + ", " + EndOfRunQuote(ORDER_RANDOM) + "]";
	osTexts = "[" + EndOfRunQuote("Small fragments and debris come first.")
		+ ", " + EndOfRunQuote("Joined and oversized selections come first.")
		+ ", " + EndOfRunQuote("Shuffled, so the order says nothing about size or condition.") + "]";
	osAt = OrderStartIndex();
	osSpec = "{title: 'Quality check'"
		+ ", note: " + EndOfRunQuote("Choose the order the selections are shown in.")
		+ ", rows: [{key: 'order', kind: 'buttons', head: 'Order', items: " + osItems + ", index: " + d2s(osAt, 0) + ", texts: " + osTexts + "}]"
		+ ", buttons: [{label: " + EndOfRunQuote(ORDER_GO) + ", check: true}]"
		+ ", scripted: " + EndOfRunQuote(osScripted) + "}";
	return osSpec;
}

/* The order the start window opens on, as its position in the row: in a
 * repeat, analysis 1's, QC.Order in its Segmentation settings.txt
 * (RepeatSettingsLines), which this check writes there in the window's own
 * words (RepeatSettingsPatch); Smallest to largest, 0, outside a repeat, and
 * for an order analysis 1 did not record or that is none of the three. The
 * operator still chooses: the window is shown as ever.
 */
function OrderStartIndex() {
	osiLines = RepeatSettingsLines("Segmentation settings.txt");
	osiWas = GetStoredParameter(osiLines, "QC.Order");
	if (osiWas == ORDER_LARGE) return 1;
	if (osiWas == ORDER_RANDOM) return 2;
	return 0;
}

//What the note on every page says about the order, with its full stop
function OrderNote() {
	if (QcOrder == ORDER_SMALL) return ", from smallest to largest.";
	if (QcOrder == ORDER_LARGE) return ", from largest to smallest.";
	if (QcOrder == ORDER_RANDOM) return ", in a random order.";
	return ".";
}

/* The Segmentation record's line for the order, in the start window's words:
 * a setting the operator set. "" for a list that names no order.
 */
function OrderRecordLine() {
	if (QcOrder == "") return "";
	return "  Order: " + QcOrder + "\n";
}

// Rows are parsed on first and last comma, not by splitting, so a comma in a
// condition folder name or an image filename does not shift the columns.
function ReadManifest() {
	lines = split(File.openAsString(ManifestPath), "\n\r");
	MetaLine = lines[0];

	//The order the list was built in. Split on commas: no header field holds one
	QcOrder = "";
	rmParts = split(MetaLine, ",");
	for (rm = 0; rm < rmParts.length; rm++) {
		if (startsWith(rmParts[rm], "Order=")) QcOrder = substring(rmParts[rm], 6);
	}

	rows = lines.length - 2;
	if (rows < 0) rows = 0;
	RelPaths = newArray(rows);
	Status = newArray(rows);

	for (r = 0; r < rows; r++) {
		line = lines[r + 2];
		c1 = indexOf(line, ",");
		c2 = lastIndexOf(line, ",");
		//Cut short before its last comma it holds no path, and substring would
		//stop here on every run, unexplained. Named by row, never by file: blinded
		if (c2 <= c1) exit("The selection list is damaged. Row " + d2s(r + 1, 0) + " is incomplete, most likely because\n"
			+ "saving it was interrupted.\n \n" + ManifestPath + "\n \n"
			+ "Delete that file and run this program again.");
		RelPaths[r] = substring(line, c1 + 1, c2);
		Status[r] = substring(line, c2 + 1);
		/* A truncated row leaves garbage in Status, and anything that is not
		 * literally "Pending" counts as assessed - so a half-written manifest
		 * would report cells as done and skip them forever. Unrecognised goes
		 * back in the queue.
		 */
		srOk = KnownStatus(Status[r]);
		if (!srOk) Status[r] = "Pending";
	}
}

// A progress line carries the path and the decision as well as the index. Any line
// that does not reconcile against the manifest is a truncated write from a crash
// and is ignored, leaving that cell to be re-served.
function ReadProgress() {
	if (!File.exists(ProgressPath)) return;
	plines = split(File.openAsString(ProgressPath), "\n\r");
	for (p = 0; p < plines.length; p++) {
		line = plines[p];
		c1 = indexOf(line, ",");
		c2 = lastIndexOf(line, ",");
		if (c1 < 0 || c2 <= c1) continue;
		idx = parseInt(substring(line, 0, c1));
		if (isNaN(idx)) continue;
		if (idx < 0 || idx >= RelPaths.length) continue;
		if (substring(line, c1 + 1, c2) != RelPaths[idx]) continue;
		decision = substring(line, c2 + 1);
		drOk = KnownStatus(decision);
		if (!drOk) continue;
		Status[idx] = decision;
	}
}

// Merges the progress file into the manifest and removes the sidecar.
function ConsolidateManifest() {
	out = MetaLine + "\n";
	out = out + "Index,RelativePath,Status\n";
	for (g = 0; g < RelPaths.length; g++) {
		out = out + g + "," + RelPaths[g] + "," + Status[g] + "\n";
	}
	WaitUntilWritable(ManifestPath);
	File.saveString(out, ManifestPath);
	if (File.exists(ProgressPath)) ok = File.delete(ProgressPath);
}


/* The check's section of the Segmentation record. Rejected is counted from the
 * decisions, not from the files moved: a separated selection's original is moved
 * with the rejects, and is not one. CellsKept is set before it.
 */
function QualityRecordLines() {
	qrlRejected = StatusCount("Reject");
	CellsSeparated = StatusCount("Separated");
	PiecesMade = SeparatedPieces();
	//The order the pages showed them in, first: a setting the operator set
	qrlOut = OrderRecordLine();
	qrlOut = qrlOut + "  Selections rejected: " + d2s(qrlRejected, 0) + " of " + d2s(RelPaths.length, 0) + "\n";
	if (CellsSeparated > 0) {
		qrlOut = qrlOut + "  Selections separated: " + d2s(CellsSeparated, 0) + ", into " + d2s(PiecesMade, 0) + "\n";
		if (HandDrawn == 1) qrlOut = qrlOut + "  Smallest piece kept: " + d2s(100 * HAND_PIECE_SHARE, 0) + "% of the selection it was cut from\n";
	}
	qrlOut = qrlOut + "  Selections kept: " + d2s(CellsKept, 0) + "\n";
	return qrlOut;
}

//The end window's first lines: how many were assessed and moved, and how many could not be moved
function AssessedWords() {
	asdOut = RecordCount(RelPaths.length, "selection", "selections");
	asdMoved = RecordCount(CellsMoved, "selection", "selections");
	asdOut = asdOut + " assessed\n" + asdMoved + " moved to Rejected Images folders";
	if (MoveFailures > 0) {
		asdLeft = RecordCount(MoveFailures, "selection", "selections");
		asdOut = asdOut + "\n" + asdLeft + " could not be moved, so the measurements still read them. The Log names each one";
	}
	return asdOut;
}

/* Single pass, after the last page. The Rejected folder is created only in
 * conditions that actually have rejects.
 * File.rename returns 0 on failure. Unchecked, a reject that could not be moved
 * stays in Individual Selections and is measured anyway - a silent QC failure, which
 * is the one outcome this macro exists to prevent.
 */
/* Cells that survived the check, counted from Status rather than from
 * RelPaths.length - CellsMoved.
 *
 * MoveRejected skips a reject whose file is already gone, which is the normal
 * case when a finished run is re-opened and confirmed: every reject moved on the
 * first pass, so the second counts none and CellsMoved is 0. Subtracting that
 * would report every cell as kept, on exactly the path an operator takes to
 * check a finished run. Status is written to the manifest and says the same
 * thing on both paths.
 *
 * Pending and Separate cannot appear here - both callers run after every cell
 * is resolved and every separation done. A Separated cell is not kept, but the
 * cells it was separated into are, and they are counted from the ledger.
 */
function CellsKeptCount() {
	ckKept = 0;
	for (ck = 0; ck < RelPaths.length; ck++) {
		if (Status[ck] == "Keep") ckKept++;
	}
	ckPieces = SeparatedPieces();
	ckKept = ckKept + ckPieces;
	return ckKept;
}

//Every decision a manifest or progress line may carry. Anything else is a
//truncated write.
function KnownStatus(ksValue) {
	if (ksValue == "Keep") return true;
	if (ksValue == "Reject") return true;
	if (ksValue == "Separate") return true;
	if (ksValue == "Separated") return true;
	return false;
}

//How many cells carry this decision.
function StatusCount(scValue) {
	scN = 0;
	for (sc = 0; sc < Status.length; sc++) {
		if (Status[sc] == scValue) scN++;
	}
	return scN;
}

function MoveRejected() {
	CellsMoved = 0;
	MoveFailures = 0;
	for (g = 0; g < RelPaths.length; g++) {
		//A separated cell's original goes too: the cells it became replace it
		mrMove = false;
		if (Status[g] == "Reject") mrMove = true;
		if (Status[g] == "Separated") mrMove = true;
		if (!mrMove) continue;
		rel = RelPaths[g];
		cut = lastIndexOf(rel, "/") + 1;
		mrRoot = ResultsRoot();
		cellFolder = mrRoot + substring(rel, 0, cut) + "Individual Selections/";
		rejectFolder = cellFolder + "Rejected Images/";
		src = cellFolder + substring(rel, cut);
		/* ITS 3D TWIN GOES TOO: the same selection with every plane kept, saved
		 * under the same name in 3D Selections/ (Cell separation's keep z). Both 3D
		 * routines read every file there, so a reject's twin, or a separated
		 * clump's, was still measured in 3D. Moved before the test below, so a
		 * twin an earlier pass left behind goes on the next look. The two go
		 * together or not at all, as Draw ROIs' own check moves them: a twin that
		 * cannot be moved keeps its selection where it is.
		 */
		mrTwinDir = mrRoot + substring(rel, 0, cut) + "3D Selections/";
		mrTwin = mrTwinDir + substring(rel, cut);
		if (File.exists(mrTwin)) {
			if (!File.exists(mrTwinDir + "Rejected Images/")) File.makeDirectory(mrTwinDir + "Rejected Images/");
			mrOk = File.rename(mrTwin, mrTwinDir + "Rejected Images/" + substring(rel, cut));
			if (mrOk != 1) {
				MoveFailures = MoveFailures + 1;
				print("Could not move this rejected selection. Close it if it is open in another program, then open Quality check again: " + mrTwin);
				continue;
			}
		}
		if (!File.exists(src)) continue;   //already moved by an earlier pass
		if (!File.exists(rejectFolder)) File.makeDirectory(rejectFolder);
		ok = File.rename(src, rejectFolder + substring(rel, cut));
		if (ok == 1) {
			CellsMoved = CellsMoved + 1;
		} else {
			MoveFailures = MoveFailures + 1;
			print("Could not move this rejected selection. Close it if it is open in another program, then open Quality check again: " + src);
			//Back beside the selection that stays
			if (File.exists(mrTwinDir + "Rejected Images/" + substring(rel, cut))) mrOk = File.rename(mrTwinDir + "Rejected Images/" + substring(rel, cut), mrTwin);
		}
	}
}

/* THE SELECTIONS DRAW ROIS ITSELF SET ASIDE, as <condition>/<file>. It ends by
 * moving every selection no routine could measure - no outline, a few pixels, no
 * signal - to the same Rejected Images/ this check moves its rejects to, and
 * lists them in Selection integrity report.csv (RelativePath,Issue,Moved). They
 * are not this check's to bring back (RestoreRejected), and it never saw them
 * (SetCheckLine). Counted only while the file is still there, and never one this
 * check moved: a selection the operator put back by hand is on its list, and
 * carries its decision. Empty on a set Segmentation made, whatever report an
 * earlier hand-drawn set left.
 *
 * The path is read up to the second comma from the end: a file name may hold
 * commas, and no issue does.
 */
function IntegrityMoved() {
	imOut = newArray(0);
	if (HandDrawn != 1) return imOut;
	imPath = DocFile("Selection integrity report.csv");
	if (!File.exists(imPath)) return imOut;
	imLines = split(File.openAsString(imPath), "\n");
	imRoot = ResultsRoot();
	for (im = 1; im < imLines.length; im++) {
		imLine = replace(imLines[im], "\r", "");
		if (!endsWith(imLine, ",yes")) continue;
		imLine = substring(imLine, 0, lengthOf(imLine) - 4);
		imComma = lastIndexOf(imLine, ",");
		if (imComma < 1) continue;
		imRel = substring(imLine, 0, imComma);
		imCut = lastIndexOf(imRel, "/") + 1;
		if (!File.exists(imRoot + substring(imRel, 0, imCut) + "Individual Selections/Rejected Images/" + substring(imRel, imCut))) continue;
		imOurs = 0;
		for (imQ = 0; imQ < RelPaths.length; imQ++) {
			if (RelPaths[imQ] == imRel) {
				if (Status[imQ] == "Reject") imOurs = 1;
				if (Status[imQ] == "Separated") imOurs = 1;
			}
		}
		if (imOurs == 0) imOut = Array.concat(imOut, imRel);
	}
	return imOut;
}

/* The closing message's count against the step that saved the set: what it
 * recorded, and what this check assessed. That step counts two kinds this check
 * never shows, each counted in here and said, since left out either one read as a
 * shortfall: the time series of an experiment holding both (Timecourse
 * Selections/), and the selections Draw ROIs' own check moved after its count
 * (IntegrityMoved).
 */
function SetCheckLine() {
	sclSeries = SelectionList("Timecourse Selections/");
	sclAside = IntegrityMoved();
	sclLine = StageCheck("CellsSaved", StageName, RelPaths.length + sclSeries.length + sclAside.length);
	if (sclLine == "") return sclLine;
	if (sclSeries.length > 0) sclLine = sclLine + "\n" + d2s(sclSeries.length, 0) + " of them time series, which are not checked";
	if (sclAside.length > 0) sclLine = sclLine + "\n" + d2s(sclAside.length, 0) + " of them flagged by Draw ROIs, which are not checked";
	return sclLine;
}

// True reset. Pulls every rejected cell back into Individual Selections before the
// pool is rebuilt, so a fresh pass starts from the complete set. What Draw ROIs
// set aside itself stays where it is, and its 3D file with it (IntegrityMoved).
function RestoreRejected() {
	rrAside = IntegrityMoved();
	rrRoot = ResultsRoot();
	folders = newArray(0);
	if (File.isDirectory(rrRoot)) folders = CleanFileList(rrRoot);
	for (f = 0; f < folders.length; f++) {
		if (!endsWith(folders[f], "/")) continue;
		resSkip = IsReservedFolder(folders[f]);
		if (resSkip) continue;
		cellFolder = rrRoot + folders[f] + "Individual Selections/";
		rejectFolder = cellFolder + "Rejected Images/";
		if (!File.isDirectory(rejectFolder)) continue;
		files = CleanFileList(rejectFolder);
		for (g = 0; g < files.length; g++) {
			rrLow = toLowerCase(files[g]);
			rrSel = 0;
			if (endsWith(rrLow, ".zip")) rrSel = 1;
			if (endsWith(rrLow, ".tif")) rrSel = 1;
			if (rrSel == 0) continue;
			rrHeld = 0;
			for (rrA = 0; rrA < rrAside.length; rrA++) {
				if (rrAside[rrA] == folders[f] + files[g]) rrHeld = 1;
			}
			if (rrHeld == 1) continue;
			ok = File.rename(rejectFolder + files[g], cellFolder + files[g]);
			/* Counted, never named: the pass about to start is blinded, and the
			 * Log this used to print to was closed at once, so a reject that could
			 * not come back stayed out of the set unseen. StartNewRun says how many.
			 */
			if (ok != 1) RestoreFailed++;
		}
		//Only succeeds if the folder is now empty, which is the intended check
		ok = File.delete(rejectFolder);
	}
	//The 3D twins MoveRejected set aside with them, back the same way
	for (f = 0; f < folders.length; f++) {
		if (!endsWith(folders[f], "/")) continue;
		resSkip = IsReservedFolder(folders[f]);
		if (resSkip) continue;
		rrTwinDir = rrRoot + folders[f] + "3D Selections/";
		rrTwinRej = rrTwinDir + "Rejected Images/";
		if (!File.isDirectory(rrTwinRej)) continue;
		rrTwins = CleanFileList(rrTwinRej);
		for (g = 0; g < rrTwins.length; g++) {
			rrLow = toLowerCase(rrTwins[g]);
			rrSel = 0;
			if (endsWith(rrLow, ".zip")) rrSel = 1;
			if (endsWith(rrLow, ".tif")) rrSel = 1;
			if (rrSel == 0) continue;
			rrHeld = 0;
			for (rrA = 0; rrA < rrAside.length; rrA++) {
				if (rrAside[rrA] == folders[f] + rrTwins[g]) rrHeld = 1;
			}
			if (rrHeld == 1) continue;
			ok = File.rename(rrTwinRej + rrTwins[g], rrTwinDir + rrTwins[g]);
			if (ok != 1) RestoreFailed++;
		}
		ok = File.delete(rrTwinRej);
	}
}


/*
Below are housekeeping functions and functions to read saved experiment info
 */
//Import saved experiment information
function ReadSettingsFile() {
	if (!File.exists(StoredParameters)) {
		waitForUser("No experiment settings", "No saved settings were found for this experiment.\n \nRun Setup first. It saves the settings that every later\nprogram reads.");
		exit;
	}
	lines = split(File.openAsString(StoredParameters), "\n");
	BrightfieldChannels = BrightfieldChannelsFrom(lines, parseInt(GetStoredParameter(lines, "ChannelsDetected")));

	FilePath = GetStoredParameter(lines, "FilePath");
	if (FilePath == "") exit("The saved settings have no experiment folder:\n" + StoredParameters + "\nRe-run Setup.");
	if (!File.isDirectory(FilePath)) exit("The experiment folder cannot be found:\n" + FilePath + "\nRe-run Setup.");
	/* The branch gate, once the experiment folder is known and before any of
	 * Image processing's keys can stop the run - see RequireBranch.
	 */
	EnsureDocFolder();
	RequireBranch("Automated|Cellpose|Manual");
	rsfBranch = RecordedBranch();
	rsfName = BranchName(rsfBranch);
	if (rsfName == "Hand-drawn") {
		HandDrawn = 1;
		StageName = "Draw ROIs";
		SetManifest = "ROI selection manifest.csv";
		SetProgress = "ROI selection progress.txt";
		//CellSizeUm2 is not read: one in the config is another branch's
		return;
	}

	//Only a separation reads it; SeparateMarked stops there if it is missing
	CellSizeUm2 = parseFloat(GetStoredParameter(lines, "CellSizeUm2"));
}



//============================================================================
// Shared helper block - keep byte-identical in every fluoromap macro
//============================================================================
// The same text in every macro of both the automated and manual pipelines. This
// language has no include mechanism, so sharing means copying. To change
// anything: edit once, paste the whole block over every other copy, then run
// verify.sh, whose block identity check hashes every copy.
//
// Every function below is present in every macro whether or not that macro
// calls it. A per-file subset would make the block differ between files, which
// defeats both the single-paste update and the identity check.
//
// Every function defined in both this block and the measurement block -
// ActualChannel, CsvSafe, GetStoredParameter, the autoBrightness* functions,
// EndOfRun and the rest - is byte-identical, comment head included, to its copy
// there; verify.sh derives the list and checks it. Change one there and change
// it here in the same edit.
//
// Required globals - declared at file scope even when unused, because a
// function that writes an undeclared enclosing-scope scalar silently creates a
// local and leaves the outer value untouched, with no error [TESTED]:
//     var FilePath;          experiment root, from the config
//     var DocPath;           the results folder's _FluoroMAP Documentation/, set
//                            by EnsureDocFolder
//     var DocManifests;      \
//     var DocStaging;         |
//     var DocExclusions;      >  the five subfolders, also set by
//     var DocDiagnostics;     |  EnsureDocFolder and read only by DocFile
//     var DocRecords;        /
//     var DocTrail;          one file per stage run; assembled and pruned by
//                            CanonizeProcessingRecord
//     var ExcludedNames;     set by LoadExclusionList / AppendExclusions
//     var ManifestPath;      \  read by ResetManifest
//     var ProgressPath;      /
//     var channelPosition;   set by BuildChannelPositions, read by ActualChannel
//     var MainWindowW;       measured by RaiseMainWindow; read by
//     var MainWindowH;       PlaceTopOperatorDialog and PlaceLogWindow
//     var SeriesFoldersOn;   1 when a condition's sub-folders are read as time
//                            series, set by Setup from Merge time series.
//                            Declare it = 0 - see ConditionSourceEntries
//     var BrightfieldChannels;  config channels marked brightfield, ",2,4,",
//                            from BrightfieldChannelsFrom. Declare it = "" -
//                            see ChannelIsBrightfield
//     var MEMORY_SHARE;      the share of the free heap a memory check counts
//                            on. Declare it = 0.9 - see MemoryCanUse
//     var MemoryHave;        what MemoryFits last read, for the words.
//                            Declare it = -1
//     var HeapRegion;        G1's region in bytes, read once a run.
//                            Declare it = -2 - see HeapRegionBytes
//
// Ordering requirement. ActualChannel indexes channelPosition and does not
// guard against it being unbuilt, deliberately: a guard falling through to
// `return c` would hand back the original channel number, the exact wrong
// answer this machinery exists to prevent. Call EnsureChannelLabels once per
// image, straight after opening it, before anything asks for a channel.
//
// Nothing below reads a setting from the config. Callers pass what they need.
// ConfigPath names the file and ConfigPatch writes the keys a caller owns.
//============================================================================

//A trailing \r is stripped as a precaution: split(s, "\n") reads lines and
//leaves none on a file re-saved by a Windows editor [rulebook], but a stray one
//would point FilePath nowhere, and getFileList silently returns an empty list.
function GetStoredParameter(lines, key) {
	for (i = 0; i < lines.length; i++) {
		if (startsWith(lines[i], key + "=")) {
			value = substring(lines[i], lengthOf(key) + 1);
			value = replace(value, "\r", "");
			return value;
		}
	}
	return "";
}

/* FluoroMAP Config.txt's one address: ImageJ's preferences folder, beside
 * IJ_Prefs.txt (C:\Users\<you>\.imagej\ on Windows). Not the temp folder, which
 * Windows Storage Sense and macOS empty, taking an experiment's settings with
 * them. The main menu's ConfigPath names the same file:
 * the macro language and the script engine resolve the folder alike, and it
 * ends in a separator as the temp folder does.
 */
function ConfigPath() {
	cptDir = getDirectory("preferences");
	cptPath = cptDir + "FluoroMAP Config.txt";
	return cptPath;
}

/* Writes each key=value line of patchText into the config at cfgPath and
 * leaves every other line as it was. EVERY PROGRAM WRITES ONLY THE KEYS IT
 * OWNS, through this. Nothing rewrites the whole file but the main menu's Start
 * a new experiment, which replaces it by design (a new experiment leaves
 * every setting without provenance). Rebuilding the file from each program's
 * own key list means a key another program owns
 * has to be declared, read and written back by both, or it vanishes at the next
 * save.
 *
 * A key already in the file keeps its line and takes the new value; a new key
 * goes at the end, in the patch's order. A blank value ("Key=") is written and
 * reads as absent: GetStoredParameter returns "" for both. A key the patch names
 * twice takes its first value, as GetStoredParameter reads the first line, and
 * a key the file holds twice keeps one line. Blank lines and "\r" are dropped,
 * so a file re-saved by a Windows editor comes back clean. A key ends at its
 * first "=", so a value may hold one, and keys are matched exactly as
 * GetStoredParameter reads them: startsWith(line, key + "="), so ChannelUsed1
 * never touches ChannelUsed10, and case counts. NOT ==, which ignores case
 * between strings: ROITool would match a roitool line that
 * GetStoredParameter then cannot read. A missing file is created holding
 * the patch alone, and a missing folder first: ImageJ makes its preferences
 * folder only when it saves its preferences on quitting. One read and one write
 * per call, so callers patch every key they own at once.
 */
function ConfigPatch(cfgPath, patchText) {
	cptNew = split(patchText, "\n");
	cptKeys = newArray(cptNew.length);
	cptLines = newArray(cptNew.length);
	cptDone = newArray(cptNew.length);
	cptN = 0;
	for (cptI = 0; cptI < cptNew.length; cptI++) {
		cptLine = replace(cptNew[cptI], "\r", "");
		cptEq = indexOf(cptLine, "=");
		if (cptEq < 1) continue;
		//The key with its "=", as GetStoredParameter matches it
		cptKey = substring(cptLine, 0, cptEq + 1);
		cptSeen = 0;
		for (cptJ = 0; cptJ < cptN; cptJ++) {
			if (startsWith(cptLine, cptKeys[cptJ])) cptSeen = 1;
		}
		if (cptSeen == 1) continue;
		cptKeys[cptN] = cptKey;
		cptLines[cptN] = cptLine;
		cptN++;
	}
	cptOut = "";
	if (File.exists(cfgPath)) {
		cptOld = split(File.openAsString(cfgPath), "\n");
		for (cptI = 0; cptI < cptOld.length; cptI++) {
			cptLine = replace(cptOld[cptI], "\r", "");
			if (cptLine == "") continue;
			cptHit = -1;
			for (cptJ = 0; cptJ < cptN; cptJ++) {
				if (startsWith(cptLine, cptKeys[cptJ])) cptHit = cptJ;
			}
			if (cptHit < 0) {
				cptOut = cptOut + cptLine + "\n";
				continue;
			}
			if (cptDone[cptHit] == 1) continue;
			cptOut = cptOut + cptLines[cptHit] + "\n";
			cptDone[cptHit] = 1;
		}
	}
	for (cptJ = 0; cptJ < cptN; cptJ++) {
		if (cptDone[cptJ] != 1) cptOut = cptOut + cptLines[cptJ] + "\n";
	}
	cptDir = File.getParent(cfgPath);
	if (!File.isDirectory(cptDir)) File.makeDirectory(cptDir);
	File.saveString(cptOut, cfgPath);
}

/* A value of the repeat the main menu is running this program in (Repeat
 * analysis): the ImageJ property FluoroMAP.repeat, which the menu sets before
 * each program of a repeat and removes after it, key=value lines - source
 * (analysis 1's Repeat analysis settings folder, ending in a separator), state
 * (fresh, or resume when this step started in this repeat and did not finish),
 * overwrite (1 when the operator chose to overwrite the results already on
 * disk) and, for a measurement, record (its record name) and run (which of
 * analysis 1's runs this is, a Run.<n> of Measurement settings.txt). "" for
 * every key when no repeat started this program: then RepeatValue("source") is
 * "" and the program runs as ever. Read as Cell separation reads
 * FluoroMAP.before.
 */
function RepeatValue(rvKey) {
	rvText = eval("script", "var v = Packages.ij.IJ.getProperty('FluoroMAP.repeat'); (v == null) ? '' : '' + v;");
	if (rvText == "") return "";
	rvLines = split(rvText, "\n");
	rvOut = GetStoredParameter(rvLines, rvKey);
	return rvOut;
}

/* The lines of one of analysis 1's repeat settings files (Segmentation
 * settings.txt, Measurement settings.txt) for GetStoredParameter; none when
 * no repeat runs or the file is not there. For a measurement, the lines of its
 * own run alone (RepeatValue("run")), after the file's header: Measurement
 * settings.txt has a section for every run, a Routine.<n> line, its Run.<n>
 * line and its settings, so a program run on two channels or in two masks is
 * in it twice, under the same keys.
 */
function RepeatSettingsLines(rslFile) {
	rslSource = RepeatValue("source");
	if (rslSource == "") return newArray(0);
	rslPath = rslSource + rslFile;
	if (!File.exists(rslPath)) return newArray(0);
	rslLines = split(File.openAsString(rslPath), "\n");
	rslRun = RepeatValue("run");
	if (rslRun == "") return rslLines;
	rslKept = "";
	rslRoutine = "";
	rslMine = 1;
	for (rsl = 0; rsl < rslLines.length; rsl++) {
		rslLine = replace(rslLines[rsl], "\r", "");
		if (startsWith(rslLine, "Routine.")) {
			rslRoutine = rslLine + "\n";
			rslMine = 0;
			continue;
		}
		if (startsWith(rslLine, "Run.")) {
			rslName = substring(rslLine, indexOf(rslLine, "=") + 1);
			if (rslName == rslRun) rslMine = 1;
			if (rslMine == 1) rslKept = rslKept + rslRoutine;
		}
		if (rslMine == 1) rslKept = rslKept + rslLine + "\n";
	}
	rslOut = split(rslKept, "\n");
	return rslOut;
}

/* Drops every name beginning with a dot. The only enumeration point - nothing
 * else in this family may call getFileList directly.
 *
 * macOS writes an AppleDouble sidecar - "._Selection 1 Snap-39388.tif", ~4 KB of
 * Finder metadata and no image data - beside every real file on any filesystem
 * that cannot hold extended attributes. They are hidden on macOS and visible on
 * Windows, so they arrive unnoticed, and they exist for .csv and .txt too.
 * Every filter in this pipeline is an extension test and the sidecar ends in
 * ".tif", so unguarded it passes all of them: counts double, open() gets 4 KB
 * of metadata, and a survivor is exported under a name no downstream regex
 * parses. Filtering at enumeration is what makes it complete - one guard covers
 * every file type instead of only the ones someone remembered. Any leading dot
 * also catches .DS_Store and .Spotlight-V100.
 *
 * deliberately silent, and the one place this codebase drops input without
 * saying so: a sidecar is not a rejected sample, it is not data at all.
 * Rejected cells are still recorded, as everywhere else.
 */
function CleanFileList(dir) {
	cflRaw = getFileList(dir);
	cflOut = newArray(0);
	for (cfl = 0; cfl < cflRaw.length; cfl++) {
		if (startsWith(cflRaw[cfl], ".")) continue;
		cflOut = Array.concat(cflOut, cflRaw[cfl]);
	}
	return cflOut;
}

function IsReservedFolder(name) {
	trimmed = name;
	if (endsWith(trimmed, "/")) trimmed = substring(trimmed, 0, lengthOf(trimmed) - 1);
	/* Explicit branch rather than `return (a == b);`. The interpreter rejects a
	 * parenthesised expression with string operands inside a return statement -
	 * "String enclosed in parens" - even though the identical expression is
	 * legal on the right of an assignment.
	 */
	/* The documentation and results folders, with or without the underscore
	 * their names start with: without it is how an earlier version named them,
	 * and such a folder is still no condition.
	 */
	rfBare = toLowerCase(trimmed);
	if (startsWith(rfBare, "_")) rfBare = substring(rfBare, 1);
	if (rfBare == "fluoromap documentation") return true;
	//The results folder by name: every name that starts _FluoroMAP Results, so
	//_FluoroMAP Results - <experiment> (ResultsFolderName) whatever the experiment
	if (startsWith(rfBare, "fluoromap results")) return true;
	//A measurement's own folder in the results folder, _Measurement - <name>
	//(the measurement block's MeasureFolderName): its results, settings and
	//masks, never a condition. The underscore is required, so a raw condition
	//folder named "Measurement - ..." is still read
	if (startsWith(toLowerCase(trimmed), "_measurement - ")) return true;
	/* The darkfield folder (the Darkfield images row of the options sheet that
	 * opens Setup) is marked by this file inside it, and is never a condition.
	 * The sheet only lets it sit directly in the experiment folder, so that is
	 * the one level checked. The name is restated in the main menu and both
	 * Image processing macros.
	 *
	 * Tested against FilePath, the folder chosen, even where the measurement
	 * block walks ResultsPath: no condition in _FluoroMAP Results is a darkfield
	 * folder, since Setup refuses to mark one that has been segmented.
	 */
	rfRoot = FilePath;
	if (!endsWith(rfRoot, "/")) rfRoot = rfRoot + "/";
	if (File.exists(rfRoot + trimmed + "/FluoroMAP darkfield images.txt")) return true;
	return false;
}

/* True only if the folder exists and holds at least one matching file.
 * File.isDirectory alone is not evidence that anything is in it, and an empty
 * folder selected as a source produces nothing rather than an error. Matching
 * is case-insensitive to agree with every other file filter in the pipeline:
 * ".TIF" from a microscope export is still a .tif.
 */
function FolderHasMatch(folder, ext) {
	if (!File.isDirectory(folder)) return false;
	fl = CleanFileList(folder);
	for (m = 0; m < fl.length; m++) {
		if (endsWith(toLowerCase(fl[m]), toLowerCase(ext))) return true;
	}
	return false;
}

/* The Windowless Importer never raises an options window, by construction. It
 * reads neither its option string past open= nor the saved preferences, and
 * saves its own over them, so the keys here do nothing [rulebook, Opening].
 * TIFFs this pipeline wrote need neither - open() restores their hyperstack
 * dimensions from the ImageJ metadata they carry.
 *
 * The caller states which case it is rather than testing the extension: a
 * dataset whose native FileType is .tif would otherwise be opened by open() as
 * a flat stack with its channel axis collapsed.
 *
 * A file of more than seven channels comes out of the importer a plain
 * hyperstack, where open() makes a composite of its TIFF, so it is made one
 * here (CompositeIfPlain): a raw file reaches every caller as its converted
 * TIFF does.
 */
function OpenSource(p, isPipelineTif) {
	if (isPipelineTif) {
		open(p);
		return;
	}
	run("Bio-Formats Windowless Importer", "open=[" + p + "] color_mode=Default view=Hyperstack stack_order=XYCZT");
	CompositeIfPlain();
}

/* The current image made a composite when it is a plain hyperstack with
 * channels, as open() makes one of a TIFF holding channels. Bio-Formats opens a
 * file of more than seven channels so [TESTED], and a plain one has
 * one display range and one LUT for all its channels and no display mode, so
 * Stack.setDisplayMode stops on it [rulebook]. Make Composite keeps the
 * title, the calibration, the image properties and the selection, and gives
 * the image a new ID [TESTED]: call it before an ID is taken. Past
 * eight channels the composite is in color mode and stays there when composite
 * mode is asked for [TESTED]. One channel, an RGB image and a
 * composite are left as they are.
 */
function CompositeIfPlain() {
	getDimensions(cipW, cipH, cipC, cipZ, cipT);
	if (cipC < 2) return;
	if (is("composite")) return;
	if (bitDepth() == 24) return;
	run("Make Composite", "display=Composite");
}

/* Z stacks belong to Setup's z step and nowhere else. Time series belong to
 * neither.
 *
 * REJECTS ON EITHER AXIS despite the name, which says z because that is what it
 * was built for; renaming it would touch every stage that opens a source image,
 * for a word. The two axes are separate branches because only one of them has
 * somewhere to send the operator.
 *
 * The frames branch closed a real gap: this function read rzT and never tested
 * it, so a time series passed every one of these guards and reached the
 * measurement battery intact.
 *
 * Every stage after Setup assumes a flat image and nothing downstream would error
 * on a stack. Analyze Particles, Convert to Mask, getRawStatistics and every
 * measurement operate on the current slice, so a stack reaching this point
 * yields a complete set of plausible numbers from one arbitrary plane - usually
 * slice 1, often the dimmest. Called immediately after the open, before
 * anything transforms the image.
 *
 * whichFile is what an operator needs to find the offender. In a blinded pass
 * name the manifest index instead: a filename would unblind the run, whose
 * remaining images still have to be judged.
 *
 * nextStep is the caller's closing line, because the advice differs by stage. A
 * macro carrying a manifest must be started over rather than resumed once
 * Setup's z step has run, since the manifest records which folder each image
 * came from and the z step changes that folder.
 *
 * close("*") comes before exit(): exit() terminates immediately, so anything
 * still open - including a hidden batch-mode image - outlives the macro.
 *
 * not called by Setup, which reads raw data where a stack is legitimate and
 * flattens it. It carries it anyway, as every macro carries every block function.
 *
 * The FRAP/FDAP path does not call it either. A time series is not merely
 * tolerated there, it is required, so that branch asserts frames are present
 * rather than asking this to permit them.
 */
function RejectZStack(whichFile, nextStep) {
	getDimensions(rzW, rzH, rzC, rzZ, rzT);
	if (rzZ > 1) {
		close("*");
		exit("This image is a z stack with " + d2s(rzZ, 0) + " slices:\n"
			+ whichFile + "\n \n"
			+ "Run Setup again. It flattens every z stack as it prepares\n"
			+ "the images.\n \n"
			+ nextStep);
	}
	/* nextStep is deliberately not passed on here. Every caller builds it as
	 * advice about re-running after Setup's z step, which is the wrong
	 * instruction for a time series - it would send the operator to a step that
	 * cannot help.
	 */
	if (rzT > 1) {
		close("*");
		exit("This image is a time series with " + d2s(rzT, 0) + " frames:\n"
			+ whichFile + "\n \n"
			+ "Time series cannot be used here, because only one of the frames\n"
			+ "would be measured.\n \n"
			+ "Set up a FRAP or FDAP experiment in Hand-drawn segmentation, under\n"
			+ "Image processing. Move any other time series out of this\n"
			+ "experiment.");
	}
}

/* Channel identity - the slice label is the record.
 *
 * A saved image does not necessarily hold every channel the microscope wrote,
 * and dropping a channel compacts the axis: with 1, 2 and 4 enabled the file has
 * three slices carrying originals 1, 2 and 4, so Duplicate "channels=4"
 * addresses nothing - or worse, a real slice holding different data, producing a
 * full table of plausible numbers for the wrong channel.
 *
 * The contract: every channel carries "Channel<original number>" as its slice
 * label from the moment it is first opened, and every consumer resolves a
 * config channel number through ActualChannel rather than using it as a slice
 * index. ActualChannel below is byte-identical to its measurement-block copy, so
 * the two halves of the pipeline cannot resolve a channel differently.
 *
 * A config-derived map would also work, and is what the manual macro 3 does with
 * ChannelSlot. The difference is what it encodes: a config map says what the file
 * should contain, this reads what it does contain - so a file written by an older
 * version, or by a run with a different config, is caught rather than misread.
 */
function BuildChannelPositions(nDeclared) {
	channelPosition = newArray(nDeclared);
	getDimensions(bcpW, bcpH, bcpC, bcpZ, bcpT);
	bcpMulti = 0;
	if (bcpC * bcpZ * bcpT > 1) bcpMulti = 1;
	for (bcpI = 1; bcpI <= bcpC; bcpI++) {
		/* Read at z=1, t=1 explicitly, not at whatever the caller left current. A
		 * slice label belongs to a (c,z,t) plane, not to a channel [TESTED], so
		 * reading elsewhere could land on an unlabelled plane and report "no
		 * labels" for a file that has them - and EnsureChannelLabels would then
		 * restamp consecutively and destroy the mapping. Stack.setPosition throws
		 * on a single-image window.
		 */
		if (bcpMulti == 1) Stack.setPosition(bcpI, 1, 1);
		bcpLab = getMetadata("Label");
		/* Exact match, not startsWith. Bio-Formats populates slice labels from
		 * the acquisition metadata - a CZI arrives as "c:1/3 - name.czi #1"
		 * [TESTED] - so a prefix test would accept something that is not
		 * this pipeline's record.
		 */
		for (bcpJ = 0; bcpJ < nDeclared; bcpJ++) {
			if (bcpLab == "Channel" + d2s(bcpJ + 1, 0)) channelPosition[bcpJ] = bcpI;
		}
	}
	if (bcpMulti == 1) Stack.setPosition(1, 1, 1);
}

function CountChannelPositions(nDeclared) {
	ccpFound = 0;
	for (ccpI = 0; ccpI < nDeclared; ccpI++) {
		if (channelPosition[ccpI] > 0) ccpFound++;
	}
	return ccpFound;
}

/* Call once per image, straight after opening it.
 *
 * an image that already carries labels is authoritative and is left alone. It
 * was written by a stage that knew the mapping; this one does not, and
 * re-stamping would assume slice c is channel c - exactly false on a compacted
 * file, and false silently. That assumption is the most dangerous thing this
 * block prevents.
 */
function EnsureChannelLabels(nDeclared) {
	BuildChannelPositions(nDeclared);
	eclFound = CountChannelPositions(nDeclared);
	if (eclFound > 0) return;
	//No labels at all: a raw import, where slice c IS channel c by construction.
	getDimensions(eclW, eclH, eclC, eclZ, eclT);
	eclMulti = 0;
	if (eclC * eclZ * eclT > 1) eclMulti = 1;
	/* Every plane, not one per channel. A label belongs to a (c,z,t) plane
	 * [TESTED], so Stack.setChannel alone leaves a z stack one plane deep -
	 * every other z comes back empty, and a later Duplicate of a different
	 * slice carries no record.
	 */
	for (eclCi = 1; eclCi <= eclC; eclCi++) {
		for (eclZi = 1; eclZi <= eclZ; eclZi++) {
			for (eclTi = 1; eclTi <= eclT; eclTi++) {
				if (eclMulti == 1) Stack.setPosition(eclCi, eclZi, eclTi);
				setMetadata("Label", "Channel" + d2s(eclCi, 0));
			}
		}
	}
	if (eclMulti == 1) Stack.setPosition(1, 1, 1);
	BuildChannelPositions(nDeclared);
}

/* Re-stamp labels onto an image that lost them, using the mapping already built
 * from the source.
 *
 * `Z Project` drops slice labels [TESTED], both Average and Max. `Duplicate`
 * in all three forms and `Merge Channels` keep them, so projection is the one
 * operation in this pipeline that breaks the record.
 *
 * A projection preserves channel order, so slot i of the projection holds
 * whatever slot i of the source held, and channelPosition already says which
 * original that is - so the caller must have run EnsureChannelLabels on the
 * source before projecting.
 *
 * Unconditional, unlike EnsureChannelLabels: the point is that the target has no
 * labels, and detecting that would be circular.
 */
function ReapplyChannelLabels(nDeclared) {
	getDimensions(rcW, rcH, rcC, rcZ, rcT);
	rcMulti = 0;
	if (rcC * rcZ * rcT > 1) rcMulti = 1;
	for (rcJ = 0; rcJ < nDeclared; rcJ++) {
		rcSlot = channelPosition[rcJ];
		if (rcSlot < 1) continue;
		//A slot beyond what this image holds means the caller projected or
		//duplicated something narrower than the source. Skipped rather than
		//guessed: a wrong label is worse than a missing one.
		if (rcSlot > rcC) continue;
		for (rcZi = 1; rcZi <= rcZ; rcZi++) {
			for (rcTi = 1; rcTi <= rcT; rcTi++) {
				if (rcMulti == 1) Stack.setPosition(rcSlot, rcZi, rcTi);
				setMetadata("Label", "Channel" + d2s(rcJ + 1, 0));
			}
		}
	}
	if (rcMulti == 1) Stack.setPosition(1, 1, 1);
}

//Config channel number - the N of its Channel<N> label - to slice position in
//this particular image
function ActualChannel(c) {
	if (c < 1) return 1;
	if (channelPosition[c-1] > 0) return channelPosition[c-1];
	return c;
}

/* Reduce an open image to its included channels, compacting the axis.
 *
 * With 1, 2 and 4 included the result has three slices carrying originals 1, 2
 * and 4, each keeping its "Channel<original>" label - the only thing downstream
 * has here on once the numbering no longer matches.
 *
 * Split-then-merge, so no pixel is copied: Split Channels' images share the
 * source's pixel arrays and Merge Channels without keep moves them, so the step
 * holds the image once [READ, the 1.54p ChannelSplitter, HyperStackReducer and
 * RGBStackMerge]. Each split image carries its channel's label, LUT and display
 * range, grey in grayscale mode, as a Duplicate of one channel does, and Merge
 * Channels with non-contiguous slots compacts without inserting blanks and
 * carries labels across [TESTED]. Split drops the image properties, which a
 * Bio-Formats import, the only source here, does not carry [TESTED, rulebook].
 *
 * Idempotent, so a re-run cannot compact twice.
 */
function CompactToUsedChannels(nDeclared, usedFlags) {
	ctuUsed = 0;
	for (ctuI = 0; ctuI < nDeclared; ctuI++) {
		if (usedFlags[ctuI] == 1) ctuUsed++;
	}
	if (ctuUsed == 0) exit("No channels are included in Setup.\nRun Setup again and include at least one channel.");
	getDimensions(ctuW, ctuH, ctuC, ctuZ, ctuT);
	//Already compacted - nothing to drop
	if (ctuC == ctuUsed) return;
	if (ctuC < ctuUsed) exit("Setup includes " + RecordCount(ctuUsed, "channel", "channels") + ", but this image has only " + d2s(ctuC, 0) + ".");
	//Merge Channels defines color slots c1-c7 only
	for (ctuJ = 0; ctuJ < nDeclared; ctuJ++) {
		if (usedFlags[ctuJ] != 1) continue;
		if (ctuJ + 1 > 7) exit("Channel " + d2s(ctuJ + 1, 0) + " is included, but ImageJ can merge only seven channels.");
	}

	/* The source's Info text, its vendor key table ending in Location, is set
	 * back on the result below. Split Channels and Merge Channels both drop it
	 * (rulebook, Image properties).
	 */
	ctuInfo = getMetadata("Info");
	/* Split Channels needs a composite, which OpenSource makes of any image
	 * with channels, and names its images C<n>-<title> after closing the
	 * source, so the source takes a fixed title first.
	 */
	run("Select None");
	CompositeIfPlain();
	rename("cvSplit");
	run("Split Channels");
	/* Each position kept is the slot of the original whose label it carries:
	 * ActualChannel, not the original number, since the source may itself
	 * already be compacted relative to what the config declares.
	 */
	ctuKept = 0;
	for (ctuP = 1; ctuP <= ctuC; ctuP++) {
		ctuOrig = 0;
		for (ctuJ = 0; ctuJ < nDeclared; ctuJ++) {
			if (usedFlags[ctuJ] != 1) continue;
			ctuAt = ActualChannel(ctuJ + 1);
			if (ctuAt == ctuP) ctuOrig = ctuJ + 1;
		}
		selectImage("C" + d2s(ctuP, 0) + "-cvSplit");
		if (ctuOrig == 0) {
			close();
		} else {
			rename("cvCh" + d2s(ctuOrig, 0));
			ctuKept++;
		}
	}
	if (ctuKept != ctuUsed) exit("Only " + d2s(ctuKept, 0) + " of the " + d2s(ctuUsed, 0) + " included channels were found in this image.");
	ctuMerge = "";
	for (ctuJ = 0; ctuJ < nDeclared; ctuJ++) {
		if (usedFlags[ctuJ] != 1) continue;
		ctuMerge = ctuMerge + "c" + d2s(ctuJ + 1, 0) + "=[cvCh" + d2s(ctuJ + 1, 0) + "] ";
	}

	if (ctuUsed == 1) {
		/* A one-slot merge produces no composite at all - every source stays
		 * open and no Composite window appears, so the rename below would name
		 * the wrong image. With a single included channel its split image IS
		 * the answer, so the merge is skipped entirely.
		 */
		for (ctuS = 0; ctuS < nDeclared; ctuS++) {
			if (usedFlags[ctuS] != 1) continue;
			selectImage("cvCh" + d2s(ctuS + 1, 0));
		}
	} else {
		run("Merge Channels...", ctuMerge + "create");
		/* ⚠ THE RESULT IS NOT ALWAYS CALLED "Composite". Merge Channels names
		 * it "Composite" when the sources carry a Z axis and "Merged" when they
		 * carry a TIME axis [TESTED] - same option string,
		 * same channel count, same plane count, and the merge itself correct in
		 * both cases. Only the title differs.
		 *
		 * A successful merge CONSUMES its sources, and the only caller is
		 * ConvertToTiffs, which has exactly one image open when it gets here,
		 * split above and its channels not kept closed. So the merged image is
		 * the only window left, whatever it is called - and that test needs no
		 * name at all. Renamed at once so everything below stays name-stable.
		 */
		ctuLeft = getList("image.titles");
		if (ctuLeft.length != 1) exit("ImageJ's Merge Channels left " + d2s(ctuLeft.length, 0) + " windows open.\nExpected one merged image from " + RecordCount(ctuUsed, "included channel", "included channels") + ".");
		selectWindow(ctuLeft[0]);
		rename("Composite");
	}
	/* Set back byte for byte, nothing added: it still describes the source, and
	 * a reader maps each slot to its source channel by the Channel<N> label
	 * stamped next. Set before the labels, so a label is the last thing set.
	 */
	if (ctuInfo != "") setMetadata("Info", ctuInfo);

	/* Labels stamped from the known mapping rather than trusted to survive the
	 * merge. Slot order is ascending, so the k-th included original lands at
	 * position k. Testing showed the merge does carry labels but read one z
	 * only, and a wrong label here is silent corruption.
	 */
	getDimensions(ctuW2, ctuH2, ctuC2, ctuZ2, ctuT2);
	ctuMulti = 0;
	if (ctuC2 * ctuZ2 * ctuT2 > 1) ctuMulti = 1;
	ctuSlot = 0;
	for (ctuK = 0; ctuK < nDeclared; ctuK++) {
		if (usedFlags[ctuK] != 1) continue;
		ctuSlot++;
		for (ctuZi = 1; ctuZi <= ctuZ2; ctuZi++) {
			for (ctuTi = 1; ctuTi <= ctuT2; ctuTi++) {
				if (ctuMulti == 1) Stack.setPosition(ctuSlot, ctuZi, ctuTi);
				setMetadata("Label", "Channel" + d2s(ctuK + 1, 0));
			}
		}
	}
	if (ctuMulti == 1) Stack.setPosition(1, 1, 1);

	/* Assert what a wrong answer would have to fake. Compaction is the one step
	 * that can silently associate a measurement with the wrong channel.
	 */
	if (ctuC2 != ctuUsed) exit("The merged image has " + RecordCount(ctuC2, "channel", "channels") + ", but " + d2s(ctuUsed, 0) + " are included.");
	BuildChannelPositions(nDeclared);
	for (ctuM = 0; ctuM < nDeclared; ctuM++) {
		if (usedFlags[ctuM] != 1) continue;
		if (channelPosition[ctuM] < 1) exit("Channel " + d2s(ctuM + 1, 0) + " is included but has no label in the merged image.\nLater steps could not tell the channels apart.");
	}
}

/* Closes the Log window, if one is open. print("\\Close") is ImageJ's own Log
 * command: it closes the Log by its frame, the same TextWindow.close() an eval
 * would make, in a quarter of the time and with no script engine
 * [TESTED]. Not close("Log"):
 * close(title) reselects whichever image was current, by ID, even one already
 * closed, and then, with no other image open, stops the macro after an error
 * dialog saying "not found" [rulebook]. A progress pass
 * runs among images opened and closed in batch mode, which is exactly where
 * that happens.
 *
 * THE isOpen GUARD IS NOT OPTIONAL. print() builds a Log window before it reads
 * a "\\" command, so an unguarded \\Close with no Log open flashes one on screen
 * and closes it [TESTED]. Headless there is no Log, and this does
 * nothing.
 */
function CloseLogWindow() {
	if (isOpen("Log")) print("\\Close");
}

/* One progress line, rewritten in place, for the long unattended passes.
 *
 * Returns the step index - a twentieth, so the figure moves every 5%. The caller
 * hands it back as shownStep, so nothing prints until the step advances: twenty
 * lines over a four-hundred-image run rather than four hundred.
 *
 * "\Clear" first, so the window holds one figure. During these passes the Log
 * is a progress readout and carries nothing else, which means anything recorded
 * per file must go to a CSV in the documentation tree - a print here survives
 * only until the next step. The geometry survives the clear [TESTED].
 *
 * a percentage, not a fraction: "1/4 images converted" was read as one image
 * out of four, which is what it says. Two lines, label then figure, rewritten
 * together because the clear takes the label too - a bare percentage does not
 * say what is being counted, and these passes run back to back.
 *
 * A total below 1 returns shownStep untouched, or the division gives a silent NaN.
 */
function ReportProgressStep(seen, total, shownStep, label, verb) {
	if (total < 1) return shownStep;
	/* These two constants are reciprocal and must stay so: 20 steps of 5% each.
	 * The step index below is multiplied by 5 to print, so changing one without
	 * the other does not error - it walks the readout past 100% or stops it
	 * short, and a progress bar that ends at 50% reads as a run that died.
	 */
	rptStep = floor(seen * 20 / total);
	/* The first item always prints, even at 0%, so the window is never blank
	 * while a long pass runs. Without this nothing appeared until the count
	 * crossed a step: on a 400-image conversion that was 39 images of an empty
	 * Log - the caller clears the window immediately before - through the
	 * longest unattended operation in the pipeline. An operator cannot tell
	 * that from a run that has hung.
	 *
	 * Returning rptStep unchanged on that first pass is what stops 0% printing
	 * twice: shownStep stays 0, so the next real advance to 5% still fires.
	 * Nested rather than && - the operators here do not short-circuit.
	 */
	if (rptStep <= shownStep) {
		if (seen > 1) return shownStep;
	}
	/* CLOSED AT 100%, NOT SHOWN AT IT: a finished pass
	 * leaves no readout behind, so the dialog that follows it is not answered
	 * beside a stale percentage. Nothing is lost: the readout clears itself on
	 * every step, so the Log holds only its own two lines here.
	 */
	if (rptStep >= 20) {
		CloseLogWindow();
		return rptStep;
	}
	//Asked before the print, because the print is what creates the window
	rptNew = !isOpen("Log");
	print("\\Clear");
	print(label);
	print(d2s(rptStep * 5, 0) + "% of images " + verb);
	/* PLACED ONCE A PASS, NOT ON EVERY STEP. PlaceLogWindow is an
	 * eval("script"), 230-440 ms each, and one placement holds: the geometry
	 * survives both a print and a close [rulebook, Window management]. Re-placing
	 * on each of twenty-one steps costs seconds a pass and moves nothing.
	 * It skips the eval when the Log is already in place.
	 *
	 * After the print, not before it: PlaceLogWindow is a no-op when there is no
	 * Log to move, and on the first progress line of a session there is not one
	 * until the print above creates it - which left every percent readout at the
	 * platform default, a narrow strip on Windows and full screen on macOS.
	 *
	 * The first line of a pass raises the toolbar, which carries ImageJ's own
	 * progress bar and status line - buried under images it says nothing - and
	 * RaiseMainWindow places the Log as it does. Once, not per step: a raise
	 * steals focus. A resumed pass starts part way, so its first line can arrive
	 * with seen above 1; if that line is what created the Log, it is placed here.
	 */
	if (seen <= 1) {
		RaiseMainWindow();
	} else if (rptNew) {
		PlaceLogWindow();
	}
	return rptStep;
}

/* How many source images the conversion stage should produce, counted from disk
 * rather than from a manifest. Paired with CountConversionDone, this tells a
 * complete previous conversion from one that crashed part way - a distinction
 * the ledger alone cannot make, because it only ever grows.
 */
/* Condition-level reserved folder names - the counterpart to IsReservedFolder,
 * which only knows the folders at the EXPERIMENT level.
 *
 * Load-bearing the moment anything descends into a raw condition folder:
 * without it the descent reads Temp/, or an older experiment's Merged/ - RGB
 * figure composites - and Individual
 * Selections/ as though they were acquisition subfolders, and they pass every
 * extension test in this pipeline because they are .tif. Everything but Temp/
 * is written into _FluoroMAP Results now, and the names stay for experiments
 * analysed before it was.
 *
 * Every name here is written by some part of this pipeline. ADD TO IT IN THE
 * SAME EDIT that adds a new per-condition output folder.
 */
function IsConditionSubfolderReserved(name) {
	csrTrim = name;
	if (endsWith(csrTrim, "/")) csrTrim = substring(csrTrim, 0, lengthOf(csrTrim) - 1);
	csrLow = toLowerCase(csrTrim);
	if (csrLow == "temp") return true;
	if (csrLow == "individual selections") return true;
	if (csrLow == "3d selections") return true;
	if (csrLow == "timecourse selections") return true;
	if (csrLow == "cellprofiler images") return true;
	if (csrLow == "3d colocalization images") return true;
	if (csrLow == "timecourse colocalization images") return true;
	if (csrLow == "timecourse 3d colocalization images") return true;
	if (csrLow == "merged") return true;
	if (csrLow == "frap series") return true;
	return false;
}

/* Every source file in one condition folder, as a path RELATIVE to it:
 * "img.czi" for a loose file, "Series 01/img.czi" for one a level down.
 *
 * A LEVEL DOWN ONLY WITH SeriesFoldersOn, which Setup sets from the options
 * sheet's Merge time series row. With it off a sub-folder is ignored, whatever
 * it holds: not listed, so not counted and not converted. Setup sets it before
 * anything is counted: the conversion, its progress total, the done count and
 * the metadata pre-pass all read it here, and two that read different answers
 * would disagree about how many files there are.
 *
 * ONE LEVEL, NOT A RECURSIVE WALK. A timecourse is acquired as
 * <condition>/<series folder>/<images>, and that is the only nesting this
 * pipeline recognises. Descending arbitrarily deep would sweep in whatever
 * else happens to be under a condition folder, and there is no depth at which
 * that stops being a guess.
 *
 * Loose files come FIRST and in enumeration order, so a flat dataset produces
 * exactly the list it produced before this function existed - the conversion
 * ledger keys off these strings, so a reordering would look like a fresh
 * dataset to a resumed run.
 */
function ConditionSourceEntries(conditionDir, srcExt) {
	cseOut = newArray(0);
	cseFiles = CleanFileList(conditionDir);
	for (cse = 0; cse < cseFiles.length; cse++) {
		if (endsWith(cseFiles[cse], "/")) continue;
		if (endsWith(toLowerCase(cseFiles[cse]), toLowerCase(srcExt))) {
			cseOut = Array.concat(cseOut, cseFiles[cse]);
		}
	}
	if (SeriesFoldersOn != 1) return cseOut;
	for (cse2 = 0; cse2 < cseFiles.length; cse2++) {
		if (!endsWith(cseFiles[cse2], "/")) continue;
		cseRes = IsConditionSubfolderReserved(cseFiles[cse2]);
		if (cseRes) continue;
		cseInner = CleanFileList(conditionDir + cseFiles[cse2]);
		for (cse3 = 0; cse3 < cseInner.length; cse3++) {
			if (endsWith(cseInner[cse3], "/")) continue;
			if (endsWith(toLowerCase(cseInner[cse3]), toLowerCase(srcExt))) {
				cseEntry = cseFiles[cse2] + cseInner[cse3];
				cseOut = Array.concat(cseOut, cseEntry);
			}
		}
	}
	return cseOut;
}

/* The TIFF stem for one relative entry. Temp/TIFFs/ stays FLAT, so a file from
 * a subfolder is prefixed with it: "Series 01/img.czi" becomes
 * "Series 01 - img".
 *
 * The prefix is for UNIQUENESS, not for parsing. Two subfolders may each hold
 * an "img.czi", and a flat output folder would silently overwrite one with the
 * other. Nothing reads the grouping back out of this name - the source layout
 * is recorded in "Source metadata manifest.csv", which is what Timecourse
 * assembly reads - so a subfolder name containing " - " costs nothing.
 *
 * AN OME-TIFF'S ".ome" GOES WITH ITS EXTENSION: "img.ome.tif" becomes "img".
 * Fiji's open() hands any file named .ome.tif to Bio-Formats, whatever it
 * holds, and every later stage opens this TIFF with open(): Bio-Formats would
 * then read a depth of 0 as 1 and drop a time unit [TESTED]. Two
 * sources this makes one stem are refused
 * by Setup's scan (ConversionNameClash).
 */
function TiffNameFor(relEntry, srcExt) {
	tnfBase = relEntry;
	if (endsWith(toLowerCase(tnfBase), toLowerCase(srcExt))) {
		tnfBase = substring(tnfBase, 0, lengthOf(tnfBase) - lengthOf(srcExt));
	}
	if (endsWith(toLowerCase(tnfBase), ".ome")) tnfBase = substring(tnfBase, 0, lengthOf(tnfBase) - 4);
	tnfAt = lastIndexOf(tnfBase, "/");
	if (tnfAt < 0) return tnfBase;
	tnfSub = substring(tnfBase, 0, tnfAt);
	tnfName = substring(tnfBase, tnfAt + 1);
	tnfOut = tnfSub + " - " + tnfName;
	return tnfOut;
}

//Counted through the same enumeration the conversion loop walks, so the two
//cannot disagree - a shortfall would leave the progress readout short of 100%.
function CountSourceFiles(srcExt) {
	csTotal = 0;
	csFolders = CleanFileList(FilePath);
	for (csF = 0; csF < csFolders.length; csF++) {
		if (!endsWith(csFolders[csF], "/")) continue;
		csRes = IsReservedFolder(csFolders[csF]);
		if (csRes) continue;
		csEntries = ConditionSourceEntries(FilePath + csFolders[csF], srcExt);
		csTotal = csTotal + csEntries.length;
	}
	return csTotal;
}

/* How many of those are converted: recorded in the ledger AND with their TIFF
 * still on disk. The ledger outlives the TIFFs - Cell separation deletes
 * Temp/TIFFs/ when it finishes and the ledger stays - so counting the ledger
 * alone offered "Keep existing" for TIFFs that were gone.
 *
 * Walked through ConditionSourceEntries, the enumeration CountSourceFiles and
 * the conversion loop use. Reading loose files only would make an
 * experiment acquired into subfolders read a finished conversion as stopped
 * part way - and one acquired entirely in subfolders as never started, which
 * the default start-over then wiped without asking.
 */
function CountConversionDone(srcExt) {
	cdPath = DocFile("Conversion ledger.txt");
	if (!File.exists(cdPath)) return 0;
	cdText = File.openAsString(cdPath);
	cdDone = 0;
	cdFolders = CleanFileList(FilePath);
	for (cdF = 0; cdF < cdFolders.length; cdF++) {
		if (!endsWith(cdFolders[cdF], "/")) continue;
		cdRes = IsReservedFolder(cdFolders[cdF]);
		if (cdRes) continue;
		cdEntries = ConditionSourceEntries(FilePath + cdFolders[cdF], srcExt);
		for (cdI = 0; cdI < cdEntries.length; cdI++) {
			/* Concatenated into a variable first. Passing `folder[i] + file[j]` straight
			 * into a user function raises a closing-parenthesis parse error at the plus
			 * sign. A built-in takes the identical expression happily, and so does a user
			 * function when a plain variable leads the concatenation. It is an array element
			 * leading a concatenation inside a user function's argument list that the parser
			 * rejects.
			 */
			cdRel = cdFolders[cdF] + cdEntries[cdI];
			cdSeen = ConversionRecorded(cdText, cdRel);
			if (!cdSeen) continue;
			cdEntry = cdEntries[cdI];
			cdBase = TiffNameFor(cdEntry, srcExt);
			cdTif = FilePath + cdFolders[cdF] + "Temp/TIFFs/" + cdBase + ".tif";
			if (File.exists(cdTif)) cdDone++;
		}
	}
	return cdDone;
}

/* Drops every ledger line whose TIFF is no longer on disk, before a resumed
 * conversion reads the ledger. The scan and the conversion loop both take a
 * ledger line to mean "this file's TIFF exists": left in, the loop skipped the
 * file as converted and the scan recorded it as such, and the file reached no
 * later stage except through the raw fallback.
 */
function PruneConversionLedger(srcExt) {
	pclPath = DocFile("Conversion ledger.txt");
	if (!File.exists(pclPath)) return;
	pclLines = split(File.openAsString(pclPath), "\n");
	pclOut = "";
	pclDropped = 0;
	for (pcl = 0; pcl < pclLines.length; pcl++) {
		pclOne = replace(pclLines[pcl], "\r", "");
		if (pclOne == "") continue;
		//The path is the first tab-separated field - see ConversionRecorded
		pclRel = pclOne;
		pclTab = indexOf(pclRel, "\t");
		if (pclTab >= 0) pclRel = substring(pclRel, 0, pclTab);
		pclKeep = false;
		pclSlash = indexOf(pclRel, "/");
		if (pclSlash > 0) {
			pclCond = substring(pclRel, 0, pclSlash + 1);
			pclEntry = substring(pclRel, pclSlash + 1);
			pclBase = LedgerTiffStem(pclEntry, srcExt);
			pclTif = FilePath + pclCond + "Temp/TIFFs/" + pclBase + ".tif";
			if (File.exists(pclTif)) pclKeep = true;
		}
		if (!pclKeep) {
			pclDropped++;
			continue;
		}
		pclOut = pclOut + pclOne + "\n";
	}
	if (pclDropped == 0) return;
	File.saveString(pclOut, pclPath);
}

/* TiffNameFor for a source converted earlier, by its own extension where that is
 * not the file type in force: an experiment converted from .nd2 may be set to
 * .tif since, and "img.nd2" still names img.tif.
 */
function LedgerTiffStem(ltsEntry, ltsExt) {
	ltsUse = ltsExt;
	if (!endsWith(toLowerCase(ltsEntry), toLowerCase(ltsExt))) {
		ltsDot = lastIndexOf(ltsEntry, ".");
		if (ltsDot > lastIndexOf(ltsEntry, "/") + 1) ltsUse = substring(ltsEntry, ltsDot);
	}
	ltsStem = TiffNameFor(ltsEntry, ltsUse);
	return ltsStem;
}

/* Converted images whose source file is no longer on disk, kept because the TIFF
 * may be the only copy: a line break, then a line for each, its TIFF's path
 * under the experiment folder, a tab and its ledger line. "" for none. One whose
 * TIFF a source of the file type in force now makes (img.nd2 replaced by
 * img.tif) is not among them.
 */
function OrphanConversions(ocExt) {
	ocPath = DocFile("Conversion ledger.txt");
	if (!File.exists(ocPath)) return "";
	ocLines = split(File.openAsString(ocPath), "\n");
	ocOut = "";
	for (oc = 0; oc < ocLines.length; oc++) {
		ocOne = replace(ocLines[oc], "\r", "");
		if (ocOne == "") continue;
		ocRel = ocOne;
		ocTab = indexOf(ocRel, "\t");
		if (ocTab >= 0) ocRel = substring(ocRel, 0, ocTab);
		if (File.exists(FilePath + ocRel)) continue;
		ocSlash = indexOf(ocRel, "/");
		if (ocSlash <= 0) continue;
		ocEntry = substring(ocRel, ocSlash + 1);
		ocDot = lastIndexOf(ocRel, ".");
		if (ocDot > lastIndexOf(ocRel, "/")) {
			if (File.exists(FilePath + substring(ocRel, 0, ocDot) + ocExt)) continue;
		}
		ocBase = LedgerTiffStem(ocEntry, ocExt);
		ocTif = substring(ocRel, 0, ocSlash + 1) + "Temp/TIFFs/" + ocBase + ".tif";
		if (!File.exists(FilePath + ocTif)) continue;
		ocOut = ocOut + ocTif + "\t" + ocOne + "\n";
	}
	if (ocOut == "") return "";
	return "\n" + ocOut;
}

/* Wipe every trace of a previous conversion so the next one starts clean, but
 * for the images OrphanConversions names.
 *
 * the TIFFS themselves are deleted, not just the ledger. A converted TIFF
 * carries the channel selection in force when it was written, so re-converting
 * after the operator changed which channels are included would otherwise leave
 * stale files behind - and FolderHasMatch would route the next stage at them.
 */
function ClearConversion(ccExt) {
	ccProgress = DocFile("Conversion ledger.txt");
	//A TIFF whose source is gone stays, with its line: nothing could write it again
	ccKept = OrphanConversions(ccExt);
	ccLines = "";
	ccRows = split(ccKept, "\n");
	for (ccR = 0; ccR < ccRows.length; ccR++) {
		ccTab = indexOf(ccRows[ccR], "\t");
		if (ccTab > 0) ccLines = ccLines + substring(ccRows[ccR], ccTab + 1) + "\n";
	}
	//Assigned: File.delete echoes its return value to the Log
	if (File.exists(ccProgress)) ok = File.delete(ccProgress);
	if (ccLines != "") File.saveString(ccLines, ccProgress);
	ccRecord = DocFile("Conversion record.txt");
	if (File.exists(ccRecord)) ok = File.delete(ccRecord);

	ccFolders = CleanFileList(FilePath);
	for (ccF = 0; ccF < ccFolders.length; ccF++) {
		if (!endsWith(ccFolders[ccF], "/")) continue;
		ccRes = IsReservedFolder(ccFolders[ccF]);
		if (ccRes) continue;
		ccDir = FilePath + ccFolders[ccF] + "Temp/TIFFs/";
		if (!File.isDirectory(ccDir)) continue;
		ccFiles = CleanFileList(ccDir);
		for (ccI = 0; ccI < ccFiles.length; ccI++) {
			if (indexOf(ccKept, "\n" + ccFolders[ccF] + "Temp/TIFFs/" + ccFiles[ccI] + "\t") >= 0) continue;
			if (endsWith(toLowerCase(ccFiles[ccI]), ".tif")) ok = File.delete(ccDir + ccFiles[ccI]);
		}
		ok = File.delete(ccDir);
	}
}

/* Exact line match, not indexOf. "A/img1.czi" is a substring of "A/img10.czi",
 * so a containment test would mark the second done as soon as the first was,
 * silently leaving a file that never converts and never reports.
 */
function ConversionRecorded(doneText, rel) {
	if (doneText == "") return false;
	crLines = split(doneText, "\n");
	for (crI = 0; crI < crLines.length; crI++) {
		//A precaution: split(s, "\n") reads lines and leaves no "\r" on a CRLF file
		crOne = replace(crLines[crI], "\r", "");
		/* ONLY THE PATH FIELD IS COMPARED. The conversion ledger carries the
		 * calibration each file arrived with and the one it was written at,
		 * tab-separated after the path; the skip and override lists are bare
		 * paths. A line with no tab IS its own first field, so both forms go
		 * through here unchanged - which is also why a ledger written before
		 * those fields existed still resumes correctly rather than re-converting
		 * the dataset.
		 */
		crAt = indexOf(crOne, "\t");
		if (crAt >= 0) crOne = substring(crOne, 0, crAt);
		if (crOne == rel) return true;
	}
	return false;
}

/* The Bio-Formats import settings in force, as one line for the record.
 *
 * These are saved preferences, not macro state: the Windowless Importer reads
 * neither "autoscale=false" in its option string nor these preferences, and
 * saves its own over them [rulebook, Opening] - so the only thing available is to
 * read them and write them down. Autoscale sets the display range and
 * run("8-bit") scales by the display range, so where open() reads these on a
 * native file, an operator whose Fiji is configured differently gets
 * different thresholds from the same data, with nothing erroring.
 *
 * Recorded at conversion because that is the last point Bio-Formats touches the
 * data; whatever these say is frozen into the TIFFs.
 */
function BioFormatsPrefsLine() {
	bpAuto = call("ij.Prefs.get", "bioformats.autoscale", "UNSET");
	bpStack = call("ij.Prefs.get", "bioformats.stackFormat", "UNSET");
	bpOrder = call("ij.Prefs.get", "bioformats.stackOrder", "UNSET");
	bpGroup = call("ij.Prefs.get", "bioformats.groupFiles", "UNSET");
	bpColor = call("ij.Prefs.get", "bioformats.colorMode", "UNSET");
	return "autoscale=" + bpAuto + "  stackFormat=" + bpStack + "  stackOrder=" + bpOrder + "  groupFiles=" + bpGroup + "  colorMode=" + bpColor;
}

/* Independent recount from disk rather than a counter incremented in the
 * processing loop. Two numbers derived different ways are what make a mismatch
 * auditable - a single counter has nothing to contradict it.
 */
function CountTifsUnder(relSub) {
	stgTotal = 0;
	stgFolders = CleanFileList(FilePath);
	for (si = 0; si < stgFolders.length; si++) {
		if (!endsWith(stgFolders[si], "/")) continue;
		//Assigned first as house style; a call inside an if() is legal [TESTED]
		stgSkip = IsReservedFolder(stgFolders[si]);
		if (stgSkip) continue;
		stgPath = FilePath + stgFolders[si] + relSub;
		if (!File.isDirectory(stgPath)) continue;
		stgFiles = CleanFileList(stgPath);
		for (sj = 0; sj < stgFiles.length; sj++) {
			if (endsWith(toLowerCase(stgFiles[sj]), ".tif")) stgTotal++;
		}
	}
	return stgTotal;
}

function DeleteIfExists(p) {
	if (File.exists(p)) ok = File.delete(p);
}

/////////////////////////// the results folder ///////////////////////////////
/* EVERYTHING FLUOROMAP WRITES FOR AN EXPERIMENT IS IN ONE FOLDER in the
 * experiment folder, named for it (ResultsFolderName), so an analysis can be
 * shared as one folder that still says which experiment it came from:
 *
 *   _FluoroMAP Results - <experiment>/
 *     _Segmentation record.txt       \  the current pair, the two documents a
 *     _Measurement record.txt        /  person reads
 *     _<name>Results.csv             the measurement routines' results
 *     <condition>/                   each condition's selections, under its
 *                                    raw condition folder's name (ResultsFolder)
 *     _FluoroMAP Documentation/      everything the records are built from
 *
 * The raw condition folders hold the images and, while segmentation runs,
 * Temp/, which FileCleanup deletes as segmentation ends. The darkfield folder's
 * marker is the one other file FluoroMAP leaves outside.
 *
 * A measurement routine reads this folder or the experiment folder holding it
 * (the measurement block's ReadMeasurementConfig), so a copy of it can be
 * measured anywhere, under any name. Segmentation reads the raw images, so it
 * refuses a results folder chosen as the experiment (RefuseResultsFolder).
 * A results folder is known by its name alone (IsResultsFolder): nothing in
 * it says what it is. Inside the experiment folder it keeps its name: one
 * under another name - made before the experiment folder was renamed, or
 * copied in from another experiment - stops every program until it is renamed
 * or moved out (RefuseMisnamedResults).
 */

/* The results folder's name for the experiment folder rfnDir: "_FluoroMAP
 * Results - " and the experiment folder's own name, so a copy shared on its
 * own still says which experiment it came from. One
 * trailing separator is dropped, and the name is what follows the last one.
 * The characters a Windows folder name cannot hold are left out - only a
 * drive root, "D:/", has one, and gives "D" - and a name that comes out empty
 * gives "_FluoroMAP Results" alone. Filtered a character at a time rather than
 * with replace(), whose backslashes the rulebook records going wrong inside a
 * function. Byte-identical in both blocks, and twinned in
 * the main menu: a name-table test runs them all (verify.sh). A string:
 * assign it alone before building on it (rulebook, The parser, restriction 2).
 */
function ResultsFolderName(rfnDir) {
	rfnBack = fromCharCode(92);
	rfnName = "" + rfnDir;
	if (endsWith(rfnName, "/")) rfnName = substring(rfnName, 0, lengthOf(rfnName) - 1);
	if (endsWith(rfnName, rfnBack)) rfnName = substring(rfnName, 0, lengthOf(rfnName) - 1);
	rfnCut = lastIndexOf(rfnName, "/");
	rfnAt = lastIndexOf(rfnName, rfnBack);
	if (rfnAt > rfnCut) rfnCut = rfnAt;
	rfnName = substring(rfnName, rfnCut + 1);
	rfnBad = "/:*?<>|" + rfnBack + fromCharCode(34);
	rfnOut = "";
	for (rfn = 0; rfn < lengthOf(rfnName); rfn++) {
		rfnCh = substring(rfnName, rfn, rfn + 1);
		if (indexOf(rfnBad, rfnCh) < 0) rfnOut = rfnOut + rfnCh;
	}
	if (lengthOf(rfnOut) == 0) return "_FluoroMAP Results";
	return "_FluoroMAP Results - " + rfnOut;
}

/* The experiment's results folder, FilePath + ResultsFolderName(FilePath) +
 * "/" - _FluoroMAP Results - <experiment>/ - made or not: no state to set
 * first. ASSIGN IT BEFORE USING IT: a string-returning call that leads an
 * operator, follows a return or goes straight into a call stops the macro
 * (rulebook, The parser, restriction 2), so rr = ResultsRoot(); then rr + "...".
 */
function ResultsRoot() {
	rrtName = ResultsFolderName(FilePath);
	return FilePath + rrtName + "/";
}

/* TRUE WHEN THE FOLDER irfDir IS A RESULTS FOLDER BY ITS NAME: its own name,
 * what follows the last separator once one trailing separator is dropped,
 * starts "_FluoroMAP Results" in any case, as every name ResultsFolderName
 * gives does, whatever experiment it was made for, or the same without the
 * underscore, as an earlier version named it. The name is all there is:
 * nothing inside the folder says what it is, so one renamed to something else
 * entirely is not known for one (IsReservedFolder tests the same prefix).
 * Assign it before testing it, as with IsReservedFolder.
 */
function IsResultsFolder(irfDir) {
	irfBack = fromCharCode(92);
	irfName = "" + irfDir;
	if (endsWith(irfName, "/")) irfName = substring(irfName, 0, lengthOf(irfName) - 1);
	if (endsWith(irfName, irfBack)) irfName = substring(irfName, 0, lengthOf(irfName) - 1);
	irfCut = lastIndexOf(irfName, "/");
	irfAt = lastIndexOf(irfName, irfBack);
	if (irfAt > irfCut) irfCut = irfAt;
	irfName = substring(irfName, irfCut + 1);
	irfName = toLowerCase(irfName);
	if (startsWith(irfName, "_")) irfName = substring(irfName, 1);
	if (startsWith(irfName, "fluoromap results")) return true;
	return false;
}

/* A results folder chosen as the experiment - the experiment's own, or a copy
 * of it - refused before anything is written. Taken, it would grow a results
 * folder of its own, and a measurement there would read that and never the
 * selections beside it. Known by its name (IsResultsFolder). rrfDir is the
 * folder chosen, ending in its separator. Called by EnsureResultsRoot with
 * FilePath, so by every stage before its first write, and by Setup as it
 * starts, before FilePath is set.
 */
function RefuseResultsFolder(rrfDir) {
	rrfIs = IsResultsFolder(rrfDir);
	if (!rrfIs) return;
	exit("This folder is a _FluoroMAP Results folder, not an experiment folder:\n \n" + rrfDir
		+ "\n \nThis program works on the experiment folder that holds _FluoroMAP Results, with its original images."
		+ "\nChoose that folder in the FluoroMAP main menu. A _FluoroMAP Results folder can be measured as it is.");
}

/* AN EXPERIMENT WHOSE RESULTS FOLDER HAS ANOTHER NAME: the refusal's message
 * for the experiment folder mrmDir, ending in its separator, or "" when there
 * is nothing to refuse. A results folder takes the experiment folder's name as
 * it is made (ResultsFolderName), so an experiment folder renamed since holds
 * it under the old one. A results folder copied in from another experiment looks
 * the same, and nothing tells them apart, so the message gives both remedies
 * and the operator, who knows which it is, chooses: renamed, it is read as
 * this experiment's; another experiment's, it goes. Nothing to say when the
 * experiment's own results folder is there, or when no folder in it is named
 * as a results folder (IsResultsFolder): an experiment never segmented, or
 * segmented before results folders existed. Its own function so a test can
 * read the message.
 */
function MisnamedResultsMessage(mrmDir) {
	mrmName = ResultsFolderName(mrmDir);
	if (File.isDirectory(mrmDir + mrmName + "/")) return "";
	mrmList = CleanFileList(mrmDir);
	for (mrm = 0; mrm < mrmList.length; mrm++) {
		if (!endsWith(mrmList[mrm], "/")) continue;
		mrmIs = IsResultsFolder(mrmList[mrm]);
		if (!mrmIs) continue;
		mrmOld = substring(mrmList[mrm], 0, lengthOf(mrmList[mrm]) - 1);
		//With no underscore it is an earlier version's, and what is inside it needs one too
		if (!startsWith(mrmOld, "_")) {
			mrmOut = "This experiment folder holds a results folder saved by an earlier version of FluoroMAP:\n \n" + mrmOld
				+ "\n \nThis version names that folder\n \n" + mrmName
				+ "\n \nGive it that name to go on with its analysis. Inside it, the documentation folder, the two records and every results CSV each need an underscore at the start of their names too."
				+ "\nIf that folder came from another experiment, move it out of this experiment folder.";
			return mrmOut;
		}
		mrmOut = "This experiment folder holds a _FluoroMAP Results folder under another name:\n \n" + mrmOld
			+ "\n \nFluoroMAP names that folder after the experiment folder it is in, which makes it\n \n" + mrmName
			+ "\n \nIf this experiment folder was renamed after its analysis, give that folder this name to go on with it."
			+ "\nIf that folder came from another experiment, move it out of this experiment folder.";
		return mrmOut;
	}
	return "";
}

/* AN EXPERIMENT WHOSE RESULTS FOLDER HAS ANOTHER NAME stops the program before
 * it writes anything, with MisnamedResultsMessage's words. Taken as missing,
 * a stage would start a second, empty results folder beside it, and a
 * measurement would read the raw condition folders and find no selections.
 * rmrDir is the experiment folder, ending in its separator. Called by
 * EnsureResultsRoot, so by every stage before its first write; by Setup as it
 * starts; and by the measurement block's ResolveResultsPath, so by every routine
 * as it starts.
 */
function RefuseMisnamedResults(rmrDir) {
	rmrMsg = MisnamedResultsMessage(rmrDir);
	if (rmrMsg != "") exit(rmrMsg);
}

/* The results folder (ResultsRoot), made if missing - once the experiment is
 * known to hold no results folder under another name (RefuseMisnamedResults),
 * so a second one is never started. Nothing is written in it here: it is
 * known by its name (IsResultsFolder). Everything that makes the results
 * folder makes it through here.
 */
function EnsureResultsRoot() {
	RefuseResultsFolder(FilePath);
	RefuseMisnamedResults(FilePath);
	errDir = ResultsRoot();
	if (!File.isDirectory(errDir)) File.makeDirectory(errDir);
}

/* A condition's folder in _FluoroMAP Results - ResultsFolder(ConditionFolder,
 * "Individual Selections/") - made level by level where missing, returned
 * ending in "/". cond is the condition folder's name as CleanFileList gives
 * it, with or without its "/", and sub likewise, or "" for the condition's own
 * folder. One level at a time, as EnsureDocFolder makes its tree: whether
 * File.makeDirectory makes missing parents is not established.
 */
function ResultsFolder(cond, sub) {
	EnsureResultsRoot();
	rsfDir = ResultsRoot();
	rsfDir = rsfDir + cond;
	if (!endsWith(rsfDir, "/")) rsfDir = rsfDir + "/";
	if (!File.isDirectory(rsfDir)) File.makeDirectory(rsfDir);
	if (sub == "") return rsfDir;
	rsfDir = rsfDir + sub;
	if (!endsWith(rsfDir, "/")) rsfDir = rsfDir + "/";
	if (!File.isDirectory(rsfDir)) File.makeDirectory(rsfDir);
	return rsfDir;
}

/////////////////////////// documentation folder /////////////////////////////
/* Every manifest, log, exclusion list and record that governs pipeline behaviour
 * lives in one folder, _FluoroMAP Documentation/ in _FluoroMAP Results.
 * Experiment settings are not here - those stay in FluoroMAP Config.txt in
 * ImageJ's preferences folder (ConfigPath).
 *
 * The folder sits alongside the condition folders in _FluoroMAP Results, so
 * every loop that enumerates them must skip it or it is treated as a
 * condition. That is what IsReservedFolder is for, and why the name is
 * reserved.
 */
/* The tree is sorted by lifetime, not by file type. What separates these files
 * is what happens when one is deleted, and a .csv/.txt split cuts across that.
 *
 *   Manifests/    delete one and that stage re-runs from scratch in a new
 *                 random order - the manifests carry the seed
 *   Staging/      append-only sidecars, deleted when their stage completes.
 *                 Empty is the correct end state; a file here means a crash
 *   Exclusions/   read back by later stages; changes what is analysed
 *   Diagnostics/  one row per image, read back by nothing. For the operator
 *   Records/      prose summaries, written once per stage
 *   Trail/        one file per stage run, what the Segmentation record is
 *                 assembled from
 *
 * README.txt and FluoroMAP stage counts.txt sit beside them, and Measurement
 * Settings/, created on demand by the measurement block's
 * MeasurementSettingsFile - not by this function. The two records a person
 * reads are one level up, at the top of _FluoroMAP Results; the superseded
 * pairs are kept here (RetireRecords), so that top holds only the current
 * pair.
 */
function EnsureDocFolder() {
	EnsureResultsRoot();
	edfRoot = ResultsRoot();
	DocPath = edfRoot + "_FluoroMAP Documentation/";
	if (!File.exists(DocPath)) File.makeDirectory(DocPath);
	DocManifests = DocPath + "Manifests/";
	DocStaging = DocPath + "Staging/";
	DocExclusions = DocPath + "Exclusions/";
	DocDiagnostics = DocPath + "Diagnostics/";
	DocRecords = DocPath + "Records/";
	DocTrail = DocPath + "Trail/";
	if (!File.exists(DocManifests)) File.makeDirectory(DocManifests);
	if (!File.exists(DocStaging)) File.makeDirectory(DocStaging);
	if (!File.exists(DocExclusions)) File.makeDirectory(DocExclusions);
	if (!File.exists(DocDiagnostics)) File.makeDirectory(DocDiagnostics);
	if (!File.exists(DocRecords)) File.makeDirectory(DocRecords);
	if (!File.exists(DocTrail)) File.makeDirectory(DocTrail);
	WriteDocReadme();
}

/* The two records a person reads, at the top of _FluoroMAP Results.
 *
 * ProcessingRecordPath is the CURRENT one and never carries a timestamp. When a
 * new one is canonized the existing pair is renamed to carry the timestamp
 * written inside it, and moved into the documentation folder (RetireRecords),
 * so exactly one file ever has the plain name and a person opening the folder
 * cold does not have to sort anything.
 *
 * The file is the Segmentation record.
 */
function ProcessingRecordPath() {
	prpRoot = ResultsRoot();
	return prpRoot + "_Segmentation record.txt";
}

function MeasurementRecordPath() {
	mrpRoot = ResultsRoot();
	return mrpRoot + "_Measurement record.txt";
}

/* Resolves a bare documentation filename to its full path. Creates nothing.
 *
 * the taxonomy lives here and nowhere else. Call sites pass a bare filename, so
 * no caller can write outside the tree - the same reason StartDocCsv and
 * EnsureDocCsvHeader refuse a full path.
 *
 * a ledger is not a progress file, and the suffix is what says so. The five
 * "* progress.txt" sidecars are transient - ConsolidateManifest deletes each one
 * as its stage finishes. "Conversion ledger.txt" is appended by conversion,
 * which only Setup runs, and deleted only when the operator converts again
 * (ClearConversion): sorted on the suffix it would have joined the throwaways,
 * and the first person to clear Staging/ between runs would have silently
 * re-converted the dataset.
 *
 * An unrecognised name is a hard error rather than a fallback to the tree root,
 * so a new documentation file has to be classified deliberately.
 */
function DocFile(fileName) {
	dfLower = toLowerCase(fileName);
	if (endsWith(fileName, "manifest.csv")) return DocManifests + fileName;
	if (endsWith(fileName, "ledger.txt")) return DocManifests + fileName;
	if (endsWith(fileName, "progress.txt")) return DocStaging + fileName;
	//Matched lower-cased: the pair is "Saturated images.csv" and "Excluded
	//saturated images.csv", and the capital moves with the word
	if (indexOf(dfLower, "saturated images") >= 0) return DocExclusions + fileName;
	if (indexOf(dfLower, "structure images") >= 0) return DocExclusions + fileName;
	if (indexOf(dfLower, "mismatched images") >= 0) return DocExclusions + fileName;
	if (indexOf(dfLower, "zero-clipped images") >= 0) return DocExclusions + fileName;
	if (endsWith(fileName, "record.txt")) return DocRecords + fileName;
	//Setup's Image exclusion review's answers, one key=value line a row, which
	//Image processing carries into its trail entry (RecordStageSection)
	if (endsWith(fileName, "answers.txt")) return DocRecords + fileName;
	//Beside the subfolders: the README explains them, and the stage counts are
	//machine state read by StageCheck and the main menu
	if (fileName == "README.txt") return DocPath + fileName;
	if (fileName == "FluoroMAP stage counts.txt") return DocPath + fileName;
	//The trail. One file per stage run, named by the stage and the time it
	//finished - see RecordStageSection.
	if (endsWith(fileName, " trail.txt")) return DocTrail + fileName;
	/* The repeat settings, what a later analysis repeats this one from (Repeat
	 * analysis), in their own folder, which the writer makes
	 * (WriteSegmentationSettings). The plain names only: RetireRecords dates
	 * the superseded ones in the same folder.
	 */
	dfRepeat = DocPath + "Repeat analysis settings/";
	if (fileName == "Segmentation settings.txt") return dfRepeat + fileName;
	if (fileName == "Measurement settings.txt") return dfRepeat + fileName;
	/* Last, and deliberately a catch-all: diagnostics are the category that grows.
	 * It would also swallow a settings CSV. Only the measurement family writes
	 * those and it uses MeasurementSettingsFile, so this is unreachable today -
	 * but if an ROI macro ever writes one, add a rule for it above this line.
	 */
	if (endsWith(fileName, ".csv")) return DocDiagnostics + fileName;
	exit("Unclassified documentation file:\n" + fileName + "\nAdd it to DocFile() before writing it.");
}

/* Per-image diagnostics go to disk, not to the log. The Log is cleared by the
 * next pass, closed by the next macro, and gone when ImageJ exits, so a number
 * an operator might want to look up later cannot live there. The Log keeps only
 * the narrative.
 *
 * StartDocCsv is for a pass that runs from scratch every time: it deletes any
 * previous file and writes the header, and rows are appended as measured, so a
 * crash keeps everything up to that point.
 *
 * EnsureDocCsvHeader is for a resumable pass, where earlier rows must survive.
 * It writes the header if the file is new and refuses to append if an existing
 * header does not match - misaligned rows beneath a plausible header is the worst
 * available failure mode, because nothing errors and the numbers look right.
 *
 * Both take a bare filename and hand it to DocFile. Neither is called per row:
 * the header check reads the whole file, so doing it on every append would be
 * quadratic in the number of images.
 */
function StartDocCsv(fileName, header) {
	sdcPath = DocFile(fileName);
	//Assigned: File.delete echoes its return value to the Log as a bare "1"
	WaitUntilWritable(sdcPath);
	if (File.exists(sdcPath)) sdcOk = File.delete(sdcPath);
	File.append(header, sdcPath);
}

function EnsureDocCsvHeader(fileName, header) {
	edcPath = DocFile(fileName);
	if (!File.exists(edcPath)) {
		WaitUntilWritable(edcPath);
		File.append(header, edcPath);
		return;
	}
	//Split on both characters, each a separator: a file re-saved by a Windows
	//editor still gives its header whole, and it compares equal
	edcLines = split(File.openAsString(edcPath), "\n\r");
	if (edcLines.length == 0) {
		WaitUntilWritable(edcPath);
		File.append(header, edcPath);
		return;
	}
	edcFirst = replace(edcLines[0], "\r", "");
	if (edcFirst != header) exit("This documentation file has an unexpected header, so this run will not\nappend to it:\n" + edcPath + "\nExpected: " + header + "\nFound:    " + edcFirst + "\nMove or delete that file and start a new run.");
}

//One row onto a file opened by StartDocCsv or EnsureDocCsvHeader. Kept as a
//function so the path is resolved in one place rather than at every call site.
function AppendDocRow(fileName, row) {
	adrPath = DocFile(fileName);
	WaitUntilWritable(adrPath);
	File.append(row, adrPath);
}

/* Holds the run until a file can be written. A spreadsheet holds the file it
 * has open (Excel on Windows), and a write to it stops the macro: at the end of
 * a run that would lose every measurement in the table. So every CSV and record
 * a person may have open is asked for here before it is written or renamed.
 *
 * Renaming a file to its own name changes nothing, and answers 0 while another
 * program holds it [TESTED with Excel], in 0.2 ms, so it can be asked for every
 * row. A sync or virus scanner holds a file for a moment, so it is tried for two
 * seconds before the operator is asked.
 *
 * byte-identical in the segmentation and measurement blocks.
 */
function WaitUntilWritable(wuwPath) {
	if (!File.exists(wuwPath)) return;
	wuwTries = 0;
	wuwOk = File.rename(wuwPath, wuwPath);
	while (wuwOk == 0) {
		wuwTries++;
		if (wuwTries % 8 == 0) {
			waitForUser("File in use", "Another program has this file open, so FluoroMAP cannot save it:\n \n"
				+ wuwPath + "\n \nClose it there (in Excel, for example), then press OK.");
		} else {
			wait(250);
		}
		wuwOk = File.rename(wuwPath, wuwPath);
	}
}

/* A value that cannot break the column it sits in. A comma in a filename would
 * shift every field after it one column left, under a header that still looks
 * correct.
 *
 * byte-identical in the segmentation and measurement blocks: the two halves of
 * the pipeline must escape a filename the same way, or the same image appears
 * under two names in two CSVs.
 */
function CsvSafe(s) {
	out = "" + s;
	out = replace(out, ",", "_");
	out = replace(out, "\"", "");
	out = replace(out, "\n", " ");
	return out;
}

/* The documentation folder's README, for a person who opens the folder:
 * written again whenever its text differs, so an experiment made by an earlier
 * FluoroMAP gets the current one. Every line of it must be true of the code:
 * what each folder holds, and what deleting it costs.
 */
function WriteDocReadme() {
	rp = DocFile("README.txt");
	rt = "";
	rt = rt + "_FluoroMAP Documentation\n";
	rt = rt + "\n";
	rt = rt + "START ONE FOLDER UP, in _FluoroMAP Results:\n";
	rt = rt + "    _Segmentation record.txt  every setting used to make the selections on\n";
	rt = rt + "                              disk, named as it was on screen, in the order\n";
	rt = rt + "                              the steps ran, with what each step produced\n";
	rt = rt + "    _Measurement record.txt   what each measurement was set to, and which\n";
	rt = rt + "                              Segmentation record it was measured against\n";
	rt = rt + "These two describe the selections on disk now. A record in this folder with a\n";
	rt = rt + "date in its name is an older one, kept for reference.\n";
	rt = rt + "\n";
	rt = rt + "This folder holds the files those two are built from. The FluoroMAP programs\n";
	rt = rt + "read many of them, so deleting or editing one can change what the next run\n";
	rt = rt + "does.\n";
	rt = rt + "\n";
	rt = rt + "Do not give a condition folder this folder's name. Every program skips it.\n";
	rt = rt + "\n";
	rt = rt + "WHAT EACH FOLDER HOLDS\n";
	rt = rt + "    Manifests/    each step's image list, and which images are done. Delete\n";
	rt = rt + "                  one and that step starts over, in a new shuffled order if\n";
	rt = rt + "                  the list was shuffled. Conversion ledger.txt is here too.\n";
	rt = rt + "                  It lists the images already converted to TIFF.\n";
	rt = rt + "    Staging/      the progress of a step that is running or was stopped part\n";
	rt = rt + "                  way. It is empty when every step has finished.\n";
	rt = rt + "    Exclusions/   images flagged in a review. The next step leaves out the\n";
	rt = rt + "                  lists named \"Excluded\". 'Saturated images.csv' lists\n";
	rt = rt + "                  saturated images that were kept, and 'Excluded saturated\n";
	rt = rt + "                  images.csv' those that were left out. An image saturated in\n";
	rt = rt + "                  several channels is in the second list if any of them was\n";
	rt = rt + "                  excluded. 'Mismatched images.csv' is the same for images\n";
	rt = rt + "                  acquired differently from the representative image, and\n";
	rt = rt + "                  'Zero-clipped images.csv' for images with pixels at zero.\n";
	rt = rt + "    Diagnostics/  tables with a row for each image, or for each image and\n";
	rt = rt + "                  channel. Later steps read some of them, so keep this\n";
	rt = rt + "                  folder until the analysis is finished.\n";
	rt = rt + "    Records/      a short account of what each step did.\n";
	rt = rt + "    Measurement Settings/\n";
	rt = rt + "                  what each measurement was set to. _Measurement record.txt\n";
	rt = rt + "                  is built from these every time you measure, so deleting one\n";
	rt = rt + "                  removes that measurement from the record. When a\n";
	rt = rt + "                  measurement covers several regions, this is also where you\n";
	rt = rt + "                  find which region each Measurement number is.\n";
	rt = rt + "    Trail/        the settings each step was run with, which the next\n";
	rt = rt + "                  Segmentation record is built from. Delete it and that\n";
	rt = rt + "                  record is missing every step you do not run again.\n";
	rt = rt + "    Repeat analysis settings/\n";
	rt = rt + "                  the same settings in the form Repeat analysis reads, on the\n";
	rt = rt + "                  main menu, to run this analysis on another experiment.\n";
	rt = rt + "                  Nothing else uses them.\n";
	rt = rt + "FluoroMAP stage counts.txt holds how many images or selections each step\n";
	rt = rt + "produced, so that the next step can check it has them all.\n";
	rt = rt + "\n";
	rt = rt + "TABLES IN Diagnostics/\n";
	rt = rt + "    Conversion failures.csv          files that could not be opened\n";
	rt = rt + "    Dataset consistency.csv          images unlike the representative image\n";
	rt = rt + "    Saturation QC per image.csv      the highest value in each image, and how\n";
	rt = rt + "                                     many pixels are at it and at 0\n";
	rt = rt + "    Z stack slice selections.csv     the slices kept from each image, and how\n";
	rt = rt + "                                     the ones in focus were found\n";
	rt = rt + "    Skipped images - alignment.csv   images left out of a step, and why\n";
	rt = rt + "    Skipped images - preparation.csv\n";
	rt = rt + "    Skipped images - processing.csv\n";
	rt = rt + "    Splitting per image.csv          touching objects split in each image\n";
	rt = rt + "    Field background.csv             the background of each image and channel\n";
	rt = rt + "    Cell positions.csv               where each selection is in its image\n";
	rt = rt + "    Selection counts.csv             selections drawn on each image\n";
	rt = rt + "An experiment has only the tables its steps made. A value that could not be\n";
	rt = rt + "worked out is NA, never 0. A table with a heading and no rows means the step\n";
	rt = rt + "ran and found nothing.\n";
	rt = rt + "\n";
	rt = rt + "SELECTION FILE NAMES\n";
	rt = rt + "Each selection, whether a cell, a nucleus or something else you outlined, is\n";
	rt = rt + "saved as\n";
	rt = rt + "    Selection <n> <source image name>.zip\n";
	rt = rt + "in <condition>/Individual Selections/, one folder up. Time series are in\n";
	rt = rt + "Timecourse Selections/ and FRAP series in FRAP Series/. Selections that\n";
	rt = rt + "keep their z planes are saved again, with all of them, in 3D Selections/.\n";
	rt = rt + "Numbering starts at 1 for every image. If several planes were kept from one\n";
	rt = rt + "image, the name ends in the plane, so\n";
	rt = rt + "    Selection 3 Snap-28376_Slice2.zip\n";
	rt = rt + "came from plane 2 of image Snap-28376. The measurement programs read the\n";
	rt = rt + "condition, the image and the number from these names, so do not rename the\n";
	rt = rt + "files.\n";
	rt = rt + "\n";
	rt = rt + "Each ZIP holds one ImageJ TIFF, compressed without loss. ImageJ and Fiji open\n";
	rt = rt + "it directly (File > Open, or drag it in), with every channel and outline.\n";
	rt = rt + "\n";
	rt = rt + "Your settings are not in this folder. They are in FluoroMAP Config.txt in\n";
	rt = rt + "ImageJ's preferences folder. On Windows, that is the .imagej folder in your\n";
	rt = rt + "user folder.\n";
	if (File.exists(rp)) {
		wdrOld = File.openAsString(rp);
		if (wdrOld == rt) return;
	}
	File.saveString(rt, rp);
}

/////////////////////////// the processing record ///////////////////////////
/* WHAT GETS WRITTEN IS ONLY WHAT WAS ACTUALLY DONE TO THE CELLS.
 *
 * Changing a setting in Setup records nothing. It is recorded when a stage
 * APPLIES it to real data, by that stage, at the moment it finishes. So the
 * document can only ever describe work that exists, and a settings change that
 * was never acted on cannot appear in it.
 *
 * Each stage writes one trail file when it completes. The Segmentation record is
 * assembled from those files when segmentation ends, and the trail is pruned
 * back to the entries that were used.
 *
 * A PERSON READS IT, to see what was done and to do it again. So a stage's
 * body holds only what changed the selections - which images, which channels,
 * which pixel values, which pixels are each selection - each as "Label: value"
 * under the field's name on screen, two spaces in (a screen's fields four), and
 * a count only where it says what was left out or what a decision did. Nothing
 * the display sets, no rule the operator cannot set, no file named but a folder
 * selections are saved in. Lists are joined with " and " (AndList), never
 * semicolons.
 *
 * ---------------------------------------------------------------------------
 * THE TRACEBACK, WHICH IS THE WHOLE DIFFICULTY
 *
 * A stage can be re-run without the stages after it being re-run, so the newest
 * entry for a stage is not necessarily the one that produced the cells. The
 * canonical entry for each stage is the most recent one OLDER THAN THE STAGE
 * THAT CONSUMED IT - not older than the end of the run.
 *
 *   run 1, 2, 3      re-run 1        re-run 3
 *   T1  T2  T3           T4              T5
 *
 * Canonizing at T5: the newest 2 before T5 is T2; the newest 1 before **T2** is
 * T1. T4 is ignored, correctly - Image processing never ran after it, so no cell
 * on disk was made with those settings. Anchoring each link to its consumer
 * rather than to the end of the run is what produces that answer.
 */

/* A stage's entry in the trail.
 *
 * ordinal orders the document and drives the traceback; stageName titles the
 * section; body is the prose the stage wants to say about itself.
 *
 * The timestamp goes in the FILENAME as digits only. Windows will not accept a
 * colon in a filename, and the digit form sorts and compares as a number, which
 * is what the traceback needs.
 *
 * Software= is the FluoroMAP and Fiji this stage ran in (RecordSoftware), for
 * the record's citation line: each stage says its own, since they need not
 * all run in one. RecordStageSectionBy adds the software beyond FluoroMAP a
 * stage ran.
 *
 * settings is what a later analysis repeats this stage from (Repeat
 * analysis): key=value lines, each value exactly as the stage applied it - a
 * config key as the stage patches it, anything else under a prefix (Z.,
 * Align., Exclusion.). Written under a "Repeat settings" line between the
 * header and Body, so the record, built from Body, is untouched; "" writes
 * no section. CanonizeProcessingRecord gathers the kept entries' sections
 * into Segmentation settings.txt.
 */
function RecordStageSection(ordinal, stageName, body, settings) {
	RecordStageSectionBy(ordinal, stageName, body, settings, "");
}

/* RecordStageSection, with by: the software beyond FluoroMAP the stage ran,
 * and its version (Setup's channel alignment and drift correction name SHOC
 * image alignment), after FluoroMAP's on the Software= line, "; " between.
 * The citation line names each once. "" names none
 */
function RecordStageSectionBy(ordinal, stageName, body, settings, by) {
	EnsureDocFolder();
	rssStamp = TimeStamp();
	rssDigits = OnlyDigits(rssStamp);
	/* A stage between two others takes a half ordinal (Setup's drift step,
	 * 3.5, between the alignment's 3 and Image processing's 4), written with
	 * its one decimal; a whole one is written bare, as it always was
	 */
	rssOrd = d2s(ordinal, 0);
	if (ordinal != round(ordinal)) rssOrd = d2s(ordinal, 1);
	//Assigned first: a call may not lead a concatenation
	rssName = "" + rssOrd + " " + stageName + " " + rssDigits + " trail.txt";
	rssSoftware = RecordSoftware();
	if (by != "") rssSoftware = rssSoftware + "; " + by;
	rssOut = "Stage=" + stageName + "\n";
	rssOut = rssOut + "Ordinal=" + rssOrd + "\n";
	rssOut = rssOut + "When=" + rssStamp + "\n";
	rssOut = rssOut + "Software=" + rssSoftware + "\n";
	if (settings != "") {
		rssSet = settings;
		if (!endsWith(rssSet, "\n")) rssSet = rssSet + "\n";
		rssOut = rssOut + "Repeat settings\n" + rssSet;
	}
	rssOut = rssOut + "Body\n" + body;
	rssPath = DocFile(rssName);
	File.saveString(rssOut, rssPath);
}

/* Every non-empty line of text with prefix before it, for a stage's repeat
 * settings: "Dark." before each line of the dark reference's record, so no
 * key read from another file can take a config key's name.
 */
function PrefixLines(text, prefix) {
	plLines = split(text, "\n");
	plOut = "";
	for (pl = 0; pl < plLines.length; pl++) {
		plOne = replace(plLines[pl], "\r", "");
		if (plOne == "") continue;
		plOut = plOut + prefix + plOne + "\n";
	}
	return plOut;
}

/* FluoroMAP's version, which the record's citation line names (RecordSoftware).
 * Raise it with each release, in both blocks and in every copy verify.sh holds
 * to the segmentation block's.
 */
function FluoroMapVersion() {
	return "1.0";
}

/* The software this program runs in, as the record's citation line names it:
 * "FluoroMAP v1.0 in Fiji 2.18.1 (ImageJ 1.54p)".
 *
 * Fiji's own version is its app's (sc.fiji.app.FijiApp, through SciJava's
 * VersionUtils), found by Class.forName: the script's Packages path does not
 * reach it [TESTED, Fiji 2.18, -batch]. A snapshot build's commit
 * hash is cut off its end. The ImageJ is ImageJ 1's, the language every macro
 * runs in, which Fiji's updater can change while Fiji's version stays:
 * getVersion() answers "2.18.0/1.54p" in Fiji, the part after the slash. With
 * no Fiji found - plain ImageJ - the line names ImageJ alone.
 */
function RecordSoftware() {
	rswIj = getVersion();
	rswSlash = lastIndexOf(rswIj, "/");
	if (rswSlash >= 0) rswIj = substring(rswIj, rswSlash + 1);
	rswFiji = eval("script", "var v = ''; try { v = String(Packages.org.scijava.util.VersionUtils.getVersion(Packages.java.lang.Class.forName('sc.fiji.app.FijiApp'))); } catch (e) { v = ''; } v;");
	if (rswFiji == "null") rswFiji = "";
	if (matches(rswFiji, ".*-[0-9a-f]{40}")) {
		rswCut = lastIndexOf(rswFiji, "-");
		rswFiji = substring(rswFiji, 0, rswCut);
	}
	rswFm = FluoroMapVersion();
	rswOut = "FluoroMAP v" + rswFm + " in ImageJ " + rswIj;
	if (rswFiji != "") rswOut = "FluoroMAP v" + rswFm + " in Fiji " + rswFiji + " (ImageJ " + rswIj + ")";
	return rswOut;
}

/* caText, a record, with caSoftware in its citation line - the line under the
 * title, "Analyzed with " and every software the record's programs ran in,
 * joined as AndList joins them. Unchanged when the line names it already; a
 * record with no such line gets one under its title. For what runs after the
 * record is minted: Quality check.
 */
function CitationAdd(caText, caSoftware) {
	caMark = "\nAnalyzed with ";
	caAt = indexOf(caText, caMark);
	if (caAt < 0) {
		caEnd = indexOf(caText, "\n");
		if (caEnd < 0) return caText;
		caHead = substring(caText, 0, caEnd);
		caTail = substring(caText, caEnd);
		caOut = caHead + caMark + caSoftware + caTail;
		return caOut;
	}
	caFrom = caAt + lengthOf(caMark);
	caTo = indexOf(caText, "\n", caFrom);
	if (caTo < 0) caTo = lengthOf(caText);
	caList = substring(caText, caFrom, caTo);
	if (indexOf(caList, caSoftware) >= 0) return caText;
	caAnd = lastIndexOf(caList, " and ");
	if (caAnd >= 0) {
		caFirst = substring(caList, 0, caAnd);
		caLast = substring(caList, caAnd + 5);
		caList = caFirst + ", " + caLast;
	}
	caList = caList + " and " + caSoftware;
	caHead = substring(caText, 0, caFrom);
	caTail = substring(caText, caTo);
	caOut = caHead + caList + caTail;
	return caOut;
}

/* Data rows in one of the documentation CSVs, or 0 if it is not there.
 *
 * Header row excluded. A file holding only its header means the pass ran and
 * found nothing, which is a different statement from the file being absent - but
 * both are zero rows, and zero is what every caller wants.
 */
function DocCsvRows(fileName) {
	dcrPath = DocFile(fileName);
	if (!File.exists(dcrPath)) return 0;
	dcrLines = split(File.openAsString(dcrPath), "\n");
	dcrN = 0;
	for (dcr = 1; dcr < dcrLines.length; dcr++) {
		dcrOne = replace(dcrLines[dcr], "\r", "");
		if (dcrOne != "") dcrN++;
	}
	return dcrN;
}

/* A flag as a word, for the trail.
 *
 * The config holds 1 and 0, and a record line ending in a bare 1 is something a
 * reader has to decode. Only an exact 1 reads as yes, so a key left unset by an
 * isNaN fallback cannot silently print yes.
 */
function YesNo(v) {
	if (v == 1) return "Yes";
	return "No";
}

/* A "; "-joined list in words, "Channel 1, Channel 2 and Channel 3", for the
 * record, which a person reads and which takes no semicolons. A list of one
 * item, or none, comes back as it went in.
 */
function AndList(alText) {
	alParts = split(alText, ";");
	if (alParts.length < 2) return alText;
	alOut = "";
	for (al = 0; al < alParts.length; al++) {
		alOne = String.trim(alParts[al]);
		if (al > 0) {
			if (al == alParts.length - 1) alOut = alOut + " and ";
			else alOut = alOut + ", ";
		}
		alOut = alOut + alOne;
	}
	return alOut;
}

//A count in words for the record, "1 image" or "3 images"
function RecordCount(rcN, rcOne, rcMany) {
	rcOut = d2s(rcN, 0) + " " + rcMany;
	if (rcN == 1) rcOut = d2s(rcN, 0) + " " + rcOne;
	return rcOut;
}

//Digits only, so a timestamp can be a filename and a comparable number. The
//result is 14 characters - YYYYMMDDHHMMSS - which a double holds exactly.
function OnlyDigits(s) {
	odOut = "";
	for (od = 0; od < lengthOf(s); od++) {
		odCh = substring(s, od, od + 1);
		if (odCh >= "0") {
			if (odCh <= "9") odOut = odOut + odCh;
		}
	}
	return odOut;
}

/* Reads one field out of a trail file's header. Returns "" when absent, which
 * every caller treats as "ignore this file" rather than guessing.
 */
function TrailField(text, key) {
	tfLines = split(text, "\n");
	for (tf = 0; tf < tfLines.length; tf++) {
		tfLine = replace(tfLines[tf], "\r", "");
		if (startsWith(tfLine, key + "=")) return substring(tfLine, lengthOf(key) + 1);
	}
	return "";
}

//Everything after the "Body" line, which is the prose the stage wrote.
function TrailBody(text) {
	tbAt = indexOf(text, "\nBody\n");
	if (tbAt < 0) return "";
	return substring(text, tbAt + 6);
}

/* The lines between the "Repeat settings" line and the "Body" line, each
 * ending in "\n" - the stage's repeat settings (RecordStageSection) - or ""
 * for an entry without them.
 */
function TrailRepeatSettings(text) {
	trsAt = indexOf(text, "\nRepeat settings\n");
	if (trsAt < 0) return "";
	//Past "\nRepeat settings\n", 17 characters
	trsFrom = trsAt + 17;
	trsTo = indexOf(text, "\nBody\n", trsFrom - 1);
	if (trsTo < trsFrom) return "";
	return substring(text, trsFrom, trsTo + 1);
}

/* Assembles the Segmentation record and prunes the trail.
 *
 * Called when segmentation finishes - the moment Temp/ goes and the cells
 * become what the experiment consists of. That is the only point at which the
 * cell set changes, which is why it is the only point that mints a record.
 *
 * ⚠ THE TRAIL IS PRUNED, NEVER EMPTIED. The entries that were canonized stay,
 * because they are the seed for the NEXT traceback: re-run Cell separation alone
 * six months from now and the Setup and Image processing entries have to still
 * be there or the new document loses every stage that was not re-run.
 */
function CanonizeProcessingRecord(headerBody, footerBody) {
	EnsureDocFolder();

	//The trail, newest first is not wanted - collected as-is and chosen from.
	cprFiles = CleanFileList(DocTrail);
	if (cprFiles.length == 0) return;

	cprN = cprFiles.length;
	cprOrd = newArray(cprN);
	cprWhen = newArray(cprN);
	cprStage = newArray(cprN);
	cprKeep = newArray(cprN);
	for (cp = 0; cp < cprN; cp++) {
		cprOrd[cp] = -1;
		cprWhen[cp] = 0;
		cprStage[cp] = "";
		cprKeep[cp] = 0;
		if (endsWith(cprFiles[cp], "/")) continue;
		if (!endsWith(cprFiles[cp], " trail.txt")) continue;
		cprText = File.openAsString(DocTrail + cprFiles[cp]);
		cprS = TrailField(cprText, "Stage");
		cprO = TrailField(cprText, "Ordinal");
		cprW = TrailField(cprText, "When");
		if (cprS == "") continue;
		if (cprO == "") continue;
		if (cprW == "") continue;
		cprStage[cp] = cprS;
		//parseFloat: a half ordinal (3.5) is a level of its own, and a whole one reads as before
		cprOrd[cp] = parseFloat(cprO);
		//Digits only, so this compares as a plain number
		cprWD = OnlyDigits(cprW);
		cprWhen[cp] = parseFloat(cprWD);
	}

	/* The traceback. Walk the ordinals downwards from the highest one present,
	 * carrying a ceiling: each stage's canonical entry is its newest entry below
	 * the ceiling, and becomes the ceiling for the stage before it.
	 *
	 * The ceiling starts above everything, so the highest ordinal present - the
	 * stage that just finished - selects its own newest entry and anchors the
	 * chain.
	 */
	cprTop = -1;
	for (cp = 0; cp < cprN; cp++) {
		if (cprOrd[cp] > cprTop) cprTop = cprOrd[cp];
	}
	if (cprTop < 0) return;

	/* The ordinals present, each once, in order: the levels the traceback walks
	 * down and the document is assembled up. Not every integer to the top: a
	 * half ordinal sits between two whole ones.
	 */
	cprLevels = newArray(0);
	cprSeen = "|";
	for (cp = 0; cp < cprN; cp++) {
		if (isNaN(cprOrd[cp])) continue;
		if (cprOrd[cp] < 0) continue;
		cprKey = d2s(cprOrd[cp], 3);
		if (indexOf(cprSeen, "|" + cprKey + "|") >= 0) continue;
		cprSeen = cprSeen + cprKey + "|";
		cprV = cprOrd[cp];
		cprLevels = Array.concat(cprLevels, cprV);
	}
	Array.sort(cprLevels);

	//Above any 14-digit stamp, so the first stage examined is unconstrained
	cprCeil = 99999999999999;
	for (cprL = cprLevels.length - 1; cprL >= 0; cprL--) {
		cprLevel = cprLevels[cprL];
		cprBest = -1;
		cprBestWhen = -1;
		for (cp = 0; cp < cprN; cp++) {
			if (cprOrd[cp] != cprLevel) continue;
			if (cprWhen[cp] > cprCeil) continue;
			if (cprWhen[cp] <= cprBestWhen) continue;
			cprBest = cp;
			cprBestWhen = cprWhen[cp];
		}
		//A stage that never ran contributes nothing and does not move the
		//ceiling - the chain simply steps over it, which is what makes an
		//optional stage absent rather than blank.
		if (cprBest < 0) continue;
		cprKeep[cprBest] = 1;
		/* A half ordinal (Setup's drift step, 3.5) is a stage beside the one
		 * below it, both consumed by the stage above: the drift step measures
		 * the frames, not the alignment's shifts. So its entry does not move
		 * the ceiling, and the alignment's canonical entry is its newest before
		 * Image processing, whenever the drift was last measured or removed.
		 */
		if (cprLevel == round(cprLevel)) cprCeil = cprBestWhen;
	}

	/* Assemble in stage order. The document reads as the pipeline runs, which is
	 * the order the work happened in and the order a reader expects: the title,
	 * the citation line, the cell set's stamp, the experiment (headerBody), then
	 * each stage under its name and the time it finished, its settings two
	 * spaces in. A person reads it, so it says what was done and with what, and
	 * nothing else: no display setting, no rule the operator cannot set, no
	 * count that does not say what was left out.
	 *
	 * THE CITATION LINE names every software a kept entry ran in, in stage
	 * order, each once (its Software= field, RecordStageSection, "; " between
	 * two), so a Fiji updated part way through an experiment is named twice,
	 * not hidden. An
	 * entry an earlier version wrote names none; the stage canonizing always
	 * does, so the line is never empty.
	 *
	 * THE REPEAT SETTINGS are gathered from the same kept entries in the same
	 * order (TrailRepeatSettings), so Segmentation settings.txt describes
	 * exactly the cells this record does.
	 */
	cprSections = "";
	cprSoft = "";
	cprRepeat = "";
	cprBy = "";
	for (cprL = 0; cprL < cprLevels.length; cprL++) {
		cprLevel = cprLevels[cprL];
		for (cp = 0; cp < cprN; cp++) {
			if (cprKeep[cp] != 1) continue;
			if (cprOrd[cp] != cprLevel) continue;
			cprText = File.openAsString(DocTrail + cprFiles[cp]);
			cprWhenTxt = TrailField(cprText, "When");
			cprBody = TrailBody(cprText);
			cprSections = cprSections + "\n" + cprStage[cp] + " (" + TimeShown(cprWhenTxt) + ")\n";
			cprSections = cprSections + cprBody;
			cprSet = TrailRepeatSettings(cprText);
			cprRepeat = cprRepeat + cprSet;
			if (cprLevel == cprTop) cprBy = cprStage[cp];
			cprOne = TrailField(cprText, "Software");
			if (cprOne == "") continue;
			cprParts = split(cprOne, ";");
			for (cprQ = 0; cprQ < cprParts.length; cprQ++) {
				cprPart = String.trim(cprParts[cprQ]);
				if (cprPart == "") continue;
				if (indexOf("; " + cprSoft + "; ", "; " + cprPart + "; ") >= 0) continue;
				if (cprSoft != "") cprSoft = cprSoft + "; ";
				cprSoft = cprSoft + cprPart;
			}
		}
	}
	if (cprSoft == "") cprSoft = RecordSoftware();
	cprCite = AndList(cprSoft);
	//One stamp for the record and its repeat settings
	cprDone = TimeStamp();
	cprOut = "FluoroMAP Segmentation record\n";
	cprOut = cprOut + "Analyzed with " + cprCite + "\n";
	cprOut = cprOut + "Completed " + cprDone + "\n\n";
	cprOut = cprOut + headerBody;
	cprOut = cprOut + cprSections;
	cprOut = cprOut + footerBody;

	//The previous pair is retired before the new one lands, so exactly one
	//Segmentation record ever carries the plain name.
	RetireRecords();
	cprPath = ProcessingRecordPath();
	WaitUntilWritable(cprPath);
	File.saveString(cprOut, cprPath);
	WriteSegmentationSettings(cprDone, cprSoft, cprBy, cprRepeat);

	//Prune: everything that was not canonized goes, everything that was stays.
	for (cp = 0; cp < cprN; cp++) {
		if (cprKeep[cp] == 1) continue;
		if (cprOrd[cp] < 0) continue;
		cprGone = File.delete(DocTrail + cprFiles[cp]);
	}
}

/* Repeat analysis settings/Segmentation settings.txt, beside the record just
 * minted (CanonizeProcessingRecord): every setting the kept trail entries
 * applied, raw and in stage order, under a header. Written for a program, not
 * a person: a later analysis repeats this one from it (Repeat analysis), and a
 * stage that runs after the record adds its own line (RepeatSettingsPatch).
 *
 * Its plain name means what the record's does: the cells on disk are the
 * ones it describes. RetireRecords dates it with the record, so a cell set
 * part way through changing has none.
 *
 *   Format                 this file's layout, 1
 *   FluoroMAP              the version that wrote it (FluoroMapVersion)
 *   Software               every software a kept entry ran in, as the
 *                          record's citation line, "; "-joined
 *   Source                 the experiment folder's name
 *   SegmentedBy            the stage that made the cells: Segmentation, or
 *                          Draw ROIs, whose outlines cannot be repeated
 *   SegmentationCompleted  the record's Completed stamp
 * then each kept entry's repeat settings, a stage with none adding nothing.
 */
function WriteSegmentationSettings(wssDone, wssSoftware, wssBy, wssLines) {
	wssDir = DocPath + "Repeat analysis settings/";
	if (!File.exists(wssDir)) File.makeDirectory(wssDir);
	wssSource = FilePath;
	if (endsWith(wssSource, "/")) wssSource = substring(wssSource, 0, lengthOf(wssSource) - 1);
	wssSource = File.getName(wssSource);
	wssVersion = FluoroMapVersion();
	wssOut = "Format=1\n";
	wssOut = wssOut + "FluoroMAP=" + wssVersion + "\n";
	wssOut = wssOut + "Software=" + wssSoftware + "\n";
	wssOut = wssOut + "Source=" + wssSource + "\n";
	wssOut = wssOut + "SegmentedBy=" + wssBy + "\n";
	wssOut = wssOut + "SegmentationCompleted=" + wssDone + "\n";
	wssOut = wssOut + wssLines;
	wssPath = DocFile("Segmentation settings.txt");
	File.saveString(wssOut, wssPath);
}

/* Renames the current pair to carry the timestamp written inside the Processing
 * record, so the plain name is free for the new one, and moves it down from the
 * top of _FluoroMAP Results into the documentation folder, so that top holds
 * only the current pair. One rename per file: both folders are in _FluoroMAP
 * Results, on one volume.
 *
 * The two are retired TOGETHER and always. A measurement record describes cells
 * that a new Segmentation record is about to replace, so leaving it behind would
 * pair this run's measurements with the next run's cells - silently, since
 * nothing in the file would say so.
 *
 * The two repeat settings files go with them, under the same stamp, in their
 * own folder: a plain Segmentation settings.txt beside no record would offer a
 * later analysis the settings of cells that are changing.
 */
function RetireRecords() {
	rrCur = ProcessingRecordPath();
	rrMeas = MeasurementRecordPath();
	rrHave = File.exists(rrCur);
	//Measured while Segmentation was unfinished: a Measurement record alone, of selections that are changing
	if (!rrHave) {
		if (!File.exists(rrMeas)) return;
	}
	rrText = "";
	if (rrHave) rrText = File.openAsString(rrCur);
	rrStamp = "";
	rrLines = split(rrText, "\n");
	for (rr = 0; rr < rrLines.length; rr++) {
		rrLine = replace(rrLines[rr], "\r", "");
		if (startsWith(rrLine, "Completed ")) {
			rrStamp = substring(rrLine, 10);
			rr = rrLines.length;
		}
	}
	//A record with no readable header is still retired, under the time it is
	//being retired at - losing it would be worse than dating it approximately.
	if (rrStamp == "") rrStamp = TimeStamp();
	rrDigits = OnlyDigits(rrStamp);
	if (rrHave) {
		WaitUntilWritable(rrCur);
		rrOk = File.rename(rrCur, DocPath + "Segmentation record " + rrDigits + ".txt");
		if (!rrOk) print("Documentation: could not archive the previous Segmentation record");
	}

	rrRepeat = DocPath + "Repeat analysis settings/";
	rrSet = rrRepeat + "Segmentation settings.txt";
	if (File.exists(rrSet)) {
		rrOk = File.rename(rrSet, rrRepeat + "Segmentation settings " + rrDigits + ".txt");
		if (!rrOk) print("Documentation: could not archive the previous Segmentation settings");
	}
	rrSet = rrRepeat + "Measurement settings.txt";
	if (File.exists(rrSet)) {
		rrOk = File.rename(rrSet, rrRepeat + "Measurement settings " + rrDigits + ".txt");
		if (!rrOk) print("Documentation: could not archive the previous Measurement settings");
	}

	if (!File.exists(rrMeas)) return;
	WaitUntilWritable(rrMeas);
	rrOk = File.rename(rrMeas, DocPath + "Measurement record " + rrDigits + ".txt");
	if (!rrOk) print("Documentation: could not archive the previous Measurement record");
}

/* Quality check's line, appended to the record rather than assembled into it.
 *
 * QC runs AFTER the record is written - it is downstream of the stage that mints
 * it - so it has no trail entry and no place in the traceback. Appending is
 * correct rather than a workaround: canonized means deduplicated and canonical,
 * not immutable, and the header timestamp stays the cell set's identity because
 * that is the string the Measurement record quotes.
 *
 * Safe to call twice. QC can be re-run, so the previous line is cut first and the
 * new one replaces it - otherwise a second pass would leave two contradictory
 * counts in the document with nothing to say which was current.
 *
 * line is the section's body, its lines two spaces in; the heading, the name
 * and the time in brackets, is written here as CanonizeProcessingRecord writes
 * every stage's, and aqMark - the heading up to its time - finds it again.
 */
function AppendQualityCheckLine(line) {
	EnsureDocFolder();
	aqPath = ProcessingRecordPath();
	//No current record means the cell set is mid-change; QC cannot be describing
	//a canonical set, so there is nothing to append to.
	if (!File.exists(aqPath)) return;
	aqText = File.openAsString(aqPath);
	aqMark = "\nQuality check (";
	aqAt = indexOf(aqText, aqMark);
	if (aqAt >= 0) aqText = substring(aqText, 0, aqAt);
	//The software this check ran in, on the citation line if it is not there
	aqSoftware = RecordSoftware();
	aqText = CitationAdd(aqText, aqSoftware);
	aqStamp = TimeStamp();
	aqText = aqText + aqMark + aqStamp + ")\n" + line;
	WaitUntilWritable(aqPath);
	File.saveString(aqText, aqPath);
}

/* One key of the current Segmentation settings.txt set to value, for a stage
 * that runs after the record is minted (Quality check's QC.Order), as
 * AppendQualityCheckLine adds its section to the record: ConfigPatch's rules,
 * the key's line replaced or added at the end. No current file means the cell
 * set is mid-change, or was made before the file existed: nothing is written.
 */
function RepeatSettingsPatch(rspKey, rspValue) {
	EnsureDocFolder();
	rspPath = DocFile("Segmentation settings.txt");
	if (!File.exists(rspPath)) return;
	ConfigPatch(rspPath, rspKey + "=" + rspValue + "\n");
}

/* Retires the pair WITHOUT writing a new one, called when segmentation starts
 * doing real work again.
 *
 * This is what makes "_Segmentation record.txt exists" mean "the cells on disk are
 * fully described by it". From the moment the cell set starts changing until the
 * moment it is finished and canonized, there is no current record - and a
 * measurement run in that window can tell, by its absence, without knowing
 * anything about manifests or staging.
 */
function InvalidateProcessingRecord() {
	EnsureDocFolder();
	RetireRecords();
}

/////////////////////////// stage count handoff /////////////////////////////
/* Each stage records how many files it left on disk; the next stage compares that
 * against how many it actually found. Without this, a stage that silently
 * processed a subset - an emptied source folder, an exclusion applied upstream, a
 * run abandoned midway - reported a plausible smaller number and nothing
 * contradicted it. Stored as key=value so GetStoredParameter parses it unchanged.
 */
function ReadStageCount(key) {
	p = DocFile("FluoroMAP stage counts.txt");
	if (!File.exists(p)) return -1;
	clines = split(File.openAsString(p), "\n");
	raw = GetStoredParameter(clines, key);
	if (raw == "") return -1;
	n = parseInt(raw);
	if (isNaN(n)) return -1;
	return n;
}

//Line-preserving: replaces its own key and copies every other line through, so
//two stages writing different keys cannot clobber each other.
function WriteStageCount(key, value) {
	p = DocFile("FluoroMAP stage counts.txt");
	out = "";
	seen = false;
	if (File.exists(p)) {
		clines = split(File.openAsString(p), "\n");
		for (si = 0; si < clines.length; si++) {
			line = replace(clines[si], "\r", "");
			if (line == "") continue;
			if (startsWith(line, key + "=")) {
				line = key + "=" + d2s(value, 0);
				seen = true;
			}
			if (out != "") out = out + "\n";
			out = out + line;
		}
	}
	if (!seen) {
		if (out != "") out = out + "\n";
		out = out + key + "=" + d2s(value, 0);
	}
	File.saveString(out, p);
}

//Removes one key from the stage count file, leaving every other line untouched
function DeleteStageCount(key) {
	p = DocFile("FluoroMAP stage counts.txt");
	if (!File.exists(p)) return;
	clines = split(File.openAsString(p), "\n");
	out = "";
	for (si = 0; si < clines.length; si++) {
		line = replace(clines[si], "\r", "");
		if (line == "") continue;
		if (startsWith(line, key + "=")) continue;
		if (out != "") out = out + "\n";
		out = out + line;
	}
	File.saveString(out, p);
}

/* Writes this stage's count and deletes the count of every stage after it. The
 * pipeline is sequential, so re-running a stage invalidates everything
 * downstream: leaving those numbers would let a later macro compare itself
 * against a superseded figure and report a mismatch that describes nothing.
 *
 * Each stage clears only what follows it. A key not in the order list is
 * written without clearing anything.
 */
function RecordStageCount(key, value) {
	/* PreparedOutputs is first: Setup's one count, the images it prepared, which
	 * feed every stage after it, so preparing them again must invalidate the
	 * processed and cell counts.
	 *
	 * CellsKept is last, and is the quality check's. It is the count that survived
	 * the check rather than the count it was handed, so re-running cell separation
	 * clears it - which is correct, because the cells it described no longer exist.
	 * This list must agree with stageOrder in the main menu manifest: the launcher
	 * reads these keys to decide which steps show a completed mark, and a key that
	 * is in one list and not the other is written and never read, or read and
	 * never written.
	 */
	stgOrder = newArray("PreparedOutputs", "ProcessedOutputs", "CellsSaved", "CellsKept");
	stgAt = -1;
	for (sk = 0; sk < stgOrder.length; sk++) {
		if (stgOrder[sk] == key) stgAt = sk;
	}
	WriteStageCount(key, value);
	if (stgAt < 0) return;
	for (sk = stgAt + 1; sk < stgOrder.length; sk++) {
		DeleteStageCount(stgOrder[sk]);
	}
}

/* THE EXPERIMENT'S BRANCH: the Branch= stamp on Image processing's manifest,
 * the branch whose Image processing last started a run on the experiment, ""
 * when neither has. Kept with the experiment rather than in the config, which
 * the main menu replaces whenever the experiment is chosen again. Image
 * processing writes it as it builds its manifest, which is where a switch of
 * branch takes effect (SettleBranch, PrepareRun); the main menu reads the
 * same stamp (Branch()).
 */
function RecordedBranch() {
	rbPath = DocFile("Image processing manifest.csv");
	if (!File.exists(rbPath)) return "";
	rbLines = split(File.openAsString(rbPath), "\n");
	if (rbLines.length == 0) return "";
	//Commas both ends, so the field is found and ended the same way wherever it sits
	rbMeta = "," + replace(rbLines[0], "\r", "") + ",";
	rbAt = indexOf(rbMeta, ",Branch=");
	if (rbAt < 0) return "";
	rbMeta = substring(rbMeta, rbAt + 8);
	return substring(rbMeta, 0, indexOf(rbMeta, ","));
}

/* Refuses an experiment that no Image processing has run on, or that the other
 * branch's ran on last: macro 3 and the quality check read their own branch's
 * outputs alone. Called once the experiment folder is known and before any key
 * Image processing writes is read, since "the other branch" explains every one
 * of them missing, which would otherwise be reported one at a time as an
 * unrelated-looking parse failure.
 */
/* rqMine is the branch this program serves, or several joined by "|" (the
 * Thresholded and Cellpose branches share Segmentation and Quality check): it
 * goes on when the recorded branch is any one of them.
 */
function RequireBranch(rqMine) {
	rqWas = RecordedBranch();
	rqList = split(rqMine, "|");
	rqHere = "";
	for (rqK = 0; rqK < rqList.length; rqK++) {
		rqName = BranchName(rqList[rqK]);
		if (rqK > 0) rqHere = rqHere + " or ";
		rqHere = rqHere + rqName;
	}
	if (rqWas == "") exit("No Image processing has run on this experiment yet.\n \nRun the " + rqHere + " segmentation's Image processing first.");
	//Case-sensitive: == between strings ignores case
	rqSame = 0;
	for (rqK = 0; rqK < rqList.length; rqK++) {
		if (lengthOf(rqWas) == lengthOf(rqList[rqK])) {
			if (startsWith(rqWas, rqList[rqK])) rqSame = 1;
		}
	}
	rqThere = BranchName(rqWas);
	if (rqSame == 0) exit("This experiment was last processed by the " + rqThere + " segmentation.\n \nUse that branch, or run Image processing here to switch.");
}

/* A branch's name as the main menu's groups give it: Automated is Thresholded
 * segmentation, Manual Hand-drawn, Cellpose Cellpose (What FluoroMAP is, Naming)
 */
function BranchName(bnB) {
	if (lengthOf(bnB) == 6) {
		if (startsWith(bnB, "Manual")) return "Hand-drawn";
	}
	if (lengthOf(bnB) == 8) {
		if (startsWith(bnB, "Cellpose")) return "Cellpose";
	}
	return "Thresholded";
}

//Returns a line for the completion dialog, and logs a warning on mismatch.
//Returns "" when the previous stage left no count, so the check disables itself
//rather than reporting a false shortfall.
function StageCheck(prevKey, prevLabel, seen) {
	expected = ReadStageCount(prevKey);
	if (expected < 0) return "";
	if (expected == seen) return "\n \n" + prevLabel + ": " + d2s(expected, 0) + " recorded, " + d2s(seen, 0) + " found";
	/* No log copy. The returned string is shown in the completion dialog, so a print
	 * here would duplicate it - and the text then pointed the reader at the Log to
	 * find a line saying the same thing.
	 */
	return "\n \nWARNING: " + prevLabel + " recorded " + RecordCount(expected, "output", "outputs") + "\nbut this stage found " + d2s(seen, 0);
}

/* Is the stage that produced my input actually finished, and is it still current?
 *
 * Two different faults with two different answers, and conflating them would
 * send the operator looking in the wrong place:
 *
 *   INCOMPLETE   the stage stopped part way. The dataset is short, and every
 *                count from here down describes a fraction.
 *   SUPERSEDED   the stage finished, but something before it has run since, so
 *                its outputs were made from inputs that no longer exist.
 *
 * Told apart by the progress sidecar. ConsolidateManifest deletes it the moment
 * a stage completes, so its presence means "stopped part way" whatever the stage
 * counts say. The stage count then answers the second question: cleared, and
 * something upstream re-ran.
 *
 * ⚠ THIS IS WHY StageCheck WAS NOT INVERTED. Making a missing count mean
 * "abandoned" would fire on every experiment migrated from a layout that predates
 * stage counts, and on every legitimate downstream clear. The sidecar says
 * "abandoned" without guessing, so the two checks stay separate: this one runs at
 * startup and asks whether the input is sound, StageCheck runs at the end and
 * reconciles the numbers.
 *
 * Returns "" when there is nothing to say - including when the manifest is
 * absent, which means the stage never ran at all. That is not this function's
 * business: each program already fails with a message specific to a missing
 * input, and a second voice saying the same thing differently is worse than one.
 */
function SourceCompleteness(stageLabel, manifestName, progressName, countKey) {
	scMan = DocFile(manifestName);
	if (!File.exists(scMan)) return "";

	scRows = split(File.openAsString(scMan), "\n");
	//Row 0 is the metadata line and row 1 the header; the rest are entries.
	scTotal = scRows.length - 2;
	if (scTotal < 0) scTotal = 0;

	/* SETUP STARTED AGAIN AND NOT FINISHED (its owed marker, from its first step
	 * until its last has written every image). Its answers may replace the
	 * images this stage's outputs were made from, and Image processing refuses
	 * to run until it finishes. Said first, over a stage left part way: that
	 * stage's warning defaults to going on. Setup clears the counts only as it
	 * writes the images, so the count below cannot say so yet.
	 */
	scOwed = DocFile("Prepared images progress.txt");
	if (File.exists(scOwed)) {
		return "WARNING: Setup has run on this experiment again and not\n"
			+ "finished. " + stageLabel + "'s outputs were built from images\n"
			+ "it may replace.\n \n"
			+ "Finish Setup and re-run " + stageLabel + " before continuing,\n"
			+ "or the Segmentation record may describe images that no longer\n"
			+ "match the data.";
	}

	scProg = DocFile(progressName);
	if (File.exists(scProg)) {
		//Those an earlier finished run marked in the list, and those this one added, each once
		scDone = 0;
		scSeen = "\n";
		for (sc = 2; sc < scRows.length; sc++) {
			scOne = replace(scRows[sc], "\r", "");
			if (!endsWith(scOne, ",1")) continue;
			scSeen = scSeen + substring(scOne, 0, indexOf(scOne, ",")) + "\n";
			scDone++;
		}
		scLines = split(File.openAsString(scProg), "\n");
		for (sc = 0; sc < scLines.length; sc++) {
			scOne = replace(scLines[sc], "\r", "");
			if (scOne == "") continue;
			//"<index>,<path>", as the list's rows open
			if (indexOf(scOne, ",") > 0) scOne = substring(scOne, 0, indexOf(scOne, ","));
			if (indexOf(scSeen, "\n" + scOne + "\n") >= 0) continue;
			scSeen = scSeen + scOne + "\n";
			scDone++;
		}
		return stageLabel + " did not run to completion.\n"
			+ d2s(scDone, 0) + " of " + d2s(scTotal, 0) + " images were finished.";
	}

	scExpected = ReadStageCount(countKey);
	if (scExpected < 0) {
		//The prefix is read: ConfirmDespite makes Exit the default on it
		return "WARNING: " + stageLabel + " finished, but an earlier step has\n"
			+ "run since. Its results were made from images that have been\n"
			+ "replaced.\n \n"
			+ "Re-run " + stageLabel + " before continuing, or the Segmentation\n"
			+ "record will describe settings that no longer match the data.";
	}
	return "";
}

/* What the operator went on past, as the stage's lines in the record: the
 * warning's first paragraph, its advice left out, on one line opening WARNING:
 * whatever its own prefix, which is what a measurement looks for to say it
 * again (ProcessingRecordPartial).
 */
function PartialRecordLine(prlNote) {
	if (prlNote == "") return "";
	prlText = "" + prlNote;
	prlAt = indexOf(prlText, "\n \n");
	if (prlAt >= 0) prlText = substring(prlText, 0, prlAt);
	prlText = replace(prlText, "\n", " ");
	if (startsWith(prlText, "WARNING: ")) prlText = substring(prlText, 9);
	return "  WARNING: " + prlText + "\n";
}

/* The warning, and the operator's decision about it.
 *
 * A dialog with a way past it rather than a refusal. Getting half way through a
 * run and realising something is wrong is a legitimate thing to do, and a
 * pipeline that locks the operator out of their own data is worse than one that
 * tells them what they are about to do.
 *
 * CONTINUING IS THE DEFAULT for a stage left part way, and it is listed first,
 * with Exit last, where the settings screens put Save and exit. A stage is
 * usually left part way on purpose, so that warning is one to read and pass.
 * A SUPERSEDED stage, and a Setup run again and not finished, keep Exit as the
 * default: each warning says to re-run or finish first, and a default that
 * walked past the advice would contradict it. They are told apart from a stage
 * left part way by the WARNING: prefix SourceCompleteness gives them and never
 * it. Reword one, check the others.
 *
 * ⚠ PROCEEDING LEAVES A MARK. The returned string is written into the stage's
 * trail entry and survives into the Segmentation record, because a warning that
 * can be clicked away and forgotten makes the document unreliable AND silent
 * about being unreliable - which is worse than having no document.
 *
 * Returns "" to proceed cleanly, the warning text to proceed marked, and exits
 * if the operator cancels.
 */
function ConfirmDespite(warning) {
	if (warning == "") return "";
	//Bound once, and used in the list, the default and the test
	cdGo = "Continue anyway";
	cdStop = "Exit";
	cdDefault = cdGo;
	if (startsWith(warning, "WARNING:")) cdDefault = cdStop;
	Dialog.create("Check the previous stage");
	Dialog.addMessage(warning, 13, "black");
	Dialog.addMessage(" ");
	Dialog.addChoice("Proceed to:", newArray(cdGo, cdStop), cdDefault);
	Dialog.show();
	cdChoice = Dialog.getChoice();
	if (cdChoice == cdGo) return warning;
	exit();
}

function AppendExclusions(p) {
	if (!File.exists(p)) return;
	elines = split(File.openAsString(p), "\n\r");
	for (e = 1; e < elines.length; e++) {   //row 0 is the header
		c = indexOf(elines[e], ",");
		if (c < 0) {
			name = elines[e];
		} else {
			name = substring(elines[e], 0, c);
		}
		if (name != "") ExcludedNames = Array.concat(ExcludedNames, name);
	}
}

function IsExcluded(name) {
	for (e = 0; e < ExcludedNames.length; e++) {
		if (ExcludedNames[e] == name) return true;
	}
	return false;
}

function ResetManifest() {
	WaitUntilWritable(ManifestPath);
	if (File.exists(ManifestPath)) ok = File.delete(ManifestPath);
	if (File.exists(ProgressPath)) ok = File.delete(ProgressPath);
}

function TimeStamp() {
	getDateAndTime(yr, mo, dow, dy, hr, mi, sc, ms);
	return "" + yr + "-" + IJ.pad(mo + 1, 2) + "-" + IJ.pad(dy, 2) + " " + IJ.pad(hr, 2) + ":" + IJ.pad(mi, 2) + ":" + IJ.pad(sc, 2);
}

/* A TimeStamp as a person reads it, on the 12-hour clock: 2026-11-05 3:04:09 PM.
 * For words only a person reads. A stamp that code reads back stays as TimeStamp
 * wrote it, since its digits are what orders two of them. Anything that is not
 * a stamp comes back as it went in.
 */
function TimeShown(tsStamp) {
	if (!matches(tsStamp, "[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}(:[0-9]{2})?")) return tsStamp;
	tsHour = parseInt(substring(tsStamp, 11, 13));
	tsEnd = " AM";
	if (tsHour >= 12) tsEnd = " PM";
	if (tsHour > 12) tsHour = tsHour - 12;
	if (tsHour == 0) tsHour = 12;
	tsDate = substring(tsStamp, 0, 11);
	tsRest = substring(tsStamp, 13);
	return tsDate + d2s(tsHour, 0) + tsRest + tsEnd;
}

/* Jumps to the brightest z plane before the display range is set. Not autofocus -
 * the operator still pans to whatever plane they judge best. It exists so the
 * auto-stretch is computed from a plane that has signal in it: landing on slice 1
 * and stretching from there made every brighter plane above it look blown out for
 * the rest of the scroll.
 *
 * Brightness rather than sharpness on purpose - a mean is one pass over the
 * pixels, where a focus metric would cost a filter pass per slice per channel to
 * produce a number the operator immediately overrides. Channel means are summed,
 * so a bright channel carries more weight; acceptable, since the result only has
 * to beat slice 1.
 *
 * Batch state is saved and restored, not set: callers call it inside a batch
 * pass and outside one, and switching unconditionally would drop the caller out
 * of batch mode partway through.
 */
function SetSliceToBrightest() {
	getDimensions(sbW, sbH, sbC, sbZ, sbT);
	if (sbZ < 2) return;

	sbWasBatch = is("Batch Mode");
	if (!sbWasBatch) setBatchMode(true);

	sbBest = 1;
	sbBestSum = -1;
	for (sbZi = 1; sbZi <= sbZ; sbZi++) {
		sbSum = 0;
		//Frame 1 only: the brightest slice is looked for in the first frame.
		for (sbCi = 1; sbCi <= sbC; sbCi++) {
			Stack.setPosition(sbCi, sbZi, 1);
			getRawStatistics(sbN, sbMean);
			sbSum = sbSum + sbMean;
		}
		if (sbSum > sbBestSum) {
			sbBestSum = sbSum;
			sbBest = sbZi;
		}
	}
	Stack.setPosition(1, sbBest, 1);

	if (!sbWasBatch) setBatchMode("exit and display");
}

/* THE TOP EDGE OF EVERY PREVIEW (one height for all of
 * them). PlaceAppraisalImage and PlaceWideComparisonPair both start here, and
 * Image processing's debug step view does too. It is 12 px under the step
 * window Image processing puts at 2% of the screen height, so a window or
 * dialog in that top band does not sit on a picture: 200 px is that window's
 * height on both script engines, a fixed pixel figure because nothing
 * in it scales with the screen. Below the toolbar wherever the toolbar reaches
 * lower (MainWindowH, measured by RaiseMainWindow).
 */
function PreviewTop() {
	ptTop = round(screenHeight * 0.02) + 200 + 12;
	if (MainWindowH > 0) {
		if (MainWindowH + 8 > ptTop) ptTop = MainWindowH + 8;
	}
	return ptTop;
}

/* The standard operator layout. The image being judged goes top right, the dialog
 * asking about it goes left, and neither covers the other.
 *
 * fractions of screenWidth/screenHeight, never fixed pixels. This pipeline runs on
 * a laptop and on a rig monitor, and a geometry that fits one puts the dialog
 * off-screen on the other - where it is not merely misplaced but unreachable,
 * since a modal dialog cannot be dragged into view before it is answered.
 *
 * call these only on a visible window: setLocation on a hidden batch-mode image
 * has nothing to move, so the call belongs after setBatchMode("show"). Each
 * moves through PlaceImageAt, so a window PreviewPark built off the screens is
 * first seen here, at its final size and place.
 *
 * PlaceAppraisalImage acts on the current image, so callers select first - titles
 * are blanked for blinding in the quality check macro and are not unique there.
 */
function PlaceAppraisalImage() {
	/* The left column belongs to the operator dialog, which PlaceOperatorDialog
	 * docks at x = 0. A dialog is as wide as its longest row of text, in PIXELS,
	 * and that width does not scale with the screen - so the column reserved for
	 * it is a pixel figure and not a fraction of the width. A fractional edge
	 * would let a wide dialog, such as the local thresholding preview's,
	 * grow past it and land
	 * on top of the picture it is asking about.
	 *
	 * 860 is an estimate, not a measurement: nothing in this language reports a
	 * dialog's width. The widest row in that dialog is a 30-character label, an
	 * 8-character field and a 68-character hint, which comes out near 800 px. If
	 * a dialog ever overruns it again, this is the one number to change.
	 *
	 * The clamp is for a screen narrow enough that the reserved column would take
	 * half of it. There the overlap cannot be avoided, and an image squeezed to
	 * nothing is worse than an image partly covered.
	 */
	paiX = 860;
	if (paiX > screenWidth * 0.5) paiX = screenWidth * 0.5;
	paiW = screenWidth - paiX - 20;
	//From the shared top to the step view's bottom - see PreviewTop
	paiY = PreviewTop();
	paiH = screenHeight * 0.97 - paiY;
	PlaceImageAt(paiX, paiY, paiW, paiH, 0);
}

/* Looking at an image and working on one need different sizes.
 * PlaceAppraisalImage is for a judgement made at a glance; PlaceWorkImage is for
 * the screens where the operator works on the pixels - cutting touching cells
 * apart, tracing outlines by hand, scrolling a z stack for the plane to keep.
 * Those need the room, and a window sized for glancing makes accurate work harder
 * in a way that shows up in the data rather than as a complaint.
 *
 * it is also the largest a single image can be here. The wide comparison layout
 * buys width by giving the top band to the dialog, which costs height - and one
 * image is bound by height. A square field renders 994 px tall in this window
 * against 875 px full width, so full width only pays past roughly 1.9:1.
 *
 * 70% still leaves the dialog its left-hand column: an ImageJ dialog runs to
 * roughly 400 px, so on any screen this is used on the two do not meet.
 */
function PlaceWorkImage() {
	pwiW = screenWidth * 0.70;
	pwiH = screenHeight * 0.92;
	PlaceImageAt(screenWidth - pwiW - 12, 12, pwiW, pwiH, 0);
}

/* Two windows the operator compares against each other, across the whole screen,
 * with the dialog above them. Corrected against uncorrected, filtered against
 * unfiltered, side by side, because the comparison is the point.
 *
 * this is a pair of calls, not one. A caller using this must place its dialog with
 * PlaceTopOperatorDialog, in the band beside the toolbar, or the dialog lands on a
 * pane - where macOS may not raise it. This function alone would be an improvement
 * the operator cannot use.
 *
 * there is no narrow pair any more. PlaceComparisonPair reserved the left column
 * for a dialog; at 34% a pane holds a full field scaled down twice over, and
 * neither question these screens ask - individual objects in the setup finders, a
 * few pixels of misregistration in 1.3 - can be answered without zooming by hand.
 *
 * The top of the pair is PreviewTop, every preview's top: below the top band,
 * a fixed pixel height because the windows in it do not scale with the monitor,
 * and below the toolbar wherever the measured MainWindowH reaches lower.
 *
 * Addressed by title rather than ID, unlike most of this pipeline: these are
 * deliberate renames the caller controls, and isOpen guards each so a missing
 * window is a no-op rather than an abort partway through the pair.
 */
function PlaceWideComparisonPair(leftTitle, rightTitle) {
	//Clears the toolbar and the top band, where the dialog beside the pair goes
	//(PlaceTopOperatorDialog) - see PreviewTop. A dialog is not clipped to the
	//screen and cannot be dragged before it is answered, so a dialog taller than
	//the band costs an unusable screen, not an ugly one.
	pwcTop = PreviewTop();
	pwcW = screenWidth * 0.48;
	pwcH = screenHeight * 0.97 - pwcTop;
	pwcX = screenWidth - (2 * pwcW) - 12;
	if (isOpen(leftTitle)) {
		selectImage(leftTitle);
		PlaceImageAt(pwcX, pwcTop, pwcW, pwcH, 0);
	}
	if (isOpen(rightTitle)) {
		selectImage(rightTitle);
		PlaceImageAt(pwcX + pwcW, pwcTop, pwcW, pwcH, 0);
	}
}

/* A PREVIEW COMES ON SCREEN FINISHED (a preview that
 * flashes as it opens, resizes and moves is a leak). ImageJ puts an image's
 * window on screen as it builds it, at a zoom it picks from the screen and at
 * its cascade place, and a stack's window (StackWindow) shows itself even in
 * batch mode [read from the 1.54p bytecode: ImageWindow's constructor skips
 * show() in batch mode, StackWindow's always calls it]. A Place function after
 * that moved and zoomed a window the operator could already see.
 *
 * So a caller about to show an image calls this right before the call that
 * shows it. The next window ImageJ builds is then built off every screen
 * (ImageWindow.setNextLocation, read once and cleared by the constructor), and
 * the Place function that follows fits and sizes it there and moves it on in
 * one step (PlaceImageAt). The park point is kept in the Java property
 * fluoromap.preview.park: it is how PlaceImageAt knows a parked window.
 *
 * Nothing is parked where ImageJ builds no window: headless, or with no
 * ImageJ instance (a macro then keeps every image hidden [1.54p bytecode,
 * ImagePlus.show]), or for an image that already has one. The image then
 * shows as it always did.
 */
function PreviewPark() {
	if (nImages == 0) return;
	ppId = getImageID();
	ppJS = "(function() { try {"
		+ " if (Packages.java.awt.GraphicsEnvironment.isHeadless()) return '';"
		+ " if (Packages.ij.IJ.getInstance() == null) return '';"
		+ " var imp = Packages.ij.WindowManager.getImage(" + d2s(ppId, 0) + ");"
		+ " if (imp == null || imp.getWindow() != null) return '';"
		+ " var ds = Packages.java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getScreenDevices();"
		+ " var r = null;"
		+ " for (var i = 0; i < ds.length; i++) {"
		+ " var b = ds[i].getDefaultConfiguration().getBounds();"
		+ " r = (r == null) ? b : r.union(b); }"
		+ " if (r == null) return '';"
		+ " var x = (r.x + r.width + 400) | 0;"
		+ " var y = (r.y + r.height + 400) | 0;"
		+ " Packages.ij.gui.ImageWindow.setNextLocation(x, y);"
		+ " Packages.java.lang.System.setProperty('fluoromap.preview.park', x + ',' + y);"
		+ " return '' + x + ',' + y;"
		+ " } catch (e) { return ''; } })();";
	ppOut = eval("script", ppJS);
}

/* Every Place function's move: the setLocation it always made, except for a
 * window PreviewPark built off the screens. That one is fitted and sized where
 * it stands (setLocation with a size zooms the image to fit and shrinks the
 * window to it [1.54p bytecode, ImageWindow.setLocationAndSize]), then moved
 * onto the screen in one step, so it is first seen at its final size, zoom and
 * place. The same numbers reach the same setLocation either way, so the
 * layout is the one it always was. centre 1 centres the fitted window across
 * the width asked for (PlaceBelowTable).
 */
function PlaceImageAt(piaX, piaY, piaW, piaH, piaCentre) {
	piaPark = call("java.lang.System.getProperty", "fluoromap.preview.park", "");
	piaParked = 0;
	if (piaPark != "") {
		getLocationAndSize(piaNowX, piaNowY, piaNowW, piaNowH);
		piaAt = split(piaPark, ",");
		if (piaAt.length == 2) {
			if (piaNowX == parseInt(piaAt[0])) {
				if (piaNowY == parseInt(piaAt[1])) piaParked = 1;
			}
		}
	}
	if (piaParked == 0) {
		setLocation(piaX, piaY, piaW, piaH);
		if (piaCentre == 1) {
			getLocationAndSize(piaWinX, piaWinY, piaWinW, piaWinH);
			if (piaWinW < piaW) setLocation(piaX + round((piaW - piaWinW) / 2), piaY);
		}
		return;
	}
	//Fitted off the screens, at the size asked for
	setLocation(piaNowX, piaNowY, piaW, piaH);
	getLocationAndSize(piaWinX, piaWinY, piaWinW, piaWinH);
	piaToX = piaX;
	if (piaCentre == 1) {
		if (piaWinW < piaW) piaToX = piaX + round((piaW - piaWinW) / 2);
	}
	/* Then on, in one move. "| 0" makes the whole pixel setLocation's own int
	 * cast makes, so the place is the one the setLocation above would have
	 * given.
	 */
	piaId = getImageID();
	piaJS = "(function() { try {"
		+ " var imp = Packages.ij.WindowManager.getImage(" + d2s(piaId, 0) + ");"
		+ " if (imp != null && imp.getWindow() != null) imp.getWindow().setLocation(" + d2s(piaToX, 6) + " | 0, " + d2s(piaY, 6) + " | 0);"
		+ " Packages.ij.gui.ImageWindow.setNextLocation(null);"
		+ " } catch (e) { } return ''; })();";
	piaOut = eval("script", piaJS);
}

/* Every settings dialog, in one place: flush left, directly under the toolbar.
 * Called between Dialog.create and Dialog.show(). Dialog state is process-global
 * in this language, so setting it from inside a function reaches the dialog
 * under construction. For a prompt of a few rows only: a tall one placed here
 * runs off the bottom of the screen (the segmentation block's
 * PlaceTallOperatorDialog is for those).
 *
 * THE SAME SLOT AS THE LOG, DELIBERATELY. A settings dialog and the Log never
 * stand at once - the Log is the readout of a run, the dialog is what
 * configures one - so one region of the screen carries everything FluoroMAP
 * asks or reports, and the operator's eye has a single destination. The images
 * are anchored to the right and stay clear of the left column.
 *
 * Toolbar-relative rather than a fraction, for the reason PlaceLogWindow gives:
 * the toolbar is a fixed pixel height that does not scale, so no fraction
 * expresses "just below it". The 0.12 fallback covers a macro that reaches a
 * dialog without having called RaiseMainWindow, where MainWindowH is still 0
 * and the fraction is the best guess available.
 *
 * x is 0 and not a fraction: "the left edge" is the same position on every
 * monitor.
 */
function PlaceOperatorDialog() {
	podY = screenHeight * 0.12;
	if (MainWindowH > 0) podY = MainWindowH + 8;
	Dialog.setLocation(0, podY);
}

/* the Y position is the top edge, and a dialog is not clipped to the screen.
 *
 * The configuration dialogs grow a row per channel, so their height is a property
 * of the dataset rather than of the code. At the standard 30% they ran off the
 * bottom on a real experiment and took the Proceed-to choice with them - and a
 * modal dialog cannot be scrolled or dragged up before it is answered, so the run
 * was simply stuck. Anchored near the top instead, which costs nothing.
 */
function PlaceTallOperatorDialog() {
	Dialog.setLocation(screenWidth * 0.06, screenHeight * 0.04);
}

/* Pins the ImageJ main window top-left and raises it. It carries the progress
 * bar, the only feedback during a long unattended pass, and unplaced it drifted
 * and then hid behind the images every stage opens - so a working run looked hung.
 *
 * called at the start of each operation, never per image: a raise steals focus.
 *
 * NO EVAL UNLESS THE TOOLBAR HAS MOVED. Its position and
 * size are read with call(), which returns the frame's own text - AWT's
 * "ij.ImageJ[frame0,x,y,WxH,..." - in microseconds, where an eval costs 40 to
 * 440 ms depending on the machine [rulebook, Performance]. The move still takes an
 * eval, which names the toolbar: setLocation(x, y) moves whichever window is
 * active [rulebook, Window management]. It runs only when the toolbar is not
 * already at 0,0, which after a session's first operation it is.
 *
 * The raise is selectWindow("ImageJ"). IJ.selectWindow tests for that title
 * first and calls ImageJ.toFront, the call an eval makes [TESTED on
 * Windows, an operator watching]. It is a string test in
 * Java, not a menu-table lookup, so it does not share the failure described
 * below; on macOS it is the same Java call, not yet watched there.
 *
 * Headless, call() gets null for the window, which reaches the macro as the
 * number 0 [rulebook], so the bounds do not parse and this returns at once:
 * nothing raised, moved or placed, and MainWindowW and MainWindowH left at 0.
 * Every reader of those two falls back to a screen fraction on 0.
 */
function RaiseMainWindow() {
	/* Never add run("Main Window [enter]") here. It is not a
	 * valid command on macOS [TESTED on the platform] and aborts
	 * every macro at startup with "Unrecognized command". run() resolves its argument
	 * against a command table built from the menus as actually assembled, which is
	 * platform-conditional - so any run() naming a Window-menu item is suspect until
	 * tested on both. For a pure-IJM existence check, List.setCommands() then
	 * List.get(name) returns "" for an absent name.
	 */
	MainWindowW = 0;
	MainWindowH = 0;
	//"" + first: a null from call() is the number 0, and indexOf on a number aborts
	rmwRaw = "" + call("ij.IJ.getInstance");
	rmwBounds = FrameBounds(rmwRaw);
	if (rmwBounds == "") return;
	rmwParts = split(rmwBounds, ",x");
	rmwAt = rmwParts[0] + "," + rmwParts[1];
	if (rmwAt != "0,0") rmwOut = eval("script", "IJ.getInstance().setLocation(0, 0); '';");
	selectWindow("ImageJ");
	/* The width is measured, not assumed: the main window is the one thing on screen
	 * that does not scale with the monitor, its width being a fixed pixel count set by
	 * the toolbar, so no screen fraction can express "beside it". parseInt of an
	 * empty string gives NaN, which is read as "not measured".
	 */
	MainWindowW = parseInt(rmwParts[2]);
	MainWindowH = parseInt(rmwParts[3]);
	if (isNaN(MainWindowW)) MainWindowW = 0;
	if (isNaN(MainWindowH)) MainWindowH = 0;

	/* The Log is placed here, not at its own call sites, because its position is
	 * defined relative to the toolbar - it can only be placed once the toolbar has
	 * been pinned and measured. Co-locating them makes that ordering structural.
	 */
	PlaceLogWindow();
}

/* Puts the log beneath the toolbar, small. Left alone it opens where a Log last
 * closed, at that size, or 400x250 centred if none has [rulebook, Window
 * management], so it can bury the images the operator is meant to be judging.
 *
 * one placement holds: the geometry survives a print(), and survives close("Log")
 * and recreation by the next print [TESTED]. That is what makes this a few lines
 * rather than a call threaded through every logging site.
 *
 * NO EVAL WHEN THE LOG IS ALREADY IN PLACE. Its bounds
 * are read with call() and compared with what the last placement GOT, not with
 * what it asked for: the platform can adjust a request. Asked for a Log 0 px wide
 * (the toolbar was hidden), Windows made it 136, and a comparison with the
 * request placed it again on every pass. The request and the result are kept in
 * a Java system property, fluoromap.log.placed, for the rest of the session, so
 * the skip holds across macros: the Log is placed once a session, and again only
 * when someone moves it or the target changes.
 *
 * eval for the placement itself, which names the Log and sets its size too: a
 * macro's setLocation cannot size a text window [rulebook, Window management]. A
 * no-op until something has printed: isOpen
 * first, because call() on a missing Log returns null, which reaches the macro as
 * the number 0 [rulebook].
 *
 * kept clear of the images, which are all anchored to the right edge: capped at
 * 28% so it stays in the left column. The Log is not raised above an image
 * [OBSERVED], so overlapping it would mean hiding it for good.
 */
function PlaceLogWindow() {
	if (!isOpen("Log")) return;
	//The measured toolbar is preferred over the fractions, for the same reason as
	//PlaceTopOperatorDialog: the toolbar does not scale with the screen, so a
	//fraction cannot express "just below it".
	plwY = screenHeight * 0.12;
	if (MainWindowH > 0) plwY = MainWindowH + 8;
	plwW = screenWidth * 0.28;
	if (MainWindowW > 0) {
		plwW = MainWindowW;
		if (plwW > screenWidth * 0.28) plwW = screenWidth * 0.28;
	}
	plwH = screenHeight * 0.18;
	/* d2s to whole numbers before they reach JavaScript: setLocation and setSize are
	 * Java methods taking ints, and IJM arithmetic produces doubles. The same
	 * strings make the target, so it compares with what call() reads back.
	 */
	plwWant = "0," + d2s(plwY, 0) + "," + d2s(plwW, 0) + "x" + d2s(plwH, 0);
	plwRaw = "" + call("ij.WindowManager.getFrame", "Log");
	plwNow = FrameBounds(plwRaw);
	if (plwNow == plwWant) return;
	plwKept = call("java.lang.System.getProperty", "fluoromap.log.placed", "");
	if (plwKept == plwWant + "|" + plwNow) return;
	plwJS = "var f = WindowManager.getFrame('Log');"
		+ " if (f != null) { f.setLocation(0, " + d2s(plwY, 0) + ");"
		+ " f.setSize(" + d2s(plwW, 0) + ", " + d2s(plwH, 0) + "); } '';";
	plwOut = eval("script", plwJS);
	plwRaw = "" + call("ij.WindowManager.getFrame", "Log");
	plwNow = FrameBounds(plwRaw);
	//Assigned: a bare call() prints its result [rulebook, The parser]
	plwOld = call("java.lang.System.setProperty", "fluoromap.log.placed", plwWant + "|" + plwNow);
}

/* "x,y,WxH" of a window, from the text call() returns for it - AWT's own
 * description, "ij.ImageJ[frame0,0,0,715x116,layout=...". After the bracket the
 * fields are name, x, y and size; neither ij.ImageJ nor ij.text.TextWindow
 * overrides it [TESTED]. "" for anything else,
 * which includes "0", what a null from call() becomes [rulebook].
 */
function FrameBounds(raw) {
	fbOpen = indexOf(raw, "[");
	if (fbOpen < 0) return "";
	fbParts = split(substring(raw, fbOpen + 1), ",");
	if (fbParts.length < 4) return "";
	if (indexOf(fbParts[3], "x") < 1) return "";
	fbOut = fbParts[1] + "," + fbParts[2] + "," + fbParts[3];
	return fbOut;
}

/* ON macOS a dialog does not reliably come to the front over an image window.
 *
 * Most of this pipeline is unaffected, because the standard layout keeps image and
 * dialog in separate columns. This places a dialog in the band at the very top
 * instead, beside the toolbar. Kept separate from PlaceTallOperatorDialog so that
 * adjusting the tall configuration dialogs cannot silently move this one.
 *
 * placed beside the toolbar, measured rather than guessed, and this is the only
 * placement in the pipeline where a screen fraction is the wrong unit: the
 * toolbar's width is a fixed pixel count, so "half the screen" clears it on a wide
 * monitor and lands underneath it on a narrow one. The fraction survives only as a
 * fallback, clamped so a wide toolbar on a narrow screen cannot push the dialog
 * off the right-hand edge - off-screen is worse than overlapping.
 */
function PlaceTopOperatorDialog() {
	ptdX = screenWidth * 0.50;
	if (MainWindowW > 0) ptdX = MainWindowW + 20;
	if (ptdX > screenWidth * 0.70) ptdX = screenWidth * 0.70;
	Dialog.setLocation(ptdX, screenHeight * 0.02);
}

/* Shared appraisal display, applied everywhere an operator is asked to look at an
 * image and judge it, so the same decision means the same thing in every macro.
 *
 * brightness and contrast only. Each channel keeps its own colors - those come
 * from the acquisition metadata or Setup's channel table and are the operator's
 * reference for which channel is which - and gains the display gamma
 * autoBrightnessContrastFor puts in the LUT's curve.
 *
 * Display only in the stronger sense too: the range and the LUT's curve change,
 * not the pixel values, so nothing here changes what is measured or thresholded.
 * An image shown here and then SAVED takes autoBrightnessStraighten first, so
 * the file stays linear.
 *
 * The channel count is read from the image rather than from ChannelsDetected, so
 * this works in macros that do not read the channel config at all. Callers select
 * the image first: titles are blanked for blinding in the quality check macro.
 */
function StyleForAppraisal() {
	/* No outline here. autoBrightnessContrastFor reads an area selection as one,
	 * so a selection left on the image would set every channel's ceiling.
	 */
	run("Select None");
	StyleForAppraisalInOutline();
}

/* StyleForAppraisal with each channel's ceiling taken inside an outline, so a
 * bright cell beside the one being judged clips to white instead of leaving it
 * black. The caller makes the outline the image's selection first: a saved
 * cell's overlay entry 0, or the cell mask's foreground. A selection survives
 * Stack.setChannel [rulebook, Measurement], so one serves every channel. With no
 * area selection it is StyleForAppraisal exactly. Leaves no selection, as
 * StyleForAppraisal always has: Duplicate would crop to one.
 */
function StyleForAppraisalInOutline() {
	getDimensions(sfaW, sfaH, sfaC, sfaZ, sfaT);

	/* setDisplayMode throws on a single-image window, and Stack.setChannel
	 * clamps. A plain hyperstack with channels has no display mode either, and
	 * one display range and one LUT for all of them [rulebook, Stacks and
	 * hyperstacks]: it is styled on channel 1 and left there. A raw file is
	 * made a composite as it opens (OpenSource), so only an image a caller
	 * built arrives plain.
	 */
	sfaPlain = 0;
	if (sfaC < 2) sfaPlain = 1;
	if (!is("composite")) sfaPlain = 1;
	if (sfaPlain == 1) {
		if (sfaC > 1) Stack.setChannel(1);
		resetMinAndMax();
		autoBrightnessContrastFor(ChannelIsBrightfield(PlaneChannel(1)));
		run("Select None");
		return;
	}

	//Each channel is stretched on its own, so a dim channel is not left
	//invisible by a bright one sharing the display range
	for (sfaI = 0; sfaI < sfaC; sfaI++) {
		Stack.setChannel(sfaI + 1);
		resetMinAndMax();
		autoBrightnessContrastFor(ChannelIsBrightfield(PlaneChannel(sfaI + 1)));
	}
	Property.set("CompositeProjection", "Sum");
	Stack.setDisplayMode("composite");
	run("Select None");
}

/* The config channel the current plane holds: N from its "ChannelN" label, or
 * the slot it sits in when it carries no such label - a raw import, where slot
 * c IS channel c (see EnsureChannelLabels).
 */
function PlaneChannel(slot) {
	pcLab = getMetadata("Label");
	if (!startsWith(pcLab, "Channel")) return slot;
	pcN = parseInt(substring(pcLab, 7));
	if (isNaN(pcN)) return slot;
	return pcN;
}

/* 1 when config channel c is brightfield, from BrightfieldChannels: the
 * channel numbers Setup's channel table marked, written ",2,4," so a lookup
 * cannot match 2 inside 12. A macro that never sets it treats every channel
 * as fluorescence, which is what this block did before the table existed.
 */
function ChannelIsBrightfield(c) {
	if (indexOf(BrightfieldChannels, "," + d2s(c, 0) + ",") >= 0) return 1;
	return 0;
}

/* BrightfieldChannels from config lines, which every macro already has in hand
 * when it reads its settings: the channels whose Channel type answer in
 * Setup's table is Brightfield (ChannelContent<n>, a token, never the label).
 * Assign the result; the block does not read the config itself.
 */
function BrightfieldChannelsFrom(lines, nDeclared) {
	bcfOut = ",";
	for (bcfI = 1; bcfI <= nDeclared; bcfI++) {
		//Assigned first: a string a user function returns cannot be compared
		//where it stands - "Numeric return value expected" [TESTED]
		bcfV = GetStoredParameter(lines, "ChannelContent" + bcfI);
		if (bcfV == "Brightfield") bcfOut = bcfOut + bcfI + ",";
	}
	if (bcfOut == ",") return "";
	return bcfOut;
}

/* The pipeline's auto-brightness. The FLOOR is the end of the background peak,
 * the CEILING is the 99.5th percentile of the pixels above that floor, and a
 * judging screen shows the range through a display gamma of 0.5.
 *
 * Three entry points, by what the picture is for:
 *   autoBrightnessContrast()         a judging screen (fluorescence)
 *   autoBrightnessContrastFor(bf)    a judging screen; bf = 1 for brightfield
 *   autoBrightnessLinearFor(bf)      anything SAVED, or a figure: the same
 *                                    range, through a straight colour ramp
 *
 * This is not what run("Enhance Contrast", "saturated=X") does. That takes the
 * range from fixed histogram percentiles of the whole frame, which collapses on
 * any image dominated by one huge peak - a large dark background, or a clipped
 * highlight - leaving the signal the operator is meant to judge invisible while
 * the image still renders.
 *
 * ⚠ THE FLOOR IS THE END OF THE BACKGROUND PEAK, NOT THE INWARD WALK.
 *
 * B&C Auto's walk in from the DARK end lands BELOW the background, because the
 * suppression step has just deleted the peak it would have stopped at. The
 * background is then stretched across the display instead of being clipped to
 * black: measured at 99.92% to 100% of every frame rendering above the floor,
 * on 129 channels over two microscopes, whatever the frame held. On a field with
 * real signal that is merely unflattering. On a no-signal control it is a lie -
 * the noise fills the greyscale, an empty field renders bright and structured,
 * and nothing anywhere reports it.
 *
 * So the floor comes from where the background peak ENDS: take the mode of a
 * value-indexed histogram, then walk up until the count has fallen below 5% of
 * the modal count and stayed there for three consecutive values. An empty frame
 * has nothing above that and renders dark; a real one keeps everything above its
 * own background, and gains contrast because the background stops being a lifted
 * grey wash.
 *
 * Three consecutive values, not one: counts out in the tail are small and jumpy,
 * and a single low bin by chance ends the walk inside the peak.
 *
 * NOTHING HERE ASSUMES THE BACKGROUND'S WIDTH OR SHAPE, which is what makes it
 * survive a change of instrument. Every noise-width-scaled rule tested needed a
 * different constant per microscope and none transferred; this held anywhere
 * from 1% to 20% on both a widefield camera and a confocal, so 5% is not a
 * delicate choice. See the rulebook under *Bit depth, histograms
 * and intensity scaling*.
 *
 * ⚠ THE WALK ALSO ENDS WHERE THE PEAK LEVELS OFF, whichever comes first.
 * The 5% rule takes the background peak to be far
 * taller than anything the signal puts on one value. A confluent field breaks
 * that: little of it is background, so the peak is short (a modal count of 385
 * at 16 bit), 5% of it is under the stain's own count per value (30 to 40), and
 * the walk ran on through the cells to the 71st percentile. The cytoplasm
 * rendered black and only the nuclei showed. So the walk also stops where the
 * descent off the peak stops falling: the mean count over a window as wide as
 * the peak's own bright-side half-width, compared with the same window one
 * half-width further up. A control's tail keeps falling until the 5% point, so
 * a control is unchanged. The scale is the peak's own, so this assumes no width
 * either. It also stops in a dip between the background and a second, dim
 * population, which then shows as a haze, as on a lysosomal channel over
 * confluent cells.
 *
 * ⚠ THE BACKGROUND IS THE DIMMEST PEAK, NOT THE TALLEST. Both rules above
 * walk up from the mode, so they take the commonest
 * value to be background. Where cells cover nearly the whole frame it is not:
 * on 4 of 25 BBBC020 macrophage fields the cells' own peak is the tallest, the
 * empty background between them a shorter peak at the dark end, and the walk
 * ran off the cells to their 97th-98th percentile (179 of 255 on jw-2h 1, 1.7%
 * of the frame above it), so only filopodia showed. So the histogram is also
 * read below the mode. The mode's dark half-width d runs down to the first
 * value under half the modal count. One peak has fallen to about a fifth of
 * its height 1.5 d below its mode, so a value that far down or further that
 * still holds half the modal count is a population of its own, dimmer than the
 * mode. Then the floor is the valley between the two, the value with the
 * fewest pixels from the tallest such value up to the mode (9 to 15 on those
 * fields, about 90% of the frame above it). Nothing else moved; the nearest
 * miss, a Hyper7 field whose background has two levels, holds half the modal
 * count only 1.2 d down. A frame whose background has two levels further apart
 * than that would take the valley between them, and show the brighter level.
 * It is read only where the mode holds 1000 pixels or more. On fewer, one
 * value's count is noisy enough to fake both the dip and the dimmer peak: pure
 * noise frames at 16 bit fired with modal counts up to 480 and lit up to 88% of
 * the frame. Every field channel measured had a modal count of 6500 or more.
 *
 * ⚠ THE TOP VALUE IS LEFT OUT OF THE MODE AND OF THE CEILING, AND 0 OUT OF A
 * WHOLE FRAME'S MODE. Saturated pixels all land on one value while a real
 * background spreads over hundreds, so the mode becomes the clip level at only
 * a few percent saturation - and then the walk has nowhere to go, the floor
 * lands at the ceiling, and a blown-out channel renders BLACK. Seen on 7 of 60
 * real confocal channels, at 1.74% to 4.59% saturated. Excluding it costs
 * nothing on a clean frame: it removes one value from a search over thousands,
 * and re-measuring 23 fields with it changed no number at all. The ceiling's
 * percentile is of the pixels between the floor and that top value, so a
 * saturated pile (2.4% of a frame) cannot hold the ceiling at saturation; the
 * pile renders white either way. A zero strip (the offset step's edge) is not
 * background, and is left out of a whole frame's mode the same way. An
 * outline's copy keeps its zeros (below).
 *
 * ⚠ THE CEILING IS READ FROM THE SIGNAL, NOT FROM THE FRAME. B&C Auto's
 * ceiling is the top of the first of 256 bins, walking
 * down, that holds more than nPixels/5000. That count is a share of the WHOLE
 * frame, so where it lands depends on how much background surrounds the signal:
 * at 23% to 100% of the signal's own span on 120 field and 147 cell channels. A
 * bright structure spread thin over many bins never fills one, and blew out (59
 * of 120 fields over 5% of their signal white); a few saturated pixels piled in
 * the top bin put the ceiling at saturation, and the rest went dark. Now the
 * ceiling is the 99.5th percentile of the pixels above the floor, counted
 * exactly on the value-indexed histogram the knee reads: half a percent of the
 * signal renders white, whatever the frame around it.
 *
 * ⚠ A JUDGING SCREEN SHOWS THE RANGE THROUGH GAMMA 0.5. The percentile alone
 * traded blow-out for darkness: 83 of 120 fields put their median signal pixel
 * under 10% of the display, because fluorescence spans more brightness than a
 * straight 256-step mapping can show. Under gamma 0.5, 4 of 120 fields and 5 of
 * 147 cells failed either way, and no-signal controls stayed black, because the
 * knee floor still decides what is background. The gamma is a curve in the
 * channel's own LUT (autoBrightnessCurve), so the channel keeps its colours and
 * no pixel changes. A conversion to 8-bit or RGB carries the curve, so a
 * picture baked for a screen is baked with it - and so would a saved one be:
 * whatever is written to disk or made into a figure calls autoBrightnessLinearFor
 * (gamma on every judging screen, saved files linear).
 *
 * Value-indexed histograms exist at 8, 16 and 24 bit only [rulebook]. At 32 bit the
 * floor and the ceiling fall back to B&C Auto's, which is what this function
 * always used.
 *
 * ⚠ AN AREA SELECTION IS AN OUTLINE, AND THE RANGE IS SET AS IF EVERYTHING
 * OUTSIDE IT WERE BLACK.
 *
 * A bright cell beside the one outlined set the range for both, and the
 * outlined cell rendered black. The rule: clear outside the
 * outline, set the brightness on that, and show the whole image at it. So on a
 * hidden copy of the current plane the outside is set to 0, the stretch below
 * runs on the whole copy, and the range it chose goes onto the image. Nothing
 * outside the outline can then raise the ceiling, and the cleared pixels pile
 * on 0, where the dominant-bin step deletes them and the knee stops just above
 * them, so the floor is the outlined cell's own. That is why the copy keeps its
 * zeros in the mode, where a whole frame leaves them out: inside an outline
 * there is no background peak to walk off, and a mode taken among the cell's
 * own pixels would put the floor through the cell. The ceiling counts only the
 * pixels above that floor, so the zeros do not enter it either.
 *
 * The first attempt took only the ceiling from inside and kept the whole
 * frame's floor. That floor sat above the cell's median on 13 of 36 channels
 * (15 saved cells and a puncta field), so the cell rendered black; this shows
 * 12 of them.
 *
 * Set to 0 with Make Inverse, not Clear Outside, which fills with the global
 * background color and would make this depend on, or change, a setting other
 * macros read [rulebook, Selections]. An outline covering the whole frame has no
 * inverse, and then nothing is cleared. Any other selection - a line, a point -
 * is not an outline: it is ignored and put back. Batch mode is entered for the
 * copy and left as found. The outline crosses with Roi.copy and Roi.paste
 * [rulebook, Selections], so whatever a caller had on that clipboard is replaced.
 *
 * Display only: no pixel value is altered, so nothing measured, thresholded or
 * saved moves. The exception is an RGB, where setMinAndMax rewrites the pixels
 * and no curve is possible (it has no LUT): keep a picture live, 8- or 16-bit,
 * until it is shown, and bake it last.
 *
 * ⚠ NOT FOR BRIGHTFIELD. Transmitted light puts the background mid-range with
 * the cells on both sides of it, so the knee lands above nearly everything:
 * 0.9 to 1.8% of a brightfield frame stayed above black, at every brightness
 * step. autoBrightnessContrastFor(1) leaves the knee, the percentile ceiling
 * and the curve out, which is B&C Auto exactly, and leaves the LUT as it is.
 * Which channels are brightfield is an answer from Setup, never read off the
 * histogram: a brightfield frame and a no-signal control are both one peak,
 * and a guess that took a control for brightfield would light it up.
 */
function autoBrightnessContrast() {
	autoBrightnessContrastFor(0);
}

function autoBrightnessContrastFor(isBrightfield) {
	autoBrightnessRangeFor(isBrightfield);
	if (isBrightfield != 1) autoBrightnessCurve(0.5);
}

function autoBrightnessLinearFor(isBrightfield) {
	autoBrightnessRangeFor(isBrightfield);
	autoBrightnessCurve(1);
}

/* The range alone, on the current plane, reading an area selection as the
 * outline (above). The LUT is not touched.
 */
function autoBrightnessRangeFor(isBrightfield) {
	//An outline is an area: rectangle, oval, polygon, freehand, traced, composite
	abcType = selectionType();
	abcOutline = false;
	if (abcType >= 0) {
		if (abcType <= 4) abcOutline = true;
	}
	if (abcType == 9) abcOutline = true;

	if (!abcOutline) {
		if (abcType < 0) {
			autoBrightnessWholeFrame(isBrightfield, 1);
			return;
		}
		run("Select None");
		autoBrightnessWholeFrame(isBrightfield, 1);
		run("Restore Selection");
		return;
	}

	abcId = getImageID();
	abcBatch = is("Batch Mode");
	setBatchMode(true);
	Roi.copy;
	run("Select None");
	//The current plane only, uncropped: with no selection Duplicate takes the frame
	run("Duplicate...", "title=[Outline stretch]");
	Roi.paste;
	run("Make Inverse");
	if (selectionType() >= 0) run("Set...", "value=0");
	run("Select None");
	//The cleared outside stays in the mode (above)
	autoBrightnessWholeFrame(isBrightfield, 0);
	getMinAndMax(abcLo, abcHi);
	close();
	selectImage(abcId);
	setMinAndMax(abcLo, abcHi);
	Roi.paste;
	if (!abcBatch) setBatchMode(false);
}

/* The stretch itself, on the whole of the current plane, which must carry no
 * selection: the pixel count is the frame's, and getHistogram would read only
 * the selection. Every outline-free call lands here, with skipZero 1; an
 * outline's cleared copy with 0.
 */
function autoBrightnessWholeFrame(isBrightfield, skipZero) {
	autoThreshold = 5000;
	nPixels = getWidth() * getHeight();
	getHistogram(values, counts, 256);

	//Suppress any bin holding more than 1/10 of all pixels
	limit = nPixels / 10;
	for (b = 0; b < 256; b++) {
		if (counts[b] > limit) counts[b] = 0;
	}

	//Walk inward from both ends past noise-floor bins
	binCutoff = nPixels / autoThreshold;
	hmin = 0;
	while (hmin < 255 && counts[hmin] <= binCutoff) hmin++;
	hmax = 255;
	while (hmax > 0 && counts[hmax] <= binCutoff) hmax--;

	/* If dominant-bin suppression left too little signal - a heavily saturated image,
	 * where the suppressed peak was the signal - retry on the raw histogram.
	 */
	if (hmin >= hmax) {
		getHistogram(values, counts, 256);
		hmin = 0;
		while (hmin < 255 && counts[hmin] <= binCutoff) hmin++;
		hmax = 255;
		while (hmax > 0 && counts[hmax] <= binCutoff) hmax--;
	}

	//Nothing survived either pass. The frame has no range to set.
	if (hmin >= hmax) {
		resetMinAndMax();
		return;
	}
	abcLo = values[hmin];
	abcHi = values[hmax];

	//The knee and the percentile ceiling, at every depth that has a
	//value-indexed histogram, and never on brightfield
	abcDepth = bitDepth();
	abcKneeOn = 0;
	if (abcDepth == 8 || abcDepth == 16 || abcDepth == 24) abcKneeOn = 1;
	if (isBrightfield == 1) abcKneeOn = 0;
	if (abcKneeOn == 1) {
		abcBins = 256;
		if (abcDepth == 16) abcBins = 65536;
		getRawStatistics(abcN, abcMean, abcMin, abcMax);
		getHistogram(abcVals, abcCounts, abcBins);

		//The highest value strictly below the maximum: the ceiling taken off
		abcTop = abcMax;
		for (abcV = abcMax - 1; abcV >= abcMin; abcV--) {
			if (abcCounts[abcV] > 0) { abcTop = abcV; abcV = abcMin - 1; }
		}

		//Where the mode is looked for from: past 0 on a whole frame (above)
		abcFrom = abcMin;
		if (skipZero == 1) {
			if (abcFrom == 0) abcFrom = 1;
		}

		//A frame holding one value has no peak to walk off, and no floor to find
		if (abcTop > abcFrom) {
			abcMode = abcFrom;
			for (abcV = abcFrom; abcV <= abcTop; abcV++) {
				if (abcCounts[abcV] > abcCounts[abcMode]) abcMode = abcV;
			}
			abcLevel = abcCounts[abcMode] * 0.05;
			abcHold = 0;
			abcKnee = -1;
			for (abcV = abcMode; abcV <= abcTop; abcV++) {
				if (abcCounts[abcV] < abcLevel) {
					abcHold++;
					//The knee is the FIRST of the three, not the third
					if (abcHold >= 3) { abcKnee = abcV - 2; abcV = abcTop + 1; }
				} else {
					abcHold = 0;
				}
			}

			/* Or where the peak levels off, if that comes first (above). The
			 * peak's bright-side half-width w is the scale: from mode + w, the
			 * first value whose window (2w + 1 values centred on it) holds no
			 * more than the window w further up. Both sums slide one value a
			 * step; values above the top count as empty, so the saturated pile
			 * cannot read as a rise.
			 */
			abcHalf = abcCounts[abcMode] / 2;
			abcW = abcTop - abcMode;
			for (abcV = abcMode; abcV <= abcTop; abcV++) {
				if (abcCounts[abcV] < abcHalf) { abcW = abcV - abcMode; abcV = abcTop + 1; }
			}
			if (abcW < 2) abcW = 2;
			abcEnd = abcTop;
			if (abcKnee >= 0) abcEnd = abcKnee;
			abcStart = abcMode + abcW;
			if (abcStart < abcEnd) {
				abcNear = 0;
				for (abcU = abcStart - abcW; abcU <= abcStart + abcW; abcU++) {
					if (abcU <= abcTop) abcNear = abcNear + abcCounts[abcU];
				}
				abcFar = 0;
				for (abcU = abcStart; abcU <= abcStart + 2 * abcW; abcU++) {
					if (abcU <= abcTop) abcFar = abcFar + abcCounts[abcU];
				}
				for (abcV = abcStart; abcV < abcEnd; abcV++) {
					if (abcFar >= abcNear) {
						abcKnee = abcV;
						abcV = abcEnd;
					} else {
						abcNear = abcNear - abcCounts[abcV - abcW];
						abcU = abcV + abcW + 1;
						if (abcU <= abcTop) abcNear = abcNear + abcCounts[abcU];
						abcFar = abcFar - abcCounts[abcV];
						abcU = abcV + 2 * abcW + 1;
						if (abcU <= abcTop) abcFar = abcFar + abcCounts[abcU];
					}
				}
			}

			/* Or, with a dimmer peak below the mode, the valley between them,
			 * in place of either (above). The dark half-width runs from the mode
			 * down to the first value under half the modal count. From 1.5 of
			 * it below the mode down, the tallest value holding half the modal
			 * count or more is the dimmer peak, and the valley is the value with
			 * the fewest pixels from there up to the mode. Only on a mode of
			 * 1000 pixels or more: on fewer, one value's count is noisy enough
			 * that a dip and a rise by chance read as two peaks (above).
			 */
			abcDark = -1;
			if (abcCounts[abcMode] >= 1000) {
				for (abcV = abcMode - 1; abcV >= abcFrom; abcV--) {
					if (abcCounts[abcV] < abcHalf) { abcDark = abcV; abcV = abcFrom - 1; }
				}
			}
			if (abcDark >= abcFrom) {
				abcReach = abcMode - 1.5 * (abcMode - abcDark);
				abcDim = -1;
				for (abcV = abcFrom; abcV <= abcReach; abcV++) {
					if (abcCounts[abcV] >= abcHalf) {
						if (abcDim < 0) abcDim = abcV;
						if (abcCounts[abcV] > abcCounts[abcDim]) abcDim = abcV;
					}
				}
				if (abcDim >= 0) {
					abcKnee = abcDim;
					for (abcV = abcDim; abcV <= abcMode; abcV++) {
						if (abcCounts[abcV] < abcCounts[abcKnee]) abcKnee = abcV;
					}
				}
			}

			/* RAISE ONLY. A knee below the inward walk's floor means that walk had
			 * already cleared the background, and lowering it would put back
			 * exactly the stretch this exists to remove. The walk never ends
			 * inside the peak either, so the two cannot fight.
			 */
			if (abcKnee > abcLo) abcLo = abcKnee;
		}

		/* The ceiling: the 99.5th percentile of the pixels above the floor and
		 * below the top value (above), the lowest value with no more than 0.5%
		 * of them above it. Counted down from the top, so only the top
		 * half-percent is walked; the pixels counted are the frame less those
		 * at or below the floor and those on the top value. The floor is
		 * rounded as setMinAndMax stores it at 16 bit [rulebook], so the count
		 * starts where the display does.
		 */
		abcFloor = round(abcLo);
		abcBelow = 0;
		for (abcV = abcMin; abcV <= abcFloor; abcV++) {
			if (abcV <= abcMax) abcBelow = abcBelow + abcCounts[abcV];
		}
		abcAbove = abcN - abcBelow;
		if (abcTop < abcMax) {
			if (abcMax > abcFloor) abcAbove = abcAbove - abcCounts[abcMax];
		}
		if (abcAbove > 0) {
			abcAllow = abcAbove * 0.005;
			abcTail = 0;
			abcCeil = abcTop;
			for (abcV = abcTop; abcV > abcFloor + 1; abcV--) {
				if (abcTail + abcCounts[abcV] <= abcAllow) {
					abcTail = abcTail + abcCounts[abcV];
					abcCeil = abcV - 1;
				} else {
					abcV = abcFloor;
				}
			}
			abcHi = abcCeil;
		}
	}

	/* An empty frame's floor can clear its own ceiling. Rendering it black is
	 * the right answer, and setMinAndMax still needs a range to say so - a
	 * collapsed one throws.
	 */
	if (abcHi <= abcLo) abcHi = abcLo + 1;
	setMinAndMax(abcLo, abcHi);
}

/* A display gamma in the current channel's LUT. Entry i takes the colour
 * (i/255)^gamma of the way from entry 0 to entry 255, so the channel keeps its
 * own darkest and brightest colours and only the curve between them changes;
 * gamma 1 is the straight ramp. A LUT that does not run along the line between
 * its two ends (Fire, a label LUT) is left as it is, and so is a constant one.
 * Any curve along that line is rebuilt, so a second call does not compound the
 * first. An inverting LUT is a ramp from white to black and curves the same
 * way. An RGB has no LUT and is left alone.
 *
 * The display range survives setLut, on a single image and on each channel of
 * a composite in batch mode, and the curve survives Duplicate, Z Project and
 * a conversion to 8-bit; RGB Color bakes it [TESTED, ImageJ 1.54p].
 * On a composite in a window that is not tested, so the range is read before
 * setLut and put back after it [rulebook, Bit depth].
 */
function autoBrightnessCurve(abgGamma) {
	if (bitDepth() == 24) return;
	getLut(abgR, abgG, abgB);
	abgR0 = abgR[0];
	abgG0 = abgG[0];
	abgB0 = abgB[0];
	abgDR = abgR[255] - abgR0;
	abgDG = abgG[255] - abgG0;
	abgDB = abgB[255] - abgB0;
	//How far along the line each entry is, read off the channel that moves most
	abgWide = abs(abgDR);
	if (abs(abgDG) > abgWide) abgWide = abs(abgDG);
	if (abs(abgDB) > abgWide) abgWide = abs(abgDB);
	if (abgWide < 8) return;
	abgOn = 1;
	abgLast = 0;
	for (abgI = 0; abgI < 256; abgI++) {
		if (abs(abgDR) == abgWide) abgT = (abgR[abgI] - abgR0) / abgDR;
		else if (abs(abgDG) == abgWide) abgT = (abgG[abgI] - abgG0) / abgDG;
		else abgT = (abgB[abgI] - abgB0) / abgDB;
		if (abgT < abgLast - 0.02) abgOn = 0;
		abgLast = abgT;
		if (abs(abgR[abgI] - (abgR0 + abgDR * abgT)) > 2) abgOn = 0;
		if (abs(abgG[abgI] - (abgG0 + abgDG * abgT)) > 2) abgOn = 0;
		if (abs(abgB[abgI] - (abgB0 + abgDB * abgT)) > 2) abgOn = 0;
		if (abgOn == 0) abgI = 256;
	}
	if (abgOn == 0) return;
	getMinAndMax(abgLo, abgHi);
	for (abgI = 0; abgI < 256; abgI++) {
		abgP = pow(abgI / 255, abgGamma);
		abgR[abgI] = round(abgR0 + abgDR * abgP);
		abgG[abgI] = round(abgG0 + abgDG * abgP);
		abgB[abgI] = round(abgB0 + abgDB * abgP);
	}
	setLut(abgR, abgG, abgB);
	setMinAndMax(abgLo, abgHi);
}

/* Every channel of the current image back on a straight ramp, each keeping its
 * own colours and range. What an image a screen showed through
 * autoBrightnessContrastFor gets before it is saved, so that the file stays
 * linear: the curve survives Duplicate, Z Project and a
 * conversion to 8-bit, so it would otherwise be written into the TIFF. The
 * channel the image was on is put back. An RGB has no LUT and is left alone.
 */
function autoBrightnessStraighten() {
	if (bitDepth() == 24) return;
	getDimensions(absW, absH, absC, absZ, absT);
	if (absC < 2) {
		autoBrightnessCurve(1);
		return;
	}
	Stack.getPosition(absCh, absSl, absFr);
	for (absI = 1; absI <= absC; absI++) {
		Stack.setChannel(absI);
		autoBrightnessCurve(1);
	}
	Stack.setChannel(absCh);
}



/////////////////////////// channel color /////////////////////////////
/* Why the pipeline has to set LUTs itself.
 *
 * Merge Channels' cN slots do not reliably color anything. The slot colors -
 * c1 Red, c2 Green, c3 Blue, c4 Grays, c5 Cyan, c6 Magenta, c7 Yellow - are
 * applied only when every source in the merge carries a plain grayscale LUT.
 * If any source arrives colored, every source keeps the LUT it came with and
 * the grayscale ones stay grey [TESTED]. It is all-or-nothing, not
 * per-channel: one colored source turns the others from Red and Green into
 * two identical greys.
 *
 * That is exactly what `color_mode=Default` produces. Bio-Formats colors the
 * channels the acquisition metadata names and leaves the rest alone, so a file
 * with a colored fluorescence channel beside an uncolored transmitted one
 * merges into a composite the operator cannot read - with nothing erroring
 * anywhere, at the one stage where the whole job is to look at the picture.
 *
 * So color is assigned by the pipeline, explicitly, from a choice the operator
 * makes in Setup, and the merge string's slot numbers mean nothing but position.
 *
 * it is opt-in. Every channel defaults to "Unchanged", which applies no LUT at
 * all and leaves the channel carrying whatever it arrived with. That keeps the
 * base coloration available - some acquisitions record colors worth keeping,
 * and re-running Image processing over an existing experiment must not repaint
 * it - and nothing can change an image unless somebody asked it to. The
 * defect above is still reachable by leaving everything Unchanged; what changed
 * is that it is now a choice on screen rather than a silent property of the
 * merge.
 *
 * display only. A LUT is display state: it does not change pixel values, so
 * nothing measured moves [rulebook]. What it changes is the
 * composite the ROIs are drawn on and the images saved for the record.
 */

/* The Color column of Setup's channel table, in the order it is offered.
 *
 * "Unchanged" leads the list and is not a color. It means "touch nothing", and
 * the channel keeps whatever LUT it arrived with - from the acquisition
 * metadata, or from the merge if every source was grey. It is the default, so
 * an operator who clicks straight through Setup gets exactly the behaviour
 * that existed before colors could be chosen. Choosing a color is opting IN.
 *
 * The fourteen that follow are real colors, rather than ImageJ's seven,
 * because the LUTs are built here rather than invoked by command name - the
 * built-in seven are not the limit. See ApplyNamedLut.
 */
function ColorNames() {
	return newArray("Unchanged", "Blue", "Green", "Red", "Cyan", "Magenta", "Yellow", "Grays", "Orange", "Violet", "Spring Green", "Azure", "Rose", "Lime", "Amber");
}

/* Every channel defaults to "Unchanged", so the pipeline never recolors an
 * image the operator did not ask it to. Handing out Blue, Green, Red, Grays in
 * sequence by channel number would not do, because
 * a default that assigns is a default that silently overwrites the acquisition
 * colors of every experiment already on disk the first time it is re-run.
 *
 * The argument for keeping the parameter: it is what Setup and every config
 * reader call, so if a per-channel default is ever wanted again this is the
 * one place that changes.
 */
function DefaultChannelColor(chNum) {
	return "Unchanged";
}

function IsKnownColor(name) {
	ikNames = ColorNames();
	for (ikI = 0; ikI < ikNames.length; ikI++) {
		if (ikNames[ikI] == name) return 1;
	}
	return 0;
}

/* The color a name stands for, as one number, red x 65536 + green x 256 +
 * blue. The one table: ApplyNamedLut builds the saved LUTs from it and Setup
 * hands it to the channel table for the live preview, so the two cannot drift.
 * Grays for a name not here, which is what an unrecognised name always gave.
 */
function ColorRGB(name) {
	crR = 255; crG = 255; crB = 255;
	if (name == "Red")          { crR = 255; crG = 0;   crB = 0;   }
	if (name == "Green")        { crR = 0;   crG = 255; crB = 0;   }
	if (name == "Blue")         { crR = 0;   crG = 0;   crB = 255; }
	if (name == "Cyan")         { crR = 0;   crG = 255; crB = 255; }
	if (name == "Magenta")      { crR = 255; crG = 0;   crB = 255; }
	if (name == "Yellow")       { crR = 255; crG = 255; crB = 0;   }
	if (name == "Grays")        { crR = 255; crG = 255; crB = 255; }
	if (name == "Orange")       { crR = 255; crG = 128; crB = 0;   }
	if (name == "Violet")       { crR = 128; crG = 0;   crB = 255; }
	if (name == "Spring Green") { crR = 0;   crG = 255; crB = 128; }
	if (name == "Azure")        { crR = 0;   crG = 128; crB = 255; }
	if (name == "Rose")         { crR = 255; crG = 0;   crB = 128; }
	if (name == "Lime")         { crR = 128; crG = 255; crB = 0;   }
	if (name == "Amber")        { crR = 255; crG = 191; crB = 0;   }
	return crR * 65536 + crG * 256 + crB;
}

/* Built as a ramp, not invoked as run("Red").
 *
 * The ramp is byte-identical to ImageJ's own color LUTs - all 256 entries
 * checked against run("Red") [TESTED] - so nothing is lost by building
 * it. What is gained is that it does not depend on a menu command resolving,
 * which is platform-conditional for anything menu-derived [TESTED], and that
 * colors outside the built-in seven become possible at all.
 *
 * Acts on the current channel of the current image, so callers set the channel
 * first. An unrecognised name gives Grays rather than throwing; the names are
 * validated on the way in from the config instead, where a bad one can be
 * reported against the key that carries it.
 */
function ApplyNamedLut(name) {
	anRGB = ColorRGB(name);
	anR = floor(anRGB / 65536);
	anG = floor(anRGB / 256) % 256;
	anB = anRGB % 256;
	anRs = newArray(256); anGs = newArray(256); anBs = newArray(256);
	for (anI = 0; anI < 256; anI++) {
		anRs[anI] = (anI * anR) / 255;
		anGs[anI] = (anI * anG) / 255;
		anBs[anI] = (anI * anB) / 255;
	}
	setLut(anRs, anGs, anBs);
}

/* The compiled helpers that keep working space between calls give it back:
 * Objects 3D, Morphometry 3D and Object statistics, the 3D labelling's alone
 * 13 bytes a voxel of the largest stack a run met, otherwise held for the rest
 * of the Fiji session, where the next program's memory checks count it as used. Each one's trim
 * (its header). A helper this session never loaded is not loaded, and one from
 * an older build, which has no trim, answers an error that is let go. Called
 * first by EndOfRun, so every run that ends on its window gives it back.
 *
 * NEVER AN ERROR, as EndOfRun: the run has finished. The script catches inside
 * itself, and its answer is not read.
 */
function HelpersTrim() {
	htCode = "var r = 'OK';\n"
		+ "try {\n"
		+ "  var names = ['objects3d', 'morphometry3d', 'objectstats'];\n"
		+ "  for (var i = 0; i < names.length; i++) {\n"
		+ "    var o = Packages.ij.IJ.getProperty('fluoromap.' + names[i] + '.obj');\n"
		+ "    if (o == null) continue;\n"
		+ "    Packages.java.lang.System.setProperty('fluoromap.' + names[i] + '.args', 'trim');\n"
		+ "    o.toString();\n"
		+ "  }\n"
		+ "} catch (e) { r = 'ERROR|' + e; }\n"
		+ "r;";
	htOut = eval("script", htCode);
}

/* The end-of-run window, "Shared scripts/End of run.js" (the end of a program
 * should feel like a pipeline). In place of the "...
 * complete" waitForUser and the measurement routines' "Measurement complete"
 * dialog, with the same title and the same message, line for line: Proceed to
 * the next step, blue and on Enter, and Accept and close.
 *
 * eorBody is the message, "\n" between lines, " " for a gap, as waitForUser
 * took it. eorNotes is smaller text under it, "" for none. eorMore is extra
 * spec fields written as JavaScript, each led by a comma, "" for none - Setup's
 * map is the only caller that passes any (see the script's head). It goes in
 * last, so a test harness can pass scripted: and answer for the operator.
 *
 * THE WINDOW, NOT THIS FUNCTION, READS WHAT COMES NEXT, from what the main menu
 * handed over before the program started. So a program names no step, and one
 * started any other way gets Accept and close alone. Proceed is acted on by the
 * menu once this program has returned, so every answer ends the program the
 * same way and nothing comes back here to act on.
 *
 * NEVER AN ERROR. The run has finished by the time this is called, and nothing
 * here may turn that into a failure: with no root from the menu, no script, or
 * a window that throws as it is built, it falls back to the waitForUser it
 * replaced. The call catches inside the script, so a throw comes back as a
 * value [rulebook, Every eval("script") starts from nothing].
 *
 * Byte-identical in both shared blocks, with EndOfRunQuote.
 */
function EndOfRun(eorTitle, eorBody, eorNotes, eorMore) {
	HelpersTrim();
	eorRoot = getArgument();
	eorPath = "";
	if (eorRoot != "") {
		if (!endsWith(eorRoot, "/")) eorRoot = eorRoot + "/";
		eorPath = eorRoot + "Shared scripts/End of run.js";
		if (!File.exists(eorPath)) eorPath = "";
	}
	eorOut = "ERROR|no window";
	if (eorPath != "") {
		eorSource = File.openAsString(eorPath);
		eorSpec = "{title: " + EndOfRunQuote(eorTitle) + ", body: " + EndOfRunQuote(eorBody)
			+ ", notes: " + EndOfRunQuote(eorNotes) + ", scripted: ''" + eorMore + "}";
		eorCode = eorSource + "\n(function() { try { return '' + EndOfRun.show(" + eorSpec
			+ "); } catch (e) { return 'ERROR|' + e; } })();";
		eorOut = eval("script", eorCode);
	}
	/* An answer that is none fails too: a script that does not parse comes back
	 * from eval as "", and the run ended with no window at all
	 */
	eorFailed = startsWith(eorOut, "ERROR|");
	if (eorOut == "") eorFailed = true;
	if (eorFailed) {
		eorText = eorBody;
		if (eorNotes != "") eorText = eorText + "\n \n" + eorNotes;
		waitForUser(eorTitle, eorText);
	}
}

/* A string as a quoted JavaScript literal, for EndOfRun's spec: backslash, quote
 * and newline escaped, a carriage return dropped. JsQuote's rule, under its own
 * name because five macros carry JsQuote by hand and a second definition of one
 * name in a file is an error.
 */
function EndOfRunQuote(s) {
	eqOut = "";
	//The line and paragraph separators end a literal: the script would not parse
	eqLs = fromCharCode(8232);
	eqPs = fromCharCode(8233);
	for (eqI = 0; eqI < lengthOf(s); eqI++) {
		eqC = substring(s, eqI, eqI + 1);
		if (eqC == "\\") eqC = "\\\\";
		if (eqC == "'") eqC = "\\'";
		if (eqC == "\n") eqC = "\\n";
		if (eqC == "\r") eqC = "";
		if (eqC == eqLs) eqC = "\\u2028";
		if (eqC == eqPs) eqC = "\\u2029";
		eqOut = eqOut + eqC;
	}
	return "'" + eqOut + "'";
}

/* Reaches one compiled helper and keeps one instance of it in ImageJ's property
 * store (fluoromap.<clProp>.obj), where the helper's call() finds it. Every
 * helper comes from FluoroMAP-helpers.jar, which ship.sh builds from Shared
 * scripts/*.groovy and installs in plugins/FluoroMAP/, on Fiji's class path.
 * Nothing compiles at run time.
 *
 * The jar must be the build these programs came from, or helpers from another
 * build would run under them without a word. Which check applies is the
 * layout's, never which file happens to exist:
 *   installed  Build.txt in the root (ship.sh writes it; a repository never
 *              has one): FluoroMapBuild.STAMP, in the jar, must equal it
 *   repository the jar's record of clFile (FluoroMapBuild.SOURCES, each
 *              source's SHA-256) must match Shared scripts/<clFile>: a helper
 *              edited since the last ship.sh stops here
 * The key names the build stamp, or the source's path, size and modification
 * time, so an unchanged helper costs a file read or three a call and one eval
 * a session (an eval costs 230-440 ms before it does anything).
 *
 * The class is looked up inside a guarded eval, never by call(): a call() that
 * names a class not on the class path aborts the macro, with no message
 * headless.
 *
 * Byte-identical in the segmentation block and the measurement block. Change
 * one, change both.
 */
function CompiledLoad(clFile, clClass, clProp, clWhat) {
	clRoot = getArgument();
	if (clRoot == "") exit("Start this from the FluoroMAP main menu.\n \n"
		+ "It cannot find its " + clWhat + " when it is started "
		+ "any other way.");
	clRoot = replace(clRoot, "\\\\", "/");
	if (!endsWith(clRoot, "/")) clRoot = clRoot + "/";
	clPath = clRoot + "Shared scripts/" + clFile;
	clStamp = "";
	if (File.exists(clRoot + "Build.txt")) {
		clStamp = File.openAsString(clRoot + "Build.txt");
		clStamp = String.trim(clStamp);
		clKey = "jar " + clStamp;
	} else {
		if (!File.exists(clPath)) exit("The " + clWhat + " is missing:\n" + clPath + "\n \n"
			+ "This folder is neither a FluoroMAP installation nor its repository.");
		clKey = "jar " + clPath + " " + d2s(File.length(clPath), 0) + " " + File.lastModified(clPath);
	}
	clHave = call("ij.IJ.getProperty", "fluoromap." + clProp + ".key");
	if (clHave == clKey) return;
	showStatus("Loading the " + clWhat);
	clOld = call("java.lang.System.setProperty", "fluoromap.load.file", clFile);
	clOld = call("java.lang.System.setProperty", "fluoromap.load.class", clClass);
	clOld = call("java.lang.System.setProperty", "fluoromap.load.path", clPath);
	clOld = call("java.lang.System.setProperty", "fluoromap.load.stamp", clStamp);
	clOld = call("java.lang.System.setProperty", "fluoromap.load.prop", clProp);
	clOld = call("java.lang.System.setProperty", "fluoromap.load.want", clKey);
	clCode = "var r;\n"
		+ "try {\n"
		+ "  var sp = Packages.java.lang.System;\n"
		+ "  var cl = Packages.ij.IJ.getClassLoader();\n"
		+ "  var build = null;\n"
		+ "  try { build = Packages.java.lang.Class.forName('FluoroMapBuild', true, cl); } catch (e0) { throw 'NOJAR|' + e0; }\n"
		+ "  var stamp = String(sp.getProperty('fluoromap.load.stamp'));\n"
		+ "  if (stamp !== '') {\n"
		+ "    var built = String(build.getField('STAMP').get(null));\n"
		+ "    if (built !== stamp) throw 'STALE|' + built;\n"
		+ "  } else {\n"
		+ "    var d = Packages.java.security.MessageDigest.getInstance('SHA-256').digest(\n"
		+ "      Packages.java.nio.file.Files.readAllBytes(new Packages.java.io.File(String(sp.getProperty('fluoromap.load.path'))).toPath()));\n"
		+ "    var h = '';\n"
		+ "    for (var i = 0; i < d.length; i++) { var b = d[i] & 255; h = h + (b < 16 ? '0' : '') + b.toString(16); }\n"
		+ "    var have = '|' + String(build.getField('SOURCES').get(null)) + '|';\n"
		+ "    if (have.indexOf('|' + String(sp.getProperty('fluoromap.load.file')) + '=' + h + '|') < 0) throw 'CHANGED|';\n"
		+ "  }\n"
		+ "  var obj = Packages.java.lang.Class.forName(String(sp.getProperty('fluoromap.load.class')), true, cl).newInstance();\n"
		+ "  var prop = String(sp.getProperty('fluoromap.load.prop'));\n"
		+ "  Packages.ij.IJ.setProperty('fluoromap.' + prop + '.obj', obj);\n"
		+ "  Packages.ij.IJ.setProperty('fluoromap.' + prop + '.key', String(sp.getProperty('fluoromap.load.want')));\n"
		+ "  r = 'OK';\n"
		+ "} catch (e) {\n"
		+ "  var s = String(e);\n"
		+ "  r = (s.indexOf('NOJAR|') === 0 || s.indexOf('STALE|') === 0 || s.indexOf('CHANGED|') === 0) ? s : 'ERROR|' + s;\n"
		+ "}\n"
		+ "r;";
	clOut = eval("script", clCode);
	showStatus("");
	if (startsWith(clOut, "NOJAR|")) {
		if (clStamp != "") exit("FluoroMAP's helper file is not installed in this Fiji\n"
			+ "(plugins/FluoroMAP/FluoroMAP-helpers.jar).\n \n"
			+ "Update FluoroMAP (Help > Update), then restart Fiji.");
		exit("This Fiji has no FluoroMAP-helpers.jar, which every program now loads\n"
			+ "its " + clWhat + " from.\n \n"
			+ "Close Fiji, run ship.sh in the repository, and start Fiji again.");
	}
	if (startsWith(clOut, "STALE|")) exit("FluoroMAP's helper file is from another version.\n \n"
		+ "These programs: " + clStamp + "\nThe helper file: " + substring(clOut, 6) + "\n \n"
		+ "Update FluoroMAP (Help > Update), then restart Fiji.");
	if (startsWith(clOut, "CHANGED|")) exit("The " + clWhat + " in Fiji was not built from this repository's\n"
		+ clPath + "\n \n"
		+ "Close Fiji, run ship.sh in the repository, and start Fiji again.");
	if (clOut != "OK") exit("The " + clWhat + " could not be loaded on this ImageJ:\n" + clPath + "\n \n" + clOut);
}

// ---- Memory and disk: what an image needs, against what ImageJ can use ----

/* WHAT THIS IMAGEJ CAN USE, in bytes: the heap's maximum less what it holds
 * now, times MEMORY_SHARE, as the 4D reader's Memory4DFree. With mcCollect
 * true it collects the garbage first, which can take a second on a large
 * heap: a check calls it so only when the quick reading says no. Read in one
 * script call, as text: IJ.maxMemory() and IJ.currentMemory() return strings
 * in this macro language, which a subtraction stops on. -1 when it does not
 * read, which every check takes as no check. An image too large to open ends
 * the macro on the line that opens it, with no word of why (rulebook, Running
 * out of memory aborts the macro on the line that ran out), so each program
 * asks this before it opens one (the memory and disk checks).
 */
function MemoryCanUse(mcCollect) {
	mcGc = "";
	if (mcCollect) mcGc = "Packages.java.lang.System.gc(); ";
	mcText = eval("script", "var r = Packages.java.lang.Runtime.getRuntime(); " + mcGc
		+ "String(r.maxMemory() - (r.totalMemory() - r.freeMemory()));");
	mcFree = parseFloat(mcText);
	if (isNaN(mcFree)) return -1;
	mcOut = mcFree * MEMORY_SHARE;
	return mcOut;
}

/* Whether mbNeed bytes fit in what this ImageJ can use: 1 when they do, or
 * when the memory does not read. The quick reading first, then a collected
 * one only when the quick one says no. Sets MemoryHave to the last reading,
 * for the words.
 */
function MemoryFits(mbNeed) {
	MemoryHave = MemoryCanUse(false);
	if (MemoryHave < 0) return 1;
	if (mbNeed <= MemoryHave) return 1;
	MemoryHave = MemoryCanUse(true);
	if (MemoryHave < 0) return 1;
	if (mbNeed <= MemoryHave) return 1;
	return 0;
}

/* G1'S REGION SIZE in bytes, read once a run from HotSpot's diagnostic bean:
 * G1, the collector Fiji starts Java with, holds an array larger than half a
 * region in whole regions of its own, the rest of the last one left empty
 * (rulebook, On G1, a plane larger than half a heap region costs whole
 * regions). 0 when the collector is not G1 or the size does not read, so
 * nothing is rounded: a script that fails answers "" (rulebook)
 */
function HeapRegionBytes() {
	if (HeapRegion > -2) return HeapRegion;
	hrText = eval("script", "var r = 0;\n"
		+ "try {\n"
		+ "  var c = Packages.java.lang.Class.forName('com.sun.management.HotSpotDiagnosticMXBean');\n"
		+ "  var b = Packages.java.lang.management.ManagementFactory.getPlatformMXBean(c);\n"
		+ "  if (b != null && String(b.getVMOption('UseG1GC').getValue()) == 'true')\n"
		+ "    r = Number(String(b.getVMOption('G1HeapRegionSize').getValue()));\n"
		+ "} catch (e) { r = 0; }\n"
		+ "String(r);");
	HeapRegion = parseFloat(hrText);
	if (isNaN(HeapRegion) || HeapRegion < 0) HeapRegion = 0;
	return HeapRegion;
}

/* AN ARRAY OF haBytes BYTES AS THE HEAP HOLDS IT: with its 16-byte header,
 * and under G1, when that is over half a region, in whole regions
 * (HeapRegionBytes)
 */
function HeapArrayBytes(haBytes) {
	haOut = haBytes + 16;
	haRegion = HeapRegionBytes();
	if (haRegion <= 0) return haOut;
	if (haOut <= haRegion / 2) return haOut;
	haOut = haRegion * Math.ceil(haOut / haRegion);
	return haOut;
}

/* What the heap holds over the bytes of planes of hsBytes each: one plane's
 * array as the heap holds it (HeapArrayBytes) over its bytes, so a need
 * counted in whole images, or a multiple of them, times this is counted as
 * the heap holds it. 1 for no plane
 */
function HeapScale(hsBytes) {
	if (hsBytes <= 0) return 1;
	hsOut = HeapArrayBytes(hsBytes) / hsBytes;
	return hsOut;
}

/* This computer's memory in all, in bytes, -1 when Java does not say
 * (com.sun.management's getTotalMemorySize, getTotalPhysicalMemorySize on an
 * older Java)
 */
function PhysicalMemoryBytes() {
	pmText = eval("script", "var t = -1; var b = Packages.java.lang.management.ManagementFactory.getOperatingSystemMXBean(); "
		+ "try { t = b.getTotalMemorySize(); } catch (e) { try { t = b.getTotalPhysicalMemorySize(); } catch (e2) { t = -1; } } "
		+ "String(t);");
	pmOut = parseFloat(pmText);
	if (isNaN(pmOut)) pmOut = -1;
	return pmOut;
}

//The free space on the drive holding dfPath, in bytes, -1 when it does not read
function DiskFreeBytes(dfPath) {
	dfOld = call("java.lang.System.setProperty", "fluoromap.disk.path", dfPath);
	dfText = eval("script", "var f = new Packages.java.io.File(String(Packages.java.lang.System.getProperty('fluoromap.disk.path'))); "
		+ "String(f.exists() ? f.getUsableSpace() : -1);");
	dfOut = parseFloat(dfText);
	if (isNaN(dfOut)) dfOut = -1;
	if (dfOut <= 0) dfOut = -1;
	return dfOut;
}

//A number of bytes in words: MB under a gigabyte, GB to one decimal above
function BytesWords(bwBytes) {
	bwMb = bwBytes / 1048576;
	if (bwMb < 1024) {
		bwOut = d2s(round(bwMb + 0.4999), 0) + " MB";
		return bwOut;
	}
	bwOut = d2s(bwMb / 1024, 1) + " GB";
	return bwOut;
}

/* A TIFF's dimensions from its header, without opening its pixels:
 * "<width>|<height>|<channels>|<planes>|<frames>|<bytes a pixel>", or "" when
 * the header does not read. ImageJ's own TiffDecoder, which stops after the
 * first image's tags on an ImageJ stack; the channels, planes and frames are
 * the description's channels=, slices= and frames= (1 when absent), and a stack
 * that states only images=, or a TIFF with no ImageJ description, counts its
 * images as planes. An RGB image is four bytes a pixel. The path travels through a Java property, so no path is
 * quoted into code.
 */
function TiffDims(tdPath) {
	tdOld = call("java.lang.System.setProperty", "fluoromap.tiff.path", tdPath);
	tdCode = "var out = '';\n"
		+ "try {\n"
		+ "  var f = new Packages.java.io.File(String(Packages.java.lang.System.getProperty('fluoromap.tiff.path')));\n"
		+ "  var fi = new Packages.ij.io.TiffDecoder(f.getParent() + Packages.java.io.File.separator, f.getName()).getTiffInfo();\n"
		+ "  if (fi != null && fi.length > 0) {\n"
		+ "    var d = String(fi[0].description == null ? '' : fi[0].description);\n"
		+ "    var val = function(k) { var m = new RegExp('(^|\\n)' + k + '=([^\\n]*)').exec(d); return m == null ? '' : m[2]; };\n"
		+ "    var c = val('channels'), z = val('slices'), t = val('frames'), n = val('images');\n"
		+ "    if (c == '') c = '1';\n"
		+ "    if (t == '') t = '1';\n"
		+ "    if (z == '') {\n"
		+ "      if (c == '1' && t == '1') z = (n != '') ? n : String(fi[0].nImages > 1 ? fi[0].nImages : fi.length);\n"
		+ "      else z = '1';\n"
		+ "    }\n"
		+ "    out = fi[0].width + '|' + fi[0].height + '|' + c + '|' + z + '|' + t + '|' + fi[0].getBytesPerPixel();\n"
		+ "  }\n"
		+ "} catch (x) { out = ''; }\n"
		+ "out;";
	tdOut = eval("script", tdCode);
	return tdOut;
}

/* A TIFF's pixels in bytes from its header (TiffDims), every channel, plane
 * and frame; -1 when the header does not read
 */
function TiffBytes(tbPath) {
	tbDims = TiffDims(tbPath);
	if (tbDims == "") return -1;
	tbP = split(tbDims, "|");
	if (tbP.length < 6) return -1;
	tbOut = parseFloat(tbP[0]) * parseFloat(tbP[1]) * parseFloat(tbP[2]) * parseFloat(tbP[3]) * parseFloat(tbP[4]) * parseFloat(tbP[5]);
	if (isNaN(tbOut)) return -1;
	return tbOut;
}

/* A TIFF's plane in bytes as ImageJ holds it, from its header (TiffDims):
 * width x height x its bytes a pixel, an RGB plane one int a pixel. 0 when
 * the header does not read, which HeapScale counts as nothing rounded
 */
function TiffPlaneBytes(tpPath) {
	tpDims = TiffDims(tpPath);
	if (tpDims == "") return 0;
	tpP = split(tpDims, "|");
	if (tpP.length < 6) return 0;
	tpB = parseFloat(tpP[5]);
	if (tpB == 3) tpB = 4;
	tpOut = parseFloat(tpP[0]) * parseFloat(tpP[1]) * tpB;
	if (isNaN(tpOut)) return 0;
	return tpOut;
}

/* What to do about an image too large to open, for a message: give ImageJ
 * more memory and run maAgain again, when this computer has enough, a heap of
 * four fifths of it at most; otherwise split the file. The computer's memory
 * not read, both.
 */
function MemoryAdvice(maNeed, maAgain) {
	maSplit = "split the file into smaller files, such as one stage position or a\nshorter stretch of time each, and use those.";
	maMore = "Give ImageJ more memory in Edit > Options > Memory & Threads, then restart\nImageJ and run " + maAgain + " again.";
	maRam = PhysicalMemoryBytes();
	if (maRam < 0) {
		maOut = maMore + " Or " + maSplit;
		return maOut;
	}
	maRamWords = BytesWords(maRam);
	if (maNeed <= 0.8 * maRam * MEMORY_SHARE) {
		maOut = maMore + " This computer has " + maRamWords + " in all.\nOr " + maSplit;
		return maOut;
	}
	maOut = "This computer has " + maRamWords + " of memory in all, which is not enough.\nInstead, " + maSplit;
	return maOut;
}
