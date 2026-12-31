FluoroMAP Hub:
FluoroMAP Measurement processing:


Dispersion measures how evenly a signal is spread inside each selection, however
bright it is
	-To be quantitative, acquisition settings must be identical, and auto-exposure and
	 auto-detector-voltage must be off
	-Use outlines of whole cells, not boxes or ovals. Background inside the
	 outline makes the signal look less even than it is


Readouts, one column each for every box ticked, in this order:
	Intensity_Gini_Coefficient - how unevenly the signal is shared among the
	 pixels in the selection. Brightness does not change it, but an offset does
	 (see SUBTRACT FIELD BACKGROUND)
		Gini = 0 means the signal is spread evenly over every pixel
		Gini near 1 means the signal is concentrated in a few very bright pixels
	Intensity_Coefficient_of_Variation - the coefficient of variation (CV) of the
	 pixel values in the selection: SD / mean
		CV = 0 means the signal is spread evenly over every pixel
		CV has no upper limit. A few very bright pixels raise it more than they
		 raise Gini
	Half_Signal_Area_Fraction - the fraction of the selection that holds half the
	 total signal, counted from the brightest pixels down. 0.5 means the signal is
	 even
		Half_Signal_Area_Fraction = 0.05 means half the signal is in 5% of the
		 cell
		Gini describes the whole distribution, and this describes its brightest
		 part. Two cells can have the same Gini and differ here
	Selection_Area_um2 - the area of the selection, or of its part inside or
	 outside the mask. A treatment that makes cells much smaller can lower Gini by
	 itself


"...we note that the use of dispersion indices to compare treatments should be used with caution
when there is a greater than about a 20% change in cell size due to treatment."
https://www.cell.com/iscience/fulltext/S2589-0042(26)00746-7?uuid=uuid%3A454d436f-177d-420e-9903-f76788126e0d


Run it from the main menu: Measurement selection, Single slice, Dispersion (under
Non-thresholding measurements). It measures every selection in the Individual
Selections folders. On the main menu you can choose the experiment folder or its
_FluoroMAP Results folder (a copy works too, under any name). Either way the
program reads and writes in _FluoroMAP Results.

MASKS. This window opens first, only when another measurement has saved masks for
these selections. Choose Measure with a mask or Measure without a mask. If several
masks are saved, the next window lists them and you pick one. A selection without
that mask is skipped, named in the end-of-run window and counted in the settings.

THE MEASUREMENT WINDOW opens next, beside a randomly chosen selection, with a
button per channel and the readouts. There is no threshold to set.
	-No channel is chosen to start. Press a button to choose it, and again to undo
	 it. Pressing one shows that channel on the selection. If none is chosen,
	 Measure shows a red line
	-Each button has the channel, the name you gave it in Setup's Channel identity
	 (or its Channel type if you gave none) and a dot in the channel's color
	-Only channels in the selections are listed. A channel you left out in Setup
	 is not
	-Each channel you choose gives one row per selection
	-If you applied another experiment's settings with Repeat analysis, the window
	 opens on its channels and readouts, and you can change them

READOUTS have three boxes each:
	Total          the whole selection
	In mask        the part of the selection inside the mask
	Outside mask   the part of the selection outside the mask
Every Total is ticked to start, and all three boxes are when you measure in a
mask. The two mask boxes are grayed when you don't. If nothing is ticked, the
window comes back with a red line.
	Gini coefficient            Intensity_Gini_Coefficient
	Coefficient of variation    Intensity_Coefficient_of_Variation
	Half-signal area fraction   Half_Signal_Area_Fraction
	Selection area              Selection_Area_um2
In mask and Outside mask columns have the mask's name before the unit:
Intensity_Gini_Coefficient_in_Mitochondrial_Mask,
Selection_Area_outside_Mitochondrial_Mask_um2.
	-EACH PART IS MEASURED AS IF IT WERE THE WHOLE SELECTION. Its Gini and CV
	 describe only the pixels in that part, and its Half_Signal_Area_Fraction is a
	 fraction of that part's area. So In mask and Outside mask do not add up to
	 the Total. Only the two areas do
	-A bright structure across the mask's edge counts in In mask for its pixels
	 inside the mask and in Outside mask for the rest
	-A part with no pixels (the mask covers none of the selection, or all of it)
	 has an area of 0 and NaN for the rest. A part with one pixel has NaN for the
	 three statistics
	-Gini and CV over a few dozen pixels vary more from cell to cell than over a
	 whole cell, so read Selection_Area beside them

SUBTRACT FIELD BACKGROUND, under the readouts, is ticked to start. It subtracts
the most common dim pixel value outside the selections of the same field, which
Segmentation and Draw ROIs record for every channel. The box is shown only when
the selections have that value. It is grayed until the Gini coefficient, the
coefficient of variation or the half-signal area fraction has a box ticked,
because it does not change the area.
	-It changes all three statistics. A camera offset adds an even amount of
	 signal everywhere, so without the subtraction Gini and CV are lower and
	 Half_Signal_Area_Fraction is higher than the cell's real distribution. Do not
	 compare results measured with it and without it. The settings line "Subtract
	 field background" says which a file is
	-CV is SD / (mean - background). For Gini and Half_Signal_Area_Fraction, a
	 pixel below the background counts as no signal (0)
	-A cell, or a part of one, whose mean is not above its field's background has
	 NaN for all three, and the end-of-run window counts these. The In mask part
	 of a cell can be NaN while its Outside mask part and its Total have values

PIXEL SIZE. Each selection that records its own size in microns is measured at it.
The rest use the size of the selection on screen. If that one has none, a small
window, Pixel size required, asks for it before anything is measured.
	-A selection whose size differs from the run's by more than 1% is counted, and
	 the first is named in the end-of-run window. Check that you meant to use two
	 objectives
	-Only Selection_Area_um2 depends on the pixel size


Results are saved in _FluoroMAP Results, in _Measurement - Dispersion/_Dispersion
Results.csv. When you measure in a mask, the names include it: _Measurement -
Dispersion-<mask>/ _Dispersion-<mask> Results.csv.
	-Each row has Condition, Image, Selection, Channel, Object (Cell, Nucleus,
	 Other or Unknown) and Selection_Set, then the readouts ticked, in the
	 window's order
	-Selection_Set says which segmentation the selections came from. Measurement
	 processing does not merge files where it differs
	-The three statistics have no unit. The area is in square microns
	-If you measured one channel, the app shows the column names as they are. If
	 you measured several, it puts the channel first, for example Channel1
	 Intensity_Gini_Coefficient

Dispersion Settings.csv, saved beside the results, records the choices you made in
the windows, the selections and how they were outlined, the pixel size and how
many were measured and skipped. The experiment's _Measurement record.txt has a
shorter entry with the choices you made, the selections measured and any skipped.


Read the end-of-run window when the program finishes. It names or counts:
	-Selections skipped because they have no outline or no mask saved
	-Selections with a different pixel size
	-Regions with no signal above the field background. A region is one channel of
	 a selection, over the whole selection, In mask or Outside mask
	-Regions whose intensity histogram could not be used. Their Gini and
	 Half_Signal_Area_Fraction are NaN, and their CV and area are still measured.
	 This should not happen with selections FluoroMAP saved, so report it before
	 you use the file
	-Any MISMATCH: the files found and rows written do not agree. Do not upload
	 the results of a run that reports one
