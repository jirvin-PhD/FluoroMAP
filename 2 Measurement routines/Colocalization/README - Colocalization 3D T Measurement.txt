FluoroMAP Hub:
FluoroMAP Measurement processing:


Colocalization 3D T measures how two channels overlap in a z stack on every frame
of a time series, then summarizes each readout over time
	-It measures what Colocalization 3D measures, on every frame, for every pair of
	 channels you tick: Pearson's correlation, Manders' coefficients, the fraction
	 of volume colocalized, Pearson's correlation above the thresholds, and
	 Costes' threshold. The results have one row per selection and channel, with
	 the summaries over time you tick (mean, SD, lowest, highest, first, last,
	 change, slope)
	-Each channel's threshold is either Costes', found on each frame, or a mask
	 with z planes and frames saved by another measurement
	-Every readout can also be measured inside and outside a saved mask
	-It reads selections that kept their z planes and their frames, in the
	 Timecourse 3D Selections folder of each condition in _FluoroMAP Results.
	 Segmentation and Draw ROIs write them for time series with z when Save full z
	 stacks is On in Setup
	-Each selection is one outline through every plane and every frame. The outline
	 does not move, so a cell that moves is measured only where the outline is.
	 The planes above and below the cell are inside it
	-If Setup corrected the drift of a time series, its z stacks were shifted by
	 the same amounts
	-The rows have the same identifiers as the selection's 2D time series results,
	 and every column ends in _3D, so you can load both files together in the app
	-A microscope blurs two to three times more in z than in x and y, and channels
	 can focus at different depths. Neither is corrected. Use confocal or
	 deconvolved stacks, and compare only selections imaged on the same microscope
	 with the same settings
	-This program works with any type of segmentation that kept z and frames.
	 Nothing else needs installing


MEMORY AND TIME. Each selection is opened whole, then measured one frame at a time.
	-Before opening anything, the program works out how much memory each selection
	 needs from its file's header. A selection that needs more than nine tenths
	 of ImageJ's free memory is skipped, and the end-of-run window lists it with
	 what it needs. To measure it, give ImageJ more memory in Edit > Options >
	 Memory & Threads
	-The setup window says how much memory the largest selection needs, and about
	 how long the run takes for each pair of channels
	-The settings record how long each frame and each selection took


Protocol:
1. Run Colocalization from the FluoroMAP main menu, on Z-stacks + T-series
	-On the main menu you can choose the experiment folder or its _FluoroMAP
	 Results folder. Either way the program reads and writes in _FluoroMAP
	 Results

2. MASKS. This window opens first, only when another measurement has saved masks
   with z planes and frames for these selections. Choose Measure with a mask or
   Measure without a mask. If several masks are saved, the next window lists them
   and you pick one. The mask you pick is the region, read plane by plane on each
   frame
	-A selection without that mask, or with one whose planes or frames do not fit
	 it, is skipped, named in the end-of-run window and counted in the settings

3. THE SETUP WINDOW has the output, a button per channel, the readouts, the timing
   and the summaries over time, beside the middle plane of the middle frame of a
   randomly chosen selection
	-Choose two or more channels. Every pair is measured, the lower channel first.
	 Pressing a channel shows it on the selection
	-If you applied another experiment's settings with Repeat analysis, the window
	 opens on them, and you can change them

4. THE THRESHOLDS WINDOW comes next, only when other masks with z planes and frames
   are saved for these selections. Each channel you chose has a row of buttons:
   Costes, then each saved mask with the program that saved it. Every row starts on
   Costes. Back returns to the setup window
	-The mask you measure in cannot also be a channel's threshold, so it is not
	 listed
	-Two channels cannot use the same mask, and the results folder's name can be at
	 most 100 characters


OUTPUT, the first row:
	Population    one row per selection and channel, in the results file the
	              analysis apps read. Always written
	Time traces   also a row per selection, channel and frame, in
	              _Colocalization 3D T Traces.csv beside the results. The analysis
	              apps cannot read that file


READOUTS have three boxes each: Total, In mask and Outside mask. Total is ticked to
start, and all three are when you measure in a mask. The two mask boxes are grayed
when you don't. On every frame, for each pair, over every voxel of the part:
	Pearson's correlation      how closely the two channels rise and fall
	                           together (-1 to 1)
	Pearson's correlation      the same as Pearson's correlation, over only the
	above the thresholds       voxels above both channels' thresholds. NaN with fewer
	                           than 3 such voxels
	Fraction of intensity      Manders' coefficient: of one channel's intensity
	colocalized                in the voxels above its threshold, the share in
	                           voxels where the other channel is above its
	                           threshold too (0 to 1). M1 for the lower channel,
	                           M2 for the higher
	Fraction of volume         of one channel's volume above its threshold, the
	colocalized                share where the other channel is above its
	                           threshold too (0 to 1), however bright either is
	Costes threshold           each channel's own threshold in the pair
The outline does not change over time, so the selection's volume is one number,
written on every row.
Subtract background is ticked to start. It changes Fraction of intensity colocalized
and nothing else, so it is grayed when that readout is not ticked.


TOTAL, IN MASK AND OUTSIDE MASK are three parts of the selection, each measured on
its own on each frame:
	Total          every voxel inside the outline on every plane
	In mask        inside the outline and inside the mask on that frame, plane by
	               plane
	Outside mask   inside the outline and outside the mask on that frame
	-Costes' thresholds are found again in each part
	-If a part is empty on a frame, that frame has no value there and is left out
	 of the summaries. It is not counted as 0. The end-of-run window counts these
	 frames


