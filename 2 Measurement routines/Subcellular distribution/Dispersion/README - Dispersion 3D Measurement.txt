FluoroMAP Hub:
FluoroMAP Measurement processing:


Dispersion 3D measures how evenly a signal is spread through every plane of each
selection, however bright it is. It has Dispersion's three statistics, over voxels
instead of pixels
	-To be quantitative, acquisition settings must be identical, and auto-exposure
	 and auto-detector-voltage must be off
	-It reads the 3D Selections folder in each condition, which Segmentation and
	 Draw ROIs write for z stacks when Save full z stacks is On in Setup. Dispersion
	 measures 2D selections
	-Each row has the same identifiers as that selection's 2D row, and every column
	 name ends in _3D, so the results can be merged in the app
	-A run takes about 2 s per selection on confocal stacks of 36 planes and four
	 channels


A 3D SELECTION IS THE CELL'S 2D OUTLINE THROUGH EVERY PLANE OF THE STACK. Every
voxel in it is measured, including the planes above and below the cell, where there
is little or no signal.
	-So a stack with more empty planes looks less even: Gini and CV are higher, and
	 the half-signal volume fraction is lower. Compare cells acquired with the same
	 z range, and do not compare them with a 2D Dispersion run
	-On one confocal data set (four channels, 36 planes) the Gini coefficient was
	 about 0.6 to 0.8 with the background subtracted
	-Selection_Volume_um3_3D is the outline's area times the stack's depth, not the
	 cell's volume

A microscope blurs two to three times more in z than in x and y. This is not
corrected, so small bright structures look more spread out in z than they are. Use
confocal or deconvolved stacks, and compare within one data set.


Readouts, one column each for every box ticked, in this order:
	Intensity_Gini_Coefficient_3D - how unevenly the signal is shared among the
	 region's voxels, through every plane. 0 when it is spread evenly, near 1 when it
	 is all in one voxel. Brightness does not change it, but an offset does (see
	 SUBTRACT BACKGROUND)
	Intensity_Coefficient_of_Variation_3D - the standard deviation of the voxel values
	 divided by their mean (CV). 0 when even, with no upper limit. A few very bright
	 voxels raise it more than they raise Gini
	Half_Signal_Volume_Fraction_3D - the fraction of the region's volume that holds
	 half its total signal, counted from the brightest voxels down. 0.5 when even.
	 0.05 means half the signal is in 5% of the volume
		Gini describes the whole distribution, and this describes its brightest
		part. Two cells can have the same Gini and differ here
	Selection_Volume_um3_3D - the region's volume in cubic microns. A large change in
	 size alone can change the other three


"...we note that the use of dispersion indices to compare treatments should be used with caution
when there is a greater than about a 20% change in cell size due to treatment."
https://www.cell.com/iscience/fulltext/S2589-0042(26)00746-7?uuid=uuid%3A454d436f-177d-420e-9903-f76788126e0d


Run it from the main menu: Measurement selection, Z-stacks, Dispersion (under
Non-thresholding measurements). On the main menu you can choose the experiment
folder or its _FluoroMAP Results folder (a copy works too, under any name). Either
way the program reads and writes in _FluoroMAP Results.

MASKS. This window opens first, only when another measurement has saved masks with z
planes for these selections. Choose Measure with a mask or Measure without a mask. If
several masks are saved, the next window lists them and you pick one. A selection
without that mask is skipped, named in the end-of-run window and counted in the
settings. Masks made on a single plane are not offered.

THE MEASUREMENT WINDOW opens next, beside a randomly chosen selection on its middle
plane, with a button per channel and the readouts. There is no threshold to set. No
channel is chosen to start, and each channel you choose gives one row per selection.
Pressing one shows it on the selection. If you applied another experiment's settings
with Repeat analysis, the window opens on them, and you can change them.

READOUTS have three boxes each:
	Total          the whole selection, through every plane
	In mask        the part of the selection inside the mask, plane by plane
	Outside mask   the part of the selection outside the mask
