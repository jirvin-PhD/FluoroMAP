FluoroMAP Hub:
FluoroMAP Measurement processing:


Puncta count finds small bright spots inside each selection, such as vesicles,
foci and aggregates, and measures how many there are, their size and how bright
they are
	-To be quantitative, acquisition settings must be identical, and auto-exposure
	 and auto-detector-voltage must be off
	-Use outlines of whole cells, not boxes or ovals. The noise level is read
	 inside the selection, so empty image inside it changes which puncta are found


ONE CHANNEL PER RUN. For puncta in two channels, run Puncta count once for each
	-Each run has its own folder, settings and mask, named for its channel
	 (_Measurement - Puncta_Channel2), so the second does not replace the first
	-TO MEASURE HOW FAR TWO CHANNELS' PUNCTA OVERLAP, run Colocalization with each
	 channel's Puncta_Mask_Channel<N> as that channel's threshold. Its Fraction of
	 area colocalized is the share of one channel's puncta area inside the other
	 channel's puncta
	-TO COUNT HOW MANY OF ONE CHANNEL'S PUNCTA LIE IN THE OTHER'S, run Puncta count on
	 the first channel and choose the other's mask in the Masks window
	-If your microscope has a rotating filter turret, align the channels in Setup
	 first. An offset of a pixel or two separates puncta that overlap


Protocol:
1. Start Puncta count from the main menu: Measurement selection, Single slice, Puncta
   (under Thresholding measurements). On the main menu you can choose the experiment
   folder or its _FluoroMAP Results folder (a copy works too, under any name). Either
   way the program reads and writes in _FluoroMAP Results. Repeat analysis runs it
   again with the settings you chose the first time

2. In the setup window, press the channel with puncta. It shows on the selection
   beside the window

3. Choose the folder to test settings on and the one to compare them with.
   'Blinded (random selection)', the default in both, takes selections from any
   folder and shows neither the folder nor the file name

