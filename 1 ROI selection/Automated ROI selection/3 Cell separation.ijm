//////////////////////////////////////////////////////////////////////////////
// FluoroMAP - 3 Cell separation
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// The operator cuts touching cells apart on the included channels or the cell
// channel alone, as macro 2 recorded, with the outline of the cell mask macro 2
// wrote burned into it, using FluoroMAP's own brush
// ("Cell separation brush.js", beside this file). Each resulting particle is
// saved as its own file. After By hand it opens on a choice: that screen per
// image, or every object saved with no screen (SeparationModeWindow). After an
// automatic method every object is saved with no screen, and nothing is asked.
//
// File order is randomized and written to a manifest csv
// Progress is recorded only after every cell for an image is on disk
// Progress is merged into the manifest as a column on completion
//
// Formatting mirrors '1 Setup.ijm'.
//////////////////////////////////////////////////////////////////////////////

/////////////////////////// initialize variables ////////////////////////////

// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
// Keep the converted TIFFs?  Set false to keep <condition>/Temp/TIFFs/ so a
// re-run of any earlier stage opens them with open() instead of paying the
// Bio-Formats cost again (16-29x slower). Default true, which
// preserves the invariant that Temp is disposable and reclaims the disk.
// Costs roughly one extra copy of the raw dataset while it is kept.
// - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
	var DeleteConvertedTiffs = true;
// Declared at the top: every one of these is written in one function and read
// in another, which without `var` are unrelated locals. Path, OutlinePath and
// IndividualSelectionFolder in particular are set in the file loop and read by
// Save(), so they must be declared at file scope.
// Paths and file handling
	var FilePath;
	var FileType;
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
	//What a resume did to the image list (ImageListApply), a line of the record
	var ResumeNote = "";
	var ProcessingPath;
	var TempFolder;
	var BaseImageFolder;
	var OutlinesFolder;
	var IndividualSelectionFolder;
	//Written by Image processing when a series was masked per frame; absent
	//otherwise, and its absence IS the projection-only signal.
	var FrameOutlinesFolder;
	var TimecourseSelectionFolder;
	//Frames whose mask held nothing inside a cell - the ordinary case for a
	//reporter that is dark at rest. Reported, not treated as an error.
	var FramesWithNoOutline = 0;
	//Loaded per image by FileOpener; FrameCount is 0 when this field is not a
	//series, which is the projection-only signal everything downstream reads.
	var FramePath = "";
	var FrameCount = 0;
	/* Frames in the image THIS pass opened, and the only thing Save routes on.
	 *
	 * A separate variable from FrameCount on purpose: the two answer different
	 * questions. FrameCount asks "did Image processing write per-frame
	 * outlines", which is true only on the per-frame mask route. SeriesFrames
	 * asks "does this crop carry a time axis", which is true on BOTH routes -
	 * the crop is a bare Duplicate with the bare keyword either way.
	 *
	 * Routing the save on FrameCount sent every projection-route series into
	 * Individual Selections/, and the projection route is the DEFAULT and the one the
	 * masking dialog recommends for intensity. OpenImage in the measurement
	 * block exits on any time axis, so one such crop took down every one of the
	 * eight ordinary routines across the whole experiment. The manual branch has
	 * always routed on its own frame count; this is the same test.
	 */
	var SeriesFrames = 1;
	var path;
	var OutlinePath;
	/* Draw ROIs' integrity report. This macro writes none, and deletes it with
	 * the rest of the set it describes - see ClearPriorOutputs.
	 */
	var IntegrityReportPath;
	/* What the outlines are drawn around, from Setup: Cell, Nucleus or Other.
	 * Stamped on every selection - see StampSelectionKind.
	 */
	var SegmentedObject = "";
	/* How the outlines were made, Thresholded or Cellpose, from the branch
	 * Image processing recorded. Stamped on every selection - see
	 * OutlineStampOf and StampSelectionKind.
	 */
	var SegmentedOutline = "";
	//What each channel shows, Setup's Channel type tokens - see ThresholdedObject
	var ChannelContent;
	//Setup's Channel identity column and Experiment description, for the
	//record's header only - see ExperimentDescriptionLines
	var ChannelIdentityText = newArray(0);
	var ExperimentDescription = "";

// Cell separation's brush - see LoadSeparationBrush and "Cell separation brush.js"
	//Relative to the root the main menu passes as this macro's argument.
	var BRUSH_REL = "1 ROI selection/Automated ROI selection/Cell separation brush.js";
	//The file's text, read once per run and evaluated once a session into the
	//engine kept for it (BrushCall). The brush keeps nothing between calls but
	//what it stores on the image it is attached to.
	var BrushSource = "";
	/* The paint color: magenta, until the operator picks another on the screen. It
	 * is never read back - the brush records the cuts as it paints - so a stroke in
	 * a color the picture already holds still cuts. See PaintColorNames.
	 *
	 * Magenta: absent from the objects' outline colours (Label colours.groovy's
	 * palette holds none) and from any grey, green or cyan render. ALWAYS magenta
	 * by default: an automatic
	 * switch to green on a magenta-like channel would pick green on pictures holding
	 * none. The other paint
	 * colours are each near one of the outline colours, so a cut in them can sit
	 * beside an outline of a like hue.
	 * Ruled out, here and in the operator's list: black, the old toolbar paint, which
	 * over the dim parts of a cell cannot be told from the background; white, the
	 * size disc; yellow, an outline colour.
	 */
	var PAINT_MAGENTA = 16711935;
	var PAINT_GREEN = 65280;
	var PAINT_CYAN = 65535;
	var PAINT_RED = 16711680;
	var PAINT_ORANGE = 16744448;
	/* The paint screen's window, SeparationWindow in "Thresholding windows.js",
	 * and the four buttons the macro reads back by their text. The
	 * two ways on are the bottom pair; brightness and paint color act on the
	 * picture at once and are read back with them - see SegmentScreen.
	 *
	 * A brightness or color holds for the rest of THIS run and is not stored. The
	 * picture is thrown away after the screen and nothing saved or measured reads
	 * it, so neither setting is an input to anything but the operator's eye.
	 */
	var WINDOWS_REL = "1 ROI selection/Automated ROI selection/Thresholding windows.js";
	//The file's text, read once per run, evaluated after the brush's - see
	//SeparationWindowCall
	var WindowsSource = "";
	//"" for the operator; a harness puts the window's answer here
	var SeparationScripted = "";
	var SEG_DONE = "Save outlines";
	var SEG_DISCARD = "Save no outlines";
	var SEG_BRIGHTER = "Increase brightness";
	var SEG_DARKER = "Decrease brightness";
	var SEG_RESET = "Reset";
	var SEG_COLOR = "Paint color";
	//A name from PaintColorNames, or "" for magenta until the operator picks one
	var PaintChoice = "";
	//A press (SeparationFactors). 0 draws what this screen always has.
	var SepBrightness = 0;
	/* Save no outlines on the paint screen, 1 when no cell is saved from this image.
	 * Set in SegmentScreen and read by DrawCuts, SegmentCut and SaveSeparatedImage;
	 * reset per image. Until
	 */
	var ClearImage = 0;

// Channel configuration
	var ChannelsDetected;
	var CellMaskChannel;
	/* The included channels, which both screens show as a composite. Display
	 * only - Save crops every cell from the whole of Original Image. See
	 * DuplicateViewChannels.
	 */
	var ChannelUsed;
	/* NO PAINT SCREEN, after every automatic splitting method, with nothing
	 * asked (choosing one is a commitment to a fully
	 * automated run), and after By hand when the operator chooses it in the
	 * window this program then opens on (SeparationModeWindow: too
	 * important a choice to sit on Image processing's splitting
	 * screen): every object is saved as Image processing left it, split or not,
	 * and Quality check is the one look at them. Asked at every start, a resume
	 * too, and not stored. SplitMethodDone is Image processing's SplitMethod,
	 * read to decide whether the window is asked (SplitMethodAutomatic);
	 * SeparationAsked is true once it was. The window's two buttons, read back
	 * by their text.
	 */
	var SPLIT_HAND = "Hand";
	var SeparationAuto = false;
	var SplitMethodDone = "Hand";
	var SeparationAsked = false;
	var SEPCHOICE_AUTO = "Separate automatically";
	var SEPCHOICE_HAND = "Separate by hand";
	//"" for the operator; a harness puts the start window's answer here
	var SeparationModeScripted = "";
	/* What Image processing said as it ended, when it went straight on into this
	 * program (End of run.js's STRAIGHT ON; the menu hands it over as the
	 * ImageJ property FluoroMAP.before): after By hand its whole message, shown
	 * above the start window's buttons; after an automatic method only the
	 * lines this program does not say itself, added to its end-of-run window
	 * (WithStepBefore). "" when this program was started any other way.
	 */
	var StepBefore = "";
	/* KEEP Z: not asked here. When Setup prepared z stacks (its Prepared stacks
	 * ledger, which its Save full z stacks row leaves empty when Off), every
	 * selection is also cut through its field's prepared stack and saved, with
	 * every plane, in 3D Selections/ (SaveKeptColumn), which the 3D measurement
	 * routines read, or through every plane and frame in Timecourse 3D
	 * Selections/ (SaveKeptSeries), which Intensity 3D T reads. Set by
	 * KeepZFromLedger.
	 */
	var KeepZ = false;
	//The ledger: each prepared image, its stack (paths from the experiment folder), the z method
	var KeptImages = newArray(0);
	var KeptStacks = newArray(0);
	var KeptZMethod = "";
	/* THE MEMORY ONE IMAGE NEEDS (the memory and disk checks;
	 * SegmentationNeedBytes): each image held whole and its stack at
	 * NEED_SEG_OPEN, the open's multiple, and one selection cut at a time, a
	 * box up to SEG_CUT_SHARE of the image, at NEED_SEG_CUT (measured
	 * at forced 16 MB and 1 MB G1 regions: a Duplicate of a box through
	 * every frame holds 0.94 times the box as the heap holds its planes). The
	 * images left to segment as too large, and the largest one's need
	 */
	var NEED_SEG_OPEN = 1.03;
	var NEED_SEG_CUT = 0.95;
	var SEG_CUT_SHARE = 0.25;
	var MemorySkipped = 0;
	var MemorySkippedNeed = 0;
	/* CELLS PHOTOGRAPHED TWICE (RepeatedCellsCheck): the copies it moved to
	 * Repeated cells/ this run, and its lines for the record and the end-of-run
	 * window. RepeatedCellsRoot is set only by a harness whose argument is not
	 * the root (RepeatedCellsLoad).
	 */
	var RepeatedMoved = 0;
	var RepeatedRecord = "";
	var RepeatedEnd = "";
	var RepeatedCellsRoot = "";
	//The image's stack: open (1) or not, and its path
	var KeptOpen = 0;
	var KeptStackRel = "";
	//Counted for the record and the end: saved, refused, and images that could not keep z
	var KeptSaved = 0;
	var KeptSeriesSaved = 0;
	var KeptRefused = 0;
	var KeptNoStack = 0;
	var KeptWhy = "";
	//Written by DuplicateViewChannels, which Image processing shares; unread here
	var ViewChannelOrig;

// Segmentation parameters
	//Micron area from the config; CellSize is derived from it per image in
	//OpenCellMask() and is never stored.
	var CellSizeUm2;
	var CellSize;

// Blinding and resume
	var ManifestPath;
	var ProgressPath;
	var RelPaths;
	var Analyzed;
	/* 1 for an image drawn and not yet saved: its cut layer kept in Temp/Drawn
	 * cuts/, a drawn line in the progress file, saved in FileOpener's saving pass
	 */
	var Drawn;
	//Where the drawing pass keeps an image's answer, in its condition's Temp/
	//(DrawnAnswerPath). Draw ROIs' are in Drawn outlines/
	var DRAWN_FOLDER = "Drawn cuts/";
	var Seed;
	var MetaLine;
	var imgIndex;
	var RelPath;
	var ConditionFolder;
	var ImageName;
	var ProgressCurrent;
	var ProgressTotal;

// Exclusion and run state
	var ExcludedNames;
	/* Timecourse boundaries manifest.csv, reduced to the files each joined series
	 * was built from - see LoadSeriesSources. BuildManifest reads it to carry a
	 * saturation exclusion from those files onto the series.
	 */
	var BndCond;
	var BndSeries;
	var BndSource;
	//The file that excluded the series SeriesSaturationExcluded last judged
	var SeriesFlaggedSource = "";
	//Joined series no exclusion could be matched to, counted in the completion dialog
	var UnmappedSeries = 0;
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
	var ImagesProcessed = 0;
	var CellsSaved = 0;
	//Every terminal dialog in the pipeline ends by naming the macro that comes
	//next. Held in one variable so a macro's several completion paths cannot
	//drift apart.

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
//Before the manifest is built or resumed, so a broken install stops here
LoadSeparationBrush();
LoadSeparationWindow();
//Pinned top-left and raised at the start of every operation - it carries the
//progress bar, and it is the one window nothing else in this pipeline places.
RaiseMainWindow();
//Before the manifest is built or resumed, so closing it changes nothing
SeparationModeWindow();
KeepZFromLedger();
/* With no paint screen, nothing else stops a run with no screen, and this stage
 * keeps its cells in the ROI Manager, which throws headless [rulebook, Headless].
 */
if (SeparationAuto) {
	csHeadless = call("java.awt.GraphicsEnvironment.isHeadless");
	if (csHeadless == "true") exit("Segmentation needs a screen, and this ImageJ is running without one.");
}
/* THE ROI MANAGER WINDOW IS OPENED HERE, OUT OF BATCH MODE, or the first image
 * saves no cells.
 *
 * In batch mode with no manager window, Analyze Particles adds to a hidden
 * batch-mode manager, and leaving batch mode throws that away: the count after
 * it is 0, every cell of the image is lost and the image is recorded done
 * [TESTED, rulebook, ROI Manager].
 * Save stays in batch
 * mode, so the window is what keeps the cells safe from anything that
 * leaves it before Save. Opened from inside batch mode it stays hidden, so it
 * has to be here. DrawCuts and SegmentCut stop if it has been closed since.
 * It opens beneath the Log, after RaiseMainWindow has measured the toolbar
 * (OpenRoiManagerBelowLog).
 */
OpenRoiManagerBelowLog();
setBatchMode(true);

/* Binary polarity and fill color are pinned once. Clear and Clear Outside
 * fill with the background color, not the foreground - and Discard in
 * SegmentCut() clears the cell mask, so it depends on that fill being 0. With
 * ImageJ's default white background it filled the field with 255, the
 * particles were then found in one whole-image object, and the discarded image
 * was saved as a single giant "cell" instead of producing none.
 */
setOption("BlackBackground", true);
run("Options...", "iterations=1 count=1 black");
setBackgroundColor(0, 0, 0);

//Stage-named, to match the manifests written by 1.1 and 3.5. Every document
//this macro reads or writes lives in the Documentation folder.
EnsureDocFolder();

//Is Image processing finished, and is it still current? Asked before the
//manifest is built, so stopping here costs nothing - see SourceCompleteness.
PartialNote = SourceCompleteness("Image processing", "Image processing manifest.csv", "Image processing progress.txt", "ProcessedOutputs");
//In a repeat no one is there to continue past it: the warning stops the run (DespiteInRepeat)
pnStop = DespiteInRepeat(PartialNote);
if (pnStop != "") exit(pnStop);
PartialNote = ConfirmDespite(PartialNote);

ManifestPath = DocFile("Cell separation manifest.csv");
ProgressPath = DocFile("Cell separation progress.txt");
IntegrityReportPath = DocFile("Selection integrity report.csv");

//Load exclusion list before the manifest is built - excluded images never
//enter it, so they never count toward the total
LoadExclusionList();

//Build a new manifest or resume an existing one
PrepareRun();

/* The current Segmentation record is retired NOW, before a single cell is written.
 *
 * This is what makes the plain filename mean something: "_Segmentation record.txt
 * exists" is exactly "the cells on disk are fully described by it". From here
 * until this run canonizes, there is no current record - and a measurement run in
 * that window can tell by its absence alone, without reading a manifest or
 * knowing that Staging/ exists.
 *
 * Retiring on the way IN rather than on the way out also covers the run that is
 * abandoned half way, which is the case that would otherwise leave a document
 * describing a cell set that has since been partly rewritten.
 *
 * ⚠ AFTER PrepareRun, NOT BEFORE IT. Every way out of
 * PrepareRun that changes no cell - a finished run re-opened and confirmed,
 * nothing left on disk to separate - exits inside it. Retired above it, each of
 * those left the unchanged cells with no current record, which reads as a cell
 * set part way through changing and restarts Quality check. StartNewRun
 * retires it too, before it deletes the old cells.
 */
InvalidateProcessingRecord();

ProgressTotal = RelPaths.length;

/* In a repeat, the paint screen is the operator's turn: its row says so. Not
 * on a resume with every image drawn, which only saves (the saving pass says
 * running).
 */
sepLeft = ImagesLeftToDraw();
if (!SeparationAuto) {
	if (sepLeft > 0) RepeatPostNow("review|cut touching objects");
}

//Whether the selections fit on the disk, asked before any is saved
SegmentationDiskCheck("Segment anyway");
//Open files and cut them apart in manifest order
FileOpener();

ConsolidateManifest();

//Every image saved: an extra copy of a cell photographed twice is moved aside
//before anything counts the selections (RepeatedCellsCheck)
RepeatedCellsCheck();

/* Counted from disk before FileCleanup runs, and reported next to the CellsSaved
 * counter accumulated during the run. The two are derived independently, so a
 * disagreement between them is visible rather than having to be trusted.
 */
CellFilesOnDisk = CountSelectionFiles();
RecordStageCount("CellsSaved", CellFilesOnDisk);
CheckLine = StageCheck("ProcessedOutputs", "Image processing", RelPaths.length);

/* This stage's own entry, then the record itself.
 *
 * Cell separation is the last stage that changes what the experiment consists
 * of, so it is the stage that mints the Segmentation record - see
 * CanonizeProcessingRecord for the traceback that decides which earlier entries
 * describe these cells.
 */
sepBody = SeparationSettingsLines();
sepBody = sepBody + PartialRecordLine(PartialNote) + ResumeNote;
if (MemorySkipped > 0) {
	memWords = RecordCount(MemorySkipped, "image was", "images were");
	sepBody = sepBody + "  WARNING: " + memWords + " too large for the memory ImageJ can use and not segmented\n";
}
/* Keep z: how many selections kept their planes, and how far round each
 * outline, so the 3D results can be traced to it. An experiment with no z
 * stacks says nothing.
 */
ZNote = "";
if (KeepZ) {
	zLines = KeptZLines();
	sepBody = sepBody + zLines;
	ZNote = "\n \n" + d2s(KeptSaved, 0) + " also saved with their z planes (3D Selections/)";
	if (KeptSeriesSaved > 0) {
		ZNote = ZNote + "\n" + d2s(KeptSeriesSaved, 0) + " also saved with their z planes and frames (Timecourse 3D Selections/)";
	}
	zNotKept = KeptZRefused();
	if (zNotKept != "") ZNote = ZNote + "\n" + zNotKept;
}
sepBody = sepBody + "  Selections saved: " + d2s(CellFilesOnDisk, 0) + "\n";
sepBody = sepBody + RepeatedRecord;
sepRepeat = SeparationRepeatSettings();
RecordStageSection(5, "Segmentation", sepBody, sepRepeat);
sepHead = RecordHeader();
CanonizeProcessingRecord(sepHead, "");
SaveZAnswerToSettings();

//Kept while an image is left to segment as too large: it is the only copy of its prepared image
if (MemorySkipped == 0) FileCleanup();
setBatchMode(false);
/* The manager is EMPTIED, not closed. This is the one program in the pipeline
 * that ends with a populated ROI Manager - the per-image population in Save()
 * is never reset on the way out - so a finished run left the last image's cells
 * listed for whatever ran next to inherit.
 *
 * ⚠ guarded on isOpen, NOT on roiManager("count"): asking for the count OPENS
 * the manager window as a side effect [rulebook, TESTED], which would conjure the
 * window on a run that never needed it. isOpen only reads a title.
 *
 * Not close(). Without the window, the next program that populates the manager
 * in batch mode loses that population when it leaves batch mode [TESTED, rulebook,
 * ROI Manager]. This one opens it at the top for that reason.
 */
if (isOpen("ROI Manager")) roiManager("reset");
//Unconditional. StageCheck does not write its warning to the Log - it
//returns it, and the completion dialog below carries it in CheckLine. Not
//close("Log"), which can reselect a closed image and raise an error [rulebook].
CloseLogWindow();
/* Frames that contributed no outline, named rather than left as a silent
 * difference between the frame count and the overlay size.
 *
 * NOT an error, and the wording has to say so: a reporter that is dark at rest
 * has frames whose mask holds nothing inside a given cell, and that is the
 * measurement working rather than failing. What it does mean is that those
 * frames will read NA rather than a number, so the operator should not be
 * surprised by gaps in a trace.
 */
FrameNote = "";
if (FramesWithNoOutline > 0) {
	FrameNote = "\n \n" + RecordCount(FramesWithNoOutline, "frame", "frames") + " had no signal inside the selection, so no\n"
		+ "outline could be drawn and the results will hold NA. This is\n"
		+ "expected where a reporter is dark at rest.";
}
/* CUMULATIVE, NOT THIS RUN. ImagesProcessed counts only what this pass did, so
 * on a resume it would report 2/6 with all six finished. Analyzed carries what
 * earlier runs did as well, and is the only thing here that does.
 *
 * Counted rather than summed, for the reason PrepareRun gives: a truncated
 * manifest row parses to NaN, and NaN propagates through += to poison the total.
 */
doneCount = 0;
for (dcIdx = 0; dcIdx < RelPaths.length; dcIdx++) {
	if (Analyzed[dcIdx] == 1) doneCount++;
}
/* Counted and never named: those series are still in the run, and this pass is
 * blinded. See the joined-series check in BuildManifest.
 */
SeriesNote = "";
if (UnmappedSeries > 0) SeriesNote = "\n \n" + RecordCount(UnmappedSeries, "joined series was", "joined series were") + " not checked for images excluded as saturated,\nfor lack of an entry in Timecourse boundaries manifest.csv";
esNoun = SelectionNoun(CellsSaved);
/* Images too large to segment: left to do, the Temp data kept for them, and
 * what to do (the memory and disk checks)
 */
TempWords = "\nTemp data cleared";
MemoryNote = "";
if (MemorySkipped > 0) {
	TempWords = "\nTemp data kept";
	mnAdvice = MemoryAdvice(MemorySkippedNeed, "Segmentation");
	MemoryNote = "\n \n" + RecordCount(MemorySkipped, "image was", "images were") + " too large for the memory ImageJ can use. The Temp data is kept\nso the rest can be segmented or saved later. " + mnAdvice;
}
endMsg = d2s(CellsSaved, 0) + " " + esNoun + " saved this run\n" + d2s(doneCount, 0) + "/" + d2s(RelPaths.length, 0) + " images separated" + RepeatedEnd + TempWords + CheckLine + FrameNote + SeriesNote + ZNote + MemoryNote;
endMsg = WithStepBefore(endMsg);
endMore = NothingToCheck();
EndOfRun("Segmentation complete", endMsg, "", endMore);
exit;


/* What the end-of-run window is told when Quality check, the step after this
 * one, would find nothing to show: noOptional, so it goes on to the measurements
 * alone. Quality check shows Individual Selections/, so that is a run of time
 * series, of FRAP series, or one that saved nothing. "" otherwise, and the
 * window offers both. BYTE-IDENTICAL in both macro 3s (verify.sh).
 */
function NothingToCheck() {
	ntcN = CountSelectionsUnder("Individual Selections/");
	if (ntcN > 0) return "";
	return ", noOptional: true";
}

/* THE ROI MANAGER WINDOW, OPENED BENEATH THE LOG: ImageJ opens it centred on
 * the screen, where it would stay through the saving pass.
 * This program is the only one that opens it, and it is left open
 * at the end, so every later program finds it here too.
 *
 * OPENED IN PLACE, NOT MOVED THERE. ImageJ builds the window at the point its
 * preferences keep under manager.loc, which it writes as the manager closes,
 * and centres it when there is none [read from the 1.54p RoiManager.showWindow
 * and Prefs.getLocation]. That point is set first, through call(), so
 * the window is first seen beneath the Log and opening it costs no eval. The
 * point is ImageJ's own memory of where this window was, which every close
 * rewrites anyway, so it is left set. ImageJ takes it only inside the usable
 * screen, and centres the window as before anywhere else.
 *
 * Beneath the Log where PlaceLogWindow puts it, from the same numbers, not from
 * the Log itself: at the start of a run nothing has printed, so there is usually
 * no Log yet to measure. 8 px below it, the gap the Log keeps from the toolbar.
 * Called after RaiseMainWindow, which measures the toolbar (MainWindowH).
 *
 * ONCE A SESSION, AND NEVER IN A LOOP. A manager already open is moved, by an
 * eval, only when this session has not placed it or the place has changed (the
 * toolbar or the screen). Its position cannot be read without an eval -
 * RoiManager's toString gives its count, not its bounds, so FrameBounds cannot
 * parse it [TESTED] - so the skip is a Java system property,
 * fluoromap.roimanager.placed, kept as PlaceLogWindow keeps the Log's. A manager
 * the operator has moved since stays where they put it.
 *
 * OUT OF BATCH MODE, as the call it replaced: opened inside batch mode the
 * manager is the hidden one, and the first image saves no cells [rulebook, ROI
 * Manager].
 */
function OpenRoiManagerBelowLog() {
	//PlaceLogWindow's top and height for the Log, as the whole numbers it asks for
	orlTop = screenHeight * 0.12;
	if (MainWindowH > 0) orlTop = MainWindowH + 8;
	orlH = screenHeight * 0.18;
	orlY = parseInt(d2s(orlTop, 0)) + parseInt(d2s(orlH, 0)) + 8;
	orlAt = "0," + d2s(orlY, 0);
	if (!isOpen("ROI Manager")) {
		//Assigned: a bare call() prints its result [rulebook, The parser]
		orlOld = call("ij.Prefs.set", "manager.loc", orlAt);
		run("ROI Manager...");
	} else {
		orlKept = call("java.lang.System.getProperty", "fluoromap.roimanager.placed", "");
		if (orlKept == orlAt) return;
		orlJS = "var f = WindowManager.getFrame('ROI Manager');"
			+ " if (f != null) f.setLocation(0, " + d2s(orlY, 0) + "); '';";
		orlOut = eval("script", orlJS);
	}
	orlOld = call("java.lang.System.setProperty", "fluoromap.roimanager.placed", orlAt);
}

/* THE MEMORY SEGMENTATION NEEDS FOR ONE IMAGE, in bytes, from the TIFFs'
 * headers (TiffDims, TiffBytes), -1 when the image's does not read (the
 * memory and disk checks): snCopies whole copies of the image, which Cell
 * separation opens once and Draw ROIs twice (Reference Image and Original
 * Image), its frame masks snFrames when that file is on disk, its two cell
 * masks and a screen's picture of one plane, and, keeping z, its prepared z
 * stack, each at NEED_SEG_OPEN; then one selection cut at a time, a box up to
 * SEG_CUT_SHARE of the image and its stack, at NEED_SEG_CUT. Each counted as
 * the heap holds its arrays: an image's at its plane (HeapScale), a box's at
 * its plane, the cell masks at a byte a pixel and the picture at an int.
 * Byte-identical in both segmentation programs.
 */
function SegmentationNeedBytes(snCopies, snFrames) {
	snDims = TiffDims(path);
	if (snDims == "") return -1;
	snP = split(snDims, "|");
	if (snP.length < 6) return -1;
	snPlane = parseFloat(snP[0]) * parseFloat(snP[1]);
	snField = snPlane * parseFloat(snP[2]) * parseFloat(snP[3]) * parseFloat(snP[4]) * parseFloat(snP[5]);
	if (isNaN(snField)) return -1;
	snArr = TiffPlaneBytes(path);
	snMasks = 2 * HeapArrayBytes(snPlane) + HeapArrayBytes(4 * snPlane);
	if (snFrames != "") {
		if (File.exists(snFrames)) {
			snFm = TiffBytes(snFrames);
			if (snFm > 0) snMasks = snMasks + snFm * HeapScale(TiffPlaneBytes(snFrames));
		}
	}
	snKept = 0;
	snKeptArr = 0;
	if (KeepZ) {
		snImg = ConditionFolder + "Temp/Prepared images/" + ImageName;
		for (sn = 0; sn < KeptImages.length; sn++) {
			if (lengthOf(KeptImages[sn]) != lengthOf(snImg)) continue;
			if (!startsWith(KeptImages[sn], snImg)) continue;
			if (!File.exists(FilePath + KeptStacks[sn])) continue;
			snKept = TiffBytes(FilePath + KeptStacks[sn]);
			snKeptArr = TiffPlaneBytes(FilePath + KeptStacks[sn]);
		}
		if (snKept < 0) snKept = 0;
	}
	snOpen = snCopies * snField * HeapScale(snArr) + snMasks + snKept * HeapScale(snKeptArr);
	snCut = snField * HeapScale(SEG_CUT_SHARE * snArr) + snKept * HeapScale(SEG_CUT_SHARE * snKeptArr);
	snOut = NEED_SEG_OPEN * snOpen + NEED_SEG_CUT * SEG_CUT_SHARE * snCut;
	return snOut;
}

/* THE DISK SEGMENTATION WRITES (the memory and disk checks), asked before
 * the pass: each image left to do, its selections at most its pixels and,
 * keeping z, its z stack's, plus a gigabyte spare, against the free space on
 * the drive holding the experiment. A bound, since the cells cover part of
 * each image and a selection is saved compressed, so short space is asked,
 * never refused: Stop, or sdGo. A repeat goes on: no one is there to answer.
 * Byte-identical in both segmentation programs.
 */
function SegmentationDiskCheck(sdGo) {
	sdNeed = 0;
	for (sd = 0; sd < RelPaths.length; sd++) {
		if (Analyzed[sd] == 1) continue;
		sdCut = lastIndexOf(RelPaths[sd], "/") + 1;
		sdCond = substring(RelPaths[sd], 0, sdCut);
		sdName = substring(RelPaths[sd], sdCut);
		sdImage = FilePath + sdCond + "Temp/Images/" + sdName;
		if (!File.exists(sdImage)) continue;
		sdNeed = sdNeed + File.length(sdImage);
		if (!KeepZ) continue;
		sdImg = sdCond + "Temp/Prepared images/" + sdName;
		for (sk = 0; sk < KeptImages.length; sk++) {
			if (lengthOf(KeptImages[sk]) != lengthOf(sdImg)) continue;
			if (!startsWith(KeptImages[sk], sdImg)) continue;
			if (File.exists(FilePath + KeptStacks[sk])) sdNeed = sdNeed + File.length(FilePath + KeptStacks[sk]);
		}
	}
	if (sdNeed <= 0) return;
	sdFree = DiskFreeBytes(FilePath);
	if (sdFree < 0) return;
	sdNeed = sdNeed + 1073741824;
	if (sdNeed <= sdFree) return;
	sdRepeat = RepeatValue("source");
	if (sdRepeat != "") return;
	sdStop = getBoolean("There may not be enough disk space for the selections.\n \n"
		+ "They need up to about " + BytesWords(sdNeed) + ", and the drive holding the experiment\n"
		+ "has " + BytesWords(sdFree) + " free:\n" + FilePath + "\n \n"
		+ "The selections are usually smaller, since the cells cover only part of\n"
		+ "each image. Nothing has been saved yet.", "Stop", sdGo);
	if (sdStop) exit("Stopped before saving any selection. Free some space on the drive\nholding the experiment and start this program again.");
}

/////////////////////////// file opener /////////////////////////////
/* TWO PASSES AFTER SEPARATE BY HAND: on a large set the
 * wait between images is mostly each image's save, 8 s an image keeping z.
 *
 * THE DRAWING PASS serves each image neither saved nor drawn on the paint
 * screen, in the list's order (DrawCuts). When the operator answers Save
 * outlines, the cut layer the brush painted is kept in the condition's
 * Temp/Drawn cuts/ (KeepCutLayer), a drawn line goes in the progress file, and the
 * next image comes up at once. Save no outlines saves nothing from the image,
 * so it is finished there.
 *
 * THE SAVING PASS (SaveDrawnImages) then saves every image drawn and not yet
 * saved, with no screen and no one needed: the image, its masks and its z
 * stack are on disk, and the cut layer was the one thing only on screen. The
 * cells, their frame outlines, their 3D twins, the field background and the
 * cell position map come out byte for byte as a save at the image wrote them.
 *
 * SEPARATE AUTOMATICALLY has no screen, so each image is saved as it is
 * served, in one pass, as ever. Images drawn by hand in an earlier sitting are
 * still saved from their cuts, in the saving pass.
 */
