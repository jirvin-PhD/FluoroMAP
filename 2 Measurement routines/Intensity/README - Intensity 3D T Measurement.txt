FluoroMAP Hub:
FluoroMAP Measurement processing:


Intensity 3D T measures intensity through every plane of each selection on every
frame of a time series with z, then summarizes each readout over time
	-It has Intensity 3D's readouts, each over every voxel of the selection on
	 each frame, then the summaries you tick (mean, SD, lowest, highest, first,
	 last, change, slope), one row per selection and channel
	-Or choose Kinetics in its window for Timecourse's readouts (F0, the peak and
	 its timing, the decay, spikes, drift, fading), from the mean intensity on
	 every frame. See KINETICS below
	-It reads the Timecourse 3D Selections folder in each condition, which
	 Segmentation and Draw ROIs write for a time series with z when Save full z
	 stacks is On in Setup. It reads nothing else
	-A selection is its outline, drawn once, through every plane and every frame of
	 the z stack. The outline does not move, so a cell that moves is measured only
	 where the outline is. The volume is the outline's area times the stack's
	 depth, the same on every frame
	-If your series drift, turn on Time drift in Setup before you segment. It moves
	 the z stacks and the projections of a series alike
	-Each row has the same identifiers as that selection's 2D time series row, and
	 every column name ends in _3D, so the results can be merged in the app
	-A microscope blurs two to three times more in z than in x and y. This is not
	 corrected
	-Intensity is a relative measure. To be quantitative, acquisition settings
	 must be identical, and auto-exposure and auto-detector-voltage must be off


MEMORY AND TIME. The program opens one series at a time and measures it one frame
at a time.
	-Before opening any series, it works out from each file's header how much memory
	 the series needs: about twice the series' size, and more when you measure in a
	 mask or per object
	-A selection that needs more than nine tenths of ImageJ's free memory is
	 skipped, and named in the end-of-run window with what it needs. To measure it,
	 give ImageJ more memory in Edit > Options > Memory & Threads
	-The window says how much memory the largest selection needs, and about how long
	 the run takes for each channel chosen
	-The settings record the time taken per frame and per selection


Protocol:
1. Run it from the main menu: Measurement selection, Z-stacks + T-series,
   Intensity (under Non-thresholding measurements)
	-On the main menu you can choose the experiment folder or its _FluoroMAP
	 Results folder. Either way the program reads and writes in _FluoroMAP
	 Results
	-Repeat analysis runs it again with the choices you made the first time

2. MASKS. This window opens first, only when another measurement has saved masks
   with z planes and frames for these selections. Choose Measure with a mask or
   Measure without a mask. If several masks are saved, the next window lists them
   and you pick one. A selection without that mask is skipped, named in the
   end-of-run window and counted in the settings. Masks made on a projection, on a
   z stack with one frame or on a time series with one plane are not offered

3. THE MEASUREMENT WINDOW opens beside a randomly chosen selection, on the middle
   plane of its middle frame. From top to bottom it has the output, a button per
   channel, Measure over time by (Summaries or Kinetics), the readouts, the
   background, the timing, the summaries over time and the settings for Kinetics
	-Choose at least one channel. None is chosen to start. Pressing one shows it on
	 the selection. Each channel you choose gives one row per selection
	-The rows that belong to the choice you did not make are grayed
	-If you applied another experiment's settings with Repeat analysis, the window
	 opens on them, and you can change them

4. WITH KINETICS, A SECOND WINDOW lists Timecourse's readouts under four headings,
   each with three boxes: Total, In mask and Outside mask


OUTPUT, the first row:
	Population    one row per selection and channel, in the results file the
	              analysis apps read
	Per object    the same results file, and a second file with a row per object of
	              the mask, frame and channel, _Intensity 3D T-<mask> Objects.csv.
	              It is offered only in a mask that can hold several objects per
	              selection (any mask but Nuclear_Mask, which holds one nucleus)
	Time traces   the same results file, and a second file,
	              _Intensity 3D T Traces.csv, with each readout's value on every
	              frame: a row per selection, channel and frame, and per part when
	              you measure in a mask. With Kinetics it holds Timecourse's traces
	              instead (see KINETICS below)
