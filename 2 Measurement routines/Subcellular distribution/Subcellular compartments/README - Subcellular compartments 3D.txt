FluoroMAP Hub:
FluoroMAP Measurement processing:


OTHER STRUCTURE 3D

Other structure 3D finds one structure you name in 3D, through every plane of each
selection, and measures it over its voxels
	-To be quantitative, acquisition settings must be identical, and auto-exposure
	 and auto-detector-voltage must be off
	-Use confocal or deconvolved stacks. On a widefield stack much of the light in
	 each plane is blur from above and below, and a 3D threshold measures that
	 blur
	-It reads the 3D Selections folder in each condition, which Segmentation and
	 Draw ROIs write for z stacks when Save full z stacks is On in Setup. Other
	 structure measures 2D selections
	-The results have one row per selection and channel measured. Every column
	 name ends in _3D, so the 2D and 3D results can be merged in the app
	-It measures one structure per run. ER's folder is _Measurement - ER 3D


THE SELECTION IS ITS OUTLINE THROUGH EVERY PLANE of its z stack, including the
planes above and below the cell. The threshold uses only the voxels inside the
outline, and anything found outside it is removed.

HOW THE STRUCTURE IS FOUND. The settings are Other structure's, in 3D:
	-GLOBAL is an automatic threshold over the voxels inside the
	 outline, multiplied by Threshold strictness
	-LOCAL, the default, compares each voxel with its neighborhood in
	 3D. A voxel must be Local intensity noise widths brighter than its
	 neighborhood, and Brightness floor noise widths above the z stack's field
	 background. The noise width is the background's
	-Camera hot pixels are repaired first, in the channel the structure is found
	 on. If the background could not be read, they are not repaired, and Local
	 uses the selection's own median and spread instead. The end-of-run window
	 names those selections
	-If a selection's own noise is more than 12 times the background's, Local
	 intensity is counted in the selection's own noise width, and the end-of-run
	 window names it. This can happen when the background read is the detector's
	 dark level
	-Local also trims the blur around bright objects. A voxel is kept only where
	 it is at least 40% as far above its local mean as the brightest voxel within
	 0.35 um. In tests on drawn objects, this kept the volume within 6% from 16 to
	 64 noise widths of brightness and within 10% of the true volume. It has no
	 effect when your pixels are larger than 0.35 um, as in most organoid images
	-Local also finds a body that fills most of its selection, such as an
	 organoid, at the default Local intensity. In a very dim image (about one
	 photon a voxel) it finds only a sliver of the body. Use Global there
	-The rolling ball and Smoothing work plane by plane. The pre-threshold blur is
	 in 3D. Smoothing is 1 px to start, because 2 px can erase thin tubules and
	 small objects
	-Fill interior holes fills only spaces enclosed in 3D, such as the inside of a
	 hollow object
	-The size cutoff is in cubic microns. Voxels touching at a face, an edge or a
	 corner are one object
	-Largest object only, off to start, keeps only the largest object in each
	 selection. Use it for a structure that is one body, such as an organoid


STEP BY STEP

1. Run Other structure 3D from the main menu: Measurement selection, Z-stacks,
   Other structure (under Thresholding measurements). Name the structure and
   choose its channel, which is shown on the middle plane of a selection. The
   rules for the name are in Other structure's README (README.txt in this folder)

2. The Masks window comes next, only when another measurement has saved masks with
   z planes for these selections (see IN MASK AND OUTSIDE MASK). This structure's
   own mask is not offered

3. Set the threshold on its preview. The slider under the picture goes through the
   planes: the structure in magenta, the selection in yellow, and the size cutoff
   as a cyan circle (the widest section of a ball that size). It opens on the
   plane with the most structure, and the first position, All planes, shows every
   plane at once. The plane is seen from above (x, y). The side view under it
   (x, z) shows one line of the selection through every plane, so you can see how
   far the structure reaches in z. The white marks show where the side view is
   cut, and which plane you are on. Press
   Local or Global to choose the threshold, Re-render overlay after changing a
   setting, or Assess different image for another selection, then Accept settings
   and measure all images

4. In the readouts window, choose what to save, then press Measure or Save masks only:
	OUTPUT        Population writes the results file the apps read. Per object
	              also writes a row per object, which the apps cannot read
	READOUTS      sixteen, with three boxes each (Total, In mask, Outside mask)
	CHANNELS      the channels to measure the intensity readouts on
	SUBTRACT BACKGROUND   subtracts the field background of each selection's z
	              stack from the intensity readouts. It is shown when the first
	              selection's background could be read
	OBJECTS ON THE STACK'S FIRST OR LAST PLANE   Measure them as found (the
	              default) or Leave their size and shape blank
   If no readout is ticked, or an intensity readout is ticked with no channel, the
   window comes back with a red line. Volume, QC_Touches_Stack_End_3D and the four
   intensity readouts are ticked to start


