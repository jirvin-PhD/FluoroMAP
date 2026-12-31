FluoroMAP Hub:
FluoroMAP Measurement processing:
NOTE: every command it runs comes with Fiji, as for Mitochondrial morphology 3D.
No update site is needed.


MITOCHONDRIAL MORPHOLOGY 3D T

Finds each selection's mitochondria in 3D on every frame of a time series with z,
the way Mitochondrial morphology 3D does, and follows each readout over time.
	-Identical acquisition settings and disabled auto-set
	 exposure/detector-voltage are needed to compare images
	-NEEDS CONFOCAL OR DECONVOLVED STACKS. In a widefield stack the program
	 would measure the blur in z
	-It reads the time series with z that Segmentation saves when Save full z
	 stacks is On in Setup: Timecourse 3D Selections/ in each condition's folder
	 in _FluoroMAP Results. A selection too large for ImageJ's memory is skipped
	 and named
	-Results are one row per selection, so the analysis apps read them. Every
	 column ends in _3D. The values on each frame are saved only when you ask for
	 Time traces, and each mitochondrion only when you ask for Per object
	-A run can take minutes a selection. The window tells you about how long


THE MITOCHONDRIA ON EVERY FRAME are found and measured exactly as Mitochondrial
morphology 3D does on a single z stack, with that frame's own field background.
See its README for the steps and settings.
	-> THE THRESHOLD FOLLOWS EACH FRAME'S BRIGHTNESS. Local intensity and the
	   Mito brightness cutoff are shares of that frame's own brightest
	   mitochondria, so the same mitochondria are found as a series fades
	-> The outline is the same on every plane and frame. If a cell moved, the
	   outline should cover everywhere it went. Setup's drift correction
	   registers the frames in x and y, but not in z. The settings say how many
	   series were registered, and the end-of-run window names any that were not.
	   Those series are still measured

A SERIES SETUP MERGED FROM SEPARATE FILES IS SKIPPED, because it has no frame
interval. The end-of-run window counts them.


STEP BY STEP

1. Run Mitochondrial morphology 3D T from the main menu, with Z-stacks +
   T-series chosen as the type of data

2. When another measurement has saved a mask with planes and frames for these
   selections, "Masks" comes next (see IN MASK AND OUTSIDE MASK). This program's
   own Mitochondrial_Mask is not offered

3. The windows of Mitochondrial morphology 3D follow, showing four frames of each
   of up to 12 series: the middle frame and three drawn at random. Choose Masks
   (below) and the channel, then Smart settings or Thresholding settings. New
   selection moves to another of these frames, so check early and late frames
   before you measure. The settings you choose are used on every frame of every
   series

4. The expanded measurements window, then Measure or Save masks only. It says how
   much memory the run needs and about how many minutes it takes:
	OUTPUT        Population, the results file the apps read. Per object
	              too, a row per mitochondrion per frame. Or Time traces too,
	              a row per frame. The apps cannot read the two extra files
	READOUTS      Mitochondrial morphology 3D's, three boxes each (Total, In
	              mask, Outside mask), on each frame
	OBJECTS ON THE STACK'S FIRST OR LAST PLANE   Measure them as found (the
	              default) or Leave their size and shape blank
	TIMING        Seconds, or Frame numbers only, and the time between
	              frames, which starts at what the first series' file records
	OVER TIME     eight boxes, Mean and Slope ticked to start
   Tick at least one readout and one summary


READOUTS. See Mitochondrial morphology 3D's README for each.
	-> A blank frame has no value in any readout, is left out of every summary, and
	   is counted and named
	-> A frame whose mask leaves no skeleton is still measured. Its length, ends,
	   junctions, branches and width are NA and left out of their summaries. Its
	   volume, count and depth are measured, and it counts in Frame_Count_3D. The
	   end-of-run window counts these frames and names their series

