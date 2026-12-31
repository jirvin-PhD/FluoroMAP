// =====================================================================
//  FluoroMAP - Other structure 3D T measurement (the Other structure program,
//  Z-stacks + T-series; its MeasureName is the structure's name and " 3D T",
//  set at run time)
//  Copyright (C) 2026 University of Rochester
//  Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
// =====================================================================
//  ONE STRUCTURE THE OPERATOR NAMES, found in 3D through every plane of each
//  selection's column on EVERY FRAME of its time series with z, by Other
//  structure 3D's detection, measured over that frame's voxels, then each
//  readout summarised over the frames.
//
//  IT READS <condition>/Timecourse 3D Selections/ through the 4D reader (F2),
//  hand-copied byte-identical with its comment heads into every Z-stacks +
//  T-series program (verify.sh's four_d_reader): Build4DFileList walks the
//  folder and reads every file's dimensions from its header, Need4DBytes and
//  Memory4DFree set the memory each selection needs against what ImageJ can
//  use, Series4DUsable holds each series to what the first one is, and
//  FrameAs3D cuts one frame out as the 3D selection Other structure 3D reads,
//  its own z stack field background with it.
//
//  THE DETECTION IS OTHER STRUCTURE 3D'S, copied byte for byte with its
//  preview (Os3Thresholding, Os3ThresholdGlobal, Os3ThresholdLocal and the
//  rest, held identical by verify.sh), run on each frame cut out as the 3D
//  selection it already reads. Its cuts are relative to the column's own
//  signal on that frame, an automatic method times the strictness or the
//  median plus K spreads, so they follow fading by themselves and nothing is
//  corrected for it: Other structure T's rule, which carries to 3D unchanged.
//
//  THE SETTINGS ARE TUNED ON TWO FRAMES OF A SERIES AT ONCE, an early one and a
//  late one, so they are seen to hold on faded frames too; Assess different
//  image draws another series. The settings then apply to every frame of every
//  series.
//
//  ONE MASK FOR EVERY FRAME, the setup sheet's Masks
//  row: the structure found once on each series' mean over time, a z stack
//  (the block's MeanAs3D), and saved as <Name>_Mask_Fixed, the same
//  labels on every frame (the block's SaveFixedMask), for measuring intensity
//  in a region that stays put. The preview then tunes on the means,
//  and the run measures nothing.
//
//  THE READOUTS ARE OTHER STRUCTURE 3D'S, measured on every frame exactly as
//  it measures a column (Os3MeasureParts, Os3Value), with that frame's own z
//  stack field background. Then, still a row per selection per channel
//  measured, a column for each summary ticked of each readout, region and
//  part ticked (the block's OverTimeValues and OverTimeColumn). The flag for
//  objects on the stack's first or last plane, QC_Touches_Stack_End_3D, 1 or
//  0 on each frame, is summarised as the frames it is 1 on
//  (QC_Touches_Stack_End_Frame_Count_3D). The frames themselves go to
//  _<Name> 3D T Traces.csv only when the Output row asks for Time traces, and
//  each frame's objects to _<Name> 3D T Objects.csv only when it asks for Per
//  object.
//
//  <NAME>_MASK, A 4D STACK OF LABELS. Every run saves the structure found on
//  every frame of every series it thresholds, every plane and frame, each
//  frame's objects labelled 1..N in raster order of each one's first voxel
//  (z, then y, then x), as that frame's Per object rows number them, in
//  _Measurement - <Name> 3D T/Masks/<Name>_Mask/ whatever mask it measured
//  in. An object is not followed from frame to frame: that is Object
//  tracking's.
//
//  THE NAME, THE RECORD AND THE KEYS. MeasureName is the name and " 3D T", so
//  ER's folder is _Measurement - ER 3D T; its record entry is Other structure
//  3D T - ER (OS4_RECORD_LEAD, a prefix record like the 2D, T and 3D ones),
//  its repeat keys OtherStructure3DT.ER.*. One structure per run (D5).
//
//  THE CLOCK IS TIMECOURSE'S MODE: Seconds, the slope per minute against
//  frame x interval, or Frame numbers only, the slope per frame and named so.
//  A series Setup merged from separate files carries no clock and is skipped,
//  counted.
//
//  Flow:
//    1. Config read, Timecourse 3D Selections/ walked, every file's dimensions
//       read, the ones too large for memory left out, the channels read off
//       the first, the merged series found
//    2. The setup sheet - the name, the Masks row and the channel, beside a
//       frame of a series
//    3. Masks - when a mask with z planes and frames is
//       saved for these selections, the structure's own never among them
//    4. The preview window beside an early and a late frame of a series
//    5. The readouts sheet - Output, the readouts and their three boxes, the
//       channels, the background, timing, the summaries over time and the
//       stack-end row, with what the run needs in memory and time; Measure or
//       Save masks only
//    6. Measurement pass, series by series and frame by frame, in batch mode
// =====================================================================

ReadMeasurementConfig();

/* Both are load-bearing, as in Other structure 3D: every mask here is 0/255
 * made by Convert to Mask with a black background.
 */
setOption("BlackBackground", true);
setBackgroundColor(0, 0, 0);
run("Options...", "iterations=1 count=1 black");

/* Every row is built by setResult, so this decides no column. Six decimals: a
 * slope, an SD over a few frames or an object density per cubic micron is
 * often below a thousandth. A complete option string clears an inherited
 * redirect or Limit to threshold.
 */
run("Clear Results");
run("Set Measurements...", "area mean redirect=None decimal=6");

// ---- Files ------------------------------------------------------------
Build4DFileList();
if (PathList.length == 0) {
	os4None = "No time series with z were found under " + ResultsPath + "\n \n"
		+ "This program reads the Timecourse 3D Selections folder inside each condition.\n"
		+ "Segmentation and Draw ROIs save it for time series with z when\n"
		+ "Save full z stacks is On in Setup.";
	os4Big = Big4DNote();
	if (os4Big != "") os4None = os4Big;
	exit(os4None);
}

//Which series Setup merged from separate files (the boundary record), before anything asks
LoadBoundaryManifest();
ClassifySeries();
if (NativeSelections == 0) {
	exit("Every series here was merged from separate files.\n \n"
		+ "Merged series have no frame interval, so their structures cannot be followed\n"
		+ "over time here.");
}

/* The readouts the readouts sheet offers, the detection's defaults, whether
 * the first selection's background reads on every channel and frame
 * (Os4SurveyBackground), and the first series acquired as one file's frame
 * interval, from its header (I4Prime)
 */
BuildOs3Readouts();
Os3Defaults();
Os4SurveyBackground();
I4Prime();

/* A REPEAT (Repeat analysis) answers every window from the analysis being
 * repeated, Os4RepeatApply, the structure's name included: no window opens.
 * Otherwise the setup sheet comes first, beside a frame drawn at random from a
 * series drawn at random, then THE MASKS WINDOW, asked only when a
 * mask with z planes and frames is saved for these selections (the block's
 * AskMaskUse), every window opening on the settings Repeat analysis applied to
 * this experiment when there are any (Os4AppliedDefaults,
 * Os4AppliedStructure). THE NAME BEFORE THE MASKS: the block's FindMasks
 * leaves a program's own masks out by MeasureName, which is the structure's
 * only once it is named, so a structure's own <Name>_Mask from an earlier run
 * is never offered to it.
 */
RepeatRun = Os4RepeatApply();
if (RepeatRun == 0) {
	Os4AppliedDefaults();
	setBatchMode(true);
	Os4ShowAnother(-1);
	close("Structure Series");
	//The first channel the selections carry, the sheet's first button, or the applied one
	for (osc = ChannelsDetected - 1; osc >= 0; osc--) {
		if (ChannelUsed[osc] == 1) OsChannel = osc + 1;
	}
	if (AppliedChannel > 0) OsChannel = AppliedChannel;
	Os3ShowCell();
	/* The Masks row's drift warning (D8): how many series are not
	 * drift-registered, read hidden before the sheet (FixedDriftSurvey)
	 */
	os4Drifts = FixedDriftSurvey();
	FixedAlert = FixedDriftAlert(os4Drifts[0], os4Drifts[1]);
	selectImage("Original Image");
	setBatchMode(false);
	PlaceStructurePreview("Original Image");
	SetupDialog();
	close("*");
	//Once the name is known; the applied readouts after it, since their mask boxes count only with a mask
	AskMaskUse();
	Os4AppliedStructure();
	/* Returns with its windows closed and batch mode on. THE READOUTS LAST, once
	 * the operator has seen what the detection finds, and once one frame's work
	 * has been timed at the settings chosen, for the time the sheet says. With
	 * one mask for every frame the preview shows each series' mean over
	 * time, and nothing is timed nor the readouts sheet asked: nothing is
	 * measured (Os4FixedSettle).
	 */
	Os4StructureVisualization();
	if (FixedMask == 1) Os4FixedSettle();
	else {
		Os4TimeFrame();
		Os4ReadoutsSheet();
	}
}
close("*");
//The clock, the rate and the columns, settled once for every row
Os4Settle();
/* WHAT ELSE IS WRITTEN (the Output row): _<Name> 3D T Objects.csv, a row per
 * object per frame per channel, or _<Name> 3D T Traces.csv, a row per frame;
 * never with Save masks only, which measures nothing.
 */
if (MasksOnly == 1) OsOutput = "population";
ObjectPath = "";
if (OsOutput == "objects") {
	os4ObjHead = Os4ObjectHeader();
	ObjectPath = ExtraFileStart(OsOutput, os4ObjHead);
}
ObjectRows = 0;
StartTraceFile();


// =====================================================================
//                          Measurement pass
// =====================================================================
/* The run stops being attended here, so the main window is pinned and raised:
 * it carries the progress bar, a step a series, and RaiseMainWindow places
 * the Log under it. The pass runs hidden: every series is stepped frame by
 * frame.
 */
RaiseMainWindow();
setBatchMode(true);

os4Label = MeasureName + " measurement";
os4Step = 0;
os4T0 = getTime();
for (f = 0; f < PathList.length; f++) {
	os4Step = ReportProgressStep(f, PathList.length, os4Step, os4Label, "measured");
	CellsSeen++;
	//No clock: skipped and counted
	if (SeriesMerged[f] == 1) {
		MergedSkipped++;
		continue;
	}
	mskHad = MasksSaved;
	MeasureOne(f);
	close("*");
	//A selection this run saved no mask for keeps no earlier run's either
	if (MasksSaved == mskHad) {
		mskName = OsMaskName;
		if (FixedMask == 1) mskName = FixedMaskName(mskName);
		DropOldMask(mskName, f);
	}
}
os4Step = ReportProgressStep(PathList.length, PathList.length, os4Step, os4Label, "measured");
PassMs = getTime() - os4T0;
close("*");
setBatchMode(false);

//The buffer into the table, once, now the loop cannot disturb it again
FlushRows();

//One row per channel measured, or one per selection with no intensity readout
RowsEach = 1;
if (ActiveChannels > 0) RowsEach = ActiveChannels;
if (MasksOnly == 1) RowsEach = 0;

/* NOTES ARE EXCEPTIONS. A series skipped is named with why. A frame where
 * nothing was found is not a skip: the structure's absence is a measurement.
 */
os4BigNote = Big4DNote();
if (os4BigNote != "") AddCompletionNote(os4BigNote);
if (CellsSkipped > 0) {
	os4SkipNote = "" + RecordCount(CellsSkipped, "selection was", "selections were") + " skipped:\n" + SkipNames;
	AddCompletionNote(os4SkipNote);
}
DroppedMasksNote();
if (NoBackground > 0) {
	os4BgNote = "" + RecordCount(NoBackground, "selection was", "selections were") + " skipped because the background of a measured channel could\n"
		+ "not be read on some frame, so it could not be subtracted. " + OsMaskName + " is still saved:\n" + BackgroundSkipNames;
	AddCompletionNote(os4BgNote);
}
if (MergedSkipped > 0) {
	os4MergedNote = "" + RecordCount(MergedSkipped, "selection", "selections") + " in " + d2s(MergedSeriesCount, 0)
		+ " series merged from separate files had to be skipped.\n"
		+ "Merged series have no frame interval, so they have no readouts over time here.";
	AddCompletionNote(os4MergedNote);
}
//Skipped for its clock or the run's mask, a series is still thresholded and its own mask saved
if (IntervalSkipped + NoMask > 0) {
	os4KeptNote = "The series skipped for having another frame interval";
	if (NoMask > 0) {
		os4KeptNote = "The series skipped for having no " + MeasureMask;
		if (IntervalSkipped > 0) os4KeptNote = "The series skipped for having another frame interval or no " + MeasureMask;
	}
	os4KeptNote = os4KeptNote + " were still thresholded, and their " + OsMaskName + " saved.";
	AddCompletionNote(os4KeptNote);
}
if (FramesFailed > 0) {
	os4FailNote = "" + RecordCount(FramesFailed, "frame", "frames") + " could not be thresholded, so the results hold no value there:\n" + FramesFailedNames;
	AddCompletionNote(os4FailNote);
}
if (FixedNothing > 0) {
	os4FixedNone = "Nothing was found on the mean over time of " + d2s(FixedNothing, 0) + " of " + d2s(SeriesThresholded, 0)
		+ " series thresholded, where " + OsMaskName + "_Fixed is saved empty.";
	AddCompletionNote(os4FixedNone);
}
if (FramesNothing > 0) {
	os4NoneNote = "Nothing was found on " + d2s(FramesNothing, 0) + " of " + d2s(FramesThresholded, 0)
		+ " frames thresholded, where " + OsMaskName + " is saved empty.";
	if (MasksOnly == 0) os4NoneNote = os4NoneNote + " The structure's volume, volume fraction, object count, object density, integrated density and integrated density fraction there are 0. Its mean intensity and its ratio to the selection's mean are NaN.";
	AddCompletionNote(os4NoneNote);
}
//The block's words for objects the stack may have cut off, measured as found or their size left blank
if (Os3EdgeSel > 0) {
	os4EdgeWord = " objects";
	if (Os3EdgeObj == 1) os4EdgeWord = " object";
	os4EdgeWhat = d2s(Os3EdgeObj, 0) + " " + OsName + os4EdgeWord + ", counted on each frame they were found on, in "
		+ d2s(Os3EdgeSel, 0) + " of " + d2s(CellsMeasured, 0) + " selections";
	os4Flagged = OsReadoutTicked("touch");
	if (OsOutput == "objects") os4Flagged = 1;
	os4EdgeNote = StackEndNote(Os3EdgeObj, os4EdgeWhat, Os3EdgeNames, Os3EdgeBlank, os4Flagged);
	if (MasksOnly == 0) AddCompletionNote(os4EdgeNote);
}
if (NoGuardN > 0) {
	os4GuardLocal = "";
	if (OsMode == MODE_LOCAL) os4GuardLocal = " and with the Brightness floor counted from the selection's median";
	os4GuardNote = "" + RecordCount(NoGuardN, "selection was", "selections were") + " thresholded without repairing hot pixels" + os4GuardLocal + " on some frame, because\n"
		+ "the z stack's background was not found on Channel " + d2s(OsChannel, 0) + ", or is 3 or below:\n" + NoGuardNames;
	AddCompletionNote(os4GuardNote);
}
if (WideN > 0) {
	os4WideNote = "On some frames, the noise inside " + RecordCount(WideN, "selection", "selections") + " was more than " + d2s(OS3_WIDE_NOISE, 0) + " times the z stack's background\n"
		+ "noise width, so Local intensity used the selection's own noise width there. This can\n"
		+ "happen when the background read is the detector's dark level:\n" + WideNames;
	AddCompletionNote(os4WideNote);
}
if (MasksUnsaved > 0) {
	os4UnsavedNote = "MISMATCH: " + RecordCount(MasksUnsaved, "series was", "series were") + " thresholded, but the "
		+ OsMaskName + " was not saved (its size, planes or frames do not match the series)";
	AddCompletionNote(os4UnsavedNote);
}
if (RegionMismatch > 0) {
	os4RegionNote = "MISMATCH: " + d2s(RegionMismatch, 0)
		+ " regions measured a different number of voxels on the frame than they hold";
	AddCompletionNote(os4RegionNote);
}
//Series whose frames were not registered: said, never stopped for
os4DriftNote = DriftNote(DriftReg, DriftPart, DriftNot, DriftOff, DriftNone);
if (os4DriftNote != "") AddCompletionNote(os4DriftNote);
if (FrameOrderOnly == 1) {
	if (MasksOnly == 0) AddCompletionNote("Reported in frame numbers, not seconds. Every slope is per frame, and its\n"
		+ "column says so. Do not pool these rows with rows measured in seconds.");
}
//The background's notes concern the intensity readouts alone
if (IntensityOn == 1) Os3BackgroundNotes();
//The per-object or traces file, which the analysis apps cannot read, named in the notes
ExtraFileEnd(OsOutput);
//Two objectives or two z steps, or a metadata fault: said, as Dispersion 3D says it
if (VoxelDiffer > 0) {
	os4VoxNote = "" + RecordCount(VoxelDiffer, "selection has", "selections have") + " a different voxel size from the first one, "
		+ VoxelFirst + ".\nFirst: " + VoxelDifferName
		+ "\nEach was measured with its own. Check that you meant to use two objectives or z steps.";
	AddCompletionNote(os4VoxNote);
}

/* Counts from several sources: PathList.length the file walk's, CellsSeen the
 * loop's, RowsWritten the row builder's and nResults the table the CSV is
 * written from, with FlushRows between the last two.
 */
if (CellsSeen != PathList.length) {
	os4VisitNote = "MISMATCH: " + d2s(CellsSeen, 0)
		+ " of " + d2s(PathList.length, 0) + " files were opened";
	AddCompletionNote(os4VisitNote);
}
os4RowsWant = CellsMeasured * RowsEach;
if (RowsWritten != os4RowsWant)
	AddCompletionNote("MISMATCH: a selection was neither skipped nor measured");
if (nResults != RowsWritten) {
	os4RowNote = "MISMATCH: the results table holds " + d2s(nResults, 0)
		+ " rows, not the " + d2s(RowsWritten, 0) + " that were built";
	AddCompletionNote(os4RowNote);
}
//Every series thresholded on a frame saves its mask, measured or not
os4MasksGot = MasksSaved + MasksUnsaved;
if (os4MasksGot != SeriesThresholded)
	AddCompletionNote("MISMATCH: a series was thresholded but has no mask, and the reason was not recorded");

WriteOs4Settings();

/* The Log holds a finished run's progress and nothing else, so it can close.
 * Save masks only ends on the block's MasksOnlyEnd, after the settings and the
 * record entry, and writes no results file.
 */
close("Log");
if (MasksOnly == 1) {
	//One mask for every frame says how its masks were made (the block's MasksOnlyEndAs)
	os4FixedFrames = "";
	if (FixedMask == 1) os4FixedFrames = FixedFramesText(FixedLow, FixedHigh);
	MasksOnlyEndAs(MasksSaved, os4FixedFrames);
	exit;
}
//_<Name> 3D T Results.csv, or _<Name> 3D T-<Mask> Results.csv, in its own folder
os4Results = MeasureResultsName();
WriteResultsCSV(os4Results, CellsMeasured);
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


// =====================================================================
//       The setup sheet  --  the name and the channel, on a frame
// =====================================================================

/* THE FIRST SHEET, before the Masks window: the structure's name, the
 * Masks row (the block's FixedMaskRow, D8: a mask for each frame, or one mask
 * for every frame found once on each series' mean over time, with the drift
 * warning, FixedAlert) and the channel it is found on, beside the middle plane
 * of a frame of a series (Os4ShowAnother, Os3ShowCell). Other structure 3D's
 * SetupDialog, its name held to this program's rules (Os4NameWhy) and taken
 * with its " 3D T" (Os4TakeName). A refused name, or no channel, shows the
 * sheet again with a red line and the name as typed. A harness answers through
 * OtherStructure3DTSetupScripted (name=ER, masks=<index>, channel=<index>,
 * button=Continue), and a refused answer stops the run.
 */
function SetupDialog() {
	sdRef = 0;
	if (isOpen("Original Image")) {
		selectImage("Original Image");
		sdRef = getImageID();
	}
	sdOn = newArray(ChannelsDetected);
	if (OsChannel > 0) sdOn[OsChannel - 1] = 1;
	sdShown = AppliedName;
	sdNote = "Finds one structure in 3D by a threshold, through every plane of each selection on every frame of its time series, and measures it. Name it, then choose the channel it is found on";
	//The Masks row as last chosen, or as applied (D8)
	sdFixed = FixedMask;
	if (AppliedFixed >= 0) sdFixed = AppliedFixed;
	sdRefuse = "";
	sdDone = 0;
	while (sdDone == 0) {
		sdRows = "{ key: 'name', kind: 'number', head: 'Structure name', value: " + EndOfRunQuote(sdShown)
			+ ", text: " + EndOfRunQuote(OS4_NAME_TEXT) + " }";
		sdMasks = FixedMaskRow(sdFixed, FixedAlert);
		sdRows = sdRows + ", " + sdMasks;
		sdChan = ChannelSheetRow("channel", "Found on",
			"The channel the structure is found on, inside each selection. Pressing one shows it on the selection",
			0, sdOn, sdRef, "");
		sdRows = sdRows + ", " + sdChan;
		sdSpec = "{ title: 'Other structure 3D T', note: " + EndOfRunQuote(sdNote)
			+ ", banner: " + EndOfRunQuote(AppliedNoteLine)
			+ ", refuse: " + EndOfRunQuote(sdRefuse)
			+ ", rows: [" + sdRows + "], buttons: [ { label: 'Continue', check: true } ]";
		sdPlace = SheetPlace();
		sdSpec = sdSpec + sdPlace + " }";
		sdOut = SheetAsk("OptionsSheet.show(" + sdSpec + ")", OtherStructure3DTSetupScripted);
		sdLines = split(sdOut, "\n");
		sdFixed = FixedMaskChoice(sdLines);
		FixedMask = sdFixed;
		sdTyped = GetStoredParameter(sdLines, "name");
		sdName = OsNameFrom(sdTyped);
		sdPick = ChannelRowPick(sdLines, "channel");
		if (sdPick > 0) {
			OsChannel = sdPick;
			sdOn = newArray(ChannelsDetected);
			sdOn[OsChannel - 1] = 1;
		}
		sdRefuse = Os4NameWhy(sdName);
		if (sdRefuse == "") {
			if (sdPick < 1) sdRefuse = "Choose the channel the structure is found on";
		}
		sdDone = 1;
		if (sdRefuse != "") {
			//A harness's answer is not asked again, which would loop
			if (OtherStructure3DTSetupScripted != "") {
				close("*");
				exit(sdRefuse);
			}
			sdDone = 0;
			sdShown = sdTyped;
		}
	}
	Os4TakeName(sdName);
}

/* "" when nwName can name a structure here, else the red line saying why:
 * Other structure's rules (OsNameWhy), every name FluoroMAP uses refused as
 * there, a type of data's _3D, _T or _3D_T taken off first. ONE RULE IS THIS
 * PROGRAM'S: the structure this experiment already holds in other capitals is
 * a Z-stacks + T-series structure (Os4NameCased), since its folder is
 * _Measurement - <Name> 3D T, which Windows does not tell from
 * _Measurement - <name> 3D T.
 */
function Os4NameWhy(nwName) {
	if (nwName == "") return "Name the structure first";
	nwOk = matches(nwName, "[A-Za-z0-9_]+");
	if (!nwOk) return "Use only letters, digits and underscores in the name";
	nwLead = matches(nwName, "[A-Za-z0-9].*");
	if (!nwLead) return "Start the name with a letter or a digit";
	if (lengthOf(nwName) > OS_NAME_MAX) {
		nwLong = "Keep the name to " + d2s(OS_NAME_MAX, 0) + " characters or fewer";
		return nwLong;
	}
	nwStem = OsNameStem(nwName);
	for (nw = 0; nw < OS_RESERVED.length; nw++) {
		nwOne = toLowerCase(OS_RESERVED[nw]);
		if (nwStem == nwOne) {
			nwTaken = nwName + " is a name FluoroMAP uses for a program or a mask. Choose another";
			return nwTaken;
		}
	}
	//Puncta count names a folder for each channel, _Measurement - Puncta_Channel2
	nwPuncta = matches(nwStem, "puncta_channel[0-9]+");
	if (nwPuncta) {
		nwTaken = nwName + " is a name FluoroMAP uses for a program or a mask. Choose another";
		return nwTaken;
	}
	nwCased = Os4NameCased(nwName);
	if (nwCased != "") {
		nwCase = nwName + " differs only in capital letters from " + nwCased + ", a structure this experiment already measures in 3D over time. Windows would keep both in one folder. Type " + nwCased + " to measure it again, or choose another name";
		return nwCase;
	}
	return "";
}

/* THE SPELLING OF A Z-STACKS + T-SERIES STRUCTURE THIS EXPERIMENT ALREADY
 * HOLDS that differs from csName only in its capitals, "" when there is none:
 * a _Measurement - <name> 3D T folder of the results root (the part before any
 * -<Mask>, its " 3D T" taken off), or a record entry Other structure 3D T -
 * <name>. The same spelling is a re-run, and is not this.
 */
function Os4NameCased(csName) {
	csList = CleanFileList(ResultsPath);
	for (cs = 0; cs < csList.length; cs++) {
		csOne = csList[cs];
		if (!endsWith(csOne, "/")) continue;
		csHead = toLowerCase(csOne);
		if (!startsWith(csHead, "_measurement - ")) continue;
		csPart = substring(csOne, 15, lengthOf(csOne) - 1);
		csCut = indexOf(csPart, "-");
		if (csCut >= 0) csPart = substring(csPart, 0, csCut);
		if (!endsWith(csPart, " 3D T")) continue;
		csPart = substring(csPart, 0, lengthOf(csPart) - 5);
		csHit = OsCaseOnly(csPart, csName);
		if (csHit == 1) return csPart;
	}
	csDoc = MeasurementDocFolder();
	csDir = csDoc + "Measurement Settings/";
	if (!File.isDirectory(csDir)) return "";
	csFiles = CleanFileList(csDir);
	for (cs = 0; cs < csFiles.length; cs++) {
		csFile = csFiles[cs];
		if (!startsWith(csFile, OS4_RECORD_LEAD)) continue;
		if (!endsWith(csFile, " entry.txt")) continue;
		csPart = substring(csFile, lengthOf(OS4_RECORD_LEAD), lengthOf(csFile) - 10);
		csHit = OsCaseOnly(csPart, csName);
		if (csHit == 1) return csPart;
	}
	return "";
}

/* The run's name, everywhere it is used: MeasureName the name and " 3D T" (the
 * block's folder and files, the mask's FluoroMAP.Mask.Program), the mask's
 * name <Name>_Mask, the columns' first word, and the readouts' descriptors,
 * each saying it is measured on each frame, and the stack-end flag's saying
 * how it is summed up over them.
 */
function Os4TakeName(tnName) {
	OsName = tnName;
	MeasureName = tnName + " 3D T";
	OsMaskName = tnName + "_Mask";
	Os3ReadoutTexts();
	for (tn = 0; tn < OrText.length; tn++) {
		tnId = OrId[tn];
		if (tnId == "touch") OrText[tn] = "QC_Touches_Stack_End_3D: Whether the stack may cut the structure off. 1 on a frame where a piece of it reaches the first or last plane. Over time it becomes the number of frames where it is 1, QC_Touches_Stack_End_Frame_Count_3D";
		else OrText[tn] = OrText[tn] + ", on each frame";
	}
}

/* A SERIES DRAWN AT RANDOM, its early frame opened as Original Image
 * (Os4OpenFrame): a series acquired as one file, another than saAvoid when
 * there are others, and with one series other frames than those shown
 * (VisFrame). The series are tried from a random place on, so one that cannot
 * be shown is passed over; with none to show the run stops. Sets VisIndex,
 * VisFrame, VisFrameLate and VisFrames.
 */
function Os4ShowAnother(saAvoid) {
	close("*");
	saNative = newArray(0);
	for (sa = 0; sa < PathList.length; sa++) {
		if (SeriesMerged[sa] == 0) saNative = Array.concat(saNative, sa);
	}
	saN = saNative.length;
	saStart = floor(random * saN);
	if (saStart > saN - 1) saStart = saN - 1;
	for (saTry = 0; saTry < saN; saTry++) {
		saIndex = saNative[(saStart + saTry) % saN];
		if (saN > 1) {
			if (saIndex == saAvoid) continue;
		}
		saOther = 0;
		if (saIndex == saAvoid) saOther = VisFrame;
		saOk = Os4OpenFrame(saIndex, 0, saOther);
		if (saOk == 1) return;
	}
	//No other series can be shown: other frames of the one shown
	if (saAvoid >= 0) {
		saOk = Os4OpenFrame(saAvoid, 0, VisFrame);
		if (saOk == 1) return;
	}
	close("*");
	exit("None of the series here can be shown. Each has only one plane or one frame, no\n"
		+ "outline saved with it, no voxel depth or pixel size, or different channels from\n"
		+ "the first series.");
}

/* Series ofIndex's frame ofFrame (from 1) as Original Image, a 3D selection of
 * that frame (FrameAs3D), channelPosition built from its slice labels,
 * CleanName its name and the frame's background read (Read3DBackground), which
 * the hot-pixel guard takes; or, ofFrame 0, the frames the preview shows drawn
 * (OsDrawFrames, the early one not ofAvoid when it has others) and the early
 * one opened, with VisIndex, VisFrame, VisFrameLate and VisFrames set. With one
 * mask for every frame (D8) the series' mean over time is cut out instead (the
 * block's MeanAs3D), its background the mean of its frames'. The series stays
 * open, hidden, as "Structure Series", and a frame of it asked for next is
 * taken from it rather than from the disk. 1; or 0, neither open, for a series
 * that cannot be shown: one plane or one frame, no outline, no voxel depth or
 * microns, or other channels than the first series'. Only the two are ever
 * closed: a preview kept on the screen stays.
 */
function Os4OpenFrame(ofIndex, ofFrame, ofAvoid) {
	close("Original Image");
	ofHave = 0;
	if (isOpen("Structure Series")) {
		if (OsSeriesAt == ofIndex) ofHave = 1;
		else close("Structure Series");
	}
	if (ofHave == 0) {
		open(PathList[ofIndex]);
		rename("Structure Series");
		OsSeriesAt = ofIndex;
	}
	selectImage("Structure Series");
	ofId = getImageID();
	getDimensions(ofW, ofH, ofC, ofZ, ofT);
	getVoxelSize(ofPw, ofPh, ofPd, ofUnit);
	ofSig = CellChannelSignature();
	ofMicron = IsMicronUnit(ofUnit);
	ofFits = 1;
	if (ofZ < 2) ofFits = 0;
	if (ofT < 2) ofFits = 0;
	if (Overlay.size < 1) ofFits = 0;
	if (!(ofPd > 0)) ofFits = 0;
	if (!ofMicron) ofFits = 0;
	if (ofSig != ChannelSignature) ofFits = 0;
	if (ofFits == 0) {
		close("Structure Series");
		return 0;
	}
	BuildTimecourseChannelPositions(ofC);
	ofAt = ofFrame;
	if (ofAt < 1) {
		OsDrawFrames(ofT, ofAvoid);
		ofAt = VisFrame;
	}
	//One mask for every frame (D8) is tuned on the series' mean over time, never on a frame
	if (FixedMask == 1) ofOk = MeanAs3D(ofId);
	else ofOk = FrameAs3D(ofId, ofAt);
	if (ofOk == 0) {
		close("Original Image");
		close("Structure Series");
		return 0;
	}
	CleanName = NameList[ofIndex];
	selectImage("Original Image");
	Read3DBackground();
	VisIndex = ofIndex;
	VisFrames = ofT;
	selectImage("Original Image");
	return 1;
}


// =====================================================================
//  The preview window  --  the same in every Other structure program
// =====================================================================

/* THE PREVIEW WINDOW, the nuclei programs': MeasurePreview in "Shared scripts/
 * Measurement windows.js", beside one picture. The Other structure programs
 * share these functions word for word, and each builds its own fields and
 * picture. Those named Nv are the nuclei programs' own, the same text here.
 *
 * TWO THRESHOLDS, TWO BUTTONS. Local and Global stand at the top of the
 * window, the one in force marked, and only its own fields show under them.
 * Pressing the other swaps the fields and renders with it at once.
 *
 * ONE WINDOW ACROSS THE RENDERS. A re-render, the other threshold and Assess
 * different image leave it up, grayed, and the next showing goes into it
 * (NvOpen). A re-render keeps the picture too, its pixels and overlay replaced
 * in place, so it keeps its place, its zoom and the plane shown (NvPicKept).
 * Another selection is another picture. Accept closes both.
 *
 * THE COLORS ARE THE SMART SETTINGS WINDOWS': the channel in gray, as the
 * threshold saw it, the selection's edge yellow, and the structure filled
 * opaque magenta, which the window's Hide overlay takes off to show the signal
 * under it. Nothing on the screen names the selection or its condition.
 */
