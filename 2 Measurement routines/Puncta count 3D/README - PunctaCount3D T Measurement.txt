FluoroMAP Hub:
FluoroMAP Measurement processing:


PUNCTA COUNT 3D T

Puncta count 3D T finds puncta in 3D on every frame of a time series with z, as
Puncta count 3D does, then summarizes each readout over time
	-The results have one row per selection. Each readout has a column for every
	 summary you tick (mean, SD, lowest, highest, first, last, change, slope), and
	 every column name ends in _3D
	-It counts one channel per run. Run it again for a second channel, which gets
	 its own folder, settings and masks
	-Use confocal or deconvolved stacks. Volumes include the microscope's blur in z,
	 so compare them only between cells imaged with the same settings
	-It reads the Timecourse 3D Selections folder in each condition, which
	 Segmentation and Draw ROIs write for time series with z when Save full z
	 stacks is On in Setup. It reads nothing else
	-THE SAME OUTLINE IS USED ON EVERY PLANE AND EVERY FRAME. It does not move, so
	 a cell that moves is measured only where the outline is
	-To be quantitative, acquisition settings must be identical, and auto-exposure
	 and auto-detector-voltage must be off

Series merged by Setup from separate files are not measured, because they have no
frame interval. The end-of-run window counts them.


THE PUNCTA ARE FOUND ON EACH FRAME AS IN PUNCTA COUNT 3D. README.txt in this folder
describes the detection and every setting. What is different over time:
	-THE BRIGHTNESS CUTOFF IS THE SAME NUMBER OF BACKGROUND WIDTHS ON EVERY FRAME,
	 the one you tuned on the middle frame, measured from each frame's own
	 background. It is not lowered as the cell fades, because the camera's noise does
	 not fade and a lower cutoff would count noise as puncta. So dim puncta on a
	 heavily faded frame can be missed
	-CHECK THE FADE BEFORE READING A FALLING COUNT. Fade_Fitted_3D is 1 when the
	 selection's fade could be fitted as an exponential. Fade_Factor_Last_3D is the
	 fitted brightness on the last frame divided by the middle frame's (NaN when not
	 fitted). A selection is not fitted if the background could not be read on some
	 frame
	-The local threshold uses each frame's own median and noise width, over the
	 planes the cell occupies on that frame
	-PUNCTA ARE NOT FOLLOWED FROM FRAME TO FRAME. They are found and numbered afresh
	 on every frame. Object tracking follows them


STEP BY STEP

1. Run Puncta count 3D T from the main menu: Measurement selection, Z-stacks +
   T-series, Puncta (under Thresholding measurements)

2. The setup window opens beside the middle frame of a series. It is Puncta count
   3D's: the channel, the folders to take series from, and Smart settings or
   Thresholding settings. Its Masks row is explained under ONE MASK FOR EVERY FRAME.
   The Masks window comes next, only when another measurement, or a run on another
   channel, has saved masks with z planes and frames for these selections

3. Smart settings compares settings on two series side by side, each on its middle
   frame, with a slider for its planes. README.txt in this folder explains it
	-The slider over each series' images goes to its other frames. The signal follows
	 while you drag. When you let go, the same settings are run on that frame, which
	 takes a few seconds, and its own puncta and counts are shown
	-Other frames are for checking. The search goes on comparing settings on the
	 middle frame, and each new round opens on it

4. The preview shows a series' middle frame with its puncta, and every setting beside
   it. The slider under the folder list goes to another frame, and 'Re-render overlay'
   then stays on that frame. 'Accept settings and measure all images' goes on to the readouts

5. In the readouts window, choose what to save, then press Measure or Save masks only:
	OUTPUT        Population writes the results, one row per selection. Per object
	              also writes a row per punctum and frame. Time traces also writes a
	              row per selection and frame, and per part in a mask. The analysis
	              apps cannot read those two files
	READOUTS      Puncta count 3D's, with three boxes each (Total, In mask, Outside
	              mask)
	WHAT THE DETECTOR DECIDED ON EACH FRAME   the background and its width, the
	              brightness cut, the local median, the noise width, the planes the
	              cell occupies and the hot pixels repaired, one box each
	OBJECTS ON THE STACK'S FIRST OR LAST PLANE   see below
	TIMING        Report times and rates in Seconds or Frame numbers only, and the
	              time between frames. It is filled in from the first series, or is 1
	              if that series records none, so check it. In Seconds, a series whose
	              recorded interval differs by more than 1% is skipped and named
	OVER TIME     the eight summaries, with Mean and Slope ticked to start
   The window also shows how much memory the largest selection needs and about how
   long the run takes. If no readout or summary is ticked, or the interval is not
   above 0, it comes back with a red line


READOUTS, each measured on every frame:
	Puncta_Count_3D, Puncta_Density_per_100_um2_3D, Selection_Area_um2_3D,
	Mean_Puncta_Volume_um3_3D, Total_Puncta_Volume_um3_3D and
	QC_Touches_Stack_End_3D
	-A frame with no puncta has a count, density and total volume of 0, which are
	 included in the summaries. It has no mean volume, so it is left out of those
	-Every row has the outline's area as Selection_Area_um2_3D, so that readout's
	 Total starts unticked. In mask and Outside mask change with the mask on each
	 frame

