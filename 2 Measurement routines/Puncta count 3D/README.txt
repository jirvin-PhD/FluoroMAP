FluoroMAP Hub:
FluoroMAP Measurement processing:
NOTE: every command it runs comes with Fiji (3D blurs and filters, Find
Connected Regions). No update site is needed.


Puncta count 3D counts bright spots through the whole depth of each selection,
instead of on a 2D projection
	-A punctum is counted once, however many planes it spans. Puncta stacked
	 about 1 um or more apart in z are counted separately. Closer than that, the
	 microscope's blur joins them
	-It reads the 3D Selections folder in each condition, which Segmentation and
	 Draw ROIs write for z stacks when Save full z stacks is On in Setup. It does
	 not read 2D selections
	-USE CONFOCAL OR DECONVOLVED STACKS. On a widefield stack much of the light in
	 each plane is blur from above and below, and a 3D threshold counts that blur
	-It uses Puncta count's detection extended to 3D, with the same settings in the
	 same units. Every column name ends in _3D
	-VOLUMES INCLUDE THE BLUR. A punctum measures about 3 times taller in z than it
	 is. Compare volumes only between cells imaged with the same settings, and do
	 not report them as true sizes
	-It counts one channel per run. Run it again for a second channel, which gets its
	 own folder, settings and masks (_Measurement - Puncta_Channel2 3D).
	 Colocalization 3D measures how far two channels' puncta overlap, in the masks
	 the two runs saved
	-A run takes about 2 s per selection (1 to 4 s) on confocal stacks of about 40
	 planes, review picture included


Protocol:
1. Run Puncta count 3D from the main menu: Measurement selection, Z-stacks,
   Puncta (under Thresholding measurements)
	-On the main menu you can choose the experiment folder or its _FluoroMAP
	 Results folder (a copy works too, under any name). Either way the program
	 reads and writes in _FluoroMAP Results
	-The setup window opens first. Press the channel with puncta. It shows on the
	 selection beside the window

2. Choose the folder to test settings on and the one to compare them with.
   'Blinded (random selection)', the default in both, takes selections from any
   folder and shows neither the folder nor the file name

3. Press Smart settings (the default) or Thresholding settings. After a crash,
   'Resume Smart settings at round N' is offered first
	-The Masks window comes next, only when another measurement (Nuclei 3D, or a run
	 on another channel) has saved masks with z planes for these selections. Measure
	 with a mask measures every readout inside and outside it as well (see MASKS).
	 The puncta found are the same either way

4. Smart settings compares settings on two selections side by side (see SMART
   SETTINGS below)

5. The preview shows the channel with its puncta, and every setting beside it (see
   THE SETTINGS)
	-The picture opens on all planes at once. Its slider steps through them one by one
	-'Re-render overlay' (or Enter) redraws the picture with the settings you typed.
	 'Assess different image' shows another selection from the folder chosen under it
	-'Hide puncta' takes the magenta off to show the signal under it
	-'Smart settings' searches again, starting from the settings on screen
	-A field left blank, or not a number, keeps its value
	-'Accept settings and measure all images', the green button, goes on to the
	 readouts. Closing the window stops the program

6. In the readouts window:
	-Output: Population writes a row per selection, which Measurement processing
	 reads. Per object also writes a row per punctum to a second file (see PER
	 OBJECT)
	-Readouts have three boxes each: Total (the whole selection), In mask and Outside
	 mask. The two mask boxes are grayed when you don't measure in a mask. What the
	 detector decided on each selection has one box each. Every Total is ticked to
	 start, and all three boxes are when you measure in a mask. If nothing is ticked,
	 the window comes back with a red line
	-Press Measure to measure every selection. Press Save masks only to save the
	 puncta as masks and measure nothing

7. For Channel 2, the results are saved in _FluoroMAP Results, in
   _Measurement - Puncta_Channel2 3D/_Puncta_Channel2 3D Results.csv
	-When you measure in a mask, the names include it:
	 _Measurement - Puncta_Channel2 3D-<mask>/_Puncta_Channel2 3D-<mask> Results.csv
	-Puncta_Channel2 3D Settings.csv is saved beside the results. It records every
	 setting and how many selections were measured and skipped
	-Diagnostics/Puncta count 3D review/ in the same folder holds a picture of each
	 selection: its planes with the puncta outlined, and the XZ and YZ views. Each is
	 named <condition> Selection <n> <image>, so you can look up any row of the
	 results. Save masks only saves no pictures