function FileOpener() {
	foShown = 0;
	for (imgIndex = 0; imgIndex < RelPaths.length; imgIndex++) {
		/* The progress line, on the no-screen path alone: there nothing comes on
		 * screen from the start window to the end-of-run window, and a blank
		 * screen through a long pass cannot be told from a hung run. The paint
		 * screen carries its own count (SeparationScreen), and a Log beside it
		 * would only cover the picture.
		 *
		 * imgIndex is the count of entries already disposed of, and those done
		 * on a resume count, as in Image processing's loop: reported at the head
		 * of the body, before the continue, so a resumed run still reaches 100%.
		 * The last entry is reported after the loop.
		 */
		if (SeparationAuto) foShown = ReportProgressStep(imgIndex, RelPaths.length, foShown, "Segmentation", "segmented");
		if (Analyzed[imgIndex] == 1) continue;
		//Drawn in an earlier sitting: saved in the saving pass
		if (Drawn[imgIndex] == 1) continue;

		SeparationEntryPaths(imgIndex);
		foFits = SeparationEntryFits();
		if (foFits == 0) continue;

		/* open() must never run out of batch mode: it would create a real
		 * window titled with the actual filename before rename() can hide it,
		 * a blinding leak. Nothing in this loop leaves batch mode, because Save
		 * does not leave it, so this re-assert is a guard.
		 */
		setBatchMode(true);

		//The paint screen draws on the image and its mask alone
		if (!SeparationAuto) {
			OpenSeparationImage(0);
			DrawCuts();
			continue;
		}

		OpenSeparationImage(1);
		/* The outlines the field background is taken outside of, kept from the
		 * same mask before anything removes an object from it: the size cutoff
		 * drops an object from the cells, not its light from the field.
		 */
		selectImage("Cell Mask");
		run("Select None");
		run("Duplicate...", "title=[Background Mask]");
		selectImage("Cell Mask");
		ClearImage = 0;
		SegmentAutomatic();
		SaveSeparatedImage();
		ImagesProcessed++;

		// Recorded only after Save() returns. A crash before this point re-serves the image.
		File.append(imgIndex + "," + RelPath, ProgressPath);
		Analyzed[imgIndex] = 1;
	}
	//The last entry, once the loop has disposed of it; at 100% this closes the Log
	if (SeparationAuto) foShown = ReportProgressStep(RelPaths.length, RelPaths.length, foShown, "Segmentation", "segmented");
	SaveDrawnImages();
}

/* The globals one entry of the image list is served with, in either pass: its
 * name and condition, the folders its image and masks come from and its
 * selections go to, and the counter its screen shows.
 */
function SeparationEntryPaths(sepIndex) {
	RelPath = RelPaths[sepIndex];
	sepCut = lastIndexOf(RelPath, "/") + 1;
	ConditionFolder = substring(RelPath, 0, sepCut);
	ImageName = substring(RelPath, sepCut);

	ProcessingPath = FilePath + ConditionFolder;
	TempFolder = ProcessingPath + "Temp/";
	BaseImageFolder = TempFolder + "Images/";
	OutlinesFolder = TempFolder + "Outlines/";
	//The selections go to the condition's folder in _FluoroMAP Results;
	//ProcessingPath stays the raw condition, whose Temp/ the images come from
	sepRoot = ResultsRoot();
	IndividualSelectionFolder = sepRoot + ConditionFolder + "Individual Selections/";
	FrameOutlinesFolder = TempFolder + "Frame outlines/";
	TimecourseSelectionFolder = sepRoot + ConditionFolder + "Timecourse Selections/";
	path = BaseImageFolder + ImageName;
	OutlinePath = OutlinesFolder + ImageName;
	FramePath = FrameOutlinesFolder + ImageName;

	ProgressCurrent = sepIndex + 1;
}

/* TOO LARGE TO SEGMENT IN WHAT THIS IMAGEJ CAN USE (the memory and disk
 * checks): opened, it would end the run on that line with no word of why.
 * Judged from the TIFFs' headers before anything opens, in either pass. 0
 * leaves the image to segment or to save, not marked done, so a run with more
 * memory resumes on it; the Temp data is then kept for it (FileCleanup is not
 * run). No comma in the reason: CsvSafe makes one "_"
 */
function SeparationEntryFits() {
	sefNeed = SegmentationNeedBytes(1, FramePath);
	if (sefNeed <= 0) return 1;
	sefFits = MemoryFits(sefNeed);
	if (sefFits != 0) return 1;
	MemorySkipped++;
	if (sefNeed > MemorySkippedNeed) MemorySkippedNeed = sefNeed;
	sefSafe = CsvSafe(ImageName);
	sefRow = sefSafe + ",Cell separation,Too large for the memory ImageJ can use: it needs about " + BytesWords(sefNeed) + " and ImageJ can use " + BytesWords(MemoryHave);
	EnsureDocCsvHeader("Skipped images - processing.csv", "Filename,Stage,Reason");
	AppendDocRow("Skipped images - processing.csv", sefRow);
	return 0;
}

/* The entry's image as "Original Image" and its cell mask as "Cell Mask",
 * checked, and with osiFrames 1 its per-frame masks as "Frame Masks" when
 * Image processing wrote them (FrameCount, 0 when it did not). The paint screen
 * needs no frame masks: the cuts reach them in the saving pass.
 */
function OpenSeparationImage(osiFrames) {
	open(path);
	rename("Original Image");

	/* AN ASSERTION, a backstop behind Image processing's: Setup flattens
	 * every z stack, and Image processing refuses one it missed, so a stack
	 * arriving here means an image bypassed that stage entirely.
	 * Indexed, not named. This macro is blinded on a shuffled manifest, and
	 * an aborted run is still a run whose remaining images have to be judged
	 * without knowing which is which. The manifest CSV in the Documentation
	 * folder maps the index back to a path afterwards.
	 */
	zWhich = "image " + d2s(imgIndex, 0) + " on the image list";
	zAdvice = "Then re-run Image processing, and start this program over.";
	/* ⚠ THE Z AXIS ONLY - a time axis is legitimate here: Setup joins
	 * series and Image processing masks them, so refusing frames would
	 * refuse the output of the stage upstream.
	 */
	getDimensions(foW, foH, foC, foZ, foT);
	if (foZ > 1) RejectZStack(zWhich, zAdvice);
	//Set beside the guard that reads the same dimensions, so the two cannot
	//disagree about the image they describe. See its declaration for why this
	//is not FrameCount.
	SeriesFrames = foT;

	/* The per-frame masks, when Image processing wrote them. Their ABSENCE
	 * is the projection-only signal - Image processing writes them only on
	 * the per-frame route - so this is a test for the file rather than a
	 * flag threaded between two macros that could disagree.
	 */
	FrameCount = 0;
	if (osiFrames == 1) {
		if (foT > 1) {
			if (File.exists(FramePath)) {
				open(FramePath);
				rename("Frame Masks");
				getDimensions(fmW, fmH, fmC, fmZ, fmT);
				FrameCount = fmC * fmZ * fmT;
				/* The stack has to describe the same series. A mismatch means
				 * the two files were written by different runs, and the outlines
				 * would be attached to the wrong frames - silently, since every
				 * frame would still get one.
				 */
				if (FrameCount != foT) exit("The per-frame outline stack does not match its image:\n"
					+ "image " + d2s(imgIndex, 0) + " on the image list" + "\n \n"
					+ RecordCount(FrameCount, "outline frame", "outline frames") + " against " + RecordCount(foT, "image frame", "image frames") + ".\n \n"
					+ "Re-run Image processing for this condition, then start this\nprogram over.");
				if (fmT != FrameCount) Stack.setDimensions(1, 1, FrameCount);
				selectImage("Original Image");
			}
		}
	}

	/* Built from the measurement image, before the outline image is opened.
	 * channelPosition describes whichever image was current when it was
	 * built, and every ActualChannel call in this macro addresses "Original
	 * Image" - so it must be built here and not re-built afterwards.
	 *
	 * Macro 2 wrote this file from a source that may have had unused
	 * channels dropped, so the config's channel numbers are not slice
	 * indices. The labels are the only record of which is which.
	 */
	EnsureChannelLabels(ChannelsDetected);

	//The cell mask, checked before anything draws from it
	OpenCellMask();
}

/* ONE IMAGE ON THE PAINT SCREEN, in the drawing pass (SegmentScreen).
 *
 * SAVE OUTLINES keeps the cut layer (KeepCutLayer) and writes the drawn line
 * after it, so a line never names a cut layer that is not on disk, and a run
 * stopped before it serves the image again.
 *
 * SAVE NO OUTLINES saves no cell from the image, so it is finished here, as it
 * was: its mask cleared, no cells found, and Save, which saves none and clears
 * what an interrupted earlier attempt at the image left. No field background
 * and no z stack, as before, and then its saved line.
 */
function DrawCuts() {
	ClearImage = 0;
	SegmentScreen();
	if (ClearImage == 1) {
		SegmentCut();
		KeptOpen = 0;
		Save();
		ImagesProcessed++;
		// Recorded only after Save() returns. A crash before this point re-serves the image.
		File.append(imgIndex + "," + RelPath, ProgressPath);
		Analyzed[imgIndex] = 1;
		return;
	}
	/* The window opened at the top of the file, still there, or the saving pass
	 * would stop on its first image long after the window was closed: asked here,
	 * on the image it was closed during, as before. It cannot be reopened from
	 * here: inside batch mode it opens hidden.
	 */
	if (!isOpen("ROI Manager")) exit("The ROI Manager window was closed during this image:\n"
		+ "image " + d2s(imgIndex, 0) + " on the image list" + "\n \n"
		+ "Its selections cannot be saved without it. Nothing has been saved for this\n"
		+ "image, so starting this program over resumes on it.");
	KeepCutLayer();
	//The image and its mask, which the saving pass opens again
	close("*");
	File.append("drawn," + d2s(imgIndex, 0) + "," + RelPath, ProgressPath);
	Drawn[imgIndex] = 1;
}

/* THE OPERATOR'S CUTS, KEPT: "Cut Mask", the cut layer as the brush left it
 * (255 wherever paint went, which was only on the mask), saved as a ZIP where
 * DrawnAnswerPath says, the condition's Temp/Drawn cuts/. The saving pass opens it
 * as "Cut Mask" again, and ApplyCuts subtracts it from the mask and every frame
 * mask as it did at the screen: 1 to 12 KB an image, in 2 to 50 ms, and the
 * cells come out byte for byte the same. Closes the cut layer.
 */
function KeepCutLayer() {
	kclDir = TempFolder + DRAWN_FOLDER;
	if (!File.isDirectory(kclDir)) File.makeDirectory(kclDir);
	kclPath = DrawnAnswerPath(RelPath);
	selectImage("Cut Mask");
	kclW = getWidth();
	kclH = getHeight();
	saveAs("ZIP", kclPath);
	close();
	/* Read back before the drawn line is written (KeptAnswerReads). One that
	 * does not is deleted, so a resume serves the image again. The stop names
	 * the index alone: the run is blinded.
	 */
	kclOk = KeptAnswerReads(kclPath, kclW, kclH, -1);
	if (kclOk == 0) {
		DeleteIfExists(kclPath);
		exit("The cuts painted on this image could not be saved:\n"
			+ "image " + d2s(imgIndex, 0) + " on the image list" + "\n \n"
			+ "Nothing has been saved for this image, so starting this program over\n"
			+ "resumes on it. If the drive holding the experiment is full, free some\nspace first.");
	}
}

/* THE SAVING PASS: every image drawn and not yet saved, after the last one is
 * drawn, each as the drawing pass once saved it at the image (SaveDrawnImage),
 * then its saved line in the progress file, after Save returns, as ever. A run
 * stopped here keeps every drawing, and a resume saves the image it was on
 * again from the start (Save clears what an interrupted attempt left).
 *
 * No screen and no one needed: a progress readout in the Log
 * (ReportProgressStep), which counts and names no image, so the run stays
 * blinded. In a repeat, the progress window's row says the step is running
 * again (RepeatPostNow).
 */
function SaveDrawnImages() {
	sdiTotal = 0;
	for (sdi = 0; sdi < RelPaths.length; sdi++) {
		if (Analyzed[sdi] == 1) continue;
		if (Drawn[sdi] == 1) sdiTotal++;
	}
	if (sdiTotal == 0) return;
	RepeatPostNow("running|save the selections");
	sdiSeen = 0;
	sdiShown = 0;
	for (imgIndex = 0; imgIndex < RelPaths.length; imgIndex++) {
		if (Analyzed[imgIndex] == 1) continue;
		if (Drawn[imgIndex] != 1) continue;
		sdiShown = ReportProgressStep(sdiSeen, sdiTotal, sdiShown, "Saving the selections", "saved");
		sdiSeen++;
		SeparationEntryPaths(imgIndex);
		sdiFits = SeparationEntryFits();
		if (sdiFits == 0) continue;
		SaveDrawnImage();
		ImagesProcessed++;
		// Recorded only after Save() returns. A crash before this point saves the image again.
		File.append(d2s(imgIndex, 0) + "," + RelPath, ProgressPath);
		Analyzed[imgIndex] = 1;
	}
	//The last image, once saved: at 100% this closes the Log
	sdiShown = ReportProgressStep(sdiTotal, sdiTotal, sdiShown, "Saving the selections", "saved");
}

/* One drawn image saved, with no screen: its image, frame masks and mask
 * opened as the drawing pass's screen once had them, the outlines the field
 * background is taken outside of kept from the mask before any cut,
 * then its kept cut layer as "Cut Mask", which SegmentCut applies
 * before the cells are found, as it did at the screen.
 */
function SaveDrawnImage() {
	setBatchMode(true);
	sdgPath = DrawnAnswerPath(RelPath);
	//Missing or damaged since it was kept: deleted, so a resume cuts the image again
	sdgReads = KeptAnswerReads(sdgPath, -1, -1, -1);
	if (sdgReads == 0) {
		DeleteIfExists(sdgPath);
		exit("The cuts kept for this image are missing or damaged:\n"
			+ "image " + d2s(imgIndex, 0) + " on the image " + "list\n \n"
			+ "Start this program over. It shows you that image to cut again, then saves\nit with the rest.");
	}
	OpenSeparationImage(1);
	selectImage("Cell Mask");
	run("Select None");
	run("Duplicate...", "title=[Background Mask]");
	open(sdgPath);
	rename("Cut Mask");
	//The layer the brush painted on this mask: 8-bit, and the mask's size
	sdgW = getWidth();
	sdgH = getHeight();
	sdgDepth = bitDepth();
	selectImage("Cell Mask");
	sdgFits = 1;
	if (sdgDepth != 8) sdgFits = 0;
	if (sdgW != getWidth()) sdgFits = 0;
	if (sdgH != getHeight()) sdgFits = 0;
	if (sdgFits == 0) exit("The cuts kept for this image do not fit its mask:\n"
		+ "image " + d2s(imgIndex, 0) + " on the image list" + "\n \n"
		+ "Re-run Image processing for this condition, then start this program over.");
	ClearImage = 0;
	SegmentCut();
	SaveSeparatedImage();
}

/* AN IMAGE'S CELLS SAVED, once SegmentCut or SegmentAutomatic has found them
 * in the ROI Manager. Original Image and "Background Mask" are open, and Frame
 * Masks when Image processing wrote them.
 */
function SaveSeparatedImage() {
	/* THE FIELD BACKGROUND, recorded on Original Image after the cuts and
	 * before Save duplicates every cell from it, so each crop carries it
	 * [TESTED]. Pixels are not changed. Not on a discarded image,
	 * which saves no cells.
	 */
	if (ClearImage != 1) {
		selectImage("Original Image");
		fbCond = ConditionFolder;
		if (endsWith(fbCond, "/")) fbCond = substring(fbCond, 0, lengthOf(fbCond) - 1);
		fbFlag = RecordFieldBackground(ImageName, fbCond, "Background Mask");
		StampSelectionKind(SegmentedOutline);
	}
	//The field's prepared stack, for Save to cut every cell through as well
	KeptOpen = 0;
	if (KeepZ) {
		if (ClearImage != 1) {
			if (SeriesFrames > 1) OpenKeptSeries();
			else OpenKeptStack();
		}
	}
	/* THE Z STACK'S FIELD BACKGROUND, on the stack every 3D selection is cut
	 * from, outside the same outlines and margin as the field's,
	 * pooled over the planes. A series' stack has recorded
	 * its own already, a frame at a time, as OpenKeptSeries opened it.
	 */
	if (KeptOpen == 1) {
		if (SeriesFrames <= 1) RecordStackBackground("Background Mask");
	}
	close("Background Mask");
	Save();
}


/////////////////////////// segmentation functions /////////////////////////////
/* The cell mask Image processing wrote, opened as "Cell Mask" and checked before
 * anything draws from it. Every stop names the manifest index, not the file:
 * this macro is blinded.
 *
 * BINARY, or nothing downstream means what it says. The outline is traced from
 * its foreground, the brush paints only where it is 255, and the cells are found
 * in it. An outline image from an older Image processing run is
 * a 16-bit composite, refused here with this message rather than reaching Create
 * Selection and stopping with ImageJ's.
 *
 * THE SIZE OF THE IMAGE THE CELLS ARE CROPPED FROM, or Save crops every cell from
 * the wrong place with nothing to say so.
 *
 * CALIBRATED, with CellSize derived here and not later, because the screen draws
 * the size disc at CellSize. The config carries microns only.
 *
 * ⚠ this macro had no calibration handling at all before the micron port,
 * because it read a pixel area straight from the config. It now needs one: an
 * uncalibrated outline TIFF reports a pixel size of 1, and the cutoff would
 * silently become CellSizeUm2 pixels - about a hundredth of the intended area at
 * a typical objective, which passes debris as cells rather than failing. Setup
 * refuses to start without a scale and macro 2 skips any image lacking one, so
 * reaching this is a broken TIFF rather than a normal path - it exits rather than
 * guessing.
 */
function OpenCellMask() {
	open(OutlinePath);
	rename("Cell Mask");
	run("Select None");
	getDimensions(ocmW, ocmH, ocmC, ocmZ, ocmT);
	ocmBinary = true;
	if (bitDepth() != 8) ocmBinary = false;
	if (ocmC * ocmZ * ocmT != 1) ocmBinary = false;
	if (ocmBinary) {
		getHistogram(ocmVals, ocmCounts, 256);
		ocmZero = ocmCounts[0];
		ocmFull = ocmCounts[255];
		if (ocmZero + ocmFull != ocmW * ocmH) ocmBinary = false;
	}
	if (!ocmBinary) exit("This outline image is not a black and white mask:\n"
		+ "image " + d2s(imgIndex, 0) + " on the image list" + "\n \n"
		+ "Outlines written by an older Image processing are colored composites.\n"
		+ "Re-run Image processing for this condition, then start this\nprogram over.");

	selectImage("Original Image");
	ocmImgW = getWidth();
	ocmImgH = getHeight();
	selectImage("Cell Mask");
	//Nested, not &&: the rulebook records that && does not short-circuit
	ocmFits = false;
	if (ocmImgW == ocmW) {
		if (ocmImgH == ocmH) ocmFits = true;
	}
	if (!ocmFits) exit("This outline image is not the size of its image:\n"
		+ "image " + d2s(imgIndex, 0) + " on the image list" + "\n \n"
		+ d2s(ocmW, 0) + " x " + d2s(ocmH, 0) + " against " + d2s(ocmImgW, 0) + " x " + d2s(ocmImgH, 0) + ".\n"
		+ "Re-run Image processing for this condition, then start this\nprogram over.");

	getPixelSize(csUnit, csPw, csPh);
	//"pixels", plural, is what an uncalibrated image reports [TESTED, rulebook].
	//Testing only the singular lets one through as calibrated.
	csCal = true;
	if (csUnit == "pixel") csCal = false;
	if (csUnit == "pixels") csCal = false;
	if (csUnit == "") csCal = false;
	if (csPw <= 0) csCal = false;
	if (csPh <= 0) csCal = false;
	if (!csCal) exit("This outline image has no pixel size:\n"
		+ "image " + d2s(imgIndex, 0) + " on the image " + "list\n \n"
		+ "The size cutoff is in microns and cannot be applied\n"
		+ "without one. Re-run Image processing for this condition.");
	csPxArea = csPw * csPh;
	CellSize = round(CellSizeUm2 / csPxArea);
	if (CellSize < 1) CellSize = 1;
}

/* THE PAINT SCREEN. The operator paints on the channels Image processing chose to
 * show, with the outline drawn on them, using FluoroMAP's brush, and the cells are
 * found in what the cuts leave of the mask.
 *
 * NO TOOLBAR TOOL IS INVOLVED. The brush is attached to this one window in place
 * of the window's own mouse handling, so whatever tool is selected does nothing
 * here, and nothing is pinned, selected or restored.
 *
 * BATCH MODE IS NEVER LEFT. The screen is shown with setBatchMode("show") and
 * hidden again with "hide", and Save stays in batch mode too. The marks on the
 * picture are burned into its pixels; see BuildSeparationView.
 *
 * THE WINDOW BESIDE IT IS BUTTONS.
 * SeparationWindow in "Thresholding windows.js" builds
 * it and SeparationScreen hands it the spec. Two buttons answer it: Save
 * outlines, and Save no outlines. Closing it stops the macro, as Cancel on the
 * dialog did.
 *
 * BRIGHTNESS AND PAINT COLOR ARE LIVE, AND KEEP THE CUTS. Both are the brush's,
 * on the picture on screen: a brightness press has it scale the picture as
 * drawn (brighten), a color has it redraw the strokes (recolor), and both put
 * the strokes back on top. Nothing goes dimmer than the picture as drawn.
 * The picture is always drawn at the stretch; a step
 * carried from the last image is put on it as the window opens. Drawing the
 * image again on either change would throw the strokes away.
 *
 * THE PICTURE IS CLOSED HERE. The cut layer ("Cut Mask") and the mask ("Cell
 * Mask") are left open, with ClearImage set from the button: the drawing pass
 * keeps the cut layer (KeepCutLayer), or, after Save no outlines, SegmentCut
 * finds no cells in the cleared mask. The cuts reach the mask in the saving
 * pass (SegmentCut), from the kept layer.
 */
function SegmentScreen() {
	sgDark = BrightPressDarker();
	sgMost = BrightPressMost();
	sgPaint = BuildSeparationView();
	sgViewID = getImageID();
	selectImage("Cell Mask");
	sgMaskID = getImageID();
	/* The cut layer, and it IS the cut mask. The brush writes 255 into it
	 * wherever it paints and nothing else ever writes it, so after the screen
	 * there is nothing to compare or threshold.
	 */
	newImage("Cut Mask", "8-bit black", getWidth(), getHeight(), 1);
	sgCutID = getImageID();

	selectImage(sgViewID);
	PreviewPark();
	setBatchMode("show");
	PlaceWorkImage();
	/* ATTACH AS SOON AS THE CANVAS EXISTS, NOT AFTER A FIXED WAIT.
	 *
	 * Between setBatchMode("show") and the brush arriving, this window is an
	 * ordinary ImageJ window with its own mouse handling, and whatever tool
	 * the toolbar holds acts on it - the operator could drag a rectangle onto
	 * the picture before the window beside it appeared. A fixed wait(300) is a constant
	 * not a measured minimum, and it is not even the
	 * larger half of the gap: each BrushCall then evaluated the whole brush
	 * file in a fresh script engine, measured at 100-350 ms, so the real
	 * exposure was nearer 400-650 ms. The engine is kept for the session now
	 * (KeptScriptCall), so after a run's first call the attach is one line.
	 *
	 * Polling for the canvas costs one small eval rather than one file-sized
	 * one. If it never appears, this falls through and attach answers
	 * "no canvas", which the guard below already reports properly.
	 */
	WaitForCanvas(sgViewID);
	sgCall = "SeparationBrush.attach(" + d2s(sgViewID, 0) + ", " + d2s(sgMaskID, 0) + ", " + d2s(sgCutID, 0) + ", " + d2s(sgPaint, 0) + ");";
	sgAnswer = BrushCall(sgCall);
	/* Stopped rather than carried on without it. A paint screen on a window the
	 * brush is not on would let the selected tool act on the picture, and
	 * nothing the operator painted would be cut.
	 */
	if (sgAnswer != "attached") exit("The paintbrush could not be attached to this image:\n"
		+ "image " + d2s(imgIndex, 0) + " on the image list\n \nNothing has been saved for this " + "image, so starting "
		+ "this program\nover resumes on it.\n \nDetails for a bug report: [" + sgAnswer + ""
		+ "]");

	/* Whatever the selected tool managed to draw before the brush took the
	 * window. Polling shortens that interval but cannot close it - the attach
	 * itself is the slow part - so the last act of attaching is to throw away
	 * anything that landed during it. Without this a rectangle dragged in the
	 * gap stays on the picture for the whole paint screen, looking like a mark
	 * the operator made and cutting nothing.
	 */
	selectImage(sgViewID);
	run("Select None");

	sgOut = SeparationScreen(sgViewID, SepBrightness);
	sgLines = split(sgOut, "\n");
	//Each assigned first: a string a user function returns is not passed on
	//where it stands [rulebook, restrictions on a user function call]
	sgButton = GetStoredParameter(sgLines, "button");
	sgBright = GetStoredParameter(sgLines, "bright");
	sgColor = GetStoredParameter(sgLines, "color");
	sgFault = GetStoredParameter(sgLines, "fault");

	/* Closed, the window or the picture: the macro stops quietly, as Cancel on the
	 * dialog did. The
	 * brush comes off if its window is still there; with the picture closed it
	 * went with it. Nothing has been saved for this image, so a resume serves it.
	 */
	if (sgOut == "CANCEL") {
		if (isOpen(sgViewID)) {
			sgCall = "SeparationBrush.detach(" + d2s(sgViewID, 0) + ");";
			sgAnswer = BrushCall(sgCall);
		}
		exit;
	}

	sgCall = "SeparationBrush.detach(" + d2s(sgViewID, 0) + ");";
	sgAnswer = BrushCall(sgCall);
	if (sgAnswer != "detached") exit("The paintbrush could not be taken off this image, which usually\n"
		+ "means its window was closed before the paint screen was answered:\n"
		+ "image " + d2s(imgIndex, 0) + " on the image list\n \nNothing has been saved for this " + "image, so starting "
		+ "this program\nover resumes on it.\n \nDetails for a bug report: [" + sgAnswer + ""
		+ "]");
	selectImage(sgViewID);
	setBatchMode("hide");
	/* A listener's exception is swallowed by the event thread, so a stroke that
	 * failed part way would leave cuts missing with nothing on screen to say so.
	 * The brush records the first one, and it stops the run here: a fault in the
	 * brush, not in the painting. The image is not recorded as done, so a fixed
	 * brush resumes on it. A brightness or color press the brush could not carry
	 * out is the same kind of fault, and the window answers it as fault=.
	 */
	sgCall = "SeparationBrush.error(" + d2s(sgViewID, 0) + ");";
	sgAnswer = BrushCall(sgCall);
	if (sgAnswer == "") sgAnswer = sgFault;
	if (sgAnswer != "") exit("The paintbrush failed on this image, so its cuts may be incomplete:\n"
		+ "image " + d2s(imgIndex, 0) + " on the image list" + "\n \n"
		+ sgAnswer + "\n \n"
		+ "Nothing has been saved for this image.");
	close("Manual Cell Segmentation");

	/* The brightness and color left on screen hold for every later image. A step
	 * or index outside the lists keeps the setting as it was; the window cannot
	 * send one.
	 */
	sgN = parseInt(sgBright);
	if (!isNaN(sgN)) {
		if (sgN >= 0 - sgDark && sgN <= sgMost) SepBrightness = sgN;
	}
	sgNames = PaintColorNames();
	sgN = parseInt(sgColor);
	if (!isNaN(sgN)) {
		if (sgN >= 0 && sgN < sgNames.length) PaintChoice = sgNames[sgN];
	}
	//Decided here from the bound labels; an answer that matches neither stops
	//rather than saving or discarding by default
	ClearImage = 0;
	if (sgButton == SEG_DISCARD) {
		ClearImage = 1;
	} else {
		if (sgButton != SEG_DONE) exit("The paint screen gave an answer FluoroMAP cannot read:\n"
			+ "image " + d2s(imgIndex, 0) + " on the image list" + "\n \n" + sgOut);
	}
}

/* THE CELLS FOUND IN WHAT THE CUTS LEAVE OF THE MASK, into the ROI Manager:
 * after Save no outlines (ClearImage 1) the mask cleared, so none are, and
 * otherwise "Cut Mask" subtracted from it and from every frame mask
 * (ApplyCuts). "Cut Mask" is the layer the brush painted, kept from the screen
 * and opened again in the saving pass. Closes "Cut Mask" and "Cell Mask".
 */
function SegmentCut() {
	if (ClearImage == 1) {
		//Fills with the background color, pinned to black at the top of the file
		selectImage("Cell Mask");
		run("Select All");
		run("Clear");
		run("Select None");
	} else {
		/* The cuts reach the frames BEFORE the particles are found, so the
		 * projection the cells are numbered on and the frames their outlines come
		 * from have had the identical cut applied. Reversed, two cells the operator
		 * separated would still be one component in every frame.
		 */
		ApplyCuts();
	}
	if (isOpen("Cut Mask")) close("Cut Mask");

	/* The window opened at the top of the file, still there. Closed during the
	 * paint screen, the cells below would go to the hidden batch-mode manager and
	 * Save would find none of them, so the run stops before anything is recorded.
	 * It cannot be reopened from here: inside batch mode it opens hidden.
	 */
	if (!isOpen("ROI Manager")) exit("The ROI Manager window was closed during this image:\n"
		+ "image " + d2s(imgIndex, 0) + " on the image list" + "\n \n"
		+ "Its selections cannot be saved without it. Nothing has been saved for this\n"
		+ "image, so starting this program over resumes on it.");
	roiManager("reset");
	/* ONCE, on the projection, and never per frame. Analyze Particles numbers
	 * in scan order, so a per-frame call would renumber whenever a cell moved -
	 * "Cell 3" in frame 1 need not be "Cell 3" in frame 5. Identity comes from
	 * here and nowhere else. It also means the `stack` keyword that Analyze
	 * Particles needs to walk frames [TESTED] never enters.
	 */
	selectImage("Cell Mask");
	run("Select None");
	run("Analyze Particles...", "size=" + CellSize + "-infinity pixel add");
	close("Cell Mask");
}

/* Segment with no paint screen (SeparationAuto): every object of the mask as
 * Image processing split it, found as SegmentCut finds the painted ones - once,
 * on the projection, 8-connected, at the size cutoff - so the split lines,
 * which leave no two pieces 8-connected (Seeded split.groovy), part them.
 * Nothing is cut and nothing discarded here.
 */
function SegmentAutomatic() {
	if (!isOpen("ROI Manager")) exit("The ROI Manager window was closed during this image:\n"
		+ "image " + d2s(imgIndex, 0) + " on the image list" + "\n \n"
		+ "Its selections cannot be saved without it. Nothing has been saved for this\n"
		+ "image, so starting this program over resumes on it.");
	roiManager("reset");
	selectImage("Cell Mask");
	run("Select None");
	run("Analyze Particles...", "size=" + CellSize + "-infinity pixel add");
	close("Cell Mask");
}

/* The screen's picture, built hidden and titled "Manual Cell Segmentation": the
 * channels DuplicateViewChannels picks, as Image processing left them, with
 * every object's outline in its own colour (DrawCellColourOutlines) and the
 * size disc burned in. Returns the paint color for it, the
 * operator's choice or else magenta, and leaves it the current image. Always at
 * the ranges Image processing saved (below): the
 * window's brightness presses are the brush's, applied to this picture (see
 * SegmentScreen).
 *
 * EVERY CHANNEL KEEPS ITS COLOR. A LUT survives Duplicate and Z Project [TESTED,
 * rulebook], so this is the color Image processing gave each channel, or the one it
 * arrived with when that was Unchanged. Only the display range and the gamma
 * curve are set here, per channel.
 *
 * A SERIES IS PROJECTED, with no range and no `all`. A one-channel duplicate of
 * a c x t is not a hyperstack, so Z Project takes its time axis [TESTED],
 * and a composite c x 1 x t keeps its channels while t is taken [TESTED].
 * A stop= built from slices would truncate either to frame 1
 * [TESTED]. The mask was built from the same series, by projection
 * or by union, so the picture and the mask describe the same thing.
 *
 * RGB, because the paint has to be a color the picture is not. RGB Color bakes the
 * LUTs and the stretch into the pixels. It converts one channel IN PLACE and
 * makes a NEW window from a composite, leaving the composite as it was [TESTED, rulebook], so the two are
 * brought back to one RGB SepView before anything is drawn.
 *
 * THE MARKS ARE BURNED IN with Flatten. The brush paints over a burned outline
 * freely, and only on the mask's side of it.
 */
function BuildSeparationView() {
	bsvC = DuplicateViewChannels();
	rename("SepView");
	//Duplicate carries an overlay onto the copy, and Flatten would burn it in
	Overlay.remove;
	/* EACH CHANNEL AT THE RANGE IMAGE PROCESSING SAVED. The
	 * image was saved with each channel's range at the base taken from its own
	 * cells (Image processing's CellDisplayBase: the floor the background
	 * outside them, the ceiling inside them; on its max projection for a
	 * series), and Original Image is opened from that file, so its ranges are
	 * those. Read here, before a projection, and put back after it. An RGB
	 * source has no range to keep.
	 */
	bsvRGB = (bitDepth() == 24);
	getDimensions(bsvW, bsvH, bsvChans, bsvZ, bsvT);
	bsvLo = newArray(bsvChans);
	bsvHi = newArray(bsvChans);
	if (!bsvRGB) {
		for (bsvK = 0; bsvK < bsvChans; bsvK++) {
			if (bsvChans > 1) Stack.setChannel(bsvK + 1);
			getMinAndMax(bsvA, bsvB);
			bsvLo[bsvK] = bsvA;
			bsvHi[bsvK] = bsvB;
		}
	}
	//More planes than channels is a series. Not nSlices > 1, which on a
	//composite is true of a single frame.
	if (nSlices > bsvC) {
		run("Z Project...", "projection=[Max Intensity]");
		rename("SepProjected");
		close("SepView");
		selectImage("SepProjected");
		rename("SepView");
	}
	/* Put back, and shown through the display gamma every judging screen shows
	 * (autoBrightnessCurve): the saved file's LUT is straight. Not on brightfield, as there. The brush's presses
	 * then scale this picture (see SegmentScreen).
	 */
	if (!bsvRGB) {
		for (bsvK = 0; bsvK < bsvChans; bsvK++) {
			if (bsvChans > 1) Stack.setChannel(bsvK + 1);
			setMinAndMax(bsvLo[bsvK], bsvHi[bsvK]);
			bsvOrig = ViewChannelOrig[bsvK];
			if (ChannelIsBrightfield(bsvOrig) != 1) autoBrightnessCurve(0.5);
		}
		if (bsvChans > 1) {
			Stack.setChannel(1);
			Property.set("CompositeProjection", "Sum");
			Stack.setDisplayMode("composite");
		}
	}
	run("Select None");
	//"" until the operator picks, which PaintColorValue reads as magenta
	bsvPaint = PaintColorValue(PaintChoice);
	if (!bsvRGB) PaintSeparationView(bsvChans);
	if (bitDepth() != 24) exit("The channels shown made no color picture:\n"
		+ "image " + d2s(imgIndex, 0) + " on the image list");
	//Each object in its own colour: what the operator saves as separate cells
	DrawCellColourOutlines("Cell Mask", "SepView");
	DrawSizeDisc("SepView", CellSize);
	selectImage("SepView");
	run("Select None");
	bsvN0 = nImages;
	run("Flatten");
	if (nImages == bsvN0) exit("Flatten made no picture from the channels shown:\n"
		+ "image " + d2s(imgIndex, 0) + " on the image list");
	//Newest by index, not by assuming focus
	selectImage(nImages);
	rename("Manual Cell Segmentation");
	close("SepView");
	selectImage("Manual Cell Segmentation");
	run("Select None");
	return bsvPaint;
}

