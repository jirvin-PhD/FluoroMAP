FluoroMAP Hub:
FluoroMAP Measurement processing:
NOTE: every command it runs comes with Fiji (3D blurs, Find Connected Regions,
Skeletonize (2D/3D), Analyze Skeleton (2D/3D)). No update site is needed.


Mitochondrial morphology 3D measures the mitochondrial network through the
whole depth of each selection, instead of on a 2D projection.
	-It reads selections with their z planes: 3D Selections/ in each
	 condition's folder in _FluoroMAP Results, which Segmentation saves when Save
	 full z stacks is On in Setup. For 2D selections, use Mitochondrial morphology
	-NEEDS CONFOCAL OR DECONVOLVED STACKS. In a widefield stack the light
	 from above and below each plane is blur, so the program would measure
	 the blur
	-The steps and settings are those of the 2D Mitochondrial morphology. Every
	 column name ends in _3D, so you can combine a 2D and a 3D results file of the
	 same experiment in the app
	-It takes about 5-20 s a selection on confocal stacks of about 40 planes


Protocol:
1. Run Mitochondrial morphology 3D from the FluoroMAP main menu
	-In the main menu, choose the experiment folder or its _FluoroMAP Results
	 folder. Either way the program reads and writes in _FluoroMAP Results

1a. "Masks", only when another z-stack measurement saved masks for these
   selections. Measure with a mask measures every readout over the whole
   selection, and also inside and outside that mask (see In mask and Outside
   mask, below). Measure without a mask measures each whole selection. The
   mitochondria are found over the whole selection either way. This program's
   own Mitochondrial_Mask is not offered

2. Select the channel containing mitochondria
	-A selection opens on the right, on its middle plane. Press a channel
	 button and it shows that channel
	-Then press Smart settings (the default, blue) or Thresholding settings

3. Smart settings: finds the settings from what you see
	-Each round shows two selections, one per row, with a different setting in
	 each column. Selections are drawn at random and never named, and the settings
	 are not shown. The columns run from the least outlined to the most, and
	 your current settings are marked (current)
	-The images are 3D pictures: each mitochondrion is a tube in its own color over
	 the grey signal, so you can see where mitochondria join, break or pass over
	 each other. "Show object view" shows what each setting outlined instead, and
	 "Show network view" goes back
	-"Render in 3D", over each row, opens that row's whole selection in a window of
	 its own, at the settings of the column you picked, or your current settings
	 before you pick one. Drag to turn it, right-drag to move and scroll to zoom.
	 Leave it open and pick another column to see that one from the same side.
	 "Hide overlay" leaves the grey signal alone, and "Show overlay" brings the
	 mitochondria back
	-"Show planes" shows the same settings on the z planes, with the outlined
	 parts in magenta. The slider under the whole selection steps through the
	 planes. "Show 3D" goes back
	-Click the column that looks best. Click an image in it again if that row needs
	 more outlined, and again if it needs less. "Run next round" then tries
	 settings close to it
	-Click a whole selection, on the left, to move the part the columns show. "New
	 selection" shows another one in that row, and "View many selections"
	 shows your column on more of them at once, where "Hide overlay" shows the
	 signal alone
	-The search varies the axial blur ratio, the pre-threshold blur, the in-plane
	 ridge and Local intensity. "Accept settings" takes the marked column to the
	 preview
	-If Fiji closes during a search, the setup window offers to resume it

3a. The preview, on both routes: every setting beside one selection
	-The selection opens in 3D. Drag to turn it and scroll to zoom. "Show object
	 view" swaps the tubes for what was outlined, "Show planes" shows it plane by
	 plane, and "Hide mitochondria" leaves only the signal
	-Type a setting and press "Re-render overlay". "Assess different image" shows
	 another selection. "Smart settings" starts a search from the settings shown
	-"Accept settings and measure all images" opens the expanded measurements
	 window (below)
	-Local intensity must be above 0 and Detail size at least 1 um
	-What counts as one object: the outlines are split at the narrow contacts
	 between mitochondria, so a dense network is counted as the tubes it is made
	 of. This changes only the object count, the pictures, the saved mask's
	 numbers and the per-object file

4. Every selection is measured with the settings you accepted. The Log shows the
   progress

