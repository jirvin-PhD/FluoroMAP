// =====================================================================
//  FluoroMAP - Many nuclei 3D T measurement (the Many nuclei program on
//  Z-stacks + T-series, MeasureName "Many nuclei 3D T")
//  Copyright (C) 2026 University of Rochester
//  Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
// =====================================================================
//  EVERY NUCLEUS IN EACH SELECTION, FOUND IN 3D ON EVERY FRAME of a time
//  series with z, counted and measured: for selections that hold many cells,
//  such as an organoid or an embryo that grows. Nuclei 3D T (Nuclear
//  morphology/NuclearMorphology 3D T Measurement.ijm) follows the one nucleus
//  of a selection that is a cell. "The 3D routine" in this file is Many nuclei
//  3D (ManyNuclei 3D Measurement.ijm).
//
//  IT READS <condition>/Timecourse 3D Selections/ through the 4D reader
//  (hand-copied byte-identical with its comment heads into every Z-stacks +
//  T-series program, verify.sh's four_d_reader): Build4DFileList walks the
//  folder and reads every file's dimensions from its header, Need4DBytes and
//  Memory4DFree set the memory each selection needs against what ImageJ can
//  use, Series4DUsable holds each series to what the first one is, and
//  FrameAs3D cuts one frame out as a 3D selection, its own z stack field
//  background with it.
//
//  ON EVERY FRAME THE NUCLEI ARE FOUND AS THE 3D ROUTINE FINDS THEM IN A
//  COLUMN, its code copied byte for byte (Nuc3ManyPipeline and what it calls):
//  the compiled finder's chain3d in the cell mask chain's broad mode, or
//  Cellpose in true 3D, over the frame's whole box, then clipped to the
//  column, each frame on its own field background. Every readout is then
//  measured on the frame as the 3D routine measures a column
//  (Nuc3ManyMeasureParts, Nuc3ManyValue), less that frame's background.
//
//  A FRAME WITH NO NUCLEUS is measured: it counts 0, which every summary takes
//  in. A frame that cannot be cut out or segmented is not: its readouts are NaN
//  and left out of every summary, and those frames are counted and said. A
//  selection with no nucleus on any frame is skipped and named, its mask saved.
//
//  THEN OVER TIME, one row per selection per channel measured: for each
//  readout and part ticked, a column for each summary ticked on the Over time
//  row (the block's OverTimeValues and OverTimeColumn). The frames themselves
//  go to _Many nuclei 3D T Traces.csv only when the Output row asks for Time
//  traces.
//
//  A NUCLEUS ON THE STACK'S FIRST OR LAST PLANE, on a frame, is measured as
//  found or left out of that frame's mean and median volume (the block's
//  StackEndRow), and counted and said either way.
//
//  MANY_NUCLEI_MASK, ALWAYS, WITH PLANES AND FRAMES, saved for every selection
//  segmented, one with no nucleus on any frame included, stamped as holding
//  many objects, each frame NUMBERED THROUGH THE IMAGE on its own: its labels
//  start at 1 and continue across the image's selections on that frame. Object
//  tracking follows the nuclei through it, so no file of nuclei per frame is
//  written here.
//
//  THE TUNING is the 3D routine's, Smart settings or by hand, on one frame cut
//  out of a selection drawn at random. Assess different image, and New
//  selection on the Smart settings pages, draw another selection and another
//  frame, so the settings are seen on bleached frames too. They then apply to
//  every frame of every series.
//
//  THE CLOCK IS TIMECOURSE'S MODE (Seconds, or Frame numbers only), the
//  interval prefilled from the first series acquired as one file. A series
//  Setup merged from separate files carries no clock and is skipped, counted.
//
//  Flow:
//    1. Config read, Timecourse 3D Selections/ walked, every file's
//       dimensions read, the ones too large for memory left out, channels
//       read off the first, the merged series found
//    2. The method - Thresholding or Cellpose
//    3. Masks - when a mask with z planes and frames is saved for these
//       selections, Many nuclei 3D T's own never among them
//    4. The setup sheet - the nuclear channel, beside a frame of a selection
//       drawn at random; Smart settings or Segmentation settings
//    5. The preview beside its window of settings, that frame's planes tiled
//    6. The readouts sheet - Output, the readouts and their three boxes, the
//       channels, the background, the stack-end row, timing and the
//       summaries over time, with what the run needs; Measure or Save masks
//       only
//    7. Measurement pass over every series, in batch mode, frame by frame
// =====================================================================

ReadMeasurementConfig();

/* Both are load-bearing, as in the 3D routine: every mask here is 0/255 made by
 * Convert to Mask with a black background, and the binary commands read it so.
 */
setOption("BlackBackground", true);
setBackgroundColor(0, 0, 0);
run("Options...", "iterations=1 count=1 black");

/* Every row is built by setResult, never by run("Measure") (Measurement
 * macro craft, 9), from a buffer filled after the pass (FlushRows): the
 * hot-pixel guard's Analyze Particles would wipe rows set on the way (rulebook).
 * "redirect=None" clears an inherited redirect. Six decimals: a slope or an
 * SD of a ratio over a few frames is often below a thousandth.
 */
run("Clear Results");
run("Set Measurements...", "area mean redirect=None decimal=6");

// ---- Files ------------------------------------------------------------
Build4DFileList();
if (PathList.length == 0) {
    nyNone = "No time series with z were found under " + ResultsPath + "\n \n"
        + "This program reads the Timecourse 3D Selections folder inside each condition.\n"
        + "Segmentation and Draw ROIs save it for time series with z when\n"
        + "Save full z stacks is On in Setup.";
    nyBig = Big4DNote();
    if (nyBig != "") nyNone = nyBig;
    exit(nyNone);
}

/* A SET OF NUCLEI IS NOT MEASURED HERE, as the 3D routine refuses one: inside
 * an outline that already is a nucleus the finder would find the nucleus's own
 * texture.
 */
if (RunObject == "Nucleus") {
    exit("These selections are nuclei.\n \n"
        + "Many nuclei 3D T finds and counts the nuclei inside each selection, and\n"
        + "these outlines already are nuclei, one each. Measure their intensity\n"
        + "with Intensity 3D T.");
}

//Which series Setup merged from separate files (the boundary record), before anything asks
LoadBoundaryManifest();
ClassifySeries();
if (NativeSelections == 0) {
    exit("Every series here was merged from separate files.\n \n"
        + "Merged series have no frame interval, so their nuclei cannot be counted\n"
        + "over time here.");
}

/* CELLPOSE OR THRESHOLDING, asked first (NucMethodChoice, its Cellpose lines
 * saying a selection can take minutes to hours; a repeat takes it from the
 * analysis being repeated), and a Cellpose model installed and started at once
 * (NucCpPrepare), so a stop for no network or no disk comes before any other
 * window
 */
NucManyMethod = NucMethodChoice("Many nuclei 3D T", "ManyNuclei3DT.", 1);
if (NucManyMethod != "Thresholding") NucCpPrepare();

/* The readouts the readouts sheet offers (the 3D routine's, built again once
 * the mask is known, since the share and the ratio are offered only in one),
 * whether the first selection's background reads on every channel and frame
 * (Nuc4SurveyBackground), and the first series acquired as one file's frame
 * interval, from its header (I4Prime). A REPEAT (Repeat analysis) then answers
 * every window from the analysis being repeated, its mask among them
 * (Nuc4ManyRepeatApply). Otherwise THE MASKS WINDOW first, only when a mask
 * with z planes and frames is saved for these selections (the block's
 * AskMaskUse, which never offers this program's own Many_Nuclei_Mask), then the
 * settings Repeat analysis applied, which every window opens on
 * (Nuc4ManyAppliedDefaults).
 */
BuildNuc3ManyReadouts();
Nuc4SurveyBackground();
I4Prime();
RepeatRun = Nuc4ManyRepeatApply();
if (RepeatRun == 0) {
    AskMaskUse();
    BuildNuc3ManyReadouts();
    Nuc4ManyAppliedDefaults();
    /* THE REFERENCE FRAME, beside the setup sheet: a selection drawn at random
     * among the series acquired as one file and one of its frames, cut out
     * hidden as a 3D selection (Nuc4ManyShowFrame), then shown on its middle
     * plane (Nuc3ShowCell). NUC_CHANNEL is seeded to the first channel the
     * series carry, the sheet's first button, or to the one Repeat analysis
     * applied.
     */
    setBatchMode(true);
    //No frame shown yet, so the first draw avoids none
    VisIndex = -1;
    VisFrame = 0;
    Nuc4ManyShowFrame(1);
    for (nyc = ChannelsDetected - 1; nyc >= 0; nyc--) {
        if (ChannelUsed[nyc] == 1) NUC_CHANNEL = nyc + 1;
    }
    if (AppliedNucChannel > 0) NUC_CHANNEL = AppliedNucChannel;
    Nuc3ShowCell();
    selectImage("Original Image");
    setBatchMode(false);
    PlaceNucPreview("Original Image");
    SetupDialog();
    close("*");
    //Cellpose's one size decision for the run, off up to ten frames spread through it, the nuclear channel now known (Nuc4ManyCpSample)
    if (NucManyMethod != "Thresholding") {
        if (NucCpSize[3] == 0) Nuc4ManyCpSample();
    }
    /* Returns with its windows closed and batch mode on. THE READOUTS LAST,
     * before the first series: the boxes are chosen once the operator has seen
     * the nuclei the settings find.
     */
    if (Nuc3Smart == 1) Nuc3ManySearch();
    Nuc4ManyVisualizationLoop();
    Nuc4ManyReadoutsDialog();
}
//A repeat's, unless the analysis being repeated brought it (NucCpRepeatSize)
if (NucManyMethod != "Thresholding") {
    if (NucCpSize[3] == 0) Nuc4ManyCpSample();
}
close("*");
//The clock, the rate and the columns, settled once for every row
Nuc4Settle();
//The 3D routine's own columns, which settle the channels measured (MeasureChans)
BuildNuc3ManyColumns();
BuildNuc4ManyColumns();
StartTraceFile();
//The run's mark, on every Many_Nuclei_Mask it saves (FluoroMAP.Mask.Run)
NucleusRunMark = NucleusMarkNow();


// =====================================================================
//                          Measurement pass
// =====================================================================

/* Pins the main window, which also places the log, once: a raise steals focus.
 * The pass runs hidden: every series is stepped frame by frame. Nothing is
 * printed per selection: the progress readout clears the Log on every advance.
 */
RaiseMainWindow();
setBatchMode(true);

nyStep = 0;
//Under Cellpose a series can take hours: a line per selection says which and the time left, and one per frame which frame (NucCpProgress, NucTCpFrameLine), and the pass's calls are timed for the record
nyCpHead = "";
if (NucManyMethod != "Thresholding") {
    NucCpPass[0] = 1;
    nyCpModel = CellposeLabel(NucManyMethod);
    nyCpHead = "Many nuclei 3D T measurement with " + nyCpModel;
}
nyT0 = getTime();
for (fi = 0; fi < PathList.length; fi++) {
    if (nyCpHead == "") nyStep = ReportProgressStep(fi, PathList.length, nyStep, "Many nuclei 3D T measurement", "measured");
    else NucCpProgress(fi, PathList.length, nyCpHead, "Selection");
    CellsSeen++;
    //No clock: skipped and counted
    if (SeriesMerged[fi] == 1) {
        MergedSkipped++;
        continue;
    }
    MeasureOne(fi);
    close("*");
}
nyStep = ReportProgressStep(PathList.length, PathList.length, nyStep, "Many nuclei 3D T measurement", "measured");
PassMs = getTime() - nyT0;
close("*");
//The worker stopped, freeing the model's memory, and the kept labels' file deleted
if (NucManyMethod != "Thresholding") NucCpEnd();
setBatchMode(false);

//The buffer into the table, once, now the pass cannot disturb it again
FlushRows();

/* Three counts from three sources: the file walk, the loop and the rows
 * built, then the table the file is written from. One row per channel
 * measured, or one per selection with no intensity readout, and none when
 * only the masks were saved.
 */
RowsEach = 1;
if (ActiveChannels > 0) RowsEach = ActiveChannels;
if (MasksOnly == 1) RowsEach = 0;
RowsExpected = CellsMeasured * RowsEach;

/* NOTES ARE EXCEPTIONS, as the 3D routine's and Many nuclei T's: the
 * selections left out or skipped by name, the frames with no nucleus, the
 * nuclei the outline cut, and those on the stack's first or last plane, each
 * counted on every frame it was found on.
 */
nyBigNote = Big4DNote();
if (nyBigNote != "") AddCompletionNote(nyBigNote);
if (CellsSkipped > 0) {
    nySkipNote = "" + RecordCount(CellsSkipped, "selection was", "selections were") + " skipped:\n" + SkipNames;
    AddCompletionNote(nySkipNote);
}
if (NoBackground > 0) {
    nyBgNote = "" + RecordCount(NoBackground, "selection was", "selections were") + " skipped because the background of a measured channel could\n"
        + "not be read on some frame, so it could not be subtracted. Many_Nuclei_Mask is still saved:\n" + BackgroundSkipNames;
    AddCompletionNote(nyBgNote);
}
if (MergedSkipped > 0) {
    nyMergedNote = "" + RecordCount(MergedSkipped, "selection", "selections") + " in " + d2s(MergedSeriesCount, 0)
        + " series merged from separate files had to be skipped.\n"
        + "Merged series have no frame interval, so they have no readouts over time here.";
    AddCompletionNote(nyMergedNote);
}
/* A frame with no nucleus is the run's main diagnostic: a statement about the
 * settings, or a frame where the nuclei left the outline or the stain failed.
 * It is measured, and counts 0
 */
if (FramesNoNucleus > 0) {
    nyZeroNote = "No nucleus at or above the smallest nucleus was found on " + d2s(FramesNoNucleus, 0) + " of "
        + RecordCount(FramesSearched, "frame", "frames") + ", in " + RecordCount(SeriesNoNucleusFrames, "selection", "selections") + ".\n"
        + "Those frames have a count of 0, which every summary includes.\n";
    //Cellpose has no threshold to lower, and loses a nucleus that fills its picture
    if (NucManyMethod != "Thresholding") nyZeroNote = nyZeroNote + "Lower Smallest nucleus.\nCellpose can also miss a nucleus that fills most of the selection's box.";
    else nyZeroNote = nyZeroNote + "Lower Smallest nucleus or Local intensity if nuclei are there.";
    AddCompletionNote(nyZeroNote);
}
if (FramesFailed > 0) {
    nyFailNote = "" + RecordCount(FramesFailed, "frame", "frames") + " could not be segmented at all. The results hold NaN there.\n"
        + "First: " + FailFirst;
    AddCompletionNote(nyFailNote);
}
nyCutAll = NucManyCutN + NucManyLeftN;
if (MasksOnly == 1) nyCutAll = 0;
if (nyCutAll > 0) {
    nyCutNote = "" + RecordCount(nyCutAll, "nucleus", "nuclei") + ", counted once per frame, reached past the selection's outline.";
    if (NucManyCutN > 0) nyCutNote = nyCutNote + " " + RecordCount(NucManyCutN, "was", "were") + " measured only inside the selection.";
    if (NucManyLeftN > 0) {
        nyCutNote = nyCutNote + " " + RecordCount(NucManyLeftN, "was", "were") + " left out of the count and every readout";
        if (NucManyEdge == 1) nyCutNote = nyCutNote + ", as chosen in the preview window.";
        else nyCutNote = nyCutNote + ", because the part inside was smaller than the smallest nucleus.";
    }
    AddCompletionNote(nyCutNote);
}
//The block's words for the nuclei the stack may have cut off, measured as found or left out of the mean and median volume
if (NucManyEndN > 0) {
    nyEdgeWhat = "" + RecordCount(NucManyEndN, "nucleus", "nuclei") + ", counted once per frame, in "
        + d2s(NucEdgeN, 0) + " of " + d2s(CellsMeasured, 0) + " selections";
    nyEdgeNote = StackEndNote(NucManyEndN, nyEdgeWhat, NucEdgeNames, Nuc3EdgeBlank, 0);
    if (MasksOnly == 0) AddCompletionNote(nyEdgeNote);
}
if (NucCpDimN > 0) {
    nyDimNote = "" + RecordCount(NucCpDimN, "nucleus", "nuclei") + " found by " + CellposeLabel(NucManyMethod) + ", counted once per frame, were no brighter than the background, and were left out.";
    if (NucCpDimN == 1) nyDimNote = "1 nucleus found by " + CellposeLabel(NucManyMethod) + " on one frame was no brighter than the background, and was left out.";
    AddCompletionNote(nyDimNote);
}
if (NoGuardN > 0) {
    nyGuardNote = "" + RecordCount(NoGuardN, "selection was", "selections were") + " segmented without repairing hot pixels on some frame, because\n"
        + "the z stack's background was not found on Channel " + d2s(NUC_CHANNEL, 0) + ", or is 3 or below:\n" + NoGuardNames;
    if (NucManyMethod != "Thresholding") nyGuardNote = nyGuardNote + "\nNuclei no brighter than the background could not be recognized there, so none were left out.";
    AddCompletionNote(nyGuardNote);
}
DroppedMasksNote();
if (MasksUnsaved > 0) {
    nyUnsavedNote = "MISMATCH: the nuclei of " + d2s(MasksUnsaved, 0)
        + " selections were found, but their Many_Nuclei_Mask was not saved (its size, planes or frames do not match the series)";
    AddCompletionNote(nyUnsavedNote);
}
if (RegionMismatch > 0) {
    nyRegionNote = "MISMATCH: " + d2s(RegionMismatch, 0)
        + " regions measured a different number of voxels on the frame than they hold";
    AddCompletionNote(nyRegionNote);
}
if (FrameOrderOnly == 1) {
    if (MasksOnly == 0) {
        AddCompletionNote("Reported in frame numbers, not seconds. Every slope is per frame, and its\n"
            + "column says so. Do not pool these rows with rows measured in seconds.");
    }
}
//The background's notes concern the intensity readouts alone
if (IntensityOn == 1) Nuc3BackgroundNotes();
//Two objectives or two z steps, or a metadata fault: said, as Dispersion 3D says it
if (VoxelDiffer > 0) {
    nyVoxNote = "" + RecordCount(VoxelDiffer, "selection has", "selections have") + " a different voxel size from the first one, "
        + VoxelFirst + ".\nFirst: " + VoxelDifferName
        + "\nEach was measured with its own. Check that you meant to use two objectives or z steps.";
    AddCompletionNote(nyVoxNote);
}
//The series whose frames were not registered, said and never refused
nyDriftNote = DriftNote(DriftRegistered, DriftPartly, DriftUnmeasured, DriftOff, DriftNone);
if (nyDriftNote != "") AddCompletionNote(nyDriftNote);
if (CellsSeen != PathList.length) {
    nyVisitNote = "MISMATCH: " + d2s(CellsSeen, 0)
        + " of " + d2s(PathList.length, 0) + " files were opened";
    AddCompletionNote(nyVisitNote);
}
if (RowsWritten != RowsExpected)
    AddCompletionNote("MISMATCH: a selection was neither skipped nor measured");
if (nResults != RowsWritten) {
    nyRowNote = "MISMATCH: the results table holds " + d2s(nResults, 0)
        + " rows, not the " + d2s(RowsWritten, 0) + " that were built";
    AddCompletionNote(nyRowNote);
}
//Every selection segmented saves one, measured or not, one with no nucleus included
nyMasksGot = MasksSaved + MasksUnsaved;
if (nyMasksGot != SeriesMasked)
    AddCompletionNote("MISMATCH: a segmented selection has no Many_Nuclei_Mask, and the reason was not recorded");
//The traces file beside the results, which the apps cannot read
if (TracePath != "") ExtraFileEnd(OutputKind);

WriteNuc4ManySettings();

/* The Log holds a finished run's progress and nothing else, every record in
 * the notes, so it can close. The Results table closes inside WriteResultsCSV,
 * between the save and its window. Save masks only ends on the block's
 * MasksOnlyEnd instead, after the settings and the record entry, and writes no
 * results file.
 */
close("Log");
if (MasksOnly == 1) {
    MasksOnlyEnd(MasksSaved);
    exit;
}
//_Many nuclei 3D T Results.csv, or _Many nuclei 3D T-<Mask> Results.csv, in its own folder. The
//count the end-of-run window says is the selections measured, not the rows
nyResults = MeasureResultsName();
WriteResultsCSV(nyResults, CellsMeasured);
exit;


// =====================================================================
//                            Measurement
// =====================================================================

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

/* One series: open it, hold it to what every series must be
 * (Series4DUsable), find its nuclei on every frame and measure them there
 * (Nuc4ManyFrames), save them as Many_Nuclei_Mask with the series' planes and
 * frames, then one row per channel measured (BuildRow) and, with Time traces,
 * its frames (WriteTraceRows).
 *
 * MANY_NUCLEI_MASK FOR EVERY SELECTION SEGMENTED, one with no nucleus on any
 * frame included, since Object tracking reads its stamps off the first
 * selection's mask: the series as Original Image again, so the block saves its
 * size, planes, frames, calibration, interval and stamps, stamped
 * FluoroMAP.Mask.Objects "many", FluoroMAP.Mask.Run with the run's mark and
 * FluoroMAP.Mask.Method, as Many nuclei T stamps its own.
 *
 * Skipped by name (SkipCell), never measured on a guess: a series that is not
 * what the first one is, one at another rate than the first in seconds, one
 * with no nucleus on any frame, its mask saved, and one whose numbers would
 * pass 65,535 on a frame, the most a 16-bit mask holds, which saves nothing.
 * One with no mask saved when the run measures in one is skipped by name too,
 * and one whose background does not read on a channel measured on some frame
 * while the background is taken off (RecordBackgroundSkip): the nuclei of both
 * are still found on every frame and saved.
 */
