FluoroMAP Hub:
FluoroMAP Measurement processing:
NOTE: requires the AnalyzeSkeleton plugin (comes with Fiji)


Mitochondrial morphology finds the mitochondria in each selection and measures
how much there is, how long the branches are and how fragmented the network is.
	-Identical acquisition settings and disabled auto-set exposure/detector-voltage are highly recommended but not required
	-Each selection should be the outline of a single cell. Rectangular and oval
	 selections are not suitable
	-Resolution matters more here than in any other 2D measurement. Structures
	 thinner than about two pixels cannot be skeletonized reliably
	-Check the pixel size of your data first: open an image, then
	 Image>Properties. Every readout in microns depends on it


Protocol:
1. Run Mitochondrial morphology from the FluoroMAP main menu
	-In the main menu, choose the experiment folder or its _FluoroMAP Results
	 folder. Either way the program reads and writes in _FluoroMAP Results

1a. "Masks", only when another measurement saved masks for these selections
   (Nuclear_Mask, Puncta_Mask_Channel<N>, an Other structure's <Name>_Mask)
	-Measure with a mask measures every readout over the whole selection, and
	 also inside and outside that mask (see In mask and Outside mask, below).
	 Measure without a mask measures each whole selection. With several masks
	 you then pick one
	-The mitochondria are found over the whole selection either way
	-This program's own Mitochondrial_Mask is not offered

2. Select the channel containing mitochondria
	-The first cell opens on the right. Press a channel button and the cell
	 shows that channel, so you can see which one holds the mitochondria
	-Then press Smart settings (the default, blue) or Thresholding settings.
	 With Smart settings, you pick the best outlines from a range of settings
	 and then go to the window in step 3. Thresholding settings goes straight
	 to that window
	-If ImageJ closed part way through a search, a third button comes first:
	 Resume Smart settings at round N. It resumes only on the channel that was
	 searched. With another channel chosen it starts a new search
	-If the images have no pixel size in microns, the program asks for one

2a. Smart settings, if you chose it
	-Two selections are shown, one above the other, and each column is one group
	 of settings on both of them. The mitochondria found are filled in magenta.
	 The columns go from least to most outlined, and the settings you came with
	 are marked "current". Under each image are the number of mitochondria and
	 the share of the selection outlined
	-Click a column to refine it. Click an image in it again to outline more on
	 that selection, and again to outline less. The two images of a column can
	 ask for different things
	-"Run next round" searches from the column you marked. Later rounds show only
	 columns that answer your marks: more, less, or about as much on each
	 selection. A line in red says so when nothing tried could do that
	-"New selection for row 1" and "New selection for row 2" put another
	 selection, drawn at random, in that row. Nothing on the window says which
	 image or condition a selection comes from, so you judge blinded
	-"View many selections" shows the marked column on up to ten other
	 selections, drawn at random, to look at. Click one to see it alone, "Hide
	 overlay" to see the signal alone, and "Back to Smart settings" to go back
	-When a column looks right on both selections, click it so both images are
	 marked Refine (green), and press "Accept settings". Those settings go to the
	 window in step 3, where you can still change them
	-"Hide mitochondria" shows the signal alone. "Show object view" gives each
	 mitochondrion its own color
	-Each row's whole selection is on the left, with a cyan square around the part
	 the columns show. Click it to look at another part. Magnification sets how
	 large that part is shown. The other buttons are under the images
	-The yellow line is the edge of the selection. Only what lies inside it is
	 measured
	-It searches the Pre-threshold blur, the Local intensity and the Detail size
	 (2 or 2.5 um). The Size cutoff and the Mito brightness cutoff stay as they
	 are in the step 3 window
	-Each round tries only as many settings as fit on your screen, usually 4 or 5.
	 If it shows fewer, the others looked the same on both selections or did not
	 answer your marks
	-The same window stays open for the whole search. While a round is drawn it is
	 grayed out, and it comes to the front when the round is ready
	-An experiment with only one selection shows one row

3. The Mito visualization window, left, beside the preview, right
	-The preview shows the cell with everything detected painted over it in
	 white and the skeleton in magenta. The signal still visible around the white
	 is what was NOT detected, so compare the two while you tune
	-The yellow outline is the edge of the cell
	-"Show object view" fills each object in its own color, so you can see where
	 mitochondria are split or joined. "Show network view" goes back to the white
	 and the skeleton
	-"Hide overlay" shows only the signal, and "Show overlay" brings the marks
	 back
	-'This selection', at the top of the window, gives the number of structures,
	 the share of the cell they cover, and the color key
	-Brighter and Reset change only the picture

4. Adjust settings until the mask matches what you can see:
	-Detail size - the size, in microns, of the area around each pixel that Local
	 intensity compares it with. Default 2.00. Too small an area misses most of a
	 thick or crowded network, because every pixel there has bright neighbors. On
	 one set of cells 1, 2 and 3 um found 3, 11 and 14% of the cell
	-Local intensity - how much brighter than its surroundings a pixel must be to
	 count, as a % of the cell's brightest mitochondria. LARGER IS STRICTER.
	 Default 5.00. A negative value is taken as 0
	-Pre-threshold blur - the sigma, in pixels, of a Gaussian blur applied before
	 the threshold. Default 1.00
	-Size cutoff - the smallest structure kept, in square microns. Default 0.05
	-Mito brightness cutoff - a structure with no pixel this bright, as a % of the
	 cell's brightest mitochondria, is removed whole. It removes specks of
	 cytoplasm, mostly in cells with few mitochondria, and never trims an
	 outline. Default 20. 0 is off

	 -> "THE BRIGHTEST MITOCHONDRIA" is the cell's 99.7th percentile above its
	    1st, after the Pre-threshold blur. Because both cutoffs are a share of
	    it, a dim cell and a bright one are treated alike

	 The other steps are fixed:
	-The half cut: a pixel is kept only if it is at least 40% as far above its
	 surroundings as the brightest pixel within 0.35 um of it. This separates two
	 bright mitochondria with a dim gap between them. A tubule with deep beads
	 along it can split at a bead
	-Smoothing: a median of radius 1 px on the mask, after the half cut and
	 before the Size cutoff. It removes one-pixel bumps, notches and holes that
	 the skeleton would draw as spurs and small loops
	-Every pixel at the cell's top value is kept, so the clipped parts of a
	 saturated cell are not lost

5. The buttons:
	-"Re-render overlay" (or Enter) redraws the same cell with the settings you
	 typed. "Assess different image" checks them on another cell
	-"Smart settings" searches on this cell (step 2a), starting from the settings
	 in the window
	-"Debug: Walk through thresholding steps" redraws this cell and stops after
	 each step, from the blur to the skeleton, showing that step's picture beside
	 the mito channel. "Previous step" and "Next step" go through them, and
	 "Skip to the outline" finishes
	-A field that is blank, or is not a number, keeps its last value

6. When you are satisfied, press "Accept settings and measure all images" (green,
   bottom left). Closing the window instead stops the program

6a. The "expanded measurements" window opens next. Its first row is Output:
   Population, the results file alone, or Per object, which also writes a row per
   mitochondrion in a second file (see Per object, below). Then each readout has
   a row with three boxes, Total, In mask and Outside mask, and each box ticked is
   a column. The mask boxes are grayed unless you chose a mask in step 1a. The
   three headline readouts are ticked to start. Tick as many as you want, at least
   one, then press Measure

6b. "Save masks only", beside Measure, saves the mitochondria found in every
   selection as Mitochondrial_Mask and measures nothing. You don't need to tick
   anything

7. _Mitochondria Results.csv is saved in the _Measurement - Mitochondria folder,
   inside the _FluoroMAP Results folder, with Mitochondria Settings.csv beside it
	-Measured in a mask, both go to a folder named for the mask:
	 _Measurement - Mitochondria-Nuclear_Mask/_Mitochondria-Nuclear_Mask
	 Results.csv
	-EVERY RUN SAVES THE MITOCHONDRIA IT FOUND AS MASKS, one per selection, in
	 _Measurement - Mitochondria/Masks/Mitochondrial_Mask/<condition>/, whichever
	 mask the run measured in. Each mitochondrion has its own number in the mask,
	 which is its Object_Number in the per-object file. The other measurements
	 offer these masks in their Masks window, so you can measure Intensity inside
	 the mitochondria, for example. A selection with nothing found saves an empty
	 mask
	-Where a run cannot measure a selection, it deletes that selection's mask
	 from an earlier run, and the end-of-run window counts the masks deleted


Outputs, one row per selection. Each row starts with Condition, Image, Selection,
Channel, Measurement, Object and Selection_Set. The three headline readouts say how
much mitochondria there is, how long its branches are and how fragmented it is:
	Mito_Area_per_Selection_Area - fraction of the selection occupied by
	                           mitochondria. How much, not what shape
	Mean_Branch_Length_um    - the average length of one branch, tip to tip:
	                           Analyze Skeleton's length, plus the distance to
	                           the mask's edge at each free end, since a
	                           skeleton stops about that far short of the tip.
	                           A dot whose skeleton is one point is one branch,
	                           about as long as its own width. This is how
	                           Nellie measures a branch (Lefebvre et al., Nature
	                           Methods 2025), so it is not Mito_Length_um over
	                           N_Branches. The 3D program measures a branch
	                           differently, so do not compare the two
	Ends_per_Mito_Length     - free ends per um of network (the skeleton's
	                           length): N_Ends over Mito_Length_um. Every break
	                           adds two ends, so it rises as the network
	                           fragments, whatever the amount of mitochondria.
	                           A dot counts as two free ends and its own width
	                           of length

	 -> THE BRANCH LENGTH, THE BRANCH ASPECT RATIO AND THE WIDTH depend on where
	    the mask's edge falls, so they change with the threshold more than the
	    others do. Compare them only across runs at the same settings

	The other readouts, one box each:
	  Object count and shape - each connected structure in the mask counts as one
	  mitochondrion
		Mito_Count_per_100_um2_Selection_Area - Mito count per 100 um^2:
		                    separate objects per 100 um^2 of selection. Rises
		                    as the network breaks into pieces, and also when
		                    more mitochondria are found
		Mean_Inverse_Circularity - Mean form factor: each object's
		                    perimeter^2 / (4 pi area), averaged. This is the
		                    "form factor" of the mitochondria literature. 1 is
		                    a disc, and longer or more branched objects are
		                    higher. It is the inverse of Outline shape's
		                    Form_Factor (4 pi area / perimeter^2, at most 1),
		                    so it has its own name. For objects a few pixels
		                    across it says little about their shape
		Mean_Aspect_Ratio - Mean ellipse aspect ratio: each object's
		                    fitted ellipse, major axis over minor, averaged.
		                    1 is round, higher is elongated
		Mean_Solidity     - each object's area over its convex hull's,
		                    averaged. Below 1 means branched or bent objects
		Mito_Count        - Mito count. The number of separate structures. A
		                    connected network counts as one
	  Branches and network
		Mean_Branch_Aspect_Ratio - each branch's tip to tip length over its
		                    width (the median width along the branch), the
		                    larger over the smaller, averaged. Long thin
		                    tubules are high, round dots 1
		Mean_Branch_Tortuosity - each branch's skeleton length over the
		                    straight distance between its two ends, averaged.
		                    1 is straight. Closed loops are left out. Short
		                    branches cannot bend much, so it is near 1 in a
		                    fragmented cell
		Junctions_per_Mito_Length - branch points per um of skeleton. Higher
		                    means a more branched network. It does not tell
		                    fragments from a network
		Mean_Mito_Width_um - twice the distance from each skeleton pixel to
		                    the mask's edge, averaged along the skeleton. A
		                    mask n pixels wide measures n + 1. Dots and tubules
		                    are both near the diffraction limit (0.46 to 0.60
		                    um in 90% of one set of 124 cells), so only real
		                    swelling changes it much
	  Totals and counts
		Mito_Area_um2      - Mito area (um^2)
		Mito_Length_um     - Mito length (um), along the skeleton, a one-point
		                     dot counted as its own width
		Selection_Area_um2 - Selection area (um^2)
		N_Ends            - Free ends, two for a one-point dot
		N_Junctions       - Junctions
		N_Branches        - Branches

	A ratio or mean with nothing to measure is NA, never 0. A cell with no
	mitochondria has an area and counts of 0, and NA for the per-um and mean
	readouts.


In mask and Outside mask (a mask chosen in step 1a):
	The mitochondria are found over the whole selection. Each readout is then
	measured in two regions, the selection inside the mask and the selection
	outside it. The columns have the mask's name before the unit:
	Mito_Area_in_Nuclear_Mask_um2, N_Ends_outside_Nuclear_Mask.
	-Selection_Area_..._um2 is the region's area, and the area fraction and the
	 count per 100 um^2 divide by it
	-Mito_Area_um2 is the area of mitochondria inside the region
	-EACH OBJECT COUNTS ONCE IN EACH REGION IT REACHES. A mitochondrion that
	 crosses the mask's edge counts on both sides, so In plus Outside can be more
	 than Total. The object means (inverse circularity, aspect ratio, solidity)
	 use its whole shape. Even one pixel on a side counts, so where mitochondria
	 lie along the mask's edge, compare the areas as well as the counts
	-THE MASK'S EDGE ADDS NO FREE ENDS. The skeleton is the whole selection's, and
	 each part of it counts where it lies:
		N_Ends         the skeleton's own free ends inside the region
		N_Junctions    the junctions inside the region
		N_Branches     each branch counts by the share of its pixels inside
		               the region, so it can be 3.5. Mito_Length_um is each
		               branch's length times that share
		the branch means   each whole branch's length, aspect ratio and
		               tortuosity, weighted by that share
		Mean_Mito_Width_um  the width at the skeleton pixels inside the region
	 So Mito_Area_um2, Mito_Length_um, N_Ends, N_Junctions and N_Branches of In and
	 Outside add up to Total
	-A region with no pixels (a mask over the whole selection leaves Outside
	 empty) has Selection_Area 0 and NA for every other readout. A region with
	 pixels and no mitochondria has 0 area, 0 objects, 0 ends and NA for the
	 per-um and mean readouts
	-A selection with no mask saved, or one of another size, is skipped and
	 named, and gets no row. Its Mitochondrial_Mask is still saved


Per object (the Output row, step 6a):
	Per object also writes _Mitochondria Objects.csv beside the results
	(_Mitochondria-<mask> Objects.csv in a mask's folder), a row per
	mitochondrion. Measurement processing and the other analysis apps cannot read
	it.
	-COLUMNS: Label (which selection and channel), Object_Number, then Part when a
	 mask is used (In mask, Outside mask, or Both, where its pixels lie), then
	 Mito_Area_um2, always, and each readout ticked in any box that one
	 mitochondrion can have. The shape columns drop "Mean_": Inverse_Circularity,
	 Aspect_Ratio, Solidity
	-Over a selection's objects, the area, length, free ends, junctions and
	 branches add up to the selection's own
	-NOT IN IT: the area fraction, the count, the count per 100 um^2 and the
	 selection's area, which describe the selection


Mitochondria Settings.csv records every setting with its unit, the fixed steps, the
mask measured in, the readouts written, the masks saved, the pixel size and the
number of selections skipped. Repeat analysis repeats a run with the same answers.


When the run finishes:
	-The Log shows the progress while it runs. A window at the end says how many
	 cells were measured and skipped
	-A skipped cell is named with its reason. A missing outline, or an outline
	 that does not fit the image, means the file was added or saved again by
	 hand. "Brightest mitochondria unavailable" means the cell's intensities have
	 no spread, usually a blank image or the wrong channel
	-A MISMATCH line means the numbers of files, cells and rows do not agree. Do
	 not upload that run's results
	-A selection whose pixel size differs from the first by more than 1% is
	 counted and measured with its own