SMART SETTINGS finds the settings by eye. Each round shows two selections, one above
the other, with the same settings side by side in columns. The puncta counted are
magenta. Each round tests as many settings as your screen can show at once.
	-Click the column that looks best. Click an image in it again for more puncta
	 (Refine upwards), and again for fewer (Refine downwards). The two selections can
	 be marked differently
	-'Run next round' tests settings closer to your choice. 'Accept settings' keeps the
	 column marked Refine and opens the preview
	-EACH SELECTION OPENS ON ALL ITS PLANES. The slider under it, or the mouse wheel
	 over its images, steps through them one plane at a time. The counts are always for
	 the whole stack
	-'Render in 3D', over each selection's images, opens that selection in 3D in a
	 window of its own, each punctum in its own color. It shows the settings of the
	 column you picked, or the current ones until you pick one. Drag to turn it,
	 right-drag to move it and scroll to zoom. 'Hide overlay' takes the colors off to
	 show the signal alone. It is only for looking, so nothing in it changes a setting
	-Leave it open and pick another column to see that one from the same side
	-The box on the whole selection is the part the columns show. Click the selection to
	 move it. Magnification changes its size
	-'New selection for row 1' and 'New selection for row 2' show the same settings on
	 another selection. 'View many selections' shows the marked settings on up to ten,
	 where 'Hide overlay' shows the signal alone
	-It searches the Background radius, Pre-threshold blur, Local intensity and
	 Brightness cutoff. The other settings are typed in the preview, and a search
	 started from the preview keeps them
	-A selection with no puncta should read 0 in the settings you accept. Compare a
	 treated selection with a control