COSTES' THRESHOLD (Costes et al. 2004) is found for each selection, each pair and
each frame, with every plane of that frame pooled. A line is fitted through the two
channels' voxels. One channel's threshold steps down one gray level at a time, and
the other's follows the line. They stop at the first step where the voxels that are
not above both thresholds no longer correlate. Every step is tried, so the same
voxels always give the same thresholds.
	-On a frame where a pair has no threshold, it has no fractions, no threshold
	 and no Pearson's correlation above the thresholds. That frame is left out of
	 their summaries and is not counted as 0. The end-of-run window counts these
	 frames and pairs and says why. This is common in z stacks, because the haze
	 above and below the cell is shared by every channel


WHEN A CHANNEL USES A MASK AS ITS THRESHOLD:
	-On each frame, the voxels inside the mask count as above threshold in that
	 channel, plane by plane
	-Pearson's correlation still covers the whole selection
	-A Costes channel paired with it keeps the threshold Costes' method finds for
	 the two channels on that frame
	-The channel with the mask has no Costes threshold, so those columns are NaN
	-On a frame where the mask is empty inside the outline, that channel's
	 fractions have no value and the other channel's are 0
	-A selection without the mask, or with one whose planes or frames do not fit
	 it, is skipped, named in the end-of-run window and counted in the settings


OVER TIME has eight boxes, which apply to every readout and part ticked: Mean, SD
(over n - 1), Min, Max, First and Last (the first and last frames with a value),
Change (Last minus First) and Slope (least squares against time, per minute, or per
frame with frame numbers only). Mean and Slope are ticked to start. SD, Change and
Slope need two frames with a value. Tick only the ones you need: three channels, five
readouts and eight summaries make 120 columns, and three times that in all three
parts.
	-Photobleaching is not corrected. A correlation or a fraction does not change
	 when a whole channel dims, but a Costes threshold falls with it


TIMING. Report times and rates in Seconds, or in Frame numbers only when the speed
of the change does not matter. The time between frames is filled in from the first
series, or is 1 if that series records none, so check it. In Seconds, a series
whose recorded interval differs from it by more than 1% is skipped and named. A
series Setup merged from separate files has no frame interval, so it is skipped
and counted.


SUBTRACT BACKGROUND takes the field background of each frame's z stack off every
voxel that Fraction of intensity colocalized adds up. It is the most common raw
value outside every outline in the field on that frame, over every plane, the same
value every 3D measurement subtracts. Pearson's correlations, Fraction of volume
and the voxels above the thresholds do not change with it. The box is not shown
when the first selection's background could not be read on every channel and
frame, and nothing is subtracted then. A selection whose background cannot be read
on a channel you measure is skipped, named and counted.


DRIFT. The settings record whether Setup's drift correction worked on each series, and
the end-of-run window says when any series was not drift corrected on every frame.


Results are saved in _FluoroMAP Results, in _Measurement - Colocalization 3D T/
_Colocalization 3D T Results.csv, with the traces file beside it if you chose Time
traces.
	-WHEN YOU MEASURE IN A MASK, the folder and its files include the mask's name:
	 _Measurement - Colocalization 3D T-Nuclear_Mask
	-WHEN A CHANNEL USES A MASK AS ITS THRESHOLD, the names list every chosen
	 channel's threshold in channel order: _Measurement - Colocalization 3D
	 T-Costes-Mitochondrial_Mask. If you also measure in a mask, "at" separates
	 the two: _Measurement - Colocalization 3D T-Nuclear_Mask-at-Costes-
	 Mitochondrial_Mask
	-ONE ROW PER SELECTION PER TICKED CHANNEL. The Channel column names the row's
	 channel. Each row has Selection_Volume_um3_3D (the outline's area times the
	 stack's depth), Frame_Count_3D (the frames measured), then a column for every
	 other channel, readout and summary ticked. With Pearson's correlation, Mean
	 and Slope ticked and channels 2 and 4, Channel 2's row has:
		Selection_Volume_um3_3D
		Frame_Count_3D
		Pearson_Correlation_with_Channel4_Mean_3D
		Pearson_Correlation_with_Channel4_Slope_per_min_3D    _per_frame_3D with
		                                                      frame numbers only
	-IN MASK AND OUTSIDE MASK COLUMNS have the mask's name after the summary and
	 before any rate and the _3D:
	 Pearson_Correlation_with_Channel4_Mean_in_Nuclear_Mask_3D.
	 Frame_Count_in_Nuclear_Mask_3D and Frame_Count_outside_Nuclear_Mask_3D are the
	 numbers of frames where each part has voxels
	-A channel's columns with itself are NaN, and so is any value that cannot be
	 calculated. The app reads NaN as NA
	-Selection_Volume_um3_3D is in cubic micrometers (um^3)
	-WITH TIME TRACES, _Colocalization 3D T Traces.csv has a row per selection,
	 channel and frame: Label (the channel, condition, selection and image), Frame
	 from 1, Time_s (or Time_frames from 0), then each readout ticked, NaN where
	 the frame has no value. When you measure in a mask, a Region column says
	 which part each row is, with a row per part per frame

Colocalization 3D T Settings.csv, saved beside the results, records the choices
you made in the windows, the frames and pairs without a Costes threshold, the
planes, frames and voxel size, the drift correction, the memory and time used, and
how many selections were measured and skipped. The choices and those counts are
also in _Measurement record.txt.


Read the end-of-run window's notes when the program finishes:
	-Selections too large for memory, with what each needs
	-Selections skipped for another frame interval, no outline, no mask or no
	 background, by name, and the number from merged series
	-Selections with a different voxel size from the first one
	-The frames and pairs with no Costes threshold, and why
	-Frames where a part inside or outside the mask was empty
	-Series that were not drift corrected on every frame
	-Any MISMATCH: the files found, selections measured and rows written do not agree.
	 Do not upload the results of a run that reports one
