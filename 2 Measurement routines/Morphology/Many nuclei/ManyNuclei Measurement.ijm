// =====================================================================
//  FluoroMAP - Many nuclei measurement (the Many nuclei program, MeasureName "Many nuclei")
//  Copyright (C) 2026 University of Rochester
//  Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
// =====================================================================
//  EVERY NUCLEUS IN EACH SELECTION, counted and measured: for selections that
//  hold many cells, such as organoids, tissue sections, colonies or
//  multinucleated cells. Nuclei (Nuclear morphology/NuclearMorphology
//  Measurement.ijm) measures the one nucleus of a selection that is a cell.
//
//  The nuclei are found over the selection's whole box by Image processing's
//  nucleus finder, their outlines standing on the field background, or by
//  Cellpose, then clipped to the selection's outline (NucManyPipeline).
//
//  ONE ROW PER SELECTION PER CHANNEL MEASURED, its nuclei taken together, the
//  count and size columns the same on each. With no intensity readout ticked,
//  one row per selection, Channel1 Measurement1, a placeholder. The channel
//  the nuclei were found in is recorded in the settings CSV, because the Label
//  cannot hold it.
//
//  A ROW PER NUCLEUS in the nucleus results file (_Many nuclei Nucleus
//  Results.csv): its size, shape, position and intensities.
//
//  MASKS. Every run saves the nuclei it measured as Many_Nuclei_Mask, one file
//  per selection, each labelled with its number through the image, and the
//  readouts window has Save masks only. With a mask chosen in "Masks", each
//  readout ticked is measured three ways: over the whole selection, and inside
//  the mask and outside it, that part standing for the selection.
//
//  Flow:
//    1. Config read - the experiment folder, and nothing else
//    2. File list built once, channels read off the first selection
//    3. The method - Thresholding or Cellpose
//    4. Masks - when a mask is saved for these selections
//    5. The setup sheet - the nuclear channel, selection on screen; Smart
//       settings or Segmentation settings
//    6. Pixel size resolved (every size setting below converts through it)
//    7. The preview window - settings, re-previewed until accepted
//    8. The readouts sheet - the readouts and their three boxes, the channels
//       to measure, the field background; Measure or Save masks only
//    9. Measurement pass over every selection, in batch mode
// =====================================================================

ReadMeasurementConfig();

/* Both are load-bearing: a mask filled or cleared under another session's
 * background color or black background would come out inverted
 */
setOption("BlackBackground", true);
setBackgroundColor(0, 0, 0);
run("Options...", "iterations=1 count=1 black");

/* Every row is built with setResult and run("Measure") is never called, so what
 * is ticked here decides nothing about the columns. Decimal= sets the precision
 * the table is saved with, and an option string is complete, so naming
 * redirect=None and omitting limit clears an inherited redirect or Limit to
 * threshold left set by another macro.
 */
run("Clear Results");
run("Set Measurements...", "area redirect=None decimal=3");

/* Before BuildFileList, and before the visualization loop opens anything. A
 * global pixel size left in the session would otherwise be what
 * ResolvePixelSize adopts as this run's authoritative size, and clearing it
 * after an image is open destroys that image's own calibration rather than
 * restoring it. See the function.
 */
ClearGlobalCalibration();

// ---- Files ------------------------------------------------------------
BuildFileList();
if (PathList.length == 0)
    exit("No selections found under " + ResultsPath + "\n \n"
       + "Run Segmentation first, or Draw ROIs if you drew regions by hand.");

/* A SET OF NUCLEI IS NOT MEASURED HERE, by what the selections say they are
 * (RunObject, from their FluoroMAP.Object stamp). This program finds the nuclei
 * inside each selection, on the nuclear channel. Inside an outline that already
 * is a nucleus it would find the nucleus's own texture, and every number would
 * look reasonable.
 */
if (RunObject == "Nucleus")
    exit("These selections are nuclei.\n \n"
       + "Many nuclei finds and counts the nuclei inside each selection, and these\n"
       + "outlines already are nuclei, one each. Measure their shape with Outline\n"
       + "shape, which measures the outline itself, and their intensity with Intensity.");

/* CELLPOSE OR THRESHOLDING, asked first (NucMethodChoice; a repeat takes it from
 * the analysis being repeated), and a Cellpose model installed and started at
 * once (NucCpPrepare), so a stop for no network or no disk comes before any
 * other window
 */
NucManyMethod = NucMethodChoice("Many nuclei", "ManyNuclei.", 0);
if (NucManyMethod != "Thresholding") NucCpPrepare();

/* The readouts the readouts sheet offers, in its order and the file's. The
 * share and the ratio are offered only in a mask, so the catalogue is built
 * again once the mask is known, in both paths below.
 */
BuildNucManyReadouts();

/* The reference selection is a queued one, not a representative field.
 * This program runs after Segmentation, which deletes Temp/ - so the converted
 * and projected TIFFs are gone and the only surviving field is the raw
 * acquisition file, a multi-second Bio-Formats import of an image that no longer
 * resembles what is being measured. The first queued selection opens instantly,
 * carries the same channels, and is what the operator is about to tune on.
 */
/* Hidden until it is ready to be looked at.
 *
 * ShowChannelReference walks every channel stretching each, and un-hidden that
 * is a visible flash per channel on every run - the window opens,
 * then redraws once for each channel before settling. Batch mode makes it arrive
 * already stretched, the same way the visualization loop below builds its
 * preview out of sight.
 *
 * setBatchMode(false) keeps only the active image, so the selectImage below is
 * what nominates the window that survives. Placement comes after, because there
 * is no window to place until batch mode is left.
 *
 * A REPEAT (Repeat analysis) answers every window from the analysis being
 * repeated, NucManyRepeatApply: no reference selection, no visualization
 * loop. The first selection is opened hidden for the pixel size instead, and
 * batch mode stays on, as the loop leaves it.
 *
 * Otherwise the windows and the pixel size prompt open on the settings Repeat
 * analysis applied to this experiment, when there are any
 * (NucManyAppliedDefaults).
 *
 * THE MASKS WINDOW FIRST, asked only when a
 * mask is saved for these selections (the block's AskMaskUse), since the
 * readouts sheet's In mask and Outside mask boxes follow from it. This
 * program's own Many_Nuclei_Mask is never offered to it (FindMasks).
 */
RepeatRun = NucManyRepeatApply();
if (RepeatRun == 0) {
    AskMaskUse();
    BuildNucManyReadouts();
    NucManyAppliedDefaults();
    VisIndex = PickRandomIndex();
    setBatchMode(true);
    OpenImage(VisIndex);
    /* Seeded before anything is shown. NUC_CHANNEL is what every display in this
     * program scrolls to, so it is set to the first channel the selections carry -
     * the sheet's first option - and the picture and the proposed answer agree.
     */
    for (nmc = ChannelsDetected - 1; nmc >= 0; nmc--) {
        if (ChannelUsed[nmc] == 1) NUC_CHANNEL = nmc + 1;
    }
    //An applied nuclear channel is the sheet's proposed answer, so the picture
    //opens on it instead
    if (AppliedNucChannel > 0) NUC_CHANNEL = AppliedNucChannel;
    ShowChannelReference();
    selectImage("Original Image");
    setBatchMode(false);
    PlaceNucPreview("Original Image");

    SetupDialog();
} else {
    setBatchMode(true);
    OpenImage(0);
}

/* Between the setup and preview windows, which is an ordering constraint:
 * every size setting needs PixelSizeUm, and ResolvePixelSize needs an image
 * open, as the reference selection is here and is not once the visualization
 * loop starts closing and reopening selections. NucManyPixelSize calls it, and
 * answers its prompt in a repeat.
 */
NucManyPixelSize();

/* The setup sheet's image is closed here, before the visualization loop opens
 * its own: the loop re-opens the same selection hidden, builds the preview
 * under batch mode and shows one finished window, which would otherwise come
 * up beside this one.
 */
close("*");
//Cellpose's one size decision for the run, off up to ten of its selections, unless a repeat brought it (NucCpSample)
if (NucManyMethod != "Thresholding") {
    if (NucCpSize[3] == 0) NucCpSample();
}

if (RepeatRun == 0) {
    Checkpoint = "No, continue visualizing";
    //Read by the block's HandleImageNav so it does not load a new selection on the pass
    //that leaves the loop. Each macro states its own ending value.
    MeasureCheckpoint = "Yes, measure all images";
    //Smart settings runs at the top of the preview window's first pass, and
    //hands its pick to the sheet
    if (NucManySmart == 1) {
        GdActive = true;
        GdStart = true;
    }
    //Returns with its windows closed and batch mode still ON - see the tail of the
    //function. The measurement pass below enters batch mode again, which is a no-op.
    NucManyVisualizationLoop();
    //Tuning is over, and a search left part way through with it
    GdJournalDelete();
    /* THE READOUTS LAST, before the first selection: the boxes are chosen once
     * the operator has seen the nuclei the settings find, and the column list is
     * fixed here, before any row is built. Its Save masks only ends the run with
     * the masks.
     */
    NucManyReadoutsDialog();
}
//The columns, once, from the boxes ticked: every row writes every one
BuildNucColumns();
/* THE NUCLEUS RESULTS FILE, always but with Save masks only
 * (NucleusFileStart): a row per nucleus per channel, which Measurement
 * processing reads as it reads cells. The run's mark goes on every
 * Many_Nuclei_Mask it saves and in the file's Selection_Set.
 */
NucleusPath = "";
NucleusRows = 0;
NucleusRunMark = NucleusMarkNow();
//Rulebook: a string-returning call goes into a user function only through a variable
nmNucCols = NucManyNucleusColumns();
if (MasksOnly != 1) NucleusPath = NucleusFileStart(nmNucCols);


// =====================================================================
//                          Measurement pass
// =====================================================================
/* A new operation, and the longest one this macro runs. The visualization
 * windows have just closed and everything from here is unattended, so the main
 * window is pinned and raised - it carries the progress bar, and left alone it
 * sits wherever it was last dragged. RaiseMainWindow also measures the toolbar
 * and places the Log beneath it, which is where the percentage is about to
 * appear.
 */
RaiseMainWindow();

setBatchMode(true);

/* Rows are buffered in two parallel arrays, not written straight into the
 * results table, until FlushRows fills the table at the end: a measurement
 * into a table with none since its last clear wipes rows built by setResult
 * [rulebook].
 */
RowLabels = newArray(0);
RowValues = newArray(0);

CellCount    = 0;
RowsWritten  = 0;
SkipNoRegion = 0;
SkipZero     = 0;
NoMask       = 0;
MasksSaved   = 0;
MasksUnsaved = 0;
CalibApplied = 0;
CalibDiffer  = 0;
NucManyCutN  = 0;
NucManyLeftN = 0;
NucManyNoBgN = 0;
NucManyNoBgNames = "";
//GlobalScaleFound is deliberately NOT reset here. It is set by
//ClearGlobalCalibration, which ran before this block, and re-zeroing it would
//erase the one record that the session arrived with a stale global.

/* Nothing is printed per selection, because the progress readout below clears the
 * Log on every advance and would delete it. Every per-selection record instead goes
 * into the completion notes, which is a buffer flushed when the loop ends - the
 * other half of the same rule.
 */
nmStepShown = 0;
//Under Cellpose a selection can take a minute: a line per selection says which and the time left (NucCpProgress), and the pass's calls are timed for the record
nmCpHead = "";
if (NucManyMethod != "Thresholding") {
    NucCpPass[0] = 1;
    nmCpModel = CellposeLabel(NucManyMethod);
    nmCpHead = "Many nuclei measurement with " + nmCpModel;
}
for (f = 0; f < PathList.length; f++) {
    //Reported at the head, from the count of selections already disposed of, so it
    //never claims one is finished before it is.
    if (nmCpHead == "") nmStepShown = ReportProgressStep(f, PathList.length, nmStepShown, "Many nuclei measurement", "measured");
    else NucCpProgress(f, PathList.length, nmCpHead, "Selection");
    OpenImage(f);
    ApplyCellCalibration();
    MeasureOne(f);
    NucManyCloseWork();
    CellCount++;
}
//The last selection, reported once the loop has disposed of it. Without this a
//finished run stops at the second-to-last step.
nmStepShown = ReportProgressStep(PathList.length, PathList.length, nmStepShown, "Many nuclei measurement", "measured");
close("*");
//The worker stopped, freeing the model's memory, and the kept labels' file deleted
if (NucManyMethod != "Thresholding") NucCpEnd();
setBatchMode(false);
if (NucleusPath != "") {
    NucleusFileEnd(NucleusRows);
} else {
    NucleusFileOlderNote();
}

FlushRows();

SkipTotal = SkipNoRegion + SkipZero + NoMask;
Measured  = CellCount - SkipTotal;
//One row per channel measured, or one per selection with no intensity readout;
//none at all when only the masks were saved
RowsEach = 1;
if (ActiveChannels > 0) RowsEach = ActiveChannels;
if (MasksOnly == 1) RowsEach = 0;

/* Skips are an exception report, not a statistic, and here they are also the
 * main diagnostic: a skip is usually not a broken input but a selection no
 * nucleus was found in, which is a statement about the settings the operator
 * just chose.
 */
if (SkipZero > 0) {
    nmZeroNote = "" + RecordCount(SkipZero, "selection", "selections") + " had no nucleus at or above the smallest nucleus.";
    //Cellpose has no threshold to lower, and loses a nucleus that fills its picture
    if (NucManyMethod != "Thresholding") nmZeroNote = nmZeroNote + "\nLower Smallest nucleus.\nCellpose can also miss a nucleus that fills most of the selection's box.";
    else nmZeroNote = nmZeroNote + "\nLower Smallest nucleus or Nucleus threshold.";
    AddCompletionNote(nmZeroNote);
}
/* The nuclei the selection's outline cut, measured as their part inside or left
 * out (Leave out nuclei cut by the selection's edge), and the selections whose outlines stood
 * on the box's median, having no field background.
 */
nmCutAll = NucManyCutN + NucManyLeftN;
if (MasksOnly == 1) nmCutAll = 0;
if (nmCutAll > 0) {
    nmCutNote = "" + RecordCount(nmCutAll, "nucleus", "nuclei") + " reached past the selection's outline.";
    if (NucManyCutN > 0) {
        nmCutNote = nmCutNote + " " + RecordCount(NucManyCutN, "was", "were") + " measured only inside the selection";
        if (NucleusPath != "") nmCutNote = nmCutNote + ". QC_Touches_Selection_Edge marks each one in " + NucleusFileName();
        nmCutNote = nmCutNote + ".";
    }
    if (NucManyLeftN > 0) {
        nmCutNote = nmCutNote + " " + RecordCount(NucManyLeftN, "was", "were") + " left out of the count and every readout";
        if (NucManyEdge == 1) nmCutNote = nmCutNote + ", as chosen in the preview window.";
        else nmCutNote = nmCutNote + ", because the part inside was smaller than the smallest nucleus.";
    }
    AddCompletionNote(nmCutNote);
}
if (NucManyNoBgN > 0) {
    nmNoBgNote = "" + RecordCount(NucManyNoBgN, "selection has", "selections have") + " no field background on Channel " + d2s(NUC_CHANNEL, 0)
        + ", so the outlines of the nuclei were set from the median of the selection's box instead.\n"
        + "In a box crowded with nuclei that median is as bright as a nucleus, which moves every outline:\n" + NucManyNoBgNames;
    AddCompletionNote(nmNoBgNote);
}
if (SkipNoRegion > 0) {
    nmNoneNote = "" + RecordCount(SkipNoRegion, "selection", "selections") + " could not be segmented at all"
        + " (no outline, or more nuclei in the image than a mask can number).";
    AddCompletionNote(nmNoneNote);
}
if (NoMask > 0) {
    nmMaskNote = "" + RecordCount(NoMask, "selection was", "selections were") + " skipped, with no " + MeasureMask + " saved or one of a different size:\n" + MaskSkipNames;
    AddCompletionNote(nmMaskNote);
}
nmFoundSkips = SkipNoRegion + SkipZero;
if (nmFoundSkips > 0) AddCompletionNote("Skipped:\n" + SkipNames);
DroppedMasksNote();
if (MasksUnsaved > 0) {
    nmUnsavedNote = "MISMATCH: the nuclei of " + d2s(MasksUnsaved, 0)
        + " selections were found, but their Many_Nuclei_Mask was not saved (its size does not match the selection)";
    AddCompletionNote(nmUnsavedNote);
}
if (RegionMismatch > 0) {
    nmRegionNote = "MISMATCH: " + d2s(RegionMismatch, 0)
        + " regions measured a different number of pixels on the selection than they hold";
    AddCompletionNote(nmRegionNote);
}
//The field background's notes concern the intensity readouts alone
if (IntensityOn == 1) AddFieldBackgroundNotes();

if (GlobalScaleFound == 1)
    AddCompletionNote("A GLOBAL pixel size was set in ImageJ when this run started.\n"
        + "It was cleared before any image was opened, so this run used every\n"
        + "image's own pixel size. Any measurement made EARLIER in this same\n"
        + "ImageJ session may have used the global size instead of the file's,\n"
        + "and is worth re-running.");
if (CalibApplied > 0)
    AddCompletionNote("" + RecordCount(CalibApplied, "image", "images")
        + " with no pixel size in microns measured at "
        + d2s(PixelSizeUm, 4) + " um/px.");
if (CalibDiffer > 0) {
    nmDiffNote = "" + RecordCount(CalibDiffer, "image has", "images have")
        + " a pixel size other than " + d2s(PixelSizeUm, 4)
        + " um/px.\nFirst: " + CalibDifferName
        + "\nEach was measured with its own. Check that you meant to use two objectives.";
    AddCompletionNote(nmDiffNote);
}

/* Three counts from three different sources, because two only catch a fault
 * that moves them apart. PathList.length is structural - the file walk produced
 * it before any measuring happened - CellCount is the loop, RowsWritten is the
 * row builder, and nResults is the table the CSV is written from. FlushRows sits
 * between the last two, so a fault in it moves nResults alone.
 */
if (CellCount != PathList.length) {
    nmVisitNote = "MISMATCH: " + d2s(CellCount, 0)
        + " of " + d2s(PathList.length, 0) + " files were opened";
    AddCompletionNote(nmVisitNote);
}
nmRowsWant = Measured * RowsEach;
if (RowsWritten != nmRowsWant)
    AddCompletionNote("MISMATCH: a selection was neither skipped nor measured");
if (nResults != RowsWritten) {
    nmRowNote = "MISMATCH: the results table holds " + d2s(nResults, 0)
        + " rows, not the " + d2s(RowsWritten, 0) + " that were built";
    AddCompletionNote(nmRowNote);
}
//Every selection with a nucleus saves one, measured or not
nmMasksWant = CellCount - SkipNoRegion - SkipZero;
nmMasksGot = MasksSaved + MasksUnsaved;
if (nmMasksGot != nmMasksWant)
    AddCompletionNote("MISMATCH: a selection with a nucleus has no Many_Nuclei_Mask, and the reason was not recorded");

WriteNucManySettings();

/* The log closes here. It holds a finished run's progress percentage and
 * nothing else - every per-selection record went into the completion notes instead,
 * which is what makes closing it safe. The Results table closes inside
 * WriteResultsCSV, between the save and its dialog: it cannot close here,
 * because the CSV is written from it.
 *
 * Save masks only ends on the block's MasksOnlyEnd instead, after the
 * settings and the record entry, and writes no results file.
 */
close("Log");
if (MasksOnly == 1) {
    MasksOnlyEnd(MasksSaved);
    exit;
}
//_Many nuclei Results.csv, or _Many nuclei-<Mask> Results.csv, in its own folder. The
//count the end-of-run window says is the selections measured, not the rows,
//which are one per channel measured
nmResults = MeasureResultsName();
WriteResultsCSV(nmResults, Measured);
exit;


// =====================================================================
//  The setup sheet  --  the nuclear channel
// =====================================================================

/* The first sheet: the channel the nuclei are found in, with a selection beside
 * it, and Smart settings or Segmentation settings. The readouts are asked last
 * (NucManyReadoutsDialog), once the operator has seen the nuclei the
 * preview window finds.
 */
