FluoroMAP Hub:
FluoroMAP Measurement processing:
NOTE: needs the internet once, to install cp_measure (about 109 MB), shared
with the other cp_measure programs


cp_measure 3D measures each 3D selection through its whole z stack, in 3D, with
CellProfiler's own measurement code
	-cp_measure: Munoz AF, Treis T, Kalinin AA, Dasgupta S, Theis F, Carpenter
	 AE, Singh S. cp_measure: API-first feature extraction for image-based
	 profiling workflows. arXiv:2507.01163 (2025). Version 0.4.0, MIT license.
	 Its authors ask you to cite it when you publish results it measured
	-The window, families, column names and output are those of the Single slice
	 program, described in README.txt in this folder. Every column ends in _3D
	-It reads the 3D Selections folder in each condition, which Segmentation and
	 Draw ROIs write when Save full z stacks is On in Setup


Protocol:
1. Run it from the main menu: Measurement selection, Z-stacks, cp_measure (under
   External programs)

1a. Masks. This window opens first, only when another measurement has saved
   masks with z planes for these selections

2. Choose the channels and families, as in the Single slice program. None is
   ticked to start
	-Intensity, Size and shape, Texture (13 directions), Granularity and
	 Correlation measure the whole z stack
	-Zernike shape, Feret, Radial distribution and Radial Zernike are grayed out.
	 cp_measure 0.4.0 measures them on a single plane only

3. The first run installs cp_measure, if no other cp_measure program has

4. Every selection is measured. A large confocal cell with Texture takes about
   15 seconds


What is different in 3D:
	-The region is the selection's outline through every plane of its z stack,
	 and the mask's parts plane by plane. Every voxel outside the outline is set
	 to 0 first
	-Volumes are in cubic microns. The surface area uses the voxel's own width
	 and depth, and includes the top and bottom of the selection. Positions in x
	 and y use the voxel's width, and positions in z its depth
	-cp_measure takes the axis lengths, the mass displacement, the normalized
	 moments and the inertia tensor in voxels. When a voxel's depth and width
	 differ by more than 2%, which is usual in confocal z stacks, no single scale
	 converts these to microns. They are then NaN, and the end-of-run window
	 counts those selections
	-Texture and Granularity are measured in voxels, as in CellProfiler
	-Granularity uses the same fix as in the Single slice program. In 3D, it
	 affects selections with a side of 8 to 11 voxels, in z or across
	-Granularity needs at least 8 voxels in x, y and z, and Texture at least 4.
	 On a smaller selection or a thinner z stack they are NaN, and the end-of-run
	 window counts those selections
	-A selection must be a z stack in microns with a voxel depth. Otherwise the
	 run stops and names it


Output:
	-_Measurement - cp_measure 3D/_cp_measure 3D Results.csv in _FluoroMAP
	 Results, one row per selection and channel. When you measure in a mask, the
	 names include it
	-cp_measure 3D Settings.csv beside the results
	-With Per object, _cp_measure 3D-<mask> Objects.csv beside the results
