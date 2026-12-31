FluoroMAP Hub:
FluoroMAP Measurement processing:


NUCLEI 3D T

Finds the nucleus inside each selection in 3D on every frame of a time series
with z, the way Nuclei 3D does, and follows its readouts over time. Use the
nuclear / cytoplasmic ratio to follow translocation.
	-For whole cells. The program stops if the selections are nuclei. For a
	 selection that holds many cells, run Many nuclei 3D T
	-Needs a nuclear stain such as Hoechst or DAPI, and confocal or
	 deconvolved stacks, as Nuclei 3D does
	-It reads selections with both z planes and frames: Timecourse 3D
	 Selections/ in each condition's folder in _FluoroMAP Results.
	 Segmentation and Draw ROIs save them when Save full z stacks is On in
	 Setup
	-A selection is one outline, the same on every plane and every frame. If a
	 cell moves, the outline should cover everywhere it goes
	-Results are one row per selection and channel, so the analysis apps read
	 them. Every column ends in _3D, so you can combine the file with a 2D
	 time series results file in the app
	-Intensities can be compared only between images taken with identical
	 acquisition settings and with auto-set exposure/detector-voltage off


ON EVERY FRAME, THE NUCLEUS IS FOUND AS NUCLEI 3D FINDS IT, from that frame's own
z stack. README - NuclearMorphology 3D Measurement.txt explains each step.
	-> Local intensity is a percent of the nucleus's brightness on that frame,
	   so the nucleus is still found, at the same size, as the stain fades. In
	   a test, a drawn nucleus faded to 25% of its contrast was found on every
	   frame. The intensities are not corrected for fading
	-> A FRAME WITH NO NUCLEUS (none as large as the smallest nucleus, none
	   brighter than the background, or a frame that cannot be segmented) is
	   not measured: every readout is NaN on that frame and every summary
	   leaves it out. The end-of-run window counts those frames. A selection
	   with no nucleus on any frame is skipped and named
	-> THE SELECTION AND THE CYTOPLASM ARE MEASURED ON THE PLANES THE NUCLEUS
	   SPANS ON THAT FRAME, so the planes follow a nucleus that rises or sinks


STEP BY STEP

1. Run Nuclei 3D T from the FluoroMAP main menu, with Z-stacks + T-series chosen
   as the type of data

2. MASKS comes first, only when another measurement has saved masks with planes
   and frames for these selections. Nuclei 3D T's own Nuclear_Mask is not
   offered

3. Choose a mask for each frame or one mask for every frame (below), and the
   nuclear channel, beside the middle plane of a frame of a selection drawn at
   random. Then Smart settings, which works as in Nuclei 3D on one frame of one
   selection at a time, or Segmentation settings

4. Check or tune the settings in the preview window, which is Nuclei 3D's. It
   shows that frame's planes side by side. Assess different image shows another
   selection on another frame, so check faded frames too. Then Accept settings and
   measure all images

5. The readouts window, then Measure or Save masks only:
	CHANNELS      the channels the intensity readouts are measured on
	OUTPUT        Population, one row per selection and channel, or Time
	              traces too, a second file with every frame that the apps
	              cannot read
	READOUTS      three boxes each (Total, In mask, Outside mask)
	SUBTRACT BACKGROUND   subtracts each frame's z stack field background
	              from the means
	OBJECTS ON THE STACK'S FIRST OR LAST PLANE   below
	TIMING        Seconds, or Frame numbers only, and the time between frames,
	              which starts at what the first series' file records. In
	              Seconds, a series whose frame interval differs from the
	              first series' by more than 1% is skipped and named
	OVER TIME     eight summaries, Mean and Slope ticked to start
   The window says how much memory the largest selection needs, how much ImageJ
   may use, and about how long the run takes. Tick at least one readout and one
   summary, and a channel for the intensity readouts


THE READOUTS on each frame are Nuclei 3D's (see its README): the nucleus's
volume, surface area, three axes, sphericity and solidity, the object count, the
volumes and volume fractions of the regions, the nuclear / cytoplasmic ratio, and
each region's mean intensity and integrated density, their fractions and the means
over the selection's.
	-> Where a region has no voxels on a frame in a part that has some, its
	   volume, volume fraction, integrated density and its fraction are 0,
	   and its means, the ratio and the nucleus's shape are NaN
	-> The microscope's blur in z makes a nucleus measure taller than it is.
	   Compare nuclei only within one set of images taken the same way

