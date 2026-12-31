FluoroMAP Hub:
FluoroMAP Measurement processing:


Fluorescence lifetime 3D T measures how long each selection's fluorescence
lasts through every plane of its z stack on every frame of a time series, from
a FLIM series already fitted and exported as TIFF by the microscope's own
software (built on Leica LAS X's export). It takes Fluorescence lifetime 3D's
readouts on each frame, then summarizes each one over time
	-It reads the Timecourse 3D Selections folder in each condition, which
	 Segmentation and Draw ROIs write for a time series with z when Save full z
	 stacks is On in Setup. It reads nothing else
	-A selection is its outline, drawn once, through every plane and every frame
	 of the z stack, so planes above and below the cell are inside it. They
	 hardly change the lifetime, because a plane with no fitted lifetime adds
	 nothing and a dim one counts for little. They do lower the fitted share and
	 raise the volume, so compare cells imaged with the same z range
	-Each row has the same identifiers as that selection's 2D time series row,
	 and every column name ends in _3D, so the results can be merged in the app
	-The lifetime is only as good as the fit. Fit the decays first, and keep the
	 fit the same for every series you will compare
	-Lifetime does not depend on how much fluorophore is there, so do not
	 normalize it to the amount of sensor. For a FRET sensor, a change in
	 lifetime is a change in the share of molecules in each state
	-The results have one row per selection, so the analysis apps read them. The
	 values on each frame are saved only with Time traces, and the mask's
	 objects only with Per object


Run it from the main menu: Measurement selection, Z-stacks + T-series,
Fluorescence lifetime (under Specialist measurements). On the main menu you can
choose the experiment folder or its _FluoroMAP Results folder. Either way the
program reads and writes in _FluoroMAP Results. Repeat analysis runs it again
with the answers you gave the first time.

HOW THE LIFETIME IS CALCULATED. On each frame, a selection's lifetime is the sum
of (photons x lifetime) over the sum of photons, for every fitted voxel inside
the selection, through every plane. A bright voxel counts more than a dim one,
and a voxel without a fitted lifetime does not count. This is the
intensity-weighted lifetime LAS X and most FLIM papers report per cell, over the
cell's volume.
	-NOTHING IS SUBTRACTED. Subtracting a background from the photons changes how
	 much each voxel counts. On a public LAS X export it raised the baseline
	 lifetime 0.12 ns and shrank the response to stimulation by 11%
	-FADING IS NOT CORRECTED. A lifetime does not depend on how many photons
	 there are, so fading alone does not change it

THE SAME OUTLINE IS USED ON EVERY FRAME AND EVERY PLANE, the one the selection
was cut with.
	-The outline does not move. If the cells move, it covers everywhere each one
	 went, so on some frames part of it can be background
	-If your series drift, turn on Time drift in Setup before you segment. It
	 moves every channel and plane of a frame together, so it does not change
	 the lifetime. The end-of-run window and the settings say which series were
	 not drift corrected on every frame

SERIES MERGED BY SETUP FROM SEPARATE FILES ARE NOT MEASURED, because they have
no frame interval. The end-of-run window and the settings count them.


MEMORY AND TIME. The program opens one series at a time and measures it one
frame at a time.
	-Before opening any series, it works out from each file's header how much
	 memory the series needs
	-A selection that needs more than nine tenths of ImageJ's free memory is
	 skipped, and named in the end-of-run window with what it needs. To measure
	 it, give ImageJ more memory in Edit > Options > Memory & Threads
	-The window says how much memory the largest selection needs, and about how
	 long the run takes
	-The settings record the time taken per frame and per selection


MASKS. This window opens first, only when another measurement has saved masks
with z planes and frames for these selections. Choose Measure with a mask or
Measure without a mask. If several masks are saved, the next window lists them
and you pick one. A selection without that mask is skipped, named in the
end-of-run window and counted in the settings. Masks made on a projection, on a
z stack with one frame or on a time series with one plane are not offered.

THE MEASUREMENT WINDOW opens beside a randomly chosen selection, on the middle
plane of its middle frame. Pressing a channel shows it on the selection. No
channel is chosen and no lifetime or scale is filled in to start, because they
depend on your export.
	OUTPUT        Population writes the results file the analysis apps read.
	              Time traces also writes every frame's values to a second file.
	              Per object also writes each object of the mask on each frame. It
	              is offered only in a mask that can hold several objects per
	              selection (any mask but Nuclear_Mask, which holds one nucleus).
	              The analysis apps cannot read either second file
	WHAT THE EXPORT HOLDS, two cards. Pick one, and the rows under the other are
	grayed. README - Fluorescence lifetime 3D Measurement.txt says more about each
	  Component amplitudes   First component, First component's lifetime,
	                         Second component, Second component's lifetime.
	                         A voxel's photons are its two amplitudes added. A
	                         voxel with both at 0 was not fitted
	  Lifetime image and     Lifetime image, Lifetime per gray level (LAS X
	  intensity              writes 0.001 ns), Intensity. A voxel whose
	                         lifetime is 0, below 0 or NaN was not fitted, and
	                         its photons are left out of both sums
	READOUTS      three, with three boxes each:
	                Total          the whole selection, through every plane
	                In mask        the part inside that frame's planes of the
	                               mask
	                Outside mask   the part outside them
	              The mask boxes are grayed when you measure without a mask. Total
	              is ticked to start for the lifetime and the fitted share, and
	              not for the volume, whose Total is the same on every frame. With
	              a mask, every other box is ticked too
	TIMING        Report times and rates in Seconds or Frame numbers only, and
	              the time between frames. It is filled in from the first series,
	              or is 1 if that series records none, so check it. Only the slope
	              and the traces' time column use it
	OVER TIME     eight boxes, with Mean and Slope ticked to start
If an answer is missing or impossible (two components on one channel, a lifetime
or a time between frames that is not a number above 0, no readout or summary
ticked), the window comes back with a red line and keeps every answer. If you
applied another experiment's settings with Repeat analysis, the window opens on
them, and you can change them.

READOUTS, measured on every frame:
	Intensity_Weighted_Lifetime_ns_3D - calculated as above, in ns. A frame where
	 the region has no fitted voxel has no value
	Fitted_Voxel_Fraction_3D - the share of the region's voxels with a fitted
	 lifetime on that frame, from 0 to 1. Planes above and below the cell lower
	 it
	Selection_Volume_um3_3D - the region's voxels on that frame times each
	 selection's own voxel volume. The whole selection's is on every row even
	 when its Total is not ticked

OVER TIME. Each box ticked gives a column for every readout and part ticked:
	Mean     the mean over the frames with a value
	SD       their standard deviation (n - 1)
	Min      the lowest
	Max      the highest
	First    the value on the first frame that has one
	Last     the value on the last frame that has one
	Change   Last minus First, in ns for the lifetime
	Slope    the least-squares slope against time, per minute in Seconds or per
	         frame in Frame numbers only
The summary's name comes before the unit, the slope's rate after it, and _3D
last: Intensity_Weighted_Lifetime_Mean_ns_3D,
Intensity_Weighted_Lifetime_Slope_ns_per_min_3D, Fitted_Voxel_Fraction_Mean_3D
(_per_frame with Frame numbers only). In mask and Outside mask columns have the
mask's name before the unit:
Intensity_Weighted_Lifetime_Mean_in_Mitochondrial_Mask_ns_3D,
Selection_Volume_Slope_in_Mitochondrial_Mask_um3_per_min_3D.
	-A frame with no value is left out of every summary and is not counted as 0.
	 That is a frame where a part has no voxels, or, for the lifetime, no fitted
	 voxel. Frame_Count_in_<mask>_3D is the number of frames where a part has
	 voxels
	-A part with no voxels on a frame has a volume of 0 there, and that 0 counts
	 in the volume's summaries
	-With a value on only one frame, SD, Change and Slope are NaN
	-Choose Frame numbers only when the speed of the change does not matter, not
	 to avoid typing the interval. Do not pool those rows with rows measured in
	 seconds
	-In Seconds, a series whose recorded interval differs by more than 1% is
	 skipped and named. Measure series with another interval in their own run

IN MASK AND OUTSIDE MASK are measured like the whole selection, over their own
voxels on each frame.


IN SETUP, set the Channel type of a lifetime image to Lifetime map. FluoroMAP cannot
tell a lifetime image from an intensity image by itself.

WHAT SETUP MUST LEAVE ALONE. The two channels hold the same photons, so changing
one without the other changes the lifetime without any sign of it in the results.
The program stops, saves nothing and says what to change when:
	-Setup's Flat-field correction corrected either channel of a series
	-Setup's Channel alignment moved the two channels of a series apart
	-No voxel of a lifetime image reaches 0.1 ns at the scale you typed, on any
	 frame. Either LAS X exported the lifetime in whole nanoseconds (0 to 50),
	 which is too coarse to measure, or the wrong channel is chosen as the
	 lifetime image
	-These series have only one channel
How Setup flattened the z stacks for the 2D series does not matter here, because
these selections are the full stacks. Nothing is saved until the last series is
measured, so a run stopped part way leaves no files.


Results are saved in _FluoroMAP Results, in _Measurement - Fluorescence lifetime
3D T/_Fluorescence lifetime 3D T Results.csv. When you measure in a mask, the
names include it: _Measurement - Fluorescence lifetime 3D T-<mask>/
_Fluorescence lifetime 3D T-<mask> Results.csv.
	-ONE ROW PER SELECTION. The lifetime is one number made from two channels, so
	 the Channel column names the first component's channel, or the lifetime
	 image's
	-The columns are the summaries you ticked, for each readout and part ticked,
	 in the window's order
	-Then Frame_Count_3D (the frames in the series), Frame_Count_in_<mask>_3D and
	 Frame_Count_outside_<mask>_3D (the frames where each part measured has
	 voxels), and Selection_Volume_um3_3D, the selection's volume
	-The Object and Selection_Set columns say what the selections are and which
	 segmentation they came from
	-Load the file in Measurement processing like any other results. Read a
	 change in lifetime as a difference in ns, not as a ratio

WITH TIME TRACES, _Fluorescence lifetime 3D T Traces.csv (or _Fluorescence
lifetime 3D T-<mask> Traces.csv) is saved beside the results. It has a row per
selection and frame, and per part when you measure in a mask: Label (the channel,
condition, selection and image), Frame from 1, Time_s (or Time_frames, from 0),
Region (Total, In mask or Outside mask, only in a mask), then each readout ticked,
NaN where it has no value.

WITH PER OBJECT, _Fluorescence lifetime 3D T-<mask> Objects.csv is saved beside
the results. Its objects are the mask's objects inside the selection on each
frame. Object_Number is the number the measurement that saved the mask gave each
one on that frame. OBJECTS ARE NOT FOLLOWED FROM FRAME TO FRAME: object 3 on
frame 1 and object 3 on frame 2 need not be the same object. Object tracking
follows objects across frames. If the mask was saved before masks held object
numbers, each frame's objects are found here instead: mask voxels joined by a
face, an edge or a corner are one object, numbered by each object's first voxel,
plane by plane, then row by row. An object the outline crosses is cut at the
outline. Each row has Label, Frame, Time_s (or Time_frames), Object_Number, Part
(always In mask), then each readout with any of its boxes ticked, calculated over
that object's own voxels on that frame:
	Intensity_Weighted_Lifetime_ns_3D, Fitted_Voxel_Fraction_3D,
	Object_Volume_um3_3D
then two columns on every row:
	Photon_Sum_3D    the photons of the object's fitted voxels. A lifetime made
	                 from few photons is noisy, so use this to judge how far to
	                 trust each object's lifetime
	Voxel_Count_3D   the object's voxels
Values have four decimals. An object with no fitted voxel on a frame has NaN for
its lifetime there and a Photon_Sum_3D of 0. An object with no voxel inside the
outline on a frame has no row for that frame.

Fluorescence lifetime 3D T Settings.csv, saved beside the results, records the
choices you made in the windows, where the time between frames came from, how the
lifetime was calculated and what counts as a fitted voxel, the voxel size,
whether the series were drift corrected, the memory and time used, and how many
selections were measured and skipped. The experiment's _Measurement record.txt
has a shorter entry, which Repeat analysis reads. If an answer in it would be
refused by the window, the repeat stops and says why.

Read the end-of-run window when the program finishes. It names or counts:
	-Selections too large for memory, with what each needs
	-Selections skipped, each with the reason: not a time series with z, another
	 time between frames, no mask, an empty outline, or one of the two channels
	 missing
	-Selections in merged series
	-Selections with no fitted voxel on any frame (their lifetime is NaN in every
	 summary), and region frames with none
	-Selections with a different voxel size from the first one. Each is measured
	 with its own. Check that you meant to use two objectives or z steps
	-Series that were not drift corrected on every frame
	-Any MISMATCH: the files found, selections measured and rows written do not
	 agree. Do not upload the results of a run that reports one
