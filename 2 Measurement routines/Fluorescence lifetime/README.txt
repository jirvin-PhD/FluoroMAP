FluoroMAP Hub:
FluoroMAP Measurement processing:


Fluorescence lifetime measures how long each selection's fluorescence lasts, from
a FLIM image already fitted and exported as TIFF by the microscope's own software
(built on Leica LAS X's export)
	-The lifetime is only as good as the fit. Fit the decays first, and keep the
	 fit the same for every image you will compare
	-Lifetime does not depend on how much fluorophore is there, so do not
	 normalize it to the amount of sensor. For a FRET sensor, a change in lifetime
	 is a change in the share of molecules in each state
	-This program works with any type of segmentation


Run it from the main menu: Measurement selection, Single slice, Fluorescence
lifetime (under Specialist measurements). It measures every selection in the
Individual Selections folders. On the main menu you can choose the experiment
folder or its _FluoroMAP Results folder (a copy works too, under any name). Either
way the program reads and writes in _FluoroMAP Results. Repeat analysis runs it
again with the answers you gave the first time.

HOW THE LIFETIME IS CALCULATED. A selection's lifetime is the sum of (photons x
lifetime) over the sum of photons, for every fitted pixel inside the selection. A
bright pixel counts more than a dim one, and a pixel without a fitted lifetime
does not count. This is the intensity-weighted lifetime LAS X and most FLIM papers
report per cell.
	-NOTHING IS SUBTRACTED. Subtracting a background from the photons changes how
	 much each pixel counts. On a public LAS X export it raised the baseline
	 lifetime 0.12 ns and shrank the response to stimulation by 11%


MASKS. This window opens first, only when another measurement has saved masks for
these selections. Thresholding measurements such as Mitochondria save one per
selection. Choose Measure with a mask or Measure without a mask. If several masks
are saved, the next window lists them and you pick one. A selection without that
mask is skipped, named in the end-of-run window and counted in the settings.

THE MEASUREMENT WINDOW opens beside a randomly chosen selection. Pressing a
channel shows it on the selection. No channel is chosen and no number is filled in
to start, because they depend on your export.

OUTPUT, the first row, is shown only when you measure in a mask that can hold
several objects per selection (any mask but Nuclear_Mask, which holds one
nucleus):
	Population   one row per selection, in the results file the analysis apps read
	Per object   the same results file, and a second file with a row per object of the
	             mask, _Fluorescence lifetime-<mask> Objects.csv (described
	             below). The analysis apps cannot read the second file

WHAT THE EXPORT HOLDS is two cards. Pick one, and the rows under the other are grayed.

	Component amplitudes   a fit with fixed lifetimes, exported as one channel per
	                       component. Each pixel holds that component's amplitude
	                       (photons). LAS X's fitted image export is this
		First component               the channel holding one component's amplitude
		First component's lifetime    the fixed lifetime the fit gave it, in ns
		Second component              the channel holding the other component
		Second component's lifetime   its fixed lifetime, in ns
	The selection's lifetime is
	    (lifetime1 x summed amplitude1 + lifetime2 x summed amplitude2)
	    / (summed amplitude1 + summed amplitude2)
	This is the same calculation as above, because a pixel's photons are its two
	amplitudes added. A pixel with both amplitudes at 0 was not fitted and adds
	nothing. The two channels must differ, and so must the two lifetimes.

	Lifetime image and     one channel holds each pixel's lifetime in gray levels, and
	intensity              another its photons. A Fast FLIM export is this
		Lifetime image                the channel holding the lifetime
		Lifetime per gray level       what one gray level stands for, in ns, as the
		                              export set it. LAS X writes 0.001 ns (one gray
		                              level is one picosecond)
		Intensity                     the channel holding the photons of the same
		                              pixels
	A pixel whose lifetime is 0, below 0 or NaN was not fitted, and its photons
	are left out of both sums.

READOUTS have three boxes each:
	Total          the whole selection
	In mask        the part of the selection inside the mask
	Outside mask   the part of the selection outside the mask
Total is ticked to start, and all three are when you measure in a mask. The two
mask boxes are grayed when you don't. Tick at least one box.
	Lifetime (ns)              Intensity_Weighted_Lifetime_ns, calculated as above
	Fitted pixels (fraction)   Fitted_Pixel_Fraction, the share of the region's
	                           pixels with a fitted lifetime, from 0 to 1. A low
	                           share means a dim or badly fitted region
	Selection area (um2)       Selection_Area_um2, the region's area