READOUTS, for the selection (Selection_) or the structure in it (<Name>_):
	<Name>_Volume_um3_3D and Selection_Volume_um3_3D   volume in cubic microns
	THE SHAPE OF THE WHOLE STRUCTURE, unticked to start, with all its
	pieces taken together as one object:
	<Name>_Surface_Area_um2_3D  its surface, including the wall of any cavity
	<Name>_Major_Axis_um_3D, <Name>_Middle_Axis_um_3D, <Name>_Minor_Axis_um_3D
	              the full axes of the ellipsoid that best fits its voxels
	<Name>_Cavity_Volume_um3_3D  the space it encloses, such as an organoid's
	              lumen. A cavity open at the stack's first or last plane is not
	              counted
	<Name>_Sphericity_3D        1 for a ball, less for any other shape
	<Name>_Solidity_3D          its volume over its volume with every dent filled
	              in: 1 for a convex body, less with dents and cavities
	<Name>_Volume_Fraction_3D   the structure's voxels over the selection's
	<Name>_Object_Count_3D      its separate objects in 3D
	<Name>_Object_Density_per_um3_3D   the count over the selection's volume
	QC_Touches_Stack_End_3D     1 when one of its objects reaches the stack's
	              first or last plane, so the stack may have cut it off
	Selection_ and <Name>_Mean_Intensity_3D   the mean voxel value, with the
	              background subtracted if you ticked it
	Selection_ and <Name>_Integrated_Density_3D   the number of voxels times that mean
	<Name>_Integrated_Density_Fraction_3D   the structure's over the selection's
	<Name>_to_Selection_Mean_Intensity_Ratio_3D   the ratio of the two means
	-Where nothing was found, the volume, volume fraction, count, density,
	 integrated density and its fraction are 0. The mean, the ratio and the shape
	 have no value (NaN)

A MICROSCOPE BLURS MORE IN Z. A confocal's blur is about three times longer in z
than in the plane, and this is not corrected:
	-Volumes of objects near the resolution are about 3 times too large. Compare
	 selections within one data set, and do not compare volumes with 2D areas
	-Two objects closer in z than the blur are counted as one
	-A deeper stack gives a lower volume fraction and object density for the same
	 cell. Compare cells acquired with the same z range
	-The shape of a small object is mostly the shape of the blur. Measure the
	 shape only of objects many times larger than the blur, such as organoids

IN MASK AND OUTSIDE MASK. The structure is found over the whole selection, then
each readout is measured again inside the mask and outside it, plane by plane.
Each part is treated as the selection. An object the mask's edge cuts is split and
counts in each part. A selection without the mask is skipped and named, but its
own mask is still saved.

<NAME>_MASK. Every run saves the structure on every plane, in _Measurement -
<Name> 3D/Masks/<Name>_Mask/, for the other programs to measure in. The objects
are numbered from 1 by each one's first voxel (plane, then row, then column), with
the same numbers as the Per object rows. The mask is empty where nothing was
found. Save masks only saves them and measures nothing. If a run saves no mask for
a selection, it deletes that selection's mask from an earlier run, and the
end-of-run window counts the masks deleted.

PER OBJECT writes _<Name> 3D Objects.csv: Label (the channel, condition, selection
and image), Object_Number, Part in a mask (In mask, Outside mask or Both),
<Name>_Volume_um3_3D, each shape readout ticked, <Name>_Mean_Intensity_3D and
<Name>_Integrated_Density_3D for each channel, and QC_Touches_Stack_End_3D. Each
object is measured whole.

AN OBJECT ON THE STACK'S FIRST OR LAST PLANE may continue past the stack.
QC_Touches_Stack_End_3D is 1 for it, and the end-of-run window counts these
objects and names their selections. Leave their size and shape blank makes the
volume and shape of each one NaN in the per-object file, and the structure's shape
and cavity volume NaN in any part it reaches. The other readouts are measured
either way.

THE BACKGROUND is the most common value outside every outline in the field and a 4
um margin, over every plane, which Segmentation and Draw ROIs record. Older
selections have none recorded, so it is read from their own box outside the
outline and they are named. When you subtract it, a selection whose background
cannot be read on a channel you measure is skipped and named, but its mask is
still saved.

Each selection is measured at its own voxel size. If any differs from the first
one's, the end-of-run window says so. Check that you meant to use two objectives
or z steps.

Results are saved in _FluoroMAP Results, in _Measurement - <Name> 3D/_<Name> 3D
Results.csv, or in _Measurement - <Name> 3D-<mask>/ when you measure in a mask.
<Name> 3D Settings.csv, saved beside the results, records every setting, what each
column means, and how many selections were measured and skipped. The entry in the
Measurement record is Other structure 3D - <Name>, which Repeat analysis reads.
