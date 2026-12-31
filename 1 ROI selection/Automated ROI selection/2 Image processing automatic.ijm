//////////////////////////////////////////////////////////////////////////////
// FluoroMAP - 2 Image processing (automated segmentation path)
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// The thresholding channel, then a pass over the images Setup prepared (each
// condition's Temp/Prepared images/: flat-field corrected, aligned, joined
// into time series, what Setup excluded left out) and the settings before it:
//   TuneSegmentation()  the thresholding settings and the segmentation method,
//                       judged on this run's images
//   FileOpener()        thresholds the cell channel into the cell mask, written
//                       to Temp/Outlines/ for Cell separation to cut
//
// Formatting mirrors '1 Setup.ijm'.
//////////////////////////////////////////////////////////////////////////////

/////////////////////////// initialize variables ////////////////////////////
// Declared at the top: every one of these is written in one function and read
// in another, which without `var` are unrelated locals. Path, ImagesFolder and
// OutlinesFolder in particular are set in the file loop and read by Save(),
// so they must be declared at file scope.
// Paths and file handling
	var FilePath;
	var FileType;
	var StoredParameters;
	var ROISelectionType;
	//Set by SettleBranch when this run switches the experiment's branch, made and cleared by PrepareRun
	var BranchSwitched = 0;
	var DocPath;
	var DocManifests;
	var DocStaging;
	var DocExclusions;
	var DocDiagnostics;
	var DocRecords;
	//Holds one file per stage run, assembled into the Segmentation record and
	//pruned when it is written. Scaffolding, not a record.
	var DocTrail;
	var DataFolders;
	var ProcessingPath;
	var TempFolder;
	var ImagesFolder;
	var OutlinesFolder;
	//The per-frame cell masks for a time series - see CellAreaProcessingSeries.
	//Absent for a flat image, which is what "projection only" means downstream.
	var FrameOutlinesFolder;

	/* How a time series is masked. Asked once per run, only when the run
	 * actually contains one - see AskMaskMode. Not a config key: it is on the
	 * image list's first line (MaskModeKeep), so a resumed run masks the rest
	 * as it masked the first, and in the trail entry's repeat settings as
	 * IP.MaskMode, for a repeat to apply (RepeatMaskMode).
	 */
	var MaskMode = "";
	var MASK_PROJECT = "One mask for the whole series (projection)";
	var MASK_PERFRAME = "A mask per frame (tracks objects that move or change shape)";
	var SeriesInRun = 0;
	/* THE MEMORY ONE FIELD NEEDS (the memory and disk checks; FieldNeedBytes),
	 * fitted to the pass measured at forced 16 MB and 1 MB G1
	 * regions, and a plane of 4608 x 4608 and series of 150 and 400 frames at
	 * 16 MB, every need at or above what the pass held and within a tenth of
	 * it: the field's pixels times IP_NEED_FIELD, what each further MB of a
	 * series held up to 2.4 GB (1.146, masked as one), its plane's 32-bit
	 * working copies times IP_NEED_PLANE (the cell mask chain's and the
	 * split's: 3308 MB on a 216 MB plane of 6144 x 6144 By nuclei), masking a
	 * series frame by frame, its frames' masks at a byte a pixel times
	 * IP_NEED_FRAMES, and NEED_REGIONS of G1's whole regions, which a small
	 * heap holds besides the arrays (HeapRegionBytes, none under another
	 * collector)
	 */
	var IP_NEED_FIELD = 1.15;
	var IP_NEED_PLANE = 18.75;
	var IP_NEED_FRAMES = 1.04;
	var NEED_REGIONS = 5;
	//The last need OpenField judged, and the fields the pass left out as too large, the largest's need
	var FieldNeedLast = 0;
	var MemorySkipped = 0;
	var MemorySkippedNeed = 0;
	var path;
	//Where BuildManifest found a condition's images - its Temp/Prepared images/
	var SourceFolder;
	var SourceType;
	var SourceIsPipeline;

/* Manifest and resume. This stage is fully automated, so the manifest is not
 * shuffled - there is no operator judgement to blind, and a deterministic order
 * keeps the per-image saturation log readable. What it buys is resume: an
 * interrupted run would otherwise reprocess every image from the beginning,
 * with no record of how far it had got.
 */
	var ManifestPath;
	var ProgressPath;
	var RelPaths;
	var Analyzed;
	var Seed;
	var MetaLine;
	var imgIndex;
	var RelPath;
	var ImageName;
	var ConditionFolder;
/* Conditions that contributed no images to the manifest - see BuildManifest.
 * The string is initialised to "" rather than left bare: an unset var reads as
 * the number 0, so the emptiness test that builds the comma-separated list would
 * compare 0 against a string and never match.
 */
	var EmptyConditions = "";
	var EmptyConditionCount = 0;

// Channel configuration
	var ChannelsDetected;
	//Read since the conversion stage began writing only included channels - an
	//image arriving here has UsedChannelCount channels, not ChannelsDetected.
	var ChannelUsed;
	var UsedChannelCount = 0;
	//Display color per original channel number, chosen in Setup's channel table
	//and read from the config. See the channel color section.
	var ChannelColor;
	/* What the saved images carry besides their colors, per original channel:
	 * the range ApplyChannelDisplay sets, and its base, stamped beside it for
	 * Cell separation's paint screen. See the channel display section.
	 */
	var DisplayLo;
	var DisplayHi;
	var DisplayBaseLo;
	var DisplayBaseHi;
	var CellMaskChannel;

// Segmentation parameters
	//Micron areas from the config. The pixel forms are derived per image at the
	//point of use and are never stored - see ReadSettingsFile.
	var CellSizeUm2;
	var CellSize;
	/* The local threshold that replaced Triangle on the cell mask, chosen and
	 * tuned on real cells by testing. Held in microns and converted against
	 * each image's own calibration - a pixel radius breaks silently on a change
	 * of objective [rulebook, Calibration], and the closing radius sits on a cliff:
	 * Testing measured 5 px clean, 10 px marking 8% of the frame, and 20 px
	 * marking 91% as background speckle bridges into a sheet.
	 *
	 * CellOffset is in raw grey levels, being a brightness and not a distance.
	 * CellMedianPx is in pixels: a median is a rank filter over whole pixels, so
	 * a fractional radius rounds to its neighbour's kernel or, below half a
	 * pixel, to no filter at all.
	 *
	 * Asked here, in the preview and Smart settings (TuneThresholding), and
	 * written by WriteThresholdSettings; the pass renders with the same four
	 * stages the preview does (CellAreaProcessing).
	 */
	var CellBlockUm;
	var CellOffset;
	var CellCloseUm;
	var CellMedianPx;
	/* The brightness floor and Global intensity are fractions of the frame's range.
	 */
	var CellHazeFrac;
	/* Global intensity, the cut's position in % of the frame's range; 100 is off.
	 * The windows and the record show 100 minus this, the top share of the range.
	 * See CellGlobalCut. Declared off: a bare var reads 0, a cut at the frame's
	 * minimum that adds every pixel, so a caller that never reads the config
	 * (a test harness) renders without it. ReadSettingsFile gives 95.
	 */
	var CellGlobalPct = 100;
	//The seeded gate's level, in Local intensity's units; 0 is off, absent reads 0.75. See CellSeedGate.
	var CellSeedLevel;
	//The path a run's masks were made on, as the config records it (ThresholdPathGuard); "" for none
	var ThresholdPathStored = "";
	/* The bounded fill's test of a hole (FillHolesUpTo): filled whole when at
	 * least this share of its pixels are at or above the field's background
	 * plus CellFillLevel of the way to the cells' median, and otherwise left
	 * whole and empty. Never part of a hole.
	 */
	var FILL_HOLE_SHARE = 0.5;
	/* The operator's Hole fill brightness: a setting, since
	 * no one level serves every set. On Hyper7 the dim nuclei scored 0.17 and up,
	 * so 0.12 sits below them; BBBC020's hazy gaps sit 0.15-0.20,
	 * half their pixels the halo beside the cells, and pass it.
	 * Declared at that 0.12, which ReadSettingsFile also gives an absent
	 * key, so a caller that never reads the config renders as the pass does.
	 */
	var CellFillLevel = 0.12;
	/* The same test of a region open to the frame (a cell's interior running
	 * off the image), at this level or CellFillLevel, whichever is higher. On a
	 * confluent field every channel of background between two edge cells opens
	 * onto the frame; on BBBC020 they sat 0.15-0.20 of the way and passed 0.12,
	 * where the cells' interiors sat 0.5 and up. The cost: a dim
	 * nucleus cut by the frame stays empty.
	 */
	var FILL_EDGE_LEVEL = 0.3;
	//FillHoleCut's background and cells' median, for FillHolesUpTo's second cut; NaN when unmeasured
	var FillCutBg = NaN;
	var FillCutMed = NaN;
	/* The largest hole the cell mask fills, in um^2: fixed, not a setting.
	 * The background cut above, not the size, keeps
	 * background ringed by touching cells empty, and a cap small enough to
	 * matter left a large cell's interior a hole: at 300, BBBC020's 48 um
	 * macrophages at Detail 11.3 gave cell F1 0.18, at 3000 0.40. On Hyper7
	 * every cap from 300 to 10000 gives the same masks, and the fill takes no
	 * longer at 10000.
	 */
	var CELL_FILL_UM2 = 10000;
	/* Global intensity's gate (CellGlobalCut): a piece of the global cut is kept
	 * when at least GLOBAL_SEEN_SHARE of it is seen, by the local threshold or
	 * at the frame's maximum. On empty fields the local mask held 0.01-0.06% of
	 * the cut's largest piece, on a sparse Hyper7 field at Global intensity 5
	 * 4%; 0.1, 0.2 and 0.3 gave the same
	 * masks once the maximum counted. A constant, not a
	 * setting.
	 */
	var GLOBAL_SEEN_SHARE = 0.2;
	/* What each channel shows, Setup's Channel type tokens (Cell, Nucleus,
	 * Brightfield, Other, "" unanswered): the thresholding channel question names
	 * each channel by it. Cell separation stamps the thresholding channel's
	 * answer on every selection (its ThresholdedObject).
	 */
	var ChannelContent;
	//1 once the thresholding channel has been asked this run - see the main body
	var ThresholdChannelAsked = 0;
	/* The pixel-size override Setup put in force for the conversion, read only to
	 * fingerprint the Smart settings journal (GuidedPrint), so a journal from
	 * before a change of override is not resumed.
	 */
	var PixelSizeOverrideXUm = 0;
	var PixelSizeOverrideYUm = 0;

// Threshold tuning - see TuneThresholding
	/* Where the preview goes next, written and read by CellVisualizerLoop only:
	 * NAV_REMAIN, NAV_SMART, NAV_EXIT or NAV_ACCEPT, from the button pressed.
	 */
	var CellNav;
	/* What the preview does with the picture next: render this image again, or
	 * open another. File scope: a write inside the loop would otherwise create a
	 * function-local.
	 */
	var CellVis;
	var Checkpoint = false;
	//Fields ThresholdFieldLoop opened; 0 after it means none could be
	var FilesProcessed = 0;
	/* The preview's answers, bound once and used both as the button's text and in
	 * the test. A label compared against a repeated literal is unguarded by
	 * anything in this language, and a string that matches no branch is a silent
	 * no-op rather than an error.
	 *
	 * The preview is a window of buttons (PreviewScreen); each
	 * PV_ label is a button's text. CellVis and CellNav carry the outcome, in the
	 * VIS_ and NAV_ words, which the Smart settings screens share. Accept settings
	 * and continue, which goes on to the segmentation method and the pass, is handled
	 * as the else of the other destinations, not compared against.
	 */
	var VIS_RERENDER = "Re-render overlay";
	var VIS_NEXTIMAGE = "Assess next image";
	var NAV_REMAIN = "Remain in preview";
	var NAV_SMART = "Smart settings";
	var NAV_EXIT = "Save and exit";
	var NAV_ACCEPT = "Accept settings and continue";
	var PV_RERENDER = "Re-render overlay";
	var PV_NEXT = "Assess different image";
	var PV_STEPS = "Debug: Walk through thresholding steps";
	var PV_EXIT = "Save and exit";
	var PV_SMART = "Smart settings";
	var PV_ACCEPT = "Accept settings and continue";
	var PV_MOVED = "Not drawn yet: press " + PV_RERENDER + " to see the new settings before accepting.";
	//The two ways into thresholding, asked by ChooseThresholdMethod
	var TH_SMART = "Smart settings";
	var TH_MANUAL = "Thresholding settings";
	//Offered only with a journal to resume; the round number is appended
	var TH_RESUME = "Resume Smart settings at round ";
	//Set by ChooseThresholdMethod, read and cleared by ThresholdFieldLoop
	var ThreshStartSmart = false;
	/* False only inside CellAreaProcessing: RenderFinish then leaves the size
	 * gate to the processing loop, which gates after the split, and after the
	 * union of a series' frame masks (CellAreaProcessingSeries).
	 */
	var RenderGate = true;

// Processing toggles
	/* Read by WriteProcessingTrail, which is a different function from the
	 * ReportCompletion that sets it - without the declaration that assignment
	 * makes a local and the trail reads an undefined name [rulebook, Variables and
	 * scope].
	 */
	var ProcessedOutputs = 0;
	//1 when ReportCompletion is only showing a finished run's numbers again: its
	//count and its trail entry are on disk already (TrailWrittenSinceManifest)
	var ReportRecorded = 0;
	var TrailStarting = 0;
	//The text each field of the thresholding preview was shown with, in order
	//(PreviewRow), so an untouched field keeps its exact value (PreviewNumber)
	var PreviewShown = newArray(0);

// The shared block's exclusion test reads it; Setup leaves the excluded images out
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


// Run state
	var ImagesProcessed = 0;
	var ImagesSkipped = 0;
	/* The step list (ProcessingStepsOpen): its rows and their states, its start,
	 * and its record's name, "" since this program keeps no step record. A
	 * harness puts anything but "" in ProcessingStepsScripted to open no window.
	 */
	var StepLabels = newArray(0);
	var StepStates = newArray(0);
	var StepsOn = 0;
	var StepsStarted = "";
	var StepsRecordName = "";
	var ProcessingStepsScripted = "";
	var PSTEP_CHANNEL = 0;
	var PSTEP_MASKING = 1;
	var PSTEP_THRESH = 2;
	var PSTEP_SPLIT = 3;
	var PSTEP_PASS = 4;
	/* In a repeat (Repeat analysis), what a notice would have waited on and the
	 * answers it applied in the operator's place, as smaller text under the
	 * end-of-run message (RunNotice, IpRepeatNote), which the menu carries into
	 * its closing report; "" otherwise, so a run outside a repeat ends on the
	 * window it always did.
	 */
	var RepeatNotes = "";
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
//Pinned top-left and raised at the start of every operation - it carries the
//progress bar, and it is the one window nothing else in this pipeline places.
RaiseMainWindow();
setBatchMode(true);

/* Binary polarity is pinned once, before anything can run Convert to Mask or
 * Fill Holes. Left to the preference, the cell mask would take its polarity
 * from whatever the user last saved in Process > Binary > Options.
 */
setOption("BlackBackground", true);
run("Options...", "iterations=1 count=1 black");

//Every document this macro writes lives in the Documentation folder
EnsureDocFolder();

ManifestPath = DocFile("Image processing manifest.csv");
ProgressPath = DocFile("Image processing progress.txt");

/* SETUP'S PREPARED IMAGES, and nothing else, are what this program opens:
 * each condition's Temp/Prepared images/,
 * flat-field corrected, aligned and joined by Setup's last step, with what
 * Setup excluded already left out. Refused, before the first question, unless
 * Setup has finished preparing them and they are all on disk - see
 * PreparedGate. The steps before it (the z step, saturation, the series, the
 * flat field, the alignment) each leave Setup's last step undone while they
 * are, so this one gate stands for them all.
 */
PreparedGate();
/* THE BRANCH: this one's once PrepareRun builds this run's manifest, asked
 * first only when the other branch has processed images or cells on disk -
 * see SettleBranch.
 */
/* CELLPOSE SEGMENTATION: this program in its Cellpose mode, on Cellpose's own
 * branch, when the main menu's Cellpose page started it (CellposeModeOf).
 * CellposeBranch says the branch, CellposeMode the model: Cellpose borders
 * sets the model on this branch (SPLIT_CPBORDERS)
 */
CellposeMode = CellposeModeOf();
CellposeBranch = 0;
if (CellposeMode != "") CellposeBranch = 1;
if (CellposeBranch == 0) SettleBranch("Automated");
if (CellposeBranch == 1) SettleBranch("Cellpose");

/* THE THRESHOLDING CHANNEL IS THE FIRST QUESTION, with the thresholding method
 * in the same window, on a run with nothing processed on disk, after the upstream
 * checks above, which can stop the run. NothingProcessedYet asks PrepareRun's
 * question without its dialogs, so the two cannot disagree. A run PrepareRun
 * starts over is asked further down, before its thresholding; a resumed run
 * keeps the channel its finished half was segmented on.
 *
 * A REPEAT ASKS NOTHING (Repeat analysis: the main menu runs this program as
 * one step of a chain, with the ImageJ property RepeatValue reads). The main
 * menu seeded the config with analysis 1's keys before Setup ran, so the
 * channel, the thresholding and the splitting are already there,
 * read by ReadSettingsFile, and the run keeps them as a resumed run keeps its
 * finished half's, on a queue PrepareRun builds or resumes from the repeat's
 * answers (RepeatRunAnswer). No channel window, no preview or Smart settings,
 * no splitting screen, search or nucleus step, and none of their pictures.
 */
ThresholdChannelAsked = 0;
ipRepeat = RepeatValue("source");
tcFresh = NothingProcessedYet();
/* THE STEP LIST (ProcessingStepsOpen), beside the ImageJ toolbar until the end-of-run
 * window: opened here on a fresh run, so the channel window is its first row;
 * on a run with something processed, after PrepareRun, which can end the run
 * first (already complete).
 */
if (tcFresh) {
	ProcessingStepsOpen();
	if (ipRepeat == "" && CellposeBranch == 0) ChannelStep();
}

/* The darkfield set against the images' own backgrounds, again here, where its
 * dark level is stamped on every cell. A notice, never a stop - see
 * DarkSetNote; a darkfield folder chosen since Setup prepared the images is
 * refused above (PreparedGate). In a repeat, no one waits on it: it is a note
 * on the end-of-run window (RunNotice).
 */
dsNote = DarkSetNote();
if (dsNote != "") RunNotice("Darkfield images", dsNote);

//Build a new manifest or resume an existing one
PrepareRun();
if (StepLabels.length == 0) ProcessingStepsOpen();

/* After PrepareRun, so it can see whether anything is already on disk: a run
 * resumed in other colors than it started in is not resumed.
 */
SettleChannelColors();

/* FRESH OR RESUMED FOR GOOD: PrepareRun and SettleChannelColors are the two
 * that start a run over. A run started over asks its thresholding channel
 * here, as a fresh run asks it before anything else, so the step list's rows
 * are answered in their order; a resumed run's kept rows are done here too.
 * tsKeep is 1 for a run that keeps its settings: a resumed one, or any run in
 * a repeat, fresh queue or not.
 */
tsDone = 0;
for (tsQ = 0; tsQ < RelPaths.length; tsQ++) {
	if (Analyzed[tsQ] == 1) tsDone++;
}
tsKeep = 0;
if (tsDone > 0) tsKeep = 1;
if (ipRepeat != "") tsKeep = 1;
//Kept settings that split with a removed method are refused by name, never run as By hand
if (tsKeep == 1 && SplitRemovedWords != "") exit("This run's settings split touching objects " + SplitRemovedWords + ",\n"
	+ "which FluoroMAP no longer has.\n \n"
	+ "Run Image processing again, choose Overwrite results, and choose By nuclei, Cellpose borders, By hand or Cellpose.");
if (CellposeBranch == 1) {
	//Cellpose's channel screens are CellposePrepare's, below
} else if (tsKeep == 0) {
	if (ThresholdChannelAsked == 0) ChannelStep();
} else {
	//Kept from the run's finished half, or in a repeat analysis 1's, and asked of nobody
	tsKept = "kept";
	if (ipRepeat != "") tsKept = "repeated";
	StepsPost(PSTEP_CHANNEL, "done", tsKept);
	StepsPost(PSTEP_THRESH, "done", tsKept);
	StepsPost(PSTEP_SPLIT, "done", tsKept);
}
DetectSeriesInRun();
//Its row is hidden but on a run holding a time series, the one run that asks
if (SeriesInRun == 1) StepsPostBefore(PSTEP_MASKING, "review", "");
AskMaskMode();
if (SeriesInRun == 1) {
	mmWord = "One mask";
	if (MaskMode == MASK_PERFRAME) mmWord = "Per frame";
	StepsPost(PSTEP_MASKING, "done", mmWord);
}

/* The skip record. A resumed run must append to what an earlier run wrote, so
 * this is the header-guarded form rather than StartDocCsv; BuildManifest resets
 * the file when a fresh manifest is built, which is the only point at which the
 * previous run's skips stop describing this one.
 *
 * It records only skips that are not already written down somewhere else.
 * Exclusions from the saturation and structure checks have their own CSVs and
 * are not duplicated here; a channel-absent skip in the processing loop was
 * recorded nowhere at all, which meant an image could silently leave the run.
 */
EnsureDocCsvHeader("Skipped images - processing.csv", "Filename,Stage,Reason");

/* THE THRESHOLDING AND THE SEGMENTATION METHOD, on a run with nothing processed:
 * judged on this run's own images, opened as
 * the pass will open them - the images Setup prepared - and the segmentation
 * method last, so its last answer starts the pass (no
 * display screen after it). A resumed run asks neither: no dataset is segmented
 * at two settings, so it keeps those its finished half used, and
 * its thresholding channel must still be one this run can threshold. A repeat
 * asks neither, and is checked the same way: analysis 1's channel and path
 * must hold here too. tsKeep is set above, once the run is fresh or resumed
 * for good.
 */
if (CellposeBranch == 1) {
	//Cellpose: the channels and the smallest object, then the install, the worker and the size decision
	CellposePrepare(tsKeep);
} else if (tsKeep == 0) {
	//The thresholding, then how touching objects are split - THE SPLITTING STEP
	TuneSegmentation();
	tsWord = SplitMethodWords();
	StepsPost(PSTEP_SPLIT, "done", tsWord);
	/* The pass segments with the settings as the config holds them, bare to
	 * four decimals, not as the screens left them in memory: a run resumed
	 * later reads the config, and both halves must be cut at one setting.
	 */
	ReadSettingsFile();
} else {
	tsOk = false;
	if (!isNaN(CellMaskChannel)) {
		if (CellMaskChannel >= 1 && CellMaskChannel <= ChannelsDetected) {
			if (ChannelUsed[CellMaskChannel - 1] == 1) tsOk = true;
		}
	}
	if (!tsOk) exit("This run was started with a thresholding channel that is no longer included\n"
		+ "in Setup, so its remaining images cannot be segmented like its first ones.\n \n"
		+ "Run Image processing again and choose Overwrite results.");
	ThresholdPathGuard();
	//A split of the union never reaches each frame's mask (THE SPLITTING STEP)
	if (MaskMode == MASK_PERFRAME) {
		if (SplitMethod != SPLIT_HAND) exit("This run splits touching objects, which does not work with a mask per frame.\n \n"
			+ "Run Image processing again, choose Overwrite results, and split By hand\n"
			+ "or choose one mask for the whole series.");
	}
	//Cellpose borders: Cellpose made ready on the kept keys, its size decision kept
	if (SplitMethod == SPLIT_CPBORDERS) CpBordersReady(1);
}

RecordRunStart();
//Open files and write the measurement image and the cell mask
FileOpener();
fpWord = d2s(ImagesProcessed, 0) + " processed";
if (ImagesSkipped > 0) fpWord = fpWord + ", " + d2s(ImagesSkipped, 0) + " skipped";
StepsPost(PSTEP_PASS, "done", fpWord);

ConsolidateManifest();
setBatchMode(false);
ReportCompletion();
exit;


/////////////////////////// file opener /////////////////////////////
function FileOpener() {
	/* Batch mode is re-asserted here and again per image, and both are
	 * defensive rather than necessary.
	 *
	 * The top of the file sets batch mode once; the thresholding leaves it to
	 * show the preview's picture and TuneThresholding re-enters it before the
	 * segmentation method. That is a property of the current call order, not a
	 * guarantee, and nothing asserts it.
	 *
	 * What it would cost to lose it is the reason for the belt and braces. Every
	 * image would be drawn, a dozen operations at a time, on a pass that opens
	 * hundreds - and worse, every filter and Save act on whichever window is
	 * current, which outside batch mode is whatever the platform brought to the
	 * front.
	 *
	 * setBatchMode(true) when already true is harmless [TESTED], so the
	 * per-image call costs nothing. It is deliberately silent rather than an
	 * assertion: the correct action is unambiguous, and an exit here would
	 * abandon a long unattended run over something it can simply fix.
	 */
	setBatchMode(true);
	fopStepShown = 0;
	for (imgIndex = 0; imgIndex < RelPaths.length; imgIndex++) {
		/* The progress line, and the only thing this macro puts in the log.
		 *
		 * imgIndex IS the count of entries already disposed of - each pass of
		 * this loop disposes of exactly one, whichever way it leaves - so no
		 * separate counter is needed and none of the `continue`s below can
		 * leave the percentage short. Reported at the head of the body, so it
		 * never claims an image is finished before it is; the last entry is
		 * reported after the loop.
		 *
		 * entries already analysed count. On a resume the run would otherwise
		 * open at 40% and never reach 100 for work that is genuinely complete.
		 */
		fopStepShown = ReportProgressStep(imgIndex, RelPaths.length, fopStepShown, "Image processing", "processed");
		//The step list's row, the image now being worked on; a call() alone, no eval
		fopWord = d2s(imgIndex + 1, 0) + " of " + d2s(RelPaths.length, 0);
		StepsPost(PSTEP_PASS, "running", fopWord);
		if (Analyzed[imgIndex] == 1) continue;

		//Re-asserted per image - see the note at the top of this function. Free
		//when already true, and it means a single stray exit from batch mode
		//costs one image rather than the rest of the run.
		setBatchMode(true);

		RelPath = RelPaths[imgIndex];

		/* Opened, checked and corrected as everything else in this macro opens a
		 * run's image (OpenField): the thresholding and segmentation
		 * screens see this same picture. An image it cannot use leaves the run,
		 * recorded to disk, not to the Log: this is an image leaving the run - the
		 * one class of event where a note that disappears with the Log window is
		 * worst, because the only other evidence is a count that does not say
		 * which image.
		 */
		ofSkip = OpenField(RelPath);
		if (ofSkip != "") {
			//Too large: counted for the end-of-run window, which says what to do
			if (FieldNeedLast > 0) {
				MemorySkipped++;
				if (FieldNeedLast > MemorySkippedNeed) MemorySkippedNeed = FieldNeedLast;
			}
			skipName = CsvSafe(ImageName);
			skipWhy = CsvSafe(ofSkip);
			skipRow = skipName + ",Image processing," + skipWhy;
			AppendDocRow("Skipped images - processing.csv", skipRow);
			close("*");
			ImagesSkipped++;
			continue;
		}
		selectImage("Original Image");

/////////////////////////// function order of operations /////////////////////////////
		CellAreaProcessingSeries();

		/* Touching objects split by the method chosen (THE SPLITTING STEP), on
		 * the mask before its size gate, so a piece under the cutoff is merged
		 * into its neighbour rather than dropped. By hand splits nothing here;
		 * it has only the no-nucleus cleanup, when that is chosen.
		 */
		spWhy = "";
		SplitCountsClear();
		if (SplitMethod != SPLIT_HAND) {
			spWhy = SplitInPass();
		} else {
			spHandNuc = SpNoNucOn();
			if (spHandNuc) spWhy = SplitHandCleanup();
		}
		if (spWhy != "") {
			skipName = CsvSafe(ImageName);
			skipWhy = CsvSafe(spWhy);
			skipRow = skipName + ",Image processing," + skipWhy;
			AppendDocRow("Skipped images - processing.csv", skipRow);
			close("*");
			ImagesSkipped++;
			continue;
		}

		/* The cutoff in pixels, from CellSizeUm2 and the calibration the mask
		 * carries from its source. The config carries microns only, and the
		 * calibration check above has already skipped any image without one.
		 */
		selectImage("CellArea");
		getPixelSize(szUnit, szPw, szPh);
		szPxArea = szPw * szPh;
		if (szPxArea <= 0) szPxArea = 1;
		CellSize = round(CellSizeUm2 / szPxArea);
		if (CellSize < 1) CellSize = 1;
		CellSizeGate(CellSize);
		Save();
		SpEdgeRowsFlush();
		CellposeNoneFlush();
		SplitCountsFlush(imgIndex);
		ImagesProcessed++;

		/* The ROI Manager is deliberately not closed here.
		 *
		 * Without the window, the next program that populates the manager inside
		 * batch mode loses that population when it leaves batch mode [TESTED,
		 * rulebook, ROI Manager]. It was closed here for tidiness only, and nothing
		 * needs it. A close on the last line of this macro would take the window
		 * away from Cell separation, which populates it that way.
		 */
		close("*");   //defensive: nothing should be left, but a leftover
		              //"CellArea" would be found by the next image's selectImage

		//Recorded only after Save() returns. A crash before this point re-serves
		//the image on the next run.
		File.append(imgIndex + "," + RelPath, ProgressPath);
		Analyzed[imgIndex] = 1;
	}
	//The last entry, reported once the loop has disposed of it. Without this
	//a finished run stops at the second-to-last step.
	fopStepShown = ReportProgressStep(RelPaths.length, RelPaths.length, fopStepShown, "Image processing", "processed");
}

/* Everything the processing loop needs about one manifest entry, derived from
 * the entry itself. The manifest stores each path relative to the experiment
 * root including its source subfolder, so an entry records exactly which file
 * was read. Nothing is re-resolved mid-run: a folder appearing or vanishing
 * between the manifest being built and the run finishing cannot silently change
 * what gets processed.
 */
function ResolveManifestEntry(rel) {
	firstSlash = indexOf(rel, "/");
	ConditionFolder = substring(rel, 0, firstSlash + 1);
	ProcessingPath = FilePath + ConditionFolder;
	TempFolder = ProcessingPath + "Temp/";
	//Paths only - Save() creates these on the first image that reaches disk
	ImagesFolder = TempFolder + "Images/";
	OutlinesFolder = TempFolder + "Outlines/";
	FrameOutlinesFolder = TempFolder + "Frame outlines/";

	lastSlash = lastIndexOf(rel, "/") + 1;
	ImageName = substring(rel, lastSlash);
	path = FilePath + rel;

	/* Anything beneath a condition's Temp folder was written by this pipeline,
	 * so open() handles it and the extension is always .tif. A condition folder
	 * named "Temp" does not false-positive: its entries start "Temp/", not
	 * "/Temp/".
	 */
	SourceIsPipeline = false;
	if (indexOf(rel, "/Temp/") >= 0) SourceIsPipeline = true;
	SourceType = FileType;
	if (SourceIsPipeline) SourceType = ".tif";
}

/* ONE OPEN FOR A RUN'S IMAGE: the
 * manifest entry rel, one of the images Setup prepared - already flat-field
 * corrected, aligned and cropped (its prepared images step) - opened as
 * "Original Image", hidden, its channels labelled and checked, and its
 * calibration checked. The processing loop and the thresholding and
 * segmentation screens all open through it, so what is tuned and previewed is
 * what is segmented and saved. Returns "" with the image current, or the
 * reason the pass skips it, with it closed.
 *
 * Leaves ResolveManifestEntry's globals set for rel.
 */
function OpenField(rel) {
	ResolveManifestEntry(rel);
	/* TOO LARGE TO WORK ON IN WHAT THIS IMAGEJ CAN USE (the memory and disk
	 * checks): opened, it would end the run on that line with no word of why.
	 * Judged from the TIFF's header before anything opens it, so the pass, the
	 * thresholding and Cellpose each skip it as they skip a field with a
	 * channel absent. No comma in the reason: CsvSafe makes one "_"
	 */
	FieldNeedLast = 0;
	if (SourceIsPipeline) {
		ofNeed = FieldNeedBytes(path);
		if (ofNeed > 0) {
			ofFits = MemoryFits(ofNeed);
			if (ofFits == 0) {
				FieldNeedLast = ofNeed;
				ofWhy = "Too large for the memory ImageJ can use: it needs about " + BytesWords(ofNeed) + " and ImageJ can use " + BytesWords(MemoryHave);
				return ofWhy;
			}
		}
	}

	//OpenSource takes the Windowless Importer, which reads neither its option
	//string past open= nor the saved preferences [rulebook, Opening], so the layout
	//is its own and the view= it names does nothing.
	OpenSource(path, SourceIsPipeline);

	/* Channel detection checkpoint. Logged rather than raised as a dialog:
	 * this stage is a batch process, and a modal per bad image stops an
	 * unattended run exactly the way the windowed Bio-Formats importer did.
	 * Setup's dataset consistency check reports channel mismatches before
	 * this program runs.
	 */
	Stack.getDimensions(ofW, ofH, ofC, ofZ, ofT);
	rename("Original Image");

	/* AN ASSERTION: Setup's z step flattens every z stack before it prepares
	 * the images, so a stack here is one its detection missed (a TIFF it took
	 * for flat) - refused, never measured on one arbitrary plane. This macro
	 * is not blinded - a sorted manifest, no operator judgement - so the
	 * filename is the useful identifier here.
	 *
	 * ⚠ THE Z AXIS ONLY. A TIME AXIS IS LEGITIMATE HERE: Setup joins series,
	 * this stage masks them frame by frame in CellAreaProcessingSeries, and
	 * Cell separation crops them.
	 */
	zAdvice = "Then start this program over instead of resuming. Setup prepares\nthe image again.";
	if (ofZ > 1) RejectZStack(ImageName, zAdvice);

	/* Channel identity. See the shared block. EnsureChannelLabels stamps only
	 * when the image carries no labels at all - a raw import, where slice c IS
	 * channel c. An image that already carries them was written by a stage that
	 * knew the mapping, and is left alone.
	 */
	EnsureChannelLabels(ChannelsDetected);

	/* Channel presence, checked by label rather than by counting: what this
	 * macro needs is that the specific channels it is about to address exist.
	 * The cell channel is resolved through ActualChannel, and every included
	 * channel must be in the image this stage saves, where the measurement
	 * routines read it.
	 */
	ofAbsent = "";
	if (channelPosition[CellMaskChannel - 1] < 1) ofAbsent = ofAbsent + " Cell(Ch" + CellMaskChannel + ")";
	for (ofM = 0; ofM < ChannelsDetected; ofM++) {
		if (ChannelUsed[ofM] != 1) continue;
		if (channelPosition[ofM] < 1) ofAbsent = ofAbsent + " Included(Ch" + (ofM + 1) + ")";
	}
	if (ofAbsent != "") {
		OpenFieldClose();
		return "Channels absent:" + ofAbsent;
	}

	/* Calibration is not optional, and this is the last place it can be
	 * caught. The cell mask's block and closing radius are microns converted
	 * per image; on an uncalibrated image ImageJ reports one pixel per pixel,
	 * so a 10 um block silently becomes 10 pixels - roughly a hundredth of
	 * the intended scale - and the mask that comes out is wrong without being
	 * empty. TIFFs written by a route other than the conversion may not carry
	 * one.
	 */
	getPixelSize(ofUnit, ofPw, ofPh);
	//"pixels", plural, is what an uncalibrated image reports [TESTED, rulebook]
	ofCal = true;
	if (ofUnit == "pixel") ofCal = false;
	if (ofUnit == "pixels") ofCal = false;
	if (ofUnit == "") ofCal = false;
	if (ofPw <= 0) ofCal = false;
	if (!ofCal) {
		OpenFieldClose();
		return "No spatial calibration";
	}
	//Where it sits on the camera, for every cell Cell separation cuts from it
	ofStamped = PreparedFieldStamp(rel);
	return "";
}

/* Closes the image OpenField was opening, and only that: the thresholding
 * screens open fields while their own hidden images are up.
 */
function OpenFieldClose() {
	if (isOpen("Original Image")) {
		selectImage("Original Image");
		close();
	}
}

/* THE MEMORY THE PASS NEEDS FOR ONE FIELD, in bytes, from its TIFF's header
 * (TiffDims), -1 when it does not read: the field's pixels times
 * IP_NEED_FIELD, its plane's 32-bit working copies times IP_NEED_PLANE, and,
 * masking a series frame by frame (MASK_PERFRAME), its frames' masks times
 * IP_NEED_FRAMES, each counted as the heap holds its arrays: the field's at
 * its plane (HeapScale), a 32-bit plane and a mask each its own array
 * (HeapArrayBytes). Then NEED_REGIONS of G1's regions (HeapRegionBytes). A
 * bound worked out from the dimensions.
 */
function FieldNeedBytes(fnPath) {
	fnDims = TiffDims(fnPath);
	if (fnDims == "") return -1;
	fnP = split(fnDims, "|");
	if (fnP.length < 6) return -1;
	fnPlane = parseFloat(fnP[0]) * parseFloat(fnP[1]);
	fnT = parseFloat(fnP[4]);
	fnBytes = fnPlane * parseFloat(fnP[2]) * parseFloat(fnP[3]) * fnT * parseFloat(fnP[5]);
	if (isNaN(fnBytes)) return -1;
	fnOut = IP_NEED_FIELD * fnBytes * HeapScale(TiffPlaneBytes(fnPath)) + IP_NEED_PLANE * HeapArrayBytes(4 * fnPlane) + NEED_REGIONS * HeapRegionBytes();
	if (fnT > 1) {
		if (MaskMode == MASK_PERFRAME) fnOut = fnOut + IP_NEED_FRAMES * fnPlane * fnT * HeapScale(fnPlane);
	}
	return fnOut;
}

/////////////////////////// manifest and resume /////////////////////////////
// Decide between a fresh run and a resumed one. Written as a function so each
// branch can return rather than falling through into the one below it. In a
// repeat no question is asked: each is answered from it (RepeatRunAnswer).
function PrepareRun() {
	/* A SWITCH OF BRANCH STARTS OVER, here and no sooner (SettleBranch): the
	 * other branch's counts go, then its manifest and progress, and this
	 * branch's manifest - its Branch= stamp the experiment's branch from now
	 * on - is built. No question: the switch was asked already, or there was
	 * nothing on disk to lose.
	 */
	if (BranchSwitched == 1) {
		RecordStageCount("ProcessedOutputs", 0);
		DeleteStageCount("ProcessedOutputs");
		BranchSwitched = 0;
		StartNewRun();
		return;
	}
	/* A progress file with no manifest belongs to a manifest that is gone, most
	 * often deleted by hand to start again. Left, the new run appended to it,
	 * and its next resume read the old lines against the new manifest's
	 * indices and paths, marking images done that this run never processed.
	 */
	if (!File.exists(ManifestPath)) {
		if (File.exists(ProgressPath)) ok = File.delete(ProgressPath);
		BuildManifest();
		return;
	}

	ReadManifest();
	ReadProgress();

	/* DONE MEANS ON DISK, AND RESUMABLE MEANS THE SOURCE IS STILL THERE.
	 *
	 * Temp/ goes when segmentation finishes. That takes this stage's outputs, so
	 * a finished run re-opened afterwards read as "already complete" with an
	 * empty Temp/Images/. It takes this manifest's SOURCES too - the images
	 * Setup prepared, in Temp/Prepared images/ - and Resume then opened files
	 * that no longer exist (PreparedGate refuses that first).
	 *
	 * An entry whose outputs are gone goes back in the queue. An entry still to
	 * do whose source is gone makes the manifest unrunnable as it stands: with
	 * nothing of its own left on disk it is replaced by one resolved from what
	 * is there now, and otherwise Resume is not offered.
	 */
	ipLost = 0;
	for (q = 0; q < RelPaths.length; q++) {
		if (Analyzed[q] != 1) continue;
		ipHere = ProcessedOutputOnDisk(RelPaths[q]);
		if (!ipHere) {
			Analyzed[q] = 0;
			ipLost++;
		}
	}

	//Counted rather than summed: a truncated manifest row parses to NaN, and
	//NaN propagates through += to make the whole total NaN.
	completed = 0;
	for (q = 0; q < RelPaths.length; q++) {
		if (Analyzed[q] == 1) completed++;
	}

	ipGone = 0;
	for (q = 0; q < RelPaths.length; q++) {
		if (Analyzed[q] == 1) continue;
		ipSrc = FilePath + RelPaths[q];
		if (!File.exists(ipSrc)) ipGone++;
	}
	if (ipGone > 0) {
		if (completed == 0) {
			StartNewRun();
			return;
		}
		//In a repeat, answered from it, Resume not being offered (RepeatRunAnswer)
		ipAnswer = RepeatRunAnswer(false);
		if (ipAnswer == "stop") RepeatStop("Image processing");
		if (ipAnswer == "overwrite") {
			StartNewRun();
			return;
		}
		//Bound once, and used in the list, the default and the test
		ipExit = "Exit";
		ipOver = "Overwrite results";
		Dialog.create("Resume image processing");
		Dialog.addMessage(d2s(completed, 0) + " of " + d2s(RelPaths.length, 0) + " images processed. " + d2s(ipGone, 0) + " of the rest are no longer on disk.");
		Dialog.addChoice("Action", newArray(ipExit, ipOver), ipExit);
		Dialog.show();
		ipChoice = Dialog.getChoice();
		if (ipChoice == ipExit) exit;
		StartNewRun();
		return;
	}

	/* BUILT FROM THE CURRENT INPUT. Setup can prepare the images again after
	 * this manifest was built - under the same names, in the same folder - and a
	 * manifest built against other prepared images counts every entry
	 * (ManifestSourcesStale). Unchecked, Resume would process the rest of a
	 * dataset from images prepared another way, a finished run's Exit would keep
	 * outputs made from the old ones, and a manifest with nothing processed
	 * would be reused without a word.
	 *
	 * Rebuilt silently when nothing is processed. Otherwise Resume is not
	 * offered, since one dataset is never processed from two preparations.
	 */
	ipStale = ManifestSourcesStale();
	if (ipStale > 0) {
		if (completed == 0) {
			StartNewRun();
			return;
		}
		//In a repeat, answered from it, Resume not being offered (RepeatRunAnswer)
		ipAnswer = RepeatRunAnswer(false);
		if (ipAnswer == "stop") RepeatStop("Image processing");
		if (ipAnswer == "overwrite") {
			StartNewRun();
			return;
		}
		//Bound once, and used in the list, the default and the test
		ipExit = "Exit";
		ipOver = "Overwrite results";
		Dialog.create("Image processing input changed");
		Dialog.addMessage("Setup has prepared the images again since these were processed.\n" + d2s(ipStale, 0) + " of " + d2s(RelPaths.length, 0) + " images would now be read differently.");
		Dialog.addChoice("Action", newArray(ipExit, ipOver), ipExit);
		Dialog.show();
		ipChoice = Dialog.getChoice();
		if (ipChoice == ipExit) exit;
		StartNewRun();
		return;
	}

	//Nothing processed yet, so "resume" and "start over" are the same action and
	//there is no decision to put in front of the operator
	if (completed == 0) return;

	if (completed >= RelPaths.length) {
		/* In a repeat, answered from it (RepeatRunAnswer): a resume finds its
		 * run done, and ends as Exit does
		 */
		ipAnswer = RepeatRunAnswer(true);
		if (ipAnswer == "stop") RepeatStop("Image processing");
		ipChoice = "Exit";
		if (ipAnswer == "overwrite") ipChoice = "Overwrite results";
		if (ipAnswer == "") {
			Dialog.create("Image processing already complete");
			Dialog.addMessage("All " + RelPaths.length + " images on the image list have been processed.");
			Dialog.addChoice("Action", newArray("Exit", "Overwrite results"), "Exit");
			Dialog.show();
			ipChoice = Dialog.getChoice();
		}
		if (startsWith(ipChoice, "Exit")) {
			ConsolidateManifest();
			setBatchMode(false);
			/* Looking is not running. The count and the trail entry are written
			 * only when this manifest's run never wrote them, a run stopped between
			 * its last image and its end. Written again on every look, the count
			 * cleared every later stage's (RecordStageCount), and the new trail
			 * entry - split and edge counts 0, since nothing was split - became the
			 * Segmentation record and ended macro 3's offer to finish an
			 * interrupted run.
			 */
			ReportRecorded = TrailWrittenSinceManifest();
			if (ReportRecorded == 0) ReportRecorded = TrailFromStart();
			ReportCompletion();
			exit;
		}
		StartNewRun();
		return;
	}

	//In a repeat, answered from it (RepeatRunAnswer)
	ipAnswer = RepeatRunAnswer(true);
	if (ipAnswer == "stop") RepeatStop("Image processing");
	if (ipAnswer == "resume") return;
	if (ipAnswer == "overwrite") {
		StartNewRun();
		return;
	}
	Dialog.create("Resume image processing");
	Dialog.addMessage(completed + " of " + RelPaths.length + " images processed");
	Dialog.addChoice("Action", newArray("Resume", "Overwrite results"), "Resume");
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
 * macros (the Hand-drawn one's PrepareRun and SettleBranch are this one's),
 * Cell separation, Quality check and Draw ROIs.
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

function StartNewRun() {
	ResetManifest();
	BuildManifest();
	ClearPriorOutputs();
	/* The three calls above delete the previous run's manifest, progress file
	 * and outputs, and the first operator dialog of the new run opens straight
	 * behind them - so whatever they left in the Log sits on top of it. Nothing
	 * worth keeping has been written at this point: this is the start of a run.
	 * 3.5 Optional quality check has closed the Log here for the same reason
	 * for some time; the other three copies simply had not been brought into
	 * line with it.
	 */
	close("Log");
}

/* True when this run has nothing processed on disk, so it starts fresh and its
 * first question can come before PrepareRun (the automated macro's
 * thresholding channel, the manual one's Outlines drawn around). PrepareRun's own test,
 * without its dialogs: an entry is done only while it is marked done AND its
 * outputs are on disk, and with none done PrepareRun asks nothing - it
 * continues, rebuilds or starts over, silently. No manifest is a fresh run.
 *
 * Reads the manifest into RelPaths and Analyzed; PrepareRun reads it again.
 *
 * BYTE-IDENTICAL in both Image processing macros. Change one, change both.
 */
function NothingProcessedYet() {
	//A switch of branch starts over (PrepareRun)
	if (BranchSwitched == 1) return true;
	if (!File.exists(ManifestPath)) return true;
	ReadManifest();
	ReadProgress();
	for (npy = 0; npy < RelPaths.length; npy++) {
		if (Analyzed[npy] != 1) continue;
		npyHere = ProcessedOutputOnDisk(RelPaths[npy]);
		if (npyHere) return false;
	}
	return true;
}

/* How many manifest entries Setup has prepared again since the manifest was
 * built, or the other branch built it: every one when its Prepared= stamp is
 * not the ledger's now, or its Branch= stamp is not this branch, none
 * otherwise. Setup writes a new stamp whenever it writes or removes a
 * prepared image, and keeps it when it changed nothing.
 */
function ManifestSourcesStale() {
	msHad = PreparedStampOf(MetaLine);
	msNow = PreparedStamp();
	if (msHad != msNow) return RelPaths.length;
	//Built by the other branch: both write Image processing manifest.csv
	if (indexOf(MetaLine, ",Branch=" + ROISelectionType + ",") < 0) return RelPaths.length;
	return 0;
}

/* Both files Save writes for one entry - the measurement image and its cell
 * mask - under the name Save gives them. ResolveManifestEntry sets the same
 * globals the file loop sets, and the loop re-resolves every entry it opens.
 */
function ProcessedOutputOnDisk(rel) {
	ResolveManifestEntry(rel);
	podBase = SavedBaseName(path, SourceType);
	podName = podBase + ".tif";
	if (!File.exists(ImagesFolder + podName)) return false;
	if (!File.exists(OutlinesFolder + podName)) return false;
	return true;
}

/* Collection pass: every image Setup prepared, each condition's Temp/Prepared
 * images/, recorded by its path relative to the experiment root. Nothing is
 * excluded here: Setup left out what it excluded, and wrote nothing for it.
 * Sorted, not shuffled: this stage is fully automated, so there is no operator
 * judgement to blind, and a deterministic order keeps the per-image log
 * readable.
 */
function BuildManifest() {
	//A new manifest is a new run, so the previous run's skips stop describing
	//it. This is the only point at which that is true - a resume must keep them.
	StartDocCsv("Skipped images - processing.csv", "Filename,Stage,Reason");
	//The cells at the image edge are this run's too; written once a split meets one
	DeleteIfExists(DocFile(SP_EDGE_CSV));
	//So are the images Cellpose found no cell in
	DeleteIfExists(DocFile(CELLPOSE_NONE_CSV));
	//And the splitting's counts, whose rows are this list's places
	DeleteIfExists(DocFile(SPLIT_COUNTS_CSV));
	folders = CleanFileList(FilePath);
	rel = newArray(0);
	SourceType = ".tif";
	SourceIsPipeline = true;
	for (f = 0; f < folders.length; f++) {
		if (!endsWith(folders[f], "/")) continue;
		//Assigned first as house style; a call inside an if() is legal [TESTED]
		resSkip = IsReservedFolder(folders[f]);
		if (resSkip) continue;
		SourceFolder = FilePath + folders[f] + "Temp/Prepared images/";
		bmKept = 0;
		if (File.isDirectory(SourceFolder)) {
			files = CleanFileList(SourceFolder);
			for (g = 0; g < files.length; g++) {
				if (!endsWith(toLowerCase(files[g]), ".tif")) continue;
				rel = Array.concat(rel, substring(SourceFolder, lengthOf(FilePath)) + files[g]);
				bmKept++;
			}
		}

		/* ⚠ a condition that contributes nothing is named, here and on disk.
		 *
		 * A condition can end up with no images several ways - every image
		 * excluded in Setup, a folder with nothing Setup could convert - and the
		 * symptom is identical in all of them and identical to nothing being
		 * wrong: the total looks reasonable, the condition simply is not in it,
		 * and it surfaces two stages later as an empty Individual Selections
		 * folder. Named in the completion dialog and the skip record instead.
		 */
		if (bmKept == 0) {
			bmName = folders[f];
			if (endsWith(bmName, "/")) bmName = substring(bmName, 0, lengthOf(bmName) - 1);
			EmptyConditionCount++;
			if (EmptyConditions != "") EmptyConditions = EmptyConditions + ", ";
			EmptyConditions = EmptyConditions + bmName;
			//Assigned first: CsvSafe returns a string, which may not lead a
			//concatenation
			bmSafe = CsvSafe(bmName);
			bmRow = bmSafe + ",Image list,No images prepared by Setup - every image left out, or none to convert";
			AppendDocRow("Skipped images - processing.csv", bmRow);
		}
	}

	if (rel.length == 0) {
		waitForUser("No images found", "Setup prepared no image to process. Check the file type and the\ndirectory structure, and whether Setup left every image out.");
		exit;
	}

	Array.sort(rel);
	RelPaths = rel;
	Analyzed = newArray(rel.length);

	//Colors last: see RunColorsText and SettleChannelColors
	//Assigned first: a string-returning call may not lead an operator
	bmStamp = PreparedStamp();
	MetaLine = "Total=" + rel.length + ",Created=" + TimeStamp() + ",Prepared=" + bmStamp + ",Branch=" + ROISelectionType + ",Colors=" + RunColorsText();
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

// Progress lines carry the path as well as the index. A line whose path does not
// match the manifest row is a truncated write from a crash and is ignored.
function ReadProgress() {
	if (!File.exists(ProgressPath)) return;
	plines = split(File.openAsString(ProgressPath), "\n\r");
	for (p = 0; p < plines.length; p++) {
		c = indexOf(plines[p], ",");
		if (c < 0) continue;
		idx = parseInt(substring(plines[p], 0, c));
		if (isNaN(idx)) continue;
		if (idx < 0 || idx >= RelPaths.length) continue;
		if (substring(plines[p], c + 1) != RelPaths[idx]) continue;
		Analyzed[idx] = 1;
	}
}

// Merges the progress file into the manifest and removes the sidecar.
function ConsolidateManifest() {
	out = MetaLine + "\n";
	out = out + "Index,RelativePath,Analyzed\n";
	for (g = 0; g < RelPaths.length; g++) {
		out = out + g + "," + RelPaths[g] + "," + Analyzed[g] + "\n";
	}
	WaitUntilWritable(ManifestPath);
	File.saveString(out, ManifestPath);
	if (File.exists(ProgressPath)) ok = File.delete(ProgressPath);
}

/* Outputs from a discarded run are removed rather than left to be overwritten.
 * A re-run on images Setup prepared again - another exclusion, another series
 * plan - can produce a different set of names, and the leftovers would be
 * picked up by macro 3 as if this run had produced them.
 */
function ClearPriorOutputs() {
	folders = CleanFileList(FilePath);
	for (f = 0; f < folders.length; f++) {
		if (!endsWith(folders[f], "/")) continue;
		resSkip = IsReservedFolder(folders[f]);
		if (resSkip) continue;
		ClearTifs(FilePath + folders[f] + "Temp/Images/");
		ClearTifs(FilePath + folders[f] + "Temp/Outlines/");
		/* The per-frame masks too. Cell separation reads a file's presence here
		 * as "this series was masked frame by frame", so a run masked that way
		 * and then started over with one mask left its frames to be cut and
		 * saved with the new cells, made at the old settings.
		 */
		ClearTifs(FilePath + folders[f] + "Temp/Frame outlines/");
	}
}

function ClearTifs(p) {
	if (!File.isDirectory(p)) return;
	fl = CleanFileList(p);
	for (i2 = 0; i2 < fl.length; i2++) {
		if (endsWith(toLowerCase(fl[i2]), ".tif")) ok = File.delete(p + fl[i2]);
	}
}

/* THE SETTINGS AS THE PASS STARTS: a trail entry of its own, "Image processing
 * started", holding everything but the result. A pass stopped part way and gone
 * on from has no other, and the Segmentation record would give an earlier run's
 * settings, or none. A pass that finishes writes its full entry after it,
 * which is newer, so the record takes that one. Its file name is not a
 * finished pass's, which Repeat analysis looks for.
 */
function RecordRunStart() {
	TrailStarting = 1;
	WriteProcessingTrail();
	TrailStarting = 0;
}

//The record's Result line: what the splitting did and how many images were left out (SplitCountsTotal first)
function ProcessingResultWords() {
	prwOut = SplitResultWords();
	//Said only beside counts: SplitResultWords gives "" when the method makes none
	if (prwOut != "") {
		if (SplitCountsMissing > 0) {
			prwMissing = RecordCount(SplitCountsMissing, "image missing from these counts", "images missing from these counts");
			prwOut = prwMissing + "; " + prwOut;
		}
	}
	prwSkipped = RelPaths.length - ProcessedOutputs;
	if (prwSkipped > 0) {
		//Assigned first: a string-returning call may not lead a binary operator
		prwSkipWords = RecordCount(prwSkipped, "image", "images");
		prwSkipWords = prwSkipWords + " skipped";
		if (prwOut != "") prwSkipWords = prwSkipWords + "; ";
		prwOut = prwSkipWords + prwOut;
	}
	prwOut = AndList(prwOut);
	return prwOut;
}

/* THE STAGE THAT APPLIES THE SEGMENTATION IS THE STAGE THAT RECORDS IT.
 *
 * Every number below lives in the config, and acts here, on real images, so
 * this is where the document says so. Thresholding settings saved and left
 * (the preview's Save and exit) are not recorded, because nothing was done
 * with them.
 *
 * All applied values are written, including ones left at their defaults. There is
 * no version stamp in this pipeline, so "default" has no fixed meaning a year
 * from now and a reader cannot reconstruct a value from a diff against an unknown
 * baseline.
 *
 * IN THE OPERATOR'S WORDS AND ORDER. First what the images went through
 * before this program read them (Setup's prepared images record), then this
 * program's screens in the order it asks them: the thresholding channel, the
 * timecourse masking on a run that holds a time series, the thresholding
 * values under the title of the screen that sets them and in its order, each
 * number followed by the unit its field shows, then the splitting step. Last,
 * one Result line: the images skipped and what the splitting did.
 *
 * The field background is not written: Cell separation records it on the cells.
 */
function WriteProcessingTrail() {
	b = PreparedRecordLines();
	b = b + "  Thresholding channel: Channel " + d2s(CellMaskChannel, 0) + "\n";
	//Asked only when the run holds a time series - see AskMaskMode
	if (SeriesInRun > 0) b = b + "  Timecourse masking: " + MaskMode + "\n";
	wptPath = ThresholdPathName();
	if (CellposeBranch == 1) {
		wptPath = "cellpose";
		wptCp = CellposeRecordLines();
		b = b + wptCp;
	}
	if (wptPath == "nucleus") {
		wptNuc = NucleusRecordLines();
		b = b + wptNuc;
	}
	if (wptPath == "cytoplasmic") {
		wptCyto = CellChainRecordLines();
		b = b + wptCyto;
	}
	//Assigned first: a string-returning call may not lead a binary operator
	wptSplit = SplitRecordLines();
	b = b + wptSplit;
	//Cellpose borders: Cellpose's own section after the split it drew the borders of
	if (SplitMethod == SPLIT_CPBORDERS) {
		wptCp = CellposeRecordLines();
		b = b + wptCp;
	}
	wptResult = "";
	if (TrailStarting == 0) wptResult = ProcessingResultWords();
	if (wptResult != "") b = b + "  Result: " + wptResult + "\n";
	/* The repeat settings (RecordStageSection): this program's keys exactly as
	 * it patches them into the config; the timecourse masking, which no config
	 * key holds, as IP.MaskMode, on a run that asked it (RepeatMaskMode reads
	 * it back); then what Setup decided that the images it opened were prepared
	 * under (SetupDecisionSettings), as the body opens with Setup's prepared
	 * images record.
	 */
	wptSet = ThresholdSettings();
	wptMore = SplitSettings();
	wptSet = wptSet + wptMore;
	//Cellpose borders' are in its splitting keys (SplitSettings)
	if (CellposeBranch == 1) {
		wptMore = CellposeSettings();
		wptSet = wptSet + wptMore;
	}
	if (SeriesInRun > 0) wptSet = wptSet + "IP.MaskMode=" + MaskMode + "\n";
	wptMore = SetupDecisionSettings();
	wptSet = wptSet + wptMore;
	wptName = "Image processing";
	if (TrailStarting == 1) wptName = "Image processing started";
	RecordStageSection(4, wptName, b, wptSet);
}

/* What Setup decided that the images this program opened were prepared under,
 * for its trail entry's repeat settings, each under its prefix so no key can
 * take a config key's name: the Image exclusion review's answer per row
 * (Records/Image exclusion answers.txt, "sat2=exclude", as Exclusion.sat2),
 * the flat-field choice (the first line of Manifests/Flat field choice.txt,
 * "1=1,2=0", as Flat.Channels), and the dark reference's record (Dark
 * reference/Dark reference.txt, every line, as Dark.). A file that is not
 * there adds nothing.
 */
function SetupDecisionSettings() {
	prsOut = "";
	prsPath = DocFile("Image exclusion answers.txt");
	if (File.exists(prsPath)) {
		prsText = File.openAsString(prsPath);
		prsLines = PrefixLines(prsText, "Exclusion.");
		prsOut = prsOut + prsLines;
	}
	prsPath = DocManifests + "Flat field choice.txt";
	if (File.exists(prsPath)) {
		prsText = File.openAsString(prsPath);
		//indexOf, not split: an empty choice is an empty first line
		prsEnd = indexOf(prsText, "\n");
		if (prsEnd < 0) prsEnd = lengthOf(prsText);
		prsFirst = substring(prsText, 0, prsEnd);
		prsFirst = replace(prsFirst, "\r", "");
		prsOut = prsOut + "Flat.Channels=" + prsFirst + "\n";
	}
	prsPath = DocPath + "Dark reference/Dark reference.txt";
	if (File.exists(prsPath)) {
		prsText = File.openAsString(prsPath);
		prsLines = PrefixLines(prsText, "Dark.");
		prsOut = prsOut + prsLines;
	}
	return prsOut;
}

/* The record's lines for the nucleus path's thresholding (NucleusPath), under
 * the Nucleus thresholding preview's fields in its order (NucPreviewSections),
 * at the values in force (NfContrast).
 */
function NucleusRecordLines() {
	nclLevel = NfContrast();
	b = "  Nucleus thresholding preview\n";
	b = b + "    Nucleus threshold: " + d2s(nclLevel, 2) + " over the local mean\n";
	if (SplitNucSplitUm > 0) b = b + "    Nucleus split: " + d2s(SplitNucSplitUm, 2) + " um\n";
	else b = b + "    Nucleus split: none\n";
	b = b + "    Size cutoff: " + d2s(CellSizeUm2, 1) + " um^2\n";
	nclShape = NfShapeRecordLines();
	b = b + nclShape;
	return b;
}

/* The finder's shape settings, in the preview's words and order
 * (NucPreviewSections). How its outline height is found is no setting
 * (NfOutlineMeasured), and the record writes no rule it applies unasked.
 */
function NfShapeRecordLines() {
	nsrOut = "    Blur: " + d2s(SplitNucBlurUm, 2) + " um\n";
	nsrOut = nsrOut + "    Opening: " + d2s(SplitNucOpen, 2) + " x the smallest nucleus's radius\n";
	nsrOut = nsrOut + "    Trim: " + d2s(SplitNucTrim, 2) + " x the smallest nucleus's radius\n";
	return nsrOut;
}

//The record's lines for the cell mask chain's thresholding (RenderCellMask),
//under the Local thresholding preview's fields
function CellChainRecordLines() {
	b = "  Local thresholding preview\n";
	b = b + "    Detail size: " + d2s(CellBlockUm, 2) + " um\n";
	b = b + "    Local intensity: " + d2s(CellOffset, 3) + "\n";
	b = b + "    Global intensity: top " + d2s(100 - CellGlobalPct, 2) + "% of the brightness range\n";
	b = b + "    Pixel bridging: " + d2s(CellCloseUm, 2) + " um\n";
	b = b + "    Min bridging brightness: " + d2s(CellHazeFrac, 3) + "\n";
	b = b + "    Size cutoff: " + d2s(CellSizeUm2, 1) + " um^2\n";
	b = b + "    Seed strength: " + d2s(CellSeedLevel, 3) + "\n";
	b = b + "    Smoothing: " + d2s(CellMedianPx, 0) + " px\n";
	b = b + "    Hole fill brightness: " + d2s(CellFillLevel, 3) + "\n";
	return b;
}

/* The closing trail entry of a pass that finished and was stopped before it
 * wrote one: its own started entry (RecordRunStart), which holds everything the
 * pass ran with, with the result added. Written from this program's globals it
 * would hold what this start knows, which has loaded no Cellpose and asked no
 * masking. 1 when it was written, 0 with no started entry of this image list's
 */
function TrailFromStart() {
	tfsAt = indexOf(MetaLine, "Created=");
	if (tfsAt < 0) return 0;
	tfsMade = substring(MetaLine, tfsAt + 8);
	tfsComma = indexOf(tfsMade, ",");
	if (tfsComma >= 0) tfsMade = substring(tfsMade, 0, tfsComma);
	tfsDigits = OnlyDigits(tfsMade);
	tfsMadeN = parseFloat(tfsDigits);
	if (isNaN(tfsMadeN)) return 0;
	tfsFiles = CleanFileList(DocTrail);
	tfsBest = 0;
	tfsText = "";
	for (tfs = 0; tfs < tfsFiles.length; tfs++) {
		if (!endsWith(tfsFiles[tfs], " trail.txt")) continue;
		tfsOne = File.openAsString(DocTrail + tfsFiles[tfs]);
		tfsStage = TrailField(tfsOne, "Stage");
		if (tfsStage != "Image processing started") continue;
		tfsWhen = TrailField(tfsOne, "When");
		tfsDigits = OnlyDigits(tfsWhen);
		tfsWhenN = parseFloat(tfsDigits);
		if (isNaN(tfsWhenN)) continue;
		if (tfsWhenN < tfsMadeN) continue;
		if (tfsWhenN <= tfsBest) continue;
		tfsBest = tfsWhenN;
		tfsText = replace(tfsOne, "\r", "");
	}
	if (tfsText == "") return 0;
	tfsBody = indexOf(tfsText, "\nBody\n");
	if (tfsBody < 0) return 0;
	tfsSet = "";
	tfsHead = indexOf(tfsText, "\nRepeat settings\n");
	if (tfsHead >= 0) {
		if (tfsHead < tfsBody) tfsSet = substring(tfsText, tfsHead + 17, tfsBody + 1);
	}
	tfsOut = substring(tfsText, tfsBody + 6);
	//File.openAsString ends the text with a line break of its own
	while (endsWith(tfsOut, "\n\n")) tfsOut = substring(tfsOut, 0, lengthOf(tfsOut) - 1);
	SplitCountsTotal();
	ProcessedOutputs = CountTifsUnder("Temp/Images/");
	tfsResult = ProcessingResultWords();
	if (tfsResult != "") tfsOut = tfsOut + "  Result: " + tfsResult + "\n";
	RecordStageCount("ProcessedOutputs", ProcessedOutputs);
	RecordStageSection(4, "Image processing", tfsOut, tfsSet);
	return 1;
}

/* 1 when this manifest's run already wrote its completion - the stage count,
 * and a trail entry of Image processing (ordinal 4) dated at or after the
 * manifest's Created= - and 0 otherwise. Read off the disk, as both macro 3s'
 * InterruptedFinishPending reads the same trail. A manifest without Created=
 * reads 0, and the completion is written as it always was.
 */
function TrailWrittenSinceManifest() {
	twsCount = ReadStageCount("ProcessedOutputs");
	if (twsCount < 0) return 0;
	twsAt = indexOf(MetaLine, "Created=");
	if (twsAt < 0) return 0;
	twsMade = substring(MetaLine, twsAt + 8);
	twsComma = indexOf(twsMade, ",");
	if (twsComma >= 0) twsMade = substring(twsMade, 0, twsComma);
	twsDigits = OnlyDigits(twsMade);
	twsMadeN = parseFloat(twsDigits);
	if (isNaN(twsMadeN)) return 0;
	twsFiles = CleanFileList(DocTrail);
	for (tws = 0; tws < twsFiles.length; tws++) {
		if (!endsWith(twsFiles[tws], " trail.txt")) continue;
		twsText = File.openAsString(DocTrail + twsFiles[tws]);
		twsOrd = TrailField(twsText, "Ordinal");
		if (twsOrd != "4") continue;
		twsStage = TrailField(twsText, "Stage");
		if (twsStage != "Image processing") continue;
		twsWhen = TrailField(twsText, "When");
		twsWhenDigits = OnlyDigits(twsWhen);
		twsWhenN = parseFloat(twsWhenDigits);
		if (isNaN(twsWhenN)) continue;
		if (twsWhenN >= twsMadeN) return 1;
	}
	return 0;
}

/* Completion reporting, shared by the normal end of the run and the "already
 * complete - Exit" branch. Both need the same numbers; without this the early
 * branch is the one path that reports none. What is written to disk is written
 * once per run: not again when the Exit branch found it there (ReportRecorded).
 */
function ReportCompletion() {
	ProcessedOutputs = CountTifsUnder("Temp/Images/");
	//The whole run's splitting, for the trail entry and the window's lines on the image edge
	SplitCountsTotal();
	if (ReportRecorded == 0) {
		RecordStageCount("ProcessedOutputs", ProcessedOutputs);
		WriteProcessingTrail();
	}

	/* One number when the three agree, which is the ordinary case.
	 *
	 * This showed the manifest total and a recount of Temp/Images beside the
	 * count for this run. On a run that finished cleanly those are the same
	 * number printed three times, and noise in a completion dialog is what
	 * teaches an operator to dismiss it without reading.
	 *
	 * the other two are still computed and still compared. They are derived
	 * different ways - one is what the manifest promised, the other a recount
	 * from disk - which is what makes a disagreement between them evidence
	 * rather than a counter contradicting itself. They appear when they
	 * disagree, which is when they have something to say: an image that went
	 * missing between being promised and being written would otherwise leave no
	 * trace in this dialog at all.
	 *
	 * ImagesProcessed is deliberately not part of the test. It counts this run,
	 * so on a resume it is legitimately smaller than both of the others.
	 */
	msg = "" + RecordCount(ImagesProcessed, "image", "images") + " processed this run\n"
		+ d2s(ProcessedOutputs, 0) + "/" + d2s(RelPaths.length, 0) + " images processed";
	/* THE LINES SEGMENTATION DOES NOT SAY ITSELF, built on their own:
	 * after an automatic method this run and Segmentation are one
	 * background process to the operator, so only these go on, below, into
	 * Segmentation's end-of-run window, which gives the image counts itself.
	 */
	rcLines = "";
	//Named in full: the Log holds the progress percentage and nothing else, so
	//the skipped images are on disk and nowhere on screen.
	if (ImagesSkipped > 0) rcLines = rcLines + "\n" + RecordCount(ImagesSkipped, "image", "images") + " skipped. See Diagnostics/Skipped images - processing.csv";
	//Too large to open: what to do, for the largest (the memory and disk checks)
	if (MemorySkipped > 0) {
		rcAdvice = MemoryAdvice(MemorySkippedNeed, "Image processing");
		rcLines = rcLines + "\n" + d2s(MemorySkipped, 0) + " of them too large for the memory ImageJ can use.\n" + rcAdvice;
	}
	/* The cells at the image edge this run excluded, and a warning when any sat
	 * close to the rule's cutoff: the rule is fixed, and this is how a set it
	 * judges narrowly says so.
	 */
	if (SplitEdgeExcluded > 0) {
		rcEdge = RecordCount(SplitEdgeExcluded, "object at the image edge was left out", "objects at the image edge were left out");
		rcLines = rcLines + "\n" + rcEdge + ". See Diagnostics/" + SP_EDGE_CSV;
	}
	//The images Cellpose found no cell in: how many, and what to do
	rcNone = CellposeNoneWords(ProcessedOutputs);
	rcLines = rcLines + rcNone;
	if (SplitEdgeNear > 0) {
		rcNear = " cells at the image edge were close to the cutoff for keeping them.\nThey are";
		if (SplitEdgeNear == 1) rcNear = " cell at the image edge was close to the cutoff for keeping it.\nIt is";
		rcLines = rcLines + "\n \nNote: " + d2s(SplitEdgeNear, 0) + rcNear + " marked Yes under Close to the cutoff in Diagnostics/" + SP_EDGE_CSV + ".";
	}
	/* Named, not counted. A number here would be one more figure to skim past;
	 * the condition name is what tells the operator whether the empty folder they
	 * find later was expected. Only populated on a fresh manifest, so a resume
	 * does not repeat it - the rows written at build time are the record.
	 */
	if (EmptyConditionCount > 0) rcLines = rcLines + "\n \nWARNING: " + RecordCount(EmptyConditionCount, "condition", "conditions") + " had no images and\nwill be missing from every later step:\n" + EmptyConditions;
	msg = msg + rcLines;
	/* Closed first, as Setup's: the end-of-run window says what the run did.
	 * Started from the menu, no window comes up: the manifest's straightOn sends
	 * this run straight on into Segmentation (End of run.js, STRAIGHT ON). After
	 * By hand Segmentation's start window shows this whole message; after an
	 * automatic method no start window is shown, so only rcLines go on, as the
	 * spec's carry, from their first line, and Segmentation's end-of-run window
	 * adds them to its own. Started any other way, this window comes up with
	 * the whole message, and carry is not read. In a repeat no window comes up
	 * either: the whole message and its notes (RepeatNotes, "" outside one) go
	 * to the main menu's closing report (End of run.js, A REPEAT).
	 */
	rcCarry = rcLines;
	if (startsWith(rcCarry, "\n \n")) rcCarry = substring(rcCarry, 3);
	if (startsWith(rcCarry, "\n")) rcCarry = substring(rcCarry, 1);
	rcMore = "";
	if (SplitMethod != SPLIT_HAND) rcMore = ", carry: " + EndOfRunQuote(rcCarry);
	StepsClose("Image processing complete");
	EndOfRun("Image processing complete", msg, RepeatNotes, rcMore);
	/* The Log is closed here for the same reason the setup macros close theirs:
	 * it now holds one line, "100% of images processed", and left open it is
	 * inherited by macro 3 in front of the operator, describing work that is
	 * already finished. Everything this pass recorded is in the documentation
	 * tree, so nothing is lost with it.
	 */
	close("Log");
}

/* A notice the run stops for until the operator reads it (waitForUser), or in
 * a repeat (RepeatValue), where no one is there to, its text as a note under
 * the end-of-run message instead (IpRepeatNote), as Setup's SetupNotice does.
 * Never a stop either way.
 */
function RunNotice(rnTitle, rnText) {
	rnRepeat = RepeatValue("source");
	if (rnRepeat == "") {
		waitForUser(rnTitle, rnText);
		return;
	}
	IpRepeatNote(rnText);
}

//A paragraph for the end-of-run window's notes, a gap before each
function IpRepeatNote(rnText) {
	if (RepeatNotes != "") RepeatNotes = RepeatNotes + "\n \n";
	RepeatNotes = RepeatNotes + rnText;
}


/////////////////////////// thresholding functions /////////////////////////////
/* The cell mask is a local threshold.
 *
 * A global threshold asks one question of the whole frame - "is this pixel
 * brighter than X" - and one X cannot serve a saturated perinuclear region and
 * the tip of a thin process at the same time. Set it high enough to exclude
 * background haze and the processes vanish; low enough to keep them and the haze
 * arrives. Testing put Triangle against every other global method ImageJ offers
 * and against four other families on real cells and the local threshold won;
 * Testing tuned it; testing confirmed the settings hold across ten fields.
 *
 * ONE CHAIN: the preview, Smart settings and the pass all render
 * through RenderCellMask's four stages (below, with the thresholding screens),
 * which call these helpers. There is one chain, not a hand
 * copy of all of it.
 *
 * enhance contrast is gone, not omitted by accident. It only ever moved the
 * display range, and the reason that mattered was that a 16-bit auto-threshold
 * with no-reset bins over the display range [TESTED]. This chain ends in
 * setThreshold on a 32-bit difference image, so the display range cannot reach
 * it - and resetMinAndMax before each conversion keeps it that way.
 */
/* The stages' helpers. Each acts on the chain's windows by name: "CellArea",
 * the mask being made, and "CellRaw", the thresholding channel it is made from.
 * See the guidelines, "The cell mask chain".
 */
/* Highest value strictly below smMax - the histogram top with the ceiling taken
 * off. Saturated pixels, and hot pixels at the detector limit, all sit on the
 * top value, so this is the brightest part of the frame that is not stacked
 * there. 8- and 16-bit read it from a value-indexed histogram. 32-bit has none,
 * so the pixels at smMax are set to NaN on a copy, and statistics skip NaN
 * [rulebook]. Returns smMax unchanged at any other depth, and when the frame holds
 * no other value. Leaves the same image active.
 */
function CellSubMax(smMax, smMin) {
	smDepth = bitDepth();
	if (smDepth == 32) {
		run("Select None");
		smID = getImageID();
		run("Duplicate...", "title=SubMaxScan");
		changeValues(smMax, smMax, NaN);
		getRawStatistics(smN, smMean, smLo, smHi);
		close("SubMaxScan");
		selectImage(smID);
		if (smN < 1) return smMax;
		return smHi;
	}
	if (smDepth != 8 && smDepth != 16) return smMax;
	smBins = 256;
	if (smDepth == 16) smBins = 65536;
	run("Select None");
	getHistogram(smVals, smCounts, smBins);
	for (smV = smMax - 1; smV >= smMin; smV--) {
		if (smCounts[smV] > 0) return smV;
	}
	return smMax;
}

/* Everything done to the intensity image before the local threshold sees it.
 *
 * ⚠ "CellRaw" is the raw channel. There is no rolling ball in prep - it was
 * measured as doing nothing here - so the appraisal image is raw pixels
 * auto-stretched. 32-bit before the square root or the result rounds.
 */
function CellPreprocess() {
	run("Select None");
	//Roughly equalises the noise, so Local intensity is roughly a count of
	//noise widths. The x2 sets the width at 1 only for a photon-counting
	//detector; the camera gain and the blur set the real scale (0.155 was 1.15
	//noise widths on the Axiocam). See the guidelines, "Noise
	//equalisation".
	resetMinAndMax();
	run("32-bit");
	run("Square Root");
	run("Multiply...", "value=2");
	run("Select None");
}

/* The half of the bridging that is judged by brightness: a bridged pixel is
 * added only if it is above Min bridging brightness.
 *     result = base OR (closing and aboveFloor)
 * The operator sees one step, Bridge pixels. It is two functions so Smart
 * settings can try every floor on one closing (RenderKeepHaze, RenderFinish).
 *
 * It can never remove a pixel the threshold found. ANDing the whole mask
 * truncates dim process segments and the size gate then deletes the fragments,
 * which is why it works on the closing's additions alone. It runs before the bounded fill, so filled holes
 * are never gated; the fill judges its holes against the field's
 * background instead (FillHolesUpTo).
 *
 * Reads "CellPrep" (preprocessed intensity) and "CellBase" (the pre-repair
 * snapshot), and closes both on every path - a hidden window left open here is
 * revealed by the exit and display at the end of the pass.
 */
function CellHazeGate() {
	if (!isOpen("CellBase")) return;
	if (!isOpen("CellPrep") || CellHazeFrac <= 0) {
		close("CellBase");
		if (isOpen("CellPrep")) close("CellPrep");
		selectImage("CellArea"); run("Select None"); return;
	}
	selectImage("CellPrep");
	run("Select None");
	getRawStatistics(hzN, hzMean, hzMin, hzMax);
	/* A uniform frame has no bright reference and therefore no meaningful floor.
	 * Doing nothing is right: a cut invented here would be applied to every pixel
	 * the repairs added, on a frame this function cannot judge.
	 */
	if (hzMax <= hzMin) {
		close("CellPrep"); close("CellBase");
		selectImage("CellArea"); run("Select None"); return;
	}
	/* ⚠ the range stops below the ceiling. Saturated pixels, and hot pixels at
	 * the detector limit, all sit on the top value, and anchored there one such
	 * pixel lifts the floor over the dim edges of the cells. hzTop is the highest
	 * value under it, Global intensity's rule; the threshold still runs to hzMax,
	 * so a clipped pixel is never under the floor.
	 */
	hzTop = CellSubMax(hzMax, hzMin);
	hzCut = hzMin + CellHazeFrac * (hzTop - hzMin);
	if (hzCut <= hzMin) hzCut = hzMin + (hzMax - hzMin) / 1000;
	if (hzCut > hzMax)  hzCut = hzMax;
	setThreshold(hzCut, hzMax);
	run("Convert to Mask");
	//Or the floor carries an inverting LUT into the and, and an inverted floor
	//keeps precisely the pixels it was meant to remove.
	run("Grays");
	/* The and gates the closing, and the OR puts the untouched base back
	 * underneath. The closing holds every base pixel, so this is exactly the
	 * base plus whichever additions clear the floor.
	 */
	selectImage("CellArea");
	run("Select None");
	imageCalculator("AND", "CellArea", "CellPrep");
	imageCalculator("OR", "CellArea", "CellBase");
	close("CellPrep");
	close("CellBase");
	selectImage("CellArea");
	run("Select None");
}

/* Global intensity: one cut on the raw channel, CellGlobalPct of the way from
 * the frame's minimum to the top of its range, the pieces above it that the
 * gate below keeps ORed into "CellArea". A whole-frame threshold beside the
 * local one: it fills the flat
 * interiors a local threshold cannot see. Off at 100.
 *
 * After the seeded gate, so it does not judge what this adds;
 * before the repairs and before the base snapshot, so what it adds counts as
 * base rather than as an addition the brightness floor could then delete.
 *
 * ⚠ GATED BY WHAT THE LOCAL THRESHOLD SAW. The cut is a fraction of the frame's
 * own range, and on a field with no cells that range is the noise: a low value
 * cuts through the background and the whole frame becomes one object.
 * So a piece of the cut (8-connected) is kept only when at least
 * GLOBAL_SEEN_SHARE of it is seen, by the local mask as it stands or at the
 * frame's maximum: the cut sets how far an object reaches, the local threshold
 * decides whether it exists, as the seeded gate does for the local threshold.
 * The maximum counts because a saturated plateau is invisible to the local
 * threshold, which marks only its rim.
 */
function CellGlobalCut() {
	if (CellGlobalPct >= 100) return;
	selectImage("CellRaw");
	run("Select None");
	run("Duplicate...", "title=BrightCore duplicate");
	run("Select None");
	getRawStatistics(cbN, cbMean, cbMin, cbMax);
	if (cbMax <= cbMin) { close("BrightCore"); selectImage("CellArea"); return; }
		/* ⚠ the range is measured below the ceiling and the ceiling is added back
		 * whole. Saturation piles pixels at one value, so anchoring on max would set
		 * the range by the clip level and the cut would never reach the unclipped
		 * structure below it. cbSub is the highest value strictly under max; the
		 * threshold still runs to max. On an unclipped frame this changes nothing.
		 *
		 * ⚠ One hot pixel still raises the anchor. It fails by missing a plateau, not
		 * by adding anything. Swap cbMax for the frame's 99.9th percentile if it shows.
		 */
	cbSub = CellSubMax(cbMax, cbMin);
	if (cbSub <= cbMin) {
		/* Nothing at all between the floor and the ceiling. The only defensible
		 * mask is the ceiling itself - reaching into a population that is entirely
		 * at the floor would mark the whole frame.
		 */
		cbCut = cbMax;
	} else {
		/* cbMin + CellGlobalPct% of the range, written down from cbSub: the
		 * arithmetic the cut has always used, so a pixel sitting on the cut lands
		 * on the same side whichever way the setting is shown.
		 */
		cbCut = cbSub - ((100 - CellGlobalPct) / 100) * (cbSub - cbMin);
		if (cbCut <= cbMin) cbCut = cbMin + (cbSub - cbMin) / 1000;
	}
	//Upper bound cbMax, not cbSub - this is where the ceiling is added back.
	//raw: the cut is a raw value, and the channel may carry a calibration
	setThreshold(cbCut, cbMax, "raw");
	run("Convert to Mask");
	run("Grays");
	selectImage("BrightCore");
	run("Select None");
	getRawStatistics(cbN, cbMean, cbLo, cbHi);
	if (cbHi > 0) {
		//What is seen: the local mask OR the pixels at the frame's maximum
		selectImage("CellRaw");
		run("Select None");
		run("Duplicate...", "title=CellSeen");
		setThreshold(cbMax, cbMax, "raw");
		run("Convert to Mask");
		run("Grays");
		imageCalculator("OR", "CellSeen", "CellArea");
		selectImage("CellSeen");
		cbSeenId = getImageID();
		selectImage("BrightCore");
		run("Select None");
		//One labelling, rendered at once: nothing labels in between
		cbLab = SeedTableCall("label|0|8");
		selectImage("BrightCore");
		cbRen = SeedTableCall("share|0|" + d2s(cbSeenId, 0) + "|" + String.format("%a", 255) + "|" + String.format("%a", GLOBAL_SEEN_SHARE));
		SeedTableDone();
		run("Grays");
		close("CellSeen");
	}
	imageCalculator("OR", "CellArea", "BrightCore");
	close("BrightCore");
	selectImage("CellArea");
	run("Select None");
}

/* ================= the seeded gate ========================================
 * The operator's Seed strength, stored as CellSeedLevel.
 * A component of the raw threshold is kept only if some
 * pixel of it reaches CellSeedLevel on the difference image the threshold was
 * cut from: the same image and units as Local intensity, one value for every
 * field. Background noise clears Local intensity by chance, in clumps, and past
 * some density the closing welds them into a scalloped sheet that floods the
 * frame; almost none of those clumps reaches the seed level, and a cell reaches
 * it somewhere in its lace. So Local intensity sets how far an object reaches,
 * and this decides whether it exists. 0 is off. See the guidelines, "The
 * seeded gate".
 *
 * Not a count of each field's noise widths: a field's noise measured from its
 * own frame reads cell texture as noise where cells crowd the frame (3-21x too
 * high on BBBC007), so a level that held the background back on sparse fields
 * erased the crowded ones.
 *
 * Before the closing, which is the point: after it, the welded sheet holds a
 * seed by chance and is joined to the cells. Before the peak core, so a
 * saturated plateau, whose interior difference is exactly 0, is never judged.
 *
 * ⚠ It can only remove, and at a fixed Local intensity it removes a dim cell
 * whose threshold is still separate fragments with no seed among them. Lowering
 * Local intensity joins the fragments and brings the cell back, which is why
 * the new-experiment defaults moved together.
 *
 * Reads "CellDiff", the copy of the difference image the caller makes just
 * before the threshold, and closes it on every path.
 */
function CellSeedGate() {
	if (!isOpen("CellDiff")) return;
	if (CellSeedLevel <= 0) {
		close("CellDiff");
		selectImage("CellArea");
		run("Select None");
		return;
	}
	selectImage("CellDiff");
	run("Select None");
	sdId = getImageID();
	selectImage("CellArea");
	run("Select None");
	//One labelling, rendered at once: nothing labels in between
	sdLab = SeedTableCall("label|" + d2s(sdId, 0) + "|8");
	selectImage("CellArea");
	//The exact double, in hex: "" + cut keeps four decimals, d2s at most nine [rulebook]
	sdRen = SeedTableCall("render|0|" + String.format("%a", CellSeedLevel));
	SeedTableDone();
	//The render writes 0 and 255 in place; Grays, as every mask here, so no
	//inverting LUT travels into the steps after this one
	run("Grays");
	close("CellDiff");
	selectImage("CellArea");
	run("Select None");
}

/* ================= the size gate ==========================================
 * Every component under the cutoff is removed from the mask, wherever it
 * sits. See the guidelines, "The cell mask chain".
 *
 * Component by component (SizeGate), not combine + Clear Outside. Clear Outside
 * clears outside the COMBINED ROI, and a particle ROI traced round a cell
 * encloses its holes - so a sub-cutoff speck in an unfilled interior, or in a
 * gap ringed by touching cells, is inside it and survives. No special empty
 * case: if every component is under the cutoff, every one is removed.
 *
 * cgMinPx is the cutoff in pixels, derived by the caller from CellSizeUm2
 * against the calibration of the image it has open. The config carries
 * microns only.
 */
function CellSizeGate(cgMinPx) {
	selectImage("CellArea");
	roiManager("reset");   //no ROIs are added here; kept because the manager is
	                       //shared and a stale population would reach the next pass
	run("Select None");
	//Below 2 there is no component small enough to reject, so the pass is
	//skipped rather than run to produce an empty result.
	if (cgMinPx > 1) cgKept = SizeGate(d2s(cgMinPx, 0), "Infinity", 8);
	selectImage("CellArea");
	run("Select None");
}

/* ================= the smoothing ==========================================
 * The operator's Smoothing: a median on the mask, done as a mean and a cut at
 * 128. On a 0/255 mask a median is a majority vote over its kernel, the kernel
 * holds an odd number of pixels, and the mean over the same kernel is above
 * 127.5 exactly when foreground is the majority. 8-bit Mean rounds to the
 * nearest value, so the cut at 128 is that test.
 *
 * Measured: pixel for pixel the mask run("Median...") gives, at 14
 * radii from 1 to 30 on two masks, one a raw threshold of single-pixel specks,
 * and about ten times faster. The median was then the dearest step after the
 * three size-gate passes.
 *
 * csRadius is CellMedianPx, a pixel radius. 0 is off.
 */
function CellSmooth(csRadius) {
	selectImage("CellArea");
	run("Select None");
	if (csRadius <= 0) return;
	run("Mean...", "radius=" + csRadius);
	setThreshold(128, 255);
	run("Convert to Mask");
	//Convert to Mask can leave an inverting LUT, and an inverted mask is read
	//backwards by every step after this one
	run("Grays");
	run("Select None");
}



/* THE TIME-SERIES CELL MASK, and the whole design rests on one decision:
 * THE EXISTING CHAIN IS NEVER SHOWN A STACK.
 *
 * Each frame is duplicated out to a single-plane image and CellAreaProcessing
 * runs on that, unchanged. Nothing in CellPreprocess, CellSeedGate, CellHazeGate,
 * CellGlobalCut or the local threshold has to learn about a time axis, and none
 * of the stack hazards can arise:
 *
 *   Convert to Mask on a stack raises "Convert Stack to Binary"
 *   Clear Outside on a stack raises "Process Stack?"
 *   Subtract and Gaussian Blur touch the CURRENT PLANE ONLY without `stack`
 *     (every plane of a composite in composite mode)
 *   Analyze Particles counts ONE FRAME and says nothing
 *
 * all [TESTED]. A per-frame duplicate sidesteps every one of
 * them rather than answering them, which is why this is a wrapper and not a
 * rewrite of the chain - and why an unattended run cannot stall on a prompt.
 *
 * WHAT IT LEAVES BEHIND, and the names matter because everything downstream is
 * unchanged:
 *
 *   CellArea        the UNION over frames, which the size gate and Save then
 *                   treat exactly as they treat a flat image's mask. The cells
 *                   found on it are the cell SET and their numbering.
 *   CellFrameMasks  a t-stack of the per-frame masks, saved beside the outline
 *                   for Cell separation to bound against those same ROIs.
 *
 * THE UNION IS BUILT WITH imageCalculator("OR"), NOT Z Project. On 0/255 masks
 * OR is exact set algebra [TESTED], and it carries no axis question at all -
 * whether a projection would take z or t depends on how Concatenate declared
 * the stack, and this does not need to ask.
 *
 * WHY THE UNION RATHER THAN A THRESHOLD OF THE PROJECTED SIGNAL. Thresholding a
 * max projection thresholds an image whose background the projection raised.
 * Union-of-per-frame-thresholds gives each frame its own noise floor - and the
 * per-frame masks are needed anyway, so the union costs nothing extra.
 *
 * ⚠ THE SOURCE IS RENAMED AWAY FOR THE DURATION. CellAreaProcessing addresses
 * "Original Image" BY TITLE, so a per-frame duplicate carrying that name while
 * the series still holds it would make every such call ambiguous - and
 * generated titles colliding is the documented way this goes wrong quietly.
 */
/* Asked ONCE per run and only when the manifest actually holds a time series,
 * so an ordinary experiment never sees it.
 *
 * The two answers are not interchangeable and the dialog says which is which
 * rather than leaving it to be inferred:
 *
 *   projection   one mask for the whole series. The container does not vary, so
 *                an intensity measured inside it cannot be depressed by the
 *                mask growing with the signal - which is exactly what a
 *                per-frame threshold does to a reporter that brightens
 *                [TESTED: the mask gained the responding region
 *                on precisely the frame it responded]. Right for intensity.
 *
 *   per frame    the outline follows the cell. Right for morphology over time,
 *                and for a cell that moves far enough that one fixed mask is
 *                mostly background - but it must not be used to measure the
 *                intensity of the channel it was thresholded from.
 *
 * Cell identity comes from the projection either way. Only the per-frame route
 * writes a frame-mask stack, and Cell separation reads its absence as
 * "projection only" rather than being told.
 *
 * In a repeat it is not asked: analysis 1's answer applies (RepeatMaskMode).
 */
function AskMaskMode() {
	MaskMode = MASK_PROJECT;
	if (SeriesInRun == 0) return;
	//The nucleus path splits every mask, which a mask per frame cannot carry (THE SPLITTING STEP)
	if (NucleusPath()) return;
	//Cellpose's lines between touching objects would not survive a union of frames
	if (CellposeBranch == 1) return;
	amRepeat = RepeatValue("source");
	if (amRepeat != "") {
		MaskMode = RepeatMaskMode();
		MaskModeKeep();
		return;
	}
	//A run with images done keeps the answer it started with: one experiment is never masked two ways
	amDone = 0;
	for (amQ = 0; amQ < RelPaths.length; amQ++) {
		if (Analyzed[amQ] == 1) amDone++;
	}
	if (amDone > 0) {
		amWas = MaskModeKept();
		if (amWas != "") {
			MaskMode = amWas;
			return;
		}
	}

	amOpts = newArray(2);
	amOpts[0] = MASK_PROJECT;
	amOpts[1] = MASK_PERFRAME;

	Dialog.create("Timecourse masking");
	Dialog.addMessage("This experiment holds time series.", 14, "black");
	Dialog.addMessage("Objects are always found and numbered once, on a projection over all\n"
		+ "frames. Here you choose whether each frame then gets its own outline\n"
		+ "inside that object.");
	Dialog.addChoice("Mask:", amOpts, MASK_PROJECT);
	Dialog.addMessage("A mask per frame is for MORPHOLOGY over time, and for objects that move.\n"
		+ "Do not use it to measure the intensity of the channel it was made\n"
		+ ""
		+ "from. The mask grows as the signal brightens, which hides part of\nthe response.", 12, "#aa0000");
	PlaceTopOperatorDialog();
	Dialog.show();
	MaskMode = Dialog.getChoice();
	MaskModeKeep();
}

//The masking answer the run started with, off the image list's first line (MaskModeKeep), "" for none
function MaskModeKept() {
	mmkOut = "";
	if (indexOf(MetaLine, ",Masking=series,") >= 0) mmkOut = MASK_PROJECT;
	if (indexOf(MetaLine, ",Masking=frame,") >= 0) mmkOut = MASK_PERFRAME;
	return mmkOut;
}

//The masking answer onto the image list's first line, before the colors, which stay last
function MaskModeKeep() {
	MetaLine = replace(MetaLine, ",Masking=series,", ",");
	MetaLine = replace(MetaLine, ",Masking=frame,", ",");
	mmkWord = "series";
	if (MaskMode == MASK_PERFRAME) mmkWord = "frame";
	MetaLine = replace(MetaLine, ",Colors=", ",Masking=" + mmkWord + ",Colors=");
	ConsolidateManifest();
}

/* The timecourse masking a repeat applies: analysis 1's, IP.MaskMode in its
 * Segmentation settings.txt (RepeatSettingsLines), which WriteProcessingTrail
 * writes as the dialog's answer. Analysis 1 held no time series, so recorded
 * none, or recorded an answer this version does not know: the dialog's
 * default, one mask, and a note on the end-of-run window says so.
 */
function RepeatMaskMode() {
	rmmLines = RepeatSettingsLines("Segmentation settings.txt");
	rmmWas = GetStoredParameter(rmmLines, "IP.MaskMode");
	if (rmmWas == MASK_PROJECT) return MASK_PROJECT;
	if (rmmWas == MASK_PERFRAME) return MASK_PERFRAME;
	rmmWhy = "Timecourse masking: the first analysis had no time series";
	if (rmmWas != "") rmmWhy = "Timecourse masking: this version does not have the first analysis's choice, " + rmmWas + "";
	IpRepeatNote(rmmWhy + ", so each series\nwas masked once, on a projection over all frames, which is the default.");
	return MASK_PROJECT;
}

/* Whether this run will process any image carrying a time axis
 * (ProbeSeriesFrames). A series
 * Setup joined and one acquired as a single file reach this program alike, as
 * a prepared image with frames, so the frame count is the one test. The axis
 * counts in "Source metadata manifest.csv" cannot serve, because that file
 * records NA for every file the conversion did not re-read.
 *
 * Called after PrepareRun, so RelPaths is the list this run will actually
 * process. Batch mode is already on at this point, set at the top of the file.
 */
function DetectSeriesInRun() {
	SeriesInRun = 0;
	ProbeSeriesFrames();
}

/* Every image's frame count, off its TIFF header, none of them opened: opening
 * a field whole only to count its frames costs the field's memory. All of them,
 * not one per folder: a condition folder can hold time series beside single
 * images, and the first name alone could be either. One script for the whole
 * list, which stops at the first series. A header that does not read is passed
 * over here, since the pass opens the image and says what is wrong with it.
 */
function ProbeSeriesFrames() {
	psList = "";
	for (ps = 0; ps < RelPaths.length; ps++) psList = psList + FilePath + RelPaths[ps] + "\n";
	psOld = call("java.lang.System.setProperty", "fluoromap.tiff.paths", psList);
	psCode = "var out = '0';\n"
		+ "var all = String(Packages.java.lang.System.getProperty('fluoromap.tiff.paths')).split('\\n');\n"
		+ "for (var i = 0; i < all.length && out == '0'; i++) {\n"
		+ "  if (all[i] == '') continue;\n"
		+ "  try {\n"
		+ "    var f = new Packages.java.io.File(all[i]);\n"
		+ "    var fi = new Packages.ij.io.TiffDecoder(f.getParent() + Packages.java.io.File.separator, f.getName()).getTiffInfo();\n"
		+ "    var d = (fi == null || fi.length == 0 || fi[0].description == null) ? '' : String(fi[0].description);\n"
		+ "    var m = new RegExp('(^|\\\\n)frames=([0-9]+)').exec(d);\n"
		+ "    if (m != null && parseInt(m[2], 10) > 1) out = '1';\n"
		+ "  } catch (x) { }\n"
		+ "}\n"
		+ "out;";
	psAny = eval("script", psCode);
	if (psAny == "1") SeriesInRun = 1;
}

function CellAreaProcessingSeries() {
	selectImage("Original Image");
	run("Select None");
	getDimensions(csW, csH, csC, csZ, csT);

	//A flat image is the ordinary case and takes the ordinary path. No frame
	//stack is written for it, and Save skips one that does not exist.
	if (csT < 2) {
		CellAreaProcessing();
		return;
	}

	/* THE PROJECTION ROUTE. One mask for the whole series, built from a max
	 * projection of the SIGNAL rather than a union of per-frame masks - and
	 * therefore no frame masks, which is what makes Cell separation treat this
	 * series as a fixed container.
	 *
	 * No start/stop. On a c x 1 x t the projector takes the only non-channel
	 * axis and keeps the channels [TESTED], and a range built as
	 * "stop=" + slices would be stop=1 here and TRUNCATE THE PROJECTION TO
	 * FRAME 1 [TESTED]. `all` is equally wrong: it asks for a
	 * per-frame projection of a singleton z axis.
	 *
	 * Z Project destroys the slice-label record [TESTED], so the labels are
	 * re-applied before the chain reads a channel through them.
	 */
	if (MaskMode == MASK_PROJECT) {
		run("Z Project...", "projection=[Max Intensity]");
		rename("CellProjected");
		ReapplyChannelLabels(ChannelsDetected);
		selectImage("Original Image");
		rename("SeriesSource");
		selectWindow("CellProjected");
		rename("Original Image");
		CellAreaProcessing();
		close("Original Image");
		selectWindow("SeriesSource");
		rename("Original Image");
		return;
	}

	//Renamed away before any duplicate can claim the name - see the header
	rename("SeriesSource");

	for (csF = 1; csF <= csT; csF++) {
		selectWindow("SeriesSource");
		run("Select None");
		/* One frame, every channel. CellAreaProcessing duplicates the cell mask
		 * channel out of whatever it is handed, so it must be handed all of them.
		 *
		 * A one-channel series is a plain stack, and on one Duplicate ignores
		 * frames= and copies every frame [rulebook, Stacks and hyperstacks]: its
		 * frame is the plane setSlice makes current, copied alone, as the
		 * measurement block's FrameAsOriginal cuts one. Every frame is cut, one
		 * at a time, so the frame masks cover the whole series.
		 */
		if (csC * csZ == 1) {
			setSlice(csF);
			run("Duplicate...", "title=CellFrameSrc");
		} else {
			run("Duplicate...", "title=CellFrameSrc duplicate frames=" + d2s(csF, 0));
		}
		selectWindow("CellFrameSrc");
		/* Duplicating one frame can leave something Stack.isHyperstack calls 0
		 * while getDimensions still reports the other axes [TESTED], so the shape is
		 * DECLARED rather than trusted. setDimensions
		 * moves no pixels [TESTED].
		 */
		getDimensions(cfW, cfH, cfC, cfZ, cfT);
		if (cfT > 1) Stack.setDimensions(cfC, 1, 1);
		if (cfZ > 1) Stack.setDimensions(cfC, 1, 1);
		rename("Original Image");

		//The unchanged chain, on a single-plane image
		CellAreaProcessing();

		selectWindow("CellArea");
		rename("CellFrameMask");
		close("Original Image");

		if (csF == 1) {
			selectWindow("CellFrameMask");
			run("Duplicate...", "title=CellUnion");
			selectWindow("CellFrameMask");
			rename("CellStack");
		} else {
			//Exact set union on 0/255 masks. In place - no `create` - so
			//CellUnion is overwritten and no window accumulates.
			imageCalculator("OR", "CellUnion", "CellFrameMask");
			/* Concatenate HONOURS title= [TESTED], unlike Merge
			 * Channels, which names its result for the axis its sources carried.
			 * It also consumes both sources, so this leaves one window.
			 */
			run("Concatenate...", "  title=CellStackNext image1=CellStack image2=CellFrameMask");
			selectWindow("CellStackNext");
			rename("CellStack");
		}
	}

	/* Declared, so Cell separation can address the stack by frame. These are
	 * single-channel masks and the axis Concatenate lands them on is not worth
	 * assuming - assert the plane count first, since that is the number a lost
	 * frame would change and the axis labels would not.
	 */
	selectWindow("CellStack");
	run("Select None");
	getDimensions(clW, clH, clC, clZ, clT);
	clPlanes = clC * clZ * clT;
	if (clPlanes != csT) {
		exit("The per-frame mask stack holds " + d2s(clPlanes, 0)
			+ " planes but the series has " + RecordCount(csT, "frame", "frames") + ":\n"
			+ ImageName + "\n \n"
			+ "A frame was lost while the masks were made, so nothing was saved.");
	}
	Stack.setDimensions(1, 1, csT);
	rename("CellFrameMasks");

	//The union becomes the mask everything downstream already knows how to use
	selectWindow("CellUnion");
	run("Select None");
	rename("CellArea");

	//The series gets its name back for Save
	selectWindow("SeriesSource");
	rename("Original Image");
}

/* The per-frame masks, written beside the outline so Cell separation can bound
 * each frame against the cell ROIs the outline produced.
 *
 * SAVED AS ONE STACK, NOT A FILE PER FRAME. A frame's mask is meaningless
 * without the others - the whole point is that frame k belongs to cell n of the
 * projection - and a folder of numbered files invites a reader to sort them by
 * name, which is the ordering trap Timecourse assembly exists to avoid.
 *
 * outName is PASSED rather than read: Save builds it as a local, and a function
 * cannot see another function's locals. Reading it would throw Undefined
 * variable, which is at least loud - but writing every frame stack under one
 * name would not have been.
 *
 * Nothing is written for a flat image, and Cell separation reads an absent
 * stack as "projection only", which is exactly what it means.
 */
function SaveFrameMasks(outName) {
	if (!isOpen("CellFrameMasks")) return;
	if (!File.exists(FrameOutlinesFolder)) File.makeDirectory(FrameOutlinesFolder);
	selectWindow("CellFrameMasks");
	run("Select None");
	saveAs("Tiff", FrameOutlinesFolder + outName);
	close();
}

/* The cell mask of "Original Image", into "CellArea": its thresholding channel
 * duplicated by label as "CellRaw", then the four stages the thresholding
 * screens render with (RenderCellMask), so the pass cannot segment differently
 * from what was tuned. Every stage and helper
 * is in the guidelines' *The cell mask chain*.
 *
 * THE SIZE GATE IS THE LOOP'S (RenderGate false here): it gates after the
 * split, and for a series after the union of its frames' masks
 * (CellAreaProcessingSeries), which gating each frame first would change. The
 * render runs plain, with nothing kept for Smart settings and nothing measured.
 */
function CellAreaProcessing() {
	if (CellposeBranch == 1) {
		CellposeMask();
		return;
	}
	if (NucleusPath()) {
		NucleusMask();
		return;
	}
	RenderKeepHaze = false;
	selectImage("Original Image");
	run("Select None");
	//ActualChannel, not CellMaskChannel: the config number is an original
	//channel, and on a file with a channel dropped it is not the slice index.
	run("Duplicate...", "duplicate channels=" + ActualChannel(CellMaskChannel));
	rename("CellRaw");
	//The raw channel is kept for CellGlobalCut, which asks about saturation and
	//must not read a transformed image. Closed below.
	RenderGate = false;
	RenderCellMask();
	RenderGate = true;
	close("CellRaw");
	selectImage("CellArea");
	run("Select None");
}

/* THE NUCLEUS PATH'S MASK (NucleusPath): the nucleus finder's nuclei of
 * "Original Image" at the run's settings (SpNucleusRegions), the thresholding
 * channel read as the nucleus channel, into "CellArea" as a 0/255 mask with a
 * line between two that touch (NfMaskOf), calibrated as the field: the
 * candidate Nucleus smart settings showed is the mask saved. The split is in
 * it and every nucleus under the smallest kept is gone; the pass's edge rule
 * and size gate follow (SplitMask, CellSizeGate). The nuclei the split parted
 * are left in NucMaskSplit for the pass's count; nothing else is left open.
 * With SpSrcTitle set, the nuclei of that image instead (the preview's
 * "CellRaw", RenderNucleusMask): one function for the screen and the pass.
 */
var NucMaskSplit = 0;
function NucleusMask() {
	SplitNucChannel = CellMaskChannel;
	//The finder's images are keyed on its numbers, not the field: a field's own
	SpCacheClear();
	nmSrc = "Original Image";
	if (SpSrcTitle != "") nmSrc = SpSrcTitle;
	selectImage(nmSrc);
	run("Select None");
	getPixelSize(nmUnit, nmPw, nmPh);
	if (nmPw <= 0) nmPw = 1;
	if (nmPh <= 0) nmPh = 1;
	SpPw = nmPw;
	SpPh = nmPh;
	NfUnit = nmUnit;
	nmT = SpNucleusRegions(nmPw);
	NucMaskSplit = SpNucSplitLast;
	NfMaskOf(nmT, "CellArea");
	SpCacheClear();
	selectImage("CellArea");
	run("Select None");
}

/* The name Save gives one source file's outputs, less ".tif". One function,
 * because PrepareRun asks whether those outputs are on disk and must look for
 * exactly the name Save writes.
 */
function SavedBaseName(p, srcType) {
	sbnOut = File.getName(p);
	//Trimmed by length, not by replace(). replace() takes a regular expression,
	//so a SourceType of ".tif" is the pattern "any char + tif" - a file called
	//"Ctif_sample.tif" loses the leading "Ctif" as well as the extension.
	if (endsWith(toLowerCase(sbnOut), toLowerCase(srcType))) {
		sbnOut = substring(sbnOut, 0, lengthOf(sbnOut) - lengthOf(srcType));
	}
	return sbnOut;
}

function Save() {
	baseName = SavedBaseName(path, SourceType);
	saveName = baseName + ".tif";

	//Created here rather than up front - see ResolveManifestEntry
	if (!File.exists(TempFolder)) File.makeDirectory(TempFolder);
	if (!File.exists(ImagesFolder)) File.makeDirectory(ImagesFolder);
	if (!File.exists(OutlinesFolder)) File.makeDirectory(OutlinesFolder);

	/* The measurement image is what macro 3 crops each cell out of, so the
	 * colors and display ranges applied here are what Cell separation opens at
	 * and the saved individual cells carry. The ranges are taken from this
	 * image's own cells, so the final mask is still open (CellDisplayBase).
	 */
	selectImage("Original Image");
	run("Select None");
	ApplyChannelLuts();
	ApplyChannelDisplay("CellArea");

	/* The cell mask is the outline image: 0/255, one channel, what Cell
	 * separation cuts. It takes no color. Deselected before the save, because
	 * saveAs writes an active selection into the TIFF header and macro 3 would
	 * open it as a live one.
	 */
	selectImage("CellArea");
	run("Select None");
	Overlay.clear;
	saveAs("Tiff", OutlinesFolder + saveName);
	close();

	selectImage("Original Image");
	run("Select None");
	saveAs("Tiff", ImagesFolder + saveName);
	close();

	/* Last, and after both images are on disk. The frame masks are the optional
	 * half: an absent stack means "projection only", which Cell separation
	 * reads directly rather than being told. Writing them earlier would leave a
	 * frame stack on disk for an image whose outline never got written.
	 */
	SaveFrameMasks(saveName);
}

/* Colors the measurement image before it is written.
 *
 * ActualChannel, not rank among included channels. Unlike the manual pipeline
 * this macro never merges the measurement image - it saves the source it opened,
 * which may have arrived compacted from the conversion stage or uncompacted from
 * a raw file. ActualChannel is the mapping that covers both, because it is read
 * from the labels on the image itself, and it is what every other channel
 * lookup in this macro already uses.
 *
 * EnsureChannelLabels has run on this image by the time Save is reached, which
 * is what makes ActualChannel meaningful - it returns c unchanged when no
 * position was recorded, and that fallback would be a silent mis-color here.
 *
 * Stack.setChannel clamps on a single-image window, which is what a
 * one-included-channel run produces.
 */
function ApplyChannelLuts() {
	getDimensions(aclW, aclH, aclC, aclZ, aclT);
	for (aclI = 0; aclI < ChannelsDetected; aclI++) {
		if (ChannelUsed[aclI] != 1) continue;
		/* Safe to skip before anything else here, unlike the manual pipeline's
		 * copy: the position comes from ActualChannel rather than from a running
		 * count, so skipping one channel cannot shift another.
		 */
		if (ChannelColor[aclI] == "Unchanged") continue;
		aclPos = ActualChannel(aclI + 1);
		/* Silent if it happened: Stack.setChannel past the end leaves the channel
		 * where it was, so the next color would land on the previous channel and
		 * the composite would look plausible and be wrong.
		 */
		if (aclPos > aclC) exit("Channel " + d2s(aclI+1, 0) + " is included but the image has only " + RecordCount(aclC, "channel", "channels") + ", for:\n" + path);
		if (aclC > 1) Stack.setChannel(aclPos);
		ApplyNamedLut(ChannelColor[aclI]);
	}
	if (aclC > 1) Stack.setChannel(1);
}


/* The darkfield set checked against the images before anything uses it:
 * before the flat-field stage subtracts it and before the
 * hour of manual work after this macro. A field's background is the camera's
 * dark level plus the sample's light, so a dark mean above an image's mode means
 * the dark set was taken at other settings (exposure, gain). The modes are the
 * whole-plane ones Setup's saturation step writes to Saturation QC per image.csv, read
 * back from disk, so a kept review or a dark set selected since is still
 * checked; a CSV from before the Mode column says nothing. A whole
 * plane's mode is never below its background, so this never names a good dark
 * set; a dark sitting between the background and a crowded image's mode is let
 * through. A channel is named only at 2 grey levels or more: a pure dark frame's
 * mode reads about 1 under its mean (64 against 65.15 on the Hyper7 camera).
 * Returns the notice's text, "" when there is nothing to say. Never stops the
 * run. Called as Setup ends (its saturation step) and as each Image
 * processing starts, since the darkfield folder can be selected between them.
 * Hand-copied, byte-identical, in Setup and both Image processing macros.
 */
function DarkSetNote() {
	dsnPath = DocFile("Saturation QC per image.csv");
	if (!File.exists(dsnPath)) return "";
	dsnLines = split(File.openAsString(dsnPath), "\n");
	if (dsnLines.length < 2) return "";
	dsnHead = split(replace(dsnLines[0], "\r", ""), ",");
	dsnCol = -1;
	for (dsn = 0; dsn < dsnHead.length; dsn++) {
		if (dsnHead[dsn] == "Mode") dsnCol = dsn;
	}
	if (dsnCol < 0) return "";
	dsnDark = newArray(65);
	dsnRead = newArray(65);
	dsnTotal = newArray(65);
	dsnBad = newArray(65);
	for (dsn = 0; dsn < 65; dsn++) dsnDark[dsn] = NaN;
	for (dsn = 1; dsn < dsnLines.length; dsn++) {
		dsnCols = split(replace(dsnLines[dsn], "\r", ""), ",");
		if (dsnCols.length <= dsnCol) continue;
		dsnCh = parseInt(dsnCols[1]);
		dsnMode = parseFloat(dsnCols[dsnCol]);
		if (isNaN(dsnCh) || isNaN(dsnMode)) continue;
		if (dsnCh < 1 || dsnCh > 64) continue;
		if (dsnRead[dsnCh] == 0) {
			dsnRead[dsnCh] = 1;
			dsnTxt = DarkMeanFor(dsnCh);
			if (dsnTxt != "") dsnDark[dsnCh] = parseFloat(dsnTxt);
		}
		if (isNaN(dsnDark[dsnCh])) continue;
		dsnTotal[dsnCh] = dsnTotal[dsnCh] + 1;
		if (dsnDark[dsnCh] >= dsnMode + 2) dsnBad[dsnCh] = dsnBad[dsnCh] + 1;
	}
	dsnList = "";
	for (dsn = 1; dsn < 65; dsn++) {
		if (dsnBad[dsn] == 0) continue;
		if (dsnList != "") dsnList = dsnList + ", ";
		dsnList = dsnList + "Channel " + d2s(dsn, 0) + " in " + d2s(dsnBad[dsn], 0) + " of " + d2s(dsnTotal[dsn], 0) + " images";
	}
	if (dsnList == "") return "";
	return "The darkfield images are brighter than the background\nof " + dsnList + ".\nCheck that they were taken with the same exposure\nand gain as the images.";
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
	/* ChannelUsed IS read here, and it is the channels every image must hold.
	 *
	 * Skipping it on the grounds that channel selection is driven entirely by
	 * CellMaskChannel holds only while every channel
	 * reaches this macro. The conversion stage writes
	 * only included channels, so an image arriving here has UsedChannelCount
	 * channels rather than ChannelsDetected, and every count comparison below
	 * would otherwise reject the entire dataset.
	 */
	ChannelUsed = newArray(ChannelsDetected);
	UsedChannelCount = 0;
	for (i = 0; i < ChannelsDetected; i++) {
		ChannelUsed[i] = parseInt(GetStoredParameter(lines, "ChannelUsed" + (i+1)));
		if (ChannelUsed[i] != 1) ChannelUsed[i] = 0;
		if (ChannelUsed[i] == 1) UsedChannelCount++;
	}
	if (UsedChannelCount < 1) exit("No channels are included in Setup.\nRun Setup again and include at least one channel.");

	//After UsedChannelCount is settled: ReadChannelColors reads ChannelUsed to
	//decide whether a missing color matters.
	ReadChannelColors(lines);

	ChannelContent = newArray(ChannelsDetected);
	for (i = 0; i < ChannelsDetected; i++) ChannelContent[i] = GetStoredParameter(lines, "ChannelContent" + (i+1));
	//Asked at the start of a run (AskThresholdingChannel); absent, or out of
	//range, before it is asked
	CellMaskChannel = parseInt(GetStoredParameter(lines, "CellMaskChannel"));
	PixelSizeOverrideXUm = parseFloat(GetStoredParameter(lines, "PixelSizeOverrideXUm"));
	PixelSizeOverrideYUm = parseFloat(GetStoredParameter(lines, "PixelSizeOverrideYUm"));
	if (isNaN(PixelSizeOverrideXUm)) PixelSizeOverrideXUm = 0;
	if (isNaN(PixelSizeOverrideYUm)) PixelSizeOverrideYUm = 0;
	/* Microns only. A stored pixel area is correct only at the pixel size it was
	 * computed at - a config tuned on one objective would segment silently
	 * differently on another - so the pixel form is derived from this against
	 * the calibration of the image being processed, at the point of use.
	 */
	CellSizeUm2 = parseFloat(GetStoredParameter(lines, "CellSizeUm2"));
	/* THE THRESHOLDING SETTINGS ARE THIS MACRO'S: it asks them and
	 * writes them (WriteThresholdSettings), and no Setup writes them, so a new
	 * experiment's config holds none, and each absent key reads as the value a new
	 * experiment starts from. A NaN would propagate through accumulation without
	 * erroring [rulebook], so nothing is left undefaulted. The values were set by eye
	 * against the live preview on real cells, which is how these knobs are meant
	 * to be set (the local threshold was found flat over about a third either
	 * side), then for new experiments, from tuning across widefield and confocal
	 * sets:
	 *
	 *   Detail size 6 um.
	 *   Local intensity 0.04, in units of the square-rooted image (unseeded,
	 *     masks flood below about 0.95 noise widths). It is PAIRED WITH THE SEED:
	 *     the gate stops the flood, so this only
	 *     sets how far an object reaches. On the 42 Hyper7 fields seed 5 at
	 *     0.03-0.04 found the cells 0.07 found without it, and no field ran away
	 *     down to 0.02. If a defocused field starts marking
	 *     background, this is the first knob to raise.
	 *   Seed strength 0.75, in Local intensity's units, for every config: the
	 *     gate is how this thresholding works. A starting point, tuned against
	 *     the preview like Local intensity. On the 42 Hyper7 fields it gives
	 *     the masks the earlier 5 noise widths gave (median Dice 0.999, no
	 *     object lost); BBBC007 Kc167 wanted about 1.1.
	 *     At 4 noise widths (about 0.6 on Hyper7) false objects came through at 0.02.
	 *   Pixel bridging 1 um.
	 *   Min bridging brightness 0.1.
	 *   Smoothing 4 px.
	 *   Global intensity 95% of the range: at 95 it adds a saturated plateau
	 *     and little else. Lower it for a confluent sheet whose flat interiors
	 *     the local threshold misses. No size gate on what it adds: on a
	 *     saturated field one threw away most of the plateau. An old config's
	 *     CellGlobalMinPx is not read.
	 *   Size cutoff 300 um2.
	 *   Hole fill brightness 0.12 of the way from the background to the cells,
	 *     0 to 1. Raise it for a
	 *     confluent sheet whose hazy gaps fill.
	 */
	CellBlockUm    = parseFloat(GetStoredParameter(lines, "CellBlockUm"));
	CellOffset     = parseFloat(GetStoredParameter(lines, "CellOffset"));
	CellCloseUm    = parseFloat(GetStoredParameter(lines, "CellCloseUm"));
	CellMedianPx   = parseFloat(GetStoredParameter(lines, "CellMedianPx"));
	CellHazeFrac   = parseFloat(GetStoredParameter(lines, "CellHazeFrac"));
	CellGlobalPct  = parseFloat(GetStoredParameter(lines, "CellGlobalPct"));
	CellSeedLevel = parseFloat(GetStoredParameter(lines, "CellSeedLevel"));
	CellFillLevel = parseFloat(GetStoredParameter(lines, "CellFillLevel"));
	if (isNaN(CellBlockUm))    CellBlockUm    = 6;
	if (isNaN(CellOffset))     CellOffset     = 0.04;
	if (isNaN(CellCloseUm))    CellCloseUm    = 1;
	if (isNaN(CellMedianPx))   CellMedianPx   = 4;
	if (isNaN(CellHazeFrac))   CellHazeFrac   = 0.1;
	if (isNaN(CellGlobalPct))  CellGlobalPct  = 95;
	if (isNaN(CellSeedLevel)) CellSeedLevel = 0.75;
	if (CellSeedLevel < 0)    CellSeedLevel = 0;
	if (isNaN(CellFillLevel)) CellFillLevel = 0.12;
	CellFillLevel = minOf(1, maxOf(0, CellFillLevel));
	if (isNaN(CellSizeUm2))    CellSizeUm2    = 300;
	//Case-sensitive, as ThresholdPathName writes it; anything else is not checked
	ThresholdPathStored = GetStoredParameter(lines, "ThresholdPath");
	if (ThresholdPathStored != "cytoplasmic" && ThresholdPathStored != "nucleus") ThresholdPathStored = "";
	//The splitting step's keys - THE SPLITTING STEP
	ReadSplitSettings(lines);
	FileType = GetStoredParameter(lines, "FileType");

	/* Validate what this macro consumes. Setup, the same for both branches,
	 * wrote these keys, so a value missing or out of range here means the
	 * config is corrupt or truncated. The checks stay because
	 * without them a NaN surfaces much later as "channels=NaN" inside Duplicate
	 * or as a size gate that silently gates nothing, neither of which points
	 * at the cause.
	 */
	if (FilePath == "" || FileType == "") exit("The saved settings have no experiment folder or no file type:\n" + StoredParameters + "\nRe-run Setup.");
	if (!File.isDirectory(FilePath)) exit("The experiment folder cannot be found:\n" + FilePath + "\nRe-run Setup.");
	/* The thresholding channel is not checked here: a new experiment has none
	 * until this macro asks (AskThresholdingChannel), and a resumed run, which
	 * does not ask, is checked where it is resumed (the main body).
	 */
}

/* Fills only holes up to maxAreaPx, and is why this pipeline does not call
 * run("Fill Holes") on the cell mask.
 *
 * Fill Holes takes every enclosed background region whatever its size. On a
 * confluent field, three cells whose processes meet enclose a patch of real
 * background - and that patch became foreground: one giant false "cell" with a
 * plausible area, a plausible intensity, and nothing in the numbers to say so.
 *
 * the holes are FillHoles(mask) minus mask, which is exactly the enclosed
 * background and nothing else. A hole is enclosed by definition, so no
 * border-touching test is needed, and Subtract clamps at 0 rather than wrapping
 * [TESTED] so the difference cannot light up the complement. SizeGate then
 * keeps the small ones, in place on the holes, and OR puts them back.
 *
 * REGIONS OPEN TO THE FRAME ARE HOLES TOO. A cell cut by
 * the frame has its unmarked interior open onto the edge, where Fill Holes
 * cannot reach it. The same fill on a canvas one pixel larger all round, with a
 * one-pixel object line along all four sides, encloses it; cropped back, less
 * the enclosed holes, it is the regions open to the frame, and no pixel of the
 * mask is overwritten. They are size-gated and judged apart from the enclosed
 * holes: labelled together, an enclosed hole touching an open region at a
 * corner joined it, and went unfilled with it. Closing all four
 * sides at once gave the masks closing each corner's two sides did, pixel for
 * pixel on 134 fields. A region reaching three or more sides is the field's
 * background, and is never a candidate (FillOpenBackground): on a frame under
 * the size cap it would be one.
 *
 * EACH HOLE IS JUDGED AGAINST THE FIELD'S BACKGROUND.
 * With fhSource, the thresholding channel ("CellRaw"), FillHoleCut's cut is the
 * field's background (the mode outside the objects, holes filled in) plus
 * CellFillLevel of the way to the cells' median. On a confluent sheet the
 * narrow gaps between cells are enclosed and under the size, and filling them
 * joined neighbours across real background; they sit near the background, so
 * they stay empty. A dim nucleus in a cytoplasmic stain, or any interior
 * dimmer than its cell, sits well above it and fills. Judged first against
 * Min bridging brightness, the floor, it left Hyper7's dim nuclei empty where
 * a few bright cells lift the floor over a dimmer cell's interior.
 *
 * A HOLE FILLS WHOLE OR NOT AT ALL: FillHoleJudge keeps a
 * hole when at least FILL_HOLE_SHARE of its pixels are at or above the cut, on
 * the channel as it is. Filling only the bright pixels that touch the mask
 * grew the mask out over out-of-focus glow on a region open to the frame, a
 * brightness threshold with no level that worked: the glow is brighter than a
 * dim cell's nucleus. A region open to the frame is judged the same way at
 * FILL_EDGE_LEVEL or CellFillLevel, whichever is higher, from the same
 * background and median. A cut that cannot be
 * measured (a 32-bit channel, nothing outside the objects, cells no brighter
 * than the background) and fhSource "" fill every enclosed hole up to the
 * size, as before, and no region open to the frame: an open region is filled
 * only when it can be judged. A named fhSource that is not open is a fault in
 * the macro, and stops it.
 *
 * One copy: the preview, Smart settings and the pass all reach it through
 * RenderFinish (the guidelines, "The cell mask chain").
 *
 * Operates on the current image, which must be an 8-bit 0/255 mask, and leaves
 * it selected. It touches neither the ROI Manager nor the Results table, which
 * belong to the caller. The seeded table's labelling is replaced.
 */
function FillHolesUpTo(maxAreaPx, fhSource) {
	//0 fills nothing; a very large value reproduces a blanket Fill Holes.
	if (maxAreaPx <= 0) return;
	fhSrc = getTitle();
	run("Select None");
	//No space in an option-string title - the parser takes only the first word,
	//and every close() below would then miss the window.
	fhHas = FillHoleRegions(fhSrc, false, "FHholes");
	fhOpen = FillHoleRegions(fhSrc, true, "FHopen");
	if (fhHas && fhOpen) imageCalculator("Subtract", "FHopen", "FHholes");
	//A set the size leaves empty is closed, and nothing below runs for it
	if (fhHas) fhHas = FillRegionsUpTo("FHholes", maxAreaPx);
	if (fhOpen) fhOpen = FillRegionsUpTo("FHopen", maxAreaPx);
	if (fhOpen) fhOpen = FillOpenBackground("FHopen");
	fhCut = NaN;
	fhEdgeCut = NaN;
	if (fhSource != "" && (fhHas || fhOpen)) {
		if (!isOpen(fhSource)) exit("Holes could not be filled, because the image " + fhSource + " was not open. This is a bug in FluoroMAP, not in your settings.");
		fhCut = FillHoleCut(fhSrc, fhSource);
		if (!isNaN(fhCut)) {
			fhEdgeCut = FillCutBg + maxOf(FILL_EDGE_LEVEL, CellFillLevel) * (FillCutMed - FillCutBg);
			if (fhHas) FillHoleJudge("FHholes", fhSource, fhCut);
			if (fhOpen) FillHoleJudge("FHopen", fhSource, fhEdgeCut);
		}
	}
	if (fhHas) {
		imageCalculator("OR", fhSrc, "FHholes");
		close("FHholes");
	}
	//An open region is filled only when it was judged
	if (fhOpen) {
		if (!isNaN(fhEdgeCut)) imageCalculator("OR", fhSrc, "FHopen");
		close("FHopen");
	}
	selectWindow(fhSrc);
	run("Select None");
}

/* The background regions of frSrc, a 0/255 mask with no selection, that its
 * fill takes: frFramed false, those it encloses (Fill Holes on a copy, less
 * the mask); true, those it encloses with the frame closed as well (the copy
 * on a canvas one pixel larger all round, a one-pixel object line along each
 * side, filled and cropped back). Left open as frTitle, 0/255, with no
 * selection; returns whether it was made.
 */
function FillHoleRegions(frSrc, frFramed, frTitle) {
	selectWindow(frSrc);
	run("Select None");
	frW = getWidth();
	frH = getHeight();
	run("Duplicate...", "title=FHfilled");
	if (frFramed) {
		run("Canvas Size...", "width=" + (frW + 2) + " height=" + (frH + 2) + " position=Center zero");
		setColor(255);
		drawLine(0, 0, frW + 1, 0);
		drawLine(0, frH + 1, frW + 1, frH + 1);
		drawLine(0, 0, 0, frH + 1);
		drawLine(frW + 1, 0, frW + 1, frH + 1);
	}
	run("Fill Holes");
	if (frFramed) {
		makeRectangle(1, 1, frW, frH);
		run("Crop");
		run("Select None");
	}
	imageCalculator("Subtract create", "FHfilled", frSrc);
	close("FHfilled");
	selectWindow("Result of FHfilled");
	rename(frTitle);
	run("Select None");
	//The calculator makes its result even when it is empty: a mask with no
	//holes, the ordinary case, is told by the result holding nothing
	getRawStatistics(frN, frMean, frMin, frMax);
	if (frMax == 0) {
		close(frTitle);
		selectWindow(frSrc);
		return false;
	}
	return true;
}

/* Keeps, in place, the regions of frTitle (0/255) of at most frMaxPx pixels,
 * 8-connected; when none is left, closes it and returns false.
 */
function FillRegionsUpTo(frTitle, frMaxPx) {
	selectWindow(frTitle);
	run("Select None");
	frKept = SizeGate("0", d2s(frMaxPx, 0), 8);
	if (frKept > 0) return true;
	close(frTitle);
	return false;
}

/* Removes, in place, the regions of foTitle (0/255, the regions open to the
 * frame) that reach three or more sides of it: those are the field's
 * background, not a cell's interior, which a cell cut by the frame opens onto
 * one side, or two at a corner. On a frame under the size cap the whole
 * background is otherwise a candidate. Each side's
 * reach is one labelling seeded by that side's edge, rendered and summed.
 * When none is left, closes it and returns false.
 */
function FillOpenBackground(foTitle) {
	selectWindow(foTitle);
	run("Select None");
	foW = getWidth();
	foH = getHeight();
	newImage("FHsides", "8-bit black", foW, foH, 1);
	newImage("FHside", "16-bit black", foW, foH, 1);
	foSide = getImageID();
	for (foS = 0; foS < 4; foS++) {
		selectImage(foSide);
		run("Select All");
		setColor(0);
		fill();
		run("Select None");
		setColor(255);
		if (foS == 0) drawLine(0, 0, foW - 1, 0);
		if (foS == 1) drawLine(0, foH - 1, foW - 1, foH - 1);
		if (foS == 2) drawLine(0, 0, 0, foH - 1);
		if (foS == 3) drawLine(foW - 1, 0, foW - 1, foH - 1);
		selectWindow(foTitle);
		foLab = SeedTableCall("label|" + d2s(foSide, 0) + "|8");
		run("Duplicate...", "title=FHhit");
		foRen = SeedTableCall("render|0|" + String.format("%a", 255));
		SeedTableDone();
		run("Divide...", "value=255");
		imageCalculator("Add", "FHsides", "FHhit");
		close("FHhit");
	}
	selectImage(foSide);
	close();
	selectWindow("FHsides");
	getRawStatistics(foN, foMean, foMin, foMax);
	if (foMax >= 3) {
		setThreshold(3, 255);
		run("Convert to Mask");
		run("Grays");
		imageCalculator("Subtract", foTitle, "FHsides");
	}
	close("FHsides");
	selectWindow(foTitle);
	run("Select None");
	getRawStatistics(foN, foMean, foMin, foMax);
	if (foMax > 0) return true;
	close(foTitle);
	return false;
}

/* Decides, in fjTitle, a 0/255 image of candidate regions, each 8-connected
 * region as one: kept whole when at least FILL_HOLE_SHARE of its pixels are at
 * or above fjCut on fjSource, the thresholding channel as it is, and removed
 * whole otherwise. One labelling rendered at once (the seeded table's label and
 * share), so nothing labels in between. Leaves fjTitle current.
 */
function FillHoleJudge(fjTitle, fjSource, fjCut) {
	selectImage(fjSource);
	fjSid = getImageID();
	selectWindow(fjTitle);
	run("Select None");
	fjLab = SeedTableCall("label|0|8");
	selectWindow(fjTitle);
	fjRen = SeedTableCall("share|0|" + d2s(fjSid, 0) + "|" + String.format("%a", fjCut) + "|" + String.format("%a", FILL_HOLE_SHARE));
	SeedTableDone();
	run("Grays");
	run("Select None");
}

/* The seeded table's labelling forgotten once it is rendered (Seeded
 * table.groovy's clear): every labelling here is rendered at once and never
 * read again, and kept it held a plane of labels until the next one.
 */
function SeedTableDone() {
	stdOut = SeedTableCall("clear");
}

/* The bounded fill's cut on fcSrc, the thresholding channel, from the 0/255
 * mask fcMask: the background outside the objects with their holes filled in,
 * as PlaneBackgroundMode takes it (the commonest value, 0 and the plane's top
 * value left out, or a dimmer peak below it: a sheet of cells encloses the
 * empty background, and the commonest value outside is then the cells), the
 * field background's statistic, Cell separation's RecordFieldBackground,
 * without its 4 um margin, which on a confluent sheet swallows the narrow gaps
 * and leaves nothing to measure, plus CellFillLevel of the way to the median inside
 * fcMask. NaN when it cannot be measured: a 32-bit channel (no value-indexed
 * histogram), no objects, nothing outside them, or cells no brighter than the
 * background. The background and the median are left in FillCutBg and
 * FillCutMed for the cut of the regions open to the frame (FILL_EDGE_LEVEL),
 * NaN with the cut. Leaves fcSrc and fcMask with no selection, and fcMask current.
 */
function FillHoleCut(fcMask, fcSrc) {
	FillCutBg = NaN;
	FillCutMed = NaN;
	selectImage(fcSrc);
	run("Select None");
	fcDepth = bitDepth();
	if (fcDepth != 8 && fcDepth != 16) {
		selectImage(fcMask);
		return NaN;
	}
	fcBins = 256;
	if (fcDepth == 16) fcBins = 65536;
	//The objects with their holes filled in: what is outside them is open background
	selectImage(fcMask);
	run("Select None");
	run("Duplicate...", "title=FHobjects");
	run("Fill Holes");
	getRawStatistics(fcN, fcMean, fcMin, fcMax);
	if (fcMax == 0) {
		close("FHobjects");
		selectImage(fcMask);
		return NaN;
	}
	//Create Selection takes the foreground [rulebook]; restored while its source is current
	run("Create Selection");
	selectImage(fcSrc);
	run("Restore Selection");
	run("Make Inverse");
	fcBg = NaN;
	if (selectionType() >= 0) {
		//PlaneBackgroundMode reads the outside off the ROI clipboard
		Roi.copy;
		fcPbm = PlaneBackgroundMode(fcDepth, 1);
		fcBg = fcPbm[0];
		selectImage(fcSrc);
	}
	run("Select None");
	close("FHobjects");
	//The cells' median, over the mask itself
	selectImage(fcMask);
	run("Select None");
	run("Create Selection");
	selectImage(fcSrc);
	run("Restore Selection");
	getHistogram(fcV, fcC, fcBins);
	run("Select None");
	fcTotal = 0;
	for (fcI = 0; fcI < fcBins; fcI++) fcTotal = fcTotal + fcC[fcI];
	fcMed = NaN;
	fcRun = 0;
	for (fcI = 0; fcI < fcBins; fcI++) {
		fcRun = fcRun + fcC[fcI];
		if (fcRun >= fcTotal / 2) {
			fcMed = fcI;
			fcI = fcBins;
		}
	}
	selectImage(fcMask);
	run("Select None");
	if (isNaN(fcBg) || isNaN(fcMed)) return NaN;
	if (fcMed <= fcBg) return NaN;
	FillCutBg = fcBg;
	FillCutMed = fcMed;
	fcCut = fcBg + CellFillLevel * (fcMed - fcBg);
	return fcCut;
}

/////////////////////////// size gate ////////////////////////////////////////

/* The size gate (Shared scripts/Size gate.groovy), in place on the current
 * image: keeps the particles whose pixel count is in [sgLo, sgHi] and returns
 * how many it kept. It is the Analyze Particles command's size filter with
 * "pixel", pixel for pixel (11 of 11 in the GUI), without the
 * command's new window, its inverting LUT or its Results rows.
 *
 * sgLo and sgHi are strings, written as the command's size= would take them, so
 * a cutoff means what it meant there; "Infinity" is no ceiling. sgConn 8 is the
 * command's default; 4 is its "four", which also turns Include holes on, so
 * holes fill and specks inside a particle go with it.
 *
 * The image must be an 8-bit 0/255 mask with no selection. Anything else, or a
 * gate that fails, stops the macro: a mask left ungated still measures.
 *
 * Byte-identical in the measurement block and in the automated Image processing,
 * which carries the cell chain. Change one, change both.
 */
function SizeGate(sgLo, sgHi, sgConn) {
	SizeGateLoad();
	//Assigned: a bare call() prints what it returns to the Log
	sgOld = call("java.lang.System.setProperty", "fluoromap.sizegate.args", "" + sgLo + " " + sgHi + " " + sgConn);
	sgOut = call("ij.IJ.getProperty", "fluoromap.sizegate.obj");
	if (!startsWith(sgOut, "OK|")) exit("Removing objects by size failed:\n" + sgOut);
	sgParts = split(sgOut, "|");
	return parseInt(sgParts[2]);
}

/* The size gate, Shared scripts/Size gate.groovy, from FluoroMAP's compiled
 * helpers (CompiledLoad).
 */
function SizeGateLoad() {
	CompiledLoad("Size gate.groovy", "FluoroMapSizeGate", "sizegate", "size gate");
}

/* One command to the seeded object table (Shared scripts/Seeded table.groovy),
 * its answer returned as the table gives it. The table labels the current 0/255
 * mask once and renders or counts any size and brightness cutoff from that one
 * labelling. Mito morphology's MitoGateObjects
 * and Puncta count's step 4 and Smart settings use it; every routine carries it
 * because the block is whole in every file.
 *
 * stArgs is one of label|<seed id>|<4 or 8>, render|<size>|<cut> and
 * price|<size>|<cut>, as the class's header gives them. <size> is the text the
 * command's size= took, such as "0.15-Infinity"; <cut> is
 * String.format("%a", cut), which carries the double exactly, or "off". "" + cut
 * keeps four decimals and d2s at most nine [rulebook], and a cut moved by rounding
 * keeps a different set of objects.
 *
 * An answer that does not start OK| stops the macro: a mask left uncut still
 * measures, which is the silent failure this must not have.
 */
function SeedTableCall(stArgs) {
	SeedTableLoad();
	//Assigned: a bare call() prints what it returns to the Log
	stOld = call("java.lang.System.setProperty", "fluoromap.seedtable.args", stArgs);
	stOut = call("ij.IJ.getProperty", "fluoromap.seedtable.obj");
	if (!startsWith(stOut, "OK|")) exit("The seeded table failed:\n" + stArgs + "\n" + stOut);
	return stOut;
}

/* The seeded object table, Shared scripts/Seeded table.groovy, from FluoroMAP's
 * compiled helpers (CompiledLoad).
 *
 * The instance holds the last labelling. A reload replaces it, so a render after
 * a reload asks a table that has labelled nothing, and the table says so: it
 * stops the macro rather than render from nothing.
 */
function SeedTableLoad() {
	CompiledLoad("Seeded table.groovy", "FluoroMapSeededTable", "seedtable", "seeded object table");
}
/////////////////////////// channel color /////////////////////////////
/* The palette, its colors and ApplyNamedLut are in the shared block, since
 * Setup's channel table offers them too. Setup owns ChannelColorN; this macro
 * reads it and applies it.
 */
/* The colors are Setup's (the channel table's Color column),
 * so the one thing left to settle here is a run that Setup recolored halfway.
 *
 * A run records the colors it started with in its manifest (RunColorsText, on
 * MetaLine). Resumed with different ones, the dataset would be two color
 * schemes stitched together at whatever index the last run stopped at, so
 * Resume is not offered: Exit, or start over in the new colors. A manifest
 * from before colors were recorded there is not checked; its images carry
 * whatever the config said when they were saved, and nothing records what that
 * was.
 */
function SettleChannelColors() {
	scDone = 0;
	for (scQ = 0; scQ < RelPaths.length; scQ++) {
		if (Analyzed[scQ] == 1) scDone++;
	}

	if (scDone == 0) return;

	scWas = RunColorsFrom(MetaLine);
	if (scWas == "") return;
	scNow = RunColorsText();
	if (scWas == scNow) return;

	//In a repeat, answered from it, Resume not being offered (RepeatRunAnswer)
	scAnswer = RepeatRunAnswer(false);
	if (scAnswer == "stop") RepeatStop("Image processing");
	if (scAnswer == "overwrite") {
		StartNewRun();
		return;
	}
	//Bound once, and used in the list, the default and the test
	scExit = "Exit";
	scOver = "Overwrite results";
	Dialog.create("Channel colors changed");
	Dialog.addMessage(d2s(scDone, 0) + " of " + d2s(RelPaths.length, 0) + " images in this run were saved before the channel colors\nwere changed in Setup. Finishing the run would give the rest different colors.");
	Dialog.addChoice("Action", newArray(scExit, scOver), scExit);
	Dialog.show();
	if (Dialog.getChoice() == scExit) exit;
	StartNewRun();
}

/* Every channel's color, in channel order, as the manifest records it. Colors
 * hold no commas, which is what keeps them from splitting MetaLine.
 */
function RunColorsText() {
	rctOut = "";
	for (rctI = 0; rctI < ChannelsDetected; rctI++) {
		if (rctI > 0) rctOut = rctOut + ";";
		rctOut = rctOut + ChannelColor[rctI];
	}
	return rctOut;
}

//The Colors= field of a manifest's MetaLine, or "" when it has none
function RunColorsFrom(meta) {
	rcfAt = indexOf(meta, "Colors=");
	if (rcfAt < 0) return "";
	rcfOut = substring(meta, rcfAt + 7);
	rcfEnd = indexOf(rcfOut, ",");
	if (rcfEnd >= 0) rcfOut = substring(rcfOut, 0, rcfEnd);
	return rcfOut;
}

/* A string as a quoted JavaScript literal: backslash, quote and newline escaped.
 * JsQuote and JsStrings are byte-identical to the two Setups' copies.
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

function JsStrings(a) {
	jsOut = "[";
	for (jsI = 0; jsI < a.length; jsI++) {
		if (jsI > 0) jsOut = jsOut + ", ";
		jsOut = jsOut + JsQuote(a[jsI]);
	}
	return jsOut + "]";
}

/* Setup's colors, one per channel whether or not it is included. Absent means
 * a config from before Setup recorded them, unrecognised a hand edit; both are
 * Unchanged, which is what those images were saved in. Neither reaches
 * ApplyNamedLut, where an unknown name would quietly become grey.
 */
function ReadChannelColors(lines) {
	ChannelColor = newArray(ChannelsDetected);
	for (rcI = 0; rcI < ChannelsDetected; rcI++) {
		ChannelColor[rcI] = GetStoredParameter(lines, "ChannelColor" + (rcI+1));
		if (IsKnownColor(ChannelColor[rcI]) == 0) ChannelColor[rcI] = DefaultChannelColor(rcI + 1);
	}
}

/////////////////////////// channel display /////////////////////////////
/* What the saved images carry besides their colors: a display range per included
 * channel, the base taken from the image's own cells (CellDisplayBase) at press
 * 0, since no screen asks for another. A range is display state, so nothing
 * measured moves [rulebook]. It survives saveAs, Subtract, Cell separation's crop
 * and the cell file's own save [OBSERVED, headless], so Cell
 * separation opens at it and a cell opens at it. Quality
 * check keeps its floor and puts the same rule's white point on each cell
 * (StyleSavedDisplay); Cell separation copies it onto the 3D selections.
 */

/* The ranges, per original channel, into DisplayLo and DisplayHi. Measured on the
 * current image, which is left current and untouched, with mcdMask the title of
 * its 0/255 cell mask (Save's CellArea), or "" for
 * the whole-frame stretch.
 *
 * ON THE MAX PROJECTION OF A SERIES, the picture Cell separation shows, so the
 * range is taken where it is seen. Z Project with no range and
 * no `all` takes the time axis and keeps the channels [TESTED]. On
 * a copy for a single frame, so nothing here moves the image's own display.
 *
 * The range is press 0 on the base CellDisplayBase takes from the cells, per
 * channel, through BrightPressRange (its guard against a range that would
 * collapse), read back as setMinAndMax stores it.
 */
function MeasureChannelDisplay(mcdMask) {
	mcdID = getImageID();
	run("Select None");
	getDimensions(mcdW, mcdH, mcdC, mcdZ, mcdT);
	DisplayLo = newArray(ChannelsDetected);
	DisplayHi = newArray(ChannelsDetected);
	DisplayBaseLo = newArray(ChannelsDetected);
	DisplayBaseHi = newArray(ChannelsDetected);
	if (mcdZ * mcdT > 1) {
		run("Z Project...", "projection=[Max Intensity]");
	} else {
		run("Duplicate...", "duplicate");
	}
	mcdProbe = getImageID();
	for (mcdI = 0; mcdI < ChannelsDetected; mcdI++) {
		if (ChannelUsed[mcdI] != 1) continue;
		mcdPos = ActualChannel(mcdI + 1);
		if (mcdPos > mcdC) continue;
		if (mcdC > 1) Stack.setChannel(mcdPos);
		mcdBright = ChannelIsBrightfield(mcdI + 1);
		mcdBase = CellDisplayBase(mcdMask, mcdBright);
		selectImage(mcdProbe);
		//Kept: stamped beside the range (ApplyChannelDisplay)
		DisplayBaseLo[mcdI] = mcdBase[0];
		DisplayBaseHi[mcdI] = mcdBase[1];
		mcdRange = BrightPressRange(0, mcdBase);
		setMinAndMax(mcdRange[0], mcdRange[1]);
		getMinAndMax(mcdLo, mcdHi);
		DisplayLo[mcdI] = mcdLo;
		DisplayHi[mcdI] = mcdHi;
	}
	selectImage(mcdProbe);
	close();
	selectImage(mcdID);
}

/* THE BASE A CELL PICTURE IS SHOWN AT (one rule for the
 * saved images and Cell separation, which shows
 * dim cells and keeps a confluent field's background dark). On the current
 * channel of the current image, cdbMask a 0/255 cell mask of the same size:
 * the floor is the background, the most common value OUTSIDE the cells with 0
 * and the plane's top value left out (PlaneBackgroundMode, as the field
 * background is taken), and the ceiling the 99.5th percentile of the pixels
 * INSIDE the cells above that floor, the top value left out. Returned as
 * BrightPressBase's newArray(lo0, hi0, autoLo, autoHi), ImageJ's Auto from the
 * whole plane, so the presses go on it unchanged.
 *
 * WHY NEITHER STRETCH ALONE. The whole-frame stretch puts its floor
 * where the background peak ENDS, and a dim stain sits inside that tail: 16 of
 * 42 Hyper7 cells and 39 of 42 HT22 cells on their dim channel showed a median
 * under a tenth of the display. Stretching inside the cell mask with the
 * outside cleared puts the floor BELOW the background (the zeros take the
 * mode, so only B&C Auto's walk is left) and lifts the background to grey
 * (median 0.15 of the display). The background's own mode is between: 2 and
 * 20 of those cells, none more than half black, the background at 0.00 to
 * 0.07, and no-stain control cells still black.
 *
 * Falls back to BrightPressBase - the whole-frame stretch - on brightfield, on
 * a 24- or 32-bit plane, with no mask or one of another size, when the mask
 * holds no cells or nothing else, and when under 1% of the plane is left
 * outside once 0 and the top value are out.
 */
function CellDisplayBase(cdbMask, cdbBright) {
	cdbId = getImageID();
	cdbBase = BrightPressBase(cdbBright);
	if (cdbBright == 1) return cdbBase;
	if (cdbMask == "") return cdbBase;
	if (!isOpen(cdbMask)) return cdbBase;
	cdbDepth = bitDepth();
	if (cdbDepth != 8 && cdbDepth != 16) return cdbBase;
	cdbW = getWidth();
	cdbH = getHeight();
	selectImage(cdbMask);
	cdbSame = 0;
	if (getWidth() == cdbW && getHeight() == cdbH) cdbSame = 1;
	selectImage(cdbId);
	if (cdbSame != 1) return cdbBase;
	cdbOut = OutsideSelection(cdbMask, 0);
	selectImage(cdbId);
	if (cdbOut != 1) return cdbBase;
	cdbBg = PlaneBackgroundMode(cdbDepth, 1);
	if (isNaN(cdbBg[0])) return cdbBase;
	if (cdbBg[1] < 0.01 * cdbW * cdbH) return cdbBase;
	cdbFloor = cdbBg[0];
	cdbTop = cdbBg[3];
	//The cells, taken as OutsideSelection takes them, not inverted
	selectImage(cdbMask);
	run("Select None");
	setThreshold(255, 255);
	run("Create Selection");
	resetThreshold();
	Roi.copy;
	run("Select None");
	selectImage(cdbId);
	Roi.paste;
	cdbBins = 65536;
	if (cdbDepth == 8) cdbBins = 256;
	getHistogram(cdbVals, cdbCounts, cdbBins);
	run("Select None");
	cdbAbove = 0;
	for (cdbV = cdbFloor + 1; cdbV < cdbTop; cdbV++) cdbAbove = cdbAbove + cdbCounts[cdbV];
	if (cdbAbove == 0) return cdbBase;
	//The lowest value with no more than 0.5% of them above it, counted down
	cdbAllow = cdbAbove * 0.005;
	cdbTail = 0;
	cdbCeil = cdbTop - 1;
	for (cdbV = cdbTop - 1; cdbV > cdbFloor + 1; cdbV--) {
		if (cdbTail + cdbCounts[cdbV] <= cdbAllow) {
			cdbTail = cdbTail + cdbCounts[cdbV];
			cdbCeil = cdbV - 1;
		} else {
			cdbV = cdbFloor;
		}
	}
	if (cdbCeil <= cdbFloor) cdbCeil = cdbFloor + 1;
	return newArray(cdbFloor, cdbCeil, cdbBase[2], cdbBase[3]);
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

/* Sets those ranges on the current image, in composite mode so a saved cell
 * opens showing every channel. An excluded channel a raw source still carries
 * keeps whatever range it had.
 *
 * Each channel's press-0 range is stamped beside it, as
 * FluoroMAP.DisplayBase.Channel<N> = "<lo> <hi>" for original channel N, so
 * Cell separation can paint at the composite render's press-0 factor without
 * measuring the base again; every cell cut from the image carries it.
 *
 * NOT ON RGB. setMinAndMax rewrites an RGB image's pixels rather than its
 * display [OBSERVED, rulebook], so there it would change what is
 * measured.
 */
function ApplyChannelDisplay(acdMask) {
	if (bitDepth() == 24) return;
	MeasureChannelDisplay(acdMask);
	getDimensions(acdW, acdH, acdC, acdZ, acdT);
	for (acdI = 0; acdI < ChannelsDetected; acdI++) {
		if (ChannelUsed[acdI] != 1) continue;
		acdPos = ActualChannel(acdI + 1);
		if (acdPos > acdC) continue;
		if (acdC > 1) Stack.setChannel(acdPos);
		setMinAndMax(DisplayLo[acdI], DisplayHi[acdI]);
		Property.set("FluoroMAP.DisplayBase.Channel" + (acdI + 1), d2s(DisplayBaseLo[acdI], 9) + " " + d2s(DisplayBaseHi[acdI], 9));
	}
	if (acdC > 1) {
		Stack.setChannel(1);
		Property.set("CompositeProjection", "Sum");
		Stack.setDisplayMode("composite");
	}
}

/* THE BRIGHTNESS PRESSES.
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
 * and run verify.sh, which checks the copies match. This file uses press 0 alone
 * (MeasureChannelDisplay).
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

/* The current channel's press 0 and ImageJ's own Auto, as newArray(lo0, hi0,
 * autoLo, autoHi), leaving the channel at press 0 through
 * autoBrightnessContrastFor (its gamma included unless brightfield). Auto is
 * read first, each from a reset range, so neither reads the other's. A
 * brightfield channel's press 0 is Auto, so it has no press for Auto.
 */
function BrightPressBase(bpbBright) {
	resetMinAndMax();
	autoBrightnessContrastFor(1);
	getMinAndMax(bpbAutoLo, bpbAutoHi);
	resetMinAndMax();
	autoBrightnessContrastFor(bpbBright);
	getMinAndMax(bpbLo, bpbHi);
	return newArray(bpbLo, bpbHi, bpbAutoLo, bpbAutoHi);
}

//The brightest press a base has: one more when Auto's floor is lower
function BrightPressTop(bptBase) {
	bptN = BrightPressMost();
	if (bptBase[2] < bptBase[0]) bptN = bptN + 1;
	return bptN;
}

/* Press p's range on a base from BrightPressBase, as newArray(lo, hi). A press
 * beyond either end is taken as that end, so one press can serve channels with
 * and without Auto's. A range that would collapse keeps the full top instead:
 * a guard, not a step.
 */
function BrightPressRange(bprP, bprBase) {
	bprTop = BrightPressTop(bprBase);
	bprDark = BrightPressDarker();
	if (bprP > bprTop) bprP = bprTop;
	if (bprP < 0 - bprDark) bprP = 0 - bprDark;
	bprLo = bprBase[0];
	bprHi = bprBase[1];
	bprJ = bprP;
	if (bprP > 0) {
		if (bprBase[2] < bprBase[0]) {
			bprLo = bprBase[2];
			bprHi = bprBase[3];
			bprJ = bprP - 1;
		}
	}
	bprStep = BrightPressStep();
	bprTo = bprLo + (bprHi - bprLo) * pow(bprStep, bprJ);
	if (bprP == 0) bprTo = bprBase[1];
	if (bprTo <= bprLo) bprTo = bprHi;
	return newArray(bprLo, bprTo);
}

/////////////////////////// the prepared images /////////////////////////////
/* THE IMAGES SETUP PREPARED (its prepared images step): the only images
 * this program opens, each condition's
 * Temp/Prepared images/ - flat-field corrected, shifted and cropped by the
 * channel alignment, and joined into time series, with the saturated and the
 * alignment review's exclusions already left out. Nothing here corrects,
 * shifts or excludes an image.
 *
 * Byte-identical in both Image processing macros, from PreparedGate to the end
 * of PreparedRecordLines. Edit both copies.
 */

/* Refuses to start, before the first question, while Setup has not finished
 * preparing them (Staging/Prepared images progress.txt, or no ledger); when
 * the darkfield folder was measured, chosen again or cleared (on the options
 * sheet that opens Setup)
 * since Setup prepared them (the ledger's Darks= line, the dark record's time
 * then, against its time now): the images are corrected with those darks, and
 * the cells are stamped with their level; or when any of them is no longer on
 * disk - Temp/ is cleared when segmentation finishes.
 */
function PreparedGate() {
	pgOwed = DocFile("Prepared images progress.txt");
	pgLedger = DocFile("Prepared images ledger.txt");
	pgNone = 0;
	if (File.exists(pgOwed)) pgNone = 1;
	if (!File.exists(pgLedger)) pgNone = 1;
	if (pgNone == 1) exit("Setup has not finished preparing this experiment's images.\n \n"
		+ "Run Setup again. As it ends, it writes the images Image processing opens,\n"
		+ "flat-field corrected, aligned and joined into time series as you chose.");
	pgLines = split(File.openAsString(pgLedger), "\n");
	pgDarks = "";
	for (pg = 1; pg < pgLines.length; pg++) {
		pgOne = replace(pgLines[pg], "\r", "");
		if (startsWith(pgOne, "Darks=")) pgDarks = substring(pgOne, 6);
	}
	pgRec = DocPath + "Dark reference/Dark reference.txt";
	pgNow = "none";
	if (File.exists(pgRec)) pgNow = File.lastModified(pgRec);
	if (pgDarks != pgNow) exit("The darkfield folder was chosen, measured again or cleared since Setup\n"
		+ "prepared these images.\n \n"
		+ "Run Setup again. It asks about flat-field correction again with the\n"
		+ "darkfield images there now, and prepares the images again.");
	pgGone = 0;
	pgAll = 0;
	for (pg = 1; pg < pgLines.length; pg++) {
		pgOne = replace(pgLines[pg], "\r", "");
		pgCut = indexOf(pgOne, "\t");
		if (pgCut < 1) continue;
		pgAll++;
		pgPath = FilePath + substring(pgOne, 0, pgCut);
		if (!File.exists(pgPath)) pgGone++;
	}
	if (pgGone > 0) exit(d2s(pgGone, 0) + " of the " + d2s(pgAll, 0) + " images Setup prepared are no longer on disk.\n"
		+ "Temp/ is cleared when segmentation finishes.\n \n"
		+ "Run Setup again to prepare them again.");
}

/* WHICH BRANCH THE EXPERIMENT IS SEGMENTED ON is Image processing's:
 * Setup is the same for both branches. The
 * experiment keeps it as its manifest's Branch= stamp (RecordedBranch), so
 * choosing the experiment again in the main menu, which replaces the config,
 * loses nothing. Run by the other branch's Image processing, the experiment
 * switches to this one - silently when that branch has nothing on disk, and
 * only after a question when it has processed images or cells, finished or
 * part way (the counts ProcessedOutputs and CellsSaved, or the progress file
 * of a run left part way), since its run then goes stale and its macro 3
 * refuses the experiment. Exit leaves everything as it
 * was.
 *
 * THE SWITCH IS HELD IN MEMORY (BranchSwitched) AND MADE BY PrepareRun, which
 * clears the other branch's counts and starts the run over with this branch's
 * manifest. Until then a Cancel, a Save and exit or a crash leaves the
 * experiment the other branch's, its outputs and counts with it. In a repeat
 * the question is answered from it, as PrepareRun's are.
 * Byte-identical in both Image processing macros.
 */
function SettleBranch(sbMine) {
	sbWas = RecordedBranch();
	ROISelectionType = sbMine;
	//Case-sensitive: == between strings ignores case
	sbSame = 0;
	if (lengthOf(sbWas) == lengthOf(sbMine)) {
		if (startsWith(sbWas, sbMine)) sbSame = 1;
	}
	if (sbSame == 1) return;
	//No branch recorded: no Image processing has started a run here
	if (sbWas == "") return;
	sbHas = 0;
	if (ReadStageCount("ProcessedOutputs") >= 0) sbHas = 1;
	if (ReadStageCount("CellsSaved") >= 0) sbHas = 1;
	if (File.exists(ProgressPath)) sbHas = 1;
	if (sbHas == 1) {
		sbHere = BranchName(sbMine);
		sbThere = BranchName(sbWas);
		/* The other branch's own program that then refuses the experiment:
		 * Draw ROIs for Hand-drawn, Segmentation for the other two. Between
		 * Thresholded and Cellpose nothing refuses: they share Segmentation
		 */
		sbCut = "Segmentation";
		if (sbThere == "Hand-drawn") sbCut = "Draw ROIs";
		sbRefuse = "and " + sbThere + " " + sbCut + " will not run until its own Image\n"
			+ "processing has run again.";
		if (sbHere != "Hand-drawn") {
			if (sbThere != "Hand-drawn") sbRefuse = "with this segmentation's settings.";
		}
		//In a repeat, answered from it: switched when it overwrites (RepeatRunAnswer)
		sbAnswer = RepeatRunAnswer(false);
		if (sbAnswer == "stop") RepeatStop(sbThere + " segmentation");
		sbGo = true;
		if (sbAnswer == "") sbGo = getBoolean("This experiment was last processed by the " + sbThere + " segmentation, and its\n"
			+ "images or cells are on disk.\n \n"
			+ "Switch it to " + sbHere + " segmentation? Its images are processed again here,\n"
			+ sbRefuse, "Switch to " + sbHere, "Exit");
		if (!sbGo) exit();
	}
	BranchSwitched = 1;
}

/* The images this run reads: the Prepared= stamp of Setup's ledger, "none"
 * without one. Stamped into this program's manifest, so a run is never
 * resumed on images Setup has written again.
 */
function PreparedStamp() {
	pstPath = DocFile("Prepared images ledger.txt");
	if (!File.exists(pstPath)) return "none";
	pstLines = split(File.openAsString(pstPath), "\n");
	pstOut = replace(pstLines[0], "\r", "");
	if (!startsWith(pstOut, "Prepared=")) return "none";
	pstOut = substring(pstOut, 9);
	return pstOut;
}

//The Prepared= stamp in a manifest's header line, "none" when it has none
function PreparedStampOf(meta) {
	psoAt = indexOf(meta, "Prepared=");
	if (psoAt < 0) return "none";
	psoOut = substring(meta, psoAt + 9);
	psoEnd = indexOf(psoOut, ",");
	if (psoEnd >= 0) psoOut = substring(psoOut, 0, psoEnd);
	return psoOut;
}

/* The Segmentation record's lines for the images this run read: what Setup's
 * prepared images step applied to them (Records/Prepared images record.txt) -
 * the flat-field correction, the alignment and its crop, the series joined,
 * what was left out.
 */
function PreparedRecordLines() {
	prlPath = DocFile("Prepared images record.txt");
	if (!File.exists(prlPath)) return "";
	prlOut = File.openAsString(prlPath);
	return prlOut;
}

/* WHERE THIS FIELD SITS ON THE CAMERA (the cell position map), stamped on the
 * current image from rel's line of Setup's ledger, whose key records the crop
 * and every shift the prepared images step applied (PreparedAdd):
 *   FluoroMAP.Field.CameraSize        "W,H", the image as opened, before the crop
 *   FluoroMAP.Field.Crop              "CropX,CropY", taken from each side
 *   FluoroMAP.Field.Shift.Channel<N>  "dx,dy" Translate moved ORIGINAL channel N
 *                                     by, for every channel 1..ChannelsDetected;
 *                                     a joined series one pair per acquisition,
 *                                     and a series aligned frame by frame one
 *                                     pair per frame, space-separated, in frame
 *                                     order. Whole pixels, or with Sub-pixel
 *                                     alignment to the thousandth (StampShift)
 * and, on a time series, the drift correction (Setup's drift step):
 *   FluoroMAP.Field.Drift             "Registered", "Partly registered" (some
 *                                     frames left unshifted, by the review or
 *                                     the search range's edge), "Not measured"
 *                                     or "Off"
 *   FluoroMAP.Field.DriftReference    "1", the frame every frame was matched
 *                                     to, on a registered or partly registered
 *                                     series; "" otherwise
 *   FluoroMAP.Field.DriftCrop         "L,T,R,B" its drift's crop took from each
 *                                     side, after the alignment's. With Sub-pixel
 *                                     alignment, the rest of SHOC's box for the
 *                                     series after the alignment's crop, which can
 *                                     be less than 0 on a side
 *   FluoroMAP.Field.DriftShift        "dx,dy" per frame, space-separated: the
 *                                     Translate each frame was moved by, whole
 *                                     pixels or to the thousandth (StampShift)
 *   FluoroMAP.Field.DriftUncorrected  the frames left unshifted on a partly
 *                                     registered series, their numbers in the
 *                                     series space-separated; "" otherwise
 * Every Duplicate copies them onto its crop [TESTED], so a cell file
 * carries them; channel N of a cell at x in the field sat at x + CropX - dx_N
 * on the camera, and on a registered or partly registered series
 * at x + CropX + L - dx_N in frame 1, and less that frame's drift shift (0 on
 * a frame left unshifted) in each later frame. An
 * image the ledger does not name keeps none. Returns 1 when stamped.
 */
function PreparedFieldStamp(pfsRel) {
	pfsKey = "";
	pfsPath = DocFile("Prepared images ledger.txt");
	if (File.exists(pfsPath)) {
		pfsLines = split(File.openAsString(pfsPath), "\n");
		for (pfs = 1; pfs < pfsLines.length; pfs++) {
			pfsOne = replace(pfsLines[pfs], "\r", "");
			pfsCut = indexOf(pfsOne, "\t");
			if (pfsCut < 1) continue;
			pfsAt = substring(pfsOne, 0, pfsCut);
			//Compared with its case: == between strings ignores case
			if (lengthOf(pfsAt) != lengthOf(pfsRel)) continue;
			if (startsWith(pfsAt, pfsRel)) pfsKey = substring(pfsOne, pfsCut + 1);
		}
	}
	if (pfsKey == "") {
		Property.set("FluoroMAP.Field.CameraSize", "");
		Property.set("FluoroMAP.Field.Crop", "");
		for (pfsN = 1; pfsN <= ChannelsDetected; pfsN++) Property.set("FluoroMAP.Field.Shift.Channel" + pfsN, "");
		Property.set("FluoroMAP.Field.Drift", "");
		Property.set("FluoroMAP.Field.DriftReference", "");
		Property.set("FluoroMAP.Field.DriftCrop", "");
		Property.set("FluoroMAP.Field.DriftShift", "");
		Property.set("FluoroMAP.Field.DriftUncorrected", "");
		return 0;
	}
	pfsCropX = 0;
	pfsCropY = 0;
	pfsDrift = "";
	pfsDriftCrop = "0,0,0,0";
	pfsDriftShift = "";
	pfsDriftLeft = "";
	pfsShift = newArray(ChannelsDetected);
	for (pfsN = 0; pfsN < ChannelsDetected; pfsN++) pfsShift[pfsN] = "";
	pfsSources = 0;
	//The image's frames: a series aligned frame by frame stamps a pair for each
	getDimensions(pfsW, pfsH, pfsC, pfsZ, pfsFrames);
	pfsParts = split(pfsKey, "|");
	for (pfs = 0; pfs < pfsParts.length; pfs++) {
		pfsPart = pfsParts[pfs];
		if (startsWith(pfsPart, "crop=")) {
			pfsXY = split(substring(pfsPart, 5), ",");
			pfsCropX = parseInt(pfsXY[0]);
			pfsCropY = parseInt(pfsXY[1]);
			continue;
		}
		/* The drift correction, "drift=Registered@<L,T,R,B>@<dx,dy per frame>",
		 * "drift=Partly registered@<L,T,R,B>@<dx,dy per frame>@<frames left>" or
		 * "drift=Not measured"
		 */
		if (startsWith(pfsPart, "drift=")) {
			pfsDr = split(substring(pfsPart, 6), "@");
			pfsDrift = pfsDr[0];
			if (pfsDr.length > 1) pfsDriftCrop = pfsDr[1];
			if (pfsDr.length > 2) pfsDriftShift = pfsDr[2];
			if (pfsDr.length > 3) pfsDriftLeft = pfsDr[3];
			continue;
		}
		/* A source, "<path>@<time>" then ":<channel>=<dx>,<dy>" per non-zero
		 * shift, or on a series aligned frame by frame
		 * ":<channel>t<frame>=<dx>,<dy>" (Setup's PreparedAdd): then a pair per
		 * frame of the image, a frame with no row at 0,0. Whole pixels, or from
		 * a Sub-pixel alignment decimals
		 */
		if (startsWith(pfsPart, "ff=")) continue;
		pfsAt = lastIndexOf(pfsPart, "@");
		if (pfsAt < 0) continue;
		pfsRows = split(substring(pfsPart, pfsAt + 1), ":");
		pfsPer = 0;
		for (pfsR = 1; pfsR < pfsRows.length; pfsR++) {
			if (indexOf(pfsRows[pfsR], "t") > 0) pfsPer = 1;
		}
		pfsSlots = 1;
		if (pfsPer == 1) pfsSlots = maxOf(1, pfsFrames);
		pfsDx = newArray(ChannelsDetected * pfsSlots);
		pfsDy = newArray(ChannelsDetected * pfsSlots);
		for (pfsR = 1; pfsR < pfsRows.length; pfsR++) {
			pfsEq = indexOf(pfsRows[pfsR], "=");
			if (pfsEq < 1) continue;
			pfsName = substring(pfsRows[pfsR], 0, pfsEq);
			pfsFr = 1;
			pfsTat = indexOf(pfsName, "t");
			if (pfsTat > 0) {
				pfsFr = parseInt(substring(pfsName, pfsTat + 1));
				pfsName = substring(pfsName, 0, pfsTat);
			}
			pfsCh = parseInt(pfsName);
			if (isNaN(pfsCh)) continue;
			if (isNaN(pfsFr)) continue;
			if (pfsCh < 1 || pfsCh > ChannelsDetected) continue;
			if (pfsFr < 1 || pfsFr > pfsSlots) continue;
			pfsXY = split(substring(pfsRows[pfsR], pfsEq + 1), ",");
			pfsDx[(pfsFr - 1) * ChannelsDetected + pfsCh - 1] = parseFloat(pfsXY[0]);
			pfsDy[(pfsFr - 1) * ChannelsDetected + pfsCh - 1] = parseFloat(pfsXY[1]);
		}
		for (pfsF = 0; pfsF < pfsSlots; pfsF++) {
			for (pfsN = 0; pfsN < ChannelsDetected; pfsN++) {
				pfsTx = StampShift(pfsDx[pfsF * ChannelsDetected + pfsN]);
				pfsTy = StampShift(pfsDy[pfsF * ChannelsDetected + pfsN]);
				if (pfsSources > 0) pfsShift[pfsN] = pfsShift[pfsN] + " ";
				pfsShift[pfsN] = pfsShift[pfsN] + pfsTx + "," + pfsTy;
			}
			pfsSources++;
		}
	}
	//The camera's size: the image, the alignment's crop from each side, and the drift's from each its own
	pfsDc = split(pfsDriftCrop, ",");
	pfsDcW = 0;
	pfsDcH = 0;
	if (pfsDc.length == 4) {
		pfsDcW = parseInt(pfsDc[0]) + parseInt(pfsDc[2]);
		pfsDcH = parseInt(pfsDc[1]) + parseInt(pfsDc[3]);
	}
	Property.set("FluoroMAP.Field.CameraSize", d2s(getWidth() + 2 * pfsCropX + pfsDcW, 0) + "," + d2s(getHeight() + 2 * pfsCropY + pfsDcH, 0));
	Property.set("FluoroMAP.Field.Crop", d2s(pfsCropX, 0) + "," + d2s(pfsCropY, 0));
	for (pfsN = 0; pfsN < ChannelsDetected; pfsN++) {
		pfsV = pfsShift[pfsN];
		if (pfsV == "") pfsV = "0,0";
		Property.set("FluoroMAP.Field.Shift.Channel" + (pfsN + 1), pfsV);
	}
	/* The drift correction, on a time series alone: Off where the key names
	 * none, which a series prepared with the row Off, or by an older Setup,
	 * carries
	 */
	getDimensions(pfsW, pfsH, pfsC, pfsZ, pfsT);
	pfsWord = "";
	if (pfsT > 1) {
		pfsWord = "Off";
		if (pfsDrift != "") pfsWord = pfsDrift;
	}
	pfsRef = "";
	pfsDcOut = "";
	pfsDsOut = "";
	pfsDlOut = "";
	pfsShifted = 0;
	if (pfsWord == "Registered") pfsShifted = 1;
	if (pfsWord == "Partly registered") {
		pfsShifted = 1;
		pfsDlOut = pfsDriftLeft;
	}
	if (pfsShifted == 1) {
		pfsRef = "1";
		pfsDcOut = pfsDriftCrop;
		//Each frame's pair as the alignment's are written: a Sub-pixel drift's 9 decimals to the thousandth
		pfsPairs = split(pfsDriftShift, " ");
		for (pfsP = 0; pfsP < pfsPairs.length; pfsP++) {
			pfsXY = split(pfsPairs[pfsP], ",");
			if (pfsXY.length != 2) continue;
			pfsTx = StampShift(parseFloat(pfsXY[0]));
			pfsTy = StampShift(parseFloat(pfsXY[1]));
			if (pfsP > 0) pfsDsOut = pfsDsOut + " ";
			pfsDsOut = pfsDsOut + pfsTx + "," + pfsTy;
		}
	}
	Property.set("FluoroMAP.Field.Drift", pfsWord);
	Property.set("FluoroMAP.Field.DriftReference", pfsRef);
	Property.set("FluoroMAP.Field.DriftCrop", pfsDcOut);
	Property.set("FluoroMAP.Field.DriftShift", pfsDsOut);
	Property.set("FluoroMAP.Field.DriftUncorrected", pfsDlOut);
	return 1;
}

/* A shift as a field stamp gives it: whole pixels as written before Sub-pixel
 * alignment, or a Sub-pixel shift to the thousandth, as it was moved, its
 * trailing zeros dropped ("0.4", "-1.25")
 */
function StampShift(ssV) {
	ssR = round(ssV * 1000) / 1000;
	if (ssR == round(ssR)) {
		ssOut = d2s(ssR, 0);
		return ssOut;
	}
	ssOut = d2s(ssR, 3);
	while (endsWith(ssOut, "0")) ssOut = substring(ssOut, 0, lengthOf(ssOut) - 1);
	return ssOut;
}


/////////////////////////// threshold tuning /////////////////////////////
/* The thresholding method window, the local thresholding
 * preview and Smart settings, run on this run's own images before the pass.
 */
/* THE THRESHOLDING CHANNEL, Image processing's first question
 * Which channel is thresholded to find each
 * outline; the object every selection is recorded as follows from what that
 * channel shows, as Setup's Channel type answers it (Cell separation's
 * ThresholdedObject).
 *
 * Offered: every included channel that is not brightfield, each named with what
 * it shows; with only one, the channel is not asked. Opens on the channel
 * chosen last, else the first that shows an object (FirstObjectChannel). The
 * answer is read back by position in the list it was offered, and written at
 * once with the thresholding settings (WriteThresholdSettings).
 *
 * ONE WINDOW FOR THE CHANNEL AND THE METHOD, ChannelChoice
 * in Thresholding windows.js: a button per channel offered at the top, one
 * chosen at a time, choosing one moving a preview of one of the run's prepared
 * images to that channel; the method buttons below, in place of a Continue
 * (ThresholdChannelWindow). So the method is asked here too, always, and kept
 * in ThresholdMethodPick for ChooseThresholdMethod, which applies it once the
 * thresholding begins.
 */
function AskThresholdingChannel() {
	atcCh = newArray(ChannelsDetected);
	atcShowsAll = newArray(ChannelsDetected);
	atcN = 0;
	for (atcI = 0; atcI < ChannelsDetected; atcI++) {
		if (ChannelUsed[atcI] != 1) continue;
		atcBright = ChannelIsBrightfield(atcI + 1);
		if (atcBright == 1) continue;
		//A lifetime map's pixels are lifetimes: objects come from intensity
		atcMap = ChannelIsLifetimeMap(atcI + 1);
		if (atcMap == 1) continue;
		atcToken = ChannelContent[atcI];
		atcShows = ChannelShowsLabel(atcToken);
		atcCh[atcN] = atcI + 1;
		atcShowsAll[atcN] = atcShows;
		atcN++;
	}
	if (atcN == 0) exit("Every included channel is brightfield or a lifetime map, so there is no channel to threshold.\n \n"
		+ "Include a fluorescence channel in Setup.");
	atcCh = Array.trim(atcCh, atcN);
	atcShowsAll = Array.trim(atcShowsAll, atcN);
	atcAt = -1;
	for (atcK = 0; atcK < atcN; atcK++) {
		if (atcCh[atcK] == CellMaskChannel) atcAt = atcK;
	}
	if (atcAt < 0) {
		atcFirst = FirstObjectChannel();
		for (atcK = 0; atcK < atcN; atcK++) {
			if (atcCh[atcK] == atcFirst) atcAt = atcK;
		}
	}
	if (atcAt < 0) atcAt = 0;
	atcAt = ThresholdChannelWindow(atcCh, atcShowsAll, atcAt);
	CellMaskChannel = atcCh[atcAt];
	ThresholdChannelAsked = 1;
	WriteThresholdSettings();
}

/* The thresholding channel and method window (ChannelChoice in Thresholding
 * windows.js) over a preview, returning the position in tcwCh of the channel
 * chosen and setting ThresholdMethodPick to TH_SMART, TH_MANUAL or TH_RESUME.
 * tcwCh holds the channels offered, tcwShows what each shows ("" for nothing
 * to say), tcwAt the position it opens on.
 *
 * The window is wide (60% of the screen at least) and centered across the top,
 * 8 px below ImageJ's main window; the method buttons sit in a box of their
 * own. With one channel offered there is no channel row and no preview: the
 * window is the method box alone.
 *
 * The preview (OpenChannelPreview) is shown with setBatchMode("show"), one
 * channel at a time in its color, and the script
 * places it under the window, as large as fits. With no preview the buttons
 * move nothing. The preview is hidden and closed before anything else
 * happens, the window closed (which stops the macro) included.
 *
 * A SEARCH THAT WAS INTERRUPTED IS OFFERED BACK, as a first button, the
 * default, named with the round it resumes at, and only while its journal
 * agrees with the config (GdJournalCheck). The journal's fingerprint carries
 * the channel, so each channel offered is tried: the one it agrees on is the
 * only channel the resume button can be pressed on. Choosing Smart settings
 * instead discards it.
 */
function ThresholdChannelWindow(tcwCh, tcwShows, tcwAt) {
	//The cell search's state, set up before its journal is read (CsSearch)
	CsSearch();
	tcwWas = CellMaskChannel;
	tcwResumeAt = -1;
	tcwResumeName = "";
	for (tcwK = 0; tcwK < tcwCh.length; tcwK++) {
		CellMaskChannel = tcwCh[tcwK];
		//A Nucleus channel's search is the nucleus step, always fresh (TuneNucleusPath): no cell search is offered back on it
		tcwNucCh = NucleusPath();
		if (tcwNucCh) continue;
		//Per channel: the cell search set up afresh before its journal is read
		CsSearch();
		tcwCan = GdJournalCheck();
		if (tcwCan) {
			tcwResumeAt = tcwK;
			tcwResumeName = TH_RESUME + d2s(GdResumeRound + 1, 0);
		}
	}
	CellMaskChannel = tcwWas;
	CsSearch();
	tcwSmartNote = "FluoroMAP tries a range of settings, and you pick the best outlines to refine from";
	tcwManualNote = "Type the settings yourself, then re-render to see them";
	tcwMethods = "{label: " + JsQuote(TH_SMART) + ", note: " + JsQuote(tcwSmartNote) + "}, "
		+ "{label: " + JsQuote(TH_MANUAL) + ", note: " + JsQuote(tcwManualNote) + "}";
	tcwResume = -1;
	if (tcwResumeAt >= 0) {
		tcwMethods = "{label: " + JsQuote(tcwResumeName) + ", note: ''}, " + tcwMethods;
		tcwResume = 0;
	}
	tcwMany = 0;
	if (tcwCh.length > 1) tcwMany = 1;
	tcwId = 0;
	tcwHave = 0;
	if (tcwMany == 1) tcwHave = OpenChannelPreview(tcwCh[tcwAt]);
	/* Shown here and placed by the script, under its window (spec.below): the
	 * script knows its own window's height and the usable screen
	 */
	if (tcwHave == 1) {
		selectImage("Channel preview");
		tcwId = getImageID();
		setBatchMode("show");
	}
	tcwRows = "";
	for (tcwK = 0; tcwK < tcwCh.length; tcwK++) {
		if (tcwMany == 0) continue;
		tcwC = 0;
		if (tcwHave == 1) tcwC = ActualChannel(tcwCh[tcwK]);
		//No dot for a channel left in its acquisition colors: there is no one
		//color to show
		tcwRgb = -1;
		if (ChannelColor[tcwCh[tcwK] - 1] != "Unchanged") tcwRgb = ColorRGB(ChannelColor[tcwCh[tcwK] - 1]);
		tcwLabel = JsQuote("Channel " + d2s(tcwCh[tcwK], 0));
		tcwShow = JsQuote(tcwShows[tcwK]);
		if (tcwRows != "") tcwRows = tcwRows + ", ";
		tcwRows = tcwRows + "{label: " + tcwLabel + ", shows: " + tcwShow
			+ ", c: " + d2s(tcwC, 0) + ", rgb: " + d2s(tcwRgb, 0) + "}";
	}
	/* Wide and centered across the top, 8 px below ImageJ's main window, by the
	 * script; the preview under it, as large as fits, as Setup's channel table
	 * puts its image
	 */
	tcwY = screenHeight * 0.12;
	if (MainWindowH > 0) tcwY = MainWindowH + 8;
	tcwQuestion = "Choose channel to use for thresholding";
	tcwMethodsTitle = "Choose thresholding method";
	tcwTitle = "Thresholding method";
	if (tcwMany == 1) tcwTitle = "Thresholding";
	tcwSpec = "{title: " + JsQuote(tcwTitle)
		+ ", question: " + JsQuote(tcwQuestion)
		+ ", channels: [" + tcwRows + "], chosen: " + d2s(tcwAt, 0)
		+ ", methodsTitle: " + JsQuote(tcwMethodsTitle)
		+ ", methods: [" + tcwMethods + "], resume: " + d2s(tcwResume, 0)
		+ ", resumeAt: " + d2s(tcwResumeAt, 0)
		+ ", image: " + d2s(tcwId, 0) + ", below: true, widthFrac: 0.6"
		+ ", x: 0, y: " + d2s(tcwY, 0) + ", center: true"
		+ ", scripted: " + JsQuote(ChannelScripted) + "}";
	tcwOut = GdWindowsCall("'' + ChannelChoice.show(" + tcwSpec + ");");
	/* A bare close() on the selected window, not close(title): close(title)
	 * reselects the image that was current [rulebook]. The operator may have
	 * closed the preview's window meanwhile.
	 */
	tcwOpen = 0;
	if (tcwHave == 1) tcwOpen = isOpen(tcwId);
	if (tcwOpen) {
		selectImage(tcwId);
		setBatchMode("hide");
		close();
	}
	if (tcwOut == "CANCEL") exit;
	if (tcwOut == "HEADLESS") exit("Choosing the thresholding channel and method needs a screen, and this ImageJ is running without one.");
	tcwLines = split(tcwOut, "\n");
	tcwButton = GetStoredParameter(tcwLines, "button");
	tcwV = GetStoredParameter(tcwLines, "channel");
	tcwPick = parseInt(tcwV);
	if (isNaN(tcwPick)) exit("The thresholding channel and method window gave an answer FluoroMAP cannot read:\n \n" + tcwOut);
	if (tcwPick < 0 || tcwPick >= tcwCh.length) exit("The thresholding channel and method window gave an answer FluoroMAP cannot read:\n \n" + tcwOut);
	/* Decided once, from the bound labels; the resume button only on the
	 * channel its journal agrees with, which the window also enforces
	 */
	ThresholdMethodPick = "";
	if (tcwButton == TH_SMART) ThresholdMethodPick = TH_SMART;
	if (tcwButton == TH_MANUAL) ThresholdMethodPick = TH_MANUAL;
	if (tcwResumeAt >= 0) {
		if (tcwPick == tcwResumeAt) {
			if (tcwButton == tcwResumeName) ThresholdMethodPick = TH_RESUME;
		}
	}
	if (ThresholdMethodPick == "") exit("The thresholding channel and method window gave an answer FluoroMAP cannot read:\n \n" + tcwOut);
	return tcwPick;
}

/* One of the images Setup prepared, at random, opened hidden as "Channel
 * preview" for the thresholding channel's window: the run has no manifest yet
 * when it is asked, so the list is Setup's ledger, which PreparedGate has
 * checked is all on disk. Opened as OpenField opens an image, without its
 * checks on the thresholding channel, which is not chosen yet; a series is
 * shown as its max projection over time, as the thresholding tunes on it
 * (TuneFieldOpen). An image that is a z stack, or lacks a channel offered, is
 * passed over.
 *
 * In the run's colors (ApplyChannelLuts) and each channel's own stretch
 * through the display gamma (StyleForAppraisal), then one channel at a time
 * ("color" mode), on tcpFirst. Returns 1 with it current, 0 when no image
 * would open.
 *
 * Leaves ResolveManifestEntry's globals set for the image it opened, as
 * NothingProcessedYet does; the pass resolves every entry again.
 */
function OpenChannelPreview(tcpFirst) {
	if (isOpen("Channel preview")) {
		selectImage("Channel preview");
		close();
	}
	tcpLedger = DocFile("Prepared images ledger.txt");
	if (!File.exists(tcpLedger)) return 0;
	tcpLines = split(File.openAsString(tcpLedger), "\n");
	tcpRel = newArray(tcpLines.length);
	tcpN = 0;
	for (tcpL = 1; tcpL < tcpLines.length; tcpL++) {
		tcpOne = replace(tcpLines[tcpL], "\r", "");
		tcpCut = indexOf(tcpOne, "\t");
		if (tcpCut < 1) continue;
		tcpRel[tcpN] = substring(tcpOne, 0, tcpCut);
		tcpN++;
	}
	if (tcpN == 0) return 0;
	//In a random order, the first that opens
	tcpKeys = newArray(tcpN);
	for (tcpK = 0; tcpK < tcpN; tcpK++) tcpKeys[tcpK] = random;
	tcpOrder = Array.rankPositions(tcpKeys);
	//A few tries, not the whole experiment: a preview is not worth a long wait
	tcpTries = tcpN;
	if (tcpTries > 5) tcpTries = 5;
	for (tcpK = 0; tcpK < tcpTries; tcpK++) {
		ResolveManifestEntry(tcpRel[tcpOrder[tcpK]]);
		if (!File.exists(path)) continue;
		OpenSource(path, SourceIsPipeline);
		rename("Channel preview");
		getDimensions(tcpW, tcpH, tcpC, tcpZ, tcpT);
		if (tcpZ > 1) {
			close();
			continue;
		}
		EnsureChannelLabels(ChannelsDetected);
		tcpAbsent = 0;
		for (tcpI = 0; tcpI < ChannelsDetected; tcpI++) {
			if (ChannelUsed[tcpI] != 1) continue;
			if (channelPosition[tcpI] < 1) tcpAbsent = 1;
		}
		if (tcpAbsent == 1) {
			close();
			continue;
		}
		if (tcpT > 1) {
			tcpSeries = getImageID();
			run("Z Project...", "projection=[Max Intensity]");
			//The newest image, not the current one [rulebook, getImageID() after a
			//command that makes an image]
			selectImage(nImages);
			ReapplyChannelLabels(ChannelsDetected);
			tcpProj = getImageID();
			selectImage(tcpSeries);
			close();
			selectImage(tcpProj);
			rename("Channel preview");
		}
		ApplyChannelLuts();
		StyleForAppraisal();
		getDimensions(tcpW, tcpH, tcpC, tcpZ, tcpT);
		if (tcpC > 1) {
			Stack.setDisplayMode("color");
			Stack.setChannel(ActualChannel(tcpFirst));
		}
		return 1;
	}
	return 0;
}

/* The label Setup's Channel type offers for an object token, "" for any other
 * kind. BYTE-IDENTICAL to both macro 3s' copies (verify.sh).
 */
function ObjectLabel(olToken) {
	if (olToken == "Cell") return "Whole cell";
	if (olToken == "Nucleus") return "Nucleus";
	if (olToken == "Other") return "Other";
	return "";
}

/* The label Setup's Channel type offers for a channel's token, as the
 * thresholding channel's buttons name it: by stain. ObjectLabel names the
 * object, and is the one the macro 3s share.
 */
function ChannelShowsLabel(cslToken) {
	if (cslToken == "Cell") return "Whole cell";
	if (cslToken == "Nucleus") return "Nucleus";
	if (cslToken == "Other") return "Other";
	return "";
}

/* True when the thresholding channel shows Nucleus (Setup's Channel type):
 * THE NUCLEUS PATH (the local threshold is ineffective on
 * nuclei next to the nucleus finder). Nothing is asked: the thresholding is
 * Nucleus smart settings on the thresholding channel (TuneNucleusPath),
 * whose threshold, split and smallest nucleus are the run's; the splitting
 * step's screen is not shown, its method the finder's own (SPLIT_NUCPATH); a
 * series is masked once (AskMaskMode); the mask is the finder's nuclei
 * (CellAreaProcessing), then the edge rule, Nuclei at the image edge on the
 * rounds and the preview, Exclude all edge objects to start with, every
 * nucleus touching the edge excluded (SpEdge), on Nucleus smart settings'
 * panels too (NfPanelEdge). Case-sensitive, as FirstCellChannel is: ==
 * between strings ignores case.
 */
function NucleusPath() {
	if (isNaN(CellMaskChannel)) return false;
	if (CellMaskChannel < 1) return false;
	if (CellMaskChannel > ChannelsDetected) return false;
	npTok = ChannelContent[CellMaskChannel - 1];
	if (lengthOf(npTok) != 7) return false;
	if (startsWith(npTok, "Nucleus")) return true;
	return false;
}

/* A RESUMED RUN KEEPS THE PATH ITS FIRST HALF WAS MASKED ON.
 * WriteThresholdSettings records the path as
 * ThresholdPath; when the thresholding channel's Channel type has moved
 * between paths since (Nucleus, anything else), the remaining images
 * would be masked by another chain, so the run stops, as it does for a
 * thresholding channel the config no longer holds. A config with no
 * ThresholdPath is not checked.
 */
function ThresholdPathGuard() {
	if (ThresholdPathStored == "") return;
	mpgNow = ThresholdPathName();
	if (mpgNow == ThresholdPathStored) return;
	exit("This run's first images were masked with the " + ThresholdPathStored + " settings, but the Channel type\n"
		+ "set in Setup for the thresholding channel now uses the " + mpgNow + " settings.\n \n"
		+ "Run Image processing again and choose Overwrite results.");
}

//The path's name, as ThresholdPath records it
function ThresholdPathName() {
	tpnOut = "cytoplasmic";
	if (NucleusPath()) tpnOut = "nucleus";
	return tpnOut;
}

/* 1 when config channel clmC's Channel type is a lifetime map, else 0: its
 * pixels are lifetimes, not intensity, so nothing that reads intensity is
 * offered it or measures it (ContentTokens). Read off ChannelContent, which
 * both macros that ask it hold from the config.
 */
function ChannelIsLifetimeMap(clmC) {
	if (clmC < 1) return 0;
	if (clmC > ChannelContent.length) return 0;
	clmTok = ChannelContent[clmC - 1];
	if (clmTok == "LifetimeMap") return 1;
	return 0;
}

function FirstObjectChannel() {
	for (focI = 0; focI < ChannelsDetected; focI++) {
		if (ChannelUsed[focI] != 1) continue;
		focBright = ChannelIsBrightfield(focI + 1);
		if (focBright == 1) continue;
		focMap = ChannelIsLifetimeMap(focI + 1);
		if (focMap != 1) return focI + 1;
	}
	return 0;
}

/* Patches the keys this macro owns for the thresholding - the channel and
 * every Cell* setting - through the segmentation block's ConfigPatch, which
 * leaves every other line as it was. Each value bare, as the config has always
 * held them: the Smart settings journal's fingerprint (GuidedPrint) is
 * formatted the same way, so a value read back after a crash prints as it was
 * written. What the outlines are drawn around is not written: Cell separation
 * reads it off the thresholding channel's Channel type as the config holds it
 * then.
 */
function WriteThresholdSettings() {
	wtsPatch = ThresholdSettings();
	//The path the masks are made on, for a resume to check (ThresholdPathGuard)
	wtsPath = ThresholdPathName();
	ThresholdPathStored = wtsPath;
	ConfigPatch(StoredParameters, wtsPatch);
}

/* The thresholding keys as WriteThresholdSettings patches them, and as this
 * program's trail entry carries them in its repeat settings
 * (WriteProcessingTrail): a key added here reaches both.
 */
function ThresholdSettings() {
	tsOut = "CellMaskChannel=" + CellMaskChannel + "\n";
	tsOut = tsOut + "CellBlockUm=" + CellBlockUm + "\n";
	tsOut = tsOut + "CellOffset=" + CellOffset + "\n";
	tsOut = tsOut + "CellGlobalPct=" + CellGlobalPct + "\n";
	tsOut = tsOut + "CellSeedLevel=" + CellSeedLevel + "\n";
	tsOut = tsOut + "CellCloseUm=" + CellCloseUm + "\n";
	tsOut = tsOut + "CellMedianPx=" + CellMedianPx + "\n";
	tsOut = tsOut + "CellHazeFrac=" + CellHazeFrac + "\n";
	tsOut = tsOut + "CellSizeUm2=" + CellSizeUm2 + "\n";
	tsOut = tsOut + "CellFillLevel=" + CellFillLevel + "\n";
	tsPath = ThresholdPathName();
	tsOut = tsOut + "ThresholdPath=" + tsPath + "\n";
	return tsOut;
}

/* Smart settings or manual, applied when thresholding begins. Smart is the
 * default and is where a new experiment should start; manual is the preview as
 * it always was. Either way the same preview opens, and Smart settings stays a
 * button on it.
 *
 * ASKED WITH THE CHANNEL, as the run's first question (ThresholdChannelWindow),
 * and kept in ThresholdMethodPick; this applies it, after
 * CsSearch has reset the search. Asked here only if it was not (a safety: both
 * of the main body's paths ask the channel before the thresholding). A resume
 * is checked against the journal again, since GdJournalCheck leaves the round
 * and the field the resume opens on.
 */
function ChooseThresholdMethod() {
	if (ThresholdMethodPick == "") AskThresholdingChannel();
	ctCanResume = GdJournalCheck();
	ThreshStartSmart = false;
	GdResume = false;
	if (ThresholdMethodPick == TH_SMART) ThreshStartSmart = true;
	if (ThresholdMethodPick == TH_RESUME) {
		if (!ctCanResume) exit("The unfinished Smart settings search no longer matches this\n"
			+ "experiment's settings, so it cannot be resumed.\n \n"
			+ "Run Image processing again and choose Smart settings.");
		ThreshStartSmart = true;
		GdResume = true;
	}
	//ThresholdFieldLoop reads it to open the journal's field first; not resuming, no field
	if (!GdResume) GdResumeImage = "";
}

/* THE THRESHOLDING, THEN HOW TOUCHING OBJECTS ARE SPLIT - THE SPLITTING STEP -
 * on a run with nothing processed (the main body), each posted on its row of
 * the step list, and the thresholding again whenever a segmentation window's
 * Return to thresholding asks (SpToThresh): its preview
 * opens on the settings as they are (ThreshReturn), and segmentation resumes
 * where it was left (SpResumeAt). Returns with both settled and batch mode on,
 * the splitting step's row still to post.
 */
function TuneSegmentation() {
	tgGo = true;
	while (tgGo) {
		StepsPostBefore(PSTEP_THRESH, "review", "");
		TuneThresholding();
		//No word for the preview: its Smart settings button may have been pressed
		tgWord = "";
		if (ThresholdMethodPick != TH_MANUAL) tgWord = "Smart settings";
		if (NucleusPath()) {
			if (ThresholdMethodPick != TH_MANUAL) tgWord = "Nucleus smart settings";
		}
		StepsPost(PSTEP_THRESH, "done", tgWord);
		StepsPostBefore(PSTEP_SPLIT, "review", "");
		TuneSplitting();
		tgGo = SpToThresh;
		if (tgGo) {
			SpToThresh = false;
			ThreshReturn = true;
			StepsPost(PSTEP_SPLIT, "waiting", "");
		}
	}
}

/* THE THRESHOLDING SETTINGS, judged on this run's own images. The method
 * window, then the preview
 * and Smart settings, on fields opened exactly as the pass opens them
 * (OpenField), so what is tuned is what is segmented. Returns when the
 * preview's Accept settings and continue is pressed; its Save and exit ends the
 * macro with nothing processed (CellVisualizerLoop).
 */
function TuneThresholding() {
	/* Nothing the run's earlier steps left is open: the preview's "exit and
	 * display" would put any hidden image on screen beside the field.
	 */
	close("*");
	if (NucleusPath()) {
		TuneNucleusPath();
		return;
	}
	/* The cell search, set up before anything reads its state: the method
	 * window offers its journal back, and the preview's brightness presses are
	 * the search's (GdBright*).
	 */
	CsSearch();
	/* BACK FROM SEGMENTATION (a Return to thresholding, ThreshReturn): the
	 * preview on the settings as they are, the method window's choice not
	 * applied again, so no Smart settings search starts unasked. It stays a
	 * button on the preview.
	 */
	if (ThreshReturn) {
		ThreshReturn = false;
		ThreshStartSmart = false;
		GdResume = false;
		GdResumeImage = "";
	} else {
		ChooseThresholdMethod();
	}
	/* Written before the preview, not only after it. Everything the operator
	 * just chose is what the preview is about to build from, and a session
	 * force-quit part way through a tuning loop otherwise loses those answers as
	 * well as the loop's.
	 */
	WriteThresholdSettings();
	ThresholdFieldLoop();
	if (FilesProcessed == 0) exit("None of this run's images could be opened for thresholding.\n \n"
		+ "Each one is missing a channel it needs, has no pixel size, or is\n"
		+ "too large for the memory ImageJ can use.");
	/* The preview left batch mode to show its picture. Back in it before the
	 * segmentation method and the pass, which open every image hidden (*Batch
	 * mode in macro 2*).
	 */
	setBatchMode(true);
}

/* THE NUCLEUS PATH'S THRESHOLDING (NucleusPath: the
 * finder is the run's primary thresholding, so it has its own screen and debug
 * walk). The Nucleus thresholding preview - the cell chain's preview and field
 * loop (ThresholdFieldLoop) on the finder's render (RenderNucleusMask) and its
 * six fields (NucPreviewSections) - after Nucleus smart settings (the
 * nucleus step on the thresholding channel) when the channel window's Smart
 * settings was pressed, at once for Manual. The step opens fields of its own,
 * so the preview's Smart settings leaves the preview for it (CellNav
 * NAV_SMART) and the preview opens again after, on the step's pick. Every run
 * starts the step fresh, as By nuclei's does, and no cell search is offered
 * back on a Nucleus channel (ThresholdChannelWindow).
 *
 * What the splitting step's screen would ask is settled here (NucPathDefaults):
 * the method is the finder's own split (SPLIT_NUCPATH); nuclei in the split
 * and the no-nucleus cleanup off; the edge rule Exclude all edge objects to
 * start with, which the rounds' and the preview's Nuclei at the image edge
 * can change (NucEdgeAt), so the record says what was done. The
 * smallest nucleus is the size cutoff (CellSizeUm2), which the pass, Cell
 * separation and Quality check gate at. Stops the macro when no image would
 * open, as the cell search does.
 */
function TuneNucleusPath() {
	NucPathDefaults();
	WriteSplitSettings();
	tnpSmart = true;
	if (ThresholdMethodPick == TH_MANUAL) tnpSmart = false;
	//No cell search starts inside the preview, nor resumes
	ThreshStartSmart = false;
	GdResume = false;
	GdResumeImage = "";
	tnpGo = true;
	while (tnpGo) {
		if (tnpSmart) {
			ntBack = NucleusStep();
			if (NfFieldsOpened == 0) exit("None of this run's images could be opened for thresholding.\n \n"
				+ "Each one is missing a channel it needs, has no pixel size, or is\n"
				+ "too large for the memory ImageJ can use.");
		}
		CellSizeUm2 = NfMinUm2();
		WriteThresholdSettings();
		//The preview's brightness presses are the cell search's (GdBright*), as on the cell path
		CsSearch();
		CellNav = NAV_REMAIN;
		ThresholdFieldLoop();
		if (FilesProcessed == 0) exit("None of this run's images could be opened for thresholding.\n \n"
			+ "Each one is missing a channel it needs, has no pixel size, or is\n"
			+ "too large for the memory ImageJ can use.");
		tnpGo = false;
		if (CellNav == NAV_SMART) {
			tnpGo = true;
			tnpSmart = true;
		}
	}
	CellSizeUm2 = NfMinUm2();
	WriteThresholdSettings();
	WriteSplitSettings();
	setBatchMode(true);
}

/* The nucleus path's splitting keys at the start of every run: the finder's
 * own split on the thresholding channel, nuclei in the split and the
 * no-nucleus cleanup off, and Exclude all edge objects, what the default does
 * for nuclei. Not read from the config: as the method sheets open on their
 * defaults, so does Nuclei at the image edge, and the run's screens carry the
 * operator's choice from there. A resumed run never comes here: it keeps the
 * config's.
 */
function NucPathDefaults() {
	SplitNucChannel = CellMaskChannel;
	SplitMethod = SPLIT_NUCPATH;
	SplitKeepNoNucleus = 1;
	SplitEdge = SPLIT_EDGE_REMOVE;
}

/* NUCLEI AT THE IMAGE EDGE, THE NUCLEUS PATH'S EDGE CHOICE. A dropdown on
 * Nucleus smart settings' rounds (NfPaintedFields, read by
 * GuidedPaintedRead) and on the Nucleus thresholding preview
 * (NucPreviewSections, read by NucPreviewRead), into SplitEdge, which the
 * panels, the preview's render, the pass and the record all read. Its items
 * are the method screen's words, two of its three: SpEdge judges a nucleus by
 * any touch, so Exclude only cut off objects would exclude the same nuclei as
 * Exclude all edge objects. Index 0 is Exclude all edge objects, 1 Keep all
 * edge objects.
 */
function NucEdgeAt() {
	if (SplitEdge == SPLIT_EDGE_KEEP) return 1;
	return 0;
}

//A window's index into SplitEdge, true when it moved; anything but 0 or 1 leaves it
function NucEdgeFrom(nefV) {
	nefN = parseInt(nefV);
	if (isNaN(nefN)) return false;
	nefWant = "";
	if (nefN == 0) nefWant = SPLIT_EDGE_REMOVE;
	if (nefN == 1) nefWant = SPLIT_EDGE_KEEP;
	if (nefWant == "") return false;
	if (nefWant == SplitEdge) return false;
	SplitEdge = nefWant;
	return true;
}

//The preview's dropdown row (ThresholdPreview's rows with items), answered as edge=
function NucEdgeRow() {
	nerAt = NucEdgeAt();
	nerOut = "{label: " + JsQuote(NUC_EDGE_LABEL) + ", key: 'edge', items: " + JsStrings(NUC_EDGE_ITEMS)
		+ ", index: " + d2s(nerAt, 0) + "}";
	return nerOut;
}

/* The round's dropdown (FieldRound's choice), answered as edge=. It applies
 * from the next round, so Accept is refused while it differs from what the
 * panels were drawn with.
 */
function NucEdgeChoice() {
	necAt = NucEdgeAt();
	necMoved = NUC_EDGE_LABEL + " changed: press " + GD_REFINE + " to see it before accepting.";
	necOut = "choice: {key: 'edge', label: " + JsQuote(NUC_EDGE_LABEL) + ", items: " + JsStrings(NUC_EDGE_ITEMS)
		+ ", index: " + d2s(necAt, 0) + ", moved: " + JsQuote(necMoved) + "}";
	return necOut;
}


/* The channel table's colors on the field just opened, so the thresholding
 * preview, the size discs and every Smart settings screen show the cell marker
 * in the color chosen for it. Each of those duplicates "CellRaw"
 * from this image, and Duplicate and Concatenate carry a LUT through [rulebook].
 *
 * The table recolors only the representative image; a field is reopened from
 * disk here with its acquisition colors, which is what every screen showed
 * before this.
 *
 * The slot is mapped through PlaneChannel, as StyleForAppraisal maps it, so a
 * compacted file colors the channel it holds. "Unchanged" applies nothing, as
 * in macro 2's ApplyChannelLuts. Display only: a color ramp does not invert, so
 * no threshold reads it.
 */
function ApplyChosenColors() {
	getDimensions(accW, accH, accC, accZ, accT);
	Stack.getPosition(accC0, accZ0, accT0);
	for (accI = 1; accI <= accC; accI++) {
		//Stack.setChannel clamps on a single-image window
		if (accC > 1) Stack.setChannel(accI);
		accCh = PlaneChannel(accI);
		if (accCh < 1 || accCh > ChannelColor.length) continue;
		if (ChannelColor[accCh - 1] == "Unchanged") continue;
		ApplyNamedLut(ChannelColor[accCh - 1]);
	}
	if (accC > 1) Stack.setChannel(accC0);
}

/* The fields thresholding is tuned on: this run's images, one at a time, each
 * through the preview (and Smart settings inside it) until the operator
 * accepts, saves and exits, or asks for another image.
 */
function ThresholdFieldLoop() {
	FilesProcessed = 0;
	//A new tuning pass starts without Smart settings: one left mid-search on the last
	//image of an earlier pass would otherwise resume here unasked.
	GdActive = false;
	//...unless the operator chose it on the way in (ChooseThresholdMethod). Then
	//the first image opens straight into it, with no manual render first.
	if (ThreshStartSmart) {
		GdActive = true;
		GdStart = true;
		ThreshStartSmart = false;
	}
	/* Every candidate image is collected first, then shown in a random order.
	 *
	 * Walking folders then files in acquisition order would show an operator
	 * tuning a threshold condition 1 image 1, then condition 1 image 2, and
	 * reach the rest only by sitting through everything in between. A setting
	 * chosen that way is chosen against one corner of the
	 * experiment - and the corner it is chosen against is always the same one.
	 *
	 * deliberately not recorded, unlike the manifests. A manifest is resumable
	 * and has to reproduce its order, which is why it carries a seed. This is a
	 * tuning pass the operator leaves whenever they are satisfied, so there is
	 * nothing to resume and a fresh order every time is the point.
	 *
	 * THE FIELDS ARE THIS RUN'S IMAGES: the manifest's entries, so
	 * an image Setup's saturation check or the alignment's outlier review set aside is
	 * never served, each opened as the pass will open it (TuneFieldOpen).
	 */
	tfN = RelPaths.length;
	if (tfN == 0) return;
	//The manifests' shuffle idiom - random keys ranked into an order - with no
	//seed, because nothing resumes this.
	tfKeys = newArray(tfN);
	for (tf = 0; tf < tfN; tf++) tfKeys[tf] = random;
	tfOrder = Array.rankPositions(tfKeys);
	/* A resumed Smart settings search opens on the field it was interrupted on,
	 * when that image is still in the run; the rest keep their random order.
	 * Not found, the search resumes on whatever opens first (GdJournalLoad).
	 */
	if (GdResumeImage != "") {
		for (tf = 0; tf < tfN; tf++) {
			tfThis = FilePath + RelPaths[tfOrder[tf]];
			if (tfThis == GdResumeImage) {
				tfSwap = tfOrder[0];
				tfOrder[0] = tfOrder[tf];
				tfOrder[tf] = tfSwap;
			}
		}
	}
	//The list in this order, for View many images to draw its fields from
	CsFieldPaths = newArray(tfN);
	for (tf = 0; tf < tfN; tf++) CsFieldPaths[tf] = FilePath + RelPaths[tfOrder[tf]];
	CsManyAt = 0;

	/* THE LIST WRAPS (reaching the end must not drop the
	 * operator out of thresholding). After the last field the first opens again,
	 * in the same order, for as long as the preview asks for another image. The
	 * loop ends when the preview leaves for good - Accept settings and continue
	 * returns here, Save and exit ends the macro inside it - or when a whole
	 * round of the list has failed to open.
	 */
	tf = 0;
	tfMore = true;
	tfFailed = 0;
	//The places in the order that would not open, counted out of a run of rounds of one panel (GdLoneSkip)
	tfBad = newArray(tfN);
	while (tfMore) {
		tfPos = tf % tfN;
		tfPath = CsFieldPaths[tfPos];
		//A field chosen in View many images opens next, out of turn; the random
		//order resumes after it, where it left off
		if (CsNextPath != "") {
			tfPath = CsNextPath;
			CsNextPath = "";
			tfPos = -1;
		} else {
			tf = tf + 1;
		}
		//Once only: the resume is spent on the first image opened (GdJournalLoad reads
		//the journal's own again)
		GdResumeImage = "";
		CsImagePath = tfPath;
		//Hidden until it is ready to be looked at
		setBatchMode(true);
		tfSkip = TuneFieldOpen(tfPath);
		if (tfSkip != "") {
			//Not tuned on, as the pass will not segment it
			if (tfPos >= 0) tfBad[tfPos] = 1;
			tfFailed = tfFailed + 1;
			if (tfFailed >= tfN) tfMore = false;
		} else {
			tfFailed = 0;
			//The fields that open, for the rounds of one panel SmartSettings hands on
			tfOpen = tfN;
			for (tfI = 0; tfI < tfN; tfI++) tfOpen = tfOpen - tfBad[tfI];
			CsFieldsOpen = tfOpen;
			//The channel table's colors, which a field reopened from disk lacks
			ApplyChosenColors();
			/* Safe before the preview: its mask chain calls resetMinAndMax before
			 * every conversion and ends in setThreshold, not an auto-threshold, so
			 * the segmentation it shows cannot read the display range set here.
			 */
			StyleForAppraisal();
			//Separable channels, not a merge
			getDimensions(dmW, dmH, dmC, dmZ, dmT);
			if (dmC > 1) Stack.setDisplayMode("color");
			FilesProcessed = FilesProcessed + 1;
			run("Select None");
			/* The preview is one entry point that runs its own prompt loop and
			 * returns when the operator moves on to the next image.
			 */
			CellVisualizer();
			close("*");
			//Another image is CellNav left at NAV_REMAIN; anything else stops
			if (CellNav != NAV_REMAIN) tfMore = false;
		}
	}
}

/* One field for thresholding, opened exactly as the pass opens it (OpenField)
 * and left current and hidden as "Original Image". Returns "" or the reason the
 * pass would skip it, with nothing left open.
 *
 * A SERIES IS SHOWN AS ITS MAX PROJECTION over time, which is what the
 * projection route masks (CellAreaProcessingSeries); the per-frame route cuts
 * every frame at the same settings. Z Project destroys the slice labels
 * [TESTED], so they are put back before the chain takes its channel by label.
 */
function TuneFieldOpen(tfoPath) {
	tfoRel = substring(tfoPath, lengthOf(FilePath));
	tfoSkip = OpenField(tfoRel);
	if (tfoSkip != "") return tfoSkip;
	selectImage("Original Image");
	getDimensions(tfoW, tfoH, tfoC, tfoZ, tfoT);
	if (tfoT > 1) {
		run("Z Project...", "projection=[Max Intensity]");
		rename("TuneProjected");
		ReapplyChannelLabels(ChannelsDetected);
		selectImage("Original Image");
		close();
		selectImage("TuneProjected");
		rename("Original Image");
	}
	return "";
}

/* The thresholded outline, as an overlay entry on the image it outlines: a 2 px
 * yellow stroke round the mask's foreground.
 *
 * AN OUTLINE, NOT A FILL. Two arguments to addSelection draw a stroke; three take
 * a fill color and would paint the cells solid, covering the pixels being judged.
 *
 * Create Selection on a mask selects the FOREGROUND. Backwards it would outline
 * everything except the cells, and at 2 px on a black field that still reads as an
 * outline. On a mask with no foreground it leaves no selection [TESTED], so an
 * emptied field gets no outline rather than an error.
 *
 * THE SIZES ARE ASSERTED FIRST. Restore Selection silently CENTRES an ROI that does
 * not fit [TESTED], which would draw the outline in the wrong place.
 *
 * Leaves both images with no selection. The thresholding preview's alone: Cell
 * separation's paint screen outlines each object in a colour of its own
 * (DrawCellColourOutlines there).
 */
function DrawCellOutline(dcoMask, dcoTarget) {
	selectImage(dcoMask);
	run("Select None");
	dcoMaskW = getWidth();
	dcoMaskH = getHeight();
	selectImage(dcoTarget);
	run("Select None");
	dcoFits = false;
	if (getWidth() == dcoMaskW) {
		if (getHeight() == dcoMaskH) dcoFits = true;
	}
	if (!dcoFits) exit("The mask is not the size of the image its outline is drawn on.");
	selectImage(dcoMask);
	run("Create Selection");
	if (selectionType() >= 0) {
		selectImage(dcoTarget);
		run("Restore Selection");
		Overlay.addSelection("yellow", 2);
		run("Select None");
	}
	selectImage(dcoMask);
	run("Select None");
}

/* The local thresholding preview's picture: where
 * PlaceAppraisalImage puts it, but its top 8 px under ImageJ's main window
 * rather than under the top band the debug walk's step window takes, so the
 * preview's window sits beside it with their tops level (PreviewScreen's
 * beside). Unmeasured, PreviewTop's. Acts on the current image.
 */
function PlacePreviewImage() {
	ppiX = 860;
	if (ppiX > screenWidth * 0.5) ppiX = screenWidth * 0.5;
	ppiW = screenWidth - ppiX - 20;
	ppiY = PreviewTop();
	if (MainWindowH > 0) ppiY = MainWindowH + 8;
	ppiH = screenHeight * 0.97 - ppiY;
	setLocation(ppiX, ppiY, ppiW, ppiH);
}

/* The current image's LUT in grey (the thresholding and
 * segmentation previews' outlines judged on a grey picture): each entry the
 * brightest of its red, green and blue, so the display range and the display
 * gamma's curve stay as they were and only the hue goes. A display change on
 * the window shown: no pixel and no saved file is touched. An RGB has no LUT
 * and is left alone. Thresholding windows.js greys the painted rounds' and
 * View many images' pictures the same way (FieldView.field).
 */
function PreviewGrey() {
	if (bitDepth() == 24) return;
	getLut(pgR, pgG, pgB);
	for (pgI = 0; pgI < 256; pgI++) {
		pgV = maxOf(pgR[pgI], maxOf(pgG[pgI], pgB[pgI]));
		pgR[pgI] = pgV;
		pgG[pgI] = pgV;
		pgB[pgI] = pgV;
	}
	getMinAndMax(pgLo, pgHi);
	setLut(pgR, pgG, pgB);
	setMinAndMax(pgLo, pgHi);
}

/* The painted windows' object colours, Shared scripts/Label colours.groovy,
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
 * Hand-duplicated here and in Cell separation, BYTE-IDENTICAL. Change one, change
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


/*
The below functions assist in finding correct experimental parameters: the local
thresholding preview.

It is a Prep function followed by a Loop function. The Loop renders at the top of
each pass, so the first render uses the stored value and every later one uses the
value just entered, with one copy of the render code.
*/

/////////////////////////// local thresholding preview /////////////////////////////
/* This replaced the cell area finder and the cell contrast finder, and the merge
 * is the point rather than a tidy-up. Those two tuned different halves of one
 * mask and neither of them showed it whole: the area finder varied the size gate
 * on a mask built at a contrast it could not change, and the contrast finder
 * varied a stretch on a mask whose size gate it did not apply. An operator could
 * leave both satisfied and still have a combination neither screen had rendered.
 *
 * The mask is a local threshold, not a global one. A global chain asks one
 * question of the whole frame - "is this pixel brighter than X" - and one X
 * cannot serve a saturated perinuclear region and the tip of a process at the
 * same time. Set it high enough to exclude background haze and the thin
 * processes vanish; low enough to keep them and the haze arrives. This chain
 * asks instead "is this pixel brighter than its own surroundings", which is a
 * question with a different answer in every part of the frame.
 *
 * Chosen and tuned on real cells by testing, not reasoned:
 *   46  the local threshold beat four other families, including every global
 *       auto-threshold method ImageJ offers
 *   47  block, offset, closing and median tuned one at a time; offset and median
 *       turned out inert, block and closing live
 *   48  ten fields, and the settings are flat over about a third either side -
 *       which is why this screen asks for judgement rather than precision
 *
 * The pass's CellAreaProcessing renders with these same four stages, so the
 * preview cannot segment differently from the run.
 */
//Prep: isolate the channel. The mask is rebuilt inside the loop, since every
//parameter this screen offers changes it.

function CellVisualizer() {
	selectImage("Original Image");
	run("Select None");
	/* Built hidden. Every render below runs a dozen operations - blur,
	 * conversion, subtraction, threshold, closing, fill, median, particle
	 * analysis - and each one repaints a visible window. Batch mode is not
	 * exited here: the loop re-enters it per render and exits once per pass,
	 * immediately before showing the result.
	 */
	setBatchMode(true);
	/* By the channel's LABEL, not its slot. A converted TIFF is compacted to the
	 * included channels (CompactToUsedChannels): with channel 1 left out, config
	 * channel 2 sits in slot 1, and a slot number would duplicate the wrong
	 * channel. OpenField ran EnsureChannelLabels, so ActualChannel maps both a
	 * TIFF and a raw import, where slot c is channel c.
	 */
	cvSlot = ActualChannel(CellMaskChannel);
	run("Duplicate...", "duplicate channels=" + cvSlot);
	rename("CellRaw");    //rename before close, so the surviving
	close("Original Image");          //window is identified by name not focus
	selectImage("CellRaw");
	/* ⚠ There is no background subtraction on this window. A rolling ball here was
	 * measured as doing nothing for the mask; the noise equalisation that does
	 * the work is in CellPreprocess, inside the render loop. "CellRaw" is
	 * therefore the raw channel, and the appraisal image is raw pixels
	 * auto-stretched.
	 */
	/* the pipeline'S own auto-stretch, not run("Enhance Contrast", "saturated=X").
	 * Enhance Contrast takes its range from fixed percentiles, so on an image
	 * dominated by one enormous background peak the percentile lands inside that
	 * peak and everything above it compresses to nothing - which on a field of a
	 * few cells against black is the normal case, not the edge case. The image
	 * still renders, so the failure is silent and the operator judges a boundary
	 * they cannot see. autoBrightnessContrast replicates ImageJ's B&C "Auto"
	 * button instead: it suppresses the dominant bin first, then walks inward.
	 *
	 * display range only, and safe to leave on for the whole session: every
	 * conversion in the render below is preceded by resetMinAndMax(), so nothing
	 * in the mask chain can read what is set here. Done once in prep rather than
	 * per pass - the pixels never change, only the mask drawn over them.
	 */
	StyleForAppraisal();
	//A new field: its own range is read afresh by the first PreviewStyle
	CellViewSet = false;
	Checkpoint = false;
	CellVisualizerLoop();
}

/* One render of the cell mask at the current settings. Reads "CellRaw",
 * writes "CellArea" - the final mask, after the size gate. Leaves batch mode ON
 * and the mask hidden; the caller decides what is shown.
 *
 * A function so that the preview and Smart settings build their outlines
 * with ONE copy of the chain. Smart settings sets the Cell* globals to a candidate,
 * calls this, and reads the results - it never carries a chain of its own, so a Smart
 * settings outline is exactly what this screen, and macro 2, would draw.
 *
 * Results go out through file-scope vars, because a function cannot write an
 * enclosing scalar [rulebook]:
 *   RenderPct    foreground % BEFORE the size gate - Smart settings' GdOutPct
 *   RenderCal    false when the image has no spatial calibration
 *   RenderPw     pixel width, for Smart settings' pixel-level identity of a setting
 * CellSize is set here too, and read by the size disc.
 */
var RenderPct = 0;
var RenderCal = true;
var RenderPw = 1;
var RenderPh = 1;
var RenderKeepHaze = false;

function RenderCellMask() {
	RenderDifference();
	RenderThreshold();
	RenderClosing();
	RenderFinish();
}

/* The four stages of the render, in order. Split so Smart settings
 * can re-run the end of the chain without the rest: the brightness floor acts only
 * after the closing, so every floor value for one setting shares stages 1-3.
 * Called in sequence they are exactly the chain that was one function - every
 * line moved verbatim - and RenderCellMask is still the only way the preview
 * renders. The pixel size and calibration pass between stages through RenderPw,
 * RenderPh and RenderCal, since a function cannot write an enclosing scalar.
 *
 *   RenderDifference  "CellRaw" in, the 32-bit difference image out, as
 *                     "CellArea"; CellPrep kept when the floor will need it
 *   RenderThreshold   the threshold, denoise and peak; CellBase kept likewise
 *   RenderClosing     the closing, merged back
 *   RenderFinish      the brightness floor on what the closing added, which
 *                     ends the one step the operator sees as Bridge pixels;
 *                     bounded fill, median, the coverage and the size gate
 *
 * RenderKeepHaze keeps CellPrep and CellBase even with the floor off, for a
 * caller that will run RenderFinish again at other floors. CellHazeGate closes
 * both on every path, so such a caller keeps its own copies.
 */
function RenderDifference() {
	//Both, and both are no-ops on the first pass. Only one exists at a time,
	//but which one depends on the mode chosen last pass - so closing only the
	//one this pass will build leaves the other behind, and "exit and display"
	//would then put a stale render on screen beside the new one.
	close("CellArea");
	selectImage("CellRaw");
	/* Last pass'S overlay, and this is load-bearing. Both the cell outline
	 * and the size marker are overlays on this window, and Select None below
	 * does not touch an overlay - so without this they accumulate one set per
	 * pass and the operator ends up judging a boundary drawn from settings
	 * they have already changed.
	 *
	 * It also has to run before the Duplicate below: Duplicate carries an
	 * overlay onto the copy, and the copy is what gets thresholded.
	 */
	Overlay.remove;
	//Before the duplicate, not after. The reference oval drawn at the bottom
	//of the previous pass is still on this window, and Duplicate crops to the
	//Bounding box of an active selection - so the second pass would silently
	//render a mask of a circle in the middle of the field.
	run("Select None");
	setBatchMode(true);
	run("Duplicate...", "duplicate");
	rename("CellArea");

	/* Sizes in microns, converted here against this image's own calibration.
	 * An uncalibrated image reports 1 pixel/pixel, which would read every
	 * micron below as a pixel and put the block roughly 12x too small - so it
	 * is caught and reported in the dialog rather than segmented.
	 */
	getPixelSize(cvUnit, cvPw, cvPh);
	//"pixels" is the form ImageJ reports [TESTED, rulebook]; both are tested
	cvCal = true;
	if (cvUnit == "pixel") cvCal = false;
	if (cvUnit == "pixels") cvCal = false;
	if (cvUnit == "") cvCal = false;
	if (cvPw <= 0) { cvCal = false; cvPw = 1; }
	if (cvPh <= 0) cvPh = 1;
	/* The pixel area is derived per render, from the micron key, and is not
	 * stored anywhere. The config carries CellSizeUm2 only: a pixel area is
	 * correct solely at the pixel size it was computed at, so storing one
	 * makes a config silently wrong on a different objective.
	 */
	cvPxArea = cvPw * cvPh;
	CellSize = round(CellSizeUm2 / cvPxArea);
	if (CellSize < 1) CellSize = 1;

	cvBlockPx = CellBlockUm / cvPw;
	if (cvBlockPx < 3) cvBlockPx = 3;
	/* ⚠ the sigma is opencv'S conversion from the block and it is not a free
	 * choice. adaptiveThr [Weighted mean] implements ADAPTIVE_THRESH_GAUSSIAN_C,
	 * which derives the blur width this way. Testing scored this formula
	 * against that plugin at Dice 0.993 and a hand-picked block/2 - a
	 * convention chosen by reasoning rather than measured - at 0.808, with
	 * 29% spurious foreground. Do not substitute a rounder number.
	 */
	cvSigma = 0.3 * ((cvBlockPx - 1) * 0.5 - 1) + 0.8;
	if (cvSigma < 0.5) cvSigma = 0.5;
	//No conversion: already a pixel radius, and a rank filter cannot take
	//anything else.
	cvMedPx   = CellMedianPx;

	//A mild denoise before the local mean, and the one remaining constant
	//held in pixels: it is a sensor-noise scale, not a cell-structure scale.
	selectImage("CellArea");
	run("Select None");
	//Noise equalisation - see the block above CellPreprocess. Unconditional.
	CellPreprocess();
	StepPause("Noise equalisation", "CellArea");
	/* The brightness floor has to read the preprocessed intensity, and the next line
	 * destroys it - "CellArea" becomes a mask from here on. Kept only when the
	 * floor will actually run; CellHazeGate closes it on every path, including
	 * the ones that do nothing, or "exit and display" would reveal it.
	 */
	if (CellHazeFrac > 0 || RenderKeepHaze) {
		run("Duplicate...", "title=CellPrep");
		selectImage("CellArea");
		run("Select None");
	}
	run("Gaussian Blur...", "sigma=1.5");
	StepPause("Noise blur", "CellArea");

	/* ---- the local threshold ------------------------------------------
	 * A Gaussian blur IS a weighted local mean, so blurring a copy at the
	 * block scale gives every pixel the average brightness of its own
	 * neighbourhood. Subtracting that leaves how far each pixel stands above
	 * its own local background, and thresholding the difference is the
	 * adaptive decision.
	 *
	 * 32-bit before the subtraction, and this is not optional: the difference
	 * is signed, and Subtract on an integer image clamps at 0, so every pixel
	 * below its local mean would collapse onto a floor that is not there and
	 * CellOffset would be thresholding against it.
	 *
	 * resetMinAndMax before the conversion. Nothing here depends on the
	 * display range and this is what keeps it that way - a narrowing
	 * conversion scales by whatever range is current [TESTED], and
	 * this window has been through Subtract Background and a blur.
	 */
	selectImage("CellArea");
	run("Select None");
	/* One word, no space. This is an option string, and a value containing a
	 * space needs brackets or the parser takes only the first word - "title=
	 * Local mean" names the window "Local", and every close() and
	 * imageCalculator() below that asked for "Local mean" would silently miss
	 * it. A title with no space cannot be got wrong. (The renames elsewhere
	 * in this function are plain string arguments, not option strings, so
	 * "CellArea" is safe there.)
	 */
	run("Duplicate...", "title=LocalMean");
	resetMinAndMax();
	run("32-bit");
	run("Select None");
	run("Gaussian Blur...", "sigma=" + d2s(cvSigma, 4));
	StepPause("Local mean (Detail size)", "LocalMean");

	selectImage("CellArea");
	run("Select None");
	resetMinAndMax();
	run("32-bit");
	imageCalculator("Subtract", "CellArea", "LocalMean");
	close("LocalMean");

	selectImage("CellArea");
	run("Select None");
	StepPause("Brightness above local mean", "CellArea");
	selectImage("CellArea");
	run("Select None");
	RenderPw = cvPw;
	RenderPh = cvPh;
	RenderCal = cvCal;
}

function RenderThreshold() {
	cvPw = RenderPw;
	cvPh = RenderPh;
	/* The seeded gate's copy of the difference image, taken from the image this
	 * stage is about to threshold. Here and not in RenderDifference: Smart
	 * settings restores a difference master and runs this stage again for each
	 * candidate, and a copy made upstream would be gone after the first.
	 * CellSeedGate closes it on every path.
	 */
	if (CellSeedLevel > 0) {
		rtSrc = getImageID();
		run("Select None");
		run("Duplicate...", "title=CellDiff");
		selectImage(rtSrc);
	}
	setThreshold(CellOffset, 1e30);
	run("Convert to Mask");
	run("Grays");   //the other masks in this pipeline do this; without it the
	                //mask carries an inverting LUT into everything downstream
	StepPause("Local intensity threshold", "CellArea");
	//Before anything is added or bridged - see CellSeedGate
	CellSeedGate();
	StepPause("Seeded speckle removal", "CellArea");
	//experimental, a no-op unless the box is ticked. Before the repairs, so
	//what it adds is joined to the cell by the closing rather than left an
	//island - and so the brightness floor treats it as base rather than as an
	//addition it could then delete.
	CellGlobalCut();
	StepPause("Global intensity", "CellArea");

	/* The snapshot the brightness floor is measured against - everything the
	 * repairs are about to add is base-versus-this. Taken only when the
	 * floor will actually run; CellHazeGate closes it on every path,
	 * including the ones that do nothing, or exit and display reveals it.
	 */
	if (CellHazeFrac > 0 || RenderKeepHaze) {
		run("Select None");
		run("Duplicate...", "title=CellBase");
		selectImage("CellArea");
		run("Select None");
	}

}

function RenderClosing() {
	cvPw = RenderPw;
	/* ---- the repairs -------------------------------------------------------
	 * The closing fills the lace interior. Its failure mode is percolation - it
	 * bridges anything closer than twice its radius, background specks included -
	 * and the seeded gate above is what holds that off: with the gate on, no
	 * background speck reaches this stage to be bridged. If the frame floods with
	 * the gate off, turn the gate on (Seed strength) before lowering this.
	 *
	 * Maximum-then-Minimum rather than Close-, whose iteration count comes from
	 * Binary Options.
	 */
	cvGapPx = round(CellCloseUm / cvPw);
	//No space in an option-string title - the parser takes only the first word,
	//and every close() and imageCalculator() below would miss the window.
	selectImage("CellArea");
	run("Select None");
	run("Duplicate...", "title=CellGap");
	run("Select None");
	if (cvGapPx > 0) {
		run("Maximum...", "radius=" + cvGapPx);
		run("Minimum...", "radius=" + cvGapPx);
	}
	/* Back into the mask rather than replacing it. The OR is provably redundant -
	 * a closing is extensive, so the mask is already a subset of CellGap - and is
	 * kept as the line that stops a repair losing a pixel the threshold found.
	 */
	imageCalculator("OR", "CellArea", "CellGap");
	close("CellGap");
	selectImage("CellArea");
	run("Select None");
}

function RenderFinish() {
	cvPw = RenderPw;
	cvPh = RenderPh;
	cvMedPx = CellMedianPx;
	/* The floor, on what the closing added and nothing else. See CellHazeGate.
	 * Here and not in RenderClosing so every floor can reuse one closing; the
	 * debug walk's one bridging stop is below it.
	 *
	 * BEFORE the fill. Run after it, the gate
	 * counted every filled hole as an addition: a hole filled inside dim
	 * cytoplasm fell under the floor and was emptied again, and the bridges the
	 * gate removed inside a cell left holes that no fill came back for. The
	 * closing is what reaches into background; the fill judges each hole against
	 * the field's background itself (FillHolesUpTo).
	 */
	CellHazeGate();
	selectImage("CellArea");
	run("Select None");
	StepPause("Pixel bridging", "CellArea");

	CellSmooth(cvMedPx);
	selectImage("CellArea");
	run("Select None");
	StepPause("Smoothing", "CellArea");

	/* The bounded fill, its own step and the LAST step that changes the shape:
	 * the enclosed gaps the closing left behind, those the brightness floor
	 * opened, and those the smoothing sealed, and the interiors of cells cut by
	 * the frame, open onto its edge. Each hole is judged against the
	 * field's background, which keeps background ringed by touching cells empty,
	 * and CELL_FILL_UM2 caps its size. Um^2 to px^2 against this image's calibration.
	 *
	 * AFTER the median. A median on a binary mask is a majority
	 * filter, so it closes a narrow bay in the outline the way the closing does,
	 * and every hole it makes that way would be stranded by an earlier fill - nothing would come after it
	 * to fill them. It is not run twice: a majority filter cannot enlarge a hole,
	 * since a background pixel inside one has a background majority around it, so
	 * a hole that survives the median is exactly a hole an earlier fill would have
	 * taken, only smaller. One fill here does both jobs, and a second would cost
	 * a size gate pass on every render and every Smart settings variant.
	 */
	cvPxArea = cvPw * cvPh;
	if (cvPxArea <= 0) cvPxArea = 1;
	FillHolesUpTo(CELL_FILL_UM2 / cvPxArea, "CellRaw");
	selectImage("CellArea");
	run("Select None");
	StepPause("Fill holes", "CellArea");

	/* Foreground before the size gate, as a fraction of the frame. Mean/255
	 * is that fraction directly on a 0/255 mask, so this needs no histogram.
	 * Not shown to the operator: Smart settings thins and orders its outlines
	 * by it (GdOutPct).
	 */
	run("Select None");
	getRawStatistics(cvN, cvMean);
	cvPct = 100 * cvMean / 255;

	/* The size gate. Not inside the pass's CellAreaProcessing (RenderGate),
	 * whose loop gates after the split and a series' union.
	 */
	if (RenderGate) {
		CellSizeGate(CellSize);
		StepPause("Size cutoff", "CellArea");
	}
	//The manager is deliberately not closed. Without the window, a population
	//made in batch mode is lost on leaving it [TESTED, rulebook, ROI Manager].
	RenderPct = cvPct;
}

/* ================= The nucleus path's render ==============================
 * NucleusPath's preview (guidelines, *The nucleus path*): "CellRaw" segmented
 * by the nucleus finder at the SplitNuc* settings, through NucleusMask - the
 * pass's own function, reading "CellRaw" through SpSrcTitle - then the edge
 * rule as the pass applies it (SpEdge) and, while RenderGate, the size gate:
 * "CellArea" is the mask the pass saves for this field. The nuclei the edge
 * rule removed are left as "NucEdgeOut", which the preview fills in light red
 * and closes before anything is shown (NucEdgeTint). With the steps armed (StepsNow) the
 * finder's stages come first (NucleusSteps). Sets RenderCal, RenderPw,
 * RenderPh, CellSize and RenderPct, as the other renders do; leaves batch
 * mode on and the mask hidden.
 */
function RenderNucleusMask() {
	close("CellArea");
	SpCloseNamed("NucEdgeOut");
	selectImage("CellRaw");
	Overlay.remove;
	run("Select None");
	setBatchMode(true);
	CellSizeUm2 = NfMinUm2();
	RenderCalibrate();
	SplitNucChannel = CellMaskChannel;
	SpSrcTitle = "CellRaw";
	if (StepsNow) NucleusSteps();
	NucleusMask();
	SpSrcTitle = "";
	selectImage("CellArea");
	run("Select None");
	getRawStatistics(rnmN, rnmMean);
	RenderPct = 100 * rnmMean / 255;
	if (SplitEdge != SPLIT_EDGE_KEEP) {
		run("Duplicate...", "title=NucEdgeOut");
		rnmEdge = SpEdge("CellArea", RenderPw);
		imageCalculator("Subtract", "NucEdgeOut", "CellArea");
		StepPause("Edge rule", "CellArea");
	}
	if (RenderGate) CellSizeGate(CellSize);
	selectImage("CellArea");
	run("Select None");
}

/* The nuclei the edge rule removed ("NucEdgeOut") filled in light red on the
 * preview (NUC_EDGE_FILL), as Nucleus smart settings' panels and the
 * segmentation preview fill them, so a nucleus missing from the yellow
 * outlines is seen to be excluded, not unfound. None under Keep all edge
 * objects, which leaves no NucEdgeOut. The mask is then closed, before the
 * preview's "exit and display" could reveal it.
 */
function NucEdgeTint() {
	selectImage("NucEdgeOut");
	run("Select None");
	run("Create Selection");
	if (selectionType() >= 0) {
		selectImage("CellRaw");
		run("Restore Selection");
		Overlay.addSelection("", 0, NUC_EDGE_FILL);
		run("Select None");
	}
	close("NucEdgeOut");
}

/* The debug walk's stops in the finder (the steps armed): its landscape at
 * each stage - the noise equalised, blurred, opened (SpLandscape,
 * SpNucLandscape) - then each stage of the helper's regions, which writes them
 * into a stack for the walk (SpNucStagesId): the threshold with holes filled,
 * each nucleus at its outline height, the trim, the split, the nuclei the
 * size cutoff keeps. Made from "CellRaw" at the settings in force, by the
 * functions the render then runs again: what is walked is what is drawn.
 */
function NucleusSteps() {
	nsPw = RenderPw;
	SpPw = RenderPw;
	SpPh = RenderPh;
	SpCacheClear();
	nsRaw = SpLandscape(SplitNucChannel, 0, "SpNucStepRaw");
	StepPause("Noise equalisation", nsRaw);
	nsMin = NfMinUm2();
	nsOpen = SplitNucOpen * sqrt(nsMin / PI) / nsPw;
	nsLand = SpNucLandscape(nsPw, nsOpen);
	StepPause("Noise blur", "SpNucRegBlur");
	StepPause("Opening", nsLand);
	selectImage(nsLand);
	nsW = getWidth();
	nsH = getHeight();
	SpCloseNamed("SpNucStages");
	newImage("SpNucStages", "8-bit black", nsW, nsH, 5);
	SpNucStagesId = getImageID();
	nsLab = SpNucleusRegions(nsPw);
	SpNucStagesId = 0;
	nsNames = newArray("Nucleus threshold", "Outline height", "Trim", "Nucleus split", "Size cutoff");
	for (nsK = 0; nsK < nsNames.length; nsK++) {
		if (StepsNow) {
			selectImage("SpNucStages");
			setSlice(nsK + 1);
			run("Select None");
			//One slice: Duplicate without the stack keyword takes the current one
			run("Duplicate...", "title=SpNucStage");
			StepPause(nsNames[nsK], "SpNucStage");
			SpCloseNamed("SpNucStage");
		}
	}
	SpCloseNamed("SpNucStages");
	SpCacheClear();
}

/* The current image's calibration into RenderCal, RenderPw and RenderPh, and
 * the size cutoff in its pixels into CellSize, as RenderDifference sets them:
 * an image whose unit is pixels, or none, is uncalibrated and read 1 by 1.
 * Leaves the current image current.
 */
function RenderCalibrate() {
	getPixelSize(mcUnit, mcPw, mcPh);
	mcCal = true;
	if (mcUnit == "pixel") mcCal = false;
	if (mcUnit == "pixels") mcCal = false;
	if (mcUnit == "") mcCal = false;
	if (mcPw <= 0) { mcCal = false; mcPw = 1; }
	if (mcPh <= 0) mcPh = 1;
	RenderCal = mcCal;
	RenderPw = mcPw;
	RenderPh = mcPh;
	CellSize = round(CellSizeUm2 / (mcPw * mcPh));
	if (CellSize < 1) CellSize = 1;
}

/* ================= Show each thresholding step ============================
 * The preview's "Debug: Walk through thresholding steps" button (PV_STEPS).
 * For the one render it asks for, the preview's render stops after every step of the chain that is switched on,
 * shows the image that step left beside the channel it came from, and waits:
 * the step window names the step just done and the one that comes next, and
 * Previous step and Next step move through the steps run so far.
 * Display only - nothing here changes a pixel the chain reads.
 *
 * THE CALLS ARE IN THE FOUR Render* STAGES ONLY, never in the helpers those
 * call, which are the chain's working parts and nothing else (the guidelines,
 * "The cell mask chain").
 *
 * ONLY THE PREVIEW STOPS. StepsNow is set by CellVisualizerLoop around its own
 * RenderCellMask call and nowhere else, so Smart settings, which renders the
 * same stages many times a round, never stops.
 *
 * A COPY IS SHOWN, NOT THE WORKING WINDOW. The chain runs in batch mode, and
 * "exit and display" would reveal every hidden window it holds - the mask,
 * CellPrep, CellBase. setBatchMode("show") displays the active image alone and
 * stays in batch mode, and ImageCanvas has no batch-mode check, so the window
 * paints, zooms and scrolls normally. What it does not draw is an overlay
 * [rulebook, Batch mode], and the copy carries none. It is closed before
 * returning. The hidden copies kept for Previous step (StepKeep<n>) are closed
 * after the last step, on a skip, and by CellVisualizerLoop straight after the
 * render, before its "exit and display" could show them.
 *
 * The channel goes beside it, so each step is judged against the pixels it
 * came from: a gray copy, put up once a render and left in place (StepShow),
 * with every step picture in gray too. The cell marker window
 * itself is not shown or moved, so it does not flash between steps.
 *
 * "Skip to the outline" stops the steps for this render only. CellShowSteps
 * itself lasts one render too: the preview's Debug: Walk through thresholding
 * steps button sets it and the render clears it.
 */
var CellShowSteps = false;
var StepsNow = false;
var StepNames = newArray(0);
//The step window's buttons, and a harness's answer for it (as PreviewScripted)
var STEP_PREVIOUS = "Previous step";
var STEP_NEXT = "Next step";
var STEP_SKIP = "Skip to the outline";
var StepScripted = "";
//The channel's gray copy beside the steps
var STEP_CHANNEL = "Thresholding channel - step view";

/* The steps this render will take, in run order, each under the test its
 * stage makes - so "Next" always names a step that will actually run. Built at
 * the first StepPause of a render, with the working image current and after
 * RenderDifference has derived CellSize, the two things it reads.
 */
function StepList() {
	/* The nucleus path's (RenderNucleusMask, NucleusSteps): the finder's stages
	 * in the order it runs them, a stage that does not run left out - a setting
	 * at 0, or the opening's or the trim's disc under half a pixel, which the
	 * finder skips (SpNucLandscape, the helper's regions); the size cutoff
	 * always, the edge rule unless edge objects are kept. RenderPw is the
	 * render's (RenderCalibrate).
	 */
	if (NucleusPath()) {
		slMin = NfMinUm2();
		slRPx = sqrt(slMin / PI) / RenderPw;
		slN = "Noise equalisation";
		if (SplitNucBlurUm > 0) slN = slN + "|Noise blur";
		if (SplitNucOpen * slRPx >= 0.5) slN = slN + "|Opening";
		slN = slN + "|Nucleus threshold";
		slN = slN + "|Outline height";
		if (SplitNucTrim * slRPx >= 0.5) slN = slN + "|Trim";
		if (SplitNucSplitUm > 0) slN = slN + "|Nucleus split";
		slN = slN + "|Size cutoff";
		if (SplitEdge != SPLIT_EDGE_KEEP) slN = slN + "|Edge rule";
		StepNames = split(slN, "|");
		return;
	}
	getPixelSize(slUnit, slPw, slPh);
	if (slPw <= 0) slPw = 1;
	slL = "Noise equalisation|Noise blur|Local mean (Detail size)|Brightness above local mean|Local intensity threshold";
	if (CellSeedLevel > 0) slL = slL + "|Seeded speckle removal";
	if (CellGlobalPct < 100) slL = slL + "|Global intensity";
	if (round(CellCloseUm / slPw) > 0) slL = slL + "|Pixel bridging";
	if (CellMedianPx > 0) slL = slL + "|Smoothing";
	slL = slL + "|Fill holes";
	if (CellSize > 1) slL = slL + "|Size cutoff";
	StepNames = split(slL, "|");
}

/* What a step does, as the dialog says it: a verb and the value it ran with,
 * in the preview's own units and decimals. Keyed on StepList's names. The
 * values are the Cell* globals as the operator typed them; the conversions to
 * pixels happen inside the stages and are not repeated here.
 */
function StepLabel(lbName) {
	lbSq = fromCharCode(178);
	/* The opening and the trim are discs of a share of the smallest nucleus's
	 * radius: what they remove is narrower than the disc's width, twice that,
	 * so the label gives the width in um
	 */
	if (NucleusPath()) {
		lbLevel = NfContrast();
		lbMin = NfMinUm2();
		lbR = sqrt(lbMin / PI);
		if (lbName == "Noise equalisation") return "Equalize noise (square root x 2)";
		if (lbName == "Noise blur") return "Blur noise (" + d2s(SplitNucBlurUm, 2) + " um)";
		if (lbName == "Opening") return "Remove bright spots narrower than " + d2s(2 * SplitNucOpen * lbR, 2) + " um";
		if (lbName == "Nucleus threshold") return "Keep pixels " + d2s(lbLevel, 2) + " above the local mean, holes filled";
		if (lbName == "Outline height") return "Outline each nucleus at " + d2s(SpNucOutlineLast, 2) + " of its own height";
		if (lbName == "Trim") return "Cut off dim lobes joined by a neck under " + d2s(2 * SplitNucTrim * lbR, 2) + " um";
		if (lbName == "Nucleus split") return "Split touching nuclei (" + d2s(SplitNucSplitUm, 2) + " um)";
		if (lbName == "Size cutoff") return "Remove nuclei under " + d2s(CellSizeUm2, 1) + " um" + lbSq;
		if (lbName == "Edge rule") return "Remove nuclei touching the image edge (red on the preview)";
		return lbName;
	}
	if (lbName == "Noise equalisation") return "Equalize noise (square root x 2)";
	if (lbName == "Noise blur") return "Blur noise (sigma 1.5 px)";
	if (lbName == "Local mean (Detail size)") return "Average local brightness (" + d2s(CellBlockUm, 2) + " um)";
	if (lbName == "Brightness above local mean") return "Subtract local average";
	if (lbName == "Local intensity threshold") return "Keep pixels above local average (" + d2s(CellOffset, 3) + ")";
	if (lbName == "Seeded speckle removal") return "Remove unseeded speckle (seed " + d2s(CellSeedLevel, 2) + ")";
	if (lbName == "Global intensity") {
		lbGlobal = "Add regions in the top " + d2s(100 - CellGlobalPct, 2) + "% of the brightness range that the local step found";
		return lbGlobal;
	}
	if (lbName == "Pixel bridging") {
		lbBridge = "Bridge pixels (" + d2s(CellCloseUm, 2) + " um";
		if (CellHazeFrac > 0) lbBridge = lbBridge + ", above brightness " + d2s(CellHazeFrac, 2);
		return lbBridge + ")";
	}
	if (lbName == "Smoothing") return "Smooth outline (" + d2s(CellMedianPx, 0) + " px)";
	if (lbName == "Fill holes") return "Fill holes (up to " + d2s(CELL_FILL_UM2, 0) + " um" + lbSq + ", brightness " + d2s(CellFillLevel, 2) + ")";
	if (lbName == "Size cutoff") return "Remove small objects (under " + d2s(CellSizeUm2, 1) + " um" + lbSq + ")";
	return lbName;
}

/* One stop: ssWin is the window holding the step's result, ssName the step,
 * which must be spelled as StepList spells it. A step not in the list is
 * switched off this render and returns at once. Leaves the image that was
 * current on entry current again - RenderThreshold acts on whatever is current.
 */
function StepPause(ssName, ssWin) {
	if (!StepsNow) return;
	if (StepNames.length == 0) StepList();
	ssI = -1;
	for (ssK = 0; ssK < StepNames.length; ssK++) {
		if (StepNames[ssK] == ssName) ssI = ssK;
	}
	if (ssI < 0) return;
	ssBack = getImageID();
	/* KEPT, HIDDEN, for Previous step: the chain only runs
	 * forward, so going back shows what an earlier step left, kept as it ran.
	 * One word in the option string - the parser takes only the first word of
	 * a value containing a space. StepKeepClear closes them.
	 */
	selectImage(ssWin);
	run("Select None");
	run("Duplicate...", "title=StepKeep" + d2s(ssI, 0));
	/* Previous goes back through the kept steps and Next forward again; Next on
	 * the step just run lets the chain go on to the next one. Skip, or closing
	 * the window, ends the steps for this render.
	 */
	ssView = ssI;
	ssGo = true;
	while (ssGo) {
		ssAnswer = StepShow(ssView);
		if (ssAnswer == STEP_PREVIOUS) {
			if (ssView > 0) ssView = ssView - 1;
		} else if (ssAnswer == STEP_NEXT) {
			if (ssView < ssI) ssView = ssView + 1;
			else ssGo = false;
		} else {
			StepsNow = false;
			ssGo = false;
		}
	}
	//Nothing left to go back to after the last step, or after a skip
	if (!StepsNow) StepKeepClear();
	if (ssI == StepNames.length - 1) StepKeepClear();
	selectImage(ssBack);
	run("Select None");
}

/* One step on screen: the kept image of step svI beside the channel it came
 * from, and the step window, which is one size for every step so its buttons
 * do not move (StepWindow in Thresholding windows.js). Returns the button's
 * label; "" for a closed window, which StepPause reads as a skip.
 */
function StepShow(svI) {
	svNext = "Show the finished outline";
	if (svI + 1 < StepNames.length) svNext = StepLabel(StepNames[svI + 1]);
	svTitle = "Step " + d2s(svI + 1, 0) + " of " + d2s(StepNames.length, 0) + " - " + StepNames[svI];
	//Where PlaceTopOperatorDialog put the dialog: beside the toolbar
	svX = screenWidth * 0.50;
	if (MainWindowW > 0) svX = MainWindowW + 20;
	if (svX > screenWidth * 0.70) svX = screenWidth * 0.70;
	svY = round(screenHeight * 0.02);
	svFirst = "false";
	if (svI == 0) svFirst = "true";
	svSpec = "{title: " + JsQuote(svTitle)
		+ ", last: " + JsQuote("Last step: " + StepLabel(StepNames[svI]))
		+ ", next: " + JsQuote("Next step: " + svNext)
		+ ", first: " + svFirst
		+ ", labels: {previous: " + JsQuote(STEP_PREVIOUS) + ", next: " + JsQuote(STEP_NEXT)
		+ ", skip: " + JsQuote(STEP_SKIP) + "}"
		+ ", x: " + d2s(svX, 0) + ", y: " + d2s(svY, 0)
		+ ", scripted: " + JsQuote(StepScripted) + "}";
	//The pictures start below the step window - see PreviewTop
	svTop = PreviewTop();

	/* THE CHANNEL IS A GRAY COPY, PUT UP ONCE A RENDER. Showing and placing
	 * the cell marker window itself on every step would redraw it each time -
	 * a flash on a picture that has not
	 * changed. The copy is made and placed on the first step shown and left
	 * alone after; the chain never edits "CellRaw", so one copy
	 * serves every step. A copy, too, so the gray stays off the preview, which
	 * keeps its own color. Its display range is the window's, as it was shown.
	 */
	if (!isOpen(STEP_CHANNEL)) {
		selectImage("CellRaw");
		run("Select None");
		getMinAndMax(svLo, svHi);
		run("Duplicate...", "title=StepChannel");
		rename(STEP_CHANNEL);
		run("Grays");
		setMinAndMax(svLo, svHi);
		setBatchMode("show");
		StepPlacePane(STEP_CHANNEL, 0, svTop);
		/* The colored cell marker window out of sight for the walk: on a
		 * re-render it is the preview, still on screen. Hidden, not
		 * closed; the loop's "exit and display" after the render brings it back.
		 */
		CsHideSource();
	}
	selectImage("StepKeep" + d2s(svI, 0));
	run("Select None");
	run("Duplicate...", "title=StepView");
	rename(svTitle);
	run("Grays");
	resetMinAndMax();
	//A 0/255 mask is shown as it is; an intensity image gets the preview's stretch
	if (!is("binary")) autoBrightnessContrast();
	setBatchMode("show");
	StepPlacePane(svTitle, 1, svTop);
	setTool("hand");
	svOut = GdWindowsCall("'' + StepWindow.show(" + svSpec + ");");
	//Hidden before it closes, so batch mode keeps no record of a shown picture (GdStepDrop)
	GdStepDrop(svTitle);
	svLines = split(svOut, "\n");
	svButton = GetStoredParameter(svLines, "button");
	return svButton;
}

/* One pane of the step view, the current image's window: pane 0 the channel at
 * the left, 1 the step at the right. PlaceWideComparisonPair's two panes, 48%
 * of the width each, from spTop (PreviewTop) down. One pane at a time rather
 * than that function's pair, so the channel is placed once and left alone.
 */
function StepPlacePane(spTitle, spPane, spTop) {
	spW = screenWidth * 0.48;
	spH = screenHeight * 0.97 - spTop;
	spX = screenWidth - (2 * spW) - 12 + spPane * spW;
	selectImage(spTitle);
	setLocation(spX, spTop, spW, spH);
}

//The kept step images and the channel's copy, closed before the render's end
//displays what is hidden
function StepKeepClear() {
	for (kcI = 0; kcI < StepNames.length; kcI++) {
		kcName = "StepKeep" + d2s(kcI, 0);
		if (isOpen(kcName)) close(kcName);
	}
	if (!isOpen(STEP_CHANNEL)) return;
	//The image current on entry current again after, as close(title) left it
	kcBack = getImageID();
	GdStepDrop(STEP_CHANNEL);
	if (isOpen(kcBack)) selectImage(kcBack);
}

//Loop: rebuild the mask at the current settings, show it beside the channel,
//ask for new values.
function CellVisualizerLoop() {
	while (!Checkpoint) {

		/* The window carries the operator's title, "Preview", from the moment
		 * it goes on screen until here. Everything below addresses it as
		 * "CellRaw" - the chain, Smart settings, and the duplicate the
		 * mask is built from - so the title goes back before any of them run.
		 *
		 * A title is how every window in this macro is found, and a rename that
		 * was not undone would not error: selectImage would fail to find the
		 * window at all, or find a stale one from an earlier image.
		 */
		if (isOpen("Preview")) {
			selectImage("Preview");
			rename("CellRaw");
			/* The preview's own range back, under the brightness the operator put
			 * on it (PreviewStyle), before Smart settings starts: it takes the
			 * source window's range as its view's press 0, so a brightness left on
			 * it would be counted twice there. Not on a re-render, which reads no
			 * display range and would only flash the window back to its own.
			 */
			if (GdActive) {
				if (CellViewSet) setMinAndMax(CellViewLo, CellViewHi);
				CellViewSet = false;
			}
		}

		/* Smart settings, when it was asked for or is part way through. It
		 * runs its own rounds and returns in one of two ways: finished, with the
		 * Cell* globals set to the operator's pick, and this pass then renders and
		 * asks as usual; or handing on to the next image, with Checkpoint set,
		 * when the pass stops here. GdActive survives the image change, so Smart
		 * settings resumes on the next image where it left off.
		 */
		if (GdActive) {
			SmartSettings();
			if (Checkpoint) continue;
		}

		//--- Render. The whole chain is RenderCellMask, which Smart settings
		//calls too - one copy of the chain for both screens. The steps are
		//armed for this call alone; see StepPause.
		StepNames = newArray(0);
		StepsNow = CellShowSteps;
		//The nucleus path's own render (NucleusPath), with its own steps
		cvPath = ThresholdPathName();
		if (cvPath == "nucleus") RenderNucleusMask();
		if (cvPath == "cytoplasmic") RenderCellMask();
		//Before the display below, which would show any kept step still hidden
		StepKeepClear();
		StepsNow = false;
		//One render only: the preview's debug button arms it again
		CellShowSteps = false;
		cvCal = RenderCal;


		/* ---- show it: the outline, drawn on the source window ---------------
		 *
		 * the question this screen asks is "is that boundary in the right place",
		 * and a boundary can only be judged against the pixels it was drawn from.
		 * A mask on its own looks plausible whatever it did, which is how a
		 * segmentation that has quietly shrunk every cell passes review.
		 *
		 * There is deliberately no side-by-side bare-mask mode. It
		 * answers a different question - an interior blind spot, a hole the
		 * closing failed to seal, a speckle field inside the mask, none of which
		 * a 2 px outline shows - but it is the weaker mode for the question this
		 * screen exists to ask, and a choice that is almost never the right one
		 * still costs a decision on every pass. To restore it: wrap the block
		 * below in an else, and in the if do setBatchMode("exit and display")
		 * then PlaceWideComparisonPair("CellRaw", "CellArea") - the wide
		 * pair, not the standard one, because at 34% per pane the objects being
		 * judged are too small to tell apart. Its dialog must then go to
		 * PlaceTopOperatorDialog, since the wide pair leaves only the top band.
		 *
		 * ? a separate preview built and shown with
		 * setBatchMode("show"), and no overlay appeared on it. Why is not
		 * established: overlays and painted pixels do appear on a window shown
		 * with "show" [rulebook, Batch mode]. It failed silently and looked like a
		 * segmentation fault rather than a display one.
		 *
		 * Drawing on "CellRaw" means the only window left hidden is the
		 * mask, and closing that before the exit leaves exactly one image for
		 * "exit and display" to reveal. Batch mode is then genuinely off. The
		 * overlay is non-destructive and is cleared at the top of every pass, so
		 * re-using the source window costs nothing.
		 */
		//The same function Cell separation draws its paint screen's outline with
		DrawCellOutline("CellArea", "CellRaw");
		//The nucleus path's nuclei the edge rule removed, in light red (RenderNucleusMask)
		if (isOpen("NucEdgeOut")) NucEdgeTint();
		//Closed before the exit, or "exit and display" would reveal it: it is
		//hidden, and hidden windows are exactly what that call brings up.
		close("CellArea");

		setBatchMode("exit and display");
		selectImage("CellRaw");
		/* Titled for the operator only while it is on screen. "CellRaw"
		 * says which channel the pixels came from, which is the useful name
		 * while the chain is reading it and the wrong one on a window whose
		 * job is to show the outline. The top of the loop titles it back
		 * before anything renders from it again - every step of the chain, and
		 * Smart settings, addresses it by that name.
		 */
		rename("Preview");
		//The picture under the outline in grey, its range and gamma kept
		PreviewGrey();
		PlacePreviewImage();
		selectImage("Preview");

		/* ---- Size marker: a solid white disc, top left ----------------------
		 * On the displayed window, after the exit, where an overlay renders. The
		 * same function draws the disc on Cell separation's paint screen.
		 */
		DrawSizeDisc("Preview", CellSize);
		Overlay.show;
		//Not the oval tool. There is nothing on this screen to draw, and leaving
		//a drawing tool armed invites an edit that changes the picture without
		//changing the number it is supposed to represent.
		setTool("hand");

		/* THE SETTINGS AND THE WAY ON ARE ONE WINDOW OF BUTTONS.
		 * Thresholding windows.js builds it, as it builds the Smart
		 * settings round window; PreviewScreen hands it the nine fields and reads
		 * back the button and every field as typed. The script collects answers;
		 * this loop decides, as it did with the dialog.
		 *
		 * Number fields, not sliders: a slider clamps an out-of-range default
		 * [TESTED], which wrote a silently reduced value to the config. The fields
		 * are text, formatted to the decimals each quantity needs, and bounded
		 * below. Not a live preview: a field takes effect on the next render.
		 *
		 * The calibration warning is not a readout. It appears only when something
		 * is wrong, so a window with no red in it means there is nothing to read.
		 */
		//The operator's brightness on the preview, and the presses the window offers
		PreviewStyle();
		cvOut = PreviewScreen(cvCal);
		cvLines = split(cvOut, "\n");
		//Each assigned first: a string a user function returns is not passed on
		//where it stands [rulebook, restrictions on a user function call]
		cvButton = GetStoredParameter(cvLines, "button");
		//The press left on screen, kept for the next pass and the round windows
		cvV = GetStoredParameter(cvLines, "bright");
		cvN = parseInt(cvV);
		if (!isNaN(cvN)) {
			if (cvN >= 0 - CS_BRIGHTDARKER) GdBrightSteps = cvN;
		}
		//The buttons, saved at once when one moved: nothing this window draws depends on them
		cvEdges = SpNucButtonsRead(cvLines);
		if (cvEdges) WriteSplitSettings();
		cvV = GetStoredParameter(cvLines, "values");
		/* One semicolon between fields. A single semicolon is one of the delimiters
		 * split does not merge, so an emptied field keeps its place rather than
		 * moving every field after it up one.
		 */
		cvVals = split(cvV, ";");
		//The nucleus path's six fields and its edge dropdown
		if (cvPath == "nucleus") NucPreviewRead(cvLines, cvVals, cvOut);
		if (cvPath == "cytoplasmic") {
			if (cvVals.length != 9) exit("The local thresholding preview returned the wrong number of settings:\n \n" + cvOut);
		}
		/* In the order PreviewScreen adds them. A field left as something not a
		 * number keeps the value it had. A
		 * field left untouched keeps its exact value - see PreviewNumber.
		 */
		if (cvPath == "cytoplasmic") {
			CellBlockUm = PreviewNumber(cvVals[0], 0, CellBlockUm);
			CellOffset = PreviewNumber(cvVals[1], 1, CellOffset);
			//The field shows the top share of the range. Only a typed value moves the stored cut
			cvGlobalShown = PreviewNumber(cvVals[2], 2, 100 - CellGlobalPct);
			if (cvGlobalShown != 100 - CellGlobalPct) CellGlobalPct = 100 - cvGlobalShown;
			CellCloseUm = PreviewNumber(cvVals[3], 3, CellCloseUm);
			CellHazeFrac = PreviewNumber(cvVals[4], 4, CellHazeFrac);
			CellSizeUm2 = PreviewNumber(cvVals[5], 5, CellSizeUm2);
			CellSeedLevel = PreviewNumber(cvVals[6], 6, CellSeedLevel);
			CellMedianPx = PreviewNumber(cvVals[7], 7, CellMedianPx);
			CellFillLevel = PreviewNumber(cvVals[8], 8, CellFillLevel);
		}

		/* Where the button sends the loop. Two answers render this image again:
		 * Re-render overlay, and the debug button, which arms the step view for
		 * that one render (see StepPause). Smart settings also stays, starting at
		 * the top of the next pass. Assess different image leaves the loop so
		 * ThresholdFieldLoop can open the next file, and the other two leave it for good.
		 * Decided once, here, from the bound labels; an answer that matches none
		 * stops rather than doing nothing.
		 */
		CellVis = VIS_RERENDER;
		CellNav = NAV_REMAIN;
		cvStay = false;
		cvKnown = false;
		if (cvButton == PV_RERENDER) {
			cvStay = true;
			cvKnown = true;
		}
		if (cvButton == PV_NEXT) {
			CellVis = VIS_NEXTIMAGE;
			cvKnown = true;
		}
		if (cvButton == PV_STEPS) {
			CellShowSteps = true;
			cvStay = true;
			cvKnown = true;
		}
		if (cvButton == PV_SMART) {
			CellNav = NAV_SMART;
			cvStay = true;
			//A fresh search: every option and piece of state its own again
			CsSearch();
			GdActive = true;
			GdStart = true;
			/* The nucleus path's search is the nucleus step, which opens fields of
			 * its own: the preview is left for it, settings saved, and opens
			 * again after it (TuneNucleusPath)
			 */
			if (cvPath == "nucleus") {
				cvStay = false;
				GdActive = false;
			}
			cvKnown = true;
		}
		if (cvButton == PV_EXIT) {
			CellNav = NAV_EXIT;
			cvKnown = true;
		}
		if (cvButton == PV_ACCEPT) {
			CellNav = NAV_ACCEPT;
			cvKnown = true;
		}
		if (!cvKnown) exit("The local thresholding preview gave an answer FluoroMAP cannot read:\n \n" + cvOut);
		if (!cvStay) Checkpoint = true;

		/* Bounds enforced here, and no message is needed: the loop rebuilds the
		 * window from these variables next pass, so a corrected value is shown
		 * straight back to the operator - which the one-shot dialogs elsewhere in
		 * the pipeline cannot do.
		 *
		 * A block at or below zero would make the sigma formula negative and the
		 * blur meaningless; a negative distance reaches Maximum/Minimum as a
		 * negative radius. CellSize goes into Analyze Particles as
		 * "size=N-infinity", where a fraction or a value below 1 makes the
		 * argument meaningless rather than raising anything.
		 */
		/* Bounds, grouped as the dialog is. All correct silently; the loop
		 * redraws from the corrected value, so the next pass shows what is used.
		 */
		if (CellBlockUm <= 0) CellBlockUm = 0.1;
		if (CellGlobalPct < 0) CellGlobalPct = 0;
		if (CellGlobalPct > 100) CellGlobalPct = 100;
		if (CellCloseUm < 0) CellCloseUm = 0;
		if (CellHazeFrac < 0) CellHazeFrac = 0;
		if (CellHazeFrac > 1) CellHazeFrac = 1;
		if (CellSizeUm2 < 0) CellSizeUm2 = 0;
		//Pixel counts are rounded in the open - the filters would round them
		//anyway, but silently.
		if (CellSeedLevel < 0) CellSeedLevel = 0;
		CellMedianPx = round(CellMedianPx);
		if (CellMedianPx < 0) CellMedianPx = 0;
		if (CellFillLevel < 0) CellFillLevel = 0;
		if (CellFillLevel > 1) CellFillLevel = 1;
	}
	close("*");

	/* The way on is decided in the preview window, where the picture that
	 * motivates it is still on screen, rather than in prompts after the images
	 * have closed and there is nothing left to look at.
	 */
	/* Remaining, having asked for a different image. Returns without saving, which
	 * is deliberate: the settings are still being tuned, and the config is written
	 * when the operator says they are finished with this screen.
	 */
	if (CellNav == NAV_REMAIN) {
		//ThresholdFieldLoop opens the next one; Checkpoint arms its while().
		Checkpoint = false;
		return;
	}

	WriteThresholdSettings();
	//The nucleus path's settings are the finder's, which are splitting keys
	if (NucleusPath()) WriteSplitSettings();

	/* SAVE AND EXIT ENDS THE MACRO FROM HERE, with the settings saved and nothing
	 * processed: the next run starts at the method window again, on these
	 * settings, and offers back a Smart settings search left part way. The Log
	 * holds only progress readouts, so it goes, as at every ordinary end.
	 */
	if (CellNav == NAV_EXIT) {
		close("*");
		setBatchMode(false);
		close("Log");
		exit();
	}

	/* Otherwise it is Accept settings and continue - reached as the else of the
	 * other destinations rather than by comparing against its text. The run goes
	 * on: the segmentation method, then the pass.
	 */
}

//~~~~ Smart settings block - keep byte-identical in every routine that carries it ~~~~
// The search that tunes a segmentation by eye, for any number of settings: the
// cell thresholding's Smart settings, rebuilt so a measurement routine could
// carry it, and the one
// engine every such search runs on - the cell thresholding's own rules are its
// options (THE CELL ENGINE'S RULES, below).
//
// Carried by: Mito morphology, Puncta count, Subcellular compartments (the
// nucleus search, one cell at a time) and the automated Image processing (the
// cell search, CsSearch). A macro that carries it carries all of it, byte
// for byte, and verify.sh hashes the text from the line above to the end
// marker. Never put a //==== line inside it: the measurement block's and the
// segmentation block's identity checks start at the FIRST such line in the
// file, which is why this block sits above that one.
//
// WHAT THE OPERATOR DOES: judges finished outlines, and nothing else. Each round
// shows its outlines, and the one picked becomes the next round's centre. Empty
// and duplicate outlines are never shown. The search never ends itself: a thin round or a converged one
// widens. See the guidelines, "Smart settings", for why each rule is there -
// they are Setup's, measured on Setup's cell mask and on mito's
// chain.
//
// THE WINDOWS ARE IN "Shared scripts/Measurement windows.js", evaluated after
// Setup's "Thresholding windows.js" (GdWindowsLoad, GdWindowsCall). The
// routines' own screens use the same file, so GdWindowsCall is theirs to call
// too.
//
// THE BLOCK HAS NO CHAIN OF ITS OWN. It calls the carrying routine's, through
// these functions, which the routine must define (none is optional):
//   GuidedDefine()     once per session. Sets GdN and, per setting i, GdName,
//                      GdLo, GdHi, GdOff, GdDir, GdDigits, GdFixed, GdLevels and
//                      the centre GdC from the routine's current values;
//                      GdGridRefine; the size cutoff (GdSizeSteps, GdSize,
//                      GdSizeTitle), GdSizeSteps left empty for a routine with
//                      none; the editable fields (GdEdN, GdEdLabel, GdEdVal,
//                      GdEdDigits, GdEdUnit).
//                      Returns false, with GdFailMsg set, when this image
//                      cannot be searched. It leaves no "GdBase" behind.
//   GuidedRoundOne()   adds round 1's candidates with GdAddCand, or writes
//                      GdKV and GdKN itself, GdN values a candidate, for a
//                      routine whose candidates are not rounded (the cell
//                      search's). Candidate 0 MUST be the centre, GdC, added
//                      unclamped.
//   GuidedRender()     renders the candidate in GdCur into a hidden 8-bit 0/255
//                      mask titled "GdMask", the same size as "GdBase", and sets
//                      GdOutPct (the coverage, in %, which thins and orders a
//                      round's outlines) and
//                      GdOutPx (the final pixel count; 0 is empty). It may set
//                      GdOutN, the objects found; -1, unknown, unless it does.
//                      In round 1
//                      it may set GdPtLo[i] and GdPtHi[i], the range setting i
//                      should step within if this candidate is picked; -1 is
//                      none. The block sets both to -1 before every call.
//   GuidedBase()       on the bench, leaves a hidden 8-bit image titled "GdBase",
//                      the picture a row is drawn on. A routine whose outlines
//                      are judged inside a region (a cell) also leaves a hidden
//                      0/255 mask of it, the same size, titled "GdRegion". A
//                      routine with no bench never has it called.
//   GuidedRelease()    closes every image the routine holds for rendering. It
//                      must NOT close "GdBase", "GdRegion", "GdMask", "GdView"
//                      or any "GdM<n>", or on the bench "GdO<n>" or "GdY<n>".
//   GuidedApply()      writes GdC into the routine's settings.
//   GuidedEdited()     reads GdEdVal and GdSize into the routine's settings;
//                      returns true when one of them moved, and the block then
//                      forgets every record, since they were
//                      judgements about outlines those settings change.
//   GuidedStepList()   the steps a preview render takes, in run order, for the
//                      debug walk (GdStepPause, at the block's foot)
//   GuidedStepLabel(n) what step n does, with the value it ran with
// And five for the session journal (see SESSION JOURNAL below):
//   GuidedJournalFile()  the journal's file name, unique to the routine. A bare
//                        name: the block puts it in ImageJ's temp folder.
//   GuidedPrint()        a string that must be the same when a journal is
//                        offered as when it was written: the experiment, and
//                        anything else that would make it another search. It
//                        is read BEFORE the routine's own dialogs, so it may
//                        hold only what is known by then.
//   GuidedImageKey()     the image being searched, as a string the routine can
//                        open again (a file path). A round screen is resumed
//                        only on the image it was drawn on.
//   GuidedJournalOut()   writes the routine's own settings into the journal,
//                        with GdJPut, GdJPutNum and GdJPutNums: everything the
//                        renders read that the search does not set, since a
//                        measurement routine has no config to keep them.
//   GuidedJournalIn(l)   restores them from l, the journal's lines, read with
//                        GetStoredParameter. Returns false when it cannot, and
//                        the search then starts fresh. Called before
//                        GuidedDefine, which builds the centre from them.
// From the measurement block (in Image processing, the segmentation block):
// PlaceOperatorDialog, RaiseMainWindow, CloseLogWindow, GetStoredParameter,
// autoBrightnessContrastFor, and the globals MainWindowW and MainWindowH (both
// blocks carry them all, byte-identical).
//
// PER SETTING:
//   GdOff    1 when 0 means off and sits below the range: a step down from GdLo
//            lands on it and a step up from it lands on GdLo
//   GdDir    +1 when raising it can only shrink the mask, -1 when it can only
//            grow it, 0 when neither is known. An empty render rules out every
//            candidate stricter in all +1 and -1 settings; with GdCovBand, one
//            far bigger than the benchmark every candidate looser in all of
//            them. A 0 setting is a partition: a
//            record only prunes at its own value of it. Coverage has to move one
//            way; the pixels do not have to nest.
//   GdDigits the decimals a candidate's value is kept to. Two candidates with
//            the same rounded values are one render.
//   GdFixed  0 for a step that is a ratio, which narrows and widens with the
//            search. Above 0, a FIXED INTERVAL: the setting only takes GdLo,
//            GdLo + GdFixed, ... GdHi, and a later round steps to the
//            neighbouring value, never finer and never wider. For a setting
//            whose useful values are few and known.
//   GdLevels how many levels round 1 spreads across the range (log terms). It
//            sets the coarse spacing, and a later round starts at half of it.
//            Ignored for a fixed interval.
//
// GdGridRefine 1: a later round is every combination of one step down, none and
// one step up on each setting that still moves, around the centre. 0: the centre
// and one step each way on each setting. Candidates render with setting 0
// changing slowest, so a routine lists its settings from the most expensive to
// re-render to the least. A routine with many settings keeps 0: the grid is 3^N.
//
// THE ROUTINE HOLDS ITS SETTINGS IN MEMORY. Nothing here writes a config: a
// measurement routine's settings live for the run and go to its settings CSV,
// and the cell search writes its own config from GuidedApply.
//
// SESSION JOURNAL (Setup's ShJournal* rebuilt for the block). The
// search's whole state goes to a file before every round renders, and again,
// with the outlines it shows, before every round screen; GuidedJournalOut adds
// the routine's settings. ImageJ on the operator's machine freezes and dies
// unpredictably, and a crash otherwise cost the whole session. The routine
// offers it back (GdJournalCheck, then GD_RESUME + the round), sets GdResume
// with GdActive and GdStart when the operator takes it, and opens the image
// GdResumeImage names first when it can. GuidedRun then loads instead of
// asking the set-up questions, and on that same image redraws the round screen
// it was interrupted on. The journal ends with the search (GdFinish), when a
// fresh session starts, and when the routine calls GdJournalDelete as it
// leaves its previews.
// ONE JOURNAL HOLDS ONE SEARCH, because the block runs one at a time, and a
// fresh session overwrites it. A routine that searches separately per channel
// (or per anything) puts that in GuidedPrint, so another channel's journal is
// never offered, and in GuidedImageKey, so a screen comes back only on its own
// channel; one that wants a journal per channel kept side by side puts it in
// GuidedJournalFile as well.
//
// THREE MORE OPTIONS (for Puncta count),
// each off at its default, so a routine that sets none behaves as before. See
// each var for why.
//   GdEmptyLocal   true forgets every empty record when a round hands on to
//                  another image: for a routine whose renders empty on a control
//                  image by design.
//   GdThinLog      true spaces the thinned frames by log coverage.
//   GdChoiceLabel  a routine's own dropdown on the round screen and on the
//                  nothing-to-show screen, items GdChoiceItems, answer in
//                  GdChoiceVal; "" shows none. It changes no render.
//
// THE BENCH (for Puncta count; GdBench, off by default):
// two images judged together. Round 1 renders on the routine's image alone, as
// before, since it is the heavy one; every round's shown settings are then
// rendered again on a second image the routine holds, from any condition
// folder, so the operator sees where the same settings work and where they
// break (GdBenchOther). The operator marks ONE shown setting, and each image
// in it on its own (GdMarkRow; one mark for both images
// could only ever ask for more, or fewer, in all of them):
//   Refine (GD_MARK_REFINE)        about right on this image
//   Refine upwards (GD_MARK_UP)    more objects wanted on this image: a BOUND
//                                  of type 3 for this row, at this setting
//                                  and this row's count there
//   Refine downwards (GD_MARK_DOWN) fewer wanted: a type 4 bound
// Every image Refine centres on the setting, as a pick does. Otherwise it is
// the centre and the rounds are DIRECTED (GdSide; GdBuildDirected): each
// setting a step or two toward each way asked, and, where the rows ask
// different things, every two directed settings stepped against each other,
// the moves that can part two images. A bound prunes before a render as a
// record does ("it and everything stricter", or looser; GdPruned),
// and after one by its row's count (GdBenchFilter): a type 3 wants more
// objects than its count, a type 4 fewer. A Refine image beside an up or down
// one holds its count within GD_HOLD of the mark's (GdHoldK). So a round
// shows only settings that move each image the way it was marked; the second
// image is rendered for every survivor when its row is held to anything.
// None of the centre's neighbours doing so: the search widens, up to
// GD_MAXWIDE times, then shows the nearest misses and says what could not be
// done (GdBenchMisses). The centre is never pruned or filtered: it stays on
// screen as the reference. With bounds on both sides of one row each mark
// narrows, and a thin round narrows where it would widen (GdBenchNarrows). A
// mark against an earlier one on the same row - fewer wanted at a count that
// row once wanted more than, or the reverse - drops the earlier one, and the
// next screen says so. A row's bounds and hold are forgotten when its image
// changes, empties when the first does. "View many cells" renders one setting
// on several cells of each row's folder, for looking only (GdBenchMany).
// A routine that sets GdBench defines five more functions, called only then:
//   GuidedOtherRender()   GuidedRender's contract, on the second image
//   GuidedOtherBase()     GuidedBase's contract, on the second image; either
//                         may set GdOutGain, the gain its picture opens at
//   GuidedRowLabel(r)     the words over row r (1 or 2): its folder and cell
//   GuidedNewCell(r, f)   takes another cell from folder f for row r (1 the
//                         searched image, 2 the second); renders nothing. With
//                         no other to take it may say so in GdBenchWarn, and
//                         the row stays as it was
//   GuidedManyRender()    renders GdCur on cells of the folders GdChoiceVal
//                         and GdChoiceVal2, leaving per cell k a hidden mask
//                         "GdY<k>", its picture "GdYB<k>" and region "GdYR<k>"
//                         (GuidedBase's two), and GdManyN, GdManyRow,
//                         GdManyName, GdManyObj, GdManyPx and GdManyArea
// and keeps the second row's folder in GdChoiceVal2, and may set GdUnit (what
// an object is called) and GdPixelUm (for a density under each tile). Five
// options more, each off at its default:
//   GdBenchBlind    every selection is drawn at random from the whole
//                   experiment: no folder lists, the rows and selections
//                   numbered, no setting in words. Every measurement's but
//                   Puncta count's
//   GdBenchArea     the marks, bounds and holds go by outlined pixels, not
//                   objects, for objects that merge as a threshold drops: a
//                   count then moves both ways. The routine leaves each row's
//                   selection pixels in GdRowPx, for the words
//   GdBenchObjects  the two words of a button that fills each object in a color
//                   of its own (Label colours.groovy, loaded by the routine)
//   GdBenchRows     1, set by GuidedDefine, when there is no second image: one
//                   row, one mark, and no button that draws another selection
//   GdBenchFit      a round tests only as many settings as the window shows at
//                   once, the current ones among them, on one page. The routine
//                   asks for that many in GuidedDefine, once GdBenchRows is set
//                   (GdFitN = GdFitCount()), spreads round 1 over them in
//                   GuidedRoundOne, and defines one more function:
//                     GuidedFitRound()   adds a later round's tests with
//                         GdAddCand(true), the most wanted first, the centre
//                         already added. More than GdFitN may be added: a
//                         repeat or one a bound rules out costs no test, and
//                         the next takes its place
//                   With two rows, tests that draw one outline on the first
//                   are kept where they part on the second (GdFoldRows).
//                   No round is widened and rendered again before it is shown,
//                   unless nothing but the centre came of it, and no step goes
//                   under a third of the coarse one (GdFitFloor)
// The screens are BenchRound and BenchMany in "Shared scripts/Measurement
// windows.js"; a harness answers both through GdBenchScripted. One window
// serves the whole search: every press but Accept leaves BenchRound up, greyed,
// while the macro works, and its next showing goes into it (BenchLive in that
// file; GdBenchOpen, GdBenchSay, GdBenchClose).
//
// THE CELL ENGINE'S RULES. The
// cell thresholding's search (Setup's, then Image processing's Sh* functions)
// differed from this block after round 1 in a dozen rules; they are here, each
// an option a routine turns on, each off at its default, so a routine that sets
// none behaves as before. See each var for its rule:
//   GdKeyHook       a candidate's identity is GuidedKey()'s, not GdKey()'s
//   GdRoundHooks    later rounds are GuidedBuildRound()'s, and GuidedRoundDone()
//                   follows every round's renders; GdCandAt tells GuidedRender
//                   which candidate it draws
//   GdCountHook     GuidedObjects() counts "GdMask" when a rule needs a count
//                   the render did not leave
//   GdSameStrips    two outlines are one choice by their difference less thin
//                   strips, at one object count (GD_SAME*, GdPxW, GdPxH)
//   GdObjRun        the count the operator keeps picking, then only it
//   GdCovBand       the last pick's area as a benchmark (GdCovRef)
//   GdPassOn        outlines passed over are not rendered again on the image
//   GdAreaMarks     Refine upwards and downwards as bounds on the area
//   GdCountMarks    the second and third click as bounds on the object count,
//                   by GdCountDir, under the routine's names (GdMarkNames)
//   GdNoneDoubles   the current settings picked double every step
//   GdRCap          a step cap per setting after the round-1 pick
//   GdWideKeepsRound, GdWidenTol, GdThinCounts, GdOrderArea, GdNothingNew
//   GdPainted       the painted screens (Thresholding windows.js's FieldSizes
//                   and FieldRound): the size panels first, before
//                   GuidedDefine; the round as panels with marks; View many
//                   images; the darker presses; the outline colour
//   GdBackTo        the ways back out of the search, each the answer in the
//                   routine's words, with GdBackWords (each button's words on
//                   the painted round's Return to: line) and GdBackTips (each
//                   one's tooltip): a button on the round and a choice on the
//                   screen a round with nothing to show ends on, each ending
//                   the search with nothing accepted and its journal deleted
//                   (GdWentBack, and GdBackPressed the answer taken)
//   GdLoneSkip      a round left with one panel is no choice: it widens on
//                   any image, then hands on to the next image unshown, at
//                   most GdLoneMax in a row (the routine's, GdLoneBudget), the
//                   last shown with a red line that no image tried gave a
//                   choice
// What the cell search learns on one image (the count, the passed outlines, the
// benchmark, the bounds) goes when the image changes (GdForgetImage). A routine
// that sets GdPainted defines six more functions, called only then:
//   GuidedMeasureView()   press 0 and Auto of GdSourceTitle, the hidden picture
//                         the panels paint, into GdViewLo, GdViewHi,
//                         GdViewAutoLo and GdViewAutoHi
//   GuidedPaintedFields() its part of the round window's spec ("discPx: ...,"
//                         then its own fields), as FieldRound reads it
//   GuidedPaintedRead(l)  reads its fields back from the window's lines l and
//                         puts them and GdSize into its settings; returns true
//                         when one moved, and the block then forgets every
//                         record and everything learned on the image
//   GuidedViewMany(k)     View many images on survivor k: returns GD_NEXT when
//                         an image was chosen there (the routine opens it next),
//                         GD_DONE for Accept outlines, "" to ask the round again
//   GuidedSizeFields()    its part of the size panels' spec (FieldSizes reads
//                         it: lens, region), "" for none
//   GuidedSizeRead(l)     reads that part's answers back from the size panels'
//                         lines l; the size itself is the block's
// with GdKeyHook GuidedKey(), with GdRoundHooks GuidedBuildRound() and
// GuidedRoundDone(), and with GdCountHook GuidedObjects() (the objects in
// "GdMask"). GdLoading is true while GdJournalLoad calls GuidedDefine, which
// need not measure then: the journal holds the ranges.
//
// ENTRY: set GdActive and GdStart, then call GuidedRun at the top of a preview
// pass while GdActive is true. It returns finished (GdActive false, the pick
// applied) or handing on to another image (GdHandOn true, GdActive still true).
// Every image it made is closed or revealed by then; nothing it hid survives.
//
// MORE THAN ONE SEARCH IN A MACRO: the
// block runs one search at a time, and the hooks are one set of names, so a
// carrier with several (Image processing: the thresholding, then the
// algorithmic segmentation) sets GdSearch to the one starting and dispatches
// every hook on it, its journal file included. Before setting a search's
// options it calls GdNewSearch(), which puts every option and every piece of a
// search's state back to its default: nothing one search learned or set
// reaches the next. A carrier with one search calls neither.
// ============================================================================

var GdActive = false;
var GdStart = false;
var GdHandOn = false;
//The search running, for a carrier with more than one; "" for one with one
var GdSearch = "";
var GdRound = 0;
var GdN = 0;
//Per setting, GdN long, set by GuidedDefine
var GdName = newArray(0);
var GdLo = newArray(0);
var GdHi = newArray(0);
var GdOff = newArray(0);
var GdDir = newArray(0);
var GdDigits = newArray(0);
var GdFixed = newArray(0);
var GdLevels = newArray(0);
//A later round as the full one-step grid (1) or the cross (0)
var GdGridRefine = 0;
//The centre, the step ratio in force, and the coarse ratio a step may widen to
var GdC = newArray(0);
var GdR = newArray(0);
var GdQ = newArray(0);
//The candidate being built or rendered, and the ranges its render proposed
var GdCur = newArray(0);
var GdPtLo = newArray(0);
var GdPtHi = newArray(0);
//What GuidedRender measured; GdOutN -1 when the routine does not count objects
var GdOutPct = 0;
var GdOutPx = 0;
var GdOutN = -1;
var GdFailMsg = "";
//The record: every setting that emptied (2), GdN values each, and with
//GdCovBand every one far smaller (3) or far bigger (4) than the benchmark.
//Survivors are not recorded; nothing is pruned on a success.
var GdTV = newArray(0);
var GdTO = newArray(0);
//This round's candidates, GdN values each
var GdKV = newArray(0);
var GdKN = 0;
//This round's survivors. GdVV, GdVLo and GdVHi hold GdN values each.
var GdVV = newArray(0);
var GdVLo = newArray(0);
var GdVHi = newArray(0);
var GdVN = newArray(0);
var GdVC = newArray(0);
var GdVPct = newArray(0);
var GdVCur = newArray(0);
var GdVObj = newArray(0);
var GdPick = 0;
//Editable on the round screen, not searched
var GdEdN = 0;
var GdEdLabel = newArray(0);
var GdEdVal = newArray(0);
var GdEdDigits = newArray(0);
var GdEdUnit = newArray(0);
//The size cutoff, in um2: the panels' steps (empty for a routine with no
//size cutoff), the value in force, and the panels' title
var GdSizeSteps = newArray(0);
var GdSize = 0;
var GdSizeTitle = "Smallest object area";
//What a round's window title starts with, before " - round n": a carrier
//running more than one search names each
var GdRoundTitle = "Smart settings";
/* A routine's own dropdown, asked on every round screen below the round's answer
 * and on the screen a round with nothing to show ends on. "" shows none. The
 * block only asks it: the answer is left in GdChoiceVal for the routine to read,
 * typically when a round hands on (GdHandOn). It changes no render, so it clears
 * no record. Puncta count's is the folder "Assess new image" draws from.
 */
var GdChoiceLabel = "";
var GdChoiceItems = newArray(0);
var GdChoiceVal = "";
/* Empty records kept to the image they were made on. The rule that
 * an empty render rules out everything stricter is true of the image it was
 * made on; carried to the next image it assumes that image is no brighter. For a
 * routine whose renders empty BY DESIGN on an image with nothing in it - Puncta
 * count's brightness cutoff on a control cell - one look at a control would rule
 * out the stricter settings every stained cell after it needs. True forgets
 * every empty record on a hand-on to another image (GdForgetEmpties); the
 * benchmark's records are kept either way.
 */
var GdEmptyLocal = false;
/* Thinning spaced by the LOG of coverage (for Puncta count). The
 * slots spread evenly across the survivors' coverage; on a cell with few
 * objects, coverage runs from a few pixels to thousands, and an even spread
 * by value put one frame near nothing and every other frame among hundreds of
 * specks (4 px to 8243 px on one No Uptake cell, ten of twelve
 * frames at 133 objects or more). Evenly in log terms the sparse end gets its
 * share. False: by value, as Setup's.
 */
var GdThinLog = false;
//Set before GdPruned: the candidate is the centre, which no bound prunes
var GdPrIsCentre = false;
/* THE BENCH (see the block head). Off: none of this is read. The marks are as
 * the bench window returns them. GdSide is how the rounds after a mark step:
 * 0 both ways (every image Refine), +1 toward more of the mask or -1 toward
 * less (every image marked up, or every one down), 2 where the rows differ:
 * toward each way GdSideRow asks, with the settings stepped against each
 * other as well.
 */
var GdBench = false;
var GD_MARK_REFINE = 1;
var GD_MARK_UP = 2;
var GD_MARK_DOWN = 3;
var GdSide = 0;
//Per row, the way the last mark asked its count to go: +1 more, -1 fewer, 0 Refine
var GdSideRow = newArray(0, 0);
//The survivor the bench window's mark is on (-1 none), and each row's mark there
var GdMarkAt = -1;
var GdMarkRow = newArray(0, 0);
/* The operator's bounds, kept apart from the records (GdTV, GdTO): the
 * settings, GdN values each; the type, 3 too few or 4 too many; the row it was
 * judged on (1, 2); and that row's count there. A bound prunes by its
 * settings for the pair (GdPruned) and filters by its count on its own row
 * (GdBenchFits).
 */
var GdBV = newArray(0);
var GdBT = newArray(0);
var GdBR = newArray(0);
var GdBK = newArray(0);
/* Per row, the count a Refine image holds while the other was marked up or
 * down (-1 none), within GD_HOLD either way, counted as count + 1 so that 0
 * holds at 0 (else more on one image would bring more
 * on the other).
 */
var GdHoldK = newArray(-1, -1);
var GD_HOLD = 1.5;
//The second row's folder, as GdChoiceVal is the first's
var GdChoiceVal2 = "";
//The survivors on the second image, by survivor: masks GdO<n>, pixels, coverage, objects
var GdVN2 = newArray(0);
var GdVC2 = newArray(0);
var GdVPct2 = newArray(0);
var GdVObj2 = newArray(0);
//The red line the next bench screen opens with
var GdBenchWarn = "";
/* The routine's, for the window: what an object is called, the pixel size for
 * a density (0: none), and how wide an object is in the pictures' pixels (0:
 * unknown), which the window's magnification is counted in, so cells at any
 * scale show their objects the same size.
 */
var GdUnit = "objects";
var GdPixelUm = 0;
var GdObjectPx = 0;
/* The bench's five options (see the block head): the rows blind, the marks by
 * outlined area with each row's selection pixels, the object color button's
 * words with the view it shows (1 the colors), how many rows, and rounds of only
 * what the window shows at once, with how many that is (GdFitCount). GdManyCol
 * is the column View many selections shows, -1 the current settings.
 */
var GdBenchBlind = false;
var GdBenchArea = false;
var GdRowPx = newArray(0, 0);
var GdBenchObjects = newArray(0);
var GdBenchObjectsAt = 0;
var GdBenchRows = 2;
var GdBenchFit = false;
var GdFitN = 0;
//The fewest a round tests with GdBenchFit, drawn smaller on a screen with less room
var GD_FITMIN = 3;
var GdManyCol = -1;
/* The gain a bench picture opens at (GuidedBase and GuidedOtherBase set
 * GdOutGain; 1 for a picture stretched as it is shown): a routine may keep
 * more range in the picture than it shows at first, so the window can show
 * less clipped. Per row, and per many-cells cell.
 */
var GdOutGain = 1;
var GdRowGain = newArray(1, 1);
var GdManyGain = newArray(0);
/* The bench window's view, kept between showings: each row's lens centre in
 * its picture's pixels (-1: the window puts it where the objects are
 * densest; forgotten when that row's cell changes), the magnification (an
 * index into the window's LEVELS; level 2 draws an object about 7 px across)
 * and the page. No brightness: the pictures show at their opening gain.
 */
var GdLensX = newArray(-1, -1);
var GdLensY = newArray(-1, -1);
var GdZoom = 2;
var GdPage = 0;
//"View many cells": what GuidedManyRender drew, a hidden mask GdY<k> per cell
var GdManyN = 0;
var GdManyRow = newArray(0);
var GdManyName = newArray(0);
var GdManyObj = newArray(0);
var GdManyPx = newArray(0);
var GdManyArea = newArray(0);
//The bench window's buttons and lines, and the many-cells view's one button
var GD_BENCH_RUN = "Run next round";
var GD_BENCH_NEW1 = "New selection for row 1";
var GD_BENCH_NEW2 = "New selection for row 2";
var GD_BENCH_MANY = "View many selections";
var GD_BENCH_ACCEPT = "Accept settings";
var GD_BENCH_BACK = "Back to Smart settings";
var GD_BENCH_NOMARK = "Mark a column first: click it to refine both images, then click an image again for more, again for fewer.";
var GD_BENCH_NOGREEN = "Accept takes a column marked Refine (green) on both images.";
//The same with the marks by outlined area (GdBenchArea), and with one row (GdBenchRows)
var GD_BENCH_NOMARK_AREA = "Mark a column first: click it to refine it, then click an image again to outline more, again to outline less.";
var GD_BENCH_NOGREEN_ONE = "Accept takes a column marked Refine (green).";
//The rows over View many selections' pictures on a blind bench
var GD_BENCH_OTHERS = "Other selections, drawn at random";
//The bench window's grey line while the macro works with it up (BenchLive), by the press
var GD_BENCH_BUSY = "Drawing the next round...";
var GD_BENCH_BUSY_NEW = "Opening the new selection...";
var GD_BENCH_BUSY_MANY = "Drawing other selections...";
var GD_BENCH_BUSY_WAIT = "Waiting for View many selections...";
/* Whether the bench window is still up from its last press, so that its next
 * showing goes into it (BenchLive). Set only by a real window: a harness's
 * answers put none up.
 */
var GdBenchOpen = false;
var GD_MARK_NAMES = newArray("", "Refine", "Refine upwards", "Refine downwards");
//A harness answers the bench window and the many-cells view, one answer a showing
var GdBenchScripted = newArray(0);
var GdBenchScriptedAt = 0;
/* The brightness every Smart settings picture shows at, as presses of Increase
 * brightness: Setup's
 * presses, ShBrightCount and its two neighbours, here GdBrightCount, GdBrightLo
 * and GdBrightTop. Press 0 is the picture's own range, GdViewLo and GdViewHi;
 * press 1 is ImageJ's own Auto, GdViewAutoLo and GdViewAutoHi, when its floor
 * is lower; every press after narrows the top on that floor by GD_BRIGHTSTEP.
 * Every press is composed onto press 0 or Auto, never onto the last press. Kept
 * for the rest of the run, journalled, and shared with a routine's own preview
 * (GdMeasureStyle), so a press on either screen carries to the other, as on
 * Setup's. Display only.
 */
var GdBrightSteps = 0;
var GdViewLo = 0;
var GdViewHi = 255;
var GdViewAutoLo = 0;
var GdViewAutoHi = 255;
//Setup's SH_BRIGHTSTEP and SH_BRIGHTNARROW: 28 presses at 0.72 leave 1/10000
//of the range, every pixel above the floor white
var GD_BRIGHTSTEP = 0.72;
var GD_BRIGHTNARROW = 28;
/* The windows' script, read once per run from the root the main menu passes:
 * Setup's thresholding windows, whose buttons, sections and wait the
 * measurement windows build on, then the measurement windows themselves.
 */
var GD_WINDOWS_SETUP = "1 ROI selection/Automated ROI selection/Thresholding windows.js";
var GD_WINDOWS_OWN = "Shared scripts/Measurement windows.js";
var GdWindowsSource = "";
/* The debug walk through a routine's thresholding steps (GdStepPause, at the
 * block's foot): armed by the routine for one preview render, the steps it
 * will take, the image and slice the channel copy beside them comes from, the
 * step window's buttons, and a harness's answer for it.
 */
var GdStepsNow = false;
var GdStepNames = newArray(0);
var GdStepSrc = "";
var GdStepSrcSlice = 0;
var GD_STEP_PREVIOUS = "Previous step";
var GD_STEP_NEXT = "Next step";
var GD_STEP_SKIP = "Skip to the outline";
var GD_STEP_CHANNEL = "Channel - step view";
var GdStepScripted = "";
//The manual preview's button for the walk, Setup's words (PV_STEPS)
var GD_STEPS = "Debug: Walk through thresholding steps";
//Round bookkeeping, as SmartSettings keeps it
var GdAutoWide = 0;
var GdJustNarrowed = false;
var GdNewImage = false;
var GdLogFresh = false;

/* THE CELL ENGINE'S RULES (see the block head), each off at its default.
 * Identity by the routine's GuidedKey() instead of GdKey(): the cell search's
 * is pixel-level (Detail and bridging in pixels), so two settings one render
 * apart are one candidate.
 */
var GdKeyHook = false;
//Later rounds built by GuidedBuildRound(); GuidedRoundDone() after every round's renders
var GdRoundHooks = false;
//The candidate GuidedRender is drawing, its place in GdKV; -1 for any other render
var GdCandAt = -1;
//The objects in "GdMask" from GuidedObjects(), when a render left GdOutN at -1
var GdCountHook = false;
/* TWO OUTLINES ARE ONE CHOICE when what differs between them, with every strip
 * up to 2 * GD_SAMESTRIP px wide worn away, covers no more than GD_SAMEUM2 um2
 * or GD_SAMEFRAC of the field, whichever is larger, and only at one object
 * count (Setup's ShSameLocal, used in place of Dice: a join
 * between two cells is a few pixels, and Dice cannot see it). GD_SAMEFRAC:
 * past round 1 the cell search showed panels with the same
 * count and the same coverage to a tenth of a percent, apart only by a speck
 * or a hole over 5 um2. Areas further apart than GD_SAMEPRE allows are not
 * compared. GdPxW and GdPxH are a rendered pixel's size in um, the routine's
 * to set. The Dice store is not used.
 */
var GdSameStrips = false;
var GD_SAMESTRIP = 2;
var GD_SAMEUM2 = 5;
var GD_SAMEFRAC = 0.001;
var GD_SAMEPRE = 0.98;
var GdPxW = 1;
var GdPxH = 1;
/* THE COUNT THE OPERATOR KEEPS PICKING (Setup's ShObjWant): after GdObjRun
 * Refine picks in a row at one object count on one image, only outlines with
 * that count are kept there, the current settings always. A mark up or down
 * lets it go. 0 is off.
 */
var GdObjRun = 0;
var GdObjPick = -1;
var GdObjRunN = 0;
var GdObjWant = -1;
/* THE PICK AS A COVERAGE BENCHMARK (Setup's ShCovRef): GdCovRef is the final
 * area, px, of the last Refine pick on this image (0 none). An outline more
 * than GdCovBand times bigger is recorded as GdTO 4, smaller as 3, so
 * everything further out that way is pruned unrendered. Refine new image sets
 * GdCovFromCur, and the next image's centre sets the benchmark from its own
 * area there. 0 is off.
 */
var GdCovBand = 0;
var GdCovRef = 0;
var GdCovFromCur = false;
//Every outline passed over on a Refine answer, by key, not rendered again on this image
var GdPassOn = false;
var GdPassKeys = newArray(0);
/* REFINE UPWARDS AND DOWNWARDS AS BOUNDS ON THE OUTLINED AREA of one image
 * (Setup's marks): a GdBT 3 (more of the image wanted) or 4 (less)
 * at the marked outline's settings, GdBK its area, GdBR 1. They prune by
 * settings as the bench's bounds do (GdPruned; never the centre), filter a
 * render by its area after it is made (GdJudgeArea), a new mark drops the
 * earlier bound it contradicts, and every bound goes with the image. GdMarkKind
 * is the mark answered (GD_MARK_*), GdBoundNote the red line for a round the
 * bounds left with the centre alone.
 */
var GdAreaMarks = false;
var GdMarkKind = 1;
var GdBoundNote = "";
/* THE SECOND AND THIRD CLICK AS BOUNDS ON THE OBJECT COUNT of one image
 * (for the nucleus step's Split more and Split less;
 * never with GdAreaMarks or the bench): a GdBT 3 (more objects wanted) or 4
 * (fewer) at the marked panel's settings, GdBK its object count, GdBR 1.
 * GdCountDir, per setting, is the routine's: +1 when raising it can only lower
 * the count, -1 when it can only raise it, 0 unknown (empty: all unknown). A
 * bound prunes unrendered along the known settings at its own value of every
 * unknown one (GdPruned; never the centre), and filters every other render by
 * its count (GdJudgeArea). The rounds after such a mark step toward the count
 * asked (GdSide, GdBuildSide); a mark between bounds on both sides halves
 * every step, a thin round there narrows where it would widen
 * (GdBenchNarrows), and a mark against an earlier bound drops it
 * (GdCountBound). Every bound goes with the image. GdMarkNames are the marks'
 * names on the painted round, the routine's to set.
 */
var GdCountMarks = false;
var GdCountDir = newArray(0);
var GdMarkNames = newArray("", "Refine", "Refine upwards", "Refine downwards");
//After round 1, the current settings picked at Refine double every step ("none of these")
var GdNoneDoubles = false;
//Per setting, the most a step may be after the round-1 pick; empty, or 0, is no cap
var GdRCap = newArray(0);
//An automatic widening keeps the round number, and the Log says why (GdWideWhy)
var GdWideKeepsRound = false;
var GdWideWhy = "";
var GD_WIDE_FEW = "Too few acceptable outlines found, searching wider";
var GD_WIDE_CLOSE = "Nothing new left this close to your pick, searching wider";
//A step within 1e-6 of the coarse spacing cannot widen: squared back, sqrt(q) falls a hair short
var GdWidenTol = false;
//Thinning gives each object count a slot first; the order is by final area, the current settings first
var GdThinCounts = false;
var GdOrderArea = false;
//Assess new image from a round with nothing to show starts a new image's first round
var GdNothingNew = true;
//That screen's message and its way on, the routine's; "" for the block's
var GdNothingText = "";
var GdNothingNext = "";
/* THE PAINTED SCREENS (Setup's): the size cutoff as panels, asked
 * before GuidedDefine measures; the round as a window of panels marked Refine,
 * Refine upwards or Refine downwards (FieldRound, Thresholding windows.js);
 * View many images, the routine's (GuidedViewMany). GdSourceTitle names the
 * routine's hidden picture the panels paint. GdBrightDarker presses of
 * Decrease brightness are offered below press 0. GdOutlineAt is the outline
 * colour, by position in GD_OUTLINE_NAMES, kept for the run as the brightness
 * is.
 */
var GdPainted = false;
var GdSourceTitle = "";
var GdBrightDarker = 0;
var GdOutlineAt = 0;
var GD_OUTLINE_NAMES = newArray("Yellow", "Magenta", "Cyan", "Red");
var GD_OUTLINE_RGB = newArray(16776960, 16711935, 65535, 16711680);
/* THE ROUTINE'S WAYS BACK (Image processing's segmentation searches: a method,
 * or a threshold, that does not work on these images is left without leaving
 * the macro). With GdBackTo set, the painted round carries a line of buttons
 * after GD_RETURN_TO, one for each of GdBackWords, each answering its GdBackTo
 * entry (one "Return to:" line), and the nothing-to-show
 * screen (GdNothingToShow) a choice of each. Taken, the search ends with
 * nothing accepted, its journal deleted, GdWentBack true and GdBackPressed the
 * answer, and the routine decides where back is. The settings stand as the
 * last pick wrote them.
 */
var GD_RETURN_TO = "Return to:";
var GdBackTo = newArray(0);
var GdBackWords = newArray(0);
var GdBackTips = newArray(0);
var GdBackPressed = "";
var GdWentBack = false;
/* ONE PANEL IS NO CHOICE (for the nucleus step: on sparse
 * nuclei every setting tried can give the same outlines, round after round).
 * With GdLoneSkip a round left with one panel, at its widest, is not shown:
 * the search hands on to the next image (GdHandOn) as Refine new image with
 * no mark would, but nothing is judged, so the centre, the steps and the round
 * number stay and the same round renders there (GdLoneHandOn). Before that it
 * widens as a round of the centre alone always does, on a new image's first
 * round too: steps carried to a new image can be too fine to draw anything
 * but the centre. GdLoneRun counts the rounds handed on since a round last
 * showed two panels or more; at GdLoneMax, the routine's (GdLoneBudget: its
 * other images, at most GD_LONE_MAX), the round is shown with a red line that
 * no image tried gave a choice (GdLoneText), and so is every one-panel round
 * after it until one with a choice is shown. Never handed on: a round
 * answering a mark on its image (a bound: its red line says what could not be
 * found), a round built with nothing but its centre, which no image can
 * better, and the bench. GdLoneHanded says the last return was one;
 * GdLoneWhat is what the routine calls the thing a round is on (an image, a
 * selection), for the Log and the red line. Not journalled: a resume counts
 * from 0 again.
 */
var GdLoneSkip = false;
var GdLoneMax = 0;
var GdLoneRun = 0;
var GdLoneHanded = false;
var GdLoneWhat = "image";
/* The most rounds handed on in a row: a round costs about 5 s on one set's
 * fields and 8 to 12 s on 2464 x 2056 fields in the
 * nucleus step, so the wait before the red line stays under about a minute
 */
var GD_LONE_MAX = 5;
//A harness answers the painted round and size windows, one answer a showing, in order
var GdPaintedScripted = newArray(0);
var GdPaintedScriptedAt = 0;
var GdSizesScripted = newArray(0);
var GdSizesScriptedAt = 0;
//The spec the last painted window was handed, for a harness that builds it
var GdSpecSeen = "";
var GD_MANY = "View many images";
var GD_DARKER = "Darker";
var GD_SIZE_DONE = "Use this size";
var GD_CURRENT = "Current settings";
var GD_DISC_NOTE = "The white circle is the smallest allowed object";
var GD_PAINTED_NOTE = "Each panel uses different settings. Click the panel with the best outlines: once to refine around it, twice to look for more signal, three times for less. Repeat until the outlines look right, and check a few other images before you finish";
var GD_NOMARK = "Click a panel first: once for Refine, twice for Refine upwards, three times for Refine downwards";
var GD_NOGREEN = "Click the panel you want until it is marked Refine (green), then accept";
//True while GdJournalLoad calls GuidedDefine: the journal holds the ranges
var GdLoading = false;

//A round shows at most this many outlines; more cannot be compared by eye
var GD_MAXSHOW = 12;
//Dice at or above which two outlines count as one choice
var GD_SAME = 0.99;
//A step ratio below this is treated as converged for that setting
var GD_MINSTEP = 1.05;
//Fewer distinct outlines than this is not a choice, and the search widens
var GD_MINSHOW = 4;
//Consecutive automatic widenings before the operator is shown what there is
var GD_MAXWIDE = 3;
//How many survivors nearest a coverage target GdThin chooses between
var GD_THINNEAR = 3;
//The round window's three ways on, Setup's words (SH_REFINE, SH_NEXT, SH_DONE)
var GD_REFINE = "Refine current image";
var GD_NEXT = "Refine new image";
var GD_DONE = "Accept outlines, exit smart settings";
//Not a button: the automatic widening's own answer (GdTakePick).
var GD_WIDER = "Search wider";
var GD_BRIGHTER = "Brighter";
var GD_RESET = "Reset";
var GD_STOP = "Stop Smart settings";
var GD_NEWIMAGE = "Assess new image";
//The routine's offer to resume; the round number is appended
var GD_RESUME = "Resume Smart settings at round ";
//Set by the routine, with GdActive and GdStart, when the operator resumes
var GdResume = false;
//Left by GdJournalCheck: the image to open first, the round resumed at
//(0-based), and the journal's lines, which a routine may read its own keys from
var GdResumeImage = "";
var GdResumeRound = 0;
var GdJLines = newArray(0);
//Set by GdJournalLoad when the journal holds a round screen for the image open
var GdResumeShow = false;
//The journal as it is built, and the flag a misread list sets
var GdJText = "";
var GdJBad = false;

/* A new search in a macro that runs more than one (see the block head): every
 * option and every piece of a search's state back to its declared default.
 * The run-wide brightness and outline colour, the window script, the debug
 * walk's state and a harness's answers stay, as they would between two
 * sessions of one search.
 */
function GdNewSearch() {
	GdActive = false;
	GdStart = false;
	GdHandOn = false;
	GdResume = false;
	GdRound = 0;
	GdAutoWide = 0;
	GdJustNarrowed = false;
	GdNewImage = false;
	GdN = 0;
	GdGridRefine = 0;
	GdOutPct = 0;
	GdOutPx = 0;
	GdOutN = -1;
	GdFailMsg = "";
	GdKN = 0;
	GdPick = 0;
	GdEdN = 0;
	GdSize = 0;
	GdSizeTitle = "Smallest object area";
	GdRoundTitle = "Smart settings";
	GdChoiceLabel = "";
	GdChoiceVal = "";
	GdEmptyLocal = false;
	GdThinLog = false;
	GdPrIsCentre = false;
	GdBench = false;
	GdBenchBlind = false;
	GdBenchArea = false;
	GdRowPx = newArray(0, 0);
	GdBenchObjects = newArray(0);
	GdBenchObjectsAt = 0;
	GdBenchRows = 2;
	GdBenchFit = false;
	GdFitN = 0;
	GdManyCol = -1;
	GdSide = 0;
	GdMarkAt = -1;
	GdChoiceVal2 = "";
	GdBenchWarn = "";
	GdUnit = "objects";
	GdPixelUm = 0;
	GdObjectPx = 0;
	GdOutGain = 1;
	GdZoom = 2;
	GdPage = 0;
	GdManyN = 0;
	GdResumeImage = "";
	GdResumeRound = 0;
	GdResumeShow = false;
	GdJText = "";
	GdJBad = false;
	GdName = newArray(0);
	GdLo = newArray(0);
	GdHi = newArray(0);
	GdOff = newArray(0);
	GdDir = newArray(0);
	GdDigits = newArray(0);
	GdFixed = newArray(0);
	GdLevels = newArray(0);
	GdC = newArray(0);
	GdR = newArray(0);
	GdQ = newArray(0);
	GdCur = newArray(0);
	GdPtLo = newArray(0);
	GdPtHi = newArray(0);
	GdTV = newArray(0);
	GdTO = newArray(0);
	GdKV = newArray(0);
	GdVV = newArray(0);
	GdVLo = newArray(0);
	GdVHi = newArray(0);
	GdVN = newArray(0);
	GdVC = newArray(0);
	GdVPct = newArray(0);
	GdVCur = newArray(0);
	GdVObj = newArray(0);
	GdEdLabel = newArray(0);
	GdEdVal = newArray(0);
	GdEdDigits = newArray(0);
	GdEdUnit = newArray(0);
	GdSizeSteps = newArray(0);
	GdChoiceItems = newArray(0);
	GdSideRow = newArray(0, 0);
	GdMarkRow = newArray(0, 0);
	GdBV = newArray(0);
	GdBT = newArray(0);
	GdBR = newArray(0);
	GdBK = newArray(0);
	GdHoldK = newArray(-1, -1);
	GdVN2 = newArray(0);
	GdVC2 = newArray(0);
	GdVPct2 = newArray(0);
	GdVObj2 = newArray(0);
	GdRowGain = newArray(1, 1);
	GdManyGain = newArray(0);
	GdLensX = newArray(-1, -1);
	GdLensY = newArray(-1, -1);
	GdManyRow = newArray(0);
	GdManyName = newArray(0);
	GdManyObj = newArray(0);
	GdManyPx = newArray(0);
	GdManyArea = newArray(0);
	GdJLines = newArray(0);
	GdKeyHook = false;
	GdRoundHooks = false;
	GdCandAt = -1;
	GdCountHook = false;
	GdSameStrips = false;
	GdPxW = 1;
	GdPxH = 1;
	GdObjRun = 0;
	GdObjPick = -1;
	GdObjRunN = 0;
	GdObjWant = -1;
	GdCovBand = 0;
	GdCovRef = 0;
	GdCovFromCur = false;
	GdPassOn = false;
	GdPassKeys = newArray(0);
	GdAreaMarks = false;
	GdMarkKind = 1;
	GdBoundNote = "";
	GdCountMarks = false;
	GdCountDir = newArray(0);
	GdMarkNames = Array.copy(GD_MARK_NAMES);
	GdNoneDoubles = false;
	GdRCap = newArray(0);
	GdWideKeepsRound = false;
	GdWideWhy = "";
	GdWidenTol = false;
	GdThinCounts = false;
	GdOrderArea = false;
	GdNothingNew = true;
	GdNothingText = "";
	GdNothingNext = "";
	GdPainted = false;
	GdSourceTitle = "";
	GdBrightDarker = 0;
	GdBackTo = newArray(0);
	GdBackWords = newArray(0);
	GdBackTips = newArray(0);
	GdBackPressed = "";
	GdWentBack = false;
	GdLoneSkip = false;
	GdLoneMax = 0;
	GdLoneRun = 0;
	GdLoneHanded = false;
	GdLoneWhat = "image";
	GdLoading = false;
}

/* Entry. See the block head for how a routine calls it and what it returns to. */
function GuidedRun() {
	GdHandOn = false;
	GdLoneHanded = false;
	if (GdStart) {
		GdStart = false;
		//Resumed, or fresh; a fresh start discards any journal
		grOk = false;
		if (GdResume) {
			GdResume = false;
			grOk = GdJournalLoad();
		}
		if (!grOk) {
			GdJournalDelete();
			grOk = GdSetUp();
		}
		/* Nothing to apply on this path: GdC may never have been set. The routine's
		 * own settings stand, and the manual screen takes over.
		 */
		if (!grOk) {
			GuidedRelease();
			GdLogEnd();
			GdActive = false;
			return;
		}
	}
	while (GdActive) {
		setBatchMode(true);
		/* A ROUND SCREEN RESUMED FROM THE JOURNAL skips everything up to the
		 * screen: its outlines are redrawn from their settings, and the checks
		 * below passed when it was first built. Run again they would not give
		 * the same answer - GdNewImage, for one, is cleared by then.
		 */
		grShown = false;
		if (GdResumeShow) {
			GdResumeShow = false;
			GdJournalRebuild();
			grShown = true;
		}
		if (!grShown) {
			//The state this round renders from, before it renders
			GdJournalSave(false, true);
			GdLogStart();
			GdKV = newArray(0);
			GdKN = 0;
			if (GdRound == 0) GuidedRoundOne();
			if (GdRound > 0) {
				if (GdRoundHooks) {
					GuidedBuildRound();
				} else {
					GdBuildRound();
				}
			}
			grKept = GdRunRound();
			GdLogEnd();
			grTwo = GdTwoRowFit();
			if (grTwo) grKept = GdFoldRows();
			grWasNew = GdNewImage;
			GdNewImage = false;
			/* THE BENCH'S MARKS, read off each image's count (GdBenchFilter): what
			 * moves an image against its mark goes. -1 when no row is held to
			 * anything, and the checks below run as before. Nothing moving every
			 * image as marked: widen, as a thin round does, up to GD_MAXWIDE
			 * times; then the nearest misses, with a line that says so. A round
			 * that found what was asked is shown however few it holds.
			 */
			grFit = -1;
			if (GdBench) {
				if (GdRound > 0) grFit = GdBenchFilter();
			}
			if (grFit == 0) {
				grWiden = false;
				if (GdAutoWide < GD_MAXWIDE) {
					if (GdCanWiden()) grWiden = true;
				}
				//The tests of a round the window's size are shown, not made again
				if (GdBenchFit) {
					if (GdVN.length > 1) grWiden = false;
				}
				if (grWiden) {
					GdAutoWide = GdAutoWide + 1;
					GdClearSurvivors();
					GdTakePick(GD_WIDER);
					continue;
				}
				GdBenchMisses();
			}
			if (grFit >= 0) grKept = GdVN.length;
			/* TOO THIN TO BE A CHOICE: widen and go again, without showing it. Round 1
			 * already spans the whole range and is excluded. One survivor that IS the
			 * centre is convergence, handled below; a round asked for by picking the
			 * centre is thin on purpose (GdJustNarrowed). On the bench between two
			 * bounds, "widen" narrows (GdTakePick, GdCanWiden): the answer lies
			 * between them, and wider steps only land on what they rule out.
			 */
			if (GdRound > 0) {
				grThin = false;
				if (grKept < GD_MINSHOW) grThin = true;
				if (grKept == 1) {
					if (GdVCur[0] == 1) grThin = false;
				}
				if (GdJustNarrowed) grThin = false;
				if (grFit >= 0) grThin = false;
				if (GdBenchFit) grThin = false;
				if (grThin) {
					if (GdAutoWide < GD_MAXWIDE) {
						if (GdCanWiden()) {
							GdAutoWide = GdAutoWide + 1;
							GdClearSurvivors();
							GdTakePick(GD_WIDER);
							if (GdWideKeepsRound) GdWideWhy = GD_WIDE_FEW;
							continue;
						}
					}
				}
			}
			if (grKept == 0) {
				GuidedRelease();
				GdNothingToShow();
				if (GdHandOn) return;
				continue;
			}
			/* ONLY THE CENTRE SURVIVED: a local maximum, not an answer. The operator has
			 * not accepted it, or they would have said so. Widen, unless already at the
			 * widest, and never on the first round of a new image, whose neighbourhood
			 * was pruned by the previous image's evidence - except with GdLoneSkip,
			 * since one panel is no choice wherever it is, and steps carried to a new
			 * image can be too fine to draw anything but the centre. The bench's
			 * misses were already widened for.
			 */
			grLone = false;
			if (GdRound > 0) {
				if (grFit < 0) grLone = true;
			}
			grNewHolds = grWasNew;
			if (GdLoneSkip) grNewHolds = false;
			if (grLone) {
				if (grKept == 1) {
					if (GdVCur[0] == 1) {
						if (!grNewHolds) {
							if (GdCanWiden()) {
								GdClearSurvivors();
								GdTakePick(GD_WIDER);
								if (GdWideKeepsRound) GdWideWhy = GD_WIDE_CLOSE;
								continue;
							}
						}
					}
				}
			}
			/* THE MARK COULD NOT BE MET (GdAreaMarks, GdCountMarks): the centre
			 * alone, at the widest, with a bound in force, said in red on the
			 * screen.
			 */
			GdBoundNote = "";
			grMarks = GdAreaMarks;
			if (GdCountMarks) grMarks = true;
			if (grMarks) {
				if (GdRound > 0) {
					if (grKept == 1) {
						if (GdVCur[0] == 1) GdBoundNote = GdBoundNoteText();
					}
				}
			}
			GdThin();
			GdOrder();
			//The bench: the same settings on the second image, unless the filter
			//already rendered them there (GdReorder carries those masks along)
			if (GdBench) {
				if (GdVN2.length != GdVN.length) GdBenchOther();
			}
			/* ONE PANEL IS NO CHOICE (GdLoneSkip): handed on to the next image
			 * unshown, nothing judged, or shown with the red line that says so
			 * once no image is left to try (GdLoneMax)
			 */
			grOne = GdLoneCheck();
			if (grOne == 1) {
				GdLoneHandOn();
				return;
			}
			if (grOne == 2) GdBoundNote = GdLoneText();
			/* The screen about to be shown, so a crash while the operator chooses
			 * costs a redraw of these few outlines, not the round.
			 */
			GdJournalSave(true, true);
		}
		/* THE BENCH answers with a mark, not a pick, and never hands on: a new
		 * cell for either row is taken inside GdShowBench.
		 */
		if (GdBench) {
			grAct = GdShowBench();
			GdAutoWide = 0;
			GdTakeMark();
			//The marked settings are read; the masks of both rows go
			GdClearSurvivors();
			GuidedApply();
			if (grAct == GD_BENCH_ACCEPT) {
				GdFinish();
				continue;
			}
			if (GdConverged()) GdTakePick(GD_WIDER);
			continue;
		}
		//A screen ends any widening; its reason is spent
		GdWideWhy = "";
		//A choice shown ends a run of one-panel rounds handed on (GdLoneSkip)
		if (GdVN.length > 1) GdLoneRun = 0;
		grAct = GdShowPainted();
		//The routine's ways back (GdBackTo): nothing learned, nothing accepted
		grBack = GdIsBack(grAct);
		if (grBack) {
			GdBackPressed = grAct;
			GdWentBack = true;
			GdActive = false;
			GdJournalDelete();
			continue;
		}
		/* What the screen taught, with the cell engine's rules, before GdTakePick
		 * moves the centre to the pick: the outlines passed over, the pick's count,
		 * the benchmark and the mark's bound, in that order, since Refine new image
		 * forgets the first three and a bound belongs to the image it was made on.
		 */
		GdPassRecord(grAct);
		GdObjLearn(grAct);
		GdCovSet(grAct);
		GdBoundRecord(grAct);
		GdAutoWide = 0;
		GdTakePick(grAct);
		if (grAct != GD_WIDER) GuidedApply();
		if (grAct == GD_NEXT) {
			GdNewImage = true;
			GdHandOn = true;
			GdForgetEmpties();
			//With no image: the next is not chosen yet, and a resume should not
			//put the operator back on the one they left
			GdJournalSave(false, false);
			return;
		}
		if (grAct == GD_DONE) {
			GdFinish();
			continue;
		}
		//Every step too small to draw a different picture: a local maximum too
		if (GdConverged()) {
			GdTakePick(GD_WIDER);
			if (GdWideKeepsRound) GdWideWhy = GD_WIDE_CLOSE;
		}
	}
	GuidedRelease();
}

/* The routine's own set-up, then the size cutoff from a stack of discs, once
 * per session. Returns false when this image cannot be searched, having said
 * why.
 */
function GdSetUp() {
	GdRound = 0;
	GdAutoWide = 0;
	GdNewImage = false;
	GdJustNarrowed = false;
	GdLoneRun = 0;
	//Nothing learned on an image is carried into a new session
	GdForgetImage();
	GdMarkKind = GD_MARK_REFINE;
	/* THE PAINTED SIZE PANELS come first, before GuidedDefine measures: a routine
	 * may measure at the size. GuidedEdited puts it into the routine.
	 */
	if (GdPainted) {
		if (GdSizeSteps.length > 0) {
			GdSize = GdPickSizePanels();
			suMoved = GuidedEdited();
		}
	}
	GdFailMsg = "";
	suOk = GuidedDefine();
	if (!suOk) {
		Dialog.createNonBlocking("Smart settings");
		Dialog.addMessage(GdFailMsg, 12, "black");
		PlaceOperatorDialog();
		Dialog.show();
		return false;
	}
	GdCur = newArray(GdN);
	GdPtLo = newArray(GdN);
	GdPtHi = newArray(GdN);
	GdR = newArray(GdN);
	GdQ = newArray(GdN);
	for (suI = 0; suI < GdN; suI++) {
		GdQ[suI] = GdCoarse(suI);
		GdR[suI] = GdQ[suI];
	}
	GdTV = newArray(0);
	GdTO = newArray(0);
	//The bench's bounds, holds and lenses belong to the cells they were made on
	GdForgetBounds(0);
	GdSide = 0;
	GdSideRow = newArray(0, 0);
	GdLensX = newArray(-1, -1);
	GdLensY = newArray(-1, -1);
	return true;
}

/* Setting i's coarse step ratio: its range split into GdLevels levels, in log
 * terms. A fixed interval has none, and 1 keeps it out of every rule that
 * narrows, widens or converges a ratio.
 */
function GdCoarse(coI) {
	if (GdFixed[coI] > 0) return 1;
	if (GdLo[coI] <= 0) return 1;
	if (GdHi[coI] <= GdLo[coI]) return 1;
	coN = GdLevels[coI];
	if (coN < 1) coN = 3;
	return pow(GdHi[coI] / GdLo[coI], 1 / coN);
}

/* Level k of setting i, from 0. A ratio setting: the centre of the k-th of its
 * GdLevels parts of the log range, as Setup's ShLevel places thirds. A fixed
 * interval: its k-th value from GdLo.
 */
function GdLevel(lvI, lvK) {
	if (GdFixed[lvI] > 0) return GdLo[lvI] + lvK * GdFixed[lvI];
	lvN = GdLevels[lvI];
	if (lvN < 1) lvN = 3;
	return GdLo[lvI] * pow(GdHi[lvI] / GdLo[lvI], (2 * lvK + 1) / (2 * lvN));
}

//How many values a fixed-interval setting takes, GdLo to GdHi
function GdLadderN(lnI) {
	if (GdFixed[lnI] <= 0) return 1;
	return round((GdHi[lnI] - GdLo[lnI]) / GdFixed[lnI]) + 1;
}

/* GdCur, tidied and, when asked, clamped, onto the end of this round's list.
 * The centre is added unclamped: the operator's own values may sit outside the
 * range, and they are what "current" means.
 */
function GdAddCand(acClamp) {
	for (acI = 0; acI < GdN; acI++) {
		acV = GdCur[acI];
		if (acClamp) acV = GdClamp(acV, acI);
		acF = pow(10, GdDigits[acI]);
		GdCur[acI] = round(acV * acF) / acF;
	}
	GdKV = Array.concat(GdKV, GdCur);
	GdKN = GdKN + 1;
}

//Into [lo, hi]; a setting's off, 0, is outside its range and kept as it is
function GdClamp(clV, clI) {
	if (GdOff[clI] == 1) {
		if (clV <= 0) return 0;
	}
	if (clV < GdLo[clI]) clV = GdLo[clI];
	if (clV > GdHi[clI]) clV = GdHi[clI];
	return clV;
}

/* One step up or down. A fixed interval steps to the next value of its own in
 * that direction, and stays put at an end, which makes the candidate a repeat
 * of one already listed. Otherwise multiplicative, except that a setting with an
 * off steps up from it to the bottom of its range, and down below that range
 * onto it.
 */
function GdStep(stI, stV, stUp) {
	if (GdFixed[stI] > 0) {
		stN = GdLadderN(stI);
		stTol = 0.000001 * GdFixed[stI];
		if (stUp) {
			for (stK = 0; stK < stN; stK++) {
				stL = GdLevel(stI, stK);
				if (stL > stV + stTol) return stL;
			}
			return stV;
		}
		for (stK = stN - 1; stK >= 0; stK--) {
			stL = GdLevel(stI, stK);
			if (stL < stV - stTol) return stL;
		}
		return stV;
	}
	if (GdOff[stI] == 1) {
		if (stUp) {
			if (stV <= 0) return GdLo[stI];
			return stV * GdR[stI];
		}
		if (stV <= 0) return 0;
		stDown = stV / GdR[stI];
		if (stDown < GdLo[stI]) return 0;
		return stDown;
	}
	if (stUp) return stV * GdR[stI];
	return stV / GdR[stI];
}

//True when setting i still steps in a later round
function GdMoves(mvI) {
	if (GdFixed[mvI] > 0) return true;
	if (GdR[mvI] >= GD_MINSTEP) return true;
	return false;
}

/* A later round, the centre first. With GdGridRefine, every combination of one
 * step down, none and one step up on each setting that still moves, setting 0
 * changing slowest; otherwise one step each way on each such setting. Every
 * setting moves every round; none is tuned in a stage of its own.
 */
function GdBuildRound() {
	for (brJ = 0; brJ < GdN; brJ++) GdCur[brJ] = GdC[brJ];
	GdAddCand(false);
	//A round the window's size: the routine's own few tests, whatever the mark
	if (GdBenchFit) {
		GdFitFloor();
		GuidedFitRound();
		return;
	}
	//The bench after an up or down mark: the ways asked only
	if (GdBench) {
		if (GdSide != 0) {
			GdBuildDirected();
			return;
		}
	}
	//After a count mark (GdCountMarks): toward the count asked only
	if (GdCountMarks) {
		if (GdSide != 0) {
			GdBuildSide(GdSide);
			return;
		}
	}
	if (GdGridRefine == 1) {
		brAll = pow(3, GdN);
		brOff = newArray(GdN);
		for (brK = 0; brK < brAll; brK++) {
			//brK's digits in base 3, setting 0 the most significant: -1, 0, +1
			brRest = brK;
			for (brJ = GdN - 1; brJ >= 0; brJ--) {
				brOff[brJ] = (brRest % 3) - 1;
				brRest = floor(brRest / 3);
			}
			//The all-zero combination is the centre, listed first, and a step on a
			//setting that no longer moves is not taken
			brAny = false;
			brStill = false;
			for (brJ = 0; brJ < GdN; brJ++) {
				if (brOff[brJ] != 0) {
					brAny = true;
					brMv = GdMoves(brJ);
					if (!brMv) brStill = true;
				}
			}
			if (!brAny) continue;
			if (brStill) continue;
			for (brJ = 0; brJ < GdN; brJ++) {
				GdCur[brJ] = GdC[brJ];
				if (brOff[brJ] > 0) GdCur[brJ] = GdStep(brJ, GdC[brJ], true);
				if (brOff[brJ] < 0) GdCur[brJ] = GdStep(brJ, GdC[brJ], false);
			}
			GdAddCand(true);
		}
		return;
	}
	for (brI = 0; brI < GdN; brI++) {
		brMv = GdMoves(brI);
		if (!brMv) continue;
		for (brS = 0; brS < 2; brS++) {
			for (brJ = 0; brJ < GdN; brJ++) GdCur[brJ] = GdC[brJ];
			brUp = false;
			if (brS == 0) brUp = true;
			GdCur[brI] = GdStep(brI, GdC[brI], brUp);
			GdAddCand(true);
		}
	}
}

/* HOW MANY SETTINGS A ROUND TESTS with GdBenchFit, so there is no second page
 * to turn to: as many columns as the bench window shows at once on
 * this screen (BenchRound.holds), from GD_FITMIN, which it then draws smaller,
 * to GD_MAXSHOW. One more than GD_FITMIN with no screen.
 */
function GdFitCount() {
	fcSpec = GdBenchSpec("");
	fcOut = GdWindowsCall("(function() { try { return '' + BenchRound.holds(" + fcSpec + ", " + d2s(GD_MAXSHOW, 0) + "); } catch (e) { return 'ERROR|' + e; } })();");
	fcN = parseInt(fcOut);
	if (isNaN(fcN)) exit("Smart settings could not measure its comparison window:\n \n" + fcOut);
	if (fcN < 1) fcN = GD_FITMIN + 1;
	fcN = minOf(GD_MAXSHOW, maxOf(GD_FITMIN, fcN));
	return fcN;
}

/* No step under a third of the coarse one, in log terms, with GdBenchFit: a
 * finer one mostly draws an outline already there, and a round has few tests to
 * lose. On ten mitochondria selections it took the rounds left with one column
 * from 5% to none, at four columns.
 */
function GdFitFloor() {
	for (ffI = 0; ffI < GdN; ffI++) GdR[ffI] = maxOf(GdR[ffI], pow(GdQ[ffI], 1 / 3));
}

/* A DIRECTED ROUND (the bench, after a mark with an image up or down; the
 * centre already listed). Every image marked the same way (GdSide +1 or -1):
 * one-sided, GdBuildSide. The rows asking different things (GdSide 2): one
 * side for each way a row asks (both, for up on one and down on the other),
 * then the settings stepped against each other (GdBuildPairs), since a step
 * on one setting moves every image's mask the same way. The bounds then prune
 * the side that cannot be (GdPruned), and the counts decide (GdBenchFilter).
 */
function GdBuildDirected() {
	if (GdSide != 2) {
		GdBuildSide(GdSide);
		return;
	}
	bdUp = false;
	bdDown = false;
	for (bdR = 0; bdR < GdSideRow.length; bdR++) {
		if (GdSideRow[bdR] > 0) bdUp = true;
		if (GdSideRow[bdR] < 0) bdDown = true;
	}
	if (bdUp) GdBuildSide(1);
	if (bdDown) GdBuildSide(-1);
	GdBuildPairs();
}

/* A ONE-SIDED ROUND toward bsSide. The operator said "close, but not here", so
 * nothing narrows: each directed setting that still moves goes one and two
 * steps toward bsSide, an undirected one (a partition, which no mark says
 * anything about) one step each way, and then every directed setting one step
 * at once. Two step sizes, so a round reaches an answer that "close" put
 * further off. A step past an end clamps onto it and becomes a repeat, which
 * GdRunRound skips. After a count mark (GdCountMarks) the side is the count's,
 * and a setting's direction its GdCountDir (GdSideDir).
 */
function GdBuildSide(bsSide) {
	for (bsI = 0; bsI < GdN; bsI++) {
		bsMv = GdMoves(bsI);
		if (!bsMv) continue;
		for (bsJ = 0; bsJ < GdN; bsJ++) GdCur[bsJ] = GdC[bsJ];
		bsDir = GdSideDir(bsI);
		if (bsDir == 0) {
			GdCur[bsI] = GdStep(bsI, GdC[bsI], true);
			GdAddCand(true);
			for (bsJ = 0; bsJ < GdN; bsJ++) GdCur[bsJ] = GdC[bsJ];
			GdCur[bsI] = GdStep(bsI, GdC[bsI], false);
			GdAddCand(true);
			continue;
		}
		bsUp = GdSideUp(bsI, bsSide);
		GdCur[bsI] = GdStep(bsI, GdC[bsI], bsUp);
		GdAddCand(true);
		bsOne = GdCur[bsI];
		GdCur[bsI] = GdStep(bsI, bsOne, bsUp);
		GdAddCand(true);
	}
	bsMoved = 0;
	for (bsJ = 0; bsJ < GdN; bsJ++) GdCur[bsJ] = GdC[bsJ];
	for (bsI = 0; bsI < GdN; bsI++) {
		bsDir = GdSideDir(bsI);
		if (bsDir == 0) continue;
		bsMv = GdMoves(bsI);
		if (!bsMv) continue;
		bsUp = GdSideUp(bsI, bsSide);
		GdCur[bsI] = GdStep(bsI, GdC[bsI], bsUp);
		bsMoved = bsMoved + 1;
	}
	//One setting moved alone is already listed
	if (bsMoved > 1) GdAddCand(true);
}

/* SETTINGS STEPPED AGAINST EACH OTHER: every two directed settings that still
 * move, one a step toward more of the mask and the other a step toward less,
 * both ways round. One setting moves every image's mask the same way, so only
 * a trade between two can give one image more objects and another fewer: a
 * lower Local intensity with a higher Brightness cutoff, say, keeps more dim
 * objects where the background is quiet and fewer where it is not. That a
 * trade parts two images is [ASSUMED]; the counts on both images decide what
 * is shown (GdBenchFilter). A setting at the end of its range repeats an
 * earlier candidate, which GdRunRound skips.
 */
function GdBuildPairs() {
	for (bpI = 0; bpI < GdN; bpI++) {
		if (GdDir[bpI] == 0) continue;
		bpMi = GdMoves(bpI);
		if (!bpMi) continue;
		for (bpJ = bpI + 1; bpJ < GdN; bpJ++) {
			if (GdDir[bpJ] == 0) continue;
			bpMj = GdMoves(bpJ);
			if (!bpMj) continue;
			for (bpS = 1; bpS >= -1; bpS = bpS - 2) {
				for (bpK = 0; bpK < GdN; bpK++) GdCur[bpK] = GdC[bpK];
				bpUp = GdSideUp(bpI, bpS);
				GdCur[bpI] = GdStep(bpI, GdC[bpI], bpUp);
				bpT = 0 - bpS;
				bpUp = GdSideUp(bpJ, bpT);
				GdCur[bpJ] = GdStep(bpJ, GdC[bpJ], bpUp);
				GdAddCand(true);
			}
		}
	}
}

/* Whether raising setting i steps toward suSide: toward more of the mask (+1)
 * a setting that grows it (GdDir -1) goes up, toward less (-1) one that
 * shrinks it (+1) does. After a count mark, more or fewer objects, by
 * GdCountDir (GdSideDir).
 */
function GdSideUp(suI, suSide) {
	suDir = GdSideDir(suI);
	if (suSide > 0) {
		if (suDir < 0) return true;
		return false;
	}
	if (suDir > 0) return true;
	return false;
}

/* Setting i's direction for a directed round: GdDir, which the mask moves by;
 * with GdCountMarks its GdCountDir, which the count moves by (0 when the
 * routine gave none).
 */
function GdSideDir(sdI) {
	if (!GdCountMarks) return GdDir[sdI];
	if (GdCountDir.length != GdN) return 0;
	return GdCountDir[sdI];
}

//GdCur's identity: its values at their kept decimals. Two with one key are one render.
function GdKey() {
	kyOut = "";
	for (kyI = 0; kyI < GdN; kyI++) kyOut = kyOut + d2s(GdCur[kyI], GdDigits[kyI]) + "|";
	return kyOut;
}

/* Renders every candidate that is neither a repeat nor pruned, records the
 * failures, and keeps the distinct survivors as hidden masks GdM<n>. Returns
 * how many it kept. A round that keeps nothing discards its own records: an
 * image with nothing in it empties everything, and that says nothing about the
 * settings.
 */
function GdRunRound() {
	GdClearSurvivors();
	rrTab0 = GdTO.length;
	rrKeys = newArray(GdKN);
	rrTests = 0;
	rrOf = GdKN;
	if (GdBenchFit) rrOf = minOf(GdKN, GdFitN);
	for (rrI = 0; rrI < GdKN; rrI++) {
		rrAt = rrI;
		//As many tests as the window shows at once; a repeat or a pruned one is none
		if (GdBenchFit) {
			if (rrTests >= GdFitN) break;
			rrAt = rrTests;
		}
		rrInfo = "Combination " + d2s(rrAt + 1, 0) + " of " + d2s(rrOf, 0);
		GdProgress(rrAt, rrOf, rrInfo);
		for (rrJ = 0; rrJ < GdN; rrJ++) GdCur[rrJ] = GdKV[rrI * GdN + rrJ];
		if (GdKeyHook) {
			rrKey = GuidedKey();
		} else {
			rrKey = GdKey();
		}
		rrKeys[rrI] = rrKey;
		rrRepeat = false;
		for (rrJ = 0; rrJ < rrI; rrJ++) {
			if (rrKeys[rrJ] == rrKey) rrRepeat = true;
		}
		if (rrRepeat) continue;
		//Passed over on this image already (GdPassOn); never the centre
		if (GdPassOn) {
			if (rrI > 0) {
				rrPassed = GdPassed(rrKey);
				if (rrPassed) continue;
			}
		}
		GdPrIsCentre = false;
		if (rrI == 0) GdPrIsCentre = true;
		rrPruned = GdPruned();
		if (rrPruned) continue;
		for (rrJ = 0; rrJ < GdN; rrJ++) {
			GdPtLo[rrJ] = -1;
			GdPtHi[rrJ] = -1;
		}
		GdOutPct = 0;
		GdOutPx = 0;
		GdOutN = -1;
		GdCandAt = rrI;
		rrTests = rrTests + 1;
		GuidedRender();
		GdCandAt = -1;
		if (!isOpen("GdMask")) exit("Smart settings made no mask. This is a bug in FluoroMAP, not in your settings.");
		rrOut = 0;
		if (GdOutPx == 0) rrOut = 2;
		if (rrOut > 0) {
			GdTV = Array.concat(GdTV, GdCur);
			GdTO = Array.concat(GdTO, rrOut);
			close("GdMask");
			continue;
		}
		/* The centre on an image Refine new image moved to (GdCovFromCur): its
		 * outline is the benchmark there. Then, for any other candidate, the
		 * bounds' areas and the benchmark's band (GdJudgeArea).
		 */
		if (rrI == 0) {
			if (GdCovFromCur) {
				GdCovFromCur = false;
				GdCovRef = GdOutPx;
			}
		}
		if (rrI > 0) {
			rrJudged = GdJudgeArea();
			if (rrJudged) {
				close("GdMask");
				continue;
			}
		}
		//Candidate 0 is the centre, by the contract of GuidedRoundOne and GdBuildRound
		rrCur = 0;
		if (rrI == 0) rrCur = 1;
		GdKeepIfNew(rrCur);
	}
	//The routine's stage masters closed and its centre back (GdRoundHooks)
	if (GdRoundHooks) GuidedRoundDone();
	if (GdVN.length == 0) {
		GdTV = Array.trim(GdTV, rrTab0 * GdN);
		GdTO = Array.trim(GdTO, rrTab0);
	}
	GdProgress(GdKN, GdKN, "Rendering done");
	return GdVN.length;
}

/* True when a record rules GdCur out. The
 * operator's bounds (the bench) are read first, so a candidate one rules out is
 * never also taken for an empty one, and never for the centre (GdPrIsCentre),
 * which stays as the reference; then the records, in record order, as before
 * the bench.
 */
function GdPruned() {
	if (!GdPrIsCentre) {
		for (prK = 0; prK < GdBT.length; prK++) {
			prRules = GdBoundRules(prK);
			if (prRules) return true;
		}
	}
	for (prK = 0; prK < GdTO.length; prK++) {
		prRules = GdRecordRules(prK);
		if (prRules) return true;
	}
	return false;
}

//Whether record k (GdTV, GdTO) rules GdCur out
function GdRecordRules(rrK) {
	rrOut = GdRulesOut(GdTV, rrK * GdN, GdTO[rrK], false);
	return rrOut;
}

/* Whether the operator's bound k (GdBV, GdBT) rules GdCur out, on any row: by
 * the mask's directions (GdDir), a count mark's by the count's (GdSideDir)
 */
function GdBoundRules(brK) {
	brOut = GdRulesOut(GdBV, brK * GdN, GdBT[brK], GdCountMarks);
	return brOut;
}

/* Whether settings rlA from index rlAt, of kind rlType, rule GdCur out: a
 * too-many bound or a far-bigger record (4) everything at them or looser in
 * every directed setting, an empty (2) or a too-few bound or far-smaller
 * record (3) everything at them or stricter, each only at their own value of
 * every undirected setting. A setting with an off is at its loosest there.
 * rlCount true reads the directions as the count's (GdSideDir: looser is more
 * objects), for a count mark's bound.
 */
function GdRulesOut(rlA, rlAt, rlType, rlCount) {
	rlSame = true;
	rlLooser = true;
	rlStricter = true;
	for (rlI = 0; rlI < GdN; rlI++) {
		rlT = rlA[rlAt + rlI];
		rlV = GdCur[rlI];
		rlD = GdDir[rlI];
		if (rlCount) rlD = GdSideDir(rlI);
		if (rlD == 0) {
			if (abs(rlV - rlT) > 0.000001 * maxOf(abs(rlT), 0.000001)) rlSame = false;
		}
		if (rlD > 0) {
			if (rlV > rlT) rlLooser = false;
			if (rlV < rlT) rlStricter = false;
		}
		if (rlD < 0) {
			if (rlV < rlT) rlLooser = false;
			if (rlV > rlT) rlStricter = false;
		}
	}
	if (!rlSame) return false;
	if (rlType == 4) {
		if (rlLooser) return true;
	}
	if (rlType == 2) {
		if (rlStricter) return true;
	}
	if (rlType == 3) {
		if (rlStricter) return true;
	}
	return false;
}

/* Keeps "GdMask" as the next survivor unless it overlaps a kept one by GD_SAME or
 * more. Two masks whose counts differ by more than GD_SAME allows cannot reach it
 * - Dice is at most 2 min(a, b) / (a + b) - so they are never compared.
 *
 * The overlaps come from the Dice store (GdDiceFast): the candidate is
 * named to it here and every survivor kept is stored
 * under its name; a mask is packed into bits the first time a comparison needs
 * it, and each comparison is a popcount. Same value as GdDice, to the last
 * bit; anything the store cannot answer exactly goes to GdDice.
 *
 * With GdTwoRowFit nothing is compared here: GdFoldRows does it on both rows.
 */
function GdKeepIfNew(knCur) {
	//The count a rule below reads, from the routine when the render left none
	if (GdCountHook) {
		if (GdOutN < 0) GdOutN = GuidedObjects();
	}
	/* The count the operator has stopped picking on this image (GdObjRun) is not
	 * kept, and not recorded either: a count does not move one way as a setting
	 * loosens. The current settings always are.
	 */
	if (GdObjRun > 0) {
		if (GdObjWant >= 0) {
			if (knCur == 0) {
				if (GdOutN != GdObjWant) {
					close("GdMask");
					return;
				}
			}
		}
	}
	if (GdSameStrips) {
		GdKeepByStrips(knCur);
		return;
	}
	selectImage("GdMask");
	knId = getImageID();
	knPk = GdDiceStoreCall("cur|" + d2s(knId, 0));
	knN = GdVN.length;
	knTwo = GdTwoRowFit();
	if (knTwo) knN = 0;
	for (knJ = 0; knJ < knN; knJ++) {
		knOther = GdVN[knJ];
		knOtherCount = GdVC[knJ];
		if (GdOutPx + knOtherCount > 0) {
			if (2 * minOf(GdOutPx, knOtherCount) / (GdOutPx + knOtherCount) < GD_SAME) continue;
		}
		knDice = GdDiceFast(knOther, GdOutPx, knOtherCount);
		if (knDice >= GD_SAME) {
			close("GdMask");
			return;
		}
	}
	knName = "GdM" + d2s(GdVN.length, 0);
	selectImage("GdMask");
	rename(knName);
	GdVV = Array.concat(GdVV, GdCur);
	GdVLo = Array.concat(GdVLo, GdPtLo);
	GdVHi = Array.concat(GdVHi, GdPtHi);
	GdVN = Array.concat(GdVN, knName);
	GdVC = Array.concat(GdVC, GdOutPx);
	GdVPct = Array.concat(GdVPct, GdOutPct);
	GdVCur = Array.concat(GdVCur, knCur);
	GdVObj = Array.concat(GdVObj, GdOutN);
	knPk = GdDiceStoreCall("keep|" + knName);
}

//Overlap of two 0/255 masks, 2|A and B| / (|A| + |B|)
function GdDice(dcA, dcB, dcCa, dcCb) {
	if (dcCa + dcCb <= 0) return 1;
	imageCalculator("AND create", dcA, dcB);
	//The create form leaves its output current [rulebook]
	dcTitle = getTitle();
	getRawStatistics(dcN, dcMean);
	close(dcTitle);
	return 2 * (dcN * dcMean / 255) / (dcCa + dcCb);
}

/* GdDice of "GdMask" (packed by GdKeepIfNew) and survivor dfB, from the Dice
 * store: 0.03-0.11 ms against 0.6-3 ms an AND image. A MISS (a
 * survivor not stored, a count that disagrees, a mask not strictly 0/255) runs
 * GdDice itself. The value travels in hex, the double exactly [rulebook].
 */
function GdDiceFast(dfB, dfCa, dfCb) {
	if (dfCa + dfCb <= 0) return 1;
	dfR = GdDiceStoreCall("dice|" + dfB + "|" + d2s(dfCa, 0) + "|" + d2s(dfCb, 0));
	if (startsWith(dfR, "MISS|")) {
		dfD = GdDice("GdMask", dfB, dfCa, dfCb);
		return dfD;
	}
	dfP = split(dfR, "|");
	return parseFloat(dfP[1]);
}

function GdDiceStoreCall(dsArgs) {
	GdDiceStoreLoad();
	//Assigned: a bare call() prints what it returns to the Log
	dsOld = call("java.lang.System.setProperty", "fluoromap.dicestore.args", dsArgs);
	dsOut = call("ij.IJ.getProperty", "fluoromap.dicestore.obj");
	if (startsWith(dsOut, "OK|")) return dsOut;
	if (startsWith(dsOut, "MISS|")) return dsOut;
	exit("Smart settings could not compare the outlines:\n" + dsArgs + "\n" + dsOut);
}

/* The Dice store, Shared scripts/Dice store.groovy, from FluoroMAP's compiled
 * helpers (CompiledLoad), where GdDiceStoreCall's call() reaches it.
 */
function GdDiceStoreLoad() {
	CompiledLoad("Dice store.groovy", "FluoroMapDiceStore", "dicestore", "Dice store");
}

function GdClearSurvivors() {
	for (csI = 0; csI < GdVN.length; csI++) {
		csName = GdVN[csI];
		if (isOpen(csName)) close(csName);
	}
	GdVV = newArray(0);
	GdVLo = newArray(0);
	GdVHi = newArray(0);
	GdVN = newArray(0);
	GdVC = newArray(0);
	GdVPct = newArray(0);
	GdVCur = newArray(0);
	GdVObj = newArray(0);
	GdClearOther();
	if (!GdSameStrips) csPk = GdDiceStoreCall("clear");
}

/* At most GD_MAXSHOW survivors: the centre,
 * then the rest spread evenly across the range of coverage by VALUE, not rank,
 * so both ends are always shown; by log coverage with GdThinLog.
 *
 * AND BY SETTINGS, WHERE COVERAGE CANNOT TELL. With three or more
 * settings, several survivors sit near every coverage target, and coverage alone
 * picked among them arbitrarily - often the same partition value slot after slot,
 * so one Detail size could fill the stack. Each slot now chooses, from the
 * GD_THINNEAR survivors nearest its target, the one furthest in steps from those
 * already kept (GdStepsApart), nearest coverage breaking a tie. Steps, not
 * pixels: a Dice per pair costs 14-29 ms on a large cell, and a
 * round-1 thinning would ask for hundreds. [ASSUMED that settings further apart
 * draw outlines further apart; it reads nothing the records read.]
 */
function GdThin() {
	thN = GdVN.length;
	if (thN <= GD_MAXSHOW) return;
	if (GdThinCounts) {
		GdThinByCount();
		return;
	}
	thKeep = newArray(thN);
	thSlots = GD_MAXSHOW;
	for (thI = 0; thI < thN; thI++) {
		thFixed = false;
		if (GdVCur[thI] == 1) thFixed = true;
		if (thFixed) {
			thKeep[thI] = 1;
			thSlots = thSlots - 1;
		}
	}
	//The spread is over the rest; by log coverage with GdThinLog
	thCov = newArray(thN);
	for (thI = 0; thI < thN; thI++) {
		thCov[thI] = GdVPct[thI];
		if (GdThinLog) thCov[thI] = log(maxOf(GdVPct[thI], 1e-9));
	}
	thMin = 1e30;
	thMax = -1e30;
	for (thI = 0; thI < thN; thI++) {
		if (thKeep[thI] == 0) {
			if (thCov[thI] < thMin) thMin = thCov[thI];
			if (thCov[thI] > thMax) thMax = thCov[thI];
		}
	}
	for (thS = 0; thS < thSlots; thS++) {
		thTarget = (thMin + thMax) / 2;
		if (thSlots > 1) thTarget = thMin + (thMax - thMin) * thS / (thSlots - 1);
		//The unkept survivors nearest the target, nearest first
		thNear = newArray(0);
		for (thR = 0; thR < GD_THINNEAR; thR++) {
			thBest = -1;
			thBestD = 1e30;
			for (thI = 0; thI < thN; thI++) {
				if (thKeep[thI] == 0) {
					thTaken = false;
					for (thJ = 0; thJ < thNear.length; thJ++) {
						if (thNear[thJ] == thI) thTaken = true;
					}
					if (!thTaken) {
						thD = abs(thCov[thI] - thTarget);
						if (thD < thBestD) {
							thBestD = thD;
							thBest = thI;
						}
					}
				}
			}
			if (thBest >= 0) thNear = Array.concat(thNear, thBest);
		}
		if (thNear.length == 0) continue;
		//Of those, the one furthest in settings from everything kept so far
		thPick = thNear[0];
		thPickApart = -1;
		for (thJ = 0; thJ < thNear.length; thJ++) {
			thC = thNear[thJ];
			thApart = 1e30;
			for (thI = 0; thI < thN; thI++) {
				if (thKeep[thI] == 1) {
					thA = GdStepsApart(thC, thI);
					if (thA < thApart) thApart = thA;
				}
			}
			if (thApart > thPickApart + 0.000001) {
				thPickApart = thApart;
				thPick = thC;
			}
		}
		thKeep[thPick] = 1;
	}
	GdReorder(thKeep, false);
}

/* How far apart survivors a and b are, in steps summed over the settings: a
 * fixed interval counts its intervals, a ratio setting its coarse steps in log
 * terms, and off against on counts one.
 */
function GdStepsApart(saA, saB) {
	saSum = GdStepsOf(GdVV, saA * GdN, GdVV, saB * GdN);
	return saSum;
}

/* The same distance between any two sets of GdN values: soA from index soAt,
 * soB from index soBt (survivors in GdVV, candidates in GdKV).
 */
function GdStepsOf(soA, soAt, soB, soBt) {
	saSum = 0;
	for (saI = 0; saI < GdN; saI++) {
		saVa = soA[soAt + saI];
		saVb = soB[soBt + saI];
		if (GdFixed[saI] > 0) {
			saSum = saSum + abs(saVa - saVb) / GdFixed[saI];
		} else {
			saBoth = false;
			if (saVa > 0) {
				if (saVb > 0) saBoth = true;
			}
			if (saBoth) {
				if (GdQ[saI] > 1) saSum = saSum + abs(log(saVa / saVb)) / log(GdQ[saI]);
			} else {
				if (saVa != saVb) saSum = saSum + 1;
			}
		}
	}
	return saSum;
}

/* Stack order: tightest to loosest, by coverage, and the previous settings take
 * their place among the rest like any other (Setup's). They are
 * found by their frame label, and picking them still narrows the search
 * (GdTakePick reads GdVCur, not a position).
 */
function GdOrder() {
	orN = GdVN.length;
	orKey = newArray(orN);
	for (orI = 0; orI < orN; orI++) orKey[orI] = GdVPct[orI];
	/* GdOrderArea: by the final area, what the outline encloses after the size
	 * gate, the current settings first of all (Setup's ShOrder: an operator
	 * stepping through images sees the settings they chose at once). Area is
	 * never below 0, so -1 puts them first.
	 */
	if (GdOrderArea) {
		for (orI = 0; orI < orN; orI++) {
			orKey[orI] = GdVC[orI];
			if (GdVCur[orI] == 1) orKey[orI] = -1;
		}
	}
	/* The bench: by what its marks go by and its captions say, the final area
	 * (GdBenchArea) or the first row's object count, a tie by the second row's.
	 */
	if (GdBench) {
		orTwo = false;
		if (GdVN2.length > 0) {
			if (GdVN2.length == orN) orTwo = true;
		}
		for (orI = 0; orI < orN; orI++) {
			orKey[orI] = GdVObj[orI];
			if (orTwo) orKey[orI] = GdVObj[orI] + GdVObj2[orI] / 1e9;
			if (GdBenchArea) orKey[orI] = GdVC[orI];
		}
	}
	orRank = Array.rankPositions(orKey);
	GdReorder(orRank, true);
}

/* Rebuilds the survivor arrays. With roIsOrder, roSel lists the survivors in
 * their new order; without it, roSel flags which to keep (1) and which to drop,
 * closing the dropped masks. The bench's second-image arrays go along when
 * they hold every survivor (GdBenchFilter rendered them before thinning).
 */
function GdReorder(roSel, roIsOrder) {
	roTwo = false;
	if (GdVN2.length > 0) {
		if (GdVN2.length == GdVN.length) roTwo = true;
	}
	roV = newArray(0);
	roLo = newArray(0);
	roHi = newArray(0);
	roNm = newArray(0);
	roC = newArray(0);
	roPct = newArray(0);
	roCur = newArray(0);
	roObj = newArray(0);
	roNm2 = newArray(0);
	roC2 = newArray(0);
	roPct2 = newArray(0);
	roObj2 = newArray(0);
	for (roI = 0; roI < roSel.length; roI++) {
		roJ = roI;
		if (roIsOrder) roJ = roSel[roI];
		if (!roIsOrder) {
			if (roSel[roI] == 0) {
				roDrop = GdVN[roI];
				close(roDrop);
				if (roTwo) {
					roDrop = GdVN2[roI];
					if (isOpen(roDrop)) close(roDrop);
				}
				continue;
			}
		}
		if (roTwo) {
			roNm2 = Array.concat(roNm2, GdVN2[roJ]);
			roC2 = Array.concat(roC2, GdVC2[roJ]);
			roPct2 = Array.concat(roPct2, GdVPct2[roJ]);
			roObj2 = Array.concat(roObj2, GdVObj2[roJ]);
		}
		for (roK = 0; roK < GdN; roK++) {
			roV = Array.concat(roV, GdVV[roJ * GdN + roK]);
			roLo = Array.concat(roLo, GdVLo[roJ * GdN + roK]);
			roHi = Array.concat(roHi, GdVHi[roJ * GdN + roK]);
		}
		roNm = Array.concat(roNm, GdVN[roJ]);
		roC = Array.concat(roC, GdVC[roJ]);
		roPct = Array.concat(roPct, GdVPct[roJ]);
		roCur = Array.concat(roCur, GdVCur[roJ]);
		roObj = Array.concat(roObj, GdVObj[roJ]);
	}
	GdVV = roV;
	GdVLo = roLo;
	GdVHi = roHi;
	GdVN = roNm;
	GdVC = roC;
	GdVPct = roPct;
	GdVCur = roCur;
	GdVObj = roObj;
	if (roTwo) {
		GdVN2 = roNm2;
		GdVC2 = roC2;
		GdVPct2 = roPct2;
		GdVObj2 = roObj2;
	}
}

/* The pick becomes the centre and the steps follow Setup's rule: round 1's pick
 * sets the ranges from what its own render measured; picking the centre later
 * halves every step; search wider squares them up to the coarse spacing. A fixed
 * interval keeps its step through all three.
 */
function GdTakePick(tpAct) {
	GdJustNarrowed = false;
	if (tpAct == GD_WIDER) {
		//The bench between two bounds narrows instead (GdBenchNarrows)
		tpNarrow = GdBenchNarrows();
		if (tpNarrow) {
			for (tpI = 0; tpI < GdN; tpI++) GdR[tpI] = sqrt(GdR[tpI]);
			if (!GdWideKeepsRound) GdRound = GdRound + 1;
			return;
		}
		for (tpI = 0; tpI < GdN; tpI++) {
			tpR = GdR[tpI] * GdR[tpI];
			if (tpR > GdQ[tpI]) tpR = GdQ[tpI];
			GdR[tpI] = tpR;
		}
		//A widening is the same round looking further out, with GdWideKeepsRound
		if (!GdWideKeepsRound) GdRound = GdRound + 1;
		return;
	}
	tpP = GdPick;
	tpWasCur = GdVCur[tpP];
	for (tpI = 0; tpI < GdN; tpI++) GdC[tpI] = GdVV[tpP * GdN + tpI];
	if (GdRound == 0) {
		for (tpI = 0; tpI < GdN; tpI++) {
			if (GdFixed[tpI] <= 0) {
				tpLo = GdVLo[tpP * GdN + tpI];
				tpHi = GdVHi[tpP * GdN + tpI];
				if (tpLo > 0) {
					if (tpHi > tpLo) {
						GdLo[tpI] = tpLo;
						GdHi[tpI] = tpHi;
					}
				}
			}
			GdQ[tpI] = GdCoarse(tpI);
			//Half the coarse spacing, in log terms, around the coarse pick
			GdR[tpI] = sqrt(GdQ[tpI]);
			//No wider than its cap (GdRCap), from where later rounds widen it
			if (GdRCap.length == GdN) {
				if (GdRCap[tpI] > 0) {
					if (GdR[tpI] > GdRCap[tpI]) GdR[tpI] = GdRCap[tpI];
				}
			}
		}
	} else {
		/* A COUNT MARK (GdCountMarks; GdCountBound left GdSide +1 or -1) says
		 * the answer is NOT at its panel, so the steps stay, on the current
		 * settings too; between bounds on both sides every such mark halves
		 * them, as the bench's does (GdTakeMark): the next step lands halfway
		 * to the other bound.
		 */
		tpDirected = false;
		if (GdCountMarks) {
			if (GdSide != 0) tpDirected = true;
		}
		if (tpDirected) {
			tpBr = GdBracketed();
			if (tpBr) {
				for (tpI = 0; tpI < GdN; tpI++) GdR[tpI] = sqrt(GdR[tpI]);
				GdJustNarrowed = true;
			}
		}
		if (!tpDirected) {
			if (tpWasCur == 1) {
				/* GdNoneDoubles: the current settings picked at Refine are "none of
				 * these" (Setup's): every step doubles in log
				 * terms. Marked up or down they are a bound's centre, and the steps
				 * stay. Otherwise the steps halve, for a closer look.
				 */
				if (GdNoneDoubles) {
					if (GdMarkKind == GD_MARK_REFINE) GdDoubleSteps();
				} else {
					for (tpI = 0; tpI < GdN; tpI++) GdR[tpI] = sqrt(GdR[tpI]);
					GdJustNarrowed = true;
				}
			}
		}
	}
	GdRound = GdRound + 1;
}

//True while widening would still change a step; on the bench between two
//bounds, where "widening" narrows, while a step is still above GD_MINSTEP
function GdCanWiden() {
	cwNarrow = GdBenchNarrows();
	if (cwNarrow) {
		for (cwI = 0; cwI < GdN; cwI++) {
			if (GdFixed[cwI] <= 0) {
				if (GdR[cwI] >= GD_MINSTEP) return true;
			}
		}
		return false;
	}
	for (cwI = 0; cwI < GdN; cwI++) {
		if (GdWidenTol) {
			if (GdR[cwI] < GdQ[cwI] / 1.000001) return true;
		} else {
			if (GdR[cwI] < GdQ[cwI]) return true;
		}
	}
	return false;
}

//A fixed interval's step is 1, so it never holds this off; a search of fixed intervals alone never converges, as it has nothing to narrow
function GdConverged() {
	cgRatio = 0;
	for (cgI = 0; cgI < GdN; cgI++) {
		if (GdFixed[cgI] > 0) continue;
		cgRatio++;
		if (GdR[cgI] >= GD_MINSTEP) return false;
	}
	if (cgRatio == 0) return false;
	return true;
}

//Leaves Smart settings with the centre applied
function GdFinish() {
	GuidedApply();
	GdActive = false;
	//Every end of a search ends its journal
	GdJournalDelete();
}

/* A round with nothing to show. Its records were discarded in GdRunRound; the
 * operator moves to another image or stops with the centre applied.
 */
//Whether ibAct is one of the routine's ways back (GdBackTo)
function GdIsBack(ibAct) {
	for (ibI = 0; ibI < GdBackTo.length; ibI++) {
		if (ibAct == GdBackTo[ibI]) return true;
	}
	return false;
}

function GdNothingToShow() {
	//A screen of its own, so a bench window kept up goes first
	GdBenchClose();
	GdClearSurvivors();
	ntMsg = "Every setting tried gave an empty outline on this selection.";
	if (GdNothingText != "") ntMsg = GdNothingText;
	ntNext = GD_NEWIMAGE;
	if (GdNothingNext != "") ntNext = GdNothingNext;
	ntTitle = "Smart settings";
	//The routine's ways back (GdBackTo) are offered here too: nothing found may be their cause
	ntItems = newArray(ntNext, GD_STOP);
	if (GdBackTo.length > 0) ntItems = Array.concat(ntItems, GdBackTo);
	Dialog.createNonBlocking(ntTitle);
	Dialog.addMessage(ntMsg, 13, "black");
	Dialog.addChoice("Then:", ntItems, ntNext);
	//The routine's own, which may say where the new image comes from
	if (GdChoiceLabel != "") Dialog.addChoice(GdChoiceLabel, GdChoiceItems, GdChoiceVal);
	PlaceOperatorDialog();
	//The other screen a round can end on, so it comes forward too
	GdRaiseDialog(ntTitle);
	Dialog.show();
	ntAct = Dialog.getChoice();
	if (GdChoiceLabel != "") GdChoiceVal = Dialog.getChoice();
	//As from the round (GuidedRun): nothing accepted, the journal gone
	ntBack = GdIsBack(ntAct);
	if (ntBack) {
		GdBackPressed = ntAct;
		GdWentBack = true;
		GdActive = false;
		GdJournalDelete();
		return;
	}
	if (ntAct == ntNext) {
		GuidedApply();
		if (GdNothingNew) GdNewImage = true;
		GdHandOn = true;
		GdForgetEmpties();
		//The next image has its own cells (the cell engine's rules)
		GdForgetImage();
		//The bench's row 1 bounds were judgements on the cell this leaves, and
		//its first lens was placed there
		if (GdBench) {
			GdForgetBounds(1);
			GdLensX[0] = -1;
			GdLensY[0] = -1;
		}
		//As after Assess new image from a round: journalled with no image
		GdJournalSave(false, false);
		return;
	}
	GdFinish();
}

/* Every empty record dropped, the benchmark's kept, when the routine asked for empty
 * records to stay with their image (GdEmptyLocal). Called on a hand-on, before
 * the journal is written, so a resume carries the same records.
 */
function GdForgetEmpties() {
	if (!GdEmptyLocal) return;
	feTV = newArray(0);
	feTO = newArray(0);
	for (feK = 0; feK < GdTO.length; feK++) {
		if (GdTO[feK] == 2) continue;
		feTO = Array.concat(feTO, GdTO[feK]);
		for (feI = 0; feI < GdN; feI++) feTV = Array.concat(feTV, GdTV[feK * GdN + feI]);
	}
	GdTV = feTV;
	GdTO = feTO;
}

/* ---- the cell engine's rules (see THE CELL ENGINE'S RULES in the block head) ---- */

/* Everything learned on the image being searched: the count the operator kept
 * picking, the outlines passed over, the benchmark and its records, the bounds
 * marked on it. Called when the image changes, a session starts, and an
 * outline setting moves on the painted round. Nothing to forget for a routine
 * that uses none of the rules.
 */
function GdForgetImage() {
	GdObjPick = -1;
	GdObjRunN = 0;
	GdObjWant = -1;
	GdPassKeys = newArray(0);
	GdCovForget();
	if (GdAreaMarks) GdForgetBounds(0);
	//The count marks' bounds, and the way the last one asked
	if (GdCountMarks) {
		GdForgetBounds(0);
		GdSide = 0;
	}
	//Set again straight after by GdCovSet on Refine new image, and only there
	GdCovFromCur = false;
}

//No benchmark, and none of the records it made (GdTO 3 and 4)
function GdCovForget() {
	GdCovRef = 0;
	cfTV = newArray(0);
	cfTO = newArray(0);
	for (cfK = 0; cfK < GdTO.length; cfK++) {
		if (GdTO[cfK] == 3) continue;
		if (GdTO[cfK] == 4) continue;
		cfTO = Array.concat(cfTO, GdTO[cfK]);
		for (cfI = 0; cfI < GdN; cfI++) cfTV = Array.concat(cfTV, GdTV[cfK * GdN + cfI]);
	}
	GdTV = cfTV;
	GdTO = cfTO;
}

/* GdCovBand: after a Refine answer the pick's area is the benchmark; Refine new
 * image hands the next image's centre the job of setting one there.
 */
function GdCovSet(csAct) {
	if (GdCovBand <= 0) return;
	if (csAct == GD_NEXT) {
		GdCovForget();
		GdCovFromCur = true;
		return;
	}
	if (csAct != GD_REFINE) return;
	GdCovFromCur = false;
	GdCovForget();
	if (GdPick < 0) return;
	if (GdPick >= GdVC.length) return;
	GdCovRef = GdVC[GdPick];
}

/* GdObjRun: the count of the outline picked, and whether it is now the one
 * every later round on this image keeps. Refine new image forgets everything
 * learned on the image, the rules that use none of this included.
 */
function GdObjLearn(olAct) {
	if (olAct == GD_NEXT) {
		GdForgetImage();
		return;
	}
	if (GdObjRun <= 0) return;
	//A mark up or down says the outline is wrong, and with it maybe the count
	if (GdMarkKind != GD_MARK_REFINE) {
		GdObjPick = -1;
		GdObjRunN = 0;
		GdObjWant = -1;
		return;
	}
	if (GdPick < 0) return;
	if (GdPick >= GdVObj.length) return;
	olObj = GdVObj[GdPick];
	if (olObj < 0) return;
	if (olObj == GdObjPick) {
		GdObjRunN = GdObjRunN + 1;
	} else {
		//A different count starts again, and nothing stays hidden meanwhile
		GdObjPick = olObj;
		GdObjRunN = 1;
		GdObjWant = -1;
	}
	if (GdObjRunN >= GdObjRun) GdObjWant = GdObjPick;
}

/* GdPassOn: after a Refine answer, every outline on the screen that was not
 * picked and is not the current settings, by its key.
 */
function GdPassRecord(prAct) {
	if (!GdPassOn) return;
	if (prAct != GD_REFINE) return;
	for (prI = 0; prI < GdVCur.length; prI++) {
		if (prI == GdPick) continue;
		if (GdVCur[prI] == 1) continue;
		for (prJ = 0; prJ < GdN; prJ++) GdCur[prJ] = GdVV[prI * GdN + prJ];
		if (GdKeyHook) {
			prKey = GuidedKey();
		} else {
			prKey = GdKey();
		}
		prHave = GdPassed(prKey);
		if (!prHave) GdPassKeys = Array.concat(GdPassKeys, prKey);
	}
}

function GdPassed(psKey) {
	for (psI = 0; psI < GdPassKeys.length; psI++) {
		if (GdPassKeys[psI] == psKey) return true;
	}
	return false;
}

/* GdAreaMarks: the bound a Refine upwards (3) or Refine downwards (4) answer
 * leaves, at the marked outline's settings and area. A mark against an earlier
 * bound drops it - upwards at an area at or above a downwards bound, or the
 * reverse - since keeping both would leave nothing to show: the operator's
 * latest word is the one they meant. With GdCountMarks, the count's
 * (GdCountBound).
 */
function GdBoundRecord(brAct) {
	if (GdCountMarks) {
		GdCountBound(brAct);
		return;
	}
	if (!GdAreaMarks) return;
	if (brAct != GD_REFINE) return;
	if (GdMarkKind != GD_MARK_UP) {
		if (GdMarkKind != GD_MARK_DOWN) return;
	}
	if (GdPick < 0) return;
	if (GdPick >= GdVC.length) return;
	brArea = GdVC[GdPick];
	brType = 3;
	if (GdMarkKind == GD_MARK_DOWN) brType = 4;
	brV = newArray(0);
	brT = newArray(0);
	brR = newArray(0);
	brK = newArray(0);
	for (brB = 0; brB < GdBT.length; brB++) {
		brOut = false;
		if (brType == 3) {
			if (GdBT[brB] == 4) {
				if (GdBK[brB] <= brArea) brOut = true;
			}
		}
		if (brType == 4) {
			if (GdBT[brB] == 3) {
				if (GdBK[brB] >= brArea) brOut = true;
			}
		}
		if (brOut) continue;
		brT = Array.concat(brT, GdBT[brB]);
		brR = Array.concat(brR, GdBR[brB]);
		brK = Array.concat(brK, GdBK[brB]);
		for (brI = 0; brI < GdN; brI++) brV = Array.concat(brV, GdBV[brB * GdN + brI]);
	}
	for (brI = 0; brI < GdN; brI++) brV = Array.concat(brV, GdVV[GdPick * GdN + brI]);
	GdBV = brV;
	GdBT = Array.concat(brT, brType);
	GdBR = Array.concat(brR, 1);
	GdBK = Array.concat(brK, brArea);
}

/* GdCountMarks: the bound a Refine current image answer leaves, at the marked
 * panel's settings and object count K. Split more (GD_MARK_UP, the second
 * click) is a type 3, more than K objects wanted, and GdSide +1 for the rounds
 * after it; Split less (GD_MARK_DOWN, the third) a type 4, fewer than K, and
 * GdSide -1; a Refine mark leaves no bound and GdSide 0, as any other answer
 * does. First every earlier bound the answer goes against is dropped, the
 * bench's rule (GdDropContradicted) with counts' own: more than K3 when the
 * panel, at K3 or fewer, is marked Refine or Split less, or Split less at
 * K3 + 1, since no count lies between; fewer than K4 the other way round. Only
 * the centre can stand on the wrong side of a bound, since every other panel
 * was filtered by them. Fewer than none cannot be asked for: Split less on a
 * panel with no object leaves no bound. The same bound again (the centre
 * marked as before) is not added twice.
 */
function GdCountBound(cbAct) {
	GdSide = 0;
	if (cbAct != GD_REFINE) return;
	if (GdPick < 0) return;
	if (GdPick >= GdVObj.length) return;
	cbN = GdVObj[GdPick];
	//A count the render did not give bounds nothing
	if (cbN < 0) return;
	cbType = 0;
	if (GdMarkKind == GD_MARK_UP) cbType = 3;
	if (GdMarkKind == GD_MARK_DOWN) {
		if (cbN > 0) cbType = 4;
	}
	cbV = newArray(0);
	cbT = newArray(0);
	cbR = newArray(0);
	cbK = newArray(0);
	for (cbB = 0; cbB < GdBT.length; cbB++) {
		cbOut = false;
		if (GdBT[cbB] == 3) {
			if (cbType != 3) {
				if (cbN <= GdBK[cbB]) cbOut = true;
			}
			if (cbType == 4) {
				if (GdBK[cbB] >= cbN - 1) cbOut = true;
			}
		}
		if (GdBT[cbB] == 4) {
			if (cbType != 4) {
				if (cbN >= GdBK[cbB]) cbOut = true;
			}
			if (cbType == 3) {
				if (GdBK[cbB] <= cbN + 1) cbOut = true;
			}
		}
		if (cbOut) continue;
		cbT = Array.concat(cbT, GdBT[cbB]);
		cbR = Array.concat(cbR, GdBR[cbB]);
		cbK = Array.concat(cbK, GdBK[cbB]);
		for (cbI = 0; cbI < GdN; cbI++) cbV = Array.concat(cbV, GdBV[cbB * GdN + cbI]);
	}
	GdBV = cbV;
	GdBT = cbT;
	GdBR = cbR;
	GdBK = cbK;
	if (cbType == 0) return;
	GdSide = 1;
	if (cbType == 4) GdSide = -1;
	for (cbB = 0; cbB < GdBT.length; cbB++) {
		if (GdBT[cbB] != cbType) continue;
		if (GdBK[cbB] != cbN) continue;
		cbSame = true;
		for (cbI = 0; cbI < GdN; cbI++) {
			if (GdBV[cbB * GdN + cbI] != GdVV[GdPick * GdN + cbI]) cbSame = false;
		}
		if (cbSame) return;
	}
	for (cbI = 0; cbI < GdN; cbI++) GdBV = Array.concat(GdBV, GdVV[GdPick * GdN + cbI]);
	GdBT = Array.concat(GdBT, cbType);
	GdBR = Array.concat(GdBR, 1);
	GdBK = Array.concat(GdBK, cbN);
}

/* After a render, for any candidate but the centre: true when the cell
 * engine's rules leave it out. On the wrong side of a bound marked on this
 * image (GdAreaMarks): no larger than an outline marked Refine upwards, or no
 * smaller than one marked Refine downwards - read off the area, so it holds
 * where the pruning's order does not (another Detail size), and not recorded,
 * since one render that misses it rules nothing else out. With GdCountMarks
 * the same by the object count, counted here when the render left none
 * (GdCountHook; GdKeepIfNew then reads it), so it holds along the settings
 * whose effect on the count is unknown. Far from the benchmark (GdCovBand):
 * recorded, 4 bigger and 3 smaller, so everything further out that way is
 * pruned.
 */
function GdJudgeArea() {
	if (GdCountMarks) {
		if (GdBT.length > 0) {
			if (GdOutN < 0) {
				if (GdCountHook) GdOutN = GuidedObjects();
			}
			if (GdOutN >= 0) {
				for (jaK = 0; jaK < GdBT.length; jaK++) {
					if (GdBT[jaK] == 3) {
						if (GdOutN <= GdBK[jaK]) return true;
					}
					if (GdBT[jaK] == 4) {
						if (GdOutN >= GdBK[jaK]) return true;
					}
				}
			}
		}
	}
	if (GdAreaMarks) {
		for (jaK = 0; jaK < GdBT.length; jaK++) {
			if (GdBT[jaK] == 3) {
				if (GdOutPx <= GdBK[jaK]) return true;
			}
			if (GdBT[jaK] == 4) {
				if (GdOutPx >= GdBK[jaK]) return true;
			}
		}
	}
	if (GdCovBand > 0) {
		if (GdCovRef > 0) {
			jaBand = 0;
			if (GdOutPx > GdCovRef * GdCovBand) jaBand = 4;
			if (GdOutPx < GdCovRef / GdCovBand) jaBand = 3;
			if (jaBand > 0) {
				GdTV = Array.concat(GdTV, GdCur);
				GdTO = Array.concat(GdTO, jaBand);
				return true;
			}
		}
	}
	return false;
}

/* The red line for a round the bounds left with the centre alone, at the
 * widest the search goes: what could not be had. "" when no bound is in force.
 * The count marks' in counts of GdUnit, as the bench says a row's
 * (GdBenchWants).
 */
function GdBoundNoteText() {
	if (GdCountMarks) {
		bnOut = "";
		if (GdBT.length == 0) return bnOut;
		bnWants = GdBenchWants(1);
		bnOut = "No setting found gives " + bnWants + " on this image. Accept a panel, mark another, or try another image.";
		return bnOut;
	}
	bnUp = false;
	bnDown = false;
	for (bnI = 0; bnI < GdBT.length; bnI++) {
		if (GdBT[bnI] == 3) bnUp = true;
		if (GdBT[bnI] == 4) bnDown = true;
	}
	bnWhat = "";
	if (bnUp) bnWhat = "more of this image than the outline you marked Refine upwards";
	if (bnDown) bnWhat = "less of this image than the outline you marked Refine downwards";
	if (bnUp) {
		if (bnDown) bnWhat = "an area between the outlines you marked Refine upwards and Refine downwards";
	}
	bnOut = "";
	if (bnWhat != "") bnOut = "No setting found outlines " + bnWhat + ". Accept an outline, mark another, or try another image.";
	return bnOut;
}

/* GdNoneDoubles: every step doubles in log terms, to the coarse spacing and,
 * once every step is there, past it to the setting's whole range.
 */
function GdDoubleSteps() {
	dsPast = true;
	dsCan = GdCanWiden();
	if (dsCan) dsPast = false;
	for (dsI = 0; dsI < GdN; dsI++) {
		dsR = GdR[dsI] * GdR[dsI];
		dsCap = GdQ[dsI];
		if (dsPast) {
			if (GdLo[dsI] > 0) dsCap = GdHi[dsI] / GdLo[dsI];
		}
		if (dsR > dsCap) dsR = dsCap;
		GdR[dsI] = dsR;
	}
}

/* GdSameStrips: "GdMask" is kept unless a survivor with its object count is the
 * same choice (GdSameLocal). The centre renders first, so a neighbour that
 * repeats it is the one dropped. With GdTwoRowFit, GdFoldRows decides.
 */
function GdKeepByStrips(ksCur) {
	ksN = GdVN.length;
	ksTwo = GdTwoRowFit();
	if (ksTwo) ksN = 0;
	for (ksJ = 0; ksJ < ksN; ksJ++) {
		//Never one choice across counts, however close the pixels: a join is a few pixels wide
		if (GdVObj[ksJ] != GdOutN) continue;
		ksOther = GdVN[ksJ];
		ksOtherCount = GdVC[ksJ];
		//Areas this far apart are different without comparing them
		if (GdOutPx + ksOtherCount > 0) {
			if (2 * minOf(GdOutPx, ksOtherCount) / (GdOutPx + ksOtherCount) < GD_SAMEPRE) continue;
		}
		ksSame = GdSameLocal("GdMask", ksOther);
		if (ksSame) {
			close("GdMask");
			return;
		}
	}
	ksName = "GdM" + d2s(GdVN.length, 0);
	selectImage("GdMask");
	rename(ksName);
	GdVV = Array.concat(GdVV, GdCur);
	GdVLo = Array.concat(GdVLo, GdPtLo);
	GdVHi = Array.concat(GdVHi, GdPtHi);
	GdVN = Array.concat(GdVN, ksName);
	GdVC = Array.concat(GdVC, GdOutPx);
	GdVPct = Array.concat(GdVPct, GdOutPct);
	GdVCur = Array.concat(GdVCur, ksCur);
	GdVObj = Array.concat(GdVObj, GdOutN);
}

/* Two outlines are one choice when the pixels in one and not the other, with
 * every strip up to 2 * GD_SAMESTRIP px wide worn away, cover no more than
 * GD_SAMEUM2 um2 or GD_SAMEFRAC of the field, whichever is larger: edge jitter
 * is strips, a projection gained or lost is a patch and survives unless it is
 * that small. Both sides of a difference count, so a piece lost in one place
 * and another gained elsewhere is not hidden by a coverage that stays the
 * same. The raw difference first: within the limit before any strip is worn
 * away, it is within it after, since wearing only removes.
 */
function GdSameLocal(slA, slB) {
	imageCalculator("Difference create", slA, slB);
	//The create form leaves its output current [rulebook]
	slT = getTitle();
	run("Select None");
	getRawStatistics(slN, slMean);
	slArea = slN * slMean / 255 * GdPxW * GdPxH;
	slLimit = maxOf(GD_SAMEUM2, GD_SAMEFRAC * slN * GdPxW * GdPxH);
	if (slArea <= slLimit) {
		close(slT);
		return true;
	}
	run("Minimum...", "radius=" + d2s(GD_SAMESTRIP, 0));
	getRawStatistics(slN, slMean);
	close(slT);
	slArea = slN * slMean / 255 * GdPxW * GdPxH;
	slSame = false;
	if (slArea <= slLimit) slSame = true;
	return slSame;
}

/* GdThinCounts: at most GD_MAXSHOW survivors - the current settings, then
 * EVERY OBJECT COUNT A SLOT, fewest objects first, the survivor nearest the
 * middle of that count's coverage (a join is a few pixels, and a spread by
 * coverage can pass straight over a count), then the rest spread evenly by
 * coverage between the tightest and loosest survivor that is not the current
 * settings.
 */
function GdThinByCount() {
	tcN = GdVN.length;
	tcKeep = newArray(tcN);
	tcSlots = GD_MAXSHOW;
	for (tcI = 0; tcI < tcN; tcI++) {
		if (GdVCur[tcI] == 1) {
			tcKeep[tcI] = 1;
			tcSlots = tcSlots - 1;
		}
	}
	tcMore = true;
	while (tcMore) {
		if (tcSlots <= 0) tcMore = false;
		tcNext = 1e9;
		if (tcMore) {
			for (tcI = 0; tcI < tcN; tcI++) {
				if (tcKeep[tcI] == 0) {
					tcHas = GdObjKept(tcKeep, GdVObj[tcI]);
					if (!tcHas) {
						if (GdVObj[tcI] < tcNext) tcNext = GdVObj[tcI];
					}
				}
			}
			if (tcNext == 1e9) tcMore = false;
		}
		if (tcMore) {
			tcLo = 1e30;
			tcHi = -1;
			for (tcI = 0; tcI < tcN; tcI++) {
				if (GdVObj[tcI] == tcNext) {
					if (GdVPct[tcI] < tcLo) tcLo = GdVPct[tcI];
					if (GdVPct[tcI] > tcHi) tcHi = GdVPct[tcI];
				}
			}
			tcBest = -1;
			tcBestD = 1e30;
			for (tcI = 0; tcI < tcN; tcI++) {
				if (GdVObj[tcI] == tcNext) {
					tcD = abs(GdVPct[tcI] - (tcLo + tcHi) / 2);
					if (tcD < tcBestD) {
						tcBestD = tcD;
						tcBest = tcI;
					}
				}
			}
			tcKeep[tcBest] = 1;
			tcSlots = tcSlots - 1;
		}
	}
	tcMin = 1e30;
	tcMax = -1;
	for (tcI = 0; tcI < tcN; tcI++) {
		if (GdVCur[tcI] == 0) {
			if (GdVPct[tcI] < tcMin) tcMin = GdVPct[tcI];
			if (GdVPct[tcI] > tcMax) tcMax = GdVPct[tcI];
		}
	}
	for (tcS = 0; tcS < tcSlots; tcS++) {
		tcTarget = (tcMin + tcMax) / 2;
		if (tcSlots > 1) tcTarget = tcMin + (tcMax - tcMin) * tcS / (tcSlots - 1);
		tcBest = -1;
		tcBestD = 1e30;
		for (tcI = 0; tcI < tcN; tcI++) {
			if (tcKeep[tcI] == 0) {
				tcD = abs(GdVPct[tcI] - tcTarget);
				if (tcD < tcBestD) {
					tcBestD = tcD;
					tcBest = tcI;
				}
			}
		}
		if (tcBest >= 0) tcKeep[tcBest] = 1;
	}
	GdReorder(tcKeep, false);
}

//True when a survivor flagged in okFlags has okObj objects
function GdObjKept(okFlags, okObj) {
	for (okI = 0; okI < okFlags.length; okI++) {
		if (okFlags[okI] == 1) {
			if (GdVObj[okI] == okObj) return true;
		}
	}
	return false;
}

/* GdLoneSkip: what a round left with one panel, after the widening, does. 0
 * shown as it is; 1 handed on to the next image unshown (GdLoneHandOn); 2
 * shown with the red line that no image tried gave a choice (GdLoneText),
 * once GdLoneMax rounds have been handed on in a row. Shown as it is: a round
 * answering a mark on this image, whose red line says what could not be
 * found, and a round built with nothing but its centre, which no other image
 * can better.
 */
function GdLoneCheck() {
	if (!GdLoneSkip) return 0;
	if (GdBench) return 0;
	if (GdVN.length != 1) return 0;
	if (GdBT.length > 0) return 0;
	if (GdKN < 2) return 0;
	if (GdLoneRun < GdLoneMax) return 1;
	return 2;
}

/* GdLoneSkip: on from a round of one panel to the next image, as Refine new
 * image with no mark goes (GuidedRun), but with nothing judged: the centre,
 * the steps and the round number stay, and nothing is applied. What was
 * learned on the image goes with it, as on any hand-on. The Log says why while
 * the next image renders (GdWideWhy, which GdProgress prints).
 */
function GdLoneHandOn() {
	GdClearSurvivors();
	GdForgetImage();
	GdCovSet(GD_NEXT);
	GdAutoWide = 0;
	GdLoneRun = GdLoneRun + 1;
	GdLoneHanded = true;
	GdWideWhy = "Only one option on the last " + GdLoneWhat + ", so trying another (" + d2s(GdLoneRun, 0) + " of up to " + d2s(GdLoneMax, 0) + ")";
	GdNewImage = true;
	GdHandOn = true;
	GdForgetEmpties();
	//As after Refine new image: journalled with no image
	GdJournalSave(false, false);
}

/* The red line on a one-panel round shown once no image is left to try
 * (GdLoneSkip): no image tried gave a choice, then what can be done, in the
 * routine's words for what a round is on (GdLoneWhat) and for its objects
 * (GdUnit), its second and third marks (GdMarkNames) only where they are
 * bounds (GdAreaMarks, GdCountMarks), and going back when it has a way back
 * (GdBackTo).
 */
function GdLoneText() {
	ltN = GdLoneRun + 1;
	ltOut = "This " + GdLoneWhat + " gives one option only, and there is no other " + GdLoneWhat + " to try.";
	if (ltN > 1) ltOut = "None of the " + d2s(ltN, 0) + " " + GdLoneWhat + "s tried gave a choice.";
	ltMarks = false;
	if (GdAreaMarks) ltMarks = true;
	if (GdCountMarks) ltMarks = true;
	ltDo = " Accept these " + GdUnit + ".";
	if (ltMarks) ltDo = " Accept these " + GdUnit + ", or mark them " + GdMarkNames[2] + " or " + GdMarkNames[3] + ".";
	if (GdBackTo.length > 0) {
		ltDo = " Accept these " + GdUnit + ", or go back.";
		if (ltMarks) ltDo = " Accept these " + GdUnit + ", mark them " + GdMarkNames[2] + " or " + GdMarkNames[3] + ", or go back.";
	}
	ltOut = ltOut + ltDo;
	return ltOut;
}

/* GdLoneSkip: the most rounds a routine hands on in a row, from lbN, the
 * images (or selections) its search can open: every other one, at most
 * GD_LONE_MAX
 */
function GdLoneBudget(lbN) {
	lbOut = minOf(GD_LONE_MAX, lbN - 1);
	if (lbOut < 0) lbOut = 0;
	return lbOut;
}

/* ---- the painted screens (GdPainted; Setup's) ---- */

/* The size cutoff by eye, as panels: one per size, each the routine's whole
 * picture with that size's white disc in its corner, at the press in force
 * (FieldSizes), and last the typed size's panel (GdSizeCustom), empty until
 * Update circle draws the size typed under the panels on it. Last, so every
 * size keeps its panel's place. The typed-size field shows the chosen
 * panel's size, as the window opens and on every click. A click chooses a
 * panel and Use this size takes it, by its position in the list, never by
 * parsing the words back; the typed size's panel answers the size drawn on
 * it, to four decimals. The routine adds its own part of the spec
 * (GuidedSizeFields: a magnification, a region's edge) and reads
 * its own answers back (GuidedSizeRead). Returns the size.
 */
function GdPickSizePanels() {
	spList = GdSizeList();
	spN = spList.length;
	selectImage(GdSourceTitle);
	spId = getImageID();
	spStart = 0;
	spPanels = "";
	for (spI = 0; spI < spN; spI++) {
		spPx = round(spList[spI] / (GdPxW * GdPxH));
		if (spPx < 1) spPx = 1;
		spLab = GdSizeName(spList[spI]);
		spVal = GdSizeText(spList[spI]);
		if (spI > 0) spPanels = spPanels + ", ";
		spPanels = spPanels + "{label: " + GdJsQuote(spLab) + ", px: " + d2s(spPx, 0) + ", value: " + GdJsQuote(spVal) + "}";
		if (abs(spList[spI] - GdSize) < 0.000001) spStart = spI;
	}
	if (spPanels != "") spPanels = spPanels + ", ";
	spPanels = spPanels + "{label: 'Custom', px: 0}";
	spArea = GdPxW * GdPxH;
	if (spArea <= 0) spArea = 1;
	spCustom = GdSizeCustom("", spArea, spN);
	//The routine's own part (GuidedSizeFields)
	spOwn = GuidedSizeFields();
	spOwnPart = "";
	if (spOwn != "") spOwnPart = ", " + spOwn;
	selectImage(spId);
	GuidedMeasureView();
	spLo = d2s(GdBrightLo(GdBrightSteps), 9);
	spHi = d2s(GdBrightTop(GdBrightSteps), 9);
	spNote = "The white circle at the top left is the smallest object kept. "
		+ "Click the panel with the size you want, then press " + GD_SIZE_DONE;
	spSpec = "{kind: 'sizes', title: " + GdJsQuote(GdSizeTitle) + ", note: " + GdJsQuote(spNote) + ", warning: ''"
		+ ", source: " + d2s(spId, 0) + ", lo: [" + spLo + "], hi: [" + spHi + "], zero: 0, bright: 0"
		+ ", panels: [" + spPanels + "], size: " + d2s(spStart, 0)
		+ ", " + spCustom + spOwnPart
		+ ", noGreen: 'Click a circle first.'"
		+ ", labels: {done: " + GdJsQuote(GD_SIZE_DONE) + "}"
		+ ", " + GdPlaceSpec() + "}";
	GdSpecSeen = spSpec;
	spOut = GdScripted("sizes");
	if (spOut == "") spOut = GdWindowsCall("'' + FieldSizes.show(" + spSpec + ");");
	//Closing the window stops the routine, as on every screen here
	if (spOut == "CANCEL") exit;
	if (spOut == "HEADLESS") exit("Smart settings needs a screen, and this ImageJ is running without one.");
	spLines = split(spOut, "\n");
	spAct = GetStoredParameter(spLines, "button");
	if (spAct != GD_SIZE_DONE) exit("Smart settings' size screen gave an answer FluoroMAP cannot read:\n \n" + spOut);
	GuidedSizeRead(spLines);
	spV = GetStoredParameter(spLines, "size");
	spI = parseInt(spV);
	if (isNaN(spI)) spI = spStart;
	//The typed size's panel answers the size drawn on it, kept to four decimals
	if (spI == spN) {
		spTyped = GetStoredParameter(spLines, "custom");
		spT = parseFloat(spTyped);
		if (!isNaN(spT)) {
			spT = parseFloat(d2s(spT, 4));
			if (spT > 0) {
				selectImage(spId);
				return spT;
			}
		}
	}
	if (spI < 0) spI = spStart;
	if (spI >= spN) spI = spStart;
	selectImage(spId);
	return spList[spI];
}

/* A size screen's typed size (FieldSizes' spec.custom): a Custom size field
 * under the panels and Update circle, which draws the size typed on the panel
 * at gzcAt and chooses it. gzcValue the size that panel opens drawn at, ""
 * for none, gzcArea one field pixel's area in um2. Cellpose's smallest object
 * screen (its panel first) and GdPickSizePanels (last) share it.
 */
function GdSizeCustom(gzcValue, gzcArea, gzcAt) {
	gzcUnit = "um" + fromCharCode(178);
	gzcOut = "custom: {label: 'Custom', field: 'Custom size', unit: " + GdJsQuote(gzcUnit) + ", button: 'Update circle'"
		+ ", value: " + GdJsQuote(gzcValue) + ", area: " + d2s(gzcArea, 9) + ", at: " + d2s(gzcAt, 0)
		+ ", bad: 'Type a size above 0, then press Update circle', first: 'Type a size and press Update circle first'}";
	return gzcOut;
}

/* The survivors as panels and the question (FieldRound), returning the button's
 * answer; the panel the answer is about goes to GdPick, its mark to GdMarkKind.
 * THE ANSWER IS A MARK ON A PANEL:
 *   Refine current image   a panel marked, any kind; the window refuses unmarked
 *   Refine new image       the marked panel's settings carried to the next
 *                          image, or with no mark the current settings
 *   Accept outlines        a panel marked Refine; the window refuses otherwise
 *   View many images       the marked panel's settings, else the current ones,
 *                          on other images (GuidedViewMany): an image chosen
 *                          there is Refine new image to it, Accept outlines
 *                          there accepts the setting shown as a Refine mark
 *                          would; with nothing to show, the round again, its
 *                          mark as it was
 *   GdBackTo               the routine's ways back, when it set them: each
 *                          needs nothing, and ends the search (GuidedRun)
 * Every survivor's mask stays hidden until the window answers; then the masks
 * go and their settings stay, which is all a pick needs.
 */
function GdShowPainted() {
	GdMarkAt = -1;
	GdMarkKind = 0;
	//Assigned first: an array-returning call may not be an argument [rulebook]
	spSizes = GdSizeList();
	spAsk = true;
	while (spAsk) {
		spSpec = GdPaintedSpec(spSizes);
		GdSpecSeen = spSpec;
		spOut = GdScripted("round");
		if (spOut == "") spOut = GdWindowsCall("'' + FieldRound.show(" + spSpec + ");");
		if (spOut == "CANCEL") exit;
		if (spOut == "HEADLESS") exit("Smart settings needs a screen, and this ImageJ is running without one.");
		spLines = split(spOut, "\n");
		//Each assigned first: a string a user function returns is not passed on where it stands [rulebook]
		spAct = GetStoredParameter(spLines, "button");
		spKnown = false;
		if (spAct == GD_REFINE) spKnown = true;
		if (spAct == GD_NEXT) spKnown = true;
		if (spAct == GD_DONE) spKnown = true;
		if (spAct == GD_MANY) spKnown = true;
		spBack = GdIsBack(spAct);
		if (spBack) spKnown = true;
		if (!spKnown) exit("Smart settings' round screen gave an answer FluoroMAP cannot read:\n \n" + spOut);
		GdReadPainted(spLines, spSizes);
		spAsk = false;
		if (spAct == GD_MANY) {
			spMany = GuidedViewMany(GdPick);
			spAsk = true;
			if (spMany == GD_NEXT) {
				spAct = GD_NEXT;
				spAsk = false;
			}
			if (spMany == GD_DONE) {
				spAct = GD_DONE;
				GdMarkKind = GD_MARK_REFINE;
				spAsk = false;
			}
		}
	}
	for (spI = 0; spI < GdVN.length; spI++) {
		spDone = GdVN[spI];
		if (isOpen(spDone)) close(spDone);
	}
	return spAct;
}

/* The round window's answer read back, whatever was pressed: the brightness
 * press, the size by its position in rdSizes, the routine's fields
 * (GuidedPaintedRead, which puts them and the size into the routine), the
 * outline colour, and the mark. With no mark, the current settings' panel at
 * Refine. A mark is kept in GdMarkAt, so the window comes back with it after
 * View many images. An outline setting that moved makes every record and
 * everything learned on the image a judgement about outlines no longer drawn:
 * all of it goes.
 */
function GdReadPainted(rdLines, rdSizes) {
	rdV = GetStoredParameter(rdLines, "bright");
	rdBright = parseInt(rdV);
	if (isNaN(rdBright)) rdBright = GdBrightSteps;
	if (rdBright < 0 - GdBrightDarker) rdBright = 0 - GdBrightDarker;
	rdBrightN = GdBrightCount();
	if (rdBright > rdBrightN - 1) rdBright = rdBrightN - 1;
	GdBrightSteps = rdBright;
	rdV = GetStoredParameter(rdLines, "size");
	rdSizeI = parseInt(rdV);
	if (!isNaN(rdSizeI)) {
		if (rdSizeI >= 0) {
			if (rdSizeI < rdSizes.length) GdSize = rdSizes[rdSizeI];
		}
	}
	rdMoved = GuidedPaintedRead(rdLines);
	if (rdMoved) {
		GdTV = newArray(0);
		GdTO = newArray(0);
		GdForgetImage();
		GdForgetBounds(0);
	}
	GdReadOutline(rdLines);
	GdPick = 0;
	for (rdI = 0; rdI < GdVCur.length; rdI++) {
		if (GdVCur[rdI] == 1) GdPick = rdI;
	}
	GdMarkKind = GD_MARK_REFINE;
	GdMarkAt = -1;
	rdV = GetStoredParameter(rdLines, "mark");
	rdMark = parseInt(rdV);
	rdV = GetStoredParameter(rdLines, "kind");
	rdKind = parseInt(rdV);
	if (isNaN(rdMark)) rdMark = -1;
	if (isNaN(rdKind)) rdKind = 0;
	if (rdMark >= 0) {
		if (rdMark < GdVN.length) {
			if (rdKind >= GD_MARK_REFINE) {
				if (rdKind <= GD_MARK_DOWN) {
					GdPick = rdMark;
					GdMarkKind = rdKind;
					GdMarkAt = rdMark;
				}
			}
		}
	}
}

/* What the round window is handed (FieldRound's head in Thresholding
 * windows.js): the picture's ID and every survivor's mask ID, all hidden, with
 * whether it is the current settings, its count and its area; the presses,
 * measured from the picture's pixels (GuidedMeasureView); the mark to open
 * with; the routine's fields (GuidedPaintedFields, the size disc's px first);
 * the size list; the outline colours; the marks' names (GdMarkNames); the
 * red line for a mark that could not be met (GdBoundNote); and the routine's
 * ways back (GdBackTo, GdBackWords and GdBackTips, none when it sets none).
 */
function GdPaintedSpec(psSizes) {
	selectImage(GdSourceTitle);
	psSrc = getImageID();
	GuidedMeasureView();
	psBright = GdBrightSpec();
	psSizeNames = newArray(psSizes.length);
	psSizeAt = 0;
	for (psI = 0; psI < psSizes.length; psI++) {
		psSizeNames[psI] = GdSizeName(psSizes[psI]);
		if (abs(psSizes[psI] - GdSize) < 0.000001) psSizeAt = psI;
	}
	psPanels = "";
	for (psI = 0; psI < GdVN.length; psI++) {
		selectImage(GdVN[psI]);
		psId = getImageID();
		psCur = "false";
		if (GdVCur[psI] == 1) psCur = "true";
		if (psI > 0) psPanels = psPanels + ", ";
		psPanels = psPanels + "{current: " + psCur + ", mask: " + d2s(psId, 0)
			+ ", objects: " + d2s(GdVObj[psI], 0) + ", pixels: " + d2s(GdVC[psI], 0) + "}";
	}
	selectImage(psSrc);
	psTitle = GdRoundTitle + " - round " + d2s(GdRound + 1, 0);
	psMarkKind = 0;
	if (GdMarkAt >= 0) psMarkKind = GdMarkKind;
	//Assigned first: a call is not passed into a user function where it stands [rulebook]
	psFields = GuidedPaintedFields();
	psOutlines = GdOutlineSpec();
	psPlace = GdPlaceSpec();
	psBack = "";
	for (psI = 0; psI < GdBackTo.length; psI++) {
		if (psI > 0) psBack = psBack + ", ";
		psBack = psBack + "{label: " + GdJsQuote(GdBackWords[psI]) + ", answer: " + GdJsQuote(GdBackTo[psI])
			+ ", tip: " + GdJsQuote(GdBackTips[psI]) + "}";
	}
	psSpec = "{kind: 'round', title: " + GdJsQuote(psTitle)
		+ ", note: " + GdJsQuote(GD_PAINTED_NOTE)
		+ ", warning: " + GdJsQuote(GdBoundNote)
		+ ", source: " + d2s(psSrc, 0)
		+ ", " + psBright
		+ ", panels: [" + psPanels + "]"
		+ ", mark: " + d2s(GdMarkAt, 0) + ", markKind: " + d2s(psMarkKind, 0)
		+ ", " + psFields
		+ ", sizes: " + GdJsStrings(psSizeNames)
		+ ", size: " + d2s(psSizeAt, 0)
		+ ", unitSize: ''"
		+ ", noMark: " + GdJsQuote(GD_NOMARK)
		+ ", noGreen: " + GdJsQuote(GD_NOGREEN)
		+ ", returnsLabel: " + GdJsQuote(GD_RETURN_TO) + ", returns: [" + psBack + "]"
		+ ", labels: {refine: " + GdJsQuote(GD_REFINE) + ", next: " + GdJsQuote(GD_NEXT)
		+ ", done: " + GdJsQuote(GD_DONE) + ", many: " + GdJsQuote(GD_MANY)
		+ ", brighter: " + GdJsQuote(GD_BRIGHTER) + ", darker: " + GdJsQuote(GD_DARKER)
		+ ", reset: " + GdJsQuote(GD_RESET)
		+ ", signal: 'Signal only', disc: " + GdJsQuote(GD_DISC_NOTE) + ", current: " + GdJsQuote(GD_CURRENT)
		+ ", outline: 'Outline color'"
		+ ", marks: " + GdJsStrings(GdMarkNames) + "}"
		+ ", " + psOutlines
		+ ", " + psPlace + "}";
	return psSpec;
}

/* Where every painted window goes: centred across the screen, its top under
 * the ImageJ toolbar. The windows fill the screen's width, so there is no
 * left column to keep clear. A routine's own painted windows use it too.
 */
function GdPlaceSpec() {
	wpY = GdWindowY();
	wpOut = "center: true, x: 0, y: " + d2s(wpY, 0) + ", scripted: ''";
	return wpOut;
}

//The outline colours offered and the one in force, as a window's spec takes them
function GdOutlineSpec() {
	osOut = "";
	for (osI = 0; osI < GD_OUTLINE_NAMES.length; osI++) {
		if (osI > 0) osOut = osOut + ", ";
		osOut = osOut + "{name: '" + GD_OUTLINE_NAMES[osI] + "', rgb: " + d2s(GD_OUTLINE_RGB[osI], 0) + "}";
	}
	osOut = "outlines: [" + osOut + "], outline: " + d2s(GdOutlineAt, 0);
	return osOut;
}

//The outline colour a window answered, by position; kept as it was otherwise
function GdReadOutline(roLines) {
	roV = GetStoredParameter(roLines, "outline");
	roN = parseInt(roV);
	if (isNaN(roN)) return;
	if (roN < 0) return;
	if (roN >= GD_OUTLINE_NAMES.length) return;
	GdOutlineAt = roN;
}

//A harness's answer for the next showing of a painted window, "" to build it
function GdScripted(ssKind) {
	ssOut = "";
	if (ssKind == "round") {
		if (GdPaintedScriptedAt < GdPaintedScripted.length) {
			ssOut = GdPaintedScripted[GdPaintedScriptedAt];
			GdPaintedScriptedAt = GdPaintedScriptedAt + 1;
		}
	}
	if (ssKind == "sizes") {
		if (GdSizesScriptedAt < GdSizesScripted.length) {
			ssOut = GdSizesScripted[GdSizesScriptedAt];
			GdSizesScriptedAt = GdSizesScriptedAt + 1;
		}
	}
	return ssOut;
}

/* ---- the bench (see THE BENCH in the block head) ---- */

/* Row fbRow's bounds and hold dropped, 0 every row's: that row's image changed
 * (a bound is a judgement on one image). The records are
 * not touched.
 */
function GdForgetBounds(fbRow) {
	fbV = newArray(0);
	fbT = newArray(0);
	fbR = newArray(0);
	fbK2 = newArray(0);
	for (fbK = 0; fbK < GdBT.length; fbK++) {
		if (fbRow == 0) continue;
		if (GdBR[fbK] == fbRow) continue;
		fbT = Array.concat(fbT, GdBT[fbK]);
		fbR = Array.concat(fbR, GdBR[fbK]);
		fbK2 = Array.concat(fbK2, GdBK[fbK]);
		for (fbI = 0; fbI < GdN; fbI++) fbV = Array.concat(fbV, GdBV[fbK * GdN + fbI]);
	}
	GdBV = fbV;
	GdBT = fbT;
	GdBR = fbR;
	GdBK = fbK2;
	for (fbI = 0; fbI < GdHoldK.length; fbI++) {
		if (fbRow == 0) GdHoldK[fbI] = -1;
		if (fbRow == fbI + 1) GdHoldK[fbI] = -1;
	}
}

//True when bounds stand on both sides of one row: too few somewhere, too many somewhere
function GdBracketed() {
	for (bkRow = 1; bkRow <= 2; bkRow++) {
		bkFew = false;
		bkMany = false;
		for (bkK = 0; bkK < GdBT.length; bkK++) {
			if (GdBR[bkK] == bkRow) {
				if (GdBT[bkK] == 3) bkFew = true;
				if (GdBT[bkK] == 4) bkMany = true;
			}
		}
		if (bkFew) {
			if (bkMany) return true;
		}
	}
	return false;
}

/* True when the search should narrow where it would widen: the bench, stepping
 * one way, between bounds on both sides; the count marks (GdCountMarks)
 * between bounds on both sides, whatever the last mark. Wider steps only land
 * on settings a bound rules out.
 */
function GdBenchNarrows() {
	if (GdCountMarks) {
		bnC = GdBracketed();
		return bnC;
	}
	if (!GdBench) return false;
	if (GdSide == 0) return false;
	bnB = GdBracketed();
	if (bnB) return true;
	return false;
}

/* THE BENCH'S ANSWER, each row's mark GdMarkRow on survivor GdMarkAt
 * (GdShowBench has refused anything else). A mark against an earlier bound on
 * its row drops that bound first: the newest answer stands, and the next
 * screen says so (GdBenchWarn).
 *   every row Refine   the survivor becomes the centre through GdTakePick,
 *                      exactly as a pick does; the rounds go both ways again
 *   a row up or down   a bound for that row at the survivor's settings and
 *                      its count there (none for fewer than nothing), a row
 *                      left Refine holds its count (GdHoldK), and the survivor
 *                      is the centre; the rounds are directed (GdSide). After
 *                      round 1 the steps start at half the coarse spacing, as
 *                      after a pick, with no range set from the render: the
 *                      mark says the answer is NOT in this one's
 *                      neighbourhood. With bounds on both sides of a row,
 *                      every mark narrows.
 */
function GdTakeMark() {
	tmP = GdMarkAt;
	for (tmI = 0; tmI < GdN; tmI++) GdCur[tmI] = GdVV[tmP * GdN + tmI];
	//Each row's count at the column, and the way its mark asks it to go
	tmN = newArray(2);
	tmAll = true;
	for (tmR = 0; tmR < 2; tmR++) {
		tmN[tmR] = GdBenchCount(tmR + 1, tmP);
		GdSideRow[tmR] = 0;
		if (GdMarkRow[tmR] == GD_MARK_UP) GdSideRow[tmR] = 1;
		if (GdMarkRow[tmR] == GD_MARK_DOWN) GdSideRow[tmR] = -1;
		if (GdSideRow[tmR] != 0) tmAll = false;
	}
	tmRows = GdDropContradicted(tmN);
	if (tmRows != "") GdBenchWarn = "This mark contradicts an earlier one on " + tmRows + ", so the earlier one no longer counts.";
	GdHoldK[0] = -1;
	GdHoldK[1] = -1;
	if (tmAll) {
		GdSide = 0;
		GdPick = tmP;
		GdTakePick(GD_REFINE);
		return;
	}
	for (tmR = 0; tmR < 2; tmR++) {
		if (tmN[tmR] < 0) continue;
		if (GdSideRow[tmR] == 0) {
			GdHoldK[tmR] = tmN[tmR];
			continue;
		}
		tmType = 3;
		if (GdSideRow[tmR] < 0) tmType = 4;
		//Fewer than none cannot be asked for: no bound, and the screen says why
		if (tmType == 4) {
			if (tmN[tmR] <= 0) {
				tmNone = "Row " + d2s(tmR + 1, 0) + " has no " + GdUnit + " there, so the search cannot look for fewer.";
				if (GdBenchArea) tmNone = "Row " + d2s(tmR + 1, 0) + " has nothing outlined there, so the search cannot outline less.";
				if (GdBenchWarn != "") tmNone = " " + tmNone;
				GdBenchWarn = GdBenchWarn + tmNone;
				continue;
			}
		}
		GdBV = Array.concat(GdBV, GdCur);
		GdBT = Array.concat(GdBT, tmType);
		GdBR = Array.concat(GdBR, tmR + 1);
		GdBK = Array.concat(GdBK, tmN[tmR]);
	}
	GdSide = 2;
	if (GdSideRow[0] == GdSideRow[1]) GdSide = GdSideRow[0];
	GdJustNarrowed = false;
	for (tmI = 0; tmI < GdN; tmI++) GdC[tmI] = GdVV[tmP * GdN + tmI];
	if (GdRound == 0) {
		for (tmI = 0; tmI < GdN; tmI++) {
			GdQ[tmI] = GdCoarse(tmI);
			GdR[tmI] = sqrt(GdQ[tmI]);
		}
	} else {
		tmBr = GdBracketed();
		if (tmBr) {
			for (tmI = 0; tmI < GdN; tmI++) GdR[tmI] = sqrt(GdR[tmI]);
			GdJustNarrowed = true;
		}
	}
	GdRound = GdRound + 1;
}

/* Drops every bound the new marks go against, row by row, dcN holding each
 * row's count at the marked column (-1 unknown): a too-few bound (more than K
 * wanted) when its row is now Refine or down at K or fewer, a too-many bound
 * (fewer than K) when its row is now Refine or up at K or more. Returns the
 * rows that lost one, in words ("" none).
 */
function GdDropContradicted(dcN) {
	dcV = newArray(0);
	dcT = newArray(0);
	dcR = newArray(0);
	dcK = newArray(0);
	dcLost = newArray(0, 0);
	for (dcB = 0; dcB < GdBT.length; dcB++) {
		dcRow = GdBR[dcB];
		dcHave = dcN[dcRow - 1];
		dcM = GdMarkRow[dcRow - 1];
		dcOut = false;
		if (dcHave >= 0) {
			if (GdBT[dcB] == 3) {
				if (dcM != GD_MARK_UP) {
					if (dcHave <= GdBK[dcB]) dcOut = true;
				}
			}
			if (GdBT[dcB] == 4) {
				if (dcM != GD_MARK_DOWN) {
					if (dcHave >= GdBK[dcB]) dcOut = true;
				}
			}
		}
		if (dcOut) {
			dcLost[dcRow - 1] = 1;
			continue;
		}
		dcT = Array.concat(dcT, GdBT[dcB]);
		dcR = Array.concat(dcR, dcRow);
		dcK = Array.concat(dcK, GdBK[dcB]);
		for (dcI = 0; dcI < GdN; dcI++) dcV = Array.concat(dcV, GdBV[dcB * GdN + dcI]);
	}
	GdBV = dcV;
	GdBT = dcT;
	GdBR = dcR;
	GdBK = dcK;
	dcS = "";
	if (dcLost[0] == 1) dcS = "row 1";
	if (dcLost[1] == 1) {
		if (dcS != "") dcS = dcS + " and ";
		dcS = dcS + "row 2";
	}
	return dcS;
}

//Row bcRow's count on survivor bcK: objects, else pixels, and always pixels with
//GdBenchArea; -1 when not rendered there
function GdBenchCount(bcRow, bcK) {
	if (bcRow == 1) {
		if (bcK >= GdVObj.length) return -1;
		if (GdBenchArea) return GdVC[bcK];
		if (GdVObj[bcK] >= 0) return GdVObj[bcK];
		return GdVC[bcK];
	}
	if (bcK >= GdVObj2.length) return -1;
	if (GdBenchArea) return GdVC2[bcK];
	if (GdVObj2[bcK] >= 0) return GdVObj2[bcK];
	return GdVC2[bcK];
}

//Outlined pixels on row baRow in words: their share of its selection, as the captions give it
function GdBenchAmount(baRow, baN) {
	baOut = d2s(baN, 0) + " px";
	if (GdRowPx[baRow - 1] > 0) baOut = d2s(100 * baN / GdRowPx[baRow - 1], 1) + "%";
	return baOut;
}

//Whether row hrRow is held to anything: a bound, or a Refine image's count
function GdBenchHeld(hrRow) {
	if (GdHoldK[hrRow - 1] >= 0) return true;
	for (hrB = 0; hrB < GdBR.length; hrB++) {
		if (GdBR[hrB] == hrRow) return true;
	}
	return false;
}

/* Whether survivor fiK moves row fiRow as marked: more objects than every
 * too-few bound's count, fewer than every too-many bound's, and within GD_HOLD
 * of a held count, as count + 1. A row not rendered fits.
 */
function GdBenchFits(fiRow, fiK) {
	fiN = GdBenchCount(fiRow, fiK);
	if (fiN < 0) return true;
	for (fiB = 0; fiB < GdBT.length; fiB++) {
		if (GdBR[fiB] != fiRow) continue;
		if (GdBT[fiB] == 3) {
			if (fiN <= GdBK[fiB]) return false;
		}
		if (GdBT[fiB] == 4) {
			if (fiN >= GdBK[fiB]) return false;
		}
	}
	fiH = GdHoldK[fiRow - 1];
	if (fiH >= 0) {
		if (fiN + 1 > GD_HOLD * (fiH + 1)) return false;
		if (GD_HOLD * (fiN + 1) < fiH + 1) return false;
	}
	return true;
}

/* How far survivor mbK misses row mbRow's marks, in log counts (0 when it
 * fits): the nearest misses are shown when nothing fits (GdBenchMisses).
 */
function GdBenchMissBy(mbRow, mbK) {
	mbN = GdBenchCount(mbRow, mbK);
	if (mbN < 0) return 0;
	mbS = 0;
	for (mbB = 0; mbB < GdBT.length; mbB++) {
		if (GdBR[mbB] != mbRow) continue;
		mbK2 = GdBK[mbB];
		if (GdBT[mbB] == 3) {
			if (mbN <= mbK2) mbS = mbS + log((mbK2 + 2) / (mbN + 1));
		}
		if (GdBT[mbB] == 4) {
			if (mbN >= mbK2) mbS = mbS + log((mbN + 1) / maxOf(mbK2, 1));
		}
	}
	mbH = GdHoldK[mbRow - 1];
	if (mbH >= 0) {
		mbTop = GD_HOLD * (mbH + 1);
		mbBot = (mbH + 1) / GD_HOLD;
		if (mbN + 1 > mbTop) mbS = mbS + log((mbN + 1) / mbTop);
		if (mbN + 1 < mbBot) mbS = mbS + log(mbBot / (mbN + 1));
	}
	return mbS;
}

/* THE MARKS READ OFF THE COUNTS (the bench, a later round): when either row is
 * held to anything, every survivor is rendered on the second image if its row
 * is held (GdBenchOther; GdReorder then carries those masks through thinning),
 * and every survivor that moves an image against its marks goes, the centre
 * never. Returns how many but the centre fit; -1 when no row is held or there
 * is nothing to read. With none fitting, nothing is dropped: GuidedRun widens,
 * or shows the nearest misses (GdBenchMisses).
 */
function GdBenchFilter() {
	bfN = GdVN.length;
	if (bfN == 0) return -1;
	bfOn1 = GdBenchHeld(1);
	bfOn2 = GdBenchHeld(2);
	if (!bfOn1) {
		if (!bfOn2) return -1;
	}
	//GdFoldRows has rendered them there already
	if (bfOn2) {
		if (GdVN2.length != bfN) GdBenchOther();
	}
	bfKeep = newArray(bfN);
	bfFit = 0;
	for (bfK = 0; bfK < bfN; bfK++) {
		if (GdVCur[bfK] == 1) {
			bfKeep[bfK] = 1;
			continue;
		}
		bfA = GdBenchFits(1, bfK);
		bfB = GdBenchFits(2, bfK);
		if (bfA) {
			if (bfB) {
				bfKeep[bfK] = 1;
				bfFit = bfFit + 1;
			}
		}
	}
	if (bfFit > 0) GdReorder(bfKeep, false);
	return bfFit;
}

/* Nothing moved every image as marked, after the widenings: the centre and the
 * GD_MAXSHOW - 1 nearest misses (GdBenchMissBy, both rows summed), and a red
 * line that says what could not be had. It names the rows nothing moved as
 * marked, or, when each row alone could be, says they could not be together.
 */
function GdBenchMisses() {
	msN = GdVN.length;
	if (msN == 0) return;
	msOk = newArray(0, 0);
	msScore = newArray(msN);
	for (msK = 0; msK < msN; msK++) {
		if (GdVCur[msK] == 1) {
			msScore[msK] = -1;
			continue;
		}
		for (msR = 1; msR <= 2; msR++) {
			msFits = GdBenchFits(msR, msK);
			if (msFits) msOk[msR - 1] = 1;
		}
		msA = GdBenchMissBy(1, msK);
		msB = GdBenchMissBy(2, msK);
		msScore[msK] = msA + msB;
	}
	msRank = Array.rankPositions(msScore);
	msKeep = newArray(msN);
	for (msJ = 0; msJ < msN; msJ++) {
		if (msJ < GD_MAXSHOW) msKeep[msRank[msJ]] = 1;
	}
	GdReorder(msKeep, false);
	//The rows nothing moved as marked; every held row when each alone could be
	msFailed = false;
	for (msR = 1; msR <= 2; msR++) {
		msHeld = GdBenchHeld(msR);
		if (msHeld) {
			if (msOk[msR - 1] == 0) msFailed = true;
		}
	}
	msWhat = "";
	for (msR = 1; msR <= 2; msR++) {
		msHeld = GdBenchHeld(msR);
		if (!msHeld) continue;
		if (msFailed) {
			if (msOk[msR - 1] == 1) continue;
		}
		msWants = GdBenchWants(msR);
		if (msWhat != "") msWhat = msWhat + " and ";
		msWhat = msWhat + "row " + d2s(msR, 0) + " " + msWants;
	}
	msLine = "No setting tried gives " + msWhat + ". These are the closest.";
	if (!msFailed) msLine = "No setting tried gives " + msWhat + " at once. These are the closest.";
	if (GdBenchWarn != "") msLine = " " + msLine;
	GdBenchWarn = GdBenchWarn + msLine;
}

//What row bwRow is held to, in words: "more than 40 puncta", "between 7 and 15 puncta".
//By area one range, its bounds and hold together: "between 6.7% and 8.7% outlined"
function GdBenchWants(bwRow) {
	bwMore = -1;
	bwFewer = -1;
	for (bwB = 0; bwB < GdBT.length; bwB++) {
		if (GdBR[bwB] != bwRow) continue;
		if (GdBT[bwB] == 3) {
			if (GdBK[bwB] > bwMore) bwMore = GdBK[bwB];
		}
		if (GdBT[bwB] == 4) {
			if (bwFewer < 0) bwFewer = GdBK[bwB];
			if (GdBK[bwB] < bwFewer) bwFewer = GdBK[bwB];
		}
	}
	bwH = GdHoldK[bwRow - 1];
	bwLo = -1;
	bwHi = -1;
	if (bwH >= 0) {
		bwLo = maxOf(0, Math.ceil((bwH + 1) / GD_HOLD) - 1);
		bwHi = floor(GD_HOLD * (bwH + 1)) - 1;
	}
	if (GdBenchArea) {
		bwLo = maxOf(bwLo, bwMore);
		if (bwHi < 0) bwHi = bwFewer;
		else if (bwFewer >= 0) bwHi = minOf(bwHi, bwFewer);
		bwT = GdBenchAmount(bwRow, bwLo);
		bwT2 = GdBenchAmount(bwRow, bwHi);
		if (bwHi < 0) return "more than " + bwT + " outlined";
		if (bwLo < 0) return "less than " + bwT2 + " outlined";
		return "between " + bwT + " and " + bwT2 + " outlined";
	}
	bwS = "";
	if (bwMore >= 0) bwS = "more than " + d2s(bwMore, 0);
	if (bwFewer >= 0) {
		if (bwS != "") bwS = bwS + " and ";
		bwS = bwS + "fewer than " + d2s(bwFewer, 0);
	}
	if (bwH >= 0) {
		if (bwS != "") bwS = bwS + " and ";
		if (bwLo == bwHi) bwS = bwS + d2s(bwLo, 0);
		else bwS = bwS + "between " + d2s(bwLo, 0) + " and " + d2s(bwHi, 0);
	}
	bwS = bwS + " " + GdUnit;
	return bwS;
}

/* The survivors in an order that rebuilds the routine's stages least: each next
 * one shares the most leading settings with the one before, the leading ones
 * being the most expensive to re-render (GuidedDefine's contract). The routine
 * holds one image's stages at a time, so a pass over another image starts them
 * again whatever the order; this keeps the rest from starting over.
 */
function GdStageOrder() {
	goN = GdVN.length;
	goOut = newArray(goN);
	goUsed = newArray(goN);
	goPrev = -1;
	for (goJ = 0; goJ < goN; goJ++) {
		goBest = -1;
		goBestS = -1;
		for (goI = 0; goI < goN; goI++) {
			if (goUsed[goI] == 1) continue;
			goS = 0;
			if (goPrev >= 0) goS = GdSharedLead(goPrev, goI);
			if (goS > goBestS) {
				goBestS = goS;
				goBest = goI;
			}
		}
		goOut[goJ] = goBest;
		goUsed[goBest] = 1;
		goPrev = goBest;
	}
	return goOut;
}

//How many leading settings survivors a and b share
function GdSharedLead(glA, glB) {
	for (glI = 0; glI < GdN; glI++) {
		glVa = GdVV[glA * GdN + glI];
		glVb = GdVV[glB * GdN + glI];
		if (abs(glVa - glVb) > 0.000001 * maxOf(abs(glVa), 0.000001)) return glI;
	}
	return GdN;
}

/* THE SECOND IMAGE: every survivor rendered on it through GuidedOtherRender
 * and kept as a hidden mask GdO<n> beside its GdM<n>, with its pixels, coverage
 * and objects. Never pruned and never recorded: the second image is judged,
 * not searched.
 */
function GdBenchOther() {
	GdClearOther();
	if (GdBenchRows < 2) return;
	boN = GdVN.length;
	if (boN == 0) return;
	GdVN2 = newArray(boN);
	GdVC2 = newArray(boN);
	GdVPct2 = newArray(boN);
	GdVObj2 = newArray(boN);
	boOrder = GdStageOrder();
	GdLogStart();
	for (boJ = 0; boJ < boN; boJ++) {
		boI = boOrder[boJ];
		boInfo = "Second image, outline " + d2s(boJ + 1, 0) + " of " + d2s(boN, 0);
		GdProgress(boJ, boN, boInfo);
		for (boK = 0; boK < GdN; boK++) {
			GdCur[boK] = GdVV[boI * GdN + boK];
			GdPtLo[boK] = -1;
			GdPtHi[boK] = -1;
		}
		GdOutPct = 0;
		GdOutPx = 0;
		GdOutN = -1;
		GuidedOtherRender();
		if (!isOpen("GdMask")) exit("Smart settings made no mask. This is a bug in FluoroMAP, not in your settings.");
		boName = "GdO" + d2s(boI, 0);
		if (isOpen(boName)) close(boName);
		selectImage("GdMask");
		rename(boName);
		GdVN2[boI] = boName;
		GdVC2[boI] = GdOutPx;
		GdVPct2[boI] = GdOutPct;
		GdVObj2[boI] = GdOutN;
	}
	GdProgress(boN, boN, "Rendering done");
	GdLogEnd();
}

//Whether a round's tests are one choice only when they match on both rows (GdFoldRows)
function GdTwoRowFit() {
	if (!GdBench) return false;
	if (!GdBenchFit) return false;
	if (GdBenchRows < 2) return false;
	return true;
}

/* ONE CHOICE ON BOTH ROWS, with GdTwoRowFit: every test is rendered on the second
 * row, and one goes only when an earlier one drew the same outline there and on
 * the first. Judged on the first row alone, as each is rendered, a first row that
 * no longer changes would fold every test into the current settings, and no mark
 * on the second could move it. A round has at most GdFitN tests, so this is a few
 * renders. The centre is the first survivor, so it is never the one that goes.
 * Returns how many are left.
 */
function GdFoldRows() {
	GdBenchOther();
	fwN = GdVN.length;
	if (fwN < 2) return fwN;
	fwKeep = newArray(fwN);
	fwLeft = 0;
	for (fwK = 0; fwK < fwN; fwK++) {
		fwNew = true;
		for (fwJ = 0; fwJ < fwK; fwJ++) {
			if (fwKeep[fwJ] == 0) continue;
			fwSame = GdSameKept(1, fwK, fwJ);
			if (fwSame) fwSame = GdSameKept(2, fwK, fwJ);
			if (fwSame) {
				fwNew = false;
				break;
			}
		}
		if (fwNew) {
			fwKeep[fwK] = 1;
			fwLeft = fwLeft + 1;
		}
	}
	if (fwLeft < fwN) GdReorder(fwKeep, false);
	return fwLeft;
}

//Whether survivors skA and skB draw one outline on row skRow, by the rule the round keeps by (GdKeepIfNew, GdKeepByStrips)
function GdSameKept(skRow, skA, skB) {
	skNameA = GdVN[skA];
	skNameB = GdVN[skB];
	skPxA = GdVC[skA];
	skPxB = GdVC[skB];
	skObjA = GdVObj[skA];
	skObjB = GdVObj[skB];
	if (skRow == 2) {
		skNameA = GdVN2[skA];
		skNameB = GdVN2[skB];
		skPxA = GdVC2[skA];
		skPxB = GdVC2[skB];
		skObjA = GdVObj2[skA];
		skObjB = GdVObj2[skB];
	}
	skLimit = GD_SAME;
	if (GdSameStrips) {
		if (skObjA != skObjB) return false;
		skLimit = GD_SAMEPRE;
	}
	if (skPxA + skPxB > 0) {
		if (2 * minOf(skPxA, skPxB) / (skPxA + skPxB) < skLimit) return false;
	}
	if (GdSameStrips) {
		skOne = GdSameLocal(skNameA, skNameB);
		return skOne;
	}
	skDice = GdDice(skNameA, skNameB, skPxA, skPxB);
	if (skDice >= GD_SAME) return true;
	return false;
}

function GdClearOther() {
	for (coI = 0; coI < GdVN2.length; coI++) {
		coName = GdVN2[coI];
		if (isOpen(coName)) close(coName);
	}
	GdVN2 = newArray(0);
	GdVC2 = newArray(0);
	GdVPct2 = newArray(0);
	GdVObj2 = newArray(0);
}

/* A new cell in row 1: the shown survivors rendered on it in place, so each
 * column keeps its settings and its place. Not thinned or reordered again: the
 * columns are settings, and the operator is comparing them.
 */
function GdBenchRerender() {
	reN = GdVN.length;
	if (reN == 0) return;
	reOrder = GdStageOrder();
	GdLogStart();
	for (reJ = 0; reJ < reN; reJ++) {
		reI = reOrder[reJ];
		reInfo = "New selection, outline " + d2s(reJ + 1, 0) + " of " + d2s(reN, 0);
		GdProgress(reJ, reN, reInfo);
		for (reK = 0; reK < GdN; reK++) {
			GdCur[reK] = GdVV[reI * GdN + reK];
			GdPtLo[reK] = -1;
			GdPtHi[reK] = -1;
		}
		GdOutPct = 0;
		GdOutPx = 0;
		GdOutN = -1;
		GuidedRender();
		if (!isOpen("GdMask")) exit("Smart settings made no mask. This is a bug in FluoroMAP, not in your settings.");
		reName = GdVN[reI];
		if (isOpen(reName)) close(reName);
		selectImage("GdMask");
		rename(reName);
		GdVC[reI] = GdOutPx;
		GdVPct[reI] = GdOutPct;
		GdVObj[reI] = GdOutN;
	}
	GdProgress(reN, reN, "Rendering done");
	GdLogEnd();
}

/* THE BENCH SCREEN (BenchRound, in "Shared scripts/Measurement windows.js").
 * Asks until the answer is a mark to run on or a Refine column to accept, and
 * handles everything else here: View many cells (GdBenchMany), and a new cell
 * for either row, after which the same columns are rendered on it and asked
 * again. A new cell forgets that row's bounds, hold and lens, the first the
 * empties too (GdEmptyLocal's rule); with no other cell to take, the routine's
 * line (GdBenchWarn) comes back in red over the same round. Each row's picture and region are made
 * for the window first (GdBenchBases) and put away after. Returns
 * GD_BENCH_RUN or GD_BENCH_ACCEPT, with GdMarkAt and GdMarkRow set; Accept
 * only on a column Refine in every row. The window stays up across every press
 * but Accept (GdBenchOpen, BenchLive), so each showing here goes into it.
 */
function GdShowBench() {
	sbWarn = GdBenchWarn;
	GdBenchWarn = "";
	GdMarkAt = -1;
	GdMarkRow[0] = 0;
	GdMarkRow[1] = 0;
	GdPage = 0;
	GdBenchBases(0);
	sbAsk = true;
	while (sbAsk) {
		sbSpec = GdBenchSpec(sbWarn);
		sbOut = GdBenchAsk(sbSpec, "BenchRound");
		//Closing the window stops the routine, as on every window here
		if (sbOut == "CANCEL") exit;
		if (sbOut == "HEADLESS") exit("Smart settings needs a screen, and this ImageJ is running without one.");
		sbAct = GdReadBench(sbOut);
		sbWarn = "";
		//The one press that closes the window (BenchLive.next)
		if (sbAct == GD_BENCH_ACCEPT) GdBenchOpen = false;
		if (sbAct == GD_BENCH_MANY) {
			GdBenchMany();
			sbWarn = GdBenchWarn;
			GdBenchWarn = "";
			continue;
		}
		if (sbAct == GD_BENCH_NEW2) {
			GuidedNewCell(2, GdChoiceVal2);
			if (GdBenchWarn != "") {
				sbWarn = GdBenchWarn;
				GdBenchWarn = "";
				continue;
			}
			GdForgetBounds(2);
			GdLensX[1] = -1;
			GdLensY[1] = -1;
			GdBenchOther();
			GdBenchBases(2);
			GdJournalSave(true, true);
			continue;
		}
		if (sbAct == GD_BENCH_NEW1) {
			GuidedNewCell(1, GdChoiceVal);
			if (GdBenchWarn != "") {
				sbWarn = GdBenchWarn;
				GdBenchWarn = "";
				continue;
			}
			GdForgetEmpties();
			GdForgetBounds(1);
			GdLensX[0] = -1;
			GdLensY[0] = -1;
			GdBenchRerender();
			GdBenchBases(1);
			GdJournalSave(true, true);
			continue;
		}
		//GdReadBench leaves a column only with every row's mark
		sbMarked = true;
		if (GdMarkAt < 0) sbMarked = false;
		if (sbAct == GD_BENCH_RUN) {
			if (sbMarked) {
				GdBenchDropBases();
				return sbAct;
			}
			sbWarn = GD_BENCH_NOMARK;
			if (GdBenchArea) sbWarn = GD_BENCH_NOMARK_AREA;
			continue;
		}
		sbGreen = sbMarked;
		for (sbR = 0; sbR < GdMarkRow.length; sbR++) {
			if (GdMarkRow[sbR] != GD_MARK_REFINE) sbGreen = false;
		}
		if (sbGreen) {
			GdBenchDropBases();
			return sbAct;
		}
		sbWarn = GD_BENCH_NOGREEN;
		if (GdBenchRows < 2) sbWarn = GD_BENCH_NOGREEN_ONE;
	}
	return "";
}

/* Each row's picture and region for the window: GuidedBase's for row 1 and
 * GuidedOtherBase's for row 2, kept hidden as "GdB1", "GdR1", "GdB2" and
 * "GdR2"; bbRow 0 makes both, 1 or 2 that row's only. A row with no region
 * gets none, and the window draws no edge on it.
 */
function GdBenchBases(bbRow) {
	if (bbRow != 2) {
		GdBenchDropBase(1);
		GuidedBase();
		GdBenchKeepBase(1);
	}
	bbTwo = false;
	if (bbRow != 1) {
		if (GdBenchRows > 1) bbTwo = true;
	}
	if (bbTwo) {
		GdBenchDropBase(2);
		GuidedOtherBase();
		GdBenchKeepBase(2);
	}
	GuidedRelease();
}

function GdBenchKeepBase(kbRow) {
	kbB = "GdB" + d2s(kbRow, 0);
	kbR = "GdR" + d2s(kbRow, 0);
	selectImage("GdBase");
	rename(kbB);
	if (isOpen("GdRegion")) {
		selectImage("GdRegion");
		rename(kbR);
	}
	GdRowGain[kbRow - 1] = GdOutGain;
}

function GdBenchDropBase(dbRow) {
	dbB = "GdB" + d2s(dbRow, 0);
	dbR = "GdR" + d2s(dbRow, 0);
	if (isOpen(dbB)) close(dbB);
	if (isOpen(dbR)) close(dbR);
}

function GdBenchDropBases() {
	GdBenchDropBase(1);
	GdBenchDropBase(2);
}

//An open image's ID by title, 0 when it is not open
function GdIdOf(ioTitle) {
	if (!isOpen(ioTitle)) return 0;
	selectImage(ioTitle);
	ioId = getImageID();
	return ioId;
}

/* The bench window's answer, lines joined by "\n": button=, column= (the
 * survivor, -1 none), mark1= and mark2= (each row's mark on it: 0 none,
 * GD_MARK_REFINE, GD_MARK_UP, GD_MARK_DOWN), folder1= and folder2= (indices
 * into GdChoiceItems, read into GdChoiceVal and GdChoiceVal2: the folder a
 * row's next new cell comes from), zoom=, page=, lens1=x,y and lens2=x,y (the
 * window's view, kept for its next showing), and objectview= with the object
 * color button. A column without a mark on every row, or marks without a
 * column, is no mark. With one row the second takes its mark, so every rule for
 * two reads it as asked for in both.
 */
function GdReadBench(bkOut) {
	bkLines = split(bkOut, "\n");
	bkAct = GetStoredParameter(bkLines, "button");
	bkKnown = false;
	if (bkAct == GD_BENCH_RUN) bkKnown = true;
	if (bkAct == GD_BENCH_NEW1) bkKnown = true;
	if (bkAct == GD_BENCH_NEW2) bkKnown = true;
	if (bkAct == GD_BENCH_MANY) bkKnown = true;
	if (bkAct == GD_BENCH_ACCEPT) bkKnown = true;
	if (!bkKnown) {
		GdBenchClose();
		exit("Smart settings' comparison window gave an answer FluoroMAP cannot read:\n \n" + bkOut);
	}
	GdMarkAt = -1;
	bkV = GetStoredParameter(bkLines, "column");
	bkCol = parseInt(bkV);
	if (!isNaN(bkCol)) {
		if (bkCol >= 0) {
			if (bkCol < GdVN.length) GdMarkAt = bkCol;
		}
	}
	bkAll = true;
	for (bkR = 0; bkR < 2; bkR++) {
		GdMarkRow[bkR] = 0;
		bkKey = "mark" + d2s(minOf(bkR + 1, GdBenchRows), 0);
		bkV = GetStoredParameter(bkLines, bkKey);
		bkM = parseInt(bkV);
		if (!isNaN(bkM)) {
			if (bkM >= GD_MARK_REFINE) {
				if (bkM <= GD_MARK_DOWN) GdMarkRow[bkR] = bkM;
			}
		}
		if (GdMarkRow[bkR] == 0) bkAll = false;
	}
	if (!bkAll) GdMarkAt = -1;
	if (GdMarkAt < 0) {
		GdMarkRow[0] = 0;
		GdMarkRow[1] = 0;
	}
	bkV = GetStoredParameter(bkLines, "folder1");
	bkF = parseInt(bkV);
	if (!isNaN(bkF)) {
		if (bkF >= 0) {
			if (bkF < GdChoiceItems.length) GdChoiceVal = GdChoiceItems[bkF];
		}
	}
	bkV = GetStoredParameter(bkLines, "folder2");
	bkF = parseInt(bkV);
	if (!isNaN(bkF)) {
		if (bkF >= 0) {
			if (bkF < GdChoiceItems.length) GdChoiceVal2 = GdChoiceItems[bkF];
		}
	}
	//The window's view, each read only when it parses
	bkV = GetStoredParameter(bkLines, "zoom");
	bkN = parseInt(bkV);
	if (!isNaN(bkN)) GdZoom = bkN;
	bkV = GetStoredParameter(bkLines, "page");
	bkN = parseInt(bkV);
	if (!isNaN(bkN)) GdPage = bkN;
	bkV = GetStoredParameter(bkLines, "objectview");
	if (bkV == "0") GdBenchObjectsAt = 0;
	if (bkV == "1") GdBenchObjectsAt = 1;
	for (bkR = 0; bkR < 2; bkR++) {
		bkKey = "lens" + d2s(bkR + 1, 0);
		bkV = GetStoredParameter(bkLines, bkKey);
		bkP = split(bkV, ",");
		if (bkP.length == 2) {
			bkPx = bkP[0];
			bkPy = bkP[1];
			bkX = parseInt(bkPx);
			bkY = parseInt(bkPy);
			if (!isNaN(bkX)) {
				if (!isNaN(bkY)) {
					GdLensX[bkR] = bkX;
					GdLensY[bkR] = bkY;
				}
			}
		}
	}
	return bkAct;
}

/* What the bench window is handed (BenchRound's head has the contract): the
 * columns in screen order, each with its letter, both masks' IDs, both object
 * counts and both pixel counts; each row's words, picture and region; the
 * folders and each row's (none on a blind bench); the view as last left; the
 * mark to open with (kept across View many cells and a refusal); the red line;
 * the words, "" for a button one row has no use for.
 */
function GdBenchSpec(bpWarn) {
	bpTitle = GdRoundTitle + " - round " + d2s(GdRound + 1, 0);
	bpNote = "Click a column to refine it, then click an image in it again for more " + GdUnit + ", again for fewer. Fewest " + GdUnit + " on the left. Click a whole selection to move its lens.";
	bpNoMark = GD_BENCH_NOMARK;
	bpNoGreen = GD_BENCH_NOGREEN;
	if (GdBenchArea) {
		bpNote = "Click a column to refine it, then click an image in it again to outline more, again to outline less. Least outlined on the left. Click a whole selection to move its lens.";
		bpNoMark = GD_BENCH_NOMARK_AREA;
	}
	bpNew1 = GD_BENCH_NEW1;
	bpNew2 = GD_BENCH_NEW2;
	bpMany = GD_BENCH_MANY;
	if (GdBenchRows < 2) {
		bpNoGreen = GD_BENCH_NOGREEN_ONE;
		bpNew1 = "";
		bpNew2 = "";
		bpMany = "";
	}
	bpCols = "";
	for (bpI = 0; bpI < GdVN.length; bpI++) {
		if (bpI > 0) bpCols = bpCols + ", ";
		bpLab = "" + fromCharCode(65 + bpI);
		if (GdVCur[bpI] == 1) bpLab = bpLab + " (current)";
		bpM1 = GdVN[bpI];
		bpId1 = GdIdOf(bpM1);
		bpId2 = 0;
		bpO2 = -1;
		bpC2 = -1;
		if (bpI < GdVN2.length) {
			bpM2 = GdVN2[bpI];
			bpId2 = GdIdOf(bpM2);
			bpO2 = GdVObj2[bpI];
			bpC2 = GdVC2[bpI];
		}
		bpCurS = "false";
		if (GdVCur[bpI] == 1) bpCurS = "true";
		bpCols = bpCols + "{label: " + GdJsQuote(bpLab) + ", current: " + bpCurS
			+ ", masks: [" + d2s(bpId1, 0) + ", " + d2s(bpId2, 0) + "]"
			+ ", objects: [" + d2s(GdVObj[bpI], 0) + ", " + d2s(bpO2, 0) + "]"
			+ ", pixels: [" + d2s(GdVC[bpI], 0) + ", " + d2s(bpC2, 0) + "]}";
	}
	bpRows = "";
	for (bpR = 1; bpR <= GdBenchRows; bpR++) {
		bpWords = GuidedRowLabel(bpR);
		bpB = GdIdOf("GdB" + d2s(bpR, 0));
		bpRg = GdIdOf("GdR" + d2s(bpR, 0));
		if (bpR > 1) bpRows = bpRows + ", ";
		bpRows = bpRows + "{label: " + GdJsQuote(bpWords) + ", base: " + d2s(bpB, 0) + ", region: " + d2s(bpRg, 0)
			+ ", gain: " + d2s(GdRowGain[bpR - 1], 6) + "}";
	}
	bpItems = GdJsStrings(GdChoiceItems);
	bpF1 = -1;
	bpF2 = -1;
	for (bpI = 0; bpI < GdChoiceItems.length; bpI++) {
		if (GdChoiceItems[bpI] == GdChoiceVal) bpF1 = bpI;
		if (GdChoiceItems[bpI] == GdChoiceVal2) bpF2 = bpI;
	}
	bpMore = ", folders: " + bpItems + ", folder1: " + d2s(bpF1, 0) + ", folder2: " + d2s(bpF2, 0);
	if (GdBenchBlind) bpMore = "";
	if (GdBenchArea) bpMore = bpMore + ", area: true";
	if (GdBenchFit) bpMore = bpMore + ", onePage: true";
	if (GdBenchObjects.length == 2) {
		bpWords = GdJsStrings(GdBenchObjects);
		bpMore = bpMore + ", objectView: {labels: " + bpWords + ", at: " + d2s(GdBenchObjectsAt, 0) + "}";
	}
	bpLens = "[[" + d2s(GdLensX[0], 0) + ", " + d2s(GdLensY[0], 0) + "], [" + d2s(GdLensX[1], 0) + ", " + d2s(GdLensY[1], 0) + "]]";
	bpMarks = GdJsStrings(GD_MARK_NAMES);
	bpY = GdWindowY();
	bpFresh = "true";
	if (GdBenchOpen) bpFresh = "false";
	bpSpec = "{title: " + GdJsQuote(bpTitle)
		+ ", fresh: " + bpFresh
		+ ", note: " + GdJsQuote(bpNote)
		+ ", warning: " + GdJsQuote(bpWarn)
		+ ", rows: [" + bpRows + "]"
		+ ", pixelUm: " + d2s(GdPixelUm, 9) + ", unit: " + GdJsQuote(GdUnit)
		+ ", objectPx: " + d2s(GdObjectPx, 3)
		+ ", columns: [" + bpCols + "]" + bpMore
		+ ", lens: " + bpLens
		+ ", zoom: " + d2s(GdZoom, 0) + ", page: " + d2s(GdPage, 0)
		+ ", marked: [" + d2s(GdMarkAt, 0) + ", " + d2s(GdMarkRow[0], 0) + ", " + d2s(GdMarkRow[1], 0) + "]"
		+ ", labels: {run: " + GdJsQuote(GD_BENCH_RUN) + ", new1: " + GdJsQuote(bpNew1)
		+ ", new2: " + GdJsQuote(bpNew2) + ", many: " + GdJsQuote(bpMany)
		+ ", accept: " + GdJsQuote(GD_BENCH_ACCEPT) + ", busy: " + GdJsQuote(GD_BENCH_BUSY)
		+ ", busyNew: " + GdJsQuote(GD_BENCH_BUSY_NEW) + ", busyMany: " + GdJsQuote(GD_BENCH_BUSY_MANY) + "}"
		+ ", marks: " + bpMarks
		+ ", noMark: " + GdJsQuote(bpNoMark) + ", noGreen: " + GdJsQuote(bpNoGreen)
		+ ", center: true, x: 0, y: " + d2s(bpY, 0)
		+ ", scripted: ''}";
	return bpSpec;
}

/* One showing of a bench window, baKind "BenchRound" or "BenchMany". A harness
 * answers through GdBenchScripted, one answer a showing, the bench and the
 * many-cells view alike, and no window is built. A script that throws answers
 * "" through eval [rulebook]: caught here, it stops the run saying why, with the
 * bench's window closed.
 */
function GdBenchAsk(baSpec, baKind) {
	if (GdBenchScriptedAt < GdBenchScripted.length) {
		baOut = GdBenchScripted[GdBenchScriptedAt];
		GdBenchScriptedAt = GdBenchScriptedAt + 1;
		return baOut;
	}
	baOut = GdWindowsCall("(function() { try { return '' + " + baKind + ".show(" + baSpec + "); } catch (e) { return 'ERROR|' + e; } })();");
	if (startsWith(baOut, "ERROR|")) {
		GdBenchClose();
		exit("Smart settings' comparison window failed:\n \n" + baOut);
	}
	if (baKind == "BenchRound") GdBenchOpen = true;
	return baOut;
}

//The kept bench window's grey line while the macro works with it up (BenchLive.say); nothing with none up
function GdBenchSay(gbsText) {
	if (!GdBenchOpen) return;
	gbsOut = GdWindowsCall("'' + BenchLive.say(" + GdJsQuote(gbsText) + ");");
}

/* The kept bench window closed, when the search leaves it for another screen
 * or stops (BenchLive.close); closed by the operator meanwhile, greyed, the run
 * stops, as on any closing.
 */
function GdBenchClose() {
	if (!GdBenchOpen) return;
	GdBenchOpen = false;
	gbcOut = GdWindowsCall("'' + BenchLive.close();");
	if (gbcOut == "CANCEL") exit;
}

/* VIEW MANY CELLS: one setting - the marked column when either of its images
 * is marked Refine (green), else the centre - rendered on several cells of
 * each row's folder by the routine (GuidedManyRender), shown (BenchMany), and
 * put away. For looking only: it changes no setting and no record, and
 * closing the view goes back as its button does. With no cell to show, a red
 * line on the bench says so (GdBenchWarn).
 */
function GdBenchMany() {
	GdManyCol = -1;
	for (bmI = 0; bmI < GdN; bmI++) GdCur[bmI] = GdC[bmI];
	bmGreen = false;
	for (bmR = 0; bmR < GdMarkRow.length; bmR++) {
		if (GdMarkRow[bmR] == GD_MARK_REFINE) bmGreen = true;
	}
	if (bmGreen) {
		if (GdMarkAt >= 0) {
			GdManyCol = GdMarkAt;
			for (bmI = 0; bmI < GdN; bmI++) GdCur[bmI] = GdVV[GdMarkAt * GdN + bmI];
		}
	}
	GdClearMany();
	GdLogStart();
	GuidedManyRender();
	GdLogEnd();
	if (GdManyN == 0) {
		GdBenchWarn = "There is no other selection to show.";
		return;
	}
	bmSpec = GdManySpec();
	GdBenchSay(GD_BENCH_BUSY_WAIT);
	bmOut = GdBenchAsk(bmSpec, "BenchMany");
	GdClearMany();
}

function GdClearMany() {
	for (cmI = 0; cmI < GdManyN; cmI++) {
		cmName = "GdY" + d2s(cmI, 0);
		if (isOpen(cmName)) close(cmName);
		cmName = "GdYB" + d2s(cmI, 0);
		if (isOpen(cmName)) close(cmName);
		cmName = "GdYR" + d2s(cmI, 0);
		if (isOpen(cmName)) close(cmName);
	}
	GdManyN = 0;
	GdManyRow = newArray(0);
	GdManyName = newArray(0);
	GdManyObj = newArray(0);
	GdManyPx = newArray(0);
	GdManyArea = newArray(0);
	GdManyGain = newArray(0);
}

/* What the many-cells view is handed (BenchMany's head): the setting shown, in
 * words, both rows' folders, and each cell's row, name, objects and the IDs of
 * its mask, picture and region, in the order the routine drew them. On a blind
 * bench the setting is named by its column, and the second row has no words.
 */
function GdManySpec() {
	mpNote = "Settings shown:";
	for (mpK = 0; mpK < GdN; mpK++) {
		if (mpK > 0) mpNote = mpNote + ",";
		mpNote = mpNote + " " + GdName[mpK] + " " + d2s(GdCur[mpK], GdDigits[mpK]);
	}
	if (GdBenchBlind) {
		mpNote = "Your current settings";
		if (GdManyCol >= 0) mpNote = "Column " + fromCharCode(65 + GdManyCol);
		mpNote = mpNote + " on other selections";
	}
	mpNote = mpNote + ". Click a selection to see it alone.";
	mpCells = "";
	mpTwo = false;
	for (mpI = 0; mpI < GdManyN; mpI++) {
		if (GdManyRow[mpI] == 2) mpTwo = true;
		if (mpI > 0) mpCells = mpCells + ", ";
		mpName = GdManyName[mpI];
		mpMask = GdIdOf("GdY" + d2s(mpI, 0));
		mpBase = GdIdOf("GdYB" + d2s(mpI, 0));
		mpRegion = GdIdOf("GdYR" + d2s(mpI, 0));
		mpCells = mpCells + "{row: " + d2s(GdManyRow[mpI], 0) + ", name: " + GdJsQuote(mpName)
			+ ", mask: " + d2s(mpMask, 0) + ", base: " + d2s(mpBase, 0) + ", region: " + d2s(mpRegion, 0)
			+ ", objects: " + d2s(GdManyObj[mpI], 0) + ", pixels: " + d2s(GdManyPx[mpI], 0)
			+ ", area: " + d2s(GdManyArea[mpI], 3) + ", gain: " + d2s(GdManyGain[mpI], 6) + "}";
	}
	mpR1 = "Row 1: " + GdChoiceVal;
	mpR2 = "Row 2: " + GdChoiceVal2;
	mpRows = "[" + GdJsQuote(mpR1) + ", " + GdJsQuote(mpR2) + "]";
	if (GdBenchBlind) {
		mpRows = "[" + GdJsQuote(GD_BENCH_OTHERS);
		if (mpTwo) mpRows = mpRows + ", ''";
		mpRows = mpRows + "]";
	}
	mpMore = "";
	if (GdBenchArea) mpMore = ", area: true";
	mpY = GdWindowY();
	mpSpec = "{title: 'Smart settings - many selections', note: " + GdJsQuote(mpNote)
		+ ", unit: " + GdJsQuote(GdUnit) + ", pixelUm: " + d2s(GdPixelUm, 9)
		+ ", rows: " + mpRows + ", cells: [" + mpCells + "]" + mpMore
		+ ", labels: {back: " + GdJsQuote(GD_BENCH_BACK) + "}"
		+ ", center: true, x: 0, y: " + d2s(mpY, 0) + ", scripted: ''}";
	return mpSpec;
}

/* The sizes the operator chooses between, in um2, smallest first: the steps,
 * plus GdSize when no step already carries its name.
 */
function GdSizeList() {
	zlSizes = Array.concat(newArray(0), GdSizeSteps);
	zlCur = GdSizeName(GdSize);
	zlHave = false;
	for (zlI = 0; zlI < zlSizes.length; zlI++) {
		//Setup's list, on the painted screens, by value
		if (GdPainted) {
			if (abs(zlSizes[zlI] - GdSize) < 0.000001) zlHave = true;
		} else {
			zlName = GdSizeName(zlSizes[zlI]);
			if (zlName == zlCur) zlHave = true;
		}
	}
	if (!zlHave) {
		if (GdSize > 0) zlSizes = Array.concat(zlSizes, GdSize);
	}
	Array.sort(zlSizes);
	return zlSizes;
}

//A size as the operator reads it: an entry in the round screen's list
function GdSizeName(snV) {
	snDigits = 3;
	//Setup's names on the painted screens: a whole value bare, anything else to the decimals it needs, at most 3
	if (GdPainted) {
		if (abs(snV * 100 - round(snV * 100)) < 0.000001) snDigits = 2;
		if (abs(snV * 10 - round(snV * 10)) < 0.000001) snDigits = 1;
		if (snV == round(snV)) snDigits = 0;
	}
	snName = d2s(snV, snDigits) + " um" + fromCharCode(178);
	return snName;
}

/* A size as a size screen's typed-size field shows it (GdSizeCustom): a whole
 * value bare, anything else to the decimals it needs, at most 4, the decimals
 * a typed size is kept to
 */
function GdSizeText(gztV) {
	gztDigits = 4;
	if (abs(gztV * 1000 - round(gztV * 1000)) < 0.000001) gztDigits = 3;
	if (abs(gztV * 100 - round(gztV * 100)) < 0.000001) gztDigits = 2;
	if (abs(gztV * 10 - round(gztV * 10)) < 0.000001) gztDigits = 1;
	if (gztV == round(gztV)) gztDigits = 0;
	gztOut = d2s(gztV, gztDigits);
	return gztOut;
}

/* THE SCREEN A ROUND ENDS ON COMES TO THE FRONT, over other programs as well as
 * over Fiji's own windows: Setup's ShRaiseDialog, renamed. Nothing after
 * Dialog.show() runs until OK, so GdRaiseDialog starts a short-lived thread that
 * waits up to five seconds for a showing dialog with that title and raises it.
 * Always-on-top and back, because Windows lets a background program only flash
 * its taskbar button on a plain toFront [ASSUMED, as in Setup]. Every call is
 * inside a try so nothing reaches stderr, which would open the Console; written
 * to the intersection of the two JavaScript engines [rulebook].
 */
function GdRaiseDialog(rdTitle) {
	rdJS = "(function() { var t = '" + rdTitle + "';"
		+ " var r = new java.lang.Runnable({ run: function() { try {"
		+ " for (var i = 0; i < 50; i++) {"
		+ " java.lang.Thread.sleep(100);"
		+ " var ws = java.awt.Window.getWindows();"
		+ " for (var j = 0; j < ws.length; j++) {"
		+ " var w = ws[j];"
		+ " if (w instanceof java.awt.Dialog) { if (w.isShowing()) { if (('' + w.getTitle()) == t) {"
		+ " w.setAlwaysOnTop(true); w.toFront(); w.setAlwaysOnTop(false); return;"
		+ " } } } } } } catch (e) {} } });"
		+ " var th = new java.lang.Thread(r); th.setDaemon(true); th.start(); })(); '';";
	rdOut = eval("script", rdJS);
}

//Two lines, rewritten in place: the percentage, and what is being done
function GdProgress(pgDone, pgTotal, pgInfo) {
	pgPct = 100;
	if (pgTotal > 0) pgPct = floor(100 * pgDone / pgTotal);
	print("\\Clear");
	print("Smart settings, round " + d2s(GdRound + 1, 0) + ": " + d2s(pgPct, 0) + "%");
	//Why this round is rendering again, when it is (GdWideKeepsRound), or on another image (GdLoneSkip)
	if (GdWideWhy != "") print(GdWideWhy);
	print(pgInfo);
	/* The Log is placed once a round, by RaiseMainWindow, when GdLogStart's
	 * close makes this line open a fresh one - not on every update.
	 * One placement holds through later prints and closes [rulebook].
	 */
	if (GdLogFresh) {
		GdLogFresh = false;
		RaiseMainWindow();
		pgOut = eval("script", "var f = WindowManager.getFrame('Log'); if (f != null) f.toFront(); '';");
	}
}

/* A rendering stretch starts with the Log closed, so the first progress line
 * makes a fresh one and raises it, and ends by closing it.
 */
function GdLogStart() {
	CloseLogWindow();
	GdLogFresh = true;
}

function GdLogEnd() {
	CloseLogWindow();
	GdLogFresh = false;
}

/* ---- session journal: see SESSION JOURNAL in the block head ----
 *
 * Every string here is assigned before it is passed on: a string-returning user
 * call may not lead an expression or a return, or be an argument to some
 * dotted built-ins, which differ one by one [rulebook, The parser]. Numbers are written
 * through d2s with nine decimals, never bare: a bare number keeps four
 * significant figures [rulebook], which would move a resumed setting off the one
 * rendered before the crash, and GdKey and GdPruned compare settings exactly.
 */
function GdJournalPath() {
	jpName = GuidedJournalFile();
	jpPath = getDirectory("temp") + jpName;
	return jpPath;
}

function GdJournalDelete() {
	jdPath = GdJournalPath();
	//Assigned: File.delete echoes its result to the Log otherwise [rulebook]
	if (File.exists(jdPath)) jdOk = File.delete(jdPath);
}

//One key=value line onto the journal being built. Routines call these too.
function GdJPut(jtKey, jtValue) {
	GdJText = GdJText + jtKey + "=" + jtValue + "\n";
}

function GdJPutNum(jtKey, jtValue, jtDigits) {
	jtS = d2s(jtValue, jtDigits);
	GdJText = GdJText + jtKey + "=" + jtS + "\n";
}

function GdJPutNums(jtKey, jtArr) {
	jtS = "";
	for (jtI = 0; jtI < jtArr.length; jtI++) {
		jtV = jtArr[jtI];
		if (jtI > 0) jtS = jtS + ",";
		jtS = jtS + d2s(jtV, 9);
	}
	GdJText = GdJText + jtKey + "=" + jtS + "\n";
}

/* The jaN numbers stored under jaKey. Zero is read without the split, which
 * cannot return an empty array; a list of the wrong length, or a value that
 * will not parse, sets GdJBad and the load is abandoned.
 */
function GdJArray(jaLines, jaKey, jaN) {
	jaOut = newArray(jaN);
	if (jaN == 0) return jaOut;
	jaText = GetStoredParameter(jaLines, jaKey);
	jaParts = split(jaText, ",");
	if (jaParts.length != jaN) {
		GdJBad = true;
		return jaOut;
	}
	for (jaI = 0; jaI < jaN; jaI++) {
		jaPart = jaParts[jaI];
		jaOut[jaI] = parseFloat(jaPart);
		if (isNaN(jaOut[jaI])) GdJBad = true;
	}
	return jaOut;
}

/* The journal: the search's whole state, the round screen's outlines with
 * jsScreen, and the routine's settings (GuidedJournalOut). jsImage false writes
 * no image, for a hand-on to another one. Not written: the survivor masks,
 * which GdJournalRebuild redraws through GuidedRender rather than restoring
 * pixels, and the definitions GuidedDefine sets, which it sets again.
 *
 * "End=1" goes last, so a crash part way through the write leaves a file
 * GdJournalCheck refuses.
 */
function GdJournalSave(jsScreen, jsImage) {
	GdJText = "";
	GdJPut("SmartSettingsJournal", "1");
	jsPrint = GuidedPrint();
	GdJPut("Fingerprint", jsPrint);
	jsKey = "";
	if (jsImage) jsKey = GuidedImageKey();
	GdJPut("Image", jsKey);
	GdJPutNum("Round", GdRound, 0);
	GdJPutNum("N", GdN, 0);
	GdJPutNum("BrightSteps", GdBrightSteps, 0);
	GdJPutNum("AutoWide", GdAutoWide, 0);
	GdJPutNum("JustNarrowed", GdJustNarrowed, 0);
	GdJPutNum("NewImage", GdNewImage, 0);
	GdJPutNum("Size", GdSize, 9);
	GdJPutNum("Side", GdSide, 0);
	GdJPutNums("C", GdC);
	GdJPutNums("R", GdR);
	GdJPutNums("Q", GdQ);
	GdJPutNums("Lo", GdLo);
	GdJPutNums("Hi", GdHi);
	GdJPutNum("Records", GdTO.length, 0);
	GdJPutNums("TV", GdTV);
	GdJPutNums("TO", GdTO);
	//The bounds (the bench's, the area marks', the count marks'), holds and the ways the last mark asked
	GdJPutNum("Bounds", GdBT.length, 0);
	GdJPutNums("BV", GdBV);
	GdJPutNums("BT", GdBT);
	GdJPutNums("BR", GdBR);
	GdJPutNums("BK", GdBK);
	GdJPutNums("Hold", GdHoldK);
	GdJPutNums("SideRow", GdSideRow);
	//The cell engine's rules: what the search learned on its image
	if (GdPainted) GdJPutNum("OutlineAt", GdOutlineAt, 0);
	if (GdObjRun > 0) {
		GdJPutNum("ObjPick", GdObjPick, 0);
		GdJPutNum("ObjRun", GdObjRunN, 0);
		GdJPutNum("ObjWant", GdObjWant, 0);
	}
	if (GdCovBand > 0) {
		GdJPutNum("CovRef", GdCovRef, 0);
		GdJPutNum("CovFromCur", GdCovFromCur, 0);
	}
	//The outlines passed over, keys joined by ";", which no key contains
	if (GdPassOn) {
		jsPass = "";
		for (jsI = 0; jsI < GdPassKeys.length; jsI++) {
			if (jsI > 0) jsPass = jsPass + ";";
			jsPass = jsPass + GdPassKeys[jsI];
		}
		GdJPut("Passed", jsPass);
	}
	jsShown = 0;
	if (jsScreen) jsShown = GdVCur.length;
	GdJPutNum("Shown", jsShown, 0);
	if (jsShown > 0) {
		GdJPutNums("VV", GdVV);
		GdJPutNums("VLo", GdVLo);
		GdJPutNums("VHi", GdVHi);
		GdJPutNums("VCur", GdVCur);
	}
	GuidedJournalOut();
	GdJText = GdJText + "End=1";
	jsPath = GdJournalPath();
	File.saveString(GdJText, jsPath);
}

/* True when there is a complete journal whose fingerprint matches GuidedPrint
 * now. Leaves GdResumeImage, GdResumeRound and GdJLines for the routine.
 */
function GdJournalCheck() {
	GdResumeImage = "";
	GdResumeRound = 0;
	GdJLines = newArray(0);
	jcPath = GdJournalPath();
	if (!File.exists(jcPath)) return false;
	jcLines = split(File.openAsString(jcPath), "\n");
	jcEnd = GetStoredParameter(jcLines, "End");
	if (jcEnd != "1") return false;
	jcPrint = GetStoredParameter(jcLines, "Fingerprint");
	jcNow = GuidedPrint();
	if (jcPrint != jcNow) return false;
	jcV = GetStoredParameter(jcLines, "Round");
	jcRound = parseInt(jcV);
	if (isNaN(jcRound)) return false;
	GdResumeRound = jcRound;
	GdResumeImage = GetStoredParameter(jcLines, "Image");
	GdJLines = jcLines;
	return true;
}

/* The search's state from the journal, in place of GdSetUp: the routine's
 * settings first, then GuidedDefine for the definitions and the region, then
 * the state over them. False when the journal will not do - gone, changed,
 * unreadable, or written for another number of settings - and GuidedRun then
 * starts fresh.
 *
 * The round screen comes back only on the image it was drawn on
 * (GuidedImageKey). Elsewhere the round renders again from the journalled
 * state; the records it added are true of any image, as a hand-on already
 * assumes.
 */
function GdJournalLoad() {
	jlOk = GdJournalCheck();
	if (!jlOk) return false;
	jlLines = GdJLines;
	jlOk = GuidedJournalIn(jlLines);
	if (!jlOk) return false;
	GdFailMsg = "";
	GdLoading = true;
	jlOk = GuidedDefine();
	GdLoading = false;
	if (!jlOk) return false;
	jlV = GetStoredParameter(jlLines, "N");
	jlN = parseInt(jlV);
	if (jlN != GdN) return false;
	GdJBad = false;
	GdRound = GdResumeRound;
	/* Presses. An older journal holds a ladder name under
	 * "Bright", which is not read: the view opens at press 0.
	 */
	jlV = GetStoredParameter(jlLines, "BrightSteps");
	jlI = parseInt(jlV);
	if (!isNaN(jlI)) GdBrightSteps = jlI;
	jlV = GetStoredParameter(jlLines, "AutoWide");
	GdAutoWide = parseInt(jlV);
	if (isNaN(GdAutoWide)) GdAutoWide = 0;
	jlV = GetStoredParameter(jlLines, "JustNarrowed");
	GdJustNarrowed = false;
	if (jlV == "1") GdJustNarrowed = true;
	jlV = GetStoredParameter(jlLines, "NewImage");
	GdNewImage = false;
	if (jlV == "1") GdNewImage = true;
	jlV = GetStoredParameter(jlLines, "Size");
	jlSize = parseFloat(jlV);
	if (!isNaN(jlSize)) GdSize = jlSize;
	jlV = GetStoredParameter(jlLines, "Side");
	GdSide = parseInt(jlV);
	if (isNaN(GdSide)) GdSide = 0;
	GdC = GdJArray(jlLines, "C", GdN);
	GdR = GdJArray(jlLines, "R", GdN);
	GdQ = GdJArray(jlLines, "Q", GdN);
	GdLo = GdJArray(jlLines, "Lo", GdN);
	GdHi = GdJArray(jlLines, "Hi", GdN);
	jlV = GetStoredParameter(jlLines, "Records");
	jlRec = parseInt(jlV);
	if (isNaN(jlRec)) jlRec = -1;
	if (jlRec < 0) return false;
	GdTV = GdJArray(jlLines, "TV", jlRec * GdN);
	GdTO = GdJArray(jlLines, "TO", jlRec);
	//No line, no bounds: a routine without the bench never makes one
	jlV = GetStoredParameter(jlLines, "Bounds");
	jlBd = parseInt(jlV);
	if (isNaN(jlBd)) jlBd = 0;
	if (jlBd < 0) return false;
	GdBV = GdJArray(jlLines, "BV", jlBd * GdN);
	GdBT = GdJArray(jlLines, "BT", jlBd);
	GdBR = GdJArray(jlLines, "BR", jlBd);
	GdBK = GdJArray(jlLines, "BK", jlBd);
	GdHoldK = newArray(-1, -1);
	GdSideRow = newArray(0, 0);
	jlV = GetStoredParameter(jlLines, "Hold");
	if (jlV != "") GdHoldK = GdJArray(jlLines, "Hold", 2);
	jlV = GetStoredParameter(jlLines, "SideRow");
	if (jlV != "") GdSideRow = GdJArray(jlLines, "SideRow", 2);
	/* THE CELL ENGINE'S RULES. The outline colour, kept for the run. What was
	 * learned on an image comes back only on that image; elsewhere the
	 * benchmark's records and the bounds, made there, go. GdCovFromCur comes
	 * back whatever opens: Refine new image wrote it, for the image after.
	 */
	if (GdPainted) {
		jlV = GetStoredParameter(jlLines, "OutlineAt");
		jlI = parseInt(jlV);
		if (!isNaN(jlI)) {
			if (jlI >= 0) {
				if (jlI < GD_OUTLINE_NAMES.length) GdOutlineAt = jlI;
			}
		}
	}
	GdObjPick = -1;
	GdObjRunN = 0;
	GdObjWant = -1;
	GdPassKeys = newArray(0);
	GdCovRef = 0;
	GdCovFromCur = false;
	jlV = GetStoredParameter(jlLines, "CovFromCur");
	if (jlV == "1") GdCovFromCur = true;
	jlHere = false;
	if (GdResumeImage != "") {
		jlKey = GuidedImageKey();
		if (jlKey == GdResumeImage) jlHere = true;
	}
	if (jlHere) {
		jlV = GetStoredParameter(jlLines, "ObjPick");
		jlI = parseInt(jlV);
		if (!isNaN(jlI)) GdObjPick = jlI;
		jlV = GetStoredParameter(jlLines, "ObjRun");
		jlI = parseInt(jlV);
		if (!isNaN(jlI)) GdObjRunN = jlI;
		jlV = GetStoredParameter(jlLines, "ObjWant");
		jlI = parseInt(jlV);
		if (!isNaN(jlI)) GdObjWant = jlI;
		jlV = GetStoredParameter(jlLines, "Passed");
		if (jlV != "") GdPassKeys = split(jlV, ";");
		jlV = GetStoredParameter(jlLines, "CovRef");
		jlI = parseInt(jlV);
		if (!isNaN(jlI)) GdCovRef = jlI;
	} else {
		if (GdCovBand > 0) GdCovForget();
		if (GdAreaMarks) GdForgetBounds(0);
		if (GdCountMarks) {
			GdForgetBounds(0);
			GdSide = 0;
		}
	}
	GdCur = newArray(GdN);
	GdPtLo = newArray(GdN);
	GdPtHi = newArray(GdN);
	GdClearSurvivors();
	GdResumeShow = false;
	jlV = GetStoredParameter(jlLines, "Shown");
	jlShown = parseInt(jlV);
	if (isNaN(jlShown)) jlShown = 0;
	jlSame = false;
	if (jlShown > 0) {
		if (GdResumeImage != "") {
			jlKey = GuidedImageKey();
			if (jlKey == GdResumeImage) jlSame = true;
		}
	}
	if (jlSame) {
		GdVV = GdJArray(jlLines, "VV", jlShown * GdN);
		GdVLo = GdJArray(jlLines, "VLo", jlShown * GdN);
		GdVHi = GdJArray(jlLines, "VHi", jlShown * GdN);
		GdVCur = GdJArray(jlLines, "VCur", jlShown);
		GdVN = newArray(jlShown);
		GdVC = newArray(jlShown);
		GdVPct = newArray(jlShown);
		GdVObj = newArray(jlShown);
		GdResumeShow = true;
	}
	if (GdJBad) {
		GdClearSurvivors();
		GdResumeShow = false;
		return false;
	}
	//The centre and the size in force in the routine, as after a pick
	GuidedApply();
	jlMoved = GuidedEdited();
	return true;
}

/* The resumed round screen's outlines, redrawn through GuidedRender and kept
 * under the names GdKeepIfNew gives them. Count and coverage are measured again
 * rather than read from the file. The order is the screen's, so GdThin and
 * GdOrder are not run again.
 */
function GdJournalRebuild() {
	GdLogStart();
	rbN = GdVCur.length;
	for (rbI = 0; rbI < rbN; rbI++) {
		rbInfo = "Redrawing outline " + d2s(rbI + 1, 0) + " of " + d2s(rbN, 0);
		GdProgress(rbI, rbN, rbInfo);
		for (rbJ = 0; rbJ < GdN; rbJ++) {
			GdCur[rbJ] = GdVV[rbI * GdN + rbJ];
			GdPtLo[rbJ] = -1;
			GdPtHi[rbJ] = -1;
		}
		GdOutPct = 0;
		GdOutPx = 0;
		GdOutN = -1;
		GuidedRender();
		if (!isOpen("GdMask")) exit("Smart settings made no mask. This is a bug in FluoroMAP, not in your settings.");
		if (GdCountHook) {
			if (GdOutN < 0) GdOutN = GuidedObjects();
		}
		GdVC[rbI] = GdOutPx;
		GdVPct[rbI] = GdOutPct;
		GdVObj[rbI] = GdOutN;
		rbName = "GdM" + d2s(rbI, 0);
		if (isOpen(rbName)) close(rbName);
		selectImage("GdMask");
		rename(rbName);
		GdVN[rbI] = rbName;
	}
	GdProgress(rbN, rbN, "Rendering done");
	GdLogEnd();
	//The bench's second image, which the routine's journal names
	if (GdBench) GdBenchOther();
}

/* The brightness presses, Setup's (ShBrightCount, ShBrightLo, ShBrightTop),
 * read off GdViewLo, GdViewHi, GdViewAutoLo and GdViewAutoHi: press 0 is the
 * picture's own range; when ImageJ's own Auto has a lower floor, press 1 is
 * Auto exactly; every press after narrows the top on that floor to
 * GD_BRIGHTSTEP of the one before, for GD_BRIGHTNARROW presses.
 */
function GdBrightCount() {
	bcN = GD_BRIGHTNARROW + 1;
	if (GdViewAutoLo < GdViewLo) bcN = bcN + 1;
	return bcN;
}

function GdBrightLo(bSteps) {
	blLo = GdViewLo;
	if (bSteps > 0) {
		if (GdViewAutoLo < GdViewLo) blLo = GdViewAutoLo;
	}
	return blLo;
}

/* A range that would collapse renders the frame one flat value, so it keeps
 * the full top instead: a guard, not a step.
 */
function GdBrightTop(bSteps) {
	btLo = GdBrightLo(bSteps);
	btJ = bSteps;
	btHi = GdViewHi;
	if (GdViewAutoLo < GdViewLo) {
		btJ = bSteps - 1;
		btHi = GdViewAutoHi;
	}
	btTop = btLo + (btHi - btLo) * pow(GD_BRIGHTSTEP, btJ);
	if (bSteps == 0) btTop = GdViewHi;
	//A press of Decrease brightness (GdBrightDarker) widens the top on press 0's floor
	if (bSteps < 0) btTop = GdViewLo + (GdViewHi - GdViewLo) * pow(GD_BRIGHTSTEP, bSteps);
	if (btTop <= btLo) btTop = btHi;
	return btTop;
}

/* Every press's display range and the press shown now, as window spec
 * properties: "lo: [...], hi: [...], bright: N". The script computes no range:
 * one stretch, here. With GdBrightDarker, the darker presses come first and
 * "zero: Z" says where press 0 is in the lists.
 */
function GdBrightSpec() {
	bsLo = "[";
	bsHi = "[";
	bsN = GdBrightCount();
	for (bsK = 0 - GdBrightDarker; bsK < bsN; bsK++) {
		if (bsK > 0 - GdBrightDarker) {
			bsLo = bsLo + ", ";
			bsHi = bsHi + ", ";
		}
		bsLo = bsLo + d2s(GdBrightLo(bsK), 9);
		bsHi = bsHi + d2s(GdBrightTop(bsK), 9);
	}
	bsOut = "lo: " + bsLo + "], hi: " + bsHi + "]";
	if (GdBrightDarker > 0) bsOut = bsOut + ", zero: " + d2s(GdBrightDarker, 0);
	bsOut = bsOut + ", bright: " + d2s(GdBrightSteps, 0);
	return bsOut;
}

/* A routine's own preview at GdBrightSteps, the presses the round screen makes,
 * so a press on either screen carries to the other, as on Setup's. The routine
 * says what press 0 is (msLo, msHi: its picture's own stretch, measured, never
 * read off a window that may carry the last press); Auto is measured here on a
 * hidden copy of the plane shown, so the window does not flicker. msChannel
 * above 0 is made current first, on a multichannel picture. Leaves msTitle
 * current at the press, and batch mode as found.
 */
function GdMeasureStyle(msTitle, msChannel, msLo, msHi) {
	msBatch = is("Batch Mode");
	setBatchMode(true);
	selectImage(msTitle);
	if (msChannel > 0) Stack.setChannel(msChannel);
	run("Select None");
	run("Duplicate...", "title=[GdBrightness auto]");
	run("Select None");
	resetMinAndMax();
	autoBrightnessContrastFor(1);
	getMinAndMax(msALo, msAHi);
	close("GdBrightness auto");
	GdViewLo = msLo;
	GdViewHi = msHi;
	GdViewAutoLo = msALo;
	GdViewAutoHi = msAHi;
	msN = GdBrightCount();
	if (GdBrightSteps > msN - 1) GdBrightSteps = msN - 1;
	if (GdBrightSteps < 0) GdBrightSteps = 0;
	//Batch mode as found BEFORE the range is put on, so a window on screen repaints
	//(whether a range change does so with batch mode on is untested)
	if (!msBatch) setBatchMode(false);
	selectImage(msTitle);
	if (msChannel > 0) Stack.setChannel(msChannel);
	msBLo = GdBrightLo(GdBrightSteps);
	msBTop = GdBrightTop(GdBrightSteps);
	setMinAndMax(msBLo, msBTop);
}

/* Where every window here goes: PlaceOperatorDialog's slot, flush left under
 * the toolbar, for its reasons.
 */
function GdWindowY() {
	wyY = screenHeight * 0.12;
	if (MainWindowH > 0) wyY = MainWindowH + 8;
	return wyY;
}

//A string as a quoted JavaScript literal: backslash, quote and newline escaped
function GdJsQuote(s) {
	jqOut = "";
	for (jqI = 0; jqI < lengthOf(s); jqI++) {
		jqC = substring(s, jqI, jqI + 1);
		if (jqC == "\\") jqC = "\\\\";
		if (jqC == "'") jqC = "\\'";
		if (jqC == "\n") jqC = "\\n";
		jqOut = jqOut + jqC;
	}
	return "'" + jqOut + "'";
}

function GdJsStrings(a) {
	jsOut = "[";
	for (jsI = 0; jsI < a.length; jsI++) {
		if (jsI > 0) jsOut = jsOut + ", ";
		jsOut = jsOut + GdJsQuote(a[jsI]);
	}
	return jsOut + "]";
}

/* Reads the windows' script from the root the main menu passes, once per run,
 * with no fallback path: a window missing from an installation is a fault to
 * report, not one to paper over. The thresholding windows first: the
 * measurement windows build on their buttons, sections and wait. Every window
 * of every carrier goes through GdWindowsCall, Image processing's own included.
 */
function GdWindowsLoad() {
	if (GdWindowsSource != "") return;
	wlRoot = getArgument();
	if (wlRoot == "") exit("Start this from the FluoroMAP main menu.\n \n"
		+ ""
		+ "It cannot find its windows when it is started any other way.");
	wlRoot = replace(wlRoot, "\\\\", "/");
	if (!endsWith(wlRoot, "/")) wlRoot = wlRoot + "/";
	wlSetup = wlRoot + GD_WINDOWS_SETUP;
	wlOwn = wlRoot + GD_WINDOWS_OWN;
	if (!File.exists(wlSetup)) exit("A window script is missing:\n" + wlSetup + "\n \n"
		+ "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
	if (!File.exists(wlOwn)) exit("A window script is missing:\n" + wlOwn + "\n \n"
		+ "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
	GdWindowsSource = File.openAsString(wlSetup) + "\n" + File.openAsString(wlOwn);
	wlAnswer = GdWindowsCall("'' + typeof SmartRound + typeof MeasurePreview + typeof MeasureSetup + typeof BenchRound + typeof BenchMany + typeof FieldRound + typeof FieldSizes;");
	wlWant = "objectobjectobjectobjectobjectobjectobject";
	if (wlAnswer != wlWant) exit("The windows could not be loaded:\n" + wlSetup + "\n" + wlOwn + "\n \n"
		+ "Details for a bug report: [" + wlAnswer + "] instead of " + wlWant + ".");
}

//One call into the windows: the files' text with the call appended
function GdWindowsCall(wcCall) {
	if (GdWindowsSource == "") GdWindowsLoad();
	wcCode = GdWindowsSource + "\n" + wcCall;
	wcOut = eval("script", wcCode);
	return wcOut;
}
/* ---- the debug walk through the thresholding steps ----
 *
 * Setup's (StepPause, StepShow, StepPlacePane, StepKeepClear in 1 Setup
 * automated.ijm, and StepWindow in Thresholding windows.js), here so a
 * routine's manual preview can offer it: its "Debug: Walk through thresholding
 * steps" button renders once more and stops after every step that is switched
 * on, the step's picture beside the channel, in gray, in a window of fixed size
 * naming the step just done and the next. Previous step pages back through
 * kept copies, Next step goes forward and, on the newest, lets the chain run
 * on; Skip to the outline, or closing the window, stops the steps for that
 * render. Display only.
 *
 * THE ROUTINE OWNS THE CHAIN, as everywhere in this block. It puts a
 * GdStepPause(name, window) after each step of its own render, in the chain
 * itself and never in a helper the Smart settings copies share, and arms them
 * for one preview render only:
 *     GdStepNames = newArray(0); GdStepsNow = true;
 *     ... the render ...
 *     GdStepClear(); GdStepsNow = false;
 * GdStepClear must come before anything that shows hidden images ("exit and
 * display", or leaving batch mode): it closes the kept copies. Two functions of
 * the routine's own, called only while a walk is armed:
 *   GuidedStepList()     the steps this render will take, in run order, each
 *                        under the test its stage makes, so "Next" names a step
 *                        that runs. Returns an array of names.
 *   GuidedStepLabel(n)   what step n does, a verb and the value it ran with,
 *                        in the preview's own units ("Blur (sigma 1.00 px)")
 * And GdStepSrc and GdStepSrcSlice, the image and slice (0 for none) the gray
 * channel copy beside the steps is made from, set before the render.
 *
 * Each picture is a copy shown with setBatchMode("show"), which displays the
 * current image alone and stays in batch mode, so nothing the chain holds
 * hidden comes on screen. The renders run in batch mode for exactly that
 * reason; GdStepPause enters it for a routine that does not.
 */
function GdStepPause(spName, spWin) {
	if (!GdStepsNow) return;
	if (GdStepNames.length == 0) GdStepNames = GuidedStepList();
	spI = -1;
	for (spK = 0; spK < GdStepNames.length; spK++) {
		if (GdStepNames[spK] == spName) spI = spK;
	}
	if (spI < 0) return;
	spBack = getImageID();
	spBatch = is("Batch Mode");
	setBatchMode(true);
	/* KEPT, HIDDEN, for Previous step: the chain only runs forward. One word in
	 * the title - the parser takes only the first word of a value with a space.
	 */
	selectImage(spWin);
	run("Select None");
	run("Duplicate...", "title=GdStepKeep" + d2s(spI, 0));
	spView = spI;
	spGo = true;
	while (spGo) {
		spAnswer = GdStepShow(spView);
		/* The chain's image current again at once: a close by title reselects
		 * the image that was current before it, by ID, and the step picture just
		 * closed must never be that image [rulebook]
		 */
		selectImage(spBack);
		if (spAnswer == GD_STEP_PREVIOUS) {
			if (spView > 0) spView = spView - 1;
		} else if (spAnswer == GD_STEP_NEXT) {
			if (spView < spI) spView = spView + 1;
			else spGo = false;
		} else {
			GdStepsNow = false;
			spGo = false;
		}
	}
	//Nothing left to go back to after the last step, or after a skip
	if (!GdStepsNow) GdStepClear();
	if (spI == GdStepNames.length - 1) GdStepClear();
	selectImage(spBack);
	run("Select None");
	if (!spBatch) setBatchMode(false);
}

/* One step on screen: the kept picture of step svI beside the channel's gray
 * copy, put up once a render and left in place, and the step window (Setup's
 * StepWindow), one size for every step so its buttons do not move. Returns the
 * button's label; "" for a closed window, which GdStepPause reads as a skip.
 */
function GdStepShow(svI) {
	svNext = "Show the finished outline";
	if (svI + 1 < GdStepNames.length) {
		svNextName = GdStepNames[svI + 1];
		svNext = GuidedStepLabel(svNextName);
	}
	svName = GdStepNames[svI];
	svLast = GuidedStepLabel(svName);
	svTitle = "Step " + d2s(svI + 1, 0) + " of " + d2s(GdStepNames.length, 0) + " - " + svName;
	//Beside the toolbar, as on Setup's
	svX = screenWidth * 0.50;
	if (MainWindowW > 0) svX = MainWindowW + 20;
	if (svX > screenWidth * 0.70) svX = screenWidth * 0.70;
	svY = round(screenHeight * 0.02);
	svFirst = "false";
	if (svI == 0) svFirst = "true";
	svSpec = "{title: " + GdJsQuote(svTitle)
		+ ", last: " + GdJsQuote("Last step: " + svLast)
		+ ", next: " + GdJsQuote("Next step: " + svNext)
		+ ", first: " + svFirst
		+ ", labels: {previous: " + GdJsQuote(GD_STEP_PREVIOUS) + ", next: " + GdJsQuote(GD_STEP_NEXT)
		+ ", skip: " + GdJsQuote(GD_STEP_SKIP) + "}"
		+ ", x: " + d2s(svX, 0) + ", y: " + d2s(svY, 0)
		+ ", scripted: " + GdJsQuote(GdStepScripted) + "}";
	svTop = GdStepTop();
	/* THE CHANNEL IS A GRAY COPY, PUT UP ONCE A RENDER, as on Setup's: made and
	 * placed on the first step shown and left alone after, so it does not flash
	 * between steps. Stretched as the preview stretches a channel.
	 */
	if (!isOpen(GD_STEP_CHANNEL)) {
		if (isOpen(GdStepSrc)) {
			selectImage(GdStepSrc);
			run("Select None");
			if (GdStepSrcSlice > 0) Stack.setChannel(GdStepSrcSlice);
			run("Duplicate...", "title=GdStepChannel");
			rename(GD_STEP_CHANNEL);
			run("Grays");
			run("Remove Overlay");
			resetMinAndMax();
			autoBrightnessContrast();
			setBatchMode("show");
			GdStepPlacePane(GD_STEP_CHANNEL, 0, svTop);
		}
	}
	selectImage("GdStepKeep" + d2s(svI, 0));
	run("Select None");
	run("Duplicate...", "title=GdStepView");
	rename(svTitle);
	run("Grays");
	run("Remove Overlay");
	resetMinAndMax();
	//A 0/255 mask is shown as it is; an intensity image gets the preview's stretch
	if (!is("binary")) autoBrightnessContrast();
	setBatchMode("show");
	GdStepPlacePane(svTitle, 1, svTop);
	setTool("hand");
	svOut = GdWindowsCall("'' + StepWindow.show(" + svSpec + ");");
	GdStepDrop(svTitle);
	svLines = split(svOut, "\n");
	svButton = GetStoredParameter(svLines, "button");
	return svButton;
}

/* Setup's PreviewTop: 12 px under the step window at 2% of the screen height,
 * 200 px tall, or under the toolbar wherever that reaches lower.
 */
function GdStepTop() {
	stTop = round(screenHeight * 0.02) + 200 + 12;
	if (MainWindowH > 0) {
		if (MainWindowH + 8 > stTop) stTop = MainWindowH + 8;
	}
	return stTop;
}

/* One pane of the step view, Setup's StepPlacePane: pane 0 the channel at the
 * left, 1 the step at the right, 48% of the width each, from spTop down.
 */
function GdStepPlacePane(ppTitle, ppPane, ppTop) {
	ppW = screenWidth * 0.48;
	ppH = screenHeight * 0.97 - ppTop;
	ppX = screenWidth - (2 * ppW) - 12 + ppPane * ppW;
	selectImage(ppTitle);
	setLocation(ppX, ppTop, ppW, ppH);
}

/* A picture the walk put on screen, closed so batch mode forgets it. One shown
 * with setBatchMode("show") leaves batch mode's image list, but selecting it
 * still enters it in batch mode's record of activations, and closing it then
 * removes it from that record only if it is on the list: so it stayed there,
 * and once every hidden image had closed, ImageJ fell back to it and the next
 * close() by title or pattern stopped on "Image -n not found"
 * (Interpreter.removeBatchModeImage and activateImage, 1.54p
 * bytecode) [rulebook, close(title) reselects]. "hide" puts it back on the list
 * first, so close() takes it off both. A bare close(), on it selected: by title
 * it would reselect the image current before it.
 */
function GdStepDrop(sdTitle) {
	selectImage(sdTitle);
	setBatchMode("hide");
	close();
}

/* The kept step pictures and the channel's copy, and the image current on
 * entry current again after, when it is still open.
 */
function GdStepClear() {
	kcBack = 0;
	if (nImages > 0) kcBack = getImageID();
	for (kcI = 0; kcI < GdStepNames.length; kcI++) {
		kcName = "GdStepKeep" + d2s(kcI, 0);
		if (isOpen(kcName)) {
			selectImage(kcName);
			close();
		}
	}
	if (isOpen(GD_STEP_CHANNEL)) GdStepDrop(GD_STEP_CHANNEL);
	if (kcBack != 0) {
		if (isOpen(kcBack)) selectImage(kcBack);
	}
}
//~~~~ end of the Smart settings block ~~~~

/////////////////////////// Smart settings: the cell search ////////////////////
/* THE CELL SEARCH, ON THE SMART SETTINGS BLOCK. Reached from the thresholding method window
 * (ChooseThresholdMethod) or from the preview's Smart settings button. The
 * operator judges outlines and nothing else; the search decides which settings
 * to render, drops the ones that fail a check it can make itself, and moves
 * around whatever the operator picks. The block above runs it (GuidedRun and
 * every Gd* function); what is the cell thresholding's own is here, as the
 * block's hooks (Guided*) and the Cs* functions they call. The block's options
 * carry the cell thresholding's own rules (the block head, THE CELL ENGINE'S RULES).
 * CsSearch says which rules it turns on.
 *
 * WHAT IT VARIES. Detail size, Local intensity, Pixel bridging and Minimum
 * bridging brightness - the four that decide whether an outline is right. Every
 * candidate and journal list holds them in that order, then Seed strength and
 * Hole fill brightness (GdN, six), which only round 1's presets vary: a later
 * round keeps the pick's (GdFixed), and the preview is where they are set by
 * hand. Size cutoff is picked from panels of discs at the start
 * (GdPickSizePanels). It, Global intensity and Smoothing are not searched but
 * are editable on the round screen, applying from the next round
 * (GuidedPaintedRead): none changes what the threshold finds, but each decides
 * whether the outline on screen is the one the operator wants. Fill holes is
 * not a setting: its cap is fixed at CELL_FILL_UM2, which
 * fills the interior any Detail size leaves, and the background cut, Hole fill
 * brightness, keeps the gaps empty (FillHolesUpTo).
 *
 * SET UP ONCE A SESSION (GdSetUp, then GuidedDefine): the size cutoff, then one
 * stage 1 render for the calibration. Detail size spans 2 to 64 um, bridging
 * 0.25 to CS_BRIDGEHI (4 um). Local intensity and the brightness floor have no
 * range until the round-1 pick sets one.
 *
 * ROUND 1 IS THE CURRENT SETTINGS AND THE PRESETS (GuidedRoundOne), not a
 * grid around one set of values: CS_PRESETS, each a setting tuned by hand on
 * one image set, as typed. They come in three modes:
 *   local   a Detail size of a few microns, each pixel against its surroundings
 *   global  a Detail size of one image width, Local intensity 1
 *   global  a Detail size of ten image widths, Local intensity 1
 * The two global ones are not one mode: the local mean's blur is 0.15 of the
 * Detail size, so at one image width it still follows the light across the
 * field and at ten it is one number, the field's mean. Kept in image widths,
 * since a width in microns is global on one microscope and not on another.
 * A preset is not converted to the image's brightness: one that does not suit
 * the camera draws nothing, and is not shown, or a bad outline, and is not
 * picked. Tested: with a set's own preset left out, the best of the others
 * came within Dice 0.92 of the set's own mask on eight of the nine sets, and 0.75 on the
 * very dim HyPer7.
 *
 * THE ROUND-1 PICK SETS THE RANGES later rounds step within (GdTakePick, from
 * the ranges each render proposes in GdPtLo and GdPtHi, CsProposeRanges). Local
 * intensity: the pick's own value over CS_LIRANGE to CS_LIRANGE times it. The
 * brightness floor: the floors removing 10% and 90% of the pick's closing
 * additions (CsAdditionsBand), or no range when the closing added nothing. Each
 * step starts at half the coarse spacing in log terms, Local intensity's at
 * most CS_LICOARSE (GdRCap).
 *
 * A GLOBAL PICK KEEPS ITS DETAIL SIZE (CsGlobalSteps): a step on it would walk
 * the search back towards a local threshold the operator did not choose. Its
 * Local intensity steps by the square root of the coarse spacing, x2, since at
 * a global Detail it moves the outline so little.
 *
 * A LATER ROUND (GuidedBuildRound) builds up to 21 candidates: the current
 * settings first, a fine (square root) and a coarse step each way on each of the
 * four settings it varies, and the triple - wider bridging, a higher floor and a
 * lower Local intensity together, and the reverse - at the fine and at the
 * coarse step. A step under GD_MINSTEP is left out. The floor's off stays
 * reachable: a step down below its range lands on it (CsStepBy). Candidates
 * that share early stages render them once (CsStageGroups).
 *
 * HOW THE PICK STEERS IT. Marking a neighbour Refine makes it the centre and
 * keeps the steps. Marking the current settings' panel Refine is "none of
 * these": every step doubles in log terms (GdNoneDoubles), and the outlines
 * passed over are not shown again on this field (GdPassOn). Refine upwards and
 * Refine downwards make the panel the centre and record a bound on the
 * outlined area (GdAreaMarks), so the rounds after it show only outlines on the
 * side asked for. The search also widens itself, under the same round number
 * (GdWideKeepsRound), when fewer than GD_MINSHOW outlines survive a later
 * round, when only the current settings survive (not on the first round on a
 * new field), and when every step has fallen under GD_MINSTEP.
 *
 * THE ROUND SCREEN is the survivors as panels, one painted window (FieldRound
 * in Thresholding windows.js): the field's signal alone, then an outline per
 * panel, at most GD_MAXSHOW, chosen by thinning (the current settings, an
 * outline per object count, then spread over coverage; GdThinCounts) and
 * ordered with the current settings first, then least to most of the image
 * outlined (GdOrderArea). The panel marked is the pick: Refine current image,
 * Refine new image (the pick carried to the next field), or Accept outlines,
 * which ends the search; View many images shows it on other fields
 * (CsViewMany), any of which can become the field searched. Brightness is
 * display only, measured from the pixels rather than read off a window
 * (MeasureViewDefault). Every pick is written to the config at once
 * (GuidedApply).
 *
 * WHAT IS NEVER SHOWN.
 *   empty   no foreground at all after the size gate
 *   repeats  two settings with the same pixel-level identity (GuidedKey) are
 *            one render; two outlines with the same object count that differ
 *            only in thin strips are one choice (GdSameStrips)
 *   far off  an outline more than GdCovBand times bigger or smaller than the
 *            benchmark, the last pick's outline on this field
 *   passed   an outline already passed over on this field
 *   counts   any other object count, once the operator has picked one
 *            GdObjRun times running on this field
 *   bounded  an outline no larger than one marked Refine upwards on this
 *            field, or no smaller than one marked Refine downwards
 * The current settings are exempt from the last four.
 *
 * PRUNING, AND WHY IT IS SAFE [TESTED, on one field]. At a fixed
 * Detail size, coverage before the size gate and the final pixel count only
 * fall as Local intensity rises, and only rise as Pixel
 * bridging rises. The brightness floor only falls with a higher floor, by
 * construction - it removes closing additions below a cut that rises with it -
 * and sweeps with the floor on held the same order [the floor itself
 * not swept]. So a render far bigger than the benchmark rules out every looser
 * combination, and an empty or far smaller one every stricter
 * one, without rendering them (GdPruned; GdDir says which way each setting
 * goes, and Detail size, which is not monotone, is a partition: records only
 * prune at the same Detail size). No break in that order was found in 11
 * sweeps and 24 pairs looser in all three at once. A wrong prune would hide a
 * candidate; it cannot show a wrong outline.
 *
 * THE RECORD OUTLIVES THE IMAGE. A setting that empties one field is not safe
 * for the experiment because the operator is now looking at another, so moving
 * to the next image keeps the empty records. The
 * exceptions: a round in which nothing survives says more about the image than
 * the settings, so that round's records are discarded; the benchmark's records
 * go whenever it moves or the field changes; and a change to Smoothing or
 * Minimum object size clears every record.
 *
 * THE SESSION IS JOURNALLED (the block's GdJournalSave) to CsJournalFile() in
 * ImageJ's temp folder, so a crash costs at most the round being rendered:
 * ChooseThresholdMethod offers it back, and ThresholdFieldLoop opens its field
 * first. Its fingerprint (GuidedPrint) is the experiment, the channel, the
 * calibration and every Cell* value, so a journal is offered only while the
 * config still says what it said when the journal was written.
 */
//The field on screen, its path. Set by ThresholdFieldLoop for every image it opens.
var CsImagePath = "";
/* Every field ThresholdFieldLoop can open, in its random order: what View many
 * images draws its fields from (CsViewMany), CS_MANY_N at a time from CsManyAt.
 * A field chosen there opens next, out of turn: CsNextPath.
 */
var CsFieldPaths = newArray(0);
var CsManyAt = 0;
var CsNextPath = "";
/* The fields of CsFieldPaths that open, less those found not to
 * (ThresholdFieldLoop): SmartSettings hands rounds of one panel on through
 * every other one, at most GD_LONE_MAX (GdLoneSkip, GdLoneBudget)
 */
var CsFieldsOpen = 0;
//The field's width in microns, what makes a Detail size global (CsIsGlobal)
var CsFieldUm = 0;
//The point being rendered: its closing's additions, and the floors removing a share of them
var CsPtAdd = 0;
var CsPtClosed = 0;
var CsPtF10 = 1;
var CsPtF90 = 1;
var CsPtCum = newArray(0);
//The haze gate's reference range, from the preprocessed channel, which no
//setting changes - so round 1 reads it once (CsRangeHaze)
var CsHzKnown = false;
var CsHzMin = 0;
var CsHzTop = 1;
//The field's pixel width, the unit GuidedKey counts Detail and bridging in
var CsRoundPw = 1;
/* Pixel bridging's ceiling, um. With the seeded gate there is no flood below
 * it: none was found under 4 um above Local intensity 0, on 14 fields.
 */
var CS_BRIDGEHI = 4;
/* ROUND 1'S PRESETS, CS_PRESETN values each: Detail size in um, or 0 and the
 * next value, its image widths; Local intensity; Pixel bridging (um); Minimum
 * bridging brightness; Seed strength; Hole fill brightness. The settings
 * were tuned by hand on nine image sets, as typed. Two sets
 * gave the same one-width row. Global intensity, Smoothing and Size cutoff are
 * not in them: the first stayed at its default on every set and the second on
 * eight of nine (5 px on the HT22 CellTracker), and the last is the operator's.
 */
var CS_PRESETN = 7;
var CS_PRESETS = newArray(
	10, 0, 0.1, 4, 0.2, 0.75, 0.1,		//local: macrophages, CD11b, 20x (BBBC020)
	5, 0, 0.2, 4, 0.05, 0.75, 0.2,		//local: HT22, CellTracker Green, 40x
	4, 0, 0.025, 2, 0.1, 0.99, 0.1,		//local: HT22, HyPer7, 40x, very dim
	10, 0, 10, 2.5, 0.1, 0.75, 0.1,		//local: MDA-MB-468, CellMask, 60x spinning disk, very bright
	0, 1, 1, 1, 0.1, 0.75, 0.1,			//one width: MCF7, NF-kB, 10x (BBBC014), and U2OS, Galectin-3, 20x
	0, 1, 1, 4, 0.1, 0.75, 0.12,		//one width: HeLa, phalloidin, 10x
	0, 10, 1, 1, 0.1, 0.75, 0.1,		//ten widths: U2OS, FKHR-EGFP, 20x (BBBC013)
	0, 10, 1, 2, 0.1, 0.75, 0.1);		//ten widths: keratinocytes, ERK-KTR (idr0064)
//A Detail size of at least this many image widths is a global threshold (CsIsGlobal)
var CS_GLOBALWIDTHS = 0.9;
//Local intensity's range after the round-1 pick, over and times the pick's own value
var CS_LIRANGE = 8;
//Local intensity's coarse step after a local round-1 pick, at most; its fine
//step is the square root, x1.18 (GdRCap; CsGlobalSteps has a global pick's)
var CS_LICOARSE = 1.4;
var CS_HISTBINS = 2000;
/* Decrease brightness: presses below press 0, on every screen here and on the
 * preview, about 7x at the last (GdBrightDarker).
 */
var CS_BRIGHTDARKER = 6;
//The size steps of the size panels and the round's dropdown, in um2; 300 is
//the new-experiment default
var CS_SIZES = newArray(10, 20, 50, 100, 200, 300, 500, 1000, 2000);
/* View many images' buttons besides Accept outlines (CsViewMany), and how many
 * fields it shows at once
 */
var CS_MANY_REFINE = "Refine selected image";
var CS_MANY_OTHERS = "Ten other images";
//On every View many images here, the segmentation preview's too: back to the window it was opened from
var CS_MANY_CLOSE = "Close window";
var CS_MANY_N = 10;
var CsManyIdx = newArray(0);
var CsManyLo = newArray(0);
var CsManyHi = newArray(0);
var CsManyPx = newArray(0);
var CsManyObj = newArray(0);
var CsManyDisc = newArray(0);
var CsManyN = 0;
//The list positions CsManyChoose scanned for them, the searched field's included
var CsManySpan = 0;
/* A harness answers View many images instead of an operator, one answer a
 * showing, in order; past the list's end the window is built. The round and
 * size windows' lists are the block's (GdPaintedScripted, GdSizesScripted).
 */
var FieldManyScripted = newArray(0);
var FieldManyScriptedAt = 0;
/* The preview's harness answer: set to the text the window's show would
 * return, and the window is not built.
 */
var PreviewScripted = "";
/* The thresholding channel and method window's harness answer, as the
 * preview's, and the method it chose (TH_SMART, TH_MANUAL or TH_RESUME; ""
 * until asked) for ChooseThresholdMethod - see ThresholdChannelWindow.
 */
var ChannelScripted = "";
var ThresholdMethodPick = "";
/* The preview's own display range, kept while its brightness is on it, so the
 * next pass can put it back before anything renders or Smart settings builds a
 * view from it - see PreviewStyle. Display only: the chain resets the range
 * before every conversion it makes.
 */
var CellViewLo = 0;
var CellViewHi = 1;
var CellViewSet = false;

/* The cell search, as the block runs it: every option of THE CELL ENGINE'S
 * RULES on, and the size steps. Called before anything reads the search's state - the method
 * window's journal check included - and again for every fresh start, since it
 * puts every option and every piece of state back first (GdNewSearch). The
 * brightness press and the outline colour are the run's and stay.
 */
function CsSearch() {
	GdSearch = "cells";
	GdNewSearch();
	GdKeyHook = true;
	GdRoundHooks = true;
	GdCountHook = true;
	GdSameStrips = true;
	GdObjRun = 2;
	GdCovBand = 1.5;
	GdPassOn = true;
	GdAreaMarks = true;
	GdNoneDoubles = true;
	GdRCap = newArray(0, CS_LICOARSE, 0, 0, 0, 0);
	GdWideKeepsRound = true;
	GdWidenTol = true;
	GdThinCounts = true;
	GdOrderArea = true;
	GdNothingNew = false;
	GdNothingText = "No setting tried gave an outline with objects on this image.";
	GdNothingNext = VIS_NEXTIMAGE;
	GdPainted = true;
	GdSourceTitle = "CellRaw";
	GdBrightDarker = CS_BRIGHTDARKER;
	GdSizeSteps = Array.copy(CS_SIZES);
	GdSize = CellSizeUm2;
	GdSizeTitle = "Smallest object area";
	GdRoundTitle = "Thresholding smart settings";
	//A round of one panel is no choice: on to the next image (GdLoneMax is SmartSettings')
	GdLoneSkip = true;
}

/* Entry, called from the top of a preview pass while GdActive is set. Returns
 * finished (GdActive false, the Cell* globals at the pick) or handing on to the
 * next image (Checkpoint set, GdActive still set).
 */
function SmartSettings() {
	CellNav = NAV_REMAIN;
	/* THE SOURCE WINDOW IS HIDDEN FOR THE WHOLE OF SMART SETTINGS, and this
	 * function owns that. Nothing here asks the operator to look at it: they
	 * watch the progress bar, then the size panels, then each round's panels,
	 * every one painted from the hidden images by the script (FieldRound), so
	 * no ImageJ image comes on screen until the preview takes over.
	 *
	 * ⚠ EVERY WAY OUT OF THIS FUNCTION MUST HAND IT ON OR CLOSE IT. A
	 * batch-hidden image lives in the interpreter's own table, and the close("*")
	 * that CellVisualizerLoop runs on the way to the next field strands it. An
	 * abort on the FOLLOWING field was first put down to that, but no
	 * route from a stranded image to an "exit and display" abort exists in 1.54p,
	 * and it was most likely a close() reselecting a closed image [rulebook tests].
	 * Handing on to the next field closes it; finishing leaves it
	 * hidden and current for the preview pass that runs next, whose own exit
	 * reveals it outlined (CsShowSource: revealing it here made it
	 * flash on Accept outlines).
	 */
	CsHideSource();
	CsFieldPixel();
	//Rounds of one panel handed on through every other field that opens (GdLoneSkip), set here, after any CsSearch
	GdLoneMax = GdLoneBudget(CsFieldsOpen);
	GuidedRun();
	/* HANDING ON TO THE NEXT FIELD, the source is closed hidden. Revealing it put
	 * the old field on screen for the moment before ThresholdFieldLoop's
	 * close("*") took it away (images escaping batch mode).
	 * Selected and closed with close(), not close(title): close(title)
	 * reselects whatever was current before it, by ID, and that can be an image
	 * already closed [rulebook].
	 */
	if (GdHandOn) {
		Checkpoint = true;
		CsImagePath = "";
		if (isOpen("CellRaw")) {
			selectImage("CellRaw");
			close();
		}
		return;
	}
	//Finished, with or without a pick: the preview renders the centre
	if (!GdActive) CellVis = VIS_RERENDER;
	CsShowSource();
}

/* The field's pixel, which the size panels count their discs in, by
 * PxAreaOf's rule: 1 by 1 when either side is not above 0. Each render puts
 * its own in force after (GuidedRender).
 */
function CsFieldPixel() {
	selectImage("CellRaw");
	getPixelSize(fpUnit, fpPw, fpPh);
	GdPxW = fpPw;
	GdPxH = fpPh;
	if (fpPw <= 0) {
		GdPxW = 1;
		GdPxH = 1;
	}
	if (fpPh <= 0) {
		GdPxW = 1;
		GdPxH = 1;
	}
}

/* ---- the block's hooks (the block head: THE BLOCK HAS NO CHAIN OF ITS OWN) ---- */

/* The six settings, their ranges and the centre. Run once a session, after the
 * size panels: stage 1 at the current settings reads the calibration. An
 * uncalibrated image cannot set a micron range whatever it measures, so it is
 * refused there. On a resume (GdLoading) the journal holds the ranges, and
 * nothing is measured.
 */
function GuidedDefine() {
	//The nucleus step (search 4) has its own: the nucleus step's section
	if (GdSearch == NUC_SEARCH) {
		gdfOk = NfDefine();
		return gdfOk;
	}
	GdN = 6;
	GdName = newArray("Detail size", "Local intensity", "Pixel bridging", "Minimum bridging brightness", "Seed strength", "Hole fill brightness");
	/* The floor's 0 is off, below its range. Detail size is a partition (not
	 * monotone), and so are the last two: a record rules out only candidates at
	 * its own values of them. Fixed: only a preset sets them, no round steps them.
	 */
	GdOff = newArray(0, 0, 0, 1, 0, 0);
	GdDir = newArray(0, 1, -1, 1, 0, 0);
	GdDigits = newArray(2, 4, 2, 3, 3, 3);
	GdFixed = newArray(0, 0, 0, 0, 1, 1);
	GdLevels = newArray(3, 3, 3, 3, 1, 1);
	GdGridRefine = 0;
	GdEdN = 0;
	GdC = newArray(CellBlockUm, CellOffset, CellCloseUm, CellHazeFrac, CellSeedLevel, CellFillLevel);
	CsRoundField();
	if (GdLoading) return true;
	GdLogStart();
	GdProgress(0, 1, "Measuring the image");
	RenderDifference();
	if (!RenderCal) {
		close("CellArea");
		if (isOpen("CellPrep")) close("CellPrep");
		/* The progress Log goes before the dialog: a pass
		 * that is over leaves no readout beside the next dialog.
		 */
		GdLogEnd();
		GdFailMsg = "This image has no pixel size, so Smart settings cannot set its ranges in microns.";
		return false;
	}
	close("CellArea");
	if (isOpen("CellPrep")) close("CellPrep");
	/* Detail size in microns, so the range carries across microscopes. The one
	 * axis with no cheap edge to measure, so it keeps an assumed range, 2 to 64
	 * um, for a local pick (a global one keeps its own). The top is about one
	 * cell across for large flat cells: on BBBC020's macrophages, about 48 um
	 * across, the local threshold found their interiors only at 48 to 64 um, and
	 * at 16 um or less only their rims. The bottom: 1.41 um was the
	 * weakest Detail on 13 of 14 fields.
	 * Bridging spans 0.25 um to CS_BRIDGEHI. Local intensity and the brightness
	 * floor have no range until round 1 measures one: a range of one until the
	 * round-1 pick.
	 */
	GdLo = newArray(2, 1, 0.25, 1, 0, 0);
	GdHi = newArray(64, 1, CS_BRIDGEHI, 1, 1, 1);
	return true;
}

/* The field's pixel width, which GuidedKey counts Detail and bridging in, and
 * its width in microns, which the global presets are made from.
 */
function CsRoundField() {
	selectImage("CellRaw");
	getPixelSize(rfUnit, rfPw, rfPh);
	if (rfPw <= 0) rfPw = 1;
	CsRoundPw = rfPw;
	CsFieldUm = getWidth() * rfPw;
}

//Whether a Detail size is a global threshold on this field: about an image width, or more
function CsIsGlobal(igDetail) {
	if (CsFieldUm <= 0) return false;
	if (igDetail >= CS_GLOBALWIDTHS * CsFieldUm) return true;
	return false;
}

/* After every pick, and a resume: a global centre's Detail size stays where it
 * is, and its Local intensity steps by at least the square root of the coarse
 * spacing, which GdRCap keeps a local pick's under. Safe to run again: this
 * search never narrows a step (GdNoneDoubles).
 */
function CsGlobalSteps() {
	gsGlobal = CsIsGlobal(GdC[0]);
	if (!gsGlobal) return;
	GdQ[0] = 1;
	GdR[0] = 1;
	gsStep = sqrt(GdQ[1]);
	if (GdR[1] < gsStep) GdR[1] = gsStep;
}

/* Round 1: the current settings first, so a preset that repeats them is the one
 * dropped, then the presets (CS_PRESETS). The same stage masters as a later
 * round's, so presets at one Detail size share its render.
 */
function GuidedRoundOne() {
	if (GdSearch == NUC_SEARCH) {
		NfRoundOne();
		return;
	}
	CsRoundField();
	CsHzKnown = false;
	CsAddOne(GdC[0], GdC[1], GdC[2], GdC[3], GdC[4], GdC[5]);
	r1N = floor(CS_PRESETS.length / CS_PRESETN);
	for (r1I = 0; r1I < r1N; r1I++) {
		r1At = r1I * CS_PRESETN;
		r1Detail = CS_PRESETS[r1At];
		//A global preset is kept in image widths. Tidy, since a pick is written to the config as it stands
		if (r1Detail <= 0) r1Detail = round(CS_PRESETS[r1At + 1] * CsFieldUm * 100) / 100;
		//Assigned first: an expression is not passed into a user function where it stands [rulebook]
		r1L = CS_PRESETS[r1At + 2];
		r1P = CS_PRESETS[r1At + 3];
		r1H = CS_PRESETS[r1At + 4];
		r1S = CS_PRESETS[r1At + 5];
		r1F = CS_PRESETS[r1At + 6];
		CsAddOne(r1Detail, r1L, r1P, r1H, r1S, r1F);
	}
	CsStageGroups(CsRoundPw);
}

//One candidate onto GdKV as it stands
function CsAddOne(aoB, aoL, aoP, aoH, aoS, aoF) {
	aoV = newArray(aoB, aoL, aoP, aoH, aoS, aoF);
	GdKV = Array.concat(GdKV, aoV);
	GdKN = GdKN + 1;
}

/* Fills GdKV with a later round's candidates. Candidate 0 is always the centre,
 * so it renders first and every neighbour that repeats it is dropped as a
 * repeat rather than the other way round. The centre is not clamped: the
 * operator's own settings may sit outside the range, and they are what
 * "current" means. Then the stage groups the candidates share (CsStageGroups).
 */
function GuidedBuildRound() {
	CsRoundField();
	CsAddLater(GdC[0], GdC[1], GdC[2], GdC[3], false);
	/* FINE AND COARSE STEPS. Each setting steps both ways
	 * by its step, GdR, and by the square root of it, half the step in log
	 * terms: a close look and a far one in the same round. A fine step under
	 * GD_MINSTEP is skipped.
	 */
	brV = newArray(GdN);
	brFine = newArray(GdN);
	for (brI = 0; brI < GdN; brI++) brFine[brI] = sqrt(GdR[brI]);
	for (brI = 0; brI < GdN; brI++) {
		if (GdR[brI] < GD_MINSTEP) continue;
		for (brG = 0; brG < 2; brG++) {
			brRatio = GdR[brI];
			if (brG == 0) brRatio = brFine[brI];
			if (brRatio < GD_MINSTEP) continue;
			for (brS = 0; brS < 2; brS++) {
				for (brJ = 0; brJ < GdN; brJ++) brV[brJ] = GdC[brJ];
				brUp = false;
				if (brS == 0) brUp = true;
				brV[brI] = CsStepBy(brI, GdC[brI], brUp, brRatio);
				CsAddLater(brV[0], brV[1], brV[2], brV[3], true);
			}
		}
	}
	/* THE TRIPLE (from tuning by hand): Pixel bridging,
	 * Minimum bridging brightness and Local intensity move TOGETHER - wider
	 * bridging with a higher floor and a LOWER Local intensity, or all three the
	 * other way. The floor gates what the wider closing adds, so the dim edges
	 * the lower threshold finds are joined without the joins reaching across to
	 * other cells. A fine and a coarse step each way, each setting by its own
	 * fine or coarse step, and each moving only if its own step is live. On
	 * Snap-42350-1 every single step looser from the tuned settings joined two
	 * cells, while one step of the triple kept all three apart.
	 */
	for (brG = 0; brG < 2; brG++) {
		for (brS = 0; brS < 2; brS++) {
			brUp = false;
			if (brS == 0) brUp = true;
			//Local intensity runs the other way. Assigned first: an expression is
			//not passed where it stands [rulebook]
			brDown = true;
			if (brUp) brDown = false;
			brL = GdC[1];
			brP = GdC[2];
			brH = GdC[3];
			brRl = GdR[1];
			brRp = GdR[2];
			brRh = GdR[3];
			if (brG == 0) {
				brRl = brFine[1];
				brRp = brFine[2];
				brRh = brFine[3];
			}
			if (GdR[1] >= GD_MINSTEP) brL = CsStepBy(1, brL, brDown, brRl);
			if (GdR[2] >= GD_MINSTEP) brP = CsStepBy(2, brP, brUp, brRp);
			if (GdR[3] >= GD_MINSTEP) brH = CsStepBy(3, brH, brUp, brRh);
			CsAddLater(GdC[0], brL, brP, brH, true);
		}
	}
	CsStageGroups(CsRoundPw);
}

/* A later round's candidate onto GdKV. ONLY A SETTING THAT MOVED is clamped and
 * tidied: one that did not keeps the centre's value exactly, so
 * the neighbours share the centre's early stages (CsStageGroups compares
 * exactly) and none is pulled onto a range the centre sits outside. Tidy
 * numbers, since the pick is written to the config as it stands.
 */
function CsAddLater(acB, acL, acP, acH, acClamp) {
	if (acClamp) {
		if (acB != GdC[0]) {
			acB = CsClamp(acB, 0);
			acB = round(acB * 100) / 100;
		}
		if (acL != GdC[1]) {
			acL = CsClamp(acL, 1);
			acL = round(acL * 10000) / 10000;
		}
		if (acP != GdC[2]) {
			acP = CsClamp(acP, 2);
			acP = round(acP * 100) / 100;
		}
		if (acH != GdC[3]) {
			acH = CsClamp(acH, 3);
			acH = round(acH * 1000) / 1000;
		}
	}
	//Seed strength and Hole fill brightness are the centre's: only a preset moves them
	CsAddOne(acB, acL, acP, acH, GdC[4], GdC[5]);
}

/* Into [lo, hi]. The brightness floor's off is outside its range and is kept as
 * it is. A range never fences out the side the centre is on: when
 * the operator's own value sits outside the range, a step further out on that
 * side is left where it lands.
 */
function CsClamp(cvV, cvI) {
	if (cvI == 3) {
		if (cvV <= 0) return 0;
	}
	cvLo = GdLo[cvI];
	cvHi = GdHi[cvI];
	if (GdC[cvI] < cvLo) cvLo = 0;
	if (GdC[cvI] > cvHi) cvHi = 1e30;
	if (cvV < cvLo) cvV = cvLo;
	if (cvV > cvHi) cvV = cvHi;
	return cvV;
}

/* One step of ratio sbR up or down from sbV on setting sbI. Multiplicative,
 * except that the brightness floor steps up from off to the bottom of its
 * range, and a step down below that range lands on off.
 */
function CsStepBy(sbI, sbV, sbUp, sbR) {
	if (sbI == 3) {
		if (sbUp) {
			if (sbV <= 0) return GdLo[3];
			return sbV * sbR;
		}
		if (sbV <= 0) return 0;
		sbDown = sbV / sbR;
		if (sbDown < GdLo[3]) return 0;
		return sbDown;
	}
	if (sbUp) return sbV * sbR;
	return sbV / sbR;
}

/* A setting's identity in pixels, as RenderCellMask will see it: the block width
 * is continuous with a floor of 3, the closing radius is rounded. Two settings
 * with one key are one render. The field's pixel width is CsRoundField's.
 */
function GuidedKey() {
	kyBlock = GdCur[0] / CsRoundPw;
	if (kyBlock < 3) kyBlock = 3;
	kyOut = "" + d2s(kyBlock, 3) + "|" + d2s(GdCur[1], 5) + "|" + d2s(round(GdCur[2] / CsRoundPw), 0) + "|" + d2s(GdCur[3], 3);
	kyOut = kyOut + "|" + d2s(GdCur[4], 5) + "|" + d2s(GdCur[5], 3);
	return kyOut;
}

/* The candidate in GdCur as "GdMask", with its coverage and final area. A
 * round's candidate renders its finish from the stage masters its group shares
 * (CsStageMasters), and in round 1 proposes the ranges a pick of it would set
 * (CsProposeRanges). Any other render (a resumed screen's outlines) is the
 * whole chain, RenderCellMask. Each stage reads the Cell* globals exactly as
 * the stages it replaces read them, and nothing else is set. The pixel the
 * strips are measured in is the render's (GdPxW, GdPxH).
 */
function GuidedRender() {
	if (GdSearch == NUC_SEARCH) {
		NfRender();
		return;
	}
	if (GdCandAt < 0) {
		CsRenderWhole();
	} else {
		CsStageMasters(GdCandAt);
		CsStageRelease(GdCandAt);
		if (GdRound == 0) CsProposeRanges();
		CsFinish();
	}
	GdPxW = RenderPw;
	GdPxH = RenderPh;
}

/* The ranges a round-1 pick of the candidate in GdCur sets (GdPtLo, GdPtHi):
 * Local intensity's around its own value, and the floors removing 10% and 90%
 * of its closing's additions, when the closing added something a floor can act
 * on. Reads the masters CsX, CsXB and CsPrep, and changes none.
 */
function CsProposeRanges() {
	GdPtLo[1] = GdCur[1] / CS_LIRANGE;
	GdPtHi[1] = GdCur[1] * CS_LIRANGE;
	if (!CsHzKnown) CsRangeHaze();
	CsHzKnown = true;
	CsAdditionsBand();
	prLive = false;
	if (CsPtF10 > 0) {
		if (CsPtF90 > CsPtF10) {
			if (CsPtF90 < 1) prLive = true;
		}
	}
	if (prLive) {
		GdPtLo[3] = CsPtF10;
		GdPtHi[3] = CsPtF90;
	}
}

/* GdCur's finish from the masters CsX, CsXB and CsPrep, as "GdMask".
 * CellHazeGate closes its two inputs on every path, which is why they are copied
 * in each time.
 */
function CsFinish() {
	CsCopy("CsX", "CellArea");
	CsCopy("CsXB", "CellBase");
	CsCopy("CsPrep", "CellPrep");
	CellHazeFrac = GdCur[3];
	CellFillLevel = GdCur[5];
	selectImage("CellArea");
	RenderFinish();
	selectImage("CellArea");
	run("Select None");
	getRawStatistics(fjPx, fjMean);
	GdOutPx = round(fjPx * fjMean / 255);
	GdOutPct = RenderPct;
	selectImage("CellArea");
	rename("GdMask");
}

//The whole chain at GdCur, as "GdMask", then the centre back in force
function CsRenderWhole() {
	CellBlockUm = GdCur[0];
	CellOffset = GdCur[1];
	CellCloseUm = GdCur[2];
	CellHazeFrac = GdCur[3];
	CellSeedLevel = GdCur[4];
	CellFillLevel = GdCur[5];
	RenderCellMask();
	selectImage("CellArea");
	run("Select None");
	getRawStatistics(rwPx, rwMean);
	GdOutPx = round(rwPx * rwMean / 255);
	GdOutPct = RenderPct;
	selectImage("CellArea");
	rename("GdMask");
	CsApplyCentre();
}

/* After every round's renders: its masters closed, every one of them hidden
 * (the next "exit and display" would reveal them), and the centre back in force.
 */
function GuidedRoundDone() {
	CsStageCloseAll();
	CsApplyCentre();
}

/* The objects in "GdMask": its connected components, 8-connected as every gate
 * in the chain is. SizeGate keeping every size counts what Analyze Particles
 * counts and removes nothing. Leaves "GdMask" current and unchanged.
 */
function GuidedObjects() {
	obN = CsObjectsOf("GdMask");
	return obN;
}

function CsObjectsOf(obTitle) {
	selectImage(obTitle);
	run("Select None");
	obN = SizeGate("0", "Infinity", 8);
	selectImage(obTitle);
	run("Select None");
	return obN;
}

//The centre into the Cell* globals, then into the config: every pick is saved at once
function GuidedApply() {
	if (GdSearch == NUC_SEARCH) {
		NfApply();
		return;
	}
	CsGlobalSteps();
	CsApplyCentre();
	WriteThresholdSettings();
}

function CsApplyCentre() {
	CellBlockUm = GdC[0];
	CellOffset = GdC[1];
	CellCloseUm = GdC[2];
	CellHazeFrac = GdC[3];
	CellSeedLevel = GdC[4];
	CellFillLevel = GdC[5];
}

//The size the panels or the round chose, into CellSizeUm2 and the config
function GuidedEdited() {
	geMoved = false;
	//The nucleus step's size is the smallest nucleus
	if (GdSearch == NUC_SEARCH) {
		geMoved = NfEdited();
		return geMoved;
	}
	if (GdSize != CellSizeUm2) {
		CellSizeUm2 = GdSize;
		geMoved = true;
	}
	WriteThresholdSettings();
	return geMoved;
}

//Every image the search renders with, should one be left; never "CellRaw"
function GuidedRelease() {
	if (GdSearch == NUC_SEARCH) {
		SpCacheClear();
		return;
	}
	rlNames = newArray("CsPrep", "CsX", "CsXB", "CsAdd", "CsAddVal");
	for (rlI = 0; rlI < rlNames.length; rlI++) {
		rlName = rlNames[rlI];
		if (isOpen(rlName)) close(rlName);
	}
	CsStageCloseAll();
}

//The painted screens have no base picture
function GuidedBase() {
	exit("Smart settings asked for a picture this screen does not have. This is a bug in FluoroMAP, not in your settings.");
}

//The block's debug walk is not armed here: the preview has its own (StepPause)
function GuidedStepList() {
	StepList();
	return StepNames;
}

function GuidedStepLabel(glName) {
	glOut = StepLabel(glName);
	return glOut;
}

/* Press 0 for the current image into GdViewLo and GdViewHi, and ImageJ's own
 * Auto into GdViewAutoLo and GdViewAutoHi (MeasureViewDefault).
 */
function GuidedMeasureView() {
	MeasureViewDefault();
}

/* The round window's fields that are the cell search's: the size disc at the
 * cutoff the outlines were RENDERED with (CellSize), and Global intensity and
 * Smoothing, with their hints, the preview's words.
 */
function GuidedPaintedFields() {
	if (GdSearch == NUC_SEARCH) {
		pfNf = NfPaintedFields();
		return pfNf;
	}
	pfGlobal = d2s(100 - CellGlobalPct, 2);
	pfSmooth = d2s(CellMedianPx, 0);
	pfOut = "discPx: " + d2s(CellSize, 3)
		+ ", globalPct: " + JsQuote(pfGlobal)
		+ ", hintGlobal: " + JsQuote("(% of range)   adds regions in this top share of the brightness range that the local threshold also found (0 = off)")
		+ ", smooth: " + JsQuote(pfSmooth)
		+ ", hintSmooth: " + JsQuote("(px)   median filter on the final threshold");
	//Held through the rounds: no panel differs on them, since a panel is a mask before any split
	pfEdges = SpNucButtonsOffered();
	if (pfEdges) {
		pfToggle = SpNucButtonsSpec();
		pfOut = pfOut + ", " + pfToggle;
	}
	return pfOut;
}

/* The size panels' own part (the block's GuidedSizeFields): nothing, for the
 * cell search and the nucleus step alike. Cells and nuclei are large enough to
 * judge against a disc on the whole field, so neither magnifies its size
 * panels as Mito morphology's do, and there is nothing to read back.
 */
function GuidedSizeFields() {
	return "";
}

function GuidedSizeRead(srLines) {
}

/* Global intensity, Smoothing and Minimum object size (GdSize,
 * read by the block) from the round window, bounded as the preview bounds
 * them, and nothing else touched. True when one moved: each changes the
 * outline a given setting produces, so the block then forgets every judgement
 * made about outlines. A blank field reads as NaN and is ignored rather than
 * corrected to zero. Global intensity is read by RenderThreshold, and the
 * round's masters are made afresh each round, so it too applies from the next.
 */
function GuidedPaintedRead(prLines) {
	/* The nucleus step's round has no outline settings (edits: false). But on
	 * the nucleus path the step's panels are the pass's masks, and its
	 * Nuclei at the image edge moves which nuclei they keep (NucEdgeChoice): a
	 * change is a changed outline, as Global intensity's is
	 */
	if (GdSearch == NUC_SEARCH) {
		if (!NucleusPath()) return false;
		prV = GetStoredParameter(prLines, "edge");
		prMoved = NucEdgeFrom(prV);
		return prMoved;
	}
	//Saved at once. Not a moved setting: the outlines drawn do not depend on them
	prEdges = SpNucButtonsRead(prLines);
	if (prEdges) WriteSplitSettings();
	prV = GetStoredParameter(prLines, "smooth");
	prMed = parseFloat(prV);
	prV = GetStoredParameter(prLines, "global");
	prGlobal = parseFloat(prV);
	prMoved = false;
	if (!isNaN(prGlobal)) {
		if (prGlobal < 0) prGlobal = 0;
		if (prGlobal > 100) prGlobal = 100;
		//The field showed the top share of the range, at 2 decimals
		if (prGlobal != parseFloat(d2s(100 - CellGlobalPct, 2))) {
			CellGlobalPct = 100 - prGlobal;
			prMoved = true;
		}
	}
	if (GdSize != CellSizeUm2) {
		CellSizeUm2 = GdSize;
		prMoved = true;
	}
	if (!isNaN(prMed)) {
		prMed = round(prMed);
		if (prMed < 0) prMed = 0;
		if (prMed != CellMedianPx) {
			CellMedianPx = prMed;
			prMoved = true;
		}
	}
	return prMoved;
}

/* ---- the journal's hooks (the block's SESSION JOURNAL) ---- */

/* The journal's name, in ImageJ's temp folder: crash state for one search, read
 * back by the next run, not a setting. Hand-copied into Setup,
 * whose conversion deletes the journal (CsJournalDelete there).
 */
function CsJournalFile() {
	jfName = "FluoroMAP Smart settings session.txt";
	return jfName;
}

function GuidedJournalFile() {
	gjfName = CsJournalFile();
	//One journal per search: the splitting search's, which TuneSplitting deletes, never the cell search's
	if (GdSearch == SPLIT_SEARCH) gjfName = SP_JOURNAL;
	if (GdSearch == NUC_SEARCH) gjfName = NF_JOURNAL;
	return gjfName;
}

/* What the journal must agree with to be resumed: the experiment, the channel,
 * the calibration, and every Cell* value the chain reads. Bare concatenation on
 * purpose, NOT d2s: it is exactly how WriteThresholdSettings writes the config,
 * so a value read back from the config after a crash prints the same as the
 * value it was written from.
 */
function GuidedPrint() {
	if (GdSearch == NUC_SEARCH) {
		gpS = NfPrint();
		return gpS;
	}
	gpS = CsPrint();
	return gpS;
}

//The cell search's fingerprint
function CsPrint() {
	jpS = "" + FilePath + "|" + CellMaskChannel + "|" + PixelSizeOverrideXUm + "|" + PixelSizeOverrideYUm;
	jpS = jpS + "|" + CellBlockUm + "|" + CellOffset + "|" + CellCloseUm + "|" + CellHazeFrac;
	jpS = jpS + "|" + CellMedianPx + "|" + CellSizeUm2 + "|" + CellGlobalPct;
	jpS = jpS + "|" + CellSeedLevel + "|" + CellFillLevel;
	return jpS;
}

//The field being searched, its path, so a screen comes back only on its own field
function GuidedImageKey() {
	gikKey = CsImagePath;
	return gikKey;
}

//Nothing of its own: the settings the renders read are in the config, and the fingerprint
function GuidedJournalOut() {
}

function GuidedJournalIn(jiLines) {
	return true;
}

/* ---- round 1's measurements ---- */

/* The haze gate's reference range, computed as CellHazeGate computes it: the
 * frame minimum of the preprocessed channel up to its highest value below the
 * maximum. No setting changes that channel, so this holds for the whole round.
 */
function CsRangeHaze() {
	selectImage("CsPrep");
	run("Select None");
	getRawStatistics(rhN, rhMean, rhMin, rhMax);
	CsHzMin = rhMin;
	CsHzTop = CellSubMax(rhMax, rhMin);
	if (CsHzTop <= CsHzMin) CsHzTop = rhMax;
}

/* What the closing added to the point in CsX, and the floors that remove a share
 * of it: the additions' brightness in the preprocessed channel, binned over the
 * gate's own range. A floor placed this way removes its
 * share to within half a point. The other pixels are set to NaN, which
 * statistics and histograms skip [rulebook]. Saturated additions sit above the
 * gate's range and every floor keeps them, so a share they would be needed for
 * returns a floor of 1.
 */
function CsAdditionsBand() {
	imageCalculator("Subtract create", "CsX", "CsXB");
	rename("CsAdd");
	CsPtAdd = CountOf("CsAdd");
	CsPtClosed = CountOf("CsX");
	CsPtF10 = 1;
	CsPtF90 = 1;
	CsPtCum = newArray(CS_HISTBINS);
	if (CsPtAdd == 0) {
		close("CsAdd");
		return;
	}
	selectImage("CsAdd");
	run("Select None");
	run("32-bit");
	run("Divide...", "value=255");
	changeValues(0, 0, NaN);
	imageCalculator("Multiply create 32-bit", "CsPrep", "CsAdd");
	rename("CsAddVal");
	run("Select None");
	getHistogram(abVals, abCounts, CS_HISTBINS, CsHzMin, CsHzTop);
	abCum = 0;
	for (abB = 0; abB < CS_HISTBINS; abB++) {
		abCum = abCum + abCounts[abB];
		CsPtCum[abB] = abCum;
	}
	close("CsAddVal");
	close("CsAdd");
	CsPtF10 = CsFloorAtShare(0.10);
	CsPtF90 = CsFloorAtShare(0.90);
}

//The floor, in CellHazeFrac units, that removes share fsQ of the point's additions
function CsFloorAtShare(fsQ) {
	for (fsB = 0; fsB < CS_HISTBINS; fsB++) {
		if (CsPtCum[fsB] >= fsQ * CsPtAdd) return (fsB + 1) / CS_HISTBINS;
	}
	return 1;
}

//Foreground pixels of a 0/255 mask
function CountOf(coTitle) {
	selectImage(coTitle);
	run("Select None");
	getRawStatistics(coN, coMean);
	return round(coN * coMean / 255);
}

/* A hidden copy under a new title. Duplicated to a one-word title and renamed:
 * an option-string title with a space keeps only its first word, and "CellArea"
 * has one.
 */
function CsCopy(cpFrom, cpTo) {
	if (isOpen(cpTo)) close(cpTo);
	selectImage(cpFrom);
	run("Select None");
	run("Duplicate...", "title=CsCopyTmp");
	rename(cpTo);
	run("Select None");
}

/* ---- a round's candidates share their early stages ----
 *
 * A later round is the centre and steps around it, so most candidates repeat
 * most of another's work: every candidate but the Detail steps has the
 * centre's difference image (stage 1); the bridging steps and the floor steps
 * have its threshold (stage 2); and a floor step has the same closing (stage 3)
 * as the candidate with its bridging. Round 1's presets share what they have
 * in common the same way, mostly a Detail size. So each stage runs once per distinct
 * input, is kept as a hidden master while a later candidate still needs it,
 * and every candidate's finish runs from copies (CsFinish). Same chain, same
 * candidate order, same pruning and the same verdicts as rendering each one
 * whole; the stages run in sequence give the whole render's
 * mask exactly.
 *
 * A candidate's group at each stage is the FIRST candidate whose inputs to that
 * stage equal its own, compared exactly:
 *   stage 1  Detail size
 *   stage 2  the same, Local intensity and Seed strength
 *   stage 3  the same, and the closing radius in whole pixels, as RenderClosing
 *            rounds it
 * Their masters are CsR1_<g>, CsR2_<g> and CsR3_<g>, g that first candidate.
 * The stage 2 master is also the brightness floor's base: RenderThreshold
 * copies CellBase from the mask as its last step, so the two are one image.
 * Every other input the stages read is fixed for the round.
 *
 * ⚠ EVERY MASTER IS A HIDDEN IMAGE. CsStageCloseAll closes them all at the
 * round's end (GuidedRoundDone), or the next "exit and display" reveals them.
 */
var CsG1 = newArray(0);
var CsG2 = newArray(0);
var CsG3 = newArray(0);
//The last candidate in each group, indexed by the group's first candidate
var CsGEnd1 = newArray(0);
var CsGEnd2 = newArray(0);
var CsGEnd3 = newArray(0);

//The groups of the round in GdKV, at pixel width sgPw - see the block above
function CsStageGroups(sgPw) {
	sgN = GdKN;
	CsG1 = newArray(sgN);
	CsG2 = newArray(sgN);
	CsG3 = newArray(sgN);
	CsGEnd1 = newArray(sgN);
	CsGEnd2 = newArray(sgN);
	CsGEnd3 = newArray(sgN);
	for (sgI = 0; sgI < sgN; sgI++) {
		CsG1[sgI] = sgI;
		CsG2[sgI] = sgI;
		CsG3[sgI] = sgI;
		//Downwards, so the last match written is the first candidate
		for (sgJ = sgI - 1; sgJ >= 0; sgJ--) {
			if (GdKV[sgJ * GdN] != GdKV[sgI * GdN]) continue;
			CsG1[sgI] = sgJ;
			if (GdKV[sgJ * GdN + 1] != GdKV[sgI * GdN + 1]) continue;
			if (GdKV[sgJ * GdN + 4] != GdKV[sgI * GdN + 4]) continue;
			CsG2[sgI] = sgJ;
			if (round(GdKV[sgJ * GdN + 2] / sgPw) != round(GdKV[sgI * GdN + 2] / sgPw)) continue;
			CsG3[sgI] = sgJ;
		}
	}
	//Ascending, so each group ends holding its last candidate
	for (sgI = 0; sgI < sgN; sgI++) {
		CsGEnd1[CsG1[sgI]] = sgI;
		CsGEnd2[CsG2[sgI]] = sgI;
		CsGEnd3[CsG3[sgI]] = sgI;
	}
}

/* Candidate smI's closing as CsX and its threshold as CsXB, the two masters
 * CsFinish reads, with CsPrep beside them. Each stage runs only when its group
 * has no master yet, and sets only the Cell* values that stage reads.
 */
function CsStageMasters(smI) {
	sm1 = "CsR1_" + d2s(CsG1[smI], 0);
	sm2 = "CsR2_" + d2s(CsG2[smI], 0);
	sm3 = "CsR3_" + d2s(CsG3[smI], 0);
	if (!isOpen(sm3)) {
		if (!isOpen(sm2)) {
			if (!isOpen(sm1)) {
				/* RenderKeepHaze keeps CellPrep whatever this candidate's floor is:
				 * no setting changes it, so the first one kept serves the round.
				 */
				CellBlockUm = GdKV[smI * GdN];
				RenderKeepHaze = true;
				RenderDifference();
				RenderKeepHaze = false;
				CsCopy("CellArea", sm1);
				close("CellArea");
				if (isOpen("CellPrep")) {
					if (!isOpen("CsPrep")) CsCopy("CellPrep", "CsPrep");
					close("CellPrep");
				}
			}
			//CsCopy leaves the copy current, and RenderThreshold acts on the CURRENT image
			CsCopy(sm1, "CellArea");
			CellBlockUm = GdKV[smI * GdN];
			CellOffset = GdKV[smI * GdN + 1];
			CellSeedLevel = GdKV[smI * GdN + 4];
			RenderThreshold();
			//The same image as the mask - see the block above
			if (isOpen("CellBase")) close("CellBase");
			CsCopy("CellArea", sm2);
			close("CellArea");
		}
		CsCopy(sm2, "CellArea");
		CellCloseUm = GdKV[smI * GdN + 2];
		RenderClosing();
		CsCopy("CellArea", sm3);
		close("CellArea");
	}
	CsCopy(sm3, "CsX");
	CsCopy(sm2, "CsXB");
}

//Closes every master no candidate after srI needs
function CsStageRelease(srI) {
	for (srG = 0; srG < CsG1.length; srG++) {
		srN = d2s(srG, 0);
		if (CsGEnd1[srG] <= srI) {
			if (isOpen("CsR1_" + srN)) close("CsR1_" + srN);
		}
		if (CsGEnd2[srG] <= srI) {
			if (isOpen("CsR2_" + srN)) close("CsR2_" + srN);
		}
		if (CsGEnd3[srG] <= srI) {
			if (isOpen("CsR3_" + srN)) close("CsR3_" + srN);
		}
	}
}

//Every master the round made, including those a skipped candidate left standing
function CsStageCloseAll() {
	CsStageRelease(CsG1.length);
	if (isOpen("CsX")) close("CsX");
	if (isOpen("CsXB")) close("CsXB");
	if (isOpen("CsPrep")) close("CsPrep");
}

/* ---- View many images ----
 *
 * VIEW MANY IMAGES (Puncta count's View many cells, for the
 * cell thresholding, where one can be made the field being refined). One
 * setting - the marked panel's, else the current settings - rendered on
 * CS_MANY_N other fields through RenderCellMask, the chain every outline here
 * comes from, and shown together (FieldMany). A click marks a field Refine;
 * Refine selected image hands the search on to it, as Refine new image hands
 * on to the next field in the random order, with this setting as the centre.
 * Accept outlines accepts this setting, since View many is often the last look
 * before finishing. Ten other images draws the next ten. Close window, and the
 * window's own x, go back to the round as it was, its mark on it: the x must
 * not end Image processing.
 *
 * BLIND, as the field finder is: the fields come from ThresholdFieldLoop's
 * random order over every condition (CsFieldPaths), the same ten for the
 * session until Ten other images moves on (CsManyAt), and a field is numbered,
 * never named.
 *
 * THE FIELD BEING SEARCHED IS SET ASIDE, under another name, while the others
 * render: RenderCellMask works on "CellRaw" by name. It is put back before
 * anything else runs, on every way out, with the brightness measures and the
 * centre's settings it had. Each field is opened as the pass opens it
 * (TuneFieldOpen); one the pass would skip is left out of the ten, which are
 * then fewer.
 *
 * GuidedViewMany: GD_NEXT when a field was chosen (CsNextPath names it, and the
 * block hands on as for Refine new image), GD_DONE for Accept outlines, and ""
 * for the round again: Close window, or no other field to show.
 */
function GuidedViewMany(vmPick) {
	if (GdSearch == NUC_SEARCH) {
		vmNf = NfViewMany(vmPick);
		return vmNf;
	}
	vmTotal = CsFieldPaths.length;
	vmOthers = 0;
	for (vmI = 0; vmI < vmTotal; vmI++) {
		if (CsFieldPaths[vmI] != CsImagePath) vmOthers = vmOthers + 1;
	}
	if (vmOthers == 0) {
		Dialog.createNonBlocking("View many images");
		Dialog.addMessage("This experiment has no other image to show.", 13, "black");
		PlaceOperatorDialog();
		Dialog.show();
		return "";
	}
	//The setting shown, and what the window calls it
	vmWhat = "Your current settings";
	if (GdMarkAt >= 0) vmWhat = "The outline you marked " + GD_MARK_NAMES[GdMarkKind];
	/* The round's own measures, put back afterwards: MeasureViewDefault rewrites
	 * the brightness ones, and every render sets the size disc and the pixel
	 * size from the field it renders (RenderDifference), which the round's
	 * screen and its next dedupe read.
	 */
	vmLo = GdViewLo;
	vmHi = GdViewHi;
	vmAutoLo = GdViewAutoLo;
	vmAutoHi = GdViewAutoHi;
	vmCellSize = CellSize;
	vmPw = RenderPw;
	vmPh = RenderPh;
	vmCal = RenderCal;
	//Each field opened sets where its channels sit (BuildChannelPositions)
	vmChannels = Array.copy(channelPosition);
	selectImage("CellRaw");
	rename("Cs searched field");
	vmResult = "";
	vmAsk = true;
	vmFailed = 0;
	while (vmAsk) {
		CsManyChoose(CS_MANY_N);
		GdLogStart();
		//Each rendered field takes the next slot; one that cannot be opened none
		vmGot = 0;
		for (vmK = 0; vmK < CsManyN; vmK++) {
			vmInfo = "View many images: rendering image " + d2s(vmK + 1, 0) + " of " + d2s(CsManyN, 0);
			GdProgress(vmK, CsManyN, vmInfo);
			CellBlockUm = GdVV[vmPick * GdN];
			CellOffset = GdVV[vmPick * GdN + 1];
			CellCloseUm = GdVV[vmPick * GdN + 2];
			CellHazeFrac = GdVV[vmPick * GdN + 3];
			CellSeedLevel = GdVV[vmPick * GdN + 4];
			CellFillLevel = GdVV[vmPick * GdN + 5];
			vmIdx = CsManyIdx[vmK];
			vmOk = CsManyRender(vmGot, CsFieldPaths[vmIdx]);
			if (vmOk) {
				CsManyIdx[vmGot] = vmIdx;
				vmGot = vmGot + 1;
			}
		}
		//Ten other images moves on past every field tried, opened or not
		vmTried = CsManyN;
		CsManyN = vmGot;
		GdProgress(vmK, vmK, "Rendering done");
		GdLogEnd();
		/* None of the fields tried would open as the pass opens them: said, and
		 * the next ten tried, as Ten other images would. After a whole round of
		 * the list, the round comes back, as with no other field at all.
		 */
		if (CsManyN == 0) {
			CsManyAt = CsManyAt + CsManySpan;
			vmFailed = vmFailed + vmTried;
			if (vmFailed >= vmOthers) {
				Dialog.createNonBlocking("View many images");
				Dialog.addMessage("None of the other images can be opened.", 13, "black");
				PlaceOperatorDialog();
				Dialog.show();
				vmAsk = false;
			}
			continue;
		}
		vmFailed = 0;
		vmSpec = CsManySpec(vmWhat);
		GdSpecSeen = vmSpec;
		vmOut = CsManyScripted();
		if (vmOut == "") vmOut = GdWindowsCall("'' + FieldMany.show(" + vmSpec + ");");
		if (vmOut == "CANCEL") exit;
		if (vmOut == "HEADLESS") exit("Smart settings needs a screen, and this ImageJ is running without one.");
		vmLines = split(vmOut, "\n");
		GdReadOutline(vmLines);
		vmAct = GetStoredParameter(vmLines, "button");
		vmKnown = false;
		if (vmAct == GD_DONE) {
			vmKnown = true;
			vmResult = GD_DONE;
			vmAsk = false;
		}
		if (vmAct == CS_MANY_OTHERS) {
			vmKnown = true;
			CsManyAt = CsManyAt + CsManySpan;
		}
		if (vmAct == CS_MANY_CLOSE) {
			vmKnown = true;
			vmAsk = false;
		}
		if (vmAct == CS_MANY_REFINE) {
			vmKnown = true;
			vmV = GetStoredParameter(vmLines, "field");
			vmF = parseInt(vmV);
			if (!isNaN(vmF)) {
				if (vmF >= 0) {
					if (vmF < CsManyN) {
						vmIdx = CsManyIdx[vmF];
						CsNextPath = CsFieldPaths[vmIdx];
						vmResult = GD_NEXT;
						vmAsk = false;
					}
				}
			}
		}
		if (!vmKnown) exit("View many images gave an answer FluoroMAP cannot read:\n \n" + vmOut);
		CsManyClose();
	}
	selectImage("Cs searched field");
	rename("CellRaw");
	GdViewLo = vmLo;
	GdViewHi = vmHi;
	GdViewAutoLo = vmAutoLo;
	GdViewAutoHi = vmAutoHi;
	CellSize = vmCellSize;
	RenderPw = vmPw;
	RenderPh = vmPh;
	RenderCal = vmCal;
	channelPosition = vmChannels;
	CsApplyCentre();
	return vmResult;
}

//A harness's answer for the next showing of View many images, "" to build it
function CsManyScripted() {
	msOut = "";
	if (FieldManyScriptedAt < FieldManyScripted.length) {
		msOut = FieldManyScripted[FieldManyScriptedAt];
		FieldManyScriptedAt = FieldManyScriptedAt + 1;
	}
	return msOut;
}

/* The next mcWant fields from CsManyAt in CsFieldPaths, wrapping, the field
 * being searched left out: their indices into CsManyIdx, the count into
 * CsManyN. The searches show CS_MANY_N, the segmentation preview SP_MANY_N.
 */
function CsManyChoose(mcWant) {
	mcTotal = CsFieldPaths.length;
	CsManyIdx = newArray(0);
	if (mcTotal == 0) {
		CsManyN = 0;
		return;
	}
	mcAt = CsManyAt % mcTotal;
	mcTried = 0;
	CsManySpan = 0;
	while (mcTried < mcTotal) {
		if (CsManyIdx.length >= mcWant) mcTried = mcTotal;
		if (mcTried < mcTotal) {
			mcI = (mcAt + mcTried) % mcTotal;
			if (CsFieldPaths[mcI] != CsImagePath) CsManyIdx = Array.concat(CsManyIdx, mcI);
			mcTried = mcTried + 1;
			CsManySpan = mcTried;
		}
	}
	CsManyN = CsManyIdx.length;
	CsManyLo = newArray(CsManyN);
	CsManyHi = newArray(CsManyN);
	CsManyPx = newArray(CsManyN);
	CsManyObj = newArray(CsManyN);
	CsManyDisc = newArray(CsManyN);
}

/* Field mrK of View many images: opened as the field finder opens one
 * (TuneFieldOpen), its cell marker channel by label as CellVisualizer takes it,
 * then rendered at the Cell* settings the caller set. Leaves the channel hidden
 * as "CsYB<k>" and the outline as "CsY<k>", and the field's brightness at the
 * round's press, its area, count and size disc in the CsMany* arrays. False,
 * with nothing left open, for a field the pass would skip.
 */
function CsManyRender(mrK, mrPath) {
	setBatchMode(true);
	mrSkip = TuneFieldOpen(mrPath);
	if (mrSkip != "") return false;
	rename("CsYO");
	ApplyChosenColors();
	StyleForAppraisal();
	mrSlot = ActualChannel(CellMaskChannel);
	run("Duplicate...", "duplicate channels=" + mrSlot);
	rename("CellRaw");
	selectImage("CsYO");
	close();
	selectImage("CellRaw");
	StyleForAppraisal();
	//The round's press, on this field's own stretch
	MeasureViewDefault();
	CsManyLo[mrK] = GdBrightLo(GdBrightSteps);
	CsManyHi[mrK] = GdBrightTop(GdBrightSteps);
	RenderCellMask();
	selectImage("CellArea");
	run("Select None");
	getRawStatistics(mrPx, mrMean);
	CsManyPx[mrK] = round(mrPx * mrMean / 255);
	CsManyObj[mrK] = CsObjectsOf("CellArea");
	CsManyDisc[mrK] = CellSize;
	selectImage("CellArea");
	rename("CsY" + d2s(mrK, 0));
	selectImage("CellRaw");
	rename("CsYB" + d2s(mrK, 0));
	if (isOpen("CellPrep")) {
		selectImage("CellPrep");
		close();
	}
	return true;
}

//What View many images is handed - see FieldMany's head in Thresholding windows.js
function CsManySpec(msWhat) {
	msFields = "";
	for (msK = 0; msK < CsManyN; msK++) {
		selectImage("CsYB" + d2s(msK, 0));
		msSrc = getImageID();
		selectImage("CsY" + d2s(msK, 0));
		msMask = getImageID();
		if (msK > 0) msFields = msFields + ", ";
		msFields = msFields + "{label: 'Image " + d2s(msK + 1, 0) + "', source: " + d2s(msSrc, 0)
			+ ", lo: " + d2s(CsManyLo[msK], 9) + ", hi: " + d2s(CsManyHi[msK], 9)
			+ ", mask: " + d2s(msMask, 0) + ", objects: " + d2s(CsManyObj[msK], 0)
			+ ", pixels: " + d2s(CsManyPx[msK], 0) + ", discPx: " + d2s(CsManyDisc[msK], 3) + "}";
	}
	msNote = msWhat + " on " + RecordCount(CsManyN, "other image", "other images") + ". Click one and press " + CS_MANY_REFINE
		+ " to refine on it, or accept the outlines as they are.";
	msOutlines = GdOutlineSpec();
	//The nucleus step's nuclei in colours, as on its rounds; the thresholding search's outlined
	msColours = "";
	if (GdSearch == NUC_SEARCH) msColours = ", colours: true, hideMask: " + JsQuote(SPLIT_HIDE_MASK) + ", showMask: " + JsQuote(SPLIT_SHOW_MASK);
	msPlace = GdPlaceSpec();
	msSpec = "{title: 'View many images', note: " + JsQuote(msNote)
		+ ", fields: [" + msFields + "]"
		+ ", noPick: " + JsQuote("Click an image first: it is marked Refine (green).")
		+ ", labels: {refine: " + JsQuote(CS_MANY_REFINE) + ", others: " + JsQuote(CS_MANY_OTHERS)
		+ ", done: " + JsQuote(GD_DONE) + ", mark: " + JsQuote(GD_MARK_NAMES[GD_MARK_REFINE])
		+ ", outline: 'Outline color', close: " + JsQuote(CS_MANY_CLOSE) + "}"
		+ ", " + msOutlines
		+ msColours
		+ ", " + msPlace + "}";
	return msSpec;
}

//Every image View many images rendered, closed - see GuidedViewMany
function CsManyClose() {
	for (mxK = 0; mxK < CsManyN; mxK++) {
		mxName = "CsY" + d2s(mxK, 0);
		if (isOpen(mxName)) {
			selectImage(mxName);
			close();
		}
		mxName = "CsYB" + d2s(mxK, 0);
		if (isOpen(mxName)) {
			selectImage(mxName);
			close();
		}
	}
}

/* ---- the picture's brightness and visibility ---- */

/* Press 0 for the current image into GdViewLo and GdViewHi, and ImageJ's own
 * Auto into GdViewAutoLo and GdViewAutoHi: StyleForAppraisal's stretch and the
 * walk without the knee, each measured from the pixels of a hidden copy of the
 * plane, with the brightfield flag StyleForAppraisal reads from that plane. The
 * Smart settings screens and the preview share them (GdBright*), so a press on
 * either carries to the other.
 *
 * NEVER READ OFF THE WINDOW'S DISPLAY RANGE. Brightness carries from field to
 * field, so the window a new field opens in already shows the operator's last
 * press; a press 0 read from it made Reset return to that brightness, never
 * the field's own. Measured, it is the same on every pass
 * and every field, whatever is on screen.
 *
 * The copy is closed before return, so no hidden image is left for a later
 * "exit and display" to reveal; the image is left current, its range
 * untouched, and batch mode as found.
 */
function MeasureViewDefault() {
	mdId = getImageID();
	mdBF = ChannelIsBrightfield(PlaneChannel(1));
	mdBatch = is("Batch Mode");
	setBatchMode(true);
	run("Select None");
	run("Duplicate...", "title=[Brightness default]");
	run("Select None");
	resetMinAndMax();
	autoBrightnessContrastFor(mdBF);
	getMinAndMax(mdLo, mdHi);
	GdViewLo = mdLo;
	GdViewHi = mdHi;
	resetMinAndMax();
	autoBrightnessContrastFor(1);
	getMinAndMax(mdLo, mdHi);
	GdViewAutoLo = mdLo;
	GdViewAutoHi = mdHi;
	close("Brightness default");
	selectImage(mdId);
	if (mdBatch == 0) setBatchMode(false);
}

/* The source window out of sight, and back. SmartSettings owns the pair; see the
 * note at the top of it for why every exit has to call the second one.
 *
 * "hide" alone, with no "exit and display" before it. On a window
 * on screen, the preview's, "hide" hides it and lists it with the hidden
 * images; on one already hidden, as on a field ThresholdFieldLoop has just
 * opened, it only selects it (ij 1.54p, Functions.setBatchMode).
 */
function CsHideSource() {
	if (!isOpen("CellRaw")) return;
	selectImage("CellRaw");
	setBatchMode("hide");
}

/* Smart settings is finishing back into the preview: the source is left HIDDEN
 * and current (it flashed on Accept outlines). The
 * preview's pass reveals it itself - its "exit and display", with the mask
 * closed, shows exactly this one image, outlined.
 */
function CsShowSource() {
	if (!isOpen("CellRaw")) return;
	selectImage("CellRaw");
}

/* Calibrated area of one pixel, for the current image.
 *
 * falls back to 1, not to 0. An uncalibrated image reports a pixel size of 1
 * with unit "pixels", and the preview already warns about that in red - but a
 * zero here would make the micron/pixel conversion divide by zero and hand
 * the size gate an infinite cutoff, which gates out every cell and looks
 * like a segmentation that found nothing. With 1, microns and pixels are the
 * same number and the screen degrades to raw pixel units.
 */
function PxAreaOf() {
	getPixelSize(paoUnit, paoW, paoH);
	if (paoW <= 0) return 1;
	if (paoH <= 0) return 1;
	return paoW * paoH;
}

/* The local thresholding preview's window: the calibration warning, the nine fields in
 * their three sections, and a button per way on (see the head of
 * ThresholdPreview in Thresholding windows.js). Returns its answer, button= and
 * values=, the values in the order added here - which CellVisualizerLoop reads
 * them back in, so a reorder here is a reorder there.
 *
 * Just left of the preview PlacePreviewImage placed, tops level (the script's
 * beside), never off the left of the screen; with no
 * preview window, in the left column where PlaceOperatorDialog puts a dialog.
 * Closing the window stops the macro, as Cancel on a dialog would.
 *
 * The hints are the dialog's, word for word, and the round window's Smoothing
 * hint matches its own: the same field in two places saying two different
 * things is how an operator learns to distrust both.
 */
function PreviewScreen(psCal) {
	PreviewShown = newArray(0);
	psUm2 = "(um" + fromCharCode(178) + ")";
	psWarn = newArray(0);
	if (!psCal) psWarn = Array.concat(psWarn, "This image has no pixel size, so the um fields below are read as pixels");
	/* Three sections, grouped by what a field does to the mask rather than by
	 * where it runs. Global intensity is the whole-frame threshold beside the
	 * local one; pixel bridging and minimum bridging brightness sit with the
	 * threshold because they are tuned against it; Size cutoff is in denoising
	 * because rejecting objects too small to be a cell is what it does. Every
	 * value carries the decimals its quantity needs: a whole-numbered micron
	 * distance must still show, and take, a fraction.
	 */
	psT = "{heading: 'Thresholding', rows: ["
		+ PreviewRow("Detail size", CellBlockUm, 2, "(um)", "sets size of local pixel neighborhood") + ", "
		+ PreviewRow("Local intensity", CellOffset, 3, "", "how much brighter than its surroundings a pixel must be") + ", "
		+ PreviewRow("Global intensity", 100 - CellGlobalPct, 2, "(% of range)", "adds regions in this top share of the brightness range that the local threshold also found (0 = off)") + ", "
		+ PreviewRow("Pixel bridging", CellCloseUm, 2, "(um)", "sets distance adjacent pixels will connect to each other") + ", "
		+ PreviewRow("Min bridging brightness", CellHazeFrac, 2, "", "sets how bright a pixel must be to connect adjacent pixels (0-1)")
		+ "]}";
	psD = "{heading: 'Denoising', rows: ["
		+ PreviewRow("Size cutoff", CellSizeUm2, 1, psUm2, "sets smallest allowed object area: top left white circle") + ", "
		+ PreviewRow("Seed strength", CellSeedLevel, 2, "", "removes pieces with no pixel this far above their surroundings (0 = off)")
		+ "]}";
	psP = "{heading: 'Postprocessing', rows: ["
		+ PreviewRow("Smoothing", CellMedianPx, 0, "(px)", "sets strength of median filter applied to final threshold") + ", "
		+ PreviewRow("Hole fill brightness", CellFillLevel, 2, "", "sets how bright a hole must be to fill, from background (0) to the cells (1)")
		+ "]}";
	psSections = psT + ", " + psD + ", " + psP;
	psTitle = "Local thresholding preview";
	//The nucleus path's own six fields (NucPreviewSections)
	if (NucleusPath()) {
		psSections = NucPreviewSections();
		psTitle = "Nucleus thresholding preview";
	}
	psY = screenHeight * 0.12;
	if (MainWindowH > 0) psY = MainWindowH + 8;
	//The preview, at the press PreviewStyle put it at
	selectImage("Preview");
	psId = getImageID();
	psBright = GdBrightSpec();
	psEdges = "";
	psOffered = SpNucButtonsOffered();
	if (psOffered) {
		psToggle = SpNucButtonsSpec();
		psEdges = ", " + psToggle;
	}
	psSpec = "{title: " + JsQuote(psTitle)
		+ ", warnings: " + JsStrings(psWarn)
		+ ", sections: [" + psSections + "]"
		+ psEdges
		+ ", labels: {rerender: " + JsQuote(PV_RERENDER) + ", next: " + JsQuote(PV_NEXT)
		+ ", steps: " + JsQuote(PV_STEPS) + ", exit: " + JsQuote(PV_EXIT)
		+ ", smart: " + JsQuote(PV_SMART) + ", accept: " + JsQuote(PV_ACCEPT)
		+ ", brighter: " + JsQuote(GD_BRIGHTER) + ", darker: " + JsQuote(GD_DARKER) + ", reset: " + JsQuote(GD_RESET) + "}"
		+ ", moved: " + JsQuote(PV_MOVED)
		+ ", image: " + d2s(psId, 0)
		+ ", " + psBright
		+ ", x: 0, y: " + d2s(psY, 0) + ", beside: true"
		+ ", scripted: " + JsQuote(PreviewScripted) + "}";
	psOut = GdWindowsCall("'' + ThresholdPreview.show(" + psSpec + ");");
	if (psOut == "CANCEL") exit;
	if (psOut == "HEADLESS") exit("The local thresholding preview needs a screen, and this ImageJ is running without one.");
	return psOut;
}

/* The operator's brightness on the preview (the round
 * window's Brightness buttons on this screen too), and the GdView* globals the
 * window's presses are built from (GdBrightSpec).
 *
 * One brightness for both screens, GdBrightSteps, so a press made on either
 * carries to the other: the same channel, judged the same way.
 *
 * Press 0 is the preview's own range, StyleForAppraisal's, and
 * MeasureViewDefault measures it from the pixels on every pass, so Reset
 * returns to the field's own stretch whatever brightness was carried onto it.
 * It is kept in CellViewLo and CellViewHi as well, for the loop to put the
 * window back on before Smart settings.
 */
function PreviewStyle() {
	selectImage("Preview");
	MeasureViewDefault();
	CellViewLo = GdViewLo;
	CellViewHi = GdViewHi;
	CellViewSet = true;
	pyN = GdBrightCount();
	if (GdBrightSteps > pyN - 1) GdBrightSteps = pyN - 1;
	if (GdBrightSteps < 0 - CS_BRIGHTDARKER) GdBrightSteps = 0 - CS_BRIGHTDARKER;
	pyLo = GdBrightLo(GdBrightSteps);
	pyTop = GdBrightTop(GdBrightSteps);
	setMinAndMax(pyLo, pyTop);
}

/* The nucleus path's preview fields (NucleusPath), two sections, in the order
 * CellVisualizerLoop reads them back and the record writes them
 * (NucleusRecordLines): the three Nucleus smart settings tunes - the
 * threshold, the split and the smallest nucleus, which is the size cutoff -
 * then the finder's shape (its blur, opening and trim), which no search
 * varies. The values are the SplitNuc* globals the finder reads. The outline
 * height is no row: the helper measures it on each field (NF_OUTLINE_MEASURED).
 * Last in Nuclei, Nuclei at the image edge (NucEdgeRow), a dropdown, not a
 * field.
 */
function NucPreviewSections() {
	//These six replace the cell chain's nine on screen, and so in PreviewShown
	PreviewShown = newArray(0);
	npsUm2 = "(um" + fromCharCode(178) + ")";
	npsLevel = NfContrast();
	//The edge dropdown, last in Nuclei: a line of its own in the answer, not a field
	npsEdge = NucEdgeRow();
	npsN = "{heading: 'Nuclei', rows: ["
		+ PreviewRow("Nucleus threshold", npsLevel, 2, "", "how much brighter than its surroundings a nucleus must be") + ", "
		+ PreviewRow("Nucleus split", SplitNucSplitUm, 2, "(um)", "sets how deep a waist must be to part touching nuclei (0 = off)") + ", "
		+ PreviewRow("Size cutoff", CellSizeUm2, 1, npsUm2, "sets the smallest nucleus kept, top left white circle: Opening and Trim scale with it") + ", "
		+ npsEdge
		+ "]}";
	npsS = "{heading: 'Shape', rows: ["
		+ PreviewRow("Blur", SplitNucBlurUm, 2, "(um)", "smooths the channel before the threshold (0 = off)") + ", "
		+ PreviewRow("Opening", SplitNucOpen, 2, "(x radius)", "removes bright structures narrower than a disc of this share of the smallest nucleus's radius (0 = off)") + ", "
		+ PreviewRow("Trim", SplitNucTrim, 2, "(x radius)", "cuts off dimmer lobes joined by a neck narrower than a disc of this share of the smallest nucleus's radius (0 = off)")
		+ "]}";
	npsOut = npsN + ", " + npsS;
	return npsOut;
}

/* The Nucleus thresholding preview's answer read back (CellVisualizerLoop):
 * the six fields in NucPreviewSections' order, the size cutoff the smallest
 * nucleus, so the two move together, bounded silently (NfBound): a threshold
 * or a smallest nucleus typed as 0 keeps the value it had, since 0 there means
 * not chosen. Then Nuclei at the image edge, its own line (edge=), which the
 * next render shows.
 */
function NucPreviewRead(nprLines, nprVals, nprOut) {
	if (nprVals.length != 6) exit("The nucleus thresholding preview returned the wrong number of settings:\n \n" + nprOut);
	nprLevel = NfContrast();
	nprLevel = PreviewNumber(nprVals[0], 0, nprLevel);
	if (nprLevel > 0) SplitNucContrast = nprLevel;
	SplitNucSplitUm = PreviewNumber(nprVals[1], 1, SplitNucSplitUm);
	nprMin = PreviewNumber(nprVals[2], 2, CellSizeUm2);
	if (nprMin > 0) SplitNucMinUm2 = nprMin;
	SplitNucBlurUm = PreviewNumber(nprVals[3], 3, SplitNucBlurUm);
	SplitNucOpen = PreviewNumber(nprVals[4], 4, SplitNucOpen);
	SplitNucTrim = PreviewNumber(nprVals[5], 5, SplitNucTrim);
	NfBound();
	CellSizeUm2 = NfMinUm2();
	nprV = GetStoredParameter(nprLines, "edge");
	nprMoved = NucEdgeFrom(nprV);
}

//One field of the preview window, as a JavaScript object literal. The text it
//shows is kept in PreviewShown, in order, for PreviewNumber.
function PreviewRow(prLabel, prValue, prDigits, prUnit, prHint) {
	prText = d2s(prValue, prDigits);
	PreviewShown = Array.concat(PreviewShown, prText);
	prOut = "{label: " + JsQuote(prLabel) + ", value: " + JsQuote(prText)
		+ ", unit: " + JsQuote(prUnit) + ", hint: " + JsQuote(prHint) + "}";
	return prOut;
}

/* A preview field's value once the window answers: the value it was shown with
 * when its text came back untouched, the number in it when the operator typed
 * one, and the value it had when what came back is not a number. A field shows
 * its value at a few decimals (PreviewRow), and reading every field back
 * through its text rounded what Smart settings had picked - the outline the
 * operator had just judged - to that precision with no re-render: a floor of
 * 0.017 was saved as 0.02, and one of 0.004 as 0, which turns it off.
 */
function PreviewNumber(pnText, pnIdx, pnNow) {
	if (pnIdx < PreviewShown.length) {
		pnShown = PreviewShown[pnIdx];
		if (pnText == pnShown) return pnNow;
	}
	pnN = parseFloat(pnText);
	if (isNaN(pnN)) return pnNow;
	return pnN;
}

/* ======================= THE SPLITTING STEP ===========================
 *
 * TOUCHING OBJECTS SPLIT BY A METHOD, after the thresholding is settled:
 * asked on its own screen after the thresholding
 * settings, the last before the pass, set on the segmentation preview
 * on this run's images (sliders on one panel), and applied by the pass after
 * the thresholding
 * and before the size gate. The guidelines' *Splitting touching objects* is
 * the authority; this is the code.
 *
 *   By hand              nothing here: Cell separation's paint screen, as ever
 *   By nuclei            one object per nucleus, grown until neighbours meet
 *   Nucleus split        the nucleus path's own (NucleusPath), never offered:
 *                        the nucleus finder's split, tuned with its threshold
 *                        on Nucleus smart settings, already in the mask
 *                        (CellAreaProcessing); the pass applies the edge rule
 *
 * There is no By bright borders, and no By shape or By dim borders.
 *
 * The splitting itself is Shared scripts/Seeded split.groovy (SplitCall), whose
 * head gives each method as plain steps. The thresholding mask is never
 * re-made: the preview's panel is a copy of the pass's own mask for the field
 * (CellAreaProcessing), split, then size-gated as the pass gates it, so what
 * is judged is what is saved.
 *
 * A NUCLEUS METHOD SEEDS FROM NUCLEUS REGIONS, never points (a point
 * on a dim nucleus loses its cell to a neighbour with a brighter one).
 *
 * NOT ON THE PER-FRAME ROUTE: a split of the union does not reach each frame's
 * mask, and Cell separation outlines a frame by the cell's bounding box, so a
 * split cell would carry its neighbour's pixels in every frame. Only By hand is
 * offered there, and a resumed run that meets one is stopped (the main body).
 * The nucleus path, which always splits, masks a series once (AskMaskMode).
 */
//The block's name for the splitting step's state (SpSearch), whose journal TuneSplitting deletes
var SPLIT_SEARCH = "split";
/* The segmentation preview draws every object in a colour of its own,
 * fully opaque, no two touching objects alike (an outline
 * does not show which touching cells a split parted), with this button to see
 * the pixels under them. The thresholding windows keep their outlines.
 */
var SPLIT_HIDE_MASK = "Hide object mask";
var SPLIT_SHOW_MASK = "Show object mask";
var SPLIT_HAND = "Hand";
var SPLIT_NUCLEI = "Nuclei";
var SPLIT_NUCPATH = "NucleusSplit";
//Cellpose segmentation's: Cellpose's mask, the edge rule alone (CellposeMask)
var SPLIT_CELLPOSE = "Cellpose";
/* Cellpose borders, a method of this branch: the thresholded mask split along
 * the borders Cellpose draws between touching cells (SplitMask, Seeded
 * split.groovy's cellpose-change). The model is CellposeMode, the branch's own
 * keys hold it (CellposeSettings), and the selections stay Thresholded
 */
var SPLIT_CPBORDERS = "CellposeBorders";
//Its method screen rows' words (SplitSheetSpec): the second line of its sentence says how long it takes
var CPB_TEXT = "Cellpose draws the borders between touching cells, and the thresholded mask keeps everything it found, fine processes included\n"
	+ "Takes longer than the other methods, especially when run on the CPU";
var CPB_USE = "Cells with fine processes that thresholding keeps and Cellpose loses";
var CPB_MODEL_TEXT = "The Cellpose model that draws the borders";
var CPB_MODEL_NEEDS = "Used only by Cellpose borders";
//The preview window's grey line while Cellpose segments its field (CpBordersLabels)
var CPB_BUSY = "Running Cellpose...";
//1 while the pass splits (SplitInPass): Cellpose's clock on the pass's row and its time recorded
var CpBordersInPass = 0;
//The config's splitting keys, Image processing's own (WriteSplitSettings).
//By nuclei until a method is chosen
var SplitMethod = "Nuclei";
//"" or the removed method the config named, as words after "split": "By shape" (ReadSplitSettings, SplitRemovedName)
var SplitRemovedWords = "";
//1 once the segmentation preview has been put in front of the operator
//(SpPaneShow); TuneSplitting reads it
var SpRoundShown = 0;
var SplitNucChannel = 0;
/* THE NUCLEUS FINDER'S SETTINGS: By nuclei's search
 * tunes them, and every nucleus the run reads comes from them (SpNucleusRegions).
 * The threshold is how far a nucleus stands over its local mean, the nucleus
 * channel's landscape blurred as wide as the image, in the landscape's units
 * (Local intensity's, the cell chain's local threshold); the split, um, is the prominence on
 * the nuclei's distance map that parts touching nuclei. 0 is not yet chosen:
 * SP_NUC_CONTRAST_START, and no split.
 */
var SplitNucContrast = 0;
var SplitNucSplitUm = 0;
//The smallest nucleus kept, um2, chosen on the nucleus step's size panels; 0 not chosen (SP_NUCREG_MIN_UM2)
var SplitNucMinUm2 = 0;
/* THE FINDER'S SHAPE SETTINGS (the nucleus path made the
 * finder the primary thresholding, so none of it stays a black box): its blur
 * (um), and its opening and trim (x the smallest nucleus's radius). Set on the
 * Nucleus thresholding preview, not searched; a config without them reads the
 * defaults, SP_NUCREG_BLUR_UM, SP_NUCREG_OPEN and SP_NUCREG_TRIM, where each
 * one's measurements are. 0 turns each off. The outline height is no setting
 * (NF_OUTLINE_MEASURED, SPLIT_EXTENT).
 */
var SplitNucBlurUm = 0.5;
var SplitNucOpen = 0.5;
var SplitNucTrim = 0.7;
/* BY NUCLEI'S EDGE CELL STRENGTH, noise widths of the
 * thresholding channel: how deep a dim border must be for a region at the
 * image's edge, far from every nucleus, to be a cell of its own, its nucleus
 * outside the image (Seeded split.groovy's edge cells). Fixed (a clean number,
 * since it barely matters): it relabels only
 * nucleus-less pieces at the frame, so its search moved no border between two
 * cells. F1 at IoU 0.5 was within 0.01 of the best from 4 to 9 noise
 * widths on BBBC020, under either flood.
 */
var SP_EDGECELL_NW = 5;
/* BY NUCLEI'S DIM AREA REMOVAL (let segmentation remove
 * areas of mask with particularly dim signal). After the split, each cell
 * loses the dim parts of it that reach its border: under the gaps' level +
 * this share of the way to the cell's own median, on the 2*sqrt landscape
 * blurred SP_DIMREM_BLUR_UM (Seeded split.groovy's dimtrim). A dim part the
 * cell encloses stays, and a nucleus pixel is never removed. SP_DIMREM_DEFAULT
 * until the segmentation preview sets one, a config without the key included; 0, None,
 * removes nothing, and a config's 0 stays 0. Set on the preview (SpPane): a
 * slider from 0 to SP_DIMREM_HI in steps of SP_DIMREM_STEP. The top is 0.9.
 *
 * Against each cell's own median, after the split (F1 at IoU 0.5 and mean
 * matched IoU against outlined cells, By nuclei
 * Dim or bright borders):
 *   - BBBC020: 0.787 / 0.719 with none, 0.829 / 0.762 at 0.6; the
 *     research stand-in 0.833 / 0.742 at 0.8, 0.782 / 0.711 at 0.9.
 * The best share differs by experiment, so it is chosen by eye. One level for
 * the whole field cut dim cells; the same trim on the mask before the split
 * scored 0.807-0.815, since a piece of mask holds several cells; trimming each
 * cell and splitting again changed nothing.
 */
var SplitDimRemoval = 0.3;
var SP_DIMREM_DEFAULT = 0.3;
var SP_DIMREM_BLUR_UM = 0.5;
var SP_DIMREM_STEP = 0.05;
var SP_DIMREM_HI = 0.9;
/* NEIGHBORS MEET AT DIM EDGES (an on/off button, off by default). By nuclei only,
 * on the split and its fill, before
 * anything else reads them: each pair of neighbors floods the ground between
 * them from bright to dim, so they meet at the dimmest line rather than where
 * the brightness changes most (SpDimEdges, Seeded split.groovy's dimedges). For
 * stains that fade from the nucleus to the cell's edge: Galectin-3 U2OS, F1 at
 * IoU 0.5 with the image's edge dropped, 0.699 to 0.830 on the 10 test fields.
 * On stains that do not, it costs a great deal: BBBC020 0.814 to 0.569, BBBC007
 * 0.840 to 0.356, HeLaCytoNuc 0.784 to 0.669. So it is off by default.
 *
 * SplitDimEdges is a plain config key, 0 or 1, 0 when absent: a button on the
 * cell path's Smart settings rounds, the local thresholding preview and By
 * nuclei's segmentation preview flips it, and it is saved at once. No search
 * varies it and no panel of a round differs on it, since a round's panels are
 * masks before any split. There is no automatic test of when to apply it, so it
 * applies wherever it is on.
 */
var SplitDimEdges = 0;
var SP_DIMEDGES_LABEL = "Neighbors meet at dim edges";
var SP_DIMEDGES_TIP = "By nuclei only. Redraws the border between two neighboring cells, flooding from bright to dim. Suits stains that fade toward the cell edge.";
var SP_DIMEDGES_KEY = "dimedges";
/* DIM AREA REMOVAL IS STRONGER NEAR NEIGHBORS, always on. By nuclei only, right after Dim area
 * removal, whose share it starts from, so at None it does nothing: within
 * SP_DIMNEAR_RANGE_UM of another object the share is up to SP_DIMNEAR_DELTA
 * stronger, most at the neighbor and fading to nothing at the range (SpDimRemove,
 * Seeded split.groovy's dimnear). Fixed, not settings, no key and no button, and
 * with no cap, so a share and its addition can pass 1.
 */
var SP_DIMNEAR_DELTA = 0.3;
var SP_DIMNEAR_RANGE_UM = 8;
/* REMOVE ISOLATED NUCLEI (one button, set per image and needing no user tuning, off by default). By nuclei only, with
 * the marker in only some cells: a nucleus with no stained cell would become a
 * nucleus-sized object on the speckle round it, joining the mask, seeding,
 * keeping its rim through Dim area removal and owning a nucleus through the
 * cleanup. Each nucleus that neither the mask nor the stain surrounds, and that
 * holds no marker itself, leaves the labels every later step reads (SpIsolatedNuclei, SpNucKept, Seeded split.groovy's
 * isolated, which holds the rule and its fixed ratios). A cell too dim for the mask
 * to reach goes with them, so the operator sees what the thresholding reaches on
 * the segmentation preview. SplitRemoveIsolated is a plain config key as
 * SplitDimEdges is, 0 when absent, its button on the same windows.
 */
var SplitRemoveIsolated = 0;
var SP_ISOLATED_LABEL = "Remove isolated nuclei";
var SP_ISOLATED_TIP = "By nuclei only. Removes each nucleus with no stained cell around it, judged on each image. For a marker in only some cells. A nucleus is also removed if its cell is too dim to be in the mask.";
var SP_ISOLATED_KEY = "isolated";
//The nuclei the last SpIsolatedNuclei removed, and the pass's total for the record
var SpIsolatedLast = 0;
var SplitObjectsIsolated = 0;
/* BY NUCLEI'S LARGE HOLES AS DARK AS THE GAPS. The per-object fill (SpFillObjects)
 * leaves empty a hole one cell encloses when it holds no nucleus pixel, is at
 * least SP_HOLE_BIG nucleus areas (pi r^2, r the finder's typical radius,
 * SpNucRadPx), and its median on dim area removal's landscape is at most
 * SP_HOLE_DARK of the way from the gaps' level to the cell's own median. Its
 * pixels within NUC_JOIN_REACH nucleus radii + 1 px of a nucleus stay filled.
 * Fixed, not settings. 0.2 on the 2*sqrt landscape is 0.10 to 0.13 of the way
 * in linear brightness, Hole fill brightness's default 0.12 and under Hyper7's
 * dim nuclei (0.17 and up).
 *
 * On BBBC020 (Dim area removal 0.45) 16 of the 510 holes the fill filled stay
 * empty, 101 to 658 um2, and F1 / mean matched IoU against the outlined cells
 * are unchanged (0.8217 / 0.7489). The outlines hold none of the pixels of the
 * filled holes at 0.25 of the way or darker.
 */
var SP_HOLE_DARK = 0.2;
var SP_HOLE_BIG = 0.5;
/* ONE NUCLEUS PER CELL: a cleanup after whatever split and edge handling the
 * image had, under every method. 0, Exclude objects, is the default: under By
 * nuclei it removes every object that does not own exactly one nucleus (SpNoNuc,
 * SpOneNucleus): neither the split's merge nor Neighbors meet at dim edges puts
 * a nucleus's piece into another's, so an object owning two is rare, and it is
 * judged as it leaves. By hand and Cellpose remove only the objects owning
 * none. 1 keeps them. Off with no nucleus channel, or when the objects are
 * nuclei themselves.
 */
var SplitKeepNoNucleus = 0;
//The pass's counts of objects the cleanup removed, for no nucleus and for more than one, and its last answer
var SplitObjectsNoNuc = 0;
var SplitObjectsManyNuc = 0;
var SpNoNucAnswer = "";
/* THE OUTLINE HEIGHT. A nucleus is the connected pixels at or above the
 * background plus a share of its own height over it, its 95th percentile
 * (Seeded split.groovy's regions): the threshold decides which nuclei are
 * found, the share where each one's outline lies, dim or bright. No setting.
 *
 * On the nucleus path and By nuclei it is MEASURED on each field (NfOutlineMeasured): the share
 * at which the field's nuclei's edges are steepest (the helper's steepest),
 * asked for by passing NF_OUTLINE_MEASURED as the extent.
 * A blurred edge is steepest at half its height; a haze moves it up. Against
 * the fixed 0.5, F1 at IoU 0.5 rose from 0.865-0.872 to 0.919-0.939 on
 * BBBC020's nuclei (measured 0.53-0.76) and from 0.965-0.967 to 0.968-0.970
 * on BBBC039's (0.32-0.49). No fixed value serves both sets: BBBC020's best is 0.7, where
 * BBBC039's falls to 0.89-0.92, and 0.6 leaves BBBC039 below 0.5's.
 *
 * On By nuclei, measured and parted, BBBC020's nuclei score F1 0.962 against
 * 0.879 at 0.5.
 *
 * A candidate holding several nuclei is parted at its peaks first, each
 * outlined at its own height (the helper's parted and leftover): cut at the
 * candidate's brightest, a dim nucleus touching a bright one came out half size
 * or not at all (12 of BBBC020's outlined nuclei at the measured share; F1
 * 0.941 to 0.962, BBBC039 unchanged).
 *
 * Everywhere else it is SPLIT_EXTENT, fixed. An old config's SplitNucExtent is not read.
 */
var SPLIT_EXTENT = 0.5;
var NF_OUTLINE_MEASURED = -1;
/* BY NUCLEI'S FLOOD, DIM OR BRIGHT BORDERS (Seeded split.groovy's
 * nuclei-change, propagate): the thresholding channel's 2*sqrt landscape blurred
 * SP_CHANGE_BLUR_UM, a step costing its change in the field's noise widths,
 * and lambda set so that one typical nucleus radius of walking (SpNucRadPx,
 * the finder's) costs SP_CHANGE_KAPPA noise widths: the same units on any
 * detector, pixel size or cell size. The edge cells read the same landscape.
 * Against outlined cells, F1 at IoU 0.5:
 * BBBC020's 19 scored fields 0.792, where a Meyer's flood from bright to dim
 * scored 0.524. Kappa 1 to 4 scored within 0.004 of each other on BBBC020.
 */
var SP_CHANGE_BLUR_UM = 0.5;
var SP_CHANGE_KAPPA = 2;
/* THE REACH: Dim or bright
 * borders floods again with one radius of walking costing SP_CHANGE_REACH
 * noise widths, and a region that flood labels differently takes its labels
 * only where the region is at least SP_CHANGE_LOBE nucleus radii wide (the
 * helper's changeFlood): a cell's whole tail that a neighbour with a nearer
 * nucleus took at kappa 2 (BBBC020 jw-30min 4) goes back, while the slivers
 * and tongues the cheaper walk draws along other borders do not. The edge
 * cells' flood runs at SP_CHANGE_REACH. On blind verdicts (BBBC020,
 * the 41 decided pairs of 100 um2 or more) the reach flood alone was 23
 * better, 18 worse; with the lobe width 16 better, 5 worse, the same for
 * widths of 0.75 to 1.25 radii. No setting: fixed in code.
 */
var SP_CHANGE_REACH = 1;
var SP_CHANGE_LOBE = 1;
/* THE EDGE CELLS (SP_EDGECELL_NW): a seed counts only at least this many
 * nucleus radii from every nucleus, so a dip inside a nucleated cell's own
 * cytoplasm does not carve it.
 */
var SP_EDGECELL_FAR = 1.5;
/* BY NUCLEI'S NUCLEI JOIN THE MASK (SpNucleiJoin): a nucleus whose rim lies at
 * least NUC_JOIN_SHARE within NUC_JOIN_REACH nucleus radii of the mask is its
 * cell's, and is added to the mask before the split, bridged to it across the
 * rim the field's own nuclei measure.
 */
var NUC_JOIN_SHARE = 0.5;
var NUC_JOIN_REACH = 0.5;
//The pass's count of edge cells By nuclei made, for the record
var SplitObjectsEdgeCells = 0;
/* The nucleus landscape's blur, um: in um it is the same smoothing at
 * every magnification. The count barely moves with it (0.17 to 1 um); it smooths
 * the outline the extent draws. The default of
 * SplitNucBlurUm.
 */
var SP_NUCREG_BLUR_UM = 0.5;
/* THE OPENING: a minimum then a maximum over a disc
 * SP_NUCREG_OPEN x the smallest nucleus's radius. Anything bright narrower than
 * the disc - a process the nuclear stain lights, a speck, a thin edge - sinks
 * to its surroundings, and a nucleus, wider than the disc everywhere, keeps
 * its shape. Without it a low threshold found the processes and the extent
 * grew them onto their nuclei, or the cytoplasmic DAPI joined nuclei
 * into one; with it, unstained fields gave none from 7.7 up. The default of
 * SplitNucOpen.
 */
var SP_NUCREG_OPEN = 0.5;
/* THE TRIM: after the extent, each region opened over a disc
 * SP_NUCREG_TRIM x the smallest nucleus's radius, and a piece that leaves
 * under half its region's brightest piece's height dropped (Seeded
 * split.groovy's trimmed). At 0.7 the count at contrast 16 moved on 6 of 113
 * fields, each a process knot or a sliver at the edge. A wider
 * greyscale opening of the landscape instead lowered dim nuclei below the
 * threshold. The default of SplitNucTrim.
 */
var SP_NUCREG_TRIM = 0.7;
var SP_NUCREG_MIN_UM2 = 30;
/* The search range for the nucleus threshold, how far a nucleus stands over
 * its local mean in the landscape's units (NfDefine). Set from the finder swept
 * from 1.5 to 80 on every set, scored where there is a published
 * segmentation: the best level is 3 to 8 everywhere but Galectin-3,
 * whose Hoechst lights the cytoplasm (flat from 1.5 to 50, best at 40); the
 * scores fall from 10 to 16 on HeLaCytoNuc, BBBC007, BBBC020 and BBBC039 (an
 * 8-bit picture's landscape tops out near 32), from 16 on a confocal set,
 * and from 64 on Galectin-3. The top is past Galectin-3's
 * fall, where a later round can show it. Under 2 the finder added fragments and
 * specks on the keratinocytes and nothing on MCF7, the two sets tuned to 2.
 * Unchosen, 8: within 0.01 of every scored set's best F1. The
 * levels set the search's coarse step alone, x2.51 (GdCoarse); round 1 is
 * SP_NUC_PRESETS. No Otsu: Otsu always parts a field in
 * two, so on fields with no nuclear stain it outlines the vignetting as
 * nuclei; a field with nothing standing the threshold over its local mean has
 * none.
 */
var SP_NUC_CONTRAST_LO = 2;
var SP_NUC_CONTRAST_HI = 80;
var SP_NUC_CONTRAST_LEVELS = 4;
var SP_NUC_CONTRAST_START = 8;
/* THE NUCLEUS STEP'S ROUND 1 (NfRoundOne), SP_NUC_PRESETN values each: Nucleus
 * threshold, and Nucleus split as a share of the nuclei's typical radius
 * (SpNucRadius), so it means the same on nuclei of any size. The settings were
 * tuned by hand on eight image sets, their radius 6 to 8 um. The smallest
 * nucleus is not in them: it stayed at 30 um2 on every set, and it is the
 * operator's.
 */
var SP_NUC_PRESETN = 2;
var SP_NUC_PRESETS = newArray(
	2, 0.13,		//MCF7, NF-kB, 10x (BBBC014)
	2, 0.17,		//keratinocytes, ERK-KTR (idr0064)
	3.18, 0.1,		//macrophages, CD11b, 20x (BBBC020)
	8, 0.1,			//MDA-MB-468, CellMask, 60x spinning disk
	8, 0.26,		//U2OS, FKHR-EGFP, 20x (BBBC013)
	20.06, 0.29,	//HeLa, phalloidin, 10x
	50.45, 0.07,	//HT22, CellTracker Green, 40x
	50.45, 0.41);	//U2OS, Galectin-3, 20x
/* The nucleus threshold's local mean is the landscape blurred over a Detail
 * size this many image widths (NfLocalSigma), fixed in code.
 * Half to one width found the nuclei of dim fields and kept the
 * cytoplasm's speck clusters out; a quarter took the nucleus into its own
 * local mean and lost dim nuclei, and two to eight let clusters back in.
 * Far past the image's size the blur, which extends the edge pixels, is the
 * brightness along the border rather than the field's.
 */
var NF_DETAIL_WIDTHS = 1;
//The typical radius of the last nuclei the finder made, px (the median of each one's largest distance-map value)
var SpNucRadPx = 0;
//The nuclei the last finder's split parted, each counted once
var SpNucSplitLast = 0;
//The outline height the last finder used, a share of each nucleus's height (measured on the nucleus path); 0 no nucleus
var SpNucOutlineLast = 0;
//The debug walk's stack the finder writes its stages into (NucleusSteps); 0 none
var SpNucStagesId = 0;
/* The image the landscapes are read from when it is not "Original Image": the
 * nucleus preview's "CellRaw", the thresholding channel alone, which the
 * preview keeps in place of the field (RenderNucleusMask). "" for the field.
 */
var SpSrcTitle = "";
var SplitObjectsJoined = 0;
//A harness's answers for the method screen, one a showing: the text the sheet
//would return, and the screen is not built
var SplitSheetScripted = newArray(0);
var SplitSheetScriptedAt = 0;
//The pass's totals, for the record
var SplitObjectsSplit = 0;
var SplitObjectsRemoved = 0;
/* THE SPLIT'S COUNTS, A ROW AN IMAGE (SPLIT_COUNTS_CSV, Diagnostics/), so what
 * a run says its splitting did covers every image of the run, and not only
 * those processed since it was last resumed. Every count SplitCountsClear
 * empties is one image's while the pass works on it, is written once that image
 * is saved (SplitCountsFlush), and is the run's once the completion has added
 * the rows up (SplitCountsTotal). NA for a count the method does not make.
 */
var SPLIT_COUNTS_CSV = "Splitting per image.csv";
var SPLIT_COUNTS_HEAD = "Index,Condition,Filename,Objects split,Edge objects excluded,Edge objects close to the cutoff,Objects with no nucleus removed,Objects with more than one nucleus removed,Isolated nuclei removed,Cellpose cells that seeded objects,Objects with no Cellpose cell kept whole,Mask pixels,Mask pixels outside Cellpose's cells,Of those given to Cellpose's cells";
//The images processed that have no row: the Result line says it does not count them
var SplitCountsMissing = 0;
/* CELLS AT THE IMAGE EDGE: after an automatic split, a
 * cell the image's edge cuts off is excluded, a cell that only touches it is
 * kept, and every cell away from it is kept (Seeded split.groovy's edge). The
 * operator chooses on the method screen, and can change it on the segmentation
 * preview (SpPaneShow): Exclude only cut off objects (the
 * default, SPLIT_EDGE_WHOLE), Keep all edge objects, Exclude all edge objects.
 * Exclude only cut off objects reads, in order:
 *   - objects that are nuclei (the thresholding channel shows Nucleus): any
 *     touch is a cut, so every touching object is excluded;
 *   - with a nucleus channel (By nuclei, or nuclei in the split): kept when a
 *     nucleus the cell owns lies at least SP_EDGE_MARGIN of its equivalent
 *     radius from the edge (never under SP_EDGE_MARGIN_MIN_PX) and the edge is
 *     at most SP_EDGE_SHARE_NUC of the cell's outline;
 *   - otherwise: kept when the cell is at least SP_EDGE_AREA of the median
 *     cell away from the edge and the edge is at most SP_EDGE_SHARE_SIZE of
 *     its outline.
 * Fixed, not searched. A cell close to the cutoff is counted, and named in
 * Cells at the image edge.csv, so a set where it is delicate says so. The
 * segmentation preview fills the excluded cells in light red.
 */
var SPLIT_EDGE_WHOLE = "Whole";
var SPLIT_EDGE_KEEP = "Keep";
var SPLIT_EDGE_REMOVE = "Remove";
var SplitEdge = "Whole";
/* The choice's row on the method screen and on the segmentation preview: one
 * label, one set of items in one order (SplitEdgeAt, SplitEdgeFrom, and the
 * record's words), and the sentence under the one and the tooltip of the other.
 * On the preview too: the rule runs
 * after the kept split, so a change there runs no Cellpose and no split.
 */
var SPLIT_EDGE_KEY = "edge";
var SPLIT_EDGE_LABEL = "Cells at the image edge";
var SPLIT_EDGE_ITEMS = newArray("Exclude all edge objects", "Keep all edge objects", "Exclude only cut off objects");
var SPLIT_EDGE_TIP = "Keep or leave out cells that touch the edge of the image or are cut off by it";
//True once a method was chosen on the method screen in this run: the screen then opens its edge row on the choice in force
var SplitEdgeHeld = false;
/* The nucleus path's own edge dropdown (NucEdgeAt and the functions after
 * it): the method screen's words, two of its three, in this order.
 */
var NUC_EDGE_LABEL = "Nuclei at the image edge";
var NUC_EDGE_ITEMS = newArray("Exclude all edge objects", "Keep all edge objects");
//The excluded nuclei's fill on the preview: FieldView.EXCLUDED, light red about 35% opaque
var NUC_EDGE_FILL = "#5aff4040";
var SP_EDGE_MARGIN = 0.15;
var SP_EDGE_MARGIN_MIN_PX = 2;
var SP_EDGE_SHARE_NUC = 0.25;
var SP_EDGE_AREA = 0.6;
var SP_EDGE_SHARE_SIZE = 0.1;
var SP_EDGE_CSV = "Cells at the image edge.csv";
var SP_EDGE_CSV_HEAD = "Filename,Condition,X (px),Y (px),Area (um2),Outcome,Reason,Nucleus distance from the edge (um),Close to the cutoff";
//0 turns the edge rule off (a test's harness); SpEdgeDraw 1 while the preview draws its panels
var SpEdgeOn = 1;
var SpEdgeDraw = 0;
//The last edge call's answer, "" for none; the pass's totals and its rows owed to the CSV
var SpEdgeAnswer = "";
var SplitEdgeTouching = 0;
var SplitEdgeExcluded = 0;
var SplitEdgeNear = 0;
var SplitEdgeRows = "";
//The preview's field: its pixel and its typical object radius (um, SpPaneRanges; the nucleus step's, NfDefine)
var SpPw = 1;
var SpPh = 1;
var SpRadiusUm = 0;
//Images SplitMask keeps for the next candidate on one field, by title, with
//the settings each was made at; and each channel's noise width, -1 unmeasured
var SpCacheTitle = newArray(0);
var SpCacheKey = newArray(0);
//The helper's answer for the By nuclei split kept as "SpNucSplit" (SplitMask)
var SpNucSplitOut = "";
var SpNoiseByCh = newArray(0);
//The options sheet (Shared scripts/Options sheet.js), read once per run
var SHEET_REL = "Shared scripts/Options sheet.js";
var SheetSource = "";
/* The journal the splitting search kept, in ImageJ's temp folder beside the
 * cell search's: deleted when the method screen opens (TuneSplitting), since
 * the preview that replaced the search resumes nothing
 */
var SP_JOURNAL = "FluoroMAP Smart settings session - splitting.txt";
//The method screen's way on: the method picked, with every choice
var SPLIT_CONTINUE = "Continue";
//The way back to it from the nucleus step's rounds and the preview (GdBackTo)
var SPLIT_BACK = "Return to segmentation method";
//The ways on from a search that found nothing to tune on, beside SPLIT_BACK (SplitDeadEnd)
var SPLIT_DEAD_HAND = "Continue By hand";
var SPLIT_DEAD_NUC = "Use starting nuclei";
/* THE SEGMENTATION PREVIEW: one image at the settings in
 * force with a slider for each of the method's settings, in place of the
 * splitting search (SpPane). Return to nucleus step sets
 * SpToNuclei, and TuneSplitting runs the nucleus step again, then the
 * preview.
 */
var SP_PANE_TITLE = "Segmentation preview";
var SP_PANE_RERENDER = "Re-render masks";
var SP_PANE_NEXT = "View new image";
var SP_PANE_NUCLEI = "Return to nucleus step";
//The thresholding preview's words (PV_ACCEPT)
var SP_PANE_ACCEPT = "Accept settings and continue";
/* The kept window's grey line while it is drawn again, while the next field
 * opens, while View many images draws its fields and while it is up
 * (FieldPaneLive)
 */
var SP_PANE_BUSY = "Drawing the masks...";
var SP_PANE_BUSY_NEXT = "Opening the next image...";
var SP_PANE_BUSY_MANY = "Drawing other images...";
var SP_PANE_BUSY_WAIT = "Waiting for View many images...";
//Whether the preview's window is kept up, greyed, between its showings (SpPane, SpPaneClose)
var SpPaneOpen = false;
var SpToNuclei = false;
//Its red line for an Accept while a slider is off the value drawn
var SP_PANE_MOVED = "Not drawn yet: press Re-render masks to see the new settings before accepting.";
/* THE SIZE CUTOFF ON THE PREVIEW, so changing it needs no way back to
 * thresholding: the
 * thresholding's own CellSizeUm2, so no second size exists. A number to type, under
 * Dim area removal, and beside it the button that shows or hides the size circle,
 * hidden when the window opens. It re-splits: a piece under the cutoff merges into
 * its neighbor, so the kept split is keyed on it (smSplitKey).
 */
var SP_SIZE_KEY = "size";
var SP_SIZE_LABEL = "Size cutoff";
var SP_SIZE_HINT = "smallest allowed object area";
var SP_SIZE_TIP = "Objects smaller than this are removed, and a piece smaller than this merges into a neighbor. The same setting as Size cutoff on the thresholding screens.";
var SP_SIZE_SHOW = "Show size cutoff";
var SP_SIZE_HIDE = "Hide size cutoff";
/* RETURN TO (one "Return to:" line, then "Thresholding",
 * "Nuclei", "Segmentation method"). Each button's words, its tooltip, and what
 * it answers: Return to thresholding (SpToThresh) leaves segmentation for the
 * thresholding preview, and segmentation resumes where it was left
 * (SpResumeAt); Return to nucleus step and Return to segmentation method as
 * above. The nucleus step's rounds carry Thresholding and Segmentation method,
 * the preview all three, Nuclei when the run reads nuclei.
 */
var SP_PANE_THRESH = "Return to thresholding";
var SP_BACK_THRESH = "Thresholding";
var SP_BACK_NUCLEI = "Nuclei";
var SP_BACK_METHOD = "Segmentation method";
var SP_TIP_THRESH = "Back to the thresholding preview, with its settings as they are now.";
var SP_TIP_NUCLEI = "Two cells joined, or one cell cut in two, is fixed at the nucleus step.";
var SP_TIP_METHOD = "Choose another segmentation method for these images.";
var SpToThresh = false;
//Where segmentation resumes after the thresholding: "" at the method screen, or the nucleus step, or the preview
var SP_RESUME_NUCLEI = "nuclei";
var SP_RESUME_PREVIEW = "preview";
var SpResumeAt = "";
//The thresholding opened again from segmentation: its preview, no Smart settings search started (TuneThresholding)
var ThreshReturn = false;
/* VIEW MANY IMAGES: the settings the
 * sliders are at, on SP_MANY_N other fields (SpViewMany)
 */
var SP_MANY_N = 6;
var SP_MANY_OTHERS = "Six other images";
var SP_MANY_PICK = "View selected image";
var SP_MANY_NOPICK = "Click an image first, then press View selected image.";
//The render on show: its object count and area in pixels (SpPaneRender)
var SpPaneObj = 0;
var SpPanePx = 0;
//True once the preview has shown its first field since the method was chosen (SpPaneRanges)
var SpRangeSet = false;
//A harness answers the preview, one answer a showing, in order
var SpPaneScripted = newArray(0);
var SpPaneScriptedAt = 0;
//A harness answers the dead-end window, one answer a showing, in order
var SplitDeadEndScripted = newArray(0);
var SplitDeadEndScriptedAt = 0;

/* The method screen, then the segmentation preview. Called on a fresh run
 * after the thresholding settings (the main body), with everything closed and
 * batch mode on; returns the same way, the method and its settings in the
 * config.
 */
function TuneSplitting() {
	close("*");
	//The nucleus path's split was tuned with its threshold, and its choices settled (TuneNucleusPath)
	if (NucleusPath()) return;
	/* THE WAYS BACK: a method, or a
	 * threshold, that does not work on these images must not cost the run.
	 * Every round of the nucleus step, and the preview, offers Return to
	 * segmentation method (SPLIT_BACK); it ends there with nothing accepted,
	 * and the method screen is asked again, as on a fresh start. The preview's
	 * Return to nucleus step (SpToNuclei) runs the nucleus step again and comes
	 * back to the preview, the method screen not asked. Return to thresholding
	 * (SpToThresh), from the method screen, the nucleus step's rounds, the
	 * preview and its dead end, returns at once to the main body, which opens
	 * the thresholding preview and then calls this again: it resumes where it
	 * was left (SpResumeAt), the ranges measured afresh (SpSearch) on the new
	 * threshold.
	 */
	tsAsk = true;
	tsNucAgain = false;
	tsPreviewAgain = false;
	if (SpResumeAt == SP_RESUME_NUCLEI) tsNucAgain = true;
	if (SpResumeAt == SP_RESUME_PREVIEW) tsPreviewAgain = true;
	SpResumeAt = "";
	while (tsAsk) {
		tsAsk = false;
		if (!tsNucAgain && !tsPreviewAgain) {
			SpSearch();
			//A journal the splitting search left, from before the preview: nothing resumes it
			GdJournalDelete();
			SplitMethodScreen();
			//Its Return to thresholding: nothing chosen there is kept, and the screen comes again
			if (SpToThresh) {
				setBatchMode(true);
				return;
			}
			WriteSplitSettings();
			//Cellpose borders: Cellpose installed, started and sized before anything is shown with it
			if (SplitMethod == SPLIT_CPBORDERS) CpBordersReady(0);
		}
		tsNucAgain = false;
		/* THE NUCLEUS STEP, right after the method screen whenever the run reads
		 * nuclei: the nuclei every nucleus user reads are
		 * tuned on their own before anything splits with them, and again when
		 * the preview asks for it; the preview's state is put back after it.
		 * Back from the thresholding to the preview, it is not run again: the
		 * finder reads the nucleus channel alone.
		 */
		tsNuc = NucleiRead();
		if (tsPreviewAgain) tsNuc = false;
		tsPreviewAgain = false;
		if (tsNuc) {
			tsAsk = NucleusStep();
			if (SpToThresh) {
				SpResumeAt = SP_RESUME_NUCLEI;
				return;
			}
		}
		SpSearch();
		if (tsAsk) continue;
		if (SplitMethod == SPLIT_HAND) {
			setBatchMode(true);
			return;
		}
		SpRoundShown = 0;
		SplitFieldLoop();
		close("*");
		setBatchMode(true);
		if (SpToThresh) {
			SpResumeAt = SP_RESUME_PREVIEW;
			return;
		}
		//Read before anything calls GdNewSearch, which clears it
		if (GdWentBack) {
			tsAsk = true;
			continue;
		}
		if (SpToNuclei) {
			SpToNuclei = false;
			tsNucAgain = true;
			tsAsk = true;
			continue;
		}
		/* A PREVIEW THAT SHOWED NOTHING SPLITS NOTHING: no field it could open,
		 * or every one with nothing thresholded, and every image would be split
		 * with settings nobody saw an outline of. The run goes on By hand, and
		 * says so; another method may find something, so the way back is offered
		 * first.
		 */
		tsSet = SplitValuesSet();
		if (SpRoundShown == 0) tsSet = false;
		if (!tsSet) {
			tsDead = SplitDeadEnd(SP_PANE_TITLE, "None of this run's images had anything to split.",
				SPLIT_DEAD_HAND, "Touching objects are not split here: Segmentation can cut them by hand.", true);
			if (tsDead == SP_PANE_THRESH) {
				SpToThresh = true;
				SpResumeAt = SP_RESUME_PREVIEW;
				return;
			}
			if (tsDead == SPLIT_BACK) {
				tsAsk = true;
				continue;
			}
			SplitMethod = SPLIT_HAND;
			WriteSplitSettings();
		}
	}
}

/* A search that found nothing to tune on (the method may
 * be the wrong one for these images), in the thresholding method window's
 * format (MethodChoice): with sdeThresh, Return to thresholding first, blue and
 * on Enter (the preview's: nothing to split is a threshold's outcome as often
 * as a method's), then Return to segmentation method, then the search's own
 * way on, sdeOn with its line sdeOnNote, under sdeWhy. Returns the one taken:
 * SP_PANE_THRESH, SPLIT_BACK or sdeOn. Closing the window stops the macro, as
 * every screen of this run does.
 */
function SplitDeadEnd(sdeTitle, sdeWhy, sdeOn, sdeOnNote, sdeThresh) {
	sdeScripted = "";
	if (SplitDeadEndScriptedAt < SplitDeadEndScripted.length) {
		sdeScripted = SplitDeadEndScripted[SplitDeadEndScriptedAt];
		SplitDeadEndScriptedAt = SplitDeadEndScriptedAt + 1;
	}
	//Under ImageJ's main window, as the thresholding channel window sits
	sdeY = 120;
	if (MainWindowH > 0) sdeY = MainWindowH + 8;
	sdeFirst = "";
	if (sdeThresh) sdeFirst = "{label: " + JsQuote(SP_PANE_THRESH) + ", note: " + JsQuote("Change the thresholding, then come back to segmentation.") + "}, ";
	sdeSpec = "{title: " + JsQuote(sdeTitle) + ", choices: [" + sdeFirst
		+ "{label: " + JsQuote(SPLIT_BACK) + ", note: " + JsQuote("Choose another method for these images.") + "}, "
		+ "{label: " + JsQuote(sdeOn) + ", note: " + JsQuote(sdeOnNote) + "}]"
		+ ", message: " + JsQuote(sdeWhy)
		+ ", x: 0, y: " + d2s(sdeY, 0) + ", center: true, scripted: " + JsQuote(sdeScripted) + "}";
	GdSpecSeen = sdeSpec;
	sdeOut = GdWindowsCall("'' + MethodChoice.show(" + sdeSpec + ");");
	if (sdeOut == "CANCEL") exit;
	if (sdeOut == "HEADLESS") exit("Choosing how to go on needs a screen, and this ImageJ is running without one.");
	if (sdeOut == "button=" + SPLIT_BACK) return SPLIT_BACK;
	if (sdeThresh) {
		if (sdeOut == "button=" + SP_PANE_THRESH) return SP_PANE_THRESH;
	}
	if (sdeOut == "button=" + sdeOn) return sdeOn;
	exit("The splitting step's window gave an answer FluoroMAP cannot read:\n \n[" + sdeOut + "]");
}

/* The method screen, titled Segmentation method: the options sheet in three
 * sections - a button row per method with what it does;
 * the edge; the nucleus choices, nuclei in the
 * split among them. Sets SplitMethod and the choices. Closing it stops the
 * macro, as every screen of this run does.
 */
function SplitMethodScreen() {
	smsNuc = SplitNucleusChannels();
	smsNucNames = newArray(smsNuc.length);
	smsNucAt = 0;
	for (smsI = 0; smsI < smsNuc.length; smsI++) {
		smsNucNames[smsI] = "Channel " + d2s(smsNuc[smsI], 0);
		if (smsNuc[smsI] == SplitNucChannel) smsNucAt = smsI;
	}
	smsPerFrame = false;
	if (MaskMode == MASK_PERFRAME) smsPerFrame = true;
	smsRefuse = "";
	//Settings that split with a removed method, said in red on the first showing: the operator chooses again
	if (SplitRemovedWords != "") smsRefuse = "These settings split " + SplitRemovedWords + ", which FluoroMAP no longer has. Choose By nuclei, Cellpose borders or By hand, or use Cellpose.";
	smsAsk = true;
	while (smsAsk) {
		smsSpec = SplitSheetSpec(smsNuc, smsNucNames, smsNucAt, smsPerFrame, smsRefuse);
		smsOut = "";
		if (SplitSheetScriptedAt < SplitSheetScripted.length) {
			smsOut = SplitSheetScripted[SplitSheetScriptedAt];
			SplitSheetScriptedAt = SplitSheetScriptedAt + 1;
		}
		if (smsOut == "") smsOut = SheetCall("OptionsSheet.show(" + smsSpec + ")");
		if (smsOut == "CLOSED") exit;
		if (smsOut == "HEADLESS") exit("Choosing how to split touching objects needs a screen, and this ImageJ is running without one.");
		if (startsWith(smsOut, "ERROR|")) exit("The splitting screen failed:\n" + smsOut);
		smsLines = split(smsOut, "\n");
		smsButton = GetStoredParameter(smsLines, "button");
		//Back to the thresholding: nothing chosen here is kept (TuneSplitting)
		if (smsButton == SP_PANE_THRESH) {
			SpToThresh = true;
			return;
		}
		smsMethod = "";
		if (smsButton == SPLIT_CONTINUE) {
			smsPick = GetStoredParameter(smsLines, "pick");
			if (smsPick == "hand") smsMethod = SPLIT_HAND;
			if (smsPick == "nuclei") smsMethod = SPLIT_NUCLEI;
			if (smsPick == "cellposeborders") smsMethod = SPLIT_CPBORDERS;
		}
		if (smsMethod == "") exit("The splitting screen gave an answer FluoroMAP cannot read:\n \n" + smsOut);
		/* The macro decides: a method the screen greys can still come back from a
		 * harness, and is refused here in the same words.
		 */
		smsRefuse = "";
		if (smsPerFrame) {
			if (smsMethod != SPLIT_HAND) smsRefuse = "A mask per frame was chosen for this run's time series: only By hand splits with it.";
		}
		if (smsMethod == SPLIT_NUCLEI) {
			if (smsNuc.length == 0) smsRefuse = "No channel other than the thresholding channel shows Nucleus.";
		}
		if (smsRefuse != "") continue;
		smsAsk = false;
		SplitMethod = smsMethod;
		SplitRemovedWords = "";
		//No answer reads the default
		smsV = GetStoredParameter(smsLines, SPLIT_EDGE_KEY);
		SplitEdge = SPLIT_EDGE_WHOLE;
		smsMoved = SplitEdgeFrom(smsV);
		SplitEdgeHeld = true;
		//Cellpose borders' model, in the row's order; the model is no other method's
		CellposeMode = "";
		if (SplitMethod == SPLIT_CPBORDERS) {
			smsV = GetStoredParameter(smsLines, "cpmodel");
			smsK = parseInt(smsV);
			if (isNaN(smsK)) smsK = 0;
			if (smsK < 0) smsK = 0;
			if (smsK > CPB_MODELS.length - 1) smsK = CPB_MODELS.length - 1;
			CellposeMode = CPB_MODELS[smsK];
		}
		if (smsNuc.length > 0) {
			smsV = GetStoredParameter(smsLines, "nucch");
			smsK = parseInt(smsV);
			if (isNaN(smsK)) smsK = smsNucAt;
			if (smsK < 0) smsK = 0;
			if (smsK > smsNuc.length - 1) smsK = smsNuc.length - 1;
			SplitNucChannel = smsNuc[smsK];
			//Exclude objects is the first item; absent (the row greyed) reads Keep objects
			smsV = GetStoredParameter(smsLines, "nonuc");
			SplitKeepNoNucleus = 1;
			if (smsV == "0") SplitKeepNoNucleus = 0;
		}
		/* A greyed No-nucleus handling keeps every object: with no nucleus
		 * channel. Objects that are nuclei never reach this screen (NucleusPath).
		 */
		if (smsNuc.length == 0) SplitKeepNoNucleus = 1;
	}
}

//The edge choice's place in SPLIT_EDGE_ITEMS: 0 Exclude all, 1 Keep all, 2 Exclude only cut off
function SplitEdgeAt() {
	if (SplitEdge == SPLIT_EDGE_REMOVE) return 0;
	if (SplitEdge == SPLIT_EDGE_KEEP) return 1;
	return 2;
}

//A window's place in that list into SplitEdge, true when it moved; anything else leaves it
function SplitEdgeFrom(sefV) {
	sefN = parseInt(sefV);
	if (isNaN(sefN)) return false;
	sefWant = "";
	if (sefN == 0) sefWant = SPLIT_EDGE_REMOVE;
	if (sefN == 1) sefWant = SPLIT_EDGE_KEEP;
	if (sefN == 2) sefWant = SPLIT_EDGE_WHOLE;
	if (sefWant == "") return false;
	if (sefWant == SplitEdge) return false;
	SplitEdge = sefWant;
	return true;
}

//The nucleus channels: included, shown as Nucleus, not the thresholding channel
function SplitNucleusChannels() {
	sncOut = newArray(0);
	for (sncI = 0; sncI < ChannelsDetected; sncI++) {
		if (ChannelUsed[sncI] != 1) continue;
		if (ChannelContent[sncI] != "Nucleus") continue;
		if (sncI + 1 == CellMaskChannel) continue;
		sncOut = Array.concat(sncOut, sncI + 1);
	}
	return sncOut;
}

/* The method screen's spec, for OptionsSheet.show - see the sheet's head.
 * Three sections: the methods (By nuclei, Cellpose borders, By hand),
 * each an option row with
 * what it is for in a column of its own, headed For once over the column; the
 * edge; the nucleus choices. No note:
 * the method in force is the one picked to start with. A row a method reads is
 * greyed until that method is picked (needs, "|" for any of several); every
 * nucleus row is greyed when no channel but the thresholding channel shows
 * Nucleus ('nucnone', a key no row has, so it is never satisfied).
 */
function SplitSheetSpec(ssNuc, ssNucNames, ssNucAt, ssPerFrame, ssRefuse) {
	//The rows an automatic method needs: none, unless a mask per frame was chosen
	ssAutoNeeds = "";
	if (ssPerFrame) ssAutoNeeds = ", needs: 'perframe', needsText: 'Not with a mask per frame: only By hand splits a series masked frame by frame.'";
	ssNoNuc = ", needs: 'nucnone', needsText: 'Needs a channel set to show Nucleus in Setup, other than the thresholding channel.'";
	ssNucNeeds = ssAutoNeeds;
	if (ssNuc.length == 0) ssNucNeeds = ssNoNuc;
	ssRows = "{kind: 'section', head: 'Segmentation method', useHead: 'For'}, ";
	if (ssPerFrame) ssRows = ssRows + "{key: 'perframe', kind: 'info', head: 'Timecourse masking', ok: false, "
		+ "text: 'A mask per frame was chosen for this run: splitting needs the projected mask.'}, ";
	//By nuclei, then By hand
	ssRows = ssRows + "{key: 'nuclei', kind: 'option', head: 'By "
		+ "nuclei', text: 'One object per nucleus, grown out from each nucleus until "
		+ "neighbors meet.', use: 'Cells with a separate nuclei channel and an even signal'" + ssNucNeeds + "}, ";
	/* Cellpose borders, between them, greyed only with a mask per
	 * frame: it needs no nucleus channel. Its time note says it takes longer than
	 * the other methods, most of all on the CPU. Its model
	 * set in under it, greyed until it is picked, on the model in force
	 */
	ssRows = ssRows + "{key: 'cellposeborders', kind: 'option', head: 'Cellpose borders', "
		+ "text: " + JsQuote(CPB_TEXT) + ", use: " + JsQuote(CPB_USE) + ssAutoNeeds + "}, ";
	ssCpAt = 0;
	for (ssI = 0; ssI < CPB_MODELS.length; ssI++) {
		if (CPB_MODELS[ssI] == CellposeMode) ssCpAt = ssI;
	}
	ssCpItems = newArray(CPB_MODELS.length);
	for (ssI = 0; ssI < CPB_MODELS.length; ssI++) ssCpItems[ssI] = CellposeLabel(CPB_MODELS[ssI]);
	ssRows = ssRows + "{key: 'cpmodel', kind: 'choice', indent: true, head: 'Cellpose model', items: " + JsStrings(ssCpItems)
		+ ", index: " + d2s(ssCpAt, 0) + ", text: " + JsQuote(CPB_MODEL_TEXT)
		+ ", needs: 'cellposeborders', needsText: " + JsQuote(CPB_MODEL_NEEDS) + "}, ";
	ssRows = ssRows + "{key: 'hand', kind: 'option', head: 'By hand', "
		+ "text: 'Manual segmentation. Use paint tool to separate touching cells and remove debris', "
		+ "use: 'Any object, when algorithmic separation cannot be done'}, ";
	ssRows = ssRows + "{kind: 'section', head: 'Edge handling'}, ";
	/* A run's first screen always opens it on Exclude only cut off objects and
	 * One nucleus per cell on Exclude objects, never on the config's (a nucleus
	 * run's Exclude all and Keep carried into the next cell run's screen). The
	 * operator back on it in the same run finds the edge choice in force, the
	 * segmentation preview's included
	 */
	ssEdgeAt = 2;
	if (SplitEdgeHeld) ssEdgeAt = SplitEdgeAt();
	ssRows = ssRows + "{key: " + JsQuote(SPLIT_EDGE_KEY) + ", kind: 'choice', head: " + JsQuote(SPLIT_EDGE_LABEL)
		+ ", items: " + JsStrings(SPLIT_EDGE_ITEMS) + ", index: " + d2s(ssEdgeAt, 0)
		+ ", text: " + JsQuote(SPLIT_EDGE_TIP)
		+ ", needs: 'nuclei|cellposeborders', needsText: 'By hand keeps every object at the edge'}, ";
	ssRows = ssRows + "{kind: 'section', head: 'Nuclei assisted segmentation'}, ";
	ssNucItems = ssNucNames;
	if (ssNuc.length == 0) ssNucItems = newArray("None");
	ssChNeeds = "";
	if (ssNuc.length == 0) ssChNeeds = ssNoNuc;
	ssRows = ssRows + "{key: 'nucch', kind: 'choice', head: 'Nuclei channel', items: " + JsStrings(ssNucItems)
		+ ", index: " + d2s(ssNucAt, 0) + ", text: 'Channel for nuclei operations'" + ssChNeeds + "}, ";
	/* After the borders, as it runs: a cleanup under every
	 * method once the split and the edge are done. Objects that are nuclei
	 * never reach this screen (NucleusPath).
	 */
	ssNoNucNeeds = "";
	if (ssNuc.length == 0) ssNoNucNeeds = ssNoNuc;
	ssRows = ssRows + "{key: 'nonuc', kind: 'choice', head: 'One nucleus per cell', "
		+ "items: ['Exclude objects', 'Keep objects'], index: 0"
		+ ", text: 'Exclude objects with no nucleus or more than one. By nuclei saves a cell that truly has two nuclei as two cells. By hand and Cellpose borders remove only objects with no nucleus'" + ssNoNucNeeds + "}";
	//Assigned first: a call is not passed into a user function where it stands [rulebook]
	ssPickKey = toLowerCase(SplitMethod);
	//A nucleus path's split left in the config, the screen never showing it (NucleusPath): the default, By nuclei
	if (SplitMethod == SPLIT_NUCPATH) ssPickKey = "nuclei";
	//By nuclei greyed (no nucleus channel, or a mask per frame): By hand picked to start with
	if (ssPickKey == "nuclei" && (ssNuc.length == 0 || ssPerFrame)) ssPickKey = "hand";
	//Cellpose borders greyed by a mask per frame: the same
	if (ssPickKey == "cellposeborders" && ssPerFrame) ssPickKey = "hand";
	//Continue first, blue and on Enter, then the way back to the thresholding, grey
	ssButtons = "{label: " + JsQuote(SPLIT_CONTINUE) + ", check: true}, {label: " + JsQuote(SP_PANE_THRESH) + ", check: false}";
	ssSpec = "{title: 'Segmentation method', note: ''"
		+ ", refuse: " + JsQuote(ssRefuse)
		+ ", pick: " + JsQuote(ssPickKey)
		+ ", pickText: 'Choose a segmentation method first.'"
		+ ", rows: [" + ssRows + "]"
		+ ", buttons: [" + ssButtons + "]"
		+ ", scripted: ''}";
	return ssSpec;
}

//True when the method in force has every value it splits with
function SplitValuesSet() {
	if (SplitMethod == SPLIT_HAND) return true;
	/* The nuclei are the nucleus step's, and its one value, the dim area
	 * removal, is set at 0 too (none): chosen once the nuclei have a channel.
	 * A fresh search that showed no round has chosen nothing (TuneSplitting).
	 */
	if (SplitMethod == SPLIT_NUCLEI) {
		if (SplitNucChannel < 1) return false;
		return true;
	}
	//Cellpose borders has no value of its own past its model, which the screen always sets
	if (SplitMethod == SPLIT_CPBORDERS) return true;
	return false;
}

/* The splitting keys, patched as WriteThresholdSettings patches the cell keys:
 * each value bare, as the cell search's journal fingerprint (CsPrint) is.
 */
function WriteSplitSettings() {
	wspPatch = SplitSettings();
	ConfigPatch(StoredParameters, wspPatch);
}

//The splitting keys as WriteSplitSettings patches them, and as this program's
//trail entry carries them in its repeat settings (WriteProcessingTrail)
function SplitSettings() {
	ssOut = "SplitMethod=" + SplitMethod + "\n";
	ssOut = ssOut + "SplitNucChannel=" + SplitNucChannel + "\n";
	ssOut = ssOut + "SplitNucContrast=" + SplitNucContrast + "\n";
	ssOut = ssOut + "SplitNucSplitUm=" + SplitNucSplitUm + "\n";
	ssOut = ssOut + "SplitNucMinUm2=" + SplitNucMinUm2 + "\n";
	ssOut = ssOut + "SplitNucBlurUm=" + SplitNucBlurUm + "\n";
	ssOut = ssOut + "SplitNucOpen=" + SplitNucOpen + "\n";
	ssOut = ssOut + "SplitNucTrim=" + SplitNucTrim + "\n";
	ssOut = ssOut + "SplitRemoveIsolated=" + SplitRemoveIsolated + "\n";
	ssOut = ssOut + "SplitDimEdges=" + SplitDimEdges + "\n";
	ssOut = ssOut + "SplitDimRemoval=" + SplitDimRemoval + "\n";
	ssOut = ssOut + "SplitKeepNoNucleus=" + SplitKeepNoNucleus + "\n";
	ssOut = ssOut + "SplitEdge=" + SplitEdge + "\n";
	/* Cellpose borders' model, channels and size decision in Cellpose's own keys,
	 * so a resumed run and a repeat take them as they took the rest
	 * (CpBordersReady); the branch writes its own (CellposePrepare)
	 */
	if (SplitMethod == SPLIT_CPBORDERS) {
		if (CellposeBranch == 0) {
			ssCp = CellposeSettings();
			ssOut = ssOut + ssCp;
		}
	}
	return ssOut;
}

/* The splitting keys from the config's lines, read by ReadSettingsFile. An
 * absent method is By nuclei, an unknown one By hand; an
 * absent number is 0, not chosen, but
 * for the finder's shape settings and Dim area removal, which read their
 * defaults. A key this program does not write is not read.
 */
function ReadSplitSettings(rssLines) {
	SplitMethod = GetStoredParameter(rssLines, "SplitMethod");
	rssRaw = SplitMethod;
	rssKnown = false;
	if (SplitMethod == SPLIT_NUCLEI) rssKnown = true;
	if (SplitMethod == SPLIT_NUCPATH) rssKnown = true;
	if (SplitMethod == SPLIT_CELLPOSE) rssKnown = true;
	if (SplitMethod == SPLIT_CPBORDERS) rssKnown = true;
	if (!rssKnown) SplitMethod = SPLIT_HAND;
	if (rssRaw == "") SplitMethod = SPLIT_NUCLEI;
	/* On this branch the model is Cellpose borders' alone, from Cellpose's key:
	 * absent or unknown, Cellpose-SAM, the method screen's first, and a
	 * resumed run or a repeat is refused before it uses it (CpBordersReady)
	 */
	if (CellposeBranch == 0) {
		CellposeMode = "";
		if (SplitMethod == SPLIT_CPBORDERS) {
			CellposeMode = GetStoredParameter(rssLines, "CellposeModel");
			if (!CellposeKnown(CellposeMode)) CellposeMode = CPB_MODELS[0];
		}
	}
	/* A method or option FluoroMAP no longer has, named so it is refused where
	 * the config's method would be used unasked and said on the method screen
	 * (SplitRemovedWords): never read silently as By hand
	 */
	SplitRemovedWords = SplitRemovedName(rssRaw);
	rssUse = GetStoredParameter(rssLines, "SplitUseNuclei");
	if (SplitRemovedWords == "" && rssUse == "1") SplitRemovedWords = "with Nuclei-assisted borders";
	SplitNucChannel = round(SplitNumber(rssLines, "SplitNucChannel"));
	SplitNucContrast = SplitNumber(rssLines, "SplitNucContrast");
	SplitNucSplitUm = SplitNumber(rssLines, "SplitNucSplitUm");
	SplitNucMinUm2 = SplitNumber(rssLines, "SplitNucMinUm2");
	//The finder's shape settings: absent or unreadable, the default; then within bounds
	SplitNucBlurUm = SplitNumberOr(rssLines, "SplitNucBlurUm", SP_NUCREG_BLUR_UM);
	SplitNucOpen = SplitNumberOr(rssLines, "SplitNucOpen", SP_NUCREG_OPEN);
	SplitNucTrim = SplitNumberOr(rssLines, "SplitNucTrim", SP_NUCREG_TRIM);
	NfBound();
	//Absent or unreadable reads the default, 0.5; a saved 0 stays 0, None; below 0 reads 0, above the ladder its top
	SplitDimRemoval = SplitNumberOr(rssLines, "SplitDimRemoval", SP_DIMREM_DEFAULT);
	if (SplitDimRemoval < 0) SplitDimRemoval = 0;
	if (SplitDimRemoval > SP_DIMREM_HI) SplitDimRemoval = SP_DIMREM_HI;
	//Anything but 1 reads off, the default, for each of the buttons
	rssV = GetStoredParameter(rssLines, "SplitRemoveIsolated");
	SplitRemoveIsolated = 0;
	if (rssV == "1") SplitRemoveIsolated = 1;
	rssV = GetStoredParameter(rssLines, "SplitDimEdges");
	SplitDimEdges = 0;
	if (rssV == "1") SplitDimEdges = 1;
	//Absent or unknown reads Exclude objects, the default
	rssV = GetStoredParameter(rssLines, "SplitKeepNoNucleus");
	SplitKeepNoNucleus = 0;
	if (rssV == "1") SplitKeepNoNucleus = 1;
	//An absent or unknown edge choice is the default, Exclude only cut off objects
	SplitEdge = GetStoredParameter(rssLines, "SplitEdge");
	if (SplitEdge != SPLIT_EDGE_KEEP) {
		if (SplitEdge != SPLIT_EDGE_REMOVE) SplitEdge = SPLIT_EDGE_WHOLE;
	}
}

//A splitting number from the config: 0 when absent, unreadable or below 0
function SplitNumber(snLines, snKey) {
	snV = GetStoredParameter(snLines, snKey);
	snN = parseFloat(snV);
	if (isNaN(snN)) snN = 0;
	if (snN < 0) snN = 0;
	return snN;
}

//A splitting number from the config with a default: snoDef when absent or unreadable
function SplitNumberOr(snoLines, snoKey, snoDef) {
	snoV = GetStoredParameter(snoLines, snoKey);
	snoN = parseFloat(snoV);
	if (isNaN(snoN)) snoN = snoDef;
	return snoN;
}

/* The finder's settings within the bounds the preview holds them to, silently
 * (the next render shows what is used): the threshold over 0, the split and
 * the shape settings not under 0, the smallest nucleus over 0; an unchosen
 * threshold or smallest nucleus (0) is left as it is.
 */
function NfBound() {
	if (SplitNucContrast < 0) SplitNucContrast = 0;
	if (SplitNucSplitUm < 0) SplitNucSplitUm = 0;
	if (SplitNucMinUm2 < 0) SplitNucMinUm2 = 0;
	if (SplitNucBlurUm < 0) SplitNucBlurUm = 0;
	if (SplitNucOpen < 0) SplitNucOpen = 0;
	if (SplitNucTrim < 0) SplitNucTrim = 0;
}

/* The name of a splitting method FluoroMAP had and removed, from its
 * SplitMethod token, as "By shape"; "" for any other token. A config or a
 * record naming one is refused, never read as another method. BYTE-IDENTICAL
 * to Cell separation's copy (verify.sh).
 */
function SplitRemovedName(srnMethod) {
	if (srnMethod == "Shape") return "By shape";
	if (srnMethod == "Dim") return "By dim borders";
	if (srnMethod == "Membrane") return "By membrane";
	return "";
}

//The splitting method in the screen's words, for the record and the step list
function SplitMethodWords() {
	if (SplitMethod == SPLIT_NUCLEI) return "By nuclei";
	if (SplitMethod == SPLIT_NUCPATH) return "Nucleus split";
	if (SplitMethod == SPLIT_CELLPOSE) return "Cellpose";
	if (SplitMethod == SPLIT_CPBORDERS) return "Cellpose borders";
	return "By hand";
}

/* The Segmentation record's lines for the splitting step (WriteProcessingTrail),
 * in the order the operator met them: the method screen's rows - the method,
 * Cells at the image edge, Nuclei channel, No-nucleus handling - then the nucleus step's settings, then the method's own settings
 * from its search. A row is written only when it was live for the method: the
 * edge rule does not run By hand, and the nuclei lines only when the run read
 * the nuclei (NucleiRead). The rules the pass applies without asking are not
 * written. What the splitting did is the Result line (SplitResultWords).
 */
function SplitRecordLines() {
	srOut = "  Splitting touching objects\n";
	srMeth = SplitMethodWords();
	srOut = srOut + "    Method: " + srMeth + "\n";
	//Assigned first: a string-returning call may not lead a binary operator
	srEdge = SpEdgeRecordLines();
	srOut = srOut + srEdge;
	srNuc = NucleiRead();
	if (srNuc) srOut = srOut + "    Nuclei channel: Channel " + d2s(SplitNucChannel, 0) + "\n";
	srNoNucLines = SpNoNucRecordLines();
	srOut = srOut + srNoNucLines;
	if (srNuc) {
		srNucLines = SpNucRecordLines();
		srOut = srOut + srNucLines;
	}
	if (SplitMethod == SPLIT_NUCLEI) {
		srIso = "Off";
		if (SplitRemoveIsolated == 1) srIso = "On";
		srOut = srOut + "    " + SP_ISOLATED_LABEL + ": " + srIso + "\n";
		srEdges = "Off";
		if (SplitDimEdges == 1) srEdges = "On";
		srOut = srOut + "    " + SP_DIMEDGES_LABEL + ": " + srEdges + "\n";
		srDim = "None";
		if (SplitDimRemoval > 0) srDim = d2s(SplitDimRemoval, 2) + " of the way from the gaps' brightness to each object's median";
		srOut = srOut + "    Dim area removal: " + srDim + "\n";
	}
	//Cellpose borders' rule, which it applies unasked; Cellpose's own section follows the block (WriteProcessingTrail)
	if (SplitMethod == SPLIT_CPBORDERS) {
		srOut = srOut + "    Borders: drawn where Cellpose's cells meet. Each cell is grown through the thresholded mask from its own part of "
			+ "it. Every thresholded pixel is kept, and an object with no Cellpose cell is kept whole\n";
	}
	return srOut;
}

/* The One nucleus per cell row, when it was live: the run has a nucleus
 * channel and the objects are not nuclei themselves (the sheet greys it
 * otherwise). Every method removes objects through the cleanup (SpNoNucOn), By
 * nuclei in its own flood as well. Under the name the run's screen gave it,
 * No-nucleus handling on a Cellpose run. By hand records that it removed
 * only the objects with no nucleus.
 */
function SpNoNucRecordLines() {
	nrlOut = "";
	//A Cellpose run with no nuclei segmented has no such rule: its record says Nuclei: not segmented
	if (SplitMethod == SPLIT_CELLPOSE) {
		if (CellposeNucleiCh == 0) return nrlOut;
	}
	nrlChannels = SplitNucleusChannels();
	if (nrlChannels.length == 0) return nrlOut;
	if (ChannelContent[CellMaskChannel - 1] == "Nucleus") return nrlOut;
	nrlWord = "Keep objects";
	nrlOn = SpNoNucOn();
	if (nrlOn) nrlWord = "Exclude objects";
	if (nrlOn && SplitMethod == SPLIT_HAND) nrlWord = "Exclude objects with no nucleus (By hand)";
	if (nrlOn && SplitMethod == SPLIT_CPBORDERS) nrlWord = "Exclude objects with no nucleus (Cellpose borders)";
	nrlHead = "One nucleus per cell";
	if (SplitMethod == SPLIT_CELLPOSE) nrlHead = "No-nucleus handling";
	nrlOut = "    " + nrlHead + ": " + nrlWord + "\n";
	return nrlOut;
}

/* The nucleus step's three settings, at the values in force: one the step has
 * not chosen reads as the finder takes it, SP_NUC_CONTRAST_START, no split
 * and the smallest nucleus NfMinUm2 gives (SpNucleusRegions).
 */
function SpNucRecordLines() {
	nrcLevel = NfContrast();
	nrcMin = NfMinUm2();
	nrcOut = "    Smallest nucleus area: " + d2s(nrcMin, 1) + " um^2\n";
	nrcOut = nrcOut + "    Nucleus threshold: " + d2s(nrcLevel, 2) + " over the local mean\n";
	if (SplitNucSplitUm > 0) nrcOut = nrcOut + "    Nucleus split: " + d2s(SplitNucSplitUm, 2) + " um\n";
	else nrcOut = nrcOut + "    Nucleus split: none\n";
	nrcShape = NfShapeRecordLines();
	nrcOut = nrcOut + nrcShape;
	return nrcOut;
}

/* The Cells at the image edge row in the method screen's words, for a method
 * that splits: the edge rule never runs By hand (SplitMask is not called).
 */
function SpEdgeRecordLines() {
	erlOut = "";
	if (SplitMethod == SPLIT_HAND) return erlOut;
	erlAt = SplitEdgeAt();
	erlWord = SPLIT_EDGE_ITEMS[erlAt];
	//What Cellpose's cut off rule read: each cell's nucleus when nuclei were segmented, otherwise its size
	if (SplitMethod == SPLIT_CELLPOSE && SplitEdge == SPLIT_EDGE_WHOLE) {
		if (ChannelContent[CellMaskChannel - 1] != "Nucleus") {
			if (CellposeNucleiCh > 0) erlWord = erlWord + ", judged by each cell's nucleus";
			if (CellposeNucleiCh == 0) erlWord = erlWord + ", judged by size";
		}
	}
	//Cellpose borders' the same, by the nuclei the finder read (SpEdge)
	if (SplitMethod == SPLIT_CPBORDERS && SplitEdge == SPLIT_EDGE_WHOLE) {
		erlNuc = NucleiRead();
		if (erlNuc) erlWord = erlWord + ", judged by each cell's nucleus";
		if (!erlNuc) erlWord = erlWord + ", judged by size";
	}
	//Under the name its screen gave it: the nucleus path's own dropdown (NucEdgeRow)
	erlHead = SPLIT_EDGE_LABEL;
	if (NucleusPath()) erlHead = NUC_EDGE_LABEL;
	erlOut = "    " + erlHead + ": " + erlWord + "\n";
	return erlOut;
}

/* What the splitting did to the pass's objects, "; "-joined for the Result
 * line (WriteProcessingTrail): the objects split, the objects the edge rule excluded and those removed for
 * no nucleus and, under the one-nucleus rule, for more than one. Counted only
 * over objects the size gate keeps; "" when the method did none of it.
 */
function SplitResultWords() {
	srwOut = "";
	if (SplitMethod != SPLIT_HAND) srwOut = RecordCount(SplitObjectsSplit, "object split", "objects split");
	if (SplitMethod != SPLIT_HAND) {
		if (SplitEdge != SPLIT_EDGE_KEEP) {
			srwOne = RecordCount(SplitEdgeExcluded, "object at the image edge excluded", "objects at the image edge excluded");
			srwOut = srwOut + "; " + srwOne;
		}
	}
	//By nuclei's are the flood's (an object holding no seed) and the cleanup's
	srwNoNuc = -1;
	srwOn = SpNoNucOn();
	if (srwOn) {
		srwNoNuc = SplitObjectsNoNuc;
		if (SplitMethod == SPLIT_NUCLEI) srwNoNuc = srwNoNuc + SplitObjectsRemoved;
	}
	if (srwNoNuc >= 0) {
		srwOne = RecordCount(srwNoNuc, "object with no nucleus removed", "objects with no nucleus removed");
		if (srwOut != "") srwOut = srwOut + "; ";
		srwOut = srwOut + srwOne;
		if (SpOneNucleus()) {
			srwOne = RecordCount(SplitObjectsManyNuc, "object with more than one nucleus removed", "objects with more than one nucleus removed");
			srwOut = srwOut + "; " + srwOne;
		}
	}
	if (SplitMethod == SPLIT_NUCLEI) {
		if (SplitRemoveIsolated == 1) {
			srwOne = RecordCount(SplitObjectsIsolated, "isolated nucleus removed", "isolated nuclei removed");
			if (srwOut != "") srwOut = srwOut + "; ";
			srwOut = srwOut + srwOne;
		}
	}
	/* Cellpose borders: the Cellpose cells that seeded the objects, the objects
	 * holding none kept whole, and the share of the mask outside Cellpose's cells
	 * with how much of it the split gave to them, over the whole pass
	 */
	if (SplitMethod == SPLIT_CPBORDERS) {
		srwOne = RecordCount(CpBordersSeeds, "Cellpose cell seeded the objects", "Cellpose cells seeded the objects");
		srwOut = srwOut + "; " + srwOne;
		srwOne = RecordCount(CpBordersSeedless, "object with no Cellpose cell kept whole", "objects with no Cellpose cell kept whole");
		srwOut = srwOut + "; " + srwOne;
		if (CpBordersMaskPx > 0) {
			srwLeft = 100 * CpBordersLeftPx / CpBordersMaskPx;
			srwGiven = 0;
			if (CpBordersLeftPx > 0) srwGiven = 100 * CpBordersGivenPx / CpBordersLeftPx;
			srwOut = srwOut + "; " + d2s(srwLeft, 1) + "% of the thresholded mask outside Cellpose's cells, "
				+ d2s(srwGiven, 1) + "% of that given to them";
		}
	}
	return srwOut;
}

//Every count the Result line and the end-of-run window give, back to 0 (SPLIT_COUNTS_CSV)
function SplitCountsClear() {
	SplitObjectsSplit = 0;
	SplitObjectsRemoved = 0;
	SplitObjectsNoNuc = 0;
	SplitObjectsManyNuc = 0;
	SplitObjectsIsolated = 0;
	SplitEdgeExcluded = 0;
	SplitEdgeNear = 0;
	CpBordersSeeds = 0;
	CpBordersSeedless = 0;
	CpBordersMaskPx = 0;
	CpBordersLeftPx = 0;
	CpBordersGivenPx = 0;
}

/* The counts of the image just saved, as its row: scfAt its place on the image
 * list, NA where SplitResultWords gives no such count. The first row starts the
 * CSV (BuildManifest deletes a previous run's), so By hand with no cleanup,
 * which counts nothing, writes none. An image served again after a crash has
 * two rows, and its last stands.
 */
function SplitCountsFlush(scfAt) {
	scfNucOn = SpNoNucOn();
	if (SplitMethod == SPLIT_HAND) {
		if (!scfNucOn) return;
	}
	scfSplit = "NA";
	scfEdge = "NA,NA";
	if (SplitMethod != SPLIT_HAND) {
		scfSplit = d2s(SplitObjectsSplit, 0);
		if (SplitEdge != SPLIT_EDGE_KEEP) scfEdge = d2s(SplitEdgeExcluded, 0) + "," + d2s(SplitEdgeNear, 0);
	}
	//By nuclei's flood and the cleanup, added as SplitResultWords adds them
	scfNoNuc = "NA";
	scfMany = "NA";
	if (scfNucOn) {
		scfNoNucN = SplitObjectsNoNuc;
		if (SplitMethod == SPLIT_NUCLEI) scfNoNucN = scfNoNucN + SplitObjectsRemoved;
		scfNoNuc = d2s(scfNoNucN, 0);
		if (SpOneNucleus()) scfMany = d2s(SplitObjectsManyNuc, 0);
	}
	scfIsolated = "NA";
	if (SplitMethod == SPLIT_NUCLEI) {
		if (SplitRemoveIsolated == 1) scfIsolated = d2s(SplitObjectsIsolated, 0);
	}
	scfBorders = "NA,NA,NA,NA,NA";
	if (SplitMethod == SPLIT_CPBORDERS) scfBorders = d2s(CpBordersSeeds, 0) + "," + d2s(CpBordersSeedless, 0) + "," + d2s(CpBordersMaskPx, 0) + ","
		+ d2s(CpBordersLeftPx, 0) + "," + d2s(CpBordersGivenPx, 0);
	//Assigned first: a string-returning call may not lead a binary operator
	scfCondition = CsvSafe(substring(ConditionFolder, 0, lengthOf(ConditionFolder) - 1));
	scfName = CsvSafe(ImageName);
	EnsureDocCsvHeader(SPLIT_COUNTS_CSV, SPLIT_COUNTS_HEAD);
	AppendDocRow(SPLIT_COUNTS_CSV, d2s(scfAt, 0) + "," + scfCondition + "," + scfName + "," + scfSplit + "," + scfEdge + "," + scfNoNuc + ","
		+ scfMany + "," + scfIsolated + "," + scfBorders);
}

/* The run's counts: the rows of every image processed, this session's and an
 * earlier one's, put where the session kept its own. An image processed with no
 * row (a run an earlier FluoroMAP began, or the CSV deleted) is counted in
 * SplitCountsMissing. With no CSV at all nothing was counted, and nothing here
 * changes.
 */
function SplitCountsTotal() {
	sctRows = newArray(0);
	sctPath = DocFile(SPLIT_COUNTS_CSV);
	if (File.exists(sctPath)) {
		sctRows = split(File.openAsString(sctPath), "\n\r");
		SplitCountsClear();
	}
	//The row that stands for each image on the list, 0 none: row 0 is the header
	sctOf = newArray(RelPaths.length);
	sctHead = split(SPLIT_COUNTS_HEAD, ",");
	for (sctI = 1; sctI < sctRows.length; sctI++) {
		sctF = split(sctRows[sctI], ",");
		//A row a stopped write cut short
		if (sctF.length != sctHead.length) continue;
		sctAt = parseInt(sctF[0]);
		if (isNaN(sctAt)) continue;
		if (sctAt < 0 || sctAt >= RelPaths.length) continue;
		sctOf[sctAt] = sctI;
	}
	SplitCountsMissing = 0;
	for (sctI = 0; sctI < RelPaths.length; sctI++) {
		if (Analyzed[sctI] != 1) continue;
		sctAt = sctOf[sctI];
		if (sctAt == 0) {
			SplitCountsMissing++;
			continue;
		}
		sctF = split(sctRows[sctAt], ",");
		SplitObjectsSplit = SplitObjectsSplit + SplitCountIn(sctF[3]);
		SplitEdgeExcluded = SplitEdgeExcluded + SplitCountIn(sctF[4]);
		SplitEdgeNear = SplitEdgeNear + SplitCountIn(sctF[5]);
		//The flood's are in it already (SplitCountsFlush), so SplitObjectsRemoved stays 0
		SplitObjectsNoNuc = SplitObjectsNoNuc + SplitCountIn(sctF[6]);
		SplitObjectsManyNuc = SplitObjectsManyNuc + SplitCountIn(sctF[7]);
		SplitObjectsIsolated = SplitObjectsIsolated + SplitCountIn(sctF[8]);
		CpBordersSeeds = CpBordersSeeds + SplitCountIn(sctF[9]);
		CpBordersSeedless = CpBordersSeedless + SplitCountIn(sctF[10]);
		CpBordersMaskPx = CpBordersMaskPx + SplitCountIn(sctF[11]);
		CpBordersLeftPx = CpBordersLeftPx + SplitCountIn(sctF[12]);
		CpBordersGivenPx = CpBordersGivenPx + SplitCountIn(sctF[13]);
	}
}

//A count as SPLIT_COUNTS_CSV holds it, 0 for NA
function SplitCountIn(sciText) {
	sciN = parseInt(sciText);
	if (isNaN(sciN)) return 0;
	return sciN;
}

/* ---- the run-time step ---- */

/* The pass's split of "CellArea", after the thresholding and before the size
 * gate (FileOpener): the size cutoff in pixels by the mask's own calibration,
 * as the gate takes it, so a piece under it is merged rather than dropped, but
 * for a nucleus's piece whose neighbours all hold one, which the gate takes.
 * Returns "" or why the image leaves the run (a nucleus channel it lacks).
 */
function SplitInPass() {
	sipNeedNuc = SpNoNucOn();
	if (SplitMethod == SPLIT_NUCLEI) sipNeedNuc = true;
	if (SplitMethod == SPLIT_CELLPOSE) {
		if (CellposeNucleiCh > 0) sipNeedNuc = true;
	}
	//Cellpose borders needs the nucleus channel only when it reads nuclei
	if (SplitMethod == SPLIT_CPBORDERS) {
		if (NucleiRead()) sipNeedNuc = true;
	}
	if (sipNeedNuc) {
		if (channelPosition[SplitNucChannel - 1] < 1) {
			sipWhy = "Channels absent: Nucleus(Ch" + d2s(SplitNucChannel, 0) + ")";
			return sipWhy;
		}
	}
	selectImage("CellArea");
	getPixelSize(sipUnit, sipPw, sipPh);
	sipArea = sipPw * sipPh;
	if (sipArea <= 0) sipArea = 1;
	CellSize = round(CellSizeUm2 / sipArea);
	if (CellSize < 1) CellSize = 1;
	SpCacheClear();
	SpIsolatedLast = 0;
	CpBordersInPass = 1;
	sipOut = SplitMask("CellArea", false);
	CpBordersInPass = 0;
	sipF = split(sipOut, "|");
	SplitObjectsIsolated = SplitObjectsIsolated + SpIsolatedLast;
	SplitObjectsSplit = SplitObjectsSplit + parseInt(sipF[3]);
	SplitObjectsRemoved = SplitObjectsRemoved + parseInt(sipF[6]);
	SplitObjectsJoined = SplitObjectsJoined + parseInt(sipF[7]);
	if (sipF.length > 8) SplitObjectsEdgeCells = SplitObjectsEdgeCells + parseInt(sipF[8]);
	//Cellpose borders' own fields (Seeded split.groovy's cellpose-change)
	if (SplitMethod == SPLIT_CPBORDERS) {
		if (sipF.length > 12) {
			CpBordersSeeds = CpBordersSeeds + parseInt(sipF[4]);
			CpBordersSeedless = CpBordersSeedless + parseInt(sipF[9]);
			CpBordersMaskPx = CpBordersMaskPx + parseInt(sipF[10]);
			CpBordersLeftPx = CpBordersLeftPx + parseInt(sipF[11]);
			CpBordersGivenPx = CpBordersGivenPx + parseInt(sipF[12]);
		}
	}
	spNoNucN = SpNoNucRemoved(SpNoNucAnswer);
	SplitObjectsNoNuc = SplitObjectsNoNuc + spNoNucN;
	spManyN = SpManyNucRemoved(SpNoNucAnswer);
	SplitObjectsManyNuc = SplitObjectsManyNuc + spManyN;
	SpEdgeRowsOf(SpEdgeAnswer, sipPw, ImageName);
	return "";
}

/* One image's cells at the image edge from the helper's answer erAns, in
 * Cells at the image edge.csv's columns, held in SplitEdgeRows until the image
 * is saved (SpEdgeRowsFlush), so an image served again after a crash is not
 * listed twice; the counts go to the pass's totals.
 */
function SpEdgeRowsOf(erAns, erPw, erName) {
	SplitEdgeRows = "";
	if (erAns == "") return;
	erF = split(erAns, "|");
	if (erF.length < 5) return;
	SplitEdgeTouching = SplitEdgeTouching + parseInt(erF[1]);
	SplitEdgeExcluded = SplitEdgeExcluded + parseInt(erF[3]);
	SplitEdgeNear = SplitEdgeNear + parseInt(erF[4]);
	//split() drops an empty last field: no rows
	if (erF.length < 6) return;
	erRows = split(erF[5], ";");
	erFile = CsvSafe(erName);
	erCond = CsvSafe(substring(ConditionFolder, 0, lengthOf(ConditionFolder) - 1));
	for (erI = 0; erI < erRows.length; erI++) {
		erC = split(erRows[erI], ",");
		if (erC.length < 7) continue;
		erOutcome = "Kept";
		if (erC[3] == "E") erOutcome = "Excluded";
		erWhy = SpEdgeReason(erC[4]);
		erD = parseInt(erC[5]);
		erDist = "";
		if (erD >= 0) erDist = d2s(erD * erPw, 2);
		erNear = "No";
		if (erC[6] == "1") erNear = "Yes";
		erArea = parseInt(erC[2]) * erPw * erPw;
		erRow = erFile + "," + erCond + "," + erC[0] + "," + erC[1] + "," + d2s(erArea, 1) + "," + erOutcome + "," + erWhy + "," + erDist + "," + erNear;
		if (SplitEdgeRows != "") SplitEdgeRows = SplitEdgeRows + "\n";
		SplitEdgeRows = SplitEdgeRows + erRow;
	}
}

//A reason code from the helper's edge rows, in the CSV's words
function SpEdgeReason(rcCode) {
	rcOut = rcCode;
	if (rcCode == "ok") rcOut = "Only touches the edge";
	if (rcCode == "none") rcOut = "No nucleus in the image";
	if (rcCode == "cut") rcOut = "Its nucleus is cut by the edge";
	if (rcCode == "close") rcOut = "Its nucleus is within the margin of the edge";
	if (rcCode == "share") rcOut = "Too much of its outline is the edge";
	if (rcCode == "small") rcOut = "Smaller than a whole cell";
	if (rcCode == "touch") rcOut = "Touches the edge";
	return rcOut;
}

/* The rows SpEdgeRowsOf held, written once their image is saved. The CSV is
 * started by the first row (BuildManifest deletes a previous run's), so a run
 * that never splits, or never meets the edge, writes none.
 */
function SpEdgeRowsFlush() {
	if (SplitEdgeRows != "") {
		EnsureDocCsvHeader(SP_EDGE_CSV, SP_EDGE_CSV_HEAD);
		AppendDocRow(SP_EDGE_CSV, SplitEdgeRows);
	}
	SplitEdgeRows = "";
}

/* Splits the 0/255 mask smMask in place by the method and settings in force,
 * from "Original Image" (a series max-projected over time, as its mask was),
 * merging pieces under CellSize pixels into a neighbour. smKeep keeps the
 * landscapes for the next call on the same field (the search, whose field
 * holds one mask and many candidates); the pass closes them. Leaves smMask
 * current and returns the helper's answer.
 *
 * ONE FUNCTION FOR THE SEARCH AND THE PASS, so a split judged is the split
 * saved: the landscapes are built by SpLandscape alone, keyed on every number
 * they are built from, and the helper does the rest.
 */
function SplitMask(smMask, smKeep) {
	selectImage(smMask);
	run("Select None");
	getPixelSize(smUnit, smPw, smPh);
	if (smPw <= 0) smPw = 1;
	/* The nucleus path's mask was split by the finder that made it
	 * (NucleusMask): the edge rule alone, the answer in the split's fields, the
	 * nuclei parted in the fourth
	 */
	if (SplitMethod == SPLIT_NUCPATH) {
		SpEdgeAnswer = "";
		if (SpEdgeOn == 1) SpEdgeAnswer = SpEdge(smMask, smPw);
		SpNoNucAnswer = "";
		if (!smKeep) SpCacheClear();
		selectImage(smMask);
		run("Select None");
		return "OK|0|0|" + d2s(NucMaskSplit, 0) + "|0|0|0|0";
	}
	/* Cellpose's mask came parted (CellposeMask): the edge rule, which for an
	 * object that is not a nucleus reads each cell's nucleus when the nuclei
	 * were segmented and otherwise its size (SpEdge), then the no-nucleus rule
	 */
	if (SplitMethod == SPLIT_CELLPOSE) {
		SpEdgeAnswer = "";
		if (SpEdgeOn == 1) SpEdgeAnswer = SpEdge(smMask, smPw);
		SpNoNucAnswer = "";
		if (SpEdgeOn == 1) SpNoNucAnswer = SpNoNuc(smMask, smPw);
		if (isOpen(CELLPOSE_NUC_LABELS)) {
			selectImage(CELLPOSE_NUC_LABELS);
			close();
		}
		if (!smKeep) SpCacheClear();
		selectImage(smMask);
		run("Select None");
		return "OK|0|0|0|0|0|0|0";
	}
	smMode = "";
	smLandT = "";
	smSeedT = "";
	smProm = 0;
	smKeepNo = 0;
	smSplitKey = "";
	smHit = false;
	//The split's arguments past the lines: By nuclei's edge cells' distance and its flood's
	smNucArgs = "";
	//By nuclei floods Dim or bright borders, propagate (SP_CHANGE_BLUR_UM)
	if (SplitMethod == SPLIT_NUCLEI) {
		smMode = "nuclei-change";
		smSeedT = SpNucleusRegions(smPw);
		/* THE PASS CLOSES WHAT IT READS NO MORE: the nucleus landscapes, once
		 * the nuclei are found (SpNucReg holds them), and the noise landscape
		 * once its width is measured (SpNoiseByCh holds it), so neither, nor
		 * its Undo copy, is held through the split. A later reader makes one
		 * again, the same pixels (SpLandscape). The search keeps them
		 * (smKeep), for its next render.
		 */
		if (!smKeep) {
			SpCloseNamed("SpNucRegBlur");
			SpCloseNamed("SpNucRegLand");
		}
		//Remove isolated nuclei: off the mask as the thresholding left it, before anything reads the nuclei
		if (SplitRemoveIsolated == 1) smSeedT = SpIsolatedNuclei(smMask, smSeedT, smPw);
		/* THE SPLIT KEPT FOR THE PREVIEW'S RENDERS (smKeep, SpPaneRender): on one
		 * field they differ only in the dim area removal, which runs after it,
		 * so the field is joined, split and filled once and each render starts
		 * from a copy ("SpNucSplit", until SpCacheClear).
		 */
		if (smKeep) {
			//The mask's own size and mean too: a different mask never reads this split
			selectImage(smMask);
			run("Select None");
			smSplitKey = d2s(CellSize, 0) + "|" + d2s(CellMaskChannel, 0) + "|" + d2s(SplitKeepNoNucleus, 0)
				+ "|" + d2s(smPw, 9) + "|" + d2s(getWidth(), 0) + "x" + d2s(getHeight(), 0) + "|" + d2s(getValue("Mean"), 9)
				+ "|" + SpCachedKey(smSeedT);
			smHit = SpCacheHas("SpNucSplit", smSplitKey);
		}
		//The nuclei a cytoplasmic stain leaves as holes, made part of their cells before the split
		if (!smHit) SpNucleiJoin(smMask, smSeedT, smPw);
		smLandT = SpLandscape(CellMaskChannel, SP_CHANGE_BLUR_UM / smPw, "SpCellChange");
		smKeepNo = SplitKeepNoNucleus;
		//The edge cells (SP_EDGECELL_NW): seeds in noise widths, at least SP_EDGECELL_FAR nucleus radii from every nucleus
		smNW = SpNoiseOf(CellMaskChannel);
		if (!smKeep) SpCloseNamed("SpNoiseRaw");
		smProm = SP_EDGECELL_NW * smNW;
		smFarPx = SpNucRadPx;
		if (!(smFarPx > 0)) {
			smMinUm2 = NfMinUm2();
			smFarPx = sqrt(4 * smMinUm2 / PI) / smPw;
		}
		/* The edge cells' distance, the noise width, lambda so one nucleus radius
		 * of walking costs SP_CHANGE_KAPPA, the reach's lambda at SP_CHANGE_REACH,
		 * and the width a region must have to take the reach's labels,
		 * SP_CHANGE_LOBE radii
		 */
		smNucArgs = "|" + String.format("%a", SP_EDGECELL_FAR * smFarPx) + "|" + String.format("%a", smNW) + "|" + String.format("%a", pow(SP_CHANGE_KAPPA / smFarPx, 2))
			+ "|" + String.format("%a", pow(SP_CHANGE_REACH / smFarPx, 2)) + "|" + String.format("%a", SP_CHANGE_LOBE * smFarPx);
	}
	/* CELLPOSE BORDERS: Cellpose's cells on the field ("SpCpLabels", kept for
	 * the field's renders, CpBordersLabels) seed the split of the thresholded
	 * mask, which alone decides the extent (Seeded split.groovy's
	 * cellpose-change): each cell cut to the mask's objects with their holes
	 * filled, then By nuclei's flood, propagate on the same landscape, with
	 * lambda scaled to the cells' own median radius, which the helper measures
	 * on them, so it needs no nucleus. No edge cells and no reach: Cellpose
	 * outlines a cell the frame cuts. An object holding no cell is kept whole,
	 * for the rules after to judge. With nuclei read, the nucleus join first,
	 * as By nuclei's: a nucleus the stain leaves as a hole or bay is its
	 * cell's before the cut. None of By nuclei's three settings runs.
	 */
	if (SplitMethod == SPLIT_CPBORDERS) {
		smMode = "cellpose-change";
		smSeedT = CpBordersLabels(smKeep);
		smNucRead = NucleiRead();
		smNucT = "";
		if (smNucRead) {
			smNucT = SpNucleusRegions(smPw);
			if (!smKeep) {
				SpCloseNamed("SpNucRegBlur");
				SpCloseNamed("SpNucRegLand");
			}
		}
		if (smKeep) {
			selectImage(smMask);
			run("Select None");
			smSplitKey = "cpb|" + d2s(CellSize, 0) + "|" + d2s(CellMaskChannel, 0)
				+ "|" + d2s(smPw, 9) + "|" + d2s(getWidth(), 0) + "x" + d2s(getHeight(), 0) + "|" + d2s(getValue("Mean"), 9)
				+ "|" + SpCachedKey(smSeedT);
			if (smNucRead) smSplitKey = smSplitKey + "|" + SpCachedKey(smNucT);
			smHit = SpCacheHas("SpNucSplit", smSplitKey);
		}
		if (smNucRead) {
			if (!smHit) SpNucleiJoin(smMask, smNucT, smPw);
		}
		smLandT = SpLandscape(CellMaskChannel, SP_CHANGE_BLUR_UM / smPw, "SpCellChange");
		smKeepNo = 1;
		smNW = SpNoiseOf(CellMaskChannel);
		if (!smKeep) SpCloseNamed("SpNoiseRaw");
		smProm = 0;
		//No edge cells' distance, the noise width, the kappa the helper scales lambda by, no reach
		smNucArgs = "|0|" + String.format("%a", smNW) + "|" + String.format("%a", SP_CHANGE_KAPPA) + "|0|0";
	}
	if (smMode == "") exit("No method was set for splitting touching objects. This is a bug in FluoroMAP, not in your settings.");
	smLand = 0;
	if (smLandT != "") {
		selectImage(smLandT);
		smLand = getImageID();
	}
	smSeed = 0;
	if (smSeedT != "") {
		selectImage(smSeedT);
		smSeed = getImageID();
	}
	selectImage(smMask);
	run("Select None");
	smId = getImageID();
	if (smHit) {
		imageCalculator("Copy", smMask, "SpNucSplit");
		smOut = SpNucSplitOut;
	} else {
		smArgs = "split|" + d2s(smId, 0) + "|" + smMode + "|" + d2s(smLand, 0) + "|" + d2s(smSeed, 0) + "|"
			+ String.format("%a", smProm) + "|" + d2s(CellSize, 0) + "|" + d2s(smKeepNo, 0) + "|0" + smNucArgs;
		smOut = SplitCall(smArgs);
		/* EVERY HOLE OF ONE CELL FILLED, before the edge. The
		 * thresholding's hole fill judges each hole whole against the background,
		 * so an interior under its cut stays a hole inside the cell;
		 * split, a hole bordered by one piece is that cell's, and a gap between
		 * cells, bordered by two or more, stays empty (SpFillObjects). By nuclei
		 * leaves a large hole as dark as the gaps empty too (SP_HOLE_DARK,
		 * SP_HOLE_BIG).
		 */
		SpFillObjects(smMask);
		if (smSplitKey != "") {
			SpCloseNamed("SpNucSplit");
			selectImage(smMask);
			run("Select None");
			run("Duplicate...", "title=SpNucSplit");
			SpCacheSet("SpNucSplit", smSplitKey);
			SpNucSplitOut = smOut;
			selectImage(smMask);
			run("Select None");
		}
	}
	//Neighbors meet at dim edges: everything after this reads the cells it redrew
	if (SplitMethod == SPLIT_NUCLEI) {
		if (SplitDimEdges == 1) SpDimEdges(smMask, smSeedT, smPw);
	}
	/* By nuclei's dim area removal, on each filled cell the edge kept, before
	 * the cleanup. After the edge rule: a cell cut
	 * off by the frame whose part at the frame is dim would lose that part and
	 * reach the rule as a cell away from the edge, kept cut off. Its gaps are
	 * read off the mask as it was before the edge rule ("SpDimGaps"): the cells
	 * the rule takes out are not gaps, and read as gaps they raised every cell's
	 * level (BBBC020 at 0.6, F1 0.829 to 0.802).
	 */
	smDimOn = false;
	if (SplitMethod == SPLIT_NUCLEI) {
		if (SplitDimRemoval > 0) smDimOn = true;
	}
	if (smDimOn) {
		SpCloseNamed("SpDimGaps");
		selectImage(smMask);
		run("Select None");
		run("Duplicate...", "title=SpDimGaps");
		selectImage(smMask);
		run("Select None");
	}
	//The cells at the image edge, judged on the split before any image is closed
	SpEdgeAnswer = "";
	if (SpEdgeOn == 1) SpEdgeAnswer = SpEdge(smMask, smPw);
	if (smDimOn) {
		SpDimRemove(smMask, smSeedT, smPw, "SpDimGaps");
		SpCloseNamed("SpDimGaps");
	}
	//Then the nucleus cleanup, last, on the objects as they leave: after the split, its merges, its borders and the edge
	SpNoNucAnswer = "";
	if (SpEdgeOn == 1) SpNoNucAnswer = SpNoNuc(smMask, smPw);
	/* On the search's panels, the nuclei the split read, tinted under the
	 * objects' outlines (to see that the right objects seed
	 * the cells). The pass draws nothing.
	 */
	if (SpEdgeDraw == 1) {
		if (SplitMethod == SPLIT_NUCLEI) SpNucDraw(smMask, smPw);
		if (SplitMethod == SPLIT_CPBORDERS) {
			if (NucleiRead()) SpNucDraw(smMask, smPw);
		}
	}
	if (!smKeep) SpCacheClear();
	selectImage(smMask);
	run("Select None");
	return smOut;
}

/* BY NUCLEI: A CELL IS ITS NUCLEUS TOO. A cytoplasmic
 * stain leaves its nucleus dark, so the thresholding makes the nucleus a hole,
 * or a bay where the cytoplasm round it is thin, and that hole shapes the
 * objects before any later fill can: a thin ring falls under the size cutoff
 * and is merged away, a broken one parts into crescents, a nucleus in a bay is
 * owned by no piece. So before the split each nucleus the mask surrounds is
 * added to njMask, with the dark rim between it and its cell:
 *
 *   1. JOINED: a nucleus of njNucT (the finder's regions, labelled) whose rim
 *      lies at least NUC_JOIN_SHARE within NUC_JOIN_REACH nucleus radii of the
 *      mask (SpNucRadPx, the field's typical radius as the finder measured
 *      it). A nucleus in its cell's hole or bay is wrapped round, most of its
 *      rim near; a round nucleus merely against a cell's straight side has a
 *      third of its rim within half a radius of it (acos(1 - 0.5) / pi), and
 *      stays out. Within a whole radius that share is exactly a half, which is
 *      why the reach is half. The rim here is the nuclei less themselves
 *      shrunk by a pixel, judged as 8-connected pieces, so touching nuclei are
 *      judged together.
 *   2. EACH NUCLEUS'S RIM, MEASURED: g, the widest distance to the mask
 *      among its own rim pixels within the reach, the gap the join counted.
 *      This rim is each label's own (SpNjBridge: a pixel of the label with a
 *      4-neighbour outside it, or on the frame), so touching nuclei each get
 *      their own g.
 *      Measured per nucleus, not per field (a fixed grow is a guess;
 *      a field's median gap leaves real nuclei with a wider dark rim
 *      unbridged, objects of their own inside their cells' rings).
 *   3. BRIDGED: every pixel whose distance to that nucleus plus its distance
 *      to the mask is at most its g, plus a pixel for the rounding: the
 *      pixels on the short paths across its rim, and nothing outward, nor
 *      across a bay's open mouth, which lies beyond the reach (SpNjBridge).
 *   4. A hole of the mask that the joined nuclei and the bridge cover at
 *      least half of is filled: it is a nucleus's own hole, and the rest of it
 *      a rim wider than g. A hole they cover less of is background the cells
 *      enclose, and stays: filling every hole a joined nucleus reached filled
 *      whole lakes of BBBC020's background (127,000 px of it on 25 fields).
 *   5. Only the additions that touch the mask go into it: a nucleus the
 *      bridge left floating in a dark centre stays out rather than becoming
 *      an object of its own. Then the size cutoff (CellSize). With no nucleus
 *      joined, nothing runs past step 1 and the mask is left as it was, specks
 *      under the cutoff included: the pass's size gate takes them after the
 *      split.
 *
 * Distances are ImageJ's exact Euclidean map (SpDistanceTo). Leaves njMask
 * current, with no selection.
 */
function SpNucleiJoin(njMask, njNucT, njPw) {
	selectImage(njNucT);
	run("Select None");
	run("Duplicate...", "title=SpNjNuc");
	setThreshold(1, 65535, "raw");
	run("Convert to Mask");
	run("Grays");
	getRawStatistics(njN, njMean, njMin, njMax);
	if (njMax == 0) {
		close("SpNjNuc");
		selectImage(njMask);
		run("Select None");
		return;
	}
	njR = SpNucRadPx;
	if (!(njR > 0)) njR = sqrt(NfMinUm2() / PI) / njPw;
	njReach = NUC_JOIN_REACH * njR;
	//Each pixel's distance to the mask, 0 on it
	SpDistanceTo(njMask, "SpNjToMask");
	//1. Within the reach of the mask
	selectWindow("SpNjToMask");
	run("Duplicate...", "title=SpNjNear");
	setThreshold(0, njReach, "raw");
	run("Convert to Mask");
	run("Grays");
	njNear = getImageID();
	//Each nucleus's rim: the nucleus less itself shrunk by a pixel
	selectWindow("SpNjNuc");
	run("Duplicate...", "title=SpNjCore");
	run("Minimum...", "radius=1");
	imageCalculator("Subtract create", "SpNjNuc", "SpNjCore");
	close("SpNjCore");
	selectWindow("Result of SpNjNuc");
	rename("SpNjRim");
	njLab = SeedTableCall("label|0|8");
	selectWindow("SpNjRim");
	njRen = SeedTableCall("share|0|" + d2s(njNear, 0) + "|" + String.format("%a", 255) + "|" + String.format("%a", NUC_JOIN_SHARE));
	SeedTableDone();
	run("Grays");
	close("SpNjNear");
	//The joined nuclei whole, from their kept rims; the seeded table reads a 16-bit seed
	selectWindow("SpNjRim");
	run("Duplicate...", "title=SpNjSeed");
	run("16-bit");
	njSeed = getImageID();
	selectWindow("SpNjNuc");
	njLab = SeedTableCall("label|" + d2s(njSeed, 0) + "|8");
	selectWindow("SpNjNuc");
	njRen = SeedTableCall("render|0|" + String.format("%a", 255));
	SeedTableDone();
	run("Grays");
	close("SpNjSeed");
	getRawStatistics(njN, njMean, njMin, njMax);
	if (njMax == 0) {
		close("SpNjRim");
		close("SpNjToMask");
		close("SpNjNuc");
		selectImage(njMask);
		run("Select None");
		return;
	}
	close("SpNjRim");
	//2-3. Each joined nucleus bridged across its own rim (SpNjBridge)
	SpNjBridge(njNucT, "SpNjNuc", "SpNjToMask", njReach);
	close("SpNjToMask");
	//4. The holes of the mask the joined nuclei and the bridge cover at least half of
	imageCalculator("OR", "SpNjBetween", "SpNjNuc");
	close("SpNjNuc");
	selectWindow("SpNjBetween");
	njCover = getImageID();
	selectImage(njMask);
	run("Select None");
	run("Duplicate...", "title=SpNjHoles");
	run("Fill Holes");
	imageCalculator("Subtract", "SpNjHoles", njMask);
	selectWindow("SpNjHoles");
	njLab = SeedTableCall("label|0|8");
	selectWindow("SpNjHoles");
	njRen = SeedTableCall("share|0|" + d2s(njCover, 0) + "|" + String.format("%a", 255) + "|" + String.format("%a", 0.5));
	SeedTableDone();
	run("Grays");
	/* 5. ONLY WHAT REACHES THE CELL (a nucleus in a dark
	 * centre wider than the bridge comes out as an object of its own inside its
	 * cell's ring). The additions are kept where they touch the mask, grown a
	 * pixel; a nucleus they leave unconnected stays out of the mask, as it was
	 * before the join, and the dark centre is the thresholding's to fill.
	 */
	imageCalculator("OR", "SpNjBetween", "SpNjHoles");
	close("SpNjHoles");
	selectImage(njMask);
	run("Select None");
	run("Duplicate...", "title=SpNjReach");
	run("Maximum...", "radius=1");
	run("16-bit");
	njReachId = getImageID();
	selectWindow("SpNjBetween");
	njLab = SeedTableCall("label|" + d2s(njReachId, 0) + "|8");
	selectWindow("SpNjBetween");
	njRen = SeedTableCall("render|0|" + String.format("%a", 255));
	SeedTableDone();
	run("Grays");
	close("SpNjReach");
	imageCalculator("OR", njMask, "SpNjBetween");
	close("SpNjBetween");
	//The size cutoff: a nucleus that joined no cell goes
	selectImage(njMask);
	run("Select None");
	if (CellSize > 1) njKept = SizeGate(d2s(CellSize, 0), "Infinity", 8);
	selectImage(njMask);
	run("Select None");
}

/* "SpNjBetween", 0/255: the joined nuclei (bjJoined, 0/255) and each one's
 * bridge to the mask. For each nucleus of the labels bjLabT the joined image
 * marks, g is the widest of its rim pixels' distances to the mask (bjDist,
 * SpDistanceTo's map) that lie within bjReach; every pixel whose distance to
 * that nucleus plus its distance to the mask is at most g + 1 is marked. Each
 * nucleus is measured in a box round it reaching g + 2 past it. A script, as
 * a loop over the nuclei in the macro language would be too slow for a
 * Smart settings render; its failure stops the macro [rulebook].
 */
function SpNjBridge(bjLabT, bjJoined, bjDist, bjReach) {
	selectImage(bjLabT);
	bjLab = getImageID();
	selectWindow(bjJoined);
	bjJ = getImageID();
	selectWindow(bjDist);
	bjD = getImageID();
	bjJS = "(function() { try {"
		+ " var WM = Packages.ij.WindowManager;"
		+ " var lab = WM.getImage(" + d2s(bjLab, 0) + ").getProcessor();"
		+ " var jp = WM.getImage(" + d2s(bjJ, 0) + ").getProcessor().getPixels();"
		+ " var dp = WM.getImage(" + d2s(bjD, 0) + ").getProcessor().getPixels();"
		+ " var reach = " + d2s(bjReach, 6) + ";"
		+ " var w = lab.getWidth(), h = lab.getHeight(); var lp = lab.getPixels();"
		+ " var op = new Packages.ij.process.ByteProcessor(w, h); var out = op.getPixels();"
		+ " var box = {};"
		+ " for (var y = 0; y < h; y++) for (var x = 0; x < w; x++) {"
		+ "  var i = y * w + x; if (jp[i] == 0) continue;"
		+ "  out[i] = -1; var v = lp[i] & 0xffff; if (v == 0) continue;"
		+ "  var b = box[v]; if (b == null) { b = {x0: x, y0: y, x1: x, y1: y, g: 0}; box[v] = b; }"
		+ "  if (x < b.x0) b.x0 = x; if (x > b.x1) b.x1 = x; if (y < b.y0) b.y0 = y; if (y > b.y1) b.y1 = y;"
		+ "  var rim = (x == 0 || y == 0 || x == w - 1 || y == h - 1);"
		+ "  if (!rim) rim = (jp[i - 1] == 0 || (lp[i - 1] & 0xffff) != v || jp[i + 1] == 0 || (lp[i + 1] & 0xffff) != v"
		+ "   || jp[i - w] == 0 || (lp[i - w] & 0xffff) != v || jp[i + w] == 0 || (lp[i + w] & 0xffff) != v);"
		+ "  if (rim) { var d = dp[i]; if (d > 0.5 && d <= reach && d > b.g) b.g = d; }"
		+ " }"
		+ " var EDM = Packages.ij.plugin.filter.EDM; var k = 0;"
		+ " for (var key in box) {"
		+ "  var b = box[key]; var v = parseInt(key); var g = b.g; k++;"
		+ "  if (g <= 0) continue;"
		+ "  var m = Math.ceil(g + 2);"
		+ "  var bx0 = Math.max(0, b.x0 - m), by0 = Math.max(0, b.y0 - m);"
		+ "  var bx1 = Math.min(w - 1, b.x1 + m), by1 = Math.min(h - 1, b.y1 + m);"
		+ "  var bw = bx1 - bx0 + 1, bh = by1 - by0 + 1;"
		+ "  var bp = new Packages.ij.process.ByteProcessor(bw, bh); var bpx = bp.getPixels();"
		+ "  for (var yy = 0; yy < bh; yy++) for (var xx = 0; xx < bw; xx++) {"
		+ "   var gi = (by0 + yy) * w + bx0 + xx;"
		+ "   bpx[yy * bw + xx] = (jp[gi] != 0 && (lp[gi] & 0xffff) == v) ? 0 : -1;"
		+ "  }"
		+ "  var ep = new EDM().makeFloatEDM(bp, 0, false).getPixels();"
		+ "  for (var yy = 0; yy < bh; yy++) for (var xx = 0; xx < bw; xx++) {"
		+ "   var gi = (by0 + yy) * w + bx0 + xx;"
		+ "   if (ep[yy * bw + xx] + dp[gi] <= g + 1) out[gi] = -1;"
		+ "  }"
		+ " }"
		+ " var imp = new Packages.ij.ImagePlus('SpNjBetween', op); imp.show(); return 'OK|' + k;"
		+ " } catch (err) { return 'ERROR|' + err; } })();";
	bjOut = eval("script", bjJS);
	if (!startsWith(bjOut, "OK|")) exit("The nuclei's bridges failed:\n" + bjOut);
	selectWindow("SpNjBetween");
	run("Select None");
}

/* A 32-bit map, titled edTitle, of each pixel's distance in pixels to the
 * nearest foreground pixel of the 0/255 image edSrc, 0 on it: ImageJ's
 * EDM.makeFloatEDM on an inverted copy, exact and Euclidean, which no Binary
 * Options setting changes (the Distance Map command's output type does).
 * The script's failure stops the macro rather than returning "" [rulebook].
 */
function SpDistanceTo(edSrc, edTitle) {
	selectImage(edSrc);
	run("Select None");
	edId = getImageID();
	edJS = "(function() { try {"
		+ " var imp = Packages.ij.WindowManager.getImage(" + d2s(edId, 0) + ");"
		+ " var ip = imp.getProcessor().duplicate(); ip.invert();"
		+ " var fp = new Packages.ij.plugin.filter.EDM().makeFloatEDM(ip, 0, false);"
		+ " var out = new Packages.ij.ImagePlus('" + edTitle + "', fp);"
		+ " out.setCalibration(imp.getCalibration()); out.show(); return 'OK';"
		+ " } catch (e) { return 'ERROR|' + e; } })();";
	edOut = eval("script", edJS);
	if (edOut != "OK") exit("The distance map failed:\n" + edOut);
	selectWindow(edTitle);
	run("Select None");
}

/* NEIGHBORS MEET AT DIM EDGES (SplitDimEdges) on the split, filled mask deMask:
 * each pair of neighbors floods the ground between them from bright to dim on
 * the thresholding channel's 2*sqrt landscape, a nucleus of deNucT never given
 * away (Seeded split.groovy's dimedges, which takes the blur and the reach from
 * the pixel width dePw). Its failure stops the macro. Leaves deMask current,
 * with no selection.
 */
function SpDimEdges(deMask, deNucT, dePw) {
	deLandT = SpLandscape(CellMaskChannel, 0, "SpNoiseRaw");
	selectImage(deLandT);
	deLand = getImageID();
	selectImage(deNucT);
	deNuc = getImageID();
	selectImage(deMask);
	run("Select None");
	deId = getImageID();
	deOut = SplitCall("dimedges|" + d2s(deId, 0) + "|" + d2s(deLand, 0) + "|" + d2s(deNuc, 0) + "|" + String.format("%a", dePw));
	selectImage(deMask);
	run("Select None");
}

/* REMOVE ISOLATED NUCLEI (SplitRemoveIsolated): the 16-bit labels inNucT less the
 * nuclei that neither the mask inMask, as the thresholding left it, nor the stain
 * surrounds and that hold no marker themselves, as "SpNucIso" (Seeded split.groovy's isolated, on the landscape Dim
 * area removal reads). Keyed on the mask's size and mean too, as SpNucSplit's is:
 * the labels are kept per nucleus settings and the rule reads the mask, so the
 * same nuclei on another mask are judged again. The nuclei removed go in
 * SpIsolatedLast. inNucT itself is left as it is: the nucleus step and everything
 * else that asks for the finder's nuclei still get them all. Returns "SpNucIso".
 */
function SpIsolatedNuclei(inMask, inNucT, inPw) {
	selectImage(inMask);
	run("Select None");
	inKey = d2s(CellMaskChannel, 0) + "|" + d2s(inPw, 9) + "|" + d2s(SpNucRadPx, 9) + "|" + d2s(getWidth(), 0) + "x" + d2s(getHeight(), 0)
		+ "|" + d2s(getValue("Mean"), 9) + "|" + SpCachedKey(inNucT);
	inMaskId = getImageID();
	if (SpCacheHas("SpNucIso", inKey)) return "SpNucIso";
	inLandT = SpLandscape(CellMaskChannel, SP_DIMREM_BLUR_UM / inPw, "SpCellChange");
	selectImage(inLandT);
	inLand = getImageID();
	SpCloseNamed("SpNucIso");
	selectImage(inNucT);
	run("Select None");
	run("Duplicate...", "title=SpNucIso");
	inIso = getImageID();
	selectImage(inMaskId);
	run("Select None");
	inOut = SplitCall("isolated|" + d2s(inMaskId, 0) + "|" + d2s(inLand, 0) + "|" + d2s(inIso, 0) + "|" + String.format("%a", SpNucRadPx));
	inF = split(inOut, "|");
	SpIsolatedLast = parseInt(inF[1]);
	if (isNaN(SpIsolatedLast)) SpIsolatedLast = 0;
	SpCacheSet("SpNucIso", inKey);
	selectImage(inMaskId);
	return "SpNucIso";
}

//The title of the nuclei this split reads: "SpNucIso" with isolated nuclei removed, else the finder's "SpNucReg"
function SpNucKeptTitle() {
	if (SplitMethod == SPLIT_NUCLEI && SplitRemoveIsolated == 1) {
		if (isOpen("SpNucIso")) return "SpNucIso";
	}
	return "SpNucReg";
}

/* The nuclei the steps after the split read (SpEdge, SpNoNuc, SpNucDraw): the
 * finder's, at the settings in force, less any Remove isolated nuclei removed on
 * this mask. A nucleus removed must own nothing here either: a piece of speckle
 * that held one would stay as a cell. On a Cellpose run, the second pass's
 * labels (CellposeMask).
 */
function SpNucKept(nkPw) {
	if (SplitMethod == SPLIT_CELLPOSE) return CELLPOSE_NUC_LABELS;
	nkT = SpNucleusRegions(nkPw);
	nkOut = SpNucKeptTitle();
	if (nkOut == "SpNucReg") nkOut = nkT;
	return nkOut;
}

/* By nuclei's two buttons as a window's spec takes them (toggles, SmartRound's
 * in Thresholding windows.js): Remove isolated nuclei, then Neighbors meet at dim
 * edges, the order the pass runs them in.
 */
function SpNucButtonsSpec() {
	dsIso = "false";
	if (SplitRemoveIsolated == 1) dsIso = "true";
	dsEdges = "false";
	if (SplitDimEdges == 1) dsEdges = "true";
	dsOut = "toggles: [{key: " + JsQuote(SP_ISOLATED_KEY) + ", label: " + JsQuote(SP_ISOLATED_LABEL)
		+ ", tip: " + JsQuote(SP_ISOLATED_TIP) + ", on: " + dsIso + "}"
		+ ", {key: " + JsQuote(SP_DIMEDGES_KEY) + ", label: " + JsQuote(SP_DIMEDGES_LABEL)
		+ ", tip: " + JsQuote(SP_DIMEDGES_TIP) + ", on: " + dsEdges + "}]";
	return dsOut;
}

/* Whether a thresholding window offers the buttons: the cell path, on a run that
 * can choose By nuclei. The nucleus path's objects do
 * not come from By nuclei, and with no nucleus channel the method screen greys
 * it. The method itself is chosen after the thresholding, so these windows
 * cannot ask for it.
 */
function SpNucButtonsOffered() {
	doPath = ThresholdPathName();
	if (doPath != "cytoplasmic") return false;
	doNuc = SplitNucleusChannels();
	if (doNuc.length == 0) return false;
	return true;
}

/* The buttons' state from a window's answer into their settings: true when
 * any moved. An answer without a key, from a window with no buttons, moves
 * nothing.
 */
function SpNucButtonsRead(deLines) {
	deMoved = false;
	deV = GetStoredParameter(deLines, SP_ISOLATED_KEY);
	deN = SplitRemoveIsolated;
	if (deV == "0") deN = 0;
	if (deV == "1") deN = 1;
	if (deN != SplitRemoveIsolated) deMoved = true;
	SplitRemoveIsolated = deN;
	deV = GetStoredParameter(deLines, SP_DIMEDGES_KEY);
	deN = SplitDimEdges;
	if (deV == "0") deN = 0;
	if (deV == "1") deN = 1;
	if (deN != SplitDimEdges) deMoved = true;
	SplitDimEdges = deN;
	return deMoved;
}

/* BY NUCLEI'S DIM AREA REMOVAL (SplitDimRemoval) on the split mask drMask:
 * each object loses the dim parts of it that reach its border, measured on the
 * thresholding channel's 2*sqrt landscape blurred SP_DIMREM_BLUR_UM, the one
 * Dim or bright borders floods (SpLandscape keeps it per field), and never a
 * pixel of the nuclei drNucT labels nor of their rims within NUC_JOIN_REACH
 * nucleus radii, the rim SpNucleiJoin bridges (Seeded split.groovy's dimtrim).
 * The gaps' level is read off drGapT, the mask before the edge rule ("" for
 * drMask itself). Then, always, the removal made stronger near neighbors on what
 * that left, the same nuclei, rims, landscape and gaps (Seeded split.groovy's
 * dimnear). Its failure stops the macro. Returns the pixels the first removal
 * removed.
 */
function SpDimRemove(drMask, drNucT, drPw, drGapT) {
	drLandT = SpLandscape(CellMaskChannel, SP_DIMREM_BLUR_UM / drPw, "SpCellChange");
	selectImage(drLandT);
	drLand = getImageID();
	drNuc = 0;
	if (drNucT != "") {
		selectImage(drNucT);
		drNuc = getImageID();
	}
	//Each nucleus's rim within the join's reach is never removed, so a nucleus the join bridged in a bay stays its cell's
	drR = SpNucRadPx;
	if (!(drR > 0)) drR = sqrt(NfMinUm2() / PI) / drPw;
	drReach = NUC_JOIN_REACH * drR;
	drGap = 0;
	if (drGapT != "") {
		selectImage(drGapT);
		run("Select None");
		drGap = getImageID();
	}
	selectImage(drMask);
	run("Select None");
	drId = getImageID();
	drOut = SplitCall("dimtrim|" + d2s(drId, 0) + "|" + d2s(drLand, 0) + "|" + d2s(drNuc, 0) + "|" + String.format("%a", SplitDimRemoval)
		+ "|" + String.format("%a", drReach) + "|" + d2s(drGap, 0));
	drF = split(drOut, "|");
	drN = 0;
	if (drF.length > 1) drN = parseInt(drF[1]);
	if (isNaN(drN)) drN = 0;
	drRange = maxOf(SP_DIMNEAR_RANGE_UM / drPw, 2);
	drNear = SplitCall("dimnear|" + d2s(drId, 0) + "|" + d2s(drLand, 0) + "|" + d2s(drNuc, 0) + "|" + String.format("%a", SplitDimRemoval)
		+ "|" + String.format("%a", SP_DIMNEAR_DELTA) + "|" + String.format("%a", drRange) + "|" + String.format("%a", drReach) + "|" + d2s(drGap, 0));
	selectImage(drMask);
	run("Select None");
	return drN;
}

/* Every hole of the split mask sfMask that one piece encloses filled, whatever
 * its size or brightness (Seeded split.groovy's pieces). A hole touching two pieces is a gap between cells and is left, as
 * are background open to the image's edge and a hole holding another object.
 * By nuclei leaves a large hole as dark as the gaps empty (SP_HOLE_DARK,
 * SP_HOLE_BIG), read on dim area removal's landscape (SpCellChange) with the
 * nuclei the split read (SpNucKeptTitle). Returns the holes filled. Never on an unsplit
 * mask: there a clump of touching cells is one piece, and the gaps it
 * encloses would fill.
 */
function SpFillObjects(sfMask) {
	selectImage(sfMask);
	run("Select None");
	sfId = getImageID();
	sfArgs = "pieces|" + d2s(sfId, 0);
	if (SplitMethod == SPLIT_NUCLEI) {
		getPixelSize(sfUnit, sfPw, sfPh);
		if (sfPw <= 0) sfPw = 1;
		sfLandT = SpLandscape(CellMaskChannel, SP_DIMREM_BLUR_UM / sfPw, "SpCellChange");
		selectImage(sfLandT);
		sfLand = getImageID();
		sfNuc = 0;
		sfNucT = SpNucKeptTitle();
		if (isOpen(sfNucT)) {
			selectImage(sfNucT);
			sfNuc = getImageID();
		}
		sfR = SpNucRadPx;
		if (!(sfR > 0)) sfR = sqrt(NfMinUm2() / PI) / sfPw;
		sfArgs = sfArgs + "|" + d2s(sfLand, 0) + "|" + d2s(sfNuc, 0) + "|" + String.format("%a", NUC_JOIN_REACH * sfR)
			+ "|" + String.format("%a", SP_HOLE_DARK) + "|" + d2s(round(SP_HOLE_BIG * PI * sfR * sfR), 0);
		selectImage(sfMask);
		run("Select None");
	}
	sfOut = SplitCall(sfArgs);
	sfF = split(sfOut, "|");
	sfN = 0;
	if (sfF.length > 1) sfN = parseInt(sfF[1]);
	if (isNaN(sfN)) sfN = 0;
	selectImage(sfMask);
	run("Select None");
	return sfN;
}

/* The cells of the split mask seMask that touch the image's edge, judged by
 * the rule SplitEdge chooses (the head of THE SPLITTING STEP; Seeded
 * split.groovy's edge), the excluded ones removed in place. With SpEdgeDraw
 * they become the mask's overlay, which the search's windows fill in light
 * red. Returns the helper's answer, or "" when every cell is kept.
 */
function SpEdge(seMask, sePw) {
	seOut = "";
	if (SplitEdge == SPLIT_EDGE_KEEP) return seOut;
	seMode = "all";
	seNuc = 0;
	if (SplitEdge == SPLIT_EDGE_WHOLE) {
		seObj = ChannelContent[CellMaskChannel - 1];
		if (seObj != "Nucleus") {
			seMode = "size";
			seByNuc = 0;
			if (SplitMethod == SPLIT_NUCLEI) seByNuc = 1;
			if (SplitMethod == SPLIT_CELLPOSE) {
				if (CellposeNucleiCh > 0) seByNuc = 1;
			}
			//Cellpose borders: by the finder's nuclei when it reads them, by size without
			if (SplitMethod == SPLIT_CPBORDERS) {
				if (NucleiRead()) seByNuc = 1;
			}
			if (seByNuc == 1) {
				seMode = "nucleus";
				seNucT = SpNucKept(sePw);
				selectImage(seNucT);
				seNuc = getImageID();
			}
		}
	}
	seCap = SP_EDGE_SHARE_SIZE;
	if (seMode == "nucleus") seCap = SP_EDGE_SHARE_NUC;
	selectImage(seMask);
	run("Select None");
	seArgs = "edge|" + d2s(getImageID(), 0) + "|" + seMode + "|" + d2s(seNuc, 0) + "|" + String.format("%a", SP_EDGE_MARGIN) + "|"
		+ d2s(SP_EDGE_MARGIN_MIN_PX, 0) + "|" + String.format("%a", seCap) + "|" + d2s(CellSize, 0) + "|"
		+ String.format("%a", SP_EDGE_AREA) + "|" + d2s(SpEdgeDraw, 0);
	seOut = SplitCall(seArgs);
	selectImage(seMask);
	return seOut;
}

/* Whether the nucleus cleanup runs (ONE NUCLEUS PER CELL, at its globals):
 * Exclude objects chosen, a nucleus channel, and objects that are not nuclei.
 *
 * BY NUCLEI TOO. Its flood removes only an object holding no seed, before its
 * pieces are drawn; a piece can still come out owning no nucleus: a territory
 * the flood carried across a filled hole renders as a second object of mask
 * with none, a split line can cut a piece through a narrow neck, and a nucleus
 * that only touches an object seeds it while lying mostly outside. The cleanup
 * judges the objects as they leave, as it does under every other method.
 */
function SpNoNucOn() {
	if (SplitKeepNoNucleus == 1) return false;
	if (SplitNucChannel < 1) return false;
	if (ChannelContent[CellMaskChannel - 1] == "Nucleus") return false;
	return true;
}

/* Whether the cleanup also removes an object owning more than one nucleus: under
 * By nuclei an object owning two is rare, since neither the split's merge nor
 * Neighbors meet at dim edges puts a nucleus's piece into another's, and it is
 * judged as it leaves. By hand
 * leaves its clumps whole for Cell separation's brush, and they hold several
 * nuclei until painted. Cellpose never merges its objects.
 */
function SpOneNucleus() {
	if (SplitMethod == SPLIT_NUCLEI) return true;
	return false;
}

/* The nucleus cleanup of nnMask, after the split and the edge: every object
 * owning no nucleus the split read (SpNucKept) and, by SpOneNucleus, every object owning more than one, leaves the mask (Seeded split.groovy's nonuc). With SpEdgeDraw they become the mask's
 * second overlay region, filled light red in the search's windows. Returns
 * the helper's answer, or "" when it does not run.
 */
function SpNoNuc(nnMask, nnPw) {
	nnOut = "";
	if (!SpNoNucOn()) return nnOut;
	nnNucT = SpNucKept(nnPw);
	selectImage(nnNucT);
	nnNuc = getImageID();
	nnOne = "0";
	if (SpOneNucleus()) nnOne = "1";
	selectImage(nnMask);
	run("Select None");
	nnArgs = "nonuc|" + d2s(getImageID(), 0) + "|" + d2s(nnNuc, 0) + "|" + d2s(CellSize, 0) + "|" + d2s(SpEdgeDraw, 0) + "|" + nnOne;
	nnOut = SplitCall(nnArgs);
	selectImage(nnMask);
	return nnOut;
}

/* The nuclei the split read (SpNucKept) that end in an object as the overlay region
 * of ndMask the search's windows tint (Seeded split.groovy's shownuc, NUCLEI_ROI;
 * FieldView.NUCLEI), any earlier one replaced: over half of each in an object of at
 * least CellSize pixels, the size gate running after this: a
 * nucleus with no outline round it reads as one the button should have taken.
 * Those Remove isolated nuclei took are not drawn. Leaves ndMask current.
 */
function SpNucDraw(ndMask, ndPw) {
	ndNucT = SpNucKept(ndPw);
	selectImage(ndNucT);
	ndNuc = getImageID();
	selectImage(ndMask);
	run("Select None");
	ndId = getImageID();
	ndOut = SplitCall("shownuc|" + d2s(ndId, 0) + "|" + d2s(ndNuc, 0) + "|" + d2s(CellSize, 0));
	selectImage(ndMask);
}

/* The pass's no-nucleus cleanup for By hand, which splits nothing: on
 * "CellArea" before its size gate, so only objects holding no nucleus go and a
 * clump of touching cells, holding theirs, reaches Cell separation's brush
 * whole (before painting). Returns "" or why the image
 * leaves the run (a nucleus channel it lacks).
 */
function SplitHandCleanup() {
	if (channelPosition[SplitNucChannel - 1] < 1) {
		shcWhy = "Channels absent: Nucleus(Ch" + d2s(SplitNucChannel, 0) + ")";
		return shcWhy;
	}
	selectImage("CellArea");
	getPixelSize(shcUnit, shcPw, shcPh);
	shcArea = shcPw * shcPh;
	if (shcArea <= 0) shcArea = 1;
	CellSize = round(CellSizeUm2 / shcArea);
	if (CellSize < 1) CellSize = 1;
	SpCacheClear();
	SpNoNucAnswer = SpNoNuc("CellArea", shcPw);
	SpCacheClear();
	spNoNucN = SpNoNucRemoved(SpNoNucAnswer);
	SplitObjectsNoNuc = SplitObjectsNoNuc + spNoNucN;
	return "";
}

//The objects a nonuc answer removed for no nucleus, 0 for none or no answer
function SpNoNucRemoved(nrAns) {
	if (!startsWith(nrAns, "OK|")) return 0;
	nrF = split(nrAns, "|");
	if (nrF.length < 3) return 0;
	nrN = parseInt(nrF[2]);
	if (isNaN(nrN)) nrN = 0;
	return nrN;
}

//The objects a nonuc answer removed for more than one nucleus, 0 for none or no answer
function SpManyNucRemoved(mrAns) {
	if (!startsWith(mrAns, "OK|")) return 0;
	mrF = split(mrAns, "|");
	if (mrF.length < 4) return 0;
	mrN = parseInt(mrF[3]);
	if (isNaN(mrN)) mrN = 0;
	return mrN;
}

/* Channel slCh of "Original Image" as the splitting landscapes read it: by
 * label, max-projected over time when the image is a series (the mask's own
 * projection, CellAreaProcessingSeries), then 2*sqrt as the cell chain
 * equalises noise (CellPreprocess), then a Gaussian blur of slSigmaPx (none at
 * 0). Kept as slTitle, and reused while it was made at the same numbers.
 * Returns slTitle.
 */
function SpLandscape(slCh, slSigmaPx, slTitle) {
	slKey = d2s(slCh, 0) + "|" + d2s(slSigmaPx, 9);
	slHave = SpCacheHas(slTitle, slKey);
	if (slHave) return slTitle;
	SpCloseNamed(slTitle);
	//The channel's own image when one is set (SpSrcTitle), else its slot of "Original Image"
	slSrc = "Original Image";
	slSlot = ActualChannel(slCh);
	if (SpSrcTitle != "") {
		slSrc = SpSrcTitle;
		slSlot = 1;
	}
	selectImage(slSrc);
	run("Select None");
	getDimensions(slW, slH, slC, slZ, slT);
	/* A series is projected first and the channel taken from the projection.
	 * The channel duplicated first is its whole series, a third of the field
	 * again on three channels, and the maximum is the same either way. No
	 * start/stop, as in CellAreaProcessingSeries.
	 */
	if (slT > 1) {
		run("Z Project...", "projection=[Max Intensity]");
		rename("SpLandProj");
		run("Duplicate...", "title=[SpLandTmp] duplicate channels=" + slSlot);
		SpCloseNamed("SpLandProj");
		selectImage("SpLandTmp");
	} else {
		run("Duplicate...", "title=[SpLandTmp] duplicate channels=" + slSlot);
	}
	rename(slTitle);
	CellPreprocess();
	if (slSigmaPx > 0) run("Gaussian Blur...", "sigma=" + d2s(slSigmaPx, 6));
	SpCacheSet(slTitle, slKey);
	return slTitle;
}

/* The noise width of channel nwCh, on its 2*sqrt landscape with no blur
 * (Seeded split.groovy's noise), measured once per field.
 */
function SpNoiseOf(nwCh) {
	if (SpNoiseByCh.length < nwCh + 1) {
		SpNoiseByCh = newArray(maxOf(nwCh, ChannelsDetected) + 1);
		Array.fill(SpNoiseByCh, -1);
	}
	if (SpNoiseByCh[nwCh] >= 0) return SpNoiseByCh[nwCh];
	nwT = SpLandscape(nwCh, 0, "SpNoiseRaw");
	selectImage(nwT);
	nwOut = SplitCall("noise|" + d2s(getImageID(), 0));
	nwF = split(nwOut, "|");
	nwV = parseFloat(nwF[1]);
	if (isNaN(nwV)) nwV = 0;
	SpNoiseByCh[nwCh] = nwV;
	return nwV;
}

/* THE NUCLEUS FINDER: every nucleus of the field, as
 * 16-bit labels "SpNucReg", the one set of nuclei the run reads - By nuclei's
 * seeds, the nucleus-aware rule, the edge rule, the no-nucleus cleanup, the
 * long dim lines' rims, less any Remove isolated nuclei took (SpNucKept). The nucleus channel's 2*sqrt landscape blurred
 * SplitNucBlurUm and opened at SplitNucOpen x the smallest nucleus's radius
 * (SpNucLandscape), thresholded at SplitNucContrast over its local mean (the
 * landscape blurred as wide as the image, NfLocalSigma: the cell chain's
 * local threshold), holes filled; each nucleus grown or trimmed to a share of its own
 * height - on the nucleus path and By nuclei the share at which the field's
 * nuclei's edges are steepest (NfOutlineMeasured, left in SpNucOutlineLast),
 * elsewhere SPLIT_EXTENT - so the threshold decides which nuclei are found and
 * not how far each reaches, a candidate holding several parted at its peaks
 * first so a dim one is outlined at its own height; each then opened at
 * SplitNucTrim x the smallest nucleus's
 * radius, a dim piece that comes off dropped (the trim); touching nuclei split
 * at SplitNucSplitUm on their distance map; regions under the smallest nucleus
 * dropped (Seeded split.groovy's regions). A setting not chosen reads
 * SP_NUC_CONTRAST_START, no split. Reused while made at the same numbers.
 *
 * With SpNucStagesId set (the debug walk, NucleusSteps) the helper also writes
 * each of its stages into that stack, and nothing is reused.
 *
 * WHY NOT THE MAXIMA: seeding from the nucleus channel's
 * maxima at a prominence in the field's noise widths, a field mostly dark, so
 * a fifth of the noise inside a nucleus. The starting settings made many
 * seeds in each nucleus and more on the DAPI specks in the cytoplasm: no
 * piece held over half its
 * nucleus, and the edge rule excluded the cells with the nuclei that seeded
 * them. A threshold finds a nucleus whole.
 */
function SpNucleusRegions(nrPw) {
	nrMinUm2 = NfMinUm2();
	nrPh = NfPixelHeight(nrPw);
	nrMin = round(nrMinUm2 / (nrPw * nrPh));
	if (nrMin < 1) nrMin = 1;
	nrLevel = NfContrast();
	nrSplit = SplitNucSplitUm / nrPw;
	if (!(nrSplit > 0)) nrSplit = 0;
	nrOpen = SplitNucOpen * sqrt(nrMinUm2 / PI) / nrPw;
	nrTrim = SplitNucTrim * sqrt(nrMinUm2 / PI) / nrPw;
	nrExtent = SPLIT_EXTENT;
	if (NfOutlineMeasured()) nrExtent = NF_OUTLINE_MEASURED;
	nrKey = d2s(SplitNucChannel, 0) + "|" + d2s(SplitNucBlurUm / nrPw, 6) + "|" + d2s(nrOpen, 6) + "|" + d2s(nrTrim, 6)
		+ "|" + d2s(nrExtent, 9) + "|" + d2s(nrMin, 0) + "|" + d2s(nrLevel, 9) + "|" + d2s(nrSplit, 9);
	nrHave = SpCacheHas("SpNucReg", nrKey);
	if (SpNucStagesId != 0) nrHave = false;
	if (nrHave) return "SpNucReg";
	nrLandT = SpNucLandscape(nrPw, nrOpen);
	selectImage(nrLandT);
	nrW = getWidth();
	nrH = getHeight();
	nrLand = getImageID();
	SpCloseNamed("SpNucReg");
	newImage("SpNucReg", "16-bit black", nrW, nrH, 1);
	nrOut = getImageID();
	nrStages = "";
	if (SpNucStagesId != 0) nrStages = "|" + d2s(SpNucStagesId, 0);
	nrSigma = NfLocalSigma(nrW);
	nrRes = SplitCall("regions|" + d2s(nrLand, 0) + "|" + d2s(nrOut, 0) + "|" + d2s(nrMin, 0) + "|"
		+ String.format("%a", nrLevel) + "|" + String.format("%a", nrExtent) + "|" + String.format("%a", nrSplit)
		+ "|" + String.format("%a", nrTrim) + "|" + String.format("%a", nrSigma) + nrStages);
	nrF = split(nrRes, "|");
	SpNucRadPx = parseFloat(nrF[3]);
	if (isNaN(SpNucRadPx)) SpNucRadPx = 0;
	SpNucSplitLast = 0;
	if (nrF.length > 4) SpNucSplitLast = parseInt(nrF[4]);
	if (isNaN(SpNucSplitLast)) SpNucSplitLast = 0;
	SpNucOutlineLast = 0;
	if (nrF.length > 5) SpNucOutlineLast = parseFloat(nrF[5]);
	if (isNaN(SpNucOutlineLast)) SpNucOutlineLast = 0;
	SpCacheSet("SpNucReg", nrKey);
	return "SpNucReg";
}

/* The typical nucleus radius (um) By nuclei's split is scaled by (NfDefine):
 * the median largest distance-map value of the finder's nuclei at the
 * threshold in force, unsplit, so the range does not move with the split it
 * ranges. A field with no nucleus: a nucleus four times the smallest kept.
 */
function SpNucRadius() {
	snrKeep = SplitNucSplitUm;
	SplitNucSplitUm = 0;
	snrT = SpNucleusRegions(SpPw);
	SplitNucSplitUm = snrKeep;
	snrR = SpNucRadPx * SpPw;
	snrMin = NfMinUm2();
	if (!(snrR > 0)) snrR = sqrt(4 * snrMin / PI);
	return snrR;
}

/* The pixel's height to go with the width hpPw a caller hands the finder, so
 * the smallest nucleus is a pixel area as every other area in the pass is:
 * hpPw times the height over the width of the image the finder reads
 * (SpLandscape's source, SpSrcTitle or "Original Image"), so a square pixel
 * gives hpPw itself. hpPw when that image is not open or carries no size.
 * Leaves the current image current.
 */
function NfPixelHeight(hpPw) {
	hpSrc = "Original Image";
	if (SpSrcTitle != "") hpSrc = SpSrcTitle;
	if (!isOpen(hpSrc)) return hpPw;
	hpCur = getImageID();
	selectImage(hpSrc);
	getPixelSize(hpUnit, hpW, hpH);
	selectImage(hpCur);
	if (hpW <= 0) return hpPw;
	if (hpH <= 0) return hpPw;
	return hpPw * (hpH / hpW);
}

//The smallest nucleus kept, um2: the nucleus step's choice, or SP_NUCREG_MIN_UM2 before it chooses
function NfMinUm2() {
	nmuOut = SplitNucMinUm2;
	if (!(nmuOut > 0)) nmuOut = SP_NUCREG_MIN_UM2;
	return nmuOut;
}

/* The sigma, px, of the nucleus threshold's local mean on a landscape lsW px
 * wide: a Detail size of NF_DETAIL_WIDTHS image widths turned into a sigma by
 * OpenCV's rule, as RenderDifference turns the cell chain's Detail size
 */
function NfLocalSigma(lsW) {
	lsBlock = NF_DETAIL_WIDTHS * lsW;
	if (lsBlock < 3) lsBlock = 3;
	lsOut = 0.3 * ((lsBlock - 1) * 0.5 - 1) + 0.8;
	if (lsOut < 0.5) lsOut = 0.5;
	return lsOut;
}

//The nucleus threshold, how far a nucleus stands over its local mean: the nucleus step's choice, or SP_NUC_CONTRAST_START before it chooses
function NfContrast() {
	ncOut = SplitNucContrast;
	if (!(ncOut > 0)) ncOut = SP_NUC_CONTRAST_START;
	return ncOut;
}

//Whether the finder measures its outline height on each field (THE OUTLINE HEIGHT): the nucleus path, By nuclei and Cellpose borders, whose nucleus step is By nuclei's
function NfOutlineMeasured() {
	nomOut = NucleusPath();
	if (SplitMethod == SPLIT_NUCLEI) nomOut = true;
	if (SplitMethod == SPLIT_CPBORDERS) nomOut = true;
	return nomOut;
}

/* The nucleus finder's landscape, "SpNucRegLand": the nucleus channel's 2*sqrt
 * landscape blurred SplitNucBlurUm (SpLandscape, kept as "SpNucRegBlur"),
 * then opened, a minimum then a maximum of radius nlOpen px, so what is bright
 * but narrower than the disc sinks to its surroundings and a nucleus keeps its
 * shape (SplitNucOpen). Reused while made at the same numbers.
 */
function SpNucLandscape(nlPw, nlOpen) {
	nlBlur = SplitNucBlurUm / nlPw;
	nlKey = d2s(SplitNucChannel, 0) + "|" + d2s(nlBlur, 9) + "|" + d2s(nlOpen, 9);
	nlHave = SpCacheHas("SpNucRegLand", nlKey);
	if (nlHave) return "SpNucRegLand";
	nlBlurT = SpLandscape(SplitNucChannel, nlBlur, "SpNucRegBlur");
	SpCloseNamed("SpNucRegLand");
	selectImage(nlBlurT);
	run("Select None");
	run("Duplicate...", "title=SpNucRegLand");
	if (nlOpen >= 0.5) {
		run("Minimum...", "radius=" + d2s(nlOpen, 6));
		run("Maximum...", "radius=" + d2s(nlOpen, 6));
	}
	SpCacheSet("SpNucRegLand", nlKey);
	return "SpNucRegLand";
}

//True when the image chTitle is open and was made at chKey
function SpCacheHas(chTitle, chKey) {
	if (!isOpen(chTitle)) return false;
	for (chI = 0; chI < SpCacheTitle.length; chI++) {
		if (SpCacheTitle[chI] == chTitle) {
			if (SpCacheKey[chI] == chKey) return true;
			return false;
		}
	}
	return false;
}

//The key the kept image ckTitle was made at, "" when none is kept
function SpCachedKey(ckTitle) {
	for (ckI = 0; ckI < SpCacheTitle.length; ckI++) {
		if (SpCacheTitle[ckI] == ckTitle) return SpCacheKey[ckI];
	}
	return "";
}

function SpCacheSet(csTitle, csKey) {
	for (csI = 0; csI < SpCacheTitle.length; csI++) {
		if (SpCacheTitle[csI] == csTitle) {
			SpCacheKey[csI] = csKey;
			return;
		}
	}
	SpCacheTitle = Array.concat(SpCacheTitle, csTitle);
	SpCacheKey = Array.concat(SpCacheKey, csKey);
}

//Every image SplitMask keeps closed, and the noise widths forgotten
function SpCacheClear() {
	for (ccI = 0; ccI < SpCacheTitle.length; ccI++) SpCloseNamed(SpCacheTitle[ccI]);
	SpCloseNamed("SpLandTmp");
	SpCloseNamed("SpLandProj");
	SpCacheTitle = newArray(0);
	SpCacheKey = newArray(0);
	SpNoiseByCh = newArray(0);
}

/* ---- the splitting helper (Shared scripts/Seeded split.groovy) ---- */

//One command to the helper; anything but OK| stops the macro (a failed split
//must not leave the unsplit mask to be saved as split)
function SplitCall(scArgs) {
	SplitLoad();
	//Assigned: a bare call() prints what it returns to the Log
	scOld = call("java.lang.System.setProperty", "fluoromap.split.args", scArgs);
	scOut = call("ij.IJ.getProperty", "fluoromap.split.obj");
	if (!startsWith(scOut, "OK|")) exit("Touching cells could not be split. The last image opened was\n" + File.name + "\n \nDetails for a bug report: [" + scOut + "] on " + scArgs);
	return scOut;
}

/* The splitting step, Shared scripts/Seeded split.groovy, from FluoroMAP's
 * compiled helpers (CompiledLoad).
 */
function SplitLoad() {
	CompiledLoad("Seeded split.groovy", "FluoroMapSeededSplit", "split", "splitting step");
}

/* ---- CELLPOSE SEGMENTATION ----
 * This program in its Cellpose mode: the main menu's Cellpose page, a model
 * card pressed, hands the model on (FluoroMAP.choice); a resumed run keeps the
 * model it started with; a repeat replays analysis 1's. A fresh run asks the
 * channel to segment (CellposeChannelWindow), the segmentation options
 * (CellposeOptionsWindow), the smallest object (CellposeChooseSize) and, when
 * Nuclei assisted segmentation is On, the nuclei channel
 * (CellposeNucleiWindow). The install runs on the step
 * list's row if the model is not installed (Shared scripts/Cellpose.groovy),
 * and every image is outlined by Cellpose in the pass (CellposeMask), then the
 * edge rule, the no-nucleus rule, the size gate and the saves as for every
 * automatic method. Segmentation follows straight on.
 */
var CellposeMode = "";
var CellposeCellCh = 0;
var CellposeNucCh = 0;
var CellposeDiameter = 0;
/* THE PIXEL SIZE THE SIZES ARE IN, um: CellposeDiameter, CellposeMeasured and
 * the nuclei's are pixels of the first image measured, and an image at another
 * pixel size is given the same size in its own pixels (CellposeImageSize). 0:
 * settings that hold none, taken as each image's own
 */
var CellposeSizePx = 0;
//1 once an image at another pixel size was segmented
var CellposeSizeVaried = 0;
var CellposeSized = 0;
var CellposeMeasured = 0;
var CellposeStarted = "";
//The optional second pass: the nuclei channel it segments, 0 for none, and its one size decision
var CellposeNucleiCh = 0;
var CellposeNucleiDiameter = 0;
var CellposeNucleiMeasured = 0;
var CellposeNucleiSized = 0;
var CELLPOSE_NUC_LABELS = "Cellpose nuclei";
//The size chosen on the white circle screen, 0 for none yet
var CellposeChosenSize = 0;
//The channels the two channel screens offer, and what each shows
var CellposeOffered = newArray(0);
var CellposeOfferedShows = newArray(0);
//A harness's answer to the nuclei channel screen, as ChannelScripted is to the first
var CellposeNucleiScripted = "";
//The segmentation options window (CellposeOptionsWindow): its title, its way on, and a harness's answer to it
var CELLPOSE_OPTIONS_TITLE = "Segmentation options";
var CELLPOSE_OPTIONS_GO = "Continue";
var CellposeOptionsScripted = "";
//Cellpose-SAM's more channels (CellposeMoreWindow), none for cyto3, and a harness's answer to their screen
var CellposeMoreCh = newArray(0);
var CellposeMoreScripted = "";
//How many channels Cellpose-SAM reads in all, the channel to segment and the nuclei channel included
var CELLPOSE_SAM_CHANNELS = 3;
//Cellpose's own smallest object (min_size), in pixels, as the record states it
var CELLPOSE_MIN_PX = 15;
//Prepared images measured for the run's one size decision (CellposeSample)
var CELLPOSE_SIZE_IMAGES = 10;
/* Cellpose-SAM's rescale: it was trained on objects up to
 * about 120 px across and leaves larger ones unlabelled. When the measured
 * median is over the first, every image runs with the median scaled to the
 * second. A diameter rescales an image by 30 / diameter.
 */
var CELLPOSE_RESCALE_OVER_PX = 90;
var CELLPOSE_RESCALE_TO_PX = 60;
/* THE TIMES the record gives, this session's calls to
 * Cellpose only (CellposeTimeLines): the worker's start in ms, then for the
 * size measuring (CellposeSample) and the pass (CellposeMask) the wall time of
 * an image's calls in ms, the seconds of Cellpose's network and of its
 * building of the objects as the helper answers them, and the images timed
 */
var CellposeStartMs = 0;
var CellposeSizeMs = 0;
var CellposeSizeNet = 0;
var CellposeSizeBuild = 0;
var CellposeSizeTimed = 0;
var CellposePassMs = 0;
var CellposePassNet = 0;
var CellposePassBuild = 0;
var CellposePassTimed = 0;
//The images Cellpose found no cell in, a row each, and the row one image owes until it is saved (CellposeMask, CellposeNoneFlush)
var CELLPOSE_NONE_CSV = "Images with no cells.csv";
var CELLPOSE_NONE_CSV_HEAD = "Filename,Condition";
var CellposeNoneRow = "";
//1 on the Cellpose segmentation branch (the main body); CellposeMode is the model either way
var CellposeBranch = 0;
//The step list's row the start and the size measuring post on (CellposeReady)
var CellposeStepRow = 4;
//What Cellpose borders made ready, so a way back to the method screen does not again (CpBordersReady)
var CpBordersReadyKey = "";
//The Cellpose borders split's counts over the pass, for the Result line (SplitInPass)
var CpBordersSeeds = 0;
var CpBordersSeedless = 0;
var CpBordersMaskPx = 0;
var CpBordersLeftPx = 0;
var CpBordersGivenPx = 0;
//The model the method screen's row picks, in its order
var CPB_MODELS = newArray("sam", "cyto3");

/* "sam" or "cyto3" for a Cellpose run, "" for Thresholded segmentation's.
 * A press hands its model on; "kept", a run resumed from the menu with no
 * press, takes the model the config holds; in a repeat, the seeded config's
 * SplitMethod says Cellpose.
 */
function CellposeModeOf() {
	cmoChoice = CellposeChoiceTake();
	cmoText = File.openAsString(StoredParameters);
	cmoLines = split(cmoText, "\n");
	cmoStored = GetStoredParameter(cmoLines, "CellposeModel");
	cmoKnown = CellposeKnown(cmoStored);
	if (CellposeKnown(cmoChoice)) return cmoChoice;
	if (cmoChoice == "kept") {
		if (cmoKnown) return cmoStored;
		exit("This experiment has no Cellpose run to resume.\n \nChoose a model on the Cellpose segmentation page.");
	}
	cmoRepeat = RepeatValue("source");
	if (cmoRepeat == "") return "";
	cmoMethod = GetStoredParameter(cmoLines, "SplitMethod");
	if (cmoMethod != SPLIT_CELLPOSE) return "";
	if (!cmoKnown) exit("The analysis being repeated used Cellpose, but its settings name no Cellpose model.");
	return cmoStored;
}

//Exactly "sam" or "cyto3": == between strings ignores case
function CellposeKnown(ckM) {
	if (lengthOf(ckM) == 3) {
		if (startsWith(ckM, "sam")) return true;
	}
	if (lengthOf(ckM) == 5) {
		if (startsWith(ckM, "cyto3")) return true;
	}
	return false;
}

//The menu's FluoroMAP.choice, taken: read and removed
function CellposeChoiceTake() {
	cctCode = "var v = Packages.ij.IJ.getProperty('FluoroMAP.choice'); "
		+ "Packages.ij.IJ.setProperty('FluoroMAP.choice', null); (v == null) ? '' : '' + v;";
	cctV = eval("script", cctCode);
	return cctV;
}

function CellposeLabel(clM) {
	if (clM == "sam") return "Cellpose-SAM";
	return "cyto3";
}

/* THE CHANNEL SCREENS, following image processing from thresholding:
 * Thresholded's own window (ChannelChoice) over its preview,
 * the channel to segment and, when Nuclei assisted segmentation is On
 * (CellposeOptionsWindow), the same window for the nuclei channel, every
 * channel not set to show Nucleus greyed. The segmentation options and the
 * smallest object come between them (CellposeChooseSize).
 *
 * The channels offered are Thresholded's: included and not Brightfield.
 */
function CellposeOfferChannels() {
	cocCh = newArray(ChannelsDetected);
	cocShows = newArray(ChannelsDetected);
	cocN = 0;
	for (cocI = 0; cocI < ChannelsDetected; cocI++) {
		if (ChannelUsed[cocI] != 1) continue;
		cocBright = ChannelIsBrightfield(cocI + 1);
		if (cocBright == 1) continue;
		cocMap = ChannelIsLifetimeMap(cocI + 1);
		if (cocMap == 1) continue;
		cocToken = ChannelContent[cocI];
		cocSay = ChannelShowsLabel(cocToken);
		cocCh[cocN] = cocI + 1;
		cocShows[cocN] = cocSay;
		cocN++;
	}
	if (cocN == 0) exit("Every included channel is brightfield or a lifetime map, so there is no channel for Cellpose to segment.\n \n"
		+ "Include a fluorescence channel in Setup.");
	CellposeOffered = Array.trim(cocCh, cocN);
	CellposeOfferedShows = Array.trim(cocShows, cocN);
}

/* One channel screen, opening on position cwsAt of CellposeOffered, its preview
 * hidden and closed again before anything else happens, the window closed
 * (which stops the macro) included. cwsGrey 1 greys every channel not set to
 * show Nucleus. cwsScripted is a harness's answer: no preview and no window.
 * Returns the position chosen.
 */
function CellposeChannelScreen(cwsQuestion, cwsAt, cwsGrey, cwsScripted) {
	cwsHave = 0;
	cwsId = 0;
	if (cwsScripted == "") cwsHave = OpenChannelPreview(CellposeOffered[cwsAt]);
	if (cwsHave == 1) {
		selectImage("Channel preview");
		cwsId = getImageID();
		setBatchMode("show");
	}
	cwsRows = "";
	for (cwsK = 0; cwsK < CellposeOffered.length; cwsK++) {
		cwsCh = CellposeOffered[cwsK];
		cwsC = 0;
		if (cwsHave == 1) cwsC = ActualChannel(cwsCh);
		cwsRgb = -1;
		if (ChannelColor[cwsCh - 1] != "Unchanged") cwsRgb = ColorRGB(ChannelColor[cwsCh - 1]);
		cwsLabel = JsQuote("Channel " + d2s(cwsCh, 0));
		cwsShow = JsQuote(CellposeOfferedShows[cwsK]);
		cwsOff = "";
		if (cwsGrey == 1) {
			if (ChannelContent[cwsCh - 1] != "Nucleus") cwsOff = ", off: true";
		}
		if (cwsRows != "") cwsRows = cwsRows + ", ";
		cwsRows = cwsRows + "{label: " + cwsLabel + ", shows: " + cwsShow
			+ ", c: " + d2s(cwsC, 0) + ", rgb: " + d2s(cwsRgb, 0) + cwsOff + "}";
	}
	cwsY = GdWindowY();
	cwsTitle = CellposeLabel(CellposeMode);
	cwsSpec = "{title: " + JsQuote(cwsTitle) + ", question: " + JsQuote(cwsQuestion)
		+ ", channels: [" + cwsRows + "], chosen: " + d2s(cwsAt, 0)
		+ ", methodsTitle: '', methods: [{label: 'Continue', note: ''}], resume: -1, resumeAt: -1"
		+ ", image: " + d2s(cwsId, 0) + ", below: true, widthFrac: 0.6"
		+ ", x: 0, y: " + d2s(cwsY, 0) + ", center: true"
		+ ", scripted: " + JsQuote(cwsScripted) + "}";
	cwsOut = GdWindowsCall("'' + ChannelChoice.show(" + cwsSpec + ");");
	//A bare close() on the selected window, as the thresholding channel window does
	cwsOpen = 0;
	if (cwsHave == 1) cwsOpen = isOpen(cwsId);
	if (cwsOpen) {
		selectImage(cwsId);
		setBatchMode("hide");
		close();
	}
	if (cwsOut == "CANCEL") exit;
	if (cwsOut == "HEADLESS") exit("Choosing Cellpose's channels needs a screen, and this ImageJ is running without one.");
	cwsLines = split(cwsOut, "\n");
	cwsV = GetStoredParameter(cwsLines, "channel");
	cwsPick = parseInt(cwsV);
	if (isNaN(cwsPick)) exit("Cellpose's channel window gave an answer FluoroMAP cannot read:\n \n" + cwsOut);
	if (cwsPick < 0 || cwsPick >= CellposeOffered.length) exit("Cellpose's channel window gave an answer FluoroMAP cannot read:\n \n" + cwsOut);
	return cwsPick;
}

/* The channel to segment: opens on the channel last segmented with Cellpose,
 * or with none the first Whole cell channel. Not asked with only
 * one channel to offer.
 */
function CellposeChannelWindow(ccwLines) {
	CellposeOfferChannels();
	ccwN = CellposeOffered.length;
	ccwAt = -1;
	ccwWas = GetStoredParameter(ccwLines, "CellposeModel");
	if (ccwWas != "") {
		for (ccwK = 0; ccwK < ccwN; ccwK++) {
			if (CellposeOffered[ccwK] == CellMaskChannel) ccwAt = ccwK;
		}
	}
	for (ccwK = 0; ccwK < ccwN; ccwK++) {
		if (ccwAt >= 0) continue;
		if (ChannelContent[CellposeOffered[ccwK] - 1] == "Cell") ccwAt = ccwK;
	}
	if (ccwAt < 0) ccwAt = 0;
	if (ccwN > 1) ccwAt = CellposeChannelScreen("Choose channel to segment", ccwAt, 0, ChannelScripted);
	CellposeCellCh = CellposeOffered[ccwAt];
	CellMaskChannel = CellposeCellCh;
}

/* THE SEGMENTATION OPTIONS, Cellpose's settings: an options sheet titled Segmentation
 * options, after the channel to segment and before the smallest object, on a
 * fresh run only. Its rows are the ones Setup had, in their words: Cells at
 * the image edge, Nuclei assisted segmentation and, set in under it,
 * No-nucleus handling. It opens on the config's CellposeEdge, CellposeNuclei
 * and CellposeNoNucleus, a value it does not know, or none, read as Exclude
 * only cut off objects, Off and Exclude objects. Continue writes them back
 * (ConfigPatch), where the screens after it and the pass read them
 * (CellposeNucleiWindow, CellposeEdgeOf, CellposeKeepNoNucleus).
 *
 * Nuclei assisted segmentation is greyed, on Off, when the objects are nuclei
 * (the channel to segment shows Nucleus) or no other channel offered shows
 * Nucleus: the nuclei channel screen is not asked then, so CellposeNuclei is
 * left as it was and the run segments no nuclei. Closing the window stops the
 * macro, as every screen of this run does.
 */
function CellposeOptionsWindow(cowLines) {
	//Each row's answers in its items' order, as the config holds them
	cowEdgeTok = newArray(SPLIT_EDGE_REMOVE, SPLIT_EDGE_KEEP, SPLIT_EDGE_WHOLE);
	cowNucTok = newArray("Off", "On");
	cowNoNucTok = newArray("Exclude", "Keep");
	cowV = GetStoredParameter(cowLines, "CellposeEdge");
	cowEdgeAt = CellposeTokenAt(cowEdgeTok, cowV, 2);
	cowV = GetStoredParameter(cowLines, "CellposeNuclei");
	cowNucAt = CellposeTokenAt(cowNucTok, cowV, 0);
	cowV = GetStoredParameter(cowLines, "CellposeNoNucleus");
	cowNoNucAt = CellposeTokenAt(cowNoNucTok, cowV, 0);
	//Why there is no second pass, "" when there can be one (CellposeNucleiWindow's rules)
	cowWhy = "";
	cowHas = 0;
	for (cowK = 0; cowK < CellposeOffered.length; cowK++) {
		if (ChannelContent[CellposeOffered[cowK] - 1] == "Nucleus") cowHas = 1;
	}
	if (cowHas == 0) cowWhy = "Needs a channel set to show Nucleus in Setup";
	if (ChannelContent[CellposeCellCh - 1] == "Nucleus") cowWhy = "The channel to segment shows Nucleus, so the objects are nuclei already";
	if (cowWhy != "") cowNucAt = 0;
	cowSpec = CellposeOptionsSpec(cowEdgeAt, cowNucAt, cowNoNucAt, cowWhy);
	cowOut = CellposeOptionsScripted;
	if (cowOut == "") cowOut = SheetCall("OptionsSheet.show(" + cowSpec + ")");
	if (cowOut == "CLOSED") exit;
	if (cowOut == "HEADLESS") exit("Choosing Cellpose's segmentation options needs a screen, and this ImageJ is running without one.");
	if (startsWith(cowOut, "ERROR|")) exit("Cellpose's segmentation options window failed:\n" + cowOut);
	cowAns = split(cowOut, "\n");
	cowButton = GetStoredParameter(cowAns, "button");
	if (cowButton != CELLPOSE_OPTIONS_GO) exit("Cellpose's segmentation options window gave an answer FluoroMAP cannot read:\n \n" + cowOut);
	cowEdgeAt = CellposeAnswerAt(cowAns, "edge", cowEdgeTok.length, cowEdgeAt);
	cowNoNucAt = CellposeAnswerAt(cowAns, "cpnonuc", cowNoNucTok.length, cowNoNucAt);
	cowPatch = "CellposeEdge=" + cowEdgeTok[cowEdgeAt] + "\n" + "CellposeNoNucleus=" + cowNoNucTok[cowNoNucAt] + "\n";
	//Greyed: the key left as it was, and no nuclei channel asked (CellposeNucleiWindow)
	if (cowWhy == "") {
		cowNucAt = CellposeAnswerAt(cowAns, "cpnuc", cowNucTok.length, cowNucAt);
		cowPatch = cowPatch + "CellposeNuclei=" + cowNucTok[cowNucAt] + "\n";
	}
	ConfigPatch(StoredParameters, cowPatch);
}

/* The segmentation options' spec, for OptionsSheet.show - see the sheet's
 * head: each row opening on its index, and cosWhy the Nuclei assisted
 * segmentation row's sentence while greyed, "" for a live row. No note, as
 * the method screen has none. Its fixed phrases hold no apostrophe, which
 * would end their quotes.
 */
function CellposeOptionsSpec(cosEdgeAt, cosNucAt, cosNoNucAt, cosWhy) {
	cosNucNeeds = "";
	//'nucnone', a key no row has, is never satisfied (SplitSheetSpec)
	if (cosWhy != "") cosNucNeeds = ", needs: 'nucnone', needsText: " + JsQuote(cosWhy);
	cosRows = "{key: 'edge', kind: 'choice', head: 'Cells at the image edge', "
		+ "items: ['Exclude all edge objects', 'Keep all edge objects', 'Exclude only cut off objects'], index: " + d2s(cosEdgeAt, 0)
		+ ", text: 'Keep or leave out cells that touch the edge of the image or are cut off by it'}, ";
	cosRows = cosRows + "{key: 'cpnuc', kind: 'choice', head: 'Nuclei assisted segmentation', items: ['Off', 'On'], index: " + d2s(cosNucAt, 0)
		+ ", text: 'Give Cellpose a nuclei channel and segment it as well. Improves edge handling and removes objects with no nucleus. Roughly doubles processing time'" + cosNucNeeds + "}, ";
	cosRows = cosRows + "{key: 'cpnonuc', kind: 'choice', head: 'No-nucleus handling', items: ['Exclude objects', 'Keep objects'], index: " + d2s(cosNoNucAt, 0)
		+ ", text: 'Exclude objects with no nucleus', needs: 'cpnuc', needsText: 'Exclude objects with no nucleus', indent: true}";
	cosSpec = "{title: " + JsQuote(CELLPOSE_OPTIONS_TITLE) + ", note: '', refuse: ''"
		+ ", rows: [" + cosRows + "]"
		+ ", buttons: [{label: " + JsQuote(CELLPOSE_OPTIONS_GO) + ", check: true}]"
		+ ", scripted: ''}";
	return cosSpec;
}

/* A config value's place among a row's answers, case-sensitively (== between
 * strings ignores case), or ctaDefault for a value the row does not offer
 */
function CellposeTokenAt(ctaWords, ctaV, ctaDefault) {
	for (ctaK = 0; ctaK < ctaWords.length; ctaK++) {
		if (lengthOf(ctaWords[ctaK]) == lengthOf(ctaV)) {
			if (startsWith(ctaWords[ctaK], ctaV)) return ctaK;
		}
	}
	return ctaDefault;
}

/* A choice row's answer, the item's index: caaCur when the answer has no line
 * for the row (a harness's), and the macro stops on one it does not know
 */
function CellposeAnswerAt(caaLines, caaKey, caaN, caaCur) {
	caaV = GetStoredParameter(caaLines, caaKey);
	if (caaV == "") return caaCur;
	caaI = parseInt(caaV);
	if (isNaN(caaI)) exit("Cellpose's segmentation options window gave an answer FluoroMAP cannot read:\n \n" + caaKey + "=" + caaV);
	if (caaI < 0 || caaI >= caaN) exit("Cellpose's segmentation options window gave an answer FluoroMAP cannot read:\n \n" + caaKey + "=" + caaV);
	return caaI;
}

/* The nuclei channel of the optional second pass, 0 for none: asked only when
 * Nuclei assisted segmentation is On (CellposeOptionsWindow), the objects are
 * not nuclei themselves, and a channel shows Nucleus. Always shown then, even
 * with one channel to choose, the others greyed.
 */
function CellposeNucleiWindow(cnwLines) {
	CellposeNucleiCh = 0;
	cnwOn = GetStoredParameter(cnwLines, "CellposeNuclei");
	if (cnwOn != "On") return;
	if (ChannelContent[CellposeCellCh - 1] == "Nucleus") return;
	cnwAt = -1;
	for (cnwK = 0; cnwK < CellposeOffered.length; cnwK++) {
		if (cnwAt >= 0) continue;
		if (ChannelContent[CellposeOffered[cnwK] - 1] == "Nucleus") cnwAt = cnwK;
	}
	if (cnwAt < 0) return;
	cnwAt = CellposeChannelScreen("Choose channel to use for nucleus segmentation", cnwAt, 1, CellposeNucleiScripted);
	CellposeNucleiCh = CellposeOffered[cnwAt];
	if (ChannelContent[CellposeNucleiCh - 1] != "Nucleus") exit("Channel " + d2s(CellposeNucleiCh, 0) + " is not set to show Nucleus in Setup, so Cellpose cannot segment nuclei on it.");
}

/* CELLPOSE-SAM'S MORE CHANNELS, a hint for the segmentation, after the nuclei channel
 * screen: Cellpose-SAM reads up to CELLPOSE_SAM_CHANNELS channels in all, in
 * any order, so any of the channels offered can go to it beside the channel
 * to segment and the nuclei channel, which are on and greyed (fixed). The
 * objects are still those of the channel to segment. cyto3 reads two, the
 * channel and the nucleus channel, so it is never asked (the helper refuses
 * more channels for it). Not asked with no channel left to add. Opens with
 * the more channels last chosen on, those still offered.
 */
function CellposeMoreWindow(cmwLines) {
	CellposeMoreCh = newArray(0);
	if (CellposeMode != "sam") return;
	cmwN = CellposeOffered.length;
	cmwFixed = newArray(cmwN);
	cmwOn = newArray(cmwN);
	cmwFixedN = 0;
	cmwWas = GetStoredParameter(cmwLines, "CellposeMoreChannels");
	cmwWasCh = CellposeChannelList(cmwWas);
	for (cmwK = 0; cmwK < cmwN; cmwK++) {
		cmwCh = CellposeOffered[cmwK];
		if (cmwCh == CellposeCellCh) cmwFixed[cmwK] = 1;
		if (CellposeNucCh > 0) {
			if (cmwCh == CellposeNucCh) cmwFixed[cmwK] = 1;
		}
		cmwFixedN = cmwFixedN + cmwFixed[cmwK];
		for (cmwJ = 0; cmwJ < cmwWasCh.length; cmwJ++) {
			if (cmwWasCh[cmwJ] == cmwCh) {
				if (cmwFixed[cmwK] == 0) cmwOn[cmwK] = 1;
			}
		}
	}
	if (cmwFixedN >= cmwN) return;
	cmwRoom = CELLPOSE_SAM_CHANNELS - cmwFixedN;
	if (cmwRoom < 1) return;
	cmwWord = "channels";
	if (cmwRoom == 1) cmwWord = "channel";
	cmwQuestion = "Choose up to " + d2s(cmwRoom, 0) + " more " + cmwWord + " to help Cellpose-SAM segment";
	cmwNote = "Cellpose-SAM reads up to " + d2s(CELLPOSE_SAM_CHANNELS, 0) + " channels. The channel to segment is always given";
	if (CellposeNucCh > 0) cmwNote = "Cellpose-SAM reads up to " + d2s(CELLPOSE_SAM_CHANNELS, 0) + " channels. The channel to segment and the nuclei channel are always given";
	cmwPicks = CellposeMoreScreen(cmwQuestion, cmwNote, cmwFixed, cmwOn, CellposeMoreScripted);
	cmwMore = newArray(cmwN);
	cmwM = 0;
	for (cmwK = 0; cmwK < cmwN; cmwK++) {
		if (cmwPicks[cmwK] == 1) {
			if (cmwFixed[cmwK] == 0) {
				cmwMore[cmwM] = CellposeOffered[cmwK];
				cmwM++;
			}
		}
	}
	if (cmwM > cmwRoom) exit("Too many channels were chosen for Cellpose-SAM:\n \n" + d2s(cmwM, 0) + " more were chosen, and " + d2s(cmwRoom, 0) + " fit.");
	//Array.trim to 0 is not one the rulebook has tested, and none chosen is the common case
	if (cmwM > 0) CellposeMoreCh = Array.trim(cmwMore, cmwM);
}

/* The more channels' screen: ChannelChoice with several channels at once
 * (spec.most), over the channel to segment's preview, closed again before
 * anything else happens, as CellposeChannelScreen's. cmsFixed and cmsOn hold 1
 * or 0 for each channel offered: fixed ones are on and greyed. Returns 1 or 0
 * for each, fixed ones on.
 */
function CellposeMoreScreen(cmsQuestion, cmsNote, cmsFixed, cmsOn, cmsScripted) {
	cmsN = CellposeOffered.length;
	cmsAt = 0;
	for (cmsK = 0; cmsK < cmsN; cmsK++) {
		if (CellposeOffered[cmsK] == CellposeCellCh) cmsAt = cmsK;
	}
	cmsHave = 0;
	cmsId = 0;
	if (cmsScripted == "") cmsHave = OpenChannelPreview(CellposeCellCh);
	if (cmsHave == 1) {
		selectImage("Channel preview");
		cmsId = getImageID();
		setBatchMode("show");
	}
	cmsRows = "";
	for (cmsK = 0; cmsK < cmsN; cmsK++) {
		cmsCh = CellposeOffered[cmsK];
		cmsC = 0;
		if (cmsHave == 1) cmsC = ActualChannel(cmsCh);
		cmsRgb = -1;
		if (ChannelColor[cmsCh - 1] != "Unchanged") cmsRgb = ColorRGB(ChannelColor[cmsCh - 1]);
		cmsLabel = JsQuote("Channel " + d2s(cmsCh, 0));
		cmsShow = JsQuote(CellposeOfferedShows[cmsK]);
		cmsState = "";
		if (cmsFixed[cmsK] == 1) cmsState = ", fixed: true";
		if (cmsFixed[cmsK] == 0) {
			if (cmsOn[cmsK] == 1) cmsState = ", on: true";
		}
		if (cmsRows != "") cmsRows = cmsRows + ", ";
		cmsRows = cmsRows + "{label: " + cmsLabel + ", shows: " + cmsShow
			+ ", c: " + d2s(cmsC, 0) + ", rgb: " + d2s(cmsRgb, 0) + cmsState + "}";
	}
	cmsY = GdWindowY();
	cmsTitle = CellposeLabel(CellposeMode);
	cmsSpec = "{title: " + JsQuote(cmsTitle) + ", question: " + JsQuote(cmsQuestion)
		+ ", channels: [" + cmsRows + "], most: " + d2s(CELLPOSE_SAM_CHANNELS, 0) + ", chosen: " + d2s(cmsAt, 0)
		+ ", methodsTitle: '', methods: [{label: 'Continue', note: " + JsQuote(cmsNote) + "}], resume: -1, resumeAt: -1"
		+ ", image: " + d2s(cmsId, 0) + ", below: true, widthFrac: 0.6"
		+ ", x: 0, y: " + d2s(cmsY, 0) + ", center: true"
		+ ", scripted: " + JsQuote(cmsScripted) + "}";
	//What the screen opens on, as the white circle screen's
	GdSpecSeen = cmsSpec;
	cmsOut = GdWindowsCall("'' + ChannelChoice.show(" + cmsSpec + ");");
	//A bare close() on the selected window, as the thresholding channel window does
	cmsOpen = 0;
	if (cmsHave == 1) cmsOpen = isOpen(cmsId);
	if (cmsOpen) {
		selectImage(cmsId);
		setBatchMode("hide");
		close();
	}
	if (cmsOut == "CANCEL") exit;
	if (cmsOut == "HEADLESS") exit("Choosing Cellpose's channels needs a screen, and this ImageJ is running without one.");
	cmsLines = split(cmsOut, "\n");
	cmsV = GetStoredParameter(cmsLines, "channels");
	cmsIdx = split(cmsV, ",");
	if (cmsV == "") cmsIdx = newArray(0);
	cmsPicks = newArray(cmsN);
	for (cmsK = 0; cmsK < cmsIdx.length; cmsK++) {
		cmsPick = parseInt(cmsIdx[cmsK]);
		if (isNaN(cmsPick)) exit("Cellpose-SAM's channel window gave an answer FluoroMAP cannot read:\n \n" + cmsOut);
		if (cmsPick < 0 || cmsPick >= cmsN) exit("Cellpose-SAM's channel window gave an answer FluoroMAP cannot read:\n \n" + cmsOut);
		cmsPicks[cmsPick] = 1;
	}
	for (cmsK = 0; cmsK < cmsN; cmsK++) {
		if (cmsFixed[cmsK] == 1) cmsPicks[cmsK] = 1;
	}
	return cmsPicks;
}

//Channel numbers from a config value, a comma between, none for "" or "0"
function CellposeChannelList(cclV) {
	if (cclV == "" || cclV == "0") return newArray(0);
	cclParts = split(cclV, ",");
	cclOut = newArray(cclParts.length);
	for (cclK = 0; cclK < cclParts.length; cclK++) {
		cclN = parseFloat(cclParts[cclK]);
		if (isNaN(cclN)) exit("This experiment's Cellpose settings name a channel this program cannot read:\n \n" + cclV);
		cclOut[cclK] = round(cclN);
	}
	return cclOut;
}

//The more channels as the config holds them, a comma between, 0 for none
function CellposeMoreText() {
	if (CellposeMoreCh.length == 0) return "0";
	cmtOut = "";
	for (cmtK = 0; cmtK < CellposeMoreCh.length; cmtK++) {
		if (cmtOut != "") cmtOut = cmtOut + ",";
		cmtOut = cmtOut + d2s(CellposeMoreCh[cmtK], 0);
	}
	return cmtOut;
}

/* The more channels' field for the helper's size and segment, after the step
 * row: their slots in the open image, a comma between, or "" with none, so the
 * command keeps its old shape
 */
function CellposeMoreField() {
	if (CellposeMoreCh.length == 0) return "";
	cmfOut = "";
	for (cmfK = 0; cmfK < CellposeMoreCh.length; cmfK++) {
		if (cmfOut != "") cmfOut = cmfOut + ",";
		cmfSlot = ActualChannel(CellposeMoreCh[cmfK]);
		cmfOut = cmfOut + d2s(cmfSlot, 0);
	}
	cmfOut = "|" + cmfOut;
	return cmfOut;
}

/* THE SMALLEST OBJECT: the same white circle screen as
 * in thresholding, FieldSizes, on the channel to segment of the first prepared
 * image that opens, with a first panel that is the size typed under the panels
 * (the block's GdSizeCustom, the field showing the chosen panel's size), since
 * no later screen shows the value to edit. The minimum applies to the
 * final objects at the size gate. It opens with nothing selected unless a size
 * chosen here is stored ("User should have to select a size if one is not
 * loaded into config"), in a key of its own, so neither CellSizeUm2's default
 * nor a value another path wrote there counts as chosen.
 */
function CellposeChooseSize(ccsLines) {
	ccsList = Array.copy(CS_SIZES);
	ccsTitle = "Smallest object area";
	if (ChannelContent[CellposeCellCh - 1] == "Nucleus") {
		ccsList = Array.copy(NF_SIZES);
		ccsTitle = "Smallest nucleus area";
	}
	ccsStored = parseFloat(GetStoredParameter(ccsLines, "CellposeChosenSizeUm2"));
	if (isNaN(ccsStored)) ccsStored = 0;
	ccsPaths = Array.copy(RelPaths);
	Array.sort(ccsPaths);
	ccsOk = 0;
	for (ccsI = 0; ccsI < ccsPaths.length && ccsOk == 0; ccsI++) {
		ccsWhy = OpenField(ccsPaths[ccsI]);
		if (ccsWhy == "") ccsOk = 1;
	}
	if (ccsOk == 0) exit("Cellpose could not open any of this run's images.");
	selectImage("Original Image");
	run("Select None");
	getPixelSize(ccsUnit, ccsPw, ccsPh);
	ccsArea = ccsPw * ccsPh;
	if (ccsArea <= 0) ccsArea = 1;
	ccsSlot = ActualChannel(CellposeCellCh);
	run("Duplicate...", "duplicate channels=" + ccsSlot);
	rename("CellRaw");
	close("Original Image");
	selectImage("CellRaw");
	ccsId = getImageID();
	MeasureViewDefault();
	ccsLo = d2s(GdBrightLo(0), 9);
	ccsHi = d2s(GdBrightTop(0), 9);
	ccsSq = " um" + fromCharCode(178);
	ccsStart = -1;
	for (ccsI = 0; ccsI < ccsList.length; ccsI++) {
		if (abs(ccsList[ccsI] - ccsStored) < 0.000001) ccsStart = ccsI + 1;
	}
	//A stored size no circle offers is the custom panel's, drawn as it opens
	ccsTyped = "";
	ccsPx0 = 0;
	ccsLabel0 = "Custom";
	if (ccsStored > 0 && ccsStart < 0) {
		ccsStart = 0;
		ccsTyped = GdSizeText(ccsStored);
		ccsPx0 = round(ccsStored / ccsArea);
		if (ccsPx0 < 1) ccsPx0 = 1;
		ccsLabel0 = "Custom, " + ccsTyped + ccsSq;
	}
	ccsPanels = "{label: " + GdJsQuote(ccsLabel0) + ", px: " + d2s(ccsPx0, 0) + "}";
	for (ccsI = 0; ccsI < ccsList.length; ccsI++) {
		ccsPx = round(ccsList[ccsI] / ccsArea);
		if (ccsPx < 1) ccsPx = 1;
		ccsName = GdSizeText(ccsList[ccsI]);
		//Each panel's size for the typed-size field, which shows the panel chosen
		ccsPanels = ccsPanels + ", {label: " + GdJsQuote(ccsName + ccsSq) + ", px: " + d2s(ccsPx, 0) + ", value: " + GdJsQuote(ccsName) + "}";
	}
	ccsNote = "The white circle at the top left is the smallest object kept. "
		+ "Click the panel with the size you want, then press " + GD_SIZE_DONE;
	ccsCustom = GdSizeCustom(ccsTyped, ccsArea, 0);
	ccsSpec = "{kind: 'sizes', title: " + GdJsQuote(ccsTitle) + ", note: " + GdJsQuote(ccsNote) + ", warning: ''"
		+ ", source: " + d2s(ccsId, 0) + ", lo: [" + ccsLo + "], hi: [" + ccsHi + "], zero: 0, bright: 0"
		+ ", panels: [" + ccsPanels + "], size: " + d2s(ccsStart, 0)
		+ ", " + ccsCustom
		+ ", noGreen: 'Click a circle first.'"
		+ ", labels: {done: " + GdJsQuote(GD_SIZE_DONE) + "}"
		+ ", " + GdPlaceSpec() + "}";
	GdSpecSeen = ccsSpec;
	ccsOut = GdScripted("sizes");
	if (ccsOut == "") ccsOut = GdWindowsCall("'' + FieldSizes.show(" + ccsSpec + ");");
	selectImage(ccsId);
	close();
	if (ccsOut == "CANCEL") exit;
	if (ccsOut == "HEADLESS") exit("Choosing the smallest object needs a screen, and this ImageJ is running without one.");
	ccsAns = split(ccsOut, "\n");
	ccsAct = GetStoredParameter(ccsAns, "button");
	if (ccsAct != GD_SIZE_DONE) exit("The smallest object screen gave an answer FluoroMAP cannot read:\n \n" + ccsOut);
	ccsAt = parseInt(GetStoredParameter(ccsAns, "size"));
	ccsValue = 0;
	if (!isNaN(ccsAt)) {
		if (ccsAt == 0) ccsValue = parseFloat(GetStoredParameter(ccsAns, "custom"));
		if (ccsAt >= 1 && ccsAt <= ccsList.length) ccsValue = ccsList[ccsAt - 1];
	}
	//To four decimals, as the config's CellSizeUm2 holds it, so every key agrees
	ccsValue = parseFloat(d2s(ccsValue, 4));
	if (isNaN(ccsValue) || ccsValue <= 0) exit("The smallest object screen gave an answer FluoroMAP cannot read:\n \n" + ccsOut);
	CellposeChosenSize = ccsValue;
	CellSizeUm2 = ccsValue;
}

/* BEFORE THE PASS: the screens and the keys on a fresh run, all kept on
 * a resumed one or a repeat, which show none of them; the install when the
 * model is not installed, on the step list's install row; the worker started;
 * the run's one size decision from up to CELLPOSE_SIZE_IMAGES prepared images
 * (CellposeSample).
 */
function CellposePrepare(cpKeep) {
	cpText = File.openAsString(StoredParameters);
	cpLines = split(cpText, "\n");
	if (cpKeep == 1) {
		//One setting per dataset: a resumed run or a repeat keeps its model, channels and size
		cpWas = GetStoredParameter(cpLines, "CellposeModel");
		cpLabel = CellposeLabel(CellposeMode);
		cpSame = 0;
		if (lengthOf(cpWas) == lengthOf(CellposeMode)) {
			if (startsWith(cpWas, CellposeMode)) cpSame = 1;
		}
		if (cpSame == 0) exit("This run was started with another Cellpose model, so its remaining images\n"
			+ "cannot be outlined like its first ones.\n \n"
			+ "Press " + cpLabel + " again and choose Overwrite results.");
		CellposeCellCh = CellMaskChannel;
		CellposeNucCh = round(parseFloat(GetStoredParameter(cpLines, "CellposeNucleusChannel")));
		if (isNaN(CellposeNucCh)) CellposeNucCh = 0;
		CellposeDiameter = parseFloat(GetStoredParameter(cpLines, "CellposeDiameter"));
		if (isNaN(CellposeDiameter)) CellposeDiameter = 0;
		CellposeMeasured = parseFloat(GetStoredParameter(cpLines, "CellposeMeasured"));
		if (isNaN(CellposeMeasured)) CellposeMeasured = 0;
		CellposeSized = round(parseFloat(GetStoredParameter(cpLines, "CellposeMeasuredImages")));
		if (isNaN(CellposeSized)) CellposeSized = 0;
		CellposeSizePx = parseFloat(GetStoredParameter(cpLines, "CellposeSizePixelUm"));
		if (isNaN(CellposeSizePx)) CellposeSizePx = 0;
		CellposeNucleiCh = round(parseFloat(GetStoredParameter(cpLines, "CellposeNucleiChannel")));
		if (isNaN(CellposeNucleiCh)) CellposeNucleiCh = 0;
		CellposeNucleiDiameter = parseFloat(GetStoredParameter(cpLines, "CellposeNucleiDiameter"));
		if (isNaN(CellposeNucleiDiameter)) CellposeNucleiDiameter = 0;
		CellposeNucleiMeasured = parseFloat(GetStoredParameter(cpLines, "CellposeNucleiMeasured"));
		if (isNaN(CellposeNucleiMeasured)) CellposeNucleiMeasured = 0;
		CellposeNucleiSized = round(parseFloat(GetStoredParameter(cpLines, "CellposeNucleiMeasuredImages")));
		if (isNaN(CellposeNucleiSized)) CellposeNucleiSized = 0;
		CellposeChosenSize = parseFloat(GetStoredParameter(cpLines, "CellposeChosenSizeUm2"));
		if (isNaN(CellposeChosenSize)) CellposeChosenSize = 0;
		cpOk = false;
		if (!isNaN(CellposeCellCh)) {
			if (CellposeCellCh >= 1 && CellposeCellCh <= ChannelsDetected) {
				if (ChannelUsed[CellposeCellCh - 1] == 1) cpOk = true;
			}
		}
		if (!cpOk) exit("This run was started on a channel that is no longer included in Setup.\n \n"
			+ "Press " + cpLabel + " again and choose Overwrite results.");
		//Cellpose-SAM's more channels, each still included, as the channel to segment is
		cpMoreWas = GetStoredParameter(cpLines, "CellposeMoreChannels");
		CellposeMoreCh = CellposeChannelList(cpMoreWas);
		if (CellposeMode != "sam") CellposeMoreCh = newArray(0);
		for (cpK = 0; cpK < CellposeMoreCh.length; cpK++) {
			cpOk = false;
			if (CellposeMoreCh[cpK] >= 1 && CellposeMoreCh[cpK] <= ChannelsDetected) {
				if (ChannelUsed[CellposeMoreCh[cpK] - 1] == 1) cpOk = true;
			}
			if (!cpOk) exit("This run was started by giving Cellpose-SAM a channel that is no longer included in Setup.\n \n"
				+ "Press " + cpLabel + " again and choose Overwrite results.");
		}
	} else {
		StepsPostBefore(PSTEP_CHANNEL, "review", "");
		CellposeChannelWindow(cpLines);
		//Then the segmentation options, written to the config: the screens after them and the pass read them there
		CellposeOptionsWindow(cpLines);
		cpText = File.openAsString(StoredParameters);
		cpLines = split(cpText, "\n");
		CellposeChooseSize(cpLines);
		CellposeNucleiWindow(cpLines);
		/* The one channel chosen is what Cellpose gets beside the channel it
		 * segments, and nothing with none chosen: more than one channel can be set
		 * to show Nucleus, so this is never picked for the operator
		 */
		CellposeNucCh = CellposeNucleiCh;
		//Then Cellpose-SAM's more channels, beside those two
		CellposeMoreWindow(cpLines);
	}
	cpModelWord = CellposeLabel(CellposeMode);
	StepsPost(PSTEP_CHANNEL, "done", cpModelWord);
	/* The install on its own row, then THE PASS'S ROW FROM HERE ON, with the
	 * helper's clock on it: without one it sits on "starting" for a long time
	 * with nothing to say the run is working
	 */
	CellposeReady(cpKeep, PSTEP_THRESH, PSTEP_PASS);
	if (cpKeep == 1) return;
	SplitMethod = SPLIT_CELLPOSE;
	SplitEdge = CellposeEdgeOf(cpLines);
	SplitNucChannel = CellposeNucleiCh;
	SplitKeepNoNucleus = 1;
	if (CellposeNucleiCh > 0) SplitKeepNoNucleus = CellposeKeepNoNucleus(cpLines);
	cpPatch = "CellMaskChannel=" + d2s(CellposeCellCh, 0) + "\n";
	cpPatch = cpPatch + "CellSizeUm2=" + CellSizeUm2 + "\n";
	cpMore = SplitSettings();
	cpPatch = cpPatch + cpMore;
	cpMore = CellposeSettings();
	cpPatch = cpPatch + cpMore;
	ConfigPatch(StoredParameters, cpPatch);
	//The pass segments with the settings as the config holds them, as after the thresholding
	ReadSettingsFile();
}

/* CELLPOSE MADE READY, for the branch (CellposePrepare) and Cellpose borders
 * (CpBordersReady) alike: the helper loaded, the install when the model is not
 * installed, posted on crInstallRow, the worker started, and the size decision
 * (CellposeSample), each posted on crRow with the helper's clock. Every call
 * that runs Cellpose is given that row (CellposeStepRow), and the helper adds
 * the time spent to the words posted last: "3 of 40, 1 min 5 s". An install
 * row of its own is posted done; one shared with crRow runs on into the start.
 * The channels, crKeep's kept keys and CellposeMode are set by the caller.
 */
function CellposeReady(crKeep, crInstallRow, crRow) {
	CellposeStepRow = crRow;
	CellposeLoad();
	crRoot = CellposeRoot();
	crStatus = CellposeCall("status|" + crRoot + "|" + CellposeMode);
	if (startsWith(crStatus, "OK|install|")) {
		crMb = substring(crStatus, lengthOf("OK|install|"));
		//0 MB is the GPU's test alone (the helper's status). A row of its own is named Installing Cellpose
		crWord = "about " + crMb + " MB to download";
		if (crMb == "0") crWord = "testing the GPU";
		else if (crInstallRow == crRow) crWord = "installing Cellpose, " + crWord;
		StepsPost(crInstallRow, "running", crWord);
		crIn = CellposeCallRaw("install|" + crRoot + "|" + CellposeMode + "|" + d2s(crInstallRow, 0));
		if (startsWith(crIn, "NONET|")) CellposeStopOffline(crMb);
		if (startsWith(crIn, "NOSPACE|")) CellposeStopSpace(crIn);
		if (!startsWith(crIn, "OK|")) exit("Cellpose could not be installed:\n" + substring(crIn, indexOf(crIn, "|") + 1));
		if (crInstallRow != crRow) StepsPost(crInstallRow, "done", "installed");
	}
	StepsPost(crRow, "running", "starting Cellpose");
	crT0 = getTime();
	CellposeStarted = CellposeCall("start|" + crRoot + "|" + CellposeMode + "|" + d2s(crRow, 0));
	CellposeStartMs = getTime() - crT0;
	/* The pixel size off one prepared image, and the run's one size decision off
	 * up to ten. A resumed run or a repeat keeps the decision it started with:
	 * cyto3's diameter, and Cellpose-SAM's scale, whose 0 means no rescale
	 */
	crWant = 1;
	if (crKeep == 0) crWant = CELLPOSE_SIZE_IMAGES;
	if (CellposeMode == "cyto3") {
		if (CellposeDiameter <= 0) crWant = CELLPOSE_SIZE_IMAGES;
	}
	//The measuring is not a step of its own: the record says what it decided
	CellposeSample(crWant);
}

/* CELLPOSE BORDERS MADE READY: after the method screen on a fresh run, on the
 * Splitting row (cbrKeep 0), and before the pass on a resumed run or a
 * repeat, on the pass's row (cbrKeep 1), which keep the config's size
 * decision. Cellpose is given the thresholding channel to segment and, when
 * the run reads nuclei, the nucleus channel beside it, and nothing more: no
 * nuclei pass of its own and no more channels. A way back to the method
 * screen does not make it ready again unless the model or the channels
 * changed (CpBordersReadyKey): the worker stays up, and the size decision
 * reads only the images. The keys into the config (WriteSplitSettings).
 */
function CpBordersReady(cbrKeep) {
	CellposeCellCh = CellMaskChannel;
	CellposeNucCh = 0;
	cbrNuc = NucleiRead();
	if (cbrNuc) CellposeNucCh = SplitNucChannel;
	CellposeNucleiCh = 0;
	CellposeNucleiDiameter = 0;
	CellposeNucleiMeasured = 0;
	CellposeNucleiSized = 0;
	CellposeMoreCh = newArray(0);
	CellposeChosenSize = 0;
	/* The kept model, off the config: on this branch the main body has emptied
	 * the CellposeMode that ReadSettingsFile read (CellposeModeOf), and only the
	 * method screen, which kept settings never show, sets it again
	 */
	if (cbrKeep == 1) {
		cbrText = File.openAsString(StoredParameters);
		cbrLines = split(cbrText, "\n");
		cbrWas = GetStoredParameter(cbrLines, "CellposeModel");
		if (!CellposeKnown(cbrWas)) exit("This run splits touching objects with Cellpose borders, but its settings name no Cellpose model.\n \n"
			+ "Run Image processing again and choose Overwrite results.");
		CellposeMode = cbrWas;
	}
	cbrKey = CellposeMode + "|" + d2s(CellposeCellCh, 0) + "|" + d2s(CellposeNucCh, 0);
	if (cbrKeep == 0) {
		if (cbrKey == CpBordersReadyKey) return;
		CellposeDiameter = 0;
		CellposeMeasured = 0;
		CellposeSized = 0;
		CellposeReady(0, PSTEP_SPLIT, PSTEP_SPLIT);
		StepsPost(PSTEP_SPLIT, "review", "");
	} else {
		CellposeDiameter = parseFloat(GetStoredParameter(cbrLines, "CellposeDiameter"));
		if (isNaN(CellposeDiameter)) CellposeDiameter = 0;
		CellposeMeasured = parseFloat(GetStoredParameter(cbrLines, "CellposeMeasured"));
		if (isNaN(CellposeMeasured)) CellposeMeasured = 0;
		CellposeSized = round(parseFloat(GetStoredParameter(cbrLines, "CellposeMeasuredImages")));
		if (isNaN(CellposeSized)) CellposeSized = 0;
		CellposeSizePx = parseFloat(GetStoredParameter(cbrLines, "CellposeSizePixelUm"));
		if (isNaN(CellposeSizePx)) CellposeSizePx = 0;
		CellposeReady(1, PSTEP_PASS, PSTEP_PASS);
	}
	CpBordersReadyKey = cbrKey;
	WriteSplitSettings();
}

/* Cellpose's cells on the open field for Cellpose borders' split, as 16-bit
 * labels titled "SpCpLabels" (Cellpose.groovy's segment, handed a label image
 * and no mask): the thresholding channel, and the nucleus channel beside it
 * when the run reads nuclei (CpBordersReady), at the run's size decision. A
 * series is given its maximum over time, the projection its mask and
 * landscape are made from (SpLandscape). Kept for the field under the cache's
 * key (SpCacheClear closes it), so a preview's renders after the first,
 * keyed on the model, the size and the channels, run no Cellpose:
 * cblKeep. In the pass (CpBordersInPass) the helper's clock is on the pass's
 * row and the time goes to the record's (CellposeTimeLines). In the preview
 * the ImageJ status bar carries the clock, and the kept window's grey line
 * says Cellpose is running.
 */
function CpBordersLabels(cblKeep) {
	selectImage("Original Image");
	run("Select None");
	getDimensions(cblW, cblH, cblC, cblZ, cblT);
	getPixelSize(cblUnit, cblPw, cblPh);
	cblSize = CellposeImageSize(CellposeDiameter, CellposeMeasured, cblPw, cblPh);
	cblKey = CellposeMode + "|" + d2s(cblSize, 4) + "|" + d2s(CellposeCellCh, 0) + "|" + d2s(CellposeNucCh, 0)
		+ "|" + d2s(cblW, 0) + "x" + d2s(cblH, 0);
	if (cblKeep) {
		if (SpCacheHas("SpCpLabels", cblKey)) return "SpCpLabels";
	}
	SpCloseNamed("SpCpLabels");
	SpCloseNamed("SpCpProj");
	cblSrc = "Original Image";
	if (cblT > 1) {
		selectImage("Original Image");
		run("Z Project...", "projection=[Max Intensity]");
		rename("SpCpProj");
		cblSrc = "SpCpProj";
	}
	selectImage(cblSrc);
	run("Select None");
	cblId = getImageID();
	newImage("SpCpLabels", "16-bit black", cblW, cblH, 1);
	cblLab = getImageID();
	cblCell = ActualChannel(CellposeCellCh);
	cblNuc = 0;
	if (CellposeNucCh > 0) cblNuc = ActualChannel(CellposeNucCh);
	cblRow = -2;
	if (CpBordersInPass == 1) cblRow = PSTEP_PASS;
	if (cblKeep) SpPaneSay(CPB_BUSY);
	cblT0 = getTime();
	cblOut = CellposeCall("segment|" + d2s(cblId, 0) + "|" + d2s(cblCell, 0) + "|" + d2s(cblNuc, 0) + "|" + d2s(cblSize, 4)
		+ "|0|" + d2s(cblLab, 0) + "|" + d2s(cblRow, 0));
	if (CpBordersInPass == 1) {
		cblF = split(cblOut, "|");
		CellposePassNet = CellposePassNet + parseFloat(cblF[4]);
		CellposePassBuild = CellposePassBuild + parseFloat(cblF[5]);
		CellposePassMs = CellposePassMs + getTime() - cblT0;
		CellposePassTimed = CellposePassTimed + 1;
	}
	if (cblKeep) SpPaneSay(SP_PANE_BUSY);
	SpCloseNamed("SpCpProj");
	SpCacheSet("SpCpLabels", cblKey);
	selectImage("SpCpLabels");
	return "SpCpLabels";
}

/* THE EDGE RULE IS THE OPERATOR'S, since neither model has one:
 * the config's CellposeEdge, the
 * segmentation options' Cells at the image edge row (CellposeOptionsWindow),
 * one of the method screen's three tokens, read
 * as the method screen's are (SpEdge): Whole, Exclude only cut off objects (a
 * nucleus touching the edge is cut off; any other object is kept when at least
 * 0.6 of the median object away from the edge and the edge is at most 10% of
 * its outline); Remove, every object touching the edge; Keep, none. Absent is
 * Whole, the default; any other value is refused, never guessed.
 */
function CellposeEdgeOf(ceLines) {
	ceV = GetStoredParameter(ceLines, "CellposeEdge");
	if (ceV == "") return SPLIT_EDGE_WHOLE;
	ceTok = newArray(SPLIT_EDGE_WHOLE, SPLIT_EDGE_REMOVE, SPLIT_EDGE_KEEP);
	for (ceI = 0; ceI < ceTok.length; ceI++) {
		if (lengthOf(ceV) == lengthOf(ceTok[ceI])) {
			if (startsWith(ceV, ceTok[ceI])) return ceTok[ceI];
		}
	}
	exit("The Cells at the image edge setting reads \"" + ceV + "\", which Cellpose segmentation cannot use.\n \n"
		+ "Press the Cellpose model again and choose it on the Segmentation options window.");
}

/* The segmentation options' No-nucleus handling: 1 for Keep objects, 0 for
 * Exclude objects, the default and the reading of an absent key. Any other
 * value is refused.
 */
function CellposeKeepNoNucleus(cknLines) {
	cknV = GetStoredParameter(cknLines, "CellposeNoNucleus");
	if (cknV == "" || cknV == "Exclude") return 0;
	if (cknV == "Keep") return 1;
	exit("The No-nucleus handling setting reads \"" + cknV + "\", which Cellpose segmentation cannot use.\n \n"
		+ "Press the Cellpose model again and choose it on the Segmentation options window.");
}

//The median of an array, 0 for an empty one
function CellposeMedian(cmdV) {
	if (cmdV.length == 0) return 0;
	cmdS = Array.copy(cmdV);
	Array.sort(cmdS);
	cmdMid = floor(cmdS.length / 2);
	cmdOut = cmdS[cmdMid];
	if (cmdS.length % 2 == 0) cmdOut = (cmdS[cmdMid - 1] + cmdS[cmdMid]) / 2;
	return cmdOut;
}

/* With cpsN above 1, the run's ONE size decision, off up to cpsN prepared
 * images (the helper's size), and likewise for the nuclei channel alone when
 * one is segmented. For cyto3 the median of its size model
 * is the run's diameter. For Cellpose-SAM
 * each image gives the median object of a pass at a third of the scale, or of
 * one at an eighth when its cells are very large (the helper's size), and an
 * image where neither finds any gives none: when their median is over
 * CELLPOSE_RESCALE_OVER_PX, every image runs at the diameter that scales it to
 * CELLPOSE_RESCALE_TO_PX, and otherwise at the image's own scale (diameter 0).
 */
function CellposeSample(cpsN) {
	/* The same images every run, so a second run of an experiment reaches the
	 * same decision: evenly spaced through the sorted image list, then the rest
	 * in order, for when one will not open
	 */
	cpsPaths = Array.copy(RelPaths);
	Array.sort(cpsPaths);
	cpsCount = cpsPaths.length;
	cpsOrder = newArray(cpsCount);
	cpsTaken = newArray(cpsCount);
	cpsAt = 0;
	for (cpsI = 0; cpsI < cpsN && cpsI < cpsCount; cpsI++) {
		cpsPick = floor(cpsI * cpsCount / cpsN);
		if (cpsCount <= cpsN) cpsPick = cpsI;
		if (cpsTaken[cpsPick] == 1) continue;
		cpsTaken[cpsPick] = 1;
		cpsOrder[cpsAt] = cpsPick;
		cpsAt++;
	}
	for (cpsI = 0; cpsI < cpsCount; cpsI++) {
		if (cpsTaken[cpsI] == 1) continue;
		cpsOrder[cpsAt] = cpsI;
		cpsAt++;
	}
	cpsDiams = newArray(0);
	cpsNuclei = newArray(0);
	cpsArea = 0;
	if (cpsN > 1) CellposeSizePx = 0;
	cpsTried = 0;
	//How many images are measured, for the step list's row
	cpsOf = cpsN;
	if (cpsCount < cpsOf) cpsOf = cpsCount;
	for (cpsI = 0; cpsI < cpsCount; cpsI++) {
		if (cpsTried >= cpsN && cpsArea > 0) continue;
		/* The pass's row, the image about to be measured, opened as part of it;
		 * the helper's clock adds the time spent (CellposePrepare). An image that
		 * will not open posts the same words again for the next
		 */
		if (cpsN > 1) {
			if (cpsTried < cpsN) {
				cpsWord = "object size, " + d2s(cpsTried + 1, 0) + " of " + d2s(cpsOf, 0);
				StepsPost(CellposeStepRow, "running", cpsWord);
			}
		}
		cpsWhy = OpenField(cpsPaths[cpsOrder[cpsI]]);
		if (cpsWhy != "") continue;
		selectImage("Original Image");
		cpsId = getImageID();
		getPixelSize(cpsUnit, cpsPw, cpsPh);
		if (cpsArea == 0) {
			cpsArea = cpsPw * cpsPh;
			if (cpsArea <= 0) cpsArea = 1;
		}
		//A kept size is measured on no image: one that opens is enough
		if (cpsN < 2) cpsTried++;
		if (cpsN > 1) {
			if (cpsTried < cpsN) {
				cpsTried++;
				if (CellposeSizePx <= 0) CellposeSizePx = parseFloat(d2s(sqrt(cpsArea), 9));
				//This image's pixels in the first one's, 1 at the same pixel size
				cpsScale = CellposePxScale(cpsPw, cpsPh);
				/* A time series on the projection the pass segments (CellposeMask,
				 * CpBordersLabels), not its first frame: cells that move cover more
				 * of it, and one dark at the start is not in frame 1 at all
				 */
				getDimensions(cpsW, cpsH, cpsC, cpsZ, cpsT);
				if (cpsT > 1) {
					run("Z Project...", "projection=[Max Intensity]");
					rename("CellposeSizeProj");
					cpsId = getImageID();
				}
				cpsNuc = 0;
				if (CellposeNucCh > 0) cpsNuc = ActualChannel(CellposeNucCh);
				cpsCell = ActualChannel(CellposeCellCh);
				//Cellpose-SAM's more channels last, as the pass gives them (CellposeMoreField)
				cpsMore = CellposeMoreField();
				//The image's calls timed together, its nuclei's too (THE TIMES)
				cpsT0 = getTime();
				cpsOut = CellposeCall("size|" + d2s(cpsId, 0) + "|" + d2s(cpsCell, 0) + "|" + d2s(cpsNuc, 0) + "|" + d2s(CellposeStepRow, 0) + cpsMore);
				cpsF = split(cpsOut, "|");
				//Assigned first: a call is not passed into Array.concat where it stands [rulebook]
				cpsD = parseFloat(cpsF[1]);
				cpsD = cpsD / cpsScale;
				if (cpsD > 0) cpsDiams = Array.concat(cpsDiams, cpsD);
				CellposeSizeNet = CellposeSizeNet + parseFloat(cpsF[3]);
				CellposeSizeBuild = CellposeSizeBuild + parseFloat(cpsF[4]);
				if (CellposeNucleiCh > 0) {
					if (channelPosition[CellposeNucleiCh - 1] >= 1) {
						cpsSlot = ActualChannel(CellposeNucleiCh);
						cpsOut = CellposeCall("size|" + d2s(cpsId, 0) + "|" + d2s(cpsSlot, 0) + "|0|" + d2s(CellposeStepRow, 0));
						cpsF = split(cpsOut, "|");
						cpsD = parseFloat(cpsF[1]);
						cpsD = cpsD / cpsScale;
						if (cpsD > 0) cpsNuclei = Array.concat(cpsNuclei, cpsD);
						CellposeSizeNet = CellposeSizeNet + parseFloat(cpsF[3]);
						CellposeSizeBuild = CellposeSizeBuild + parseFloat(cpsF[4]);
					}
				}
				CellposeSizeMs = CellposeSizeMs + getTime() - cpsT0;
				CellposeSizeTimed = CellposeSizeTimed + 1;
				if (cpsT > 1) close("CellposeSizeProj");
			}
		}
		close("Original Image");
	}
	if (cpsArea == 0) exit("Cellpose could not open any of this run's images.");
	if (cpsN > 1) {
		if (cpsDiams.length == 0 && CellposeMode == "cyto3") exit("cyto3 could not measure the object size on any of this run's images.");
		cpsMedian = CellposeMedian(cpsDiams);
		cpsNucMedian = CellposeMedian(cpsNuclei);
		CellposeNucleiMeasured = parseFloat(d2s(cpsNucMedian, 4));
		CellposeNucleiSized = cpsNuclei.length;
		CellposeNucleiDiameter = CellposeNucleiMeasured;
		if (CellposeMode == "sam") {
			CellposeNucleiDiameter = 0;
			if (CellposeNucleiMeasured > CELLPOSE_RESCALE_OVER_PX) CellposeNucleiDiameter = parseFloat(d2s(CellposeNucleiMeasured * 30 / CELLPOSE_RESCALE_TO_PX, 4));
		}
		//To four decimals here, so a resumed run reads back the number the pass used
		CellposeMeasured = parseFloat(d2s(cpsMedian, 4));
		CellposeSized = cpsDiams.length;
		if (CellposeMode == "cyto3") CellposeDiameter = CellposeMeasured;
		if (CellposeMode == "sam") {
			CellposeDiameter = 0;
			if (CellposeMeasured > CELLPOSE_RESCALE_OVER_PX) CellposeDiameter = parseFloat(d2s(CellposeMeasured * 30 / CELLPOSE_RESCALE_TO_PX, 4));
		}
	}
}

/* How many of an image's pixels one pixel of the measured size covers
 * (CellposeSizePx): 1 at the same pixel size, 2 for an image at half of it. A
 * difference under 0.1% is a rounding in the file, so it is 1 too
 */
function CellposePxScale(cxsPw, cxsPh) {
	if (CellposeSizePx <= 0) return 1;
	cxsHere = sqrt(cxsPw * cxsPh);
	if (isNaN(cxsHere) || cxsHere <= 0) return 1;
	cxsOut = CellposeSizePx / cxsHere;
	if (abs(cxsOut - 1) < 0.001) return 1;
	return cxsOut;
}

/* The size Cellpose is given on an image of this pixel size, off the run's own
 * (cisDiam) and what was measured (cisMeas): the same physical size on every
 * image. Cellpose-SAM's is a scale that is on only over
 * CELLPOSE_RESCALE_OVER_PX, so it is decided on the image's own pixels
 */
function CellposeImageSize(cisDiam, cisMeas, cisPw, cisPh) {
	cisScale = CellposePxScale(cisPw, cisPh);
	if (cisScale == 1) return cisDiam;
	CellposeSizeVaried = 1;
	if (CellposeMode != "sam") return cisDiam * cisScale;
	cisHere = cisMeas * cisScale;
	if (cisHere <= CELLPOSE_RESCALE_OVER_PX) return 0;
	return cisHere * 30 / CELLPOSE_RESCALE_TO_PX;
}

/* THE MASK, in place of the threshold chain and the split: "CellArea", 8-bit,
 * calibrated as the field, from Cellpose's labels as the helper draws them
 * (255 on every object, a one-pixel line between two that touch). With a
 * nuclei channel, Cellpose's second pass as CELLPOSE_NUC_LABELS, 16-bit, for the
 * edge and no-nucleus rules, closed once they have read it. An image without
 * that channel gets none, and SplitInPass takes it out of the run. The pass's
 * edge rule, no-nucleus rule and size gate follow (SplitMask's Cellpose
 * shortcut, CellSizeGate).
 */
function CellposeMask() {
	selectImage("Original Image");
	run("Select None");
	cmId = getImageID();
	cmW = getWidth();
	cmH = getHeight();
	getPixelSize(cmUnit, cmPw, cmPh);
	newImage("CellArea", "8-bit black", cmW, cmH, 1);
	setVoxelSize(cmPw, cmPh, 1, cmUnit);
	cmMask = getImageID();
	cmNuc = 0;
	if (CellposeNucCh > 0) cmNuc = ActualChannel(CellposeNucCh);
	cmCell = ActualChannel(CellposeCellCh);
	cmSize = CellposeImageSize(CellposeDiameter, CellposeMeasured, cmPw, cmPh);
	cmDiam = d2s(cmSize, 4);
	/* PSTEP_PASS: the helper's clock adds the time spent to the image's words on
	 * the row (CellposePrepare). Then Cellpose-SAM's more channels, with none
	 * nothing (CellposeMoreField). The nuclei pass below has neither beside it
	 */
	cmMore = CellposeMoreField();
	//The image's calls timed together, its nuclei's too (THE TIMES)
	cmT0 = getTime();
	cmOut = CellposeCall("segment|" + d2s(cmId, 0) + "|" + d2s(cmCell, 0) + "|" + d2s(cmNuc, 0) + "|" + cmDiam + "|" + d2s(cmMask, 0) + "|0|" + d2s(PSTEP_PASS, 0) + cmMore);
	cmF = split(cmOut, "|");
	CellposePassNet = CellposePassNet + parseFloat(cmF[4]);
	CellposePassBuild = CellposePassBuild + parseFloat(cmF[5]);
	CellposeNoneRow = "";
	if (parseInt(cmF[1]) == 0) {
		cmName = CsvSafe(ImageName);
		cmCondition = CsvSafe(substring(ConditionFolder, 0, lengthOf(ConditionFolder) - 1));
		CellposeNoneRow = cmName + "," + cmCondition;
	}
	if (CellposeNucleiCh > 0) {
		if (channelPosition[CellposeNucleiCh - 1] >= 1) {
			newImage(CELLPOSE_NUC_LABELS, "16-bit black", cmW, cmH, 1);
			cmLabels = getImageID();
			cmSlot = ActualChannel(CellposeNucleiCh);
			cmSize = CellposeImageSize(CellposeNucleiDiameter, CellposeNucleiMeasured, cmPw, cmPh);
			cmOut = CellposeCall("segment|" + d2s(cmId, 0) + "|" + d2s(cmSlot, 0) + "|0|" + d2s(cmSize, 4) + "|0|" + d2s(cmLabels, 0) + "|" + d2s(PSTEP_PASS, 0));
			cmF = split(cmOut, "|");
			CellposePassNet = CellposePassNet + parseFloat(cmF[4]);
			CellposePassBuild = CellposePassBuild + parseFloat(cmF[5]);
		}
	}
	CellposePassMs = CellposePassMs + getTime() - cmT0;
	CellposePassTimed = CellposePassTimed + 1;
	selectImage("CellArea");
	run("Select None");
}

/* The row CellposeMask held, written once its image is saved, as the edge
 * rows are (SpEdgeRowsFlush). The first row starts the CSV, so a run whose
 * every image has cells writes none.
 */
function CellposeNoneFlush() {
	if (CellposeNoneRow != "") {
		EnsureDocCsvHeader(CELLPOSE_NONE_CSV, CELLPOSE_NONE_CSV_HEAD);
		AppendDocRow(CELLPOSE_NONE_CSV, CellposeNoneRow);
	}
	CellposeNoneRow = "";
}

/* The end-of-run window's paragraph on the images Cellpose found no cell in,
 * of the cnwImages processed, "" with none.
 * Counted off the CSV, not this session, so a resumed run counts them all. An
 * image served again after a crash may hold two rows, and counts once.
 * The size step and Cellpose's own limit both lose a cell that fills the
 * picture, which is why Hand-drawn is named (guidelines, Known gaps).
 */
function CellposeNoneWords(cnwImages) {
	cnwPath = DocFile(CELLPOSE_NONE_CSV);
	if (!File.exists(cnwPath)) return "";
	if (cnwImages == 0) return "";
	cnwRows = split(File.openAsString(cnwPath), "\n\r");
	Array.sort(cnwRows);
	cnwNone = 0;
	cnwLast = "";
	for (cnwI = 0; cnwI < cnwRows.length; cnwI++) {
		if (cnwRows[cnwI] == CELLPOSE_NONE_CSV_HEAD) continue;
		if (cnwRows[cnwI] == cnwLast) continue;
		cnwLast = cnwRows[cnwI];
		cnwNone++;
	}
	if (cnwNone == 0) return "";
	cnwHead = "Cellpose found no cells in " + d2s(cnwNone, 0) + " of " + d2s(cnwImages, 0) + " images, listed in Diagnostics/" + CELLPOSE_NONE_CSV + ".";
	if (cnwNone >= cnwImages) {
		cnwHead = "Cellpose found no cells in any of the " + d2s(cnwImages, 0) + " images.";
		if (cnwImages == 1) cnwHead = "Cellpose found no cells in the image.";
	}
	return "\n \n" + cnwHead + "\nCheck that the channel you segmented shows the cells."
		+ "\nCellpose can miss a cell that fills most of the picture.\nIf your pictures are cropped to one cell, use Hand-drawn.";
}

//The root the main menu passes, as CompiledLoad reads it, with forward slashes
function CellposeRoot() {
	crR = getArgument();
	crR = replace(crR, "\\\\", "/");
	if (!endsWith(crR, "/")) crR = crR + "/";
	return crR;
}

//Shared scripts/Cellpose.groovy, from FluoroMAP's compiled helpers (CompiledLoad)
function CellposeLoad() {
	CompiledLoad("Cellpose.groovy", "FluoroMapCellpose", "cellpose", "Cellpose");
}

//The helper's answer as it is: install answers NONET and NOSPACE, which the caller words
function CellposeCallRaw(ccArgs) {
	CellposeLoad();
	//Assigned: a bare call() prints what it returns to the Log
	ccOld = call("java.lang.System.setProperty", "fluoromap.cellpose.args", ccArgs);
	ccOut = call("ij.IJ.getProperty", "fluoromap.cellpose.obj");
	return ccOut;
}

//The helper's answer, or a stop that says what failed
function CellposeCall(ccArgs) {
	ccOut = CellposeCallRaw(ccArgs);
	if (startsWith(ccOut, "OK|")) return ccOut;
	ccOn = "";
	if (startsWith(ccArgs, "segment") || startsWith(ccArgs, "size")) ccOn = " on " + File.name;
	ccAt = indexOf(ccOut, "Cellpose failed: ");
	if (ccAt >= 0) ccAt = ccAt + lengthOf("Cellpose failed: ");
	else ccAt = indexOf(ccOut, "|") + 1;
	ccWhy = substring(ccOut, ccAt);
	exit("Cellpose failed" + ccOn + ":\n" + ccWhy + "\n \nDetails for a bug report: [" + ccArgs + "]");
}

function CellposeStopOffline(csoMb) {
	csoModel = CellposeLabel(CellposeMode);
	exit(csoModel + " is not installed on this computer yet, and FluoroMAP could not reach\n"
		+ "the internet to install it.\n \n"
		+ "Its first run downloads about " + csoMb + " MB once: Python, Cellpose and the model,\n"
		+ "and PyTorch for the GPU where this computer has one it can use.\n"
		+ "Connect this computer to the internet, then " + CellposeAgainWords() + ".\n \n"
		+ "If your network needs a proxy, set it in Fiji under Edit > Options > Proxy Settings.");
}

function CellposeStopSpace(cssAnswer) {
	cssF = split(cssAnswer, "|");
	cssModel = CellposeLabel(CellposeMode);
	exit(cssModel + " needs about " + cssF[1] + " MB of free disk space to install, and your user\n"
		+ "folder's drive has " + cssF[2] + " MB free.\n \n"
		+ "Free some space, then " + CellposeAgainWords() + ".");
}

//How to start again after a failed install: the model's button on the branch, Image processing under Cellpose borders
function CellposeAgainWords() {
	cawOut = "run Image processing again";
	if (CellposeBranch == 1) cawOut = "press " + CellposeLabel(CellposeMode) + " again";
	return cawOut;
}

//The keys a repeat replays, beside the splitting keys
function CellposeSettings() {
	csOut = "CellposeModel=" + CellposeMode + "\n";
	csOut = csOut + "CellposeNucleusChannel=" + d2s(CellposeNucCh, 0) + "\n";
	csOut = csOut + "CellposeDiameter=" + d2s(CellposeDiameter, 4) + "\n";
	csOut = csOut + "CellposeMeasured=" + d2s(CellposeMeasured, 4) + "\n";
	csOut = csOut + "CellposeMeasuredImages=" + d2s(CellposeSized, 0) + "\n";
	csOut = csOut + "CellposeSizePixelUm=" + d2s(CellposeSizePx, 9) + "\n";
	csOut = csOut + "CellposeNucleiChannel=" + d2s(CellposeNucleiCh, 0) + "\n";
	csOut = csOut + "CellposeNucleiDiameter=" + d2s(CellposeNucleiDiameter, 4) + "\n";
	csOut = csOut + "CellposeNucleiMeasured=" + d2s(CellposeNucleiMeasured, 4) + "\n";
	csOut = csOut + "CellposeNucleiMeasuredImages=" + d2s(CellposeNucleiSized, 0) + "\n";
	csOut = csOut + "CellposeChosenSizeUm2=" + d2s(CellposeChosenSize, 6) + "\n";
	csMore = CellposeMoreText();
	csOut = csOut + "CellposeMoreChannels=" + csMore + "\n";
	return csOut;
}

//A measured size's " (26.0 um)" for the record, and that each image got it at its own pixel size when they differ
function CellposeUmWords(cuwPx) {
	if (CellposeSizePx <= 0) return "";
	cuwOut = " (" + d2s(cuwPx * CellposeSizePx, 1) + " um)";
	if (CellposeSizeVaried == 1) cuwOut = " (" + d2s(cuwPx * CellposeSizePx, 1) + " um, given in each image's own pixels)";
	return cuwOut;
}

/* The record's line for Cellpose-SAM's one size decision (CellposeSample), for
 * the objects or the nuclei: the median they measured, and the size they were
 * rescaled to when they were. A pass that found nothing says so.
 */
function CellposeSamSizeLine(cslHead, cslMeas, cslSized, cslDiam) {
	if (cslSized == 0) {
		cslOut = "    " + cslHead + ": none found, not rescaled\n";
		return cslOut;
	}
	cslUm = CellposeUmWords(cslMeas);
	cslOut = "    " + cslHead + ": " + d2s(cslMeas, 1) + " px" + cslUm;
	if (cslDiam > 0) cslOut = cslOut + ", rescaled to " + d2s(CELLPOSE_RESCALE_TO_PX, 0) + " px";
	cslOut = cslOut + "\n";
	return cslOut;
}

/* The Segmentation record's Cellpose section: the model and weights by
 * checksum, the software the helper started, the channels, the size, the
 * size cutoff ("Size cutoff"), the times and what to cite.
 * Cellpose's own thresholds are fixed, so the record writes none.
 */
/* The device Cellpose ran on, as the helper says now (its GPU ROUTES): the
 * CPU with its threads, or the GPU by its card's name. A run whose GPU failed
 * ends on the CPU, and CellposeGpuLine says why
 */
function CellposeDeviceWords(cdStart, cdThreads) {
	cdF = split(CellposeCall("device"), "|");
	cdDev = cdStart;
	if (cdF[1] != "none") cdDev = cdF[1];
	if (startsWith(cdDev, "GPU ")) return "on the GPU, " + substring(cdDev, 4);
	return "on the CPU with " + cdThreads + " threads";
}

//The torch of the environment that ran last, the GPU's or the CPU's after a fall back, else start's
function CellposeTorchWords(ctStart) {
	ctF = split(CellposeCall("device"), "|");
	if (ctF.length < 4) return ctStart;
	if (ctF[3] == "-") return ctStart;
	return ctF[3];
}

//Why a machine with a GPU route ran on the CPU, or nothing
function CellposeGpuLine() {
	cgF = split(CellposeCall("device"), "|");
	if (cgF.length < 3) return "";
	if (cgF[2] == "-") return "";
	return "    GPU: " + cgF[2] + "\n";
}

function CellposeRecordLines() {
	crF = split(CellposeStarted, "|");
	crModel = CellposeLabel(CellposeMode);
	crOut = "  Cellpose\n";
	crOut = crOut + "    Model: " + crModel + ", weights " + crF[1] + " (SHA-256 " + crF[2] + ")\n";
	crOut = crOut + "    Software: Cellpose " + crF[3] + ", torch " + CellposeTorchWords(crF[4]) + ", Python " + crF[5]
		+ ", " + CellposeDeviceWords(crF[6], crF[7]) + ", through Appose\n";
	crOut = crOut + CellposeGpuLine();
	crCell = ChannelShowsLabel(ChannelContent[CellposeCellCh - 1]);
	crOut = crOut + "    Outlined channel: Channel " + d2s(CellposeCellCh, 0) + " (" + crCell + ")\n";
	if (CellposeNucCh > 0) crOut = crOut + "    Nucleus channel given to Cellpose: Channel " + d2s(CellposeNucCh, 0) + "\n";
	if (CellposeNucCh == 0) crOut = crOut + "    Nucleus channel given to Cellpose: none\n";
	//Cellpose-SAM's more channels (CellposeMoreWindow): cyto3 takes none, so says nothing of them
	if (CellposeMode == "sam") {
		crMore = "none";
		for (crK = 0; crK < CellposeMoreCh.length; crK++) {
			crMc = CellposeMoreCh[crK];
			crMs = ChannelShowsLabel(ChannelContent[crMc - 1]);
			if (crK == 0) crMore = "";
			if (crK > 0) crMore = crMore + ", ";
			crMore = crMore + "Channel " + d2s(crMc, 0) + " (" + crMs + ")";
		}
		crOut = crOut + "    More channels given to Cellpose: " + crMore + "\n";
	}
	if (CellposeMode == "sam") {
		crSize = CellposeSamSizeLine("Object size", CellposeMeasured, CellposeSized, CellposeDiameter);
		crOut = crOut + crSize;
	}
	if (CellposeMode == "cyto3") {
		crUm = CellposeUmWords(CellposeDiameter);
		crOut = crOut + "    Object size: " + d2s(CellposeDiameter, 1) + " px" + crUm + "\n";
	}
	/* Under Cellpose borders the nuclei are the finder's and the size cutoff
	 * the thresholding's, both in the record already: Cellpose's own section
	 * ends with its times and what to cite
	 */
	if (CellposeBranch == 0) {
		crTimes = CellposeTimeLines();
		crOut = crOut + crTimes;
		crCite = CellposeCiteWords();
		crOut = crOut + "    Cite: " + crCite + "\n";
		return crOut;
	}
	if (CellposeNucleiCh == 0) crOut = crOut + "    Nuclei: not segmented\n";
	if (CellposeNucleiCh > 0) {
		crOut = crOut + "    Nuclei: Channel " + d2s(CellposeNucleiCh, 0) + " segmented alone by " + crModel + "\n";
		if (CellposeMode == "sam") {
			crSize = CellposeSamSizeLine("Nucleus size", CellposeNucleiMeasured, CellposeNucleiSized, CellposeNucleiDiameter);
			crOut = crOut + crSize;
		}
		/* cyto3 at 0 estimates each image's nucleus size itself: no sampled
		 * image's nuclei were measured (the helper answers 0 when its size model
		 * finds nothing)
		 */
		if (CellposeMode == "cyto3") {
			crUm = CellposeUmWords(CellposeNucleiDiameter);
			if (CellposeNucleiDiameter > 0) crOut = crOut + "    Nucleus size: " + d2s(CellposeNucleiDiameter, 1) + " px" + crUm + "\n";
			else crOut = crOut + "    Nucleus size: estimated on each image by cyto3, as none was measured on the sampled images\n";
		}
	}
	crOut = crOut + "    Size cutoff: " + d2s(CellSizeUm2, 2) + " um^2\n";
	crTimes = CellposeTimeLines();
	crOut = crOut + crTimes;
	crCite = CellposeCiteWords();
	crOut = crOut + "    Cite: " + crCite + "\n";
	return crOut;
}

//What to cite for the model in force
function CellposeCiteWords() {
	ccwOut = "Stringer, Wang, Michaelos and Pachitariu (2021) Nature Methods 18:100-106, and Stringer and Pachitariu (2025) Nature Methods (Cellpose3)";
	if (CellposeMode == "sam") ccwOut = "Pachitariu, Rariden and Stringer (2025) bioRxiv 10.1101/2025.04.28.651001 (Cellpose-SAM)";
	return ccwOut;
}

/* THE RECORD'S TIMES, of this session's calls to Cellpose
 * (THE TIMES): the worker's start, the size measuring on a run that measured,
 * and the pass. A resumed run's are its own session's, so they can count
 * fewer images than the run holds, and its size was decided before.
 */
function CellposeTimeLines() {
	ctlOut = "";
	if (CellposeStartMs > 0) {
		ctlStart = CellposeTimeWords(CellposeStartMs / 1000);
		ctlOut = "    Time to start Cellpose: " + ctlStart + "\n";
	}
	if (CellposeSizeTimed > 0) {
		ctlLine = CellposeTimePart("Time to measure the object size", CellposeSizeMs, CellposeSizeNet, CellposeSizeBuild, CellposeSizeTimed);
		ctlOut = ctlOut + ctlLine;
	}
	if (CellposePassTimed > 0) {
		ctlLine = CellposeTimePart("Time to segment", CellposePassMs, CellposePassNet, CellposePassBuild, CellposePassTimed);
		ctlOut = ctlOut + ctlLine;
	}
	return ctlOut;
}

/* One stage's line: its time, the images, an image's time, and of that the
 * network's and the building's, each averaged over the images. An image's
 * time takes in its nuclei's pass, when nuclei are segmented
 */
function CellposeTimePart(ctpHead, ctpMs, ctpNet, ctpBuild, ctpN) {
	ctpAll = CellposeTimeWords(ctpMs / 1000);
	ctpEach = CellposeTimeWords(ctpMs / 1000 / ctpN);
	ctpNetEach = CellposeTimeWords(ctpNet / ctpN);
	ctpBuildEach = CellposeTimeWords(ctpBuild / ctpN);
	ctpImages = RecordCount(ctpN, "image", "images");
	if (CellposeNucleiCh > 0) ctpImages = ctpImages + " with their nuclei";
	ctpOut = "    " + ctpHead + ": " + ctpAll + " for " + ctpImages + ", " + ctpEach + " an image, of which Cellpose's network took "
		+ ctpNetEach + " and building the objects from its flows " + ctpBuildEach + "\n";
	return ctpOut;
}

/* Seconds in the step list clock's words (Cellpose.groovy's spent): 45 s,
 * 3 min 5 s, 1 h 12 min, and under 10 s to a tenth, 4.2 s, since an image's
 * share of a stage can be that small
 */
function CellposeTimeWords(ctwS) {
	ctwOut = d2s(ctwS, 1) + " s";
	if (ctwS < 9.95) return ctwOut;
	ctwAll = round(ctwS);
	ctwOut = d2s(ctwAll, 0) + " s";
	if (ctwAll < 60) return ctwOut;
	ctwM = floor(ctwAll / 60);
	ctwOut = d2s(ctwM, 0) + " min " + d2s(ctwAll - 60 * ctwM, 0) + " s";
	if (ctwM < 60) return ctwOut;
	ctwH = floor(ctwM / 60);
	ctwOut = d2s(ctwH, 0) + " h " + d2s(ctwM - 60 * ctwH, 0) + " min";
	return ctwOut;
}

/* ---- the options sheet ---- */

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

/////////////////////////// the step list /////////////////////////////
/* THE STEP LIST (Options sheet.js's steps), beside the ImageJ toolbar while this
 * program runs, as Setup's: a row per step, posted with call() alone and
 * closed by itself however the run ends; closed by
 * ReportCompletion before the end-of-run window.
 *
 * ONLY THE STEPS THIS RUN TAKES ARE SHOWN: Time series
 * masking starts hidden and comes in only on a run holding a time series
 * (AskMaskMode). On a fresh run each screen's row is in review while it is up
 * and done once it is answered; a resumed run asks none of them, so they are
 * done at once with the word kept, and the pass runs with the image it is on.
 * No step record: Image processing progress.txt and PrepareRun's Resume
 * question already say where a run stopped.
 */
function ProcessingStepsOpen() {
	psoLabels = newArray("Thresholding channel", "Time series masking", "Thresholding", "Splitting", "Processing images");
	psoTitle = "Image processing";
	/* Cellpose's rows on the same row numbers, so every post lands on its row:
	 * the model and the install (shown only when one runs). The fourth is the
	 * splitting's number, never shown: the measuring is not a step to show.
	 */
	if (CellposeBranch == 1) {
		psoLabels = newArray("Cellpose model", "Time series masking", "Installing Cellpose", "Object size", "Processing images");
		psoTitle = "Cellpose segmentation";
	}
	psoFirst = newArray(psoLabels.length);
	for (psoI = 0; psoI < psoLabels.length; psoI++) psoFirst[psoI] = "waiting";
	psoFirst[PSTEP_MASKING] = "hidden";
	if (CellposeBranch == 1) {
		psoFirst[PSTEP_THRESH] = "hidden";
		psoFirst[PSTEP_SPLIT] = "hidden";
	}
	StepsOpen(psoTitle, psoLabels, psoFirst, ProcessingStepsScripted, "");
}

/* A screen's step posted, then one poll of the list waited out: the list
 * comes to the front as its state changes, and that must happen before the
 * screen opens, which then raises itself over it - never after, over the
 * screen's corner. Nothing is waited for with no list up.
 */
function StepsPostBefore(spbK, spbState, spbDetail) {
	StepsPost(spbK, spbState, spbDetail);
	if (StepsOn == 1) wait(200);
}

//The thresholding channel and method window, under the list's first row
function ChannelStep() {
	StepsPostBefore(PSTEP_CHANNEL, "review", "");
	AskThresholdingChannel();
	chsWord = "Channel " + d2s(CellMaskChannel, 0);
	//Waited out too: the darkfield notice can follow at once (the main body)
	StepsPostBefore(PSTEP_CHANNEL, "done", chsWord);
}

/* THE STEP LIST'S MACRO SIDE, hand-copied in Setup and the automated Image
 * processing, with StepsPostBefore, StepsPost, StepsClose and StepsRecordWrite
 * (guidelines, Hand-duplicated functions). soLabels are the rows in
 * order and soFirst each row's first state, waiting or hidden: a hidden row is
 * not drawn until it is posted another state. soScripted is the caller's
 * harness answer (anything but "" opens no window); soRecord the step record's
 * name under the documentation tree, "" for none.
 */
function StepsOpen(soTitle, soLabels, soFirst, soScripted, soRecord) {
	StepLabels = soLabels;
	StepStates = newArray(StepLabels.length);
	for (soI = 0; soI < StepLabels.length; soI++) StepStates[soI] = soFirst[soI] + "|";
	StepsRecordName = soRecord;
	StepsStarted = TimeStamp();
	soTitleQ = JsQuote(soTitle);
	soRows = JsStrings(StepLabels);
	soStates = JsStrings(soFirst);
	soScriptedQ = JsQuote(soScripted);
	soOut = SheetCall("OptionsSheet.steps({title: " + soTitleQ + ", rows: " + soRows + ", states: " + soStates + ", scripted: " + soScriptedQ + "})");
	StepsOn = 0;
	if (startsWith(soOut, "OK|")) StepsOn = 1;
	StepsRecordWrite("");
}

//Step spK's state (waiting, running, review, done, skipped or hidden) and its word
function StepsPost(spK, spState, spDetail) {
	if (StepLabels.length == 0) return;
	StepStates[spK] = spState + "|" + spDetail;
	spOld = call("java.lang.System.setProperty", "fluoromap.steps.row" + d2s(spK, 0), spState + "|" + spDetail);
	StepsRecordWrite("");
}

//The step list closed, and the record given its end
function StepsClose(scWhy) {
	if (StepLabels.length == 0) return;
	if (StepsOn == 1) {
		scQ = JsQuote(scWhy);
		scOut = SheetCall("OptionsSheet.stepsClose(" + scQ + ")");
	}
	StepsOn = 0;
	scEnd = TimeStamp();
	StepsRecordWrite(scEnd);
}

function StepsRecordWrite(srwEnd) {
	if (StepsRecordName == "") return;
	srwOut = "Started=" + StepsStarted + "\n";
	for (srwI = 0; srwI < StepLabels.length; srwI++) srwOut = srwOut + StepLabels[srwI] + "=" + StepStates[srwI] + "\n";
	if (srwEnd != "") srwOut = srwOut + "Ended=" + srwEnd + "\n";
	File.saveString(srwOut, DocFile(StepsRecordName));
}

/* ---- the segmentation preview (SP_PANE_TITLE) ----
 *
 * ONE IMAGE AT THE SETTINGS IN FORCE, NOT A SEARCH. By
 * nuclei's came first: its cells are its nuclei's, so no setting it has can
 * part two cells or join them, and a round of panels to click through
 * promised a choice it could not give. Then every method's ("I think this
 * should be built for all except the nucleus step"): a round of panels puts
 * too much on screen for segmentation. By nuclei, the one automatic method,
 * has one slider:
 *   By nuclei        Dim area removal, 0 to SP_DIMREM_HI in steps of
 *                    SP_DIMREM_STEP
 * and the size cutoff, a number to type (SP_SIZE_LABEL).
 * After the first render on a field, a render takes 0.15 to 0.5 s:
 * the field's
 * landscapes, and By nuclei's split, are kept for the field. Under By nuclei
 * the Nuclei button's tooltip says that a join is fixed at the nucleus step,
 * and whenever the run reads nuclei it offers the way there. Its presses
 * (SpPane):
 *   Re-render masks          the field drawn again at the sliders
 *   View new image           the next field of the order, at them
 *   View many images         them on SP_MANY_N other fields (SpViewMany)
 *   Accept settings and continue   what is drawn, accepted; refused by the
 *                            window while a slider differs
 *   Return to: Thresholding  SpToThresh
 *   Return to: Nuclei        SpToNuclei
 *   Return to: Segmentation method   GdWentBack
 * Every press saves the settings at once when one moved (SpPaneRead).
 */

/* The block's state the preview reads, after GdNewSearch puts every option
 * back: the label colours its panel is drawn in, the brightness ladder with
 * its darker presses, and the ranges measured afresh on the first field
 * shown. Brightness and the outline colour are the run's and carry over from
 * the cell search. GdSearch names the splitting search, whose journal, left
 * by a search before the preview, TuneSplitting deletes.
 */
function SpSearch() {
	GdSearch = SPLIT_SEARCH;
	GdNewSearch();
	LabelColoursLoad();
	GdBrightDarker = CS_BRIGHTDARKER;
	SpRangeSet = false;
}

/* The fields the preview is shown on: this run's images in a random order,
 * each opened as the pass opens it, with the pass's own mask (SpFieldOpen),
 * until accepted or left (SpPane). A field that would not open, or with
 * nothing thresholded, is passed over, and a whole round of the order with
 * nothing to show ends the loop with nothing shown. View many images draws
 * its fields from the same order (CsFieldPaths), and the field chosen there
 * (CsNextPath) opens next, out of turn.
 */
function SplitFieldLoop() {
	sflN = RelPaths.length;
	if (sflN == 0) return;
	sflKeys = newArray(sflN);
	for (sflI = 0; sflI < sflN; sflI++) sflKeys[sflI] = random;
	sflOrder = Array.rankPositions(sflKeys);
	sflPaths = newArray(sflN);
	for (sflI = 0; sflI < sflN; sflI++) sflPaths[sflI] = FilePath + RelPaths[sflOrder[sflI]];
	CsFieldPaths = Array.copy(sflPaths);
	CsManyAt = 0;
	CsNextPath = "";
	SpPaneOpen = false;
	GdActive = true;
	sflAt = 0;
	sflMissed = 0;
	while (GdActive) {
		sflPath = sflPaths[sflAt % sflN];
		if (CsNextPath != "") {
			sflPath = CsNextPath;
			CsNextPath = "";
		} else {
			sflAt = sflAt + 1;
		}
		CsImagePath = sflPath;
		setBatchMode(true);
		sflShown = false;
		//The kept window, greyed, says the next field is on its way (after View many images too)
		SpPaneSay(SP_PANE_BUSY_NEXT);
		sflSkip = SpFieldOpen(sflPath);
		if (sflSkip == "") {
			sflShown = SpPane();
			SpFieldClose();
		}
		if (sflShown) sflMissed = 0;
		else sflMissed = sflMissed + 1;
		if (sflMissed >= sflN) GdActive = false;
	}
	//Ended with the window up (View many images' Accept): closed, as Accept closes it
	SpPaneClose();
}

//The kept preview window's grey line while the macro works with it up (FieldPaneLive.say); nothing with none up
function SpPaneSay(spyText) {
	if (!SpPaneOpen) return;
	spyOut = GdWindowsCall("'' + FieldPaneLive.say(" + JsQuote(spyText) + ");");
}

/* The kept preview window closed, when the preview ends or leaves with it up
 * (FieldPaneLive.close); closed by the operator meanwhile, greyed, the run
 * stops, as on any closing
 */
function SpPaneClose() {
	if (!SpPaneOpen) return;
	SpPaneOpen = false;
	spcOut = GdWindowsCall("'' + FieldPaneLive.close();");
	if (spcOut == "CANCEL") exit;
}

/* One field for the preview, left as the pass leaves it before the split:
 * "Original Image" (a series max-projected, TuneFieldOpen), its mask "SpBase"
 * (CellAreaProcessing, the pass's own), and the thresholding channel styled as
 * the picture the panel is painted on, "SpSource". The size cutoff in pixels
 * and the field's pixel are set. Returns "" or why the pass would not split
 * it, with nothing left open.
 */
function SpFieldOpen(sfoPath) {
	SpCacheClear();
	sfoSkip = TuneFieldOpen(sfoPath);
	if (sfoSkip != "") return sfoSkip;
	sfoNeedNuc = SpNoNucOn();
	if (SplitMethod == SPLIT_NUCLEI) sfoNeedNuc = true;
	if (SplitMethod == SPLIT_CPBORDERS) {
		if (NucleiRead()) sfoNeedNuc = true;
	}
	if (sfoNeedNuc) {
		if (channelPosition[SplitNucChannel - 1] < 1) {
			SpCloseNamed("Original Image");
			return "the nucleus channel is absent";
		}
	}
	selectImage("Original Image");
	ApplyChosenColors();
	CellAreaProcessing();
	selectImage("CellArea");
	rename("SpBase");
	getPixelSize(sfoUnit, sfoPw, sfoPh);
	if (sfoPw <= 0) sfoPw = 1;
	if (sfoPh <= 0) sfoPh = 1;
	SpPw = sfoPw;
	SpPh = sfoPh;
	CellSize = round(CellSizeUm2 / (sfoPw * sfoPh));
	if (CellSize < 1) CellSize = 1;
	GdPxW = sfoPw;
	GdPxH = sfoPh;
	selectImage("Original Image");
	run("Select None");
	run("Duplicate...", "title=SpSource duplicate channels=" + ActualChannel(CellMaskChannel));
	StyleForAppraisal();
	return "";
}

//Everything one field of the preview left open
function SpFieldClose() {
	SpCacheClear();
	sfcNames = newArray("SpSource", "SpBase", "Original Image", "CellArea", "GdMask");
	for (sfcI = 0; sfcI < sfcNames.length; sfcI++) SpCloseNamed(sfcNames[sfcI]);
}

/* An image closed by title if it is open: selected, then close(), since
 * close(title) reselects whatever was current before it, by ID, which can be
 * an image already closed [rulebook].
 */
function SpCloseNamed(cnTitle) {
	if (!isOpen(cnTitle)) return;
	selectImage(cnTitle);
	close();
}

/* The preview on the open field: the ranges measured on the first field shown
 * (SpPaneRanges), the settings snapped to the sliders' steps and saved, then
 * rendered, shown and answered until a press leaves the field. False for a
 * field with nothing thresholded, passed over unshown.
 */
function SpPane() {
	selectImage("SpBase");
	run("Select None");
	getRawStatistics(spaN, spaMean, spaMin, spaMax);
	if (spaMax == 0) return false;
	if (!SpRangeSet) SpPaneRanges();
	//On the sliders' steps, so each opens at the value drawn, and saved
	spaMoved = false;
	spaCount = SpPaneCount();
	for (spaK = 0; spaK < spaCount; spaK++) {
		spaV = SpPaneGet(spaK);
		spaS = SpPaneSnap(spaK, spaV);
		if (spaS != spaV) {
			SpPaneSet(spaK, spaS);
			spaMoved = true;
		}
	}
	if (spaMoved) WriteSplitSettings();
	/* ONE WINDOW FOR THE WHOLE PREVIEW (it does not close and reopen every time
	 * a new image has to be
	 * re-rendered): the preview's first showing opens it (fresh), and every
	 * render after, of this field or the next, goes into it, kept up and
	 * greyed meanwhile (FieldPaneLive) for as long as the presses keep it
	 * (Re-render masks, View new image, View many images: SpPaneOpen)
	 */
	spaFirst = true;
	spaAsk = true;
	while (spaAsk) {
		SpPaneRender(spaFirst);
		spaFresh = true;
		if (SpPaneOpen) spaFresh = false;
		spaOut = SpPaneShow(spaFresh);
		spaFirst = false;
		SpCloseNamed("GdMask");
		if (startsWith(spaOut, "ERROR|")) {
			SpPaneClose();
			exit("The segmentation preview's window failed:\n \n" + spaOut);
		}
		spaLines = split(spaOut, "\n");
		spaAct = GetStoredParameter(spaLines, "button");
		spaKnown = false;
		if (spaAct == SP_PANE_RERENDER) spaKnown = true;
		if (spaAct == SP_PANE_NEXT) spaKnown = true;
		if (spaAct == SP_PANE_ACCEPT) spaKnown = true;
		if (spaAct == SP_PANE_NUCLEI) spaKnown = true;
		if (spaAct == SPLIT_BACK) spaKnown = true;
		if (spaAct == SP_PANE_THRESH) spaKnown = true;
		if (spaAct == GD_MANY) spaKnown = true;
		if (!spaKnown) {
			SpPaneClose();
			exit("The segmentation preview gave an answer FluoroMAP cannot read:\n \n" + spaOut);
		}
		//The presses the window stays up for (FieldRound.kept); every other closed it
		SpPaneOpen = false;
		if (spaAct == SP_PANE_RERENDER) SpPaneOpen = true;
		if (spaAct == SP_PANE_NEXT) SpPaneOpen = true;
		if (spaAct == GD_MANY) SpPaneOpen = true;
		SpPaneRead(spaLines);
		spaAsk = false;
		if (spaAct == SP_PANE_RERENDER) spaAsk = true;
		if (spaAct == SP_PANE_ACCEPT) GdActive = false;
		if (spaAct == SP_PANE_NUCLEI) {
			SpToNuclei = true;
			GdActive = false;
		}
		if (spaAct == SPLIT_BACK) {
			GdWentBack = true;
			GdActive = false;
		}
		if (spaAct == SP_PANE_THRESH) {
			SpToThresh = true;
			GdActive = false;
		}
		/* The sliders as SpPaneRead saved them, on other fields. A field chosen
		 * there opens next (CsNextPath, SplitFieldLoop); on Close window, or
		 * with no other field to show, this one again, drawn afresh (its split
		 * was let go)
		 */
		if (spaAct == GD_MANY) {
			spaMany = SpViewMany();
			if (spaMany == SP_PANE_ACCEPT) GdActive = false;
			if (spaMany == "") {
				spaFirst = true;
				spaAsk = true;
			}
		}
	}
	return true;
}

/* The sliders' range is set the first time a field is shown since the method
 * was chosen (SpRangeSet). By nuclei's one slider, Dim area removal, has a
 * fixed range (SpPaneValues), so nothing is measured.
 */
function SpPaneRanges() {
	SpRangeSet = true;
}

//How many sliders the method's preview has: By nuclei's one, Cellpose borders none (its size cutoff alone)
function SpPaneCount() {
	if (SplitMethod == SPLIT_CPBORDERS) return 0;
	return 1;
}

//Slider pgK's setting, as the method reads it
function SpPaneGet(pgK) {
	return SplitDimRemoval;
}

//Slider psK's setting set to psV
function SpPaneSet(psK, psV) {
	SplitDimRemoval = psV;
}

/* Slider pwK's words: pwWhat "key" (its answer's key), "label", "unit" (after
 * its value beside the slider), "hint" (after it) or "tip" (its tooltip: how
 * the method parts touching objects, which the window says nowhere else)
 */
function SpPaneWord(pwK, pwWhat) {
	pwKey = "dim";
	pwLabel = "Dim area removal";
	pwUnit = "";
	pwHint = "higher removes more of each cell's dim border";
	pwTip = "Takes away dim areas at each cell's border, as a share of the cell's own brightness.";
	pwOut = pwHint;
	if (pwWhat == "key") pwOut = pwKey;
	if (pwWhat == "label") pwOut = pwLabel;
	if (pwWhat == "unit") pwOut = pwUnit;
	if (pwWhat == "tip") pwOut = pwTip;
	return pwOut;
}

/* Slider pvK's steps, in order: By nuclei's 0 to SP_DIMREM_HI in steps of
 * SP_DIMREM_STEP, each through six decimals so a step is the number its name
 * is (0.6, not 0.6000000000000001).
 */
function SpPaneValues(pvK) {
	pvN = round(SP_DIMREM_HI / SP_DIMREM_STEP) + 1;
	pvOut = newArray(pvN);
	for (pvI = 0; pvI < pvN; pvI++) pvOut[pvI] = parseFloat(d2s(pvI * SP_DIMREM_STEP, 6));
	return pvOut;
}

/* The step of slider snK nearest snV, by the difference. By nuclei's 0 is
 * None, a step of its own (its default, SP_DIMREM_DEFAULT, is set before any
 * snap).
 */
function SpPaneSnap(snK, snV) {
	snVals = SpPaneValues(snK);
	snN = snVals.length;
	if (!(snV > 0)) return 0;
	snAt = 0;
	snBest = -1;
	for (snI = 0; snI < snN; snI++) {
		snD = abs(snVals[snI] - snV);
		if (snBest < 0 || snD < snBest) {
			snBest = snD;
			snAt = snI;
		}
	}
	return snVals[snAt];
}

/* The field split as the pass splits it, at the settings in force, as
 * "GdMask": the cells excluded at the image edge on its overlay in light red
 * and the nuclei tinted (SpEdgeDraw), the landscapes and By nuclei's split
 * kept for the field (SplitMask's smKeep, until SpFieldClose) so a render
 * after the first costs the rest alone, then size-gated as the pass gates it.
 * Its object count and area into SpPaneObj and SpPanePx. A field's first
 * render (sprFirst) says so in the Log, ImageJ's window raised when no
 * preview window is up; with one up, its own grey line says so.
 */
function SpPaneRender(sprFirst) {
	GdLogStart();
	if (sprFirst) {
		print("Segmentation preview: drawing the cells");
		//With the window up, greyed, its own line says so, and it stays in front
		if (!SpPaneOpen) RaiseMainWindow();
	}
	SpCloseNamed("GdMask");
	selectImage("SpBase");
	run("Select None");
	run("Duplicate...", "title=GdMask");
	SpEdgeDraw = 1;
	sprOut = SplitMask("GdMask", true);
	SpEdgeDraw = 0;
	selectImage("GdMask");
	run("Select None");
	if (CellSize > 1) sprKept = SizeGate(d2s(CellSize, 0), "Infinity", 8);
	selectImage("GdMask");
	run("Select None");
	getRawStatistics(sprN, sprMean);
	SpPanePx = round(sprN * sprMean / 255);
	SpPaneObj = CsObjectsOf("GdMask");
	GdLogEnd();
}

/* The preview window (FieldRound with spec.pane, Thresholding windows.js's
 * FieldPane): the field's thresholding channel painted as a round paints it,
 * "GdMask" its one panel with each object in a colour of its own, the sliders
 * at the settings it was drawn with, each with its unit, hint and tooltip, no
 * note, the Return to line (Nuclei when the run reads nuclei), and a
 * harness's answer in its place when one is left.
 * spsFresh true opens a window, closing any left up: the preview's first
 * showing. False puts the render, of the same field or another, into the one
 * kept up since the last press (FieldPaneLive). Returns the window's answer,
 * or ERROR| and the script's own error when it failed.
 */
function SpPaneShow(spsFresh) {
	//A splitting screen is being put in front of the operator (TuneSplitting)
	SpRoundShown = 1;
	selectImage("SpSource");
	spsSrc = getImageID();
	GuidedMeasureView();
	spsBright = GdBrightSpec();
	selectImage("GdMask");
	spsMask = getImageID();
	selectImage(spsSrc);
	spsCount = SpPaneCount();
	spsSliders = "";
	for (spsK = 0; spsK < spsCount; spsK++) {
		spsVals = SpPaneValues(spsK);
		spsV = SpPaneGet(spsK);
		spsAt = 0;
		spsList = "";
		for (spsI = 0; spsI < spsVals.length; spsI++) {
			if (spsVals[spsI] == spsV) spsAt = spsI;
			if (spsI > 0) spsList = spsList + ", ";
			spsList = spsList + d2s(spsVals[spsI], 6);
		}
		spsKey = SpPaneWord(spsK, "key");
		spsLabel = SpPaneWord(spsK, "label");
		spsUnit = SpPaneWord(spsK, "unit");
		spsHint = SpPaneWord(spsK, "hint");
		spsTip = SpPaneWord(spsK, "tip");
		spsZero = "";
		if (SplitMethod == SPLIT_NUCLEI) spsZero = "None";
		if (spsK > 0) spsSliders = spsSliders + ", ";
		spsSliders = spsSliders + "{key: '" + spsKey + "', label: " + JsQuote(spsLabel) + ", values: [" + spsList + "]"
			+ ", at: " + d2s(spsAt, 0) + ", digits: 2, zero: " + JsQuote(spsZero) + ", unit: " + JsQuote(spsUnit)
			+ ", hint: " + JsQuote(spsHint) + ", tip: " + JsQuote(spsTip) + "}";
	}
	//Return to: Thresholding, Nuclei when the run reads nuclei, Segmentation method
	spsReturns = "{label: " + JsQuote(SP_BACK_THRESH) + ", answer: " + JsQuote(SP_PANE_THRESH) + ", tip: " + JsQuote(SP_TIP_THRESH) + "}";
	spsNuc = NucleiRead();
	if (spsNuc) spsReturns = spsReturns + ", {label: " + JsQuote(SP_BACK_NUCLEI) + ", answer: " + JsQuote(SP_PANE_NUCLEI)
		+ ", tip: " + JsQuote(SP_TIP_NUCLEI) + "}";
	spsReturns = spsReturns + ", {label: " + JsQuote(SP_BACK_METHOD) + ", answer: " + JsQuote(SPLIT_BACK) + ", tip: " + JsQuote(SP_TIP_METHOD) + "}";
	//The size cutoff at the place the thresholding preview shows it, a typed value only moving it (SpPaneRead)
	spsFields = "";
	spsChoices = "";
	if (SplitMethod == SPLIT_NUCLEI || SplitMethod == SPLIT_CPBORDERS) {
		spsUm2 = "(um" + fromCharCode(178) + ")";
		spsFields = ", fields: [{key: " + JsQuote(SP_SIZE_KEY) + ", label: " + JsQuote(SP_SIZE_LABEL) + ", value: " + JsQuote(d2s(CellSizeUm2, 1))
			+ ", unit: " + JsQuote(spsUm2) + ", hint: " + JsQuote(SP_SIZE_HINT) + ", tip: " + JsQuote(SP_SIZE_TIP)
			+ ", show: " + JsQuote(SP_SIZE_SHOW) + ", hide: " + JsQuote(SP_SIZE_HIDE) + "}]";
		//The edge choice the masks were drawn with (SpPaneRead)
		spsEdgeAt = SplitEdgeAt();
		spsChoices = ", choices: [{key: " + JsQuote(SPLIT_EDGE_KEY) + ", label: " + JsQuote(SPLIT_EDGE_LABEL) + ", items: " + JsStrings(SPLIT_EDGE_ITEMS)
			+ ", index: " + d2s(spsEdgeAt, 0) + ", tip: " + JsQuote(SPLIT_EDGE_TIP) + "}]";
	}
	spsPane = "pane: {sliders: [" + spsSliders + "]" + spsFields + spsChoices + ", moved: " + JsQuote(SP_PANE_MOVED) + "}";
	//By nuclei's buttons, and the only window where their effect can be seen
	if (SplitMethod == SPLIT_NUCLEI) {
		spsToggle = SpNucButtonsSpec();
		spsPane = spsPane + ", " + spsToggle;
	}
	spsOutlines = GdOutlineSpec();
	spsPlace = GdPlaceSpec();
	spsFreshWord = "false";
	if (spsFresh) spsFreshWord = "true";
	spsSpec = "{kind: 'round', title: " + JsQuote(SP_PANE_TITLE)
		+ ", fresh: " + spsFreshWord
		+ ", note: '', warning: ''"
		+ ", source: " + d2s(spsSrc, 0)
		+ ", " + spsBright
		+ ", panels: [{current: false, mask: " + d2s(spsMask, 0) + ", objects: " + d2s(SpPaneObj, 0)
		+ ", pixels: " + d2s(SpPanePx, 0) + "}]"
		+ ", mark: -1, markKind: 0"
		+ ", discPx: " + d2s(CellSize, 3) + ", edits: false, cycle: 1"
		+ ", colours: true, hideMask: " + JsQuote(SPLIT_HIDE_MASK) + ", showMask: " + JsQuote(SPLIT_SHOW_MASK)
		+ ", " + spsPane
		+ ", sizes: [], size: 0, unitSize: '', noMark: '', noGreen: ''"
		+ ", returnsLabel: " + JsQuote(GD_RETURN_TO) + ", returns: [" + spsReturns + "]"
		+ ", labels: {rerender: " + JsQuote(SP_PANE_RERENDER) + ", next: " + JsQuote(SP_PANE_NEXT) + ", many: " + JsQuote(GD_MANY)
		+ ", done: " + JsQuote(SP_PANE_ACCEPT) + ", busy: " + JsQuote(SP_PANE_BUSY)
		+ ", busyNext: " + JsQuote(SP_PANE_BUSY_NEXT) + ", busyMany: " + JsQuote(SP_PANE_BUSY_MANY)
		+ ", brighter: " + JsQuote(GD_BRIGHTER) + ", darker: " + JsQuote(GD_DARKER) + ", reset: " + JsQuote(GD_RESET)
		+ ", current: " + JsQuote(GD_CURRENT) + ", outline: 'Outline color', marks: ['', '', '', '']}"
		+ ", " + spsOutlines
		+ ", " + spsPlace + "}";
	GdSpecSeen = spsSpec;
	spsOut = "";
	if (SpPaneScriptedAt < SpPaneScripted.length) {
		spsOut = SpPaneScripted[SpPaneScriptedAt];
		SpPaneScriptedAt = SpPaneScriptedAt + 1;
	}
	/* A script that throws answers "" through eval [rulebook], which read as an
	 * answer nobody knows: caught here, its error is the answer
	 */
	if (spsOut == "") spsOut = GdWindowsCall("(function() { try { return '' + FieldRound.show(" + spsSpec + "); } catch (e) { return 'ERROR|' + e; } })();");
	if (spsOut == "CANCEL") exit;
	if (spsOut == "HEADLESS") exit("The segmentation preview needs a screen, and this ImageJ is running without one.");
	return spsOut;
}

/* VIEW MANY IMAGES FROM THE PREVIEW: the
 * settings the sliders are at, saved by the press (SpPaneRead), on SP_MANY_N
 * other fields of the preview's order (CsFieldPaths, from CsManyAt), the field
 * previewed left out, each opened, thresholded and split as the pass does
 * (SpManyRender) and shown together, bare (FieldMany: no note, no size disc),
 * each field in colours of its own. Returns SP_MANY_PICK when a field was
 * chosen (CsNextPath names it, and SplitFieldLoop opens it next),
 * SP_PANE_ACCEPT for Accept settings and continue, and "" for the field
 * previewed again: Close window or the window's own x, or
 * no other field to show. The field previewed is set aside under other names
 * meanwhile, its split let go (SplitMask keeps by title), and put back on
 * every way out, Cellpose borders' cells with it, so drawing it again runs no
 * Cellpose. The preview's window stays up behind, greyed, its line saying it
 * waits (SP_PANE_BUSY_WAIT), and the field chosen goes into it.
 */
function SpViewMany() {
	svmTotal = CsFieldPaths.length;
	svmOthers = 0;
	for (svmI = 0; svmI < svmTotal; svmI++) {
		if (CsFieldPaths[svmI] != CsImagePath) svmOthers = svmOthers + 1;
	}
	if (svmOthers == 0) {
		Dialog.createNonBlocking(GD_MANY);
		Dialog.addMessage("This experiment has no other image to show.", 13, "black");
		PlaceOperatorDialog();
		Dialog.show();
		return "";
	}
	svmLo = GdViewLo;
	svmHi = GdViewHi;
	svmAutoLo = GdViewAutoLo;
	svmAutoHi = GdViewAutoHi;
	svmCellSize = CellSize;
	svmPw = SpPw;
	svmPh = SpPh;
	//Each field opened sets where its channels sit (BuildChannelPositions)
	svmChannels = Array.copy(channelPosition);
	svmCells = "";
	if (isOpen("SpCpLabels")) {
		svmCells = SpCachedKey("SpCpLabels");
		if (svmCells != "") {
			selectImage("SpCpLabels");
			rename("Sp previewed cells");
		}
	}
	SpCacheClear();
	selectImage("Original Image");
	rename("Sp previewed original");
	selectImage("SpBase");
	rename("Sp previewed base");
	selectImage("SpSource");
	rename("Sp previewed source");
	svmResult = "";
	svmAsk = true;
	svmFailed = 0;
	while (svmAsk) {
		CsManyChoose(SP_MANY_N);
		GdLogStart();
		svmGot = 0;
		for (svmK = 0; svmK < CsManyN; svmK++) {
			svmInfo = "View many images: splitting image " + d2s(svmK + 1, 0) + " of " + d2s(CsManyN, 0);
			if (SplitMethod == SPLIT_CPBORDERS) svmInfo = "View many images: Cellpose on image " + d2s(svmK + 1, 0) + " of " + d2s(CsManyN, 0);
			GdProgress(svmK, CsManyN, svmInfo);
			svmIdx = CsManyIdx[svmK];
			svmOk = SpManyRender(svmGot, CsFieldPaths[svmIdx]);
			if (svmOk) {
				CsManyIdx[svmGot] = svmIdx;
				svmGot = svmGot + 1;
			}
		}
		svmTried = CsManyN;
		CsManyN = svmGot;
		GdProgress(svmK, svmK, "Splitting done");
		GdLogEnd();
		if (CsManyN == 0) {
			CsManyAt = CsManyAt + CsManySpan;
			svmFailed = svmFailed + svmTried;
			if (svmFailed >= svmOthers) {
				Dialog.createNonBlocking(GD_MANY);
				Dialog.addMessage("None of the other images can be opened.", 13, "black");
				PlaceOperatorDialog();
				Dialog.show();
				svmAsk = false;
			}
			continue;
		}
		svmFailed = 0;
		svmSpec = SpManySpec();
		GdSpecSeen = svmSpec;
		SpPaneSay(SP_PANE_BUSY_WAIT);
		svmOut = CsManyScripted();
		if (svmOut == "") svmOut = GdWindowsCall("'' + FieldMany.show(" + svmSpec + ");");
		if (svmOut == "CANCEL") {
			SpPaneClose();
			exit;
		}
		if (svmOut == "HEADLESS") {
			SpPaneClose();
			exit("The segmentation preview needs a screen, and this ImageJ is running without one.");
		}
		svmLines = split(svmOut, "\n");
		svmAct = GetStoredParameter(svmLines, "button");
		svmKnown = false;
		if (svmAct == SP_PANE_ACCEPT) {
			svmKnown = true;
			svmResult = SP_PANE_ACCEPT;
			svmAsk = false;
		}
		if (svmAct == SP_MANY_OTHERS) {
			svmKnown = true;
			CsManyAt = CsManyAt + CsManySpan;
		}
		if (svmAct == CS_MANY_CLOSE) {
			svmKnown = true;
			svmAsk = false;
			SpPaneSay(SP_PANE_BUSY);
		}
		if (svmAct == SP_MANY_PICK) {
			svmKnown = true;
			svmV = GetStoredParameter(svmLines, "field");
			svmF = parseInt(svmV);
			if (!isNaN(svmF)) {
				if (svmF >= 0) {
					if (svmF < CsManyN) {
						svmIdx = CsManyIdx[svmF];
						CsNextPath = CsFieldPaths[svmIdx];
						svmResult = SP_MANY_PICK;
						svmAsk = false;
					}
				}
			}
		}
		if (!svmKnown) {
			SpPaneClose();
			exit("View many images gave an answer FluoroMAP cannot read:\n \n" + svmOut);
		}
		CsManyClose();
	}
	selectImage("Sp previewed original");
	rename("Original Image");
	selectImage("Sp previewed base");
	rename("SpBase");
	selectImage("Sp previewed source");
	rename("SpSource");
	if (svmCells != "") {
		SpCacheClear();
		SpCloseNamed("SpCpLabels");
		selectImage("Sp previewed cells");
		rename("SpCpLabels");
		SpCacheSet("SpCpLabels", svmCells);
	}
	GdViewLo = svmLo;
	GdViewHi = svmHi;
	GdViewAutoLo = svmAutoLo;
	GdViewAutoHi = svmAutoHi;
	CellSize = svmCellSize;
	SpPw = svmPw;
	SpPh = svmPh;
	channelPosition = svmChannels;
	GdPxW = svmPw;
	GdPxH = svmPh;
	return svmResult;
}

/* Field smrK of the preview's View many images, at the settings in force:
 * opened and thresholded as the pass does (SpFieldOpen), split and size-gated
 * as SpPaneRender draws the preview's panel, keeping nothing
 * (SplitMask(..., false)), the cells excluded at the edge and the nuclei on its
 * overlay; its thresholding channel at the preview's press on its own stretch.
 * Leaves the picture as "CsYB<k>" and the split as "CsY<k>", their measures in
 * the CsMany* arrays, as CsManyRender leaves its own. False, with nothing left
 * open, for a field the pass would skip.
 */
function SpManyRender(smrK, smrPath) {
	setBatchMode(true);
	smrSkip = SpFieldOpen(smrPath);
	if (smrSkip != "") return false;
	selectImage("SpSource");
	MeasureViewDefault();
	CsManyLo[smrK] = GdBrightLo(GdBrightSteps);
	CsManyHi[smrK] = GdBrightTop(GdBrightSteps);
	selectImage("SpBase");
	run("Select None");
	run("Duplicate...", "title=GdMask");
	SpEdgeDraw = 1;
	smrOut = SplitMask("GdMask", false);
	SpEdgeDraw = 0;
	selectImage("GdMask");
	run("Select None");
	if (CellSize > 1) smrKept = SizeGate(d2s(CellSize, 0), "Infinity", 8);
	selectImage("GdMask");
	run("Select None");
	getRawStatistics(smrPx, smrMean);
	CsManyPx[smrK] = round(smrPx * smrMean / 255);
	CsManyObj[smrK] = CsObjectsOf("GdMask");
	CsManyDisc[smrK] = 0;
	selectImage("GdMask");
	rename("CsY" + d2s(smrK, 0));
	selectImage("SpSource");
	rename("CsYB" + d2s(smrK, 0));
	SpCacheClear();
	SpCloseNamed("SpBase");
	SpCloseNamed("Original Image");
	SpCloseNamed("CellArea");
	return true;
}

//What the preview's View many images is handed: FieldMany, bare (its head in Thresholding windows.js)
function SpManySpec() {
	smpFields = "";
	for (smpK = 0; smpK < CsManyN; smpK++) {
		selectImage("CsYB" + d2s(smpK, 0));
		smpSrc = getImageID();
		selectImage("CsY" + d2s(smpK, 0));
		smpMask = getImageID();
		if (smpK > 0) smpFields = smpFields + ", ";
		smpFields = smpFields + "{label: 'Image " + d2s(smpK + 1, 0) + "', source: " + d2s(smpSrc, 0)
			+ ", lo: " + d2s(CsManyLo[smpK], 9) + ", hi: " + d2s(CsManyHi[smpK], 9)
			+ ", mask: " + d2s(smpMask, 0) + ", objects: " + d2s(CsManyObj[smpK], 0)
			+ ", pixels: " + d2s(CsManyPx[smpK], 0) + ", discPx: 0}";
	}
	smpOutlines = GdOutlineSpec();
	smpPlace = GdPlaceSpec();
	smpOut = "{title: " + JsQuote(GD_MANY) + ", note: '', bare: true"
		+ ", fields: [" + smpFields + "]"
		+ ", noPick: " + JsQuote(SP_MANY_NOPICK)
		+ ", labels: {refine: " + JsQuote(SP_MANY_PICK) + ", others: " + JsQuote(SP_MANY_OTHERS)
		+ ", done: " + JsQuote(SP_PANE_ACCEPT) + ", mark: 'Selected', outline: 'Outline color', close: " + JsQuote(CS_MANY_CLOSE) + "}"
		+ ", " + smpOutlines
		+ ", colours: true, hideMask: " + JsQuote(SPLIT_HIDE_MASK) + ", showMask: " + JsQuote(SPLIT_SHOW_MASK)
		+ ", " + smpPlace + "}";
	return smpOut;
}

/* The preview's answer read back, whatever was pressed: the brightness press,
 * every slider, each snapped to its steps and into the settings, the edge choice
 * and By nuclei's buttons, the config written once when any moved
 */
function SpPaneRead(sprLines) {
	sprV = GetStoredParameter(sprLines, "bright");
	sprB = parseInt(sprV);
	if (!isNaN(sprB)) {
		if (sprB < 0 - GdBrightDarker) sprB = 0 - GdBrightDarker;
		sprBN = GdBrightCount();
		if (sprB > sprBN - 1) sprB = sprBN - 1;
		GdBrightSteps = sprB;
	}
	sprAny = false;
	sprCount = SpPaneCount();
	for (sprK = 0; sprK < sprCount; sprK++) {
		sprKey = SpPaneWord(sprK, "key");
		sprV = GetStoredParameter(sprLines, sprKey);
		sprD = parseFloat(sprV);
		if (isNaN(sprD)) continue;
		sprD = SpPaneSnap(sprK, sprD);
		sprNow = SpPaneGet(sprK);
		if (sprD == sprNow) continue;
		SpPaneSet(sprK, sprD);
		sprAny = true;
	}
	sprV = GetStoredParameter(sprLines, SPLIT_EDGE_KEY);
	sprMoved = SplitEdgeFrom(sprV);
	if (sprMoved) sprAny = true;
	sprEdges = SpNucButtonsRead(sprLines);
	if (sprEdges) sprAny = true;
	if (sprAny) WriteSplitSettings();
	SpPaneReadSize(sprLines);
}

/* The size cutoff typed on the preview, when one was: the window answers it only
 * when moved, so a value saved at more decimals than the field shows stays as it
 * was. Below 0 reads 0, no cutoff, as on the thresholding preview. To four decimals,
 * as the config holds it. This key is the thresholding's, so it goes out by
 * WriteThresholdSettings, at once, and into this field's pixels (each field's own,
 * SpFieldOpen).
 */
function SpPaneReadSize(srsLines) {
	srsV = GetStoredParameter(srsLines, SP_SIZE_KEY);
	srsN = parseFloat(srsV);
	if (isNaN(srsN)) return;
	if (srsN < 0) srsN = 0;
	srsN = parseFloat(d2s(srsN, 4));
	if (srsN == CellSizeUm2) return;
	CellSizeUm2 = srsN;
	CellSize = round(CellSizeUm2 / (SpPw * SpPh));
	if (CellSize < 1) CellSize = 1;
	WriteThresholdSettings();
}

/* ---- the nucleus step (search 4 on the Smart settings block) ----
 *
 * THE NUCLEI ARE TUNED ON THEIR OWN, right after the
 * Segmentation method screen, whenever the run reads nuclei: By nuclei, the
 * Nuclei-assisted borders row Enabled, or No-nucleus handling set to Exclude
 * objects (NucleiRead), and again when the segmentation preview asks for it
 * (Return to nucleus step).
 *
 * WHAT IT VARIES: the nucleus finder's Nucleus threshold (over the local
 * mean, SP_NUC_CONTRAST_LO to SP_NUC_CONTRAST_HI) and Nucleus split (0.05 to
 * 0.8 of the nuclei's own radius); the smallest nucleus first, from panels of
 * discs (NF_SIZES). Round 1 is the current settings and the eight presets
 * (NfRoundOne, SP_NUC_PRESETS); later rounds the block's grid around the pick
 * (GdGridRefine 1).
 *
 * A CLICK MARKS REFINE, THE NEXT SPLIT MORE, THE NEXT SPLIT LESS (the
 * block's GdCountMarks): Split more says the touching nuclei
 * on this panel should be parted, so later rounds on the field show, beside
 * the current settings, only nuclei counts above the marked panel's; Split
 * less that a nucleus it cut in two should be whole, so only counts below.
 * The marked panel becomes the centre and the rounds after step toward the
 * count asked; a higher Nucleus split can only lower the count (GdCountDir in
 * NfDefine), so the wrong side is pruned unrendered there, and every other
 * render is filtered by its count. Between bounds on both sides each mark
 * halves the steps. Accept still takes a Refine mark.
 *
 * ITS PANELS ARE THE NUCLEUS CHANNEL with every nucleus outlined in a colour of
 * its own (LabelColoursLoad), so two touching nuclei the split parted show as
 * two. A candidate is the finder's labels at its settings (SpNucleusRegions)
 * drawn as a mask with a line between touching nuclei (the helper's
 * labelmask): what is judged is what every nucleus user reads.
 *
 * A ROUND OF ONE PANEL IS NO CHOICE (the block's
 * GdLoneSkip): on sparse nuclei every setting tried can give the same nuclei,
 * so the operator clicked through screen after screen of one panel. Such a
 * round widens, on a new image too, and at its widest is handed on to the
 * next image unshown, the same round rendered there, until a round shows a
 * choice or every image that opens has been tried, at most GD_LONE_MAX in a
 * row (NfFieldLoop sets GdLoneMax); then its one panel is shown with a red
 * line that no image tried gave a choice. On sparse fields (1 to 6 nuclei a
 * field) round 1 was one panel on 7 of 12 fields, and after Refine new image
 * every round was.
 *
 * Its journal is its own (NF_JOURNAL), fingerprinted with the nucleus
 * settings (NfPrint).
 */
var NUC_SEARCH = "nuc";
var NF_JOURNAL = "FluoroMAP Smart settings session - nuclei.txt";
//The smallest nucleus's choices, um2: the size panels' discs
var NF_SIZES = newArray(5, 10, 20, 30, 50, 75, 100, 150);
//The calibration unit of the field the step searches, for its panels' masks
var NfUnit = "micron";
//The fields the step's last search opened (NfFieldLoop); 0 found nothing to tune on
var NfFieldsOpened = 0;

/* True when this run reads nuclei, so the nucleus step runs: By nuclei,
 * Cellpose borders, or the no-nucleus cleanup on (SpNoNucOn).
 * Never when no channel but the thresholding channel shows Nucleus, and never on
 * a Cellpose run, whose nuclei are its second pass and no finder ran.
 */
function NucleiRead() {
	if (SplitMethod == SPLIT_CELLPOSE) return false;
	nrdChannels = SplitNucleusChannels();
	if (nrdChannels.length == 0) return false;
	if (SplitNucChannel < 1) return false;
	if (SplitMethod == SPLIT_NUCLEI) return true;
	//Cellpose borders reads them whenever there is a channel for them: nothing reads them without one
	if (SplitMethod == SPLIT_CPBORDERS) return true;
	nrdOn = SpNoNucOn();
	if (nrdOn) return true;
	return false;
}

/* The nucleus step: its search over the run's fields until accepted or
 * stopped, the nucleus settings into the config. Called with everything closed
 * and batch mode on; returns the same way, true when the operator went back,
 * to the method screen (SPLIT_BACK) or to the thresholding (SP_PANE_THRESH,
 * which sets SpToThresh for TuneSplitting). A search that opened no field leaves the
 * finder at SP_NUC_CONTRAST_START, no split, and says so; on the nucleus path,
 * which has no method screen, the caller decides (TuneNucleusPath).
 */
function NucleusStep() {
	close("*");
	NfSearch();
	NfFieldLoop();
	close("*");
	setBatchMode(true);
	WriteSplitSettings();
	if (GdWentBack) {
		if (GdBackPressed == SP_PANE_THRESH) SpToThresh = true;
		return true;
	}
	if (NucleusPath()) return false;
	if (!(SplitNucContrast > 0)) {
		nsBack = SplitDeadEnd("Nucleus smart settings", "The nucleus search found no image to tune on.",
			SPLIT_DEAD_NUC, "Nuclei are found at the starting threshold, touching nuclei left whole.", false);
		if (nsBack == SPLIT_BACK) return true;
	}
	return false;
}

/* Its options, set after GdNewSearch puts every one back: the splitting
 * search's, with size panels, and the second and third click as bounds on the
 * nucleus count (GdCountMarks), named Split more and Split
 * less: the step takes too many rounds to part touching nuclei while a mark
 * can only say "this one", so every round looks both ways.
 */
function NfSearch() {
	GdSearch = NUC_SEARCH;
	GdNewSearch();
	GdCountHook = true;
	GdSameStrips = true;
	GdThinCounts = true;
	GdPassOn = true;
	GdCountMarks = true;
	GdMarkNames = newArray("", "Refine", "Split more", "Split less");
	GdUnit = "nuclei";
	GdPainted = true;
	LabelColoursLoad();
	GdSourceTitle = "NfSource";
	GdBrightDarker = CS_BRIGHTDARKER;
	GdSizeSteps = Array.copy(NF_SIZES);
	GdSize = NfMinUm2();
	GdSizeTitle = "Smallest nucleus area";
	GdNothingText = "No nucleus was found on this image at the settings tried.";
	GdRoundTitle = "Nucleus smart settings";
	/* Back to the thresholding or the method screen, its Return to line; the
	 * nucleus path, whose thresholding this is, has neither
	 */
	if (!NucleusPath()) {
		GdBackTo = newArray(SP_PANE_THRESH, SPLIT_BACK);
		GdBackWords = newArray(SP_BACK_THRESH, SP_BACK_METHOD);
		GdBackTips = newArray(SP_TIP_THRESH, SP_TIP_METHOD);
	}
	//A round of one panel is no choice: on to the next image (GdLoneMax is NfFieldLoop's)
	GdLoneSkip = true;
}

/* The fields the step is tuned on: this run's images in a random order, each
 * opened as the pass opens it (NfFieldOpen), until the search is accepted or
 * stopped. Always a fresh start. A round of one panel goes on through the
 * same order (GdLoneSkip, GdLoneMax): at most every other image that opens,
 * an image that would not open counted out once it has failed (nflBad), and
 * never more than GD_LONE_MAX (GdLoneBudget).
 */
function NfFieldLoop() {
	NfFieldsOpened = 0;
	nflN = RelPaths.length;
	if (nflN == 0) return;
	nflBad = newArray(nflN);
	nflKeys = newArray(nflN);
	for (nflI = 0; nflI < nflN; nflI++) nflKeys[nflI] = random;
	nflOrder = Array.rankPositions(nflKeys);
	//View many images draws from this list (CsManyChoose, shared with the cell search)
	CsFieldPaths = newArray(nflN);
	for (nflI = 0; nflI < nflN; nflI++) CsFieldPaths[nflI] = FilePath + RelPaths[nflOrder[nflI]];
	CsManyAt = 0;
	CsNextPath = "";
	GdActive = true;
	GdStart = true;
	GdResume = false;
	nflAt = 0;
	nflFailed = 0;
	while (GdActive) {
		nflPos = nflAt % nflN;
		nflPath = CsFieldPaths[nflPos];
		if (CsNextPath != "") {
			nflPath = CsNextPath;
			CsNextPath = "";
			//Chosen in View many images, where it opened: not one of the order's places
			nflPos = -1;
		} else {
			nflAt = nflAt + 1;
		}
		GdResumeImage = "";
		CsImagePath = nflPath;
		setBatchMode(true);
		nflSkip = NfFieldOpen(nflPath);
		if (nflSkip != "") {
			if (nflPos >= 0) nflBad[nflPos] = 1;
			nflFailed = nflFailed + 1;
			//A whole round of the list that would not open: nothing to tune on
			if (nflFailed >= nflN) GdActive = false;
			continue;
		}
		nflFailed = 0;
		NfFieldsOpened = NfFieldsOpened + 1;
		//Rounds of one panel handed on: through every other image that opens, at most GD_LONE_MAX
		nflOpen = nflN;
		for (nflI = 0; nflI < nflN; nflI++) nflOpen = nflOpen - nflBad[nflI];
		GdLoneMax = GdLoneBudget(nflOpen);
		GuidedRun();
		NfFieldClose();
	}
}

/* One field for the nucleus step: "Original Image" as the pass opens it
 * (TuneFieldOpen) and its nucleus channel styled as the picture the panels are
 * painted on, "NfSource"; the field's pixel set. Returns "" or why it cannot
 * be searched, with nothing left open.
 */
function NfFieldOpen(nfoPath) {
	SpCacheClear();
	nfoSkip = TuneFieldOpen(nfoPath);
	if (nfoSkip != "") return nfoSkip;
	if (channelPosition[SplitNucChannel - 1] < 1) {
		SpCloseNamed("Original Image");
		return "the nucleus channel is absent";
	}
	selectImage("Original Image");
	ApplyChosenColors();
	getPixelSize(nfoUnit, nfoPw, nfoPh);
	if (nfoPw <= 0) nfoPw = 1;
	if (nfoPh <= 0) nfoPh = 1;
	NfUnit = nfoUnit;
	SpPw = nfoPw;
	SpPh = nfoPh;
	GdPxW = nfoPw;
	GdPxH = nfoPh;
	selectImage("Original Image");
	run("Select None");
	run("Duplicate...", "title=NfSource duplicate channels=" + ActualChannel(SplitNucChannel));
	StyleForAppraisal();
	return "";
}

//Everything one field of the step left open
function NfFieldClose() {
	SpCacheClear();
	nfcNames = newArray("NfSource", "Original Image", "GdMask");
	for (nfcI = 0; nfcI < nfcNames.length; nfcI++) SpCloseNamed(nfcNames[nfcI]);
}

/* The two settings, their ranges and the centre: the threshold
 * SP_NUC_CONTRAST_LO to SP_NUC_CONTRAST_HI over the local mean, stepped by
 * SP_NUC_CONTRAST_LEVELS, unchosen at SP_NUC_CONTRAST_START, as the
 * finder takes it; the split By shape's range on the nuclei's own radius at
 * the threshold in force, unsplit (SpNucRadius), unchosen at its middle. On a
 * resume (GdLoading) the journal holds the ranges.
 */
function NfDefine() {
	GdN = 2;
	GdName = newArray("Nucleus threshold", "Nucleus split");
	GdC = newArray(SplitNucContrast, SplitNucSplitUm);
	GdLevels = newArray(SP_NUC_CONTRAST_LEVELS, 4);
	GdOff = newArray(GdN);
	GdDir = newArray(GdN);
	/* How each moves the nucleus count, for Split more and Split less
	 * (GdCountMarks). The split is a prominence on the distance map, so a
	 * higher one finds no more maxima (MaximumFinder) and parts no more nuclei,
	 * and a piece under the smallest nucleus merges into a neighbour rather
	 * than being dropped (Seeded split.groovy's shapeSplit): raising it can
	 * only lower the count, or leave it. The threshold moves it either way: a
	 * lower one finds dim nuclei, a higher one may leave one in patches the
	 * extent grows back together or not. [From the code; OBSERVED.]
	 */
	GdCountDir = newArray(0, 1);
	GdFixed = newArray(GdN);
	GdDigits = newArray(GdN);
	Array.fill(GdDigits, 2);
	GdGridRefine = 1;
	GdEdN = 0;
	if (GdLoading) return true;
	GdLogStart();
	GdProgress(0, 1, "Measuring the nuclei");
	ndR = SpNucRadius();
	SpRadiusUm = ndR;
	ndPx = 0.5 * SpPw;
	ndLo = maxOf(ndPx, 0.05 * ndR);
	GdLo = newArray(SP_NUC_CONTRAST_LO, ndLo);
	GdHi = newArray(SP_NUC_CONTRAST_HI, maxOf(4 * ndLo, 0.8 * ndR));
	//A value not chosen yet: the threshold where the finder takes it, the split at the middle of its range
	if (!(GdC[0] > 0)) GdC[0] = SP_NUC_CONTRAST_START;
	if (!(GdC[1] > 0)) GdC[1] = sqrt(GdLo[1] * GdHi[1]);
	GdLogEnd();
	return true;
}

//A candidate's values into the nucleus settings the finder reads
function NfFromValues(nfvA) {
	SplitNucContrast = nfvA[0];
	SplitNucSplitUm = nfvA[1];
}

/* Round 1 of the nucleus step (GuidedRoundOne): the current settings, then
 * SP_NUC_PRESETS, each split its share of the radius NfDefine measured
 */
function NfRoundOne() {
	GdCur = Array.copy(GdC);
	GdAddCand(false);
	nroN = floor(SP_NUC_PRESETS.length / SP_NUC_PRESETN);
	for (nroI = 0; nroI < nroN; nroI++) {
		GdCur[0] = SP_NUC_PRESETS[nroI * SP_NUC_PRESETN];
		GdCur[1] = SP_NUC_PRESETS[nroI * SP_NUC_PRESETN + 1] * SpRadiusUm;
		GdAddCand(true);
	}
}

//The centre into the settings, then into the config: every pick is saved at once
function NfApply() {
	NfFromValues(GdC);
	WriteSplitSettings();
}

/* The candidate in GdCur as "GdMask": the finder's nuclei at its settings, a
 * line between two that touch, its coverage and area. The settings are the
 * centre's again afterwards.
 */
function NfRender() {
	NfFromValues(GdCur);
	nrnT = SpNucleusRegions(SpPw);
	NfMaskOf(nrnT, "GdMask");
	NfPanelEdge("GdMask");
	selectImage("GdMask");
	run("Select None");
	getRawStatistics(nrnN, nrnMean);
	GdOutPct = nrnMean / 255 * 100;
	GdOutPx = round(nrnN * nrnMean / 255);
	GdOutN = -1;
	GdPxW = SpPw;
	GdPxH = SpPh;
	NfFromValues(GdC);
	selectImage("GdMask");
}

/* On the nucleus path the panels are the masks the pass saves (NucleusPath):
 * the nuclei the edge rule excludes leave peMask and go on its overlay, filled
 * in light red, as the segmentation preview shows its cells (SpPaneRender), so a
 * caption counts the nuclei kept. Elsewhere the step's nuclei are seeds, and
 * the edge rule is the cells'.
 */
function NfPanelEdge(peMask) {
	if (!NucleusPath()) return;
	//Assigned first: a call does not lead an operator where it stands
	peMin = NfMinUm2();
	CellSize = round(peMin / (SpPw * SpPh));
	if (CellSize < 1) CellSize = 1;
	SpEdgeDraw = 1;
	peOut = SpEdge(peMask, SpPw);
	SpEdgeDraw = 0;
	selectImage(peMask);
	run("Select None");
}

/* The 16-bit labels nmLab as the 8-bit mask nmTitle, calibrated as the field,
 * a line between two labels that touch (the helper's labelmask). Leaves
 * nmTitle current.
 */
function NfMaskOf(nmLab, nmTitle) {
	selectImage(nmLab);
	nmW = getWidth();
	nmH = getHeight();
	nmLid = getImageID();
	SpCloseNamed(nmTitle);
	newImage(nmTitle, "8-bit black", nmW, nmH, 1);
	setVoxelSize(SpPw, SpPh, 1, NfUnit);
	nmOut = SplitCall("labelmask|" + d2s(nmLid, 0) + "|" + d2s(getImageID(), 0));
	selectImage(nmTitle);
	run("Select None");
}

//The smallest nucleus the panels chose, into the setting and the config
function NfEdited() {
	neMoved = false;
	if (GdSize != SplitNucMinUm2) {
		SplitNucMinUm2 = GdSize;
		neMoved = true;
	}
	WriteSplitSettings();
	return neMoved;
}

/* The round window's fields: the size disc at the smallest nucleus, no
 * outline settings, each nucleus in a colour of its own, and the step's own
 * words. A click marks Refine, the next Split more, the next Split less
 * (cycle 3; the names are GdMarkNames, NfSearch's), then Refine again. On
 * the nucleus path, Nuclei at the image edge too (NucEdgeChoice).
 */
function NfPaintedFields() {
	nfpMin = NfMinUm2();
	nfpPx = nfpMin / (SpPw * SpPh);
	nfpNote = "Click the nuclei closest to right: each colored outline should be one nucleus. "
		+ "Click again for Split more (touching nuclei left whole), a third time for Split less (a nucleus cut in two).";
	nfpOut = "discPx: " + d2s(nfpPx, 3)
		+ ", edits: false, cycle: 3"
		+ ", colours: true, hideMask: " + JsQuote(SPLIT_HIDE_MASK) + ", showMask: " + JsQuote(SPLIT_SHOW_MASK)
		+ ", roundNote: " + JsQuote(nfpNote)
		+ ", roundNoMark: " + JsQuote("Click a panel first: once for Refine, again for Split more, again for Split less.");
	//The nucleus path's panels are the pass's masks, so its edge rule is chosen here too
	if (NucleusPath()) {
		nfpChoice = NucEdgeChoice();
		nfpOut = nfpOut + ", " + nfpChoice;
	}
	return nfpOut;
}

/* What the journal must agree with: the experiment, the nucleus channel, the
 * calibration and every nucleus setting, bare as WriteSplitSettings writes them.
 */
function NfPrint() {
	nfpS = "" + FilePath + "|" + SplitNucChannel + "|" + PixelSizeOverrideXUm + "|" + PixelSizeOverrideYUm + "|nuclei";
	nfpS = nfpS + "|" + SplitNucContrast + "|" + SplitNucSplitUm + "|" + SplitNucMinUm2;
	nfpS = nfpS + "|" + SplitNucBlurUm + "|" + SplitNucOpen + "|" + SplitNucTrim;
	return nfpS;
}

/* View many images for the nucleus step: the marked panel's nuclei, else the
 * current ones, on other fields of this run, each opened as the pass would,
 * shown together (FieldMany) in the same colours. The field being searched is
 * set aside under other names meanwhile, and put back. Returns as
 * GuidedViewMany does.
 */
function NfViewMany(nvmPick) {
	nvmTotal = CsFieldPaths.length;
	nvmOthers = 0;
	for (nvmI = 0; nvmI < nvmTotal; nvmI++) {
		if (CsFieldPaths[nvmI] != CsImagePath) nvmOthers = nvmOthers + 1;
	}
	if (nvmOthers == 0) {
		Dialog.createNonBlocking("View many images");
		Dialog.addMessage("This experiment has no other image to show.", 13, "black");
		PlaceOperatorDialog();
		Dialog.show();
		return "";
	}
	nvmWhat = "Your current settings";
	if (GdMarkAt >= 0) nvmWhat = "The nuclei you marked " + GdMarkNames[GdMarkKind];
	nvmLo = GdViewLo;
	nvmHi = GdViewHi;
	nvmAutoLo = GdViewAutoLo;
	nvmAutoHi = GdViewAutoHi;
	nvmPw = SpPw;
	nvmPh = SpPh;
	nvmUnit = NfUnit;
	nvmCellSize = CellSize;
	//Each field opened sets where its channels sit (BuildChannelPositions)
	nvmChannels = Array.copy(channelPosition);
	SpCacheClear();
	selectImage("Original Image");
	rename("Nf searched original");
	selectImage("NfSource");
	rename("Nf searched source");
	nvmPickV = newArray(GdN);
	for (nvmI = 0; nvmI < GdN; nvmI++) nvmPickV[nvmI] = GdVV[nvmPick * GdN + nvmI];
	nvmResult = "";
	nvmAsk = true;
	nvmFailed = 0;
	while (nvmAsk) {
		CsManyChoose(CS_MANY_N);
		GdLogStart();
		nvmGot = 0;
		for (nvmK = 0; nvmK < CsManyN; nvmK++) {
			nvmInfo = "View many images: finding nuclei on image " + d2s(nvmK + 1, 0) + " of " + d2s(CsManyN, 0);
			GdProgress(nvmK, CsManyN, nvmInfo);
			NfFromValues(nvmPickV);
			nvmIdx = CsManyIdx[nvmK];
			nvmOk = NfManyRender(nvmGot, CsFieldPaths[nvmIdx]);
			if (nvmOk) {
				CsManyIdx[nvmGot] = nvmIdx;
				nvmGot = nvmGot + 1;
			}
		}
		nvmTried = CsManyN;
		CsManyN = nvmGot;
		GdProgress(nvmK, nvmK, "Nuclei found");
		GdLogEnd();
		if (CsManyN == 0) {
			CsManyAt = CsManyAt + CsManySpan;
			nvmFailed = nvmFailed + nvmTried;
			if (nvmFailed >= nvmOthers) {
				Dialog.createNonBlocking("View many images");
				Dialog.addMessage("None of the other images can be opened.", 13, "black");
				PlaceOperatorDialog();
				Dialog.show();
				nvmAsk = false;
			}
			continue;
		}
		nvmFailed = 0;
		nvmSpec = CsManySpec(nvmWhat);
		GdSpecSeen = nvmSpec;
		nvmOut = CsManyScripted();
		if (nvmOut == "") nvmOut = GdWindowsCall("'' + FieldMany.show(" + nvmSpec + ");");
		if (nvmOut == "CANCEL") exit;
		if (nvmOut == "HEADLESS") exit("Smart settings needs a screen, and this ImageJ is running without one.");
		nvmLines = split(nvmOut, "\n");
		GdReadOutline(nvmLines);
		nvmAct = GetStoredParameter(nvmLines, "button");
		nvmKnown = false;
		if (nvmAct == GD_DONE) {
			nvmKnown = true;
			nvmResult = GD_DONE;
			nvmAsk = false;
		}
		if (nvmAct == CS_MANY_OTHERS) {
			nvmKnown = true;
			CsManyAt = CsManyAt + CsManySpan;
		}
		if (nvmAct == CS_MANY_CLOSE) {
			nvmKnown = true;
			nvmAsk = false;
		}
		if (nvmAct == CS_MANY_REFINE) {
			nvmKnown = true;
			nvmV = GetStoredParameter(nvmLines, "field");
			nvmF = parseInt(nvmV);
			if (!isNaN(nvmF)) {
				if (nvmF >= 0) {
					if (nvmF < CsManyN) {
						nvmIdx = CsManyIdx[nvmF];
						CsNextPath = CsFieldPaths[nvmIdx];
						nvmResult = GD_NEXT;
						nvmAsk = false;
					}
				}
			}
		}
		if (!nvmKnown) exit("View many images gave an answer FluoroMAP cannot read:\n \n" + nvmOut);
		CsManyClose();
	}
	selectImage("Nf searched original");
	rename("Original Image");
	selectImage("Nf searched source");
	rename("NfSource");
	GdViewLo = nvmLo;
	GdViewHi = nvmHi;
	GdViewAutoLo = nvmAutoLo;
	GdViewAutoHi = nvmAutoHi;
	SpPw = nvmPw;
	SpPh = nvmPh;
	GdPxW = nvmPw;
	GdPxH = nvmPh;
	NfUnit = nvmUnit;
	CellSize = nvmCellSize;
	channelPosition = nvmChannels;
	NfFromValues(GdC);
	return nvmResult;
}

/* Field nmrK of View many images, its nuclei at the settings the caller set:
 * opened as the pass would (NfFieldOpen), its nucleus channel styled at the
 * round's press. Leaves the picture as "CsYB<k>" and the nuclei as "CsY<k>",
 * their measures in the CsMany* arrays. False, with nothing left open, for a
 * field the pass would skip.
 */
function NfManyRender(nmrK, nmrPath) {
	setBatchMode(true);
	nmrSkip = NfFieldOpen(nmrPath);
	if (nmrSkip != "") return false;
	selectImage("NfSource");
	MeasureViewDefault();
	CsManyLo[nmrK] = GdBrightLo(GdBrightSteps);
	CsManyHi[nmrK] = GdBrightTop(GdBrightSteps);
	nmrT = SpNucleusRegions(SpPw);
	nmrTitle = "CsY" + d2s(nmrK, 0);
	NfMaskOf(nmrT, nmrTitle);
	NfPanelEdge(nmrTitle);
	selectImage(nmrTitle);
	getRawStatistics(nmrPx, nmrMean);
	CsManyPx[nmrK] = round(nmrPx * nmrMean / 255);
	CsManyObj[nmrK] = CsObjectsOf(nmrTitle);
	nmrMin = NfMinUm2();
	CsManyDisc[nmrK] = nmrMin / (SpPw * SpPh);
	selectImage("NfSource");
	rename("CsYB" + d2s(nmrK, 0));
	SpCacheClear();
	SpCloseNamed("Original Image");
	return true;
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
