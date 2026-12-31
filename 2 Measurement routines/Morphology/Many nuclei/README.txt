FluoroMAP Hub:
FluoroMAP Measurement processing:


Many nuclei finds every nucleus in each selection and counts and measures them.
It is for a selection that holds many cells: an organoid, a tissue section, a
colony or a multinucleated cell. For a selection that is one cell, run Nuclei.
	-Draw each organoid as a selection of its own, and its row is that organoid
	-The program stops if the selections are nuclei, since each holds only one
	-Needs a nuclear stain in one of the channels kept by the Setup macro
	-Identical acquisition settings and disabled auto-set exposure/detector-voltage are highly recommended but not required
	-Check the pixel size of your data first: open an image, then Image>Properties


"ManyNuclei Measurement.ijm"
Measures every selection in the "Individual Selections" folders.
In the main menu, choose the experiment folder or its _FluoroMAP Results folder.
Either way the program reads and writes in _FluoroMAP Results.
Results are saved as _Many nuclei Results.csv in the _Measurement - Many nuclei
folder, inside the _FluoroMAP Results folder, or as _Many nuclei-<mask> Results.csv
in _Measurement - Many nuclei-<mask> when measured in a saved mask.
Many nuclei Settings.csv and the nucleus results file are saved beside it. Every
selection's nuclei are saved in
_Measurement - Many nuclei/Masks/Many_Nuclei_Mask, whichever mask the run measured
in.


THE WINDOWS, IN ORDER

	Many nuclei (the first window)  how the nuclei are found: Thresholding,
	                            Cellpose-SAM or cyto3
	Masks                       only when another measurement saved a mask for
	                            these selections (Many_Nuclei_Mask is not
	                            offered)
	Many nuclei                 the nuclear channel, with a selection beside
	                            it, then Smart settings or Segmentation
	                            settings
	Pixel size required         only for selections with no micron size
	Many nuclei - Channel N preview  the settings, with a preview to check
	Many nuclei - readouts      the channels to measure, the readouts and
	                            their boxes, the field background. Measure or
	                            Save masks only

Smart settings compares a range of settings side by side and takes your pick to
the preview window. Segmentation settings goes straight to that window, which has
a Smart settings button of its own. If you applied another experiment's
settings with Repeat analysis, every window opens on them.


HOW THE NUCLEI ARE FOUND

	-> The program uses Image processing's nucleus finder. It compares each
	   pixel with the mean of its surroundings, then splits touching nuclei at
	   the neck that joins them. Each nucleus is outlined at half its own
	   height above the background. Image processing measures that share on
	   each image instead. With a selection over each of BBBC039's 50 test
	   fields it scores F1 0.975 against the hand-drawn nuclei with tuned
	   settings, as Image processing does, and 0.971 at the defaults
	-> The nuclei are found over the selection's whole box, then cut to its
	   outline. Everything is measured inside the outline
	-> Each nucleus's height is measured from the field background saved with
	   the selection for the nuclear channel. A selection with none uses the
	   median of its box, and the end-of-run window names it. With "Use the
	   selection's own background" ticked, every selection uses the median of
	   its box
	-> THE NUCLEI ARE NUMBERED THROUGH THE IMAGE: a second selection in the
	   same image continues after the first one's nuclei, so no two nuclei
	   of an image share a number


SMART SETTINGS

Shows two selections, one above the other. Each column is one group of settings on
both of them, with the nuclei found filled in magenta. The settings you came with
are marked "current".

	1. Click the best column to refine it. Click an image in it again for more
	   nuclei on that selection, and again for fewer. The two images of a column
	   can ask for different things
	2. "Run next round" searches from the column you marked. Later rounds show
	   only columns that answer your marks. A line in red says so when nothing
	   tried could do that
	3. When a column looks right on both selections, click it so both images are
	   marked Refine (green), and press "Accept settings". The preview window
	   opens on those settings, where you can still change them

	-> The columns go from fewest to most nuclei. Under each image are the
	   number of nuclei and how many there are per 100 um2
	-> "New selection for row 1" and "New selection for row 2" put another
	   selection, drawn at random, in that row. Nothing on the window says which
	   image or condition a selection comes from, so you judge blinded
	-> "View many selections" shows the marked column on up to ten other
	   selections, to look at. Click one to see it alone, "Hide overlay" to see
	   the nuclear channel alone, and "Back to Smart settings" to go back
	-> "Hide nuclei" shows the nuclear channel alone. "Show object view" gives each
	   nucleus its own color
	-> Each row's whole selection is on the left, with a cyan square around the
	   part the columns show. Click it to look at another part. Magnification
	   sets how large that part is shown
	-> The yellow line is the edge of the selection. Only what lies inside it is
	   measured
	-> It searches Nucleus threshold, 2 to 80, and Nucleus split, from about a
	   twentieth to 0.8 of the selection's typical nucleus radius. Smallest
	   nucleus and the two boxes stay as they are in the preview window
	-> Each round tries only as many settings as fit on your screen, usually 4
	   or 5. If it shows fewer, the others looked the same on both selections or
	   did not answer your marks
	-> With only one selection to show, the window has one row


