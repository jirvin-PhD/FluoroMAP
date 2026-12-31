FluoroMAP Hub:
FluoroMAP Measurement processing:


Intensity measures how bright each selection is, on each channel you choose
	-Intensity is a relative measure. Make sure proper controls are in place
	 before pooling replicates
	-To be quantitative, acquisition settings must be identical, and auto-exposure
	 and auto-detector-voltage must be off
	-This program works with any type of segmentation


Recommended controls:
1) Fluorophore-free autofluorescence control
	-Within Conditions Subtract All By Autofluorescent condition to remove
	 autofluorescence
2) Treatment-free vehicle-matched control
	-Within Conditions Divide All By Vehicle control for per-replicate normalization


Run it from the main menu: Measurement selection, Single slice, Intensity (under
Non-thresholding measurements). It measures every selection in the Individual
Selections folders. On the main menu you can choose the experiment folder or its
_FluoroMAP Results folder (a copy works too, under any name). Either way the
program reads and writes in _FluoroMAP Results. Repeat analysis runs it again with
the mask, output, channels, readouts, ratios and field background you chose the
first time.

MASKS. This window opens first, only when another measurement has saved masks for
these selections. Thresholding measurements such as Mitochondria save one per
selection. Choose Measure with a mask or Measure without a mask. If several masks
are saved, the next window lists them and you pick one. A selection without that
mask is skipped, named in the end-of-run window and counted in the settings.

THE MEASUREMENT WINDOW opens beside a randomly chosen selection. It has the output, a
button per channel, the readouts and the mean intensity ratios. Pressing a channel
shows it on the selection.
	-Choose at least one channel. None is chosen to start. Each channel you choose
	 gives one row per selection
	-Each button shows the channel's color and the name you gave it in Setup, or
	 its type if you gave it none
	-Channels you excluded in Setup are not listed
	-If you applied another experiment's settings with Repeat analysis, the window
	 opens on them, and you can change them

OUTPUT, the first row, is shown only when you measure in a mask that can hold several
objects per selection (any mask but Nuclear_Mask, which holds one nucleus):
	Population   one row per selection and channel, in the results file the analysis
	             apps read
	Per object   the same results file, and a second file with a row per object of the
	             mask and channel, _Intensity-<mask> Objects.csv. The analysis apps
	             cannot read the second file
Per object measures the mask's objects inside the selection. Object_Number is the
number the measurement that saved the mask gave each one. If the mask was saved
before masks held object numbers, the objects are found here instead: mask pixels
joined by a side or a corner (8-connected) are one object, numbered by each
object's first pixel, row by row. An object the outline crosses is cut at the
outline. Each row has Label (the channel, condition, selection and image),
Object_Number, Part (always In mask), then each readout with any of its boxes
ticked, measured over that object's own pixels, with the field background
subtracted as for the selection:
	Mean_Intensity, Object_Area_um2, Median_Intensity, Summed_Intensity,
	Intensity_SD
then each ratio with any of its boxes ticked. Values have four decimals, and ratios
six.

READOUTS have three boxes each:
	Total          the whole selection
	In mask        inside the selection and inside the mask
	Outside mask   inside the selection and outside the mask
