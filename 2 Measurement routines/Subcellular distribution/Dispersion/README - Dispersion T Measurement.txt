FluoroMAP Hub:
FluoroMAP Measurement processing:


Dispersion T measures how evenly a signal is spread inside each selection on every
frame of a time series, however bright it is, then summarizes each readout over
time
	-To be quantitative, acquisition settings must be identical, and auto-exposure
	 and auto-detector-voltage must be off
	-It reads the Timecourse Selections folder in each condition, which Segmentation
	 and Draw ROIs write for images with frames. Dispersion measures single slice
	 selections
	-The results have one row per selection and channel, so the analysis apps read
	 them. The values on each frame are saved only with Time traces


THE SAME OUTLINE IS USED ON EVERY FRAME, the one the selection was cut with.
	-If a cell moves, the outline covers everywhere it went, with background around
	 it. Its signal then looks less even, and its Selection_Area_um2 is larger than
	 its neighbors'
	-If your series drift, turn on Time drift in Setup before you segment

SERIES MERGED BY SETUP FROM SEPARATE FILES ARE NOT MEASURED, because they have no
frame interval. The end-of-run window counts them. Timecourse measures them, one
value per acquisition.


Readouts, measured on every frame, with three boxes each:
	Intensity_Gini_Coefficient - how unevenly the signal is shared among the
	 region's pixels. 0 when it is spread evenly, near 1 when it is all in one pixel.
	 Brightness does not change it, but an offset does (see SUBTRACT FIELD
	 BACKGROUND)
	Intensity_Coefficient_of_Variation - the standard deviation of the pixel values
	 divided by their mean (CV). 0 when even, with no upper limit
	Half_Signal_Area_Fraction - the fraction of the region's pixels that holds half
	 its total signal, counted from the brightest down. 0.5 when even
	Selection_Area_um2 - the region's area in square microns. The whole outline's is
	 the same on every frame and is on every row anyway, so its Total starts
	 unticked. In mask and Outside mask change with the mask on each frame


"...we note that the use of dispersion indices to compare treatments should be used with caution
when there is a greater than about a 20% change in cell size due to treatment."
https://www.cell.com/iscience/fulltext/S2589-0042(26)00746-7?uuid=uuid%3A454d436f-177d-420e-9903-f76788126e0d


Run it from the main menu: Measurement selection, T-series, Dispersion (under
Non-thresholding measurements). On the main menu you can choose the experiment
folder or its _FluoroMAP Results folder. Either way the program reads and writes in
_FluoroMAP Results.

MASKS. This window opens first, only when another measurement has saved masks with
frames for these selections. Choose Measure with a mask or Measure without a mask. If
several masks are saved, the next window lists them and you pick one. A selection
without that mask is skipped, named in the end-of-run window and counted in the
settings. Masks made on single frames are not offered.

THE MEASUREMENT WINDOW opens next. No series is shown beside it. From top to bottom:
	OUTPUT        Population writes the results file the apps read. Time traces also
	              writes every frame's values to a second file, which the apps cannot
	              read
	CHANNELS      a button per channel in the series. None is chosen to start. Each
	              channel you choose gives one row per selection
	READOUTS      the four above, with three boxes each:
	                Total          the whole outline
	                In mask        the part inside the mask, on each frame
	                Outside mask   the part outside it, on each frame
	              The three statistics' Totals are ticked to start. When you measure
	              in a mask, their other boxes and the area's In mask and Outside mask
	              are too. The mask boxes are grayed when you don't
	SUBTRACT FIELD BACKGROUND   under the readouts, ticked (see below)
	TIMING        Report times and rates in Seconds or Frame numbers only, and the
	              time between frames. It is filled in from the first series, or
	              is 1 if that series records none, so check it. Only the slope
	              and the traces' time column use it
	OVER TIME     eight boxes, with Mean and Slope ticked to start
If no channel, readout or summary is ticked, or the time between frames is not a
number above 0, the window comes back with a red line. If you applied another
experiment's settings with Repeat analysis, the window opens on them, and you can
change them.

