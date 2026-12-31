FluoroMAP Hub:
FluoroMAP Measurement processing:


Nuclei finds the nucleus inside each selection and measures its shape and, on
the channels you choose, its intensity, the cytoplasm's intensity and the
nuclear / cytoplasmic ratio. For a selection that holds many cells, such as an
organoid, run Many nuclei, which finds every nucleus in it.
	-For whole cells. The program stops if the selections are nuclei, since there
	 is no cytoplasm around them. Measure their shape with Outline shape and
	 their intensity with Intensity
	-Identical acquisition settings and disabled auto-set exposure/detector-voltage are highly recommended but not required
	-Needs a nuclear stain in one of the channels kept by the Setup macro
	-Check the pixel size of your data first: open an image, then Image>Properties


"NuclearMorphology Measurement.ijm"
Measures every selection in the "Individual Selections" folders.
In the main menu, choose the experiment folder or its _FluoroMAP Results folder.
Either way the program reads and writes in _FluoroMAP Results.
Results are saved as _Nuclei Results.csv in the _Measurement - Nuclei folder, inside the
_FluoroMAP Results folder, or as _Nuclei-<mask> Results.csv in _Measurement - Nuclei-<mask>
when measured in a saved mask.
The settings file is saved beside it. Every selection's nucleus is saved in
_Measurement - Nuclei/Masks/Nuclear_Mask, whichever mask the run measured in.


HOW IT DIFFERS FROM OUTLINE SHAPE

Outline shape measures the outline Segmentation saved. Nuclei first finds the
nucleus inside that outline, so it has a preview window to tune. The shape
readouts are the same in both.


THE WINDOWS, IN ORDER

	Masks                       only when another measurement saved a mask for
	                            these selections (Nuclear_Mask is not offered)
	Nuclei                      the nuclear channel, with the cell beside it,
	                            then Smart settings or Segmentation settings
	Pixel size required         only for selections with no micron size
	Nuclei - Channel N preview  the settings, with a preview to check
	Nuclei - readouts           the channels to measure, the readouts and
	                            their boxes, the field background. Measure or
	                            Save masks only

Smart settings compares a range of settings side by side and takes your pick to
the preview window. Segmentation settings goes straight to that window, which has
a Smart settings button of its own. If you applied another
experiment's settings with Repeat analysis, every window opens on them.


THE NUCLEUS: THE LARGEST NUCLEAR OBJECT, ITS HOLES FILLED

The segmentation finds every object as large as the smallest nucleus, then:
	1. counts the objects, Nucleus_Object_Count
	2. takes the LARGEST as the nucleus. On a tie it takes the first in reading
	   order (top row, then leftmost)
	3. fills its holes, so a dark nucleolus counts as nucleus and not as
	   cytoplasm
	4. leaves the others out of the nucleus AND out of the cytoplasm, so a
	   neighbor's nucleus or a fragment never raises the cytoplasm's mean

	0 objects     the cell is skipped and named. Local intensity or Smallest
	              nucleus is too high, or the nucleus is no brighter than the
	              background. Automatic finds an object in nearly every cell,
	              even one with no nuclear stain
	1 object      measured
	2 or more     the largest is measured, and the end-of-run window counts
	              these cells. Many of them means Local intensity is too low, a
	              neighbor's nucleus is in the selection, or the cells are
	              binucleated

On a cell with more than one object, the nucleus and the cytoplasm don't add
up to the selection, because the other objects belong to neither.

	-> TWO TOUCHING NUCLEI CAN BE FOUND AS ONE and are then measured as one
	   nucleus, with an object count of 1. Check the magenta nucleus in the
	   preview: two joined nuclei show as one shape with a waist. Nucleus
	   split, under Local, separates them


THE REGIONS

	Selection    the selection's outline
	Nucleus      as above
	Cytoplasm    the selection less the nucleus and every other nuclear object

