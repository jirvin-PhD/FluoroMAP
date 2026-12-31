FluoroMAP Hub:
FluoroMAP Measurement processing:


Colocalization T measures how two channels overlap inside each selection's
outline, on every frame of a time series, for every pair of channels you tick:
Pearson's correlation, Manders' coefficients, the fraction of area colocalized,
Pearson's correlation above the thresholds, and Costes' threshold. It then
summarizes each readout over time (mean, SD, lowest, highest, first, last, change
and slope, the ones you tick). Each channel's threshold is either Costes', found
on each frame, or a mask with frames saved by another measurement. Every readout
can also be measured inside and outside a saved mask. The windows, readouts and
rules are those of Colocalization on single slices (README - Colocalization
Measurement.txt), applied to each frame. Nothing else needs installing.
	-This program works with any type of segmentation that kept frames


Run it from the main menu: Measurement selection, T-series, Colocalization. It
measures every selection in the Timecourse Selections folders, which Segmentation
and Draw ROIs write for images with frames. If there are none, it stops and names
the folder it looked in. Repeat analysis runs it again with the mask, channels,
readouts, field background, thresholds, output, summaries and timing you chose the
first time.

EACH FRAME IS MEASURED ON ITS OWN, inside one fixed outline:
	-The outline is the one each selection was cut with, the same on every frame.
	 If the cells move, the outline covers everywhere each one went, so on some
	 frames part of it can be background.
	-This program does not correct drift. If your series drift, turn on Time drift in
	 Setup before you segment.

MASKS. This window opens first, only when another measurement has saved masks with
frames for these selections. Choose Measure with a mask or Measure without a mask.
If several masks are saved, the next window lists them and you pick one. Masks
saved for single slices or z stacks are not offered. The mask you pick is the
region, read frame by frame. A selection without that mask, or with one whose
frames do not fit it, is skipped, named in the end-of-run window and counted in
the settings.

THE FIRST WINDOW, from top to bottom, beside the first frame of a randomly chosen
series:
	-OUTPUT. Population writes the results file Measurement processing reads. Time
	 traces also writes every frame's values to a second file (below), which the
	 analysis apps cannot read.
	-CHANNELS. Choose two or more. Every pair is measured, the lower channel first.
	 Pressing a channel shows it on the series.
	-READOUTS have three boxes each: Total, In mask and Outside mask. Total is ticked
	 to start, and all three are when you measure in a mask. The two mask boxes are
	 grayed when you don't.
		Over the whole selection     Pearson's correlation
		At each channel's threshold  Pearson's correlation above the thresholds,
		                             Fraction of intensity colocalized,
		                             Fraction of area colocalized, Costes threshold
	 The outline does not change over time, so its area is one number, written on
	 every row.
	-SUBTRACT FIELD BACKGROUND is ticked to start. It changes Fraction of intensity
	 colocalized and nothing else, so it is grayed when that readout is not ticked. It
	 is not shown when the series have no field background recorded.
	-TIMING. Report slopes in Seconds (per minute) or Frame numbers only (per
	 frame, and the column names say so). The time between frames is filled in
	 from the first series, or is 1 if that series records none, so check it.
	 Choose frame numbers when the speed of the change does not matter, not to
	 avoid typing the interval.
	-OVER TIME has eight boxes: Mean, SD, Min, Max, First, Last, Change and Slope.
	 Each one is a column for every readout and part ticked above. Mean and Slope
	 are ticked to start. Tick only the ones you need: three channels, five
	 readouts and eight summaries make 120 columns, and three times that in all
	 three parts.

TOTAL, IN MASK AND OUTSIDE MASK are three parts of the selection, each measured on
its own on each frame:
	Total          every pixel inside the outline
	In mask        inside the outline and inside the mask on that frame
	Outside mask   inside the outline and outside the mask on that frame
	-Costes' thresholds are found again in each part.
	-If a part is empty on a frame, that frame has no value there and is left out
	 of the summaries. It is not counted as 0. The end-of-run window counts these
	 frames.

THE THRESHOLDS WINDOW comes next, only when other masks with frames are saved for
these selections. Each channel you chose has a row of buttons: Costes, then each
saved mask with the program that saved it. Every row starts on Costes. Back
returns to the first window.
	-The mask you measure in cannot also be a channel's threshold, so it is not
	 listed.
	-Two channels cannot use the same mask, and the results folder's name can be
	 at most 100 characters.

WHEN A CHANNEL USES A MASK AS ITS THRESHOLD:
	-On each frame, the pixels inside that frame of the mask count as above
	 threshold in that channel. With Costes, the pixels above that frame's Costes
	 threshold do.
	-Pearson's correlation still covers the whole selection.
	-A Costes channel paired with it keeps the threshold Costes' method finds for the
	 two channels on that frame.
	-The channel with the mask has no Costes threshold, so those columns are NaN.
	-On a frame where the mask is empty inside the outline, that channel's fractions
	 have no value and the other channel's are 0.
	-A selection without the mask, or with one whose frames do not fit it, is skipped,
	 named in the end-of-run window and counted in the settings.

