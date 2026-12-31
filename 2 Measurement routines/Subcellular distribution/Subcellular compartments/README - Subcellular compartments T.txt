FluoroMAP Hub:
FluoroMAP Measurement processing:


OTHER STRUCTURE T

Other structure T finds one structure you name inside each selection on every frame of
a time series, measures it on each frame, then summarizes each readout over time
	-To be quantitative, acquisition settings must be identical, and auto-exposure and
	 auto-detector-voltage must be off
	-It reads the Timecourse Selections folder in each condition, which
	 Segmentation and Draw ROIs write for images with frames. Other structure
	 measures single slice selections
	-The results have one row per selection and channel measured, so the analysis apps
	 read them. The values on each frame are saved only with Time traces, and each
	 frame's pieces only with Per object
	-It measures one structure per run. ER's folder is _Measurement - ER T
	-Other structure's README (README.txt in this folder) describes the two
	 thresholds, their settings, the readouts and the rules for the name


THE STRUCTURE IS FOUND ON EVERY FRAME, with the same thresholds and settings as
Other structure. Each threshold is relative to the selection's own signal on
that frame, so it falls as the series fades, and the same structure is found.
Bleaching is not corrected.
	-You set the threshold on two frames of a series at once, one from its first
	 third and one from its last third, so you can see that the settings hold on
	 bleached frames as well as bright ones. Assess different image shows another
	 series, picked at random
	-The same outline is used on every frame, the one the selection was cut with.
	 If the cells move, it covers everywhere each one went
	-If your series drift, turn on Time drift in Setup before you segment. The
	 settings and the end-of-run window say which series were not drift corrected
	 on every frame

SERIES MERGED BY SETUP FROM SEPARATE FILES ARE NOT MEASURED, because they have no
frame interval. The end-of-run window counts them. Timecourse measures them, one
value per acquisition.


STEP BY STEP

1. Run Other structure T from the main menu: Measurement selection, T-series,
   Other structure (under Thresholding measurements). Name the structure and
   choose its channel, which is shown on a frame of a series beside the window

2. The Masks window comes next, only when another measurement has saved masks with
   frames for these selections (see IN MASK AND OUTSIDE MASK). This structure's
   own mask is not offered

3. Set the threshold on its preview, as in Other structure. An early and a late
   frame of one series are shown together, with the frame number over each: the
   structure in magenta, the selection in yellow, the size cutoff as a cyan
   circle. Press Re-render overlay or Assess different image, then Accept settings
   and measure all images

4. In the readouts window, choose what to save, then press Measure or Save masks only:
	OUTPUT        Population writes the results file the apps read. Per object
	              also writes a row per piece per frame. Time traces also writes a
	              row per frame. The apps cannot read those two files
	READOUTS      Other structure's seven, with three boxes each (Total, In mask,
	              Outside mask), on each frame
	CHANNELS      the channels to measure the intensity readouts on
	SUBTRACT FIELD BACKGROUND   subtracts each frame's own background
	TIMING        Report times and rates in Seconds or Frame numbers only, and the
	              time between frames. It is filled in from the first series, or
	              is 1 if that series records none, so check it
	OVER TIME     eight boxes, with Mean and Slope ticked to start
   If no readout or summary is ticked, or the time between frames is not a number
   above 0, the window comes back with a red line


READOUTS, measured on every frame: Selection_ and <Name>_Area_um2,
<Name>_Area_Fraction, <Name>_Object_Count, Selection_ and <Name>_Mean_Intensity,
Selection_ and <Name>_Integrated_Density, <Name>_Integrated_Density_Fraction and
<Name>_to_Selection_Mean_Intensity_Ratio.
	-On a frame where nothing was found, the structure's area, area fraction,
	 object count, integrated density and integrated density fraction are 0, which
	 is included in the summaries. Its mean intensity and its ratio have no value
	 there and are left out
	-A frame where the threshold failed has no values, and the end-of-run window
	 counts it

OVER TIME. Each box ticked gives a column for every readout, region and part
ticked: Mean, SD, Min, Max, First, Last, Change (Last minus First) and Slope
(least squares against time, per minute in Seconds, per frame in Frame numbers
only). The summary's name comes before the unit, and the slope's rate after it:
ER_Area_Mean_um2, ER_Object_Count_Slope_per_min,
Selection_Mean_Intensity_Slope_in_Mitochondrial_Mask_per_frame.
	-A frame with no value is left out of every summary and is not counted as 0
	-Every row also has Frame_Count (the frames measured), Frame_Count_in_<mask> and
	 Frame_Count_outside_<mask> (the frames where each part has pixels)
	-Choose Frame numbers only when the speed of the change does not matter, not
	 to avoid typing the interval. Do not pool those rows with rows measured in
	 seconds
	-In Seconds, a series whose recorded interval differs by more than 1% is
	 skipped and named, but its mask is still saved. Measure series with another
	 interval in their own run

IN MASK AND OUTSIDE MASK. On each frame the structure is found over the whole
selection, then each readout is measured again inside and outside that frame of
the mask, as in Other structure. A series without the mask is skipped and named,
but its own mask is still saved.

<NAME>_MASK, WITH FRAMES. Every run saves the structure on every frame, in
_Measurement - <Name> T/Masks/<Name>_Mask/. Other programs can then measure in it,
and Object tracking can follow the pieces. On each frame the pieces are numbered
from 1, from the top down and from left to right, with the same numbers as that
frame's Per object rows. Save masks only saves them and measures nothing. If a run
saves no mask for a selection, it deletes that selection's mask from an earlier
run, and the end-of-run window counts the masks deleted.

ONE MASK FOR EVERY FRAME. The setup window's Masks row, under the name, has A mask
for each frame (the default) and One mask for every frame. With one mask, the
preview shows each series' mean over time, and the structure is found once on that
mean and saved as <Name>_Mask_Fixed, the same on every frame. The run measures
nothing, so there is no readouts window.
	-Use it to measure intensity in a region that stays put, such as a sensor
	 inside mitochondria, a nucleus against its cytoplasm, or puncta that do not
	 move. With a mask for each frame, a dimming signal shrinks the mask, so the
	 intensity mixes dimmer with smaller. Do not use it for counts or shapes over
	 time
	-If a series was not drift corrected, the Masks row says so in red, because a
	 structure that drifts moves out of its mask
	-Timecourse and the other T-series measurements list it beside the mask for
	 each frame. Object tracking does not

PER OBJECT writes _<Name> T Objects.csv: Label (the channel, condition, selection
and image), Frame, Object_Number (its number on that frame of the mask), Part in a
mask (In mask, Outside mask or Both), <Name>_Area_um2 and, for each channel,
<Name>_Mean_Intensity and <Name>_Integrated_Density. PIECES ARE NOT FOLLOWED FROM
FRAME TO FRAME: piece 3 on frame 1 and piece 3 on frame 2 need not be the same.
Object tracking follows them.

TIME TRACES writes _<Name> T Traces.csv: Label, Frame from 1, Time_s (or
Time_frames, from 0), Region in a mask, then each readout ticked on that frame.

Results are saved in _FluoroMAP Results, in _Measurement - <Name> T/_<Name> T
Results.csv, or in _Measurement - <Name> T-<mask>/ when you measure in a mask.
<Name> T Settings.csv, saved beside the results, records your choices, where the
time between frames came from, whether the series were drift corrected, and how
many were measured and skipped. The entry in the Measurement record is Other
structure T - <Name>, which Repeat analysis reads.