Each column starts with its region: Nucleus_Mean_Intensity is the nucleus's
mean intensity, Cytoplasm_Area_um2 the cytoplasm's area.


THE READOUTS, each with three boxes, Total, In mask and Outside mask

	SIZE
	Area (um^2)                  Nucleus_Area_um2                  ticked to start
	Perimeter (um)               Nucleus_Perimeter_um              ticked to start
	Major axis (um)              Nucleus_Major_Axis_um
	Minor axis (um)              Nucleus_Minor_Axis_um
	Feret diameter (um)          Nucleus_Feret_Diameter_um
	Min Feret diameter (um)      Nucleus_Min_Feret_Diameter_um
	Object count                 Nucleus_Object_Count              ticked to start
	Selection and cytoplasm area Selection_Area_um2, Cytoplasm_Area_um2
	Area fraction                Nucleus_ and Cytoplasm_Area_Fraction
	SHAPE
	Aspect ratio                 Nucleus_Aspect_Ratio              ticked to start
	Form factor                  Nucleus_Form_Factor               ticked to start
	Roundness                    Nucleus_Roundness
	Solidity                     Nucleus_Solidity
	INTENSITY, ON EACH CHANNEL MEASURED
	Nuclear / cytoplasmic ratio  Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio   ticked to start
	Mean intensity               Selection_, Nucleus_ and Cytoplasm_Mean_Intensity   ticked
	Integrated density           Selection_, Nucleus_ and Cytoplasm_Integrated_Density   ticked
	Integrated density fraction  Nucleus_ and Cytoplasm_Integrated_Density_Fraction
	Mean intensity over the selection's   Nucleus_ and Cytoplasm_to_Selection_Mean_Intensity_Ratio

	-> Tick the readouts you want, at least one. The columns are written in
	   this order, with each readout's regions side by side and each region's
	   Total, In mask and Outside mask side by side

	-> MEASURE THESE CHANNELS, at the top of the window, is grayed while no
	   intensity readout is ticked. Otherwise it needs at least one channel.
	   Subtract field background, under the intensity readouts, is grayed the
	   same way. It subtracts the field background from the means

What each intensity readout is:
	mean intensity            the channel's mean over the region's pixels, less
	                          the field background when it is subtracted
	integrated density        the region's pixels times that mean
	ratio                     the nucleus's mean over the cytoplasm's. NaN when
	                          either region is empty, or when the cytoplasm's
	                          corrected mean is not above 0. A nucleus dimmer
	                          than its field gives a negative ratio
	area fraction             the region's area over the selection's
	integrated density
	fraction                  the region's integrated density over the
	                          selection's: its share of the signal, which grows
	                          with the region's size
	mean intensity over the
	selection's               the region's mean over the selection's: above 1
	                          the signal gathers there, whatever its size

The shape descriptors are Outline shape's, so you can compare a nucleus with its
cell. They are ImageJ's Area, Perim., Major, Minor, Feret, MinFeret, AR, Circ.,
Round and Solidity, and Nuclei Settings.csv lists both names.

FORM FACTOR AND CIRCULARITY ARE THE SAME NUMBER. ImageJ defines Circ. as
4*pi*Area / Perimeter^2, which is the standard form factor. It is saved once, as
Nucleus_Form_Factor.


ROWS

ONE ROW PER SELECTION PER CHANNEL MEASURED. The shape descriptors, the areas and
the count do not depend on the channel, so they are the same on each of a
selection's rows. Measurement processing puts the channel in the intensity
columns' names (Channel2 Nucleus_Mean_Intensity) and combines the file with other
results files selection by selection.

With no intensity readout ticked there is one row per selection, with Channel 1
as a placeholder. The settings file says which channel the nucleus was found in.


MASKS: NUCLEAR_MASK AND SAVE MASKS ONLY

