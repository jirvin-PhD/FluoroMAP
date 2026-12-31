FluoroMAP Hub:
FluoroMAP Measurement processing:


Puncta count T finds puncta inside each selection on every frame of a time
series, as Puncta count does, then summarizes each of Puncta count's readouts
over time. It also saves the puncta on every frame as a mask
	-To be quantitative, acquisition settings must be identical, and
	 auto-exposure and auto-detector-voltage must be off
	-It reads the Timecourse Selections folder in each condition, which
	 Segmentation and Draw ROIs write for images with frames. Puncta count
	 measures single slice selections
	-It counts one channel per run, as Puncta count does. Run it again for a
	 second channel, which gets its own folder, settings and masks
	-The results have one row per selection, so the analysis apps read them. The
	 values on each frame are saved only with Time traces or Per object
	-Puncta count's README (README.txt in this folder) describes the detection,
	 the windows, Smart settings and the readouts. This file covers what is
	 different for a time series


THE SAME OUTLINE IS USED ON EVERY FRAME, the one the selection was cut with.
	-The outline does not move. If the cells move, it covers everywhere each one
	 went, and puncta that drift across its edge come and go
	-If your series drift, turn on Time drift in Setup before you segment. The
	 end-of-run window and the settings say which series were not drift
	 corrected on every frame

SERIES MERGED BY SETUP FROM SEPARATE FILES ARE NOT MEASURED, because they have no
frame interval. The end-of-run window counts them. Timecourse measures them.


YOU CHOOSE THE SETTINGS ON ONE FRAME, AND THEY ARE USED ON EVERY FRAME. Smart
settings and the preview show the middle frame of each series, with that frame's
own field background. Merged series are not shown.
	-The local threshold is relative to each frame's own local mean and noise
	-THE BRIGHTNESS CUTOFF IS THE SAME NUMBER OF BACKGROUND WIDTHS ON EVERY
	 FRAME, measured from that frame's own field background. It is not lowered as
	 the cell fades, because the camera's noise does not fade, and a lower cutoff
	 would count noise as puncta. So dim puncta on heavily bleached frames can be
	 missed
	-CHECK THE FADE BEFORE READING A FALLING COUNT. Fade_Fitted is 1 when the
	 selection's fade could be fitted as an exponential. Fade_Factor_Last is the
	 fitted brightness on the last frame divided by the middle frame's (NaN when
	 not fitted). If the count falls and Fade_Factor_Last is small, the puncta may
	 only have faded below the cutoff. The fade is not fitted with fewer than 4
	 frames, a trace that rises, a poor fit or no field background, and the
	 settings say which
	-The cutoff is off on a frame whose background is at 3 gray levels or below,
	 which a heavily faded frame can be. The end-of-run window names those series
	-Older series have no noise width recorded for their field. Their background
	 is read from the image around the outline on each frame instead, and the
	 end-of-run window names them. Run Segmentation again to record it


Run it from the main menu: Measurement selection, T-series, Puncta (under
Thresholding measurements). On the main menu you can choose the experiment folder
or its _FluoroMAP Results folder. Either way the program reads and writes in
_FluoroMAP Results. Repeat analysis runs it again with the settings you chose the
first time.

THE SETUP WINDOW comes first, where you press the channel with puncta. It is
Puncta count's, with a Masks row (see ONE MASK FOR EVERY FRAME). THE MASKS WINDOW
comes next, only when another measurement, or a run on another channel, has saved
masks with frames for these selections. A selection without the mask you choose is
skipped, named in the end-of-run window and counted in the settings, but its puncta
are still found and saved as its mask.

Then come Smart settings or the preview, and last THE MEASUREMENTS WINDOW:
	OUTPUT        Population writes the results file the analysis apps read. Per
	              object also writes a row per punctum per frame to a second
	              file. Time traces also writes every frame's values to a second
	              file
	READOUTS      Puncta count's seven, with three boxes each (Total, In mask,
	              Outside mask), measured on every frame
	SUBTRACT FIELD BACKGROUND   subtracts each frame's own background
	TIMING        Report times and rates in Seconds or Frame numbers only, and
	              the time between frames. It is filled in from the first series,
	              or is 1 if that series records none, so check it
	OVER TIME     eight boxes, with Mean and Slope ticked to start
	Then Measure, or Save masks only
If no readout or summary is ticked, or the time between frames is not a number
above 0, the window comes back with a red line.

