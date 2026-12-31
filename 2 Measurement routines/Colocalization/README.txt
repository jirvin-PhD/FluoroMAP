FluoroMAP Hub:
FluoroMAP Measurement processing:


Colocalization through CellProfiler - AN EXAMPLE:
FluoroMAP measures colocalization itself, in ImageJ, on every type of data:
Colocalization under Non-thresholding measurements on Measurement selection. It
finds Costes' threshold inside each selection, and it is the program to use (see
the README - Colocalization ... files in this folder).

The CellProfiler pipeline here is an example of measuring FluoroMAP's selections
in other software. On the main menu it is 2D colocalization example, under
External programs, on Single slice. CellProfiler compatibility, beside it, saves
the images it reads. The pipeline was checked with CellProfiler 4.2.8, run without
its window.

The CellProfiler compatibility programs (2D, 3D, T and 3D T) save each selection's
channels, and its outline as a mask, for CellProfiler or any other software.

If your microscope has a rotating filter turret:
	Align the channels in Setup first. An offset of a pixel or two lowers both
	coefficients.

COSTES' THRESHOLD IN THIS PIPELINE IS FOUND ON THE WHOLE CROP, NOT THE CELL. Each
channel is saved as the selection's whole bounding box, with the outline as a
separate mask. CellProfiler 4.2.x searches for the Costes threshold over the whole
channel image, then applies it inside the cell. Pearson's R and Manders'
coefficients at the 15% threshold are measured inside the outline and are not
affected, and Colocalization.cpproj exports only those two. This matters only if
you tick the Costes measurements for export. Adding a MaskImage step per channel,
masked by Mask, before MeasureColocalization should limit the search to the cell,
but this has not been tested.

You can change the pipeline to measure other things than colocalization. NOTE:
CellProfiler results with several objects per selection (such as mitochondrial
morphology) do not work with the FluoroMAP analysis apps. Use FluoroMAP's own
programs for those.

NOTE: CellProfiler rescales intensities to 0-1 by bit depth, and FluoroMAP reports
raw arbitrary units. This does not affect Pearson's and Manders' coefficients. If
you change the pipeline to measure intensity, do not compare those numbers with
_Intensity Results.csv.

Download CellProfiler at https://cellprofiler.org/releases


Protocol:
1. Run CellProfiler compatibility on Single slice. It saves each channel as its
   own image, and the outline as a mask

	On the main menu you can choose the experiment folder or its _FluoroMAP
	Results folder (a copy works too, under any name). Either way the program
	reads and writes in _FluoroMAP Results.

	For each condition it writes into a "CellProfiler Images" folder beside the
	selections:
		<base> Mask.tif        the selection's outline as a binary mask
		<base> Channel<N>.tif  one image per channel in use
	where <base> is the selection's file name.

	The settings are saved as CellProfiler_Export Settings.csv in
	_FluoroMAP Results - <experiment>/_Measurement - CellProfiler_Export/.

	DO NOT RENAME THESE FILES. Colocalization.cpproj reads the condition, image
	and cell from the folder and file names. If they do not match, the Condition
	or CellID columns of the exported CSV are blank, with no error.

	Exporting again first deletes the Mask and Channel images of the earlier
	export, so CellProfiler does not measure old selections with the new ones.
	Other files in the folders are left alone.

	If the end-of-run window reports a MISMATCH, the number of images on disk is
	not the number exported. Too few means some were not saved. Too many means the
	folders have other .tif files in them, which CellProfiler would measure too.

	SUBTRACT FIELD BACKGROUND: if your selections have a field background
	recorded, the program asks whether to subtract it, and it is ticked to start.
	This is the most common dim pixel value outside the selections in each field,
	recorded for each channel. It is subtracted from each exported Channel<N>.tif,
	not from your selections. The images keep their bit depth, so a pixel below
	the background becomes 0.
		-Manders' coefficients assume the background has been subtracted.
		-Pearson's R does not need it. Setting pixels to 0 changes it slightly, in dim
		 cells only.
		-Do not compare Manders' coefficients between exports made with and
		 without it.

2. Run the "Colocalization.cpproj" project file.
	-If you open it from the main menu, CellProfiler's default input and output
	 folders are already set to the _FluoroMAP Results folder

3. Under the "Images" step, right click and select "Clear File List". Drag the
   experiment's _FluoroMAP Results folder into the field. "CellProfiler Images"
   folders will be detected

4. Under the "NamesAndTypes" step, change channel numbers to the channels you want
   to measure (Channel1 and Channel2 are set by default)
	-Do not alter or remove the "Mask" image