function SetupDialog() {
    sdChoices = newArray(0);
    for (sd = 0; sd < ChannelsDetected; sd++) {
        if (ChannelUsed[sd] == 1) sdChoices = Array.concat(sdChoices, "Channel " + (sd+1));
    }
    //close("*") first: the reference selection is already on screen by the time this
    //runs, and exit() does not tidy up after itself.
    if (sdChoices.length == 0) {
        close("*");
        exit("No channels were found in the selections.");
    }

    /* An options sheet (guidelines, Operator windows): the nuclear channel as a
     * row of channel buttons, a choice of one, and the ways on. The sheet is a
     * frame, so the selection beside it stays live, and pressing a channel shows
     * it there.
     *
     * The channel opens on the first channel the selections carry, which is what
     * the reference image is showing, or on the one Repeat analysis applied,
     * which NucManyAppliedDefaults took only if these selections carry it.
     *
     * A harness answers through NucManySetupScripted
     * (channel=<index>, button=<label>), and nothing is shown.
     */
    sdOn = newArray(ChannelsDetected);
    if (AppliedNucChannel > 0) sdOn[AppliedNucChannel - 1] = 1;
    sdRef = 0;
    if (isOpen("Original Image")) {
        selectImage("Original Image");
        sdRef = getImageID();
    }
    /* The settings by search or by hand, Smart settings first, by hand first when
     * Repeat analysis applied settings to this experiment, since a search would
     * find its own (as Many nuclei 3D orders its two). The button is
     * NucManySmart.
     */
    sdNote = "Finds every nucleus in each selection, then counts them and measures each one's size and shape and, on the channels you choose, its intensity"
        + "\nSmart settings shows the nuclei found at a range of settings side by side, to choose the best from. Segmentation settings sets them by hand beside the selection";
    if (MeasureMask != "") sdNote = sdNote + "\nIn mask and Outside mask measure inside and outside " + MeasureMask;
    sdButtons = "{ label: 'Smart settings', check: true }, { label: 'Segmentation settings', check: true }";
    if (AppliedNoteLine != "") sdButtons = "{ label: 'Segmentation settings', check: true }, { label: 'Smart settings', check: true }";
    //Under Cellpose no Smart settings: Continue alone, to the preview window
    if (NucManyMethod != "Thresholding") {
        sdModel = CellposeLabel(NucManyMethod);
        sdNote = "Finds every nucleus in each selection with " + sdModel + ", then counts them and measures each one's size and shape and, on the channels you choose, its intensity";
        if (MeasureMask != "") sdNote = sdNote + "\nIn mask and Outside mask measure inside and outside " + MeasureMask;
        sdButtons = "{ label: 'Continue', check: true }";
    }
    sdRows = ChannelSheetRow("channel", "Nuclear channel",
        "The channel the nuclei are found in, inside each selection. Pressing one shows it on the selection.",
        0, sdOn, sdRef, "");
    sdSpec = "{ title: 'Many nuclei', note: " + EndOfRunQuote(sdNote)
        + ", banner: " + EndOfRunQuote(AppliedNoteLine)
        + ", refuse: ''"
        + ", rows: [" + sdRows + "], buttons: [ " + sdButtons + " ]";
    sdPlace = SheetPlace();
    sdSpec = sdSpec + sdPlace + " }";
    sdOut = SheetAsk("OptionsSheet.show(" + sdSpec + ")", NucManySetupScripted);
    sdLines = split(sdOut, "\n");

    NUC_CHANNEL = ChannelRowPick(sdLines, "channel");
    sdButton = GetStoredParameter(sdLines, "button");
    NucManySmart = 0;
    if (sdButton == "Smart settings") NucManySmart = 1;
    //A row of one always holds a choice, so only a harness's answer gets here
    if (NUC_CHANNEL < 1) {
        close("*");
        exit("No nuclear channel was chosen.");
    }
}

/* THE SHAPE DESCRIPTORS, ImageJ's keys and the nucleus's columns, position for
 * position: Area, Perimeter, the fitted ellipse's axes, the Feret diameters,
 * Aspect Ratio, Form Factor, Roundness, Solidity. Identical to Outline
 * shape's, deliberately, which carries them with Selection_ for Nucleus_: a
 * nucleus whose Solidity is computed differently from its cell's would be
 * unusable beside it.
 *
 * Keys are ImageJ's own Results-table headings, spelled exactly - getValue
 * stops the run on a key that begins with no column name, and returns NaN for
 * one that only begins with one (Round.), a column of NaN with no error [rulebook,
 * Measurement]. "Perim." and "Circ." carry a trailing dot; "Round" does not.
 * Form Factor is "Circ.": ImageJ defines it as 4*pi*Area / Perimeter^2, which
 * is the form factor - one quantity under two names. Emitted once, as
 * Nucleus_Form_Factor.
 */
function NucReadoutKeys() {
    nrkOut = newArray("Area", "Perim.", "Major", "Minor", "Feret", "MinFeret", "AR", "Circ.", "Round", "Solidity");
    return nrkOut;
}

function NucReadoutColumns() {
    nrcOut = newArray("Nucleus_Area_um2", "Nucleus_Perimeter_um", "Nucleus_Major_Axis_um", "Nucleus_Minor_Axis_um",
        "Nucleus_Feret_Diameter_um", "Nucleus_Min_Feret_Diameter_um", "Nucleus_Aspect_Ratio", "Nucleus_Form_Factor",
        "Nucleus_Roundness", "Nucleus_Solidity");
    return nrcOut;
}

