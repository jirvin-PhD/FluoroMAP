FluoroMAP Hub:
FluoroMAP Measurement processing:


OTHER STRUCTURE 3D T

Other structure 3D T finds one structure you name in 3D on every frame of a time
series with z, measures it on each frame, then summarizes each readout over time
	-To be quantitative, acquisition settings must be identical, and auto-exposure and
	 auto-detector-voltage must be off
	-Use confocal or deconvolved stacks. On a widefield stack much of the light in
	 each plane is blur from above and below, and a 3D threshold measures that
	 blur
	-It reads the Timecourse 3D Selections folder in each condition, which
	 Segmentation and Draw ROIs write for time series with z when Save full z
	 stacks is On in Setup
	-The results have one row per selection and channel measured, and every column
	 name ends in _3D. The values on each frame are saved only with Time traces,
	 and each frame's objects only with Per object. The apps cannot read those two
	 files
	-It measures one structure per run. ER's folder is _Measurement - ER 3D T
	-Other structure 3D's README describes the detection, its settings and the
	 readouts. The rules for the name are in Other structure's (README.txt in this
	 folder)
	-A selection too large for ImageJ's memory is skipped and named. The readouts
	 window says how much memory the run needs and about how long it takes


THE STRUCTURE IS FOUND ON EVERY FRAME as in Other structure 3D, with that frame's
own z stack background.
	-Global's threshold is relative to the selection's own signal on that frame,
	 so it falls as the series fades, and the same structure is found. Local's
	 threshold is a number of noise widths of the background, which do not fade,
	 so a structure that has faded close to its neighborhood or the background is
	 lost. Bleaching is not corrected
	-You set the threshold on two frames of a series at once, one from its first
	 third and one from its last third, so you can see that the settings hold on
	 faded frames as well as bright ones. Assess different image shows another
	 series, picked at random
	-The same outline is used on every plane and frame. If the cells move, it
	 covers everywhere each one went
	-If your series drift, turn on Time drift in Setup before you segment. It
	 corrects x and y, not z. The settings and the end-of-run window say which
	 series were not drift corrected on every frame

SERIES MERGED BY SETUP FROM SEPARATE FILES ARE NOT MEASURED, because they have no
frame interval. The end-of-run window counts them.


STEP BY STEP

1. Run Other structure 3D T from the main menu: Measurement selection, Z-stacks +
   T-series, Other structure (under Thresholding measurements). Name the
   structure, choose A mask for each frame or One mask for every frame (see
   below), and choose its channel, which is shown on the middle plane of a frame

2. The Masks window comes next, only when another measurement has saved masks with
   z planes and frames for these selections (see IN MASK AND OUTSIDE MASK). This
   structure's own mask is not offered

3. Set the threshold on its preview, as in Other structure 3D. An early and a late
   frame of one series are shown together, with the frame number over each, and
   one slider moves both through their planes. The structure is in magenta, the
   selection in yellow and the size cutoff a cyan circle, with a side view under
   each. Press Re-render overlay or Assess different image, then Accept settings
   and measure all images

4. In the readouts window, choose what to save, then press Measure or Save masks only:
	OUTPUT        Population writes the results file the apps read. Per object
	              also writes a row per object per frame. Time traces also writes
	              a row per frame
	READOUTS      nine of Other structure 3D's, with three boxes each (Total, In
	              mask, Outside mask), on each frame
	CHANNELS      the channels to measure the intensity readouts on
	SUBTRACT BACKGROUND   subtracts each frame's own z stack background from the
	              intensity readouts. It is shown when the first selection's
	              background could be read on every channel and frame
	TIMING        Report times and rates in Seconds or Frame numbers only, and the
	              time between frames. It is filled in from the first series, or
	              is 1 if that series records none, so check it
	OVER TIME     eight boxes, with Mean and Slope ticked to start
	OBJECTS ON THE STACK'S FIRST OR LAST PLANE   Measure them as found (the
	              default) or Leave their size and shape blank
   If no readout or summary is ticked, an intensity readout is ticked with no
   channel, or the time between frames is not a number above 0, the window comes
   back with a red line


READOUTS, on every frame, for the selection (Selection_) or the structure in it
(<Name>_): the volume, the volume fraction, the object count, the object density,
QC_Touches_Stack_End_3D, the mean intensity, the integrated density, its fraction
and the ratio of the means. The shape readouts of Other structure 3D are not
measured over time. On a frame where nothing was found, the volume, volume
fraction, count, density, integrated density and its fraction are 0, which is
included in the summaries. The mean and the ratio have no value there and are left
out.

