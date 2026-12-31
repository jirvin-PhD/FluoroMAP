// =====================================================================
//  FluoroMAP - Mitochondrial morphology 3D T (Nellie) measurement
//  Copyright (C) 2026 University of Rochester
//  Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
// =====================================================================
//  Mitochondrial morphology 3D (Nellie) on every frame of a time series with z:
//  Nellie (Lefebvre et al.
//  2025, Nat Methods 22:751), version 1.0.4, finds each selection's
//  mitochondria in 3D on every frame at its own defaults, Mitochondrial
//  morphology 3D's own functions measure each frame, hand-copied byte for
//  byte, then each readout is summarised over the frames by the measurement
//  block's readouts over time. One row per selection.
//
//  IT READS <condition>/Timecourse 3D Selections/ through the 4D reader (F2),
//  hand-copied byte-identical with its comment heads into every Z-stacks +
//  T-series program (verify.sh's four_d_reader), each frame cut out as the 3D
//  selection Mito morphology 3D (Nellie) reads (FrameAs3D).
//
//  NELLIE ON EACH FRAME, Nellie.groovy's measure3d on the frame cut out:
//  Nellie's filter and its cut are taken on each frame, over the outline drawn
//  through every plane, as Mito morphology 3D (Nellie) takes them on a
//  selection, and as Mito morphology T (Nellie)'s measuret takes them a frame at
//  a time.
//
//  THE MOTILITY READOUTS (Nellie motility on Z + T),
//  Mito morphology T (Nellie)'s made 3D: with a motility readout ticked, the
//  series' channel through every plane of every frame goes to Nellie.groovy's
//  motility3dt once, Nellie's own tracking in 3D (its segmentation is
//  measure3d's on each frame, the same organelles), and each frame's speed,
//  acceleration and the readouts about each branch's least-moving voxel come
//  back averaged over the frame's organelles inside the outline, through x, y
//  and z in microns. In the outline's whole only: their mask boxes are dead. A
//  series not registered is said on its row (Nellie_Frames_Registered_3D) and
//  in the notes. A series Nellie cannot track has its motility NA, named.
//
//  THE FADE, MEASURED AND FLAGGED, Mito morphology T (Nellie)'s rule made 3D:
//  Nellie's cut does not fall evenly with the signal, so a count or shape
//  readout can move with brightness alone. The mitochondrial channel's mean
//  over the column on every frame, less that frame's z stack field background,
//  is fitted with the block's BleachFactors, and every row carries
//  Nellie_Fade_Fitted_3D and Nellie_Fade_Factor_Last_3D. Nothing is corrected.
//
//  THE STACK-END FLAG, QC_Touches_Stack_End_3D, 1 or 0 on each frame, is no
//  trend: over time it is the frames it is 1 on,
//  Nellie_QC_Touches_Stack_End_Frame_Count_3D, one column a part ticked.
//
//  NELLIE_MITOCHONDRIAL_MASK, A 4D STACK OF LABELS, every run: each frame's
//  mitochondria as Mito morphology 3D (Nellie) labels them (the mask's
//  26-connected components), label N on frame t that frame's Object_Number N.
//  Following one from frame to frame is Object tracking's.
//
//  PER OBJECT: Mito morphology 3D's per-object rows on
//  each frame, with the frame and its time after the Label, objects numbered on
//  each frame alone. The analysis apps cannot read that file.
//
//  ONE MASK FOR EVERY FRAME, the sheet's Masks row:
//  Nellie runs once on each series' mean over time, a z stack (the block's
//  MeanAs3D), as the Z-stacks routine runs it on a selection, and its
//  mitochondria are saved as Nellie_Mitochondrial_Mask_Fixed, the same labels
//  on every frame (the block's SaveFixedMask). The run measures nothing.
//
//  Flow:
//    1. Config read, Timecourse 3D Selections/ walked, every file's dimensions
//       read, the ones too large for memory left out, the merged series found
//    2. Masks - when a mask with z planes and frames is
//       saved for these selections
//    3. One sheet beside a frame of a series: the Masks row, Output, the
//       channel, the readouts (Mitochondrial morphology 3D's, then the
//       motility), the stack-end row, Timing and Over time, with what the run
//       needs in memory and time. Measure, or Save masks only. Nothing to tune
//    4. Nellie installed when it is not, and its worker started
//    5. Measurement pass, series by series: with a motility readout ticked
//       Nellie's tracking on the series whole, then frame by frame, in batch
//       mode
// =====================================================================

// ===== user-facing state ====================================================
var MITO_CHANNEL    = 1;

// ===== fixed in code ========================================================
/* Mitochondrial morphology 3D's defaults, which its measuring functions read
 * (Mt3NormFor, Mt3BottomFor, Mt3Measure): the skeleton's grid, the depth
 * brightness ratio's pre-blurred channel and yardstick bottom, 26-connected
 * objects (Nellie's own in 3D)
 */
var AXIAL_RATIO     = 3;
var PRE_BLUR_SIGMA  = 1.00;
var BOTTOM_NO_ZEROS = 1;
var CONNECTIVITY    = 26;
//Every column written carries it (Nellie readout scope, decision 2)
var NELLIE_PREFIX = "Nellie_";

// ===== Nellie's run, for the record =======================================
var NellieVersions = "";
var NellieLowMemory = 0;
var NellieOutsidePx = 0;
var NellieOutsideSel = 0;
var NellieDiagRows = "";
var NellieSeconds = 0;
var NellieInstalled = "";

//The sheet's answer a harness gives in the operator's place, "" for the operator
var Nellie3SetupScripted = "";
/* REPEAT ANALYSIS and APPLY SETTINGS ONLY, under the same names as the 2D
 * routine's, whose functions these repeat
 */
var MitoRepeat = 0;
var MitoPixelTyped = 0;
var MitoApplied = 0;
var MitoAppliedLines = newArray(0);
var MitoAppliedText = "";
var MitoAppliedChannel = 0;
var MitoAppliedPixel = 0;
//Mt3Skel's total length, declared beside it in Mitochondrial morphology 3D
var Mt3LenUmSum = 0;

// ===== internal =============================================================
var MeasCol   = newArray(0);
var MeasLabel = newArray(0);
var MeasHead  = newArray(0);
var MeasOn    = newArray(0);
//Each column's descriptor, the sentence beside its box
var MeasText  = newArray(0);

/* The selections Smart settings shows, one per row (two when the experiment
 * has two), each kept open hidden for the whole search: its channel repaired
 * of hot pixels (Mt3Raw_r<n>), its footprint on every plane (Mt3Cell_r<n>),
 * the pre-blurred channel (Mt3Norm_r<n>) and the local-mean difference
 * (Mt3Work_r<n>) for the last settings that needed them, keyed so a candidate
 * that differs only in its cuts reuses them, the two ridges' keep masks for
 * that pre-blur (Mt3ZKeep_r<n>, Mt3XyKeep_r<n>), and the display stack
 * (Mt3Base_r<n>) and footprint (Mt3Region_r<n>) the pages draw on. The
 * measurement pass uses row 0 the same way, one selection at a time.
 */
var Mt3Rows = 1;
var Mt3RowIdx = newArray(-1, -1);
var Mt3NormKey = newArray("", "");
var Mt3WorkKey = newArray("", "");
var Mt3RidgeKey = newArray("", "");
var Mt3SignKey = newArray("", "");
var Mt3Top = newArray(0, 0);
var Mt3Bottom = newArray(0, 0);
var Mt3BlurZ = newArray(0, 0);
var Mt3LmSigma = newArray(0, 0);
var Mt3LmZ = newArray(0, 0);
var Mt3FpUm2 = newArray(0, 0);
var Mt3HotN = newArray(0, 0);
var Mt3MaxVal = newArray(0, 0);
var Mt3MaxN = newArray(0, 0);
var Mt3RowBg = newArray(0, 0);
var Mt3RowBgW = newArray(0, 0);

//The round on show: one candidate per page, its masks Mt3P<k>_r<n>
var Mt3Round = 1;
var CandLI = newArray(0);
var CandDet = newArray(0);
var CandBlur = newArray(0);
var CandXyr = newArray(0);
var CandA = newArray(0);
var CandCur = newArray(0);
var CandObj = newArray(0);
var CandVox = newArray(0);
var CandKept = newArray(0);
var Mt3PageOf = newArray(0);
//What the pages window answered last, carried into the next showing
var Mt3Page = 0;
var Mt3Bright = "";
var Mt3Zoom = "";
var Mt3Lens = newArray("", "");

//One selection's readouts, set by Mt3Mask and Mt3Measure. Mt3NComp is the
//gate's 26-connected objects, Mt3NObjects the cut's (step 5c), the count written
var Mt3NComp = 0;
var Mt3NObjects = 0;
var Mt3LocalCut = 0;
var Mt3SeedCut = 0;
var Mt3ZCut = 0;
var Mt3XyCut = 0;
var Mt3HoleVox = 0;
var Mt3FilledVox = 0;
var Mt3MitoVox = 0;
var Mt3VoxUm3 = 0;
var Mt3LenUm = 0;
var Mt3Branches = 0;
var Mt3Junctions = 0;
var Mt3EndsN = 0;
var Mt3EndsTagged = 0;
var Mt3Skeletons = 0;
var Mt3WidthUm = NaN;
var Mt3DepthUm = 0;
var Mt3DepthRatio = NaN;
var Mt3Touch = 0;
/* THE MITOCHONDRIA ON THE STACK'S FIRST OR LAST PLANE (Mt3StackEnds, Mito
 * morphology 3D's): the sheet's Objects on the stack's first or last plane
 * (the block's StackEndRow), Mt3EdgeBlank 0 measuring them as found, the
 * default, 1 leaving their per-object size and shape NA (Mt3WriteObjects),
 * applied settings' answer when they hold one (Nellie3AppliedDefaults);
 * Mt3EdgeN the cut's objects there in the selection just measured, Mt3EdgeObj
 * over the run, in Mt3EdgeSel selections, the first twelve named (Mt3NoteEdge)
 */
var Mt3EdgeBlank = 0;
var Mt3EdgeN = 0;
var Mt3EdgeObj = 0;
var Mt3EdgeSel = 0;
var Mt3EdgeNames = "";
var Mt3FirstZ = 0;
var Mt3LastZ = 0;
/* A MASK THAT LEAVES NO SKELETON: Mt3NoSkeleton 1 for
 * the selection or frame just measured (Mt3Measure), whose skeleton's nine
 * readouts are then NA (Mt3MeasureValues), and Mt3ObjectNoSkel 1 while
 * Mt3WriteObjects writes a mitochondrion in a piece of the mask left with no
 * skeleton. Mt3PiecesBack and Mt3PiecesLost the pieces Skeletonize erased
 * whole in it, given a skeleton again or not (Mt3SkelRescue), and the two
 * with N over the run. Mt3NoSkelN the selections (the frames, in a time
 * series) measured without a skeleton over the run, the first twelve named
 * (Mt3NoteNoSkeleton, Mt4NoteNoSkeleton)
 */
var Mt3NoSkeleton = 0;
var Mt3ObjectNoSkel = 0;
var Mt3PiecesBack = 0;
var Mt3PiecesLost = 0;
var Mt3PiecesBackN = 0;
var Mt3PiecesLostN = 0;
var Mt3NoSkelN = 0;
var Mt3NoSkelNames = "";
//The voxel the first measured selection carried, and how many differed from it
var Mt3VoxelText = "";
var Mt3VoxelOdd = 0;
//The review pictures' folder, and the ones that could not be written
var Mt3ReviewDir = "";
var Mt3ReviewFails = 0;
var Mt3ReviewWhy = "";
//The selections measured with no background, so with the hot-pixel guard off
var Mt3NoBgCount = 0;
var Mt3NoBgNames = "";

var LogStarted = false;
var LogDeferred = false;
var LogBuffer = "";
var SkipCount = 0;
var SkipNames = "";




//The sheet's answer a harness gives in the operator's place, "" for the operator
var Nellie4SetupScripted = "";
/* A frame Nellie failed on (Nellie4Call): 1, with Nellie's own words, while
 * the frame is measured; it is then NA in every readout and left out of every
 * summary, counted and named a series at a time (MitoTFrameFailed)
 */
var Nellie4Failed = 0;
var Nellie4Why = "";
/* THE TIME THE SHEET SAYS (Nellie4NeedsText): Nellie and the measuring of one
 * frame at about NELLIE4_MS_PER_FRAME milliseconds and NELLIE4_MS_PER_MVOX more a
 * million voxels of its column, fitted to four real sets (0.88 and 1.07
 * s a frame of 0.41 and 0.45 million voxels, idr0041's, and 1.98 and 2.95 s of
 * 1.5 and 2.9 million, Fast4DReg's), Nellie's start and a first install aside
 */
var NELLIE4_MS_PER_FRAME = 610;
var NELLIE4_MS_PER_MVOX = 840;
/* AND NELLIE'S TRACKING, with a motility readout ticked (Nellie4Motion): about
 * NELLIE4_MOT_MS_PER_FRAME milliseconds a frame and NELLIE4_MOT_MS_PER_MVOX more
 * a million voxels of its column, the segmentation it repeats included, fitted
 * to the same sets (0.60 and 0.72 s a frame more on idr0041's, 2.82 and 3.78 s
 * on Fast4DReg's): it grows with the series' voxels, not its frames alone
 */
var NELLIE4_MOT_MS_PER_FRAME = 20;
var NELLIE4_MOT_MS_PER_MVOX = 1490;
/* THE MOTILITY READOUTS' CATALOGUE (Nellie4MotilityMeasures), Mito morphology T
 * (Nellie)'s made 3D, Total alone: each entry's three boxes as "1,0,0"
 */
var MotCol    = newArray(0);
var MotLabel  = newArray(0);
var MotHead   = newArray(0);
var MotOn     = newArray(0);
var MotText   = newArray(0);
/* The series open now: each motility readout's value on every frame, NaN where
 * a frame has none (NTMotion, a block of frames a readout, as Mito morphology T
 * (Nellie) keeps it); the readouts ticked (NTMotAny) and whether any is
 * (Nellie4MotilityAny, motility3dt runs then). Over the run: the series
 * tracked, those Nellie could not track with the first twelve named, and the
 * seconds the tracking took
 */
var NTMotion = newArray(0);
var NTMotAny = newArray(0);
var Nellie4MotilityAny = 0;
var N4MotTracked = 0;
var N4MotFailed = 0;
var N4MotFailNames = "";
var N4MotSeconds = 0;
/* WHAT A FADE CAN DO TO NELLIE'S READOUTS, in the notes and the settings: the
 * 2D measurement, since no z stack has been faded and measured, and
 * a quarter's fade on synthetic tubes. No comma: the settings
 * file's CsvSafe
 */
var NELLIE4_FADE_WORDS = "up to 58% from frame 1 in 2D, in tests on cells faded to 0.4 over six frames";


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

BuildNellie3Measures();
Nellie4MotilityMeasures();

// ---- Files ------------------------------------------------------------
Build4DFileList();
if (PathList.length == 0) {
    n4None = "No time series with z were found under " + ResultsPath + "\n \n"
        + "Mitochondrial morphology 3D T (Nellie) reads the Timecourse 3D Selections folder inside each condition.\n"
        + "Segmentation and Draw ROIs save it for time series with z when\n"
        + "Save full z stacks is On in Setup.";
    n4Big = Big4DNote();
    if (n4Big != "") n4None = n4Big;
    exit(n4None);
}

//Which series Setup merged from separate files (the boundary record), before anything asks
LoadBoundaryManifest();
ClassifySeries();
if (NativeSelections == 0) {
    exit("Every series here was merged from separate files.\n \n"
        + "Merged series have no frame interval, so their mitochondria cannot be followed\n"
        + "over time here.");
}

/* REPEAT ANALYSIS: analysis 1's channel, readouts, motility, mask, output, stack-end
 * row, summaries, clock and interval applied (Nellie4RepeatApply), and no
 * window opens. Nellie itself has nothing to repeat. The first series acquired
 * as one file's frame interval, off its header (I4Prime).
 */
MitoRepeat = Nellie4RepeatApply();
//The hot pixels' readout has its Total box alone, as the sheet answers it (Mt3TotalOnlyParts)
if (MitoRepeat == 1) Mt3TotalOnlyParts();
I4Prime();
if (MitoRepeat == 0) {
    AskMaskUse();
    if (MeasureMask != "") BuildNellie3Measures();
    MitoApplied = Nellie4AppliedDefaults();
    setBatchMode(true);
    Nellie4ShowFrame();
    Mt3ShowReference();
    /* The Masks row's drift warning (D8): how many series are not
     * drift-registered, read hidden before the sheet (FixedDriftSurvey)
     */
    n4Drifts = FixedDriftSurvey();
    FixedAlert = FixedDriftAlert(n4Drifts[0], n4Drifts[1]);
    selectImage("Original Image");
    setBatchMode(false);
    Mt3PlaceReference();
    Nellie4SetupDialog();
}
close("*");

//Nellie installed the first time, and its worker started (Mito morphology 3D (Nellie)'s Nellie3Prepare)
Nellie3Prepare();
//The clock, the rate and the columns, settled once whichever way the sheet was answered
Nellie4Settle();


// =====================================================================
//                          Measurement pass
// =====================================================================

RaiseMainWindow();
setBatchMode(true);

CellCount   = 0;
RowsWritten = 0;
LogDeferred = true;
SkipCount = 0;
SkipNames = "";
RowLabels = newArray(0);
RowValues = newArray(0);
/* The extra file the Output row asked for, started before the pass: none for
 * Population, and none for Save masks only. Per object's rows go through a
 * file of a frame's own first, in this run's own folder (MitoTFrameRows,
 * Mt4ObjectsMove), so the frame and its time can follow the Label.
 */
Mt3ObjectPath = "";
Mt3ObjectRows = 0;
Mt4ObjectPath = "";
MitoTracePath = "";
n4Run = Nellie4RunFolder();
MitoTFrameRows = n4Run + "frame objects.csv";
if (Mt3MasksOnly == 0) {
    if (Mt3Output == "objects") {
        n4ObjHead = Mt4ObjectHeader();
        Mt4ObjectPath = ExtraFileStart("objects", n4ObjHead);
    }
    if (Mt3Output == "traces") {
        n4TrHead = Nellie4TraceHead();
        MitoTracePath = ExtraFileStart("traces", n4TrHead);
    }
}
n4Step = 0;
n4T0 = getTime();
for (f = 0; f < PathList.length; f++) {
    n4Step = ReportProgressStep(f, PathList.length, n4Step, "Nellie 3D T measurement", "measured");
    CellCount++;
    //No clock: skipped and counted
    if (SeriesMerged[f] == 1) {
        MergedSkipped++;
        continue;
    }
    mskHad = MasksSaved;
    Nellie4MeasureOne(f);
    close("*");
    //A selection this run saved no mask for keeps no earlier run's either
    if (MasksSaved == mskHad) {
        mskName = MITO_MASK;
        if (FixedMask == 1) mskName = FixedMaskName(mskName);
        DropOldMask(mskName, f);
    }
}
n4Step = ReportProgressStep(PathList.length, PathList.length, n4Step, "Nellie 3D T measurement", "measured");
PassMs = getTime() - n4T0;
close("*");
setBatchMode(false);
//Nellie's worker stopped once the pass is done (the 2D routine's note)
n4Stop = NellieCall("stop");
//This run's own temporary folder, and nothing else
Nellie4RunClean();
LogDeferred = false;
Mt3FlushLog();
Mt3FlushRows();

n4RowsWanted = CellCount - MergedSkipped - SkipCount;
if (Mt3MasksOnly == 1) n4RowsWanted = 0;
Mt3LogLine("Series found: " + PathList.length + "   opened: " + CellCount
    + "   skipped: " + SkipCount + "   merged: " + MergedSkipped);
Mt3LogLine("Rows expected: " + n4RowsWanted + "   rows written: " + RowsWritten
    + "   rows in the table: " + nResults + "   masks saved: " + MasksSaved);

n4BigNote = Big4DNote();
if (n4BigNote != "") AddCompletionNote(n4BigNote);
if (SkipCount > 0) {
    n4SkipNote = "" + RecordCount(SkipCount, "series was", "series were") + " skipped:\n" + SkipNames;
    AddCompletionNote(n4SkipNote);
}
DroppedMasksNote();
if (MergedSkipped > 0) {
    n4MergedNote = "" + RecordCount(MergedSkipped, "selection", "selections") + " in " + d2s(MergedSeriesCount, 0)
        + " series merged from separate files had to be skipped.\n"
        + "Merged series have no frame interval, so they have no readouts over time here.";
    AddCompletionNote(n4MergedNote);
}
//Skipped for its clock or the run's mask, a series still has its mitochondria found and its mask saved
if (IntervalSkipped + NoMask > 0) {
    n4KeptNote = "The series skipped for having another frame interval";
    if (NoMask > 0) {
        n4KeptNote = "The series skipped for having no " + MeasureMask;
        if (IntervalSkipped > 0) n4KeptNote = "The series skipped for having another frame interval or no " + MeasureMask;
    }
    n4KeptNote = n4KeptNote + " still had their mitochondria found on every frame, and their " + MITO_MASK + " saved.";
    AddCompletionNote(n4KeptNote);
}
//Frames Nellie failed on: every readout NA there
if (MTFrameFails > 0) {
    n4FrameNote = "" + RecordCount(MTFrameFails, "frame", "frames") + " in " + d2s(MTFrameSeries, 0)
        + " series could not be measured and will be missing from every summary:\n" + MitoTFrameNames;
    AddCompletionNote(n4FrameNote);
}
//The block's words for mitochondria the stack may have cut off, measured as found or their size and shape left blank
if (Mt3EdgeSel > 0) {
    n4EdgeWord = " mitochondria";
    if (Mt3EdgeObj == 1) n4EdgeWord = " mitochondrion";
    n4EdgeWhat = d2s(Mt3EdgeObj, 0) + n4EdgeWord + ", counted on each frame they were found on, in "
        + d2s(Mt3EdgeSel, 0) + " of " + d2s(RowsWritten, 0) + " selections";
    n4Flagged = 0;
    for (n4f = 0; n4f < MeasCol.length; n4f++) {
        n4fCol = MeasCol[n4f];
        if (n4fCol != "QC_Touches_Stack_End_3D") continue;
        n4fOn = ReadoutPart(MeasOn[n4f], 0) + ReadoutPart(MeasOn[n4f], 1) + ReadoutPart(MeasOn[n4f], 2);
        if (n4fOn > 0) n4Flagged = 1;
    }
    if (Mt3Output != "population") n4Flagged = 1;
    n4EdgeNote = StackEndNote(Mt3EdgeObj, n4EdgeWhat, Mt3EdgeNames, Mt3EdgeBlank, n4Flagged);
    AddCompletionNote(n4EdgeNote);
}
//Frames whose mask leaves no skeleton: measured, their skeleton's readouts NA and left out of the summaries (Mt4NoteNoSkeleton)
if (Mt3NoSkelN > 0) {
    n4NoSkNote = "" + RecordCount(Mt3NoSkelN, "frame", "frames") + " in " + d2s(Mt4NoSkelSel, 0) + " series had no skeleton, because the\n"
        + "mask left none. The length, ends, junctions, branches and width are NA there,\n"
        + "and the summaries of those leave such frames out. The volume, count and depth\n"
        + "are measured:\n" + Mt3NoSkelNames;
    AddCompletionNote(n4NoSkNote);
}
//A series measured that faded, said: Nellie's readouts can move with brightness alone
n4FadeNote = Nellie4FadeNote();
if (n4FadeNote != "") AddCompletionNote(n4FadeNote);
//A set cut before the z stack's field background: each frame's background, which the fade takes off, read on its column
n4OldNote = Background3DOldNote();
if (n4OldNote != "") AddCompletionNote(n4OldNote);
if (Mt3VoxelOdd > 0) {
    n4VoxNote = "" + RecordCount(Mt3VoxelOdd, "series has", "series have") + " a different voxel size from the first one ("
        + Mt3VoxelText + "). Each was measured with its own.";
    AddCompletionNote(n4VoxNote);
}
if (CellCount != PathList.length) {
    n4VisitNote = "MISMATCH: " + d2s(CellCount, 0)
        + " of " + d2s(PathList.length, 0) + " files were opened";
    AddCompletionNote(n4VisitNote);
}
if (RowsWritten != n4RowsWanted) AddCompletionNote("MISMATCH: a series was neither skipped nor measured");
if (nResults != RowsWritten) {
    n4TblNote = "MISMATCH: the results table holds " + d2s(nResults, 0)
        + " rows, not the " + d2s(RowsWritten, 0) + " that were built";
    AddCompletionNote(n4TblNote);
}
if (MaskSaveFails > 0) {
    n4SaveNote = "" + RecordCount(MaskSaveFails, "series has", "series have") + " no saved " + MITO_MASK + ", because saving it failed. First: " + MaskSaveFailName;
    AddCompletionNote(n4SaveNote);
}
if (Mt3RegionStray > 0) {
    n4StrayNote = "MISMATCH: " + d2s(Mt3RegionStray, 0) + " skeleton voxels are in neither the In mask nor the Outside mask region";
    AddCompletionNote(n4StrayNote);
}
if (Mt4ObjectPath != "") ExtraFileEnd("objects");
if (MitoTracePath != "") ExtraFileEnd("traces");
if (Mt3ObjectStray > 0) {
    n4ObjNote = "MISMATCH: " + d2s(Mt3ObjectStray, 0) + " skeleton or resampled mask voxels are not in any mitochondrion of the per-object file";
    AddCompletionNote(n4ObjNote);
}
if (FrameOrderOnly == 1) {
    if (Mt3MasksOnly == 0) AddCompletionNote("Reported in frame numbers, not seconds. Every slope is per frame, and its\n"
        + "column says so. Do not pool these rows with rows measured in seconds.");
}
n4Drift = DriftNote(MTDriftReg, MTDriftPart, MTDriftNot, MTDriftOff, MTDriftNone);
if (n4Drift != "") AddCompletionNote(n4Drift);
//The motility readouts on series not registered, said apart: a drifting stage moves every voxel
n4MotNote = Nellie4MotilityNote();
if (n4MotNote != "") AddCompletionNote(n4MotNote);
//Series Nellie could not track: their motility NA, every other readout measured
if (N4MotFailed > 0) {
    n4MotFail = d2s(N4MotFailed, 0) + " series could not be tracked by Nellie, so the motility readouts are NA there.\n"
        + "Their other readouts are measured:\n" + N4MotFailNames;
    AddCompletionNote(n4MotFail);
}

Nellie4WriteDiagnostics();
Nellie4WriteSettings();
close("Log");
if (Mt3MasksOnly == 1) {
    //One mask for every frame says how its masks were made (the block's MasksOnlyEndAs)
    n4FixedFrames = "";
    if (FixedMask == 1) n4FixedFrames = FixedFramesText(FixedLow, FixedHigh);
    MasksOnlyEndAs(MasksSaved, n4FixedFrames);
    exit;
}
//_Nellie 3D T Results.csv, or _Nellie 3D T-<Mask> Results.csv, in its own folder
n4Results = MeasureResultsName();
WriteResultsCSV(n4Results, RowsWritten);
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
//  The sheet
// ============================================================================

/* ONE SHEET, Mito morphology 3D (Nellie)'s (Nellie3SetupDialog), with what a
 * time series adds, top to bottom: the Masks row first (the block's
 * FixedMaskRow, D8: a mask for each frame, or one mask for every frame found
 * once on each series' mean over time, with the drift warning, FixedAlert),
 * which with one mask for every frame asks none of the rows below it and
 * measures nothing; the Output row (Population, Per object or
 * Time traces); the mitochondrial channel, a choice of one, whose press shows
 * that channel on the frame beside the sheet; each readout's three boxes
 * (Mitochondrial morphology 3D's catalogue), the hot pixels' mask boxes dead,
 * then the motility's (Nellie4MotilityMeasures), whose mask boxes are dead too
 * (NellieTDeadParts, Mito morphology T (Nellie)'s);
 * the block's Objects on the stack's first or last plane (StackEndRow,
 * Mt3EdgeBlank); Timing, Timecourse's clock and frame interval
 * (TcSheetButtonsRow, TcSheetNumberRow, the interval opening on what the first
 * series acquired as one file records, I4Prime); and Over time, the block's
 * eight summaries (OverTimeRows). Above them, what the run needs in memory and
 * time (Nellie4NeedsText). Measure, or Save masks only, which saves each
 * series' mask and measures nothing. No readout, no summary or an interval
 * that is not a number above 0 shows the sheet again with its red line; a
 * harness's answer refused stops the run. A harness answers through
 * Nellie4SetupScripted (masks=<index>, output=..., channel=<k>, r0=1,0,0, ...,
 * stackend=0, clock=0, interval=..., overtime=..., button=Measure).
 */
