// =====================================================================
//  FluoroMAP - Intensity 3D T measurement
//  Copyright (C) 2026 University of Rochester
//  Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
// =====================================================================
//  Intensity through the whole depth of each selection on every frame of a
//  time series with z:
//  Intensity 3D's readouts over each frame's voxels, then summarised over the
//  frames by the measurement block's readouts over time, as Dispersion T and
//  the other T programs summarise theirs. One row per selection and channel.
//
//  IT READS <condition>/Timecourse 3D Selections/, each selection's box
//  through every plane and frame of its field's prepared z stack, as both
//  macro 3s save it (SaveKeptSeries), through the 4D reader (F2), hand-copied
//  byte-identical with its comment heads into every Z-stacks + T-series
//  program (verify.sh's four_d_reader): Build4DFileList walks the folder and
//  reads every file's dimensions from its header, Need4DBytes and
//  Memory4DFree set the memory each selection needs against what ImageJ can
//  use, Series4DUsable holds each series to what the first one is, and
//  FrameAs3D cuts one frame out as a 3D selection, its own z stack field
//  background with it.
//
//  ON EVERY FRAME the region is the column: the selection's fixed outline,
//  overlay entry 0, through every plane of that frame. Each readout is
//  Intensity 3D's, taken over the frame's voxels by Intensity 3D's own code
//  (I3Regions, I3ChannelMontages, I3CopyRegion, I3PasteValues, copied byte
//  for byte), the frame cut out as the 3D selection that code reads
//  (FrameAs3D). One frame's z stack at a time: the series is held once, and
//  each frame's working images are closed before the next.
//
//  THEN OVER TIME, for each readout and part ticked, a column for each
//  summary ticked on the Over time row (the block's OverTimeValues and
//  OverTimeColumn: Mean, SD, Min, Max, First, Last, Change, Slope). A frame
//  where a readout has no value is left out of every summary. The frames
//  themselves go to _Intensity 3D T Traces.csv only when the Output row asks
//  for Time traces.
//
//  THE BACKGROUND IS EACH FRAME'S z stack field background, one value a frame
//  per channel as Segmentation records it on the kept series
//  (RecordStackBackground, FluoroMAP.Background.Stack.Channel<N>), read on
//  each frame by the 3D routines' Read3DBackground once FrameAs3D has cut the
//  stamp to that frame. A selection cut before that record keeps the column's
//  own reading outside the outline, frame by frame, counted and named.
//
//  THE CLOCK IS TIMECOURSE'S MODE (Seconds, or Frame numbers only), the
//  interval prefilled from the first series acquired as one file. A series
//  Setup merged from separate files carries no clock and is skipped, counted.
//
//  IN A MASK with z planes and frames (FindMasks offers no other), each frame's
//  In and Outside parts are the outline through every plane ANDed with that
//  frame's planes of the mask, and the mask subtracted from it.
//
//  PER OBJECT, offered in a mask of several objects as
//  Intensity 3D offers it: each object of the mask inside the selection on
//  each frame, as the measurement that saved the mask numbered that frame's
//  objects, a row per object, frame and channel in _Intensity 3D T-<Mask>
//  Objects.csv beside the results (I4Objects, Intensity 3D's I3Objects on the
//  frame). Objects are not followed from frame to frame: Object tracking links
//  them.
//
//  KINETICS, picked on the sheet in place of
//  Summaries: Timecourse's trace readouts (F0, the peak and its timing, the
//  decay fit, spikes, drift, signal quality, fading) read off one trace per
//  channel and part, the mean through every plane of the column on each frame,
//  less that frame's z stack field background when it is taken off. The
//  readouts are Timecourse's own functions copied byte for byte (TraceValues and
//  what it calls), every column named as Timecourse names it with _3D after it
//  (I4KineticColumnKeys), chosen on a second sheet as Timecourse's are
//  (I4KineticsDialog). Fading corrected by a channel that does not respond
//  reads that channel through the same column and part on each frame. Per
//  object writes each object's mean and volume on each frame, Time traces
//  Timecourse's traces file.
//
//  Flow:
//    1. Config read - the experiment folder, and nothing else
//    2. Timecourse 3D Selections/ walked, every file's dimensions read, the
//       ones too large for memory left out, channels read off the first
//    3. Masks - when a mask with z and frames is saved
//    4. One sheet beside a frame of a randomly chosen selection: Output,
//       channels, Summaries or Kinetics, readouts, background, timing, the
//       summaries over time and Kinetics' settings, with what the run needs in
//       memory and time said above them. With Kinetics, a second sheet of the
//       kinetic readouts to return
//    5. Measurement pass over every series, in batch mode, frame by frame
// =====================================================================

ReadMeasurementConfig();

setOption("BlackBackground", true);
setBackgroundColor(0, 0, 0);

/* Every column is written by setResult, never by run("Measure") (Measurement
 * macro craft, 9). "redirect=None" clears an inherited redirect, which
 * I3PasteValues' List.setMeasurements relies on. Six decimals: a slope or an
 * SD over a few frames is often below a thousandth.
 */
run("Clear Results");
run("Set Measurements...", "area mean display redirect=None decimal=6");

// ---- Files ------------------------------------------------------------
Build4DFileList();
if (PathList.length == 0) {
	i4None = "No time series with z were found under " + ResultsPath + "\n \n"
		+ "This program reads the Timecourse 3D Selections folder inside each condition.\n"
		+ "Segmentation and Draw ROIs save it for time series with z when\n"
		+ "Save full z stacks is On in Setup.";
	i4Big = Big4DNote();
	if (i4Big != "") i4None = i4Big;
	exit(i4None);
}

//Which series Setup merged from separate files (the boundary record), before anything asks
LoadBoundaryManifest();
ClassifySeries();
if (NativeSelections == 0) {
	exit("Every series here was merged from separate files.\n \n"
		+ "Merged series have no frame interval, so their readouts cannot be followed\n"
		+ "over time here.");
}

/* THE MASKS WINDOW FIRST, only when a mask with z planes and frames
 * is saved for these selections (the block's AskMaskUse), never in a repeat,
 * which applies the mask it stored (Intensity3DTRepeatApply). Then the
 * settings Repeat analysis applied (Intensity3DTAppliedDefaults), whether the
 * first selection's background reads (I4SurveyBackground), and the first
 * series acquired as one file's frame interval, from its header (I4Prime).
 */
BuildIntensity3DTReadouts();
i4Repeating = Intensity3DTRepeating();
if (i4Repeating == 0) AskMaskUse();
Intensity3DTAppliedDefaults();
I4SurveyBackground();
I4Prime();
RepeatRun = Intensity3DTRepeatApply();
if (RepeatRun == 0) {
	VisIndex = PickRandomIndex();
	setBatchMode(true);
	I4Reference(VisIndex);
	selectImage("Original Image");
	setBatchMode(false);
	PlaceReferenceWindow("Original Image");
	SetupDialog();
	//Kinetics: which of Timecourse's readouts come back, as Timecourse's second window asks
	if (OverMode == OVER_KINETICS) I4KineticsDialog();
}
close("*");
//The clock, the rate and the columns, settled once for every row
Intensity3DTSettle();
StartTraceFile();
//The per-object file, started before the pass when it was asked for: "" otherwise
i4Head = I4ObjectHeader();
if (OutputKind == "objects") ObjectPath = ExtraFileStart(OutputKind, i4Head);


// =====================================================================
//                          Measurement pass
// =====================================================================

/* Pins the main window, which also places the log, once: a raise steals focus.
 * The pass runs hidden: every series is stepped frame by frame.
 */
RaiseMainWindow();
setBatchMode(true);

i4Step = 0;
i4T0 = getTime();
for (fi = 0; fi < PathList.length; fi++) {
	i4Step = ReportProgressStep(fi, PathList.length, i4Step, "Intensity 3D T measurement", "measured");
	CellsSeen++;
	//No clock: skipped and counted
	if (SeriesMerged[fi] == 1) {
		MergedSkipped++;
		continue;
	}
	MeasureOne(fi);
	close("*");
}
i4Step = ReportProgressStep(PathList.length, PathList.length, i4Step, "Intensity 3D T measurement", "measured");
PassMs = getTime() - i4T0;
close("*");
setBatchMode(false);

/* Three counts derived three ways: the file list, the loop's own tally and the
 * rows the table holds, against the series measured times the channels ticked.
 */
RowsExpected = CellsMeasured * ActiveChannels;
i4BigNote = Big4DNote();
if (i4BigNote != "") AddCompletionNote(i4BigNote);
if (VoxelDiffer > 0) {
	i4VoxNote = "" + RecordCount(VoxelDiffer, "selection has", "selections have") + " a different voxel size from the first one, "
		+ VoxelFirst + ".\nFirst: " + VoxelDifferName
		+ "\nEach was measured with its own. Check that you meant to use two objectives or z steps.";
	AddCompletionNote(i4VoxNote);
}
if (CellsSkipped > 0) {
	i4SkipNote = "" + RecordCount(CellsSkipped, "selection was", "selections were") + " skipped:\n" + SkipNames;
	AddCompletionNote(i4SkipNote);
}
if (NoBackground > 0) {
	i4BgNote = "" + RecordCount(NoBackground, "selection was", "selections were") + " skipped because the background of a measured channel could\n"
		+ "not be read on every frame, so it could not be subtracted:\n" + BackgroundSkipNames;
	AddCompletionNote(i4BgNote);
}
if (MergedSkipped > 0) {
	i4MergedNote = "" + RecordCount(MergedSkipped, "selection", "selections") + " in " + d2s(MergedSeriesCount, 0)
		+ " series merged from separate files had to be skipped.\n"
		+ "Merged series have no frame interval, so they have no readouts over time here.";
	AddCompletionNote(i4MergedNote);
}
if (CellsSeen != PathList.length) {
	i4VisitNote = "MISMATCH: " + d2s(CellsSeen, 0)
		+ " of " + d2s(PathList.length, 0) + " files were opened";
	AddCompletionNote(i4VisitNote);
}
if (RowsExpected != nResults) {
	i4RowNote = "MISMATCH: expected " + d2s(RowsExpected, 0)
		+ " rows, the table holds " + d2s(nResults, 0);
	AddCompletionNote(i4RowNote);
}
if (OverMode == OVER_KINETICS) I4KineticNotes();
else if (FrameOrderOnly == 1) {
	AddCompletionNote("Reported in frame numbers, not seconds. Every slope is per frame, and its\n"
		+ "column says so. Do not pool these rows with rows measured in seconds.");
}
I3BackgroundNotes();
//The series whose frames were not registered, said and never refused
i4DriftNote = DriftNote(DriftRegistered, DriftPartly, DriftUnmeasured, DriftOff, DriftNone);
if (i4DriftNote != "") AddCompletionNote(i4DriftNote);
//The traces or per-object file beside the results, which the apps cannot read
if (OutputKind != "population") ExtraFileEnd(OutputKind);

WriteIntensity3DTSettings();

//The notes carry everything the Log held. The Results table closes inside
//WriteResultsCSV, between the save and its window
close("Log");
//_Intensity 3D T Results.csv, or _Intensity 3D T-<Mask> Results.csv, in its own folder
i4Results = MeasureResultsName();
WriteResultsCSV(i4Results, CellsMeasured);
exit;


// =====================================================================
//                            Measurement
// =====================================================================

/* One series: open it, hold it to what every series must be
 * (Series4DUsable), then each frame cut out as a 3D selection (FrameAs3D) and
 * measured as Intensity 3D measures a column, then one row per channel chosen
 * (BuildRow) and, with Time traces, its frames (I4SummaryTraceRows), or under
 * Kinetics its kinetic row and frames (I4KineticRow). Skipped by
 * name (SkipCell), never measured on a guess: a series that is not what the
 * first one is, one at another rate than the first in seconds, one with no
 * mask saved when the run measures in one, and, while the background is
 * taken off, one whose background does not read on a channel measured on
 * some frame (RecordBackgroundSkip).
 */
function MeasureOne(index) {
	CleanName = NameList[index];
	close("*");
	OpenZipPlain(PathList[index]);
	//The block's name for the selection open now, which its mask functions read
	rename("Original Image");
	getDimensions(moW, moH, moC, moZ, moT);
	moGood = Series4DUsable();
	if (moGood == 0) return;

	/* REGISTRATION (Setup's drift correction): the frames are measured as they
	 * are, and whether they were registered is the series' own stamp (the
	 * block's DriftStateOf), which OpenKeptSeries copies onto every 4D
	 * selection from its field, tallied when it is measured (DriftSetting,
	 * DriftNote). The z stack is prepared as its projected time stack was, so
	 * a registered series' frames are shifted alike in both.
	 */
	moDrift = DriftStateOf();

	//Every series at the first one's rate, in seconds, within 1% (Timecourse's rule)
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
				return;
			}
		}
	}

	//Channel identity, by the slice labels at z = 1, t = 1
	BuildTimecourseChannelPositions(moC);

	//The fixed outline, overlay entry 0: one plane's pixels, which the column repeats on every plane
	selectImage("Original Image");
	moHave = SelectionROI();
	moN = 0;
	if (moHave) getRawStatistics(moN);
	run("Select None");
	if (moN < 1) {
		SkipCell("its outline is empty");
		return;
	}

	/* IN A MASK, the selection's own, with its planes and frames: one not saved,
	 * or not fitting the series, skips it by name and counts it (OpenRunMask,
	 * Timecourse's). Held whole as "Series Mask", each frame's planes cut from
	 * it as "Selection Mask", which Intensity 3D's I3Regions reads.
	 */
	moMasked = OpenRunMask(index);
	if (moMasked < 0) return;
	moParts = 1;
	if (moMasked == 1) {
		selectImage("Selection Mask");
		rename("Series Mask");
		moParts = 3;
	}
	/* PER OBJECT, the mask's objects as the measurement that saved it numbered
	 * them, frame by frame: the same file opened as labels (the block's
	 * OpenSelectionLabels), held whole as "Series Labels", each frame's planes
	 * cut from it for I4Objects (I4FrameLabels). 1 labels, 2 a 0/255 file saved
	 * before labels, whose objects are made on each frame as Intensity 3D makes
	 * them
	 */
	SeriesLabelKind = 0;
	if (OutputKind == "objects") {
		if (moMasked == 1) {
			SeriesLabelKind = OpenSelectionLabels(MeasureMaskFrom, MeasureMask, index, "Series Labels");
			selectImage("Original Image");
		}
	}

	selectImage("Original Image");
	getVoxelSize(moVw, moVh, moVd, moUnit);
	moVoxel = moVw * moVh * moVd;
	//A voxel size other than the first selection's, counted and named
	I3NoteVoxel(moVw, moVh, moVd);
	rename("Series Image");
	moSeries = getImageID();

	TraceFrames = moT;
	PartFrameCount = moT;
	TraceVals = newArray(ChannelsDetected * 15 * moT);
	Array.fill(TraceVals, NaN);
	PartPixels = newArray(2 * moT);
	ColumnVolume = moN * moZ * moVoxel;
	//The object rows, held a frame each until the last frame is measured: a series skipped part way leaves none
	I4Held = newArray(moT);
	//Array.fill takes a number alone, and "" would fill NaN
	for (mh = 0; mh < moT; mh++) I4Held[mh] = "";
	I4HeldRows = 0;
	for (mt = 1; mt <= moT; mt++) {
		mtOk = FrameAs3D(moSeries, mt);
		if (mtOk == 0) {
			close("*");
			exit("Intensity 3D T could not cut frame " + d2s(mt, 0) + " out of this selection:\n" + CleanName);
		}
		//This frame's background, its z stack field background cut to the frame
		Read3DBackground();
		if (I3Subtract == 1) {
			mtNone = 0;
			for (mb = 0; mb < ChannelsDetected; mb++) {
				mbOn = I4OnFrames(mb);
				if (mbOn != 1) continue;
				if (isNaN(BgSub3D[mb])) mtNone = 1;
			}
			if (mtNone == 1) {
				RecordBackgroundSkip(CleanName);
				return;
			}
		}
		if (moMasked == 1) {
			selectImage("Series Mask");
			run("Select None");
			run("Duplicate...", "title=[Selection Mask] duplicate frames=" + d2s(mt, 0));
		}
		//The frame and its time, for a per-object row (I4Objects)
		mtAt = ClockAt(mt - 1);
		I4HeldAt = mt - 1;
		I4FrameText = d2s(mt, 0) + "," + d2s(mtAt, 4);
		MeasureFrame(mt, moParts, moVoxel);
		I3CloseMeasured();
		close("Original Image");
	}

	for (mt = 0; mt < moT; mt++) {
		if (I4Held[mt] != "") ExtraFileRow(ObjectPath, I4Held[mt]);
	}
	ObjectRows = ObjectRows + I4HeldRows;

	//Each frame's time, the clock the slopes are taken against (ClockAt)
	I4Clock = newArray(moT);
	for (mc = 0; mc < moT; mc++) {
		mcAt = ClockAt(mc);
		I4Clock[mc] = mcAt;
	}
	for (mc = 0; mc < ChannelsDetected; mc++) {
		if (MeasureThis[mc] != 1) continue;
		mcCh = mc + 1;
		if (OverMode == OVER_KINETICS) I4KineticRow(mcCh);
		else {
			BuildRow(mcCh);
			I4SummaryTraceRows(mcCh);
		}
	}
	CellsMeasured++;
	FramesMeasured = FramesMeasured + moT;
	//The drift tally, of the series measured alone
	if (moDrift == "Registered") DriftRegistered++;
	else if (moDrift == "Partly registered") DriftPartly++;
	else if (moDrift == "Not measured") DriftUnmeasured++;
	else if (moDrift == "Off") DriftOff++;
	else DriftNone++;
}

/* One frame, frame mfT, cut out as "Original Image" (FrameAs3D), its mask's
 * planes as "Selection Mask" when the run measures in one: the regions laid
 * out flat and each channel chosen (Intensity 3D's I3Regions and
 * I3ChannelMontages), then each part's five readouts on each channel into
 * TraceVals, as Intensity 3D's MeasureOne takes them: the volume its voxels
 * times mfVoxel, the mean and median less the frame's background, the sum
 * less the background times the voxels, the spread as it is. A part with no
 * voxel on this frame has volume 0 and no value for the rest. PartPixels
 * keeps the In and Outside parts' voxels, for Frame_Count_in_<Mask>_3D. Under
 * Kinetics the channel that does not respond is measured on every frame as
 * well, whether chosen or not (I4OnFrames, I4ReferenceMontage), for the fading
 * correction, and gets no row.
 */
function MeasureFrame(mfT, mfParts, mfVoxel) {
	selectImage("Original Image");
	I3Regions(mfParts);
	I3ChannelMontages();
	I4ReferenceMontage();
	for (mp = 0; mp < mfParts; mp++) {
		mpVox = I3PartVox[mp];
		if (mp > 0) PartPixels[(mp - 1) * PartFrameCount + mfT - 1] = mpVox;
		mpHas = 0;
		if (mpVox > 0) {
			mpTitle = "I3Part" + d2s(mp, 0);
			mpHas = I3CopyRegion(mpTitle, 255, 255);
		}
		for (mi = 0; mi < ChannelsDetected; mi++) {
			miOn = I4OnFrames(mi);
			if (miOn != 1) continue;
			if (mpHas == 0) {
				//No voxel on this frame: volume 0, and no value for the rest
				mpAt = I4TraceAt(mi, mp, 1);
				TraceVals[mpAt + mfT - 1] = 0;
				continue;
			}
			miBg = 0;
			if (I3Subtract == 1) miBg = BgSub3D[mi];
			mpChan = "I3Channel" + d2s(mi + 1, 0);
			mpGot = I3PasteValues(mpChan);
			mpV = newArray(5);
			mpV[0] = mpGot[1] - miBg;
			mpV[1] = mpGot[0] * mfVoxel;
			mpV[2] = mpGot[2] - miBg;
			mpV[3] = mpGot[4] - miBg * mpGot[0];
			mpV[4] = mpGot[3];
			for (mr = 0; mr < 5; mr++) {
				mpAt = I4TraceAt(mi, mp, mr);
				TraceVals[mpAt + mfT - 1] = mpV[mr];
			}
		}
	}
	//PER OBJECT: the mask's objects on this frame, when its In region holds any, as Intensity 3D
	if (OutputKind == "objects") {
		if (I3PartVox[1] > 0) I4Objects(mfVoxel, mfT);
	}
	selectImage("Original Image");
	run("Select None");
}

//One object's row, held with its frame's until the series is measured (MeasureOne)
function I4HoldRow(ihrLine) {
	ihrText = I4Held[I4HeldAt];
	if (ihrText != "") ihrText = ihrText + "\n";
	I4Held[I4HeldAt] = ihrText + ihrLine;
}

/* PER OBJECT ON ONE FRAME: Intensity 3D's I3Objects on the frame
 * cut out now, line for line but for three (verify.sh's near_copies): its name;
 * the objects' labels are frame ioIndex's planes of the 4D labels the
 * selection opened (I4FrameLabels), not a label file of the frame's own; and
 * each row carries the frame and its time (I4FrameText) after its Label. So a
 * row per object and channel on each frame, each readout ticked in any box
 * over the object's own voxels on that frame, as the measurement that saved
 * the mask numbered the frame's objects (a 0/255 file saved before labels:
 * its In region's voxels joined by faces, edges or corners on that frame,
 * numbered in raster order of each object's first voxel). OBJECTS ARE NOT
 * FOLLOWED FROM FRAME TO FRAME: object 3 on frame 1 and object 3 on frame 2
 * are each frame's own number, which Object tracking links.
 */
