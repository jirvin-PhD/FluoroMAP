FluoroMAP Hub:
FluoroMAP Measurement processing:
NOTE: requires the AnalyzeSkeleton plugin (comes with Fiji)


Mitochondrial morphology T finds each cell's mitochondria on every frame of a
time series, the way Mitochondrial morphology does, and follows its readouts over
time, such as how fragmented the network is.
	-It reads the selections Segmentation and Draw ROIs save for images with
	 frames: Timecourse Selections/ in each condition's folder in
	 _FluoroMAP Results. For single-frame selections, use Mitochondrial
	 morphology
	-Results are one row per selection, so the analysis apps read them. The
	 values on each frame are saved only when you ask for Time traces or Per
	 object
	-The detection, the windows, Smart settings and the readouts are
	 Mitochondrial morphology's. See its README. This file covers what is
	 different for a time series


ONE FIXED OUTLINE ON EVERY FRAME. The selection's outline is the same on every
frame, as in Timecourse.
	-> If a cell moved during the series, the outline should cover everywhere
	   it went. Mitochondria that drift across the outline's edge appear and
	   disappear
	-> The settings say whether each series' frames were registered by Setup's
	   drift correction, and the end-of-run window says how many were not

A SERIES SETUP MERGED FROM SEPARATE FILES IS SKIPPED, because it has no frame
interval. The end-of-run window counts them. Timecourse measures them.


TUNED ON A FEW FRAMES, MEASURED ON EVERY FRAME. The setup, Smart settings and
visualization windows show four frames of each series: its middle frame and three
drawn at random. Assess different image draws from all of them, so you see early
and late frames. The settings you choose are then used on every frame of every
series.
	-> THE THRESHOLD FOLLOWS EACH FRAME'S BRIGHTNESS. Local intensity and the
	   Mito brightness cutoff are shares of that frame's own brightest
	   mitochondria, so the mitochondria are still found as the signal fades.
	   Test cells dimmed to 25% gave the same masks
	-> A blank frame (every pixel inside the outline the same) cannot be
	   measured. Every readout is NA on it, every summary leaves it out, and
	   the end-of-run window names the series and the frame. A frame with
	   mitochondria too small to keep has a count of 0, which is included


Run Mitochondrial morphology T from the FluoroMAP main menu, with T-series
chosen as the type of data. In the main menu, choose the experiment folder or its
_FluoroMAP Results folder. Either way the program reads and writes in _FluoroMAP
Results.

MASKS comes first, only when another measurement has saved a mask with the
series' frames for these selections. Masks saved on single frames are not
offered. A selection with no mask saved is skipped and named, and its own
Mitochondrial_Mask is still saved.

THEN MITOCHONDRIAL MORPHOLOGY'S WINDOWS. The expanded measurements window opens
once you accept the settings:
	OUTPUT        Population, the results file the apps read. Per object
	              too, a row per mitochondrion per frame. Or Time traces too,
	              a row per frame
	READOUTS      Mitochondrial morphology's, three boxes each (Total, In mask,
	              Outside mask), measured on every frame. The three headline
	              readouts are ticked to start
	TIMING        Report times and rates in Seconds, or Frame numbers only,
	              and the time between frames, which starts at what the first
	              series' file records
	OVER TIME     eight boxes, Mean and Slope ticked to start
	Measure, or Save masks only
Tick at least one readout and one summary.

OVER TIME. Each box ticked gives a column for every readout and part ticked:
Mean, SD (n - 1), Min, Max, First, Last, Change (Last minus First) and Slope
(least squares against each frame's time, per minute in Seconds, per frame in
Frame numbers only). The summary goes before the unit and the slope's rate
after it: Ends_per_Mito_Length_Mean, Ends_per_Mito_Length_Slope_per_min,
Mean_Branch_Length_Mean_um, Mito_Area_Slope_um2_per_min, and with a mask
Mito_Count_Mean_in_Nuclear_Mask.
	-> A frame with no value (one that could not be measured, or a mean with no
	   object to average) is left out of every summary
	-> Frame_Count is the number of frames measured. Frame_Count_in_<mask> and
	   Frame_Count_outside_<mask> count the frames each part had pixels on
	-> In Seconds, a series whose frame interval differs from the first
	   series' by more than 1% is skipped and named

IN A MASK, each frame uses its own frame of the mask. The mitochondria are found
over the whole selection on every frame, and In mask and Outside mask are measured
as in Mitochondrial morphology (see its README).

PER OBJECT writes _Mitochondria T Objects.csv (or _Mitochondria T-<mask>
Objects.csv) beside the results: a row per mitochondrion per frame.
	Label                 which selection and channel
	Frame                 from 1
	Object_Number         the mitochondrion's number on that frame in the saved
	                      mask
	Part                  with a mask: In mask, Outside mask, or Both
	Mito_Area_um2 and each readout ticked that one mitochondrion can have, as in
	                      Mitochondrial morphology
	-> The numbers start again on every frame. Mitochondrion 3 on frame 1 and
	   mitochondrion 3 on frame 2 are not the same one. To follow one from
	   frame to frame, use Object tracking

TIME TRACES writes _Mitochondria T Traces.csv beside the results: a row per
selection, frame and, in a mask, part. Its columns are Label, Frame from 1,
Time_s (or Time_frames, counted from 0), Region in a mask (Total, In mask,
Outside mask), then each readout ticked under its own name, NA where a frame
has none.

Measurement processing and the other analysis apps cannot read the objects or
traces file.

MASKS. Every run, Save masks only included, saves each selection's mitochondria
in _Measurement - Mitochondria T/Masks/Mitochondrial_Mask/<condition>/, one file
per selection with all its frames. On each frame the mitochondria are numbered 1
to N, as in the Per object rows, and everything else is 0. Save masks only measures
nothing. Where a run saves no mask for a selection, it deletes that selection's
mask from an earlier run, and the end-of-run window counts the masks deleted.

ONE MASK FOR EVERY FRAME. The setup window's Masks row chooses between a mask for
each frame, the default, and one mask for every frame. With one mask for every
frame, Smart settings and the visualization window show each series' mean over
time. The mitochondria are found once on that mean and saved as
Mitochondrial_Mask_Fixed, the same on every frame. The expanded measurements
window does not open, because the run measures nothing.
	-> Use it to measure intensity in a region that stays put, such as a sensor
	   inside mitochondria. With a mask for each frame, a dimming signal also
	   shrinks the mask, so you cannot tell dimmer from smaller
	-> Do not use it for counting or for shape over time
	-> A red line on the Masks row warns when a series was not registered by
	   Setup's drift correction. A structure that drifts moves out of its mask
	-> Intensity T and the other time-series measurements list it beside the
	   mask for each frame. Object tracking does not list it

TIME. Each frame takes about as long as Mitochondrial morphology takes on one
selection of the same size.

Results are saved in _FluoroMAP Results:
_Measurement - Mitochondria T/_Mitochondria T Results.csv, or, measured in a
mask, _Measurement - Mitochondria T-<mask>/_Mitochondria T-<mask> Results.csv.
The settings file beside it records your answers, the frames tuned on, the frame
interval, whether the frames were registered, the frames measured and not, and
every count of selections skipped. Repeat analysis repeats a run with the same
answers.
