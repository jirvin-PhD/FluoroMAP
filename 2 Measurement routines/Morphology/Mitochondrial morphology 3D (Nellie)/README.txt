FluoroMAP Hub:
FluoroMAP Measurement processing:
NOTE: requires the AnalyzeSkeleton plugin (comes with Fiji), and the internet
once, to install Nellie (about 140 MB). All the Nellie programs share the install


Mitochondrial morphology 3D (Nellie) measures mitochondria through the z stack
the way Mitochondrial morphology 3D does, but Nellie finds them in 3D.
	-Nellie: Lefebvre et al., Nellie: automated organelle segmentation,
	 tracking and hierarchical feature extraction in 2D/3D live-cell
	 microscopy, Nature Methods 22:751 (2025). Version 1.0.4, with its default
	 settings. There is nothing to tune
	-Every readout is Mitochondrial morphology 3D's, measured by the same code, so
	 the two programs differ only in which voxels are mitochondria. Every column
	 starts with Nellie_ and ends in _3D
	-It reads the selections Segmentation saves with every plane of their z stack
	 (3D Selections/), when Save full z stacks is On in Setup
	-Nellie needs 3 z slices or more. A selection with fewer is skipped and named
	-Use confocal or deconvolved stacks only. In a widefield stack much of the
	 depth you measure is the microscope's blur. Nellie's authors tested 3D on
	 light-sheet and Allen Cell data, not on confocal or widefield stacks
	-The blur in z makes volumes about 3 times too large, so compare them only
	 between cells imaged with the same settings. Object shape means are left out
	 for the same reason


Protocol:
1. In the FluoroMAP main menu, choose Z-stacks, then External programs, then
   Mitochondrial morphology 3D (Nellie)

1a. "Masks", only when another measurement saved a z-stack mask for these
   selections. This program's own Nellie_Mitochondrial_Mask is not offered

2. One window
	-Output: Population, one row per selection. Per object also writes one row
	 per mitochondrion in _Nellie 3D Objects.csv, which the apps cannot read
	-Mitochondrial channel: press the channel that holds the mitochondria. The
	 selection on the right shows the channel you press, on its middle plane
	-The readouts, each with three boxes, Total, In mask and Outside mask. The
	 camera hot pixels readout is always 0 here, because Nellie runs on the
	 channel as acquired
	-Objects on the stack's first or last plane: Measure them as found (the
	 default), or Leave their size and shape blank, which leaves the readouts of
	 those mitochondria NA in the per-object file. The results file is the same
	 either way. QC_Touches_Stack_End_3D marks them, and the end-of-run window
	 counts and names them
	-Measure, or Save masks only

3. The first run installs Nellie, if no other Nellie program has: about 140 MB,
   once. Later runs work offline

4. Every selection is measured. Nellie takes about 3 to 5 s and the skeleton a
   few more


How Nellie finds the mitochondria:
	-Nellie's 3D filter (a multiscale modified Frangi filter, each scale the same
	 distance in x, y and z) runs on the selection's whole stack, then Nellie's
	 threshold makes the mask. Enclosed holes are filled. Voxels that touch at a
	 face, an edge or a corner are one object. Objects smaller than a sphere of
	 0.25 um radius are removed, and the edges are smoothed by a 3x3x3 majority
	-FluoroMAP makes three changes, so that a neighboring cell in the image has
	 little effect on the result (a bright one within about 1 um of the outline
	 can still move the edge of the mask). The filter's levels and the threshold are taken from
	 the voxels inside the outline on every plane, and the filtered stack is set
	 to 0 outside it before Nellie makes its objects. The filter's smoothing still
	 uses the whole stack. It can add a voxel or two just outside the outline.
	 Those are removed, and the settings count them
	-Nellie smooths over 3x3x3 voxels whatever their size, so with planes 0.2 to
	 0.3 um apart it can join tubes stacked about one plane apart
	-The skeleton and the depth readouts use Mitochondrial morphology 3D's default
	 settings: an axial blur ratio of 3 and a 1 px blur
	-A selection whose mask leaves no skeleton is still measured. Its length,
	 ends, junctions, branches and width are NA, its volume, count and depth are
	 measured, and the end-of-run window counts and names it


Output:
	-_Measurement - Nellie 3D/_Nellie 3D Results.csv, one row per selection
	-_Measurement - Nellie 3D/Masks/Nellie_Mitochondrial_Mask/: each selection's
	 mitochondria as a z stack, each with its own number, saved on every run.
	 Where a run cannot measure a selection, it deletes that selection's mask from
	 an earlier run, and the end-of-run window counts the masks deleted
	-The settings file beside the results: the channel, the readouts, Nellie's
	 version and settings, the three changes above, and the counts
	-Diagnostics/Nellie per selection.csv, for checking a run: the number of
	 objects Nellie found, its threshold inside the outline and over the whole
	 stack, the seconds, and the voxels removed at the outline
