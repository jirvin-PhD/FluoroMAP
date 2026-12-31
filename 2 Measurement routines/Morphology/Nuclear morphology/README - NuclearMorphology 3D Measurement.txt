FluoroMAP Hub:
FluoroMAP Measurement processing:


NUCLEI 3D

Finds the nucleus inside each selection in 3D, through every plane of its z
stack, and measures its volume and 3D shape and, on the channels you choose, the
nucleus against the cytoplasm. For a selection that holds many cells, such as an
organoid, run Many nuclei 3D, which finds every nucleus in it.
	-For whole cells. The program stops if the selections are nuclei, since there
	 is no cytoplasm around them
	-Needs a nuclear stain such as Hoechst or DAPI, and confocal or
	 deconvolved stacks. In a widefield stack the nucleus is blurred so far
	 in z that the program would measure the blur
	-It reads the selections Segmentation saves with every plane of their z
	 stack: 3D Selections/ in each condition's folder in _FluoroMAP Results.
	 For projected selections, use Nuclei
	-Results are one row per selection and channel measured, so the analysis
	 apps read them. Every column ends in _3D, so you can combine a 2D and a
	 3D results file in the app
	-Intensities can be compared only between images taken with identical
	 acquisition settings and with auto-set exposure/detector-voltage off


HOW THE NUCLEUS IS FOUND. FluoroMAP's nucleus finder, the one Many nuclei 3D uses,
adapted to one nucleus:
	-> Camera hot pixels are repaired first in the nuclear channel, because a
	   hot pixel inside the nucleus would join it up and down the whole stack.
	   This needs the z stack's field background, and the end-of-run window
	   names any selection without one. The intensities are measured on the
	   original voxels
	-> The program measures how bright and how wide this selection's own nucleus
	   is. A nucleus no brighter than the field background is not a nucleus
	-> Each voxel is compared with the average around it, over a volume 1.5
	   times as wide as the nucleus. It is kept when it stands above that
	   average by Local intensity's percent of the nucleus's brightness. So a
	   dim nucleus and a bright one of the same size measure the same volume
	-> Small gaps are bridged, the edge is smoothed, holes are filled, so a
	   dark nucleolus counts as nucleus, and touching nuclei are separated when
	   Nucleus split is on
	-> The objects are cut to the outline on every plane, and any smaller than
	   the smallest nucleus are dropped. Voxels that touch at a face, an edge
	   or a corner belong to one object
	-> THE LARGEST OBJECT IS THE NUCLEUS. The others are left out of the
	   nucleus and the cytoplasm, and Nucleus_Object_Count_3D says how many
	   objects there were. A selection with no object is skipped and named


THE SELECTION AND THE CYTOPLASM ARE MEASURED ON THE PLANES THE NUCLEUS SPANS,
from its first plane to its last. A 3D selection is its 2D outline through every
plane of the stack, so the planes above and below the cell would otherwise count
the medium as cytoplasm.
	-> The planes are the same on every channel
	-> Cytoplasm above or below the nucleus's planes is not measured
	-> Some medium over the cell's thin edge is included, because the outline
	   is the cell's footprint and not its shape in 3D


STEP BY STEP

1. Run Nuclei 3D from the main menu, with Z-stacks chosen as the type of data

2. When another measurement has saved a z-stack mask for these selections,
   "Masks" comes next (see IN MASK AND OUTSIDE MASK). Nuclei 3D's own
   Nuclear_Mask is not offered

3. Choose the nuclear channel, beside the middle plane of a selection. Then
   Smart settings or Segmentation settings

   SMART SETTINGS shows one Local intensity per page, the nucleus outlined on
   several planes, from the side and in 3D, without saying which setting is
   which. Go to the page that fits best and press Refine threshold for closer
   settings around it, Split more when the nucleus is joined to a neighbor's,
   or Split less when it is cut in two. New selection tries the settings on
   another selection. Accept this page opens the preview window on that
   page's settings

4. Check or tune the settings in the preview window, beside the selection:
	Local intensity     %, default 15: how far a voxel must stand above its
	                    surroundings, as a percent of the nucleus's own
	                    brightness. Raise it for a tighter outline, lower it for
	                    a looser one or a dim nucleus
	Smoothing           px, default 4: smooths the outline's edge. 0 is off
	Nucleus split       um, default 0, which is off: separates touching nuclei
	                    at a neck. The lower the value, the more it splits.
	                    Leave it off for lobed nuclei
	Smallest nucleus    um3, default 65, a ball whose widest section is Nuclei's
	                    20 um2: the smallest object kept
   The preview shows the selection's planes side by side, each numbered: the
   nucleus filled in magenta, the selection's edge in yellow, and on the first
   plane a cyan circle for the smallest nucleus (the widest section of a ball that
   size). The planes from just before the nucleus to just after it are shown, up
   to 30. The count should be 1, and the window says which planes the nucleus
   spans
	Re-render overlay       finds the nucleus again at the settings typed
	Hide nucleus            shows the nuclear channel alone, until pressed again
	Assess different image  another selection at the same settings
	Smart settings          searches from this selection and these settings
	Accept settings and measure all images   goes on to the readouts window