OVER TIME, each readout, region and part ticked gets a column for each summary
ticked: Mean, SD (over n - 1), Min, Max, First and Last (the first and last frames
with a value), Change (Last minus First) and Slope (least squares against each
frame's time, per minute, or per frame with frame numbers only). A frame with no
value is left out of every summary. The summary goes before the unit and the part
after it:
Nucleus_Volume_Mean_um3_3D,
Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio_Slope_in_<mask>_per_min_3D.
Frame_Count_3D is the number of frames measured (those with a nucleus), and
Frame_Count_in_<mask>_3D and Frame_Count_outside_<mask>_3D count those with a
voxel in each part.

A NUCLEUS ON THE STACK'S FIRST OR LAST PLANE on a frame may have been cut off by
the stack. The readouts window's row says what to do with it:
	Measure them as found       the default
	Leave their size and shape blank   its volume and every shape readout
	              are NaN on that frame and left out of their summaries
QC_Touches_Stack_End_Frame_Count_3D is the number of frames on which the nucleus
reaches the first or last plane. In the traces file, QC_Touches_Stack_End_3D is 1
on each of those frames. The end-of-run window and the settings count the frames
and name the selections either way.

IN MASK AND OUTSIDE MASK. With a mask that has planes and frames, the nucleus is
still found over the whole selection on each frame. Each readout is then measured
again on the part of the selection inside that frame's mask and on the part
outside it. A selection without the mask is skipped and named, and its own
Nuclear_Mask is still saved.

NUCLEAR_MASK WITH PLANES AND FRAMES. Every run saves the nucleus it found on each
frame, label 1 on every plane it reaches and 0 on a frame with none, in
_Measurement - Nuclei 3D T/Masks/Nuclear_Mask/, for the other programs to measure
in. Save masks only saves the masks and measures nothing. Where a run saves no
mask for a selection, it deletes that selection's mask from an earlier run, and
the end-of-run window counts the masks deleted.

ONE MASK FOR EVERY FRAME. The first row of the Nuclei 3D T window, Masks, chooses
between a mask for each frame, the default, and one mask for every frame. With one
mask for every frame, the preview window shows each selection's mean over
time as a z stack. The nucleus is found once on that mean and saved as
Nuclear_Mask_Fixed, the same on every frame. There is no readouts window, because
the run measures nothing.
	-> Use it to measure intensity in a region that stays put. With a mask for
	   each frame, a dimming signal also shrinks the mask, so you cannot tell
	   dimmer from smaller
	-> Do not use it for counting or for shape over time
	-> A red line on the Masks row warns when a series was not registered by
	   Setup's drift correction. A structure that drifts moves out of its mask
	-> Intensity 3D T and the other Z-stacks + T-series measurements list it
	   beside the mask for each frame. Object tracking 3D T does not list it

THE BACKGROUND is the field background of each frame's z stack: the most common
value outside every outline of the field and a 4 um margin around them, over
every plane.
	-The box appears only when the first selection has a background on every
	 channel and frame
	-With it ticked, a selection whose background cannot be read on some frame
	 of a channel measured is skipped and named, and its mask is still saved
	-For a selection saved before Segmentation recorded this background, it is
	 read around the outline in the selection's own image, and the end-of-run
	 window counts and names these

MEMORY. A selection that needs more memory than ImageJ can use is skipped and
named, with what it needs. To give ImageJ more, use Edit > Options > Memory &
Threads. As a guide to time, HeLa cells with 31 planes and three channels took
about a third of a second per frame.

FRAMES REGISTERED. The settings say how many series were registered by Setup's
drift correction, and the end-of-run window says when any was not registered on
every frame. Those series are still measured.


Results are saved in _FluoroMAP Results: _Measurement - Nuclei 3D T/_Nuclei 3D
T Results.csv, or _Measurement - Nuclei 3D T-<mask>/ when measured in a mask. The
settings file beside it has every setting, what each column means, the memory,
the time and every count of selections and frames. Time traces writes _Nuclei 3D T
Traces.csv there too. Repeat analysis repeats a run with the same answers. An
analysis made when this program used an automatic threshold is repeated with the
nucleus finder at its default settings and that analysis's size cutoff, and the
end-of-run window says its volumes and shapes will not match.


Read the end-of-run window's notes when the program finishes:
	-Selections skipped, and why: too large for memory, another frame interval,
	 no nucleus on any frame, no mask, no readable background. Series Setup
	 merged from separate files are counted. They have no frame interval, so
	 they are skipped
	-The frames with no nucleus, and with more than one nuclear object
	-The frames whose nucleus reached the stack's first or last plane
	-Series not registered on every frame
	-Any MISMATCH: the numbers of files found, selections visited and rows
	 written do not agree. Do not upload that run's results
