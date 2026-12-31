FluoroMAP Hub:
FluoroMAP Measurement processing:


Nuclei T finds the nucleus inside each selection on every frame of a time
series, the way Nuclei does, and follows its readouts over time: its shape and,
on the channels you choose, the nucleus against the cytoplasm. Use the nuclear /
cytoplasmic ratio over time to measure translocation (NF-kB, YAP, FOXO and the
like). For a selection that holds many cells, such as an embryo or an organoid,
run Many nuclei T, which finds every nucleus in it on every frame.
	-For whole cells. The program stops if the selections are nuclei
	-Needs a nuclear stain in one of the channels kept by the Setup macro
	-It reads the selections Segmentation and Draw ROIs save for images with
	 frames: Timecourse Selections/ in each condition's folder in
	 _FluoroMAP Results. For single-frame selections, use Nuclei
	-Results are one row per selection and channel, so the analysis apps read
	 them. The values on each frame are saved only when you ask for Time traces


THE NUCLEUS ON EVERY FRAME. On each frame, the nucleus is found exactly as
Nuclei finds it (see SEGMENTATION in Nuclei's README), with Local or Automatic.
The largest object is the nucleus, with every hole filled. The other objects are
left out of the nucleus and of the cytoplasm.
	-> Local intensity is a percent of the nucleus's brightness on that frame,
	   so the nucleus is still found, at the same size, as the stain fades.
	   Automatic takes a new Otsu's threshold on every frame.
	   The intensities are not corrected for fading
	-> A FRAME WITH NO NUCLEUS (none as large as the smallest nucleus, none
	   brighter than the background, or a frame that cannot be segmented) is
	   not measured: every readout is NaN on that frame and every summary
	   leaves it out. The end-of-run window counts those frames
	-> A selection with no nucleus on any frame is skipped and named

ONE FIXED OUTLINE ON EVERY FRAME. The selection's outline is the same on every
frame, as in Timecourse. The outlines that automated segmentation also saves for
each frame are not used.
	-> If a cell moved during the series, the outline should cover everywhere
	   it went. The settings and the end-of-run window say whether each
	   series' frames were registered by Setup's drift correction. A series
	   that was not registered is still measured

A SERIES SETUP MERGED FROM SEPARATE FILES IS SKIPPED. It has no frame interval, so
its readouts cannot be followed over time here. Timecourse measures it.


Run Nuclei T from the FluoroMAP main menu, with T-series chosen as the type of
data.

THE WINDOWS, IN ORDER
	Masks                       only when another measurement saved a mask
	                            with the series' frames for these selections.
	                            Masks saved on single frames and Nuclei T's
	                            own Nuclear_Mask are not offered
	Nuclei T                    a mask for each frame or one mask for every
	                            frame, and the nuclear channel, with a frame
	                            beside it, then Smart settings or Segmentation
	                            settings
	Pixel size required         only for series with no micron size
	Nuclei T - Channel N preview  Local or Automatic and the settings of each,
	                            as in Nuclei, beside one frame of one
	                            selection drawn at random, with the nucleus
	                            filled in magenta and the objects counted. Assess different image shows another
	                            selection on another frame, so check dim late
	                            frames as well as bright early ones. Accept
	                            settings and measure all images goes on
	Nuclei T - readouts         top to bottom:
	   MEASURE THESE CHANNELS, for the intensity readouts, grayed while none
	                 is ticked
	   OUTPUT        Population, the results file the apps read, or Time traces
	                 too, a second file with every frame that the apps cannot
	                 read
	   READOUTS      Nuclei's, three boxes each (Total, In mask, Outside mask),
	                 the mask boxes grayed with no mask
	   SUBTRACT FIELD BACKGROUND, grayed the same way
	   TIMING        Report times and rates in Seconds, or Frame numbers only,
	                 and the time between frames, which starts at what the
	                 first series' file records
	   OVER TIME     eight boxes, Mean and Slope ticked to start
	   then Measure, or Save masks only
Tick at least one readout and one summary, and a channel for the intensity
readouts. If you applied another experiment's settings with Repeat analysis,
every window opens on them, and you can change them.

SMART SETTINGS works as in Nuclei (see its README). Each row is one frame of one
selection, drawn at random. A new selection is shown on another frame. With one
mask for every frame, each row is a selection's mean over time.

OVER TIME. Each box ticked gives a column for every readout, region and part
ticked: Mean, SD, Min, Max, First, Last, Change (Last minus First) and Slope
(least squares against each frame's time, per minute in Seconds, per frame in
Frame numbers only). The summary goes before the unit and the slope's rate after
it: Nucleus_Area_Mean_um2, Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio_Slope_per_min,
Nucleus_Area_Slope_um2_per_min. An In mask or Outside mask column has the mask's
name before the unit, or at the end when there is no unit:
Cytoplasm_Mean_Intensity_Mean_in_ER_Mask.
	-> Every summary uses the frames with a value
	-> Frame_Count is the number of frames measured (those with a nucleus).
	   Frame_Count_in_<mask> and Frame_Count_outside_<mask> count those with a
	   pixel in each part
	-> In Seconds, a series whose frame interval differs from the first
	   series' by more than 1% is skipped and named

THE READOUTS on each frame are Nuclei's (see Nuclei's README). SUBTRACT FIELD
BACKGROUND subtracts each frame's own field background from that frame's means.
On a frame where the nucleus or the cytoplasm has no pixels in a part (the
nucleus outside that frame's mask, say), its area, area fraction, integrated
density and integrated density fraction are 0, and its means and the ratio are
NaN, as in Nuclei.

IN A MASK, the nucleus is still found over the whole selection, on every frame.
In mask is the part of the selection inside that frame's mask, and Outside mask
the part outside it.

NUCLEAR_MASK. Every run saves each selection's nucleus as Nuclear_Mask with the
series' frames, in _Measurement - Nuclei T/Masks/Nuclear_Mask: label 1 on every
frame with a nucleus, 0 on a frame with none. The other T-series programs offer
it in their Masks window. Object tracking lists it grayed, because one nucleus
per selection leaves nothing to link. Save masks only saves the masks and
measures nothing. Where a run saves no mask for a selection, it deletes that
selection's mask from an earlier run, and the end-of-run window counts the masks
deleted.

ONE MASK FOR EVERY FRAME. The first row of the Nuclei T window, Masks, chooses
between a mask for each frame, the default, and one mask for every frame. With
one mask for every frame, the preview window shows each selection's mean
over time. The nucleus is found once on that mean and saved as
Nuclear_Mask_Fixed, the same on every frame. There is no readouts window, because
the run measures nothing.
	-> Use it to measure intensity in a region that stays put: a sensor inside
	   mitochondria, a nucleus against its cytoplasm, a still set of puncta.
	   With a mask for each frame, a dimming signal also shrinks the mask, so
	   you cannot tell dimmer from smaller
	-> Do not use it for counting or for shape over time
	-> A red line on the Masks row warns when a series was not registered by
	   Setup's drift correction. A structure that drifts moves out of its mask
	-> Intensity T and the other time-series measurements list it beside the
	   mask for each frame. Object tracking does not list it

Results are saved in _FluoroMAP Results, in a folder of their own:
_Measurement - Nuclei T/_Nuclei T Results.csv, or, measured in a mask,
_Measurement - Nuclei T-<mask>/_Nuclei T-<mask> Results.csv, with the settings
file beside it. There is one row per selection and channel measured, or one per
selection with no intensity readout ticked.

TIME TRACES writes _Nuclei T Traces.csv beside the results: a row per
selection, channel, frame and, in a mask, part. Its columns are Label (which
selection and channel), Frame from 1, Time_s (or Time_frames, counted from 0),
Region in a mask, then each readout's columns under their own names, NaN on a
frame with no nucleus.

Nuclei T Settings.csv records your answers, the fixed settings, what each region
and column means, whether the frames were registered, and every count: selections
skipped and why, frames searched, frames with a nucleus, with none and with more
than one nuclear object, and masks saved. Repeat analysis repeats a run with the
same answers. An analysis made with Otsu's threshold is repeated with Automatic.
One made with Triangle, Default or Yen is repeated with Local at its default
settings and that analysis's size cutoff, and the end-of-run window says its areas
and shapes will not match.
