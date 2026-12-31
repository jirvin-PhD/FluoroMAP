FluoroMAP Hub:
FluoroMAP Measurement processing:
NOTE: requires the AnalyzeSkeleton plugin (comes with Fiji), and the internet
once, to install Nellie (about 140 MB)


Mitochondrial morphology T (Nellie) measures the mitochondria Nellie finds on
every frame of a time series, the way Mitochondrial morphology measures a
selection, and follows each readout over time.
	-Nellie: Lefebvre et al., Nellie: automated organelle segmentation,
	 tracking and hierarchical feature extraction in 2D/3D live-cell
	 microscopy, Nature Methods 22:751 (2025). Version 1.0.4, with its default
	 settings. There is nothing to tune
	-The shape and network readouts are Mitochondrial morphology's, measured on
	 each frame by the same code. Every column starts with Nellie_
	-The motility readouts come from Nellie's own tracking: how fast the
	 mitochondria move, how fast that changes, and how each branch bends and
	 turns
	-It reads the time series Segmentation saves for images with frames
	 (Timecourse Selections), but not FRAP series
	-A series Setup merged from separate files has no frame interval, so it is
	 skipped and counted. Timecourse measures it


Protocol:
1. In the FluoroMAP main menu, choose T-series, then External programs, then
   Mitochondrial morphology T (Nellie)

1a. "Masks", only when another measurement saved a mask with frames for
   these series
	-Measure with a mask measures the shape and network readouts over the
	 whole outline, and also inside and outside that mask on each frame. The
	 motility is measured over the whole outline only
	-Nellie finds the mitochondria over the whole outline either way

2. One window
	-Masks, the first row: a mask for each frame, the default, or one mask for
	 every frame (below)
	-Output: Population, one row per series, which the analysis apps read.
	 Per object also writes a row per mitochondrion per frame in _Nellie T
	 Objects.csv, and Time traces a row per frame in _Nellie T Traces.csv. The
	 apps cannot read those two files
	-Mitochondrial channel: press the channel that holds the mitochondria. The
	 frame on the right shows the channel you press
	-The readouts, each with its boxes: Mitochondrial morphology's, then the
	 motility (its Total box alone). The headline readouts and the speed are
	 ticked to start
	-Timing: Seconds, with the time between frames, which starts at what the
	 files record, or Frame numbers only. Nellie tracks at that interval, so its
	 speeds are per second, or per frame with Frame numbers only
	-Over time: mean, SD, lowest, highest, first, last, change and slope, a
	 column each for every readout
	-Measure, or Save masks only, which saves the masks and measures nothing

3. The first run installs Nellie: about 140 MB, once. Later runs work offline

4. Every series is measured. On a HyPer7 cell a frame takes about 0.7 s without
   the motility and about 2.7 s with it


ONE MASK FOR EVERY FRAME. Nellie finds the mitochondria once on each series' mean
over time, and they are saved as Nellie_Mitochondrial_Mask_Fixed, the same on every
frame. The run measures nothing, so the rest of the window is not used.
	-> Use it to measure intensity in a region that stays put, such as a sensor
	   inside mitochondria. With a mask for each frame, a dimming signal also
	   shrinks the mask, so you cannot tell dimmer from smaller
	-> Do not use it for counting or for shape over time
	-> A red line on the Masks row warns when a series was not registered by
	   Setup's drift correction. A structure that drifts moves out of its mask
	-> Intensity T and the other time-series measurements list it beside the
	   mask for each frame. Object tracking does not list it


What it writes:
	-_Measurement - Nellie T/_Nellie T Results.csv: one row per series. For
	 each readout ticked and each summary ticked, a column such as
	 Nellie_Mito_Count_Mean or Nellie_Mito_Speed_Slope_um_per_s_per_min. Then
	 Nellie_Frame_Count, the frames measured, Nellie_Fade_Fitted and
	 Nellie_Fade_Factor_Last (below), and with a motility readout ticked,
	 Nellie_Frames_Registered
	-Per object: _Nellie T Objects.csv (or _Nellie T-<mask> Objects.csv), a row
	 per mitochondrion on every frame, with Frame and its time (Time_s, or
	 Time_frames with Frame numbers only) after the Label. With a mask, Part says
	 where each lies on that frame: In mask, Outside mask, or Both. A frame where
	 nothing is found has no rows, and there is no motility column
	   MITOCHONDRIA ARE NOT FOLLOWED FROM FRAME TO FRAME. Each frame numbers its
	   own, so the same number on two frames is not the same mitochondrion. To
	   follow them, use Object tracking
	-Time traces: _Nellie T Traces.csv, a row per series and frame, and with a mask
	 a row for each part
	-Masks/Nellie_Mitochondrial_Mask/: each series' mitochondria on every frame,
	 numbered 1 to N on each frame, as in the Per object rows. The other T-series
	 measurements offer it in their Masks window, and Object tracking reads it.
	 Where a run saves no mask for a series, it deletes that series' mask from an
	 earlier run, and the end-of-run window counts the masks deleted
	-Diagnostics/Nellie per frame.csv, for checking a run: the number of objects
	 Nellie found on each frame and its threshold inside the outline and over the
	 whole image


How to read it:
	-A fading series: Nellie's threshold does not fall evenly with the signal, so
	 a count or a shape readout can change from brightness alone.
	 Nellie_Fade_Fitted is 1 when the channel's mean inside the outline, less its
	 field background, fits a fading curve. Nellie_Fade_Factor_Last is that curve
	 on the last frame divided by the first. Read any Change or Slope beside it.
	 The settings file says how much fading alone changed Nellie's count on test
	 cells
	-The motility: a drifting stage adds its own motion to every pixel's speed.
	 Correct the drift in Setup first. Nellie_Frames_Registered is 0 on a series
	 that was not registered on every frame, and its motility is unreliable
	-Speeds are never exactly 0: noise alone gives a still series a few hundredths
	 of a micron per second. The readouts within each branch remove the branch's
	 own drift, so a branch that only moves as a whole is near 0
	-The last frame has no speed, because no frame follows it
	-Nellie cannot see a rod sliding along its own length, because it can only
	 match a structure that moves across itself
	-Nellie's smoothing uses the whole image, so a bright structure within about
	 1.2 um outside the outline can still change the mask inside it. Every pixel
	 measured is inside the outline


Not measured here:
	-Fission and fusion counts
	-Nellie's own angular velocity, which is measured around the image's corner,
	 so it changes with where the image was cut
	-Z-stacks over time. Mitochondrial morphology 3D T (Nellie) measures them
