FluoroMAP Hub:
FluoroMAP Measurement processing:


OTHER STRUCTURE

Other structure finds one structure you name inside each selection, by a threshold
on the channel you choose. It measures the structure's area, its share of the
selection, how many pieces it is in, and how bright it is compared with the
selection. Use it for the ER, Golgi, vesicles, nucleoli or anything else you can
threshold. Nuclei measures the nucleus and the nuclear / cytoplasmic ratio, and
Mitochondria measures mitochondria.

	-To be quantitative, acquisition settings must be identical, and auto-exposure
	 and auto-detector-voltage must be off
	-It measures one structure per run. Run it again under another name for a second
	 one. Each has its own folder
	-On the main menu you can choose the experiment folder or its _FluoroMAP Results
	 folder (a copy works too, under any name). Either way the program reads and
	 writes in _FluoroMAP Results


STEP BY STEP

1. Run Other structure from the main menu: Measurement selection, Single slice,
   Other structure (under Thresholding measurements). Name the structure in a word
   or two, such as ER or Golgi. Use letters, digits and underscores, up to 30
   characters, starting with a letter or a digit. Spaces become underscores. Then
   press the channel it is found on, which is shown on a selection beside the
   window, and Continue

2. The Masks window comes next, only when another measurement, or another
   structure, has saved masks for these selections. Choose Measure with a mask or
   Measure without a mask. If several are saved, the next window lists them and
   you pick one (see IN MASK AND OUTSIDE MASK). This structure's own mask is not
   offered

3. Set the threshold on its preview (see THE PREVIEW), then press Accept settings
   and measure all images