function I4Objects(ioVoxel, ioIndex) {
	close("I3Labels");
	close("I3LabelFile");
	close("I3OutlineOne");
	ioKind = I4FrameLabels(ioIndex);
	ioN = 0;
	if (ioKind == 1) {
		selectImage("I3Region0");
		run("Select None");
		run("Duplicate...", "title=I3OutlineOne duplicate");
		run("16-bit");
		run("Divide...", "value=255 stack");
		imageCalculator("Multiply create stack", "I3LabelFile", "I3OutlineOne");
		rename("I3Labels");
		close("I3OutlineOne");
		close("I3LabelFile");
		selectImage("I3Labels");
		Stack.getStatistics(ioVox, ioMean, ioMin, ioMax);
		ioN = ioMax;
	} else {
		close("I3LabelFile");
		ioN = LabelRegions3D("I3Region1", "I3Labels", 1, 1);
	}
	if (ioN < 1) return;
	I3Montage("I3Labels", "I3LabelMontage");
	ioLabId = getImageID();
	//Each channel measured, by its flat image's ID: the helper's rows name a channel by its place in this list
	ioIds = "";
	ioChan = newArray(ChannelsDetected);
	ioK = 0;
	for (mi = 0; mi < ChannelsDetected; mi++) {
		if (MeasureThis[mi] != 1) continue;
		selectImage("I3Channel" + d2s(mi + 1, 0));
		if (ioK > 0) ioIds = ioIds + ",";
		ioIds = ioIds + d2s(getImageID(), 0);
		ioChan[ioK] = mi;
		ioK++;
	}
	ioOut = ObjectStatsCall("stats|" + d2s(ioLabId, 0) + "|" + ioIds);
	ioRows = split(ioOut, "\n");
	ioGot = newArray(5);
	for (ir = 1; ir < ioRows.length; ir++) {
		ioF = split(ioRows[ir], ",");
		io = parseInt(ioF[0]);
		mi = ioChan[parseInt(ioF[1])];
		for (iv = 0; iv < 5; iv++) ioGot[iv] = parseFloat(ioF[iv + 2]);
		ioBg = 0;
		if (I3Subtract == 1) ioBg = BgSub3D[mi];
		ioLabel = MakeLabel(mi + 1, 1, CleanName);
		ioSafe = CsvText(ioLabel);
		ioLine = ioSafe + "," + I4FrameText + "," + d2s(io, 0) + ",In mask";
		for (mr = 0; mr < ReadCol.length; mr++) {
			mrAny = I3ReadoutAny(ReadTicks[mr]);
			if (mrAny == 0) continue;
			mrValue = ioGot[0] * ioVoxel;
			if (mr == 0) mrValue = ioGot[1] - ioBg;
			if (mr == 2) mrValue = ioGot[2] - ioBg;
			if (mr == 3) mrValue = ioGot[4] - ioBg * ioGot[0];
			if (mr == 4) mrValue = ioGot[3];
			mrText = I3Number(mrValue);
			ioLine = ioLine + "," + mrText;
		}
		I4HoldRow(ioLine);
		I4HeldRows++;
	}
}

/* Frame flT's planes of the selection's 4D labels ("Series Labels",
 * MeasureOne) as "I3LabelFile", the image I3Objects opens its labels into;
 * returns the file's kind as OpenSelectionLabels gave it (1 labels, 2 a 0/255
 * file saved before labels), 0 with nothing made when no labels are open
 */
function I4FrameLabels(flT) {
	if (!isOpen("Series Labels")) return 0;
	selectImage("Series Labels");
	run("Select None");
	run("Duplicate...", "title=[I3LabelFile] duplicate frames=" + d2s(flT, 0));
	return SeriesLabelKind;
}

/* The per-object file's header: Intensity 3D's (I3ObjectHeader), Label,
 * Object_Number and Part, then each readout ticked in any of its boxes as
 * ObjCol names it, with the frame and the clock put in after the Label:
 * Label, Frame, Time_s or Time_frames (OverTimeClockHead, counted from 0 as the
 * traces file counts them)
 */
function I4ObjectHeader() {
	i4hBase = I3ObjectHeader();
	i4hClock = OverTimeClockHead(FrameOrderOnly);
	i4hOut = "Label,Frame," + i4hClock + "," + substring(i4hBase, lengthOf("Label,"));
	return i4hOut;
}

/* Where readout taRead of part taPart on channel index taChan (original channel
 * minus 1) starts in TraceVals: a block of TraceFrames values, frame 1 first
 */
function I4TraceAt(taChan, taPart, taRead) {
	taOut = ((taChan * 3 + taPart) * 5 + taRead) * TraceFrames;
	return taOut;
}

//That block as an array of its own, a value per frame, NaN where there is none
function I4TraceOf(toCh, toPart, toRead) {
	toAt = I4TraceAt(toCh - 1, toPart, toRead);
	toEnd = toAt + TraceFrames;
	toOut = Array.slice(TraceVals, toAt, toEnd);
	return toOut;
}

/* One channel's row: every summary ticked of every readout and part ticked, in
 * ColKeys' order, each from the part's trace by the block's OverTimeValues
 * against I4Clock (seconds, or frame indices), RateScale making a slope per
 * minute or per frame. Then Frame_Count_3D (the series' frames), each part's
 * frames with a voxel in it, and the fixed column's Selection_Volume_um3_3D.
 * Every column on every row, NaN where there is no value: a column first
 * written on a late row backfills the earlier ones with 0.
 */
function BuildRow(brCh) {
	brSums = newArray(120);
	Array.fill(brSums, NaN);
	for (br = 0; br < ReadCol.length; br++) {
		for (brp = 0; brp < 3; brp++) {
			brOn = ReadoutPart(ReadTicks[br], brp);
			if (brOn != 1) continue;
			brTrace = I4TraceOf(brCh, brp, br);
			brEight = OverTimeValues(brTrace, I4Clock, RateScale);
			for (brk = 0; brk < 8; brk++) brSums[(br * 3 + brp) * 8 + brk] = brEight[brk];
		}
	}
	//The Label first, so it is the leftmost real column
	brRow = nResults;
	brLabel = MakeLabel(brCh, 1, CleanName);
	setResult("Label", brRow, brLabel);
	for (bc = 0; bc < ColKeys.length; bc++) {
		brV = NaN;
		brWhich = ColRead[bc];
		brPart = ColPart[bc];
		if (brWhich >= 0) brV = brSums[(brWhich * 3 + brPart) * 8 + ColSum[bc]];
		if (brWhich == -1) {
			brV = TraceFrames;
			if (brPart > 0) brV = PartFramesWith(brPart);
		}
		if (brWhich == -2) brV = ColumnVolume;
		setResult(ColKeys[bc], brRow, brV);
	}
}

/* THE COLUMNS, and the only place they exist, fixed before the first row: for
 * each readout in ReadCol's order, each part ticked (Total, In mask, Outside
 * mask), each summary ticked (OverTimeNames' order), the block's
 * ReadoutColumn(OverTimeColumn(stem, k, frames), part):
 * Mean_Intensity_Mean_3D, Mean_Intensity_Slope_in_<Mask>_per_min_3D,
 * Selection_Volume_Mean_um3_3D. Then the accounting, unticked and always
 * written: Frame_Count_3D, each part's Frame_Count_in_<Mask>_3D where some
 * readout is ticked for it, and the fixed column's Selection_Volume_um3_3D,
 * every column ending in _3D as Intensity 3D's do. Beside each column what it
 * holds: ColRead the readout (-1 a frame count, -2 the column's volume),
 * ColPart the part, ColSum the summary. PartWant says which parts some
 * readout is ticked for, ReadAny which readouts are ticked anywhere.
 */
