FluoroMAP Hub:
FluoroMAP Measurement processing:


MANY NUCLEI 3D T

Finds every nucleus in each selection in 3D on every frame of a time series with
z, counts and measures them, and follows their readouts over time. It is for a
selection that holds many cells: an organoid, an embryo or a colony as it grows.
For a selection that is one cell, run Nuclei 3D T.
	-The program stops if the selections are nuclei, since each holds only one
	-Needs a nuclear stain in one of the channels kept by the Setup macro, and
	 confocal or deconvolved stacks. In a widefield stack the nuclei are blurred
	 so far in z that the program would measure the blur
	-It reads the selections Segmentation and Draw ROIs save for a time series
	 when Save full z stacks is On in Setup: Timecourse 3D Selections/ in each
	 condition's folder in _FluoroMAP Results
	-Results are one row per selection and channel, so the analysis apps read
	 them. Every column ends in _3D. The values on each frame are saved only
	 when you ask for Time traces
	-Intensities can be compared only between images taken with identical
	 acquisition settings and with auto-set exposure/detector-voltage off


THE NUCLEI ON EVERY FRAME. On each frame, the nuclei are found exactly as Many
nuclei 3D finds them in a selection (see its README), using that frame's own
z stack field background.
	-> A FRAME WITH NO NUCLEUS IS MEASURED: its count and total volume are 0,
	   its means are NaN, and every summary includes it. A frame that cannot
	   be segmented is NaN and is left out. A selection with no nucleus on
	   any frame is skipped and named, and its Many_Nuclei_Mask is still
	   saved
	-> The same number on another frame is not the same nucleus. To follow each
	   nucleus over time, run Object tracking 3D T on Many_Nuclei_Mask

A SERIES SETUP MERGED FROM SEPARATE FILES IS SKIPPED. It has no frame interval, so
its readouts cannot be followed over time here.

A SELECTION TOO LARGE FOR IMAGEJ'S MEMORY IS LEFT OUT and named at the end. The
readouts window says how much memory this run needs, how much ImageJ may use and
about how long the run takes. To give ImageJ more, use Edit > Options > Memory &
Threads.


Run Many nuclei from the FluoroMAP main menu, with Z-stacks + T-series chosen as
the type of data.

THE WINDOWS, IN ORDER
	Many nuclei 3D T (the first window)  how the nuclei are found:
	                            Thresholding, Cellpose-SAM or cyto3
	Masks                       only when another measurement saved a mask
	                            with planes and frames for these selections.
	                            Many_Nuclei_Mask is not offered
	Many nuclei 3D T            the nuclear channel, beside the middle plane
	                            of one frame, then Smart settings or
	                            Segmentation settings
	Many nuclei 3D T - Channel N preview  the settings below, beside the planes
	                            of one frame of a selection drawn at random,
	                            with every nucleus filled in magenta and
	                            counted. Assess different image shows another
	                            selection on another frame, so check dim late
	                            frames as well as bright early ones. Accept
	                            settings and measure all images goes on
	Many nuclei 3D T - readouts  top to bottom:
	   MEASURE THESE CHANNELS, for the intensity readouts, grayed while none
	                 is ticked
	   OUTPUT        Population, the results file the apps read, or Time traces
	                 too, a second file with every frame that the apps cannot
	                 read
	   READOUTS      three boxes each (Total, In mask, Outside mask), the mask
	                 boxes grayed with no mask
	   SUBTRACT BACKGROUND, grayed the same way
	   OBJECTS ON THE STACK'S FIRST OR LAST PLANE
	   TIMING        Report times and rates in Seconds, or Frame numbers only,
	                 and the time between frames, which starts at what the
	                 first series' file records
	   OVER TIME     eight boxes, Mean and Slope ticked to start
	   then Measure, or Save masks only
Tick at least one readout and one summary, and a channel for the intensity
readouts. If you applied another experiment's settings with Repeat analysis,
every window opens on them, and you can change them.

THE PREVIEW WINDOW AND SMART SETTINGS are Many nuclei 3D's: Local intensity (6),
Smoothing (4 px), Nucleus split (0.5 um), Smallest nucleus (123.6 um3) and Leave out
nuclei cut by the selection's edge (off). Smart settings searches on the
frame shown, and its New selection button draws another selection and another
frame. The settings you accept are used on every frame of every series.