5. The readouts window, then Measure or Save masks only:
	CHANNELS      the channels the intensity readouts are measured on
	READOUTS      three boxes each (Total, In mask, Outside mask)
	SUBTRACT BACKGROUND   subtracts each z stack's field background from the
	              means. Offered when the first selection has a background on
	              every channel
	OBJECTS ON THE STACK'S FIRST OR LAST PLANE   below
   Tick at least one readout, and a channel for the intensity readouts


READOUTS (each region is the selection, Selection_, its nucleus, Nucleus_, or
its cytoplasm, Cytoplasm_):
	Nucleus_Volume_um3_3D       its voxels times a voxel's volume
	Nucleus_Surface_Area_um2_3D its boundary counted along 13 directions
	Nucleus_Major_, Middle_ and Minor_Axis_um_3D   the full lengths of the
	              three axes of the ellipsoid that best fits it, longest first
	Nucleus_Object_Count_3D     the nuclear objects found
	Selection_ and Cytoplasm_Volume_um3_3D, Nucleus_ and
	Cytoplasm_Volume_Fraction_3D   on the nucleus's planes
	Nucleus_Sphericity_3D       1 for a ball, lower for any other shape
	Nucleus_Solidity_3D         its volume over its convex hull's, 1 for any
	              convex nucleus
	QC_Touches_Stack_End_3D     1 when the nucleus reaches the stack's first
	              or last plane, so the stack may have cut it off
	Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio_3D   the nucleus's mean
	              over the cytoplasm's
	..._Mean_Intensity_3D, ..._Integrated_Density_3D, their fractions and
	the means over the selection's, as in Nuclei
	-> Where a region has no voxels in a part that has some, its volume,
	   volume fraction, integrated density and its fraction are 0, and its
	   means, the ratio and the nucleus's shape are NaN

A NUCLEUS ON THE STACK'S FIRST OR LAST PLANE may have been cut off by the stack.
The readouts window's last row, Objects on the stack's first or last plane, says
what to do with it:
	Measure them as found       the default
	Leave their size and shape blank   its volume and every shape readout
	              are NaN. Its intensities, the ratio, the selection's and the
	              cytoplasm's volumes, the fractions and the count are still
	              measured
Either way QC_Touches_Stack_End_3D is 1 for it, and the end-of-run window and the
settings count and name it.

A SMALL NUCLEUS. In tests on drawn shapes, every shape readout was within 5% of
the known value when the longest semi-axis was at least 8 pixels with a z step up
to the pixel size, 12 pixels with a z step up to twice it, and 16 beyond (tested
up to three times). A smaller nucleus is still measured, and the end-of-run
window counts and names it.

THE Z STACK'S AXIAL BLUR. A confocal blurs about three times more in z than in
the plane, and nothing here corrects for it:
	-> The nucleus measures taller than it is, which affects its volume, surface
	   area, minor axis and sphericity. Compare nuclei only within one set of
	   images taken the same way
	-> Two nuclei closer in z than the blur are found as one object

IN MASK AND OUTSIDE MASK. With a z-stack mask another measurement saved
(Mitochondria 3D, Puncta 3D or another structure in 3D), the nucleus is still
found over the whole selection. Each readout is then measured again on the part
of the selection inside the mask and on the part outside it. A shape readout
there is the shape of the piece of the nucleus in that part, with separate pieces
measured as one. A selection without the mask is skipped and named, and its own
Nuclear_Mask is still saved.

NUCLEAR_MASK, A Z STACK. Every run saves the nucleus it measured on every plane,
label 1, in _Measurement - Nuclei 3D/Masks/Nuclear_Mask/, for the other programs
to measure in. With one nucleus per selection, a program measuring in it offers
no Per object. Save masks only saves the masks and measures nothing. Where a run
saves no mask for a selection, it deletes that selection's mask from an earlier
run, and the end-of-run window counts the masks deleted.


	-A selection without a micron pixel size or a z step stops the run
	-With Subtract background ticked, a selection whose background cannot be
	 read on a channel measured is skipped and named, and its mask is still
	 saved
	-For a selection saved before Segmentation recorded its z stack's field
	 background, the background is read around the outline in the selection's
	 own image. The end-of-run window counts and names these
	-A selection with a different voxel size from the first is measured with
	 its own, and counted

Results are saved in _FluoroMAP Results: _Measurement - Nuclei 3D/_Nuclei 3D
Results.csv, or _Measurement - Nuclei 3D-<mask>/ when measured in a mask. The
settings file beside it has every setting, what each column means, and every
count. Repeat analysis repeats a run with the same answers. An analysis made when
this program used an automatic threshold is repeated with the nucleus finder at
its default settings and that analysis's size cutoff, and the end-of-run window
says its volumes and shapes will not match.