OVER TIME, each readout ticked gets a column for each summary ticked:
	Mean, SD, Min, Max   over the frames with a value
	First, Last          the first and last frames with a value
	Change               Last minus First
	Slope                least squares against each frame's time, per minute,
	                     or per frame in Frame numbers only
	-> The columns look like Mito_Volume_Mean_um3_3D,
	   Ends_per_Mito_Length_Slope_per_min_3D and Mito_Count_First_in_<Mask>_3D
	-> Frame_Count_3D is the number of frames measured, and
	   Frame_Count_in_<Mask>_3D the frames where that part has a voxel
	-> SD, Change and Slope need two frames with a value

THE STACK-END FLAG. QC_Touches_Stack_End_Frame_Count_3D is the number of frames
on which the mitochondria reach the stack's first or last plane, so the stack may
have cut them off. The Time traces and the per-object rows have the flag frame by
frame, as QC_Touches_Stack_End_3D. The end-of-run window and the settings count
these mitochondria and name the selections.

IN MASK AND OUTSIDE MASK. With a mask that has planes and frames, the
mitochondria are still found over the whole selection on each frame. Each readout
is then measured again inside and outside that frame's mask, as in Mitochondrial
morphology 3D. A selection without the mask is skipped and named, and its own
Mitochondrial_Mask is still saved.

MITOCHONDRIAL_MASK. Every run saves the mitochondria it found, on every plane and
frame, in _Measurement - Mitochondria 3D T/Masks/Mitochondrial_Mask/, for the other
programs to measure in. The mitochondria are numbered from 1 on each frame, as in
the Per object rows. Save masks only saves the masks and measures nothing. Where a
run saves no mask for a selection, it deletes that selection's mask from an
earlier run, and the end-of-run window counts the masks deleted.

ONE MASK FOR EVERY FRAME. The setup window's Masks row chooses between a mask for
each frame, the default, and one mask for every frame. With one mask for every
frame, the windows show each series' mean over time as a z stack. The mitochondria
are found once on that mean and saved as Mitochondrial_Mask_Fixed, the same on
every frame. The expanded measurements window does not open, because the run
measures nothing.
	-> Use it to measure intensity in a region that stays put. With a mask for
	   each frame, a dimming signal also shrinks the mask, so you cannot tell
	   dimmer from smaller
	-> Do not use it for counting or for shape over time
	-> A red line on the Masks row warns when a series was not registered by
	   Setup's drift correction. A structure that drifts moves out of its mask
	-> Intensity 3D T and the other Z-stacks + T-series measurements list it
	   beside the mask for each frame. Object tracking 3D T does not list it

PER OBJECT writes _Mitochondria 3D T Objects.csv: Mitochondrial morphology 3D's
per-object rows on every frame, with Frame and its time (Time_s, or
Time_frames in Frame numbers only) after the Label.
	-> MITOCHONDRIA ARE NOT FOLLOWED FROM FRAME TO FRAME. Each frame numbers
	   its own, so mitochondrion 2 on frame 5 may not be mitochondrion 2 on
	   frame 6. To follow them, use Object tracking 3D T
	-> With Leave their size and shape blank, the row of a mitochondrion on the
	   stack's first or last plane has only its flag

	-In Seconds, a series whose frame interval differs from the first series' by
	 more than 1% is skipped and named, and its mask is still saved
	-For a selection saved before Segmentation recorded its z stack's field
	 background, the background is read around the outline in the selection's own
	 image. The end-of-run window counts and names these
	-Diagnostics/Mito morphology 3D review/ has a picture of each series' middle
	 frame with its outlines

Results are saved in _FluoroMAP Results: _Measurement - Mitochondria 3D T/
_Mitochondria 3D T Results.csv, or _Measurement - Mitochondria 3D T-<mask>/
when measured in a mask. The settings file beside it has every setting, what each
column means, the memory, every count and the time it took. Repeat analysis repeats
a run with the same answers.
