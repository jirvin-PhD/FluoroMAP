FluoroMAP Hub:
FluoroMAP Measurement processing:
NOTE: requires the AnalyzeSkeleton plugin (comes with Fiji), and the internet
once, to install Nellie (about 140 MB). All the Nellie programs share the install


Mitochondrial morphology 3D T (Nellie) measures the mitochondria Nellie finds in
3D on every frame of a time series with z, the way Mitochondrial morphology 3D
measures a z stack, and follows each readout over time.
	-Nellie: Lefebvre et al., Nellie: automated organelle segmentation,
	 tracking and hierarchical feature extraction in 2D/3D live-cell
	 microscopy, Nature Methods 22:751 (2025). Version 1.0.4, with its default
	 settings. There is nothing to tune
	-The shape and network readouts are Mitochondrial morphology 3D's, measured on
	 each frame by the same code. Every column starts with Nellie_ and ends in _3D
	-The motility readouts come from Nellie's own tracking in 3D: how fast the
	 mitochondria move through x, y and z, how fast that changes, and how each
	 branch bends and turns
	-It reads the time series with z that Segmentation saves when Save full z
	 stacks is On in Setup: Timecourse 3D Selections/ in each condition's folder
	 in _FluoroMAP Results
	-Nellie needs 3 z slices or more. A selection with fewer is skipped and named.
	 So is one too large for ImageJ's memory
	-Use confocal or deconvolved stacks only. In a widefield stack much of the
	 depth you measure is the microscope's blur
	-A series Setup merged from separate files has no frame interval, so it is
	 skipped and counted


Protocol:
1. In the FluoroMAP main menu, choose Z-stacks + T-series, then External programs,
   then Mitochondrial morphology 3D T (Nellie)

1a. "Masks", only when another measurement saved a mask with planes and
   frames for these selections
	-Measure with a mask measures the shape and network readouts over the whole
	 outline, and also inside and outside that mask on each frame. The motility
	 is measured over the whole outline only
	-Nellie finds the mitochondria over the whole outline either way. This
	 program's own Nellie_Mitochondrial_Mask is not offered

2. One window
	-Masks, the first row: a mask for each frame, the default, or one mask for
	 every frame (below)
	-Output: Population, one row per selection, which the analysis apps
	 read. Per object also writes a row per mitochondrion per frame in _Nellie
	 3D T Objects.csv, and Time traces a row per frame in _Nellie 3D T
	 Traces.csv. The apps cannot read those two files
	-Mitochondrial channel: press the channel that holds the mitochondria. The
	 frame on the right shows the channel you press
	-The readouts, each with three boxes, Total, In mask and Outside mask, then
	 the motility, its Total box alone. The camera hot pixels readout is always 0
	 here, because Nellie runs on the channel as acquired. The speed is ticked to
	 start
	-Objects on the stack's first or last plane: Measure them as found (the
	 default), or Leave their size and shape blank
	-Timing: Seconds, with the time between frames, which starts at what the
	 files record, or Frame numbers only. Nellie tracks at that interval, so its
	 speeds are per second, or per frame with Frame numbers only
	-Over time: mean, SD, lowest, highest, first, last, change and slope, a
	 column each for every readout
	-The window also says how much memory the run needs, about how many minutes it
	 takes, and how many more the motility readouts add
	-Measure, or Save masks only, which saves the masks and measures nothing

3. The first run installs Nellie, if no other Nellie program has: about 140 MB,
   once. Later runs work offline

4. Every series is measured, frame by frame. A cell of about 150 x 120 pixels and
   31 planes takes about 1 s a frame. The motility readouts add about 0.7 s a
   frame there, and about 1.5 s a frame for each million voxels on larger stacks


ONE MASK FOR EVERY FRAME. Nellie finds the mitochondria once on each series' mean
over time, and they are saved as Nellie_Mitochondrial_Mask_Fixed, the same on every
frame. The run measures nothing, so only the channel is used from the rest of the
window.
	-> Use it to measure intensity in a region that stays put. With a mask for
	   each frame, a dimming signal also shrinks the mask, so you cannot tell
	   dimmer from smaller
	-> Do not use it for counting or for shape over time
	-> A red line on the Masks row warns when a series was not registered by
	   Setup's drift correction. A structure that drifts moves out of its mask
	-> Intensity 3D T and the other Z-stacks + T-series measurements list it
	   beside the mask for each frame. Object tracking 3D T does not list it