/* "SepView" PAINTED BY THE COMPOSITE RENDER (Composite render.groovy),
 * replacing the composite with the RGB picture the screen bakes:
 * the channels added without blowing out to yellow or white, where RGB Color
 * clipped each colour on its own. At the factor that brings the 99.5th
 * percentile inside the cell mask to full brightness with every channel at
 * press 0, read from the FluoroMAP.DisplayBase.Channel<N> stamps Image
 * processing put on the image. A channel with no stamp (an image saved before the stamps) takes its
 * range as it is. psvN is the channels shown.
 */
function PaintSeparationView(psvN) {
	selectImage("SepView");
	psvSrc = getImageID();
	psvW = getWidth();
	psvH = getHeight();
	psvZeroLo = newArray(psvN);
	psvZeroHi = newArray(psvN);
	psvNowLo = newArray(psvN);
	psvNowHi = newArray(psvN);
	psvStamps = newArray(psvN);
	selectImage("Original Image");
	for (psvK = 0; psvK < psvN; psvK++) {
		psvV = Property.get("FluoroMAP.DisplayBase.Channel" + ViewChannelOrig[psvK]);
		psvStamps[psvK] = psvV;
	}
	selectImage(psvSrc);
	for (psvK = 0; psvK < psvN; psvK++) {
		if (psvN > 1) Stack.setChannel(psvK + 1);
		getMinAndMax(psvA, psvB);
		psvNowLo[psvK] = psvA;
		psvNowHi[psvK] = psvB;
		psvZeroLo[psvK] = psvA;
		psvZeroHi[psvK] = psvB;
		psvParts = split(psvStamps[psvK], " ");
		if (psvParts.length == 2) {
			psvLo = parseFloat(psvParts[0]);
			psvHi = parseFloat(psvParts[1]);
			if (!isNaN(psvLo)) {
				if (!isNaN(psvHi)) {
					psvZeroLo[psvK] = psvLo;
					psvZeroHi[psvK] = psvHi;
				}
			}
		}
	}
	psvMask = 0;
	if (isOpen("Cell Mask")) {
		selectImage("Cell Mask");
		if (getWidth() == psvW && getHeight() == psvH) psvMask = getImageID();
	}
	SetSlotRanges(psvSrc, psvZeroLo, psvZeroHi, psvN);
	psvF = CompositeFactor(psvSrc, psvMask);
	SetSlotRanges(psvSrc, psvNowLo, psvNowHi, psvN);
	newImage("SepRGB", "RGB black", psvW, psvH, 1);
	psvView = getImageID();
	psvOut = CompositeRenderCall("into " + d2s(psvSrc, 0) + " " + d2s(psvView, 0) + " " + d2s(psvF, 9) + " 0");
	selectImage(psvSrc);
	close();
	selectImage(psvView);
	rename("SepView");
}

/* The channels both screens show, duplicated out of Original Image, or out of
 * its projection over time on a series, and left the
 * current image, untitled: every included channel it holds, or the cell marker
 * channel alone when fewer than two are (below). Returns the copy's channel
 * count, and leaves ViewChannelOrig naming the original channel behind each of
 * the copy's channels.
 *
 * WHOLE, THEN CUT DOWN. Duplicate takes no channel list: `channels=1,2,4`
 * returned channel 1 alone, with no error [OBSERVED, rulebook]. The
 * channels kept need not be contiguous. Delete Slice keeps every frame, LUT and label of the channels it
 * leaves [OBSERVED, rulebook]. Highest first, so no deletion moves a channel still
 * to be judged.
 *
 * NEVER CUT DOWN TO ONE. A composite cut to one channel kept its pixels and took a
 * deleted channel's LUT [OBSERVED, rulebook]. Fewer than two to keep takes the cell
 * marker path, which with one channel included is the same picture.
 */
function DuplicateViewChannels() {
	selectImage("Original Image");
	run("Select None");
	getDimensions(dvcW, dvcH, dvcC, dvcZ, dvcT);
	dvcKeep = newArray(dvcC);
	dvcOrig = newArray(dvcC);
	dvcKept = 0;
	for (dvcI = 0; dvcI < ChannelsDetected; dvcI++) {
		if (ChannelUsed[dvcI] != 1) continue;
		//ActualChannel returns the channel number itself when no label maps it
		dvcPos = ActualChannel(dvcI + 1);
		if (dvcPos > dvcC) continue;
		if (dvcKeep[dvcPos - 1] == 1) continue;
		dvcKeep[dvcPos - 1] = 1;
		dvcOrig[dvcPos - 1] = dvcI + 1;
		dvcKept++;
	}
	//ActualChannel: the config number is an original channel, not a slice index
	dvcMark = ActualChannel(CellMaskChannel);
	/* A SERIES IS PROJECTED FIRST, and the channels taken from the projection:
	 * a whole copy cut down and then projected held the series twice. Each
	 * channel's range is read off Original Image first and set on what is
	 * kept, as the copy carried it. Not an RGB series, nor a cell marker past
	 * the last slot, which keep the copy.
	 */
	dvcSeries = 0;
	if (dvcT > 1 && dvcZ == 1 && bitDepth() != 24) dvcSeries = 1;
	if (dvcKept < 2 && dvcMark > dvcC) dvcSeries = 0;
	if (dvcSeries == 1) {
		dvcLo = newArray(dvcC);
		dvcHi = newArray(dvcC);
		Stack.getPosition(dvcPc, dvcPz, dvcPt);
		for (dvcP = 1; dvcP <= dvcC; dvcP++) {
			if (dvcC > 1) Stack.setChannel(dvcP);
			getMinAndMax(dvcA, dvcB);
			dvcLo[dvcP - 1] = dvcA;
			dvcHi[dvcP - 1] = dvcB;
		}
		if (dvcC > 1) Stack.setPosition(dvcPc, dvcPz, dvcPt);
		//No range and no `all`: on a c x 1 x t this takes t and keeps the channels
		run("Z Project...", "projection=[Max Intensity]");
		dvcProj = getImageID();
	}
	if (dvcKept < 2) {
		ViewChannelOrig = newArray(1);
		ViewChannelOrig[0] = CellMaskChannel;
		run("Duplicate...", "duplicate channels=" + dvcMark);
		if (dvcSeries == 1) {
			dvcOne = getImageID();
			selectImage(dvcProj);
			close();
			selectImage(dvcOne);
			setMinAndMax(dvcLo[dvcMark - 1], dvcHi[dvcMark - 1]);
		}
		return 1;
	}
	//In slice order, which Delete Slice keeps
	ViewChannelOrig = newArray(dvcKept);
	dvcK = 0;
	for (dvcP = 1; dvcP <= dvcC; dvcP++) {
		if (dvcKeep[dvcP - 1] != 1) continue;
		ViewChannelOrig[dvcK] = dvcOrig[dvcP - 1];
		dvcK++;
	}
	if (dvcSeries == 0) run("Duplicate...", "duplicate");
	for (dvcP = dvcC; dvcP >= 1; dvcP--) {
		if (dvcKeep[dvcP - 1] == 1) continue;
		Stack.setChannel(dvcP);
		run("Delete Slice", "delete=channel");
	}
	if (dvcSeries == 1) {
		dvcK = 0;
		for (dvcP = 1; dvcP <= dvcC; dvcP++) {
			if (dvcKeep[dvcP - 1] != 1) continue;
			dvcK++;
			Stack.setChannel(dvcK);
			setMinAndMax(dvcLo[dvcP - 1], dvcHi[dvcP - 1]);
		}
		Stack.setChannel(1);
	}
	return dvcKept;
}

/* The colors the operator can paint in. Bright hues only: not black, white or
 * yellow (see PAINT_MAGENTA), and not blue, which over the dim parts of a cell is
 * nearly as hard to see as black.
 */
function PaintColorNames() {
	return newArray("Magenta", "Green", "Cyan", "Red", "Orange");
}

//A name from PaintColorNames as the value attach takes. Anything else is magenta.
function PaintColorValue(pcvName) {
	if (pcvName == "Green")  return PAINT_GREEN;
	if (pcvName == "Cyan")   return PAINT_CYAN;
	if (pcvName == "Red")    return PAINT_RED;
	if (pcvName == "Orange") return PAINT_ORANGE;
	return PAINT_MAGENTA;
}

/* The paint screen's presses as the brush's factors, darkest first: press p
 * shows the picture as drawn times 1 / BrightPressStep^p, which on a stretched
 * picture narrows (p > 0) or widens (p < 0) its top as BrightPressRange does,
 * short of clipping. The picture is an RGB, baked, so ImageJ's Auto cannot be
 * put on it, and its press 1 is the first narrowing, not Auto's (Known gaps).
 */
function SeparationFactors() {
	sfDark = BrightPressDarker();
	sfMost = BrightPressMost();
	sfStep = BrightPressStep();
	sfOut = newArray(sfDark + sfMost + 1);
	for (sfP = 0 - sfDark; sfP <= sfMost; sfP++) sfOut[sfP + sfDark] = pow(sfStep, sfP);
	return sfOut;
}

/* THE BRIGHTNESS PRESSES (the Smart settings presses, on every screen that has them).
 * A press is a whole number. Press 0 is the pipeline's stretch. Press 1 is
 * ImageJ's own Auto when its floor is lower, since narrowing the top never
 * reaches a dim cell under the stretch's knee. Every press after narrows the
 * top on that floor to BrightPressStep of the one before, for BrightPressMost
 * presses. A negative press widens the top on press 0's floor, down to
 * BrightPressDarker presses. These are the Smart settings block's
 * GdBrightCount, GdBrightLo and GdBrightTop as numbers, and the three constants
 * are its GD_BRIGHTSTEP, GD_BRIGHTNARROW and CS_BRIGHTDARKER (verify.sh checks
 * they agree), so a press means the same on every screen.
 *
 * The named ladder they replace had two steps up and four down, moved only the
 * top, and under the display gamma spanned 0.53x to 1.39x of the standard's
 * brightness: on a dim channel its brightest still put the median under half.
 *
 * BYTE-IDENTICAL wherever they are carried: both Image processing macros, Cell
 * separation and Draw ROIs each hold the ones they call. Change one, change all,
 * and run verify.sh, which checks the copies match.
 */
function BrightPressStep() {
	return 0.72;
}

function BrightPressMost() {
	return 28;
}

function BrightPressDarker() {
	return 6;
}

/* The cell mask's objects, each outlined in a colour of its own on the image
 * they were cut from, as overlay entries (the operator
 * must see what is being called different cells). An object is the mask's
 * 8-connected component, the cell Analyze Particles saves from it (SegmentCut), so
 * two cells the mask holds as one are one colour, and a cut is needed between
 * them; objects within 2 px of each other, the pieces either side of a split
 * line among them, never share a colour. 2 px strokes, as the thresholding
 * preview's yellow outline, traced as Create Selection traces, holes included,
 * by Shared scripts/Label colours.groovy, the colours the splitting search's
 * windows show for the same mask.
 *
 * The helper refuses a mask that is not the target's size, and an empty mask
 * adds nothing. Leaves both images with no selection.
 */
function DrawCellColourOutlines(dclMask, dclTarget) {
	selectImage(dclMask);
	run("Select None");
	dclMaskId = getImageID();
	selectImage(dclTarget);
	run("Select None");
	dclTargetId = getImageID();
	dclOut = LabelColoursCall("overlay " + d2s(dclMaskId, 0) + " " + d2s(dclTargetId, 0));
}

//One command to the object colours helper; anything but OK| stops the macro
function LabelColoursCall(lcArgs) {
	LabelColoursLoad();
	//Assigned: a bare call() prints what it returns to the Log
	lcOld = call("java.lang.System.setProperty", "fluoromap.labelcolours.args", lcArgs);
	lcOut = call("ij.IJ.getProperty", "fluoromap.labelcolours.obj");
	if (!startsWith(lcOut, "OK|")) exit("The object outlines could not be drawn:\n"
		+ "image " + d2s(imgIndex, 0) + " on the image list" + "\n \n" + lcArgs + "\n" + lcOut);
	return lcOut;
}

/* The splitting search's object colours, Shared scripts/Label colours.groovy,
 * from FluoroMAP's compiled helpers (CompiledLoad), kept in ImageJ's property
 * store, where Thresholding windows.js's painted windows find it
 * (FieldView.colours).
 */
function LabelColoursLoad() {
	CompiledLoad("Label colours.groovy", "FluoroMapLabelColours", "labelcolours", "object colours");
}

/* The size cutoff as a mark: a solid white disc of that area, top left.
 *
 * A FIXED MARK, NOT A SELECTION. A live oval could be dragged, resized or deleted,
 * none of which changes the cutoff, so any of them would make the mark a lie about
 * the number; being a selection, it would also be one stray Duplicate away from
 * cropping the next image to its bounding box. An overlay entry is none of those.
 * Filled and white so it reads as a swatch to compare against rather than a region
 * someone drew. Three arguments to addSelection: stroke, width, fill.
 *
 * The margin is a fraction of the frame, so the disc sits in the same visual place
 * at any sensor size. dsdMinPx is the cutoff in pixels, derived by the caller
 * against the image's calibration.
 *
 * Hand-duplicated in Setup and Cell separation, BYTE-IDENTICAL. Change one, change
 * both.
 */
function DrawSizeDisc(dsdTarget, dsdMinPx) {
	selectImage(dsdTarget);
	run("Select None");
	dsdDiameter = 2 * sqrt(dsdMinPx / PI);
	dsdMargin = round(getWidth() * 0.02);
	makeOval(dsdMargin, dsdMargin, dsdDiameter, dsdDiameter);
	Overlay.addSelection("white", 1, "white");
	run("Select None");
}

/* THE PER-FRAME OUTLINES, and the one idea the whole thing rests on:
 * IDENTITY COMES FROM THE PROJECTION, SHAPE COMES FROM THE FRAME.
 *
 * Analyze Particles runs ONCE, on the cut projection, and the cells it finds
 * are the cell set and their numbering. Running it per frame instead would
 * renumber - it numbers in scan order, so a cell that moves changes rank, and
 * "Cell 3" in frame 1 need not be "Cell 3" in frame 5. That is a tracking
 * problem, and this design does not have one.
 *
 * Each frame's outline is then that frame's mask INTERSECTED WITH its own
 * cell's projection ROI. Correct by construction: the projection ROI is the
 * union of everywhere that cell ever was, so a frame's pixels for that cell
 * are always inside it, and the ROIs are disjoint because the operator's cuts
 * made them so.
 *
 * THE OPERATOR'S CUTS REACH EVERY FRAME. They are painted once, on the
 * projection, and the brush writes exactly the pixels it painted into the cut
 * mask - only ever inside the cell mask, so painting over background
 * contributes nothing. Subtracting that from every frame separates the same
 * cells in all of them.
 *
 * Cutting on the projection is not an approximation, it is the STRONGEST case:
 * the projection is the union, so the region where two cells touch there is
 * the maximal touching region across all frames. A stroke that separates them
 * on the projection necessarily separates them in every individual frame.
 */


/* Applies the operator's cuts to the mask the cells are found in, and to every
 * frame of the mask stack.
 *
 * Called from SegmentCut AFTER the paint and BEFORE Analyze Particles, so the
 * projection the particles are found on and the frames the outlines come from
 * have had the identical cut applied.
 *
 * The cut mask is what the brush wrote, not what the strokes did to a copy: 255
 * exactly where paint went, and paint went only where the cell mask was.
 * Subtract clamps at 0 on 8-bit [TESTED], which is exactly set difference on
 * 0/255 masks.
 */
function ApplyCuts() {
	imageCalculator("Subtract", "Cell Mask", "Cut Mask");
	if (!isOpen("Frame Masks")) return;

	/* FRAME BY FRAME. imageCalculator on a stack and a single image is not a
	 * shape this suite has measured, and the neighbouring documented behaviour is
	 * discouraging - mismatched sizes produce a quiet partial rather than an
	 * error. Stepping the frames costs one call each and asks nothing unmeasured.
	 */
	selectWindow("Frame Masks");
	for (ac = 1; ac <= FrameCount; ac++) {
		setSlice(ac);
		run("Select None");
		run("Duplicate...", "title=CutFrame");
		imageCalculator("Subtract", "CutFrame", "Cut Mask");
		selectWindow("CutFrame");
		run("Select None");
		run("Copy");
		close("CutFrame");
		selectWindow("Frame Masks");
		setSlice(ac);
		run("Paste");
	}
	selectWindow("Frame Masks");
	run("Select None");
	setSlice(1);
}

/* One cell's outline in one frame, added to the crop's overlay at that frame.
 *
 * The frame mask is cropped by the SAME rectangle the cell crop used - the
 * cell's bounds in the field, which the caller reads off Original Image - so
 * Create Selection returns the outline already in crop coordinates.
 *
 * AND IT IS THE CELL'S OWN, not the rectangle's: each frame crop is cleared
 * outside the crop's entry 0, this cell's outline, before it is traced, so a
 * neighbour reaching into the rectangle adds none of its pixels, and a frame
 * where only the neighbour is lit adds no entry.
 *
 * IT CROSSES TO THE CROP BY Roi.copy AND Roi.paste, which use a clipboard of
 * their own and place the outline exactly where it is. Restore Selection does not:
 * it brings back the selection saved LAST, and switching
 * images saves the one being left [TESTED, rulebook, Selections]. FrameCrop is
 * closed before the switch, so the image left is Frame Masks, holding the
 * lookup rectangle; restored, it does not fit and is centred, and every frame
 * outline comes out as the whole crop.
 *
 * Returns 1 when an outline was added.
 */
function AddFrameOutline(cropTitle, rx, ry, rw, rh, frameIndex) {
	selectWindow("Frame Masks");
	setSlice(frameIndex);
	makeRectangle(rx, ry, rw, rh);
	run("Duplicate...", "title=FrameCrop");
	selectWindow("FrameCrop");
	run("Select None");

	/* THE CELL'S OWN PIXELS, not the rectangle's. The rectangle holds a
	 * neighbour's foreground wherever one reaches into this cell's box, and
	 * Create Selection would take it into this cell's outline: a neighbour's
	 * 25 px in a 260 px outline, and on a frame where the cell was dark an
	 * outline of the neighbour alone. Each frame's mask lies
	 * inside the union this cell's outline was cut from, so clearing outside
	 * that outline, the crop's entry 0, loses none of the cell. Make Inverse
	 * and Set, not Clear Outside, which fills with the background colour; and
	 * nothing is set when the outline fills the rectangle and the inverse is
	 * no selection, where Set would clear the whole frame.
	 */
	selectWindow(cropTitle);
	run("Select None");
	Overlay.activateSelection(0);
	Roi.copy;
	run("Select None");
	selectWindow("FrameCrop");
	Roi.paste;
	run("Make Inverse");
	if (selectionType() >= 0) run("Set...", "value=0");
	run("Select None");

	/* ⚠ THE EMPTY-FRAME GUARD, and it fires on ordinary data. A reporter that
	 * is dark at rest has frames whose mask holds nothing inside this cell.
	 * Create Selection on an empty mask leaves NO selection [TESTED] -
	 * it does not select the whole frame, which was the dangerous
	 * possibility - but a selectionType of -1 reaching Add Selection would add
	 * nothing while the caller believed it had. Tested here rather than assumed.
	 */
	getRawStatistics(afN, afMean, afMin, afMax);
	if (afMax == 0) {
		close("FrameCrop");
		selectWindow("Frame Masks");
		run("Select None");
		return 0;
	}

	run("Create Selection");
	afType = selectionType();
	if (afType < 0) {
		close("FrameCrop");
		selectWindow("Frame Masks");
		run("Select None");
		return 0;
	}
	Roi.copy;
	close("FrameCrop");

	selectWindow(cropTitle);
	Roi.paste;
	/* Named so a reader can match on it if the position is ever unavailable,
	 * and positioned so a GAP IS REPRESENTABLE. A frame with no outline
	 * contributes no entry, so the overlay is shorter than the series and index
	 * addressing shifts - index 2 holding frame 4 [TESTED].
	 * Reading by position is what lets the measurement routine emit NA for a
	 * missing frame rather than a neighbour's outline.
	 */
	afName = "frame " + d2s(frameIndex, 0);
	Roi.setName(afName);
	Overlay.addSelection("");
	Overlay.setPosition(0, 0, frameIndex);
	run("Select None");
	selectWindow("Frame Masks");
	run("Select None");
	return 1;
}

function Save() {
	/* SAVED INSIDE BATCH MODE. Add Selection is reliable in
	 * batch mode: saving this loop both ways gives
	 * byte-identical files, and a real run confirmed it. The one loss on record
	 * was caused by LEAVING batch mode, which throws away a manager populated
	 * with no window open [TESTED, rulebook, ROI Manager]. Out of batch mode every
	 * crop was a window, retitled with the real filename by saveAs - a blinding
	 * leak - and Duplicate waits 50 ms on each; the loop ran 20-30x slower.
	 */

	//The manager window opened at the top of the file holds the cells
	n = roiManager('count');
	/* Extension stripped and re-appended, matching every other saver in the
	 * pipeline. The name on disk is unchanged - baseName already ended in .tif
	 * and saveAs would have kept it - but building a name around the extension
	 * instead of replacing it made this the odd one out, and it is the reason
	 * macro 2 carries a regex to strip this prefix back off.
	 */
	baseName = File.getName(path);
	if (endsWith(toLowerCase(baseName), ".tif")) {
		baseName = substring(baseName, 0, lengthOf(baseName) - 4);
	}
	/* A series goes to its own folder, exactly as a FRAP series does. It must
	 * not land in Individual Selections/: OpenImage in the measurement block exits
	 * on any time axis, so a crop carrying frames there would abort every one
	 * of the eight ordinary routines on the whole experiment. The separate
	 * folder is what keeps them apart structurally rather than by a guard each
	 * of them has to remember.
	 */
	saveSub = "Individual Selections/";
	if (SeriesFrames > 1) saveSub = "Timecourse Selections/";
	/* Created here rather than up front, because which of the two it is depends
	 * on THIS image's frame count and nothing before the loop knows that. The
	 * old pre-creation pass made an output folder in every condition of a
	 * timecourse experiment and then never wrote to any of them. Made level by
	 * level (ResultsFolder): the condition's folder in _FluoroMAP Results may
	 * not exist yet. It is IndividualSelectionFolder or
	 * TimecourseSelectionFolder.
	 */
	saveFolder = ResultsFolder(ConditionFolder, saveSub);

	//What an interrupted earlier attempt at this image left - see
	//ClearImageSelections; on an ordinary pass there is none
	sveGone = ClearImageSelections(IndividualSelectionFolder, baseName);
	sveGone = ClearImageSelections(TimecourseSelectionFolder, baseName);
	//An earlier set's copies of this image moved aside as photographed twice
	//(RepeatedCellsCheck) describe cells this attempt replaces
	sveTwins = IndividualSelectionFolder + "Repeated cells/";
	sveGone = ImageSelectionsIn(sveTwins, baseName, 1);
	sveTwins = ResultsRoot();
	sveTwins = sveTwins + ConditionFolder + "3D Selections/";
	sveGone = ClearImageSelections(sveTwins, baseName);
	sveTwins = ResultsRoot();
	sveTwins = sveTwins + ConditionFolder + "Timecourse 3D Selections/";
	sveGone = ClearImageSelections(sveTwins, baseName);
	//Its rows in the cell position map go with them, and the header is written
	sveCond = ConditionFolder;
	if (endsWith(sveCond, "/")) sveCond = substring(sveCond, 0, lengthOf(sveCond) - 1);
	CellPositionsDrop(sveCond, ImageName, "");

	/* "Selection <n> <source image>.zip", the name both branches save under -
	 * a contract with every measurement routine, Quality check
	 * and, through the CellProfiler export's names, the CellProfiler project's
	 * filename regex (see WriteDocReadme). A ZIP is saveAs("ZIP"): lossless, the
	 * same ImageJ TIFF inside, and open() gives back every pixel, property,
	 * label, LUT and outline [TESTED].
	 */
	cellCounter = 1;
	for (i = 0; i < n; i++) {
		cellsaveName = "Selection " + cellCounter + " " + baseName + ".zip";
		selectImage("Original Image");
		Overlay.clear;
		roiManager('select', i);
		/* WHERE THE CELL SITS IN THE FIELD, read here and nowhere later. Duplicate
		 * puts the selection it carries at (0,0) on the copy [TESTED, rulebook,
		 * Selections], so bounds read off the crop are the crop's own. Reading them off the field instead
		 * would look for every frame outline in the
		 * top-left corner of Frame Masks and find nothing. Read
		 * on every path: the frame outlines and the cell position map need it.
		 */
		Roi.getBounds(cbX, cbY, cbW, cbH);
		/* The bare keyword: every dimension, so a series crop carries all its
		 * frames. Duplicate crops to the BOUNDING BOX of the selection and
		 * carries the ROI onto the copy for every selection type except a
		 * rectangle [TESTED] - these come from Analyze Particles, so they are
		 * traced shapes and the Add Selection below lands the real outline.
		 */
		run("Duplicate...", "duplicate");
		run("Add Selection...");
		/* On every frame: Add Selection ties the entry to the crop's current
		 * plane, frame 1 of a series [rulebook, Overlays], and entry 0 is the
		 * fixed outline, unpositioned
		 */
		Overlay.setPosition(0, 0, 0);

		/* THE PER-FRAME OUTLINES, when there are any.
		 *
		 * Overlay index 0 is the PROJECTION outline, added above, and it stays
		 * index 0 on every path - it is the fixed container an intensity over
		 * time must be measured in. The positioned per-frame outlines follow
		 * it, and a routine measuring morphology reads those instead. Which
		 * index a routine reads is what enforces the rule, rather than a
		 * setting somebody could put the wrong way round.
		 */
		if (FrameCount > 0) {
			cropTitle = getTitle();
			cbAdded = 0;
			for (cf = 1; cf <= FrameCount; cf++) {
				cbHit = AddFrameOutline(cropTitle, cbX, cbY, cbW, cbH, cf);
				cbAdded = cbAdded + cbHit;
			}
			selectWindow(cropTitle);
			run("Select None");
			/* Not an error. A frame whose mask holds nothing inside this cell -
			 * a reporter dark at rest - contributes no entry, which is exactly
			 * why the entries carry positions rather than being read by index.
			 * Counted so the completion report can say it happened at all.
			 */
			FramesWithNoOutline = FramesWithNoOutline + (FrameCount - cbAdded);
		}

		//The crop is current: FluoroMAP.Cell.Box, and its row in the map
		StampCellPosition(cbX, cbY, sveCond, ImageName, cellsaveName, "Segmentation");
		saveAs("ZIP", saveFolder + cellsaveName);
		close();
		if (KeptOpen == 1) {
			selectImage("Original Image");
			roiManager("select", i);
			if (SeriesFrames <= 1) SaveKeptColumn(cellsaveName);
			else SaveKeptSeries(cellsaveName);
		}
		cellCounter++;
	}
	CellsSaved = CellsSaved + n;
	close("*");
	/* The ROI Manager is deliberately not closed here.
	 *
	 * The next image populates it inside batch mode, and with no window that
	 * population goes to a hidden manager that anything leaving batch mode throws
	 * away [TESTED, rulebook, ROI Manager]. SegmentCut stops on a closed window rather
	 * than depend on nothing leaving batch mode before Save.
	 */
}


/* Puts slots 1 to ssrN of image ssrID at the ranges ssrLo and ssrHi, and leaves
 * it at channel 1. Hand-copied, byte-identical, wherever a screen paints
 * with the composite render (verify.sh).
 */
function SetSlotRanges(ssrID, ssrLo, ssrHi, ssrN) {
	selectImage(ssrID);
	getDimensions(ssrW, ssrH, ssrC, ssrZ, ssrT);
	for (ssrK = 1; ssrK <= ssrN; ssrK++) {
		if (ssrK > ssrC) continue;
		if (ssrC > 1) Stack.setChannel(ssrK);
		setMinAndMax(ssrLo[ssrK - 1], ssrHi[ssrK - 1]);
	}
	if (ssrC > 1) Stack.setChannel(1);
}

/* The composite render's factor for image cfID: 255 over its top inside the
 * cells of mask cfMask (0: the whole picture), never above 1. Hand-copied,
 * byte-identical, wherever a screen paints with the composite render.
 */
function CompositeFactor(cfID, cfMask) {
	cfOut = CompositeRenderCall("top " + d2s(cfID, 0) + " " + d2s(cfMask, 0));
	cfTop = parseFloat(substring(cfOut, 3));
	cfF = 1;
	if (cfTop > 255) cfF = 255 / cfTop;
	return cfF;
}

/* The composite render (Composite render.groovy): a composite's channels added
 * without blowing out. Loaded once a session from the helpers' jar; a command
 * answering anything but OK| stops the macro. Hand-copied, byte-identical, in
 * every macro that paints with it (verify.sh).
 */
function CompositeRenderLoad() {
	CompiledLoad("Composite render.groovy", "FluoroMapCompositeRender", "composite", "composite render");
}

function CompositeRenderCall(crArgs) {
	CompositeRenderLoad();
	//Assigned: a bare call() prints what it returns to the Log
	crOld = call("java.lang.System.setProperty", "fluoromap.composite.args", crArgs);
	crOut = call("ij.IJ.getProperty", "fluoromap.composite.obj");
	if (!startsWith(crOut, "OK|")) exit("The channels could not be drawn together:\n" + crArgs + "\n \n" + crOut);
	return crOut;
}

/////////////////////////// field background /////////////////////////////
/* THE FIELD'S BACKGROUND, RECORDED ON EVERY CELL CUT FROM IT. Pixels unchanged.
 *
 * One value per channel per frame: the most common pixel value of the plane
 * OUTSIDE THE CELL OUTLINES, with 0 and the plane's top value left out. 0 is the
 * strip the channel offset step leaves at the edge; the top value is
 * saturation, which can be the most common value once a few percent of a plane
 * is clipped [TESTED, rulebook, getHistogram indexing]. The measurement routines
 * read it off the cell and subtract it from their own outputs when the operator
 * asks them to.
 *
 * OUTSIDE THE OUTLINES. On a
 * crowded field the commonest value of the whole plane is the cytoplasm, not
 * the background. Cropping 42 Hyper7 fields to their most crowded
 * squares: with 5-25% of the square outside the cells, the whole-plane mode sat
 * a median 9-15 grey levels above the open field's background, the mode
 * outside the outlines 7-8. On the open fields the two agree within a grey
 * level. rfbMask is the caller's outlines, as a 0/255 mask the size of the
 * image, 255 under the cells:
 *   automated  Image processing's cell mask, taken BEFORE the paint screen's
 *              cuts and the size cutoff, so debris the operator removes is
 *              still kept out of the background
 *   manual     what the operator drew, AFTER drawing
 * An outline misses signal either way, which costs little: cutting the
 * mask to a quarter of its area moved the value 1 grey level or less at
 * the 90th percentile, 3 at most. "" measures the whole plane. A field with no
 * cells in its mask is measured whole; a field with nothing outside them is
 * measured whole and flagged.
 *
 * Measured on 42 Hyper7 fields: the field mode sits within 1 grey
 * level of the background right beside each cell (median 0, 10th to 90th
 * percentile -1 to +4), where a median of the same pixels ran up to +175 from
 * neighbouring cells. Not a per-cell ring for the same reason.
 *
 * Taken from the image that is cut, never the source file: a projection raises
 * the background and the offset step adds zeros, so only this image's value
 * describes the cells.
 *
 * STORED AS IMAGE PROPERTIES on the current image, which every Duplicate copies
 * and saveAs keeps [TESTED]. Keyed by the ORIGINAL channel, the N of
 * the slot's Channel<N> label, never the slot: a crop can be compacted, and a
 * channels= copy keeps every key, so a key must not assume its channel is there.
 *   FluoroMAP.Background.Channel<N>   the value, one per frame, comma-separated
 *   FluoroMAP.Background.Width.Channel<N>  its noise width, one per frame: the
 *                                     left half-width of the same peak in the
 *                                     same pixels (PlaneBackgroundMode), in grey
 *                                     levels. Puncta count's brightness cutoff
 *                                     reads it with the value
 *   FluoroMAP.Background.Method       "field mode v1.0" - bump if the statistic moves
 *   FluoroMAP.Background.Field        <condition>/<field>, to trace a stray cell
 *   FluoroMAP.Background.Flag         why the value is suspect; absent when not
 *   FluoroMAP.DarkMean.Channel<N>     the camera's dark level for the channel,
 *                                     from the darkfield reference (DarkMeanFor);
 *                                     absent without one
 *
 * A MARGIN OF 4 UM ROUND THE OUTLINES IS LEFT OUT.
 * A local threshold hugs the cell, so the cell's own light carries
 * past its outline: on 137 isolated CellTracker cells that glow was
 * 18% of the cell's signal at the outline and under 1% beyond 3-4 um. The
 * outlines are grown by a Maximum filter of that radius first. When the grown
 * outlines leave nothing, they are used as drawn; an uncalibrated image cannot
 * be converted and gets no margin. Field background.csv records the margin
 * used. The statistic stays the mode: on the DHODH fields, whose drawn outlines
 * covered only some of the cells, the mode read a median 4-9 grey levels above
 * the open background and a 3-sigma clipped mean 67-100, dragged up by the cells
 * nobody drew.
 *
 * Every plane also goes into Diagnostics/Field background.csv, which
 * nothing reads back. Its PixelsCounted is the pixels outside the outlines and
 * their margin, and its BackgroundWidth, the last column, the noise width.
 *
 * Hand-duplicated, outside the block, in both macro 3s, and
 * the copies must stay identical: verify.sh checks them.
 * Returns the flag, "" when there is none.
 */