OVER TIME. Each box ticked gives a column for every readout and part ticked:
	Mean     the mean over the frames with a value
	SD       their standard deviation (n - 1)
	Min      the lowest
	Max      the highest
	First    the value on the first frame that has one
	Last     the value on the last frame that has one
	Change   Last minus First
	Slope    the straight-line trend, by least squares against time: per minute in
	         Seconds, per frame in Frame numbers only
The summary's name comes before the unit, and the slope's rate after it:
Intensity_Gini_Coefficient_Mean, Selection_Area_Mean_um2,
Intensity_Gini_Coefficient_Slope_per_min, Selection_Area_Slope_um2_per_min (or
_per_frame). An In mask or Outside mask column has the mask's name before the
whole unit: Selection_Area_Slope_in_Mitochondrial_Mask_um2_per_min.
	-A frame with no value is left out of every summary and is not counted as 0. A
	 part has no value on a frame where it has no pixels or no signal above the
	 field background. Frame_Count_in_<mask> is the number of frames where the
	 part has pixels
	-A part with no pixels on a frame has an area of 0 there, which is included in the
	 area's summaries
	-A part with a value on only one frame has no SD, Change or Slope (NaN)
	-Bleaching is not corrected. The three statistics do not depend on brightness, so
	 fading does not change them until the signal is close to the background
	-Choose Frame numbers only when the speed of the change does not matter, not
	 to avoid typing the interval. Do not pool those rows with rows measured in
	 seconds
	-In Seconds, a series whose recorded interval differs by more than 1% is
	 skipped and named. Measure series with another interval in their own run

IN A MASK, EACH PART IS MEASURED AS IF IT WERE THE WHOLE SELECTION. Its Gini and CV
describe only the pixels in that part on that frame, and its half-signal fraction is a
fraction of that part's area. A structure across the mask's edge counts in In mask for
its pixels inside the mask and in Outside mask for the rest.

SUBTRACT FIELD BACKGROUND subtracts each frame's own field background: the most
common dim pixel value outside the selections on that frame. It is grayed until
the Gini coefficient, the coefficient of variation or the half-signal area
fraction has a box ticked, because it does not change the area.
	-CV is SD / (mean - background). For Gini and the half-signal fraction, a
	 pixel below the background counts as no signal
	-A region whose mean is not above the background on a frame has no value for
	 the three statistics on that frame. The end-of-run window counts these
	-Do not compare results measured with it and without it. The settings line
	 "Subtract field background" says which a file is

PIXEL SIZE. Each series that records its own size in microns is measured at it.
The rest use the size of the first series, or the size you type if it has none. A
series with another size is counted, and the first is named in the end-of-run
window. Only the area depends on it.


Results are saved in _FluoroMAP Results, in _Measurement - Dispersion
T/_Dispersion T Results.csv. When you measure in a mask, the names include it:
_Measurement - Dispersion T-<mask>/_Dispersion T-<mask> Results.csv.
	-Each row has Condition, Image, Selection, Channel, Object and Selection_Set,
	 then the summaries, in the window's order
	-Every row also has Frame_Count (the frames in the series),
	 Frame_Count_in_<mask> and Frame_Count_outside_<mask> for each part measured
	 (the frames where it has pixels), and Selection_Area_um2 (the outline's area)

TIME TRACES writes _Dispersion T Traces.csv (or _Dispersion T-<mask> Traces.csv)
beside the results, with a row per selection, channel and frame, and per part in a
mask: Label (the channel, condition, selection and image), Frame from 1, Time_s
(or Time_frames, from 0), Region in a mask (Total, In mask or Outside mask), then
each readout ticked, NaN where it has no value.

Dispersion T Settings.csv, saved beside the results, records the choices you made
in the window, where the time between frames came from, the pixel size, whether
the series were drift corrected, and how many were measured and skipped. The
experiment's _Measurement record.txt has a shorter entry with the choices you
made, the series measured and any skipped. Repeat analysis reads it.


Read the end-of-run window when the program finishes. It names or counts:
	-Selections skipped, with the reason: another time between frames, no mask, or
	 a file this program cannot read
	-Selections in merged series
	-Series with a different pixel size
	-Regions on a frame with no signal above the field background, or with a
	 histogram that could not be used. Those frames are left out of the summaries
	-Series that were not drift corrected on every frame
	-Any MISMATCH: the files found and rows written do not agree. Do not upload
	 the results of a run that reports one