WHAT IS MEASURED ON EACH FRAME, for each pair, over every pixel inside the outline:
	Pearson's correlation      how closely the two channels rise and fall together
	                           (-1 to 1)
	Fraction of intensity      Manders' coefficient: of one channel's intensity in the
	colocalized                pixels above its threshold, the share in pixels where
	                           the other channel is above its threshold too (0 to 1).
	                           Manders' M1 for the lower channel, M2 for the higher
	Fraction of area           of one channel's area above its threshold, the share
	colocalized                where the other channel is above its threshold too
	                           (0 to 1), however bright either is
	Pearson's correlation      the same as Pearson's correlation, over only the pixels
	above the thresholds       above both channels' thresholds. NaN with fewer than 3
	                           such pixels
	Costes threshold           each channel's own threshold in the pair

COSTES' THRESHOLD (Costes et al. 2004) is found for each selection, each pair and each
frame. A line is fitted through the two channels' pixels on that frame. One channel's
threshold steps down one gray level at a time, and the other's follows the line. They
stop at the first step where the pixels that are not above both thresholds no longer
correlate. Every step is tried, so the same pixels always give the same thresholds.
	-On a frame where a pair has no threshold, it has no fractions, no threshold
	 and no Pearson's correlation above the thresholds. That frame is left out of
	 their summaries and is not counted as 0. The end-of-run window counts these
	 frames and pairs and says why.

THE SUMMARIES OVER TIME use the frames that have a value:
	Mean, SD      their mean and standard deviation (n - 1)
	Min, Max      the lowest and the highest
	First, Last   the value on the first and on the last frame that has one
	Change        Last minus First
	Slope         the least-squares slope against time, per minute, or per frame with
	              Frame numbers only
	-With a value on only one frame, SD, Change and Slope are NaN. With none, every
	 summary is NaN.
	-Frame_Count is the number of frames measured. The fractions, the threshold and
	 Pearson's correlation above the thresholds can use fewer, because some frames may
	 have no Costes threshold. The end-of-run window and the settings count those.
	-Photobleaching is not corrected. A correlation or a fraction does not change
	 when a whole channel dims, but a Costes threshold falls with it.

SERIES MERGED BY SETUP FROM SEPARATE FILES ARE NOT MEASURED, because they have no
frame interval. The end-of-run window counts them. Timecourse measures them
instead, one value per acquisition. If every series is merged, the program stops
and says so.

ONE TIME BETWEEN FRAMES IS USED FOR THE WHOLE RUN. In Seconds, a series whose recorded
interval differs from it by more than 1% is skipped and named. Measure series with
another interval in their own run.

SUBTRACT FIELD BACKGROUND takes each channel's field background on that frame off
every pixel that Fraction of intensity colocalized adds up. Pearson's
correlations, Fraction of area and the pixels above the thresholds do not change
with it.

Results are saved as _Colocalization T Results.csv in the _Measurement -
Colocalization T folder, inside the _FluoroMAP Results folder.
	-WHEN YOU MEASURE IN A MASK, the folder and its files include the mask's name:
	 _Measurement - Colocalization T-Nuclear_Mask.
	-WHEN A CHANNEL USES A MASK AS ITS THRESHOLD, the names list every chosen
	 channel's threshold in channel order: _Measurement - Colocalization T-Costes-
	 Mitochondrial_Mask. If you also measure in a mask, "at" separates the two:
	 _Measurement - Colocalization T-Nuclear_Mask-at-Costes-Mitochondrial_Mask.
	-ONE ROW PER SELECTION PER TICKED CHANNEL. The Channel column names the row's
	 channel. Each row has Selection_Area_um2 (the outline's area), Frame_Count,
	 then a column for every other channel, readout and summary ticked. With
	 Pearson's correlation, Mean and Slope ticked and channels 2 and 4, Channel
	 2's row has:
		Selection_Area_um2
		Frame_Count
		Pearson_Correlation_with_Channel4_Mean
		Pearson_Correlation_with_Channel4_Slope_per_min        _per_frame with
		                                                       Frame numbers only
	-IN MASK AND OUTSIDE MASK COLUMNS have the mask's name after the summary and
	 before any rate: Pearson_Correlation_with_Channel4_Mean_in_Nuclear_Mask,
	 Pearson_Correlation_with_Channel4_Slope_outside_Nuclear_Mask_per_min.
	 Frame_Count_in_Nuclear_Mask and Frame_Count_outside_Nuclear_Mask are the
	 numbers of frames where each part has pixels.
	-A channel's columns with itself are NaN, and so is any value that cannot be
	 calculated. The app reads NaN as NA.
	-Selection_Area_um2 is in square micrometers (um^2) if your images have a
	 pixel size, and in square pixels if they do not.
	-WITH TIME TRACES, _Colocalization T Traces.csv, saved beside the results, has
	 a row per selection, channel and frame: Label (the channel, condition,
	 selection and image), Frame from 1, Time_s (or Time_frames from 0), then each
	 readout ticked, NaN where the frame has no value. Measurement processing
	 cannot read it. When you measure in a mask, a Region column says which part
	 each row is, with a row per part per frame.

Colocalization T Settings.csv, saved beside the results, records the choices you
made in the windows, where the time between frames came from, the frames and pairs
without a Costes threshold, whether each series was drift corrected, and how many
selections were measured and skipped.