4. In the readouts window, choose the Output: Population, or Per object (see PER
   OBJECT). Tick the readouts you want. Each has three boxes: Total, In mask and
   Outside mask (the mask boxes are grayed when you don't measure in a mask).
   Choose the channels to measure the intensity readouts on. Then press Measure,
   or Save masks only

5. The results are saved in _FluoroMAP Results, in _Measurement - <Name>/ _<Name>
   Results.csv, for example _Measurement - ER/_ER Results.csv. Upload that file to
   Measurement processing

	-The name is used for the folder (_Measurement - <Name>, or _Measurement -
	 <Name>-<mask> when you measure in a mask), the mask (<Name>_Mask), the
	 columns (<Name>_Area_um2) and the entry in the Measurement record (Other
	 structure - <Name>). Running it again with the same name and the same mask
	 replaces those results
	-You cannot use a name FluoroMAP uses for a program or a mask: Intensity,
	 Colocalization, Dispersion, Outline_Shape, Nuclei, Many_Nuclei, Mitochondria,
	 Puncta, Puncta_Channel<N>, Compartments, CellProfiler_Export, FRAP,
	 Object_Tracking, Nuclear, Mitochondrial or Selection, in any capitals, or
	 with _3D, _T or _3D_T after it
	-You cannot use a name that differs only in capital letters from a structure
	 this experiment already has, because Windows would keep both in one folder.
	 The red line in the window gives the spelling in use


THE PREVIEW

The preview shows a selection with what was found drawn on it:

	yellow outline   the selection
	magenta fill     the structure as found
	cyan circle      the size cutoff, drawn at that area in the top left

The picture is the channel the threshold uses, with the background subtracted and
blurred. If nothing was found above the size cutoff, only the outline is shown,
and the settings window says so in red.

The settings are in a window beside the picture, which stays open until you accept:

	Local, Global            the two thresholds. Pressing the other shows its
	                         settings and draws the result again
	Re-render overlay        draws the result again with the settings as typed
	Assess different image   shows another selection, picked at random. Its name
	                         and condition are not shown
	Hide overlay             shows the signal under the structure. Press it again
	                         to bring the structure back
	Accept settings and measure all images   goes on to the readouts

The window says how many objects were found and how much of the selection they
fill. If a field is not a number, or is out of range, a red line says so and the
value before it is kept.

There are two thresholds:

	Local     compares each pixel with its own neighborhood. Use it for a sparse,
	          bright structure on an uneven background, such as vesicles or ER
	          tubules. This is the default
	Global    an automatic threshold over the selection, multiplied by Threshold
	          strictness (1.00 leaves it as it is, higher is stricter). Use it for
	          a large, continuous structure, such as a Golgi ribbon or ER sheets

If the structure looks wrong at every setting, try the other threshold. Global cuts
holes in a structure that fills most of the selection. Local measures brightness
from the selection's median, so it works only when the structure is less than half
of the selection.

Both use only the pixels inside the selection's outline.

	Both thresholds:
	-Size cutoff (um^2): the smallest object kept, drawn as the circle
	-Rolling ball radius (um): subtracts the background first. A ball smaller than the
	 structure erases it. 0 is off
	-Pre-threshold blur (px): the sigma of a Gaussian blur before the threshold. 0
	 is off
	-Smoothing (px): the radius of a median filter on the mask. 0 is off
	-Fill interior holes: fills holes the threshold left inside an object
	Global only:
	-Threshold strictness, and the method (Otsu, Triangle, Default or Yen)
	Local only:
	-Detail size (um): how far each pixel's neighborhood reaches. Set it to about
	 the width of the structure
	-Local intensity (x local noise): how much brighter than its neighborhood a
	 pixel must be
	-Brightness floor (x noise): how much brighter than the selection's median a
	 pixel must also be


THE COLUMNS

There is one row per selection per channel measured. Column names start with the
region:

	Selection_      the whole selection
	<Name>_         the structure, under the name you gave it, for example ER_

	Selection_Area_um2, <Name>_Area_um2      square microns
	<Name>_Area_Fraction                     the structure's area / the selection's
	<Name>_Object_Count                      separate pieces of the structure at
	                                         or above the size cutoff. Pieces
	                                         touching at a corner count as one
	Selection_, <Name>_Mean_Intensity        mean intensity on the channel
	Selection_, <Name>_Integrated_Density    sum of the region's pixel intensities
	                                         (ImageJ's RawIntDen)
	<Name>_Integrated_Density_Fraction       the structure's share of the selection's
	                                         signal, 0 to 1. It grows with the
	                                         structure's size
	<Name>_to_Selection_Mean_Intensity_Ratio the structure's mean / the selection's.
	                                         Above 1, the signal gathers in the
	                                         structure, whatever its size

	-Area and the four intensity readouts are ticked to start. If nothing is
	 ticked, the window comes back with a red line
	-The size readouts are the same on every row of a selection. If you tick no
	 intensity readout, there is one row per selection, with Channel 1
	-Where nothing was found, the structure's area, area fraction, object count,
	 integrated density and integrated density fraction are 0. Its mean intensity
	 and its ratio have no value (NaN). The end-of-run window counts those
	 selections
	-Subtract field background, ticked to start, subtracts the most common dim
	 pixel value outside the selections of the same field from every intensity
	 readout. It does not change the detection. Do not compare results measured
	 with it and without it
	-If you measured several channels, Measurement processing puts the channel
	 first in each name, for example Channel2 ER_Mean_Intensity
	-To measure the rest of the selection, outside the structure, measure Intensity in
	 <Name>_Mask and use its Outside mask


IN MASK AND OUTSIDE MASK

When you measure in a mask, every readout can be measured over the whole selection
(Total), in the part inside the mask (In mask) and in the part outside it (Outside
mask). The column names say which: ER_Area_in_Mitochondrial_Mask_um2,
ER_Mean_Intensity_outside_Mitochondrial_Mask.

	-The structure is found over the whole selection, then divided between the two
	 parts. Each part is treated as the selection: Selection_Area_in_<mask>_um2 is
	 the part's area, and fractions and ratios divide by the part
	-A piece the mask's edge cuts has its area split between the parts, and it is
	 counted in each. So In mask and Outside mask together can count more pieces
	 than Total
	-A part with no pixels has an area of 0 and NaN for the rest
	-A selection with no mask saved is skipped and named in the end-of-run window.
	 Its own <Name>_Mask is still saved


PER OBJECT

Per object writes the results file as Population does, and also _<Name>
Objects.csv (or _<Name>-<mask> Objects.csv), with a row per piece of the structure
per channel measured. The analysis apps cannot read it.

	Label                   the channel, condition, selection and image
	Object_Number           the piece's number, counted from the top of the
	                        selection down and from left to right, by its first
	                        pixel
	Part                    only in a mask: In mask, Outside mask, or Both when
	                        the mask's edge cuts the piece
	<Name>_Area_um2         the piece's area, square microns
	<Name>_Mean_Intensity   its mean intensity on the channel, with the field
	                        background subtracted if you ticked it
	<Name>_Integrated_Density  its number of pixels times that mean

	-The pieces are the ones <Name>_Object_Count counts, and each is measured
	 whole, even when the mask's edge cuts it
	-The mean and integrated density columns are written when those readouts are
	 ticked


<NAME>_MASK AND SAVE MASKS ONLY

Every run saves the structure it found as <Name>_Mask, one file per selection, in
_Measurement - <Name>/Masks/<Name>_Mask. The file is empty where nothing was
found. The other measurements then offer it in their Masks window, and so does
Other structure under another name. For example, Golgi measured in ER_Mask gives
the Golgi inside and outside the ER. If a run saves no mask for a selection, it
deletes that selection's mask from an earlier run, and the end-of-run window
counts the masks deleted.

Save masks only, in the readouts window, saves the masks and the settings and
measures nothing.


THE SETTINGS FILE AND REPEAT ANALYSIS

<Name> Settings.csv, saved beside the results, records every choice you made, what
each column means, the pixel size and how many selections were measured, skipped
or had nothing found. A selection that records its own pixel size in microns is
measured at it, and the end-of-run window names any that differ from the run's.

Repeat analysis repeats each structure on its own, with every choice you made for
it. It cannot repeat an analysis made with Subcellular compartments, an older
program. Use Nuclei for its nucleus and ratio, and Other structure for a
structure.


CHECKING A RUN

	-In mask plus Outside mask gives Total for every area and integrated density
	-The end-of-run window counts the selections skipped (no mask, or the
	 threshold failed) and those where nothing was found, and names any with
	 another pixel size. If it reports a MISMATCH, do not upload the results
