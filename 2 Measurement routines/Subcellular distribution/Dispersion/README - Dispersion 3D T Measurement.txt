FluoroMAP Hub:
FluoroMAP Measurement processing:


Dispersion 3D T measures how evenly a signal is spread through every plane of each
selection on every frame of a time series with z, however bright it is, then
summarizes each readout over time
	-It has Dispersion 3D's readouts, each over every voxel of the selection on each
	 frame, then the summaries you tick (mean, SD, lowest, highest, first, last,
	 change, slope), one row per selection and channel
	-It reads the Timecourse 3D Selections folder in each condition, which
	 Segmentation and Draw ROIs write for time series with z when Save full z stacks
	 is On in Setup. It reads nothing else
	-A selection is its outline, drawn once, through every plane and every frame of
	 the z stack. The outline does not move, so a cell that moves is measured only
	 where the outline is
	-If your series drift, turn on Time drift in Setup before you segment. It moves
	 the z stacks and the projections of a series alike
	-Each row has the same identifiers as that selection's 2D time series row, and
	 every column name ends in _3D, so the results can be merged in the app
	-To be quantitative, acquisition settings must be identical, and auto-exposure
	 and auto-detector-voltage must be off


EVERY PLANE INSIDE THE OUTLINE IS MEASURED, including the planes above and below the
cell, where there is little or no signal.
	-So a stack with more empty planes looks less even, and a cell that moves up or
	 down through the stack changes its readouts by that alone. Compare cells acquired
	 over the same z range, and do not compare them with a Dispersion or Dispersion T
	 run
	-A microscope blurs two to three times more in z than in x and y. This is not
	 corrected
	-Selection_Volume_um3_3D is the outline's area times the stack's depth, the
	 same on every frame


MEMORY AND TIME. The program opens one series at a time and measures it one frame at a
time.
	-Before opening any series, it works out from each file's header how much
	 memory the series needs: about twice the series' size, and more when you
	 measure in a mask
	-A selection that needs more than nine tenths of ImageJ's free memory is
	 skipped, and named in the end-of-run window with what it needs. To measure
	 it, give ImageJ more memory in Edit > Options > Memory & Threads
	-The window says how much memory the largest selection needs, and about how
	 long the run takes for each channel chosen
	-The settings record the time taken per frame and per selection


Protocol:
1. Run it from the main menu: Measurement selection, Z-stacks + T-series, Dispersion
   (under Non-thresholding measurements)
	-On the main menu you can choose the experiment folder or its _FluoroMAP Results
	 folder. Either way the program reads and writes in _FluoroMAP Results

2. MASKS. This window opens first, only when another measurement has saved masks
   with z planes and frames for these selections. Choose Measure with a mask or
   Measure without a mask. If several masks are saved, the next window lists them
   and you pick one. A selection without that mask is skipped, named in the
   end-of-run window and counted in the settings. Masks made on a projection, on a
   z stack with one frame or on a time series with one plane are not offered

3. THE MEASUREMENT WINDOW opens beside a randomly chosen selection, on the middle
   plane of its middle frame. From top to bottom it has the output, a button per
   channel, the readouts, the background, the timing and the summaries over time
	-No channel is chosen to start. Pressing one shows it on the selection. Each
	 channel you choose gives one row per selection
	-There is no threshold to set
	-If you applied another experiment's settings with Repeat analysis, the window
	 opens on them, and you can change them


OUTPUT, the first row:
	Population    one row per selection and channel, in the results file the
	              analysis apps read
	Time traces   the same results file, and a second file, _Dispersion 3D T
	              Traces.csv, with each readout's value on every frame: a row per
	              selection, channel and frame, and per part when you measure in a
	              mask. The analysis apps cannot read it


READOUTS have three boxes each, and are measured on every frame:
	Total          the whole selection, through every plane
	In mask        the part of the selection inside that frame's planes of the mask
	Outside mask   the part of the selection outside them
	Gini coefficient              Intensity_Gini_Coefficient_3D, how unevenly the
	                              signal is shared among the region's voxels: 0
	                              when even, near 1 when it is all in one voxel
	Coefficient of variation      Intensity_Coefficient_of_Variation_3D, the standard
	                              deviation of the voxel values divided by their mean
	Half-signal volume fraction   Half_Signal_Volume_Fraction_3D, the fraction of the
	                              region's voxels, brightest first, that holds
	                              half its signal: 0.5 when even
	Selection volume              Selection_Volume_um3_3D, the region's volume in
	                              cubic microns. The whole selection's is the same
	                              on every frame and always saved, so its Total
	                              starts unticked