Every run saves the nucleus it measured, one file per selection with a nucleus,
in _Measurement - Nuclei/Masks/Nuclear_Mask/<condition>/. The mask is 1 in the
nucleus, holes filled, and 0 everywhere else, the other nuclear objects included.
Every other measurement then offers it in its Masks window. Where a run finds no
nucleus in a selection, it deletes that selection's mask from an earlier run, and
the end-of-run window counts the masks deleted.

	-> OUTSIDE NUCLEAR_MASK IS NOT ALWAYS NUCLEI'S CYTOPLASM. Nuclei leaves
	   the other nuclear objects out of the cytoplasm. Intensity measured
	   Outside Nuclear_Mask includes them, so on a cell with more than one
	   nuclear object its mean, and a ratio made from it, differ from
	   Nuclei's. On a cell with one object they are the same

SAVE MASKS ONLY, in the readouts window, finds every nucleus and saves the
masks, the settings and the record entry, and measures nothing.


MEASURING IN A MASK

With a mask chosen in the Masks window, you can tick each readout's In mask and
Outside mask boxes. THE NUCLEUS IS STILL FOUND OVER THE WHOLE SELECTION. The mask
is used only when the readouts are measured:

	In mask        the part of the selection inside the mask. The nucleus and
	               the cytoplasm are cut to it, and the fractions and the
	               comparisons with the selection divide by it
	Outside mask   the part of the selection outside the mask, the same way

A NUCLEUS CUT BY THE MASK'S EDGE IS CUT. In mask, its shape is the shape of the
part inside the mask, with separate pieces measured as one region. A nucleus half
in the mask has half its area there, and a flat edge where the mask cut it. The
object count In mask is the nuclear objects with a pixel inside it, so an object
the edge cuts counts on both sides.

	A part of the selection with no pixels   area 0, and NaN for every other
	               readout
	A nucleus or cytoplasm with no pixels in a part that has some   its area,
	               area fraction, integrated density and integrated density
	               fraction are 0. Its means and the ratio are NaN

A selection with no mask saved, or one of a different size, is skipped and named.
Its Nuclear_Mask is still saved.


THE PREVIEW WINDOW, beside one selection drawn at random

THRESHOLD has two buttons, each with settings of its own. Pressing one finds the
nucleus again that way.

	LOCAL, the default, compares each pixel with its surroundings
	Local intensity         %, default 8: how far a pixel must stand above its
	                        surroundings to count as nucleus, as a percent of
	                        the nucleus's own brightness. Raise it for a tighter
	                        outline, lower it for a looser one or a dim nucleus
	Smoothing               px, default 4: smooths the outline's edge. 0 is off
	Nucleus split           um, default 0, which is off: separates touching
	                        nuclei at a neck. The lower the value, the more it
	                        splits. Leave it off for lobed nuclei
	Smallest nucleus        um^2, default 20: the smallest object kept

	AUTOMATIC uses Otsu's threshold on each selection
	Smoothing               px, default 2: smooths the outline's edge. 0 is off
	Smallest nucleus        um^2, default 30: the smallest object kept

	-> Use Local for dim nuclei, for nuclei that touch, and when some cells may
	   have no nuclear stain
	-> Automatic suits one bright nucleus in a darker cell, including a stain
	   that also labels the rest of the cell faintly
	-> Use one of them for every condition you compare

The top of the window counts the nuclear objects found on this selection and gives
the color key. A line in red says what is wrong, such as no nucleus found.

	Re-render overlay       finds the nucleus again at the settings typed
	Hide nucleus            shows the nuclear channel alone, until pressed again
	Assess different image  another selection at the same settings
	Smart settings          the comparison below, from this selection and these
	                        settings
	Accept settings and measure all images   goes on to the readouts window

The preview shows the nuclear channel in gray, with:
	magenta          the nucleus, the largest object, its holes filled
	yellow outline   the selection, from Segmentation


SMART SETTINGS

Tunes Local. Opened while Automatic is chosen, it searches Local's settings and
comes back to the preview window on Local.