4. Press Smart settings (the default) or Thresholding settings. After a crash,
   'Resume Smart settings at round N' is offered first. If another measurement saved a
   mask for these selections (Nuclear_Mask, or another channel's puncta), the Masks
   window comes next. Measure with a mask measures every readout inside and outside
   that mask as well (see MASKS below). It does not change which puncta are found

5. Smart settings compares settings on two selections side by side (see SMART
   SETTINGS below)

6. The preview shows the channel with its puncta, and the settings beside it. A
   field left blank, or not a number, keeps its value

7. 'Re-render overlay' (or Enter) redraws the picture with the settings you typed.
   'Assess different image' shows another selection from the folder chosen under it

8. 'Hide puncta' takes the magenta off to show the signal under it

9. 'Smart settings' searches again on this selection, starting from the settings on
   screen. 'Debug: Walk through thresholding steps' detects once and stops after
   each step

10. 'Accept settings and measure all images', the green button, continues. Closing
    the window stops the program

11. In the measurements window, first choose the Output: Population (the default, a
    row per selection, which Measurement processing reads) or Per object, which also
    writes a row per punctum to a second file (see PER OBJECT below). Then tick the
    readouts you want as columns. Each has three boxes: Total (the whole selection),
    In mask and Outside mask. The two mask boxes are grayed unless you chose a mask.
    Every box ticked is one column and one entry in the analysis app's measurement
    list, so untick what you will not plot. Tick at least one, then press Measure. Or
    press Save masks only to save the puncta as masks and measure nothing

12. The files are named for the channel counted, here Channel 2.
    _Puncta_Channel2 Results.csv and Puncta_Channel2 Settings.csv are saved in
    _FluoroMAP Results/_Measurement - Puncta_Channel2. When you measure in a mask, the
    names include it: _Measurement - Puncta_Channel2-<Mask>/_Puncta_Channel2-<Mask>
    Results.csv. With Per object, _Puncta_Channel2 Objects.csv is saved beside the
    results. Every run also saves the puncta as a mask, in
    _Measurement - Puncta_Channel2/Masks/Puncta_Mask_Channel2/, one file per selection

13. Upload _Puncta_Channel2 Results.csv to FluoroMAP Measurement processing. The
    analysis apps cannot read the per-object file

14. Assign conditions and groups. "Puncta per um^2 of selection" is already normalized
    to area. If you did not tick it, use Within Measurements Divide Puncta_Count By
    Selection_Area_um2


HOW PUNCTA ARE FOUND

A local threshold finds the puncta, and a brightness cutoff then removes the ones that
are too dim. In each selection:

	1. Subtract a gaussian local mean of sigma Background radius, then blur by sigma
	   Pre-threshold blur

	2. Keep every pixel more than Local intensity noise widths above the selection's
	   median. The noise width is 1.4826 x the median absolute deviation of step 1's
	   result inside the selection

	3. Apply the Brightness cutoff. An object from step 2 is kept, whole, if at
	   least one of its raw pixels reaches the background plus Brightness cutoff
	   background widths. The background is the field's: the most common value
	   outside every outline in the field and a 4 um margin, which Segmentation
	   and Draw ROIs record. A background width is how far that peak spreads to
	   its left

	4. Fill holes, separate touching puncta if Watershed is ticked, number the
	   objects (4-connected), then remove those outside the size range

The cutoff is what gives a count of 0 in a selection with no puncta. The local
threshold alone always finds something: on two fields with no puncta it found 76
to 94 objects per 100 um2 of cell. Check the cutoff on a negative control measured
with your settings.

THE CUTOFF DEPENDS ON THE EXPERIMENT. About 8 background widths suited LysoTracker
on a widefield microscope, and about 25 suited tau on a confocal. The default is
8. For data like the tau images raise it, or let Smart settings find it. A
constant camera offset does not change it.

HOW WELL IT WORKS. On 127 puncta marked by hand in LysoTracker and tau images, the
default settings score F1 0.743, with 0.2 objects per 100 um2 of cell in fields
with no puncta. The defaults were chosen on these same images, so check them on
yours.

	-BAFILOMYCIN IS NOT A NEGATIVE CONTROL for LysoTracker. The puncta that remain are
	 real signal, a median 28 background widths above the background, and the cutoff
	 decides how many are counted: at 8 background widths, 14 of 21 marked by hand
	 were kept, at 12, 4, and at 20, none

	-A FIELD WITH NO EMPTY GROUND, as in a confluent layer, has only cell signal outside
	 the outlines, so the background read there is too high and the cutoff too strict.
	 Before you compare counts between sparse and crowded wells, compare their values
	 in _FluoroMAP Documentation/Diagnostics/Field background.csv

	-IF THE BACKGROUND CANNOT BE READ, that selection is measured with the cutoff off,
	 and the end-of-run window names it. This happens when the images look
	 background-subtracted (the background is at 3 or below). The preview then says
	 "not applied" beside the cutoff

	-OLDER SELECTIONS have no noise width recorded for their field. Their
	 background is read from the image around their own outline instead, and the
	 end-of-run window names them. The cutoff is off for one with fewer than 1000
	 pixels outside its outline, or with more than half of them at 0


THE SETUP WINDOW

A random selection is beside it as "Representative image", in gray.

	-Press the channel with puncta. Channels you excluded in Setup are not listed
	-"Test settings on images from folder:" is where the preview's selections and
	 the first row of Smart settings come from. 'Blinded (random selection)' is
	 the default, and no window shows the folder or file name of a selection drawn
	 this way. You can choose a condition folder instead, which unblinds the run.
	 That helps when a random selection could be a control with no puncta, which
	 is no use for a search. If a folder's only selection is already on screen
	 blinded, it is kept and its name shown
	-If a selection cannot be read while you test settings and it was shown
	 blinded, its name is not shown. It is written to Diagnostics/Puncta count
	 stop.txt in the measurement's folder, for after the run
	-"Compare them with images from folder:" is where the second row of Smart settings
	 comes from
	-Press Smart settings (the default) or Thresholding settings


SMART SETTINGS

The window shows two selections, one per row, and one setting per column. It
measures the smallest punctum itself, draws as many settings as fit on your
screen, usually 5, and searches closer to the ones you mark each round.

	-The columns go from fewest to most puncta, by the first row's counts. Each
	 tile shows one small region, magnified. Click a whole selection to move its
	 region. Magnification sets how large a punctum is drawn
	-Click a column to refine it. Click an image in it again for more puncta on that
	 image, and again for fewer. Then press 'Run next round'
	-'Accept settings' takes a column marked Refine (green) on both images. Its
	 settings go to the preview, where you can still change them
	-'New selection for row N' takes another selection from the folder chosen above it
	 and draws the same columns on it
	-'View many selections' shows one setting on five more selections from each row's
	 folder. You cannot mark them. 'Hide overlay' there shows the signal alone
	-'Hide puncta' shows the signal alone
	-Later rounds show only columns that answer your marks. If there are fewer, the
	 others looked the same on both selections or did not answer your marks. A line
	 in red says so when nothing tried could
	-The same window stays open for the whole search. While a round is drawn it is
	 grayed out

	YOUR ANSWERS ARE RECORDED. The settings file has a row for each round: the
	selections shown (and whether they were blinded), your marks, the settings of the
	column you marked, and whether you ran the next round or accepted.

	Each round usually takes a few seconds.

	SEARCHED                RANGE
	Background radius       0.75, 1.125 or 1.5 x the smallest punctum's diameter
	Pre-threshold blur      0.05 to 0.30 um, or off
	Local intensity         1 to 10 noise widths
	Brightness cutoff       4 background widths to past the brightest pixel, or off
	The first round spreads its settings over these ranges, the cutoff up to 40.
	Minimum and maximum puncta size and Watershed are not searched. Minimum puncta
	size sets what counts as a punctum, so every round uses the size set on the
	preview, 4 px by default.

	NO PUNCTA IS A POSSIBLE ANSWER. A control can have none. Mark an image for
	fewer puncta and the search can reach settings where none are left. If your
	images are already background-subtracted, the cutoff cannot be applied, and a
	selection with no signal can show hundreds of specks in every column.


THE PREVIEW'S FIELDS

	PUNCTA DETECTION
	Background radius     um             size of the neighborhood each punctum is
	                                     compared with (the gaussian's sigma)
	Pre-threshold blur    um             strength of the blur against shot noise
	Local intensity       noise widths   how far above its neighborhood a punctum
	                                     must be
	Brightness cutoff     background     0 = off. Beside it is the gray level it
	                      widths         comes to on this selection

	POSTPROCESSING
	Minimum puncta size   um^2           smaller objects are removed. The default is
	                                     4 px at the run's pixel size, so only
	                                     objects of 1-3 px are removed
	Maximum puncta size   um^2           larger objects are removed
	Watershed             checkbox       separates touching puncta

Each size in microns has its size in pixels beside it.

	WHAT EACH SETTING DOES:
	Background radius   larger: keeps the inside of a cluster, but a dim punctum
	                    beside a bright one is easier to lose
	Local intensity     lower: more and larger objects, and dim texture appears
	Brightness cutoff   higher: dim puncta and dim cells are lost first
	Watershed           off: touching puncta count as one

DEFAULTS: background radius 0.50 um, blur 0.10 um, local intensity 3.00, cutoff 8
background widths, size 4 px (in um^2 at the run's pixel size) to 100.00 um^2,
watershed on. They were chosen on LysoTracker (widefield, 0.086 um/px) and tau
(confocal, 0.207 um/px), and are only a place to start.


WHAT THE PREVIEW REPORTS

	Puncta found in this selection: N

	526 above local intensity -> 365 reach the cutoff -> 448 after splitting ->
	425 within size

Each number is what is left after one setting: Local intensity, the Brightness cutoff,
Watershed (which adds objects by splitting them), then the size range.


EDGES AND AREAS

The filters use the image around the selection as well, so its outline does not create
false puncta. The median and the noise width are read inside it.

	-A punctum that crosses the outline is cut there, so its area is too small
	-A PUNCTUM'S AREA GROWS WITH ITS BRIGHTNESS, because its edge is where the
	 threshold falls. Use the count as the main readout, and compare puncta areas
	 between conditions only where brightness is the same


THE PREVIEW'S COLORS

	gray            the channel's signal
	magenta         its puncta
	yellow          the selection's outline

The magenta covers exactly the pixels that were kept. 'Hide puncta' takes it off, and
drawing again puts it back. The edges are not smoothed. For smoother edges, raise the
Pre-threshold blur.


THE MEASUREMENTS WINDOW

It comes last, after every setting is made. Each readout has a row with three
boxes, Total, In mask and Outside mask, and a line saying what its column means.
The two mask boxes are grayed when you measure without a mask. If no box is
ticked, the window comes back with a red line and keeps your answers.

In mask and Outside mask columns have _in_<Mask> or _outside_<Mask> before the unit:
Puncta_Count_in_Nuclear_Mask, Selection_Area_outside_Nuclear_Mask_um2,
Puncta_Density_in_Nuclear_Mask_per_um2. The columns of one readout are side by side.

SAVE MASKS ONLY, the window's second button, saves the puncta as masks (see MASKS)
and measures nothing. There is no results or per-object file. A mask you chose in
the Masks window is not used, and the settings are saved in the channel's plain
folder.

PER OBJECT, the second choice in the Output row, writes _Puncta_Channel<N>
Objects.csv (or _Puncta_Channel<N>-<Mask> Objects.csv) beside the results, with a
row per punctum. The analysis apps cannot read it. Its columns:

	Label                 the channel, condition, selection and image
	Object_Number         the punctum's number in that selection, from 1. It is also
	                      its value in the saved mask
	Part                  only when you measure in a mask: In mask, Outside mask, or
	                      Both for a punctum the mask's edge crosses
	Object_Area_um2       its area
	Mean_Intensity        its mean intensity on the channel counted, with the field
	                      background subtracted if you ticked it
	Summed_Intensity      its pixels' intensities added up, with the field background
	                      subtracted from each pixel if you ticked it
	Centroid_X_um,        its center in microns within the selection's image, x to the
	Centroid_Y_um         right and y down

THE PUNCTA

	Puncta_Count             ticked   how many puncta
	Puncta_Density_per_um2   ticked   Puncta_Count / Selection_Area_um2
	Selection_Area_um2       ticked   the selection's area in um^2, not a puncta area
	Mean_Puncta_Area_um2     ticked   the average size of one punctum, in um^2
	Total_Puncta_Area_um2    off      Puncta_Count x Mean_Puncta_Area_um2, in um^2
	Puncta_Area_Fraction     off      Total_Puncta_Area_um2 / Selection_Area_um2
	Mean_Puncta_Intensity    off      the average over all the pixels inside puncta, so
	                                  large puncta count for more. It is the
	                                  slowest one to measure

A selection with no puncta has NaN for Mean_Puncta_Area_um2 and
Mean_Puncta_Intensity, and 0 for its count, density and area fraction.

SUBTRACT FIELD BACKGROUND is under Mean puncta intensity and ticked to start. It
subtracts the most common dim pixel value outside the selections of the same
field, which Segmentation and Draw ROIs record for each channel.
	-It changes only Mean_Puncta_Intensity and Per object's two intensities, so it
	 is grayed until you tick that readout or choose Per object. It does not
	 change which puncta are found
	-It is not shown when the selections have no field background recorded, as in
	 older ones
	-Do not compare intensities measured with it and without it. The settings line
	 "Subtract field background" says which a file is


MASKS

EVERY RUN SAVES ITS PUNCTA AS A MASK, Puncta_Mask_Channel<N>, one file per
selection. It holds the puncta exactly as counted, numbered 1 to N as in the
per-object file, with 0 everywhere else, at the selection's own size and
calibration. The masks are in _Measurement -
Puncta_Channel<N>/Masks/Puncta_Mask_Channel<N>/<condition>/, even when you
measured in a mask. Other measurements then offer them in their Masks window, and
so does Puncta count on another channel. A run is never offered its own channel's
puncta. If a run saves no mask for a selection, it deletes that selection's mask
from an earlier run, and the end-of-run window counts the masks deleted.

MEASURING IN A MASK does not change which puncta are found. Each readout ticked is
measured in:

	Total         the whole selection
	In mask       inside the selection and inside the mask
	Outside mask  inside the selection and outside the mask

Densities and fractions divide by the part's own area:
Puncta_Density_in_Nuclear_Mask_per_um2 is the puncta in the mask per square micron
of the selection inside the mask.

A PUNCTUM THE MASK'S EDGE CROSSES COUNTS ONCE IN EACH PART, even if only one of
its pixels is on one side. Puncta_Count_in_<Mask> + Puncta_Count_outside_<Mask>
can therefore be more than Puncta_Count. Its area and intensity are split between
the parts, so the areas add up exactly to Total_Puncta_Area_um2. Where puncta
often lie on the mask's edge, compare areas and fractions instead of counts.

If the mask covers all of the selection, or none of it, the empty part has area 0
and NaN for every other readout.

A selection without the mask, or with one of another size, is skipped, named in
the end-of-run window and counted in the settings. Its own puncta mask is still
saved.


The results also have a Channel column, a Measurement column that is 1
on every row, an Object column (Cell, Nucleus or Other, or Unknown if the
selections have no record of it) and a Selection_Set column that says which
segmentation the selections came from. Measurement processing refuses to merge
files whose Selection_Set differs.
