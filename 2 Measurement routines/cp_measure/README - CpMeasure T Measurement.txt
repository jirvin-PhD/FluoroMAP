FluoroMAP Hub:
FluoroMAP Measurement processing:
NOTE: needs the internet once, to install cp_measure (about 109 MB), shared
with the other cp_measure programs


cp_measure T measures each selection of a time series on every frame with
CellProfiler's own measurement code, then summarizes each feature over time
	-cp_measure: Munoz AF, Treis T, Kalinin AA, Dasgupta S, Theis F, Carpenter
	 AE, Singh S. cp_measure: API-first feature extraction for image-based
	 profiling workflows. arXiv:2507.01163 (2025). Version 0.4.0, MIT license.
	 Its authors ask you to cite it when you publish results it measured
	-The families, units and column names are those of the Single slice program,
	 described in README.txt in this folder
	-It reads the Timecourse Selections folder in each condition, which
	 Segmentation and Draw ROIs write for images with frames
	-The same outline is used on every frame. If the cells move, it covers
	 everywhere each one went. If your series drift, turn on Time drift in Setup
	 before you segment


THE COLUMNS. Each feature has a column for each part (Total, In mask, Outside
mask) and each summary you tick, so a row can have hundreds of columns.
	-The features of each family are: Intensity 19, Size and shape 75, Zernike
	 shape 30, Feret 2, Texture 52, Granularity 16, Radial distribution 12,
	 Radial Zernike 60, and Correlation 8 for each channel chosen (a channel's
	 correlation with itself is NaN)
	-Mean and Slope are ticked to start. With those two, Intensity and Size and
	 shape give 188 columns, and every family on three channels gives 580. All
	 eight summaries give four times as many
	-The summary comes after the feature and before the part and the unit, and a
	 slope's rate after the unit: CPM_Intensity_Mean_Intensity_Mean,
	 CPM_Area_Shape_Area_Slope_in_<mask>_um2_per_min


Protocol:
1. Run it from the main menu: Measurement selection, T-series, cp_measure (under
   External programs)

1a. Masks. This window opens first, only when another measurement has saved
   masks with frames for these selections. If the mask has a plane for each
   frame, each frame is measured in its own plane. If it is one mask made from
   the mean over time, every frame is measured in it

2. Choose what to measure in the cp_measure T window
	-Output: Population writes the results file, the only one the analysis apps
	 can read. Time traces also writes every feature on every frame. Per object,
	 offered only in a mask that can hold several objects per selection, also
	 writes a row per object, frame and channel
	-Measure these channels, and the nine families, as in the Single slice
	 program. None is ticked to start
	-Report times and rates in: Seconds gives each slope per minute, and Frame
	 numbers only gives it per frame. Do not pool rows of one with rows of the
	 other
	-Time between frames is filled in from the first series, or is 1 if that
	 series records none, so check it
	-Over time: Mean, SD, Min, Max, First, Last, Change and Slope. A frame where a
	 part has no pixels has an area of 0 and no other values, and the summaries
	 leave the missing values out
	-The window comes back with a red line if you chose no channel, no family or
	 no summary, if you chose Correlation with one channel, or if the time between
	 frames is not a number above 0

3. The first run installs cp_measure, if no other cp_measure program has

4. Every series is measured frame by frame. The status line shows the frame and
   about how long the run has left. On cells of 119 x 112 pixels with three
   channels, a frame took 0.014 s with Intensity and Size and shape, and 0.11 s
   with every family


What is skipped, and named in the end-of-run window:
	-A series Setup merged from separate files, because it has no frame interval.
	 Timecourse measures those series, one value per acquisition
	-In Seconds, a series whose recorded interval differs from the first one's by
	 more than 1%. Measure series with another interval in their own run
	-A series that is not calibrated in microns, has a different bit depth from
	 the first, or has no mask saved when you measure in one

The end-of-run window also counts the series that were not drift corrected on
every frame. They are measured, and the outline does not follow a cell that
drifts.


Output:
	-_Measurement - cp_measure T/_cp_measure T Results.csv in _FluoroMAP Results,
	 one row per selection and channel. When you measure in a mask, the names
	 include it
	-cp_measure T Settings.csv beside the results, with the time each frame and
	 selection took
	-With Time traces, _cp_measure T Traces.csv beside the results: Label (the
	 channel, condition, selection and image), Frame, Time_s (Time_frames in
	 Frame numbers only), Region when you measure in a mask, then every feature
	-With Per object, _cp_measure T-<mask> Objects.csv beside the results. Objects
	 are not followed from frame to frame, so object 3 on frame 1 and object 3 on
	 frame 2 need not be the same object. Object tracking follows
	 objects across frames
