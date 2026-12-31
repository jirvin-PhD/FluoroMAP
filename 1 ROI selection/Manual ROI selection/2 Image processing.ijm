//////////////////////////////////////////////////////////////////////////////
// FluoroMAP - 2 Image processing (manual ROI path)
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// A pass over the images Setup prepared (each condition's Temp/Prepared images/:
// flat-field corrected, aligned, joined into time series, what Setup excluded
// left out):
//   FileOpener()        builds the measurement composite and the flattened RGB
//                       reference image the operator traces on in macro 3
//
// The manifest is not shuffled. This stage is fully automated - there is no
// operator judgement to blind - and a deterministic order keeps the per-image
// logs readable. What the manifest buys here is resume.
//
// Formatting mirrors '1 Setup.ijm'.
//////////////////////////////////////////////////////////////////////////////

/////////////////////////// initialize variables ////////////////////////////
// Declared at the top: every one of these is written in one function and read
// in another, which without `var` are unrelated locals. Path, ImagesFolder and
// CompositeImagesFolder in particular are set in the file loop and read by
// Save(), so they must be declared at file scope.
// Paths and file handling
	var FilePath;
	var FileType;
	var StoredParameters;
	var ROISelectionType;
	//Set by SettleBranch when this run switches the experiment's branch, made and cleared by PrepareRun
	var BranchSwitched = 0;
	//A repeat's notices for the end-of-run message (RunNotice, IpRepeatNote), "" outside one
	var RepeatNotes = "";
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
	var CompositeImagesFolder;
	var path;
	//Where BuildManifest found a condition's images - its Temp/Prepared images/
	var SourceFolder;
	var SourceType;
	var SourceIsPipeline;

/* Manifest and resume. The order is fixed once and written to disk; nothing
 * re-derives it afterwards. Progress is an append-only sidecar, merged into the
 * manifest as a column when the stage finishes, so a crash costs at most the
 * image that was open.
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
	var ChannelUsed;
	var UsedChannelCount = 0;
	/* Read by WriteProcessingTrail, which is a DIFFERENT function from the
	 * ReportCompletion that sets it - without this declaration that assignment
	 * creates a local and the trail then reads an undefined name, which throws
	 * [rulebook, Variables and scope].
	 */
	var ProcessedOutputs = 0;
	//1 when ReportCompletion is only showing a finished run's numbers again: its
	//count and its trail entry are on disk already (TrailWrittenSinceManifest)
	var ReportRecorded = 0;
	var TrailStarting = 0;
	//Display color per original channel number, chosen in Setup's channel table
	//and read from the config. See the channel color section.
	var ChannelColor;
	/* Each config channel's press (BrightPressRange), 0 the pipeline's stretch:
	 * the reference Draw ROIs opens at and the display every saved selection
	 * carries. Chosen on the display screen; see the reference image brightness
	 * section.
	 */
	var ReferenceBrightness = newArray(0);
	//1 once the brightness screen has been asked before PrepareRun - see the main body
	var DisplayAskedEarly = 0;
	/* Per slot of the reference, its range at every press from the darkest, as
	 * the display window's lo and hi lists, and its brightest press - see
	 * ChannelProcessor. RenderKeep 1 makes ChannelProcessor's snapshot keep the
	 * composite it was painted from, for the window to repaint.
	 */
	var RefStepLo = newArray(0);
	var RefStepHi = newArray(0);
	var RefStepTop = newArray(0);
	var RenderKeep = 0;
	//The display window: Thresholding windows.js, read from the root the menu passes
	var WINDOWS_REL = "1 ROI selection/Automated ROI selection/Thresholding windows.js";
	var WindowsSource = "";
	//A harness's answers to the display window, as SmartRound takes them; "" for none
	var DisplayScripted = "";
	//The display window's buttons
	var DISPLAY_NEXT = "View new image";
	var DISPLAY_DONE = "Finished, process all images with current display";
	var DISPLAY_BRIGHTER = "Increase brightness";
	var DISPLAY_DARKER = "Decrease brightness";
	var DISPLAY_RESET = "Reset";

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


	/* What the outlines are drawn around, a token Draw ROIs stamps on every
	 * selection: Cell, Nucleus or Other, and "" on the FRAP path, which draws
	 * none. This macro's first question (AskOutlinesDrawnAround) on a run with
	 * nothing processed; read from the config on a resumed one.
	 */
	var SegmentedObject = "";
	//Set once the first question is answered this run - see its second call site
	var OutlinesAsked = 0;
	//The first question's fourth answer, bound to its label and compared against it
	var OUTLINE_FRAP = "Nothing: FRAP or FDAP series";

	/* FRAP / FDAP. Set up by this macro's first question, and the shape doubles
	 * as the switch - "Disabled" is an ordinary experiment. FrapEnabled is
	 * derived once in ReadSettingsFile rather than re-tested at each site, so
	 * every branch in this macro asks the same question the same way.
	 *
	 * A size of 0 means "detect it and reuse it". The detected value is patched
	 * straight back into the config, the way ChannelColor is, so a resumed run
	 * cannot re-detect from a different first image.
	 */
	var BleachShape = "Disabled";
	var BleachRadiusUm = 0;
	var BleachWidthUm = 0;
	var BleachHeightUm = 0;
	/* THE SIZES THE SETUP WAS GIVEN, kept apart from the ones above, which the
	 * batch overwrites with what it measured where the setup said 0 (a repeat
	 * measures each replicate's own region, so its repeat
	 * settings carry these, never a size measured on another experiment's
	 * images). Written with the rest by WriteOutlineSettings; a config written
	 * before them reads the sizes above.
	 */
	var BleachRadiusSetUm = 0;
	var BleachWidthSetUm = 0;
	var BleachHeightSetUm = 0;
	//Original channel number, resolved through ActualChannel at every use
	var BleachChannel = 0;
	var FrapEnabled = 0;
	/* 1 asks the operator to draw an extracellular background region on each
	 * series in Draw ROIs, which reads it; asked and written here, with the
	 * shape (FrapSetupDialog).
	 */
	var FrapBackgroundRegion = 0;
	/* Thresholding, chosen against a live preview (FrapCheckLoop) and honoured here.
	 * Two methods rather than one because they answer different questions on
	 * different images: the spot is found on a DIFFERENCE image, which is
	 * bimodal by construction, and the reference is found on a prebleach
	 * average, which is the ordinary cell-versus-background problem.
	 *
	 * Neither is hard-coded, for the reason the nuclei method is not: an
	 * auto-threshold that suits one dataset need not suit the next, and a
	 * literal here would be a segmentation decision nobody could see or change.
	 */
	var FrapSpotThreshold = "Otsu";
	var FrapUnexcitedThreshold = "Triangle";
	//Rolling ball radius in microns for the unexcited-region threshold, 0 = off
	var FrapUnexcitedRollingUm = 0;
	//Rolling ball radius in microns for the reference threshold only, 0 = off

	/* Written by FrapDetect, read by FrapApplyRegion and by the diagnostics row.
	 * Units are in the names because two of them are not what the ImageJ call
	 * that produced them returns: Analyze Particles hands back a CALIBRATED
	 * centroid and area, and the ROI calls that consume them take pixels.
	 */
	var FrapFound = 0;
	//Why detection refused, empty when it did not. Carried into the skip CSV so
	//a dropped image says which test it failed rather than only that it failed.
	var FrapReject = "";
	var FrapBleachFrame = 0;
	//How many frames precede the excitation. The double normalisation divides by
	//prebleach intensity, so this is what the measurement routine averages over.
	var FrapPreFrames = 0;
	var FrapCentroidXPx = 0;
	var FrapCentroidYPx = 0;
	var FrapAreaUm2 = 0;
	/* Mean inside the detected region either side of the event. Their ratio is
	 * the bleach depth, and its sign is the direction - which the measurement
	 * routine derives per channel rather than inheriting from here.
	 */
	var FrapPreMean = 0;
	var FrapPostMean = 0;
	//Total frames in the series, recorded so the CSV says how long it was
	var FrapSeriesFrames = 0;
	var FrapFrameW = 0;
	var FrapFrameH = 0;

	/* Detection tunables. Constants at the head rather than dialog fields: they
	 * are choices about what counts as an event, not per-experiment settings,
	 * and a screen with three more numbers on it teaches nobody which matter.
	 *
	 * FRAP_EVENT_FACTOR - how many times the median frame-to-frame change a
	 * transition must exceed before it counts as the excitation. Raise it if
	 * ordinary drift is being detected as an event; lower it if a genuinely
	 * shallow bleach is being missed. A bleach is normally orders of magnitude
	 * above the median, so 5 is deliberately loose.
	 *
	 * FRAP_MIN_AREA_UM2 - the smallest thing that can be a bleach region. Its
	 * job is single-speck rejection, not size gating.
	 *
	 * FRAP_RADIUS_TOL - the factor in RADIUS a detected region may differ from
	 * the declared one before it is refused. 2 is a factor of 4 in area, which
	 * is wide - it exists to catch a cell edge or a speck, not to police the
	 * bleach.
	 */
	var FRAP_EVENT_FACTOR = 5;
	var FRAP_MIN_AREA_UM2 = 0.5;
	var FRAP_RADIUS_TOL = 2;
	/* Median radius on the excursion image, in pixels, before it is thresholded.
	 * 0 turns it off. Small on purpose - it is there to kill single-pixel
	 * extremes that Max and Min amplify, not to smooth the region away.
	 */
	var FRAP_SPOT_MEDIAN_PX = 2;

	/* THERE IS NO MARGIN CONSTANT, AND THAT IS A DECISION RATHER THAN AN
	 * OMISSION. Only the excited region itself is taken out of the reference.
	 *
	 * A margin was built and removed once the arithmetic was done. The molecules
	 * that enter the spot come out of the rest of the cell, so at FULL recovery
	 * the reference has given up the whole bleach deficit - for a 2 um spot in a
	 * 300 um^2 cell at 70% depth, about 3% of the reference. At t1/2, half that.
	 * Averaging over a whole cell also makes it not matter WHERE in the cell
	 * those molecules came from: the mean is total signal over area, and the
	 * total deficit is the same however it is arranged. So a margin only shifts
	 * the timing of a one-and-a-half percent effect.
	 *
	 * The effect is not always small: it scales with spot area over reference
	 * area, so a spot covering a third of the cell puts a third-sized dip in the
	 * reference. That case is REPORTED rather than guarded - RefSpotRatio in
	 * the diagnostics says when it matters, which a fixed margin could not.
	 */
	//Smallest usable automatic reference, in pixels. Below this the region is
	//too small to average meaningfully and no reference is written at all.
	var FRAP_UNEXCITED_MIN_PX = 200;

	//Set by FrapBuildUnexcitedMask, reported in the diagnostics row
	var FrapUnexcitedAreaPx = 0;
	var FrapUnexcitedMean = 0;
	var FrapUnexcitedWholeField = 0;
	//Radius of the disc FrapBuildUnexcitedMask actually cleared, in pixels
	var FrapUnexcitedHoleRPx = 0;
	//And, for a Rectangle, the rectangle it cleared too (0 for every other shape)
	var FrapUnexcitedHoleWPx = 0;
	var FrapUnexcitedHoleHPx = 0;
	//Pixel width in force on the image being detected, kept so the diagnostics
	//row can convert the calibrated spot area back into pixels
	var FrapPixW = 1;
	//The radius actually applied, after the config value or the detected one
	//has been resolved. Recorded per image so a drifting acquisition is visible.
	var FrapAppliedRadiusUm = 0;


// Run state
	var ImagesProcessed = 0;
	var ImagesSkipped = 0;
	/* THE MEMORY ONE FIELD NEEDS (the memory and disk checks; ManualFieldNeedBytes),
	 * fitted to the pass measured at forced 16 MB and 1 MB G1
	 * regions, and a plane of 4608 x 4608 and series of 150 and 400 frames at
	 * 16 MB, every need at or above what the pass held and within a tenth of
	 * it: the field's pixels times MANUAL_NEED_FIELD, what each further MB of
	 * a series held up to 2.4 GB (1.129), and its plane's 32-bit working
	 * copies times MANUAL_NEED_PLANE (ChannelProcessor's channel copies, merge
	 * and RGB image: 770 MB for a 600 MB series, 2034 MB for a 216 MB plane of
	 * 6144 x 6144, at 16 MB regions), and NEED_REGIONS of G1's whole regions
	 * (HeapRegionBytes, none under another collector).
	 * The fields left out as too large, and the largest one's need
	 */
	var MANUAL_NEED_FIELD = 1.14;
	var MANUAL_NEED_PLANE = 11.15;
	var NEED_REGIONS = 5;
	var MemorySkipped = 0;
	var MemorySkippedNeed = 0;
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

/* Binary polarity and fill color are pinned once. Clear and Clear Outside fill
 * with the background color, not with zero, and Convert to Mask reads Binary
 * Options persisted from previous sessions unless they are set explicitly.
 */
setOption("BlackBackground", true);
run("Options...", "iterations=1 count=1 black");
setBackgroundColor(0, 0, 0);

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
SettleBranch("Manual");

/* THE BRIGHTNESS SCREEN COMES FIRST. It needs no
 * processing, so it is asked the moment the operator starts, and the loop
 * runs behind it. Only for a run with nothing
 * processed on disk: a resumed run keeps the brightness its finished half was
 * built at, and is settled where it always was, after PrepareRun and the colors
 * (TuneReferenceBrightness). NothingProcessedYet asks PrepareRun's question
 * without its dialogs, so the two cannot disagree. On a fresh run the colors
 * have nothing to settle, so the snapshot is built in Setup's colors either
 * way. After the upstream checks above, which can stop the run.
 */
/* WHAT THE OUTLINES ARE DRAWN AROUND IS THE FIRST QUESTION, ahead of the
 * brightness (one Setup for both branches), with the FRAP / FDAP setup as its fourth answer
 * - see AskOutlinesDrawnAround.
 *
 * A RESUMED RUN WHOSE CONFIG HOLDS NO ANSWER IS ASKED TOO: the experiment chosen
 * again in the main menu, which replaces the config, then Setup run. Its
 * finished half's answer is gone with the old config, and going on with none
 * would process the rest with nothing to stamp and no FRAP path, which Draw
 * ROIs then refuses. On the manifest's own entries, which NothingProcessedYet
 * read.
 */
DisplayAskedEarly = 0;
dfFresh = NothingProcessedYet();
if (dfFresh) {
	PreviewCandidatesFromSources();
	AskOutlinesDrawnAround();
	TuneReferenceBrightness();
	DisplayAskedEarly = 1;
}
oaNone = OutlinesUnanswered();
if (oaNone) AskOutlinesDrawnAround();

/* The darkfield set against the images' own backgrounds, again here, where its
 * dark level is stamped on every cell. A notice, never a stop - see
 * DarkSetNote; a darkfield folder chosen since Setup prepared the images is
 * refused above (PreparedGate).
 */
dsNote = DarkSetNote();
//In a repeat, a note under the end-of-run message instead (RunNotice)
if (dsNote != "") RunNotice("Darkfield images", dsNote);

//Build a new manifest or resume an existing one
PrepareRun();

/* After PrepareRun, so it can see whether anything is already on disk. Asking
 * before it would put a color dialog in front of an operator who is about to
 * choose "Resume" and must not be given the chance to recolor half a dataset.
 */
SettleChannelColors();

/* AFTER THE COLORS, and that ordering is structural rather than tidy. The
 * snapshot this screen previews is built after ApplyChannelLuts, so a brightness
 * judged before the colors were settled is a judgement of a different picture.
 *
 * After PrepareRun for the same reason SettleChannelColors is: it counts what is
 * already on disk, and it counts it AFTER the color screen, which can start a new
 * run. A fresh run's screen was asked before PrepareRun; this asks it only for a run
 * PrepareRun or the color screen started over, which is asked the first
 * question first. A resumed run keeps the answers its finished half was
 * processed with.
 *
 * The excited channel is checked here (FrapChannelCheck), after the last place
 * the question can be asked and before anything reads the channel: earlier, a
 * stale answer would stop a run before PrepareRun could offer to start it over.
 */
ooDone = 0;
for (ooQ = 0; ooQ < RelPaths.length; ooQ++) {
	if (Analyzed[ooQ] == 1) ooDone++;
}
if (ooDone == 0) {
	if (OutlinesAsked == 0) AskOutlinesDrawnAround();
}
FrapChannelCheck();
TuneReferenceBrightness();
//A resumed FRAP run's first half's measured size, where the config holds none
FrapSizesFromDetection();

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
/* One row per image on the FRAP path, written whether detection succeeded or
 * not - absence from this file must never be confusable with "detection was
 * clean". Header-guarded rather than restarted, so it survives a resume the way
 * the manifest does.
 *
 * It carries the pair nothing else can: what was DETECTED against what was
 * APPLIED. A fixed disc imposed on a region that bleached to a different size
 * is invisible in every other column, and if that mismatch tracks condition it
 * is exactly the confound this routine exists to close.
 */
if (FrapEnabled == 1) EnsureDocCsvHeader("FRAP detection.csv",
	"Filename,BleachChannel,Frames,PreFrames,BleachFrame,FirstPostFrame,"
	+ "DetectedAreaUm2,DetectedRadiusUm,AppliedShape,AppliedRadiusUm,"
	+ "AppliedWidthUm,AppliedHeightUm,CentroidXPx,CentroidYPx,"
	+ "PreMean,PostMean,DepthFraction,"
	/* The reference, on the derived path. Three numbers, and between them they
	 * are how anyone decides after the fact whether deriving it was defensible:
	 * RefAreaPx says how much signal the correction is averaged over,
	 * RefMeanPre says the region is on fluorophore rather than on background,
	 * and RefFraction says how much of the fluorescent field it covers - a value
	 * near 1 means the exclusion barely bit, a small one means the field was
	 * mostly background and the threshold may be the thing to look at.
	 */
	+ "UnexcMode,UnexcAreaPx,UnexcMeanPre,UnexcFraction,SpotToUnexcRatio,Outcome");

RecordRunStart();
//Open files and build the processed and composite images
FileOpener();

ConsolidateManifest();
setBatchMode(false);
ReportCompletion();
exit;