Every Total is ticked to start, and all three boxes are when you measure in a
mask. The two mask boxes are grayed when you don't. If nothing is ticked, the
window comes back with a red line.
	Gini coefficient              Intensity_Gini_Coefficient_3D
	Coefficient of variation      Intensity_Coefficient_of_Variation_3D
	Half-signal volume fraction   Half_Signal_Volume_Fraction_3D
	Selection volume              Selection_Volume_um3_3D
In mask and Outside mask columns have the mask's name before the unit and _3D:
Intensity_Gini_Coefficient_in_Mitochondrial_Mask_3D,
Selection_Volume_outside_Mitochondrial_Mask_um3_3D.
	-EACH PART IS MEASURED AS IF IT WERE THE WHOLE SELECTION. Its Gini and CV
	 describe only the voxels in that part, through every plane, and its
	 half-signal fraction is a fraction of that part's volume. So In mask and
	 Outside mask do not add up to the Total. Only the two volumes do
	-A bright structure across the mask's edge counts in In mask for its voxels inside
	 the mask and in Outside mask for the rest
	-A part with no voxels (the mask covers none of the selection, or all of it) has a
	 volume of 0 and NaN for the rest. A part with one voxel has NaN for the three
	 statistics

SUBTRACT BACKGROUND, under the readouts, is ticked to start. It subtracts the
field background of each selection's z stack, one value per channel for every
plane: the most common value outside every outline in the field and a 4 um margin,
over every plane. Segmentation and Draw ROIs record it. Puncta count 3D and Mito
morphology 3D use the same value. The box is grayed until the Gini coefficient,
the coefficient of variation or the half-signal volume fraction has a box ticked,
because it does not change the volume.
	-It changes all three statistics, because an offset adds an even amount of signal
	 everywhere. Do not compare results measured with it and without it. The settings
	 line "Subtract background" says which a file is
	-It is not the value the 2D programs subtract, which comes from the projection
	-CV is SD / (mean - background). For Gini and the half-signal fraction, a
	 voxel below the background counts as no signal (0)
	-A region whose mean is not above the background has NaN for all three, and the
	 end-of-run window counts these
	-Older selections have no field background recorded for their z stack. They
	 use the most common value outside their own outline instead, which a bright
	 neighboring cell can raise. The settings count them and the end-of-run window
	 names them. Run Segmentation again to record the field's
	-The box is shown only when the first selection's background can be read on
	 every channel. When it is ticked, a selection whose background cannot be read
	 on a channel you measure is skipped and named: the background is 3 or below,
	 or on an older selection there are too few pixels outside the outline or most
	 of them are 0

VOXEL SIZE. Every selection is measured at its own voxel size. A selection whose
voxel size differs from the first one's is counted and named in the end-of-run
window. Only the volume depends on it.


Results are saved in _FluoroMAP Results, in _Measurement - Dispersion
3D/_Dispersion 3D Results.csv. When you measure in a mask, the names include it:
_Measurement - Dispersion 3D-<mask>/_Dispersion 3D-<mask> Results.csv.
	-Each row has Condition, Image, Selection, Channel, Object and Selection_Set,
	 then the readouts ticked, in the window's order. There is one row per
	 selection and channel
	-The three statistics have no unit. The volume is in cubic microns

Dispersion 3D Settings.csv, saved beside the results, records the choices you made
in the windows, the background, the selections, the voxel size, the planes and how
many were measured and skipped. The experiment's _Measurement record.txt has a
shorter entry with the choices you made, the selections measured and any skipped.


Read the end-of-run window when the program finishes. It names or counts:
	-Selections skipped because they have no outline, no background or no mask
	-Older selections whose background was read outside their own outline
	-Selections with a different voxel size from the first one. Check that you
	 meant to use two objectives or z steps
	-Regions with no signal above the background
	-Regions whose intensity histogram could not be used. Their Gini and
	 half-signal fraction are NaN, and their CV and volume are still measured.
	 This should not happen with selections FluoroMAP saved, so report it before
	 you use the file
	-Any MISMATCH: the files found and rows written do not agree. Do not upload
	 the results of a run that reports one
