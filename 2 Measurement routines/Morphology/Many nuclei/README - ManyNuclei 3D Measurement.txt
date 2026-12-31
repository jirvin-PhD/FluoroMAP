FluoroMAP Hub:
FluoroMAP Measurement processing:


MANY NUCLEI 3D

Finds every nucleus in 3D inside each selection, through every plane of its z
stack, then counts and measures them. It is for a selection that holds many
cells: an organoid, an embryo, a colony, a tissue column or a multinucleated
cell. For a selection that is one cell, run Nuclei 3D.
	-Draw each organoid as a selection of its own, and its row is that organoid
	-The program stops if the selections are nuclei, since each holds only one
	-Needs a nuclear stain such as Hoechst or DAPI, and confocal or
	 deconvolved stacks. In a widefield stack the nuclei are blurred so far
	 in z that the program would measure the blur
	-It reads the selections Segmentation saves with every plane of their z
	 stack: 3D Selections/ in each condition's folder in _FluoroMAP Results.
	 For projected selections, use Many nuclei
	-Results are one row per selection and channel measured, so the analysis
	 apps read them. Every column ends in _3D, so the app can combine a 2D and
	 a 3D results file
	-Intensities can be compared only between images taken with identical
	 acquisition settings and with auto-set exposure/detector-voltage off


HOW THE NUCLEI ARE FOUND
	-> The program compares each voxel with the mean of its surroundings, over
	   a neighborhood deeper than the stack, then splits touching nuclei at
	   the neck that joins them
	-> The nuclei are found over the selection's whole box, then cut to its
	   outline. Everything is measured inside the outline, through every plane
	-> Camera hot pixels, which show as bright columns through every plane, are
	   repaired first in the nuclear channel, using the z stack's field
	   background. Without a background they are not repaired, and the
	   end-of-run window names the selection. Intensities are measured on the
	   original voxels
	-> A hole inside a nucleus is filled, plane by plane. A gap open to its edge
	   is filled only where it is clearly brighter than the z stack's field
	   background, and never when there is no background
	-> THE NUCLEI ARE NUMBERED THROUGH THE IMAGE: a second selection in the
	   same image continues after the first one's nuclei, so no two nuclei
	   of an image share a number


STEP BY STEP

1. Run Many nuclei from the main menu, with Z-stacks chosen as the type of data

2. Choose how the nuclei are found: Thresholding (the method above, and the
   default), Cellpose-SAM or cyto3 (see UNDER CELLPOSE, below)

3. If another measurement has saved a z-stack mask for these selections,
   "Masks" comes next. Many_Nuclei_Mask is not offered

4. Choose the nuclear channel, beside the middle plane of a selection, then
   Smart settings or Segmentation settings

5. Tune the settings in the preview window, then Accept settings and measure all
   images

6. In the readouts window, choose these, then Measure or Save masks only:
	CHANNELS      the channels the intensity readouts are measured on
	READOUTS      three boxes each (Total, In mask, Outside mask)
	SUBTRACT BACKGROUND   subtracts the field background of each selection's
	              z stack from the means. Offered when the first selection
	              has a background on every channel
	OBJECTS ON THE STACK'S FIRST OR LAST PLANE   see below


THE PREVIEW WINDOW, beside the selection's planes with every nucleus filled in
magenta and a gap where two meet:
	LOCAL INTENSITY     (6) how much brighter than its surroundings a voxel
	              must be to count as a nucleus. Raise it if haze or
	              cytoplasm comes in, lower it if dim nuclei are lost
	SMOOTHING           (4 px) the radius of a filter that smooths the nuclei's
	              edges in 3D. 0 is off. A large radius splits flat nuclei
	              and joins crowded ones
	NUCLEUS SPLIT       (0.5 um) how much thicker a nucleus's middle must be
	              than the neck it shares with a neighbor for the two to be
	              split. Lower splits more. 0 is off
	SMALLEST NUCLEUS    (123.6 um3) the smallest object kept as a nucleus
	LEAVE OUT NUCLEI CUT BY THE SELECTION'S EDGE   off to start: only the part
	              of the nucleus inside the outline is measured, and the
	              nucleus is flagged. On leaves it out
The window counts the nuclei, the ones the outline cuts and the ones on the
stack's first or last plane. Tune until every nucleus is filled once.
Hide nuclei shows the nuclear channel alone, and Re-render overlay finds the
nuclei again at the settings typed.

SMART SETTINGS, from the setup window or the preview window's button, works
on the selection shown. The first round shows it at Local intensity 1.5, 3, 6,
12, 24 and 48. Each page has a letter and its count of nuclei, and doesn't say
its settings. On a page:
	REFINE THRESHOLD    try Local intensities either side of the page's
	SPLIT MORE          try a smaller Nucleus split. Shows only pages with
	              more nuclei
	SPLIT LESS          try a larger one. Shows only pages with fewer
	SMOOTHING           type a value, used from the next render
	NEW SELECTION       the same round on another selection
	ACCEPT THIS PAGE    opens the preview window on its settings

