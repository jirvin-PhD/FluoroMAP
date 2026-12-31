FluoroMAP Hub:
FluoroMAP Measurement processing:


Many nuclei T finds every nucleus in each selection on every frame of a time
series, counts and measures them, and follows their readouts over time. It is
for a selection that holds many cells: an embryo, an organoid, a tissue section
or a colony. For a selection that is one cell, run Nuclei T.
	-The program stops if the selections are nuclei, since each holds only one
	-Needs a nuclear stain in one of the channels kept by the Setup macro
	-It reads the selections Segmentation and Draw ROIs save for images with
	 frames: Timecourse Selections/ in each condition's folder in
	 _FluoroMAP Results. For selections with a single frame, use Many nuclei
	-Results are one row per selection and channel, as in Many nuclei, so the
	 analysis apps read them. The values on each frame are saved only when you
	 ask for Time traces


THE NUCLEI ON EVERY FRAME. On each frame, the nuclei are found exactly as Many
nuclei finds them in a selection (see its README).
	-> Each nucleus is outlined at half its own height above the background
	   level, which is the frame's own field background. A frame with none
	   uses the median of its box, and the end-of-run window names the
	   selection. With "Use the selection's own background" ticked, every
	   frame uses the median of its box, for nuclei inside tissue that glows,
	   such as an embryo
	-> A FRAME WITH NO NUCLEUS IS MEASURED: its count and total area are 0, its
	   means are NaN, and every summary includes it. A frame that cannot be
	   segmented is NaN and is left out. A selection with no nucleus on any
	   frame is skipped and named, and its Many_Nuclei_Mask is still saved
	-> The same number on another frame is not the same nucleus. To follow each
	   nucleus over time, run Object tracking on Many_Nuclei_Mask

ONE FIXED OUTLINE ON EVERY FRAME. Every frame is measured inside the outline the
selection was made with, as Timecourse does. The separate outlines Segmentation
can save for each frame are not used.
	-> The settings and the end-of-run window say whether Setup's drift
	   correction registered each series. A series it did not register is
	   still measured

A SERIES SETUP MERGED FROM SEPARATE FILES IS SKIPPED. It has no frame interval, so
its readouts cannot be followed over time here. Timecourse measures it.


Run Many nuclei from the FluoroMAP main menu, with T-series chosen as the type
of data.

THE WINDOWS, IN ORDER
	Many nuclei T (the first window)  how the nuclei are found: Thresholding,
	                            Cellpose-SAM or cyto3
	Masks                       only when another measurement saved a mask
	                            with the series' frames for these selections.
	                            Masks saved on single frames and
	                            Many_Nuclei_Mask are not offered
	Many nuclei T               the nuclear channel, with a frame beside it
	Pixel size required         only for series with no micron size
	Many nuclei T - Channel N preview  the settings below, beside one frame of a
	                            selection drawn at random, with every nucleus
	                            filled in magenta and counted. Assess different
	                            image shows another selection on another
	                            frame, so check dim late frames as well as
	                            bright early ones. There is no Smart settings
	                            here. Accept settings and measure all images
	                            goes on
	Many nuclei T - readouts    top to bottom:
	   MEASURE THESE CHANNELS, for the intensity readouts, grayed while none
	                 is ticked
	   OUTPUT        Population, the results file the apps read, or Time traces
	                 too, a second file with every frame that the apps cannot
	                 read
	   READOUTS      three boxes each (Total, In mask, Outside mask), the mask
	                 boxes grayed with no mask
	   SUBTRACT FIELD BACKGROUND, grayed the same way
	   TIMING        Report times and rates in Seconds, or Frame numbers only,
	                 and the time between frames, which starts at what the
	                 first series' file records
	   OVER TIME     eight boxes, Mean and Slope ticked to start
	   then Measure, or Save masks only
Tick at least one readout and one summary, and a channel for the intensity
readouts. If you applied another experiment's settings with Repeat analysis,
every window opens on them, and you can change them.

THE PREVIEW WINDOW is Many nuclei's, with its settings: Nucleus threshold (8), Use
the selection's own background (off), Nucleus split (0.5 um), Smallest nucleus
(30 um2) and Leave out nuclei cut by the selection's edge (off).

UNDER CELLPOSE (see Many nuclei's README) the window has Smallest nucleus and
the edge box, with a line naming the model and its size. The run uses one
nucleus size in microns, measured on up to ten frames spread through the run.

THE READOUTS on each frame, with the selection's nuclei taken together, are Many
nuclei's: Nuclei_Count, Nuclei_Mean_ and Median_Area_um2, Nuclei_Total_Area_um2
and Nuclei_Mean_Intensity, and in a mask Nuclei_Area_Fraction and
Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio. SUBTRACT FIELD BACKGROUND subtracts
each frame's own field background from that frame's means.

OVER TIME. Each box ticked gives a column for every readout and part ticked:
Mean, SD, Min, Max, First, Last, Change (Last minus First) and Slope (least
squares against each frame's time, per minute in Seconds, per frame in Frame
numbers only). The summary goes before the unit and the slope's rate after
it: Nuclei_Mean_Area_Mean_um2, Nuclei_Count_Slope_per_min. An In mask or Outside
mask column has the mask's name before the unit.
	-> Every summary uses the frames with a value
	-> Frame_Count is the number of frames measured. Frame_Count_in_<mask> and
	   Frame_Count_outside_<mask> count those with a pixel in each part
	-> In Seconds, a series whose frame interval differs from the first
	   series' by more than 1% is skipped and named

IN A MASK, the nuclei are still found over the whole selection, on every frame.
In mask is the part of the selection inside that frame's mask, and Outside mask
the part outside it. A nucleus counts in each part it has a pixel in.

MANY_NUCLEI_MASK. Every run saves every frame's nuclei as a 16-bit mask with the
series' frames, NUMBERED THROUGH THE IMAGE ON EACH FRAME: a frame's labels start
at 1 and continue across the image's selections, so no two nuclei on one frame of
an image share a number. Object tracking reads this mask, and the other T-series
programs offer it in their Masks window. Save masks only saves the masks and
measures nothing.
	-> A selection is skipped and named, with no mask saved, when its image has
	   more than 65,535 nuclei on a frame, the most a 16-bit mask can number
	-> Where a run saves no mask for a selection, it deletes that selection's
	   mask from an earlier run, and the end-of-run window counts the masks
	   deleted
	-> There is no nucleus results file. Each nucleus's values over time come
	   from Object tracking
	-> One mask for every frame is not offered here. Nuclei T makes one, for
	   one nucleus per selection

Results are saved in _FluoroMAP Results, in a folder of their own:
_Measurement - Many nuclei T/_Many nuclei T Results.csv, or, measured in a mask,
_Measurement - Many nuclei T-<mask>/_Many nuclei T-<mask> Results.csv, with
the settings file beside it. There is one row per selection and channel measured,
or one per selection with no intensity readout ticked.

TIME TRACES writes _Many nuclei T Traces.csv beside the results: a row per
selection, channel, frame and, in a mask, part. Its columns are Label (which
selection and channel), Frame from 1, Time_s (or Time_frames, counted from 0),
Region in a mask, then each readout's columns under their own names.

Many nuclei T Settings.csv records your answers, the fixed settings, what each
column means, whether the frames were registered, and every count: selections
skipped and why, frames searched, frames with no nucleus, and masks saved.
Repeat analysis repeats a run with the same answers.