OVER TIME. Each summary ticked gives a column for every readout and part ticked: Mean,
SD (n - 1), Min, Max, First and Last (the first and last frames with a value), Change
(Last minus First) and Slope (least squares against time, per minute in Seconds or per
frame in Frame numbers only).
	-A frame with no value is left out of every summary and is not counted as 0
	-The summary's name comes before the unit and the part after it:
	 Puncta_Count_Mean_3D, Mean_Puncta_Volume_Slope_in_<mask>_um3_per_min_3D,
	 Brightness_Cut_Mean_3D
	-Every row also has Frame_Count_3D (the frames measured), Frame_Count_in_<mask>_3D
	 and Frame_Count_outside_<mask>_3D (the frames where each part has voxels),
	 Selection_Area_um2_3D, Fade_Fitted_3D and Fade_Factor_Last_3D
	-Choose Frame numbers only when the speed of the change does not matter, not to
	 avoid typing the interval. Do not pool those rows with rows measured in seconds

A PUNCTUM ON THE STACK'S FIRST OR LAST PLANE may continue past the stack. The readouts
window's row says what to do with it:
	Measure them as found               the default
	Leave their size and shape blank    its volume is NaN in the per-object file,
	                                    and it is left out of that frame's mean
	                                    puncta volume
The count, density, total volume and intensities include it either way. The
results have QC_Touches_Stack_End_Frame_Count_3D, the number of frames on which a
counted punctum reaches the first or last plane. The traces and per-object files
have QC_Touches_Stack_End_3D for each frame and each punctum. The end-of-run
window counts these puncta and names their selections.

IN MASK AND OUTSIDE MASK. On each frame the puncta are found over the whole
selection, then each readout is measured again inside and outside that frame's
planes of the mask. A punctum the mask's edge cuts, in xy or in z, counts once in
each part, and its volume is split between them. A selection without the mask is
skipped and named, but its puncta mask is still saved.

PER OBJECT writes _Puncta_Channel<N> 3D T Objects.csv, with a row per punctum and
frame: Label (the channel, condition, selection and image), Frame, its time and
Object_Number, then Puncta count 3D's per-object columns: Part in a mask, the
volume, the mean and summed raw intensity, the centroid in microns and
QC_Touches_Stack_End_3D. The numbers are those of that frame in the saved mask.
Punctum 3 on frame 1 and punctum 3 on frame 2 need not be the same punctum.

TIME TRACES writes _Puncta_Channel<N> 3D T Traces.csv, with every readout and
detector value ticked on every frame.

EVERY RUN SAVES THE PUNCTA AS MASKS, numbered on each frame as in the per-object
file, in _Measurement - Puncta_Channel<N> 3D T/Masks/Puncta_Mask_Channel<N>/.
Other programs can then measure in them, and Object tracking 3D T can follow the
puncta. Save masks only saves them and measures nothing. If a run saves no mask
for a selection, it deletes that selection's mask from an earlier run, and the
end-of-run window counts the masks deleted.

ONE MASK FOR EVERY FRAME. The setup window's Masks row has A mask for each frame
(the default) and One mask for every frame. With one mask, Smart settings and the
preview show each series' mean over time, and you tune the settings on that mean.
The puncta are found once on each series' mean and saved as
Puncta_Mask_Channel<N>_Fixed, the same on every frame. The run measures nothing,
so there is no readouts window and no review picture.
	-Use it to measure intensity in a region that stays put. With a mask for each
	 frame, a dimming signal shrinks the mask, so the intensity mixes dimmer with
	 smaller. Do not use it for counts or shapes over time
	-The sliders open on the mean. Any other frame shows its own signal with the
	 mean's puncta over it
	-If a series was not drift corrected, the Masks row says so in red, because a
	 structure that drifts moves out of its mask
	-Intensity 3D T and the other Z-stacks + T-series measurements list it beside
	 the mask for each frame. Object tracking 3D T does not

THE BACKGROUND for the brightness cutoff is read on each frame: the most common
value outside every outline in the field and a 4 um margin, over every plane of
that frame, and the width of that peak. Segmentation and Draw ROIs record both.
	-Older selections have no recorded background. It is read from their own box
	 outside the outline instead, frame by frame, and the end-of-run window names
	 them
	-A frame whose background cannot be read (it is 3 or below) is measured with
	 the cutoff off, and the end-of-run window names the selection and its number
	 of frames

A REVIEW PICTURE of each selection's middle frame, with the puncta the run's
settings found, is saved in Diagnostics/Puncta count 3D review/ in the
measurement's own folder.

MEMORY AND TIME. Before it starts, the program works out how much memory each
selection needs. A selection that needs more than nine tenths of what ImageJ can
use is skipped and named with what it needs. To measure it, give ImageJ more
memory in Edit > Options > Memory & Threads. A frame takes about 0.7 s on mitotic
HeLa cells (31 planes, 40 frames, three channels), so about half a minute per
selection, and about 1.1 s on larger stacks (69 planes, 25 frames).


Results are saved in _FluoroMAP Results, in _Measurement - Puncta_Channel<N> 3D T/
_Puncta_Channel<N> 3D T Results.csv. When you measure in a mask, the names include
it: _Measurement - Puncta_Channel<N> 3D T-<mask>/. Puncta_Channel<N> 3D T
Settings.csv, saved beside the results, records every setting, what the columns
mean, the memory and time used, and how many selections and frames were measured
and skipped. The experiment's _Measurement record.txt has a shorter entry, Puncta
count 3D T - Channel<N>, which Repeat analysis reads.


Read the end-of-run window when the program finishes. It names or counts:
	-Selections skipped because they are too large for memory, with what each needs
	-Selections skipped for another frame interval or no mask, and merged series
	-Selections measured with the cutoff off on some frames
	-Puncta on the stack's first or last plane
	-Selections whose background was read from their own box
	-Selections with a different voxel size from the first one. Each is measured
	 with its own. Check that you meant to use two objectives or z steps
	-Series that were not drift corrected on every frame
	-Any MISMATCH: the files found, selections measured and rows written do not
	 agree. Do not upload the results of a run that reports one
