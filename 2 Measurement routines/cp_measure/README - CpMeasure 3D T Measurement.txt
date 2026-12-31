FluoroMAP Hub:
FluoroMAP Measurement processing:
NOTE: needs the internet once, to install cp_measure (about 109 MB), shared
with the other cp_measure programs


cp_measure 3D T measures each selection of a time series with z on every frame,
through its whole z stack, in 3D, with CellProfiler's own measurement code, then
summarizes each feature over time
	-cp_measure: Munoz AF, Treis T, Kalinin AA, Dasgupta S, Theis F, Carpenter
	 AE, Singh S. cp_measure: API-first feature extraction for image-based
	 profiling workflows. arXiv:2507.01163 (2025). Version 0.4.0, MIT license.
	 Its authors ask you to cite it when you publish results it measured
	-Each frame is measured as in the Z-stacks program (README - CpMeasure 3D
	 Measurement.txt in this folder), and the summaries over time are those of the
	 T-series program (README - CpMeasure T Measurement.txt)
	-It reads the Timecourse 3D Selections folder in each condition, which
	 Segmentation and Draw ROIs write for time series with z when Save full z
	 stacks is On in Setup
	-Intensity, Size and shape, Texture, Granularity and Correlation measure the
	 z stack. Zernike shape, Feret, Radial distribution and Radial Zernike are
	 grayed out, because cp_measure measures them on a single plane only
	-The same outline is used on every frame and through every plane


THE COLUMNS. Each feature has a column for each part and each summary you tick.
	-The features of each family are: Intensity 21, Size and shape 208, Texture
	 169, Granularity 16, and Correlation 8 for each channel chosen (a channel's
	 correlation with itself is NaN)
	-Mean and Slope are ticked to start. With those two, Intensity and Size and
	 shape give 458 columns
	-The settings file says how many columns each family wrote. Every column ends
	 in _3D


MEMORY AND TIME. Each selection is opened whole, then measured one frame at a
time.
	-Before the run, the memory each selection needs is worked out from its size.
	 The window says how much the largest needs, and how much ImageJ can use. A
	 selection that needs too much is skipped and named in the end-of-run window.
	 To measure it, give ImageJ more memory in Edit > Options > Memory & Threads
	-On a z stack, Size and shape and Granularity take a second or more a frame,
	 so a run can take many minutes. The status line shows the frame and about how
	 long the run has left
	-On cells of 119 x 112 pixels with three channels and 31 planes, a frame took
	 0.53 s with Intensity and Size and shape, and 2.9 s with every family. That is
	 21 s and 116 s for a series of 40 frames. On cells of up to 204 x 208 pixels
	 with one channel and 69 planes, a frame took 1.7 s and 4.0 s


Protocol:
1. Run it from the main menu: Measurement selection, Z-stacks + T-series,
   cp_measure (under External programs)

1a. Masks. This window opens first, only when another measurement has saved
   masks with z planes and frames for these selections. If the mask has planes
   for each frame, each frame is measured in its own. If it is one mask made
   from the mean over time, every frame is measured in it

2. Choose the output, channels, families, timing and summaries over time, as in
   the T-series program. None of the families is ticked to start

3. The first run installs cp_measure, if no other cp_measure program has

4. Every series is measured frame by frame


What is skipped, and named in the end-of-run window:
	-A series Setup merged from separate files, because it has no frame interval
	-In Seconds, a series whose recorded interval differs from the first one's by
	 more than 1%. Measure series with another interval in their own run
	-A series that has a different bit depth from the first, no voxel depth, no
	 calibration in microns, or no mask saved when you measure in one

The end-of-run window also counts:
	-Selections where the voxel's depth and width differ by more than 2%. Their axis
	 lengths, mass displacement, normalized moments and inertia tensor are NaN, as
	 in the Z-stacks program
	-Series that were not drift corrected on every frame. They are measured, and the
	 outline does not follow a cell that drifts


Output:
	-_Measurement - cp_measure 3D T/_cp_measure 3D T Results.csv in _FluoroMAP
	 Results, one row per selection and channel. When you measure in a mask, the
	 names include it
	-cp_measure 3D T Settings.csv beside the results, with the memory and the time
	 each frame and selection took
	-With Time traces, _cp_measure 3D T Traces.csv, every feature on every frame.
	 With Per object, _cp_measure 3D T-<mask> Objects.csv, a row per object, frame
	 and channel. Objects are not followed from frame to frame
	-The analysis apps read the results file only