5. In the MeasureColocalization step, choose the channels you want to measure
	-ALWAYS measure within the mask object. That is your selection's outline
	-If you export the Costes measurements, "Method for Costes thresholding" sets
	 how CellProfiler searches for the threshold
		-It searches the whole crop, not the cell (see the top of this README)
		-Fast and Faster can stop at a different threshold from Accurate

6. In the "ExportToSpreadsheet" step, choose your Output File Location. We
   recommend the _FluoroMAP Results folder

7. If you want other measurements, press "Press button to select measurements" and
   choose them
	-Correlation (Pearson's R) and Manders' coefficients are on by default

8. Open the exported CSV and check that the measurements were saved. If not, check
   the export settings and run the pipeline again

9. Upload the exported CSV to Measurement processing. The app recognizes
   CellProfiler results on its own and says CellProfiler under the uploaded file.

	When every measurement is for a pair of channels, as in this pipeline, no row
	belongs to one channel. The app shows Channel as 1 and keeps the pair in the
	measurement's name (such as "Manders_Channel1_Channel2"). There is one row per
	cell.

	"Local R CellProfiler tidier script.R" does the same outside the app, if you
	want a tidy table to work with yourself. You do not need it for the app. Set
	input_file and output_file at the top before you run it. It needs the tidyverse
	package.
		-input_file must be the name of the CSV CellProfiler wrote, which includes the
		 name of the object you measured
		-Rows with no ImageID are left out, and the script does not say how many


3D export (CellProfiler compatibility macro 3D.ijm):
This saves each selection's whole z stack, for measuring it in 3D in other
software. To measure colocalization in 3D in FluoroMAP, use Colocalization on
Z-stacks, which does not need this export. There is no CellProfiler pipeline file
for these images.

	For each condition, it reads the 3D Selections folder in _FluoroMAP Results
	and writes into a "3D Colocalization Images" folder beside it:
		<base> Mask.tif        the outline filled on every plane, 0/255, 8-bit
		<base> Channel<N>.tif  one z stack per channel in use
	The files are named as the 2D export's are. Every plane is kept, at the
	original bit depth, with its pixel size and voxel depth. The settings are
	saved as CellProfiler_Export 3D Settings.csv in _Measurement -
	CellProfiler_Export 3D/.

	The folder's name leaves out "CellProfiler" so that the 2D pipeline, which
	reads every folder with that word in its name, does not read these stacks too.

	To read the files as volumes in CellProfiler, set "Process as 3D?" to Yes in
	NamesAndTypes, and point the Metadata module's folder pattern at "3D
	Colocalization Images". CellProfiler 4.2.8 reads the 3D T export's files as
	volumes, and these have the same layout, but they have not been run through it
	themselves.

	SUBTRACT BACKGROUND, ticked to start, subtracts the field background of each
	selection's z stack from every plane of the exported channels. This is the
	most common value outside every outline in the field and a 4 um margin around
	them, over every plane, the same value every 3D measurement subtracts. Values
	below it become 0.
		-This is not the background of the 2D selection. A max projection's background
		 is higher than any single plane's.
		-A selection saved before Segmentation recorded this value uses the most
		 common value outside its own outline instead, which a bright neighboring
		 cell can raise. The end-of-run window names these selections. Run
		 Segmentation again to record it.
		-Pearson's R does not change, except slightly where values were set to 0.

	Each selection takes about three times the disk space of its 3D selection
	(about 64 MB a cell on a confocal set with 4 channels and 36 planes).

	READ BEFORE MEASURING COLOCALIZATION ON THESE FILES:
		-The mask is the outline through the whole stack, not the cell's volume.
		 The planes above and below the cell are inside it. Both channels fade
		 away from the cell there, which correlates them. On three cells of a
		 36-plane confocal set, only 10 to 15 planes held the cell.
		-Widefield blur raises 3D correlation. Out-of-focus light spreads over several
		 microns in z in both channels, so they correlate even when the structures do
		 not overlap. Use confocal or deconvolved stacks.
		-Channels that focus at different depths (axial chromatic offset) are not
		 corrected. Setup aligns channels in x and y only.
		-Voxel size does not affect Pearson's or Manders' coefficients. It does affect
		 methods that use distances, such as object overlap, so every file keeps its
		 calibration.


T-series export (CellProfiler compatibility macro T.ijm):
This saves each selection's time series, for measuring it in other software. To
measure colocalization over time in FluoroMAP, use Colocalization on T-series,
which does not need this export. There is no CellProfiler pipeline file for these
images, and CellProfiler's results on them have a row per frame, which Measurement
processing cannot read.

	For each condition, it reads the Timecourse Selections folder in _FluoroMAP
	Results and writes into a "Timecourse Colocalization Images" folder beside it:
		<base> Mask.tif        the outline filled on every frame, 0/255, 8-bit
		<base> Channel<N>.tif  one time stack per channel in use, every frame
	The files are named as the 2D export's are. Every file keeps its pixel size,
	and the frame interval is written in seconds. The settings are saved as
	CellProfiler_Export T Settings.csv in _Measurement - CellProfiler_Export T/.

	IN CELLPROFILER (4.2.8):
		-Metadata: ADD "Extract from image file headers" as a method. CellProfiler
		 then reads each frame as an image of its own, numbered as Metadata_T from
		 0 (frame 1 is T 0). WITHOUT IT, CELLPROFILER READS FRAME 1 ALONE, WITH NO
		 ERROR.
		-Metadata, from the file name:
		 (?P<CellID>(?:Cell|Selection)\s\d+)\s(?P<ImageID>.+)\s(?P<ImageType>\w+)\.tif$
		 and from the folder name: [\\/](?P<Condition>[^\\/]+)[\\/]Timecourse
		 Colocalization Images$
		-Images: keep the folder with the rule
		 Directory, Does, Contain regular expression, [\\/]Timecourse
		 Colocalization Images$
		-NamesAndTypes: Mask (Binary mask) and one name per channel, matched by
		 Metadata on Condition, ImageID, CellID and T.
		-Groups, by Condition, ImageID and CellID, for TrackObjects (2D only in
		 4.2.8). Measuring colocalization frame by frame needs no grouping.
		-CellProfiler does not keep the frame interval. It is in the settings file.

	SUBTRACT FIELD BACKGROUND, ticked to start when the selections have one
	recorded, subtracts each frame's own field background from that frame. Values
	below it become 0.

	The mask is the same outline on every frame. A cell that moves is inside it
	only where the outline covers it.

	A series Setup merged from separate files is exported whole, every acquisition
	in one stack. It has no frame interval, and the settings say at which frames
	each acquisition starts and ends.


Z-stacks + T-series export (CellProfiler compatibility macro 3D T.ijm): This saves
each selection's z stacks through time, for measuring them in other software. To
measure colocalization in them in FluoroMAP, use Colocalization on Z-stacks +
T-series, which does not need this export. There is no CellProfiler pipeline file
for these images.

	For each condition, it reads the Timecourse 3D Selections folder in _FluoroMAP
	Results and writes into a "Timecourse 3D Colocalization Images" folder beside
	it:
		<base> Mask.tif               the outline filled on every plane, 0/255, 8-bit,
		                              one z stack for every frame
		<base> Channel<N> T<k>.tif    one z stack per channel in use PER FRAME
	k is the frame, counting from 1, with zeros in front to match the longest
	series (T01, T02 ...). Every file keeps its pixel size and voxel depth. The
	settings are saved as CellProfiler_Export 3D T Settings.csv in _Measurement -
	CellProfiler_Export 3D T/.

	Each channel gets a file per frame because CellProfiler 4.2.8 reads a 3D image
	as the whole file. It misreads a file with both z and time as a color volume,
	with no error, and it stops on two channels in one z stack.

	IN CELLPROFILER (4.2.8):
		-NamesAndTypes: set "Process as 3D?" to Yes, with the z spacing relative to x
		 (the voxel size is in the settings).
		-Metadata, from the file name:
		 (?P<CellID>(?:Cell|Selection)\s\d+)\s(?P<ImageID>.+)\s(?P<ImageType>Mask|Channel\d+)(?:\sT(?P<Timepoint>\d+))?\.tif$
		 The frame group is named Timepoint. NEVER NAME IT Frame, Series, C, Z OR
		 T: CellProfiler uses those names itself and overwrites them, which drops
		 frames with no error.
		 From the folder name:
		 [\\/](?P<Condition>[^\\/]+)[\\/]Timecourse 3D Colocalization Images$
		-Images: keep the folder with the rule
		 Directory, Does, Contain regular expression, [\\/]Timecourse 3D
		 Colocalization Images$ ("Directory contains 3D Colocalization Images"
		 would take this folder too.)
		-NamesAndTypes: Mask (Binary mask) and one name per channel, matched by
		 Metadata on Condition, ImageID, CellID and Timepoint, with the Mask's
		 Timepoint set to (None), so that one mask is used for every frame.
		-TrackObjects does not run in 3D in 4.2.8.

	SUBTRACT BACKGROUND, ticked to start when the first selection's background can
	be read on every channel and frame, subtracts each frame's field background
	from every plane of that frame. Values below it become 0. A selection saved
	before Segmentation recorded this value for each frame uses the background
	from outside its own outline, and the end-of-run window names it.

	The 3D export's warnings apply here too: the mask is the outline through every
	plane, widefield blur raises 3D correlation, and axial chromatic offset is not
	corrected. Each selection takes about three times the disk space of its 3D
	selection. A selection too large for ImageJ's memory is skipped and named.