The analysis apps cannot read the objects or traces file.

PER OBJECT measures the mask's objects inside the selection on each frame.
Object_Number is the number the measurement that saved the mask gave each one on
that frame. OBJECTS ARE NOT FOLLOWED FROM FRAME TO FRAME: object 3 on frame 1 and
object 3 on frame 2 need not be the same object. Object tracking follows objects
across frames. If the mask was saved before masks held object numbers, each frame's
objects are found here instead: mask voxels joined by a face, an edge or a corner are
one object, numbered by each object's first voxel, plane by plane, then row by row.
An object the outline crosses is cut at the outline. Each row has Label (the channel,
condition, selection and image), Frame, Time_s (or Time_frames), Object_Number, Part
(always In mask), then each readout with any of its boxes ticked, measured over that
object's own voxels on that frame, with the frame's background subtracted as for the
selection:
	Mean_Intensity_3D, Object_Volume_um3_3D, Median_Intensity_3D,
	Summed_Intensity_3D, Intensity_SD_3D
Values have four decimals. An object with no voxel inside the outline on a frame has
no row for that frame.


READOUTS have three boxes each, and are measured on every frame:
	Total          the whole selection, through every plane
	In mask        inside the selection and inside that frame's planes of the mask
	Outside mask   inside the selection and outside them
	Mean intensity       Mean_Intensity_3D, the mean voxel value
	Selection volume     Selection_Volume_um3_3D, the region's voxels times a
	                     voxel's volume, in cubic microns
	Median intensity     Median_Intensity_3D, the middle voxel value
	Summed intensity     Summed_Intensity_3D, every voxel value added up
	Intensity standard deviation   Intensity_SD_3D, the spread of the voxel values
Mean intensity's Total is ticked to start. When you measure in a mask, its other two
boxes and Selection volume's In mask and Outside mask are ticked too. The whole
selection's volume is the same on every frame, so it is written once on every row
whether or not you tick it.
Every statistic is over all the voxels of the region on that frame at once. A part
with no voxels on a frame (the mask covers none of the selection there, or all of it)
has volume 0 there and no value for the rest.


OVER TIME has eight boxes, which apply to every readout and part ticked: Mean, SD
(over n - 1), Min, Max, First and Last (the first and last frames with a value),
Change (Last minus First) and Slope (least squares against time, per minute, or per
frame with Frame numbers only). Mean and Slope are ticked to start. A frame with no
value is left out of every summary and is not counted as 0. SD, Change and Slope need
two frames with a value.
Column names have the summary, then the part, then the unit:
Mean_Intensity_Mean_3D, Mean_Intensity_Slope_in_Mitochondrial_Mask_per_min_3D,
Selection_Volume_Mean_outside_Mitochondrial_Mask_um3_3D.
Every row also has Frame_Count_3D, Frame_Count_in_<mask>_3D and
Frame_Count_outside_<mask>_3D for each part measured (the frames where it has voxels),
and Selection_Volume_um3_3D.


KINETICS. Measure over time by, the row under the channels, sets what each row has:
	Summaries   each readout above, measured on every frame and summarized by each
	            box ticked under Over time
	Kinetics    Timecourse's readouts from the mean intensity on every frame: F0, the
	            peak and its timing, the decay, spikes, drift and fading. The
	            readouts and summaries above are not used