OVER TIME. Each summary ticked gives a column for every readout and part ticked:
	Mean, SD, Min, Max   over the frames with a value
	First, Last          the first and last frames with a value
	Change               Last minus First
	Slope                least squares against time, per minute, or per frame in
	                     Frame numbers only
	-Examples: ER_Volume_Mean_um3_3D, ER_Object_Count_Slope_per_min_3D,
	 Selection_Mean_Intensity_Slope_in_<mask>_per_frame_3D
	-Every row also has Frame_Count_3D (the frames measured),
	 Frame_Count_in_<mask>_3D and Frame_Count_outside_<mask>_3D (the frames where
	 each part has voxels)
	-A frame with no value is left out of every summary and is not counted as 0.
	 SD, Change and Slope need two frames with a value
	-In Seconds, a series whose recorded interval differs by more than 1% is
	 skipped and named, but its mask is still saved. Measure series with another
	 interval in their own run

OBJECTS ON THE STACK'S FIRST OR LAST PLANE. QC_Touches_Stack_End_3D is 1 on a
frame where an object reaches the stack's first or last plane, so the stack may
have cut it off. The results have one column for it,
QC_Touches_Stack_End_Frame_Count_3D, the number of frames where it is 1. The Time
traces and Per object files have it for each frame. The end-of-run window counts
these objects and frames and names the selections.

IN MASK AND OUTSIDE MASK. On each frame the structure is found over the whole
selection, then each readout is measured again inside and outside that frame's
planes of the mask. Each part is treated as the selection. An object the mask's
edge cuts is split and counts in each part. A selection without the mask is
skipped and named, but its own mask is still saved.

<NAME>_MASK. Every run saves the structure on every plane and frame, in
_Measurement - <Name> 3D T/Masks/<Name>_Mask/, for the other programs to measure
in. The objects are numbered from 1 on each frame, with the same numbers as that
frame's Per object rows. A frame is empty where nothing was found. Save masks only
saves them and measures nothing. If a run saves no mask for a selection, it
deletes that selection's mask from an earlier run, and the end-of-run window
counts the masks deleted.

ONE MASK FOR EVERY FRAME. The setup window's Masks row, under the name, has A mask
for each frame (the default) and One mask for every frame. With one mask, the
preview shows each series' mean over time, and the structure is found once on that
mean and saved as <Name>_Mask_Fixed, the same on every frame. The run measures
nothing, so there is no readouts window.
	-Use it to measure intensity in a region that stays put. With a mask for each
	 frame, a dimming signal shrinks the mask, so the intensity mixes dimmer with
	 smaller. Do not use it for counts or shapes over time
	-If a series was not drift corrected, the Masks row says so in red, because a
	 structure that drifts moves out of its mask
	-Intensity 3D T and the other Z-stacks + T-series measurements list it beside
	 the mask for each frame. Object tracking 3D T does not

PER OBJECT writes _<Name> 3D T Objects.csv, with a row per object per frame per
channel: Label (the channel, condition, selection and image), Frame, Time_s (or
Time_frames), Object_Number, Part in a mask (In mask, Outside mask or Both),
<Name>_Volume_um3_3D, <Name>_Mean_Intensity_3D and <Name>_Integrated_Density_3D
for each channel, and QC_Touches_Stack_End_3D. Each object is measured whole.
	-OBJECTS ARE NOT FOLLOWED FROM FRAME TO FRAME: object 2 on frame 5 and object
	 2 on frame 6 need not be the same object. Object tracking follows them
	-Leave their size and shape blank makes the volume of an object on the stack's
	 first or last plane NaN on that frame

THE BACKGROUND is read on each frame: the most common value outside every outline
in the field and a 4 um margin, over every plane. Older selections have none
recorded, so it is read from their own box outside the outline and they are named.
When you subtract it, a selection whose background cannot be read on a channel you
measure, on any frame, is skipped and named, but its mask is still saved.

Each selection is measured at its own voxel size. If any differs from the first
one's, the end-of-run window says so. Check that you meant to use two objectives
or z steps.

Results are saved in _FluoroMAP Results, in _Measurement - <Name> 3D T/_<Name> 3D
T Results.csv, or in _Measurement - <Name> 3D T-<mask>/ when you measure in a
mask. <Name> 3D T Settings.csv, saved beside the results, records every setting,
what each column means, the memory and time used, and how many selections were
measured and skipped. The entry in the Measurement record is Other structure 3D T
- <Name>, which Repeat analysis reads.