function MeasureOne(index) {
    CleanName = NameList[index];
    close("*");
    OpenZipPlain(PathList[index]);
    //The block's name for the selection open now, which its mask functions read
    rename("Original Image");
    getDimensions(moW, moH, moC, moZ, moT);
    moGood = Series4DUsable();
    if (moGood == 0) {
        DropOldMask("Many_Nuclei_Mask", index);
        return;
    }

    /* REGISTRATION (Setup's drift correction): the frames are measured as they
     * are, and whether they were registered is the series' own stamp (the
     * block's DriftStateOf), tallied for each series measured, or masked in a
     * Save masks only run (DriftSetting, DriftNote).
     */
    moDrift = DriftStateOf();

    //Every series at the first one's rate, in seconds, within 1% (Timecourse's rule)
    if (FrameOrderOnly == 0) {
        if (MasksOnly == 0) {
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
    }

    //Channel identity, by the slice labels at z = 1, t = 1
    BuildTimecourseChannelPositions(moC);
    selectImage("Original Image");
    getVoxelSize(moVw, moVh, moVd, moUnit);
    //A voxel size other than the first selection's, counted and named
    I3NoteVoxel(moVw, moVh, moVd);

    /* IN A MASK, the selection's own, with its planes and frames: one not saved,
     * or not fitting the series, is counted and named (OpenRunMask,
     * Timecourse's), and the nuclei are still found on every frame and saved.
     * Held whole as "Series Mask", each frame's planes cut from it as
     * "Selection Mask", which Nuc3ManyMeasureParts reads.
     */
    moMasked = OpenRunMask(index);
    moMeasure = 1;
    if (MasksOnly == 1) moMeasure = 0;
    if (moMasked < 0) moMeasure = 0;
    moParts = 1;
    if (moMasked == 1) {
        selectImage("Selection Mask");
        rename("Series Mask");
        moParts = 3;
    }

    selectImage("Original Image");
    rename("Many nuclei 3D T series");
    moSeries = getImageID();
    SeriesSearched++;
    Nuc4ManyFrames(moSeries, moT, moMeasure, moParts, moMasked);
    close("Original Image");
    close("Selection Mask");
    //The run's mask is closed before the nuclei are saved: the budget holds one whole-series mask's share
    close("Series Mask");
    if (NucTManyOver > 0) {
        DropOldMask("Many_Nuclei_Mask", index);
        close("Nucleus Frames");
        SkipCell("its image has more than 65,535 nuclei on frame " + d2s(NucTManyOver, 0) + ", which is more than a 16-bit mask can number");
        return;
    }

    selectImage("Nucleus Frames");
    run("Select None");
    Property.set("FluoroMAP.Mask.Objects", "many");
    Property.set("FluoroMAP.Mask.Run", NucleusRunMark);
    //How the nuclei were made, on the file: nothing reads it yet
    moMethod = "Thresholding";
    if (NucManyMethod != "Thresholding") moMethod = CellposeLabel(NucManyMethod);
    Property.set("FluoroMAP.Mask.Method", moMethod);
    selectImage(moSeries);
    rename("Original Image");
    moSaved = SaveSelectionMaskHere("Nucleus Frames", "Many_Nuclei_Mask", NUC_CHANNEL, index);
    close("Nucleus Frames");
    SeriesMasked++;
    if (moSaved == 1) MasksSaved++;
    else {
        MasksUnsaved++;
        DropOldMask("Many_Nuclei_Mask", index);
    }
    if (SeriesFound == 0) {
        //Skipped once: a selection already named for its missing mask is not named again
        if (moMasked >= 0) {
            NoNucleusSeries++;
            SkipCell("no nucleus at or above the smallest nucleus on any frame");
        }
        return;
    }
    SeriesWithNucleus++;

    //Taking the background off: every channel measured needs each frame's
    if (SeriesBgSkip == 1) {
        RecordBackgroundSkip(CleanName);
        moMeasure = 0;
    }
    //The drift tally: the series measured, or masked when only masks are saved
    moTally = moMeasure;
    if (MasksOnly == 1) moTally = 1;
    if (moTally == 1) {
        if (moDrift == "Registered") DriftRegistered++;
        else if (moDrift == "Partly registered") DriftPartly++;
        else if (moDrift == "Not measured") DriftUnmeasured++;
        else if (moDrift == "Off") DriftOff++;
        else DriftNone++;
    }
    if (moMeasure == 0) return;

    //Each frame's time, the clock the slopes are taken against (ClockAt)
    N4Clock = newArray(moT);
    for (mt = 0; mt < moT; mt++) {
        mtAt = ClockAt(mt);
        N4Clock[mt] = mtAt;
    }
    for (mr = 0; mr < TraceRows; mr++) {
        BuildRow(mr);
        WriteTraceRows(mr);
    }
    CellsMeasured++;
    //The nuclei the outline cut on the frames of a series measured, no other
    NucManyCutN = NucManyCutN + SelCut;
    //The counts of frames measured, a measured series' alone (Nuc4ManyFrames keeps them per series)
    FramesMeasuredAll = FramesMeasuredAll + SelMeasured;
    //Its frames that read NA, segmented on none (the record's)
    FramesLeftOut = FramesLeftOut + moT - SelMeasured;
    if (SelEnds > 0) {
        NucManyEndN = NucManyEndN + SelEnds;
        Nuc3NoteEdge();
    }
}

/* EVERY FRAME OF THE SERIES nfSeries (an image ID, nfT frames): cut out as a
 * 3D selection, "Original Image" (FrameAs3D), its background read
 * (Read3DBackground, that frame's z stack field background), its nuclei found
 * by the 3D routine's own chain, unchanged (Nuc3ManyPipeline), and, unless
 * nfMeasure is 0, measured as the 3D routine measures a column, in nfParts
 * parts (Nuc3ManyMeasureParts: the whole selection, and with a mask In and
 * Outside from that frame's planes of "Series Mask", cut out as the "Selection
 * Mask" it reads). A FRAME WITH NO NUCLEUS IS MEASURED: its count and total
 * volume 0 (zero for nothing found). A frame that cannot
 * be cut or segmented is not, and reads NaN. While the background is taken
 * off, a frame whose background does not read on a channel measured sets
 * SeriesBgSkip, and no frame of the series is measured from then on: the
 * caller skips it by name, its nuclei still found on every frame.
 *
 * Each frame's nuclei go into frame t of "Nucleus Frames", 16-bit, NUMBERED
 * THROUGH THE IMAGE ON THAT FRAME (NucTImageBase, Nuc4ManyAddFrame): each label
 * plus the nuclei of the same image's selections found before on that frame, so
 * a frame's labels start at 1 and no two nuclei of a frame of an image share a
 * number. A frame whose numbers would pass 65,535 is left 0 and named in
 * NucTManyOver, its first such frame, which the caller skips the selection for.
 *
 * The nuclei the outline cut, measured or left out, are counted over the run on
 * every frame they were found on; what is counted of the frames measured is
 * kept per series (SelMeasured, SelEnds, the nuclei on the stack's first or last
 * plane), so a series not measured in the end adds none of it. Sets SeriesFound
 * (the frames with a nucleus) and fills TraceVals and PartPixels
 * (Nuc4ManyFrameValues).
 */
function Nuc4ManyFrames(nfSeries, nfT, nfMeasure, nfParts, nfMasked) {
    TraceFrames = nfT;
    PartFrameCount = nfT;
    TraceVals = newArray(TraceRows * TrRead.length * 3 * nfT);
    Array.fill(TraceVals, NaN);
    PartPixels = newArray(2 * nfT);
    SeriesFound = 0;
    SeriesBgSkip = 0;
    SelMeasured = 0;
    SelEnds = 0;
    SelCut = 0;
    NucTManyOver = 0;
    nfNone = 0;
    selectImage(nfSeries);
    getDimensions(nfW, nfH, nfC, nfZ, nfN);
    close("Nucleus Frames");
    newImage("Nucleus Frames", "16-bit black", nfW, nfH, 1, nfZ, nfT);
    nfBase = NucTImageBase(CleanName, nfT);
    for (nft = 1; nft <= nfT; nft++) {
        FramesSearched++;
        nfCut = FrameAs3D(nfSeries, nft);
        if (nfCut != 1) {
            Nuc4ManyFrameFailed(nft, "the frame could not be cut out of the series");
            continue;
        }
        //This frame's background, its z stack field background cut to the frame
        Read3DBackground();
        if (nfMeasure == 1) {
            if (Nuc3Subtract == 1) {
                for (nfb = 0; nfb < MeasureChans.length; nfb++) {
                    nfbCh = MeasureChans[nfb];
                    if (isNaN(BgSub3D[nfbCh - 1])) SeriesBgSkip = 1;
                }
            }
            if (SeriesBgSkip == 1) nfMeasure = 0;
        }
        NucCpFrame = nft;
        if (NucCpPass[0] == 1) NucTCpFrameLine(nft, nfT);
        nfOk = Nuc3ManyPipeline(0);
        if (!nfOk) {
            Nuc4ManyFrameFailed(nft, NucFailReason);
            Nuc3CloseWork();
            close("Original Image");
            continue;
        }
        nfLines = split(NucManyAnswer, "\n");
        nfHead = split(nfLines[0], "|");
        NucManyLeftN = NucManyLeftN + parseInt(nfHead[6]);
        NucCpDimN = NucCpDimN + NucCpDim;
        nfAt = nfBase + nft - 1;
        nfOff = NucTImageCounts[nfAt];
        if (nfOff + NucObjects > 65535) {
            if (NucTManyOver == 0) NucTManyOver = nft;
            Nuc3CloseWork();
            close("Original Image");
            continue;
        }
        NucTImageCounts[nfAt] = nfOff + NucObjects;
        nfEnds = 0;
        if (NucObjects > 0) {
            Nuc4ManyAddFrame(nft, nfZ, nfOff);
            SeriesFound++;
            FramesFound++;
            for (nfl = 1; nfl < nfLines.length; nfl++) {
                nfF = split(nfLines[nfl], ",");
                if (parseInt(nfF[3]) == 1) SelCut++;
                if (parseInt(nfF[1]) == 1) nfEnds++;
                else if (parseInt(nfF[2]) == NucPlanes) nfEnds++;
            }
        } else {
            FramesNoNucleus++;
            nfNone++;
        }
        if (nfMeasure == 1) {
            //That frame's planes of the run's mask, as the z stack the parts read
            if (nfMasked == 1) {
                close("Selection Mask");
                selectImage("Series Mask");
                run("Select None");
                run("Duplicate...", "title=[Selection Mask] duplicate frames=" + d2s(nft, 0));
            }
            Nuc3ManyMeasureParts(nfParts);
            Nuc4ManyFrameValues(nft);
            SelMeasured++;
            SelEnds = SelEnds + nfEnds;
        }
        Nuc3CloseWork();
        close("Original Image");
    }
    if (nfNone > 0) SeriesNoNucleusFrames++;
}

/* The nuclei found on the frame open now ("Nucleus labels", a 16-bit z stack
 * labelled 1..K) into frame afT of "Nucleus Frames", each label plus afOff, the
 * nuclei already numbered on that frame: the offset on every nucleus's voxels
 * first ("Nuclei mask", 0/255, made afOff), then both plane by plane.
 * imageCalculator without "stack" acts on the current plane of each, so each
 * plane is added to its plane of that frame alone. The frame's planes start at
 * 0, and the caller holds the labels under 65,536.
 */
function Nuc4ManyAddFrame(afT, afZ, afOff) {
    if (afOff > 0) {
        close("Nuc Many Ones");
        selectImage("Nuclei mask");
        run("Select None");
        run("Duplicate...", "title=[Nuc Many Ones] duplicate");
        run("Divide...", "value=255 stack");
        run("16-bit");
        run("Multiply...", "value=" + d2s(afOff, 0) + " stack");
    }
    for (afz = 1; afz <= afZ; afz++) {
        selectImage("Nucleus labels");
        setSlice(afz);
        selectImage("Nucleus Frames");
        Stack.setPosition(1, afz, afT);
        imageCalculator("Add", "Nucleus Frames", "Nucleus labels");
        if (afOff > 0) {
            selectImage("Nuc Many Ones");
            setSlice(afz);
            selectImage("Nucleus Frames");
            Stack.setPosition(1, afz, afT);
            imageCalculator("Add", "Nucleus Frames", "Nuc Many Ones");
        }
    }
    close("Nuc Many Ones");
    selectImage("Nucleus Frames");
    Stack.setPosition(1, 1, 1);
}

//A frame the chain could not segment: counted, the first named with why
function Nuc4ManyFrameFailed(nffT, nffWhy) {
    FramesFailed++;
    if (FailFirst == "") FailFirst = CleanName + ", frame " + d2s(nffT, 0) + " - " + nffWhy;
}

/* THE NUCLEI NUMBERED THROUGH THE IMAGE ON EACH FRAME (as
 * Object tracking reads them): the 2D routine's NucImageOffset with a count a
 * frame. Where the counts of the image of selection ibName ("<Condition>
 * Selection <n> <image>", CleanName), ibT frames, start in NucTImageCounts: a
 * block of ibT counts, frame 1 first, each the nuclei already numbered on that
 * frame in the same condition and image, made at 0 for an image not seen
 * before. The image's key is the 2D routine's, its condition and image
 * (ResultsLabelPattern), with its frames, so the image is looked up once a
 * selection, not once a frame.
 */
function NucTImageBase(ibName, ibT) {
    ibLab = "" + MakeLabel(1, 1, ibName);
    ibRe = ResultsLabelPattern();
    ibKey = replace(ibLab, ibRe, "$3") + "|" + replace(ibLab, ibRe, "$5") + "|" + d2s(ibT, 0);
    for (ib = 0; ib < NucTImageKeys.length; ib++) {
        if (NucTImageKeys[ib] == ibKey) return NucTImageStart[ib];
    }
    ibStart = NucTImageCounts.length;
    NucTImageKeys = Array.concat(NucTImageKeys, ibKey);
    NucTImageStart = Array.concat(NucTImageStart, ibStart);
    NucTImageCounts = Array.concat(NucTImageCounts, newArray(ibT));
    return ibStart;
}

/* Frame nvfT's readouts into TraceVals: for each row (each channel measured,
 * or one, Channel1, with no intensity readout), each readout region traced
 * (TrRead) and each part some readout is ticked for, the 3D routine's
 * Nuc3ManyValue with that frame's own background (Bg3D, Read3DBackground on the
 * frame; 0 when the operator is not subtracting). Then the In and Outside
 * parts' voxels on that frame, for PartFramesWith.
 */
function Nuc4ManyFrameValues(nvfT) {
    for (nvr = 0; nvr < TraceRows; nvr++) {
        nvfBg = 0;
        if (MeasureChans.length > 0) {
            if (Nuc3Subtract == 1) {
                nvfCh = MeasureChans[nvr];
                nvfBg = BgSub3D[nvfCh - 1];
            }
        }
        for (nvj = 0; nvj < TrRead.length; nvj++) {
            for (nvp = 0; nvp < 3; nvp++) {
                if (PartWant[nvp] != 1) continue;
                nvfV = Nuc3ManyValue(TrRead[nvj], nvp, nvr, nvfBg);
                nvfAt = Nuc4TraceAt(nvr, nvj, nvp);
                nvfAt = nvfAt + nvfT - 1;
                TraceVals[nvfAt] = nvfV;
            }
        }
    }
    for (nvp = 1; nvp < 3; nvp++) PartPixels[(nvp - 1) * TraceFrames + nvfT - 1] = CellRgN[nvp * 3];
}

/* Where the trace of row taRow (its index among the channels measured),
 * traced readout region taJ and part taPart starts in TraceVals: a block of
 * TraceFrames values, frame 1 first
 */
function Nuc4TraceAt(taRow, taJ, taPart) {
	taOut = ((taRow * TrRead.length + taJ) * 3 + taPart) * TraceFrames;
	return taOut;
}

//That block as an array of its own, a value per frame, NaN where there is none
function Nuc4TraceOf(toRow, toJ, toPart) {
	toAt = Nuc4TraceAt(toRow, toJ, toPart);
	toEnd = toAt + TraceFrames;
	toOut = Array.slice(TraceVals, toAt, toEnd);
	return toOut;
}

/* One row of the series open now, row brR (its channel MeasureChans[brR], or
 * Channel1 with no intensity readout), into the buffer (RowLabels,
 * RowValues): every summary ticked of every readout region and part ticked, in
 * SumCol's order, each from its trace by the block's OverTimeValues against
 * N4Clock (seconds, or frame indices), RateScale making a slope per minute or
 * per frame. Then Frame_Count_3D, the frames measured, and each part's frames
 * measured with a voxel in it. Every column on every row, NaN where there is no
 * value: a column first written on a late row backfills the earlier ones with
 * 0. The row's values go into the buffer in one concat.
 */
function BuildRow(brR) {
    brN = TrRead.length;
    brSums = newArray(brN * 24 + 1);
    Array.fill(brSums, NaN);
    for (brj = 0; brj < brN; brj++) {
        for (brp = 0; brp < 3; brp++) {
            if (PartWant[brp] != 1) continue;
            brTrace = Nuc4TraceOf(brR, brj, brp);
            brEight = OverTimeValues(brTrace, N4Clock, RateScale);
            for (brk = 0; brk < 8; brk++) brSums[(brj * 3 + brp) * 8 + brk] = brEight[brk];
        }
    }
    brCh = 1;
    if (MeasureChans.length > 0) brCh = MeasureChans[brR];
    brLabel = MakeLabel(brCh, 1, CleanName);
    RowLabels = Array.concat(RowLabels, brLabel);
    brRow = newArray(SumCol.length);
    for (bc = 0; bc < SumCol.length; bc++) {
        brV = NaN;
        brJ = SumTr[bc];
        brP = SumPart[bc];
        if (brJ >= 0) brV = brSums[(brJ * 3 + brP) * 8 + SumSum[bc]];
        if (brJ < 0) {
            brV = SelMeasured;
            if (brP > 0) brV = PartFramesWith(brP);
        }
        brRow[bc] = brV;
    }
    RowValues = Array.concat(RowValues, brRow);
    RowsWritten++;
}

/* The buffer emptied into the Results table, once, after the pass. RowValues
 * holds SumCol.length numbers per label, so row r column k is at
 * r * SumCol.length + k and every row writes every column by construction.
 * The Label first on each row; saveAs writes the rest in creation order.
 */
function FlushRows() {
	run("Clear Results");
	frCols = SumCol.length;
	for (fr = 0; fr < RowLabels.length; fr++) {
		setResult("Label", fr, RowLabels[fr]);
		for (fk = 0; fk < frCols; fk++) {
			frAt = fr * frCols + fk;
			frV = RowValues[frAt];
			setResult(SumCol[fk], fr, frV);
		}
	}
	updateResults();
}

/* THE COLUMNS, and the only place they exist, fixed before the first series:
 * for each readout in the 3D catalogue's order with a box ticked, its column
 * (Nuc3ReadoutCols), each part ticked (Total, In mask, Outside mask), each
 * summary ticked (OverTimeNames' order), the block's
 * ReadoutColumn(OverTimeColumn(column, k, frames), part): Nuclei_Count_Mean_3D,
 * Nuclei_Mean_Intensity_Slope_per_min_in_<Mask>_3D. Then the accounting,
 * unticked and always written: Frame_Count_3D and each part's
 * Frame_Count_in_<Mask>_3D where some readout is ticked for it.
 *
 * Beside each column what it holds: SumTr the traced region (-1 a frame count),
 * SumPart the part, SumSum the summary. The traced regions (TrRead the readout,
 * TrRegion its region's letter, TrName its column) are every region of every
 * readout with a box ticked in any part, measured in every part some readout is
 * ticked for (PartWant), so the time traces carry each in each part. TraceRows
 * is the rows a selection writes. With Save masks only there are none.
 */
function BuildNuc4ManyColumns() {
    TraceRows = MeasureChans.length;
    if (TraceRows < 1) TraceRows = 1;
    TrRead = newArray(0);
    TrRegion = newArray(0);
    TrName = newArray(0);
    PartWant = newArray(3);
    SumCol = newArray(0);
    SumTr = newArray(0);
    SumPart = newArray(0);
    SumSum = newArray(0);
    if (MasksOnly == 1) return;
    for (bt = 0; bt < NrKey.length; bt++) {
        btAny = ReadoutPart(ReadTicks[bt], 0) + ReadoutPart(ReadTicks[bt], 1) + ReadoutPart(ReadTicks[bt], 2);
        if (btAny == 0) continue;
        btCols = Nuc3ReadoutCols(bt);
        btRegions = NrRegions[bt];
        for (btR = 0; btR < btCols.length; btR++) {
            btJ = TrRead.length;
            btLetter = substring(btRegions, btR, btR + 1);
            btName = btCols[btR];
            TrRead = Array.concat(TrRead, bt);
            TrRegion = Array.concat(TrRegion, btLetter);
            TrName = Array.concat(TrName, btName);
            for (btP = 0; btP < 3; btP++) {
                btOn = ReadoutPart(ReadTicks[bt], btP);
                if (btOn != 1) continue;
                PartWant[btP] = 1;
                for (btS = 0; btS < 8; btS++) {
                    btSum = ReadoutPart(OverTimeTick, btS);
                    if (btSum != 1) continue;
                    btStem = OverTimeColumn(btName, btS, FrameOrderOnly);
                    btCol = ReadoutColumn(btStem, btP);
                    SumCol = Array.concat(SumCol, btCol);
                    SumTr = Array.concat(SumTr, btJ);
                    SumPart = Array.concat(SumPart, btP);
                    SumSum = Array.concat(SumSum, btS);
                }
            }
        }
    }
    SumCol = Array.concat(SumCol, "Frame_Count_3D");
    SumTr = Array.concat(SumTr, -1);
    SumPart = Array.concat(SumPart, 0);
    SumSum = Array.concat(SumSum, -1);
    for (btP = 1; btP < 3; btP++) {
        if (PartWant[btP] != 1) continue;
        btCol = ReadoutColumn("Frame_Count_3D", btP);
        SumCol = Array.concat(SumCol, btCol);
        SumTr = Array.concat(SumTr, -1);
        SumPart = Array.concat(SumPart, btP);
        SumSum = Array.concat(SumSum, -1);
    }
}

/* A selection skipped, named with why in the end-of-run window (the twelve
 * first), and counted. Called by Series4DUsable, OpenRunMask and MeasureOne.
 */
function SkipCell(reason) {
    scLine = "  " + CleanName + " - " + reason;
    if (CellsSkipped < 12) SkipNames = SkipNames + scLine + "\n";
    if (CellsSkipped == 12) SkipNames = SkipNames + "  ...and more\n";
    CellsSkipped++;
}

/* THE TIME TRACES FILE, only when the Output row asked for it (the block's
 * ExtraFileStart, "" and nothing written for Population): _Many nuclei 3D T
 * Traces.csv beside the results, Label (the results row's), Frame from 1, the
 * clock (OverTimeClockHead: Time_s, or Time_frames counted from 0 as Timecourse
 * counts them), Region in a mask (Total, In mask, Outside mask), then each
 * traced region's column under its own name, part-free, since Region says the
 * part. Never through an ImageJ table: Table.set stops a headless run.
 */
function StartTraceFile() {
    TracePath = "";
    if (OutputKind != "traces") return;
    stClock = OverTimeClockHead(FrameOrderOnly);
    stHead = "Label,Frame," + stClock;
    if (MeasureMask != "") stHead = stHead + ",Region";
    for (st = 0; st < TrName.length; st++) stHead = stHead + "," + TrName[st];
    TracePath = ExtraFileStart(OutputKind, stHead);
}

/* One row's frames: a line per part measured and frame, the whole selection's
 * frames first, then In mask's and Outside mask's, NaN where a readout has no
 * value (a frame that could not be segmented among them). Built into one string
 * and written once per row (ExtraFileRow), since File.append opens and closes
 * the file on every call.
 */
function WriteTraceRows(wtR) {
    if (TracePath == "") return;
    wtCh = 1;
    if (MeasureChans.length > 0) wtCh = MeasureChans[wtR];
    //Quoted once and reused: CsvText returns a string
    wtLabel = MakeLabel(wtCh, 1, CleanName);
    wtLabel = CsvText(wtLabel);
    wtWords = newArray("Total", "In mask", "Outside mask");
    wtRows = newArray(0);
    wtRowN = 0;
    for (wtp = 0; wtp < 3; wtp++) {
        if (PartWant[wtp] != 1) continue;
        wtRegion = "";
        if (MeasureMask != "") wtRegion = "," + wtWords[wtp];
        for (wt = 0; wt < TraceFrames; wt++) {
            wtTime = ClockAt(wt);
            wtLine = wtLabel + "," + d2s(wt + 1, 0) + "," + d2s(wtTime, 4) + wtRegion;
            for (wtj = 0; wtj < TrRead.length; wtj++) {
                wtAt = Nuc4TraceAt(wtR, wtj, wtp);
                wtV = TraceVals[wtAt + wt];
                wtLine = wtLine + "," + d2s(wtV, 6);
            }
            wtRows[wtRowN] = wtLine;
            wtRowN++;
        }
    }
    //Each row a list element, joined once: a string added to row by row is copied whole at every add
    wtJoined = "";
    if (wtRowN > 0) wtJoined = String.join(Array.trim(wtRows, wtRowN), "\n");
    ExtraFileRow(TracePath, wtJoined);
}


// =====================================================================
//  The frame on screen  --  a selection and a frame drawn at random
// =====================================================================

/* THE FRAME THE WINDOWS SHOW, as Original Image, hidden, a 3D selection as the
 * 3D routine's Open3DImage leaves its column: nsDraw 0 the selection and frame
 * shown last (VisIndex, VisFrame), re-opened for a re-render; nsDraw 1 another
 * selection drawn at random among the series acquired as one file (the block's
 * PickRandomIndex, merged series passed over), another than the last where
 * there is another, and a frame of it drawn at random, another than the last on
 * the same series. A series that cannot be read is passed over for another, and
 * the run stops when none can be. Nuclei 3D T's Nuc4ShowFrame.
 */
function Nuc4ManyShowFrame(nsDraw) {
    if (nsDraw == 0) {
        nsKept = Nuc4ManyOpenFrame(VisIndex, VisFrame, -1, 0);
        if (nsKept == 1) return;
    }
    nsLastIndex = VisIndex;
    nsLastFrame = VisFrame;
    nsNative = 0;
    for (ns = 0; ns < PathList.length; ns++) {
        if (SeriesMerged[ns] == 0) nsNative++;
    }
    nsTries = 0;
    nsOk = 0;
    while (nsOk == 0) {
        nsTries++;
        if (nsTries > 200) {
            close("*");
            exit("None of these series could be opened for a preview.\n \n"
                + "Each has only one plane or one frame, no outline saved with it, or no\n"
                + "pixel size in microns. Segmentation does not save such files in\n"
                + "Timecourse 3D Selections.");
        }
        nsAt = PickRandomIndex();
        if (SeriesMerged[nsAt] == 1) continue;
        nsAvoid = 0;
        if (nsNative > 1) {
            if (nsTries < 100) {
                if (nsAt == nsLastIndex) nsAvoid = 1;
            }
        }
        if (nsAvoid == 1) continue;
        nsOk = Nuc4ManyOpenFrame(nsAt, 0, nsLastIndex, nsLastFrame);
    }
}

/* Series noIndex opened hidden (timed, RefOpenMs, for what the readouts sheet
 * says the run takes), its channels read through their labels
 * (BuildTimecourseChannelPositions), then frame noFrame cut out as Original
 * Image (FrameAs3D) and the series closed, and that frame's background read
 * (Read3DBackground), which the hot-pixel guard and the hole fill need. noFrame
 * 0 draws the frame at random, another than noLastFrame when the series is
 * noLastIndex. Sets VisIndex, VisFrame, VisFrames and RefIndex. 1, or 0 with
 * nothing open when the series has one plane or one frame, no outline, no voxel
 * depth or no micron calibration.
 */
function Nuc4ManyOpenFrame(noIndex, noFrame, noLastIndex, noLastFrame) {
    /* Never close("*"): the Smart settings pages hold a search's stacks open,
     * hidden, while they open another frame. What this opens it closes by ID
     */
    close("Original Image");
    CleanName = NameList[noIndex];
    noT0 = getTime();
    open(PathList[noIndex]);
    RefOpenMs = getTime() - noT0;
    RefIndex = noIndex;
    rename("Many nuclei 3D T series");
    noSeries = getImageID();
    getDimensions(noW, noH, noC, noZ, noT);
    getVoxelSize(noPw, noPh, noPd, noUnit);
    noFits = 1;
    if (noZ < 2) noFits = 0;
    if (noT < 2) noFits = 0;
    if (Overlay.size < 1) noFits = 0;
    if (!(noPd > 0)) noFits = 0;
    noMicron = IsMicronUnit(noUnit);
    if (!noMicron) noFits = 0;
    if (noFits == 0) {
        selectImage(noSeries);
        close();
        return 0;
    }
    BuildTimecourseChannelPositions(noC);
    noAt = noFrame;
    if (noAt < 1) {
        noTries = 0;
        noAt = noLastFrame;
        while (noAt == noLastFrame) {
            noAt = floor(random * noT) + 1;
            if (noAt > noT) noAt = noT;
            noTries++;
            if (noIndex != noLastIndex) noLastFrame = -1;
            if (noTries >= 50) noLastFrame = -1;
        }
    }
    if (noAt > noT) noAt = noT;
    noCut = FrameAs3D(noSeries, noAt);
    selectImage(noSeries);
    close();
    if (noCut != 1) return 0;
    selectImage("Original Image");
    Read3DBackground();
    VisIndex = noIndex;
    VisFrame = noAt;
    VisFrames = noT;
    //Whose labels and flows Cellpose keeps (Nuc3CpLabels)
    NucCpFrame = noAt;
    selectImage("Original Image");
    return 1;
}

/* Assess different image: another selection and another frame, drawn at
 * random (Nuc4ManyShowFrame), in place of the block's HandleImageNav, whose
 * LoadRandomImage opens with OpenImage, which refuses a z or time axis.
 * Nothing on the pass that leaves the loop.
 */
function Nuc4ManyHandleNav() {
    if (ImageNav != "Assess different image") return;
    if (Checkpoint == MeasureCheckpoint) return;
    close("Original Image");
    Nuc4ManyShowFrame(1);
}

/* Nuc3HasBackground: 1 when the first selection's background reads on every
 * channel it carries on every frame, so the readouts sheet offers to take it
 * off, as Nuclei 3D decides from its first selection. With its z stack field
 * background stamped (FluoroMAP.Background.Stack.Method), every frame's value
 * of every channel read off the stamp; cut before it, frame 1's reading on
 * the column (Read3DBackground). Intensity 3D T's survey into Nuclei 3D's
 * Nuc3HasBackground. Opened hidden and closed; batch mode is restored as it
 * was.
 */
function Nuc4SurveyBackground() {
	Nuc3HasBackground = 1;
	sbWasBatch = is("Batch Mode");
	setBatchMode(true);
	close("*");
	open(PathList[0]);
	rename("Original Image");
	CleanName = NameList[0];
	getDimensions(sbW, sbH, sbC, sbZ, sbT);
	BuildTimecourseChannelPositions(sbC);
	sbField = Property.get("FluoroMAP.Background.Stack.Method");
	if (sbField != "") {
		for (sb = 0; sb < ChannelsDetected; sb++) {
			if (ChannelUsed[sb] != 1) continue;
			sbKey = "FluoroMAP.Background.Stack.Channel" + d2s(sb + 1, 0);
			sbText = Property.get(sbKey);
			sbVals = split(sbText, ",");
			if (sbVals.length != sbT) Nuc3HasBackground = 0;
			for (sbt = 0; sbt < sbVals.length; sbt++) {
				sbV = parseFloat(sbVals[sbt]);
				if (isNaN(sbV)) Nuc3HasBackground = 0;
			}
		}
	} else {
		rename("Series Image");
		sbId = getImageID();
		sbOk = FrameAs3D(sbId, 1);
		if (sbOk == 0) Nuc3HasBackground = 0;
		if (sbOk == 1) {
			Read3DBackground();
			for (sb = 0; sb < ChannelsDetected; sb++) {
				if (ChannelUsed[sb] != 1) continue;
				if (isNaN(BgSub3D[sb])) Nuc3HasBackground = 0;
			}
		}
	}
	close("*");
	if (!sbWasBatch) setBatchMode(false);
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

/* What the run will take, in words for the readouts sheet: the memory the
 * largest selection needs of what ImageJ can use (Memory4DText), the
 * selections left out as too large, and the time, about so many minutes:
 * every selection's opening at the shown selection's rate (bytes a
 * millisecond, RefOpenMs) and every frame's segmentation and regions at the
 * shown frame's (voxels a millisecond, RefFrameMs, the last render of the
 * preview window), each scaled by the selection's size. The channels add
 * little: each region is read once a channel, its nucleus found once. An
 * estimate, said as one.
 */
function Nuc4NeedsText() {
	inOut = Memory4DText();
	if (Big4DN > 0) {
		inBig = d2s(Big4DN, 0) + " larger than that are left out, and listed when the run ends";
		if (Big4DN == 1) inBig = "1 larger than that is left out, and listed when the run ends";
		inOut = inOut + "\n" + inBig;
	}
	inRefBytes = Dim4DW[RefIndex] * Dim4DH[RefIndex] * Dim4DC[RefIndex] * Dim4DZ[RefIndex] * Dim4DT[RefIndex] * Dim4DB[RefIndex];
	inRefVox = Dim4DW[RefIndex] * Dim4DH[RefIndex] * Dim4DZ[RefIndex];
	inMs = 0;
	for (nk = 0; nk < PathList.length; nk++) {
		if (SeriesMerged[nk] == 1) continue;
		inBytes = Dim4DW[nk] * Dim4DH[nk] * Dim4DC[nk] * Dim4DZ[nk] * Dim4DT[nk] * Dim4DB[nk];
		inVox = Dim4DW[nk] * Dim4DH[nk] * Dim4DZ[nk];
		inMs = inMs + RefOpenMs * inBytes / maxOf(1, inRefBytes);
		inMs = inMs + Dim4DT[nk] * RefFrameMs * inVox / maxOf(1, inRefVox);
	}
	inMin = inMs / 60000;
	inTime = "Measuring takes under a minute, timed on the frame shown";
	if (inMin >= 1) inTime = "Measuring takes about " + d2s(round(inMin + 0.4999), 0) + " min, timed on the frame shown";
	inOut = inOut + "\n" + inTime;
	return inOut;
}


// =====================================================================
//  The sheets  --  the nuclear channel, the segmentation, the readouts
// =====================================================================

/* The first sheet: the channel the nuclei are found in, beside a frame's middle
 * plane (Nuc3ShowCell), and Smart settings or Segmentation settings, the 3D
 * routine's sheet in this program's words. The readouts are asked last
 * (Nuc4ManyReadoutsDialog), once the operator has seen the nuclei the settings
 * find. A harness answers through Nuc4ManySetupScripted (channel=<index>,
 * button=<label>).
 */
function SetupDialog() {
    sdChoices = 0;
    for (sd = 0; sd < ChannelsDetected; sd++) {
        if (ChannelUsed[sd] == 1) sdChoices++;
    }
    if (sdChoices == 0) {
        close("*");
        exit("No channels were found in the series.");
    }
    sdOn = newArray(ChannelsDetected);
    if (NUC_CHANNEL > 0) sdOn[NUC_CHANNEL - 1] = 1;
    sdRef = 0;
    if (isOpen("Original Image")) {
        selectImage("Original Image");
        sdRef = getImageID();
    }
    /* The settings by search or by hand, Smart settings first, by hand first when
     * Repeat analysis applied settings to this experiment, since a search would
     * find its own (as Mito morphology 3D orders its two)
     */
    sdNote = "Finds every nucleus in 3D inside each selection on every frame, then counts them and measures their volume and, on the channels you choose, their intensity. Each readout is then summarized "
        + "over time\nSmart settings shows a range of settings, a page each, to choose the best from. Segmentation settings sets them by hand beside a frame's planes";
    sdButtons = "{ label: 'Smart settings', check: true }, { label: 'Segmentation settings', check: true }";
    if (AppliedNoteLine != "") sdButtons = "{ label: 'Segmentation settings', check: true }, { label: 'Smart settings', check: true }";
    //Under Cellpose no Smart settings: Continue alone, to the preview window
    if (NucManyMethod != "Thresholding") {
        sdModel = CellposeLabel(NucManyMethod);
        sdNote = "Finds every nucleus in 3D inside each selection on every frame with " + sdModel + ", then counts them and measures their volume and, on the channels you choose, their intensity. Each readout is then summarized over time";
        sdButtons = "{ label: 'Continue', check: true }";
    }
    if (MeasureMask != "") sdNote = sdNote + "\nIn mask and Outside mask measure inside and outside " + MeasureMask + " on each frame";
    if (MergedSelections > 0) {
        sdNote = sdNote + "\nSeries merged from separate files have no frame interval, so they are skipped (" + d2s(MergedSeriesCount, 0) + " of these " + d2s(MergedSeriesCount + NativeSeriesCount, 0)
            + ")";
    }
    sdRows = ChannelSheetRow("channel", "Nuclear channel",
        "The channel the nuclei are found in, inside each selection, on every frame. Pressing one shows it on the frame beside",
        0, sdOn, sdRef, "");
    sdSpec = "{ title: 'Many nuclei 3D T', note: " + EndOfRunQuote(sdNote)
        + ", banner: " + EndOfRunQuote(AppliedNoteLine)
        + ", refuse: ''"
        + ", rows: [" + sdRows + "], buttons: [ " + sdButtons + " ]";
    sdPlace = SheetPlace();
    sdSpec = sdSpec + sdPlace + " }";
    sdOut = SheetAsk("OptionsSheet.show(" + sdSpec + ")", Nuc4ManySetupScripted);
    sdLines = split(sdOut, "\n");
    NUC_CHANNEL = ChannelRowPick(sdLines, "channel");
    sdButton = GetStoredParameter(sdLines, "button");
    Nuc3Smart = 0;
    if (sdButton == "Smart settings") Nuc3Smart = 1;
    //A row of one always holds a choice, so only a harness's answer gets here
    if (NUC_CHANNEL < 1) {
        close("*");
        exit("No nuclear channel was chosen.");
    }
}

/* The column on screen while the channel is chosen: its middle plane, each
 * channel stretched on its own inside the outline, channels separable, opened
 * on NUC_CHANNEL, as Other structure 3D shows its column. Display range only.
 * setDisplayMode throws on a single-image window, hence the channel-count
 * guard. Not placed here: this runs inside batch mode, with no window yet.
 */
function Nuc3ShowCell() {
    selectImage("Original Image");
    SelectionROI();
    getDimensions(scW, scH, scC, scZ, scT);
    scMid = floor((scZ + 1) / 2);
    if (scMid < 1) scMid = 1;
    if (scC > 1) {
        for (scK = 1; scK <= scC; scK++) {
            Stack.setPosition(scK, scMid, 1);
            resetMinAndMax();
            autoBrightnessContrast();
        }
        scShow = ActualChannel(NUC_CHANNEL);
        if (scShow > scC) scShow = 1;
        Stack.setPosition(scShow, scMid, 1);
        Stack.setDisplayMode("color");
    } else {
        setSlice(scMid);
        resetMinAndMax();
        autoBrightnessContrast();
    }
    //Duplicate would crop to the outline
    run("Select None");
    //A scrolling tool: a drawing tool would leave a selection on the image
    setTool("hand");
}

/* One window, top right, as large as the dialog leaves room for.
 *
 * A local shadow of the block's PlaceSourceWindow / PlacePreviewWindow, which
 * place a pair of half-screen panes at y=0. Those copies are called by every
 * measurement routine and by LoadRandomImage inside the block itself, so
 * restyling them here would restyle five macros nobody asked about. This macro
 * shows one window, so it takes the space two would have shared.
 *
 * sized, then measured, then moved. setLocation(x, y, w, h) is a request -
 * ImageJ fits the canvas and packs the frame around it - so what comes back is
 * whatever the image's aspect ratio allows. Measuring and then placing against
 * the right edge is what pins it to the corner whatever it packed to; the
 * two-argument setLocation moves without re-packing.
 */
function PlaceNucPreview(title) {
    if (!isOpen(title)) return;
    selectWindow(title);
    pnW = screenWidth * 0.60;
    pnH = screenHeight * 0.92;
    setLocation(screenWidth - pnW, 0, pnW, pnH);
    getLocationAndSize(pnX, pnY, pnActualW, pnActualH);
    setLocation(screenWidth - pnActualW, 0);
}

// =====================================================================
//  The preview window  --  the same in every nuclei program
// =====================================================================

/* THE PREVIEW WINDOW, Puncta count's: MeasurePreview in "Shared scripts/
 * Measurement windows.js", beside one picture. The nuclei programs share these
 * functions word for word, and each builds its own fields and picture.
 *
 * ONE WINDOW ACROSS THE RENDERS. Re-render overlay and Assess different image
 * leave it up, grayed, and the next showing goes into it (NvOpen). Re-render
 * overlay keeps the picture too, its pixels and overlay replaced in place, so
 * it keeps its place and its zoom (NvPicKept). Another selection is another
 * picture. Accept and Smart settings close both. So does a showing of another
 * kind, one with nothing outlined, which gets a window of its own.
 *
 * THE COLORS ARE THE SMART SETTINGS WINDOW'S: the channel in gray, stretched
 * inside the selection, its edge yellow, and what would be measured filled
 * opaque magenta, which the window's Hide button takes off to show the signal.
 */
var NvOpen = false;
var NvShape = "";
var NvPicKept = false;
var NvPicId = 0;
//What the window's fields were typed as, by position, and the red line a typed value earned (NvField)
var NvTyped = newArray(0);
var NvRefuse = "";
//A program with two ways of working: their buttons as spec text (the preview's modes), "" for none, and the one marked on the press, its index as text
var NvModes = "";
var NvMode = "";
//The picture's title while the next one is drawn
var NV_PIC_BUSY = "Preview - drawing";
//The window's buttons. The loop and the settings files compare these words
var PV_RERENDER = "Re-render overlay";
var PV_NEXT = "Assess different image";
var PV_ACCEPT = "Accept settings and measure all images";
var NAV_SMART = "Smart settings";
//The line under Preview's buttons while the kept window waits
var PV_BUSY = "Finding the nuclei...";
var PV_BUSY_NEXT = "Opening a different image...";

/* The picture nvpTitle, hidden, onto the screen: into the one already up after
 * a re-render of the same selection, else in a window of its own at the top
 * right. Leaves batch mode, which disposes of every other hidden image.
 */
function NvPlace(nvpTitle) {
    if (NvPicKept) {
        NvPicKept = NvPicInPlace(nvpTitle);
        if (!NvPicKept) {
            if (isOpen(NvPicId)) {
                selectImage(NvPicId);
                close();
            }
        }
    }
    if (NvPicKept) {
        selectImage(NvPicId);
        setBatchMode(false);
        return;
    }
    selectWindow(nvpTitle);
    setBatchMode(false);
    PlaceNucPreview(nvpTitle);
    selectWindow(nvpTitle);
    NvPicId = getImageID();
}

/* The hidden picture nviTitle into the one on screen, then closed: its pixels
 * and its overlay, the window untouched. By pixels because one selection's
 * picture is the same size from render to render. False, with the hidden one
 * still open, when it is not, or when the one on screen has gone.
 */
function NvPicInPlace(nviTitle) {
    if (!isOpen(NvPicId)) return false;
    selectWindow(nviTitle);
    nviNext = getImageID();
    nviOut = eval("script", "(function() { var WM = Packages.ij.WindowManager;"
        + " var a = WM.getImage(" + d2s(NvPicId, 0) + "), b = WM.getImage(" + d2s(nviNext, 0) + ");"
        + " if (a == null || b == null) return 'gone';"
        + " var w = b.getWidth(), h = b.getHeight(), n = b.getStackSize();"
        + " if (a.getWidth() != w || a.getHeight() != h || a.getStackSize() != n) return 'differs';"
        + " if (a.getBitDepth() != 24 || b.getBitDepth() != 24) return 'differs';"
        + " var S = Packages.java.lang.System, len = (w * h) | 0;"
        + " if (n == 1) S.arraycopy(b.getProcessor().getPixels(), 0, a.getProcessor().getPixels(), 0, len);"
        + " else for (var k = 1; k <= n; k++) S.arraycopy(b.getStack().getPixels(k | 0), 0, a.getStack().getPixels(k | 0), 0, len);"
        + " a.setOverlay(b.getOverlay());"
        + " a.updateAndDraw();"
        + " return 'ok'; })();");
    if (nviOut != "ok") return false;
    selectImage(nviNext);
    close();
    nviOut = eval("script", "Packages.ij.WindowManager.getImage(" + d2s(NvPicId, 0) + ").setTitle('" + nviTitle + "'); 'ok';");
    return true;
}

/* After a press of the window, under cover again: the picture nvlTitle stays on
 * screen, under a title of its own so the next can be built under this one,
 * when the window does and the same selection is drawn again (nvlAgain 1).
 * Closed otherwise.
 */
function NvLeave(nvlTitle, nvlAgain) {
    setBatchMode(true);
    NvPicKept = false;
    if (nvlAgain == 1) {
        if (NvOpen) {
            if (isOpen(nvlTitle)) {
                nvlOut = eval("script", "Packages.ij.WindowManager.getImage(" + d2s(NvPicId, 0) + ").setTitle('" + NV_PIC_BUSY + "'); 'ok';");
                if (nvlOut == "ok") NvPicKept = true;
            }
        }
    }
    if (!NvPicKept) close(nvlTitle);
}

/* The kept window closed when the preview ends or stops with it up. Closed by
 * the operator meanwhile, grayed, the run stops, as on any closing.
 */
function NvClose() {
    if (!NvOpen) return;
    NvOpen = false;
    nvcOut = NvCall("'' + PreviewLive.close();");
    if (nvcOut == "CANCEL") {
        close("*");
        exit;
    }
}

/* One showing of the window, and the button pressed. nvaSections the fields,
 * spec text (NvSection); nvaWarn its red lines and nvaSum and nvaKey what the
 * render found, a line an entry; nvaHide the Hide button's word, "" for none, over the
 * overlay entries named nvaEntry; nvaSmart 1 for the Smart settings button;
 * nvaScripted a harness's answer in the operator's place, "" for none, with
 * no window built. The fields as typed are left in NvTyped. Every call is kept
 * in the Java property fluoromap.sheet.last, as SheetAsk keeps one.
 */
function NvAsk(nvaTitle, nvaWarn, nvaSum, nvaKey, nvaSections, nvaHide, nvaEntry, nvaSmart, nvaScripted) {
    nvaHideText = "null";
    if (nvaHide != "") nvaHideText = "{label: " + EndOfRunQuote(nvaHide) + ", prefix: " + EndOfRunQuote(nvaEntry) + "}";
    //A showing of the same kind goes into the window kept up
    nvaShape = nvaTitle + "|" + nvaHide;
    nvaFresh = "true";
    if (NvOpen) {
        if (nvaShape == NvShape) nvaFresh = "false";
    }
    NvShape = nvaShape;
    nvaOthers = "";
    if (nvaSmart == 1) nvaOthers = EndOfRunQuote(NAV_SMART);
    nvaWarnText = NvLines(nvaWarn);
    nvaSumText = NvLines(nvaSum);
    nvaKeyText = NvLines(nvaKey);
    nvaWays = "";
    if (NvModes != "") nvaWays = ", modes: " + NvModes;
    nvaPlace = SheetPlace();
    nvaSpec = "{title: " + EndOfRunQuote(nvaTitle)
        + ", warnings: [" + nvaWarnText + "], summary: [" + nvaSumText + "], key: [" + nvaKeyText + "]"
        + nvaWays + ", sections: [" + nvaSections + "]"
        + ", fresh: " + nvaFresh + ", hide: " + nvaHideText
        + ", labels: {rerender: " + EndOfRunQuote(PV_RERENDER) + ", next: " + EndOfRunQuote(PV_NEXT)
        + ", accept: " + EndOfRunQuote(PV_ACCEPT) + ", others: [" + nvaOthers + "]"
        + ", busy: " + EndOfRunQuote(PV_BUSY) + ", busyNext: " + EndOfRunQuote(PV_BUSY_NEXT) + "}"
        + ", image: " + d2s(NvPicId, 0) + ", channel: 0, lo: [], hi: [], bright: 0"
        + nvaPlace + ", scripted: ''}";
    nvaCall = "MeasurePreview.show(" + nvaSpec + ")";
    nvaOld = call("java.lang.System.setProperty", "fluoromap.sheet.last", nvaCall);
    nvaOut = nvaScripted;
    if (nvaScripted == "") {
        nvaOut = NvCall("(function() { try { return '' + " + nvaCall + "; } catch (e) { return 'ERROR|' + e; } })();");
        if (nvaOut == "") nvaOut = "ERROR|no answer";
    }
    if (nvaOut == "CANCEL") {
        close("*");
        exit;
    }
    nvaButton = "";
    if (nvaOut == "HEADLESS") {
        close("*");
        exit("The preview needs a screen, and this ImageJ is running without one.");
    }
    if (!startsWith(nvaOut, "ERROR|")) {
        nvaLines = split(nvaOut, "\n");
        nvaButton = GetStoredParameter(nvaLines, "button");
    }
    nvaKnown = 0;
    if (nvaButton == PV_RERENDER) nvaKnown = 1;
    if (nvaButton == PV_NEXT) nvaKnown = 1;
    if (nvaButton == PV_ACCEPT) nvaKnown = 1;
    if (nvaButton == NAV_SMART) nvaKnown = nvaSmart;
    if (nvaKnown == 0) {
        NvClose();
        close("*");
        exit("The preview window failed:\n \n" + nvaOut);
    }
    //The presses the window stays up for. A harness's answers put none up
    NvOpen = false;
    if (nvaScripted == "") {
        if (nvaButton == PV_RERENDER) NvOpen = true;
        if (nvaButton == PV_NEXT) NvOpen = true;
    }
    NvMode = GetStoredParameter(nvaLines, "mode");
    //A pattern in brackets keeps an emptied field's place, which a plain separator drops
    nvaText = GetStoredParameter(nvaLines, "values");
    NvTyped = split(nvaText, "(;)");
    NvRefuse = "";
    return nvaButton;
}

//Lines nvnLines as the entries of a JavaScript array, the empty ones left out
function NvLines(nvnLines) {
    nvnOut = "";
    for (nvn = 0; nvn < nvnLines.length; nvn++) {
        if (nvnLines[nvn] == "") continue;
        if (nvnOut != "") nvnOut = nvnOut + ", ";
        nvnOut = nvnOut + EndOfRunQuote(nvnLines[nvn]);
    }
    return nvnOut;
}

//One headed section of fields, nvsRows its rows as spec text (NvRow, NvBox)
function NvSection(nvsHead, nvsRows) {
    nvsOut = "{heading: " + EndOfRunQuote(nvsHead) + ", rows: [" + nvsRows + "]}";
    return nvsOut;
}

//One number's row, shown to every digit it holds and at least nvrLeast places
function NvRow(nvrLabel, nvrValue, nvrLeast, nvrUnit, nvrHint) {
    nvrPlaces = ShownPlaces(nvrValue, nvrLeast);
    nvrText = d2s(nvrValue, nvrPlaces);
    nvrOut = "{label: " + EndOfRunQuote(nvrLabel) + ", value: " + EndOfRunQuote(nvrText)
        + ", unit: " + EndOfRunQuote(nvrUnit) + ", hint: " + EndOfRunQuote(nvrHint) + "}";
    return nvrOut;
}

//One checkbox's row, answering 1 or 0
function NvBox(nvbLabel, nvbOn, nvbHint) {
    nvbTick = "false";
    if (nvbOn == 1) nvbTick = "true";
    nvbOut = "{label: " + EndOfRunQuote(nvbLabel) + ", value: " + nvbTick + ", unit: '', hint: " + EndOfRunQuote(nvbHint) + ", check: true}";
    return nvbOut;
}

/* Field nvfAt as typed (NvTyped), a number from nvfLo, or above it when nvfOver
 * is 1, to nvfHi. Anything else gives back nvfWas, the value in force, and puts
 * nvfMust, what it must be, in the window's red line (NvRefuse).
 */
function NvField(nvfAt, nvfWas, nvfLo, nvfOver, nvfHi, nvfMust) {
    nvfV = NaN;
    if (nvfAt < NvTyped.length) {
        nvfText = NvTyped[nvfAt];
        nvfV = parseFloat(nvfText);
    }
    nvfOk = 1;
    if (isNaN(nvfV)) nvfOk = 0;
    if (nvfOk == 1) {
        if (nvfV < nvfLo) nvfOk = 0;
        if (nvfV > nvfHi) nvfOk = 0;
        if (nvfOver == 1) {
            if (nvfV == nvfLo) nvfOk = 0;
        }
    }
    if (nvfOk == 1) return nvfV;
    if (NvRefuse == "") NvRefuse = nvfMust + ". The value before it is kept";
    return nvfWas;
}

//Checkbox nvkAt's answer, or nvkWas with none
function NvTick(nvkAt, nvkWas) {
    if (nvkAt >= NvTyped.length) return nvkWas;
    nvkText = NvTyped[nvkAt];
    nvkV = parseInt(nvkText);
    if (isNaN(nvkV)) return nvkWas;
    if (nvkV == 1) return 1;
    return 0;
}

/* A setting's unit with the same number in pixels, which says how it sits
 * against the sampling: nvuV of nvuUnit at nvuPx a pixel, "(off)" at 0 when
 * nvuOff is 1
 */
function NvUnit(nvuV, nvuUnit, nvuPx, nvuOff) {
    if (nvuOff == 1) {
        if (nvuV <= 0) return nvuUnit + "  (off)";
    }
    if (!(nvuPx > 0)) return nvuUnit;
    nvuN = nvuV / nvuPx;
    nvuPlaces = 1;
    if (nvuN >= 100) nvuPlaces = 0;
    nvuOut = nvuUnit + "  = " + d2s(nvuN, nvuPlaces) + " px";
    return nvuOut;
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

//A call into "Shared scripts/Measurement windows.js", as the Smart settings pages load it, and what it answers
function NvCall(nvcCode) {
    nvcAnswer = Nuc3WindowsCall(nvcCode);
    return nvcAnswer;
}

/* THE PREVIEW, until the operator accepts it or chooses another selection: the
 * column's planes tiled with every nucleus filled (Nuc3BuildPreview) beside a
 * window of the settings (NvAsk), Puncta count's layout. Re-render overlay finds
 * the nuclei again at the settings typed, Assess different image opens another
 * frame (Nuc4ManyHandleNav), Smart settings runs the search (Nuc3ManySearch)
 * from the values typed, and Accept measures every selection. UNDER CELLPOSE
 * (NucManyMethod) the window has Flow smoothing across and in z, Smallest
 * nucleus and the edge rule, over a line naming the model and the size it runs
 * at, and no Smart settings: Re-render overlay applies the last two to the kept
 * nuclei without running Cellpose, and a new Flow smoothing builds them again
 * from its kept flows without its network (Nuc3CpLabels).
 *
 * The image is one frame, cut out of a series (Nuc4ManyShowFrame), and Assess
 * different image draws another selection and another frame, so the settings are
 * seen on bleached frames as well as bright ones. Each render's nuclei and
 * regions are timed (RefFrameMs) for what the readouts sheet says the run takes.
 *
 * A value that is not a number in its range keeps the one before it, said in
 * red on the next showing, and Accept with one shows the window again. A harness
 * answers through Nuc4ManySegmentationScripted, one answer per
 * showing, the showings separated by "|": button=<label>, then on a line of its
 * own values=<the rows, in the window's order, by ;>,
 * a box 1 or 0. Past its end, the
 * operator.
 */
function Nuc4ManyVisualizationLoop() {
    nvlAnswers = newArray(0);
    if (Nuc4ManySegmentationScripted != "") nvlAnswers = split(Nuc4ManySegmentationScripted, "|");
    nvlAt = 0;
    Checkpoint = NUC3_VISUALIZING;
    MeasureCheckpoint = "Measurement";
    ImageNav = "Re-render image";
    nvlSmart = 1;
    nvlModel = "";
    if (NucManyMethod != "Thresholding") {
        nvlSmart = 0;
        nvlModel = CellposeLabel(NucManyMethod);
        nvlSize = NucCpSizeWords();
        nvlModel = "" + nvlModel + ". " + nvlSize;
    }
    /* The first render of each frame is timed, its nuclei and its regions, for
     * what the readouts sheet says the run takes (Nuc4NeedsText). A later one of
     * the same frame reuses the finder's local mean, or Cellpose's nuclei
     */
    nvlFresh = 1;
    while (Checkpoint == NUC3_VISUALIZING) {
        setBatchMode(true);
        if (!isOpen("Original Image")) Nuc4ManyShowFrame(0);
        nvlT0 = getTime();
        nvlOk = Nuc3ManyPipeline(1);
        if (nvlOk) Nuc3ManyMeasureParts(1);
        if (nvlFresh == 1) RefFrameMs = getTime() - nvlT0;
        nvlFresh = 0;
        nvlCircle = 0;
        if (nvlOk) {
            Nuc3ManyFill();
            nvlCircle = Nuc3BuildPreview(NucManySizeUm3);
        }
        nvlShow = "Original Image";
        if (nvlOk) {
            if (isOpen("Nucleus preview")) nvlShow = "Nucleus preview";
        }
        if (nvlShow == "Original Image") Nuc3ShowCell();
        else close("Original Image");
        NvPlace(nvlShow);

        nvlCut = 0;
        nvlEnds = 0;
        nvlLines = split(NucManyAnswer, "\n");
        for (nvll = 1; nvll < nvlLines.length; nvll++) {
            nvlF = split(nvlLines[nvll], ",");
            if (parseInt(nvlF[3]) == 1) nvlCut++;
            if (parseInt(nvlF[1]) == 1) nvlEnds++;
            else if (parseInt(nvlF[2]) == NucPlanes) nvlEnds++;
        }
        nvlLeft = 0;
        if (nvlLines.length > 0) {
            nvlHeadF = split(nvlLines[0], "|");
            if (nvlHeadF.length > 6) nvlLeft = parseInt(nvlHeadF[6]);
        }
        nvlSummary = "Nuclei found on frame " + d2s(VisFrame, 0) + " of " + d2s(VisFrames, 0) + ": " + d2s(NucObjects, 0);
        nvlCutText = "";
        if (nvlCut > 0) nvlCutText = "Cut by the selection's edge, only the part inside measured: " + d2s(nvlCut, 0);
        nvlLeftText = "";
        if (nvlLeft > 0) nvlLeftText = "Cut by the selection's edge and left out: " + d2s(nvlLeft, 0);
        nvlDimText = "";
        if (NucCpDim > 0) nvlDimText = "No brighter than the background and left out: " + d2s(NucCpDim, 0);
        nvlEndsText = "";
        if (nvlEnds > 0) nvlEndsText = "Reaching the stack's first or last plane: " + d2s(nvlEnds, 0);
        nvlAlert = "";
        if (!nvlOk) nvlAlert = "This selection has no usable outline. It will be skipped";
        else if (NucObjects == 0) nvlAlert = "No nucleus detected on this frame. Its count will be 0";
        nvlHide = "";
        nvlKey = "yellow = selection edge";
        if (NucObjects > 0) {
            nvlHide = "Hide nuclei";
            nvlKey = "magenta = nuclei, yellow = selection edge";
        }
        if (nvlCircle == 1) nvlKey = nvlKey + ", cyan circle = smallest nucleus";
        if (!nvlOk) {
            nvlHide = "";
            nvlKey = "";
        }
        nvlSections = Nuc3ManyPreviewFields();
        nvlScripted = "";
        if (nvlAt < nvlAnswers.length) {
            nvlScripted = nvlAnswers[nvlAt];
            nvlAt = nvlAt + 1;
        }
        nvlButton = NvAsk("Many nuclei 3D T - Channel " + d2s(NUC_CHANNEL, 0) + " preview", newArray(nvlAlert, NvRefuse), newArray(nvlModel, nvlSummary, nvlCutText, nvlLeftText, nvlDimText, nvlEndsText), newArray(nvlKey, ""),
            nvlSections, nvlHide, "Nuclei", nvlSmart, nvlScripted);
        Nuc3ManyTakePreview();
        //A harness's answer is not asked again, which would loop
        if (NvRefuse != "") {
            if (nvlScripted != "") {
                close("*");
                exit("Many nuclei 3D T stopped: " + NvRefuse);
            }
        }
        ImageNav = "Re-render image";
        if (nvlButton == PV_NEXT) ImageNav = "Assess different image";
        if (nvlButton == PV_ACCEPT) {
            if (NvRefuse == "") Checkpoint = MeasureCheckpoint;
        }

        //Hidden before the teardown, which a new selection would otherwise flash through
        nvlAgain = 0;
        if (nvlButton == PV_RERENDER) nvlAgain = 1;
        NvLeave(nvlShow, nvlAgain);
        Nuc3CloseWork();
        Nuc4ManyHandleNav();
        if (nvlButton == PV_NEXT) nvlFresh = 1;
        /* Smart settings from here: the search starts from the values just
         * typed, on the selection shown, and the preview comes back at the page
         * accepted, on the selection it was accepted on
         */
        if (nvlButton == NAV_SMART) {
            Nuc3ManySearch();
            nvlFresh = 1;
        }
    }
    NvClose();
    //What the finder kept for the next render is let go
    nvlFree = NucFinder3DCall("forget3d");
    Nuc3CloseWork();
    close("*");
}

/* The preview window's rows, in two headed sections. Nuc3ManyTakePreview reads
 * them back by position, so the two change together.
 */
function Nuc3ManyPreviewFields() {
    pfCube = "um" + fromCharCode(179);
    pfSplit = NvUnit(NucManySplitUm, "um", CellPxUm, 1);
    pfSize = NvUnit(NucManySizeUm3, pfCube, CellVoxUm3, 0);
    pfSize = replace(pfSize, " px", " voxels");
    pfSmooth = "px";
    if (NucManySmooth <= 0) pfSmooth = "px  (off)";
    pfAfter = "";
    if (NucManyMethod == "Thresholding") {
        pfFind = NvRow("Local intensity", NucManyLocal, 0, "", "sets how much brighter than its surroundings a voxel must be. Raise it if haze comes in");
        pfAfter = NvRow("Smoothing", NucManySmooth, 0, pfSmooth, "smooths the nuclei's edges in 3D. A large radius splits flat nuclei and joins crowded ones (0 = off)");
        pfAfter = pfAfter + ", " + NvRow("Nucleus split", NucManySplitUm, 0, pfSplit, "cuts nuclei that touch. Lower cuts more (0 = off)") + ", ";
    } else {
        pfFind = NvRow("Flow smoothing across", NucCpFlowUm[0], 0, "um", "smooths Cellpose's flows in each plane. More keeps haze out, too much joins neighbors (0 = off)");
        pfFind = pfFind + ", " + NvRow("Flow smoothing in z", NucCpFlowUm[1], 0, "um", "smooths them between planes (0 = off)");
    }
    pfAfter = pfAfter + NvRow("Smallest nucleus", NucManySizeUm3, 1, pfSize, "sets smallest allowed nucleus volume");
    pfAfter = pfAfter + ", " + NvBox("Leave out nuclei cut by the selection's edge", NucManyEdge, "off measures the part inside");
    //A text expression led by a function call is read as a number
    pfOut = "" + NvSection("Nucleus detection", pfFind) + ", " + NvSection("Postprocessing", pfAfter);
    return pfOut;
}

//The preview window's answer into the settings, by position (Nuc3ManyPreviewFields)
function Nuc3ManyTakePreview() {
    if (NucManyMethod == "Thresholding") {
        NucManyLocal = NvField(0, NucManyLocal, -1000000, 0, 1000000, "Local intensity must be a number");
        tpSmooth = NvField(1, NucManySmooth, 0, 0, 1000, "Smoothing must be a number, 0 or above");
        NucManySmooth = round(tpSmooth);
        NucManySplitUm = NvField(2, NucManySplitUm, 0, 0, 1000000, "Nucleus split must be a number, 0 or above");
        tpAt = 3;
    } else {
        NucCpFlowUm[0] = NvField(0, NucCpFlowUm[0], 0, 0, 1000000, "Flow smoothing across must be a number, 0 or above");
        NucCpFlowUm[1] = NvField(1, NucCpFlowUm[1], 0, 0, 1000000, "Flow smoothing in z must be a number, 0 or above");
        tpAt = 2;
    }
    NucManySizeUm3 = NvField(tpAt, NucManySizeUm3, 0, 0, 1000000000, "Smallest nucleus must be a number, 0 or above");
    NucManyEdge = NvTick(tpAt + 1, NucManyEdge);
}

/* The nuclei for the preview, as 255 or 0 a voxel in the stack "Nuc3 Preview
 * M", a line one voxel wide left open on the lower label's side where two meet
 * in a plane, so each nucleus stands apart in the fill, as the 2D program's
 * NmMaskOf draws them: a voxel is kept when its label is at least every other's
 * in its 3 x 3 neighborhood. Drawn before Nuc3BuildPreview, which fills it.
 */
function Nuc3ManyFill() {
    close("Nuc3 Preview M");
    close("Nuc3 Preview Lo");
    selectImage("Nucleus labels");
    run("Select None");
    run("Duplicate...", "title=[Nuc3 Preview M] duplicate");
    run("32-bit");
    run("Maximum...", "radius=1 stack");
    selectImage("Nucleus labels");
    run("Select None");
    run("Duplicate...", "title=[Nuc3 Preview Lo] duplicate");
    run("32-bit");
    //How far below the highest label around it, 0 for a voxel kept and for the background, which is taken off next
    imageCalculator("Subtract stack", "Nuc3 Preview M", "Nuc3 Preview Lo");
    selectImage("Nuc3 Preview M");
    setThreshold(-0.5, 0.5);
    run("Convert to Mask", "method=Default background=Dark black");
    selectImage("Nuc3 Preview Lo");
    setThreshold(0.5, 1e30);
    run("Convert to Mask", "method=Default background=Dark black");
    imageCalculator("AND stack", "Nuc3 Preview M", "Nuc3 Preview Lo");
    close("Nuc3 Preview Lo");
}

/* THE PICTURE BESIDE THE PREVIEW WINDOW, "Nucleus preview": the planes of the
 * nuclear channel tiled (Nuc3PlanesShown), each named by its number, gray and
 * stretched inside the outline over the whole stack, the selection's edge yellow
 * on each, overlay entries named "Cell". What would be measured is filled opaque magenta, as the 2D
 * previews fill it, on the overlay as one entry, "Nuclei", which the window's
 * Hide button takes off to show the signal: "Nucleus", the nucleus itself, or
 * what the caller drew first, "Nuc3 Preview M", 255 or 0 a voxel (Many nuclei
 * 3D's Nuc3ManyFill). Then a circle of the smallest nucleus, bpGuide cubic
 * microns, 1 returned when it was drawn (Nuc3DrawSizeGuide).
 */
function Nuc3BuildPreview(bpGuide) {
    close("Nucleus preview");
    if (!isOpen(NUC3_SIGNAL)) return 0;
    selectImage(NUC3_SIGNAL);
    run("Select None");
    getDimensions(bpW, bpH, bpC, bpZ, bpT);
    run("Z Project...", "projection=[Max Intensity]");
    rename("Nuc3 Preview Max");
    CellOutlineOn("Nuc3 Preview Max");
    autoBrightnessLinearFor(0);
    getMinAndMax(bpLo, bpHi);
    run("Select None");
    close("Nuc3 Preview Max");
    selectImage(NUC3_SIGNAL);
    run("Duplicate...", "title=[Nuc3 Preview RGB] duplicate");
    setMinAndMax(bpLo, bpHi);
    run("8-bit");
    run("Grays");
    run("RGB Color");
    bpHas = 0;
    if (NucObjects > 0) {
        if (isOpen("Nuc3 Preview M")) {
            bpHas = 1;
        } else if (isOpen("Nucleus")) {
            selectImage("Nucleus");
            run("Select None");
            run("Duplicate...", "title=[Nuc3 Preview M] duplicate");
            bpHas = 1;
        }
    }
    //Each plane named by its number, and the planes shown
    selectImage("Nuc3 Preview RGB");
    for (bpz = 1; bpz <= bpZ; bpz++) {
        setSlice(bpz);
        setMetadata("Label", "z " + d2s(bpz, 0));
    }
    bpList = Nuc3PlanesShown(bpZ);
    bpN = Nuc3ShownN;
    bpFont = maxOf(12, round(bpW / 10));
    bpCols = Nuc3TilePlanes("Nuc3 Preview RGB", "Nucleus preview", bpList, bpN, bpZ, " font=" + d2s(bpFont, 0) + " label");
    //The selection's edge on each plane, on the overlay: run("Draw") would take the toolbar's color
    bpFits = 1;
    selectImage("Original Image");
    getDimensions(bpOw, bpOh, bpOc, bpOz, bpOt);
    if (bpOw != bpW) bpFits = 0;
    if (bpOh != bpH) bpFits = 0;
    bpCell = SelectionROI();
    if (bpFits == 1) {
        if (bpCell) {
            getSelectionBounds(bpX, bpY, bpBw, bpBh);
            Roi.copy;
            selectImage("Nucleus preview");
            for (bpk = 0; bpk < bpN; bpk++) {
                bpAt = bpk % bpCols;
                bpDown = (bpk - bpAt) / bpCols;
                Roi.paste;
                Roi.move(bpX + bpAt * bpW, bpY + bpDown * bpH);
                Roi.setName("Cell");
                Overlay.addSelection(CellOutlineColor, 1);
                run("Select None");
            }
        }
    }
    selectImage("Original Image");
    run("Select None");
    //An opaque fill and no stroke, which would draw each nucleus a pixel wider
    if (bpHas == 1) {
        bpTiles = Nuc3TilePlanes("Nuc3 Preview M", "Nuc3 Preview F", bpList, bpN, bpZ, "");
        selectImage("Nuc3 Preview F");
        setThreshold(255, 255);
        run("Create Selection");
        resetThreshold();
        bpAny = selectionType();
        if (bpAny >= 0) {
            Roi.copy;
            run("Select None");
            selectImage("Nucleus preview");
            run("Select None");
            Roi.paste;
            Roi.setName("Nuclei");
            Overlay.addSelection("", 0, NucFillColor);
            run("Select None");
        }
        close("Nuc3 Preview F");
    }
    bpCircle = Nuc3DrawSizeGuide(bpGuide, bpW, bpH);
    selectImage("Nucleus preview");
    run("Select None");
    Overlay.show;
    return bpCircle;
}

/* Planes tpList, tpN of the tpZ of stack tpFrom, side by side as tpTo, the
 * tiles as near a square as they go, tpMore the montage's further options.
 * tpFrom is closed, and the tiles in a row are returned.
 */
function Nuc3TilePlanes(tpFrom, tpTo, tpList, tpN, tpZ, tpMore) {
    close(tpTo);
    selectImage(tpFrom);
    run("Select None");
    if (tpN < tpZ) {
        run("Make Substack...", "slices=" + tpList);
        rename("Nuc3 Preview Planes");
    } else {
        rename("Nuc3 Preview Planes");
    }
    tpCols = 1;
    if (tpN > 1) {
        tpCols = floor(sqrt(tpN));
        if (tpCols * tpCols < tpN) tpCols++;
        tpRows = floor(tpN / tpCols);
        if (tpRows * tpCols < tpN) tpRows++;
        run("Make Montage...", "columns=" + d2s(tpCols, 0) + " rows=" + d2s(tpRows, 0) + " scale=1 first=1 last=" + d2s(tpN, 0)
            + " increment=1 border=0" + tpMore);
    } else {
        run("Duplicate...", "title=[Nuc3 Preview One]");
    }
    rename(tpTo);
    close("Nuc3 Preview Planes");
    close(tpFrom);
    return tpCols;
}

/* The planes Nuc3BuildPreview shows, as Make Substack's list "3,4,5": from one
 * plane before the nucleus's first to one after its last (NucFirst, NucLast),
 * every plane of psZ when there is no nucleus, at most NUC3_MAX_PLANES spread
 * evenly over that range. Sets Nuc3ShownN.
 */
function Nuc3PlanesShown(psZ) {
    psFirst = 1;
    psLast = psZ;
    if (NucObjects > 0) {
        if (NucFirst > 0) {
            psFirst = maxOf(1, NucFirst - 1);
            psLast = minOf(psZ, NucLast + 1);
        }
    }
    psSpan = psLast - psFirst + 1;
    psStep = 1;
    if (psSpan > NUC3_MAX_PLANES) psStep = psSpan / NUC3_MAX_PLANES;
    psOut = "";
    Nuc3ShownN = 0;
    psPrev = 0;
    for (psk = 0; psk < NUC3_MAX_PLANES; psk++) {
        psAt = psFirst + floor(psk * psStep);
        if (psAt > psLast) break;
        if (psAt == psPrev) continue;
        if (psOut != "") psOut = psOut + ",";
        psOut = psOut + d2s(psAt, 0);
        psPrev = psAt;
        Nuc3ShownN++;
    }
    return psOut;
}

/* The size cutoff as the widest section of a ball of that volume, a cyan
 * overlay circle inset on the preview's first plane (dgW x dgH), so a number
 * in cubic microns can be held against the nucleus on screen. Not drawn when
 * it would fill more than half a plane. 1 when drawn.
 */
function Nuc3DrawSizeGuide(dgV, dgW, dgH) {
    if (!isOpen("Nucleus preview")) return 0;
    selectImage("Nucleus preview");
    if (!(dgV > 0)) return 0;
    dgR = pow(3 * dgV / (4 * PI), 1 / 3);
    dgD = 2 * dgR / CellPxUm;
    if (dgD > dgW / 2) return 0;
    if (dgD > dgH / 2) return 0;
    makeOval(GUIDE_INSET_PX, GUIDE_INSET_PX, dgD, dgD);
    Overlay.addSelection(GUIDE_COLOR, 1);
    run("Select None");
    return 1;
}

/* THE READOUTS SHEET, asked last, before the first series: the 3D routine's
 * readouts sheet with what a time series adds, top to bottom. The channels the
 * intensity readouts are measured on first, greyed until one of them is ticked;
 * the Output row, the central option (the block's OutputRow: Population, or Time
 * traces too, no Per object, since Object tracking follows the nuclei); the
 * readouts, three boxes each (ReadoutRows), the mask boxes greyed without a mask;
 * Subtract background, set in under them and greyed as the channels are
 * (Nuc3BackgroundRow); the block's Objects on the stack's first or last plane
 * (StackEndRow, Nuc3EdgeBlank), which closes the readouts; Timing, Timecourse's
 * clock and frame interval; and Over time, the block's eight summaries
 * (OverTimeRows), its sentence naming both rates, since the sheet does not
 * redraw while it is open. Its note says what the run needs (Nuc4NeedsText).
 * Measure, and Save masks only, which saves every selection's Many_Nuclei_Mask
 * with its planes and frames and measures nothing (MasksOnly).
 *
 * The boxes open as the 3D routine's do, all three of a ticked readout's with a
 * mask, or as Repeat analysis applied them, and Mean and Slope. With Measure,
 * no readout ticked, an intensity readout with no channel, no summary ticked,
 * or a time between frames that is not a number above 0 shows the sheet again
 * with its red line and every answer as left. A harness answers through
 * Nuc4ManyReadoutsScripted (output=, r<k>=1,0,1, channels=0,1, background=1,
 * stackend=1, clock=, interval=, overtime=, button=Measure), and a refused
 * answer stops the run.
 */
function Nuc4ManyReadoutsDialog() {
    rdTicks = Array.concat(newArray(0), NrOn);
    if (MeasureMask != "") {
        for (rd = 0; rd < rdTicks.length; rd++) {
            rdA = ReadoutPart(rdTicks[rd], 0);
            if (rdA == 1) rdTicks[rd] = "1,1,1";
        }
    }
    rdChans = newArray(ChannelsDetected);
    rdBg = 1;
    if (AppliedOn == 1) {
        if (AppliedReads.length == NrKey.length) rdTicks = AppliedReads;
        rdChans = AppliedChans;
        rdBg = AppliedBackground;
    }
    //The stack-end row opens on Measure them as found, or on what Repeat analysis applied
    rdEdge = AppliedEdgeBlank;
    rdOutput = "population";
    if (AppliedOutput == "traces") rdOutput = "traces";
    rdOver = "";
    if (AppliedOverTime != "") rdOver = AppliedOverTime;
    rdClockModes = newArray(CLOCK_SECONDS, CLOCK_FRAMES);
    rdIxClock = 0;
    if (AppliedClock != "") rdIxClock = TcSheetIndexOf(rdClockModes, AppliedClock);
    rdIntervalStart = MetaFrameIntervalS;
    if (rdIntervalStart <= 0) rdIntervalStart = 1;
    rdIntervalPlaces = 4;
    //A recorded interval under 0.01 s shows every decimal it needs: 0.00125 at four reads 0.0013, 4% off
    if (rdIntervalStart < 0.01) rdIntervalPlaces = ShownPlaces(rdIntervalStart, 4);
    //Used only where these series record none
    if (MetaFrameIntervalS <= 0 && AppliedIntervalS > 0) {
        rdIntervalStart = AppliedIntervalS;
        rdIntervalPlaces = ShownPlaces(rdIntervalStart, 4);
    }
    rdTxInterval = d2s(rdIntervalStart, rdIntervalPlaces);
    rdIntervalLine = "Your files have no frame interval, so this starts at 1";
    if (MetaFrameIntervalS > 0) {
        //At four decimals an interval of 0.00125 s would read 0.0013
        fsPlaces = 4;
        if (MetaFrameIntervalS < 0.01) fsPlaces = ShownPlaces(MetaFrameIntervalS, 4);
        rdIntervalLine = "Your files state " + d2s(MetaFrameIntervalS, fsPlaces) + " s between frames. Change it if that is wrong";
    }
    //The intensity readouts' rows, which the channels and the background need
    rdNeeds = "";
    for (rd = 0; rd < NrKey.length; rd++) {
        if (NrChan[rd] != 1) continue;
        if (rdNeeds != "") rdNeeds = rdNeeds + "|";
        rdNeeds = rdNeeds + "r" + d2s(rd, 0);
    }
    rdNote = "Each readout takes the selection's nuclei together on every frame, and the intensity readouts are measured on each channel chosen. Each summary ticked under Over time becomes a column, one row per selection per channel\nA frame "
        + "with no nucleus has a count of 0 and is included in every summary";
    if (MeasureMask != "") rdNote = rdNote + "\nIn mask and Outside mask count each nucleus with a voxel inside and outside " + MeasureMask + " on each frame";
    rdNeedsText = Nuc4NeedsText();
    rdNote = rdNote + "\n" + rdNeedsText;
    rdSlopeWords = "Slope is per minute, or per frame in Frame numbers only";
    rdRefuse = "";
    rdDone = 0;
    while (rdDone == 0) {
        //The channels first, above everything measured on them
        rdChanRow = ChannelSheetRow("channels", "Measure these channels",
            "The intensity readouts are measured on each channel chosen, a row each. The count and size readouts are the same on every row",
            1, rdChans, 0, "Choose a channel to measure first");
        rdChanRow = replace(rdChanRow, "kind: 'buttons',",
            "kind: 'buttons', needs: '" + rdNeeds + "', needsText: 'For the intensity readouts, so it needs one of them ticked',");
        //The Output row, the central option (the block's OutputRow)
        rdRow = OutputRow(0, 1, 0, rdOutput);
        rdRows = rdChanRow + ", " + rdRow;
        rdRow = ReadoutRows(NrLabel, NrHead, NrText, rdTicks);
        rdRows = rdRows + ", " + rdRow;
        rdBgRow = Nuc3BackgroundRow(rdBg, rdNeeds);
        if (rdBgRow != "") rdRows = rdRows + ", " + rdBgRow;
        //A nucleus on the stack's first or last plane, measured as found or its size and shape left blank (the block's)
        rdEdgeRow = StackEndRow(rdEdge);
        rdRows = rdRows + ", " + rdEdgeRow;
        //Timecourse's clock: what a slope is per, and the interval the seconds come from
        rdRows = rdRows + ", { key: 'timing', kind: 'section', head: 'Timing' }";
        rdRow = TcSheetButtonsRow("clock", "Report times and rates in", rdClockModes, rdIxClock,
            "Each slope is per minute, using each frame's time from the interval below",
            "Each slope is per frame, and its column name says so. Choose this when the speed of the change does not matter, not to avoid typing the interval", "");
        rdRows = rdRows + ", " + rdRow;
        rdRow = TcSheetNumberRow("interval", "Time between frames", rdTxInterval, "s", rdIntervalLine);
        rdRows = rdRows + ", " + rdRow;
        //The summaries, under the clock that names their slope
        rdRow = OverTimeRows(rdOver, rdIxClock);
        rdRow = replace(rdRow, "Slope is per minute", rdSlopeWords);
        rdRow = replace(rdRow, "Slope is per frame", rdSlopeWords);
        rdRows = rdRows + ", " + rdRow;
        rdSpec = "{ title: 'Many nuclei 3D T - readouts', note: " + EndOfRunQuote(rdNote)
            + ", banner: '', refuse: " + EndOfRunQuote(rdRefuse)
            + ", rows: [" + rdRows + "], buttons: [ { label: 'Measure', check: true }, { label: 'Save masks only', check: false } ]";
        rdPlace = SheetPlace();
        rdSpec = rdSpec + rdPlace + " }";
        rdOut = SheetAsk("OptionsSheet.show(" + rdSpec + ")", Nuc4ManyReadoutsScripted);
        rdLines = split(rdOut, "\n");

        //Read back as answered, so a sheet shown again shows what was there
        rdButton = GetStoredParameter(rdLines, "button");
        OutputKind = OutputChoice(rdLines, 0, 1, 0);
        rdOutput = OutputKind;
        ReadTicks = ReadoutTicks(rdLines, NrKey.length);
        rdTicks = ReadTicks;
        MeasureThis = ChannelRowTicks(rdLines, "channels");
        rdChans = MeasureThis;
        Nuc3BackgroundRead(rdLines);
        rdBg = Nuc3Subtract;
        Nuc3EdgeBlank = StackEndChoice(rdLines);
        rdEdge = Nuc3EdgeBlank;
        OverTimeTick = OverTimeTicks(rdLines);
        rdOver = OverTimeTick;
        rdIxClock = TcSheetIndexRead(rdLines, "clock", rdClockModes.length, rdIxClock);
        rdTxInterval = GetStoredParameter(rdLines, "interval");
        MasksOnly = 0;
        if (rdButton == "Save masks only") MasksOnly = 1;
        rdIntensity = 0;
        rdCount = 0;
        for (rd = 0; rd < NrKey.length; rd++) {
            rdOn = ReadoutPart(ReadTicks[rd], 0) + ReadoutPart(ReadTicks[rd], 1) + ReadoutPart(ReadTicks[rd], 2);
            rdCount = rdCount + rdOn;
            if (NrChan[rd] == 1) {
                if (rdOn > 0) rdIntensity = 1;
            }
        }
        rdChosen = 0;
        for (rd = 0; rd < ChannelsDetected; rd++) {
            if (MeasureThis[rd] == 1) rdChosen++;
        }
        rdV = parseFloat(rdTxInterval);
        rdSums = OverTimeCount(OverTimeTick);
        /* NO READOUT AND NO SUMMARY IS ALWAYS INCLUDED: none ticked shows the
         * sheet again with a red line. Save masks only measures nothing, so
         * asks for none of these
         */
        rdRefuse = "";
        if (MasksOnly == 0) {
            if (rdCount == 0) rdRefuse = "Tick a readout to measure first";
            else if (rdIntensity == 1) {
                if (rdChosen == 0) rdRefuse = "Choose a channel to measure first";
            }
            if (rdRefuse == "") {
                if (rdSums == 0) rdRefuse = "Tick a summary under Over time first";
            }
            if (rdRefuse == "") {
                if (isNaN(rdV) || rdV <= 0) rdRefuse = "Time between frames must be a number above 0";
            }
        }
        rdDone = 1;
        if (rdRefuse != "") {
            if (Nuc4ManyReadoutsScripted != "") {
                close("*");
                exit("Many nuclei 3D T stopped: " + rdRefuse);
            }
            rdDone = 0;
        }
    }
    FrameIntervalS = rdV;
    ClockMode = rdClockModes[rdIxClock];
    /* Save masks only measures nothing, so nothing measured is recorded as
     * ticked, it writes no traces, and it measures in no mask, as Many nuclei 3D's:
     * its settings go to the program's own folder, and its repeat settings
     * name no mask for a repeat to look for
     */
    if (MasksOnly == 1) {
        //The list built again with no mask, since a mask adds two readouts a repeat of this run would not know
        MeasureMask = "";
        MeasureMaskFrom = "";
        BuildNuc3ManyReadouts();
        for (rd = 0; rd < NrKey.length; rd++) ReadTicks[rd] = "0,0,0";
        MeasureThis = newArray(ChannelsDetected);
        Nuc3Subtract = 0;
        Nuc3EdgeBlank = 0;
        OutputKind = "population";
    }
    //The background acts on the intensity readouts alone
    if (rdIntensity == 0) Nuc3Subtract = 0;
}

/* The clock and the rate, settled once whichever way the sheets were answered
 * (Nuc4ManyReadoutsDialog, or a repeat, Nuc4ManyRepeatApply): frame order or
 * seconds, the rate a slope is multiplied to (60 for per minute, 1 for per
 * frame) and where the interval came from. A repeat takes the interval these
 * series record (RepeatFrameInterval).
 */
function Nuc4Settle() {
	FrameOrderOnly = 0;
	if (ClockMode == CLOCK_FRAMES) FrameOrderOnly = 1;
	if (isNaN(FrameIntervalS)) FrameIntervalS = 1;
	if (FrameIntervalS <= 0) FrameIntervalS = 1;
	//A repeat is measured at the interval these series record
	if (RepeatRun == 1) {
		if (FrameOrderOnly == 0) FrameIntervalS = RepeatFrameInterval(FrameIntervalS, 1 - MasksOnly);
	}
	RateScale = 60;
	if (FrameOrderOnly == 1) RateScale = 1;
	IntervalSource = "Entered by hand";
	if (FrameOrderOnly == 1) IntervalSource = "Not used - reported in frame numbers";
	else {
		if (MetaFrameIntervalS > 0) {
			if (abs(FrameIntervalS - MetaFrameIntervalS) <= minOf(0.00006, 0.01 * MetaFrameIntervalS)) IntervalSource = "Image metadata";
		}
	}
}


// =====================================================================
//                  Finding and measuring the nuclei
// =====================================================================
/* The 3D routine's (ManyNuclei 3D Measurement.ijm), each function a copy, held
 * identical by verify.sh's shared_names: the chain on a column, the parts, the
 * readouts and their values, Cellpose, and the Smart settings pages. A "column"
 * and a "selection" in their comments are a frame's here. Nuc3SmartImage alone
 * is this program's own, and the size pass (Nuc4ManyCpSample).
 */

//A selection segmented with the hot-pixel guard off, its background unread: counted, the first twelve named
function Nuc3NoteNoGuard() {
    ngLine = "" + CleanName;
    if (indexOf(NoGuardSeen, "|" + ngLine + "|") >= 0) return;
    NoGuardSeen = NoGuardSeen + ngLine + "|";
    if (NoGuardN < 12) {
        if (NoGuardNames == "") NoGuardNames = ngLine;
        else NoGuardNames = NoGuardNames + "\n" + ngLine;
    }
    if (NoGuardN == 12) NoGuardNames = NoGuardNames + "\n...and more";
    NoGuardN++;
}

/* The fewest voxels an object of mvUm3 cubic microns or more holds at a voxel
 * of mvVox cubic microns: kept AT OR ABOVE the cutoff, so 0.15 um3 at 0.0125
 * um3 a voxel is 12 voxels and 0.16 is 13. At least 1, which keeps every
 * object.
 */
function Os3MinVoxels(mvUm3, mvVox) {
    if (!(mvUm3 > 0)) return 1;
    if (!(mvVox > 0)) return 1;
    mvN = mvUm3 / mvVox;
    mvRound = round(mvN);
    if (abs(mvN - mvRound) < 0.000001) return maxOf(1, mvRound);
    mvOut = floor(mvN) + 1;
    return maxOf(1, mvOut);
}

//Every working image the segmentation and one selection's measurement make; Original Image is left
function Nuc3CloseWork() {
    close("Nuclei mask");
    close("Nucleus labels");
    close("Nucleus");
    close("Nucleus left out");
    close("Nucleus Label");
    close(NUC3_COLUMN);
    close(NUC3_SIGNAL);
    close(NUC3_SLAB);
    close("Cytoplasm");
    close("Nuc3FlatWork");
    close("Nuc3FlatRegion");
    close("Nuc3 Part Region");
    close("Nuc3 Part Column");
    close("Nuc3 Part Nucleus");
    close("Nuc3 Part Cytoplasm");
    close("Nuc3 Part Labels");
    close("Nuc3 Part Ones");
    close("Nuc3 Part Count");
    close("Nuc3 Shape");
    close("Selection Mask");
    close("Nucleus preview");
    close("Nuc3 Many Regions");
    close("Nuc3 Many Ones");
    close("Nuc3 Many In");
    close("Nuc3 Preview M");
}

/* THE NUCLEI OF ONE SELECTION, the same in the preview and the pass. On the
 * column of the selection open as
 * "Original Image":
 *
 *   0. the column, the outline filled on every plane (NUC3_COLUMN), and the
 *      nuclear channel through every plane ("Nuclei mask"), camera hot pixels
 *      repaired on the z stack's field background as Nuc3Pipeline repairs
 *      them, made 32-bit
 *   1. the compiled finder's chain3d (Shared scripts/Nucleus finder 3D.groovy)
 *      in the cell mask chain's broad mode: Detail size the
 *      column's larger side, so its local mean reaches past the stack's whole
 *      depth, Local intensity (NucManyLocal) on the finder's 2*sqrt scale, the
 *      seed off, NUC3_MANY_FIXED's blur, Global intensity, bridging and hole
 *      fill, Smoothing (NucManySmooth) over the finder's ball, and the split
 *      at NucManySplitUm. Every filter runs on the whole box and every
 *      statistic inside the column (the selection-only rule, the finder's
 *      column); the nuclei are found over the whole box, then clipped to the
 *      column: a nucleus the outline cuts keeps its part inside, or is
 *      dropped with NucManyEdge 1, and a part inside under the smallest
 *      nucleus is dropped. Every nucleus at or above the smallest nucleus is
 *      labelled 1..K in raster order (z, y, x) of its first voxel: "Nucleus
 *      labels", calibrated. NucObjects is K
 *      UNDER CELLPOSE (NucManyMethod sam or cyto3) step 1 is Cellpose's
 *      nuclei in true 3D over the whole box (Nuc3CpLabels), or the ones kept
 *      for this selection, then the finder's clip3d: the smallest nucleus,
 *      the numbering, the clip to the column and the edge rule, by the one
 *      method chain3d's clip runs, and no split or hole fill (Cellpose fills
 *      each nucleus's holes itself). No background enters Cellpose. A nucleus
 *      it drew no brighter than the background is dropped first
 *      (Nuc3CpDropDim)
 *   2. "Nuclei mask" made the nuclei, 0/255
 *
 * The field background is the stack's (Bg3D), which the hole fill is judged
 * against; with none the hole fill fills nothing. forPreview 1 also keeps the
 * repaired channel as NUC3_SIGNAL for the preview, and has the finder keep
 * this column's local mean for the next render. NucManyAnswer is the finder's
 * answer: a line per nucleus, "<label>,<first plane>,<last plane>,<1 when the
 * outline cut it>". NucFirst and NucLast are the first and last planes any
 * nucleus spans, NucOnEdge 1 when one reaches the stack's first or last.
 * Returns false with NucFailReason when the selection cannot be segmented.
 */
function Nuc3ManyPipeline(forPreview) {
    Nuc3CloseWork();
    NucObjects = 0;
    NucFirst = 0;
    NucLast = 0;
    NucOnEdge = 0;
    NucFailReason = "";
    NucManyAnswer = "";
    NucCpDim = 0;
    if (NUC_CHANNEL < 1) {
        NucFailReason = "no nuclear channel";
        return false;
    }
    selectImage("Original Image");
    getVoxelSize(mpPw, mpPh, mpPd, mpUnit);
    CellPxUm = mpPw;
    CellPhUm = mpPh;
    CellPdUm = mpPd;
    CellVoxUm3 = mpPw * mpPh * mpPd;
    mpHaveCell = SelectionROI();
    if (!mpHaveCell) {
        NucFailReason = "no outline in the overlay";
        return false;
    }
    getDimensions(mpW, mpH, mpC, mpZ, mpT);
    NucPlanes = mpZ;
    run("Select None");
    newImage(NUC3_COLUMN, "8-bit black", mpW, mpH, mpZ);
    mpIn = CellOutlineOn(NUC3_COLUMN);
    if (!mpIn) {
        NucFailReason = "the outline could not be placed on the z stack";
        return false;
    }
    setColor(255);
    for (mpz = 1; mpz <= mpZ; mpz++) {
        setSlice(mpz);
        fill();
    }
    run("Select None");
    setVoxelSize(CellPxUm, CellPhUm, CellPdUm, "micron");
    mpColId = getImageID();

    //0. The channel through every plane, its hot pixels repaired, 32-bit
    mpSlot = ActualChannel(NUC_CHANNEL);
    selectImage("Original Image");
    run("Select None");
    if (mpC > 1) run("Duplicate...", "title=[Nuclei mask] duplicate channels=" + d2s(mpSlot, 0));
    else run("Duplicate...", "title=[Nuclei mask] duplicate");
    run("Remove Overlay");
    selectImage("Original Image");
    run("Select None");
    mpBg = Bg3D[NUC_CHANNEL - 1];
    mpBgW = BgW3D[NUC_CHANNEL - 1];
    if (isNaN(mpBg)) {
        if (forPreview == 0) Nuc3NoteNoGuard();
    }
    mpHot = Repair3DHotPixels("Nuclei mask", mpBg, mpBgW);
    selectImage("Nuclei mask");
    run("Select None");
    run("32-bit");
    setVoxelSize(CellPxUm, CellPhUm, CellPdUm, "micron");
    mpRawId = getImageID();
    if (forPreview == 1) {
        run("Duplicate...", "title=[" + NUC3_SIGNAL + "] duplicate");
        run("Grays");
        selectImage("Nuclei mask");
    }
    newImage("Nucleus labels", "16-bit black", mpW, mpH, mpZ);
    setVoxelSize(CellPxUm, CellPhUm, CellPdUm, "micron");
    mpLabId = getImageID();

    //1. The finder, every length made pixels from this selection's own voxel
    if (NucManyMethod == "Thresholding") {
        mpArgs = Nuc3ManyArgs(mpRawId, mpLabId, mpColId, mpBg, NucManyLocal, NucManySplitUm, mpW, mpH, forPreview);
        mpOut = NucFinder3DCall(mpArgs);
    } else {
        Nuc3CpLabels(mpRawId, mpLabId, mpW, mpH, mpZ);
        mpMinVox = Os3MinVoxels(NucManySizeUm3, CellVoxUm3);
        Nuc3CpDropDim(mpRawId, mpLabId, mpColId, mpBg, mpBgW, mpMinVox, mpZ);
        mpOut = NucFinder3DCall("clip3d|" + d2s(mpLabId, 0) + "|" + d2s(mpColId, 0) + "|" + d2s(mpMinVox, 0) + "|" + d2s(NucManyEdge, 0));
    }
    NucManyAnswer = mpOut;
    mpLines = split(mpOut, "\n");
    mpHead = split(mpLines[0], "|");
    NucObjects = parseInt(mpHead[1]);
    for (mpl = 1; mpl < mpLines.length; mpl++) {
        mpF = split(mpLines[mpl], ",");
        mpZ0 = parseInt(mpF[1]);
        mpZ1 = parseInt(mpF[2]);
        if (NucFirst == 0) NucFirst = mpZ0;
        if (mpZ0 < NucFirst) NucFirst = mpZ0;
        if (mpZ1 > NucLast) NucLast = mpZ1;
        if (mpZ0 == 1) NucOnEdge = 1;
        if (mpZ1 == mpZ) NucOnEdge = 1;
    }

    //2. The nuclei, 0/255
    close("Nuclei mask");
    selectImage("Nucleus labels");
    run("Select None");
    run("Duplicate...", "title=[Nuclei mask] duplicate");
    setThreshold(1, 65535);
    run("Convert to Mask", "method=Default background=Dark black");
    run("Grays");
    run("Select None");
    return true;
}

/* chain3d's command for one selection, the pass's and the Smart settings
 * pages' alike: the channel stack (32-bit), the 16-bit label stack it fills
 * and the column, by ID, the field background (NaN for none), Local
 * intensity and the split in microns, the box's width and height, and keep
 * (1 keeps the local mean and the mask for the next call, Nuc3ManyPipeline's
 * forPreview). Every length made pixels from the selection's own voxel
 * (CellPxUm, CellPhUm, CellVoxUm3, set by the caller): Detail size the box's
 * larger side as OpenCV's sigma, the bridging radius, the hole cap, the
 * split, the smallest nucleus (NucManySizeUm3); Smoothing NucManySmooth and
 * the edge NucManyEdge.
 */
function Nuc3ManyArgs(maRaw, maLab, maCol, maBg, maLocal, maSplit, maW, maH, maKeep) {
    maSide = maxOf(maW, maH);
    if (maSide < 3) maSide = 3;
    maSigma = 0.3 * ((maSide - 1) * 0.5 - 1) + 0.8;
    if (maSigma < 0.5) maSigma = 0.5;
    maClose = floor(NUC3_MANY_FIXED[2] / CellPxUm + 0.5);
    maCap = NUC3_MANY_FIXED[5] / (CellPxUm * CellPhUm);
    maSplitPx = maSplit / CellPxUm;
    maMinVox = Os3MinVoxels(NucManySizeUm3, CellVoxUm3);
    maBgText = "NaN";
    if (!isNaN(maBg)) maBgText = d2s(maBg, 6);
    maArgs = "chain3d|" + d2s(maRaw, 0) + "|" + d2s(maLab, 0) + "|" + maBgText
        + "|" + d2s(NUC3_MANY_FIXED[0], 6) + "|" + d2s(maSigma, 6) + "|" + d2s(maLocal, 6) + "|0"
        + "|" + d2s(NUC3_MANY_FIXED[1], 6) + "|" + d2s(maClose, 0) + "|" + d2s(NUC3_MANY_FIXED[3], 6)
        + "|" + d2s(NucManySmooth, 6) + "|" + d2s(NUC3_MANY_FIXED[4], 6) + "|" + d2s(maCap, 6)
        + "|" + d2s(maSplitPx, 6) + "|" + d2s(maMinVox, 0)
        + "|0|" + d2s(maCol, 0) + "|" + d2s(NucManyEdge, 0) + "|" + d2s(maKeep, 0);
    return maArgs;
}

/* One command to the compiled 3D nucleus finder (Shared scripts/Nucleus
 * finder 3D.groovy, its header gives the commands), from FluoroMAP's compiled
 * helpers (CompiledLoad). An answer that does not start OK| stops the macro.
 */
function NucFinder3DCall(nfArgs) {
    CompiledLoad("Nucleus finder 3D.groovy", "FluoroMapNucleusFinder3D", "nucfinder3d", "3D nucleus finder");
    //Assigned: a bare call() prints what it returns to the Log
    nfOld = call("java.lang.System.setProperty", "fluoromap.nucfinder3d.args", nfArgs);
    nfOut = call("ij.IJ.getProperty", "fluoromap.nucfinder3d.obj");
    if (!startsWith(nfOut, "OK|")) {
        nfWhy = "";
        if (indexOf(nfOut, "OutOfMemoryError") >= 0) nfWhy = "It is too large for the memory ImageJ can use. Give ImageJ more in\nEdit > Options > Memory & Threads, then restart it.\n \n";
        //Not File.name, which OpenZipPlain leaves as it was. 0 until a selection is opened
        nfOn = "";
        nfName = "" + CleanName;
        if (nfName != "0") nfOn = " The last selection opened was\n" + nfName;
        exit("The nuclei could not be found." + nfOn + "\n \n" + nfWhy + "Details for a bug report: [" + nfOut + "]");
    }
    return nfOut;
}

/* EVERY PART OF ONE SELECTION. Part 0 is the column, every
 * plane; with a mask, part 1 the column inside it and part 2 outside it. In
 * each part: its voxels, the nuclei's voxels in it and the rest's (the part
 * less its nuclei, which stands for the cytoplasm), each one's raw mean on each
 * channel measured, from one call to the compiled object statistics a channel
 * on a stack labelled 1 the nuclei and 2 the rest of the column, 3 and 4 the
 * same outside the mask (CellRgN, CellRgMean); the nuclei with a voxel in it (CellObj), and the mean and median of
 * those nuclei's whole volumes (CellShape[part * 6] and + 1), a nucleus on the
 * stack's first or last plane left out of both when the readouts sheet left
 * its size blank (Nuc3EdgeBlank). A nucleus counts in each part it reaches.
 * Each nucleus's own voxels, centroid and sums come from the same statistics
 * on "Nucleus labels", its planes and whether the outline cut it from the
 * finder's answer, all left in NucManyVox, NucManySx, NucManySy, NucManySz,
 * NucManySum, NucManyIn, NucManyZ0, NucManyZ1 and NucManyCut, indexed by its
 * label, which Nuc3ManyNucleusRows takes.
 */
function Nuc3ManyMeasureParts(mpParts) {
    mpK = NucObjects;
    mpNc = MeasureChans.length;
    mpRows = mpNc;
    if (mpRows < 1) mpRows = 1;
    //The regions as labels
    close("Nuc3 Many Regions");
    close("Nuc3 Many Ones");
    selectImage(NUC3_COLUMN);
    run("Select None");
    run("Duplicate...", "title=[Nuc3 Many Regions] duplicate");
    run("16-bit");
    run("Divide...", "value=255 stack");
    run("Multiply...", "value=2 stack");
    selectImage("Nuclei mask");
    run("Select None");
    run("Duplicate...", "title=[Nuc3 Many Ones] duplicate");
    run("16-bit");
    run("Divide...", "value=255 stack");
    imageCalculator("Subtract stack", "Nuc3 Many Regions", "Nuc3 Many Ones");
    close("Nuc3 Many Ones");
    if (mpParts == 3) {
        imageCalculator("Subtract create stack", NUC3_COLUMN, "Selection Mask");
        rename("Nuc3 Many Ones");
        run("16-bit");
        run("Divide...", "value=255 stack");
        run("Multiply...", "value=2 stack");
        imageCalculator("Add stack", "Nuc3 Many Regions", "Nuc3 Many Ones");
        close("Nuc3 Many Ones");
    }
    selectImage("Nuc3 Many Regions");
    mpRegId = getImageID();
    selectImage("Original Image");
    mpRawId = getImageID();
    selectImage("Nucleus labels");
    mpLabId = getImageID();
    mpRgN = newArray(5);
    mpRgSum = newArray(5 * mpRows);
    mpVox = newArray(mpK + 1);
    mpSx = newArray(mpK + 1);
    mpSy = newArray(mpK + 1);
    mpSz = newArray(mpK + 1);
    mpSum = newArray((mpK + 1) * mpRows);
    for (mr = 0; mr < mpRows; mr++) {
        mrCh = NUC_CHANNEL;
        if (mpNc > 0) mrCh = MeasureChans[mr];
        mrSlot = ActualChannel(mrCh);
        mrOut = ObjectStatsCall("labels3d|" + d2s(mpRegId, 0) + "|" + d2s(mpRawId, 0) + "|" + d2s(mrSlot, 0));
        mrLines = split(mrOut, "\n");
        mrN = newArray(5);
        for (mrl = 1; mrl < mrLines.length; mrl++) {
            mrF = split(mrLines[mrl], ",");
            mrLab = parseInt(mrF[0]);
            if (mrLab < 1) continue;
            if (mrLab > 4) continue;
            mrN[mrLab] = parseInt(mrF[1]);
            mpRgSum[mr * 5 + mrLab] = parseFloat(mrF[5]);
        }
        for (mrq = 1; mrq <= 4; mrq++) {
            if (mr == 0) mpRgN[mrq] = mrN[mrq];
            else if (mrN[mrq] != mpRgN[mrq]) RegionMismatch++;
        }
        mrOut = ObjectStatsCall("labels3d|" + d2s(mpLabId, 0) + "|" + d2s(mpRawId, 0) + "|" + d2s(mrSlot, 0));
        mrLines = split(mrOut, "\n");
        for (mrl = 1; mrl < mrLines.length; mrl++) {
            mrF = split(mrLines[mrl], ",");
            mrLab = parseInt(mrF[0]);
            if (mrLab < 1) continue;
            if (mrLab > mpK) continue;
            mpSum[mr * (mpK + 1) + mrLab] = parseFloat(mrF[5]);
            if (mr > 0) continue;
            mpVox[mrLab] = parseInt(mrF[1]);
            mpSx[mrLab] = parseFloat(mrF[2]);
            mpSy[mrLab] = parseFloat(mrF[3]);
            mpSz[mrLab] = parseFloat(mrF[4]);
        }
    }
    close("Nuc3 Many Regions");
    //Each nucleus's voxels in the mask
    mpIn = newArray(mpK + 1);
    if (mpParts == 3) {
        close("Nuc3 Many Ones");
        close("Nuc3 Many In");
        selectImage("Selection Mask");
        run("Select None");
        run("Duplicate...", "title=[Nuc3 Many Ones] duplicate");
        run("16-bit");
        run("Divide...", "value=255 stack");
        imageCalculator("Multiply create stack", "Nucleus labels", "Nuc3 Many Ones");
        rename("Nuc3 Many In");
        close("Nuc3 Many Ones");
        selectImage("Nuc3 Many In");
        mpInId = getImageID();
        mpInSlot = ActualChannel(NUC_CHANNEL);
        mpInOut = ObjectStatsCall("labels3d|" + d2s(mpInId, 0) + "|" + d2s(mpRawId, 0) + "|" + d2s(mpInSlot, 0));
        close("Nuc3 Many In");
        mpInLines = split(mpInOut, "\n");
        for (mil = 1; mil < mpInLines.length; mil++) {
            miF = split(mpInLines[mil], ",");
            miLab = parseInt(miF[0]);
            if (miLab < 1) continue;
            if (miLab > mpK) continue;
            mpIn[miLab] = parseInt(miF[1]);
        }
    }
    //Each nucleus's planes and whether the outline cut it, from the finder's answer
    mpZ0 = newArray(mpK + 1);
    mpZ1 = newArray(mpK + 1);
    mpCut = newArray(mpK + 1);
    mpLines = split(NucManyAnswer, "\n");
    for (mpl = 1; mpl < mpLines.length; mpl++) {
        mpF = split(mpLines[mpl], ",");
        mpLab = parseInt(mpF[0]);
        if (mpLab < 1) continue;
        if (mpLab > mpK) continue;
        mpZ0[mpLab] = parseInt(mpF[1]);
        mpZ1[mpLab] = parseInt(mpF[2]);
        mpCut[mpLab] = parseInt(mpF[3]);
    }
    CellRgN = newArray(9);
    CellRgMean = newArray(9 * mpNc);
    CellShape = newArray(18);
    CellObj = newArray(3);
    for (mp = 0; mp < CellRgMean.length; mp++) CellRgMean[mp] = NaN;
    for (mp = 0; mp < 18; mp++) CellShape[mp] = NaN;
    for (mp = 0; mp < 3; mp++) CellObj[mp] = NaN;
    for (mp = 0; mp < mpParts; mp++) {
        //The part's two regions: the nuclei in it and the rest of it
        mpA = 1;
        mpB = 2;
        if (mp == 2) {
            mpA = 3;
            mpB = 4;
        }
        mpNN = mpRgN[mpA];
        mpNR = mpRgN[mpB];
        if (mp == 0) {
            mpNN = mpRgN[1] + mpRgN[3];
            mpNR = mpRgN[2] + mpRgN[4];
        }
        CellRgN[mp * 3] = mpNN + mpNR;
        CellRgN[mp * 3 + 1] = mpNN;
        CellRgN[mp * 3 + 2] = mpNR;
        for (mr = 0; mr < mpNc; mr++) {
            mpSN = mpRgSum[mr * 5 + mpA];
            mpSR = mpRgSum[mr * 5 + mpB];
            if (mp == 0) {
                mpSN = mpRgSum[mr * 5 + 1] + mpRgSum[mr * 5 + 3];
                mpSR = mpRgSum[mr * 5 + 2] + mpRgSum[mr * 5 + 4];
            }
            if (mpNN + mpNR > 0) CellRgMean[(mp * 3) * mpNc + mr] = (mpSN + mpSR) / (mpNN + mpNR);
            if (mpNN > 0) CellRgMean[(mp * 3 + 1) * mpNc + mr] = mpSN / mpNN;
            if (mpNR > 0) CellRgMean[(mp * 3 + 2) * mpNc + mr] = mpSR / mpNR;
        }
        if (mpNN + mpNR < 1) continue;
        //The nuclei reaching the part, and their whole volumes
        mpVols = newArray(0);
        mpCount = 0;
        for (mk = 1; mk <= mpK; mk++) {
            mkHere = 1;
            if (mp == 1) {
                if (mpIn[mk] < 1) mkHere = 0;
            }
            if (mp == 2) {
                if (mpIn[mk] >= mpVox[mk]) mkHere = 0;
            }
            if (mkHere == 0) continue;
            mpCount++;
            mkEnd = 0;
            if (mpZ0[mk] == 1) mkEnd = 1;
            if (mpZ1[mk] == NucPlanes) mkEnd = 1;
            if (mkEnd == 1) {
                if (Nuc3EdgeBlank == 1) continue;
            }
            mpVols = Array.concat(mpVols, mpVox[mk] * CellVoxUm3);
        }
        CellObj[mp] = mpCount;
        if (mpVols.length > 0) {
            mpTotal = 0;
            for (mv = 0; mv < mpVols.length; mv++) mpTotal = mpTotal + mpVols[mv];
            CellShape[mp * 6] = mpTotal / mpVols.length;
            Array.sort(mpVols);
            mpMid = floor(mpVols.length / 2);
            if (mpVols.length % 2 == 1) CellShape[mp * 6 + 1] = mpVols[mpMid];
            else CellShape[mp * 6 + 1] = (mpVols[mpMid - 1] + mpVols[mpMid]) / 2;
        }
    }
    NucManyVox = mpVox;
    NucManySx = mpSx;
    NucManySy = mpSy;
    NucManySz = mpSz;
    NucManySum = mpSum;
    NucManyIn = mpIn;
    NucManyZ0 = mpZ0;
    NucManyZ1 = mpZ1;
    NucManyCut = mpCut;
}

/* This run's mark: N and the time it started, year to second
 * (yyyymmddhhmmss). On every Many_Nuclei_Mask it saves (FluoroMAP.Mask.Run) and in
 * its nucleus results file's Selection_Set, which Puncta count 3D copies from
 * the mask, so Measurement processing pairs two nucleus files only when they
 * share a mask
 */
function NucleusMarkNow() {
    getDateAndTime(nmY, nmMo, nmDw, nmD, nmH, nmMi, nmS, nmMs);
    nmOut = "N" + d2s(nmY, 0) + IJ.pad(nmMo + 1, 2) + IJ.pad(nmD, 2) + IJ.pad(nmH, 2) + IJ.pad(nmMi, 2) + IJ.pad(nmS, 2);
    return nmOut;
}

/* THE READOUTS THE SHEET OFFERS, in its order and the file's: the selection
 * row's roll-ups per part. For each, NrKey the readout ("#..." a value of this
 * program's, Nuc3ManyValue), NrRegions its regions, a letter each, NrSuffix
 * its column, NrId its first column's name, which Repeat analysis keeps it by,
 * NrLabel its row, NrHead the heading above it, NrText its hover, NrOn the
 * boxes ticked at first and NrChan 1 for an intensity readout. Every column is
 * named on its own: in Nuclei 3D, Nucleus_Volume_um3_3D on this row means the
 * nucleus. Region M is the nuclei, R the ratio, and each suffix is the whole
 * column's name: Nuc3ReadoutCols, which Nuclei 3D has too, puts a word in
 * front of S, N and C alone. The share and the ratio are offered only with a
 * mask (MeasureMask, known by now): there the part stands for the selection, so
 * the rest of it is the cytoplasm, where in a bare column it would be mostly
 * empty space. Many nuclei's catalogue in volumes (BuildNucManyReadouts).
 */
function BuildNuc3ManyReadouts() {
    bmUm = fromCharCode(181) + "m";
    bmCube = bmUm + fromCharCode(179);
    NrKey = newArray("#mcount", "#mmeanvol", "#mmedvol", "#mtotvol");
    NrRegions = newArray("M", "M", "M", "M");
    NrSuffix = newArray("Nuclei_Count_3D", "Nuclei_Mean_Volume_um3_3D", "Nuclei_Median_Volume_um3_3D", "Nuclei_Total_Volume_um3_3D");
    NrLabel = newArray("Nuclei count", "Mean nucleus volume (" + bmCube + ")", "Median nucleus volume (" + bmCube + ")",
        "Total nuclear volume (" + bmCube + ")");
    NrHead = newArray("Count and size", "", "", "");
    NrText = newArray(
        "Nuclei_Count_3D: How many nuclei the selection holds. Inside and outside a mask, the nuclei with a voxel there",
        "Nuclei_Mean_Volume_um3_3D: How big the nuclei are on average. Each one's whole volume, its voxels times a voxel's volume",
        "Nuclei_Median_Volume_um3_3D: The typical nucleus's size. The middle of their whole volumes, which a few very large nuclei or fragments change less",
        "Nuclei_Total_Volume_um3_3D: How much volume the nuclei take up. Their voxels in the region times a voxel's volume");
    NrOn = newArray("1,0,0", "1,0,0", "0,0,0", "1,0,0");
    NrChan = newArray(0, 0, 0, 0);
    if (MeasureMask != "") {
        NrKey = Array.concat(NrKey, "#mfraction");
        NrRegions = Array.concat(NrRegions, "M");
        NrSuffix = Array.concat(NrSuffix, "Nuclei_Volume_Fraction_3D");
        NrLabel = Array.concat(NrLabel, "Nuclear share");
        NrHead = Array.concat(NrHead, "");
        NrText = Array.concat(NrText, "Nuclei_Volume_Fraction_3D: How much of the region the nuclei fill, from 0 to 1. Their voxels in it over its voxels. In mask is the share of the mask, such as an organoid's body");
        NrOn = Array.concat(NrOn, "1,0,0");
        NrChan = Array.concat(NrChan, 0);
    }
    NrKey = Array.concat(NrKey, "#mmean");
    NrRegions = Array.concat(NrRegions, "M");
    NrSuffix = Array.concat(NrSuffix, "Nuclei_Mean_Intensity_3D");
    NrLabel = Array.concat(NrLabel, "Mean nuclear intensity");
    NrHead = Array.concat(NrHead, "Intensity, on each channel measured");
    NrText = Array.concat(NrText, "Nuclei_Mean_Intensity_3D: How bright the nuclei are on average. The mean voxel value over every nucleus's voxels in the region");
    NrOn = Array.concat(NrOn, "1,0,0");
    NrChan = Array.concat(NrChan, 1);
    if (MeasureMask != "") {
        NrKey = Array.concat(NrKey, "#mratio");
        NrRegions = Array.concat(NrRegions, "R");
        NrSuffix = Array.concat(NrSuffix, "Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio_3D");
        NrLabel = Array.concat(NrLabel, "Nuclear / cytoplasmic ratio");
        NrHead = Array.concat(NrHead, "");
        NrText = Array.concat(NrText, "Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio_3D: Whether the signal gathers in the nuclei. Their mean divided by the mean of the rest of the region, above 1 when the nuclei are brighter. In mask, the rest is the mask's cytoplasm");
        NrOn = Array.concat(NrOn, "1,0,0");
        NrChan = Array.concat(NrChan, 1);
    }
    NrId = newArray(NrKey.length);
    for (bm = 0; bm < NrKey.length; bm++) {
        bmCols = Nuc3ReadoutCols(bm);
        NrId[bm] = bmCols[0];
    }
    ReadTicks = Array.concat(newArray(0), NrOn);
    MeasureThis = newArray(ChannelsDetected);
}

/* One readout's value: readout nvK of the
 * catalogue, part nvP, channel nvC (its index in MeasureChans), the background
 * nvBg taken off the means. A part with no voxels has a total volume of 0 and
 * NaN for every other readout. In a part with voxels: no nucleus counts 0 and
 * totals 0 (zeros for nothing found), and what averages
 * the nuclei, their volumes or their voxels, NaN; the ratio NaN when either
 * region is empty or the rest's corrected mean is not above 0; the share NaN
 * over a part with no voxels.
 */
function Nuc3ManyValue(mvK, mvP, mvC, mvBg) {
    mvKey = NrKey[mvK];
    mvS = mvP * 3;
    mvNS = CellRgN[mvS];
    mvNN = CellRgN[mvS + 1];
    mvNR = CellRgN[mvS + 2];
    if (mvKey == "#mtotvol") return mvNN * CellVoxUm3;
    if (mvNS < 1) return NaN;
    if (mvKey == "#mcount") return CellObj[mvP];
    if (mvKey == "#mmeanvol") return CellShape[mvP * 6];
    if (mvKey == "#mmedvol") return CellShape[mvP * 6 + 1];
    if (mvKey == "#mfraction") return mvNN / mvNS;
    mvNc = MeasureChans.length;
    if (mvNc < 1) return NaN;
    if (mvNN < 1) return NaN;
    mvNuc = CellRgMean[(mvS + 1) * mvNc + mvC] - mvBg;
    if (mvKey == "#mmean") return mvNuc;
    if (mvKey == "#mratio") {
        if (mvNR < 1) return NaN;
        mvRest = CellRgMean[(mvS + 2) * mvNc + mvC] - mvBg;
        if (mvRest > 0) return mvNuc / mvRest;
        return NaN;
    }
    return NaN;
}

//Readout k's columns for the whole selection, one per region, in the file's order
function Nuc3ReadoutCols(nrcK) {
    nrcOut = newArray(0);
    nrcRegions = NrRegions[nrcK];
    for (nrc = 0; nrc < lengthOf(nrcRegions); nrc++) {
        nrcR = substring(nrcRegions, nrc, nrc + 1);
        nrcCol = NrSuffix[nrcK];
        if (nrcR == "S") nrcCol = "Selection_" + nrcCol;
        if (nrcR == "N") nrcCol = "Nucleus_" + nrcCol;
        if (nrcR == "C") nrcCol = "Cytoplasm_" + nrcCol;
        nrcOut = Array.concat(nrcOut, nrcCol);
    }
    return nrcOut;
}

/* THE COLUMNS, once, before the first selection, from the boxes ticked
 * (ReadTicks): readout by readout in the catalogue's order, each across its
 * regions, each region's Total, In mask and Outside mask side by side
 * (ReadoutColumn). ColRead is the readout, ColRegion its region's letter,
 * ColPart the part. With Save masks only there are none. Also the channels
 * measured, MeasureChans, from MeasureThis: none when no intensity readout is
 * ticked, so a run of counts and sizes alone writes one row per
 * selection.
 */
function BuildNuc3ManyColumns() {
    ColName = newArray(0);
    ColRead = newArray(0);
    ColRegion = newArray(0);
    ColPart = newArray(0);
    IntensityOn = 0;
    if (MasksOnly != 1) {
        for (bc = 0; bc < NrKey.length; bc++) {
            bcCols = Nuc3ReadoutCols(bc);
            bcRegions = NrRegions[bc];
            for (bcR = 0; bcR < bcCols.length; bcR++) {
                for (bcP = 0; bcP < 3; bcP++) {
                    bcOn = ReadoutPart(ReadTicks[bc], bcP);
                    if (bcOn != 1) continue;
                    if (NrChan[bc] == 1) IntensityOn = 1;
                    bcName = ReadoutColumn(bcCols[bcR], bcP);
                    ColName = Array.concat(ColName, bcName);
                    ColRead = Array.concat(ColRead, bc);
                    bcLetter = substring(bcRegions, bcR, bcR + 1);
                    ColRegion = Array.concat(ColRegion, bcLetter);
                    ColPart = Array.concat(ColPart, bcP);
                }
            }
        }
    }
    MeasureChans = newArray(0);
    if (IntensityOn == 1) {
        for (bcC = 0; bcC < ChannelsDetected; bcC++) {
            if (MeasureThis[bcC] == 1) MeasureChans = Array.concat(MeasureChans, bcC + 1);
        }
    }
    ActiveChannels = MeasureChans.length;
    //Emptied here, not at their declarations: a bare var reads as the number 0
    RowLabels = newArray(0);
    RowValues = newArray(0);
}

/* The background's sheet row, as spec text: Subtract background, a check
 * opening on brOn, set in under the intensity readouts (brNeeds, their rows)
 * and greyed until one is ticked. "" when the first selection's background
 * does not read on every channel, so there is nothing to ask.
 * Nuc3BackgroundRead reads it.
 */
function Nuc3BackgroundRow(brOn, brNeeds) {
    if (Nuc3HasBackground != 1) return "";
    brValue = "false";
    if (brOn == 1) brValue = "true";
    brText = "Subtracts the field background of the selection's z stack, which is the most common voxel value outside all the outlines in its field, over every plane";
    brOut = "{ key: 'background', kind: 'check', across: true, indent: true, needs: '" + brNeeds + "', "
        + "needsText: 'Changes the intensity readouts, so it needs one of them ticked', "
        + "head: 'Subtract background', value: " + brValue + ", text: " + EndOfRunQuote(brText) + " }";
    return brOut;
}

//Nuc3Subtract from a sheet's answer: 0 with no row
function Nuc3BackgroundRead(bdLines) {
    Nuc3Subtract = 0;
    if (Nuc3HasBackground != 1) return;
    bdValue = GetStoredParameter(bdLines, "background");
    if (bdValue == "1") Nuc3Subtract = 1;
}

/* Exceptions only, as Intensity 3D's: a first selection whose background did
 * not read, so nothing was taken off; and, taken off, the selections cut
 * before their z stack's field background, read on the column instead
 * (Background3DOldNote).
 */
function Nuc3BackgroundNotes() {
    if (Nuc3HasBackground != 1) {
        AddCompletionNote("The first selection's background could not be read on every channel, so nothing was subtracted.");
        return;
    }
    if (Nuc3Subtract != 1) return;
    bnOld = Background3DOldNote();
    if (bnOld != "") AddCompletionNote(bnOld);
}

//A nucleus on the stack's first or last plane, which the stack may have cut off: counted, the first twelve named
function Nuc3NoteEdge() {
    neLine = "" + CleanName;
    if (NucEdgeN < 12) {
        if (NucEdgeNames == "") NucEdgeNames = neLine;
        else NucEdgeNames = NucEdgeNames + "\n" + neLine;
    }
    if (NucEdgeN == 12) NucEdgeNames = NucEdgeNames + "\n...and more";
    NucEdgeN++;
}

/* A selection whose column background does not read on a channel measured,
 * while the background is taken off: skipped rather than measured on another
 * footing from its neighbours (Skips rather than substitutes)
 */
function RecordBackgroundSkip(name) {
	rbsLine = "" + name;
	if (NoBackground < 12) {
		if (BackgroundSkipNames == "") BackgroundSkipNames = rbsLine;
		else BackgroundSkipNames = BackgroundSkipNames + "\n" + rbsLine;
	}
	if (NoBackground == 12) BackgroundSkipNames = BackgroundSkipNames + "\n...and more";
	NoBackground++;
}

//The voxel size each measured selection reads, held against the first one's
//(VoxelFirst). Each selection is still measured at its own; the count and the
//first one that disagrees go to the end-of-run note and the settings file, the
//wording Dispersion 3D uses
function I3NoteVoxel(nvW, nvH, nvD) {
	nvText = d2s(nvW, 4) + " x " + d2s(nvH, 4) + " x " + d2s(nvD, 4) + " um";
	if (VoxelFirst == "") {
		VoxelFirst = nvText;
	} else if (nvText != VoxelFirst) {
		VoxelDiffer++;
		if (VoxelDifferName == "") VoxelDifferName = CleanName;
	}
}

/* CELLPOSE OR THRESHOLDING, in 2D and in 3D. The first window, the block's choice window
 * (OptionsSheet.choice): Thresholding, FluoroMAP's nucleus finder, first, blue
 * and on Enter, then Cellpose-SAM and cyto3, or filled on the one the settings
 * Repeat analysis applied to this experiment chose. A repeat takes the
 * analysis's own <ncPrefix>ManyMethod and asks nothing, a record without one
 * reading Thresholding. ncTitle is the window's title, ncPrefix the program's
 * record prefix ("ManyNuclei."), ncLong 1 where a selection can take minutes
 * to hours (Many nuclei 3D). A harness answers through the Java property
 * fluoromap.scripted.nucmethod (button=<label>). Returns Thresholding, sam or
 * cyto3, Image processing's words for the two models (CellposeLabel).
 */
function NucMethodChoice(ncTitle, ncPrefix, ncLong) {
    ncLines = RepeatSettingsLines("Measurement settings.txt");
    ncChan = GetStoredParameter(ncLines, ncPrefix + "NuclearChannel");
    if (ncChan != "") {
        ncWas = GetStoredParameter(ncLines, ncPrefix + "ManyMethod");
        if (ncWas == "") return "Thresholding";
        ncKnown = NucMethodKnown(ncWas);
        if (ncKnown != "") return ncKnown;
        close("*");
        exit("Repeat analysis stopped in " + ncTitle + ".\n \n"
            + "The analysis being repeated records " + ncPrefix + "ManyMethod as \"" + ncWas + "\",\n"
            + "which this program cannot read.");
    }
    ncFill = 0;
    ncApplied = AppliedSettingsLines();
    ncAppWas = GetStoredParameter(ncApplied, ncPrefix + "ManyMethod");
    ncAppKnown = NucMethodKnown(ncAppWas);
    if (ncAppKnown == "sam") ncFill = 1;
    if (ncAppKnown == "cyto3") ncFill = 2;
    ncThr = "FluoroMAP's nucleus finder. Fast, with settings to tune";
    ncSam = "The newest Cellpose model. Seconds to a minute a selection";
    ncCyto = "The previous Cellpose model. About twice as fast as Cellpose-SAM";
    if (ncLong == 1) {
        ncSam = "The newest Cellpose model. A selection can take minutes to hours";
        ncCyto = "The previous Cellpose model. About twice as fast as Cellpose-SAM, still minutes to hours a selection";
    }
    ncSpec = "{ title: " + EndOfRunQuote(ncTitle) + ", note: ''"
        + ", choices: [ { label: 'Thresholding', note: " + EndOfRunQuote(ncThr) + " }"
        + ", { label: 'Cellpose-SAM', note: " + EndOfRunQuote(ncSam) + " }"
        + ", { label: 'cyto3', note: " + EndOfRunQuote(ncCyto) + " } ]"
        + ", fill: " + d2s(ncFill, 0);
    ncPlace = SheetPlace();
    ncSpec = ncSpec + ncPlace + " }";
    ncScripted = call("java.lang.System.getProperty", "fluoromap.scripted.nucmethod", "");
    ncOut = SheetAsk("OptionsSheet.choice(" + ncSpec + ")", ncScripted);
    ncAnswer = split(ncOut, "\n");
    ncButton = GetStoredParameter(ncAnswer, "button");
    if (ncButton == "Cellpose-SAM") return "sam";
    if (ncButton == "cyto3") return "cyto3";
    return "Thresholding";
}

//The method word as written, case and all, or "" for one this program does not know
function NucMethodKnown(nkWord) {
    nkAll = newArray("Thresholding", "sam", "cyto3");
    for (nk = 0; nk < nkAll.length; nk++) {
        nkThis = nkAll[nk];
        if (lengthOf(nkWord) == lengthOf(nkThis)) {
            if (startsWith(nkWord, nkThis)) return nkThis;
        }
    }
    return "";
}

/* The model chosen (NucManyMethod) installed when it is not, then its worker
 * started, as Image processing's CellposePrepare does it: status, install
 * only when a download is needed, the stops for no network and no disk in
 * Image processing's words, then start. A model Image processing installed
 * downloads nothing. A measurement has no step list, so the Log says what is
 * happening, two lines, and Fiji's status bar shows the download as the
 * helper posts it. Every call that runs Cellpose is given step row -2, which
 * puts the helper's clock on the status bar ("Cellpose: working, 1 min 5 s")
 * and writes no step row. The start's answer (NucCpStarted) and its time are
 * the record's. The kept labels' file (NucCpLabels) is named here, once a
 * run.
 */
function NucCpPrepare() {
    ncpModel = CellposeLabel(NucManyMethod);
    ncpRoot = CellposeRoot();
    ncpStatus = NucCpCall("status|" + ncpRoot + "|" + NucManyMethod);
    if (startsWith(ncpStatus, "OK|install|")) {
        ncpMb = substring(ncpStatus, lengthOf("OK|install|"));
        print("\\Clear");
        print(ncpModel);
        //0 MB is the GPU's test alone (the helper's status)
        if (ncpMb == "0") print("Testing the GPU. This takes up to a few minutes");
        else print("Installing Cellpose (about " + ncpMb + " MB, one time only). This takes a few minutes");
        ncpIn = CellposeCallRaw("install|" + ncpRoot + "|" + NucManyMethod + "|-2");
        if (startsWith(ncpIn, "NONET|")) {
            close("*");
            exit(ncpModel + " is not installed on this computer yet, and FluoroMAP could not reach\n"
                + "the internet to install it.\n \n"
                + "Its first run downloads about " + ncpMb + " MB once: Python, Cellpose and the model.\n"
                + "Connect this computer to the internet, then run this measurement again.\n \n"
                + "If your network needs a proxy, set it in Fiji under Edit > Options > Proxy Settings.");
        }
        if (startsWith(ncpIn, "NOSPACE|")) {
            ncpF = split(ncpIn, "|");
            close("*");
            exit(ncpModel + " needs about " + ncpF[1] + " MB of free disk space to install, and your user\n"
                + "folder's drive has " + ncpF[2] + " MB free.\n \n"
                + "Free some space, then run this measurement again.");
        }
        if (!startsWith(ncpIn, "OK|")) {
            close("*");
            exit("Cellpose could not be installed:\n" + substring(ncpIn, indexOf(ncpIn, "|") + 1));
        }
    }
    print("\\Clear");
    print(ncpModel);
    print("Starting Cellpose. This takes a few seconds, up to half a minute the first time");
    showStatus("Starting " + ncpModel);
    ncpT0 = getTime();
    NucCpStarted = NucCpCall("start|" + ncpRoot + "|" + NucManyMethod + "|-2");
    NucCpTimes[0] = getTime() - ncpT0;
    CloseLogWindow();
    NucCpKept[0] = "";
    NucCpKept[1] = getDirectory("temp") + "FluoroMAP Nuclei Cellpose " + d2s(getTime(), 0) + ".tif";
}

//The helper's answer, or a stop that says what failed
function NucCpCall(ncxArgs) {
    ncxOut = CellposeCallRaw(ncxArgs);
    if (!startsWith(ncxOut, "OK|")) {
        close("*");
        ncxOn = "";
        if (startsWith(ncxArgs, "s") && !startsWith(ncxArgs, "sta")) ncxOn = " on " + CleanName;
        ncxAt = indexOf(ncxOut, "Cellpose failed: ");
        if (ncxAt >= 0) ncxAt = ncxAt + lengthOf("Cellpose failed: ");
        else ncxAt = indexOf(ncxOut, "|") + 1;
        ncxWhy = substring(ncxOut, ncxAt);
        exit("Cellpose failed" + ncxOn + ":\n" + ncxWhy + "\n \nDetails for a bug report: [" + ncxArgs + "]");
    }
    return ncxOut;
}

/* THE RUN'S ONE SIZE DECISION (NucCpDecide): up to CELLPOSE_SIZE_IMAGES frames
 * spread through the run, as Many nuclei T's NucTCpSample spreads its own, so a
 * second run of the same series decides the same. Up to that many series evenly
 * spaced through those acquired as one file (a merged one is never measured),
 * and as many frames of each as share the count between them, evenly spaced
 * through its frames and centred, so a run of one series is sized on ten of its
 * frames and a run of ten or more on the middle frame of each. Each frame is
 * cut out as a 3D selection (FrameAs3D) and sized as the 3D routine sizes a
 * column, on the plane of its nuclear channel brightest inside its outline
 * (Nuc3CpSizeOne). A series Nuc4ManyOpenFrame passes over (one plane, one frame,
 * no outline) is passed over here. The Log says which.
 */
function Nuc4ManyCpSample() {
    ntsNative = newArray(0);
    for (nts = 0; nts < PathList.length; nts++) {
        if (SeriesMerged[nts] == 0) ntsNative = Array.concat(ntsNative, nts);
    }
    ntsCount = ntsNative.length;
    ntsN = CELLPOSE_SIZE_IMAGES;
    if (ntsCount < ntsN) ntsN = ntsCount;
    ntsEach = 1;
    if (ntsN > 0) ntsEach = floor(CELLPOSE_SIZE_IMAGES / ntsN);
    ntsModel = CellposeLabel(NucManyMethod);
    ntsDiams = newArray(0);
    setBatchMode(true);
    for (nts = 0; nts < ntsN; nts++) {
        ntsPick = ntsNative[floor(nts * ntsCount / ntsN)];
        close("*");
        CleanName = NameList[ntsPick];
        open(PathList[ntsPick]);
        rename("Original Image");
        getDimensions(ntsW, ntsH, ntsC, ntsZ, ntsT);
        ntsFits = 1;
        if (ntsZ < 2) ntsFits = 0;
        if (ntsT < 2) ntsFits = 0;
        if (Overlay.size < 1) ntsFits = 0;
        if (ntsFits == 0) {
            close("*");
            continue;
        }
        BuildTimecourseChannelPositions(ntsC);
        selectImage("Original Image");
        rename("Many nuclei 3D T series");
        ntsSeries = getImageID();
        ntsFrames = ntsEach;
        if (ntsFrames > ntsT) ntsFrames = ntsT;
        for (ntf = 0; ntf < ntsFrames; ntf++) {
            ntsAt = floor((ntf + 0.5) * ntsT / ntsFrames) + 1;
            if (ntsAt > ntsT) ntsAt = ntsT;
            print("\\Clear");
            print(ntsModel);
            print("Measuring the nucleus size, series " + d2s(nts + 1, 0) + " of " + d2s(ntsN, 0) + ", frame " + d2s(ntsAt, 0) + " of " + d2s(ntsT, 0));
            ntsCut = FrameAs3D(ntsSeries, ntsAt);
            if (ntsCut != 1) continue;
            ntsD = Nuc3CpSizeOne();
            if (ntsD > 0) ntsDiams = Array.concat(ntsDiams, ntsD);
            close("Original Image");
        }
        close("*");
    }
    NucCpDecide(ntsDiams);
    CloseLogWindow();
}

/* The helper's size on the selection open as "Original Image": the plane of
 * its nuclear channel with the highest mean inside the outline, that plane's
 * whole box as the channel holds it, timed into the record's size line
 * (NucCpTimes). Returns the diameter in px, 0 where Cellpose found nothing
 * (the helper answers 0 there for both models) or the selection has no
 * outline.
 */
function Nuc3CpSizeOne() {
    ncoSlot = ActualChannel(NUC_CHANNEL);
    close("Nuc Cp Crop");
    selectImage("Original Image");
    getVoxelSize(ncoPw, ncoPh, ncoPd, ncoUnit);
    if (NucCpSize[4] <= 0) {
        if (ncoPw * ncoPh > 0) NucCpSize[4] = parseFloat(d2s(sqrt(ncoPw * ncoPh), 9));
    }
    getDimensions(ncoW, ncoH, ncoC, ncoZ, ncoT);
    ncoHave = SelectionROI();
    if (!ncoHave) return 0;
    ncoBest = 1;
    ncoTop = -1;
    for (ncoz = 1; ncoz <= ncoZ; ncoz++) {
        Stack.setPosition(ncoSlot, ncoz, 1);
        getRawStatistics(ncoN, ncoMean);
        if (ncoMean > ncoTop) {
            ncoTop = ncoMean;
            ncoBest = ncoz;
        }
    }
    run("Select None");
    Stack.setPosition(ncoSlot, ncoBest, 1);
    run("Duplicate...", "title=[Nuc Cp Crop]");
    run("Remove Overlay");
    ncoId = getImageID();
    ncoT0 = getTime();
    ncoOut = NucCpCall("size|" + d2s(ncoId, 0) + "|1|0|-2");
    NucCpTimes[1] = NucCpTimes[1] + getTime() - ncoT0;
    ncoF = split(ncoOut, "|");
    NucCpTimes[2] = NucCpTimes[2] + parseFloat(ncoF[3]);
    NucCpTimes[3] = NucCpTimes[3] + parseFloat(ncoF[4]);
    NucCpTimes[4] = NucCpTimes[4] + 1;
    close("Nuc Cp Crop");
    ncoD = parseFloat(ncoF[1]);
    if (!(ncoD > 0)) ncoD = 0;
    //In the first selection's pixels, so selections at two pixel sizes share one median
    ncoScale = NucCpPxScale(ncoPw, ncoPh);
    return ncoD / ncoScale;
}

/* A selection's pixels in the size's own (NucCpSize[4], the pixel size of the
 * first one measured): 1 at the same pixel size, 2 for a selection at half of
 * it. A difference under 0.1% is a rounding in the file, so it is 1 too.
 */
function NucCpPxScale(npsPw, npsPh) {
    if (NucCpSize[4] <= 0) return 1;
    npsHere = sqrt(npsPw * npsPh);
    if (isNaN(npsHere) || npsHere <= 0) return 1;
    npsOut = NucCpSize[4] / npsHere;
    if (abs(npsOut - 1) < 0.001) return 1;
    return npsOut;
}

/* The size Cellpose is given on a selection at this pixel size: the run's own
 * in the same um on every selection. Cellpose-SAM's is a scale that is on only
 * over CELLPOSE_RESCALE_OVER_PX, so it is decided on the selection's own
 * pixels. Image processing's CellposeImageSize does the same.
 */
function NucCpSizeAt(nzaPw, nzaPh) {
    nzaScale = NucCpPxScale(nzaPw, nzaPh);
    if (nzaScale == 1) return NucCpSize[0];
    if (NucManyMethod != "sam") return NucCpSize[0] * nzaScale;
    nzaHere = NucCpSize[1] * nzaScale;
    if (nzaHere <= CELLPOSE_RESCALE_OVER_PX) return 0;
    return nzaHere * 30 / CELLPOSE_RESCALE_TO_PX;
}

/* Image processing's size rule (CellposeSample) on the diameters measured:
 * cyto3 runs at their median, and stops when none was measured. Cellpose-SAM
 * runs at its own scale (0), unless the median is over
 * CELLPOSE_RESCALE_OVER_PX, when every selection runs with it scaled to
 * CELLPOSE_RESCALE_TO_PX. To four decimals, as a repeat reads them back.
 */
function NucCpDecide(ncdDiams) {
    if (ncdDiams.length == 0) {
        if (NucManyMethod == "cyto3") {
            close("*");
            exit("cyto3 could not measure the nucleus size on any of this run's selections.");
        }
    }
    ncdMed = CellposeMedian(ncdDiams);
    NucCpSize[1] = parseFloat(d2s(ncdMed, 4));
    NucCpSize[2] = ncdDiams.length;
    NucCpSize[0] = NucCpSize[1];
    if (NucManyMethod == "sam") {
        NucCpSize[0] = 0;
        if (NucCpSize[1] > CELLPOSE_RESCALE_OVER_PX) NucCpSize[0] = parseFloat(d2s(NucCpSize[1] * 30 / CELLPOSE_RESCALE_TO_PX, 4));
    }
    NucCpSize[3] = 1;
}

/* A repeat's size decision (the program's RepeatApply): the analysis's
 * <nrsPrefix>ManyCellposeDiameter, ManyCellposeMeasured and
 * ManyCellposeImagesSized (selections here, frames in Many nuclei T), so it runs at
 * the size its analysis decided. A
 * record without them leaves the size to be measured again (NucCpSample).
 */
function NucCpRepeatSize(nrsLines, nrsPrefix) {
    nrsD = parseFloat(GetStoredParameter(nrsLines, nrsPrefix + "ManyCellposeDiameter"));
    nrsM = parseFloat(GetStoredParameter(nrsLines, nrsPrefix + "ManyCellposeMeasured"));
    nrsN = parseFloat(GetStoredParameter(nrsLines, nrsPrefix + "ManyCellposeImagesSized"));
    if (isNaN(nrsD)) return;
    if (isNaN(nrsM)) return;
    if (isNaN(nrsN)) return;
    if (nrsD < 0) return;
    NucCpSize[0] = nrsD;
    NucCpSize[1] = nrsM;
    NucCpSize[2] = round(nrsN);
    //0 for a record without it: the size is then taken as each selection's own pixels
    nrsP = parseFloat(GetStoredParameter(nrsLines, nrsPrefix + "ManyCellposeSizePixelUm"));
    if (isNaN(nrsP)) nrsP = 0;
    NucCpSize[4] = nrsP;
    NucCpSize[3] = 1;
}

/* THE PASS'S PROGRESS UNDER CELLPOSE, in place of the 5% readout, since a
 * selection can take a minute: before each, the Log reads ncgHead, then, for
 * example, "Selection 3 of 40. The last took 6 min 18 s, about 2 h 40 min
 * left", the time left the pass's mean so far times what is left. The first
 * line raises the main window, as ReportProgressStep's does. The two lines are
 * kept (NucCpShown), so Many nuclei T can add its frame under them.
 */
function NucCpProgress(ncgDone, ncgTotal, ncgHead, ncgWord) {
    ncgNow = getTime();
    if (ncgDone == 0) NucCpPass[1] = ncgNow;
    ncgLine = ncgWord + " " + d2s(ncgDone + 1, 0) + " of " + d2s(ncgTotal, 0);
    if (ncgDone > 0) {
        ncgLast = CellposeTimeWords((ncgNow - NucCpPass[2]) / 1000);
        ncgLeft = CellposeTimeWords((ncgNow - NucCpPass[1]) / 1000 / ncgDone * (ncgTotal - ncgDone));
        ncgLine = ncgLine + ". The last took " + ncgLast + ", about " + ncgLeft + " left";
    }
    NucCpPass[2] = ncgNow;
    NucCpShown[0] = ncgHead;
    NucCpShown[1] = ncgLine;
    ncgNew = !isOpen("Log");
    print("\\Clear");
    print(ncgHead);
    print(ncgLine);
    if (ncgDone == 0) RaiseMainWindow();
    else if (ncgNew) PlaceLogWindow();
}

/* The pass's frame under Cellpose: the Log's two lines as
 * NucCpProgress last printed them (NucCpShown), then "Frame 12 of 80", so a
 * series of many frames shows where it is
 */
function NucTCpFrameLine(nflAt, nflOf) {
    nflNew = !isOpen("Log");
    print("\\Clear");
    print(NucCpShown[0]);
    print(NucCpShown[1]);
    print("Frame " + d2s(nflAt, 0) + " of " + d2s(nflOf, 0));
    if (nflNew) PlaceLogWindow();
}

//The pass over: the worker stopped, freeing the model's memory (about 1.2 GB for Cellpose-SAM), and the kept labels' file deleted
function NucCpEnd() {
    NucCpPass[0] = 0;
    ncePath = NucCpKept[1];
    if (ncePath != "") {
        //Assigned: File.delete echoes its result to the Log otherwise [rulebook]
        if (File.exists(ncePath)) nceOk = File.delete(ncePath);
    }
    NucCpKept[0] = "";
    //Which device ran, asked before the worker stops, as the settings file is written after (NucCpDeviceWords)
    NucCpDevice = CellposeCallRaw("device");
    nceStop = CellposeCallRaw("stop");
}

/* The size decision in words, for the preview window and the record,
 * with no comma, as the settings file needs
 */
function NucCpSizeWords() {
    ncwModel = CellposeLabel(NucManyMethod);
    ncwOn = RecordCount(NucCpSize[2], NucCpUnit[0], NucCpUnit[1]);
    ncwUm = "";
    if (NucCpSize[4] > 0) ncwUm = " (" + d2s(NucCpSize[1] * NucCpSize[4], 1) + " um)";
    if (NucManyMethod == "cyto3") {
        ncwOut = ncwModel + " runs at a nucleus size of " + d2s(NucCpSize[0], 1) + " px across" + ncwUm + ", the median from its size model on " + ncwOn;
        return ncwOut;
    }
    if (NucCpSize[2] == 0) {
        ncwOut = ncwModel + " runs at its own scale, because no nucleus was found to measure the size from";
        return ncwOut;
    }
    if (NucCpSize[0] > 0) {
        ncwOut = ncwModel + " runs with the nuclei scaled from " + d2s(NucCpSize[1], 1) + " px" + ncwUm + " to " + d2s(CELLPOSE_RESCALE_TO_PX, 0)
            + " px across. Their median was measured on " + ncwOn;
        return ncwOut;
    }
    ncwOut = ncwModel + " runs at its own scale. The median nucleus measured " + d2s(NucCpSize[1], 1) + " px across" + ncwUm + " on " + ncwOn;
    return ncwOut;
}

/* The device Cellpose ran on, comma-free, as the helper's device said
 * before the worker stopped (NucCpEnd), or as start said when it was not
 * asked: the CPU with its threads, or the GPU by its card's name. A run whose
 * GPU failed ends on the CPU, and NucCpGpuWhy says why
 */
function NucCpDeviceWords(ndwStart, ndwThreads) {
    ndwDev = ndwStart;
    ndwF = split(NucCpDevice, "|");
    if (ndwF.length >= 2) {
        if (ndwF[0] == "OK") {
            if (ndwF[1] != "none") ndwDev = ndwF[1];
        }
    }
    if (ndwDev == "not recorded") return "on a device not recorded";
    if (startsWith(ndwDev, "GPU ")) return "on the GPU (" + replace(substring(ndwDev, 4), ",", "") + ")";
    return "on the CPU with " + ndwThreads + " threads";
}

/* The torch the worker ran on as it stopped, as the helper's device said
 * (NucCpEnd), or as start said when it was not asked: a run whose GPU failed
 * ends on the CPU's torch
 */
function NucCpTorchNow(ntnStart) {
    ntnF = split(NucCpDevice, "|");
    if (ntnF.length < 4) return ntnStart;
    if (ntnF[0] != "OK") return ntnStart;
    if (ntnF[3] == "-") return ntnStart;
    return ntnF[3];
}

//Why a machine with a GPU route ran on the CPU, comma-free, or ""
function NucCpGpuWhy() {
    ngwF = split(NucCpDevice, "|");
    if (ngwF.length < 3) return "";
    if (ngwF[0] != "OK") return "";
    if (ngwF[2] == "-") return "";
    return replace(ngwF[2], ",", " -");
}

/* One stage's times from NucCpTimes at ntpAt (1 the size pass, 5 the
 * measurement pass's calls): the whole, the selections, a selection's, and
 * of that Cellpose's network and its building of the nuclei from the flows,
 * comma-free
 */
function NucCpTimePart(ntpAt) {
    ntpN = NucCpTimes[ntpAt + 3];
    ntpAll = CellposeTimeWords(NucCpTimes[ntpAt] / 1000);
    ntpEach = CellposeTimeWords(NucCpTimes[ntpAt] / 1000 / ntpN);
    ntpNet = CellposeTimeWords(NucCpTimes[ntpAt + 1] / ntpN);
    ntpBuild = CellposeTimeWords(NucCpTimes[ntpAt + 2] / ntpN);
    ntpOn = RecordCount(ntpN, NucCpUnit[0], NucCpUnit[1]);
    ntpOut = ntpAll + " for " + ntpOn + " - " + ntpEach + " a " + NucCpUnit[0] + " of which Cellpose's network took " + ntpNet
        + " and building the nuclei from its flows " + ntpBuild;
    return ntpOut;
}

/* Image processing's Cellpose helpers, hand-copied byte for byte (verify.sh's
 * shared names): the root, the compiled helper, a call's answer as it is,
 * a model's name, a median, and seconds in the step list clock's words
 */
function CellposeRoot() {
	crR = getArgument();
	crR = replace(crR, "\\\\", "/");
	if (!endsWith(crR, "/")) crR = crR + "/";
	return crR;
}

function CellposeLoad() {
	CompiledLoad("Cellpose.groovy", "FluoroMapCellpose", "cellpose", "Cellpose");
}

function CellposeCallRaw(ccArgs) {
	CellposeLoad();
	//Assigned: a bare call() prints what it returns to the Log
	ccOld = call("java.lang.System.setProperty", "fluoromap.cellpose.args", ccArgs);
	ccOut = call("ij.IJ.getProperty", "fluoromap.cellpose.obj");
	return ccOut;
}

function CellposeLabel(clM) {
	if (clM == "sam") return "Cellpose-SAM";
	return "cyto3";
}

function CellposeMedian(cmdV) {
	if (cmdV.length == 0) return 0;
	cmdS = Array.copy(cmdV);
	Array.sort(cmdS);
	cmdMid = floor(cmdS.length / 2);
	cmdOut = cmdS[cmdMid];
	if (cmdS.length % 2 == 0) cmdOut = (cmdS[cmdMid - 1] + cmdS[cmdMid]) / 2;
	return cmdOut;
}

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

/* CELLPOSE'S NUCLEI OVER THE SELECTION'S BOX IN 3D (Nuc3ManyPipeline's step
 * 1 under Cellpose): the helper's segment3d on nclLand, the nuclear channel
 * through every plane with its hot pixels repaired (32-bit, the stack chain3d
 * is given), in true 3D at the run's size (NucCpSizeAt), the selection's
 * anisotropy (its z step over its pixel width) and Flow smoothing made voxels
 * from its own voxel (Nuc3CpSmoothing), the labels written straight into the
 * 16-bit stack nclLab, as Cellpose numbers them. clip3d then clips and
 * numbers them. KEPT, as NucCpLabels keeps Many nuclei's: the labels as they came
 * are saved to a temporary TIFF (NucCpKept), keyed by the model, the size,
 * the nuclear channel, the selection (CleanName), its frame (NucCpFrame, Many
 * nuclei 3D T's) and the smoothing, so Re-render and the pass take that
 * selection's back without Cellpose. The
 * worker keeps the last stack's flows (NucCpFlows: this macro's key and the
 * helper's), so a new smoothing on the same selection rebuilds the nuclei
 * without the network (rebuild3d), and an answer other than OK runs segment3d
 * again. Before the network, the memory guard (Nuc3CpMemory). A call during
 * the pass (NucCpPass[0] 1) is timed into the record's segment line.
 */
function Nuc3CpLabels(nclLand, nclLab, nclW, nclH, nclZ) {
    nclSize = NucCpSizeAt(CellPxUm, CellPhUm);
    nclFlowKey = NucManyMethod + "|" + d2s(nclSize, 4) + "|" + d2s(NUC_CHANNEL, 0) + "|" + CleanName + "|" + d2s(NucCpFrame, 0);
    nclSmooth = Nuc3CpSmoothing();
    nclKey = nclFlowKey + "|" + nclSmooth;
    nclKept = 0;
    nclWas = NucCpKept[0];
    if (lengthOf(nclKey) == lengthOf(nclWas)) {
        if (startsWith(nclKey, nclWas)) {
            if (File.exists(NucCpKept[1])) nclKept = 1;
        }
    }
    if (nclKept == 1) {
        close("Nuc Cp Kept");
        open(NucCpKept[1]);
        rename("Nuc Cp Kept");
        imageCalculator("Add stack", "Nucleus labels", "Nuc Cp Kept");
        close("Nuc Cp Kept");
        return;
    }
    nclT0 = getTime();
    nclOut = "";
    nclFlowWas = NucCpFlows[0];
    if (lengthOf(nclFlowKey) == lengthOf(nclFlowWas)) {
        if (startsWith(nclFlowKey, nclFlowWas)) {
            nclOut = CellposeCallRaw("rebuild3d|" + d2s(nclLab, 0) + "|" + nclSmooth + "|" + NucCpFlows[1] + "|-2");
            if (!startsWith(nclOut, "OK|")) nclOut = "";
        }
    }
    if (nclOut == "") {
        Nuc3CpMemory(nclW, nclH, nclZ);
        NucCpFlows[0] = "";
        nclHelperKey = "nuclei3d-" + d2s(getTime(), 0);
        nclAniso = CellPdUm / CellPxUm;
        nclOut = NucCpCall("segment3d|" + d2s(nclLand, 0) + "|" + d2s(nclLab, 0) + "|" + d2s(nclSize, 4)
            + "|" + d2s(nclAniso, 6) + "|" + nclSmooth + "|" + nclHelperKey + "|-2");
        NucCpFlows[0] = nclFlowKey;
        NucCpFlows[1] = nclHelperKey;
    }
    if (NucCpPass[0] == 1) {
        nclF = split(nclOut, "|");
        NucCpTimes[5] = NucCpTimes[5] + getTime() - nclT0;
        NucCpTimes[6] = NucCpTimes[6] + parseFloat(nclF[4]);
        NucCpTimes[7] = NucCpTimes[7] + parseFloat(nclF[5]);
        NucCpTimes[8] = NucCpTimes[8] + 1;
    }
    if (NucCpPass[0] == 0) {
        close("Nuc Cp Kept");
        selectImage(nclLab);
        run("Select None");
        run("Duplicate...", "title=[Nuc Cp Kept] duplicate");
        saveAs("Tiff", NucCpKept[1]);
        close();
        NucCpKept[0] = nclKey;
    }
}

/* NO NUCLEUS AS DIM AS THE BACKGROUND, UNDER CELLPOSE: no real nucleus is that
 * dim. Cellpose stretches each
 * stack's own contrast, so on a stack of noise alone it can draw nuclei, whose
 * mean is the background's. Each label of nddLab (Nuc3CpLabels', as Cellpose
 * numbers them) with at least nddMin voxels whose mean in nddLand, the nuclear
 * channel, stands no more than NUC3_CP_DIM noise widths over the z stack's
 * field background (nddBg and nddBgW, Bg3D and BgW3D) is set to 0, whole,
 * before clip3d numbers and clips the rest; clip3d drops the smaller ones. The
 * margin is there because half of those means fall just above the background.
 * With no background read nothing is dropped. NucCpDim is how many of
 * them the selection would have kept: those with nddMin voxels in the column
 * nddCol, whole inside it when the edge rule is Exclude.
 */
function Nuc3CpDropDim(nddLand, nddLab, nddCol, nddBg, nddBgW, nddMin, nddZ) {
    NucCpDim = 0;
    if (isNaN(nddBg)) return;
    nddTop = nddBg + NUC3_CP_DIM * nddBgW;
    nddOut = ObjectStatsCall("labels3d|" + d2s(nddLab, 0) + "|" + d2s(nddLand, 0) + "|1");
    nddLines = split(nddOut, "\n");
    nddList = newArray(0);
    for (ndl = 1; ndl < nddLines.length; ndl++) {
        nddF = split(nddLines[ndl], ",");
        nddVox = parseFloat(nddF[1]);
        if (nddVox < nddMin) continue;
        nddMean = parseFloat(nddF[5]) / nddVox;
        if (nddMean > nddTop) continue;
        nddList = Array.concat(nddList, parseInt(nddF[0]));
    }
    if (nddList.length == 0) return;
    //Their voxels inside the column, 255 each, from the same call on it
    nddOut = ObjectStatsCall("labels3d|" + d2s(nddLab, 0) + "|" + d2s(nddCol, 0) + "|1");
    nddLines = split(nddOut, "\n");
    nddAt = 0;
    for (ndl = 1; ndl < nddLines.length; ndl++) {
        if (nddAt >= nddList.length) break;
        nddF = split(nddLines[ndl], ",");
        if (parseInt(nddF[0]) != nddList[nddAt]) continue;
        nddAt++;
        nddIn = round(parseFloat(nddF[5]) / 255);
        if (nddIn < nddMin) continue;
        if (NucManyEdge == 1) {
            if (nddIn < parseFloat(nddF[1])) continue;
        }
        NucCpDim++;
    }
    selectImage(nddLab);
    run("Select None");
    for (ndz = 1; ndz <= nddZ; ndz++) {
        setSlice(ndz);
        for (ndl = 0; ndl < nddList.length; ndl++) changeValues(nddList[ndl], nddList[ndl], 0);
    }
    setSlice(1);
}

/* Flow smoothing as segment3d takes it: the sigmas in voxels, z,y,x, from the
 * microns across and in z (NucCpFlowUm) and the selection's own voxel
 * (CellPxUm, CellPhUm, CellPdUm), or 0 when both are off
 */
function Nuc3CpSmoothing() {
    ncfOff = 0;
    if (!(NucCpFlowUm[0] > 0)) {
        if (!(NucCpFlowUm[1] > 0)) ncfOff = 1;
    }
    if (ncfOff == 1) return "0";
    ncfZ = NucCpFlowUm[1] / CellPdUm;
    ncfY = NucCpFlowUm[0] / CellPhUm;
    ncfX = NucCpFlowUm[0] / CellPxUm;
    ncfOut = d2s(ncfZ, 6) + "," + d2s(ncfY, 6) + "," + d2s(ncfX, 6);
    return ncfOut;
}

/* THE MEMORY GUARD, before Cellpose's network runs on a stack (the scope's
 * "Memory, the 3D risk"): the worker's peak estimated from the voxels it
 * works on, the stack stretched in z by the anisotropy and, at a size given,
 * scaled in the plane by 30 over it, NUC3_CP_BYTES[0] bytes each (the image,
 * the three flows and the cell probability in float32, and each view's
 * output while it runs), and the flows again at the stack's own size,
 * NUC3_CP_BYTES[1] bytes a voxel. Read from Cellpose's code, not measured.
 * Over the memory this computer has free (Java's operating system bean), the
 * run stops in plain words: the selection, its size, what it needs and what
 * is free. A computer that does not say what is free is not stopped.
 */
function Nuc3CpMemory(nmmW, nmmH, nmmZ) {
    nmmScale = 1;
    nmmSize = NucCpSizeAt(CellPxUm, CellPhUm);
    if (nmmSize > 0) nmmScale = 30 / nmmSize;
    nmmAniso = CellPdUm / CellPxUm;
    nmmIn = nmmW * nmmH * nmmZ;
    nmmNeed = nmmIn * nmmAniso * nmmScale * nmmScale * NUC3_CP_BYTES[0] + nmmIn * NUC3_CP_BYTES[1];
    nmmText = eval("script", "var r = -1; try { r = Packages.java.lang.management.ManagementFactory.getOperatingSystemMXBean().getFreeMemorySize(); } catch (e) { r = -1; } '' + r;");
    nmmFree = parseFloat(nmmText);
    if (isNaN(nmmFree)) return;
    if (nmmFree <= 0) return;
    if (nmmNeed <= nmmFree) return;
    nmmModel = CellposeLabel(NucManyMethod);
    close("*");
    exit("This selection is too large for " + nmmModel + " in 3D on this computer:\n" + CleanName + "\n \n"
        + "Its z stack is " + d2s(nmmW, 0) + " x " + d2s(nmmH, 0) + " pixels x " + d2s(nmmZ, 0) + " planes. Cellpose would need\n"
        + "about " + d2s(nmmNeed / 1e9, 1) + " GB of memory for it, and this computer has " + d2s(nmmFree / 1e9, 1) + " GB free.\n \n"
        + "Close other programs and run it again, draw smaller selections, or\n"
        + "choose Thresholding.");
}

/* Flow smoothing in the settings file's words, comma-free */
function Nuc3CpFlowWords() {
    nfwA = d2s(NucCpFlowUm[0], ShownPlaces(NucCpFlowUm[0], 0));
    nfwZ = d2s(NucCpFlowUm[1], ShownPlaces(NucCpFlowUm[1], 0));
    nfwOff = 0;
    if (!(NucCpFlowUm[0] > 0)) {
        if (!(NucCpFlowUm[1] > 0)) nfwOff = 1;
    }
    if (nfwOff == 1) return "Off - the nuclei built from Cellpose's flows as its network gave them";
    nfwOut = nfwA + " um across and " + nfwZ + " um in z. A Gaussian on Cellpose's flows before the nuclei are built from them, with its sigma on each axis converted to voxels by each selection's own voxel size. 0 is off";
    return nfwOut;
}

/* The settings file's rows for Cellpose in 3D, key then value, comma-free,
 * as NucCpSettingsPairs words Many nuclei's, with the anisotropy, the plane the
 * size was measured on and Flow smoothing
 */
function Nuc3CpSettingsPairs() {
    ncrModel = CellposeLabel(NucManyMethod);
    ncrF = split(NucCpStarted, "|");
    if (ncrF.length < 8) ncrF = newArray("", "not recorded", "not recorded", "not recorded", "not recorded", "not recorded", "not recorded", "not recorded");
    ncrWhat = "Cellpose's newest model";
    if (NucManyMethod == "cyto3") ncrWhat = "Cellpose 3's general model";
    ncrSize = NucCpSizeWords();
    ncrTorch = NucCpTorchNow(ncrF[4]);
    ncrDev = NucCpDeviceWords(ncrF[6], ncrF[7]);
    ncrOut = newArray("Nuclei found by", ncrModel + " - " + ncrWhat + " - in true 3D on the nuclear channel, over each selection's whole box and every plane, with camera hot pixels repaired. Cellpose scales each stack's intensities itself, so no field background is used",
        "Cellpose weights", ncrF[1] + " - SHA-256 " + ncrF[2],
        "Cellpose software", "Cellpose " + ncrF[3] + " - torch " + ncrTorch + " - Python " + ncrF[5] + " - " + ncrDev + " through Appose");
    ncrWhy = NucCpGpuWhy();
    if (ncrWhy != "") ncrOut = Array.concat(ncrOut, "Cellpose on the CPU because", ncrWhy);
    ncrFlow = Nuc3CpFlowWords();
    ncrRest = newArray("Nucleus size given to Cellpose", ncrSize,
        "Nucleus size measured on", "the plane of each sized " + NucCpUnit[0] + "'s nuclear channel that is brightest inside its outline, over its whole box. Cellpose's size model reads one plane",
        "Anisotropy", "each selection's own z step over its pixel width. Cellpose stretches the stack in z by this and runs its network over the stack three ways (xy, xz and yz)",
        "Flow smoothing", ncrFlow,
        "Cellpose's own settings (fixed)", "true 3D - flow threshold 0.4 - cell probability threshold 0 - objects under 15 voxels dropped by Cellpose itself",
        "Nuclei no brighter than the background (fixed)", "Left out - a nucleus found by Cellpose whose mean in the nuclear channel is no more than " + d2s(NUC3_CP_DIM, 2) + " of the background's noise width above the z stack's field background on that " + NucCpUnit[0] + ". Cellpose can find one where there is only noise. If no background could be read, none are left out",
        "Nuclei no brighter than the background left out", d2s(NucCpDimN, 0));
    ncrOut = Array.concat(ncrOut, ncrRest);
    if (NucCpTimes[0] > 0) {
        ncrT = CellposeTimeWords(NucCpTimes[0] / 1000);
        ncrOut = Array.concat(ncrOut, "Time to start Cellpose", ncrT);
    }
    if (NucCpTimes[4] > 0) {
        ncrT = NucCpTimePart(1);
        ncrOut = Array.concat(ncrOut, "Time to measure the nucleus size", ncrT);
    }
    if (NucCpTimes[8] > 0) {
        ncrT = NucCpTimePart(5);
        ncrOut = Array.concat(ncrOut, "Time to segment", ncrT);
    }
    ncrCite = "Stringer C - Wang T - Michaelos M and Pachitariu M (2021) Nature Methods 18:100-106 (Cellpose) and Stringer C and Pachitariu M (2025) Nature Methods (Cellpose3)";
    if (NucManyMethod == "sam") ncrCite = "Pachitariu M - Rariden M and Stringer C (2025) bioRxiv 10.1101/2025.04.28.651001 (Cellpose-SAM)";
    ncrOut = Array.concat(ncrOut, "Cite", ncrCite);
    return ncrOut;
}


/* SMART SETTINGS: one search on one selection, blind and in grey. Each
 * candidate is the finder's chain3d at a Local intensity and a Nucleus split on the
 * selection's column (Nuc3SmartChain), shown as a page of PlaneRound
 * (Measurement windows.js): the planes tiled, the xz and yz side views and
 * the 3D panel, each nucleus in a colour of its own, the count beside the
 * selection's name. Round 1 is the Local intensity ladder (NUC3_LI_LADDER,
 * the value in force added when it is not on it) at the split in force. The
 * strip's Re-render objects section moves the search from the page shown:
 *   Refine threshold  Local intensity around the page's, NucSmartFactor
 *                     apart (NUC3_LI_FACTOR, its square root each later
 *                     refining round), the split held
 *   Split more        NUC3_SPLIT_LADDER's steps below the page's split (every
 *                     step when the split is off), the threshold held: only
 *                     renders with more nuclei than the page, one per count,
 *                     the closest step first
 *   Split less        the steps above it: only renders with fewer nuclei
 * and its Smoothing field, which applies from the next render. The page the
 * button was pressed on is the round's current page. Split more and Split
 * less bound the count for every later round on the selection (above the
 * page's for Split more, under it for Split less), as the 2D nucleus step's
 * marks do, and New selection, which renders the round again on another
 * selection, lets the bounds go. A round with no page but its current one
 * keeps the pages it had and says so in red. Accept this page takes its
 * Local intensity and split, and the preview window follows on them, on
 * the same selection (VisIndex). A harness answers through
 * Nuc3ManyPagesScripted, one answer per showing separated by
 * "||" (button=refine, more, less, accept or new, page=<0-based>,
 * smoothing=<px>); the last repeats. Returns with batch mode on and every
 * image closed.
 */
function Nuc3ManySearch() {
    setBatchMode(true);
    close("*");
    NucSmartLo = 0;
    NucSmartHi = 0;
    NucSmartWarn = "";
    NucSmartFactor = NUC3_LI_FACTOR;
    NucSmartLens = "";
    NucCandTitle = newArray(0);
    NucOldTitle = newArray(0);
    Nuc3SmartOpen(VisIndex);
    NucSmartRound = 1;
    Nuc3SmartLadder();
    msGot = Nuc3SmartRun(0, 0, 0);
    msDone = 0;
    while (msDone == 0) {
        msAns = Nuc3SmartShow();
        msLines = split(msAns, "\n");
        msBtn = GetStoredParameter(msLines, "button");
        NucSmartWarn = "";
        msK = Nuc3SmartAnswerCand(msLines);
        msOk = Nuc3SmartSmoothing(msLines);
        if (msOk == 0) msBtn = "again";
        if (msBtn == "accept") {
            NucManyLocal = NucCandLocal[msK];
            NucManySplitUm = NucCandSplit[msK];
            msDone = 1;
        } else if (msBtn == "refine") {
            Nuc3SmartSave();
            Nuc3SmartRefineList(msK);
            msGot = Nuc3SmartRun(0, 0, 1);
            if (msGot == 1) {
                NucSmartRound++;
                NucSmartFactor = sqrt(NucSmartFactor);
            } else NucSmartWarn = "No nearby Local intensity gives a count between the two pages you marked";
        } else if (msBtn == "more") {
            msC = NucCandN[msK];
            Nuc3SmartSave();
            Nuc3SmartSplitList(msK, 1);
            msGot = Nuc3SmartRun(1, 1, 1);
            if (msC > NucSmartLo) NucSmartLo = msC;
            if (msGot == 1) NucSmartRound++;
            else NucSmartWarn = "No other Nucleus split gives more nuclei than that page";
        } else if (msBtn == "less") {
            msC = NucCandN[msK];
            Nuc3SmartSave();
            Nuc3SmartSplitList(msK, -1);
            msGot = Nuc3SmartRun(1, -1, 1);
            if (NucSmartHi == 0) NucSmartHi = msC;
            if (msC < NucSmartHi) NucSmartHi = msC;
            if (msGot == 1) NucSmartRound++;
            else NucSmartWarn = "No other Nucleus split gives fewer nuclei than that page";
        } else if (msBtn == "new") {
            Nuc3SmartCloseTitles(NucCandTitle);
            NucCandTitle = newArray(0);
            Nuc3SmartOpen(-1);
            NucSmartLo = 0;
            NucSmartHi = 0;
            NucSmartLens = "";
            msGot = Nuc3SmartRun(NucSmartKind, 0, 0);
        } else if (msBtn != "again") {
            close("*");
            exit(MeasureName + "'s Smart settings window gave an answer FluoroMAP cannot read:\n \n" + msAns);
        }
    }
    VisIndex = NucSmartIdx;
    Nuc3SmartCloseTitles(NucCandTitle);
    Nuc3SmartCloseTitles(NucOldTitle);
    NucCandTitle = newArray(0);
    NucOldTitle = newArray(0);
    msFree = NucFinder3DCall("forget3d");
    close("*");
}

/* Selection soIdx, or another one at random with -1 (Nuc3SmartImage), opened
 * and made ready for the pages: its column
 * (Nuc3SmartCol, the outline filled on every plane), the nuclear channel
 * through every plane with its hot pixels repaired, 32-bit (Nuc3SmartRaw,
 * kept for every page, so the finder keeps its local mean), the display
 * stack the pages draw on (Nuc3SmartBase: the repaired channel on a linear
 * range from its maximum projection inside the outline, the family's
 * auto-brightness, 8-bit; the window adds the gamma) and the outline's
 * footprint (Nuc3SmartRegion), each in the selection's voxel. A selection
 * with no outline stops the run, as Mito morphology 3D's search does.
 */
function Nuc3SmartOpen(soIdx) {
    close("Nuc3SmartCol");
    close("Nuc3SmartRaw");
    close("Nuc3SmartBase");
    close("Nuc3SmartRegion");
    Nuc3SmartImage(soIdx);
    selectImage("Original Image");
    getVoxelSize(soPw, soPh, soPd, soUnit);
    CellPxUm = soPw;
    CellPhUm = soPh;
    CellPdUm = soPd;
    CellVoxUm3 = soPw * soPh * soPd;
    soHave = SelectionROI();
    if (!soHave) {
        close("*");
        exit("This selection has no outline to find nuclei inside:\n" + NucSmartName + "\n \n"
            + "The outline should be overlay entry 0 of the file. Make the selections again.");
    }
    getDimensions(soW, soH, soC, soZ, soT);
    run("Select None");
    newImage("Nuc3SmartCol", "8-bit black", soW, soH, soZ);
    soIn = CellOutlineOn("Nuc3SmartCol");
    if (!soIn) {
        close("*");
        exit("This selection's outline could not be placed on its z stack:\n" + NucSmartName);
    }
    setColor(255);
    for (soz = 1; soz <= soZ; soz++) {
        setSlice(soz);
        fill();
    }
    run("Select None");
    setVoxelSize(CellPxUm, CellPhUm, CellPdUm, "micron");
    soSlot = ActualChannel(NUC_CHANNEL);
    selectImage("Original Image");
    run("Select None");
    if (soC > 1) run("Duplicate...", "title=Nuc3SmartRaw duplicate channels=" + d2s(soSlot, 0));
    else run("Duplicate...", "title=Nuc3SmartRaw duplicate");
    run("Remove Overlay");
    NucSmartBg = Bg3D[NUC_CHANNEL - 1];
    soBgW = BgW3D[NUC_CHANNEL - 1];
    soHot = Repair3DHotPixels("Nuc3SmartRaw", NucSmartBg, soBgW);
    selectImage("Nuc3SmartRaw");
    run("Select None");
    run("32-bit");
    setVoxelSize(CellPxUm, CellPhUm, CellPdUm, "micron");
    run("Z Project...", "projection=[Max Intensity]");
    rename("Nuc3SmartMax");
    soOn = CellOutlineOn("Nuc3SmartMax");
    autoBrightnessLinearFor(0);
    getMinAndMax(soLo, soHi);
    run("Select None");
    close("Nuc3SmartMax");
    selectImage("Nuc3SmartRaw");
    run("Duplicate...", "title=Nuc3SmartBase duplicate");
    setMinAndMax(soLo, soHi);
    run("8-bit");
    setVoxelSize(CellPxUm, CellPhUm, CellPdUm, "micron");
    selectImage("Nuc3SmartCol");
    run("Duplicate...", "title=Nuc3SmartRegion range=1-1");
    close("Original Image");
}

/* The frame the pages show, opened as Original Image (Nuc4ManyOpenFrame):
 * selection siIdx at the frame shown last (VisFrame), or with -1 another
 * selection and frame at random (Nuc4ManyShowFrame). Sets NucSmartIdx, the
 * selection's name and frame for a stop's message, NucSmartName, and what its
 * pages call it, NucSmartLabel, the frame alone. The 3D
 * routine's opens a selection, so the two copies differ (verify.sh)
 */
function Nuc3SmartImage(siIdx) {
    if (siIdx < 0) {
        Nuc4ManyShowFrame(1);
    } else {
        VisIndex = siIdx;
        Nuc4ManyShowFrame(0);
    }
    NucSmartIdx = VisIndex;
    NucSmartLabel = ", frame " + d2s(VisFrame, 0) + " of " + d2s(VisFrames, 0);
    NucSmartName = NameList[VisIndex] + NucSmartLabel;
    NucSmartLabel = "This selection" + NucSmartLabel;
}

//Round 1: the Local intensity ladder at the split in force, the value in force added when it is not on it
function Nuc3SmartLadder() {
    lsText = split(NUC3_LI_LADDER, ",");
    lsLis = newArray(0);
    lsHave = 0;
    for (ls = 0; ls < lsText.length; ls++) {
        lsV = parseFloat(lsText[ls]);
        if (abs(lsV - NucManyLocal) < 0.001) lsHave = 1;
        lsLis = Array.concat(lsLis, lsV);
    }
    if (lsHave == 0) lsLis = Array.concat(lsLis, NucManyLocal);
    Array.sort(lsLis);
    NucCandLocal = lsLis;
    NucCandSplit = newArray(lsLis.length);
    NucCandCur = newArray(lsLis.length);
    for (ls = 0; ls < lsLis.length; ls++) {
        NucCandSplit[ls] = NucManySplitUm;
        if (abs(lsLis[ls] - NucManyLocal) < 0.001) NucCandCur[ls] = 1;
    }
}

//A refining round around candidate rlK: Local intensity at two steps of NucSmartFactor either side, its split held
function Nuc3SmartRefineList(rlK) {
    rlLi = NucCandLocal[rlK];
    rlSp = NucCandSplit[rlK];
    rlF = NucSmartFactor;
    NucCandLocal = newArray(rlLi / (rlF * rlF), rlLi / rlF, rlLi, rlLi * rlF, rlLi * rlF * rlF);
    NucCandSplit = newArray(5);
    NucCandCur = newArray(5);
    for (rl = 0; rl < 5; rl++) {
        NucCandLocal[rl] = round(NucCandLocal[rl] * 100) / 100;
        NucCandSplit[rl] = rlSp;
    }
    NucCandLocal[2] = rlLi;
    NucCandCur[2] = 1;
}

/* A split round from candidate slK: first the candidate itself, current;
 * then the ladder's steps below its split for slDir 1 (Split more; every
 * step from the top when the split is off), above it for -1, the closest
 * first, its Local intensity held
 */
function Nuc3SmartSplitList(slK, slDir) {
    slLi = NucCandLocal[slK];
    slSp = NucCandSplit[slK];
    slSteps = split(NUC3_SPLIT_LADDER, ",");
    slLis = newArray(1);
    slLis[0] = slLi;
    slSps = newArray(1);
    slSps[0] = slSp;
    if (slDir > 0) {
        for (sl = slSteps.length - 1; sl >= 0; sl--) {
            slV = parseFloat(slSteps[sl]);
            slTake = 0;
            if (slSp <= 0) slTake = 1;
            else if (slV < slSp - 0.0001) slTake = 1;
            if (slTake == 1) {
                slLis = Array.concat(slLis, slLi);
                slSps = Array.concat(slSps, slV);
            }
        }
    } else {
        for (sl = 0; sl < slSteps.length; sl++) {
            slV = parseFloat(slSteps[sl]);
            slTake = 0;
            if (slSp > 0) {
                if (slV > slSp + 0.0001) slTake = 1;
            }
            if (slTake == 1) {
                slLis = Array.concat(slLis, slLi);
                slSps = Array.concat(slSps, slV);
            }
        }
    }
    NucCandLocal = slLis;
    NucCandSplit = slSps;
    NucCandCur = newArray(slLis.length);
    NucCandCur[0] = 1;
}

//The round shown, kept while the next one renders, so a round with nothing to show can go back to it
function Nuc3SmartSave() {
    NucOldLocal = NucCandLocal;
    NucOldSplit = NucCandSplit;
    NucOldCur = NucCandCur;
    NucOldN = NucCandN;
    NucOldVox = NucCandVox;
    NucOldTitle = NucCandTitle;
    NucOldKept = NucCandKept;
    NucOldPageOf = NucPageOf;
    NucOldPage = NucSmartPage;
    NucOldKind = NucSmartKind;
}

function Nuc3SmartRestore() {
    NucCandLocal = NucOldLocal;
    NucCandSplit = NucOldSplit;
    NucCandCur = NucOldCur;
    NucCandN = NucOldN;
    NucCandVox = NucOldVox;
    NucCandTitle = NucOldTitle;
    NucCandKept = NucOldKept;
    NucPageOf = NucOldPageOf;
    NucSmartPage = NucOldPage;
    NucSmartKind = NucOldKind;
    NucOldTitle = newArray(0);
}

/* The candidates (NucCand*) rendered, sifted and paged: srKind 0 a
 * threshold round, 1 a split round (candidate 0 the page it starts from),
 * srDir the split round's way (1 more nuclei, -1 fewer, 0 any). With
 * srRestore 1, a round that leaves no page but its current one gives way to
 * the round before (NucOld*, Nuc3SmartSave), and returns 0. Otherwise the
 * round before is let go and it returns 1.
 */
function Nuc3SmartRun(srKind, srDir, srRestore) {
    Nuc3SmartRender(srKind);
    Nuc3SmartKeep(srKind, srDir);
    //The 0/255 copies were for the fold alone
    for (sr = 0; sr < NucCandTitle.length; sr++) {
        srBin = replace(NucCandTitle[sr], "Nuc3P", "Nuc3B");
        close(srBin);
    }
    srOthers = 0;
    for (sr = 0; sr < NucCandKept.length; sr++) {
        if (NucCandKept[sr] == 1) {
            if (NucCandCur[sr] != 1) srOthers++;
        }
    }
    if (srRestore == 1) {
        if (srOthers == 0) {
            Nuc3SmartCloseTitles(NucCandTitle);
            Nuc3SmartRestore();
            return 0;
        }
    }
    for (sr = 0; sr < NucCandKept.length; sr++) {
        if (NucCandKept[sr] != 1) close(NucCandTitle[sr]);
    }
    Nuc3SmartCloseTitles(NucOldTitle);
    NucOldTitle = newArray(0);
    Nuc3SmartPages(srKind);
    NucSmartKind = srKind;
    return 1;
}

/* Every candidate on the selection: its labels (Nuc3P<n>, 16-bit), its
 * count and its voxels, through a 0/255 copy (Nuc3B<n>) the fold reads. A
 * split round's first candidate runs the whole chain and keeps its mask, so
 * each of the others is the split alone on that mask (split3d).
 */
function Nuc3SmartRender(rrKind) {
    rrN = NucCandLocal.length;
    NucCandN = newArray(rrN);
    NucCandVox = newArray(rrN);
    NucCandTitle = newArray(rrN);
    for (rr = 0; rr < rrN; rr++) {
        showStatus("Smart settings: rendering " + d2s(rr + 1, 0) + " of " + d2s(rrN, 0));
        NucSmartSerial++;
        rrTitle = "Nuc3P" + d2s(NucSmartSerial, 0);
        NucCandTitle[rr] = rrTitle;
        rrSplitOnly = 0;
        if (rrKind == 1) {
            if (rr > 0) rrSplitOnly = 1;
        }
        if (rrSplitOnly == 1) NucCandN[rr] = Nuc3SmartSplitOnly(NucCandSplit[rr], rrTitle);
        else NucCandN[rr] = Nuc3SmartChain(NucCandLocal[rr], NucCandSplit[rr], rrTitle);
        //Assigned first: a string built-in's value goes into a user function through a variable [rulebook]
        rrBin = replace(rrTitle, "Nuc3P", "Nuc3B");
        selectImage(rrTitle);
        run("Duplicate...", "title=" + rrBin + " duplicate");
        setThreshold(1, 65535);
        run("Convert to Mask", "method=Default background=Dark black");
        NucCandVox[rr] = Nuc3Count255(rrBin);
    }
    showStatus("");
}

//chain3d on the selection at Local intensity scLocal and split scSplit (um), its mask kept, into a new 16-bit stack scTitle; returns the count
function Nuc3SmartChain(scLocal, scSplit, scTitle) {
    selectImage("Nuc3SmartRaw");
    getDimensions(scW, scH, scC, scZ, scT);
    scRaw = getImageID();
    selectImage("Nuc3SmartCol");
    scCol = getImageID();
    newImage(scTitle, "16-bit black", scW, scH, scZ);
    setVoxelSize(CellPxUm, CellPhUm, CellPdUm, "micron");
    scLab = getImageID();
    scArgs = Nuc3ManyArgs(scRaw, scLab, scCol, NucSmartBg, scLocal, scSplit, scW, scH, 1);
    scOut = NucFinder3DCall(scArgs);
    scLines = split(scOut, "\n");
    scHead = split(scLines[0], "|");
    scN = parseInt(scHead[1]);
    return scN;
}

//The split alone at ssSplit (um) on the mask the last Nuc3SmartChain kept, into a new 16-bit stack ssTitle; returns the count
function Nuc3SmartSplitOnly(ssSplit, ssTitle) {
    selectImage("Nuc3SmartRaw");
    getDimensions(ssW, ssH, ssC, ssZ, ssT);
    newImage(ssTitle, "16-bit black", ssW, ssH, ssZ);
    setVoxelSize(CellPxUm, CellPhUm, CellPdUm, "micron");
    ssLab = getImageID();
    ssMinVox = Os3MinVoxels(NucManySizeUm3, CellVoxUm3);
    ssArgs = "split3d|" + d2s(ssLab, 0) + "|" + d2s(ssSplit / CellPxUm, 6) + "|" + d2s(ssMinVox, 0);
    ssOut = NucFinder3DCall(ssArgs);
    ssLines = split(ssOut, "\n");
    ssHead = split(ssLines[0], "|");
    ssN = parseInt(ssHead[1]);
    return ssN;
}

//The 255 voxels of a 0/255 stack
function Nuc3Count255(ctTitle) {
    selectImage(ctTitle);
    ctN = 0;
    for (ctz = 1; ctz <= nSlices; ctz++) {
        setSlice(ctz);
        getHistogram(ctHv, ctHc, 256);
        ctN = ctN + ctHc[255];
    }
    return ctN;
}

/* Which candidates make pages (NucCandKept): the current one always. Every
 * other inside the bounds Split more and Split less set (a count above
 * NucSmartLo, under NucSmartHi), in a split round with more nuclei than its
 * first candidate (kpDir 1) or fewer (-1), and one page per look: in a
 * split round the first of each count, in a threshold round the first of
 * candidates of one count whose masks match at NUC3_FOLD_DICE, unless a
 * later one is current, which keeps its page and drops the earlier one.
 */
function Nuc3SmartKeep(kpKind, kpDir) {
    kpN = NucCandLocal.length;
    NucCandKept = newArray(kpN);
    kpC0 = NucCandN[0];
    for (kp = 0; kp < kpN; kp++) {
        NucCandKept[kp] = 1;
        if (NucCandCur[kp] == 1) continue;
        kpCount = NucCandN[kp];
        if (NucSmartLo > 0) {
            if (kpCount <= NucSmartLo) NucCandKept[kp] = 0;
        }
        if (NucSmartHi > 0) {
            if (kpCount >= NucSmartHi) NucCandKept[kp] = 0;
        }
        if (kpKind == 1) {
            if (kpDir > 0) {
                if (kpCount <= kpC0) NucCandKept[kp] = 0;
            }
            if (kpDir < 0) {
                if (kpCount >= kpC0) NucCandKept[kp] = 0;
            }
        }
    }
    for (kp = 0; kp < kpN; kp++) {
        if (NucCandKept[kp] != 1) continue;
        for (kj = 0; kj < kp; kj++) {
            if (NucCandKept[kj] != 1) continue;
            if (NucCandN[kj] != NucCandN[kp]) continue;
            kpSame = 1;
            if (kpKind == 0) kpSame = Nuc3SmartAlike(kj, kp);
            if (kpSame == 1) {
                kpDrop = kp;
                if (NucCandCur[kp] == 1) kpDrop = kj;
                if (NucCandCur[kpDrop] == 1) kpDrop = -1;
                if (kpDrop >= 0) NucCandKept[kpDrop] = 0;
                if (kpDrop == kp) kj = kp;
            }
        }
    }
}

/* Whether candidates saA and saB look alike: Dice of their masks
 * (2|A and B| / (|A| + |B|)) at NUC3_FOLD_DICE or more, 1 when both are
 * empty; a pair whose voxel counts alone keep it under is not intersected
 */
function Nuc3SmartAlike(saA, saB) {
    saNa = NucCandVox[saA];
    saNb = NucCandVox[saB];
    if (saNa + saNb == 0) return 1;
    if (2 * minOf(saNa, saNb) / (saNa + saNb) < NUC3_FOLD_DICE) return 0;
    saTa = replace(NucCandTitle[saA], "Nuc3P", "Nuc3B");
    saTb = replace(NucCandTitle[saB], "Nuc3P", "Nuc3B");
    imageCalculator("AND create stack", saTa, saTb);
    saAnd = getTitle();
    saNab = Nuc3Count255(saAnd);
    close(saAnd);
    if (2 * saNab / (saNa + saNb) < NUC3_FOLD_DICE) return 0;
    return 1;
}

/* The kept candidates as pages, least to most permissive as Mito
 * morphology 3D's: a threshold round by mask voxels, a split round by count,
 * fewest first; the page open the current candidate's
 */
function Nuc3SmartPages(spKind) {
    spKeys = newArray(0);
    spIdx = newArray(0);
    for (sp = 0; sp < NucCandLocal.length; sp++) {
        if (NucCandKept[sp] != 1) continue;
        spKey = NucCandVox[sp];
        if (spKind == 1) spKey = NucCandN[sp];
        spKey = spKey + sp / 1000;
        spKeys = Array.concat(spKeys, spKey);
        spIdx = Array.concat(spIdx, sp);
    }
    spRank = Array.rankPositions(spKeys);
    NucPageOf = newArray(spRank.length);
    for (sp = 0; sp < spRank.length; sp++) NucPageOf[sp] = spIdx[spRank[sp]];
    NucSmartPage = 0;
    for (sp = 0; sp < NucPageOf.length; sp++) {
        if (NucCandCur[NucPageOf[sp]] == 1) NucSmartPage = sp;
    }
}

function Nuc3SmartCloseTitles(ctList) {
    for (ct = 0; ct < ctList.length; ct++) {
        close(ctList[ct]);
        ctBin = replace(ctList[ct], "Nuc3P", "Nuc3B");
        close(ctBin);
    }
}

/* The pages, through PlaneRound (Measurement windows.js): one row, the
 * selection shown; a page per kept candidate, a letter and its count and no
 * setting (blind); the side views and, on screen, the 3D panel (the
 * renderer loaded first); the Re-render objects section with Smoothing; New
 * selection under the overview. Brightness, magnification, lens and page
 * carry to the next showing; the first opens at the family's opening
 * magnification, the lens centred. The
 * spec is kept in the Java property fluoromap.pages.last, as SheetAsk keeps
 * a sheet's. Returns the window's answer text.
 */
function Nuc3SmartShow() {
    selectImage("Nuc3SmartBase");
    ssBase = getImageID();
    getVoxelSize(ssPw, ssPh, ssPd, ssUnit);
    selectImage("Nuc3SmartRegion");
    ssRegion = getImageID();
    ssQ = EndOfRunQuote(NucSmartLabel);
    ssRows = "{label: " + ssQ + ", base: " + d2s(ssBase, 0) + ", region: " + d2s(ssRegion, 0)
        + ", gain: 1, zScale: " + d2s(ssPd / ssPw, 5) + "}";
    ssPages = "";
    for (pp = 0; pp < NucPageOf.length; pp++) {
        ppK = NucPageOf[pp];
        selectImage(NucCandTitle[ppK]);
        ppId = getImageID();
        ppLabel = fromCharCode(65 + (pp % 26));
        if (pp >= 26) ppLabel = ppLabel + d2s(floor(pp / 26), 0);
        ppCur = "false";
        if (NucCandCur[ppK] == 1) ppCur = "true";
        if (pp > 0) ssPages = ssPages + ", ";
        ssPages = ssPages + "{label: '" + ppLabel + "', sub: '', current: " + ppCur
            + ", masks: [" + d2s(ppId, 0) + "], objects: [" + d2s(NucCandN[ppK], 0) + "]}";
    }
    ssTitle = MeasureName + " - Smart settings round " + d2s(NucSmartRound, 0);
    ssNote = "One setting per page. Flip the pages with the arrow keys and compare the nuclei plane by plane, in the side views and in the 3D view";
    ssGroup = "group: 'Re-render objects'";
    ssButtons = "{key: 'refine', label: 'Refine threshold', " + ssGroup + "}"
        + ", {key: 'more', label: 'Split more', " + ssGroup + "}"
        + ", {key: 'less', label: 'Split less', " + ssGroup + "}"
        + ", {key: 'accept', label: 'Accept this page'}";
    ssFields = "{key: 'smoothing', label: 'Smoothing', value: '" + d2s(NucManySmooth, 0) + "', units: 'px', " + ssGroup + "}";
    //A harness's answers, "||"-separated, one per showing; the last repeats
    ssScr = Nuc3ManyPagesScripted;
    ssCut = indexOf(Nuc3ManyPagesScripted, "||");
    if (ssCut >= 0) {
        ssScr = substring(Nuc3ManyPagesScripted, 0, ssCut);
        Nuc3ManyPagesScripted = substring(Nuc3ManyPagesScripted, ssCut + 2);
    }
    NucSmartScripted = 0;
    if (ssScr != "") NucSmartScripted = 1;
    ssY = screenHeight * 0.12;
    if (MainWindowH > 0) ssY = MainWindowH + 8;
    ssSpec = "{title: " + EndOfRunQuote(ssTitle) + ", note: " + EndOfRunQuote(ssNote)
        + ", warning: " + EndOfRunQuote(NucSmartWarn)
        + ", rows: [" + ssRows + "], pages: [" + ssPages + "], page: " + d2s(NucSmartPage, 0)
        + ", marks: false, unit: 'nuclei'"
        + ", rowButtons: [{key: 'new', label: 'New selection'}]"
        + ", buttons: [" + ssButtons + "], fields: [" + ssFields + "]";
    //The family's opening magnification on the first showing, as Mito morphology 3D and Puncta count 3D open
    if (NucSmartZoom != "") ssSpec = ssSpec + ", zoom: " + NucSmartZoom;
    if (NucSmartBright != "") ssSpec = ssSpec + ", bright: " + NucSmartBright;
    if (NucSmartLens != "") ssSpec = ssSpec + ", lens: [[" + NucSmartLens + "]]";
    if (NucSmartScripted == 0) {
        CompiledLoad("Render 3D.groovy", "FluoroMapRender3D", "render3d", "3D view");
        ssSpec = ssSpec + ", view3d: true";
    }
    ssSpec = ssSpec + ", x: 0, y: " + d2s(ssY, 0) + ", scripted: " + EndOfRunQuote(ssScr) + "}";
    ssOld = call("java.lang.System.setProperty", "fluoromap.pages.last", ssSpec);
    ssOut = Nuc3WindowsCall("PlaneRound.show(" + ssSpec + ")");
    if (ssOut == "CANCEL") {
        close("*");
        exit;
    }
    if (ssOut == "HEADLESS") {
        close("*");
        exit(MeasureName + "'s Smart settings need a screen, and this ImageJ is running without one.");
    }
    ssLines = split(ssOut, "\n");
    ssV = GetStoredParameter(ssLines, "bright");
    if (ssV != "") NucSmartBright = ssV;
    ssV = GetStoredParameter(ssLines, "zoom");
    if (ssV != "") NucSmartZoom = ssV;
    ssV = GetStoredParameter(ssLines, "lens1");
    if (ssV != "") NucSmartLens = ssV;
    return ssOut;
}

//The candidate on the page the answer names (the page open when it names none)
function Nuc3SmartAnswerCand(acLines) {
    acV = GetStoredParameter(acLines, "page");
    acP = NucSmartPage;
    if (acV != "") acP = parseInt(acV);
    if (isNaN(acP)) acP = 0;
    if (acP < 0) acP = 0;
    if (acP > NucPageOf.length - 1) acP = NucPageOf.length - 1;
    NucSmartPage = acP;
    acK = NucPageOf[acP];
    return acK;
}

/* The Smoothing typed on the pages, from the next render: 1 when it reads
 * as a number 0 or more (rounded to whole pixels) or is absent; 0 with the
 * red line set, and the answer's button not acted on. A harness's answer
 * that does not read stops the run rather than ask again for ever.
 */
function Nuc3SmartSmoothing(smLines) {
    smText = GetStoredParameter(smLines, "smoothing");
    if (smText == "") return 1;
    smV = parseFloat(smText);
    smOk = 1;
    if (isNaN(smV)) smOk = 0;
    else if (smV < 0) smOk = 0;
    if (smOk == 0) {
        NucSmartWarn = "Type Smoothing as a number of pixels, 0 or more";
        if (NucSmartScripted == 1) {
            close("*");
            exit(MeasureName + " stopped: " + NucSmartWarn);
        }
        return 0;
    }
    NucManySmooth = round(smV);
    return 1;
}

/* One call into PlaneRound: Thresholding windows.js and Measurement
 * windows.js read from the root the main menu passes, with the call
 * appended, inside a try, and checked in the same eval with typeof, as the
 * block's MeasureSheetCall reads the options sheet. Read on every call, so
 * it needs no global.
 */
function Nuc3WindowsCall(wcCall) {
    wcRoot = getArgument();
    if (wcRoot == "") exit("Start this from the FluoroMAP main menu.\n \n"
        + ""
        + "It cannot find its windows when it is started any other way.");
    wcRoot = replace(wcRoot, "\\\\", "/");
    if (!endsWith(wcRoot, "/")) wcRoot = wcRoot + "/";
    wcA = wcRoot + "1 ROI selection/Automated ROI selection/Thresholding windows.js";
    wcB = wcRoot + "Shared scripts/Measurement windows.js";
    if (!File.exists(wcA)) exit("A window script is missing:\n" + wcA + "\n \n"
        + "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
    if (!File.exists(wcB)) exit("A window script is missing:\n" + wcB + "\n \n"
        + "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
    wcSource = File.openAsString(wcA) + "\n" + File.openAsString(wcB);
    wcOut = eval("script", wcSource + "\n(function() { if (typeof PlaneRound != 'object') return 'NOTLOADED|' + (typeof PlaneRound);"
        + " try { return '' + " + wcCall + "; } catch (e) { return 'ERROR|' + e; } })();");
    if (startsWith(wcOut, "NOTLOADED|")) exit("The Smart settings window could not be loaded:\n" + wcB + "\n \n"
        + "Details for a bug report: [" + substring(wcOut, 10) + "]");
    if (startsWith(wcOut, "ERROR|")) {
        close("*");
        exit("A window failed to open:\n" + wcOut);
    }
    return wcOut;
}


// =====================================================================
//                        Settings and record
// =====================================================================

/* What this run was set to, for a person reading the results later, in the
 * windows' words and order: the mask, the setup sheet, the preview window's
 * rows, the readouts sheet with the clock and the summaries, then the finder's
 * fixed settings (NUC3_MANY_FIXED), what the regions, the mask and the columns
 * mean, the voxel, the memory, the time and the counts, frames included.
 * Written on every run, Save masks only's included. No value carries a comma,
 * which the settings file's CsvText puts in quotes. The Measurement
 * record keeps arrays of its own, built below from the same values (guidelines,
 * The Measurement record), with the repeat settings beside them.
 */
function WriteNuc4ManySettings() {
    wmDesc = "";
    for (wmi = 0; wmi < SumCol.length; wmi++) {
        if (wmDesc != "") wmDesc = wmDesc + " ";
        wmDesc = wmDesc + SumCol[wmi];
    }
    if (wmDesc == "") wmDesc = "none";
    //Each readout ticked, by its name, with the parts ticked: "Nuclei count (Total / In mask)"
    wmReads = "";
    wmParts = newArray("Total", "In mask", "Outside mask");
    for (wr = 0; wr < NrKey.length; wr++) {
        wrOn = "";
        for (wrp = 0; wrp < 3; wrp++) {
            wrIs = ReadoutPart(ReadTicks[wr], wrp);
            if (wrIs == 1) {
                if (wrOn != "") wrOn = wrOn + " / ";
                wrOn = wrOn + wmParts[wrp];
            }
        }
        if (wrOn == "") continue;
        if (wmReads != "") wmReads = wmReads + "; ";
        wmReads = wmReads + NrLabel[wr] + " (" + wrOn + ")";
    }
    wmReads = replace(wmReads, fromCharCode(181) + "m", "um");
    wmReads = replace(wmReads, "um" + fromCharCode(179), "um^3");
    wmReads = replace(wmReads, ",", "");
    if (wmReads == "") wmReads = "None - Save masks only";
    wmChans = "";
    for (wc = 0; wc < MeasureChans.length; wc++) {
        if (wmChans != "") wmChans = wmChans + "; ";
        wmChans = wmChans + "Channel " + d2s(MeasureChans[wc], 0);
    }
    if (wmChans == "") wmChans = "None - no intensity readout ticked";
    wmBg = "No";
    if (Nuc3Subtract == 1) wmBg = "Yes - each frame's field background of the selection's z stack, as Segmentation recorded it, was subtracted from the means and not from the voxels. It is the most common value outside all the outlines in the field and a 4 um margin around them, over every plane of that frame. For a selection saved before Segmentation recorded it, the most common value outside its own outline, over every plane of each frame, was subtracted instead";
    if (Nuc3HasBackground != 1) wmBg = "No - the first selection's background could not be read on every channel and frame";
    if (IntensityOn != 1) wmBg = "No - no intensity readout ticked";
    wmOnly = "No";
    if (MasksOnly == 1) wmOnly = "Yes - every selection's Many_Nuclei_Mask was saved with its planes and frames and nothing was measured";
    wmMask = MaskSetting();
    wmOutput = OutputSetting(OutputKind);
    wmOver = OverTimeSetting(OverTimeTick);
    if (MasksOnly == 1) wmOver = "None - Save masks only";
    wmSec = d2s(FrameIntervalS, 4) + " s";
    if (IntervalUnknownUnit != "") wmSec = wmSec + " (a series' time unit " + IntervalUnknownUnit + " was not recognized and was read as seconds)";
    wmLabelCh = "the channel measured: one row per selection per channel with the count and size columns the same on each";
    if (MeasureChans.length == 0) wmLabelCh = "1 - a placeholder: no intensity readout was ticked so there is one row per selection";
    wmTime = TimeStamp();
    wmTime = TimeShown(wmTime);
    wmSource = SelectionsSetting();
    wmDrift = DriftSetting(DriftRegistered, DriftPartly, DriftUnmeasured, DriftOff, DriftNone);
    if (wmDrift == "") wmDrift = "No series measured";
    wmOther = CellsSkipped - NoMask - IntervalSkipped - NoNucleusSeries;
    wmMemory = Memory4DText();
    wmBudget = d2s(Frame4DCopies, 0) + " copy of a frame's channels and " + d2s(Frame4DMasks, 0) + " 8-bit stacks of a frame's planes for the work on one frame - beside the series held once and a mask's three bytes a voxel";
    wmPass = d2s(PassMs / 1000, 1) + " s";
    wmPerFrame = "No frame searched";
    if (FramesSearched > 0) wmPerFrame = d2s(PassMs / 1000 / FramesSearched, 3) + " s";
    wmPerSel = "No selection searched";
    if (SeriesSearched > 0) wmPerSel = d2s(PassMs / 1000 / SeriesSearched, 2) + " s";
    wmLocalText = d2s(NucManyLocal, ShownPlaces(NucManyLocal, 0));
    wmSplitText = d2s(NucManySplitUm, ShownPlaces(NucManySplitUm, 0)) + " um";
    wmSizeText = d2s(NucManySizeUm3, ShownPlaces(NucManySizeUm3, 1)) + " um^3";
    wmSmoothText = d2s(NucManySmooth, 0) + " px";
    wmEdgeAnswer = "Keep";
    wmEdgeWords = "Keep - where the selection's outline cuts a nucleus, only the part inside is measured. One whose part inside is smaller than the smallest nucleus is left out";
    if (NucManyEdge == 1) {
        wmEdgeAnswer = "Exclude";
        wmEdgeWords = "Exclude - a nucleus the selection's outline cuts is left out of the count and every readout";
    }
    //The stack-end row's answer in its words (the block's StackEndSetting), then what it means here
    wmEnd = StackEndSetting(Nuc3EdgeBlank);
    if (Nuc3EdgeBlank == 1) wmEnd = wmEnd + " - a nucleus that reaches the first or last plane on a frame is left out of that frame's mean and median nucleus volume. It is counted and its voxels are in the total volume and the share and every intensity";
    else wmEnd = wmEnd + " - a nucleus that reaches the first or last plane on a frame is measured as found";
    wmEnd = wmEnd + ". These nuclei are counted and their selections listed either way";
    if (MasksOnly == 1) wmEnd = "None - Save masks only";

    wmKeys = newArray(
        "Measured in mask",
        "Nuclear channel",
        "Local intensity",
        "Smoothing",
        "Nucleus split",
        "Smallest nucleus",
        "Nuclei at the selection's edge",
        "Output",
        "Readouts",
        "Measure these channels",
        "Subtract background",
        "Objects on the stack's first or last plane",
        "Report times and rates in",
        "Time between frames",
        "Time between frames came from",
        "Over time",
        "Save masks only",
        "Detection",
        "Frames registered",
        "Hot-pixel repair (fixed)",
        "Pre-threshold blur (fixed)",
        "Detail size (fixed)",
        "Seed strength (fixed)",
        "Global intensity (fixed)",
        "Pixel bridging (fixed)",
        "Min bridging brightness (fixed)",
        "Hole fill (fixed)",
        "Nuclei clipped to the selection's outline (fixed)",
        "Holes in each nucleus (fixed)",
        "Selection",
        "Nuclei",
        "The rest of the selection",
        "A frame with no nucleus",
        "Each readout over time",
        "In mask and Outside mask",
        "Many_Nuclei_Mask",
        "Columns written",
        "Nuclei_Count_3D",
        "Nuclei_Mean_Volume_um3_3D",
        "Nuclei_Median_Volume_um3_3D",
        "Nuclei_Total_Volume_um3_3D",
        "Nuclei_Volume_Fraction_3D",
        "Nuclei_Mean_Intensity_3D",
        "Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio_3D",
        "A region with no voxels",
        "Frame_Count_3D",
        "Region measured (Measurement 1)",
        "Channel column",
        "Selections",
        "Voxel size",
        "Selections at another voxel size",
        "Memory",
        "Memory for one frame's work (fixed)",
        "Selections found",
        "Selections measured",
        "Selections skipped - too large for memory",
        "Selections skipped - file not readable",
        "Selections skipped - no nucleus on any frame",
        "Selections skipped - not a series this program reads",
        "Selections skipped - no mask",
        "Selections skipped - different frame interval",
        "Selections skipped - merged from separate files",
        "Selections skipped - no background",
        "Selections that used the background of their own box",
        "Selections segmented without repairing hot pixels",
        "Frames searched",
        "Frames with a nucleus",
        "Frames measured",
        "Frames with no nucleus at or above the smallest nucleus",
        "Frames that could not be segmented",
        "Nuclei the outline cut - measured as their part inside",
        "Nuclei the outline cut - left out",
        "Nuclei on the stack's first or last plane",
        "Selections with a nucleus on the stack's first or last plane",
        "Many_Nuclei_Mask files saved",
        "Rows written",
        "Time measuring",
        "Time per frame",
        "Time per selection",
        "Run finished");

    wmVals = newArray(
        wmMask,
        "Channel " + d2s(NUC_CHANNEL, 0),
        wmLocalText + " - how much brighter than the mean of its surroundings a voxel must be to count as a nucleus, on the nucleus finder's scale of 2 x the square root of the intensity",
        wmSmoothText + " - a majority filter on the nuclei over a ball of that radius in 3D. 0 is off",
        wmSplitText + " - how much thicker a nucleus's middle must be than the neck it shares with a neighbor (as distance from the edge) for the two to be split. 0 is off",
        wmSizeText + " - the smallest object kept as a nucleus: its voxels times the selection's own voxel volume",
        wmEdgeWords,
        wmOutput,
        wmReads,
        wmChans,
        wmBg,
        wmEnd,
        ClockMode,
        wmSec,
        IntervalSource,
        wmOver,
        wmOnly,
        "Detection runs on each frame's z stack with these settings, with each threshold relative to that frame's own signal",
        wmDrift,
        "Yes - camera hot pixels repaired in the nuclear channel before anything is filtered on each frame (a column through every plane - on that frame's z stack field background). The intensity readouts read the selection's own voxels",
        d2s(NUC3_MANY_FIXED[0], 1) + " px sigma in the plane - in 3D the same distance in microns in z",
        "the selection's larger side in pixels (the local mean's sigma is set as OpenCV sets it for a block that wide), so the mean reaches past the stack's whole depth",
        "Off",
        d2s(NUC3_MANY_FIXED[1], 0) + " - Image processing's Global intensity, with its range taken inside the selection's outline through every plane. 100 is off",
        d2s(NUC3_MANY_FIXED[2], 1) + " um radius in the plane - made whole pixels from the selection's own pixel",
        d2s(NUC3_MANY_FIXED[3], 2) + " - as in Image processing, with its range taken inside the selection's outline through every plane",
        "Brightness " + d2s(NUC3_MANY_FIXED[4], 2) + " and holes up to " + d2s(NUC3_MANY_FIXED[5], 0) + " um^2, filled plane by plane against that frame's z stack field background. If no background was read, no holes are filled",
        "Yes - every filter runs on the selection's whole box on each frame, and every value the filters take from the image (the ranges for Global intensity and Min bridging brightness, and the median for filling holes) comes from that frame's voxels inside the outline through every plane. The nuclei are found over the box and then clipped to the outline",
        "Filled on each plane - each nucleus on its own",
        "the selection's own outline, the same on every frame (overlay entry 0), through every plane of that frame's z stack. Each selection stands for an organoid, an embryo or a field of cells. Every nucleus in it is found and measured on every frame, and each readout takes its nuclei together",
        "every nucleus at or above the smallest nucleus found on the nuclear channel inside the selection's outline on that frame, through every plane",
        "the selection's outline through every plane on that frame, without its nuclei. It stands for the cytoplasm only in a mask, so the ratio is offered only there",
        "measured. Its count, total volume and share are 0, and its mean and median volume and every intensity are NaN. Every summary includes it. A frame that could not be segmented is NaN and is left out",
        "each readout is measured on every frame as Many nuclei 3D measures a selection. Each summary uses the frames with a value. Slope is by least squares against each frame's time, per minute, or per frame in frame numbers",
        "On each frame, each readout is measured again inside that frame's planes of the selection's saved mask and outside them, plane by plane, both within the selection. A nucleus counts in each part it has a voxel in, with its whole volume in the mean and median volume and its voxels there in the total and the share. The mask was saved by another measurement and is used only here",
        "the nuclei found on every plane of each frame, NUMBERED THROUGH THE IMAGE ON EACH FRAME. A frame's labels start at 1 and continue across the image's selections on that frame, so no two nuclei on one frame of an image share a number. The same label on another frame is not the same nucleus. Object tracking follows them. Saved with the series' planes and frames in Masks/Many_Nuclei_Mask for every selection segmented, even one with no nucleus on any frame, with the nuclear channel as its channel. It is marked as holding many objects, and with this run's mark " + NucleusRunMark,
        wmDesc,
        "the nuclei in the selection on that frame, or for a part of it, the ones with a voxel there",
        "the mean of those nuclei's whole volumes in cubic microns: each one's voxels times the selection's own voxel volume",
        "the middle of the same whole volumes",
        "the nuclei's voxels in the region times the voxel volume",
        "the nuclei's voxels in the region divided by the region's. Offered only with a mask",
        "the mean intensity of the measured channel over every nucleus's voxels in the region on that frame minus that frame's background when Subtract background is Yes",
        "Nuclei_Mean_Intensity_3D divided by the mean over the rest of the region, both corrected for that frame's background when Subtract background is Yes. NaN when either is empty or the rest's corrected mean is not above 0. Offered only with a mask",
        "on that frame, a part of the selection with no voxels has a total volume of 0 and NaN for every other readout",
        "the frames measured: those segmented. Frame_Count_in_<mask>_3D and Frame_Count_outside_<mask>_3D: the frames measured with a voxel in that part",
        "every column's first word says what it measures: Nuclei for the nuclei taken together",
        wmLabelCh,
        wmSource,
        VoxelFirst,
        d2s(VoxelDiffer, 0),
        wmMemory,
        wmBudget,
        d2s(Found4DN, 0),
        d2s(CellsMeasured, 0),
        d2s(Big4DN, 0),
        d2s(Unread4DN, 0),
        d2s(NoNucleusSeries, 0),
        d2s(wmOther, 0),
        d2s(NoMask, 0),
        d2s(IntervalSkipped, 0),
        d2s(MergedSkipped, 0),
        d2s(NoBackground, 0),
        d2s(Bg3DOldN, 0),
        d2s(NoGuardN, 0),
        d2s(FramesSearched, 0),
        d2s(FramesFound, 0),
        d2s(FramesMeasuredAll, 0),
        d2s(FramesNoNucleus, 0),
        d2s(FramesFailed, 0),
        d2s(NucManyCutN, 0),
        d2s(NucManyLeftN, 0),
        d2s(NucManyEndN, 0),
        d2s(NucEdgeN, 0),
        d2s(MasksSaved, 0),
        d2s(RowsWritten, 0),
        wmPass,
        wmPerFrame,
        wmPerSel,
        wmTime);
    /* UNDER CELLPOSE the finder's rows say nothing of this run and are left
     * out. Cellpose's own rows follow Nuclear channel
     * (Nuc3CpSettingsPairs), and the rows that name the finder name Cellpose
     */
    if (NucManyMethod != "Thresholding") {
        wmDrop = newArray("Local intensity", "Smoothing", "Nucleus split", "Pre-threshold blur (fixed)", "Detail size (fixed)",
            "Seed strength (fixed)", "Global intensity (fixed)", "Pixel bridging (fixed)", "Min bridging brightness (fixed)", "Hole fill (fixed)",
            "Holes in each nucleus (fixed)");
        wmModel = CellposeLabel(NucManyMethod);
        wmCp = Nuc3CpSettingsPairs();
        wmKeys2 = newArray(0);
        wmVals2 = newArray(0);
        for (wmi = 0; wmi < wmKeys.length; wmi++) {
            wmK = wmKeys[wmi];
            wmV = wmVals[wmi];
            wmOut = 0;
            for (wmj = 0; wmj < wmDrop.length; wmj++) {
                if (wmK == wmDrop[wmj]) wmOut = 1;
            }
            if (wmOut == 1) continue;
            if (wmK == "Smallest nucleus") wmV = wmSizeText + " - the smallest object kept as a nucleus: its voxels times the selection's own voxel volume. Smaller ones " + wmModel + " found are dropped";
            if (wmK == "Detection") wmV = "Detection runs on each frame - " + wmModel + " in 3D on that frame's z stack at the one nucleus size given to Cellpose";
            if (wmK == "Nuclei clipped to the selection's outline (fixed)") wmV = "Yes - " + wmModel + " runs on the selection's whole box through every plane of each frame, and its nuclei are then clipped to the outline. A nucleus's voxels outside the outline are not measured";
            if (wmK == "Nuclei") wmV = "every nucleus at or above the smallest nucleus that " + wmModel + " found on the nuclear channel in the selection's box on that frame, kept inside its outline through every plane";
            wmKeys2 = Array.concat(wmKeys2, wmK);
            wmVals2 = Array.concat(wmVals2, wmV);
            if (wmK == "Nuclear channel") {
                for (wmc = 0; wmc < wmCp.length; wmc = wmc + 2) {
                    wmCk = wmCp[wmc];
                    wmCv = wmCp[wmc + 1];
                    wmKeys2 = Array.concat(wmKeys2, wmCk);
                    wmVals2 = Array.concat(wmVals2, wmCv);
                }
            }
        }
        wmKeys = wmKeys2;
        wmVals = wmVals2;
    }
    wmName = MeasureSettingsName();
    WriteSettingsCSV(wmName, wmKeys, wmVals);

    /* The record's own values: what the operator set, in the order the windows
     * ask it, then the selections measured (with only the masks saved, those
     * segmented), each skip that is not 0 and the frames of a selection measured
     * that read NA, "" for none, which WriteMeasurementEntry leaves out. The
     * fourth argument is what a later analysis repeats this run from.
     */
    //A user function's string goes into newArray only through a variable (rulebook: restriction 2)
    wmRecMask = MaskRecord();
    wmRecOut = "";
    wmRecReads = "";
    wmRecChans = "";
    wmRecBg = "";
    wmRecEnd = "";
    wmRecClock = "";
    wmRecIv = "";
    wmRecOver = "";
    wmRecOnly = "";
    wmRecDone = d2s(CellsMeasured, 0);
    if (MasksOnly == 1) {
        wmRecOnly = "Yes";
        wmRecDone = d2s(SeriesMasked, 0);
    } else {
        wmRecOut = OutputRecord(OutputKind);
        for (wmr = 0; wmr < NrKey.length; wmr++) {
            wmrOn = "";
            for (wmrp = 0; wmrp < 3; wmrp++) {
                wmrIs = ReadoutPart(ReadTicks[wmr], wmrp);
                if (wmrIs == 1) {
                    if (wmrOn != "") wmrOn = wmrOn + " / ";
                    wmrOn = wmrOn + wmParts[wmrp];
                }
            }
            if (wmrOn == "") continue;
            wmrItem = NrLabel[wmr];
            if (MeasureMask != "") wmrItem = wmrItem + " (" + wmrOn + ")";
            if (wmRecReads != "") wmRecReads = wmRecReads + "; ";
            wmRecReads = wmRecReads + wmrItem;
        }
        wmRecReads = replace(wmRecReads, fromCharCode(181) + "m", "um");
        wmRecReads = replace(wmRecReads, "um" + fromCharCode(179), "um^3");
        //Each readout by its name alone: its unit is its column's, and a bracket left is its parts
        wmRecReads = replace(wmRecReads, " \\((?!Total|In mask|Outside mask)[^()]*\\)", "");
        if (IntensityOn == 1) {
            wmRecChans = wmChans;
            if (Nuc3HasBackground == 1) wmRecBg = "No";
            if (Nuc3Subtract == 1) wmRecBg = "Yes";
        }
        wmRecEnd = StackEndSetting(Nuc3EdgeBlank);
        wmRecClock = ClockMode;
        if (FrameOrderOnly == 0) {
            if (IntervalSource != "Image metadata") {
                wmRecIvPlaces = ShownPlaces(FrameIntervalS, 4);
                wmRecIv = d2s(FrameIntervalS, wmRecIvPlaces) + " s";
            }
        }
        wmRecOver = OverTimeRecord(OverTimeTick);
    }
    wmRecBig = RecordIfAny(Big4DN);
    wmRecUnread = RecordIfAny(Unread4DN);
    wmRecNone = RecordIfAny(NoNucleusSeries);
    wmRecOther = RecordIfAny(wmOther);
    wmRecNoMask = RecordIfAny(NoMask);
    wmRecRate = RecordIfAny(IntervalSkipped);
    wmRecMerged = RecordIfAny(MergedSkipped);
    wmRecNoBg = RecordIfAny(NoBackground);
    wmRecFrames = RecordIfAny(FramesLeftOut);
    //Under Cellpose what found the nuclei, its size, its smoothing and its time, and none of the finder's settings
    wmRecMethod = "Thresholding";
    wmRecCpSize = "";
    wmRecFlow = "";
    wmRecCpTime = "";
    wmRecLocal = wmLocalText;
    wmRecSmooth = wmSmoothText;
    wmRecSplit = wmSplitText;
    if (NucManyMethod != "Thresholding") {
        wmRecMethod = CellposeLabel(NucManyMethod);
        wmRecCpSize = NucCpSizeWords();
        wmRecFlowA = d2s(NucCpFlowUm[0], ShownPlaces(NucCpFlowUm[0], 0));
        wmRecFlowZ = d2s(NucCpFlowUm[1], ShownPlaces(NucCpFlowUm[1], 0));
        wmRecFlow = wmRecFlowA + " um across - " + wmRecFlowZ + " um in z";
        if (NucCpTimes[8] > 0) wmRecCpTime = NucCpTimePart(5);
        wmRecLocal = "";
        wmRecSmooth = "";
        wmRecSplit = "";
    }
    wmRecKeys = newArray(
        "Measured in mask",
        "Nuclear channel",
        "Nuclei found by",
        "Nucleus size given to Cellpose",
        "Flow smoothing",
        "Time to segment",
        "Local intensity",
        "Smoothing",
        "Nucleus split",
        "Smallest nucleus",
        "Nuclei at the selection's edge",
        "Output",
        "Readouts",
        "Measure these channels",
        "Subtract background",
        "Objects on the stack's first or last plane",
        "Report times and rates in",
        "Time between frames",
        "Over time",
        "Save masks only",
        "Selections measured",
        "Selections skipped - too large for memory",
        "Selections skipped - file not readable",
        "Selections skipped - no nucleus on any frame",
        "Selections skipped - not a series this program reads",
        "Selections skipped - no mask",
        "Selections skipped - different frame interval",
        "Selections skipped - merged from separate files",
        "Selections skipped - no background",
        "Frames not measured - could not be segmented");
    wmRecVals = newArray(
        wmRecMask,
        "Channel " + d2s(NUC_CHANNEL, 0),
        wmRecMethod,
        wmRecCpSize,
        wmRecFlow,
        wmRecCpTime,
        wmRecLocal,
        wmRecSmooth,
        wmRecSplit,
        wmSizeText,
        wmEdgeAnswer,
        wmRecOut,
        wmRecReads,
        wmRecChans,
        wmRecBg,
        wmRecEnd,
        wmRecClock,
        wmRecIv,
        wmRecOver,
        wmRecOnly,
        wmRecDone,
        wmRecBig,
        wmRecUnread,
        wmRecNone,
        wmRecOther,
        wmRecNoMask,
        wmRecRate,
        wmRecMerged,
        wmRecNoBg,
        wmRecFrames);
    wmRepeat = Nuc4ManyRepeatSettings();
    WriteMeasurementEntry("Many nuclei 3D T", wmRecKeys, wmRecVals, wmRepeat);
}


// =====================================================================
//                          Repeat analysis
// =====================================================================
/* The 3D routine's repeat with Many nuclei T's summaries over time, under
 * ManyNuclei3DT.: Nuc4ManyRepeatSettings writes the answers raw for the
 * record's entry, Nuc4ManyRepeatApply reads them back into the globals the
 * windows set (a repeat shows none of them), and Apply settings only opens the
 * windows on them instead (Nuc4ManyAppliedDefaults). Never matched by the 3D
 * routine's ManyNuclei3D. or Many nuclei T's ManyNucleiT.
 */

/* Every key under ManyNuclei3DT., each value as the run applied it: the nuclear
 * channel by its original number; every readout as its first column and its
 * three boxes, "Nuclei_Count_3D:1,1,0", joined by ";"; the channels measured by
 * their original numbers joined by ";" ("" for none); the background box, the
 * stack-end row (StackEndBlank, 1 for Leave their size and shape blank) and
 * Save masks only as 1 or 0; the mask it measured in, "<folder>|<mask>" or ""
 * (the block's MaskRepeatValue); what it wrote (population, or traces), the
 * summaries ticked (eight 1s and 0s), the clock in the sheet's words and the
 * interval unrounded; the preview window's settings, unrounded; the method,
 * and under Cellpose the run's size decision and Flow smoothing.
 * Nuc4ManyRepeatApply reads every key back, so a key added here is added there.
 */
function Nuc4ManyRepeatSettings() {
    nrsOut = "ManyNuclei3DT.NuclearChannel=" + d2s(NUC_CHANNEL, 0) + "\n";
    nrsReads = "";
    for (nrs = 0; nrs < NrId.length; nrs++) {
        if (nrsReads != "") nrsReads = nrsReads + ";";
        nrsReads = nrsReads + NrId[nrs] + ":" + ReadTicks[nrs];
    }
    nrsOut = nrsOut + "ManyNuclei3DT.Readouts=" + nrsReads + "\n";
    nrsChans = NuclearMorphologyRepeatRawChannels(MeasureThis);
    if (IntensityOn != 1) nrsChans = "";
    nrsOut = nrsOut + "ManyNuclei3DT.Channels=" + nrsChans + "\n";
    nrsOut = nrsOut + "ManyNuclei3DT.SubtractBackground=" + d2s(Nuc3Subtract, 0) + "\n";
    nrsOut = nrsOut + "ManyNuclei3DT.MasksOnly=" + d2s(MasksOnly, 0) + "\n";
    nrsMask = MaskRepeatValue();
    nrsOut = nrsOut + "ManyNuclei3DT.Mask=" + nrsMask + "\n";
    //1 when a nucleus on the stack's first or last plane was left out of the mean and median volume
    nrsOut = nrsOut + "ManyNuclei3DT.StackEndBlank=" + d2s(Nuc3EdgeBlank, 0) + "\n";
    //What it wrote and how it summed up time
    nrsOut = nrsOut + "ManyNuclei3DT.Output=" + OutputKind + "\n";
    nrsOut = nrsOut + "ManyNuclei3DT.OverTime=" + OverTimeTick + "\n";
    nrsOut = nrsOut + "ManyNuclei3DT.ClockMode=" + ClockMode + "\n";
    nrsNum = NuclearMorphologyRepeatRawNumber(FrameIntervalS);
    nrsOut = nrsOut + "ManyNuclei3DT.FrameIntervalS=" + nrsNum + "\n";
    nrsOut = nrsOut + "ManyNuclei3DT.LocalIntensity=" + NuclearMorphologyRepeatRawNumber(NucManyLocal) + "\n";
    nrsOut = nrsOut + "ManyNuclei3DT.ManySmoothingPx=" + NuclearMorphologyRepeatRawNumber(NucManySmooth) + "\n";
    nrsOut = nrsOut + "ManyNuclei3DT.SplitUm=" + NuclearMorphologyRepeatRawNumber(NucManySplitUm) + "\n";
    nrsOut = nrsOut + "ManyNuclei3DT.SmallestNucleusUm3=" + NuclearMorphologyRepeatRawNumber(NucManySizeUm3) + "\n";
    nrsOut = nrsOut + "ManyNuclei3DT.ExcludeAtSelectionEdge=" + d2s(NucManyEdge, 0) + "\n";
    //The method, and under Cellpose the run's one size decision, which a repeat keeps (NucCpDecide), and Flow smoothing
    nrsOut = nrsOut + "ManyNuclei3DT.ManyMethod=" + NucManyMethod + "\n";
    if (NucManyMethod != "Thresholding") {
        nrsOut = nrsOut + "ManyNuclei3DT.ManyCellposeDiameter=" + d2s(NucCpSize[0], 4) + "\n";
        nrsOut = nrsOut + "ManyNuclei3DT.ManyCellposeMeasured=" + d2s(NucCpSize[1], 4) + "\n";
        nrsOut = nrsOut + "ManyNuclei3DT.ManyCellposeImagesSized=" + d2s(NucCpSize[2], 0) + "\n";
        nrsOut = nrsOut + "ManyNuclei3DT.ManyCellposeSizePixelUm=" + d2s(NucCpSize[4], 9) + "\n";
        nrsOut = nrsOut + "ManyNuclei3DT.ManyFlowSmoothingUm=" + NuclearMorphologyRepeatRawNumber(NucCpFlowUm[0]) + "\n";
        nrsOut = nrsOut + "ManyNuclei3DT.ManyFlowSmoothingZUm=" + NuclearMorphologyRepeatRawNumber(NucCpFlowUm[1]) + "\n";
    }
    return nrsOut;
}

/* ManyNuclei3DT.Readouts read back against this run's readouts (NrId): one
 * "1,0,1" per readout, "0,0,0" for one not listed. A column this program does
 * not offer stops the run, naming it; lenient (nrrLenient 1, for a window that
 * opens on them), it is left out instead. The mask parts are kept: the caller
 * drops them with no mask.
 */
function Nuc4ManyReadReadouts(nrrText, nrrLenient) {
    nrrOut = newArray(NrId.length);
    for (nrr = 0; nrr < nrrOut.length; nrr++) nrrOut[nrr] = "0,0,0";
    nrrParts = split(nrrText, ";");
    for (nrp = 0; nrp < nrrParts.length; nrp++) {
        nrrPair = split(nrrParts[nrp], ":");
        nrrAt = -1;
        if (nrrPair.length == 2) {
            for (nrc = 0; nrc < NrId.length; nrc++) {
                nrrName = NrId[nrc];
                //Exact, not ==, which ignores case
                if (lengthOf(nrrName) == lengthOf(nrrPair[0])) {
                    if (startsWith(nrrPair[0], nrrName)) nrrAt = nrc;
                }
            }
        }
        if (nrrAt < 0) {
            if (nrrLenient == 1) continue;
            close("*");
            exit("Repeat analysis stopped in Many nuclei 3D T.\n \n"
                + "The analysis being repeated measured \"" + nrrParts[nrp] + "\",\n"
                + "which this program does not offer.");
        }
        nrrA = ReadoutPart(nrrPair[1], 0);
        nrrB = ReadoutPart(nrrPair[1], 1);
        nrrC = ReadoutPart(nrrPair[1], 2);
        nrrOut[nrrAt] = d2s(nrrA, 0) + "," + d2s(nrrB, 0) + "," + d2s(nrrC, 0);
    }
    return nrrOut;
}

/* 1 once the analysis being repeated has answered every window: NUC_CHANNEL,
 * the mask (MaskRepeatApply), ReadTicks, MeasureThis, Nuc3Subtract,
 * Nuc3EdgeBlank and MasksOnly, the preview window's settings, the output,
 * the summaries, the clock and the interval, as the windows would set them;
 * Nuc4Settle settles the clock after. 0 when no repeat runs or that analysis did
 * not run Many nuclei 3D T, and the windows ask as ever. A repeat has no one to
 * ask, so anything the windows would not offer stops the run, naming it: a
 * nuclear channel or a channel measured that these series do not carry, a mask
 * no longer saved, a readout, an output or a clock the sheet does not offer, a
 * value that does not read, intensity readouts with no channel, a summary answer
 * that is not eight 1s and 0s with one ticked (the block's OverTimeRead), a time
 * between frames at 0 or below. Save masks only measures nothing, so a repeat of
 * it asks for no readout or summary and looks for no mask. The background box is
 * applied only where it would show: when the first selection's background does
 * not read it is 0.
 */
function Nuc4ManyRepeatApply() {
    nraLines = RepeatSettingsLines("Measurement settings.txt");
    nraChan = GetStoredParameter(nraLines, "ManyNuclei3DT.NuclearChannel");
    if (nraChan == "") return 0;
    nraFlags = NuclearMorphologyRepeatReadChannels(nraChan, "Many nuclei 3D T", 0);
    nraCount = 0;
    for (nra = 0; nra < nraFlags.length; nra++) {
        if (nraFlags[nra] == 1) {
            NUC_CHANNEL = nra + 1;
            nraCount++;
        }
    }
    if (nraCount != 1) {
        close("*");
        exit("Repeat analysis stopped in Many nuclei 3D T.\n \n"
            + "The analysis being repeated lists its nuclear channel as \"" + nraChan + "\".\n"
            + "The nuclei are found in one channel.");
    }
    /* The mask first: the readouts' mask boxes count only with one. Save
     * masks only measures in no mask, so a repeat of it looks for none
     */
    MasksOnly = NucRepeatReadFlag(nraLines, "ManyNuclei3DT.MasksOnly");
    nraMask = GetStoredParameter(nraLines, "ManyNuclei3DT.Mask");
    if (MasksOnly == 1) nraMask = "";
    MaskRepeatApply(nraMask);
    //The readouts this run offers, now its mask is known
    BuildNuc3ManyReadouts();
    nraReads = GetStoredParameter(nraLines, "ManyNuclei3DT.Readouts");
    ReadTicks = Nuc4ManyReadReadouts(nraReads, 0);
    if (MeasureMask == "") {
        for (nrm = 0; nrm < ReadTicks.length; nrm++) {
            nrmA = ReadoutPart(ReadTicks[nrm], 0);
            ReadTicks[nrm] = d2s(nrmA, 0) + ",0,0";
        }
    }
    nraFlag = NucRepeatReadFlag(nraLines, "ManyNuclei3DT.SubtractBackground");
    Nuc3Subtract = 0;
    if (Nuc3HasBackground == 1) Nuc3Subtract = nraFlag;
    //The channels measured: none for an analysis that measured no intensity
    MeasureThis = newArray(ChannelsDetected);
    nraChans = GetStoredParameter(nraLines, "ManyNuclei3DT.Channels");
    if (nraChans != "") MeasureThis = NuclearMorphologyRepeatReadChannels(nraChans, "Many nuclei 3D T", 0);
    nraIntensity = 0;
    for (nrm = 0; nrm < NrKey.length; nrm++) {
        if (NrChan[nrm] != 1) continue;
        nrmOn = ReadoutPart(ReadTicks[nrm], 0) + ReadoutPart(ReadTicks[nrm], 1) + ReadoutPart(ReadTicks[nrm], 2);
        if (nrmOn > 0) nraIntensity = 1;
    }
    nraChosen = 0;
    for (nrm = 0; nrm < MeasureThis.length; nrm++) {
        if (MeasureThis[nrm] == 1) nraChosen++;
    }
    if (MasksOnly == 0) {
        nraTicked = ReadoutCount(ReadTicks);
        if (nraTicked == 0) {
            close("*");
            exit("Repeat analysis stopped in Many nuclei 3D T.\n \n"
                + "The analysis being repeated ticked no readout this program measures.");
        }
        if (nraIntensity == 1) {
            if (nraChosen == 0) {
                close("*");
                exit("Repeat analysis stopped in Many nuclei 3D T.\n \n"
                    + "The analysis being repeated ticked intensity readouts and lists\n"
                    + "no channel to measure them on.");
            }
        }
    }
    if (nraIntensity == 0) Nuc3Subtract = 0;
    Nuc3EdgeBlank = NucRepeatReadFlag(nraLines, "ManyNuclei3DT.StackEndBlank");
    if (MasksOnly == 1) Nuc3EdgeBlank = 0;
    NucManyLocal = NuclearMorphologyRepeatReadNumber(nraLines, "ManyNuclei3DT.LocalIntensity");
    NucManySmooth = NuclearMorphologyRepeatReadNumber(nraLines, "ManyNuclei3DT.ManySmoothingPx");
    NucManySplitUm = NuclearMorphologyRepeatReadNumber(nraLines, "ManyNuclei3DT.SplitUm");
    NucManySizeUm3 = NuclearMorphologyRepeatReadNumber(nraLines, "ManyNuclei3DT.SmallestNucleusUm3");
    if (NucManySmooth < 0) NucManySmooth = 0;
    if (NucManySplitUm < 0) NucManySplitUm = 0;
    if (NucManySizeUm3 < 0) NucManySizeUm3 = 0;
    NucManyEdge = NucRepeatReadFlag(nraLines, "ManyNuclei3DT.ExcludeAtSelectionEdge");
    //Under Cellpose (NucMethodChoice read the method) the run's size decision, kept as the analysis made it, and Flow smoothing
    if (NucManyMethod != "Thresholding") {
        NucCpRepeatSize(nraLines, "ManyNuclei3DT.");
        NucCpFlowUm[0] = NuclearMorphologyRepeatReadNumber(nraLines, "ManyNuclei3DT.ManyFlowSmoothingUm");
        NucCpFlowUm[1] = NuclearMorphologyRepeatReadNumber(nraLines, "ManyNuclei3DT.ManyFlowSmoothingZUm");
        if (NucCpFlowUm[0] < 0) NucCpFlowUm[0] = 0;
        if (NucCpFlowUm[1] < 0) NucCpFlowUm[1] = 0;
    }
    //What it wrote: the time traces too only when it asked for them
    OutputKind = "population";
    nraOutput = GetStoredParameter(nraLines, "ManyNuclei3DT.Output");
    if (nraOutput == "traces") OutputKind = "traces";
    else {
        if (nraOutput != "population") {
            close("*");
            exit("Repeat analysis stopped in Many nuclei 3D T.\n \n"
                + "The analysis being repeated records ManyNuclei3DT.Output as \"" + nraOutput + "\",\n"
                + "which this program does not offer.");
        }
    }
    nraOverText = GetStoredParameter(nraLines, "ManyNuclei3DT.OverTime");
    OverTimeTick = OverTimeRead(nraOverText);
    if (OverTimeTick == "") {
        if (MasksOnly == 0) {
            close("*");
            exit("Repeat analysis stopped in Many nuclei 3D T.\n \n"
                + "The analysis being repeated records ManyNuclei3DT.OverTime as \"" + nraOverText + "\",\n"
                + "which this program cannot read as summaries over time.");
        }
        OverTimeTick = "1,0,0,0,0,0,0,1";
    }
    if (MasksOnly == 1) OutputKind = "population";
    nraClocks = newArray(CLOCK_SECONDS, CLOCK_FRAMES);
    ClockMode = TimecourseRepeatReadChoice(nraLines, "ManyNuclei3DT.ClockMode", nraClocks);
    FrameIntervalS = TimecourseRepeatReadNumber(nraLines, "ManyNuclei3DT.FrameIntervalS");
    //Never measured at a made-up 1 s: an interval the sheet would refuse stops the repeat
    if (FrameIntervalS <= 0) {
        close("*");
        exit("Repeat analysis stopped in Many nuclei 3D T.\n \n"
            + "The analysis being repeated records ManyNuclei3DT.FrameIntervalS as " + d2s(FrameIntervalS, 4) + ",\n"
            + "and the time between frames must be above 0.");
    }
    return 1;
}

/* The windows' defaults from the settings Repeat analysis applied to this
 * experiment (AppliedSettingsLines), when the analysis they came from ran Many
 * nuclei 3D T: the 3D routine's Nuc3ManyAppliedDefaults under this program's
 * keys, with the output, summaries, clock and interval. The setup sheet
 * proposes its nuclear channel, the preview window opens on its settings,
 * floored at 0, the readouts sheet on its boxes, its channels and its
 * background box (AppliedReads, AppliedChans, AppliedBackground, with AppliedOn
 * 1), its stack-end row (AppliedEdgeBlank), its output, summaries, clock and
 * interval (AppliedOutput, AppliedOverTime, AppliedClock, AppliedIntervalS).
 * The mask boxes are kept only when this run has a mask: the mask itself is
 * asked, as ever. Anything these sheets do not offer, or that does not read, is
 * dropped silently and that field opens at its own default: the operator is
 * looking at the window, so nothing here stops the run. The setup sheet carries
 * AppliedNote's line.
 */
function Nuc4ManyAppliedDefaults() {
    AppliedOn = 0;
    AppliedReads = newArray(0);
    AppliedChans = newArray(ChannelsDetected);
    AppliedBackground = 1;
    AppliedEdgeBlank = 0;
    AppliedOutput = "";
    AppliedOverTime = "";
    AppliedClock = "";
    AppliedIntervalS = -1;
    nadLines = AppliedSettingsLines();
    nadChan = GetStoredParameter(nadLines, "ManyNuclei3DT.NuclearChannel");
    if (nadChan == "") return;
    //One channel, and one these selections carry
    nadParts = split(nadChan, ";");
    if (nadParts.length == 1) {
        nadN = parseInt(nadChan, 10);
        nadHave = 0;
        if (nadN >= 1) {
            if (nadN <= ChannelsDetected) {
                if (ChannelUsed[nadN - 1] == 1) nadHave = 1;
            }
        }
        if (nadHave == 1) AppliedNucChannel = nadN;
    }
    nadReads = GetStoredParameter(nadLines, "ManyNuclei3DT.Readouts");
    if (nadReads != "") AppliedReads = Nuc4ManyReadReadouts(nadReads, 1);
    if (AppliedReads.length == NrId.length) {
        if (MeasureMask == "") {
            for (nad = 0; nad < AppliedReads.length; nad++) {
                nadA = ReadoutPart(AppliedReads[nad], 0);
                AppliedReads[nad] = d2s(nadA, 0) + ",0,0";
            }
        }
        nadCount = ReadoutCount(AppliedReads);
        if (nadCount == 0) AppliedReads = newArray(0);
    }
    if (AppliedReads.length == NrId.length) AppliedOn = 1;
    nadText = GetStoredParameter(nadLines, "ManyNuclei3DT.Channels");
    nadTextChans = nadText;
    if (nadText != "") {
        AppliedChans = NuclearMorphologyRepeatReadChannels(nadText, "Many nuclei 3D T", 1);
        AppliedOn = 1;
    }
    nadText = GetStoredParameter(nadLines, "ManyNuclei3DT.SubtractBackground");
    //With no channel measured the 0 is no answer: the background box was not shown
    if (nadTextChans == "") nadText = "";
    if (nadText == "0") AppliedBackground = 0;
    if (nadText == "0") AppliedOn = 1;
    if (nadText == "1") AppliedOn = 1;
    nadText = GetStoredParameter(nadLines, "ManyNuclei3DT.StackEndBlank");
    if (nadText == "1") AppliedEdgeBlank = 1;
    nadOut = GetStoredParameter(nadLines, "ManyNuclei3DT.Output");
    if (nadOut == "traces") AppliedOutput = "traces";
    nadOverText = GetStoredParameter(nadLines, "ManyNuclei3DT.OverTime");
    AppliedOverTime = OverTimeRead(nadOverText);
    nadClocks = newArray(CLOCK_SECONDS, CLOCK_FRAMES);
    nadClockText = GetStoredParameter(nadLines, "ManyNuclei3DT.ClockMode");
    AppliedClock = TimecourseAppliedChoice(nadClockText, nadClocks, "");
    nadV = TimecourseAppliedNumber(nadLines, "ManyNuclei3DT.FrameIntervalS");
    if (nadV > 0) AppliedIntervalS = nadV;
    //The preview window's settings, each where it reads
    nadV = parseFloat(GetStoredParameter(nadLines, "ManyNuclei3DT.LocalIntensity"));
    if (!isNaN(nadV)) NucManyLocal = nadV;
    nadV = parseFloat(GetStoredParameter(nadLines, "ManyNuclei3DT.ManySmoothingPx"));
    if (nadV >= 0) NucManySmooth = nadV;
    nadV = parseFloat(GetStoredParameter(nadLines, "ManyNuclei3DT.SplitUm"));
    if (nadV >= 0) NucManySplitUm = nadV;
    nadV = parseFloat(GetStoredParameter(nadLines, "ManyNuclei3DT.SmallestNucleusUm3"));
    if (nadV >= 0) NucManySizeUm3 = nadV;
    nadText = GetStoredParameter(nadLines, "ManyNuclei3DT.ExcludeAtSelectionEdge");
    if (nadText == "1") NucManyEdge = 1;
    nadV = parseFloat(GetStoredParameter(nadLines, "ManyNuclei3DT.ManyFlowSmoothingUm"));
    if (nadV >= 0) NucCpFlowUm[0] = nadV;
    nadV = parseFloat(GetStoredParameter(nadLines, "ManyNuclei3DT.ManyFlowSmoothingZUm"));
    if (nadV >= 0) NucCpFlowUm[1] = nadV;
    AppliedNoteLine = AppliedNote(nadLines);
}

/* A number as a repeat settings value, unrounded: a whole number as one, any
 * other to nine places, which gives back the same number a dialog read. Each
 * routine has its own copy.
 */
function NuclearMorphologyRepeatRawNumber(rrnX) {
    rrnOut = d2s(rrnX, 9);
    if (rrnX == round(rrnX)) rrnOut = d2s(rrnX, 0);
    return rrnOut;
}

/* The channels flagged 1 in a per-channel array (index = original channel - 1)
 * as their numbers joined by ";", the form every routine's repeat settings
 * write a channel list in. Each routine has its own copy.
 */
function NuclearMorphologyRepeatRawChannels(rrcFlags) {
    rrcOut = "";
    for (rrc = 0; rrc < rrcFlags.length; rrc++) {
        if (rrcFlags[rrc] != 1) continue;
        if (rrcOut != "") rrcOut = rrcOut + ";";
        rrcOut = rrcOut + d2s(rrc + 1, 0);
    }
    return rrcOut;
}

/* A 1-or-0 key of the analysis being repeated, 0 when it is not there (an
 * analysis made before the key, which had no such box). Anything else is a
 * file this program did not write: it stops the run, naming the key.
 */
function NucRepeatReadFlag(nrfLines, nrfKey) {
    nrfText = GetStoredParameter(nrfLines, nrfKey);
    if (nrfText == "") return 0;
    if (nrfText == "1") return 1;
    if (nrfText == "0") return 0;
    close("*");
    exit("Repeat analysis stopped.\n \n"
        + "The analysis being repeated records " + nrfKey + " as \"" + nrfText + "\",\n"
        + "which this program cannot read.");
}

/* NuclearMorphologyRepeatRawChannels read back against these selections: an array indexed by
 * original channel - 1, 1 for each channel listed. A channel these selections
 * do not carry (ChannelUsed) stops the run, named, rather than being measured
 * from whichever slice took its place. Lenient (rdcLenient 1, for a window
 * that opens on the list, NuclearMorphologyAppliedDefaults), such a channel,
 * and one that does not read, is left out instead and nothing stops. Each
 * routine has its own copy.
 */
function NuclearMorphologyRepeatReadChannels(rdcText, rdcRoutine, rdcLenient) {
    rdcOut = newArray(ChannelsDetected);
    rdcParts = split(rdcText, ";");
    for (rdc = 0; rdc < rdcParts.length; rdc++) {
        rdcN = parseInt(rdcParts[rdc], 10);
        rdcOk = 1;
        if (isNaN(rdcN)) rdcOk = 0;
        if (rdcOk == 1) {
            if (rdcN < 1) rdcOk = 0;
        }
        if (rdcOk == 0) {
            if (rdcLenient == 1) continue;
            close("*");
            exit("Repeat analysis stopped in " + rdcRoutine + ".\n \n"
                + "The analysis being repeated lists its channels as \"" + rdcText + "\",\n"
                + "which this program cannot read.");
        }
        rdcHave = 0;
        if (rdcN <= ChannelsDetected) {
            if (ChannelUsed[rdcN - 1] == 1) rdcHave = 1;
        }
        if (rdcHave == 0) {
            if (rdcLenient == 1) continue;
            close("*");
            exit("Repeat analysis stopped in " + rdcRoutine + ".\n \n"
                + "The analysis being repeated measured Channel " + d2s(rdcN, 0) + ", and these\n"
                + "selections do not have Channel " + d2s(rdcN, 0) + ".\n \n"
                + "Run " + rdcRoutine + " on its own to choose its channels for this experiment.");
        }
        rdcOut[rdcN - 1] = 1;
    }
    return rdcOut;
}

/* A number of the analysis being repeated. One that does not read as a
 * number, a missing key included, stops the run, naming the key. Each
 * routine has its own copy.
 */
function NuclearMorphologyRepeatReadNumber(rdnLines, rdnKey) {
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
 * positions, its mask over frames, its sheet rows and its repeat readers,
 * each a copy of Timecourse Measurement.ijm's (through Intensity 3D T),
 * comment head included, held identical by verify.sh's shared_names. "This
 * routine" in their comments is Timecourse.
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
//          The z stack's background and its hot-pixel guard
//    (hand-copied byte-identical from Puncta count 3D; verify.sh)
// =====================================================================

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

function IsMicronUnit(u) {
    if (u == "micron")  return true;
    if (u == "microns") return true;
    if (u == "um")      return true;
    if (u == fromCharCode(181) + "m") return true;
    return false;
}

/* Camera hot pixels, repaired in the 16-bit raw stack rawTitle, in place.
 * A fixed-pattern defect is as bright in the empty planes above the cell as
 * anywhere, and nothing optical is: a punctum fades within a micron or two of
 * its plane. So a hot pixel is where the stack's Min projection over z is
 * above the background + 25 background widths AND at least half its Max
 * projection: flat in z. The second test is needed: a very bright, tall
 * structure keeps even the empty planes above the cut by its blur, but peaks.
 * A hot pixel is also a
 * point: its Min projection stands 25 background widths above that image's
 * own 5 x 5 median, and only clusters of at most 9 such pixels count (a hot
 * pixel and its "+" are 1 to 5). A broad, dim, nearly flat patch of real
 * signal passes the first two tests on a channel whose background is narrow,
 * but not these (the cluster limit alone still let them through as
 * fragments). Grown by one pixel (a hot pixel's light spreads to a "+"),
 * those positions are repaired on every plane with that plane's 5 x 5 median,
 * before anything is filtered. Masking them out instead is not enough: their
 * light raises the local mean around them and hides real puncta nearby.
 * Left alone, a hot pixel makes several objects up the column,
 * which the size gate keeps and the z ridge cannot cut. Returns
 * the positions repaired; nothing is done with no background (NaN).
 */
function Repair3DHotPixels(rawTitle, bg, bgW) {
	if (isNaN(bg)) return 0;
	if (isNaN(bgW)) return 0;
	selectImage(rawTitle);
	run("Select None");
	getDimensions(hpW, hpH, hpC, hpZ, hpT);
	run("Z Project...", "projection=[Min Intensity]");
	rename("HotMin");
	selectImage(rawTitle);
	run("Z Project...", "projection=[Max Intensity]");
	rename("HotMax");
	run("32-bit");
	run("Multiply...", "value=0.5");
	selectImage("HotMin");
	run("Duplicate...", "title=HotFlat");
	run("32-bit");
	imageCalculator("Subtract", "HotFlat", "HotMax");
	close("HotMax");
	selectImage("HotFlat");
	setThreshold(0, 1e30);
	run("Convert to Mask");
	run("Grays");
	//A point: the Min projection above its own 5 x 5 median by 25 background widths
	selectImage("HotMin");
	run("Duplicate...", "title=HotPeak");
	run("32-bit");
	selectImage("HotMin");
	run("Duplicate...", "title=HotLocal");
	run("Median...", "radius=2");
	run("32-bit");
	imageCalculator("Subtract", "HotPeak", "HotLocal");
	close("HotLocal");
	selectImage("HotPeak");
	setThreshold(25 * bgW, 1e30);
	run("Convert to Mask");
	run("Grays");
	selectImage("HotMin");
	setThreshold(bg + 25 * bgW, 65535);
	run("Convert to Mask");
	run("Grays");
	imageCalculator("AND", "HotMin", "HotFlat");
	imageCalculator("AND", "HotMin", "HotPeak");
	close("HotFlat");
	close("HotPeak");
	//Only small clusters: a hot pixel's "+" is 5 px; a real flat patch is far more
	selectImage("HotMin");
	getHistogram(hpv, hpc, 256);
	if (hpc[255] > 0) {
		run("Analyze Particles...", "size=1-9 pixel show=Masks");
		if (isOpen("Mask of HotMin")) {
			selectImage("Mask of HotMin");
			run("Grays");
			rename("HotSpots");
		} else {
			newImage("HotSpots", "8-bit black", hpW, hpH, 1);
		}
		close("HotMin");
	} else {
		rename("HotSpots");
	}
	selectImage("HotSpots");
	getHistogram(hpv, hpc, 256);
	hpN = hpc[255];
	if (hpN > 0) {
		run("Maximum...", "radius=1");
		//0 or 1 at each position, to blend by
		run("Duplicate...", "title=HotF");
		run("32-bit");
		run("Divide...", "value=255");
		selectImage(rawTitle);
		run("Duplicate...", "title=HotMed duplicate");
		run("Median...", "radius=2 stack");
		run("32-bit");
		selectImage(rawTitle);
		run("Duplicate...", "title=HotRaw32 duplicate");
		run("32-bit");
		//raw + (median - raw) x HotF: the median where hot, the data elsewhere
		imageCalculator("Subtract stack", "HotMed", "HotRaw32");
		imageCalculator("Multiply stack", "HotMed", "HotF");
		imageCalculator("Add stack", "HotRaw32", "HotMed");
		close("HotMed");
		close("HotF");
		close(rawTitle);
		selectImage("HotRaw32");
		setMinAndMax(0, 65535);
		run("16-bit");
		rename(rawTitle);
	}
	close("HotSpots");
	close("HotMin");
	return hpN;
}

/* One command to the compiled object statistics (Shared scripts/Object
 * statistics.groovy: stats and labels3d, as its header gives them), from
 * FluoroMAP's compiled helpers (CompiledLoad). An answer that does not start
 * OK| stops the macro: an object left unmeasured would leave its rows out of
 * the file. Hand-copied into Intensity 3D and Puncta count 3D (verify.sh).
 */
function ObjectStatsCall(osArgs) {
	CompiledLoad("Object statistics.groovy", "FluoroMapObjectStats", "objectstats", "per-object statistics");
	//Assigned: a bare call() prints what it returns to the Log
	osOld = call("java.lang.System.setProperty", "fluoromap.objectstats.args", osArgs);
	osOut = call("ij.IJ.getProperty", "fluoromap.objectstats.obj");
	if (!startsWith(osOut, "OK|")) exit("The per-object statistics failed:\n" + osArgs + "\n" + osOut);
	return osOut;
}


/////////////////////////// initialize variables ////////////////////////////
//Block-required globals, declared at file scope even where unused: a function
//that writes an undeclared outer scalar silently makes a local [TESTED]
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
var PixelSizeUm = 0
var Checkpoint
var CheckpointChoices
var ImageNav
var MeasureCheckpoint
var PaneRightX = 0
var MainWindowW = 0
var MainWindowH = 0
//Written by BuildHistogram in the block
var HistBins
var HistCounts
//Read by WriteResultsCSV, written by AddCompletionNote. "": a bare var reads as 0
var CompletionNotes = ""
//The 2D field background the block reads: SurveyChannels sets RunHasBackground
//off the 2D stamp a 4D selection also carries, which this routine does not take
var RunHasBackground = 0
var SubtractFieldBackground = 0
var CellBackgroundText
var CellBackgroundWidthText
var CellBackgroundFrames = 1
var BackgroundFlaggedFields = ""

/* THE 4D READER (F2, Build4DFileList and the rest): each kept selection's
 * condition and series, its dimensions off its header (Dim4D*: width, height,
 * channels, planes, frames, bytes a voxel, frame interval and its unit) and
 * the memory it needs (Need4D); every file found (Found4DN); the ones too
 * large, and the ones unreadable, with the first twelve names; the largest
 * need kept and what ImageJ can use, in bytes. MEMORY_4D_SHARE is the share
 * of ImageJ's free memory a selection may need.
 *
 * Frame4DCopies and Frame4DMasks are this program's work on one frame for
 * Need4DBytes. One copy of a frame's every channel: the frame FrameAs3D cuts
 * out. Forty-eight 8-bit stacks of a frame's planes: while chain3d runs, the
 * column (one byte a voxel), the nuclear channel at 32 bits (4) and the 16-bit
 * labels (2) beside the finder's own arrays, at most about 31 bytes a voxel in
 * its split (Nucleus finder 3D.groovy's landscape, distances, orders and
 * labels), so 38, and a quarter more for what Java has not yet collected. The
 * parts' label stacks are made after the finder has answered and take under
 * 20. Cellpose works outside ImageJ's memory and is guarded on its own
 * (Nuc3CpMemory). The whole-series images, the run's mask held whole (Series
 * Mask) and Nucleus Frames, the Many_Nuclei_Mask being built at 16 bits, are
 * Need4DBytes' three bytes a voxel for a mask, and so is the save: the run's
 * mask is closed before it, and Nucleus Frames is saved in place
 * (SaveSelectionMaskHere).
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
var Frame4DMasks = 48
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

/* THE CLOCK, Timecourse's mode, decided on the readouts sheet: Seconds, or
 * Frame numbers only (FrameOrderOnly 1). FrameIntervalS the run's seconds per
 * frame, MetaFrameIntervalS what the first series acquired as one file
 * records, IntervalSource where the run's came from, IntervalUnknownUnit a
 * series' time unit SecondsPerTimeUnit did not know. RateScale multiplies a
 * slope per clock unit: 60 for per minute in seconds, 1 for per frame.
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

//Each frame's background, by original channel - 1, from Read3DBackground
var Bg3D
//The same as it is subtracted: a field value of 3 or below, which no cutoff counts from, included
var BgSub3D = newArray(0)
var BgW3D
var Bg3DSource = ""
//The selections read on the column, cut before their z stack's field background
//(Read3DBackground): how many, each name once, and the first twelve
var Bg3DOldN = 0
var Bg3DOldSeen = "|"
var Bg3DOldNames = ""
//1 when the first selection's background reads on every channel and frame, so the box is offered (Nuc4SurveyBackground)
var Nuc3HasBackground = 0
//The operator's answer: 1 takes each frame's background off the means (Nuc3BackgroundRead)
var Nuc3Subtract = 0

// ---- this macro ----
//The channel the nuclei are found in, by its original number
var NUC_CHANNEL = 1
//The working images: a frame's column, the channel the preview shows, and Nuclei 3D's slab, which the shared Nuc3CloseWork closes
var NUC3_COLUMN = "Nucleus column"
var NUC3_SIGNAL = "Nucleus signal 3D"
var NUC3_SLAB = "Selection slab"
//The planes the preview tiles at most, spread evenly past it, and the ones it shows (Nuc3PlanesShown)
var NUC3_MAX_PLANES = 30
var Nuc3ShownN = 0
//Checkpoint while the preview is up
var NUC3_VISUALIZING = "Nucleus visualization"
//The preview's marks: the nuclei's fill, the selection's edge, the size cutoff's circle and its inset
var NucFillColor = "magenta"
var CellOutlineColor = "yellow"
var GUIDE_COLOR = "cyan"
var GUIDE_INSET_PX = 8

/* THE PREVIEW WINDOW'S SETTINGS, Many nuclei 3D's and its defaults: Local
 * intensity on the finder's 2*sqrt scale, Smoothing in plane pixels, Nucleus
 * split's prominence in microns, the smallest nucleus in cubic microns (the
 * ball whose widest section is the 2D finder's 30 um2), and 1 to exclude the
 * nuclei the selection's outline cuts. One set for every frame of every series.
 */
var NucManyLocal = 6.0
var NucManySmooth = 4
var NucManySplitUm = 0.5
var NucManySizeUm3 = 123.6
var NucManyEdge = 0
/* CELLPOSE, as Many nuclei 3D has it: the method (NucMethodChoice:
 * Thresholding, sam or cyto3); the start's answer; the helper's device answer
 * as the worker stopped (NucCpEnd); the run's one size decision (NucCpDecide):
 * the diameter given to Cellpose in px (0, Cellpose-SAM's own scale), the
 * median measured, the frames it was measured on and 1 once decided; the
 * record's times (NucCpTimes): the start in ms, then the size pass's and the
 * measurement pass's wall time in ms, network s, building s and calls; the kept
 * labels' key and file (Nuc3CpLabels); the pass: 1 while it runs, its start and
 * its last selection's start, in ms; what one call segments in the record's
 * words; the pass's two Log lines (NucCpProgress). Then 3D's own: the flows the
 * worker keeps, this macro's key and the helper's (Nuc3CpLabels), Flow
 * smoothing in microns across and in z, and the memory guard's bytes per
 * stretched voxel and per voxel (Nuc3CpMemory).
 */
var NucManyMethod = "Thresholding"
var NucCpStarted = ""
var NucCpDevice = ""
var NucCpSize = newArray(0, 0, 0, 0, 0);
var NucCpTimes = newArray(0, 0, 0, 0, 0, 0, 0, 0, 0);
var NucCpKept = newArray("", "");
//The frame a kept label set and kept flows are of: the frame shown (Nuc4ManyOpenFrame), then the pass's (Nuc4ManyFrames)
var NucCpFrame = 0
var NucCpPass = newArray(0, 0, 0);
var NucCpUnit = newArray("frame", "frames");
var NucCpShown = newArray("", "");
var NucCpFlows = newArray("", "");
var NucCpFlowUm = newArray(0.22, 0.4);
var NUC3_CP_BYTES = newArray(50, 16);
/* A nucleus Cellpose drew whose mean is no more than this many noise widths over
 * the field background is dropped (Nuc3CpDropDim); how many the last stack lost
 * to it, and the pass
 */
var NUC3_CP_DIM = 0.25
var NucCpDim = 0
var NucCpDimN = 0
//Image processing's (CellposeSample): frames sized (Nuc4ManyCpSample), and Cellpose-SAM's rescale past the first to the second
var CELLPOSE_SIZE_IMAGES = 10;
var CELLPOSE_RESCALE_OVER_PX = 90;
var CELLPOSE_RESCALE_TO_PX = 60;
/* chain3d's fixed settings in the broad mode: the blur in px,
 * Global intensity as stored, Pixel bridging in um, Min bridging brightness,
 * Hole fill brightness, the hole cap in um2. Detail size is the column's
 * larger side, and the seed is off.
 */
var NUC3_MANY_FIXED = newArray(1.5, 95, 1.0, 0.75, 0.12, 10000);
/* SMART SETTINGS (Nuc3ManySearch), Many nuclei 3D's, on one frame. Round 1's
 * Local intensity ladder, on the finder's 2*sqrt scale; the first refining
 * round's factor, its square root each later one; the split's prominence ladder
 * in microns, which Split more steps down and Split less up; the Dice at which
 * two pages of one count are one. Nuc3Smart is 1 when the setup sheet chose
 * Smart settings. The rest is the search's state: the round, its kind (0 a
 * threshold round, 1 a split round), the counts Split more and Split less
 * bound later rounds by (0 none), its red line, the selection shown and the
 * name its pages carry (Nuc3SmartImage), the candidates (Local intensity, split,
 * 1 for the current one, count, mask voxels, label stack, kept), the page each
 * shows, the page open, and the round before, kept until the new one has a page
 * to show.
 */
var NUC3_LI_LADDER = "1.5,3,6,12,24,48";
var NUC3_LI_FACTOR = 1.41;
var NUC3_SPLIT_LADDER = "0.125,0.18,0.25,0.35,0.5,0.7,1,1.4,2,2.8";
var NUC3_FOLD_DICE = 0.99;
var Nuc3Smart = 0;
var NucSmartRound = 0;
var NucSmartKind = 0;
var NucSmartFactor = 1.41;
var NucSmartLo = 0;
var NucSmartHi = 0;
var NucSmartWarn = "";
var NucSmartIdx = 0;
var NucSmartName = "";
//What the pages call it: never its name, which starts with its condition's folder
var NucSmartLabel = "";
var NucSmartBg = NaN;
var NucSmartSerial = 0;
var NucSmartScripted = 0;
var NucSmartZoom = "";
var NucSmartBright = "";
var NucSmartLens = "";
var NucSmartPage = 0;
var NucCandLocal = newArray(0);
var NucCandSplit = newArray(0);
var NucCandCur = newArray(0);
var NucCandN = newArray(0);
var NucCandVox = newArray(0);
var NucCandTitle = newArray(0);
var NucCandKept = newArray(0);
var NucPageOf = newArray(0);
var NucOldLocal = newArray(0);
var NucOldSplit = newArray(0);
var NucOldCur = newArray(0);
var NucOldN = newArray(0);
var NucOldVox = newArray(0);
var NucOldTitle = newArray(0);
var NucOldKept = newArray(0);
var NucOldPageOf = newArray(0);
var NucOldPage = 0;
var NucOldKind = 0;
/* One frame's nuclei (Nuc3ManyPipeline): the finder's answer, its lines one
 * per nucleus "<label>,<first plane>,<last plane>,<cut>"; each nucleus's own
 * voxels, sums and planes as Nuc3ManyMeasureParts leaves them, which Many nuclei
 * 3D's results file takes and this program does not; and the run's counts of
 * nuclei the outline cut, measured as their part inside or left out, and of
 * nuclei on the stack's first or last plane, each counted on every frame it was
 * found on.
 */
var NucManyAnswer = ""
var NucManyVox = newArray(1);
var NucManySx = newArray(1);
var NucManySy = newArray(1);
var NucManySz = newArray(1);
var NucManySum = newArray(1);
var NucManyIn = newArray(1);
var NucManyZ0 = newArray(1);
var NucManyZ1 = newArray(1);
var NucManyCut = newArray(1);
var NucManyCutN = 0
//The series' own, added to the run's once it is measured
var SelCut = 0
var NucManyLeftN = 0
var NucManyEndN = 0
//The run's mark (NucleusMarkNow), stamped on every Many_Nuclei_Mask it saves
var NucleusRunMark = ""
/* The nuclei numbered through each image on each frame (NucTImageBase): an
 * image's key (condition, image, frames), where its frames start in
 * NucTImageCounts, and the nuclei numbered so far on each of its frames.
 * NucTManyOver is the first frame whose labels would pass 65,535, 0 for none.
 * SeriesMasked counts the selections whose Many_Nuclei_Mask was made, one with
 * no nucleus included
 */
var NucTImageKeys = newArray(0);
var NucTImageStart = newArray(0);
var NucTImageCounts = newArray(0);
var NucTManyOver = 0
var SeriesMasked = 0

/* The rest of a frame's: NucObjects the nuclei at or above the smallest
 * nucleus, NucFirst and NucLast the first and last planes any of them spans
 * (from 1) of NucPlanes, NucOnEdge 1 when one reaches the stack's first or
 * last. NucFailReason says why a frame could not be segmented.
 */
var NucObjects = 0
var NucFirst = 0
var NucLast = 0
var NucPlanes = 0
var NucOnEdge = 0
/* The readouts sheet's Objects on the stack's first or last plane (the block's
 * StackEndRow): 0 measures a nucleus on the first or last plane as found, the
 * default; 1 leaves it out of that frame's mean and median volume
 * (Nuc3ManyMeasureParts). Counted and named either way
 */
var Nuc3EdgeBlank = 0
var NucFailReason = ""
//This selection's own voxel in microns: the pixel width and height, the z step and the volume
var CellPxUm = 0
var CellPhUm = 0
var CellPdUm = 0
var CellVoxUm3 = 0

/* The readouts, one entry per readout in the sheet's order and the file's
 * (BuildNuc3ManyReadouts, where each is described). ReadTicks is what the
 * readouts sheet answered, one "1,0,1" per readout (Total, In mask, Outside
 * mask), set by Nuc4ManyReadoutsDialog or Nuc4ManyRepeatApply.
 */
var NrId
var NrKey
var NrRegions
var NrSuffix
var NrLabel
var NrHead
var NrText
var NrOn
var NrChan
var ReadTicks
/* The channels the intensity readouts are measured on, indexed by channel
 * number minus one (MeasureThis, the sheet's answer), and as numbers in order
 * (MeasureChans, BuildNuc3ManyColumns: none when no intensity readout is
 * ticked, nor before the readouts sheet is answered). ActiveChannels is how
 * many, IntensityOn 1 when an intensity readout is ticked
 */
var MeasureThis
var MeasureChans = newArray(0);
var ActiveChannels = 0
var IntensityOn = 0
//1 when the readouts sheet's Save masks only was pressed: masks, settings, no results
var MasksOnly = 0
//Many nuclei 3D's columns (BuildNuc3ManyColumns), which this program does not write: the name, the readout, the region's letter, the part
var ColName
var ColRead
var ColRegion
var ColPart
/* One frame's regions (Nuc3ManyMeasureParts): CellRgN[part * 3 + region] the
 * voxels (region 0 the selection, 1 its nuclei, 2 the rest of it), CellRgMean
 * the raw mean on each channel measured, CellShape[part * 6] and + 1 the mean
 * and median of the nuclei's whole volumes, CellObj[part] the nuclei reaching it
 */
var CellRgN
var CellRgMean
var CellShape
var CellObj

/* What the sheets say and answer: the output (OutputKind, "population" or
 * "traces"), the summaries ticked (OverTimeTick, eight 1s and 0s), where the
 * time traces go ("" when none are written, StartTraceFile)
 */
var OutputKind = "population"
var OverTimeTick = ""
var TracePath = ""
/* THE COLUMNS (BuildNuc4ManyColumns): each column's name, traced region (-1 a
 * frame count), part and summary; the traced regions (the readout, its region's
 * letter, its column); the parts some readout is ticked for; the rows a
 * selection writes
 */
var SumCol
var SumTr
var SumPart
var SumSum
var TrRead
var TrRegion
var TrName
var PartWant
var TraceRows = 1
/* The series open now (MeasureOne, Nuc4ManyFrames): every traced region of
 * every part of every row on every frame, TraceFrames a block (Nuc4TraceAt),
 * NaN where none; the In and Outside parts' voxels frame by frame (PartPixels, a
 * block of PartFrameCount frames a part, Timecourse's layout); each frame's
 * time (N4Clock). SeriesFound its frames with a nucleus, SeriesBgSkip 1 when a
 * frame's background did not read while it is taken off; SelMeasured its frames
 * measured and SelEnds the nuclei on the stack's first or last plane on them,
 * added to the run's counts when it is measured
 */
var TraceVals
var TraceFrames = 0
var PartPixels
var PartFrameCount = 0
var N4Clock
var SeriesFound = 0
var SeriesBgSkip = 0
var SelMeasured = 0
var SelEnds = 0
/* The rows, buffered by BuildRow and written into the Results table once,
 * after the pass (FlushRows): one Label and SumCol.length values a row
 */
var RowLabels
var RowValues

/* The frame on screen (Nuc4ManyShowFrame): its selection is VisIndex, its frame
 * and the series' frames. What the readouts sheet says the run will take
 * (Nuc4NeedsText): the selection shown last, how long it took to open and how
 * long its frame's nuclei and regions took, in milliseconds
 */
var VisFrame = 0
var VisFrames = 0
var RefIndex = 0
var RefOpenMs = 0
var RefFrameMs = 0
//The first measured selection's voxel size, the selections at another, and the first of those
var VoxelFirst = ""
var VoxelDiffer = 0
var VoxelDifferName = ""

//Run counters, cross-checked at the end, and the pass's time
var CellsSeen = 0
var CellsMeasured = 0
var CellsSkipped = 0
var SkipNames = ""
var NoMask = 0
var IntervalSkipped = 0
var MergedSkipped = 0
var NoNucleusSeries = 0
var SeriesWithNucleus = 0
var SeriesSearched = 0
var SeriesNoNucleusFrames = 0
var RowsEach = 1
var RowsExpected = 0
var RowsWritten = 0
var PassMs = 0
//Frames, over the run: searched, with a nucleus, measured, with none, failed
var FramesSearched = 0
var FramesFound = 0
var FramesMeasuredAll = 0
var FramesNoNucleus = 0
var FramesFailed = 0
var FailFirst = ""
//Of the series measured, the frames not measured, which read NA (the record's)
var FramesLeftOut = 0
//Selections skipped because their background does not read while it is taken off
var NoBackground = 0
var BackgroundSkipNames = ""
//Masks saved, and made but not saved; regions whose voxels disagree between calls
var MasksSaved = 0
var MasksUnsaved = 0
//Earlier runs' masks deleted where this run saves none (DropOldMask)
var MasksDropped = 0
var RegionMismatch = 0
//The selections with a nucleus on the stack's first or last plane on some frame (Nuc3NoteEdge)
var NucEdgeN = 0
var NucEdgeNames = ""
//The selections segmented with the hot-pixel guard off on some frame (Nuc3NoteNoGuard)
var NoGuardN = 0
var NoGuardNames = ""
var NoGuardSeen = "|"
//The series measured by their FluoroMAP.Field.Drift stamp (the block's DriftStateOf)
var DriftRegistered = 0
var DriftPartly = 0
var DriftUnmeasured = 0
var DriftOff = 0
var DriftNone = 0

//1 when Nuc4ManyRepeatApply answered every window (Repeat analysis)
var RepeatRun = 0
/* What the setup sheet, the preview window and the readouts sheet open on:
 * their own defaults, or the settings Repeat analysis applied to this
 * experiment (Nuc4ManyAppliedDefaults), which sets the preview window's
 * values itself. AppliedNucChannel 0 is the first channel the selections carry;
 * AppliedOn 0 the readouts sheet's own boxes, channels and background, 1
 * AppliedReads (one "1,0,1" per readout, none for its own boxes), AppliedChans
 * (indexed by channel number minus one) and AppliedBackground; AppliedEdgeBlank
 * the stack-end row's answer, 0 its default; AppliedOutput, AppliedOverTime,
 * AppliedClock and AppliedIntervalS the output, summaries, clock and interval,
 * "" or -1 for the sheet's own; AppliedNoteLine "" no line
 */
var AppliedNucChannel = 0
var AppliedOn = 0
var AppliedReads = newArray(0);
var AppliedChans
var AppliedBackground = 1
var AppliedEdgeBlank = 0
var AppliedOutput = ""
var AppliedOverTime = ""
var AppliedClock = ""
var AppliedIntervalS = -1
var AppliedNoteLine = ""
//A harness's answers to the setup sheet, the preview window and the readouts sheet; "" for
//the operator. The preview window's showings are separated by "|"
var Nuc4ManySetupScripted = ""
var Nuc4ManySegmentationScripted = ""
var Nuc4ManyReadoutsScripted = ""
//The Smart settings pages (Nuc3SmartShow): one answer per showing, separated by "||"; the last repeats
var Nuc3ManyPagesScripted = ""
//The method window's answer comes from the Java property fluoromap.scripted.nucmethod (NucMethodChoice)

//The program's name, which its folder and files are named from (the
//measurement block's MeasureFolderName): _Measurement - Many nuclei 3D T,
//_Many nuclei 3D T Results.csv
var MeasureName = "Many nuclei 3D T";
//The mask the run measures in and its folder, "" for none (AskMaskUse)
var MeasureMask = ""
var MeasureMaskFrom = ""
//1 when ZIPs open through the compiled ZIP opener, 0 when through open(), -1 until
//the block's OpenZipPlain reads which once a run (ZipOpenerFound)
var ZipOpenerOn = -1;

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
