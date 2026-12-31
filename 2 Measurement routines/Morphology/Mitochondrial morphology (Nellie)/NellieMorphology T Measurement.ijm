// =====================================================================
//  FluoroMAP - Mitochondrial morphology T (Nellie) measurement
//  Copyright (C) 2026 University of Rochester
//  Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
// =====================================================================
//  Mitochondrial morphology (Nellie) on a time series.
//  Nellie (Lefebvre et al. 2025, Nat Methods 22:751),
//  version 1.0.4, finds each series' mitochondria at its own defaults, its cut
//  taken on every frame, through Appose and the compiled helper
//  Shared scripts/Nellie.groovy (measuret, or motilityt when a motility
//  readout is ticked). Every frame is then measured with Mitochondrial
//  morphology's own code, as Mitochondrial morphology (Nellie) measures a
//  selection, and each readout is summarised over the frames by the block's
//  Over time row: one row per series.
//  Requires the AnalyzeSkeleton plugin, as Mitochondrial morphology does.
//
//  WHAT IS COPIED, and held identical by verify.sh:
//    - Mitochondrial morphology's measuring functions, as the 2D Nellie
//      routine carries them (HAND_COPIES)
//    - the 2D Nellie routine's calls to Nellie.groovy and its install
//    - Mitochondrial morphology T's frame bookkeeping (MitoTKeep and the
//      functions under it, MitoTAddLabels, MitoTPrime)
//    - Timecourse's walk, boundary record, clock, series guards, channel
//      positions, mask over frames and sheet rows, as Dispersion T carries them
//    - NellieTPipeline is NelliePipeline but for four lines (verify.sh's
//      near_copies): the frame's plane of Nellie's mask in place of a call to
//      Nellie, and the frame's labels stacked in place of a mask saved
//
//  THE FIXED OUTLINE, overlay entry 0, on every frame, as every T program
//  reads a series. Nellie's mask is ANDed with it on every frame.
//
//  WHAT FLUOROMAP CHANGES IN NELLIE, and nothing else (Nellie.groovy's head):
//  the 2D routine's three changes on every frame. Every level Nellie's
//  filter takes from the frame and the cut are Nellie's own rules taken over
//  the outline's pixels, and the filtered frame is zeroed outside it before
//  Nellie labels, so its filter levels, its cut and its objects are all taken
//  inside the cell. The filter's smoothing still runs over the whole crop.
//
//  THE MASK: each frame's mitochondria as labels, a plane per frame, numbered
//  1..N on each frame as Mitochondrial morphology numbers a selection's
//  objects, saved as Nellie_Mitochondrial_Mask once the frames are done (the
//  block's SaveSelectionMask), on every run, Save masks only included. Object
//  tracking reads it.
//
//  THE MOTILITY READOUTS: Nellie's own
//  tracking and the velocities its Hierarchy computes for every pixel of the
//  organelles, averaged over a frame's organelles as Nellie's image level
//  averages them. A drifting stage adds its motion to every one, so a series
//  the registration stamp does not call Registered is said, on its row
//  (Nellie_Frames_Registered) and in the notes. In the outline's whole only:
//  the mask boxes of these rows are dead.
//
//  THE FADE: Nellie's cut is taken on each frame and does
//  not fall evenly with the signal, so a count can move with brightness alone.
//  Each row says how far its series faded (the block's BleachFactors over the
//  channel's mean inside the outline less its field background), as
//  Nellie_Fade_Fitted and Nellie_Fade_Factor_Last, and a run with a fading
//  series says it in the notes.
//
//  PER OBJECT: Mitochondrial morphology's per-object rows (MitoWriteObjects)
//  on every frame, with the frame and its time after the Label, each
//  mitochondrion numbered on its frame alone as the saved mask's labels are.
//  The motility is the outline's whole and has no per-object value.
//
//  NOT HERE: per-object time traces, following a mitochondrion from frame to
//  frame, which belong to Object tracking; fission and fusion (the scope's
//  open decisions 7 and 12); FRAP Series/ (decision 5). A series Setup merged
//  from separate files has no clock and is skipped and counted (decision 3).
//
//  Flow:
//    1. Timecourse Selections/ walked as Timecourse walks it, merged series found
//    2. "Masks", when a mask with frames is saved
//    3. One sheet: the Output row (Population, Per object or Time traces), the
//       channel, the readouts (Mitochondrial morphology's, then the motility),
//       Timing and Over time. Measure, or Save masks only
//    4. Nellie installed when it is not, and its worker started
//    5. The pass: each series sent to Nellie whole, then every frame measured,
//       its labels stacked and saved as its mask, then its row
// =====================================================================

// ===== user-facing state ====================================================
// var at file scope: a variable assigned in the macro body is invisible inside
// functions, and every one of these is read inside NellieTPipeline().
var MITO_CHANNEL    = 1;       // channel number, mapped per image

/* Which measurements become columns: Mitochondrial morphology's catalogue
 * (BuildMitoMeasures, hand-copied), whose column names stay its own so every
 * copied function reads them, written with a Nellie_ prefix; then the
 * motility readouts' catalogue (NellieTMotilityMeasures), Total alone. Each
 * entry's three boxes, Total, In mask and Outside mask, as "1,0,0".
 */
var MeasCol   = newArray(0);
var MeasLabel = newArray(0);
var MeasHead  = newArray(0);
var MeasOn    = newArray(0);
var MeasText  = newArray(0);
var MotCol    = newArray(0);
var MotLabel  = newArray(0);
var MotHead   = newArray(0);
var MotOn     = newArray(0);
var MotText   = newArray(0);
//Every column written carries it (Nellie readout scope, decision 2)
var NELLIE_PREFIX = "Nellie_";

// ===== Nellie's run, for the record =======================================
//start's answer: Nellie's, Python's, numpy's, scipy's, scikit-image's versions, the CPU
var NellieVersions = "";
//Series on which Nellie switched itself to low memory (must stay 0: the
//helper stops rather than measure chunks, Nellie.groovy's head)
var NellieLowMemory = 0;
//Series Nellie segmented but could not track: their motility NA, every other readout measured
var NTMotFailed = 0;
var NTMotFailNames = "";
//Labelled pixels Nellie's smoothing put past the outline, cleared, over the
//run, and the frames they were on
var NellieOutsidePx = 0;
var NellieOutsideSel = 0;
//Diagnostics/Nellie per frame.csv's rows, joined by newlines
var NellieDiagRows = "";
var NellieSeconds = 0;
var NellieInstalled = "";

// ===== internal =============================================================
var idOrig, idCell;
var unit, pw, ph, pxArea;
var prevComponents, prevFgFrac, prevEmpty;
var mitoArea, cellArea, totalLen, totalBranch, totalEnds, asJunc;
var mitoMeanAR, mitoMeanFF;
var mitoMeanSolidity, mitoWidthUm, mitoBranchAR, mitoTortuosity, mitoBranchLen;
//Whether anything has been printed yet this run - see LogLine
var LogStarted = false;
//Set while the measurement loop's progress readout owns the Log: LogLine
//buffers instead of printing, and FlushLogBuffer empties it afterwards.
var LogDeferred = false;
var LogBuffer = "";
//Series that failed a guard and left the run, named in the completion dialog.
var SkipCount = 0;
var SkipNames = "";
//Series measured at a micron pixel size of their own other than the run's
var CalibDiffer = 0;
var CalibDifferName = "";

/* The sheet's answer a harness gives in the operator's place
 * (NellieTSetupDialog), "" for the operator; the harness that renders the
 * sheet reads its spec from the block's fluoromap.sheet.last
 */
var NellieTSetupScripted = "";
/* REPEAT ANALYSIS and APPLY SETTINGS ONLY. The names are Mitochondrial
 * morphology's because its MitoPixelSize and Mitochondrial morphology T's
 * MitoTPrime, hand-copied, read them.
 */
var MitoRepeat = 0;
var MitoPixelTyped = 0;
var MitoApplied = 0;
var MitoAppliedLines = newArray(0);
var MitoAppliedText = "";
var MitoAppliedChannel = 0;
var MitoAppliedPixel = 0;


// ============================================================================
//  Main
// ============================================================================

ReadMeasurementConfig();

setOption("BlackBackground", true);
setBackgroundColor(0, 0, 0);
run("Options...", "iterations=1 count=1 black");
run("Colors...", "foreground=white background=black selection=yellow");
run("Clear Results");
close("*");
//The Log opens on the first line this run prints, never here (LogLine)

//Mitochondrial morphology's own: the particle count's rows carry perimeter, fit and shape (MitoShapeMeans)
run("Set Measurements...", "area mean perimeter fit shape display redirect=None decimal=6");

//The measurement catalogues, at their defaults, before anything can ask about them
BuildNellieTMeasures();

// ---- Files ------------------------------------------------------------
/* Timecourse Selections/, through Timecourse's own walk (BuildTimecourseFileList,
 * a copy held identical), since the block's BuildFileList walks Individual
 * Selections/ and OpenImage refuses a time axis. FRAP Series/ is never read
 * (the scope's decision 5).
 */
BuildTimecourseFileList();
if (PathList.length == 0)
    exit("No time series were found under " + ResultsPath + "\n \n"
        + "Mitochondrial morphology T (Nellie) reads the Timecourse Selections folder inside each condition.\n"
        + ""
        + "Segmentation and Draw ROIs save selections there only for images with frames.");

//Which series Setup merged from separate files (the boundary record), before anything asks
LoadBoundaryManifest();
ClassifySeries();
if (NativeSelections == 0) {
    exit("Every series here was merged from separate files.\n \n"
        + "Merged series have no frame interval, so Nellie cannot follow their mitochondria\n"
        + "over time here. Timecourse measures those series, one value per\n"
        + "acquisition.");
}

/* REPEAT ANALYSIS: analysis 1's channel, readouts, mask, output, summaries,
 * clock and interval applied (NellieTRepeatApply), and no window opens. The
 * first series acquired as one file is opened hidden for its frame interval,
 * and in a repeat for its pixel size (MitoTPrime, Mitochondrial morphology T's).
 */
MitoRepeat = NellieTRepeatApply();
MitoTPrime();

/* THE MASKS WINDOW FIRST, asked only when a mask with frames is
 * saved for these series (the block's AskMaskUse, on the series themselves).
 * With a mask the headline readouts open with all three boxes. APPLY SETTINGS
 * ONLY: the sheet opens on analysis 1's answers (NellieTAppliedDefaults). The
 * sheet shows the middle frame of a series acquired as one file, drawn at
 * random (NellieTShowFrame).
 */
if (MitoRepeat == 0) {
    AskMaskUse();
    if (MeasureMask != "") BuildNellieTMeasures();
    MitoApplied = NellieTAppliedDefaults();
    setBatchMode(true);
    NellieTShowFrame();
    ShowChannelReference();
    /* The Masks row's drift warning (D8): how many series are not
     * drift-registered, read hidden before the sheet (FixedDriftSurvey)
     */
    ntDrifts = FixedDriftSurvey();
    FixedAlert = FixedDriftAlert(ntDrifts[0], ntDrifts[1]);
    selectImage("Original Image");
    setBatchMode(false);
    PlaceChannelReferenceWindow();
    NellieTSetupDialog();
    if (isOpen("Original Image")) selectImage("Original Image");
    MitoPixelSize();
}
close("*");
//The clock, the rate and the columns, settled once whichever way the sheet was answered
NellieTSettle();

/* Nellie installed the first time, and its worker started once a session
 * (NelliePrepare, the 2D routine's): after the sheet, so nothing is downloaded
 * for a run the operator closed
 */
NelliePrepare();

// ---- Measurement pass ----
RaiseMainWindow();
setBatchMode(true);

CellCount   = 0;
NoOutline   = 0;
RowsWritten = 0;
//Per-series lines are held back while the progress readout owns the Log (LogLine)
LogDeferred = true;
ntStepShown = 0;
SkipCount = 0;
SkipNames = "";
RowLabels = newArray(0);
RowValues = newArray(0);
/* The extra file the Output row asked for, started before the pass: none for
 * Population, and none for Save masks only. Per object's rows go through a
 * file of a frame's own first, in this run's own folder (NellieTFrameRows,
 * NellieTObjectsMove), so the frame and its time can follow the Label. A
 * mitochondrion is numbered on each frame alone: following one from frame to
 * frame is Object tracking's
 */
MitoObjectPath = "";
MitoObjectRows = 0;
NellieTObjectPath = "";
NellieTracePath = "";
ntRun = NellieTRunFolder();
NellieTFrameRows = ntRun + "frame objects.csv";
if (MitoMasksOnly == 0) {
    if (MitoOutput == "objects") {
        ntObjHead = NellieTObjectHeader();
        NellieTObjectPath = ExtraFileStart("objects", ntObjHead);
    }
    if (MitoOutput == "traces") {
        ntTrHead = NellieTTraceHead();
        NellieTracePath = ExtraFileStart("traces", ntTrHead);
    }
}
ntT0 = getTime();
for (f = 0; f < PathList.length; f++) {
    //One step a series, reported at its head (ReportProgressStep)
    ntStepShown = ReportProgressStep(f, PathList.length, ntStepShown, "Nellie T measurement", "measured");
    CellCount++;
    //No clock: skipped and counted, measured by Timecourse
    if (SeriesMerged[f] == 1) {
        MergedSkipped++;
        continue;
    }
    mskHad = MasksSaved;
    mskInterval = IntervalSkipped;
    NellieTMeasureOne(f);
    close("*");
    //A selection this run saved no mask for keeps no earlier run's either, apart from one left for a run at its own frame interval
    if (MasksSaved == mskHad && IntervalSkipped == mskInterval) {
        mskName = MITO_MASK;
        if (FixedMask == 1) mskName = FixedMaskName(mskName);
        DropOldMask(mskName, f);
    }
}
NellieTPassMs = getTime() - ntT0;
ntStepShown = ReportProgressStep(PathList.length, PathList.length, ntStepShown, "Nellie T measurement", "measured");
close("*");
setBatchMode(false);
/* NELLIE'S WORKER IS STOPPED once the pass is done, as the 2D routine stops
 * it: a Python worker left alive keeps a headless or -batch Fiji from exiting
 */
ntStop = NellieCall("stop");
//This run's own temporary folder, and nothing else
NellieTRunClean();

LogDeferred = false;
FlushLogBuffer();

FlushRows();

/* Two counts from two sources, as Mitochondrial morphology T states them: the
 * series the loop opened less those it skipped by name, against the rows built
 */
NellieTRowsWanted = CellCount - MergedSkipped - SkipCount;
if (MitoMasksOnly == 1) NellieTRowsWanted = 0;
LogLine("Series found: " + PathList.length + "   opened: " + CellCount
    + "   skipped: " + SkipCount + "   merged: " + MergedSkipped);
LogLine("Rows expected: " + NellieTRowsWanted + "   rows written: " + RowsWritten
    + "   rows in the table: " + nResults + "   masks saved: " + MasksSaved);

if (SkipCount > 0) {
    ntSkipNote = "" + RecordCount(SkipCount, "series was", "series were") + " skipped:\n" + SkipNames;
    AddCompletionNote(ntSkipNote);
}
DroppedMasksNote();
if (MergedSkipped > 0) {
    ntMergedNote = "" + RecordCount(MergedSkipped, "selection", "selections") + " in " + d2s(MergedSeriesCount, 0)
        + " series merged from separate files had to be skipped.\n"
        + "Merged series have no frame interval, so they have no readouts over time here.\n"
        + "Timecourse measures those series, one value per acquisition.";
    AddCompletionNote(ntMergedNote);
}
if (MTFrameFails > 0) {
    ntFrameNote = "" + RecordCount(MTFrameFails, "frame", "frames") + " in " + d2s(MTFrameSeries, 0)
        + " series could not be measured and will be missing from every summary:\n" + MitoTFrameNames;
    AddCompletionNote(ntFrameNote);
}
if (CalibDiffer > 0) {
    ntDiffNote = "" + RecordCount(CalibDiffer, "series has", "series have")
        + " a pixel size other than " + d2s(PixelSizeUm, 4)
        + " um/px.\nFirst: " + CalibDifferName
        + "\nEach was measured with its own. Check that you meant to use two objectives.";
    AddCompletionNote(ntDiffNote);
}
if (CellCount != PathList.length) {
    ntVisitNote = "MISMATCH: " + d2s(CellCount, 0)
        + " of " + d2s(PathList.length, 0) + " files were opened";
    AddCompletionNote(ntVisitNote);
}
if (RowsWritten != NellieTRowsWanted) AddCompletionNote("MISMATCH: a series was neither skipped nor measured");
if (nResults != RowsWritten) {
    ntTblNote = "MISMATCH: the results table holds " + d2s(nResults, 0)
        + " rows, not the " + d2s(RowsWritten, 0) + " that were built";
    AddCompletionNote(ntTblNote);
}
if (MaskSaveFails > 0) {
    ntSaveNote = "" + RecordCount(MaskSaveFails, "series has", "series have") + " no saved " + MITO_MASK + ", because saving it failed. First: " + MaskSaveFailName;
    AddCompletionNote(ntSaveNote);
}
if (MitoRegionStray > 0) {
    ntStrayNote = "MISMATCH: " + d2s(MitoRegionStray, 0) + " skeleton pixels are in neither the In mask nor the Outside mask region";
    AddCompletionNote(ntStrayNote);
}
//Per object's or Time traces' note that the analysis apps cannot read the file; nothing for Population
if (NellieTObjectPath != "") ExtraFileEnd("objects");
if (NellieTracePath != "") ExtraFileEnd("traces");
if (MitoObjectStray > 0) {
    ntObjNote = "MISMATCH: " + d2s(MitoObjectStray, 0) + " skeleton pixels are not in any mitochondrion of the per-object file";
    AddCompletionNote(ntObjNote);
}
if (FrameOrderOnly == 1) {
    if (MitoMasksOnly == 0) AddCompletionNote("Reported in frame numbers, not seconds. Every slope is per frame, and its\n"
        + "column says so. Do not pool these rows with rows measured in seconds.");
}
//A series measured whose frames were not registered, said (the block's DriftNote, "" when every one was)
ntDrift = DriftNote(MTDriftReg, MTDriftPart, MTDriftNot, MTDriftOff, MTDriftNone);
if (ntDrift != "") AddCompletionNote(ntDrift);
//The motility readouts on those series, said apart: a drifting stage moves every pixel
ntMotNote = NellieTMotilityNote();
if (ntMotNote != "") AddCompletionNote(ntMotNote);
//Series Nellie could not track: their motility NA, every other readout measured
if (NTMotFailed > 0) {
    ntLostNote = d2s(NTMotFailed, 0) + " series could not be tracked by Nellie, so the motility readouts are NA there.\n"
        + "Their other readouts are measured:\n" + NTMotFailNames;
    AddCompletionNote(ntLostNote);
}
//A series measured that faded, said: Nellie's readouts can move with brightness alone
ntFadeNote = NellieTFadeNote();
if (ntFadeNote != "") AddCompletionNote(ntFadeNote);

//Each frame's cuts and each series' seconds, for checking the run, not for analysis
NellieTWriteDiagnostics();
WriteNellieTSettings();

close("Log");
if (MitoMasksOnly == 1) {
    //One mask for every frame says how its masks were made (the block's MasksOnlyEndAs)
    ntFixedFrames = "";
    if (FixedMask == 1) ntFixedFrames = FixedFramesText(FixedLow, FixedHigh);
    MasksOnlyEndAs(MasksSaved, ntFixedFrames);
    exit;
}
ntResults = MeasureResultsName();
WriteResultsCSV(ntResults, RowsWritten);
exit;

/* AN EARLIER RUN'S MASK of selection domIndex, deleted when this run
 * saves none for it: left there, a later measurement in the mask would read it
 * as this run's. A selection with no mask is skipped by name there. Counted for
 * the end-of-run note (DroppedMasksNote).
 */
function DropOldMask(domMask, domIndex) {
    domFolder = MaskFolderName();
    domPath = MaskPathFor(domFolder, domMask, domIndex);
    if (!File.exists(domPath)) return;
    domOk = File.delete(domPath);
    if (!File.exists(domPath)) MasksDropped++;
}

function DroppedMasksNote() {
    if (MasksDropped == 0) return;
    dmnWhat = RecordCount(MasksDropped, "selection", "selections");
    AddCompletionNote("An older mask was deleted for " + dmnWhat + " where this run saved none, so later measurements cannot use it.");
}


// ============================================================================
//  Mitochondrial morphology's functions, hand-copied byte for byte (verify.sh
//  HAND_COPIES): change one there, change it here
// ============================================================================

/* The cell on screen while the channel is being chosen.
 *
 * Shown the way the setup macro shows its representative image, for the same
 * question: channels separable, not merged. A composite cannot answer "which
 * channel holds the mitochondria" - every channel is in it at once - so the
 * display mode is "color" and the C slider stays live.
 *
 * Each channel is stretched on its own first, or a dim channel sits invisible
 * beside a bright one and reads as an empty channel rather than a dim one.
 * Display range only: nothing here changes a pixel value, and MitoPipeline
 * re-derives everything it needs from the data.
 *
 * setDisplayMode throws on a single-image window, hence the
 * channel-count guard.
 */
function ShowChannelReference() {
    selectImage("Original Image");
    /* The cell's outline as the selection: the pipeline's stretch reads it
     * as an outline,
     * so each channel's range is the cell's and a
     * brighter neighbour clips to white instead of leaving the cell black.
     */
    SelectionROI();
    getDimensions(scrW, scrH, scrC, scrZ, scrT);
    if (scrC > 1) {
        for (scr = 1; scr <= scrC; scr++) {
            Stack.setChannel(scr);
            resetMinAndMax();
            autoBrightnessContrast();
            //In grey, as Puncta count's is
            PreviewGrey();
        }
        Stack.setChannel(1);
        Stack.setDisplayMode("color");
    } else {
        resetMinAndMax();
        autoBrightnessContrast();
        PreviewGrey();
    }
    //Duplicate would crop to the outline
    run("Select None");
    /* The window is not placed here. This runs inside batch mode, where there is
     * no window yet - the caller leaves batch mode and then places what appears.
     */
    //Scrolling tool: the operator's only job here is to look and move the
    //slider, and a drawing tool would leave a selection on the image the
    //visualization pass is about to use.
    setTool("hand");
}

/* The current image's LUT in grey, as the automated Image processing greys its
 * local thresholding preview: each entry the brightest of its red, green and
 * blue, so the display range and the display gamma's curve stay as they were
 * and only the hue goes. A display change on the window shown: no pixel and no
 * saved file is touched. An RGB has no LUT and is left alone. Hand-duplicated
 * from that macro, BYTE-IDENTICAL: change one, change both.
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

/* Top right, clear of the setup window's column - the standard appraisal
 * placement from the segmentation macros, in fractions so it follows the
 * monitor, starting past the setup window's right edge as that window last
 * showed (MitoRoomLeft), never left of 40% of the width less 20 px. Before the
 * setup window has shown, the window narrows it as it comes up (PictureRoom in
 * Thresholding windows.js, OptionsSheet.room).
 *
 * not used by the visualization loop, which has its own pair placement above.
 * This one window exists for the length of one dialog and is then re-placed by
 * PlaceMitoPreview.
 */
function PlaceChannelReferenceWindow() {
    if (!isOpen("Original Image")) return;
    selectImage("Original Image");
    pcrX = MitoRoomLeft("mito.setup", screenWidth * 0.40 - 20);
    pcrW = screenWidth - 20 - pcrX;
    pcrH = screenHeight * 0.86;
    setLocation(pcrX, 20, pcrW, pcrH);
}

/* Where a picture beside a Mito window may start: 8 px past the right edge
 * that window last showed at this Fiji session, which it keeps in the Java
 * property fluoromap.room.<rlKey> (PictureRoom in Thresholding windows.js,
 * OptionsSheet.room), and never left of rlLeast. Before the window has shown,
 * rlLeast. A window across all but 200 px of the screen leaves rlLeast too:
 * no picture fits beside it (a picture 60% of a 1536-wide screen meets windows
 * 714 to 893 wide).
 */
function MitoRoomLeft(rlKey, rlLeast) {
    rlRight = parseInt(call("java.lang.System.getProperty", "fluoromap.room." + rlKey, "0"));
    if (isNaN(rlRight)) rlRight = 0;
    rlLeft = maxOf(rlLeast, rlRight + 8);
    if (rlLeft > screenWidth - 200) rlLeft = rlLeast;
    return rlLeft;
}

/* A Mito window's picture kept clear of it, as spec text: the picture rsId,
 * or with rsId 0 the one on screen, the preview, else the cell, named by title
 * so nothing is selected; and the key the window's right edge is kept under for
 * MitoRoomLeft. The window narrows a picture that reaches under it as it comes
 * up (PictureRoom in Thresholding windows.js, OptionsSheet.room).
 */
function MitoRoomSpec(rsKey, rsId) {
    rsOut = ", room: {key: '" + rsKey + "', image: " + d2s(rsId, 0)
        + ", titles: ['Mito preview', 'Original Image']}";
    return rsOut;
}

/* Applied per image rather than once, and the image's own scale kept when it
 * states one in microns. Only a cell with no micron scale takes the run's
 * (ResolvePixelSize), as Cell and Nuclear morphology's ApplyCellCalibration
 * does: stamped on every cell, the run's one value - settled from whichever
 * cell the run picked - measured a set of two pixel sizes (two objectives,
 * which Setup's override leaves alone) at one of them, every length and area of
 * the other's cells wrong. The measurement loop counts the cells that differ.
 *
 * pixel=1 is the aspect ratio and d2s keeps six decimals; a bare
 * number in the option string kept four [rulebook].
 */
function ApplyCalibration() {
    selectImage("Original Image");
    run("Select None");
    getPixelSize(acUnit, acW, acH);
    acOwn = IsMicronUnit(acUnit);
    if (acOwn) {
        if (acW <= 0) acOwn = false;
    }
    if (!acOwn) run("Set Scale...", "distance=1 known=" + d2s(PixelSizeUm, 6) + " pixel=1 unit=micron");
    getPixelSize(unit, pw, ph);
    pxArea = pw * ph;
}

function IsMicronUnit(u) {
    if (u == "micron")  return true;
    if (u == "microns") return true;
    if (u == "um")      return true;
    if (u == fromCharCode(181) + "m") return true;
    return false;
}

/* The catalogue of measurements, one entry per column, in the order they are
 * written - which is the order the app lists them in, and the order the screen
 * asks them. Every one is a box, and none ticked is refused (see
 * MitoMeasuresDialog). Each carries a descriptor, the sentence beside its box,
 * which starts with the column's name.
 *
 * TICKED TO START WITH, THE THREE HEADLINE READOUTS (below), so a run that
 * never opens the sheet writes three columns. The rest are behind Expanded
 * measurements.
 *
 * Mito count per 100 um2 of cell is the count over the
 * cell's area. Per 100 um2 rather than per um2 so a typical cell reads in
 * single or double figures: three cells hold 170-230 objects in
 * about 2100 um2, about 9 per 100 um2, where per um2 would be 0.09.
 *
 * "Object count and shape" is the classic per-mitochondrion set:
 * count, aspect ratio and form factor, each connected structure in the mask
 * counted as one mitochondrion. It is not as good as the network readouts -
 * a network is one object, however large - but it stays.
 *
 * ⚠ THE ORDER HERE IS THE ORDER OF MitoMeasureValues. A value is matched to its
 * column by position, so an entry added here is added there in the same place.
 */
/* THE HEADLINE READOUTS, ticked by default, one for each question about a
 * cell's mitochondria that a readout here answers well. Tested twice against
 * cells punctate and networked by eye: all 124 cells of a HyPer7 experiment
 * against its obviously punctate cell, and all 407 cells of a stressors
 * experiment on the half cut's masks, against two networked DMSO cells and two
 * punctate TBHP cells:
 *   how much          Mito_Area_per_Selection_Area (moves with no shape readout)
 *   how long          Mean_Branch_Length_um (Hyper7 3rd of 124, about half.
 *                     Stressors 0.80 um in the punctate cells against 1.16 to
 *                     1.51, Cliff's delta TBHP against DMSO 0.93 and 0.68 in
 *                     the two lines)
 *   how fragmented    Ends_per_Mito_Length (Hyper7 3rd, 2.4 to 3 times.
 *                     Stressors 3.7 to 3.8 against 1.5 to 2.2, 0.92 and 0.68.
 *                     The cells at either end of both sets are dots and
 *                     networks by eye, and it is blind to how much
 *                     mitochondria there is)
 * The count per 100 um2 is not one of them.
 * On the 407 cells it follows how much mitochondria is found as
 * much as their shape: its low end held dim punctate cells beside networks,
 * its TBHP effect was the weakest shape readout's (0.58 and 0.32), and it
 * moved with free ends per um at rho 0.54 only. It opens Object count
 * and shape, unticked, which leaves every later entry at its index.
 * The rest are below them, unticked. The object shape means, solidity and the
 * branch aspect ratio move with free ends per um (|rho| 0.86 to 0.97 over the
 * 124 cells, 0.96 to 0.99 over the 407), so they are kept for those who look
 * for them by name, not headlined. Junctions per um is its own axis
 * (branching): it did not tell the punctate cell from the networks, and on
 * the 407 its TBHP effect was weak (0.61 and 0.32). Tortuosity tracks how
 * short the branches are more than how they bend. The width is not
 * among them: dots and tubules alike sit at the
 * diffraction limit, 0.46 to 0.60 um over 90% of the 124 cells, so what moves
 * it is the mask's edge more than the mitochondria.
 *
 * Measured and NOT offered, each a repeat of a readout here over those cells:
 * Mitochondria Analyzer's branches, junctions and total branch length per
 * mito and mean perimeter and object area (|rho| 0.91 to 0.99 with free ends
 * per um or the form factor), area over skeleton length (which reads round
 * objects as thick), and QC_Foreground_Fraction, the area fraction
 * itself but at the outline's edge. A repeat of a run that wrote it writes
 * the area fraction (MitoRepeatApply).
 *
 * EACH DESCRIPTOR: the column's name, then what it means
 * in plain words, then how it is measured, as short as it will go. No
 * closing period, as on the menu's blurbs. Labels carry no comma, which the
 * settings file's CsvText puts in quotes. Mean_Inverse_Circularity
 * is the mitochondria literature's form factor, perimeter^2 / (4 pi area),
 * named apart from Outline shape's Form_Factor, its inverse,
 * so its label says form factor.
 */
function BuildMitoMeasures() {
    bmmSq = "um" + fromCharCode(178);
    MeasCol = newArray(0);
    MeasLabel = newArray(0);
    MeasHead = newArray(0);
    MeasOn = newArray(0);
    MeasText = newArray(0);
    AddMitoMeasure("Mito_Area_per_Selection_Area", "Mito area per selection area", "Headline readouts", 1,
        "Mito_Area_per_Selection_Area: Mitochondrial content of the cell. The share of the selection that is mitochondria, 0 to 1");
    AddMitoMeasure("Mean_Branch_Length_um",    "Mean branch length (um)", "", 1,
        "Mean_Branch_Length_um: How far mitochondria run between ends and branch points. Falls as they fragment");
    AddMitoMeasure("Ends_per_Mito_Length",      "Free ends per um of network", "", 1,
        "Ends_per_Mito_Length: How fragmented the mitochondria are. Free ends per um of network, two more for every break");
    AddMitoMeasure("Mito_Count_per_100_um2_Selection_Area", "Mito count per 100 " + bmmSq, "Object count and shape", 0,
        "Mito_Count_per_100_um2_Selection_Area: How many separate pieces, per 100 " + bmmSq + " of cell. Rises as mitochondria fragment, and when more of them are found");
    AddMitoMeasure("Mean_Inverse_Circularity", "Mean form factor", "", 0,
        "Mean_Inverse_Circularity: How long or branched each piece is. 1 for a round dot, higher for longer or branched");
    AddMitoMeasure("Mean_Aspect_Ratio",        "Mean ellipse aspect ratio", "", 0,
        "Mean_Aspect_Ratio: How elongated each piece is. Long axis over short axis of its fitted ellipse, 1 for a dot");
    AddMitoMeasure("Mean_Solidity",            "Mean solidity", "", 0,
        "Mean_Solidity: How compact each piece is. 1 for a dot or straight rod, lower for branched or bent");
    AddMitoMeasure("Mito_Count",               "Mito count", "", 0,
        "Mito_Count: How many separate pieces. A connected network counts as one");
    AddMitoMeasure("Mean_Branch_Aspect_Ratio", "Mean branch aspect ratio", "Branches and network", 0,
        "Mean_Branch_Aspect_Ratio: How tubular the branches are. Each branch's length over its width, 1 for a dot");
    AddMitoMeasure("Mean_Branch_Tortuosity",   "Mean branch tortuosity", "", 0,
        "Mean_Branch_Tortuosity: How winding the branches are. Path length over straight distance, 1 if straight. Short branches read near 1");
    AddMitoMeasure("Junctions_per_Mito_Length", "Junctions per um", "", 0,
        "Junctions_per_Mito_Length: How branched the network is. Branch points per um of mitochondria");
    AddMitoMeasure("Mean_Mito_Width_um",       "Mean mito width (um)", "", 0,
        "Mean_Mito_Width_um: Mitochondrial thickness. Dots and tubules are both near the diffraction limit, about 0.5 um, so only swelling changes it much");
    AddMitoMeasure("Mito_Area_um2",             "Mito area (" + bmmSq + ")", "Totals and counts", 0,
        "Mito_Area_um2: Total area of mitochondria");
    AddMitoMeasure("Mito_Length_um",            "Mito length (um)", "", 0,
        "Mito_Length_um: Total length of mitochondria, along their center lines");
    AddMitoMeasure("Selection_Area_um2",        "Selection area (" + bmmSq + ")", "", 0,
        "Selection_Area_um2: Area of the selection");
    AddMitoMeasure("N_Ends",                   "Free ends", "", 0,
        "N_Ends: Number of free ends");
    AddMitoMeasure("N_Junctions",              "Junctions", "", 0,
        "N_Junctions: Number of branch points");
    AddMitoMeasure("N_Branches",               "Branches", "", 0,
        "N_Branches: Number of branches");
}

/* One readout of the catalogue. ammOn 1 opens it ticked: its Total box, and
 * with a mask in use (MeasureMask) its In mask and Outside mask boxes too, as
 * Intensity opens its readouts. MeasOn holds each readout's three boxes as
 * the block's readout rows answer them, "1,0,0" (Total, In mask, Outside mask).
 */
function AddMitoMeasure(ammCol, ammLabel, ammHead, ammOn, ammText) {
    ammTicks = "0,0,0";
    if (ammOn == 1) {
        ammTicks = "1,0,0";
        if (MeasureMask != "") ammTicks = "1,1,1";
    }
    MeasCol   = Array.concat(MeasCol, ammCol);
    MeasLabel = Array.concat(MeasLabel, ammLabel);
    MeasHead  = Array.concat(MeasHead, ammHead);
    MeasOn    = Array.concat(MeasOn, ammTicks);
    MeasText  = Array.concat(MeasText, ammText);
}

//Each readout's In mask and Outside mask boxes cleared, its Total kept
function MitoDropMaskParts() {
    for (mdp = 0; mdp < MeasOn.length; mdp++) {
        mdpA = ReadoutPart(MeasOn[mdp], 0);
        MeasOn[mdp] = d2s(mdpA, 0) + ",0,0";
    }
}

/* Every measurement of the current cell's part mvP, one per catalogue entry
 * and in its order (BuildMitoMeasures), whether or not it is ticked: 0 the
 * whole selection, 1 inside the mask, 2 outside it, from the part's totals
 * (MitoPartStore, MitoRegionMeasure). WriteRow keeps the ticked ones. Each is
 * a string: see WriteRow. A part with no pixels (an empty region) has its
 * area 0 and NA for every other readout.
 */
function MitoMeasureValues(mvP) {
    if (PtEmpty[mvP] == 1) {
        mmvAll = newArray(MeasCol.length);
        for (mmv = 0; mmv < MeasCol.length; mmv++) {
            mmvAll[mmv] = "NA";
            mmvName = MeasCol[mmv];
            if (mmvName == "Selection_Area_um2") mmvAll[mmv] = d2s(0, 4);
        }
        return mmvAll;
    }
    mvSel = PtSel[mvP];
    mvMito = PtMito[mvP];
    mvLen = PtLen[mvP];
    mvObj = PtObj[mvP];
    r1 = "NA";  if (mvSel > 0) r1 = d2s(mvMito / mvSel, 5);
    //Tip to tip, lone points counted (MitoSkeletonTotals): not Mito_Length_um over N_Branches
    rBl = "NA"; if (!isNaN(PtBLen[mvP])) rBl = d2s(PtBLen[mvP], 5);
    rW = "NA";  if (!isNaN(PtWidth[mvP])) rW = d2s(PtWidth[mvP], 5);
    rBa = "NA"; if (!isNaN(PtBAR[mvP])) rBa = d2s(PtBAR[mvP], 4);
    rTo = "NA"; if (!isNaN(PtTort[mvP])) rTo = d2s(PtTort[mvP], 4);
    rSo = "NA"; if (!isNaN(PtSol[mvP])) rSo = d2s(PtSol[mvP], 4);
    r3 = "NA";  if (mvLen  > 0) r3 = d2s(PtEnds[mvP] / mvLen, 5);
    r4 = "NA";  if (mvLen  > 0) r4 = d2s(PtJunc[mvP] / mvLen, 5);
    r6 = "NA";  if (!isNaN(PtAR[mvP])) r6 = d2s(PtAR[mvP], 4);
    r7 = "NA";  if (!isNaN(PtFF[mvP])) r7 = d2s(PtFF[mvP], 4);
    //Per 100 um2 of cell, so a typical cell reads in single or double figures
    r8 = "NA";  if (mvSel > 0) r8 = d2s(100 * mvObj / mvSel, 4);
    //A region's branches are shares: one its edge crosses counts by the part inside.
    //One mitochondrion's (part 3) are whole: a skeleton lies inside one object
    rNb = d2s(PtBranch[mvP], 0);
    if (mvP == 1) rNb = d2s(PtBranch[mvP], 3);
    if (mvP == 2) rNb = d2s(PtBranch[mvP], 3);
    mmvAll = newArray(r1, rBl, r3,
        r8, r7, r6, rSo, d2s(mvObj, 0),
        rBa, rTo, r4, rW,
        d2s(mvMito, 4), d2s(mvLen, 4), d2s(mvSel, 4),
        d2s(PtEnds[mvP], 0), d2s(PtJunc[mvP], 0), rNb);
    return mmvAll;
}

/* Buffers one cell's row. Not written to the Results table here: MitoPipeline
 * uses that table as scratch - Analyze Particles with "clear display" and
 * Analyze Skeleton both wipe it - so a row set now would be gone by the end of
 * the next cell. FlushRows puts the whole buffer in at the end.
 *
 * Every value is stored as a string, including the defined ones.
 * That is a precaution, not a requirement - a single column can hold `111`,
 * then the string "NA", then `333`, and all three survive to disk. It is kept
 * because one type per column is easier to reason about than a mixture, and it
 * costs nothing.
 *
 * NA rather than 0 wherever a ratio is undefined IS a requirement: zero for a
 * cell with no surviving mitochondria is a legal measurement value, so it reads
 * as biology and drags condition means down. NaN written into a numeric column
 * would also be safe - it reaches the CSV as the text `NaN`, which R maps to NA
 * - but "NA" is what the README promises.
 *
 * The append-mode header guard the standalone version carried is gone. It
 * existed because that version appended one row per run with File.append, so a
 * file written with one choice of columns could be appended to with another,
 * giving rows that silently misaligned under a valid header. This
 * version writes the whole table once, which cannot misalign. Do not
 * reintroduce File.append here without bringing the guard back with it.
 */
function WriteRow() {
    wrAll = MitoMeasureValues(0);
    if (wrAll.length != MeasCol.length)
        exit("Mito morphology: " + d2s(wrAll.length, 0) + " measurements for "
           + d2s(MeasCol.length, 0) + " columns. This is a bug in FluoroMAP, not in your settings.");
    //In and outside the mask, when the run measures in one (MitoRegionMeasure)
    wrIn = wrAll;
    wrOut = wrAll;
    if (MeasureMask != "") {
        wrIn = MitoMeasureValues(1);
        wrOut = MitoMeasureValues(2);
    }
    //In BuildColumnList's order: each readout's ticked parts side by side
    wrVals = newArray(0);
    for (wr = 0; wr < MeasCol.length; wr++) {
        for (wrp = 0; wrp < 3; wrp++) {
            wrOn = ReadoutPart(MeasOn[wr], wrp);
            if (wrOn == 0) continue;
            if (wrp == 0) wrVals = Array.concat(wrVals, wrAll[wr]);
            if (wrp == 1) wrVals = Array.concat(wrVals, wrIn[wr]);
            if (wrp == 2) wrVals = Array.concat(wrVals, wrOut[wr]);
        }
    }

    wrLbl     = MakeLabel(MITO_CHANNEL, 1, CleanName);
    RowLabels = Array.concat(RowLabels, wrLbl);
    RowValues = Array.concat(RowValues, wrVals);
}

/* Buffer -> Results table, in one pass, after every image is closed. The
 * table is cleared first: whatever Analyze Skeleton left in it on the last cell
 * is scratch, and appending underneath it would put real rows below junk.
 */
function FlushRows() {
    run("Clear Results");
    frCols = MitoColNames.length;
    for (fr = 0; fr < RowLabels.length; fr++) {
        for (fc = 0; fc < frCols; fc++) {
            setResult(MitoColNames[fc], fr, RowValues[fr * frCols + fc]);
        }
        setResult("Label", fr, RowLabels[fr]);
    }
    updateResults();
}

/* The finished mask, "MitoMask", saved as selection MitoMeasureIndex's
 * Mitochondrial_Mask through the block's SaveSelectionMask (16-bit labels,
 * cleared outside the outline, calibrated and stamped), found on
 * MITO_CHANNEL, into _Measurement - Mitochondria/Masks/ whatever mask the
 * run measures in (the block's MaskFolderName). Every measured selection
 * saves one, an empty mask where nothing was found, on every run, a repeat
 * and Save masks only included. One the block could not save is counted
 * (MaskSaveFails) and named in the end-of-run notes. The labels are
 * MitoMaskLabels', so mitochondrion n of the mask is the per-object file's
 * Object_Number n.
 */
function MitoSaveMask() {
    msmSrc = "MitoMask";
    msmLab = MitoMaskLabels("MitoMask");
    if (msmLab != "") msmSrc = msmLab;
    msmOk = SaveSelectionMask(msmSrc, MITO_MASK, MITO_CHANNEL, MitoMeasureIndex);
    if (msmLab != "") close(msmLab);
    selectImage("MitoMask");
    if (msmOk == 1) {
        MasksSaved++;
        return;
    }
    MaskSaveFails++;
    if (MaskSaveFailName == "") MaskSaveFailName = CleanName;
}

/* The objects of the 0/255 mask mlMask as labels, by the call MitoWriteObjects
 * labels them with: Analyze Particles on its 255 pixels, show=[Count Masks]
 * with clear, so the labels are 1..N in the order the per-object file numbers
 * its rows (rulebook, A Count Masks label is a Results-table row number). The
 * Results table is this pass's scratch space (MitoPipeline), and is cleared
 * after. Returns the labels' title, "MitoMask Labels", or "" for an empty
 * mask, which is saved as it is. mlMask is left as it was.
 */
function MitoMaskLabels(mlMask) {
    close("MitoMask Labels");
    selectImage(mlMask);
    run("Select None");
    getRawStatistics(mlN, mlMean, mlMin, mlMax);
    if (mlMax == 0) return "";
    setThreshold(255, 255);
    run("Analyze Particles...", "size=0-Infinity show=[Count Masks] clear display");
    mlTitle = getTitle();
    mlId = getImageID();
    selectImage(mlMask);
    resetThreshold();
    if (!startsWith(mlTitle, "Count Masks of ")) exit("Mitochondrial morphology: Analyze Particles made no labels of the objects for the saved mask, on " + CleanName + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
    run("Clear Results");
    selectImage(mlId);
    rename("MitoMask Labels");
    return "MitoMask Labels";
}

/* A selection whose mask is not saved, or does not fit it, named as SkipCell
 * names one, capped at twelve (Intensity's RecordMaskSkip)
 */
function RecordMaskSkip(name) {
    rmsLine = "" + name;
    if (NoMask < 12) {
        if (MaskSkipNames == "") MaskSkipNames = rmsLine;
        else MaskSkipNames = MaskSkipNames + "\n" + rmsLine;
    }
    if (NoMask == 12) MaskSkipNames = MaskSkipNames + "\n...and more";
    NoMask++;
}

/* The whole selection's totals, as MitoPipeline measured them, into part 0 of
 * the parts MitoMeasureValues reads; parts 1 and 2, In and Outside, start
 * empty until MitoRegionMeasure measures them.
 */
function MitoPartStore() {
    MitoPartClear(0);
    PtEmpty[0] = 0;
    PtSel[0] = cellArea;
    PtMito[0] = mitoArea;
    PtLen[0] = totalLen;
    PtEnds[0] = totalEnds;
    PtJunc[0] = asJunc;
    PtBranch[0] = totalBranch;
    PtObj[0] = prevComponents;
    PtAR[0] = mitoMeanAR;
    PtFF[0] = mitoMeanFF;
    PtSol[0] = mitoMeanSolidity;
    PtWidth[0] = mitoWidthUm;
    PtBAR[0] = mitoBranchAR;
    PtTort[0] = mitoTortuosity;
    PtBLen[0] = mitoBranchLen;
    MitoPartClear(1);
    MitoPartClear(2);
}

//Part mpcP as a region with no pixels: area 0, no mitochondria, every mean NaN
function MitoPartClear(mpcP) {
    PtEmpty[mpcP] = 1;
    PtSel[mpcP] = 0;
    PtMito[mpcP] = 0;
    PtLen[mpcP] = 0;
    PtEnds[mpcP] = 0;
    PtJunc[mpcP] = 0;
    PtBranch[mpcP] = 0;
    PtObj[mpcP] = 0;
    PtAR[mpcP] = NaN;
    PtFF[mpcP] = NaN;
    PtSol[mpcP] = NaN;
    PtWidth[mpcP] = NaN;
    PtBAR[mpcP] = NaN;
    PtTort[mpcP] = NaN;
    PtBLen[mpcP] = NaN;
}

/* IN MASK AND OUTSIDE MASK (a mask applies when the
 * readouts are measured, never at detection). The mitochondria were found
 * over the whole selection as ever; here the finished mask rmMask and its
 * skeleton rmSkel (0 when nothing was found) are measured in two regions, the
 * selection inside the selection's saved mask ("Selection Mask") and the
 * selection outside it: rmCell, the outline filled, ANDed with the mask for
 * In, the mask subtracted from it for Outside, set algebra on 0/255 images as
 * the block's MaskRegions makes them. Each region stands for the selection in
 * every readout: Selection_Area_um2 is its area, and Mito_Area_per_Selection_Area
 * and the count per 100 um2 divide by it. A region with no pixels has area 0
 * and NA for the rest (MitoMeasureValues).
 *
 * WHAT A REGION'S EDGE DOES, and why (README, In mask and Outside mask):
 *   the mask's area is the mask clipped to the region, Mito_Area_um2 its
 *     pixels there (an object cut by the region's edge is cut)
 *   the objects are the whole selection's, each counted once in every region
 *     it has a pixel in, as Mito morphology 3D and both Puncta routines count
 *     them (MitoRegionObjects): a mitochondrion the edge crosses counts on
 *     each side, and never more than once on one side, however many pieces
 *     the edge leaves there. Their shape means are the whole objects', so a
 *     sliver the edge cuts off reads as no round fragment
 *   the skeleton's are the whole skeleton's, each part counted in the region
 *     it lies in (MitoSkeletonRegions): the edge is not part of the network,
 *     so it makes no free end, no junction and no lone dot, and splits no
 *     branch. A free end where the edge crosses a tubule would read a network
 *     that crosses the mask's edge as fragmented, by an amount set by the
 *     mask's outline and not by the mitochondria
 * So the area, the skeleton's length, the free ends, the junctions and the
 * branches of In and Outside add up to the whole selection's. The objects
 * need not: one the edge crosses counts on both sides.
 */
function MitoRegionMeasure(rmMask, rmSkel, rmCell) {
    selectImage("Selection Mask");
    run("Select None");
    rmSel = getImageID();
    imageCalculator("AND create", rmCell, rmSel);
    rmIn = getImageID();
    imageCalculator("Subtract create", rmCell, rmSel);
    rmOut = getImageID();
    rmRegion = newArray(0, rmIn, rmOut);
    for (rk = 1; rk <= 2; rk++) {
        selectImage(rmRegion[rk]);
        run("Select None");
        getRawStatistics(rkN, rkMean);
        rkPx = round(rkN * rkMean / 255);
        if (rkPx == 0) continue;
        PtEmpty[rk] = 0;
        PtSel[rk] = rkPx * pxArea;
        //The mitochondria's area in the region: the finished mask, clipped
        imageCalculator("AND create", rmMask, rmRegion[rk]);
        rkMito = getImageID();
        run("Select None");
        getRawStatistics(rkMn, rkMm);
        rkMitoPx = round(rkMn * rkMm / 255);
        PtMito[rk] = rkMitoPx * pxArea;
        closeById(rkMito);
    }
    //The whole selection's objects, each in every region it has a pixel in
    if (PtMito[1] + PtMito[2] > 0) MitoRegionObjects(rmMask, rmIn, rmOut);
    if (rmSkel != 0) MitoSkeletonRegions(rmSkel, rmMask, rmIn, rmOut);
    closeById(rmIn);
    closeById(rmOut);
}

/* The objects in each region, In (roIn) and Outside (roOut), 0/255 images:
 * Analyze Particles on the whole finished mask roMask, as MitoPipeline counts
 * the selection's objects, with each object's pixels labelled by its row
 * (Count Masks), and each object counted once in each region it has a pixel
 * in, its row's shape kept there for the region's means (MitoShapeMeansOf).
 * Into PtObj, PtAR, PtFF and PtSol of parts 1 and 2, left as MitoPartClear
 * set them (0 and NaN) for a region no object reaches.
 */
function MitoRegionObjects(roMask, roIn, roOut) {
    selectImage(roMask);
    run("Select None");
    setThreshold(255, 255);
    run("Analyze Particles...", "size=0-Infinity show=[Count Masks] clear display");
    roLab = getImageID();
    roLabTitle = getTitle();
    selectImage(roMask);
    resetThreshold();
    if (!startsWith(roLabTitle, "Count Masks of ")) exit("Mitochondrial morphology: Analyze Particles made no labels of the objects to place in the mask's regions, on " + CleanName + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
    roObjN = nResults;
    if (roObjN == 0) exit("Analyze Particles found no objects in a mask that holds pixels, on " + CleanName + ".\n \n"
        + "This ImageJ cannot count objects here. Run Mitochondrial morphology from the Fiji window.");
    //One character an object, "1" when it has a pixel in the region: In's, then Outside's
    roText = eval("script", "(function() { try {"
        + " var WM = Packages.ij.WindowManager;"
        + " var lab = WM.getImage(" + d2s(roLab, 0) + ").getProcessor();"
        + " var rin = WM.getImage(" + d2s(roIn, 0) + ").getProcessor(), rout = WM.getImage(" + d2s(roOut, 0) + ").getProcessor();"
        + " var n = " + d2s(roObjN, 0) + ", fin = [], fout = [];"
        + " for (var i = 0; i <= n; i++) { fin.push('0'); fout.push('0'); }"
        + " var all = lab.getPixelCount();"
        + " for (var p = 0; p < all; p++) {"
        + "   var v = Math.round(lab.getf(p));"
        + "   if (v < 1 || v > n) continue;"
        + "   if (rin.get(p) != 0) fin[v] = '1';"
        + "   else if (rout.get(p) != 0) fout[v] = '1';"
        + " }"
        + " return 'OK|' + fin.slice(1).join('') + '|' + fout.slice(1).join('');"
        + " } catch (x) { return 'ERROR|' + x; } })();");
    closeById(roLab);
    roParts = split(roText, "|");
    if (roParts.length < 2) exit("Mitochondrial morphology: placing the objects in the mask's regions failed, the script did not run.");
    if (roParts[0] != "OK") exit("Mitochondrial morphology: placing the objects in the mask's regions failed: " + roParts[1]);
    if (roParts.length < 3) exit("Mitochondrial morphology: placing the objects in the mask's regions failed: " + roText);
    for (rok = 1; rok <= 2; rok++) {
        roKeep = roParts[rok];
        roN = 0;
        for (roI = 0; roI < lengthOf(roKeep); roI++) {
            roCh = substring(roKeep, roI, roI + 1);
            if (roCh == "1") roN++;
        }
        if (roN == 0) continue;
        PtObj[rok] = roN;
        MitoShapeMeansOf(roKeep);
        PtAR[rok] = mitoMeanAR;
        PtFF[rok] = mitoMeanFF;
        PtSol[rok] = mitoMeanSolidity;
    }
    run("Clear Results");
}

/* The skeleton's readouts in each region, In (srIn) and Outside (srOut),
 * 0/255 images that hold every pixel of the skeleton srSkel between them, on
 * the whole skeleton and the whole mask srMask it was thinned from, as
 * MitoEndCount and MitoSkeletonTotals measure the whole selection, with each
 * part counted in the region it lies in:
 *   free ends     the skeleton's ends (a pixel with one 8-neighbour, by
 *                 MitoEndCount's Convolver) in the region, and two for each
 *                 lone dot in it: never an end the region's edge makes
 *   junctions     Analyze Skeleton's junctions (each a cluster of junction
 *                 pixels, a vertex tagged 70) in the region of the cluster's
 *                 first pixel, so one the edge crosses counts once
 *   branches      each branch counted in a region by its share there: its
 *                 points (its slab pixels and its two vertices' first points)
 *                 in the region over all of them. N_Branches is the sum of
 *                 the shares, Mito_Length_um each branch's length times its
 *                 share, plus 2r for each lone dot in the region; the mean
 *                 branch length (tip to tip), aspect ratio and tortuosity are
 *                 the whole selection's per-branch values, each branch
 *                 weighted by its share, a lone dot by 1 where it lies
 *   width         2r at each skeleton pixel in the region, averaged, r from
 *                 the whole mask's distance map, so the edge thins nothing
 * Into parts 1 and 2 (MitoPartStore's arrays). Each share is of the whole
 * skeleton, so In and Outside add up to the whole selection's free ends,
 * junctions, branches and length.
 */
function MitoSkeletonRegions(srSkel, srMask, srIn, srOut) {
    srOutText = eval("script", "(function() { try {"
        + " var WM = Packages.ij.WindowManager;"
        + " var imp = WM.getImage(" + d2s(srSkel, 0) + "), mimp = WM.getImage(" + d2s(srMask, 0) + ");"
        + " var rin = WM.getImage(" + d2s(srIn, 0) + ").getProcessor(), rout = WM.getImage(" + d2s(srOut, 0) + ").getProcessor();"
        + " var pw = imp.getCalibration().pixelWidth, sk = imp.getProcessor();"
        + " var w = sk.getWidth(), all = w * sk.getHeight();"
        + " var reg = function(x, y) { if (rin.get(x, y) != 0) return 1; if (rout.get(x, y) != 0) return 2; return 0; };"
        + " var S = [];"
        + " for (var k = 0; k < 3; k++) S.push({ e: 0, b: 0, l: 0, j: 0, ws: 0, wn: 0, as: 0, an: 0, ts: 0, tn: 0, bs: 0, bn: 0 });"
        + " var fp = sk.convertToFloatProcessor();"
        + " fp.multiply(1.0 / 255.0);"
        + " var kk = java.lang.reflect.Array.newInstance(java.lang.Float.TYPE, 9);"
        + " for (var i = 0; i < 9; i++) kk[i] = (i == 4) ? 0 : 1;"
        + " var cv = new Packages.ij.plugin.filter.Convolver();"
        + " cv.setNormalize(false);"
        + " if (!cv.convolve(fp, kk, 3, 3)) return 'ERROR|the convolution did not run';"
        + " var edm = new Packages.ij.plugin.filter.EDM().makeFloatEDM(mimp.getProcessor(), 0, false);"
        + " for (var p = 0; p < all; p++) {"
        + "   if (sk.get(p) == 0) continue;"
        + "   var r = reg(p % w, Math.floor(p / w));"
        + "   var v = fp.getf(p);"
        + "   if (v >= 0.5 && v <= 1.5) S[r].e++;"
        + "   S[r].ws = S[r].ws + edm.getf(p); S[r].wn++;"
        + " }"
        + " var as = new Packages.sc.fiji.analyzeSkeleton.AnalyzeSkeleton_();"
        + " as.setup('', imp);"
        + " as.run(0, false, false, null, true, false);"
        + " var tag = as.getResultImage(false).getProcessor(1);"
        + " var gs = as.getGraphs(), gn = (gs == null) ? 0 : gs.length;"
        + " for (var g = 0; g < gn; g++) {"
        + "   var vs = gs[g].getVertices(), es = gs[g].getEdges();"
        + "   for (var q = 0; q < vs.size(); q++) {"
        + "     var vp = vs.get(q).getPoints().get(0);"
        + "     if (tag.get(vp.x, vp.y) == 70) S[reg(vp.x, vp.y)].j++;"
        + "   }"
        + "   if (es.size() == 0) {"
        + "     if (vs.size() == 0) continue;"
        + "     var lp = vs.get(0).getPoints().get(0), ld = 2 * edm.getf(lp.x, lp.y) * pw;"
        + "     if (ld > 0) { var lr = reg(lp.x, lp.y); S[lr].e += 2; S[lr].l += ld; S[lr].bs += ld; S[lr].bn += 1; S[lr].as += 1; S[lr].an += 1; }"
        + "     continue;"
        + "   }"
        + "   for (var e = 0; e < es.size(); e++) {"
        + "     var ed = es.get(e), L = ed.getLength(), v1 = ed.getV1(), v2 = ed.getV2();"
        + "     var p1 = v1.getPoints().get(0), p2 = v2.getPoints().get(0), pts = ed.getSlabs();"
        + "     var f = [0, 0, 0], n = 2;"
        + "     f[reg(p1.x, p1.y)]++; f[reg(p2.x, p2.y)]++;"
        + "     for (var s = 0; s < pts.size(); s++) { f[reg(pts.get(s).x, pts.get(s).y)]++; n++; }"
        + "     for (var k = 1; k < 3; k++) { f[k] = f[k] / n; S[k].b += f[k]; S[k].l += f[k] * L; }"
        + "     if (!(L > 0)) continue;"
        + "     var tip = L;"
        + "     if (!v1.equals(v2)) {"
        + "       if (v1.getBranches().size() == 1) tip = tip + edm.getf(p1.x, p1.y) * pw;"
        + "       if (v2.getBranches().size() == 1) tip = tip + edm.getf(p2.x, p2.y) * pw;"
        + "     }"
        + "     var vals = [];"
        + "     for (var s = 0; s < pts.size(); s++) vals.push(2 * edm.getf(pts.get(s).x, pts.get(s).y) * pw);"
        + "     if (vals.length == 0) { vals.push(2 * edm.getf(p1.x, p1.y) * pw); vals.push(2 * edm.getf(p2.x, p2.y) * pw); }"
        + "     vals.sort(function(u, t) { return u - t; });"
        + "     var m = vals.length, med = (m % 2 == 1) ? vals[(m - 1) / 2] : (vals[m / 2 - 1] + vals[m / 2]) / 2;"
        + "     var d = as.calculateDistance(p1, p2);"
        + "     for (var k = 1; k < 3; k++) {"
        + "       if (f[k] == 0) continue;"
        + "       S[k].bs += f[k] * tip; S[k].bn += f[k];"
        + "       if (med > 0) { S[k].as += f[k] * ((tip >= med) ? tip / med : med / tip); S[k].an += f[k]; }"
        + "       if (d > 0) { S[k].ts += f[k] * L / d; S[k].tn += f[k]; }"
        + "     }"
        + "   }"
        + " }"
        + " var out = 'OK';"
        + " for (var k = 1; k < 3; k++) {"
        + "   var z = S[k];"
        + "   var wd = (z.wn > 0) ? 2 * z.ws / z.wn * pw : NaN, ar = (z.an > 0) ? z.as / z.an : NaN;"
        + "   var to = (z.tn > 0) ? z.ts / z.tn : NaN, bl = (z.bn > 0) ? z.bs / z.bn : NaN;"
        + "   out = out + '|' + z.e + '|' + String(z.b) + '|' + String(z.l) + '|' + z.j + '|' + String(wd) + '|' + String(ar) + '|' + String(to) + '|' + String(bl);"
        + " }"
        + " return out + '|' + String(S[0].e + S[0].wn + S[0].j);"
        + " } catch (x) { return 'ERROR|' + x; } })();");
    srParts = split(srOutText, "|");
    if (srParts.length < 2) exit("Mitochondrial morphology: measuring the skeleton in the mask's regions failed, the script did not run.");
    if (srParts[0] != "OK") exit("Mitochondrial morphology: measuring the skeleton in the mask's regions failed: " + srParts[1]);
    for (srk = 1; srk <= 2; srk++) {
        srAt = 1 + (srk - 1) * 8;
        PtEnds[srk] = parseInt(srParts[srAt]);
        PtBranch[srk] = parseFloat(srParts[srAt + 1]);
        PtLen[srk] = parseFloat(srParts[srAt + 2]);
        PtJunc[srk] = parseInt(srParts[srAt + 3]);
        PtWidth[srk] = parseFloat(srParts[srAt + 4]);
        PtBAR[srk] = parseFloat(srParts[srAt + 5]);
        PtTort[srk] = parseFloat(srParts[srAt + 6]);
        PtBLen[srk] = parseFloat(srParts[srAt + 7]);
    }
    /* Skeleton pixels in neither region, which the outline both are cut from
     * leaves none of: counted over the run, and a fault in the notes if any
     */
    srStray = parseInt(srParts[17]);
    if (srStray > 0) MitoRegionStray = MitoRegionStray + srStray;
}

/* PER OBJECT (a run writes population readouts unless
 * the operator asks for more). Readout mocI's column in the per-object file,
 * or "" for one that belongs to the selection alone: the area fraction and
 * the count per 100 um2, both over the selection's area, the count itself
 * and the selection's area. An object's own shape is no mean, so the three
 * shape means' columns lose "Mean_": Inverse_Circularity, Aspect_Ratio,
 * Solidity. The rest keep the results' names, each the object's own: its
 * area, skeleton length, free ends, junctions and branches, its free ends and
 * junctions per um, its width along its own skeleton, and the means over its
 * own branches (tip to tip length, aspect ratio, tortuosity).
 */
function MitoObjectColumn(mocI) {
    mocName = MeasCol[mocI];
    if (mocName == "Mito_Area_per_Selection_Area") return "";
    if (mocName == "Mito_Count_per_100_um2_Selection_Area") return "";
    if (mocName == "Mito_Count") return "";
    if (mocName == "Selection_Area_um2") return "";
    if (mocName == "Mean_Inverse_Circularity") return "Inverse_Circularity";
    if (mocName == "Mean_Aspect_Ratio") return "Aspect_Ratio";
    if (mocName == "Mean_Solidity") return "Solidity";
    return mocName;
}

/* The readouts the per-object file writes, by catalogue index: the object's
 * area first, always, since a row with no size says little, then each
 * readout ticked in any of its boxes that has an object's own value
 * (MitoObjectColumn), in the catalogue's order
 */
function MitoObjectIndexes() {
    moiArea = -1;
    for (moi = 0; moi < MeasCol.length; moi++) {
        moiName = MeasCol[moi];
        if (moiName == "Mito_Area_um2") moiArea = moi;
    }
    moiOut = newArray(1);
    moiOut[0] = moiArea;
    for (moi = 0; moi < MeasCol.length; moi++) {
        if (moi == moiArea) continue;
        moiCol = MitoObjectColumn(moi);
        if (moiCol == "") continue;
        moiAny = ReadoutPart(MeasOn[moi], 0) + ReadoutPart(MeasOn[moi], 1) + ReadoutPart(MeasOn[moi], 2);
        if (moiAny == 0) continue;
        moiOut = Array.concat(moiOut, moi);
    }
    return moiOut;
}

/* The per-object file's header: Label, Object_Number, Part when the run
 * measures in a mask, then the readouts (MitoObjectIndexes)
 */
function MitoObjectHeader() {
    mohOut = "Label,Object_Number";
    if (MeasureMask != "") mohOut = mohOut + ",Part";
    mohIdx = MitoObjectIndexes();
    for (moh = 0; moh < mohIdx.length; moh++) {
        mohCol = MitoObjectColumn(mohIdx[moh]);
        mohOut = mohOut + "," + mohCol;
    }
    return mohOut;
}

/* One row per mitochondrion of the selection just measured into the
 * per-object file (MitoObjectPath): woMask the finished mask, woSkel its
 * skeleton, woCell the outline filled. The objects are the whole selection's,
 * Analyze Particles' on the whole mask as MitoPipeline counts them, each
 * labelled by its row (Count Masks), so object n is the count's n-th. Each
 * object's readouts are its own, by the whole selection's rules over its own
 * pixels (MitoEndCount, MitoSkeletonTotals): its area, pixels x pixel area;
 * its shape, its row's; its skeleton's free ends, a lone dot's two, its
 * length, branches and junctions, every branch of a skeleton in the one object
 * the skeleton lies in (a skeleton never leaves the object it was thinned in);
 * its width, 2r along its skeleton; its branch means over its own branches.
 * So over its objects the area, length, free ends, junctions and branches add
 * up to the selection's. With a mask, Part says where the object's pixels
 * lie: In mask, Outside mask, or Both. Formatted as the results are
 * (MitoMeasureValues, part 3). A skeleton pixel in no object is counted in
 * MitoObjectStray.
 */
function MitoWriteObjects(woMask, woSkel, woCell) {
    woIn = 0;
    woOut = 0;
    if (MitoCellMask == 1) {
        selectImage("Selection Mask");
        run("Select None");
        woSel = getImageID();
        imageCalculator("AND create", woCell, woSel);
        woIn = getImageID();
        imageCalculator("Subtract create", woCell, woSel);
        woOut = getImageID();
    }
    selectImage(woMask);
    run("Select None");
    setThreshold(255, 255);
    run("Analyze Particles...", "size=0-Infinity show=[Count Masks] clear display");
    woLab = getImageID();
    woLabTitle = getTitle();
    selectImage(woMask);
    resetThreshold();
    if (!startsWith(woLabTitle, "Count Masks of ")) exit("Mitochondrial morphology: Analyze Particles made no labels of the objects for the per-object file, on " + CleanName + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
    woN = nResults;
    if (woN == 0) exit("Analyze Particles found no objects in a mask that holds pixels, on " + CleanName + ".\n \n"
        + "This ImageJ cannot count objects here. Run Mitochondrial morphology from the Fiji window.");
    woText = eval("script", "(function() { try {"
        + " var WM = Packages.ij.WindowManager;"
        + " var lab = WM.getImage(" + d2s(woLab, 0) + ").getProcessor();"
        + " var imp = WM.getImage(" + d2s(woSkel, 0) + "), mimp = WM.getImage(" + d2s(woMask, 0) + ");"
        + " var rin = (" + d2s(woIn, 0) + " == 0) ? null : WM.getImage(" + d2s(woIn, 0) + ").getProcessor();"
        + " var rout = (" + d2s(woOut, 0) + " == 0) ? null : WM.getImage(" + d2s(woOut, 0) + ").getProcessor();"
        + " var pw = imp.getCalibration().pixelWidth, sk = imp.getProcessor();"
        + " var w = sk.getWidth(), all = w * sk.getHeight(), n = " + d2s(woN, 0) + ";"
        + " var O = [];"
        + " for (var i = 0; i <= n; i++) O.push({ px: 0, e: 0, b: 0, l: 0, j: 0, ws: 0, wn: 0, as: 0, an: 0, ts: 0, tn: 0, bs: 0, bn: 0, pin: 0, pout: 0 });"
        + " var at = function(x, y) { var v = Math.round(lab.getf(x, y)); return (v >= 1 && v <= n) ? v : 0; };"
        + " var fp = sk.convertToFloatProcessor();"
        + " fp.multiply(1.0 / 255.0);"
        + " var kk = java.lang.reflect.Array.newInstance(java.lang.Float.TYPE, 9);"
        + " for (var i = 0; i < 9; i++) kk[i] = (i == 4) ? 0 : 1;"
        + " var cv = new Packages.ij.plugin.filter.Convolver();"
        + " cv.setNormalize(false);"
        + " if (!cv.convolve(fp, kk, 3, 3)) return 'ERROR|the convolution did not run';"
        + " var edm = new Packages.ij.plugin.filter.EDM().makeFloatEDM(mimp.getProcessor(), 0, false);"
        + " var stray = 0;"
        + " for (var p = 0; p < all; p++) {"
        + "   var o = Math.round(lab.getf(p));"
        + "   if (o >= 1 && o <= n) {"
        + "     O[o].px++;"
        + "     if (rin != null) { if (rin.get(p) != 0) O[o].pin = 1; else if (rout.get(p) != 0) O[o].pout = 1; }"
        + "   } else o = 0;"
        + "   if (sk.get(p) == 0) continue;"
        + "   if (o == 0) { stray++; continue; }"
        + "   var v = fp.getf(p);"
        + "   if (v >= 0.5 && v <= 1.5) O[o].e++;"
        + "   O[o].ws = O[o].ws + edm.getf(p); O[o].wn++;"
        + " }"
        + " var as = new Packages.sc.fiji.analyzeSkeleton.AnalyzeSkeleton_();"
        + " as.setup('', imp);"
        + " as.run(0, false, false, null, true, false);"
        + " var tag = as.getResultImage(false).getProcessor(1);"
        + " var gs = as.getGraphs(), gn = (gs == null) ? 0 : gs.length;"
        + " for (var g = 0; g < gn; g++) {"
        + "   var vs = gs[g].getVertices(), es = gs[g].getEdges();"
        + "   for (var q = 0; q < vs.size(); q++) {"
        + "     var vp = vs.get(q).getPoints().get(0), vo = at(vp.x, vp.y);"
        + "     if (vo > 0 && tag.get(vp.x, vp.y) == 70) O[vo].j++;"
        + "   }"
        + "   if (es.size() == 0) {"
        + "     if (vs.size() == 0) continue;"
        + "     var lp = vs.get(0).getPoints().get(0), lo = at(lp.x, lp.y), ld = 2 * edm.getf(lp.x, lp.y) * pw;"
        + "     if (lo > 0 && ld > 0) { O[lo].e += 2; O[lo].l += ld; O[lo].bs += ld; O[lo].bn += 1; O[lo].as += 1; O[lo].an += 1; }"
        + "     continue;"
        + "   }"
        + "   for (var e = 0; e < es.size(); e++) {"
        + "     var ed = es.get(e), L = ed.getLength(), v1 = ed.getV1(), v2 = ed.getV2();"
        + "     var p1 = v1.getPoints().get(0), p2 = v2.getPoints().get(0), eo = at(p1.x, p1.y);"
        + "     if (eo == 0) eo = at(p2.x, p2.y);"
        + "     if (eo == 0) continue;"
        + "     O[eo].b++;"
        + "     if (L == L) O[eo].l += L;"
        + "     if (!(L > 0)) continue;"
        + "     var tip = L;"
        + "     if (!v1.equals(v2)) {"
        + "       if (v1.getBranches().size() == 1) tip = tip + edm.getf(p1.x, p1.y) * pw;"
        + "       if (v2.getBranches().size() == 1) tip = tip + edm.getf(p2.x, p2.y) * pw;"
        + "     }"
        + "     O[eo].bs += tip; O[eo].bn++;"
        + "     var pts = ed.getSlabs(), vals = [];"
        + "     for (var s = 0; s < pts.size(); s++) vals.push(2 * edm.getf(pts.get(s).x, pts.get(s).y) * pw);"
        + "     if (vals.length == 0) { vals.push(2 * edm.getf(p1.x, p1.y) * pw); vals.push(2 * edm.getf(p2.x, p2.y) * pw); }"
        + "     vals.sort(function(u, t) { return u - t; });"
        + "     var m = vals.length, med = (m % 2 == 1) ? vals[(m - 1) / 2] : (vals[m / 2 - 1] + vals[m / 2]) / 2;"
        + "     if (med > 0) { O[eo].as += (tip >= med) ? tip / med : med / tip; O[eo].an++; }"
        + "     var d = as.calculateDistance(p1, p2);"
        + "     if (d > 0) { O[eo].ts += L / d; O[eo].tn++; }"
        + "   }"
        + " }"
        + " var rows = [];"
        + " for (var k = 1; k <= n; k++) {"
        + "   var z = O[k];"
        + "   var wd = (z.wn > 0) ? 2 * z.ws / z.wn * pw : NaN, ar = (z.an > 0) ? z.as / z.an : NaN;"
        + "   var to = (z.tn > 0) ? z.ts / z.tn : NaN, bl = (z.bn > 0) ? z.bs / z.bn : NaN;"
        + "   var pa = 'Neither';"
        + "   if (z.pin == 1 && z.pout == 1) pa = 'Both'; else if (z.pin == 1) pa = 'In mask'; else if (z.pout == 1) pa = 'Outside mask';"
        + "   rows.push(z.px + ',' + z.e + ',' + z.b + ',' + String(z.l) + ',' + z.j + ',' + String(wd) + ',' + String(ar) + ',' + String(to) + ',' + String(bl) + ',' + pa);"
        + " }"
        + " return 'OK|' + stray + '|' + rows.join(';');"
        + " } catch (x) { return 'ERROR|' + x; } })();");
    closeById(woLab);
    closeById(woIn);
    closeById(woOut);
    woParts = split(woText, "|");
    if (woParts.length < 2) exit("Mitochondrial morphology: measuring each mitochondrion failed, the script did not run.");
    if (woParts[0] != "OK") exit("Mitochondrial morphology: measuring each mitochondrion failed: " + woParts[1]);
    if (woParts.length < 3) exit("Mitochondrial morphology: measuring each mitochondrion failed: " + woText);
    woStray = parseInt(woParts[1]);
    if (woStray > 0) MitoObjectStray = MitoObjectStray + woStray;
    woRows = split(woParts[2], ";");
    if (woRows.length != woN) exit("Mitochondrial morphology: " + RecordCount(woRows.length, "object", "objects") + " measured of " + d2s(woN, 0) + ", on " + CleanName + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
    woLabel = MakeLabel(MITO_CHANNEL, 1, CleanName);
    woSafe = CsvText(woLabel);
    woIdx = MitoObjectIndexes();
    for (wo = 0; wo < woN; wo++) {
        woF = split(woRows[wo], ",");
        MitoPartClear(3);
        PtEmpty[3] = 0;
        PtSel[3] = cellArea;
        PtMito[3] = parseInt(woF[0]) * pxArea;
        PtObj[3] = 1;
        PtAR[3] = getResult("AR", wo);
        PtSol[3] = getResult("Solidity", wo);
        woA = getResult("Area", wo);
        woP = getResult("Perim.", wo);
        if (woA > 0) PtFF[3] = woP * woP / (4 * PI * woA);
        PtEnds[3] = parseInt(woF[1]);
        PtBranch[3] = parseInt(woF[2]);
        PtLen[3] = parseFloat(woF[3]);
        PtJunc[3] = parseInt(woF[4]);
        PtWidth[3] = parseFloat(woF[5]);
        PtBAR[3] = parseFloat(woF[6]);
        PtTort[3] = parseFloat(woF[7]);
        PtBLen[3] = parseFloat(woF[8]);
        woVals = MitoMeasureValues(3);
        woLine = woSafe + "," + d2s(wo + 1, 0);
        if (MeasureMask != "") woLine = woLine + "," + woF[9];
        for (woi = 0; woi < woIdx.length; woi++) {
            woV = woVals[woIdx[woi]];
            woLine = woLine + "," + woV;
        }
        ExtraFileRow(MitoObjectPath, woLine);
        MitoObjectRows++;
    }
    run("Clear Results");
}

/* Why a repeat cannot measure channel mrwCh, analysis 1's, on these
 * selections, in words for the run's stop; "" when they carry it (ChannelUsed,
 * from SurveyChannels).
 */
function MitoRepeatChannelWhy(mrwCh) {
    mrwHave = 0;
    if (mrwCh >= 1) {
        if (mrwCh <= ChannelsDetected) {
            if (ChannelUsed[mrwCh - 1] == 1) mrwHave = 1;
        }
    }
    if (mrwHave == 1) return "";
    mrwHas = ChannelSignatureText(ChannelSignature);
    mrwOut = "Repeat analysis: the first analysis found the mitochondria on Channel " + d2s(mrwCh, 0) + ",\n"
        + "and these selections do not have it. They have " + mrwHas + ".\n \n"
        + "A repeat measures the same channels as the first analysis.";
    return mrwOut;
}

/* ResolvePixelSize on the cell open now, and whether its value was typed
 * (MitoPixelTyped, which MitoRepeatSettings keeps). A cell stating microns
 * gives its own, in a repeat too: a typed size only stood in for a scale
 * analysis 1's selections lacked. One stating none takes, in a repeat, the
 * size analysis 1 typed (MitoRepeatApply set PixelSizeUm), and with none
 * stored stops the run: a repeat shows no dialog. On applied settings its
 * dialog opens on the size analysis 1 typed (MitoPixelDialog). The unit test
 * is ResolvePixelSize's.
 */
function MitoPixelSize() {
    getPixelSize(mpzUnit, mpzW, mpzH);
    mpzOwn = IsMicronUnit(mpzUnit);
    if (mpzOwn) {
        if (MitoRepeat == 1) PixelSizeUm = 0;
        ResolvePixelSize();
        return;
    }
    MitoPixelTyped = 1;
    if (MitoRepeat == 1) {
        if (!(PixelSizeUm > 0)) exit("Repeat analysis: these selections have no pixel size in microns.\n"
            + "The first analysis's had their own, so there is no typed size to use.");
    }
    if (MitoAppliedPixel > 0) {
        if (!(PixelSizeUm > 0)) MitoPixelDialog(MitoAppliedPixel);
    }
    ResolvePixelSize();
}

/* ResolvePixelSize's dialog (AskPixelSize), opened on mpdSize, the size
 * analysis 1 typed, in place of 0.1. OK keeps it to every digit: a number
 * field left as shown answers the value it was given.
 */
function MitoPixelDialog(mpdSize) {
    PixelSizeUm = AskPixelSize(mpdSize, "");
}

/* The log opens when there is something to say, and clears itself once.
 *
 * print() creates the Log window when none exists, so any print at startup -
 * including print("\\Clear") - raises an empty window over whatever the operator
 * had on screen, before this macro has asked them anything. Every line the macro
 * writes goes through here instead: the first one clears, so a previous run's
 * lines cannot be read as this run's, and the rest append beneath it.
 *
 * where the clear happens matters as much as whether it does. The measurement
 * loop writes a line per skipped cell as it goes, and the reconciliation at the
 * end reports how many were skipped without naming them. Those lines are the
 * only record of which cells, so they have to survive to the end of the run -
 * which they do only if the clear comes before the first of them rather than
 * after the last.
 */
function LogLine(text) {
    /* Deferred while a progress readout owns the window. ReportProgressStep
     * clears the Log on every advance, so anything printed during the
     * measurement loop would live at most one 5% step of the run. Buffered here
     * and flushed by FlushLogBuffer once the loop is over - which is also the
     * order the operator reads them in: skips first, then the reconciliation.
     */
    if (LogDeferred) {
        LogBuffer = LogBuffer + text + "\n";
        return;
    }
    if (!LogStarted) {
        print("\\Clear");
        LogStarted = true;
    }
    print(text);
}

/* A skipped cell is a defect signal, not a routine outcome.
 *
 * Everything in Individual Selections/ was written by segmentation and
 * should measure; anything an operator rejected was moved out of that folder, so
 * it is not seen here at all. A cell can only fail these guards if its input is
 * not what the pipeline produced - a file added or re-saved by hand, so its
 * outline overlay is gone - or if its histogram is degenerate, which in practice
 * means a blank crop or the wrong channel chosen at setup.
 *
 * So this is reported loudly and in full, in the completion dialog, rather than
 * filed to a CSV that nobody would think to open. It is also why the names are
 * kept rather than just a count: with one or two of them the name IS the
 * diagnosis, and a systematic failure shows up as every cell in the list.
 */
function SkipCell(reason) {
    SkipCount = SkipCount + 1;
    if (SkipNames != "") SkipNames = SkipNames + "\n";
    SkipNames = SkipNames + "   " + CleanName + " - " + reason;
}

/* Prints what LogLine held back, one line at a time so each is a Log line
 * rather than one paragraph. Deliberately does not clear: it is appended under
 * the finished progress line, which is the context for it.
 */
function FlushLogBuffer() {
    if (LogBuffer == "") return;
    flbLines = split(LogBuffer, "\n");
    for (flb = 0; flb < flbLines.length; flb++) {
        if (flbLines[flb] != "") print(flbLines[flb]);
    }
    LogBuffer = "";
    LogStarted = true;
}

function closeById(id) {
    if (id == 0) return;
    if (!isOpen(id)) return;
    selectImage(id);
    close();
}

function safeResult(colName, row) {
    v = getResult(colName, row);
    if (isNaN(v)) return 0;
    return v;
}

/* The skeleton's free ends: its pixels with exactly one of their 8 neighbours
 * on the skeleton, counted on esSkel, a 0/255 skeleton. The 3 x 3 neighbour
 * sum is ImageJ's own Convolver, called as the Convolve command calls it (the
 * kernel 1 1 1 / 1 0 1 / 1 1 1 unnormalized, on the skeleton as 0 and 1, the
 * image's edge pixels repeated past its edge), then a skeleton pixel whose sum
 * is 0.5 to 1.5 is an end, as setThreshold and Convert to Mask read it. The
 * class, not the command: headless the command ignores the kernel typed and
 * runs its default, silently (rulebook, Convolve). Leaves esSkel untouched.
 */
function MitoEndCount(esSkel) {
    selectImage(esSkel);
    esOut = eval("script", "(function() { try {"
        + " var imp = Packages.ij.WindowManager.getImage(" + d2s(getImageID(), 0) + ");"
        + " var sk = imp.getProcessor();"
        + " var fp = sk.convertToFloatProcessor();"
        + " fp.multiply(1.0 / 255.0);"
        + " var k = java.lang.reflect.Array.newInstance(java.lang.Float.TYPE, 9);"
        + " for (var i = 0; i < 9; i++) k[i] = (i == 4) ? 0 : 1;"
        + " var c = new Packages.ij.plugin.filter.Convolver();"
        + " c.setNormalize(false);"
        + " if (!c.convolve(fp, k, 3, 3)) return 'ERROR|the convolution did not run';"
        + " var n = 0, all = sk.getWidth() * sk.getHeight();"
        + " for (var p = 0; p < all; p++) {"
        + "   if (sk.get(p) == 0) continue;"
        + "   var v = fp.getf(p);"
        + "   if (v >= 0.5 && v <= 1.5) n++;"
        + " }"
        + " return 'OK|' + n;"
        + " } catch (e) { return 'ERROR|' + e; } })();");
    esParts = split(esOut, "|");
    if (esParts.length < 2) exit("Mitochondrial morphology: counting the skeleton's ends failed, the script did not run.");
    if (esParts[0] != "OK") exit("Mitochondrial morphology: counting the skeleton's ends failed: " + esParts[1]);
    esN = parseInt(esParts[1]);
    selectImage(esSkel);
    return esN;
}

/* Analyze Skeleton (2D/3D) on asSkel, a 0/255 skeleton, through its class with
 * its silent flag on, no pruning: the numbers the command writes to its
 * Results table, one row per skeleton (# Branches, Average Branch Length, #
 * Junctions), are the SkeletonResult the class returns (read from the
 * AnalyzeSkeleton_ 3.4.2 class files: showResults and assembleResults copy the
 * same arrays), summed here as the rows were: totalBranch the branches,
 * totalLen each skeleton's branches times its average length, asJunc the
 * junctions, a length that is not a number counted 0 as safeResult counted it.
 * The command fills no Results table headless or under the -batch launcher,
 * and says nothing (rulebook), so a run there wrote a length of 0 and no
 * junctions; the class gives the GUI's numbers everywhere and opens no window
 * (Mito morphology 3D's Mt3Skel).
 *
 * NELLIE'S BRANCH READOUTS, from the same run (Lefebvre et
 * al. 2025, Fig. 3 and hierarchical.py), on asMask, the 0/255 mask asSkel was
 * thinned from. The distance r is ImageJ's Euclidean distance map (EDM's float
 * map, as Distance Map's 32-bit output), to the nearest pixel outside, so a
 * line one pixel wide reads two:
 *   mitoWidthUm     2r at each skeleton pixel, averaged over the skeleton, in
 *                   um: Nellie's thickness, and Mito morphology 3D's width in
 *                   the plane
 *   mitoBranchLen   per branch, tip to tip: Analyze Skeleton's length
 *                   (Edge.getLength, calibrated) plus r at each free end, since
 *                   thinning stops the skeleton about r short of the
 *                   mitochondrion's tip; a junction end stops at the junction.
 *                   A skeleton of one point, a tree with no branch, is one
 *                   branch 2r long. Averaged over the branches and those points
 *   mitoBranchAR    per branch, that length over its width (the median of 2r
 *                   along its own pixels, its two vertices' first points where
 *                   it has none), the larger over the smaller as Nellie swaps
 *                   them, averaged over the branches; a lone point reads 1
 *   mitoTortuosity  per branch, Analyze Skeleton's length over the straight
 *                   distance between its two vertices (Analyze Skeleton's
 *                   Euclidean distance), averaged over the branches; a closed
 *                   loop has no distance and a lone point no branch, and both
 *                   are left out
 * NaN where nothing counts.
 *
 * A LONE DOT, a mitochondrion thinned to one skeleton pixel (a tree with no
 * branch; on the 124 Hyper7 cells every such tree was one pixel, 1082 of
 * them), is a whole fragment: it adds 2 to totalEnds, its two free ends, and
 * 2r to totalLen, its length tip to tip as mitoBranchLen counts it. So N_Ends,
 * Mito_Length_um and both per-length readouts see it, and Ends_per_Mito_Length
 * stays N_Ends over Mito_Length_um. Left out, a lone dot adds
 * no end and no length: a median of 6 a cell (8% of the objects, up to 18%),
 * the most in the most fragmented cells, so free ends per um is squeezed at
 * its punctate end, and a cell of nothing but lone dots reads NA.
 * ⚠ MitoEndCount ASSIGNS totalEnds, so it runs before this, never after
 * (MitoPipeline). MitoEndCount itself still counts a pixel with one
 * neighbour, as the Convolve command does.
 *
 * WHY THE TIPS. Without them the branch length is Analyze Skeleton's alone
 * and lone points are left
 * out. A dot's skeleton is a point or a stub far shorter than the dot is wide,
 * so 45% of an obviously punctate cell's branches were shorter than their
 * width, and the swap turned each into a rod: its mean branch aspect ratio read
 * 3.05 against 3.44 and 3.75 in two networked cells, 20th of 124 cells. Nellie
 * itself adds the radius at every tip and makes a lone point 2r long
 * (hierarchical.py at d638a7c), so a dot reads about as long as it is wide.
 * Measured tip to tip the punctate cell reads 2.34 against 3.42 and 3.95, 3rd
 * of 124, and its mean branch length 1.05 um against 1.65 and 1.77 (0.71
 * against 1.35 and 1.52 before). Every other column is unchanged. Nellie also
 * adds r at the ends it cuts at a junction, because it deletes the junction's
 * pixels first; Analyze Skeleton's branch already runs
 * to the junction, so here a junction end gets nothing. ⚠ DO NOT ADD THE TIP
 * RADII TO THE TORTUOSITY'S LENGTH, as Nellie does: over a short tip-to-tip
 * distance they make a dot read as the most winding thing in the cell (2.82
 * against 2.25 and 2.04).
 */
function MitoSkeletonTotals(asSkel, asMask) {
    selectImage(asMask);
    asMaskId = getImageID();
    selectImage(asSkel);
    asOut = eval("script", "(function() { try {"
        + " var imp = Packages.ij.WindowManager.getImage(" + d2s(getImageID(), 0) + ");"
        + " var mimp = Packages.ij.WindowManager.getImage(" + d2s(asMaskId, 0) + ");"
        + " var pw = imp.getCalibration().pixelWidth;"
        + " var as = new Packages.sc.fiji.analyzeSkeleton.AnalyzeSkeleton_();"
        + " as.setup('', imp);"
        + " var r = as.run(0, false, false, null, true, false);"
        + " var nb = r.getBranches(), av = r.getAverageBranchLength(), ju = r.getJunctions();"
        + " var len = 0.0, br = 0, jn = 0;"
        + " var t = (nb == null) ? 0 : nb.length;"
        + " for (var i = 0; i < t; i++) {"
        + "   var a = av[i];"
        + "   if (a != a) a = 0;"
        + "   len = len + nb[i] * a;"
        + "   br = br + nb[i];"
        + "   jn = jn + ju[i];"
        + " }"
        + " var edm = new Packages.ij.plugin.filter.EDM().makeFloatEDM(mimp.getProcessor(), 0, false);"
        + " var sk = imp.getProcessor(), all = sk.getWidth() * sk.getHeight();"
        + " var ws = 0.0, wn = 0;"
        + " for (var p = 0; p < all; p++) { if (sk.get(p) == 0) continue; ws = ws + edm.getf(p); wn++; }"
        + " var width = (wn > 0) ? 2 * ws / wn * pw : NaN;"
        + " var gs = as.getGraphs(), arS = 0.0, arN = 0, toS = 0.0, toN = 0, blS = 0.0, blN = 0, ldN = 0, ldS = 0.0;"
        + " var gn = (gs == null) ? 0 : gs.length;"
        + " for (var g = 0; g < gn; g++) {"
        + "   var es = gs[g].getEdges();"
        + "   if (es.size() == 0) {"
        + "     var vs = gs[g].getVertices();"
        + "     if (vs.size() == 0) continue;"
        + "     var lp = vs.get(0).getPoints().get(0), ld = 2 * edm.getf(lp.x, lp.y) * pw;"
        + "     if (ld > 0) { blS = blS + ld; blN++; arS = arS + 1; arN++; ldN++; ldS = ldS + ld; }"
        + "     continue;"
        + "   }"
        + "   for (var e = 0; e < es.size(); e++) {"
        + "     var ed = es.get(e), L = ed.getLength();"
        + "     if (!(L > 0)) continue;"
        + "     var v1 = ed.getV1(), v2 = ed.getV2();"
        + "     var p1 = v1.getPoints().get(0), p2 = v2.getPoints().get(0);"
        + "     var tip = L;"
        + "     if (!v1.equals(v2)) {"
        + "       if (v1.getBranches().size() == 1) tip = tip + edm.getf(p1.x, p1.y) * pw;"
        + "       if (v2.getBranches().size() == 1) tip = tip + edm.getf(p2.x, p2.y) * pw;"
        + "     }"
        + "     blS = blS + tip; blN++;"
        + "     var pts = ed.getSlabs(), vals = [];"
        + "     for (var q = 0; q < pts.size(); q++) vals.push(2 * edm.getf(pts.get(q).x, pts.get(q).y) * pw);"
        + "     if (vals.length == 0) { vals.push(2 * edm.getf(p1.x, p1.y) * pw); vals.push(2 * edm.getf(p2.x, p2.y) * pw); }"
        + "     vals.sort(function(u, v) { return u - v; });"
        + "     var m = vals.length, med = (m % 2 == 1) ? vals[(m - 1) / 2] : (vals[m / 2 - 1] + vals[m / 2]) / 2;"
        + "     if (med > 0) { arS = arS + ((tip >= med) ? tip / med : med / tip); arN++; }"
        + "     var d = as.calculateDistance(p1, p2);"
        + "     if (d > 0) { toS = toS + L / d; toN++; }"
        + "   }"
        + " }"
        + " var ar = (arN > 0) ? arS / arN : NaN, to = (toN > 0) ? toS / toN : NaN, bl = (blN > 0) ? blS / blN : NaN;"
        + " return 'OK|' + br + '|' + String(len) + '|' + jn + '|' + String(width) + '|' + String(ar) + '|' + String(to) + '|' + String(bl)"
        + "   + '|' + ldN + '|' + String(ldS);"
        + " } catch (e) { return 'ERROR|' + e; } })();");
    asParts = split(asOut, "|");
    if (asParts.length < 2) exit("Analyze Skeleton failed: the script did not run.");
    if (asParts[0] != "OK") exit("Analyze Skeleton failed: " + asParts[1]);
    totalBranch = totalBranch + parseInt(asParts[1]);
    totalLen = totalLen + parseFloat(asParts[2]);
    asJunc = asJunc + parseInt(asParts[3]);
    mitoWidthUm = parseFloat(asParts[4]);
    mitoBranchAR = parseFloat(asParts[5]);
    mitoTortuosity = parseFloat(asParts[6]);
    mitoBranchLen = parseFloat(asParts[7]);
    //Each lone dot a whole fragment: two free ends, and its 2r of length
    totalEnds = totalEnds + 2 * parseInt(asParts[8]);
    totalLen = totalLen + parseFloat(asParts[9]);
    selectImage(asSkel);
}

/* The object shape means, from the Results table Analyze Particles has just
 * filled on the mask, one row per object:
 *   mitoMeanAR        the fitted ellipse's major over minor axis ("AR"),
 *                     averaged: Mean_Aspect_Ratio
 *   mitoMeanFF        perimeter^2 / (4 pi area) from Perim. and Area rather
 *                     than 1 / Circ., which ImageJ caps at 1, over the objects
 *                     with an area: Mean_Inverse_Circularity
 *   mitoMeanSolidity  the area over its convex hull's ("Solidity"), averaged:
 *                     Mean_Solidity, Nellie's organelle solidity
 * Set Measurements carries perimeter, fit and shape for them (the head of the
 * macro). NaN with no rows.
 */
function MitoShapeMeans() {
    MitoShapeMeansOf("");
}

/* The same means over the rows whose character in smKeep is "1" (one
 * character a row), or over every row when smKeep is "": a region's objects
 * among the whole selection's (MitoRegionObjects). NaN with none kept.
 */
function MitoShapeMeansOf(smKeep) {
    smN = 0;
    smArSum = 0;
    smFfSum = 0;
    smFfN = 0;
    smSoSum = 0;
    for (smR = 0; smR < nResults; smR++) {
        if (smKeep != "") {
            smCh = substring(smKeep, smR, smR + 1);
            if (smCh != "1") continue;
        }
        smN++;
        smArSum = smArSum + getResult("AR", smR);
        smSoSum = smSoSum + getResult("Solidity", smR);
        smA = getResult("Area", smR);
        smP = getResult("Perim.", smR);
        if (smA > 0) {
            smFfSum = smFfSum + smP * smP / (4 * PI * smA);
            smFfN = smFfN + 1;
        }
    }
    mitoMeanAR = NaN;
    mitoMeanFF = NaN;
    mitoMeanSolidity = NaN;
    if (smN > 0) {
        mitoMeanAR = smArSum / smN;
        mitoMeanSolidity = smSoSum / smN;
    }
    if (smFfN > 0) mitoMeanFF = smFfSum / smFfN;
}


// ============================================================================
//  The sheet
// ============================================================================

/* ONE SHEET, as the 2D routine's (no preview, nothing of Nellie's to choose),
 * with what a time series adds, top to bottom: the Output row (Population, or
 * Time traces as well: a row per frame), the mitochondrial channel, a choice
 * of one, whose press shows that channel on the frame beside the sheet; each
 * readout's three boxes, Mitochondrial morphology's catalogue and then the
 * motility, whose mask boxes are dead (NellieTDeadParts); Timing,
 * Timecourse's clock and frame interval (TcSheetButtonsRow, TcSheetNumberRow,
 * the interval opening on what the first series acquired as one file records,
 * MitoTPrime); and Over time, the block's eight summaries (OverTimeRows).
 * Measure, or Save masks only, which saves each series' mask and measures
 * nothing. No readout, no summary or an interval that is not a number above 0
 * shows the sheet again with its red line; a harness's answer refused stops
 * the run. Closing it ends the routine (SheetAsk). A harness answers through
 * NellieTSetupScripted (output=..., channel=<k>, r0=1,0,0, ..., clock=0,
 * interval=..., overtime=..., button=Measure).
 */
function NellieTSetupDialog() {
    sdOn = newArray(ChannelsDetected);
    sdAny = 0;
    for (sd = 0; sd < ChannelsDetected; sd++) {
        if (ChannelUsed[sd] == 1) sdAny = 1;
    }
    if (sdAny == 0) {
        close("*");
        exit("No channels were found in the series.");
    }
    //Applied settings: analysis 1's channel, where these series carry it
    if (MitoAppliedChannel > 0) sdOn[MitoAppliedChannel - 1] = 1;
    sdRef = 0;
    if (isOpen("Original Image")) {
        selectImage("Original Image");
        sdRef = getImageID();
    }
    sdAllLabel = Array.concat(MeasLabel, MotLabel);
    sdAllHead = Array.concat(MeasHead, MotHead);
    sdAllText = Array.concat(MeasText, MotText);
    sdTicks = Array.concat(MeasOn, MotOn);
    sdKind = MitoOutput;
    sdOver = OverTimeTick;
    sdClockModes = newArray(CLOCK_SECONDS, CLOCK_FRAMES);
    sdIxClock = 0;
    if (ClockMode != "") sdIxClock = TcSheetIndexOf(sdClockModes, ClockMode);
    sdStart = MetaFrameIntervalS;
    sdPlaces = 4;
    //A recorded interval under 0.01 s shows every decimal it needs: 0.00125 at four reads 0.0013, 4% off
    if (sdStart < 0.01) sdPlaces = ShownPlaces(sdStart, 4);
    if (FrameIntervalS > 0) {
        sdStart = FrameIntervalS;
        sdPlaces = ShownPlaces(sdStart, 4);
    }
    if (sdStart <= 0) sdStart = 1;
    sdTxInterval = d2s(sdStart, sdPlaces);
    sdIntervalLine = "Your files have no frame interval, so this starts at 1";
    if (MetaFrameIntervalS > 0) {
        //At four decimals an interval of 0.00125 s would read 0.0013
        fsPlaces = 4;
        if (MetaFrameIntervalS < 0.01) fsPlaces = ShownPlaces(MetaFrameIntervalS, 4);
        sdIntervalLine = "Your files state " + d2s(MetaFrameIntervalS, fsPlaces) + " s between frames. Change it if that is wrong";
    }
    sdSlopeWords = "Slope is per minute, or per frame in Frame numbers only";
    //THE MASKS ROW FIRST (D8), as last chosen or as applied
    sdFixed = FixedMask;
    if (AppliedFixed >= 0) sdFixed = AppliedFixed;
    sdRefuse = "";
    sdPress = "";
    sdOnlyMasks = 0;
    sdDone = 0;
    while (sdDone == 0) {
        sdMasks = FixedMaskRow(sdFixed, FixedAlert);
        sdOutRow = OutputRow(1, 1, 0, sdKind);
        sdChan = ChannelSheetRow("channel", "Mitochondrial channel",
            "Nellie finds the mitochondria on this channel, on every frame. Pressing one shows it on the frame",
            0, sdOn, sdRef, "");
        sdReads = ReadoutRows(sdAllLabel, sdAllHead, sdAllText, sdTicks);
        sdReads = NellieTDeadParts(sdReads);
        sdRows = sdMasks + ", " + sdOutRow + ", " + sdChan + ", " + sdReads;
        //Timecourse's clock: what a slope is per, the interval the seconds come from, and Nellie's tracking's clock
        sdRows = sdRows + ", { key: 'timing', kind: 'section', head: 'Timing' }";
        sdRow = TcSheetButtonsRow("clock", "Report times and rates in", sdClockModes, sdIxClock,
            "Each slope is per minute, using each frame's time from the interval below. Nellie tracks at this interval and its speeds are per second",
            "Each slope is per frame, and its column name says so. Nellie tracks as if frames were 1 s apart, and its speeds are per frame", "");
        sdRows = sdRows + ", " + sdRow;
        sdRow = TcSheetNumberRow("interval", "Time between frames", sdTxInterval, "s", sdIntervalLine);
        sdRows = sdRows + ", " + sdRow;
        sdRow = OverTimeRows(sdOver, sdIxClock);
        sdRow = replace(sdRow, "Slope is per minute", sdSlopeWords);
        sdRow = replace(sdRow, "Slope is per frame", sdSlopeWords);
        sdRows = sdRows + ", " + sdRow;
        sdFile = MeasureResultsName();
        sdNoteText = "Nellie 1.0.4 finds the mitochondria on every frame with its default settings, inside the same outline, and Mitochondrial morphology measures each frame. Each summary ticked under Over time becomes a column in " + sdFile;
        sdNoteText = sdNoteText + "\nNellie's threshold is set on each frame. It does not drop evenly with the signal, so on a fading series a readout can change from brightness alone. Each row shows how much its series faded";
        sdNoteText = sdNoteText + "\nThe motility readouts are Nellie's own tracking. A drifting stage adds its motion to them, so a series that was not drift corrected is marked on its row";
        if (MeasureMask != "") sdNoteText = sdNoteText + "\nIn mask and Outside mask measure inside and outside " + MeasureMask + " on each frame. The motility is measured over the whole outline only";
        sdObjFile = MeasureExtraName("objects");
        sdTrFile = MeasureExtraName("traces");
        sdNoteText = sdNoteText + "\nPer object also writes each mitochondrion's own area and readouts on every frame to " + sdObjFile
            + ", numbered separately on each frame. The motility has no per-object value. Time traces writes every frame's readouts to " + sdTrFile;
        if (MergedSelections > 0) {
            sdNoteText = sdNoteText + "\nSeries merged from separate files have no frame interval, so they are skipped (" + d2s(MergedSeriesCount, 0) + " of these " + d2s(MergedSeriesCount + NativeSeriesCount, 0)
                + "). Timecourse measures them";
        }
        sdNoteText = sdNoteText + "\nSave masks only saves the mitochondria found on every frame as " + MITO_MASK + " and measures nothing";
        sdNoteText = sdNoteText + "\nOne mask for every frame has Nellie find the mitochondria once on each series' mean over time and saves them as " + MITO_MASK + "_Fixed with every frame. It measures nothing, so the readouts, timing and summaries below are not used";
        sdNote = EndOfRunQuote(sdNoteText);
        sdSpec = "{ title: 'Mitochondrial morphology T (Nellie)', note: " + sdNote
            + ", banner: " + EndOfRunQuote(MitoAppliedText)
            + ", refuse: " + EndOfRunQuote(sdRefuse)
            + ", rows: [" + sdRows + "], buttons: [ { label: 'Measure', check: true }, { label: "
            + EndOfRunQuote(MITO_MASKS_ONLY) + ", check: false } ]";
        sdPlace = SheetPlace();
        sdPlace = sdPlace + MitoRoomSpec("mito.setup", 0);
        sdSpec = sdSpec + sdPlace + " }";
        sdOut = SheetAsk("OptionsSheet.show(" + sdSpec + ")", NellieTSetupScripted);
        sdLines = split(sdOut, "\n");
        sdFixed = FixedMaskChoice(sdLines);
        FixedMask = sdFixed;
        sdKind = OutputChoice(sdLines, 1, 1, 0);
        sdPick = ChannelRowPick(sdLines, "channel");
        if (sdPick < 1) {
            close("*");
            exit("The window returned no mitochondrial channel:\n \n" + sdOut);
        }
        MITO_CHANNEL = sdPick;
        sdTicks = ReadoutTicks(sdLines, sdAllLabel.length);
        sdOver = OverTimeTicks(sdLines);
        sdIxClock = TcSheetIndexRead(sdLines, "clock", sdClockModes.length, sdIxClock);
        sdTxInterval = GetStoredParameter(sdLines, "interval");
        sdPress = GetStoredParameter(sdLines, "button");
        sdRefuse = "";
        //Save masks only, and one mask for every frame (D8), measure nothing, so ask for none of the rest
        sdOnlyMasks = 0;
        if (sdPress == MITO_MASKS_ONLY) sdOnlyMasks = 1;
        if (FixedMask == 1) sdOnlyMasks = 1;
        if (sdOnlyMasks == 1) {
            sdDone = 1;
        } else {
            sdCount = ReadoutCount(sdTicks);
            if (sdCount == 0) sdRefuse = "Choose at least one measurement to write";
            if (sdRefuse == "") {
                sdOverN = OverTimeCount(sdOver);
                if (sdOverN == 0) sdRefuse = "Tick a summary under Over time first";
            }
            if (sdRefuse == "") {
                sdV = parseFloat(sdTxInterval);
                if (isNaN(sdV)) sdRefuse = "Time between frames must be a number above 0";
                else if (sdV <= 0) sdRefuse = "Time between frames must be a number above 0";
            }
            if (sdRefuse == "") sdDone = 1;
            else {
                if (NellieTSetupScripted != "") {
                    close("*");
                    exit("Mitochondrial morphology T (Nellie) stopped: " + sdRefuse);
                }
                for (sd = 0; sd < ChannelsDetected; sd++) sdOn[sd] = 0;
                sdOn[MITO_CHANNEL - 1] = 1;
            }
        }
    }
    for (sd = 0; sd < MeasCol.length; sd++) MeasOn[sd] = sdTicks[sd];
    for (sd = 0; sd < MotCol.length; sd++) {
        sdA = ReadoutPart(sdTicks[MeasCol.length + sd], 0);
        MotOn[sd] = d2s(sdA, 0) + ",0,0";
    }
    MitoOutput = sdKind;
    sdOverN = OverTimeCount(sdOver);
    if (sdOverN > 0) OverTimeTick = sdOver;
    ClockMode = sdClockModes[sdIxClock];
    sdV = parseFloat(sdTxInterval);
    if (sdV > 0) FrameIntervalS = sdV;
    //Masks alone, measured in no mask: the program's own folder, no mask boxes, and no file beside the results
    if (sdOnlyMasks == 1) {
        MitoMasksOnly = 1;
        MitoOutput = "population";
        MeasureMask = "";
        MeasureMaskFrom = "";
        MitoDropMaskParts();
    }
    //One mask for every frame keeps a clock a repeat can read, though nothing is measured against it
    if (FixedMask == 1) {
        if (FrameIntervalS <= 0) FrameIntervalS = MetaFrameIntervalS;
        if (FrameIntervalS <= 0) FrameIntervalS = 1;
    }
}

/* The motility rows' In mask and Outside mask boxes dead on the sheet's
 * readout rows (ReadoutRows' spec text): their key is r<k>, k past
 * Mitochondrial morphology's catalogue, and only their Total box is live, as
 * Mitochondrial morphology 3D's sheet makes its hot pixels' (the motility is
 * the outline's whole: NellieTMotilityMeasures). Nothing to do with no mask.
 */
function NellieTDeadParts(dpReads) {
    if (MeasureMask == "") return dpReads;
    for (dp = 0; dp < MotCol.length; dp++) {
        dpKey = "key: 'r" + d2s(MeasCol.length + dp, 0) + "', kind: 'ticks'";
        dpAt = indexOf(dpReads, dpKey);
        if (dpAt < 0) continue;
        dpLive = "live: [true, true, true]";
        dpLiveAt = indexOf(dpReads, dpLive, dpAt);
        dpNext = indexOf(dpReads, "key: '", dpAt + 1);
        if (dpNext >= 0) {
            if (dpLiveAt > dpNext) dpLiveAt = -1;
        }
        if (dpLiveAt >= 0) dpReads = substring(dpReads, 0, dpLiveAt) + "live: [true, false, false]" + substring(dpReads, dpLiveAt + lengthOf(dpLive));
    }
    return dpReads;
}

/* Both catalogues at their defaults: Mitochondrial morphology's, each
 * descriptor led by the column's name as it is written (BuildNellieMeasures,
 * the 2D routine's), then the motility's (NellieTMotilityMeasures)
 */
function BuildNellieTMeasures() {
    BuildNellieMeasures();
    NellieTMotilityMeasures();
}

/* THE MOTILITY READOUTS: seven of Nellie's per-pixel motion readouts, as its
 * Hierarchy computes them from its own tracking (Nellie.groovy's motilityt),
 * each averaged over a frame's organelles inside the outline as Nellie's image
 * level averages them, then summarised over the frames like every readout
 * here. Then the share of those pixels a velocity reached.
 *   Speed: each pixel's displacement to the next frame over the interval, by
 *   flow interpolated from Nellie's tracked markers. The last frame has none.
 *   Acceleration: the change of that velocity from the frame before. The
 *   first and last frames have none.
 *   Relative: the same about the least-moving pixel of the pixel's own branch,
 *   so a branch carried along whole reads 0. Angular speed in radians a
 *   second about that pixel. Directionality: |r2 - r1| / (r2 + r1) of the
 *   pixel's distances from it, 0 turning and 1 straight out or in.
 * Left out: Nellie's angular velocity and acceleration about the image's
 * corner (arctan2 of each pixel's position), which change with where a crop
 * was cut. Total alone: no mask part is measured. The units are per second;
 * in Frame numbers only Nellie tracks as if 1 s apart, so they are per frame,
 * and the columns say so (NellieTMotilityStem). Labels carry no comma.
 * Ticked to start with: the speed.
 */
function NellieTMotilityMeasures() {
    MotCol = newArray("Mito_Speed_um_per_s", "Mito_Acceleration_um_per_s_per_s",
        "Mito_Relative_Speed_um_per_s", "Mito_Relative_Angular_Speed_per_s",
        "Mito_Relative_Acceleration_um_per_s_per_s", "Mito_Relative_Angular_Acceleration_per_s_per_s",
        "Mito_Directionality", "Mito_Tracked_Fraction");
    MotLabel = newArray("Speed (um/s)", "Acceleration (um/s/s)",
        "Speed within each branch (um/s)", "Turning within each branch (radians/s)",
        "Acceleration within each branch (um/s/s)", "Turning acceleration within each branch (radians/s/s)",
        "Directionality within each branch", "Share of mitochondria tracked");
    MotHead = newArray("Motility (Nellie's tracking)", "", "", "", "", "", "", "");
    MotOn = newArray("1,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0");
    MotText = newArray(
        "How fast the mitochondria move: each pixel's displacement to the next frame divided by the time between frames, averaged over the frame's mitochondria. A drifting stage adds its own motion",
        "How fast that speed changes: each pixel's change of velocity from the frame before, averaged",
        "How fast each branch changes shape: each pixel's speed relative to the least-moving pixel of its own branch, so a branch that only moves as a whole is 0",
        "How fast each branch turns: each pixel's angular speed around that least-moving pixel, in radians per second",
        "The change of the speed within each branch from the frame before",
        "The change of the turning within each branch from the frame before, in radians per second per second",
        "Whether pixels move straight away from or towards their branch's least-moving pixel (1) or around it (0)",
        "The share of the frame's mitochondria pixels that Nellie's tracking gave a velocity. The last frame has none, because no frame follows it");
    for (bnm = 0; bnm < MotText.length; bnm++) {
        bnmStem = NellieTMotilityStem(bnm);
        MotText[bnm] = NELLIE_PREFIX + bnmStem + ": " + MotText[bnm];
    }
}

/* A motility readout's column stem: its name, per frame in Frame numbers only
 * (_per_s made _per_frame), since Nellie then tracks as if 1 s apart
 */
function NellieTMotilityStem(msK) {
    msOut = MotCol[msK];
    if (FrameOrderOnly == 1) msOut = replace(msOut, "_per_s", "_per_frame");
    return msOut;
}

/* A frame of the series the sheet shows, as Original Image: a series acquired
 * as one file drawn at random, its middle frame ((T + 1) / 2, rounded down)
 * cut out by the block's FrameAsOriginal, with its fixed outline, its
 * calibration and its stamps. Its channels mapped as the pass maps them
 * (BuildTimecourseChannelPositions), so the channel row's press shows the
 * channel it names.
 */
function NellieTShowFrame() {
    sfN = 0;
    for (sf = 0; sf < PathList.length; sf++) {
        if (SeriesMerged[sf] == 0) sfN++;
    }
    sfK = floor(random * sfN);
    if (sfK > sfN - 1) sfK = sfN - 1;
    sfPick = -1;
    sfAt = 0;
    for (sf = 0; sf < PathList.length; sf++) {
        if (SeriesMerged[sf] == 1) continue;
        if (sfAt == sfK) sfPick = sf;
        sfAt++;
    }
    if (sfPick < 0) sfPick = 0;
    VisIndex = sfPick;
    CleanName = NameList[sfPick];
    close("*");
    open(PathList[sfPick]);
    rename("NT pick");
    sfId = getImageID();
    getDimensions(sfW, sfH, sfC, sfZ, sfT);
    BuildTimecourseChannelPositions(sfC);
    sfMid = floor((sfT + 1) / 2);
    if (sfMid < 1) sfMid = 1;
    sfMade = FrameAsOriginal(sfId, sfMid);
    if (isOpen(sfId)) {
        selectImage(sfId);
        close();
    }
    if (sfMade != 1) exit("Mitochondrial morphology T (Nellie) could not cut frame " + d2s(sfMid, 0) + " out of\n" + CleanName + "\n \nThe series is not in the form Segmentation saves.");
    selectImage("Original Image");
}

/* Mitochondrial morphology's catalogue (BuildMitoMeasures, hand-copied), each
 * descriptor led by the column's name as this routine writes it, with the
 * Nellie_ prefix (NellieColumnList). The column names themselves stay
 * unprefixed in MeasCol: the copied functions read them by name.
 */
function BuildNellieMeasures() {
    BuildMitoMeasures();
    for (bnm = 0; bnm < MeasText.length; bnm++) MeasText[bnm] = NELLIE_PREFIX + MeasText[bnm];
}


// ============================================================================
//  Nellie: the helper, its install and its worker
// ============================================================================

//Shared scripts/Nellie.groovy, from FluoroMAP's compiled helpers (CompiledLoad)
function NellieLoad() {
    CompiledLoad("Nellie.groovy", "FluoroMapNellie", "nellie", "Nellie");
}

//The root the main menu passes, as CompiledLoad reads it, with forward slashes
function NellieRoot() {
    nrR = getArgument();
    nrR = replace(nrR, "\\\\", "/");
    if (!endsWith(nrR, "/")) nrR = nrR + "/";
    return nrR;
}

//The helper's answer as it is: install answers NONET and NOSPACE, which the caller words
function NellieCallRaw(ncArgs) {
    NellieLoad();
    //Assigned: a bare call() prints what it returns to the Log
    ncOld = call("java.lang.System.setProperty", "fluoromap.nellie.args", ncArgs);
    ncOut = call("ij.IJ.getProperty", "fluoromap.nellie.obj");
    return ncOut;
}

//Why Nellie failed, from the helper's answer, without its own prefixes
function NellieReason(nyrOut) {
    nyrAt = indexOf(nyrOut, "Nellie failed: ");
    if (nyrAt >= 0) nyrAt = nyrAt + lengthOf("Nellie failed: ");
    else nyrAt = indexOf(nyrOut, "|") + 1;
    nyrWhy = substring(nyrOut, nyrAt);
    return nyrWhy;
}

//The helper's answer, or a stop that says what failed
function NellieCall(ncArgs) {
    ncOut = NellieCallRaw(ncArgs);
    if (!startsWith(ncOut, "OK|")) {
        close("*");
        ncWhy = NellieReason(ncOut);
        exit("Nellie failed:\n" + ncWhy + "\n \nDetails for a bug report: [" + ncArgs + "]");
    }
    return ncOut;
}

/* Nellie installed when it is not, then its worker started, once a session.
 * A measurement routine has no step list, so the install reports on the
 * status bar, as the helper posts it, and in the Log. No network, or no room,
 * stops plainly, saying what to download and how big. The start's answer is
 * the versions, for the record.
 */
function NelliePrepare() {
    npRoot = NellieRoot();
    npStatus = NellieCall("status|" + npRoot);
    NellieInstalled = "already installed";
    if (startsWith(npStatus, "OK|install|")) {
        npMb = substring(npStatus, lengthOf("OK|install|"));
        LogLine("Installing Nellie, about " + npMb + " MB to download once. This takes a minute or two.");
        npIn = NellieCallRaw("install|" + npRoot + "|-1");
        if (startsWith(npIn, "NONET|")) {
            close("*");
            exit("Nellie is not installed on this computer yet, and FluoroMAP could not reach\n"
                + "the internet to install it.\n \n"
                + "Its first run downloads about " + npMb + " MB once: Python and Nellie.\n"
                + "Connect this computer to the internet, then run Mitochondria (Nellie) again.\n \n"
                + "If your network needs a proxy, set it in Fiji under Edit > Options > Proxy Settings.");
        }
        if (startsWith(npIn, "NOSPACE|")) {
            npF = split(npIn, "|");
            close("*");
            exit("Nellie needs about " + npF[1] + " MB of free disk space to install, and your user\n"
                + "folder's drive has " + npF[2] + " MB free.\n \n"
                + "Free some space, then run Mitochondria (Nellie) again.");
        }
        if (!startsWith(npIn, "OK|")) {
            close("*");
            exit("Nellie could not be installed:\n" + substring(npIn, indexOf(npIn, "|") + 1));
        }
        NellieInstalled = "installed by this run";
        LogLine("Nellie installed.");
    }
    showStatus("Starting Nellie");
    npStart = NellieCall("start|" + npRoot);
    NellieVersions = substring(npStart, 3);
}

/* THE SERIES OPEN NOW, ITS CHANNEL, TO NELLIE WHOLE (MTSeriesId): every
 * frame of the mitochondrial channel at once, as Nellie reads a time series,
 * with the fixed outline filled as an 8-bit plane ("NT outline"), its
 * organelles back as 255 on an 8-bit stack of a plane per frame ("NT nellie"),
 * which each frame then takes its plane of (NellieTFramePlane). measuret, or
 * motilityt when a motility readout is ticked, which is measuret's
 * segmentation, the same code, and then Nellie's tracking: the frame interval
 * in seconds goes with it, or none in Frame numbers only (Nellie then takes 1
 * s). Each frame's organelles and two cuts are kept for the diagnostics
 * (NTCounts, NTCutO, NTCutC), and each motility readout's value on every frame
 * (NTMotion, NaN where a frame has none: the last has no speed, the first and
 * last no acceleration). Where the tracking fails, the series is asked for
 * again without it, so its motility alone is NA (NTMotFailed), as Nellie 3D T's
 * is. Nellie failing on a series (a frame flat to the
 * last digit inside the outline is one way: its filter's levels, taken over
 * the outline, have nothing to cut) skips it by name and
 * returns 0; any other refusal is a fault in the macro, and stops.
 */
function NellieTSeries(nsT, nsMasked) {
    selectImage(MTSeriesId);
    getDimensions(nsW, nsH, nsC, nsZ, nsTT);
    nsHave = SelectionROI();
    run("Create Mask");
    rename("NT outline");
    setThreshold(128, 255);
    run("Convert to Mask");
    run("Select None");
    nsOutline = getImageID();
    selectImage(MTSeriesId);
    run("Select None");
    newImage("NT nellie", "8-bit black", nsW, nsH, 1, 1, nsT);
    nsMask = getImageID();
    nsSlot = ActualChannel(MITO_CHANNEL);
    nsDt = FrameIntervalS;
    if (FrameOrderOnly == 1) nsDt = 0;
    nsCmd = "measuret";
    if (NellieTMotilityAny == 1) nsCmd = "motilityt";
    nsAns = NellieCallRaw(nsCmd + "|" + d2s(MTSeriesId, 0) + "|" + d2s(nsSlot, 0) + "|" + d2s(nsOutline, 0)
        + "|" + d2s(pw, 9) + "|" + d2s(nsDt, 9) + "|" + d2s(nsMask, 0));
    if (nsCmd == "motilityt") {
        nsAt = indexOf(nsAns, "Nellie failed:");
        if (!startsWith(nsAns, "OK|") && nsAt >= 0) {
            nsLost = substring(nsAns, nsAt);
            nsAns = NellieCallRaw("measuret|" + d2s(MTSeriesId, 0) + "|" + d2s(nsSlot, 0) + "|" + d2s(nsOutline, 0)
                + "|" + d2s(pw, 9) + "|" + d2s(nsDt, 9) + "|" + d2s(nsMask, 0));
            if (startsWith(nsAns, "OK|")) {
                nsCmd = "measuret";
                //A series with no saved mask to measure in is skipped by name, so not named here
                if (nsMasked >= 0) {
                    NTMotFailed++;
                    if (NTMotFailed <= 12) NTMotFailNames = NTMotFailNames + "   " + CleanName + ": " + nsLost + "\n";
                    if (NTMotFailed == 13) NTMotFailNames = NTMotFailNames + "   ...and more\n";
                }
            }
        }
    }
    closeById(nsOutline);
    selectImage(MTSeriesId);
    if (!startsWith(nsAns, "OK|")) {
        //The helper's run() words a failure in Nellie's Python "...: Nellie failed: <its last line>"
        nsAt = indexOf(nsAns, "Nellie failed:");
        if (nsAt >= 0) {
            closeById(nsMask);
            nsWhy = substring(nsAns, nsAt);
            //Skipped once: a series already named for its missing mask is not named again
            if (nsMasked >= 0) SkipCell(nsWhy);
            return 0;
        }
        close("*");
        nsWhy = NellieReason(nsAns);
        exit("Nellie failed on " + CleanName + ":\n" + nsWhy + "\n \nDetails for a bug report: [" + nsCmd + "]");
    }
    nsF = split(nsAns, "|");
    NTCounts = split(nsF[1], ";");
    NTCutO = split(nsF[2], ";");
    NTCutC = split(nsF[3], ";");
    NTLow = parseInt(nsF[4]);
    if (NTLow == 1) NellieLowMemory++;
    NTSeconds = parseFloat(nsF[5]);
    NellieSeconds = NellieSeconds + NTSeconds;
    if (NTCounts.length != nsT) exit("Nellie returned " + RecordCount(NTCounts.length, "frame", "frames") + " for " + d2s(nsT, 0) + ", on " + CleanName + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
    NTMotion = newArray(MotCol.length * nsT);
    Array.fill(NTMotion, NaN);
    if (nsCmd == "motilityt") {
        if (nsF.length != 6 + MotCol.length) exit("Nellie's motility results have " + RecordCount(nsF.length, "field", "fields") + ", on " + CleanName + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
        for (nsm = 0; nsm < MotCol.length; nsm++) {
            nsVals = split(nsF[6 + nsm], ";");
            if (nsVals.length != nsT) exit("Nellie's motility results have " + RecordCount(nsVals.length, "frame", "frames") + " for " + d2s(nsT, 0) + ", on " + CleanName + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
            for (nst = 0; nst < nsT; nst++) {
                nsText = nsVals[nst];
                nsV = parseFloat(nsText);
                NTMotion[nsm * nsT + nst] = nsV;
            }
        }
        //The tracked share on the last frame is not 0: nothing follows it, so no velocity is defined there
        NTMotion[(MotCol.length - 1) * nsT + nsT - 1] = NaN;
    }
    selectImage(MTSeriesId);
    return 1;
}

//Motility readout mrM of the series open now on every frame, NaN where a frame has none
function NellieTMotionOf(mrM) {
    mrOut = newArray(MTFrameCount);
    for (mr = 0; mr < MTFrameCount; mr++) mrOut[mr] = NTMotion[mrM * MTFrameCount + mr];
    return mrOut;
}

/* Diagnostics/Nellie per frame.csv: each frame's organelles, Nellie's cut
 * over the outline and over the crop (NA where the region held no filtered
 * value above 0), whether Nellie switched to low memory on its series, the
 * series' seconds in Nellie, and the labelled pixels its smoothing put past
 * the outline, cleared. For checking the run, not for analysis
 */
function NellieTWriteDiagnostics() {
    if (NellieDiagRows == "") return;
    nwdPath = MeasurementDiagnosticsFile("Nellie per frame.csv");
    nwdHead = "Label,Frame,Organelles,Cut_over_Outline,Cut_over_Crop,Low_Memory,Series_Seconds,Pixels_Cleared_at_Outline";
    WaitUntilWritable(nwdPath);
    File.saveString(nwdHead + "\n" + NellieDiagRows + "\n", nwdPath);
}


// ============================================================================
//  Pipeline: each frame's plane of Nellie's mask, then Mitochondrial morphology's measurement
// ============================================================================

/* ONE FRAME, in the measurement pass: NelliePipeline, the 2D routine's,
 * line for line but four (verify.sh's near_copies holds it so): its name; the
 * frame's plane of Nellie's organelles taken as "MitoMask" (NellieTFramePlane)
 * where NelliePipeline makes an empty mask for Nellie to fill; the frame's
 * organelle count read (NellieTFrameCount) where it calls Nellie; and the
 * frame's labels stacked into the series' "MT labels" (MitoTAddLabels,
 * Mitochondrial morphology T's) where it saves a selection's mask. So the mask
 * is ANDed with the outline, and measured, on every frame exactly as on a
 * selection. Returns false when the frame has no usable outline.
 */
function NellieTPipeline() {
    prevComponents = 0;
    prevFgFrac = 0;      prevEmpty = true;
    mitoArea = 0;  totalLen = 0;  totalBranch = 0;
    totalEnds = 0; asJunc = 0;
    cellArea = 0;
    //NaN until the particle rows set them: no objects is NA, never 0
    mitoMeanAR = NaN;  mitoMeanFF = NaN;
    mitoMeanSolidity = NaN;  mitoWidthUm = NaN;  mitoBranchAR = NaN;  mitoTortuosity = NaN;
    mitoBranchLen = NaN;

    npWasBatch = is("Batch Mode");
    setBatchMode(true);

    // ---- cell outline from the overlay ------------------------------------
    selectImage(idOrig);
    npHaveROI = SelectionROI();
    if (!npHaveROI) {
        SkipCell("No outline");
        if (!npWasBatch) setBatchMode("exit and display");
        return false;
    }
    //Calibrated area, as mitoArea is (MitoPipeline's note)
    getStatistics(cellArea);
    run("Create Mask");
    idCell = getImageID();
    rename("CellMask");
    setThreshold(128, 255);
    run("Convert to Mask");
    run("Select None");
    getRawStatistics(np, cellMean);
    cellPx = np * cellMean / 255;
    selectImage(idOrig);
    run("Select None");

    // ---- Nellie's organelles ------------------------------------------------
    /* The channel's plane as the selection holds it and the outline filled,
     * to the worker (NellieMeasureOne); its organelles back as 255 on an 8-bit
     * image of the crop's size, named MitoMask as MitoSaveMask reads it
     */
    selectImage(idOrig);
    getDimensions(npW, npH, npC, npZ, npT);
    npSlot = ActualChannel(MITO_CHANNEL);
    NellieTFramePlane(npW, npH);
    idMask = getImageID();
    npFound = NellieTFrameCount(npSlot);
    //Nellie failed on the selection: named already (NellieMeasureOne), and left out
    if (npFound < 0) {
        closeById(idMask);  closeById(idCell);
        if (!npWasBatch) setBatchMode("exit and display");
        return false;
    }
    /* Inside the outline only. Nellie labels after the clip, and its 3x3
     * smoothing can still turn on a pixel or two just past a corner of the
     * outline (on 10 of the 40 HyPer7 selections of the scope, at most 2).
     * Every measurement gives a pixel to the cell whose outline holds it, and
     * the saved mask is cleared outside the outline, so the measured mask is
     * too: ANDed with the cell, as MitoPipeline ANDs its threshold. The pixels
     * cleared are counted for the record.
     */
    selectImage(idMask);
    getRawStatistics(npAll, npMean);
    npBefore = npAll * npMean / 255;
    imageCalculator("AND", idMask, idCell);
    selectImage(idMask);
    run("Select None");
    getRawStatistics(nAll, mMask);
    mitoPx     = nAll * mMask / 255;
    npCleared = npBefore - mitoPx;
    NellieDiagRows = NellieDiagRows + "," + d2s(npCleared, 0);
    if (npCleared > 0) {
        NellieOutsidePx = NellieOutsidePx + npCleared;
        NellieOutsideSel++;
    }
    mitoArea   = mitoPx * pxArea;
    prevFgFrac = mitoPx / cellPx;

    // ---- the selection's mask, saved on every run ----------------------------
    mpSkelId = 0;
    if (MitoMeasureIndex >= 0) MitoTAddLabels();
    mpOnlySave = 0;
    if (MitoMasksOnly == 1) mpOnlySave = 1;
    if (MeasureMask != "") {
        if (MitoCellMask == 0) mpOnlySave = 1;
    }
    if (mpOnlySave == 1) {
        closeById(idMask);  closeById(idCell);
        if (!npWasBatch) setBatchMode("exit and display");
        return true;
    }

    if (mitoPx > 0) {
        prevEmpty = false;
        selectImage(idMask);
        run("Select None");
        run("Analyze Particles...", "size=0-Infinity clear display");
        //None on a mask with pixels: the command failed without a word (MitoPipeline's note)
        if (nResults == 0) exit("Analyze Particles found no objects in a mask that holds " + d2s(mitoPx, 0) + " pixels, on " + CleanName + ".\n \n"
            + "This ImageJ cannot count objects here. Run Mitochondria (Nellie) from the Fiji window.");
        prevComponents = nResults;
        MitoShapeMeans();
        run("Clear Results");

        selectImage(idMask);
        run("Select None");
        run("Duplicate...", "title=Skeleton");
        idSkel = getImageID();
        run("Skeletonize (2D/3D)");

        //Ends by neighbour count and the skeleton's totals, through each command's own class (MitoPipeline's note)
        totalEnds = MitoEndCount(idSkel);
        //After MitoEndCount, never before: it adds each lone dot's two ends to totalEnds
        MitoSkeletonTotals(idSkel, idMask);
        run("Clear Results");
        mpSkelId = idSkel;
    }

    /* The readouts' parts (MitoMeasureValues): the whole selection's, and with
     * a mask the selection inside and outside it, on this mask and skeleton
     */
    MitoPartStore();
    if (MitoCellMask == 1) MitoRegionMeasure(idMask, mpSkelId, idCell);
    mpObj = 0;
    if (MitoObjectPath != "") {
        if (MitoMeasureIndex >= 0) {
            if (mpSkelId != 0) mpObj = 1;
        }
    }
    if (MeasureMask != "") {
        if (MitoCellMask == 0) mpObj = 0;
    }
    if (mpObj == 1) MitoWriteObjects(idMask, mpSkelId, idCell);
    closeById(mpSkelId);

    closeById(idMask);  closeById(idCell);
    if (!npWasBatch) setBatchMode("exit and display");
    return true;
}

/* Frame MitoTFrameAt's plane of Nellie's organelles for the series open now
 * ("NT nellie", NellieTSeries), as the 8-bit image "MitoMask" NelliePipeline
 * makes and MitoTAddLabels reads, left current. Uncalibrated, as the 2D
 * routine's mask is: every area is reckoned from pxArea.
 */
function NellieTFramePlane(fpW, fpH) {
    selectImage("NT nellie");
    run("Select None");
    setSlice(MitoTFrameAt);
    run("Duplicate...", "title=MitoMask");
    fpOk = 1;
    if (getWidth() != fpW) fpOk = 0;
    if (getHeight() != fpH) fpOk = 0;
    if (bitDepth() != 8) fpOk = 0;
    if (fpOk == 0) exit("Nellie's mask of " + CleanName + " is not an 8-bit plane of the frame's size.\n \nThis is a bug in FluoroMAP, not in your settings.");
    run("Select None");
}

/* Frame MitoTFrameAt's organelles as Nellie counted them (NTCounts), and its
 * row of Diagnostics/Nellie per frame.csv begun (NelliePipeline adds the
 * pixels it clears at the outline): the label, the frame, the organelles,
 * the two cuts, low memory, the series' seconds
 */
function NellieTFrameCount(fcSlot) {
    fcT = MitoTFrameAt;
    fcText = NTCounts[fcT - 1];
    fcN = parseInt(fcText);
    fcName = CsvSafe(CleanName);
    fcRow = fcName + "," + d2s(fcT, 0) + "," + d2s(fcN, 0) + "," + NTCutO[fcT - 1] + "," + NTCutC[fcT - 1]
        + "," + d2s(NTLow, 0) + "," + d2s(NTSeconds, 3);
    if (NellieDiagRows != "") NellieDiagRows = NellieDiagRows + "\n";
    NellieDiagRows = NellieDiagRows + fcRow;
    return fcN;
}

// ============================================================================
//  The series, frame by frame
// ============================================================================

/* ONE SERIES, as Mitochondrial morphology T measures one (MitoTMeasureOne):
 * open it, hold it to what every series must be (SeriesUsable, Timecourse's)
 * and to the run's frame interval, calibrate it once (ApplyCalibration, so
 * every frame cut from it carries its size), its fixed outline, the run's mask
 * with frames when there is one (OpenRunMask), whether its frames were
 * registered (DriftStateOf). Then Nellie on the series whole (NellieTSeries)
 * and its fade (NellieTFade), then every frame cut out and measured
 * (NellieTFrame), its labels stacked into "MT labels". Once the frames are done
 * the series is Original Image again, so the labels are saved as its
 * Nellie_Mitochondrial_Mask at the series' own size, frames and stamps, then
 * its row (NellieTBuildRow) and, with Time traces, its frames
 * (NellieTWriteTraceRows).
 *
 * SKIPPED BY NAME, ONCE (SkipCell): a series that is not what macro 3 writes,
 * one acquired at another rate than the first in seconds, one with no outline,
 * one Nellie failed on, and one no frame of which could be measured. A series
 * without the run's mask is named and counted by OpenRunMask and still has its
 * mitochondria found and saved.
 */
function NellieTMeasureOne(moIndex) {
    CleanName = NameList[moIndex];
    close("*");
    open(PathList[moIndex]);
    //The block's name for the selection open now, which its mask functions read
    rename("Original Image");
    getDimensions(moW, moH, moC, moZ, moT);

    moGood = SeriesUsable();
    if (moGood == 0) return;

    //Every series at the rate the first was, in seconds (Timecourse's rule, within 1%), but for one mask for every frame, which measures nothing against it
    moClocked = 1;
    if (FrameOrderOnly == 1) moClocked = 0;
    if (FixedMask == 1) moClocked = 0;
    //Save masks only measures nothing against it either
    if (MitoMasksOnly == 1) moClocked = 0;
    if (moClocked == 1) {
        moOwnS = SeriesIntervalS();
        moRunS = MetaFrameIntervalS;
        if (moRunS <= 0) moRunS = FrameIntervalS;
        if (moOwnS > 0) {
            if (abs(moOwnS - moRunS) > 0.01 * moRunS) {
                IntervalSkipped++;
                moWhy = "has " + d2s(moOwnS, 4) + " s between frames, and this run measures at "
                    + d2s(moRunS, 4) + " s. Measure series with another frame interval in a separate run";
                SkipCell(moWhy);
                return;
            }
        }
    }

    //Channel identity off the series' own slice labels, and its calibration, once
    BuildTimecourseChannelPositions(moC);
    selectImage("Original Image");
    ApplyCalibration();
    if (abs(pw - PixelSizeUm) > 0.01 * PixelSizeUm) {
        CalibDiffer++;
        if (CalibDifferName == "") CalibDifferName = CleanName;
    }

    //The fixed outline, overlay entry 0
    selectImage("Original Image");
    moHave = SelectionROI();
    run("Select None");
    if (!moHave) {
        NoOutline++;
        SkipCell("has no usable outline");
        return;
    }

    moMasked = OpenRunMask(moIndex);
    if (moMasked == 1) {
        selectImage("Selection Mask");
        rename("MT run mask");
    }
    selectImage("Original Image");
    moDrift = DriftStateOf();
    selectImage("Original Image");
    rename("MT series");
    MTSeriesId = getImageID();

    //ONE MASK FOR EVERY FRAME (D8): Nellie on the series' mean over time, once
    if (FixedMask == 1) {
        NellieTFixed(moIndex, moDrift);
        return;
    }

    //Whether this series gets a row: not on Save masks only, nor without the run's mask
    moRow = 1;
    if (MitoMasksOnly == 1) moRow = 0;
    if (moMasked < 0) moRow = 0;

    //The frames' values, their clock, and what failed, once a series (Mitochondrial morphology T's)
    MTFrameCount = moT;
    MTTrace = newArray(3 * MeasCol.length * moT);
    for (mt = 0; mt < MTTrace.length; mt++) MTTrace[mt] = "NA";
    MTPartFrames = newArray(3);
    MTFramesDone = 0;
    MTFramesFailed = 0;
    MTFailWhy = "";
    MTFailList = "";
    MTClock = newArray(moT);
    for (mt = 0; mt < moT; mt++) {
        mtAt = ClockAt(mt);
        MTClock[mt] = mtAt;
    }

    //Nellie on the whole series, then its fade
    moNellie = NellieTSeries(moT, moMasked);
    if (moNellie == 0) {
        if (isOpen("MT run mask")) close("MT run mask");
        return;
    }
    NellieTFade(moT);

    //The labels, a frame for every frame, saved after the frames
    newImage("MT labels", "16-bit black", moW, moH, 1, 1, moT);
    for (mt = 1; mt <= moT; mt++) {
        mtMade = NellieTFrame(moIndex, mt, moMasked, moRow);
        if (isOpen("Selection Mask")) close("Selection Mask");
        if (isOpen("Original Image")) close("Original Image");
    }

    //The series as Original Image again: the mask is its size, frames and stamps
    if (isOpen("MT run mask")) close("MT run mask");
    if (isOpen("NT nellie")) close("NT nellie");
    selectImage("MT series");
    rename("Original Image");
    if (MTFramesDone == 0) {
        close("MT labels");
        if (moMasked >= 0) SkipCell("no frame could be measured: " + MTFailWhy);
        return;
    }
    MTFramesMeasured = MTFramesMeasured + MTFramesDone;
    /* THE REGISTRATION TALLY counts the series measured, and in a Save masks
     * only run those masked, as Mitochondrial morphology T's does
     */
    if (moMasked >= 0) {
        if (moDrift == "Registered") MTDriftReg++;
        else if (moDrift == "Partly registered") MTDriftPart++;
        else if (moDrift == "Not measured") MTDriftNot++;
        else if (moDrift == "Off") MTDriftOff++;
        else MTDriftNone++;
        if (NTFadeFitted == 1) NTFadedSeries++;
    }
    if (MTFramesFailed > 0) {
        MTFrameFails = MTFrameFails + MTFramesFailed;
        MTFrameSeries++;
        mtfWord = " - frames ";
        if (indexOf(MTFailList, " ") < 0) mtfWord = " - frame ";
        if (MTFrameSeries <= 12) MitoTFrameNames = MitoTFrameNames + "   " + CleanName + mtfWord + MTFailList + ": " + MTFailWhy + "\n";
        if (MTFrameSeries == 13) MitoTFrameNames = MitoTFrameNames + "   ...and more\n";
    }

    //The labels as Nellie_Mitochondrial_Mask, at the series' size, frames and stamps, cleared outside the outline
    moSaved = SaveSelectionMaskHere("MT labels", MITO_MASK, MITO_CHANNEL, moIndex);
    close("MT labels");
    if (moSaved == 1) MasksSaved++;
    else {
        MaskSaveFails++;
        if (MaskSaveFailName == "") MaskSaveFailName = CleanName;
    }
    if (moRow == 0) return;

    NellieTBuildRow(moDrift);
    NellieTWriteTraceRows();
}

/* ONE MASK FOR EVERY FRAME of series nfxIndex, open
 * now as "MT series", its drift stamp nfxDrift. NELLIE RUNS ON THE MEAN AS ITS
 * 2D PATH DOES: the series' mean over time cut out as the single-plane Original
 * Image (the block's MeanAsOriginal: every channel at the series' bit depth,
 * the fixed outline, the stamps), its channel and the outline filled sent to
 * Nellie.groovy's measure, the 2D routine's call, its organelles back as 255 on
 * the one plane "NT nellie" with its count and two cuts (NTCounts, NTCutO,
 * NTCutC, one value each), so NellieTPipeline takes that plane as it takes a
 * frame's (MitoTFrameAt 1), ANDs it with the outline and labels it
 * (MitoTAddLabels, MitoMaskLabels' numbering) into the one plane "MT labels".
 * Saved as Nellie_Mitochondrial_Mask_Fixed, the same labels on every frame (the
 * block's SaveFixedMask), with the series as Original Image again. Nothing is
 * measured (MitoMasksOnly 1). Diagnostics/Nellie per frame.csv gets the mean's
 * row as frame 1. Nellie failing on the mean skips the series by name; any
 * other refusal stops the run, as NellieTSeries does.
 */
function NellieTFixed(nfxIndex, nfxDrift) {
    selectImage(MTSeriesId);
    getDimensions(nfxW, nfxH, nfxC, nfxZ, nfxT);
    nfxMade = MeanAsOriginal(MTSeriesId);
    if (nfxMade != 1) {
        selectImage(MTSeriesId);
        rename("Original Image");
        SkipCell("its mean over time could not be made");
        return;
    }
    selectImage("Original Image");
    ApplyCalibration();
    nfxImg = getImageID();
    nfxHave = SelectionROI();
    run("Create Mask");
    rename("NT outline");
    setThreshold(128, 255);
    run("Convert to Mask");
    run("Select None");
    nfxOutline = getImageID();
    selectImage(nfxImg);
    run("Select None");
    newImage("NT nellie", "8-bit black", nfxW, nfxH, 1);
    nfxMask = getImageID();
    nfxSlot = ActualChannel(MITO_CHANNEL);
    nfxAns = NellieCallRaw("measure|" + d2s(nfxImg, 0) + "|" + d2s(nfxSlot, 0) + "|" + d2s(nfxOutline, 0)
        + "|" + d2s(pw, 9) + "|" + d2s(nfxMask, 0) + "|0");
    closeById(nfxOutline);
    if (!startsWith(nfxAns, "OK|")) {
        nfxAt = indexOf(nfxAns, "Nellie failed:");
        if (nfxAt >= 0) {
            closeById(nfxMask);
            closeById(nfxImg);
            selectImage(MTSeriesId);
            rename("Original Image");
            nfxWhy = substring(nfxAns, nfxAt);
            SkipCell(nfxWhy);
            return;
        }
        close("*");
        nfxWhy = NellieReason(nfxAns);
        exit("Nellie failed on the mean over time of " + CleanName + ":\n" + nfxWhy + "\n \nDetails for a bug report: [measure]");
    }
    nfxF = split(nfxAns, "|");
    NTCounts = newArray(1);
    NTCounts[0] = nfxF[1];
    NTCutO = newArray(1);
    NTCutO[0] = nfxF[2];
    NTCutC = newArray(1);
    NTCutC[0] = nfxF[3];
    NTLow = parseInt(nfxF[4]);
    if (NTLow == 1) NellieLowMemory++;
    NTSeconds = parseFloat(nfxF[5]);
    NellieSeconds = NellieSeconds + NTSeconds;
    newImage("MT labels", "16-bit black", nfxW, nfxH, 1);
    selectImage(nfxImg);
    idOrig = nfxImg;
    MitoCellMask = 0;
    MitoTFrameAt = 1;
    MitoObjectPath = "";
    MitoMeasureIndex = nfxIndex;
    nfxOk = NellieTPipeline();
    MitoMeasureIndex = -1;
    if (isOpen("NT nellie")) close("NT nellie");
    if (isOpen("Original Image")) close("Original Image");
    selectImage(MTSeriesId);
    rename("Original Image");
    if (!nfxOk) {
        close("MT labels");
        return;
    }
    nfxSaved = SaveFixedMask("MT labels", MITO_MASK, MITO_CHANNEL, nfxIndex);
    close("MT labels");
    if (nfxSaved == 1) MasksSaved++;
    else {
        MaskSaveFails++;
        if (MaskSaveFailName == "") MaskSaveFailName = CleanName;
    }
    if (FixedLow == 0) FixedLow = nfxT;
    if (nfxT < FixedLow) FixedLow = nfxT;
    if (nfxT > FixedHigh) FixedHigh = nfxT;
    if (nfxDrift == "Registered") MTDriftReg++;
    else if (nfxDrift == "Partly registered") MTDriftPart++;
    else if (nfxDrift == "Not measured") MTDriftNot++;
    else if (nfxDrift == "Off") MTDriftOff++;
    else MTDriftNone++;
}

/* FRAME mfT OF SERIES mfIndex, measured as Mitochondrial morphology (Nellie)
 * measures a selection, on that frame's plane of Nellie's organelles: the
 * frame cut out as "Original Image" (the block's FrameAsOriginal: every
 * channel, one plane, the fixed outline as its only overlay entry, the
 * calibration and the stamps), with the run's mask its plane mfT as "Selection
 * Mask" (MitoCellMask 1), then NellieTPipeline, which is NelliePipeline but
 * for taking the frame's plane in place of calling Nellie and stacking the
 * frame's labels (MitoTAddLabels) in place of saving a mask. A frame refused
 * (none should be: NelliePipeline refuses only a selection with no outline) is
 * NaN in every readout, its motility too, and counted: its SkipCell is taken
 * back, so a series is named once, by NellieTMeasureOne. With a row to come
 * the frame's values are kept (MitoTKeep) and, with Per object, its rows
 * moved over with the frame and its time put in (NellieTObjectsMove). 1 when
 * the frame was measured.
 */
function NellieTFrame(mfIndex, mfT, mfMasked, mfRow) {
    mfMade = FrameAsOriginal(MTSeriesId, mfT);
    if (mfMade != 1) {
        MitoTFrameFailed(mfT, "the frame could not be cut out of the series");
        NellieTNoMotion(mfT);
        return 0;
    }
    MitoCellMask = 0;
    if (mfMasked == 1) {
        selectImage("MT run mask");
        run("Select None");
        getDimensions(mfW, mfH, mfC, mfZ, mfTT);
        if (mfTT > 1) Stack.setPosition(1, 1, mfT);
        else setSlice(mfT);
        run("Duplicate...", "title=[Selection Mask]");
        run("Select None");
        MitoCellMask = 1;
    }
    selectImage("Original Image");
    ApplyCalibration();
    idOrig = getImageID();
    MitoTFrameAt = mfT;
    //Per object: this frame's rows into a file of their own, moved over after (NellieTObjectsMove)
    MitoObjectPath = "";
    if (mfRow == 1) {
        if (NellieTObjectPath != "") {
            if (File.exists(NellieTFrameRows)) mfGone = File.delete(NellieTFrameRows);
            MitoObjectPath = NellieTFrameRows;
        }
    }
    mfSkips = SkipCount;
    mfNames = SkipNames;
    //Which series' frame this is, for the labels (MitoTAddLabels)
    MitoMeasureIndex = mfIndex;
    mfOk = NellieTPipeline();
    MitoMeasureIndex = -1;
    MitoObjectPath = "";
    mfWhy = "";
    if (SkipCount > mfSkips) {
        mfWhy = MitoTSkipWhy(SkipNames);
        SkipCount = mfSkips;
        SkipNames = mfNames;
    }
    if (!mfOk) {
        MitoTFrameFailed(mfT, mfWhy);
        NellieTNoMotion(mfT);
        return 0;
    }
    MTFramesDone++;
    if (mfRow == 1) {
        MitoTKeep(mfT);
        NellieTObjectsMove(mfT);
    }
    return 1;
}

//Frame nmT of the series open now has no motility: it was not measured
function NellieTNoMotion(nmT) {
    for (nm = 0; nm < MotCol.length; nm++) NTMotion[nm * MTFrameCount + nmT - 1] = NaN;
}

/* THE SERIES' FADE, measured and said (the scope's section 7: Nellie's count
 * moved 13-16% on three of four series faded with nothing else changed): the
 * mitochondrial channel's mean inside the fixed outline on every frame less
 * that frame's field background as Segmentation recorded it on the series
 * (FluoroMAP.Background.Channel<N>, a value a frame), fitted with the block's
 * BleachFactors, Timecourse's exponential fade with offset and its gates. On
 * the row: Nellie_Fade_Fitted, 1 when the fit was believed, and
 * Nellie_Fade_Factor_Last, the fitted curve on the last frame over its first
 * (NaN unless fitted). A series with no field background a frame has nothing
 * to take the offset off with and is not fitted, its own reason (state -4,
 * NellieTFadeWords). Only the outline's pixels and the saved background are
 * read. Each series tried is counted (NTFadeTried), and each one not fitted by
 * its reason (NTFadeWhy, states 0 to -4).
 */
function NellieTFade(ftT) {
    NTFadeFitted = 0;
    NTFadeLast = NaN;
    NTFadeTried++;
    selectImage(MTSeriesId);
    ftKey = "FluoroMAP.Background.Channel" + d2s(MITO_CHANNEL, 0);
    ftText = Property.get(ftKey);
    ftText = "" + ftText;
    ftVals = newArray(0);
    if (ftText != "") ftVals = split(ftText, ",");
    if (ftVals.length != ftT) {
        NTFadeWhy[4] = NTFadeWhy[4] + 1;
        return;
    }
    ftSlot = ActualChannel(MITO_CHANNEL);
    ftTrace = newArray(ftT);
    for (ft = 1; ft <= ftT; ft++) {
        //The outline first, then the plane: activating an entry may move the position
        run("Select None");
        Overlay.activateSelection(0);
        Stack.setPosition(ftSlot, 1, ft);
        ftMean = getValue("Mean");
        run("Select None");
        ftBgText = ftVals[ft - 1];
        ftBg = parseFloat(ftBgText);
        ftTrace[ft - 1] = ftMean - ftBg;
    }
    Stack.setPosition(1, 1, 1);
    run("Select None");
    ftFac = BleachFactors(ftTrace, MTClock);
    ftState = ftFac[ftT];
    if (ftState == 1) {
        NTFadeFitted = 1;
        NTFadeLast = ftFac[ftT - 1];
    } else {
        NTFadeWhy[0 - ftState] = NTFadeWhy[0 - ftState] + 1;
    }
}

//Why a series' fade was not fitted, in words: the block's BleachFactorWords, and -4 its own
function NellieTFadeWords(fwState) {
    if (fwState == -4) return "Not fitted - the series has no field background on each frame to subtract";
    fwOut = BleachFactorWords(fwState);
    return fwOut;
}

/* The end-of-run note when a series measured faded, "" when none did: how
 * many, and what it means for Nellie's readouts
 */
function NellieTFadeNote() {
    if (MitoMasksOnly == 1) return "";
    if (NTFadedSeries == 0) return "";
    fnVerb = " series measured faded";
    if (NTFadedSeries == 1) fnVerb = " series measured faded";
    fnOut = d2s(NTFadedSeries, 0) + " of " + d2s(MTDriftReg + MTDriftPart + MTDriftNot + MTDriftOff + MTDriftNone, 0) + fnVerb
        + " (Nellie_Fade_Fitted 1).\nNellie's threshold is set on each frame and does not drop evenly with the signal, so on a\n"
        + "fading series its count and shape readouts can change from brightness alone, by "
        + NELLIE_T_FADE_WORDS + ".\nRead any Change or Slope together with Nellie_Fade_Factor_Last.";
    return fnOut;
}

/* The end-of-run note on the motility readouts when a series measured was not
 * registered on every frame, "" when every one was or no motility readout is
 * ticked: a drifting stage adds its own motion to every pixel's
 */
function NellieTMotilityNote() {
    if (MitoMasksOnly == 1) return "";
    if (NellieTMotilityAny == 0) return "";
    mnLeft = MTDriftPart + MTDriftNot + MTDriftOff + MTDriftNone;
    if (mnLeft == 0) return "";
    mnOut = "The motility readouts are unreliable on " + d2s(mnLeft, 0) + " of " + d2s(mnLeft + MTDriftReg, 0)
        + " series, which were not drift corrected\n(Nellie_Frames_Registered 0). A drifting stage adds its own motion to every pixel's speed.";
    return mnOut;
}

/* THE COLUMNS, and the only place they exist, fixed before the first row:
 * Mitochondrial morphology T's (MitoTBuildColumns), each prefixed Nellie_, for
 * each readout in the catalogue's order, each part ticked, each summary ticked,
 * Nellie_ + ReadoutColumn(OverTimeColumn(column, k, frames), part):
 * Nellie_Ends_per_Mito_Length_Mean, Nellie_Mito_Count_Slope_per_min,
 * Nellie_Mito_Area_Mean_in_<Mask>_um2. Then the motility readouts, Total alone,
 * the same way from their stems (NellieTMotilityStem):
 * Nellie_Mito_Speed_Mean_um_per_s. Then, unticked and always written: the
 * frames measured, Nellie_Frame_Count and each part's
 * Nellie_Frame_Count_in_<Mask> where some readout is ticked for it; the fade,
 * Nellie_Fade_Fitted and Nellie_Fade_Factor_Last; and with a motility readout
 * ticked, Nellie_Frames_Registered. Beside each column what it holds: MTColRead
 * the readout (0 up Mitochondrial morphology's, -100 - k motility readout k, -1
 * a frame count, -2 fade fitted, -3 the fade's last factor, -4 registered),
 * MTColPart the part, MTColSum the summary. MTReadAny and NTMotAny say which
 * readouts are ticked anywhere, the ones the traces file carries.
 */
function NellieTBuildColumns() {
    MitoColNames = newArray(0);
    MTColRead = newArray(0);
    MTColPart = newArray(0);
    MTColSum = newArray(0);
    MTPartWant = newArray(3);
    MTReadAny = newArray(MeasCol.length);
    NTMotAny = newArray(MotCol.length);
    NellieTMotilityAny = 0;
    for (bcm = 0; bcm < MeasCol.length; bcm++) {
        for (bcp = 0; bcp < 3; bcp++) {
            bcOn = ReadoutPart(MeasOn[bcm], bcp);
            if (bcOn != 1) continue;
            MTPartWant[bcp] = 1;
            MTReadAny[bcm] = 1;
            for (bcs = 0; bcs < 8; bcs++) {
                bcsOn = ReadoutPart(OverTimeTick, bcs);
                if (bcsOn != 1) continue;
                bcStem = OverTimeColumn(MeasCol[bcm], bcs, FrameOrderOnly);
                bcCol = ReadoutColumn(bcStem, bcp);
                bcCol = NELLIE_PREFIX + bcCol;
                MitoColNames = Array.concat(MitoColNames, bcCol);
                MTColRead = Array.concat(MTColRead, bcm);
                MTColPart = Array.concat(MTColPart, bcp);
                MTColSum = Array.concat(MTColSum, bcs);
            }
        }
    }
    for (bcm = 0; bcm < MotCol.length; bcm++) {
        bcOn = ReadoutPart(MotOn[bcm], 0);
        if (bcOn != 1) continue;
        NTMotAny[bcm] = 1;
        NellieTMotilityAny = 1;
        bcMot = NellieTMotilityStem(bcm);
        for (bcs = 0; bcs < 8; bcs++) {
            bcsOn = ReadoutPart(OverTimeTick, bcs);
            if (bcsOn != 1) continue;
            bcCol = OverTimeColumn(bcMot, bcs, FrameOrderOnly);
            bcCol = NELLIE_PREFIX + bcCol;
            MitoColNames = Array.concat(MitoColNames, bcCol);
            MTColRead = Array.concat(MTColRead, -100 - bcm);
            MTColPart = Array.concat(MTColPart, 0);
            MTColSum = Array.concat(MTColSum, bcs);
        }
    }
    MitoColNames = Array.concat(MitoColNames, NELLIE_PREFIX + "Frame_Count");
    MTColRead = Array.concat(MTColRead, -1);
    MTColPart = Array.concat(MTColPart, 0);
    MTColSum = Array.concat(MTColSum, -1);
    for (bcp = 1; bcp < 3; bcp++) {
        if (MTPartWant[bcp] != 1) continue;
        bcCol = ReadoutColumn("Frame_Count", bcp);
        bcCol = NELLIE_PREFIX + bcCol;
        MitoColNames = Array.concat(MitoColNames, bcCol);
        MTColRead = Array.concat(MTColRead, -1);
        MTColPart = Array.concat(MTColPart, bcp);
        MTColSum = Array.concat(MTColSum, -1);
    }
    bcExtra = newArray("Fade_Fitted", "Fade_Factor_Last", "Frames_Registered");
    for (bce = 0; bce < 3; bce++) {
        if (bce == 2) {
            if (NellieTMotilityAny == 0) continue;
        }
        bcCol = NELLIE_PREFIX + bcExtra[bce];
        MitoColNames = Array.concat(MitoColNames, bcCol);
        MTColRead = Array.concat(MTColRead, -2 - bce);
        MTColPart = Array.concat(MTColPart, 0);
        MTColSum = Array.concat(MTColSum, -1);
    }
}

/* ONE ROW, the series just measured: for each column (NellieTBuildColumns)
 * its readout's frames in its part (MitoTTraceOf, NellieTMotionOf), summed up
 * as the block sums them (OverTimeValues: NaN frames left out, so a frame with
 * no value is never read as 0, and a count of 0 counts), or the frames
 * counted, the fade, and whether brDrift, the series' registration stamp, is
 * Registered. Text, "NA" where a summary has no value, as Mitochondrial
 * morphology writes its rows (MitoTNumber), into the rows FlushRows writes.
 */
function NellieTBuildRow(brDrift) {
    brLabel = MakeLabel(MITO_CHANNEL, 1, CleanName);
    RowLabels = Array.concat(RowLabels, brLabel);
    brDone = newArray(3 * MeasCol.length + MotCol.length);
    brSums = newArray((3 * MeasCol.length + MotCol.length) * 8);
    for (br = 0; br < MitoColNames.length; br++) {
        brRead = MTColRead[br];
        brPart = MTColPart[br];
        brText = "NA";
        if (brRead >= 0) {
            brSlot = brPart * MeasCol.length + brRead;
            if (brDone[brSlot] == 0) {
                brTrace = MitoTTraceOf(brPart, brRead);
                brEight = OverTimeValues(brTrace, MTClock, RateScale);
                for (brk = 0; brk < 8; brk++) brSums[brSlot * 8 + brk] = brEight[brk];
                brDone[brSlot] = 1;
            }
            brV = brSums[brSlot * 8 + MTColSum[br]];
            brText = MitoTNumber(brV);
        }
        if (brRead <= -100) {
            brM = -100 - brRead;
            brSlot = 3 * MeasCol.length + brM;
            if (brDone[brSlot] == 0) {
                brTrace = NellieTMotionOf(brM);
                brEight = OverTimeValues(brTrace, MTClock, RateScale);
                for (brk = 0; brk < 8; brk++) brSums[brSlot * 8 + brk] = brEight[brk];
                brDone[brSlot] = 1;
            }
            brV = brSums[brSlot * 8 + MTColSum[br]];
            brText = MitoTNumber(brV);
        }
        if (brRead == -1) brText = d2s(MTPartFrames[brPart], 0);
        if (brRead == -2) brText = d2s(NTFadeFitted, 0);
        if (brRead == -3) brText = MitoTNumber(NTFadeLast);
        if (brRead == -4) {
            brText = "0";
            if (brDrift == "Registered") brText = "1";
        }
        RowValues = Array.concat(RowValues, brText);
    }
    RowsWritten++;
}

/* THE CLOCK AND THE COLUMNS, settled once whichever way the sheet was
 * answered (NellieTSetupDialog, or a repeat, NellieTRepeatApply), as
 * Mitochondrial morphology T settles them (MitoTSettle): frame order or
 * seconds, the rate a slope is multiplied to (60 per minute, 1 per frame),
 * where the interval came from, the summaries (Mean and Slope when no sheet
 * asked) and the columns (NellieTBuildColumns)
 */
function NellieTSettle() {
    FrameOrderOnly = 0;
    if (ClockMode == CLOCK_FRAMES) FrameOrderOnly = 1;
    if (isNaN(FrameIntervalS)) FrameIntervalS = 1;
    if (FrameIntervalS <= 0) FrameIntervalS = 1;
    //A repeat is measured at the interval these series record
    if (RepeatRunT == 1) {
        if (FrameOrderOnly == 0) FrameIntervalS = RepeatFrameInterval(FrameIntervalS, 1 - MitoMasksOnly);
    }
    RateScale = 60;
    if (FrameOrderOnly == 1) RateScale = 1;
    IntervalSource = "Entered by hand";
    if (FrameOrderOnly == 1) IntervalSource = "Not used - reported in frame numbers";
    else {
        if (MetaFrameIntervalS > 0) {
            stRun = d2s(FrameIntervalS, 4);
            stMeta = d2s(MetaFrameIntervalS, 4);
            if (stRun == stMeta) IntervalSource = "Image metadata";
        }
    }
    if (OverTimeTick == "") OverTimeTick = "1,0,0,0,0,0,0,1";
    NellieTBuildColumns();
}

/* THE TIME TRACES FILE, only when the Output row asked for it: _Nellie T
 * Traces.csv beside the results, Label (the results row's), Frame from 1, the
 * clock (OverTimeClockHead: Time_s, or Time_frames), Region in a mask (Total,
 * In mask, Outside mask), then each readout ticked in any part under its own
 * name with the Nellie_ prefix, part-free, since Region says the part, then
 * each motility readout ticked, its stem's name. Never through an ImageJ
 * table: Table.set stops a headless run.
 */
function NellieTTraceHead() {
    thClock = OverTimeClockHead(FrameOrderOnly);
    thOut = "Label,Frame," + thClock;
    if (MeasureMask != "") thOut = thOut + ",Region";
    for (th = 0; th < MeasCol.length; th++) {
        if (MTReadAny[th] != 1) continue;
        thOut = thOut + "," + NELLIE_PREFIX + MeasCol[th];
    }
    for (th = 0; th < MotCol.length; th++) {
        if (NTMotAny[th] != 1) continue;
        thStem = NellieTMotilityStem(th);
        thOut = thOut + "," + NELLIE_PREFIX + thStem;
    }
    return thOut;
}

/* The series' frames: a row per part measured and frame, the whole
 * selection's frames first, then In mask's and Outside mask's, each value as
 * Mitochondrial morphology writes it on that frame, "NA" where a readout has
 * none or the frame was not measured; the motility on the Total rows alone
 * ("NA" on In and Outside, which it is not measured in). Written once a series
 * (ExtraFileRow).
 */
function NellieTWriteTraceRows() {
    if (NellieTracePath == "") return;
    wtLabel = MakeLabel(MITO_CHANNEL, 1, CleanName);
    wtLabel = CsvText(wtLabel);
    wtWords = newArray("Total", "In mask", "Outside mask");
    wtParts = 1;
    if (MeasureMask != "") wtParts = 3;
    wtRows = newArray(0);
    wtRowN = 0;
    for (wtp = 0; wtp < wtParts; wtp++) {
        wtRegion = "";
        if (MeasureMask != "") wtRegion = "," + wtWords[wtp];
        for (wt = 0; wt < MTFrameCount; wt++) {
            wtTime = MTClock[wt];
            wtLine = wtLabel + "," + d2s(wt + 1, 0) + "," + d2s(wtTime, 4) + wtRegion;
            for (wtr = 0; wtr < MeasCol.length; wtr++) {
                if (MTReadAny[wtr] != 1) continue;
                wtAt = MitoTTraceAt(wtp, wtr);
                wtLine = wtLine + "," + MTTrace[wtAt + wt];
            }
            for (wtr = 0; wtr < MotCol.length; wtr++) {
                if (NTMotAny[wtr] != 1) continue;
                wtText = "NA";
                if (wtp == 0) {
                    wtV = NTMotion[wtr * MTFrameCount + wt];
                    wtText = MitoTNumber(wtV);
                }
                wtLine = wtLine + "," + wtText;
            }
            wtRows[wtRowN] = wtLine;
            wtRowN++;
        }
    }
    //Each row a list element, joined once: a string added to row by row is copied whole at every add
    wtJoined = "";
    if (wtRowN > 0) wtJoined = String.join(Array.trim(wtRows, wtRowN), "\n");
    ExtraFileRow(NellieTracePath, wtJoined);
}

/* THE PER-OBJECT FILE'S HEADER: Mitochondrial morphology's (MitoObjectHeader:
 * Label, Object_Number, Part with a mask, then each readout an object has its
 * own value of) with the frame and its clock after the Label: Label, Frame,
 * Time_s or Time_frames (OverTimeClockHead). No motility column: the motility
 * is the outline's whole (NellieTMotilityMeasures), so no object has one.
 */
function NellieTObjectHeader() {
    ohHead = MitoObjectHeader();
    if (!startsWith(ohHead, "Label,")) exit("Mitochondrial morphology T (Nellie): the per-object header does not start with Label.\n \nThis is a bug in FluoroMAP, not in your settings.");
    ohClock = OverTimeClockHead(FrameOrderOnly);
    ohOut = "Label,Frame," + ohClock + substring(ohHead, 5);
    return ohOut;
}

/* Frame omT's per-object rows, which MitoWriteObjects wrote to a file of the
 * frame's own (NellieTFrameRows) as Mitochondrial morphology (Nellie) writes a
 * selection's, "Label,Object_Number,...", moved into the run's per-object file
 * with the frame and its time put in after the Label:
 * "Label,Frame,Time_s,Object_Number,...". The time is the frame's on the run's
 * clock (ClockAt: seconds from 0, or the frame counted from 0 in frame
 * numbers, as the traces file's). Object_Number is the frame's own label in
 * the saved mask (MitoMaskLabels numbers both alike), so the same number on
 * two frames is not the same mitochondrion. The Label went through CsvText,
 * so its first comma ends it, or its closing quote. One write a frame; a frame where nothing was
 * found wrote no rows and moves none.
 */
function NellieTObjectsMove(omT) {
    if (NellieTObjectPath == "") return;
    if (!File.exists(NellieTFrameRows)) return;
    omText = File.openAsString(NellieTFrameRows);
    omGone = File.delete(NellieTFrameRows);
    omLines = split(omText, "\n");
    omBlock = "";
    omTime = ClockAt(omT - 1);
    omFrame = d2s(omT, 0) + "," + d2s(omTime, 4);
    for (om = 0; om < omLines.length; om++) {
        omLine = replace(omLines[om], "\r", "");
        if (omLine == "") continue;
        omAt = indexOf(omLine, ",");
        //A Label holding a comma is in quotes, which end it (CsvText)
        if (startsWith(omLine, "\"")) omAt = indexOf(omLine, "\",") + 1;
        if (omAt < 0) exit("Mitochondrial morphology T (Nellie): a per-object row has no Label, on " + CleanName + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
        omOut = substring(omLine, 0, omAt) + "," + omFrame + substring(omLine, omAt);
        if (omBlock != "") omBlock = omBlock + "\n";
        omBlock = omBlock + omOut;
    }
    if (omBlock != "") ExtraFileRow(NellieTObjectPath, omBlock);
}

/* THIS RUN'S OWN FOLDER under ImageJ's temporary folder, made on first use and
 * named for the run's start, "FluoroMAP Nellie T <yyyymmdd-hhmmss-ms>/", so two
 * Fijis running at once never share one: each frame's per-object rows
 * (NellieTFrameRows) go there, and the run deletes it and nothing else
 * (NellieTRunClean)
 */
function NellieTRunFolder() {
    if (NellieTRunTemp != "") return NellieTRunTemp;
    getDateAndTime(rfYr, rfMo, rfDow, rfDy, rfHr, rfMi, rfSc, rfMs);
    rfStamp = "" + rfYr + IJ.pad(rfMo + 1, 2) + IJ.pad(rfDy, 2) + "-" + IJ.pad(rfHr, 2) + IJ.pad(rfMi, 2) + IJ.pad(rfSc, 2) + "-" + IJ.pad(rfMs, 3);
    rfDir = getDirectory("temp") + "FluoroMAP Nellie T " + rfStamp + "/";
    if (!File.exists(rfDir)) File.makeDirectory(rfDir);
    NellieTRunTemp = rfDir;
    return NellieTRunTemp;
}

//This run's folder deleted once the pass is done: its per-object rows file, then itself
function NellieTRunClean() {
    if (NellieTRunTemp == "") return;
    if (File.exists(NellieTFrameRows)) rcOk = File.delete(NellieTFrameRows);
    rcOk = File.delete(NellieTRunTemp);
}


// ============================================================================
//  The settings, the record and the repeat
// ============================================================================

/* THE SETTINGS FILE AND THE RECORD: the 2D routine's (WriteNellieSettings),
 * in the sheet's words, with what a time series adds: the summaries over time,
 * the clock and the interval, the motility and Nellie's tracking's own fixed
 * settings, the fade, whether the frames were registered, the frames measured
 * and not, and every count skipped. Labels carry no comma, which CsvText puts
 * in quotes. The record is Mitochondrial morphology T (Nellie)'s, its
 * repeat keys under NellieT. (NellieTRepeatSettings). The Measurement record
 * keeps arrays of its own, built below from the same values (guidelines, The
 * Measurement record).
 */
function WriteNellieTSettings() {
    wnTime = TimeStamp();
    wnTime = TimeShown(wnTime);
    wnKeys = newArray(0);
    wnVals = newArray(0);
    wnMask = MaskSetting();
    wnKeys = Array.concat(wnKeys, "Measured in mask");
    wnVals = Array.concat(wnVals, wnMask);
    //The Masks row (D8): one mask for every frame names the frames its means were taken over
    wnFixedFrames = FixedFramesText(FixedLow, FixedHigh);
    wnFixed = FixedMaskSetting(FixedMask, wnFixedFrames);
    wnKeys = Array.concat(wnKeys, "Masks");
    wnVals = Array.concat(wnVals, wnFixed);
    if (FixedMask == 1) {
        wnKeys = Array.concat(wnKeys, "Detection");
        wnVals = Array.concat(wnVals, "Nellie 1.0.4 finds the mitochondria once, on each series' mean over time, as Mitochondrial morphology (Nellie) does on a selection. Its filter's levels and its threshold are taken over the outline, and the labels are the same on every frame");
    }
    wnKeys = Array.concat(wnKeys, "Mitochondrial channel");
    wnVals = Array.concat(wnVals, "Channel " + d2s(MITO_CHANNEL, 0));
    wnMeas = "";
    wnPartNames = newArray("Total", "In mask", "Outside mask");
    for (wn = 0; wn < MeasCol.length; wn++) {
        wnOn = "";
        for (wnp = 0; wnp < 3; wnp++) {
            wnIs = ReadoutPart(MeasOn[wn], wnp);
            if (wnIs == 1) {
                if (wnOn != "") wnOn = wnOn + " / ";
                wnOn = wnOn + wnPartNames[wnp];
            }
        }
        if (wnOn == "") continue;
        wnItem = MeasLabel[wn];
        if (MeasureMask != "") wnItem = wnItem + " (" + wnOn + ")";
        wnMeas = wnMeas + "; " + wnItem;
    }
    for (wn = 0; wn < MotCol.length; wn++) {
        wnIs = ReadoutPart(MotOn[wn], 0);
        if (wnIs != 1) continue;
        wnItem = MotLabel[wn];
        if (MeasureMask != "") wnItem = wnItem + " (Total)";
        wnMeas = wnMeas + "; " + wnItem;
    }
    if (wnMeas != "") wnMeas = substring(wnMeas, 2);
    wnMeas = replace(wnMeas, "um" + fromCharCode(178), "um^2");
    wnRecMeas = wnMeas;
    if (MitoMasksOnly == 1) wnMeas = "None - Save masks only measured no readout and wrote no results file";
    wnKeys = Array.concat(wnKeys, "Measurements");
    wnVals = Array.concat(wnVals, wnMeas);
    wnOver = OverTimeSetting(OverTimeTick);
    if (MitoMasksOnly == 1) wnOver = "None - Save masks only";
    wnKeys = Array.concat(wnKeys, "Over time");
    wnVals = Array.concat(wnVals, wnOver);
    wnKeys = Array.concat(wnKeys, "Times and rates");
    wnVals = Array.concat(wnVals, ClockMode);
    wnIv = d2s(FrameIntervalS, 4) + " s - " + IntervalSource;
    if (FrameOrderOnly == 1) wnIv = IntervalSource;
    wnKeys = Array.concat(wnKeys, "Time between frames");
    wnVals = Array.concat(wnVals, wnIv);
    if (IntervalUnknownUnit != "") {
        wnKeys = Array.concat(wnKeys, "Time unit not recognized (read as seconds)");
        wnVals = Array.concat(wnVals, IntervalUnknownUnit);
    }
    wnOut = OutputSetting(MitoOutput);
    wnOut = replace(wnOut, ",", "");
    if (MitoOutput == "objects") wnOut = wnOut + " - " + RecordCount(MitoObjectRows, "row", "rows");
    if (MitoMasksOnly == 1) wnOut = "None - Save masks only";
    wnKeys = Array.concat(wnKeys, "Output");
    wnVals = Array.concat(wnVals, wnOut);
    if (MitoOutput == "objects") {
        wnKeys = Array.concat(wnKeys, "Per object");
        wnVals = Array.concat(wnVals, "Each mitochondrion Nellie found on each frame, measured over its own pixels inside the outline as in Mitochondrial morphology (Nellie). A row per mitochondrion per frame, with the frame and its time after the Label. Object_Number is its label on that frame in the saved mask, so the same number on two frames is not the same mitochondrion. Object tracking follows them from frame to frame. With a mask, its Part is In mask, Outside mask, or Both for one that the mask's edge crosses on that frame. There is no motility column, because the motility is measured over the whole outline");
    }
    if (MitoOutput == "traces") {
        wnKeys = Array.concat(wnKeys, "Time traces");
        wnVals = Array.concat(wnVals, "Every readout ticked in any part, on every frame, as Mitochondrial morphology saves it. A row per frame, and with a mask per part (Region). The motility is on the Total rows only");
    }
    wnFolder = MaskFolderName();
    wnSaved = d2s(MasksSaved, 0) + " " + MITO_MASK + " files, one per series, in " + wnFolder + "/Masks/" + MITO_MASK
        + "/. Each frame's mitochondria are labels, numbered frame by frame";
    if (FixedMask == 1) wnSaved = d2s(MasksSaved, 0) + " " + MITO_MASK + "_Fixed files, one per series, in " + wnFolder + "/Masks/" + MITO_MASK
        + "_Fixed/. One mask for every frame: the mitochondria Nellie found once on the series' mean over time, as labels numbered 1 to N, the same on every frame";
    wnKeys = Array.concat(wnKeys, "Masks saved");
    wnVals = Array.concat(wnVals, wnSaved);
    wnV = split(NellieVersions, "|");
    wnVer = "not started";
    wnLib = "";
    wnCpu = "";
    if (wnV.length >= 6) {
        wnVer = wnV[0];
        wnLib = "Python " + wnV[1] + " - numpy " + wnV[2] + " - scipy " + wnV[3] + " - scikit-image " + wnV[4];
        wnCpu = wnV[5];
    }
    wnKeys = Array.concat(wnKeys, "Nellie");
    wnVals = Array.concat(wnVals, "Nellie " + wnVer + " (commit d638a7c) through Appose - the pinned environment in Shared scripts/Nellie environment");
    wnKeys = Array.concat(wnKeys, "Nellie's libraries");
    wnVals = Array.concat(wnVals, wnLib);
    wnKeys = Array.concat(wnKeys, "Nellie ran on");
    wnVals = Array.concat(wnVals, wnCpu + " - the CPU always");
    wnKeys = Array.concat(wnKeys, "Nellie install");
    wnVals = Array.concat(wnVals, NellieInstalled);
    wnSteps = "Filter and Label only - Network and Markers and Hierarchy are not run - low memory off";
    if (NellieTMotilityAny == 1) wnSteps = "Filter and Label then Network and Markers and Hu-moment tracking and Hierarchy's voxel motility - nodes and adjacency maps skipped - voxel reassignment not run - low memory off";
    wnKeys = Array.concat(wnKeys, "Nellie's steps (fixed)");
    wnVals = Array.concat(wnVals, wnSteps);
    wnKeys = Array.concat(wnKeys, "Nellie's filter (fixed)");
    wnVals = Array.concat(wnVals, "multiscale modified Frangi on each frame over the selection's whole crop - radii 0.25 to 1.0 um - alpha^2 and beta^2 0.5 - Frobenius cut automatic divided by 2 - the 2D blob term on - image edges kept");
    wnKeys = Array.concat(wnKeys, "The filter's levels (fixed)");
    wnVals = Array.concat(wnVals, "Nellie's own rules on each frame taken over the outline's pixels only - gamma - the Frobenius norm's scale and its cut - the blob term's scale - the floor at the 1st percentile");
    wnKeys = Array.concat(wnKeys, "Nellie's objects (fixed)");
    wnVals = Array.concat(wnVals, "8-connected labels on each frame - holes not filled in 2D - a size gate of a 0.25 um radius disc - a 3x3 majority smoothing - no intensity floor");
    wnKeys = Array.concat(wnKeys, "The cut (fixed)");
    wnVals = Array.concat(wnVals, "Nellie's own rule on each frame - the lesser of triangle and Otsu on log10 of the filtered values above 0 at 256 bins - taken over the outline's pixels only");
    wnKeys = Array.concat(wnKeys, "At the outline (fixed)");
    wnVals = Array.concat(wnVals, "the filtered image is set to zero outside the outline after the filter and the threshold and before Nellie labels it, and the mask is then clipped to the outline on every frame");
    if (NellieTMotilityAny == 1) {
        wnTrack = d2s(maxOf(1.0 * FrameIntervalS, 0.5), 3);
        wnInterp = d2s(maxOf(0.5 * FrameIntervalS, 0.5), 3);
        if (FrameOrderOnly == 1) {
            wnTrack = "1.000";
            wnInterp = "0.500";
        }
        wnKeys = Array.concat(wnKeys, "Nellie's tracking (fixed)");
        wnVals = Array.concat(wnVals, "markers on the organelles inside the outline - matched frame to frame by Hu moments within " + wnTrack
            + " um (1 um/s times the interval and never under 0.5 um) - each pixel's velocity interpolated from the markers within "
            + wnInterp + " um (0.5 um/s times the interval and never under 0.5 um)");
        wnKeys = Array.concat(wnKeys, "Motility (fixed)");
        wnVals = Array.concat(wnVals, "per-pixel speed and acceleration from Nellie's Hierarchy, and speed, turning, accelerations and directionality relative to each branch's least-moving pixel. Each is averaged over the frame's organelles, as Nellie averages them over an image. The last frame has no speed, and the first and last frames have no acceleration. Nellie's angular velocity around the image's corner is left out. Measured over the whole outline only");
        wnMotClock = "seconds - per second";
        if (FrameOrderOnly == 1) wnMotClock = "frame numbers - Nellie tracks as if frames were 1 s apart, so every value is per frame";
        wnKeys = Array.concat(wnKeys, "Motility clock");
        wnVals = Array.concat(wnVals, wnMotClock);
    }
    wnKeys = Array.concat(wnKeys, "Measured with (fixed)");
    wnVals = Array.concat(wnVals, "Mitochondrial morphology's own functions (Analyze Particles, Skeletonize and Analyze Skeleton) on every frame, so every readout is defined as in Mitochondrial morphology");
    wnKeys = Array.concat(wnKeys, "Region measured (Measurement 1)");
    wnVals = Array.concat(wnVals, "Mitochondria inside the selection's fixed outline on every frame");
    wnIn = "Not measured in a mask";
    if (MeasureMask != "") wnIn = "Nellie's mitochondria are found over the whole selection on each frame, and their mask and skeleton are then clipped to the part of the selection inside "
        + MeasureMask + " on that frame and the part outside it. Each part is measured as a selection, so Selection_Area is its area. Each "
        + "of the frame's objects counts once in each part it reaches and keeps its whole shape. Free ends, junctions and branches are the whole skeleton's, counted where they lie, so the part's edge adds none. The motility is not measured in a mask";
    wnKeys = Array.concat(wnKeys, "In mask and Outside mask");
    wnVals = Array.concat(wnVals, wnIn);
    wnDrift = DriftSetting(MTDriftReg, MTDriftPart, MTDriftNot, MTDriftOff, MTDriftNone);
    wnKeys = Array.concat(wnKeys, "Frames registered");
    wnVals = Array.concat(wnVals, wnDrift);
    if (NellieTMotilityAny == 1) {
        wnKeys = Array.concat(wnKeys, "Nellie_Frames_Registered");
        wnVals = Array.concat(wnVals, "1 when the series was drift corrected. The motility readouts are unreliable on a row with 0, because a drifting stage adds its own motion to every pixel's speed");
    }
    wnFade = "Fitted on " + d2s(NTFadedSeries, 0) + " of " + d2s(NTFadeTried, 0) + " series";
    for (wnf = 0; wnf < 5; wnf++) {
        if (NTFadeWhy[wnf] == 0) continue;
        wnFw = NellieTFadeWords(0 - wnf);
        wnFade = wnFade + " - " + wnFw + " on " + d2s(NTFadeWhy[wnf], 0);
    }
    wnKeys = Array.concat(wnKeys, "Fade fitted on");
    wnVals = Array.concat(wnVals, wnFade);
    wnKeys = Array.concat(wnKeys, "Nellie_Fade_Fitted");
    wnVals = Array.concat(wnVals, "1 when an exponential fade fitted the mitochondrial channel's mean inside the outline, minus each frame's field background, within the same limits as in Timecourse. Nellie's threshold does not drop evenly with the signal, so a fading series' readouts can change from brightness alone by " + NELLIE_T_FADE_WORDS);
    wnKeys = Array.concat(wnKeys, "Nellie_Fade_Factor_Last");
    wnVals = Array.concat(wnVals, "the fitted fade on the last frame divided by the first. NA unless fitted");
    wnKeys = Array.concat(wnKeys, "Rows per selection");
    wnVals = Array.concat(wnVals, "one, with each readout's frames summarized over time");
    wnCols = "";
    if (MitoMasksOnly == 0) {
        for (wc = 0; wc < MitoColNames.length; wc++) {
            if (wc > 0) wnCols = wnCols + " ";
            wnCols = wnCols + MitoColNames[wc];
        }
    }
    if (wnCols == "") wnCols = "None";
    wnKeys = Array.concat(wnKeys, "Columns written");
    wnVals = Array.concat(wnVals, wnCols);
    wnKeys = Array.concat(wnKeys, "Nellie_Frame_Count");
    wnVals = Array.concat(wnVals, "the frames measured. Nellie_Frame_Count_in_<Mask> is the number of frames on which that part has pixels");
    if (NellieTMotilityAny == 1) {
        wnLost = d2s(NTMotFailed, 0);
        //The names one after another, " / " between them, no indent
        wnLostNames = replace(NTMotFailNames, "   ", "");
        wnLostNames = String.trim(wnLostNames);
        wnLostNames = replace(wnLostNames, "\n", " / ");
        if (NTMotFailed > 0) wnLost = wnLost + " - their motility readouts NA and every other readout measured - " + wnLostNames;
        wnKeys = Array.concat(wnKeys, "Series Nellie could not track");
        wnVals = Array.concat(wnVals, wnLost);
    }
    wnKeys = Array.concat(wnKeys, "Series where Nellie switched to low memory");
    wnVals = Array.concat(wnVals, d2s(NellieLowMemory, 0));
    wnKeys = Array.concat(wnKeys, "Pixels cleared outside the outline");
    wnVals = Array.concat(wnVals, d2s(NellieOutsidePx, 0) + " pixels on " + RecordCount(NellieOutsideSel, "frame", "frames"));
    wnKeys = Array.concat(wnKeys, "Pixel size");
    wnVals = Array.concat(wnVals, d2s(PixelSizeUm, 6) + " um/px");
    wnKeys = Array.concat(wnKeys, "Series opened");
    wnVals = Array.concat(wnVals, d2s(CellCount, 0));
    wnKeys = Array.concat(wnKeys, "Series skipped");
    wnVals = Array.concat(wnVals, d2s(SkipCount, 0));
    wnKeys = Array.concat(wnKeys, "Series skipped - no mask");
    wnVals = Array.concat(wnVals, d2s(NoMask, 0));
    wnKeys = Array.concat(wnKeys, "Series skipped - different frame interval");
    wnVals = Array.concat(wnVals, d2s(IntervalSkipped, 0));
    wnKeys = Array.concat(wnKeys, "Selections skipped - merged from separate files");
    wnVals = Array.concat(wnVals, d2s(MergedSkipped, 0));
    wnKeys = Array.concat(wnKeys, "Series masked");
    wnVals = Array.concat(wnVals, d2s(MasksSaved, 0));
    wnKeys = Array.concat(wnKeys, "Frames measured");
    wnVals = Array.concat(wnVals, d2s(MTFramesMeasured, 0));
    wnKeys = Array.concat(wnKeys, "Frames not measured");
    wnVals = Array.concat(wnVals, d2s(MTFrameFails, 0));
    wnKeys = Array.concat(wnKeys, "Rows written");
    wnVals = Array.concat(wnVals, d2s(RowsWritten, 0));
    wnKeys = Array.concat(wnKeys, "Seconds in Nellie");
    wnVals = Array.concat(wnVals, d2s(NellieSeconds, 1));
    wnKeys = Array.concat(wnKeys, "Cite");
    wnVals = Array.concat(wnVals, "Lefebvre AEYT et al. Nellie: automated organelle segmentation and tracking and hierarchical feature extraction in 2D/3D live-cell microscopy. Nat Methods 22:751 (2025)");
    wnKeys = Array.concat(wnKeys, "Run finished");
    wnVals = Array.concat(wnVals, wnTime);
    wnName = MeasureSettingsName();
    //One mask for every frame measures nothing: its settings go beside a
    //measuring run's, not over them, as its entry does (MeasureEntryName)
    if (FixedMask == 1) wnName = replace(wnName, " Settings.csv", "-Fixed Settings.csv");
    WriteSettingsCSV(wnName, wnKeys, wnVals);

    /* THE RECORD'S OWN ARRAYS (guidelines, The Measurement record), from the
     * values above: what the operator set, in the order the windows ask it -
     * the mask, then the sheet top to bottom: the Masks row, Output, the
     * channel, the readouts, Timing and Over time, then the button pressed,
     * then the pixel size prompt - each in its window's words and decimals,
     * "" for a field this run did not show, which WriteMeasurementEntry
     * leaves out. The time between frames only when it is not the one the
     * series record, and not in frame numbers, which use none. Save masks
     * only writes its button in place of the readouts, Output, Timing and
     * Over time; one mask for every frame measures nothing whichever button
     * was pressed, and its Masks line says so. Then the series measured and
     * each skip that is not 0, a skip counted once under its reason
     * (SkipCount holds the no-mask and frame interval skips too). Last, the
     * software Nellie ran in and what to cite, as the Segmentation record's
     * Cellpose section ends, none when Nellie never started. The CSV keeps
     * the rest, Nellie's settings among it.
     */
    wnRecMask = MaskRecord();
    wnRecFixed = FixedMaskSetting(FixedMask, "");
    wnRecPx = "";
    if (MitoPixelTyped == 1) {
        wnRecPlaces = ShownPlaces(PixelSizeUm, 4);
        wnRecPx = d2s(PixelSizeUm, wnRecPlaces) + " um/px";
    }
    wnRecOut = "";
    wnRecClock = "";
    wnRecIv = "";
    wnRecOver = "";
    wnRecOnly = "";
    if (MitoMasksOnly == 1) {
        wnRecMeas = "";
        if (FixedMask == 0) wnRecOnly = "Yes";
    } else {
        wnRecOut = OutputRecord(MitoOutput);
        wnRecClock = ClockMode;
        if (FrameOrderOnly == 0) {
            if (IntervalSource != "Image metadata") {
                wnRecIvPlaces = ShownPlaces(FrameIntervalS, 4);
                wnRecIv = d2s(FrameIntervalS, wnRecIvPlaces) + " s";
            }
        }
        wnRecOver = OverTimeRecord(OverTimeTick);
    }
    wnRecDone = CellCount - MergedSkipped - SkipCount;
    wnRecDoneText = d2s(wnRecDone, 0);
    wnRecOther = SkipCount - NoMask - IntervalSkipped;
    wnRecSkip = RecordIfAny(wnRecOther);
    wnRecNoMask = RecordIfAny(NoMask);
    wnRecRate = RecordIfAny(IntervalSkipped);
    wnRecMerged = RecordIfAny(MergedSkipped);
    wnRecFrames = RecordIfAny(MTFrameFails);
    //What Nellie ran in and what to cite, none when it never started
    wnRecSoft = "";
    wnRecCite = "";
    if (wnV.length >= 6) {
        wnRecSoft = "Nellie " + wnV[0] + ", Python " + wnV[1] + ", through Appose";
        wnRecCite = "Lefebvre et al. (2025) Nature Methods 22:751";
    }
    wnRecKeys = newArray("Measured in mask",
                         "Masks",
                         "Output",
                         "Mitochondrial channel",
                         "Measurements",
                         "Report times and rates in",
                         "Time between frames",
                         "Over time",
                         "Save masks only",
                         "Pixel size",
                         "Series measured",
                         "Series skipped - not measurable",
                         "Series skipped - no mask",
                         "Series skipped - different frame interval",
                         "Series skipped - merged from separate files",
                         "Frames not measured",
                         "Software",
                         "Cite");
    //Each readout by its name alone: its unit is its column's, and a bracket left is its parts
    wnRecMeas = replace(wnRecMeas, " \\((?!Total|In mask|Outside mask)[^()]*\\)", "");
    wnRecVals = newArray(wnRecMask,
                         wnRecFixed,
                         wnRecOut,
                         "Channel " + d2s(MITO_CHANNEL, 0),
                         wnRecMeas,
                         wnRecClock,
                         wnRecIv,
                         wnRecOver,
                         wnRecOnly,
                         wnRecPx,
                         wnRecDoneText,
                         wnRecSkip,
                         wnRecNoMask,
                         wnRecRate,
                         wnRecMerged,
                         wnRecFrames,
                         wnRecSoft,
                         wnRecCite);
    wnRepeat = NellieTRepeatSettings();
    WriteMeasurementEntry("Mitochondrial morphology T (Nellie)", wnRecKeys, wnRecVals, wnRepeat);
}

/* REPEAT ANALYSIS: what a later analysis repeats this run from, key=value
 * lines under NellieT.: the channel, the readouts ticked by column (a column's
 * boxes after a colon unless its Total alone), the motility readouts ticked,
 * the pixel size when it was typed, the mask, Save masks only, the output, the
 * summaries over time, the clock and the interval. Nellie has no setting.
 * NellieTRepeatApply reads every key back, and so does NellieTAppliedDefaults
 * for the sheet, so a key added here is added in both.
 */
function NellieTRepeatSettings() {
    nrsOut = "NellieT.Channel=" + d2s(MITO_CHANNEL, 0) + "\n";
    nrsMeas = "";
    for (nrsI = 0; nrsI < MeasCol.length; nrsI++) {
        nrsTicks = MeasOn[nrsI];
        if (nrsTicks == "0,0,0") continue;
        if (nrsMeas != "") nrsMeas = nrsMeas + ";";
        nrsMeas = nrsMeas + MeasCol[nrsI];
        if (nrsTicks != "1,0,0") nrsMeas = nrsMeas + ":" + nrsTicks;
    }
    nrsOut = nrsOut + "NellieT.Measures=" + nrsMeas + "\n";
    nrsMot = "";
    for (nrsI = 0; nrsI < MotCol.length; nrsI++) {
        nrsA = ReadoutPart(MotOn[nrsI], 0);
        if (nrsA != 1) continue;
        if (nrsMot != "") nrsMot = nrsMot + ";";
        nrsMot = nrsMot + MotCol[nrsI];
    }
    nrsOut = nrsOut + "NellieT.Motility=" + nrsMot + "\n";
    if (MitoPixelTyped == 1) nrsOut = nrsOut + "NellieT.PixelSizeUm=" + d2s(PixelSizeUm, 9) + "\n";
    nrsMask = MaskRepeatValue();
    nrsOut = nrsOut + "NellieT.Mask=" + nrsMask + "\n";
    if (MitoMasksOnly == 1) nrsOut = nrsOut + "NellieT.MasksOnly=1\n";
    //The Masks row (D8): fixed for one mask for every frame, frame for a mask for each frame
    nrsFixed = "frame";
    if (FixedMask == 1) nrsFixed = "fixed";
    nrsOut = nrsOut + "NellieT.Masks=" + nrsFixed + "\n";
    nrsOut = nrsOut + "NellieT.Output=" + MitoOutput + "\n";
    nrsOut = nrsOut + "NellieT.OverTime=" + OverTimeTick + "\n";
    nrsOut = nrsOut + "NellieT.Clock=" + ClockMode + "\n";
    nrsOut = nrsOut + "NellieT.IntervalS=" + d2s(FrameIntervalS, 9) + "\n";
    return nrsOut;
}

/* A repeat's settings, NellieTRepeatSettings' keys in analysis 1's
 * Measurement settings.txt, into the globals the sheet sets. 1 when they were
 * applied, and the main body opens no window; 0 when no repeat runs or
 * analysis 1 kept none for this routine. A repeat has no one to ask, so a
 * channel these series do not carry, a key missing, a value that will not
 * read, a column this version does not write, a stored summary that does not
 * read, a clock this routine does not offer or a time between frames not
 * above 0 stops the run, named. Called after BuildNellieTMeasures and
 * BuildTimecourseFileList, whose catalogues and channels it reads.
 */
function NellieTRepeatApply() {
    nraSource = RepeatValue("source");
    if (nraSource == "") return 0;
    nraLines = RepeatSettingsLines("Measurement settings.txt");
    nraV = GetStoredParameter(nraLines, "NellieT.Channel");
    if (nraV == "") return 0;
    MITO_CHANNEL = NellieTRepeatNumber(nraLines, "Channel");
    nraWhy = MitoRepeatChannelWhy(MITO_CHANNEL);
    if (nraWhy != "") exit(nraWhy);
    /* THE MASKS ROW (D8): one mask for every frame repeats as it ran, a Save
     * masks only run of the means that looks for no mask. An analysis made
     * before the row is a mask for each frame
     */
    FixedMask = 0;
    nraFixed = GetStoredParameter(nraLines, "NellieT.Masks");
    if (nraFixed == "fixed") FixedMask = 1;
    else {
        if (nraFixed != "") {
            if (nraFixed != "frame") exit("Repeat analysis: the first analysis's NellieT.Masks is \"" + nraFixed + "\",\n"
                + "which this program does not offer.");
        }
    }
    nraMask = GetStoredParameter(nraLines, "NellieT.Mask");
    if (FixedMask == 1) nraMask = "";
    MaskRepeatApply(nraMask);
    nraOnly = GetStoredParameter(nraLines, "NellieT.MasksOnly");
    if (FixedMask == 1) nraOnly = "1";
    if (nraOnly == "1") {
        MitoMasksOnly = 1;
        MeasureMask = "";
        MeasureMaskFrom = "";
    }
    nraV = GetStoredParameter(nraLines, "NellieT.Measures");
    nraAny = NellieTReadTicks(nraV, 0, MeasCol, MeasOn, 1);
    nraM = GetStoredParameter(nraLines, "NellieT.Motility");
    nraAny = nraAny + NellieTReadTicks(nraM, 0, MotCol, MotOn, 0);
    if (nraAny == 0) {
        if (MitoMasksOnly == 0) exit("Repeat analysis: the first analysis's NellieT.Measures and NellieT.Motility tick no readout\n"
            + "this version of Mitochondrial morphology T (Nellie) measures.");
    }
    nraV = GetStoredParameter(nraLines, "NellieT.PixelSizeUm");
    if (nraV != "") PixelSizeUm = NellieTRepeatNumber(nraLines, "PixelSizeUm");
    nraOut = GetStoredParameter(nraLines, "NellieT.Output");
    MitoOutput = NellieTRepeatReadOutput(nraOut, 0);
    if (MitoMasksOnly == 1) MitoOutput = "population";
    nraOver = NellieTRepeatText(nraLines, "OverTime");
    OverTimeTick = OverTimeRead(nraOver);
    if (OverTimeTick == "") exit("Repeat analysis: the first analysis's NellieT.OverTime is \"" + nraOver + "\",\n"
        + "which this program cannot read as summaries over time.");
    nraClock = NellieTRepeatText(nraLines, "Clock");
    ClockMode = "";
    if (nraClock == CLOCK_SECONDS) ClockMode = CLOCK_SECONDS;
    if (nraClock == CLOCK_FRAMES) ClockMode = CLOCK_FRAMES;
    if (ClockMode == "") exit("Repeat analysis: the first analysis's NellieT.Clock is \"" + nraClock + "\",\n"
        + "which this program does not offer.");
    FrameIntervalS = NellieTRepeatNumber(nraLines, "IntervalS");
    if (FrameIntervalS <= 0) exit("Repeat analysis: the first analysis's NellieT.IntervalS is " + d2s(FrameIntervalS, 4) + ",\n"
        + "and the time between frames must be above 0.");
    RepeatRunT = 1;
    return 1;
}

//One value of a repeat's settings, by its key under NellieT.; a key missing stops the run
function NellieTRepeatText(nrtLines, nrtKey) {
    nrtV = GetStoredParameter(nrtLines, "NellieT." + nrtKey);
    if (nrtV == "") exit("Repeat analysis: the first analysis's Measurement settings.txt has no\n"
        + "NellieT." + nrtKey + ", so Mitochondrial morphology T (Nellie) cannot repeat it.");
    return nrtV;
}

//The same, as a number; a value that is not one stops the run
function NellieTRepeatNumber(nrnLines, nrnKey) {
    nrnText = NellieTRepeatText(nrnLines, nrnKey);
    nrnV = parseFloat(nrnText);
    if (isNaN(nrnV)) exit("Repeat analysis: the first analysis's NellieT." + nrnKey + " is\n"
        + "\"" + nrnText + "\", which is not a number.");
    return nrnV;
}

/* NellieT.Output read back: Population for none written and for
 * "population", Per object for "objects", Time traces for "traces". Anything
 * else stops the run, naming it; lenient (nroLenient 1, for the sheet Apply
 * settings opens), it reads as Population instead.
 */
function NellieTRepeatReadOutput(nroText, nroLenient) {
    if (nroText == "") return "population";
    if (nroText == "population") return "population";
    if (nroText == "objects") return "objects";
    if (nroText == "traces") return "traces";
    if (nroLenient == 1) return "population";
    close("*");
    exit("Repeat analysis stopped in Mitochondrial morphology T (Nellie).\n \n"
        + "The analysis being repeated wrote its output as \"" + nroText + "\",\n"
        + "which this program cannot write.");
}

/* A stored list of readouts read back into a catalogue's boxes, rtOns of the
 * columns rtCols (both arrays, rtOns written in place): each entry a column,
 * alone for its Total box or, with rtParts 1, with ":a,b,c" for its three. A
 * column this version does not write stops the run, named; lenient
 * (rtLenient 1), it is left out. Without a mask in use, or with rtParts 0 (the
 * motility, the outline's whole), the mask boxes read 0. Returns how many
 * readouts it ticked.
 */
function NellieTReadTicks(rtText, rtLenient, rtCols, rtOns, rtParts) {
    for (rt = 0; rt < rtOns.length; rt++) rtOns[rt] = "0,0,0";
    rtAny = 0;
    rtNames = split(rtText, ";");
    for (rt = 0; rt < rtNames.length; rt++) {
        rtEntry = rtNames[rt];
        if (rtEntry == "") continue;
        rtName = rtEntry;
        rtTicks = "1,0,0";
        rtColon = indexOf(rtEntry, ":");
        if (rtColon >= 0) {
            rtName = substring(rtEntry, 0, rtColon);
            rtTicks = substring(rtEntry, rtColon + 1);
        }
        rtAt = -1;
        for (rtJ = 0; rtJ < rtCols.length; rtJ++) {
            if (rtCols[rtJ] == rtName) rtAt = rtJ;
        }
        if (rtAt < 0) {
            if (rtLenient == 1) continue;
            exit("Repeat analysis: the first analysis saved the column " + NELLIE_PREFIX + rtName + ",\n"
                + "which this version of Mitochondrial morphology T (Nellie) does not.");
        }
        rtA = ReadoutPart(rtTicks, 0);
        rtB = ReadoutPart(rtTicks, 1);
        rtC = ReadoutPart(rtTicks, 2);
        if (MeasureMask == "") {
            rtB = 0;
            rtC = 0;
        }
        if (rtParts == 0) {
            rtB = 0;
            rtC = 0;
        }
        rtOns[rtAt] = d2s(rtA, 0) + "," + d2s(rtB, 0) + "," + d2s(rtC, 0);
        if (rtA + rtB + rtC > 0) rtAny++;
    }
    return rtAny;
}

/* APPLY SETTINGS ONLY: analysis 1's answers, NellieTRepeatSettings' keys in
 * the Applied measurement settings.txt, as the values the sheet opens on, free
 * to change: the channel, the readouts, the motility, the pixel size, the
 * output, the summaries, the clock and the interval, each left as it was when
 * it does not read. NEVER A STOP. 1 when the file holds this routine's keys.
 */
function NellieTAppliedDefaults() {
    nadLines = AppliedSettingsLines();
    nadV = GetStoredParameter(nadLines, "NellieT.Channel");
    if (nadV == "") return 0;
    MitoAppliedLines = nadLines;
    MitoAppliedText = AppliedNote(nadLines);
    nadCh = parseFloat(nadV);
    if (!isNaN(nadCh)) {
        if (nadCh == round(nadCh)) {
            nadWhy = MitoRepeatChannelWhy(nadCh);
            if (nadWhy == "") MitoAppliedChannel = nadCh;
        }
    }
    nadV = GetStoredParameter(nadLines, "NellieT.Measures");
    nadM = GetStoredParameter(nadLines, "NellieT.Motility");
    nadAny = 0;
    if (nadV != "") nadAny = NellieTReadTicks(nadV, 1, MeasCol, MeasOn, 1);
    nadAnyM = NellieTReadTicks(nadM, 1, MotCol, MotOn, 0);
    if (nadAny + nadAnyM == 0) BuildNellieTMeasures();
    nadPx = NellieTAppliedNumber("PixelSizeUm", 0);
    if (nadPx > 0) MitoAppliedPixel = nadPx;
    nadOut = GetStoredParameter(nadLines, "NellieT.Output");
    MitoOutput = NellieTRepeatReadOutput(nadOut, 1);
    nadV = GetStoredParameter(nadLines, "NellieT.OverTime");
    nadOver = OverTimeRead(nadV);
    if (nadOver != "") OverTimeTick = nadOver;
    nadV = GetStoredParameter(nadLines, "NellieT.Clock");
    nadModes = newArray(CLOCK_SECONDS, CLOCK_FRAMES);
    nadClock = TimecourseAppliedChoice(nadV, nadModes, "");
    if (nadClock != "") ClockMode = nadClock;
    nadIv = NellieTAppliedNumber("IntervalS", -1);
    //Used only where these series record none
    if (MetaFrameIntervalS <= 0 && nadIv > 0) FrameIntervalS = nadIv;
    //The Masks row opens on the analysis' (D8)
    nadV = GetStoredParameter(nadLines, "NellieT.Masks");
    if (nadV == "fixed") AppliedFixed = 1;
    if (nadV == "frame") AppliedFixed = 0;
    return 1;
}

//One applied value by its key under NellieT., as a number; ntaElse when it is missing or does not read
function NellieTAppliedNumber(ntaKey, ntaElse) {
    ntaText = GetStoredParameter(MitoAppliedLines, "NellieT." + ntaKey);
    ntaNum = parseFloat(ntaText);
    if (isNaN(ntaNum)) return ntaElse;
    return ntaNum;
}


// ============================================================================
//  Mitochondrial morphology T's frame bookkeeping, hand-copied byte for byte
//  (verify.sh HAND_COPIES): change one there, change it here
// ============================================================================

//A frame of the series open now that could not be measured, counted with its first reason
function MitoTFrameFailed(ffT, ffWhy) {
    MTFramesFailed++;
    if (MTFailWhy == "") MTFailWhy = ffWhy;
    if (MTFailList != "") MTFailList = MTFailList + ", ";
    MTFailList = MTFailList + d2s(ffT, 0);
}

//The reason on the last line SkipCell wrote, its words after the name
function MitoTSkipWhy(swNames) {
    swAt = lastIndexOf(swNames, " - ");
    if (swAt < 0) return swNames;
    swOut = substring(swNames, swAt + 3);
    return swOut;
}

/* THE FRAME'S LABELS, where MitoPipeline saves a selection's mask
 * (MitoSaveMask): the finished mask "MitoMask" labelled by MitoMaskLabels,
 * the call MitoWriteObjects numbers its rows by, so label N on this frame is
 * this frame's Object_Number N, added into frame MitoTFrameAt of "MT labels",
 * which is 0 there: imageCalculator on the stack's current plane, exact on
 * 16-bit whole numbers. A frame with nothing found stays 0. "MitoMask" is
 * left current, as MitoSaveMask leaves it.
 */
function MitoTAddLabels() {
    mtaLab = MitoMaskLabels("MitoMask");
    if (mtaLab != "") {
        selectImage("MT labels");
        run("Select None");
        Stack.setPosition(1, 1, MitoTFrameAt);
        imageCalculator("Add", "MT labels", mtaLab);
        close(mtaLab);
    }
    selectImage("MitoMask");
}

/* Frame kT's values, as Mito morphology's row would hold them: every readout
 * of the catalogue in each part measured (the whole selection, and with a mask
 * In and Outside), MitoMeasureValues' own text ("NA" where a readout is
 * undefined), into MTTrace, a block of frames per part and readout
 * (MitoTTraceAt). MTPartFrames counts the frames each part held pixels on.
 */
function MitoTKeep(kT) {
    kParts = 1;
    if (MeasureMask != "") kParts = 3;
    for (kp = 0; kp < kParts; kp++) {
        kVals = MitoMeasureValues(kp);
        if (kVals.length != MeasCol.length)
            exit("Mitochondrial morphology T: " + d2s(kVals.length, 0) + " measurements for "
               + d2s(MeasCol.length, 0) + " columns. This is a bug in FluoroMAP, not in your settings.");
        for (km = 0; km < MeasCol.length; km++) {
            kAt = MitoTTraceAt(kp, km);
            MTTrace[kAt + kT - 1] = kVals[km];
        }
        if (PtEmpty[kp] == 0) MTPartFrames[kp] = MTPartFrames[kp] + 1;
    }
}

//Where part taP's readout taM starts in MTTrace
function MitoTTraceAt(taP, taM) {
    taOut = (taP * MeasCol.length + taM) * MTFrameCount;
    return taOut;
}

//Part toP's readout toM on every frame as numbers, NaN where a frame has none
function MitoTTraceOf(toP, toM) {
    toOut = newArray(MTFrameCount);
    toAt = MitoTTraceAt(toP, toM);
    for (to = 0; to < MTFrameCount; to++) {
        toText = "" + MTTrace[toAt + to];
        toOut[to] = parseFloat(toText);
    }
    return toOut;
}

//A summary as the results hold it: six decimals, "NA" for none, as Mito morphology writes an undefined readout
function MitoTNumber(mnV) {
    if (isNaN(mnV)) return "NA";
    mnOut = d2s(mnV, 6);
    return mnOut;
}

/* The first series acquired as one file, opened hidden: its frame interval
 * (MetaFrameIntervalS, Timecourse's SeriesIntervalS), which the sheet's
 * interval opens on, and in a repeat its pixel size (Mito morphology's
 * MitoPixelSize, as Mito morphology's repeat opens a cell for it).
 */
function MitoTPrime() {
    tpWas = is("Batch Mode");
    setBatchMode(true);
    close("*");
    tpAt = 0;
    for (tp = PathList.length - 1; tp >= 0; tp--) {
        if (SeriesMerged[tp] == 0) tpAt = tp;
    }
    open(PathList[tpAt]);
    rename("Original Image");
    MetaFrameIntervalS = SeriesIntervalS();
    if (MitoRepeat == 1) MitoPixelSize();
    close("*");
    if (!tpWas) setBatchMode(false);
}

/* ONE MASK FOR EVERY FRAME'S DRIFT WARNING, the
 * Masks row's red line (the block's FixedDriftAlert): of the fields whose
 * series this run would measure, how many are not drift-registered (the
 * block's DriftStateOf is not Registered). Every selection of a field carries
 * its field's stamp, which Duplicate carries, so one selection a field is
 * opened, hidden, and closed. A series Setup merged from separate files is
 * never measured here, and is not counted. Returns [not registered, fields].
 * Held identical in the five time-series thresholding programs (verify.sh's
 * shared_names): it reads only PathList, CondList, SeriesList and
 * SeriesMerged, Timecourse's walk's, which each carries.
 */
function FixedDriftSurvey() {
    fdsWas = is("Batch Mode");
    setBatchMode(true);
    fdsSeen = "|";
    fdsOff = 0;
    fdsAll = 0;
    for (fds = 0; fds < PathList.length; fds++) {
        if (SeriesMerged[fds] == 1) continue;
        fdsKey = CondList[fds] + "/" + SeriesList[fds] + "|";
        if (indexOf(fdsSeen, "|" + fdsKey) >= 0) continue;
        fdsSeen = fdsSeen + fdsKey;
        open(PathList[fds]);
        fdsId = getImageID();
        fdsState = DriftStateOf();
        selectImage(fdsId);
        close();
        fdsAll++;
        if (fdsState != "Registered") fdsOff++;
    }
    if (!fdsWas) setBatchMode(false);
    fdsOut = newArray(2);
    fdsOut[0] = fdsOff;
    fdsOut[1] = fdsAll;
    return fdsOut;
}


// =====================================================================
//               Copied from Timecourse, byte for byte
// =====================================================================
/* Timecourse's readers of applied and repeated choices, its walk of
 * Timecourse Selections/, its boundary record and merged series, its clock,
 * its guards on a series, its channel positions, its mask over frames and its
 * sheet rows: each a copy of Timecourse Measurement.ijm's as Dispersion T
 * carries it, comment head included, held identical by verify.sh. "This
 * routine" in their comments is Timecourse.
 */

/* An applied choice matched exactly (== ignores case) against what the window
 * offers, given back as the window's own words, and acFallback for anything it
 * does not offer. TimecourseRepeatReadChoice's match, which stops the run
 * instead.
 */
function TimecourseAppliedChoice(acText, acChoices, acFallback) {
	for (ac = 0; ac < acChoices.length; ac++) {
		acOne = acChoices[ac];
		if (lengthOf(acOne) != lengthOf(acText)) continue;
		if (startsWith(acText, acOne)) return acOne;
	}
	return acFallback;
}

//An applied number, NaN when the key is missing or does not read as one
function TimecourseAppliedNumber(tanLines, tanKey) {
	tanText = GetStoredParameter(tanLines, tanKey);
	tanV = parseFloat(tanText);
	return tanV;
}

/* A number of the analysis being repeated. One that does not read as a
 * number, a missing key included, stops the run, naming the key. Each
 * routine has its own copy.
 */
function TimecourseRepeatReadNumber(rdnLines, rdnKey) {
	rdnText = GetStoredParameter(rdnLines, rdnKey);
	rdnV = parseFloat(rdnText);
	if (isNaN(rdnV)) {
		close("*");
		exit("Repeat analysis stopped.\n \n"
			+ "The analysis being repeated records " + rdnKey + " as \"" + rdnText + "\",\n"
			+ "which this program cannot read.");
	}
	return rdnV;
}

/* A choice of the analysis being repeated, matched exactly (== ignores case)
 * against what the window offers, and given back as the window's own words.
 * A value it does not offer, a missing key included, stops the run, naming the
 * key and the value. Each routine has its own copy.
 */
function TimecourseRepeatReadChoice(rdoLines, rdoKey, rdoChoices) {
	rdoText = GetStoredParameter(rdoLines, rdoKey);
	for (rdo = 0; rdo < rdoChoices.length; rdo++) {
		rdoOne = rdoChoices[rdo];
		if (lengthOf(rdoOne) != lengthOf(rdoText)) continue;
		if (startsWith(rdoText, rdoOne)) return rdoOne;
	}
	close("*");
	exit("Repeat analysis stopped.\n \n"
		+ "The analysis being repeated records " + rdoKey + " as \"" + rdoText + "\",\n"
		+ "which this program does not offer.");
}



// =====================================================================
//               Copied from Timecourse, byte for byte
// =====================================================================
/* Timecourse's walk of Timecourse Selections/, its boundary record and merged
 * series, its clock, its guards on a series, its channel positions, its mask
 * over frames and its sheet rows: each a copy of Timecourse Measurement.ijm's,
 * comment head included, held identical by verify.sh. "This routine" in their
 * comments is Timecourse.
 */

/* The file walk. Mirrors the block's BuildFileList in every respect except the
 * folder it addresses, Timecourse Selections/, where both segmentation branches
 * save a crop that carries frames - one selection set per experiment, so there
 * is nothing to choose between. Both guards as there: IsReservedFolder so the
 * documentation tree is never read as a condition, and the selection filter,
 * which takes .zip and an older experiment's .tif (IsSelectionFile).
 *
 * NameList is built to exactly the shape MakeLabel expects downstream:
 * "<Condition> Selection <n> <source image>", with the condition's trailing
 * slash removed and the extension stripped by length (a regex ".zip" would eat
 * "Czip" from a name). Getting this wrong is not a crash - it is a CSV the app
 * rejects in full, because one malformed Label rejects every row.
 *
 * CondList and SeriesList are the boundary record's two key fields, taken here
 * where both are already in hand.
 */
function BuildTimecourseFileList() {
	PathList    = newArray(0);
	NameList    = newArray(0);
	CondList    = newArray(0);
	SeriesList  = newArray(0);

	//The results root's condition folders, as BuildFileList walks them
	btFolders = CleanFileList(ResultsPath);
	for (bt = 0; bt < btFolders.length; bt++) {
		if (!endsWith(btFolders[bt], "/")) continue;
		btSkip = IsReservedFolder(btFolders[bt]);
		if (btSkip) continue;

		btSource = ResultsPath + btFolders[bt] + "Timecourse Selections/";
		btHas = FolderHasSelections(btSource);
		if (!btHas) continue;

		btCond = replace(btFolders[bt], "/", "");
		btFiles = CleanFileList(btSource);
		for (bk = 0; bk < btFiles.length; bk++) {
			btIs = IsSelectionFile(btFiles[bk]);
			if (!btIs) continue;
			btBase = substring(btFiles[bk], 0, lengthOf(btFiles[bk]) - 4);
			//Assigned first: a string-returning call may not lead a
			//concatenation, and Array.concat's argument is not a safe place to
			//discover that. The crop is a .zip (an older experiment's a .tif),
			//its source a .tif: the boundary record names the series by the
			//TIFF Setup wrote, so the crop's name goes in with .tif in place of
			//its own extension, or no series would match and every segment
			//would read as having no record.
			btTifName = btBase + ".tif";
			btSeries = SeriesNameOf(btTifName);

			PathList    = Array.concat(PathList, btSource + btFiles[bk]);
			NameList    = Array.concat(NameList, btCond + " " + btBase);
			CondList    = Array.concat(CondList, btCond);
			SeriesList  = Array.concat(SeriesList, btSeries);
		}
	}

	//The channels the series carry, off the first one - see the block. The
	//block's BuildFileList calls it the same way, at the end of its walk.
	SurveyChannels();
}

/* The source image a crop came from, which is the boundary record's Series
 * field. Macro 3 saves "Selection <n> <source>.zip" and the source name carries
 * through every stage unchanged, so stripping the prefix from the crop's name
 * with .tif in place of its extension (BuildTimecourseFileList) recovers it
 * exactly.
 *
 * The pattern is anchored and requires digits, so a source image whose own name
 * begins "Selection " is not eaten. Returns the name unchanged when there is no
 * prefix, which is what a hand-populated folder would look like.
 */
function SeriesNameOf(fileName) {
	snOut = replace(fileName, "^Selection [0-9]+ ", "");
	return snOut;
}

/* Which series Setup merged from separate files, and where each acquisition
 * sits in them, written by Setup's series step. A series acquired as one file
 * has no row at all, which is not an error but the other supported case.
 *
 * READ, NEVER RE-DERIVED. The frame ranges are a property of how the stack was
 * built and are not recoverable from the pixels.
 *
 * A SERIES LISTED TWICE. Setup's series step starts the file again at every
 * join, but Timecourse assembly as its own program appended, so an experiment
 * it joined twice holds two full sets of rows for the same series under one
 * valid header - the misaligned-data failure with no error attached to it.
 * Every block written starts its first source file at frame 1, so a StartFrame
 * of 1 for a series already held means a later run rewrote it: the accumulated
 * rows for that series are DISCARDED and started again. The last block wins,
 * which is the only reading that matches what is actually on disk.
 *
 * Columns are read BY POSITION against the header this pipeline writes. A
 * header that does not match stops the run: read as no record, every merged
 * series would be measured as acquired in one file, against a clock it does
 * not have.
 */
function LoadBoundaryManifest() {
	BmCond   = newArray(0);
	BmSeries = newArray(0);
	BmStart  = newArray(0);
	BmEnd    = newArray(0);
	BmLoaded = 0;
	BmRewrites = 0;

	//Setup's series step files it through DocFile; this family reaches the same
	//folder through MeasurementDocFolder, and never through DocFile
	lbPath = MeasurementDocFolder();
	lbPath = lbPath + "Manifests/Timecourse boundaries manifest.csv";
	if (!File.exists(lbPath)) return;
	lbLines = split(File.openAsString(lbPath), "\n");
	if (lbLines.length < 2) return;
	lbHead = replace(lbLines[0], "\r", "");
	if (lbHead != "Condition,Series,SourceFile,StartFrame,EndFrame,Frames,SortKey,GapToPrevious") {
		close("*");
		exit("Measurement stopped.\n \n"
			+ "The record of how your series were merged has column headings this\n"
			+ "program does not recognize, so it cannot tell which series were merged.\n \n"
			+ "Run Setup again on this experiment, and then the steps after it.");
	}

	for (lb = 1; lb < lbLines.length; lb++) {
		lbOne = replace(lbLines[lb], "\r", "");
		if (lbOne == "") continue;
		lbCells = split(lbOne, ",");
		if (lbCells.length < 7) continue;
		lbStart = parseInt(lbCells[3], 10);
		lbEnd   = parseInt(lbCells[4], 10);
		if (isNaN(lbStart)) continue;
		if (isNaN(lbEnd)) continue;

		//A restart for a series already held means a later run rewrote it.
		//Everything accumulated for that series goes, and this row begins again.
		if (lbStart == 1) DropSeriesRows(lbCells[0], lbCells[1]);

		BmCond   = Array.concat(BmCond, lbCells[0]);
		BmSeries = Array.concat(BmSeries, lbCells[1]);
		BmStart  = Array.concat(BmStart, lbStart);
		BmEnd    = Array.concat(BmEnd, lbEnd);
	}
	if (BmCond.length > 0) BmLoaded = 1;
	if (BmRewrites > 0) {
		AddCompletionNote("" + RecordCount(BmRewrites, "series is", "series are") + " listed more than once in the record of how series\n"
			+ "were joined, which happens when an older version joined the experiment\n"
			+ "twice. The most recent entry was used for each.");
	}
}

/* Removes every accumulated row for one series. Rebuilds the arrays rather than
 * splicing: there is no element removal in this language, and a loop that
 * removed while iterating forward by index would skip elements.
 */
function DropSeriesRows(condName, seriesName) {
	dsHit = 0;
	dsCond   = newArray(0);
	dsSeries = newArray(0);
	dsStart  = newArray(0);
	dsEnd    = newArray(0);
	for (ds = 0; ds < BmCond.length; ds++) {
		dsDrop = 0;
		if (BmCond[ds] == condName) {
			if (BmSeries[ds] == seriesName) dsDrop = 1;
		}
		if (dsDrop == 1) {
			dsHit = 1;
			continue;
		}
		dsCond   = Array.concat(dsCond, BmCond[ds]);
		dsSeries = Array.concat(dsSeries, BmSeries[ds]);
		dsStart  = Array.concat(dsStart, BmStart[ds]);
		dsEnd    = Array.concat(dsEnd, BmEnd[ds]);
	}
	if (dsHit == 0) return;
	BmCond   = dsCond;
	BmSeries = dsSeries;
	BmStart  = dsStart;
	BmEnd    = dsEnd;
	BmRewrites++;
}

/* The clock at one zero-based frame, in whichever unit this run is measured in:
 * frame x interval in seconds mode, the frame index in frame-order mode.
 */
function ClockAt(frameIndex) {
	if (FrameOrderOnly == 1) return frameIndex;
	caT = frameIndex * FrameIntervalS;
	return caT;
}

/* Which of the listed series were merged: a series the record holds. Sets the
 * counts both the windows and the notes say, by selection and by series, and
 * each merged series once with its number of acquisitions.
 */
function ClassifySeries() {
	SeriesMerged = newArray(PathList.length);
	MergedSeriesCond = newArray(0);
	MergedSeriesName = newArray(0);
	MergedSeriesAcq = newArray(0);
	NativeSelections = 0;
	MergedSelections = 0;
	NativeSeriesCount = 0;
	MergedSeriesCount = 0;
	MergedLongest = 0;
	csSeen = "|";
	for (cs = 0; cs < PathList.length; cs++) {
		csN = RecordAcquisitions(CondList[cs], SeriesList[cs]);
		csKey = CondList[cs] + "/" + SeriesList[cs] + "|";
		csFind = "|" + csKey;
		csNew = 0;
		if (indexOf(csSeen, csFind) < 0) {
			csNew = 1;
			csSeen = csSeen + csKey;
		}
		if (csN == 0) {
			NativeSelections++;
			if (csNew == 1) NativeSeriesCount++;
			continue;
		}
		SeriesMerged[cs] = 1;
		MergedSelections++;
		if (csNew == 1) {
			MergedSeriesCount++;
			MergedSeriesCond = Array.concat(MergedSeriesCond, CondList[cs]);
			MergedSeriesName = Array.concat(MergedSeriesName, SeriesList[cs]);
			MergedSeriesAcq = Array.concat(MergedSeriesAcq, csN);
			if (csN > MergedLongest) MergedLongest = csN;
		}
	}
}

/* How many acquisitions the record lists for one series, 0 for one it does not
 * hold. The record holds its names through CsvSafe (Setup's series step writes
 * them so), so the names are compared in that form, as both macro 3s compare
 * them: compared raw, a comma in a name would never match, and a merged series
 * would be measured as acquired in one file.
 */
function RecordAcquisitions(raCond, raSeries) {
	if (BmLoaded != 1) return 0;
	raC = CsvSafe(raCond);
	raS = CsvSafe(raSeries);
	raN = 0;
	for (ra = 0; ra < BmCond.length; ra++) {
		if (BmCond[ra] != raC) continue;
		if (BmSeries[ra] != raS) continue;
		raN++;
	}
	return raN;
}

/* One series opened before any dialog, so they can SHOW what the data reports
 * rather than asking for it blind.
 *
 * Two things come out of it and both become prefills the operator can overrule:
 * the frame interval the acquisition recorded, and the pixel size. Resolving
 * them here rather than mid-run also keeps the pixel-size prompt - which fires
 * only on an uncalibrated image - out of the middle of an unattended pass.
 */
/* The current series' own frame interval in seconds, 0 when it records none.
 * Guarded on the stack: Stack functions want a stack, and this folder is only
 * supposed to hold series - but this routine is the first thing an operator can
 * point at a folder they populated by hand. A time unit SecondsPerTimeUnit does
 * not know is read as seconds and named in the settings file.
 */
function SeriesIntervalS() {
	siV = 0;
	if (nSlices > 1) siV = Stack.getFrameInterval();
	if (isNaN(siV)) siV = 0;
	if (siV <= 0) return 0;
	Stack.getUnits(siUx, siUy, siUz, siUt, siUv);
	siPer = SecondsPerTimeUnit(siUt);
	if (isNaN(siPer)) {
		siPer = 1;
		IntervalUnknownUnit = siUt;
	}
	siS = siV * siPer;
	return siS;
}

/* Seconds in one of a file's time units, NaN for a unit not known here. "" is
 * ImageJ's default unit, the second. Matched in lower case, the way Bio-Formats
 * and ImageJ spell them.
 */
function SecondsPerTimeUnit(unit) {
	spU = toLowerCase(unit);
	if (spU == "") return 1;
	if (spU == "s") return 1;
	if (spU == "sec") return 1;
	if (spU == "secs") return 1;
	if (spU == "second") return 1;
	if (spU == "seconds") return 1;
	if (spU == "ms") return 0.001;
	if (spU == "msec") return 0.001;
	if (spU == "millisecond") return 0.001;
	if (spU == "milliseconds") return 0.001;
	if (spU == "us") return 0.000001;
	if (spU == fromCharCode(181) + "s") return 0.000001;
	if (spU == "usec") return 0.000001;
	if (spU == "min") return 60;
	if (spU == "mins") return 60;
	if (spU == "minute") return 60;
	if (spU == "minutes") return 60;
	if (spU == "h") return 3600;
	if (spU == "hr") return 3600;
	if (spU == "hour") return 3600;
	if (spU == "hours") return 3600;
	return NaN;
}

/* 1 when the series open now is one this routine can read, as either kind, and
 * 0 having skipped it by name.
 *
 * The guards this routine cannot inherit. OpenImage in the shared block refuses
 * any z or t axis outright, which is right for the other seven routines and
 * wrong here - so this path opens its own file and asserts what it actually
 * needs instead.
 */
function SeriesUsable() {
	getDimensions(moW, moH, moC, moZ, moT);
	if (moZ > 1) {
		SkipCell("has " + d2s(moZ, 0) + " z slices, and this program reads flat time series");
		return 0;
	}
	if (moT < 2) {
		SkipCell("holds one frame only, so there is no time course in it");
		return 0;
	}
	//Index 0 is the projection outline and is the only entry this routine reads.
	//A crop with no overlay at all was not written by macro 3.
	if (Overlay.size < 1) {
		SkipCell("has no outline saved with it");
		return 0;
	}

	/* Every series must carry the channels the first did - see
	 * CellChannelSignature in the block. Skipped rather than exited, which is
	 * how this routine treats every crop that is not what macro 3 writes.
	 */
	moSig = CellChannelSignature();
	if (moSig != ChannelSignature) {
		moHave = ChannelSignatureText(moSig);
		moWant = ChannelSignatureText(ChannelSignature);
		moWhy = "has " + moHave + ", and the first series has " + moWant;
		SkipCell(moWhy);
		return 0;
	}
	/* And the same object as the first, as OpenImage holds every other
	 * routine's selections: the rows carry the first one's object in their
	 * Object column (WriteResultsCSV), so a series of nuclei among cells would
	 * be written as a cell. One experiment saves one set, so a mismatch means
	 * selections copied in by hand. Skipped by name, like every series here
	 * that is not what the first one is.
	 */
	moObj = Property.get("FluoroMAP.Object");
	if (moObj != RunObject) {
		moHaveO = ObjectLabelOf(moObj);
		moWantO = ObjectLabelOf(RunObject);
		moWhy = "its object is " + moHaveO + ", and the first series' is " + moWantO;
		SkipCell(moWhy);
		return 0;
	}
	moSet = Property.get("FluoroMAP.SelectionSet");
	if (moSet != RunSet) {
		SkipCell("its selection set differs from the first series' set");
		return 0;
	}
	return 1;
}

/* channelPosition, built here rather than by the block.
 *
 * The measurement block builds this mapping inside OpenImage, and OpenImage is
 * the one block function this routine cannot use, because it refuses any image
 * carrying a time axis. So the same loop lives here.
 *
 * BOUNDED ON THE CHANNEL AXIS, never on nSlices. nSlices is c*z*t, and
 * Stack.setChannel past the channel count CLAMPS silently rather than throwing
 * [TESTED] - so an nSlices bound would re-read the last channel on
 * every extra iteration and leave it mapped to nSlices, with every earlier
 * channel still correct. On a crop that is c*t planes deep, that is the whole
 * failure this routine would otherwise walk into.
 *
 * No stamping. A file that carries no labels was not written by this pipeline,
 * and guessing that slice c is channel c is exactly the assumption that breaks
 * once a channel has been excluded.
 */
function BuildTimecourseChannelPositions(nChannels) {
	channelPosition = newArray(ChannelsDetected);
	for (bc = 1; bc <= nChannels; bc++) {
		if (nChannels > 1) Stack.setPosition(bc, 1, 1);
		bcLabel = getMetadata("Label");
		for (bj = 0; bj < ChannelsDetected; bj++) {
			//Exact match, never a prefix: Bio-Formats writes its own slice
			//labels, so a prefix test would accept something this pipeline did
			//not write
			bcWant = "Channel" + d2s(bj + 1, 0);
			if (bcLabel == bcWant) channelPosition[bj] = bc;
		}
	}
	if (nChannels > 1) Stack.setPosition(1, 1, 1);
}

/* The run's mask for selection ormIndex: 0 when the run measures in none; 1
 * when it is open as "Selection Mask", holding a plane per frame of the
 * selection's; -1, the selection skipped by name and counted (NoMask), when it
 * is not saved or does not fit (the block's OpenSelectionMask; Skips rather
 * than substitutes). With it open, the overlay keeps its outline alone: the
 * per-frame outlines past entry 0 are never read here (the header), and the
 * block finds its regions by walking the overlay on every frame.
 */
function OpenRunMask(ormIndex) {
	if (MeasureMask == "") return 0;
	ormHas = OpenSelectionMask(MeasureMaskFrom, MeasureMask, ormIndex, "Selection Mask");
	if (ormHas == 0) {
		NoMask++;
		SkipCell("has no " + MeasureMask + " saved, or has one that does not fit it");
		return -1;
	}
	selectImage("Original Image");
	run("Select None");
	for (orm = Overlay.size - 1; orm >= 1; orm--) Overlay.removeSelection(orm);
	return 1;
}

//How many frames part pfPart has a pixel on
function PartFramesWith(pfPart) {
	pfOut = 0;
	pfAt = (pfPart - 1) * PartFrameCount;
	for (pfw = 0; pfw < PartFrameCount; pfw++) {
		if (PartPixels[pfAt + pfw] > 0) pfOut++;
	}
	return pfOut;
}

/* The index of a choice in the list a sheet row is built from, 0 when the list
 * does not hold it. Matched exactly: == between strings ignores case.
 */
function TcSheetIndexOf(siList, siValue) {
	for (si = 0; si < siList.length; si++) {
		siOne = siList[si];
		if (lengthOf(siOne) != lengthOf(siValue)) continue;
		if (startsWith(siOne, siValue)) return si;
	}
	return 0;
}

/* A choice row's answer as an index into its list: the answer's key=<index>,
 * or sirKeep when it is missing or out of range (a harness's answer can be).
 */
function TcSheetIndexRead(sirLines, sirKey, sirCount, sirKeep) {
	sirText = GetStoredParameter(sirLines, sirKey);
	sirAt = parseInt(sirText, 10);
	if (isNaN(sirAt)) return sirKeep;
	if (sirAt < 0) return sirKeep;
	if (sirAt >= sirCount) return sirKeep;
	return sirAt;
}

/* A number row, as spec text: its key, head, the text it opens on, one unit
 * shown as a word, and its sentence.
 */
function TcSheetNumberRow(snrKey, snrHead, snrValue, snrUnit, snrText) {
	snrOut = "{ key: " + EndOfRunQuote(snrKey) + ", kind: 'number', head: " + EndOfRunQuote(snrHead)
		+ ", value: " + EndOfRunQuote(snrValue) + ", units: [" + EndOfRunQuote(snrUnit) + "]"
		+ ", text: " + EndOfRunQuote(snrText) + " }";
	return snrOut;
}

/* A choice drawn as a row of buttons, one chosen, as spec text: a sentence per
 * button (sbrTexts, in item order) and sbrText under them all where there is
 * one.
 */
function TcSheetListRow(sbrKey, sbrHead, sbrItems, sbrIndex, sbrTexts, sbrText) {
	sbrI = "";
	sbrT = "";
	for (sbr = 0; sbr < sbrItems.length; sbr++) {
		if (sbr > 0) {
			sbrI = sbrI + ", ";
			sbrT = sbrT + ", ";
		}
		sbrOne = sbrItems[sbr];
		sbrI = sbrI + EndOfRunQuote(sbrOne);
		sbrOne = "";
		if (sbr < sbrTexts.length) sbrOne = sbrTexts[sbr];
		if (sbrText != "") {
			if (sbrOne != "") sbrOne = sbrText + " " + sbrOne;
			else sbrOne = sbrText;
		}
		sbrT = sbrT + EndOfRunQuote(sbrOne);
	}
	sbrOut = "{ key: " + EndOfRunQuote(sbrKey) + ", kind: 'buttons', head: " + EndOfRunQuote(sbrHead)
		+ ", items: [" + sbrI + "], index: " + d2s(sbrIndex, 0) + ", texts: [" + sbrT + "] }";
	return sbrOut;
}

/* The same for a two-way choice whose two sentences are given apart */
function TcSheetButtonsRow(sbwKey, sbwHead, sbwItems, sbwIndex, sbwTextA, sbwTextB, sbwText) {
	sbwTexts = newArray(sbwTextA, sbwTextB);
	sbwOut = TcSheetListRow(sbwKey, sbwHead, sbwItems, sbwIndex, sbwTexts, sbwText);
	return sbwOut;
}

/////////////////////////// initialize variables ////////////////////////////
var FilePath
var DocPath
var ResultsPath
var StoredParameters
var ChannelsDetected
var ChannelUsed
var ChannelSignature

var PathList
var NameList
//What the first selection says it is and how it was made, set by SurveyChannels.
//Initialised to "": a bare var reads as the number 0
var RunObject = ""
var RunOutline = ""
var RunSet = ""
var RunSetNote = ""
var CleanName
var VisIndex
var channelPosition
var PixelSizeUm

//Written by BuildHistogram in the shared block. Declared var at file
//scope because a function that writes an enclosing-scope scalar silently
//creates a function-local instead - no error, no effect.
var HistBins
var HistCounts

var Checkpoint
var CheckpointChoices
var ImageNav
var MeasureCheckpoint
var PaneRightX = 0
var MainWindowW = 0
var MainWindowH = 0

//Read by the block's WriteResultsCSV and written by AddCompletionNote.
//Initialised to "" rather than left bare: an uninitialised var reads as the
//number 0, so the block's emptiness test would compare 0 against a string.
var CompletionNotes = ""
//The field background, read by the block - see its field background section
var RunHasBackground = 0
var SubtractFieldBackground = 0
var CellBackgroundText
var CellBackgroundWidthText
var CellBackgroundFrames = 1
var BackgroundFlaggedFields = ""

var CellCount
var NoOutline
var RowsWritten

var MitoColNames
var RowLabels
var RowValues

/* ONE MASK FOR EVERY FRAME (D8), the sheet's Masks row: FixedMask 1 when Nellie
 * finds the mitochondria once on each series' mean over time and they are
 * saved as Nellie_Mitochondrial_Mask_Fixed with every frame, the run measuring
 * nothing (NellieTFixed); FixedAlert the row's drift warning
 * (FixedDriftSurvey); FixedLow and FixedHigh the fewest and most frames a mean
 * was taken over; AppliedFixed the row as Repeat analysis applied it, -1 for
 * none
 */
var FixedMask = 0
var FixedAlert = ""
var FixedLow = 0
var FixedHigh = 0
var AppliedFixed = -1
//The program's name, which its folder and files are named from (the
//measurement block's MeasureFolderName)
var MeasureName = "Nellie T";
//The mask the run measures in and its folder, "" for none (AskMaskUse)
var MeasureMask = ""
var MeasureMaskFrom = ""
//1 when ZIPs open through the compiled ZIP opener, 0 when through open(), -1 until
//the block's OpenZipPlain reads which once a run (ZipOpenerFound)
var ZipOpenerOn = -1;
//The mask this routine saves for every selection it measures (MitoSaveMask)
var MITO_MASK = "Nellie_Mitochondrial_Mask";
//Expanded measurements' second button, and 1 once it was pressed or a repeat
//repeats a run that pressed it: masks saved, nothing measured
var MITO_MASKS_ONLY = "Save masks only";
var MitoMasksOnly = 0;
//The measurement pass's selection, its place in PathList, for its mask; -1 elsewhere
var MitoMeasureIndex = -1;
//1 while the selection measured has its mask open as "Selection Mask"
var MitoCellMask = 0;
//Selections skipped because their mask is not saved, and their names, capped at twelve
var NoMask = 0;
var MaskSkipNames = "";
//Masks saved, and any the block could not save, with the first one's name
var MasksSaved = 0;
//Earlier runs' masks deleted where this run saves none (DropOldMask)
var MasksDropped = 0
var MaskSaveFails = 0;
var MaskSaveFailName = "";
//Skeleton pixels in neither the In nor the Outside region over the run: 0
var MitoRegionStray = 0;
/* Each part's totals for MitoMeasureValues, indexed 0 the whole selection, 1
 * inside the mask, 2 outside it (MitoPartStore, MitoRegionMeasure), and 3 one
 * mitochondrion of the per-object file (MitoWriteObjects): empty (no pixels),
 * the region's area, the mitochondria's area, the skeleton's length, free
 * ends, junctions, branches, objects, and the means: ellipse aspect ratio,
 * form factor, solidity, width, branch aspect ratio, tortuosity and branch
 * length tip to tip
 */
var PtEmpty = newArray(1, 1, 1, 1);
var PtSel = newArray(4);
var PtMito = newArray(4);
var PtLen = newArray(4);
var PtEnds = newArray(4);
var PtJunc = newArray(4);
var PtBranch = newArray(4);
var PtObj = newArray(4);
var PtAR = newArray(4);
var PtFF = newArray(4);
var PtSol = newArray(4);
var PtWidth = newArray(4);
var PtBAR = newArray(4);
var PtTort = newArray(4);
var PtBLen = newArray(4);
/* WHAT THE RUN WRITES: "population", the results file
 * alone, or "objects", Per object, the results and beside them a row per
 * mitochondrion (the block's OutputRow and OutputChoice, Expanded
 * measurements' first row). MitoObjectPath is the per-object file while the
 * pass writes it, "" otherwise (ExtraFileStart), MitoObjectRows its rows,
 * MitoObjectStray the skeleton pixels it found in no object over the run: 0.
 */
var MitoOutput = "population";
var MitoObjectPath = "";
var MitoObjectRows = 0;
var MitoObjectStray = 0;

// ===== Mitochondrial morphology T (Nellie): the time series ================
/* Timecourse's walk, boundary record and merged series (the copies from
 * Timecourse): the condition and source series of each entry, the record in
 * parallel arrays, and which series were merged, with their counts.
 */
var CondList
var SeriesList
var BmCond
var BmSeries
var BmStart
var BmEnd
var BmLoaded = 0
var BmRewrites = 0
var SeriesMerged
var NativeSelections = 0
var MergedSelections = 0
var NativeSeriesCount = 0
var MergedSeriesCount = 0
var MergedSeriesCond
var MergedSeriesName
var MergedSeriesAcq
var MergedLongest = 0
/* THE CLOCK, Timecourse's mode, decided on the sheet: Seconds, or Frame
 * numbers only (FrameOrderOnly 1). FrameIntervalS the run's seconds per frame
 * (0 until the sheet or applied settings give one), MetaFrameIntervalS what the
 * first series acquired as one file records (MitoTPrime), IntervalSource where
 * the run's came from, IntervalUnknownUnit a series' time unit
 * SecondsPerTimeUnit did not know. RateScale multiplies a slope per clock
 * unit: 60 for per minute in seconds, 1 for per frame.
 */
var CLOCK_SECONDS = "Seconds"
var CLOCK_FRAMES = "Frame numbers only"
var ClockMode = ""
var FrameOrderOnly = 0
var FrameIntervalS = 0
var MetaFrameIntervalS = 0
var IntervalSource = ""
var IntervalUnknownUnit = ""
var RateScale = 60
//Timecourse's per-part frame counts, which its PartFramesWith reads (not used by this routine's rows)
var PartPixels
var PartFrameCount = 0
//1 when NellieTRepeatApply answered the sheet (Repeat analysis)
var RepeatRunT = 0
//The summaries ticked, eight 1s and 0s (the block's OverTimeTicks), "" until a sheet or a record gives them
var OverTimeTick = ""
//Where the time traces go, "" when none are written
var NellieTracePath = ""
/* PER OBJECT: the run's per-object file, "" when none is written; each
 * frame's rows go first to NellieTFrameRows, in this run's own temporary
 * folder (NellieTRunTemp, "" until NellieTRunFolder makes it), and are moved
 * over with the frame and its time (NellieTObjectsMove)
 */
var NellieTObjectPath = ""
var NellieTFrameRows = ""
var NellieTRunTemp = ""
/* The columns (NellieTBuildColumns): each column's readout, part and summary;
 * the parts some readout is ticked for, the readouts ticked anywhere, the
 * motility readouts ticked, and 1 when any is (motilityt is called then)
 */
var MTColRead
var MTColPart
var MTColSum
var MTPartWant
var MTReadAny
var NTMotAny
var NellieTMotilityAny = 0
/* THE SERIES OPEN NOW (NellieTMeasureOne), Mitochondrial morphology T's names,
 * which its copied functions read: every frame's value of every readout in
 * every part as Mitochondrial morphology writes it (MTTrace, a block of
 * MTFrameCount frames per part and readout, MitoTTraceAt), each frame's time
 * (MTClock), the frames each part holds pixels on (MTPartFrames), the frames
 * measured and not (MTFramesDone, MTFramesFailed, the first reason and the
 * frames' numbers), the series' own image (MTSeriesId) and the frame being
 * measured (MitoTFrameAt), whose labels MitoTAddLabels adds
 */
var MTTrace = newArray(0);
var MTFrameCount = 0
var MTClock = newArray(0);
var MTPartFrames = newArray(3);
var MTFramesDone = 0
var MTFramesFailed = 0
var MTFailWhy = ""
var MTFailList = ""
var MTSeriesId = 0
var MitoTFrameAt = 1
/* Nellie's answer on the series open now (NellieTSeries): each frame's
 * organelles and two cuts as text, low memory, the seconds, and each motility
 * readout's value on every frame (NTMotion, a block of MTFrameCount frames per
 * readout, NaN where a frame has none). Its fade (NellieTFade): fitted or not,
 * and the fitted curve's last frame over its first
 */
var NTCounts = newArray(0);
var NTCutO = newArray(0);
var NTCutC = newArray(0);
var NTLow = 0
var NTSeconds = 0
var NTMotion = newArray(0);
var NTFadeFitted = 0
var NTFadeLast = NaN
/* The fades over the run: series tried, series measured that were fitted as
 * fading, and those not fitted by BleachFactors' state (0 to -3) and -4, no
 * field background
 */
var NTFadeTried = 0
var NTFadedSeries = 0
var NTFadeWhy = newArray(5);
/* WHAT A FADE CAN DO TO NELLIE'S READOUTS, in the notes and the settings:
 * 20 HyPer7 cells, each faded from 1 to 0.4 over six frames with
 * its camera offset kept and nothing else changed: the count's largest move
 * from frame 1 was 0% to 58%, 6.8% at the median, over 5% on 11 of 20 and
 * over 10% on 8 (the filter's levels over the outline). The 58%
 * is one cell whose cut jumps between two levels, 36 and 57 organelles. No
 * comma: the settings file's CsvSafe
 */
var NELLIE_T_FADE_WORDS = "up to 58% from frame 1 (7% at the median) in tests on cells faded to 0.4 over six frames";
//Run counters, cross-checked and said at the end
var IntervalSkipped = 0
var MergedSkipped = 0
var MTFramesMeasured = 0
var MTFrameFails = 0
var MTFrameSeries = 0
var MitoTFrameNames = ""
//The series measured by FluoroMAP.Field.Drift (DriftStateOf): Registered, Partly registered, Not measured, Off, and none recorded
var MTDriftReg = 0
var MTDriftPart = 0
var MTDriftNot = 0
var MTDriftOff = 0
var MTDriftNone = 0

/* The time between frames a repeat measures at: what these series record, or
 * rfiStored, the repeated analysis's own, when they record none. A stored
 * interval that differs only by the window's rounding is kept, so a repeat on
 * the same series gives the same numbers. With rfiSay 1 the end of the run says
 * when the two differ by more than 1%, which two runs at one setting stay
 * within.
 */
function RepeatFrameInterval(rfiStored, rfiSay) {
	if (MetaFrameIntervalS <= 0) return rfiStored;
	rfiGap = abs(rfiStored - MetaFrameIntervalS);
	if (rfiGap <= minOf(0.00006, 0.01 * MetaFrameIntervalS)) return rfiStored;
	if (rfiGap <= 0.01 * MetaFrameIntervalS) rfiSay = 0;
	if (rfiSay == 1) {
		rfiPlaces = 4;
		if (MetaFrameIntervalS < 0.01) rfiPlaces = ShownPlaces(MetaFrameIntervalS, 4);
		rfiWas = 4;
		if (rfiStored < 0.01) rfiWas = ShownPlaces(rfiStored, 4);
		rfiNote = "These series record " + d2s(MetaFrameIntervalS, rfiPlaces) + " s between frames, so this run used that.\n"
			+ "The analysis being repeated used " + d2s(rfiStored, rfiWas) + " s.";
		AddCompletionNote(rfiNote);
	}
	return MetaFrameIntervalS;
}


//============================================================================
// Shared measurement block - keep byte-identical in every measurement macro
//============================================================================
// Same text in every macro under "2 Measurement routines". This language has no
// include mechanism, so sharing means copying. To change anything: edit once,
// paste the whole block over every other copy, then run verify.sh: one distinct
// hash, or the copies have drifted.
//
// Every macro carries every function here whether or not it calls it. A
// per-file subset would make the block differ between files, defeating both the
// single-paste update and the identity check.
//
// Every function defined in both this block and the segmentation block -
// ActualChannel, CsvSafe, GetStoredParameter, the autoBrightness* functions,
// EndOfRun and the rest - is byte-identical, comment head included, to its copy
// there; verify.sh derives the list and checks it. Change one there and change
// it here in the same edit.
//
// SizeGate, SizeGateLoad, SeedTableCall and SeedTableLoad are byte-identical,
// comment heads included, to their hand-copies in the automated Image
// processing; verify.sh checks them. Change one there and change it here in the
// same edit.
//
// Required globals - declared at file scope even when unused. A function that
// writes an undeclared enclosing-scope scalar silently creates a local and
// leaves the outer value untouched, with no error [TESTED]; writing an array
// element that way throws instead.
//     FilePath             the folder chosen in the main menu, the one key read
//                          from the config
//     ResultsPath          where the selections are read and everything is
//                          written: FilePath's results folder (ResultsFolderName)
//                          once segmentation saved into it, FilePath otherwise.
//                          Set by ResolveResultsPath, which ReadMeasurementConfig
//                          calls
//     DocPath              MeasurementDocFolder, set by every function that
//                          builds a documentation path
//     StoredParameters     config path, set by ReadMeasurementConfig
//     ChannelsDetected     \  set by SurveyChannels from the first cell's slice
//     ChannelUsed          /  labels. ChannelUsed[n-1] = 1: channel n is present
//     ChannelSignature     the first cell's channels, which every other cell
//                          must match. See CellChannelSignature
//     PathList             \  set by BuildFileList
//     NameList             /
//     RunObject            \  set by SurveyChannels from the first selection's
//     RunOutline           /   FluoroMAP.Object and FluoroMAP.Outline stamps:
//                              what was segmented and how. Initialise to ""
//     RunSet               \  set by SurveyChannels: the selections'
//     RunSetNote           /   FluoroMAP.SelectionSet, and what the run's notes
//                              say about it (SelectionSetNote). Initialise to ""
//     CleanName            set by OpenImage
//     channelPosition      set by OpenImage
//     VisIndex             index of the image currently on screen
//     Checkpoint
//     CheckpointChoices
//     ImageNav
//     CompletionNotes      must be initialised to "" - an uninitialised var
//                          reads as the number 0, which never matches a string
//     MeasureCheckpoint    the Checkpoint value that ends visualization, set by
//                          the macro. Unset never matches, which is safe
//     PaneRightX           the right pane's measured left edge; see below
//     MainWindowW          ImageJ main window size, measured by RaiseMainWindow
//     MainWindowH          and read by PlaceLogWindow
//     PixelSizeUm          set by ResolvePixelSize
//     HistBins             \  set by BuildHistogram; HistCounts is
//     HistCounts           /  value-indexed
//     RunHasBackground     1 when the first cell carries a field background;
//                          set by SurveyChannels. Initialise to 0
//     SubtractFieldBackground  the operator's answer, set by
//                          GetFieldBackgroundBox. Initialise to 0
//     CellBackgroundText   \  set by ReadCellBackground for the cell open now
//     CellBackgroundWidthText  (the field background's values, their noise
//     CellBackgroundFrames /   widths, and the cell's frames)
//     BackgroundFlaggedFields  flagged fields met so far, "|"-joined.
//                          Must be initialised to ""
//     MeasureName          the program's name with its type of data, declared
//                          by the routine on one line, var MeasureName =
//                          "<name>"; (Intensity, Mitochondria 3D, Intensity
//                          T): its folder's and files' names start with it
//     MeasureMask          \  the mask this run measures in and the folder it
//     MeasureMaskFrom      /  came from, set by AskMaskUse or MaskRepeatApply
//                             (Colocalization sets MeasureMask itself, its
//                             channels' thresholds, and leaves MeasureMaskFrom "").
//                             Initialise both to ""
//     ZipOpenerOn          1 when OpenZipPlain opens ZIPs through the compiled
//                          ZIP opener, 0 when through open(): read once a run
//                          by ZipOpenerFound. Initialise to -1
//============================================================================


/////////////////////////// config ///////////////////////////////////////////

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

/* The lines of the settings the main menu's Repeat analysis applied to this
 * experiment: analysis 1's Measurement settings.txt, copied by the menu as
 * Repeat analysis settings/Applied measurement settings.txt in this
 * experiment's documentation folder, on Apply settings only and on a repeat
 * run hands off alike. A routine's windows open on them in place of their own
 * defaults, free to change (<P>AppliedDefaults). None while a repeat runs,
 * since its windows do not open, and none when the file is not there.
 *
 * The file has a section for every run (RepeatSettingsLines), and
 * GetStoredParameter takes the first line of a key, so THE RUNS MEASURED IN
 * THIS RUN'S MASK COME FIRST (MaskRepeatValue, no mask matching a run with
 * none), then the others, each in the order analysis 1 ran them. A routine
 * that reads these before it asks for the mask reads them again after it.
 */
function AppliedSettingsLines() {
	aslRepeat = RepeatValue("source");
	if (aslRepeat != "") return newArray(0);
	aslDoc = MeasurementDocFolder();
	aslPath = aslDoc + "Repeat analysis settings/Applied measurement settings.txt";
	if (!File.exists(aslPath)) return newArray(0);
	aslLines = split(File.openAsString(aslPath), "\n");
	aslMask = MaskRepeatValue();
	aslHead = "";
	aslSame = "";
	aslOther = "";
	aslPart = "";
	aslIn = 0;
	aslMine = 1;
	for (asl = 0; asl <= aslLines.length; asl++) {
		//Past the last line, the last section is put away
		aslLine = "Routine.";
		if (asl < aslLines.length) aslLine = replace(aslLines[asl], "\r", "");
		if (startsWith(aslLine, "Routine.")) {
			if (aslIn == 0) aslHead = aslPart;
			else {
				if (aslMine == 1) aslSame = aslSame + aslPart;
				else aslOther = aslOther + aslPart;
			}
			aslPart = "";
			aslIn = 1;
			//A program that measures in no mask writes no Mask line, and matches
			aslMine = 1;
		}
		aslAt = indexOf(aslLine, "=");
		if (aslAt >= 0) {
			aslKey = substring(aslLine, 0, aslAt);
			if (endsWith(aslKey, ".Mask")) {
				aslValue = substring(aslLine, aslAt + 1);
				aslMine = 0;
				if (aslValue == aslMask) aslMine = 1;
			}
		}
		aslPart = aslPart + aslLine + "\n";
	}
	aslAll = aslHead + aslSame + aslOther;
	aslOut = split(aslAll, "\n");
	return aslOut;
}

/* The line a routine's first window carries when it opened on applied
 * settings (AppliedSettingsLines): whose they are, by the experiment the file
 * names as its Source. "" when there are none.
 */
function AppliedNote(anLines) {
	if (anLines.length == 0) return "";
	anSource = GetStoredParameter(anLines, "Source");
	if (anSource == "") return "Opened on the settings Repeat analysis applied to this experiment.";
	return "Opened on the settings " + anSource + " was measured with.";
}

/* The family's single config reader, and it reads one key.
 *
 * FilePath is written by the main menu the moment an experiment is chosen, so
 * it is there whether or not Setup has ever run on that experiment. Nothing
 * else is read, and that is the design rather than a gap: every routine asks
 * for its channels in its own dialog, and SurveyChannels reads which channels
 * exist off the cells themselves.
 *
 * THIS IS NOT A GATE. It does not refuse a config with no
 * ROISelectionType - a key only Setup writes - and does not take the channel list and
 * the default ticks from Setup's keys. Otherwise an experiment chosen again in the
 * main menu, which replaces the config outright, could not be measured without
 * running Setup on it a second time. Do not put a Setup key back here: a
 * routine that needs one has stopped being runnable on data it is pointed at.
 *
 * The menu replaces the config whole on every choice, so the FilePath read here
 * is always the experiment the operator last chose. The results root is worked
 * out from it last (ResolveResultsPath).
 */
function ReadMeasurementConfig() {
	StoredParameters = ConfigPath();
	if (!File.exists(StoredParameters)) {
		waitForUser("Error", "No experiment has been chosen yet.\n \n"
			+ "Open the FluoroMAP main menu and press \"Start a new experiment\".");
		exit;
	}
	cfgLines = split(File.openAsString(StoredParameters), "\n");

	FilePath = GetStoredParameter(cfgLines, "FilePath");
	if (FilePath == "") {
		waitForUser("Error", "No experiment is saved in FluoroMAP's settings.\n \n"
			+ "Open the FluoroMAP main menu and press \"Start a new experiment\".");
		exit;
	}
	if (!File.isDirectory(FilePath)) {
		waitForUser("Error", "The experiment folder cannot be found:\n \n"
			+ FilePath + "\n \nChoose the experiment again in the FluoroMAP main menu.");
		exit;
	}
	ResolveResultsPath();
}

/* THE RESULTS ROOT, ResultsPath, worked out on every run and never stored: the
 * results folder in the folder chosen (FilePath), named for it
 * (ResultsFolderName), once segmentation has saved into it, the folder chosen
 * itself otherwise. So the menu can name the experiment folder or its _FluoroMAP
 * Results folder - or a copy of it, renamed or not, anywhere - and the same
 * selections are read and the results written beside them. An experiment
 * folder holding its results folder under another name stops the routine
 * first (RefuseMisnamedResults): renamed since it was segmented, it would
 * otherwise be measured as having no selections.
 *
 * WHAT SEGMENTATION SAVED, NOT THE FOLDER'S EXISTENCE: a Segmentation record
 * at its top, or a condition folder in it holding Individual Selections/, 3D
 * Selections/, Timecourse Selections/ or FRAP Series/. Every segmentation stage
 * makes the results folder as it starts, a stage that then refuses included,
 * and other tools write in it, so its existence says
 * nothing about the selections. An experiment segmented before results
 * folders existed keeps its selections in its own condition folders, the shape
 * a results folder has, and is measured as it stands until a segmentation
 * saves a new set; from then on the new set is measured, and the older one
 * never. One root, never both levels.
 *
 * Nothing here creates a results folder, so a folder chosen by mistake is
 * never left holding an empty one. Its own function so a harness that sets
 * FilePath can resolve the root as a run does.
 */
function ResolveResultsPath() {
	ResultsPath = FilePath;
	RefuseMisnamedResults(FilePath);
	rrpName = ResultsFolderName(FilePath);
	rrpRes = FilePath + rrpName + "/";
	if (!File.isDirectory(rrpRes)) return;
	rrpSaved = 0;
	if (File.exists(rrpRes + "_Segmentation record.txt")) rrpSaved = 1;
	rrpList = CleanFileList(rrpRes);
	for (rrp = 0; rrp < rrpList.length; rrp++) {
		if (!endsWith(rrpList[rrp], "/")) continue;
		//Assigned first as house style; _FluoroMAP Documentation is skipped
		rrpSkip = IsReservedFolder(rrpList[rrp]);
		if (rrpSkip) continue;
		rrpCond = rrpRes + rrpList[rrp];
		if (File.isDirectory(rrpCond + "Individual Selections/")) rrpSaved = 1;
		if (File.isDirectory(rrpCond + "3D Selections/")) rrpSaved = 1;
		if (File.isDirectory(rrpCond + "Timecourse Selections/")) rrpSaved = 1;
		if (File.isDirectory(rrpCond + "FRAP Series/")) rrpSaved = 1;
	}
	if (rrpSaved == 1) ResultsPath = rrpRes;
}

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


/////////////////////////// folder guards ////////////////////////////////////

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


/////////////////////////// file handling ////////////////////////////////////

/* Whether a file in a selection folder is a selection: a .zip, or a .tif.
 * Selections are saved as ZIPs; an experiment segmented before that holds
 * TIFFs, and is measured as it stands. open() reads both, and both extensions
 * are four characters, so the Label trimmed by length is the same either way.
 * An experiment holds one set or the other, never both, so nothing here
 * chooses between them. Case-insensitive, like FolderHasMatch.
 */
function IsSelectionFile(name) {
	isfLow = toLowerCase(name);
	if (endsWith(isfLow, ".zip")) return true;
	if (endsWith(isfLow, ".tif")) return true;
	return false;
}

/* FolderHasMatch for a selection folder: true only if the folder exists and
 * holds at least one file IsSelectionFile accepts.
 */
function FolderHasSelections(folder) {
	if (!File.isDirectory(folder)) return false;
	fhsList = CleanFileList(folder);
	for (fhs = 0; fhs < fhsList.length; fhs++) {
		fhsIs = IsSelectionFile(fhsList[fhs]);
		if (fhsIs) return true;
	}
	return false;
}

/* The family's only file walker. Built once, consumed twice: a random entry
 * drives visualization, the whole list drives the measurement pass.
 *
 * ONE FOLDER PER CONDITION, Individual Selections/. Both segmentation branches
 * save there under one name, "Selection <n> <source image>.zip", and an
 * experiment holds one selection set at a time, whichever branch made it (see
 * PriorOutputsAsk in either macro 3) - so there is nothing to choose between,
 * and nothing is asked. What the set is comes off the selections themselves
 * (SurveyChannels).
 *
 * The condition folders are the results root's (ResultsPath, see
 * ReadMeasurementConfig), named as the raw condition folders are, so a Label's
 * condition is the same whichever level the menu names.
 *
 * Two guards. IsReservedFolder - "_FluoroMAP Documentation" sits beside the
 * condition folders and is otherwise enumerated as one. FolderHasSelections
 * rather than File.isDirectory - a folder left empty by an interrupted run gives
 * zero rows for that condition and no error anywhere.
 *
 * The extension is trimmed by length, never by replace(), which takes a regular
 * expression: ".zip" is "any character, then zip", and a field named
 * "Czip_sample" would lose its first four letters from every Label. A
 * selection is a ZIP, saveAs("ZIP"): the same ImageJ TIFF inside, and open()
 * gives back every pixel, property, label, LUT and outline [TESTED].
 * An older experiment's .tif selections are read too (IsSelectionFile).
 *
 * An older experiment's selections may sit in Individual Cells/, the folder's
 * name before Individual Selections/. A condition with no selections in
 * Individual Selections/ is read from Individual Cells/ instead; one holding
 * both is read from Individual Selections/ only. Their "Cell <n> <image>"
 * names parse as Labels (CountBadLabels takes " Cell " and " Selection ").
 */
function BuildFileList() {
	PathList    = newArray(0);
	NameList    = newArray(0);

	bflFolders = CleanFileList(ResultsPath);
	for (bt = 0; bt < bflFolders.length; bt++) {
		if (!endsWith(bflFolders[bt], "/")) continue;
		//Assigned first as house style, not a language constraint: testing showed
		//a user function call inside an if() is legal.
		bflSkip = IsReservedFolder(bflFolders[bt]);
		if (bflSkip) continue;

		bflSource = ResultsPath + bflFolders[bt] + "Individual Selections/";
		bflHas = FolderHasSelections(bflSource);
		if (!bflHas) {
			bflSource = ResultsPath + bflFolders[bt] + "Individual Cells/";
			bflHas = FolderHasSelections(bflSource);
		}
		if (!bflHas) continue;

		bflFiles = CleanFileList(bflSource);
		for (bk = 0; bk < bflFiles.length; bk++) {
			bflIs = IsSelectionFile(bflFiles[bk]);
			if (!bflIs) continue;
			bflBase = substring(bflFiles[bk], 0, lengthOf(bflFiles[bk]) - 4);
			PathList = Array.concat(PathList, bflSource + bflFiles[bk]);
			NameList = Array.concat(NameList, replace(bflFolders[bt], "/", "") + " " + bflBase);
		}
	}

	//Here rather than at each call site, so no routine can reach a channel
	//dialog without it. An empty list returns at once; the caller's own empty
	//test comes next.
	SurveyChannels();
}


/////////////////////////// channels /////////////////////////////////////////

/* Which channels this experiment's cells carry, read off the first cell.
 *
 * THE CELLS ARE THE AUTHORITY, NOT THE CONFIG. The channel list is not taken
 * from Setup's ChannelsDetected and ChannelUsed keys, which would stop any routine
 * running where Setup had not - and an experiment whose Setup was re-run with
 * a different channel set after its cells were cut offered channels the crops
 * did not carry. ActualChannel falls through to the channel number for a
 * channel it cannot find, which addresses a real slice holding a different
 * channel: a full column of wrong numbers, with nothing saying so.
 *
 * The slice label is the pipeline's record of which channel a slice holds. The
 * conversion keeps only included channels and the axis compacts, so with 1, 2
 * and 4 included a cell holds three slices labelled Channel1, Channel2 and
 * Channel4. ChannelsDetected is the highest channel number found and ChannelUsed
 * marks the ones present - the shape the two config keys had, so every dialog
 * loop in the family reads them unchanged, and offers only what is there.
 *
 * Called at the end of every file walk: BuildFileList, and the two routines that
 * walk their own folders. It does not use OpenImage, which refuses the time
 * series those two read. The file is opened hidden and closed again, and batch
 * mode is saved and restored rather than set, because the callers differ.
 */
function SurveyChannels() {
	ChannelsDetected = 0;
	ChannelUsed = newArray(0);
	ChannelSignature = "";
	RunHasBackground = 0;
	RunObject = "";
	RunOutline = "";
	RunSet = "";
	RunSetNote = "";
	if (PathList.length == 0) return;

	svWasBatch = is("Batch Mode");
	setBatchMode(true);
	open(PathList[0]);
	svId = getImageID();
	ChannelSignature = CellChannelSignature();
	selectImage(svId);
	//Whether the selections carry a field background decides whether it is asked about
	RunHasBackground = CellHasFieldBackground();
	/* WHAT THE SELECTIONS ARE, and how they were made, off the first one: the
	 * stamps every macro 3 puts on what it saves (StampSelectionKind). The
	 * config is never asked - see ReadMeasurementConfig. Every other selection
	 * is held to the first's object (OpenImage), and a run whose selections
	 * carry none reads "" for both: an unknown object, measured as before.
	 */
	RunObject = Property.get("FluoroMAP.Object");
	RunOutline = Property.get("FluoroMAP.Outline");
	//Which segmentation made them, held of every other selection as the object is
	RunSet = Property.get("FluoroMAP.SelectionSet");
	svPrepared = Property.get("FluoroMAP.Prepared");
	close();
	if (!svWasBatch) setBatchMode(false);
	RunSetNote = SelectionSetNote(svPrepared);

	if (ChannelSignature == "inconsistent") {
		waitForUser("Error", "The channels in this selection cannot be read:\n \n" + PathList[0] + "\n \n"
			+ "Some of its planes have no channel label, or two have the same\n"
			+ "one, so it is not clear which slice is which channel.");
		exit;
	}

	//No labels at all: slice c is channel c, which is what ActualChannel does
	//with an unlabelled image anyway
	if (startsWith(ChannelSignature, "unlabeled ")) {
		ChannelsDetected = parseInt(substring(ChannelSignature, lengthOf("unlabeled ")));
		ChannelUsed = newArray(ChannelsDetected);
		for (sv = 0; sv < ChannelsDetected; sv++) ChannelUsed[sv] = 1;
		return;
	}

	svNums = split(ChannelSignature, " ");
	for (sv = 0; sv < svNums.length; sv++) {
		svN = parseInt(svNums[sv]);
		if (svN > ChannelsDetected) ChannelsDetected = svN;
	}
	ChannelUsed = newArray(ChannelsDetected);
	for (sv = 0; sv < svNums.length; sv++) {
		svN = parseInt(svNums[sv]);
		ChannelUsed[svN - 1] = 1;
	}
}

/* The current image's channels, as one string two cells can be compared by:
 *
 *   "1 2 4"          every plane carries a Channel<N> label, listed ascending
 *   "unlabelled 3"   no plane carries one; the number is the channel count
 *   "inconsistent"   some planes carry one and some do not, or two share one
 *
 * Ascending rather than in slice order. The mapping is rebuilt per cell from
 * its own labels, so two cells holding the same channels in a different slice
 * order hold the same channels and must compare equal.
 *
 * Read at z=1 t=1: a label belongs to a (c,z,t) plane, not to a channel
 * [TESTED], and whatever plane the caller left current may carry none. Bounded
 * on the channel axis, never nSlices - Stack.setPosition past the channel count
 * clamps rather than throwing [TESTED]. Exact match, never a prefix:
 * Bio-Formats writes slice labels of its own, and "Channel 1" or
 * "Channel1: GFP" were not written by this pipeline.
 *
 * Returns a string, so callers assign it before comparing it - a
 * string-returning call may not lead a comparison [rulebook, The parser].
 */
function CellChannelSignature() {
	getDimensions(csgW, csgH, csgC, csgZ, csgT);
	csgNums = newArray(csgC);
	csgLabelled = 0;
	csgMax = 0;
	for (csg = 1; csg <= csgC; csg++) {
		if (csgC > 1) Stack.setPosition(csg, 1, 1);
		csgLabel = getMetadata("Label");
		csgNums[csg - 1] = 0;
		if (startsWith(csgLabel, "Channel")) {
			csgN = parseInt(substring(csgLabel, 7));
			if (!isNaN(csgN)) {
				if (csgN >= 1) {
					if (csgLabel == "Channel" + d2s(csgN, 0)) {
						csgNums[csg - 1] = csgN;
						csgLabelled++;
						if (csgN > csgMax) csgMax = csgN;
					}
				}
			}
		}
	}
	if (csgC > 1) Stack.setPosition(1, 1, 1);

	if (csgLabelled == 0) {
		csgOut = "unlabeled " + d2s(csgC, 0);
		return csgOut;
	}
	if (csgLabelled < csgC) return "inconsistent";

	csgOut = "";
	for (csgV = 1; csgV <= csgMax; csgV++) {
		csgHits = 0;
		for (csg = 0; csg < csgC; csg++) {
			if (csgNums[csg] == csgV) csgHits++;
		}
		if (csgHits > 1) return "inconsistent";
		if (csgHits == 1) {
			if (csgOut != "") csgOut = csgOut + " ";
			csgOut = csgOut + d2s(csgV, 0);
		}
	}
	return csgOut;
}

//A signature as a person reads it, for the messages that set two side by side
function ChannelSignatureText(sig) {
	if (sig == "inconsistent") return "channel labels that are missing or repeated";
	if (startsWith(sig, "unlabeled ")) {
		cstOut = "" + RecordCount(parseInt(substring(sig, lengthOf("unlabeled "))), "unlabeled channel", "unlabeled channels");
		return cstOut;
	}
	cstOut = "channels " + sig;
	//One channel, by its number
	if (indexOf(sig, " ") < 0) cstOut = "channel " + sig;
	return cstOut;
}

/* Channel order need not match acquisition order - setup writes only the
 * channels that were kept, which compacts the axis. The slice labels are the
 * only record of which original channel a slice holds, so every consumer maps
 * through them rather than indexing slices directly.
 */
function OpenImage(index) {
	close("*");
	open(PathList[index]);
	rename("Original Image");
	CleanName = NameList[index];

	getDimensions(oiW, oiH, oiC, oiZ, oiT);
	/* A stack stops the run. Nothing in this family reads one - it measures
	 * whichever plane happens to be current and returns a full set of plausible
	 * numbers. The ROI pipeline rejects a stack at every open, so an image
	 * arriving here carrying one did not come through it.
	 */
	if (oiZ > 1 || oiT > 1) {
		oiAxis = "z slices: " + d2s(oiZ, 0);
		oiFix = "Flatten it in Setup, then make the selections again.";
		if (oiT > 1) {
			oiAxis = "frames: " + d2s(oiT, 0);
			oiFix = "FluoroMAP does not flatten frames. Measure a time series with\none of the T-series measurements.";
		}
		close("*");
		exit("This image has more than one plane per channel:\n"
			+ CleanName + "\n \n   " + oiAxis + "\n \n"
			+ "This program measures one plane per channel, so only one plane of\n"
			+ ""
			+ "a stack would be measured.\n \n" + oiFix);
	}

	/* Every cell must carry the channels the first one did. The dialog offered
	 * what SurveyChannels found on the first cell, and a cell missing one of
	 * those would have ActualChannel fall through to a slice holding a different
	 * channel - measured, and every number plausible. The pipeline writes one
	 * channel set per experiment, so a mismatch means cells from two
	 * experiments in one folder, or a folder populated by hand.
	 */
	oiSig = CellChannelSignature();
	if (oiSig != ChannelSignature) {
		oiHave = ChannelSignatureText(oiSig);
		oiWant = ChannelSignatureText(ChannelSignature);
		close("*");
		exit("This selection does not have the same channels as the first one:\n"
			+ CleanName + "\n \n   this one:    " + oiHave + "\n   first one:   " + oiWant + "\n \n"
			+ "Every selection in one run must have the same channels. Otherwise the\n"
			+ "wrong channel could be measured.");
	}

	/* And the same object as the first. The pipeline saves one set per
	 * experiment, so a mismatch means two sets in one folder, or a folder
	 * populated by hand - and a routine that acts on what it measures (Nuclear
	 * morphology, Subcellular compartments) would treat some of them as the
	 * other kind, with every number plausible.
	 */
	oiObj = Property.get("FluoroMAP.Object");
	if (oiObj != RunObject) {
		oiHaveO = ObjectLabelOf(oiObj);
		oiWantO = ObjectLabelOf(RunObject);
		close("*");
		exit("This selection is not the same kind of object as the first one:\n"
			+ CleanName + "\n \n   this one:    " + oiHaveO + "\n   first one:   " + oiWantO + "\n \n"
			+ "Every selection in one run has to be the same kind of object.");
	}

	//And the same segmentation: two sets in one results file would look like one
	oiSet = Property.get("FluoroMAP.SelectionSet");
	if (oiSet != RunSet) {
		close("*");
		exit("This selection comes from a different segmentation than the first one:\n"
			+ CleanName + "\n \n"
			+ "Every selection in one run has to come from one segmentation, or two sets\n"
			+ "would be mixed in one results file. Run Segmentation again to replace the\n"
			+ "whole set.");
	}

	/* Bounded on the channel axis, never on nSlices, which is c*z*t.
	 * Stack.setChannel past the channel count clamps rather than throwing
	 * [TESTED], so an nSlices bound re-reads the last channel on every
	 * extra iteration and leaves it mapped to nSlices - with every earlier
	 * channel still correct, which is what hid it. ActualChannel then hands that
	 * number to Duplicate "channels=", which does not clamp.
	 *
	 * The guard is the same one the trailing call has always carried:
	 * Stack.setChannel clamps on a single-image window, and z and t are already
	 * excluded above, so oiC > 1 is exactly the multi-plane test.
	 */
	channelPosition = newArray(ChannelsDetected);
	for (oc = 1; oc <= oiC; oc++) {
		if (oiC > 1) Stack.setChannel(oc);
		oiLabel = getMetadata("Label");
		for (oj = 0; oj < ChannelsDetected; oj++) {
			if (oiLabel == "Channel" + d2s(oj+1, 0)) channelPosition[oj] = oc;
		}
	}
	if (oiC > 1) Stack.setChannel(1);

	//The field background this cell carries, read while it is the current image
	ReadCellBackground();
}

//Config channel number - the N of its Channel<N> label - to slice position in
//this particular image
function ActualChannel(c) {
	if (c < 1) return 1;
	if (channelPosition[c-1] > 0) return channelPosition[c-1];
	return c;
}

/* Activates the cell outline the separation macro parked in the overlay, and
 * reports whether it produced a real selection. Replaces the roiManager reset /
 * To ROI Manager / select triple this family ran per cell per channel:
 * roiManager("reset") empties the list model while Swing may be mid-paint,
 * throwing ArrayIndexOutOfBoundsException off the EDT.
 *
 * The caller must selectImage() first - run("Select None") acts on whichever
 * window has focus, which after a close() is not reliably where it appears.
 */
function SelectionROI() {
	run("Select None");
	if (Overlay.size == 0) return false;
	Overlay.activateSelection(0);
	if (selectionType() < 0) return false;
	return true;
}

/* The cell's outline, Original Image's overlay entry 0, made the selection of
 * cooTitle, a copy of it, so autoBrightnessContrast takes its ceiling inside the
 * cell and a brighter neighbour clips to white. False, with no selection, when
 * there is no outline or the two are not the same size. Leaves cooTitle current.
 *
 * Roi.copy and Roi.paste, not Restore Selection: their clipboard is their own,
 * so nothing saved by an earlier image switch can come back instead, and a
 * paste is not centred [rulebook, Selections]. Callers clear the selection after
 * the stretch, because Duplicate crops to one.
 */
function CellOutlineOn(cooTitle) {
	cooFits = TitleDimensionsMatch("Original Image", cooTitle);
	cooHave = false;
	if (cooFits) {
		selectImage("Original Image");
		cooHave = SelectionROI();
		if (cooHave) Roi.copy;
		run("Select None");
	}
	if (isOpen(cooTitle)) {
		selectWindow(cooTitle);
		run("Select None");
		if (cooHave) Roi.paste;
	}
	return cooHave;
}

/* Guard for run("Restore Selection") across two windows. Restore Selection does
 * not clip or error when the ROI does not fit the target - it silently centres
 * it: a 60x60 ROI at 200,200 onto a 100x100 image comes back at 20,20 [TESTED].
 * The measurement that follows is of a real region in the wrong place, and every
 * number is plausible. Within matching dimensions the transfer is exact, so this
 * check is the whole of the safety.
 */
function DimensionsMatch(idA, idB) {
	selectImage(idA);
	dmWA = getWidth();
	dmHA = getHeight();
	selectImage(idB);
	dmWB = getWidth();
	dmHB = getHeight();
	if (dmWA != dmWB) return false;
	if (dmHA != dmHB) return false;
	return true;
}

/* The same check by title, for imageCalculator operands. imageCalculator does
 * not abort on mismatched sizes - a 200x200 ANDed with a 100x100 gave no error
 * and a quiet partial result. There is no guard inside it to rely on.
 */
function TitleDimensionsMatch(titleA, titleB) {
	if (!isOpen(titleA)) return false;
	if (!isOpen(titleB)) return false;
	selectWindow(titleA);
	tdWA = getWidth();
	tdHA = getHeight();
	selectWindow(titleB);
	tdWB = getWidth();
	tdHB = getHeight();
	if (tdWA != tdWB) return false;
	if (tdHA != tdHB) return false;
	return true;
}


/////////////////////////// field background /////////////////////////////////

/* THE FIELD BACKGROUND EACH SELECTION CARRIES, AND WHETHER TO TAKE IT OFF.
 *
 * Cell separation and Draw ROIs record on every selection they save the most
 * common pixel value of the field it was cut from, per channel and per frame, as image
 * properties keyed by the ORIGINAL channel - see RecordFieldBackground in either
 * macro 3. The pixels are never changed. A routine that reports an intensity
 * asks whether to subtract it, and subtracts from the numbers it computes, not
 * from the image.
 *
 * THE FIRST CELL DECIDES WHETHER THE QUESTION IS ASKED, as it decides the
 * channels: SurveyChannels sets RunHasBackground. Older cells
 * carry no value, so the box is not shown and nothing is subtracted. When the
 * operator does subtract, every cell must carry a value for every channel
 * measured. One that does not stops the run by name, the way a channel mismatch
 * does, rather than being measured on a different footing from its neighbours.
 *
 * Values arrive as text, and a Property.get passed straight into a user
 * function aborts [TESTED], so each is assigned first, split by hand
 * and converted explicitly.
 *
 * BESIDE EACH VALUE, ITS NOISE WIDTH (FluoroMAP.Background.Width.Channel<N>):
 * the left half-width of the same peak in the same pixels,
 * which a detector's brightness cutoff reads (Puncta count). Never subtracted,
 * so read whether or not the operator subtracts the value
 * (FieldBackgroundWidthFor). A selection cut before it carries none.
 */

//The current image's values into CellBackgroundText, and their noise widths
//into CellBackgroundWidthText, indexed by original channel - 1, "" where the
//cell carries none. Once per cell, straight after it is open: OpenImage calls
//it, and the FRAP and Timecourse openers call it themselves.
function ReadCellBackground() {
	getDimensions(rcbW, rcbH, rcbC, rcbZ, rcbT);
	CellBackgroundFrames = rcbT;
	CellBackgroundText = newArray(ChannelsDetected);
	CellBackgroundWidthText = newArray(ChannelsDetected);
	for (rcb = 0; rcb < ChannelsDetected; rcb++) {
		rcbKey = "FluoroMAP.Background.Channel" + d2s(rcb + 1, 0);
		rcbVal = Property.get(rcbKey);
		CellBackgroundText[rcb] = "" + rcbVal;
		rcbKey = "FluoroMAP.Background.Width.Channel" + d2s(rcb + 1, 0);
		rcbVal = Property.get(rcbKey);
		CellBackgroundWidthText[rcb] = "" + rcbVal;
	}
	//A field flagged when it was cut, kept by name once for the completion note
	rcbFlag = Property.get("FluoroMAP.Background.Flag");
	if (rcbFlag != "") {
		rcbField = Property.get("FluoroMAP.Background.Field");
		rcbSeen = "|" + BackgroundFlaggedFields;
		rcbEntry = "|" + rcbField + "|";
		if (indexOf(rcbSeen, rcbEntry) < 0) BackgroundFlaggedFields = BackgroundFlaggedFields + rcbField + "|";
	}
}

//1 when the current image carries a field background. The method key is set on
//every field Cell separation or Draw ROIs records, whatever its channels.
function CellHasFieldBackground() {
	chfMethod = Property.get("FluoroMAP.Background.Method");
	if (chfMethod == "") return 0;
	return 1;
}

/* What to subtract from original channel fbChannel at frame fbFrame of the cell
 * open now: 0 when the operator is not subtracting, so a routine can write
 * `value - FieldBackgroundFor(c, f)` on every path.
 */
function FieldBackgroundFor(fbChannel, fbFrame) {
	if (SubtractFieldBackground != 1) return 0;
	fbText = CellBackgroundText[fbChannel - 1];
	if (fbText == "") exit("This selection has no field background for Channel " + d2s(fbChannel, 0) + ":\n"
		+ CleanName + "\n \n"
		+ "It was made before the background was recorded, or re-saved outside\n"
		+ "FluoroMAP. Run again with Subtract field background unticked, or\n"
		+ "make the selections again.");
	fbVals = split(fbText, ",");
	if (fbVals.length != CellBackgroundFrames) exit("This selection's field background does not match its frames:\n"
		+ CleanName + "\n \n"
		+ "Channel " + d2s(fbChannel, 0) + " has " + d2s(fbVals.length, 0) + " values for "
		+ RecordCount(CellBackgroundFrames, "frame", "frames") + ". Make the selections again.");
	fbV = parseFloat(fbVals[fbFrame - 1]);
	if (isNaN(fbV)) exit("No field background could be recorded for Channel " + d2s(fbChannel, 0) + " of this selection's field:\n"
		+ CleanName + "\n \n"
		+ "Its field was a 32-bit image, which has no most common value to take.\n"
		+ "Run again with Subtract field background unticked.");
	return fbV;
}

/* Frame cbvFrame's value (from 1) of a field background stamp's text as
 * ReadCellBackground keeps it, one value a frame, comma-separated: NaN when
 * the text is empty (the cell carries none), holds another number of values
 * than the cell has frames (CellBackgroundFrames), or the value is not a
 * number (a 32-bit field records NaN). Never stops, for a reader that says
 * what it could not read. What a routine subtracts goes through
 * FieldBackgroundFor, which stops instead.
 */
function CellBackgroundValue(cbvText, cbvFrame) {
	cbvOne = "" + cbvText;
	if (cbvOne == "") return NaN;
	cbvVals = split(cbvOne, ",");
	if (cbvVals.length != CellBackgroundFrames) return NaN;
	if (cbvFrame < 1) return NaN;
	if (cbvFrame > cbvVals.length) return NaN;
	cbvV = parseFloat(cbvVals[cbvFrame - 1]);
	return cbvV;
}

/* The field background's noise width for original channel fbwChannel at frame
 * fbwFrame of the cell open now (FluoroMAP.Background.Width.Channel<N>, read
 * by ReadCellBackground): the left half-width of the field's background peak,
 * from its value down to the first grey level under exp(-0.5) of its count,
 * at least 1 (RecordFieldBackground's PlaneBackgroundMode), in grey levels.
 * Read whether or not the operator subtracts the value, since it is a
 * detection input and is taken off no number. NaN when it cannot be read
 * (CellBackgroundValue). Whether the cell carries one at all is
 * CellBackgroundWidthText[fbwChannel - 1] != "".
 */
function FieldBackgroundWidthFor(fbwChannel, fbwFrame) {
	fbwText = CellBackgroundWidthText[fbwChannel - 1];
	fbwV = CellBackgroundValue(fbwText, fbwFrame);
	return fbwV;
}

/* The box, shown only when the selections carry values, and ticked: the corrected
 * number is the norm, and unticking is recorded.
 * Add and Get are called at the same place among a dialog's checkboxes: getters
 * match by position, and both are skipped together when the box is not shown.
 */
function AddFieldBackgroundBox() {
	AddFieldBackgroundBoxAt(true);
}

/* The same box opening on fbaOn, ticked or not, for a routine that opens it on
 * the answer an earlier analysis gave (Applied measurement settings.txt). One
 * box, so its label and its condition are written here alone;
 * GetFieldBackgroundBox reads it either way, at the same place.
 */
function AddFieldBackgroundBoxAt(fbaOn) {
	if (RunHasBackground == 1) Dialog.addCheckbox("Subtract field background", fbaOn);
}

function GetFieldBackgroundBox() {
	SubtractFieldBackground = 0;
	if (RunHasBackground == 1) SubtractFieldBackground = Dialog.getCheckbox();
}

//The settings line's value, under the box's own label
function FieldBackgroundSetting() {
	if (RunHasBackground != 1) return "No - the selections have no field background value";
	if (SubtractFieldBackground == 1) return "Yes - subtracts image by the most common dim pixel value (computed per field as the most common dim pixel outside of selections)";
	return "No";
}

/* Exceptions only: a run on selections that carry no value; when one was
 * subtracted from selections that are not whole cells, what it was; fields
 * flagged when they were cut, which only matter if their value was used.
 */
function AddFieldBackgroundNotes() {
	if (RunHasBackground != 1) {
		fbnNote = "These selections have no field background value, so nothing was subtracted.";
		AddCompletionNote(fbnNote);
		return;
	}
	if (SubtractFieldBackground != 1) return;
	/* THE BACKGROUND IS WHAT LIES OUTSIDE THE OUTLINES, and on a set that is not
	 * whole cells that is more than background: around nuclei it is the
	 * cytoplasm, on any channel with signal there. Said, not changed - which
	 * channels have such a pool is the operator's to know.
	 */
	fbnNotCell = 0;
	if (RunObject == "Nucleus") fbnNotCell = 1;
	if (RunObject == "Other") fbnNotCell = 1;
	if (fbnNotCell == 1) {
		fbnNote = "These selections are not whole cells, and the field background subtracted\n"
			+ "is the most common value outside them. On a channel with signal outside\n"
			+ "the selections, that signal is counted as background too.";
		AddCompletionNote(fbnNote);
	}
	if (BackgroundFlaggedFields == "") return;
	fbnList = split(BackgroundFlaggedFields, "|");
	if (fbnList.length == 0) return;
	fbnNote = "" + RecordCount(fbnList.length, "field was", "fields were") + " flagged when the selections were made, most often\n"
		+ "because the cells left no background to read. See _FluoroMAP Documentation/Diagnostics/Field background.csv.";
	AddCompletionNote(fbnNote);
}

/////////////////////////// histogram ////////////////////////////////////////

/* Value-indexed intensity histogram of the current selection. Sets HistCounts[]
 * and HistBins; HistCounts[v] is the pixel count at intensity v, so callers loop
 * over intensities and no bin arithmetic exists to get wrong.
 *
 * Returns false having set nothing usable when the histogram cannot be trusted.
 * Callers must write NA on false, never a zero - zero is a legal measurement and
 * reads as biology.
 *
 * not the five-argument form: it aborts on 8-bit with "16 or 32-bit image
 * required to set histMin and histMax", taking the run down. The ROI pipeline's
 * saturation QC shipped that call and now carries the same depth branch this
 * function does. Not a sixth statistics argument either: getRawStatistics' is
 * value-indexed but only max + 1 long, and getStatistics' is 256 bins at 16-bit,
 * so hist[v] reads the wrong bin at 16-bit and the right one at 8-bit - which
 * is why one survived testing here once, in a
 * saturation check that reported "no saturation" for every dataset including
 * visibly clipped ones. 32-bit is refused rather than binned.
 */
function BuildHistogram(nPix, mn, mx) {
	bhDepth = bitDepth();
	if (bhDepth == 8 || bhDepth == 24)  HistBins = 256;
	else if (bhDepth == 16)             HistBins = 65536;
	else                                return false;

	//bhVals is a local: getHistogram must be given a values array, and nothing
	//reads it back. HistCounts and HistBins are the globals callers use.
	getHistogram(bhVals, HistCounts, HistBins);

	if (mn < 0)          return false;
	if (mx > HistBins-1) return false;

	/* Two invariants failing in different directions on purpose - a count checked
	 * only against a recount of the same broken thing agrees with itself. The
	 * total goes against nPixels from getRawStatistics, a different code path over
	 * the same selection. The second is structural and is what catches scaling:
	 * every image has at least one pixel at its own maximum, so a counts[] scaled
	 * into fewer bins would leave counts[mx] empty.
	 */
	bhTotal = 0;
	for (bh = mn; bh <= mx; bh++) bhTotal += HistCounts[bh];
	if (bhTotal != nPix)     return false;
	if (HistCounts[mx] < 1)  return false;

	return true;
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


/////////////////////////// calibration //////////////////////////////////////

/* Size parameters held in pixels break silently on a change of objective, so
 * this family holds them in microns and converts at the point of use. That makes
 * pixel size a required input.
 *
 * The image's own calibration is adopted only when already in microns: one in nm
 * or inches would prefill a number wrong by orders of magnitude while looking
 * reasonable. Prompted once per run; WriteSettingsCSV records what was used. Not
 * written to the config: a measurement routine reads FilePath and nothing else.
 */
function ResolvePixelSize() {
	if (PixelSizeUm > 0) return PixelSizeUm;

	getPixelSize(rpsUnit, rpsW, rpsH);
	if (rpsUnit == "micron" || rpsUnit == "microns" || rpsUnit == "um"
		|| rpsUnit == fromCharCode(181) + "m") {
		PixelSizeUm = rpsW;
		return PixelSizeUm;
	}

	PixelSizeUm = AskPixelSize(0.1, "");
	return PixelSizeUm;
}

/* ResolvePixelSize's prompt, its field opening on apsStart shown to every
 * decimal it has, four at least (ShownPlaces): ResolvePixelSize opens it on
 * 0.1, a routine on the size an earlier analysis typed (Applied measurement
 * settings.txt). apsNote, unless "", is a line above the prompt's own: the
 * routine's note saying whose settings its windows opened on. One prompt, so
 * its words are written here alone. Returns the size read.
 *
 * AN OPTIONS SHEET (guidelines, Operator windows): one number row in um/px and
 * Continue. A size at 0 or below, or one that is not a number, shows the sheet
 * again with a red line, the text kept. A harness answers it with the Java
 * property fluoromap.scripted.pixelsize ("pixel=0.2"), and nothing is built;
 * an answer at 0 or below then stops the run, since asking again would never
 * end. A property, not a global: the block adds none (see SheetAsk).
 */
function AskPixelSize(apsStart, apsNote) {
	apsPlaces = ShownPlaces(apsStart, 4);
	apsValue = d2s(apsStart, apsPlaces);
	apsNoteText = "This image has no pixel size in microns.";
	if (apsNote != "") apsNoteText = apsNote + "\n" + apsNoteText;
	apsUnit = "" + fromCharCode(181) + "m/px";
	apsScripted = call("java.lang.System.getProperty", "fluoromap.scripted.pixelsize", "");
	apsRefuse = "";
	apsSize = 0;
	while (apsSize <= 0) {
		apsSpec = "{ title: 'Pixel size required', note: " + EndOfRunQuote(apsNoteText)
			+ ", refuse: " + EndOfRunQuote(apsRefuse)
			+ ", rows: [ { key: 'pixel', kind: 'number', head: 'Pixel size', value: " + EndOfRunQuote(apsValue)
			+ ", units: [" + EndOfRunQuote(apsUnit) + "]"
			+ ", text: 'Every size parameter in this program is in microns, converted with this value.' } ]"
			+ ", buttons: [ { label: 'Continue', check: true } ]";
		apsPlace = SheetPlace();
		apsSpec = apsSpec + apsPlace + " }";
		apsOut = SheetAsk("OptionsSheet.show(" + apsSpec + ")", apsScripted);
		apsLines = split(apsOut, "\n");
		apsValue = GetStoredParameter(apsLines, "pixel");
		apsSize = parseFloat(apsValue);
		if (isNaN(apsSize)) apsSize = 0;
		if (apsSize <= 0) {
			if (apsScripted != "") exit("Pixel size is required.");
			apsRefuse = "Type a pixel size above 0.";
		}
	}
	return apsSize;
}

/* The fewest decimals, spLeast at least and nine at most, that show spX as
 * itself. OK on an untouched number field gives back its default whatever the
 * field shows (rulebook, Dialogs), so fewer decimals would show the operator a
 * rounded number while the run takes the exact one. Nine is what a repeat
 * settings value carries.
 */
function ShownPlaces(spX, spLeast) {
	for (spAt = spLeast; spAt < 9; spAt++) {
		spText = d2s(spX, spAt);
		spBack = parseFloat(spText);
		if (spBack == spX) return spAt;
	}
	return 9;
}


/////////////////////////// operator windows /////////////////////////////////
/* EVERY SCREEN THAT ASKS FOR SETTINGS OR CHANNELS IS AN OPTIONS SHEET
 * (guidelines, Operator windows): Shared scripts/Options
 * sheet.js, a row per setting with its control on the left and what it does on
 * the right (OptionsSheet.show), or a choice of a few ways on as large buttons,
 * the recommended one first, blue and on Enter (OptionsSheet.choice). An error
 * or a plain message stays an ImageJ dialog.
 *
 * The pieces a routine builds one from: the call (MeasureSheetCall, SheetAsk),
 * the place (SheetPlace), a row of channel buttons labelled from the
 * selections and the Segmentation record (ChannelSheetRow, read back with
 * ChannelRowTicks or ChannelRowPick) and the field background's row
 * (FieldBackgroundRow, FieldBackgroundRead). Every string a spec carries goes
 * through EndOfRunQuote: JsQuote would be a second definition in Puncta count
 * 3D, which carries its own.
 *
 * THESE FUNCTIONS ADD NO GLOBAL. Every global shares the interpreter's one
 * stack of 1000 slots (rulebook, Every live variable shares one stack of 1000),
 * and the largest routines carry over 450, so what would have been a cache is
 * read again each time (a file read is nothing beside an eval), and what a
 * harness reads or sets is a Java property.
 */

/* One call into Shared scripts/Options sheet.js: the script read from the root
 * the main menu passes, with the call appended, inside a try, and checked in
 * the same eval with typeof (Operator windows, How a script window is loaded).
 * Read on every call, not once per run, so it needs no global: every routine
 * built on it opens a sheet as its first window, so a missing or broken script
 * still stops the run at its start.
 */
function MeasureSheetCall(mscCode) {
	mscRoot = getArgument();
	if (mscRoot == "") exit("Start this from the FluoroMAP main menu.\n \n"
		+ ""
		+ "It cannot find its windows when it is started any other way.");
	mscRoot = replace(mscRoot, "\\\\", "/");
	if (!endsWith(mscRoot, "/")) mscRoot = mscRoot + "/";
	mscPath = mscRoot + "Shared scripts/Options sheet.js";
	if (!File.exists(mscPath)) exit("A window script is missing:\n" + mscPath + "\n \n"
		+ "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
	mscSource = File.openAsString(mscPath);
	mscOut = eval("script", mscSource + "\n(function() { if (typeof OptionsSheet != 'object') return 'NOTLOADED|' + (typeof OptionsSheet);"
		+ " try { return '' + " + mscCode + "; } catch (e) { return 'ERROR|' + e; } })();");
	if (startsWith(mscOut, "NOTLOADED|")) exit("The options window could not be loaded:\n" + mscPath + "\n \n"
		+ "Details for a bug report: [" + substring(mscOut, 10) + "]");
	return mscOut;
}

/* One window, its answer returned: shaCall is OptionsSheet.show(<spec>) or
 * OptionsSheet.choice(<spec>), and shaScripted, unless "", the answer a harness
 * gives in the operator's place (the routine's <name>Scripted), with nothing
 * built and no script read. Closing the window stops the run, as Cancel on the
 * ImageJ dialog did; with no screen, or a script that fails, it stops saying
 * so. Every image is closed first: exit() does not tidy up after itself.
 *
 * Every call is kept in the Java property fluoromap.sheet.last, shown or
 * scripted, so a harness reads the spec a routine built.
 */
function SheetAsk(shaCall, shaScripted) {
	shaOld = call("java.lang.System.setProperty", "fluoromap.sheet.last", shaCall);
	if (shaScripted != "") return shaScripted;
	shaOut = MeasureSheetCall(shaCall);
	if (shaOut == "CLOSED") {
		close("*");
		exit;
	}
	if (shaOut == "HEADLESS") {
		close("*");
		exit("This program opens a window for its settings, and this ImageJ is\nrunning without a screen.");
	}
	shaFailed = 0;
	if (startsWith(shaOut, "ERROR|")) shaFailed = 1;
	if (shaOut == "") shaFailed = 1;
	if (shaFailed == 1) {
		close("*");
		exit("A window failed to open:\n" + shaOut);
	}
	return shaOut;
}

/* Where a sheet goes, as the end of its spec: ", x: 0, y: <n>", flush left
 * under the toolbar, where PlaceOperatorDialog puts an ImageJ dialog and for
 * its reasons. The image a routine shows beside it is top right.
 */
function SheetPlace() {
	shpY = screenHeight * 0.12;
	if (MainWindowH > 0) shpY = MainWindowH + 8;
	shpOut = ", x: 0, y: " + d2s(shpY, 0);
	return shpOut;
}

/* A sheet row of channel buttons, as spec text: one button per channel the
 * selections carry (ChannelUsed), in channel order, each "Channel <n>" over the
 * operator's name for it in Setup's Channel identity, or its Channel type when
 * it has none (both from the Segmentation record, ChannelRecordLines), with the
 * color the selections show it in as a dot (ChannelColorsOf). THE CONFIG IS
 * NEVER READ (A measurement routine does not require Setup): with no record the
 * button is "Channel <n>" and its dot. Labels only: nothing measured depends on
 * them.
 *
 * csrMulti 1 makes it a choice of several, any number on, each channel with
 * csrOn[n - 1] == 1 on as it opens, and csrNeed, unless "", the red line for a
 * checking button pressed with none on (the row is then required). 0 makes it
 * a choice of one, the first channel csrOn marks chosen, else the first button.
 * csrImage, unless 0, is the image beside the sheet, which a press moves to
 * that channel: the image OpenImage opened last, since the slots are
 * ActualChannel's.
 *
 * A channel Setup typed Lifetime map is greyed (itemNeeds 'never'), and its
 * second line says so: its pixels are lifetimes, not light, so no measurement
 * of intensity may read it. The sheet moves a choice off it and turns it off
 * in a row of several. Only Fluorescence lifetime takes the grey off, on its
 * lifetime image row (LifetimeChannelRow). With no map the row has no
 * itemNeeds at all.
 *
 * The answer comes back as <csrKey>=, read with ChannelRowTicks (several) or
 * ChannelRowPick (one).
 */
function ChannelSheetRow(csrKey, csrHead, csrText, csrMulti, csrOn, csrImage, csrNeed) {
	//The colors off the first selection listed; with none listed (a harness's
	//PathList of newArray(0)), no color, -1
	csrColors = newArray(ChannelsDetected);
	for (csr = 0; csr < ChannelsDetected; csr++) csrColors[csr] = -1;
	if (PathList.length > 0) csrColors = ChannelColorsOf(PathList[0]);
	csrLines = ChannelRecordLines();
	csrItems = "";
	csrSubs = "";
	csrRgb = "";
	csrSlots = "";
	csrOns = "";
	csrNeeds = "";
	csrAnyMap = 0;
	csrPick = -1;
	csrK = 0;
	for (csr = 0; csr < ChannelsDetected; csr++) {
		if (ChannelUsed[csr] != 1) continue;
		if (csrK > 0) {
			csrItems = csrItems + ", ";
			csrSubs = csrSubs + ", ";
			csrRgb = csrRgb + ", ";
			csrSlots = csrSlots + ", ";
			csrOns = csrOns + ", ";
			csrNeeds = csrNeeds + ", ";
		}
		csrName = "Channel " + d2s(csr + 1, 0);
		csrItems = csrItems + EndOfRunQuote(csrName);
		csrType = ChannelTypeFrom(csrLines, csr + 1);
		csrMap = 0;
		if (csrType == "Lifetime map") csrMap = 1;
		csrSub = ChannelNameFrom(csrLines, csr + 1);
		if (csrSub == "") csrSub = csrType;
		else if (csrMap == 1) csrSub = csrSub + ", lifetime map";
		csrSubs = csrSubs + EndOfRunQuote(csrSub);
		if (csrMap == 1) {
			csrNeeds = csrNeeds + "'never'";
			csrAnyMap = 1;
		} else {
			csrNeeds = csrNeeds + "''";
		}
		csrRgb = csrRgb + d2s(csrColors[csr], 0);
		csrSlot = 0;
		if (csrImage != 0) csrSlot = ActualChannel(csr + 1);
		csrSlots = csrSlots + d2s(csrSlot, 0);
		csrIsOn = 0;
		if (csr < csrOn.length) {
			if (csrOn[csr] == 1) csrIsOn = 1;
		}
		csrOns = csrOns + d2s(csrIsOn, 0);
		if (csrIsOn == 1) {
			if (csrPick < 0) csrPick = csrK;
		}
		csrK++;
	}
	csrOut = "{ key: " + EndOfRunQuote(csrKey) + ", kind: 'buttons', head: " + EndOfRunQuote(csrHead)
		+ ", text: " + EndOfRunQuote(csrText)
		+ ", items: [" + csrItems + "], subs: [" + csrSubs + "], rgb: [" + csrRgb + "]"
		+ ", image: " + d2s(csrImage, 0) + ", slots: [" + csrSlots + "]";
	if (csrAnyMap == 1) csrOut = csrOut + ", itemNeeds: [" + csrNeeds + "]";
	if (csrMulti == 1) {
		csrOut = csrOut + ", multi: true, on: [" + csrOns + "]";
		if (csrNeed != "") csrOut = csrOut + ", required: true, requiredText: " + EndOfRunQuote(csrNeed);
	} else {
		if (csrPick < 0) csrPick = 0;
		csrOut = csrOut + ", index: " + d2s(csrPick, 0);
	}
	csrOut = csrOut + " }";
	return csrOut;
}

/* Each channel's color in a selection file, indexed by original channel - 1:
 * the top of its LUT as one number, -1 where the file holds none (an RGB file
 * holds none at all). Opened hidden and closed, the image current before put
 * back; the file's own slice labels say which channel each slice holds
 * (channelPosition belongs to whatever OpenImage opened last), and a file with
 * none reads as slice c being channel c.
 */
function ChannelColorsOf(ccfPath) {
	ccfOut = newArray(ChannelsDetected);
	for (ccf = 0; ccf < ChannelsDetected; ccf++) ccfOut[ccf] = -1;
	ccfPrev = 0;
	if (nImages > 0) ccfPrev = getImageID();
	ccfWasBatch = is("Batch Mode");
	setBatchMode(true);
	open(ccfPath);
	ccfId = getImageID();
	getDimensions(ccfW, ccfH, ccfC, ccfZ, ccfT);
	if (bitDepth() != 24) {
		for (ccfS = 1; ccfS <= ccfC; ccfS++) {
			if (ccfC > 1) Stack.setPosition(ccfS, 1, 1);
			ccfLabel = getMetadata("Label");
			ccfN = ccfS;
			if (startsWith(ccfLabel, "Channel")) ccfN = parseInt(substring(ccfLabel, 7));
			if (isNaN(ccfN)) continue;
			if (ccfN < 1) continue;
			if (ccfN > ChannelsDetected) continue;
			getLut(ccfR, ccfG, ccfB);
			ccfOut[ccfN - 1] = ccfR[255] * 65536 + ccfG[255] * 256 + ccfB[255];
		}
	}
	selectImage(ccfId);
	close();
	if (!ccfWasBatch) setBatchMode(false);
	if (ccfPrev != 0) {
		if (isOpen(ccfPrev)) selectImage(ccfPrev);
	}
	return ccfOut;
}

//The Segmentation record's lines, "\r" dropped, or none when there is no record
function ChannelRecordLines() {
	crlPath = SegmentationRecordPath();
	if (crlPath == "") return newArray(0);
	crlLines = split(File.openAsString(crlPath), "\n");
	for (crl = 0; crl < crlLines.length; crl++) crlLines[crl] = replace(crlLines[crl], "\r", "");
	return crlLines;
}

/* Channel cnfN's name in the record's "Channel identity: " line, "Channel 1
 * (mitochondria), Channel 2 (lysosomes) and Channel 3 (DAPI)" as both macro 3s write it
 * (ExperimentDescriptionLines): the words inside its brackets, up to the
 * bracket before the next channel or the line's last. "" when the record has no
 * such line or the line does not name it.
 */
function ChannelNameFrom(cnfLines, cnfN) {
	cnfList = "";
	for (cnf = 0; cnf < cnfLines.length; cnf++) {
		if (startsWith(cnfLines[cnf], "Channel identity: ")) cnfList = substring(cnfLines[cnf], 18);
	}
	if (cnfList == "") return "";
	//The brackets as characters: one inside a string counts in verify.sh's balance
	cnfOpen = fromCharCode(40);
	cnfShut = fromCharCode(41);
	cnfKey = "Channel " + d2s(cnfN, 0) + " " + cnfOpen;
	cnfAt = -1;
	if (startsWith(cnfList, cnfKey)) cnfAt = 0;
	if (cnfAt < 0) {
		cnfP = indexOf(cnfList, ", " + cnfKey);
		if (cnfP >= 0) cnfAt = cnfP + 2;
	}
	if (cnfAt < 0) {
		cnfP = indexOf(cnfList, " and " + cnfKey);
		if (cnfP >= 0) cnfAt = cnfP + 5;
	}
	if (cnfAt < 0) return "";
	cnfRest = substring(cnfList, cnfAt + lengthOf(cnfKey));
	cnfEnd = lastIndexOf(cnfRest, cnfShut);
	cnfA = indexOf(cnfRest, cnfShut + ", Channel ");
	if (cnfA >= 0) cnfEnd = cnfA;
	cnfB = indexOf(cnfRest, cnfShut + " and Channel ");
	if (cnfB >= 0) {
		if (cnfA < 0) cnfEnd = cnfB;
		if (cnfB < cnfA) cnfEnd = cnfB;
	}
	if (cnfEnd < 0) return "";
	cnfOut = substring(cnfRest, 0, cnfEnd);
	return cnfOut;
}

/* Channel ctfN's Channel type in the record: Setup's channel table line,
 * "  Channel 3: included, Channel type Whole cell"
 * (ChannelTableRecord), its words after "Channel type ". "" for none.
 */
function ChannelTypeFrom(ctfLines, ctfN) {
	ctfKey = "Channel " + d2s(ctfN, 0) + ": included, Channel type ";
	ctfOut = "";
	for (ctf = 0; ctf < ctfLines.length; ctf++) {
		ctfLine = String.trim(ctfLines[ctf]);
		if (startsWith(ctfLine, ctfKey)) ctfOut = substring(ctfLine, lengthOf(ctfKey));
	}
	return ctfOut;
}

/* A row of several's answer: an array indexed by original channel - 1, 1 for
 * each channel whose button was on. The answer's 1s and 0s are the buttons in
 * order, so they are mapped back through ChannelUsed, as ChannelSheetRow laid
 * them out; a missing or short answer reads as off.
 */
function ChannelRowTicks(crtLines, crtKey) {
	crtOut = newArray(ChannelsDetected);
	crtText = GetStoredParameter(crtLines, crtKey);
	crtParts = split(crtText, ",");
	crtK = 0;
	for (crt = 0; crt < ChannelsDetected; crt++) {
		crtOut[crt] = 0;
		if (ChannelUsed[crt] != 1) continue;
		if (crtK < crtParts.length) {
			if (crtParts[crtK] == "1") crtOut[crt] = 1;
		}
		crtK++;
	}
	return crtOut;
}

/* A row of one's answer: the original channel number of the button chosen,
 * mapped back through ChannelUsed; 0 when the answer names no button.
 */
function ChannelRowPick(crpLines, crpKey) {
	crpText = GetStoredParameter(crpLines, crpKey);
	crpAt = parseInt(crpText, 10);
	if (isNaN(crpAt)) return 0;
	crpK = 0;
	for (crp = 0; crp < ChannelsDetected; crp++) {
		if (ChannelUsed[crp] != 1) continue;
		if (crpK == crpAt) return crp + 1;
		crpK++;
	}
	return 0;
}

/* The field background's sheet row, as spec text: Subtract field background,
 * a check opening on fbrOn (1 ticked: the corrected number
 * is the norm). "" when the selections carry no value, so there is nothing to
 * ask, as AddFieldBackgroundBox shows no box. FieldBackgroundRead reads it.
 */
function FieldBackgroundRow(fbrOn) {
	if (RunHasBackground != 1) return "";
	fbrValue = "false";
	if (fbrOn == 1) fbrValue = "true";
	//The words for the choice, as FieldBackgroundSetting records it
	fbrText = "Subtracts image by the most common dim pixel value (computed per field as the most common dim pixel outside of selections)";
	fbrOut = "{ key: 'background', kind: 'check', across: true, head: 'Subtract field background', value: " + fbrValue
		+ ", text: " + EndOfRunQuote(fbrText) + " }";
	return fbrOut;
}

//SubtractFieldBackground from a sheet's answer: 0 with no row, as GetFieldBackgroundBox reads none
function FieldBackgroundRead(fbdLines) {
	SubtractFieldBackground = 0;
	if (RunHasBackground != 1) return;
	fbdValue = GetStoredParameter(fbdLines, "background");
	if (fbdValue == "1") SubtractFieldBackground = 1;
}


/////////////////////////// visualization loop ///////////////////////////////
/* Each <Key>Visualization() owns its own while-loop and returns once Checkpoint
 * changes, so the stack never grows however long the operator spends tuning.
 * Dispatch() stays in the carrying macro - which compartments exist is the one
 * thing that genuinely differs between macros.
 */

//Checkpoint dropdown lists only the stages that were actually enabled
function BuildCheckpointChoices(keys, enabled) {
	bccOut = newArray(0);
	for (bc = 0; bc < keys.length; bc++) {
		if (enabled[bc] != 0) bccOut = Array.concat(bccOut, keys[bc] + " visualization");
	}
	bccOut = Array.concat(bccOut, "Measurement");
	return bccOut;
}

/* Add with AddImageNavChoice(), read into ImageNav in the order added, then call
 * HandleImageNav() after Checkpoint has been read. Getter order must mirror
 * adder order exactly.
 *
 * the guard is not padding: ImageNav is unset on the first pass and an
 * uninitialised var reads as the number 0 - handing that to addChoice as a
 * default would add "0" to the dropdown as a third option rather than be ignored.
 */
function AddImageNavChoice() {
	ainDefault = "Re-render image";
	if (ImageNav == "Assess different image") ainDefault = "Assess different image";
	Dialog.addChoice("Proceed to:", newArray("Re-render image", "Assess different image"), ainDefault);
}

/* The guard reads a global, not a literal. Comparing Checkpoint against
 * "Measurement" is one macro's vocabulary; a macro whose final checkpoint is
 * worded differently would load a new image on its way out of the loop. Unset
 * never matches, so a macro that never calls this is unaffected.
 */
function HandleImageNav() {
	if (ImageNav != "Assess different image") return;
	if (Checkpoint == MeasureCheckpoint) return;    //about to leave anyway
	LoadRandomImage();
}

//random can return exactly 1.0, which would index one past the end
function PickRandomIndex() {
	pri = floor(random * PathList.length);
	if (pri > PathList.length - 1) pri = PathList.length - 1;
	return pri;
}

//Draws a new index, avoiding the one currently loaded
function LoadRandomImage() {
	if (PathList.length < 2) return;
	lriNew = VisIndex;
	lriTries = 0;
	while (lriNew == VisIndex && lriTries < 50) {
		lriNew = PickRandomIndex();
		lriTries++;
	}
	VisIndex = lriNew;
	OpenImage(VisIndex);
	PlaceSourceWindow();
}

/* Two panes, 46% each, touching, on the bottom edge: source left, preview right.
 *
 * window size is a request, not a setting - ImageJ fits the canvas and packs the
 * frame, so two panes asked for the same width come back different widths. Both
 * placements therefore size, measure with getLocationAndSize, then move with the
 * two-argument setLocation, which relocates without re-packing. A layout
 * computed from the requested size leaves gaps and floating bottoms.
 *
 * call the right pane first: PlacePreviewWindow records its measured left edge
 * in PaneRightX and PlaceSourceWindow butts against it.
 */
function PlaceSourceWindow() {
	if (!isOpen("Original Image")) return;
	selectImage("Original Image");
	pswW = screenWidth * 0.46;
	pswH = screenHeight * 0.86;
	pswRight = PaneRightX;
	if (pswRight < 1) pswRight = screenWidth - pswW;
	setLocation(pswRight - pswW, 0, pswW, pswH);
	getLocationAndSize(pswX, pswY, pswActualW, pswActualH);
	setLocation(pswRight - pswActualW, screenHeight - pswActualH - screenHeight * 0.04);
}

function PlacePreviewWindow(title) {
	if (!isOpen(title)) return;
	selectWindow(title);
	ppwW = screenWidth * 0.46;
	ppwH = screenHeight * 0.86;
	setLocation(screenWidth - ppwW, 0, ppwW, ppwH);
	getLocationAndSize(ppwX, ppwY, ppwActualW, ppwActualH);
	PaneRightX = screenWidth - ppwActualW;
	setLocation(PaneRightX, screenHeight - ppwActualH - screenHeight * 0.04);
}


/////////////////////////// output ///////////////////////////////////////////

/* The single place the Label string is built. The Label lives in the Results
 * table only while a run builds its rows: WriteResultsCSV splits it into the
 * identifier columns the results CSV carries in its place (TidyResultsCSV,
 * ResultsLabelPattern), and Measurement processing reads those. Sub-regions
 * are therefore numbered in the order measured, with the map written by
 * WriteSettingsCSV - a region name in the Measurement position does not split.
 *
 * cleanName already carries "<Condition> Selection <n> <image>", so the
 * selection number comes from the filename macro 3 wrote.
 *
 * A bare call may not lead a concatenation: lbl = MakeLabel(...) + " x" throws
 * "Numeric return value expected". Write "" + MakeLabel(...) there.
 */
function MakeLabel(channelNumber, measurementIndex, cleanName) {
	mlOut = "Channel" + d2s(channelNumber, 0) + " Measurement" + d2s(measurementIndex, 0) + " " + cleanName;
	return mlOut;
}

/* The one pattern a Label is split by, every group required: 1 the channel,
 * 2 the measurement, 3 the condition, 4 the selection number, 5 the image.
 *
 * The condition is lazy, so it ends at the first " Selection <n> " after the
 * measurement: a condition named "T Selection 1" would split as "T", which is
 * why Setup refuses such a folder (ConditionNameClashes). The image may hold
 * one, since it comes after the selection's own.
 *
 * Cell is taken in place of Selection: an older set read from Individual
 * Cells/ is named "Cell <n> <image>" (BuildFileList). Its number goes in the
 * Selection column like any other. Measurement processing splits the Label of
 * a results file written before the identifier columns with the same pattern.
 */
function ResultsLabelPattern() {
	rlpOut = "^Channel(\\d+)\\s+Measurement(\\d+)\\s+(.+?)\\s+(?:Cell|Selection)\\s+(\\d+)\\s+(.+)$";
	return rlpOut;
}

/* Counts rows whose Label does not split (ResultsLabelPattern), before the
 * file is written. A Label format change shipped once invisibly: the macro
 * ran, the CSV looked right in a spreadsheet, and the app showed nothing on
 * upload. A count that must be zero is the only contradictor a
 * plausible-looking CSV has. The test is the split itself, so a row it passes
 * is a row TidyResultsCSV writes.
 */
function CountBadLabels() {
	cblBad = 0;
	if (nResults == 0) return 0;

	/* The column must be proven to exist before any row is read. getResultLabel on
	 * a table with no Label column throws an uncatchable Java exception - an
	 * Exception window, not a macro error, and nothing in this language can catch
	 * it. Reachable whenever Clear Results runs between the rows being built and
	 * the labels being written. Table.headings is a plain string and performs no
	 * column lookup, so it cannot throw.
	 *
	 * Returns nResults rather than 0 on failure: a file with no Label column
	 * genuinely cannot be parsed, so "every row is bad" is true, and it makes
	 * WriteResultsCSV warn instead of passing a broken file silently.
	 */
	cblHeads = Table.headings;
	if (indexOf(cblHeads, "Label") < 0) {
		print("NO LABEL COLUMN in the results table. Columns present: " + cblHeads);
		print("Measurement processing cannot read any of the " + nResults + " rows.");
		return nResults;
	}

	cblRe = ResultsLabelPattern();
	for (cb = 0; cb < nResults; cb++) {
		cblLab = getResultLabel(cb);
		if (!matches(cblLab, cblRe)) {
			cblBad++;
			if (cblBad == 1) print("First Label that cannot be read (row " + cb + "): " + cblLab);
		}
	}
	return cblBad;
}

/* One text field of a CSV: as it is, or in double quotes with each quote
 * doubled when it holds a comma or a quote, so a condition named "Ctrl, DMSO"
 * stays one field.
 */
function CsvText(ctText) {
	if (indexOf(ctText, ",") < 0 && indexOf(ctText, "\"") < 0) return ctText;
	ctOut = "\"" + replace(ctText, "\"", "\"\"") + "\"";
	return ctOut;
}

/* Where the field after the first cfN fields of a CSV line starts, or -1 when
 * the line has no more than cfN. Only for fields that hold no comma.
 */
function CsvFieldStart(cfLine, cfN) {
	cfAt = 0;
	for (cf = 0; cf < cfN; cf++) {
		cfAt = indexOf(cfLine, ",", cfAt);
		if (cfAt < 0) return -1;
		cfAt++;
	}
	return cfAt;
}

/* Rewrites the CSV saveAs("Results") has just written at trPath, while the
 * table is still open, so that its identifiers are columns of their own, first:
 *   Condition,Image,Selection,Channel,Measurement,Object,Selection_Set,<measurements>
 * Each row's Label is split with ResultsLabelPattern. The row-number and Label
 * fields at the front of each line and the Object field at its end are cut
 * off, so every measurement is the text ImageJ wrote, byte for byte.
 *
 * WHY THE TEXT AND NOT THE TABLE: Table.deleteColumn("Label") leaves the
 * Results table's Label where it is, and stops a -batch run, and a column made
 * from the parts would land to the right of every measurement, since the table
 * orders its columns by when each was made [TESTED].
 *
 * WHY THE LINES CAN BE CUT AT COMMAS: the row number is digits, saveAs writes
 * a comma in a Label as a semicolon, and Object is one word, so none of the
 * three holds a comma, and Object is the last column, made in WriteResultsCSV.
 * Each line's Label field is compared with its row's Label as saveAs writes
 * it, and its Object field with the run's, so a line that does not read as
 * its row stops the rewrite rather than taking another row's identifiers.
 *
 * Returns "" when rewritten, or why not, leaving the file as saveAs wrote it,
 * with a Label column, which Measurement processing still reads.
 *
 * The lines are collected and joined once: a CSV built by concatenation copies
 * the whole text once a row. File.openAsString gives the lines without their
 * carriage returns, so the file has LF line breaks where saveAs wrote CRLF.
 */
function TidyResultsCSV(trPath) {
	if (nResults == 0) return "";
	trText = File.openAsString(trPath);
	trLines = split(trText, "\n");
	/* A file with no heading line, which ImageJ writes with Save column headers
	 * off in its Input/Output options: the heading put back, from the table
	 */
	if (trLines.length == nResults) {
		trWant = replace(getResultLabel(0), ",", ";");
		trHead = String.getResultsHeadings;
		trHead = replace(trHead, "\t", ",");
		trHead = replace(trHead, "\n", "");
		trAt = indexOf(trHead, "Label,");
		if (trAt >= 0) {
			trHead = substring(trHead, trAt);
			if (startsWith(trLines[0], "1," + trWant + ",")) trHead = " ," + trHead;
			trLines = Array.concat(newArray(trHead), trLines);
		}
	}
	if (trLines.length != nResults + 1) {
		trWhy = "the file has " + d2s(trLines.length - 1, 0) + " lines for " + d2s(nResults, 0) + " rows";
		return trWhy;
	}
	//With row numbers saved the header opens " ,Label", without them "Label"
	trSkip = 1;
	if (startsWith(trLines[0], " ,")) trSkip = 2;
	trAt = CsvFieldStart(trLines[0], trSkip - 1);
	trEnd = CsvFieldStart(trLines[0], trSkip);
	if (trEnd < 0) return "its header has no Label and Object";
	trHead = substring(trLines[0], trAt, trEnd - 1);
	trLast = lastIndexOf(trLines[0], ",");
	trTail = substring(trLines[0], trLast + 1);
	if (trHead != "Label") return "its header does not start with Label";
	if (trTail != "Object") return "its header does not end with Object";
	trOut = newArray(nResults + 1);
	trOut[0] = "Condition,Image,Selection,Channel,Measurement,Object,Selection_Set" + substring(trLines[0], trEnd - 1, trLast);

	trRe = ResultsLabelPattern();
	trObj = ObjectColumnValue();
	trSet = SelectionSetValue();
	for (tr = 0; tr < nResults; tr++) {
		trLine = trLines[tr + 1];
		trAt = CsvFieldStart(trLine, trSkip - 1);
		trEnd = CsvFieldStart(trLine, trSkip);
		trWhy = "row " + d2s(tr + 1, 0) + " does not match its Label";
		if (trEnd < 0) return trWhy;
		trLast = lastIndexOf(trLine, ",");
		if (trLast < trEnd - 1) return trWhy;
		trLab = getResultLabel(tr);
		trWant = replace(trLab, ",", ";");
		trField = substring(trLine, trAt, trEnd - 1);
		if (lengthOf(trField) != lengthOf(trWant)) return trWhy;
		if (!startsWith(trField, trWant)) return trWhy;
		trTail = substring(trLine, trLast + 1);
		if (trTail != trObj) return trWhy;

		trCond = replace(trLab, trRe, "$3");
		trCond = CsvText(trCond);
		trImage = replace(trLab, trRe, "$5");
		trImage = CsvText(trImage);
		trIds = trCond + "," + trImage + "," + replace(trLab, trRe, "$4") + "," + replace(trLab, trRe, "$1") + "," + replace(trLab, trRe, "$2");
		trOut[tr + 1] = trIds + "," + trObj + "," + trSet + substring(trLine, trEnd - 1, trLast);
	}
	trText = String.join(trOut, "\n");
	trText = trText + "\n";
	File.saveString(trText, trPath);
	return "";
}

/* What a selection's FluoroMAP.Object stamp says, in the operator's words: Whole
 * cell, Nucleus, Other, or "not recorded" for a selection that carries none.
 */
function ObjectLabelOf(olToken) {
	if (olToken == "Cell") return "Whole cell";
	if (olToken == "Nucleus") return "Nucleus";
	if (olToken == "Other") return "Other";
	return "not recorded";
}

/* The noun for n of this run's selections, for counts an operator reads: cells
 * or nuclei where the stamp says so, selections for anything else.
 */
function ObjectNoun(onN) {
	if (RunObject == "Cell") {
		if (onN == 1) return "cell";
		return "cells";
	}
	if (RunObject == "Nucleus") {
		if (onN == 1) return "nucleus";
		return "nuclei";
	}
	if (onN == 1) return "selection";
	return "selections";
}

//The Object column's value: the stamp's token, Unknown when there is none
function ObjectColumnValue() {
	if (RunObject == "Cell") return "Cell";
	if (RunObject == "Nucleus") return "Nucleus";
	if (RunObject == "Other") return "Other";
	return "Unknown";
}

/* The Selection_Set column's value: the selections' set, then the time of the
 * Segmentation record they are measured against, "none" with no current record.
 * The app refuses to merge files that differ in it, so a CSV left from an earlier
 * segmentation, or from part way through one, cannot pair with this run's.
 */
function SelectionSetValue() {
	if (RunSet == "") return "Unknown";
	ssvRec = ProcessingRecordStamp();
	ssvRec = replace(ssvRec, "[^0-9]", "");
	if (ssvRec == "") ssvRec = "none";
	ssvOut = RunSet + "-" + ssvRec;
	return ssvOut;
}

/* What the run's notes say about its selection set, "" with nothing to say: that
 * the selections carry no set, or that Setup has changed the images since they
 * were cut (their FluoroMAP.Prepared against the ledger's Prepared= now, snPrepared
 * off the first selection). A folder with no ledger was populated by hand.
 */
function SelectionSetNote(snPrepared) {
	if (RunSet == "") return "These selections do not record which segmentation made them, so Measurement processing cannot check this file against other results files.";
	if (snPrepared == "") return "";
	DocPath = MeasurementDocFolder();
	snLedger = DocPath + "Manifests/Prepared images ledger.txt";
	if (!File.exists(snLedger)) return "";
	snLines = split(File.openAsString(snLedger), "\n");
	snNow = replace(snLines[0], "\r", "");
	if (!startsWith(snNow, "Prepared=")) return "";
	snNow = substring(snNow, 9);
	if (snNow == snPrepared) return "";
	return "WARNING: Setup has prepared the images again since these selections were made, so they come from the earlier images. To make them from the current images, run Image processing and Segmentation again.";
}

/* The settings line every routine writes under "Selections": what was measured
 * and how it was outlined, from the first selection's stamps, e.g. "Nucleus,
 * Thresholded segmentation". FluoroMAP.Outline's three values each name their
 * segmentation as the main menu's groups do: Thresholded, Cellpose (Cell
 * separation after Cellpose's Image processing) and Hand-drawn. Selections cut
 * by Cellpose before it had its own value say Thresholded. The settings CSV is
 * the record of which set a results file came from.
 */
function SelectionsSetting() {
	ssObj = ObjectLabelOf(RunObject);
	ssHow = "";
	if (RunOutline == "Thresholded") ssHow = ", Thresholded segmentation";
	if (RunOutline == "Cellpose") ssHow = ", Cellpose segmentation";
	if (RunOutline == "Hand-drawn") ssHow = ", Hand-drawn segmentation";
	ssOut = ssObj + ssHow;
	if (RunSet != "") ssOut = ssOut + ", selection set " + RunSet;
	return ssOut;
}

/* One completion dialog per run, and this is how anything extra gets into it.
 * Skipped cells, calibration notes and count mismatches accumulate here and are
 * rendered by WriteResultsCSV's dialog. Never raise a second waitForUser after
 * it.
 *
 * Through a global rather than WriteResultsCSV's signature: an argument would
 * mean editing every call site for a value most of them do not have. Unset is
 * safe - an empty string adds no message at all.
 *
 * The separator is a blank line, which in this dialog language is "\n \n"; a
 * bare "\n\n" collapses.
 */
function AddCompletionNote(text) {
	if (CompletionNotes == "") {
		CompletionNotes = text;
		return;
	}
	CompletionNotes = CompletionNotes + "\n \n" + text;
}

/* Closing sequence for every measurement macro: verify, write, tidy up, then
 * point the operator at the analysis app. The basename is passed in because two
 * routines once both wrote "Results.csv" and silently overwrote each other.
 *
 * this dialog is the only one a completed run raises. Anything else goes through
 * AddCompletionNote. The Label-format warning below is the one exception, and it
 * fires only on output the app cannot read.
 */
function WriteResultsCSV(basename, cellCount) {
	updateResults();

	/* WHAT WAS MEASURED, ON EVERY ROW: the Object column, the selections'
	 * FluoroMAP.Object (ObjectColumnValue). Measurement processing reads it as
	 * an attribute of the file, never as a measurement, and refuses to join two
	 * files measured on different objects. Written here, once over every row: a
	 * column first written on a late row backfills the earlier rows with 0
	 * [rulebook, What saveAs("Results") writes]. Made last, so it is the last
	 * column, which TidyResultsCSV moves in among the identifiers.
	 */
	wrObj = ObjectColumnValue();
	for (wro = 0; wro < nResults; wro++) setResult("Object", wro, wrObj);
	updateResults();

	wrBad = CountBadLabels();
	if (wrBad > 0) {
		waitForUser("Label format error",
			"" + wrBad + " of " + nResults + " rows have a Label that cannot be split into\n"
			+ "Condition, Image, Selection, Channel and Measurement.\n \n"
			+ "The CSV is still saved, with its Label column, so you can check it,\n"
			+ "but Measurement processing cannot read it.\n \n"
			+ "The Log window shows the first of these rows.");
	}

	/* In the measurement's own folder, _Measurement - <Name> (MeasureFolder).
	 * NOTHING IS SAVED WITH NO ROWS: updateResults above has opened the Results
	 * window, and with it open saveAs writes the heading line alone, over an
	 * earlier run's results [rulebook, What saveAs("Results") writes].
	 */
	wrDir = MeasureFolder();
	wrRows = nResults;
	if (wrRows > 0) {
		WaitUntilWritable(wrDir + basename);
		saveAs("Results", wrDir + basename);
	}

	/* THE IDENTIFIERS AS COLUMNS: the saved file rewritten with Condition,
	 * Image, Selection, Channel, Measurement and Object first and no Label, so
	 * it sorts in a spreadsheet without the app. Before the table closes, since
	 * the rewrite reads each row's Label from it. A file it cannot rewrite keeps
	 * its Label column, which the app still reads, and the run says so.
	 */
	if (wrBad == 0) {
		wrWhy = TidyResultsCSV(wrDir + basename);
		if (wrWhy != "") AddCompletionNote("The results file keeps a Label column in place of the identifier columns, because " + wrWhy + ". Measurement processing still reads it.");
	}

	/* Order is the whole point: the CSV is written from this table, so closing it
	 * one line earlier would save nothing. It closes before the dialog because the
	 * dialog ends the run, and an operator dismissing it should not be handed back
	 * a finished run's rows for the next program to inherit as its own.
	 *
	 * the log is NOT closed here, and that has not changed - but the reason has.
	 * Every routine in this family now closes it itself, on the line before it
	 * calls this, once its count cross-checks have been folded into
	 * CompletionNotes. Closing here instead would be wrong in one direction that
	 * matters: the Label check above prints when it fails, and that print
	 * re-creates the Log window carrying the one line the warning dialog tells the
	 * operator to go and read.
	 */
	close("Results");

	/* The ROI Manager is EMPTIED but not closed.
	 *
	 * Without the window, the next program that populates the manager inside
	 * batch mode loses that population when it leaves batch mode [TESTED, rulebook,
	 * ROI Manager]. A reset empties the list and leaves the window.
	 *
	 * ⚠ guarded on isOpen, NOT on roiManager("count"). Asking for the count OPENS
	 * the manager window as a side effect [TESTED], so a count-based guard would
	 * conjure the very window it is trying to leave alone - in every routine here,
	 * none of which populates the manager at all. isOpen only reads a title.
	 *
	 * Nothing in this family needs the manager: regions travel on overlays. What
	 * this clears is a population left behind by an earlier stage - cell
	 * separation ends with its last image's cells still listed - so a run ends
	 * with the window empty rather than showing someone else's work.
	 */
	if (isOpen("ROI Manager")) roiManager("reset");

	if (RunSetNote != "") AddCompletionNote(RunSetNote);
	AddOlderExtraNotes();

	/* The end-of-run window, EndOfRun: the same messages, the notes in its
	 * smaller text under them, and Proceed to Measurement processing - the
	 * manifest's next for every routine that reaches this function.
	 *
	 * The line naming where Measurement processing is in the menu is passed as
	 * menuLine: the window leaves it out while its Proceed button opens the app
	 * itself, and the fallback dialog, which has no button, still says it.
	 */
	wrcMenu = "Open it in Measurement processing, from the FluoroMAP main menu";
	wrcNoun = ObjectNoun(cellCount);
	wrcFolder = MeasureFolderName();
	wrcMsg = d2s(cellCount, 0) + " " + wrcNoun + " successfully measured\n \n"
		+ "Written to " + wrcFolder + "/" + basename + "\n" + wrcMenu;
	wrcMore = ", menuLine: " + EndOfRunQuote(wrcMenu);
	/* NOTHING MEASURED: every selection skipped (none has the mask chosen, none
	 * is calibrated in a 3D program, each records another frame rate, none fits
	 * in memory), said plainly, and the notes, which name each one skipped and
	 * why, pointed to. Every routine writes its settings and its record entry
	 * before this function. With no row there is no results file, so there is
	 * none to open in Measurement processing, and one left at that path by an
	 * earlier run is said, as AddOlderExtraNotes says an extra file.
	 */
	if (cellCount == 0) {
		wrcNone = ObjectNoun(0);
		wrcMsg = "No " + wrcNone + " were measured.";
		if (CompletionNotes != "") wrcMsg = wrcMsg + " The notes below say why each one was skipped.";
		if (wrRows == 0) {
			wrcMsg = wrcMsg + "\n \nNo results file was written.\nThe settings this run used are in "
				+ wrcFolder + " and in the Measurement record.";
			wrcMore = "";
			if (File.exists(wrDir + basename)) AddCompletionNote("The " + basename + " in " + wrcFolder + " is from an earlier run, not from this one.");
		} else {
			wrcMsg = wrcMsg + "\n \nWritten to " + wrcFolder + "/" + basename + "\n" + wrcMenu;
		}
	}
	//Exceptions only. A run where nothing went wrong adds nothing and no message
	//appears, which is what makes a note mean something.
	EndOfRun("Measurement complete", wrcMsg, CompletionNotes, wrcMore);
}

/* The family's one documentation folder: _FluoroMAP Documentation/ in the
 * results root (ResultsPath), the folder the segmentation family's DocPath
 * names. Creates nothing. Both families build "_FluoroMAP Documentation/" from
 * the same literal, which is what keeps one experiment to one documentation
 * folder.
 */
function MeasurementDocFolder() {
	return ResultsPath + "_FluoroMAP Documentation/";
}

/* The one place a measurement settings file gets its path: Measurement
 * Settings/ in the documentation folder (MeasurementDocFolder). A routine
 * writing its settings anywhere else puts macro bookkeeping in the operator's
 * own data folder.
 *
 * this is the measurement family'S answer to DocFile, not a call to it. Porting
 * DocFile here would mean porting EnsureDocFolder, WriteDocReadme and five path
 * globals with it, to classify one filename suffix. And DocFile would misfile
 * these - its .csv catch-all sends them to Diagnostics/.
 *
 * The folders are created, not assumed: a routine can be the first thing run
 * against a folder populated by hand.
 */
function MeasurementSettingsFile(fileName) {
	DocPath = MeasurementDocFolder();
	if (!File.exists(DocPath)) File.makeDirectory(DocPath);
	msDir = DocPath + "Measurement Settings/";
	if (!File.exists(msDir)) File.makeDirectory(msDir);
	msOut = msDir + fileName;
	return msOut;
}

/* Where a measurement's diagnostics go: Diagnostics/ in its own folder
 * (MeasureFolder), what nobody reads but the operator. A per-frame trace
 * belongs there and not in the results CSV: that file is one row per cell, and
 * a time axis in it would change the Label, the join and the app all at once.
 * A 3D routine's review pictures go there too.
 *
 * One function for every routine, so two hand-copies cannot drift. The folders
 * are created, not assumed: a routine can be the first thing run against a
 * folder populated by hand.
 */
function MeasurementDiagnosticsFile(fileName) {
	mdDir = MeasureFolder();
	mdDir = mdDir + "Diagnostics/";
	if (!File.exists(mdDir)) File.makeDirectory(mdDir);
	mdOut = mdDir + fileName;
	return mdOut;
}

/* The current Segmentation record, or "" when there is none: at the top of the
 * results root, where the segmentation family's ProcessingRecordPath writes it.
 *
 * DocPath is set here because it is set by every other function in this family
 * that builds a documentation path.
 */
function SegmentationRecordPath() {
	DocPath = MeasurementDocFolder();
	srpPath = ResultsPath + "_Segmentation record.txt";
	if (File.exists(srpPath)) return srpPath;
	return "";
}

/* The cell set this routine is measuring, identified by the Segmentation record
 * that describes it.
 *
 * Returns "" when there is NO current Segmentation record, and that absence is
 * the whole mechanism: segmentation retires the record the moment it starts
 * changing the cell set and mints a new one only when it finishes, so a plain
 * "_Segmentation record.txt" exists exactly when the cells on disk are fully
 * described by it.
 *
 * That is why this family needs to know nothing about manifests or staging. It
 * reads one file at the top of the results root it already walks, and the
 * boundary that keeps DocFile out of here stays intact.
 */
function ProcessingRecordStamp() {
	prsPath = SegmentationRecordPath();
	if (prsPath == "") return "";
	prsLines = split(File.openAsString(prsPath), "\n");
	for (prs = 0; prs < prsLines.length; prs++) {
		prsLine = replace(prsLines[prs], "\r", "");
		if (startsWith(prsLine, "Completed ")) return substring(prsLine, 10);
	}
	return "";
}

//Any warning the ROI run was made under, relayed verbatim rather than re-derived.
//A measurement of a partially processed dataset says so in the same words the
//Segmentation record uses, which is the only way the two cannot disagree. The
//operator's own lines (ProcessingRecordDescribed) are skipped: their words may
//hold the word WARNING.
function ProcessingRecordPartial() {
	prpPath = SegmentationRecordPath();
	if (prpPath == "") return "";
	prpOut = "";
	prpLines = split(File.openAsString(prpPath), "\n");
	for (prp = 0; prp < prpLines.length; prp++) {
		prpLine = replace(prpLines[prp], "\r", "");
		if (startsWith(prpLine, "Experiment description: ")) continue;
		if (startsWith(prpLine, "Channel identity: ")) continue;
		if (indexOf(prpLine, "WARNING:") < 0) continue;
		if (prpOut != "") prpOut = prpOut + "\n";
		prpOut = prpOut + String.trim(prpLine);
	}
	return prpOut;
}

/* What the operator wrote about the experiment in Setup's channel table, as
 * the Segmentation record's header has it: its "Experiment description: " and
 * "Channel identity: " lines, each ending in a line break, relayed verbatim as
 * the warning is. "" when the record has neither, or there is no record: a
 * routine run on selections made without Setup has nothing to quote.
 */
function ProcessingRecordDescribed() {
	prdPath = SegmentationRecordPath();
	if (prdPath == "") return "";
	prdLines = split(File.openAsString(prdPath), "\n");
	prdOut = "";
	for (prd = 0; prd < prdLines.length; prd++) {
		prdLine = replace(prdLines[prd], "\r", "");
		if (startsWith(prdLine, "Experiment description: ")) prdOut = prdOut + prdLine + "\n";
		if (startsWith(prdLine, "Channel identity: ")) prdOut = prdOut + prdLine + "\n";
	}
	return prdOut;
}

/* One routine's entry, and then the whole record rebuilt from every entry on
 * disk.
 *
 * ASSEMBLED, NEVER EDITED IN PLACE. The alternative - finding this routine's
 * section in the document and splicing over it - means eight macros doing string
 * surgery on a file a person reads, and one wrong offset silently eats somebody
 * else's entry. Rebuilding from the entry files makes re-running a routine a
 * plain overwrite of one small file.
 *
 * THE RECORD IS FOR A PERSON (guidelines, The Measurement record): keys and
 * values are what the operator set on this run, each under its field's label
 * in the order the windows asked, then how many were measured and what was
 * left out. They are not the settings CSV's rows: the CSV beside the results
 * keeps every row the results file needs read beside it, and the routine
 * builds both from the same values. A value of "" is a field this run did not
 * show, and is not written. A list joined with "; " is written in words
 * (AndList).
 *
 * ONE ENTRY PER RESULTS FOLDER (MeasureEntryName): a program measured in two
 * masks writes two folders, and keeps an entry for each, and one for a run
 * that only saves one mask for every frame. When= is the time
 * the entry was written, which orders the record and heads its section, and
 * Software= what it ran in (RecordSoftware), which the record's citation line
 * gathers as the Segmentation record's does.
 *
 * settings is what a later analysis repeats this run from (Repeat analysis):
 * key=value lines, each value exactly as the routine applied it, each key
 * under the routine's prefix (Intensity.Channels), from the routine's own
 * <prefix>RepeatSettings. Written under a "Repeat settings" line above Body,
 * so the record, built from Body, is untouched; "" writes no section.
 * AssembleMeasurementRecord gathers the current entries' sections into
 * Measurement settings.txt.
 */
function WriteMeasurementEntry(routine, keys, values, settings) {
	wmeStamp = ProcessingRecordStamp();
	wmeWhen = TimeStamp();

	wmeBody = "Routine=" + routine + "\n";
	wmeBody = wmeBody + "Against=" + wmeStamp + "\n";
	wmeBody = wmeBody + "When=" + wmeWhen + "\n";
	wmeSoft = RecordSoftware();
	wmeBody = wmeBody + "Software=" + wmeSoft + "\n";
	if (settings != "") {
		wmeSet = settings;
		if (!endsWith(wmeSet, "\n")) wmeSet = wmeSet + "\n";
		wmeBody = wmeBody + "Repeat settings\n" + wmeSet;
	}
	wmeBody = wmeBody + "Body\n";
	for (wme = 0; wme < keys.length; wme++) {
		wmeValue = "" + values[wme];
		if (wmeValue == "") continue;
		wmeValue = AndList(wmeValue);
		wmeBody = wmeBody + "  " + keys[wme] + ": " + wmeValue + "\n";
	}
	//One entry file per results folder, so re-running a routine in the same
	//mask replaces its own entry and touches nothing else.
	wmeName = MeasureEntryName(routine, settings);
	File.saveString(wmeBody, MeasurementSettingsFile(wmeName + " entry.txt"));

	AssembleMeasurementRecord();
}

/* The name of a run's entry file: the routine's record name, then whatever
 * MeasureBaseName adds after MeasureName, the mask it measured in
 * ("Intensity-Mitochondrial_Mask"), so each results folder keeps an entry of
 * its own. The record name alone without a mask, as an entry was always named.
 * A run that only saved one mask for every frame (D8, its settings' Masks
 * fixed) adds "-Fixed": it measures nothing and leaves the results of a run
 * with a mask for each frame where they are, so that run keeps its own entry
 * and Repeat analysis runs both. The name is also the run's in Measurement
 * settings.txt (AssembleMeasurementRecord).
 */
function MeasureEntryName(mtnRoutine, mtnSettings) {
	mtnBase = MeasureBaseName();
	mtnTail = substring(mtnBase, lengthOf(MeasureName));
	if (indexOf(mtnSettings, ".Masks=fixed\n") >= 0) mtnTail = mtnTail + "-Fixed";
	mtnOut = mtnRoutine + mtnTail;
	return mtnOut;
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

/* A count for the record that says what was left out: "" when it is 0, so
 * WriteMeasurementEntry writes no line, and the count otherwise.
 */
function RecordIfAny(riaN) {
	if (riaN == 0) return "";
	riaOut = d2s(riaN, 0);
	return riaOut;
}

/* The record's mask line: MaskSetting's words when the run measured in a
 * mask, "" otherwise, so no line says none (guidelines, The Measurement
 * record).
 */
function MaskRecord() {
	if (MeasureMask == "") return "";
	mrOut = MaskSetting();
	return mrOut;
}

//The record's field background line: Yes or No when the box was shown, "" when the selections carry no value and it was not
function FieldBackgroundRecord() {
	if (RunHasBackground != 1) return "";
	if (SubtractFieldBackground == 1) return "Yes";
	return "No";
}

//The record's Output line, OutputSetting's words without the file's name: "Population and per object"
function OutputRecord(orKind) {
	if (orKind == "population") return "Population";
	orOut = "Population and per object";
	if (orKind == "traces") orOut = "Population and time traces";
	if (orKind == "objecttraces") orOut = "Population and per-object time traces";
	return orOut;
}

//The record's Over time line, the summaries ticked as a list: "Mean; Slope", written "Mean and Slope"
function OverTimeRecord(otrTick) {
	otrOut = OverTimeSetting(otrTick);
	otrOut = replace(otrOut, " / ", "; ");
	return otrOut;
}

/* Rebuilds _Measurement record.txt from every entry file.
 *
 * Entries whose Against stamp does not match the current Segmentation record are
 * dropped rather than shown. Segmentation retires the whole pair when it mints a
 * new record, so a stale entry should not exist - but if one survives, showing it
 * would put a measurement of deleted cells beside one of the current cells with
 * nothing in the file to say which was which.
 *
 * IN THE ORDER THEY RAN, by each entry's When (an entry with none first, by
 * name), each headed by its record name and its time as a person reads it,
 * as the Segmentation record heads a stage, its lines two spaces in.
 *
 * THE CITATION LINE under the title, "Analyzed with " and every software the
 * entries ran in (each one's Software=) in the order they ran, joined in
 * words, as the Segmentation record's (CanonizeProcessingRecord): the
 * software this run is in when no entry names one.
 *
 * THE REPEAT SETTINGS go beside it, from the same entries: Repeat analysis
 * settings/Measurement settings.txt in the documentation folder, written for
 * a program, not a person (Repeat analysis). Its header - Format, Source (the
 * experiment folder's name), MeasuredAgainst (the record's stamp) - then a
 * section for every entry, in the order they ran: Routine.<n>=<its record
 * name>, Run.<n>=<its entry's name>, and its repeat settings. A program run on
 * two channels or in two masks has an entry for each, and each is repeated:
 * the run's name tells them apart (RepeatSettingsLines).
 * Written only against a current Segmentation record: with none, the plain
 * name would offer settings for cells that are changing, and segmentation's
 * RetireRecords has already dated the last one.
 */
function AssembleMeasurementRecord() {
	DocPath = MeasurementDocFolder();
	amrStamp = ProcessingRecordStamp();
	//An empty name resolves to the folder itself, which is also what creates it.
	amrDir = MeasurementSettingsFile("");
	//CleanFileList, never getFileList: it is the only enumeration point in either
	//family, and it is what drops the AppleDouble sidecars that a Mac-to-exFAT
	//copy leaves beside every file. One of those would parse as an entry.
	amrFiles = CleanFileList(amrDir);

	//The title and the citation line go on top once every entry is read
	amrOut = "";
	if (amrStamp == "") {
		amrOut = amrOut + "Measured against: NO CURRENT SEGMENTATION RECORD\n";
		amrOut = amrOut + "Segmentation had not finished when these ran, so they may have\n";
		amrOut = amrOut + "measured only part of the experiment.\n";
	} else {
		amrOut = amrOut + "Measured against Segmentation record " + amrStamp + "\n";
	}
	amrPartial = ProcessingRecordPartial();
	if (amrPartial != "") amrOut = amrOut + amrPartial + "\n";
	if (RunSetNote != "") amrOut = amrOut + RunSetNote + "\n";
	amrDescribed = ProcessingRecordDescribed();
	amrOut = amrOut + amrDescribed;

	//The current entries, each as "<When digits>|<file name>", sorted into the
	//order they ran
	amrKeys = newArray(0);
	for (amr = 0; amr < amrFiles.length; amr++) {
		if (!endsWith(amrFiles[amr], " entry.txt")) continue;
		amrText = File.openAsString(amrDir + amrFiles[amr]);
		amrAgainst = "";
		amrRoutine = "";
		amrWhen = "";
		amrLines = split(amrText, "\n");
		for (am2 = 0; am2 < amrLines.length; am2++) {
			amrLine = replace(amrLines[am2], "\r", "");
			if (startsWith(amrLine, "Routine=")) amrRoutine = substring(amrLine, 8);
			if (startsWith(amrLine, "Against=")) amrAgainst = substring(amrLine, 8);
			if (startsWith(amrLine, "When=")) amrWhen = substring(amrLine, 5);
		}
		if (amrRoutine == "") continue;
		if (amrAgainst != amrStamp) continue;
		if (indexOf(amrText, "\nBody\n") < 0) continue;
		amrDigits = OnlyDigits(amrWhen);
		if (amrDigits == "") amrDigits = "0";
		amrKey = newArray(amrDigits + "|" + amrFiles[amr]);
		amrKeys = Array.concat(amrKeys, amrKey);
	}
	Array.sort(amrKeys);

	amrSoft = "";
	amrRepeat = "";
	for (amr = 0; amr < amrKeys.length; amr++) {
		amrFile = substring(amrKeys[amr], indexOf(amrKeys[amr], "|") + 1);
		amrText = File.openAsString(amrDir + amrFile);
		amrRoutine = "";
		amrWhen = "";
		amrOne = "";
		amrLines = split(amrText, "\n");
		for (am2 = 0; am2 < amrLines.length; am2++) {
			amrLine = replace(amrLines[am2], "\r", "");
			if (startsWith(amrLine, "Routine=")) amrRoutine = substring(amrLine, 8);
			if (startsWith(amrLine, "When=")) amrWhen = substring(amrLine, 5);
			if (startsWith(amrLine, "Software=")) amrOne = substring(amrLine, 9);
		}
		//Each software once, joined with "; " for AndList
		if (amrOne != "") {
			if (indexOf("; " + amrSoft + "; ", "; " + amrOne + "; ") < 0) {
				if (amrSoft != "") amrSoft = amrSoft + "; ";
				amrSoft = amrSoft + amrOne;
			}
		}
		amrAt = indexOf(amrText, "\nBody\n");
		amrHead = amrRoutine;
		if (amrWhen != "") {
			amrShown = TimeShown(amrWhen);
			amrHead = amrHead + " (" + amrShown + ")";
		}
		amrOut = amrOut + "\n" + amrHead + "\n";
		amrOut = amrOut + substring(amrText, amrAt + 6);
		//Its section of the repeat settings: what is between "\nRepeat settings\n"
		//(17 characters) and Body, under its record name and its entry's name
		amrNth = d2s(amr + 1, 0);
		amrRepeat = amrRepeat + "Routine." + amrNth + "=" + amrRoutine + "\n";
		amrRunName = substring(amrFile, 0, lengthOf(amrFile) - lengthOf(" entry.txt"));
		amrRepeat = amrRepeat + "Run." + amrNth + "=" + amrRunName + "\n";
		amrFrom = indexOf(amrText, "\nRepeat settings\n");
		if (amrFrom >= 0) {
			if (amrFrom < amrAt) amrRepeat = amrRepeat + substring(amrText, amrFrom + 17, amrAt + 1);
		}
	}
	if (amrKeys.length == 0) amrOut = amrOut + "\nNo measurement recorded against this selection set.\n";

	if (amrSoft == "") amrSoft = RecordSoftware();
	amrCite = AndList(amrSoft);
	amrOut = "FluoroMAP Measurement record\nAnalyzed with " + amrCite + "\n" + amrOut;
	//Beside the Segmentation record it was measured against (SegmentationRecordPath)
	WaitUntilWritable(ResultsPath + "_Measurement record.txt");
	File.saveString(amrOut, ResultsPath + "_Measurement record.txt");

	if (amrStamp == "") return;
	amrSetDir = DocPath + "Repeat analysis settings/";
	if (!File.exists(amrSetDir)) File.makeDirectory(amrSetDir);
	amrSource = FilePath;
	if (endsWith(amrSource, "/")) amrSource = substring(amrSource, 0, lengthOf(amrSource) - 1);
	amrSource = File.getName(amrSource);
	amrSet = "Format=1\n";
	amrSet = amrSet + "Source=" + amrSource + "\n";
	amrSet = amrSet + "MeasuredAgainst=" + amrStamp + "\n";
	amrSet = amrSet + amrRepeat;
	File.saveString(amrSet, amrSetDir + "Measurement settings.txt");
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

/* Records the settings a run actually used. For a macro measuring sub-regions
 * this is not optional documentation: the Label carries "Measurement2", and this
 * file is the only record that Measurement2 meant the nucleus. Written even when
 * the operator changed nothing - "the defaults" stops being reproducible the
 * moment a default changes.
 *
 * Beside the results file, in the measurement's own folder (MeasureFolder),
 * under MeasureSettingsName, which every routine passes as basename: a
 * hand-built path lands somewhere no reader looks, and nothing errors. The
 * routine's entry in the Measurement record stays in Measurement Settings/
 * (MeasurementSettingsFile, WriteMeasurementEntry).
 */
function WriteSettingsCSV(basename, keys, values) {
	wsText = "Setting,Value\n";
	for (ws = 0; ws < keys.length; ws++) {
		//One line each, in quotes where it holds a comma (CsvText)
		wsK = "" + keys[ws];
		wsK = CsvText(wsK);
		wsV = "" + values[ws];
		wsV = replace(wsV, "\n", " ");
		wsV = CsvText(wsV);
		wsText = wsText + wsK + "," + wsV + "\n";
	}
	wsPath = MeasureFolder();
	wsPath = wsPath + basename;
	WaitUntilWritable(wsPath);
	File.saveString(wsText, wsPath);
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


/////////////////////////// measurement folders and masks ////////////////////
/* EACH MEASUREMENT WRITES TO A FOLDER OF ITS OWN in the results root,
 * _Measurement - <name>, <name> the measurement plus the mask it measured in:
 *
 *   _Measurement - <Name>/                 MeasureFolder
 *     _<Name> Results.csv                  MeasureResultsName, WriteResultsCSV
 *     <Name> Settings.csv                  MeasureSettingsName, WriteSettingsCSV
 *     Diagnostics/                         MeasurementDiagnosticsFile
 *     Masks/<mask>/<condition>/<selection>.zip   SaveSelectionMask
 *
 * <Name> is MeasureBaseName: the program's name, MeasureName, which each
 * routine declares with its type of data (Intensity, Mitochondria 3D,
 * Intensity T), then "-" and the mask the run measured in, MeasureMask, when
 * it used one (Intensity-Mitochondrial_Mask). It is unique across folders, so
 * a results file copied out, or loaded beside another in Measurement
 * processing, still says what it is. IsReservedFolder skips every such folder,
 * so no walker reads one as a condition. The Measurement record and each
 * routine's entry stay in the documentation folder (MeasurementSettingsFile),
 * where Repeat analysis reads them.
 *
 * MASKS. A thresholding measurement always saves what it
 * found, one file per selection (SaveSelectionMask), and every measurement
 * finds the masks saved for its selections (FindMasks) and asks "Use mask for
 * measurement?" before anything else (AskMaskUse). One mask per run,
 * Colocalization's too, beside which it takes a threshold per
 * channel from the other masks FindMasks finds. A mask is used only when the readouts are
 * measured, never when anything is detected (D7): a routine finds what it
 * finds over the whole selection as ever, then measures each readout over
 * the whole selection (Total), inside the selection and the mask (In), and
 * inside the selection and outside the mask (Outside), as the operator ticked
 * on its readout rows (ReadoutRows, ReadoutTicks, ReadoutColumn). The regions
 * are MaskRegions, one plane at a time, chosen with MaskRegionSelect.
 *
 * A MASK FILE HOLDS THE OBJECTS: 16-bit labels, each
 * object numbered as the saving routine's per-object file numbers it
 * (SaveSelectionMask). Every reader of regions gets it as 0/255
 * (OpenSelectionMask), and a reader of objects gets the labels
 * (OpenSelectionLabels).
 */

//The folder's name, "_Measurement - " and MeasureBaseName
function MeasureFolderName() {
	mfnBase = MeasureBaseName();
	mfnOut = "_Measurement - " + mfnBase;
	return mfnOut;
}

//Where a program's masks go: its own folder's name with no mask, _Measurement - <MeasureName>
function MaskFolderName() {
	mknOut = "_Measurement - " + MeasureName;
	return mknOut;
}

//MeasureName, then "-" and MeasureMask when the run measures in a mask
function MeasureBaseName() {
	mbnOut = MeasureName;
	if (MeasureMask != "") mbnOut = mbnOut + "-" + MeasureMask;
	return mbnOut;
}

//The folder in the results root, made when it is not there, with its slash
function MeasureFolder() {
	mfdName = MeasureFolderName();
	mfdDir = ResultsPath + mfdName + "/";
	if (!File.exists(mfdDir)) File.makeDirectory(mfdDir);
	return mfdDir;
}

//The results file's name: _<Name> Results.csv
function MeasureResultsName() {
	mrnBase = MeasureBaseName();
	mrnOut = "_" + mrnBase + " Results.csv";
	return mrnOut;
}

//The settings file's name: <Name> Settings.csv
function MeasureSettingsName() {
	msnBase = MeasureBaseName();
	msnOut = msnBase + " Settings.csv";
	return msnOut;
}

/* Selection scIndex's condition: the name of its selection folder's parent,
 * as its Label's is, so Individual Selections/, 3D Selections/, Timecourse
 * Selections/ and FRAP Series/ all give the same answer.
 */
function SelectionCondition(scIndex) {
	scDir = File.getParent(PathList[scIndex]);
	scDir = File.getParent(scDir);
	scOut = File.getName(scDir);
	return scOut;
}

//Selection sbIndex's file name without its four-character extension
function SelectionBase(sbIndex) {
	sbFile = File.getName(PathList[sbIndex]);
	sbOut = substring(sbFile, 0, lengthOf(sbFile) - 4);
	return sbOut;
}

/* Where selection mpfIndex's mask mpfMask is in the measurement folder
 * mpfFolder (its name: "_Measurement - Mitochondria"): Masks/<mask>/
 * <condition>/<the selection's name>.zip, a .zip whether the selection is a
 * .zip or an older .tif. A folder per mask, so one program saves several, as
 * Puncta count T saves Puncta_Mask_Channel2 and Puncta_Mask_Channel2_Fixed.
 */
function MaskPathFor(mpfFolder, mpfMask, mpfIndex) {
	mpfCond = SelectionCondition(mpfIndex);
	mpfBase = SelectionBase(mpfIndex);
	mpfOut = ResultsPath + mpfFolder + "/Masks/" + mpfMask + "/" + mpfCond + "/" + mpfBase + ".zip";
	return mpfOut;
}

/* SAVES SELECTION ssmIndex's MASK: the image titled ssmTitle, as this
 * measurement's mask ssmName (Mitochondrial_Mask), found on channel
 * ssmChannel (0 for none), to MaskPathFor in the program's own folder,
 * _Measurement - <MeasureName> (MaskFolderName), WHATEVER MASK THE RUN
 * MEASURES IN: what a program finds does not depend on the mask (D7), so a
 * run measured in a mask saves the same masks as a plain run, to the same
 * place, and no mask is offered twice. A thresholding routine calls it once
 * per selection on the mask it already has open, while Original Image is the
 * selection.
 *
 * WHAT IS SAVED: THE OBJECTS AS LABELS, 16-bit, 0 the
 * background and every other value one object's number, the size of the
 * selection's crop, with every z plane and frame Original Image has and one
 * channel; cleared outside the selection's outline; with Original Image's
 * calibration and frame interval; stamped FluoroMAP.Mask (ssmName),
 * FluoroMAP.Mask.Channel, FluoroMAP.Mask.Program (MeasureName) and the
 * selection's own FluoroMAP.SelectionSet and FluoroMAP.Object, which FindMasks
 * reads.
 *
 * ssmTitle is the routine's label image, 8- or 16-bit, and its values are
 * saved as they are: an 8-bit one is made 16-bit, which keeps them. THE
 * NUMBERING IS THE ROUTINE'S, the one its per-object file numbers
 * Object_Number by, so label N of a mask is row N of that file. A routine
 * numbers a z stack's objects through the stack, and a time series' frame by
 * frame. A one-object mask (Nuclear_Mask) is label 1. A 32-bit or RGB image
 * is refused, 0, since its values are not labels. The outline is cleared by
 * Make Inverse and Set 0 (rulebook: clears outside a selection without the
 * background colour), guarded for an outline that covers the whole frame.
 *
 * Nothing is saved, and 0 returned, when ssmTitle is not one channel of
 * Original Image's size, z planes and frames (MaskSaveFits). ssmTitle itself
 * is untouched, and left current: a copy is saved, through
 * SaveSelectionMaskHere, which a caller that closes ssmTitle next calls
 * instead. Returns 1 when saved.
 */
function SaveSelectionMask(ssmTitle, ssmName, ssmChannel, ssmIndex) {
	ssmFits = MaskSaveFits(ssmTitle);
	if (ssmFits == 0) return 0;
	selectImage(ssmTitle);
	run("Select None");
	run("Duplicate...", "title=[FluoroMAP Mask Save] duplicate");
	ssmId = getImageID();
	ssmOut = SaveSelectionMaskHere("FluoroMAP Mask Save", ssmName, ssmChannel, ssmIndex);
	selectImage(ssmId);
	close();
	selectImage(ssmTitle);
	return ssmOut;
}

/* 1 when the image titled msfTitle can be saved as a selection's mask: open,
 * 8- or 16-bit, one channel of Original Image's size, z planes and frames.
 * Leaves msfTitle current when both are open.
 */
function MaskSaveFits(msfTitle) {
	if (!isOpen(msfTitle)) return 0;
	if (!isOpen("Original Image")) return 0;
	selectImage("Original Image");
	getDimensions(msfW, msfH, msfC, msfZ, msfT);
	selectImage(msfTitle);
	getDimensions(msfMw, msfMh, msfMc, msfMz, msfMt);
	msfFits = 1;
	if (msfMw != msfW) msfFits = 0;
	if (msfMh != msfH) msfFits = 0;
	if (msfMc != 1) msfFits = 0;
	if (msfMz != msfZ) msfFits = 0;
	if (msfMt != msfT) msfFits = 0;
	msfDepth = bitDepth();
	if (msfDepth != 8 && msfDepth != 16) msfFits = 0;
	return msfFits;
}

/* SaveSelectionMask's file, written from the image titled ssmTitle itself
 * rather than a copy, for a caller that closes it next: a label series is
 * then never held twice while it saves. ssmTitle is made 16-bit, cleared
 * outside the outline and stamped, as SaveSelectionMask's copy is, and saved
 * under the copy's title, "FluoroMAP Mask Save", as the copy is; then it
 * takes ssmTitle back and is left current, for the caller to close. Nothing
 * is saved, 0 returned and ssmTitle left as it was when MaskSaveFits refuses
 * it. Returns 1 when saved.
 *
 * THE FILE IS SAVESELECTIONMASK'S, BYTE FOR BYTE. Duplicate stamps its copy
 * with the property UniqueName, true, unless the image is a hyperstack or a
 * composite (rulebook, Image properties), so this does the same. A one-plane
 * image is saved from a copy, through SaveSelectionMask: Duplicate's copy of
 * one plane also carries the plane's label as the property Slice_Label
 * (rulebook), and a plane is cheap to copy.
 */
function SaveSelectionMaskHere(ssmTitle, ssmName, ssmChannel, ssmIndex) {
	ssmFits = MaskSaveFits(ssmTitle);
	if (ssmFits == 0) return 0;
	//MaskSaveFits leaves ssmTitle current. SaveSelectionMask's own copy is
	//titled FluoroMAP Mask Save, and is saved here in place
	if (nSlices == 1 && ssmTitle != "FluoroMAP Mask Save") {
		ssmOut = SaveSelectionMask(ssmTitle, ssmName, ssmChannel, ssmIndex);
		return ssmOut;
	}
	ssmStamp = 1;
	if (Stack.isHyperstack || is("composite")) ssmStamp = 0;
	selectImage("Original Image");
	getDimensions(ssmW, ssmH, ssmC, ssmZ, ssmT);
	getVoxelSize(ssmPw, ssmPh, ssmPd, ssmUnit);
	ssmInterval = Stack.getFrameInterval();
	ssmSet = Property.get("FluoroMAP.SelectionSet");
	ssmObj = Property.get("FluoroMAP.Object");
	selectImage(ssmTitle);
	ssmId = getImageID();
	rename("FluoroMAP Mask Save");
	if (bitDepth() == 8) run("16-bit");
	run("Select None");
	ssmHave = CellOutlineOn("FluoroMAP Mask Save");
	selectImage(ssmId);
	if (ssmHave) {
		run("Make Inverse");
		if (selectionType() >= 0) run("Set...", "value=0 stack");
	}
	run("Select None");
	resetMinAndMax();
	run("Remove Overlay");
	setVoxelSize(ssmPw, ssmPh, ssmPd, ssmUnit);
	if (ssmT > 1) Stack.setFrameInterval(ssmInterval);
	if (ssmStamp == 1) Property.set("UniqueName", "true");
	Property.set("FluoroMAP.Mask", ssmName);
	ssmChanText = d2s(ssmChannel, 0);
	Property.set("FluoroMAP.Mask.Channel", ssmChanText);
	Property.set("FluoroMAP.Mask.Program", MeasureName);
	Property.set("FluoroMAP.SelectionSet", ssmSet);
	Property.set("FluoroMAP.Object", ssmObj);
	//File.makeDirectory makes one folder, so each level in turn
	ssmFolder = MaskFolderName();
	ssmDir = ResultsPath + ssmFolder + "/";
	if (!File.exists(ssmDir)) File.makeDirectory(ssmDir);
	ssmDir = ssmDir + "Masks/";
	if (!File.exists(ssmDir)) File.makeDirectory(ssmDir);
	ssmDir = ssmDir + ssmName + "/";
	if (!File.exists(ssmDir)) File.makeDirectory(ssmDir);
	ssmCond = SelectionCondition(ssmIndex);
	ssmDir = ssmDir + ssmCond + "/";
	if (!File.exists(ssmDir)) File.makeDirectory(ssmDir);
	ssmPath = MaskPathFor(ssmFolder, ssmName, ssmIndex);
	selectImage(ssmId);
	saveAs("ZIP", ssmPath);
	rename(ssmTitle);
	return 1;
}

/* ONE MASK FOR EVERY FRAME: selection sfmIndex's
 * objects found once, on its mean over time (MeanAsOriginal), the one-plane
 * label image titled sfmTitle, saved as the same objects on every frame of
 * Original Image, the series, under the mask's own name with _Fixed added
 * (FixedMaskName: Mitochondrial_Mask_Fixed, Puncta_Mask_Channel2_Fixed), so a
 * mask for each frame and one for every frame sit side by side. It stays a
 * time series mask made from the selection's own time series: the file has
 * every frame, so FindMasks' axis check and OpenSelectionMask's frame for
 * frame match pass unchanged. Stamped FluoroMAP.Mask.Fixed, the number of
 * frames the mean was taken over, which FindMasks reads (MaskEntryFixed); its
 * other stamps, its labels' numbering and the clearing outside the outline are
 * SaveSelectionMask's, and SaveSelectionMaskHere saves the frames built
 * here, not a copy of them. A SERIES WITH Z PLANES (a Z-stacks +
 * T-series program's) takes a one-channel, one-frame label z stack of the
 * series' planes, each plane added into that plane of every frame, so the
 * file holds the series' planes and frames, the same labels on every frame.
 * sfmTitle (8- or 16-bit) is untouched and
 * left current. Returns SaveSelectionMaskHere's answer, or 0 with nothing saved
 * when sfmTitle is not one channel and one frame of the series' size and
 * planes, or the series has one frame.
 */
function SaveFixedMask(sfmTitle, sfmName, sfmChannel, sfmIndex) {
	if (!isOpen(sfmTitle)) return 0;
	if (!isOpen("Original Image")) return 0;
	selectImage("Original Image");
	getDimensions(sfmW, sfmH, sfmC, sfmZ, sfmT);
	selectImage(sfmTitle);
	getDimensions(sfmMw, sfmMh, sfmMc, sfmMz, sfmMt);
	sfmFits = 1;
	if (sfmMw != sfmW) sfmFits = 0;
	if (sfmMh != sfmH) sfmFits = 0;
	if (sfmMc * sfmMt != 1) sfmFits = 0;
	if (sfmMz != sfmZ) sfmFits = 0;
	if (sfmT < 2) sfmFits = 0;
	if (sfmFits == 0) return 0;
	sfmDepth = bitDepth();
	if (sfmDepth != 8 && sfmDepth != 16) return 0;
	sfmAt = 1;
	if (sfmZ > 1) sfmAt = getSliceNumber();
	run("Select None");
	/* Each plane added into that plane of each frame of an empty stack, exact on
	 * whole numbers: imageCalculator without "stack" works on each image's
	 * current plane
	 */
	newImage("FluoroMAP Fixed Frames", d2s(sfmDepth, 0) + "-bit black", sfmW, sfmH, 1, sfmZ, sfmT);
	sfmId = getImageID();
	for (sfm = 1; sfm <= sfmT; sfm++) {
		for (sfz = 1; sfz <= sfmZ; sfz++) {
			if (sfmZ > 1) {
				selectImage(sfmTitle);
				setSlice(sfz);
			}
			selectImage(sfmId);
			Stack.setPosition(1, sfz, sfm);
			imageCalculator("Add", "FluoroMAP Fixed Frames", sfmTitle);
		}
	}
	if (sfmZ > 1) {
		selectImage(sfmTitle);
		setSlice(sfmAt);
	}
	selectImage(sfmId);
	Stack.setPosition(1, 1, 1);
	//Saved with every other property it carries, and closed below
	sfmFrames = d2s(sfmT, 0);
	Property.set("FluoroMAP.Mask.Fixed", sfmFrames);
	sfmFixed = FixedMaskName(sfmName);
	sfmOut = SaveSelectionMaskHere("FluoroMAP Fixed Frames", sfmFixed, sfmChannel, sfmIndex);
	selectImage(sfmId);
	close();
	selectImage(sfmTitle);
	return sfmOut;
}

//A mask's name as one mask for every frame: Mitochondrial_Mask_Fixed (SaveFixedMask)
function FixedMaskName(fmnName) {
	fmnOut = fmnName + "_Fixed";
	return fmnOut;
}

/* 1 when FindMasks' entry mefEntry is one mask for every frame (its sixth
 * field, the frames its mean was taken over, is above 0), 0 for a mask for
 * each frame
 */
function MaskEntryFixed(mefEntry) {
	mefParts = split(mefEntry, "|");
	if (mefParts.length < 6) return 0;
	mefN = parseInt(mefParts[5]);
	if (isNaN(mefN)) return 0;
	if (mefN > 0) return 1;
	return 0;
}

/* THE MASKS THESE SELECTIONS CAN BE MEASURED IN: one entry per mask, each a
 * folder under a measurement folder's Masks/, "<measurement folder>|<mask>|
 * <channel>|<program>|<how many selections have one>|<fixed>", fixed the
 * frames one mask for every frame was made from the mean of (its
 * FluoroMAP.Mask.Fixed, SaveFixedMask) and 0 for a mask for each frame
 * (MaskEntryFixed reads it). A mask is offered when
 * one of its files, read for its stamps, carries its folder's name as
 * FluoroMAP.Mask, this run's FluoroMAP.SelectionSet (RunSet) and the
 * selections' own axes: z planes when they have z planes, frames when they
 * have frames. So a mask from an earlier segmentation, or from another type of
 * data, is never offered. A routine's own masks (FluoroMAP.Mask.Program is
 * MeasureName) are not offered to it, nor a mask none of these selections
 * has. Opens files hidden and closes them; batch mode is restored as it was.
 */
function FindMasks() {
	fmOut = newArray(0);
	if (PathList.length == 0) return fmOut;
	fmList = CleanFileList(ResultsPath);
	//No measurement folder holding masks: nothing to open, a time series or a
	//z stack included
	fmAny = 0;
	for (fma = 0; fma < fmList.length; fma++) {
		fmaEntry = fmList[fma];
		fmaLow = toLowerCase(fmaEntry);
		if (startsWith(fmaLow, "_measurement - ")) {
			if (File.isDirectory(ResultsPath + fmaEntry + "Masks/")) fmAny = 1;
		}
	}
	if (fmAny == 0) return fmOut;
	fmWasBatch = is("Batch Mode");
	setBatchMode(true);
	open(PathList[0]);
	getDimensions(fmW, fmH, fmC, fmZ, fmT);
	close();
	for (fm = 0; fm < fmList.length; fm++) {
		fmEntry = fmList[fm];
		if (!endsWith(fmEntry, "/")) continue;
		fmLow = toLowerCase(fmEntry);
		if (!startsWith(fmLow, "_measurement - ")) continue;
		fmFolder = substring(fmEntry, 0, lengthOf(fmEntry) - 1);
		fmMasks = ResultsPath + fmFolder + "/Masks/";
		if (!File.isDirectory(fmMasks)) continue;
		fmKinds = CleanFileList(fmMasks);
		for (fk = 0; fk < fmKinds.length; fk++) {
			fmKind = fmKinds[fk];
			if (!endsWith(fmKind, "/")) continue;
			fmKind = substring(fmKind, 0, lengthOf(fmKind) - 1);
			/* How many of these selections have a file here, and the stamps of
			 * the first that carries this run's selection set and the folder's
			 * name. A file of an earlier set (segmentation clears selections,
			 * never a measurement's folder) is passed over and the next tried,
			 * up to 25, so a stale first file hides no fresh mask; each
			 * selection's own file is held to the set again when it is opened
			 * (OpenSelectionMask), so a stale one is skipped by name.
			 */
			fmCount = 0;
			fmFound = 0;
			fmTried = 0;
			for (fmi = 0; fmi < PathList.length; fmi++) {
				fmPath = MaskPathFor(fmFolder, fmKind, fmi);
				if (!File.exists(fmPath)) continue;
				fmCount++;
				if (fmFound == 1) continue;
				if (fmTried >= 25) continue;
				fmTried++;
				open(fmPath);
				getDimensions(fmMw, fmMh, fmMc, fmMz, fmMt);
				fmName = Property.get("FluoroMAP.Mask");
				fmChan = Property.get("FluoroMAP.Mask.Channel");
				fmProg = Property.get("FluoroMAP.Mask.Program");
				fmSet = Property.get("FluoroMAP.SelectionSet");
				fmFixed = Property.get("FluoroMAP.Mask.Fixed");
				close();
				//Exact, not ==, which ignores case: the name is a folder's
				fmSame = 0;
				if (startsWith(fmName, fmKind)) {
					if (lengthOf(fmName) == lengthOf(fmKind)) fmSame = 1;
				}
				if (fmSame == 1) {
					if (fmSet == RunSet) fmFound = 1;
				}
			}
			if (fmFound == 0) continue;
			if (fmProg == MeasureName) continue;
			fmSelZ = 0;
			if (fmZ > 1) fmSelZ = 1;
			fmMaskZ = 0;
			if (fmMz > 1) fmMaskZ = 1;
			if (fmSelZ != fmMaskZ) continue;
			fmSelT = 0;
			if (fmT > 1) fmSelT = 1;
			fmMaskT = 0;
			if (fmMt > 1) fmMaskT = 1;
			if (fmSelT != fmMaskT) continue;
			//Never "": split drops an empty last field
			fmFixedN = parseInt("" + fmFixed);
			if (isNaN(fmFixedN)) fmFixedN = 0;
			fmItem = fmFolder + "|" + fmName + "|" + fmChan + "|" + fmProg + "|" + d2s(fmCount, 0) + "|" + d2s(fmFixedN, 0);
			fmOut = Array.concat(fmOut, fmItem);
		}
	}
	if (!fmWasBatch) setBatchMode(false);
	return fmOut;
}

/* One mask FindMasks found, in words for a window: "Mitochondria, channel 2",
 * and one mask for every frame "Mitochondria T, channel 2, one mask for every
 * frame made once from the mean over time". How many selections have it is
 * said only when some have none, "Mitochondria, channel 2, for 10 of 12
 * selections" (every selection is the usual case).
 * mftParts is the entry split at "|".
 */
function MaskFoundText(mftParts) {
	mftOut = mftParts[3];
	mftChan = mftParts[2];
	if (mftChan != "") {
		if (mftChan != "0") {
			//Puncta count's own names hold their channel ("Puncta_Channel2 T"), which is said once
			mftOut = replace(mftOut, "_Channel" + mftChan, "");
			mftOut = mftOut + ", channel " + mftChan;
		}
	}
	if (mftParts.length > 5) {
		mftFixed = parseInt(mftParts[5]);
		if (isNaN(mftFixed)) mftFixed = 0;
		if (mftFixed > 0) mftOut = mftOut + ", one mask for every frame made once from the mean over time";
	}
	mftHave = parseInt(mftParts[4]);
	if (isNaN(mftHave) || mftHave != PathList.length) {
		mftAll = d2s(PathList.length, 0);
		mftNoun = ObjectNoun(PathList.length);
		mftOut = mftOut + ", for " + mftParts[4] + " of " + mftAll + " " + mftNoun;
	}
	return mftOut;
}

/* THE MASKS WINDOW, a routine's first window, asked only
 * when FindMasks finds a mask for these selections. A choice of two
 * (OptionsSheet.choice) titled Masks, Measure with a mask and Measure without
 * a mask, with the masks found listed over the buttons. A MASK IS AN OPTION,
 * NOT A RECOMMENDATION: the window says what a saved
 * mask is for over everything, the buttons have no line under them, neither
 * is filled or on Enter (neutral), and it opens in the middle of the screen
 * (middle), as does Mask selection after it. With one mask, Measure with a
 * mask takes it; with several, Mask selection follows, a sheet of them with
 * none picked to start, and one is picked (D5: one mask per run), or Back
 * shows the Masks window again. Sets MeasureMask and MeasureMaskFrom, the
 * mask's name and its folder's, both "" for none. A harness answers through
 * the Java properties fluoromap.scripted.maskuse (the choice's answer,
 * "button=Measure with a mask") and fluoromap.scripted.maskpick (the
 * sheet's, "pick=k1\nbutton=Continue"); Back with the choice scripted is no
 * mask, since the same answers would only repeat.
 */
function AskMaskUse() {
	MeasureMask = "";
	MeasureMaskFrom = "";
	amuFound = FindMasks();
	if (amuFound.length == 0) return;
	amuItems = "";
	for (amu = 0; amu < amuFound.length; amu++) {
		amuParts = split(amuFound[amu], "|");
		amuText = MaskFoundText(amuParts);
		if (amuItems != "") amuItems = amuItems + ", ";
		amuItems = amuItems + "{ head: " + EndOfRunQuote(amuParts[1]) + ", text: " + EndOfRunQuote(amuText) + " }";
	}
	amuHead = "Masks saved for these selections";
	if (amuFound.length == 1) amuHead = "Mask saved for these selections";
	//A line a sentence: the window's note does not wrap
	amuAbout = "FluoroMAP saves masks from thresholding measurements.\n"
		+ "These masks may be used to define regions in subsequent measurements.\n"
		+ "Choosing a mask allows you to measure inside or outside the specified region";
	amuSpec = "{ title: 'Masks', note: " + EndOfRunQuote(amuAbout)
		+ ", list: { head: " + EndOfRunQuote(amuHead) + ", items: [" + amuItems + "], foot: '' }"
		+ ", choices: [ { label: 'Measure with a mask', note: '' }, { label: 'Measure without a mask', note: '' } ]";
	amuSpec = amuSpec + ", neutral: true, middle: true }";
	amuRows = "";
	for (amk = 0; amk < amuFound.length; amk++) {
		amkParts = split(amuFound[amk], "|");
		amkText = MaskFoundText(amkParts);
		if (amuRows != "") amuRows = amuRows + ", ";
		amuRows = amuRows + "{ key: 'k" + d2s(amk, 0) + "', kind: 'option', head: " + EndOfRunQuote(amkParts[1])
			+ ", text: " + EndOfRunQuote(amkText) + " }";
	}
	amuSheet = "{ title: 'Mask selection', note: 'Select the mask to use for measurement'"
		+ ", banner: '', refuse: '', rows: [" + amuRows + "], pick: '', pickText: 'Choose a mask first.'"
		+ ", buttons: [ { label: 'Continue', check: true }, 'Back' ], middle: true }";
	amuScripted = call("java.lang.System.getProperty", "fluoromap.scripted.maskuse", "");
	amuPickScripted = call("java.lang.System.getProperty", "fluoromap.scripted.maskpick", "");
	//Until a mask is picked or none is wanted: Back on Mask selection asks again
	amuPick = -1;
	while (amuPick < 0) {
		amuOut = SheetAsk("OptionsSheet.choice(" + amuSpec + ")", amuScripted);
		amuLines = split(amuOut, "\n");
		amuButton = GetStoredParameter(amuLines, "button");
		if (amuButton != "Measure with a mask") return;
		amuPick = 0;
		if (amuFound.length > 1) {
			amuPickOut = SheetAsk("OptionsSheet.show(" + amuSheet + ")", amuPickScripted);
			amuPickLines = split(amuPickOut, "\n");
			amuPickButton = GetStoredParameter(amuPickLines, "button");
			if (amuPickButton == "Back") {
				if (amuScripted != "") return;
				amuPick = -1;
			} else {
				amuKey = GetStoredParameter(amuPickLines, "pick");
				if (!startsWith(amuKey, "k")) {
					close("*");
					exit("No mask was chosen.");
				}
				amuPick = parseInt(substring(amuKey, 1));
				if (isNaN(amuPick)) amuPick = 0;
				if (amuPick < 0) amuPick = 0;
				if (amuPick >= amuFound.length) amuPick = 0;
			}
		}
	}
	amuChosen = split(amuFound[amuPick], "|");
	MeasureMaskFrom = amuChosen[0];
	MeasureMask = amuChosen[1];
}

/* The mask this run measures in, for a routine's repeat settings: "<folder>|
 * <mask>", or "" for none. MaskRepeatApply takes it back.
 */
function MaskRepeatValue() {
	if (MeasureMask == "") return "";
	mrvOut = MeasureMaskFrom + "|" + MeasureMask;
	return mrvOut;
}

/* A repeat's mask (Repeat analysis): the one the first analysis measured in,
 * mraValue as MaskRepeatValue wrote it, when it is saved for these
 * selections; "" measures in none. A mask that is not there stops the
 * routine, naming it, as a stored channel these selections do not carry does.
 */
function MaskRepeatApply(mraValue) {
	MeasureMask = "";
	MeasureMaskFrom = "";
	if (mraValue == "") return;
	mraWant = split(mraValue, "|");
	if (mraWant.length < 2) return;
	mraFound = FindMasks();
	for (mra = 0; mra < mraFound.length; mra++) {
		mraParts = split(mraFound[mra], "|");
		mraFolder = mraParts[0];
		mraName = mraParts[1];
		if (mraFolder == mraWant[0]) {
			if (mraName == mraWant[1]) {
				MeasureMaskFrom = mraFolder;
				MeasureMask = mraName;
			}
		}
	}
	if (MeasureMask != "") return;
	close("*");
	exit("The first analysis measured in " + mraWant[1] + ", from " + mraWant[0] + ",\n"
		+ "and it is not saved for these selections.\n \n"
		+ "Run the measurement that saves it first, or repeat without it.");
}

//The mask in words, for a settings file: "None", or the mask and its folder.
//No comma, which the settings file's CsvText puts in quotes
function MaskSetting() {
	if (MeasureMask == "") return "None";
	msOut = MeasureMask + " from " + MeasureMaskFrom;
	return msOut;
}

/* Opens selection osmIndex's mask osmMask from the measurement folder
 * osmFolder as osmTitle, hidden as the caller's batch mode leaves it, and
 * returns 1 when it is there, has Original Image's width, height, z planes
 * and frames, and carries this run's selection set (RunSet) and the mask's
 * own name; otherwise closes it and returns 0, and the routine skips the
 * selection by name (Skips rather than substitutes). Leaves osmTitle current.
 * A routine measuring in its run's mask passes MeasureMaskFrom and MeasureMask.
 *
 * WHAT A READER GETS: 8-bit 0/255, every object 255, on every plane and frame,
 * with the file's calibration and stamps, so every reader's set algebra on
 * 0/255 holds whatever the file is. A mask saved as labels (16-bit,
 * SaveSelectionMask) is made 0/255 here, every nonzero value 255. A 0/255 mask
 * saved before labels is opened as it is. A reader that wants the objects
 * themselves opens them with OpenSelectionLabels.
 */
function OpenSelectionMask(osmFolder, osmMask, osmIndex, osmTitle) {
	osmOk = OpenSelectionFile(osmFolder, osmMask, osmIndex, osmTitle);
	if (osmOk == 0) return 0;
	if (bitDepth() != 8) {
		setThreshold(1, 65535);
		if (nSlices > 1) run("Convert to Mask", "method=Default background=Dark black");
		else run("Convert to Mask");
		run("Select None");
	}
	return 1;
}

/* SELECTION osIndex's MASK osMask AS ITS OBJECTS, opened as osTitle by
 * OpenSelectionFile's rules and left current: 1 when the file holds labels
 * (16-bit, each object its own number as the routine that saved it numbered
 * it, SaveSelectionMask), 2 when it is a 0/255 mask saved before labels, every
 * object 255, which the caller labels itself as it labelled such masks, and 0
 * when it is missing or does not fit (closed). A label mask's values are left
 * as they are, so label N is the saving routine's Object_Number N.
 */
function OpenSelectionLabels(osFolder, osMask, osIndex, osTitle) {
	osOk = OpenSelectionFile(osFolder, osMask, osIndex, osTitle);
	if (osOk == 0) return 0;
	if (bitDepth() == 8) return 2;
	return 1;
}

/* A file opened as open() opens it, and a ZIP (a selection or a mask saved
 * with saveAs("ZIP")) through the compiled ZIP opener (Shared scripts/Zip
 * open.groovy), the image left current. ImageJ's own ZIP route keeps every
 * block of the inflated file while it reads the planes, so at the end of the
 * read it holds the file and the image together, about twice the image. The
 * opener reads the header as ImageJ does, then the planes from a fresh stream
 * of the same entry, through ImageJ's own openTiff2: the same image, with
 * every property, label, overlay, LUT and range. An answer that does not
 * start OK| (a file the opener cannot read) opens it with open() after all,
 * as before, so every file opens as it always did. So does every file when
 * the program was not given FluoroMAP's folder (ZipOpenerFound), a harness
 * that passes something else: the main menu always passes it, and verify.sh's
 * helper_files fails a repository missing a helper a program loads by name.
 */
function OpenZipPlain(ozPath) {
	if (!endsWith(toLowerCase(ozPath), ".zip")) {
		open(ozPath);
		return;
	}
	if (ZipOpenerOn < 0) ZipOpenerOn = ZipOpenerFound();
	if (ZipOpenerOn == 0) {
		open(ozPath);
		return;
	}
	//Assigned: a bare call() prints what it returns to the Log
	ozOld = call("java.lang.System.setProperty", "fluoromap.zipopen.args", "open|" + ozPath);
	ozOut = call("ij.IJ.getProperty", "fluoromap.zipopen.obj");
	if (!startsWith(ozOut, "OK|")) {
		open(ozPath);
		return;
	}
	ozPart = split(ozOut, "|");
	selectImage(parseInt(ozPart[1]));
}

/* 1 when this run's argument is FluoroMAP's folder, an installation (its
 * Build.txt) or the repository (its Shared scripts/Zip open.groovy), with the
 * ZIP opener loaded from it (CompiledLoad); 0 when it is neither, and
 * OpenZipPlain opens every file with open(). Called once a run, by
 * OpenZipPlain, into ZipOpenerOn.
 */
function ZipOpenerFound() {
	zfRoot = replace(getArgument(), "\\\\", "/");
	if (zfRoot == "") return 0;
	if (!endsWith(zfRoot, "/")) zfRoot = zfRoot + "/";
	zfOn = 0;
	if (File.exists(zfRoot + "Build.txt")) zfOn = 1;
	if (File.exists(zfRoot + "Shared scripts/Zip open.groovy")) zfOn = 1;
	if (zfOn == 1) CompiledLoad("Zip open.groovy", "FluoroMapZipOpen", "zipopen", "ZIP opener");
	return zfOn;
}

/* The mask file of selection osmIndex, its mask osmMask from the measurement
 * folder osmFolder, opened as osmTitle as it was saved, and held to the
 * selection: OpenSelectionMask's and OpenSelectionLabels' checks. 1 open and
 * current, or 0 and closed.
 */
function OpenSelectionFile(osmFolder, osmMask, osmIndex, osmTitle) {
	osmPath = MaskPathFor(osmFolder, osmMask, osmIndex);
	if (!File.exists(osmPath)) return 0;
	if (!isOpen("Original Image")) return 0;
	selectImage("Original Image");
	getDimensions(osmW, osmH, osmC, osmZ, osmT);
	OpenZipPlain(osmPath);
	rename(osmTitle);
	osmId = getImageID();
	getDimensions(osmMw, osmMh, osmMc, osmMz, osmMt);
	osmFits = 1;
	if (osmMw != osmW) osmFits = 0;
	if (osmMh != osmH) osmFits = 0;
	if (osmMz != osmZ) osmFits = 0;
	if (osmMt != osmT) osmFits = 0;
	/* Made from these selections, not an earlier segmentation's under the same
	 * name and crop size: a measurement's folder outlives a re-segmentation,
	 * and the size check alone would let its stale mask through
	 */
	osmSet = Property.get("FluoroMAP.SelectionSet");
	if (osmSet != RunSet) osmFits = 0;
	osmName = Property.get("FluoroMAP.Mask");
	if (!startsWith(osmName, osmMask)) osmFits = 0;
	if (lengthOf(osmName) != lengthOf(osmMask)) osmFits = 0;
	if (osmFits == 0) {
		selectImage(osmId);
		close();
		return 0;
	}
	selectImage(osmId);
	return 1;
}

/* THE MASK'S TWO REGIONS ON ONE PLANE, plane mrZ, mrT of the mask image mrMask
 * (its title): In, inside the selection's outline and the mask, and Outside,
 * inside the outline and outside the mask, each added to Original Image's
 * overlay under its own name for MaskRegionSelect. Built as exact set algebra
 * on 0/255 images (rulebook, imageCalculator is exact set algebra on 0/255
 * masks): the outline filled, ANDed with the plane for In, the plane
 * subtracted from it for Outside. An empty region is not added. Returns 1 for
 * In, plus 2 for Outside, for the regions that have pixels; 0 with no outline.
 * The regions of an earlier plane of the same mask are taken off first.
 * Every nonzero pixel of the plane is in the mask: a plane of labels is made
 * 0/255 first, as OpenSelectionMask makes a label file.
 */
function MaskRegions(mrMask, mrZ, mrT) {
	MaskRegionsClear(mrMask);
	if (!isOpen("Original Image")) return 0;
	if (!isOpen(mrMask)) return 0;
	selectImage("Original Image");
	mrW = getWidth();
	mrH = getHeight();
	selectImage(mrMask);
	run("Select None");
	if (nSlices > 1) Stack.setPosition(1, mrZ, mrT);
	run("Duplicate...", "title=[FluoroMAP Mask Plane]");
	mrPlane = getImageID();
	if (bitDepth() != 8) {
		setThreshold(1, 65535);
		run("Convert to Mask");
		run("Select None");
	}
	newImage("FluoroMAP Mask Outline", "8-bit black", mrW, mrH, 1);
	mrOutline = getImageID();
	mrHave = CellOutlineOn("FluoroMAP Mask Outline");
	mrCode = 0;
	if (mrHave) {
		selectImage(mrOutline);
		setColor(255);
		fill();
		run("Select None");
		imageCalculator("AND create", mrOutline, mrPlane);
		mrIn = getImageID();
		imageCalculator("Subtract create", mrOutline, mrPlane);
		mrOut = getImageID();
		mrInName = "FluoroMAP in|" + mrMask;
		mrOutName = "FluoroMAP outside|" + mrMask;
		mrInHas = MaskRegionAdd(mrIn, mrInName);
		mrOutHas = MaskRegionAdd(mrOut, mrOutName);
		if (mrInHas == 1) mrCode = mrCode + 1;
		if (mrOutHas == 1) mrCode = mrCode + 2;
		selectImage(mrIn);
		close();
		selectImage(mrOut);
		close();
	}
	selectImage(mrOutline);
	close();
	selectImage(mrPlane);
	close();
	selectImage("Original Image");
	run("Select None");
	return mrCode;
}

/* The 255 pixels of the 0/255 image mraId, as a selection added to Original
 * Image's overlay named mraName, with no position, so it covers every channel.
 * 0, and nothing added, when it has none (rulebook: Create Selection on a mask
 * with no foreground leaves no selection).
 */
function MaskRegionAdd(mraId, mraName) {
	selectImage(mraId);
	getRawStatistics(mraN, mraMean, mraMin, mraMax);
	if (mraMax == 0) return 0;
	setThreshold(255, 255);
	run("Create Selection");
	mraType = selectionType();
	if (mraType < 0) return 0;
	Roi.copy;
	run("Select None");
	resetThreshold();
	selectImage("Original Image");
	run("Select None");
	Roi.paste;
	Roi.setName(mraName);
	Roi.setPosition(0);
	Overlay.addSelection;
	run("Select None");
	return 1;
}

//Takes the regions of the mask mrcMask off Original Image's overlay, the outline left
function MaskRegionsClear(mrcMask) {
	if (!isOpen("Original Image")) return;
	selectImage("Original Image");
	run("Select None");
	mrcIn = "FluoroMAP in|" + mrcMask;
	mrcOut = "FluoroMAP outside|" + mrcMask;
	for (mrc = Overlay.size - 1; mrc >= 1; mrc--) {
		Overlay.activateSelection(mrc);
		mrcName = Roi.getName;
		run("Select None");
		if (mrcName == mrcIn) Overlay.removeSelection(mrc);
		if (mrcName == mrcOut) Overlay.removeSelection(mrc);
	}
	run("Select None");
}

/* One region of the selection open now, on Original Image, current: mrsPart 0
 * the whole selection (its outline, SelectionROI), 1 inside the mask mrsMask
 * and 2 outside it (MaskRegions). False, with no selection, when the region is
 * empty or was never built. Activating an overlay entry may move the image's
 * position, so set the channel after this, as a routine does after
 * SelectionROI.
 */
function MaskRegionSelect(mrsMask, mrsPart) {
	if (mrsPart == 0) {
		mrsHave = SelectionROI();
		return mrsHave;
	}
	mrsWant = "FluoroMAP outside|" + mrsMask;
	if (mrsPart == 1) mrsWant = "FluoroMAP in|" + mrsMask;
	mrsAt = -1;
	for (mrs = 1; mrs < Overlay.size; mrs++) {
		Overlay.activateSelection(mrs);
		mrsName = Roi.getName;
		run("Select None");
		if (mrsName == mrsWant) mrsAt = mrs;
	}
	if (mrsAt < 0) return false;
	Overlay.activateSelection(mrsAt);
	return true;
}

/* THE READOUT ROWS OF A ROUTINE'S SHEET, as spec text: a ticks row per
 * readout, keyed r<i>,
 * its boxes Total, In mask and Outside mask, under a section row wherever
 * rrHeads[i] is not "", each section carrying the boxes' column heads. rrOn[i]
 * is the row's boxes as they open, "1,0,0". The two mask boxes are live only
 * while the run measures in a mask (MeasureMask): without one they are greyed
 * and answer 0. Read back with ReadoutTicks. Give the first readout a heading,
 * or its boxes have none over them.
 */
function ReadoutRows(rrLabels, rrHeads, rrTexts, rrOn) {
	rrLive = "true, false, false";
	if (MeasureMask != "") rrLive = "true, true, true";
	rrOut = "";
	for (rr = 0; rr < rrLabels.length; rr++) {
		rrHead = rrHeads[rr];
		if (rrHead != "") {
			if (rrOut != "") rrOut = rrOut + ", ";
			rrOut = rrOut + "{ key: 's" + d2s(rr, 0) + "', kind: 'section', head: " + EndOfRunQuote(rrHead)
				+ ", tickHeads: ['Total', 'In mask', 'Outside mask'] }";
		}
		rrTick = rrOn[rr];
		rrValues = "";
		for (rrp = 0; rrp < 3; rrp++) {
			rrPart = ReadoutPart(rrTick, rrp);
			if (MeasureMask == "") {
				if (rrp > 0) rrPart = 0;
			}
			if (rrValues != "") rrValues = rrValues + ", ";
			if (rrPart == 1) rrValues = rrValues + "true";
			else rrValues = rrValues + "false";
		}
		rrLabel = rrLabels[rr];
		rrText = rrTexts[rr];
		if (rrOut != "") rrOut = rrOut + ", ";
		rrOut = rrOut + "{ key: 'r" + d2s(rr, 0) + "', kind: 'ticks', head: " + EndOfRunQuote(rrLabel)
			+ ", text: " + EndOfRunQuote(rrText) + ", values: [" + rrValues + "], live: [" + rrLive + "] }";
	}
	return rrOut;
}

/* The readout rows' answer, one "1,0,1" per readout in order, from the
 * sheet's lines (ReadoutRows); the two mask parts 0 while the run measures in
 * no mask, whatever the answer says.
 */
function ReadoutTicks(rtLines, rtCount) {
	rtOut = newArray(rtCount);
	for (rt = 0; rt < rtCount; rt++) {
		rtKey = "r" + d2s(rt, 0);
		rtValue = GetStoredParameter(rtLines, rtKey);
		rtA = ReadoutPart(rtValue, 0);
		rtB = ReadoutPart(rtValue, 1);
		rtC = ReadoutPart(rtValue, 2);
		if (MeasureMask == "") {
			rtB = 0;
			rtC = 0;
		}
		rtOut[rt] = d2s(rtA, 0) + "," + d2s(rtB, 0) + "," + d2s(rtC, 0);
	}
	return rtOut;
}

//Part rpPart (0 Total, 1 In, 2 Outside) of one readout's ticks, "1,0,1": 1 or 0
function ReadoutPart(rpTick, rpPart) {
	rpParts = split(rpTick, ",");
	if (rpParts.length <= rpPart) return 0;
	rpOne = rpParts[rpPart];
	if (rpOne == "1") return 1;
	return 0;
}

//How many boxes are ticked over every readout: 0 refuses the sheet
function ReadoutCount(rcTicks) {
	rcOut = 0;
	for (rc = 0; rc < rcTicks.length; rc++) {
		for (rcp = 0; rcp < 3; rcp++) {
			rcOn = ReadoutPart(rcTicks[rc], rcp);
			rcOut = rcOut + rcOn;
		}
	}
	return rcOut;
}

/* A readout's column for one part: the column itself for the whole selection
 * (part 0), and for In (1) and Outside (2) "_in_<MeasureMask>" or
 * "_outside_<MeasureMask>" put in before the unit the name ends in, so the
 * unit still ends it (Names every results column for what it measures):
 * Mean_Intensity_in_Mitochondrial_Mask, Selection_Area_in_Mitochondrial_Mask_um2,
 * Puncta_Density_in_Nuclear_Mask_per_um2,
 * Puncta_Density_in_Nuclear_Mask_per_100_um2_3D. _3D stays last.
 */
function ReadoutColumn(rocCol, rocPart) {
	if (rocPart == 0) return rocCol;
	rocWord = "_outside_";
	if (rocPart == 1) rocWord = "_in_";
	rocTail = ColumnUnitTail(rocCol);
	rocHead = substring(rocCol, 0, lengthOf(rocCol) - lengthOf(rocTail));
	rocOut = rocHead + rocWord + MeasureMask + rocTail;
	return rocOut;
}

/* The end of a column's name that names its unit, which every word put into
 * the name goes in front of, "" for none: _3D last, before it every rate
 * (_per_min, _per_100_um2; a slope of a rate carries two) and before them a
 * unit (_um2, _s), each where the name has one.
 * Selection_Area_Slope_um2_per_min ends _um2_per_min, Puncta_Density_per_um2
 * _per_um2, Puncta_Density_Slope_per_100_um2_per_min _per_100_um2_per_min,
 * Mean_Speed_Slope_um_per_s_per_min _um_per_s_per_min, Selection_Volume_um3_3D
 * _um3_3D, Mean_Intensity nothing.
 */
function ColumnUnitTail(cutName) {
	cutHead = cutName;
	cutTail = "";
	if (endsWith(cutHead, "_3D")) {
		cutHead = substring(cutHead, 0, lengthOf(cutHead) - 3);
		cutTail = "_3D";
	}
	cutRates = newArray("_per_100_um3", "_per_100_um2", "_per_um3", "_per_um2", "_per_um", "_per_s", "_per_min", "_per_frame");
	cutUnits = newArray("_um3", "_um2", "_um", "_s", "_frames");
	//Every rate the name ends in, the last first, at most four
	for (cutPass = 0; cutPass < 4; cutPass++) {
		cutFound = "";
		for (cut = 0; cut < cutRates.length; cut++) {
			if (cutFound == "") {
				if (endsWith(cutHead, cutRates[cut])) cutFound = cutRates[cut];
			}
		}
		if (cutFound == "") break;
		cutHead = substring(cutHead, 0, lengthOf(cutHead) - lengthOf(cutFound));
		cutTail = cutFound + cutTail;
	}
	cutFound = "";
	for (cut = 0; cut < cutUnits.length; cut++) {
		if (cutFound == "") {
			if (endsWith(cutHead, cutUnits[cut])) cutFound = cutUnits[cut];
		}
	}
	if (cutFound != "") cutTail = cutFound + cutTail;
	return cutTail;
}

/* The end of a run that saved masks and no results, a thresholding routine's
 * Save masks only, in place of WriteResultsCSV: the routine writes its
 * settings and record as ever first. moeCount selections had a mask saved.
 */
function MasksOnlyEnd(moeCount) {
	MasksOnlyEndAs(moeCount, "");
}

/* MasksOnlyEnd, whose words for a time-series run of one mask for every frame
 * (D8) say how its masks were made: moeFrames the frames each selection's
 * mean was taken over, as FixedFramesText words them ("6", "6 to 10"), and
 * "" for any other run, MasksOnlyEnd's own words.
 */
function MasksOnlyEndAs(moeCount, moeFrames) {
	if (isOpen("Results")) close("Results");
	if (isOpen("ROI Manager")) roiManager("reset");
	if (RunSetNote != "") AddCompletionNote(RunSetNote);
	moeFolder = MaskFolderName();
	moeNoun = ObjectNoun(moeCount);
	moeMsg = d2s(moeCount, 0) + " " + moeNoun + " masked, and no readouts measured\n \n"
		+ "Saved to " + moeFolder + "/Masks\n"
		+ "Every measurement now offers them in its Masks window";
	if (moeFrames != "") {
		moeMsg = d2s(moeCount, 0) + " " + moeNoun + " masked once, each from its mean over " + moeFrames
			+ " frames, with the same mask on every frame. No readouts were measured\n \n"
			+ "Saved to " + moeFolder + "/Masks\n"
			+ "Every time series measurement now offers them in its Masks window, except Object tracking, because nothing in them moves";
	}
	if (moeCount == 0) {
		moeMsg = "No masks were saved.";
		if (CompletionNotes != "") moeMsg = moeMsg + " The notes below say why.";
		EndOfRun("No masks saved", moeMsg, CompletionNotes, "");
	} else {
		EndOfRun("Masks saved", moeMsg, CompletionNotes, "");
	}
}

/* ONE MASK FOR EVERY FRAME, for measuring
 * intensity in a constant region over time. A time-series thresholding
 * program's first sheet asks it first, before any tuning, since the mean over
 * time is far less noisy than a frame and a threshold tuned on a frame would
 * be wrong on the mean. A mask for each frame is the default. One mask for
 * every frame is found once on each selection's mean over time
 * (MeanAsOriginal) and saved with every frame (SaveFixedMask), and the run
 * measures nothing, ending as Save masks only does (MasksOnlyEndAs).
 *
 * The Masks row as an options sheet's spec text, a buttons row keyed 'masks',
 * opening on fmrFixed (1 one mask for every frame); fmrAlert its red line, the
 * drift warning (FixedDriftAlert), "" for none. Read back by FixedMaskChoice.
 */
function FixedMaskRow(fmrFixed, fmrAlert) {
	fmrAt = 0;
	if (fmrFixed == 1) fmrAt = 1;
	fmrOut = "{ key: 'masks', kind: 'buttons', head: 'Masks'"
		+ ", text: " + EndOfRunQuote("One mask for every frame is made once from each selection's mean over time and saved with every frame. Use it to measure intensity in a region that stays put. This option measures nothing itself. You tune every later setting on what you choose here")
		+ ", items: [" + EndOfRunQuote("A mask for each frame") + ", " + EndOfRunQuote("One mask for every frame") + "]"
		+ ", subs: [" + EndOfRunQuote("Found on every frame, the default") + ", " + EndOfRunQuote("Found once on the mean over time") + "]"
		+ ", index: " + d2s(fmrAt, 0)
		+ ", alert: " + EndOfRunQuote(fmrAlert) + " }";
	return fmrOut;
}

/* The Masks row for Measurement windows.js' MeasureSetup, the setup window of
 * Puncta count T and Mito morphology T: its spec's masks entry, put in after
 * the others, as ", masks: { ... }". Answered as masks=<index>, which
 * FixedMaskChoice reads as it reads the sheet's.
 */
function FixedMaskSetupSpec(fmsFixed, fmsAlert) {
	fmsAt = 0;
	if (fmsFixed == 1) fmsAt = 1;
	fmsOut = ", masks: { label: 'Masks'"
		+ ", text: " + EndOfRunQuote("One mask for every frame is made once from each selection's mean over time and saved with every frame. Use it to measure intensity in a region that stays put. This option measures nothing itself. Smart settings and the preview then work on the mean")
		+ ", items: [" + EndOfRunQuote("A mask for each frame") + ", " + EndOfRunQuote("One mask for every frame") + "]"
		+ ", subs: [" + EndOfRunQuote("Found on every frame, the default") + ", " + EndOfRunQuote("Found once on the mean over time") + "]"
		+ ", index: " + d2s(fmsAt, 0)
		+ ", alert: " + EndOfRunQuote(fmsAlert) + " }";
	return fmsOut;
}

//The Masks row's answer: 1 for one mask for every frame, 0 for a mask for each frame
function FixedMaskChoice(fmcLines) {
	fmcV = GetStoredParameter(fmcLines, "masks");
	if (fmcV == "1") return 1;
	return 0;
}

/* The Masks row's red line, "" when every series counted is drift-registered:
 * fdaOff of fdaAll series are not Registered (the block's DriftStateOf), and
 * one mask for every frame assumes the structure stays put. It warns, and
 * never stops nor changes the choice.
 */
function FixedDriftAlert(fdaOff, fdaAll) {
	if (fdaOff < 1) return "";
	fdaVerb = " are";
	if (fdaOff == 1) fdaVerb = " is";
	fdaOut = d2s(fdaOff, 0) + " of " + d2s(fdaAll, 0) + " series" + fdaVerb
		+ " not drift corrected. One mask for every frame works only for a structure that stays put. A structure that drifts moves out of its mask";
	return fdaOut;
}

/* The frames the means were taken over, for the end of the run and the
 * settings: "6", or "6 to 10", and "" when no series was masked (fftLow 0)
 */
function FixedFramesText(fftLow, fftHigh) {
	if (fftLow < 1) return "";
	fftOut = d2s(fftLow, 0);
	if (fftHigh > fftLow) fftOut = fftOut + " to " + d2s(fftHigh, 0);
	return fftOut;
}

/* The Masks answer for a settings file: "A mask for each frame", or "One mask
 * for every frame - the mean of 6 frames" (fmsFrames FixedFramesText's, "" when
 * no series was masked). No comma, which the settings file's CsvText puts in
 * quotes
 */
function FixedMaskSetting(fmsFixed, fmsFrames) {
	if (fmsFixed != 1) return "A mask for each frame";
	fmsOut = "One mask for every frame";
	if (fmsFrames != "") fmsOut = fmsOut + " - the mean of " + fmsFrames + " frames";
	return fmsOut;
}

/* WHAT A RUN WRITES: population readouts, one row per selection, unless the
 * operator asks for more. A measurement with masks or a time series gives a
 * central option: population, per object, time traces, or per-object time
 * traces, with a note that the analysis apps read the population file alone.
 *
 * POPULATION, a row per selection, is the results file Measurement processing
 * reads, and every run writes it. The others are asked for on the readout
 * sheet's Output row (OutputRow), first on the sheet, and each writes a file
 * of its own BESIDE the results, in the measurement's folder, which the apps
 * do not read:
 *
 *   objects        Per object               _<Name> Objects.csv
 *   traces         Time traces              _<Name> Traces.csv
 *   objecttraces   Per-object time traces   _<Name> Object Traces.csv
 *
 * A routine offers only what its data has: objects where it finds objects, or
 * measures in a mask of several objects (never a Nuclear_Mask, MaskIsOneObject);
 * traces on a time series; per-object time traces only once objects are
 * followed from frame to frame (Object tracking), so no routine offers them
 * yet. With Population alone to offer, no row is drawn.
 */

/* The Output row as spec text, a buttons row keyed 'output', or "" when only
 * Population is offered. orObjects, orTraces and orObjectTraces are 1 for each
 * the routine offers; orKind the kind it opens on ("population" and the rest,
 * OutputChoice's words), Population when that one is not offered.
 */
function OutputRow(orObjects, orTraces, orObjectTraces, orKind) {
	orAny = orObjects + orTraces + orObjectTraces;
	if (orAny == 0) return "";
	orItems = "'Population'";
	orSubs = "'One row per selection'";
	orAt = 0;
	orN = 1;
	if (orObjects == 1) {
		orItems = orItems + ", 'Per object'";
		orSubs = orSubs + ", 'Also a row per object'";
		if (orKind == "objects") orAt = orN;
		orN++;
	}
	if (orTraces == 1) {
		orItems = orItems + ", 'Time traces'";
		orSubs = orSubs + ", 'Also a row per frame'";
		if (orKind == "traces") orAt = orN;
		orN++;
	}
	if (orObjectTraces == 1) {
		orItems = orItems + ", 'Per-object time traces'";
		orSubs = orSubs + ", 'Also a row per object per frame'";
		if (orKind == "objecttraces") orAt = orN;
		orN++;
	}
	orText = "Population is what Measurement processing reads. The others also write a file of their own beside it, which the analysis apps cannot read";
	orOut = "{ key: 'output', kind: 'buttons', head: 'Output', text: " + EndOfRunQuote(orText)
		+ ", items: [" + orItems + "], subs: [" + orSubs + "], index: " + d2s(orAt, 0) + " }";
	return orOut;
}

/* The Output row's answer as a kind: "population", "objects", "traces" or
 * "objecttraces", walking the items OutputRow drew with the same three flags.
 * No row, or an answer that reads as nothing drawn, is "population".
 */
function OutputChoice(ocLines, ocObjects, ocTraces, ocObjectTraces) {
	ocValue = GetStoredParameter(ocLines, "output");
	if (ocValue == "") return "population";
	ocAt = parseInt(ocValue);
	if (isNaN(ocAt)) return "population";
	ocKinds = newArray("population");
	if (ocObjects == 1) ocKinds = Array.concat(ocKinds, "objects");
	if (ocTraces == 1) ocKinds = Array.concat(ocKinds, "traces");
	if (ocObjectTraces == 1) ocKinds = Array.concat(ocKinds, "objecttraces");
	if (ocAt < 0) return "population";
	if (ocAt >= ocKinds.length) return "population";
	ocOut = ocKinds[ocAt];
	return ocOut;
}

//The extra file's name for a kind, "" for Population: _<Name> Objects.csv and the rest
function MeasureExtraName(menKind) {
	menBase = MeasureBaseName();
	menOut = "";
	if (menKind == "objects") menOut = "_" + menBase + " Objects.csv";
	if (menKind == "traces") menOut = "_" + menBase + " Traces.csv";
	if (menKind == "objecttraces") menOut = "_" + menBase + " Object Traces.csv";
	return menOut;
}

//The output in words, for a settings file and the end-of-run window. No comma,
//which the settings file's CsvText puts in quotes
function OutputSetting(osKind) {
	if (osKind == "population") return "Population";
	osName = MeasureExtraName(osKind);
	osWord = "per object";
	if (osKind == "traces") osWord = "time traces";
	if (osKind == "objecttraces") osWord = "per-object time traces";
	osOut = "Population and " + osWord + " in " + osName;
	return osOut;
}

/* A FILE FILLED DURING THE PASS is written under its name with ".part" after
 * it (PartFileStart, which returns that path) and takes its own name once the
 * pass is over (PartFileEnd). A run stopped part way so leaves an earlier run's
 * file whole, and none that looks finished. The .part it leaves is written over
 * by the next run.
 */
function PartFileStart(pfsPath, pfsHeader) {
	WaitUntilWritable(pfsPath);
	pfsPart = pfsPath + ".part";
	WaitUntilWritable(pfsPart);
	File.saveString(pfsHeader + "\n", pfsPart);
	return pfsPart;
}

/* The file at pfePath finished: 1, put in place over an earlier run's, or 0
 * when it holds its heading alone, which is taken away and leaves the earlier
 * one as it is.
 */
function PartFileEnd(pfePath) {
	pfePart = pfePath + ".part";
	if (!File.exists(pfePart)) return 0;
	pfeText = File.openAsRawString(pfePart, 1000000);
	pfeAt = indexOf(pfeText, "\n");
	if (lengthOf(pfeText) <= pfeAt + 1) {
		pfeOk = File.delete(pfePart);
		return 0;
	}
	WaitUntilWritable(pfePath);
	if (File.exists(pfePath)) pfeOk = File.delete(pfePath);
	pfeOk = File.rename(pfePart, pfePath);
	return 1;
}

/* THE EXTRA FILE, written as text a line at a time, never through an ImageJ
 * table: Table.set stops a headless run (Fiji 2.18). Its first
 * column is Label, the selection's Label as the results file builds it
 * (MakeLabel), so each row joins its selection's results row; the routine's
 * columns follow, named by the results file's rules. A routine starts the file
 * with its header line (ExtraFileStart, which returns the path, "" for
 * Population), adds a row per object or per frame (ExtraFileRow, the fields
 * already joined by commas, a text through CsvText), and ends it (ExtraFileEnd,
 * which puts it in place and adds the end-of-run note saying the analysis apps
 * cannot read it).
 */
function ExtraFileStart(efsKind, efsHeader) {
	if (efsKind == "population") return "";
	efsName = MeasureExtraName(efsKind);
	efsDir = MeasureFolder();
	efsPath = PartFileStart(efsDir + efsName, efsHeader);
	return efsPath;
}

function ExtraFileRow(efrPath, efrLine) {
	if (efrPath == "") return;
	WaitUntilWritable(efrPath);
	File.append(efrLine, efrPath);
}

function ExtraFileEnd(efeKind) {
	if (efeKind == "population") return;
	efeName = MeasureExtraName(efeKind);
	efeDir = MeasureFolder();
	efeWrote = PartFileEnd(efeDir + efeName);
	if (efeWrote == 1) {
		efeNote = ExtraWrittenNote(efeName);
		AddCompletionNote(efeNote);
		return;
	}
	//An earlier run's file is named by AddOlderExtraNotes
	if (!File.exists(efeDir + efeName)) AddCompletionNote(efeName + " was not written, because this run had nothing to put in it.");
}

//The end-of-run note for an extra file the run wrote, named by its file name
function ExtraWrittenNote(ewnName) {
	ewnOut = "Also written: " + ewnName + ", beside the results. Measurement processing and the other analysis apps cannot read it";
	return ewnOut;
}

/* AN EXTRA FILE THIS RUN DID NOT WRITE, left in the measurement's folder by an
 * earlier run that asked for it: left alone, since results are never deleted,
 * and said at the end of the run, so its rows are not read as this run's.
 * WriteResultsCSV calls it. What the run wrote is what ExtraFileEnd noted
 * (ExtraWrittenNote), so the check keeps no state of its own and cannot
 * outlive the run.
 */
function AddOlderExtraNotes() {
	aoeKinds = newArray("objects", "traces", "objecttraces");
	aoeDir = MeasureFolder();
	aoeWhere = MeasureFolderName();
	for (aoe = 0; aoe < aoeKinds.length; aoe++) {
		aoeName = MeasureExtraName(aoeKinds[aoe]);
		if (!File.exists(aoeDir + aoeName)) continue;
		aoeMine = ExtraWrittenNote(aoeName);
		if (indexOf(CompletionNotes, aoeMine) >= 0) continue;
		AddCompletionNote("The " + aoeName + " in " + aoeWhere + " is from an earlier run, not from this one.");
	}
}

/* 1 when the run's mask holds one object per selection, so Per object is not
 * offered for it (it would repeat the selection's own row):
 * the Nuclei program's Nuclear_Mask, its largest nuclear object alone, and
 * Nuclei T's Nuclear_Mask_Fixed, the largest on the mean over time. An older
 * Nuclear_Mask of many nuclei, saved before Many nuclei was a program of its
 * own, holds every nucleus of a selection, and says so in its stamp
 * (MaskObjectsStamp): 0. Many nuclei's own mask is Many_Nuclei_Mask.
 */
function MaskIsOneObject() {
	if (MeasureMask == "Nuclear_Mask_Fixed") return 1;
	if (MeasureMask != "Nuclear_Mask") return 0;
	mioStamp = MaskObjectsStamp();
	if (mioStamp == "many") return 0;
	return 1;
}

/* The run's mask's FluoroMAP.Mask.Objects, "many" on a mask that holds many
 * objects a selection where its name alone says one (Nuclei 3D's Many nuclei
 * per selection, Property.set before SaveSelectionMask), "" when unstamped:
 * read from the first of these selections that has the mask saved. Opens it
 * hidden and closes it; batch mode and the image current are restored.
 */
function MaskObjectsStamp() {
	mosOut = "";
	if (MeasureMask == "") return mosOut;
	mosWasBatch = is("Batch Mode");
	mosHad = nImages;
	mosId = 0;
	if (mosHad > 0) mosId = getImageID();
	setBatchMode(true);
	mosDone = 0;
	for (mos = 0; mos < PathList.length; mos++) {
		if (mosDone == 1) continue;
		mosPath = MaskPathFor(MeasureMaskFrom, MeasureMask, mos);
		if (!File.exists(mosPath)) continue;
		open(mosPath);
		mosOut = Property.get("FluoroMAP.Mask.Objects");
		close();
		mosDone = 1;
	}
	if (mosHad > 0) {
		if (isOpen(mosId)) selectImage(mosId);
	}
	if (!mosWasBatch) setBatchMode(false);
	return mosOut;
}

/* OBJECTS ON THE STACK'S FIRST OR LAST PLANE, kept or left out by a setting,
 * kept to start: an object that only touches the edge must not lose every
 * readout. An object that reaches its z stack's first or last plane may run
 * past the stack. Every 3D routine that measures an object's size or shape
 * asks once, on its readouts sheet, with this row (StackEndRow), read back by
 * StackEndChoice:
 *
 *   0  Measure them as found, the default: every readout as found
 *   1  Leave their size and shape blank: each such object's size and shape
 *      NaN in its own row, and the object left out of the selection's size
 *      and shape summaries, a summary with nothing left NaN
 *
 * In both, the totals over the selection's column (its volume, fraction,
 * count and density), every intensity readout and the flag are measured: each
 * such object is flagged in QC_Touches_Stack_End_3D, per object where the
 * routine writes objects and per selection, and counted and named at the end
 * of the run (StackEndNote) and in the settings (StackEndSetting). A routine
 * keeps the answer under its own repeat key as 1 or 0, an analysis made
 * without the key reading 0.
 */
function StackEndRow(serBlank) {
	serAt = 0;
	if (serBlank == 1) serAt = 1;
	serOut = "{ key: 'stackend', kind: 'buttons', head: " + EndOfRunQuote("Objects on the stack's first or last plane")
		+ ", text: " + EndOfRunQuote("The stack may have cut them off")
		+ ", items: [" + EndOfRunQuote("Measure them as found") + ", " + EndOfRunQuote("Leave their size and shape blank") + "]"
		+ ", index: " + d2s(serAt, 0) + " }";
	return serOut;
}

//The row's answer: 1 for Leave their size and shape blank, 0 for anything else or no row
function StackEndChoice(secLines) {
	secValue = GetStoredParameter(secLines, "stackend");
	if (secValue == "1") return 1;
	return 0;
}

//The answer in the row's words, for a settings file, which adds what it means there
function StackEndSetting(sesBlank) {
	if (sesBlank == 1) return "Leave their size and shape blank";
	return "Measure them as found";
}

/* The end-of-run note, "" for none: senN objects reached the stack's first or
 * last plane, senWhat saying which in the routine's words ("3 puncta in 2 of 9
 * selections"), senNames the selections named, senBlank the answer, senFlagged
 * 1 when the run writes QC_Touches_Stack_End_3D.
 */
function StackEndNote(senN, senWhat, senNames, senBlank, senFlagged) {
	if (senN < 1) return "";
	senThem = "them";
	senTheir = "Their";
	if (senN == 1) {
		senThem = "it";
		senTheir = "Its";
	}
	senOut = senWhat + " reached the stack's first or last plane, so the stack may have cut " + senThem + " off.";
	if (senBlank == 1) senOut = senOut + " " + senTheir + " size and shape are left blank and stay out of every size and shape summary. Counts, totals and intensities were measured.";
	else senOut = senOut + " Every readout was measured as found.";
	if (senFlagged == 1) senOut = senOut + " QC_Touches_Stack_End_3D is 1 there.";
	senOut = senOut + "\n" + senNames;
	return senOut;
}

/* READOUTS OVER TIME, in the block.
 * A routine on a time series measures each readout on every frame, then
 * writes, in the population results, a column for each summary ticked of each
 * readout and part ticked: a row per selection still, so the apps count
 * selections. The frames themselves go to the Time traces file only when the
 * Output row asks for it (OutputRow, ExtraFileStart).
 *
 * THE EIGHT SUMMARIES, in this order everywhere (OverTimeNames):
 *   Mean    the mean over the frames with a value
 *   SD      their sample standard deviation, n-1, NaN with fewer than two
 *   Min     the lowest, Max the highest
 *   First   the value on the first frame with one, Last on the last
 *   Change  Last minus First, NaN with fewer than two
 *   Slope   the least-squares slope against the clock, per minute, or per
 *           frame on a series with no clock; NaN with fewer than two frames
 * A frame with no value (NaN: a part with no pixel on that frame, a readout
 * undefined there) is left out of every one, never read as 0. A trace with no
 * value at all gives NaN throughout.
 *
 * ONE ROW OF EIGHT BOXES on the readout sheet (OverTimeRows), not eight more
 * on every readout's row: the sheet is 646 px wide and a readout's row of
 * eleven boxes would not fit. The row applies to every readout and part
 * ticked above it, so the columns are readouts times parts times summaries,
 * and the operator ticks only what they need. Mean and Slope open
 * ticked.
 *
 * Bleaching is not corrected here. A ratio (a dispersion, a correlation) or a
 * shape does not move with the signal's scale, and a routine whose readout
 * does says so itself.
 */

//The summaries' words, as the sheet heads them and the columns carry them
function OverTimeNames() {
	otnOut = newArray("Mean", "SD", "Min", "Max", "First", "Last", "Change", "Slope");
	return otnOut;
}

/* The Over time rows as spec text: a section headed Over time, its box
 * columns the eight summaries, and one ticks row keyed 'overtime' opening on
 * otrOn ("1,0,0,0,0,0,0,1"; "" for Mean and Slope), its words naming the
 * slope's rate, per frame when otrFrames is 1 (a series with no clock). Read
 * back with OverTimeTicks.
 */
function OverTimeRows(otrOn, otrFrames) {
	otrNames = OverTimeNames();
	if (otrOn == "") otrOn = "1,0,0,0,0,0,0,1";
	otrHeads = "";
	otrValues = "";
	otrLive = "";
	for (otr = 0; otr < otrNames.length; otr++) {
		if (otr > 0) {
			otrHeads = otrHeads + ", ";
			otrValues = otrValues + ", ";
			otrLive = otrLive + ", ";
		}
		otrHeads = otrHeads + "'" + otrNames[otr] + "'";
		otrBox = ReadoutPart(otrOn, otr);
		if (otrBox == 1) otrValues = otrValues + "true";
		else otrValues = otrValues + "false";
		otrLive = otrLive + "true";
	}
	otrText = "A column for each readout and part ticked above. Slope is per minute";
	if (otrFrames == 1) otrText = "A column for each readout and part ticked above. Slope is per frame";
	otrOut = "{ key: 'ots', kind: 'section', head: 'Over time', tickHeads: [" + otrHeads + "] }, "
		+ "{ key: 'overtime', kind: 'ticks', head: 'Each readout over time', text: " + EndOfRunQuote(otrText)
		+ ", values: [" + otrValues + "], live: [" + otrLive + "] }";
	return otrOut;
}

//The Over time row's answer, "1,0,0,0,0,0,0,1", every box 1 or 0; nothing ticked when not answered
function OverTimeTicks(ottLines) {
	ottValue = GetStoredParameter(ottLines, "overtime");
	ottOut = OverTimeTickText(ottValue);
	return ottOut;
}

//A tick text made eight boxes of 1 or 0, whatever it held
function OverTimeTickText(ottText) {
	otxOut = "";
	for (otx = 0; otx < 8; otx++) {
		if (otx > 0) otxOut = otxOut + ",";
		otxBox = ReadoutPart(ottText, otx);
		otxOut = otxOut + d2s(otxBox, 0);
	}
	return otxOut;
}

//How many summaries are ticked: 0 refuses the sheet
function OverTimeCount(otcTick) {
	otcOut = 0;
	for (otc = 0; otc < 8; otc++) {
		otcBox = ReadoutPart(otcTick, otc);
		otcOut = otcOut + otcBox;
	}
	return otcOut;
}

/* A stored Over time answer for a repeat: the text itself when it is eight
 * fields each 0 or 1 with one ticked, "" otherwise, which stops a repeat
 * rather than guess (a routine keeps it as <Routine>.OverTime).
 */
function OverTimeRead(otdText) {
	otdParts = split(otdText, ",");
	if (otdParts.length != 8) return "";
	for (otd = 0; otd < 8; otd++) {
		otdOne = otdParts[otd];
		if (otdOne != "0") {
			if (otdOne != "1") return "";
		}
	}
	otdN = OverTimeCount(otdText);
	if (otdN == 0) return "";
	return otdText;
}

//The ticked summaries in words, for a settings file: "Mean / Slope". No comma,
//which the settings file's CsvText puts in quotes
function OverTimeSetting(otsTick) {
	otsNames = OverTimeNames();
	otsOut = "";
	for (ots = 0; ots < 8; ots++) {
		otsBox = ReadoutPart(otsTick, ots);
		if (otsBox != 1) continue;
		if (otsOut != "") otsOut = otsOut + " / ";
		otsOut = otsOut + otsNames[ots];
	}
	return otsOut;
}

/* A summary's column from a readout's (otcStem), summary otcAt in
 * OverTimeNames' order: the summary's word put in before the unit the name
 * ends in (ColumnUnitTail), and for the Slope a rate after the unit,
 * _per_min, or _per_frame when otcFrames is 1 (a series with no clock):
 * Mean_Intensity_Mean, Selection_Area_Mean_um2, Gini_Coefficient_Slope_per_min,
 * Selection_Area_Slope_um2_per_min, Selection_Volume_Slope_um3_per_min_3D.
 * ReadoutColumn then names a part's, its word before the whole unit.
 */
function OverTimeColumn(otcStem, otcAt, otcFrames) {
	otcNames = OverTimeNames();
	otcTail = ColumnUnitTail(otcStem);
	otcHead = substring(otcStem, 0, lengthOf(otcStem) - lengthOf(otcTail));
	otcWord = "_" + otcNames[otcAt];
	if (otcAt == 7) {
		otcRate = "_per_min";
		if (otcFrames == 1) otcRate = "_per_frame";
		otc3D = "";
		if (endsWith(otcTail, "_3D")) {
			otcTail = substring(otcTail, 0, lengthOf(otcTail) - 3);
			otc3D = "_3D";
		}
		otcTail = otcTail + otcRate + otc3D;
	}
	otcOut = otcHead + otcWord + otcTail;
	return otcOut;
}

/* The eight summaries of one trace, in OverTimeNames' order: otvTrace a
 * value per frame (NaN where there is none), otvClock each frame's time in
 * seconds, or its frame index on a series with no clock, otvScale what a slope
 * per clock unit is multiplied by: 60 for per minute on seconds, 1 per frame.
 * The slope by hand, not Fit.doFit, whose equation names are the build's to
 * know [rulebook].
 */
function OverTimeValues(otvTrace, otvClock, otvScale) {
	otvOut = newArray(8);
	Array.fill(otvOut, NaN);
	otvN = 0;
	otvSum = 0;
	otvLo = NaN;
	otvHi = NaN;
	otvFirst = NaN;
	otvLast = NaN;
	otvSx = 0;
	otvSxx = 0;
	otvSxy = 0;
	for (otv = 0; otv < otvTrace.length; otv++) {
		otvY = otvTrace[otv];
		if (isNaN(otvY)) continue;
		otvX = otvClock[otv];
		if (otvN == 0) {
			otvFirst = otvY;
			otvLo = otvY;
			otvHi = otvY;
		}
		if (otvY < otvLo) otvLo = otvY;
		if (otvY > otvHi) otvHi = otvY;
		otvLast = otvY;
		otvN++;
		otvSum = otvSum + otvY;
		otvSx = otvSx + otvX;
		otvSxx = otvSxx + otvX * otvX;
		otvSxy = otvSxy + otvX * otvY;
	}
	if (otvN == 0) return otvOut;
	otvMean = otvSum / otvN;
	otvOut[0] = otvMean;
	if (otvN >= 2) {
		otvSs = 0;
		for (otv = 0; otv < otvTrace.length; otv++) {
			otvY = otvTrace[otv];
			if (isNaN(otvY)) continue;
			otvD = otvY - otvMean;
			otvSs = otvSs + otvD * otvD;
		}
		otvOut[1] = sqrt(otvSs / (otvN - 1));
	}
	otvOut[2] = otvLo;
	otvOut[3] = otvHi;
	otvOut[4] = otvFirst;
	otvOut[5] = otvLast;
	//A change needs two frames: one value alone is no change, not a change of 0
	if (otvN >= 2) otvOut[6] = otvLast - otvFirst;
	if (otvN >= 2) {
		otvDen = otvN * otvSxx - otvSx * otvSx;
		if (otvDen != 0) otvOut[7] = otvScale * (otvN * otvSxy - otvSx * otvSum) / otvDen;
	}
	/* A readout the same on every frame with a value has no spread, no change
	 * and no slope: exactly 0, not the 1e-13 the sums' rounding leaves (seen on
	 * a fixed outline's area), which reads as a number and writes in
	 * E notation. A slope with every frame at one time stays NaN.
	 */
	if (otvN >= 2) {
		if (otvLo == otvHi) {
			otvOut[1] = 0;
			otvOut[6] = 0;
			if (!isNaN(otvOut[7])) otvOut[7] = 0;
		}
	}
	return otvOut;
}

//The Time traces file's clock column: Time_s, or Time_frames on a series with no clock
function OverTimeClockHead(ochFrames) {
	if (ochFrames == 1) return "Time_frames";
	return "Time_s";
}

/* THRESHOLDS OVER TIME FOLLOW BLEACHING. A thresholding routine on a time series
 * finds its objects on every frame with its own 2D detection, on that frame
 * cut out as the image the detection already reads (FrameAsOriginal), with
 * each frame's own field background (FieldBackgroundFor(c, t), never frame 1).
 * A cut relative to the frame's own signal (an automatic threshold over the
 * cell's histogram, a share of its brightness range, a local mean) follows
 * bleaching by itself, and needs nothing more: Nuclei, Other structure and
 * Mito morphology cut that way. A cut held to something that does not bleach
 * (Puncta count's bar, the frame's saved field background plus K of its noise
 * widths, both cut to the frame by FrameAsOriginal) keeps its K where it was
 * tuned on every frame: the
 * background and its width are camera offset and noise, which do not fade, so
 * a K lowered with the fade let noise count on faded frames. The selection's fade
 * (BleachFactors) is recorded beside its row instead, so a fading series is
 * seen.
 */

/* FRAME fasT (from 1) OF THE OPEN SERIES fasSeries (an image ID) AS "Original
 * Image", every channel, one plane: the fixed outline, the series' overlay
 * entry 0, its only overlay entry, at index 0 (Roi.copy and Roi.paste, exact
 * for every outline [rulebook, Restore Selection]); the slice labels and the
 * calibration as Duplicate keeps them, and the series' image properties
 * (Property.getList and setList), so the stamps the detection reads are
 * there. A FRAME OF ONE CHANNEL AND ONE PLANE is one plane, and open() gives
 * a one-plane image that carries any property its slice label back from its
 * property set, as Slice_Label: Property.setList puts the series' set, which
 * holds none, in place of the copy's, so the frame's label, read off the
 * series, is put back there after it. Without it a frame saved to tune on
 * comes back unlabelled, or with an Info note labelled with its title and the
 * note [rulebook, Image properties]. The field background stamps, one value a
 * frame on the series (FluoroMAP.Background.Channel<N> and its noise width,
 * FluoroMAP.Background.Width.Channel<N>), hold frame fasT's alone on the copy,
 * so ReadCellBackground on it reads one frame for one frame. An Original Image
 * already open is closed once the frame is known to exist. Left current.
 * Returns 1, or 0 with nothing made and nothing closed when the series is not
 * open or has no such frame, or 0 when its copy does not come out one frame of
 * every channel. The series is left as it was, its selection cleared.
 */
function FrameAsOriginal(fasSeries, fasT) {
	if (!isOpen(fasSeries)) return 0;
	selectImage(fasSeries);
	getDimensions(fasW, fasH, fasC, fasZ, fasN);
	if (fasT < 1) return 0;
	if (fasT > fasN) return 0;
	if (isOpen("Original Image")) close("Original Image");
	selectImage(fasSeries);
	fasProps = Property.getList;
	fasHasOutline = 0;
	if (Overlay.size > 0) {
		Overlay.activateSelection(0);
		Roi.copy;
		fasHasOutline = 1;
	}
	run("Select None");
	fasLabel = "";
	if (fasC * fasZ == 1) {
		setSlice(fasT);
		if (nSlices > 1) fasLabel = getMetadata("Label");
		run("Duplicate...", "title=[Original Image]");
	} else {
		run("Duplicate...", "title=[Original Image] duplicate frames=" + d2s(fasT, 0));
	}
	fasCopy = getImageID();
	getDimensions(fasW2, fasH2, fasC2, fasZ2, fasN2);
	fasFits = 1;
	if (fasC2 != fasC) fasFits = 0;
	if (fasZ2 != fasZ) fasFits = 0;
	if (fasN2 != 1) fasFits = 0;
	if (fasFits == 0) {
		selectImage(fasCopy);
		close();
		return 0;
	}
	selectImage(fasCopy);
	Property.setList(fasProps);
	//One plane: its label where a save writes it and open() reads it back
	if (fasLabel != "") Property.set("Slice_Label", fasLabel);
	//Each channel's field background and its noise width, frame fasT's value alone
	for (fasCh = 1; fasCh <= 64; fasCh++) {
		for (fasStamp = 0; fasStamp < 2; fasStamp++) {
			fasKey = "FluoroMAP.Background.Channel" + d2s(fasCh, 0);
			if (fasStamp == 1) fasKey = "FluoroMAP.Background.Width.Channel" + d2s(fasCh, 0);
			fasVal = Property.get(fasKey);
			fasText = "" + fasVal;
			if (fasText == "") continue;
			fasVals = split(fasText, ",");
			if (fasVals.length != fasN) continue;
			fasOne = fasVals[fasT - 1];
			Property.set(fasKey, fasOne);
		}
	}
	Overlay.remove;
	if (fasHasOutline == 1) {
		Roi.paste;
		Roi.setPosition(0);
		Overlay.addSelection;
		run("Select None");
	}
	return 1;
}

/* THE MEAN OVER TIME OF A TIME SERIES (D8, one mask for every frame), for a
 * time-series program, as "Original Image" (MeanOverTime): the series'
 * maoSeries (an image ID) mean, every channel on one plane. 0 with nothing
 * made for a series with z planes, which MeanAs3D takes.
 */
function MeanAsOriginal(maoSeries) {
	if (!isOpen(maoSeries)) return 0;
	selectImage(maoSeries);
	getDimensions(maoW, maoH, maoC, maoZ, maoN);
	if (maoZ > 1) return 0;
	maoOut = MeanOverTime(maoSeries);
	return maoOut;
}

/* THE MEAN OVER TIME OF A Z-STACKS + T-SERIES SERIES (D8), for a Z-stacks +
 * T-series program, as "Original Image" (MeanOverTime): the mean of each z
 * stack of the series m3Series (an image ID) over time, every channel and
 * every plane on one frame, the 3D selection its reader finds as it finds the
 * one FrameAs3D cuts. 0 with nothing made for a series with one plane, which
 * MeanAsOriginal takes.
 */
function MeanAs3D(m3Series) {
	if (!isOpen(m3Series)) return 0;
	selectImage(m3Series);
	getDimensions(m3W, m3H, m3C, m3Z, m3N);
	if (m3Z < 2) return 0;
	m3Out = MeanOverTime(m3Series);
	return m3Out;
}

/* THE MEAN OVER TIME OF THE OPEN SERIES maoSeries (an image ID) AS "Original
 * Image", the image one mask for every frame is found on,
 * MeanAsOriginal's and MeanAs3D's: every channel, one plane, each pixel
 * the mean of that pixel over every
 * frame (Z Project's Average Intensity along the time axis, its range built
 * from the frames, rulebook), so FrameAsOriginal's reader finds it as it finds a
 * frame. A SERIES WITH Z PLANES gives the mean of each z stack over time,
 * every channel and every plane on one frame, each voxel the mean of that
 * voxel over every frame and each plane in its place, as FrameAs3D cuts a
 * frame: each channel on each plane is declared a channel of its own for the
 * projection, so it averages over time and never over z (rulebook), the series
 * declared back after, its LUTs, display ranges and display mode as they were
 * and the mean's the same:
 *   - AT THE SERIES' OWN BIT DEPTH: an 8- or 16-bit series' mean is rounded to
 *     a whole number with no scaling, so the detection sees the type a frame
 *     has, since a 32-bit image's histogram is binned otherwise and an
 *     auto-threshold would move with it. Average Intensity rounds at the
 *     source's depth itself (rulebook); a mean that comes back 32-bit is
 *     converted with Scale when converting off, and the option put back.
 *   - The fixed outline, overlay entry 0, its only entry, at index 0, each
 *     channel's slice label (Z Project drops every one, rulebook), frame 1's on
 *     each plane, the calibration, the voxel depth included, and the series'
 *     image properties, with each channel's per frame field background stamp
 *     (FluoroMAP.Background.Channel<N> and its noise width,
 *     FluoroMAP.Background.Width.Channel<N>) the mean of its frames' values,
 *     NaN when a frame has none, so ReadCellBackground on it reads one value
 *     for the one plane. With z planes each channel's z stack field
 *     background and its noise width (FluoroMAP.Background.Stack.Channel<N>,
 *     .Stack.Width.Channel<N>, one value a frame) are the mean of their
 *     frames' values too, so Read3DBackground reads the mean's, and one that
 *     is not one value a frame is NaN, as FrameAs3D makes it.
 * Every pixel's mean is its own frames', so nothing outside the outline moves
 * a pixel inside it. The mean is one frame of the series, the room a frame's
 * copy takes. An Original Image already open is closed. Left current.
 * Returns 1, or 0 with nothing made when the series is not open or holds one
 * frame, or its mean does not come out every channel and plane of one frame
 * at the series' depth. The series is left as it was, its selection cleared.
 */
function MeanOverTime(maoSeries) {
	if (!isOpen(maoSeries)) return 0;
	selectImage(maoSeries);
	getDimensions(maoW, maoH, maoC, maoZ, maoN);
	if (maoN < 2) return 0;
	maoDepth = bitDepth();
	if (isOpen("Original Image")) close("Original Image");
	selectImage(maoSeries);
	maoProps = Property.getList;
	//Frame 1's slice labels: a channel's, and with z planes each channel's on each plane
	maoLabels = newArray(maoC * maoZ);
	for (maoP = 1; maoP <= maoZ; maoP++) {
		for (mao = 1; mao <= maoC; mao++) {
			if (maoC * maoZ > 1) Stack.setPosition(mao, maoP, 1);
			else setSlice(1);
			maoLabels[(maoP - 1) * maoC + mao - 1] = getMetadata("Label");
		}
	}
	if (maoC * maoZ > 1) Stack.setPosition(1, 1, 1);
	else setSlice(1);
	maoHasOutline = 0;
	if (Overlay.size > 0) {
		Overlay.activateSelection(0);
		Roi.copy;
		maoHasOutline = 1;
	}
	run("Select None");
	getVoxelSize(maoPw, maoPh, maoPd, maoUnit);
	/* WITH Z PLANES, TIME IS MADE THE ONE AXIS BESIDES THE CHANNELS: each channel
	 * on each plane declared a channel of its own, (c x z, 1, t), which moves no
	 * pixel (rulebook: to project time while z survives, flatten (c,z) onto the
	 * channel axis; Z Project on c x z x t would average over z), then declared
	 * back, the series to (c, z, t) and its mean to (c, z, 1). In batch mode a
	 * composite keeps its channels' LUTs, display ranges and display mode
	 * through both declarations, and the mean takes them (rulebook); one channel's
	 * LUT and range are kept here for its mean, which comes back without them.
	 */
	if (maoZ > 1) {
		if (maoC == 1) {
			getLut(maoR, maoG, maoB);
			getMinAndMax(maoLo, maoHi);
		}
		Stack.setDimensions(maoC * maoZ, 1, maoN);
	}
	//One axis besides the channels, so Z Project averages it and keeps the channels
	run("Z Project...", "start=1 stop=" + d2s(maoN, 0) + " projection=[Average Intensity]");
	maoMean = getImageID();
	if (maoZ > 1) {
		selectImage(maoSeries);
		Stack.setDimensions(maoC, maoZ, maoN);
		if (maoMean != maoSeries) {
			selectImage(maoMean);
			if (nSlices == maoC * maoZ) {
				Stack.setDimensions(maoC, maoZ, 1);
				/* One channel's planes come back a composite of one channel (Z
				 * Project makes its many declared channels one, rulebook): copied
				 * plane by plane into a plain z stack, exact, as FrameAs3D's
				 * frame of a one-channel series is plain, with the series' LUT
				 * and range
				 */
				if (maoC == 1) {
					if (is("composite")) {
						maoBits = bitDepth();
						newImage("FluoroMAP Mean Planes", d2s(maoBits, 0) + "-bit black", maoW, maoH, maoZ);
						maoPlain = getImageID();
						for (maoP = 1; maoP <= maoZ; maoP++) {
							selectImage(maoMean);
							setSlice(maoP);
							selectImage(maoPlain);
							setSlice(maoP);
							imageCalculator("Add", maoPlain, maoMean);
						}
						selectImage(maoMean);
						close();
						maoMean = maoPlain;
						selectImage(maoMean);
						setSlice(1);
						setLut(maoR, maoG, maoB);
						setMinAndMax(maoLo, maoHi);
					}
				}
			}
		}
		selectImage(maoMean);
	}
	if (maoMean == maoSeries) return 0;
	rename("Original Image");
	if (bitDepth() != maoDepth) {
		if (maoDepth == 8 || maoDepth == 16) {
			maoScale = call("ij.process.ImageConverter.getDoScaling");
			setOption("ScaleConversions", false);
			if (maoDepth == 16) run("16-bit");
			else run("8-bit");
			if (maoScale == "true") setOption("ScaleConversions", true);
		}
	}
	selectImage(maoMean);
	getDimensions(maoW2, maoH2, maoC2, maoZ2, maoN2);
	maoFits = 1;
	if (maoC2 != maoC) maoFits = 0;
	if (maoZ2 != maoZ) maoFits = 0;
	if (maoN2 != 1) maoFits = 0;
	if (bitDepth() != maoDepth) maoFits = 0;
	if (maoFits == 0) {
		selectImage(maoMean);
		close();
		return 0;
	}
	setVoxelSize(maoPw, maoPh, maoPd, maoUnit);
	Property.setList(maoProps);
	/* Each channel's field background and its noise width, the mean of its
	 * frames' values; with z planes the z stack's too (FrameAs3D's stamps,
	 * FluoroMAP.Background.Stack.Channel<N> and .Stack.Width.Channel<N>), one
	 * that is not one value a frame made NaN, as FrameAs3D makes it, never read
	 * as the mean's
	 */
	maoStamps = 2;
	if (maoZ > 1) maoStamps = 4;
	for (maoCh = 1; maoCh <= 64; maoCh++) {
		for (maoStamp = 0; maoStamp < maoStamps; maoStamp++) {
			maoKey = "FluoroMAP.Background.Channel" + d2s(maoCh, 0);
			if (maoStamp == 1) maoKey = "FluoroMAP.Background.Width.Channel" + d2s(maoCh, 0);
			if (maoStamp == 2) maoKey = "FluoroMAP.Background.Stack.Channel" + d2s(maoCh, 0);
			if (maoStamp == 3) maoKey = "FluoroMAP.Background.Stack.Width.Channel" + d2s(maoCh, 0);
			maoVal = Property.get(maoKey);
			maoText = "" + maoVal;
			if (maoText == "") continue;
			maoVals = split(maoText, ",");
			if (maoVals.length != maoN) {
				if (maoStamp >= 2) Property.set(maoKey, "NaN");
				continue;
			}
			maoSum = 0;
			for (maoF = 0; maoF < maoN; maoF++) {
				maoV = parseFloat(maoVals[maoF]);
				maoSum = maoSum + maoV;
			}
			maoOne = "NaN";
			if (!isNaN(maoSum)) maoOne = d2s(maoSum / maoN, 4);
			Property.set(maoKey, maoOne);
		}
	}
	//The labels after the property set
	for (maoP = 1; maoP <= maoZ; maoP++) {
		for (mao = 1; mao <= maoC; mao++) {
			if (maoZ == 1) {
				if (maoC > 1) Stack.setChannel(mao);
			} else {
				if (maoC > 1) Stack.setPosition(mao, maoP, 1);
				else setSlice(maoP);
			}
			setMetadata("Label", maoLabels[(maoP - 1) * maoC + mao - 1]);
		}
	}
	if (maoZ == 1) {
		if (maoC > 1) Stack.setChannel(1);
	} else {
		if (maoC > 1) Stack.setPosition(1, 1, 1);
		else setSlice(1);
	}
	/* One plane's label in the property set too, as Slice_Label: open() gives a
	 * one-plane image that carries any property its label back from there
	 * alone, so a mean saved to tune on keeps it (FrameAsOriginal's reason,
	 * rulebook, Image properties)
	 */
	if (maoC * maoZ == 1) Property.set("Slice_Label", maoLabels[0]);
	Overlay.remove;
	if (maoHasOutline == 1) {
		Roi.paste;
		Roi.setPosition(0);
		Overlay.addSelection;
		run("Select None");
	}
	return 1;
}

/* THE BLEACH FACTOR OF ONE SELECTION'S CHANNEL, per frame, for a cut held
 * to something that does not bleach. bfTrace is the channel's mean inside
 * the fixed outline on each frame less that frame's field background (NaN
 * where there is none), bfClock each frame's time, in seconds or as its frame
 * index. y = a exp(-b x) + c is fitted over the frames with a value, and the
 * factor on frame t is fit(t) / fit(first frame), so the first frame's is 1.
 * Timecourse's gates, the same numbers: at least 4 frames, R squared 0.5 or
 * more, a and b above 0, the curve above 0 at the first and the last frame,
 * and no more than 35% of the frame-to-frame steps rising (a trace that
 * climbs is a response, not fading). A fit not believed gives every factor 1,
 * so the cut is the tuned one on every frame.
 *
 * Returned as one array, the factors and then two: element n the state (1
 * fitted; 0 too few frames; -1 rising; -2 the curve does not fit; -3 not a
 * decay), element n + 1 the time constant 1/b in the clock's unit (NaN unless
 * fitted). BleachFactorWords says the state.
 */
function BleachFactors(bfTrace, bfClock) {
	bfN = bfTrace.length;
	bfOut = newArray(bfN + 2);
	Array.fill(bfOut, 1);
	bfOut[bfN + 1] = NaN;
	bfHave = 0;
	bfUp = 0;
	bfSteps = 0;
	bfPrev = -1;
	for (bf = 0; bf < bfN; bf++) {
		if (isNaN(bfTrace[bf])) continue;
		bfHave++;
		if (bfPrev >= 0) {
			bfSteps++;
			if (bfTrace[bf] > bfTrace[bfPrev]) bfUp++;
		}
		bfPrev = bf;
	}
	if (bfHave < 4) {
		bfOut[bfN] = 0;
		return bfOut;
	}
	if (bfUp / bfSteps > 0.35) {
		bfOut[bfN] = -1;
		return bfOut;
	}
	bfX = newArray(bfHave);
	bfY = newArray(bfHave);
	bfK = 0;
	bfFirst = -1;
	bfLast = -1;
	for (bf = 0; bf < bfN; bf++) {
		if (isNaN(bfTrace[bf])) continue;
		if (bfFirst < 0) bfFirst = bf;
		bfLast = bf;
		bfX[bfK] = bfClock[bf];
		bfY[bfK] = bfTrace[bf];
		bfK++;
	}
	Fit.doFit("Exponential with Offset", bfX, bfY);
	bfA = Fit.p(0);
	bfB = Fit.p(1);
	bfC = Fit.p(2);
	bfR2 = Fit.rSquared;
	bfOk = 1;
	if (isNaN(bfR2)) bfOk = 0;
	if (bfR2 < 0.5) bfOk = 0;
	if (bfOk == 0) {
		bfOut[bfN] = -2;
		return bfOut;
	}
	if (isNaN(bfA)) bfOk = 0;
	if (isNaN(bfB)) bfOk = 0;
	if (bfA <= 0) bfOk = 0;
	if (bfB <= 0) bfOk = 0;
	bfAt0 = bfA * exp(-bfB * bfClock[bfFirst]) + bfC;
	bfAtEnd = bfA * exp(-bfB * bfClock[bfLast]) + bfC;
	if (bfAt0 <= 0) bfOk = 0;
	if (bfAtEnd <= 0) bfOk = 0;
	if (bfOk == 0) {
		bfOut[bfN] = -3;
		return bfOut;
	}
	for (bf = 0; bf < bfN; bf++) {
		bfFit = bfA * exp(-bfB * bfClock[bf]) + bfC;
		bfOut[bf] = bfFit / bfAt0;
	}
	bfOut[bfN] = 1;
	bfOut[bfN + 1] = 1 / bfB;
	return bfOut;
}

/* WHETHER A SERIES' FRAMES WERE REGISTERED (Setup's drift correction, the
 * build-out's F3): the open image's FluoroMAP.Field.Drift, which Image
 * processing stamps on every field with frames and Duplicate carries onto its
 * selections: "Registered" (every frame matched to frame 1, the series' own
 * drift crop taken), "Partly registered" (the same, but for the frames left
 * unshifted, answered Do not correct or at the search's edge, which
 * FluoroMAP.Field.DriftUncorrected names), "Not measured" (correction on, the
 * series could not be measured: the reason is in the frame drift record),
 * "Off" (the row off, or a series prepared before the step existed), and "" on
 * a set cut before the stamp existed. A routine tallies the series it measures
 * by these, any other value with the last, and says them (DriftSetting,
 * DriftNote): a fixed outline over a drifting series takes in what the cell
 * moved into, so an unregistered frame is said, never stopped.
 */
function DriftStateOf() {
	dsoV = Property.get("FluoroMAP.Field.Drift");
	dsoOut = "" + dsoV;
	return dsoOut;
}

//The tally as a settings value, " - " between its parts. No comma
function DriftSetting(dsReg, dsPart, dsNot, dsOff, dsNone) {
	dsAll = dsReg + dsPart + dsNot + dsOff + dsNone;
	if (dsAll == 0) return "";
	if (dsReg == dsAll) return "Registered on every series";
	if (dsNone == dsAll) return "Not recorded - these series were saved before drift correction existed";
	dsOut = "Registered on " + d2s(dsReg, 0) + " of " + d2s(dsAll, 0) + " series";
	if (dsPart > 0) dsOut = dsOut + " - partly registered on " + d2s(dsPart, 0);
	if (dsNot > 0) dsOut = dsOut + " - not measured on " + d2s(dsNot, 0);
	if (dsOff > 0) dsOut = dsOut + " - off on " + d2s(dsOff, 0);
	if (dsNone > 0) dsOut = dsOut + " - not recorded on " + d2s(dsNone, 0);
	return dsOut;
}

/* The end-of-run note when any series measured was not registered on every
 * frame, "" when every one was. A partly registered series counts here: its
 * frames left unshifted keep their drift, and the frame drift record names
 * them (FluoroMAP.Field.DriftUncorrected on each selection).
 */
function DriftNote(dnReg, dnPart, dnNot, dnOff, dnNone) {
	dnLeft = dnPart + dnNot + dnOff + dnNone;
	if (dnLeft == 0) return "";
	dnKeeps = " A fixed outline does not follow a cell that drifts, so objects near the outline's edge may come and go with the drift.";
	//Off for every series, which most runs without it are: one plain sentence
	if (dnOff == dnLeft + dnReg) {
		if (dnOff == 1) return "Drift correction was off for the series measured." + dnKeeps;
		return "Drift correction was off for all " + d2s(dnOff, 0) + " series measured." + dnKeeps;
	}
	dnWhy = "";
	dnVerb = " were";
	if (dnPart == 1) dnVerb = " was";
	if (dnPart > 0) dnWhy = dnWhy + " " + d2s(dnPart, 0) + dnVerb + " corrected except on some frames, which were set to Do not correct or were at the edge of the search. Those frames keep their drift (the frame drift record lists them).";
	if (dnNot > 0) dnWhy = dnWhy + " Drift correction could not measure " + d2s(dnNot, 0) + " of them (the frame drift record says why).";
	if (dnOff > 0) dnWhy = dnWhy + " It was off for " + d2s(dnOff, 0) + ".";
	dnVerb = " were";
	if (dnNone == 1) dnVerb = " was";
	if (dnNone > 0) dnWhy = dnWhy + " " + d2s(dnNone, 0) + dnVerb + " saved before drift correction existed, so there is no record to check.";
	dnVerb = " were";
	if (dnLeft == 1) dnVerb = " was";
	dnOut = d2s(dnLeft, 0) + " of " + d2s(dnLeft + dnReg, 0) + " series measured" + dnVerb + " not drift corrected on every frame." + dnWhy + dnKeeps;
	return dnOut;
}

//BleachFactors' state in words, for a settings file and a note. No comma
function BleachFactorWords(bfwState) {
	if (bfwState == 1) return "Fitted";
	if (bfwState == 0) return "Not fitted - fewer than 4 frames with a value";
	if (bfwState == -1) return "Not fitted - the trace rises rather than fades";
	if (bfwState == -2) return "Not fitted - the fading curve does not fit the trace";
	return "Not fitted - the trace does not fade";
}


/////////////////////////// display //////////////////////////////////////////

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

/////////////////////////// shared with the segmentation block ////////////////////////
//The three below are byte-identical to their copies in the segmentation block
//and must stay that way.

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