The three statistics' Totals are ticked to start. When you measure in a mask,
their other boxes and the volume's In mask and Outside mask are too. Every
statistic is over all the voxels of the region on that frame at once.
	-EACH PART IS MEASURED AS IF IT WERE THE WHOLE SELECTION. Its Gini and CV
	 describe only the voxels in that part, and its half-signal fraction is a
	 fraction of that part's volume
	-A part with no voxels on a frame has a volume of 0 there and no value for the
	 rest. A part with one voxel has no value for the three statistics


OVER TIME has eight boxes, which apply to every readout and part ticked: Mean, SD
(over n - 1), Min, Max, First and Last (the first and last frames with a value),
Change (Last minus First) and Slope (least squares against time, per minute, or
per frame with Frame numbers only). Mean and Slope are ticked to start. A frame
with no value is left out of every summary and is not counted as 0. SD, Change and
Slope need two frames with a value.
Column names have the summary, then the part, then the unit:
Intensity_Gini_Coefficient_Mean_3D,
Intensity_Coefficient_of_Variation_Slope_in_Mitochondrial_Mask_per_min_3D,
Selection_Volume_Mean_outside_Mitochondrial_Mask_um3_3D.
Every row also has Frame_Count_3D, Frame_Count_in_<mask>_3D and
Frame_Count_outside_<mask>_3D for each part measured (the frames where it has
voxels), and Selection_Volume_um3_3D. Bleaching is not corrected. The three
statistics do not depend on brightness, but a frame that has faded close to the
background looks more even.


TIMING. Report times and rates in Seconds or Frame numbers only. Choose frame
numbers when the speed of the change does not matter, not to avoid typing the
interval. The time between frames is filled in from the first series, or is 1 if
that series records none, so check it. In Seconds, a series whose recorded
interval differs by more than 1% is skipped and named. Series merged by Setup from
separate files have no frame interval, so they are not measured. The end-of-run
window counts them.


SUBTRACT BACKGROUND, under the readouts, is ticked to start. It subtracts each
frame's field background of the selection's z stack: the most common pixel value
outside every outline in the field and a 4 um margin, over every plane of that
frame. Segmentation and Draw ROIs record one value per frame for each channel. The
box is grayed until the Gini coefficient, the coefficient of variation or the
half-signal volume fraction has a box ticked, because it does not change the
volume.
	-It is not the value measured on the 2D time series, which comes from the
	 projection
	-CV is SD / (mean - background). For Gini and the half-signal fraction, a
	 voxel below the background counts as no signal (0)
	-It changes all three statistics, because an offset adds an even amount of
	 signal everywhere. Do not compare results measured with it and without it.
	 The settings line "Subtract background" says which a file is
	-A region whose mean on a frame is not above that frame's background has no
	 value for the three statistics there, and the end-of-run window counts these
	-Older selections have no field background recorded for their z stack. They
	 use the most common value outside their own outline on each frame instead,
	 which a bright neighboring cell can raise. The settings count them and the
	 end-of-run window names them. Run Segmentation again to record the field's
	-The box is shown only when the first selection's background can be read on
	 every channel and frame. When it is ticked, a selection whose background
	 cannot be read on a channel you measure, on any frame, is skipped and named


DRIFT. The settings count the series that were drift corrected, partly corrected,
not measured, off, or saved with no record of it. The end-of-run window says when
any series was not drift corrected on every frame.


Results are saved in _FluoroMAP Results, in _Measurement - Dispersion 3D
T/_Dispersion 3D T Results.csv. When you measure in a mask, the names include it:
_Measurement - Dispersion 3D T-<mask>/_Dispersion 3D T-<mask> Results.csv.

Dispersion 3D T Settings.csv, saved beside the results, records the choices you
made in the windows, where the time between frames came from, the voxel size and
planes, whether the series were drift corrected, the memory and time used, and how
many selections were measured and skipped. The experiment's _Measurement
record.txt has a shorter entry with the choices you made, the series measured and
any skipped.


Read the end-of-run window when the program finishes. It names or counts:
	-Selections too large for memory, with what each needs
	-Selections skipped for another time between frames, no outline, no mask or no
	 readable background, and merged series
	-Older selections whose background was read outside their own outline
	-Selections with a different voxel size from the first one. Each is measured
	 with its own. Check that you meant to use two objectives or z steps
	-Regions on a frame with no signal above the background, or with a histogram
	 that could not be used. Those frames are left out of the summaries
	-Series that were not drift corrected on every frame
	-Any MISMATCH: the files found, selections measured and rows written do not
	 agree. Do not upload the results of a run that reports one