THE PREVIEW WINDOW, beside one selection drawn at random, with every nucleus filled
in magenta and a gap where two meet

	NUCLEUS DETECTION
	Nucleus threshold       default 8: how much brighter than the mean of its
	                        surroundings a nucleus must be. Raise it if haze or
	                        cytoplasm comes in, lower it if dim nuclei are lost
	Use the selection's own background   off to start. Off measures each
	                        nucleus from the field's most common level outside
	                        the selections, which Segmentation recorded, for
	                        nuclei on a dark field, crowded or not. On measures
	                        from the middle level of the selection's own box,
	                        for nuclei inside tissue that glows, such as an
	                        embryo. There the field outside is much darker than
	                        the tissue and would make the outlines far too
	                        large
	POSTPROCESSING
	Nucleus split           um, default 0.5: how much thicker a nucleus's middle
	                        must be than the neck it shares with a neighbor for
	                        the two to be split. Lower splits more. 0 is off
	Smallest nucleus        um^2, default 30: the smallest object kept. The
	                        smoothing and trimming of the outlines scale with it
	Leave out nuclei cut by the selection's edge   off to start. Off measures the
	                        part of the nucleus inside the outline and flags the
	                        nucleus. On leaves it out. A nucleus whose part
	                        inside is smaller than the smallest nucleus is
	                        always left out

The top of the window counts the nuclei and the ones the selection's edge cuts, and
gives the color key. Tune until every nucleus is filled once.

	Re-render overlay       finds the nuclei again at the settings typed
	Hide nuclei             shows the nuclear channel alone, until pressed again
	Assess different image  another selection at the same settings
	Smart settings          the comparison above, from this selection and these
	                        settings
	Accept settings and measure all images   goes on to the readouts window


UNDER CELLPOSE the nuclei are Cellpose's, found over the selection's box of
the nuclear channel. The smallest nucleus, the cut to the outline, the edge
rule, the numbering, the readouts and the nucleus results file are the same.

	CELLPOSE-SAM   the newest Cellpose model. Seconds to a minute a
	              selection
	CYTO3          the previous Cellpose model, about twice as fast
	-> The first run downloads and installs Cellpose, one time only. The Log
	   says how large the download is. After that Cellpose starts once a run,
	   straight after the first window
	-> The run uses one nucleus size, in microns, for every selection. Cellpose
	   measures the nuclei on up to ten selections and the run takes the
	   median. cyto3 runs at that size. Cellpose-SAM needs no size, but where
	   the nuclei are over 90 pixels across they are scaled to 60 pixels first.
	   A repeat uses the size its analysis recorded
	-> The setup window has Continue only, with no Smart settings
	-> The preview window has Smallest nucleus and the edge box, with a line
	   naming the model and its size. Re-render overlay applies them without
	   running Cellpose again
	-> Cellpose's own settings are fixed. The settings file names the model,
	   its software, the size, the device it ran on, the time it took and the
	   papers to cite


THE READOUTS, each with three boxes, Total, In mask and Outside mask

One row per selection per channel measured, with each part's nuclei taken together:
	Nuclei_Count             how many nuclei the selection holds. With each
	              organoid its own selection, the nuclei per organoid
	Nuclei_Mean_ and Median_Area_um2   the mean and the median of their
	              whole areas
	Nuclei_Total_Area_um2    their pixels times a pixel's area
	Nuclei_Mean_Intensity    over every nucleus's pixels
	In a mask, such as an organoid's body, also:
	Nuclei_Area_Fraction     the share of the region the nuclei fill
	Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio   the nuclei's mean over the
	              mean of the rest of the region
	-> With a mask, a nucleus counts in each part it has a pixel in, with its
	   whole area in the mean and the median
	-> A part with no nucleus has a count and a total area of 0, and its means
	   are NaN. A selection with no nucleus at all is skipped and named
	-> With no intensity readout ticked there is one row per selection, with
	   Channel 1 as a placeholder. The settings file says which channel the
	   nuclei were found in


THE NUCLEUS RESULTS FILE, _Many nuclei Nucleus Results.csv beside the results
(_Many nuclei-<mask> Nucleus Results.csv in a mask), has a row per nucleus per
channel measured. Selection is the nucleus's number, its label in
Many_Nuclei_Mask, and Object is Nucleus. Then come its area and Nuclei's shape
descriptors, its centroid in microns, its mean intensity and integrated
density, QC_Touches_Selection_Edge, and with a mask the share of its pixels
inside the mask.
	-> Measurement processing reads the nuclei as it reads cells, pooled
	   within a condition across its selections. To analyze one organoid's
	   nuclei on their own, give each organoid a condition folder of its own
	-> Load this file on its own. It cannot be combined with the selections'
	   results, and two nucleus files can be combined only when they come from
	   one Many nuclei run
	-> Save masks only writes no nucleus file. One from an earlier run stays
	   where it is, and the end-of-run window says so


MANY_NUCLEI_MASK AND SAVE MASKS ONLY

Every run saves the nuclei it measured as Many_Nuclei_Mask, one file per
selection, each nucleus labeled with its number through the image. Another
measurement made in this mask offers Per object: a row per nucleus. Where a run
finds no nucleus in a selection, it deletes that selection's mask from an earlier
run, and the end-of-run window counts the masks deleted.

SAVE MASKS ONLY, in the readouts window, finds every nucleus and saves the
masks, the settings and the record entry, and measures nothing.


REPEAT ANALYSIS

A repeat uses the same nuclear channel, readouts and their boxes, channels,
field background box, Save masks only, mask, segmentation settings, method and
Cellpose size, and the pixel size if you typed one.
