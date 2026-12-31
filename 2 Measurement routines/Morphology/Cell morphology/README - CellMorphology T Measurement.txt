FluoroMAP Hub:
FluoroMAP Measurement processing:


Outline shape over time measures Outline shape's readouts on each frame's own
outline in a time series, then summarizes each one over the series: its mean, how
much it varied, its first and last values and its slope
	-It reads Timecourse Selections/ in each condition's folder in
	 _FluoroMAP Results, which Segmentation writes for images with frames
	-In Image processing, choose A mask per frame (tracks objects that move or
	 change shape). Segmentation then saves an outline for each frame. With that
	 choice, touching objects can only be split by hand
	-Identical acquisition settings are recommended but not required: exposure
	 changes a shape very little


"CellMorphology T Measurement.ijm"
Results are saved as _Outline_Shape T Results.csv in the _Measurement -
Outline_Shape T folder, inside the _FluoroMAP Results folder, with
Outline_Shape T Settings.csv beside it. There is one row per selection, because
an outline has the same shape on every channel. The Channel column says 1 on
every row, as a placeholder.


EACH FRAME'S OWN OUTLINE. A series saved with a mask per frame holds a fixed
outline (from the projection) and then one outline for each frame. This program
measures the frames' own outlines, matched by frame number. It never measures
the fixed one.
	-> A frame whose mask held nothing inside the cell has no outline, so it
	   has no value. It is left out of every summary, never counted as 0
	-> Frame_Count says how many frames had an outline


WHAT IS NOT MEASURED. The end-of-run window and the settings file count each:
	-A selection with one outline for the whole series, as Draw ROIs and Image
	 processing's One mask for the whole series save it. Its shape is the same
	 on every frame. To measure that shape, use Outline shape, with Single slice
	-A series Setup merged from separate files. It has no frame interval, so
	 nothing in it can be summarized over time. Timecourse measures it
	-A series this program cannot read. The end-of-run window names it and says
	 why: it has z slices, a single frame or no outline, its channels, object or
	 selection set differ from the first series', or its frame outlines are
	 damaged. In Seconds, also a series whose frame interval differs from the
	 first one's


THE TWO WINDOWS

Outline shape over time, for the timing:
	Report times and rates in   Seconds, or Frame numbers only. Seconds gives
	                            each slope per minute and the time traces in
	                            seconds. Frame numbers only gives each slope per
	                            frame, named _per_frame, and the time traces in
	                            frame numbers (Time_frames, from 0). Choose it
	                            when the speed of the change does not matter,
	                            not to avoid typing the interval
	Time between frames         filled in from the first series' own record of
	                            it. Change it if that is wrong. One value for
	                            the whole run

Outline shape over time - readouts:
	Output   Population is one row per selection, the file Measurement
	         processing reads. Time traces also writes _Outline_Shape T
	         Traces.csv beside it, with a row per selection and frame, which the
	         analysis apps cannot read: Label (which selection), Frame from 1,
	         Time_s or Time_frames, then each readout you ticked, NaN on a frame
	         with no outline
	The ten readouts, as Outline shape measures them, with three boxes each. Only
	Total applies. A shape has no part inside a mask, so In mask and Outside mask
	stay grayed and no mask is asked for
		Size (in microns or square microns)
			Area                  Selection_Area_um2                 ticked to start
			Perimeter             Selection_Perimeter_um             ticked to start
			Major axis            Selection_Major_Axis_um
			Minor axis            Selection_Minor_Axis_um
			Feret diameter        Selection_Feret_Diameter_um
			Min Feret diameter    Selection_Min_Feret_Diameter_um
		Shape (no units)
			Aspect ratio          Selection_Aspect_Ratio             ticked to start
			Form factor           Selection_Form_Factor              ticked to start
			Roundness             Selection_Roundness
			Solidity              Selection_Solidity
	Over time   eight boxes that apply to every readout ticked above, Mean and
	            Slope ticked to start
		Mean     the mean over the frames with an outline
		SD       their standard deviation (n - 1)
		Min      the lowest
		Max      the highest
		First    the value on the first frame with an outline
		Last     the value on the last frame with one
		Change   Last minus First
		Slope    the least-squares slope against time, per minute, or per
		         frame with Frame numbers only
	SD, Change and Slope are NaN with fewer than two frames. Tick at least one
	readout and one summary


THE COLUMNS. One for each readout ticked and each summary ticked, readout by
readout in the order above, the summary's word before the unit and the slope's
rate after it:
	Selection_Area_Mean_um2, Selection_Area_SD_um2, ...,
	Selection_Area_Slope_um2_per_min (Selection_Area_Slope_um2_per_frame with
	Frame numbers only), Selection_Aspect_Ratio_Mean,
	Selection_Aspect_Ratio_Slope_per_min
then Frame_Count, the frames measured.

Each value is ImageJ's own for that frame's outline, at the series' own pixel
size. If the first series has none, you type it at the start. Form factor is
ImageJ's Circularity, 4 x pi x area / perimeter^2.

Bleaching is not corrected, because a shape does not depend on brightness. But
each frame's outline depends on that frame's threshold, so a cell that dims late
in a series can seem to shrink while it keeps its size.


REPEAT ANALYSIS repeats a run with its timing, Output, readouts and summaries, and
its pixel size if you typed one. Apply settings only opens both windows on those
settings instead. A repeat stops and says why when it cannot use a stored value.