How Nellie finds and tracks the mitochondria:
	-On each frame, Nellie finds them as Mitochondrial morphology 3D (Nellie) does
	 on a z stack, with the filter's levels and the threshold set on that frame
	 from the voxels inside the outline. See its README for what FluoroMAP changes
	-With a motility readout ticked, Nellie then tracks the mitochondria through
	 the series in 3D. Each frame's motility is the mean over the mitochondria's
	 voxels inside the outline. The last frame has no speed, and the first and last
	 have no acceleration
	-If Nellie cannot track a series, its motility readouts are NA, its other
	 readouts are measured, and the end-of-run window names it
	-If Nellie fails on a frame, for example a blank one, that frame is NA in every
	 readout and left out of every summary. The end-of-run window counts and names
	 it
	-A frame whose mask leaves no skeleton is still measured. Its length, ends,
	 junctions, branches and width are NA, and its volume, count and depth are
	 measured. The end-of-run window counts these frames


What it writes:
	-_Measurement - Nellie 3D T/_Nellie 3D T Results.csv: one row per
	 selection. For each readout ticked and each summary ticked, a column
	 such as Nellie_Mito_Count_Mean_3D or
	 Nellie_Ends_per_Mito_Length_Slope_per_min_3D, then the motility's, such
	 as Nellie_Mito_Speed_Mean_um_per_s_3D. Then Nellie_Frame_Count_3D, the
	 frames measured, Nellie_Fade_Fitted_3D and Nellie_Fade_Factor_Last_3D
	 (below), and with a motility readout ticked, Nellie_Frames_Registered_3D
	-Nellie_QC_Touches_Stack_End_Frame_Count_3D: the number of frames on which the
	 mitochondria reach the stack's first or last plane
	-Time traces: a row per frame. The motility is on each frame's Total row only
	-Per object: Mitochondrial morphology 3D's per-object rows on every frame,
	 with Frame and its time after the Label
	   MITOCHONDRIA ARE NOT FOLLOWED FROM FRAME TO FRAME. Each frame numbers its
	   own, so the same number on two frames is not the same mitochondrion. To
	   follow them, use Object tracking 3D T
	-Masks/Nellie_Mitochondrial_Mask/: each series' mitochondria on every plane
	 and frame, numbered 1 to N on each frame, as in the Per object rows. The other
	 Z-stacks + T-series measurements offer it in their Masks window. Where a run
	 saves no mask for a series, it deletes that series' mask from an earlier run,
	 and the end-of-run window counts the masks deleted
	-Diagnostics/Nellie per frame.csv, for checking a run: the number of objects
	 Nellie found on each frame, its threshold, the seconds, and the voxels removed
	 at the outline
	-The settings file beside the results: the channel, the readouts, Nellie's
	 version and settings, the memory, every count and the time it took. Repeat
	 analysis repeats a run with the same answers


How to read it:
	-A fading series: Nellie's threshold does not fall evenly with the signal, so
	 a count or a shape readout can change from brightness alone.
	 Nellie_Fade_Fitted_3D is 1 when the channel's mean inside the outline, less
	 each frame's z stack field background, fits a fading curve.
	 Nellie_Fade_Factor_Last_3D is that curve on the last frame divided by the
	 first. Read any Change or Slope beside it. A series with no field background on
	 some frame is not fitted, and the settings count it
	-Nellie's threshold can also jump between two levels from one frame to the next
	 on the same mitochondria. If a frame's volume jumps, check its threshold in
	 Diagnostics/Nellie per frame.csv
	-If a cell moved, the outline should cover everywhere it went. Setup's drift
	 correction registers the frames in x and y, but not in z. The end-of-run window
	 names any series that was not registered
	-The motility: a drifting stage adds its own motion to every voxel's speed.
	 Correct the drift in Setup first. Nellie_Frames_Registered_3D is 0 on a series
	 that was not registered on every frame, and its motility is unreliable. Drift in
	 z adds to the speed even on a registered series
	-Speeds are never exactly 0: noise alone gives a still series about a hundredth
	 of a micron per second on test stacks. The readouts within each branch remove
	 the branch's own drift, so a branch that only moves as a whole is near 0
	-Movement in z is measured coarsely when it is less than a plane a frame. On test
	 stacks two thirds of a plane a frame came out about 14% too fast, and a whole
	 plane a frame was within 2%
	-Nellie cannot see a rod sliding along its own length, because it can only match
	 a structure that moves across itself
	-The blur in z makes volumes about 3 times too large, so compare them only
	 between cells imaged with the same settings