function Nellie4SetupDialog() {
    sdOn = newArray(ChannelsDetected);
    sdAny = 0;
    for (sd = 0; sd < ChannelsDetected; sd++) {
        if (ChannelUsed[sd] == 1) sdAny = 1;
    }
    if (sdAny == 0) {
        close("*");
        exit("No channels were found in the series.");
    }
    if (MitoAppliedChannel > 0) sdOn[MitoAppliedChannel - 1] = 1;
    sdRef = 0;
    if (isOpen("Original Image")) {
        selectImage("Original Image");
        sdRef = getImageID();
    }
    //Mitochondrial morphology 3D's catalogue, then the motility's, as Mito morphology T (Nellie)'s sheet lists them
    sdAllLabel = Array.concat(MeasLabel, MotLabel);
    sdAllHead = Array.concat(MeasHead, MotHead);
    sdAllText = Array.concat(MeasText, MotText);
    sdTicks = Array.concat(MeasOn, MotOn);
    sdKind = Mt3Output;
    sdEdge = Mt3EdgeBlank;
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
    sdNeeds = Nellie4NeedsText();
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
            "Nellie finds the mitochondria on this channel, in 3D, on every frame. Pressing one shows it on the frame",
            0, sdOn, sdRef, "");
        sdReads = ReadoutRows(sdAllLabel, sdAllHead, sdAllText, sdTicks);
        //The motility rows: their Total box alone is live (Mito morphology T (Nellie)'s rule)
        sdReads = NellieTDeadParts(sdReads);
        //The hot pixels' row: its Total box alone is live (Mt3MeasuresDialog's rule)
        for (sd = 0; sd < MeasCol.length; sd++) {
            sdName = MeasCol[sd];
            if (sdName != MT3_TOTAL_ONLY) continue;
            if (MeasureMask == "") continue;
            sdAt = indexOf(sdReads, "key: 'r" + d2s(sd, 0) + "', kind: 'ticks'");
            sdLive = "live: [true, true, true]";
            sdLiveAt = -1;
            if (sdAt >= 0) sdLiveAt = indexOf(sdReads, sdLive, sdAt);
            sdNext = -1;
            if (sdAt >= 0) sdNext = indexOf(sdReads, "key: '", sdAt + 1);
            if (sdNext >= 0) {
                if (sdLiveAt > sdNext) sdLiveAt = -1;
            }
            if (sdLiveAt >= 0) sdReads = substring(sdReads, 0, sdLiveAt) + "live: [true, false, false]" + substring(sdReads, sdLiveAt + lengthOf(sdLive));
        }
        sdRows = sdMasks + ", " + sdOutRow + ", " + sdChan + ", " + sdReads;
        //Mitochondria on the stack's first or last plane, measured as found or their size and shape left blank (the block's)
        sdEdgeRow = StackEndRow(sdEdge);
        sdRows = sdRows + ", " + sdEdgeRow;
        //Timecourse's clock: what a slope is per, and the interval the seconds come from
        sdRows = sdRows + ", { key: 'timing', kind: 'section', head: 'Timing' }";
        sdRow = TcSheetButtonsRow("clock", "Report times and rates in", sdClockModes, sdIxClock,
            "Each slope is per minute, using each frame's time from the interval below. Nellie tracks at this interval and its speeds are per second",
            "Each slope is per frame, and its column name says so. Choose this when the speed of the change does not matter, not to avoid typing the interval. Nellie tracks as if frames were 1 s apart, and its speeds are per frame", "");
        sdRows = sdRows + ", " + sdRow;
        sdRow = TcSheetNumberRow("interval", "Time between frames", sdTxInterval, "s", sdIntervalLine);
        sdRows = sdRows + ", " + sdRow;
        sdRow = OverTimeRows(sdOver, sdIxClock);
        sdRow = replace(sdRow, "Slope is per minute", sdSlopeWords);
        sdRow = replace(sdRow, "Slope is per frame", sdSlopeWords);
        sdRows = sdRows + ", " + sdRow;
        sdFile = MeasureResultsName();
        sdNoteText = "Nellie 1.0.4 finds the mitochondria in 3D on every frame with its default settings, inside the same outline, and Mitochondrial morphology 3D measures each frame. Each summary ticked under Over time becomes a column in " + sdFile;
        sdNoteText = sdNoteText + "\nNellie's threshold is set on each frame. It does not drop evenly with the signal, so on a fading series a readout can change from brightness alone. Each row shows how much its series faded. The stack-end flag becomes the number of frames where it is 1";
        sdNoteText = sdNoteText + "\nThe motility readouts are Nellie's own tracking in 3D, through x, y and z. A drifting stage adds its motion to them, so a series that was not drift corrected is marked on its row";
        if (MeasureMask != "") sdNoteText = sdNoteText + "\nIn mask and Outside mask measure inside and outside " + MeasureMask + " on each frame. The motility is measured over the whole outline only";
        sdObjFile = MeasureExtraName("objects");
        sdTrFile = MeasureExtraName("traces");
        sdNoteText = sdNoteText + "\nPer object also writes each mitochondrion's own volume and readouts on every frame to " + sdObjFile
            + ", numbered separately on each frame. Time traces writes every frame's readouts to " + sdTrFile;
        if (MergedSelections > 0) {
            sdNoteText = sdNoteText + "\nSeries merged from separate files have no frame interval, so they are skipped (" + d2s(MergedSeriesCount, 0) + " of these " + d2s(MergedSeriesCount + NativeSeriesCount, 0)
                + ")";
        }
        sdNoteText = sdNoteText + "\nSave masks only saves the mitochondria found on every frame as " + MITO_MASK + " and measures nothing";
        sdNoteText = sdNoteText + "\nOne mask for every frame has Nellie find the mitochondria once on each series' mean over time and saves them as " + MITO_MASK + "_Fixed with every plane and frame. It measures nothing, so the readouts, timing and summaries below are not used";
        sdNoteText = sdNoteText + "\n" + sdNeeds;
        sdNote = EndOfRunQuote(sdNoteText);
        sdSpec = "{ title: 'Mitochondrial morphology 3D T (Nellie)', note: " + sdNote
            + ", banner: " + EndOfRunQuote(MitoAppliedText)
            + ", refuse: " + EndOfRunQuote(sdRefuse)
            + ", rows: [" + sdRows + "], buttons: [ { label: 'Measure', check: true }, { label: "
            + EndOfRunQuote(MITO_MASKS_ONLY) + ", check: false } ]";
        sdPlace = SheetPlace();
        sdSpec = sdSpec + sdPlace + " }";
        sdOut = SheetAsk("OptionsSheet.show(" + sdSpec + ")", Nellie4SetupScripted);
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
        //A harness may tick a box the sheet greys: it counts as the sheet answers it, 0
        for (sd = 0; sd < MeasCol.length; sd++) {
            sdName = MeasCol[sd];
            if (sdName == MT3_TOTAL_ONLY) {
                sdA = ReadoutPart(sdTicks[sd], 0);
                sdTicks[sd] = d2s(sdA, 0) + ",0,0";
            }
        }
        for (sd = 0; sd < MotCol.length; sd++) {
            sdA = ReadoutPart(sdTicks[MeasCol.length + sd], 0);
            sdTicks[MeasCol.length + sd] = d2s(sdA, 0) + ",0,0";
        }
        sdEdge = StackEndChoice(sdLines);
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
                if (Nellie4SetupScripted != "") {
                    close("*");
                    exit("Mitochondrial morphology 3D T (Nellie) stopped: " + sdRefuse);
                }
                for (sd = 0; sd < ChannelsDetected; sd++) sdOn[sd] = 0;
                sdOn[MITO_CHANNEL - 1] = 1;
            }
        }
    }
    for (sd = 0; sd < MeasCol.length; sd++) MeasOn[sd] = sdTicks[sd];
    for (sd = 0; sd < MotCol.length; sd++) MotOn[sd] = sdTicks[MeasCol.length + sd];
    Mt3TotalOnlyParts();
    Mt3Output = sdKind;
    Mt3EdgeBlank = sdEdge;
    sdOverN = OverTimeCount(sdOver);
    if (sdOverN > 0) OverTimeTick = sdOver;
    ClockMode = sdClockModes[sdIxClock];
    sdV = parseFloat(sdTxInterval);
    if (sdV > 0) FrameIntervalS = sdV;
    //Masks alone, measured in no mask: the program's own folder, no mask boxes, and no file beside the results
    if (sdOnlyMasks == 1) {
        Mt3MasksOnly = 1;
        Mt3Output = "population";
        MeasureMask = "";
        MeasureMaskFrom = "";
        Mt3DropMaskParts();
        Mt3EdgeBlank = 0;
    }
    //One mask for every frame keeps a clock a repeat can read, though nothing is measured against it
    if (FixedMask == 1) {
        if (FrameIntervalS <= 0) FrameIntervalS = MetaFrameIntervalS;
        if (FrameIntervalS <= 0) FrameIntervalS = 1;
        if (OverTimeTick == "") OverTimeTick = "1,0,0,0,0,0,0,1";
    }
}

/* A frame of the series the sheet shows, as Original Image: a series acquired
 * as one file drawn at random, its middle frame ((T + 1) / 2, rounded down)
 * cut out by FrameAs3D, with its fixed outline, its calibration and its
 * stamps. Its channels mapped as the pass maps them
 * (BuildTimecourseChannelPositions), so the channel row's press shows the
 * channel it names. Its opening timed (RefOpenMs, RefIndex), for the time the
 * sheet says.
 */
function Nellie4ShowFrame() {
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
    sfT0 = getTime();
    open(PathList[sfPick]);
    RefOpenMs = getTime() - sfT0;
    RefIndex = sfPick;
    rename("N4 pick");
    sfId = getImageID();
    getDimensions(sfW, sfH, sfC, sfZ, sfT);
    BuildTimecourseChannelPositions(sfC);
    sfMid = floor((sfT + 1) / 2);
    if (sfMid < 1) sfMid = 1;
    sfMade = FrameAs3D(sfId, sfMid);
    if (isOpen(sfId)) {
        selectImage(sfId);
        close();
    }
    if (sfMade != 1) exit("Mitochondrial morphology 3D T (Nellie) could not cut frame " + d2s(sfMid, 0) + " out of\n" + CleanName + "\n \nThe series is not in the form Segmentation saves.");
    selectImage("Original Image");
}

/* What the run will take, in words for the sheet: the memory the largest
 * selection needs of what ImageJ can use (Memory4DText), the selections left
 * out as too large, and the time: every series' opening at the shown series'
 * rate (bytes a millisecond, RefOpenMs) and every frame's Nellie and measuring
 * at NELLIE4_MS_PER_FRAME and NELLIE4_MS_PER_MVOX, each scaled by the series'
 * size, and apart what the motility readouts add, Nellie's tracking at
 * NELLIE4_MOT_MS_PER_FRAME and NELLIE4_MOT_MS_PER_MVOX. An estimate, said as
 * one: Nellie's start, about 7 s, and a first install are not in it.
 */
function Nellie4NeedsText() {
    inOut = Memory4DText();
    if (Big4DN > 0) {
        inBig = d2s(Big4DN, 0) + " larger than that are left out, and listed when the run ends";
        if (Big4DN == 1) inBig = "1 larger than that is left out, and listed when the run ends";
        inOut = inOut + "\n" + inBig;
    }
    inRefBytes = Dim4DW[RefIndex] * Dim4DH[RefIndex] * Dim4DC[RefIndex] * Dim4DZ[RefIndex] * Dim4DT[RefIndex] * Dim4DB[RefIndex];
    inMs = 0;
    inMotMs = 0;
    for (nk = 0; nk < PathList.length; nk++) {
        if (SeriesMerged[nk] == 1) continue;
        inBytes = Dim4DW[nk] * Dim4DH[nk] * Dim4DC[nk] * Dim4DZ[nk] * Dim4DT[nk] * Dim4DB[nk];
        inVox = Dim4DW[nk] * Dim4DH[nk] * Dim4DZ[nk];
        inMs = inMs + RefOpenMs * inBytes / maxOf(1, inRefBytes);
        inMs = inMs + Dim4DT[nk] * (NELLIE4_MS_PER_FRAME + NELLIE4_MS_PER_MVOX * inVox / 1000000);
        inMotMs = inMotMs + Dim4DT[nk] * (NELLIE4_MOT_MS_PER_FRAME + NELLIE4_MOT_MS_PER_MVOX * inVox / 1000000);
    }
    inMin = inMs / 60000;
    inTime = "Finding and measuring the mitochondria on every frame takes under a minute, after Nellie starts";
    if (inMin >= 1) inTime = "Finding and measuring the mitochondria on every frame takes about " + d2s(round(inMin + 0.4999), 0) + " min, after Nellie starts";
    inOut = inOut + "\n" + inTime;
    //Nellie's tracking, for the motility readouts alone, said apart so an operator can weigh it
    inMotMin = inMotMs / 60000;
    inMot = "The motility readouts add under a minute of Nellie's tracking";
    if (inMotMin >= 1) inMot = "The motility readouts add about " + d2s(round(inMotMin + 0.4999), 0) + " min of Nellie's tracking";
    inOut = inOut + "\n" + inMot;
    return inOut;
}

/* THE MOTILITY READOUTS, Mito morphology T (Nellie)'s seven of Nellie's
 * per-voxel motion readouts and the share tracked (NellieTMotilityMeasures),
 * made 3D: Nellie's Hierarchy computes them from its own tracking of the
 * organelles in 3D (Nellie.groovy's motility3dt), each averaged over a frame's
 * organelles inside the outline as Nellie's image level averages them, then
 * summarised over the frames like every readout here.
 *   Speed: each voxel's displacement to the next frame over the interval,
 *   through x, y and z in microns, by flow interpolated from Nellie's tracked
 *   markers. The last frame has none.
 *   Acceleration: the change of that velocity from the frame before. The
 *   first and last frames have none.
 *   Relative: the same about the least-moving voxel of the voxel's own branch,
 *   so a branch carried along whole reads 0. Angular speed in radians a second
 *   about that voxel, the cross product's in 3D. Directionality: |r2 - r1| /
 *   (r2 + r1) of the voxel's distances from it, 0 turning and 1 straight out
 *   or in.
 * Left out, as in 2D: Nellie's angular velocity and acceleration about the
 * image's corner, which change with where a crop was cut. Total alone: no mask
 * part is measured. The units are per second; in Frame numbers only Nellie
 * tracks as if 1 s apart, so they are per frame, and the columns say so
 * (NellieTMotilityStem). The names are Mito morphology T (Nellie)'s with _3D
 * last, as every readout here. Labels carry no comma. Ticked to start with:
 * the speed.
 */
function Nellie4MotilityMeasures() {
    MotCol = newArray("Mito_Speed_um_per_s_3D", "Mito_Acceleration_um_per_s_per_s_3D",
        "Mito_Relative_Speed_um_per_s_3D", "Mito_Relative_Angular_Speed_per_s_3D",
        "Mito_Relative_Acceleration_um_per_s_per_s_3D", "Mito_Relative_Angular_Acceleration_per_s_per_s_3D",
        "Mito_Directionality_3D", "Mito_Tracked_Fraction_3D");
    MotLabel = newArray("Speed (um/s)", "Acceleration (um/s/s)",
        "Speed within each branch (um/s)", "Turning within each branch (radians/s)",
        "Acceleration within each branch (um/s/s)", "Turning acceleration within each branch (radians/s/s)",
        "Directionality within each branch", "Share of mitochondria tracked");
    MotHead = newArray("Motility (Nellie's tracking)", "", "", "", "", "", "", "");
    MotOn = newArray("1,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0");
    MotText = newArray(
        "How fast the mitochondria move: each voxel's displacement to the next frame through x, y and z divided by the time between frames, averaged over the frame's mitochondria. A drifting stage adds its own motion",
        "How fast that speed changes: each voxel's change of velocity from the frame before, averaged",
        "How fast each branch changes shape: each voxel's speed relative to the least-moving voxel of its own branch, so a branch that only moves as a whole is 0",
        "How fast each branch turns: each voxel's angular speed around that least-moving voxel, in radians per second",
        "The change of the speed within each branch from the frame before",
        "The change of the turning within each branch from the frame before, in radians per second per second",
        "Whether voxels move straight away from or towards their branch's least-moving voxel (1) or around it (0)",
        "The share of the frame's mitochondria voxels that Nellie's tracking gave a velocity. The last frame has none, because no frame follows it");
    for (bnm = 0; bnm < MotText.length; bnm++) {
        bnmStem = NellieTMotilityStem(bnm);
        MotText[bnm] = NELLIE_PREFIX + bnmStem + ": " + MotText[bnm];
    }
}

/* THE CLOCK AND THE COLUMNS, settled once whichever way the sheet was
 * answered (Nellie4SetupDialog, or a repeat, Nellie4RepeatApply), as Mito
 * morphology 3D T settles them (Mt4Settle), the columns Nellie4BuildColumns'
 */