UNDER CELLPOSE (see Many nuclei 3D's README) the window has Smallest nucleus and
the edge box and adds Flow smoothing across and in z, with a line naming the
model and its size. The run uses one nucleus size in microns, measured on up to
ten frames spread through the run, each on its brightest plane.
	-> Cellpose runs on every frame's whole z stack, so a series can take
	   hours. The Log counts the selections, the frames and the time left
	-> A nucleus Cellpose finds that is no brighter than that frame's background
	   is left out. The end-of-run window says how many


THE READOUTS on each frame, with the selection's nuclei taken together, are Many
nuclei 3D's: Nuclei_Count_3D, Nuclei_Mean_ and Median_Volume_um3_3D,
Nuclei_Total_Volume_um3_3D and Nuclei_Mean_Intensity_3D, and in a mask
Nuclei_Volume_Fraction_3D and Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio_3D.
SUBTRACT BACKGROUND subtracts each frame's own z stack field background from that
frame's means.

OVER TIME. Each box ticked gives a column for every readout and part ticked:
Mean, SD, Min, Max, First, Last, Change (Last minus First) and Slope (least
squares against each frame's time, per minute in Seconds, per frame in Frame
numbers only). The summary goes before the unit and the slope's rate after
it: Nuclei_Mean_Volume_Mean_um3_3D, Nuclei_Count_Slope_per_min_3D. An In mask or
Outside mask column has the mask's name before the unit.
	-> Every summary uses the frames with a value
	-> Frame_Count_3D is the number of frames measured. Frame_Count_in_<mask>_3D
	   and Frame_Count_outside_<mask>_3D count those with a voxel in each part
	-> In Seconds, a series whose frame interval differs from the first
	   series' by more than 1% is skipped and named

IN A MASK, the nuclei are still found over the whole selection, on every frame.
In mask is the part of the selection inside that frame's mask, and Outside mask
the part outside it. A nucleus counts in each part it has a voxel in, with its
whole volume in the mean and the median.

A NUCLEUS ON THE STACK'S FIRST OR LAST PLANE may have been cut off by the stack.
Choose Measure them as found, the default, or Leave their size and shape blank,
which leaves such a nucleus out of that frame's mean and median volume and still
counts it. The end-of-run window and the settings count them either way.

THE Z STACK'S AXIAL BLUR. A confocal blurs about three times more in z than in
the plane, and nothing here corrects for it, so nuclei measure taller than they
are. Compare volumes only within one set of images taken the same way.


MANY_NUCLEI_MASK, WITH PLANES AND FRAMES. Every run saves every frame's nuclei on
every plane as a 16-bit mask, NUMBERED THROUGH THE IMAGE ON EACH FRAME: a frame's
labels start at 1 and continue across the image's selections, so no two nuclei on
one frame of an image share a number. Object tracking 3D T reads this mask, and the
other Z-stacks + T-series programs offer it in their Masks window. Save masks
only saves the masks and measures nothing.
	-> A selection is skipped and named, with no mask saved, when its image has
	   more than 65,535 nuclei on a frame, the most a 16-bit mask can number
	-> Where a run saves no mask for a selection, it deletes that selection's
	   mask from an earlier run, and the end-of-run window counts the masks
	   deleted
	-> Object tracking 3D T follows each nucleus from frame to frame.
	   Choose Link by nearest for nuclei that move about their own size or
	   more between frames, and Link by overlap for slower ones. A split is
	   counted as a division
	-> There is no nucleus results file. Each nucleus's volume and intensity
	   over time come from Object tracking 3D T
	-> One mask for every frame is not offered here. Nuclei 3D T makes one, for
	   one nucleus per selection

Results are saved in _FluoroMAP Results, in a folder of their own:
_Measurement - Many nuclei 3D T/_Many nuclei 3D T Results.csv, or, measured in a
mask, _Measurement - Many nuclei 3D T-<mask>/_Many nuclei 3D T-<mask>
Results.csv, with the settings file beside it. There is one row per selection and
channel measured, or one per selection with no intensity readout ticked.

TIME TRACES writes _Many nuclei 3D T Traces.csv beside the results: a row per
selection, channel, frame and, in a mask, part. Its columns are Label (which
selection and channel), Frame from 1, Time_s (or Time_frames, counted from 0),
Region in a mask, then each readout's columns under their own names.

Many nuclei 3D T Settings.csv records your answers, the fixed settings, what each
column means, whether the frames were registered, and every count: selections
skipped and why, frames searched, frames with no nucleus, and masks saved. Repeat
analysis repeats a run with the same answers.