With Kinetics:
	-Each trace is the selection's mean voxel value through every plane on each frame,
	 with that frame's z stack background subtracted if you ticked it. In a mask, each
	 part has its own trace, with no value on a frame where the part has no voxels
	-Every readout is measured as in Timecourse, with the same baseline, spike, drift
	 and fading rules and the same checks on each fit. Timecourse's README explains
	 each one
	-The Kinetics sections of the window are Timecourse's settings: how many frames F0
	 is taken from, where a spike starts, how long to ignore a new spike, how many
	 frames the start and end are averaged over, and how to correct for fading
	-Each box ticked in the second window is a column on every channel's row,
	 ending in _3D: F0_Baseline_Intensity_3D, Time_to_Peak_s_3D,
	 Time_to_Peak_in_<mask>_s_3D, Decay_Tau_frames_3D with Frame numbers only
	-Every row also has Selection_Volume_um3_3D (Timecourse has an area),
	 Frame_Count_3D and Bleach_Corrected_3D. Each part ticked has its own: its average
	 volume over every frame (a frame with no voxels counts as 0), its frames with
	 voxels, and whether it was corrected for fading. Timecourse's Segment_Count and
	 Spans_Join are not written, because merged series are not measured here
	-A channel that does not respond, used to correct for fading, is measured in
	 the same selection and part on every frame, with its own background
	 subtracted. You do not have to choose it for the results. Its fading is
	 fitted against time. Fading from plane to plane within one z stack is not
	 corrected
	-LEAVE THE BACKGROUND TICKED. Without it, the planes above and below the cell add
	 to both F and F0, which makes the change over F0 smaller. With it, empty planes
	 add about 0, so the change over F0 does not depend on how deep the stack is
	-Time traces writes Label, Frame, Time_s (or Time_frames), Region when you measure
	 in a mask, then Raw_Mean_Intensity_3D, Corrected_Mean_Intensity_3D and
	 Delta_F_over_F0_3D
	-Per object writes each object's Mean_Intensity_3D and Object_Volume_um3_3D on
	 each frame


TIMING. Report times and rates in Seconds or Frame numbers only. Choose frame
numbers when the speed of the change does not matter, not to avoid typing the
interval. The time between frames is filled in from the first series, or is 1 if
that series records none, so check it. In Seconds, a series whose recorded
interval differs by more than 1% is skipped and named. Measure series with another
interval in their own run. Series merged by Setup from separate files have no
frame interval, so they are not measured. The end-of-run window counts them.


SUBTRACT BACKGROUND, under the readouts, is ticked to start. It subtracts each frame's
field background of the selection's z stack: the most common pixel value outside every
outline in the field and a 4 um margin, over every plane of that frame. Segmentation
records one value per frame for each channel.
	-The mean and median have that frame's value subtracted, and the summed
	 intensity has it subtracted once per voxel. The volume and the standard
	 deviation do not change
	-It is not the value measured on the 2D time series, which comes from the
	 projection
	-Older selections have no field background recorded for their z stack. They
	 use the most common value outside their own outline on each frame instead,
	 which a bright neighboring cell can raise. The settings count them and the
	 end-of-run window names them. Run Segmentation again to record the field's
	-It is not shown when the first selection's background cannot be read on every
	 channel and frame. When it is ticked, a selection whose background cannot be
	 read on a channel you measure, on any frame, is skipped and named


DRIFT. The settings count the series that were drift corrected, partly corrected,
not measured, off, or saved with no record of it. The end-of-run window says when
any series was not drift corrected on every frame.


Results are saved in _FluoroMAP Results, in _Measurement - Intensity 3D
T/_Intensity 3D T Results.csv. When you measure in a mask, the names include it:
_Measurement - Intensity 3D T-<mask>/_Intensity 3D T-<mask> Results.csv.
	-For ratiometric readouts, Within Measurements Divide ChannelX
	 Mean_Intensity_Mean_3D By ChannelY Mean_Intensity_Mean_3D. Choose both
	 channels in the same run

Intensity 3D T Settings.csv, saved beside the results, records the choices you
made in the windows, where the time between frames came from, the voxel size,
whether the series were drift corrected, the memory and time used, and how many
selections were measured and skipped. With Kinetics it also records Timecourse's
settings and columns, what each group of readouts is measured on, and how many
fading corrections and decay fits could not be made. The experiment's _Measurement
record.txt has a shorter entry with the choices you made, the series measured and
any skipped.


Read the end-of-run window when the program finishes. It names or counts:
	-Selections too large for memory, with what each needs
	-Selections skipped for another time between frames, no outline, no mask or no
	 readable background, and merged series
	-Older selections whose background was read outside their own outline
	-Selections with a different voxel size from the first one. Each is measured
	 with its own. Check that you meant to use two objectives or z steps
	-Series that were not drift corrected on every frame
	-With Kinetics, traces that could not be corrected for fading, and decays that
	 did not fit well enough, did not finish, or were too fast for the frame rate
	-Any MISMATCH: the files found, selections measured and rows written do not
	 agree. Do not upload the results of a run that reports one