function Nellie4Settle() {
    FrameOrderOnly = 0;
    if (ClockMode == CLOCK_FRAMES) FrameOrderOnly = 1;
    if (isNaN(FrameIntervalS)) FrameIntervalS = 1;
    if (FrameIntervalS <= 0) FrameIntervalS = 1;
    //A repeat is measured at the interval these series record
    if (MitoRepeat == 1) {
        if (FrameOrderOnly == 0) FrameIntervalS = RepeatFrameInterval(FrameIntervalS, 1 - Mt3MasksOnly);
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
    Nellie4BuildColumns();
}

/* THE COLUMNS, Mito morphology 3D T's (Mt4BuildColumns), each prefixed
 * Nellie_ (Mito morphology 3D (Nellie)'s Nellie3ColumnList), so they never
 * share a name with Mito morphology 3D T's in the apps:
 * Nellie_Mito_Volume_per_Selection_Area_Mean_3D,
 * Nellie_QC_Touches_Stack_End_Frame_Count_3D; then the motility readouts,
 * Total alone, as Mito morphology T (Nellie) names them with _3D last
 * (Nellie_Mito_Speed_Mean_um_per_s_3D, Nellie_Mito_Speed_Slope_um_per_s_per_min_3D);
 * then Nellie_Frame_Count_3D and each part's, the fade, Nellie_Fade_Fitted_3D
 * and Nellie_Fade_Factor_Last_3D, and with a motility readout ticked
 * Nellie_Frames_Registered_3D. MTColRead -100 - k is motility readout k, -1 a
 * frame count, -2 the fade fitted, -3 its last factor, -4 registered.
 * NTMotAny and Nellie4MotilityAny say which motility readouts are ticked.
 */
function Nellie4BuildColumns() {
    MitoColNames = newArray(0);
    MTColRead = newArray(0);
    MTColPart = newArray(0);
    MTColSum = newArray(0);
    MTPartWant = newArray(3);
    MTReadAny = newArray(MeasCol.length);
    for (bcm = 0; bcm < MeasCol.length; bcm++) {
        for (bcp = 0; bcp < 3; bcp++) {
            bcOn = ReadoutPart(MeasOn[bcm], bcp);
            if (bcOn != 1) continue;
            MTPartWant[bcp] = 1;
            MTReadAny[bcm] = 1;
            bcName = MeasCol[bcm];
            if (bcName == "QC_Touches_Stack_End_3D") {
                bcCol = ReadoutColumn(MT4_EDGE_FRAMES, bcp);
                bcCol = NELLIE_PREFIX + bcCol;
                MitoColNames = Array.concat(MitoColNames, bcCol);
                MTColRead = Array.concat(MTColRead, bcm);
                MTColPart = Array.concat(MTColPart, bcp);
                MTColSum = Array.concat(MTColSum, -2);
                continue;
            }
            for (bcs = 0; bcs < 8; bcs++) {
                bcsOn = ReadoutPart(OverTimeTick, bcs);
                if (bcsOn != 1) continue;
                bcStem = OverTimeColumn(bcName, bcs, FrameOrderOnly);
                bcCol = ReadoutColumn(bcStem, bcp);
                bcCol = NELLIE_PREFIX + bcCol;
                MitoColNames = Array.concat(MitoColNames, bcCol);
                MTColRead = Array.concat(MTColRead, bcm);
                MTColPart = Array.concat(MTColPart, bcp);
                MTColSum = Array.concat(MTColSum, bcs);
            }
        }
    }
    //The motility readouts, Total alone, from their stems (Mito morphology T (Nellie)'s NellieTMotilityStem)
    NTMotAny = newArray(MotCol.length);
    Nellie4MotilityAny = 0;
    for (bcm = 0; bcm < MotCol.length; bcm++) {
        bcOn = ReadoutPart(MotOn[bcm], 0);
        if (bcOn != 1) continue;
        NTMotAny[bcm] = 1;
        Nellie4MotilityAny = 1;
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
    MitoColNames = Array.concat(MitoColNames, NELLIE_PREFIX + "Frame_Count_3D");
    MTColRead = Array.concat(MTColRead, -1);
    MTColPart = Array.concat(MTColPart, 0);
    MTColSum = Array.concat(MTColSum, -1);
    for (bcp = 1; bcp < 3; bcp++) {
        if (MTPartWant[bcp] != 1) continue;
        bcCol = ReadoutColumn("Frame_Count_3D", bcp);
        bcCol = NELLIE_PREFIX + bcCol;
        MitoColNames = Array.concat(MitoColNames, bcCol);
        MTColRead = Array.concat(MTColRead, -1);
        MTColPart = Array.concat(MTColPart, bcp);
        MTColSum = Array.concat(MTColSum, -1);
    }
    bcExtra = newArray("Fade_Fitted_3D", "Fade_Factor_Last_3D", "Frames_Registered_3D");
    for (bce = 0; bce < 3; bce++) {
        if (bce == 2) {
            if (Nellie4MotilityAny == 0) continue;
        }
        bcCol = NELLIE_PREFIX + bcExtra[bce];
        MitoColNames = Array.concat(MitoColNames, bcCol);
        MTColRead = Array.concat(MTColRead, -2 - bce);
        MTColPart = Array.concat(MTColPart, 0);
        MTColSum = Array.concat(MTColSum, -1);
    }
    RowLabels = newArray(0);
    RowValues = newArray(0);
}

/* ONE ROW, the series just measured: Mito morphology 3D T's (Mt4BuildRow),
 * each motility readout's frames summarised as the block sums them
 * (NellieTMotionOf, OverTimeValues), then the fade: Nellie_Fade_Fitted_3D 1 or
 * 0, and Nellie_Fade_Factor_Last_3D, NA unless fitted (MitoTNumber); and
 * Nellie_Frames_Registered_3D, 1 when brDrift, the series' registration stamp,
 * is Registered
 */
function Nellie4BuildRow(brDrift) {
    brLabel = MakeLabel(MITO_CHANNEL, 1, CleanName);
    RowLabels = Array.concat(RowLabels, brLabel);
    brDone = newArray(3 * MeasCol.length + MotCol.length);
    brSums = newArray((3 * MeasCol.length + MotCol.length) * 8);
    for (br = 0; br < MitoColNames.length; br++) {
        brRead = MTColRead[br];
        brPart = MTColPart[br];
        brSum = MTColSum[br];
        brText = "NA";
        if (brRead >= 0) {
            if (brSum == -2) {
                //The frames the flag is 1 on, of the frames it has a value on
                brFlag = MitoTTraceOf(brPart, brRead);
                brOn = 0;
                for (brf = 0; brf < MTFrameCount; brf++) {
                    if (brFlag[brf] == 1) brOn++;
                }
                brText = d2s(brOn, 0);
            } else {
                brSlot = brPart * MeasCol.length + brRead;
                if (brDone[brSlot] == 0) {
                    brTrace = MitoTTraceOf(brPart, brRead);
                    brEight = OverTimeValues(brTrace, MTClock, RateScale);
                    for (brk = 0; brk < 8; brk++) brSums[brSlot * 8 + brk] = brEight[brk];
                    brDone[brSlot] = 1;
                }
                brV = brSums[brSlot * 8 + brSum];
                brText = MitoTNumber(brV);
            }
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
            brV = brSums[brSlot * 8 + brSum];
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

/* THE TIME TRACES FILE's header: Label, Frame, Time_s or Time_frames, Region
 * in a mask, then each readout ticked in any part under its own name with the
 * Nellie_ prefix, part-free, since Region says the part, then each motility
 * readout ticked, its stem's name (Mito morphology T (Nellie)'s
 * NellieTTraceHead)
 */
function Nellie4TraceHead() {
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

/* The series' frames in the Time traces file: Mito morphology 3D T's rows
 * (MitoTWriteTraceRows), a row per part measured and frame, each value as Mito
 * morphology 3D writes it on that frame, "NA" where a readout has none or the
 * frame was not measured, then the motility on the Total rows alone ("NA" on In
 * and Outside, which it is not measured in), as Mito morphology T (Nellie)'s
 * NellieTWriteTraceRows writes them. Written once a series (ExtraFileRow).
 */
function Nellie4WriteTraceRows() {
    if (MitoTracePath == "") return;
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
    ExtraFileRow(MitoTracePath, wtJoined);
}


// ============================================================================
//  The series, frame by frame
// ============================================================================

/* ONE SERIES, as Mito morphology 3D T measures one (Mt4MeasureOne): open it
 * and hold it to what every series must be (Series4DUsable) and to the run's
 * frame interval, the run's mask with planes and frames when there is one
 * (OpenRunMask), whether its frames were registered (DriftStateOf). With a
 * motility readout ticked and a row to come, Nellie's tracking on the series
 * whole first (Nellie4Motion: motility3dt, each frame's motility into
 * NTMotion). Then on
 * every frame, cut out as a 3D selection (FrameAs3D) with that frame's z stack
 * field background (Read3DBackground, the fade's): the channel's planes and
 * the outline through them (Nellie3PrepareRow), the channel's mean over that
 * column less the frame's background (the fade's trace), Nellie on the frame
 * (Nellie4Mask: measure3d, the outline drawn through every plane, the mask
 * ANDed with that column, its 26-connected components the objects), the
 * frame's labels added into that frame of the series' Nellie_Mitochondrial_Mask
 * (Mt4AddLabels), and, unless the run saves masks only, Mito morphology 3D's
 * Mt3Measure on that frame, its values kept (Mt4Keep) and, with Per object,
 * its rows moved over with the frame (Mt4ObjectsMove). Then the series' fade
 * (Nellie4Fade), its mask saved, every plane and frame, and its row
 * (Nellie4BuildRow) and, with Time traces, its frames (Nellie4WriteTraceRows).
 * A frame not measured has no motility either (NellieTNoMotion).
 *
 * SKIPPED BY NAME, ONCE (SkipCell): a series that is not one this program
 * reads (Series4DUsable), one at another rate than the first in seconds, one
 * without the run's mask (OpenRunMask), and one no frame of which could be
 * measured. The second and third still have their mitochondria found on every
 * frame and their mask saved. A FRAME NELLIE FAILS ON (a frame flat inside the
 * outline is one way: its filter's levels have nothing to cut) is NA in every
 * readout, left out of every summary and empty in the mask, counted and named
 * a series at a time (MitoTFrameFailed). With one mask for every frame (D8)
 * Nellie runs once, on the series' mean over time, and nothing is measured
 * (Nellie4Fixed).
 */
function Nellie4MeasureOne(moIndex) {
    CleanName = NameList[moIndex];
    close("*");
    OpenZipPlain(PathList[moIndex]);
    rename("Original Image");
    getDimensions(moW, moH, moC, moZ, moT);
    moGood = Series4DUsable();
    if (moGood == 0) return;
    //On two planes Nellie's filter leaves nothing, whatever is in them (Nellie.groovy's motility3dt)
    if (moZ < 3) {
        SkipCell("has fewer than 3 z slices, and Nellie needs 3 or more");
        return;
    }
    moDrift = DriftStateOf();
    moMeasure = 1;
    if (Mt3MasksOnly == 1) moMeasure = 0;
    if (moMeasure == 1) {
        if (FrameOrderOnly == 0) {
            moOwnS = SeriesIntervalS();
            moRunS = MetaFrameIntervalS;
            if (moRunS <= 0) moRunS = FrameIntervalS;
            if (moOwnS > 0) {
                if (abs(moOwnS - moRunS) > 0.01 * moRunS) {
                    IntervalSkipped++;
                    moWhy = "has " + d2s(moOwnS, 4) + " s between frames, and this run measures at "
                        + d2s(moRunS, 4) + " s. Measure series with another frame interval in a separate run";
                    SkipCell(moWhy);
                    moMeasure = 0;
                }
            }
        }
    }
    BuildTimecourseChannelPositions(moC);
    //The first series' voxel, and the series at another: a series masked and not measured counts too
    Mt3NoteVoxel();
    //ONE MASK FOR EVERY FRAME (D8): Nellie on the series' mean over time, once
    if (FixedMask == 1) {
        Nellie4Fixed(moIndex, moDrift);
        return;
    }
    moMasked = 0;
    if (moMeasure == 1) {
        moMasked = OpenRunMask(moIndex);
        if (moMasked < 0) moMeasure = 0;
        if (moMasked == 1) {
            selectImage("Selection Mask");
            rename("Mt4 Series Mask");
        }
    }
    selectImage("Original Image");
    run("Select None");
    rename("Mt4 Series");
    moSeries = getImageID();
    newImage("Mt4 Labels", "16-bit black", moW, moH, 1, moZ, moT);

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
    //Each motility readout on every frame, NaN until Nellie's tracking gives it, on the series whole, before its frames
    NTMotion = newArray(MotCol.length * moT);
    Array.fill(NTMotion, NaN);
    if (moMeasure == 1) {
        if (Nellie4MotilityAny == 1) Nellie4Motion(moSeries);
    }
    //The fade's trace: the channel's mean over the column less the frame's background, NaN where none reads
    N4FadeTrace = newArray(moT);
    N4FadeBgLost = 0;
    moEdgeObj = 0;
    moEdgeFrames = 0;
    moNoSkList = "";
    moNoSkN = 0;
    for (mt = 1; mt <= moT; mt++) {
        showStatus("Nellie 3D T: frame " + d2s(mt, 0) + " of " + d2s(moT, 0));
        mtOk = FrameAs3D(moSeries, mt);
        if (mtOk == 0) {
            close("*");
            exit("Mitochondrial morphology 3D T (Nellie) could not cut frame " + d2s(mt, 0) + " out of this series:\n" + CleanName);
        }
        //This frame's background, its z stack field background cut to the frame: the fade's
        Read3DBackground();
        Mt3CellMask = 0;
        if (moMasked == 1) {
            selectImage("Mt4 Series Mask");
            run("Select None");
            run("Duplicate...", "title=[Selection Mask] duplicate frames=" + d2s(mt, 0));
            Mt3CellMask = 1;
        }
        mtReady = Nellie3PrepareRow();
        if (!mtReady) {
            MitoTFrameFailed(mt, "no outline");
            NellieTNoMotion(mt);
            N4FadeTrace[mt - 1] = NaN;
        } else {
            mtMean = Nellie4ColumnMean();
            mtBg = BgSub3D[MITO_CHANNEL - 1];
            if (isNaN(mtBg)) N4FadeBgLost = 1;
            N4FadeTrace[mt - 1] = mtMean - mtBg;
            mtDiag = lengthOf(NellieDiagRows);
            Nellie4Mask();
            Nellie4DiagFrame(mtDiag, mt);
            if (Nellie4Failed == 1) {
                MitoTFrameFailed(mt, Nellie4Why);
                NellieTNoMotion(mt);
            } else {
                MTFramesDone++;
                Mt4AddLabels(mt);
                if (moMeasure == 1) {
                    Mt3ObjectPath = "";
                    if (Mt4ObjectPath != "") {
                        if (File.exists(MitoTFrameRows)) mtGone = File.delete(MitoTFrameRows);
                        Mt3ObjectPath = MitoTFrameRows;
                    }
                    Mt3Measure(0);
                    Mt3ObjectPath = "";
                    //The pieces Skeletonize erased, over the run, and a frame whose mask leaves no skeleton, its number kept
                    Mt3PiecesBackN = Mt3PiecesBackN + Mt3PiecesBack;
                    Mt3PiecesLostN = Mt3PiecesLostN + Mt3PiecesLost;
                    if (Mt3NoSkeleton == 1) {
                        if (moNoSkList != "") moNoSkList = moNoSkList + ", ";
                        moNoSkList = moNoSkList + d2s(mt, 0);
                        moNoSkN++;
                    }
                    //Nellie's objects on the stack's first or last plane on this frame
                    Mt3StackEnds(0);
                    if (Mt3EdgeN > 0) {
                        moEdgeFrames++;
                        moEdgeObj = moEdgeObj + Mt3EdgeN;
                    }
                    Mt4Keep(mt);
                    Mt4ObjectsMove(mt);
                }
            }
        }
        Nellie3CloseRow();
        if (isOpen("Selection Mask")) close("Selection Mask");
        if (isOpen("Original Image")) close("Original Image");
    }
    if (isOpen("Mt4 Series Mask")) close("Mt4 Series Mask");
    selectImage(moSeries);
    rename("Original Image");
    if (MTFramesDone == 0) {
        close("Mt4 Labels");
        moNamed = 0;
        if (moMeasure == 1) moNamed = 1;
        if (Mt3MasksOnly == 1) moNamed = 1;
        if (moNamed == 1) SkipCell("no frame could be measured: " + MTFailWhy);
        return;
    }
    MT4FramesFound = MT4FramesFound + moT;
    moTally = moMeasure;
    if (Mt3MasksOnly == 1) moTally = 1;
    if (moMeasure == 1) MTFramesMeasured = MTFramesMeasured + MTFramesDone;
    if (moTally == 1) {
        if (MTFramesFailed > 0) {
            MTFrameFails = MTFrameFails + MTFramesFailed;
            MTFrameSeries++;
            mtfWord = " - frames ";
            if (indexOf(MTFailList, " ") < 0) mtfWord = " - frame ";
            if (MTFrameSeries <= 12) MitoTFrameNames = MitoTFrameNames + "   " + CleanName + mtfWord + MTFailList + ": " + MTFailWhy + "\n";
            if (MTFrameSeries == 13) MitoTFrameNames = MitoTFrameNames + "   ...and more\n";
        }
    }
    moSaved = SaveSelectionMaskHere("Mt4 Labels", MITO_MASK, MITO_CHANNEL, moIndex);
    close("Mt4 Labels");
    if (moSaved == 1) MasksSaved++;
    else {
        MaskSaveFails++;
        if (MaskSaveFailName == "") MaskSaveFailName = CleanName;
    }
    if (moTally == 1) {
        if (moDrift == "Registered") MTDriftReg++;
        else if (moDrift == "Partly registered") MTDriftPart++;
        else if (moDrift == "Not measured") MTDriftNot++;
        else if (moDrift == "Off") MTDriftOff++;
        else MTDriftNone++;
    }
    if (moMeasure == 0) return;
    Nellie4Fade();
    if (NTFadeFitted == 1) NTFadedSeries++;
    if (moEdgeObj > 0) Mt4NoteEdge(moEdgeObj, moEdgeFrames, moT);
    if (moNoSkN > 0) Mt4NoteNoSkeleton(moNoSkList, moNoSkN);
    Nellie4BuildRow(moDrift);
    Nellie4WriteTraceRows();
    CellsMeasured++;
}

/* NELLIE'S TRACKING ON THE SERIES OPEN NOW (n4mSeries, "Mt4 Series"), Mito
 * morphology T (Nellie)'s NellieTSeries made 3D: the mitochondrial channel
 * through every plane of every frame at once, with the fixed outline (overlay
 * entry 0) filled on an 8-bit plane ("N4 outline") as Nellie3PrepareRow fills
 * it on each plane, to Nellie.groovy's motility3dt, which finds the organelles
 * frame by frame as measure3d does on each frame cut out (the same code, the
 * same organelles) and tracks them in 3D: the voxel size in microns and the
 * frame interval in seconds go with it, or none in Frame numbers only (Nellie
 * then takes 1 s). No mask is asked back: each frame's own measure3d makes the
 * mask measured. Each motility readout's value on every frame goes into
 * NTMotion, the tracked share NaN on the last frame (nothing follows it), and
 * the tracking's seconds into Seconds in Nellie. Nellie failing on the series
 * (a frame flat inside the outline is one way, which measure3d fails on as
 * well) leaves its motility NA, counted and named (N4MotFailed), and the series
 * is measured; any other refusal is a fault in the macro, and stops.
 */
function Nellie4Motion(n4mSeries) {
    selectImage(n4mSeries);
    getDimensions(n4mW, n4mH, n4mC, n4mZ, n4mT);
    getVoxelSize(n4mPw, n4mPh, n4mPd, n4mU);
    n4mHave = SelectionROI();
    newImage("N4 outline", "8-bit black", n4mW, n4mH, 1);
    n4mOutline = getImageID();
    if (n4mHave) {
        run("Restore Selection");
        setColor(255);
        fill();
        run("Select None");
    }
    selectImage(n4mSeries);
    run("Select None");
    n4mSlot = ActualChannel(MITO_CHANNEL);
    n4mDt = FrameIntervalS;
    if (FrameOrderOnly == 1) n4mDt = 0;
    showStatus("Nellie 3D T: tracking " + CleanName);
    n4mAns = NellieCallRaw("motility3dt|" + d2s(n4mSeries, 0) + "|" + d2s(n4mSlot, 0) + "|" + d2s(n4mOutline, 0)
        + "|" + d2s(n4mPw, 9) + "|" + d2s(n4mPd, 9) + "|" + d2s(n4mDt, 9) + "|0");
    if (isOpen(n4mOutline)) {
        selectImage(n4mOutline);
        close();
    }
    selectImage(n4mSeries);
    if (!startsWith(n4mAns, "OK|")) {
        //The helper's run() words a failure in Nellie's Python "...: Nellie failed: <its last line>"
        n4mAt = indexOf(n4mAns, "Nellie failed:");
        if (n4mAt < 0) {
            close("*");
            n4mWhy = NellieReason(n4mAns);
            exit("Nellie failed on " + CleanName + ":\n" + n4mWhy + "\n \nDetails for a bug report: [motility3dt]");
        }
        n4mWhy = substring(n4mAns, n4mAt);
        N4MotFailed++;
        if (N4MotFailed <= 12) N4MotFailNames = N4MotFailNames + "   " + CleanName + ": " + n4mWhy + "\n";
        if (N4MotFailed == 13) N4MotFailNames = N4MotFailNames + "   ...and more\n";
        return;
    }
    n4mF = split(n4mAns, "|");
    if (n4mF.length != 6 + MotCol.length) exit("Nellie's motility results have " + RecordCount(n4mF.length, "field", "fields") + ", on " + CleanName + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
    n4mLow = parseInt(n4mF[4]);
    if (n4mLow == 1) NellieLowMemory++;
    n4mSec = parseFloat(n4mF[5]);
    NellieSeconds = NellieSeconds + n4mSec;
    N4MotSeconds = N4MotSeconds + n4mSec;
    for (n4mm = 0; n4mm < MotCol.length; n4mm++) {
        n4mVals = split(n4mF[6 + n4mm], ";");
        if (n4mVals.length != n4mT) exit("Nellie's motility results have " + RecordCount(n4mVals.length, "frame", "frames") + " for " + d2s(n4mT, 0) + ", on " + CleanName + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
        for (n4mt = 0; n4mt < n4mT; n4mt++) {
            n4mText = n4mVals[n4mt];
            n4mV = parseFloat(n4mText);
            NTMotion[n4mm * n4mT + n4mt] = n4mV;
        }
    }
    //The tracked share on the last frame is not 0: nothing follows it, so no velocity is defined there
    NTMotion[(MotCol.length - 1) * n4mT + n4mT - 1] = NaN;
    N4MotTracked++;
}

/* ONE MASK FOR EVERY FRAME of the series open now as
 * Original Image, series nfxIndex, its drift stamp nfxDrift. NELLIE RUNS ON THE
 * MEAN AS ITS Z-STACKS PATH RUNS ON A STACK: the series' mean over time cut out
 * as the 3D selection a frame is (the block's MeanAs3D: every channel and every
 * plane at the series' bit depth, the fixed outline, the slice labels, the
 * calibration and the stamps, each z stack field background the mean of its
 * frames'), its background read as a frame's (Read3DBackground), its row
 * prepared (Nellie3PrepareRow) and Nellie.groovy's measure3d run on it once
 * (Nellie4Mask, the call a frame takes), its 26-connected objects
 * (Mt3Objects_r0) saved as Nellie_Mitochondrial_Mask_Fixed, the same labels on
 * every frame (the block's SaveFixedMask), with the series as Original Image
 * again; a mean where Nellie finds nothing saves an empty one. Diagnostics/
 * Nellie per frame.csv gets the mean's row as frame 1. The mean takes the place
 * a frame's copy has in the memory budget, and is closed before the mask is
 * built. Nothing is measured (Mt3MasksOnly 1), no fade fitted. Nellie failing
 * on the mean skips the series by name; any other refusal stops the run, as on
 * a frame. The series masked is tallied by its drift stamp, as a Save masks
 * only run tallies one.
 */
function Nellie4Fixed(nfxIndex, nfxDrift) {
    selectImage("Original Image");
    run("Select None");
    getDimensions(nfxW, nfxH, nfxC, nfxZ, nfxT);
    rename("Mt4 Series");
    nfxSeries = getImageID();
    nfxMade = MeanAs3D(nfxSeries);
    if (nfxMade != 1) {
        SkipCell("its mean over time could not be made");
        return;
    }
    //The mean's background, its frames' z stack field backgrounds averaged
    Read3DBackground();
    Mt3CellMask = 0;
    nfxReady = Nellie3PrepareRow();
    if (!nfxReady) {
        Nellie3CloseRow();
        if (isOpen("Original Image")) close("Original Image");
        SkipCell("its mean over time has no outline");
        return;
    }
    nfxDiag = lengthOf(NellieDiagRows);
    Nellie4Mask();
    Nellie4DiagFrame(nfxDiag, 1);
    if (Nellie4Failed == 1) {
        Nellie3CloseRow();
        if (isOpen("Original Image")) close("Original Image");
        SkipCell(Nellie4Why);
        return;
    }
    //Nellie's objects as their own image, a stack of the mean's planes, before the row is closed
    close(N4_FIXED_LABELS);
    if (isOpen("Mt3Objects_r0")) {
        selectImage("Mt3Objects_r0");
        run("Select None");
        run("Duplicate...", "title=[" + N4_FIXED_LABELS + "] duplicate");
    } else {
        newImage(N4_FIXED_LABELS, "16-bit black", nfxW, nfxH, nfxZ);
    }
    Nellie3CloseRow();
    if (isOpen("Selection Mask")) close("Selection Mask");
    if (isOpen("Original Image")) close("Original Image");
    selectImage(nfxSeries);
    rename("Original Image");
    nfxSaved = SaveFixedMask(N4_FIXED_LABELS, MITO_MASK, MITO_CHANNEL, nfxIndex);
    close(N4_FIXED_LABELS);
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

/* The mitochondrial channel's mean over the column (Mt3Raw_r0, the outline
 * Mt3Cell_r0 draws through every plane), for the fade: each plane's mean
 * inside the outline, averaged, the planes holding the same pixels. Only the
 * outline's pixels are read.
 */
function Nellie4ColumnMean() {
    Mt3OutlineOn(0, "Mt3Raw_r0");
    cmZ = nSlices;
    cmSum = 0;
    for (cmz = 1; cmz <= cmZ; cmz++) {
        setSlice(cmz);
        getRawStatistics(cmN, cmMean);
        cmSum = cmSum + cmMean;
    }
    run("Select None");
    setSlice(1);
    cmOut = cmSum / cmZ;
    return cmOut;
}

/* THE SERIES' FADE, measured and said, Mito morphology T (Nellie)'s
 * (NellieTFade) on a z stack: the trace the frames gave (N4FadeTrace, the
 * mitochondrial channel's mean over the column less each frame's z stack field
 * background) fitted with the block's BleachFactors, Timecourse's exponential
 * fade with offset and its gates. NTFadeFitted 1 when the fit was believed,
 * NTFadeLast the fitted curve on the last frame over its first (NaN unless
 * fitted). A series whose background does not read on some frame has nothing
 * to take the offset off with and is not fitted, its own reason (state -4,
 * NellieTFadeWords). Each series tried is counted (NTFadeTried), and each one
 * not fitted by its reason (NTFadeWhy, states 0 to -4).
 */
function Nellie4Fade() {
    NTFadeFitted = 0;
    NTFadeLast = NaN;
    NTFadeTried++;
    if (N4FadeBgLost == 1) {
        NTFadeWhy[4] = NTFadeWhy[4] + 1;
        return;
    }
    ftFac = BleachFactors(N4FadeTrace, MTClock);
    ftState = ftFac[MTFrameCount];
    if (ftState == 1) {
        NTFadeFitted = 1;
        NTFadeLast = ftFac[MTFrameCount - 1];
    } else {
        NTFadeWhy[0 - ftState] = NTFadeWhy[0 - ftState] + 1;
    }
}

/* The end-of-run note when a series measured faded, "" when none did: how
 * many, and what it means for Nellie's readouts
 */
function Nellie4FadeNote() {
    if (Mt3MasksOnly == 1) return "";
    if (NTFadedSeries == 0) return "";
    fnOut = d2s(NTFadedSeries, 0) + " of " + d2s(CellsMeasured, 0) + " series measured faded "
        + "(Nellie_Fade_Fitted_3D 1).\nNellie's threshold is set on each frame and does not drop evenly with the signal, so on a\n"
        + "fading series its count and shape readouts can change from brightness alone, " + NELLIE4_FADE_WORDS
        + ".\nRead any Change or Slope together with Nellie_Fade_Factor_Last_3D.";
    return fnOut;
}

/* The end-of-run note on the motility readouts when a series measured was not
 * registered on every frame, "" when every one was or no motility readout is
 * ticked: a drifting stage adds its own motion to every voxel's (Mito
 * morphology T (Nellie)'s NellieTMotilityNote)
 */
function Nellie4MotilityNote() {
    if (Mt3MasksOnly == 1) return "";
    if (Nellie4MotilityAny == 0) return "";
    mnLeft = MTDriftPart + MTDriftNot + MTDriftOff + MTDriftNone;
    if (mnLeft == 0) return "";
    mnOut = "The motility readouts are unreliable on " + d2s(mnLeft, 0) + " of " + d2s(mnLeft + MTDriftReg, 0)
        + " series, which were not drift corrected\n(Nellie_Frames_Registered_3D 0). A drifting stage adds its own motion to every voxel's speed.";
    return mnOut;
}

/* The frame put in after the Label of the row Nellie3Mask just added to the
 * diagnostics (NellieDiagRows, which held dfFrom characters before it), so
 * Diagnostics/Nellie per frame.csv carries each frame's organelles and cuts
 */
function Nellie4DiagFrame(dfFrom, dfT) {
    if (lengthOf(NellieDiagRows) <= dfFrom) return;
    dfHead = substring(NellieDiagRows, 0, dfFrom);
    dfLine = substring(NellieDiagRows, dfFrom);
    if (startsWith(dfLine, "\n")) {
        dfHead = dfHead + "\n";
        dfLine = substring(dfLine, 1);
    }
    dfName = CsvSafe(CleanName);
    dfLead = dfName + ",";
    if (!startsWith(dfLine, dfLead)) exit("Mitochondrial morphology 3D T (Nellie): a diagnostics row has no Label, on " + CleanName + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
    NellieDiagRows = dfHead + dfLead + d2s(dfT, 0) + substring(dfLine, lengthOf(dfName));
}

/* Diagnostics/Nellie per frame.csv: each frame's organelles, Nellie's cut
 * over the outline's column and over the box (NA where the region held no
 * filtered value above 0), whether Nellie switched to low memory, the frame's
 * seconds in Nellie, and the labelled voxels its smoothing put past the
 * outline, cleared. For checking the run, not for analysis
 */
function Nellie4WriteDiagnostics() {
    if (NellieDiagRows == "") return;
    nwdPath = MeasurementDiagnosticsFile("Nellie per frame.csv");
    nwdHead = "Label,Frame,Organelles,Cut_over_Outline,Cut_over_Crop,Low_Memory,Seconds,Voxels_Cleared_at_Outline";
    WaitUntilWritable(nwdPath);
    File.saveString(nwdHead + "\n" + NellieDiagRows + "\n", nwdPath);
}

/* NELLIE ON ONE FRAME, as Mito morphology 3D (Nellie) runs it on a selection
 * (Nellie3Mask), but for its name and the call: Nellie4Call in NellieCall's
 * place, which answers a frame Nellie fails on (Nellie's own "Nellie failed")
 * with no organelles and Nellie4Failed 1, so the frame is NA and the run goes
 * on, as Mito morphology 3D (Nellie) goes on without a selection Nellie fails
 * on; any other refusal still stops the run. Both duplicate the outline's plane with
 * no selection on Mt3Cell_r0, so on a box wider than its outline Nellie is
 * handed the whole box, as measure3d needs. verify.sh's near_copies holds it
 * to Nellie3Mask but for those lines. Its own head, Nellie3Mask's, follows.
 */

/* NELLIE'S MASK, as Mitochondrial morphology 3D's Mt3Mask leaves its own: the
 * organelles Nellie finds on the channel's planes, the outline drawn through
 * every plane (Nellie.groovy's measure3d: the cut over the outline's column,
 * the filtered stack zeroed outside it before Nellie labels), as 0/255
 * Mt3Gated_r0, calibrated as the selection; ANDed with the outline's column,
 * since Nellie's 3x3x3 smoothing can turn on a voxel just past it (cleared and
 * counted). Its objects (Mt3Objects_r0) are its 26-connected components,
 * Nellie's own object rule in 3D, numbered by LabelRegions3D. The pre-blurred
 * channel and its yardstick's bottom (Mt3NormFor, at Mitochondrial morphology
 * 3D's default blur) are made for the depth readouts' brightness ratio alone.
 */
function Nellie4Mask() {
    Mt3NComp = 0;
    Mt3NObjects = 0;
    Mt3MitoVox = 0;
    Mt3NormFor(0, PRE_BLUR_SIGMA);
    selectImage("Mt3Raw_r0");
    getVoxelSize(nmPw, nmPh, nmPd, nmU);
    Mt3VoxUm3 = nmPw * nmPh * nmPd;
    //The mask stack, calibrated as the selection: the channel's planes emptied
    run("Select None");
    run("Duplicate...", "title=Mt3Gated_r0 duplicate");
    run("8-bit");
    run("Set...", "value=0 stack");
    nmMaskId = getImageID();
    selectImage("Mt3Cell_r0");
    run("Select None"); run("Duplicate...", "title=Nl3Outline range=1-1");
    nmOutId = getImageID();
    selectImage("Original Image");
    nmImgId = getImageID();
    nmSlot = ActualChannel(MITO_CHANNEL);
    nmAns = Nellie4Call("measure3d|" + d2s(nmImgId, 0) + "|" + d2s(nmSlot, 0) + "|" + d2s(nmOutId, 0)
        + "|" + d2s(nmPw, 9) + "|" + d2s(nmPd, 9) + "|" + d2s(nmMaskId, 0) + "|0");
    close("Nl3Outline");
    nmF = split(nmAns, "|");
    nmN = parseInt(nmF[1]);
    nmLow = parseInt(nmF[4]);
    if (nmLow == 1) NellieLowMemory++;
    nmSec = parseFloat(nmF[5]);
    NellieSeconds = NellieSeconds + nmSec;
    nmBefore = Mt3Count255("Mt3Gated_r0");
    imageCalculator("AND stack", "Mt3Gated_r0", "Mt3Cell_r0");
    Mt3MitoVox = Mt3Count255("Mt3Gated_r0");
    nmCleared = nmBefore - Mt3MitoVox;
    if (nmCleared > 0) {
        NellieOutsidePx = NellieOutsidePx + nmCleared;
        NellieOutsideSel++;
    }
    nmName = CsvSafe(CleanName);
    nmRow = nmName + "," + d2s(nmN, 0) + "," + nmF[2] + "," + nmF[3] + "," + nmF[4] + "," + d2s(nmSec, 3) + "," + d2s(nmCleared, 0);
    if (NellieDiagRows != "") NellieDiagRows = NellieDiagRows + "\n";
    NellieDiagRows = NellieDiagRows + nmRow;
    //Nellie's objects: the mask's 26-connected components
    selectImage("Mt3Gated_r0");
    getDimensions(nmW, nmH, nmC, nmZ, nmT);
    if (Mt3MitoVox == 0) {
        newImage("Mt3Objects_r0", "16-bit black", nmW, nmH, nmZ);
    } else {
        nmTop = LabelRegions3D("Mt3Gated_r0", "Mt3Objects_r0", 1, 1);
        Mt3NObjects = nmTop;
    }
    Mt3NComp = Mt3NObjects;
    selectImage("Mt3Gated_r0");
}

/* Nellie's answer to a frame (Nellie4Mask), or a stop that says what failed:
 * NellieCall but for a frame Nellie's own run fails on (its words "Nellie
 * failed", as Mito morphology T (Nellie)'s NellieTSeries reads them), which is
 * answered as no organelles found ("OK|0|NA|NA|0|0", the mask left empty), with
 * Nellie4Failed 1 and Nellie4Why its words, for the caller to leave the frame
 * NA
 */
function Nellie4Call(ncArgs) {
    Nellie4Failed = 0;
    Nellie4Why = "";
    ncOut = NellieCallRaw(ncArgs);
    if (startsWith(ncOut, "OK|")) return ncOut;
    ncAt = indexOf(ncOut, "Nellie failed:");
    if (ncAt < 0) {
        close("*");
        ncWhy = NellieReason(ncOut);
        exit("Nellie failed on " + CleanName + ":\n" + ncWhy + "\n \nDetails for a bug report: [" + ncArgs + "]");
    }
    Nellie4Failed = 1;
    Nellie4Why = substring(ncOut, ncAt);
    return "OK|0|NA|NA|0|0";
}

/* THIS RUN'S OWN FOLDER under ImageJ's temporary folder, made on first use and
 * named for the run's start, "FluoroMAP Nellie 3D T <yyyymmdd-hhmmss-ms>/", so
 * two Fijis running at once never share one: each frame's per-object rows
 * (MitoTFrameRows) go there, and the run deletes it and nothing else
 * (Nellie4RunClean)
 */
function Nellie4RunFolder() {
    if (Nellie4RunTemp != "") return Nellie4RunTemp;
    getDateAndTime(rfYr, rfMo, rfDow, rfDy, rfHr, rfMi, rfSc, rfMs);
    rfStamp = "" + rfYr + IJ.pad(rfMo + 1, 2) + IJ.pad(rfDy, 2) + "-" + IJ.pad(rfHr, 2) + IJ.pad(rfMi, 2) + IJ.pad(rfSc, 2) + "-" + IJ.pad(rfMs, 3);
    rfDir = getDirectory("temp") + "FluoroMAP Nellie 3D T " + rfStamp + "/";
    if (!File.exists(rfDir)) File.makeDirectory(rfDir);
    Nellie4RunTemp = rfDir;
    return Nellie4RunTemp;
}

//This run's folder deleted once the pass is done: its per-object rows file, then itself
function Nellie4RunClean() {
    if (Nellie4RunTemp == "") return;
    if (File.exists(MitoTFrameRows)) rcOk = File.delete(MitoTFrameRows);
    rcOk = File.delete(Nellie4RunTemp);
}


// ============================================================================
//  The settings, the record and the repeat
// ============================================================================

/* For a person, as Mito morphology 3D (Nellie)'s (Nellie3WriteSettings), with
 * what a time series adds: the summaries over time, the clock and the
 * interval, the stack-end flag over time, the fade, the motility and, with a
 * motility readout ticked, Nellie's tracking's own fixed settings and the
 * series it tracked, whether the frames were registered, the memory, the frames
 * measured and not, every count skipped and the time. No value carries a
 * comma. The record is Mitochondrial morphology 3D T (Nellie)'s, its repeat
 * keys under Nellie3DT. (Nellie4RepeatSettings). The Measurement record keeps
 * arrays of its own, built below from the same values (guidelines, The
 * Measurement record).
 */
function Nellie4WriteSettings() {
    wnTime = TimeStamp();
    wnTime = TimeShown(wnTime);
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
    //The motility as run: Nellie's tracking on every series measured, or none
    wnMotOn = Nellie4MotilityAny;
    if (Mt3MasksOnly == 1) wnMotOn = 0;
    if (FixedMask == 1) wnMotOn = 0;
    wnSteps = "Filter and Label only on each frame's z stack - Network and Markers and Hierarchy are not run - low memory off";
    wnMot = "None ticked";
    if (Mt3MasksOnly == 1) wnMot = "None - Save masks only";
    if (FixedMask == 1) wnMot = "None - one mask for every frame";
    if (wnMotOn == 1) {
        wnSteps = "Filter and Label on each frame's z stack - then on each series whole Filter and Label as on each frame and Network and Markers and Hu-moment tracking and Hierarchy's voxel motility in 3D - nodes and adjacency maps skipped - voxel reassignment not run - low memory off";
        wnMot = "per-voxel speed and acceleration from Nellie's Hierarchy, and speed, turning, accelerations and directionality relative to each branch's least-moving voxel, in 3D through x, y and z in microns. Each is averaged over the frame's organelles, as Nellie averages them over an image. The organelles are the ones found on that frame on its own. The last frame has no speed, and the first and last frames have no acceleration. Nellie's angular velocity around the image's corner is left out. Measured over the whole outline only";
    }
    if (wnMeas != "") wnMeas = substring(wnMeas, 2);
    wnMeas = replace(wnMeas, "um" + fromCharCode(178), "um^2");
    wnMeas = replace(wnMeas, "um" + fromCharCode(179), "um^3");
    wnRecMeas = wnMeas;
    if (Mt3MasksOnly == 1) wnMeas = "None - Save masks only measured no readout and wrote no results file";
    wnMask = MaskSetting();
    wnFolder = MaskFolderName();
    wnSaved = d2s(MasksSaved, 0) + " " + MITO_MASK + " files, one per series, in " + wnFolder + "/Masks/" + MITO_MASK
        + "/, with every plane and frame. Each frame's mitochondria are labels, numbered frame by frame with the same numbers as in the Per object rows";
    //The Masks row (D8): one mask for every frame names the frames its means were taken over
    wnFixedFrames = FixedFramesText(FixedLow, FixedHigh);
    wnFixed = FixedMaskSetting(FixedMask, wnFixedFrames);
    wnDetect = "Nellie runs on each frame cut out of the series, with its filter's levels and its threshold set on that frame. A frame Nellie fails on is NA in every readout and left out of every summary";
    if (FixedMask == 1) {
        wnMeas = "None - one mask for every frame measured no readout and wrote no results file";
        wnSaved = d2s(MasksSaved, 0) + " " + MITO_MASK + "_Fixed files, one per series, in " + wnFolder + "/Masks/" + MITO_MASK
            + "_Fixed/, with every plane and frame. One mask for every frame: the mitochondria Nellie found once on the series' mean over time, as labels numbered 1 to N, the same on every frame";
        wnDetect = "Nellie 1.0.4 finds the mitochondria once, on each series' mean over time (a z stack), as Mitochondrial morphology 3D (Nellie) does on a selection. Its filter's levels and its threshold are taken over the outline on every plane, and the labels are the same on every frame";
    }
    wnIn = "Not measured in a mask";
    if (MeasureMask != "") wnIn = "Nellie's mitochondria are found over the whole selection on each frame, and their mask and skeleton are then clipped to the part of the selection inside "
        + MeasureMask + " on that frame's planes and the part outside it. Each part is measured as a selection, so Selection_Area is its mean area per plane. Each "
        + "object counts once in each part it reaches. Free ends, junctions and branches are the whole skeleton's, counted where they lie, so the part's edge adds none";
    wnOut = OutputSetting(Mt3Output);
    wnOut = replace(wnOut, ",", "");
    if (Mt3Output == "objects") wnOut = wnOut + " - " + RecordCount(Mt3ObjectRows, "row", "rows");
    if (Mt3MasksOnly == 1) wnOut = "None - Save masks only";
    wnEdge = StackEndSetting(Mt3EdgeBlank);
    if (Mt3EdgeBlank == 1) wnEdge = wnEdge + " - a mitochondrion that reaches the first or last plane on a frame has NA for every readout in its per-object row except the flag. The selection's readouts are for the whole network inside its outline and are measured as usual";
    else wnEdge = wnEdge + " - a mitochondrion that reaches the first or last plane is measured as found";
    wnEdge = wnEdge + ". These mitochondria are counted on each frame they are found on, and their selections listed either way";
    if (Mt3MasksOnly == 1) wnEdge = "None - Save masks only";
    wnOver = OverTimeSetting(OverTimeTick);
    if (Mt3MasksOnly == 1) wnOver = "None - Save masks only";
    wnIv = d2s(FrameIntervalS, 4) + " s - " + IntervalSource;
    if (FrameOrderOnly == 1) wnIv = IntervalSource;
    wnV = split(NellieVersions, "|");
    wnVer = "not started";
    wnLib = "";
    wnCpu = "";
    if (wnV.length >= 6) {
        wnVer = wnV[0];
        wnLib = "Python " + wnV[1] + " - numpy " + wnV[2] + " - scipy " + wnV[3] + " - scikit-image " + wnV[4];
        wnCpu = wnV[5];
    }
    wnFade = "Fitted on " + d2s(NTFadedSeries, 0) + " of " + d2s(NTFadeTried, 0) + " series";
    for (wnf = 0; wnf < 5; wnf++) {
        if (NTFadeWhy[wnf] == 0) continue;
        wnFw = NellieTFadeWords(0 - wnf);
        wnFade = wnFade + " - " + wnFw + " on " + d2s(NTFadeWhy[wnf], 0);
    }
    wnDrift = DriftSetting(MTDriftReg, MTDriftPart, MTDriftNot, MTDriftOff, MTDriftNone);
    wnCols = "";
    if (Mt3MasksOnly == 0) {
        for (wc = 0; wc < MitoColNames.length; wc++) {
            if (wc > 0) wnCols = wnCols + " ";
            wnCols = wnCols + MitoColNames[wc];
        }
    }
    if (wnCols == "") wnCols = "None";
    wnSecs = PassMs / 1000;
    wnPerFrame = "none found";
    if (MT4FramesFound > 0) wnPerFrame = d2s(wnSecs / MT4FramesFound, 2) + " s";
    wnPerSel = "none measured";
    if (MasksSaved > 0) wnPerSel = d2s(wnSecs / MasksSaved, 1) + " s";
    wnMem = Memory4DText();
    //Frames whose mask left no skeleton, measured with their skeleton's readouts NA, their series by name (Mt4NoteNoSkeleton). No comma
    wnNoSk = d2s(Mt3NoSkelN, 0) + " in " + d2s(Mt4NoSkelSel, 0) + " series";
    if (Mt3NoSkelN > 0) wnNoSk = wnNoSk + " - their skeleton's readouts NA and left out of every summary - " + replace(Mt3NoSkelNames, "\n", " / ");
    wnKeys = newArray("Measured in mask",
                      "Masks",
                      "Mitochondrial channel",
                      "Measurements",
                      "Over time",
                      "Times and rates",
                      "Time between frames",
                      "Output",
                      "Objects on the stack's first or last plane",
                      "Stack-end flag over time",
                      "Masks saved",
                      "Nellie",
                      "Nellie's libraries",
                      "Nellie ran on",
                      "Nellie install",
                      "Nellie's steps (fixed)",
                      "Nellie's filter (fixed)",
                      "The filter's levels (fixed)",
                      "Nellie's objects (fixed)",
                      "The cut (fixed)",
                      "At the outline (fixed)",
                      "Detection over time",
                      "Motility",
                      "Measured with (fixed)",
                      "The skeleton's grid (fixed)",
                      "Erased pieces (fixed)",
                      "Depth brightness ratio (fixed)",
                      "In mask and Outside mask",
                      "Frames registered",
                      "Fade fitted on",
                      "Nellie_Fade_Fitted_3D",
                      "Nellie_Fade_Factor_Last_3D",
                      "Rows per selection",
                      "Columns written",
                      "Nellie_Frame_Count_3D",
                      "Memory",
                      "Memory for one frame's work (fixed)",
                      "Frames where Nellie switched to low memory",
                      "Voxels cleared outside the outline",
                      "Voxel size",
                      "Series opened",
                      "Series skipped",
                      "Series skipped - no mask",
                      "Series skipped - different frame interval",
                      "Selections skipped - merged from separate files",
                      "Selections skipped - too large for memory",
                      "Selections that used the background of their own box",
                      "Series masked",
                      "Frames found",
                      "Frames measured",
                      "Frames not measured",
                      "Mitochondria on the stack's first or last plane",
                      "Frames with a mitochondrion on the stack's first or last plane",
                      "Selections with a mitochondrion on the stack's first or last plane",
                      "Frames measured without a skeleton",
                      "Mask pieces given a skeleton again",
                      "Mask pieces left with no skeleton",
                      "Rows written",
                      "Seconds in Nellie",
                      "Time measuring",
                      "Time per frame",
                      "Time per selection",
                      "Cite",
                      "Run finished");
    wnVals = newArray(wnMask,
                      wnFixed,
                      "Channel " + d2s(MITO_CHANNEL, 0),
                      wnMeas,
                      wnOver,
                      ClockMode,
                      wnIv,
                      wnOut,
                      wnEdge,
                      "QC_Touches_Stack_End_3D is 1 on a frame whose mask reaches the first or last plane. Over time it is the number of frames where it is 1 (Nellie_QC_Touches_Stack_End_Frame_Count_3D), never a summary. The Time traces and the per-object rows have it frame by frame",
                      wnSaved,
                      "Nellie " + wnVer + " (commit d638a7c) through Appose - the pinned environment in Shared scripts/Nellie environment",
                      wnLib,
                      wnCpu + " - the CPU always",
                      NellieInstalled,
                      wnSteps,
                      "multiscale modified Frangi in 3D over the selection's whole column on each frame - each scale isotropic in microns - radii 0.25 to 1.0 um - alpha^2 and beta^2 0.5 - Frobenius cut automatic divided by 2 - image edges kept",
                      "Nellie's own rules on each frame taken only over the voxels inside the outline on every plane - gamma - the Frobenius norm's scale and its cut - the floor at the 1st percentile",
                      "26-connected labels - enclosed holes filled in 3D - a size gate of a 0.25 um radius sphere - a 3x3x3 majority smoothing - no intensity floor",
                      "Nellie's own rule on each frame - the lesser of triangle and Otsu on log10 of the filtered values above 0 at 256 bins - taken only over the voxels inside the outline on every plane",
                      "the outline is drawn through every plane. The filtered stack is set to zero outside it after the filter and the threshold and before Nellie labels it, and the mask is then clipped to it",
                      wnDetect,
                      wnMot,
                      "Mitochondrial morphology 3D's own functions on every frame (Skeletonize and Analyze Skeleton 2D/3D on z resampled to cubes in resolution), so every readout is defined as in Mitochondrial morphology 3D",
                      "Mitochondrial morphology 3D's at its default axial blur ratio " + d2s(AXIAL_RATIO, 2) + " - z resampled by (voxel depth / pixel width) / " + d2s(AXIAL_RATIO, 2),
                      "a 26-connected piece of the mask on the skeleton's grid that Skeletonize erases completely is skeletonized again on its own, combined with a copy of itself moved one voxel in x, y and z. If that fails, the copy is moved along x, y or z alone, and then the same moves are tried mirrored. Only the skeleton's voxels inside the piece are kept",
                      "on the channel blurred " + d2s(PRE_BLUR_SIGMA, 2) + " px in xy and the ratio times that in z - Mitochondrial morphology 3D's default - for that readout alone",
                      wnIn,
                      wnDrift,
                      wnFade,
                      "1 when an exponential fade fitted the mitochondrial channel's mean inside the outline, over every plane, minus each frame's z stack field background, within the same limits as in Timecourse. Nellie's threshold does not drop evenly with the signal, so a fading series' readouts can change from brightness alone - " + NELLIE4_FADE_WORDS,
                      "the fitted fade on the last frame divided by the first. NA unless fitted",
                      "one, with each readout's frames summarized over time",
                      wnCols,
                      "the frames measured. Nellie_Frame_Count_in_<Mask>_3D is the number of frames on which that part has voxels. A frame whose mask leaves no skeleton is NA in the skeleton's readouts, and their summaries leave it out",
                      wnMem,
                      d2s(Frame4DCopies, 0) + " copy of a frame's channels and " + d2s(Frame4DMasks, 0) + " 8-bit stacks of its planes, the most Mitochondrial morphology 3D (Nellie) has open at once. Nellie holds the frame in its own memory, on top of Fiji's",
                      d2s(NellieLowMemory, 0),
                      d2s(NellieOutsidePx, 0) + " voxels on " + RecordCount(NellieOutsideSel, "frame", "frames"),
                      Mt3VoxelText,
                      d2s(CellCount, 0),
                      d2s(SkipCount, 0),
                      d2s(NoMask, 0),
                      d2s(IntervalSkipped, 0),
                      d2s(MergedSkipped, 0),
                      d2s(Big4DN, 0),
                      d2s(Bg3DOldN, 0),
                      d2s(MasksSaved, 0),
                      d2s(MT4FramesFound, 0) + " - every frame of every series masked",
                      d2s(MTFramesMeasured, 0),
                      d2s(MTFrameFails, 0),
                      d2s(Mt3EdgeObj, 0) + " - counted on each frame they were found on",
                      d2s(Mt4EdgeFrames, 0),
                      d2s(Mt3EdgeSel, 0),
                      wnNoSk,
                      d2s(Mt3PiecesBackN, 0),
                      d2s(Mt3PiecesLostN, 0) + " - the skeleton's readouts are NA in the per-object row of each mitochondrion in one",
                      d2s(RowsWritten, 0),
                      d2s(NellieSeconds, 1),
                      d2s(wnSecs, 1) + " s",
                      wnPerFrame,
                      wnPerSel,
                      "Lefebvre AEYT et al. Nellie: automated organelle segmentation and tracking and hierarchical feature extraction in 2D/3D live-cell microscopy. Nat Methods 22:751 (2025)",
                      wnTime);
    /* WITH A MOTILITY READOUT TICKED, after Motility: Nellie's tracking's own
     * fixed limits (markers matched within 1 um/s times the interval, never under
     * 0.5 um, each voxel's velocity from markers within 0.5 um/s times the
     * interval, Mito morphology T (Nellie)'s words), the clock its speeds are per,
     * the registration column, and the series tracked and not
     */
    if (wnMotOn == 1) {
        wnTrack = d2s(maxOf(1.0 * FrameIntervalS, 0.5), 3);
        wnInterp = d2s(maxOf(0.5 * FrameIntervalS, 0.5), 3);
        wnMotClock = "seconds - per second";
        if (FrameOrderOnly == 1) {
            wnTrack = "1.000";
            wnInterp = "0.500";
            wnMotClock = "frame numbers - Nellie tracks as if frames were 1 s apart, so every value is per frame";
        }
        wnLost = d2s(N4MotFailed, 0);
        //The names one after another, " / " between them, no indent
        wnLostNames = replace(N4MotFailNames, "   ", "");
        wnLostNames = String.trim(wnLostNames);
        wnLostNames = replace(wnLostNames, "\n", " / ");
        if (N4MotFailed > 0) wnLost = wnLost + " - their motility readouts NA and every other readout measured - " + wnLostNames;
        wnK2 = newArray("Nellie's tracking (fixed)", "Motility clock", "Nellie_Frames_Registered_3D",
            "Series tracked", "Series Nellie could not track", "Seconds tracking");
        wnV2 = newArray("markers on the organelles inside the outline in 3D - matched frame to frame by Hu moments within " + wnTrack
                + " um (1 um/s times the interval and never under 0.5 um) - each voxel's velocity interpolated from the markers within "
                + wnInterp + " um (0.5 um/s times the interval and never under 0.5 um)",
            wnMotClock,
            "1 when the series was drift corrected. The motility readouts are unreliable on a row with 0, because a drifting stage adds its own motion to every voxel's speed",
            d2s(N4MotTracked, 0),
            wnLost,
            d2s(N4MotSeconds, 1));
        wnAt = -1;
        for (wk = 0; wk < wnKeys.length; wk++) {
            if (wnKeys[wk] == "Motility") wnAt = wk;
        }
        wnHeadK = Array.slice(wnKeys, 0, wnAt + 1);
        wnTailK = Array.slice(wnKeys, wnAt + 1);
        wnHeadV = Array.slice(wnVals, 0, wnAt + 1);
        wnTailV = Array.slice(wnVals, wnAt + 1);
        wnKeys = Array.concat(wnHeadK, wnK2);
        wnKeys = Array.concat(wnKeys, wnTailK);
        wnVals = Array.concat(wnHeadV, wnV2);
        wnVals = Array.concat(wnVals, wnTailV);
    }
    wnName = MeasureSettingsName();
    //One mask for every frame measures nothing: its settings go beside a
    //measuring run's, not over them, as its entry does (MeasureEntryName)
    if (FixedMask == 1) wnName = replace(wnName, " Settings.csv", "-Fixed Settings.csv");
    WriteSettingsCSV(wnName, wnKeys, wnVals);

    /* THE RECORD'S OWN ARRAYS (guidelines, The Measurement record), from the
     * values above: what the operator set, in the order the windows ask it -
     * the mask, then the sheet top to bottom: the Masks row, Output, the
     * channel, the readouts, the stack-end row, Timing and Over time, then
     * the button pressed - each in its window's words and decimals, "" for a
     * field this run did not show, which WriteMeasurementEntry leaves out.
     * The time between frames only when it is not the one the series record,
     * and not in frame numbers, which use none. Save masks only writes its
     * button in place of the rows below the channel; one mask for every frame
     * measures nothing whichever button was pressed, and its Masks line says
     * so. Then the series measured and each skip that is not 0, a skip
     * counted once under its reason (SkipCount holds the no-mask and frame
     * interval skips too, and none of the selections left out before the
     * pass, too large or unread). Last, the software Nellie ran in and what
     * to cite, as the Segmentation record's Cellpose section ends, none when
     * Nellie never started. The CSV keeps the rest, Nellie's settings among
     * it.
     */
    wnRecMask = MaskRecord();
    wnRecFixed = FixedMaskSetting(FixedMask, "");
    wnRecOut = "";
    wnRecEdge = "";
    wnRecClock = "";
    wnRecIv = "";
    wnRecOver = "";
    wnRecOnly = "";
    if (Mt3MasksOnly == 1) {
        wnRecMeas = "";
        if (FixedMask == 0) wnRecOnly = "Yes";
    } else {
        wnRecOut = OutputRecord(Mt3Output);
        wnRecEdge = StackEndSetting(Mt3EdgeBlank);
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
    wnRecBig = RecordIfAny(Big4DN);
    wnRecUnread = RecordIfAny(Unread4DN);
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
                         "Objects on the stack's first or last plane",
                         "Report times and rates in",
                         "Time between frames",
                         "Over time",
                         "Save masks only",
                         "Series measured",
                         "Series skipped - not measurable",
                         "Series skipped - no mask",
                         "Series skipped - different frame interval",
                         "Series skipped - merged from separate files",
                         "Series skipped - too large for memory",
                         "Series skipped - could not be read",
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
                         wnRecEdge,
                         wnRecClock,
                         wnRecIv,
                         wnRecOver,
                         wnRecOnly,
                         wnRecDoneText,
                         wnRecSkip,
                         wnRecNoMask,
                         wnRecRate,
                         wnRecMerged,
                         wnRecBig,
                         wnRecUnread,
                         wnRecFrames,
                         wnRecSoft,
                         wnRecCite);
    wnRepeat = Nellie4RepeatSettings();
    WriteMeasurementEntry("Mitochondrial morphology 3D T (Nellie)", wnRecKeys, wnRecVals, wnRepeat);
}

/* REPEAT ANALYSIS: what a later analysis repeats this run from, key=value
 * lines under Nellie3DT.: the channel, the readouts ticked by column (a
 * column's boxes after a colon unless its Total alone), the motility readouts
 * ticked (Total alone, "" for none, as an analysis made before them reads), the
 * mask, Save masks
 * only, the Masks row (D8: fixed for one mask for every frame, frame for a
 * mask for each frame, which an analysis made before the row lacks), the
 * output, the stack-end row, the summaries over time, the clock and
 * the interval. Nellie has no setting. Nellie4RepeatApply reads every key back,
 * and so does Nellie4AppliedDefaults for the sheet.
 */
function Nellie4RepeatSettings() {
    nrsOut = "Nellie3DT.Channel=" + d2s(MITO_CHANNEL, 0) + "\n";
    nrsMeas = "";
    for (nrsI = 0; nrsI < MeasCol.length; nrsI++) {
        nrsTicks = MeasOn[nrsI];
        if (nrsTicks == "0,0,0") continue;
        if (nrsMeas != "") nrsMeas = nrsMeas + ";";
        nrsMeas = nrsMeas + MeasCol[nrsI];
        if (nrsTicks != "1,0,0") nrsMeas = nrsMeas + ":" + nrsTicks;
    }
    nrsOut = nrsOut + "Nellie3DT.Measures=" + nrsMeas + "\n";
    //The motility readouts ticked, Total alone, by column
    nrsMot = "";
    for (nrsI = 0; nrsI < MotCol.length; nrsI++) {
        nrsA = ReadoutPart(MotOn[nrsI], 0);
        if (nrsA != 1) continue;
        if (nrsMot != "") nrsMot = nrsMot + ";";
        nrsMot = nrsMot + MotCol[nrsI];
    }
    nrsOut = nrsOut + "Nellie3DT.Motility=" + nrsMot + "\n";
    nrsMask = MaskRepeatValue();
    nrsOut = nrsOut + "Nellie3DT.Mask=" + nrsMask + "\n";
    if (Mt3MasksOnly == 1) nrsOut = nrsOut + "Nellie3DT.MasksOnly=1\n";
    //The Masks row (D8): fixed for one mask for every frame, frame for a mask for each frame
    nrsFixed = "frame";
    if (FixedMask == 1) nrsFixed = "fixed";
    nrsOut = nrsOut + "Nellie3DT.Masks=" + nrsFixed + "\n";
    nrsOut = nrsOut + "Nellie3DT.Output=" + Mt3Output + "\n";
    nrsOut = nrsOut + "Nellie3DT.StackEndBlank=" + d2s(Mt3EdgeBlank, 0) + "\n";
    nrsOut = nrsOut + "Nellie3DT.OverTime=" + OverTimeTick + "\n";
    nrsOut = nrsOut + "Nellie3DT.Clock=" + ClockMode + "\n";
    nrsOut = nrsOut + "Nellie3DT.IntervalS=" + d2s(FrameIntervalS, 9) + "\n";
    return nrsOut;
}

/* A repeat's settings, Nellie4RepeatSettings' keys in analysis 1's
 * Measurement settings.txt, into the globals the sheet sets. 1 when they were
 * applied, and the main body opens no window; 0 when no repeat runs or
 * analysis 1 kept none for this routine. A repeat has no one to ask, so a
 * channel these series do not carry, a key missing, a value that will not
 * read, a column this version does not write, a stored summary that does not
 * read, a clock this routine does not offer or a time between frames not above
 * 0 stops the run, named.
 */
function Nellie4RepeatApply() {
    nraSource = RepeatValue("source");
    if (nraSource == "") return 0;
    nraLines = RepeatSettingsLines("Measurement settings.txt");
    nraV = GetStoredParameter(nraLines, "Nellie3DT.Channel");
    if (nraV == "") return 0;
    MITO_CHANNEL = Nellie4RepeatNumber(nraLines, "Channel");
    nraWhy = Mt3RepeatChannelWhy(MITO_CHANNEL);
    if (nraWhy != "") exit(nraWhy);
    /* THE MASKS ROW (D8): one mask for every frame repeats as it ran, a Save
     * masks only run of the means that looks for no mask. An analysis made
     * before the row is a mask for each frame
     */
    FixedMask = 0;
    nraFixed = GetStoredParameter(nraLines, "Nellie3DT.Masks");
    if (nraFixed == "fixed") FixedMask = 1;
    else {
        if (nraFixed != "") {
            if (nraFixed != "frame") exit("Repeat analysis: the first analysis's Nellie3DT.Masks is \"" + nraFixed + "\",\n"
                + "which this program does not offer.");
        }
    }
    nraMask = GetStoredParameter(nraLines, "Nellie3DT.Mask");
    if (FixedMask == 1) nraMask = "";
    MaskRepeatApply(nraMask);
    nraOnly = GetStoredParameter(nraLines, "Nellie3DT.MasksOnly");
    if (FixedMask == 1) nraOnly = "1";
    if (nraOnly == "1") {
        Mt3MasksOnly = 1;
        MeasureMask = "";
        MeasureMaskFrom = "";
    }
    //The motility readouts: none in an analysis made before them, which keeps no Nellie3DT.Motility
    nraM = GetStoredParameter(nraLines, "Nellie3DT.Motility");
    nraV = GetStoredParameter(nraLines, "Nellie3DT.Measures");
    if (Mt3MasksOnly == 0) {
        if (nraM == "") nraV = Nellie4RepeatText(nraLines, "Measures");
    }
    nraAny = Nellie3RepeatReadMeasures(nraV, 0);
    nraAny = nraAny + Nellie4ReadMotility(nraM, 0);
    if (nraAny == 0) {
        if (Mt3MasksOnly == 0) exit("Repeat analysis: the first analysis's Nellie3DT.Measures and Nellie3DT.Motility tick no readout\n"
            + "this version of Mitochondrial morphology 3D T (Nellie) measures.");
    }
    nraOut = GetStoredParameter(nraLines, "Nellie3DT.Output");
    Mt3Output = Nellie4RepeatReadOutput(nraOut, 0);
    if (Mt3MasksOnly == 1) Mt3Output = "population";
    nraEdge = GetStoredParameter(nraLines, "Nellie3DT.StackEndBlank");
    Mt3EdgeBlank = 0;
    if (nraEdge == "1") Mt3EdgeBlank = 1;
    if (Mt3MasksOnly == 1) Mt3EdgeBlank = 0;
    nraOver = Nellie4RepeatText(nraLines, "OverTime");
    OverTimeTick = OverTimeRead(nraOver);
    if (OverTimeTick == "") exit("Repeat analysis: the first analysis's Nellie3DT.OverTime is \"" + nraOver + "\",\n"
        + "which this program cannot read as summaries over time.");
    nraClock = Nellie4RepeatText(nraLines, "Clock");
    ClockMode = "";
    if (nraClock == CLOCK_SECONDS) ClockMode = CLOCK_SECONDS;
    if (nraClock == CLOCK_FRAMES) ClockMode = CLOCK_FRAMES;
    if (ClockMode == "") exit("Repeat analysis: the first analysis's Nellie3DT.Clock is \"" + nraClock + "\",\n"
        + "which this program does not offer.");
    FrameIntervalS = Nellie4RepeatNumber(nraLines, "IntervalS");
    if (FrameIntervalS <= 0) exit("Repeat analysis: the first analysis's Nellie3DT.IntervalS is " + d2s(FrameIntervalS, 4) + ",\n"
        + "and the time between frames must be above 0.");
    return 1;
}

/* Nellie3DT.Motility read back into MotOn: each entry a motility column, its
 * Total box alone (the motility is the outline's whole). A column this version
 * does not write stops the run, named; lenient (nrmLenient 1), it is left out.
 * "" ticks none. Returns how many it ticked.
 */
function Nellie4ReadMotility(nrmText, nrmLenient) {
    for (nrm = 0; nrm < MotOn.length; nrm++) MotOn[nrm] = "0,0,0";
    nrmAny = 0;
    nrmNames = split(nrmText, ";");
    for (nrm = 0; nrm < nrmNames.length; nrm++) {
        nrmName = nrmNames[nrm];
        if (nrmName == "") continue;
        nrmAt = -1;
        for (nrmJ = 0; nrmJ < MotCol.length; nrmJ++) {
            if (MotCol[nrmJ] == nrmName) nrmAt = nrmJ;
        }
        if (nrmAt < 0) {
            if (nrmLenient == 1) continue;
            exit("Repeat analysis: the first analysis saved the column " + NELLIE_PREFIX + nrmName + ",\n"
                + "which this version of Mitochondrial morphology 3D T (Nellie) does not.");
        }
        MotOn[nrmAt] = "1,0,0";
        nrmAny++;
    }
    return nrmAny;
}

//One value of a repeat's settings, by its key under Nellie3DT.; a key missing stops the run
function Nellie4RepeatText(nrtLines, nrtKey) {
    nrtV = GetStoredParameter(nrtLines, "Nellie3DT." + nrtKey);
    if (nrtV == "") exit("Repeat analysis: the first analysis's Measurement settings.txt has no\n"
        + "Nellie3DT." + nrtKey + ", so Mitochondrial morphology 3D T (Nellie) cannot repeat it.");
    return nrtV;
}

//The same, as a number; a value that is not one stops the run
function Nellie4RepeatNumber(nrnLines, nrnKey) {
    nrnText = Nellie4RepeatText(nrnLines, nrnKey);
    nrnV = parseFloat(nrnText);
    if (isNaN(nrnV)) exit("Repeat analysis: the first analysis's Nellie3DT." + nrnKey + " is\n"
        + "\"" + nrnText + "\", which is not a number.");
    return nrnV;
}

/* Nellie3DT.Output read back: Population for none written and for
 * "population", Per object for "objects", Time traces for "traces". Anything
 * else stops the run, naming it; lenient (nroLenient 1, for the sheet Apply
 * settings opens), it reads as Population instead.
 */
function Nellie4RepeatReadOutput(nroText, nroLenient) {
    if (nroText == "") return "population";
    if (nroText == "population") return "population";
    if (nroText == "objects") return "objects";
    if (nroText == "traces") return "traces";
    if (nroLenient == 1) return "population";
    close("*");
    exit("Repeat analysis stopped in Mitochondrial morphology 3D T (Nellie).\n \n"
        + "The analysis being repeated wrote its output as \"" + nroText + "\",\n"
        + "which this program cannot write.");
}

/* APPLY SETTINGS ONLY: analysis 1's answers, Nellie4RepeatSettings' keys in
 * the Applied measurement settings.txt, as the values the sheet opens on, free
 * to change, each left as it was when it does not read. NEVER A STOP. 1 when
 * the file holds this routine's keys.
 */
function Nellie4AppliedDefaults() {
    nadLines = AppliedSettingsLines();
    nadV = GetStoredParameter(nadLines, "Nellie3DT.Channel");
    if (nadV == "") return 0;
    MitoAppliedLines = nadLines;
    MitoAppliedText = AppliedNote(nadLines);
    nadCh = parseFloat(nadV);
    if (!isNaN(nadCh)) {
        if (nadCh == round(nadCh)) {
            nadWhy = Mt3RepeatChannelWhy(nadCh);
            if (nadWhy == "") MitoAppliedChannel = nadCh;
        }
    }
    //The readouts and the motility as analysis 1 ticked them, an analysis made before the motility none of it
    nadV = GetStoredParameter(nadLines, "Nellie3DT.Measures");
    nadM = GetStoredParameter(nadLines, "Nellie3DT.Motility");
    nadBoth = nadV + nadM;
    if (nadBoth != "") {
        nadAny = Nellie3RepeatReadMeasures(nadV, 1);
        nadAny = nadAny + Nellie4ReadMotility(nadM, 1);
        if (nadAny == 0) {
            BuildNellie3Measures();
            Nellie4MotilityMeasures();
        }
    }
    nadOut = GetStoredParameter(nadLines, "Nellie3DT.Output");
    Mt3Output = Nellie4RepeatReadOutput(nadOut, 1);
    nadEdge = GetStoredParameter(nadLines, "Nellie3DT.StackEndBlank");
    if (nadEdge == "1") Mt3EdgeBlank = 1;
    nadV = GetStoredParameter(nadLines, "Nellie3DT.OverTime");
    nadOver = OverTimeRead(nadV);
    if (nadOver != "") OverTimeTick = nadOver;
    nadV = GetStoredParameter(nadLines, "Nellie3DT.Clock");
    nadModes = newArray(CLOCK_SECONDS, CLOCK_FRAMES);
    nadClock = TimecourseAppliedChoice(nadV, nadModes, "");
    if (nadClock != "") ClockMode = nadClock;
    nadIvText = GetStoredParameter(nadLines, "Nellie3DT.IntervalS");
    nadIv = parseFloat(nadIvText);
    //Used only where these series record none
    if (MetaFrameIntervalS <= 0 && nadIv > 0) FrameIntervalS = nadIv;
    //The Masks row opens on the analysis' (D8)
    nadV = GetStoredParameter(nadLines, "Nellie3DT.Masks");
    if (nadV == "fixed") AppliedFixed = 1;
    if (nadV == "frame") AppliedFixed = 0;
    return 1;
}


// ============================================================================
//  Mitochondrial morphology 3D T's frame bookkeeping, hand-copied byte for
//  byte (verify.sh's shared_names)
// ============================================================================

/* Frame alFrame's objects, Mito morphology 3D's cut (Mt3Objects_r0, a 16-bit
 * stack of the frame's planes, labelled 1..N), added plane by plane into that
 * frame of "Mt4 Labels", whose planes there are 0: imageCalculator without
 * "stack" works on each image's current plane, exact on 16-bit whole numbers,
 * so each frame's numbers are kept as they are and label N is that frame's
 * Object_Number N (Mt3WriteObjects). A frame with nothing found stays 0.
 */
function Mt4AddLabels(alFrame) {
    if (!isOpen("Mt3Objects_r0")) return;
    selectImage("Mt3Objects_r0");
    alSrc = getImageID();
    alZ = nSlices;
    selectImage("Mt4 Labels");
    alDst = getImageID();
    for (alz = 1; alz <= alZ; alz++) {
        selectImage(alSrc);
        setSlice(alz);
        selectImage(alDst);
        Stack.setPosition(1, alz, alFrame);
        imageCalculator("Add", alDst, alSrc);
    }
    selectImage(alSrc);
    setSlice(1);
}

/* Frame kT's values, as Mito morphology 3D's row would hold them: every
 * readout of the catalogue in each part measured (the whole selection, and
 * with a mask In and Outside), Mt3MeasureValues' own text ("NA" where a
 * readout is undefined), into MTTrace, a block of frames per part and readout
 * (MitoTTraceAt). MTPartFrames counts the frames measured, and each region the
 * frames it held voxels on.
 */
function Mt4Keep(kT) {
    kParts = 1;
    if (MeasureMask != "") kParts = 3;
    for (kp = 0; kp < kParts; kp++) {
        kVals = Mt3MeasureValues(kp);
        if (kVals.length != MeasCol.length)
            exit("Mitochondrial morphology 3D T: " + d2s(kVals.length, 0) + " measurements for "
               + d2s(MeasCol.length, 0) + " columns. This is a bug in FluoroMAP, not in your settings.");
        for (km = 0; km < MeasCol.length; km++) {
            kAt = MitoTTraceAt(kp, km);
            MTTrace[kAt + kT - 1] = kVals[km];
        }
        kHas = 1;
        if (kp > 0) kHas = 1 - P3Empty[kp];
        MTPartFrames[kp] = MTPartFrames[kp] + kHas;
    }
}

/* Frame omT's per-object rows, which Mt3WriteObjects wrote to a file of the
 * frame's own (MitoTFrameRows) as Mito morphology 3D writes them, "Label,
 * Object_Number,...", moved into the run's per-object file with the frame and
 * its time put in after the Label: "Label,Frame,Time_s,Object_Number,...". The
 * time is the frame's on the run's clock (ClockAt: seconds from 0, or the
 * frame counted from 0 in frame numbers, as the traces file's). The Label went
 * through CsvText, so its first comma ends it, or its closing quote. One write a frame.
 */
function Mt4ObjectsMove(omT) {
    if (Mt4ObjectPath == "") return;
    if (!File.exists(MitoTFrameRows)) return;
    omText = File.openAsString(MitoTFrameRows);
    omGone = File.delete(MitoTFrameRows);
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
        if (omAt < 0) exit("Mitochondrial morphology 3D T: a per-object row has no Label, on " + CleanName + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
        omOut = substring(omLine, 0, omAt) + "," + omFrame + substring(omLine, omAt);
        if (omBlock != "") omBlock = omBlock + "\n";
        omBlock = omBlock + omOut;
    }
    if (omBlock != "") ExtraFileRow(Mt4ObjectPath, omBlock);
}

/* The per-object file's header: Mito morphology 3D's (Mt3ObjectHeader: Label,
 * Object_Number, Part with a mask, then each readout an object has its own
 * value of, QC_Touches_Stack_End_3D last) with the frame and its clock after
 * the Label: Label, Frame, Time_s or Time_frames (OverTimeClockHead)
 */
function Mt4ObjectHeader() {
    ohHead = Mt3ObjectHeader();
    if (!startsWith(ohHead, "Label,")) exit("Mitochondrial morphology 3D T: the per-object header does not start with Label.\n \nThis is a bug in FluoroMAP, not in your settings.");
    ohClock = OverTimeClockHead(FrameOrderOnly);
    ohOut = "Label,Frame," + ohClock + substring(ohHead, 5);
    return ohOut;
}

/* A series with mitochondria on the stack's first or last plane on some
 * frame: neObj such objects, counted on each frame they were found on, over
 * neFrames of its neOf frames, added to the run's (Mt3EdgeObj, Mt4EdgeFrames),
 * the series counted (Mt3EdgeSel) and the first twelve named with their frames
 */
function Mt4NoteEdge(neObj, neFrames, neOf) {
    neLine = CleanName + " - on " + d2s(neFrames, 0) + " of " + d2s(neOf, 0) + " frames";
    if (Mt3EdgeSel < 12) {
        if (Mt3EdgeNames == "") Mt3EdgeNames = neLine;
        else Mt3EdgeNames = Mt3EdgeNames + "\n" + neLine;
    }
    if (Mt3EdgeSel == 12) Mt3EdgeNames = Mt3EdgeNames + "\n...and more";
    Mt3EdgeSel++;
    Mt3EdgeObj = Mt3EdgeObj + neObj;
    Mt4EdgeFrames = Mt4EdgeFrames + neFrames;
}

/* A series with frames whose mask leaves no skeleton (Mt3NoSkeleton), each
 * measured with its skeleton's readouts NA, which their summaries leave out:
 * nsFrames frames, nsList their numbers, added to the run's (Mt3NoSkelN), the
 * series counted (Mt4NoSkelSel) and the first twelve named with their frames
 */
function Mt4NoteNoSkeleton(nsList, nsFrames) {
    nsLine = CleanName + " - frames " + nsList;
    if (nsFrames == 1) nsLine = CleanName + " - frame " + nsList;
    if (Mt4NoSkelSel < 12) {
        if (Mt3NoSkelNames == "") Mt3NoSkelNames = nsLine;
        else Mt3NoSkelNames = Mt3NoSkelNames + "\n" + nsLine;
    }
    if (Mt4NoSkelSel == 12) Mt3NoSkelNames = Mt3NoSkelNames + "\n...and more";
    Mt4NoSkelSel++;
    Mt3NoSkelN = Mt3NoSkelN + nsFrames;
}

/* A series skipped, named with why in the end-of-run window, and counted:
 * Mito morphology 3D's Mt3SkipCell, under the name the 4D reader's
 * Series4DUsable and Timecourse's OpenRunMask call
 */
function SkipCell(reason) {
    Mt3SkipCell(reason);
}


// ============================================================================
//  Mitochondrial morphology 3D (Nellie)'s functions, and through it Mito
//  morphology 3D's, hand-copied byte for byte (verify.sh's hand_copies and
//  shared_names): change one there, change it here
// ============================================================================

/* The selection on screen while the channel is chosen: each channel stretched
 * on its own inside the outline, on the middle plane, the channels separable
 * (display mode color), so which one holds the mitochondria is answered by
 * looking, each in grey, as Puncta count's. Display range
 * and LUT only.
 */
function Mt3ShowReference() {
    selectImage("Original Image");
    SelectionROI();
    getDimensions(srW, srH, srC, srZ, srT);
    srMid = floor((srZ + 1) / 2);
    if (srMid < 1) srMid = 1;
    for (sr = 1; sr <= srC; sr++) {
        Stack.setPosition(sr, srMid, 1);
        resetMinAndMax();
        autoBrightnessContrast();
        PreviewGrey();
    }
    Stack.setPosition(1, srMid, 1);
    if (srC > 1) Stack.setDisplayMode("color");
    run("Select None");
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

function Mt3PlaceReference() {
    if (!isOpen("Original Image")) return;
    selectImage("Original Image");
    prW = screenWidth * 0.60;
    prH = screenHeight * 0.86;
    setLocation(screenWidth - prW - 20, 20, prW, prH);
}

/* THE MITOCHONDRIA ON THE STACK'S FIRST OR LAST PLANE (the
 * block's StackEndRow): Mt3EdgeN how many of the cut's objects of row
 * seRow (Mt3Objects_r<n>, labels 1..Mt3NObjects) hold a voxel on plane 1 or
 * the last plane, which the stack may have cut off, read off those planes'
 * value-indexed histograms (rulebook: getHistogram is value-indexed at 65536
 * bins). Counted and named (Mt3NoteEdge); each one's per-object row flags it
 * (Mt3WriteObjects) and the results flag the selection (Mt3Touch). Mito
 * morphology 3D (Nellie) carries the same text.
 */
function Mt3StackEnds(seRow) {
    Mt3EdgeN = 0;
    if (Mt3NObjects < 1) return;
    seTitle = "Mt3Objects_r" + seRow;
    if (!isOpen(seTitle)) return;
    selectImage(seTitle);
    run("Select None");
    seZ = nSlices;
    seOn = newArray(Mt3NObjects + 1);
    sePlanes = newArray(1, seZ);
    for (sep = 0; sep < 2; sep++) {
        setSlice(sePlanes[sep]);
        getHistogram(seV, seC, 65536);
        for (seK = 1; seK <= Mt3NObjects; seK++) {
            if (seC[seK] > 0) seOn[seK] = 1;
        }
    }
    for (seK = 1; seK <= Mt3NObjects; seK++) Mt3EdgeN = Mt3EdgeN + seOn[seK];
    setSlice(1);
}

/* The outline (plane 1 of Mt3Cell_r<n>) as the selection on the named image,
 * and none left on Mt3Cell_r<n>: a copy of an image holding an area
 * selection comes out the size of its bounds, so a selection left there would
 * crop every later copy of the outline stack to the outline's bounds on a box
 * wider than its outline (the pages' and the review picture's region,
 * Mt3RowDisplay, and Smart settings' empty mask, Mt3EmptyLike)
 */
function Mt3OutlineOn(ooRow, ooTitle) {
    selectImage("Mt3Cell_r" + ooRow);
    setSlice(1);
    setThreshold(255, 255);
    run("Create Selection");
    resetThreshold();
    selectImage(ooTitle);
    run("Restore Selection");
    selectImage("Mt3Cell_r" + ooRow);
    run("Select None");
    selectImage(ooTitle);
}

//A percentile of the current 32-bit image inside its selection: 20000 bins
//over the selection's own range, the bin's centre
function Mt3PercentileFloat(pfQ) {
    getRawStatistics(pfN, pfMean, pfMin, pfMax);
    if (pfN == 0) return NaN;
    if (pfMax <= pfMin) return pfMin;
    getHistogram(pfV, pfC, 20000, pfMin, pfMax);
    pfCum = 0;
    for (pfb = 0; pfb < 20000; pfb++) {
        pfCum = pfCum + pfC[pfb];
        if (pfCum >= pfQ * pfN) return pfMin + (pfb + 0.5) * (pfMax - pfMin) / 20000;
    }
    return pfMax;
}

/* A percentile of a 32-bit stack inside row r's outline, planes first..last:
 * a 20000-bin histogram of each plane over the range of the voxels it counts,
 * inside the outline on those planes, summed, the bin's centre. Never the
 * box's range (the selection-only rule): a bright neighbour outside the
 * outline would widen every bin and move the yardstick's floor.
 * Only the bins up to the one the percentile falls in need
 * summing: each plane's total is its histogram's mean x 20000 (Array.
 * getStatistics, rounded: an exact count), and the first 500 bins of every
 * plane are summed from the bottom until the count is reached; past them,
 * every bin is summed as before. The same counts and the same comparison, so
 * the same bin; the yardstick's floor, the 1st percentile, falls in the first
 * few hundred, and summing all 20000 a plane cost 0.2 s a selection.
 */
function Mt3StackPercentile(spTitle, spRow, spQ, spFirst, spLast) {
    Mt3OutlineOn(spRow, spTitle);
    spLo = NaN;
    spHi = NaN;
    for (spz = spFirst; spz <= spLast; spz++) {
        setSlice(spz);
        getRawStatistics(spN, spMean, spMin, spMax);
        if (isNaN(spLo)) {
            spLo = spMin;
            spHi = spMax;
        }
        if (spMin < spLo) spLo = spMin;
        if (spMax > spHi) spHi = spMax;
    }
    run("Select None");
    if (isNaN(spLo)) return NaN;
    if (spHi <= spLo) return spLo;
    spHead = 500;
    spCounts = newArray(spHead);
    spTotal = 0;
    //Written by Array.getStatistics, which IJM lint does not know
    spHMin = 0;
    spHMax = 0;
    spHMean = 0;
    Mt3OutlineOn(spRow, spTitle);
    for (spz = spFirst; spz <= spLast; spz++) {
        setSlice(spz);
        getHistogram(spHv, spHc, 20000, spLo, spHi);
        Array.getStatistics(spHc, spHMin, spHMax, spHMean);
        spTotal = spTotal + round(spHMean * 20000);
        for (spb = 0; spb < spHead; spb++) spCounts[spb] = spCounts[spb] + spHc[spb];
    }
    spCum = 0;
    for (spb = 0; spb < spHead; spb++) {
        spCum = spCum + spCounts[spb];
        if (spCum >= spQ * spTotal) {
            run("Select None");
            return spLo + (spb + 0.5) * (spHi - spLo) / 20000;
        }
    }
    //Past the first 500 bins: every bin, every plane
    spCounts = newArray(20000);
    spTotal = 0;
    for (spz = spFirst; spz <= spLast; spz++) {
        setSlice(spz);
        getHistogram(spHv, spHc, 20000, spLo, spHi);
        for (spb = 0; spb < 20000; spb++) spCounts[spb] = spCounts[spb] + spHc[spb];
    }
    run("Select None");
    for (spb = 0; spb < 20000; spb++) spTotal = spTotal + spCounts[spb];
    spCum = 0;
    for (spb = 0; spb < 20000; spb++) {
        spCum = spCum + spCounts[spb];
        if (spCum >= spQ * spTotal) return spLo + (spb + 0.5) * (spHi - spLo) / 20000;
    }
    return spHi;
}

//A percentile of a 32-bit stack inside a 0/255 mask stack, planes first..last:
//mpBins bins over the range of the voxels inside the mask on those planes,
//never the box's, the bin's centre (20000, as Mt3StackPercentile, for the
//yardstick; 2000 for the depth readout)
function Mt3MaskedPercentile(mpTitle, mpMask, mpQ, mpFirst, mpLast, mpBins) {
    mpLo = NaN;
    mpHi = NaN;
    for (mpz = mpFirst; mpz <= mpLast; mpz++) {
        selectImage(mpMask);
        setSlice(mpz);
        getHistogram(mpHv, mpHc, 256);
        if (mpHc[255] == 0) continue;
        setThreshold(255, 255);
        run("Create Selection");
        resetThreshold();
        selectImage(mpTitle);
        setSlice(mpz);
        run("Restore Selection");
        getRawStatistics(mpN, mpMean, mpMin, mpMax);
        run("Select None");
        selectImage(mpMask);
        run("Select None");
        if (isNaN(mpLo)) {
            mpLo = mpMin;
            mpHi = mpMax;
        }
        if (mpMin < mpLo) mpLo = mpMin;
        if (mpMax > mpHi) mpHi = mpMax;
    }
    if (isNaN(mpLo)) return NaN;
    if (mpHi <= mpLo) return mpLo;
    mpCounts = newArray(mpBins);
    mpTotal = 0;
    for (mpz = mpFirst; mpz <= mpLast; mpz++) {
        selectImage(mpMask);
        setSlice(mpz);
        getHistogram(mpHv, mpHc, 256);
        if (mpHc[255] == 0) continue;
        setThreshold(255, 255);
        run("Create Selection");
        resetThreshold();
        selectImage(mpTitle);
        setSlice(mpz);
        run("Restore Selection");
        getHistogram(mpHv, mpHc, mpBins, mpLo, mpHi);
        for (mpb = 0; mpb < mpBins; mpb++) mpCounts[mpb] = mpCounts[mpb] + mpHc[mpb];
        run("Select None");
        selectImage(mpMask);
        run("Select None");
    }
    for (mpb = 0; mpb < mpBins; mpb++) mpTotal = mpTotal + mpCounts[mpb];
    if (mpTotal == 0) return NaN;
    mpCum = 0;
    for (mpb = 0; mpb < mpBins; mpb++) {
        mpCum = mpCum + mpCounts[mpb];
        if (mpCum >= mpQ * mpTotal) return mpLo + (mpb + 0.5) * (mpHi - mpLo) / mpBins;
    }
    return mpHi;
}

function Mt3Count255(ctTitle) {
    selectImage(ctTitle);
    ctN = 0;
    for (ctz = 1; ctz <= nSlices; ctz++) {
        setSlice(ctz);
        getHistogram(ctHv, ctHc, 256);
        ctN = ctN + ctHc[255];
    }
    return ctN;
}

/* Step 1, the pre-threshold blur, and the yardstick, for row r at a blur:
 * Mt3Norm_r<n>, 32-bit, kept until the blur changes.
 */
function Mt3NormFor(nfRow, nfBlur) {
    nfKey = d2s(nfBlur, 6) + "|" + d2s(AXIAL_RATIO, 6);
    nfTitle = "Mt3Norm_r" + nfRow;
    if (Mt3NormKey[nfRow] == nfKey) {
        if (isOpen(nfTitle)) return;
    }
    close(nfTitle);
    close("Mt3Work_r" + nfRow);
    close("Mt3ZKeep_r" + nfRow);
    close("Mt3XyKeep_r" + nfRow);
    close("Mt3SgnKeep_r" + nfRow);
    Mt3WorkKey[nfRow] = "";
    Mt3RidgeKey[nfRow] = "";
    Mt3SignKey[nfRow] = "";
    selectImage("Mt3Raw_r" + nfRow);
    run("Select None");
    getVoxelSize(nfPw, nfPh, nfPd, nfU);
    nfZ = nSlices;
    run("Duplicate...", "title=" + nfTitle + " duplicate");
    run("32-bit");
    nfBlurZ = 0;
    if (nfBlur > 0) {
        nfBlurZ = AXIAL_RATIO * nfBlur * nfPw / nfPd;
        run("Gaussian Blur 3D...", "x=" + d2s(nfBlur, 4) + " y=" + d2s(nfBlur, 4) + " z=" + d2s(nfBlurZ, 4));
    }
    //The yardstick: its top on the projection, its bottom on every voxel
    selectImage(nfTitle);
    run("Z Project...", "projection=[Max Intensity]");
    rename("Mt3NormMax");
    Mt3OutlineOn(nfRow, "Mt3NormMax");
    Mt3Top[nfRow] = Mt3PercentileFloat(0.997);
    run("Select None");
    close("Mt3NormMax");
    Mt3Bottom[nfRow] = Mt3BottomFor(nfRow, nfTitle, nfBlur, nfBlurZ, nfZ);
    Mt3BlurZ[nfRow] = nfBlurZ;
    Mt3NormKey[nfRow] = nfKey;
}

/* The yardstick's bottom for row r: the 1st percentile of step 1 (bfNorm)
 * inside the outline, without the voxels zeros reach (BOTTOM_NO_ZEROS): the
 * raw zeros as weights of 1, blurred as step 1 was, and every voxel whose
 * weight is over 0.02 left out. No raw zero inside the outline: the plain
 * percentile, as before. Only the zeros inside the outline are weighed
 * (the selection-only rule): the zero map is ANDed with the
 * outline before its blur, so a zero in the box's corner leaves out nothing
 * inside the cell.
 */
function Mt3BottomFor(bfRow, bfNorm, bfBlur, bfBlurZ, bfZ) {
    bfZero = false;
    if (BOTTOM_NO_ZEROS == 1) {
        bfRaw = "Mt3Raw_r" + bfRow;
        Mt3OutlineOn(bfRow, bfRaw);
        for (bfz = 1; bfz <= bfZ; bfz++) {
            setSlice(bfz);
            getRawStatistics(bfN, bfMean, bfMin, bfMax);
            if (bfMin == 0) bfZero = true;
        }
        run("Select None");
    }
    if (!bfZero) return Mt3StackPercentile(bfNorm, bfRow, 0.01, 1, bfZ);
    selectImage("Mt3Raw_r" + bfRow);
    run("Duplicate...", "title=Mt3BottomKeep duplicate");
    run("32-bit");
    setThreshold(-0.5, 0.5);
    run("Convert to Mask", "method=Default background=Dark black");
    imageCalculator("AND stack", "Mt3BottomKeep", "Mt3Cell_r" + bfRow);
    selectImage("Mt3BottomKeep");
    run("32-bit");
    run("Divide...", "value=255 stack");
    if (bfBlur > 0) run("Gaussian Blur 3D...", "x=" + d2s(bfBlur, 4) + " y=" + d2s(bfBlur, 4) + " z=" + d2s(bfBlurZ, 4));
    setThreshold(-1e30, 0.02);
    run("Convert to Mask", "method=Default background=Dark black");
    imageCalculator("AND stack", "Mt3BottomKeep", "Mt3Cell_r" + bfRow);
    bfOut = Mt3MaskedPercentile(bfNorm, "Mt3BottomKeep", 0.01, 1, bfZ, 20000);
    close("Mt3BottomKeep");
    return bfOut;
}

/* What is measured on Mt3Gated_r<n>, which Mt3Mask has just left:
 *   QC: the planes the mask occupies; the brightest decile of mito voxels in
 *       the upper half of them over the lower half
 *   6   the mask resampled in z to the skeleton's grid, cubes in resolution
 *       (linear, cut at half: Mt3ZResample), and with a mask its regions
 *       the same way (Mt3RegionsIso)
 *   7-8 Skeletonize, each piece it erased whole skeletonized again alone
 *       (Mt3SkelRescue), Analyze Skeleton: length from its branches,
 *       junctions as 26-connected clusters of junction voxels. A mask that
 *       leaves no skeleton even so is measured: Mt3NoSkeleton 1, and the
 *       skeleton's readouts NA (Mt3MeasureValues)
 *   9   ends: skeleton voxels with exactly one 26-neighbour
 *   10  width: twice the in-plane distance to the mask edge, averaged over
 *       skeleton voxels
 * With a mask (Mt3CellMask), each readout inside and outside it as well, on
 * the same mask and skeleton (Mt3RegionsStart; the parts Mt3MeasureValues
 * reads).
 */
function Mt3Measure(meRow) {
    meGated = "Mt3Gated_r" + meRow;
    Mt3LenUm = 0;
    Mt3Branches = 0;
    Mt3Junctions = 0;
    Mt3EndsN = 0;
    Mt3EndsTagged = 0;
    Mt3Skeletons = 0;
    Mt3WidthUm = NaN;
    Mt3NoSkeleton = 0;
    Mt3PiecesBack = 0;
    Mt3PiecesLost = 0;
    selectImage(meGated);
    getVoxelSize(mePw, mePh, mePd, meU);
    meZ = nSlices;
    //The regions first, then the whole selection's depth, which they would overwrite
    Mt3RegionsStart(meRow, mePw, mePh, mePd);
    Mt3DepthFor(meGated, meRow, mePd);
    if (Mt3MitoVox == 0) {
        Mt3RegionsEnd();
        return;
    }

    //---- step 6
    meZf = mePd / mePw / AXIAL_RATIO;
    Mt3ZResample(meGated, meZf, "Mt3Iso");
    meIsoPlanes = nSlices;
    if (Mt3RegionsOn == 1) Mt3RegionsIso(meZf, meIsoPlanes);
    //---- steps 7-9
    selectImage("Mt3Iso");
    run("Duplicate...", "title=Mt3Skel duplicate");
    run("Skeletonize (2D/3D)");
    //The pieces Skeletonize erased whole, skeletonized again alone (Mt3SkelRescue)
    Mt3SkelRescue("Mt3Iso", "Mt3Skel");
    //A mask that leaves no skeleton even so is measured, its skeleton's readouts NA (Mt3MeasureValues)
    if (Mt3Count255("Mt3Skel") == 0) Mt3NoSkeleton = 1;
    Mt3Skel("Mt3Skel", "Mt3Tagged");
    close("Mt3Tagged");
    Mt3EndsN = Mt3Ends3D("Mt3Skel");
    /* ---- step 10, the width readout, in the plane. Distance Map writes a
     * 32-bit map only with that output chosen, and an 8-bit map rounds every
     * distance, so the option is set for this step and put back after. (The
     * 3D distance to the surface is not computed.)
     */
    run("Options...", "iterations=1 count=1 black edm=32-bit");
    meLatSum = 0;
    meLatN = 0;
    //The same distances at the skeleton's voxels in each region
    meRgSum = newArray(0, 0, 0);
    meRgN = newArray(0, 0, 0);
    for (mel = 1; mel <= meIsoPlanes; mel++) {
        selectImage("Mt3Skel");
        setSlice(mel);
        getHistogram(meHv, meHc, 256);
        if (meHc[255] == 0) continue;
        selectImage("Mt3Skel");
        run("Duplicate...", "title=Mt3SkP");
        setThreshold(255, 255);
        run("Create Selection");
        resetThreshold();
        selectImage("Mt3Iso");
        setSlice(mel);
        run("Duplicate...", "title=Mt3IsoP");
        run("Distance Map");
        meEdmT = getTitle();
        run("Restore Selection");
        meLatSum = meLatSum + getValue("Mean") * meHc[255];
        meLatN = meLatN + meHc[255];
        run("Select None");
        if (Mt3RegionsOn == 1) {
            for (mek = 1; mek <= 2; mek++) {
                selectImage("Mt3RgIso" + d2s(mek, 0));
                setSlice(mel);
                run("Select None");
                run("Duplicate...", "title=Mt3RgP");
                imageCalculator("AND", "Mt3RgP", "Mt3SkP");
                getHistogram(meRv, meRc, 256);
                if (meRc[255] > 0) {
                    setThreshold(255, 255);
                    run("Create Selection");
                    resetThreshold();
                    selectImage(meEdmT);
                    run("Restore Selection");
                    meRgSum[mek] = meRgSum[mek] + getValue("Mean") * meRc[255];
                    meRgN[mek] = meRgN[mek] + meRc[255];
                    run("Select None");
                }
                close("Mt3RgP");
            }
        }
        close(meEdmT);
        close("Mt3IsoP");
        close("Mt3SkP");
    }
    run("Options...", "iterations=1 count=1 black edm=Overwrite");
    if (meLatN > 0) Mt3WidthUm = 2 * meLatSum / meLatN * mePw;
    if (Mt3RegionsOn == 1) {
        for (mek = 1; mek <= 2; mek++) {
            if (meRgN[mek] > 0) P3Width[mek] = 2 * meRgSum[mek] / meRgN[mek] * mePw;
        }
    }
    //Per object: a row per mitochondrion, on the same mask and skeleton (Mt3WriteObjects)
    if (Mt3ObjectPath != "") Mt3WriteObjects(meRow, mePd, meZf, meIsoPlanes);
    close("Mt3Skel");
    close("Mt3Iso");
    close("Mt3SkelLost");
    Mt3LenUm = Mt3LenUmSum;
    Mt3RegionsEnd();
}

/* The depth readouts of the 0/255 mask stack dfMask, row dfRow's, its planes
 * dfPd um apart: the first and last planes it reaches (Mt3FirstZ, Mt3LastZ)
 * and the depth between (Mt3DepthUm); with 4 planes or more, its brightest
 * decile of the pre-blurred channel in the upper half over the lower half,
 * each above the yardstick's bottom (Mt3DepthRatio, NaN without); and 1 when
 * it reaches the first or last plane (Mt3Touch). The whole selection's mask,
 * and each region's share of it (Mt3RegionsStart).
 */
function Mt3DepthFor(dfMask, dfRow, dfPd) {
    Mt3FirstZ = 0;
    Mt3LastZ = 0;
    Mt3DepthUm = 0;
    Mt3DepthRatio = NaN;
    Mt3Touch = 0;
    dfNorm = "Mt3Norm_r" + dfRow;
    selectImage(dfMask);
    dfZ = nSlices;
    for (dfz = 1; dfz <= dfZ; dfz++) {
        setSlice(dfz);
        getHistogram(dfHv, dfHc, 256);
        if (dfHc[255] > 0) {
            if (Mt3FirstZ == 0) Mt3FirstZ = dfz;
            Mt3LastZ = dfz;
        }
    }
    if (Mt3FirstZ > 0) {
        Mt3DepthUm = (Mt3LastZ - Mt3FirstZ + 1) * dfPd;
        dfMid = floor((Mt3FirstZ + Mt3LastZ) / 2);
        if (Mt3LastZ - Mt3FirstZ >= 3) {
            dfLowP = Mt3MaskedPercentile(dfNorm, dfMask, 0.9, Mt3FirstZ, dfMid, 2000);
            dfHighP = Mt3MaskedPercentile(dfNorm, dfMask, 0.9, dfMid + 1, Mt3LastZ, 2000);
            if (dfLowP - Mt3Bottom[dfRow] > 0) Mt3DepthRatio = (dfHighP - Mt3Bottom[dfRow]) / (dfLowP - Mt3Bottom[dfRow]);
        }
        if (Mt3FirstZ == 1) Mt3Touch = 1;
        if (Mt3LastZ == dfZ) Mt3Touch = 1;
    }
}

/* WITH A MASK (Mt3RegionsOn, the regions on the skeleton's grid open as
 * Mt3RgIso1 and Mt3RgIso2), the same graphs give each region its share, as
 * Mito morphology's MitoSkeletonRegions does in 2D: each branch counted in a
 * region by its points there (its slab voxels and its two vertices' first
 * voxels) over all of them, N_Branches the sum of the shares and the length
 * each branch's length times its share; each junction (a cluster of junction
 * voxels, a vertex tagged 70) in the region of its first voxel. So In and
 * Outside add up to the whole selection's branches, length and junctions, and
 * the region's edge makes none. Into P3Branch, P3Len and P3Junc; a skeleton
 * voxel in neither region is counted in Mt3RegionStray. A STACK WITH NO
 * SKELETON VOXEL gives Analyze Skeleton no graphs (getGraphs() is null), read
 * as none: every count 0, which Mt3MeasureValues writes NA (Mt3NoSkeleton).
 */
function Mt3Skel(skTitle, skKeepAs) {
    selectImage(skTitle);
    skRegions = "";
    skReturn = "";
    if (Mt3RegionsOn == 1) {
        selectImage("Mt3RgIso1");
        skIn = getImageID();
        selectImage("Mt3RgIso2");
        skOutId = getImageID();
        selectImage(skTitle);
        skRegions = " var rIn = Packages.ij.WindowManager.getImage(" + d2s(skIn, 0) + ").getStack();"
            + " var rOut = Packages.ij.WindowManager.getImage(" + d2s(skOutId, 0) + ").getStack();"
            + " var tst = as.getResultImage(false), sst = imp.getStack(), w = imp.getWidth(), nz = sst.getSize();"
            + " var inP = [], outP = [];"
            + " for (var z = 1; z <= nz; z++) { inP.push(rIn.getProcessor(z)); outP.push(rOut.getProcessor(z)); }"
            + " var reg = function(p) { if (inP[p.z].get(p.x, p.y) != 0) return 1; if (outP[p.z].get(p.x, p.y) != 0) return 2; return 0; };"
            + " var R = [[0, 0, 0], [0, 0, 0], [0, 0, 0]];"
            + " for (var g = 0; g < gs.length; g++) {"
            + "   var vs = gs[g].getVertices(), es = gs[g].getEdges();"
            + "   for (var q = 0; q < vs.size(); q++) {"
            + "     var vp = vs.get(q).getPoints().get(0);"
            + "     if (tst.getProcessor(vp.z + 1).get(vp.x, vp.y) == 70) R[reg(vp)][2]++;"
            + "   }"
            + "   for (var e = 0; e < es.size(); e++) {"
            + "     var ed = es.get(e), L = ed.getLength(), pts = ed.getSlabs(), f = [0, 0, 0], m = 2;"
            + "     f[reg(ed.getV1().getPoints().get(0))]++; f[reg(ed.getV2().getPoints().get(0))]++;"
            + "     for (var s = 0; s < pts.size(); s++) { f[reg(pts.get(s))]++; m++; }"
            + "     for (var k = 1; k < 3; k++) { R[k][0] += f[k] / m; R[k][1] += f[k] / m * L; }"
            + "   }"
            + " }"
            + " var stray = 0;"
            + " for (var z = 1; z <= nz; z++) {"
            + "   var sp = sst.getProcessor(z), ip = inP[z - 1], op = outP[z - 1], np = sp.getPixelCount();"
            + "   for (var i = 0; i < np; i++) { if (sp.get(i) != 0 && ip.get(i) == 0 && op.get(i) == 0) stray++; }"
            + " }";
        skReturn = " + '|' + String(R[1][0]) + '|' + String(R[1][1]) + '|' + R[1][2] + '|' + String(R[2][0]) + '|' + String(R[2][1]) + '|' + R[2][2] + '|' + stray";
    }
    skOut = eval("script", "(function() { try {"
        + " var imp = Packages.ij.WindowManager.getImage(" + d2s(getImageID(), 0) + ");"
        + " var as = new Packages.sc.fiji.analyzeSkeleton.AnalyzeSkeleton_();"
        + " as.setup('', imp);"
        + " as.run(0, false, false, null, true, false);"
        + " var gs = as.getGraphs(); if (gs == null) gs = []; var n = 0; var len = 0.0; var sk = 0;"
        + " for (var g = 0; g < gs.length; g++) {"
        + "   var es = gs[g].getEdges();"
        + "   if (es.size() > 0) sk++;"
        + "   for (var e = 0; e < es.size(); e++) { len += es.get(e).getLength(); n++; }"
        + " }"
        + skRegions
        + " var tag = new Packages.ij.ImagePlus('" + skKeepAs + "', as.getResultImage(false));"
        + " tag.setCalibration(imp.getCalibration());"
        + " tag.show();"
        + " return n + '|' + len + '|' + sk" + skReturn + ";"
        + " } catch (e) { return 'ERROR|' + e; } })();");
    if (skOut == "") exit("Analyze Skeleton failed: the script did not run.");
    skParts = split(skOut, "|");
    if (skParts[0] == "ERROR") exit("Analyze Skeleton failed: " + skParts[1]);
    Mt3Branches = parseInt(skParts[0]);
    Mt3LenUmSum = parseFloat(skParts[1]);
    Mt3Skeletons = parseInt(skParts[2]);
    if (Mt3RegionsOn == 1) {
        if (skParts.length < 10) exit("Analyze Skeleton failed: it returned no values for the mask's regions.");
        for (skk = 1; skk <= 2; skk++) {
            skAt = 3 + (skk - 1) * 3;
            P3Branch[skk] = parseFloat(skParts[skAt]);
            P3Len[skk] = parseFloat(skParts[skAt + 1]);
            P3Junc[skk] = parseInt(skParts[skAt + 2]);
        }
        skStray = parseInt(skParts[9]);
        if (skStray > 0) Mt3RegionStray = Mt3RegionStray + skStray;
    }
    Mt3Junctions = 0;
    Mt3EndsTagged = 0;
    if (isOpen(skKeepAs)) {
        selectImage(skKeepAs);
        Mt3EndsTagged = Mt3CountValue(skKeepAs, 30);
        run("Duplicate...", "title=Mt3SkJunc duplicate");
        setThreshold(70, 70);
        run("Convert to Mask", "method=Default background=Dark black");
        skJunc = Mt3Count255("Mt3SkJunc");
        if (skJunc > 0) {
            Mt3Junctions = LabelRegions3D("Mt3SkJunc", "Mt3SkJuncLab", 1, 1);
            close("Mt3SkJuncLab");
        }
        close("Mt3SkJunc");
    }
    selectImage(skTitle);
}

/* THE PIECES SKELETONIZE ERASED, SKELETONIZED AGAIN.
 * Skeletonize (2D/3D), Skeletonize3D_ 2.1.1, erases a piece of the mask whole
 * when one pass collects every voxel of it: a voxel whose neighbours that pass
 * already deleted counts as simple and goes too, and its end point is not
 * tested again. A strip one voxel thick and two wide, facing the pass, is the
 * plain case. So each 26-connected piece of the mask on the skeleton's grid
 * (rsIso, 0/255, LabelRegions3D) with no voxel of the skeleton (rsSkel, 0/255,
 * just skeletonized) is skeletonized again by the same plugin's class, its
 * setup and run as the command calls them on an 8-bit stack, alone in a stack
 * of its own: ORed with itself moved one voxel in x, y and z (every side one
 * longer, so every thickness changes parity), failing that moved along x,
 * along y or along z alone, failing those mirrored in x, y and z. Only that
 * skeleton's voxels inside the piece itself are kept, ORed into rsSkel, so
 * Analyze Skeleton, the free ends, the width and Per object read them, and
 * the rest of the skeleton is not touched. Mt3PiecesBack the pieces given a
 * skeleton, Mt3PiecesLost those every way left with none, whose voxels are
 * left open as Mt3SkelLost (0/255, on the skeleton's grid) when there are any,
 * for Per object (Mt3WriteObjects: their mitochondria's skeleton readouts NA).
 */
function Mt3SkelRescue(rsIso, rsSkel) {
    Mt3PiecesBack = 0;
    Mt3PiecesLost = 0;
    close("Mt3SkelLost");
    rsN = LabelRegions3D(rsIso, "Mt3IsoLab", 1, 1);
    selectImage("Mt3IsoLab");
    rsLab = getImageID();
    selectImage(rsSkel);
    rsSk = getImageID();
    if (rsN == 0) {
        close("Mt3IsoLab");
        selectImage(rsSkel);
        return;
    }
    rsOut = eval("script", "(function() { try {"
        + " var WM = Packages.ij.WindowManager, skImp = WM.getImage(" + d2s(rsSk, 0) + ");"
        + " var lab = WM.getImage(" + d2s(rsLab, 0) + ").getStack(), sk = skImp.getStack();"
        + " var W = lab.getWidth(), H = lab.getHeight(), Z = lab.getSize(), all = W * H, n = " + d2s(rsN, 0) + ";"
        + " var has = [], at = [], bx0 = [], bx1 = [], by0 = [], by1 = [], bz0 = [], bz1 = [], bare = 0;"
        + " for (var i = 0; i <= n; i++) { has.push(0); at.push(null); bx0.push(W); bx1.push(-1); by0.push(H); by1.push(-1); bz0.push(Z); bz1.push(-1); }"
        + " for (var z = 0; z < Z; z++) {"
        + "   var ip = lab.getProcessor(z + 1);"
        + "   ip.setMask(sk.getProcessor(z + 1));"
        + "   var h = ip.getHistogram();"
        + "   for (var v = 1; v < h.length && v <= n; v++) { if (h[v] > 0) has[v] = 1; }"
        + " }"
        + " var only = Packages.java.lang.reflect.Array.newInstance(Packages.java.lang.Integer.TYPE, 65536);"
        + " for (var i = 1; i <= n; i++) { if (has[i] == 0) { only[i] = i; at[i] = []; bare++; } }"
        + " for (var z = 0; z < Z && bare > 0; z++) {"
        + "   var ip = lab.getProcessor(z + 1).duplicate();"
        + "   ip.applyTable(only);"
        + "   ip.setThreshold(1, 65535, Packages.ij.process.ImageProcessor.NO_LUT_UPDATE);"
        + "   var roi = new Packages.ij.plugin.filter.ThresholdToSelection().convert(ip);"
        + "   if (roi == null) continue;"
        + "   var on = roi.getContainedPoints(), L = ip.getPixels();"
        + "   for (var p = 0; p < on.length; p++) {"
        + "     var x = on[p].x, y = on[p].y, v = L[y * W + x] & 0xffff;"
        + "     if (v == 0) continue;"
        + "     at[v].push([x, y, z]);"
        + "     if (x < bx0[v]) bx0[v] = x; if (x > bx1[v]) bx1[v] = x;"
        + "     if (y < by0[v]) by0[v] = y; if (y > by1[v]) by1[v] = y;"
        + "     if (z < bz0[v]) bz0[v] = z; if (z > bz1[v]) bz1[v] = z;"
        + "   }"
        + " }"
        + " var R = [[1, 1, 1, 0], [1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]];"
        + " var back = 0, lost = 0, gone = [];"
        + " for (var k = 1; k <= n; k++) {"
        + "   if (has[k] == 1) continue;"
        + "   var pts = at[k];"
        + "   if (pts.length == 0) continue;"
        + "   var bw = bx1[k] - bx0[k] + 1, bh = by1[k] - by0[k] + 1, bd = bz1[k] - bz0[k] + 1;"
        + "   for (var t = 0; t < pts.length; t++) { pts[t][0] -= bx0[k]; pts[t][1] -= by0[k]; pts[t][2] -= bz0[k]; }"
        + "   var got = 0;"
        + "   for (var r = 0; r < R.length; r++) {"
        + "     if (got > 0) break;"
        + "     var dx = R[r][0], dy = R[r][1], dz = R[r][2], mi = R[r][3];"
        + "     var pw = bw + 2 + dx, ph = bh + 2 + dy, pd = bd + 2 + dz;"
        + "     var st = new Packages.ij.ImageStack(pw, ph);"
        + "     for (var q = 0; q < pd; q++) st.addSlice('', new Packages.ij.process.ByteProcessor(pw, ph));"
        + "     for (var t = 0; t < pts.length; t++) {"
        + "       var ax = pts[t][0], ay = pts[t][1], az = pts[t][2];"
        + "       if (mi == 1) { ax = bw - 1 - ax; ay = bh - 1 - ay; az = bd - 1 - az; }"
        + "       for (var sz = 0; sz <= dz; sz++) { for (var sy = 0; sy <= dy; sy++) { for (var sx = 0; sx <= dx; sx++) { st.getPixels(2 + az + sz)[(1 + ay + sy) * pw + 1 + ax + sx] = -1; } } }"
        + "     }"
        + "     var pi = new Packages.ij.ImagePlus('Mt3Piece', st);"
        + "     var s3 = new Packages.sc.fiji.skeletonize3D.Skeletonize3D_();"
        + "     s3.setup('', pi);"
        + "     s3.run(pi.getProcessor());"
        + "     var ps = pi.getStack();"
        + "     for (var t = 0; t < pts.length; t++) {"
        + "       var ax = pts[t][0], ay = pts[t][1], az = pts[t][2], cx = ax, cy = ay, cz = az;"
        + "       if (mi == 1) { cx = bw - 1 - ax; cy = bh - 1 - ay; cz = bd - 1 - az; }"
        + "       if (ps.getPixels(2 + cz)[(1 + cy) * pw + 1 + cx] != 0) { sk.getPixels(bz0[k] + az + 1)[(by0[k] + ay) * W + bx0[k] + ax] = -1; got++; }"
        + "     }"
        + "   }"
        + "   if (got > 0) back++;"
        + "   else { lost++; gone.push(k); }"
        + " }"
        + " if (lost > 0) {"
        + "   var isGone = [];"
        + "   for (var i = 0; i <= n; i++) isGone.push(0);"
        + "   for (var g = 0; g < gone.length; g++) isGone[gone[g]] = 1;"
        + "   var ls = new Packages.ij.ImageStack(W, H);"
        + "   for (var z = 0; z < Z; z++) {"
        + "     var L = lab.getPixels(z + 1), bp = new Packages.ij.process.ByteProcessor(W, H), B = bp.getPixels();"
        + "     for (var p = 0; p < all; p++) { var v = L[p] & 0xffff; if (v > 0) { if (isGone[v] == 1) B[p] = -1; } }"
        + "     ls.addSlice('', bp);"
        + "   }"
        + "   var li = new Packages.ij.ImagePlus('Mt3SkelLost', ls);"
        + "   li.setCalibration(skImp.getCalibration());"
        + "   li.show();"
        + " }"
        + " return 'OK|' + back + '|' + lost;"
        + " } catch (e) { return 'ERROR|' + e; } })();");
    close("Mt3IsoLab");
    rsParts = split(rsOut, "|");
    if (rsParts.length < 3) exit("Mitochondrial morphology 3D: skeletonizing the erased pieces again failed: " + rsOut);
    if (rsParts[0] != "OK") exit("Mitochondrial morphology 3D: skeletonizing the erased pieces again failed: " + rsParts[1]);
    Mt3PiecesBack = parseInt(rsParts[1]);
    Mt3PiecesLost = parseInt(rsParts[2]);
    selectImage(rsSkel);
}

function Mt3CountValue(cvTitle, cvVal) {
    selectImage(cvTitle);
    cvN = 0;
    for (cvz = 1; cvz <= nSlices; cvz++) {
        setSlice(cvz);
        getHistogram(cvHv, cvHc, 256);
        cvN = cvN + cvHc[cvVal];
    }
    return cvN;
}

/* Skeleton voxels with exactly one 26-neighbour. Mean 3D
 * divides by the voxels inside the stack only (18 on a face, 12 on an edge, 8
 * at a corner), so the copy is padded by one empty voxel on every side first:
 * unpadded, an end there read 3 or more after x 27 and was missed, and a lone
 * voxel on an edge read 2.25 and was counted.
 */
function Mt3Ends3D(enTitle) {
    selectImage(enTitle);
    run("Duplicate...", "title=Mt3EnNb duplicate");
    run("32-bit");
    run("Divide...", "value=255 stack");
    getDimensions(enW, enH, enC, enZ, enT);
    run("Canvas Size...", "width=" + d2s(enW + 2, 0) + " height=" + d2s(enH + 2, 0) + " position=Center zero");
    newImage("Mt3EnPadA", "32-bit black", enW + 2, enH + 2, 1);
    newImage("Mt3EnPadB", "32-bit black", enW + 2, enH + 2, 1);
    run("Concatenate...", "  title=Mt3EnPad image1=Mt3EnPadA image2=Mt3EnNb image3=Mt3EnPadB");
    selectImage("Mt3EnPad");
    run("Mean 3D...", "x=1.74 y=1.74 z=1.74");
    run("Multiply...", "value=27 stack");
    makeRectangle(1, 1, enW, enH);
    run("Duplicate...", "title=Mt3EnNb duplicate range=2-" + d2s(enZ + 1, 0));
    close("Mt3EnPad");
    selectImage("Mt3EnNb");
    run("Select None");
    setThreshold(1.5, 2.5);
    run("Convert to Mask", "method=Default background=Dark black");
    rename("Mt3EnOne");
    imageCalculator("AND stack", "Mt3EnOne", enTitle);
    enN = Mt3Count255("Mt3EnOne");
    //With a mask, the same ends in each region on the skeleton's grid (P3Ends)
    if (Mt3RegionsOn == 1) {
        for (enk = 1; enk <= 2; enk++) {
            imageCalculator("AND create stack", "Mt3EnOne", "Mt3RgIso" + d2s(enk, 0));
            rename("Mt3EnRg");
            P3Ends[enk] = Mt3Count255("Mt3EnRg");
            close("Mt3EnRg");
        }
    }
    close("Mt3EnOne");
    close("Mt3EnNb");
    selectImage(enTitle);
    return enN;
}

//The first selection's voxel, and a count of those that differ from it
function Mt3NoteVoxel() {
    selectImage("Original Image");
    getVoxelSize(nvPw, nvPh, nvPd, nvU);
    nvText = d2s(nvPw, 5) + " x " + d2s(nvPh, 5) + " x " + d2s(nvPd, 5) + " um";
    if (Mt3VoxelText == "") {
        Mt3VoxelText = nvText;
        PixelSizeUm = nvPw;
    } else if (nvText != Mt3VoxelText) Mt3VoxelOdd++;
}
//Part pcP as a region with no voxels: area 0, no mitochondria, every mean NaN
function Mt3PartClear(pcP) {
    P3Empty[pcP] = 1;
    P3Fp[pcP] = 0;
    P3Vox[pcP] = 0;
    P3Len[pcP] = 0;
    P3Branch[pcP] = 0;
    P3Junc[pcP] = 0;
    P3Ends[pcP] = 0;
    P3Width[pcP] = NaN;
    P3Obj[pcP] = 0;
    P3Depth[pcP] = 0;
    P3DRatio[pcP] = NaN;
    P3Touch[pcP] = 0;
}

/* IN MASK AND OUTSIDE MASK (a mask applies when the
 * readouts are measured, never at detection), Mito morphology's definition
 * made 3D (its MitoRegionMeasure). With the selection's mask open (Mt3CellMask,
 * "Selection Mask", a z stack), its two regions as 0/255 stacks: the outline
 * on every plane (Mt3Cell_r<n>) ANDed with the mask for In, the mask
 * subtracted for Outside (Mt3Rg1, Mt3Rg2). Each stands for the selection:
 * its area is its voxels' area over the planes, the mean area it covers a
 * plane, so the whole selection's is its outline's, and the readouts per
 * selection area divide by it. Then, of the finished mask clipped to each:
 * its volume, its depth readouts (Mt3DepthFor), and its objects, each of the
 * cut's objects with a voxel in the region counted once in it (Mt3RegionObjects:
 * an object the region's edge cuts is cut, a part on each side). The
 * skeleton's readouts follow in Mt3Measure, on the regions resampled to the
 * skeleton's grid: free ends, junctions, branches, length and width are the
 * whole skeleton's where they lie, so the region's edge makes none
 * (Mt3Ends3D, Mt3Skel). A region with no voxels has area 0 and NA for the
 * rest (Mt3MeasureValues). Sets Mt3RegionsOn; Mt3RegionsEnd closes them.
 */
function Mt3RegionsStart(rsRow, rsPw, rsPh, rsPd) {
    Mt3RegionsOn = 0;
    for (rsk = 0; rsk < 3; rsk++) Mt3PartClear(rsk);
    if (Mt3CellMask != 1) return;
    if (!isOpen("Selection Mask")) return;
    Mt3RegionsOn = 1;
    rsCell = "Mt3Cell_r" + rsRow;
    imageCalculator("AND create stack", rsCell, "Selection Mask");
    rename("Mt3Rg1");
    imageCalculator("Subtract create stack", rsCell, "Selection Mask");
    rename("Mt3Rg2");
    selectImage(rsCell);
    rsZ = nSlices;
    for (rsk = 1; rsk <= 2; rsk++) {
        rsRegion = "Mt3Rg" + d2s(rsk, 0);
        rsVox = Mt3Count255(rsRegion);
        if (rsVox == 0) continue;
        P3Empty[rsk] = 0;
        P3Fp[rsk] = rsVox * rsPw * rsPh / rsZ;
        imageCalculator("AND create stack", "Mt3Gated_r" + rsRow, rsRegion);
        rename("Mt3RgMito");
        P3Vox[rsk] = Mt3Count255("Mt3RgMito");
        Mt3DepthFor("Mt3RgMito", rsRow, rsPd);
        P3Depth[rsk] = Mt3DepthUm;
        P3DRatio[rsk] = Mt3DepthRatio;
        P3Touch[rsk] = Mt3Touch;
        close("Mt3RgMito");
    }
    Mt3RegionObjects(rsRow);
}

/* A 0/255 stack rzTitle resampled in z by rzZf to the skeleton's grid, as a
 * new 0/255 stack rzNew: linear between planes, then cut at half (128), so a
 * resampled voxel is on where the plane it lies nearer is. The mask and both
 * its regions go through here alone, so all three put a source plane's voxels
 * on the same resampled planes. Nearest-plane resampling (interpolation=None)
 * of the regions beside this for the mask puts them a plane apart at every z
 * factor tried but the whole ones, 2 and 3 (0.6, 1.25, 1.65 and
 * 2.5), and a skeleton voxel at a region's z edge then takes the region of
 * the plane next to its own
 */
function Mt3ZResample(rzTitle, rzZf, rzNew) {
    Mt3ZScale(rzTitle, rzZf, rzNew);
    setThreshold(128, 255);
    run("Convert to Mask", "method=Default background=Dark black");
    rename(rzNew);
}

/* The one z scaling of the skeleton's grid: stack szTitle scaled in z by
 * szZf, linear between planes, as the new stack szNew. Mt3ZResample cuts its
 * result at half; Mt3WriteObjects scales a stack of plane numbers through it,
 * to read which plane each resampled plane lies nearer
 */
function Mt3ZScale(szTitle, szZf, szNew) {
    selectImage(szTitle);
    run("Select None");
    run("Scale...", "x=1.0 y=1.0 z=" + d2s(szZf, 5) + " interpolation=Bilinear process create");
    rename(szNew);
}

/* The regions (Mt3Rg1, Mt3Rg2) on the skeleton's grid, riPlanes deep as the
 * resampled mask is, as Mt3RgIso1 and Mt3RgIso2, each resampled as the mask
 * was (Mt3ZResample), so a skeleton voxel takes the region of the plane its
 * mask voxel came from. In and Outside fill the outline on every plane
 * between them, so a voxel midway between a plane In and one Outside can
 * read 128 in both: it is kept In alone, and the two never share a voxel
 */
function Mt3RegionsIso(riZf, riPlanes) {
    for (rik = 1; rik <= 2; rik++) {
        Mt3ZResample("Mt3Rg" + d2s(rik, 0), riZf, "Mt3RgIso" + d2s(rik, 0));
        if (nSlices != riPlanes) exit("Mitochondrial morphology 3D: the mask's regions have " + d2s(nSlices, 0)
            + " planes on the skeleton's grid, and the mask has " + d2s(riPlanes, 0) + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
    }
    imageCalculator("Subtract stack", "Mt3RgIso2", "Mt3RgIso1");
}

//The regions' stacks closed, on both grids
function Mt3RegionsEnd() {
    if (Mt3RegionsOn != 1) return;
    close("Mt3Rg1");
    close("Mt3Rg2");
    close("Mt3RgIso1");
    close("Mt3RgIso2");
    Mt3RegionsOn = 0;
}

/* The cut's objects (Mt3Objects_r<n>, 16-bit labels) with a voxel in each
 * region (Mt3Rg1, Mt3Rg2), each counted once there: an object the region's
 * edge cuts counts on both sides, a part of it in each. Into P3Obj.
 */
function Mt3RegionObjects(roRow) {
    selectImage("Mt3Objects_r" + roRow);
    roLab = getImageID();
    selectImage("Mt3Rg1");
    roIn = getImageID();
    selectImage("Mt3Rg2");
    roOut = getImageID();
    roText = eval("script", "(function() { try {"
        + " var WM = Packages.ij.WindowManager;"
        + " var lab = WM.getImage(" + d2s(roLab, 0) + ").getStack();"
        + " var rin = WM.getImage(" + d2s(roIn, 0) + ").getStack(), rout = WM.getImage(" + d2s(roOut, 0) + ").getStack();"
        + " var sIn = {}, sOut = {}, nIn = 0, nOut = 0;"
        + " for (var z = 1; z <= lab.getSize(); z++) {"
        + "   var lp = lab.getProcessor(z), ip = rin.getProcessor(z), op = rout.getProcessor(z), np = lp.getPixelCount();"
        + "   for (var p = 0; p < np; p++) {"
        + "     var v = lp.get(p);"
        + "     if (v == 0) continue;"
        + "     if (ip.get(p) != 0) { if (sIn[v] !== true) { sIn[v] = true; nIn++; } }"
        + "     else if (op.get(p) != 0) { if (sOut[v] !== true) { sOut[v] = true; nOut++; } }"
        + "   }"
        + " }"
        + " return 'OK|' + nIn + '|' + nOut;"
        + " } catch (x) { return 'ERROR|' + x; } })();");
    roParts = split(roText, "|");
    if (roParts.length < 3) exit("Mitochondrial morphology 3D: counting the objects in the mask's regions failed: " + roText);
    if (roParts[0] != "OK") exit("Mitochondrial morphology 3D: counting the objects in the mask's regions failed: " + roParts[1]);
    P3Obj[1] = parseInt(roParts[1]);
    P3Obj[2] = parseInt(roParts[2]);
}

/* PER OBJECT (a run writes population readouts unless
 * the operator asks for more). Readout mocI's column in the per-object file,
 * the results' own name, or "" for one that belongs to the selection alone:
 * the volume and the length per um2 and the count per 100 um2, each over the
 * selection's area, the count itself, the selection's area, the depth's
 * brightness ratio (the stack's falloff with depth, over the whole selection's
 * brightest voxels) and the hot pixels (repaired over the whole selection).
 */
function Mt3ObjectColumn(mocI) {
    mocName = MeasCol[mocI];
    if (mocName == "Mito_Volume_per_Selection_Area_3D") return "";
    if (mocName == "Mito_Length_per_Selection_Area_3D") return "";
    if (mocName == "Mito_Count_3D") return "";
    if (mocName == "Mito_Count_per_100_um2_Selection_Area_3D") return "";
    if (mocName == "Selection_Area_um2_3D") return "";
    if (mocName == "Depth_Brightness_3D") return "";
    if (mocName == MT3_TOTAL_ONLY) return "";
    return mocName;
}

/* The readouts the per-object file writes, by catalogue index: the object's
 * volume first, always, then each readout ticked in any of its boxes that has
 * an object's own value (Mt3ObjectColumn), in the catalogue's order, and last,
 * always, QC_Touches_Stack_End_3D, the flag for a mitochondrion the stack may
 * have cut off (the block's StackEndRow)
 */
function Mt3ObjectIndexes() {
    moiVol = -1;
    moiEnd = -1;
    for (moi = 0; moi < MeasCol.length; moi++) {
        moiName = MeasCol[moi];
        if (moiName == "Mito_Volume_um3_3D") moiVol = moi;
        if (moiName == "QC_Touches_Stack_End_3D") moiEnd = moi;
    }
    moiOut = newArray(1);
    moiOut[0] = moiVol;
    for (moi = 0; moi < MeasCol.length; moi++) {
        if (moi == moiVol) continue;
        if (moi == moiEnd) continue;
        moiCol = Mt3ObjectColumn(moi);
        if (moiCol == "") continue;
        moiAny = ReadoutPart(MeasOn[moi], 0) + ReadoutPart(MeasOn[moi], 1) + ReadoutPart(MeasOn[moi], 2);
        if (moiAny == 0) continue;
        moiOut = Array.concat(moiOut, moi);
    }
    moiOut = Array.concat(moiOut, moiEnd);
    return moiOut;
}

/* The per-object file's header: Label, Object_Number, Part when the run
 * measures in a mask, then the readouts (Mt3ObjectIndexes)
 */
function Mt3ObjectHeader() {
    mohOut = "Label,Object_Number";
    if (MeasureMask != "") mohOut = mohOut + ",Part";
    mohIdx = Mt3ObjectIndexes();
    for (moh = 0; moh < mohIdx.length; moh++) {
        mohCol = Mt3ObjectColumn(mohIdx[moh]);
        mohOut = mohOut + "," + mohCol;
    }
    return mohOut;
}

/* One row per mitochondrion of row woRow's selection, just measured, into the
 * per-object file (Mt3ObjectPath), from Mt3Measure while its skeleton
 * (Mt3Skel) and resampled mask (Mt3Iso) are open, woPlanes deep at z factor
 * woZf. The objects are the cut's (Mt3Objects_r<n>, the labels Mito_Count_3D
 * counts; the cut labels every voxel of the mask), object n its label n. Each
 * object's readouts by the whole selection's rules (Mt3Measure):
 *   on its own voxels: its volume, its depth (the planes from its first to
 *     its last, woPd apart), whether it reaches the stack's first or last
 *     plane, and with a mask its Part, where its voxels lie (In mask, Outside
 *     mask, Both)
 *   on the skeleton's grid, each resampled voxel taking the label of the
 *     plane it lies nearer, read off a stack of plane numbers scaled exactly
 *     as the mask was (Mt3ZScale), the other plane's where that is empty: the
 *     free ends (a skeleton voxel with one 26-neighbour, Mt3Ends3D's rule), the
 *     width (2r in the plane at its skeleton voxels), the junctions (a vertex
 *     tagged 70 in the object of its first voxel), and each branch by its
 *     share of points in the object, as the regions share them (Mt3Skel): the
 *     cut parts a network into its tubes, and a branch can run from one into
 *     the next, so N_Branches_3D can read a fraction
 * So over the objects the volume, length, free ends, junctions and branches add
 * up to the selection's. Formatted as the results are (Mt3MeasureValues, part
 * 3). A skeleton or resampled mask voxel in no object is counted in
 * Mt3ObjectStray. A MITOCHONDRION ON THE STACK'S FIRST OR LAST PLANE
 * (QC_Touches_Stack_End_3D 1) may run past the stack: with Leave their size
 * and shape blank (Mt3EdgeBlank 1, the block's StackEndRow) every readout of
 * its row but the flag is NA, each one a measure of its size or shape. A
 * MITOCHONDRION WHOSE MASK LEAVES NO SKELETON, with a voxel in a piece of the
 * mask left with none (Mt3SkelRescue's Mt3SkelLost) or with no voxel on the
 * skeleton's grid at all (lost to the z resampling), and every one when the
 * selection has none (Mt3NoSkeleton), has its skeleton's nine readouts NA,
 * never 0.
 */
function Mt3WriteObjects(woRow, woPd, woZf, woPlanes) {
    selectImage("Mt3Objects_r" + woRow);
    woLab = getImageID();
    woZ = nSlices;
    //Which plane each resampled plane lies nearer: the plane numbers, scaled as the mask was
    newImage("Mt3ZIndex", "32-bit black", 2, 2, woZ);
    for (woz = 1; woz <= woZ; woz++) {
        setSlice(woz);
        run("Set...", "value=" + d2s(woz, 0) + " slice");
    }
    Mt3ZScale("Mt3ZIndex", woZf, "Mt3ZIndexIso");
    if (nSlices != woPlanes) exit("Mitochondrial morphology 3D: the plane numbers have " + d2s(nSlices, 0)
        + " planes on the skeleton's grid, and the mask has " + d2s(woPlanes, 0) + ".\n \nThis is a bug in FluoroMAP, not in your settings.");
    woMap = "";
    for (woj = 1; woj <= woPlanes; woj++) {
        setSlice(woj);
        woV = getPixel(0, 0);
        if (woMap != "") woMap = woMap + ", ";
        woMap = woMap + d2s(woV, 9);
    }
    close("Mt3ZIndexIso");
    close("Mt3ZIndex");
    selectImage("Mt3Skel");
    woSkel = getImageID();
    selectImage("Mt3Iso");
    woIso = getImageID();
    woIn = 0;
    woOut = 0;
    if (Mt3RegionsOn == 1) {
        selectImage("Mt3Rg1");
        woIn = getImageID();
        selectImage("Mt3Rg2");
        woOut = getImageID();
    }
    //The mask's pieces left with no skeleton (Mt3SkelRescue), when there are any
    woLost = 0;
    if (isOpen("Mt3SkelLost")) {
        selectImage("Mt3SkelLost");
        woLost = getImageID();
    }
    woText = eval("script", "(function() { try {"
        + " var WM = Packages.ij.WindowManager;"
        + " var lab = WM.getImage(" + d2s(woLab, 0) + ").getStack(), skImp = WM.getImage(" + d2s(woSkel, 0) + ");"
        + " var skst = skImp.getStack(), iso = WM.getImage(" + d2s(woIso, 0) + ").getStack();"
        + " var rin = (" + d2s(woIn, 0) + " == 0) ? null : WM.getImage(" + d2s(woIn, 0) + ").getStack();"
        + " var rout = (" + d2s(woOut, 0) + " == 0) ? null : WM.getImage(" + d2s(woOut, 0) + ").getStack();"
        + " var lost = (" + d2s(woLost, 0) + " == 0) ? null : WM.getImage(" + d2s(woLost, 0) + ").getStack();"
        + " var W = lab.getWidth(), H = lab.getHeight(), Z = lab.getSize(), J = skst.getSize(), all = W * H;"
        + " var pw = skImp.getCalibration().pixelWidth;"
        + " var map = [" + woMap + "];"
        + " var near = [], other = [];"
        + " for (var j = 0; j < J; j++) {"
        + "   var mv = map[j], mf = Math.floor(mv), ma = (mv - mf < 0.5) ? mf : mf + 1, mb = (ma == mf) ? mf + 1 : mf;"
        + "   if (ma < 1) ma = 1; if (ma > Z) ma = Z; if (mb < 1) mb = 1; if (mb > Z) mb = Z;"
        + "   near.push(ma - 1); other.push(mb - 1);"
        + " }"
        + " var LP = [], SP = [];"
        + " for (var z = 1; z <= Z; z++) LP.push(lab.getProcessor(z));"
        + " for (var j = 1; j <= J; j++) SP.push(skst.getProcessor(j));"
        + " var n = 0;"
        + " for (var z = 0; z < Z; z++) { var lq = LP[z]; for (var p = 0; p < all; p++) { var lv = Math.round(lq.getf(p)); if (lv > n) n = lv; } }"
        + " var O = [];"
        + " for (var i = 0; i <= n; i++) O.push({ vox: 0, first: 0, last: 0, pin: 0, pout: 0, e: 0, b: 0, l: 0, j: 0, ws: 0, wn: 0, gone: 0, iso: 0 });"
        + " for (var z = 0; z < Z; z++) {"
        + "   var lp = LP[z], ip = (rin == null) ? null : rin.getProcessor(z + 1), op = (rout == null) ? null : rout.getProcessor(z + 1);"
        + "   for (var p = 0; p < all; p++) {"
        + "     var v = Math.round(lp.getf(p));"
        + "     if (v < 1) continue;"
        + "     var o = O[v]; o.vox++; if (o.first == 0) o.first = z + 1; o.last = z + 1;"
        + "     if (ip != null) { if (ip.get(p) != 0) o.pin = 1; else if (op.get(p) != 0) o.pout = 1; }"
        + "   }"
        + " }"
        + " var lb = function(x, y, j) { var v = Math.round(LP[near[j]].getf(x, y)); if (v < 1 || v > n) v = Math.round(LP[other[j]].getf(x, y)); return (v >= 1 && v <= n) ? v : 0; };"
        + " var stray = 0;"
        + " for (var j = 0; j < J; j++) {"
        + "   var sp = SP[j], mp = iso.getProcessor(j + 1), gp = (lost == null) ? null : lost.getProcessor(j + 1);"
        + "   var edm = new Packages.ij.plugin.filter.EDM().makeFloatEDM(mp, 0, false);"
        + "   for (var p = 0; p < all; p++) {"
        + "     var on = (mp.get(p) != 0), s = (sp.get(p) != 0);"
        + "     if (!on && !s) continue;"
        + "     var x = p % W, y = Math.floor(p / W), v = lb(x, y, j);"
        + "     if (v == 0) { stray++; continue; }"
        + "     if (on) O[v].iso++;"
        + "     if (gp != null) { if (gp.get(p) != 0) O[v].gone = 1; }"
        + "     if (!s) continue;"
        + "     var nb = 0;"
        + "     for (var dz = -1; dz <= 1; dz++) {"
        + "       var jj = j + dz; if (jj < 0 || jj >= J) continue; var q = SP[jj];"
        + "       for (var dy = -1; dy <= 1; dy++) {"
        + "         var yy = y + dy; if (yy < 0 || yy >= H) continue;"
        + "         for (var dx = -1; dx <= 1; dx++) {"
        + "           var xx = x + dx; if (xx < 0 || xx >= W) continue;"
        + "           if (dx == 0 && dy == 0 && dz == 0) continue;"
        + "           if (q.get(xx, yy) != 0) nb++;"
        + "         }"
        + "       }"
        + "     }"
        + "     if (nb == 1) O[v].e++;"
        + "     O[v].ws = O[v].ws + edm.getf(p); O[v].wn++;"
        + "   }"
        + " }"
        + " var as = new Packages.sc.fiji.analyzeSkeleton.AnalyzeSkeleton_();"
        + " as.setup('', skImp);"
        + " as.run(0, false, false, null, true, false);"
        + " var tst = as.getResultImage(false);"
        + " var gs = as.getGraphs(), gn = (gs == null) ? 0 : gs.length;"
        + " for (var g = 0; g < gn; g++) {"
        + "   var vs = gs[g].getVertices(), es = gs[g].getEdges();"
        + "   for (var q = 0; q < vs.size(); q++) {"
        + "     var vp = vs.get(q).getPoints().get(0);"
        + "     if (tst.getProcessor(vp.z + 1).get(vp.x, vp.y) == 70) { var vo = lb(vp.x, vp.y, vp.z); if (vo > 0) O[vo].j++; }"
        + "   }"
        + "   for (var e = 0; e < es.size(); e++) {"
        + "     var ed = es.get(e), L = ed.getLength(), pts = ed.getSlabs(), f = {}, m = 2;"
        + "     var a1 = ed.getV1().getPoints().get(0), a2 = ed.getV2().getPoints().get(0);"
        + "     var k1 = lb(a1.x, a1.y, a1.z), k2 = lb(a2.x, a2.y, a2.z);"
        + "     f[k1] = (f[k1] || 0) + 1; f[k2] = (f[k2] || 0) + 1;"
        + "     for (var s = 0; s < pts.size(); s++) { var sq = pts.get(s), ks = lb(sq.x, sq.y, sq.z); f[ks] = (f[ks] || 0) + 1; m++; }"
        + "     for (var key in f) { var k = parseInt(key); if (k < 1) continue; O[k].b += f[key] / m; O[k].l += f[key] / m * L; }"
        + "   }"
        + " }"
        + " var rows = [];"
        + " for (var k = 1; k <= n; k++) {"
        + "   var o = O[k]; if (o.vox == 0) continue;"
        + "   var wd = (o.wn > 0) ? 2 * o.ws / o.wn * pw : NaN;"
        + "   var pa = 'Neither';"
        + "   if (o.pin == 1 && o.pout == 1) pa = 'Both'; else if (o.pin == 1) pa = 'In mask'; else if (o.pout == 1) pa = 'Outside mask';"
        + "   rows.push(k + ',' + o.vox + ',' + o.first + ',' + o.last + ',' + o.e + ',' + String(o.b) + ',' + String(o.l) + ',' + o.j + ',' + String(wd) + ',' + pa + ',' + ((o.gone == 1 || o.iso == 0) ? 1 : 0));"
        + " }"
        + " return 'OK|' + stray + '|' + rows.length + '|' + rows.join(';');"
        + " } catch (x) { return 'ERROR|' + x; } })();");
    woParts = split(woText, "|");
    if (woParts.length < 2) exit("Mitochondrial morphology 3D: measuring each mitochondrion failed, the script did not run.");
    if (woParts[0] != "OK") exit("Mitochondrial morphology 3D: measuring each mitochondrion failed: " + woParts[1]);
    if (woParts.length < 3) exit("Mitochondrial morphology 3D: measuring each mitochondrion failed: " + woText);
    woStray = parseInt(woParts[1]);
    if (woStray > 0) Mt3ObjectStray = Mt3ObjectStray + woStray;
    woN = parseInt(woParts[2]);
    if (woN == 0) return;
    woRows = split(woParts[3], ";");
    woLabel = MakeLabel(MITO_CHANNEL, 1, CleanName);
    woSafe = CsvText(woLabel);
    woIdx = Mt3ObjectIndexes();
    for (wo = 0; wo < woRows.length; wo++) {
        woF = split(woRows[wo], ",");
        Mt3PartClear(3);
        P3Empty[3] = 0;
        P3Fp[3] = Mt3FpUm2[woRow];
        P3Vox[3] = parseInt(woF[1]);
        P3Obj[3] = 1;
        woFirst = parseInt(woF[2]);
        woLast = parseInt(woF[3]);
        P3Depth[3] = (woLast - woFirst + 1) * woPd;
        P3DRatio[3] = NaN;
        P3Touch[3] = 0;
        if (woFirst == 1) P3Touch[3] = 1;
        if (woLast == woZ) P3Touch[3] = 1;
        P3Ends[3] = parseInt(woF[4]);
        P3Branch[3] = parseFloat(woF[5]);
        P3Len[3] = parseFloat(woF[6]);
        P3Junc[3] = parseInt(woF[7]);
        P3Width[3] = parseFloat(woF[8]);
        //A mitochondrion whose mask leaves no skeleton: its skeleton's readouts NA (Mt3MeasureValues)
        Mt3ObjectNoSkel = parseInt(woF[10]);
        woVals = Mt3MeasureValues(3);
        Mt3ObjectNoSkel = 0;
        if (P3Touch[3] == 1) {
            if (Mt3EdgeBlank == 1) {
                for (wob = 0; wob < woVals.length; wob++) {
                    wobName = MeasCol[wob];
                    if (wobName != "QC_Touches_Stack_End_3D") woVals[wob] = "NA";
                }
            }
        }
        woLine = woSafe + "," + woF[0];
        if (MeasureMask != "") woLine = woLine + "," + woF[9];
        for (woi = 0; woi < woIdx.length; woi++) {
            woV = woVals[woIdx[woi]];
            woLine = woLine + "," + woV;
        }
        ExtraFileRow(Mt3ObjectPath, woLine);
        Mt3ObjectRows++;
    }
}
/* The background of each channel, by ORIGINAL channel - 1, into Bg3D and
 * BgW3D. THE FIELD'S (the selection-only rule): the field
 * background of the z stack the selection was cut from, as Cell separation
 * records it on every kept stack (RecordStackBackground), the most common raw
 * value outside every outline of the field and a 4 um margin round them,
 * every plane pooled, by the 2D field background's rule (0 and the top value
 * left out, a dimmer peak taking over), and its noise width, the left
 * half-width at exp(-0.5): FluoroMAP.Background.Stack.Channel<N> and
 * FluoroMAP.Background.Stack.Width.Channel<N>, read when
 * FluoroMAP.Background.Stack.Method is present, and Bg3DSource reads "field".
 * Nothing outside the outline is read. A value that does not read, or one of
 * 3 or below (background-subtracted data, the column reading's own limit),
 * stays NaN, and so does its width; a width under 1 reads as 1. BgSub3D is
 * what a readout subtracts: the field's value whatever its size, as the 2D
 * programs subtract theirs. The limit is the cutoffs', whose noise width
 * means nothing that near 0, and one dark channel would otherwise keep the
 * background on every other.
 *
 * A SELECTION CUT BEFORE THAT STAMP keeps the column
 * reading it was measured with, outside the outline through every plane: the
 * stamp Cell separation wrote then (FluoroMAP.Background3D.Channel<N>,
 * "<mode>,<width>", Bg3DSource "stamped"), or with none and nothing padded the
 * same statistic measured here ("measured"). One padded outside its outline
 * (FluoroMAP.Column.Pad) with no stamp has no outside left to measure: it
 * reads "none" and stays NaN. NaN where it cannot be read: under 1000 voxels
 * outside, over half of them 0, or a mode of 3 or below. Each such selection
 * is counted once, by its name (Bg3DOldN, Bg3DOldNames, the first twelve), for
 * the note of the routines that use the background (Background3DOldNote).
 * The run goes on: an older set stays measurable.
 */
function Read3DBackground() {
	Bg3D = newArray(ChannelsDetected);
	BgSub3D = newArray(ChannelsDetected);
	BgW3D = newArray(ChannelsDetected);
	for (r3 = 0; r3 < ChannelsDetected; r3++) {
		Bg3D[r3] = NaN;
		BgSub3D[r3] = NaN;
		BgW3D[r3] = NaN;
	}
	r3Field = Property.get("FluoroMAP.Background.Stack.Method");
	if (r3Field != "") {
		Bg3DSource = "field";
		for (r3 = 1; r3 <= ChannelsDetected; r3++) {
			r3Val = Property.get("FluoroMAP.Background.Stack.Channel" + d2s(r3, 0));
			r3Wid = Property.get("FluoroMAP.Background.Stack.Width.Channel" + d2s(r3, 0));
			r3FBg = parseFloat(r3Val);
			r3FW = parseFloat(r3Wid);
			if (isNaN(r3FBg)) continue;
			BgSub3D[r3 - 1] = r3FBg;
			if (isNaN(r3FW)) continue;
			if (r3FBg <= 3) continue;
			Bg3D[r3 - 1] = r3FBg;
			BgW3D[r3 - 1] = maxOf(1, r3FW);
		}
		return;
	}
	//Cut before the field's stamp: counted once by name, for the routines' notes
	r3Name = "|" + CleanName + "|";
	if (indexOf(Bg3DOldSeen, r3Name) < 0) {
		Bg3DOldSeen = Bg3DOldSeen + CleanName + "|";
		if (Bg3DOldN < 12) {
			if (Bg3DOldNames == "") Bg3DOldNames = "" + CleanName;
			else Bg3DOldNames = Bg3DOldNames + "\n" + CleanName;
		}
		if (Bg3DOldN == 12) Bg3DOldNames = Bg3DOldNames + "\n...and more";
		Bg3DOldN++;
	}
	r3Any = 0;
	for (r3 = 1; r3 <= ChannelsDetected; r3++) {
		r3Val = Property.get("FluoroMAP.Background3D.Channel" + d2s(r3, 0));
		if (r3Val == "") continue;
		r3Pair = split(r3Val, ",");
		if (r3Pair.length != 2) continue;
		Bg3D[r3 - 1] = parseFloat(r3Pair[0]);
		BgSub3D[r3 - 1] = Bg3D[r3 - 1];
		BgW3D[r3 - 1] = parseFloat(r3Pair[1]);
		r3Any++;
	}
	Bg3DSource = "stamped";
	if (r3Any > 0) return;
	Bg3DSource = "none";
	r3Pad = Property.get("FluoroMAP.Column.Pad");
	if (r3Pad != "") return;
	Bg3DSource = "measured";
	getDimensions(r3W, r3H, r3C, r3Z, r3T);
	/* Value-indexed at either depth: 65536 bins at 16-bit, 256 at 8-bit. At
	 * 8-bit any other count drops the selection and bins value v near v x 255
	 * [rulebook, getHistogram], so no 8-bit selection's background was read here.
	 * Cell separation's column stamp took the same two.
	 */
	r3Bins = 65536;
	if (bitDepth() == 8) r3Bins = 256;
	for (r3 = 1; r3 <= ChannelsDetected; r3++) {
		if (ChannelUsed[r3 - 1] != 1) continue;
		r3Slot = ActualChannel(r3);
		selectImage("Original Image");
		Overlay.activateSelection(0);
		run("Make Inverse");
		r3Counts = newArray(65536);
		r3N = 0;
		r3Top = 0;
		for (r3z = 1; r3z <= r3Z; r3z++) {
			Stack.setPosition(r3Slot, r3z, 1);
			getRawStatistics(r3n, r3Mean, r3Min, r3Max);
			getHistogram(r3hv, r3hc, r3Bins);
			for (r3v = 0; r3v <= r3Max; r3v++) r3Counts[r3v] = r3Counts[r3v] + r3hc[r3v];
			r3N = r3N + r3n;
			if (r3Max > r3Top) r3Top = r3Max;
		}
		run("Select None");
		Stack.setPosition(1, 1, 1);
		if (r3N < 1000) continue;
		if (r3Counts[0] > 0.5 * r3N) continue;
		r3Bg = 1;
		for (r3v = 1; r3v < r3Top; r3v++) {
			if (r3Counts[r3v] > r3Counts[r3Bg]) r3Bg = r3v;
		}
		if (r3Bg <= 3) continue;
		r3Lim = r3Counts[r3Bg] * exp(-0.5);
		r3X = r3Bg;
		while (r3X > 1) {
			if (r3Counts[r3X] < r3Lim) break;
			r3X--;
		}
		Bg3D[r3 - 1] = r3Bg;
		BgSub3D[r3 - 1] = r3Bg;
		BgW3D[r3 - 1] = maxOf(1, r3Bg - r3X);
	}
}

function IsMicronUnit(u) {
    if (u == "micron")  return true;
    if (u == "microns") return true;
    if (u == "um")      return true;
    if (u == fromCharCode(181) + "m") return true;
    return false;
}

/* Find Connected Regions (VIB), compiled: the labels the command gives, from
 * Shared scripts/Objects 3D.groovy through Objects3DCall, with no window. The
 * command's class makes a pass over every voxel of the stack after each region
 * it finds, so a labelling took 0.5-3 s on a 3D selection; this floods each
 * region once, in milliseconds. The menu command also opens a
 * Cancel window on every call unless ImageJ is headless.
 * The labels are the command's, read from its class's bytecode and equal voxel
 * for voxel on real cells: srcTitle's voxels over 100 (a 0/255
 * mask), 26-connected when diagonal is 1, regions under minPoints voxels
 * dropped, the rest numbered 1..N in raster order of their first voxel into a
 * 16-bit stack with srcTitle's calibration, titled outTitle and left current
 * (all 0 when no region is kept, as the command leaves it). Returns the
 * highest label, 0 for none. The plain-text form is
 * run("Find Connected Regions", "[allow_diagonal ]display_one_image
 * regions_for_values_over=100 minimum_number_of_points=<n> stop_after=-1").
 */
function LabelRegions3D(srcTitle, outTitle, diagonal, minPoints) {
	selectImage(srcTitle);
	lrId = getImageID();
	lrOut = Objects3DCall("label|" + d2s(lrId, 0) + "|" + d2s(diagonal, 0) + "|" + d2s(minPoints, 0) + "|" + outTitle);
	lrParts = split(lrOut, "|");
	/* The labels are 16-bit and wrap: object 65536 would read 0 and vanish, and
	 * 65537 would join label 1. The helper's answer holds the true count
	 */
	lrCount = parseInt(lrParts[2]);
	if (lrCount > 65535) exit("This selection has " + RecordCount(lrCount, "separate object", "separate objects") + " in 3D:\n" + CleanName + "\n \n"
		+ "Only 65535 can be numbered, so the run stopped.\n"
		+ "This many objects are usually noise, so check the settings.");
	selectImage(parseInt(lrParts[1]));
	Stack.getStatistics(lrN, lrMean, lrMin, lrMax);
	return lrMax;
}

/* One command to the compiled 3D objects helper (Shared scripts/Objects
 * 3D.groovy: label, gate, grow, cavities, as its header gives them), its answer
 * returned as the helper gives it. An answer that does not start OK| stops
 * the macro: a mask left unlabelled or ungated would still measure.
 */
function Objects3DCall(ocArgs) {
	Objects3DLoad();
	//Assigned: a bare call() prints what it returns to the Log
	ocOld = call("java.lang.System.setProperty", "fluoromap.objects3d.args", ocArgs);
	ocOut = call("ij.IJ.getProperty", "fluoromap.objects3d.obj");
	if (!startsWith(ocOut, "OK|")) exit("The 3D objects helper failed:\n" + ocArgs + "\n" + ocOut);
	return ocOut;
}

/* The 3D objects helper, Shared scripts/Objects 3D.groovy, from FluoroMAP's
 * compiled helpers (CompiledLoad), kept in ImageJ's property store, where
 * Objects3DCall's call() reaches it (0.05 ms a call, against 100-440 ms for an
 * eval).
 *
 * A harness whose argument is not the root sets Objects3DRoot (the routines
 * never do), and then the file is compiled from that root once per ImageJ
 * session, keyed on its path, size and modification time: the one run-time
 * compile left. The jar's classes are byte for byte that compile's.
 */
function Objects3DLoad() {
	if (Objects3DRoot == "") {
		CompiledLoad("Objects 3D.groovy", "FluoroMapObjects3D", "objects3d", "3D labeling");
		return;
	}
	olRoot = replace(Objects3DRoot, "\\\\", "/");
	if (!endsWith(olRoot, "/")) olRoot = olRoot + "/";
	olPath = olRoot + "Shared scripts/Objects 3D.groovy";
	if (!File.exists(olPath)) exit("The 3D labeling is missing:\n" + olPath);
	olKey = olPath + " " + d2s(File.length(olPath), 0) + " " + File.lastModified(olPath);
	olHave = call("ij.IJ.getProperty", "fluoromap.objects3d.key");
	if (olHave == olKey) return;
	showStatus("Compiling the 3D labeling");
	olOld = call("java.lang.System.setProperty", "fluoromap.objects3d.path", olPath);
	olOld = call("java.lang.System.setProperty", "fluoromap.objects3d.want", olKey);
	olCode = "var r;\n"
		+ "try {\n"
		+ "  var p = String(Packages.java.lang.System.getProperty('fluoromap.objects3d.path'));\n"
		+ "  var k = String(Packages.java.lang.System.getProperty('fluoromap.objects3d.want'));\n"
		+ "  var src = String(new Packages.java.lang.String(Packages.java.nio.file.Files.readAllBytes(new Packages.java.io.File(p).toPath()), 'UTF-8'));\n"
		+ "  var cls = new Packages.groovy.lang.GroovyClassLoader(Packages.ij.IJ.getClassLoader()).parseClass(src);\n"
		+ "  Packages.ij.IJ.setProperty('fluoromap.objects3d.obj', cls.newInstance());\n"
		+ "  Packages.ij.IJ.setProperty('fluoromap.objects3d.key', k);\n"
		+ "  r = 'OK';\n"
		+ "} catch (e) { r = 'ERROR|' + e; }\n"
		+ "r;";
	olOut = eval("script", olCode);
	showStatus("");
	if (olOut != "OK") exit("The 3D labeling could not be loaded:\n" + olPath + "\n \n" + olOut);
}
/* The end-of-run note for the selections Read3DBackground read on the column,
 * cut before Segmentation recorded their z stack's field background
 * (kept and said, never stopped): how many, what it costs, and the
 * first twelve by name. "" when there were none. The settings say the count.
 */
function Background3DOldNote() {
	if (Bg3DOldN == 0) return "";
	b3oNote = "" + RecordCount(Bg3DOldN, "selection was", "selections were") + " saved before Segmentation recorded the field background of a z stack.\n"
		+ "The background there was taken from the selection's own box outside the outline,\n"
		+ "where a neighboring cell can raise it. Run Segmentation again to record it:\n" + Bg3DOldNames;
	return b3oNote;
}
/* The columns, in file order: name, the box's label, the heading opening
 * before it, ticked or not. Every name ends in _3D, so a 2D and a 3D results
 * file join in the app with no name colliding. Every one is a box, and none
 * ticked is refused (Mt3MeasuresDialog), each with its descriptor beside it,
 * which starts with the column's name. The first is never NA: every measured
 * selection has a footprint.
 *
 * TICKED TO START WITH, THE 2D ROUTINE'S HEADLINE READOUTS WHERE THEY MEASURE
 * SOMETHING REAL IN 3D: the volume per selection area,
 * the mean branch length and the width in the plane; and the flag for
 * mitochondria the stack may have cut off, QC_Touches_Stack_End_3D (the
 * block's StackEndRow), which every 3D routine with an object's size opens
 * ticked. The branches' aspect
 * ratio and tortuosity and the objects' solidity are not written: on an
 * object stretched in z by the blur they measure the microscope, as the
 * aspect ratio and form factor would.
 * THE ORDER HERE IS THE ORDER OF Mt3MeasureValues.
 */
function Mt3BuildMeasures() {
    bmSq = "um" + fromCharCode(178);
    bmCu = "um" + fromCharCode(179);
    MeasCol = newArray(0);
    MeasLabel = newArray(0);
    MeasHead = newArray(0);
    MeasOn = newArray(0);
    MeasText = newArray(0);
    /* EACH DESCRIPTOR (the 2D routine's form): the
     * column's name, what it means in plain words, then how it is measured,
     * with no closing period. The hot pixels' says why it has no In mask or
     * Outside mask.
     */
    Mt3AddMeasure("Mito_Volume_per_Selection_Area_3D", "Mito volume per selection area (" + bmCu + "/" + bmSq + ")", "Headline readouts", 1,
        "Mito_Volume_per_Selection_Area_3D: Mitochondrial content of the cell. The mask's volume divided by the selection's area, about 3 times too large in z, so compare it only within one experiment");
    Mt3AddMeasure("Mean_Branch_Length_um_3D", "Mean branch length (um)", "", 1,
        "Mean_Branch_Length_um_3D: How far mitochondria run between ends and branch points. The 3D skeleton's length divided by its number of branches");
    Mt3AddMeasure("Mito_Width_um_3D", "Mito width in the plane (um)", "", 1,
        "Mito_Width_um_3D: Mitochondrial thickness. Twice the distance from the skeleton to the mask's edge in each plane, averaged along the skeleton");
    Mt3AddMeasure("Mito_Length_per_Selection_Area_3D", "Skeleton length per selection area (um/" + bmSq + ")", "Network", 0,
        "Mito_Length_per_Selection_Area_3D: How much mitochondrial network the cell has. The 3D skeleton's length per " + bmSq + " of the selection");
    Mt3AddMeasure("Junctions_per_Mito_Length_3D", "Junctions per um of skeleton", "", 0,
        "Junctions_per_Mito_Length_3D: How branched the network is. Branch points per um of skeleton");
    Mt3AddMeasure("Ends_per_Mito_Length_3D", "Free ends per um of network", "", 0,
        "Ends_per_Mito_Length_3D: How fragmented the mitochondria are. Free ends per um of network");
    Mt3AddMeasure("Mito_Count_3D", "Mito count", "Object count", 0,
        "Mito_Count_3D: How many separate pieces. The mask is cut at the narrow contacts between mitochondria, so a dense network is counted as separate tubes");
    Mt3AddMeasure("Mito_Count_per_100_um2_Selection_Area_3D", "Mito count per 100 " + bmSq + " of selection", "", 0,
        "Mito_Count_per_100_um2_Selection_Area_3D: How many separate pieces, per 100 " + bmSq + " of cell. The Mito count divided by the selection's area");
    Mt3AddMeasure("Selection_Area_um2_3D", "Selection area (" + bmSq + ")", "Totals and counts", 0,
        "Selection_Area_um2_3D: Area of the selection's outline");
    Mt3AddMeasure("Mito_Volume_um3_3D", "Mito volume (" + bmCu + ")", "", 0,
        "Mito_Volume_um3_3D: Total volume of mitochondria. The mask's volume, about 3 times too large in z");
    Mt3AddMeasure("Mito_Length_um_3D", "Skeleton length (um)", "", 0,
        "Mito_Length_um_3D: Total length of mitochondria, along the 3D skeleton");
    Mt3AddMeasure("N_Ends_3D", "Free ends", "", 0,
        "N_Ends_3D: Number of free ends");
    Mt3AddMeasure("N_Junctions_3D", "Junctions", "", 0,
        "N_Junctions_3D: Number of branch points");
    Mt3AddMeasure("N_Branches_3D", "Branches", "", 0,
        "N_Branches_3D: Number of branches");
    Mt3AddMeasure("Mito_Depth_um_3D", "Depth the mask spans (um)", "Quality control", 0,
        "Mito_Depth_um_3D: How deep the mitochondria reach. The depth from the first plane the mask reaches to the last");
    Mt3AddMeasure("Depth_Brightness_3D", "Brightest mito voxels, upper half divided by lower half", "", 0,
        "Depth_Brightness_3D: Whether brightness changes with depth. The brightest mito voxels in the upper half of the mask's depth divided by those in the lower half, far from 1 when brightness changes");
    Mt3AddMeasure("QC_Touches_Stack_End_3D", "Mask reaches the first or last plane (1 = yes)", "", 1,
        "QC_Touches_Stack_End_3D: Whether the stack may cut mitochondria off. 1 when the mask reaches the first or last plane");
    Mt3AddMeasure("QC_Hot_Pixels_3D", "Camera hot pixels repaired", "", 0,
        "QC_Hot_Pixels_3D: Camera hot pixels repaired in the selection. They are repaired over the whole selection before anything is found, so there is no value inside or outside a mask");
}

/* One readout of the catalogue. amOn 1 opens it ticked: its Total box, and
 * with a mask in use (MeasureMask) its In mask and Outside mask boxes too, as
 * Intensity opens its readouts. MeasOn holds each readout's three boxes as
 * the block's readout rows answer them, "1,0,0" (Total, In mask, Outside
 * mask). The hot pixels have no mask boxes (Mt3MeasureValues).
 */
function Mt3AddMeasure(amCol, amLabel, amHead, amOn, amText) {
    amTicks = "0,0,0";
    if (amOn == 1) {
        amTicks = "1,0,0";
        if (MeasureMask != "") {
            if (amCol != MT3_TOTAL_ONLY) amTicks = "1,1,1";
        }
    }
    MeasCol = Array.concat(MeasCol, amCol);
    MeasLabel = Array.concat(MeasLabel, amLabel);
    MeasHead = Array.concat(MeasHead, amHead);
    MeasOn = Array.concat(MeasOn, amTicks);
    MeasText = Array.concat(MeasText, amText);
}

//Each readout's In mask and Outside mask boxes cleared, its Total kept
function Mt3DropMaskParts() {
    for (mdp = 0; mdp < MeasOn.length; mdp++) {
        mdpA = ReadoutPart(MeasOn[mdp], 0);
        MeasOn[mdp] = d2s(mdpA, 0) + ",0,0";
    }
}

//The hot pixels' mask boxes cleared, its Total kept: it has no region of its own
function Mt3TotalOnlyParts() {
    for (tpo = 0; tpo < MeasCol.length; tpo++) {
        tpoName = MeasCol[tpo];
        if (tpoName != MT3_TOTAL_ONLY) continue;
        tpoA = ReadoutPart(MeasOn[tpo], 0);
        MeasOn[tpo] = d2s(tpoA, 0) + ",0,0";
    }
}

/* Every measurement of the selection just measured (row 0), one per catalogue
 * entry and in its order, as strings; NA wherever a ratio is undefined, never
 * 0, which would read as biology. mvP is the part: 0 the whole selection, 1
 * inside the mask, 2 outside it (Mt3RegionsStart's parts). A region with no
 * voxels has its area 0 and NA for the rest. The hot pixels are the whole
 * selection's alone: they are repaired before anything is found, over all of
 * it, so a region has none of its own (its boxes are greyed, Mt3MeasuresDialog).
 * NO SKELETON: a mask that leaves no skeleton
 * (Mt3NoSkeleton, Mt3Measure), in every part, or a mitochondrion of the
 * per-object file in a piece left with none (Mt3ObjectNoSkel, Mt3WriteObjects),
 * has the skeleton's nine readouts NA, never the 0 that would read as biology:
 * the mean branch length, width, length per area, junctions and ends per
 * length, length, ends, junctions and branches. The volume, count, area,
 * depth, flag and hot pixels are measured as ever.
 */
function Mt3MeasureValues(mvP) {
    mvFp = Mt3FpUm2[0];
    mvVox = Mt3MitoVox;
    mvLen = Mt3LenUm;
    mvBr = Mt3Branches;
    mvJu = Mt3Junctions;
    mvEn = Mt3EndsN;
    mvW = Mt3WidthUm;
    mvObj = Mt3NObjects;
    mvDe = Mt3DepthUm;
    mvDr = Mt3DepthRatio;
    mvTo = Mt3Touch;
    mvHot = d2s(Mt3HotN[0], 0);
    if (mvP > 0) {
        if (P3Empty[mvP] == 1) {
            mvNone = newArray(MeasCol.length);
            for (mvi = 0; mvi < MeasCol.length; mvi++) {
                mvNone[mvi] = "NA";
                mvName = MeasCol[mvi];
                if (mvName == "Selection_Area_um2_3D") mvNone[mvi] = d2s(0, 4);
            }
            return mvNone;
        }
        mvFp = P3Fp[mvP];
        mvVox = P3Vox[mvP];
        mvLen = P3Len[mvP];
        mvBr = P3Branch[mvP];
        mvJu = P3Junc[mvP];
        mvEn = P3Ends[mvP];
        mvW = P3Width[mvP];
        mvObj = P3Obj[mvP];
        mvDe = P3Depth[mvP];
        mvDr = P3DRatio[mvP];
        mvTo = P3Touch[mvP];
        mvHot = "NA";
    }
    mvVol = mvVox * Mt3VoxUm3;
    v1 = "NA";  if (mvFp > 0) v1 = d2s(mvVol / mvFp, 5);
    //The mean branch: the skeleton's length over its branches, Analyze Skeleton's
    vBl = "NA"; if (mvBr > 0) vBl = d2s(mvLen / mvBr, 5);
    v2 = "NA";  if (mvFp > 0) v2 = d2s(mvLen / mvFp, 5);
    v3 = "NA";  if (mvLen > 0) v3 = d2s(mvEn / mvLen, 5);
    v4 = "NA";  if (mvLen > 0) v4 = d2s(mvJu / mvLen, 5);
    v5 = "NA";  if (!isNaN(mvW)) v5 = d2s(mvW, 4);
    v7 = "NA";  if (mvFp > 0) v7 = d2s(100 * mvObj / mvFp, 4);
    v15 = "NA"; if (!isNaN(mvDr)) v15 = d2s(mvDr, 4);
    //A region's branches are shares: one its edge crosses counts by the part inside
    vNb = d2s(mvBr, 0);
    if (mvP > 0) vNb = d2s(mvBr, 3);
    vLe = d2s(mvLen, 4);
    vEn = d2s(mvEn, 0);
    vJu = d2s(mvJu, 0);
    mvNoSk = Mt3NoSkeleton;
    if (mvP == 3) {
        if (Mt3ObjectNoSkel == 1) mvNoSk = 1;
    }
    if (mvNoSk == 1) {
        vBl = "NA";
        v5 = "NA";
        v2 = "NA";
        v4 = "NA";
        v3 = "NA";
        vLe = "NA";
        vEn = "NA";
        vJu = "NA";
        vNb = "NA";
    }
    mvAll = newArray(v1, vBl, v5,
        v2, v4, v3,
        d2s(mvObj, 0), v7,
        d2s(mvFp, 4), d2s(mvVol, 4), vLe,
        vEn, vJu, vNb,
        d2s(mvDe, 3), v15, d2s(mvTo, 0), mvHot);
    return mvAll;
}

function Mt3FlushRows() {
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

/* Why a repeat cannot measure channel m3wCh, analysis 1's, on these
 * selections, in words for the run's stop; "" when they carry it (ChannelUsed,
 * from SurveyChannels).
 */
function Mt3RepeatChannelWhy(m3wCh) {
    m3wHave = 0;
    if (m3wCh >= 1) {
        if (m3wCh <= ChannelsDetected) {
            if (ChannelUsed[m3wCh - 1] == 1) m3wHave = 1;
        }
    }
    if (m3wHave == 1) return "";
    m3wHas = ChannelSignatureText(ChannelSignature);
    m3wOut = "Repeat analysis: the first analysis found the mitochondria on Channel " + d2s(m3wCh, 0) + ",\n"
        + "and these selections do not have it. They have " + m3wHas + ".\n \n"
        + "A repeat measures the same channels as the first analysis.";
    return m3wOut;
}

//Every line goes through here: the first clears the Log, and while the
//progress readout owns it lines are held back (Mito morphology's LogLine)
function Mt3LogLine(llText) {
    if (LogDeferred) {
        LogBuffer = LogBuffer + llText + "\n";
        return;
    }
    if (!LogStarted) {
        print("\\Clear");
        LogStarted = true;
    }
    print(llText);
}

function Mt3SkipCell(skReason) {
    SkipCount = SkipCount + 1;
    if (SkipNames != "") SkipNames = SkipNames + "\n";
    SkipNames = SkipNames + "   " + CleanName + " - " + skReason;
}

function Mt3FlushLog() {
    if (LogBuffer == "") return;
    flLines = split(LogBuffer, "\n");
    for (fl = 0; fl < flLines.length; fl++) {
        if (flLines[fl] != "") print(flLines[fl]);
    }
    LogBuffer = "";
    LogStarted = true;
}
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

/* Nellie3D.Measures read back into MeasOn: each entry a column of the catalogue,
 * alone for its Total box or with ":a,b,c" for its three. A column this
 * version does not write stops the run, named; lenient (nrmLenient 1), it is
 * left out. Without a mask in use the mask boxes read 0. Returns how many
 * readouts it ticked.
 */
function Nellie3RepeatReadMeasures(nrmText, nrmLenient) {
    for (nrm = 0; nrm < MeasOn.length; nrm++) MeasOn[nrm] = "0,0,0";
    nrmAny = 0;
    nrmNames = split(nrmText, ";");
    for (nrm = 0; nrm < nrmNames.length; nrm++) {
        nrmEntry = nrmNames[nrm];
        if (nrmEntry == "") continue;
        nrmName = nrmEntry;
        nrmTicks = "1,0,0";
        nrmColon = indexOf(nrmEntry, ":");
        if (nrmColon >= 0) {
            nrmName = substring(nrmEntry, 0, nrmColon);
            nrmTicks = substring(nrmEntry, nrmColon + 1);
        }
        nrmAt = -1;
        for (nrmJ = 0; nrmJ < MeasCol.length; nrmJ++) {
            if (MeasCol[nrmJ] == nrmName) nrmAt = nrmJ;
        }
        if (nrmAt < 0) {
            if (nrmLenient == 1) continue;
            exit("Repeat analysis: the first analysis saved the column " + NELLIE_PREFIX + nrmName + ",\n"
                + "which this version of Mitochondrial morphology 3D (Nellie) does not.");
        }
        nrmA = ReadoutPart(nrmTicks, 0);
        nrmB = ReadoutPart(nrmTicks, 1);
        nrmC = ReadoutPart(nrmTicks, 2);
        if (MeasureMask == "") {
            nrmB = 0;
            nrmC = 0;
        }
        MeasOn[nrmAt] = d2s(nrmA, 0) + "," + d2s(nrmB, 0) + "," + d2s(nrmC, 0);
        if (nrmA + nrmB + nrmC > 0) nrmAny++;
    }
    return nrmAny;
}

/* Mitochondrial morphology 3D's catalogue (Mt3BuildMeasures, hand-copied),
 * each descriptor led by the column's name as written here, prefixed. Its
 * column names stay unprefixed in MeasCol, which the copied functions read.
 * The hot pixels' readout says what it is here: Nellie runs on the channel as
 * acquired, so none is repaired and it is always 0.
 */
function BuildNellie3Measures() {
    Mt3BuildMeasures();
    for (bn3 = 0; bn3 < MeasText.length; bn3++) {
        bn3Name = MeasCol[bn3];
        if (bn3Name == MT3_TOTAL_ONLY) {
            MeasLabel[bn3] = "Camera hot pixels repaired (always 0)";
            MeasText[bn3] = NELLIE_PREFIX + bn3Name + ": Always 0. Nellie runs on the channel as acquired, so no camera hot pixel is repaired";
        } else {
            MeasText[bn3] = NELLIE_PREFIX + MeasText[bn3];
        }
    }
}

/* Nellie installed when it is not, then its worker started: the 2D routine's
 * NelliePrepare, its lines through this routine's Log (Mt3LogLine)
 */
function Nellie3Prepare() {
    npRoot = NellieRoot();
    npStatus = NellieCall("status|" + npRoot);
    NellieInstalled = "already installed";
    if (startsWith(npStatus, "OK|install|")) {
        npMb = substring(npStatus, lengthOf("OK|install|"));
        Mt3LogLine("Installing Nellie, about " + npMb + " MB to download once. This takes a minute or two.");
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
        Mt3LogLine("Nellie installed.");
    }
    showStatus("Starting Nellie");
    npStart = NellieCall("start|" + npRoot);
    NellieVersions = substring(npStart, 3);
}

/* Mitochondrial morphology 3D's Mt3Prepare for row 0, without the hot-pixel
 * guard and the voxels at the maximum, which are its own segmentation's: the
 * channel through every plane (Mt3Raw_r0), the outline on every plane
 * (Mt3Cell_r0) and the footprint's area. False when there is no outline.
 */
function Nellie3PrepareRow() {
    selectImage("Original Image");
    prHas = SelectionROI();
    if (!prHas) {
        Mt3SkipCell("no outline (overlay entry 0 is missing)");
        return false;
    }
    getDimensions(prW, prH, prC, prZ, prT);
    prSlice = ActualChannel(MITO_CHANNEL);
    run("Select None");
    Nellie3CloseRow();
    run("Duplicate...", "title=Mt3Raw_r0 duplicate channels=" + prSlice);
    selectImage("Original Image");
    SelectionROI();
    selectImage("Mt3Raw_r0");
    run("Restore Selection");
    Mt3FpUm2[0] = getValue("Area");
    newImage("Mt3Cell_r0", "8-bit black", prW, prH, prZ);
    run("Restore Selection");
    setColor(255);
    for (prz = 1; prz <= prZ; prz++) {
        setSlice(prz);
        fill();
    }
    run("Select None");
    selectImage("Original Image");
    run("Select None");
    Mt3HotN[0] = 0;
    return true;
}

//Row 0's working stacks closed
function Nellie3CloseRow() {
    close("Mt3Raw_r0");
    close("Mt3Cell_r0");
    close("Mt3Norm_r0");
    close("Mt3Gated_r0");
    close("Mt3Objects_r0");
    Mt3NormKey[0] = "";
}


// ============================================================================
//  Mitochondrial morphology T's and Mitochondrial morphology T (Nellie)'s
//  frame bookkeeping, hand-copied byte for byte (verify.sh's hand_copies and
//  shared_names)
// ============================================================================

//A frame of the series open now that could not be measured, counted with its first reason
function MitoTFrameFailed(ffT, ffWhy) {
    MTFramesFailed++;
    if (MTFailWhy == "") MTFailWhy = ffWhy;
    if (MTFailList != "") MTFailList = MTFailList + ", ";
    MTFailList = MTFailList + d2s(ffT, 0);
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

/* A motility readout's column stem: its name, per frame in Frame numbers only
 * (_per_s made _per_frame), since Nellie then tracks as if 1 s apart
 */
function NellieTMotilityStem(msK) {
    msOut = MotCol[msK];
    if (FrameOrderOnly == 1) msOut = replace(msOut, "_per_s", "_per_frame");
    return msOut;
}

//Motility readout mrM of the series open now on every frame, NaN where a frame has none
function NellieTMotionOf(mrM) {
    mrOut = newArray(MTFrameCount);
    for (mr = 0; mr < MTFrameCount; mr++) mrOut[mr] = NTMotion[mrM * MTFrameCount + mr];
    return mrOut;
}

//Frame nmT of the series open now has no motility: it was not measured
function NellieTNoMotion(nmT) {
    for (nm = 0; nm < MotCol.length; nm++) NTMotion[nm * MTFrameCount + nmT - 1] = NaN;
}

//Why a series' fade was not fitted, in words: the block's BleachFactorWords, and -4 its own
function NellieTFadeWords(fwState) {
    if (fwState == -4) return "Not fitted - the series has no field background on each frame to subtract";
    fwOut = BleachFactorWords(fwState);
    return fwOut;
}


// =====================================================================
//     The 4D reader (F2): Timecourse 3D Selections/, the memory each
//     selection needs, and one frame as a 3D selection. Hand-copied
//     byte-identical, with their comment heads, into every Z-stacks +
//     T-series program (verify.sh's four_d_reader)
// =====================================================================

/* THE WALK of Timecourse 3D Selections/, one folder per condition of the
 * results root (ResultsPath), as Timecourse's BuildTimecourseFileList walks
 * Timecourse Selections/: each selection's box through every plane and frame
 * of its field's prepared z stack (SaveKeptSeries, both macro 3s), named as
 * its 2D time series, so its Label is the same in both and the two results
 * files join in the app. PathList, NameList, CondList and SeriesList as
 * BuildTimecourseFileList builds them (SeriesList the boundary record's
 * Series, for ClassifySeries).
 *
 * EVERY FILE'S DIMENSIONS ARE READ FROM ITS HEADER before anything is opened
 * (Read4DHeaders), and the memory it needs set against what this ImageJ can
 * use (Need4DBytes, Memory4DFree). A selection that cannot fit is left out of
 * PathList, so no reader ever opens it, counted and named (Big4DN,
 * Big4DNames, Big4DNote: warn, never stop); one whose header does not read is
 * left out the same way (Unread4DN). Into Dim4DW, Dim4DH, Dim4DC, Dim4DZ,
 * Dim4DT and Dim4DB (bytes a voxel), Dim4DInterval and Dim4DTimeUnit (the
 * header's frame interval and its unit), each selection's need (Need4D), the
 * largest (Memory4DLargest) and what ImageJ can use (Memory4DAvail);
 * Found4DN counts every file found. The block's SurveyChannels reads the
 * first one kept: it reads slice labels at z=1 t=1. Empty when there are none;
 * the caller says so.
 */
function Build4DFileList() {
	PathList = newArray(0);
	NameList = newArray(0);
	CondList = newArray(0);
	SeriesList = newArray(0);
	Dim4DW = newArray(0);
	Dim4DH = newArray(0);
	Dim4DC = newArray(0);
	Dim4DZ = newArray(0);
	Dim4DT = newArray(0);
	Dim4DB = newArray(0);
	Dim4DInterval = newArray(0);
	Dim4DTimeUnit = newArray(0);
	Need4D = newArray(0);
	Found4DN = 0;
	Big4DN = 0;
	Big4DNames = "";
	Unread4DN = 0;
	Unread4DNames = "";
	Memory4DLargest = 0;
	b4Paths = newArray(0);
	b4Names = newArray(0);
	b4Conds = newArray(0);
	b4Series = newArray(0);
	b4Folders = CleanFileList(ResultsPath);
	for (b4 = 0; b4 < b4Folders.length; b4++) {
		if (!endsWith(b4Folders[b4], "/")) continue;
		b4Skip = IsReservedFolder(b4Folders[b4]);
		if (b4Skip) continue;
		b4Source = ResultsPath + b4Folders[b4] + "Timecourse 3D Selections/";
		b4Has = FolderHasSelections(b4Source);
		if (!b4Has) continue;
		b4Cond = replace(b4Folders[b4], "/", "");
		b4Files = CleanFileList(b4Source);
		for (b4k = 0; b4k < b4Files.length; b4k++) {
			b4Is = IsSelectionFile(b4Files[b4k]);
			if (!b4Is) continue;
			b4Base = substring(b4Files[b4k], 0, lengthOf(b4Files[b4k]) - 4);
			//The boundary record names a series by the TIFF Setup wrote (BuildTimecourseFileList)
			b4TifName = b4Base + ".tif";
			b4SeriesName = SeriesNameOf(b4TifName);
			b4Paths = Array.concat(b4Paths, b4Source + b4Files[b4k]);
			b4Names = Array.concat(b4Names, b4Cond + " " + b4Base);
			b4Conds = Array.concat(b4Conds, b4Cond);
			b4Series = Array.concat(b4Series, b4SeriesName);
		}
	}
	Found4DN = b4Paths.length;
	Memory4DAvail = Memory4DFree();
	b4Heads = Read4DHeaders(b4Paths);
	for (b4 = 0; b4 < b4Paths.length; b4++) {
		b4Line = "";
		if (b4 < b4Heads.length) b4Line = b4Heads[b4];
		b4F = split(b4Line, "|");
		b4Ok = 0;
		if (b4F.length >= 9) {
			if (b4F[0] == "OK") b4Ok = 1;
		}
		if (b4Ok == 0) {
			if (Unread4DN < 12) Unread4DNames = Unread4DNames + "  " + b4Names[b4] + "\n";
			if (Unread4DN == 12) Unread4DNames = Unread4DNames + "  ...and more\n";
			Unread4DN++;
			continue;
		}
		b4W = parseInt(b4F[1]);
		b4H = parseInt(b4F[2]);
		b4C = parseInt(b4F[3]);
		b4Z = parseInt(b4F[4]);
		b4T = parseInt(b4F[5]);
		b4B = parseInt(b4F[6]);
		b4Need = Need4DBytes(b4W, b4H, b4C, b4Z, b4T, b4B);
		if (b4Need > Memory4DAvail) {
			b4Text = Bytes4DText(b4Need);
			if (Big4DN < 12) Big4DNames = Big4DNames + "  " + b4Names[b4] + " - needs about " + b4Text + "\n";
			if (Big4DN == 12) Big4DNames = Big4DNames + "  ...and more\n";
			Big4DN++;
			continue;
		}
		if (b4Need > Memory4DLargest) Memory4DLargest = b4Need;
		PathList = Array.concat(PathList, b4Paths[b4]);
		NameList = Array.concat(NameList, b4Names[b4]);
		CondList = Array.concat(CondList, b4Conds[b4]);
		SeriesList = Array.concat(SeriesList, b4Series[b4]);
		Dim4DW = Array.concat(Dim4DW, b4W);
		Dim4DH = Array.concat(Dim4DH, b4H);
		Dim4DC = Array.concat(Dim4DC, b4C);
		Dim4DZ = Array.concat(Dim4DZ, b4Z);
		Dim4DT = Array.concat(Dim4DT, b4T);
		Dim4DB = Array.concat(Dim4DB, b4B);
		b4Interval = parseFloat(b4F[7]);
		Dim4DInterval = Array.concat(Dim4DInterval, b4Interval);
		Dim4DTimeUnit = Array.concat(Dim4DTimeUnit, b4F[8]);
		Need4D = Array.concat(Need4D, b4Need);
	}
	SurveyChannels();
}

/* EACH FILE'S DIMENSIONS FROM ITS HEADER, without opening its pixels: one
 * line per path, "OK|<width>|<height>|<channels>|<planes>|<frames>|<bytes a
 * voxel>|<frame interval>|<its time unit>", or "ERROR|<why>". A selection is a
 * ZIP holding one ImageJ TIFF (saveAs("ZIP")), so its first entry is read as a
 * stream by ImageJ's own TiffDecoder, which stops after the first image's tags
 * on an ImageJ stack (the description's images=): a few tens of kilobytes
 * inflated, where opening the file inflates and holds every voxel. The
 * channels, planes and frames are the description's channels=, slices= and
 * frames= (1 when absent), the interval its finterval= (0 when absent) and
 * the unit its tunit= ("sec" when absent, ImageJ's default), as ImageJ reads
 * them when it opens the file. One script call for every path (eval, 0.1 to
 * 0.4 s), the paths handed over in a Java property.
 */
function Read4DHeaders(rhPaths) {
	rhOut = newArray(0);
	if (rhPaths.length == 0) return rhOut;
	rhList = "";
	for (rh = 0; rh < rhPaths.length; rh++) {
		if (rh > 0) rhList = rhList + "\n";
		rhList = rhList + rhPaths[rh];
	}
	rhOld = call("java.lang.System.setProperty", "fluoromap.header4d.paths", rhList);
	rhCode = "var out = '';\n"
		+ "var paths = String(Packages.java.lang.System.getProperty('fluoromap.header4d.paths')).split('\\n');\n"
		+ "function val(d, k, dflt) {\n"
		+ "  var m = new RegExp('(^|\\n)' + k + '=([^\\n]*)').exec(d);\n"
		+ "  return m == null ? dflt : m[2];\n"
		+ "}\n"
		+ "for (var i = 0; i < paths.length; i++) {\n"
		+ "  var line = 'ERROR|not read';\n"
		+ "  var zis = null;\n"
		+ "  try {\n"
		+ "    zis = new Packages.java.util.zip.ZipInputStream(new Packages.java.io.BufferedInputStream(new Packages.java.io.FileInputStream(paths[i])));\n"
		+ "    var e = zis.getNextEntry();\n"
		+ "    if (e == null) throw 'an empty file';\n"
		+ "    var fi = new Packages.ij.io.TiffDecoder(zis, e.getName()).getTiffInfo();\n"
		+ "    if (fi == null || fi.length < 1) throw 'no image in it';\n"
		+ "    var f = fi[0];\n"
		+ "    var d = String(f.description == null ? '' : f.description);\n"
		+ "    line = 'OK|' + f.width + '|' + f.height + '|' + val(d, 'channels', '1') + '|' + val(d, 'slices', '1') + '|' + val(d, 'frames', '1')\n"
		+ "      + '|' + f.getBytesPerPixel() + '|' + val(d, 'finterval', '0') + '|' + val(d, 'tunit', 'sec');\n"
		+ "  } catch (x) { line = 'ERROR|' + String(x).replace(/[\\n|]/g, ' '); }\n"
		+ "  try { if (zis != null) zis.close(); } catch (y) {}\n"
		+ "  out += line + '\\n';\n"
		+ "}\n"
		+ "out;";
	rhText = eval("script", rhCode);
	rhOut = split(rhText, "\n");
	return rhOut;
}

/* THE MEMORY ONE SELECTION NEEDS, in bytes, from its dimensions (the budget,
 * the build-out's F2): its series, held once (each channel, plane and frame
 * at its bytes a voxel: OpenZipPlain reads a ZIP's planes from a fresh
 * stream, so nothing holds the inflated file beside them); its mask's, three
 * bytes a voxel of one channel (a 16-bit label file opened and made 0/255,
 * OpenSelectionMask, or the 0/255 mask beside the 16-bit labels a program
 * reads, OpenSelectionLabels, or builds and saves in place,
 * SaveSelectionMaskHere), and a byte a voxel more for each channel when the
 * program holds a mask on every channel (Mask4DPerChannel); and the
 * program's work on one frame, Frame4DCopies copies of a frame's every
 * channel and Frame4DMasks 8-bit stacks of a frame's planes, which each
 * program sets for what it builds per frame. Each counted as the heap holds
 * its arrays, one a plane (HeapArrayBytes): the series' and the copies' at a
 * channel's bytes a pixel, the labels' at two and the masks' at one, and the
 * work's 8-bit stacks at the larger of an 8-bit and a 32-bit plane's, since
 * they count the programs' 16- and 32-bit stacks too. A bound, not a measure:
 * the whole series is held once and one frame's z stack worked at a time.
 */
function Need4DBytes(nbW, nbH, nbC, nbZ, nbT, nbB) {
	nbArr = HeapArrayBytes(nbW * nbH * nbB);
	nbArr8 = HeapArrayBytes(nbW * nbH);
	nbArr16 = HeapArrayBytes(2 * nbW * nbH);
	nbWork = HeapArrayBytes(4 * nbW * nbH) / 4;
	if (nbArr8 > nbWork) nbWork = nbArr8;
	nbSeries = nbZ * nbT * nbC * nbArr;
	nbMask = nbZ * nbT * (nbArr16 + (1 + Mask4DPerChannel * nbC) * nbArr8);
	nbFrame = nbZ * (Frame4DCopies * nbC * nbArr + Frame4DMasks * nbWork);
	nbOut = nbSeries + nbMask + nbFrame;
	return nbOut;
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

/* WHAT THIS IMAGEJ CAN USE, in bytes: the Java heap's maximum less what it
 * holds now, after a garbage collection, times MEMORY_4D_SHARE (nine tenths, a
 * margin for what the program holds besides the selection), measured once by
 * the walk before any selection is opened. Read in one script call, as text:
 * IJ.maxMemory() and IJ.currentMemory() return strings in this macro
 * language, which a subtraction stops on.
 */
function Memory4DFree() {
	mfText = eval("script", "var r = Packages.java.lang.Runtime.getRuntime(); Packages.java.lang.System.gc(); "
		+ "String(r.maxMemory() - (r.totalMemory() - r.freeMemory()));");
	mfFree = parseFloat(mfText);
	mfOut = mfFree * MEMORY_4D_SHARE;
	return mfOut;
}

//A number of bytes in words: MB under a gigabyte, GB to one decimal above
function Bytes4DText(btBytes) {
	btMb = btBytes / 1048576;
	if (btMb < 1024) {
		btOut = d2s(round(btMb + 0.4999), 0) + " MB";
		return btOut;
	}
	btGb = btMb / 1024;
	btOut = d2s(btGb, 1) + " GB";
	return btOut;
}

/* The memory in words, for the sheet and the settings: what the largest
 * selection kept needs (Need4DBytes) of what this ImageJ can use
 * (Memory4DAvail). No comma, which a settings file's CsvText puts in quotes
 *
 */
function Memory4DText() {
	mtNeed = Bytes4DText(Memory4DLargest);
	mtHave = Bytes4DText(Memory4DAvail);
	mtOut = "The largest selection needs about " + mtNeed + " of the " + mtHave + " this ImageJ can use";
	return mtOut;
}

/* The end-of-run note for the selections the walk left out, "" for none: too
 * large for the memory this ImageJ can use, by name with what each needs, and
 * those whose file could not be read
 */
function Big4DNote() {
	bnOut = "";
	if (Big4DN > 0) {
		bnHave = Bytes4DText(Memory4DAvail);
		bnWhat = "" + RecordCount(Big4DN, "selection is", "selections are");
		bnThem = "them";
		if (Big4DN == 1) {
			bnWhat = "1 selection is";
			bnThem = "it";
		}
		bnOut = bnWhat + " too large to measure in the " + bnHave + " this ImageJ can use,\n"
			+ "so skipped. Give ImageJ more memory in Edit > Options > Memory & Threads\n"
			+ "to measure " + bnThem + ":\n" + Big4DNames;
	}
	if (Unread4DN > 0) {
		if (bnOut != "") bnOut = bnOut + "\n";
		bnOut = bnOut + RecordCount(Unread4DN, "selection was", "selections were") + " skipped because reading failed:\n" + Unread4DNames;
	}
	return bnOut;
}

/* 1 when the series open now, "Original Image", is one a Z-stacks + T-series
 * program can read, and 0 having skipped it by name (the routine's SkipCell):
 * two planes or more and two frames or more, its outline saved with it
 * (overlay entry 0), a voxel depth and a calibration in microns, the first
 * series' channels (CellChannelSignature), object and selection set, as
 * Timecourse's SeriesUsable holds a time series and Intensity 3D's
 * Open3DImage a z stack. A series, so skipped and counted, never stopped on.
 */
function Series4DUsable() {
	getDimensions(suW, suH, suC, suZ, suT);
	if (suZ < 2) {
		SkipCell("holds one plane per channel, and this program reads z stacks through time");
		return 0;
	}
	if (suT < 2) {
		SkipCell("holds one frame only, so there is no time course in it");
		return 0;
	}
	if (Overlay.size < 1) {
		SkipCell("has no outline saved with it");
		return 0;
	}
	getVoxelSize(suPw, suPh, suPd, suUnit);
	if (!(suPd > 0)) {
		SkipCell("has no distance between z slices, so its voxel depth is not known");
		return 0;
	}
	suMicron = IsMicronUnit(suUnit);
	if (!suMicron) {
		SkipCell("is not calibrated in microns (" + suUnit + ")");
		return 0;
	}
	suSig = CellChannelSignature();
	if (suSig != ChannelSignature) {
		suHave = ChannelSignatureText(suSig);
		suWant = ChannelSignatureText(ChannelSignature);
		suWhy = "has " + suHave + ", and the first series has " + suWant;
		SkipCell(suWhy);
		return 0;
	}
	suObj = Property.get("FluoroMAP.Object");
	if (suObj != RunObject) {
		suHaveO = ObjectLabelOf(suObj);
		suWantO = ObjectLabelOf(RunObject);
		suWhy = "its object is " + suHaveO + ", and the first series' is " + suWantO;
		SkipCell(suWhy);
		return 0;
	}
	suSet = Property.get("FluoroMAP.SelectionSet");
	if (suSet != RunSet) {
		SkipCell("its selection set differs from the first series' set");
		return 0;
	}
	return 1;
}

/* FRAME faT (from 1) OF THE OPEN 4D SERIES faSeries (an image ID) AS A 3D
 * SELECTION, "Original Image", left current: the block's FrameAsOriginal, which
 * keeps every channel and every plane of the frame, the fixed outline as
 * overlay entry 0, the slice labels, the calibration and the image properties,
 * the 2D field background stamps cut to the frame; then the z stack's field
 * background stamps cut to the frame too (FluoroMAP.Background.Stack.Channel<N>
 * and .Stack.Width.Channel<N>, one value a frame on a 4D selection,
 * OpenKeptSeries), so the 3D routines' Read3DBackground reads frame faT's on
 * it as it reads a 3D selection's. A stamp that is not one value a frame is
 * made NaN on the copy, never read as another frame's. Returns
 * FrameAsOriginal's 1, or 0 with nothing made.
 */
function FrameAs3D(faSeries, faT) {
	faOk = FrameAsOriginal(faSeries, faT);
	if (faOk == 0) return 0;
	selectImage(faSeries);
	getDimensions(faW, faH, faC, faZ, faN);
	selectImage("Original Image");
	for (faCh = 1; faCh <= 64; faCh++) {
		for (faStamp = 0; faStamp < 2; faStamp++) {
			faKey = "FluoroMAP.Background.Stack.Channel" + d2s(faCh, 0);
			if (faStamp == 1) faKey = "FluoroMAP.Background.Stack.Width.Channel" + d2s(faCh, 0);
			faVal = Property.get(faKey);
			faText = "" + faVal;
			if (faText == "") continue;
			faVals = split(faText, ",");
			faOne = "NaN";
			if (faVals.length == faN) faOne = faVals[faT - 1];
			Property.set(faKey, faOne);
		}
	}
	return 1;
}


// =====================================================================
//               Copied from Timecourse, byte for byte
// =====================================================================
/* Timecourse's boundary record and merged series, its clock, its channel
 * positions, its mask over frames and its sheet rows, each a copy of
 * Timecourse Measurement.ijm's (through Intensity 3D T's), comment head
 * included, held identical by verify.sh's shared_names; and Intensity 3D T's
 * I4Prime, the first series' frame interval off its header. "This routine" in
 * their comments is Timecourse.
 */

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

/* ONE MASK FOR EVERY FRAME'S DRIFT WARNING, the
 * Masks row's red line (the block's FixedDriftAlert): of the fields whose
 * series this run would measure, how many are not drift-registered (the
 * block's DriftStateOf is not Registered). Every selection of a field carries
 * its field's stamp, which Duplicate carries, so one selection a field is
 * opened, hidden, and closed: each fits the memory the walk set it against
 * (Build4DFileList). A series Setup merged from separate files is never
 * measured here, and is not counted. Returns [not registered, fields]. Held
 * identical in the time-series and the Z-stacks + T-series thresholding
 * programs (verify.sh's shared_names): it reads only PathList, CondList,
 * SeriesList and SeriesMerged, the walk's, which each carries.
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

/* The first series acquired as one file's frame interval in seconds, off its
 * header (Build4DFileList: its finterval and time unit, as SeriesIntervalS
 * reads them off an open series), which the sheet's interval opens on and
 * every other series is held to. A merged series records no interval, and is
 * never measured here. A time unit SecondsPerTimeUnit does not know is read as
 * seconds and named in the settings file, as SeriesIntervalS names it.
 */
function I4Prime() {
	ipAt = -1;
	for (ip = PathList.length - 1; ip >= 0; ip--) {
		if (SeriesMerged[ip] == 0) ipAt = ip;
	}
	MetaFrameIntervalS = 0;
	if (ipAt < 0) return;
	ipV = Dim4DInterval[ipAt];
	if (isNaN(ipV)) return;
	if (ipV <= 0) return;
	ipPer = SecondsPerTimeUnit(Dim4DTimeUnit[ipAt]);
	if (isNaN(ipPer)) {
		ipPer = 1;
		IntervalUnknownUnit = Dim4DTimeUnit[ipAt];
	}
	MetaFrameIntervalS = ipV * ipPer;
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
var RunObject = ""
var RunOutline = ""
var RunSet = ""
var RunSetNote = ""
var CleanName
var VisIndex
var channelPosition
var PixelSizeUm

var HistBins
var HistCounts

var Checkpoint
var CheckpointChoices
var ImageNav
var MeasureCheckpoint
var PaneRightX = 0
var MainWindowW = 0
var MainWindowH = 0

var CompletionNotes = ""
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

//The 3D background by original channel - 1, set by Read3DBackground for the
//selection open now; NaN where there is none
var Bg3D = newArray(0)
//The same as it is subtracted: a field value of 3 or below, which no cutoff counts from, included
var BgSub3D = newArray(0)
var BgW3D = newArray(0)
var Bg3DSource = ""
//The selections read on the column, cut before their z stack's field background
//(Read3DBackground): how many, each name once, and the first twelve
var Bg3DOldN = 0
var Bg3DOldSeen = "|"
var Bg3DOldNames = ""
//The FluoroMAP folder Objects3DLoad reads Shared scripts/Objects 3D.groovy
//from: "" is the main menu's argument; a harness sets it
var Objects3DRoot = ""

//The program's name, which its folder and files are named from (the
//measurement block's MeasureFolderName)
var MeasureName = "Nellie 3D T";
//The mask the run measures in and its folder, "" for none (AskMaskUse)
var MeasureMask = ""
var MeasureMaskFrom = ""
//1 when ZIPs open through the compiled ZIP opener, 0 when through open(), -1 until
//the block's OpenZipPlain reads which once a run (ZipOpenerFound)
var ZipOpenerOn = -1;
//The mask this routine saves for every selection it measures (Mt3SaveMask)
var MITO_MASK = "Nellie_Mitochondrial_Mask";
//Expanded measurements' second button, and 1 once it was pressed or a repeat
//repeats a run that pressed it: masks saved, nothing measured
var MITO_MASKS_ONLY = "Save masks only";
var Mt3MasksOnly = 0;
//The one readout with no In mask or Outside mask: the hot pixels, repaired over the whole selection
var MT3_TOTAL_ONLY = "QC_Hot_Pixels_3D";
//1 while the selection measured has its mask open as "Selection Mask"
var Mt3CellMask = 0;
//1 while its regions are open (Mt3RegionsStart to Mt3RegionsEnd)
var Mt3RegionsOn = 0;
//Selections skipped because their mask is not saved, and their names, capped at twelve
var NoMask = 0;
var MaskSkipNames = "";
//Masks saved, and any the block could not save, with the first one's name
var MasksSaved = 0;
//Earlier runs' masks deleted where this run saves none (DropOldMask)
var MasksDropped = 0
var MaskSaveFails = 0;
var MaskSaveFailName = "";
//Skeleton voxels in neither the In nor the Outside region over the run: 0
var Mt3RegionStray = 0;
/* Each part's totals for Mt3MeasureValues, indexed 1 inside the mask and 2
 * outside it (0 unused: the whole selection's are the Mt3 totals above), and
 * 3 one mitochondrion of the per-object file (Mt3WriteObjects): empty (no
 * voxels), the region's area (its voxels' area over the planes), the
 * mitochondria's voxels, the skeleton's length, branches (shares), junctions
 * and free ends, the width, the objects, the depth, the depth's brightness
 * ratio and whether it reaches the first or last plane
 */
var P3Empty = newArray(1, 1, 1, 1);
var P3Fp = newArray(4);
var P3Vox = newArray(4);
var P3Len = newArray(4);
var P3Branch = newArray(4);
var P3Junc = newArray(4);
var P3Ends = newArray(4);
var P3Width = newArray(4);
var P3Obj = newArray(4);
var P3Depth = newArray(4);
var P3DRatio = newArray(4);
var P3Touch = newArray(4);
/* WHAT THE RUN WRITES: "population", the results file
 * alone, or "objects", Per object, the results and beside them a row per
 * mitochondrion (the block's OutputRow and OutputChoice, Expanded
 * measurements' first row). Mt3ObjectPath is the per-object file while the
 * pass writes it, "" otherwise (ExtraFileStart), Mt3ObjectRows its rows,
 * Mt3ObjectStray the skeleton or resampled mask voxels it found in no object
 * over the run: 0.
 */
var Mt3Output = "population";
var Mt3ObjectPath = "";
var Mt3ObjectRows = 0;
var Mt3ObjectStray = 0;


/* THE 4D READER (F2, Build4DFileList and the rest): each kept selection's
 * condition and series, its dimensions off its header (Dim4D*: width, height,
 * channels, planes, frames, bytes a voxel, frame interval and its unit) and
 * the memory it needs (Need4D); every file found (Found4DN); the ones too
 * large, and the ones unreadable, with the first twelve names; the largest
 * need kept and what ImageJ can use, in bytes. Frame4DCopies and Frame4DMasks
 * are this program's per-frame work for Need4DBytes: FrameAs3D's copy of the
 * frame (one copy of a frame's channels), then the channel (2 bytes a voxel),
 * the outline, the pre-blurred channel and the yardstick's working copy (4
 * each), the mask, the labels (2) and the 3D labelling's working space (13),
 * about 27 bytes a voxel of one channel while the objects are numbered, and
 * Mito morphology 3D's measuring on the skeleton's grid, about 11 bytes a
 * voxel times its z factor (voxel depth over pixel width over the axial blur
 * ratio) beside the 10 the row holds, so 40 8-bit stacks of a frame's planes
 * while the factor is under 3. Nellie's worker holds the frame and its filter's
 * scales in its own memory, outside Fiji's. The series' 4D labels, two bytes
 * a voxel of one channel saved in place (SaveSelectionMaskHere), and the
 * run's mask beside them, one, are within Need4DBytes' three bytes a voxel
 * for a mask. MEMORY_4D_SHARE is the share of ImageJ's free memory a
 * selection may need.
 */
var CondList
var SeriesList
var Dim4DW
var Dim4DH
var Dim4DC
var Dim4DZ
var Dim4DT
var Dim4DB
var Dim4DInterval
var Dim4DTimeUnit
var Need4D
var Found4DN = 0
var Big4DN = 0
var Big4DNames = ""
var Unread4DN = 0
var Unread4DNames = ""
var Memory4DLargest = 0
var Memory4DAvail = 0
var Frame4DCopies = 1
var Frame4DMasks = 40
var Mask4DPerChannel = 0
var MEMORY_4D_SHARE = 0.9
var HeapRegion = -2

/* Timecourse's boundary record and merged series (the copies above): the
 * record in parallel arrays, and which series were merged, with their counts
 */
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
 * numbers only (FrameOrderOnly 1). FrameIntervalS the run's seconds per frame,
 * MetaFrameIntervalS what the first series acquired as one file records,
 * IntervalSource where the run's came from, IntervalUnknownUnit a series' time
 * unit SecondsPerTimeUnit did not know. RateScale multiplies a slope per clock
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
//The summaries ticked on the Over time row, eight 1s and 0s ("" before the sheet)
var OverTimeTick = ""

/* THE SERIES OPEN NOW, Mito morphology T's layout (MitoTTraceAt): every
 * readout of every part on every frame as Mt3MeasureValues' text, "NA" where
 * none (MTTrace, MTFrameCount frames a block); the frames each part held voxels
 * on; the frames measured and failed, the first reason and the list; each
 * frame's time (MTClock); the fade's trace and whether a frame's background
 * did not read
 */
var MTTrace = newArray(0);
var MTFrameCount = 0
var MTPartFrames = newArray(3);
var MTFramesDone = 0
var MTFramesFailed = 0
var MTFailWhy = ""
var MTFailList = ""
var MTClock = newArray(0);
var N4FadeTrace = newArray(0);
var N4FadeBgLost = 0
/* THE COLUMNS (Nellie4BuildColumns): beside each column of MitoColNames its
 * readout, part and summary; the parts some readout is ticked for; the
 * readouts ticked in any part, the ones the traces file carries
 */
var MTColRead = newArray(0);
var MTColPart = newArray(0);
var MTColSum = newArray(0);
var MTPartWant = newArray(3);
var MTReadAny = newArray(0);
//The stack-end flag's column over time, the frames it is 1 on, and the frames over the run with such a mitochondrion
var MT4_EDGE_FRAMES = "QC_Touches_Stack_End_Frame_Count_3D";
var Mt4EdgeFrames = 0
//The series with a frame measured without a skeleton (Mt4NoteNoSkeleton)
var Mt4NoSkelSel = 0
//The run's files beside the results: Per object's and Time traces', "" for none; each frame's per-object rows' file, and this run's folder
var Mt4ObjectPath = ""
var MitoTracePath = ""
var MitoTFrameRows = ""
var Nellie4RunTemp = ""
/* The series' fade (Nellie4Fade): fitted or not, and the fitted curve's last
 * frame over its first; over the run the series tried, the series measured
 * fitted as fading, and those not fitted by BleachFactors' state (0 to -3) and
 * -4, no background
 */
var NTFadeFitted = 0
var NTFadeLast = NaN
var NTFadeTried = 0
var NTFadedSeries = 0
var NTFadeWhy = newArray(5);
//Over the run: the frames found (the series measured and those masked alone), those measured, those not, the series with any not, and the first twelve named
var MT4FramesFound = 0
var MTFramesMeasured = 0
var MTFrameFails = 0
var MTFrameSeries = 0
var MitoTFrameNames = ""
//The series measured, those skipped for another frame interval or merged by Setup, and the pass's time
var CellsMeasured = 0
var IntervalSkipped = 0
var MergedSkipped = 0
var PassMs = 0
//The series measured, or masked when only masks are saved, by their FluoroMAP.Field.Drift stamp (the block's DriftStateOf)
var MTDriftReg = 0
var MTDriftPart = 0
var MTDriftNot = 0
var MTDriftOff = 0
var MTDriftNone = 0
/* ONE MASK FOR EVERY FRAME (D8), the sheet's Masks row: FixedMask 1 when Nellie
 * finds the mitochondria once on each series' mean over time, a z stack, and
 * they are saved as Nellie_Mitochondrial_Mask_Fixed with every plane and
 * frame, the run measuring nothing (Nellie4Fixed); FixedAlert the row's drift
 * warning (FixedDriftSurvey); FixedLow and FixedHigh the fewest and most
 * frames a mean was taken over; AppliedFixed the row as Repeat analysis
 * applied it, -1 for none; N4_FIXED_LABELS Nellie's objects on a mean
 */
var FixedMask = 0
var FixedAlert = ""
var FixedLow = 0
var FixedHigh = 0
var AppliedFixed = -1
var N4_FIXED_LABELS = "Nellie Fixed Labels"
//What the sheet says the run will take (Nellie4ShowFrame, Nellie4NeedsText): the shown series' place and its opening's milliseconds
var RefIndex = 0
var RefOpenMs = 0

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