function RecordFieldBackground(rfbField, rfbCond, rfbMask) {
	run("Select None");
	rfbID = getImageID();
	getDimensions(rfbW, rfbH, rfbC, rfbZ, rfbT);
	rfbMulti = 0;
	if (rfbC * rfbZ * rfbT > 1) rfbMulti = 1;
	rfbDepth = bitDepth();

	//The margin in pixels, from this image's own calibration
	rfbMarginUm = 4;
	getPixelSize(rfbUnit, rfbPw, rfbPh);
	rfbGrow = 0;
	if (rfbPw > 0) {
		if (rfbUnit == "micron" || rfbUnit == "microns" || rfbUnit == "um" || rfbUnit == getInfo("micrometer.abbreviation"))
			rfbGrow = round(rfbMarginUm / rfbPw);
	}

	rfbFlag = "";
	/* The outside of the outlines, put on the ROI clipboard once and pasted on
	 * every plane: Roi.paste places it exactly where it was [TESTED].
	 */
	rfbOutside = 0;
	if (rfbMask != "") {
		selectImage(rfbMask);
		if (getWidth() != rfbW || getHeight() != rfbH) exit("The outlines are not the size of their image,\n"
			+ "so the field background cannot be taken outside them.");
		rfbOutside = OutsideSelection(rfbMask, rfbGrow);
		selectImage(rfbID);
	}
	if (rfbOutside < 0) {
		rfbOutside = 0;
		rfbFlag = "no area outside the selections, so the whole field was measured";
	}
	//2 is outside the grown outlines; either way the clipboard holds the outside
	rfbMarginText = "0";
	if (rfbOutside == 2) {
		rfbMarginText = d2s(rfbGrow * rfbPw, 2);
		rfbOutside = 1;
	}
	if (rfbDepth == 32) rfbFlag = "32-bit image, so no value was recorded";
	/* KEPT WITH PIXELS AT ZERO IN SETUP: a field the Image exclusion review kept
	 * with a channel at zero (Zero-clipped images.csv) is flagged, so the
	 * routines' notes name it, its background read where the camera clipped.
	 * Keyed as every exclusion list is, "<condition>/<file>" through CsvSafe; a
	 * joined series by the files it was built from (Timecourse boundaries
	 * manifest.csv, a series' rows starting again at frame 1). Read here, not
	 * held, so the three programs carrying this need nothing else.
	 */
	rfbZPath = DocFile("Zero-clipped images.csv");
	if (File.exists(rfbZPath)) {
		rfbZRaw = rfbCond + "/" + rfbField;
		rfbZKeys = newArray(1);
		rfbZKeys[0] = CsvSafe(rfbZRaw);
		rfbBPath = DocFile("Timecourse boundaries manifest.csv");
		if (File.exists(rfbBPath)) {
			rfbBCond = CsvSafe(rfbCond);
			rfbBSeries = CsvSafe(rfbField);
			rfbBLines = split(File.openAsString(rfbBPath), "\n");
			for (rfbB = 1; rfbB < rfbBLines.length; rfbB++) {
				rfbBOne = replace(rfbBLines[rfbB], "\r", "");
				rfbBCells = split(rfbBOne, ",");
				if (rfbBCells.length < 4) continue;
				if (rfbBCells[0] != rfbBCond) continue;
				if (rfbBCells[1] != rfbBSeries) continue;
				if (parseInt(rfbBCells[3], 10) == 1) {
					rfbZKeys = newArray(1);
					rfbZKeys[0] = CsvSafe(rfbZRaw);
				}
				rfbBRaw = rfbBCond + "/" + rfbBCells[2];
				rfbBKey = CsvSafe(rfbBRaw);
				rfbZKeys = Array.concat(rfbZKeys, rfbBKey);
			}
		}
		rfbZero = "";
		rfbZLines = split(File.openAsString(rfbZPath), "\n");
		for (rfbZ = 1; rfbZ < rfbZLines.length; rfbZ++) {
			rfbZOne = replace(rfbZLines[rfbZ], "\r", "");
			rfbZComma = indexOf(rfbZOne, ",");
			if (rfbZComma < 1) continue;
			rfbZName = substring(rfbZOne, 0, rfbZComma);
			for (rfbK = 0; rfbK < rfbZKeys.length; rfbK++) {
				if (rfbZKeys[rfbK] != rfbZName) continue;
				rfbZWords = substring(rfbZOne, rfbZComma + 1);
				if (rfbZero == "") rfbZero = rfbZWords;
				else if (indexOf(rfbZero, rfbZWords) < 0) rfbZero = rfbZero + " and " + rfbZWords;
			}
		}
		if (rfbZero != "") {
			rfbZText = "pixels at zero in " + rfbZero + ", kept in Setup";
			if (rfbFlag == "") rfbFlag = rfbZText;
			else rfbFlag = rfbFlag + ", and " + rfbZText;
		}
	}

	/* The slot's label names its channel. Exact match, as everywhere in the
	 * pipeline: Bio-Formats writes labels of its own. An image with no label at
	 * all is read as channels 1 to C, which is what ActualChannel does with it; a
	 * slot unlabelled among labelled ones is skipped, not guessed.
	 */
	rfbOrig = newArray(rfbC);
	rfbLabelled = 0;
	for (rfbS = 1; rfbS <= rfbC; rfbS++) {
		if (rfbMulti == 1) Stack.setPosition(rfbS, 1, 1);
		rfbLab = getMetadata("Label");
		if (matches(rfbLab, "Channel[0-9]+")) {
			rfbOrig[rfbS - 1] = parseInt(substring(rfbLab, 7));
			rfbLabelled++;
		}
	}
	if (rfbLabelled == 0) {
		for (rfbS = 1; rfbS <= rfbC; rfbS++) rfbOrig[rfbS - 1] = rfbS;
	}

	rfbCsv = "Field background.csv";
	/* BackgroundWidth last, so every older column keeps its place
	 * (CountFlaggedFields). A file begun under the header before it (a run
	 * resumed across the change) takes the new header in place: its rows lack
	 * only the last column, which reads as no width recorded. Only its first
	 * bytes are read to tell.
	 */
	rfbHead = "Condition,Image,Channel,Frame,Background,PixelsCounted,ZeroExcluded,TopValue,TopExcluded,MarginUm,Flag,BackgroundWidth";
	rfbPrior = "Condition,Image,Channel,Frame,Background,PixelsCounted,ZeroExcluded,TopValue,TopExcluded,MarginUm,Flag";
	rfbPath = DocFile(rfbCsv);
	if (File.exists(rfbPath)) {
		rfbCut = lengthOf(rfbPrior);
		rfbStart = File.openAsRawString(rfbPath, rfbCut + 1);
		rfbNext = "-";
		if (startsWith(rfbStart, rfbPrior)) rfbNext = substring(rfbStart, rfbCut);
		if (rfbNext == "\n" || rfbNext == "\r" || rfbNext == "") {
			rfbText = File.openAsString(rfbPath);
			WaitUntilWritable(rfbPath);
			File.saveString(rfbHead + substring(rfbText, rfbCut), rfbPath);
		}
	}
	EnsureDocCsvHeader(rfbCsv, rfbHead);
	rfbFlagCell = CsvSafe(rfbFlag);
	//Assigned first: a string-returning user call may not lead a concatenation [rulebook, The parser]
	rfbCondCell = CsvSafe(rfbCond);
	rfbFieldCell = CsvSafe(rfbField);

	for (rfbS = 1; rfbS <= rfbC; rfbS++) {
		rfbN = rfbOrig[rfbS - 1];
		if (rfbN < 1) continue;
		rfbList = "";
		rfbWList = "";
		for (rfbF = 1; rfbF <= rfbT; rfbF++) {
			if (rfbMulti == 1) Stack.setPosition(rfbS, 1, rfbF);
			//Assigned first: an array-returning call may not be an argument [rulebook, The parser]
			rfbPlane = PlaneBackgroundMode(rfbDepth, rfbOutside);
			rfbVal = "NaN";
			if (!isNaN(rfbPlane[0])) rfbVal = d2s(rfbPlane[0], 0);
			if (rfbList != "") rfbList = rfbList + ",";
			rfbList = rfbList + rfbVal;
			//The noise width, from the same histogram as the value
			rfbWVal = "NaN";
			if (!isNaN(rfbPlane[5])) rfbWVal = d2s(rfbPlane[5], 0);
			if (rfbWList != "") rfbWList = rfbWList + ",";
			rfbWList = rfbWList + rfbWVal;
			rfbRow = rfbCondCell + "," + rfbFieldCell + "," + d2s(rfbN, 0) + "," + d2s(rfbF, 0)
				+ "," + rfbVal + "," + d2s(rfbPlane[1], 0) + "," + d2s(rfbPlane[2], 0)
				+ "," + d2s(rfbPlane[3], 0) + "," + d2s(rfbPlane[4], 0)
				+ "," + rfbMarginText + "," + rfbFlagCell + "," + rfbWVal;
			AppendDocRow(rfbCsv, rfbRow);
		}
		//Every argument a typed string: Property.* is suspect for a bare call [rulebook, The parser]
		rfbKey = "FluoroMAP.Background.Channel" + d2s(rfbN, 0);
		Property.set(rfbKey, rfbList);
		rfbKey = "FluoroMAP.Background.Width.Channel" + d2s(rfbN, 0);
		Property.set(rfbKey, rfbWList);
		//The camera's dark level beside it. "" removes the key [TESTED],
		//so a field re-stamped without a dark reference loses a stale one
		rfbDark = DarkMeanFor(rfbN);
		rfbKey = "FluoroMAP.DarkMean.Channel" + d2s(rfbN, 0);
		Property.set(rfbKey, rfbDark);
	}
	if (rfbMulti == 1) Stack.setPosition(1, 1, 1);
	run("Select None");

	rfbKey = "FluoroMAP.Background.Method";
	rfbVal = "field mode v1.0";
	Property.set(rfbKey, rfbVal);
	rfbKey = "FluoroMAP.Background.Field";
	//With its condition: bare field names repeat across conditions
	rfbVal = "" + rfbCond + "/" + rfbField;
	Property.set(rfbKey, rfbVal);
	//An empty value removes the key [TESTED], so an unflagged field
	//carries no Flag key at all, and a re-stamped one loses a stale flag
	rfbKey = "FluoroMAP.Background.Flag";
	Property.set(rfbKey, rfbFlag);
	return rfbFlag;
}

/* The camera's dark level for ORIGINAL channel dmfN, as the experiment's dark
 * reference records it (Dark reference/Dark reference.txt in the documentation
 * folder, key=value, measured when the options sheet that opens Setup took the
 * folder), or "" when there is no reference or no level for this channel. The
 * channel rule is FlatFieldRun.darkFor's: a one-channel dark set serves every
 * channel; otherwise it must have one channel per channel of the images
 * (ChannelsDetected), and dark channel N serves channel N. Returned as written
 * in the record: a string. Hand-copied, byte-identical, in Setup, both macro
 * 3s and both Image processing macros; verify.sh checks the
 * copies match, comment included.
 */
function DarkMeanFor(dmfN) {
	dmfPath = DocPath + "Dark reference/Dark reference.txt";
	if (!File.exists(dmfPath)) return "";
	dmfLines = split(File.openAsString(dmfPath), "\n");
	dmfCount = "";
	for (dmf = 0; dmf < dmfLines.length; dmf++) {
		dmfLine = replace(dmfLines[dmf], "\r", "");
		if (startsWith(dmfLine, "DarkChannels=")) dmfCount = substring(dmfLine, 13);
	}
	dmfNC = parseInt(dmfCount);
	if (isNaN(dmfNC)) return "";
	dmfD = 1;
	if (dmfNC != 1) {
		if (dmfNC != ChannelsDetected) return "";
		dmfD = dmfN;
	}
	if (dmfD < 1 || dmfD > dmfNC) return "";
	dmfWant = "Channel" + d2s(dmfD, 0) + ".Mean=";
	for (dmf = 0; dmf < dmfLines.length; dmf++) {
		dmfLine = replace(dmfLines[dmf], "\r", "");
		if (startsWith(dmfLine, dmfWant)) {
			dmfVal = substring(dmfLine, lengthOf(dmfWant));
			if (isNaN(parseFloat(dmfVal))) return "";
			return dmfVal;
		}
	}
	return "";
}

/* Copies the outside of a 0/255 outline mask to the ROI clipboard, the outlines
 * first grown by osGrow pixels (the margin) on a copy. Returns 2 when it copied
 * the outside of the grown outlines, 1 the outside of the outlines as they are
 * (no margin asked, or the grown outlines left nothing), 0 when the mask holds
 * no cells (the whole plane is outside, and nothing is copied), -1 when it holds
 * nothing else.
 *
 * Grown by Maximum, which raises every pixel within the radius of a 255 to 255.
 * Thresholded at 255 before Create Selection, so the selection is the cells
 * whatever the mask's LUT, then inverted.
 */
function OutsideSelection(osMask, osGrow) {
	selectImage(osMask);
	run("Select None");
	getHistogram(osVals, osCounts, 256);
	if (osCounts[255] == 0) return 0;
	osArea = getWidth() * getHeight();
	if (osCounts[255] == osArea) return -1;
	osUsed = 1;
	if (osGrow > 0) {
		run("Duplicate...", "title=[Background Margin]");
		run("Maximum...", "radius=" + d2s(osGrow, 0));
		getHistogram(osVals, osCounts, 256);
		if (osCounts[255] < osArea) osUsed = 2;
		else {
			close();
			selectImage(osMask);
		}
	}
	setThreshold(255, 255);
	run("Create Selection");
	resetThreshold();
	run("Make Inverse");
	Roi.copy;
	run("Select None");
	if (osUsed == 2) close();
	return osUsed;
}

/* The current plane's background mode. Returns
 *   [mode, pixels counted, zeros left out, top value, pixels at the top value]
 * with mode NaN on a 32-bit plane, which has no value-indexed histogram to take
 * it from. A plane holding only 0 and its top value, or one flat value (a frame
 * a stopped series was padded with), gives its lowest value: NaN there ended a
 * measurement of the whole experiment at one blank frame.
 *
 * pbmOutside 1 takes the histogram inside the selection on the ROI clipboard
 * (OutsideSelection), 0 the whole plane. The top value is the WHOLE plane's
 * either way: saturation is a property of the plane, wherever it falls.
 *
 * Value-indexed: 256 bins at 8-bit, 65536 at 16-bit, where counts[v] is the
 * pixels at v [TESTED, rulebook, getHistogram indexing]. 256 bins at 16-bit would
 * be scaled by the brightest pixel. The search runs over the plane's own
 * range, not all 65536 bins. Ties go to the lower value.
 *
 * THE BACKGROUND IS THE DIMMEST PEAK, NOT THE TALLEST.
 * Where cells cover most of the region the commonest value is the cells: on
 * BBBC020's confluent macrophages a failed mask (the whole plane) read 27 to 48
 * against an empty background of 2 to 5, and the bounded fill's region
 * (FillHoleCut), which a sheet of cells encloses, read 43 on jw-1h 1. So, as
 * auto brightness reads its floor (autoBrightnessWholeFrame): the mode's dark
 * half-width d runs down to the first value under half the modal count, and the
 * tallest value 1.5 d or more below the mode that holds half the modal count or
 * more is a population of its own, and the background. Only on a mode of 1000
 * pixels or more: on fewer, one value's count is noisy enough to fake it. On
 * BBBC020 and Hyper7 no recorded value moves. A background
 * with two levels that far apart takes the dimmer.
 *
 * THE NOISE WIDTH, the sixth value (so a measurement reads its
 * brightness cutoff off the field and not off the crop outside a selection):
 * the left half-width of the background's peak, stepping down from the value
 * chosen to the first grey level whose count is under exp(-0.5) of its count,
 * checked down to 2 (none found gives the value minus 1), at least 1. Puncta
 * count's crop reading (PunctaBackgroundOf) line for
 * line, on the same histogram as the value, so a dimmer peak taken as the
 * background gives its own width. The half-count width d above only finds
 * that peak and is not it. NaN with the value.
 */
function PlaneBackgroundMode(pbmDepth, pbmOutside) {
	pbmOut = newArray(NaN, 0, 0, 0, 0, NaN);
	if (pbmDepth == 32) return pbmOut;
	if (pbmDepth == 24) return pbmOut;
	run("Select None");
	getRawStatistics(pbmN, pbmMean, pbmMin, pbmMax);
	if (pbmOutside == 1) {
		Roi.paste;
		getRawStatistics(pbmN);
	}
	pbmBins = 65536;
	if (pbmDepth == 8) pbmBins = 256;
	getHistogram(pbmVals, pbmCounts, pbmBins);
	run("Select None");
	pbmZero = pbmCounts[0];
	pbmTop = 0;
	if (pbmMax > 0) pbmTop = pbmCounts[pbmMax];
	pbmLo = pbmMin;
	if (pbmLo < 1) pbmLo = 1;
	pbmBest = NaN;
	pbmBestN = 0;
	for (pbm = pbmLo; pbm < pbmMax; pbm++) {
		if (pbmCounts[pbm] > pbmBestN) {
			pbmBestN = pbmCounts[pbm];
			pbmBest = pbm;
		}
	}
	//A dimmer peak below the mode is the background instead (above)
	if (pbmBestN >= 1000) {
		pbmHalf = pbmBestN / 2;
		pbmDark = -1;
		for (pbm = pbmBest - 1; pbm >= pbmLo; pbm--) {
			if (pbmCounts[pbm] < pbmHalf) { pbmDark = pbm; pbm = pbmLo - 1; }
		}
		if (pbmDark >= pbmLo) {
			pbmReach = pbmBest - 1.5 * (pbmBest - pbmDark);
			pbmDim = -1;
			for (pbm = pbmLo; pbm <= pbmReach; pbm++) {
				if (pbmCounts[pbm] >= pbmHalf) {
					if (pbmDim < 0) pbmDim = pbm;
					if (pbmCounts[pbm] > pbmCounts[pbmDim]) pbmDim = pbm;
				}
			}
			if (pbmDim >= 0) pbmBest = pbmDim;
		}
	}
	//Nothing but 0 and the top value, such as one flat value on a blank frame: the lowest is the background
	if (isNaN(pbmBest)) pbmBest = pbmMin;
	//The noise width of the value chosen (above), PunctaBackgroundOf's loop
	pbmW = NaN;
	if (!isNaN(pbmBest)) {
		pbmLim = pbmCounts[pbmBest] * exp(-0.5);
		pbmX = pbmBest;
		while (pbmX > 1) {
			if (pbmCounts[pbmX] < pbmLim) {
				break;
			}
			pbmX--;
		}
		pbmW = maxOf(1, pbmBest - pbmX);
	}
	pbmOut[0] = pbmBest;
	pbmOut[1] = pbmN - pbmZero - pbmTop;
	pbmOut[2] = pbmZero;
	pbmOut[3] = pbmMax;
	pbmOut[4] = pbmTop;
	pbmOut[5] = pbmW;
	return pbmOut;
}

/* Fields whose background carries a flag, counted from the audit file rather
 * than this run's tally, so an interrupted run finished later counts the fields
 * its earlier passes recorded too. Every row of a field carries the field's
 * flag; a field is counted once. The columns are CsvSafe'd, so a comma is a
 * column boundary: Flag is the 11th column, empty when the field has none, and
 * BackgroundWidth comes after it (a row written before the width ends at Flag).
 */