function BuildColumnKeys() {
	ColKeys = newArray(0);
	ColRead = newArray(0);
	ColPart = newArray(0);
	ColSum = newArray(0);
	PartWant = newArray(3);
	ReadAny = newArray(ReadCol.length);
	for (bk = 0; bk < ReadCol.length; bk++) {
		for (bp = 0; bp < 3; bp++) {
			bkOn = ReadoutPart(ReadTicks[bk], bp);
			if (bkOn != 1) continue;
			PartWant[bp] = 1;
			ReadAny[bk] = 1;
			for (bs = 0; bs < 8; bs++) {
				bsOn = ReadoutPart(OverTimeTick, bs);
				if (bsOn != 1) continue;
				bkStem = OverTimeColumn(ReadCol[bk], bs, FrameOrderOnly);
				bkCol = ReadoutColumn(bkStem, bp);
				ColKeys = Array.concat(ColKeys, bkCol);
				ColRead = Array.concat(ColRead, bk);
				ColPart = Array.concat(ColPart, bp);
				ColSum = Array.concat(ColSum, bs);
			}
		}
	}
	ColKeys = Array.concat(ColKeys, "Frame_Count_3D");
	ColRead = Array.concat(ColRead, -1);
	ColPart = Array.concat(ColPart, 0);
	ColSum = Array.concat(ColSum, -1);
	for (bp = 1; bp < 3; bp++) {
		if (PartWant[bp] != 1) continue;
		bkCol = ReadoutColumn("Frame_Count_3D", bp);
		ColKeys = Array.concat(ColKeys, bkCol);
		ColRead = Array.concat(ColRead, -1);
		ColPart = Array.concat(ColPart, bp);
		ColSum = Array.concat(ColSum, -1);
	}
	ColKeys = Array.concat(ColKeys, "Selection_Volume_um3_3D");
	ColRead = Array.concat(ColRead, -2);
	ColPart = Array.concat(ColPart, 0);
	ColSum = Array.concat(ColSum, -1);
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

/* THE TIME TRACES FILE, only when the Output row asked for it (the block's
 * ExtraFileStart, "" and nothing written for Population): _Intensity 3D T
 * Traces.csv beside the results, Label (the results row's), Frame from 1, the
 * clock (OverTimeClockHead: Time_s, or Time_frames counted from 0 as
 * Timecourse counts them), Region in a mask (Total, In mask, Outside mask),
 * then each readout ticked in any part under its own name, part-free, since
 * Region says the part. Under Kinetics Timecourse's three in place of the
 * readouts, each with _3D: Raw_Mean_Intensity_3D (less the background when it
 * is taken off), Corrected_Mean_Intensity_3D (after the fading correction)
 * and Delta_F_over_F0_3D, written by Timecourse's WriteTraceRows. Never
 * through an ImageJ table: Table.set stops a headless run.
 */
function StartTraceFile() {
	TracePath = "";
	if (OutputKind != "traces") return;
	stClock = OverTimeClockHead(FrameOrderOnly);
	stHead = "Label,Frame," + stClock;
	if (MeasureMask != "") stHead = stHead + ",Region";
	if (OverMode == OVER_KINETICS) {
		stHead = stHead + ",Raw_Mean_Intensity_3D,Corrected_Mean_Intensity_3D,Delta_F_over_F0_3D";
	} else {
		for (st = 0; st < ReadCol.length; st++) {
			if (ReadAny[st] != 1) continue;
			stHead = stHead + "," + ReadCol[st];
		}
	}
	TracePath = ExtraFileStart(OutputKind, stHead);
}

/* One channel's frames under Summaries: a row per part measured and frame,
 * the whole selection's frames first, then In mask's and Outside mask's, NaN
 * where a readout has no value and volume 0 where a part has no voxel. Built
 * into one string and written once per channel (ExtraFileRow). Under Kinetics
 * TraceValues writes the frames through Timecourse's WriteTraceRows instead.
 */
function I4SummaryTraceRows(wtCh) {
	if (TracePath == "") return;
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
			for (wtr = 0; wtr < ReadCol.length; wtr++) {
				if (ReadAny[wtr] != 1) continue;
				wtAt = I4TraceAt(wtCh - 1, wtp, wtr);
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
//     Kinetics: Timecourse's readouts on the column's mean, frame by frame
// =====================================================================

/* 1 when channel index ofAt (the original channel minus 1) is measured on
 * every frame: a channel chosen, or under Kinetics the channel that does not
 * respond, which corrects the others' fading and gets no row of its own
 */
function I4OnFrames(ofAt) {
	if (MeasureThis[ofAt] == 1) return 1;
	if (OverMode != OVER_KINETICS) return 0;
	if (BleachMode != BLEACH_CHAN) return 0;
	if (ofAt + 1 == BleachChannel) return 1;
	return 0;
}

/* The channel that does not respond laid out flat as I3Channel<n>, as
 * Intensity 3D's I3ChannelMontages lays out each channel chosen, when it is
 * not one of them; I3CloseMeasured closes it with the rest. Nothing otherwise.
 */
function I4ReferenceMontage() {
	if (OverMode != OVER_KINETICS) return;
	if (BleachMode != BLEACH_CHAN) return;
	if (BleachChannel < 1) return;
	if (MeasureThis[BleachChannel - 1] == 1) return;
	rmSlot = ActualChannel(BleachChannel);
	selectImage("Original Image");
	run("Select None");
	getDimensions(rmW, rmH, rmC, rmZ, rmT);
	if (rmC > 1) run("Duplicate...", "title=[I3 Channel] duplicate channels=" + d2s(rmSlot, 0));
	else run("Duplicate...", "title=[I3 Channel] duplicate");
	run("Remove Overlay");
	rmTitle = "I3Channel" + d2s(BleachChannel, 0);
	I3Montage("I3 Channel", rmTitle);
	close("I3 Channel");
	selectImage("Original Image");
	run("Select None");
}

/* ONE CHANNEL'S KINETIC ROW: each part read (PartWant) taken as Timecourse
 * takes a trace (its TraceValues), the trace the part's mean through every
 * plane on each frame (readout 0 of TraceVals: less the frame's background
 * when it is taken off, NaN on a frame where the part has no voxel), the
 * fading reference the channel that does not respond through the same part,
 * the area TraceValues reports the part's volume (the fixed column's, or a
 * part's average over every frame, I4PartVolume) and the frames it has a value
 * on. Then a row of every column in ColKeys, each read by its catalogue entry
 * and part (ColCat, ColPart), NaN where undefined. TraceValues writes the
 * frames with Time traces (Timecourse's WriteTraceRows).
 */
function I4KineticRow(krCh) {
	krNV = CatKey.length + 5;
	krAll = newArray(3 * krNV);
	Array.fill(krAll, NaN);
	for (krp = 0; krp < 3; krp++) {
		if (PartWant[krp] != 1) continue;
		krRaw = I4TraceOf(krCh, krp, 0);
		krRef = newArray(0);
		if (BleachMode == BLEACH_CHAN) krRef = I4TraceOf(BleachChannel, krp, 0);
		krVol = ColumnVolume;
		krHad = TraceFrames;
		if (krp > 0) {
			krVol = I4PartVolume(krCh, krp);
			krHad = PartFramesWith(krp);
		}
		krOne = TraceValues(krCh, krp, krRaw, krRef, krVol, krHad, TraceFrames);
		for (kv = 0; kv < krNV; kv++) krAll[krp * krNV + kv] = krOne[kv];
	}
	//The Label first, so it is the leftmost real column
	krRow = nResults;
	krLabel = MakeLabel(krCh, 1, CleanName);
	setResult("Label", krRow, krLabel);
	for (kc = 0; kc < ColKeys.length; kc++) {
		krV = krAll[ColPart[kc] * krNV + ColCat[kc]];
		setResult(ColKeys[kc], krRow, krV);
	}
}

/* Part pvPart's volume in cubic microns on channel pvCh's frames, its average
 * over every frame, a frame with no voxel in it counting 0 (Timecourse's
 * PartAreaUm2, in voxels)
 */
function I4PartVolume(pvCh, pvPart) {
	if (TraceFrames < 1) return 0;
	pvTrace = I4TraceOf(pvCh, pvPart, 1);
	pvSum = 0;
	for (pv = 0; pv < TraceFrames; pv++) pvSum = pvSum + pvTrace[pv];
	pvOut = pvSum / TraceFrames;
	return pvOut;
}

/* THE KINETIC COLUMNS, and the only place they exist, fixed before the first
 * row: Timecourse's BuildColumnKeys with _3D on every name. Catalogue order,
 * each readout's parts side by side as ticked (CatTicks), named by the block's
 * ReadoutColumn: Peak_Delta_F_over_F0_in_<Mask>_3D, Time_to_Peak_in_<Mask>_s_3D.
 * Then the accounting, unticked and always written: Selection_Volume_um3_3D
 * (the fixed column's volume, where Timecourse writes Mask_Area_um2),
 * Frame_Count_3D and Bleach_Corrected_3D, each with a part's own where some
 * readout is ticked for it (its average volume over every frame, its frames
 * with a voxel, its own fading flag). Timecourse's Segment_Count and
 * Spans_Join are 1 and 0 on every series acquired as one file, the only kind
 * measured here, so they are not written. ColCat holds each column's
 * catalogue entry (CatKey.length + k for TraceValues' accounting value k),
 * ColPart its part. PartWant says which parts are read: the whole selection
 * always, as Timecourse reads it.
 */
function I4KineticColumnKeys() {
	ColKeys = newArray(0);
	ColCat = newArray(0);
	ColPart = newArray(0);
	PartWant = newArray(3);
	PartWant[0] = 1;
	for (kk = 0; kk < CatKey.length; kk++) {
		for (kp = 0; kp < 3; kp++) {
			kkOn = ReadoutPart(CatTicks[kk], kp);
			if (kkOn != 1) continue;
			PartWant[kp] = 1;
			//Named first: a string element leading + in a user function's argument is not read as a string
			kkName = CatKey[kk] + "_3D";
			kkCol = ReadoutColumn(kkName, kp);
			ColKeys = Array.concat(ColKeys, kkCol);
			ColCat = Array.concat(ColCat, kk);
			ColPart = Array.concat(ColPart, kp);
		}
	}
	kkAcc = newArray("Selection_Volume_um3_3D", "Frame_Count_3D", "Bleach_Corrected_3D");
	kkAt = newArray(0, 1, 4);
	for (ka = 0; ka < kkAcc.length; ka++) {
		for (kp = 0; kp < 3; kp++) {
			if (PartWant[kp] != 1) continue;
			kkCol = ReadoutColumn(kkAcc[ka], kp);
			kkCat = CatKey.length + kkAt[ka];
			ColKeys = Array.concat(ColKeys, kkCol);
			ColCat = Array.concat(ColCat, kkCat);
			ColPart = Array.concat(ColPart, kp);
		}
	}
}

/* Timecourse's catalogue for this run's clock (its ResolveColumnNames and
 * BuildMeasurementCatalog), the clock taken from ClockMode first, since Frame
 * numbers only renames eight of the readouts
 */
function I4KineticsCatalog() {
	FrameOrderOnly = 0;
	if (ClockMode == CLOCK_FRAMES) FrameOrderOnly = 1;
	ResolveColumnNames();
	BuildMeasurementCatalog();
}

//A readout's descriptor on the kinetics sheet: Timecourse's (TimecourseMeasureText), its column with _3D
function I4KineticText(ktKey) {
	ktText = TimecourseMeasureText(ktKey);
	if (ktText == "") return "";
	ktOut = ktKey + "_3D" + substring(ktText, lengthOf(ktKey));
	return ktOut;
}

/* THE KINETICS SHEET, Timecourse's measurements window: its readouts under its
 * four headings, three boxes each (the block's ReadoutRows, the mask boxes
 * greyed with no mask), each descriptor Timecourse's with the column's _3D
 * name, and a line for what every row also records. Opens as Timecourse's does
 * (CatOpen), or on the readouts Repeat analysis applied where it offers any of
 * them. None ticked shows the sheet again with its red line; a harness's
 * answer refused stops the run (Intensity3DTKineticsScripted). The columns are
 * fixed after it (Intensity3DTSettle).
 */
function I4KineticsDialog() {
	I4KineticsCatalog();
	kdTicks = Array.concat(newArray(0), CatOpen);
	if (AppliedKinetics != "") {
		kdApplied = I4KineticsRead(AppliedKinetics, 1);
		kdAppliedN = ReadoutCount(kdApplied);
		if (kdAppliedN > 0) kdTicks = kdApplied;
	}
	kdTexts = newArray(CatKey.length);
	for (kd = 0; kd < CatKey.length; kd++) kdTexts[kd] = I4KineticText(CatKey[kd]);
	kdFile = MeasureResultsName();
	kdNote = "Each box ticked becomes a column in " + kdFile + ", on every channel's "
		+ "row\nEach comes from the selection's mean intensity through every plane on each frame, with times and rates in " + ClockUnit;
	if (MeasureMask != "") kdNote = kdNote + "\nIn mask and Outside mask measure the parts of each selection inside and outside " + MeasureMask + " on each frame, each part as its own trace";
	kdRecords = "The selection's volume, the frames measured, and whether the trace was corrected for fading. These say how far to trust the rest of the row";
	if (MeasureMask != "") kdRecords = kdRecords + ". A part ticked has its own volume, frames with a voxel in it, and fading flag";
	kdRefuse = "";
	kdDone = 0;
	while (kdDone == 0) {
		kdRows = ReadoutRows(CatLabel, CatHead, kdTexts, kdTicks);
		kdRows = kdRows + ", { key: 'records', kind: 'info', head: 'Every row also records', text: "
			+ EndOfRunQuote(kdRecords) + " }";
		kdSpec = "{ title: 'Intensity 3D T - kinetics to return', note: " + EndOfRunQuote(kdNote)
			+ ", banner: '', refuse: " + EndOfRunQuote(kdRefuse)
			+ ", rows: [" + kdRows + "], buttons: [ { label: 'Measure', check: true } ]";
		kdPlace = SheetPlace();
		kdSpec = kdSpec + kdPlace + " }";
		kdOut = SheetAsk("OptionsSheet.show(" + kdSpec + ")", Intensity3DTKineticsScripted);
		kdLines = split(kdOut, "\n");

		//Read back as ticked, so a sheet shown again shows what was there
		CatTicks = ReadoutTicks(kdLines, CatKey.length);
		kdTicks = CatTicks;
		kdRefuse = "";
		kdCount = ReadoutCount(CatTicks);
		if (kdCount == 0) kdRefuse = "Tick a kinetic readout to return first";
		if (kdRefuse == "") kdDone = 1;
		else {
			if (Intensity3DTKineticsScripted != "") {
				close("*");
				exit("Intensity 3D T stopped: " + kdRefuse);
			}
		}
	}
}

//The catalogue entry named exactly ciName (== ignores case), -1 for none
function I4CatalogIndex(ciName) {
	for (ci = 0; ci < CatKey.length; ci++) {
		ciKey = CatKey[ci];
		if (lengthOf(ciKey) != lengthOf(ciName)) continue;
		if (startsWith(ciName, ciKey)) return ci;
	}
	return -1;
}

//One of the eight readouts the clock names, under the other clock's name; anything else as it is
function I4ClockTwin(ctName) {
	ctSec = newArray("Time_to_Peak_s", "AUC_s", "Rise_Slope_per_s", "Decay_Tau_s",
		"Linear_Slope_per_min", "Event_Rate_per_min", "Mean_Inter_Event_Interval_s", "Bleach_Tau_s");
	ctFrm = newArray("Time_to_Peak_frames", "AUC_frames", "Rise_Slope_per_frame", "Decay_Tau_frames",
		"Linear_Slope_per_frame", "Event_Rate_per_frame", "Mean_Inter_Event_Interval_frames", "Bleach_Tau_frames");
	for (ct = 0; ct < ctSec.length; ct++) {
		if (lengthOf(ctName) == lengthOf(ctSec[ct])) {
			if (startsWith(ctName, ctSec[ct])) return ctFrm[ct];
		}
		if (lengthOf(ctName) == lengthOf(ctFrm[ct])) {
			if (startsWith(ctName, ctFrm[ct])) return ctSec[ct];
		}
	}
	return ctName;
}

/* Intensity3DT.Kinetics read back against the catalogue built for this run's
 * clock, "<readout>:1,0,1" each joined by ";", as one "1,0,1" per catalogue
 * entry, the mask boxes 0 with no mask. A readout this catalogue does not hold
 * stops the run, naming it. Lenient (krLenient 1, for a sheet that opens on
 * them), it is taken under the other clock's name, as Timecourse opens its
 * applied readouts, or left out.
 */
function I4KineticsRead(krText, krLenient) {
	krOut = newArray(CatKey.length);
	for (kr = 0; kr < krOut.length; kr++) krOut[kr] = "0,0,0";
	krParts = split(krText, ";");
	for (krq = 0; krq < krParts.length; krq++) {
		krPair = split(krParts[krq], ":");
		krAt = I4CatalogIndex(krPair[0]);
		if (krAt < 0) {
			if (krLenient == 1) {
				krTwin = I4ClockTwin(krPair[0]);
				krAt = I4CatalogIndex(krTwin);
			}
		}
		if (krPair.length != 2) krAt = -1;
		if (krAt < 0) {
			if (krLenient == 1) continue;
			close("*");
			exit("Repeat analysis stopped in Intensity 3D T.\n \n"
				+ "The analysis being repeated returned a kinetic readout this program does\n"
				+ "not offer in " + ClockUnit + ": \"" + krParts[krq] + "\".");
		}
		krA = ReadoutPart(krPair[1], 0);
		krB = ReadoutPart(krPair[1], 1);
		krC = ReadoutPart(krPair[1], 2);
		if (MeasureMask == "") {
			krB = 0;
			krC = 0;
		}
		krOut[krAt] = d2s(krA, 0) + "," + d2s(krB, 0) + "," + d2s(krC, 0);
	}
	return krOut;
}

/* Kinetics settled, whichever way its sheets were answered: Timecourse's
 * floors (its SettleSetupAnswers), the clock's names and rate
 * (ResolveColumnNames), the per-object file's columns fixed to what the trace
 * is made of, each object's Mean_Intensity_3D and Object_Volume_um3_3D on each
 * frame, and the columns (I4KineticColumnKeys)
 */
function I4KineticsSettle() {
	if (isNaN(BaselineFrames)) BaselineFrames = 1;
	if (BaselineFrames < 1) BaselineFrames = 1;
	if (isNaN(EventK)) EventK = 3;
	if (EventK <= 0) EventK = 3;
	if (isNaN(EventRefractoryFrames)) EventRefractoryFrames = 1;
	if (EventRefractoryFrames < 1) EventRefractoryFrames = 1;
	if (isNaN(TrendWindowFrames)) TrendWindowFrames = 1;
	if (TrendWindowFrames < 1) TrendWindowFrames = 1;
	if (BleachMode != BLEACH_CHAN) BleachChannel = 0;
	ResolveColumnNames();
	ReadTicks = newArray("1,0,0", "1,0,0", "0,0,0", "0,0,0", "0,0,0");
	I4KineticColumnKeys();
}

/* The kinetic settings of the analysis being repeated (Intensity3DT.OverMode
 * Kinetics), set as the sheets would set them: Timecourse's numbers and fading
 * correction, then the catalogue for the clock already read and its readouts
 * ticked (Intensity3DT.Kinetics). Anything this program cannot read or does
 * not offer stops the run, naming it, as Timecourse's repeat does.
 */
function I4KineticsRepeatApply(kraLines) {
	BaselineFrames = TimecourseRepeatReadNumber(kraLines, "Intensity3DT.BaselineFrames");
	EventK = TimecourseRepeatReadNumber(kraLines, "Intensity3DT.EventK");
	EventRefractoryFrames = TimecourseRepeatReadNumber(kraLines, "Intensity3DT.EventRefractoryFrames");
	TrendWindowFrames = TimecourseRepeatReadNumber(kraLines, "Intensity3DT.TrendWindowFrames");
	kraBleaches = newArray(BLEACH_OFF, BLEACH_CHAN, BLEACH_SELF);
	BleachMode = TimecourseRepeatReadChoice(kraLines, "Intensity3DT.BleachMode", kraBleaches);
	BleachChannel = TimecourseRepeatReadNumber(kraLines, "Intensity3DT.BleachChannel");
	//The channel that does not respond is a stored channel too, nested: && reads both sides
	if (BleachMode == BLEACH_CHAN) {
		kraHave = 0;
		if (BleachChannel >= 1) {
			if (BleachChannel <= ChannelsDetected) {
				if (BleachChannel == round(BleachChannel)) {
					if (ChannelUsed[BleachChannel - 1] == 1) kraHave = 1;
				}
			}
		}
		if (kraHave == 0) {
			close("*");
			exit("Repeat analysis stopped in Intensity 3D T.\n \n"
				+ "The analysis being repeated corrected for fading with Channel " + d2s(BleachChannel, 0) + ",\n"
				+ "and these selections do not have Channel " + d2s(BleachChannel, 0) + ".\n \n"
				+ "Run Intensity 3D T on its own to choose the correction for this experiment.");
		}
	}
	I4KineticsCatalog();
	kraText = GetStoredParameter(kraLines, "Intensity3DT.Kinetics");
	if (kraText == "") {
		close("*");
		exit("Repeat analysis stopped in Intensity 3D T.\n \n"
			+ "The analysis being repeated lists no kinetic readouts to return.");
	}
	CatTicks = I4KineticsRead(kraText, 0);
	kraCount = ReadoutCount(CatTicks);
	if (kraCount == 0) {
		close("*");
		exit("Repeat analysis stopped in Intensity 3D T.\n \n"
			+ "The analysis being repeated ticked no kinetic readout this program returns.");
	}
}

/* Each kinetic readout ticked by its catalogue name and its three boxes,
 * "Peak_Delta_F_over_F0:1,1,0", joined by ";", as Timecourse.Readouts holds
 * them: Intensity3DT.Kinetics
 */
function I4KineticsRepeatText() {
	ktrOut = "";
	for (ktr = 0; ktr < CatKey.length; ktr++) {
		ktrOne = Array.slice(CatTicks, ktr, ktr + 1);
		ktrOn = ReadoutCount(ktrOne);
		if (ktrOn == 0) continue;
		if (ktrOut != "") ktrOut = ktrOut + ";";
		ktrOut = ktrOut + CatKey[ktr] + ":" + CatTicks[ktr];
	}
	return ktrOut;
}

/* Timecourse's end-of-run notes for its readouts, in its words with the
 * columns' _3D names: the traces the fading correction could not be applied
 * to, the decay fits not believed, unfinished or too fast for the frames, and
 * a clock in frame numbers. A readout is named only when the file has it
 */
function I4KineticNotes() {
	if (BleachFailures > 0) {
		knTraces = " selection channels could not be corrected for fading, and have\n";
		if (BleachFailures == 1) knTraces = " selection channel could not be corrected for fading, and has\n";
		if (MeasureMask != "") knTraces = " traces (a selection's channel, or a part of it in the mask) could not be corrected\nfor fading, and have ";
		AddCompletionNote(d2s(BleachFailures, 0) + knTraces
			+ "Bleach_Corrected_3D 0. Check that column before pooling, and do not pool\n"
			+ "corrected and uncorrected selections.");
	}
	knNoisy = I4Writes("Event_Count") + I4Writes(K_EventRate) + I4Writes(K_Isi) + I4Writes("Mean_Event_Amplitude")
		+ I4Writes("Max_Event_Amplitude") + I4Writes("Duty_Cycle_Fraction") + I4Writes("Signal_to_Noise_Ratio") + I4Writes("Baseline_SD");
	if (ShortBaselines > 0 && knNoisy > 0) {
		knNote = RecordCount(ShortBaselines, "trace has", "traces have");
		knNote = knNote + " a baseline of fewer than " + d2s(TC_MIN_BASELINE_FRAMES, 0) + " frames, too few to measure its noise, so\n"
			+ "Baseline_SD_3D, Signal_to_Noise_Ratio_3D and every spike readout are NaN there.";
		AddCompletionNote(knNote);
	}
	//The decay is fitted on every trace, so its notes are given only when the file holds a readout of it
	knHasOk = I4Writes("Decay_Fit_OK");
	knDecay = knHasOk + I4Writes(K_DecayTau) + I4Writes("Decay_R_Squared") + I4Writes("Plateau_Delta_F_over_F0");
	if (knDecay > 0) {
		if (FitsRejected > 0) {
			knNote = RecordCount(FitsRejected, "decay curve", "decay curves");
			knNote = knNote + " did not fit well enough to trust, so the decay\ntime and plateau are NaN there.";
			if (knHasOk == 1) knNote = knNote + " Decay_Fit_OK_3D is 0 on those rows.";
			AddCompletionNote(knNote);
		}
		if (FitsUnfinished > 0) {
			AddCompletionNote(d2s(FitsUnfinished, 0) + " of them had a half-time longer than the stretch they were\n"
				+ "fitted over, so the plateau would have been an extrapolation.");
		}
		if (FitsTooFast > 0) {
			knNote = RecordCount(FitsTooFast, "decay was", "decays were");
			knNote = knNote + " faster than your frames can time: most of the fall was over\n"
				+ "by the frame after the peak. The fit did not fail, but any fast enough rate fits\n"
				+ "equally well, so the decay time is NaN. Frames closer together are needed to measure it.";
			if (knHasOk == 1) knNote = knNote + " Decay_Fit_OK_3D is 0 on those rows.";
			AddCompletionNote(knNote);
		}
	}
	if (FrameOrderOnly == 1) {
		AddCompletionNote("Reported in frame numbers, not seconds. Every time, rate and area is\n"
			+ "counted in frames, and the column names say so. Do not pool these\n"
			+ ""
			+ "rows with rows measured in seconds.");
	}
}

//Whether the results file has readout iwKey (ColKeys), Total, In or Outside a mask, for a note that would name it: Timecourse's TcWrites with the _3D names
function I4Writes(iwKey) {
	iwName = iwKey + "_3D";
	for (iwp = 0; iwp < 3; iwp++) {
		iwCol = ReadoutColumn(iwName, iwp);
		for (iwk = 0; iwk < ColKeys.length; iwk++) {
			if (ColKeys[iwk] == iwCol) return 1;
		}
	}
	return 0;
}

/* Kinetics' lines in the settings file, Timecourse's (its
 * WriteTimecourseSettings) in its words, keys when ksWhich is 0 and values
 * when 1, in one order: the setup sheet's answers, the kinetics sheet's ticks
 * one line per heading, what the run did without asking, the columns, and the
 * fit counts. No value carries a comma, which CsvText puts in quotes.
 */
function I4KineticSettings(ksWhich) {
	ksKeys = newArray(0);
	ksVals = newArray(0);
	ksFade = "None";
	if (BleachChannel > 0) ksFade = "Channel " + d2s(BleachChannel, 0);
	ksKeys = Array.concat(ksKeys, "Take the baseline from");          ksVals = Array.concat(ksVals, "The first frames of every series");
	ksKeys = Array.concat(ksKeys, "How many frames");                 ksVals = Array.concat(ksVals, "" + RecordCount(BaselineFrames, "frame", "frames"));
	ksKeys = Array.concat(ksKeys, "A spike starts at");               ksVals = Array.concat(ksVals, d2s(EventK, 2) + " x the baseline noise above F0");
	ksKeys = Array.concat(ksKeys, "Ignore a new spike within");       ksVals = Array.concat(ksVals, "" + RecordCount(EventRefractoryFrames, "frame", "frames") + " of the last");
	ksKeys = Array.concat(ksKeys, "Average the start and end over");  ksVals = Array.concat(ksVals, "" + RecordCount(TrendWindowFrames, "frame", "frames"));
	ksKeys = Array.concat(ksKeys, "Correct for fading by");           ksVals = Array.concat(ksVals, BleachMode);
	ksKeys = Array.concat(ksKeys, "Channel that does not respond");   ksVals = Array.concat(ksVals, ksFade);
	//Each heading's readouts ticked with their parts, "Biggest response reached (Total / In mask)"
	ksParts = newArray("Total", "In mask", "Outside mask");
	ksHead = "";
	ksTick = "";
	for (kc = 0; kc <= CatKey.length; kc++) {
		ksNew = 0;
		if (kc == CatKey.length) ksNew = 1;
		else if (CatHead[kc] != "") ksNew = 1;
		if (ksNew == 1) {
			if (ksHead != "") {
				if (ksTick == "") ksTick = "None";
				ksKeys = Array.concat(ksKeys, ksHead);              ksVals = Array.concat(ksVals, ksTick);
			}
			if (kc == CatKey.length) break;
			ksHead = replace(CatHead[kc], ", ", " ");
			ksTick = "";
		}
		ksOn = "";
		for (kcp = 0; kcp < 3; kcp++) {
			ksIs = ReadoutPart(CatTicks[kc], kcp);
			if (ksIs == 1) {
				if (ksOn != "") ksOn = ksOn + " / ";
				ksOn = ksOn + ksParts[kcp];
			}
		}
		if (ksOn != "") {
			ksName = replace(CatLabel[kc], ", ", " ");
			if (ksTick != "") ksTick = ksTick + "; ";
			ksTick = ksTick + ksName + " (" + ksOn + ")";
		}
	}
	ksCols = "";
	for (kw = 0; kw < ColKeys.length; kw++) {
		if (ksCols != "") ksCols = ksCols + " ";
		ksCols = ksCols + ColKeys[kw];
	}
	ksKeys = Array.concat(ksKeys, "Spikes counted over (fixed)");     ksVals = Array.concat(ksVals, "The whole recording");
	ksKeys = Array.concat(ksKeys, "Lowest R squared a fit may have (fixed)"); ksVals = Array.concat(ksVals, d2s(FIT_MIN_R2, 3));
	ksKeys = Array.concat(ksKeys, "Traces the fading correction could not be applied to (a selection's channel or a part of it in a mask)"); ksVals = Array.concat(ksVals, d2s(BleachFailures, 0));
	ksKeys = Array.concat(ksKeys, "Response columns measured on");    ksVals = Array.concat(ksVals, "The fading-corrected trace as delta F over F0");
	ksKeys = Array.concat(ksKeys, "Spike columns measured on");       ksVals = Array.concat(ksVals, "The fading-corrected trace with sizes as delta F over F0");
	ksKeys = Array.concat(ksKeys, "Drift columns measured on");       ksVals = Array.concat(ksVals, "The UNCORRECTED trace in raw brightness");
	ksKeys = Array.concat(ksKeys, "Signal-quality columns measured on"); ksVals = Array.concat(ksVals, "The fading-corrected trace in raw brightness");
	ksKeys = Array.concat(ksKeys, "Decay time is");                   ksVals = Array.concat(ksVals, "A time constant (tau) - multiply by 0.693 for a half-time");
	ksKeys = Array.concat(ksKeys, "Area under the curve is");         ksVals = Array.concat(ksVals, "Delta F over F0 x " + ClockUnit);
	ksKeys = Array.concat(ksKeys, "Fading fitted against");           ksVals = Array.concat(ksVals, "Each frame's time. Every frame's z stack has the same planes, so the light the sample has had grows evenly from frame to frame. Fading from plane to plane within a frame is averaged into its mean");
	ksKeys = Array.concat(ksKeys, "Kinetic columns written");         ksVals = Array.concat(ksVals, ksCols);
	ksKeys = Array.concat(ksKeys, "Decay fits rejected");             ksVals = Array.concat(ksVals, d2s(FitsRejected, 0));
	ksKeys = Array.concat(ksKeys, "Of them, half-time longer than the stretch fitted"); ksVals = Array.concat(ksVals, d2s(FitsUnfinished, 0));
	ksKeys = Array.concat(ksKeys, "Decays faster than the frames resolve"); ksVals = Array.concat(ksVals, d2s(FitsTooFast, 0));
	ksKeys = Array.concat(ksKeys, "A decay is too fast for the frame rate when (fixed)"); ksVals = Array.concat(ksVals, "less than " + d2s(FIT_MIN_RESOLVED * 100, 0) + "% of it is left at the frame after its peak. Its decay time is NaN. The fit did not fail");
	if (ksWhich == 0) return ksKeys;
	return ksVals;
}

/* Kinetics' answers for the Measurement record, in the sheets' order and
 * Timecourse's record words: how many frames, the spike threshold, the ignore
 * window, the start and end window, the fading correction, its channel ("" but
 * under Use a channel that does not respond), and each kinetic readout ticked
 * by its label up to its explanation, its parts in brackets only in a mask
 */
function I4KineticRecord() {
	krcOut = newArray(7);
	krcPlaces = ShownPlaces(BaselineFrames, 0);
	krcOut[0] = d2s(BaselineFrames, krcPlaces) + " frames";
	krcPlaces = ShownPlaces(EventK, 1);
	krcOut[1] = d2s(EventK, krcPlaces) + " x noise";
	krcPlaces = ShownPlaces(EventRefractoryFrames, 0);
	krcOut[2] = d2s(EventRefractoryFrames, krcPlaces) + " frames";
	krcPlaces = ShownPlaces(TrendWindowFrames, 0);
	krcOut[3] = d2s(TrendWindowFrames, krcPlaces) + " frames";
	krcOut[4] = BleachMode;
	krcOut[5] = "";
	if (BleachMode == BLEACH_CHAN) krcOut[5] = "Channel " + d2s(BleachChannel, 0);
	krcParts = newArray("Total", "In mask", "Outside mask");
	krcReads = "";
	for (krc = 0; krc < CatKey.length; krc++) {
		krcOn = "";
		for (krp = 0; krp < 3; krp++) {
			krcIs = ReadoutPart(CatTicks[krc], krp);
			if (krcIs == 1) {
				if (krcOn != "") krcOn = krcOn + " / ";
				krcOn = krcOn + krcParts[krp];
			}
		}
		if (krcOn == "") continue;
		krcName = CatLabel[krc];
		krcCut = indexOf(krcName, " - ");
		if (krcCut > 0) krcName = substring(krcName, 0, krcCut);
		krcCut = indexOf(krcName, " " + fromCharCode(40));
		if (krcCut > 0) krcName = substring(krcName, 0, krcCut);
		krcName = replace(krcName, ", ", " ");
		if (MeasureMask != "") krcName = krcName + " (" + krcOn + ")";
		if (krcReads != "") krcReads = krcReads + "; ";
		krcReads = krcReads + krcName;
	}
	krcOut[6] = krcReads;
	return krcOut;
}

/* A sheet row's spec, nrSpec, greyed until the option row nrKey is picked,
 * its sentence nrText while greyed
 */
function I4NeedsRow(nrSpec, nrKey, nrText) {
	//The row's closing brace by its code, so the macro's own braces stay balanced
	nrClose = " " + fromCharCode(125);
	nrEnd = lastIndexOf(nrSpec, nrClose);
	nrOut = substring(nrSpec, 0, nrEnd) + ", needs: " + EndOfRunQuote(nrKey) + ", needsText: " + EndOfRunQuote(nrText) + substring(nrSpec, nrEnd);
	return nrOut;
}

//Every place swOld stands in swText made swNew, read as written: replace() reads a pattern
function I4SwapAll(swText, swOld, swNew) {
	swOut = "";
	swRest = swText;
	swAt = indexOf(swRest, swOld);
	while (swAt >= 0) {
		swOut = swOut + substring(swRest, 0, swAt) + swNew;
		swRest = substring(swRest, swAt + lengthOf(swOld));
		swAt = indexOf(swRest, swOld);
	}
	swOut = swOut + swRest;
	return swOut;
}

/* I3HasBackground: 1 when the first selection's background reads on every
 * channel it carries on every frame, so the sheet offers to take it off, as
 * Intensity 3D decides from its first selection. With its z stack field
 * background stamped (FluoroMAP.Background.Stack.Method), every frame's value
 * of every channel read off the stamp; cut before it, frame 1's reading on
 * the column (Read3DBackground). Opened hidden and closed; batch mode is
 * restored as it was.
 */
function I4SurveyBackground() {
	I3HasBackground = 1;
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
			if (sbVals.length != sbT) I3HasBackground = 0;
			for (sbt = 0; sbt < sbVals.length; sbt++) {
				sbV = parseFloat(sbVals[sbt]);
				if (isNaN(sbV)) I3HasBackground = 0;
			}
		}
	} else {
		rename("Series Image");
		sbId = getImageID();
		sbOk = FrameAs3D(sbId, 1);
		if (sbOk == 0) I3HasBackground = 0;
		if (sbOk == 1) {
			Read3DBackground();
			for (sb = 0; sb < ChannelsDetected; sb++) {
				if (ChannelUsed[sb] != 1) continue;
				if (isNaN(BgSub3D[sb])) I3HasBackground = 0;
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

/* THE SELECTION ON SCREEN while the sheet is answered, and what the run will
 * take: selection rfIndex opened hidden (timed, RefOpenMs), its middle frame
 * cut out as "Original Image" (FrameAs3D) and the series closed, so the sheet
 * holds one frame and not the series. One frame's work on one channel timed
 * on it (RefFrameMs: the outline through every plane laid out flat, the
 * channel laid out flat, the statistics), for the time the sheet says. Then
 * the frame shown as Intensity 3D shows a column (ShowColumnReference).
 */
function I4Reference(rfIndex) {
	close("*");
	CleanName = NameList[rfIndex];
	rfT0 = getTime();
	open(PathList[rfIndex]);
	RefOpenMs = getTime() - rfT0;
	RefIndex = rfIndex;
	rename("Series Image");
	rfId = getImageID();
	getDimensions(rfW, rfH, rfC, rfZ, rfT);
	BuildTimecourseChannelPositions(rfC);
	rfMid = round((rfT + 1) / 2);
	rfOk = FrameAs3D(rfId, rfMid);
	selectImage(rfId);
	close();
	if (rfOk == 0) exit("This selection's frames cannot be cut out:\n" + CleanName);
	rfT1 = getTime();
	I3Regions(1);
	selectImage("Original Image");
	run("Select None");
	if (rfC > 1) run("Duplicate...", "title=[I4 Time Channel] duplicate channels=1");
	else run("Duplicate...", "title=[I4 Time Channel] duplicate");
	run("Remove Overlay");
	I3Montage("I4 Time Channel", "I4 Time Flat");
	rfHas = I3CopyRegion("I3Part0", 255, 255);
	if (rfHas == 1) rfGot = I3PasteValues("I4 Time Flat");
	RefFrameMs = getTime() - rfT1;
	close("I4 Time Channel");
	close("I4 Time Flat");
	close("I3Region0");
	close("I3Part0");
	ShowColumnReference();
}

/* What the run will take, in words for the sheet: the memory the largest
 * selection needs of what ImageJ can use (Memory4DText), the selections left
 * out as too large, and the time, about so many minutes for each channel
 * chosen: every selection's opening at the reference selection's rate (bytes
 * a millisecond, RefOpenMs) and every frame's work at the reference frame's
 * (voxels a millisecond, RefFrameMs), each scaled by the selection's size.
 * An estimate, said as one.
 */
function I4NeedsText() {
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
	inTime = "Measuring takes under a minute for each channel chosen";
	if (inMin >= 1) inTime = "Measuring takes about " + d2s(round(inMin + 0.4999), 0) + " min for each channel chosen";
	inOut = inOut + "\n" + inTime;
	return inOut;
}


// =====================================================================
//                              Dialog
// =====================================================================

/* THE SHEET, one window, top to bottom: the Output row (the block's
 * OutputRow: Population, Per object in a mask of several objects
 * (I3OffersObjects), or Time traces); a button per channel the series
 * carry, every one off, pressing one showing it on the frame beside the sheet;
 * Summaries or Kinetics, two option cards, Summaries picked; the five
 * readouts, three boxes each (ReadoutRows), the mask boxes greyed without a
 * mask; the background set in under the three readouts it changes (Intensity
 * 3D's I3BackgroundRow), live under Kinetics too; Timing, Timecourse's clock
 * and frame interval; Over time, the block's eight summaries (OverTimeRows),
 * Mean and Slope open; then Kinetics' settings, Timecourse's setup rows in its
 * words with its defaults (no baseline mode row: Timecourse's one choice for a
 * series acquired as one file). The readouts and summaries are greyed under
 * Kinetics and its settings under Summaries. Above them, what the run needs in
 * memory and time (I4NeedsText). Settings Repeat analysis applied open it on
 * their answers (Intensity3DTAppliedDefaults), with AppliedLine as its banner.
 * Under Summaries no readout or no summary, under Kinetics a number below
 * Timecourse's floor or fading corrected by no channel, and a frame interval
 * that is not a number above 0, show the sheet again with its red line; a
 * harness's answer refused stops the run (Intensity3DTSetupScripted), and one
 * with no pick= is Summaries.
 */
function SetupDialog() {
	sdChans = 0;
	for (sd = 0; sd < ChannelsDetected; sd++) {
		if (ChannelUsed[sd] == 1) sdChans++;
	}
	if (sdChans == 0) {
		close("*");
		exit("No channels were found in the selections.");
	}

	sdOn = newArray(ChannelsDetected);
	sdBg = 1;
	sdTicks = Array.concat(newArray(0), ReadOn);
	if (MeasureMask != "") sdTicks = Array.concat(newArray(0), ReadOnMask);
	sdOutput = "population";
	//Per object beside Population and Time traces in a mask of several objects (Intensity 3D's rule)
	sdObjects = I3OffersObjects();
	sdOver = "";
	sdClockModes = newArray(CLOCK_SECONDS, CLOCK_FRAMES);
	sdIxClock = 0;
	sdIntervalStart = MetaFrameIntervalS;
	if (sdIntervalStart <= 0) sdIntervalStart = 1;
	sdIntervalPlaces = 4;
	//A recorded interval under 0.01 s shows every decimal it needs: 0.00125 at four reads 0.0013, 4% off
	if (sdIntervalStart < 0.01) sdIntervalPlaces = ShownPlaces(sdIntervalStart, 4);
	//Summaries or Kinetics, and Kinetics' settings at Timecourse's defaults
	sdPick = "summaries";
	sdBasePlaces = 0;
	sdBaseStart = BaselineFrames;
	sdEventPlaces = 1;
	sdEventStart = EventK;
	sdRefractoryPlaces = 0;
	sdRefractoryStart = EventRefractoryFrames;
	sdTrendPlaces = 0;
	sdTrendStart = TrendWindowFrames;
	sdBleachModes = newArray(BLEACH_OFF, BLEACH_CHAN, BLEACH_SELF);
	sdIxBleach = 0;
	sdFadeOn = newArray(ChannelsDetected);
	if (AppliedOn == 1) {
		sdOn = AppliedTicks;
		sdBg = AppliedBackground;
		if (AppliedReads.length == ReadCol.length) sdTicks = AppliedReads;
		if (AppliedOutput != "") sdOutput = AppliedOutput;
		if (AppliedOverTime != "") sdOver = AppliedOverTime;
		if (AppliedClock != "") sdIxClock = TcSheetIndexOf(sdClockModes, AppliedClock);
		//Used only where these series record none
		if (MetaFrameIntervalS <= 0 && AppliedIntervalS > 0) {
			sdIntervalStart = AppliedIntervalS;
			sdIntervalPlaces = ShownPlaces(sdIntervalStart, 4);
		}
		if (AppliedOverMode == OVER_KINETICS) sdPick = "kinetics";
		if (AppliedBaseFrames >= 1) {
			sdBaseStart = AppliedBaseFrames;
			sdBasePlaces = ShownPlaces(sdBaseStart, 0);
		}
		if (AppliedEventK > 0) {
			sdEventStart = AppliedEventK;
			sdEventPlaces = ShownPlaces(sdEventStart, 1);
		}
		if (AppliedRefractory >= 1) {
			sdRefractoryStart = AppliedRefractory;
			sdRefractoryPlaces = ShownPlaces(sdRefractoryStart, 0);
		}
		if (AppliedTrend >= 1) {
			sdTrendStart = AppliedTrend;
			sdTrendPlaces = ShownPlaces(sdTrendStart, 0);
		}
		if (AppliedBleachMode != "") sdIxBleach = TcSheetIndexOf(sdBleachModes, AppliedBleachMode);
		if (AppliedBleachChannel >= 1) sdFadeOn[AppliedBleachChannel - 1] = 1;
	}
	sdTxBase = d2s(sdBaseStart, sdBasePlaces);
	sdTxEventK = d2s(sdEventStart, sdEventPlaces);
	sdTxRefractory = d2s(sdRefractoryStart, sdRefractoryPlaces);
	sdTxTrend = d2s(sdTrendStart, sdTrendPlaces);
	sdFadeTexts = newArray("Late frames are dimmer from the imaging alone, and more so in the condition imaged longer. Nothing is corrected",
		"Divides by the fading of the channel chosen below, one that does not respond, measured in the same selection on every frame. This is the best measure of fading",
		"Fits each trace on its own and corrects only traces that mostly fall. Bleach_Corrected_3D says which");
	sdNeedS = "Used only by Summaries";
	sdNeedK = "Used only by Kinetics";
	sdTxInterval = d2s(sdIntervalStart, sdIntervalPlaces);
	sdIntervalLine = "Your files have no frame interval, so this starts at 1";
	if (MetaFrameIntervalS > 0) {
		//At four decimals an interval of 0.00125 s would read 0.0013
		fsPlaces = 4;
		if (MetaFrameIntervalS < 0.01) fsPlaces = ShownPlaces(MetaFrameIntervalS, 4);
		sdIntervalLine = "Your files state " + d2s(MetaFrameIntervalS, fsPlaces) + " s between frames. Change it if that is wrong";
	}
	sdRef = 0;
	if (isOpen("Original Image")) {
		selectImage("Original Image");
		sdRef = getImageID();
	}
	sdNote = "The intensity through every plane of each selection on every frame, on each channel "
		+ "chosen\nEach readout is measured on every frame inside the same outline, and each summary ticked under Over time becomes a column\nKinetics "
		+ "gives Timecourse's readouts instead, from the mean intensity on every frame, chosen in the next window";
	if (MeasureMask != "") sdNote = sdNote + "\nIn mask and Outside mask measure inside and outside " + MeasureMask + " on each frame";
	if (MergedSelections > 0) {
		sdNote = sdNote + "\nSeries merged from separate files have no frame interval, so they are skipped (" + d2s(MergedSeriesCount, 0) + " of these " + d2s(MergedSeriesCount + NativeSeriesCount, 0)
			+ ")";
	}
	sdNeeds = I4NeedsText();
	sdNote = sdNote + "\n" + sdNeeds;
	sdSlopeWords = "Slope is per minute, or per frame in Frame numbers only";
	sdRefuse = "";
	sdDone = 0;
	while (sdDone == 0) {
		sdRows = OutputRow(sdObjects, 1, 0, sdOutput);
		sdRow = ChannelSheetRow("channels", "Measure these channels",
			"Each channel chosen gives one row per selection, so a ratio of two channels needs both. Pressing one shows it on the selection",
			1, sdOn, sdRef, "Choose a channel to measure first");
		sdRows = sdRows + ", " + sdRow;
		/* SUMMARIES OR KINETICS, two option cards: the five readouts and the
		 * summaries over time greyed under Kinetics, Kinetics' settings under
		 * Summaries. The background is read by both (I4NeedsRow, I4SwapAll)
		 */
		sdRows = sdRows + ", { key: 'way', kind: 'section', head: 'Measure over time by' }";
		sdRows = sdRows + ", { key: 'summaries', kind: 'option', head: 'Summaries', text: "
			+ EndOfRunQuote("Measures each readout below on every frame, then summarizes it over time. Each summary ticked under Over time becomes a column") + " }";
		sdRows = sdRows + ", { key: 'kinetics', kind: 'option', head: 'Kinetics', text: "
			+ EndOfRunQuote("Timecourse's readouts, from the mean intensity on every frame: F0, the peak and its timing, the decay, spikes, drift and fading. You choose them in the next window") + " }";
		sdRow = ReadoutRows(ReadLabel, ReadHead, ReadText, sdTicks);
		sdNeedsText = "kind: 'ticks', needs: 'summaries', needsText: " + EndOfRunQuote(sdNeedS) + ", head:";
		sdRow = I4SwapAll(sdRow, "kind: 'ticks', head:", sdNeedsText);
		sdRows = sdRows + ", " + sdRow;
		//The background, set in under the readouts it changes (Intensity 3D's row), and read by Kinetics
		sdRow = I3BackgroundRow(sdBg);
		sdRow = I4SwapAll(sdRow, "needs: 'r0|r2|r3'", "needs: 'r0|r2|r3|kinetics'");
		if (sdRow != "") sdRows = sdRows + ", " + sdRow;
		//Timecourse's clock: what a slope is per, and the interval the seconds come from
		sdRows = sdRows + ", { key: 'timing', kind: 'section', head: 'Timing' }";
		sdRow = TcSheetButtonsRow("clock", "Report times and rates in", sdClockModes, sdIxClock,
			"Each slope is per minute, using each frame's time from the interval below",
			"Each slope is per frame, and its column name says so. Choose this when the speed of the change does not matter, not to avoid typing the interval", "");
		sdRows = sdRows + ", " + sdRow;
		sdRow = TcSheetNumberRow("interval", "Time between frames", sdTxInterval, "s", sdIntervalLine);
		sdRows = sdRows + ", " + sdRow;
		//The summaries, under the clock that names their slope
		sdRow = OverTimeRows(sdOver, sdIxClock);
		sdRow = replace(sdRow, "Slope is per minute", sdSlopeWords);
		sdRow = replace(sdRow, "Slope is per frame", sdSlopeWords);
		sdRow = I4SwapAll(sdRow, "kind: 'ticks', head:", sdNeedsText);
		sdRows = sdRows + ", " + sdRow;
		//Kinetics' settings, Timecourse's rows in its words, live only with Kinetics picked
		sdRows = sdRows + ", { key: 'kbaseline', kind: 'section', head: 'Kinetics - baseline, where F0 comes from' }";
		sdRow = TcSheetNumberRow("baseframes", "How many frames", sdTxBase, "frames",
			"The first frames of every series. F0 is their average, and their scatter is the noise that spikes are measured against");
		sdRow = I4NeedsRow(sdRow, "kinetics", sdNeedK);
		sdRows = sdRows + ", " + sdRow;
		sdRows = sdRows + ", { key: 'kspikes', kind: 'section', head: 'Kinetics - counting spikes, and measuring overall drift' }";
		sdRow = TcSheetNumberRow("eventk", "A spike starts at", sdTxEventK, "x noise",
			"Times the baseline noise, above F0. Kept in the settings file with the count");
		sdRow = I4NeedsRow(sdRow, "kinetics", sdNeedK);
		sdRows = sdRows + ", " + sdRow;
		sdRow = TcSheetNumberRow("refractory", "Ignore a new spike within", sdTxRefractory, "frames",
			"Frames after a spike starts, so one broad spike counts once");
		sdRow = I4NeedsRow(sdRow, "kinetics", sdNeedK);
		sdRows = sdRows + ", " + sdRow;
		sdRow = TcSheetNumberRow("trend", "Average the start and end over", sdTxTrend, "frames",
			"Frames averaged at each end. A single frame would be too noisy");
		sdRow = I4NeedsRow(sdRow, "kinetics", sdNeedK);
		sdRows = sdRows + ", " + sdRow;
		sdRows = sdRows + ", { key: 'kfading', kind: 'section', head: 'Kinetics - fading caused by the imaging itself (photobleaching)' }";
		sdRow = TcSheetListRow("fade", "Correct for fading by", sdBleachModes, sdIxBleach, sdFadeTexts, "");
		sdRow = I4NeedsRow(sdRow, "kinetics", sdNeedK);
		sdRows = sdRows + ", " + sdRow;
		sdRow = ChannelSheetRow("fadechannel", "Channel that does not respond",
			"Used only by Use a channel that does not respond", 0, sdFadeOn, 0, "");
		sdRow = I4NeedsRow(sdRow, "kinetics", sdNeedK);
		sdRows = sdRows + ", " + sdRow;
		sdSpec = "{ title: 'Intensity 3D T', note: " + EndOfRunQuote(sdNote)
			+ ", banner: " + EndOfRunQuote(AppliedLine)
			+ ", refuse: " + EndOfRunQuote(sdRefuse)
			+ ", pick: " + EndOfRunQuote(sdPick)
			+ ", rows: [" + sdRows + "], buttons: [ { label: 'Measure', check: true } ]";
		sdPlace = SheetPlace();
		sdSpec = sdSpec + sdPlace + " }";
		sdOut = SheetAsk("OptionsSheet.show(" + sdSpec + ")", Intensity3DTSetupScripted);
		sdLines = split(sdOut, "\n");

		//Read back as answered, so a sheet shown again shows what was there
		OutputKind = OutputChoice(sdLines, sdObjects, 1, 0);
		sdOutput = OutputKind;
		MeasureThis = ChannelRowTicks(sdLines, "channels");
		sdOn = MeasureThis;
		ActiveChannels = 0;
		for (sd = 0; sd < ChannelsDetected; sd++) {
			if (MeasureThis[sd] == 1) ActiveChannels++;
		}
		I3BackgroundRead(sdLines);
		sdBg = I3Subtract;
		ReadTicks = ReadoutTicks(sdLines, ReadCol.length);
		sdTicks = ReadTicks;
		OverTimeTick = OverTimeTicks(sdLines);
		sdOver = OverTimeTick;
		sdIxClock = TcSheetIndexRead(sdLines, "clock", sdClockModes.length, sdIxClock);
		sdTxInterval = GetStoredParameter(sdLines, "interval");
		//The card picked: Summaries unless Kinetics, an answer with no pick= included
		sdPickAnswer = GetStoredParameter(sdLines, "pick");
		OverMode = OVER_SUMMARIES;
		sdPick = "summaries";
		if (sdPickAnswer == "kinetics") {
			OverMode = OVER_KINETICS;
			sdPick = "kinetics";
		}
		sdTxBase = GetStoredParameter(sdLines, "baseframes");
		sdTxEventK = GetStoredParameter(sdLines, "eventk");
		sdTxRefractory = GetStoredParameter(sdLines, "refractory");
		sdTxTrend = GetStoredParameter(sdLines, "trend");
		sdIxBleach = TcSheetIndexRead(sdLines, "fade", sdBleachModes.length, sdIxBleach);
		sdFadePick = ChannelRowPick(sdLines, "fadechannel");
		sdFadeOn = newArray(ChannelsDetected);
		if (sdFadePick >= 1) sdFadeOn[sdFadePick - 1] = 1;

		/* Under Summaries no readout and no summary is always included: none
		 * ticked shows the sheet again. Under Kinetics each of its numbers
		 * against Timecourse's floor, the first one refused named, and the
		 * channel that does not respond one these series carry
		 */
		sdRefuse = "";
		if (OverMode == OVER_SUMMARIES) {
			sdCount = ReadoutCount(ReadTicks);
			if (sdCount == 0) sdRefuse = "Tick a readout to measure first";
			if (sdRefuse == "") {
				sdOverN = OverTimeCount(OverTimeTick);
				if (sdOverN == 0) sdRefuse = "Tick a summary under Over time first";
			}
		}
		sdV = parseFloat(sdTxInterval);
		if (sdRefuse == "") {
			if (isNaN(sdV) || sdV <= 0) sdRefuse = "Time between frames must be a number above 0";
		}
		FrameIntervalS = sdV;
		if (OverMode == OVER_KINETICS) {
			sdV = parseFloat(sdTxBase);
			if (sdRefuse == "") {
				if (isNaN(sdV) || sdV < 1 || sdV != floor(sdV)) sdRefuse = "How many frames must be a whole number, 1 or more";
			}
			BaselineFrames = sdV;
			sdV = parseFloat(sdTxEventK);
			if (sdRefuse == "") {
				if (isNaN(sdV) || sdV <= 0) sdRefuse = "A spike starts at must be a number above 0";
			}
			EventK = sdV;
			sdV = parseFloat(sdTxRefractory);
			if (sdRefuse == "") {
				if (isNaN(sdV) || sdV < 1 || sdV != floor(sdV)) sdRefuse = "Ignore a new spike within must be a whole number, 1 or more";
			}
			EventRefractoryFrames = sdV;
			sdV = parseFloat(sdTxTrend);
			if (sdRefuse == "") {
				if (isNaN(sdV) || sdV < 1 || sdV != floor(sdV)) sdRefuse = "Average the start and end over must be a whole number, 1 or more";
			}
			TrendWindowFrames = sdV;
			BleachMode = sdBleachModes[sdIxBleach];
			BleachChannel = 0;
			if (BleachMode == BLEACH_CHAN) BleachChannel = sdFadePick;
			if (sdRefuse == "") {
				if (BleachMode == BLEACH_CHAN) {
					if (BleachChannel < 1) sdRefuse = "Choose the channel that does not respond first";
				}
			}
		}
		if (sdRefuse == "") {
			if (ActiveChannels == 0) sdRefuse = "Choose a channel to measure first";
		}
		if (sdRefuse == "") sdDone = 1;
		else {
			if (Intensity3DTSetupScripted != "") {
				close("*");
				exit("Intensity 3D T stopped: " + sdRefuse);
			}
		}
	}
	ClockMode = sdClockModes[sdIxClock];
}

/* The clock and the columns, settled once whichever way the sheet was answered
 * (SetupDialog, or a repeat, Intensity3DTRepeatApply): frame order or seconds,
 * the rate a slope is multiplied to (60 for per minute, 1 for per frame),
 * where the interval came from, and the columns (BuildColumnKeys, or under
 * Kinetics I4KineticsSettle). A repeat takes the interval these series record
 * (RepeatFrameInterval).
 */
function Intensity3DTSettle() {
	FrameOrderOnly = 0;
	if (ClockMode == CLOCK_FRAMES) FrameOrderOnly = 1;
	if (isNaN(FrameIntervalS)) FrameIntervalS = 1;
	if (FrameIntervalS <= 0) FrameIntervalS = 1;
	//A repeat is measured at the interval these series record
	if (RepeatRun == 1) {
		if (FrameOrderOnly == 0) FrameIntervalS = RepeatFrameInterval(FrameIntervalS, 1);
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
	if (OverMode == OVER_KINETICS) I4KineticsSettle();
	else BuildColumnKeys();
}

/* THE READOUTS, Intensity 3D's five in its order, each measured on every
 * frame: the order is the sheet's and the columns', and MeasureFrame,
 * BuildColumnKeys and I3BackgroundRow (its needs on r0, r2 and r3) take each
 * readout by its place. ReadOn is how the boxes open with no mask, ReadOnMask
 * with one: Mean intensity's Total, and with a mask its three boxes and the
 * volume's In mask and Outside mask. The volume's Total opens unticked: the
 * fixed column's volume is the same on every frame and always written as
 * Selection_Volume_um3_3D. Each descriptor is the column, then what it means,
 * then how it is measured, with no closing period.
 */
function BuildIntensity3DTReadouts() {
	birCube = "um" + fromCharCode(179);
	ReadCol = newArray("Mean_Intensity_3D", "Selection_Volume_um3_3D", "Median_Intensity_3D", "Summed_Intensity_3D", "Intensity_SD_3D");
	//Each readout's column in the per-object file, Intensity 3D's: the volume is the object's own
	ObjCol = newArray("Mean_Intensity_3D", "Object_Volume_um3_3D", "Median_Intensity_3D", "Summed_Intensity_3D", "Intensity_SD_3D");
	ReadLabel = newArray("Mean intensity", "Selection volume (" + birCube + ")", "Median intensity", "Summed intensity",
		"Intensity standard deviation");
	ReadHead = newArray("Readouts", "", "", "", "");
	ReadText = newArray(
		"Mean_Intensity_3D: How bright the region is on average, through every plane. The mean voxel value, on each frame",
		"Selection_Volume_um3_3D: How big the region is, in cubic microns. Its voxels counted times a voxel's volume, on each frame. For the whole selection it is the same on every frame and always saved, so its Total is only a check. In mask and Outside mask change with the mask",
		"Median_Intensity_3D: How bright the region typically is, less swayed by a few bright voxels. The middle voxel value, on each frame",
		"Summed_Intensity_3D: How much signal the region holds. Every voxel value added up, on each frame, so it grows with volume",
		"Intensity_SD_3D: How uneven the brightness is. The standard deviation of the voxel values, on each frame");
	ReadOn = newArray("1,0,0", "0,0,0", "0,0,0", "0,0,0", "0,0,0");
	ReadOnMask = newArray("1,1,1", "0,1,1", "0,0,0", "0,0,0", "0,0,0");
	ReadTicks = Array.concat(newArray(0), ReadOn);
}


// =====================================================================
//                        Settings and record
// =====================================================================

/* What this run was set to, for a person reading the results later, in the
 * sheet's words and order, then what the run did without asking, then the
 * counts: every selection skipped, by why, what memory and time it took. No
 * value carries a comma, which the settings file's CsvText puts in quotes.
 *
 *
 * THE MEASUREMENT RECORD KEEPS ITS OWN ARRAYS (guidelines, The Measurement
 * record), built from the same values and passed to WriteMeasurementEntry
 * with the repeat settings: only what the operator set, under the sheet's
 * labels and in its order, a row not shown or not used passed as "" so no
 * line is written, then the selections measured and each skip that is not 0.
 * The CSV keeps the rest.
 */
function WriteIntensity3DTSettings() {
	wiTime = TimeStamp();
	wiTime = TimeShown(wiTime);
	wiChans = "";
	for (wi = 0; wi < ChannelsDetected; wi++) {
		if (MeasureThis[wi] != 1) continue;
		if (wiChans != "") wiChans = wiChans + "; ";
		wiChans = wiChans + "Channel " + d2s(wi + 1, 0);
	}
	wiSource = SelectionsSetting();
	wiMask = MaskSetting();
	wiOut = OutputSetting(OutputKind);
	wiOver = OverTimeSetting(OverTimeTick);
	wiSec = d2s(FrameIntervalS, 4) + " s";
	if (IntervalUnknownUnit != "") wiSec = wiSec + " (a series' time unit " + IntervalUnknownUnit + " was not recognized and was read as seconds)";
	wiBg = "No";
	if (I3Subtract == 1) wiBg = "Yes - each frame's field background of the selection's z stack, as Segmentation recorded it, was subtracted from the measured values and not from the voxels. It is the most common value outside all the outlines in the field and a 4 um margin around them, over every plane of that frame. For a selection saved before Segmentation recorded it, the most common value outside its own outline, over every plane of each frame, was subtracted instead";
	if (I3HasBackground != 1) wiBg = "No - the first selection's background could not be read on every channel and frame";
	wiReads = "";
	wiParts = newArray("Total", "In mask", "Outside mask");
	wiCube = "um" + fromCharCode(179);
	for (wr = 0; wr < ReadCol.length; wr++) {
		wrOn = "";
		for (wrp = 0; wrp < 3; wrp++) {
			wrIs = ReadoutPart(ReadTicks[wr], wrp);
			if (wrIs == 1) {
				if (wrOn != "") wrOn = wrOn + " / ";
				wrOn = wrOn + wiParts[wrp];
			}
		}
		if (wrOn == "") continue;
		wrWord = ReadLabel[wr];
		wrWord = replace(wrWord, wiCube, "um^3");
		if (wiReads != "") wiReads = wiReads + "; ";
		wiReads = wiReads + wrWord + " (" + wrOn + ")";
	}
	wiOther = CellsSkipped - NoMask - IntervalSkipped;
	wiDrift = DriftSetting(DriftRegistered, DriftPartly, DriftUnmeasured, DriftOff, DriftNone);
	if (wiDrift == "") wiDrift = "No series measured";
	wiMemory = Memory4DText();
	wiPass = d2s(PassMs / 1000, 1) + " s";
	wiPerFrame = "No frame measured";
	if (FramesMeasured > 0) wiPerFrame = d2s(PassMs / 1000 / FramesMeasured, 3) + " s";
	wiPerSel = "No selection measured";
	if (CellsMeasured > 0) wiPerSel = d2s(PassMs / 1000 / CellsMeasured, 2) + " s";
	wiEach = "Each readout is measured on every frame, over that frame's voxels inside the outline. Each summary uses the frames with a value. A frame where a region has no voxels has volume 0 and no other values, so it is left out of their summaries. Slope is by least squares against each frame's time, per minute, or per frame in frame numbers";
	if (OverMode == OVER_KINETICS) {
		wiReads = "Not used by Kinetics";
		wiOver = "Kinetics";
		wiEach = "Kinetics: each channel's trace is the mean of the selection's voxels through every plane on each frame, minus that frame's background when it is subtracted. The trace is measured as Timecourse measures one. With a mask, each part has its own trace, and a frame where the part has no voxels is left out of its readouts";
	}

	wiKeys = newArray(
		"Measured in mask",
		"Output",
		"Measure these channels",
		"Readouts",
		"Subtract background",
		"Report times and rates in",
		"Time between frames",
		"Time between frames came from",
		"Over time",
		"Region measured (Measurement 1)",
		"Each readout over time",
		"In mask and Outside mask",
		"Voxel statistics",
		"Volume units",
		"Selections",
		"Voxel size",
		"Selections at another voxel size",
		"Frames registered",
		"Memory",
		"Selections found",
		"Selections measured",
		"Selections skipped - too large for memory",
		"Selections skipped - file not readable",
		"Selections skipped - not a series this program reads",
		"Selections skipped - no mask",
		"Selections skipped - different frame interval",
		"Selections skipped - merged from separate files",
		"Selections skipped - no background",
		"Selections that used the background of their own box",
		"Frames measured",
		"Rows written",
		"Time measuring",
		"Time per frame",
		"Time per selection");
	wiVals = newArray(
		wiMask,
		wiOut,
		wiChans,
		wiReads,
		wiBg,
		ClockMode,
		wiSec,
		IntervalSource,
		wiOver,
		"The selection's own outline, the same on every frame (overlay entry 0) and through every plane of its z stack",
		wiEach,
		"On each frame, In mask is inside the selection and inside that frame's planes of its saved mask, plane by plane, and Outside mask is inside the selection and outside them. The mask was saved by another measurement and is used only here",
		"ImageJ's own statistics over every voxel of the region on a frame at once, as Intensity 3D does",
		"cubic microns: the voxels counted times each selection's own voxel volume",
		wiSource,
		VoxelFirst,
		d2s(VoxelDiffer, 0),
		wiDrift,
		wiMemory,
		d2s(Found4DN, 0),
		d2s(CellsMeasured, 0),
		d2s(Big4DN, 0),
		d2s(Unread4DN, 0),
		d2s(wiOther, 0),
		d2s(NoMask, 0),
		d2s(IntervalSkipped, 0),
		d2s(MergedSkipped, 0),
		d2s(NoBackground, 0),
		d2s(Bg3DOldN, 0),
		d2s(FramesMeasured, 0),
		d2s(nResults, 0),
		wiPass,
		wiPerFrame,
		wiPerSel);
	//Kinetics' settings and counts after Over time, in the sheets' order (I4KineticSettings)
	if (OverMode == OVER_KINETICS) {
		wiHead = Array.slice(wiKeys, 0, 9);
		wiTail = Array.slice(wiKeys, 9, wiKeys.length);
		wiKinKeys = I4KineticSettings(0);
		wiKeys = Array.concat(wiHead, wiKinKeys);
		wiKeys = Array.concat(wiKeys, wiTail);
		wiHead = Array.slice(wiVals, 0, 9);
		wiTail = Array.slice(wiVals, 9, wiVals.length);
		wiKinVals = I4KineticSettings(1);
		wiVals = Array.concat(wiHead, wiKinVals);
		wiVals = Array.concat(wiVals, wiTail);
	}
	if (OutputKind == "objects") {
		wiObjKey = newArray("Per object", "Object rows written");
		wiObjVal = newArray("Each object of the mask inside the selection on each frame, with the number given on that frame by the measurement that saved the mask. Objects are not followed from frame to frame. Object tracking does that. Each is measured over its own voxels on that frame. One row per object, frame and channel, with that measurement's Object_Number. Every object is in the mask, so its Part is In mask. Only the part of an object inside the outline is measured",
			d2s(ObjectRows, 0));
		if (OverMode == OVER_KINETICS) wiObjVal[0] = wiObjVal[0] + ". With Kinetics, each object's mean intensity and volume are measured, because its trace is made from them";
		wiKeys = Array.concat(wiKeys, wiObjKey);
		wiVals = Array.concat(wiVals, wiObjVal);
	}
	wiEndKey = newArray("Run finished");
	wiEndVal = newArray(wiTime);
	wiKeys = Array.concat(wiKeys, wiEndKey);
	wiVals = Array.concat(wiVals, wiEndVal);
	wiName = MeasureSettingsName();
	WriteSettingsCSV(wiName, wiKeys, wiVals);

	/* The record's lines. Each readout by its label without its unit, its
	 * parts in brackets only in a mask. Subtract background only where its row
	 * was shown (the first selection's background read) and live: greyed until
	 * the mean, median or summed intensity is ticked, it changed nothing else.
	 * Time between frames only in seconds and only when the operator set it:
	 * one the series record is theirs, and frame numbers use none.
	 */
	wiRecMask = MaskRecord();
	wiRecOut = OutputRecord(OutputKind);
	wiRecReads = "";
	wiBgLive = 0;
	for (wr = 0; wr < ReadCol.length; wr++) {
		wrOn = "";
		for (wrp = 0; wrp < 3; wrp++) {
			wrIs = ReadoutPart(ReadTicks[wr], wrp);
			if (wrIs == 1) {
				if (wrOn != "") wrOn = wrOn + " / ";
				wrOn = wrOn + wiParts[wrp];
			}
		}
		if (wrOn == "") continue;
		if (wr == 0 || wr == 2 || wr == 3) wiBgLive = 1;
		wrName = ReadLabel[wr];
		wrCut = indexOf(wrName, " " + fromCharCode(40));
		if (wrCut > 0) wrName = substring(wrName, 0, wrCut);
		if (MeasureMask != "") wrName = wrName + " (" + wrOn + ")";
		if (wiRecReads != "") wiRecReads = wiRecReads + "; ";
		wiRecReads = wiRecReads + wrName;
	}
	wiRecOver = OverTimeRecord(OverTimeTick);
	/* Under Kinetics the readouts and summaries were greyed and the background
	 * live, and Kinetics' answers are written in their place (I4KineticRecord):
	 * each "" under Summaries, so no line is written
	 */
	wiRecWay = "";
	wiRecKin = newArray("", "", "", "", "", "", "");
	if (OverMode == OVER_KINETICS) {
		wiRecWay = OVER_KINETICS;
		wiRecReads = "";
		wiRecOver = "";
		wiBgLive = 1;
		wiRecKin = I4KineticRecord();
	}
	wiRecBg = "";
	if (I3HasBackground == 1 && wiBgLive == 1) {
		wiRecBg = "No";
		if (I3Subtract == 1) wiRecBg = "Yes";
	}
	wiRecSec = "";
	if (FrameOrderOnly == 0 && IntervalSource == "Entered by hand") {
		wiSecPlaces = ShownPlaces(FrameIntervalS, 4);
		wiRecSec = d2s(FrameIntervalS, wiSecPlaces) + " s";
	}
	wiRecBig = RecordIfAny(Big4DN);
	wiRecUnread = RecordIfAny(Unread4DN);
	wiRecOther = RecordIfAny(wiOther);
	wiRecNoMask = RecordIfAny(NoMask);
	wiRecInterval = RecordIfAny(IntervalSkipped);
	wiRecMerged = RecordIfAny(MergedSkipped);
	wiRecNoBg = RecordIfAny(NoBackground);
	wiRecKeys = newArray(
		"Measured in mask",
		"Output",
		"Measure these channels",
		"Measure over time by",
		"Readouts",
		"Subtract background",
		"Report times and rates in",
		"Time between frames",
		"Over time",
		"How many frames",
		"A spike starts at",
		"Ignore a new spike within",
		"Average the start and end over",
		"Correct for fading by",
		"Channel that does not respond",
		"Kinetics to return",
		"Selections measured",
		"Selections skipped - too large for memory",
		"Selections skipped - file not readable",
		"Selections skipped - not a series this program reads",
		"Selections skipped - no mask",
		"Selections skipped - different frame interval",
		"Selections skipped - merged from separate files",
		"Selections skipped - no background");
	wiRecVals = newArray(
		wiRecMask,
		wiRecOut,
		wiChans,
		wiRecWay,
		wiRecReads,
		wiRecBg,
		ClockMode,
		wiRecSec,
		wiRecOver,
		wiRecKin[0],
		wiRecKin[1],
		wiRecKin[2],
		wiRecKin[3],
		wiRecKin[4],
		wiRecKin[5],
		wiRecKin[6],
		d2s(CellsMeasured, 0),
		wiRecBig,
		wiRecUnread,
		wiRecOther,
		wiRecNoMask,
		wiRecInterval,
		wiRecMerged,
		wiRecNoBg);
	//The fourth argument is what a later analysis repeats this run from
	wiRepeat = Intensity3DTRepeatSettings();
	WriteMeasurementEntry("Intensity 3D T", wiRecKeys, wiRecVals, wiRepeat);
}


// =====================================================================
//                          Repeat analysis
// =====================================================================
/* Repeat analysis runs this routine again on another experiment, unattended,
 * with this run's answers, as every routine does: Intensity3DTRepeatSettings
 * writes them raw for the Measurement record's entry, Intensity3DTRepeatApply
 * reads them back in a repeat, and Intensity3DTAppliedDefaults opens the sheet
 * on them for Apply settings only.
 */

/* Every key under Intensity3DT.: the channels by their original numbers joined
 * by ";", the background box as 1 or 0, each readout's three boxes, the mask
 * ("<folder>|<mask>", the block's MaskRepeatValue), what it wrote
 * (population, or traces), the summaries ticked (OverTime, eight 1s and 0s),
 * the clock in the sheet's words and the interval unrounded. Under Kinetics,
 * in place of the readouts and summaries, OverMode=Kinetics and Timecourse's
 * keys: BaselineFrames, EventK, EventRefractoryFrames and TrendWindowFrames
 * unrounded, BleachMode in the sheet's words, BleachChannel, and Kinetics,
 * each kinetic readout ticked with its three boxes. An analysis with no
 * OverMode repeats as Summaries.
 */
function Intensity3DTRepeatSettings() {
	irsChans = Intensity3DRepeatRawChannels(MeasureThis);
	irsOut = "Intensity3DT.Channels=" + irsChans + "\n";
	irsOut = irsOut + "Intensity3DT.SubtractBackground=" + d2s(I3Subtract, 0) + "\n";
	if (OverMode == OVER_SUMMARIES) {
		irsReads = "";
		for (irs = 0; irs < ReadCol.length; irs++) {
			if (irsReads != "") irsReads = irsReads + ";";
			irsReads = irsReads + ReadCol[irs] + ":" + ReadTicks[irs];
		}
		irsOut = irsOut + "Intensity3DT.Readouts=" + irsReads + "\n";
	}
	irsMask = MaskRepeatValue();
	irsOut = irsOut + "Intensity3DT.Mask=" + irsMask + "\n";
	irsOut = irsOut + "Intensity3DT.Output=" + OutputKind + "\n";
	if (OverMode == OVER_SUMMARIES) irsOut = irsOut + "Intensity3DT.OverTime=" + OverTimeTick + "\n";
	irsOut = irsOut + "Intensity3DT.ClockMode=" + ClockMode + "\n";
	irsNum = TimecourseRepeatRawNumber(FrameIntervalS);
	irsOut = irsOut + "Intensity3DT.FrameIntervalS=" + irsNum + "\n";
	//Kinetics' answers, Timecourse's keys under Intensity3DT.: none under Summaries
	if (OverMode == OVER_KINETICS) {
		irsOut = irsOut + "Intensity3DT.OverMode=" + OverMode + "\n";
		irsNum = TimecourseRepeatRawNumber(BaselineFrames);
		irsOut = irsOut + "Intensity3DT.BaselineFrames=" + irsNum + "\n";
		irsNum = TimecourseRepeatRawNumber(EventK);
		irsOut = irsOut + "Intensity3DT.EventK=" + irsNum + "\n";
		irsNum = TimecourseRepeatRawNumber(EventRefractoryFrames);
		irsOut = irsOut + "Intensity3DT.EventRefractoryFrames=" + irsNum + "\n";
		irsNum = TimecourseRepeatRawNumber(TrendWindowFrames);
		irsOut = irsOut + "Intensity3DT.TrendWindowFrames=" + irsNum + "\n";
		irsOut = irsOut + "Intensity3DT.BleachMode=" + BleachMode + "\n";
		irsNum = TimecourseRepeatRawNumber(BleachChannel);
		irsOut = irsOut + "Intensity3DT.BleachChannel=" + irsNum + "\n";
		irsKin = I4KineticsRepeatText();
		irsOut = irsOut + "Intensity3DT.Kinetics=" + irsKin + "\n";
	}
	return irsOut;
}

/* 1 when Repeat analysis runs this routine now (its analysis 1 ran Intensity
 * 3D T), so no window opens and the mask comes from the record
 */
function Intensity3DTRepeating() {
	itrLines = RepeatSettingsLines("Measurement settings.txt");
	itrRan = GetStoredParameter(itrLines, "Intensity3DT.Channels");
	if (itrRan == "") return 0;
	return 1;
}

/* Intensity3DT.Readouts read back against ReadCol: one "1,0,1" per readout. A
 * column this program does not offer stops the run, naming it; lenient
 * (irrLenient 1, for a sheet that opens on them), it is left out instead.
 */
function Intensity3DTRepeatReadReadouts(irrText, irrLenient) {
	irrOut = newArray(ReadCol.length);
	for (irr = 0; irr < irrOut.length; irr++) irrOut[irr] = "0,0,0";
	irrParts = split(irrText, ";");
	for (irp = 0; irp < irrParts.length; irp++) {
		irrPair = split(irrParts[irp], ":");
		irrAt = -1;
		if (irrPair.length == 2) {
			for (irc = 0; irc < ReadCol.length; irc++) {
				irrName = ReadCol[irc];
				//Exact, not ==, which ignores case: a column's name is exact
				if (startsWith(irrName, irrPair[0])) {
					if (lengthOf(irrName) == lengthOf(irrPair[0])) irrAt = irc;
				}
			}
		}
		if (irrAt < 0) {
			if (irrLenient == 1) continue;
			close("*");
			exit("Repeat analysis stopped in Intensity 3D T.\n \n"
				+ "The analysis being repeated measured \"" + irrParts[irp] + "\",\n"
				+ "which this program does not offer.");
		}
		irrA = ReadoutPart(irrPair[1], 0);
		irrB = ReadoutPart(irrPair[1], 1);
		irrC = ReadoutPart(irrPair[1], 2);
		irrOut[irrAt] = d2s(irrA, 0) + "," + d2s(irrB, 0) + "," + d2s(irrC, 0);
	}
	return irrOut;
}

/* 1 once the analysis being repeated has answered the sheet: MeasureThis,
 * ActiveChannels, I3Subtract, the mask (MaskRepeatApply), the readouts' boxes,
 * the output, the summaries, the clock and the interval, set as the sheet
 * would set them; Intensity3DTSettle settles them after. 0 when no repeat runs
 * or that analysis did not run Intensity 3D T. Anything this program cannot
 * read or does not offer stops the run, naming it. The box is applied only
 * where it would show: when the first selection's background does not read it
 * is 0, and the notes say so.
 */
function Intensity3DTRepeatApply() {
	iraLines = RepeatSettingsLines("Measurement settings.txt");
	iraChans = GetStoredParameter(iraLines, "Intensity3DT.Channels");
	if (iraChans == "") return 0;
	MeasureThis = Intensity3DRepeatReadChannels(iraChans, "Intensity 3D T", 0);
	ActiveChannels = 0;
	for (ira = 0; ira < MeasureThis.length; ira++) {
		if (MeasureThis[ira] == 1) ActiveChannels++;
	}
	iraBg = Intensity3DRepeatReadFlag(iraLines, "Intensity3DT.SubtractBackground");
	I3Subtract = 0;
	if (I3HasBackground == 1) I3Subtract = iraBg;
	//The mask first: the readouts' mask boxes count only with one
	iraMask = GetStoredParameter(iraLines, "Intensity3DT.Mask");
	MaskRepeatApply(iraMask);
	//Summaries or Kinetics: an analysis with no OverMode measured Summaries
	OverMode = OVER_SUMMARIES;
	iraModeText = GetStoredParameter(iraLines, "Intensity3DT.OverMode");
	if (iraModeText != "") {
		iraModes = newArray(OVER_SUMMARIES, OVER_KINETICS);
		OverMode = TimecourseRepeatReadChoice(iraLines, "Intensity3DT.OverMode", iraModes);
	}
	if (OverMode == OVER_SUMMARIES) {
		iraReads = GetStoredParameter(iraLines, "Intensity3DT.Readouts");
		if (iraReads == "") {
			close("*");
			exit("Repeat analysis stopped in Intensity 3D T.\n \n"
				+ "The analysis being repeated lists no readouts.");
		}
		ReadTicks = Intensity3DTRepeatReadReadouts(iraReads, 0);
		if (MeasureMask == "") {
			for (irm = 0; irm < ReadTicks.length; irm++) {
				irmA = ReadoutPart(ReadTicks[irm], 0);
				ReadTicks[irm] = d2s(irmA, 0) + ",0,0";
			}
		}
		iraCount = ReadoutCount(ReadTicks);
		if (iraCount == 0) {
			close("*");
			exit("Repeat analysis stopped in Intensity 3D T.\n \n"
				+ "The analysis being repeated ticked no readout this program measures.");
		}
	}
	//What it wrote: Per object only in a mask of several objects (I3OffersObjects)
	OutputKind = "population";
	iraOutput = GetStoredParameter(iraLines, "Intensity3DT.Output");
	iraObjects = I3OffersObjects();
	iraOk = 0;
	if (iraOutput == "population") iraOk = 1;
	if (iraOutput == "traces") iraOk = 1;
	if (iraOutput == "objects") {
		if (iraObjects == 1) iraOk = 1;
	}
	if (iraOk == 0) {
		close("*");
		exit("Repeat analysis stopped in Intensity 3D T.\n \n"
			+ "The analysis being repeated records Intensity3DT.Output as \"" + iraOutput + "\",\n"
			+ "which this program cannot write for these selections and this mask.");
	}
	OutputKind = iraOutput;
	if (OverMode == OVER_SUMMARIES) {
		iraOverText = GetStoredParameter(iraLines, "Intensity3DT.OverTime");
		OverTimeTick = OverTimeRead(iraOverText);
		if (OverTimeTick == "") {
			close("*");
			exit("Repeat analysis stopped in Intensity 3D T.\n \n"
				+ "The analysis being repeated records Intensity3DT.OverTime as \"" + iraOverText + "\",\n"
				+ "which this program cannot read as summaries over time.");
		}
	}
	iraClocks = newArray(CLOCK_SECONDS, CLOCK_FRAMES);
	ClockMode = TimecourseRepeatReadChoice(iraLines, "Intensity3DT.ClockMode", iraClocks);
	FrameIntervalS = TimecourseRepeatReadNumber(iraLines, "Intensity3DT.FrameIntervalS");
	//Never measured at a made-up 1 s: an interval the sheet would refuse stops the repeat
	if (FrameIntervalS <= 0) {
		close("*");
		exit("Repeat analysis stopped in Intensity 3D T.\n \n"
			+ "The analysis being repeated records Intensity3DT.FrameIntervalS as " + d2s(FrameIntervalS, 4) + ",\n"
			+ "and the time between frames must be above 0.");
	}
	//Kinetics' settings and readouts, after the clock that names eight of them
	if (OverMode == OVER_KINETICS) I4KineticsRepeatApply(iraLines);
	return 1;
}

/* Apply settings only (Repeat analysis): the sheet opens on analysis 1's
 * answers (AppliedSettingsLines), free to change. Anything that does not read,
 * or that this run does not offer, opens at the sheet's own default: the
 * operator is looking at it, so nothing stops. With no file, or no
 * Intensity3DT. keys in it, AppliedOn is 0.
 */
function Intensity3DTAppliedDefaults() {
	AppliedOn = 0;
	AppliedTicks = newArray(ChannelsDetected);
	AppliedBackground = 1;
	AppliedLine = "";
	AppliedReads = newArray(0);
	AppliedOutput = "";
	AppliedOverTime = "";
	AppliedClock = "";
	AppliedIntervalS = -1;
	AppliedOverMode = "";
	AppliedBaseFrames = -1;
	AppliedEventK = -1;
	AppliedRefractory = -1;
	AppliedTrend = -1;
	AppliedBleachMode = "";
	AppliedBleachChannel = -1;
	AppliedKinetics = "";
	iadLines = AppliedSettingsLines();
	iadChans = GetStoredParameter(iadLines, "Intensity3DT.Channels");
	if (iadChans == "") return;
	iadTaken = 0;
	iadReads = GetStoredParameter(iadLines, "Intensity3DT.Readouts");
	if (iadReads != "") {
		AppliedReads = Intensity3DTRepeatReadReadouts(iadReads, 1);
		if (MeasureMask == "") {
			for (iar = 0; iar < AppliedReads.length; iar++) {
				iarA = ReadoutPart(AppliedReads[iar], 0);
				AppliedReads[iar] = d2s(iarA, 0) + ",0,0";
			}
		}
		iadReadCount = ReadoutCount(AppliedReads);
		if (iadReadCount == 0) AppliedReads = newArray(0);
		if (iadReadCount > 0) iadTaken++;
	}
	AppliedTicks = Intensity3DRepeatReadChannels(iadChans, "Intensity 3D T", 1);
	for (iad = 0; iad < AppliedTicks.length; iad++) {
		if (AppliedTicks[iad] == 1) iadTaken++;
	}
	iadBg = GetStoredParameter(iadLines, "Intensity3DT.SubtractBackground");
	if (iadBg == "0") AppliedBackground = 0;
	if (iadBg == "0") iadTaken++;
	if (iadBg == "1") iadTaken++;
	iadOut = GetStoredParameter(iadLines, "Intensity3DT.Output");
	if (iadOut == "traces") {
		AppliedOutput = "traces";
		iadTaken++;
	}
	if (iadOut == "objects") {
		iadObjects = I3OffersObjects();
		if (iadObjects == 1) {
			AppliedOutput = "objects";
			iadTaken++;
		}
	}
	iadOverText = GetStoredParameter(iadLines, "Intensity3DT.OverTime");
	AppliedOverTime = OverTimeRead(iadOverText);
	if (AppliedOverTime != "") iadTaken++;
	iadClocks = newArray(CLOCK_SECONDS, CLOCK_FRAMES);
	iadClockText = GetStoredParameter(iadLines, "Intensity3DT.ClockMode");
	AppliedClock = TimecourseAppliedChoice(iadClockText, iadClocks, "");
	if (AppliedClock != "") iadTaken++;
	iadV = TimecourseAppliedNumber(iadLines, "Intensity3DT.FrameIntervalS");
	if (iadV > 0) {
		AppliedIntervalS = iadV;
		iadTaken++;
	}
	/* KINETICS, and its settings as Timecourse's TimecourseAppliedDefaults
	 * takes them: a number only inside its floor, the fading correction with a
	 * channel these series carry (dropped with a channel they do not), the
	 * readouts as written, taken against the catalogue when its sheet opens
	 * (I4KineticsDialog)
	 */
	iadModes = newArray(OVER_SUMMARIES, OVER_KINETICS);
	iadModeText = GetStoredParameter(iadLines, "Intensity3DT.OverMode");
	AppliedOverMode = TimecourseAppliedChoice(iadModeText, iadModes, "");
	if (AppliedOverMode == OVER_KINETICS) {
		iadTaken++;
		iadV = TimecourseAppliedNumber(iadLines, "Intensity3DT.BaselineFrames");
		if (iadV >= 1) AppliedBaseFrames = iadV;
		iadV = TimecourseAppliedNumber(iadLines, "Intensity3DT.EventK");
		if (iadV > 0) AppliedEventK = iadV;
		iadV = TimecourseAppliedNumber(iadLines, "Intensity3DT.EventRefractoryFrames");
		if (iadV >= 1) AppliedRefractory = iadV;
		iadV = TimecourseAppliedNumber(iadLines, "Intensity3DT.TrendWindowFrames");
		if (iadV >= 1) AppliedTrend = iadV;
		iadBleaches = newArray(BLEACH_OFF, BLEACH_CHAN, BLEACH_SELF);
		iadText = GetStoredParameter(iadLines, "Intensity3DT.BleachMode");
		iadMode = TimecourseAppliedChoice(iadText, iadBleaches, "");
		iadV = TimecourseAppliedNumber(iadLines, "Intensity3DT.BleachChannel");
		iadChan = -1;
		if (iadV >= 1) {
			if (iadV <= ChannelsDetected) {
				if (iadV == round(iadV)) {
					if (ChannelUsed[iadV - 1] == 1) iadChan = iadV;
				}
			}
		}
		if (iadMode == BLEACH_CHAN) {
			if (iadChan < 1) iadMode = "";
		}
		AppliedBleachMode = iadMode;
		AppliedBleachChannel = iadChan;
		AppliedKinetics = GetStoredParameter(iadLines, "Intensity3DT.Kinetics");
	}
	if (iadTaken == 0) return;
	AppliedOn = 1;
	AppliedLine = AppliedNote(iadLines);
}

/* The channels flagged 1 in a per-channel array (index = original channel - 1)
 * as their numbers joined by ";". Each routine has its own copy.
 */
function Intensity3DRepeatRawChannels(rrcFlags) {
	rrcOut = "";
	for (rrc = 0; rrc < rrcFlags.length; rrc++) {
		if (rrcFlags[rrc] != 1) continue;
		if (rrcOut != "") rrcOut = rrcOut + ";";
		rrcOut = rrcOut + d2s(rrc + 1, 0);
	}
	return rrcOut;
}

/* Intensity3DRepeatRawChannels read back against these selections: 1 for each
 * channel listed. A channel these selections do not carry stops the run,
 * named; lenient (rdcLenient 1), it is left out instead. Each routine has its
 * own copy.
 */
function Intensity3DRepeatReadChannels(rdcText, rdcRoutine, rdcLenient) {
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

/* A 1-or-0 key of the analysis being repeated. Anything else, a missing key
 * included, stops the run, naming the key. Each routine has its own copy.
 */
function Intensity3DRepeatReadFlag(rdfLines, rdfKey) {
	rdfText = GetStoredParameter(rdfLines, rdfKey);
	if (rdfText == "1") return 1;
	if (rdfText == "0") return 0;
	close("*");
	exit("Repeat analysis stopped.\n \n"
		+ "The analysis being repeated records " + rdfKey + " as \"" + rdfText + "\",\n"
		+ "which this program cannot read.");
}

/* A number as a repeat settings value, unrounded: a whole number as one, any
 * other to nine places, which gives back the same number a dialog read. Each
 * routine has its own copy.
 */
function TimecourseRepeatRawNumber(rrnX) {
	rrnOut = d2s(rrnX, 9);
	if (rrnX == round(rrnX)) rrnOut = d2s(rrnX, 0);
	return rrnOut;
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
 * Timecourse Measurement.ijm's (through Dispersion T's), comment head
 * included, held identical by verify.sh's shared_names. "This routine" in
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


// =====================================================================
//               Copied from Intensity 3D, byte for byte
// =====================================================================
/* Intensity 3D's measurement of one column, its background row and notes, its
 * reference view and the 3D routines' background reader, each a copy of
 * Intensity 3D Measurement.ijm's, comment head included, held identical by
 * verify.sh (shared_names; Read3DBackground and Background3DOldNote by
 * hand_copies with their heads). On each frame "Original Image" is the frame
 * FrameAs3D cut out and "Selection Mask" that frame's planes of the mask, so
 * this code reads one frame as it reads one 3D selection.
 */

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

/* THE REGIONS OF THE SELECTION OPEN NOW, as 0/255 stacks and laid out flat:
 * I3Region0 the outline through every plane, and with a mask (irParts 3)
 * I3Region1, inside the outline and inside "Selection Mask" plane by plane,
 * and I3Region2, inside the outline and outside it. Exact set algebra on 0/255
 * stacks, as the block's MaskRegions does it on one plane. Each is laid out as
 * I3Part<p> (I3Montage), its voxels counted into I3PartVox[p].
 */
function I3Regions(irParts) {
	I3PartVox = newArray(3);
	selectImage("Original Image");
	getDimensions(irW, irH, irC, irZ, irT);
	newImage("I3Region0", "8-bit black", irW, irH, irZ);
	irHave = CellOutlineOn("I3Region0");
	if (irHave) {
		setColor(255);
		for (irz = 1; irz <= irZ; irz++) {
			setSlice(irz);
			fill();
		}
	}
	run("Select None");
	if (irParts == 3) {
		imageCalculator("AND create stack", "I3Region0", "Selection Mask");
		rename("I3Region1");
		imageCalculator("Subtract create stack", "I3Region0", "Selection Mask");
		rename("I3Region2");
	}
	for (ir = 0; ir < irParts; ir++) {
		irSrc = "I3Region" + d2s(ir, 0);
		irOut = "I3Part" + d2s(ir, 0);
		I3Montage(irSrc, irOut);
		getHistogram(irV, irN, 256);
		I3PartVox[ir] = irN[255];
	}
	selectImage("Original Image");
	run("Select None");
}

/* Each channel chosen, every plane, laid out flat as I3Channel<n> (n the
 * original channel): the channel's slot duplicated alone from Original Image,
 * its outline left behind, then I3Montage
 */
function I3ChannelMontages() {
	for (icm = 0; icm < ChannelsDetected; icm++) {
		if (MeasureThis[icm] != 1) continue;
		icmSlot = ActualChannel(icm + 1);
		selectImage("Original Image");
		run("Select None");
		getDimensions(icmW, icmH, icmC, icmZ, icmT);
		if (icmC > 1) run("Duplicate...", "title=[I3 Channel] duplicate channels=" + d2s(icmSlot, 0));
		else run("Duplicate...", "title=[I3 Channel] duplicate");
		run("Remove Overlay");
		icmTitle = "I3Channel" + d2s(icm + 1, 0);
		I3Montage("I3 Channel", icmTitle);
		close("I3 Channel");
	}
	selectImage("Original Image");
	run("Select None");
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

/* The pixels of the image icrTitle from icrLo to icrHi, as a selection held
 * by Roi.copy for I3PasteValues. 0, with nothing copied, when there are none.
 */
function I3CopyRegion(icrTitle, icrLo, icrHi) {
	selectImage(icrTitle);
	run("Select None");
	setThreshold(icrLo, icrHi);
	run("Create Selection");
	icrType = selectionType();
	resetThreshold();
	if (icrType < 0) return 0;
	Roi.copy;
	run("Select None");
	return 1;
}

/* The region I3CopyRegion copied, put on the flat channel ipvTitle (the same
 * size, so it lands where it was taken): its voxels counted, the mean,
 * median, standard deviation and sum of their values, in that order.
 *
 * ONE MEASUREMENT, READ FIVE TIMES: List.setMeasurements, then List.getValue.
 * Each getValue measures every column again (IJM Book of Laws), so five of them cost
 * five measurements of a selection traced over the whole montage. The values
 * are getValue's exactly while no redirect is set, which the routine's own Set
 * Measurements clears at the start; with a redirect, getValue would measure the
 * target and List.setMeasurements this image (60 checks at 8, 16
 * and 32 bits).
 */
function I3PasteValues(ipvTitle) {
	selectImage(ipvTitle);
	run("Select None");
	Roi.paste;
	List.setMeasurements;
	ipvOut = newArray(5);
	ipvOut[0] = List.getValue("Area");
	ipvOut[1] = List.getValue("Mean");
	ipvOut[2] = List.getValue("Median");
	ipvOut[3] = List.getValue("StdDev");
	ipvOut[4] = List.getValue("RawIntDen");
	List.clear();
	run("Select None");
	return ipvOut;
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

//What MeasureOne leaves open for a selection, closed
function I3CloseMeasured() {
	close("I3Region0");
	close("I3Region1");
	close("I3Region2");
	close("I3Part0");
	close("I3Part1");
	close("I3Part2");
	close("I3Labels");
	close("I3LabelMontage");
	close("Selection Mask");
	for (icl = 0; icl < ChannelsDetected; icl++) {
		iclTitle = "I3Channel" + d2s(icl + 1, 0);
		if (isOpen(iclTitle)) close(iclTitle);
	}
}

/* Exceptions only, as the block's AddFieldBackgroundNotes: a first selection
 * whose background did not read, so nothing was taken off; taken off, the
 * selections cut before their z stack's field background, read on the column
 * instead (Background3DOldNote); and, taken off a set that is not whole
 * cells, what it was
 */
function I3BackgroundNotes() {
	if (I3HasBackground != 1) {
		bnNote = "The first selection's background could not be read on every channel, so nothing was subtracted.";
		AddCompletionNote(bnNote);
		return;
	}
	if (I3Subtract != 1) return;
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

/* The background's sheet row, as spec text: Subtract background, a check
 * opening on ibOn, set in under the readouts and greyed until the mean,
 * median or summed intensity is ticked. "" when the first selection's
 * background does not read on every channel, so there is nothing to ask.
 * I3BackgroundRead reads it.
 */
function I3BackgroundRow(ibOn) {
	if (I3HasBackground != 1) return "";
	ibValue = "false";
	if (ibOn == 1) ibValue = "true";
	ibText = "Subtracts the field background of the selection's z stack, which is the most common pixel value outside all the outlines in its field, over every plane";
	ibOut = "{ key: 'background', kind: 'check', across: true, indent: true, needs: 'r0|r2|r3', "
		+ "needsText: 'Changes the mean, median and summed intensity, so it needs one of them ticked', "
		+ "head: 'Subtract background', value: " + ibValue + ", text: " + EndOfRunQuote(ibText) + " }";
	return ibOut;
}

//I3Subtract from a sheet's answer: 0 with no row
function I3BackgroundRead(ibrLines) {
	I3Subtract = 0;
	if (I3HasBackground != 1) return;
	ibrValue = GetStoredParameter(ibrLines, "background");
	if (ibrValue == "1") I3Subtract = 1;
}

/* The column on screen while the channels are chosen: every channel stretched
 * inside the outline, channels separable, the middle plane. Display range
 * only; nothing here changes a voxel.
 */
function ShowColumnReference() {
	selectImage("Original Image");
	SelectionROI();
	getDimensions(scW, scH, scC, scZ, scT);
	Stack.setPosition(1, round((scZ + 1) / 2), 1);
	if (scC > 1) {
		for (sc = 1; sc <= scC; sc++) {
			Stack.setChannel(sc);
			resetMinAndMax();
			autoBrightnessContrast();
		}
		Stack.setChannel(1);
		Stack.setDisplayMode("color");
	} else {
		resetMinAndMax();
		autoBrightnessContrast();
	}
	run("Select None");
	setTool("hand");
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

/* One window, top right, as large as the dialog leaves room for.
 *
 * A local shadow of the block's PlaceSourceWindow / PlacePreviewWindow, which
 * place a pair of half-screen panes. Those copies are called by every
 * measurement routine and by LoadRandomImage inside the block itself, so
 * restyling them here would restyle six macros nobody asked about.
 *
 * ⚠ this is the third near-identical copy of the same eight lines - mito
 * morphology has PlaceMitoPreview and nuclear morphology has PlaceNucPreview.
 * Three copies is what the shared block exists to prevent, and consolidating
 * them into it is worth doing as its own change.
 *
 * sized, then measured, then moved. setLocation(x, y, w, h) is a request -
 * ImageJ fits the canvas and packs the frame around it - so what comes back is
 * whatever the image's aspect ratio allows. Measuring and then placing against
 * the right edge is what pins it to the corner whatever it packed to; the
 * two-argument setLocation moves without re-packing.
 */
function PlaceReferenceWindow(title) {
    if (!isOpen(title)) return;
    selectWindow(title);
    prwW = screenWidth * 0.60;
    prwH = screenHeight * 0.92;
    setLocation(screenWidth - prwW, 0, prwW, prwH);
    getLocationAndSize(prwX, prwY, prwActualW, prwActualH);
    setLocation(screenWidth - prwActualW, 0);
}

/* The per-object file's header: Label, Object_Number and Part, then each
 * readout ticked in any of its boxes, as ObjCol names it
 */
function I3ObjectHeader() {
	ohOut = "Label,Object_Number,Part";
	for (oh = 0; oh < ReadCol.length; oh++) {
		ohOn = I3ReadoutAny(ReadTicks[oh]);
		if (ohOn == 0) continue;
		ohOut = ohOut + "," + ObjCol[oh];
	}
	return ohOut;
}

//1 when any of a readout's three boxes, "1,0,1", is ticked
function I3ReadoutAny(raTick) {
	raOut = 0;
	for (ra = 0; ra < 3; ra++) {
		raOn = ReadoutPart(raTick, ra);
		if (raOn == 1) raOut = 1;
	}
	return raOut;
}

//A value for the per-object file: four decimals, NaN as the results file writes it
function I3Number(inV) {
	if (isNaN(inV)) return "NaN";
	inOut = d2s(inV, 4);
	return inOut;
}

//1 when Per object can be offered: a mask is used, and it holds more than one object a selection
function I3OffersObjects() {
	if (MeasureMask == "") return 0;
	ooOne = MaskIsOneObject();
	if (ooOne == 1) return 0;
	return 1;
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


// =====================================================================
//     Kinetics: Timecourse's trace readouts, copied byte for byte from
//     Timecourse Measurement.ijm with their comment heads, so verify.sh
//     holds them identical (shared_names, and near_copies for
//     WriteTraceRows). Their words speak of Timecourse: here a trace is
//     the column's mean on each frame (I4KineticRow), its area the
//     column's volume, a part's pixel a voxel
// =====================================================================

/* Every value the catalogue can offer, from one trace of one channel: the
 * selection's (tvPart 0) or a part's (1 In mask, 2 Outside mask), in the
 * catalogue's order, then the five accounting values (the area, the frames
 * with a value, the segments, the join, the fading flag). Corrects, normalises,
 * measures, and writes the trace to Diagnostics. tvHad is how many frames the
 * trace has a value on: every one for the selection, those with a pixel in it
 * for a part, whose other frames are NaN and are left out of every readout
 * (the section "masks"). A part with no pixel on any frame reads NA
 * throughout.
 *
 * Everything is computed whether or not it was ticked. The arithmetic is cheap
 * next to the frame loop that produced the trace, and a branch per quantity
 * would be a second place the catalogue could be got wrong.
 */
function TraceValues(chNum, tvPart, raw, refRaw, areaUm2, tvHad, nFrames) {
	if (tvHad < 1) {
		tvNone = newArray(CatKey.length + 5);
		Array.fill(tvNone, NaN);
		tvNone[CatKey.length] = 0;
		tvNone[CatKey.length + 1] = 0;
		tvNone[CatKey.length + 2] = 1;
		tvNone[CatKey.length + 3] = 0;
		tvNone[CatKey.length + 4] = 0;
		WriteTraceRows(chNum, tvPart, raw, raw, raw, nFrames);
		return tvNone;
	}
	//Sets BleachFitOk and BleachTau as well as returning the trace
	brCorr = CorrectBleach(raw, refRaw, nFrames);

	brStop = BaselineStopFor(nFrames);
	brF0 = NaN;
	brBaseSd = NaN;
	if (brStop >= 1) {
		brF0 = MeanOver(brCorr, 0, brStop);
		//An SD over two frames is not a noise estimate, it is two numbers.
		//Counted over the frames with a value, every one but in a part
		brBaseN = CountOver(brCorr, 0, brStop);
		if (brStop < TC_MIN_BASELINE_FRAMES) ShortBaselines++;
		if (brBaseN >= TC_MIN_BASELINE_FRAMES) brBaseSd = SDOver(brCorr, 0, brStop);
	}
	brHaveF0 = 0;
	if (!isNaN(brF0)) {
		//A baseline at or below zero cannot be divided by. With the field
		//background subtracted it happens on a reporter that is dark at rest,
		//whose cell sits at or below its field, and dividing anyway would put an
		//enormous number in every F/F0 column. Those columns read NA instead.
		if (brF0 > 0) brHaveF0 = 1;
	}

	brDff = newArray(nFrames);
	for (bd = 0; bd < nFrames; bd++) {
		//An undefined ratio is NaN, never 0. Zero is a legal normalised value
		//and reads as "no response at that frame".
		brDff[bd] = NaN;
		if (brHaveF0 == 1) brDff[bd] = (brCorr[bd] - brF0) / brF0;
	}

	//Per-frame series to Diagnostics, never to the results CSV
	WriteTraceRows(chNum, tvPart, raw, brCorr, brDff, nFrames);

	// - - - baseline-normalised intensity, on the corrected trace
	brPeak = NaN;
	brPk = -1;
	brTtp = NaN;
	brAuc = NaN;
	brRise = NaN;
	brTau = NaN;
	brR2 = NaN;
	brFitOk = 0;
	brPlateau = NaN;
	if (brHaveF0 == 1) {
		for (bp = brStop; bp < nFrames; bp++) {
			//A frame with no value is not a peak (a part with no pixel there)
			if (isNaN(brDff[bp])) continue;
			if (brPk < 0) {
				brPeak = brDff[bp];
				brPk = bp;
			} else {
				if (brDff[bp] > brPeak) {
					brPeak = brDff[bp];
					brPk = bp;
				}
			}
		}
	}
	if (brPk >= 0) {
		//From the END of the baseline, not from frame 1 - the question is how
		//long the response took, not where the peak sits in the file
		brTtp = ClockAt(brPk) - ClockAt(brStop);

		//Area under the curve, by trapezoids from the end of the baseline, each
		//from one frame with a value to the next (every next frame but in a part)
		brAuc = 0;
		brAucAny = 0;
		brPrev = -1;
		for (bi = brStop; bi < nFrames; bi++) {
			if (isNaN(brDff[bi])) continue;
			if (brPrev >= 0) {
				brDt = ClockAt(bi) - ClockAt(brPrev);
				brAuc = brAuc + 0.5 * (brDff[brPrev] + brDff[bi]) * brDt;
				brAucAny = 1;
			}
			brPrev = bi;
		}
		if (brAucAny == 0) brAuc = NaN;

		//The rise from the end of the baseline, the decay from the peak, each
		//through the frames with a value
		brRiseFrom = brStop;
		brRiseN = CountOver(brDff, brRiseFrom, brPk + 1);
		if (brRiseN >= 3) brRise = SlopePerClock(brDff, brRiseFrom, brPk + 1);

		brDecN = CountOver(brDff, brPk, nFrames);
		if (brDecN >= TC_MIN_FIT_FRAMES) {
			brX = newArray(brDecN);
			brY = newArray(brDecN);
			bx = 0;
			for (bf = brPk; bf < nFrames; bf++) {
				if (isNaN(brDff[bf])) continue;
				brX[bx] = ClockAt(bf) - ClockAt(brPk);
				brY[bx] = brDff[bf];
				bx++;
			}
			Fit.doFit("Exponential with Offset", brX, brY);
			brFa = Fit.p(0);
			brFb = Fit.p(1);
			brFc = Fit.p(2);
			brR2 = Fit.rSquared;

			/* THE THREE-PART GATE, and all three earn their place against a
			 * measured failure. Fit.doFit never aborts and never returns NaN, so
			 * nothing here fails loudly - every rejection has to be a value test.
			 *
			 * R^2 catches the noisy case: a decay model fitted to noise came back
			 * at R^2 0.077 [TESTED].
			 *
			 * THE RATE SIGN catches that same case's other half - the fit also
			 * returned a NEGATIVE b, and a time constant from that is negative.
			 * Not large, not obviously broken, and it passes any range check
			 * written for a positive quantity.
			 *
			 * THE AMPLITUDE SIGN catches the one R^2 cannot. A trace that merely
			 * declines gently fitted this model family at R^2 0.99988 with an
			 * amplitude of -1.00374 [TESTED] - the model describing
			 * the curve with a negative amplitude, which is the fit saying "this
			 * goes the other way". Any R^2 floor below 0.9999 admits it.
			 *
			 * ⚠ THE GATE IS CLOCK-INDEPENDENT, and that is why frame-order mode
			 * costs nothing here. Scaling x scales b inversely and leaves R^2, a
			 * and c untouched, so exactly the same fits are believed either way.
			 * Only tau's units change.
			 */
			brFitOk = 1;
			if (isNaN(brR2))       brFitOk = 0;
			if (brR2 < FIT_MIN_R2) brFitOk = 0;
			if (isNaN(brFb))       brFitOk = 0;
			if (brFb <= 0)         brFitOk = 0;
			if (isNaN(brFa))       brFitOk = 0;
			if (brFa <= 0)         brFitOk = 0;
			/* AND THE DECAY LASTED INTO THE NEXT FRAME (FIT_MIN_RESOLVED). A
			 * decay over by the frame after the peak is faster than the frames
			 * can resolve: every fast enough rate fits it equally, so its time
			 * constant is a plausible wrong number. NOT A FAILED FIT, and not
			 * counted as one (FitsRejected): the sampling is too slow to time
			 * it, and the note and the settings say so apart. Clock-independent:
			 * b x is the same number on either clock.
			 */
			brTooFast = 0;
			if (brFitOk == 1) {
				if (exp(-brFb * brX[1]) < FIT_MIN_RESOLVED) {
					brFitOk = 0;
					brTooFast = 1;
					FitsTooFast++;
				}
			}
			/* AND THE RECORDING REACHED HALF THE DECAY. A slow, nearly straight
			 * decline passes the three tests while its plateau is wherever the
			 * curve would flatten long after the segment ends. Clock-independent
			 * too: the half-time and the span are on the same clock.
			 */
			if (brFitOk == 1) {
				if (log(2) / brFb > FIT_MAX_HALF_SHARE * brX[brDecN - 1]) {
					brFitOk = 0;
					FitsUnfinished++;
				}
			}
			if (brFitOk == 1) {
				brTau = 1 / brFb;
				//The value the model tends to, which is what the response is
				//measured as settling at. Not a mean of the last few frames -
				//that would duplicate End_Mean_Intensity under a second name.
				brPlateau = brFc;
			} else {
				if (brTooFast == 0) FitsRejected++;
			}
		}
	}

	// - - - events, on the corrected trace
	CountEvents(brCorr, brF0, brBaseSd, nFrames);

	// - - - trend, on the UNCORRECTED trace, in raw intensity units
	brW = TrendWindowFrames;
	brHalf = floor(nFrames / 2);
	if (brW > brHalf) brW = brHalf;
	if (brW < 1) brW = 1;
	brStartMean = MeanOver(raw, 0, brW);
	brEndMean = MeanOver(raw, nFrames - brW, nFrames);
	brDelta = brEndMean - brStartMean;
	brFracUp = FractionRising(raw, nFrames);
	brSlope = SlopePerClock(raw, 0, nFrames);
	brSlope = brSlope * RateScale;

	// - - - variability and signal quality, on the corrected trace
	brTraceSd = SDOver(brCorr, 0, nFrames);
	brTraceMean = MeanOver(brCorr, 0, nFrames);
	brCv = NaN;
	if (brTraceMean > 0) brCv = brTraceSd / brTraceMean;
	brMax = MaxOver(brCorr, 0, nFrames);
	brMin = MinOver(brCorr, 0, nFrames);
	brSnr = NaN;
	if (brHaveF0 == 1) {
		if (!isNaN(brBaseSd)) {
			if (brBaseSd > 0) brSnr = (brMax - brF0) / brBaseSd;
		}
	}
	brRange = NaN;
	if (brHaveF0 == 1) brRange = (brMax - brMin) / brF0;

	// - - - the values, in the catalogue's order, then the accounting
	brF0Out = NaN;
	if (brHaveF0 == 1) brF0Out = brF0;

	tvOut = newArray(CatKey.length + 5);
	for (bk = 0; bk < CatKey.length; bk++) {
		brKey = CatKey[bk];
		brVal = NaN;
		if (brKey == "F0_Baseline_Intensity")    brVal = brF0Out;
		if (brKey == "Peak_Delta_F_over_F0")         brVal = brPeak;
		if (brKey == K_TimeToPeak)               brVal = brTtp;
		if (brKey == K_AUC)                      brVal = brAuc;
		if (brKey == K_RiseSlope)                brVal = brRise;
		if (brKey == K_DecayTau)                 brVal = brTau;
		if (brKey == "Decay_R_Squared")                  brVal = brR2;
		if (brKey == "Decay_Fit_OK")               brVal = brFitOk;
		if (brKey == "Plateau_Delta_F_over_F0")      brVal = brPlateau;
		if (brKey == "Event_Count")               brVal = EvCount;
		if (brKey == K_EventRate)                brVal = EvRate;
		if (brKey == K_Isi)                      brVal = EvMeanIsi;
		if (brKey == "Mean_Event_Amplitude")       brVal = EvMeanAmp;
		if (brKey == "Max_Event_Amplitude")        brVal = EvMaxAmp;
		if (brKey == "Duty_Cycle_Fraction")        brVal = EvDuty;
		if (brKey == K_LinearSlope)              brVal = brSlope;
		if (brKey == "Start_Mean_Intensity")                brVal = brStartMean;
		if (brKey == "End_Mean_Intensity")                  brVal = brEndMean;
		if (brKey == "End_Minus_Start_Intensity")            brVal = brDelta;
		if (brKey == "Fraction_Frames_Increasing") brVal = brFracUp;
		if (brKey == "Trace_SD")                  brVal = brTraceSd;
		if (brKey == "Trace_CV")                  brVal = brCv;
		if (brKey == "Signal_to_Noise_Ratio")    brVal = brSnr;
		if (brKey == "Baseline_SD")               brVal = brBaseSd;
		if (brKey == "Max_Minus_Min_over_F0")        brVal = brRange;
		if (brKey == K_BleachTau)                brVal = BleachTau;
		tvOut[bk] = brVal;
	}
	//The accounting values, in BuildColumnKeys' order
	tvOut[CatKey.length] = areaUm2;
	tvOut[CatKey.length + 1] = tvHad;
	tvOut[CatKey.length + 2] = 1;
	tvOut[CatKey.length + 3] = 0;
	tvOut[CatKey.length + 4] = BleachFitOk;
	return tvOut;
}

//How many points of a trace from start up to but not including stop have a value
function CountOver(trace, start, stop) {
	coN = 0;
	for (co = start; co < stop; co++) {
		if (!isNaN(trace[co])) coN++;
	}
	return coN;
}

/* The baseline range, as an EXCLUSIVE end index into the trace. Zero means
 * there is no baseline, which is not the same as a baseline of zero length -
 * every column that needs one reads NA rather than a number.
 *
 * Clamped to leave at least one frame after it. A baseline covering the whole
 * series would make F0 the mean of everything and every response zero.
 */
function BaselineStopFor(nFrames) {
	bsStop = BaselineFrames;
	if (bsStop > nFrames - 1) bsStop = nFrames - 1;
	if (bsStop < 1) return 0;
	return bsStop;
}

/* Divides the acquisition's own bleaching out of a trace, and says whether it
 * managed to.
 *
 * The curve is normalised to its value at frame 1, so the correction is 1 at the
 * start and grows with accumulated illumination: the trace is not rescaled, only
 * un-bent. F0 therefore means the same thing corrected and uncorrected, which is
 * what lets Bleach_Corrected sit beside the numbers as a flag rather than
 * requiring two different columns.
 *
 * THE FIT USES ILLUMINATION time, frame index times the interval (IlluminationAt).
 *
 * A failed correction leaves the trace RAW and sets Bleach_Corrected to 0 on that
 * row rather than dropping the cell. The flag is per row because the self-fit is
 * a per-cell decision by construction - it is applied only where the trace is
 * predominantly declining - so a run mixing corrected and uncorrected rows is
 * the expected outcome of that mode, not a fault. What must not happen is that
 * the mixture is invisible, and the column is what stops it being.
 */
function CorrectBleach(raw, refRaw, nFrames) {
	BleachFitOk = 0;
	BleachTau = NaN;
	//A COPY, not an alias. b = a aliases in this language [TESTED], and every
	//write below would otherwise land in the caller's raw trace.
	cbOut = Array.concat(newArray(0), raw);
	if (BleachMode == BLEACH_OFF) return cbOut;

	cbSrc = refRaw;
	if (BleachMode == BLEACH_SELF) {
		cbSrc = raw;
		/* The gate that stops the correction eating the measurement. A decay
		 * fitted to a trace that RESPONDS describes the response, and dividing
		 * it out removes exactly what was being measured. Only a predominantly
		 * declining trace is treated as bleaching.
		 */
		cbRise = FractionRising(raw, nFrames);
		if (isNaN(cbRise)) {
			BleachFailures++;
			return cbOut;
		}
		if (cbRise > TC_BLEACH_MONOTONE_MAX) {
			BleachFailures++;
			return cbOut;
		}
	}
	if (cbSrc.length < nFrames) {
		BleachFailures++;
		return cbOut;
	}

	cbOk = FitBleach(cbSrc, nFrames);
	if (cbOk == 0) {
		BleachFailures++;
		return cbOut;
	}
	cbAt0 = BleachFitValue(0);
	/* The whole curve has to stay positive, tested at its minimum. With a and b
	 * both positive the model decays monotonically, so the last frame IS the
	 * minimum - and a fitted offset below zero would put a sign change in the
	 * middle of the correction, flipping every frame past it.
	 */
	cbLast = BleachFitValue(nFrames - 1);
	cbBad = 0;
	if (cbAt0 <= 0)   cbBad = 1;
	if (cbLast <= 0)  cbBad = 1;
	if (cbBad == 1) {
		BleachFailures++;
		return cbOut;
	}

	for (cb = 0; cb < nFrames; cb++) {
		cbV = BleachFitValue(cb) / cbAt0;
		cbOut[cb] = raw[cb] / cbV;
	}
	BleachFitOk = 1;
	BleachTau = 1 / BleachFitB;
	return cbOut;
}

/* Fits a decay to the reference trace and remembers the curve so BleachFitValue
 * can be read per frame rather than the fit repeated per frame. Returns 1 when
 * the fit passed the same three-part gate the decay fit uses - a reference that
 * BRIGHTENS is not photobleaching, and that is what the sign tests say.
 */
function FitBleach(trace, nFrames) {
	//Through the frames with a value: every one but in a part (the section "masks")
	fbN = CountOver(trace, 0, nFrames);
	if (fbN < TC_MIN_FIT_FRAMES) return 0;
	fbX = newArray(fbN);
	fbY = newArray(fbN);
	fbAt = 0;
	for (fb = 0; fb < nFrames; fb++) {
		if (isNaN(trace[fb])) continue;
		fbX[fbAt] = IlluminationAt(fb);
		fbY[fbAt] = trace[fb];
		fbAt++;
	}
	Fit.doFit("Exponential with Offset", fbX, fbY);
	BleachFitA = Fit.p(0);
	BleachFitB = Fit.p(1);
	BleachFitC = Fit.p(2);
	fbR2 = Fit.rSquared;
	if (isNaN(fbR2))       return 0;
	if (fbR2 < FIT_MIN_R2) return 0;
	if (isNaN(BleachFitB)) return 0;
	if (BleachFitB <= 0)   return 0;
	if (isNaN(BleachFitA)) return 0;
	if (BleachFitA <= 0)   return 0;
	return 1;
}

//The fitted bleach curve at one frame, read back through the globals FitBleach
//set. Illumination time, matching the x the fit was made against.
function BleachFitValue(frameIndex) {
	bvX = IlluminationAt(frameIndex);
	bvV = BleachFitA * exp(-BleachFitB * bvX) + BleachFitC;
	return bvV;
}

/* Accumulated illumination. In frame-order mode it is simply the frame index,
 * and the fitted constant comes out in frames.
 */
function IlluminationAt(frameIndex) {
	if (FrameOrderOnly == 1) return frameIndex;
	return frameIndex * FrameIntervalS;
}

/* Crossings of F0 + k x baseline SD, with a refractory period so one broad peak
 * is not counted as many.
 *
 * Writes six globals rather than returning six numbers. The threshold and the
 * refractory window both reach the settings CSV, because an event count is
 * meaningless without them and neither is recoverable from the results file.
 *
 * COUNTED OVER THE WHOLE TRACE, not only after the baseline. The baseline range
 * is where the threshold comes from; it is not a stretch of the record that did
 * not happen. For spontaneous activity, where there is no treatment at all, the
 * first N frames are as much data as the last N.
 */
function CountEvents(corr, f0, baseSd, nFrames) {
	//NaN until there is a threshold to count against: with no baseline noise
	//nothing was counted, which is not the same as no events (0)
	EvCount = NaN;
	EvRate = NaN;
	EvMeanIsi = NaN;
	EvMeanAmp = NaN;
	EvMaxAmp = NaN;
	EvDuty = NaN;
	if (isNaN(f0))     return;
	if (f0 <= 0)       return;
	if (isNaN(baseSd)) return;
	if (baseSd <= 0)   return;

	ceThr = f0 + EventK * baseSd;
	ceOnsets = newArray(0);
	ceAmps = newArray(0);
	ceAbove = 0;
	ceLast = -1;
	ceOpen = -1;
	ceNAbove = 0;
	//The frames with a value, every one but in a part (the section "masks"): a
	//frame with none is not observed, so it neither ends a spike nor counts
	ceSeen = 0;

	for (ce = 0; ce < nFrames; ce++) {
		if (isNaN(corr[ce])) continue;
		ceSeen++;
		ceIs = 0;
		if (corr[ce] > ceThr) ceIs = 1;
		if (ceIs == 1) {
			ceNAbove++;
			if (ceAbove == 0) {
				//A rising crossing. It only opens a new event if the refractory
				//window since the last onset has elapsed - otherwise it is the
				//same event flickering across the threshold.
				ceNew = 0;
				if (ceLast < 0) ceNew = 1;
				else {
					if (ce - ceLast >= EventRefractoryFrames) ceNew = 1;
				}
				if (ceNew == 1) {
					ceOnsets = Array.concat(ceOnsets, ce);
					ceAmps = Array.concat(ceAmps, 0);
					ceOpen = ceAmps.length - 1;
					ceLast = ce;
				}
			}
			if (ceOpen >= 0) {
				ceA = (corr[ce] - f0) / f0;
				if (ceA > ceAmps[ceOpen]) ceAmps[ceOpen] = ceA;
			}
		}
		ceAbove = ceIs;
	}

	EvCount = ceOnsets.length;
	EvDuty = ceNAbove / ceSeen;
	//The observed span: per minute against a clock, per frame without one
	ceDen = ceSeen;
	if (FrameOrderOnly == 0) ceDen = ceSeen * FrameIntervalS / 60;
	if (ceDen > 0) EvRate = EvCount / ceDen;

	if (EvCount > 0) {
		ceSum = 0;
		ceMax = ceAmps[0];
		for (ck = 0; ck < ceAmps.length; ck++) {
			ceSum = ceSum + ceAmps[ck];
			if (ceAmps[ck] > ceMax) ceMax = ceAmps[ck];
		}
		EvMeanAmp = ceSum / ceAmps.length;
		EvMaxAmp = ceMax;
	}

	ceIsiSum = 0;
	ceIsiN = 0;
	for (ci = 1; ci < ceOnsets.length; ci++) {
		//Both onsets out of the array first - see the parse note in the dialogs
		ceThis = ceOnsets[ci];
		cePrev = ceOnsets[ci - 1];
		ceIsiSum = ceIsiSum + (ClockAt(ceThis) - ClockAt(cePrev));
		ceIsiN++;
	}
	if (ceIsiN > 0) EvMeanIsi = ceIsiSum / ceIsiN;
}

/* Mean of a slice of a trace, from index start up to but not including stop.
 * A NaN point is skipped, and a range with no number in it is NaN, never 0:
 * 0 reads as a measurement.
 */
function MeanOver(trace, start, stop) {
	moSum = 0;
	moN = 0;
	for (mo = start; mo < stop; mo++) {
		if (isNaN(trace[mo])) continue;
		moSum = moSum + trace[mo];
		moN++;
	}
	if (moN == 0) return NaN;
	return moSum / moN;
}

//Sample standard deviation, n-1. A noise estimate over few frames should read
//high rather than low, because everything keyed to it is a detection threshold.
function SDOver(trace, start, stop) {
	sdM = MeanOver(trace, start, stop);
	if (isNaN(sdM)) return NaN;
	sdS = 0;
	sdN = 0;
	for (sv = start; sv < stop; sv++) {
		if (isNaN(trace[sv])) continue;
		sdD = trace[sv] - sdM;
		sdS = sdS + sdD * sdD;
		sdN++;
	}
	if (sdN < 2) return NaN;
	return sqrt(sdS / (sdN - 1));
}

function MaxOver(trace, start, stop) {
	mxOut = NaN;
	for (mx = start; mx < stop; mx++) {
		if (isNaN(trace[mx])) continue;
		if (isNaN(mxOut)) mxOut = trace[mx];
		else {
			if (trace[mx] > mxOut) mxOut = trace[mx];
		}
	}
	return mxOut;
}

function MinOver(trace, start, stop) {
	mnOut = NaN;
	for (mn = start; mn < stop; mn++) {
		if (isNaN(trace[mn])) continue;
		if (isNaN(mnOut)) mnOut = trace[mn];
		else {
			if (trace[mn] < mnOut) mnOut = trace[mn];
		}
	}
	return mnOut;
}

/* Least-squares slope against the run's clock, computed by hand.
 *
 * NOT Fit.doFit("Straight Line"). Equation names are enumerable and must be
 * checked against the installed build rather than trusted to a literal [rulebook],
 * and a name this build does not carry aborts on the doFit line. Five lines of
 * arithmetic have no name to be wrong about, and this is called on every row.
 */
function SlopePerClock(trace, start, stop) {
	spN = 0;
	spSx = 0;
	spSy = 0;
	spSxx = 0;
	spSxy = 0;
	for (sp = start; sp < stop; sp++) {
		if (isNaN(trace[sp])) continue;
		spX = ClockAt(sp);
		spY = trace[sp];
		spN++;
		spSx = spSx + spX;
		spSy = spSy + spY;
		spSxx = spSxx + spX * spX;
		spSxy = spSxy + spX * spY;
	}
	if (spN < 2) return NaN;
	spDen = spN * spSxx - spSx * spSx;
	if (spDen == 0) return NaN;
	return (spN * spSxy - spSx * spSy) / spDen;
}

/* What fraction of the frame-to-frame steps go up. The trend family's shape
 * test, and the gate the self-fit bleach correction is decided on. A step is
 * from one frame with a value to the next with one: every next frame but in a
 * part, where a frame with no pixel is passed over (the section "masks").
 */
function FractionRising(trace, nFrames) {
	frUp = 0;
	frN = 0;
	frPrev = -1;
	for (fr = 0; fr < nFrames; fr++) {
		if (isNaN(trace[fr])) continue;
		if (frPrev >= 0) {
			frN++;
			if (trace[fr] > trace[frPrev]) frUp++;
		}
		frPrev = fr;
	}
	if (frN == 0) return NaN;
	return frUp / frN;
}

/* The eight clock-dependent column names, and the two scale factors that go
 * with them. Resolved once from the mode, held in variables rather than written
 * as literals in two places - the catalogue and the row builder both need them,
 * and a literal typed twice is a column that silently never gets a value.
 */
function ResolveColumnNames() {
	if (FrameOrderOnly == 1) {
		K_TimeToPeak  = "Time_to_Peak_frames";
		K_AUC         = "AUC_frames";
		K_RiseSlope   = "Rise_Slope_per_frame";
		K_DecayTau    = "Decay_Tau_frames";
		K_LinearSlope = "Linear_Slope_per_frame";
		K_EventRate   = "Event_Rate_per_frame";
		K_Isi         = "Mean_Inter_Event_Interval_frames";
		K_BleachTau   = "Bleach_Tau_frames";
		//A slope is already per frame, and a rate is already per frame
		RateScale = 1;
		ClockUnit = "frames";
		return;
	}
	K_TimeToPeak  = "Time_to_Peak_s";
	K_AUC         = "AUC_s";
	K_RiseSlope   = "Rise_Slope_per_s";
	K_DecayTau    = "Decay_Tau_s";
	K_LinearSlope = "Linear_Slope_per_min";
	K_EventRate   = "Event_Rate_per_min";
	K_Isi         = "Mean_Inter_Event_Interval_s";
	K_BleachTau   = "Bleach_Tau_s";
	//The trend slope is reported per MINUTE, so a per-second slope is scaled
	RateScale = 60;
	ClockUnit = "seconds";
}

/* Every column the operator may choose, in the order it is written.
 *
 * FOUR PARALLEL ARRAYS AND ONE ANSWER. The dialog, the getter, the column list
 * and the settings record all walk the SAME arrays, so a checkbox and the column
 * it turns on cannot drift apart - which is the one failure a hand-paired
 * adder/getter list has to carry a warning about. Adding a measurement is one
 * line here and one branch in BuildRow, and nothing else.
 *
 * ⚠ ORDER IS PART OF THE OUTPUT. The app treats every column right of Label as a
 * measurement and keeps them in file order, so this sequence is the order they
 * appear in the measurement dropdown. It is also the order the dialog asks them
 * in, so the list the operator ticked and the list they scroll are one list.
 *
 * Built AFTER the setup window, because the clock mode renames eight of these.
 */
function BuildMeasurementCatalog() {
	CatKey     = newArray(0);
	CatLabel   = newArray(0);
	CatHead    = newArray(0);
	CatDefault = newArray(0);

	AddCatalog("F0_Baseline_Intensity", "F0 - the baseline average, in raw brightness",
		"Size and timing of the response (against F0)", 1);
	AddCatalog("Peak_Delta_F_over_F0", "Biggest response reached", "", 1);
	AddCatalog(K_TimeToPeak, "How long it took to get there", "", 1);
	AddCatalog(K_AUC, "Area under the curve - size and duration together", "", 1);
	AddCatalog(K_RiseSlope, "How fast it rose", "", 0);
	AddCatalog(K_DecayTau, "How fast it came back down (tau, not a half-time)", "", 1);
	AddCatalog("Decay_R_Squared", "How well that decay curve fitted (R squared)", "", 1);
	AddCatalog("Decay_Fit_OK", "Whether the decay fit was trusted (1 = yes)", "", 1);
	AddCatalog("Plateau_Delta_F_over_F0", "The level it settled back to", "", 0);

	AddCatalog("Event_Count", "How many spikes", "Repeated spikes or oscillations", 0);
	AddCatalog(K_EventRate, "How often they came", "", 0);
	AddCatalog(K_Isi, "Average spacing between them", "", 0);
	AddCatalog("Mean_Event_Amplitude", "Average spike size", "", 0);
	AddCatalog("Max_Event_Amplitude", "Biggest spike size", "", 0);
	AddCatalog("Duty_Cycle_Fraction", "Share of the recording spent above threshold", "", 0);

	AddCatalog(K_LinearSlope, "Overall slope across the whole recording",
		"Drift across the recording (raw brightness, before any fading correction)", 1);
	AddCatalog("Start_Mean_Intensity", "Average brightness at the start", "", 1);
	AddCatalog("End_Mean_Intensity", "Average brightness at the end", "", 1);
	//Off by default on purpose. It cannot tell a transient that returned to
	//baseline from a cell that never responded, and it is the number everybody
	//reaches for first.
	AddCatalog("End_Minus_Start_Intensity", "End minus start (the least reliable readout here)", "", 0);
	AddCatalog("Fraction_Frames_Increasing", "Share of steps that went up rather than down", "", 0);

	AddCatalog("Trace_SD", "How much the whole trace scatters",
		"Signal quality, and how far to trust the rest of the row", 1);
	AddCatalog("Trace_CV", "That scatter relative to the average brightness", "", 0);
	AddCatalog("Signal_to_Noise_Ratio", "Signal to noise - the peak against the baseline noise", "", 1);
	AddCatalog("Baseline_SD", "How noisy the baseline was", "", 1);
	AddCatalog("Max_Minus_Min_over_F0", "Brightest minus dimmest, against F0", "", 0);

	//Defaults on only when a correction was actually chosen - an always-NA
	//column is a column nobody can plot
	bmTau = 0;
	if (BleachMode != BLEACH_OFF) bmTau = 1;
	AddCatalog(K_BleachTau, "How fast the sample faded",
		"Fading from the imaging", bmTau);

	/* Each readout's three boxes as the window opens: its Total ticked where it
	 * opens ticked, and all three in a mask, as every routine's readouts open
	 * (TimecourseAppliedColumns may then open them on applied settings)
	 */
	CatOpen = newArray(CatKey.length);
	for (bo = 0; bo < CatKey.length; bo++) {
		CatOpen[bo] = "0,0,0";
		if (CatDefault[bo] == 1) {
			CatOpen[bo] = "1,0,0";
			if (MeasureMask != "") CatOpen[bo] = "1,1,1";
		}
	}
}

/* A catalogue entry's descriptor on the measurements sheet, by its column's
 * name, in every readout's form (guidelines, Operator windows): the name, what
 * it means in plain words, then how it is measured, with no closing period, no
 * semicolon and no em dash. Read by key, so the clock's names (K_*) find
 * theirs.
 */
function TimecourseMeasureText(tmtKey) {
	tmtOut = "";
	if (tmtKey == "F0_Baseline_Intensity") tmtOut = "The brightness before the response, which the responses below are measured against. The average raw brightness over the baseline frames";
	if (tmtKey == "Peak_Delta_F_over_F0") tmtOut = "How big the response got, 0.5 being half again as bright. The highest rise above F0 after the baseline, as a share of F0";
	if (tmtKey == K_TimeToPeak) tmtOut = "How long the response took to peak. The time from the end of the baseline to that peak";
	if (tmtKey == K_AUC) tmtOut = "Size and duration together, so a big brief response and a small long one can match. The area under the rise above F0 from the end of the baseline";
	if (tmtKey == K_RiseSlope) tmtOut = "How fast the response rose. The straight-line slope of the rise above F0, from the end of the baseline to the peak";
	if (tmtKey == K_DecayTau) tmtOut = "How fast the response came back down, times 0.693 for the half-time. The time constant of the curve fitted to the fall after the peak";
	if (tmtKey == "Decay_R_Squared") tmtOut = "How closely the fitted fall follows the trace, from 0 to 1. The R squared of that fit";
	if (tmtKey == "Decay_Fit_OK") tmtOut = "Whether the decay time can be trusted, so read it first. 1 when the fit passed every test, 0 when not";
	if (tmtKey == "Plateau_Delta_F_over_F0") tmtOut = "The level the response settled back to. Where the fitted fall levels off, as a share of F0";
	if (tmtKey == "Event_Count") tmtOut = "How many spikes. Each rise above the spike threshold set in the settings window, counted once within the ignore window";
	if (tmtKey == K_EventRate) tmtOut = "How often the spikes came. Their count over the time actually observed";
	if (tmtKey == K_Isi) tmtOut = "How far apart the spikes came. The average time from one spike's start to the next";
	if (tmtKey == "Mean_Event_Amplitude") tmtOut = "The average spike size. Each spike's highest rise above F0 as a share of F0, averaged";
	if (tmtKey == "Max_Event_Amplitude") tmtOut = "The biggest spike. The tallest spike's rise above F0, as a share of F0";
	if (tmtKey == "Duty_Cycle_Fraction") tmtOut = "How much of the recording was spent spiking, from 0 to 1. The share of frames above the spike threshold";
	if (tmtKey == K_LinearSlope) tmtOut = "The overall drift. The straight-line trend of the raw trace across the whole recording";
	if (tmtKey == "Start_Mean_Intensity") tmtOut = "The brightness at the start. The average raw brightness over the first frames";
	if (tmtKey == "End_Mean_Intensity") tmtOut = "The brightness at the end. The average raw brightness over the last frames";
	if (tmtKey == "End_Minus_Start_Intensity") tmtOut = "The change from start to end. A response that came back to baseline gives the same value as no response. End_Mean_Intensity minus Start_Mean_Intensity";
	if (tmtKey == "Fraction_Frames_Increasing") tmtOut = "How steadily the trace climbed, from 0 to 1. The share of frame-to-frame steps that went up";
	if (tmtKey == "Trace_SD") tmtOut = "How much the whole trace scatters. The standard deviation of every frame";
	if (tmtKey == "Trace_CV") tmtOut = "That scatter relative to how bright the trace is. Trace_SD over the trace's average brightness";
	if (tmtKey == "Signal_to_Noise_Ratio") tmtOut = "How far the peak stands above the noise. The peak's rise above F0 over the baseline's standard deviation";
	if (tmtKey == "Baseline_SD") tmtOut = "How noisy the baseline was. The standard deviation of the baseline frames";
	if (tmtKey == "Max_Minus_Min_over_F0") tmtOut = "The whole range of the trace against F0. The brightest frame minus the dimmest, as a share of F0";
	if (tmtKey == K_BleachTau) tmtOut = "How fast the sample faded from the imaging. The time constant of the fitted fading curve";
	if (tmtOut == "") return "";
	return tmtKey + ": " + tmtOut;
}

function AddCatalog(key, label, head, def) {
	CatKey     = Array.concat(CatKey, key);
	CatLabel   = Array.concat(CatLabel, label);
	CatHead    = Array.concat(CatHead, head);
	CatDefault = Array.concat(CatDefault, def);
}

/* The per-frame series, long format - one row per cell per channel per frame.
 * One file rather than one per cell: a folder of hundreds of small CSVs is not
 * something anyone plots, and this one opens straight into any tool.
 *
 * IN A MASK every part measured has its trace here too, after the selection's,
 * its Region saying which (Total, In mask, Outside mask), and NaN on a frame
 * where the part has no pixel.
 *
 * Built into one string and appended once per channel rather than once per
 * frame (the block's ExtraFileRow). File.append opens, writes and closes on
 * every call, so a 300-frame series would otherwise pay that 300 times per
 * channel. Nothing when no traces file is written.
 */
function WriteTraceRows(chNum, wtPart, raw, corr, dff, nFrames) {
	if (TracePath == "") return;
	//Quoted once and reused: CsvText returns a string, and a string-returning
	//call may not lead a concatenation
	wtLabel = MakeLabel(chNum, 1, CleanName);
	wtLabel = CsvText(wtLabel);
	wtRegion = "";
	if (MeasureMask != "") {
		wtWords = newArray("Total", "In mask", "Outside mask");
		wtRegion = "," + wtWords[wtPart];
	}
	wtRows = newArray(0);
	wtRowN = 0;
	for (wt = 0; wt < nFrames; wt++) {
		wtRows[wtRowN] = wtLabel + "," + d2s(wt + 1, 0) + "," + d2s(ClockAt(wt), 4) + wtRegion
			+ "," + d2s(raw[wt], 4) + "," + d2s(corr[wt], 4)
			+ "," + d2s(dff[wt], 6);
		wtRowN++;
	}
	//Each row a list element, joined once: a string added to row by row is copied whole at every add
	wtJoined = "";
	if (wtRowN > 0) wtJoined = String.join(Array.trim(wtRows, wtRowN), "\n");
	ExtraFileRow(TracePath, wtJoined);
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
 * need kept and what ImageJ can use, in bytes. Frame4DCopies and Frame4DMasks
 * are this program's per-frame work for Need4DBytes: Intensity 3D's regions
 * and montages hold the frame, a flat copy of each channel and a working copy
 * (three copies of a frame's channels at most), and its three regions, their
 * three flat copies, a mask frame and a spare (eight 8-bit stacks of a frame's
 * planes), and with Per object the frame's labels, the outline made 0/1,
 * their product and its flat copy, four 16-bit stacks (eight more). The 4D
 * labels a Per object run also holds whole, beside the 0/255 mask, are within
 * Need4DBytes' three bytes a voxel for a mask: the 0/255 mask (1) and the
 * 16-bit labels (2). MEMORY_4D_SHARE is the share of ImageJ's free memory a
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
var Frame4DCopies = 3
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
//1 when the first selection's background reads, so the box is offered (I4SurveyBackground)
var I3HasBackground = 0
//The operator's answer: 1 takes each frame's background off (I3BackgroundRead)
var I3Subtract = 0
//Each region's voxels on the frame measured now, Total, In and Outside (I3Regions)
var I3PartVox = newArray(3);

//A harness's answer to the sheet, "" for the operator (SetupDialog)
var Intensity3DTSetupScripted = ""
//1 when Intensity3DTRepeatApply answered the sheet (Repeat analysis)
var RepeatRun = 0
/* What the sheet opens on when Repeat analysis applied settings to this
 * experiment (Intensity3DTAppliedDefaults). AppliedOn 0 opens it as ever
 */
var AppliedOn = 0
var AppliedTicks
var AppliedBackground = 1
var AppliedLine = ""
var AppliedReads = newArray(0);
var AppliedOutput = ""
var AppliedOverTime = ""
var AppliedClock = ""
var AppliedIntervalS = -1

/* The sheet's answers: the channels (MeasureThis, indexed by channel number
 * minus one), how many, what the run writes (OutputKind, "population" or
 * "traces"), the readouts' boxes (ReadTicks, one "1,0,1" per readout) and the
 * summaries ticked (OverTimeTick, eight 1s and 0s)
 */
var MeasureThis
var ActiveChannels = 0
var OutputKind = "population"
var OverTimeTick = ""
//Where the time traces go, "" when none are written (StartTraceFile)
var TracePath = ""
/* Per object (I4Objects): the per-object file's path, "" for none
 * (ExtraFileStart), and the rows it holds; the kind of the selection's 4D
 * labels open now (OpenSelectionLabels: 1 labels, 2 a 0/255 file, 0 none), the
 * frame and its time a row carries, and the 3D labelling's root for a
 * harness (Objects3DLoad), which the routine leaves ""
 */
var ObjectPath = ""
var ObjectRows = 0
//The object rows of the series being measured, a frame each, how many, and the frame being written (MeasureOne)
var I4Held = newArray(0)
var I4HeldRows = 0
var I4HeldAt = 0
var SeriesLabelKind = 0
var I4FrameText = ""
var Objects3DRoot = ""
/* The readouts, one entry per readout in the sheet's order and the columns'
 * (BuildIntensity3DTReadouts): the column stem, the row's name, the section
 * heading over it ("" for none), its descriptor, and its boxes as they open
 * with no mask and with one
 */
var ReadCol
var ObjCol
var ReadLabel
var ReadHead
var ReadText
var ReadOn
var ReadOnMask
var ReadTicks
/* The columns (BuildColumnKeys): each column's name, readout, part and
 * summary; the parts some readout is ticked for; the readouts ticked in any
 * part
 */
var ColKeys
var ColRead
var ColPart
var ColSum
var PartWant
var ReadAny
/* The series open now (MeasureOne): every readout of every part of every
 * channel on every frame, TraceFrames a block (I4TraceAt), NaN where none; the
 * In and Outside parts' voxel counts frame by frame (PartPixels, a block of
 * PartFrameCount frames a part, Timecourse's layout); each frame's time
 * (I4Clock); the fixed column's volume in cubic microns (ColumnVolume)
 */
var TraceVals
var TraceFrames = 0
var PartPixels
var PartFrameCount = 0
var I4Clock
var ColumnVolume = 0
/* OVER TIME, SUMMARIES OR KINETICS: the sheet's pick in
 * its words. Summaries summarises Intensity 3D's five readouts over the
 * frames; Kinetics reads the mean intensity's trace through every plane by
 * Timecourse's own code (TraceValues and what it calls, copied byte for byte)
 */
var OVER_SUMMARIES = "Summaries"
var OVER_KINETICS = "Kinetics"
var OverMode = "Summaries"
//A harness's answer to the kinetics sheet, "" for the operator (I4KineticsDialog)
var Intensity3DTKineticsScripted = ""
/* Timecourse's settings under its own names, which its copied code reads: the
 * baseline's frames, a spike's threshold in baseline noise, the frames a new
 * spike is ignored within, the frames averaged at each end, the fading
 * correction and its channel (0 for none), and the traces it could not correct
 */
var BaselineFrames = 10
var EventK = 3
var EventRefractoryFrames = 5
var TrendWindowFrames = 5
var BLEACH_OFF = "Do not correct"
var BLEACH_CHAN = "Use a channel that does not respond"
var BLEACH_SELF = "Fit each trace on its own"
var BleachMode = "Do not correct"
var BleachChannel = 0
var BleachFailures = 0
/* Timecourse's catalogue (BuildMeasurementCatalog): each readout's column stem,
 * label, section heading, default, boxes as the sheet opens and as answered;
 * each kinetic column's catalogue entry (ColCat, CatKey.length + k for
 * TraceValues' accounting value k, I4KineticColumnKeys)
 */
var CatKey
var CatLabel
var CatHead
var CatDefault
var CatOpen
var CatTicks
var ColCat
//The eight stems the clock names and the clock's unit (ResolveColumnNames)
var K_TimeToPeak = ""
var K_AUC = ""
var K_RiseSlope = ""
var K_DecayTau = ""
var K_LinearSlope = ""
var K_EventRate = ""
var K_Isi = ""
var K_BleachTau = ""
var ClockUnit = ""
//Timecourse's fixed gates, its values (its header says what each guards)
var FIT_MIN_R2 = 0.5
var FIT_MAX_HALF_SHARE = 1
var FIT_MIN_RESOLVED = 0.05
var TC_MIN_BASELINE_FRAMES = 3
var TC_MIN_FIT_FRAMES = 4
var TC_BLEACH_MONOTONE_MAX = 0.35
//CountEvents' six values
var EvCount = 0
var EvRate = 0
var EvMeanIsi = 0
var EvMeanAmp = 0
var EvMaxAmp = 0
var EvDuty = 0
//Traces whose baseline is shorter than TC_MIN_BASELINE_FRAMES, so no noise
var ShortBaselines = 0
//The decay fits not trusted, of them the unfinished, and the decays too fast to time
var FitsRejected = 0
var FitsUnfinished = 0
var FitsTooFast = 0
//The fitted fading curve, held between FitBleach and BleachFitValue
var BleachFitA = 0
var BleachFitB = 0
var BleachFitC = 0
var BleachFitOk = 0
var BleachTau = 0
/* What the sheets open on when applied settings carry Kinetics
 * (Intensity3DTAppliedDefaults): the pick, the numbers (-1 for none), the
 * fading correction and its channel, and the kinetic readouts as written,
 * "<column>:1,0,0;...", matched to the catalogue on the kinetics sheet
 */
var AppliedOverMode = ""
var AppliedBaseFrames = -1
var AppliedEventK = -1
var AppliedRefractory = -1
var AppliedTrend = -1
var AppliedBleachMode = ""
var AppliedBleachChannel = -1
var AppliedKinetics = ""
/* What the sheet says the run will take (I4Reference, I4NeedsText): the
 * reference selection's place, how long it took to open and how long one
 * frame's work on one channel took on it, in milliseconds
 */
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
var RowsExpected = 0
var FramesMeasured = 0
var PassMs = 0
//Selections skipped because their background does not read while it is taken off
var NoBackground = 0
var BackgroundSkipNames = ""
//The series measured by their FluoroMAP.Field.Drift stamp (the block's DriftStateOf)
var DriftRegistered = 0
var DriftPartly = 0
var DriftUnmeasured = 0
var DriftOff = 0
var DriftNone = 0

//The program's name, which its folder and files are named from (the
//measurement block's MeasureFolderName): _Measurement - Intensity 3D T, _Intensity 3D T Results.csv
var MeasureName = "Intensity 3D T";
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