//Readout k's columns for the whole selection, one per region, in the file's order
function NucReadoutCols(nrcK) {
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
 * ticked, so a run of counts and sizes alone writes one row per selection.
 */
function BuildNucColumns() {
    ColName = newArray(0);
    ColRead = newArray(0);
    ColRegion = newArray(0);
    ColPart = newArray(0);
    IntensityOn = 0;
    if (MasksOnly != 1) {
        for (bc = 0; bc < NrKey.length; bc++) {
            bcCols = NucReadoutCols(bc);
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
    /* Emptied here rather than at their declarations: a bare var reads as the
     * NUMBER 0, so Array.concat against it would not start from an empty array
     */
    RowLabels = newArray(0);
    RowValues = newArray(0);
}

/* THE READOUTS SHEET, asked last, before the first selection (guidelines,
 * Operator windows): first the channels the intensity readouts are measured
 * on, greyed until one of them is ticked; then the readouts, each with its
 * three boxes, Total, In mask and Outside mask (the block's ReadoutRows), the
 * mask boxes greyed without a mask; and the field background set in under them,
 * greyed as the channels are. Measure, and Save masks only, which saves every
 * selection's Many_Nuclei_Mask and measures nothing (MasksOnly).
 *
 * The boxes open on NrOn, all three of a ticked readout's with a mask in use,
 * or as Repeat analysis applied them (AppliedReads), and every channel off but
 * the ones it applied (AppliedChans). NO READOUT IS ALWAYS INCLUDED: Measure
 * with none ticked shows the sheet again with a red line and every answer as
 * left, and so does an intensity readout with no channel (the sheet refuses
 * that itself, the row being required while live). A harness answers through
 * NucManyReadoutsScripted (r<k>=1,0,1, channels=0,1, background=1,
 * button=Measure), and a refused answer stops the run rather than ask again
 * for ever. Nothing is on screen beside it: the preview window's loop has
 * closed every window.
 */
function NucManyReadoutsDialog() {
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
    //The intensity readouts' rows, which the channels and the field background need
    rdNeeds = "";
    for (rd = 0; rd < NrKey.length; rd++) {
        if (NrChan[rd] != 1) continue;
        if (rdNeeds != "") rdNeeds = rdNeeds + "|";
        rdNeeds = rdNeeds + "r" + d2s(rd, 0);
    }
    //The nuclei taken together on the selection's row, and the nucleus results file a row per nucleus
    rdNote = "The readouts are the selection's nuclei taken together, one row per selection per channel. The nucleus results file also gets a row per nucleus with its size, shape, position and intensities";
    if (MeasureMask != "") rdNote = rdNote + "\nIn mask and Outside mask measure the nuclei and the rest of the selection inside and outside " + MeasureMask + ". A nucleus counts in each part it reaches";
    rdChanText = "The intensity readouts are measured on each channel chosen, a row each. The count and size readouts are the same on every row";
    rdRefuse = "";
    rdDone = 0;
    while (rdDone == 0) {
        //The channels first, above everything measured on them
        rdChanRow = ChannelSheetRow("channels", "Measure these channels", rdChanText,
            1, rdChans, 0, "Choose a channel to measure first.");
        rdChanRow = replace(rdChanRow, "kind: 'buttons',",
            "kind: 'buttons', needs: '" + rdNeeds + "', needsText: 'For the intensity readouts, so it needs one of them ticked',");
        rdRow = ReadoutRows(NrLabel, NrHead, NrText, rdTicks);
        rdRows = rdChanRow + ", " + rdRow;
        rdBgRow = FieldBackgroundRow(rdBg);
        if (rdBgRow != "") {
            rdBgRow = replace(rdBgRow, "kind: 'check', across: true,",
                "kind: 'check', across: true, indent: true, needs: '" + rdNeeds + "', needsText: 'Changes the intensity readouts, so it needs one of them ticked',");
            rdRows = rdRows + ", " + rdBgRow;
        }
        rdSpec = "{ title: 'Many nuclei - readouts', note: " + EndOfRunQuote(rdNote)
            + ", banner: '', refuse: " + EndOfRunQuote(rdRefuse)
            + ", rows: [" + rdRows + "], buttons: [ { label: 'Measure', check: true }, { label: 'Save masks only', check: false } ]";
        rdPlace = SheetPlace();
        rdSpec = rdSpec + rdPlace + " }";
        rdOut = SheetAsk("OptionsSheet.show(" + rdSpec + ")", NucManyReadoutsScripted);
        rdLines = split(rdOut, "\n");
        rdButton = GetStoredParameter(rdLines, "button");
        ReadTicks = ReadoutTicks(rdLines, NrKey.length);
        MeasureThis = ChannelRowTicks(rdLines, "channels");
        FieldBackgroundRead(rdLines);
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
        rdRefuse = "";
        if (MasksOnly == 0) {
            if (rdCount == 0) rdRefuse = "Tick a readout to measure first.";
            else if (rdIntensity == 1) {
                if (rdChosen == 0) rdRefuse = "Choose a channel to measure first.";
            }
        }
        rdDone = 1;
        if (rdRefuse != "") {
            if (NucManyReadoutsScripted != "") {
                close("*");
                exit(rdRefuse);
            }
            rdDone = 0;
            rdTicks = ReadTicks;
            rdChans = MeasureThis;
            rdBg = SubtractFieldBackground;
        }
    }
    /* Save masks only measures nothing, so nothing measured is recorded as
     * ticked, and it measures in no mask, as Mitochondria's and Puncta's do:
     * its settings go to the program's own folder, and its repeat settings
     * name no mask for a repeat to look for
     */
    if (MasksOnly == 1) {
        //The list built again with no mask, since a mask adds two readouts a repeat of this run would not know
        MeasureMask = "";
        MeasureMaskFrom = "";
        BuildNucManyReadouts();
        for (rd = 0; rd < NrKey.length; rd++) ReadTicks[rd] = "0,0,0";
        MeasureThis = newArray(ChannelsDetected);
        SubtractFieldBackground = 0;
    }
    //The field background acts on the intensity readouts alone
    if (rdIntensity == 0) SubtractFieldBackground = 0;
}

/* The selection on screen while the channel is being chosen.
 *
 * Channels separable, not merged. A composite cannot answer "which channel
 * holds the nuclei" - every channel is in it at once - so the display mode is
 * "color" and the C slider stays live. Each channel is stretched on its own
 * first, or a dim channel sits invisible beside a bright one and reads as an
 * empty channel rather than a dim one. Display range only: nothing here changes
 * a pixel value.
 *
 * setDisplayMode throws on a single-image window, hence the
 * channel-count guard.
 */
function ShowChannelReference() {
    selectImage("Original Image");
    /* The outline as the selection, which autoBrightnessContrast reads, so
     * each channel's range is the selection's and a brighter neighbour clips
     * to white instead of leaving the selection black.
     */
    SelectionROI();
    getDimensions(scrW, scrH, scrC, scrZ, scrT);
    if (scrC > 1) {
        for (scr = 1; scr <= scrC; scr++) {
            Stack.setChannel(scr);
            resetMinAndMax();
            autoBrightnessContrast();
        }
        //Opened ON NUC_CHANNEL - the first channel the selections carry until the
        //sheet picks one. The slider stays live so the operator can check the
        //others.
        scrShow = ActualChannel(NUC_CHANNEL);
        if (scrShow > scrC) scrShow = 1;
        Stack.setChannel(scrShow);
        Stack.setDisplayMode("color");
    } else {
        resetMinAndMax();
        autoBrightnessContrast();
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


// =====================================================================
//  The preview window  --  re-previewed until accepted
// =====================================================================

/* The selection's nuclear channel made legible, on the one path where the
 * selection itself is shown instead of a preview: the one the finder could not
 * segment. Showing it on channel 1 would mean asking "why did this fail" about
 * an image that does not contain the signal that failed. Every channel in
 * gray, as the previews are, so none shows in color when the slider moves to
 * it.
 *
 * The channel number is mapped through ActualChannel, never used as a
 * slice index: an excluded channel compacts the axis, so with channels 1, 2 and
 * 4 kept, the file holds three slices carrying originals 1, 2 and 4.
 *
 * setDisplayMode throws on a single-image window, hence the
 * channel-count guard.
 */
function ShowNucChannel() {
    if (!isOpen("Original Image")) return;
    selectImage("Original Image");
    //The selection's outline: the pipeline's stretch reads it as an outline
    SelectionROI();
    getDimensions(sncW, sncH, sncC, sncZ, sncT);
    if (sncC > 1) {
        Stack.setDisplayMode("color");
        for (sncK = 1; sncK <= sncC; sncK++) {
            Stack.setChannel(sncK);
            resetMinAndMax();
            autoBrightnessContrast();
            PreviewGrey();
        }
        sncSlice = ActualChannel(NUC_CHANNEL);
        if (sncSlice > sncC) sncSlice = 1;
        Stack.setChannel(sncSlice);
    } else {
        resetMinAndMax();
        autoBrightnessContrast();
        PreviewGrey();
    }
    run("Select None");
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

//A call into "Shared scripts/Measurement windows.js", as the Smart settings block loads it, and what it answers
function NvCall(nvcCode) {
    nvcAnswer = GdWindowsCall(nvcCode);
    return nvcAnswer;
}


// =====================================================================
//                            Calibration
// =====================================================================

/* Applied per image, and only where the image does not already state microns.
 *
 * Six of the ten descriptors are calibrated - Area, Perim., Major, Minor, Feret
 * and MinFeret - and four are ratios that are not. So a folder holding a mix of
 * calibrated and uncalibrated images produces one Area column carrying square
 * microns on some rows and square pixels on others, with no error and no
 * warning, and the two differ by a factor that looks like biology. The size gate
 * moves with it too: NucSizeUm2 is converted to pixels through PixelSizeUm on
 * every cell.
 *
 * an image that already states microns is left alone. Its own value is the true
 * one, and two objectives in one experiment is a real situation - overwriting
 * the second objective's pixel size with the first's would silently rescale
 * every length it produced. Any other unit is overwritten, because an area in
 * square nanometres sitting in a square-micron column is the same failure.
 *
 * ⚠ THE "ALREADY STATES MICRONS" BRANCH ONLY HOLDS WITH THE GLOBAL FLAG OFF.
 * Under a global Set Scale every image reports the global pixel size instead of
 * its own, so that test would be reading the global and passing
 * on it - and the disagreement counter below, which exists to catch exactly a
 * second objective, cannot fire because every image agrees with every other.
 * ClearGlobalCalibration runs once before the first open and is what makes this
 * test mean what it says. Do not remove one without the other.
 *
 * a disagreement is counted and named, not corrected. It is either two
 * objectives, which is fine, or a metadata fault, which is not, and only the
 * operator can tell those apart.
 */
function ApplyCellCalibration() {
    selectImage("Original Image");
    getPixelSize(accUnit, accW, accH);

    accMicron = IsMicronUnit(accUnit);
    accHave = 0;
    if (accMicron) {
        if (accW > 0) accHave = 1;
    }

    if (accHave == 1) {
        accDiff = abs(accW - PixelSizeUm);
        if (accDiff > PixelSizeUm * 0.01) {
            CalibDiffer++;
            if (CalibDifferName == "") CalibDifferName = CleanName;
        }
        return;
    }

    /* pixel=1 is the pixel ASPECT RATIO field, and it is load-bearing.
     *
     * Set Scale PRESERVES the aspect ratio the image already carries rather
     * than resetting it: on a 0.2 x 0.4 um image, known=0.2 set
     * the width and left the height at 0.4, so the repaired image reported
     * 800 um^2 where this function means 400 - a 2x error in the one column
     * the repair exists to make trustworthy. With pixel=1 both axes land on
     * PixelSizeUm, and it costs nothing on an image that is already square,
     * which was measured rather than assumed.
     *
     * The exposure is narrow and it is not the uncalibrated case: an
     * uncalibrated image carries aspect 1 and was always repaired correctly.
     * It is a file stating a NON-micron unit with unequal pixels - which is
     * precisely what this branch is reached for.
     *
     * d2s rather than a bare number: a bare value is formatted by how it was
     * derived, and this one is going into a plugin option string.
     */
    run("Set Scale...", "distance=1 known=" + d2s(PixelSizeUm, 6)
        + " pixel=1 unit=micron");
    CalibApplied++;
}

/* The global Set Scale flag, cleared once before anything is opened.
 *
 * Set Scale carries a Global tick that persists across macro runs and across
 * close("*"), and Setup sets one deliberately - its pixel-size override goes
 * in "global" so that every image it reopens carries it. While it
 * is in force EVERY image reports the global pixel size instead of its own,
 * and two things in this file believe it: ResolvePixelSize
 * adopts it as the run's authoritative PixelSizeUm, and ApplyCellCalibration's
 * "already states microns" branch passes on it.
 *
 * ⚠ ORDER IS LOAD-BEARING, AND CLEARING LATE IS WORSE THAN NOT CLEARING AT ALL.
 * A file opened UNDER a global does not keep its own calibration underneath the
 * global one: clearing the flag afterwards leaves that image reading 1 pixel,
 * its stored value gone. Cleared BEFORE the open, the same file reads its own
 * 0.5 um/px correctly. Both measured. So this must be called before the first
 * OpenImage and must never be called from inside the measurement loop.
 *
 * The detector is a freshly created image: a new one is uncalibrated unless a
 * global is in force, so anything other than 1 pixel means one was. Recorded
 * rather than only fixed - a session that arrived with a stale global has
 * probably already produced a CSV with the wrong pixel size in it, and only the
 * operator can decide what to re-run.
 *
 * Batch mode is saved and restored rather than set: the callers differ across
 * the three files that carry this function, and dropping one of them out of
 * batch mode partway through would be silent.
 */
function ClearGlobalCalibration() {
    cgcWasBatch = is("Batch Mode");
    setBatchMode(true);
    newImage("Calibration scratch", "8-bit black", 8, 8, 1);
    getPixelSize(cgcUnit, cgcW, cgcH);
    if (cgcW != 1) GlobalScaleFound = 1;
    if (IsMicronUnit(cgcUnit)) GlobalScaleFound = 1;
    //The option string is complete - every unlisted checkbox is turned off -
    //so omitting "global" is what unticks it [rulebook].
    run("Set Scale...", "distance=0 known=0 unit=pixel");
    close("Calibration scratch");
    if (!cgcWasBatch) setBatchMode(false);
}

/* The same unit test ResolvePixelSize makes, as a predicate. Not added to the
 * shared block: nothing else in the family needs it - the block copy of
 * ResolvePixelSize does the test inline - and a function added to the block is a
 * function added to six files.
 */
function IsMicronUnit(u) {
    if (u == "micron")  return true;
    if (u == "microns") return true;
    if (u == "um")      return true;
    if (u == fromCharCode(181) + "m") return true;
    return false;
}


// =====================================================================
//                            Measurement
// =====================================================================

/* THIS SELECTION'S ROWS, one per channel measured, or one, Channel1, with no
 * intensity readout, every column on every row (ColName), buffered for
 * FlushRows. The field background comes off the means here, once, and never
 * off the pixels: everything with an intensity in it follows from the
 * corrected means. 0 when the operator is not subtracting.
 */
function NucManyEmitRows() {
    erNc = MeasureChans.length;
    erRows = erNc;
    if (erRows < 1) erRows = 1;
    for (er = 0; er < erRows; er++) {
        erCh = 1;
        erBg = 0;
        if (erNc > 0) {
            erCh = MeasureChans[er];
            erBg = FieldBackgroundFor(erCh, 1);
        }
        erLbl = MakeLabel(erCh, 1, CleanName);
        //Written past the end, which grows the array in place: Array.concat copies the whole run's rows at every value
        erAt = RowLabels.length;
        RowLabels[erAt] = erLbl;
        for (ec = 0; ec < ColName.length; ec++) {
            ecV = NucManyValue(ColRead[ec], ColPart[ec], er, erBg);
            ecAt = RowValues.length;
            RowValues[ecAt] = ecV;
        }
        RowsWritten++;
    }
}

//Every working image one selection makes, closed; Original Image is left
function NucCloseWork() {
    close("Nuclei mask");
    close("Nucleus signal");
    close("Nucleus");
    close("Nucleus left out");
    close("Nucleus labels");
    close("Selection region");
    close("Cytoplasm");
    close("Part region");
    close("Part nucleus");
    close("Part cytoplasm");
    close("Selection Mask");
}

/* Named in the completion notes, not printed: the progress readout clears the
 * Log on every advance and a print here would survive only until the next step
 * went past. The cap keeps the dialog readable; past it the count is the
 * diagnosis anyway, and the two counters above say which kind of skip it was.
 */
function RecordSkip(reason) {
    rsLine = CleanName + " - " + reason;
    rsSoFar = SkipNoRegion + SkipZero;
    if (rsSoFar < 15) {
        if (SkipNames == "") SkipNames = rsLine;
        else SkipNames = SkipNames + "\n" + rsLine;
    }
    if (rsSoFar == 15) SkipNames = SkipNames + "\n...and more";
}

//A selection whose mask is not saved, or does not fit it, named as Intensity names one
function RecordMaskSkip(name) {
    rmsLine = "" + name;
    if (NoMask < 12) {
        if (MaskSkipNames == "") MaskSkipNames = rmsLine;
        else MaskSkipNames = MaskSkipNames + "\n" + rmsLine;
    }
    if (NoMask == 12) MaskSkipNames = MaskSkipNames + "\n...and more";
    NoMask++;
}

/* The buffer emptied into the Results table, once, after the loop.
 *
 * Rows are flat: RowValues holds ColName.length numbers per label, in the
 * columns' order, so row r column k is at r * ColName.length + k. Every row
 * therefore writes every column by construction - a column first written on a
 * late row would backfill the earlier ones with 0, and zero is a legal
 * measurement that reads as biology.
 *
 * The Label goes in first on each row. Everything to the right of Label is a
 * measurement to the app, and saveAs writes the remaining columns in creation
 * order.
 */
function FlushRows() {
    run("Clear Results");
    frCols = ColName.length;
    for (fr = 0; fr < RowLabels.length; fr++) {
        setResult("Label", fr, RowLabels[fr]);
        //Measured under ImageJ's key or this routine's, written under the column's name
        for (fk = 0; fk < frCols; fk++) {
            frAt = fr * frCols + fk;
            frV = RowValues[frAt];
            setResult(ColName[fk], fr, frV);
        }
    }
    updateResults();
}


// =====================================================================
//                  Finding and measuring the nuclei
// =====================================================================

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

/* THE RUN'S ONE SIZE DECISION (NucCpDecide), off up to CELLPOSE_SIZE_IMAGES
 * selections evenly spaced through the run's, as Image processing's
 * CellposeSample spaces its images, so a second run of the same selections
 * decides the same. Each is sized on its nuclear channel over its box
 * (NucCpSizeOne). The Log says which.
 */
function NucCpSample() {
    ncsCount = PathList.length;
    ncsN = CELLPOSE_SIZE_IMAGES;
    if (ncsCount < ncsN) ncsN = ncsCount;
    ncsModel = CellposeLabel(NucManyMethod);
    ncsDiams = newArray(0);
    setBatchMode(true);
    for (ncs = 0; ncs < ncsN; ncs++) {
        ncsPick = floor(ncs * ncsCount / ncsN);
        print("\\Clear");
        print(ncsModel);
        print("Measuring the nucleus size, selection " + d2s(ncs + 1, 0) + " of " + d2s(ncsN, 0));
        OpenImage(ncsPick);
        //The typed pixel size, which the size measured is kept in
        ApplyCellCalibration();
        ncsD = NucCpSizeOne();
        if (ncsD > 0) ncsDiams = Array.concat(ncsDiams, ncsD);
        close("*");
    }
    NucCpDecide(ncsDiams);
    CloseLogWindow();
}

/* The helper's size on the selection open as "Original Image": its nuclear
 * channel over the box as it holds it, timed into the record's size line
 * (NucCpTimes). Returns the diameter in px, 0 where Cellpose found nothing
 * (the helper answers 0 there for both models).
 */
function NucCpSizeOne() {
    ncoSlot = ActualChannel(NUC_CHANNEL);
    close("Nuc Cp Crop");
    selectImage("Original Image");
    getPixelSize(ncoUnit, ncoPw, ncoPh);
    if (NucCpSize[4] <= 0) {
        if (ncoPw * ncoPh > 0) NucCpSize[4] = parseFloat(d2s(sqrt(ncoPw * ncoPh), 9));
    }
    run("Select None");
    if (nSlices > 1) run("Duplicate...", "title=[Nuc Cp Crop] duplicate channels=" + d2s(ncoSlot, 0));
    else run("Duplicate...", "title=[Nuc Cp Crop]");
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

/* CELLPOSE'S NUCLEI OVER THE SELECTION'S BOX (NucManyPipeline's step 1
 * under Cellpose): the helper's segment on "Nucleus landscape", the nuclear
 * channel as it holds it, at the run's size (NucCpSizeAt), its labels
 * written straight into "Nucleus labels", 16-bit, nclW x nclH. Cellpose
 * scales each box's intensities itself, so no background enters. KEPT: the
 * labels as they came are saved to a temporary TIFF (NucCpKept), keyed by
 * the model, the size, the nuclear channel, the selection (CleanName) and
 * its frame (NucCpFrame, Many nuclei T's), so Re-render and the pass take that
 * selection's back in under a second instead of running Cellpose again. A
 * file, not a hidden image: the sheet loops and the pass close every window
 * between selections. The pass keeps nothing new, so the sheet's last
 * selection's labels wait for its turn. A call during the pass (NucCpPass[0]
 * 1) is timed into the record's segment line. Returns the top label, the nuclei before the
 * clip (NucManyClip renumbers what it keeps).
 */
function NucCpLabels(nclW, nclH) {
    nclSize = NucCpSizeAt(NucManyPw, NucManyPh);
    nclKey = NucManyMethod + "|" + d2s(nclSize, 4) + "|" + d2s(NUC_CHANNEL, 0) + "|" + CleanName + "|" + d2s(NucCpFrame, 0);
    newImage("Nucleus labels", "16-bit black", nclW, nclH, 1);
    nclLab = getImageID();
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
        imageCalculator("Add", "Nucleus labels", "Nuc Cp Kept");
        close("Nuc Cp Kept");
        NucManyAnswer = "OK|kept";
    } else {
        selectImage("Nucleus landscape");
        nclLand = getImageID();
        nclT0 = getTime();
        nclOut = NucCpCall("segment|" + d2s(nclLand, 0) + "|1|0|" + d2s(nclSize, 4) + "|0|" + d2s(nclLab, 0) + "|-2");
        NucManyAnswer = nclOut;
        if (NucCpPass[0] == 1) {
            nclF = split(nclOut, "|");
            NucCpTimes[5] = NucCpTimes[5] + getTime() - nclT0;
            NucCpTimes[6] = NucCpTimes[6] + parseFloat(nclF[4]);
            NucCpTimes[7] = NucCpTimes[7] + parseFloat(nclF[5]);
            NucCpTimes[8] = NucCpTimes[8] + 1;
        }
        if (NucCpPass[0] == 0) {
            close("Nuc Cp Kept");
            selectImage("Nucleus labels");
            run("Select None");
            run("Duplicate...", "title=[Nuc Cp Kept]");
            saveAs("Tiff", NucCpKept[1]);
            close();
            NucCpKept[0] = nclKey;
        }
    }
    selectImage("Nucleus labels");
    run("Select None");
    getRawStatistics(nclN, nclMean, nclMin, nclMax);
    return nclMax;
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

/* The settings file's rows for Cellpose, key then value, comma-free (the
 * file turns a comma into "_"): what found the nuclei, the weights by
 * checksum, the software the helper started, the size decision, Cellpose's
 * own fixed settings, the times and what to cite, as Image processing's
 * CellposeRecordLines words them.
 */
function NucCpSettingsPairs() {
    ncrModel = CellposeLabel(NucManyMethod);
    ncrF = split(NucCpStarted, "|");
    if (ncrF.length < 8) ncrF = newArray("", "not recorded", "not recorded", "not recorded", "not recorded", "not recorded", "not recorded", "not recorded");
    ncrWhat = "Cellpose's newest model";
    if (NucManyMethod == "cyto3") ncrWhat = "Cellpose 3's general model";
    ncrSize = NucCpSizeWords();
    ncrOut = newArray("Nuclei found by", ncrModel + " - " + ncrWhat + " - on the nuclear channel, over each selection's whole box as the channel holds it. Cellpose scales each box's intensities itself, so no field background is used",
        "Cellpose weights", ncrF[1] + " - SHA-256 " + ncrF[2],
        "Cellpose software", "Cellpose " + ncrF[3] + " - torch " + NucCpTorchNow(ncrF[4]) + " - Python " + ncrF[5] + " - " + NucCpDeviceWords(ncrF[6], ncrF[7]) + " through Appose");
    ncrWhy = NucCpGpuWhy();
    if (ncrWhy != "") ncrOut = Array.concat(ncrOut, "Cellpose on the CPU because", ncrWhy);
    ncrRest = newArray("Nucleus size given to Cellpose", ncrSize,
        "Cellpose's own settings (fixed)", "flow threshold 0.4 - cell probability threshold 0 - objects under 15 px dropped by Cellpose itself");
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

/* THE NUCLEI OF ONE SELECTION, the same in the preview and the pass. On the selection open as "Original
 * Image":
 *
 *   0. the column, the outline filled ("Nucleus column"), and the landscape:
 *      the nuclear channel over the selection's whole box made 2 x its
 *      square root, 32-bit, as Image processing makes it (CellPreprocess)
 *   1. Image processing's nucleus finder (Seeded split.groovy's regions),
 *      run as the compiled 3D finder's regions3d on the one plane, where it
 *      gives regions' answers (551 of 551): the landscape blurred
 *      NUC_MANY_FIXED[0] um and opened at NUC_MANY_FIXED[1] x the smallest
 *      nucleus's radius, cut at Nucleus threshold (NucManyLevel) over its
 *      local mean (a Detail size of NUC_MANY_FIXED[3] box widths, as
 *      Image processing's NfLocalSigma takes one image width), holes filled,
 *      each nucleus outlined at half its own height (NUC_MANY_FIXED[4], 0.5),
 *      trimmed at
 *      NUC_MANY_FIXED[2] x that radius, dark lines cut and touching nuclei
 *      split at Nucleus split (NucManySplitUm), regions under the smallest
 *      nucleus (NucManySizeUm2) dropped, the rest labelled in raster order
 *      of each one's first pixel. Every filter and statistic runs over the
 *      whole box (the scope's "the finder as-is on the crop"). The height an
 *      outline is measured from is set by Use the selection's own background
 *      (NucManyBase): off, the default, the field background the selection
 *      carries on the nuclear channel (FluoroMAP.Background.Channel<N>, put
 *      on the landscape's scale), or the box's median when it carries none.
 *      Its frame
 *      NucManyFrame of what ReadCellBackground read: 1 for a selection, the
 *      frame cut out for Many nuclei T, which reads the series' stamps. Ticked,
 *      the box's median always, since the two suit
 *      different images: an embryo or tissue that glows sits far above a
 *      field background read on the dark outside it, and on it the outlines
 *      flood.
 *      UNDER CELLPOSE (NucManyMethod sam or cyto3) the landscape is the
 *      nuclear channel as it holds it, and step 1 is Cellpose's nuclei over
 *      the box (NucCpLabels), in Cellpose's own order, or the ones kept for
 *      this selection. No background enters, so NucManyBase, Nucleus
 *      threshold and Nucleus split mean nothing there
 *   2. the nuclei clipped to the outline (NucManyClip): "Nucleus labels",
 *      1..K, NucObjects K
 *   3. "Nuclei mask", the nuclei 0/255
 *
 * forPreview 1 also keeps the nuclear channel, grey and stretched inside the
 * outline, as "Nucleus signal" for the preview. NucManyNoBg is 1 when the
 * outlines stood on the median on Field background, the selection carrying
 * none, never on This selection, which chose it. NucManyPw and NucManyPh are
 * the pixel's width and height, CellPxArea its area. Returns false with NucFailReason
 * when the selection cannot be segmented.
 */
function NucManyPipeline(forPreview) {
    NucManyCloseWork();
    NucObjects = 0;
    NucFailReason = "";
    NucManyAnswer = "";
    NucManyLeftHere = 0;
    NucManyNoBg = 0;
    NucManyCut = newArray(1);
    if (NUC_CHANNEL < 1) {
        NucFailReason = "no nuclear channel";
        return false;
    }
    selectImage("Original Image");
    getPixelSize(mpUnit, mpPw, mpPh);
    NucManyPw = mpPw;
    NucManyPh = mpPh;
    CellPxArea = mpPw * mpPh;
    mpHave = SelectionROI();
    if (!mpHave) {
        NucFailReason = "no outline in the overlay";
        return false;
    }
    run("Select None");
    mpW = getWidth();
    mpH = getHeight();
    newImage("Nucleus column", "8-bit black", mpW, mpH, 1);
    mpIn = CellOutlineOn("Nucleus column");
    if (!mpIn) {
        NucFailReason = "the outline could not be placed on the selection";
        return false;
    }
    setColor(255);
    fill();
    run("Select None");

    //0. The landscape, and the channel for the preview
    mpSlot = ActualChannel(NUC_CHANNEL);
    selectImage("Original Image");
    run("Select None");
    if (nSlices > 1) run("Duplicate...", "title=[Nucleus landscape] duplicate channels=" + d2s(mpSlot, 0));
    else run("Duplicate...", "title=[Nucleus landscape]");
    run("Remove Overlay");
    if (forPreview) {
        run("Duplicate...", "title=[Nucleus signal]");
        run("Grays");
        //Its range from inside the outline, so a brighter neighbour clips to white
        CellOutlineOn("Nucleus signal");
        autoBrightnessContrast();
        run("Select None");
    }
    mpMinPx = round(NucManySizeUm2 / CellPxArea);
    if (mpMinPx < 1) mpMinPx = 1;
    if (NucManyMethod == "Thresholding") {
        selectImage("Nucleus landscape");
        run("Select None");
        resetMinAndMax();
        run("32-bit");
        run("Square Root");
        run("Multiply...", "value=2");
        run("Select None");
        mpLandId = getImageID();

        //1. The finder, every length made pixels from this selection's own pixel. On This selection (NucManyBase 1) it is told NaN, and stands on its box's median
        mpBgText = "NaN";
        if (NucManyBase == 0) {
            mpBgRaw = CellBackgroundText[NUC_CHANNEL - 1];
            mpBgV = CellBackgroundValue(mpBgRaw, NucManyFrame);
            if (isNaN(mpBgV)) {
                NucManyNoBg = 1;
            } else {
                if (mpBgV < 0) mpBgV = 0;
                mpBgText = String.format("%a", 2 * sqrt(mpBgV));
            }
        }
        mpRad = sqrt(NucManySizeUm2 / PI) / mpPw;
        mpSplit = NucManySplitUm / mpPw;
        if (!(mpSplit > 0)) mpSplit = 0;
        mpBlock = NUC_MANY_FIXED[3] * mpW;
        if (mpBlock < 3) mpBlock = 3;
        mpSigma = 0.3 * ((mpBlock - 1) * 0.5 - 1) + 0.8;
        if (mpSigma < 0.5) mpSigma = 0.5;
        newImage("Nucleus labels", "16-bit black", mpW, mpH, 1);
        mpLabId = getImageID();
        mpArgs = "regions3d|" + d2s(mpLandId, 0) + "|" + d2s(mpLabId, 0) + "|" + d2s(mpMinPx, 0)
            + "|" + String.format("%a", sqrt(mpMinPx / PI)) + "|" + String.format("%a", NucManyLevel)
            + "|" + String.format("%a", NUC_MANY_FIXED[4]) + "|" + String.format("%a", mpSplit)
            + "|" + String.format("%a", NUC_MANY_FIXED[2] * mpRad) + "|" + String.format("%a", mpSigma)
            + "|" + String.format("%a", NUC_MANY_FIXED[0] / mpPw) + "|" + String.format("%a", NUC_MANY_FIXED[1] * mpRad)
            + "|" + mpBgText;
        mpOut = NucFinder3DCall(mpArgs);
        NucManyAnswer = mpOut;
        mpF = split(mpOut, "|");
        mpK0 = parseInt(mpF[1]);
    } else {
        //1. Under Cellpose, its nuclei over the box on the channel as it holds it, or the ones kept for this selection (NucCpLabels)
        mpK0 = NucCpLabels(mpW, mpH);
    }
    close("Nucleus landscape");

    //2. Clipped to the outline
    NucManyClip(mpK0, mpMinPx);

    //3. The nuclei, 0/255
    selectImage("Nucleus labels");
    run("Select None");
    run("Duplicate...", "title=[Nuclei mask]");
    setThreshold(1, 65535);
    run("Convert to Mask");
    run("Grays");
    run("Select None");
    return true;
}

/* The finder's ckK0 nuclei clipped to the selection's outline, on "Nucleus
 * labels" (NucManyPipeline's step 2). Each label's pixels over the box and
 * inside the outline come from two value-indexed histograms, before and after
 * the labels are ANDed with the column at 65535. A label with no pixel inside
 * is another selection's nucleus and is not counted. One under the smallest
 * nucleus, ckMinPx pixels, over the box is dropped and not counted: the
 * finder drops these itself, so this is Cellpose's size cut (NucCpLabels).
 * One the outline cuts (fewer pixels inside than over the box) keeps its part
 * inside, or is left out with NucManyEdge 1 or when that part is under the
 * smallest nucleus, counted in NucManyLeftHere (as Many nuclei 3D's chain3d
 * decides it). The rest keep the order they came in, the finder's raster
 * order or Cellpose's own, renumbered 1..K by changeValues in rising order,
 * so a value is free by the time a label moves onto it.
 * NucObjects is K, NucManyCut[k] 1 for a nucleus k the outline cut.
 */
function NucManyClip(ckK0, ckMinPx) {
    NucObjects = 0;
    NucManyCut = newArray(1);
    if (ckK0 < 1) return;
    selectImage("Nucleus labels");
    run("Select None");
    getHistogram(ckVals, ckAll, 65536);
    close("Nuc Many Ones");
    selectImage("Nucleus column");
    run("Select None");
    run("Duplicate...", "title=[Nuc Many Ones]");
    run("16-bit");
    changeValues(255, 255, 65535);
    imageCalculator("AND", "Nucleus labels", "Nuc Many Ones");
    close("Nuc Many Ones");
    selectImage("Nucleus labels");
    run("Select None");
    getHistogram(ckVals, ckIn, 65536);
    ckNew = newArray(ckK0 + 1);
    ckCut = newArray(ckK0 + 1);
    ckN = 0;
    for (ck = 1; ck <= ckK0; ck++) {
        if (ckIn[ck] < 1) continue;
        //Under the smallest nucleus over the box: dropped, uncounted (the finder drops these itself, Cellpose at its own 15 px)
        if (ckAll[ck] < ckMinPx) continue;
        ckIsCut = 0;
        if (ckIn[ck] < ckAll[ck]) ckIsCut = 1;
        if (ckIsCut == 1) {
            ckDrop = 0;
            if (NucManyEdge == 1) ckDrop = 1;
            if (ckIn[ck] < ckMinPx) ckDrop = 1;
            if (ckDrop == 1) {
                NucManyLeftHere = NucManyLeftHere + 1;
                continue;
            }
        }
        ckN++;
        ckNew[ck] = ckN;
        ckCut[ckN] = ckIsCut;
    }
    selectImage("Nucleus labels");
    run("Select None");
    for (ck = 1; ck <= ckK0; ck++) {
        if (ckIn[ck] < 1) continue;
        if (ckNew[ck] == ck) continue;
        changeValues(ck, ck, ckNew[ck]);
    }
    NucObjects = ckN;
    NucManyCut = Array.slice(ckCut, 0, ckN + 1);
}

/* THE PICTURE BESIDE THE PREVIEW WINDOW, "Nucleus preview": the nuclear channel
 * ("Nucleus signal"), gray and stretched inside the outline, with every nucleus
 * filled opaque magenta, a line left open where two touch (NmMaskOf), as the
 * Smart settings window draws them, and the selection's edge yellow. The
 * window's Hide nuclei button takes the fill off to show the signal. Overlay
 * entries, named for the window: "Cell", the edge, and "Nuclei" over it.
 */
function NucManyBuildPreview() {
    if (!isOpen("Nucleus signal")) return;
    close("Nucleus preview");
    selectImage("Nucleus signal");
    run("Select None");
    run("Duplicate...", "title=[Nucleus preview]");
    PreviewGrey();
    run("RGB Color");
    Overlay.remove;
    bpFits = TitleDimensionsMatch("Original Image", "Nucleus preview");
    selectImage("Original Image");
    bpCell = SelectionROI();
    if (bpCell) {
        Roi.copy;
        run("Select None");
        if (bpFits) {
            selectImage("Nucleus preview");
            run("Select None");
            Roi.paste;
            Roi.setName("Cell");
            Overlay.addSelection(CellOutlineColor, 1);
            run("Select None");
        }
    }
    //An opaque fill and no stroke, which would draw each nucleus a pixel wider
    if (NucObjects > 0) {
        NmMaskOf("Nucleus labels", "Nuclei fill");
        selectImage("Nuclei fill");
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
        close("Nuclei fill");
    }
    selectImage("Nucleus preview");
    run("Select None");
    Overlay.show;
}

/* THE PREVIEW, until the operator accepts it or chooses another selection: the
 * selection's nuclei filled on its nuclear channel (NucManyBuildPreview) beside
 * a window of the settings (NvAsk), Puncta count's layout. Re-render overlay
 * finds them again at the settings typed, Assess different image draws another
 * selection, Smart settings searches from here, and Accept measures every
 * selection. Under Cellpose the window has Smallest nucleus and the edge rule
 * alone, over a line naming the model and the size it runs at, and no Smart
 * settings: Re-render overlay applies the two to this selection's kept nuclei,
 * without running Cellpose again (NucCpLabels).
 *
 * A value that is not a number in its range keeps the one before it, said in
 * red on the next showing, and Accept with one shows the window again. A harness
 * answers through NucManySegmentationScripted, one answer per showing, the
 * showings separated by "|": button=<label>, then on a line of its own
 * values=<the rows, in the window's order, by ;>, a box 1 or 0. Past its end,
 * the operator.
 */
function NucManyVisualizationLoop() {
    mvAnswers = newArray(0);
    if (NucManySegmentationScripted != "") mvAnswers = split(NucManySegmentationScripted, "|");
    mvAt = 0;
    mvSmart = 1;
    mvModel = "";
    if (NucManyMethod != "Thresholding") {
        mvSmart = 0;
        mvModel = CellposeLabel(NucManyMethod);
        mvSize = NucCpSizeWords();
        mvModel = "" + mvModel + ". " + mvSize;
    }
    while (Checkpoint == "No, continue visualizing") {
        /* Hidden until the picture is finished. setBatchMode(false) then keeps
         * the image shown and closes the rest, so the next pass opens the
         * selection again: beside the picture a re-render keeps up, which
         * OpenImage would close
         */
        setBatchMode(true);
        if (!isOpen("Original Image")) {
            if (NvPicKept) NmOpen(VisIndex);
            else OpenImage(VisIndex);
        }
        ApplyCellCalibration();
        /* SMART SETTINGS, while it is asked for or part way through (the
         * setup sheet's Smart settings, or this window's). It returns having
         * applied its pick, which the preview below then shows, or, with
         * nothing found on the first row's selection, handing on to another,
         * the search going on there at the top of the next pass. Either way it
         * leaves nothing of its own open, the selection included. The selection
         * off the screen first: "hide" keeps it open for the search
         * [rulebook, "show" and "hide" are a pair].
         */
        if (GdActive) {
            selectImage("Original Image");
            setBatchMode("hide");
            NmSearchOptions();
            GuidedRun();
            setBatchMode(true);
            if (GdHandOn) {
                //Another first selection, drawn at random. The same one when there is no other
                GuidedNewCell(1, "");
                GdBenchWarn = "";
                continue;
            }
            if (!isOpen("Original Image")) OpenImage(VisIndex);
            ApplyCellCalibration();
        }

        mvOk = NucManyPipeline(true);
        if (mvOk) NucManyBuildPreview();
        /* The selection itself is shown only when nothing replaced it, its
         * nuclear channel in grey, and never under a name of its own
         */
        mvShow = "Representative image";
        if (mvOk) {
            if (isOpen("Nucleus preview")) mvShow = "Nucleus preview";
        }
        if (mvShow == "Representative image") {
            ShowNucChannel();
            selectImage("Original Image");
            rename("Representative image");
        }
        NvPlace(mvShow);

        mvCut = 0;
        for (mvk = 1; mvk <= NucObjects; mvk++) mvCut = mvCut + NucManyCut[mvk];
        mvSummary = "Nuclei found in this selection: " + d2s(NucObjects, 0);
        mvEdge = "";
        if (mvCut > 0) mvEdge = "Cut by the selection's edge, only the part inside measured: " + d2s(mvCut, 0);
        mvLeft = "";
        if (NucManyLeftHere > 0) mvLeft = "Cut by the selection's edge and left out: " + d2s(NucManyLeftHere, 0);
        mvAlert = "";
        mvKey = "yellow = selection edge";
        mvNoBg = "";
        mvHide = "";
        if (!mvOk) {
            mvAlert = "This selection has no usable outline. It will be skipped";
            mvKey = "";
        } else if (NucObjects == 0) mvAlert = "No nucleus detected";
        else {
            mvHide = "Hide nuclei";
            mvKey = "magenta = nuclei, yellow = selection edge";
        }
        if (NucManyNoBg == 1) mvNoBg = "No field background on this selection, so its own is used";
        mvSections = NucManyPreviewFields();
        mvScripted = "";
        if (mvAt < mvAnswers.length) {
            mvScripted = mvAnswers[mvAt];
            mvAt = mvAt + 1;
        }
        mvButton = NvAsk("Many nuclei - Channel " + d2s(NUC_CHANNEL, 0) + " preview", newArray(mvAlert, NvRefuse), newArray(mvModel, mvSummary, mvEdge, mvLeft), newArray(mvKey, mvNoBg),
            mvSections, mvHide, "Nuclei", mvSmart, mvScripted);
        NucManyTakePreview();
        //A harness's answer is not asked again, which would loop
        if (NvRefuse != "") {
            if (mvScripted != "") {
                close("*");
                exit(NvRefuse);
            }
        }
        //Checkpoint and ImageNav keep their words: the block's HandleImageNav reads them
        ImageNav = "Re-render image";
        if (mvButton == PV_NEXT) ImageNav = "Assess different image";
        Checkpoint = "No, continue visualizing";
        if (mvButton == PV_ACCEPT) {
            if (NvRefuse == "") Checkpoint = MeasureCheckpoint;
        }
        //Smart settings again: it starts at the top of the next pass, on this selection, centered on the settings above
        if (mvButton == NAV_SMART) {
            GdActive = true;
            GdStart = true;
        }

        //Hidden before the teardown, which HandleImageNav's new selection would otherwise flash through
        mvAgain = 0;
        if (mvButton == PV_RERENDER) mvAgain = 1;
        NvLeave(mvShow, mvAgain);
        NucManyCloseWork();
        HandleImageNav();
    }
    NvClose();
    close("*");
}

/* The preview window's rows, in two headed sections, those of the finder left
 * out under Cellpose. NucManyTakePreview reads them back by position, so the
 * two change together. The lengths beside a field are at the selection's own
 * pixel (NucManyPipeline).
 */
function NucManyPreviewFields() {
    pfSq = "um" + fromCharCode(178);
    pfSize = NvUnit(NucManySizeUm2, pfSq, NucManyPw * NucManyPh, 0);
    pfSizeRow = NvRow("Smallest nucleus", NucManySizeUm2, 0, pfSize, "sets smallest allowed nucleus area");
    pfEdge = NvBox("Leave out nuclei cut by the selection's edge", NucManyEdge, "off measures the part inside");
    pfOut = "";
    if (NucManyMethod == "Thresholding") {
        pfSplit = NvUnit(NucManySplitUm, "um", NucManyPw, 1);
        pfFind = NvRow("Nucleus threshold", NucManyLevel, 0, "", "sets how much brighter than its surroundings a nucleus must be. Raise it if haze comes in");
        pfFind = pfFind + ", " + NvBox("Use the selection's own background", NucManyBase, "for tissue that glows, such as an embryo. Off uses the field's");
        pfAfter = NvRow("Nucleus split", NucManySplitUm, 0, pfSplit, "cuts nuclei that touch. Lower cuts more (0 = off)");
        pfAfter = pfAfter + ", " + pfSizeRow + ", " + pfEdge;
        //A text expression led by a function call is read as a number
        pfOut = "" + NvSection("Nucleus detection", pfFind) + ", " + NvSection("Postprocessing", pfAfter);
    } else {
        pfOut = NvSection("Postprocessing", pfSizeRow + ", " + pfEdge);
    }
    return pfOut;
}

//The preview window's answer into the settings, by position (NucManyPreviewFields)
function NucManyTakePreview() {
    tpAt = 0;
    if (NucManyMethod == "Thresholding") {
        NucManyLevel = NvField(0, NucManyLevel, 0, 1, 1000000, "Nucleus threshold must be a number above 0");
        NucManyBase = NvTick(1, NucManyBase);
        NucManySplitUm = NvField(2, NucManySplitUm, 0, 0, 1000000, "Nucleus split must be a number, 0 or above");
        tpAt = 3;
    }
    NucManySizeUm2 = NvField(tpAt, NucManySizeUm2, 0, 0, 1000000000, "Smallest nucleus must be a number, 0 or above");
    NucManyEdge = NvTick(tpAt + 1, NucManyEdge);
}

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

/* ONE SELECTION. Its nuclei found over the selection's box and clipped to its
 * outline (NucManyPipeline), labels 1..N in "Nucleus labels", and saved as
 * Many_Nuclei_Mask NUMBERED THROUGH THE IMAGE: each label
 * plus the nuclei already numbered in the same condition and image
 * (NucImageOffset, NucOffset), so a second selection's nuclei continue after
 * the first's and no two nuclei of an image share a number. Each saved label
 * is the nucleus's Selection in the nucleus results file. The mask is
 * stamped FluoroMAP.Mask.Objects "many", so a later routine offers Per object
 * on it (the block's MaskIsOneObject), and FluoroMAP.Mask.Run with the run's
 * mark (NucleusRunMark). A selection whose numbers would pass 65,535, the
 * most a 16-bit mask holds, is skipped by name. Then, unless the run saves
 * masks only, every part measured (NucManyMeasureParts), the nucleus results
 * file's rows written (NucManyNucleusRows) and its rows built (NucManyEmitRows).
 */
function MeasureOne(moIndex) {
    NucOffset = 0;
    moOk = NucManyPipeline(false);
    if (!moOk) {
        DropOldMask("Many_Nuclei_Mask", moIndex);
        RecordSkip(NucFailReason);
        SkipNoRegion++;
        return;
    }
    //The nuclei the outline cut that were left out, counted even where none is kept
    NucManyLeftN = NucManyLeftN + NucManyLeftHere;
    if (NucManyNoBg == 1) NucManyNoteNoBg();
    if (NucObjects == 0) {
        DropOldMask("Many_Nuclei_Mask", moIndex);
        RecordSkip("no nucleus at or above the smallest nucleus");
        SkipZero++;
        return;
    }
    NucOffset = NucImageOffset(CleanName, NucObjects);
    //A 16-bit mask holds labels to 65,535: a selection its image would number past that is skipped, never wrapped
    if (NucOffset + NucObjects > 65535) {
        DropOldMask("Many_Nuclei_Mask", moIndex);
        RecordSkip("its image has more than 65,535 nuclei, which is more than a 16-bit mask can number");
        SkipNoRegion++;
        return;
    }
    close("Nucleus labels numbered");
    selectImage("Nucleus labels");
    run("Select None");
    run("Duplicate...", "title=[Nucleus labels numbered]");
    if (NucOffset > 0) run("Macro...", "code=[if (v > 0) v = v + " + d2s(NucOffset, 0) + ";]");
    Property.set("FluoroMAP.Mask.Objects", "many");
    Property.set("FluoroMAP.Mask.Run", NucleusRunMark);
    //How the nuclei were made, on the file (the scope's mask stamp): nothing reads it yet
    moMethod = "Thresholding";
    if (NucManyMethod != "Thresholding") moMethod = CellposeLabel(NucManyMethod);
    Property.set("FluoroMAP.Mask.Method", moMethod);
    selectImage("Original Image");
    moSaved = SaveSelectionMaskHere("Nucleus labels numbered", "Many_Nuclei_Mask", NUC_CHANNEL, moIndex);
    close("Nucleus labels numbered");
    if (moSaved == 1) MasksSaved++;
    else {
        MasksUnsaved++;
        DropOldMask("Many_Nuclei_Mask", moIndex);
    }
    if (MasksOnly == 1) return;
    moParts = 1;
    if (MeasureMask != "") {
        moParts = 3;
        moHas = OpenSelectionMask(MeasureMaskFrom, MeasureMask, moIndex, "Selection Mask");
        if (moHas == 0) {
            RecordMaskSkip(CleanName);
            return;
        }
    }
    for (mok = 1; mok <= NucObjects; mok++) NucManyCutN = NucManyCutN + NucManyCut[mok];
    NucManyMeasureParts(moParts);
    if (NucleusPath != "") NucManyNucleusRows(NucObjects, NucManyVox, NucManySx, NucManySy, NucManySum, NucManyIn, moParts);
    NucManyEmitRows();
}

//Every working window a selection's nuclei open, closed: NucCloseWork's, which Nuclei has too, then this program's own
function NucManyCloseWork() {
    NucCloseWork();
    close("Nucleus landscape");
    close("Nucleus column");
    close("Nucleus labels numbered");
    close("Nuc Many Regions");
    close("Nuc Many Ones");
    close("Nuc Many In");
}

//A selection whose outlines stood on its box's median, having no field background on the nuclear channel, counted and named
function NucManyNoteNoBg() {
    nnLine = "" + CleanName;
    if (NucManyNoBgN < 12) {
        if (NucManyNoBgNames == "") NucManyNoBgNames = nnLine;
        else NucManyNoBgNames = NucManyNoBgNames + "\n" + nnLine;
    }
    if (NucManyNoBgN == 12) NucManyNoBgNames = NucManyNoBgNames + "\n...and more";
    NucManyNoBgN++;
}

/* EVERY PART OF ONE SELECTION, as Many nuclei 3D's
 * Nuc3ManyMeasureParts in one plane. Part 0 is the selection; with a mask,
 * part 1 the selection inside it and part 2 outside it. In each part: its
 * pixels, the nuclei's pixels in it and the rest's (the part less its
 * nuclei, which stands for the cytoplasm), each one's raw mean on each
 * channel measured, from one call to the compiled object statistics a
 * channel on an image labelled 1 the nuclei and 2 the rest of the selection,
 * 3 and 4 the same outside the mask (CellRgN, CellRgMean, as NucManyValue
 * reads them); the nuclei with a pixel in it (CellObj), and the mean and
 * median of those nuclei's whole areas (CellShape[part * 6] and + 1). A
 * nucleus counts in each part it reaches. Each nucleus's own pixels, centroid
 * and sums come from the same statistics on "Nucleus labels", kept for the
 * nucleus results file's rows (NucManyVox, NucManySx, NucManySy, NucManySum
 * and NucManyIn, which NucManyNucleusRows takes). With no nucleus every part
 * is still measured: its count and total 0.
 */
function NucManyMeasureParts(mpParts) {
    mpK = NucObjects;
    mpNc = MeasureChans.length;
    mpRows = mpNc;
    if (mpRows < 1) mpRows = 1;
    //The regions as labels
    close("Nuc Many Regions");
    close("Nuc Many Ones");
    selectImage("Nucleus column");
    run("Select None");
    run("Duplicate...", "title=[Nuc Many Regions]");
    run("16-bit");
    run("Divide...", "value=255");
    run("Multiply...", "value=2");
    selectImage("Nuclei mask");
    run("Select None");
    run("Duplicate...", "title=[Nuc Many Ones]");
    run("16-bit");
    run("Divide...", "value=255");
    imageCalculator("Subtract", "Nuc Many Regions", "Nuc Many Ones");
    close("Nuc Many Ones");
    if (mpParts == 3) {
        imageCalculator("Subtract create", "Nucleus column", "Selection Mask");
        rename("Nuc Many Ones");
        run("16-bit");
        run("Divide...", "value=255");
        run("Multiply...", "value=2");
        imageCalculator("Add", "Nuc Many Regions", "Nuc Many Ones");
        close("Nuc Many Ones");
    }
    selectImage("Nuc Many Regions");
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
        }
    }
    close("Nuc Many Regions");
    //Each nucleus's pixels in the mask
    mpIn = newArray(mpK + 1);
    if (mpParts == 3) {
        close("Nuc Many Ones");
        close("Nuc Many In");
        selectImage("Selection Mask");
        run("Select None");
        run("Duplicate...", "title=[Nuc Many Ones]");
        run("16-bit");
        run("Divide...", "value=255");
        imageCalculator("Multiply create", "Nucleus labels", "Nuc Many Ones");
        rename("Nuc Many In");
        close("Nuc Many Ones");
        selectImage("Nuc Many In");
        mpInId = getImageID();
        mpInSlot = ActualChannel(NUC_CHANNEL);
        mpInOut = ObjectStatsCall("labels3d|" + d2s(mpInId, 0) + "|" + d2s(mpRawId, 0) + "|" + d2s(mpInSlot, 0));
        close("Nuc Many In");
        mpInLines = split(mpInOut, "\n");
        for (mil = 1; mil < mpInLines.length; mil++) {
            miF = split(mpInLines[mil], ",");
            miLab = parseInt(miF[0]);
            if (miLab < 1) continue;
            if (miLab > mpK) continue;
            mpIn[miLab] = parseInt(miF[1]);
        }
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
        //The nuclei reaching the part, and their whole areas
        mpAreas = newArray(mpK);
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
            mpAreas[mpCount] = mpVox[mk] * CellPxArea;
            mpCount++;
        }
        CellObj[mp] = mpCount;
        if (mpCount > 0) {
            mpAreas = Array.trim(mpAreas, mpCount);
            mpTotal = 0;
            for (mv = 0; mv < mpCount; mv++) mpTotal = mpTotal + mpAreas[mv];
            CellShape[mp * 6] = mpTotal / mpCount;
            Array.sort(mpAreas);
            mpMid = floor(mpCount / 2);
            if (mpCount % 2 == 1) CellShape[mp * 6 + 1] = mpAreas[mpMid];
            else CellShape[mp * 6 + 1] = (mpAreas[mpMid - 1] + mpAreas[mpMid]) / 2;
        }
    }
    NucManyVox = mpVox;
    NucManySx = mpSx;
    NucManySy = mpSy;
    NucManySum = mpSum;
    NucManyIn = mpIn;
}

/* THE NUCLEUS RESULTS FILE'S ROWS: a row per nucleus and channel
 * measured (NucleusFileRow), Selection the nucleus's number through the
 * image, its label in Many_Nuclei_Mask (ok + NucOffset), then its area and the
 * shape descriptors Nuclei measures (NucReadoutKeys), ImageJ's own
 * measurements of the nucleus's traced outline pasted on the selection, as
 * Nuclei measures its nucleus (its NucRegionRecord), its centroid
 * in microns within the selection's box (x and y from a pixel's centre), on
 * each channel measured its mean intensity and integrated density over its
 * own pixels less the field background when it is subtracted, its flag
 * QC_Touches_Selection_Edge, 1 when the selection's outline cut it, and with
 * a mask the share of its pixels inside it. The area is the nucleus's pixels
 * times the pixel's area; a traced outline whose area differs is counted in
 * RegionMismatch. With no intensity readout, a row per nucleus, Channel1.
 */
function NucManyNucleusRows(orK, orVox, orSx, orSy, orSum, orIn, orParts) {
    if (orK < 1) return;
    orNc = MeasureChans.length;
    orRows = orNc;
    if (orRows < 1) orRows = 1;
    orKeys = NucReadoutKeys();
    orNs = orKeys.length;
    orS = newArray((orK + 1) * orNs);
    for (os = 0; os < orS.length; os++) orS[os] = NaN;
    for (ok = 1; ok <= orK; ok++) {
        selectImage("Nucleus labels");
        run("Select None");
        setThreshold(ok, ok);
        run("Create Selection");
        resetThreshold();
        osType = selectionType();
        if (osType < 0) {
            RegionMismatch++;
            run("Select None");
            continue;
        }
        Roi.copy;
        run("Select None");
        selectImage("Original Image");
        run("Select None");
        Roi.paste;
        //One measurement read for every key: each getValue measures every column again (IJM Book of Laws)
        List.setMeasurements;
        for (osk = 0; osk < orNs; osk++) orS[ok * orNs + osk] = List.getValue(orKeys[osk]);
        List.clear();
        run("Select None");
        osWant = orVox[ok] * CellPxArea;
        osGot = orS[ok * orNs];
        if (abs(osGot - osWant) > 0.000001 * osWant) RegionMismatch++;
    }
    for (ok = 1; ok <= orK; ok++) {
        okArea = orVox[ok] * CellPxArea;
        okShape = "";
        for (oks = 1; oks < orNs; oks++) okShape = okShape + "," + NucManyNumber(orS[ok * orNs + oks]);
        okCx = NaN;
        okCy = NaN;
        if (orVox[ok] > 0) {
            okCx = (orSx[ok] / orVox[ok] + 0.5) * NucManyPw;
            okCy = (orSy[ok] / orVox[ok] + 0.5) * NucManyPh;
        }
        for (oR = 0; oR < orRows; oR++) {
            oCh = 1;
            oBg = 0;
            if (orNc > 0) {
                oCh = MeasureChans[oR];
                oBg = FieldBackgroundFor(oCh, 1);
            }
            oVals = "" + NucManyNumber(okArea) + okShape;
            oVals = oVals + "," + NucManyNumber(okCx) + "," + NucManyNumber(okCy);
            if (orNc > 0) {
                oMean = NaN;
                if (orVox[ok] > 0) oMean = orSum[oR * (orK + 1) + ok] / orVox[ok] - oBg;
                oVals = oVals + "," + NucManyNumber(oMean) + "," + NucManyNumber(orVox[ok] * oMean);
            }
            oVals = oVals + "," + d2s(NucManyCut[ok], 0);
            if (orParts == 3) {
                oFrac = NaN;
                if (orVox[ok] > 0) oFrac = orIn[ok] / orVox[ok];
                oVals = oVals + "," + NucManyNumber(oFrac);
            }
            NucleusFileRow(NucleusPath, CleanName, ok + NucOffset, oCh, NucleusRunMark, oVals);
            NucleusRows++;
        }
    }
}

/* The nucleus results file's readout columns (NucleusFileStart), in the order
 * NucManyNucleusRows writes them: Nuclei's Nucleus_ shape
 * columns (NucReadoutColumns), the centroid, the intensities when a channel
 * is measured, the edge flag, and with a mask Nucleus_Fraction_In_Mask, the
 * share of the nucleus's pixels inside it
 */
function NucManyNucleusColumns() {
    ncShape = NucReadoutColumns();
    ncOut = "";
    for (nc = 0; nc < ncShape.length; nc++) {
        if (ncOut != "") ncOut = ncOut + ",";
        ncOut = ncOut + ncShape[nc];
    }
    ncOut = ncOut + ",Centroid_X_um,Centroid_Y_um";
    if (MeasureChans.length > 0) ncOut = ncOut + ",Nucleus_Mean_Intensity,Nucleus_Integrated_Density";
    ncOut = ncOut + ",QC_Touches_Selection_Edge";
    if (MeasureMask != "") ncOut = ncOut + ",Nucleus_Fraction_In_Mask";
    return ncOut;
}

/* THE NUCLEI NUMBERED THROUGH THE IMAGE, as Many nuclei 3D
 * numbers them (Nuc3ImageOffset): the number the first nucleus of the
 * selection ioName ("<Condition> Selection <n> <image>", CleanName) comes
 * after, which is how many nuclei are already numbered in the same condition
 * and image, and its ioN nuclei counted for the image's next selection
 */
function NucImageOffset(ioName, ioN) {
    ioLab = "" + MakeLabel(1, 1, ioName);
    ioRe = ResultsLabelPattern();
    ioKey = replace(ioLab, ioRe, "$3") + "|" + replace(ioLab, ioRe, "$5");
    for (io = 0; io < NucImageKeys.length; io++) {
        if (NucImageKeys[io] == ioKey) {
            ioOff = NucImageCounts[io];
            NucImageCounts[io] = ioOff + ioN;
            return ioOff;
        }
    }
    NucImageKeys = Array.concat(NucImageKeys, ioKey);
    NucImageCounts = Array.concat(NucImageCounts, ioN);
    return 0;
}

//A value for the nucleus results file: six decimals, as the results file's, NaN as it writes it
function NucManyNumber(nnV) {
    if (isNaN(nnV)) return "NaN";
    nnOut = d2s(nnV, 6);
    return nnOut;
}

/* THE READOUTS THE SHEET OFFERS, in its order and the file's: the selection
 * row's roll-ups per part. For each, NrKey the readout ("#..." a value of this
 * program's, NucManyValue), NrRegions its regions, a letter each, NrSuffix its
 * column, NrId its first column's name, which Repeat analysis keeps it by,
 * NrLabel its row, NrHead the heading above it, NrText its hover, NrOn the
 * boxes ticked at first and NrChan 1 for an intensity readout. Every column is
 * named on its own: in Nuclei, Nucleus_Area_um2 on this row means the nucleus.
 * Region M is the nuclei, R the ratio, and each suffix is the whole column's
 * name: NucReadoutCols, which Nuclei has too, puts a word in front of S, N and
 * C alone. The share and the ratio are offered only with a mask (MeasureMask),
 * so the catalogue is built again once the mask is known: there the part
 * stands for the selection, so the rest of it is the cytoplasm, where in a
 * bare selection of a tissue it would be mostly the space between cells. Many
 * nuclei 3D's catalogue in areas (BuildNuc3ManyReadouts).
 */
function BuildNucManyReadouts() {
    bmUm = fromCharCode(181) + "m";
    bmSq = bmUm + fromCharCode(178);
    NrKey = newArray("#mcount", "#mmeanarea", "#mmedarea", "#mtotarea");
    NrRegions = newArray("M", "M", "M", "M");
    NrSuffix = newArray("Nuclei_Count", "Nuclei_Mean_Area_um2", "Nuclei_Median_Area_um2", "Nuclei_Total_Area_um2");
    NrLabel = newArray("Nuclei count", "Mean nucleus area (" + bmSq + ")", "Median nucleus area (" + bmSq + ")",
        "Total nuclear area (" + bmSq + ")");
    NrHead = newArray("Count and size", "", "", "");
    NrText = newArray(
        "Nuclei_Count: How many nuclei the selection holds. Inside and outside a mask, the nuclei with a pixel there",
        "Nuclei_Mean_Area_um2: How big the nuclei are on average. Each one's whole area in the selection, its pixels times a pixel's area",
        "Nuclei_Median_Area_um2: The typical nucleus's size. The middle of their whole areas, which a few very large nuclei or fragments change less",
        "Nuclei_Total_Area_um2: How much area the nuclei take up. Their pixels in the region times a pixel's area");
    NrOn = newArray("1,0,0", "1,0,0", "0,0,0", "1,0,0");
    NrChan = newArray(0, 0, 0, 0);
    if (MeasureMask != "") {
        NrKey = Array.concat(NrKey, "#mfraction");
        NrRegions = Array.concat(NrRegions, "M");
        NrSuffix = Array.concat(NrSuffix, "Nuclei_Area_Fraction");
        NrLabel = Array.concat(NrLabel, "Nuclear share");
        NrHead = Array.concat(NrHead, "");
        NrText = Array.concat(NrText, "Nuclei_Area_Fraction: How much of the region the nuclei fill, from 0 to 1. Their pixels in it over its pixels. In mask is the share of the mask, such as an organoid's body");
        NrOn = Array.concat(NrOn, "1,0,0");
        NrChan = Array.concat(NrChan, 0);
    }
    NrKey = Array.concat(NrKey, "#mmean");
    NrRegions = Array.concat(NrRegions, "M");
    NrSuffix = Array.concat(NrSuffix, "Nuclei_Mean_Intensity");
    NrLabel = Array.concat(NrLabel, "Mean nuclear intensity");
    NrHead = Array.concat(NrHead, "Intensity, on each channel measured");
    NrText = Array.concat(NrText, "Nuclei_Mean_Intensity: How bright the nuclei are on average. The mean pixel value over every nucleus's pixels in the region");
    NrOn = Array.concat(NrOn, "1,0,0");
    NrChan = Array.concat(NrChan, 1);
    if (MeasureMask != "") {
        NrKey = Array.concat(NrKey, "#mratio");
        NrRegions = Array.concat(NrRegions, "R");
        NrSuffix = Array.concat(NrSuffix, "Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio");
        NrLabel = Array.concat(NrLabel, "Nuclear / cytoplasmic ratio");
        NrHead = Array.concat(NrHead, "");
        NrText = Array.concat(NrText, "Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio: Whether the signal gathers in the nuclei. Their mean divided by the mean of the rest of the region, above 1 when the nuclei are brighter. In mask, the rest is the mask's cytoplasm");
        NrOn = Array.concat(NrOn, "1,0,0");
        NrChan = Array.concat(NrChan, 1);
    }
    NrId = newArray(NrKey.length);
    for (bm = 0; bm < NrKey.length; bm++) {
        bmCols = NucReadoutCols(bm);
        NrId[bm] = bmCols[0];
    }
    ReadTicks = Array.concat(newArray(0), NrOn);
    MeasureThis = newArray(ChannelsDetected);
}

/* One readout's value: readout mvK of the
 * catalogue, part mvP, channel mvC (its index in MeasureChans), the field
 * background mvBg taken off the means. A part with no pixels has a total area
 * of 0 and NaN for every other readout. In a part with pixels: no nucleus
 * counts 0 and totals 0 (zeros for nothing found), and
 * what averages the nuclei, their areas or their pixels, NaN; the ratio NaN
 * when either region is empty or the rest's corrected mean is not above 0.
 */
function NucManyValue(mvK, mvP, mvC, mvBg) {
    mvKey = NrKey[mvK];
    mvS = mvP * 3;
    mvNS = CellRgN[mvS];
    mvNN = CellRgN[mvS + 1];
    mvNR = CellRgN[mvS + 2];
    if (mvKey == "#mtotarea") return mvNN * CellPxArea;
    if (mvNS < 1) return NaN;
    if (mvKey == "#mcount") return CellObj[mvP];
    if (mvKey == "#mmeanarea") return CellShape[mvP * 6];
    if (mvKey == "#mmedarea") return CellShape[mvP * 6 + 1];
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

/* THE NUCLEUS RESULTS FILE (nuclei are the selections of
 * a results file of their own). Many nuclei and Many nuclei 3D, and Puncta
 * count 3D in Many nuclei 3D's mask, write _<Name> Nucleus Results.csv
 * beside the results: a row per nucleus per channel, the results file's
 * identifier columns (TidyResultsCSV) with the nucleus's number in Selection,
 * Object Nucleus, and Selection_Set the mark of the run that numbered the
 * nuclei (FluoroMAP.Mask.Run). Measurement processing reads the nuclei as it
 * reads cells, refuses to pair them with the selections' own results (another
 * Object), and pairs two nucleus files only when they share the mark. A
 * nucleus's number is its label in Many_Nuclei_Mask, numbered through the
 * image. Written a line at a time, as the extra files are (ExtraFileStart).
 */
function NucleusFileName() {
    nfnOut = "_" + MeasureBaseName() + " Nucleus Results.csv";
    return nfnOut;
}

//Starts the file with its header, the readout columns nfsCols after the identifiers, and returns its path
function NucleusFileStart(nfsCols) {
    nfsPath = "" + MeasureFolder() + NucleusFileName();
    nfsPart = PartFileStart(nfsPath, "Condition,Image,Selection,Channel,Measurement,Object,Selection_Set," + nfsCols);
    return nfsPart;
}

/* One row: nucleus nfrNumber of the selection nfrName ("<Condition>
 * Selection <n> <image>", CleanName), on channel nfrChannel, the mark nfrMark,
 * its readout values nfrValues already joined by commas
 */
function NucleusFileRow(nfrPath, nfrName, nfrNumber, nfrChannel, nfrMark, nfrValues) {
    nfrLab = "" + MakeLabel(nfrChannel, 1, nfrName);
    nfrRe = ResultsLabelPattern();
    nfrCond = CsvText(replace(nfrLab, nfrRe, "$3"));
    nfrImage = CsvText(replace(nfrLab, nfrRe, "$5"));
    nfrLine = nfrCond + "," + nfrImage + "," + d2s(nfrNumber, 0) + "," + d2s(nfrChannel, 0) + ",1,Nucleus," + nfrMark + "," + nfrValues;
    WaitUntilWritable(nfrPath);
    File.append(nfrLine, nfrPath);
}

/* The nucleus results file finished (PartFileEnd): its note, or, with no nucleus
 * to write, an earlier run's left as it is and said.
 */
function NucleusFileEnd(nfeRows) {
    nfeDir = MeasureFolder();
    nfeName = NucleusFileName();
    nfeWrote = PartFileEnd(nfeDir + nfeName);
    if (nfeWrote == 0) {
        NucleusFileOlderNote();
        return;
    }
    nfeNote = NucleusFileNote(nfeRows);
    AddCompletionNote(nfeNote);
}

/* An earlier run's nucleus file this run did not write, left alone, since
 * results are never deleted, and said at the end of the run, in the words
 * AddOlderExtraNotes uses for an extra file
 */
function NucleusFileOlderNote() {
    nfoName = NucleusFileName();
    nfoPath = "" + MeasureFolder() + nfoName;
    if (!File.exists(nfoPath)) return;
    nfoWhere = MeasureFolderName();
    AddCompletionNote("The " + nfoName + " in " + nfoWhere + " is from an earlier run, not from this one.");
}

//The end-of-run note for the file, nfnRows rows
function NucleusFileNote(nfnRows) {
    nfnOut = "Also written: " + NucleusFileName() + ", a row per nucleus on each channel measured (" + d2s(nfnRows, 0)
        + " rows). Measurement processing reads it like a file of cells. Load it on its own, because it cannot be combined with the selections' results";
    return nfnOut;
}


// =====================================================================
//                             Settings
// =====================================================================

/* The settings file and the record entry. The Label cannot say which channel
 * the nuclei were found in, how, or what each region is: this file is the only
 * record of those, written on every run, Save masks only's included. Written
 * for a person, in the windows' words: the setup sheet, the segmentation
 * sheet's rows, the readouts sheet, then the finder's fixed settings
 * (NUC_MANY_FIXED), what the regions and the columns mean, the nucleus results
 * file when one was written, the pixel size and the counts. The Measurement
 * record keeps arrays of its own, built below from the same values
 * (guidelines, The Measurement record).
 */
function WriteNucManySettings() {
    //The columns as written
    wmDesc = "";
    for (wn = 0; wn < ColName.length; wn++) {
        if (wmDesc != "") wmDesc = wmDesc + " ";
        wmDesc = wmDesc + ColName[wn];
    }
    if (wmDesc == "") wmDesc = "none";
    wmTime = TimeStamp();
    wmTime = TimeShown(wmTime);
    wmOwn = CellCount - CalibApplied;
    //Recorded either way: "Off" is what says the pixel sizes below are the files' own
    wmGlobal = "Off";
    if (GlobalScaleFound == 1)
        wmGlobal = "On - cleared before the first image was opened";
    //Each readout ticked, by its name, with the parts ticked: "Nuclei count (Total, In mask)"
    wmReads = "";
    wmParts = newArray("Total", "In mask", "Outside mask");
    for (wr = 0; wr < NrKey.length; wr++) {
        wrOn = "";
        for (wrp = 0; wrp < 3; wrp++) {
            wrIs = ReadoutPart(ReadTicks[wr], wrp);
            if (wrIs == 1) {
                if (wrOn != "") wrOn = wrOn + ", ";
                wrOn = wrOn + wmParts[wrp];
            }
        }
        if (wrOn == "") continue;
        if (wmReads != "") wmReads = wmReads + "; ";
        wmReads = wmReads + NrLabel[wr] + " (" + wrOn + ")";
    }
    wmReads = replace(wmReads, fromCharCode(181) + "m", "um");
    wmReads = replace(wmReads, "um" + fromCharCode(178), "um^2");
    if (wmReads == "") wmReads = "None - Save masks only";
    wmChans = "";
    for (wc = 0; wc < MeasureChans.length; wc++) {
        if (wmChans != "") wmChans = wmChans + "; ";
        wmChans = wmChans + "Channel " + d2s(MeasureChans[wc], 0);
    }
    if (wmChans == "") wmChans = "None - no intensity readout ticked";
    wmBg = FieldBackgroundSetting();
    if (IntensityOn != 1) wmBg = "No - no intensity readout ticked";
    wmOnly = "No";
    if (MasksOnly == 1) wmOnly = "Yes - every selection's Many_Nuclei_Mask was saved and nothing was measured";
    wmLabelCh = "the channel measured: one row per selection per channel - the count and size columns the same on each";
    if (MeasureChans.length == 0) wmLabelCh = "1 - a placeholder: no intensity readout was ticked so there is one row per selection";
    wmMask = MaskSetting();
    wmLevelText = d2s(NucManyLevel, ShownPlaces(NucManyLevel, 0));
    wmSplitText = d2s(NucManySplitUm, ShownPlaces(NucManySplitUm, 0)) + " um";
    wmSizeText = d2s(NucManySizeUm2, ShownPlaces(NucManySizeUm2, 0)) + " um^2";
    wmEdgeAnswer = "Keep";
    wmEdgeWords = "Keep - where the selection's outline cuts a nucleus, only the part inside is measured, and the nucleus is flagged. One whose part inside is smaller than the smallest nucleus is left out";
    if (NucManyEdge == 1) {
        wmEdgeAnswer = "Exclude";
        wmEdgeWords = "Exclude - a nucleus the selection's outline cuts is left out of the count and every readout";
    }
    wmBaseAnswer = "Field background";
    if (NucManyBase == 1) wmBaseAnswer = "This selection";
    wmBaseWords = "Field background - each nucleus is outlined at a share of its height above the selection's field background on the nuclear channel, on the landscape's scale, or above the median of the selection's box when it has no field background (counted below)";
    if (NucManyBase == 1) wmBaseWords = "This selection - each nucleus is outlined at a share of its height above the median of the selection's box, on the landscape's scale, whatever the selection's field background is";
    wmNucName = NucleusFileName();

    wmKeys = newArray(
        "Measured in mask",
        "Nuclear channel",
        "Nuclei found by",
        "Nucleus threshold",
        "Nucleus split",
        "Smallest nucleus",
        "Nuclei at the selection's edge",
        "Outlines stand on",
        "Readouts",
        "Measure these channels",
        "Subtract field background",
        "Save masks only",
        "Landscape (fixed)",
        "Blur (fixed)",
        "Opening (fixed)",
        "Local mean (fixed)",
        "Outline height (fixed)",
        "Trim (fixed)",
        "Nuclei clipped to the selection's outline (fixed)",
        "Holes in each nucleus (fixed)",
        "Selection",
        "Nuclei",
        "The rest of the selection",
        "In mask and Outside mask",
        "Many_Nuclei_Mask",
        "Columns written",
        "Nuclei_Count",
        "Nuclei_Mean_Area_um2",
        "Nuclei_Median_Area_um2",
        "Nuclei_Total_Area_um2",
        "Nuclei_Area_Fraction",
        "Nuclei_Mean_Intensity",
        "Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio",
        "A region with no pixels",
        "Region measured (Measurement 1)",
        "Channel column",
        "Pixel size",
        "ImageJ global scale at start",
        "Images recalibrated to that pixel size",
        "Images measured at their own pixel size",
        "Images with a different pixel size",
        "Files found",
        "Selections measured",
        "Selections skipped - no nucleus found",
        "Selections skipped - could not be segmented",
        "Selections skipped - no mask",
        "Selections with no field background on the nuclear channel",
        "Nuclei the outline cut - measured as their part inside",
        "Nuclei the outline cut - left out",
        "Many_Nuclei_Mask files saved",
        "Rows written",
        "Run finished");

    wmVals = newArray(
        wmMask,
        "Channel " + d2s(NUC_CHANNEL, 0),
        "Thresholding - FluoroMAP's nucleus finder (Image processing's) on each selection's box with the settings below",
        wmLevelText + " - how much brighter than the mean of its surroundings a nucleus must be to be found, on the nucleus finder's scale of 2 x the square root of the intensity",
        wmSplitText + " - how much thicker a nucleus's middle must be than the neck it shares with a neighbor (as distance from the edge) for the two to be split. 0 is off",
        wmSizeText + " - the smallest object kept as a nucleus: its pixels times the selection's own pixel area. The opening and the trim scale with its radius",
        wmEdgeWords,
        wmBaseWords,
        wmReads,
        wmChans,
        wmBg,
        wmOnly,
        "the nuclear channel over the selection's whole box, changed to 2 x its square root, which roughly equalizes the noise, as in Image processing's nucleus finder",
        d2s(NUC_MANY_FIXED[0], 2) + " um Gaussian sigma - made pixels from each selection's own pixel",
        d2s(NUC_MANY_FIXED[1], 2) + " x the smallest nucleus's radius. A minimum filter then a maximum filter, so anything bright but narrower than the disc is brought down to its surroundings",
        "the landscape blurred as wide as the selection's box (a Detail size of " + d2s(NUC_MANY_FIXED[3], 0) + " box width as OpenCV's sigma). Nucleus threshold is counted above it",
        d2s(NUC_MANY_FIXED[4], 2) + " - each nucleus is outlined at this share of its own height above the background. Image processing measures the share on each image instead",
        d2s(NUC_MANY_FIXED[2], 2) + " x the smallest nucleus's radius. A dimmer lobe joined by a narrower neck is cut off and left out",
        "Yes - the finder runs on the selection's whole box and its nuclei are then clipped to the outline. A nucleus's pixels outside the outline are not measured",
        "Filled - the finder fills each nucleus's enclosed holes",
        "each selection stands for an organoid, a tissue region or a field of cells. Every nucleus in it is found and measured, and each readout takes its nuclei together",
        "every nucleus at or above the smallest nucleus that Image processing's nucleus finder found on the nuclear channel in the selection's box, kept inside its outline. They are numbered in raster order of each one's first pixel in the box, after the nuclei of the same image's selections measured before it, so no two nuclei of an image share a number",
        "the selection without its nuclei. It stands for the cytoplasm only in a mask, so the ratio is offered only there",
        "Each readout is measured again inside the selection's saved mask and outside it, both within the selection. A nucleus counts in each part it has a pixel in, with its whole area in the mean and median area and its pixels there in the total and the share. The mask was saved by another measurement and is used only here",
        "the nuclei as measured, each labeled with its number in the nucleus results file. Saved for every selection with a nucleus in Masks/Many_Nuclei_Mask, whichever mask the run measured in, with the nuclear channel as its channel. It is marked as holding many objects, so a measurement in it offers Per object, and with this run's mark " + NucleusRunMark + ", so the nucleus results files made in it can be paired",
        wmDesc,
        "the nuclei in the selection, or for a part of it, the ones with a pixel there",
        "the mean of those nuclei's whole areas in square microns: each one's pixels in the selection times the pixel's area",
        "the middle of the same whole areas",
        "the nuclei's pixels in the region times the pixel's area",
        "the nuclei's pixels in the region divided by the region's. Offered only with a mask",
        "the mean intensity of the measured channel over every nucleus's pixels in the region minus the field background when Subtract field background is Yes",
        "Nuclei_Mean_Intensity divided by the mean over the rest of the region, both corrected for the field background when Subtract field background is Yes. NaN when either is empty or the rest's corrected mean is not above 0. Offered only with a mask",
        "a part of the selection with no pixels has a total area of 0 and NaN for every other readout. A part with no nucleus has a count, total area and share of 0, and NaN for its mean and median area and every intensity",
        "every column's first word says what it measures: Nuclei for the nuclei taken together",
        wmLabelCh,
        d2s(PixelSizeUm, 6) + " um/px",
        wmGlobal,
        d2s(CalibApplied, 0),
        d2s(wmOwn, 0),
        d2s(CalibDiffer, 0),
        d2s(PathList.length, 0),
        d2s(Measured, 0),
        d2s(SkipZero, 0),
        d2s(SkipNoRegion, 0),
        d2s(NoMask, 0),
        d2s(NucManyNoBgN, 0),
        d2s(NucManyCutN, 0),
        d2s(NucManyLeftN, 0),
        d2s(MasksSaved, 0),
        d2s(RowsWritten, 0),
        wmTime);
    /* UNDER CELLPOSE the finder's rows say nothing of this run and are left
     * out. Cellpose's own rows follow Nuclear channel
     * (NucCpSettingsPairs), and the rows that name the finder name Cellpose
     */
    if (NucManyMethod != "Thresholding") {
        wmDrop = newArray("Nuclei found by", "Nucleus threshold", "Nucleus split", "Outlines stand on", "Landscape (fixed)", "Blur (fixed)",
            "Opening (fixed)", "Local mean (fixed)", "Outline height (fixed)", "Trim (fixed)", "Holes in each nucleus (fixed)");
        wmModel = CellposeLabel(NucManyMethod);
        wmCp = NucCpSettingsPairs();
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
            if (wmK == "Smallest nucleus") wmV = wmSizeText + " - the smallest object kept as a nucleus: its pixels over the selection's box times the selection's own pixel area. Smaller ones " + wmModel + " found are dropped";
            if (wmK == "Nuclei clipped to the selection's outline (fixed)") wmV = "Yes - " + wmModel + " runs on the selection's whole box and its nuclei are then clipped to the outline. A nucleus's pixels outside the outline are not measured";
            if (wmK == "Nuclei") wmV = "every nucleus at or above the smallest nucleus that " + wmModel + " found on the nuclear channel in the selection's box, kept inside its outline. They are numbered in Cellpose's own order, after the nuclei of the same image's selections measured before it, so no two nuclei of an image share a number";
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
    //The nucleus results file, when one was written: what a row is, and how many there are
    if (NucleusPath != "") {
        wmKeys = Array.concat(wmKeys, wmNucName);
        wmVals = Array.concat(wmVals, "a row per nucleus per channel measured, which Measurement processing reads like a file of cells. Selection is the nucleus's number in the image (its label in Many_Nuclei_Mask), Object is Nucleus and Selection_Set is this run's mark " + NucleusRunMark + ". It has its area in square microns and the same shape columns as Nuclei, from ImageJ's measurements of its outline. Centroid_X_um and Centroid_Y_um are in microns within the selection's box. On each channel it has its mean intensity and integrated density over its own pixels, minus the field background when it is subtracted. QC_Touches_Selection_Edge is 1 when the selection's outline cut it. With a mask, Nucleus_Fraction_In_Mask is the share of its pixels inside the mask. It cannot be combined with the selections' results");
        wmKeys = Array.concat(wmKeys, "Nucleus rows written");
        wmVals = Array.concat(wmVals, d2s(NucleusRows, 0));
    }
    wmName = MeasureSettingsName();
    WriteSettingsCSV(wmName, wmKeys, wmVals);

    /* The record's own values: what the operator set, in the order the windows
     * ask it, then the selections measured and each skip that is not 0, "" for
     * none, which WriteMeasurementEntry leaves out. The fourth argument is what
     * a later analysis repeats this run from.
     */
    wmRecPx = "";
    if (PixelSizeTyped == 1) {
        wmRecPlaces = ShownPlaces(PixelSizeUm, 4);
        wmRecPx = d2s(PixelSizeUm, wmRecPlaces) + " um/px";
    }
    wmRecReads = "";
    wmRecChans = "";
    wmRecBg = "";
    wmRecOnly = "";
    if (MasksOnly == 1) {
        wmRecOnly = "Yes";
    } else {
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
        wmRecReads = replace(wmRecReads, "um" + fromCharCode(178), "um^2");
        //Each readout by its name alone: its unit is its column's, and a bracket left is its parts
        wmRecReads = replace(wmRecReads, " \\((?!Total|In mask|Outside mask)[^()]*\\)", "");
        if (IntensityOn == 1) {
            wmRecChans = wmChans;
            wmRecBg = FieldBackgroundRecord();
        }
    }
    //A user function's string goes into newArray only through a variable (rulebook: restriction 2)
    wmRecMask = MaskRecord();
    wmRecZero = RecordIfAny(SkipZero);
    wmRecNone = RecordIfAny(SkipNoRegion);
    wmRecNoMask = RecordIfAny(NoMask);
    //Under Cellpose what found the nuclei, its size and its time, and none of the finder's settings
    wmRecMethod = "Thresholding";
    wmRecCpSize = "";
    wmRecCpTime = "";
    wmRecLevel = wmLevelText;
    wmRecSplit = wmSplitText;
    wmRecBase = wmBaseAnswer;
    if (NucManyMethod != "Thresholding") {
        wmRecMethod = CellposeLabel(NucManyMethod);
        wmRecCpSize = NucCpSizeWords();
        if (NucCpTimes[8] > 0) wmRecCpTime = NucCpTimePart(5);
        wmRecLevel = "";
        wmRecSplit = "";
        wmRecBase = "";
    }
    wmRecKeys = newArray(
        "Measured in mask",
        "Nuclear channel",
        "Pixel size",
        "Nuclei found by",
        "Nucleus size given to Cellpose",
        "Time to segment",
        "Nucleus threshold",
        "Nucleus split",
        "Smallest nucleus",
        "Nuclei at the selection's edge",
        "Outlines stand on",
        "Readouts",
        "Measure these channels",
        "Subtract field background",
        "Save masks only",
        "Selections measured",
        "Selections skipped - no nucleus found",
        "Selections skipped - could not be segmented",
        "Selections skipped - no mask");
    wmRecVals = newArray(
        wmRecMask,
        "Channel " + d2s(NUC_CHANNEL, 0),
        wmRecPx,
        wmRecMethod,
        wmRecCpSize,
        wmRecCpTime,
        wmRecLevel,
        wmRecSplit,
        wmSizeText,
        wmEdgeAnswer,
        wmRecBase,
        wmRecReads,
        wmRecChans,
        wmRecBg,
        wmRecOnly,
        d2s(Measured, 0),
        wmRecZero,
        wmRecNone,
        wmRecNoMask);
    wmRepeat = NucManyRepeatSettings();
    WriteMeasurementEntry("Many nuclei", wmRecKeys, wmRecVals, wmRepeat);
}


// =====================================================================
//                          Repeat analysis
// =====================================================================
/* Repeat analysis runs this program again on another experiment, unattended,
 * with the answers this run was given: the pair below, as in Intensity. One
 * writes them raw for the Measurement record's entry (gathered into Repeat
 * analysis settings/Measurement settings.txt), one reads them back into the
 * globals the windows set, so a repeat shows none of them, nor the reference
 * selection. The settings CSV and the record are untouched.
 *
 * Apply settings only puts the same file in this experiment, and the windows
 * open on its values, free to change (NucManyAppliedDefaults). Nothing there
 * stops the run: a value this run cannot offer opens at the window's own
 * default instead.
 */

/* Every key under ManyNuclei., each value as the run applied it: the nuclear
 * channel by its original number; every readout as its first column and its
 * three boxes, "Nuclei_Count:1,1,0", joined by ";"; the channels measured by
 * their original numbers joined by ";" ("" for none); the field background box
 * and Save masks only as 1 or 0; the mask it measured in, "<folder>|<mask>" or
 * "" (the block's MaskRepeatValue); the pixel size only when the operator typed
 * it (PixelSizeTyped), since a size the selections state in microns is theirs;
 * the preview window's settings, unrounded; the method, and under Cellpose
 * the run's size decision.
 */
function NucManyRepeatSettings() {
    nmrOut = "ManyNuclei.NuclearChannel=" + d2s(NUC_CHANNEL, 0) + "\n";
    nmrReads = "";
    for (nmr = 0; nmr < NrId.length; nmr++) {
        if (nmrReads != "") nmrReads = nmrReads + ";";
        nmrReads = nmrReads + NrId[nmr] + ":" + ReadTicks[nmr];
    }
    nmrOut = nmrOut + "ManyNuclei.Readouts=" + nmrReads + "\n";
    nmrChans = NuclearMorphologyRepeatRawChannels(MeasureThis);
    if (IntensityOn != 1) nmrChans = "";
    nmrOut = nmrOut + "ManyNuclei.Channels=" + nmrChans + "\n";
    nmrOut = nmrOut + "ManyNuclei.SubtractFieldBackground=" + d2s(SubtractFieldBackground, 0) + "\n";
    nmrOut = nmrOut + "ManyNuclei.MasksOnly=" + d2s(MasksOnly, 0) + "\n";
    nmrMask = MaskRepeatValue();
    nmrOut = nmrOut + "ManyNuclei.Mask=" + nmrMask + "\n";
    if (PixelSizeTyped == 1) {
        nmrPx = NuclearMorphologyRepeatRawNumber(PixelSizeUm);
        nmrOut = nmrOut + "ManyNuclei.PixelSizeUm=" + nmrPx + "\n";
    }
    nmrOut = nmrOut + "ManyNuclei.NucleusThreshold=" + NuclearMorphologyRepeatRawNumber(NucManyLevel) + "\n";
    nmrOut = nmrOut + "ManyNuclei.SplitUm=" + NuclearMorphologyRepeatRawNumber(NucManySplitUm) + "\n";
    nmrOut = nmrOut + "ManyNuclei.SmallestNucleusUm2=" + NuclearMorphologyRepeatRawNumber(NucManySizeUm2) + "\n";
    nmrOut = nmrOut + "ManyNuclei.ExcludeAtSelectionEdge=" + d2s(NucManyEdge, 0) + "\n";
    nmrOut = nmrOut + "ManyNuclei.OutlineBase=" + d2s(NucManyBase, 0) + "\n";
    //The method, and under Cellpose the run's one size decision, which a repeat keeps (NucCpDecide)
    nmrOut = nmrOut + "ManyNuclei.ManyMethod=" + NucManyMethod + "\n";
    if (NucManyMethod != "Thresholding") {
        nmrOut = nmrOut + "ManyNuclei.ManyCellposeDiameter=" + d2s(NucCpSize[0], 4) + "\n";
        nmrOut = nmrOut + "ManyNuclei.ManyCellposeMeasured=" + d2s(NucCpSize[1], 4) + "\n";
        nmrOut = nmrOut + "ManyNuclei.ManyCellposeImagesSized=" + d2s(NucCpSize[2], 0) + "\n";
        nmrOut = nmrOut + "ManyNuclei.ManyCellposeSizePixelUm=" + d2s(NucCpSize[4], 9) + "\n";
    }
    return nmrOut;
}

/* ManyNuclei.Readouts read back against this run's readouts (NrId): one
 * "1,0,1" per readout. A column this program does not offer stops the run,
 * naming it; lenient (nrrLenient 1, for a window that opens on them), it is
 * left out instead. The mask parts are kept: the caller drops them with no
 * mask.
 */
function NucManyReadReadouts(nrrText, nrrLenient) {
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
            exit("Repeat analysis stopped in Many nuclei.\n \n"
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

//1 when any intensity readout of ticks ntiTicks has a box ticked
function NucTicksIntensity(ntiTicks) {
    for (nti = 0; nti < ntiTicks.length; nti++) {
        if (NrChan[nti] != 1) continue;
        ntiOn = ReadoutPart(ntiTicks[nti], 0) + ReadoutPart(ntiTicks[nti], 1) + ReadoutPart(ntiTicks[nti], 2);
        if (ntiOn > 0) return 1;
    }
    return 0;
}

/* 1 once the analysis being repeated has answered every window: NUC_CHANNEL,
 * the mask (MaskRepeatApply), ReadTicks, MeasureThis, SubtractFieldBackground
 * and MasksOnly, and the preview window's settings, as the windows would
 * set them. 0 when no repeat runs or that analysis did not run Many nuclei, and
 * the windows ask as ever. A nuclear channel or a channel measured that these
 * selections do not carry stops the run, by name
 * (NuclearMorphologyRepeatReadChannels), and so does a mask no longer saved, a
 * readout the sheet does not offer, and intensity readouts with no channel. The
 * pixel size is not read here: NucManyPixelSize answers ResolvePixelSize's
 * prompt where it is asked.
 */
function NucManyRepeatApply() {
    nmaLines = RepeatSettingsLines("Measurement settings.txt");
    nmaChan = GetStoredParameter(nmaLines, "ManyNuclei.NuclearChannel");
    if (nmaChan == "") return 0;
    nmaFlags = NuclearMorphologyRepeatReadChannels(nmaChan, "Many nuclei", 0);
    nmaCount = 0;
    for (nma = 0; nma < nmaFlags.length; nma++) {
        if (nmaFlags[nma] == 1) {
            NUC_CHANNEL = nma + 1;
            nmaCount++;
        }
    }
    if (nmaCount != 1) {
        close("*");
        exit("Repeat analysis stopped in Many nuclei.\n \n"
            + "The analysis being repeated lists its nuclear channel as \"" + nmaChan + "\".\n"
            + "The nuclei are found in one channel.");
    }
    /* The mask first: the readouts' mask boxes count only with one. Save
     * masks only measures in no mask, so a repeat of it looks for none, and
     * never stops for one that is not saved here
     */
    MasksOnly = NucRepeatReadFlag(nmaLines, "ManyNuclei.MasksOnly");
    nmaMask = GetStoredParameter(nmaLines, "ManyNuclei.Mask");
    if (MasksOnly == 1) nmaMask = "";
    MaskRepeatApply(nmaMask);
    //The catalogue follows the mask
    BuildNucManyReadouts();
    nmaReads = GetStoredParameter(nmaLines, "ManyNuclei.Readouts");
    ReadTicks = NucManyReadReadouts(nmaReads, 0);
    if (MeasureMask == "") {
        for (nmm = 0; nmm < ReadTicks.length; nmm++) {
            nmmA = ReadoutPart(ReadTicks[nmm], 0);
            ReadTicks[nmm] = d2s(nmmA, 0) + ",0,0";
        }
    }
    nmaFlag = NucRepeatReadFlag(nmaLines, "ManyNuclei.SubtractFieldBackground");
    SubtractFieldBackground = 0;
    if (RunHasBackground == 1) SubtractFieldBackground = nmaFlag;
    //The channels measured: none for an analysis that measured no intensity
    MeasureThis = newArray(ChannelsDetected);
    nmaChans = GetStoredParameter(nmaLines, "ManyNuclei.Channels");
    if (nmaChans != "") MeasureThis = NuclearMorphologyRepeatReadChannels(nmaChans, "Many nuclei", 0);
    nmaIntensity = NucTicksIntensity(ReadTicks);
    nmaChosen = 0;
    for (nmm = 0; nmm < MeasureThis.length; nmm++) {
        if (MeasureThis[nmm] == 1) nmaChosen++;
    }
    if (MasksOnly == 0) {
        nmaCount = ReadoutCount(ReadTicks);
        if (nmaCount == 0) {
            close("*");
            exit("Repeat analysis stopped in Many nuclei.\n \n"
                + "The analysis being repeated ticked no readout this program measures.");
        }
        if (nmaIntensity == 1) {
            if (nmaChosen == 0) {
                close("*");
                exit("Repeat analysis stopped in Many nuclei.\n \n"
                    + "The analysis being repeated ticked intensity readouts and lists\n"
                    + "no channel to measure them on.");
            }
        }
    }
    if (nmaIntensity == 0) SubtractFieldBackground = 0;
    NucManyLevel = NuclearMorphologyRepeatReadNumber(nmaLines, "ManyNuclei.NucleusThreshold");
    NucManySplitUm = NuclearMorphologyRepeatReadNumber(nmaLines, "ManyNuclei.SplitUm");
    NucManySizeUm2 = NuclearMorphologyRepeatReadNumber(nmaLines, "ManyNuclei.SmallestNucleusUm2");
    if (NucManySplitUm < 0) NucManySplitUm = 0;
    if (NucManySizeUm2 < 0) NucManySizeUm2 = 0;
    NucManyEdge = NucRepeatReadFlag(nmaLines, "ManyNuclei.ExcludeAtSelectionEdge");
    NucManyBase = NucRepeatReadFlag(nmaLines, "ManyNuclei.OutlineBase");
    //Under Cellpose (NucMethodChoice read the method) the run's size decision, kept as the analysis made it
    if (NucManyMethod != "Thresholding") NucCpRepeatSize(nmaLines, "ManyNuclei.");
    return 1;
}

/* ResolvePixelSize on the selection open now, and whether the operator typed
 * the value, PixelSizeTyped, which NucManyRepeatSettings keeps. In a
 * repeat the prompt is answered from ManyNuclei.PixelSizeUm: a selection
 * stating its size in microns is still taken at its own, and one with no
 * micron calibration and no stored size stops the run. Otherwise the prompt
 * opens at an applied typed size where there is one
 * (NuclearMorphologyAskPixelSize).
 */
function NucManyPixelSize() {
    getPixelSize(npsUnit, npsW, npsH);
    npsOwn = IsMicronUnit(npsUnit);
    PixelSizeTyped = 0;
    if (npsOwn) {
        ResolvePixelSize();
        return;
    }
    PixelSizeTyped = 1;
    npsLines = RepeatSettingsLines("Measurement settings.txt");
    npsRan = GetStoredParameter(npsLines, "ManyNuclei.NuclearChannel");
    if (npsRan == "") {
        NuclearMorphologyAskPixelSize();
        return;
    }
    npsText = GetStoredParameter(npsLines, "ManyNuclei.PixelSizeUm");
    npsSize = parseFloat(npsText);
    npsOk = 0;
    if (npsSize > 0) npsOk = 1;
    if (npsOk == 0) {
        close("*");
        exit("Repeat analysis stopped in Many nuclei.\n \n"
            + "These selections have no pixel size in microns. The selections in the\n"
            + "analysis being repeated had one, so there is no typed size to use.\n \n"
            + "Run Many nuclei on its own and type the pixel size.");
    }
    PixelSizeUm = npsSize;
}

/* The windows' defaults from the settings Repeat analysis applied to this
 * experiment (AppliedSettingsLines), when the analysis they came from ran Many
 * nuclei: the setup sheet proposes its nuclear channel, the preview window
 * opens on its settings, the readouts sheet on its boxes, its channels and its
 * field background box (AppliedReads, AppliedChans, AppliedBackground, with
 * AppliedOn 1), and the pixel size prompt at its typed size. The mask boxes are
 * kept only when this run has a mask: the mask itself is asked, as ever. The
 * setup sheet carries AppliedNote's line. A nuclear channel these selections do
 * not carry, or a list of more than one, a readout or channel the sheets do not
 * offer, and a number that does not read are each dropped silently, and that
 * field opens at its own default: the operator is looking at the window, so
 * nothing here stops the run. With no file, or none of this program's keys in
 * it, every default stays the window's own.
 */
function NucManyAppliedDefaults() {
    AppliedOn = 0;
    AppliedReads = newArray(0);
    AppliedChans = newArray(ChannelsDetected);
    AppliedBackground = 1;
    nadLines = AppliedSettingsLines();
    nadChan = GetStoredParameter(nadLines, "ManyNuclei.NuclearChannel");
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
    //The readouts sheet's boxes: the readouts this catalogue offers, else its own defaults
    nadReads = GetStoredParameter(nadLines, "ManyNuclei.Readouts");
    if (nadReads != "") AppliedReads = NucManyReadReadouts(nadReads, 1);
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
    nadText = GetStoredParameter(nadLines, "ManyNuclei.Channels");
    nadTextChans = nadText;
    if (nadText != "") {
        AppliedChans = NuclearMorphologyRepeatReadChannels(nadText, "Many nuclei", 1);
        AppliedOn = 1;
    }
    nadText = GetStoredParameter(nadLines, "ManyNuclei.SubtractFieldBackground");
    //With no channel measured the 0 is no answer: the background box was not shown
    if (nadTextChans == "") nadText = "";
    if (nadText == "0") AppliedBackground = 0;
    if (nadText == "0") AppliedOn = 1;
    if (nadText == "1") AppliedOn = 1;
    nadText = GetStoredParameter(nadLines, "ManyNuclei.PixelSizeUm");
    nadV = parseFloat(nadText);
    if (nadV > 0) AppliedPixelSize = nadV;
    //The preview window's settings, each where it reads
    nadV = parseFloat(GetStoredParameter(nadLines, "ManyNuclei.NucleusThreshold"));
    if (nadV > 0) NucManyLevel = nadV;
    nadV = parseFloat(GetStoredParameter(nadLines, "ManyNuclei.SplitUm"));
    if (nadV >= 0) NucManySplitUm = nadV;
    nadV = parseFloat(GetStoredParameter(nadLines, "ManyNuclei.SmallestNucleusUm2"));
    if (nadV >= 0) NucManySizeUm2 = nadV;
    nadText = GetStoredParameter(nadLines, "ManyNuclei.ExcludeAtSelectionEdge");
    if (nadText == "1") NucManyEdge = 1;
    nadText = GetStoredParameter(nadLines, "ManyNuclei.OutlineBase");
    if (nadText == "1") NucManyBase = 1;
    AppliedNoteLine = AppliedNote(nadLines);
}

/* ResolvePixelSize's prompt (AskPixelSize), opened at the applied typed size
 * (AppliedPixelSize). With none it is ResolvePixelSize itself, at its own 0.1.
 */
function NuclearMorphologyAskPixelSize() {
    if (AppliedPixelSize <= 0) {
        ResolvePixelSize();
        return;
    }
    if (PixelSizeUm > 0) return;
    PixelSizeUm = AskPixelSize(AppliedPixelSize, "");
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
 * that opens on the list, NucManyAppliedDefaults), such a channel,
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

// ---- this macro ----
var NUC_CHANNEL = 1
/* The readouts, one entry per readout in the sheet's order and the file's
 * (BuildNucManyReadouts, where each is described). ReadTicks is what the readouts
 * sheet answered, one "1,0,1" per readout (Total, In mask, Outside mask), set
 * by NucManyReadoutsDialog or NucManyRepeatApply.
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
 * (MeasureChans, BuildNucColumns: none when no intensity readout is ticked).
 * ActiveChannels is how many, IntensityOn 1 when an intensity readout is ticked
 */
var MeasureThis
var MeasureChans
var ActiveChannels = 0
var IntensityOn = 0
//1 when the readouts sheet's Save masks only was pressed: masks, settings, no results
var MasksOnly = 0
//The columns, built once (BuildNucColumns): the name, the readout, the region's letter, the part
var ColName
var ColRead
var ColRegion
var ColPart
/* One selection's regions (NucManyMeasureParts): CellRgN[part * 3 + region]
 * the pixels (region 0 the selection, 1 its nuclei, 2 the rest of it),
 * CellRgMean the raw mean on each channel measured, CellShape[part * 6] and
 * + 1 the mean and median of the nuclei's whole areas, CellObj[part] the
 * nuclei reaching it, and CellPxArea a pixel's area
 */
var CellRgN
var CellRgMean
var CellShape
var CellObj
var CellPxArea = 0
//The counts the completion notes and the settings carry
var NoMask = 0
var MaskSkipNames = ""
var MasksSaved = 0
var MasksUnsaved = 0
//Earlier runs' masks deleted where this run saves none (DropOldMask)
var MasksDropped = 0
var RegionMismatch = 0
//1 when the operator typed PixelSizeUm, 0 when the selection stated it
//(NucManyPixelSize). Only a typed size goes into the repeat settings
var PixelSizeTyped = 0
//1 when NucManyRepeatApply answered every window (Repeat analysis)
var RepeatRun = 0
//What the setup sheet, the readouts sheet and the pixel size prompt open on:
//their own defaults, or the settings Repeat analysis applied to this
//experiment (NucManyAppliedDefaults), which sets the segmentation
//sheet's values below itself. AppliedNucChannel 0 is the first channel the
//selections carry; AppliedOn 0 the readouts sheet's own boxes, channels and field
//background, 1 AppliedReads (one "1,0,1" per readout, none for its own
//boxes), AppliedChans (indexed by channel number minus one) and
//AppliedBackground; AppliedPixelSize 0 the prompt's own, AppliedNoteLine ""
//no line
var AppliedNucChannel = 0
var AppliedOn = 0
var AppliedReads = newArray(0);
var AppliedChans
var AppliedBackground = 1
var AppliedPixelSize = 0
var AppliedNoteLine = ""
//A harness's answers to the setup sheet, the preview window and the readouts sheet; "" for the operator
var NucManySetupScripted = ""
var NucManySegmentationScripted = ""
var NucManyReadoutsScripted = ""

/* The preview's marks: the nuclei filled opaque magenta, as the Smart settings
 * window fills them, and the selection's edge yellow, as Nuclei has them: far
 * apart, and neither in the gray nuclear channel beneath them.
 */
var NucFillColor = "magenta"
var CellOutlineColor = "yellow"

//The preview window's settings: Nucleus threshold, as Image processing's
//nucleus step starts it (SP_NUC_CONTRAST_START), Nucleus split in um, Many
//nuclei 3D's default, Smallest nucleus in um2, Image processing's
//(SP_NUCREG_MIN_UM2), Leave out nuclei cut by the selection's edge, 0 or 1, and
//Use the selection's own background, 0 the field background and 1 its box's
//median
var NucManyLevel = 8
var NucManySplitUm = 0.5
var NucManySizeUm2 = 30
var NucManyEdge = 0
var NucManyBase = 0
/* The finder's fixed settings, Image processing's nucleus finder's
 * (SplitNucBlurUm, SplitNucOpen, SplitNucTrim, NF_DETAIL_WIDTHS,
 * NF_OUTLINE_MEASURED): the blur in um, the opening and the trim as shares
 * of the smallest nucleus's radius, the local mean's Detail size in box
 * widths, and the outline height as a share of each nucleus's own height,
 * fixed at 0.5 where Image processing measures it on each image.
 * Measured, it read 0.66 to 0.93 on an
 * embryo's packed planes and lost their nuclei, and 0.34 to 0.46 on BBBC039,
 * where 0.5 scores the same
 */
var NUC_MANY_FIXED = newArray(0.5, 0.5, 0.7, 1, 0.5);
//One selection's nuclei (NucManyPipeline): which the outline cut, how many it left out, 1 when the outlines stood on the box's median, the pixel
var NucManyCut = newArray(1);
var NucManyLeftHere = 0
var NucManyNoBg = 0
var NucManyPw = 1
var NucManyPh = 1
//The frame of the field background stamp the outlines stand on (NucManyPipeline): 1 here, a selection being one frame
var NucManyFrame = 1
//Each nucleus's pixels, x and y sums, raw sums a channel and pixels in the mask (NucManyMeasureParts), for its rows
var NucManyVox = newArray(1);
var NucManySx = newArray(1);
var NucManySy = newArray(1);
var NucManySum = newArray(1);
var NucManyIn = newArray(1);
//The run's tallies, and the selections that had no field background on the nuclear channel
var NucManyCutN = 0
var NucManyLeftN = 0
var NucManyNoBgN = 0
var NucManyNoBgNames = ""
/* CELLPOSE (NucMethodChoice): the method,
 * Thresholding, sam or cyto3; the worker's start answer, for the record; the
 * run's one size decision (NucCpDecide): the diameter given to Cellpose in
 * px (0, Cellpose-SAM's own scale), the median measured, the selections it
 * was measured on and 1 once decided; the record's times (NucCpTimes): the
 * start in ms, then the size pass's and the measurement pass's wall time in
 * ms, network s, building s and calls; the kept labels' key and file
 * (NucCpLabels); the frame a kept label set is of, 0 here (Many nuclei T's); the
 * pass: 1 while it runs, its start and its last selection's start, in ms
 */
var NucManyMethod = "Thresholding"
var NucCpStarted = ""
//The helper's device answer as the worker stopped (NucCpEnd), for the settings file
var NucCpDevice = ""
var NucCpSize = newArray(0, 0, 0, 0, 0);
var NucCpTimes = newArray(0, 0, 0, 0, 0, 0, 0, 0, 0);
var NucCpKept = newArray("", "");
var NucCpFrame = 0
var NucCpPass = newArray(0, 0, 0);
//What one Cellpose call segments, in the record's words: a selection here, a frame in Many nuclei T
var NucCpUnit = newArray("selection", "selections");
//The pass's two Log lines as NucCpProgress last printed them, for Many nuclei T's frame line under them
var NucCpShown = newArray("", "");
//Image processing's (CellposeSample): selections sized, and Cellpose-SAM's rescale past the first to the second
var CELLPOSE_SIZE_IMAGES = 10;
var CELLPOSE_RESCALE_OVER_PX = 90;
var CELLPOSE_RESCALE_TO_PX = 60;
//The nucleus results file and the run's mark (NucleusFileStart, NucleusMarkNow), and the nuclei numbered through each image (NucImageOffset)
var NucleusPath = ""
var NucleusRows = 0
var NucleusRunMark = ""
var NucOffset = 0
var NucImageKeys = newArray(0);
var NucImageCounts = newArray(0);
var NucObjects = 0
//Initialised to "" for the same reason CompletionNotes is: a bare var reads as
//the number 0, and this one is compared against a string.
var NucFailReason = ""

var RowLabels
var RowValues

var CellCount
var RowsWritten
var Measured
var SkipNoRegion = 0
var SkipZero = 0
var SkipTotal = 0
var SkipNames = ""

//Set once by ClearGlobalCalibration, before the measurement loop's counters are
//zeroed. Not reset there - see the note at that block.
var GlobalScaleFound = 0
var CalibApplied = 0
var CalibDiffer = 0
var CalibDifferName = ""

//The program's name, which its folder and files are named from (the
//measurement block's MeasureFolderName): _Measurement - Many nuclei, _Many nuclei Results.csv
var MeasureName = "Many nuclei";
//The mask the run measures in and its folder, "" for none (the block's AskMaskUse)
var MeasureMask = ""
var MeasureMaskFrom = ""
//1 when ZIPs open through the compiled ZIP opener, 0 when through open(), -1 until
//the block's OpenZipPlain reads which once a run (ZipOpenerFound)
var ZipOpenerOn = -1;

// ============================================================================
//  Smart settings (the block's hooks)
// ============================================================================
/* The Smart settings block, below, runs the search; these give it the nucleus
 * finder and two of the preview window's settings, Nucleus threshold and Nucleus
 * split. The contract is in the block's head.
 *
 * THE SCREEN IS PUNCTA COUNT'S BENCH (the block's GdBench): two selections
 * judged together, a row each, a column per setting, in one window kept up for
 * the whole search, with Puncta count's marks and captions: a mark up or down
 * asks for more nuclei or fewer, and a caption gives the count and how many
 * there are in 100 square microns. What is this program's own (NmSearchOptions):
 *   blind     both rows are drawn at random from the whole experiment
 *             (NmPickOther), New selection draws another, and no screen names a
 *             selection, its folder or a setting. Only Puncta count may be
 *             tuned on a chosen folder
 *   objects   a button fills each nucleus in a color of its own, which shows
 *             two left whole and one cut in two
 *   counts apart   two outlines a pixel line apart are never folded into one
 *             column when their counts differ (the block's GdSameStrips): that
 *             line is the split
 * A column fills the nuclei as the pass measures them (NucManyPipeline), at the
 * preview window's Smallest nucleus, edge rule and background, a line left open
 * where two touch (NmMaskOf).
 *
 * WHAT IS SEARCHED
 *   0 Nucleus threshold   NM_LEVEL_LO to NM_LEVEL_HI. Raising it drops dim
 *                         nuclei and haze, and parts some that had merged
 *   1 Nucleus split       from half a pixel to most of a nucleus's radius
 *                         (GuidedDefine). Raising it cuts less
 *   Smallest nucleus is not searched: it decides what a nucleus is, and is a
 *   field on the preview window the search ends on
 *
 * A ROUND TESTS ONLY WHAT THE WINDOW SHOWS AT ONCE (the block's GdBenchFit),
 * the current settings among them.
 *
 * The images are hidden, one selection's at a time (NmUse), and GuidedRelease
 * closes them, the selection included. Asked from the setup sheet (Smart
 * settings, NucManySmart) or the preview window's Smart settings button, at the
 * top of the preview's pass (NucManyVisualizationLoop). It ends on the preview
 * at the settings accepted. No journal is offered back: the search's journal
 * goes when the preview is left (GdJournalDelete).
 */
//1 when the setup sheet chose Smart settings
var NucManySmart = 0
//Nucleus threshold's range and where it starts unset (SP_NUC_CONTRAST_*)
var NM_LEVEL_LO = 2;
var NM_LEVEL_HI = 80;
var NM_LEVEL_START = 8;
//The words of the button between one color for all and a color a nucleus, Mito morphology's
var NM_SHOW_OBJECTS = "Show object view";
var NM_ONE_COLOR = "Show single color view";
//The finder's answer on the last NucManyPipeline, "" when it did not run (the typical radius is its fourth field)
var NucManyAnswer = ""
/* THE BENCH. The selection of PathList the images are of (-1: none); the
 * second row's, -1 for none; how each has been drawn, by its place in PathList
 * (NmPickOther: 0 not yet, 1 shown, 2 cannot be judged); the ones View many
 * selections shows, NM_MANY_PER a row, kept between looks (NmManyDraw); and the
 * pixels inside the outline of the one in use.
 */
var NmOn = -1;
var NmBenchIndex = -1;
var NmDrawn = newArray(0);
var NmMany = newArray(0);
var NM_MANY_PER = 5;
var NmRegionPx = 0;

/* What the search asks of the block, before every GuidedRun. Empty records go
 * with the first row's selection (GdEmptyLocal): what empties a dim selection
 * says nothing of the next one.
 */
function NmSearchOptions() {
    GdBench = true;
    GdBenchBlind = true;
    GdBenchFit = true;
    GdSameStrips = true;
    GdBenchObjects = newArray(NM_SHOW_OBJECTS, NM_ONE_COLOR);
    LabelColoursLoad();
    GdEmptyLocal = true;
    GdRoundTitle = "Nuclei smart settings";
    GdNothingText = "No nucleus was found in this selection at the settings tried.";
}

/* The images on selection nuIdx of PathList. They hold one at a time, so
 * another lets them go and NmSource opens it. The same one, still open, keeps
 * them.
 */
function NmUse(nuIdx) {
    if (NmOn == nuIdx) {
        if (isOpen("Original Image")) return;
    }
    GuidedRelease();
    NmOn = nuIdx;
}

//The selection in use (NmUse), open and calibrated as the loop opens it. Leaves it current, no selection
function NmSource() {
    nmsIdx = VisIndex;
    if (NmOn >= 0) nmsIdx = NmOn;
    if (!isOpen("Original Image")) NmOpen(nmsIdx);
    selectImage("Original Image");
    run("Select None");
}

/* Selection noIndex as "Original Image", hidden under batch mode, with what
 * the block's OpenImage reads off it for the finder: its name, where each
 * channel sits (channelPosition, ActualChannel) and the field background it
 * carries (ReadCellBackground); then calibrated (ApplyCellCalibration).
 * OpenImage itself closes every image first, the block's masks with them, so
 * the search opens its selections here.
 */
function NmOpen(noIndex) {
    open(PathList[noIndex]);
    rename("Original Image");
    CleanName = NameList[noIndex];
    getDimensions(noW, noH, noC, noZ, noT);
    channelPosition = newArray(ChannelsDetected);
    for (noCh = 1; noCh <= noC; noCh++) {
        if (noC > 1) Stack.setChannel(noCh);
        noLabel = getMetadata("Label");
        for (noJ = 0; noJ < ChannelsDetected; noJ++) {
            if (noLabel == "Channel" + d2s(noJ + 1, 0)) channelPosition[noJ] = noCh;
        }
    }
    if (noC > 1) Stack.setChannel(1);
    ReadCellBackground();
    ApplyCellCalibration();
}

/* "NmRegion", the outline of the selection in use filled, 0/255, and its pixels
 * into NmRegionPx, made once. False when it has none.
 */
function NmRegion() {
    if (isOpen("NmRegion")) return true;
    NmRegionPx = 0;
    selectImage("Original Image");
    nrW = getWidth();
    nrH = getHeight();
    newImage("NmRegion", "8-bit black", nrW, nrH, 1);
    nrIn = CellOutlineOn("NmRegion");
    if (!nrIn) {
        close("NmRegion");
        return false;
    }
    setColor(255);
    fill();
    run("Select None");
    getRawStatistics(nrN, nrMean);
    NmRegionPx = round(nrN * nrMean / 255);
    if (NmRegionPx > 0) return true;
    close("NmRegion");
    return false;
}

/* The 16-bit labels nmoLab as the 8-bit 0/255 mask nmoTitle, less a line on
 * the lower label's side where two meet, so each nucleus is its own object
 * in the windows' object view and stands apart in the fill, as Image
 * processing's nucleus panels are drawn (Seeded split.groovy's labelmask): a
 * pixel is kept when its label is above
 * 0 and no pixel of its 3 x 3 neighbourhood holds a higher one. Leaves
 * nmoTitle current.
 */
function NmMaskOf(nmoLab, nmoTitle) {
    close(nmoTitle);
    close("Nm Max");
    selectImage(nmoLab);
    nmoLabId = getImageID();
    run("Select None");
    run("Duplicate...", "title=[Nm Max]");
    nmoMaxId = getImageID();
    run("Maximum...", "radius=1");
    //The neighbourhood's highest label less the pixel's own, 0 where none is higher
    imageCalculator("Subtract", nmoMaxId, nmoLabId);
    selectImage(nmoMaxId);
    setThreshold(0, 0);
    run("Convert to Mask");
    run("Grays");
    selectImage(nmoLabId);
    run("Select None");
    run("Duplicate...", "title=[" + nmoTitle + "]");
    nmoOutId = getImageID();
    setThreshold(1, 65535);
    run("Convert to Mask");
    run("Grays");
    imageCalculator("AND", nmoOutId, nmoMaxId);
    close("Nm Max");
    selectImage(nmoOutId);
    run("Select None");
}

/* The typical nucleus radius (um) the split's range is scaled by
 * (GuidedDefine), as Image processing's SpNucRadius takes it: the median
 * largest distance-map value of the finder's nuclei over the selection's box
 * at the threshold in force, unsplit, so the range does not move with the
 * split it ranges. A box with no nucleus: a nucleus four times the smallest
 * kept.
 */
function NmRadiusUm() {
    nrKeep = NucManySplitUm;
    NucManySplitUm = 0;
    nrOk = NucManyPipeline(false);
    NucManySplitUm = nrKeep;
    nrR = 0;
    if (nrOk) {
        nrF = split(NucManyAnswer, "|");
        if (nrF.length > 3) nrR = parseFloat(nrF[3]) * NucManyPw;
    }
    NucManyCloseWork();
    if (!(nrR > 0)) nrR = sqrt(4 * NucManySizeUm2 / PI);
    return nrR;
}

/* The two settings, their ranges and the center: Nucleus threshold NM_LEVEL_LO
 * to NM_LEVEL_HI, and Nucleus split from half a pixel, or a twentieth of the
 * typical radius (NmRadiusUm) if more, to four times that, or 0.8 of the radius
 * if more. A threshold not set starts at NM_LEVEL_START, a split that is off at
 * the top of its range. Neither has a direction (GdDir): a count goes either way
 * as the threshold rises, so no judgement of one setting rules another out.
 */
function GuidedDefine() {
    setBatchMode(true);
    NmUse(VisIndex);
    NmSource();
    gdHave = NmRegion();
    if (!gdHave) {
        GdFailMsg = "This selection has no usable outline, so Smart settings cannot search it.";
        GuidedRelease();
        return false;
    }
    GdSizeSteps = newArray(0);
    GdN = 2;
    GdName = newArray("Nucleus threshold", "Nucleus split");
    GdC = newArray(NucManyLevel, NucManySplitUm);
    GdOff = newArray(0, 0);
    GdDir = newArray(0, 0);
    GdFixed = newArray(0, 0);
    GdDigits = newArray(2, 2);
    GdEdN = 0;
    GdEdLabel = newArray(0);
    GdEdVal = newArray(0);
    GdEdDigits = newArray(0);
    GdEdUnit = newArray(0);
    gdR = NmRadiusUm();
    gdFine = maxOf(0.5 * NucManyPw, 0.05 * gdR);
    GdLo = newArray(NM_LEVEL_LO, gdFine);
    GdHi = newArray(NM_LEVEL_HI, maxOf(4 * gdFine, 0.8 * gdR));
    if (!(GdC[0] > 0)) GdC[0] = NM_LEVEL_START;
    if (!(GdC[1] > 0)) GdC[1] = GdHi[1];
    /* What the captions count and the pixel size. The window opens where a
     * nucleus is about 90 screen pixels wide, a few of them on a tile, at 1 to 4
     * screen pixels a pixel
     */
    GdUnit = "nuclei";
    GdPixelUm = NucManyPw;
    GdObjectPx = 0;
    GdZoom = 1;
    if (NucManyPw > 0) GdZoom = round(90 * NucManyPw / (2 * gdR));
    if (GdZoom < 1) GdZoom = 1;
    if (GdZoom > 4) GdZoom = 4;
    /* The second row's selection, kept while it is another than the first's. With
     * no other that can be judged, the search runs on the one, in one row.
     */
    gdKeep = false;
    if (NmBenchIndex >= 0) {
        if (NmBenchIndex < PathList.length) {
            if (NmBenchIndex != VisIndex) gdKeep = true;
        }
    }
    if (!gdKeep) {
        NmBenchIndex = -1;
        NmBenchIndex = NmPickOther();
    }
    GdBenchRows = 2;
    if (NmBenchIndex < 0) GdBenchRows = 1;
    /* A round tests what the window shows at once, and round 1 spreads the
     * threshold over those tests, so its coarse step is their spacing
     */
    GdFitN = GdFitCount();
    GdLevels = newArray(maxOf(3, GdFitN - 1), 4);
    GuidedRelease();
    return true;
}

/* ROUND 1: the center, then a test for every other column the window shows
 * (GdFitN), spread evenly in log terms over the threshold's range with the
 * center one of the points, so none lands beside it. Every other one has the
 * split a third or three times as wide, in turn.
 */
function GuidedRoundOne() {
    for (r1I = 0; r1I < GdN; r1I++) GdCur[r1I] = GdC[r1I];
    GdAddCand(false);
    r1M = GdFitN - 1;
    r1C = GdC[0];
    if (r1C < GdLo[0]) r1C = GdLo[0];
    if (r1C > GdHi[0]) r1C = GdHi[0];
    r1Below = round(r1M * log(r1C / GdLo[0]) / log(GdHi[0] / GdLo[0]));
    for (r1K = 0; r1K < r1M; r1K++) {
        if (r1K < r1Below) GdCur[0] = r1C * pow(GdLo[0] / r1C, (r1K + 1) / (r1Below + 0.5));
        else GdCur[0] = r1C * pow(GdHi[0] / r1C, (r1K - r1Below + 1) / (r1M - r1Below + 0.5));
        GdCur[1] = GdC[1];
        if (r1K % 4 == 0) GdCur[1] = maxOf(GdLo[1], GdC[1] / 3);
        if (r1K % 4 == 2) GdCur[1] = minOf(GdHi[1], GdC[1] * 3);
        GdAddCand(false);
    }
}

/* A LATER ROUND'S TESTS, the most wanted first; the block takes as many as the
 * window shows, and a repeat costs none.
 *   both rows more nuclei, or both fewer   the split a step that way, then the
 *       threshold, then both, then the threshold the other way, which parts a
 *       clump or lets it join
 *   one row more or fewer, the other kept   the same in half steps
 *   one row more, the other fewer   the two against each other
 *   both kept   a step each way, one at a time
 */
function GuidedFitRound() {
    frSum = GdSideRow[0] + GdSideRow[1];
    //More nuclei: a finer split, a lower threshold
    frW = 0;
    if (frSum > 0) frW = -1;
    if (frSum < 0) frW = 1;
    if (GdSide == 0) {
        NmFitTest(1, 0);
        NmFitTest(-1, 0);
        NmFitTest(0, -1);
        NmFitTest(0, 1);
        NmFitTest(0.5, -0.5);
        NmFitTest(-0.5, 0.5);
        NmFitTest(-0.5, -0.5);
        NmFitTest(0.5, 0.5);
        NmFitTest(1.5, 0);
        NmFitTest(-1.5, 0);
        return;
    }
    if (frW != 0) {
        NmFitTest(0, frW);
        NmFitTest(frW, 0);
        NmFitTest(1.5 * frW, 1.5 * frW);
        NmFitTest(0, 2 * frW);
        NmFitTest(2 * frW, 0);
        NmFitTest(0 - frW, frW);
        NmFitTest(frW, frW);
        NmFitTest(0 - frW, 0);
        NmFitTest(0.5 * frW, 0);
        NmFitTest(0, 0.5 * frW);
        return;
    }
    NmFitTest(1, -1);
    NmFitTest(-1, 1);
    NmFitTest(0.5, -0.5);
    NmFitTest(-0.5, 0.5);
    NmFitTest(1, 0);
    NmFitTest(-1, 0);
    NmFitTest(0, -1);
    NmFitTest(0, 1);
}

//One test beside the center: the threshold ftLevel of its steps up and the split ftSplit of its own, down when negative
function NmFitTest(ftLevel, ftSplit) {
    GdCur[0] = GdC[0] * pow(GdR[0], ftLevel);
    GdCur[1] = GdC[1] * pow(GdR[1], ftSplit);
    GdAddCand(true);
}

//The candidate in GdCur on the first row's selection, as "GdMask"
function GuidedRender() {
    NmUse(VisIndex);
    NmRenderToGd();
    GdRowPx[0] = NmRegionPx;
}

//The bench's second row, the same render on its selection
function GuidedOtherRender() {
    NmUse(NmBenchIndex);
    NmRenderToGd();
    GdRowPx[1] = NmRegionPx;
}

/* GdCur on the selection in use, into "GdMask": its nuclei as the pass measures
 * them at those settings, at the rest of the preview window's settings in force,
 * a line left open where two touch (NmMaskOf), all black with none. GdOutN and
 * GdOutPx, its count and pixels, are what a caption says, and GdOutPct what the
 * columns are ordered by. The settings are the program's own again afterwards.
 */
function NmRenderToGd() {
    NmSource();
    rgIn = NmRegion();
    close("GdMask");
    rgLevel = NucManyLevel;
    rgSplit = NucManySplitUm;
    NucManyLevel = GdCur[0];
    NucManySplitUm = GdCur[1];
    rgOk = false;
    if (rgIn) rgOk = NucManyPipeline(false);
    NucManyLevel = rgLevel;
    NucManySplitUm = rgSplit;
    GdOutN = 0;
    if (rgOk) {
        GdOutN = NucObjects;
        NmMaskOf("Nucleus labels", "GdMask");
    } else {
        selectImage("Original Image");
        rgW = getWidth();
        rgH = getHeight();
        newImage("GdMask", "8-bit black", rgW, rgH, 1);
    }
    rgId = getImageID();
    getRawStatistics(rgAll, rgMean);
    GdOutPx = round(rgAll * rgMean / 255);
    GdOutPct = 0;
    if (NmRegionPx > 0) GdOutPct = 100 * GdOutPx / NmRegionPx;
    if (GdOutPx == 0) GdOutN = 0;
    //The block orders the columns by this: fewest nuclei on the left, as the screen says, then least outlined
    GdOutPct = GdOutN + GdOutPct / 1000;
    GdPxW = NucManyPw;
    GdPxH = NucManyPh;
    NucManyCloseWork();
    selectImage(rgId);
}

function GuidedBase() {
    NmUse(VisIndex);
    NmBaseToGd();
}

//The bench's second row, the same picture of its selection
function GuidedOtherBase() {
    NmUse(NmBenchIndex);
    NmBaseToGd();
}

/* The two pictures a bench row is painted from: "GdBase", the nuclear channel as
 * acquired, in 8 bits, linear, stretched inside the outline as the preview is,
 * so a brighter neighbor clips to white; and "GdRegion", the selection's mask,
 * whose edge the window draws. The window puts the judging screens' gamma on it
 * (BenchView.compose).
 */
function NmBaseToGd() {
    NmSource();
    close("GdBase");
    close("GdRegion");
    nbIn = NmRegion();
    nbSlot = ActualChannel(NUC_CHANNEL);
    selectImage("Original Image");
    run("Select None");
    if (nSlices > 1) run("Duplicate...", "title=GdBase duplicate channels=" + d2s(nbSlot, 0));
    else run("Duplicate...", "title=GdBase");
    nbId = getImageID();
    run("Remove Overlay");
    run("Grays");
    if (nbIn) CellOutlineOn("GdBase");
    resetMinAndMax();
    autoBrightnessLinearFor(0);
    selectImage(nbId);
    run("Select None");
    run("8-bit");
    run("Grays");
    GdOutGain = 1;
    if (nbIn) {
        selectImage("NmRegion");
        run("Select None");
        run("Duplicate...", "title=GdRegion");
    }
}

//Every image the search renders with: the finder's, the outline's and the selection. Never the block's own
function GuidedRelease() {
    NucManyCloseWork();
    grNames = newArray("NmRegion", "Nm Max", "Original Image");
    for (grI = 0; grI < grNames.length; grI++) {
        if (isOpen(grNames[grI])) close(grNames[grI]);
    }
    NmOn = -1;
    NmRegionPx = 0;
}

function GuidedApply() {
    NucManyLevel = GdC[0];
    NucManySplitUm = GdC[1];
}

//Nothing is typed on the bench, and there are no size panels
function GuidedEdited() {
    return false;
}

//The block's debug walk is never armed here: the preview window has no button for it
function GuidedStepList() {
    gslOut = newArray("Nucleus finder", "Clip to the outline");
    return gslOut;
}

function GuidedStepLabel(gslName) {
    return gslName;
}

/* ---- the bench (the block head, THE BENCH) ---- */

//The words over a bench row: never the selection's file, which carries its condition
function GuidedRowLabel(grlRow) {
    grlOut = "Row " + d2s(grlRow, 0);
    if (GdBenchRows < 2) grlOut = "This selection";
    return grlOut;
}

/* Another selection for row gncRow, drawn at random. gncFolder is the block's,
 * for a program that offers folders. Nothing is rendered: the images are let
 * go, so the next render opens it. With no other the row keeps its
 * own, and the bench says so in red.
 */
function GuidedNewCell(gncRow, gncFolder) {
    gncAt = NmPickOther();
    GuidedRelease();
    if (gncAt < 0) {
        GdBenchWarn = "This experiment has no other selection to show.";
        return;
    }
    if (gncRow == 1) VisIndex = gncAt;
    if (gncRow == 2) NmBenchIndex = gncAt;
}

/* A selection drawn at random, neither row's now; -1 when there is none. None
 * comes back while one has not been shown yet, so each press of New selection
 * shows a new one until the experiment has been gone through. One that cannot
 * be judged (NmCanJudge) is passed over for another and never drawn again: a
 * stop would have to name it, and the measurement reports it.
 */
function NmPickOther() {
    poN = PathList.length;
    if (NmDrawn.length != poN) NmDrawn = newArray(poN);
    if (VisIndex >= 0) {
        if (VisIndex < poN) NmDrawn[VisIndex] = maxOf(1, NmDrawn[VisIndex]);
    }
    if (NmBenchIndex >= 0) {
        if (NmBenchIndex < poN) NmDrawn[NmBenchIndex] = maxOf(1, NmDrawn[NmBenchIndex]);
    }
    for (poTurn = 0; poTurn < 2; poTurn++) {
        poAt = NmDrawOne();
        while (poAt >= 0) {
            poOk = NmCanJudge(poAt);
            NmDrawn[poAt] = 2 - poOk;
            if (poOk) return poAt;
            poAt = NmDrawOne();
        }
        //Every one has been shown: the next may be any of them again
        for (poI = 0; poI < poN; poI++) {
            if (NmDrawn[poI] == 1) NmDrawn[poI] = 0;
        }
    }
    return -1;
}

//One selection at random of those not drawn yet and on neither row; -1 with none
function NmDrawOne() {
    doPool = newArray(0);
    for (doI = 0; doI < PathList.length; doI++) {
        if (doI == VisIndex) continue;
        if (doI == NmBenchIndex) continue;
        if (NmDrawn[doI] > 0) continue;
        doPool = Array.concat(doPool, doI);
    }
    if (doPool.length == 0) return -1;
    doAt = floor(random * doPool.length);
    if (doAt > doPool.length - 1) doAt = doPool.length - 1;
    return doPool[doAt];
}

/* Whether selection cjIdx can be judged: one plane a channel, the first
 * selection's channels, object and segmentation (OpenImage's refusals, by the
 * same tests), and an outline. Leaves it open, in use (NmUse).
 */
function NmCanJudge(cjIdx) {
    NmUse(cjIdx);
    NmSource();
    getDimensions(cjW, cjH, cjC, cjZ, cjT);
    cjPlanes = cjZ * cjT;
    if (cjPlanes > 1) return false;
    cjSig = CellChannelSignature();
    if (cjSig != ChannelSignature) return false;
    cjObj = Property.get("FluoroMAP.Object");
    if (cjObj != RunObject) return false;
    cjSet = Property.get("FluoroMAP.SelectionSet");
    if (cjSet != RunSet) return false;
    cjOk = NmRegion();
    return cjOk;
}

/* View many selections: GdCur on each selection of the draw (NmManyDraw),
 * numbered by its place in it, so a number is the same selection from look to
 * look. One a New selection has since put on the bench, or one that cannot be
 * judged, is left out.
 */
function GuidedManyRender() {
    NmManyDraw();
    for (gmK = 0; gmK < NmMany.length; gmK++) {
        gmIdx = NmMany[gmK];
        gmInfo = "Selection " + d2s(gmK + 1, 0) + " of " + d2s(NmMany.length, 0);
        GdProgress(gmK, NmMany.length, gmInfo);
        if (gmIdx == VisIndex) continue;
        if (gmIdx == NmBenchIndex) continue;
        gmOk = NmCanJudge(gmIdx);
        if (!gmOk) continue;
        NmRenderToGd();
        NmBaseToGd();
        gmN = d2s(GdManyN, 0);
        gmFrom = newArray("GdMask", "GdBase", "GdRegion");
        gmTo = newArray("GdY" + gmN, "GdYB" + gmN, "GdYR" + gmN);
        for (gmJ = 0; gmJ < gmFrom.length; gmJ++) {
            if (isOpen(gmTo[gmJ])) close(gmTo[gmJ]);
            selectImage(gmFrom[gmJ]);
            rename(gmTo[gmJ]);
        }
        gmRow = 1;
        if (gmK >= NM_MANY_PER) gmRow = 2;
        gmName = "Selection " + d2s(gmK + 1, 0);
        GdManyRow = Array.concat(GdManyRow, gmRow);
        GdManyName = Array.concat(GdManyName, gmName);
        GdManyObj = Array.concat(GdManyObj, GdOutN);
        GdManyPx = Array.concat(GdManyPx, GdOutPx);
        GdManyArea = Array.concat(GdManyArea, NmRegionPx * CellPxArea);
        GdManyGain = Array.concat(GdManyGain, GdOutGain);
        GdManyN = GdManyN + 1;
    }
    GdProgress(NmMany.length, NmMany.length, "Rendering done");
    GuidedRelease();
}

/* The selections View many selections shows: up to two rows of NM_MANY_PER,
 * drawn at random off the bench, once, so two looks at two settings are at the
 * same selections and a difference between them is the settings'.
 */
function NmManyDraw() {
    if (NmMany.length > 0) return;
    mdKey = newArray(PathList.length);
    for (mdI = 0; mdI < mdKey.length; mdI++) mdKey[mdI] = random;
    mdRank = Array.rankPositions(mdKey);
    for (mdI = 0; mdI < mdRank.length; mdI++) {
        if (mdRank[mdI] == VisIndex) continue;
        if (mdRank[mdI] == NmBenchIndex) continue;
        if (NmMany.length < 2 * NM_MANY_PER) NmMany = Array.concat(NmMany, mdRank[mdI]);
    }
}

/* The object colours, Shared scripts/Label colours.groovy, kept in ImageJ's
 * property store. The search's object view and View many selections read the instance.
 */
function LabelColoursLoad() {
	CompiledLoad("Label colours.groovy", "FluoroMapLabelColours", "labelcolours", "object colours");
}

/* ---- the session journal's five (the block head, SESSION JOURNAL) ---- */

function GuidedJournalFile() {
    gjfName = "FluoroMAP Many nuclei Smart settings session.txt";
    return gjfName;
}

//The experiment and its selection count
function GuidedPrint() {
    gpPrint = "" + ResultsPath + "|" + PathList.length + "|many nuclei";
    return gpPrint;
}

//The selection being searched, as the file NmSource opens
function GuidedImageKey() {
    gikKey = "";
    if (VisIndex >= 0) {
        if (VisIndex < PathList.length) gikKey = PathList[VisIndex];
    }
    return gikKey;
}

//The channel and every setting the renders read
function GuidedJournalOut() {
    GdJPutNum("NucChannel", NUC_CHANNEL, 0);
    GdJPutNum("NucleusThreshold", NucManyLevel, 9);
    GdJPutNum("NucleusSplitUm", NucManySplitUm, 9);
    GdJPutNum("SmallestNucleusUm2", NucManySizeUm2, 9);
    GdJPutNum("EdgeExclude", NucManyEdge, 0);
    GdJPutNum("OutlineBase", NucManyBase, 0);
}

//All or nothing: a value that will not parse leaves every setting as it was. OutlineBase may be missing, from a journal written before it: Use the selection's own background then stays as it is
function GuidedJournalIn(gjiLines) {
    gjiKeys = newArray("NucleusThreshold", "NucleusSplitUm", "SmallestNucleusUm2", "EdgeExclude");
    gjiVals = newArray(gjiKeys.length);
    for (gjiI = 0; gjiI < gjiKeys.length; gjiI++) {
        gjiKey = gjiKeys[gjiI];
        gjiV = GetStoredParameter(gjiLines, gjiKey);
        gjiVals[gjiI] = parseFloat(gjiV);
        if (isNaN(gjiVals[gjiI])) return false;
    }
    gjiBaseText = GetStoredParameter(gjiLines, "OutlineBase");
    gjiBase = NucManyBase;
    if (gjiBaseText != "") {
        gjiBase = parseFloat(gjiBaseText);
        if (isNaN(gjiBase)) return false;
    }
    NucManyLevel = gjiVals[0];
    NucManySplitUm = gjiVals[1];
    NucManySizeUm2 = gjiVals[2];
    NucManyEdge = gjiVals[3];
    NucManyBase = gjiBase;
    return true;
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