function CountFlaggedFields() {
	cffPath = DocFile("Field background.csv");
	if (!File.exists(cffPath)) return 0;
	cffLines = split(File.openAsString(cffPath), "\n");
	cffSeen = "|";
	cffN = 0;
	for (cff = 1; cff < cffLines.length; cff++) {
		cffRow = replace(cffLines[cff], "\r", "");
		cffCols = split(cffRow, ",");
		if (cffCols.length < 11) continue;
		if (cffCols[10] == "") continue;
		cffKey = cffCols[0] + "/" + cffCols[1];
		if (indexOf(cffSeen, "|" + cffKey + "|") >= 0) continue;
		cffSeen = cffSeen + cffKey + "|";
		cffN++;
	}
	return cffN;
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


/////////////////////////// blinding functions /////////////////////////////
// Decide between a fresh run and a resumed one. Written as a function so each
// branch can return rather than falling through into the one below it. In a
// repeat no question is asked: each is answered from it (RepeatRunAnswer).
function PrepareRun() {
	/* A FRESH RUN STARTS ON AN EMPTY OUTPUT FOLDER. Cell names
	 * restart at Cell 1 per image, so a new run over an earlier run's cells
	 * overwrites the names it reuses and leaves the rest: the two sets mixed,
	 * silently. Only StartNewRun cleared them, so every other way into a fresh
	 * manifest - none on disk, or one that separated nothing - kept them. See
	 * PriorOutputsAsk, which PriorOutputsAnswer asks.
	 */
	//A progress file with no manifest belongs to one that is gone: read against
	//the new manifest on a resume, its lines marked unseen images done
	if (!File.exists(ManifestPath)) {
		if (File.exists(ProgressPath)) ok = File.delete(ProgressPath);
		pmPrior = PriorOutputsAnswer();
		BuildManifest();
		if (pmPrior) DiscardPriorOutputs();
		else {
			//No selection on disk for it to describe: a cell position map left from before goes
			pmPos = DocFile("Cell positions.csv");
			DeleteIfExists(pmPos);
		}
		return;
	}

	ReadManifest();
	ReadProgress();

	//Counted rather than summed: a truncated manifest row parses to NaN, and
	//NaN propagates through += to make the whole total NaN.
	completed = 0;
	for (q = 0; q < RelPaths.length; q++) {
		if (Analyzed[q] == 1) completed++;
	}
	//Drawn and waiting to be saved, each with its cuts on disk (DrawnKeptCount)
	pmDrawn = DrawnKeptCount();
	pmCount = SavedDrawnLine(completed, pmDrawn, RelPaths.length);
	//Image processing rewrote Temp/Images after this manifest was built - see
	//ImagesNewerThanManifest
	pmStale = ImagesNewerThanManifest();

	/* Nothing has been saved or drawn yet, so "resume" and "start over" are the
	 * same action and there is no decision to put in front of the operator: the
	 * manifest is built again and the run drops straight into cell separation.
	 * AN IMAGE DRAWN COUNTS: a run that drew and stopped before its saving pass
	 * has work a rebuild would throw away.
	 * Completed is the flag rather than a filesystem test because it is the one
	 * signal this macro maintains itself. A Temp folder exists as soon as macro
	 * 1 has run, and an empty or missing Individual Selections folder also describes
	 * a finished run whose selections were moved by the QC macro or removed by hand
	 * - neither distinguishes "not started" from "already done".
	 */
	/* WHAT CAN STILL BE DONE, asked of the disk rather than of the manifest.
	 *
	 * Every entry names an image under Temp/, and Temp/ goes when this program
	 * finishes. So a finished run re-opened later, or one whose Temp/ was
	 * removed by hand, holds a manifest whose remaining images are gone. Resume
	 * and Overwrite were both offered there and neither could be honoured: the
	 * choice was accepted, and what followed was decided by whatever open() does
	 * with a missing file.
	 *
	 * pmMissing is the entries still to do whose images are gone; pmRebuild is
	 * whether a new manifest would find anything to separate at all. Done
	 * entries are not tested: an image may legitimately yield no cells, so
	 * there is no output to look for, and Temp/ going is what is expected of them.
	 */
	pmMissing = 0;
	for (q = 0; q < RelPaths.length; q++) {
		if (Analyzed[q] == 1) continue;
		pmHere = SeparationSourceOnDisk(RelPaths[q]);
		if (!pmHere) pmMissing++;
	}
	pmRebuild = SeparationImagesOnDisk();
	//Bound once, and used in the list, the default and the test
	pmExit = "Exit";
	pmOver = "Overwrite saved images";
	pmFinish = "Finish the interrupted run";

	if (completed + pmDrawn == 0) {
		/* Nothing was separated from this manifest, so nothing is lost by
		 * replacing it, and any cell on disk is not one of its own - see
		 * PriorOutputsAsk.
		 *
		 * ⚠ REPLACED EVEN WHEN EVERY ENTRY IS ON DISK. It lists
		 * Temp/Images as it stood when it was built, and a run that stops before
		 * its first image is saved - the paint screen closed, a crash - leaves it
		 * behind. Images added to the experiment since reach Temp/Images through
		 * Setup and Image processing under new names, every old entry is still on
		 * disk, and the old list is run: a condition added, its images
		 * thresholded and split, none
		 * saved, and the only sign the stage-count warning on the end-of-run window.
		 */
		if (!pmRebuild) NoSeparationSource();
		pmPrior = PriorOutputsAnswer();
		ResetManifest();
		BuildManifest();
		if (pmPrior) DiscardPriorOutputs();
		else {
			//No selection on disk for it to describe: a cell position map left from before goes
			pmPos = DocFile("Cell positions.csv");
			DeleteIfExists(pmPos);
		}
		return;
	}

	if (completed >= RelPaths.length) {
		/* The ordinary way here is a finished run re-opened to confirm it, and
		 * its Temp/Images went when it finished. Overwrite is then not offered
		 * at all: it has nothing to separate, and the completion dialog says what
		 * would give it something.
		 */
		pmChoice = pmExit;
		pmNote = "";
		if (pmRebuild) {
			/* A THIRD ANSWER when the run never reached its end: every
			 * image separated, but no record written and Temp/ still there. Offered
			 * only when InterruptedFinishPending says so - see it for the tests.
			 */
			pmActs = newArray(pmExit, pmOver);
			pmCanFinish = InterruptedFinishPending();
			if (pmCanFinish) pmActs = newArray(pmExit, pmOver, pmFinish);
			/* In a repeat, answered from it (RepeatRunAnswer): a resume finishes a
			 * run that stopped before its end, and otherwise ends as Exit does,
			 * unless Image processing has run again since, when what is saved
			 * cannot be kept
			 */
			pmCanKeep = true;
			if (pmStale) pmCanKeep = false;
			pmAnswer = RepeatRunAnswer(pmCanKeep);
			if (pmAnswer == "stop") RepeatStop("Segmentation");
			if (pmAnswer == "overwrite") pmChoice = pmOver;
			if (pmAnswer == "resume") {
				if (pmCanFinish) pmChoice = pmFinish;
			}
			if (pmAnswer == "") {
				Dialog.create("Segmentation already complete");
				Dialog.addMessage("All " + RelPaths.length + " images on the image list have been analyzed.");
				if (pmCanFinish) Dialog.addMessage("This run stopped before its records were written and its Temp data cleared.");
				if (pmStale) Dialog.addMessage(StaleSeparationNote());
				Dialog.addChoice("Action", pmActs, pmExit);
				Dialog.show();
				pmChoice = Dialog.getChoice();
			}
		} else {
			pmNote = "\n \nTo separate again, run Setup again, then Image processing.";
		}
		if (pmChoice == pmFinish) FinishInterruptedRun();
		if (pmChoice == pmExit) {
			ConsolidateManifest();
			/* Counted and cross-checked on this path too. It is the one an
			 * operator takes when re-opening a finished run to confirm it,
			 * which is exactly when the audit line is most wanted - and it was
			 * the only completion path that reported no numbers at all.
			 */
			CellFilesOnDisk = CountSelectionFiles();
			/* Looking is not running. The count this run recorded when it ended
			 * stands, and so does Quality check's after it: written again here, the
			 * count was the set Quality check had already thinned, and
			 * RecordStageCount deleted Quality check's own, so its mark left the
			 * menu and its next look warned about a mismatch it had made itself.
			 * Written only when none is recorded, as Setup writes an unchanged
			 * count - clearing nothing after it.
			 */
			if (ReadStageCount("CellsSaved") < 0) WriteStageCount("CellsSaved", CellFilesOnDisk);
			CheckLine = StageCheck("ProcessedOutputs", "Image processing", RelPaths.length);
			/* NO FileCleanup HERE, and that is the point of this comment.
			 *
			 * This path is reached by re-opening a FINISHED run to confirm it. No
			 * images were processed and nothing was written, so there is nothing to
			 * clean up - Temp/ went when the run that produced these cells finished.
			 * Calling it again did no visible harm, but it made "cleanup happened"
			 * fire on a pass that did no work, which is the wrong signal for
			 * anything keying off the end of segmentation.
			 *
			 * Cleanup fires once, on the completion path that
			 * actually produced the cells.
			 */
			//Emptied on this path too - see the copy on the main completion path
			//for why isOpen and not roiManager("count"), and why reset and not close.
			if (isOpen("ROI Manager")) roiManager("reset");
			//Unconditional. StageCheck does not write its warning to the Log - it
	//returns it, and the completion dialog below carries it.
	close("Log");
			endMsg = "All " + d2s(RelPaths.length, 0) + " images analyzed\n" + RecordCount(CellFilesOnDisk, "selection file", "selection files") + " on disk\nTemp data cleared" + CheckLine + pmNote;
			endMsg = WithStepBefore(endMsg);
			endMore = NothingToCheck();
			EndOfRun("Segmentation complete", endMsg, "", endMore);
			exit;
		}
		StartNewRun();
		return;
	}

	/* Part way, with images the rest needs gone. Resume would open them, so it
	 * is not offered; Overwrite is, when there is something to separate.
	 */
	if (pmMissing > 0) {
		if (!pmRebuild) NoSeparationSource();
		//In a repeat, answered from it, Resume not being offered (RepeatRunAnswer)
		pmAnswer = RepeatRunAnswer(false);
		if (pmAnswer == "stop") RepeatStop("Segmentation");
		if (pmAnswer == "overwrite") {
			StartNewRun();
			return;
		}
		Dialog.create("Resume segmentation");
		Dialog.addMessage(pmCount + "\n" + d2s(pmMissing, 0) + " of the images not saved are no longer on disk.");
		Dialog.addChoice("Action", newArray(pmExit, pmOver), pmExit);
		Dialog.show();
		pmChoice = Dialog.getChoice();
		if (pmChoice == pmExit) exit;
		StartNewRun();
		return;
	}

	/* NO RESUME ONCE IMAGE PROCESSING HAS RUN AGAIN. It rewrites
	 * Temp/Images under the same names, so every entry still to do looks on disk,
	 * and Resume cut those from the new images while the cells already saved
	 * stayed cut from the old ones: one cell set, two runs, nothing said.
	 */
	if (pmStale) {
		//In a repeat, answered from it, Resume not being offered (RepeatRunAnswer)
		pmAnswer = RepeatRunAnswer(false);
		if (pmAnswer == "stop") RepeatStop("Segmentation");
		if (pmAnswer == "overwrite") {
			StartNewRun();
			return;
		}
		Dialog.create("Resume segmentation");
		Dialog.addMessage(pmCount);
		Dialog.addMessage(StaleSeparationNote());
		Dialog.addChoice("Action", newArray(pmExit, pmOver), pmExit);
		Dialog.show();
		pmChoice = Dialog.getChoice();
		if (pmChoice == pmExit) exit;
		StartNewRun();
		return;
	}

	//In a repeat, answered from it (RepeatRunAnswer)
	pmAnswer = RepeatRunAnswer(true);
	if (pmAnswer == "stop") RepeatStop("Segmentation");
	if (pmAnswer == "resume") {
		ImageListApply("Outlines/", "Cell separation");
		return;
	}
	if (pmAnswer == "overwrite") {
		StartNewRun();
		return;
	}
	//What has changed since the list was built: said here, done on Resume
	pmList = ImageListNote("Outlines/");
	Dialog.create("Resume segmentation");
	Dialog.addMessage(pmCount);
	if (pmList != "") Dialog.addMessage(pmList);
	Dialog.addChoice("Action", newArray("Resume", "Overwrite saved images"), "Resume");
	Dialog.show();
	//StartNewRun closes the Log itself now - it is the one place that knows the
	//deletes have just happened, and duplicating the call here meant a later
	//edit to one of them could silently diverge from the other.
	if (Dialog.getChoice() != "Resume") StartNewRun();
	else ImageListApply("Outlines/", "Cell separation");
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

/* PriorOutputsAsk, answered in a repeat from it (RepeatRunAnswer): the files
 * are deleted when the repeat overwrites, or resumes, since what a resumed run
 * with nothing separated finds is its own (a crop part written as it stopped),
 * and the repeat stops otherwise (RepeatStop). Asked as ever with no repeat.
 * True to discard, as PriorOutputsAsk returns, and false with nothing on disk.
 */
function PriorOutputsAnswer() {
	poxOnDisk = PriorOutputCount();
	if (poxOnDisk == 0) return false;
	poxAnswer = RepeatRunAnswer(false);
	if (poxAnswer == "stop") RepeatStop("Segmentation");
	if (poxAnswer == "overwrite") return true;
	poxAsk = PriorOutputsAsk();
	return poxAsk;
}

/* ConfirmDespite's warning in a repeat (RepeatValue), where no one is there to
 * continue past it: Image processing left part way or superseded inside a
 * repeat is a fault, so the run stops on the warning (the main body), and says
 * why. "" when no repeat runs or there is no warning: ConfirmDespite then
 * asks as ever.
 */
function DespiteInRepeat(dirWarning) {
	if (dirWarning == "") return "";
	dirRepeat = RepeatValue("source");
	if (dirRepeat == "") return "";
	dirOut = dirWarning + "\n \nThe rest of the repeat analysis runs without you, so it cannot continue\n"
		+ "past this and stops here.";
	return dirOut;
}

/* True when Image processing built its current manifest after this one was
 * built: Temp/Images has been rewritten since, under the same names, so what
 * this manifest already saved came from images that are gone. Compared by
 * the two manifests' Created stamps, the test InterruptedFinishPending makes on
 * the trail; a manifest without one cannot be placed, and reads as not newer.
 *
 * BYTE-IDENTICAL in Cell separation and Draw ROIs, with ManifestCreatedN,
 * StaleSeparationNote, PriorOutputsAsk, PriorOutputsMaker and the functions of
 * the one selection set both branches share (PriorOutputCount,
 * DiscardPriorOutputs, ClearPriorOutputs, ClearSelectionFiles,
 * CountSelectionFiles, StampSelectionKind). Change one, change both -
 * verify.sh checks the pair.
 */
function ImagesNewerThanManifest() {
	inmMade = ManifestCreatedN(MetaLine);
	if (isNaN(inmMade)) return false;
	inmPath = DocFile("Image processing manifest.csv");
	if (!File.exists(inmPath)) return false;
	inmLines = split(File.openAsString(inmPath), "\n\r");
	if (inmLines.length < 1) return false;
	inmBuilt = ManifestCreatedN(inmLines[0]);
	if (isNaN(inmBuilt)) return false;
	//Not "return a > b": return does not evaluate a comparison [rulebook]
	if (inmBuilt > inmMade) return true;
	return false;
}

//A manifest's Created stamp as one number, yyyyMMddHHmmss; NaN without one
function ManifestCreatedN(mcMeta) {
	mcAt = indexOf(mcMeta, "Created=");
	if (mcAt < 0) return NaN;
	mcMade = substring(mcMeta, mcAt + 8);
	mcComma = indexOf(mcMade, ",");
	if (mcComma >= 0) mcMade = substring(mcMade, 0, mcComma);
	mcDigits = OnlyDigits(mcMade);
	return parseFloat(mcDigits);
}

function StaleSeparationNote() {
	return "Image processing has run again since this run started, so what is saved\n"
		+ "was made from the earlier images. Overwrite to start over on the new ones.";
}

/* Saved outputs a fresh run would land on top of, and whether to discard them.
 * Asked before a manifest with nothing done in it is used or built: any
 * output on disk then belongs to no run this manifest records - an earlier
 * run whose manifest is gone (deleted with the documentation, or never moved
 * by MigrateFlatDocs), or a crop part written as a run crashed. New outputs
 * reuse their names, so keeping them mixes two sets.
 *
 * Returns true to discard, after BuildManifest - which exits when Temp/Images
 * holds nothing, and nothing must be deleted then (see StartNewRun).
 * Exit, the default, leaves everything as it is. Counts only: blinded.
 */
function PriorOutputsAsk() {
	poaOnDisk = PriorOutputCount();
	if (poaOnDisk == 0) return false;
	poaMaker = PriorOutputsMaker();
	Dialog.create("Saved files from an earlier run");
	Dialog.addMessage("" + RecordCount(poaOnDisk, "file", "files") + " from an earlier run are on disk." + poaMaker + "\n"
		+ "The new files use the same names, so keeping the old ones would mix the two sets.");
	Dialog.addChoice("Action", newArray("Exit", "Delete them and start"), "Exit");
	Dialog.show();
	if (Dialog.getChoice() == "Exit") exit;
	return true;
}

/* Which branch made the selections a fresh run would delete, as a line for
 * PriorOutputsAsk, or "" when that cannot be told. BOTH BRANCHES SAVE TO THE
 * SAME FOLDERS, so the set on disk can be the other branch's, and the operator
 * is told before it goes. Read off the first selection found, from the
 * FluoroMAP.Outline stamp every macro 3 puts on what it saves
 * (StampSelectionKind); a selection saved before the stamp existed carries
 * none, and nothing is said. Opened hidden; names nothing, so it is blind.
 */
function PriorOutputsMaker() {
	pomPath = "";
	pomSubs = newArray("Individual Selections/", "Timecourse Selections/", "FRAP Series/");
	pomRoot = ResultsRoot();
	if (!File.isDirectory(pomRoot)) return "";
	pomFolders = CleanFileList(pomRoot);
	for (pomS = 0; pomS < pomSubs.length; pomS++) {
		for (pomF = 0; pomF < pomFolders.length; pomF++) {
			if (pomPath != "") continue;
			if (!endsWith(pomFolders[pomF], "/")) continue;
			pomSkip = IsReservedFolder(pomFolders[pomF]);
			if (pomSkip) continue;
			pomDir = pomRoot + pomFolders[pomF] + pomSubs[pomS];
			if (!File.isDirectory(pomDir)) continue;
			pomFiles = CleanFileList(pomDir);
			for (pomI = 0; pomI < pomFiles.length; pomI++) {
				if (pomPath != "") continue;
				if (endsWith(toLowerCase(pomFiles[pomI]), ".zip")) pomPath = pomDir + pomFiles[pomI];
			}
		}
	}
	if (pomPath == "") return "";
	if (File.length(pomPath) == 0) return "";
	pomWas = is("Batch Mode");
	setBatchMode(true);
	open(pomPath);
	pomId = getImageID();
	pomOutline = Property.get("FluoroMAP.Outline");
	selectImage(pomId);
	close();
	if (!pomWas) setBatchMode(false);
	if (pomOutline == "Thresholded") return "\nThey were made by Thresholded segmentation.";
	if (pomOutline == "Cellpose") return "\nThey were made by Cellpose segmentation.";
	if (pomOutline == "Hand-drawn") return "\nThey were drawn in Hand-drawn segmentation.";
	return "";
}

/* True when a finished manifest's run never reached its end: every image was
 * processed, but the trail entry, the Segmentation record and the Temp cleanup
 * never happened. It happens with the manifest open in another program as
 * the run finished. The caller has already found Temp/Images holding images.
 *
 * THREE TESTS, all on files:
 *   - no current Segmentation record. Every run retires it on the way in and only
 *     its end writes one, so a finished run that ended properly has one.
 *   - no Image processing trail entry newer than this manifest. One means Image
 *     processing re-ran since, so Temp/Images holds new images, what is on disk
 *     was made from the old ones, and a record would pair it with the new
 *     settings. Overwrite is the answer there, and stays offered.
 *   - no trail entry of this stage newer than this manifest: its end did happen.
 * A manifest without a Created stamp cannot be placed, so it is never offered.
 *
 * BYTE-IDENTICAL in Draw ROIs. Change one, change both - verify.sh checks the
 * pair.
 */
function InterruptedFinishPending() {
	ifpRec = ProcessingRecordPath();
	if (File.exists(ifpRec)) return false;
	ifpAt = indexOf(MetaLine, "Created=");
	if (ifpAt < 0) return false;
	ifpMade = substring(MetaLine, ifpAt + 8);
	ifpComma = indexOf(ifpMade, ",");
	if (ifpComma >= 0) ifpMade = substring(ifpMade, 0, ifpComma);
	ifpDigits = OnlyDigits(ifpMade);
	ifpMadeN = parseFloat(ifpDigits);
	if (isNaN(ifpMadeN)) return false;
	ifpFiles = CleanFileList(DocTrail);
	for (ifp = 0; ifp < ifpFiles.length; ifp++) {
		if (!endsWith(ifpFiles[ifp], " trail.txt")) continue;
		ifpText = File.openAsString(DocTrail + ifpFiles[ifp]);
		ifpOrd = TrailField(ifpText, "Ordinal");
		if (ifpOrd != "4") {
			if (ifpOrd != "5") continue;
		}
		ifpWhen = TrailField(ifpText, "When");
		ifpDigits = OnlyDigits(ifpWhen);
		ifpWhenN = parseFloat(ifpDigits);
		if (isNaN(ifpWhenN)) continue;
		if (ifpWhenN > ifpMadeN) return false;
	}
	return true;
}

/* CELLS PHOTOGRAPHED TWICE, found by a step at the end of Image processing
 * that must give no false positives.
 * Two images of one condition whose fields overlap can each hold the same cell,
 * and both copies would be measured. After the last image is saved, and before
 * anything counts the selections, each condition's Individual Selections/ is
 * handed to the compiled check (Shared scripts/Repeated cells.groovy, whose
 * header has the method and the rule): it names each extra copy and the copy
 * it repeats, and the extra copy is MOVED, never deleted, to Individual
 * Selections/Repeated cells/. Not Rejected Images/: Quality check's "Restore
 * images and start over" brings those back. Each move is a row of
 * Diagnostics/Repeated cells.csv, written as it happens.
 *
 * It never asks and has no setting, so a repeat runs it as a first run does.
 * Left alone: an experiment that keeps z (its selections have twins in 3D
 * Selections/), Timecourse Selections/ (frames of one series are the same cells
 * by design), a condition with one image, and any condition the check refuses
 * (selections without their place in the field, or not 2D stills).
 *
 * NOTHING IN IT STOPS THE RUN. A helper that cannot load, an error in one
 * condition, a move that fails, a list file with another header: each leaves
 * the cells where they are and says so in the record and on the end-of-run
 * window. A file is moved only when it, its kept copy and no namesake in
 * Repeated cells/ are on disk.
 *
 * Sets RepeatedMoved, RepeatedRecord (the record's line, counted from disk so a
 * finished interrupted run counts the moves made before it stopped) and
 * RepeatedEnd (the end-of-run window's line).
 */
function RepeatedCellsCheck() {
	RepeatedMoved = 0;
	RepeatedRecord = "";
	RepeatedEnd = "";
	if (KeepZ) {
		RepeatedRecord = "  Repeated cells: not looked for, the selections keep their z planes\n";
		return;
	}
	rcHead = "Condition,Selection_Moved,Same_Cell_Kept,Why,Detail_Match";
	rcList = DocFile("Repeated cells.csv");
	rcWhyNot = "";
	if (File.exists(rcList)) {
		rcText = File.openAsString(rcList);
		rcRows = split(rcText, "\n\r");
		if (rcRows.length > 0) {
			if (rcRows[0] != rcHead) rcWhyNot = "Diagnostics/Repeated cells.csv has another header";
		}
	}
	if (rcWhyNot == "") rcWhyNot = RepeatedCellsLoad();
	if (rcWhyNot != "") {
		RepeatedRecord = "  Repeated cells: not looked for, " + rcWhyNot + "\n";
		RepeatedEnd = "\n \nCells photographed twice were not looked for:\n" + rcWhyNot;
		return;
	}
	rcStart = getTime();
	rcRoot = ResultsRoot();
	rcConds = newArray(0);
	if (File.isDirectory(rcRoot)) rcConds = CleanFileList(rcRoot);
	//Conditions left alone, a line a reason: "<why>: <condition>, <condition>"
	rcWhys = newArray(0);
	rcWho = newArray(0);
	rcFailed = "";
	//Conditions the check ran on
	rcLooked = 0;
	for (rc = 0; rc < rcConds.length; rc++) {
		if (!endsWith(rcConds[rc], "/")) continue;
		rcSkip = IsReservedFolder(rcConds[rc]);
		if (rcSkip) continue;
		rcFolder = rcRoot + rcConds[rc] + "Individual Selections/";
		if (!File.isDirectory(rcFolder)) continue;
		rcCond = substring(rcConds[rc], 0, lengthOf(rcConds[rc]) - 1);
		showStatus("Looking for cells photographed twice: " + rcCond);
		rcOld = call("java.lang.System.setProperty", "fluoromap.repeatedcells.args", "check|" + rcFolder);
		rcOut = call("ij.IJ.getProperty", "fluoromap.repeatedcells.obj");
		if (startsWith(rcOut, "SKIP|")) {
			rcWhy = substring(rcOut, 5);
			if (rcWhy == "one image") continue;
			rcAt = -1;
			for (rw = 0; rw < rcWhys.length; rw++) {
				if (rcWhys[rw] == rcWhy) rcAt = rw;
			}
			if (rcAt < 0) {
				rcWhys = Array.concat(rcWhys, rcWhy);
				rcWho = Array.concat(rcWho, rcCond);
			} else rcWho[rcAt] = rcWho[rcAt] + ", " + rcCond;
			continue;
		}
		rcLines = split(rcOut, "\n");
		if (!startsWith(rcOut, "OK|")) {
			rcFailed = rcFailed + "  " + rcCond + ": " + rcLines[0] + "\n";
			continue;
		}
		rcLooked++;
		for (rl = 1; rl < rcLines.length; rl++) {
			rcPart = split(rcLines[rl], "\t");
			if (rcPart.length < 4) continue;
			rcOne = RepeatedCellMove(rcFolder, rcCond, rcPart[0], rcPart[1], rcPart[2], rcPart[3]);
			RepeatedMoved = RepeatedMoved + rcOne;
		}
	}
	showStatus("");
	rcSecs = (getTime() - rcStart) / 1000;
	rcTook = "";
	if (rcSecs >= 1) rcTook = " (took " + d2s(rcSecs, 0) + " s)";
	rcOnDisk = CountSelectionsUnder("Individual Selections/Repeated cells/");
	rcNoun = SelectionNoun(rcOnDisk);
	if (rcOnDisk > 0) RepeatedRecord = "  Repeated cells: " + d2s(rcOnDisk, 0) + " " + rcNoun + " photographed twice moved to Individual Selections/Repeated cells/, each named with the copy kept in Diagnostics/Repeated cells.csv" + rcTook + "\n";
	else if (rcLooked > 0) RepeatedRecord = "  Repeated cells: none found" + rcTook + "\n";
	else {
		//Every condition was left alone: one image each here, any other reason on its own line below
		RepeatedRecord = "";
		if (rcWhys.length == 0 && rcFailed == "") RepeatedRecord = "  Repeated cells: not looked for, no condition has two images\n";
	}
	for (rw = 0; rw < rcWhys.length; rw++) RepeatedRecord = RepeatedRecord + "  Repeated cells not looked for, " + rcWhys[rw] + ": " + rcWho[rw] + "\n";
	if (rcFailed != "") RepeatedRecord = RepeatedRecord + "  Conditions where looking for repeated cells failed, nothing moved:\n" + rcFailed;
	rcNoun = SelectionNoun(RepeatedMoved);
	RepeatedEnd = "\n" + d2s(RepeatedMoved, 0) + " " + rcNoun + " photographed twice moved to Repeated cells";
	if (rcFailed != "") RepeatedEnd = RepeatedEnd + "\nLooking for them failed in some conditions. See the Segmentation record";
}

/* One extra copy moved to Repeated cells/ and listed. 1 when it moved, 0 when it
 * stays: either file gone from the folder, a namesake already in Repeated
 * cells/, or a rename that failed.
 */
function RepeatedCellMove(rmFolder, rmCond, rmName, rmKept, rmWhy, rmMatch) {
	if (!File.exists(rmFolder + rmName)) return 0;
	if (!File.exists(rmFolder + rmKept)) return 0;
	rmDir = rmFolder + "Repeated cells/";
	if (!File.isDirectory(rmDir)) File.makeDirectory(rmDir);
	if (File.exists(rmDir + rmName)) return 0;
	rmOk = File.rename(rmFolder + rmName, rmDir + rmName);
	if (!rmOk) return 0;
	rmList = DocFile("Repeated cells.csv");
	WaitUntilWritable(rmList);
	if (!File.exists(rmList)) File.append("Condition,Selection_Moved,Same_Cell_Kept,Why,Detail_Match", rmList);
	rmRow = CsvSafe(rmCond);
	rmRow = rmRow + "," + CsvSafe(rmName) + "," + CsvSafe(rmKept) + "," + CsvSafe(rmWhy) + "," + rmMatch;
	WaitUntilWritable(rmList);
	File.append(rmRow, rmList);
	return 1;
}

/* The repeated cells check's helper, from FluoroMAP's compiled helpers as
 * CompiledLoad reaches them, kept in ImageJ's property store as
 * fluoromap.repeatedcells.obj. Unlike CompiledLoad it never stops the run: it
 * returns "" when the helper is ready and otherwise why not, and the check is
 * then left out (RepeatedCellsCheck). A harness whose argument is not the root
 * sets RepeatedCellsRoot (the routines never do), and the helper is then
 * compiled from that root's Shared scripts once per session, as Objects3DLoad
 * compiles its own.
 */
function RepeatedCellsLoad() {
	rlFile = "Repeated cells.groovy";
	rlRoot = RepeatedCellsRoot;
	if (rlRoot == "") rlRoot = getArgument();
	if (rlRoot == "") return "FluoroMAP was not started from its main menu";
	rlRoot = replace(rlRoot, "\\\\", "/");
	if (!endsWith(rlRoot, "/")) rlRoot = rlRoot + "/";
	rlPath = rlRoot + "Shared scripts/" + rlFile;
	rlStamp = "";
	if (RepeatedCellsRoot != "") {
		if (!File.exists(rlPath)) return "its helper is missing (" + rlPath + ")";
		rlKey = "src " + rlPath + " " + d2s(File.length(rlPath), 0) + " " + File.lastModified(rlPath);
	} else if (File.exists(rlRoot + "Build.txt")) {
		rlStamp = File.openAsString(rlRoot + "Build.txt");
		rlStamp = String.trim(rlStamp);
		rlKey = "jar " + rlStamp;
	} else {
		if (!File.exists(rlPath)) return "its helper is missing (" + rlPath + ")";
		rlKey = "jar " + rlPath + " " + d2s(File.length(rlPath), 0) + " " + File.lastModified(rlPath);
	}
	rlHave = call("ij.IJ.getProperty", "fluoromap.repeatedcells.key");
	if (rlHave == rlKey) return "";
	rlSrc = "0";
	if (RepeatedCellsRoot != "") rlSrc = "1";
	rlOld = call("java.lang.System.setProperty", "fluoromap.load.file", rlFile);
	rlOld = call("java.lang.System.setProperty", "fluoromap.load.path", rlPath);
	rlOld = call("java.lang.System.setProperty", "fluoromap.load.stamp", rlStamp);
	rlOld = call("java.lang.System.setProperty", "fluoromap.load.want", rlKey);
	rlOld = call("java.lang.System.setProperty", "fluoromap.load.source", rlSrc);
	rlCode = "var r;\n"
		+ "try {\n"
		+ "  var sp = Packages.java.lang.System;\n"
		+ "  var cl = Packages.ij.IJ.getClassLoader();\n"
		+ "  var p = String(sp.getProperty('fluoromap.load.path'));\n"
		+ "  var cls;\n"
		+ "  if (String(sp.getProperty('fluoromap.load.source')) === '1') {\n"
		+ "    var src = String(new Packages.java.lang.String(Packages.java.nio.file.Files.readAllBytes(new Packages.java.io.File(p).toPath()), 'UTF-8'));\n"
		+ "    cls = new Packages.groovy.lang.GroovyClassLoader(cl).parseClass(src);\n"
		+ "  } else {\n"
		+ "    var build = null;\n"
		+ "    try { build = Packages.java.lang.Class.forName('FluoroMapBuild', true, cl); } catch (e0) { throw 'NOJAR|'; }\n"
		+ "    var stamp = String(sp.getProperty('fluoromap.load.stamp'));\n"
		+ "    if (stamp !== '') {\n"
		+ "      if (String(build.getField('STAMP').get(null)) !== stamp) throw 'STALE|';\n"
		+ "    } else {\n"
		+ "      var d = Packages.java.security.MessageDigest.getInstance('SHA-256').digest(\n"
		+ "        Packages.java.nio.file.Files.readAllBytes(new Packages.java.io.File(p).toPath()));\n"
		+ "      var h = '';\n"
		+ "      for (var i = 0; i < d.length; i++) { var b = d[i] & 255; h = h + (b < 16 ? '0' : '') + b.toString(16); }\n"
		+ "      var have = '|' + String(build.getField('SOURCES').get(null)) + '|';\n"
		+ "      if (have.indexOf('|' + String(sp.getProperty('fluoromap.load.file')) + '=' + h + '|') < 0) throw 'CHANGED|';\n"
		+ "    }\n"
		+ "    cls = Packages.java.lang.Class.forName('FluoroMapRepeatedCells', true, cl);\n"
		+ "  }\n"
		+ "  Packages.ij.IJ.setProperty('fluoromap.repeatedcells.obj', cls.newInstance());\n"
		+ "  Packages.ij.IJ.setProperty('fluoromap.repeatedcells.key', String(sp.getProperty('fluoromap.load.want')));\n"
		+ "  r = 'OK';\n"
		+ "} catch (e) {\n"
		+ "  r = String(e);\n"
		+ "}\n"
		+ "r;";
	rlOut = eval("script", rlCode);
	if (rlOut == "OK") return "";
	if (startsWith(rlOut, "NOJAR|")) return "FluoroMAP's helper file is not installed";
	if (startsWith(rlOut, "STALE|")) return "FluoroMAP's helper file is from another version";
	if (startsWith(rlOut, "CHANGED|")) return "its helper was changed since the compiled helpers were built";
	if (rlOut == "") rlOut = "no answer";
	return "its helper did not load (" + rlOut + ")";
}

/* What kept its planes, for the record: counted in the folders, so a run
 * resumed says it for the whole set, as "Selections saved" beside it does. What
 * could not is this sitting's own count, with its reason: no file says so. ""
 * for an experiment with no z stacks.
 */
function KeptZLines() {
	if (!KeepZ) return "";
	kzlOut = "";
	kzlFlat = CountSelectionsUnder("3D Selections/");
	kzlSeries = CountSelectionsUnder("Timecourse 3D Selections/");
	if (kzlFlat > 0 || kzlSeries == 0) {
		kzlWords = RecordCount(kzlFlat, "selection", "selections");
		kzlOut = kzlOut + "  Z planes kept: " + kzlWords + ", in 3D Selections/\n";
	}
	if (kzlSeries > 0) {
		kzlWords = RecordCount(kzlSeries, "selection", "selections");
		kzlOut = kzlOut + "  Z planes and frames kept: " + kzlWords + ", in Timecourse 3D Selections/\n";
	}
	kzlNot = KeptZRefused();
	if (kzlNot != "") kzlOut = kzlOut + "  " + kzlNot + "\n";
	return kzlOut;
}

//What could not keep its planes in this sitting, and the first reason, "" for none
function KeptZRefused() {
	kzrOut = "";
	if (KeptNoStack > 0) kzrOut = RecordCount(KeptNoStack, "image", "images");
	if (KeptRefused > 0) {
		if (kzrOut != "") kzrOut = kzrOut + " and ";
		kzrCells = RecordCount(KeptRefused, "selection", "selections");
		kzrOut = kzrOut + kzrCells;
	}
	if (kzrOut != "") kzrOut = kzrOut + " could not keep z: " + KeptWhy;
	return kzrOut;
}

/* The end of the main body, for a run that separated every image and stopped
 * before it: the trail entry, the Segmentation record, then FileCleanup. Exits.
 *
 * The trail says what happened. This run's own count of cells saved went with
 * it, so the entry carries the cell files on disk and not a per-run figure.
 */
function FinishInterruptedRun() {
	ConsolidateManifest();
	RepeatedCellsCheck();
	firOnDisk = CountSelectionFiles();
	RecordStageCount("CellsSaved", firOnDisk);
	firCheck = StageCheck("ProcessedOutputs", "Image processing", RelPaths.length);
	firBody = SeparationSettingsLines();
	firBody = firBody + PartialRecordLine(PartialNote) + ResumeNote;
	firZ = KeptZLines();
	firBody = firBody + firZ;
	firBody = firBody + "  Selections saved: " + d2s(firOnDisk, 0) + " (the run stopped before its end, which was finished later)\n";
	firBody = firBody + RepeatedRecord;
	firRepeat = SeparationRepeatSettings();
	RecordStageSection(5, "Segmentation", firBody, firRepeat);
	firHead = RecordHeader();
	CanonizeProcessingRecord(firHead, "");
	SaveZAnswerToSettings();
	FileCleanup();
	setBatchMode(false);
	//As on the main completion path: emptied, not closed, and guarded on isOpen
	if (isOpen("ROI Manager")) roiManager("reset");
	close("Log");
	endMsg = "Interrupted run finished\n" + RecordCount(RelPaths.length, "image", "images") + " . " + RecordCount(firOnDisk, "selection file", "selection files") + " on disk" + RepeatedEnd + "\nSegmentation record written\nTemp data cleared" + firCheck;
	endMsg = WithStepBefore(endMsg);
	endMore = NothingToCheck();
	EndOfRun("Segmentation complete", endMsg, "", endMore);
	exit;
}

/* BuildManifest runs before the cells are cleared, and exits the macro if it
 * finds nothing to analyze. That ordering matters: after a completed run
 * FileCleanup has already removed Temp/Images, so a "start over" here has no
 * source images - and clearing first would destroy the saved cells without
 * being able to regenerate them.
 */
function StartNewRun() {
	ResetManifest();
	BuildManifest();
	DiscardPriorOutputs();
	/* The calls above delete the previous run's manifest, progress file
	 * and outputs, and the first operator dialog of the new run opens straight
	 * behind them - so whatever they left in the Log sits on top of it. Nothing
	 * worth keeping has been written at this point: this is the start of a run.
	 * 3.5 Optional quality check has closed the Log here for the same reason
	 * for some time; the other three copies simply had not been brought into
	 * line with it.
	 */
	close("Log");
}

/* The previous run's outputs, gone: after BuildManifest, by StartNewRun and by
 * the fresh-start paths in PrepareRun that PriorOutputsAsk cleared.
 */
function DiscardPriorOutputs() {
	//Before the selections go: a record must never describe files that are not there
	InvalidateProcessingRecord();
	ClearPriorOutputs();
	//The field backgrounds describe the selections, so their audit goes with
	//them. RecordFieldBackground starts it again with its header.
	snrBg = DocFile("Field background.csv");
	if (File.exists(snrBg)) snrOk = File.delete(snrBg);
	//So does the cell position map; Save starts it again with its header
	snrPos = DocFile("Cell positions.csv");
	if (File.exists(snrPos)) snrOk = File.delete(snrPos);
	//And the list of cells photographed twice, whose copies ClearPriorOutputs took
	snrRep = DocFile("Repeated cells.csv");
	if (File.exists(snrRep)) snrOk = File.delete(snrRep);
}

//Every file ClearPriorOutputs would delete, counted - see PriorOutputsAsk
function PriorOutputCount() {
	pocOut = CountSelectionFiles();
	pocOut = pocOut + CountSelectionsUnder("Individual Selections/Rejected Images/");
	pocOut = pocOut + CountSelectionsUnder("Individual Selections/Repeated cells/");
	pocOut = pocOut + CountSelectionsUnder("FRAP Series/");
	return pocOut;
}

/* Both files the loop opens for one entry: the image and its cell mask. Either
 * one missing is an entry that cannot be separated.
 */
function SeparationSourceOnDisk(rel) {
	ssoCut = lastIndexOf(rel, "/") + 1;
	ssoTemp = FilePath + substring(rel, 0, ssoCut) + "Temp/";
	ssoName = substring(rel, ssoCut);
	if (!File.exists(ssoTemp + "Images/" + ssoName)) return false;
	if (!File.exists(ssoTemp + "Outlines/" + ssoName)) return false;
	return true;
}

//Whether BuildManifest would find anything at all - the same walk, stopped at
//the first condition holding an image.
function SeparationImagesOnDisk() {
	sioFolders = CleanFileList(FilePath);
	for (sio = 0; sio < sioFolders.length; sio++) {
		if (!endsWith(sioFolders[sio], "/")) continue;
		sioSkip = IsReservedFolder(sioFolders[sio]);
		if (sioSkip) continue;
		sioHit = FolderHasMatch(FilePath + sioFolders[sio] + "Temp/Images/", ".tif");
		if (sioHit) return true;
	}
	return false;
}

//Nothing here can be separated, and nothing after Setup can put it back
function NoSeparationSource() {
	exit("The images this program separates are no longer on disk.\n \n"
		+ "Temp/ is cleared when Segmentation finishes. To separate again,\n"
		+ "run Setup again, then Image processing.");
}

function BuildManifest() {
	folders = CleanFileList(FilePath);
	rel = newArray(0);
	//Which files each joined series was built from - see SeriesSaturationExcluded
	LoadSeriesSources();
	UnmappedSeries = 0;

	for (f = 0; f < folders.length; f++) {
		if (!endsWith(folders[f], "/")) continue;
		//Assigned first as house style; a call inside an if() is legal [TESTED]
		resSkip = IsReservedFolder(folders[f]);
		if (resSkip) continue;
		imgFolder = FilePath + folders[f] + "Temp/Images/";
		if (!File.isDirectory(imgFolder)) continue;
		files = CleanFileList(imgFolder);
		bmCondName = folders[f];
		if (endsWith(bmCondName, "/")) bmCondName = substring(bmCondName, 0, lengthOf(bmCondName) - 1);
		//Joined when Setup's series step planned this condition's series: the
		//boundary manifest names them, as Timecourse assembly recorded them
		bmCondKey = CsvSafe(bmCondName);
		bmJoined = 0;
		for (bmB = 0; bmB < BndCond.length; bmB++) {
			//Case-sensitive: == between strings ignores case, and a folder name does not
			if (lengthOf(BndCond[bmB]) != lengthOf(bmCondKey)) continue;
			if (startsWith(BndCond[bmB], bmCondKey)) bmJoined = 1;
		}
		for (g = 0; g < files.length; g++) {
			//Case-insensitive, to agree with every other file filter in the set
			if (!endsWith(toLowerCase(files[g]), ".tif")) continue;
			// Excluded images never enter the manifest, so they never count toward the total
			//Keyed by condition and file, as macro 2 wrote it - see ExclusionKey
			//Assigned first as house style; a call inside an if() is legal [TESTED]
			exKey = ExclusionKey(folders[f], files[g]);
			skip = IsExcluded(exKey);
			/* A joined series is judged by the files it was built from. This is the
			 * only place an exclusion made after macro 2 built its manifest is
			 * applied - a QC rerun and then Exit, or a resume - so without it a
			 * series excluded then would be separated anyway.
			 *
			 * Blinding: a series excluded here is named in the skip record, because
			 * it leaves the run and is never judged. A series with no rows stays in
			 * the run, so it is counted for the completion dialog and never named.
			 */
			bmMap = 0;
			if (bmJoined) bmMap = 1;
			if (skip) bmMap = 0;
			if (ExcludedNames.length == 0) bmMap = 0;
			if (bmMap == 1) {
				bmVia = SeriesSaturationExcluded(bmCondName, files[g]);
				if (bmVia == 1) {
					skip = true;
					bmSafeSeries = CsvSafe(files[g]);
					bmSafeSource = CsvSafe(SeriesFlaggedSource);
					bmViaRow = bmSafeSeries + ",Cell separation,Excluded as saturated - joined from " + bmSafeSource;
					EnsureDocCsvHeader("Skipped images - processing.csv", "Filename,Stage,Reason");
					AppendDocRow("Skipped images - processing.csv", bmViaRow);
				}
				if (bmVia == -1) UnmappedSeries++;
			}
			if (skip) continue;
			rel = Array.concat(rel, folders[f] + files[g]);
		}
	}

	if (rel.length == 0) {
		waitForUser("No images found", "No images were found under Temp/Images. Nothing to analyze.");
		exit;
	}

	// Sorted before shuffling so the recorded seed describes a defined starting order
	Array.sort(rel);

	Seed = getTime();
	random("seed", Seed);
	keys = newArray(rel.length);
	for (g = 0; g < rel.length; g++) keys[g] = random;
	shuffleOrder = Array.rankPositions(keys);

	RelPaths = newArray(rel.length);
	for (g = 0; g < rel.length; g++) RelPaths[g] = rel[shuffleOrder[g]];
	Analyzed = newArray(rel.length);
	Drawn = newArray(rel.length);
	//A new list is a new run: no earlier list's answers are saved under it
	ClearDrawnAnswers();

	MetaLine = "Seed=" + d2s(Seed, 0) + ",Total=" + rel.length + ",Created=" + TimeStamp();

	out = MetaLine + "\n";
	out = out + "Index,RelativePath,Analyzed\n";
	for (g = 0; g < RelPaths.length; g++) {
		out = out + g + "," + RelPaths[g] + ",0\n";
	}
	WaitUntilWritable(ManifestPath);
	File.saveString(out, ManifestPath);
}

// Rows are parsed on first and last comma, not by splitting, so a comma
// in a condition folder name does not shift the columns.
function ReadManifest() {
	lines = split(File.openAsString(ManifestPath), "\n\r");
	MetaLine = lines[0];

	Seed = 0;
	if (startsWith(MetaLine, "Seed=")) {
		firstComma = indexOf(MetaLine, ",");
		if (firstComma > 0) Seed = parseFloat(substring(MetaLine, 5, firstComma));
	}

	rows = lines.length - 2;
	if (rows < 0) rows = 0;
	RelPaths = newArray(rows);
	Analyzed = newArray(rows);
	Drawn = newArray(rows);

	for (r = 0; r < rows; r++) {
		line = lines[r + 2];
		c1 = indexOf(line, ",");
		c2 = lastIndexOf(line, ",");
		//A row cut short before its last comma - a write that did not finish -
		//holds no path, and substring would stop here on every run, unexplained
		if (c2 <= c1) exit("The image list is damaged. Row " + d2s(r + 1, 0) + " is incomplete, most likely because\n"
			+ "saving it was interrupted.\n \n" + ManifestPath + "\n \n"
			+ "Delete that file and run this program again.");
		RelPaths[r] = substring(line, c1 + 1, c2);
		Analyzed[r] = parseInt(substring(line, c2 + 1));
		if (isNaN(Analyzed[r])) Analyzed[r] = 0;
	}
}

/* Progress lines carry the path as well as the index. A line whose path does not
 * match the manifest row is a truncated write from a crash and is ignored.
 * Two kinds: "<index>,<path>" once an image's selections are all on disk
 * (Analyzed), and "drawn,<index>,<path>" once its answer is kept, before the
 * saving pass saves it (Drawn). The marker comes first, so a drawn line cut
 * short is never read as a saved one: it holds no path that matches.
 */
function ReadProgress() {
	if (!File.exists(ProgressPath)) return;
	plines = split(File.openAsString(ProgressPath), "\n\r");
	for (p = 0; p < plines.length; p++) {
		pLine = plines[p];
		pDrawn = 0;
		if (startsWith(pLine, "drawn,")) {
			pDrawn = 1;
			pLine = substring(pLine, lengthOf("drawn,"));
		}
		c = indexOf(pLine, ",");
		if (c < 0) continue;
		idx = parseInt(substring(pLine, 0, c));
		if (isNaN(idx)) continue;
		if (idx < 0 || idx >= RelPaths.length) continue;
		pRest = substring(pLine, c + 1);
		if (pRest != RelPaths[idx]) continue;
		if (pDrawn == 1) Drawn[idx] = 1;
		else Analyzed[idx] = 1;
	}
}

/* Merges the progress file into the manifest and removes the sidecar. The
 * drawn lines of images drawn and not saved stay in it, so a run that left one
 * (too large for the memory in the saving pass) keeps its drawing.
 */
function ConsolidateManifest() {
	out = MetaLine + "\n";
	out = out + "Index,RelativePath,Analyzed\n";
	cmKeep = "";
	for (g = 0; g < RelPaths.length; g++) {
		out = out + g + "," + RelPaths[g] + "," + Analyzed[g] + "\n";
		if (Analyzed[g] == 1) continue;
		if (Drawn[g] == 1) cmKeep = cmKeep + "drawn," + d2s(g, 0) + "," + RelPaths[g] + "\n";
	}
	WaitUntilWritable(ManifestPath);
	File.saveString(out, ManifestPath);
	if (File.exists(ProgressPath)) ok = File.delete(ProgressPath);
	if (cmKeep != "") File.saveString(cmKeep, ProgressPath);
}


/* "Delete them and start" and Overwrite delete the saved selections as well as
 * the manifest. Deleting only the manifest leaves the prior run's files on disk,
 * so a re-run producing fewer selections leaves a stale "Selection 5 <name>.zip"
 * behind to be measured alongside the new ones.
 *
 * ONE SELECTION SET PER EXPERIMENT, WHICHEVER BRANCH MADE IT. Both branches save
 * to the same folders, so this clears what either one wrote, and PriorOutputsAsk
 * says which it was before anything goes. They are walked in _FluoroMAP Results,
 * by its own condition folders, so a raw condition renamed since the set was cut
 * still has it cleared, never measured beside the new one:
 *   Individual Selections/   and its Rejected Images/: Quality check's rejects
 *                            and separated originals, or the integrity pass's.
 *                            Its files belong to the set being replaced and
 *                            names restart at Selection 1 per image, so a
 *                            leftover reject blocks a new one of the same name,
 *                            and Quality check's "Restore images and start
 *                            over" would bring the old set back
 *   and its Repeated cells/  the extra copies of cells photographed twice that
 *                            the set's own check moved aside
 *                            (RepeatedCellsCheck, in Cell separation)
 *   Timecourse Selections/   which folder a selection goes to is decided per
 *                            image by its frame count, so one run can fill both
 *   FRAP Series/             one file per series on the FRAP path; a series the
 *                            new run leaves out would keep its old file
 */
function ClearPriorOutputs() {
	cpoRoot = ResultsRoot();
	folders = newArray(0);
	if (File.isDirectory(cpoRoot)) folders = CleanFileList(cpoRoot);
	for (f = 0; f < folders.length; f++) {
		if (!endsWith(folders[f], "/")) continue;
		//Assigned first as house style; a call inside an if() is legal [TESTED]
		resSkip = IsReservedFolder(folders[f]);
		if (resSkip) continue;
		selFolder = cpoRoot + folders[f] + "Individual Selections/";
		ClearSelectionFiles(selFolder);
		rejectFolder = selFolder + "Rejected Images/";
		ClearSelectionFiles(rejectFolder);
		//Only succeeds if the folder is now empty, which is the intended check
		if (File.isDirectory(rejectFolder)) ok = File.delete(rejectFolder);
		repeatFolder = selFolder + "Repeated cells/";
		ClearSelectionFiles(repeatFolder);
		if (File.isDirectory(repeatFolder)) ok = File.delete(repeatFolder);
		ClearSelectionFiles(cpoRoot + folders[f] + "Timecourse Selections/");
		ClearSelectionFiles(cpoRoot + folders[f] + "FRAP Series/");
		//The z-kept twins of the set being replaced, kept this time or not, and
		//the ones Quality check set aside with that set's rejects
		ClearSelectionFiles(cpoRoot + folders[f] + "3D Selections/");
		ClearSelectionFiles(cpoRoot + folders[f] + "Timecourse 3D Selections/");
		cpoTwinRej = cpoRoot + folders[f] + "3D Selections/Rejected Images/";
		ClearSelectionFiles(cpoTwinRej);
		if (File.isDirectory(cpoTwinRej)) ok = File.delete(cpoTwinRej);
	}
	DeleteIfExists(IntegrityReportPath);
}

//One folder's selection files and nothing else in it, so the Rejected Images/
//subfolder the caller handles separately is left alone. A .tif is a selection
//too - every measurement routine reads both (IsSelectionFile) - so a set cut
//before selections were ZIPs goes with the rest, not left to be measured
//beside the new one.
function ClearSelectionFiles(folder) {
	if (!File.isDirectory(folder)) return;
	cstFiles = CleanFileList(folder);
	for (cst = 0; cst < cstFiles.length; cst++) {
		cstLow = toLowerCase(cstFiles[cst]);
		if (endsWith(cstLow, ".zip")) ok = File.delete(folder + cstFiles[cst]);
		if (endsWith(cstLow, ".tif")) ok = File.delete(folder + cstFiles[cst]);
	}
}

/* One image's selections in one folder - "Selection <n> <base>", .zip or .tif -
 * deleted, and nothing else: the number must be digits and the rest exactly the
 * base, case included, so "img1" never takes "Selection 3 img10.zip". Returns
 * how many went. Save calls it before it writes an image's selections: an image
 * is served again when a run stopped inside Save, whose progress line comes
 * after it, and the new attempt numbers from 1 again - with fewer cells, or
 * none, the earlier attempt's higher numbers stayed beside the new set and were
 * measured. An attempt writes Selection 1 first, so without one nothing was
 * written and the folder is not listed: an ordinary pass costs a file test.
 */
function ClearImageSelections(cisFolder, cisBase) {
	if (!File.isDirectory(cisFolder)) return 0;
	cisAny = 0;
	if (File.exists(cisFolder + "Selection 1 " + cisBase + ".zip")) cisAny = 1;
	if (File.exists(cisFolder + "Selection 1 " + cisBase + ".tif")) cisAny = 1;
	if (cisAny == 0) return 0;
	cisN = ImageSelectionsIn(cisFolder, cisBase, 1);
	return cisN;
}

//Every "Selection <n> <cisBase>" in the folder, whatever its number: counted, and
//deleted when cisDelete is 1. A resume's list check calls it with no Selection 1
//to go by: Quality check may have moved that one already.
function ImageSelectionsIn(cisFolder, cisBase, cisDelete) {
	if (!File.isDirectory(cisFolder)) return 0;
	cisFiles = CleanFileList(cisFolder);
	cisN = 0;
	for (cis = 0; cis < cisFiles.length; cis++) {
		cisName = cisFiles[cis];
		if (!startsWith(cisName, "Selection ")) continue;
		cisLow = toLowerCase(cisName);
		cisExt = 0;
		if (endsWith(cisLow, ".zip")) cisExt = 1;
		if (endsWith(cisLow, ".tif")) cisExt = 1;
		if (cisExt == 0) continue;
		cisStem = substring(cisName, lengthOf("Selection "), lengthOf(cisName) - 4);
		cisSp = indexOf(cisStem, " ");
		if (cisSp < 1) continue;
		cisNum = substring(cisStem, 0, cisSp);
		cisRest = substring(cisStem, cisSp + 1);
		cisDigits = OnlyDigits(cisNum);
		if (lengthOf(cisDigits) != lengthOf(cisNum)) continue;
		if (lengthOf(cisRest) != lengthOf(cisBase)) continue;
		if (!startsWith(cisRest, cisBase)) continue;
		if (cisDelete == 1) ok = File.delete(cisFolder + cisName);
		cisN++;
	}
	return cisN;
}

/* WHERE AN IMAGE'S ANSWER WAITS between the drawing pass and the saving pass:
 * <condition>/Temp/<DRAWN_FOLDER><image>.zip, for a list entry dapRel. Draw
 * ROIs keeps the outlines in Drawn outlines/ (KeepDrawnOutlines), Segmentation
 * the cut layer the brush painted in Drawn cuts/ (KeepCutLayer): a folder each,
 * so one program's answer is never read as the other's. Working state, so in
 * Temp/, which FileCleanup clears when the run ends. Byte-identical in both
 * macro 3s, with ClearDrawnAnswers, DrawnKeptCount, ImagesLeftToDraw,
 * KeptAnswerReads and SavedDrawnLine (verify.sh).
 */
function DrawnAnswerPath(dapRel) {
	dapCut = lastIndexOf(dapRel, "/") + 1;
	dapName = substring(dapRel, dapCut);
	if (endsWith(toLowerCase(dapName), ".tif")) dapName = substring(dapName, 0, lengthOf(dapName) - 4);
	dapOut = FilePath + substring(dapRel, 0, dapCut) + "Temp/" + DRAWN_FOLDER + dapName + ".zip";
	return dapOut;
}

/* Every kept answer in the experiment, gone: each condition's Drawn outlines/
 * and Drawn cuts/ in Temp/, and their ZIPs. Both programs' folders: the branch
 * is the experiment's, so a new list in either leaves the other's answers
 * nothing to belong to. BuildManifest calls it, so one list's answers are never
 * saved under another: every fresh run, rebuild and Overwrite builds a new list.
 */
function ClearDrawnAnswers() {
	cdaSubs = newArray("Drawn outlines/", "Drawn cuts/");
	cdaFolders = CleanFileList(FilePath);
	for (cda = 0; cda < cdaFolders.length; cda++) {
		if (!endsWith(cdaFolders[cda], "/")) continue;
		cdaSkip = IsReservedFolder(cdaFolders[cda]);
		if (cdaSkip) continue;
		for (cds = 0; cds < cdaSubs.length; cds++) {
			cdaDir = FilePath + cdaFolders[cda] + "Temp/" + cdaSubs[cds];
			if (!File.isDirectory(cdaDir)) continue;
			cdaFiles = CleanFileList(cdaDir);
			for (cdf = 0; cdf < cdaFiles.length; cdf++) {
				if (endsWith(toLowerCase(cdaFiles[cdf]), ".zip")) cdaOk = File.delete(cdaDir + cdaFiles[cdf]);
			}
			cdaOk = File.delete(cdaDir);
		}
	}
}

/* WHETHER A KEPT ANSWER READS BACK as it was kept: the ZIP read whole through
 * its checksum, in a script, so a broken one is an answer of 0 and not a macro
 * error, holding one entry; then opened, 8-bit, karW x karH with karN overlay
 * entries (-1 for any of the three). A save that fails part way, on a full disk
 * say, can leave a file that exists and does not open, and every resume would
 * stop on it. 1 or 0. Names nothing.
 */
function KeptAnswerReads(karPath, karW, karH, karN) {
	if (!File.exists(karPath)) return 0;
	if (File.length(karPath) <= 0) return 0;
	karQ = JsQuote(karPath);
	karZip = eval("script", "var ok = '0'; try { var z = new Packages.java.util.zip.ZipFile(" + karQ + "); var en = z.entries(); var n = 0;"
		+ " var b = Packages.java.lang.reflect.Array.newInstance(Packages.java.lang.Byte.TYPE, 65536);"
		+ " while (en.hasMoreElements()) { var s = z.getInputStream(en.nextElement()); while (s.read(b) > 0) { } s.close(); n++; }"
		+ " z.close(); if (n == 1) ok = '1'; } catch (x) { ok = '0'; } ok;");
	if (karZip != "1") return 0;
	setBatchMode(true);
	open(karPath);
	karId = getImageID();
	karOk = 1;
	if (bitDepth() != 8) karOk = 0;
	if (karW >= 0) {
		if (getWidth() != karW) karOk = 0;
	}
	if (karH >= 0) {
		if (getHeight() != karH) karOk = 0;
	}
	if (karN >= 0) {
		if (Overlay.size != karN) karOk = 0;
	}
	selectImage(karId);
	close();
	return karOk;
}

/* A DRAWN LINE IS BELIEVED ONLY AS FAR AS ITS FILE IS ON DISK: an image drawn
 * and not saved whose kept answer is gone is drawn again (Drawn set back to 0).
 * Returns how many images are drawn and waiting to be saved. After
 * ReadProgress.
 */
function DrawnKeptCount() {
	dkcN = 0;
	for (dkc = 0; dkc < RelPaths.length; dkc++) {
		if (Analyzed[dkc] == 1) continue;
		if (Drawn[dkc] != 1) continue;
		dkcPath = DrawnAnswerPath(RelPaths[dkc]);
		if (File.exists(dkcPath)) dkcN++;
		else Drawn[dkc] = 0;
	}
	return dkcN;
}

//The images on the list neither saved nor drawn: the drawing pass's
function ImagesLeftToDraw() {
	iltN = 0;
	for (ilt = 0; ilt < RelPaths.length; ilt++) {
		if (Analyzed[ilt] == 1) continue;
		if (Drawn[ilt] == 1) continue;
		iltN++;
	}
	return iltN;
}

/* How far a run that stopped got, for the Resume window: the images saved, and
 * those drawn and waiting to be saved. Counts only: blinded.
 */
function SavedDrawnLine(sdlSaved, sdlDrawn, sdlTotal) {
	sdlOut = d2s(sdlSaved, 0) + " of " + d2s(sdlTotal, 0) + " images saved.";
	if (sdlDrawn < 1) return sdlOut;
	sdlLeft = sdlTotal - sdlSaved - sdlDrawn;
	sdlMore = d2s(sdlDrawn, 0) + " more are drawn";
	sdlBe = "are";
	sdlThem = "them";
	if (sdlDrawn == 1) {
		sdlMore = "1 more is drawn";
		sdlBe = "is";
		sdlThem = "it";
	}
	if (sdlLeft < 1) {
		sdlOut = sdlOut + "\n" + sdlMore + ". Resume saves " + sdlThem + ", and there is nothing more to draw.";
		return sdlOut;
	}
	sdlRest = "the other " + d2s(sdlLeft, 0) + " are drawn";
	if (sdlLeft == 1) sdlRest = "the last image is drawn";
	sdlOut = sdlOut + "\n" + sdlMore + ", and " + sdlBe + " saved once " + sdlRest + ".";
	return sdlOut;
}

/* Selections on disk, across both folders a crop can go to.
 *
 * Not one or the other: which folder a crop lands in is decided per image by its
 * own frame count, so an experiment holding some flat conditions and some series
 * fills both in a single run. Counting Individual Selections/ alone reported 0
 * on a timecourse experiment after saving hundreds, and wrote that 0 into the
 * stage count the main menu renders - which reads as a stage that did nothing.
 * The FRAP path counts FRAP Series/ itself.
 */
function CountSelectionFiles() {
	csfFlat = CountSelectionsUnder("Individual Selections/");
	csfSeries = CountSelectionsUnder("Timecourse Selections/");
	return csfFlat + csfSeries;
}

/* CountTifsUnder for selections: every selection is saved as a ZIP (saveAs
 * "ZIP", lossless, the same ImageJ TIFF inside [TESTED]), and a set
 * cut before that is .tif, which every measurement routine still reads - so a
 * selection folder is counted by both, as the routines will measure it, and
 * CountTifsUnder is left counting the fields it counts everywhere else. An
 * independent recount from disk, as there, in _FluoroMAP Results's condition
 * folders, where the selections are saved.
 */
function CountSelectionsUnder(csuSub) {
	csuTotal = 0;
	csuRoot = ResultsRoot();
	if (!File.isDirectory(csuRoot)) return 0;
	csuFolders = CleanFileList(csuRoot);
	for (csu = 0; csu < csuFolders.length; csu++) {
		if (!endsWith(csuFolders[csu], "/")) continue;
		csuSkip = IsReservedFolder(csuFolders[csu]);
		if (csuSkip) continue;
		csuPath = csuRoot + csuFolders[csu] + csuSub;
		if (!File.isDirectory(csuPath)) continue;
		csuFiles = CleanFileList(csuPath);
		for (csj = 0; csj < csuFiles.length; csj++) {
			csjLow = toLowerCase(csuFiles[csj]);
			if (endsWith(csjLow, ".zip")) csuTotal++;
			if (endsWith(csjLow, ".tif")) csuTotal++;
		}
	}
	return csuTotal;
}

/* Which selection set a selection belongs to, and which Setup its images came
 * from, on the current image, before anything is cut from it. Both travel with
 * every crop, as FluoroMAP.Object does [TESTED]:
 *   FluoroMAP.SelectionSet  "S" and the digits of this run's image list's
 *       Created= stamp: the value Quality check calls CellSet, kept on a resume
 *       and new with every new set. The letter keeps it text in a spreadsheet,
 *       where 14 digits come back as 2.02611E+13.
 *   FluoroMAP.Prepared      the Prepared= stamp of the Image processing run that
 *       made these images. A routine compares it with the ledger's now
 *       (SelectionSetNote), so selections cut before Setup changed the images
 *       say so.
 * Byte-identical in both macro 3s, as is everything down to ImageListApply.
 */
function StampSelectionSet() {
	sssMade = ManifestCreatedN(MetaLine);
	if (isNaN(sssMade)) return;
	sssValue = "S" + d2s(sssMade, 0);
	Property.set("FluoroMAP.SelectionSet", sssValue);
	sssPrep = ImagesPreparedStamp();
	Property.set("FluoroMAP.Prepared", sssPrep);
}

//The Prepared= stamp on Image processing's manifest, "" with no manifest or none
function ImagesPreparedStamp() {
	ipsPath = DocFile("Image processing manifest.csv");
	if (!File.exists(ipsPath)) return "";
	ipsLines = split(File.openAsString(ipsPath), "\n\r");
	if (ipsLines.length < 1) return "";
	ipsAt = indexOf(ipsLines[0], "Prepared=");
	if (ipsAt < 0) return "";
	ipsOut = substring(ipsLines[0], ipsAt + 9);
	ipsEnd = indexOf(ipsOut, ",");
	if (ipsEnd >= 0) ipsOut = substring(ipsOut, 0, ipsEnd);
	return ipsOut;
}

/* A RESUME ASKS THE LIST AGAINST THE DISK AND THE EXCLUSIONS. The
 * list is only built once, so an exclusion Setup made since it was built applied
 * to nothing, and images Image processing finished after a part-way start were
 * never separated: only the end-of-run count said so. ImageListNote says what
 * has changed, in the Resume window, and ImageListApply does it once Resume is
 * chosen. Rows are marked and added, never removed: their indexes are the
 * progress file's, and Draw ROIs' Selection counts.csv.
 *
 * Whether a row of the list is excluded now, as BuildManifest would judge it.
 * LoadSeriesSources first.
 */
function ImageExcludedNow(ienRel) {
	ienCut = lastIndexOf(ienRel, "/") + 1;
	ienFolder = substring(ienRel, 0, ienCut);
	ienFile = substring(ienRel, ienCut);
	exKey = ExclusionKey(ienFolder, ienFile);
	ienHit = IsExcluded(exKey);
	if (ienHit) return 1;
	if (ExcludedNames.length == 0) return 0;
	ienCond = substring(ienFolder, 0, lengthOf(ienFolder) - 1);
	ienVia = SeriesSaturationExcluded(ienCond, ienFile);
	if (ienVia == 1) return 1;
	return 0;
}

//Whether this row's image still has selections saved
function ImageHasSelections(ihsRel) {
	ihsCut = lastIndexOf(ihsRel, "/") + 1;
	ihsDir = ResultsRoot();
	ihsDir = ihsDir + substring(ihsRel, 0, ihsCut);
	ihsBase = substring(ihsRel, ihsCut, lengthOf(ihsRel) - 4);
	ihsSubs = newArray("Individual Selections/", "Timecourse Selections/", "FRAP Series/", "Individual Selections/Repeated cells/");
	for (ihs = 0; ihs < ihsSubs.length; ihs++) {
		ihsN = ImageSelectionsIn(ihsDir + ihsSubs[ihs], ihsBase, 0);
		if (ihsN > 0) return 1;
	}
	return 0;
}

/* The images on disk that are not on the list and could be separated: each in
 * Temp/Images/ with its partner in Temp/<inlSource>, and not excluded. Indexed as
 * <condition>/<file>, the list's own form. LoadSeriesSources first.
 */
function ImagesNotListed(inlSource) {
	inlOut = newArray(0);
	inlKnown = "\n" + String.join(RelPaths, "\n") + "\n";
	inlFolders = CleanFileList(FilePath);
	for (inl = 0; inl < inlFolders.length; inl++) {
		if (!endsWith(inlFolders[inl], "/")) continue;
		inlSkip = IsReservedFolder(inlFolders[inl]);
		if (inlSkip) continue;
		inlTemp = FilePath + inlFolders[inl] + "Temp/";
		if (!File.isDirectory(inlTemp + "Images/")) continue;
		inlFiles = CleanFileList(inlTemp + "Images/");
		for (inf = 0; inf < inlFiles.length; inf++) {
			if (!endsWith(toLowerCase(inlFiles[inf]), ".tif")) continue;
			inlRel = inlFolders[inl] + inlFiles[inf];
			if (indexOf(inlKnown, "\n" + inlRel + "\n") >= 0) continue;
			if (!File.exists(inlTemp + inlSource + inlFiles[inf])) continue;
			inlHit = ImageExcludedNow(inlRel);
			if (inlHit) continue;
			inlOut = Array.concat(inlOut, inlRel);
		}
	}
	return inlOut;
}

/* What Resume would change, for the Resume window, "" with nothing to change.
 * Counts only: blinded. An excluded row already dealt with, done and with no
 * selections left, is not news.
 */
function ImageListNote(ilnSource) {
	LoadSeriesSources();
	ilnN = 0;
	for (iln = 0; iln < RelPaths.length; iln++) {
		ilnHit = ImageExcludedNow(RelPaths[iln]);
		if (!ilnHit) continue;
		if (Analyzed[iln] != 1) ilnN++;
		else {
			ilnSaved = ImageHasSelections(RelPaths[iln]);
			if (ilnSaved) ilnN++;
		}
	}
	ilnOut = "";
	if (ilnN == 1) ilnOut = "Since this run started, Setup excluded 1 image. Resume leaves it out,\nand removes any selections already saved from it.";
	if (ilnN > 1) ilnOut = "Since this run started, Setup excluded " + d2s(ilnN, 0) + " images. Resume leaves them out,\nand removes any selections already saved from them.";
	ilnNew = ImagesNotListed(ilnSource);
	ilnMore = "";
	if (ilnNew.length == 1) ilnMore = "Image processing has made 1 more image since this run started.\nResume adds it to this run.";
	if (ilnNew.length > 1) ilnMore = "Image processing has made " + d2s(ilnNew.length, 0) + " more images since this run started.\nResume adds them to this run.";
	if (ilnOut != "" && ilnMore != "") ilnOut = ilnOut + "\n \n";
	ilnOut = ilnOut + ilnMore;
	return ilnOut;
}

/* Does what ImageListNote said. A row still to do and now excluded is marked
 * done and named in the skip record, as BuildManifest names one: it leaves the
 * run and is never judged. A row done and now excluded loses its selections and
 * twins. Images added go at the end, shuffled among themselves. The counts go
 * in ResumeNote, so the record says so.
 */
function ImageListApply(ilaSource, ilaStage) {
	LoadSeriesSources();
	ilaLeft = 0;
	ilaCleared = 0;
	ilaSubs = newArray("Individual Selections/", "Timecourse Selections/", "FRAP Series/", "Individual Selections/Repeated cells/");
	for (ila = 0; ila < RelPaths.length; ila++) {
		ilaHit = ImageExcludedNow(RelPaths[ila]);
		if (!ilaHit) continue;
		ilaCut = lastIndexOf(RelPaths[ila], "/") + 1;
		ilaFile = substring(RelPaths[ila], ilaCut);
		ilaToDo = 0;
		if (Analyzed[ila] != 1) ilaToDo = 1;
		//A row still to do can hold a part-saved image: a run stopped inside Save
		ilaSaved = ImageHasSelections(RelPaths[ila]);
		if (ilaToDo + ilaSaved == 0) continue;
		if (ilaToDo == 1) {
			Analyzed[ila] = 1;
			File.append(d2s(ila, 0) + "," + RelPaths[ila], ProgressPath);
			//Drawn and not saved: its kept answer goes with it, never saved
			ilaKept = DrawnAnswerPath(RelPaths[ila]);
			DeleteIfExists(ilaKept);
			Drawn[ila] = 0;
		}
		ilaLeft++;
		ilaSafe = CsvSafe(ilaFile);
		ilaRow = ilaSafe + "," + ilaStage + ",Excluded in Setup after this run started";
		EnsureDocCsvHeader("Skipped images - processing.csv", "Filename,Stage,Reason");
		AppendDocRow("Skipped images - processing.csv", ilaRow);
		if (ilaSaved == 0) continue;
		ilaDir = ResultsRoot();
		ilaDir = ilaDir + substring(RelPaths[ila], 0, ilaCut);
		ilaBase = substring(ilaFile, 0, lengthOf(ilaFile) - 4);
		for (ils = 0; ils < ilaSubs.length; ils++) {
			ilaOne = ImageSelectionsIn(ilaDir + ilaSubs[ils], ilaBase, 1);
			ilaCleared = ilaCleared + ilaOne;
		}
		ilaTwins = ImageSelectionsIn(ilaDir + "3D Selections/", ilaBase, 1);
		ilaTwins = ImageSelectionsIn(ilaDir + "Timecourse 3D Selections/", ilaBase, 1);
		ilaCond = substring(RelPaths[ila], 0, maxOf(0, ilaCut - 1));
		CellPositionsDrop(ilaCond, ilaFile, "");
		ilaCounts = DocFile("Selection counts.csv");
		if (File.exists(ilaCounts)) {
			ilaRow = d2s(ila, 0) + ",0";
			AppendDocRow("Selection counts.csv", ilaRow);
		}
	}
	ilaNew = ImagesNotListed(ilaSource);
	if (ilaNew.length > 0) {
		Array.sort(ilaNew);
		ilaSeed = getTime();
		random("seed", ilaSeed);
		ilaKeys = newArray(ilaNew.length);
		for (ila = 0; ila < ilaNew.length; ila++) ilaKeys[ila] = random;
		ilaOrder = Array.rankPositions(ilaKeys);
		ilaAdded = newArray(ilaNew.length);
		for (ila = 0; ila < ilaNew.length; ila++) ilaAdded[ila] = ilaNew[ilaOrder[ila]];
		ilaZeros = newArray(ilaNew.length);
		RelPaths = Array.concat(RelPaths, ilaAdded);
		Analyzed = Array.concat(Analyzed, ilaZeros);
		Drawn = Array.concat(Drawn, ilaZeros);
		MetaLine = replace(MetaLine, "Total=[0-9]+", "Total=" + d2s(RelPaths.length, 0));
		//The manifest alone: the progress file's lines still index these rows
		ilaOut = MetaLine + "\n" + "Index,RelativePath,Analyzed\n";
		for (ila = 0; ila < RelPaths.length; ila++) {
			ilaOut = ilaOut + d2s(ila, 0) + "," + RelPaths[ila] + "," + d2s(Analyzed[ila], 0) + "\n";
		}
		WaitUntilWritable(ManifestPath);
		File.saveString(ilaOut, ManifestPath);
	}
	if (ilaLeft + ilaNew.length == 0) return;
	ilaSay = "On resume, " + RecordCount(ilaLeft, "image excluded in Setup was left out, ", "images excluded in Setup were left out, ") + RecordCount(ilaCleared, "selection saved before that was removed, and ", "selections saved before that were removed, and ") + RecordCount(ilaNew.length, "image was", "images were") + " added from Image processing.";
	ResumeNote = "  " + ilaSay + "\n";
}

/* What the selections saved from this image are, stamped on Original Image
 * before they are duplicated from it, so every crop carries both keys [TESTED]:
 * FluoroMAP.Object, what Setup says the outlines are drawn around
 * (SegmentedObject: Cell, Nucleus or Other), and FluoroMAP.Outline, how they
 * were made (sskOutline: Thresholded or Cellpose here, from OutlineStampOf, and
 * Hand-drawn in Draw ROIs). The measurement routines read both off the
 * selections, and PriorOutputsMaker reads the second. Nothing that re-saves
 * a selection may go through Bio-Formats, which drops image properties [TESTED].
 *
 * The field's Info text is dropped here too, so no crop carries it: the
 * original-metadata dump Bio-Formats left on the converted field, ~650 KB from
 * a CZI, which Duplicate copies onto every selection and nothing reads.
 * setMetadata("Info", "") removes it; Property.set("Info", "") would remove
 * nothing. Calibration is not in Info, and pixels, properties, labels, LUTs and
 * outlines are unchanged [TESTED].
 */
function StampSelectionKind(sskOutline) {
	selectImage("Original Image");
	Property.set("FluoroMAP.Object", SegmentedObject);
	Property.set("FluoroMAP.Outline", sskOutline);
	StampSelectionSet();
	setMetadata("Info", "");
}

/* What the outlines are drawn around on this branch: the thresholding channel's
 * Channel type answer, as a SegmentedObject token (Cell, Nucleus, Other), or
 * "" while the channel is unset, unanswered or brightfield. Never a guess.
 */
function ThresholdedObject() {
	toOut = "";
	if (isNaN(CellMaskChannel)) return toOut;
	if (CellMaskChannel < 1) return toOut;
	if (CellMaskChannel > ChannelsDetected) return toOut;
	toC = ChannelContent[CellMaskChannel - 1];
	if (toC == "Cell") toOut = toC;
	if (toC == "Nucleus") toOut = toC;
	if (toC == "Other") toOut = toC;
	return toOut;
}

/* How this program's selections were outlined, the FluoroMAP.Outline value
 * StampSelectionKind puts on every one, from osBranch, the Branch= stamp on
 * Image processing's manifest (RecordedBranch): Cellpose when Image processing
 * ran in its Cellpose mode, Thresholded on the Thresholded branch. Matched
 * case-sensitively, as RequireBranch matches it, since == between strings
 * ignores case. RequireBranch has refused every other branch by the time this
 * is asked. Selections cut before the value existed carry Thresholded, and no
 * reader looks past the stamp to the record.
 */
function OutlineStampOf(osBranch) {
	osOut = "Thresholded";
	if (lengthOf(osBranch) == 8) {
		if (startsWith(osBranch, "Cellpose")) osOut = "Cellpose";
	}
	return osOut;
}

//What a SegmentedObject token says on screen and in the record, "" for none
function ObjectLabel(olToken) {
	if (olToken == "Cell") return "Whole cell";
	if (olToken == "Nucleus") return "Nucleus";
	if (olToken == "Other") return "Other";
	return "";
}

/* The noun a count of saved selections takes in the end-of-run message: the
 * object's own, as Setup recorded it - "1 nucleus", "12 nuclei" - and
 * "selection" for any other kind, or for a FRAP setup, which records none.
 */
function SelectionNoun(snN) {
	if (SegmentedObject == "Cell") {
		if (snN == 1) return "cell";
		return "cells";
	}
	if (SegmentedObject == "Nucleus") {
		if (snN == 1) return "nucleus";
		return "nuclei";
	}
	if (snN == 1) return "selection";
	return "selections";
}

/* Parsed into an array and compared whole. The original test was
 * indexOf(exclusionList, filename) >= 0, which is a substring search: any file
 * whose name is a tail of an excluded name - "A.tif" against an excluded
 * "BA.tif" - was silently dropped from the manifest.
 */
/* Only the saturated list is consulted here. Low-structure images were already
 * dropped by macro 2, which is what populates Temp/Images, so they never reach
 * this manifest in the first place.
 */
function LoadExclusionList() {
	ExcludedNames = newArray(0);
	AppendExclusions(DocFile("Excluded saturated images.csv"));
	//Images acquired differently from the representative, excluded in the Image exclusion review
	AppendExclusions(DocFile("Excluded mismatched images.csv"));
	//Images with pixels at 0 the operator excluded in the review (a warning, kept by default)
	AppendExclusions(DocFile("Excluded zero-clipped images.csv"));
	/* A key always holds a slash and a bare file name never can, so each entry
	 * says which it is, whatever the header says. A bare name was written before
	 * the key carried a condition. It becomes one key per condition folder,
	 * which excludes exactly what that list excluded, so an experiment part way
	 * through stays consistent with the work already done under it. The next
	 * saturation check rewrites the list with keys.
	 */
	lelRead = Array.concat(newArray(0), ExcludedNames);
	ExcludedNames = newArray(0);
	lelFolders = CleanFileList(FilePath);
	for (le = 0; le < lelRead.length; le++) {
		lelOne = lelRead[le];
		if (indexOf(lelOne, "/") >= 0) {
			ExcludedNames = Array.concat(ExcludedNames, lelOne);
			continue;
		}
		for (lf = 0; lf < lelFolders.length; lf++) {
			if (!endsWith(lelFolders[lf], "/")) continue;
			lelRes = IsReservedFolder(lelFolders[lf]);
			if (lelRes) continue;
			lelKey = ExclusionKey(lelFolders[lf], lelOne);
			ExcludedNames = Array.concat(ExcludedNames, lelKey);
		}
	}
}

/* The key an image is excluded under - its condition folder and file name,
 * through CsvSafe: "Control/cell1.tif". Everything that writes or reads the
 * saturation exclusion list builds it here and never by hand, because a key
 * built any other way matches nothing and excludes nothing, silently.
 *
 * The condition is in it because file names repeat across condition folders,
 * and a list keyed by name alone excluded an image from every condition when
 * one of them saturated. CsvSafe because the list is read up to the first
 * comma, so a comma in either name cut the key short and the image was flagged
 * but never excluded. A slash cannot occur inside either name, so the join is
 * unambiguous. CsvSafe is lossy - a,b.tif and a_b.tif in one condition share a
 * key - the ambiguity every documentation CSV here already has.
 *
 * The folder may carry its trailing slash or not. Hand-copied, byte for byte,
 * into both macro 2s and both macro 3s - verify.sh checks the copies match.
 */
function ExclusionKey(folder, name) {
	ekFolder = folder;
	if (!endsWith(ekFolder, "/")) ekFolder = ekFolder + "/";
	ekRaw = ekFolder + name;
	ekKey = CsvSafe(ekRaw);
	return ekKey;
}

/////////////////////////// joined series and saturation exclusion /////////////////////////////
/* A joined series is excluded through the files it was built from.
 *
 * Setup's saturation step measures each image before any join - the TIFF as
 * converted, or the z step's output - so every key on the exclusion list names
 * a source file, while BuildManifest here reads a joined series under its
 * group name. Matched by name alone no joined series could ever
 * leave the run, and the QC record said flagged images had. Measuring the
 * joined series is not the fix: Timecourse assembly joins 2D z stacks/, so
 * after a Mean projection the series has lost the ceiling the step measured
 * on the planes the mean was taken over.
 *
 * Timecourse boundaries manifest.csv names the files each series was built from,
 * and a series goes if any of them is on the list. Each of those files has one
 * frame - Timecourse assembly refuses a file that already has frames - so each
 * was checked whole.
 *
 * ⚠ A SERIES LISTED TWICE. Setup's series step starts the record again at
 * every join, but Timecourse assembly as its own program appended, so an
 * experiment it joined twice holds two blocks of rows for one series, and the
 * second may name different files. Every block starts its first file at frame 1,
 * so a StartFrame of 1 for a series already held means a later run rewrote it,
 * and what was held is dropped - the rule LoadBoundaryManifest applies in the
 * Timecourse routine. Without it a file regrouped out of a series would still
 * exclude that series.
 *
 * Columns are read by position, so a header this does not recognise is no record
 * at all rather than a read of the wrong columns.
 *
 * Hand-copied, byte for byte, with DropSeriesSources and SeriesSaturationExcluded
 * into both macro 2s, both macro 3s and Setup. Change one, change all five -
 * verify.sh checks the copies match.
 */
function LoadSeriesSources() {
	BndCond = newArray(0);
	BndSeries = newArray(0);
	BndSource = newArray(0);
	lssPath = DocFile("Timecourse boundaries manifest.csv");
	if (!File.exists(lssPath)) return;
	lssLines = split(File.openAsString(lssPath), "\n");
	if (lssLines.length < 2) return;
	lssHead = replace(lssLines[0], "\r", "");
	if (lssHead != "Condition,Series,SourceFile,StartFrame,EndFrame,Frames,SortKey,GapToPrevious") return;
	for (lss = 1; lss < lssLines.length; lss++) {
		lssOne = replace(lssLines[lss], "\r", "");
		if (lssOne == "") continue;
		lssCells = split(lssOne, ",");
		if (lssCells.length < 4) continue;
		lssStart = parseInt(lssCells[3], 10);
		if (isNaN(lssStart)) continue;
		if (lssStart == 1) DropSeriesSources(lssCells[0], lssCells[1]);
		BndCond = Array.concat(BndCond, lssCells[0]);
		BndSeries = Array.concat(BndSeries, lssCells[1]);
		BndSource = Array.concat(BndSource, lssCells[2]);
	}
}

/* Every row held for one series goes. Rebuilt rather than spliced: there is no
 * element removal in this language, and removing while walking forward by index
 * skips the element after each removal.
 */
function DropSeriesSources(condName, seriesName) {
	dssCond = newArray(0);
	dssSeries = newArray(0);
	dssSource = newArray(0);
	for (dss = 0; dss < BndCond.length; dss++) {
		dssKeep = 1;
		if (BndCond[dss] == condName) {
			if (BndSeries[dss] == seriesName) dssKeep = 0;
		}
		if (dssKeep == 0) continue;
		dssCond = Array.concat(dssCond, BndCond[dss]);
		dssSeries = Array.concat(dssSeries, BndSeries[dss]);
		dssSource = Array.concat(dssSource, BndSource[dss]);
	}
	BndCond = dssCond;
	BndSeries = dssSeries;
	BndSource = dssSource;
}

/* 1 when a file this series was built from is on the saturation exclusion list,
 * 0 when none is, -1 when the record holds no rows for it - the exclusion then
 * cannot be carried across, and the caller records that. SeriesFlaggedSource
 * names the file behind a 1.
 *
 * Both names are compared in CsvSafe form, which is how Timecourse assembly
 * recorded them.
 */
function SeriesSaturationExcluded(condName, seriesFile) {
	SeriesFlaggedSource = "";
	sseCond = CsvSafe(condName);
	sseSeries = CsvSafe(seriesFile);
	sseRows = 0;
	for (sse = 0; sse < BndCond.length; sse++) {
		if (BndCond[sse] != sseCond) continue;
		if (BndSeries[sse] != sseSeries) continue;
		sseRows++;
		sseKey = ExclusionKey(sseCond, BndSource[sse]);
		sseHit = IsExcluded(sseKey);
		if (sseHit) {
			SeriesFlaggedSource = BndSource[sse];
			return 1;
		}
	}
	if (sseRows == 0) return -1;
	return 0;
}


/////////////////////////// cleanup /////////////////////////////
//Empties and deletes Temp data to save storage space
/* The document's opening block: the experiment, the operator's description of
 * it (ExperimentDescriptionLines), its segmentation method, and what Setup's
 * Image exclusion review decided (ExclusionReviewWords).
 *
 * Deliberately thin. Channel assignments are not repeated here because Setup's
 * own entry already carries them, and a value written twice is a value that can
 * disagree with itself.
 */
function RecordHeader() {
	rhName = File.getName(substring(FilePath, 0, lengthOf(FilePath) - 1));
	rhOut = "Experiment: " + rhName + "\n";
	rhDescribed = ExperimentDescriptionLines();
	rhOut = rhOut + rhDescribed;
	//The branch's group name: this program serves the Thresholded and Cellpose branches
	rhBranch = RecordedBranch();
	rhGroup = BranchName(rhBranch);
	rhOut = rhOut + "Segmentation method: " + rhGroup + " segmentation\n";
	rhReview = ExclusionReviewWords();
	rhOut = rhOut + "Image exclusion review: " + rhReview + "\n";
	rhMade = ManifestCreatedN(MetaLine);
	if (!isNaN(rhMade)) rhOut = rhOut + "Selection set: S" + d2s(rhMade, 0) + "\n";
	return rhOut;
}

/* The record's lines for what the operator wrote about the experiment in
 * Setup's channel table: "Experiment description: <text>" and "Channel
 * identity: Channel 1 (mitochondria) and Channel 3 (DAPI)", each its own line and each
 * left out when nothing was written. Only included channels are named, by
 * their number as the config has it.
 *
 * ONE LINE EACH, BEGINNING WITH ITS LABEL. Every reader of the record matches a
 * line by how it begins (Completed, Thresholding channel, Source type, the
 * section headings), so the operator's words can never be taken for one; the
 * measurement block relays these two by their labels and skips them when it
 * looks for a WARNING. Setup's table answers each as one line already.
 *
 * BYTE-IDENTICAL in both macro 3s (verify.sh's shared names).
 */
function ExperimentDescriptionLines() {
	edlOut = "";
	if (ExperimentDescription != "") edlOut = "Experiment description: " + ExperimentDescription + "\n";
	edlNames = newArray(0);
	for (edlI = 0; edlI < ChannelsDetected; edlI++) {
		if (edlI >= ChannelIdentityText.length) continue;
		if (ChannelIdentityText[edlI] == "") continue;
		if (ChannelUsed[edlI] != 1) continue;
		edlOne = "Channel " + d2s(edlI + 1, 0) + " (" + ChannelIdentityText[edlI] + ")";
		edlNames = Array.concat(edlNames, edlOne);
	}
	if (edlNames.length == 0) return edlOut;
	//Joined here, not by AndList: that splits on a semicolon the words may hold
	edlList = "";
	for (edlI = 0; edlI < edlNames.length; edlI++) {
		if (edlI > 0) {
			if (edlI == edlNames.length - 1) edlList = edlList + " and ";
			else edlList = edlList + ", ";
		}
		edlList = edlList + edlNames[edlI];
	}
	edlOut = edlOut + "Channel identity: " + edlList + "\n";
	return edlOut;
}

/* What Setup's Image exclusion review left out, and what it kept, in words.
 *
 * The review writes no trail entry: the exclusion pairs encode the operator's
 * answer in the FILENAME - one name means found-and-kept, the other
 * found-and-dropped - so it is read from them as the cells are made. That
 * decision is the thing worth recording: a run where saturated images were
 * analysed anyway is a different experiment from one where they were dropped,
 * and the counts alone cannot tell them apart.
 *
 * BYTE-IDENTICAL in both macro 3s (verify.sh's shared names).
 */
function ExclusionReviewWords() {
	erwOut = "";
	erwN = DocCsvRows("Excluded saturated images.csv");
	if (erwN > 0) {
		erwOne = RecordCount(erwN, "saturated image", "saturated images");
		erwOut = erwOut + "; " + erwOne + " excluded";
	}
	erwN = DocCsvRows("Saturated images.csv");
	if (erwN > 0) {
		erwOne = RecordCount(erwN, "saturated image", "saturated images");
		erwOut = erwOut + "; " + erwOne + " kept";
	}
	erwN = DocCsvRows("Excluded mismatched images.csv");
	if (erwN > 0) {
		erwOne = RecordCount(erwN, "image acquired differently from the representative", "images acquired differently from the representative");
		erwOut = erwOut + "; " + erwOne + " excluded";
	}
	erwN = DocCsvRows("Mismatched images.csv");
	if (erwN > 0) {
		erwOne = RecordCount(erwN, "image acquired differently from the representative", "images acquired differently from the representative");
		erwOut = erwOut + "; " + erwOne + " kept";
	}
	erwN = DocCsvRows("Excluded zero-clipped images.csv");
	if (erwN > 0) {
		erwOne = RecordCount(erwN, "image with pixels at zero", "images with pixels at zero");
		erwOut = erwOut + "; " + erwOne + " excluded";
	}
	erwN = DocCsvRows("Zero-clipped images.csv");
	if (erwN > 0) {
		erwOne = RecordCount(erwN, "image with pixels at zero", "images with pixels at zero");
		erwOut = erwOut + "; " + erwOne + " kept";
	}
	if (erwOut == "") return "no image flagged";
	erwOut = substring(erwOut, 2);
	erwWords = AndList(erwOut);
	return erwWords;
}

/* The settings this stage applied, for its trail entry, in the operator's
 * words: after By hand, how the objects were separated, the start window's
 * answer in its button's words (or the first analysis's, which a repeat
 * applies); nothing after an automatic method, which asks nothing (Repeat
 * analysis' HandEdits reads "Separation: Separate by hand"); then the size
 * cutoff, the smallest outline kept as the
 * cells are cut, as Image processing's thresholding left it in the config.
 * The field background is not written: it is recorded on every selection, and
 * changes no pixel. Shared by the normal end of the run and
 * FinishInterruptedRun, so the two cannot describe the same settings
 * differently.
 */
function SeparationSettingsLines() {
	sslOut = "";
	sslAuto = SplitMethodAutomatic(SplitMethodDone);
	if (sslAuto != 1) {
		sslHow = SEPCHOICE_HAND;
		if (SeparationAuto) sslHow = SEPCHOICE_AUTO;
		sslOut = "  Separation: " + sslHow + "\n";
	}
	sslOut = sslOut + "  Size cutoff: " + d2s(CellSizeUm2, 1) + " um^2\n";
	return sslOut;
}

function FileCleanup() {
	cleanupFolders = CleanFileList(FilePath);
	for (cf = 0; cf < cleanupFolders.length; cf++) {
		if (!endsWith(cleanupFolders[cf], "/")) continue;
		//Assigned first as house style; a call inside an if() is legal [TESTED]
		resSkip = IsReservedFolder(cleanupFolders[cf]);
		if (resSkip) continue;
		cleanupTemp = FilePath + cleanupFolders[cf] + "Temp/";
		if (!File.isDirectory(cleanupTemp)) continue;

		/* Prepared images/: Setup writes there the images
		 * Image processing opens (its prepared images step), and they go with
		 * the rest - every folder Temp/ holds is on the list, or Temp/ never
		 * empties and the completion dialog's "Temp data cleared" is untrue.
		 * Image processing run again refuses until Setup has prepared them again.
		 */
		/* "Aligned Images (in progress)/": Channel offset
		 * correction writes there and swaps it in only when every image is
		 * written, so a run that died leaves one behind - and Temp/ would not
		 * empty.
		 */
		/* Both branches' folders - Outlines/ and Frame outlines/ the
		 * Thresholded Image processing's, Composite Images/ the Hand-drawn
		 * one's: each clears only its own, so a switch of branch leaves the
		 * other's behind, and Temp/ would never empty.
		 */
		//Prepared stacks/: the corrected z stacks Setup prepares for keeping z
		subfolders = newArray("Aligned Images/", "Aligned Images (in progress)/", "2D z stacks/", "Prepared images/", "Prepared stacks/", "Images/", "Outlines/", "Frame outlines/", "Composite Images/");
		//Appended rather than listed above so the flag reads as an exception.
		//Left out, Temp/TIFFs survives and the File.delete(cleanupTemp) below
		//correctly fails, which is the intent - Temp is not empty.
		if (DeleteConvertedTiffs) subfolders = Array.concat(subfolders, "TIFFs/");
		for (s = 0; s < subfolders.length; s++) {
			subPath = cleanupTemp + subfolders[s];
			if (File.isDirectory(subPath)) {
				subFiles = CleanFileList(subPath);
				for (cs = 0; cs < subFiles.length; cs++) {
					if (endsWith(toLowerCase(subFiles[cs]), ".tif")) {
						ok = File.delete(subPath + subFiles[cs]);
					}
				}
				ok = File.delete(subPath);
			}
		}
		/* The answers the saving pass saved from (DrawnAnswerPath), which are
		 * ZIPs: both programs' folders, as both branches' are cleared above
		 */
		drawnSubs = newArray("Drawn outlines/", "Drawn cuts/");
		for (ds = 0; ds < drawnSubs.length; ds++) {
			cleanupDrawn = cleanupTemp + drawnSubs[ds];
			if (!File.isDirectory(cleanupDrawn)) continue;
			drawnFiles = CleanFileList(cleanupDrawn);
			for (cd = 0; cd < drawnFiles.length; cd++) {
				if (endsWith(toLowerCase(drawnFiles[cd]), ".zip")) ok = File.delete(cleanupDrawn + drawnFiles[cd]);
			}
			ok = File.delete(cleanupDrawn);
		}
		ok = File.delete(cleanupTemp);
	}
	/* Channel offset correction's choice tiles. It deletes
	 * them itself when it finishes; a run left at the choice leaves them behind.
	 */
	cleanupTiles = DocStaging + "Channel alignment tiles/";
	if (File.isDirectory(cleanupTiles)) {
		tileFiles = CleanFileList(cleanupTiles);
		for (ct = 0; ct < tileFiles.length; ct++) {
			if (endsWith(toLowerCase(tileFiles[ct]), ".tif")) ok = File.delete(cleanupTiles + tileFiles[ct]);
		}
		ok = File.delete(cleanupTiles);
	}
}


/*  	
Below are housekeeping functions and functions to read saved experiment info
 */
function ReadSettingsFile() {
	if (!File.exists(StoredParameters)) {
		waitForUser("No experiment settings", "No saved settings were found for this experiment.\n \nRun Setup first. It saves the settings that every later\nprogram reads.");
		exit;
	}
	lines = split(File.openAsString(StoredParameters), "\n");
	BrightfieldChannels = BrightfieldChannelsFrom(lines, parseInt(GetStoredParameter(lines, "ChannelsDetected")));

	FilePath = GetStoredParameter(lines, "FilePath");
	ChannelsDetected = parseInt(GetStoredParameter(lines, "ChannelsDetected"));
	if (isNaN(ChannelsDetected) || ChannelsDetected < 1) exit("The saved settings are incomplete or cannot be read:\n" + StoredParameters + "\nRe-run Setup.");
	//The included channels, for the composite view and nothing else
	ChannelUsed = newArray(ChannelsDetected);
	for (i = 0; i < ChannelsDetected; i++) {
		ChannelUsed[i] = parseInt(GetStoredParameter(lines, "ChannelUsed" + (i+1)));
		if (ChannelUsed[i] != 1) ChannelUsed[i] = 0;
	}
	//CellSize sizes Analyze Particles. CellMaskChannel is the channel the operator
	//paints on whenever only one channel is included. The nuclei and contrast
	//keys were parsed here and never referenced - segmentation happened in macro
	//2, and this macro only cuts apart what that produced.
	CellMaskChannel = parseInt(GetStoredParameter(lines, "CellMaskChannel"));
	/* Microns only. A stored pixel area is correct only at the pixel size it was
	 * computed at, so none is kept in the config.
	 * The pixel form is derived from this against the calibration of the outline
	 * image being cut, at the point of use.
	 */
	CellSizeUm2 = parseFloat(GetStoredParameter(lines, "CellSizeUm2"));
	/* GlobalBackgroundSub is not read. The operator's background box is gone: the
	 * field background is recorded on every cell (see
	 * RecordFieldBackground); a config that still carries the key is fine.
	 */
	FileType = GetStoredParameter(lines, "FileType");

	/* Validate what this macro consumes. Setup, the same for both branches,
	 * wrote these keys, so a value missing or out of range here means the
	 * config is corrupt or truncated. The checks stay because
	 * without them a NaN surfaces much later as "channels=NaN" inside Duplicate
	 * or "size=NaN-infinity" inside Analyze Particles, neither of which points
	 * at the cause.
	 */
	if (FilePath == "") exit("The saved settings have no experiment folder:\n" + StoredParameters + "\nRe-run Setup.");
	if (!File.isDirectory(FilePath)) exit("The experiment folder cannot be found:\n" + FilePath + "\nRe-run Setup.");
	/* The branch gate, once the experiment folder is known and before any of
	 * Image processing's keys can stop the run - see RequireBranch.
	 */
	EnsureDocFolder();
	RequireBranch("Automated|Cellpose");
	/* How the outlines were made, stamped on every selection
	 * (StampSelectionKind): the branch RequireBranch has just let through, read
	 * off the same Branch= stamp as the record's Segmentation method line
	 */
	rssBranch = RecordedBranch();
	SegmentedOutline = OutlineStampOf(rssBranch);
	/* Whether the start window is asked (SplitMethodAutomatic). Image processing
	 * always writes the method before its pass saves an image, so an absent one
	 * is a configuration this run cannot trust: refused, never read as a method
	 * (warn, never fall back). Image processing reads an absent method as
	 * By nuclei only as its method screen's first pick, which it then writes.
	 */
	SplitMethodDone = GetStoredParameter(lines, "SplitMethod");
	if (SplitMethodDone == "") exit("Image processing has not recorded how this run's touching objects were split.\n \n"
		+ "Run Image processing again, then Segmentation.");
	//A method FluoroMAP no longer has is refused by name, never read as By hand (warn, never fall back)
	rssGone = SplitRemovedName(SplitMethodDone);
	if (rssGone != "") exit("Image processing split this run's objects " + rssGone + ", a method FluoroMAP no longer has.\n \n"
		+ "Run Image processing again, choose Overwrite results, and choose By nuclei, Cellpose borders, By hand or Cellpose.");
	if (isNaN(CellSizeUm2)) exit("The size cutoff is missing from the saved settings or cannot be read:\n" + StoredParameters + "\nRe-run Setup.");
	//Unconditional: the paint screen can show this channel on every image
	if (isNaN(CellMaskChannel) || CellMaskChannel < 1 || CellMaskChannel > ChannelsDetected) {
		exit("The saved settings have no valid thresholding channel:\n" + StoredParameters + "\nRun Image processing, which asks for it.");
	}
	/* What the outlines are drawn around, stamped on every selection
	 * (StampSelectionKind): the thresholding channel's Channel type answer as
	 * the config holds it now (ThresholdedObject), so a label corrected in Setup
	 * after Image processing still reaches every selection. Refused when it is
	 * not an object rather than guessed: a nucleus set stamped as cells would be
	 * measured as cells by every routine that asks.
	 */
	ChannelContent = newArray(ChannelsDetected);
	for (i = 0; i < ChannelsDetected; i++) ChannelContent[i] = GetStoredParameter(lines, "ChannelContent" + (i+1));
	SegmentedObject = ThresholdedObject();
	if (SegmentedObject == "") exit("The Channel type of the thresholding channel, Channel " + d2s(CellMaskChannel, 0) + ", does not say\n"
		+ "what the outlines are drawn around.\n \n"
		+ "Run Setup and choose that channel's Channel type.");
	//For the record's header (ExperimentDescriptionLines)
	ChannelIdentityText = newArray(ChannelsDetected);
	for (i = 0; i < ChannelsDetected; i++) ChannelIdentityText[i] = GetStoredParameter(lines, "ChannelIdentity" + (i+1));
	ExperimentDescription = GetStoredParameter(lines, "ExperimentDescription");
}

/* Cell separation's brush, read from the root the main menu passes as this
 * macro's argument, and checked by evaluating it once. Called at startup, before
 * the manifest is built or resumed, so a broken install stops before the operator
 * has done anything.
 *
 * ONE PATH, NO FALLBACK. The root is where the main menu found this macro, so the
 * brush comes from the same tree: the checkout when ROOT_OVERRIDE is set, the
 * installation otherwise. A second place to look is how a stale checkout copy
 * comes to shadow the installed one without anyone being told - see the
 * guidelines, "Chrome assets are the exception to the mirrored tree".
 *
 * Evaluating the file defines SeparationBrush and runs nothing, so typeof
 * appended to it asks one question: does this install's script engine take the
 * file. What eval("script") does with a file that does not parse is not
 * established; it may stop the run itself, with the engine's message, rather
 * than return.
 */
function LoadSeparationBrush() {
	lsbRoot = getArgument();
	if (lsbRoot == "") exit("Start Segmentation from the FluoroMAP main menu.\n \n"
		+ ""
		+ "It cannot find its paintbrush when it is started any other way.");
	if (!endsWith(lsbRoot, "/")) lsbRoot = lsbRoot + "/";
	lsbPath = lsbRoot + BRUSH_REL;
	if (!File.exists(lsbPath)) exit("Segmentation's paintbrush is missing:\n" + lsbPath + "\n \n"
		+ "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
	BrushSource = File.openAsString(lsbPath);
	lsbAnswer = BrushCall("'' + typeof SeparationBrush;");
	if (lsbAnswer != "object") exit("Segmentation's paintbrush could not be loaded:\n" + lsbPath + "\n \n"
		+ "Details for a bug report: [" + lsbAnswer + "]");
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

/* Blocks until the view's window has a canvas, or gives up after 3 s.
 *
 * The brush cannot attach without one, and setBatchMode("show") does not
 * guarantee the window is built by the time the next line runs. This asks the
 * question instead of guessing at it, which is both faster in the ordinary case
 * and correct in the slow one.
 *
 * NOT A BrushCall. A poll asks nothing of the brush, and this script is two
 * lines. Giving up rather than looping forever leaves the existing "no canvas"
 * guard at the call site to report it.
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

/* The paint screen's window (SeparationWindow in Thresholding windows.js), its
 * answer returned as it came: button=, bright=, color= and fault=. Just left of
 * the picture, tops level, as the channel display sits beside its preview, by
 * the picture window's real position, which the script reads when it shows the
 * window. With no picture on screen, where PlaceOperatorDialog puts the dialog.
 *
 * Directions is the dialog's text as a table.
 *
 * Each press's factor is SeparationFactors', darkest first, with zero saying
 * where press 0 is. The brush shows a press as the picture times 1 / factor.
 */
function SeparationScreen(scrView, scrStep) {
	scrNames = PaintColorNames();
	scrColor = 0;
	scrColors = "";
	for (scrI = 0; scrI < scrNames.length; scrI++) {
		scrName = scrNames[scrI];
		if (scrName == PaintChoice) scrColor = scrI;
		scrQ = JsQuote(scrName);
		scrRGB = PaintColorValue(scrName);
		if (scrColors != "") scrColors = scrColors + ", ";
		scrColors = scrColors + "{name: " + scrQ + ", rgb: " + d2s(scrRGB, 0) + "}";
	}
	scrSteps = SeparationFactors();
	scrZero = BrightPressDarker();
	scrFactors = "";
	for (scrI = 0; scrI < scrSteps.length; scrI++) {
		if (scrI > 0) scrFactors = scrFactors + ", ";
		scrFactors = scrFactors + d2s(scrSteps[scrI], 9);
	}
	scrHelp = "[[" + JsQuote("Paint") + ", " + JsQuote("between touching objects to separate them") + "]"
		+ ", [" + JsQuote("Cross out") + ", " + JsQuote("debris and bad outlines. Pieces smaller than the circle at the top left are not saved") + "]"
		+ ", [" + JsQuote("Ctrl/Cmd+Z") + ", " + JsQuote("undoes the last stroke") + "]"
		+ ", [" + JsQuote("Hold Alt/Option") + ", " + JsQuote("a wide brush, for clearing an area") + "]]";
	scrLine = "Image " + d2s(ProgressCurrent, 0) + " of " + d2s(ProgressTotal, 0);
	scrLineQ = JsQuote(scrLine);
	//PlaceOperatorDialog's position
	scrY = screenHeight * 0.12;
	if (MainWindowH > 0) scrY = MainWindowH + 8;
	scrSpec = "{title: 'Segmentation', progress: " + scrLineQ
		+ ", help: " + scrHelp
		+ ", image: " + d2s(scrView, 0)
		+ ", factors: [" + scrFactors + "], zero: " + d2s(scrZero, 0) + ", bright: " + d2s(scrStep, 0)
		+ ", colors: [" + scrColors + "], color: " + d2s(scrColor, 0)
		+ ", labels: {done: " + JsQuote(SEG_DONE) + ", discard: " + JsQuote(SEG_DISCARD)
		+ ", brighter: " + JsQuote(SEG_BRIGHTER) + ", darker: " + JsQuote(SEG_DARKER) + ", reset: " + JsQuote(SEG_RESET)
		+ ", color: " + JsQuote(SEG_COLOR) + "}"
		+ ", x: 0, y: " + d2s(scrY, 0) + ", beside: true"
		+ ", scripted: " + JsQuote(SeparationScripted) + "}";
	scrOut = SeparationWindowCall("'' + SeparationWindow.show(" + scrSpec + ");");
	if (scrOut == "HEADLESS") exit("The paint screen needs a screen, and this ImageJ is running without one.");
	return scrOut;
}

/* Reads the paint screen's window from the root the main menu passes, once per
 * run, as LoadSeparationBrush reads the brush, and with no fallback path. It is
 * Setup's thresholding windows file, which holds this window too. The check
 * evaluates it after the brush, as every call does, and asks for the brush's
 * brighten as well: a brush without it would fail every brightness press.
 */
function LoadSeparationWindow() {
	lswRoot = getArgument();
	if (lswRoot == "") exit("Start Segmentation from the FluoroMAP main menu.\n \n"
		+ ""
		+ "It cannot find its paint screen when it is started any other way.");
	if (!endsWith(lswRoot, "/")) lswRoot = lswRoot + "/";
	lswPath = lswRoot + WINDOWS_REL;
	if (!File.exists(lswPath)) exit("Segmentation's paint screen window is missing:\n" + lswPath + "\n \n"
		+ "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
	WindowsSource = File.openAsString(lswPath);
	lswAnswer = SeparationWindowCall("'' + typeof SeparationWindow + ' ' + typeof SeparationBrush.brighten;");
	if (lswAnswer != "object function") exit("Segmentation's paint screen window could not be loaded:\n" + lswPath + "\n \n"
		+ "Details for a bug report: [" + lswAnswer + "]");
}

/* One call into the window: the brush's text and the window's, in one engine
 * kept for them (KeptScriptCall), then the call. The window's buttons call the
 * brush's brighten and recolor, so both are in it. Its own engine, apart from
 * the brush's, as each call had its own before: the brush's listeners and the
 * window's buttons share none of a file's objects.
 */
function SeparationWindowCall(swcCall) {
	swcSource = BrushSource + "\n" + WindowsSource;
	swcOut = KeptScriptCall("separationwindow", swcSource, swcCall);
	return swcOut;
}

/* The window this program opens on after By hand:
 * Separate by hand shows each image on the paint screen; Separate
 * automatically saves each thresholded object whole, with no screen. The
 * thresholding method window's format (MethodChoice in "Thresholding
 * windows.js"): two buttons side by side, a line under each, the by-hand one
 * first, blue and on Enter (the operator has just chosen
 * By hand). Sets SeparationAuto. Closing the window stops the program before
 * anything is built or resumed.
 *
 * AFTER AN AUTOMATIC METHOD NOTHING IS ASKED (choosing one
 * is a commitment to a fully automated run, the nucleus path's Nucleus split
 * included): SeparationAuto is set and no window is built. A split cell is
 * still cut by hand in Quality check's Separate.
 *
 * Image processing ends with no window of its own (it
 * goes straight on into this program), so what it said comes from StepBefore:
 * after By hand, its counts and warnings, shown here above the buttons; after
 * an automatic method, only its warnings, added to this program's end-of-run
 * window (WithStepBefore). Read through a guarded eval, which answers "" for a
 * property that is not there and for a script that fails [rulebook, Every
 * eval("script") starts from nothing].
 *
 * A REPEAT AFTER BY HAND APPLIES THE FIRST ANALYSIS'S ANSWER, with no window
 * (hand segmentation bars only the hand step): its
 * Separation.Mode (RepeatSeparationMode), auto saving every object whole, hand
 * going on to the paint screen, which is the operator's as ever. An analysis
 * that kept no answer is asked, the operator being there for the cutting.
 */
function SeparationModeWindow() {
	StepBefore = eval("script", "var v = Packages.ij.IJ.getProperty('FluoroMAP.before'); (v == null) ? '' : '' + v;");
	SeparationAsked = false;
	smwAuto = SplitMethodAutomatic(SplitMethodDone);
	if (smwAuto == 1) {
		SeparationAuto = true;
		return;
	}
	smwRepeat = RepeatSeparationMode();
	if (smwRepeat == "auto") {
		SeparationAuto = true;
		return;
	}
	if (smwRepeat == "hand") {
		SeparationAuto = false;
		return;
	}
	SeparationAsked = true;
	//Under ImageJ's main window, as the thresholding channel window sits
	smwY = 120;
	if (MainWindowH > 0) smwY = MainWindowH + 8;
	smwSpec = SeparationModeSpec(SeparationModeScripted, smwY);
	smwOut = SeparationWindowCall("'' + MethodChoice.show(" + smwSpec + ");");
	if (smwOut == "CANCEL") exit;
	if (smwOut == "HEADLESS") exit("Segmentation needs a screen, and this ImageJ is running without one.");
	if (smwOut == "button=" + SEPCHOICE_AUTO) {
		SeparationAuto = true;
		return;
	}
	if (smwOut == "button=" + SEPCHOICE_HAND) {
		SeparationAuto = false;
		return;
	}
	exit("Segmentation's start window gave an answer FluoroMAP cannot read:\n \n[" + smwOut + "]");
}

/* 1 when Image processing's splitting method smaMethod (its SplitMethod
 * token) splits by itself, and 0 for By hand: "Hand", absent, or a token no
 * method has, as Image processing reads them. The nucleus path's NucleusSplit
 * (Image processing's NucleusPath) is automatic: its finder splits.
 */
function SplitMethodAutomatic(smaMethod) {
	if (smaMethod == "Nuclei") return 1;
	if (smaMethod == "NucleusSplit") return 1;
	//Cellpose segmentation's: Cellpose parted the objects
	if (smaMethod == "Cellpose") return 1;
	//Cellpose borders: the thresholded mask split along Cellpose's borders
	if (smaMethod == "CellposeBorders") return 1;
	return 0;
}

/* The name of a splitting method FluoroMAP had and removed, from its
 * SplitMethod token, as "By shape"; "" for any other token. A config or a
 * record naming one is refused, never read as another method. BYTE-IDENTICAL
 * to the automated Image processing's copy (verify.sh).
 */
function SplitRemovedName(srnMethod) {
	if (srnMethod == "Shape") return "By shape";
	if (srnMethod == "Dim") return "By dim borders";
	if (srnMethod == "Membrane") return "By membrane";
	return "";
}

/* The first analysis's answer to the start window after By hand, in a repeat
 * (RepeatValue): its Segmentation settings.txt's Separation.Mode, "auto" or
 * "hand" (SeparationRepeatSettings wrote it). "" with no repeat, or for an
 * analysis that kept none, or an answer this program does not know: the window
 * is then asked.
 */
function RepeatSeparationMode() {
	rsmLines = RepeatSettingsLines("Segmentation settings.txt");
	if (rsmLines.length == 0) return "";
	rsmMode = GetStoredParameter(rsmLines, "Separation.Mode");
	if (rsmMode == "auto") return "auto";
	if (rsmMode == "hand") return "hand";
	return "";
}

/* THIS STAGE'S REPEAT SETTINGS (guidelines, Repeat analysis settings), its
 * trail entry's fourth argument: after By hand, how this pass separated,
 * Separation.Mode=hand (the paint screen) or auto (every object whole), so a
 * repeat applies it with no window (RepeatSeparationMode). Nothing after an
 * automatic method, which asks nothing.
 */
function SeparationRepeatSettings() {
	srsAuto = SplitMethodAutomatic(SplitMethodDone);
	if (srsAuto == 1) return "";
	srsOut = "Separation.Mode=hand\n";
	if (SeparationAuto) srsOut = "Separation.Mode=auto\n";
	return srsOut;
}

/* THE REPEAT'S PROGRESS WINDOW, told this program's state while a hand step
 * waits on the operator (Repeat analysis's Win.tick reads the system property
 * fluoromap.repeat.now): rpnState "review|<what is the operator's>" puts the
 * row at waiting for you, and "running|<what it does>" back at running, as the
 * saving pass does once the last image is drawn. Nothing with no repeat
 * running. Byte-identical in Cell separation and Draw ROIs.
 */
function RepeatPostNow(rpnState) {
	rpnSource = RepeatValue("source");
	if (rpnSource == "") return;
	rpnOld = call("java.lang.System.setProperty", "fluoromap.repeat.now", rpnState);
}

/* The start window's spec, for MethodChoice.show, after By hand: its words in
 * the object Setup recorded. smsScripted is "" for the operator, or the answer
 * a harness gives in their place; smsY is the window's top. StepBefore goes in
 * as the window's message, "" for none.
 */
function SeparationModeSpec(smsScripted, smsY) {
	smsObjects = "objects";
	if (SegmentedObject == "Cell") smsObjects = "cells";
	if (SegmentedObject == "Nucleus") smsObjects = "nuclei";
	smsAuto = "Save all " + smsObjects + " as thresholded. Touching " + smsObjects + " stay joined. No images are shown: review them in Quality check.";
	smsHand = "Show each image, and cut touching " + smsObjects + " apart with the paint brush.";
	smsSpec = "{title: 'Segmentation', choices: ["
		+ "{label: " + JsQuote(SEPCHOICE_HAND) + ", note: " + JsQuote(smsHand) + "}, "
		+ "{label: " + JsQuote(SEPCHOICE_AUTO) + ", note: " + JsQuote(smsAuto) + "}]"
		+ ", message: " + JsQuote(StepBefore)
		+ ", x: 0, y: " + d2s(smsY, 0) + ", center: true, scripted: " + JsQuote(smsScripted) + "}";
	return smsSpec;
}

/* An end-of-run message wsbMsg with what Image processing said added after it,
 * a gap between, when no start window showed it (after an
 * automatic method the two programs are one background process to the
 * operator, so one window says what both did, and nothing twice). Image
 * processing hands over only the lines this program does not say itself
 * (ReportCompletion's carry): no title, no image counts. Unchanged after the
 * start window was asked, or with nothing handed over.
 */
function WithStepBefore(wsbMsg) {
	if (SeparationAsked) return wsbMsg;
	if (StepBefore == "") return wsbMsg;
	wsbOut = wsbMsg + "\n \n" + StepBefore;
	return wsbOut;
}

/* Whether this run keeps z: when Setup prepared z stacks (ReadKeptStacks finds
 * a ledger line). Setup's Save full z stacks row, Off, leaves the ledger with
 * none. Sets KeepZ.
 */
function KeepZFromLedger() {
	KeepZ = false;
	ReadKeptStacks();
	if (KeptStacks.length > 0) KeepZ = true;
}

/* Setup's Prepared stacks ledger (its PreparedStacksStep): line 1
 * "ZMethod=<the z step's method>", then per image "<prepared image>\t<its
 * stack>\t<key>", each path from the experiment folder. Into KeptImages,
 * KeptStacks and KeptZMethod; empty without a ledger.
 */
function ReadKeptStacks() {
	KeptImages = newArray(0);
	KeptStacks = newArray(0);
	KeptZMethod = "";
	rksPath = DocFile("Prepared stacks ledger.txt");
	if (!File.exists(rksPath)) return;
	rksLines = split(File.openAsString(rksPath), "\n\r");
	for (rks = 0; rks < rksLines.length; rks++) {
		if (startsWith(rksLines[rks], "ZMethod=")) {
			KeptZMethod = substring(rksLines[rks], lengthOf("ZMethod="));
			continue;
		}
		rksCells = split(rksLines[rks], "\t");
		if (rksCells.length < 3) continue;
		KeptImages = Array.concat(KeptImages, rksCells[0]);
		KeptStacks = Array.concat(KeptStacks, rksCells[1]);
	}
}

/* The prepared stack of the image open now, for Save to cut every cell
 * through as well. Found on the ledger by the prepared image's path (Image
 * processing saves the image under that name), opened hidden as "Kept Stack"
 * and held to Original Image's width, height and channels, to two planes or
 * more, and to 8 or 16 bits. Then the selection stamps Original Image carries
 * are copied onto the stack, so every Duplicate of it carries them, and its
 * Info text dropped (StampSelectionKind's reason).
 * Sets KeptOpen to 1; or counts the image in KeptNoStack, the first reason in
 * KeptWhy, and the image keeps no z. Names no image: the run is blinded.
 */
function OpenKeptStack() {
	KeptOpen = 0;
	oksImg = ConditionFolder + "Temp/Prepared images/" + ImageName;
	oksStack = "";
	for (oks = 0; oks < KeptImages.length; oks++) {
		//Compared with its case: == between strings ignores case
		if (lengthOf(KeptImages[oks]) != lengthOf(oksImg)) continue;
		if (startsWith(KeptImages[oks], oksImg)) oksStack = KeptStacks[oks];
	}
	oksWhy = "";
	if (oksStack == "") oksWhy = "Setup prepared no z stack for it";
	if (oksWhy == "") {
		if (!File.exists(FilePath + oksStack)) oksWhy = "its z stack is no longer on disk";
	}
	if (oksWhy != "") {
		KeptNoStack++;
		if (KeptWhy == "") KeptWhy = oksWhy;
		return;
	}
	open(FilePath + oksStack);
	rename("Kept Stack");
	getDimensions(oksW, oksH, oksC, oksZ, oksT);
	oksDepth = bitDepth();
	selectImage("Original Image");
	getDimensions(oiW, oiH, oiC, oiZ, oiT);
	if (oksZ < 2) oksWhy = "its z stack has only one plane";
	if (oksT > 1) oksWhy = "its z stack is also a time series";
	if (oksDepth == 24 || oksDepth == 32) oksWhy = "its z stack is RGB or 32-bit";
	if (oksW != oiW || oksH != oiH || oksC != oiC) oksWhy = "its z stack and the image are different sizes";
	if (oksWhy != "") {
		close("Kept Stack");
		KeptNoStack++;
		if (KeptWhy == "") KeptWhy = oksWhy;
		return;
	}
	selectImage("Kept Stack");
	setMetadata("Info", "");
	//The selection stamps, as the cutter copies them
	oksKeys = newArray("FluoroMAP.Object", "FluoroMAP.Outline", "FluoroMAP.SelectionSet", "FluoroMAP.Prepared", "FluoroMAP.Background.Method",
		"FluoroMAP.Background.Field", "FluoroMAP.Background.Flag", "FluoroMAP.FlatField",
		"FluoroMAP.Field.CameraSize", "FluoroMAP.Field.Crop", "FluoroMAP.Field.Drift", "FluoroMAP.Field.DriftReference",
		"FluoroMAP.Field.DriftCrop", "FluoroMAP.Field.DriftShift", "FluoroMAP.Field.DriftUncorrected");
	oksTop = maxOf(8, ChannelsDetected);
	for (oksk = 1; oksk <= oksTop; oksk++) {
		oksKeys = Array.concat(oksKeys, "FluoroMAP.Background.Channel" + oksk);
		oksKeys = Array.concat(oksKeys, "FluoroMAP.DarkMean.Channel" + oksk);
		//The stack was shifted and cropped as its image was (PrAlignAs)
		oksKeys = Array.concat(oksKeys, "FluoroMAP.Field.Shift.Channel" + oksk);
	}
	oksVals = newArray(oksKeys.length);
	selectImage("Original Image");
	for (oksk = 0; oksk < oksKeys.length; oksk++) {
		oksPv = Property.get(oksKeys[oksk]);
		oksVals[oksk] = oksPv;
	}
	selectImage("Kept Stack");
	for (oksk = 0; oksk < oksKeys.length; oksk++) {
		if (oksVals[oksk] != "") Property.set(oksKeys[oksk], oksVals[oksk]);
	}
	CopyKeptDisplay();
	selectImage("Original Image");
	KeptStackRel = oksStack;
	KeptOpen = 1;
}

/* Original Image's display onto "Kept Stack", so a 3D selection opens as its 2D
 * selection does: per channel slot the LUT and range Image
 * processing saved (the base from its cells), then the composite
 * mode. The stack is Setup's, which never passes through Image processing, so
 * without this a 3D selection would carry Setup's own ranges, about twice as bright,
 * one channel at a time. Slot for slot: OpenKeptStack has checked the channel
 * counts agree, and both are Setup's preparation of one field, in one channel
 * order. Display only: no 3D routine reads it (each sets its own range).
 * setLut keeps every channel's range in batch mode [rulebook, Bit depth], and the
 * range is set after it anyway. Leaves the stack at channel 1.
 */
function CopyKeptDisplay() {
	selectImage("Original Image");
	if (bitDepth() == 24) return;
	getDimensions(ckdW, ckdH, ckdC, ckdZ, ckdT);
	ckdMode = "";
	if (ckdC > 1) Stack.getDisplayMode(ckdMode);
	ckdProj = Property.get("CompositeProjection");
	for (ckdS = 1; ckdS <= ckdC; ckdS++) {
		selectImage("Original Image");
		if (ckdC > 1) Stack.setChannel(ckdS);
		getLut(ckdR, ckdG, ckdB);
		getMinAndMax(ckdLo, ckdHi);
		selectImage("Kept Stack");
		if (ckdC > 1) Stack.setChannel(ckdS);
		setLut(ckdR, ckdG, ckdB);
		setMinAndMax(ckdLo, ckdHi);
	}
	selectImage("Original Image");
	if (ckdC > 1) Stack.setChannel(1);
	selectImage("Kept Stack");
	if (ckdC > 1) {
		Stack.setChannel(1);
		if (ckdProj != "") Property.set("CompositeProjection", ckdProj);
		Stack.setDisplayMode(ckdMode);
	}
}

/* Setup's Save full z stacks answer, in the settings a repeat of this analysis
 * reads: the record's own stage entries were written before it could change.
 */
function SaveZAnswerToSettings() {
	szaCfg = split(File.openAsString(StoredParameters), "\n");
	szaOn = GetStoredParameter(szaCfg, "SaveZStacks");
	if (szaOn != "") RepeatSettingsPatch("SaveZStacks", szaOn);
}

/* The prepared z stack of the time series open now, for Save to cut each
 * selection through every plane and frame (SaveKeptSeries). Found on the ledger
 * by the prepared image's path, as OpenKeptStack finds a z stack's: a native z
 * and t file's own, or a merged series' acquisitions joined along t, each
 * prepared as its projected time stack was (flat field, alignment, and each
 * frame's drift shift and the series' crop). Opened hidden as "Kept Stack" and
 * held to Original Image's width, height, channels and frames, to two planes or
 * more, and to 8 or 16 bits. Sets KeptOpen to 1; or counts the image in
 * KeptNoStack, the first reason in KeptWhy, and only its projected time stack
 * is saved. Names no image: the run is blinded.
 *
 * THEN, as OpenKeptStack does for a z stack, the selection stamps Original
 * Image carries are copied onto the stack, so every 4D selection says what it
 * is, which segmentation cut it and whether its frames were registered
 * (FluoroMAP.Field.Drift and the rest), as its projected time stack does; and
 * the z stack's field background is recorded on it a frame at a time
 * (RecordStackBackground, one value a frame), outside "Background Mask" when it
 * is open: Cell separation's mask as built, Draw ROIs' union of what was
 * drawn (SelectionUnion), each the outlines its field background was taken
 * outside of.
 */
function OpenKeptSeries() {
	KeptOpen = 0;
	oktImg = ConditionFolder + "Temp/Prepared images/" + ImageName;
	oktStack = "";
	for (okt = 0; okt < KeptImages.length; okt++) {
		//Compared with its case: == between strings ignores case
		if (lengthOf(KeptImages[okt]) != lengthOf(oktImg)) continue;
		if (startsWith(KeptImages[okt], oktImg)) oktStack = KeptStacks[okt];
	}
	oktWhy = "";
	if (oktStack == "") oktWhy = "Setup prepared no z stack for it";
	if (oktWhy == "") {
		if (!File.exists(FilePath + oktStack)) oktWhy = "its z stack is no longer on disk";
	}
	if (oktWhy != "") {
		KeptNoStack++;
		if (KeptWhy == "") KeptWhy = oktWhy;
		return;
	}
	open(FilePath + oktStack);
	rename("Kept Stack");
	getDimensions(oktW, oktH, oktC, oktZ, oktT);
	oktDepth = bitDepth();
	selectImage("Original Image");
	getDimensions(otiW, otiH, otiC, otiZ, otiT);
	if (oktZ < 2) oktWhy = "its z stack has only one plane";
	if (oktT != otiT) oktWhy = "its z stack has a different number of frames";
	if (oktDepth == 24 || oktDepth == 32) oktWhy = "its z stack is RGB or 32-bit";
	if (oktW != otiW || oktH != otiH || oktC != otiC) oktWhy = "its z stack and the image are different sizes";
	if (oktWhy != "") {
		close("Kept Stack");
		KeptNoStack++;
		if (KeptWhy == "") KeptWhy = oktWhy;
		return;
	}
	selectImage("Kept Stack");
	setMetadata("Info", "");
	//The selection stamps, OpenKeptStack's keys and the field background's noise width
	oktKeys = newArray("FluoroMAP.Object", "FluoroMAP.Outline", "FluoroMAP.SelectionSet", "FluoroMAP.Prepared", "FluoroMAP.Background.Method",
		"FluoroMAP.Background.Field", "FluoroMAP.Background.Flag", "FluoroMAP.FlatField",
		"FluoroMAP.Field.CameraSize", "FluoroMAP.Field.Crop", "FluoroMAP.Field.Drift", "FluoroMAP.Field.DriftReference",
		"FluoroMAP.Field.DriftCrop", "FluoroMAP.Field.DriftShift", "FluoroMAP.Field.DriftUncorrected");
	oktTop = maxOf(8, ChannelsDetected);
	for (oktk = 1; oktk <= oktTop; oktk++) {
		oktKeys = Array.concat(oktKeys, "FluoroMAP.Background.Channel" + oktk);
		oktKeys = Array.concat(oktKeys, "FluoroMAP.Background.Width.Channel" + oktk);
		oktKeys = Array.concat(oktKeys, "FluoroMAP.DarkMean.Channel" + oktk);
		oktKeys = Array.concat(oktKeys, "FluoroMAP.Field.Shift.Channel" + oktk);
	}
	oktVals = newArray(oktKeys.length);
	selectImage("Original Image");
	for (oktk = 0; oktk < oktKeys.length; oktk++) {
		oktPv = Property.get(oktKeys[oktk]);
		oktVals[oktk] = oktPv;
	}
	selectImage("Kept Stack");
	for (oktk = 0; oktk < oktKeys.length; oktk++) {
		if (oktVals[oktk] != "") Property.set(oktKeys[oktk], oktVals[oktk]);
	}
	CopyKeptDisplay();
	//Each frame's z stack field background, outside the field's outlines
	oktMask = "";
	if (isOpen("Background Mask")) oktMask = "Background Mask";
	RecordStackBackground(oktMask);
	selectImage("Original Image");
	KeptStackRel = oktStack;
	KeptOpen = 1;
}

/* The selection active on Original Image cut through "Kept Stack", every plane
 * and frame, and saved as Timecourse 3D Selections/<sksName>, beside its
 * projected time stack: the outline as overlay entry 0, where the box sat in
 * the field, and the stack it was cut from, with the stamps OpenKeptSeries put
 * on the stack, its z stack field background a frame at a time among them.
 * Intensity 3D T reads it. Every pixel in the box is the stack's own.
 */
function SaveKeptSeries(sksName) {
	selectImage("Original Image");
	getSelectionBounds(sksX, sksY, sksW, sksH);
	selectImage("Kept Stack");
	Overlay.clear;
	run("Restore Selection");
	//Add first: Duplicate carries no rectangle, and Draw ROIs has them
	run("Add Selection...");
	//On every plane and frame: Add Selection ties it to the current ones
	Overlay.setPosition(0, 0, 0);
	run("Duplicate...", "title=[Kept Series] duplicate");
	run("Select None");
	selectImage("Kept Stack");
	run("Select None");
	selectImage("Kept Series");
	getDimensions(sksCw, sksCh, sksC, sksZ, sksT);
	Property.set("FluoroMAP.Column.X0", d2s(sksX, 0));
	Property.set("FluoroMAP.Column.Y0", d2s(sksY, 0));
	Property.set("FluoroMAP.Cell.Box", d2s(maxOf(0, sksX), 0) + "," + d2s(maxOf(0, sksY), 0) + "," + d2s(sksCw, 0) + "," + d2s(sksCh, 0));
	Property.set("FluoroMAP.Column.Stack", KeptStackRel);
	sksDir = ResultsFolder(ConditionFolder, "Timecourse 3D Selections/");
	saveAs("ZIP", sksDir + sksName);
	close();
	KeptSeriesSaved++;
}

//1 when Setup moved a channel of Original Image by part of a pixel (Sub-pixel alignment), off its shift stamps
function KeptPartPixel() {
	selectImage("Original Image");
	kppOut = 0;
	kppN = 1;
	kppS = Property.get("FluoroMAP.Field.Shift.Channel1");
	while (kppS != "") {
		kppFirst = split(kppS, " ");
		kppXY = split(kppFirst[0], ",");
		if (kppXY.length == 2) {
			kppX = parseFloat(kppXY[0]);
			kppY = parseFloat(kppXY[1]);
			if (kppX != round(kppX)) kppOut = 1;
			if (kppY != round(kppY)) kppOut = 1;
		}
		kppN++;
		kppS = Property.get("FluoroMAP.Field.Shift.Channel" + kppN);
	}
	selectImage("Kept Column");
	return kppOut;
}

/* The selection active on Original Image cut through "Kept Stack" and saved
 * with every plane, as 3D Selections/<skcName> beside its 2D selection
 * (Cell separation's cell from the ROI Manager, Draw ROIs' drawn outline
 * restored, as SaveKeptSeries takes them): the box its 2D selection was cut
 * from, the outline as overlay entry 0, added before the copy since
 * Duplicate carries no rectangle, the selection stamps and the z stack's
 * field background (both copied onto the stack, by OpenKeptStack and
 * RecordStackBackground), and
 *   FluoroMAP.Column.X0, .Y0           where the box sat in the field
 *   FluoroMAP.Column.Stack             the stack it was cut from
 * Nothing is read from the column itself: the 3D routines' background is the
 * stack's field background, read outside every outline of the field and never
 * in the box's corners, where a neighbour reaches in. The column reading an
 * older selection carries (FluoroMAP.Background3D) is not written.
 * Every pixel in the box is the stack's own. When the z step was Max projection (all
 * slices), the column's projection must equal the 2D image's box on every
 * channel, as it does whenever the stack was prepared as the image was; a
 * column that does not is refused and counted. Not asked where a channel was
 * moved by part of a pixel: the planes and the projection are each
 * interpolated, so the two differ with nothing wrong (KeptPartPixel).
 */
function SaveKeptColumn(skcName) {
	selectImage("Original Image");
	getSelectionBounds(skcX, skcY, skcW, skcH);
	selectImage("Kept Stack");
	Overlay.clear;
	run("Restore Selection");
	//Add first: Duplicate carries no rectangle, and Draw ROIs has them
	run("Add Selection...");
	//On every plane: Add Selection ties it to the current one, plane 1
	Overlay.setPosition(0, 0, 0);
	run("Duplicate...", "title=[Kept Column] duplicate");
	run("Select None");
	selectImage("Kept Stack");
	run("Select None");
	selectImage("Kept Column");
	getDimensions(skcCw, skcCh, skcC, skcZ, skcT);
	skcWhy = "";
	skcPart = KeptPartPixel();
	if (KeptZMethod == "Max projection (all slices)" && skcPart == 0) {
		selectImage("Original Image");
		run("Select None");
		makeRectangle(skcX, skcY, skcW, skcH);
		run("Duplicate...", "title=[Kept Crop] duplicate");
		selectImage("Original Image");
		run("Select None");
		selectImage("Kept Column");
		run("Z Project...", "projection=[Max Intensity] all");
		rename("Kept Projection");
		imageCalculator("Difference create stack", "Kept Projection", "Kept Crop");
		rename("Kept Difference");
		//One channel projects to one plane, where Stack.getStatistics stops
		if (nSlices > 1) Stack.getStatistics(skcDn, skcDmean, skcDmin, skcDmax);
		else getRawStatistics(skcDn, skcDmean, skcDmin, skcDmax);
		close("Kept Difference");
		close("Kept Projection");
		close("Kept Crop");
		if (skcDmax != 0) skcWhy = "a selection's projection differs from its 2D image";
	}
	if (skcWhy != "") {
		close("Kept Column");
		KeptRefused++;
		if (KeptWhy == "") KeptWhy = skcWhy;
		return;
	}
	selectImage("Kept Column");
	Stack.setPosition(1, 1, 1);
	run("Select None");
	Property.set("FluoroMAP.Column.X0", d2s(skcX, 0));
	Property.set("FluoroMAP.Column.Y0", d2s(skcY, 0));
	//Its 2D twin's box: the same crop of the same field (StampCellPosition)
	Property.set("FluoroMAP.Cell.Box", d2s(maxOf(0, skcX), 0) + "," + d2s(maxOf(0, skcY), 0) + "," + d2s(skcCw, 0) + "," + d2s(skcCh, 0));
	Property.set("FluoroMAP.Column.Stack", KeptStackRel);
	skcDir = ResultsFolder(ConditionFolder, "3D Selections/");
	saveAs("ZIP", skcDir + skcName);
	close();
	KeptSaved++;
}

/* THE FIELD BACKGROUND OF THE KEPT Z STACK (the selection-only rule), pooled
 * over the planes, on
 * "Kept Stack" after OpenKeptStack, so every column SaveKeptColumn cuts from
 * it carries it: per channel slot, the most common raw value of the stack's
 * voxels outside every outline of the field and a 4 um margin round them,
 * every plane pooled in one histogram, by the 2D field background's rule
 * (PooledBackgroundMode, PlaneBackgroundMode's: 0 and the top value left out,
 * a dimmer peak taking over), and its noise width, the left half-width at
 * exp(-0.5). The outlines are the ones RecordFieldBackground took the field's
 * outside of (rsbMask, Background Mask: the mask as built, before the paint
 * screen), grown as it grows them (OutsideSelection, the margin from the
 * stack's own calibration), so a 3D routine reads the field's background and
 * nothing in a column's corners, where a neighbour reaches into the box. The
 * top value is the stack's, its largest raw value on any plane, and the
 * search starts at its smallest (1 at least), as PlaneBackgroundMode's at the
 * plane's. A mask with no cells, or nothing outside them, measures every
 * voxel, as the field's record does (its flag, copied onto the stack, says
 * which). The 2D field stamp the column also carries is the projection's,
 * which sits above any one plane's, so a 3D routine reads this one.
 *
 * A TIME SERIES WITH Z (OpenKeptSeries) gets one value a frame, each pooled
 * over that frame's planes alone, its top value and smallest value that
 * frame's: the selection-only rule's background for each frame of a 4D
 * selection, as the 2D field background is one value a frame. A z stack of
 * one frame reads exactly as it did. rsbMask "" measures every voxel, as
 * RecordFieldBackground does with no outlines.
 *
 * Keyed by the ORIGINAL channel, the N of the slot's Channel<N> label, by
 * RecordFieldBackground's rule (no label at all: the slot; a slot unlabelled
 * among labelled ones: skipped):
 *   FluoroMAP.Background.Stack.Channel<N>        the value, one number, or one
 *                                                a frame, comma-separated
 *   FluoroMAP.Background.Stack.Width.Channel<N>  its noise width, the same
 *   FluoroMAP.Background.Stack.Method            "field stack mode v1.0":
 *                                                present on every stamped
 *                                                stack, which Read3DBackground
 *                                                tests. Bump if the statistic
 *                                                changes
 * NaN where nothing is left once 0 and the top value are out. Pixels are not
 * changed. Leaves Original Image current. Byte-identical in both macro 3s
 * (verify.sh).
 */
function RecordStackBackground(rsbMask) {
	selectImage("Kept Stack");
	run("Select None");
	getDimensions(rsbW, rsbH, rsbC, rsbZ, rsbT);
	rsbDepth = bitDepth();
	//The margin in pixels, from the stack's own calibration (RecordFieldBackground's rule)
	rsbMarginUm = 4;
	getPixelSize(rsbUnit, rsbPw, rsbPh);
	rsbGrow = 0;
	if (rsbPw > 0) {
		if (rsbUnit == "micron" || rsbUnit == "microns" || rsbUnit == "um" || rsbUnit == getInfo("micrometer.abbreviation"))
			rsbGrow = round(rsbMarginUm / rsbPw);
	}
	//1 or 2: the ROI clipboard holds the outside; 0 (no cells or no mask) or -1 (no outside): every voxel
	rsbOutside = 0;
	if (rsbMask != "") rsbOutside = OutsideSelection(rsbMask, rsbGrow);
	rsbPaste = 0;
	if (rsbOutside > 0) rsbPaste = 1;
	selectImage("Kept Stack");
	run("Select None");
	//Value-indexed at either depth: 65536 bins at 16-bit, 256 at 8-bit [rulebook, getHistogram]
	rsbBins = 65536;
	if (rsbDepth == 8) rsbBins = 256;
	rsbOrig = newArray(rsbC);
	rsbLabelled = 0;
	for (rsbS = 1; rsbS <= rsbC; rsbS++) {
		Stack.setPosition(rsbS, 1, 1);
		rsbLab = getMetadata("Label");
		if (matches(rsbLab, "Channel[0-9]+")) {
			rsbOrig[rsbS - 1] = parseInt(substring(rsbLab, 7));
			rsbLabelled++;
		}
	}
	if (rsbLabelled == 0) {
		for (rsbS = 1; rsbS <= rsbC; rsbS++) rsbOrig[rsbS - 1] = rsbS;
	}
	for (rsbS = 1; rsbS <= rsbC; rsbS++) {
		rsbN = rsbOrig[rsbS - 1];
		if (rsbN < 1) continue;
		//One value a frame, each over that frame's planes, joined by commas
		rsbVal = "";
		rsbWVal = "";
		for (rsbt = 1; rsbt <= rsbT; rsbt++) {
			rsbCounts = newArray(rsbBins);
			rsbLo = rsbBins;
			rsbTop = 0;
			for (rsbz = 1; rsbz <= rsbZ; rsbz++) {
				Stack.setPosition(rsbS, rsbz, rsbt);
				//The whole plane's range: the top value and where the search starts
				run("Select None");
				getRawStatistics(rsbPn, rsbPmean, rsbPmin, rsbPmax);
				if (rsbPmin < rsbLo) rsbLo = rsbPmin;
				if (rsbPmax > rsbTop) rsbTop = rsbPmax;
				//The outside of the grown outlines, pasted where it was [TESTED]
				if (rsbPaste == 1) Roi.paste;
				getRawStatistics(rsbOn, rsbOmean, rsbOmin, rsbOmax);
				getHistogram(rsbVals, rsbHist, rsbBins);
				for (rsbv = rsbOmin; rsbv <= rsbOmax; rsbv++) rsbCounts[rsbv] = rsbCounts[rsbv] + rsbHist[rsbv];
			}
			run("Select None");
			//Assigned first: an array-returning call may not be an argument [rulebook, The parser]
			rsbRead = PooledBackgroundMode(rsbCounts, rsbLo, rsbTop);
			rsbOne = "NaN";
			if (!isNaN(rsbRead[0])) rsbOne = d2s(rsbRead[0], 0);
			rsbWOne = "NaN";
			if (!isNaN(rsbRead[1])) rsbWOne = d2s(rsbRead[1], 0);
			if (rsbt > 1) {
				rsbVal = rsbVal + ",";
				rsbWVal = rsbWVal + ",";
			}
			rsbVal = rsbVal + rsbOne;
			rsbWVal = rsbWVal + rsbWOne;
		}
		//Every argument a typed string: Property.* is suspect for a bare call [rulebook, The parser]
		rsbKey = "FluoroMAP.Background.Stack.Channel" + d2s(rsbN, 0);
		Property.set(rsbKey, rsbVal);
		rsbKey = "FluoroMAP.Background.Stack.Width.Channel" + d2s(rsbN, 0);
		Property.set(rsbKey, rsbWVal);
	}
	Stack.setPosition(1, 1, 1);
	run("Select None");
	rsbKey = "FluoroMAP.Background.Stack.Method";
	rsbVal = "field stack mode v1.0";
	Property.set(rsbKey, rsbVal);
	selectImage("Original Image");
}

/* PlaneBackgroundMode's rule on a histogram already pooled: pcCounts[v] the
 * voxels at value v outside the outlines through every plane (0 included),
 * pcLo the smallest raw value and pcMax the largest (the top value) of the
 * whole stack. 0 and pcMax are left out and the search starts at pcLo, 1 at
 * least. Returns [value, noise width], both NaN when nothing is left. From the
 * mode on, line for line PlaneBackgroundMode's (the mode, a dimmer peak taking
 * over on a mode of 1000 voxels or more, the left half-width at exp(-0.5)), so
 * a one-plane stack reads as that plane does.
 */
function PooledBackgroundMode(pcCounts, pcLo, pcMax) {
	pcOut = newArray(NaN, NaN);
	if (pcLo < 1) pcLo = 1;
	pcBest = NaN;
	pcBestN = 0;
	for (pc = pcLo; pc < pcMax; pc++) {
		if (pcCounts[pc] > pcBestN) {
			pcBestN = pcCounts[pc];
			pcBest = pc;
		}
	}
	//A dimmer peak below the mode is the background instead (PlaneBackgroundMode)
	if (pcBestN >= 1000) {
		pcHalf = pcBestN / 2;
		pcDark = -1;
		for (pc = pcBest - 1; pc >= pcLo; pc--) {
			if (pcCounts[pc] < pcHalf) { pcDark = pc; pc = pcLo - 1; }
		}
		if (pcDark >= pcLo) {
			pcReach = pcBest - 1.5 * (pcBest - pcDark);
			pcDim = -1;
			for (pc = pcLo; pc <= pcReach; pc++) {
				if (pcCounts[pc] >= pcHalf) {
					if (pcDim < 0) pcDim = pc;
					if (pcCounts[pc] > pcCounts[pcDim]) pcDim = pc;
				}
			}
			if (pcDim >= 0) pcBest = pcDim;
		}
	}
	//The noise width of the value chosen, PlaneBackgroundMode's loop
	pcW = NaN;
	if (!isNaN(pcBest)) {
		pcLim = pcCounts[pcBest] * exp(-0.5);
		pcX = pcBest;
		while (pcX > 1) {
			if (pcCounts[pcX] < pcLim) {
				break;
			}
			pcX--;
		}
		pcW = maxOf(1, pcBest - pcX);
	}
	pcOut[0] = pcBest;
	pcOut[1] = pcW;
	return pcOut;
}

/* A string as a quoted JavaScript literal: backslash, quote and newline escaped.
 * Byte-identical to the copies in Setup, the automated Image processing and
 * Draw ROIs.
 */
function JsQuote(s) {
	jqOut = "";
	//The line and paragraph separators end a literal: the script would not parse
	jqLs = fromCharCode(8232);
	jqPs = fromCharCode(8233);
	for (jqI = 0; jqI < lengthOf(s); jqI++) {
		jqC = substring(s, jqI, jqI + 1);
		if (jqC == "\\") jqC = "\\\\";
		if (jqC == "'") jqC = "\\'";
		if (jqC == "\n") jqC = "\\n";
		if (jqC == jqLs) jqC = "\\u2028";
		if (jqC == jqPs) jqC = "\\u2029";
		jqOut = jqOut + jqC;
	}
	return "'" + jqOut + "'";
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