Mean intensity and Selection area are ticked to start: Total, and all three boxes
when you measure in a mask. The two mask boxes are grayed when you don't. Tick at
least one box, or add a ratio.
	Mean intensity       Mean_Intensity, the mean pixel value
	Selection area       Selection_Area_um2, the region's area
	Median intensity     Median_Intensity, the middle pixel value
	Summed intensity     Summed_Intensity, every pixel value added up
	                     (ImageJ's raw integrated density)
	Intensity standard deviation   Intensity_SD, the spread of the pixel values
In mask and Outside mask columns have the mask's name before any unit:
Mean_Intensity_in_Mitochondrial_Mask,
Selection_Area_outside_Mitochondrial_Mask_um2. A region with no pixels (the mask
covers none of the selection, or all of it) has area 0 and NaN for the rest.

MEAN INTENSITY RATIOS divide one channel's mean intensity by another's in the same
region, for a ratiometric sensor or to compare one stain with another. They are an
extra measurement and replace none of the readouts. The list is empty to start.
	-Press + to add a ratio, then choose its two channels. Press the minus button
	 on a row to remove that ratio
	-Each ratio has its own Total, In mask and Outside mask boxes
	-The first channel has to be one you are measuring. The second does not
	-The column is Mean_Intensity_Ratio_to_Channel and the number of the second
	 channel, on the rows of the first. Channel 1 divided by Channel 2 is
	 Mean_Intensity_Ratio_to_Channel2 on Channel 1's rows. It is NaN on the rows of
	 a channel it does not divide
	-It is the mean of one channel divided by the mean of the other, not the average
	 of a ratio at every pixel
	-Each channel's own field background is subtracted before dividing, when Subtract
	 field background is ticked. With it unticked, an offset both channels share
	 pulls every ratio toward 1
	-If the second channel's mean is 0 or less, there is nothing to divide by and the
	 ratio is NaN. The end-of-run window and the settings count these
	-The section is not shown when the selections have only one channel. A channel
	 set as a Lifetime map in Setup is not listed

SUBTRACT FIELD BACKGROUND is ticked to start. It subtracts the most common dim
pixel value outside the selections of the same field, which Segmentation and Draw
ROIs record for every channel.
	-The mean and median have that value subtracted, and the summed intensity has it
	 subtracted once per pixel. The area and the standard deviation do not change
	-A selection dimmer than its field has a negative value. Nothing is set to 0
	-It changes only the mean, median and summed intensity and the ratios, so it is
	 grayed when none of them is ticked
	-It is not shown when the selections have no field background recorded, as in
	 older ones. The end-of-run window and the settings then say nothing was
	 subtracted
	-Do not compare results measured with it and without it. The settings line
	 "Subtract field background" says which a file is
	-It removes the camera and medium offset. It does not remove autofluorescence
	 inside the cell, which needs an untransfected control

Results are saved in _FluoroMAP Results, in _Measurement - Intensity/_Intensity
Results.csv. When you measure in a mask, the names include it:
_Measurement - Intensity-<mask>/_Intensity-<mask> Results.csv.
For z stacks, use Intensity 3D (README - Intensity 3D Measurement.txt in this
folder). For time series with z, use Intensity 3D T (README - Intensity 3D T
Measurement.txt). For time series without z, use Timecourse.
	-For ratiometric readouts, add a ratio under Mean intensity ratios, or divide in
	 the app: Within Measurements Divide ChannelX Mean_Intensity By ChannelY
	 Mean_Intensity
		-To divide in the app, choose both channels in the same run. It can only
		 divide two measurements that are in the same file, and each run replaces
		 the results file in its folder
	-The columns are the readouts you ticked, in the window's order, then the ratios,
	 with each one's Total, In mask and Outside mask side by side
	-Summed_Intensity is integrated density in pixel units. For it in square
	 microns, Within Measurements Multiply Mean_Intensity By Selection_Area_um2
		-Mean_Intensity is in arbitrary intensity units (a.u.), averaged over the
		 selection
		-Selection_Area_um2 is in square micrometers (um^2) if your image is
		 spatially calibrated
			-To check, open an image and use Image > Properties


The Channel column names each row's channel. Intensity has no sub-regions, so the
Measurement column is 1 on every row. The Object column says what the
selections are (Cell, Nucleus or Other, or Unknown if they have no record of it),
and the Selection_Set column says which segmentation they came from. Measurement
processing refuses to merge files whose Selection_Set differs.

	-With one channel chosen, the app names the columns "Mean_Intensity" and
	 "Selection_Area_um2"
	-With several chosen, it names them "Channel1 Mean_Intensity", "Channel2
	 Mean_Intensity" and so on, which the ratiometric operation above uses. A ratio is
	 "Channel1 Mean_Intensity_Ratio_to_Channel2". The app lists that column for every
	 channel you measured, and it is empty for the ones it does not divide

Intensity Settings.csv, saved beside the results, records the choices you made in the
windows, what the selections are and how they were outlined (Thresholded, Cellpose or
Hand-drawn segmentation), and how many were measured and skipped. The experiment's
_Measurement record.txt has a shorter entry with the choices you made, the selections
measured and any skipped.


Read the end-of-run window when the program finishes. It names or counts:
	-Selections skipped for having no outline, or no mask of the right size
	-Ratios that are NaN because the channel divided by was no brighter than the field
	 background
	-Any MISMATCH: the files found, selections measured and rows written do not
	 agree. Do not upload the results of a run that reports one