var NvOpen = false;
var NvPicKept = false;
var NvPicId = 0;
//What the window's fields were typed as, by position, and the red line a typed value earned (NvField)
var NvTyped = newArray(0);
var NvRefuse = "";
//The picture's title while the next one is drawn
var NV_PIC_BUSY = "Preview - drawing";
//The window's buttons. The loop compares these words
var PV_RERENDER = "Re-render overlay";
var PV_NEXT = "Assess different image";
var PV_ACCEPT = "Accept settings and measure all images";
//The line under Preview's buttons while the kept window waits
var PV_BUSY = "Finding the structure...";
var PV_BUSY_NEXT = "Opening a different image...";
//What the last render found (OsFound, Os3Found): the objects, and the percent of the selection they fill
var OsFoundN = 0;
var OsFoundShare = 0;
//1 when the picture carries the size cutoff's circle
var OsGuideOn = 0;
//The fields' names, for a harness's answers, and their values as the window opened, both in its order
var OsFieldKeys = newArray(0);
var OsShown = newArray(0);

/* The picture "Structure preview", hidden, onto the screen: into the one
 * already up after a re-render of the same selection, else in a window of its
 * own at the top right (PlaceStructurePreview). Leaves batch mode, which
 * disposes of every other hidden image.
 */
function OsPlace() {
    opTitle = "Structure preview";
    if (NvPicKept) {
        NvPicKept = NvPicInPlace(opTitle);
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
    selectWindow(opTitle);
    setBatchMode(false);
    PlaceStructurePreview(opTitle);
    selectWindow(opTitle);
    NvPicId = getImageID();
    //ImageJ rounds the size a window takes, and a row or column of the picture
    //left out puts its zoom marker over the captions, so the whole of it is shown
    opOut = eval("script", "(function() { var i = Packages.ij.WindowManager.getImage(" + d2s(NvPicId, 0) + "), c = (i == null) ? null : i.getCanvas();"
        + " if (c != null) c.setSourceRect(new Packages.java.awt.Rectangle(0, 0, i.getWidth(), i.getHeight())); return ''; })();");
    //A stack's window opens with its slider on the first slice, whichever one it shows
    if (nSlices > 1) {
        opSlice = getSliceNumber();
        setSlice(1);
        setSlice(opSlice);
    }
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

/* One showing of the window, and the button pressed. oaWarn its red lines, and
 * oaSum and oaKey what the render found, a line an entry; oaTexts the sentence
 * under the threshold buttons, Local's then Global's; oaSections the fields,
 * spec text. OsMode is the threshold in force, and comes back the one marked.
 * The fields as typed are left in NvTyped. Every call is kept in the Java
 * property fluoromap.sheet.last, as SheetAsk keeps one.
 *
 * oaScripted is a harness's answer in the operator's place, "" for none, with
 * no window built: lines of <field>=<text> (OsFieldKeys), mode=0 for Local or
 * 1 for Global, and button=<its words>. A field left out keeps its value.
 */
function OsAsk(oaTitle, oaWarn, oaSum, oaKey, oaTexts, oaSections, oaScripted) {
    oaFresh = "true";
    if (NvOpen) oaFresh = "false";
    oaAt = 0;
    if (OsMode == MODE_GLOBAL) oaAt = 1;
    oaWarnText = NvLines(oaWarn);
    oaSumText = NvLines(oaSum);
    oaKeyText = NvLines(oaKey);
    oaWays = NvLines(oaTexts);
    oaPlace = SheetPlace();
    oaSpec = "{title: " + EndOfRunQuote(oaTitle)
        + ", warnings: [" + oaWarnText + "], summary: [" + oaSumText + "], key: [" + oaKeyText + "]"
        + ", modes: {heading: 'Threshold', items: ['Local', 'Global'], texts: [" + oaWays + "], index: " + d2s(oaAt, 0) + "}"
        + ", sections: [" + oaSections + "]"
        + ", fresh: " + oaFresh + ", hide: {label: 'Hide overlay', prefix: 'Structure', beside: true}"
        + ", labels: {rerender: " + EndOfRunQuote(PV_RERENDER) + ", next: " + EndOfRunQuote(PV_NEXT)
        + ", accept: " + EndOfRunQuote(PV_ACCEPT) + ", others: []"
        + ", busy: " + EndOfRunQuote(PV_BUSY) + ", busyNext: " + EndOfRunQuote(PV_BUSY_NEXT) + "}"
        + ", image: " + d2s(NvPicId, 0) + ", channel: 0, lo: [], hi: [], bright: 0"
        + ", room: {key: 'otherstructure', image: " + d2s(NvPicId, 0) + "}"
        + oaPlace + ", scripted: ''}";
    oaCall = "MeasurePreview.show(" + oaSpec + ")";
    oaOld = call("java.lang.System.setProperty", "fluoromap.sheet.last", oaCall);
    oaOut = oaScripted;
    if (oaScripted == "") {
        oaOut = NvCall("(function() { try { return '' + " + oaCall + "; } catch (e) { return 'ERROR|' + e; } })();");
        if (oaOut == "") oaOut = "ERROR|no answer";
    }
    if (oaOut == "CANCEL") {
        close("*");
        exit;
    }
    if (oaOut == "HEADLESS") {
        close("*");
        exit("The preview needs a screen, and this ImageJ is running without one.");
    }
    oaButton = "";
    if (!startsWith(oaOut, "ERROR|")) {
        oaLines = split(oaOut, "\n");
        oaButton = GetStoredParameter(oaLines, "button");
    }
    oaKnown = 0;
    if (oaButton == PV_RERENDER) oaKnown = 1;
    if (oaButton == PV_NEXT) oaKnown = 1;
    if (oaButton == PV_ACCEPT) oaKnown = 1;
    if (oaKnown == 0) {
        NvClose();
        close("*");
        exit("The preview window failed:\n \n" + oaOut);
    }
    //The presses the window stays up for. A harness's answers put none up
    NvOpen = false;
    if (oaScripted == "") {
        if (oaButton == PV_RERENDER) NvOpen = true;
        if (oaButton == PV_NEXT) NvOpen = true;
    }
    oaGot = GetStoredParameter(oaLines, "mode");
    if (oaGot == "0") OsMode = MODE_LOCAL;
    if (oaGot == "1") OsMode = MODE_GLOBAL;
    if (oaScripted == "") {
        //A pattern in brackets keeps an emptied field's place, which a plain separator drops
        oaText = GetStoredParameter(oaLines, "values");
        NvTyped = split(oaText, "(;)");
    } else {
        NvTyped = newArray(OsFieldKeys.length);
        for (oak = 0; oak < OsFieldKeys.length; oak++) {
            NvTyped[oak] = GetStoredParameter(oaLines, OsFieldKeys[oak]);
            if (NvTyped[oak] == "") NvTyped[oak] = OsShown[oak];
        }
    }
    NvRefuse = "";
    return oaButton;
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

/* The fields that belong to one threshold, 0 Local's or 1 Global's, shown under
 * the two buttons only while it is the one marked
 */
function OsWaySection(owWay, owRows) {
    owOut = "{mode: " + d2s(owWay, 0) + ", rows: [" + owRows + "]}";
    return owOut;
}

//One number's row, shown to every digit it holds and at least nvrLeast places
function NvRow(nvrLabel, nvrValue, nvrLeast, nvrUnit, nvrHint) {
    nvrPlaces = ShownPlaces(nvrValue, nvrLeast);
    nvrText = d2s(nvrValue, nvrPlaces);
    nvrOut = "{label: " + EndOfRunQuote(nvrLabel) + ", value: " + EndOfRunQuote(nvrText)
        + ", unit: " + EndOfRunQuote(nvrUnit) + ", hint: " + EndOfRunQuote(nvrHint) + "}";
    return nvrOut;
}

//The automatic methods' dropdown, answering its place in CP_METHODS
function OsMethodRow(omLabel, omHint) {
    omAt = 0;
    for (om = 0; om < CP_METHODS.length; om++) {
        if (OsMethod == CP_METHODS[om]) omAt = om;
    }
    omItems = NvLines(CP_METHODS);
    omOut = "{label: " + EndOfRunQuote(omLabel) + ", items: [" + omItems + "], index: " + d2s(omAt, 0)
        + ", hint: " + EndOfRunQuote(omHint) + "}";
    return omOut;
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

//The method the dropdown answered, or the one in force when it answered none
function OsMethodTyped(otAt) {
    if (otAt >= NvTyped.length) return OsMethod;
    otText = NvTyped[otAt];
    otV = parseInt(otText);
    if (isNaN(otV)) return OsMethod;
    if (otV < 0) return OsMethod;
    if (otV >= CP_METHODS.length) return OsMethod;
    return CP_METHODS[otV];
}

//What the render found, in words, ftWhere the selection or the frame it was found on
function OsFoundText(ftWhere) {
    if (OsFoundN < 1) return ftWhere + ": nothing found";
    ftWhat = RecordCount(OsFoundN, "object", "objects");
    ftOut = ftWhere + ": " + ftWhat + ", " + d2s(OsFoundShare, 1) + "% of the selection";
    return ftOut;
}

/* A call into "Shared scripts/Measurement windows.js", and what it answers. The
 * automated Image processing's window file goes first: the measurement windows
 * build on its buttons and sections.
 */
function NvCall(nvcCode) {
    nvcRoot = getArgument();
    if (nvcRoot == "") exit("Start this from the FluoroMAP main menu.\n \n"
        + ""
        + "It cannot find its windows when it is started any other way.");
    nvcRoot = replace(nvcRoot, "\\\\", "/");
    if (!endsWith(nvcRoot, "/")) nvcRoot = nvcRoot + "/";
    nvcA = nvcRoot + "1 ROI selection/Automated ROI selection/Thresholding windows.js";
    nvcB = nvcRoot + "Shared scripts/Measurement windows.js";
    if (!File.exists(nvcA)) exit("A window script is missing:\n" + nvcA + "\n \n"
        + "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
    if (!File.exists(nvcB)) exit("A window script is missing:\n" + nvcB + "\n \n"
        + "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
    nvcSource = File.openAsString(nvcA) + "\n" + File.openAsString(nvcB);
    nvcAnswer = eval("script", nvcSource + "\n" + nvcCode);
    return nvcAnswer;
}

/* Top right, the whole height: local to this program rather than an edit to
 * the block's PlaceSourceWindow / PlacePreviewWindow, which place half-width
 * panes for every routine. Sized, then measured, then moved: setLocation(x, y,
 * w, h) is a request, so it is measured and placed against the right edge with
 * the two-argument form (craft, Window layout is measured). The preview window
 * then narrows a picture that reaches under it (PictureRoom in Thresholding
 * windows.js).
 */
function PlaceStructurePreview(title) {
    if (!isOpen(title)) return;
    selectWindow(title);
    pcW = screenWidth * 0.60;
    pcH = screenHeight * 0.92;
    setLocation(screenWidth - pcW, 0, pcW, pcH);
    getLocationAndSize(pcX, pcY, pcActualW, pcActualH);
    setLocation(screenWidth - pcActualW, 0);
}


// =====================================================================
//              The preview, on two frames of a series
// =====================================================================

/* The two frames of a series of dfN the preview shows side by side: one drawn at
 * random from the first third of its frames (VisFrame), one from the last
 * third (VisFrameLate). Settings that hold while the signal is bright can fail
 * once it has faded, and one frame alone never shows that. dfAvoid is the
 * early frame shown before, not drawn again where the third holds another.
 */
function OsDrawFrames(dfN, dfAvoid) {
    dfThird = floor(dfN / 3);
    if (dfThird < 1) dfThird = 1;
    VisFrame = dfAvoid;
    for (dfTry = 0; dfTry < 50; dfTry++) {
        dfPick = floor(random * dfThird);
        if (dfPick > dfThird - 1) dfPick = dfThird - 1;
        VisFrame = 1 + dfPick;
        if (VisFrame != dfAvoid) break;
    }
    dfPick = floor(random * dfThird);
    if (dfPick > dfThird - 1) dfPick = dfThird - 1;
    VisFrameLate = dfN - dfPick;
}

/* The pictures "Structure preview 1" and "Structure preview 2", of one size, as
 * one, "Structure preview", each under its caption: side by side, or one over
 * the other where that shows them larger. On a z stack one slider moves both
 * through their planes together. Every entry of their overlays comes along,
 * moved with its picture, and keeps its name and its plane.
 */
function OsPairPreviews(ppOne, ppTwo) {
    selectImage("Structure preview 1");
    ppA = getImageID();
    ppAt = getSliceNumber();
    ppN = nSlices;
    ppW = getWidth();
    ppH = getHeight();
    selectImage("Structure preview 2");
    ppB = getImageID();
    ppGap = maxOf(4, round(ppW / 40));
    ppFont = maxOf(9, round(ppW / 18));
    ppBand = round(ppFont * 1.7);
    ppTall = ppH + ppBand;
    //The room beside the preview window, about 880 wide
    ppBoxW = maxOf(screenWidth - 880, screenWidth * 0.40);
    ppBoxH = screenHeight * 0.92;
    ppAcross = minOf(ppBoxW / (2 * ppW + ppGap), ppBoxH / ppTall);
    ppDown = minOf(ppBoxW / ppW, ppBoxH / (2 * ppTall + ppGap));
    ppDx = 0;
    ppDy = 0;
    if (ppAcross >= ppDown) ppDx = ppW + ppGap;
    else ppDy = ppTall + ppGap;
    close("Structure preview");
    newImage("Structure preview", "RGB black", ppW + ppDx, ppTall + ppDy, ppN);
    ppD = getImageID();
    ppOut = eval("script", "(function() { var WM = Packages.ij.WindowManager;"
        + " var d = WM.getImage(" + d2s(ppD, 0) + "), from = [WM.getImage(" + d2s(ppA, 0) + "), WM.getImage(" + d2s(ppB, 0) + ")];"
        + " if (d == null || from[0] == null || from[1] == null) return 'gone';"
        + " var dx = [0, " + d2s(ppDx, 0) + "], dy = [" + d2s(ppBand, 0) + ", " + d2s(ppBand + ppDy, 0) + "];"
        + " var ov = new Packages.ij.gui.Overlay();"
        + " for (var s = 0; s < 2; s++) {"
        + " for (var k = 1; k <= " + d2s(ppN, 0) + "; k++) d.getStack().getProcessor(k | 0).insert(from[s].getStack().getProcessor(k | 0), dx[s] | 0, dy[s] | 0);"
        + " var o = from[s].getOverlay(); if (o == null) continue;"
        + " for (var i = 0; i < o.size(); i++) { var r = o.get(i | 0).clone(); r.translate(dx[s], dy[s]); ov.add(r); } }"
        + " d.setOverlay(ov); return 'ok'; })();");
    if (ppOut != "ok") exit("The preview's two frames could not be joined:\n" + ppOut);
    close("Structure preview 1");
    close("Structure preview 2");
    selectImage(ppD);
    setFont("SansSerif", ppFont, "antialiased");
    setColor(255, 255, 255);
    ppBase = ppBand - round(ppFont * 0.4);
    Overlay.drawString(ppOne, 2, ppBase);
    Overlay.drawString(ppTwo, ppDx + 2, ppDy + ppBase);
    Overlay.show;
    if (ppN > 1) setSlice(ppAt);
}

/* THE PREVIEW, until the operator moves on: Other structure 3D's window and
 * picture (Os3BuildPreview), on two frames of a series side by side, an early
 * one and a late one (OsDrawFrames, OsPairPreviews), so the settings are seen
 * to hold before and after the signal fades. One slider moves both through
 * their planes together. The threshold is worked out on
 * each of them by itself, as the pass works it out on every frame. Assess
 * different image draws another series (Os4HandleNav), and with one series
 * another two of its frames.
 *
 * With one mask for every frame (D8) the picture is the series' mean over
 * time, which the mask is found on, and nothing is measured.
 *
 * A value that is not a number in its range keeps the one before it, said in
 * red on the next showing, and Accept with one shows the window again. A
 * harness answers through OtherStructure3DTDetectScripted, one answer per
 * showing, the showings separated by "|" (OsAsk has the form).
 */
function Os4StructureVisualization() {
	svAnswers = newArray(0);
	if (OtherStructure3DTDetectScripted != "") svAnswers = split(OtherStructure3DTDetectScripted, "|");
	svAt = 0;
	Checkpoint = OS_VISUALIZING;
	//Read by Os4HandleNav, so it does not load a new series on the pass that leaves the loop
	MeasureCheckpoint = "Measurement";
	ImageNav = "Re-render image";
	if (FixedMask == 1) PV_ACCEPT = "Accept settings and save the masks";
	Os3RowAt = -1;
	while (Checkpoint == OS_VISUALIZING) {
		setBatchMode(true);
		svAlert = Os4DrawPreview();
		OsPlace();

		svKey = "magenta = " + OsName + ", yellow = selection edge";
		if (OsGuideOn == 1) svKey = svKey + ", cyan circle = size cutoff";
		svKey = svKey + ", white marks = where the side view is cut";
		svTexts = newArray("Compares each voxel with its surroundings in 3D. For a sparse, bright structure on an uneven background",
			"One automatic cutoff for the whole selection, worked out again on each frame. For a large, continuous structure");
		if (FixedMask == 1) svTexts[1] = "One automatic cutoff for the whole selection. For a large, continuous structure";
		svSections = Os3PreviewFields();
		svScripted = "";
		if (svAt < svAnswers.length) {
			svScripted = svAnswers[svAt];
			svAt = svAt + 1;
		}
		svButton = OsAsk(OsName + " - Channel " + d2s(OsChannel, 0) + " preview", newArray(svAlert, NvRefuse), PairFound, newArray(svKey, ""),
			svTexts, svSections, svScripted);
		Os3TakePreview();
		//A harness's answer is not asked again, which would loop
		if (NvRefuse != "") {
			if (svScripted != "") {
				close("*");
				exit(NvRefuse);
			}
		}
		ImageNav = "Re-render image";
		if (svButton == PV_NEXT) ImageNav = "Assess different image";
		if (svButton == PV_ACCEPT) {
			if (NvRefuse == "") Checkpoint = MeasureCheckpoint;
		}

		//Hidden again ahead of anything that might open a series, which would flash up un-previewed
		svAgain = 0;
		if (svButton == PV_RERENDER) svAgain = 1;
		NvLeave("Structure preview", svAgain);
		Os3CloseWork();
		Os4HandleNav();
	}
	NvClose();
	Os3CloseWork();
	close("*");
}

/* The picture "Structure preview" of series VisIndex: its frames VisFrame and
 * VisFrameLate as one (OsPairPreviews), or its mean over time with one mask for
 * every frame. What each was found to hold is left in PairFound, a line each.
 * Returns the window's red line, "" when the structure was found on every one.
 * The side views of both are cut along one row, the first frame's.
 * The first frame may be open as Original Image already, and the series is
 * opened once for both.
 */
function Os4DrawPreview() {
	dpFrames = newArray(VisFrame, VisFrameLate);
	dpNames = newArray("Frame " + d2s(VisFrame, 0) + " of " + d2s(VisFrames, 0), "Frame " + d2s(VisFrameLate, 0) + " of " + d2s(VisFrames, 0));
	dpN = 2;
	if (FixedMask == 1) {
		dpN = 1;
		dpNames[0] = "Mean of " + d2s(VisFrames, 0) + " frames";
	}
	PairFound = newArray("", "");
	dpAlert = "";
	dpGuide = 0;
	for (dp = 0; dp < dpN; dp++) {
		if (!isOpen("Original Image")) Os4OpenFrame(VisIndex, dpFrames[dp], 0);
		dpMask = Os3Thresholding(1);
		Os3Found(dpMask);
		PairFound[dp] = OsFoundText(dpNames[dp]);
		dpWhat = "";
		if (MaskEmpty) dpWhat = "Nothing above the size cutoff on " + toLowerCase(dpNames[dp]);
		if (dpMask == "") dpWhat = dpNames[dp] + " could not be thresholded: " + OsFailReason;
		if (dpWhat != "") {
			if (dpAlert != "") dpAlert = dpAlert + ". ";
			dpAlert = dpAlert + dpWhat;
		}
		Os3BuildPreview(dpMask);
		if (OsGuideOn == 1) dpGuide = 1;
		close("Original Image");
		if (dpN == 2) {
			selectWindow("Structure preview");
			rename("Structure preview " + d2s(dp + 1, 0));
			//The next frame's threshold starts with none of this one's images
			Os3CloseWork();
		}
	}
	close("Structure Series");
	OsGuideOn = dpGuide;
	if (dpN == 2) OsPairPreviews(dpNames[0], dpNames[1]);
	return dpAlert;
}

/* Assess different image: another series and other frames, the first opened
 * hidden as Original Image for the next showing (Os3HandleNav opens a 3D
 * selection through Open3DImage, which refuses a time axis). Nothing on the
 * pass that leaves the loop.
 */
function Os4HandleNav() {
	if (ImageNav != "Assess different image") return;
	if (Checkpoint == MeasureCheckpoint) return;
	//Its own row for the side views (Os3ChooseRow)
	Os3RowAt = -1;
	Os4ShowAnother(VisIndex);
}

/* WHAT ONE FRAME TAKES, for the time the readouts sheet says (Os4NeedsText),
 * at the settings the preview left: the series last shown opened
 * hidden (timed, RefOpenMs), the frame shown cut out (FrameAs3D) and its
 * background read, then the detection (Os3Thresholding, its preview's base
 * kept as there, so nothing is counted for the run) and the regions
 * measured on the structure's channel (Os3StackEnds, Os3MeasureParts), timed
 * together (RefFrameMs). Everything closed after; BuildOsColumns sets the
 * channels measured again before the pass.
 */
function Os4TimeFrame() {
	setBatchMode(true);
	close("*");
	CleanName = NameList[VisIndex];
	tfT0 = getTime();
	open(PathList[VisIndex]);
	RefOpenMs = getTime() - tfT0;
	RefIndex = VisIndex;
	rename("Series Image");
	tfId = getImageID();
	getDimensions(tfW, tfH, tfC, tfZ, tfT);
	BuildTimecourseChannelPositions(tfC);
	tfAt = VisFrame;
	if (tfAt < 1) tfAt = 1;
	if (tfAt > tfT) tfAt = tfT;
	tfOk = FrameAs3D(tfId, tfAt);
	selectImage(tfId);
	close();
	RefFrameMs = 0;
	if (tfOk == 0) {
		close("*");
		return;
	}
	Read3DBackground();
	tfT1 = getTime();
	tfMask = Os3Thresholding(1);
	if (tfMask != "") {
		MeasureChans = newArray(1);
		MeasureChans[0] = OsChannel;
		Os3StackEnds();
		Os3MeasureParts(1);
	}
	RefFrameMs = getTime() - tfT1;
	Os3CloseWork();
	close("*");
}

/* What the run will take, in words for the readouts sheet: the memory the
 * largest selection needs of what ImageJ can use (Memory4DText), the
 * selections left out as too large, and the time: every selection's opening
 * at the reference selection's rate (bytes a millisecond, RefOpenMs) and every
 * frame's detection and measuring at the reference frame's (voxels a
 * millisecond, RefFrameMs), each scaled by the selection's size. An estimate,
 * said as one, a little more for each channel measured past the first.
 */
function Os4NeedsText() {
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
	inTime = "Finding and measuring the structure on every frame takes under a minute";
	if (inMin >= 1) inTime = "Finding and measuring the structure on every frame takes about " + d2s(round(inMin + 0.4999), 0) + " min";
	inTime = inTime + ", a little more for each channel measured";
	inOut = inOut + "\n" + inTime;
	return inOut;
}


// =====================================================================
//       The readouts sheet, the clock and the columns over time
// =====================================================================

/* THE READOUTS SHEET, asked last, before the first series: Other structure
 * 3D's readouts sheet (Os3ReadoutsSheet) with the time series' rows, top to
 * bottom: the Output row (the block's OutputRow: Population, Per object, a row
 * per object per frame, or Time traces, a row per frame); the nine readouts,
 * three boxes each (ReadoutRows), the mask boxes greyed without a mask; the
 * channels the intensity readouts are measured on and Subtract background,
 * each set in under them and greyed until one is ticked; Timing, Timecourse's
 * clock and frame interval; Over time, the block's eight summaries
 * (OverTimeRows), Mean and Slope open, its sentence naming both rates, since
 * the sheet does not redraw while it is open; and last the block's Objects on
 * the stack's first or last plane (StackEndRow, Os3EdgeBlank). Above them,
 * what the run needs in memory and time (Os4NeedsText). Measure, and Save
 * masks only, which saves every series' <Name>_Mask and measures nothing
 * (MasksOnly).
 *
 * The boxes open as Other structure 3D's, or as Repeat analysis applied them.
 * Measure with no readout, an intensity readout and no channel, no summary,
 * or a frame interval that is not a number above 0 shows the sheet again with
 * its red line and every answer as left. A harness answers through
 * OtherStructure3DTReadoutsScripted (output=1, r<k>=1,0,1, channels=0,1,
 * background=1, clock=0, interval=2, overtime=1,0,0,0,0,0,0,1, stackend=1,
 * button=Measure), and a refused answer stops the run.
 */
function Os4ReadoutsSheet() {
	rdTicks = Array.concat(newArray(0), OrOn);
	if (MeasureMask != "") {
		for (rd = 0; rd < rdTicks.length; rd++) {
			rdA = ReadoutPart(rdTicks[rd], 0);
			if (rdA == 1) rdTicks[rd] = "1,1,1";
		}
	}
	rdChans = newArray(ChannelsDetected);
	rdBg = 1;
	rdKind = "population";
	rdOver = "";
	rdClockModes = newArray(CLOCK_SECONDS, CLOCK_FRAMES);
	rdIxClock = 0;
	rdIntervalStart = MetaFrameIntervalS;
	if (rdIntervalStart <= 0) rdIntervalStart = 1;
	rdIntervalPlaces = 4;
	//A recorded interval under 0.01 s shows every decimal it needs: 0.00125 at four reads 0.0013, 4% off
	if (rdIntervalStart < 0.01) rdIntervalPlaces = ShownPlaces(rdIntervalStart, 4);
	if (AppliedOn == 1) {
		if (AppliedReads.length == OrId.length) rdTicks = AppliedReads;
		rdChans = AppliedChans;
		rdBg = AppliedBackground;
	}
	if (AppliedOutput != "") rdKind = AppliedOutput;
	if (AppliedOverTime != "") rdOver = AppliedOverTime;
	if (AppliedClock != "") rdIxClock = TcSheetIndexOf(rdClockModes, AppliedClock);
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
	//The stack-end row opens on Measure them as found, or on what Repeat analysis applied
	rdEdge = AppliedEdgeBlank;
	//The intensity readouts' rows, which the channels and the background need
	rdNeeds = "";
	for (rd = 0; rd < OrId.length; rd++) {
		if (OrChan[rd] != 1) continue;
		if (rdNeeds != "") rdNeeds = rdNeeds + "|";
		rdNeeds = rdNeeds + "r" + d2s(rd, 0);
	}
	rdNote = "The size readouts describe the selection and the structure. The intensity readouts are measured in both on each channel you choose, one row per selection "
		+ "per channel\nEach readout is measured on every frame, through every plane inside the same outline, and each summary ticked under Over time becomes a column. The stack-end flag becomes the number of frames where it is 1";
	if (MeasureMask != "") rdNote = rdNote + "\nIn mask and Outside mask measure the parts of the selection and the structure inside and outside " + MeasureMask + " on each frame";
	if (MergedSelections > 0) {
		rdNote = rdNote + "\nSeries merged from separate files have no frame interval, so they are skipped (" + d2s(MergedSeriesCount, 0) + " of these " + d2s(MergedSeriesCount + NativeSeriesCount, 0)
			+ ")";
	}
	rdNeedsText = Os4NeedsText();
	rdNote = rdNote + "\n" + rdNeedsText;
	rdSlopeWords = "Slope is per minute, or per frame in Frame numbers only";
	rdTitle = MeasureName + " - readouts";
	rdRefuse = "";
	rdDone = 0;
	while (rdDone == 0) {
		//The Output row first, the central option (the block's OutputRow)
		rdRows = OutputRow(1, 1, 0, rdKind);
		rdRow = ReadoutRows(OrLabel, OrHead, OrText, rdTicks);
		rdRows = rdRows + ", " + rdRow;
		rdChanRow = ChannelSheetRow("channels", "Measure these channels",
			"The intensity readouts are measured on each channel chosen, a row each. The size readouts are the same on every row",
			1, rdChans, 0, "Choose a channel to measure first");
		rdChanRow = replace(rdChanRow, "kind: 'buttons',",
			"kind: 'buttons', indent: true, needs: '" + rdNeeds + "', needsText: 'For the intensity readouts, so it needs one of them ticked',");
		rdRows = rdRows + ", " + rdChanRow;
		rdBgRow = Os3BackgroundRow(rdBg, rdNeeds);
		if (rdBgRow != "") rdRows = rdRows + ", " + rdBgRow;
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
		//Objects on the stack's first or last plane, measured as found or their size left blank (the block's)
		rdEdgeRow = StackEndRow(rdEdge);
		rdRows = rdRows + ", " + rdEdgeRow;
		rdSpec = "{ title: " + EndOfRunQuote(rdTitle) + ", note: " + EndOfRunQuote(rdNote)
			+ ", banner: '', refuse: " + EndOfRunQuote(rdRefuse)
			+ ", rows: [" + rdRows + "], buttons: [ { label: 'Measure', check: true }, { label: 'Save masks only', check: false } ]";
		rdPlace = SheetPlace();
		rdSpec = rdSpec + rdPlace + " }";
		rdOut = SheetAsk("OptionsSheet.show(" + rdSpec + ")", OtherStructure3DTReadoutsScripted);
		rdLines = split(rdOut, "\n");
		rdButton = GetStoredParameter(rdLines, "button");
		OsOutput = OutputChoice(rdLines, 1, 1, 0);
		ReadTicks = ReadoutTicks(rdLines, OrId.length);
		MeasureThis = ChannelRowTicks(rdLines, "channels");
		Os3BackgroundRead(rdLines);
		OverTimeTick = OverTimeTicks(rdLines);
		rdIxClock = TcSheetIndexRead(rdLines, "clock", rdClockModes.length, rdIxClock);
		rdTxInterval = GetStoredParameter(rdLines, "interval");
		rdV = parseFloat(rdTxInterval);
		FrameIntervalS = rdV;
		Os3EdgeBlank = StackEndChoice(rdLines);
		MasksOnly = 0;
		if (rdButton == "Save masks only") MasksOnly = 1;
		rdIntensity = 0;
		rdCount = 0;
		for (rd = 0; rd < OrId.length; rd++) {
			rdOn = ReadoutPart(ReadTicks[rd], 0) + ReadoutPart(ReadTicks[rd], 1) + ReadoutPart(ReadTicks[rd], 2);
			rdCount = rdCount + rdOn;
			if (OrChan[rd] == 1) {
				if (rdOn > 0) rdIntensity = 1;
			}
		}
		rdChosen = 0;
		for (rd = 0; rd < ChannelsDetected; rd++) {
			if (MeasureThis[rd] == 1) rdChosen++;
		}
		/* NO READOUT AND NO SUMMARY IS ALWAYS INCLUDED.
		 * Save masks only measures nothing, so it is refused nothing.
		 */
		rdRefuse = "";
		if (MasksOnly == 0) {
			if (rdCount == 0) rdRefuse = "Tick a readout to measure first";
			else if (rdIntensity == 1) {
				if (rdChosen == 0) rdRefuse = "Choose a channel to measure first";
			}
			if (rdRefuse == "") {
				rdOverN = OverTimeCount(OverTimeTick);
				if (rdOverN == 0) rdRefuse = "Tick a summary under Over time first";
			}
			if (rdRefuse == "") {
				if (isNaN(rdV) || rdV <= 0) rdRefuse = "Time between frames must be a number above 0";
			}
		}
		rdDone = 1;
		if (rdRefuse != "") {
			if (OtherStructure3DTReadoutsScripted != "") {
				close("*");
				exit(rdRefuse);
			}
			rdDone = 0;
			rdKind = OsOutput;
			rdTicks = ReadTicks;
			rdChans = MeasureThis;
			rdBg = Os3Subtract;
			rdOver = OverTimeTick;
			rdEdge = Os3EdgeBlank;
		}
	}
	ClockMode = rdClockModes[rdIxClock];
	/* Save masks only measures nothing, so nothing measured is recorded as
	 * ticked, and the run's mask is let go: the settings go to _Measurement -
	 * <Name> 3D T/, beside the masks.
	 */
	if (MasksOnly == 1) {
		MeasureMask = "";
		MeasureMaskFrom = "";
		OsOutput = "population";
		for (rd = 0; rd < OrId.length; rd++) ReadTicks[rd] = "0,0,0";
		MeasureThis = newArray(ChannelsDetected);
		Os3Subtract = 0;
		Os3EdgeBlank = 0;
	}
	//The background acts on the intensity readouts alone
	if (rdIntensity == 0) Os3Subtract = 0;
}

/* The clock and the columns, settled once whichever way the sheet was answered
 * (Os4ReadoutsSheet, or a repeat, Os4RepeatApply): frame order or seconds, the
 * rate a slope is multiplied to (60 for per minute, 1 for per frame), where
 * the interval came from; then Other structure 3D's per-frame columns
 * (BuildOsColumns, which also settles the channels measured) and the columns
 * over time from them (Os4BuildColumns). A repeat takes the interval these
 * series record (RepeatFrameInterval).
 */
function Os4Settle() {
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
	BuildOsColumns();
	Os4BuildColumns();
}

/* THE COLUMNS OVER TIME, fixed before the first row, from Other structure 3D's
 * per-frame columns (BuildOsColumns: each readout, in the catalogue's order,
 * each of its regions, each part ticked): for each of those, each summary
 * ticked (OverTimeNames' order), the block's ReadoutColumn(OverTimeColumn(stem,
 * k, frames), part), so ER_Volume_Mean_um3_3D,
 * ER_Object_Count_Slope_per_min_3D,
 * Selection_Mean_Intensity_Slope_in_<Mask>_per_frame_3D. THE STACK-END FLAG,
 * a 1 or a 0 on each frame, is no trend to summarise: its one column per part
 * ticked is the frames it is 1 on, QC_Touches_Stack_End_Frame_Count_3D
 * (OS4_EDGE_FRAMES, TColSum -2). Then the accounting, always written:
 * Frame_Count_3D, the frames thresholded, and each part's
 * Frame_Count_in_<Mask>_3D where a readout is ticked for it, its frames with a
 * voxel. Beside each column its slot in the per-frame values (TColSlot, -1 a
 * frame count), its summary and its part. PartWant says which parts a readout
 * is ticked for; TrStem and TrSlot the traces' columns, each region of each
 * readout ticked in any part, part-free since a traces row says its part.
 */
function Os4BuildColumns() {
	TColName = newArray(0);
	TColSlot = newArray(0);
	TColSum = newArray(0);
	TColPart = newArray(0);
	PartWant = newArray(3);
	TrStem = newArray(0);
	TrSlot = newArray(0);
	if (MasksOnly == 1) return;
	for (tc = 0; tc < ColName.length; tc++) {
		tcK = ColRead[tc];
		tcLetter = ColRegion[tc];
		tcP = ColPart[tc];
		PartWant[tcP] = 1;
		tcRegions = OrRegions[tcK];
		tcRi = indexOf(tcRegions, tcLetter);
		tcSlot = (tcK * 2 + tcRi) * 3 + tcP;
		tcId = OrId[tcK];
		if (tcId == "touch") {
			tcFlag = ReadoutColumn(OS4_EDGE_FRAMES, tcP);
			TColName = Array.concat(TColName, tcFlag);
			TColSlot = Array.concat(TColSlot, tcSlot);
			TColSum = Array.concat(TColSum, -2);
			TColPart = Array.concat(TColPart, tcP);
			continue;
		}
		tcStems = OsReadoutCols(tcK);
		tcStem = tcStems[tcRi];
		for (ts = 0; ts < 8; ts++) {
			tsOn = ReadoutPart(OverTimeTick, ts);
			if (tsOn != 1) continue;
			tsCol = OverTimeColumn(tcStem, ts, FrameOrderOnly);
			tsName = ReadoutColumn(tsCol, tcP);
			TColName = Array.concat(TColName, tsName);
			TColSlot = Array.concat(TColSlot, tcSlot);
			TColSum = Array.concat(TColSum, ts);
			TColPart = Array.concat(TColPart, tcP);
		}
	}
	TColName = Array.concat(TColName, "Frame_Count_3D");
	TColSlot = Array.concat(TColSlot, -1);
	TColSum = Array.concat(TColSum, -1);
	TColPart = Array.concat(TColPart, 0);
	for (tp = 1; tp < 3; tp++) {
		if (PartWant[tp] != 1) continue;
		tpCol = ReadoutColumn("Frame_Count_3D", tp);
		TColName = Array.concat(TColName, tpCol);
		TColSlot = Array.concat(TColSlot, -1);
		TColSum = Array.concat(TColSum, -1);
		TColPart = Array.concat(TColPart, tp);
	}
	for (tk = 0; tk < OrId.length; tk++) {
		tkOn = OsReadoutTicked(OrId[tk]);
		if (tkOn != 1) continue;
		tkStems = OsReadoutCols(tk);
		tkId = OrId[tk];
		if (tkId == "touch") tkStems = newArray(OrSuffix[tk]);
		for (tr = 0; tr < tkStems.length; tr++) {
			TrStem = Array.concat(TrStem, tkStems[tr]);
			tkSlot = (tk * 2 + tr) * 3;
			TrSlot = Array.concat(TrSlot, tkSlot);
		}
	}
}


// =====================================================================
//                            Measurement
// =====================================================================

/* ONE SERIES: open it and hold it to what every series must be
 * (Series4DUsable); then on every frame, cut out as a 3D selection
 * (FrameAs3D) with that frame's background (Read3DBackground), the structure
 * found over the whole column (Os3Thresholding), its objects added into that
 * frame of the series' <Name>_Mask (Os4AddLabels), and, unless the run saves
 * masks only, the objects on the stack's ends found (Os3StackEnds), every
 * region of every part measured (Os3MeasureParts) and its values kept for the
 * frame (Os4RecordFrame), with Per object its objects' rows (Os4ObjectRows).
 * Then the mask saved, every plane and frame, and one row per channel
 * measured (Os4BuildRow) and, with Time traces, its frames (WriteTraceRows).
 *
 * SKIPPED AND COUNTED, NEVER MEASURED ON A GUESS: a series that is not one
 * this program reads (Series4DUsable), one at another rate than the first in
 * seconds, one without the mask the run measures in, and, while the
 * background is taken off, one whose background does not read on a channel
 * measured on some frame (RecordBackgroundSkip). The last three are still
 * thresholded on every frame and their <Name>_Mask saved, as Other structure
 * 3D saves a selection's mask before it asks for anything else. A frame that
 * cannot be thresholded has no value and an empty frame in the mask, counted;
 * a series with no frame thresholded is skipped by name and saves nothing.
 * With one mask for every frame (D8) the structure is found once, on the
 * series' mean over time, and nothing is measured (Os4Fixed).
 */
function MeasureOne(moIndex) {
	CleanName = NameList[moIndex];
	close("*");
	OpenZipPlain(PathList[moIndex]);
	//The block's name for the selection open now, which its mask functions read
	rename("Original Image");
	getDimensions(moW, moH, moC, moZ, moT);
	moGood = Series4DUsable();
	if (moGood == 0) return;

	/* WHETHER ITS FRAMES WERE REGISTERED (Setup's drift correction): the
	 * block's DriftStateOf, read while the series is current and tallied once
	 * it is measured, or masked in a Save masks only run, for the settings'
	 * Frames registered (DriftSetting) and the end-of-run note (DriftNote).
	 * Said, never stopped for.
	 */
	moDrift = DriftStateOf();

	/* MEASURED, OR ITS MASK SAVED ALONE. Every series at the rate the first was,
	 * in seconds: the clock is one interval for the run. Within 1%, Timecourse's
	 * rule. Frame order keeps no clock to get wrong, and Save masks only measures
	 * nothing.
	 */
	moMeasure = 1;
	if (MasksOnly == 1) moMeasure = 0;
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

	//Channel identity, by the slice labels at z = 1, t = 1
	BuildTimecourseChannelPositions(moC);

	//ONE MASK FOR EVERY FRAME (D8): the structure found once, on the series' mean over time
	if (FixedMask == 1) {
		Os4Fixed(moIndex, moDrift);
		return;
	}

	/* IN A MASK, the selection's own, with its planes and frames: one not saved,
	 * or not fitting the series, skips it by name and counts it (OpenRunMask,
	 * Timecourse's). Held whole, each frame's planes cut from it as "Selection
	 * Mask", which Os3MeasureParts reads.
	 */
	moMasked = 0;
	if (moMeasure == 1) {
		moMasked = OpenRunMask(moIndex);
		if (moMasked < 0) moMeasure = 0;
		if (moMasked == 1) {
			selectImage("Selection Mask");
			rename(OS4_SERIES_MASK);
		}
	}

	//A voxel size other than the first measured selection's, counted and named (I3NoteVoxel)
	selectImage("Original Image");
	getVoxelSize(moVw, moVh, moVd, moUnit);
	if (moMeasure == 1) I3NoteVoxel(moVw, moVh, moVd);

	//The series under its own title: FrameAs3D makes each frame Original Image
	selectImage("Original Image");
	run("Select None");
	rename("Series Image");
	moSeries = getImageID();
	//The series' <Name>_Mask, every plane and frame, each frame's objects added in as they are labelled
	newImage(OS4_LABELS, "16-bit black", moW, moH, 1, moZ, moT);

	//Every value of every frame NaN until measured (Os4RecordFrame); the parts' voxels 0
	moRows = MeasureChans.length;
	if (moRows < 1) moRows = 1;
	TraceFrames = moT;
	PartFrameCount = moT;
	TraceVals = newArray(moRows * OS4_SLOTS * moT);
	Array.fill(TraceVals, NaN);
	PartPixels = newArray(2 * moT);
	ObjectRowList = newArray(0);
	SeriesObjectRows = 0;
	moDone = 0;
	moFailed = 0;
	moFailWhy = "";
	moNothing = 0;
	moEdgeObj = 0;
	moEdgeFrames = 0;
	moBgLost = 0;
	for (mt = 1; mt <= moT; mt++) {
		moOk = FrameAs3D(moSeries, mt);
		if (moOk == 0) {
			close("*");
			exit("Other structure 3D T could not cut frame " + d2s(mt, 0) + " out of this series:\n" + CleanName);
		}
		//This frame's background, its z stack field background cut to the frame: the hot-pixel guard's, and the readouts' when it is taken off
		Read3DBackground();
		moMask = Os3Thresholding(0);
		if (moMask == "") {
			moFailed++;
			if (moFailWhy == "") moFailWhy = OsFailReason;
			Os3CloseWork();
			close("Original Image");
			continue;
		}
		moDone++;
		if (MaskEmpty) moNothing++;
		//The frame's objects, numbered 1..N in raster order (OS3_LABELS), into that frame of the mask
		if (Os3Objects > 0) Os4AddLabels(mt, moZ);

		/* TAKING THE BACKGROUND OFF: every channel measured needs this frame's.
		 * One that does not read leaves the series measured on no frame, skipped
		 * by name once its mask is saved, rather than measured on another footing
		 * on some frames.
		 */
		if (moMeasure == 1) {
			if (Os3Subtract == 1) {
				for (mb = 0; mb < MeasureChans.length; mb++) {
					mbCh = MeasureChans[mb];
					if (isNaN(BgSub3D[mbCh - 1])) moBgLost = 1;
				}
				if (moBgLost == 1) moMeasure = 0;
			}
		}
		if (moMeasure == 1) {
			moParts = 1;
			if (moMasked == 1) {
				//This frame's planes of the run's mask, 0/255, as Selection Mask
				moParts = 3;
				selectImage(OS4_SERIES_MASK);
				run("Select None");
				run("Duplicate...", "title=[Selection Mask] duplicate frames=" + d2s(mt, 0));
			}
			//The objects on the stack's first or last plane, then every part
			Os3StackEnds();
			Os3MeasureParts(moParts);
			Os4RecordFrame(mt);
			if (Os3TouchN > 0) {
				moEdgeFrames++;
				moEdgeObj = moEdgeObj + Os3TouchN;
			}
			if (OsOutput == "objects") Os4ObjectRows(mt);
		}
		Os3CloseWork();
		close("Original Image");
	}
	FramesSeen = FramesSeen + moT;

	//Not one frame thresholded: skipped by name, and nothing saved, as Other structure 3D skips a selection
	if (moDone == 0) {
		SeriesUnthresholded++;
		if (moMeasure == 1 || MasksOnly == 1) {
			moWhy = "could not be thresholded on any frame: " + moFailWhy;
			SkipCell(moWhy);
			UnthresholdedSkipped++;
		}
		FramesFailed = FramesFailed + moFailed;
		close(OS4_LABELS);
		close(OS4_SERIES_MASK);
		return;
	}
	SeriesThresholded++;
	FramesThresholded = FramesThresholded + moDone;
	FramesNothing = FramesNothing + moNothing;
	if (moFailed > 0) {
		FramesFailed = FramesFailed + moFailed;
		moFailLine = CleanName + " - " + d2s(moFailed, 0) + " of " + d2s(moT, 0) + " frames: " + moFailWhy;
		if (FramesFailedSeries < 12) {
			if (FramesFailedNames == "") FramesFailedNames = moFailLine;
			else FramesFailedNames = FramesFailedNames + "\n" + moFailLine;
		}
		if (FramesFailedSeries == 12) FramesFailedNames = FramesFailedNames + "\n...and more";
		FramesFailedSeries++;
	}

	/* <NAME>_MASK, EVERY PLANE AND FRAME, ALWAYS: saved with the series as
	 * Original Image, whose size, planes, frames, calibration and stamps the
	 * block's SaveSelectionMask copies, and cleared outside the fixed outline on
	 * every plane and frame
	 */
	selectImage(moSeries);
	rename("Original Image");
	moSaved = SaveSelectionMaskHere(OS4_LABELS, OsMaskName, OsChannel, moIndex);
	if (moSaved == 1) MasksSaved++;
	else MasksUnsaved++;
	close(OS4_LABELS);
	close(OS4_SERIES_MASK);
	if (moBgLost == 1) RecordBackgroundSkip(CleanName);
	//The drift tally: the series measured, or masked when only masks are saved
	moTally = moMeasure;
	if (MasksOnly == 1) moTally = 1;
	if (moTally == 1) {
		if (moDrift == "Registered") DriftReg++;
		else if (moDrift == "Partly registered") DriftPart++;
		else if (moDrift == "Not measured") DriftNot++;
		else if (moDrift == "Off") DriftOff++;
		else DriftNone++;
	}
	if (moMeasure == 0) return;

	//Each frame's time, the clock the slopes are taken against (ClockAt)
	SeriesFramesDone = moDone;
	Os4Clock = newArray(moT);
	for (mc = 0; mc < moT; mc++) {
		mcAt = ClockAt(mc);
		Os4Clock[mc] = mcAt;
	}
	for (mr = 0; mr < moRows; mr++) {
		Os4BuildRow(mr);
		WriteTraceRows(mr);
	}
	//The series' per-object rows, joined once and written once it is measured: a string added to row by row
	//is copied whole at every add, and here it would hold every object of every frame
	if (SeriesObjectRows > 0) ExtraFileRow(ObjectPath, String.join(Array.trim(ObjectRowList, SeriesObjectRows), "\n"));
	ObjectRows = ObjectRows + SeriesObjectRows;
	if (moEdgeObj > 0) Os4NoteEdge(moEdgeObj, moEdgeFrames, moT);
	FramesMeasured = FramesMeasured + moT;
	CellsMeasured++;
}

/* Frame alFrame's objects, OS3_LABELS (a stack of the frame's alZ planes,
 * labelled 1..N), added plane by plane into that frame of OS4_LABELS, whose
 * planes there are 0: imageCalculator without "stack" works on each image's
 * current plane, so each frame's numbers are kept as they are.
 */
function Os4AddLabels(alFrame, alZ) {
	selectImage(OS3_LABELS);
	alSrc = getImageID();
	selectImage(OS4_LABELS);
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

/* ONE MASK FOR EVERY FRAME of the series open now as
 * Original Image, selection ofxIndex, its drift stamp ofxDrift: its mean over
 * time cut out as the 3D selection Other structure 3D's detection reads (the
 * block's MeanAs3D: every channel and every plane at the series' bit
 * depth, the fixed outline, the slice labels, the calibration and the stamps,
 * each z stack field background the mean of its frames'), that mean's
 * background read as a frame's is (Read3DBackground), and the structure found
 * on it once by Other structure 3D's own Os3Thresholding, unchanged, at the
 * settings tuned on the means. Its objects, labelled 1..N in raster order of
 * each one's first voxel as a frame's are (OS3_LABELS), are saved as
 * <Name>_Mask_Fixed, the same labels on every frame (the block's
 * SaveFixedMask), the series as Original Image again. As a frame where nothing
 * was found saves empty planes, a mean where nothing was found saves an empty
 * mask. A mean that cannot be thresholded is skipped by name and saves
 * nothing. The mean takes the place a frame's copy has in the memory budget,
 * and is closed before the mask is built. Nothing is measured; the series
 * masked is tallied by its drift stamp, as a Save masks only run tallies one.
 */
function Os4Fixed(ofxIndex, ofxDrift) {
	selectImage("Original Image");
	run("Select None");
	getDimensions(ofxW, ofxH, ofxC, ofxZ, ofxT);
	rename("Series Image");
	ofxSeries = getImageID();
	ofxCut = MeanAs3D(ofxSeries);
	if (ofxCut != 1) {
		SkipCell("its mean over time could not be made");
		return;
	}
	//The mean's background, its frames' z stack field backgrounds averaged, which the hot-pixel guard reads
	Read3DBackground();
	ofxMask = Os3Thresholding(0);
	if (ofxMask == "") {
		SeriesUnthresholded++;
		UnthresholdedSkipped++;
		SkipCell("its mean over time could not be thresholded: " + OsFailReason);
		Os3CloseWork();
		return;
	}
	SeriesThresholded++;
	if (MaskEmpty) FixedNothing++;
	//The mean's objects as their own image, since Os3CloseWork closes OS3_LABELS
	close(OS4_FIXED_LABELS);
	if (isOpen(OS3_LABELS)) {
		selectImage(OS3_LABELS);
		run("Select None");
		run("Duplicate...", "title=[" + OS4_FIXED_LABELS + "] duplicate");
	} else {
		newImage(OS4_FIXED_LABELS, "16-bit black", ofxW, ofxH, ofxZ);
	}
	Os3CloseWork();
	close("Original Image");
	selectImage(ofxSeries);
	rename("Original Image");
	ofxSaved = SaveFixedMask(OS4_FIXED_LABELS, OsMaskName, OsChannel, ofxIndex);
	if (ofxSaved == 1) MasksSaved++;
	else MasksUnsaved++;
	close(OS4_FIXED_LABELS);
	if (FixedLow == 0) FixedLow = ofxT;
	if (ofxT < FixedLow) FixedLow = ofxT;
	if (ofxT > FixedHigh) FixedHigh = ofxT;
	if (ofxDrift == "Registered") DriftReg++;
	else if (ofxDrift == "Partly registered") DriftPart++;
	else if (ofxDrift == "Not measured") DriftNot++;
	else if (ofxDrift == "Off") DriftOff++;
	else DriftNone++;
}

/* A RUN OF ONE MASK FOR EVERY FRAME (D8) measures nothing, so the readouts
 * sheet is never asked and its answers are Save masks only's: no readout, no
 * channel, no background, the stack-end row at its default, no mask measured
 * in (one chosen in the Masks window is let go, as Save masks only lets
 * it go, so the settings sit beside the masks), Population, the clock and the
 * interval the first series records (1 s when it records none), which nothing
 * is measured against.
 */
function Os4FixedSettle() {
	MasksOnly = 1;
	ReadTicks = newArray(OrId.length);
	for (ofs = 0; ofs < OrId.length; ofs++) ReadTicks[ofs] = "0,0,0";
	MeasureThis = newArray(ChannelsDetected);
	Os3Subtract = 0;
	Os3EdgeBlank = 0;
	MeasureMask = "";
	MeasureMaskFrom = "";
	OsOutput = "population";
	OverTimeTick = "1,0,0,0,0,0,0,1";
	ClockMode = CLOCK_SECONDS;
	FrameIntervalS = MetaFrameIntervalS;
	if (FrameIntervalS <= 0) FrameIntervalS = 1;
}

/* Where per-frame slot otSlot of row otRow starts in TraceVals: a block of
 * TraceFrames values, frame 1 first. A slot is a readout's region in a part,
 * (readout * 2 + region) * 3 + part, OS4_SLOTS of them a row; a row is a
 * channel measured, in MeasureChans' order, or the one row with none.
 */
function Os4SlotAt(otRow, otSlot) {
	otOut = (otRow * OS4_SLOTS + otSlot) * TraceFrames;
	return otOut;
}

/* FRAME rfFrame'S VALUES, the regions Os3MeasureParts recorded on it: every
 * readout of every region of every part measured, on each row, Other
 * structure 3D's own Os3Value with this frame's z stack field background on
 * that row's channel (Bg3D, 0 when it is not taken off). Every slot, ticked
 * or not, so a traces row can show any readout ticked in another part. With a
 * mask, the In and Outside parts' voxels on this frame (PartPixels,
 * Timecourse's layout, which PartFramesWith reads).
 */
function Os4RecordFrame(rfFrame) {
	rfNc = MeasureChans.length;
	rfRows = rfNc;
	if (rfRows < 1) rfRows = 1;
	rfParts = 1;
	if (MeasureMask != "") rfParts = 3;
	for (rfr = 0; rfr < rfRows; rfr++) {
		rfBg = 0;
		if (rfNc > 0) {
			rfCh = MeasureChans[rfr];
			if (Os3Subtract == 1) rfBg = BgSub3D[rfCh - 1];
		}
		for (rfk = 0; rfk < OrId.length; rfk++) {
			rfRegions = OrRegions[rfk];
			for (rfi = 0; rfi < lengthOf(rfRegions); rfi++) {
				rfLetter = substring(rfRegions, rfi, rfi + 1);
				for (rfp = 0; rfp < rfParts; rfp++) {
					rfV = Os3Value(rfk, rfLetter, rfp, rfr, rfBg);
					rfSlot = (rfk * 2 + rfi) * 3 + rfp;
					rfAt = Os4SlotAt(rfr, rfSlot);
					TraceVals[rfAt + rfFrame - 1] = rfV;
				}
			}
		}
	}
	if (rfParts == 3) {
		PartPixels[rfFrame - 1] = CellRgN[2];
		PartPixels[PartFrameCount + rfFrame - 1] = CellRgN[4];
	}
}

/* ONE ROW, row brRow of the series open now (a channel measured, or the one
 * row with none): its Label, then every column over time in TColName's order,
 * each summary from its slot's trace by the block's OverTimeValues against
 * Os4Clock (seconds, or frame indices), RateScale making a slope per minute or
 * per frame; the stack-end flag's the frames it is 1 on; then Frame_Count_3D,
 * the frames thresholded, and each part's frames with a voxel. Buffered for
 * FlushRows, every column on every row, NaN where there is no value.
 */
function Os4BuildRow(brRow) {
	brCh = 1;
	if (MeasureChans.length > 0) brCh = MeasureChans[brRow];
	brLbl = MakeLabel(brCh, 1, CleanName);
	RowLabels = Array.concat(RowLabels, brLbl);
	brOut = newArray(TColName.length);
	brHave = -1;
	brEight = newArray(8);
	for (bc = 0; bc < TColName.length; bc++) {
		brSlot = TColSlot[bc];
		brSum = TColSum[bc];
		if (brSlot >= 0) {
			brStart = Os4SlotAt(brRow, brSlot);
			if (brSum == -2) {
				//The frames the flag is 1 on, of the frames it has a value on
				brOn = 0;
				for (brf = 0; brf < TraceFrames; brf++) {
					if (TraceVals[brStart + brf] == 1) brOn++;
				}
				brOut[bc] = brOn;
				continue;
			}
			if (brSlot != brHave) {
				brEnd = brStart + TraceFrames;
				brTrace = Array.slice(TraceVals, brStart, brEnd);
				brEight = OverTimeValues(brTrace, Os4Clock, RateScale);
				brHave = brSlot;
			}
			brOut[bc] = brEight[brSum];
		} else {
			brPart = TColPart[bc];
			brOut[bc] = SeriesFramesDone;
			if (brPart > 0) brOut[bc] = PartFramesWith(brPart);
		}
	}
	RowValues = Array.concat(RowValues, brOut);
	RowsWritten++;
}

/* The buffer emptied into the Results table, once, after the loop:
 * TColName.length numbers per label, so row r column k is at
 * r * TColName.length + k, and every row writes every column.
 */
function FlushRows() {
	run("Clear Results");
	frCols = TColName.length;
	for (fr = 0; fr < RowLabels.length; fr++) {
		setResult("Label", fr, RowLabels[fr]);
		for (fk = 0; fk < frCols; fk++) {
			frAt = fr * frCols + fk;
			frV = RowValues[frAt];
			setResult(TColName[fk], fr, frV);
		}
	}
	updateResults();
}

/* PER OBJECT ON A TIME SERIES WITH Z: frame obFrame's objects,
 * OS3_LABELS' numbers, which that frame of <Name>_Mask carries, each measured
 * whole over its own voxels as Other structure 3D's Os3ObjectRows measures
 * one, a row per object and channel measured: the Label as the results row's,
 * Frame from 1, its time (ClockAt: seconds from 0, or the frame counted from
 * 0 in frame numbers, as the traces file's), Object_Number (this frame's
 * label), Part with a mask (In mask, Outside mask or Both, from its voxels in
 * this frame's planes of the mask), its volume (NaN for an object on the
 * stack's first or last plane when the readouts sheet left its size blank),
 * then on each channel its mean intensity less this frame's background and
 * its integrated density, where those readouts are ticked in any box, and
 * last QC_Touches_Stack_End_3D on this frame. An object is numbered on each
 * frame alone: the same number on two frames is not the same object.
 * Buffered in ObjectRowList, a row an element, joined and written once the
 * series is measured.
 */
function Os4ObjectRows(obFrame) {
	obN = Os3Objects;
	if (obN < 1) return;
	obNc = MeasureChans.length;
	obRows = obNc;
	if (obRows < 1) obRows = 1;
	obWantMean = OsReadoutTicked("mean");
	obWantSum = OsReadoutTicked("intden");
	obTime = ClockAt(obFrame - 1);
	obTimeText = d2s(obTime, 4);
	selectImage(OS3_LABELS);
	obLabId = getImageID();
	selectImage("Original Image");
	obRawId = getImageID();
	obVox = newArray(obN + 1);
	obSum = newArray((obN + 1) * obRows);
	for (obR = 0; obR < obRows; obR++) {
		obCh = OsChannel;
		if (obNc > 0) obCh = MeasureChans[obR];
		obSlot = ActualChannel(obCh);
		obOut = ObjectStatsCall("labels3d|" + d2s(obLabId, 0) + "|" + d2s(obRawId, 0) + "|" + d2s(obSlot, 0));
		obLines = split(obOut, "\n");
		for (obl = 1; obl < obLines.length; obl++) {
			obF = split(obLines[obl], ",");
			obLab = parseInt(obF[0]);
			if (obLab < 1) continue;
			if (obLab > obN) continue;
			obVox[obLab] = parseInt(obF[1]);
			obSum[obR * (obN + 1) + obLab] = parseFloat(obF[5]);
		}
	}
	//Each object's voxels in this frame's planes of the mask, for its Part
	obIn = newArray(obN + 1);
	if (MeasureMask != "") {
		close("Os3 Mask Ones");
		close("Os3 Mask Labels");
		selectImage("Selection Mask");
		run("Select None");
		run("Duplicate...", "title=[Os3 Mask Ones] duplicate");
		run("16-bit");
		run("Divide...", "value=255 stack");
		imageCalculator("Multiply create stack", OS3_LABELS, "Os3 Mask Ones");
		rename("Os3 Mask Labels");
		close("Os3 Mask Ones");
		selectImage("Os3 Mask Labels");
		obMaskId = getImageID();
		obSlot = ActualChannel(OsChannel);
		obOut = ObjectStatsCall("labels3d|" + d2s(obMaskId, 0) + "|" + d2s(obRawId, 0) + "|" + d2s(obSlot, 0));
		close("Os3 Mask Labels");
		obLines = split(obOut, "\n");
		for (obl = 1; obl < obLines.length; obl++) {
			obF = split(obLines[obl], ",");
			obLab = parseInt(obF[0]);
			if (obLab < 1) continue;
			if (obLab > obN) continue;
			obIn[obLab] = parseInt(obF[1]);
		}
	}
	for (ob = 1; ob <= obN; ob++) {
		//An object the stack may have cut off: flagged, its volume NaN when the sheet left its size blank
		obTouch = Os3Touch[ob];
		obPart = "";
		if (MeasureMask != "") {
			obPart = "Both";
			if (obIn[ob] == obVox[ob]) obPart = "In mask";
			if (obIn[ob] == 0) obPart = "Outside mask";
		}
		for (obR = 0; obR < obRows; obR++) {
			obCh = 1;
			obBg = 0;
			if (obNc > 0) {
				obCh = MeasureChans[obR];
				if (Os3Subtract == 1) obBg = BgSub3D[obCh - 1];
			}
			obVol = obVox[ob] * CellVoxUm3;
			if (obTouch == 1) {
				if (Os3EdgeBlank == 1) obVol = NaN;
			}
			obMean = NaN;
			if (obVox[ob] > 0) obMean = obSum[obR * (obN + 1) + ob] / obVox[ob] - obBg;
			obLabel = MakeLabel(obCh, 1, CleanName);
			obSafe = CsvText(obLabel);
			obLine = obSafe + "," + d2s(obFrame, 0) + "," + obTimeText + "," + d2s(ob, 0);
			if (MeasureMask != "") obLine = obLine + "," + obPart;
			obText = OsNumber(obVol);
			obLine = obLine + "," + obText;
			if (obNc > 0) {
				if (obWantMean == 1) {
					obText = OsNumber(obMean);
					obLine = obLine + "," + obText;
				}
				if (obWantSum == 1) {
					obText = OsNumber(obVox[ob] * obMean);
					obLine = obLine + "," + obText;
				}
			}
			obLine = obLine + "," + d2s(obTouch, 0);
			ObjectRowList[SeriesObjectRows] = obLine;
			SeriesObjectRows++;
		}
	}
}

/* The per-object file's header: Label, Frame, the clock (OverTimeClockHead:
 * Time_s, or Time_frames), Object_Number, Part with a mask, the object's
 * volume, then its mean intensity and integrated density where those readouts
 * are ticked and a channel is measured, named by the results file's rules
 * (<Name>_Volume_um3_3D), and QC_Touches_Stack_End_3D
 */
function Os4ObjectHeader() {
	ohClock = OverTimeClockHead(FrameOrderOnly);
	ohOut = "Label,Frame," + ohClock + ",Object_Number";
	if (MeasureMask != "") ohOut = ohOut + ",Part";
	ohOut = ohOut + "," + OsName + "_Volume_um3_3D";
	if (MeasureChans.length > 0) {
		ohMean = OsReadoutTicked("mean");
		if (ohMean == 1) ohOut = ohOut + "," + OsName + "_Mean_Intensity_3D";
		ohSum = OsReadoutTicked("intden");
		if (ohSum == 1) ohOut = ohOut + "," + OsName + "_Integrated_Density_3D";
	}
	ohOut = ohOut + ",QC_Touches_Stack_End_3D";
	return ohOut;
}

/* A series with objects on the stack's first or last plane on some frame:
 * neObj such objects, counted on each frame they were found on, over neFrames
 * of its neOf frames, added to the run's (Os3EdgeObj, Os4EdgeFrames), the
 * series counted (Os3EdgeSel) and the first twelve named with their frames
 */
function Os4NoteEdge(neObj, neFrames, neOf) {
	neLine = CleanName + " - on " + d2s(neFrames, 0) + " of " + d2s(neOf, 0) + " frames";
	if (Os3EdgeSel < 12) {
		if (Os3EdgeNames == "") Os3EdgeNames = neLine;
		else Os3EdgeNames = Os3EdgeNames + "\n" + neLine;
	}
	if (Os3EdgeSel == 12) Os3EdgeNames = Os3EdgeNames + "\n...and more";
	Os3EdgeSel++;
	Os3EdgeObj = Os3EdgeObj + neObj;
	Os4EdgeFrames = Os4EdgeFrames + neFrames;
}

/* THE TIME TRACES FILE, only when the Output row asked for it (the block's
 * ExtraFileStart): _<Name> 3D T Traces.csv beside the results, Label (the
 * results row's), Frame from 1, the clock (OverTimeClockHead: Time_s, or
 * Time_frames counted from 0 as Timecourse counts them), Region in a mask
 * (Total, In mask, Outside mask), then each region's column of each readout
 * ticked in any part, part-free, since Region says the part, the stack-end
 * flag as QC_Touches_Stack_End_3D, 1 or 0 on each frame. Never through an
 * ImageJ table: Table.set stops a headless run.
 */
function StartTraceFile() {
	TracePath = "";
	if (OsOutput != "traces") return;
	stClock = OverTimeClockHead(FrameOrderOnly);
	stHead = "Label,Frame," + stClock;
	if (MeasureMask != "") stHead = stHead + ",Region";
	for (st = 0; st < TrStem.length; st++) stHead = stHead + "," + TrStem[st];
	TracePath = ExtraFileStart(OsOutput, stHead);
}

/* One row's frames: a row per part some readout is ticked for and frame, the
 * whole selection's frames first, then In mask's and Outside mask's, NaN where
 * a readout has no value, volume 0 where a region has no voxel, NaN on a frame
 * that could not be thresholded. Built into one string and written once a row
 * (ExtraFileRow), since File.append opens and closes the file on every call.
 */
function WriteTraceRows(wtRow) {
	if (TracePath == "") return;
	wtCh = 1;
	if (MeasureChans.length > 0) wtCh = MeasureChans[wtRow];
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
			for (wtr = 0; wtr < TrSlot.length; wtr++) {
				wtSlot = TrSlot[wtr] + wtp;
				wtAt = Os4SlotAt(wtRow, wtSlot);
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

/* A selection skipped, named with why in the end-of-run window (the twelve
 * first), and counted. Called by Series4DUsable and OpenRunMask.
 */
function SkipCell(reason) {
	scLine = "  " + CleanName + " - " + reason;
	if (CellsSkipped < 12) SkipNames = SkipNames + scLine + "\n";
	if (CellsSkipped == 12) SkipNames = SkipNames + "  ...and more\n";
	CellsSkipped++;
}

/* Os3HasBackground: 1 when the first selection's background reads on every
 * channel it carries on every frame, so the readouts sheet offers to take it
 * off, as Intensity 3D T decides its box (I4SurveyBackground). With its z
 * stack field background stamped (FluoroMAP.Background.Stack.Method), every
 * frame's value of every channel read off the stamp; cut before it, frame 1's
 * reading on the column (Read3DBackground). Opened hidden and closed; batch
 * mode is restored as it was.
 */
function Os4SurveyBackground() {
	Os3HasBackground = 1;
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
			if (sbVals.length != sbT) Os3HasBackground = 0;
			for (sbt = 0; sbt < sbVals.length; sbt++) {
				sbV = parseFloat(sbVals[sbt]);
				if (isNaN(sbV)) Os3HasBackground = 0;
			}
		}
	} else {
		rename("Series Image");
		sbId = getImageID();
		sbOk = FrameAs3D(sbId, 1);
		if (sbOk == 0) Os3HasBackground = 0;
		if (sbOk == 1) {
			Read3DBackground();
			for (sb = 0; sb < ChannelsDetected; sb++) {
				if (ChannelUsed[sb] != 1) continue;
				if (isNaN(BgSub3D[sb])) Os3HasBackground = 0;
			}
		}
	}
	close("*");
	if (!sbWasBatch) setBatchMode(false);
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


// =====================================================================
//                        Settings and record
// =====================================================================

/* The Label cannot say which structure was found, on which channel, by which
 * threshold, at what clock, or what each region is: this file is the only
 * record of those. Written on every run, Save masks only's included, for a
 * person, in the windows' words and order, then what the regions and columns
 * mean, the voxel, the memory, the counts and the time. No value carries a
 * comma, which the settings file's CsvText puts in quotes. THE
 * MEASUREMENT RECORD KEEPS ARRAYS OF ITS OWN, built here from the same values
 * (guidelines, The Measurement record): what the operator set, in the order
 * the windows asked and in their words, and what was measured and left out,
 * nothing the CSV adds to read a results file by.
 */
function WriteOs4Settings() {
	wsCols = "";
	for (ws = 0; ws < TColName.length; ws++) {
		if (wsCols != "") wsCols = wsCols + " ";
		wsCols = wsCols + TColName[ws];
	}
	if (wsCols == "") wsCols = "none";
	//Each readout ticked, by its name, with the parts ticked: "Volume (um^3) (Total / In mask)"
	wsReads = "";
	wsParts = newArray("Total", "In mask", "Outside mask");
	for (wr = 0; wr < OrId.length; wr++) {
		wrOn = "";
		for (wrp = 0; wrp < 3; wrp++) {
			wrIs = ReadoutPart(ReadTicks[wr], wrp);
			if (wrIs == 1) {
				if (wrOn != "") wrOn = wrOn + " / ";
				wrOn = wrOn + wsParts[wrp];
			}
		}
		if (wrOn == "") continue;
		if (wsReads != "") wsReads = wsReads + "; ";
		wsReads = wsReads + OrLabel[wr] + " (" + wrOn + ")";
	}
	wsReads = replace(wsReads, fromCharCode(181) + "m", "um");
	wsReads = replace(wsReads, "um" + fromCharCode(179), "um^3");
	wsReads = replace(wsReads, ",", "");
	if (wsReads == "") wsReads = "None - Save masks only";
	wsChans = "";
	for (wc = 0; wc < MeasureChans.length; wc++) {
		if (wsChans != "") wsChans = wsChans + "; ";
		wsChans = wsChans + "Channel " + d2s(MeasureChans[wc], 0);
	}
	if (wsChans == "") wsChans = "None - no intensity readout ticked";
	wsBg = "No";
	if (Os3Subtract == 1) wsBg = "Yes - each frame's field background of the selection's z stack, as Segmentation recorded it, was subtracted from the means and not from the voxels. It is the most common value outside all the outlines in the field and a 4 um margin around them, over every plane of that frame. For a selection saved before Segmentation recorded it, the most common value outside its own outline, over every plane of each frame, was subtracted instead";
	if (Os3HasBackground != 1) wsBg = "No - the first selection's background could not be read on every channel and frame";
	if (IntensityOn != 1) wsBg = "No - no intensity readout ticked";
	wsOnly = "No";
	if (MasksOnly == 1) wsOnly = "Yes - every series' " + OsMaskName + " was saved and nothing was measured";
	wsMask = MaskSetting();
	wsOutput = OutputSetting(OsOutput);
	wsOutput = replace(wsOutput, ",", "");
	wsOver = OverTimeSetting(OverTimeTick);
	if (MasksOnly == 1) wsOver = "None - Save masks only";
	wsSec = d2s(FrameIntervalS, 4) + " s";
	if (IntervalUnknownUnit != "") wsSec = wsSec + " (a series' time unit " + IntervalUnknownUnit + " was not recognized and was read as seconds)";
	wsLabelCh = "the channel measured. One row per selection per channel, with the same size columns on each";
	if (MeasureChans.length == 0) wsLabelCh = "1 - a placeholder: no intensity readout was ticked so there is one row per selection";
	wsFill = "No";
	if (OsFill == 1) wsFill = "Yes - holes enclosed in 3D";
	wsTuned = "On two frames of a series at a time, one from its first third and one from its last third, from a series picked at random";
	//The Masks row (D8): one mask for every frame names the frames its means were taken over
	wsFixedFrames = FixedFramesText(FixedLow, FixedHigh);
	wsMasks = FixedMaskSetting(FixedMask, wsFixedFrames);
	wsDetect = "Detection runs on each frame with these settings, with each threshold worked out again on that frame. Nothing is corrected for fading";
	wsMaskWords = "the structure as found on every frame, with every plane and frame. Saved for every series thresholded in _Measurement - " + MeasureName + "/Masks/" + OsMaskName + ", whichever mask the run measured in. Each frame's objects are labeled 1 to N in raster order of each one's first voxel (z then y then x), with the same numbers as that frame's Per object rows. An object is not followed from frame to frame, so the same number on two frames is not the same object. A frame where nothing was found or that could not be thresholded is empty. Channel " + d2s(OsChannel, 0) + " is its channel";
	if (FixedMask == 1) {
		wsTuned = "On one series' mean over time at a time, the z stack of a series picked at random";
		wsDetect = "Detection runs once on each series' mean over time (a z stack), with these settings tuned on the means";
		wsOnly = "Yes - one mask for every frame: every series' " + OsMaskName + "_Fixed was saved with its planes and frames and nothing was measured";
		wsMaskWords = "One mask for every frame: the structure found once on the series' mean over time. Its objects are labeled 1 to N in raster order of each one's first voxel (z then y then x), with the same labels on every frame. Saved for every series thresholded in _Measurement - " + MeasureName + "/Masks/" + OsMaskName + "_Fixed. A mean where nothing was found is empty. Channel " + d2s(OsChannel, 0) + " is its channel";
	}
	if (RepeatRun == 1) wsTuned = "Repeated from the analysis being repeated";
	wsDrift = DriftSetting(DriftReg, DriftPart, DriftNot, DriftOff, DriftNone);
	if (wsDrift == "") wsDrift = "No series opened";
	//The stack-end row's answer in its words (the block's StackEndSetting), then what it means here. No comma
	wsEdge = StackEndSetting(Os3EdgeBlank);
	if (Os3EdgeBlank == 1) wsEdge = wsEdge + " - an object that reaches the first or last plane on a frame has NaN for its volume in that frame's per-object row. The selection's volumes, fraction, count and density and every intensity are measured as usual";
	else wsEdge = wsEdge + " - an object that reaches the first or last plane is measured as found";
	wsEdge = wsEdge + ". These objects are counted on each frame and their selections listed either way";
	if (MasksOnly == 1) wsEdge = "None - Save masks only";
	wsMemory = Memory4DText();
	wsPass = d2s(PassMs / 1000, 1) + " s";
	wsPerFrame = "No frame measured";
	if (FramesMeasured > 0) wsPerFrame = d2s(PassMs / 1000 / FramesMeasured, 3) + " s";
	wsPerSel = "No selection measured";
	if (CellsMeasured > 0) wsPerSel = d2s(PassMs / 1000 / CellsMeasured, 2) + " s";
	wsSource = SelectionsSetting();
	wsTime = TimeStamp();
	wsTime = TimeShown(wsTime);
	wsOther = CellsSkipped - NoMask - IntervalSkipped - UnthresholdedSkipped;

	wsKeys = newArray("Measured in mask", "Structure", "Masks", "Found on", "Detection mode", "Size cutoff",
		"Rolling ball radius", "Pre-threshold blur", "Smoothing");
	wsVals = newArray(wsMask, OsName, wsMasks, "Channel " + d2s(OsChannel, 0), OsMode, d2s(OsSizeUm3, 3) + " um^3 - 26-connected objects in 3D",
		d2s(OsRollUm, 3) + " um - plane by plane", d2s(OsBlur, 3) + " px sigma in the plane - in 3D the same distance in microns in z", d2s(OsMedian, 0) + " px median radius - plane by plane");
	if (OsMode == MODE_GLOBAL) {
		wsKeys = Array.concat(wsKeys, "Threshold strictness");
		wsVals = Array.concat(wsVals, d2s(OsStrict, 3) + " x the method's cut");
		wsKeys = Array.concat(wsKeys, "Thresholding");
		wsVals = Array.concat(wsVals, OsMethod + " - over the voxels inside the outline on each frame, through every plane");
	} else {
		wsKeys = Array.concat(wsKeys, "Detail size");
		wsVals = Array.concat(wsVals, d2s(OsWinUm, 3) + " um - a Gaussian Blur 3D local mean");
		wsKeys = Array.concat(wsKeys, "Local intensity");
		wsVals = Array.concat(wsVals, d2s(OsEdgeK, 3) + " x the noise width of the z stack's field background, above the voxel's neighborhood. The noise width of the selection's own voxels is used where it is more than " + d2s(OS3_WIDE_NOISE, 0) + " times wider, and that of the selection's local differences where the background could not be read");
		wsKeys = Array.concat(wsKeys, "Brightness floor");
		wsVals = Array.concat(wsVals, d2s(OsFloorK, 3) + " x the noise width above the z stack's field background, before the rolling ball. Counted from the selection's median where the background was not found, or is 3 or below");
		wsKeys = Array.concat(wsKeys, "Half cut (fixed)");
		wsVals = Array.concat(wsVals, "a voxel is kept only at " + d2s(100 * OS3_HALF_SHARE, 0) + "% or more of the largest brightness above local mean found within " + d2s(OS3_HALF_UM, 2) + " um of it in 3D, inside the outline");
	}
	wsMore = newArray("Fill interior holes", "Detection over time", "Tuned", "Frames registered",
		"Output", "Readouts", "Measure these channels", "Subtract background",
		"Report times and rates in", "Time between frames", "Time between frames came from", "Over time",
		"Objects on the stack's first or last plane", "Save masks only",
		"Axial blur ratio (fixed)", "Hot-pixel repair (fixed)", "Structure clipped to the selection's outline (fixed)",
		OsName, "Selection", "In mask and Outside mask", OsMaskName, "Each readout over time", "Columns written",
		"..._Volume_um3_3D", "..._Volume_Fraction_3D", "..._Object_Count_3D", "..._Object_Density_per_um3_3D",
		"QC_Touches_Stack_End_3D", OS4_EDGE_FRAMES, "..._Mean_Intensity_3D", "..._Integrated_Density_3D",
		"..._Integrated_Density_Fraction_3D", "..._to_Selection_Mean_Intensity_Ratio_3D", "A region with no voxels",
		"Frame_Count_3D", "Region measured (Measurement 1)", "Channel column", "Selections", "Voxel size",
		"Selections at another voxel size", "Memory", "Selections found", "Selections measured",
		"Selections skipped - too large for memory", "Selections skipped - file not readable",
		"Selections skipped - not a series this program reads", "Selections skipped - no mask",
		"Selections skipped - different frame interval", "Selections skipped - merged from separate files",
		"Selections skipped - no background", "Selections skipped - could not be thresholded on any frame",
		"Selections that used the background of their own box", "Selections thresholded without repairing hot pixels",
		"Selections where Local intensity used their own noise width",
		"Frames thresholded", "Frames that could not be thresholded", "Frames where nothing was found",
		"Objects on the stack's first or last plane - found", "Frames with an object on the stack's first or last plane",
		"Selections with an object on the stack's first or last plane", OsMaskName + " files saved",
		"Frames measured", "Rows written", "Time measuring", "Time per frame", "Time per selection", "Run finished");
	wsMoreVals = newArray(wsFill,
		wsDetect,
		wsTuned,
		wsDrift,
		wsOutput, wsReads, wsChans, wsBg,
		ClockMode, wsSec, IntervalSource, wsOver, wsEdge, wsOnly,
		d2s(AXIAL_RATIO, 2) + " - in Local mode, the local mean's z sigma is this times its xy sigma in microns. It is a fixed value, not measured and not a setting. The pre-threshold blur covers the same distance in microns in z as in the plane",
		"Yes - camera hot pixels were repaired on each frame in the channel the structure is found on, before any filter (a hot pixel is bright through every plane, and is judged against that frame's z stack field background). The intensity readouts use the selection's own voxels",
		"Yes - on each frame the threshold is set from the voxels inside Segmentation's outline through every plane, and anything found outside the outline is cleared before the smoothing median, the hole filling and the size cutoff",
		"the voxels the threshold found on Channel " + d2s(OsChannel, 0) + " inside the selection's outline on each frame, through every plane. Every 26-connected object at or above the size cutoff is included, and all of them are measured as one region",
		"the selection's outline, the same on every frame (overlay entry 0) and through every plane of its z stack, with the planes above and below the cell included",
		"On each frame, each readout is measured again inside that frame's planes of the selection's saved mask and outside them, both within the selection. The structure is found over the whole selection on that frame and then clipped to each part. An object that the mask's edge cuts is split and counts in each part it reaches. The mask was saved by another measurement and is used only here",
		wsMaskWords,
		"Each readout is measured on every frame in the same way as in Other structure 3D. Each summary uses the frames with a value. A frame where a region has no voxels has volume 0 and no other values, and a frame that could not be thresholded has no values at all. Slope is by least squares against each frame's time, per minute, or per frame in frame numbers",
		wsCols,
		"the region's volume in cubic microns on the frame: its voxels times the selection's own voxel volume",
		"the structure's voxels divided by the selection's on the frame, through every plane",
		"the structure's separate 26-connected objects in 3D on the frame, each at or above the size cutoff. In a part, the ones with a voxel in it",
		"the object count divided by the region's volume in cubic microns. The selection includes every plane of the stack, so a deeper stack gives a lower density",
		"on each frame, 1 when an object with a voxel in the region reaches the stack's first or last plane, so the stack may have cut it off, and 0 when none does. Measured whether or not their size is left blank. The traces and per-object files have it for each frame",
		"the number of frames on which QC_Touches_Stack_End_3D is 1 for the region",
		"the mean intensity of the measured channel over the region's voxels on the frame minus that frame's background when Subtract background is Yes. Every other intensity column follows from this corrected mean",
		"the region's voxels times its corrected mean intensity: the sum of its voxel intensities less the background for every voxel",
		"the structure's integrated density divided by the selection's. NaN when the selection's is not above 0",
		"the structure's mean intensity divided by the selection's. Above 1, the signal is more concentrated in the structure than in the selection as a whole. NaN when the selection's is not above 0",
		"a part of the selection with no voxels on that frame has volume 0 and NaN for every other readout. Where nothing was found on a frame in a part with voxels, the structure's volume, volume fraction, object count, object density, integrated density and integrated density fraction are 0 there and are included in their summaries. Its mean intensity and its ratio to the selection's mean are NaN",
		"the frames thresholded. Frame_Count_in_<Mask>_3D and Frame_Count_outside_<Mask>_3D are the numbers of frames on which that part has voxels",
		"the selection and its structure. Each one's name is the first word of its columns",
		wsLabelCh,
		wsSource,
		VoxelFirst,
		d2s(VoxelDiffer, 0),
		wsMemory,
		d2s(Found4DN, 0),
		d2s(CellsMeasured, 0),
		d2s(Big4DN, 0),
		d2s(Unread4DN, 0),
		d2s(wsOther, 0),
		d2s(NoMask, 0),
		d2s(IntervalSkipped, 0),
		d2s(MergedSkipped, 0),
		d2s(NoBackground, 0),
		d2s(UnthresholdedSkipped, 0),
		d2s(Bg3DOldN, 0),
		d2s(NoGuardN, 0),
		d2s(WideN, 0),
		d2s(FramesThresholded, 0) + " of " + d2s(FramesSeen, 0),
		d2s(FramesFailed, 0),
		d2s(FramesNothing, 0),
		d2s(Os3EdgeObj, 0),
		d2s(Os4EdgeFrames, 0),
		d2s(Os3EdgeSel, 0),
		d2s(MasksSaved, 0),
		d2s(FramesMeasured, 0),
		d2s(RowsWritten, 0),
		wsPass,
		wsPerFrame,
		wsPerSel,
		wsTime);
	wsKeys = Array.concat(wsKeys, wsMore);
	wsVals = Array.concat(wsVals, wsMoreVals);
	//The file beside the results, when one was written: what a row is, and how many there are
	if (OsOutput == "objects") {
		wsObjName = MeasureExtraName(OsOutput);
		wsKeys = Array.concat(wsKeys, wsObjName);
		wsVals = Array.concat(wsVals, "a row per object of the structure per frame per channel measured: Frame (from 1) and its time (from 0), then Object_Number, that frame's label in " + OsMaskName + ". The objects are the 26-connected ones counted in Object_Count_3D, numbered separately on each frame in raster order of each one's first voxel. Objects are not followed from frame to frame, so the same number on two frames is not the same object. Object tracking follows them. Each object is measured whole, over its own voxels on that frame: its volume, and on each channel its mean intensity and integrated density, minus that frame's background when it is subtracted. With a mask, Part says where its voxels are: In mask, Outside mask or Both. The last column, QC_Touches_Stack_End_3D, is 1 for an object on the stack's first or last plane on that frame, whose volume is NaN when their size is left blank. The analysis apps cannot read it");
		wsKeys = Array.concat(wsKeys, "Per-object rows written");
		wsVals = Array.concat(wsVals, d2s(ObjectRows, 0));
	}
	if (OsOutput == "traces") {
		wsTrName = MeasureExtraName(OsOutput);
		wsKeys = Array.concat(wsKeys, wsTrName);
		wsVals = Array.concat(wsVals, "a row per selection per channel measured per part per frame: Frame (from 1) and its time (from 0), then each ticked readout on that frame in its own column, with QC_Touches_Stack_End_3D as 1 or 0. The analysis apps cannot read it");
	}

	wsName = MeasureSettingsName();
	//One mask for every frame measures nothing: its settings go beside a
	//measuring run's, not over them, as its entry does (MeasureEntryName)
	if (FixedMask == 1) wsName = replace(wsName, " Settings.csv", "-Fixed Settings.csv");
	WriteSettingsCSV(wsName, wsKeys, wsVals);

	/* THE RECORD'S LINES, in the order the operator met them: the setup
	 * sheet's Masks row and channel (the name is the entry's own, Other
	 * structure 3D T - <Name>, so no line repeats it), the mask, the preview
	 * window's fields of the mode it ran in at the window's decimals, then the
	 * readouts sheet's in its rows' order, the stack-end row last, or Save
	 * masks only in their place; then the selections measured, each skip with
	 * its reason, and the frames left without a value. No pixel size: the
	 * selections state their voxel. "" is a field this run did not show, which
	 * WriteMeasurementEntry leaves out. ONE MASK FOR EVERY FRAME never shows the
	 * readouts sheet: its Masks line says what the run did, and no readout
	 * line follows. The time between frames only when it is not what the files
	 * record, and never in frame numbers. A readout's parts only in a mask.
	 */
	wsRecMasks = FixedMaskSetting(FixedMask, "");
	wsRecChan = "Channel " + d2s(OsChannel, 0);
	wsRecMask = MaskRecord();
	wsRecAt = ShownPlaces(OsSizeUm3, 2);
	wsRecSize = d2s(OsSizeUm3, wsRecAt) + " um^3";
	wsRecAt = ShownPlaces(OsRollUm, 2);
	wsRecRoll = d2s(OsRollUm, wsRecAt) + " um";
	wsRecAt = ShownPlaces(OsBlur, 2);
	wsRecBlur = d2s(OsBlur, wsRecAt) + " px";
	wsRecMedian = d2s(OsMedian, 0) + " px";
	wsRecStrict = "";
	wsRecMethod = "";
	wsRecDetail = "";
	wsRecLocal = "";
	wsRecFloor = "";
	if (OsMode == MODE_GLOBAL) {
		wsRecAt = ShownPlaces(OsStrict, 2);
		wsRecStrict = d2s(OsStrict, wsRecAt) + " x";
		wsRecMethod = OsMethod;
	} else {
		wsRecAt = ShownPlaces(OsWinUm, 2);
		wsRecDetail = d2s(OsWinUm, wsRecAt) + " um";
		wsRecAt = ShownPlaces(OsEdgeK, 2);
		wsRecLocal = d2s(OsEdgeK, wsRecAt) + " x";
		wsRecAt = ShownPlaces(OsFloorK, 2);
		wsRecFloor = d2s(OsFloorK, wsRecAt) + " x";
	}
	wsRecFill = "No";
	if (OsFill == 1) wsRecFill = "Yes";
	//Each readout ticked by its row's name, its unit and (1 = yes) left to the columns, and in a mask its parts
	wsRecReads = "";
	for (wq = 0; wq < OrId.length; wq++) {
		wqOn = "";
		for (wqp = 0; wqp < 3; wqp++) {
			wqIs = ReadoutPart(ReadTicks[wq], wqp);
			if (wqIs == 1) {
				if (wqOn != "") wqOn = wqOn + " / ";
				wqOn = wqOn + wsParts[wqp];
			}
		}
		if (wqOn == "") continue;
		wqName = OrLabel[wq];
		wqCut = lastIndexOf(wqName, " " + fromCharCode(40));
		if (wqCut > 0) wqName = substring(wqName, 0, wqCut);
		if (MeasureMask != "") wqName = wqName + " (" + wqOn + ")";
		if (wsRecReads != "") wsRecReads = wsRecReads + "; ";
		wsRecReads = wsRecReads + wqName;
	}
	//The channels only while an intensity readout is ticked, and the background's box only where the sheet showed it
	wsRecChans = "";
	for (wq = 0; wq < MeasureChans.length; wq++) {
		if (wsRecChans != "") wsRecChans = wsRecChans + "; ";
		wsRecChans = wsRecChans + "Channel " + d2s(MeasureChans[wq], 0);
	}
	wsRecBg = "";
	if (IntensityOn == 1) {
		if (Os3HasBackground == 1) {
			wsRecBg = "No";
			if (Os3Subtract == 1) wsRecBg = "Yes";
		}
	}
	wsRecOutput = "";
	wsRecClock = "";
	wsRecSec = "";
	wsRecOver = "";
	wsRecEdge = "";
	wsRecOnly = "";
	if (MasksOnly == 1) {
		if (FixedMask != 1) wsRecOnly = "Yes";
	} else {
		wsRecOutput = OutputRecord(OsOutput);
		wsRecClock = ClockMode;
		if (FrameOrderOnly == 0) {
			if (IntervalSource != "Image metadata") {
				wsRecAt = ShownPlaces(FrameIntervalS, 4);
				wsRecSec = d2s(FrameIntervalS, wsRecAt) + " s";
			}
		}
		wsRecOver = OverTimeRecord(OverTimeTick);
		wsRecEdge = StackEndSetting(Os3EdgeBlank);
	}
	//Save masks only and one mask for every frame measure nothing: the selections whose masks were saved
	wsRecN = CellsMeasured;
	if (MasksOnly == 1) wsRecN = SeriesThresholded;
	wsRecMeasured = d2s(wsRecN, 0);
	wsRecBig = RecordIfAny(Big4DN);
	wsRecUnread = RecordIfAny(Unread4DN);
	wsRecOther = RecordIfAny(wsOther);
	wsRecNoMask = RecordIfAny(NoMask);
	wsRecInterval = RecordIfAny(IntervalSkipped);
	wsRecMerged = RecordIfAny(MergedSkipped);
	wsRecNoBg = RecordIfAny(NoBackground);
	wsRecFailed = RecordIfAny(UnthresholdedSkipped);
	wsRecFrames = RecordIfAny(FramesFailed);
	wsRecKeys = newArray("Masks", "Found on", "Measured in mask", "Detection mode", "Size cutoff",
		"Rolling ball radius", "Pre-threshold blur", "Smoothing", "Threshold strictness", "Thresholding",
		"Detail size", "Local intensity", "Brightness floor", "Fill interior holes",
		"Output", "Readouts", "Measure these channels", "Subtract background",
		"Report times and rates in", "Time between frames", "Over time",
		"Objects on the stack's first or last plane", "Save masks only",
		"Selections measured", "Selections skipped - too large for memory", "Selections skipped - file not readable",
		"Selections skipped - not a series this program reads", "Selections skipped - no mask",
		"Selections skipped - different frame interval", "Selections skipped - merged from separate files",
		"Selections skipped - no background", "Selections skipped - could not be thresholded on any frame",
		"Frames that could not be thresholded");
	wsRecVals = newArray(wsRecMasks, wsRecChan, wsRecMask, OsMode, wsRecSize,
		wsRecRoll, wsRecBlur, wsRecMedian, wsRecStrict, wsRecMethod,
		wsRecDetail, wsRecLocal, wsRecFloor, wsRecFill,
		wsRecOutput, wsRecReads, wsRecChans, wsRecBg,
		wsRecClock, wsRecSec, wsRecOver,
		wsRecEdge, wsRecOnly,
		wsRecMeasured, wsRecBig, wsRecUnread,
		wsRecOther, wsRecNoMask,
		wsRecInterval, wsRecMerged,
		wsRecNoBg, wsRecFailed,
		wsRecFrames);

	/* The record's entry, from its own arrays, and the fourth argument what a
	 * later analysis repeats this run from. A RECORD PER STRUCTURE, "Other
	 * structure 3D T - <Name>" (OS4_RECORD_LEAD, which Os4RepeatApply reads
	 * back: keep the two the same). The literal stays the first argument's
	 * lead, which the main menu's checker reads.
	 */
	wsRepeat = Os4RepeatSettings();
	WriteMeasurementEntry("Other structure 3D T - " + OsName, wsRecKeys, wsRecVals, wsRepeat);
}


// =====================================================================
//                          Repeat analysis
// =====================================================================
/* Repeat analysis runs this program again on another experiment, unattended,
 * with the answers one structure was given: Os4RepeatSettings writes them raw
 * for the record's entry, Os4RepeatApply reads them back into the globals the
 * windows set, so a repeat shows none of them. EACH STRUCTURE'S KEYS ARE UNDER
 * ITS NAME, OtherStructure3DT.<Name>., which Other structure 3D's
 * OtherStructure3D.<Name>., Other structure T's OtherStructureT.<Name>. and
 * Other structure's OtherStructure.<Name>. never match. Apply settings only
 * puts the same file in this experiment, and the windows open on its values,
 * free to change (Os4AppliedDefaults, Os4AppliedStructure): nothing there
 * stops the run.
 */

/* Every key under OtherStructure3DT.<Name>., each value as the run applied it:
 * Other structure 3D's keys (the channel by its original number, the mode and
 * the method in the sheet's words, every number unrounded, every field of
 * either mode, the boxes and the stack-end row as 1 or 0, each readout's key
 * and its three boxes, the channels measured, the mask), then the time
 * series': what it wrote (population, objects or traces), the summaries
 * (OverTime, eight 1s and 0s), the clock in the sheet's words and the interval
 * unrounded, and the Masks row (D8), fixed for one mask for every frame and
 * frame for a mask for each frame. Os4RepeatApply reads every key back.
 */
function Os4RepeatSettings() {
	rsTag = "OtherStructure3DT." + OsName + ".";
	rsOut = rsTag + "Channel=" + d2s(OsChannel, 0) + "\n";
	rsOut = rsOut + rsTag + "Mode=" + OsMode + "\n";
	rsV = OsRepeatRawNumber(OsSizeUm3);
	rsOut = rsOut + rsTag + "SizeUm3=" + rsV + "\n";
	rsV = OsRepeatRawNumber(OsRollUm);
	rsOut = rsOut + rsTag + "RollingBallUm=" + rsV + "\n";
	rsV = OsRepeatRawNumber(OsBlur);
	rsOut = rsOut + rsTag + "PreBlurPx=" + rsV + "\n";
	rsV = OsRepeatRawNumber(OsMedian);
	rsOut = rsOut + rsTag + "SmoothingPx=" + rsV + "\n";
	rsV = OsRepeatRawNumber(OsStrict);
	rsOut = rsOut + rsTag + "Strictness=" + rsV + "\n";
	rsOut = rsOut + rsTag + "Thresholding=" + OsMethod + "\n";
	rsV = OsRepeatRawNumber(OsWinUm);
	rsOut = rsOut + rsTag + "DetailUm=" + rsV + "\n";
	rsV = OsRepeatRawNumber(OsEdgeK);
	rsOut = rsOut + rsTag + "LocalIntensity=" + rsV + "\n";
	rsV = OsRepeatRawNumber(OsFloorK);
	rsOut = rsOut + rsTag + "BrightnessFloor=" + rsV + "\n";
	rsOut = rsOut + rsTag + "FillHoles=" + d2s(OsFill, 0) + "\n";
	rsReads = "";
	for (rs = 0; rs < OrId.length; rs++) {
		if (rsReads != "") rsReads = rsReads + ";";
		rsReads = rsReads + OrId[rs] + ":" + ReadTicks[rs];
	}
	rsOut = rsOut + rsTag + "Readouts=" + rsReads + "\n";
	rsChans = OsRepeatRawChannels(MeasureThis);
	if (IntensityOn != 1) rsChans = "";
	rsOut = rsOut + rsTag + "Channels=" + rsChans + "\n";
	rsOut = rsOut + rsTag + "SubtractBackground=" + d2s(Os3Subtract, 0) + "\n";
	rsOut = rsOut + rsTag + "MasksOnly=" + d2s(MasksOnly, 0) + "\n";
	//The Masks row (D8): fixed for one mask for every frame, frame for a mask for each frame
	rsFixed = "frame";
	if (FixedMask == 1) rsFixed = "fixed";
	rsOut = rsOut + rsTag + "Masks=" + rsFixed + "\n";
	rsMask = MaskRepeatValue();
	rsOut = rsOut + rsTag + "Mask=" + rsMask + "\n";
	rsOut = rsOut + rsTag + "Output=" + OsOutput + "\n";
	//1 when objects on the stack's first or last plane had their size left blank
	rsOut = rsOut + rsTag + "StackEndBlank=" + d2s(Os3EdgeBlank, 0) + "\n";
	rsOut = rsOut + rsTag + "OverTime=" + OverTimeTick + "\n";
	rsOut = rsOut + rsTag + "ClockMode=" + ClockMode + "\n";
	rsV = OsRepeatRawNumber(FrameIntervalS);
	rsOut = rsOut + rsTag + "FrameIntervalS=" + rsV + "\n";
	return rsOut;
}

/* The Z-stacks + T-series structures a settings file holds, by their names:
 * every line OtherStructure3DT.<Name>.Channel=, in the file's order, each once
 */
function Os4StoredNames(snLines) {
	snOut = newArray(0);
	for (sn = 0; sn < snLines.length; sn++) {
		snLine = replace(snLines[sn], "\r", "");
		snIs = matches(snLine, "OtherStructure3DT\\.[A-Za-z0-9_]+\\.Channel=.*");
		if (!snIs) continue;
		snAt = indexOf(snLine, ".Channel=");
		snName = substring(snLine, 18, snAt);
		snSeen = OsNameAmong(snName, snOut);
		if (snSeen == 0) snOut = Array.concat(snOut, snName);
	}
	return snOut;
}

/* 1 once the analysis being repeated has answered every window for one
 * structure: its name (Os4TakeName), the mask (MaskRepeatApply), OsChannel,
 * the detection's settings, ReadTicks, MeasureThis, Os3Subtract, MasksOnly,
 * OsOutput, Os3EdgeBlank, the summaries, the clock and the interval, as the
 * windows would set them; Os4Settle settles them after. 0 when no repeat
 * runs, or the analysis being repeated followed no structure in 3D over time.
 *
 * WHICH STRUCTURE: the record the main menu names in FluoroMAP.repeat's
 * record=, "Other structure 3D T - <Name>"; without it, the one structure the
 * file holds. Several, and none named, stops the run rather than guess. A
 * repeat has no one to ask, so a channel these selections do not carry, a
 * mask no longer saved, a readout, mode, method, output or clock this program
 * does not offer, a summary answer that is not eight 1s and 0s with one
 * ticked (the block's OverTimeRead), a time between frames at 0 or below, or
 * a value that does not read stops the run, named, as does a Masks value
 * other than fixed or frame; Masks fixed (one mask for every frame, D8)
 * repeats as such a run of the means, a Save masks only run that looks for no
 * mask. The background box is
 * applied only where it would show: when the first selection's background
 * does not read it is 0.
 */
function Os4RepeatApply() {
	raSource = RepeatValue("source");
	if (raSource == "") return 0;
	raLines = RepeatSettingsLines("Measurement settings.txt");
	RepeatLines = raLines;
	raRecord = RepeatValue("record");
	raNames = Os4StoredNames(raLines);
	raName = "";
	if (startsWith(raRecord, OS4_RECORD_LEAD)) raName = substring(raRecord, lengthOf(OS4_RECORD_LEAD));
	if (raName == "") {
		if (raNames.length == 0) return 0;
		if (raNames.length > 1) {
			raList = "";
			for (ra = 0; ra < raNames.length; ra++) {
				if (raList != "") raList = raList + ", ";
				raList = raList + raNames[ra];
			}
			close("*");
			exit("Repeat analysis stopped in Other structure 3D T.\n \n"
				+ "The analysis being repeated followed several structures in 3D over time (" + raList + "),\n"
				+ "and the main menu did not say which one to repeat.");
		}
		raName = raNames[0];
	}
	raHave = OsNameAmong(raName, raNames);
	if (raHave == 0) {
		close("*");
		exit("Repeat analysis stopped in Other structure 3D T.\n \n"
			+ "The analysis being repeated has no 3D T settings for a structure named " + raName + ".");
	}
	//A structure here spelled in other capitals would share its folder (Os4NameCased)
	raCased = Os4NameCased(raName);
	if (raCased != "") {
		close("*");
		exit("Repeat analysis stopped in Other structure 3D T.\n \n"
			+ "The analysis being repeated measured " + raName + ", and this experiment already has\n"
			+ raCased + ", the same name in different capital letters. Windows would keep both in\none folder.\n \n"
			+ "Run Other structure 3D T on its own and name the structure " + raCased + " or another name.");
	}
	Os4TakeName(raName);
	raTag = "OtherStructure3DT." + raName + ".";

	raChan = GetStoredParameter(raLines, raTag + "Channel");
	raFlags = Os4RepeatReadChannels(raChan, 0);
	raCount = 0;
	for (ra = 0; ra < raFlags.length; ra++) {
		if (raFlags[ra] == 1) {
			OsChannel = ra + 1;
			raCount++;
		}
	}
	if (raCount != 1) {
		close("*");
		exit("Repeat analysis stopped in Other structure 3D T.\n \n"
			+ "The analysis being repeated lists " + raName + "'s channel as \"" + raChan + "\".\n"
			+ "A structure is found on one channel.");
	}
	/* THE MASKS ROW (D8): one mask for every frame repeats as it ran, a Save
	 * masks only run of the means that looks for no mask. An analysis made
	 * before the row is a mask for each frame
	 */
	FixedMask = 0;
	raFixed = GetStoredParameter(raLines, raTag + "Masks");
	if (raFixed == "fixed") FixedMask = 1;
	else {
		if (raFixed != "") {
			if (raFixed != "frame") {
				close("*");
				exit("Repeat analysis stopped in Other structure 3D T.\n \n"
					+ "The analysis being repeated records " + raTag + "Masks as \"" + raFixed + "\",\n"
					+ "which this program does not offer.");
			}
		}
	}
	//The mask first: the readouts' mask boxes count only with one
	raMask = GetStoredParameter(raLines, raTag + "Mask");
	if (FixedMask == 1) raMask = "";
	MaskRepeatApply(raMask);

	raModes = newArray(MODE_GLOBAL, MODE_LOCAL);
	OsMode = Os4RepeatReadChoice(raLines, raTag + "Mode", raModes);
	OsSizeUm3 = Os4RepeatReadNumber(raLines, raTag + "SizeUm3");
	OsRollUm = Os4RepeatReadNumber(raLines, raTag + "RollingBallUm");
	OsBlur = Os4RepeatReadNumber(raLines, raTag + "PreBlurPx");
	OsMedian = Os4RepeatReadNumber(raLines, raTag + "SmoothingPx");
	OsStrict = Os4RepeatReadNumber(raLines, raTag + "Strictness");
	OsMethod = Os4RepeatReadChoice(raLines, raTag + "Thresholding", CP_METHODS);
	OsWinUm = Os4RepeatReadNumber(raLines, raTag + "DetailUm");
	OsEdgeK = Os4RepeatReadNumber(raLines, raTag + "LocalIntensity");
	OsFloorK = Os4RepeatReadNumber(raLines, raTag + "BrightnessFloor");
	OsFill = Os4RepeatReadFlag(raLines, raTag + "FillHoles");
	//The preview window's floors, which the stored values already passed
	if (OsSizeUm3 < 0) OsSizeUm3 = 0;
	if (OsRollUm < 0)  OsRollUm = 0;
	if (OsBlur < 0)    OsBlur = 0;
	if (OsMedian < 0)  OsMedian = 0;
	if (OsStrict <= 0) Os4RepeatBad(raTag + "Strictness", OsStrict);
	if (OsWinUm <= 0)  Os4RepeatBad(raTag + "DetailUm", OsWinUm);

	raReads = GetStoredParameter(raLines, raTag + "Readouts");
	ReadTicks = Os4RepeatReadReadouts(raReads, 0);
	if (MeasureMask == "") {
		for (ra = 0; ra < ReadTicks.length; ra++) {
			raA = ReadoutPart(ReadTicks[ra], 0);
			ReadTicks[ra] = d2s(raA, 0) + ",0,0";
		}
	}
	MasksOnly = Os4RepeatReadFlag(raLines, raTag + "MasksOnly");
	if (FixedMask == 1) MasksOnly = 1;
	raOut = GetStoredParameter(raLines, raTag + "Output");
	OsOutput = Os4RepeatReadOutput(raOut, 0);
	if (FixedMask == 1) OsOutput = "population";
	raBg = Os4RepeatReadFlag(raLines, raTag + "SubtractBackground");
	Os3Subtract = 0;
	if (Os3HasBackground == 1) Os3Subtract = raBg;
	//The channels measured: none for an analysis that measured no intensity
	MeasureThis = newArray(ChannelsDetected);
	raChans = GetStoredParameter(raLines, raTag + "Channels");
	if (raChans != "") MeasureThis = Os4RepeatReadChannels(raChans, 0);
	raIntensity = 0;
	for (ra = 0; ra < OrId.length; ra++) {
		if (OrChan[ra] != 1) continue;
		raOn = ReadoutPart(ReadTicks[ra], 0) + ReadoutPart(ReadTicks[ra], 1) + ReadoutPart(ReadTicks[ra], 2);
		if (raOn > 0) raIntensity = 1;
	}
	raChosen = 0;
	for (ra = 0; ra < MeasureThis.length; ra++) {
		if (MeasureThis[ra] == 1) raChosen++;
	}
	if (MasksOnly == 0) {
		raTicked = ReadoutCount(ReadTicks);
		if (raTicked == 0) {
			close("*");
			exit("Repeat analysis stopped in Other structure 3D T.\n \n"
				+ "The analysis being repeated ticked no readout this program measures.");
		}
		if (raIntensity == 1) {
			if (raChosen == 0) {
				close("*");
				exit("Repeat analysis stopped in Other structure 3D T.\n \n"
					+ "The analysis being repeated ticked intensity readouts and lists\n"
					+ "no channel to measure them on.");
			}
		}
	}
	if (raIntensity == 0) Os3Subtract = 0;
	//An analysis made before the stack-end row measured such objects as found: 0
	Os3EdgeBlank = Os4RepeatReadFlag(raLines, raTag + "StackEndBlank");
	if (MasksOnly == 1) Os3EdgeBlank = 0;
	//The summaries, the clock and the interval, each as the sheet would take it
	raOverText = GetStoredParameter(raLines, raTag + "OverTime");
	OverTimeTick = OverTimeRead(raOverText);
	//Save masks only summarises nothing, so its stored row is not held to the sheet's rule
	if (OverTimeTick == "") {
		if (MasksOnly == 1) OverTimeTick = "1,0,0,0,0,0,0,1";
	}
	if (OverTimeTick == "") {
		close("*");
		exit("Repeat analysis stopped in Other structure 3D T.\n \n"
			+ "The analysis being repeated records " + raTag + "OverTime as \"" + raOverText + "\",\n"
			+ "which this program cannot read as summaries over time.");
	}
	raClocks = newArray(CLOCK_SECONDS, CLOCK_FRAMES);
	ClockMode = TimecourseRepeatReadChoice(raLines, raTag + "ClockMode", raClocks);
	FrameIntervalS = TimecourseRepeatReadNumber(raLines, raTag + "FrameIntervalS");
	//Never measured at a made-up 1 s: an interval the sheet would refuse stops the repeat
	if (FrameIntervalS <= 0) {
		close("*");
		exit("Repeat analysis stopped in Other structure 3D T.\n \n"
			+ "The analysis being repeated records " + raTag + "FrameIntervalS as " + d2s(FrameIntervalS, 4) + ",\n"
			+ "and the time between frames must be above 0.");
	}
	return 1;
}

//A stored number this program's windows would never have taken, which stops the run
function Os4RepeatBad(rbKey, rbV) {
	rbText = OsRepeatRawNumber(rbV);
	close("*");
	exit("Repeat analysis stopped in Other structure 3D T.\n \n"
		+ "The analysis being repeated records " + rbKey + " as \"" + rbText + "\",\n"
		+ "which this program's window does not accept.");
}

/* Readouts read back against this program's readouts (OrId): one "1,0,1" per
 * readout, "0,0,0" for one not listed. A key this program does not offer stops
 * the run, naming it; lenient (rrLenient 1, for a window that opens on them),
 * it is left out instead. The mask parts are kept: the caller drops them with
 * no mask.
 */
function Os4RepeatReadReadouts(rrText, rrLenient) {
	rrOut = newArray(OrId.length);
	for (rr = 0; rr < rrOut.length; rr++) rrOut[rr] = "0,0,0";
	rrParts = split(rrText, ";");
	for (rp = 0; rp < rrParts.length; rp++) {
		rrPair = split(rrParts[rp], ":");
		rrAt = -1;
		if (rrPair.length == 2) {
			for (rc = 0; rc < OrId.length; rc++) {
				rrName = OrId[rc];
				//Exact, not ==, which ignores case
				if (lengthOf(rrName) == lengthOf(rrPair[0])) {
					if (startsWith(rrPair[0], rrName)) rrAt = rc;
				}
			}
		}
		if (rrAt < 0) {
			if (rrLenient == 1) continue;
			close("*");
			exit("Repeat analysis stopped in Other structure 3D T.\n \n"
				+ "The analysis being repeated measured \"" + rrParts[rp] + "\",\n"
				+ "which this program does not offer.");
		}
		rrA = ReadoutPart(rrPair[1], 0);
		rrB = ReadoutPart(rrPair[1], 1);
		rrC = ReadoutPart(rrPair[1], 2);
		rrOut[rrAt] = d2s(rrA, 0) + "," + d2s(rrB, 0) + "," + d2s(rrC, 0);
	}
	return rrOut;
}

/* What a structure's run wrote, read back: "population", "objects" or
 * "traces", exactly; none written reads as Population. Anything else stops the
 * run, naming it; lenient (roLenient 1, for a window that opens on it), it
 * reads as Population instead.
 */
function Os4RepeatReadOutput(roText, roLenient) {
	if (roText == "") return "population";
	//Exact, not ==, which ignores case
	if (lengthOf(roText) == 10) {
		if (startsWith(roText, "population")) return "population";
	}
	if (lengthOf(roText) == 7) {
		if (startsWith(roText, "objects")) return "objects";
	}
	if (lengthOf(roText) == 6) {
		if (startsWith(roText, "traces")) return "traces";
	}
	if (roLenient == 1) return "population";
	close("*");
	exit("Repeat analysis stopped in Other structure 3D T.\n \n"
		+ "The analysis being repeated wrote its output as \"" + roText + "\",\n"
		+ "which this program does not write.");
}

/* A 1-or-0 key of the analysis being repeated, 0 when it is not there.
 * Anything else is a file this program did not write: it stops the run,
 * naming the key.
 */
function Os4RepeatReadFlag(rfLines, rfKey) {
	rfText = GetStoredParameter(rfLines, rfKey);
	if (rfText == "") return 0;
	if (rfText == "1") return 1;
	if (rfText == "0") return 0;
	close("*");
	exit("Repeat analysis stopped in Other structure 3D T.\n \n"
		+ "The analysis being repeated records " + rfKey + " as \"" + rfText + "\",\n"
		+ "which this program cannot read.");
}

/* A channel list read back against these selections: an array indexed by
 * original channel - 1, 1 for each channel listed. A channel these selections
 * do not carry (ChannelUsed) stops the run, named, rather than being measured
 * from whichever slice took its place. Lenient (rdcLenient 1, for a window
 * that opens on the list), such a channel, and one that does not read, is left
 * out instead and nothing stops.
 */
function Os4RepeatReadChannels(rdcText, rdcLenient) {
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
			exit("Repeat analysis stopped in Other structure 3D T.\n \n"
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
			exit("Repeat analysis stopped in Other structure 3D T.\n \n"
				+ "The analysis being repeated used Channel " + d2s(rdcN, 0) + ", and these\n"
				+ "selections do not have Channel " + d2s(rdcN, 0) + ".\n \n"
				+ "Run Other structure 3D T on its own to choose its channels for this experiment.");
		}
		rdcOut[rdcN - 1] = 1;
	}
	return rdcOut;
}

/* A number of the analysis being repeated. One that does not read as a
 * number, a missing key included, stops the run, naming the key.
 */
function Os4RepeatReadNumber(rdnLines, rdnKey) {
	rdnText = GetStoredParameter(rdnLines, rdnKey);
	rdnV = parseFloat(rdnText);
	if (isNaN(rdnV)) {
		close("*");
		exit("Repeat analysis stopped in Other structure 3D T.\n \n"
			+ "The analysis being repeated records " + rdnKey + " as \"" + rdnText + "\",\n"
			+ "which this program cannot read.");
	}
	return rdnV;
}

/* A choice of the analysis being repeated, matched exactly (== ignores case)
 * against what the window offers, and given back as the window's own words.
 * A value it does not offer, a missing key included, stops the run, naming
 * the key and the value.
 */
function Os4RepeatReadChoice(rdoLines, rdoKey, rdoChoices) {
	rdoText = GetStoredParameter(rdoLines, rdoKey);
	for (rdo = 0; rdo < rdoChoices.length; rdo++) {
		rdoOne = rdoChoices[rdo];
		if (lengthOf(rdoOne) != lengthOf(rdoText)) continue;
		if (startsWith(rdoText, rdoOne)) return rdoOne;
	}
	close("*");
	exit("Repeat analysis stopped in Other structure 3D T.\n \n"
		+ "The analysis being repeated records " + rdoKey + " as \"" + rdoText + "\",\n"
		+ "which this program does not offer.");
}

/* The windows' defaults from the settings Repeat analysis applied to this
 * experiment (AppliedSettingsLines), when the analysis they came from followed
 * a structure in 3D over time: the setup sheet's name opens on the first
 * structure it holds (AppliedName), its channel button on that structure's
 * channel where these selections carry it, with AppliedNote's line. The rest
 * wait for the name (Os4AppliedStructure). Never a stop: the operator is
 * looking at the windows. With no file, or no structure in it, every window
 * opens as ever.
 */
function Os4AppliedDefaults() {
	AppliedOn = 0;
	AppliedReads = newArray(0);
	AppliedChans = newArray(ChannelsDetected);
	AppliedBackground = 1;
	AppliedEdgeBlank = 0;
	adLines = AppliedSettingsLines();
	adNames = Os4StoredNames(adLines);
	if (adNames.length == 0) return;
	AppliedLines = adLines;
	AppliedNames = adNames;
	AppliedName = adNames[0];
	AppliedNoteLine = AppliedNote(adLines);
	adCh = Os4AppliedNumber(AppliedName, "Channel", -1);
	adHave = 0;
	if (adCh >= 1) {
		if (adCh <= ChannelsDetected) {
			if (adCh == round(adCh)) {
				if (ChannelUsed[adCh - 1] == 1) adHave = 1;
			}
		}
	}
	if (adHave == 1) AppliedChannel = adCh;
	//The Masks row opens on that structure's (D8)
	adFixed = Os4AppliedText(AppliedName, "Masks");
	if (adFixed == "fixed") AppliedFixed = 1;
	if (adFixed == "frame") AppliedFixed = 0;
}

/* Once the setup sheet has named the structure: when the applied settings hold
 * a Z-stacks + T-series structure of that name, the preview window and the
 * readouts sheet open on its values, each as the window takes it, else at the
 * window's own default (Other structure 3D's Os3AppliedStructure), and the
 * readouts sheet's Output row, Over time row, clock, interval and stack-end
 * row on its output, summaries, clock, interval and StackEndBlank. Another
 * name opens every window as ever.
 */
function Os4AppliedStructure() {
	if (AppliedNames.length == 0) return;
	//Read again now the mask is chosen: the run in this mask comes first
	AppliedLines = AppliedSettingsLines();
	asHave = OsNameAmong(OsName, AppliedNames);
	if (asHave == 0) return;
	asV = Os4AppliedText(OsName, "Mode");
	if (asV == MODE_GLOBAL) OsMode = MODE_GLOBAL;
	if (asV == MODE_LOCAL) OsMode = MODE_LOCAL;
	asN = Os4AppliedNumber(OsName, "SizeUm3", -1);
	if (asN >= 0) OsSizeUm3 = asN;
	asN = Os4AppliedNumber(OsName, "RollingBallUm", -1);
	if (asN >= 0) OsRollUm = asN;
	asN = Os4AppliedNumber(OsName, "PreBlurPx", -1);
	if (asN >= 0) OsBlur = asN;
	asN = Os4AppliedNumber(OsName, "SmoothingPx", -1);
	if (asN >= 0) OsMedian = asN;
	asN = Os4AppliedNumber(OsName, "Strictness", -1);
	if (asN > 0) OsStrict = asN;
	asV = Os4AppliedText(OsName, "Thresholding");
	for (asI = 0; asI < CP_METHODS.length; asI++) {
		asM = CP_METHODS[asI];
		if (lengthOf(asV) == lengthOf(asM)) {
			if (startsWith(asV, asM)) OsMethod = asM;
		}
	}
	asN = Os4AppliedNumber(OsName, "DetailUm", -1);
	if (asN > 0) OsWinUm = asN;
	asN = Os4AppliedNumber(OsName, "LocalIntensity", NaN);
	if (!isNaN(asN)) OsEdgeK = asN;
	asN = Os4AppliedNumber(OsName, "BrightnessFloor", NaN);
	if (!isNaN(asN)) OsFloorK = asN;
	asN = Os4AppliedNumber(OsName, "FillHoles", -1);
	if (asN == 0) OsFill = 0;
	if (asN == 1) OsFill = 1;
	//The readouts sheet's boxes, channels and background box
	asV = Os4AppliedText(OsName, "Readouts");
	if (asV != "") {
		AppliedReads = Os4RepeatReadReadouts(asV, 1);
		if (MeasureMask == "") {
			for (asI = 0; asI < AppliedReads.length; asI++) {
				asA = ReadoutPart(AppliedReads[asI], 0);
				AppliedReads[asI] = d2s(asA, 0) + ",0,0";
			}
		}
		asCount = ReadoutCount(AppliedReads);
		if (asCount == 0) AppliedReads = newArray(0);
		if (AppliedReads.length == OrId.length) AppliedOn = 1;
	}
	asV = Os4AppliedText(OsName, "Channels");
	asVChans = asV;
	if (asV != "") {
		AppliedChans = Os4RepeatReadChannels(asV, 1);
		AppliedOn = 1;
	}
	asV = Os4AppliedText(OsName, "SubtractBackground");
	//With no channel measured the 0 is no answer: the background box was not shown
	if (asVChans == "") asV = "";
	if (asV == "0") AppliedBackground = 0;
	if (asV == "0") AppliedOn = 1;
	if (asV == "1") AppliedOn = 1;
	asV = Os4AppliedText(OsName, "Output");
	if (asV != "") AppliedOutput = Os4RepeatReadOutput(asV, 1);
	asV = Os4AppliedText(OsName, "StackEndBlank");
	if (asV == "1") AppliedEdgeBlank = 1;
	//The time series' own: the summaries, the clock and the interval
	asV = Os4AppliedText(OsName, "OverTime");
	AppliedOverTime = OverTimeRead(asV);
	asClocks = newArray(CLOCK_SECONDS, CLOCK_FRAMES);
	asV = Os4AppliedText(OsName, "ClockMode");
	AppliedClock = TimecourseAppliedChoice(asV, asClocks, "");
	asN = Os4AppliedNumber(OsName, "FrameIntervalS", -1);
	if (asN > 0) AppliedIntervalS = asN;
}

//An applied value of structure atName, key atKey under OtherStructure3DT.<Name>.; "" when there is none
function Os4AppliedText(atName, atKey) {
	atFull = "OtherStructure3DT." + atName + "." + atKey;
	atV = GetStoredParameter(AppliedLines, atFull);
	return atV;
}

//The same, as a number; anElse when it is missing or does not read
function Os4AppliedNumber(anName, anKey, anElse) {
	anText = Os4AppliedText(anName, anKey);
	anV = parseFloat(anText);
	if (isNaN(anV)) return anElse;
	return anV;
}


// =====================================================================
//              Copied from Other structure 3D, byte for byte
// =====================================================================
/* Other structure 3D's detection, its preview, its readouts' catalogue, its
 * measuring of a column, its name's pieces, the 3D routines' background reader
 * and hot-pixel guard and the compiled helpers' callers, each a copy of
 * Subcellular compartments 3D.ijm's with its comment head, held identical by
 * verify.sh (shared_names; the 3D routines' functions by hand_copies with
 * their heads). On each frame "Original Image" is the frame FrameAs3D cut out
 * and "Selection Mask" that frame's planes of the mask, so this code reads one
 * frame as it reads one 3D selection. A function this program changes has a
 * name of its own (Os4...), above.
 */

/* The column on screen while the setup sheet asks: its middle plane, each
 * channel stretched on its own inside the outline, channels separable,
 * opened on OsChannel, as Intensity 3D shows its column. Display range only.
 * setDisplayMode throws on a single-image window, hence the channel-count
 * guard. Not placed here: this runs inside batch mode, with no window yet.
 */
function Os3ShowCell() {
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
        scShow = ActualChannel(OsChannel);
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

/* THE DETECTION'S DEFAULTS, Other structure's (OsDefaults, where the two
 * modes are weighed) with the size cutoff in cubic microns: 0.15 um3, Mito
 * morphology 3D's, the 2D 0.15 um2 times about a micron of axial extent, so
 * an object passes in 3D about when its projection would pass in 2D.
 * Smoothing 1 px, not 2: after the
 * half cut a 2 px median, wider than a small object's core, erased a
 * 0.335 um3 blob and a 0.1 um tubule at every brightness, which 1 px keeps.
 */
function Os3Defaults() {
    OsMode    = MODE_LOCAL;
    OsSizeUm3 = 0.15;
    OsMethod  = "Otsu";
    OsStrict  = 1.00;
    OsMedian  = 1;
    OsFill    = 0;
    OsRollUm  = 2.0;
    OsBlur    = 0.5;
    OsWinUm   = 2.0;
    OsEdgeK   = 3.0;
    OsFloorK  = 2.0;
    OsLargest = 0;
}

/* The preview window's fields, on a z stack: the threshold's own, Local's or
 * Global's (OsWaySection), then what is done to the channel before it and to
 * the mask after it, in the order they act. Os3TakePreview reads them back by
 * position, so the two change together, and OsFieldKeys with them. Largest
 * object only is the last, and only where the program offers it
 * (Os3BodyOffered).
 */
function Os3PreviewFields() {
    pfCube = "um" + fromCharCode(179);
    pfDetail = NvUnit(OsWinUm, "um", CellPxUm, 0);
    pfRoll = NvUnit(OsRollUm, "um", CellPxUm, 1);
    pfSize = NvUnit(OsSizeUm3, pfCube, CellVoxUm3, 0);
    pfSize = replace(pfSize, " px", " voxels");
    pfSmooth = "px";
    if (OsMedian <= 0) pfSmooth = "px  (off)";
    pfBlur = "px";
    if (OsBlur <= 0) pfBlur = "px  (off)";
    pfLocal = NvRow("Detail size", OsWinUm, 2, pfDetail, "sets how far a voxel's surroundings reach. About the size of the structure");
    pfLocal = pfLocal + ", " + NvRow("Local intensity", OsEdgeK, 2, "x", "sets how much brighter than its surroundings a voxel must be, in widths of the background's noise");
    pfLocal = pfLocal + ", " + NvRow("Brightness floor", OsFloorK, 2, "x", "sets how much brighter than the background it must also be, in widths of the background's noise");
    pfGlobal = OsMethodRow("Method", "sets the cutoff from the selection's own voxels");
    pfGlobal = pfGlobal + ", " + NvRow("Threshold strictness", OsStrict, 2, "x", "multiplies the method's cutoff. Higher keeps less");
    pfBefore = NvRow("Rolling ball radius", OsRollUm, 2, pfRoll, "subtracts the background. A ball smaller than the structure erases it (0 = off)");
    pfBefore = pfBefore + ", " + NvRow("Pre-threshold blur", OsBlur, 2, pfBlur, "blurs the channel in 3D before the threshold (0 = off)");
    pfAfter = NvRow("Smoothing", OsMedian, 0, pfSmooth, "smooths the structure's edge on each plane (0 = off)");
    pfAfter = pfAfter + ", " + NvBox("Fill interior holes", OsFill, "fills the holes closed in on every side");
    pfAfter = pfAfter + ", " + NvRow("Size cutoff", OsSizeUm3, 2, pfSize, "sets smallest allowed object volume");
    if (Os3BodyOffered == 1) pfAfter = pfAfter + ", " + NvBox("Largest object only", OsLargest, "keeps one object in each selection. For a single body, such as an organoid");
    OsFieldKeys = newArray("detail", "local", "floor", "method", "strict", "roll", "blur", "smoothing", "fill", "size");
    pfMethod = 0;
    for (pfM = 0; pfM < CP_METHODS.length; pfM++) {
        if (OsMethod == CP_METHODS[pfM]) pfMethod = pfM;
    }
    OsShown = newArray(d2s(OsWinUm, 9), d2s(OsEdgeK, 9), d2s(OsFloorK, 9), d2s(pfMethod, 0), d2s(OsStrict, 9),
        d2s(OsRollUm, 9), d2s(OsBlur, 9), d2s(OsMedian, 0), d2s(OsFill, 0), d2s(OsSizeUm3, 9));
    if (Os3BodyOffered == 1) {
        OsFieldKeys = Array.concat(OsFieldKeys, "largest");
        OsShown = Array.concat(OsShown, d2s(OsLargest, 0));
    }
    //A text expression led by a function call is read as a number
    pfOut = "" + OsWaySection(0, pfLocal) + ", " + OsWaySection(1, pfGlobal)
        + ", " + NvSection("Preprocessing", pfBefore) + ", " + NvSection("Postprocessing", pfAfter);
    return pfOut;
}

//The preview window's answer into the settings, by position (Os3PreviewFields)
function Os3TakePreview() {
    OsWinUm = NvField(0, OsWinUm, 0, 1, 1000000, "Detail size must be a number above 0");
    OsEdgeK = NvField(1, OsEdgeK, -1000000, 0, 1000000, "Local intensity must be a number");
    OsFloorK = NvField(2, OsFloorK, -1000000, 0, 1000000, "Brightness floor must be a number");
    OsMethod = OsMethodTyped(3);
    OsStrict = NvField(4, OsStrict, 0, 1, 1000000, "Threshold strictness must be a number above 0");
    OsRollUm = NvField(5, OsRollUm, 0, 0, 1000000, "Rolling ball radius must be a number, 0 or above");
    OsBlur = NvField(6, OsBlur, 0, 0, 1000000, "Pre-threshold blur must be a number, 0 or above");
    tpSmooth = NvField(7, OsMedian, 0, 0, 1000, "Smoothing must be a number, 0 or above");
    OsMedian = round(tpSmooth);
    OsFill = NvTick(8, OsFill);
    OsSizeUm3 = NvField(9, OsSizeUm3, 0, 0, 1000000000, "Size cutoff must be a number, 0 or above");
    if (Os3BodyOffered == 1) OsLargest = NvTick(10, OsLargest);
}

/* What the render found on the z stack open as Original Image: the objects of
 * the mask ofMask (Os3Objects) and the percent of the column's voxels they
 * fill. OsFoundN and OsFoundShare, both 0 for no mask.
 */
function Os3Found(ofMask) {
    OsFoundN = 0;
    OsFoundShare = 0;
    if (MaskEmpty) return;
    if (!isOpen(ofMask)) return;
    if (!isOpen(OS3_REGION)) return;
    OsFoundN = Os3Objects;
    selectImage(ofMask);
    run("Select None");
    Stack.getStatistics(ofN, ofMean);
    selectImage(OS3_REGION);
    run("Select None");
    Stack.getStatistics(ofN, ofCell);
    if (ofCell > 0) OsFoundShare = 100 * ofMean / ofCell;
}

/* THE PICTURE BESIDE THE PREVIEW WINDOW, "Structure preview": a stack on one
 * slider, "All planes", the brightest of every plane, then each plane, as the
 * threshold saw them, background subtracted and blurred, in gray on one linear
 * range (the projection's inside the outline). Under each stands a side view,
 * one row of pixels through every plane, at the same scale in z as in the
 * plane, which shows a structure smeared or cut in z as no plane does. White
 * marks at the edges say where each is cut: beside the plane the row, beside
 * the side view the plane shown. Each caption names the axes its picture shows,
 * x, y on the plane and x, z on the side view. It opens on the plane that holds most of the
 * structure.
 *
 * The row is the one that holds most of the structure, chosen once for a
 * selection (Os3RowAt), so a render does not move the side view under the eye.
 *
 * Overlay entries, named for the window: "Cell", the outline, yellow; then
 * "Structure", opaque magenta, one a plane; "Size", the size cutoff's circle,
 * the widest section of a ball of that volume; and the marks and captions.
 * Built even when nothing was found, from the same base with no structure on
 * it, so an empty result reads as "nothing found here" rather than a fault.
 */
function Os3BuildPreview(bpMask) {
    close("Structure preview");
    OsGuideOn = 0;
    if (!isOpen(OS3_BASE)) Os3RawBase();
    selectImage(OS3_BASE);
    run("Select None");
    getDimensions(bpW, bpH, bpC, bpZ, bpT);
    run("Z Project...", "projection=[Max Intensity]");
    rename("Os3 Preview Max");
    CellOutlineOn("Os3 Preview Max");
    autoBrightnessLinearFor(0);
    getMinAndMax(bpLo, bpHi);
    run("Select None");
    close("Os3 Preview Max");
    selectImage(OS3_BASE);
    run("Duplicate...", "title=[Os3 Preview Gray] duplicate");
    setMinAndMax(bpLo, bpHi);
    run("8-bit");
    run("Grays");

    bpHas = 0;
    if (bpMask != "") {
        if (isOpen(bpMask)) {
            if (!MaskEmpty) bpHas = 1;
        }
    }
    if (Os3RowAt < 0 || Os3RowAt >= bpH) Os3ChooseRow(bpMask, bpHas, bpW, bpH);
    bpRow = Os3RowAt;
    if (bpRow < 0) bpRow = floor(bpH / 2);

    //The picture's parts, down the page: a caption, the plane, a caption, the side view
    bpFont = maxOf(9, round(bpW / 18));
    //Smaller where the longest caption would run off a narrow picture
    setFont("SansSerif", bpFont, "antialiased");
    bpLong = getStringWidth("Plane " + d2s(bpZ, 0) + " of " + d2s(bpZ, 0) + " (x, y)") + 4;
    if (bpLong > bpW) bpFont = maxOf(6, floor(bpFont * bpW / bpLong));
    bpBand = round(bpFont * 1.7);
    bpSideH = maxOf(1, round(bpZ * CellPdUm / CellPxUm));
    bpSideY = bpBand + bpH + bpBand;
    //One row more, for the lower edge of the outline on the side view
    newImage("Structure preview", "RGB black", bpW, bpSideY + bpSideH + 1, bpZ + 1);
    Os3LayPlanes("Os3 Preview Gray", bpBand, bpRow, bpSideY, bpSideH);
    close("Os3 Preview Gray");

    //The outline on every plane, and where it stands on the side view
    bpFits = TitleDimensionsMatch("Original Image", OS3_BASE);
    selectImage("Original Image");
    bpCell = SelectionROI();
    if (bpCell && bpFits) {
        Roi.copy;
        run("Select None");
        selectImage("Structure preview");
        Roi.paste;
        Os3AddEntry("Cell", CELL_OUTLINE_COLOR, "", bpBand, 0);
    }
    selectImage("Original Image");
    run("Select None");
    if (isOpen(OS3_REGION)) {
        Os3SideOf(OS3_REGION, bpRow, bpSideH);
        Os3AddRegion("Os3 Preview Side", "Cell", CELL_OUTLINE_COLOR, "", bpSideY, 0);
        close("Os3 Preview Side");
    }

    //The structure: every plane together on the first slice, then plane by plane, and on the side view
    bpBest = 0;
    bpMost = 0;
    if (bpHas == 1) {
        selectImage(bpMask);
        run("Select None");
        run("Z Project...", "projection=[Max Intensity]");
        rename("Os3 Preview Side");
        run("Grays");
        Os3AddRegion("Os3 Preview Side", "Structure", "", MASK_FILL, bpBand, 1);
        close("Os3 Preview Side");
        for (bpz = 1; bpz <= bpZ; bpz++) {
            selectImage(bpMask);
            setSlice(bpz);
            getRawStatistics(bpN, bpMean);
            if (bpMean > bpMost) {
                bpMost = bpMean;
                bpBest = bpz;
            }
            Os3AddRegion(bpMask, "Structure", "", MASK_FILL, bpBand, bpz + 1);
        }
        Os3SideOf(bpMask, bpRow, bpSideH);
        Os3AddRegion("Os3 Preview Side", "Structure", "", MASK_FILL, bpSideY, 0);
        close("Os3 Preview Side");
    }
    Os3DrawSizeGuide(OsSizeUm3, bpW, bpH, bpBand);
    Os3DrawMarks(bpW, bpZ, bpBand, bpBand + bpRow, bpSideY, bpSideH);
    Os3DrawCaptions(bpZ, bpFont, bpBand, bpBand + bpH);
    selectImage("Structure preview");
    run("Select None");
    Overlay.show;
    if (bpBest < 1) bpBest = maxOf(1, round(bpZ / 2));
    setSlice(bpBest + 1);
}

/* The picture's base for a z stack the detection could not start on, one with no
 * usable outline: its channel as the file holds it
 */
function Os3RawBase() {
    selectImage("Original Image");
    run("Select None");
    getVoxelSize(CellPxUm, CellPhUm, CellPdUm, rbUnit);
    getDimensions(rbW, rbH, rbC, rbZ, rbT);
    rbSlot = ActualChannel(OsChannel);
    if (rbC > 1) run("Duplicate...", "title=[" + OS3_BASE + "] duplicate channels=" + d2s(rbSlot, 0));
    else run("Duplicate...", "title=[" + OS3_BASE + "] duplicate");
    selectImage(OS3_BASE);
    Overlay.remove;
    run("Grays");
}

/* The row the side view is cut along (Os3RowAt, from 0): the one with most of
 * the structure in it, over every plane, or halfway down the outline, not
 * kept, while there is none
 */
function Os3ChooseRow(crMask, crHas, crW, crH) {
    Os3RowAt = -1;
    if (crHas != 1) return;
    selectImage(crMask);
    run("Select None");
    run("Z Project...", "projection=[Sum Slices]");
    rename("Os3 Preview Side");
    run("Bin...", "x=" + d2s(crW, 0) + " y=1 bin=Average");
    crMost = 0;
    crTall = getHeight();
    for (cr = 0; cr < crTall; cr++) {
        crV = getPixel(0, cr);
        if (crV > crMost) {
            crMost = crV;
            Os3RowAt = cr;
        }
    }
    close("Os3 Preview Side");
}

/* The 8-bit stack lpGray onto "Structure preview": its brightest projection on
 * slice 1 and plane k on slice k + 1, each lpTop down, and on every slice the
 * side view, row lpRow through every plane, lpSideH tall, at lpSideY.
 */
function Os3LayPlanes(lpGray, lpTop, lpRow, lpSideY, lpSideH) {
    selectImage(lpGray);
    run("Select None");
    lpG = getImageID();
    run("Z Project...", "projection=[Max Intensity]");
    lpM = getImageID();
    setMinAndMax(0, 255);
    selectImage("Structure preview");
    lpD = getImageID();
    lpOut = eval("script", "(function() { var WM = Packages.ij.WindowManager;"
        + " var d = WM.getImage(" + d2s(lpD, 0) + "), g = WM.getImage(" + d2s(lpG, 0) + "), m = WM.getImage(" + d2s(lpM, 0) + ");"
        + " if (d == null || g == null || m == null) return 'gone';"
        + " var w = g.getWidth() | 0, n = g.getStackSize() | 0, from = g.getStack(), to = d.getStack(), k;"
        + " var side = new Packages.ij.process.ByteProcessor(w, n);"
        + " to.getProcessor(1).insert(m.getProcessor().convertToRGB(), 0, " + d2s(lpTop, 0) + ");"
        + " for (k = 1; k <= n; k++) {"
        + " to.getProcessor((k + 1) | 0).insert(from.getProcessor(k | 0).convertToRGB(), 0, " + d2s(lpTop, 0) + ");"
        + " Packages.java.lang.System.arraycopy(from.getPixels(k | 0), (" + d2s(lpRow, 0) + " * w) | 0, side.getPixels(), ((k - 1) * w) | 0, w); }"
        + " side.setInterpolationMethod(1);"
        + " var tall = side.resize(w, " + d2s(lpSideH, 0) + ").convertToRGB();"
        + " for (k = 1; k <= n + 1; k++) to.getProcessor(k | 0).insert(tall, 0, " + d2s(lpSideY, 0) + ");"
        + " return 'ok'; })();");
    if (lpOut != "ok") exit("The preview's planes could not be drawn:\n" + lpOut);
    selectImage(lpM);
    close();
}

/* Row soRow of the 0/255 stack soTitle through every plane, soH tall, as the
 * 0/255 image "Os3 Preview Side": each plane a band of its own, no value between
 */
function Os3SideOf(soTitle, soRow, soH) {
    selectImage(soTitle);
    run("Select None");
    soId = getImageID();
    getDimensions(soW, soTall, soC, soZ, soT);
    close("Os3 Preview Side");
    newImage("Os3 Preview Side", "8-bit black", soW, soH, 1);
    soTo = getImageID();
    soOut = eval("script", "(function() { var WM = Packages.ij.WindowManager;"
        + " var a = WM.getImage(" + d2s(soId, 0) + "), b = WM.getImage(" + d2s(soTo, 0) + ");"
        + " if (a == null || b == null) return 'gone';"
        + " var w = a.getWidth() | 0, n = a.getStackSize() | 0, h = " + d2s(soH, 0) + ", s = a.getStack(), out = b.getProcessor().getPixels();"
        + " for (var y = 0; y < h; y++) { var k = Math.min(n - 1, Math.floor((y + 0.5) * n / h));"
        + " Packages.java.lang.System.arraycopy(s.getPixels((k + 1) | 0), (" + d2s(soRow, 0) + " * w) | 0, out, (y * w) | 0, w); }"
        + " b.updateAndDraw(); return 'ok'; })();");
    if (soOut != "ok") exit("The preview's side view could not be drawn:\n" + soOut);
}

/* The foreground of the 0/255 image arTitle's slice shown as an entry of the
 * preview (Os3AddEntry), arDown pixels down. Nothing for a slice with none:
 * Create Selection on an all-black slice takes the whole frame.
 */
function Os3AddRegion(arTitle, arName, arStroke, arFill, arDown, arSlice) {
    selectImage(arTitle);
    run("Select None");
    getRawStatistics(arN, arMean);
    if (arN * arMean / 255 < 1) return;
    run("Create Selection");
    if (selectionType() < 0) return;
    Roi.copy;
    run("Select None");
    selectImage("Structure preview");
    Roi.paste;
    Os3AddEntry(arName, arStroke, arFill, arDown, arSlice);
}

/* The preview's selection as an overlay entry named aeName, moved aeDown pixels
 * down, on slice aeSlice alone or, 0, on every one. A fill has no stroke, which
 * would straddle the boundary and draw the structure a pixel wider.
 */
function Os3AddEntry(aeName, aeStroke, aeFill, aeDown, aeSlice) {
    getSelectionBounds(aeX, aeY, aeW, aeH);
    setSelectionLocation(aeX, aeY + aeDown);
    Roi.setName(aeName);
    if (aeFill == "") Overlay.addSelection(aeStroke, CELL_STROKE_PX);
    else Overlay.addSelection("", 0, aeFill);
    Overlay.setPosition(aeSlice);
    run("Select None");
}

/* The size cutoff as the widest section of a ball of that volume, a circle inset
 * on the plane (dgW x dgH, dgTop down the picture), so a number in cubic
 * microns can be held against the objects on screen. Not drawn when it would
 * fill more than half a plane. OsGuideOn 1 when it was.
 */
function Os3DrawSizeGuide(dgV, dgW, dgH, dgTop) {
    if (!(dgV > 0)) return;
    dgR = pow(3 * dgV / (4 * PI), 1 / 3);
    dgD = 2 * dgR / CellPxUm;
    if (dgD > dgW / 2) return;
    if (dgD > dgH / 2) return;
    selectImage("Structure preview");
    makeOval(GUIDE_INSET_PX, GUIDE_INSET_PX + dgTop, dgD, dgD);
    Roi.setName("Size");
    Overlay.addSelection(GUIDE_COLOR, 1);
    Overlay.setPosition(0);
    run("Select None");
    OsGuideOn = 1;
}

/* The white marks at the picture's left and right edges: at dmRow on the plane,
 * where the side view is cut, on every slice; and on the side view, where each
 * plane lies, on that plane's slice
 */
function Os3DrawMarks(dmW, dmZ, dmTop, dmRow, dmSideY, dmSideH) {
    dmLong = maxOf(4, round(dmW / 25));
    Os3DrawMark(0, dmLong, dmRow, 0);
    Os3DrawMark(dmW - dmLong, dmW, dmRow, 0);
    for (dm = 1; dm <= dmZ; dm++) {
        dmAt = dmSideY + (dm - 0.5) * dmSideH / dmZ;
        Os3DrawMark(0, dmLong, dmAt, dm + 1);
        Os3DrawMark(dmW - dmLong, dmW, dmAt, dm + 1);
    }
}

function Os3DrawMark(mkFrom, mkTo, mkY, mkSlice) {
    selectImage("Structure preview");
    makeLine(mkFrom, mkY, mkTo, mkY);
    Roi.setName("Mark");
    Overlay.addSelection("white", 1);
    Overlay.setPosition(mkSlice);
    run("Select None");
}

//The captions: the plane's own on each slice, the side view's on every one
function Os3DrawCaptions(dcZ, dcFont, dcBand, dcSide) {
    selectImage("Structure preview");
    setFont("SansSerif", dcFont, "antialiased");
    setColor(255, 255, 255);
    dcBase = dcBand - round(dcFont * 0.4);
    Overlay.drawString("Side view (x, z)", 2, dcSide + dcBase);
    Overlay.setPosition(0);
    Overlay.drawString("All planes (x, y)", 2, dcBase);
    Overlay.setPosition(1);
    for (dc = 1; dc <= dcZ; dc++) {
        Overlay.drawString("Plane " + d2s(dc, 0) + " of " + d2s(dcZ, 0) + " (x, y)", 2, dcBase);
        Overlay.setPosition(dc + 1);
    }
}

/* THE STRUCTURE IN 3D, the window OS3_MASK_TITLE: an 8-bit 0/255 stack of
 * the column's planes, foreground the structure, clipped to the outline on
 * every plane and size-gated, and its objects as 16-bit labels, OS3_LABELS,
 * 26-connected, numbered 1..N in raster order of each one's first voxel (z,
 * then y, then x): the numbers <Name>_Mask and Per object carry. Os3Objects is
 * N. OS3_REGION is the column, the outline filled on every plane. Returns the
 * mask's title, or "" when the selection cannot be thresholded, with
 * OsFailReason. Sets MaskEmpty.
 *
 * Used identically by the preview and the measurement pass, so the preview is
 * honest about what will be measured. forPreview 1 also keeps the preview's
 * base, OS3_BASE.
 *
 * Every size converts through this selection's own voxel, which Open3DImage
 * requires in microns: CellPxUm the pixel width, CellPdUm the z step,
 * CellVoxUm3 a voxel's volume.
 */
function Os3Thresholding(forPreview) {
    close(OS3_MASK_TITLE);
    close(OS3_LABELS);
    close(OS3_REGION);
    close(OS3_BASE);
    close(OS3_CAVITY);
    close(OS3_FLOOR);
    close("Os3 Unfilled");
    MaskEmpty = true;
    OsFailReason = "";
    Os3Objects = 0;
    OsHotN = 0;
    if (OsChannel < 1) {
        OsFailReason = "no channel to find the structure on";
        return "";
    }
    selectImage("Original Image");
    getVoxelSize(ctPw, ctPh, ctPd, ctUnit);
    CellPxUm = ctPw;
    CellPhUm = ctPh;
    CellPdUm = ctPd;
    CellVoxUm3 = ctPw * ctPh * ctPd;
    ctHaveCell = SelectionROI();
    if (!ctHaveCell) {
        OsFailReason = "no usable outline in the overlay";
        return "";
    }
    getDimensions(ctW, ctH, ctC, ctZ, ctT);
    run("Select None");
    //The column: the outline filled on every plane
    newImage(OS3_REGION, "8-bit black", ctW, ctH, ctZ);
    ctIn = CellOutlineOn(OS3_REGION);
    if (!ctIn) {
        close(OS3_REGION);
        OsFailReason = "the outline could not be placed on the z stack";
        return "";
    }
    setColor(255);
    for (ctz = 1; ctz <= ctZ; ctz++) {
        setSlice(ctz);
        fill();
    }
    run("Select None");

    //The channel through every plane, its outline left behind
    ctSlot = ActualChannel(OsChannel);
    selectImage("Original Image");
    run("Select None");
    if (ctC > 1) run("Duplicate...", "title=[" + OS3_MASK_TITLE + "] duplicate channels=" + d2s(ctSlot, 0));
    else run("Duplicate...", "title=[" + OS3_MASK_TITLE + "] duplicate");
    run("Remove Overlay");
    selectImage("Original Image");
    run("Select None");

    /* CAMERA HOT PIXELS, repaired on the z stack's field background and its
     * noise width before anything is filtered (the 3D routines'
     * Repair3DHotPixels). A hot pixel is a column through every plane, which
     * the size cutoff in um3 keeps: one pixel on 30 planes is 30 voxels. Only
     * this working copy is repaired; every intensity readout reads the
     * selection's own voxels. With no background read, the guard is off and
     * the selection named, once, by the measurement pass.
     */
    ctBg = Bg3D[OsChannel - 1];
    ctBgW = BgW3D[OsChannel - 1];
    if (isNaN(ctBg)) {
        if (forPreview == 0) Os3NoteNoGuard();
    }
    OsHotN = Repair3DHotPixels(OS3_MASK_TITLE, ctBg, ctBgW);
    selectImage(OS3_MASK_TITLE);
    idWork = getImageID();

    //Local's floor on the z stack's field background, before the rolling ball takes the background off (Os3FloorMask)
    if (OsMode != MODE_GLOBAL) Os3FloorMask(idWork, ctBg, ctBgW);
    selectImage(idWork);

    //The rolling ball, plane by plane: Fiji has no 3D rolling ball
    ctRollPx = OsRollUm / CellPxUm;
    run("Select None");
    if (ctRollPx >= 1) run("Subtract Background...", "rolling=" + d2s(ctRollPx, 0) + " stack");

    /* THE PRE-BLUR IN 3D, THE SAME DISTANCE IN MICRONS IN Z, in planes (Nuclei
     * 3D's rule): a z sigma in planes equal to the plane's would blur a fine z
     * step too little, a coarse one too much. Not the axial blur ratio's
     * three times the xy sigma: the blur spreads a structure along z
     * before the cut, and its volume is the readout. A drawn
     * ellipsoid read 24% taller and 20% larger in volume with the three
     * times. The Local mode's local mean keeps the ratio (Os3ThresholdLocal).
     */
    selectImage(idWork);
    run("Select None");
    if (OsBlur > 0) {
        ctBlurZ = OsBlur * CellPxUm / CellPdUm;
        run("Gaussian Blur 3D...", "x=" + d2s(OsBlur, 4) + " y=" + d2s(OsBlur, 4) + " z=" + d2s(ctBlurZ, 4));
    }

    //The picture the operator judges a boundary against is the picture the threshold saw
    if (forPreview == 1) {
        selectImage(idWork);
        run("Select None");
        run("Duplicate...", "title=[" + OS3_BASE + "] duplicate");
        run("Grays");
        selectImage(idWork);
    }

    if (OsMode == MODE_GLOBAL) {
        ctOk = Os3ThresholdGlobal(idWork);
    } else {
        ctOk = Os3ThresholdLocal(idWork);
        if (ctOk) {
            if (Os3WideNoise == 1) {
                if (forPreview == 0) Os3NoteWide();
            }
        }
    }
    if (!ctOk) {
        close(OS3_MASK_TITLE);
        close(OS3_FLOOR);
        close("Os3FlatWork");
        close("Os3FlatRegion");
        return "";
    }
    selectWindow(OS3_MASK_TITLE);
    run("Grays");

    //---- clipped to the column, every plane ----
    imageCalculator("AND stack", OS3_MASK_TITLE, OS3_REGION);

    /* The median on the clipped mask, PLANE BY PLANE, never before the clip
     * (the selection-only rule): run on the whole box, a neighbour's structure
     * in its corners could join this selection's mask. Plane by plane rather
     * than Median 3D: a 3D median of radius r erases every object thinner in z
     * than about 2r + 1 planes, and a structure a plane or two deep is common
     * at a confocal z step; in the plane it smooths the outline as the 2D
     * median does. The column is cleared again after it.
     */
    if (OsMedian > 0) {
        selectImage(OS3_MASK_TITLE);
        run("Select None");
        run("Median...", "radius=" + d2s(OsMedian, 0) + " stack");
        imageCalculator("AND stack", OS3_MASK_TITLE, OS3_REGION);
    }

    /* Holes filled after the clip, and ENCLOSED IN 3D: background no 6-connected
     * path of background joins to a face of the box (the compiled cavity fill,
     * Mito morphology 3D's). Outside the outline is cleared by now and reaches
     * the box's faces, so only genuine interior cavities fill. A hole filled
     * plane by plane instead would fill the lumen of a ring the cytosol
     * passes through in z, which in 3D is no hole.
     */
    OsFilledVox = 0;
    //What the threshold found before the fill, for the cavity volume (Os3BuildCavity)
    ctCavity = 0;
    if (forPreview == 0) {
        if (Os3CavityOn == 1) ctCavity = 1;
    }
    if (ctCavity == 1) {
        if (OsFill == 1) {
            selectImage(OS3_MASK_TITLE);
            run("Select None");
            run("Duplicate...", "title=[Os3 Unfilled] duplicate");
        }
    }
    if (OsFill == 1) OsFilledVox = Mt3FillCavities3D(OS3_MASK_TITLE);

    //The size gate in um3, on 26-connected objects, and the objects numbered
    ctMinVox = Os3MinVoxels(OsSizeUm3, CellVoxUm3);
    Os3Objects = LabelRegions3D(OS3_MASK_TITLE, OS3_LABELS, 1, ctMinVox);
    //The mask is the objects the gate kept
    selectImage(OS3_LABELS);
    run("Select None");
    run("Duplicate...", "title=[Os3 Gated] duplicate");
    setThreshold(1, 65535);
    run("Convert to Mask", "method=Default background=Dark black");
    close(OS3_MASK_TITLE);
    selectImage("Os3 Gated");
    rename(OS3_MASK_TITLE);
    run("Select None");
    //Largest object only: the one body, the preview's too
    if (OsLargest == 1) {
        if (Os3Objects > 1) Os3KeepLargest();
    }
    if (ctCavity == 1) Os3BuildCavity();
    if (Os3Objects > 0) MaskEmpty = false;
    return OS3_MASK_TITLE;
}

/* LARGEST OBJECT ONLY (OsLargest): of the objects the
 * size cutoff kept (OS3_LABELS), the one of most voxels, the first in raster
 * order on a tie, made the mask, and labelled again as object 1. Its voxels
 * from the compiled object statistics (ObjectStatsCall's labels3d), whose rows
 * come lowest label first.
 */
function Os3KeepLargest() {
    selectImage(OS3_LABELS);
    klLab = getImageID();
    selectImage("Original Image");
    klRaw = getImageID();
    klSlot = ActualChannel(OsChannel);
    klOut = ObjectStatsCall("labels3d|" + d2s(klLab, 0) + "|" + d2s(klRaw, 0) + "|" + d2s(klSlot, 0));
    klRows = split(klOut, "\n");
    klBest = 0;
    klMost = 0;
    for (kl = 1; kl < klRows.length; kl++) {
        klF = split(klRows[kl], ",");
        klK = parseInt(klF[0]);
        klN = parseInt(klF[1]);
        if (klK < 1) continue;
        if (klN > klMost) {
            klMost = klN;
            klBest = klK;
        }
    }
    if (klBest < 1) return;
    selectImage(OS3_LABELS);
    run("Select None");
    run("Duplicate...", "title=[Os3 Largest] duplicate");
    setThreshold(klBest, klBest);
    run("Convert to Mask", "method=Default background=Dark black");
    close(OS3_LABELS);
    close(OS3_MASK_TITLE);
    selectImage("Os3 Largest");
    rename(OS3_MASK_TITLE);
    run("Select None");
    Os3Objects = LabelRegions3D(OS3_MASK_TITLE, OS3_LABELS, 1, 1);
}

/* THE CAVITIES (the cavity volume readout), OS3_CAVITY,
 * 0/255: the voxels the 3D cavity fill adds to the structure as kept, enclosed
 * in 3D so that no 6-connected path of background reaches the box's faces
 * (Mt3FillCavities3D). With Fill interior holes on, the fill already ran: the
 * mask as kept less what the threshold found before it ("Os3 Unfilled"), so a
 * cavity inside an object the size cutoff or Largest object only dropped is
 * not counted. With it off, the fill on a copy of the mask, less the mask.
 * Either way, the lumen of a hollow body. A cavity the stack's first or last
 * plane opens is not enclosed, and is not counted.
 */
function Os3BuildCavity() {
    close(OS3_CAVITY);
    if (OsFill == 1) {
        imageCalculator("Subtract create stack", OS3_MASK_TITLE, "Os3 Unfilled");
        rename(OS3_CAVITY);
        close("Os3 Unfilled");
        return;
    }
    close("Os3 Filled");
    selectImage(OS3_MASK_TITLE);
    run("Select None");
    run("Duplicate...", "title=[Os3 Filled] duplicate");
    bcAdded = Mt3FillCavities3D("Os3 Filled");
    imageCalculator("Subtract create stack", "Os3 Filled", OS3_MASK_TITLE);
    rename(OS3_CAVITY);
    close("Os3 Filled");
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

/* GLOBAL in 3D: the 2D routine's ThresholdGlobal over the column's voxels.
 * The planes are laid side by side (I3Montage, every voxel copied as it is),
 * the column's voxels selected on them (Os3ColumnOn), and the method read
 * there, so its histogram is the voxels inside the outline through every plane
 * and nothing else. The display range is set from the same voxels, never
 * resetMinAndMax(), which sets a 16-bit image to Fiji's 16-bit range
 * preference (rulebook), as the 2D routine sets it from the outline's pixels.
 * THE RANGE DECIDES THE CUT for every method but Otsu: with no-reset a 16-bit
 * image is binned over
 * its display range, so the box's range, a bright block outside the outline
 * in it, puts a dim structure and its background in one bin (tested at
 * 230 on 200 beside a block of 60000 outside the outline, found by Default
 * over the column's range, nothing over the box's). Otsu at 16-bit reads the
 * values themselves. The low bound times the
 * strictness, then the stack cut on its values in 32-bit, so a voxel at or
 * above the cut is kept exactly whatever the bound's fraction.
 */
function Os3ThresholdGlobal(tgWork) {
    I3Montage(tgWork, "Os3FlatWork");
    I3Montage(OS3_REGION, "Os3FlatRegion");
    tgIn = Os3ColumnOn("Os3FlatWork");
    if (!tgIn) return false;
    getRawStatistics(tgRn, tgRm, tgRlo, tgRhi);
    setMinAndMax(tgRlo, tgRhi);
    tgMethod = OsMethod;
    tgBins = "";
    if (tgMethod == "Otsu" && bitDepth() == 16) tgBins = " 16-bit";
    setAutoThreshold(tgMethod + " dark no-reset" + tgBins);
    getThreshold(tgLo, tgHi);
    run("Select None");
    close("Os3FlatWork");
    close("Os3FlatRegion");
    //A misspelled method neither aborts nor falls back: it leaves the threshold at -1..-1
    if (tgLo < 0 || tgHi < 0) {
        OsFailReason = "the threshold method " + OsMethod + " was not applied";
        return false;
    }
    tgLo = tgLo * OsStrict;
    if (tgLo > tgHi) tgLo = tgHi;
    if (tgLo < 0)    tgLo = 0;
    selectImage(tgWork);
    run("Select None");
    run("32-bit");
    setThreshold(tgLo, tgHi);
    run("Convert to Mask", "method=Default background=Dark black");
    /* One value everywhere, as on a frame a stopped series was filled out with:
     * the methods give that value as the cut and every pixel passes it, so the
     * whole selection would be one object. Nothing is found instead
     */
    if (tgRhi <= tgRlo) run("Set...", "value=0 stack");
    return true;
}

/* LOCAL in 3D: how far each voxel stands above its own neighbourhood in 3D.
 * The 2D routine's ThresholdLocal with Mito morphology 3D's local mean: a
 * Gaussian Blur 3D, its xy sigma from the Detail size by OpenCV's
 * window-to-sigma rule (the 2D routine's), its z sigma the axial blur ratio
 * times that in microns, in planes. Cut at the difference's median, taken
 * INSIDE THE OUTLINE THROUGH EVERY PLANE (the planes side by side,
 * Os3ColumnOn; the 2D routine's PercentileOfCurrent on them), plus Local
 * intensity times a noise width, and ANDed with a floor.
 *
 * LOCAL INTENSITY COUNTS IN THE Z STACK'S FIELD NOISE WIDTHS:
 * the noise width Os3FloorMask's floor stands on (Os3FieldW),
 * when the background was read. It does not depend on what the column holds,
 * as the difference's own spread in the column did: a body filling half its
 * column made that spread its own edges, and Local intensity 3 above it found
 * nothing. With no background read, the difference's spread
 * in the column (median less 15.87th percentile), as before.
 *
 * UNLESS THE COLUMN'S OWN NOISE WIDTH IS MORE THAN OS3_WIDE_NOISE TIMES THE
 * FIELD'S (Os3ColumnNoise, read by Os3FloorMask): then Local intensity counts
 * in the column's own, and the selection is named (Os3NoteWide). Such a
 * background read is not the noise the cell sits in. On idr0041's TUBB2C
 * cell, recorded at about a photon a voxel, the box read found the
 * detector's dark level, a width of 17 to 38 against a column noise of about
 * 2,000, and Local counted in it kept two fifths of the column, more than
 * nine tenths of it outside the chromatin (against the atlas's own
 * chromatin masks). It read 54 to 119 there. Every other set read 9.1 or less:
 * OpenCell ER 2.0 to 3.9 and Golgi 1.2 to 2.4 (their shot noise), Fast4DReg's
 * No drift set up to 9.1, a drawn texture 6.3 (its edges),
 * drawn noise about 1. One OpenCell ER column
 * whose box read found 24 against its neighbours' 101 to 184 read 16.6. The
 * floor keeps the field's width: it stands on the background, whose own
 * width that is.
 *
 * THE FLOOR STANDS ON THE Z STACK'S FIELD BACKGROUND: OS3_FLOOR, made by
 * Os3FloorMask before the rolling ball, the voxels Brightness floor noise
 * widths above it. It does not depend on how much of the column the structure
 * fills, as a floor on the column's own median did: an organoid filling half
 * its column lifted that median into the body, and the floor above the body
 * found nothing. With no background read there is no
 * OS3_FLOOR, and the floor is the column's median plus Brightness floor times
 * the column's noise width (median less 15.87th percentile), as before.
 *
 * THE HALF CUT, ANDed with both: a voxel stays only where
 * its difference is at least OS3_HALF_SHARE of the largest difference inside
 * the outline within OS3_HALF_UM of it in 3D (Os3HalfCut). Mito morphology's
 * trim with a ball for its disc. Without it the volume grew with brightness,
 * since a brighter object's blur stands above a cut in noise widths further
 * out: on drawn objects 1.4 to 2.9 times over a fourfold range of brightness,
 * up to 1.75 times the true volume. With it the volume stays flat from 16 to
 * 64 noise widths and within 5% of the true volume at Smoothing 0 and 1.
 * It binds
 * only above about Local intensity / OS3_HALF_SHARE noise widths, and at an
 * organoid's voxels its reach is under a voxel. An isolated speck is its own
 * largest and stays.
 *
 * The blurs see the whole box, and must. 32-bit before the subtract: the
 * difference is signed. Both cuts are held on 32-bit values.
 */
function Os3ThresholdLocal(tlWork) {
    tlWinPx = OsWinUm / CellPxUm;
    if (tlWinPx < 3) tlWinPx = 3;
    tlSigma = 0.3 * ((tlWinPx - 1) * 0.5 - 1) + 0.8;
    if (tlSigma < 0.5) tlSigma = 0.5;
    tlZ = AXIAL_RATIO * tlSigma * CellPxUm / CellPdUm;

    // ---- the floor on the column's median, only where no background was read ----
    I3Montage(OS3_REGION, "Os3FlatRegion");
    tlOwn = isOpen(OS3_FLOOR);
    tlFloor = 0;
    if (!tlOwn) {
        I3Montage(tlWork, "Os3FlatWork");
        tlIn = Os3ColumnOn("Os3FlatWork");
        if (!tlIn) return false;
        tlMed = PercentileOfCurrent(50.0);
        tlP16 = PercentileOfCurrent(15.87);
        run("Select None");
        close("Os3FlatWork");
        tlSig = tlMed - tlP16;
        if (tlSig <= 0) tlSig = 1;
        tlFloor = tlMed + OsFloorK * tlSig;
    }

    // ---- the local difference ----
    selectImage(tlWork);
    run("Select None");
    run("Duplicate...", "title=_localmean3d duplicate");
    run("32-bit");
    run("Gaussian Blur 3D...", "x=" + d2s(tlSigma, 4) + " y=" + d2s(tlSigma, 4) + " z=" + d2s(tlZ, 4));
    selectImage(tlWork);
    run("Duplicate...", "title=_diff3d duplicate");
    run("32-bit");
    imageCalculator("Subtract stack", "_diff3d", "_localmean3d");
    close("_localmean3d");

    //The difference's middle inside the column, and its spread there, which Local intensity is in units of with no background read
    I3Montage("_diff3d", "Os3FlatWork");
    tlIn = Os3ColumnOn("Os3FlatWork");
    if (!tlIn) {
        close("_diff3d");
        return false;
    }
    tlDMed = PercentileOfCurrent(50.0);
    tlDP16 = PercentileOfCurrent(15.87);
    run("Select None");
    close("Os3FlatWork");
    close("Os3FlatRegion");
    tlDSig = tlDMed - tlDP16;
    //The background read: the z stack's field noise width instead, or the column's own when that is more than OS3_WIDE_NOISE times wider
    Os3WideNoise = 0;
    if (tlOwn) {
        if (Os3FieldW > 0) {
            tlDSig = Os3FieldW;
            if (Os3ColNoise > OS3_WIDE_NOISE * Os3FieldW) {
                tlDSig = Os3ColNoise;
                Os3WideNoise = 1;
            }
        }
    }
    if (tlDSig <= 0) tlDSig = 1;

    //The half cut's keep mask, read from the difference before it is cut
    Os3HalfCut("_diff3d");

    selectImage("_diff3d");
    setThreshold(tlDMed + OsEdgeK * tlDSig, 1e30);
    run("Convert to Mask", "method=Default background=Dark black");

    //The floor ANDed with the local result: the background's, or the column's on the working values
    if (tlOwn) {
        imageCalculator("AND stack", "_diff3d", OS3_FLOOR);
        close(OS3_FLOOR);
    } else {
        selectImage(tlWork);
        run("Select None");
        run("Duplicate...", "title=_floor3d duplicate");
        run("32-bit");
        setThreshold(tlFloor, 1e30);
        run("Convert to Mask", "method=Default background=Dark black");
        imageCalculator("AND stack", "_diff3d", "_floor3d");
        close("_floor3d");
    }

    //And the half cut: a voxel stays only near enough the brightest near it
    imageCalculator("AND stack", "_diff3d", "_half3d");
    close("_half3d");

    //The gated difference takes the working image's title, so the caller
    //carries on with one window whichever mode ran
    close(OS3_MASK_TITLE);
    selectImage("_diff3d");
    rename(OS3_MASK_TITLE);
    run("Select None");
    return true;
}

/* The half cut's keep mask (OS3_HALF_SHARE, OS3_HALF_UM): "_half3d", a 0/255
 * stack, 255 where hcDiff, each voxel's difference over its local mean, is at
 * least OS3_HALF_SHARE of the largest difference within OS3_HALF_UM. The
 * largest is ImageJ's Maximum 3D (an ellipsoid of OS3_HALF_UM in pixels and in
 * planes, from the voxel) of hcDiff inside the column OS3_REGION and far below
 * everything outside it, so only the selection's own voxels set it. Every
 * voxel inside is its own neighbour, so its largest is never that floor. What
 * comes out outside the outline means nothing: the mask is cleared there
 * after. hcDiff untouched.
 */
function Os3HalfCut(hcDiff) {
    close("_half3d");
    selectImage(OS3_REGION);
    run("Select None");
    run("Duplicate...", "title=_halfmax3d duplicate");
    run("32-bit");
    //0 inside the outline, -2.55e30 outside, then the difference added
    run("Subtract...", "value=255 stack");
    run("Multiply...", "value=1e28 stack");
    imageCalculator("Add stack", "_halfmax3d", hcDiff);
    selectImage("_halfmax3d");
    run("Select None");
    hcR = OS3_HALF_UM / CellPxUm;
    hcRz = OS3_HALF_UM / CellPdUm;
    run("Maximum 3D...", "x=" + d2s(hcR, 4) + " y=" + d2s(hcR, 4) + " z=" + d2s(hcRz, 4));
    run("Multiply...", "value=" + d2s(OS3_HALF_SHARE, 4) + " stack");
    selectImage(hcDiff);
    run("Select None");
    run("Duplicate...", "title=_half3d duplicate");
    imageCalculator("Subtract stack", "_half3d", "_halfmax3d");
    close("_halfmax3d");
    selectImage("_half3d");
    run("Select None");
    setThreshold(0, 1e30);
    run("Convert to Mask", "method=Default background=Dark black");
}

/* LOCAL'S FLOOR ON THE Z STACK'S FIELD BACKGROUND: OS3_FLOOR, a 0/255 stack
 * of the voxels of fmWork at least the background fmBg plus Brightness floor
 * times its noise width fmW, after the pre-threshold blur the working copy
 * gets (in 3D, the same distance in microns in z). Taken from the copy as the
 * hot-pixel repair leaves it and before the rolling ball, since the
 * background is what the rolling ball takes off. None when the background was
 * not read: Os3ThresholdLocal then floors on the column's median. fmW is kept
 * in Os3FieldW, the noise width Local intensity counts in (NaN with no floor),
 * and the column's own noise width in Os3ColNoise (Os3ColumnNoise), which
 * Local intensity counts in instead when it is more than OS3_WIDE_NOISE times
 * wider.
 */
function Os3FloorMask(fmWork, fmBg, fmW) {
    close(OS3_FLOOR);
    Os3FieldW = NaN;
    Os3ColNoise = NaN;
    if (isNaN(fmBg) || isNaN(fmW)) return;
    Os3FieldW = fmW;
    Os3ColNoise = Os3ColumnNoise(fmWork);
    selectImage(fmWork);
    run("Select None");
    run("Duplicate...", "title=[" + OS3_FLOOR + "] duplicate");
    run("32-bit");
    if (OsBlur > 0) {
        fmZ = OsBlur * CellPxUm / CellPdUm;
        run("Gaussian Blur 3D...", "x=" + d2s(OsBlur, 4) + " y=" + d2s(OsBlur, 4) + " z=" + d2s(fmZ, 4));
    }
    setThreshold(fmBg + OsFloorK * fmW, 1e30);
    run("Convert to Mask", "method=Default background=Dark black");
}

/* The column's voxels made the selection of the flat image cfTitle, the
 * planes laid side by side as "Os3FlatRegion" lays the column (I3Montage of
 * OS3_REGION): its 255 pixels selected and pasted, so a statistic is taken
 * over the voxels inside the outline through every plane and not over the
 * box. False, with OsFailReason, when the column has no voxel.
 */
function Os3ColumnOn(cfTitle) {
    selectImage("Os3FlatRegion");
    run("Select None");
    setThreshold(255, 255);
    run("Create Selection");
    cfType = selectionType();
    resetThreshold();
    if (cfType < 0) {
        OsFailReason = "the outline could not be placed to set the threshold";
        return false;
    }
    Roi.copy;
    run("Select None");
    selectImage(cfTitle);
    run("Select None");
    Roi.paste;
    return true;
}

/* Percentile of the current image over its current selection, in real
 * intensity units.
 *
 * ⚠ AT 8-BIT, 256 BINS AND NO OTHER COUNT: any other count drops the selection
 * and counts the whole crop [rulebook, getHistogram is value-indexed at 8-bit].
 * At 16- and 32-bit, PCT_BINS over the selection's own min..max (the
 * five-argument form, which honours the selection at both depths), the bin's
 * centre returned. Many bins, because the range is the brightest pixel's: a
 * saturated cluster made each of 1024 bins about 60 grey levels wide, a spread
 * of 30 read as 0, and the structure flooded.
 */
function PercentileOfCurrent(pct) {
    getRawStatistics(poN, poMean, poMin, poMax);
    if (poN < 1) return 0;
    poWant = poN * pct / 100.0;
    poRun = 0;
    if (bitDepth() == 8) {
        getHistogram(poVals, poCounts, 256);
        for (po = 0; po < 256; po++) {
            poRun = poRun + poCounts[po];
            if (poRun >= poWant) return poVals[po];
        }
        return poMax;
    }
    if (poMax <= poMin) return poMin;
    getHistogram(poVals, poCounts, PCT_BINS, poMin, poMax);
    for (po2 = 0; po2 < PCT_BINS; po2++) {
        poRun = poRun + poCounts[po2];
        if (poRun >= poWant) return poMin + (po2 + 0.5) * (poMax - poMin) / PCT_BINS;
    }
    return poMax;
}

//A selection thresholded with the hot-pixel guard off, its background unread: counted, the first twelve named
function Os3NoteNoGuard() {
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

//A selection whose Local intensity counted in its column's own noise width (Os3ThresholdLocal): counted, the first twelve named
function Os3NoteWide() {
    nwLine = "" + CleanName;
    if (indexOf(WideSeen, "|" + nwLine + "|") >= 0) return;
    WideSeen = WideSeen + nwLine + "|";
    if (WideN < 12) {
        if (WideNames == "") WideNames = nwLine;
        else WideNames = WideNames + "\n" + nwLine;
    }
    if (WideN == 12) WideNames = WideNames + "\n...and more";
    WideN++;
}

/* THE COLUMN'S OWN NOISE WIDTH, in grey levels: 1.4826 x the median absolute
 * difference between each voxel of cnWork and its neighbour along x, over
 * root 2, over the voxels inside the outline through every plane (OS3_REGION)
 * whose neighbour is in the box too. A difference between neighbours is
 * blind to anything broader than a voxel, and the median to the few voxels at
 * an edge, so it reads the noise the column's voxels carry: the detector's
 * and the signal's shot noise, which the field background's width leaves out.
 * Two crops a voxel apart, so no voxel is set against the box's edge. Read on
 * the copy as the hot-pixel repair leaves it, before the rolling ball and the
 * blur, as the field's width is. NaN when the column has no such voxel.
 */
function Os3ColumnNoise(cnWork) {
    selectImage(cnWork);
    run("Select None");
    getDimensions(cnW, cnH, cnC, cnZ, cnT);
    if (cnW < 3) return NaN;
    makeRectangle(1, 0, cnW - 1, cnH);
    run("Duplicate...", "title=_nbr3d duplicate");
    run("32-bit");
    selectImage(cnWork);
    makeRectangle(0, 0, cnW - 1, cnH);
    run("Duplicate...", "title=_nbl3d duplicate");
    run("32-bit");
    selectImage(cnWork);
    run("Select None");
    imageCalculator("Subtract stack", "_nbr3d", "_nbl3d");
    close("_nbl3d");
    selectImage("_nbr3d");
    run("Abs", "stack");
    selectImage(OS3_REGION);
    makeRectangle(0, 0, cnW - 1, cnH);
    run("Duplicate...", "title=_nbreg3d duplicate");
    selectImage(OS3_REGION);
    run("Select None");
    I3Montage("_nbreg3d", "Os3FlatNbRegion");
    close("_nbreg3d");
    I3Montage("_nbr3d", "Os3FlatNb");
    close("_nbr3d");
    selectImage("Os3FlatNbRegion");
    run("Select None");
    setThreshold(255, 255);
    run("Create Selection");
    cnType = selectionType();
    resetThreshold();
    if (cnType < 0) {
        close("Os3FlatNbRegion");
        close("Os3FlatNb");
        return NaN;
    }
    Roi.copy;
    run("Select None");
    close("Os3FlatNbRegion");
    selectImage("Os3FlatNb");
    run("Select None");
    Roi.paste;
    cnMed = PercentileOfCurrent(50.0);
    run("Select None");
    close("Os3FlatNb");
    return 1.4826 * cnMed / sqrt(2);
}

//Every working image the detection and one selection's measurement make; Original Image is left
function Os3CloseWork() {
    close(OS3_MASK_TITLE);
    close(OS3_LABELS);
    close(OS3_REGION);
    close(OS3_BASE);
    close(OS3_CAVITY);
    close("Os3 Unfilled");
    close("Os3 Filled");
    close("Os3 Largest");
    close("Os3 Shape");
    close("Os3 Count");
    close("_localmean3d");
    close("_diff3d");
    close("_floor3d");
    close(OS3_FLOOR);
    close("Os3FlatWork");
    close("Os3FlatRegion");
    close("Os3 Gated");
    close("Os3 Saved Empty");
    close("Os3 Part Region");
    close("Os3 Part Structure");
    close("Os3 Part Labels");
    close("Os3 Part Ones");
    close("Os3 Part Count");
    close("Os3 Mask Ones");
    close("Os3 Mask Labels");
    close("Selection Mask");
    close("Structure preview");
}

/* THE READOUTS, Other structure's catalogue (BuildOsReadouts, where each list
 * is described) over voxels: the volume where 2D has the area, the volume
 * fraction where it has the area fraction, and after the object count its
 * density per cubic micron of the selection's column; then the flag for
 * objects on the stack's first or last plane, QC_Touches_Stack_End_3D, region
 * Q, a column of its own (named by Os3FlagColumns). Every column ends in _3D. In the sheet's order,
 * which is the file's column order; position k of every list is one readout,
 * row r<k>.
 *
 * ⚠ Os3Value computes each readout by OrId: one added here is added there.
 *
 * THE BODY'S SHAPE AND CAVITY, as Nuclei 3D measures
 * a nucleus's: the surface area, the three axes and the cavity volume in
 * Size, the sphericity and the solidity in Shape, the structure's voxels in
 * the region taken as one (Os3Shape, Os3BuildCavity). Unticked at first: a
 * structure of many pieces has no one shape. Only where the program offers
 * them (Os3BodyOffered 1, Other structure 3D): Other structure 3D T, which
 * carries this copy, keeps the catalogue it had (Os3BodyKept).
 */
function BuildOs3Readouts() {
    brUm = fromCharCode(181) + "m";
    brSq = brUm + fromCharCode(178);
    brCube = brUm + fromCharCode(179);
    OrRegions = newArray("SO", "O", "O", "O", "O", "O", "O", "O", "O", "O", "O", "Q", "SO", "SO", "O", "O");
    OrSuffix = newArray("Volume_um3_3D", "Surface_Area_um2_3D", "Major_Axis_um_3D", "Middle_Axis_um_3D", "Minor_Axis_um_3D",
        "Cavity_Volume_um3_3D", "Volume_Fraction_3D", "Object_Count_3D", "Object_Density_per_um3_3D",
        "Sphericity_3D", "Solidity_3D", "QC_Touches_Stack_End_3D",
        "Mean_Intensity_3D", "Integrated_Density_3D", "Integrated_Density_Fraction_3D", "to_Selection_Mean_Intensity_Ratio_3D");
    OrLabel = newArray("Volume (" + brCube + ")", "Surface area (" + brSq + ")", "Major axis (" + brUm + ")",
        "Middle axis (" + brUm + ")", "Minor axis (" + brUm + ")", "Cavity volume (" + brCube + ")",
        "Volume fraction", "Object count", "Object density (per " + brCube + ")",
        "Sphericity", "Solidity", "An object reaches the first or last plane (1 = yes)",
        "Mean intensity", "Integrated density", "Integrated density fraction", "Mean intensity over the selection's");
    OrHead = newArray("Size", "", "", "", "", "", "", "", "", "Shape", "", "Quality control", "Intensity, on each channel measured", "", "", "");
    //The flag for objects the stack may have cut off opens ticked (the block's StackEndRow)
    OrOn = newArray("1,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0",
        "0,0,0", "0,0,0", "1,0,0", "1,0,0", "1,0,0", "1,0,0", "1,0,0");
    OrChan = newArray(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1);
    OrRegions = Os3BodyKept(OrRegions);
    OrSuffix = Os3BodyKept(OrSuffix);
    OrLabel = Os3BodyKept(OrLabel);
    OrHead = Os3BodyKept(OrHead);
    OrOn = Os3BodyKept(OrOn);
    OrChan = Os3BodyKept(OrChan);
    brIds = Os3AllIds();
    OrId = Os3BodyKept(brIds);
    OrText = newArray(OrId.length);
    ReadTicks = Array.concat(newArray(0), OrOn);
    MeasureThis = newArray(ChannelsDetected);
}

//The catalogue's readouts in full, in its order, the body's shape and cavity among them (BuildOs3Readouts)
function Os3AllIds() {
    aiOut = newArray("volume", "surface", "major", "middle", "minor", "cavity", "volumefraction", "count", "density",
        "sphericity", "solidity", "touch", "mean", "intden", "intdenfraction", "enrich");
    return aiOut;
}

/* A list in the full catalogue's order (Os3AllIds), less the body's shape and
 * cavity readouts where the program does not offer them (Os3BodyOffered 0).
 * Filled by index, not by Array.concat, so an empty heading stays one entry.
 */
function Os3BodyKept(bkIn) {
    if (Os3BodyOffered == 1) return bkIn;
    bkIds = Os3AllIds();
    bkN = 0;
    for (bk = 0; bk < bkIds.length; bk++) {
        bkBody = Os3IsBody(bkIds[bk]);
        if (bkBody == 0) bkN++;
    }
    bkOut = newArray(bkN);
    bkAt = 0;
    for (bk = 0; bk < bkIds.length; bk++) {
        bkBody = Os3IsBody(bkIds[bk]);
        if (bkBody == 1) continue;
        bkOut[bkAt] = bkIn[bk];
        bkAt++;
    }
    return bkOut;
}

//1 for a readout of the body's shape or its cavity (Os3ShapeAt, "cavity")
function Os3IsBody(ibId) {
    ibAt = Os3ShapeAt(ibId);
    if (ibAt >= 0) return 1;
    if (ibId == "cavity") return 1;
    return 0;
}

//The descriptors, which name the structure's columns: set with the name (Os3TakeName)
function Os3ReadoutTexts() {
    rtN = OsName;
    OrText = newArray(
        "Selection_Volume_um3_3D, " + rtN + "_Volume_um3_3D: How big the selection is through every plane, and how much of it the structure fills. The number of voxels inside the outline, and in every piece found, times a voxel's volume",
        rtN + "_Surface_Area_um2_3D: How large the structure's surface is, with its pieces taken together. Estimated by counting where its boundary is crossed along 13 directions",
        rtN + "_Major_Axis_um_3D: How long the structure is. The longest axis of the ellipsoid that best fits its voxels, every piece together",
        rtN + "_Middle_Axis_um_3D: How wide the structure is. The middle axis of that ellipsoid",
        rtN + "_Minor_Axis_um_3D: How thin the structure is. The shortest axis of that ellipsoid",
        rtN + "_Cavity_Volume_um3_3D: How much enclosed space the structure holds, such as an organoid's lumen. The voxels inside it that cannot be reached from outside, times a voxel's volume. Part of its volume when Fill interior holes is on",
        rtN + "_Volume_Fraction_3D: How much of the selection the structure takes up. Its voxels divided by the selection's through every plane, from 0 to 1",
        rtN + "_Object_Count_3D: How many separate pieces of the structure were found in 3D. Pieces touching at a face, an edge or a corner are one",
        rtN + "_Object_Density_per_um3_3D: How many pieces there are for the selection's size. The count divided by the selection's volume through every plane of the stack",
        rtN + "_Sphericity_3D: How close the structure is to a ball, from 0 to 1. The surface of a ball with the same volume divided by the structure's own surface, 1 for a ball",
        rtN + "_Solidity_3D: How dented or lobed the structure is, from 0 to 1. Its volume divided by its volume with every dent filled in, with its pieces and the space between them taken together",
        "QC_Touches_Stack_End_3D: Whether the stack may cut the structure off. 1 when a piece of it reaches the first or last plane",
        "Selection_ and " + rtN + "_Mean_Intensity_3D: How bright each is on average, through every plane. The mean voxel value",
        "Selection_ and " + rtN + "_Integrated_Density_3D: How much signal each holds. Its number of voxels times its mean",
        rtN + "_Integrated_Density_Fraction_3D: How much of the selection's signal the structure holds, from 0 to 1. Its integrated density divided by the selection's",
        rtN + "_to_Selection_Mean_Intensity_Ratio_3D: Whether the signal gathers in the structure, whatever its size. Its mean divided by the selection's, above 1 when it does");
    OrText = Os3BodyKept(OrText);
}

//Readout k's columns for the whole selection, one per region, in the file's order
function OsReadoutCols(rcK) {
    rcOut = newArray(0);
    rcRegions = OrRegions[rcK];
    for (rc = 0; rc < lengthOf(rcRegions); rc++) {
        rcR = substring(rcRegions, rc, rc + 1);
        rcCol = "Selection_" + OrSuffix[rcK];
        if (rcR == "O") rcCol = OsName + "_" + OrSuffix[rcK];
        rcOut = Array.concat(rcOut, rcCol);
    }
    return rcOut;
}

/* THE COLUMNS, once, before the first selection, from the boxes ticked
 * (ReadTicks): readout by readout in the catalogue's order, each across its
 * regions, each region's Total, In mask and Outside mask side by side
 * (ReadoutColumn). ColRead is the readout, ColRegion its region's letter,
 * ColPart the part. With Save masks only there are none. Also the channels
 * measured, MeasureChans, from MeasureThis: none when no intensity readout is
 * ticked, so a run of the size readouts alone writes one row per selection.
 * OsCountOn is 1 when the object count has a box ticked, and the objects are
 * labelled only then.
 */
function BuildOsColumns() {
    ColName = newArray(0);
    ColRead = newArray(0);
    ColRegion = newArray(0);
    ColPart = newArray(0);
    IntensityOn = 0;
    OsCountOn = 0;
    if (MasksOnly != 1) {
        for (bc = 0; bc < OrId.length; bc++) {
            bcCols = OsReadoutCols(bc);
            bcRegions = OrRegions[bc];
            for (bcR = 0; bcR < bcCols.length; bcR++) {
                for (bcP = 0; bcP < 3; bcP++) {
                    bcOn = ReadoutPart(ReadTicks[bc], bcP);
                    if (bcOn != 1) continue;
                    if (OrChan[bc] == 1) IntensityOn = 1;
                    if (OrId[bc] == "count") OsCountOn = 1;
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
 * does not read on every channel, so there is nothing to ask. Os3BackgroundRead
 * reads it.
 */
function Os3BackgroundRow(brOn, brNeeds) {
    if (Os3HasBackground != 1) return "";
    brValue = "false";
    if (brOn == 1) brValue = "true";
    brText = "Subtracts the field background of the selection's z stack, which is the most common voxel value outside all the outlines in its field, over every plane";
    brOut = "{ key: 'background', kind: 'check', across: true, indent: true, needs: '" + brNeeds + "', "
        + "needsText: 'Changes the intensity readouts, so it needs one of them ticked', "
        + "head: 'Subtract background', value: " + brValue + ", text: " + EndOfRunQuote(brText) + " }";
    return brOut;
}

//Os3Subtract from a sheet's answer: 0 with no row
function Os3BackgroundRead(bdLines) {
    Os3Subtract = 0;
    if (Os3HasBackground != 1) return;
    bdValue = GetStoredParameter(bdLines, "background");
    if (bdValue == "1") Os3Subtract = 1;
}

/* Exceptions only, as Intensity 3D's: a first selection whose background did
 * not read, so nothing was taken off; taken off, the selections cut before
 * their z stack's field background, read on the column instead
 * (Background3DOldNote); and, taken off a set that is not whole cells, what
 * it was.
 */
function Os3BackgroundNotes() {
    bnNote = "";
    if (Os3HasBackground != 1) {
        bnNote = "The first selection's background could not be read on every channel, so nothing was subtracted.";
        AddCompletionNote(bnNote);
        return;
    }
    if (Os3Subtract != 1) return;
    bnOld = Background3DOldNote();
    if (bnOld != "") AddCompletionNote(bnOld);
    bnNotCell = 0;
    if (RunObject == "Nucleus") bnNotCell = 1;
    if (RunObject == "Other") bnNotCell = 1;
    if (bnNotCell == 1) {
        bnNote = "These selections are not whole cells, and the background subtracted is the\n"
            + "most common value outside them. On a channel with signal outside the\n"
            + "selections, that signal is counted as background too.";
        AddCompletionNote(bnNote);
    }
}

//1 when readout rtId (its key) has a box ticked
function OsReadoutTicked(rtId) {
    for (rt = 0; rt < OrId.length; rt++) {
        rtOne = OrId[rt];
        if (rtOne != rtId) continue;
        rtOn = ReadoutPart(ReadTicks[rt], 0) + ReadoutPart(ReadTicks[rt], 1) + ReadoutPart(ReadTicks[rt], 2);
        if (rtOn > 0) return 1;
    }
    return 0;
}

/* EVERY REGION OF EVERY PART (D7: the structure found over the whole column
 * as ever, then each readout measured in each part). Part 0 is the column;
 * with a mask, part 1 is the column inside it and part 2 the column outside
 * it, plane by plane, as Intensity 3D builds them: exact set algebra on 0/255
 * stacks, the column ANDed with the mask for In, the mask subtracted for
 * Outside. In each part P the regions are P itself, standing for the
 * selection, and the structure AND P, an object the part's edge cuts cut.
 *
 * Each part's two regions are measured at once (Os3RecordPart). CellObj[part]
 * is the structure's objects with a voxel in P: an object the edge cuts counts
 * in each part it reaches, so In and Outside together can count more than the
 * whole (Os3ObjectsIn). CellTouch[part] is 1 when one of those objects reaches
 * the stack's first or last plane (Os3Touch), 0 when none does.
 */
function Os3MeasureParts(mpParts) {
    mpNc = MeasureChans.length;
    CellRgN = newArray(6);
    CellRgMean = newArray(6 * mpNc);
    CellObj = newArray(3);
    CellTouch = newArray(3);
    CellShape = newArray(18);
    CellCav = newArray(3);
    for (mp = 0; mp < 6; mp++) CellRgN[mp] = 0;
    for (mp = 0; mp < CellRgMean.length; mp++) CellRgMean[mp] = NaN;
    for (mp = 0; mp < 3; mp++) CellObj[mp] = NaN;
    for (mp = 0; mp < 3; mp++) CellTouch[mp] = NaN;
    for (mp = 0; mp < 18; mp++) CellShape[mp] = NaN;
    for (mp = 0; mp < mpParts; mp++) {
        close("Os3 Part Region");
        if (mp == 0) {
            selectImage(OS3_REGION);
            run("Select None");
            run("Duplicate...", "title=[Os3 Part Region] duplicate");
        }
        if (mp == 1) {
            imageCalculator("AND create stack", OS3_REGION, "Selection Mask");
            rename("Os3 Part Region");
        }
        if (mp == 2) {
            imageCalculator("Subtract create stack", OS3_REGION, "Selection Mask");
            rename("Os3 Part Region");
        }
        Os3RecordPart("Os3 Part Region", mp);
        //The structure's shape and its cavities in the part, when a readout asks
        if (Os3ShapeOn == 1) {
            if (CellRgN[mp * 2 + 1] > 0) Os3Shape("Os3 Part Region", mp);
        }
        if (Os3CavityOn == 1) CellCav[mp] = Os3Count255In(OS3_CAVITY, "Os3 Part Region");
        if (CellRgN[mp * 2] > 0) {
            if (mp == 0) {
                CellObj[mp] = Os3Objects;
                CellTouch[mp] = 0;
                if (Os3TouchN > 0) CellTouch[mp] = 1;
            } else {
                CellObj[mp] = Os3ObjectsIn("Os3 Part Region");
                CellTouch[mp] = Os3InTouch;
            }
        }
    }
    close("Os3 Part Region");
}

/* THE STRUCTURE'S 3D SHAPE in part shPart, the structure AND the 0/255 stack
 * shTitle, its pieces measured as one region, by the compiled morphometry
 * (Morphometry3DCall's shape) in this selection's own
 * voxel, as Nuclei 3D measures a nucleus (Nuc3Shape): CellShape[part * 6 + k]
 * the surface area, the three axes longest first, the sphericity and the
 * solidity (k 0 to 5). The voxels the helper counts must be the voxels
 * Os3RecordPart counted, or RegionMismatch is counted.
 */
function Os3Shape(shTitle, shPart) {
    close("Os3 Shape");
    imageCalculator("AND create stack", shTitle, OS3_MASK_TITLE);
    rename("Os3 Shape");
    setVoxelSize(CellPxUm, CellPhUm, CellPdUm, "micron");
    shId = getImageID();
    shOut = Morphometry3DCall("shape|" + d2s(shId, 0));
    close("Os3 Shape");
    shRows = split(shOut, "\n");
    shHead = split(shRows[0], "|");
    shN = parseInt(shHead[1]);
    if (shN < 1) return;
    shF = split(shRows[1], ",");
    shVox = parseInt(shF[1]);
    if (shVox != CellRgN[shPart * 2 + 1]) RegionMismatch++;
    CellShape[shPart * 6] = parseFloat(shF[3]);
    CellShape[shPart * 6 + 1] = parseFloat(shF[5]);
    CellShape[shPart * 6 + 2] = parseFloat(shF[6]);
    CellShape[shPart * 6 + 3] = parseFloat(shF[7]);
    CellShape[shPart * 6 + 4] = parseFloat(shF[4]);
    CellShape[shPart * 6 + 5] = parseFloat(shF[9]);
}

//A shape readout's place in CellShape by its key, -1 for any other readout
function Os3ShapeAt(saKey) {
    saKeys = newArray("surface", "major", "middle", "minor", "sphericity", "solidity");
    for (sa = 0; sa < saKeys.length; sa++) {
        saOne = saKeys[sa];
        if (lengthOf(saOne) != lengthOf(saKey)) continue;
        if (startsWith(saKey, saOne)) return sa;
    }
    return -1;
}

/* The 255 voxels of the 0/255 stack ciStack inside the part, the 255 voxels
 * of the 0/255 stack ciPart: the two ANDed and counted plane by plane off the
 * 8-bit histogram (rulebook: at 8-bit, 256 bins). 0 when ciStack is not open.
 */
function Os3Count255In(ciStack, ciPart) {
    if (!isOpen(ciStack)) return 0;
    close("Os3 Count");
    imageCalculator("AND create stack", ciStack, ciPart);
    rename("Os3 Count");
    run("Select None");
    ciN = 0;
    for (ci = 1; ci <= nSlices; ci++) {
        setSlice(ci);
        getHistogram(ciV, ciC, 256);
        ciN = ciN + ciC[255];
    }
    close("Os3 Count");
    return ciN;
}

/* One command to the compiled 3D morphometry (Shared scripts/Morphometry
 * 3D.groovy: shape and weights, as its header gives them), from FluoroMAP's
 * compiled helpers (CompiledLoad). An answer that does not start OK| stops the
 * macro: a nucleus left unmeasured would leave its shape columns blank with no
 * word.
 */
function Morphometry3DCall(mcArgs) {
    CompiledLoad("Morphometry 3D.groovy", "FluoroMapMorphometry3D", "morphometry3d", "3D shape measurements");
    //Assigned: a bare call() prints what it returns to the Log
    mcOld = call("java.lang.System.setProperty", "fluoromap.morphometry3d.args", mcArgs);
    mcOut = call("ij.IJ.getProperty", "fluoromap.morphometry3d.obj");
    if (!startsWith(mcOut, "OK|")) exit("The 3D shape measurements failed:\n" + mcArgs + "\n" + mcOut);
    return mcOut;
}

/* Part rpPart's two regions, the 255 voxels of the 0/255 stack rpTitle and
 * the structure inside them, recorded in slots rpPart * 2 (the part) and
 * rpPart * 2 + 1 (the structure): each one's voxels (CellRgN) and its raw mean
 * on each channel measured (CellRgMean), from one call to the compiled object
 * statistics a channel (ObjectStatsCall's labels3d) on a stack labelled 1 on
 * the structure in the part and 2 on the rest of the part: each label's voxels
 * and the sum of their raw values on Original Image's channel, every plane
 * added. A part's voxels are the two labels', its sum the two sums. The voxels
 * counted again on every channel must agree, or RegionMismatch is counted.
 */
function Os3RecordPart(rpTitle, rpPart) {
    close("Os3 Part Structure");
    imageCalculator("AND create stack", rpTitle, OS3_MASK_TITLE);
    rename("Os3 Part Structure");
    run("16-bit");
    run("Divide...", "value=255 stack");
    close("Os3 Part Labels");
    selectImage(rpTitle);
    run("Select None");
    run("Duplicate...", "title=[Os3 Part Labels] duplicate");
    run("16-bit");
    run("Divide...", "value=255 stack");
    run("Multiply...", "value=2 stack");
    imageCalculator("Subtract stack", "Os3 Part Labels", "Os3 Part Structure");
    close("Os3 Part Structure");
    selectImage("Os3 Part Labels");
    rpLabId = getImageID();
    selectImage("Original Image");
    rpRawId = getImageID();
    rpNc = MeasureChans.length;
    rpCalls = rpNc;
    if (rpCalls < 1) rpCalls = 1;
    rpN1 = 0;
    rpN2 = 0;
    for (rp = 0; rp < rpCalls; rp++) {
        rpCh = OsChannel;
        if (rpNc > 0) rpCh = MeasureChans[rp];
        rpSlot = ActualChannel(rpCh);
        rpOut = ObjectStatsCall("labels3d|" + d2s(rpLabId, 0) + "|" + d2s(rpRawId, 0) + "|" + d2s(rpSlot, 0));
        rpRows = split(rpOut, "\n");
        rpA = 0;
        rpB = 0;
        rpSa = 0;
        rpSb = 0;
        for (rr = 1; rr < rpRows.length; rr++) {
            rpF = split(rpRows[rr], ",");
            rpLab = parseInt(rpF[0]);
            if (rpLab == 1) {
                rpA = parseInt(rpF[1]);
                rpSa = parseFloat(rpF[5]);
            }
            if (rpLab == 2) {
                rpB = parseInt(rpF[1]);
                rpSb = parseFloat(rpF[5]);
            }
        }
        if (rp == 0) {
            rpN1 = rpA;
            rpN2 = rpB;
        } else {
            if (rpA != rpN1) RegionMismatch++;
            if (rpB != rpN2) RegionMismatch++;
        }
        if (rpNc < 1) continue;
        if (rpA + rpB > 0) CellRgMean[(rpPart * 2) * rpNc + rp] = (rpSa + rpSb) / (rpA + rpB);
        if (rpA > 0) CellRgMean[(rpPart * 2 + 1) * rpNc + rp] = rpSa / rpA;
    }
    CellRgN[rpPart * 2] = rpN1 + rpN2;
    CellRgN[rpPart * 2 + 1] = rpN1;
    close("Os3 Part Labels");
}

/* How many of the structure's objects (OS3_LABELS) have a voxel in the part,
 * the 255 voxels of the 0/255 stack oiRegion: the labels multiplied by the
 * part made 0/1, so every voxel outside it is 0 and a cut object keeps its
 * number, and the labels left counted by the compiled object statistics,
 * whose answer's first line holds how many labels have a voxel, a row each
 * after it. Os3InTouch 1 when one of them reaches the stack's first or last
 * plane (Os3Touch), 0 when none does.
 */
function Os3ObjectsIn(oiRegion) {
    close("Os3 Part Ones");
    close("Os3 Part Count");
    selectImage(oiRegion);
    run("Select None");
    run("Duplicate...", "title=[Os3 Part Ones] duplicate");
    run("16-bit");
    run("Divide...", "value=255 stack");
    imageCalculator("Multiply create stack", OS3_LABELS, "Os3 Part Ones");
    rename("Os3 Part Count");
    close("Os3 Part Ones");
    selectImage("Os3 Part Count");
    oiLab = getImageID();
    selectImage("Original Image");
    oiRaw = getImageID();
    oiSlot = ActualChannel(OsChannel);
    oiOut = ObjectStatsCall("labels3d|" + d2s(oiLab, 0) + "|" + d2s(oiRaw, 0) + "|" + d2s(oiSlot, 0));
    close("Os3 Part Count");
    oiRows = split(oiOut, "\n");
    oiHead = split(oiRows[0], "|");
    oiK = parseInt(oiHead[1]);
    Os3InTouch = 0;
    for (oi = 1; oi < oiRows.length; oi++) {
        oiF = split(oiRows[oi], ",");
        oiLab = parseInt(oiF[0]);
        if (oiLab < 1) continue;
        if (oiLab > Os3Objects) continue;
        if (Os3Touch[oiLab] == 1) Os3InTouch = 1;
    }
    return oiK;
}

/* THE OBJECTS ON THE STACK'S FIRST OR LAST PLANE (the
 * block's StackEndRow): Os3Touch[n] 1 for object n of OS3_LABELS with a voxel
 * on the column's first or last plane, which the stack may have cut off, and
 * Os3TouchN how many. Read off those two planes' value-indexed histograms
 * (rulebook: getHistogram is value-indexed at 65536 bins); one plane is both.
 */
function Os3StackEnds() {
    Os3Touch = newArray(Os3Objects + 1);
    Os3TouchN = 0;
    if (Os3Objects < 1) return;
    selectImage(OS3_LABELS);
    run("Select None");
    seZ = nSlices;
    sePlanes = newArray(1, seZ);
    for (sep = 0; sep < 2; sep++) {
        setSlice(sePlanes[sep]);
        getHistogram(seV, seC, 65536);
        for (seK = 1; seK <= Os3Objects; seK++) {
            if (seC[seK] > 0) Os3Touch[seK] = 1;
        }
    }
    for (seK = 1; seK <= Os3Objects; seK++) Os3TouchN = Os3TouchN + Os3Touch[seK];
    setSlice(1);
}

/* One readout's value: readout nvK of the catalogue for region nvR ("S" the
 * selection, "O" the structure), part nvP, channel nvC (its index in
 * MeasureChans), the background nvBg taken off. Other structure's OsValue over
 * voxels, the volume a region's voxels times this selection's voxel, and the
 * density the object count over the part's volume. A part with no voxels has
 * volume 0 and NaN for every other readout. A PART WITH VOXELS WHERE NOTHING
 * WAS FOUND holds a structure of no voxels, so what sums or shares its voxels is
 * 0: its volume, its volume fraction, its object count and density, its
 * integrated density and, when the part's own is above 0, its integrated
 * density fraction. What averages its voxels has no value: its mean intensity
 * and its mean over the part's are NaN. A comparison whose denominator is not
 * above 0 is NaN. QC_Touches_Stack_End_3D ("touch") is CellTouch: measured
 * whichever way the readouts sheet's stack-end row answered, since these
 * readouts are the column's and its structure's totals and intensities, never
 * one object's size.
 */
function Os3Value(nvK, nvR, nvP, nvC, nvBg) {
    nvKey = OrId[nvK];
    nvS = nvP * 2;
    nvNS = CellRgN[nvS];
    if (nvKey == "touch") {
        if (nvNS < 1) return NaN;
        return CellTouch[nvP];
    }
    if (nvKey == "count") {
        if (nvNS < 1) return NaN;
        return CellObj[nvP];
    }
    if (nvKey == "density") {
        if (nvNS < 1) return NaN;
        nvDen = CellObj[nvP] / (nvNS * CellVoxUm3);
        return nvDen;
    }
    /* THE SHAPE (Os3Shape) and THE CAVITY VOLUME (Os3BuildCavity): left blank
     * in a part an object on the stack's first or last plane reaches when the
     * readouts sheet's stack-end row says so, as Nuclei 3D leaves a nucleus's.
     * A shape is NaN where the structure has no voxel. The cavity volume is a
     * sum, so 0 where there is none, as the volume is
     */
    nvShapeAt = Os3ShapeAt(nvKey);
    nvCav = 0;
    if (nvKey == "cavity") nvCav = 1;
    if (nvShapeAt >= 0 || nvCav == 1) {
        if (Os3EdgeBlank == 1) {
            if (CellTouch[nvP] == 1) return NaN;
        }
        if (nvCav == 1) return CellCav[nvP] * CellVoxUm3;
        return CellShape[nvP * 6 + nvShapeAt];
    }
    nvSlot = nvS;
    if (nvR == "O") nvSlot = nvS + 1;
    nvN = CellRgN[nvSlot];
    if (nvKey == "volume") return nvN * CellVoxUm3;
    if (nvNS < 1) return NaN;
    if (nvKey == "volumefraction") return nvN / nvNS;
    nvNc = MeasureChans.length;
    if (nvNc < 1) return NaN;
    nvSelMean = CellRgMean[nvS * nvNc + nvC] - nvBg;
    nvMean = NaN;
    if (nvN > 0) nvMean = CellRgMean[nvSlot * nvNc + nvC] - nvBg;
    //The region's signal, a sum over its voxels: 0 over none
    nvSum = 0;
    if (nvN > 0) nvSum = nvN * nvMean;
    if (nvKey == "mean") return nvMean;
    if (nvKey == "intden") return nvSum;
    if (nvKey == "intdenfraction") {
        nvSelSum = nvNS * nvSelMean;
        if (nvSelSum > 0) return nvSum / nvSelSum;
        return NaN;
    }
    if (nvKey == "enrich") {
        if (nvSelMean > 0) return nvMean / nvSelMean;
        return NaN;
    }
    return NaN;
}

//A value for the per-object file: four decimals, NaN as the results file writes it
function OsNumber(onV) {
    if (isNaN(onV)) return "NaN";
    onOut = d2s(onV, 4);
    return onOut;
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

/* A stack's planes side by side in one image, imOut, left current: Make
 * Montage at scale 1 with no border and no labels, which copies every voxel
 * as it is at the stack's own depth. Every option is named: a
 * field left out takes the dialog's remembered value. Uncalibrated, so a
 * selection's Area is its voxels counted. A single plane is copied.
 */
function I3Montage(imSrc, imOut) {
	selectImage(imSrc);
	run("Select None");
	imZ = nSlices;
	if (imZ > 1) {
		imZText = d2s(imZ, 0);
		run("Make Montage...", "columns=" + imZText + " rows=1 scale=1 first=1 last=" + imZText + " increment=1 border=0 font=12");
	} else {
		run("Duplicate...", "title=[I3 Montage]");
	}
	rename(imOut);
	setVoxelSize(1, 1, 1, "pixel");
	run("Select None");
}

//1 when snName is among snNames, matched exactly (== ignores case)
function OsNameAmong(naName, naNames) {
    for (na = 0; na < naNames.length; na++) {
        naOne = naNames[na];
        if (lengthOf(naOne) != lengthOf(naName)) continue;
        if (startsWith(naOne, naName)) return 1;
    }
    return 0;
}

/* A number as a repeat settings value, unrounded: a whole number as one, any
 * other to nine places, which gives back the same number a sheet read. Each
 * routine has its own copy.
 */
function OsRepeatRawNumber(rrnX) {
    rrnOut = d2s(rrnX, 9);
    if (rrnX == round(rrnX)) rrnOut = d2s(rrnX, 0);
    return rrnOut;
}

/* The channels flagged 1 in a per-channel array (index = original channel - 1)
 * as their numbers joined by ";", the form every routine's repeat settings
 * write a channel list in. Each routine has its own copy.
 */
function OsRepeatRawChannels(rrcFlags) {
    rrcOut = "";
    for (rrc = 0; rrc < rrcFlags.length; rrc++) {
        if (rrcFlags[rrc] != 1) continue;
        if (rrcOut != "") rrcOut = rrcOut + ";";
        rrcOut = rrcOut + d2s(rrc + 1, 0);
    }
    return rrcOut;
}

/* The name as typed, made safe: trimmed, and each run of spaces made one
 * underscore. Anything else that is not a letter, a digit or an underscore is
 * left for OsNameWhy to refuse, never dropped: "ER/Golgi" read as "ERGolgi"
 * would name a folder the operator did not choose.
 */
function OsNameFrom(nfText) {
    nfOut = "" + nfText;
    nfOut = String.trim(nfOut);
    nfOut = replace(nfOut, "[ \t]+", "_");
    return nfOut;
}

//1 when coA and coB are the same letters in other capitals, 0 when the same spelling or another name
function OsCaseOnly(coA, coB) {
    if (lengthOf(coA) != lengthOf(coB)) return 0;
    if (startsWith(coA, coB)) return 0;
    coLa = toLowerCase(coA);
    coLb = toLowerCase(coB);
    if (startsWith(coLa, coLb)) return 1;
    return 0;
}

//nsName in lower case, a type of data's _3d_t, _3d or _t taken off its end
function OsNameStem(nsName) {
    nsOut = toLowerCase(nsName);
    nsEnds = newArray("_3d_t", "_3d", "_t");
    for (ns = 0; ns < nsEnds.length; ns++) {
        nsEnd = nsEnds[ns];
        if (endsWith(nsOut, nsEnd)) {
            nsOut = substring(nsOut, 0, lengthOf(nsOut) - lengthOf(nsEnd));
            return nsOut;
        }
    }
    return nsOut;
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

/* Fill the cavities of a 0/255 stack in place: background components (6-
 * connected, the complement of 26-connected objects) that touch no face of the
 * stack. Returns the voxels added.
 *
 * One call to the 3D objects helper's cavities: the background flooded from
 * the stack's faces, and what the flood does not reach set to 255, which is
 * the plain text's labelling of the inverted mask with every label on a face
 * dropped (equal voxel for voxel on 47 cells, 0.5-1 s
 * before). The plain-text form: Invert; LabelRegions3D(inverted, "Lab", 0, 1);
 * the labels on any face set to 0; setThreshold(1, 65535); Convert to Mask;
 * imageCalculator("OR stack", mask, that). With fewer than 2 labels nothing
 * is filled, as before.
 */
function Mt3FillCavities3D(fcTitle) {
    selectImage(fcTitle);
    fcId = getImageID();
    fcOut = Objects3DCall("cavities|" + d2s(fcId, 0));
    fcParts = split(fcOut, "|");
    fcAdded = parseInt(fcParts[1]);
    selectImage(fcId);
    return fcAdded;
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
//       Copied from Timecourse and Intensity 3D T, byte for byte
// =====================================================================
/* Timecourse's boundary record and merged series, its clock, its channel
 * positions, its mask over frames and its sheet rows, and Intensity 3D T's
 * frame interval off the first series' header (I4Prime), each a copy of
 * Intensity 3D T Measurement.ijm's, comment head included, held identical by
 * verify.sh's shared_names. "This routine" in their comments is Timecourse's
 * or Intensity 3D T's.
 */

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
//off the 2D stamp a 4D selection also carries, which this routine does not take (Os3Subtract)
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
 * need kept and what ImageJ can use, in bytes. MEMORY_4D_SHARE is the share of
 * ImageJ's free memory a selection may need.
 *
 * Frame4DCopies and Frame4DMasks are this program's per-frame work for
 * Need4DBytes. One copy of a frame's every channel: the frame FrameAs3D cuts
 * out. Sixteen 8-bit stacks of a frame's planes, the bytes a voxel of one
 * channel the detection and the measuring hold at most at once: the column
 * (1), the channel's working copy (2 at 16-bit, 4 at 32-bit) and, at the Local
 * mode's peak, the column laid out flat (1) beside its local mean and its
 * difference at 32-bit (4 and 4), or the difference and its flat copy (4 and
 * 4); the hot-pixel guard's median and 32-bit copies (4 and 4, 2 more while
 * one is converted); the labels and the regions measured (about 10 in all);
 * and the margin for the labelling helper's and Gaussian Blur 3D's own buffers.
 * The series' 4D <Name>_Mask, two bytes a voxel of one channel (16-bit
 * labels) saved in place (SaveSelectionMaskHere), and the run's mask beside
 * it, one, are within Need4DBytes' three bytes a voxel for a mask.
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
var Frame4DMasks = 16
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
 * frame, MetaFrameIntervalS what the first series acquired as one file records
 * (I4Prime), IntervalSource where the run's came from, IntervalUnknownUnit a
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
//1 when the first selection's background reads on every channel and frame, so the box is offered (Os4SurveyBackground)
var Os3HasBackground = 0
//The operator's answer: 1 takes each frame's background off the means (Os3BackgroundRead)
var Os3Subtract = 0

// ---- this macro ----
/* THE NAME. OsName is the structure's name as the setup sheet took it, or as
 * a repeat read it (Os4TakeName), OsMaskName its mask's, <Name>_Mask. The rules
 * are Other structure's: OS_NAME_MAX characters at most, and never a name in
 * OS_RESERVED, case ignored, with a type of data's _3D, _T or _3D_T taken off
 * first. 30 keeps the folder's name, the name, " 3D T" and a mask's, well
 * inside the main menu's 100 (App server.js, MEASURE_NAME_MAX).
 */
var OsName = ""
var OsMaskName = ""
var OS_NAME_MAX = 30
var OS_RESERVED = newArray("Intensity", "Colocalization", "Dispersion", "Outline_Shape", "Nuclei", "Many_Nuclei", "Mitochondria", "Puncta", "Compartments", "CellProfiler_Export", "FRAP", "Object_Tracking", "Nuclear", "Mitochondrial", "Selection")
var OS4_NAME_TEXT = "A word or two for what is found, such as ER or Golgi. The folder (with 3D T added), the mask and the columns are named after it. Use up to 30 letters, digits and underscores. Spaces become underscores"
/* The Measurement record's entry, "Other structure 3D T - <Name>".
 * WriteOs4Settings writes its lead as a literal, which the main menu's checker
 * reads: keep the two the same.
 */
var OS4_RECORD_LEAD = "Other structure 3D T - "
//The channel the structure is found on, by its original number
var OsChannel = 1
//The detection's settings (Os3Defaults, OsDefaults in Other structure, where each is described)
var OsMode = ""
var OsSizeUm3 = 0
var OsMethod = ""
var OsStrict = 1
var OsMedian = 0
var OsFill = 0
var OsRollUm = 0
var OsBlur = 0
var OsWinUm = 0
var OsEdgeK = 0
var OsFloorK = 0
//The z stack's field noise width the Local floor stood on (Os3FloorMask), which Local intensity counts in. NaN with none
var Os3FieldW = NaN
//The column's own noise width (Os3ColumnNoise), and 1 where Local intensity counted in it (Os3ThresholdLocal)
var Os3ColNoise = NaN
var Os3WideNoise = 0
//1 keeps only the largest object (Os3KeepLargest), for a structure that is one body
var OsLargest = 0
var MODE_GLOBAL = "Global (auto threshold)"
var MODE_LOCAL  = "Local (adaptive)"
//In the sheet's order; a method added here is added to its items too
var CP_METHODS = newArray("Otsu", "Triangle", "Default", "Yen")
//Bins of the percentile estimate at 16- and 32-bit, over the selection's own
//range (PercentileOfCurrent), as Puncta count and Mito morphology take theirs
var PCT_BINS = 20000
/* THE AXIAL BLUR RATIO, A: the Local mode's local mean takes a z sigma A times
 * its xy sigma, both in microns (Other structure 3D's, where it is described).
 * Fixed: not a setting and not measured.
 */
var AXIAL_RATIO = 3
/* THE HALF CUT in the Local mode (Os3ThresholdLocal, where it is described):
 * Mito morphology's share and reach, fixed, not settings
 */
var OS3_HALF_SHARE = 0.4
var OS3_HALF_UM = 0.35
//Local intensity counts in the column's own noise width when it is more than this times the field's (Os3ThresholdLocal), fixed
var OS3_WIDE_NOISE = 12
//The working images: the structure, its objects, the column and the preview's base, each a frame's
var OS3_MASK_TITLE = "Structure mask 3D"
var OS3_LABELS = "Structure labels 3D"
var OS3_REGION = "Structure column"
var OS3_BASE = "Structure base 3D"
//The structure's cavities, 0/255, built when the cavity volume is ticked (Os3BuildCavity)
var OS3_CAVITY = "Structure cavities 3D"
//Local's floor on the z stack's field background, 0/255 (Os3FloorMask)
var OS3_FLOOR = "Structure floor 3D"
//The series' <Name>_Mask, every plane and frame, and the run's mask held whole while a series is measured
var OS4_LABELS = "Structure labels 4D"
var OS4_SERIES_MASK = "Series Mask"
//The objects found on a series' mean over time, saved as one mask for every frame (Os4Fixed, D8)
var OS4_FIXED_LABELS = "Structure labels fixed"
//The per-frame values a row keeps: nine readouts, two regions, three parts (Os4SlotAt)
var OS4_SLOTS = 54
//The stack-end flag over time, the frames it is 1 on (Os4BuildColumns)
var OS4_EDGE_FRAMES = "QC_Touches_Stack_End_Frame_Count_3D"
//The preview loop's word
var OS_VISUALIZING = "Structure visualization"
//1 when the frame's mask holds nothing above the size cutoff (Os3Thresholding)
var MaskEmpty = false
//Why Os3Thresholding could not go on, for the notes
var OsFailReason = ""
//The frame's objects (OS3_LABELS' highest label), its hot pixels repaired, its voxels filled
var Os3Objects = 0
var OsHotN = 0
var OsFilledVox = 0
//This frame's own voxel in microns: the pixel width, the z step and the volume
var CellPxUm = 0
var CellPhUm = 0
var CellPdUm = 0
var CellVoxUm3 = 0
//The selections thresholded with the hot-pixel guard off on some frame (Os3NoteNoGuard)
var NoGuardN = 0
var NoGuardNames = ""
var NoGuardSeen = "|"
//The selections whose Local intensity counted in the column's own noise width on some frame (Os3NoteWide)
var WideN = 0
var WideNames = ""
var WideSeen = "|"
//The preview's marks (Os3BuildPreview): the outline, the structure and the size cutoff's circle, with its inset
var CELL_OUTLINE_COLOR = "yellow"
var CELL_STROKE_PX     = 1
var MASK_FILL          = "magenta"
var GUIDE_COLOR        = "cyan"
var GUIDE_INSET_PX     = 8
//The row the preview's side view is cut along, from 0; -1 until one is chosen for a selection (Os3ChooseRow)
var Os3RowAt = -1
//The series and frame on screen while the sheets are answered (Os4OpenFrame), and how many frames it has
var VisFrame = 0
var VisFrames = 0
//The late frame the preview shows beside VisFrame (OsDrawFrames), and what was found on the two, a line each
var VisFrameLate = 0
var PairFound = newArray("", "")
//Which series is open, hidden, as Structure Series (Os4OpenFrame)
var OsSeriesAt = -1

/* The readouts, one entry per readout in the sheet's order and the file's
 * (BuildOs3Readouts). ReadTicks is what the readouts sheet answered, one
 * "1,0,1" per readout (Total, In mask, Outside mask), set by Os4ReadoutsSheet
 * or Os4RepeatApply.
 */
var OrId
var OrRegions
var OrSuffix
var OrLabel
var OrHead
var OrText
var OrOn
var OrChan
var ReadTicks
/* The channels the intensity readouts are measured on, indexed by channel
 * number minus one (MeasureThis, the sheet's answer), and as numbers in order
 * (MeasureChans, BuildOsColumns: none when no intensity readout is ticked).
 * ActiveChannels is how many, IntensityOn 1 when an intensity readout is
 * ticked, OsCountOn 1 when the object count is
 */
var MeasureThis
var MeasureChans
var ActiveChannels = 0
var IntensityOn = 0
var OsCountOn = 0
//1 when the readouts sheet's Save masks only was pressed: masks, settings, no results
var MasksOnly = 0
/* The Output row's answer (the block's OutputChoice), "population", "objects"
 * or "traces"; the per-object file's path ("" for none, the block's
 * ExtraFileStart), the rows written to it, the series' rows waiting to be
 * (ObjectRowList, SeriesObjectRows, Os4ObjectRows); the traces file's path.
 * Objects3DRoot is the compiled labelling's harness root, "" in every run
 * (Objects3DLoad)
 */
var OsOutput = "population"
//The summaries ticked under Over time, eight 1s and 0s (the block's OverTimeTicks)
var OverTimeTick = ""
var ObjectPath = ""
var ObjectRows = 0
var ObjectRowList = newArray(0)
var SeriesObjectRows = 0
var TracePath = ""
var Objects3DRoot = ""
//The per-frame columns, built once (BuildOsColumns): the name, the readout, the region's letter, the part
var ColName
var ColRead
var ColRegion
var ColPart
/* The columns over time (Os4BuildColumns): each column's name, its slot in the
 * per-frame values (-1 a frame count), its summary (-2 the stack-end flag's
 * frames) and its part; the parts some readout is ticked for; the traces'
 * columns and their slots
 */
var TColName
var TColSlot
var TColSum
var TColPart
var PartWant
var TrStem
var TrSlot
/* One frame's regions (Os3MeasureParts): CellRgN[part * 2 + region] the
 * voxels (region 0 the part, 1 the structure in it), CellRgMean the raw mean
 * on each channel measured, CellObj[part] the structure's objects reaching it,
 * CellTouch[part] 1 when one reaches the stack's first or last plane
 */
var CellRgN
var CellRgMean
var CellObj
var CellTouch
/* The structure's shape in each part (Os3Shape): CellShape[part * 6 + k] its
 * surface area, its three axes longest first, its sphericity and its
 * solidity (k 0 to 5), NaN where it has no voxel; CellCav[part] its cavity
 * voxels there (Os3BuildCavity). Os3ShapeOn 1 when a shape readout is
 * ticked, Os3CavityOn 1 when the cavity volume is (Os3BodyColumns)
 */
var CellShape
var CellCav
var Os3ShapeOn = 0
var Os3CavityOn = 0
//1: the readouts sheet offers the body's shape and cavity (BuildOs3Readouts). 0 here: Other structure 3D T has the catalogue it had
var Os3BodyOffered = 0
/* The series open now (MeasureOne): every readout of every region of every
 * part of every row on every frame, TraceFrames a block (Os4SlotAt), NaN where
 * none; the In and Outside parts' voxels frame by frame (PartPixels, a block
 * of PartFrameCount frames a part, Timecourse's layout); each frame's time
 * (Os4Clock); the frames thresholded (SeriesFramesDone)
 */
var TraceVals
var TraceFrames = 0
var PartPixels
var PartFrameCount = 0
var Os4Clock
var SeriesFramesDone = 0
/* THE OBJECTS ON THE STACK'S FIRST OR LAST PLANE (Os3StackEnds, on each
 * frame): Os3Touch[n] 1 for object n of the frame's OS3_LABELS with a voxel on
 * plane 1 or the last plane; Os3TouchN how many on the frame; Os3InTouch 1
 * when one has a voxel in the part Os3ObjectsIn counted. The readouts sheet's
 * stack-end row (the block's StackEndRow): Os3EdgeBlank 0 measures them as
 * found, the default, 1 leaves their volume NaN in the per-object file.
 * Os3EdgeObj such objects over the run, counted on each frame, on
 * Os4EdgeFrames frames, in Os3EdgeSel selections, the first twelve named
 * (Os4NoteEdge)
 */
var Os3Touch = newArray(1);
var Os3TouchN = 0
var Os3InTouch = 0
var Os3EdgeBlank = 0
var Os3EdgeObj = 0
var Os3EdgeSel = 0
var Os3EdgeNames = ""
var Os4EdgeFrames = 0
/* What the readouts sheet says the run will take (Os4TimeFrame,
 * Os4NeedsText): the reference selection's place, how long it took to open and
 * how long one frame's detection and measuring took on it, in milliseconds
 */
var RefIndex = 0
var RefOpenMs = 0
var RefFrameMs = 0
//The first measured selection's voxel size, the selections at another, and the first of those
var VoxelFirst = ""
var VoxelDiffer = 0
var VoxelDifferName = ""
//1 when Os4RepeatApply answered every window (Repeat analysis), and the lines it read
var RepeatRun = 0
var RepeatLines = newArray(0);
/* What the windows open on: their own defaults, or the settings Repeat
 * analysis applied to this experiment (Os4AppliedDefaults, Os4AppliedStructure).
 * AppliedLines the file's lines, AppliedNames the structures it holds,
 * AppliedName the first, which the name field opens on, AppliedChannel its
 * channel (0, the first channel carried); AppliedOn 0 the readouts sheet's own
 * boxes, channels and background, 1 AppliedReads (one "1,0,1" per readout,
 * none for its own boxes), AppliedChans (indexed by channel number minus one)
 * and AppliedBackground; AppliedNoteLine "" no line; AppliedOutput "" the
 * Output row's own default; AppliedOverTime, AppliedClock and AppliedIntervalS
 * the time series' rows, "" or -1 for their own; AppliedEdgeBlank the
 * stack-end row's answer, 0 its default
 */
var AppliedLines = newArray(0);
var AppliedNames = newArray(0);
var AppliedName = ""
var AppliedChannel = 0
var AppliedOn = 0
var AppliedReads = newArray(0);
var AppliedChans
var AppliedBackground = 1
var AppliedNoteLine = ""
var AppliedOutput = ""
var AppliedOverTime = ""
var AppliedClock = ""
var AppliedIntervalS = -1
var AppliedEdgeBlank = 0
//A harness's answers to the setup, detection and readouts sheets; "" for the
//operator. The detection's showings are separated by "|"
var OtherStructure3DTSetupScripted = ""
var OtherStructure3DTDetectScripted = ""
var OtherStructure3DTReadoutsScripted = ""

var RowLabels
var RowValues

//Run counters, cross-checked at the end, and the pass's time
var CellsSeen = 0
var CellsMeasured = 0
var CellsSkipped = 0
var SkipNames = ""
var NoMask = 0
var IntervalSkipped = 0
var MergedSkipped = 0
var UnthresholdedSkipped = 0
var RowsWritten = 0
var FramesMeasured = 0
var PassMs = 0
//Selections skipped because their background does not read on some frame while it is taken off
var NoBackground = 0
var BackgroundSkipNames = ""
//The series thresholded on a frame or not, and their frames: seen, thresholded, failed, with nothing found
var SeriesThresholded = 0
var SeriesUnthresholded = 0
var FramesSeen = 0
var FramesThresholded = 0
var FramesFailed = 0
var FramesFailedSeries = 0
var FramesFailedNames = ""
var FramesNothing = 0
var MasksSaved = 0
//Earlier runs' masks deleted where this run saves none (DropOldMask)
var MasksDropped = 0
var MasksUnsaved = 0
var RegionMismatch = 0
//The series measured, or masked in a Save masks only run, by their FluoroMAP.Field.Drift stamp (the block's DriftStateOf)
var DriftReg = 0
var DriftPart = 0
var DriftNot = 0
var DriftOff = 0
var DriftNone = 0
/* ONE MASK FOR EVERY FRAME (D8), the setup sheet's Masks row: FixedMask 1 when
 * the structure is found once on each series' mean over time, a z stack, and
 * saved as <Name>_Mask_Fixed with every plane and frame, the run measuring
 * nothing (Os4Fixed); FixedAlert the row's drift warning (FixedDriftSurvey);
 * FixedLow and FixedHigh the fewest and most frames a mean was taken over;
 * FixedNothing the means where nothing was found; AppliedFixed the row as
 * Repeat analysis applied it, -1 for none
 */
var FixedMask = 0
var FixedAlert = ""
var FixedLow = 0
var FixedHigh = 0
var FixedNothing = 0
var AppliedFixed = -1

//The program's name, which its folder and files are named from (the
//measurement block's MeasureFolderName). This is its default, the name the
//block reads before the setup sheet names the structure: Os4TakeName sets it
//to the name and " 3D T", so the folder is _Measurement - <Name> 3D T
var MeasureName = "Other_Structure 3D T";
//The mask the run measures in and its folder, "" for none (the block's AskMaskUse)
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