THE SETTINGS:
	Background radius      the xy sigma of the 3D local mean subtracted as the
	                       local background, um. Default 0.50
	Pre-threshold blur     the xy sigma of the blur before the threshold, um. 0 is
	                       off. Default 0.10
	Local intensity        how far above the selection's median a voxel must be, in
	                       noise widths (1.4826 x the median absolute deviation
	                       inside the selection, over the planes the cell occupies).
	                       Default 3
	Brightness cutoff      an object is kept, whole, only when at least one of its raw
	                       voxels reaches the background plus this many background
	                       widths. 0 is off. This is what gives a count of 0 in a
	                       selection with no puncta. Default 25, which suits confocal
	                       data (Puncta count's default of 8 suits widefield)
	Minimum size           objects smaller than this are removed, um^3. Default 0.02
	Maximum size           objects larger than this are removed, um^3. Default 50
	Split touching puncta  gives one object per local maximum of the blurred signal,
	                       like the 2D watershed. Default on
	Split radius           two maxima closer than this are one punctum, um (3 times
	                       this in z). Default 0.20

	Trim to the peak in z  keeps a voxel only where the signal peaks along z, which
	                       separates puncta stacked closer together than their blur.
	                       Default on
	Trim to the peak in xy keeps a voxel only where the signal peaks in its plane.
	                       Without it, the outlines are about twice as wide as in 2D.
	                       Default on
	Repair camera hot pixels
	                       a pixel that is bright and flat in every plane is a camera
	                       defect, not a punctum. It is replaced, plane by plane, by
	                       the median of its neighborhood. Default on

Fixed: every blur's z sigma is 3 times its xy sigma in microns, because a confocal
microscope blurs about 3 times more in z than in xy. Voxels joined by a face are one
object. The median and the noise are read on the planes the cell occupies.


The columns:
	Puncta_Count_3D               puncta in the selection
	Puncta_Density_per_100_um2_3D puncta per 100 um^2 of the selection's outline
	Selection_Area_um2_3D         the outline's area
	Mean_Puncta_Volume_um3_3D     mean and total volume, which include the
	Total_Puncta_Volume_um3_3D    microscope's blur in z
	QC_Touches_Stack_End_3D       1 when a counted punctum reaches the stack's first
	                              or last plane, so the stack may have cut it off
	What the detector decided on each selection:
	Background_3D, Background_Width_3D
	                              the background and its width
	Brightness_Cut_3D             the raw value an object must reach, 0 when the
	                              cutoff is off
	Local_Median_3D, Noise_Width_3D
	                              the median and noise width the local threshold used
	First_Plane_3D, Last_Plane_3D the planes the cell occupies
	Hot_Pixels_3D                 how many hot pixels were repaired
Each part of a readout you tick is its own column: Total as named above, and In mask
and Outside mask with _in_<mask> or _outside_<mask> before the unit, for example
Puncta_Count_in_Nuclear_Mask_3D, Selection_Area_outside_Nuclear_Mask_um2_3D and
Puncta_Density_in_Nuclear_Mask_per_100_um2_3D.


THE BACKGROUND is the most common raw value outside every outline in the field and
a 4 um margin, over every plane of the z stack. Its width is how far that peak
spreads to its left. Segmentation and Draw ROIs record both.
	-Older selections have no recorded background. The program reads it from the
	 selection's own box outside the outline, where a neighboring cell can raise
	 it. The end-of-run window names them. Run Segmentation again to record it
	-A selection whose background cannot be read (it is 3 or below, or an older
	 selection has too few pixels outside its outline or mostly zeros there) is
	 measured with the brightness cutoff off, and the end-of-run window names it


MASKS

EVERY RUN SAVES THE PUNCTA AS A MASK, Puncta_Mask_Channel<N>, in _Measurement -
Puncta_Channel<N> 3D/Masks/Puncta_Mask_Channel<N>/<condition>/. There is one file
per selection, with every plane, the puncta numbered 1 to N as in the per-object
file, and 0 everywhere else. The masks are saved there even when the run measured
in another mask. The other z-stack measurements then offer them in their Masks
window, and so does Puncta count 3D on another channel. Save masks only writes no
results file or pictures, and ignores any mask you chose in the Masks window. If a
run saves no mask for a selection, it deletes that selection's mask from an
earlier run, and the end-of-run window counts the masks deleted.

MEASURING IN A MASK. The puncta are found over the whole selection, as without a
mask. Each readout ticked is then measured over the whole selection (Total), in
the part inside the mask (In mask) and in the part outside it (Outside mask).
	-A part's area, Selection_Area_um2_3D, is the area it covers on each plane,
	 averaged over the planes. In mask and Outside mask add up to the outline's
	 area. Each part's density divides by its own area
	-A PUNCTUM THE MASK'S EDGE CUTS, in xy or in z, counts once in each part, so
	 the two counts can add up to more than Puncta_Count_3D. Its volume is split
	 between the parts and adds up exactly. If puncta often sit on the mask's
	 edge, compare the volumes instead of the counts
	-A part with no voxels has an area of 0 and NaN for every other readout
	-A selection without the mask, or with one of another size, is skipped, named
	 in the end-of-run window and counted in the settings. Its puncta mask is
	 still saved

PER OBJECT writes _Puncta_Channel<N> 3D Objects.csv (or _Puncta_Channel<N>
3D-<mask> Objects.csv) beside the results, with a row per punctum. The analysis
apps cannot read it.
	Label                 the channel, condition, selection and image
	Object_Number         the punctum's number in that selection, as in the saved mask
	Part                  only in a mask: In mask, Outside mask, or Both for a punctum
	                      the mask's edge cuts, which stays one row
	Mask_Object_Number    only in Many_Nuclei_Mask: the number of the nucleus the
	                      punctum's center is in
	Object_Volume_um3_3D  its volume, which includes the blur
	Mean_Intensity_3D     its mean raw intensity, with no background subtracted
	Summed_Intensity_3D   its voxels' raw intensities added up
	Centroid_X_um_3D,     its center in microns within the selection's crop: x from
	Centroid_Y_um_3D,     the left, y down from the top, z from the top of the
	Centroid_Z_um_3D      first plane
	QC_Touches_Stack_End_3D   1 when it reaches the stack's first or last plane

A PUNCTUM ON THE STACK'S FIRST OR LAST PLANE may continue past the stack. The readouts
window's last row says what to do with it:
	Measure them as found               the default
	Leave their size and shape blank    its Object_Volume_um3_3D is NaN, and it is
	                                    left out of Mean_Puncta_Volume_um3_3D
The count, density, total volume, intensities and centroid include it either way,
and the end-of-run window counts these puncta and names their selections.

IN MANY NUCLEI 3D'S MASK, Many_Nuclei_Mask, a run also writes _Puncta_Channel<N>
3D-Many_Nuclei_Mask Nucleus Results.csv, with a row per nucleus: the puncta whose
center is in it (0 for none), the nucleus's volume, the density and the total
puncta volume. Measurement processing reads it like a file of cells and can
combine it with the nucleus results of the Many nuclei 3D run that made the mask.
It cannot be combined with the selections' results.
