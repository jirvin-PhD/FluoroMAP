FluoroMAP Hub:
FluoroMAP Measurement processing:


Intensity 3D measures intensity through every plane of each selection
	-It has Intensity's readouts, each over every voxel of the selection, and a
	 volume instead of an area
	-It reads the 3D Selections folder in each condition, which Segmentation and
	 Draw ROIs write when Save full z stacks is On in Setup. It does not read 2D
	 selections
	-A 3D selection is its 2D outline through every plane of the z stack, so
	 planes above and below the cell are inside it. Its volume is the outline's
	 area times the stack's depth, not the cell's own volume. Compare only cells
	 imaged with the same z range
	-Each row has the same identifiers as that selection's 2D row, and every
	 column name ends in _3D, so the 2D and 3D results can be merged in the app
	-A microscope blurs two to three times more in z than in x and y, so light
	 from one plane spreads into its neighbors. This is not corrected
	-Intensity is a relative measure. To be quantitative, acquisition settings
	 must be identical, and auto-exposure and auto-detector-voltage must be off


Protocol:
1. Run it from the main menu: Measurement selection, Z-stacks, Intensity (under
   Non-thresholding measurements)
	-On the main menu you can choose the experiment folder or its _FluoroMAP
	 Results folder (a copy works too, under any name). Either way the program
	 reads and writes in _FluoroMAP Results
	-Repeat analysis runs it again with the mask, output, channels, readouts and
	 background you chose the first time

2. MASKS. This window opens first, only when another measurement has saved masks
   with z planes for these selections (Mitochondria 3D saves Mitochondrial_Mask,
   Puncta count 3D saves Puncta_Mask_Channel<N>). Choose Measure with a mask or
   Measure without a mask. If several masks are saved, the next window lists them
   and you pick one. A selection without that mask is skipped, named in the
   end-of-run window and counted in the settings. Masks made on a 2D projection
   are not offered

3. THE MEASUREMENT WINDOW opens beside a randomly chosen selection, on its middle
   plane. It has the output, a button per channel, the readouts and the
   background. Then press Measure
	-Choose at least one channel. None is chosen to start. Pressing one shows it
	 on the selection. Channels you excluded in Setup are not listed
	-Each channel you choose gives one row per selection
	-If you applied another experiment's settings with Repeat analysis, the
	 window opens on them, and you can change them


OUTPUT, the first row, is shown only when you measure in a mask that can hold
several objects per selection (any mask but Nuclear_Mask, which holds one
nucleus):
	Population   one row per selection and channel, in the results file the
	             analysis apps read
	Per object   the same results file, and a second file with a row per object
	             of the mask and channel, _Intensity 3D-<mask> Objects.csv. The
	             analysis apps cannot read the second file
Per object measures the mask's objects inside the selection. Object_Number is the
number the measurement that saved the mask gave each one. If the mask was saved
before masks held object numbers, the objects are found here instead: mask voxels
joined by a face, an edge or a corner (26-connected) are one object, numbered by
each object's first voxel, plane by plane, then row by row. An object the outline
crosses is cut at the outline, and one that runs past the top or bottom of the
stack is measured only for the part inside it. Each row has Label (the channel, condition,
selection and image), Object_Number, Part (always In mask), then each readout with
any of its boxes ticked, measured over that object's own voxels:
	Mean_Intensity_3D, Object_Volume_um3_3D, Median_Intensity_3D,
	Summed_Intensity_3D, Intensity_SD_3D
Values have four decimals.


READOUTS have three boxes each:
	Total          the whole selection, through every plane
	In mask        inside the selection and inside the mask, plane by plane
	Outside mask   inside the selection and outside the mask, plane by plane
Mean intensity and Selection volume are ticked to start: Total, and all three
boxes when you measure in a mask. The two mask boxes are grayed when you don't.
Tick at least one box.
	Mean intensity       Mean_Intensity_3D, the mean voxel value
	Selection volume     Selection_Volume_um3_3D, the region's voxels times a
	                     voxel's volume, in cubic microns
	Median intensity     Median_Intensity_3D, the middle voxel value
	Summed intensity     Summed_Intensity_3D, every voxel value added up
	Intensity standard deviation   Intensity_SD_3D, the spread of the voxel values
	                     (over n - 1)
Every statistic is over all the voxels of the region at once. It is not an average
of the planes. A plane where the mask is empty is all Outside mask.
In mask and Outside mask columns have the mask's name before any unit:
Mean_Intensity_in_Mitochondrial_Mask_3D,
Selection_Volume_outside_Mitochondrial_Mask_um3_3D.
A region with no voxels (the mask covers none of the selection, or all of it) has
volume 0 and NaN for the rest.


SUBTRACT BACKGROUND, under the readouts, is ticked to start. It subtracts the
field background of the selection's z stack: the most common pixel value outside
every outline in the field and a 4 um margin, over every plane. Segmentation
records it for each channel.
	-The mean and median have that value subtracted, and the summed intensity has
	 it subtracted once per voxel. The volume and the standard deviation do not
	 change
	-A region dimmer than its surroundings has a negative value. Nothing is set
	 to 0
	-It changes only the mean, median and summed intensity, so it is grayed when
	 none of them is ticked
	-It is not the value 2D Intensity subtracts, which comes from the projection.
	 A maximum projection's background is higher than any one plane's
	-Older selections have no field background recorded for their z stack. They
	 use the most common value outside their own outline instead, which a bright
	 neighboring cell can raise. The settings count them and the end-of-run window
	 names them. Run Segmentation again to record the field's
	-It is not shown when the first selection's background cannot be read on every
	 channel
	-When it is ticked, a selection whose background cannot be read on a channel
	 you measure is skipped, named in the end-of-run window and counted in the
	 settings. That happens when the background is 3 or below, or when an older
	 selection has no image left outside its outline
	-Do not compare results measured with it and without it. The settings line
	 "Subtract background" says which a file is

VOXEL SIZE. Each selection is measured with its own voxel size, which changes only
the volume. The end-of-run window counts the selections whose voxel size differs
from the first one's and names the first of them. Check whether you used two
objectives or z steps, or whether an image's metadata is wrong.


Results are saved in _FluoroMAP Results, in _Measurement - Intensity 3D/_Intensity
3D Results.csv. When you measure in a mask, the names include it:
_Measurement - Intensity 3D-<mask>/_Intensity 3D-<mask> Results.csv.
	-For ratiometric readouts, Within Measurements Divide ChannelX
	 Mean_Intensity_3D By ChannelY Mean_Intensity_3D. Choose both channels in the
	 same run
	-The columns are the readouts you ticked, in the window's order, with each
	 readout's Total, In mask and Outside mask side by side
	-The Object and Selection_Set columns say what the selections are and which
	 segmentation they came from

Intensity 3D Settings.csv, saved beside the results, records the choices you made in
the windows, how the selections were outlined, the voxel size, and how many were
measured and skipped. The experiment's _Measurement record.txt has a shorter entry
with the choices you made, the selections measured and any skipped.


Read the end-of-run window when the program finishes. It names or counts:
	-Selections skipped for having no outline, no mask of the right size or no
	 readable background
	-Older selections whose background was read outside their own outline
	-Selections with a different voxel size from the first one
	-Any MISMATCH: the files found, selections measured and rows written do not
	 agree. Do not upload the results of a run that reports one