UNDER CELLPOSE the nuclei are Cellpose's, found in true 3D over the selection's
box through every plane of the nuclear channel, with its hot pixels repaired.
The smallest nucleus, the cut to the outline, the edge rule, the numbering, the
readouts and the nucleus results file are the same. Cellpose fills each
nucleus's holes itself.
	CELLPOSE-SAM   the newest Cellpose model. A selection can take minutes
	              to hours
	CYTO3          the previous Cellpose model, about twice as fast. In a grainy
	              z stack it can outline noise as nuclei, far more often than
	              Cellpose-SAM does
	-> The first run downloads and installs Cellpose, one time only. The Log
	   says how large the download is. After that Cellpose starts once a run,
	   straight after the first window
	-> The run uses one nucleus size, in microns, for every selection, as in
	   Many nuclei. It is measured on the brightest plane of up to ten
	   selections
	-> Before each selection the run checks that the computer has enough free
	   memory for its z stack. If not, it stops and names the selection. Close
	   other programs, draw smaller selections or choose Thresholding
	-> The setup window has Continue only, with no Smart settings
	-> THE PREVIEW WINDOW has Smallest nucleus and the edge box, with a
	   line naming the model and its size, and adds:
	FLOW SMOOTHING ACROSS   (0.22 um) and
	FLOW SMOOTHING IN Z     (0.4 um) how far Cellpose's flows are smoothed
	              before the nuclei are built from them. More keeps haze
	              from becoming nuclei, too much joins neighbors, and in a
	              nearly empty z stack more can turn noise into nuclei. 0 is
	              off
	   Re-render overlay applies them without running Cellpose's network again
	-> Cellpose can find a nucleus where there is only noise, so one no
	   brighter than the background is left out. The preview window and
	   the end-of-run window say how many. Without a field background none
	   are left out
	-> Cellpose's own settings are fixed. The settings file names the model,
	   its software, the size, the plane it was measured on, the device it
	   ran on, the time it took and the papers to cite


READOUTS, one row per selection per channel measured, with each part's nuclei
taken together:
	Nuclei_Count_3D             how many nuclei the selection holds. With
	              each organoid its own selection, the nuclei per organoid
	Nuclei_Mean_ and Median_Volume_um3_3D   the mean and the median of their
	              whole volumes
	Nuclei_Total_Volume_um3_3D  their voxels times a voxel's volume
	Nuclei_Mean_Intensity_3D    over every nucleus's voxels
	In a mask, such as an organoid's body, also:
	Nuclei_Volume_Fraction_3D   the share of the region the nuclei fill
	Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio_3D   the nuclei's mean over
	              the mean of the rest of the region
	-> With a mask, a nucleus counts in each part it has a voxel in, with its
	   whole volume in the mean and the median. A selection without the mask
	   is skipped and named, and its nuclei are still saved
	-> A part with no nucleus has a count and a total volume of 0, and its
	   means are NaN. A selection with no nucleus at all is skipped and named

A NUCLEUS ON THE STACK'S FIRST OR LAST PLANE may have been cut off by the stack.
The last row of the readouts window, Objects on the stack's first or last plane,
says what to do with it:
	Measure them as found       the default: every readout as found
	Leave their size and shape blank   its volume and shape are NaN in the
	              nucleus results file, and it is left out of the mean and
	              median volume. It is still counted
Either way QC_Touches_Stack_End_3D is 1 for it in the nucleus results file, and
the end-of-run window and the settings count it.

THE Z STACK'S AXIAL BLUR. A confocal blurs about three times more in z than in
the plane, and nothing here corrects for it, so nuclei measure taller than they
are. Compare volumes only within one set of images taken the same way.

A LIMIT. Two nuclei of the same brightness that overlap by a micron, with no
darker seam between them, stay one nucleus.


THE NUCLEUS RESULTS FILE, _Many nuclei 3D Nucleus Results.csv beside the
results (_Many nuclei 3D-<mask> Nucleus Results.csv in a mask), has a row per
nucleus per channel measured. Selection is the nucleus's number, its label in
Many_Nuclei_Mask, and Object is Nucleus. Then come its volume, surface area,
three axes, sphericity and solidity, its centroid in microns, its mean intensity
and integrated density, QC_Touches_Selection_Edge and QC_Touches_Stack_End_3D,
and with a mask the share of its voxels inside the mask.
	-> Measurement processing reads the nuclei as it reads cells, pooled
	   within a condition across its selections. To analyze one organoid's
	   nuclei on their own, give each organoid a condition folder of its own
	-> Load from folder asks which results to load when the folder holds
	   more than one kind: Cells, Nuclei or Other
	-> Load this file on its own. It cannot be combined with the selections'
	   results, and two nucleus files can be combined only when they come from
	   one Many nuclei run
	-> Save masks only writes no nucleus file. One from an earlier run stays
	   where it is, and the end-of-run window says so

MANY_NUCLEI_MASK, A Z STACK. Every run saves every nucleus, labeled with its
number through the image, in _Measurement - Many nuclei 3D/Masks/
Many_Nuclei_Mask/. Another measurement made in this mask offers Per object.
Puncta count 3D made in it also writes the puncta of each nucleus in a nucleus
results file of its own, and counts each punctum in the nucleus its center is
in. Save masks only saves the masks and measures nothing.
	-> Where a run finds no nucleus in a selection, it deletes that selection's
	   mask from an earlier run, and the end-of-run window counts the masks
	   deleted

With Subtract background ticked, a selection with no readable background on a
measured channel is skipped and named, and its mask is still saved. A selection
made before Segmentation recorded the z stack's field background uses the
background in its own box outside the outline, and is counted and named. A
selection with a different voxel size from the first is measured with its own,
and is counted. A selection with no pixel size in microns or no z step stops the
run.

Results are saved in _FluoroMAP Results: _Measurement - Many nuclei 3D/_Many
nuclei 3D Results.csv, or _Measurement - Many nuclei 3D-<mask>/ when measured in
a mask, with the settings file beside it: every setting, what each column means,
and every count. Repeat analysis repeats a run with the same answers.