/////////////////////////// file opener /////////////////////////////
function FileOpener() {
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
		if (Analyzed[imgIndex] == 1) continue;

		RelPath = RelPaths[imgIndex];
		ResolveManifestEntry(RelPath);
		/* TOO LARGE TO WORK ON IN WHAT THIS IMAGEJ CAN USE (the memory and disk
		 * checks): opened, it would end the run on that line with no word of
		 * why. Judged from the TIFF's header before anything opens it, and
		 * skipped by name. No comma in the reason: CsvSafe makes one "_"
		 */
		fopNeed = -1;
		if (SourceIsPipeline) fopNeed = ManualFieldNeedBytes(path);
		if (fopNeed > 0) {
			fopFits = MemoryFits(fopNeed);
			if (fopFits == 0) {
				MemorySkipped++;
				if (fopNeed > MemorySkippedNeed) MemorySkippedNeed = fopNeed;
				fopSafe = CsvSafe(RelPath);
				fopRow = fopSafe + ",Image processing,Too large for the memory ImageJ can use: it needs about " + BytesWords(fopNeed) + " and ImageJ can use " + BytesWords(MemoryHave);
				AppendDocRow("Skipped images - processing.csv", fopRow);
				ImagesSkipped++;
				continue;
			}
		}
		OpenSource(path, SourceIsPipeline);

		//Channel detection checkpoint. Logged rather than dialogued: a modal per
		//bad image stops an unattended run exactly the way the windowed
		//Bio-Formats importer did.
		Stack.getDimensions(width, height, channels, slices, frames);
		rename("Original Image");

		/* AN ASSERTION: Setup's z step flattens every z stack before it prepares
		 * the images, so a stack here is one its detection missed - refused,
		 * never drawn on one arbitrary plane. This macro is not blinded - a
		 * sorted manifest, no operator judgement - so the filename is the useful
		 * identifier here.
		 */
		zAdvice = "Then start this program over instead of resuming. Setup prepares\nthe image again.";
		/* Two different questions, not one with an exception. A FRAP experiment
		 * must HAVE frames, and a FRAP config pointed at flat images is a setup
		 * mistake worth stopping on rather than a condition to tolerate.
		 *
		 * ⚠ THE NON-FRAP BRANCH IS NOW Z-ONLY. Setup joins series and this
		 * stage handles one - see the projection in MakeCompositeImage - so
		 * refusing frames here would refuse the images Setup prepared. A z stack
		 * still belongs to Setup's z step and nothing here flattens one.
		 */
		if (FrapEnabled == 1) {
			RequireTimeSeries(ImageName);
		} else {
			getDimensions(gzW, gzH, gzC, gzZ, gzT);
			if (gzZ > 1) RejectZStack(ImageName, zAdvice);
		}

		/* Channel identity. See the shared block.
		 *
		 * This was an unconditional stamp of "Channel1..N" onto slices 1..N,
		 * which is correct only while every channel is present and silently
		 * wrong once one is dropped - a file holding originals 1, 2 and 4 would
		 * be relabelled 1, 2, 3 and every measurement downstream would read a
		 * plausible value from the wrong channel.
		 *
		 * EnsureChannelLabels stamps only when no labels exist at all - a raw
		 * import, where slice c IS channel c. The merge below writes the real
		 * mapping onto the composite, and that is what macro 3 and the
		 * measurement battery read.
		 */
		EnsureChannelLabels(ChannelsDetected);

		/* The image as Setup prepared it: flat-field corrected, aligned and
		 * cropped already, so FRAP detection, the composite and the reference
		 * image all see the corrected, aligned channels.
		 */
		selectImage("Original Image");

/////////////////////////// function order of operations /////////////////////////////
		/* Detection runs BEFORE the merge, on "Original Image", because it reads
		 * one source channel through ActualChannel - the source layout mapping.
		 * After the merge that mapping no longer describes the image, and the
		 * composite uses rank among included channels instead.
		 *
		 * It also has to run before ChannelProcessor because that function needs
		 * FrapBleachFrame to know which frame to snapshot.
		 *
		 * The mask FrapDetect builds is not carried forward. Only the centroid
		 * and area survive, and FrapApplyRegion rebuilds the region from those -
		 * which is what lets a fixed shape be imposed at a detected position
		 * rather than the detected blob being used as-is.
		 */
		if (FrapEnabled == 1) FrapDetect(ImageName);

		ChannelProcessor();

		/* The detected region onto the reference image's overlay, as entry 0.
		 * Macro 3's FRAP branch keeps that entry and asks the operator to add
		 * the internal reference as 1 and the optional external one as 2, so the
		 * ORDER here is a contract with that macro and with the measurement
		 * routine that reads the saved overlay.
		 *
		 * Overlays survive a TIFF save and reopen intact [TESTED], which is what
		 * makes the picture itself the carrier and saves a sidecar CSV keyed by
		 * filename - which macro 3, being blinded, should not be reading.
		 */
		if (FrapEnabled == 1) {
			if (FrapFound == 1) {
				selectImage("RGB Image");
				FrapApplyRegion();
				/* CYAN, and yellow for the region below - the two colors Setup's
				 * detection check uses, so an operator meets one scheme across
				 * every screen that shows these regions. Explicit rather than
				 * run("Add Selection..."), which takes whatever the current
				 * foreground happens to be and gave both regions one outline.
				 *
				 * These are macro 3's FrapRegionColor by index. Change one,
				 * change both.
				 *
				 * The yellow entry keeps its hole, so drawn straight it traces
				 * the hole as well as the outer edge [rulebook, Overlays]. That is
				 * correct for the region being SAVED and wrong to look at, which
				 * is why macro 3 redraws it through a hole-filled copy for the
				 * confirmation screen rather than showing this one.
				 */
				Overlay.addSelection("cyan", 1);
				run("Select None");

				/* Entry 1, the unexcited region, derived from the rest of this
				 * cell. Added here rather than in segmentation so the overlay
				 * contract is fixed by position - 0 excited, 1 unexcited,
				 * 2 background - before an operator ever sees the image.
				 */
				FrapBuildUnexcitedMask();
				if (FrapUnexcitedAreaPx > 0) {
					selectImage("FrapUnexcitedMask");
					getDimensions(frMW, frMH, frMC, frMZ, frMT);
					selectImage("RGB Image");
					getDimensions(frRW, frRH, frRC, frRZ, frRT);
					/* Restore Selection silently CENTRES an ROI that does
					 * not fit rather than clipping [TESTED], so a mismatch
					 * would place the reference in the middle of the field
					 * with plausible bounds and no error.
					 */
					if (frMW != frRW || frMH != frRH) exit("The reference mask and the composite are different sizes for:\n" + path);
					selectImage("FrapUnexcitedMask");
					//Selects the FOREGROUND on a mask, which is the region
					//just built - and the foreground was counted first
					run("Create Selection");
					selectImage("RGB Image");
					run("Restore Selection");
					//Yellow, index 1 - see the note on the cyan entry above
					Overlay.addSelection("yellow", 1);
					run("Select None");
					close("FrapUnexcitedMask");
				}
				//After FrapApplyRegion and the reference, so the row describes
				//the geometry that actually went onto the overlay
				WriteFrapDetectionRow("Detected");
			} else {
				WriteFrapDetectionRow(FrapReject);
				/* No region found is not a crash and not a silent pass. The image
				 * is written with an empty overlay and recorded, and macro 3 will
				 * find nothing at entry 0 - which is where an operator can still
				 * decide what to do about it.
				 */
				/* Escaped into a variable first. CsvSafe returns a string, and a
				 * string-returning user function call may not lead a
				 * concatenation - it throws "Numeric return value expected".
				 *
				 * The reason is FrapDetect's own, not a generic one. "No bleach
				 * region detected" is true of a flat series, a drifting stage
				 * and a region the wrong size alike, and those want different
				 * things done about them.
				 */
				frSafeName = CsvSafe(RelPath);
				frSafeWhy = CsvSafe(FrapReject);
				frRow = frSafeName + ",Image processing," + frSafeWhy;
				AppendDocRow("Skipped images - processing.csv", frRow);
				ImagesSkipped++;
			}
		}

		/* The original is FileOpener's to close on this path: ChannelProcessor kept it
		 * open so the block above could read its source channel. close("*") at the end
		 * of the iteration would reach it either way - doing it here keeps the
		 * window's whole lifetime readable in one place.
		 */
		if (FrapEnabled == 1) close("Original Image");

		Save();
		ImagesProcessed++;

		//Defensive: nothing should be left, but a leftover "Channel2" would be
		//merged into the next image
		close("*");

		//Recorded only after Save() returns. A crash before this point re-serves
		//the image on the next run.
		File.append(imgIndex + "," + RelPath, ProgressPath);
		Analyzed[imgIndex] = 1;
	}
	//The last entry, reported once the loop has disposed of it. Without this
	//a finished run stops at the second-to-last step.
	fopStepShown = ReportProgressStep(RelPaths.length, RelPaths.length, fopStepShown, "Image processing", "processed");
}

/* Everything the loop needs for one image is derived from the manifest entry
 * itself. The manifest stores each path relative to the experiment root
 * including its source subfolder, so an entry records exactly which file was
 * read. Nothing is re-resolved mid-run: a folder appearing or vanishing between
 * the manifest being built and the run finishing cannot silently change what
 * gets processed.
 */