OVER TIME. Each box ticked gives a column for every readout and part ticked: Mean,
SD (n - 1), Min, Max, First, Last, Change (Last minus First) and Slope (least
squares against time, per minute in Seconds or per frame in Frame numbers only).
The summary's name comes before the unit, and the slope's rate after it:
Puncta_Count_Mean, Mean_Puncta_Area_Mean_um2, Puncta_Density_Slope_per_um2_per_min,
and in a mask Puncta_Count_Slope_in_Nuclear_Mask_per_min.
	-A frame with no value is left out of every summary and is not counted as 0. A
	 frame with no puncta has a count of 0, which is included, but no mean area or
	 intensity
	-Every row also has Frame_Count (the frames measured), Frame_Count_in_<mask>
	 and Frame_Count_outside_<mask> (the frames where each part has pixels),
	 Fade_Fitted and Fade_Factor_Last
	-Choose Frame numbers only when the speed of the change does not matter, not to
	 avoid typing the interval. Do not pool those rows with rows measured in
	 seconds
	-In Seconds, a series whose recorded interval differs by more than 1% is
	 skipped and named. Measure series with another interval in their own run

IN A MASK, each frame uses its own frame of the mask. Puncta are found over the whole
selection, and a punctum the mask's edge crosses counts once in each part, as in
Puncta count.

PER OBJECT writes _Puncta_Channel<N> T Objects.csv (or _Puncta_Channel<N> T-<mask>
Objects.csv) beside the results, with a row per punctum per frame:
	Label                 the channel, condition, selection and image
	Frame                 from 1
	Object_Number         the punctum's number on that frame, as in the saved mask
	Part                  only in a mask: In mask, Outside mask, or Both
	Object_Area_um2, Mean_Intensity, Summed_Intensity, Centroid_X_um,
	Centroid_Y_um         as in Puncta count, with that frame's field background
	                      subtracted if you ticked it
	-PUNCTA ARE NOT FOLLOWED FROM FRAME TO FRAME. They are numbered afresh on every
	 frame, so punctum 3 on frame 1 and punctum 3 on frame 2 need not be the same.
	 Object tracking follows them across frames

TIME TRACES writes _Puncta_Channel<N> T Traces.csv beside the results, with a row per
selection and frame, and per part when you measure in a mask: Label, Frame from 1,
Time_s (or Time_frames, from 0), Region (Total, In mask or Outside mask, only in a
mask), then each readout ticked, NaN where it has no value.

The analysis apps cannot read the objects or traces file.

MASKS. Every run saves its puncta, Save masks only included, as _Measurement -
Puncta_Channel<N> T/Masks/Puncta_Mask_Channel<N>/<condition>/ <selection>.zip: one
file per selection, at the series' own size, with every frame. Each frame holds
that frame's puncta, numbered 1 to N as in the per-object file, with 0 everywhere
else. The other T-series measurements then offer it in their Masks window. Save
masks only measures nothing and writes no results file. If a run saves no mask for
a selection, it deletes that selection's mask from an earlier run, and the
end-of-run window counts the masks deleted.

ONE MASK FOR EVERY FRAME. The setup window's Masks row has A mask for each frame (the
default) and One mask for every frame. With one mask, Smart settings and the preview
show each series' mean over time, and the puncta are found once on that mean and saved
as Puncta_Mask_Channel<N>_Fixed with the same puncta on every frame. The run measures
nothing, so the measurements window does not open.
	-Use it to measure intensity in a region that stays put, such as a sensor inside
	 mitochondria, a nucleus against its cytoplasm, or puncta that do not move. With a
	 mask for each frame, a dimming signal shrinks the mask, so the intensity mixes
	 dimmer with smaller. Do not use it for counts or shapes over time
	-If a series was not drift corrected, the Masks row says so in red, because a
	 structure that drifts moves out of its mask
	-Timecourse and the other T-series measurements list it beside the mask for each
	 frame. Object tracking does not

Results are saved in _FluoroMAP Results, in _Measurement - Puncta_Channel<N> T/
_Puncta_Channel<N> T Results.csv. When you measure in a mask, the names include
it: _Measurement - Puncta_Channel<N> T-<mask>/_Puncta_Channel<N> T-<mask>
Results.csv. Puncta_Channel<N> T Settings.csv, saved beside the results, records
your choices, how each frame's background was read, how many fades were fitted,
where the time between frames came from, whether the series were drift corrected,
and how many selections were measured and skipped. The experiment's _Measurement
record.txt has a shorter entry, Puncta count T - Channel<N>, which Repeat analysis
reads.