5. _Mitochondria 3D Results.csv is saved in the _Measurement - Mitochondria 3D
   folder, inside the _FluoroMAP Results folder, with its settings file beside it
	-Diagnostics/Mito morphology 3D review/ has a picture of every selection, its
	 planes with the outlines and the lines between objects, named <condition>
	 Selection <n> <image>. Look here first when a number seems odd
	-Measured in a mask, the results, settings and review pictures go to a
	 folder named for it: _Measurement - Mitochondria 3D-Nuclear_Mask/
	-EVERY RUN SAVES THE MITOCHONDRIA IT FOUND AS MASKS, one z stack per
	 selection, in _Measurement - Mitochondria 3D/Masks/Mitochondrial_Mask/
	 <condition>/, whichever mask the run measured in. Each object has its own
	 number, which is its Object_Number in the per-object file. The other z-stack
	 measurements offer these masks in their Masks window. Where a run cannot
	 measure a selection, it deletes that selection's mask from an earlier run, and
	 the end-of-run window counts the masks deleted
	-"Save masks only", beside Measure in the expanded measurements window, saves
	 the masks and the settings and measures nothing


The settings:
	Local intensity        how much brighter than its surroundings (the average
	                       around it in 3D) a voxel must be, in % of the
	                       selection's brightest mitochondria. Larger is
	                       stricter. Default 5
	Detail size            how far around each voxel that average is taken, um.
	                       Default 2
	Pre-threshold blur     the blur in each plane before the threshold, sigma in
	                       pixels. 0 is off. Default 1
	In-plane ridge         keeps a voxel only where the signal peaks in its
	                       plane. Without it the outlines come out about 60%
	                       wider than the mitochondria, and neighbors merge in
	                       dense regions. Holes up to 1.5 um^2 that it cuts in a
	                       swollen mitochondrion are filled again. A real ring,
	                       dark in the middle, stays open. Default on
	Size cutoff            objects smaller than this are removed, um^3.
	                       Default 0.15
	Mito brightness cutoff an object with no voxel this bright, as a % of the
	                       brightest mitochondria, is removed whole. Default 20.
	                       0 is off
	Axial blur ratio       how many times longer the microscope's blur is in z than
	                       in the plane. Every 3D blur uses it. Default 3, the
	                       ratio on confocal stacks through an oil objective. You
	                       cannot type it. Smart settings tries values from 1.5 to
	                       4.5, and the preview names one other than 3. On test
	                       cells, 2.5 or 3.5 instead of 3 changed junctions per
	                       um by about 7%, volume by 6% and length by up to 4%
	The other steps are fixed:
	-The z ridge keeps a voxel only where the signal peaks along z, so two layers
	 of mitochondria about 1.2 um or more apart stay separate
	-Camera hot pixels, bright in every plane, are repaired. This needs the z
	 stack's field background, and the end-of-run window names any selection where
	 it could not be read
	-Every voxel at the selection's top value is kept, so the clipped parts of a
	 saturated stack are not lost
	-Smoothing: a median of radius 1 px on the mask in each plane, before the Size
	 cutoff. It removes one-voxel bridges and notches that the skeleton would draw
	 as small loops and extra junctions
	-Hollow objects are filled in 3D before the skeleton. Voxels that touch at a
	 face, an edge or a corner are one object