Shows two selections, one above the other. Each column is one group of settings on
both of them, with the nucleus found filled in magenta. The settings you came with
are marked "current".

	1. Click the best column to refine it. Click an image in it again for more
	   of it outlined on that selection, and again for less. The two images of
	   a column can ask for different things
	2. "Run next round" searches from the column you marked. Later rounds show
	   only columns that answer your marks. A line in red says so when nothing
	   tried could do that
	3. When a column looks right on both selections, click it so both images are
	   marked Refine (green), and press "Accept settings". The preview window
	   opens on those settings, where you can still change them

	-> The columns go from least to most outlined. Under each image is
	   the share of the selection outlined
	-> "New selection for row 1" and "New selection for row 2" put another
	   selection, drawn at random, in that row. Nothing on the window says which
	   image or condition a selection comes from, so you judge blinded
	-> "View many selections" shows the marked column on up to ten other
	   selections, to look at. Click one to see it alone, "Hide overlay" to see
	   the nuclear channel alone, and "Back to Smart settings" to go back
	-> "Hide nuclei" shows the nuclear channel alone
	-> Each row's whole selection is on the left, with a cyan square around the
	   part the columns show. Click it to look at another part. Magnification
	   sets how large that part is shown
	-> The yellow line is the edge of the selection. Only what lies inside it is
	   measured
	-> It searches Local intensity, 4 to 30%, and Nucleus split. Smoothing and
	   Smallest nucleus stay as they are in the preview window
	-> Each round tries only as many settings as fit on your screen, usually 4
	   or 5. If it shows fewer, the others looked the same on both selections or
	   did not answer your marks
	-> With only one selection to show, the window has one row


SEGMENTATION

LOCAL is FluoroMAP's nucleus finder, the one Many nuclei uses, adapted to one
nucleus:
	1. The program measures how bright and how wide this selection's own nucleus
	   is. A nucleus no brighter than the field background is not a nucleus
	2. Each pixel is compared with the average around it, over an area 2.5 times
	   as wide as the nucleus. It is kept when it stands above that average by
	   Local intensity's percent of the nucleus's brightness
	3. Small gaps are bridged, the edge is smoothed, holes are filled, and
	   touching nuclei are separated when Nucleus split is on
	4. The objects are cut to the selection's outline, and any smaller than the
	   smallest nucleus are dropped

A DIM NUCLEUS AND A BRIGHT ONE OF THE SAME SIZE MEASURE THE SAME, because the
setting is a percent of each nucleus's own brightness. How loosely the selection
is drawn around the nucleus barely matters either.

AUTOMATIC works on each selection by itself:
	1. The background is subtracted (rolling ball, 300 px) and the image is
	   blurred a little (1.5 px)
	2. Otsu's threshold is taken from the pixels inside the selection's outline,
	   and the pixels above it are kept
	3. The edge is smoothed, objects smaller than the smallest nucleus are
	   dropped, and holes are filled
The threshold depends on everything inside the outline, so a nucleus can measure
smaller when the selection is drawn tightly around it. Selections drawn alike
compare best.

A NUCLEUS CUT BY THE SELECTION'S OUTLINE is measured as the part inside, flat
edge included. Draw selections that hold the whole nucleus. A small sliver
usually falls under the size cutoff and is left out.


REPEAT ANALYSIS

A repeat uses the same nuclear channel, readouts and their boxes, channels,
field background box, Save masks only, mask and segmentation settings, and the
pixel size if you typed one.

An analysis made with Otsu's threshold is repeated with Automatic at its own
settings, and gives the same nuclei. One made with Triangle, Default or Yen, which
this program no longer offers, is repeated with Local at its default settings and
that analysis's size cutoff. Its areas and shapes will not match, and the
end-of-run window says so.


Each row starts with Condition, Image, Selection, Channel, Measurement, Object
and Selection_Set, and the readouts follow.