In mask and Outside mask columns have the mask's name before any unit:
Intensity_Weighted_Lifetime_in_Mitochondrial_Mask_ns,
Selection_Area_outside_Mitochondrial_Mask_um2. Each part is measured over its own
pixels. A region with no pixels (the mask covers none of the selection, or all of
it) has area 0 and NaN for the rest. A region with no fitted pixel has NaN for its
lifetime.

	-Press Measure. If an answer is missing or impossible, the window comes back
	 with a red line and keeps every answer
	-If you applied another experiment's settings with Repeat analysis, the window
	 opens on them, and you can change them


IN SETUP, set the Channel type of a lifetime image to Lifetime map. FluoroMAP cannot
tell a lifetime image from an intensity image by itself.

WHAT SETUP MUST LEAVE ALONE. The two channels hold the same photons, so changing
one without the other changes the lifetime without any sign of it in the results.
The program stops, saves nothing and says what to change when:
	-Setup's Flat-field correction corrected either channel
	-Setup's Channel alignment moved the two channels apart
	-Setup flattened z stacks by a maximum projection, or flattened a lifetime
	 image by any projection. A maximum takes each component from its own
	 brightest slice, or keeps each pixel's longest lifetime, and a mean includes
	 the 0s of pixels that were not fitted. Choose One slice in Flatten z stacks.
	 A mean of component amplitudes is allowed, because it adds up photons
	-No pixel of a lifetime image reaches 0.1 ns at the scale you typed. Either
	 LAS X exported the lifetime in whole nanoseconds (0 to 50), which is too
	 coarse to measure, or the wrong channel is chosen as the lifetime image
	-These selections have only one channel


Results are saved in _FluoroMAP Results, in
_Measurement - Fluorescence lifetime/_Fluorescence lifetime Results.csv. When you
measure in a mask, the names include it:
_Measurement - Fluorescence lifetime-<mask>/_Fluorescence lifetime-<mask> Results.csv.
	-ONE ROW PER SELECTION. The lifetime is one number made from two channels, so
	 the Channel column names the first component's channel, or the lifetime
	 image's
	-The columns are the readouts you ticked, in the window's order, with each
	 readout's Total, In mask and Outside mask side by side
	-Load the file in Measurement processing like any other results. Read a change
	 in lifetime as a difference in ns, not as a ratio (under Math: Within
	 Conditions, Subtract All By your control)

WITH PER OBJECT, _Fluorescence lifetime-<mask> Objects.csv is saved beside the
results. Its objects are the mask's objects inside the selection. Object_Number is
the number the measurement that saved the mask gave each one. If the mask was
saved before masks held object numbers, the objects are found here instead: mask
pixels joined by a side or a corner are one object, numbered by each object's
first pixel, row by row. An object the outline crosses is cut at the outline. Each
row has Label (the channel, condition, selection and image), Object_Number, Part
(always In mask), then each readout with any of its boxes ticked, calculated over
that object's own pixels:
	Intensity_Weighted_Lifetime_ns, Fitted_Pixel_Fraction, Object_Area_um2
then two columns on every row:
	Photon_Sum    the photons of the object's fitted pixels. A lifetime made from
	              few photons is noisy, so use this to judge how far to trust each
	              object's lifetime
	Pixel_Count   the object's pixels
Values have four decimals. An object with no fitted pixel has NaN for its lifetime
and a Photon_Sum of 0.


The results also have an Object column (Cell, Nucleus or Other, or Unknown if the
selections have no record of it), and a Selection_Set column that says which
segmentation the selections came from. Measurement processing refuses to merge
files whose Selection_Set differs.

Fluorescence lifetime Settings.csv, saved beside the results, records the choices
you made in the windows, how the lifetime was calculated and what counts as a
fitted pixel, how the selections were outlined, and how many were measured and
skipped. The experiment's _Measurement record.txt has a shorter entry with the
choices you made, the selections measured and any skipped.


Read the end-of-run window when the program finishes. It names or counts:
	-Selections skipped for having no outline, or no mask of the right size
	-Selections with no fitted pixel inside their outline (their lifetime is NaN)
	-Any MISMATCH: the files found, selections measured and rows written do not
	 agree. Do not upload the results of a run that reports one