function ResolveManifestEntry(rel) {
	firstSlash = indexOf(rel, "/");
	ConditionFolder = substring(rel, 0, firstSlash + 1);
	ProcessingPath = FilePath + ConditionFolder;
	TempFolder = ProcessingPath + "Temp/";
	//Paths only - Save() creates these on the first image that reaches disk
	ImagesFolder = TempFolder + "Images/";
	CompositeImagesFolder = TempFolder + "Composite Images/";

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

/* The run's images before its manifest exists, for the display screen when it
 * comes first: every image Setup prepared, as BuildManifest enters them (each
 * condition's Temp/Prepared images/).
 *
 * Into RelPaths and Analyzed, which PrepareRun replaces with the manifest's.
 */
function PreviewCandidatesFromSources() {
	pcsRel = newArray(0);
	pcsFolders = CleanFileList(FilePath);
	for (pcsF = 0; pcsF < pcsFolders.length; pcsF++) {
		if (!endsWith(pcsFolders[pcsF], "/")) continue;
		pcsSkip = IsReservedFolder(pcsFolders[pcsF]);
		if (pcsSkip) continue;
		pcsDir = FilePath + pcsFolders[pcsF] + "Temp/Prepared images/";
		if (!File.isDirectory(pcsDir)) continue;
		pcsFiles = CleanFileList(pcsDir);
		for (pcsG = 0; pcsG < pcsFiles.length; pcsG++) {
			if (!endsWith(toLowerCase(pcsFiles[pcsG]), ".tif")) continue;
			pcsHere = substring(pcsDir, lengthOf(FilePath)) + pcsFiles[pcsG];
			pcsRel = Array.concat(pcsRel, pcsHere);
		}
	}
	RelPaths = pcsRel;
	Analyzed = newArray(pcsRel.length);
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

/* Both files Save writes for one entry - the measurement image and the
 * composite drawn on - under the name Save gives them. ResolveManifestEntry
 * sets the same globals the file loop sets, and the loop re-resolves every
 * entry it opens.
 */
function ProcessedOutputOnDisk(rel) {
	ResolveManifestEntry(rel);
	podBase = SavedBaseName(path, SourceType);
	podName = podBase + ".tif";
	if (!File.exists(ImagesFolder + podName)) return false;
	if (!File.exists(CompositeImagesFolder + podName)) return false;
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
	/* The FRAP detection rows likewise, and whatever this run's answer is: the
	 * main body writes the header again after PrepareRun if the run is on the
	 * FRAP path. Starting over is how the first question is answered again, so
	 * rows from the previous answer must not stay among this run's.
	 */
	DeleteIfExists(DocFile("FRAP detection.csv"));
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

	//Parsed for format compatibility with the shuffled stages. This macro writes
	//Total=, so Seed stays 0 here.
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
		ClearTifs(FilePath + folders[f] + "Temp/Composite Images/");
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

//An excited region's size for the record: as typed, or measured on the first series and used on them all
function FrapSizeWords(fswGiven, fswUsed) {
	if (fswGiven > 0) return "" + d2s(fswGiven, 3) + " um";
	if (TrailStarting == 1 || fswUsed <= 0) return "measured on the first series";
	return "" + d2s(fswUsed, 3) + " um, measured on the first series";
}

/* This branch's trail entry, and it is short because this branch applies almost
 * nothing: there is no segmentation here at all. The regions come from the
 * operator's hand in segmentation, so what this stage does to the data is merge
 * the included channels into something drawable and, optionally, subtract a
 * background.
 *
 * Recorded anyway rather than skipped. A Segmentation record that jumped from
 * conversion straight to segmentation would read as though this stage had not
 * run, and "nothing was configured" is a different statement from "nothing
 * happened".
 *
 * IN THE OPERATOR'S WORDS AND ORDER: first what the images went through
 * before this program read them (Setup's prepared images record), then this
 * stage's screens in the order they are asked, under their titles - what the
 * outlines are drawn around, or the FRAP / FDAP setup and detection check. The
 * colors and brightness are not written: they change no pixel, and the
 * selections themselves are the record of what the hand drew. Nor is the field
 * background: Draw ROIs records it on the selections. The repeat settings above
 * Body carry the answers raw, brightness included (ProcessingRepeatSettings).
 */
function WriteProcessingTrail() {
	b = PreparedRecordLines();
	if (FrapEnabled != 1) {
		wptItems = OutlineChoiceItems();
		wptTokens = OutlineChoiceTokens();
		wptObject = "";
		for (wpt = 1; wpt < wptTokens.length; wpt++) {
			if (SegmentedObject == wptTokens[wpt]) wptObject = wptItems[wpt];
		}
		b = b + "  Outlines drawn around: " + wptObject + "\n";
	}
	if (FrapEnabled == 1) {
		b = b + "  Outlines drawn around: nothing, FRAP or FDAP series\n";
		b = b + "  FRAP / FDAP setup\n";
		b = b + "    Region shape: " + BleachShape + "\n";
		b = b + "    Excited channel: Channel " + d2s(BleachChannel, 0) + "\n";
		wptBg = YesNo(FrapBackgroundRegion);
		b = b + "    Extracellular background: " + wptBg + "\n";
		b = b + "  FRAP / FDAP detection check\n";
		b = b + "    Excited region - Threshold: " + FrapSpotThreshold + "\n";
		if (BleachShape == "Circle") {
			wptSize = FrapSizeWords(BleachRadiusSetUm, BleachRadiusUm);
			b = b + "    Excited region - Radius: " + wptSize + "\n";
		}
		if (BleachShape == "Rectangle") {
			//0 in either measures both (FrapApplyRegion)
			wptGiven = BleachWidthSetUm;
			if (BleachHeightSetUm <= 0) wptGiven = 0;
			wptSize = FrapSizeWords(wptGiven, BleachWidthUm);
			b = b + "    Excited region - Width: " + wptSize + "\n";
			wptGiven = BleachHeightSetUm;
			if (BleachWidthSetUm <= 0) wptGiven = 0;
			wptSize = FrapSizeWords(wptGiven, BleachHeightUm);
			b = b + "    Excited region - Height: " + wptSize + "\n";
		}
		b = b + "    Unexcited region - Threshold: " + FrapUnexcitedThreshold + "\n";
		//Typed in pixels on that screen and stored in microns, so it is written
		//in the unit it is kept in
		b = b + "    Unexcited region - Rolling ball subtraction: " + d2s(FrapUnexcitedRollingUm, 2) + " um (0 = off)\n";
	}
	wptSkipped = RelPaths.length - ProcessedOutputs;
	if (TrailStarting == 1) wptSkipped = 0;
	if (wptSkipped > 0) b = b + "  Images skipped: " + d2s(wptSkipped, 0) + "\n";
	wptRepeat = ProcessingRepeatSettings();
	wptName = "Image processing";
	if (TrailStarting == 1) wptName = "Image processing started";
	RecordStageSection(4, wptName, b, wptRepeat);
}

/* 0: the closing entry of a pass stopped before it wrote one is ReportCompletion's
 * to write, off the config, which holds everything this program's pass ran
 * with. Image processing in the thresholding branch, whose pass knows more than
 * its config does, writes it from the pass's started entry.
 */
function TrailFromStart() {
	return 0;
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
/* THE MEMORY THE PASS NEEDS FOR ONE FIELD, in bytes, from its TIFF's header
 * (TiffDims), -1 when it does not read: the field's pixels times
 * MANUAL_NEED_FIELD and its plane's 32-bit working copies times
 * MANUAL_NEED_PLANE, each counted as the heap holds its arrays: the field's
 * at its plane (HeapScale), a 32-bit plane its own array (HeapArrayBytes).
 * Then NEED_REGIONS of G1's regions (HeapRegionBytes). A bound worked out
 * from the dimensions.
 */
function ManualFieldNeedBytes(mnPath) {
	mnDims = TiffDims(mnPath);
	if (mnDims == "") return -1;
	mnP = split(mnDims, "|");
	if (mnP.length < 6) return -1;
	mnPlane = parseFloat(mnP[0]) * parseFloat(mnP[1]);
	mnBytes = mnPlane * parseFloat(mnP[2]) * parseFloat(mnP[3]) * parseFloat(mnP[4]) * parseFloat(mnP[5]);
	if (isNaN(mnBytes)) return -1;
	mnOut = MANUAL_NEED_FIELD * mnBytes * HeapScale(TiffPlaneBytes(mnPath)) + MANUAL_NEED_PLANE * HeapArrayBytes(4 * mnPlane) + NEED_REGIONS * HeapRegionBytes();
	return mnOut;
}

function ReportCompletion() {
	ProcessedOutputs = CountTifsUnder("Temp/Images/");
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
	//Named in full: the Log holds the progress percentage and nothing else, so
	//the skipped images are on disk and nowhere on screen.
	if (ImagesSkipped > 0) msg = msg + "\n" + d2s(ImagesSkipped, 0) + " skipped. See Diagnostics/Skipped images - processing.csv";
	//Too large to open: what to do, for the largest (the memory and disk checks)
	if (MemorySkipped > 0) {
		rcAdvice = MemoryAdvice(MemorySkippedNeed, "Image processing");
		msg = msg + "\n" + d2s(MemorySkipped, 0) + " of them too large for the memory ImageJ can use.\n" + rcAdvice;
	}
	/* Named, not counted. A number here would be one more figure to skim past;
	 * the condition name is what tells the operator whether the empty folder they
	 * find later was expected. Only populated on a fresh manifest, so a resume
	 * does not repeat it - the rows written at build time are the record.
	 */
	if (EmptyConditionCount > 0) msg = msg + "\n \nWARNING: " + RecordCount(EmptyConditionCount, "condition", "conditions") + " had no images and\nwill be missing from every later step:\n" + EmptyConditions;
	//A repeat's notices (RunNotice) under it; "" outside one
	EndOfRun("Image processing complete", msg, RepeatNotes, "");
	/* The Log is closed here for the same reason the setup macros close theirs:
	 * it now holds one line, "100% of images processed", and left open it is
	 * inherited by macro 3 in front of the operator, describing work that is
	 * already finished. Everything this pass recorded is in the documentation
	 * tree, so nothing is lost with it.
	 */
	close("Log");
}


/////////////////////////// channel processing /////////////////////////////
/* The FRAP path's counterpart to RejectZStack, and deliberately the opposite
 * assertion rather than an exemption from it: a time series is REQUIRED here,
 * not tolerated. A FRAP config pointed at flat images is a setup mistake, and
 * processing them would produce a normal-looking experiment with no recovery
 * anywhere in it and nothing saying so.
 *
 * z is still rejected. A FRAP z stack is four-dimensional and nothing in this
 * pipeline flattens one, so it is as far out of scope here as it is anywhere.
 *
 * Called from FileOpener and from the brightness screen, the two sites that
 * call RejectZStack on the ordinary path.
 */
function RequireTimeSeries(whichFile) {
	getDimensions(rtW, rtH, rtC, rtZ, rtT);
	if (rtZ > 1) {
		close("*");
		exit("This image is a z stack with " + d2s(rtZ, 0) + " slices:\n"
			+ whichFile + "\n \n"
			+ "A FRAP or FDAP series must have one plane per channel per frame.\n"
			+ "Z stacks are not flattened for these experiments.");
	}
	if (rtT < 2) {
		close("*");
		exit("This experiment is set up as " + BleachShape + " FRAP or FDAP series,\n"
			+ "but this image has only one frame:\n"
			+ whichFile + "\n \n"
			+ "A recovery or decay curve needs a time series. Either this image does\n"
			+ "not belong in this experiment, or it is not a FRAP or FDAP experiment.\n"
			+ "To change that, run Image processing again, start the run over, and\n"
			+ "answer its first question.");
	}
}

/* Finds WHERE the excitation happened and then WHEN, from the data, and
 * REFUSES rather than guessing when it cannot.
 *
 * Runs on "Original Image" - the raw c x t import, after EnsureChannelLabels -
 * and reads one channel, the excited one the first question recorded. Everything it
 * finds is geometry or timing and is therefore decided ONCE, for every channel:
 * the laser traced one region at one moment whatever fluorophores were in it.
 * Direction and every intensity are per-channel and belong to the measurement
 * routine, not here.
 *
 * REGION FIRST, FRAME SECOND, and that order is the whole design.
 *
 * Finding the frame first means differencing whole frames, where the region of
 * interest is a small fraction of the pixels and everything else is dilution.
 * Finding the region first costs two projections and then reduces the timing
 * question to a step in a one-dimensional trace measured exactly where the
 * signal is. It is both more sensitive and cheaper - two projections and T
 * statistics calls, against T duplicates and T image calculations.
 *
 * It also removes a dependency that could not be satisfied. Picking a frame
 * pair first requires knowing which frames are trustworthy, and whether an
 * acquisition records a frame DURING the bleach - blank or saturated - is a
 * property of a microscope, not of this code. An excursion projection does not
 * care which frame is which.
 *
 * WHY max - min AND NOT A MIN PROJECTION. Per pixel over the series, a bleached
 * area ends up dark and so does the background outside the cell, so a minimum
 * alone cannot tell them apart and inverting it makes both bright. The mirror
 * holds for photoactivation and a maximum. The EXCURSION - how far a pixel
 * travelled - is large only where something happened to it: background is
 * stable, and unbleached cell moves only by acquisition photobleaching.
 *
 * It also needs no FRAP/FDAP switch. An excursion is large whether the pixel
 * went down and back up or up and back down, which is the same reason
 * Difference is used elsewhere here in preference to Subtract.
 *
 * Sets FrapBleachFrame, FrapPreFrames, FrapCentroidXPx/YPx, FrapAreaUm2,
 * FrapPreMean, FrapPostMean, FrapFound and, when it refuses, FrapReject.
 */
function FrapDetect(whichFile) {
	FrapFound = 0;
	FrapReject = "";
	FrapBleachFrame = 0;
	FrapPreFrames = 0;
	FrapCentroidXPx = 0;
	FrapCentroidYPx = 0;
	FrapAreaUm2 = 0;
	FrapPreMean = 0;
	FrapPostMean = 0;
	//The reference's too: a series refused before its reference is built would
	//otherwise write the previous series' reference into its diagnostics row
	FrapUnexcitedAreaPx = 0;
	FrapUnexcitedMean = 0;

	fdSlice = ActualChannel(BleachChannel);
	getDimensions(fdW, fdH, fdC, fdZ, fdT);
	FrapSeriesFrames = fdT;
	FrapFrameW = fdW;
	FrapFrameH = fdH;
	FrapUnexcitedWholeField = 0;

	selectImage("Original Image");
	run("Select None");
	run("Duplicate...", "title=BleachCh duplicate channels=" + d2s(fdSlice, 0));

	/* NO conversion to a plain stack is needed first, which was worth checking
	 * rather than assuming. Duplicating one channel out of a c x t hyperstack
	 * already yields something ImageJ does not call a hyperstack -
	 * Stack.isHyperstack reads 0 - and Z Project then projects THE FRAME AXIS
	 * directly [TESTED: on a 2-channel 10-frame source,
	 * Min came back as frame 1 of the duplicated channel and Max as frame 10].
	 * z is 1 here in any case, because RequireTimeSeries refuses a z stack.
	 *
	 * The excursion image. Subtract, not Difference, and safely so: Max is >= Min
	 * at every pixel by construction, so the falling case this operator clamps
	 * cannot arise here. No 32-bit flag for the same reason - the result cannot
	 * go negative and belongs in the data's own depth.
	 */
	selectImage("BleachCh");
	run("Z Project...", "projection=[Min Intensity]");
	rename("MinProj");
	selectImage("BleachCh");
	run("Z Project...", "projection=[Max Intensity]");
	rename("MaxProj");
	imageCalculator("Subtract create", "MaxProj", "MinProj");
	rename("Excursion");
	close("MinProj");
	close("MaxProj");

	/* Otsu on the excursion image.
	 *
	 * AN AUTO-THRESHOLD CANNOT FAIL ON A UNIMODAL HISTOGRAM - it splits the
	 * noise and returns debris that passes an area floor happily, because the
	 * debris is the right size. So this threshold is not trusted on its own:
	 * everything it finds is checked against the declared shape below, and the
	 * timing gate further down has to find a real step before any of it is
	 * accepted. A series with no excitation in it fails both.
	 */
	/* The method is a setting, not a literal. It decides which pixels are the
	 * excited region, so it changes the numbers and belongs on a dialog by the
	 * same rule the nuclei method follows - and it is judged by eye against the
	 * detection check's preview (FrapCheckLoop), the only place it can be judged.
	 *
	 * The range pinned to the data first: with no-reset, a 16-bit auto-threshold
	 * bins over the CURRENT display range [TESTED - the entry under Thresholding]. From
	 * getRawStatistics, never resetMinAndMax, which sets the operator's 16-bit
	 * range preference instead of the data (rulebook, the next entry there).
	 *
	 * Otsu at 16-bit reads every value rather than 256 bins of the range. Only
	 * Otsu: the option changes what the other methods return, and lowers every
	 * cut by a bin at 8-bit and 32-bit.
	 */
	/* A MEDIAN BEFORE THE THRESHOLD, because of what Max - Min is.
	 *
	 * Both are EXTREME statistics, so for a pixel that never changed the
	 * excursion is the full spread of its noise - and that spread GROWS WITH
	 * FRAME COUNT. A 200-frame series therefore has a noisier excursion
	 * background than a 20-frame one off the same camera, which is the opposite
	 * of what averaging would give and is easy to assume away.
	 *
	 * A median is the right filter for it: it removes single-pixel extremes,
	 * which is exactly what Max and Min pick up, while leaving an edge where it
	 * is. A Gaussian would blur the region boundary instead of sharpening the
	 * decision about it.
	 *
	 * In PIXELS, not microns - it is a rank filter over whole pixels and a
	 * sensor-noise scale, the same argument CellMedianPx is held in pixels for.
	 */
	selectImage("Excursion");
	if (FRAP_SPOT_MEDIAN_PX > 0) run("Median...", "radius=" + d2s(FRAP_SPOT_MEDIAN_PX, 0));
	run("Select None");
	getRawStatistics(fdRn, fdRm, fdRlo, fdRhi);
	setMinAndMax(fdRlo, fdRhi);
	fdBins = "";
	if (FrapSpotThreshold == "Otsu" && bitDepth() == 16) fdBins = " 16-bit";
	setAutoThreshold(FrapSpotThreshold + " dark no-reset" + fdBins);
	getThreshold(fdLo, fdHi);
	/* A misspelled or unusable method leaves the threshold at -1..-1 and Convert
	 * to Mask then runs its OWN auto-threshold two steps later - a silent
	 * substitution. Asserted here for the same reason both nuclei sites assert it.
	 */
	if (fdLo < 0) {
		close("*");
		exit("No bleached region could be found, because no threshold could be set for:\n" + whichFile
			+ ""
			+ "");
	}
	run("Convert to Mask");
	//Twice-over insurance against an inverting LUT, which decides which side
	//Analyze Particles calls foreground
	run("Grays");

	/* Largest component wins. An excursion image carries speckle from every
	 * pixel that moved at all, and a centroid taken over all of it is pulled off
	 * the region by every speck.
	 *
	 * Set Measurements is changed and not restored. Nothing else in this macro
	 * reads the Results table - macro 3 uses getValue, which ignores what Set
	 * Measurements ticks but follows its redirect=
	 * [rulebook, Measurement] - so a restore would be ceremony. redirect=None is
	 * named explicitly because that setting persists across macro runs and a
	 * redirect left set by another macro aborts the next measurement once its
	 * target has closed, or measures a target closed while hidden in batch mode.
	 */
	/* `include` counts each particle's interior HOLES as part of it.
	 *
	 * The excursion image can have holes inside a real excited region: a dark
	 * organelle that was dim before and dim after contributes almost no
	 * excursion, so it thresholds out and punches the spot. Left as a hole it
	 * shrinks the measured area, and on the auto-detect path the area IS the
	 * radius - so a hole makes every imposed disc in the experiment too small.
	 *
	 * `include` rather than a Fill Holes pass, deliberately. A blanket fill
	 * takes every enclosed background region in the frame whatever its size, and
	 * on a field where speckle happens to enclose a patch that patch becomes
	 * foreground - the same failure the cell mask chain caps with a size limit.
	 * `include` is per particle and cannot reach outside one.
	 */
	run("Set Measurements...", "area centroid redirect=None decimal=4");
	run("Clear Results");
	run("Analyze Particles...", "size=0-Infinity include clear");

	/* AREA AND CENTROID COME BACK CALIBRATED, and this image is calibrated -
	 * the pipeline refuses to run otherwise. So "Area" is um^2, and X and Y are
	 * MICRONS FROM THE ORIGIN, not pixels [rulebook, Calibration and units].
	 *
	 * makeOval takes pixels. Feeding it a micron coordinate places the region at
	 * roughly a tenth of its true offset at a typical objective - inside the
	 * field, plausible looking, and wrong. Converted here, once, and the pixel
	 * forms carry the unit in their names.
	 */
	getPixelSize(fdUnit, fdPW, fdPH);
	if (fdPW <= 0) fdPW = 1;
	if (fdPH <= 0) fdPH = 1;
	//Kept so the diagnostics row can turn the calibrated spot area back into
	//pixels and compare it against the reference, which is counted in pixels
	FrapPixW = fdPW;

	fdBestArea = -1;
	for (fdR = 0; fdR < nResults; fdR++) {
		fdA = getResult("Area", fdR);
		if (fdA > fdBestArea) {
			fdBestArea = fdA;
			fdXCal = getResult("X", fdR);
			fdYCal = getResult("Y", fdR);
			FrapCentroidXPx = fdXCal / fdPW;
			FrapCentroidYPx = fdYCal / fdPH;
			FrapAreaUm2 = fdA;
		}
	}
	run("Clear Results");
	close("Excursion");

	if (fdBestArea < 0) {
		FrapReject = "No region was above the threshold when the frames were compared";
		close("BleachCh");
		selectImage("Original Image");
		return;
	}
	if (FrapAreaUm2 < FRAP_MIN_AREA_UM2) {
		FrapReject = "Excited region is " + d2s(FrapAreaUm2, 3) + " um2, which is smaller than the "
			+ d2s(FRAP_MIN_AREA_UM2, 2) + " um2 minimum";
		close("BleachCh");
		selectImage("Original Image");
		return;
	}

	/* Checked against what was declared before the timing is even looked at.
	 *
	 * The projection proves a pixel moved; it does not prove the largest such
	 * component IS the bleach spot. A declared shape says what to expect, so a
	 * component off by more than a factor in radius is refused - far likelier a
	 * moving cell edge than a bleach region. Under Variable nothing is declared
	 * and only the floor applies, which is a genuinely weaker check and is the
	 * price of that mode.
	 */
	fdDetectedR = sqrt(FrapAreaUm2 / PI);
	fdWantR = 0;
	if (BleachShape == "Circle") {
		if (BleachRadiusUm > 0) fdWantR = BleachRadiusUm;
	}
	if (BleachShape == "Rectangle") {
		if (BleachWidthUm > 0 && BleachHeightUm > 0) fdWantR = sqrt(BleachWidthUm * BleachHeightUm / PI);
	}
	if (fdWantR > 0) {
		fdHiR = fdWantR * FRAP_RADIUS_TOL;
		fdLoR = fdWantR / FRAP_RADIUS_TOL;
		if (fdDetectedR > fdHiR || fdDetectedR < fdLoR) {
			FrapReject = "Excited region radius " + d2s(fdDetectedR, 2)
				+ " um is outside " + d2s(fdLoR, 2) + "-" + d2s(fdHiR, 2)
				+ " um, the range expected for the declared shape";
			close("BleachCh");
			selectImage("Original Image");
			return;
		}
	}

	/* WHEN. The region's own mean, frame by frame.
	 *
	 * Measured inside the region rather than over the whole frame, which is the
	 * point of having found the region first: the excitation is a step of tens
	 * of percent in this trace and a fraction of a percent in a whole-frame one.
	 *
	 * The selection is made once and left on the stack - a selection belongs to
	 * the image, not to the plane, so stepping frames does not disturb it.
	 */
	fdRPx = fdDetectedR / fdPW;
	if (fdRPx < 1) fdRPx = 1;
	selectImage("BleachCh");
	FrapOval(FrapCentroidXPx, FrapCentroidYPx, fdRPx);

	fdTrace = newArray(fdT);
	for (fdI = 1; fdI <= fdT; fdI++) {
		setSlice(fdI);
		getRawStatistics(fdN, fdMean);
		fdTrace[fdI - 1] = fdMean;
	}
	run("Select None");
	close("BleachCh");
	selectImage("Original Image");

	/* The step sizes, and a baseline that the excitation cannot inflate.
	 *
	 * MEDIAN, not mean: half the transitions in a series would have to be
	 * excitation events before the median moved, whereas a mean is dragged up by
	 * the event itself and by the fast recovery immediately after it - raising
	 * the bar in proportion to how obvious the answer is.
	 *
	 * Array.sort on a COPY. Array.concat(newArray(0), a) is the copy idiom in
	 * this language, because b = a aliases [TESTED] and sorting the alias would
	 * scramble the frame order fdSteps is indexed by.
	 */
	fdSteps = newArray(fdT - 1);
	for (fdJ = 0; fdJ < fdT - 1; fdJ++) {
		fdD = fdTrace[fdJ + 1] - fdTrace[fdJ];
		if (fdD < 0) fdD = -fdD;
		fdSteps[fdJ] = fdD;
	}
	fdSorted = Array.concat(newArray(0), fdSteps);
	Array.sort(fdSorted);
	fdMedian = fdSorted[floor(fdSorted.length / 2)];

	/* THE FIRST step that clears the bar, not the largest.
	 *
	 * A global maximum is the wrong rule and quietly so: a stage drift, a focus
	 * jump, a cell leaving the field or a second bleach later in the series can
	 * all exceed the excitation, and picking one of those puts the "prebleach"
	 * frames after the bleach. Every trace then normalises against already-
	 * bleached intensity and the recovery inverts, with nothing erroring.
	 *
	 * The excitation is the first thing that happens to a series that was quiet
	 * before it, so first-past-the-post says what the experiment says.
	 *
	 * A zero median means a perfectly flat trace, where no multiple of it can be
	 * exceeded. Treated as no event rather than as every step qualifying.
	 */
	fdCut = fdMedian * FRAP_EVENT_FACTOR;
	if (fdMedian <= 0) {
		FrapReject = "The region's brightness does not change over the series, so there is no excitation to find";
		return;
	}
	for (fdK = 0; fdK < fdSteps.length; fdK++) {
		if (FrapBleachFrame > 0) continue;
		//fdSteps[k] is the change between frames k+1 and k+2, so the last
		//prebleach frame is k+1
		if (fdSteps[fdK] > fdCut) FrapBleachFrame = fdK + 1;
	}

	if (FrapBleachFrame == 0) {
		FrapReject = "No excitation found. No step in the region's trace was more than "
			+ d2s(FRAP_EVENT_FACTOR, 0) + "x the series median";
		return;
	}

	/* At least one prebleach frame, and that is a hard requirement rather than a
	 * preference: the double normalisation divides by prebleach intensity in
	 * both the bleach and the reference region, so a series that starts already
	 * excited cannot be normalised at all. Refused here, where the reason can be
	 * named, rather than producing a curve with no baseline.
	 *
	 * Standard practice acquires prebleach frames within the same series, so
	 * this refuses an acquisition that is unusual as well as unusable. A
	 * separate prebleach snapshot would have to be joined to the front of the
	 * series before it reached this stage.
	 */
	FrapPreFrames = FrapBleachFrame;
	if (FrapPreFrames < 1) {
		FrapReject = "No frames before the excitation. It is at or before the first frame";
		return;
	}

	/* Prebleach averaged over every prebleach frame, which is what the
	 * normalisation wants and what standard protocols report against. The
	 * postbleach side is the single first frame after the event - the moment of
	 * maximum depth, and the one an artifact frame would corrupt visibly.
	 */
	fdSum = 0;
	for (fdM = 0; fdM < FrapPreFrames; fdM++) {
		fdSum = fdSum + fdTrace[fdM];
	}
	FrapPreMean = fdSum / FrapPreFrames;
	FrapPostMean = fdTrace[FrapPreFrames];

	FrapFound = 1;
}

/* Turns the detected centroid into the region the operator will see and the
 * measurement routine will read, according to the shape recorded.
 *
 * Circle and Rectangle IMPOSE a fixed size at the detected position. That is the
 * whole point of them and it is the single highest-value constraint in this
 * routine: half-time goes as the SQUARE of the region size, so a region that
 * varies between cells produces a half-time difference that is pure geometry,
 * invisible in the output, and indistinguishable from biology.
 *
 * Variable imposes no size: the detected component's area, as a disc at its
 * centroid (the detection check
 * says so). The geometry then varies per series by construction, which is
 * why that option carries a warning on the detection check.
 *
 * Leaves the region as the ACTIVE SELECTION on the image that was current.
 */
/* One row per image on the FRAP path, success or refusal alike.
 *
 * The applied columns are NA on a refusal rather than 0: a zero radius is a
 * legal-looking number and would average into any summary somebody built from
 * this file. The detected columns are still written on a refusal wherever they
 * were reached, because "an event was found but the region was the wrong size"
 * and "no event at all" are different problems and the numbers say which.
 */
function WriteFrapDetectionRow(outcome) {
	wfSafeName = CsvSafe(RelPath);
	wfSafeOut = CsvSafe(outcome);

	wfDetR = "NA";
	wfDetA = "NA";
	wfCx = "NA";
	wfCy = "NA";
	if (FrapAreaUm2 > 0) {
		wfDetA = d2s(FrapAreaUm2, 4);
		wfR = sqrt(FrapAreaUm2 / PI);
		wfDetR = d2s(wfR, 4);
		wfCx = d2s(FrapCentroidXPx, 2);
		wfCy = d2s(FrapCentroidYPx, 2);
	}

	//Applied geometry exists only where a region was accepted
	wfAppR = "NA";
	wfAppW = "NA";
	wfAppH = "NA";
	if (FrapFound == 1) {
		if (BleachShape == "Rectangle") {
			wfAppW = d2s(BleachWidthUm, 4);
			wfAppH = d2s(BleachHeightUm, 4);
		} else {
			wfAppR = d2s(FrapAppliedRadiusUm, 4);
		}
	}

	/* Depth as a fraction of prebleach, signed: positive is a loss, negative a
	 * gain. Undefined rather than 0 when there is no prebleach signal to divide
	 * by - a zero here would read as "nothing happened", which is a measurement.
	 */
	wfPre = "NA";
	wfPost = "NA";
	wfDepth = "NA";
	if (FrapPreMean > 0) {
		wfPre = d2s(FrapPreMean, 2);
		wfPost = d2s(FrapPostMean, 2);
		wfD = (FrapPreMean - FrapPostMean) / FrapPreMean;
		wfDepth = d2s(wfD, 4);
	}

	wfFirstPost = "NA";
	if (FrapBleachFrame > 0) wfFirstPost = d2s(FrapBleachFrame + 1, 0);

	/* NA rather than 0 when the region came out empty. A zero area here would
	 * read as "an unexcited region covering nothing", which is a measurement,
	 * where NA says the build did not produce one.
	 */
	wfRefArea = "NA";
	wfRefMean = "NA";
	wfRefFrac = "NA";
	wfRefRatio = "NA";
	wfRefMode = "Derived";
	if (FrapUnexcitedWholeField == 1) wfRefMode = "Derived-wholefield";
	if (FrapUnexcitedAreaPx > 0) {
		wfRefArea = d2s(FrapUnexcitedAreaPx, 0);
		wfRefMean = d2s(FrapUnexcitedMean, 2);
		//Of the whole frame, so it is comparable between fields of
		//different confluence rather than to itself
		wfFrac = FrapUnexcitedAreaPx / (FrapFrameW * FrapFrameH);
		wfRefFrac = d2s(wfFrac, 4);

		/* THE COLUMN THAT REPLACED THE MARGIN CONSTANT. The reference dips
		 * by roughly this fraction of itself at full recovery, because the
		 * molecules filling the spot come out of it. Small in the ordinary
		 * case and worth reading before trusting a t1/2 when it is not:
		 * a spot a third the size of its reference puts a third-sized dip
		 * in the thing being divided by.
		 */
		wfSpotPx = FrapAreaUm2 / (FrapPixW * FrapPixW);
		if (FrapUnexcitedAreaPx > 0) {
			wfRatio = wfSpotPx / FrapUnexcitedAreaPx;
			wfRefRatio = d2s(wfRatio, 4);
		}
	}

	wfRow = wfSafeName + "," + d2s(BleachChannel, 0) + "," + d2s(FrapSeriesFrames, 0)
		+ "," + d2s(FrapPreFrames, 0) + "," + d2s(FrapBleachFrame, 0)
		+ "," + wfFirstPost + "," + wfDetA + "," + wfDetR + "," + BleachShape
		+ "," + wfAppR + "," + wfAppW + "," + wfAppH + "," + wfCx + "," + wfCy
		+ "," + wfPre + "," + wfPost + "," + wfDepth
		+ "," + wfRefMode + "," + wfRefArea + "," + wfRefMean + "," + wfRefFrac
		+ "," + wfRefRatio + "," + wfSafeOut;
	AppendDocRow("FRAP detection.csv", wfRow);
}

/* The methods offered for both FRAP thresholds, in one place so the dialog that
 * offers them and the macro that validates them cannot disagree.
 *
 * The detection check (FrapCheckLoop) offers them against a live preview and
 * the batch applies them, both in this macro; verify.sh checks that the FRAP
 * functions have no copy anywhere else.
 */
function FrapThresholdList() {
	return newArray("Otsu", "Yen", "Triangle", "Default", "Huang", "Li", "MaxEntropy", "Moments");
}

function IsFrapThreshold(name) {
	iftList = FrapThresholdList();
	for (ift = 0; ift < iftList.length; ift++) {
		//Hoisted out of the comparison. Not required: restriction 3 governs
		//argument lists, not an if condition. Kept because a variable costs
		//nothing
		iftOne = iftList[ift];
		if (iftOne == name) return true;
	}
	return false;
}

/* Builds the automatic reference region and leaves it as an 8-bit mask called
 * "FrapUnexcitedMask", foreground where the reference is. The caller turns it into a
 * selection and closes it. Nothing is written if the region comes out unusable -
 * FrapUnexcitedAreaPx says which happened.
 *
 * WHAT THE REFERENCE IS FOR, because it decides how loose this can be. It is an
 * INSTRUMENT CORRECTION - "how much has imaging itself dimmed things by frame
 * t" - not a biological measurement. So it does not need to be the right cell
 * or a meaningful region. It needs pixels that hold fluorophore and were not
 * excited, and more of them is better.
 *
 * That is why this takes EVERY cell pixel in the field rather than only the
 * cell holding the spot. A neighbouring cell gets the same excitation dose, and
 * the correction is a ratio - F_ref(t)/F_ref,pre - so absolute brightness
 * cancels and only fractional decay remains, which is the same for both. Taking
 * all of them means more pixels, and it removes two failure modes that picking
 * one component had: no wand seed that can land on background, and no concern
 * about touching cells merging into one component.
 *
 * BACKGROUND IS THE ONE THING THAT MUST BE EXCLUDED, and it is the only reason
 * this thresholds at all. Background is camera offset and stray light; it does
 * not photobleach. Including a fraction f of it makes the measured decay (1-f)
 * of the true decay - and f varies with how confluent the field is, so it is
 * not even a constant bias. A field-varying under-correction that could track
 * condition is exactly what this pipeline exists to prevent.
 *
 * Thresholded on the PREBLEACH average rather than one frame: the same root-n
 * noise reduction the detector uses, on frames no excitation has touched.
 *
 * Re-derives its own copies rather than holding FrapDetect's open. That costs
 * one duplicate on a path that already reads the file, and it keeps the reject
 * branches in FrapDetect free to return without leaking a window.
 */
function FrapBuildUnexcitedMask() {
	FrapUnexcitedAreaPx = 0;
	fbSlice = ActualChannel(BleachChannel);

	selectImage("Original Image");
	run("Select None");
	run("Duplicate...", "title=UnexcitedSrc duplicate channels=" + d2s(fbSlice, 0));
	selectImage("UnexcitedSrc");
	/* One channel out of a series is a plain stack whose planes are its
	 * frames, and on one Duplicate ignores frames= and copies every frame
	 * [rulebook, Stacks and hyperstacks]: the prebleach frames are cut by plane,
	 * frame 1 by setSlice and the frames before the excitation by range=
	 */
	if (FrapPreFrames == 1) {
		setSlice(1);
		run("Duplicate...", "title=UnexcitedPre");
	} else {
		run("Duplicate...", "title=UnexcitedPreStack duplicate range=1-" + d2s(FrapPreFrames, 0));
		selectImage("UnexcitedPreStack");
		run("Z Project...", "projection=[Average Intensity]");
		rename("UnexcitedPre");
		close("UnexcitedPreStack");
	}
	close("UnexcitedSrc");

	/* Permissive by intent. This threshold is not segmenting a cell for
	 * measurement - it is answering "is there fluorophore here", and including a
	 * dim edge costs a little noise while excluding background is what stops the
	 * measured decay being diluted by pixels that never bleach.
	 */
	//Kept unthresholded so the reference's own prebleach brightness can be
	//measured through the finished mask - it goes in the diagnostics row, and
	//it is one of the few numbers that says whether this region is sensible.
	selectImage("UnexcitedPre");
	run("Duplicate...", "title=UnexcitedPreKeep");

	/* A ROLLING BALL, and only on this threshold.
	 *
	 * IT IS NOT A FLAT OFFSET. Subtract Background fits a rolling ball to the
	 * local minimum surface and takes that away, so it removes a background that
	 * VARIES ACROSS THE FRAME while leaving anything smaller than the ball
	 * alone. That is the point: this threshold separates cell from background
	 * over a whole field, so uneven illumination makes a global cut land
	 * differently on one side of it than the other.
	 *
	 * Nor is it the background subtraction the normalisation uses. That one is
	 * the region outside the cells that the operator optionally draws in ROI
	 * selection, and it removes camera offset from the MEASURED INTENSITIES.
	 * This is a segmentation aid for one threshold and touches no measurement.
	 *
	 * The excited region needs none of this: it is found on a DIFFERENCE image,
	 * where anything that did not change has already subtracted itself out.
	 *
	 * Radius in microns, converted here - a radius in pixels means something
	 * different at every objective.
	 */
	selectImage("UnexcitedPre");
	if (FrapUnexcitedRollingUm > 0) {
		getPixelSize(fbRbU, fbRbW, fbRbH);
		if (fbRbW <= 0) fbRbW = 1;
		fbRbPx = FrapUnexcitedRollingUm / fbRbW;
		run("Subtract Background...", "rolling=" + d2s(fbRbPx, 1));
	}
	//The range pinned to the data, never by resetMinAndMax, and Otsu at 16-bit -
	//see the excited region's threshold in FrapDetect. A prebleach averaged over
	//several frames is 32-bit, so it keeps 256 bins
	run("Select None");
	getRawStatistics(fbRn, fbRm, fbRlo, fbRhi);
	setMinAndMax(fbRlo, fbRhi);
	fbBins = "";
	if (FrapUnexcitedThreshold == "Otsu" && bitDepth() == 16) fbBins = " 16-bit";
	setAutoThreshold(FrapUnexcitedThreshold + " dark no-reset" + fbBins);
	getThreshold(fbLo, fbHi);
	if (fbLo < 0) {
		close("UnexcitedPre");
		close("UnexcitedPreKeep");
		return;
	}
	run("Convert to Mask");
	//Create Selection is asked which side is foreground, so an inverting LUT
	//here would select the complement - the whole field except the cells
	run("Grays");
	rename("FrapUnexcitedMask");

	/* The component the excited region sits in - the bleached cell - and nothing
	 * else in the field. doWand takes pixels, which is what FrapCentroidXPx/YPx
	 * are; the conversion from the calibrated centroid happened in FrapDetect.
	 *
	 * 8-CONNECTED, ON A COPY WITH ITS HOLES FILLED, AND THE HOLES TAKEN BACK OUT.
	 * The legacy wand traces the first edge to the right of the seed, so a seed
	 * left of a hole (a nucleus the threshold left dark) selected the HOLE, and
	 * the reference became background. The 8-connected wand traces the
	 * component's outside; filling the copy's holes first lets a seed that sits
	 * in one still find its cell; the AND with the mask puts the holes back out
	 * of the reference.
	 *
	 * Falls back to every cell pixel rather than refusing when the seed is not on
	 * a cell even with the holes filled, which happens when the prebleach
	 * threshold and the excursion threshold disagree about where the cell is. A
	 * reference over every cell in the field is a slightly weaker match to this
	 * one but corrects the same way, and it is far better than no reference at
	 * all. Which happened is recorded. Tested on the seed's pixel, not on the
	 * wand's answer: on background the wand selects the whole frame rather than
	 * nothing [TESTED].
	 */
	FrapUnexcitedWholeField = 0;
	fbSeedX = round(FrapCentroidXPx);
	fbSeedY = round(FrapCentroidYPx);
	selectImage("FrapUnexcitedMask");
	run("Select None");
	run("Duplicate...", "title=FrapUnexcitedFilled");
	run("Fill Holes");
	fbSeedV = getPixel(fbSeedX, fbSeedY);
	if (fbSeedV != 255) {
		FrapUnexcitedWholeField = 1;
		close("FrapUnexcitedFilled");
		selectImage("FrapUnexcitedMask");
		run("Select None");
	} else {
		doWand(fbSeedX, fbSeedY, 0, "8-connected");
		run("Create Mask");
		selectImage("Mask");
		rename("FrapUnexcitedCell");
		close("FrapUnexcitedFilled");
		imageCalculator("AND", "FrapUnexcitedCell", "FrapUnexcitedMask");
		close("FrapUnexcitedMask");
		selectImage("FrapUnexcitedCell");
		rename("FrapUnexcitedMask");
		run("Select None");
	}

	/* The excited region, cleared, and NOTHING BEYOND IT - see the note at
	 * FRAP_UNEXCITED_MIN_PX for why there is no margin.
	 *
	 * The larger of applied and detected radius. The applied shape is what gets
	 * measured, so it must come out; the detected extent is what was actually
	 * excited, so if the operator declared a smaller region than the data shows,
	 * the difference is real bleach and must come out too.
	 */
	getPixelSize(fbUnit, fbPW, fbPH);
	if (fbPW <= 0) fbPW = 1;
	fbDetR = sqrt(FrapAreaUm2 / PI);
	fbCutR = fbDetR;
	if (FrapAppliedRadiusUm > fbCutR) fbCutR = FrapAppliedRadiusUm;
	fbExPx = fbCutR / fbPW;
	/* RECORDED, so nothing downstream has to reconstruct it. The detection
	 * visualizer draws over this hole, and computing the same max() twice let
	 * the two disagree the moment a typed radius came back smaller than the
	 * detected one - the mask cleared the larger disc, the drawing covered the
	 * smaller, and a thin ring of reference showed outside the marked region.
	 */
	FrapUnexcitedHoleRPx = fbExPx;
	setColor(0);
	FrapOval(FrapCentroidXPx, FrapCentroidYPx, fbExPx);
	fill();
	/* A RECTANGLE COMES OUT AS ITSELF TOO. The disc is the equal-area radius of
	 * what was detected, and a strip (10 x 2 um) reaches well past it: its ends
	 * stayed in the reference, which then dipped at the excitation and
	 * recovered with the region. The rectangle FrapPreviewRegion and
	 * FrapApplyRegion measure, at the same centre and size, recorded for the
	 * detection check's drawing as the radius is.
	 */
	FrapUnexcitedHoleWPx = 0;
	FrapUnexcitedHoleHPx = 0;
	if (BleachShape == "Rectangle") {
		fbRw = BleachWidthUm;
		fbRh = BleachHeightUm;
		if (fbRw <= 0 || fbRh <= 0) {
			fbRw = sqrt(FrapAreaUm2);
			fbRh = fbRw;
		}
		fbRph = fbPH;
		if (fbRph <= 0) fbRph = fbPW;
		FrapUnexcitedHoleWPx = fbRw / fbPW;
		FrapUnexcitedHoleHPx = fbRh / fbRph;
		FrapRect(FrapCentroidXPx, FrapCentroidYPx, FrapUnexcitedHoleWPx, FrapUnexcitedHoleHPx);
		fill();
	}
	run("Select None");

	/* Foreground counted BEFORE anything calls Create Selection on this mask.
	 * What Create Selection does on a mask with no foreground is not
	 * established, and the one wrong answer - selecting the whole frame - would
	 * make the reference the entire image including background.
	 */
	getRawStatistics(fbN, fbMean);
	FrapUnexcitedAreaPx = round(fbN * fbMean / 255);
	if (FrapUnexcitedAreaPx < FRAP_UNEXCITED_MIN_PX) {
		close("FrapUnexcitedMask");
		close("UnexcitedPreKeep");
		FrapUnexcitedAreaPx = 0;
		return;
	}

	//The reference's prebleach brightness, measured through the mask that was
	//just built. Only reached once the foreground count is known to be non-zero.
	selectImage("FrapUnexcitedMask");
	run("Create Selection");
	selectImage("UnexcitedPreKeep");
	run("Restore Selection");
	getRawStatistics(fbRN, FrapUnexcitedMean);
	run("Select None");
	close("UnexcitedPreKeep");
	selectImage("FrapUnexcitedMask");
	run("Select None");
}

function FrapApplyRegion() {
	getPixelSize(faUnit, faPW, faPH);
	if (faPW <= 0) faPW = 1;
	if (faPH <= 0) faPH = 1;

	/* The effective radius of what was actually detected, whatever shape is
	 * applied over it. Recorded on every image and in every mode, because it is
	 * the only thing that makes a mismatch between the imposed region and the
	 * real one visible - a fixed 2 um disc sitting on a region that bleached 3 um
	 * across is silent in every other column.
	 */
	faDetectedR = sqrt(FrapAreaUm2 / PI);

	if (BleachShape == "Variable") {
		/* Nothing imposed. The mask built in FrapDetect is gone by now, so the
		 * component is re-expressed as an oval of equal area at the same centre -
		 * see the note in FileOpener on why the mask is not carried forward.
		 */
		FrapAppliedRadiusUm = faDetectedR;
		faRPx = faDetectedR / faPW;
		FrapOval(FrapCentroidXPx, FrapCentroidYPx, faRPx);
		return;
	}

	if (BleachShape == "Rectangle") {
		faW = BleachWidthUm;
		faH = BleachHeightUm;
		/* 0 in EITHER field detects both. A half-specified rectangle is not a
		 * decision anyone made - it is a field somebody did not fill in - and
		 * pairing a typed width with a detected height would silently produce a
		 * region matching neither.
		 */
		if (faW <= 0 || faH <= 0) {
			faSide = sqrt(FrapAreaUm2);
			faW = faSide;
			faH = faSide;
			BleachWidthUm = faW;
			BleachHeightUm = faH;
			ConfigPatch(StoredParameters, "BleachWidthUm=" + faW + "\n");
			ConfigPatch(StoredParameters, "BleachHeightUm=" + faH + "\n");
		}
		FrapAppliedRadiusUm = faDetectedR;
		faWPx = faW / faPW;
		faHPx = faH / faPH;
		FrapRect(FrapCentroidXPx, FrapCentroidYPx, faWPx, faHPx);
		return;
	}

	//Circle, the default shape
	faR = BleachRadiusUm;
	if (faR <= 0) {
		faR = faDetectedR;
		BleachRadiusUm = faR;
		/* Written back the first time it is measured. Without this a resumed run
		 * re-detects from whichever image the resume started on, and two halves
		 * of one dataset get two different radii with nothing recording it.
		 */
		ConfigPatch(StoredParameters, "BleachRadiusUm=" + faR + "\n");
	}
	FrapAppliedRadiusUm = faR;
	faRPx2 = faR / faPW;
	FrapOval(FrapCentroidXPx, FrapCentroidYPx, faRPx2);
}

/////////////////////////// the first question /////////////////////////////
/* OUTLINES DRAWN AROUND, this macro's first question (Setup is
 * one program for both branches): what the operator will outline in Draw ROIs,
 * which stamps it on every selection (SegmentedObject), so the measurement
 * programs and the analysis apps know what they measured.
 *
 * OR A FRAP OR FDAP SERIES, its fourth answer. That path draws no outline
 * around anything - the excited region is found from the data - so it is one
 * answer to this question rather than a setting beside it. Its region shape,
 * excited channel and background region are asked next (FrapSetupDialog), then
 * the detection is shown on one of this run's own series until its thresholds
 * are right (FrapCheckLoop), which can come back here.
 *
 * Refused until answered, as under Setup's table: "Choose" is offered first,
 * and a nucleus set stamped as cells would be measured as cells by every
 * routine that asks. Opens on the config's answer. Read back by position in
 * OutlineChoiceItems, never by its words. Written once settled, with every
 * FRAP / FDAP key (WriteOutlineSettings), so a run stopped on these screens
 * leaves the config as it was.
 */
function AskOutlinesDrawnAround() {
	//In a repeat, the first analysis's answers, with no window (OutlinesFromRepeat)
	aodRepeat = OutlinesFromRepeat();
	if (aodRepeat == 1) return;
	//A run started over opens on the sizes it was given, not on what the last one measured where that was 0
	BleachRadiusUm = BleachRadiusSetUm;
	BleachWidthUm = BleachWidthSetUm;
	BleachHeightUm = BleachHeightSetUm;
	aodItems = OutlineChoiceItems();
	aodTokens = OutlineChoiceTokens();
	aodOffer = Array.concat(aodItems, OUTLINE_FRAP);
	aodSettled = 0;
	while (aodSettled == 0) {
		aodDefault = aodItems[0];
		for (aodI = 1; aodI < aodTokens.length; aodI++) {
			if (SegmentedObject == aodTokens[aodI]) aodDefault = aodItems[aodI];
		}
		if (FrapEnabled == 1) aodDefault = OUTLINE_FRAP;
		Dialog.create("Outlines drawn around");
		Dialog.addMessage("What will the outlines be drawn around?", 14, "black");
		Dialog.addChoice("Outlines drawn around:", aodOffer, aodDefault);
		Dialog.addMessage("Every selection records what it was drawn around, and the\n"
			+ "measurement programs read it. A FRAP or FDAP series has no drawn\n"
			+ "outline, because its excited region is found from the data.");
		PlaceOperatorDialog();
		Dialog.show();
		aodPick = Dialog.getChoice();
		if (aodPick == OUTLINE_FRAP) {
			RefuseFrapOnMergedSeries();
			FrapSetupDialog();
			aodGo = FrapCheckLoop();
			if (aodGo == 1) {
				SegmentedObject = "";
				aodSettled = 1;
			}
		} else {
			aodAt = 0;
			for (aodK = 1; aodK < aodItems.length; aodK++) {
				if (aodItems[aodK] == aodPick) aodAt = aodK;
			}
			if (aodAt == 0) {
				showMessage("Outlines drawn around", "Choose what the outlines will be drawn around: whole cells,\n"
					+ "nuclei, something else, or nothing, for a FRAP or FDAP series.");
			} else {
				SegmentedObject = aodTokens[aodAt];
				BleachShape = "Disabled";
				FrapEnabled = 0;
				aodSettled = 1;
			}
		}
	}
	OutlinesAsked = 1;
	WriteOutlineSettings();
}

/* THE FIRST QUESTION IN A REPEAT (the Hand-drawn Image
 * processing's windows open no window in a repeat): the first analysis's
 * answers, which the menu seeded into the config from its settings, applied
 * as they stand - what the outlines are drawn around, or the FRAP / FDAP
 * setup, the detection check's thresholds included. A FRAP setup still meets
 * RefuseFrapOnMergedSeries. 1 when applied; 0 with no repeat, or when the
 * first analysis kept no answer (RepeatHolds): the question is then asked, the
 * operator being there to draw.
 */
function OutlinesFromRepeat() {
	ofrHeld = RepeatHolds("SegmentedObject");
	if (ofrHeld == 0) return 0;
	if (FrapEnabled != 1) {
		if (SegmentedObject == "") return 0;
	}
	if (FrapEnabled == 1) RefuseFrapOnMergedSeries();
	OutlinesAsked = 1;
	WriteOutlineSettings();
	return 1;
}

/* 1 when a repeat runs (RepeatValue) and the first analysis's Segmentation
 * settings.txt holds rhKey: a value this program can apply with no window,
 * which the menu has seeded into the config. 0 otherwise.
 */
function RepeatHolds(rhKey) {
	rhLines = RepeatSettingsLines("Segmentation settings.txt");
	if (rhLines.length == 0) return 0;
	rhWant = rhKey + "=";
	for (rh = 0; rh < rhLines.length; rh++) {
		if (startsWith(rhLines[rh], rhWant)) return 1;
	}
	return 0;
}

/* One of the sizes the setup was given (BleachRadiusSetUm and its fellows),
 * from the config's lines: fsDefault, the size the config holds, when it is
 * absent (a config written before them), unreadable or below 0.
 */
function FrapSetSize(fsLines, fsKey, fsDefault) {
	fsText = GetStoredParameter(fsLines, fsKey);
	if (fsText == "") return fsDefault;
	fsValue = parseFloat(fsText);
	if (isNaN(fsValue)) return fsDefault;
	if (fsValue < 0) return fsDefault;
	return fsValue;
}

/* A RESUMED FRAP RUN TAKES THE SIZE ITS FIRST HALF MEASURED, from
 * Diagnostics/FRAP detection.csv, where the setup left 0 and the config holds
 * none: the config was replaced since (the experiment chosen again in the main
 * menu), or a repeat's resume seeded the setup's 0 back. Without it the run
 * measures again on the first series it resumes on, and the two halves of one
 * dataset get two sizes with nothing saying so. The first row of this run's
 * shape whose applied size reads above 0; nothing on a fresh run, whose
 * BuildManifest cleared the file, or for Variable, which imposes none.
 * Patched into the config as FrapApplyRegion patches a measured size.
 */
function FrapSizesFromDetection() {
	if (FrapEnabled != 1) return;
	fsdNeed = 0;
	if (BleachShape == "Circle") {
		if (BleachRadiusUm <= 0) fsdNeed = 1;
	}
	if (BleachShape == "Rectangle") {
		if (BleachWidthUm <= 0) fsdNeed = 1;
		if (BleachHeightUm <= 0) fsdNeed = 1;
	}
	if (fsdNeed == 0) return;
	fsdPath = DocFile("FRAP detection.csv");
	if (!File.exists(fsdPath)) return;
	fsdRows = split(File.openAsString(fsdPath), "\n");
	//Columns by position, as WriteFrapDetectionRow writes them: 8 the shape, 9 to 11 the
	//applied radius, width and height
	for (fsd = 1; fsd < fsdRows.length; fsd++) {
		fsdRow = replace(fsdRows[fsd], "\r", "");
		fsdCells = split(fsdRow, ",");
		if (fsdCells.length < 12) continue;
		if (fsdCells[8] != BleachShape) continue;
		if (BleachShape == "Circle") {
			fsdR = parseFloat(fsdCells[9]);
			if (isNaN(fsdR)) continue;
			if (fsdR <= 0) continue;
			BleachRadiusUm = fsdR;
			ConfigPatch(StoredParameters, "BleachRadiusUm=" + fsdR + "\n");
			return;
		}
		fsdW = parseFloat(fsdCells[10]);
		fsdH = parseFloat(fsdCells[11]);
		if (isNaN(fsdW)) continue;
		if (isNaN(fsdH)) continue;
		if (fsdW <= 0) continue;
		if (fsdH <= 0) continue;
		BleachWidthUm = fsdW;
		BleachHeightUm = fsdH;
		ConfigPatch(StoredParameters, "BleachWidthUm=" + fsdW + "\n");
		ConfigPatch(StoredParameters, "BleachHeightUm=" + fsdH + "\n");
		return;
	}
}

/* 1 when the config holds no answer to the first question: no object, and not
 * set to a FRAP or FDAP shape. ReadSettingsFile reads anything but the three
 * object tokens as no object.
 */
function OutlinesUnanswered() {
	if (OutlinesAsked == 1) return 0;
	if (FrapEnabled == 1) return 0;
	if (SegmentedObject != "") return 0;
	return 1;
}

//The choice's labels and the tokens they stand for, position for position
function OutlineChoiceItems() {
	ociOut = newArray("Choose", "Whole cell", "Nucleus", "Other");
	return ociOut;
}

function OutlineChoiceTokens() {
	octOut = newArray("", "Cell", "Nucleus", "Other");
	return octOut;
}

/* Patches the keys this macro owns for what is segmented - SegmentedObject and
 * every FRAP / FDAP key - through ConfigPatch, which leaves every other line as
 * it was. Each value bare, as Setup writes them.
 * The sizes the batch measures on its first image are patched by
 * FrapApplyRegion, as before. Called as the question is settled, before any
 * size is measured, so the sizes now are the setup's own, and are kept as such
 * (BleachRadiusSetUm and its fellows). The text is OutlineSettings, which the
 * trail entry also carries as its repeat settings (ProcessingRepeatSettings).
 */
function WriteOutlineSettings() {
	BleachRadiusSetUm = BleachRadiusUm;
	BleachWidthSetUm = BleachWidthUm;
	BleachHeightSetUm = BleachHeightUm;
	wosPatch = OutlineSettings();
	ConfigPatch(StoredParameters, wosPatch);
}

/* The lines WriteOutlineSettings patches, the sizes as the setup gave them,
 * 0 for one to measure (BleachRadiusSetUm and its fellows): after the batch,
 * not the sizes FrapApplyRegion measured, which describe this experiment's
 * images, so a repeat measures its own.
 */
function OutlineSettings() {
	osOut = "SegmentedObject=" + SegmentedObject + "\n";
	osOut = osOut + "BleachShape=" + BleachShape + "\n";
	osOut = osOut + "BleachRadiusUm=" + BleachRadiusSetUm + "\n";
	osOut = osOut + "BleachWidthUm=" + BleachWidthSetUm + "\n";
	osOut = osOut + "BleachHeightUm=" + BleachHeightSetUm + "\n";
	osOut = osOut + "BleachRadiusSetUm=" + BleachRadiusSetUm + "\n";
	osOut = osOut + "BleachWidthSetUm=" + BleachWidthSetUm + "\n";
	osOut = osOut + "BleachHeightSetUm=" + BleachHeightSetUm + "\n";
	osOut = osOut + "BleachChannel=" + BleachChannel + "\n";
	osOut = osOut + "FrapBackgroundRegion=" + FrapBackgroundRegion + "\n";
	osOut = osOut + "FrapSpotThreshold=" + FrapSpotThreshold + "\n";
	osOut = osOut + "FrapUnexcitedThreshold=" + FrapUnexcitedThreshold + "\n";
	osOut = osOut + "FrapUnexcitedRollingUm=" + FrapUnexcitedRollingUm + "\n";
	return osOut;
}

/* The lines TuneReferenceBrightness patches: each channel's press on the
 * display screen (ReferenceBrightness<N>), as ReadReferenceBrightness or the
 * screen left them. One line per channel the array holds.
 */
function ReferenceBrightnessSettings() {
	rbsOut = "";
	for (rbsI = 0; rbsI < ReferenceBrightness.length; rbsI++) {
		rbsOut = rbsOut + "ReferenceBrightness" + (rbsI + 1) + "=" + d2s(ReferenceBrightness[rbsI], 0) + "\n";
	}
	return rbsOut;
}

/* THIS STAGE'S REPEAT SETTINGS (guidelines, Repeat analysis settings), the
 * fourth argument of its trail entry: the text of its two writers, so a key
 * added to either reaches the settings file with no other edit, then what
 * Setup decided that the images it opened were prepared under
 * (SetupDecisionSettings), as the automated Image processing carries them.
 * Repeat analysis seeds them into another experiment's config (hand
 * segmentation bars only the hand step): on Apply settings
 * only this program's first question, FRAP / FDAP setup, detection check and
 * display screen open on them, free to change; in a repeat run start to
 * finish they are applied with no window (OutlinesFromRepeat,
 * TuneReferenceBrightness), and Setup applies its own decisions. Draw ROIs'
 * own (its ROI tool) is in its entry.
 */
function ProcessingRepeatSettings() {
	prpOut = OutlineSettings();
	prpBright = ReferenceBrightnessSettings();
	prpOut = prpOut + prpBright;
	prpSetup = SetupDecisionSettings();
	prpOut = prpOut + prpSetup;
	return prpOut;
}

/* What Setup decided that the images this program opened were prepared under,
 * for its trail entry's repeat settings, each under its prefix so no key can
 * take a config key's name: the Image exclusion review's answer per row
 * (Records/Image exclusion answers.txt, "sat2=exclude", as Exclusion.sat2),
 * the flat-field choice (the first line of Manifests/Flat field choice.txt,
 * "1=1,2=0", as Flat.Channels), and the dark reference's record (Dark
 * reference/Dark reference.txt, every line, as Dark.). A file that is not
 * there adds nothing. Byte-identical with the automated Image processing's.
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

/* FRAP AND FDAP REFUSE A MERGED SERIES. It carries no time
 * calibration, even where its files were ordered by acquisition time, and a
 * recovery or a decay needs one. Asked as soon as FRAP or FDAP is chosen, so
 * nobody works through detection and Draw ROIs first. It stops only when every
 * image of the run was merged: in a run of both kinds the FRAP routine skips
 * the merged ones by name, in these same words where all are (RefuseAllMerged).
 *
 * The record's first two columns by position, each held through CsvSafe as
 * Setup wrote them. A record this cannot read merges nothing here, and the
 * routine then stops on it, which is where its headings are checked.
 */
function RefuseFrapOnMergedSeries() {
	rfPath = DocFile("Timecourse boundaries manifest.csv");
	if (!File.exists(rfPath)) return;
	rfLines = split(File.openAsString(rfPath), "\n");
	if (RelPaths.length == 0) return;
	for (rf = 0; rf < RelPaths.length; rf++) {
		rfRel = RelPaths[rf];
		rfCond = substring(rfRel, 0, indexOf(rfRel, "/"));
		rfCond = CsvSafe(rfCond);
		rfName = substring(rfRel, lastIndexOf(rfRel, "/") + 1);
		rfName = CsvSafe(rfName);
		rfHeld = 0;
		for (rk = 1; rk < rfLines.length; rk++) {
			rfLine = replace(rfLines[rk], "\r", "");
			rfCells = split(rfLine, ",");
			if (rfCells.length < 2) continue;
			if (rfCells[0] == rfCond) {
				if (rfCells[1] == rfName) rfHeld = 1;
			}
		}
		if (rfHeld == 0) return;
	}
	close("*");
	exit("FRAP and FDAP cannot measure merged series.\n \n"
		+ "Setup merged every series here from separate files, so they have no\n"
		+ "frame interval, and a recovery or a decay needs one.\n \n"
		+ "To read brightness at each acquisition, run the Hand-drawn Image processing\n"
		+ "again without FRAP or FDAP, then Draw ROIs, then Timecourse measurement.\n"
		+ "To fit a recovery or a decay, image the series as one file.");
}

/* THE FRAP / FDAP SETUP, asked when the first question is answered with a
 * FRAP or FDAP series: the excited region's shape, the excited channel (any
 * included one), and whether an extracellular background region is drawn on
 * each series in Draw ROIs. Opens on the config's answers. The sizes and the
 * thresholds are the detection check's (FrapCheckLoop).
 */
function FrapSetupDialog() {
	fsShapes = newArray("Circle", "Rectangle", "Variable");
	fsShape = fsShapes[0];
	if (FrapEnabled == 1) fsShape = BleachShape;
	fsCh = newArray(ChannelsDetected);
	fsLabels = newArray(ChannelsDetected);
	fsN = 0;
	for (fsI = 0; fsI < ChannelsDetected; fsI++) {
		if (ChannelUsed[fsI] != 1) continue;
		fsCh[fsN] = fsI + 1;
		fsLabels[fsN] = "Channel " + d2s(fsI + 1, 0);
		fsN++;
	}
	fsCh = Array.trim(fsCh, fsN);
	fsLabels = Array.trim(fsLabels, fsN);
	fsDefault = fsLabels[0];
	for (fsK = 0; fsK < fsN; fsK++) {
		if (fsCh[fsK] == BleachChannel) fsDefault = fsLabels[fsK];
	}
	Dialog.create("FRAP / FDAP setup");
	Dialog.addChoice("Region shape:", fsShapes, fsShape);
	Dialog.addChoice("Excited channel:", fsLabels, fsDefault);
	Dialog.addCheckbox("Subtract extracellular background", FrapBackgroundRegion);
	Dialog.addMessage("Choose subtraction only if every image has visible extracellular space.\n"
		+ "It needs a subtraction region chosen by hand on each series in Draw ROIs,\n"
		+ "and any image without one is not measured.", 12, "Black");
	PlaceOperatorDialog();
	Dialog.show();
	BleachShape = Dialog.getChoice();
	fsPick = Dialog.getChoice();
	FrapBackgroundRegion = Dialog.getCheckbox();
	FrapEnabled = 1;
	for (fsK = 0; fsK < fsN; fsK++) {
		if (fsLabels[fsK] == fsPick) BleachChannel = fsCh[fsK];
	}
}

/* THE FRAP / FDAP DETECTION CHECK (from Setup). Nothing here is
 * applied to anything: it runs the detection the batch will run on one of this
 * run's own series, opened as the batch opens it, draws what it found, and
 * lets the thresholds and sizes be changed until the picture is right. A
 * threshold choice that cannot be seen cannot be made.
 *
 * BOTH REGIONS ARE OUTLINED. The excited region is what will be measured and
 * the unexcited one is what it will be divided by, and an operator can only
 * judge the second if they can see where it went.
 *
 * On the images Setup prepared, as the batch reads them - flat-field
 * corrected and aligned - and the picture is drawn on the image it was found
 * on. A series the batch would refuse - a z stack or a single frame
 * (RequireTimeSeries) - is said so here, with the way back to the first
 * question.
 *
 * Returns 1 to go on, 0 to go back to the first question.
 */
function FrapCheckLoop() {
	if (RelPaths.length == 0) return 1;
	fcStay = "Re-render display";
	fcOther = "Preview a different image";
	fcBack = "Back to the first question";
	fcGo = "Finished, go on to the display brightness";
	fcIndex = PickPreviewIndex(-1);
	//Grows by one "_" per showing of the box - see the dialog below
	fcPrefix = "";
	fcNav = "";
	fcOut = -1;
	while (fcOut < 0) {
		close("*");
		setBatchMode(true);
		ResolveManifestEntry(RelPaths[fcIndex]);
		OpenSource(path, SourceIsPipeline);
		rename("Original Image");
		/* The channel record, before anything asks for a channel: a raw file has
		 * every channel, a converted one its included channels, and ActualChannel
		 * resolves the excited channel through the labels either way, as the
		 * batch's detection does on the same input.
		 */
		EnsureChannelLabels(ChannelsDetected);
		getDimensions(fcW, fcH, fcC, fcZ, fcT);
		fcWhy = "";
		if (fcT < 2) fcWhy = "This image has only one frame:\n" + ImageName + "\n \n"
			+ "A recovery or decay curve needs a time series, and Image processing\n"
			+ "stops at an image that is not one.";
		if (fcZ > 1) fcWhy = "This image is a z stack with " + d2s(fcZ, 0) + " slices:\n" + ImageName + "\n \n"
			+ "A FRAP or FDAP series must have one plane per channel per frame, and\n"
			+ "Image processing stops at one that does not.";
		if (fcWhy != "") {
			close("*");
			setBatchMode(false);
			fcWhyNav = newArray(fcOther, fcBack);
			Dialog.create("FRAP / FDAP detection check");
			Dialog.addMessage(fcWhy, 13, "Black");
			Dialog.addChoice("Proceed to:", fcWhyNav, fcOther);
			PlaceOperatorDialog();
			Dialog.show();
			fcPick = Dialog.getChoice();
			if (fcPick == fcBack) fcOut = 0;
			if (fcPick == fcOther) fcIndex = PickPreviewIndex(fcIndex);
			continue;
		}

		FrapDetect(ImageName);

		/* THE WHOLE SERIES, not a frame and not a projection: a spot has to be
		 * watched appearing at the excitation and recovering afterwards before
		 * anybody can say it is real. One channel - the excited one - because a
		 * composite would blend an unexcited channel over the very region being
		 * judged.
		 */
		fcSlice = ActualChannel(BleachChannel);
		selectImage("Original Image");
		run("Select None");
		run("Duplicate...", "title=FrapPreview duplicate channels=" + d2s(fcSlice, 0));
		selectImage("FrapPreview");
		run("Grays");
		run("Select None");
		resetMinAndMax();
		if (nSlices > 1) setSlice(1);
		autoBrightnessContrast();
		if (nSlices > 1) setSlice(1);
		fcMsg = "";
		if (FrapFound == 1) {
			selectImage("Original Image");
			FrapPreviewRegion();
			FrapBuildUnexcitedMask();
			if (FrapUnexcitedAreaPx > 0) {
				fcHolePx = FrapUnexcitedHoleRPx + 1;
				selectImage("FrapUnexcitedMask");
				run("Select None");
				run("Duplicate...", "title=FrapUnexcitedDraw");
				selectImage("FrapUnexcitedDraw");
				setColor(255);
				FrapOval(FrapCentroidXPx, FrapCentroidYPx, fcHolePx);
				fill();
				//The rectangle it cleared as well, a pixel wider, as the disc is
				if (FrapUnexcitedHoleWPx > 0) {
					FrapRect(FrapCentroidXPx, FrapCentroidYPx, FrapUnexcitedHoleWPx + 2, FrapUnexcitedHoleHPx + 2);
					fill();
				}
				run("Select None");
				run("Create Selection");
				selectImage("FrapPreview");
				run("Restore Selection");
				Overlay.addSelection("yellow", 1);
				run("Select None");
				close("FrapUnexcitedDraw");
				close("FrapUnexcitedMask");
			}
			selectImage("Original Image");
			FrapPreviewRegion();
			selectImage("FrapPreview");
			run("Restore Selection");
			Overlay.addSelection("cyan", 1);
			run("Select None");
			fcDetR = sqrt(FrapAreaUm2 / PI);
			fcPre = "(" + d2s(FrapPreFrames, 0) + " pre-excitation frames)";
			if (FrapPreFrames == 1) fcPre = "(1 pre-excitation frame)";
			fcMsg = "Excitation at frame " + d2s(FrapBleachFrame, 0)
				+ " of " + d2s(FrapSeriesFrames, 0)
				+ "   " + fcPre + "\n"
				+ "Excited region estimated radius " + d2s(fcDetR, 2) + " um";
			if (FrapUnexcitedAreaPx == 0) {
				fcMsg = fcMsg + "\nNo unexcited region was found. Nothing was above its threshold";
			}
		} else {
			fcMsg = "No excitation detected on this image.\n \n" + FrapReject;
		}
		close("Original Image");
		/* setBatchMode(false) keeps only the ACTIVE image and disposes every other
		 * hidden one [TESTED], so selecting the preview first is the teardown as
		 * well as the reveal.
		 */
		selectImage("FrapPreview");
		PreviewPark();
		setBatchMode(false);
		PlaceWorkImage();
		setTool("hand");
		selectImage("FrapPreview");
		getPixelSize(fcUnit, fcPW, fcPH);
		if (fcPW <= 0) fcPW = 1;
		fcRbPx = round(FrapUnexcitedRollingUm / fcPW);
		fcMethods = FrapThresholdList();
		/* Non-blocking: judging a region means scrolling through the series and
		 * zooming into it, which cannot be done under a modal dialog.
		 */
		Dialog.createNonBlocking("FRAP / FDAP detection check");
		Dialog.addMessage("Yellow: unexcited region.\n"
			+ "Cyan: excited region.", 12, "Black");
		Dialog.addMessage(fcMsg, 13, "Black");
		Dialog.addMessage(" ");
		Dialog.addMessage("Excited region", 15, "Black");
		Dialog.addChoice("Threshold:", fcMethods, FrapSpotThreshold);
		if (BleachShape == "Circle") {
			Dialog.addNumber("Radius", BleachRadiusUm, 3, 8, "um  (0 = measure it)");
		}
		if (BleachShape == "Rectangle") {
			Dialog.addNumber("Width", BleachWidthUm, 3, 8, "um  (0 = measure it)");
			Dialog.addNumber("Height", BleachHeightUm, 3, 8, "um  (0 = measure it)");
		}
		Dialog.addMessage("Adding the radius/shape of your excited region "
		+ "is highly recommended. \nIf set to 0.000, size will be detected from "
		+ "the first image analyzed and \nheld constant for all other images. \n ", 12, "Black");
		Dialog.addMessage("Unexcited region", 15, "Black");
		Dialog.addChoice("Threshold:", fcMethods, FrapUnexcitedThreshold);
		Dialog.addNumber("Rolling ball subtraction", fcRbPx, 0, 8,
			"px  (" + d2s(fcRbPx * fcPW, 2) + " " + fcUnit + ", 0 = off)");
		Dialog.addMessage("\nRolling ball background subtraction is for determining unexcited region only.\n"
			+ "Does not affect measured values\n ", 12, "Black");
		/* Defaulted from the last answer, as on the brightness screen: going on is
		 * not in this list, it is the box below, so nothing here can start the
		 * run by reflex. fcNav is "" on the first pass and matches neither test.
		 */
		fcNavItems = newArray(fcStay, fcOther, fcBack);
		fcNavDefault = fcStay;
		if (fcNav == fcOther) fcNavDefault = fcOther;
		Dialog.addChoice("Proceed to:", fcNavItems, fcNavDefault);
		if (BleachShape == "Variable") {
			Dialog.addMessage("Variable: the size is not fixed. Each region's size is found from its own\n"
				+ "series, and it is measured as a disc of that area at the region's center,\n"
				+ "so part of a region that is far from round is missed. Half-time scales\n"
				+ "with the square of region size, so half-times from differently sized\n"
				+ "regions are not comparable. Each series' size is in FRAP detection.csv.", 12, "Black");
		}
		/* The label carries a prefix that grows per pass: recalled ticked, the box
		 * would go on at the next OK meant to redraw.
		 */
		Dialog.addMessage(" ");
		Dialog.addMessage("When you are satisfied with detection, check the box below to proceed", 14, "black");
		Dialog.addCheckbox(fcPrefix + fcGo, false);
		PlaceTallOperatorDialog();
		Dialog.show();
		//Getter order mirrors adder order exactly; no getter names its field
		FrapSpotThreshold = Dialog.getChoice();
		if (BleachShape == "Circle") {
			BleachRadiusUm = Dialog.getNumber();
			if (isNaN(BleachRadiusUm)) BleachRadiusUm = 0;
			if (BleachRadiusUm < 0)    BleachRadiusUm = 0;
		}
		if (BleachShape == "Rectangle") {
			BleachWidthUm = Dialog.getNumber();
			if (isNaN(BleachWidthUm)) BleachWidthUm = 0;
			if (BleachWidthUm < 0)    BleachWidthUm = 0;
			BleachHeightUm = Dialog.getNumber();
			if (isNaN(BleachHeightUm)) BleachHeightUm = 0;
			if (BleachHeightUm < 0)    BleachHeightUm = 0;
		}
		FrapUnexcitedThreshold = Dialog.getChoice();
		fcRbGot = Dialog.getNumber();
		if (isNaN(fcRbGot)) fcRbGot = 0;
		if (fcRbGot < 0)    fcRbGot = 0;
		FrapUnexcitedRollingUm = fcRbGot * fcPW;
		fcNav = Dialog.getChoice();
		fcFinish = Dialog.getCheckbox();
		fcPrefix = fcPrefix + "_";
		if (fcNav == fcOther) fcIndex = PickPreviewIndex(fcIndex);
		if (fcNav == fcBack) fcOut = 0;
		if (fcFinish) fcOut = 1;
	}
	//Back under cover for what comes next, which expects nothing of its own open
	close("*");
	setBatchMode(true);
	return fcOut;
}

/* An oval of radius foR px, or a rectangle foW x foH px, centred on (foX, foY)
 * in pixels, ON WHOLE-PIXEL BOUNDS: every FRAP region is drawn through these.
 *
 * ImageJ measures an oval or a rectangle at fractional bounds as the one on
 * whole-pixel bounds, its left and top edges floored and its right and bottom
 * edges rounded [TESTED, ImageJ 1.54p: an oval at x 79.949, width
 * 40.133, a disc of 1265 pixels, measured 1313]. It always comes out the
 * larger, so the excited region drawn at a detected centre took in a ring of
 * unexcited pixels: on a 2 um spot at 0.1 um pixels the excitation
 * depth read 0.67 for 0.70 and the plateau rose with it, and the smaller the
 * spot in pixels the larger the share. Half-time and mobile fraction do not
 * move, since a constant share of unchanged pixels scales the curve and its
 * span alike. Rounded both ways here, so what is measured is the shape asked
 * for, to the nearest pixel, and centred.
 */
function FrapOval(foX, foY, foR) {
	foX0 = round(foX - foR);
	foY0 = round(foY - foR);
	foX1 = round(foX + foR);
	foY1 = round(foY + foR);
	if (foX1 <= foX0) foX1 = foX0 + 1;
	if (foY1 <= foY0) foY1 = foY0 + 1;
	makeOval(foX0, foY0, foX1 - foX0, foY1 - foY0);
}

function FrapRect(frX, frY, frW, frH) {
	frX0 = round(frX - frW / 2);
	frY0 = round(frY - frH / 2);
	frX1 = round(frX + frW / 2);
	frY1 = round(frY + frH / 2);
	if (frX1 <= frX0) frX1 = frX0 + 1;
	if (frY1 <= frY0) frY1 = frY0 + 1;
	makeRectangle(frX0, frY0, frX1 - frX0, frY1 - frY0);
}

/* Draws the region the batch would measure, at the declared shape, on whatever
 * image is current, and leaves it as the active selection. For the detection
 * check (FrapCheckLoop).
 *
 * DELIBERATELY NOT FrapApplyRegion. That function PATCHES THE CONFIG when a
 * size is left at 0, storing the value it detected. Doing that from inside a
 * preview loop would write a radius on every re-render and take the
 * auto-detect setting away the first time the operator looked at it. Here the
 * detected size is shown and nothing is stored; the batch does the storing, on
 * its own first image.
 */
function FrapPreviewRegion() {
	getPixelSize(fpUnit, fpPW, fpPH);
	if (fpPW <= 0) fpPW = 1;
	if (fpPH <= 0) fpPH = 1;
	fpDetR = sqrt(FrapAreaUm2 / PI);

	if (BleachShape == "Rectangle") {
		fpW = BleachWidthUm;
		fpH = BleachHeightUm;
		if (fpW <= 0 || fpH <= 0) {
			fpSide = sqrt(FrapAreaUm2);
			fpW = fpSide;
			fpH = fpSide;
		}
		FrapAppliedRadiusUm = fpDetR;
		fpWPx = fpW / fpPW;
		fpHPx = fpH / fpPH;
		FrapRect(FrapCentroidXPx, FrapCentroidYPx, fpWPx, fpHPx);
		return;
	}

	//Circle and Variable both draw a disc; Variable's is the detected size
	fpR = BleachRadiusUm;
	if (BleachShape == "Variable") fpR = fpDetR;
	if (fpR <= 0) fpR = fpDetR;
	FrapAppliedRadiusUm = fpR;
	fpRPx = fpR / fpPW;
	FrapOval(FrapCentroidXPx, FrapCentroidYPx, fpRPx);
}

function ChannelProcessor() {
	//Read before the channels are taken: Split Channels closes Original Image
	selectImage("Original Image");
	cpFlat = Property.get("FluoroMAP.FlatField");
	getDimensions(cpOw, cpOh, cpOc, cpOz, cpOt);
	/* SPLIT, NOT A DUPLICATE PER CHANNEL, where it can be: Split Channels hands
	 * each channel the planes it had, so the field is held once, where the
	 * copies beside Original Image held it twice. Not on the FRAP path, which
	 * reads Original Image after this function, nor on one channel, an RGB
	 * image or an included channel past the image's last slot, which keep the
	 * Duplicate.
	 */
	cpSplit = 0;
	if (FrapEnabled == 0 && cpOc > 1 && bitDepth() != 24) cpSplit = 1;
	for (i = 0; i < ChannelsDetected; i++) {
		if (ChannelUsed[i] != 1) continue;
		cpAt = ActualChannel(i+1);
		if (cpAt > cpOc) cpSplit = 0;
	}
	//Each included channel as "Channel<original number>": the merge string and the label loop below both key off it
	if (cpSplit == 1) {
		run("Select None");
		run("Split Channels");
		for (i = 0; i < ChannelsDetected; i++) {
			if (ChannelUsed[i] != 1) continue;
			cpAt = ActualChannel(i+1);
			selectImage("C" + d2s(cpAt, 0) + "-Original Image");
			rename("Channel" + (i+1));
		}
		for (cpK = 1; cpK <= cpOc; cpK++) {
			cpLeft = "C" + d2s(cpK, 0) + "-Original Image";
			if (isOpen(cpLeft)) close(cpLeft);
		}
	} else {
		for (i = 0; i < ChannelsDetected; i++) {
			if (ChannelUsed[i] == 1) {
				selectImage("Original Image");
				//Duplicate crops to the bounding box of any active selection
				run("Select None");
				//Only the slice index is resolved, because on a file with a channel dropped the two differ
				run("Duplicate...", "title=Channel" + (i+1) + " duplicate channels=" + ActualChannel(i+1));
			}
		}
	}

/* Merge active channels. cN is a position here and nothing more - it does not
 * decide the color. Merge Channels applies its slot colors only when every
 * source is grayscale, and otherwise leaves every source carrying the LUT it
 * arrived with [TESTED] - so a file the microscope colored merges
 * into whatever the microscope said, and a file it colored partly merges with
 * the rest left grey. Color is set explicitly by ApplyChannelLuts below.
 * The slot numbers still cap at c1-c7.
 */
	mergeString = "";
	for (i = 0; i < ChannelsDetected; i++) {
		if (ChannelUsed[i] == 1) {
			mergeString = mergeString + "c" + (i+1) + "=[Channel" + (i+1) + "] ";
		}
	}
	run("Merge Channels...", mergeString + "create");
	rename("Processed Image");

	/* The merge must have produced one window carrying every enabled channel.
	 * A silently failed merge leaves the duplicates open instead, and the rename
	 * above lands on one of them - which is then saved as the measurement image,
	 * one channel deep, with nothing erroring anywhere. UsedChannelCount comes
	 * from the config, so this is a number derived a different way than the
	 * image is.
	 */
	getDimensions(mw, mh, mc, mz, mt);
	if (mc != UsedChannelCount) exit("The merged image has " + RecordCount(mc, "channel", "channels") + ", but " + d2s(UsedChannelCount, 0) + " are included, for:\n" + path);

	/* THE FLAT-FIELD STAMP CARRIED ACROSS THE MERGE. Merge Channels keeps no
	 * property of its sources [TESTED], so without this a corrected
	 * field's selections would not say which channels Setup corrected.
	 * stamp says, would find none of them. Read at the top of this function.
	 */
	selectImage("Processed Image");
	if (cpFlat != "") Property.set("FluoroMAP.FlatField", cpFlat);

	/* Slot pos in the composite carries original channel i+1, and that mapping is
	 * what macro 3 rebuilds as ChannelSlot. Guarded: Stack.setChannel clamps on a
	 * single-image window, which is what a one-enabled-channel merge produces.
	 */
	pos = 0;
	for (i = 0; i < ChannelsDetected; i++) {
		if (ChannelUsed[i] == 1) {
			pos++;
			/* Every plane, not just the current z. A label belongs to a
			 * (c,z,t) plane [TESTED], so Stack.setChannel alone
			 * leaves a stack labelled one plane deep and any later Duplicate
			 * of a different slice carries no record.
			 *
			 * `pos` is rank among enabled channels, which is where the merge
			 * put this channel - correct whether the source arrived compacted
			 * or not, unlike channelPosition, which describes the source.
			 */
			for (lz = 1; lz <= mz; lz++) {
				for (lt = 1; lt <= mt; lt++) {
					if (mc * mz * mt > 1) Stack.setPosition(pos, lz, lt);
					setMetadata("Label", "Channel" + (i+1));
				}
			}
		}
	}
	if (mc * mz * mt > 1) Stack.setPosition(1, 1, 1);

	/* Before the contrast stretch and the RGB snapshot below, so both the
	 * measurement composite and the flattened image the operator draws on carry
	 * the chosen colors. The merge itself cannot be relied on to have colored
	 * anything - see the channel color section.
	 */
	ApplyChannelLuts();

	/* NOT ON THE FRAP PATH. FrapBuildUnexcitedMask reads its source channel off
	 * "Original Image", and it runs back in FileOpener AFTER this function - it
	 * draws onto the RGB image built below, and it needs the applied radius that
	 * FrapApplyRegion works out there. FileOpener closes the window the moment
	 * that block is done.
	 *
	 * Closing it here unconditionally is what produced "Original Image not found"
	 * in FrapBuildUnexcitedMask on every FRAP series that reached this stage.
	 */
	//Gone already when the channels were split
	if (FrapEnabled == 0 && isOpen("Original Image")) close("Original Image");
	selectImage("Processed Image");   //named rather than assumed after close()
	compositeID = getImageID();
	/* Per slot of the snapshot: its range at press 0 (the render's factor is
	 * measured there) and at the channel's own press (ReferenceBrightness<N>,
	 * BrightPressRange), and every press's range for the display window
	 * (RefStepLo, RefStepHi, RefStepTop, by RefStepsOf).
	 */
	cpZeroLo = newArray(UsedChannelCount);
	cpZeroHi = newArray(UsedChannelCount);
	cpNowLo = newArray(UsedChannelCount);
	cpNowHi = newArray(UsedChannelCount);
	RefStepLo = newArray(UsedChannelCount);
	RefStepHi = newArray(UsedChannelCount);
	RefStepTop = newArray(UsedChannelCount);
	//"" until ranged: a channel left empty has no list to send
	for (cpK = 0; cpK < UsedChannelCount; cpK++) {
		RefStepLo[cpK] = "";
		RefStepHi[cpK] = "";
	}
	cpSlots = 0;

/* The RGB snapshot bakes in the display range. The stretch is set on the
 * duplicate the snapshot is made from, never on the measurement composite
 * (set on every plane of the composite, it would be carried
 * into the duplicate, and then the RGB would be stretched a SECOND time, on its grey
 * histogram, which rewrites its pixels and undoes the per-channel balance). The
 * composite is never stretched: the display gamma autoBrightnessContrastFor
 * puts in a LUT would otherwise be saved with it into Temp/Images, and saved
 * files stay linear. The operator's press sets each
 * channel's range on the live duplicate before the bake, so no brightness is
 * ever applied to an RGB.
 *
 * The snapshot is taken from a duplicate of the stretched composite, never from
 * the composite itself. run("RGB Color") creates a new window from a
 * multi-channel composite, but converts a single-channel image in place - and in
 * that second case it would consume the measurement image. Converting a
 * throwaway duplicate makes both cases safe, and the single-enabled-channel case
 * reachable at all: without it the macro is left selecting a window that no
 * longer exists.
 */
	run("Select None");
	if (FrapEnabled == 1) {
		/* ONE CHANNEL, ONE FRAME, AND GREY.
		 *
		 * The operator draws the internal reference region on this picture by
		 * eye. A composite of every included channel would blend an unbleached
		 * channel's signal straight over the depleted region and hide the very
		 * thing being referenced - a silent judgement error at the one screen
		 * whose whole job is judging.
		 *
		 * The frame is the first POSTbleach one, because frame 1 shows no bleach
		 * at all and there would be nothing to see.
		 *
		 * Grey rather than the channel's assigned color. That color was chosen
		 * for figure legibility; this screen exists to spot a dim depletion, and
		 * a dark assigned color makes that harder. A deliberate exception, not
		 * an oversight.
		 *
		 * RANK AMONG INCLUDED CHANNELS, not ActualChannel. This image is the
		 * composite THIS function just merged, where slot k holds the k-th
		 * included channel - the mapping the label loop above stamps and the one
		 * macro 3 rebuilds as ChannelSlot. ActualChannel describes the SOURCE
		 * layout and is the other mapping in this file; using it here would
		 * snapshot the wrong channel silently.
		 */
		cpSlot = 0;
		cpRank = 0;
		for (cpI = 0; cpI < ChannelsDetected; cpI++) {
			if (ChannelUsed[cpI] != 1) continue;
			cpRank++;
			if (cpI + 1 == BleachChannel) cpSlot = cpRank;
		}
		/* ReadSettingsFile already refuses a bleach channel that is not included,
		 * so this cannot fire today. Kept because the alternative is
		 * "channels=0", which Duplicate does not reject - it would hand back some
		 * other channel and the operator would draw against it.
		 */
		if (cpSlot < 1) exit("Channel " + d2s(BleachChannel, 0) + " is the recorded bleached channel but is not\nin the merged composite for:\n" + path);
		cpFrame = FrapBleachFrame + 1;
		/* With one channel included the composite is a plain stack whose
		 * planes are its frames, and on one Duplicate ignores channels= and
		 * frames= and copies every frame [rulebook, Stacks and hyperstacks]: the
		 * frame is the plane setSlice makes current, copied alone
		 */
		getDimensions(cpPw, cpPh, cpPc, cpPz, cpPt);
		if (cpPc * cpPz == 1) {
			setSlice(cpFrame);
			run("Duplicate...", "title=RGBSource");
		} else {
			run("Duplicate...", "title=RGBSource duplicate channels=" + d2s(cpSlot, 0) + " frames=" + d2s(cpFrame, 0));
		}
		selectImage("RGBSource");
		run("Grays");
		cpBase = BrightPressBase(0);
		RefStepsOf(0, cpBase);
		cpRange = BrightPressRange(0, cpBase);
		setMinAndMax(cpRange[0], cpRange[1]);
		getMinAndMax(cpA, cpB);
		cpZeroLo[0] = cpA;
		cpZeroHi[0] = cpB;
		cpRange = BrightPressRange(ReferenceBrightness[BleachChannel - 1], cpBase);
		setMinAndMax(cpRange[0], cpRange[1]);
		getMinAndMax(cpA, cpB);
		cpNowLo[0] = cpA;
		cpNowHi[0] = cpB;
		cpSlots = 1;
	} else {
		/* ⚠ OBLIGATE PROJECTION ON A TIME SERIES, and it is the whole of this
		 * branch's timecourse handling.
		 *
		 * This image is the one the operator DRAWS ON in segmentation. Left as
		 * a series they would draw on whichever frame happened to be showing,
		 * and the selection would be a shape that existed at one arbitrary
		 * moment - with nothing in the output saying which. Per-frame drawing is
		 * off the table for this branch: a hand-drawn outline per frame is not
		 * something anybody can do reproducibly, and an ROI that varies with the
		 * operator's patience is a worse instrument than one fixed shape.
		 *
		 * So the operator gets ONE image: the maximum over the series, which is
		 * the union of everywhere the cell was. The measurement image saved to
		 * Temp/Images/ keeps every frame, so the crop segmentation writes still
		 * carries the whole series - only the thing drawn on is flattened.
		 *
		 * No `all` and no start/stop. On a c x 1 x t the projector takes the only
		 * non-channel axis and keeps the channels [TESTED]; `all`
		 * would ask for a per-frame projection of a singleton z axis, and a
		 * range built from `slices` would be stop=1 and truncate the projection
		 * to frame 1 [TESTED].
		 *
		 * Projected from Processed Image itself, which Z Project leaves as it
		 * was: a whole copy made first only to be projected held the series
		 * twice.
		 */
		getDimensions(rgW, rgH, rgC, rgZ, rgT);
		if (rgT > 1) {
			run("Z Project...", "projection=[Max Intensity]");
			rename("RGBSource");
		} else {
			run("Duplicate...", "title=RGBSource duplicate");
		}
		/* Each channel stretched on the picture that is baked, after the
		 * projection, so a series is ranged on its maximum rather than on
		 * whichever frame a per-plane stretch reached last. Z Project drops the
		 * slice labels [rulebook], so the brightfield flag comes from the merge's
		 * own mapping: slot k is the k-th included channel.
		 */
		selectImage("RGBSource");
		cpSlot = 0;
		//An RGB source has no range to set: setMinAndMax would rewrite its pixels
		cpLoop = ChannelsDetected;
		if (bitDepth() == 24) cpLoop = 0;
		for (cpI = 0; cpI < cpLoop; cpI++) {
			if (ChannelUsed[cpI] != 1) continue;
			cpSlot++;
			if (cpSlot > rgC) continue;
			if (rgC > 1) Stack.setChannel(cpSlot);
			cpBright = ChannelIsBrightfield(cpI + 1);
			cpBase = BrightPressBase(cpBright);
			RefStepsOf(cpSlot - 1, cpBase);
			cpRange = BrightPressRange(0, cpBase);
			setMinAndMax(cpRange[0], cpRange[1]);
			getMinAndMax(cpA, cpB);
			cpZeroLo[cpSlot - 1] = cpA;
			cpZeroHi[cpSlot - 1] = cpB;
			cpRange = BrightPressRange(ReferenceBrightness[cpI], cpBase);
			setMinAndMax(cpRange[0], cpRange[1]);
			getMinAndMax(cpA, cpB);
			cpNowLo[cpSlot - 1] = cpA;
			cpNowHi[cpSlot - 1] = cpB;
			cpSlots = cpSlot;
		}
	}
	/* THE SNAPSHOT PAINTED BY THE COMPOSITE RENDER (Composite render.groovy),
	 * as Draw ROIs paints the reference it draws on: the
	 * channels added without blowing out to yellow or white, where RGB Color
	 * clipped each colour on its own, at the factor that brings the whole
	 * field's 99.5th percentile to full brightness with every channel at press
	 * 0, so a press stays a press. One grey channel, the FRAP path's, comes out
	 * as RGB Color made it. With RenderKeep 1 the snapshot keeps a copy of the
	 * composite, for the display window's presses to repaint. No brightness is
	 * ever applied to the RGB itself: its range is in its pixels.
	 */
	selectImage("RGBSource");
	cpSrc = getImageID();
	cpW = getWidth();
	cpH = getHeight();
	cpF = 1;
	if (bitDepth() != 24) {
		SetSlotRanges(cpSrc, cpZeroLo, cpZeroHi, cpSlots);
		cpF = CompositeFactor(cpSrc, 0);
		SetSlotRanges(cpSrc, cpNowLo, cpNowHi, cpSlots);
	}
	newImage("RGB Image", "RGB black", cpW, cpH, 1);
	cpView = getImageID();
	cpOut = CompositeRenderCall("into " + d2s(cpSrc, 0) + " " + d2s(cpView, 0) + " " + d2s(cpF, 9) + " " + d2s(RenderKeep, 0));
	selectImage(cpSrc);
	close();

	selectImage("Processed Image");
	for (c = 1; c <= nSlices; c++) {
		setSlice(c);
		resetMinAndMax();
	}
}

/* Colors the composite ChannelProcessor has just merged.
 *
 * slot k holds the k-th included channel. That is the mapping the label loop
 * above stamps and the one macro 3 rebuilds as ChannelSlot, and it is a
 * property of how the merge was built - the duplicates went in in ascending
 * order of original channel number, so rank among included channels is where
 * each one landed.
 *
 * not ActualChannel, which is the other mapping in this file and the wrong one
 * here: it describes the source image's layout, and the source may have arrived
 * compacted or not. The composite is neither - it is what this function just
 * built. The comment on the label loop above makes the same distinction.
 *
 * Stack.setChannel clamps on a single-image window, which is exactly what a
 * one-included-channel run produces, so the guard is the same one the label
 * loop uses.
 */
function ApplyChannelLuts() {
	getDimensions(aclW, aclH, aclC, aclZ, aclT);
	aclSlot = 0;
	for (aclI = 0; aclI < ChannelsDetected; aclI++) {
		if (ChannelUsed[aclI] != 1) continue;
		aclSlot++;
		/* Would mean the composite has fewer channels than the config includes,
		 * which the assert after the merge already refuses. Kept because
		 * Stack.setChannel past the end is silent, and a color landing on the
		 * wrong channel is worse than a stop.
		 */
		if (aclSlot > aclC) exit("The composite has " + RecordCount(aclC, "channel", "channels") + " but channel " + d2s(aclI+1, 0) + " is included, for:\n" + path);
		/* Skipped after aclSlot++, never before it. An Unchanged channel still
		 * occupies a slot in the composite - the merge put it there like any
		 * other. Skipping the increment would slide every later channel's color
		 * one slot down, so channel 4's color would land on channel 3 and
		 * nothing would report it.
		 */
		if (ChannelColor[aclI] == "Unchanged") continue;
		if (aclC > 1) Stack.setChannel(aclSlot);
		ApplyNamedLut(ChannelColor[aclI]);
	}
	if (aclC > 1) Stack.setChannel(1);
}

/* The name Save gives one source file's outputs, less ".tif". One function,
 * because PrepareRun asks whether those outputs are on disk and must look for
 * exactly the name Save writes.
 */
function SavedBaseName(p, srcType) {
	sbnOut = File.getName(p);
	/* Trimmed by length, not by replace(). replace() takes a regular expression,
	 * so a SourceType of ".tif" is the pattern "any char + tif" - a file called
	 * "Ctif_sample.tif" loses the leading "Ctif" as well as the extension.
	 */
	if (endsWith(toLowerCase(sbnOut), toLowerCase(srcType))) {
		sbnOut = substring(sbnOut, 0, lengthOf(sbnOut) - lengthOf(srcType));
	}
	return sbnOut;
}

function Save() {
	baseName = SavedBaseName(path, SourceType);
	saveName = baseName + ".tif";

	//Created here rather than up front - see ResolveManifestEntry. Parent first,
	//so a condition that never reaches disk leaves no empty Temp tree behind.
	if (!File.exists(TempFolder)) File.makeDirectory(TempFolder);
	if (!File.exists(ImagesFolder)) File.makeDirectory(ImagesFolder);
	if (!File.exists(CompositeImagesFolder)) File.makeDirectory(CompositeImagesFolder);

	selectImage("RGB Image");
	/* NOT cleared on the FRAP path. Entry 0 is the detected bleach region, put
	 * there moments ago in FileOpener, and it is the whole reason this image is
	 * worth looking at. Clearing it would write a file that saves cleanly, opens
	 * cleanly, and carries an empty overlay - and macro 3 would present the
	 * operator a picture with no region marked on it and no error anywhere.
	 *
	 * The clear stays on the ordinary path, where macro 3's ROIMaker clears the
	 * overlay on entry regardless and nothing upstream should be leaving marks
	 * on a reference image.
	 */
	if (FrapEnabled == 0) Overlay.clear;
	/* Deselected before the save, the way the measurement image below is.
	 * saveAs writes an ACTIVE ROI into the TIFF header, and it reads back as a
	 * live selection sitting on top of the overlay - which macro 3 then hands
	 * the operator on the screen where they draw. A live selection is dragged
	 * rather than replaced, so a new shape cannot be started while the cursor
	 * is over it.
	 */
	run("Select None");
	saveAs("Tiff", CompositeImagesFolder + saveName);
	close();

	selectImage("Processed Image");
	run("Select None");
	//Where it sits on the camera, for every selection Draw ROIs cuts from it
	svStamped = PreparedFieldStamp(RelPath);
	/* THE EXCITATION FRAME, for the FRAP routine: the one FrapDetect
	 * found on the excited channel, the last frame before the excitation, which
	 * the operator checks on Draw ROIs' screen. Draw ROIs saves it with the
	 * series, and the routine normalises and fits every channel at it, once for
	 * the series, as the region is. Only where a region was found: Draw ROIs
	 * excludes a series with none.
	 */
	if (FrapEnabled == 1) {
		if (FrapFound == 1) Property.set("FluoroMAP.ExcitationFrame", d2s(FrapBleachFrame, 0));
	}
	/* A ONE-PLANE IMAGE THROUGH A DUPLICATE, as Setup's PreparedSave does. The
	 * merge made it in memory and labelled it there, and a saved one-plane
	 * image with any property comes back without that label [rulebook, Image
	 * properties], so a one-channel experiment's
	 * channel would be read as Channel1 whatever it was.
	 */
	getDimensions(svW, svH, svC, svZ, svT);
	if (svC * svZ * svT == 1) {
		svWas = getImageID();
		run("Duplicate...", "title=[Processed copy]");
		svCopy = getImageID();
		selectImage(svWas);
		close();
		selectImage(svCopy);
	}
	saveAs("Tiff", ImagesFolder + saveName);
	close();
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
//Import saved experiment information
function ReadSettingsFile() {
	if (!File.exists(StoredParameters)) {
		waitForUser("No experiment settings", "No saved settings were found for this experiment.\n \nRun Setup first. It saves the settings that every later\nprogram reads.");
		exit;
	}
	lines = split(File.openAsString(StoredParameters), "\n");
	BrightfieldChannels = BrightfieldChannelsFrom(lines, parseInt(GetStoredParameter(lines, "ChannelsDetected")));

	FilePath = GetStoredParameter(lines, "FilePath");
	ChannelsDetected = parseInt(GetStoredParameter(lines, "ChannelsDetected"));
	//A missing or malformed key gives NaN, and newArray(NaN) fails with a
	//message that says nothing about the config file.
	if (isNaN(ChannelsDetected) || ChannelsDetected < 1) exit("The saved settings are incomplete or cannot be read:\n" + StoredParameters + "\nRe-run Setup.");
	ChannelUsed = newArray(ChannelsDetected);
	for (i = 0; i < ChannelsDetected; i++) {
		ChannelUsed[i] = parseInt(GetStoredParameter(lines, "ChannelUsed" + (i+1)));
		if (ChannelUsed[i] != 1) ChannelUsed[i] = 0;
	}
	FileType = GetStoredParameter(lines, "FileType");

	/* FRAP / FDAP. Anything other than Disabled turns the path on, and an
	 * unreadable or absent value reads as Disabled - a config predating these
	 * keys is an ordinary experiment, which is the only safe direction to
	 * default. The three shape names are compared here rather than validated
	 * against a shared list: this macro has no dialog offering them, so a list
	 * would exist solely to be read once.
	 */
	BleachShape = GetStoredParameter(lines, "BleachShape");
	FrapEnabled = 0;
	if (BleachShape == "Circle")    FrapEnabled = 1;
	if (BleachShape == "Rectangle") FrapEnabled = 1;
	if (BleachShape == "Variable")  FrapEnabled = 1;
	if (FrapEnabled == 0) BleachShape = "Disabled";

	BleachRadiusUm = parseFloat(GetStoredParameter(lines, "BleachRadiusUm"));
	if (isNaN(BleachRadiusUm)) BleachRadiusUm = 0;
	if (BleachRadiusUm < 0)    BleachRadiusUm = 0;
	BleachWidthUm = parseFloat(GetStoredParameter(lines, "BleachWidthUm"));
	if (isNaN(BleachWidthUm)) BleachWidthUm = 0;
	if (BleachWidthUm < 0)    BleachWidthUm = 0;
	BleachHeightUm = parseFloat(GetStoredParameter(lines, "BleachHeightUm"));
	if (isNaN(BleachHeightUm)) BleachHeightUm = 0;
	if (BleachHeightUm < 0)    BleachHeightUm = 0;
	//The sizes the setup was given; a config written before them, the sizes above
	BleachRadiusSetUm = FrapSetSize(lines, "BleachRadiusSetUm", BleachRadiusUm);
	BleachWidthSetUm = FrapSetSize(lines, "BleachWidthSetUm", BleachWidthUm);
	BleachHeightSetUm = FrapSetSize(lines, "BleachHeightSetUm", BleachHeightUm);
	BleachChannel = parseInt(GetStoredParameter(lines, "BleachChannel"));
	if (isNaN(BleachChannel)) BleachChannel = 0;
	if (BleachChannel < 0)    BleachChannel = 0;
	//Only an exact 1 asks for the region; absent reads 0
	FrapBackgroundRegion = parseInt(GetStoredParameter(lines, "FrapBackgroundRegion"));
	if (isNaN(FrapBackgroundRegion)) FrapBackgroundRegion = 0;
	if (FrapBackgroundRegion != 1)   FrapBackgroundRegion = 0;

	//The first question's answer; anything but its three tokens is unanswered
	SegmentedObject = GetStoredParameter(lines, "SegmentedObject");
	if (SegmentedObject != "Cell") {
		if (SegmentedObject != "Nucleus") {
			if (SegmentedObject != "Other") SegmentedObject = "";
		}
	}

	/* Validated against the same list the detection check offers, falling back to Otsu.
	 *
	 * A MISSPELLED METHOD NEITHER ABORTS NOR FALLS BACK on its own: it prints
	 * "Invalid method" to the Log, leaves the threshold at -1..-1, and Convert
	 * to Mask two steps later runs its OWN auto-threshold - so a bad config
	 * value silently becomes an unnamed method. Validated here, and the
	 * -1 result asserted at both call sites regardless.
	 */
	FrapSpotThreshold = GetStoredParameter(lines, "FrapSpotThreshold");
	fsOk = IsFrapThreshold(FrapSpotThreshold);
	if (!fsOk) FrapSpotThreshold = "Otsu";
	FrapUnexcitedThreshold = GetStoredParameter(lines, "FrapUnexcitedThreshold");
	frOk = IsFrapThreshold(FrapUnexcitedThreshold);
	if (!frOk) FrapUnexcitedThreshold = "Triangle";
	FrapUnexcitedRollingUm = parseFloat(GetStoredParameter(lines, "FrapUnexcitedRollingUm"));
	if (isNaN(FrapUnexcitedRollingUm)) FrapUnexcitedRollingUm = 0;
	if (FrapUnexcitedRollingUm < 0)    FrapUnexcitedRollingUm = 0;

	/* Only what this macro consumes is read. ReferenceChannel, CorrectedChannel
	 * and ROITool belong to 1.3 and to macro 3; parsing them here would put four
	 * more variables on screen that nothing below ever looks at, and every one
	 * of them would be a candidate for a stale copy.
	 */
	if (FilePath == "" || FileType == "") exit("The saved settings have no experiment folder or no file type:\n" + StoredParameters + "\nRe-run Setup.");
	if (!File.isDirectory(FilePath)) exit("The experiment folder cannot be found:\n" + FilePath + "\nRe-run Setup.");

	UsedChannelCount = 0;
	for (i = 0; i < ChannelsDetected; i++) {
		if (ChannelUsed[i] == 1) UsedChannelCount++;
	}
	//Merge Channels with an empty option string opens its own dialog mid-run
	if (UsedChannelCount == 0) exit("No channels are included in Setup.\nRun Setup again and include at least one channel.");

	//After UsedChannelCount is settled: ReadChannelColors reads ChannelUsed to
	//decide whether a missing color matters.
	ReadChannelColors(lines);
	ReadReferenceBrightness(lines);
	/* Every included channel reaches the merge, and macro 3's integrity pass
	 * checks a selection against them all, so no channel can be measured that
	 * the saved image lacks (Setup's image quality scan, CheckedChannel, is
	 * Setup's own and read nowhere else).
	 */
}

/* The excited channel, checked against the channels Setup includes now. The
 * first question offers only included channels, but the answer is stored and
 * Setup can exclude the channel afterwards. Without this the detection would
 * run on whatever slice ActualChannel happened to return.
 *
 * Called after PrepareRun and the last place the first question is asked,
 * rather than in ReadSettingsFile: a run with nothing processed, or one the
 * operator starts over, answers it again, so a stale answer must not stop the
 * run before it is asked. A resumed run keeps its answer, so Setup is what can
 * mend it.
 *
 * Only when the FRAP path is on. On an ordinary experiment BleachChannel is
 * carried, never read, and 0 is its normal value.
 */
function FrapChannelCheck() {
	if (FrapEnabled != 1) return;
	if (BleachChannel < 1) exit("This experiment is set up as " + BleachShape + " FRAP or FDAP series, but no excited\nchannel is saved in its settings:\n" + StoredParameters);
	if (BleachChannel > ChannelsDetected) exit("The recorded excited channel is " + d2s(BleachChannel, 0) + ", but this experiment has only\n" + RecordCount(ChannelsDetected, "channel", "channels") + ":\n" + StoredParameters);
	if (ChannelUsed[BleachChannel - 1] != 1) exit("Channel " + d2s(BleachChannel, 0) + " is the recorded excited channel but is not included\nin the merge, so it is absent from every saved image.\n \nInclude it again in Setup to finish this run.");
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


/////////////////////////// reference image brightness /////////////////////////
/* Segmentation hands the operator a flattened RGB snapshot and asks them to
 * outline cells on it. That snapshot is built HERE, and its display range was
 * until now out of the operator's hands - on a dim marker, a picture they have
 * to draw on and cannot see. So it is tuned once, before the batch, and the
 * preview is rendered by ChannelProcessor itself: what is judged is what gets
 * written rather than a proxy for it.
 *
 * DISPLAY ONLY. It moves a display range and writes no pixel value, and the
 * measurement image is saved from "Processed Image", whose range
 * ChannelProcessor resets to raw on the way out. It IS an input to a human
 * judgement, which is why it goes in the Segmentation record.
 */

/* Each channel's press the config holds (ReferenceBrightness<N>), through
 * BrightPressRead: absent, a hand edit or a word from the named ladder is
 * press 0, so a config that has never met this screen renders what this
 * pipeline has always rendered.
 */
function ReadReferenceBrightness(lines) {
	ReferenceBrightness = newArray(ChannelsDetected);
	for (rrbI = 0; rrbI < ChannelsDetected; rrbI++) {
		rrbV = GetStoredParameter(lines, "ReferenceBrightness" + (rrbI + 1));
		ReferenceBrightness[rrbI] = BrightPressRead(rrbV);
	}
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

/* A stored press. Absent, a hand edit, or a word from the named ladder is
 * press 0, the pipeline's stretch and nothing more.
 */
function BrightPressRead(bprdV) {
	bprdN = parseInt(bprdV);
	if (isNaN(bprdN)) return 0;
	bprdDark = BrightPressDarker();
	bprdMost = BrightPressMost();
	if (bprdN < 0 - bprdDark) return 0;
	if (bprdN > bprdMost + 1) return 0;
	return bprdN;
}

/* Random rather than the first entry, and that matters more than it looks. The
 * manifest is sorted, so entry 0 is always the first condition alphabetically -
 * tuning on it and applying to the dataset would set one condition's brightness
 * for all of them, and brightness is exactly the property that tracks condition.
 *
 * Avoids the index already loaded so "preview a different image" always moves.
 */
function PickPreviewIndex(avoid) {
	if (RelPaths.length < 2) return 0;
	ppiNew = avoid;
	ppiTries = 0;
	while (ppiNew == avoid && ppiTries < 50) {
		//random can return exactly 1.0, which would index one past the end
		ppiNew = floor(random * RelPaths.length);
		if (ppiNew > RelPaths.length - 1) ppiNew = RelPaths.length - 1;
		ppiTries++;
	}
	return ppiNew;
}

/* THE DISPLAY SCREEN. The display window,
 * ChannelDisplay in Thresholding windows.js, beside a random image of the run:
 * a brightness row per included channel, View new image, and the only way out,
 * Finished, process all images with current display. It replaced one
 * Brightness: list for every channel and a Re-render display loop.
 *
 * WHAT THE PRESSES REACH: Draw ROIs' reference opens each channel at its press,
 * and every saved selection carries it (Draw ROIs' ApplySelectionDisplay), on
 * the base taken from the drawn cells there. A press moves a display range and
 * no pixel value.
 *
 * BRIGHTNESS IS LIVE. The preview is ChannelProcessor's own snapshot, what Draw
 * ROIs will show, painted by the composite render with RenderKeep on, so it
 * carries a copy of the composite: a press puts that press's range (RefStepLo,
 * RefStepHi, measured by ChannelProcessor) on one channel of the copy and
 * repaints (CompositeView in the windows file), and answers nothing. On the
 * FRAP path the snapshot is the bleached channel alone, so only its row
 * redraws; the others still step.
 *
 * View new image answers the window, and the preview is rebuilt from another
 * image (PickPreviewIndex). Closing the window stops the macro.
 *
 * A RESUMED RUN KEEPS THE BRIGHTNESS ITS FINISHED HALF WAS BUILT AT: offering
 * the screen would let one dataset carry selections at two renderings, with
 * nothing in the output saying which. Counted after SettleChannelColors, which
 * can start a new run, in which case nothing is on disk and it is offered.
 */
function TuneReferenceBrightness() {
	//Already asked before PrepareRun, on a run fresh from the start
	if (DisplayAskedEarly == 1) return;
	/* In a repeat, the first analysis's presses, seeded into the config and read
	 * by ReadReferenceBrightness, with no window; one that
	 * kept none is asked (RepeatHolds)
	 */
	trbRepeat = RepeatHolds("ReferenceBrightness1");
	if (trbRepeat == 1) return;
	if (RelPaths.length == 0) return;
	trbDone = 0;
	for (trbQ = 0; trbQ < RelPaths.length; trbQ++) {
		if (Analyzed[trbQ] == 1) trbDone++;
	}
	if (trbDone > 0) return;
	LoadDisplayWindow();

	trbDark = BrightPressDarker();
	trbMost = BrightPressMost();
	trbIndex = PickPreviewIndex(-1);
	trbSettled = 0;
	while (trbSettled == 0) {
		close("*");
		setBatchMode(true);
		ResolveManifestEntry(RelPaths[trbIndex]);
		OpenSource(path, SourceIsPipeline);
		rename("Original Image");
		/* The same two guards the processing loop applies, in the same order, so
		 * an image the run would refuse is reported before anyone tunes on it.
		 */
		if (FrapEnabled == 1) {
			RequireTimeSeries(ImageName);
		} else {
			getDimensions(trbW, trbH, trbC, trbZ, trbT);
			zAdvice = "Then start this program over instead of resuming. Setup prepares\nthe image again.";
			if (trbZ > 1) RejectZStack(ImageName, zAdvice);
		}
		EnsureChannelLabels(ChannelsDetected);
		//The FRAP snapshot is the bleached channel at its first bleached frame
		if (FrapEnabled == 1) FrapDetect(ImageName);
		RenderKeep = 1;
		ChannelProcessor();
		RenderKeep = 0;
		/* setBatchMode(false) keeps only the ACTIVE image and disposes every other
		 * hidden one [TESTED]; the snapshot's copy of the composite is no window,
		 * so it stays with the snapshot.
		 */
		selectImage("RGB Image");
		trbID = getImageID();
		PreviewPark();
		setBatchMode(false);
		PlaceWorkImage();
		setTool("hand");

		trbRows = "";
		trbSlot = 0;
		for (trbI = 0; trbI < ChannelsDetected; trbI++) {
			if (ChannelUsed[trbI] != 1) continue;
			trbSlot++;
			//The snapshot's channel this row redraws: its slot, or on the FRAP
			//path the bleached channel's one
			trbC = trbSlot;
			if (FrapEnabled == 1) {
				trbC = 0;
				if (trbI + 1 == BleachChannel) trbC = 1;
			}
			if (trbC > RefStepLo.length) trbC = 0;
			trbLo = "[]";
			trbHi = "[]";
			trbTop = trbMost + 1;
			if (trbC > 0) {
				trbLo = RefStepLo[trbC - 1];
				trbHi = RefStepHi[trbC - 1];
				trbTop = RefStepTop[trbC - 1];
				//A channel the snapshot did not range (an RGB source) still steps
				if (trbLo == "") {
					trbC = 0;
					trbLo = "[]";
					trbHi = "[]";
					trbTop = trbMost + 1;
				}
			}
			trbStep = ReferenceBrightness[trbI];
			if (trbStep > trbTop) trbStep = trbTop;
			trbLabel = JsQuote("Channel " + (trbI + 1));
			if (trbRows != "") trbRows = trbRows + ", ";
			trbRows = trbRows + "{label: " + trbLabel + ", step: " + d2s(trbStep, 0)
				+ ", first: " + d2s(0 - trbDark, 0) + ", last: " + d2s(trbTop, 0)
				+ ", c: " + d2s(trbC, 0) + ", lo: " + trbLo + ", hi: " + trbHi + "}";
		}
		//PlaceOperatorDialog's position
		trbY = screenHeight * 0.12;
		if (MainWindowH > 0) trbY = MainWindowH + 8;
		trbSpec = "{title: 'Channel display'"
			+ ", channels: [" + trbRows + "]"
			+ ", image: " + d2s(trbID, 0)
			+ ", labels: {next: " + JsQuote(DISPLAY_NEXT) + ", done: " + JsQuote(DISPLAY_DONE)
			+ ", brighter: " + JsQuote(DISPLAY_BRIGHTER) + ", darker: " + JsQuote(DISPLAY_DARKER)
			+ ", reset: " + JsQuote(DISPLAY_RESET) + "}"
			+ ", x: 0, y: " + d2s(trbY, 0) + ", beside: true"
			+ ", scripted: " + JsQuote(DisplayScripted) + "}";
		trbOut = DisplayWindowCall("'' + ChannelDisplay.show(" + trbSpec + ");");
		if (trbOut == "CANCEL") exit;
		if (trbOut == "HEADLESS") exit("The channel display needs a screen, and this ImageJ is running without one.");
		trbLines = split(trbOut, "\n");
		//Each assigned first: a string a user function returns is not passed on
		//where it stands [rulebook, restrictions on a user function call]
		trbButton = GetStoredParameter(trbLines, "button");
		trbV = GetStoredParameter(trbLines, "steps");
		trbSteps = split(trbV, ",");
		if (trbSteps.length != UsedChannelCount) exit("The channel display window returned the wrong number of channels:\n \n" + trbOut);
		//In the order the rows were added, the loop skipping on the same condition
		trbK = 0;
		for (trbI = 0; trbI < ChannelsDetected; trbI++) {
			if (ChannelUsed[trbI] != 1) continue;
			trbN = parseInt(trbSteps[trbK]);
			if (!isNaN(trbN)) {
				if (trbN >= 0 - trbDark && trbN <= trbMost + 1) ReferenceBrightness[trbI] = trbN;
			}
			trbK++;
		}
		trbKnown = false;
		if (trbButton == DISPLAY_NEXT) {
			trbIndex = PickPreviewIndex(trbIndex);
			trbKnown = true;
		}
		if (trbButton == DISPLAY_DONE) {
			trbSettled = 1;
			trbKnown = true;
		}
		if (!trbKnown) exit("The channel display window gave an answer FluoroMAP cannot read:\n \n" + trbOut);
	}

	/* Back under cover for the processing loop, which enters batch mode expecting
	 * nothing of its own to be open.
	 */
	close("*");
	setBatchMode(true);
	/* Patched into the config: this macro owns ReferenceBrightness<N>, and every
	 * program patches only the keys it owns (ConfigPatch). Absent reads as
	 * Standard. The text is ReferenceBrightnessSettings, which the trail entry
	 * also carries as its repeat settings (ProcessingRepeatSettings).
	 */
	trbPatch = ReferenceBrightnessSettings();
	ConfigPatch(StoredParameters, trbPatch);
}

/* One channel of the current image (the snapshot's source, at its slot) at
 * every press from the darkest, as the display window's lists, into RefStepLo,
 * RefStepHi and RefStepTop at rsIndex: the range BrightPressRange gives on
 * rsBase, read back as setMinAndMax stores it. Leaves the channel at its
 * brightest press; the caller sets the one it wants.
 */
function RefStepsOf(rsIndex, rsBase) {
	rsDark = BrightPressDarker();
	rsTop = BrightPressTop(rsBase);
	rsLo = "[";
	rsHi = "[";
	for (rsP = 0 - rsDark; rsP <= rsTop; rsP++) {
		rsRange = BrightPressRange(rsP, rsBase);
		setMinAndMax(rsRange[0], rsRange[1]);
		getMinAndMax(rsA, rsB);
		if (rsP > 0 - rsDark) {
			rsLo = rsLo + ", ";
			rsHi = rsHi + ", ";
		}
		rsLo = rsLo + d2s(rsA, 9);
		rsHi = rsHi + d2s(rsB, 9);
	}
	RefStepLo[rsIndex] = rsLo + "]";
	RefStepHi[rsIndex] = rsHi + "]";
	RefStepTop[rsIndex] = rsTop;
}

/* Reads the display window from the root the main menu passes, once per run,
 * with no fallback path, as Draw ROIs reads its window: a second place to look
 * is how a stale copy shadows the installed one.
 */
function LoadDisplayWindow() {
	ldwRoot = getArgument();
	if (ldwRoot == "") exit("Start Image processing from the FluoroMAP main menu.\n \n"
		+ ""
		+ "It cannot find its display window when it is started any other way.");
	if (!endsWith(ldwRoot, "/")) ldwRoot = ldwRoot + "/";
	ldwPath = ldwRoot + WINDOWS_REL;
	if (!File.exists(ldwPath)) exit("The display window is missing:\n" + ldwPath + "\n \n"
		+ "The installation is incomplete. Update FluoroMAP, then start this\nprogram over.");
	WindowsSource = File.openAsString(ldwPath);
	ldwAnswer = DisplayWindowCall("'' + typeof ChannelDisplay;");
	if (ldwAnswer != "object") exit("The display window could not be loaded:\n" + ldwPath + "\n \n"
		+ "Details for a bug report: [" + ldwAnswer + "]");
}

//One call into the window's file: its text with the call appended
function DisplayWindowCall(dwcCall) {
	dwcCode = WindowsSource + "\n" + dwcCall;
	dwcOut = eval("script", dwcCode);
	return dwcOut;
}

/* A string as a quoted JavaScript literal: backslash, quote and newline escaped.
 * Byte-identical to the copies in Setup, the automated Image processing and
 * Cell separation.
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