Outputs, one row per selection. The headline readouts, ticked to start:
	Mito_Volume_per_Selection_Area_3D - mitochondrial volume per um^2 of the
	                          selection's outline (um^3/um^2)
	Mean_Branch_Length_um_3D  - the 3D skeleton's length over its branches:
	                            the average length of one branch, from a
	                            junction or a free end to the next. The 2D
	                            program measures a branch differently, so do not
	                            compare the two
	Mito_Width_um_3D          - mean width of the mitochondria in the plane,
	                            twice the distance from the skeleton to the
	                            outline's edge

	 -> THE BLUR IN Z MAKES VOLUMES ABOUT 3 TIMES TOO LARGE. Compare them only
	    between selections of one experiment. The branch aspect ratio, tortuosity,
	    solidity, aspect ratio and form factor of the 2D program are left out for
	    the same reason
	 -> The volume is per um^2 of OUTLINE. An outline does not say how tall the
	    cell is

	The "expanded measurements" window opens after you accept the settings. Its first row
	is Output: Population, the results file alone, or Per object, which also writes a
	row per mitochondrion in a second file (see Per object, below). Then each readout
	has a row with three boxes, Total, In mask and Outside mask, and each box ticked
	is a column. The mask boxes are grayed without a mask. The three readouts above
	and QC_Touches_Stack_End_3D are ticked to start. Tick at least one. The other
	readouts:
	  Network
		Mito_Length_per_Selection_Area_3D - 3D skeleton length per um^2 of outline
		Junctions_per_Mito_Length_3D - branch points per um of skeleton. Higher
		                            means more networked
		Ends_per_Mito_Length_3D    - free ends per um of skeleton. Higher means
		                            more fragmented
	  Object count
		Mito_Count_3D     - Mito count: the objects after the outlines are split at
		                    their narrow contacts (see "What counts as one
		                    object" in step 3). A piece under the Size cutoff is
		                    joined to a neighbor
		Mito_Count_per_100_um2_Selection_Area_3D
	  Totals and counts
		Selection_Area_um2_3D, Mito_Volume_um3_3D, Mito_Length_um_3D,
		N_Ends_3D, N_Junctions_3D, N_Branches_3D
	  Quality control
		Mito_Depth_um_3D   - the depth from the first plane the mask reaches to
		                    the last
		Depth_Brightness_3D - the brightest mitochondrial voxels in the upper half
		                    of that depth over those in the lower half. Far from 1
		                    means the signal changes with depth, so the dimmer
		                    half may be undercounted
		QC_Touches_Stack_End_3D - 1 when the mask reaches the first or last plane,
		                    so the stack may cut mitochondria off
		QC_Hot_Pixels_3D   - camera hot pixels repaired in the selection. Total
		                    only
	A ratio or mean with nothing to measure is NA, never 0.

In mask and Outside mask (a mask chosen in step 1a):
	-The mitochondria are found over the whole selection. Each readout is then
	 measured in two regions, the selection inside the mask and the selection
	 outside it, through every plane. The columns have the mask's name before the
	 unit: Mito_Volume_in_Nuclear_Mask_um3_3D
	-Selection_Area_..._um2_3D is the region's average area per plane, so a mask
	 over half the planes gives half the outline's area. The readouts per um^2 of
	 selection divide by it
	-An object that crosses the mask's edge counts on both sides
	-THE MASK'S EDGE ADDS NO FREE ENDS. The skeleton is the whole selection's, and
	 each part of it counts where it lies. A branch counts by the share of its
	 voxels inside the region, so N_Branches_3D can be 0.5. In and Outside add up
	 to Total for the volume, length, free ends, junctions and branches
	-A region with no voxels has Selection_Area 0 and NA for every other
	 readout. A selection with no mask saved is skipped and named, and its own
	 Mitochondrial_Mask is still saved

Per object (the Output row):
	-Per object also writes _Mitochondria 3D Objects.csv beside the results
	 (_Mitochondria 3D-<mask> Objects.csv in a mask's folder), a row per
	 mitochondrion. The analysis apps cannot read it
	-COLUMNS: Label (which selection and channel), Object_Number, Part when a mask
	 is used (In mask, Outside mask, or Both, where its voxels lie), then
	 Mito_Volume_um3_3D, always, each readout ticked in any box that one
	 mitochondrion can have, and last, always, QC_Touches_Stack_End_3D, 1 when it
	 reaches the stack's first or last plane
	-A branch can run from one object into the next. Each branch counts in each
	 object by the share of its voxels there, so N_Branches_3D can be a fraction.
	 Over a selection's objects the volume, length, free ends, junctions and
	 branches add up to the selection's own
	-NOT IN IT: the readouts per um^2 of outline, the count, the outline's
	 area, Depth_Brightness_3D and the hot pixels

A MITOCHONDRION ON THE STACK'S FIRST OR LAST PLANE may have been cut off by the
stack. The last row of the expanded measurements window, Objects on the stack's
first or last plane, says what to do with it:
	Measure them as found   the default
	Leave their size and shape blank   every readout in its per-object row is NA
	                        except the flag
The results file describes the whole network, so it is the same either way. The
end-of-run window and the settings count these mitochondria and name their
selections.

A SELECTION WHOSE MASK LEAVES NO SKELETON IS STILL MEASURED. Its length, free
ends, junctions, branches and width, and every readout made from them, are NA,
never 0. Its volume, count, area, depth and flag are measured, and the end-of-run
window counts and names it. It happens when the mask is very small or only one
plane thick.

Skeletonize sometimes erases a small piece of the mask completely, about one piece
in twenty. The program skeletonizes those pieces again on their own. The settings
count them, and any that still have no skeleton.
