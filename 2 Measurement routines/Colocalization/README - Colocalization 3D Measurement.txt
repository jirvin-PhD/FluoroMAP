FluoroMAP Hub:
FluoroMAP Measurement processing:


Colocalization 3D measures how two channels overlap in a z stack, inside each
selection's outline on every plane, for every pair of channels you tick: Pearson's
correlation, Manders' coefficients, the fraction of volume colocalized, and
Pearson's correlation above the thresholds. Each channel's threshold is either
Costes' or a z-stack mask saved by another measurement. Every readout can also be
measured inside and outside a saved mask. The windows, readouts and rules are
those of Colocalization on single slices (README - Colocalization
Measurement.txt), over voxels instead of pixels. Nothing else needs installing.
	-This program works with any type of segmentation that kept z


Run it from the main menu: Measurement selection, Z-stacks, Colocalization. It
measures every selection in the 3D Selections folders, which Segmentation and Draw
ROIs write beside each condition's Individual Selections when Save full z stacks
is On in Setup. Each 3D selection is its 2D outline through every plane of its
field's stack. If there are none, the program stops and names the folder it looked
in. Repeat analysis runs it again with the mask, channels, readouts, background
and thresholds you chose the first time.

WHAT TO KNOW BEFORE COMPARING:
	-The planes above and below the cell are inside the outline and are measured
	 with it. Two channels that both fade away from the cell correlate there too.
	-A microscope blurs two to three times more in z than in x and y, and this is
	 not corrected. Two structures a few hundred nanometers apart in z can look
	 like they overlap. Use confocal or deconvolved stacks, and compare only
	 selections imaged on the same microscope with the same settings.
	-Setup aligns channels in x and y only. Channels that focus at different depths
	 (axial chromatic offset) lower both coefficients, and this is not corrected.

MASKS. This window opens first, only when another measurement has saved z-stack
masks for these selections. Mitochondria on Z-stacks saves Mitochondrial_Mask, for
example, and Puncta saves Puncta_Mask_Channel<N>. Choose Measure with a mask or
Measure without a mask. If several masks are saved, the next window lists them and
you pick one. A mask made on a 2D projection is not offered. The mask you pick is
the region, read plane by plane. A selection without that mask is skipped, named
in the end-of-run window and counted in the settings.

THE FIRST WINDOW has a button per channel and the readouts, beside the middle
plane of a randomly chosen selection. Pressing a channel shows it on the
selection.
	-Choose two or more channels, then press Measure. Every pair is measured, the
	 lower channel first.
	-READOUTS have three boxes each: Total, In mask and Outside mask. Total is ticked
	 to start, and all three are when you measure in a mask. The two mask boxes are
	 grayed when you don't.
		Over the whole selection     Selection volume, Pearson's correlation
		At each channel's threshold  Pearson's correlation above the thresholds,
		                             Fraction of intensity colocalized,
		                             Fraction of volume colocalized, Costes threshold
	-SUBTRACT BACKGROUND is ticked to start. It changes Fraction of intensity
	 colocalized and nothing else, so it is grayed when that readout is not ticked. It
	 is not shown when the first selection's background could not be read on every
	 channel, and nothing is subtracted then.

TOTAL, IN MASK AND OUTSIDE MASK are three parts of the selection, each measured on its
own:
	Total          every voxel inside the outline on every plane
	In mask        inside the outline and inside the mask, plane by plane
	Outside mask   inside the outline and outside the mask, plane by plane
	-Costes' thresholds are found again in each part.
	-If the mask covers none of the selection, or all of it, one part is empty. Its
	 volume is 0 and its other readouts are NaN. The end-of-run window counts these.

THE THRESHOLDS WINDOW comes next, only when other z-stack masks are saved for these
selections. Each channel you chose has a row of buttons: Costes, then each saved mask
with the program that saved it. Every row starts on Costes. Back returns to the first
window. Masks saved for single slices are not offered.
	-The mask you measure in cannot also be a channel's threshold, so it is not
	 listed.
	-Two channels cannot use the same mask. They would count the same voxels, and
	 every fraction would be 1.
	-The results folder's name lists the masks and thresholds (below), and it can
	 be at most 100 characters. If it would be longer, choose Costes for a channel
	 or choose fewer channels.

WHEN A CHANNEL USES A MASK AS ITS THRESHOLD:
	-The voxels inside the mask count as above threshold in that channel, plane by
	 plane. With Costes, the voxels above the Costes threshold do.
	-Pearson's correlation still covers the whole selection. Pearson's correlation
	 above the thresholds covers the voxels that count in both channels.
	-A Costes channel paired with it keeps the threshold Costes' method finds for the
	 two channels. If there is none, that pair's fractions and Pearson's correlation
	 above the thresholds are NaN.
	-The channel with the mask has no Costes threshold, so that column is NaN.
	-If the mask is empty, that channel's fractions are NaN and the other channel's
	 are 0.
	-A selection without the mask is skipped, named in the end-of-run window and
	 counted in the settings.

WHAT IS MEASURED, for each pair, over every voxel inside the outline on every plane:
	Pearson's correlation      how closely the two channels rise and fall together
	                           (-1 to 1)
	Fraction of intensity      Manders' coefficient: of one channel's intensity in the
	colocalized                voxels above its threshold, the share in voxels where
	                           the other channel is above its threshold too (0 to 1).
	                           Manders' M1 for the lower channel, M2 for the higher
	Fraction of volume         of one channel's volume above its threshold, the share
	colocalized                where the other channel is above its threshold too
	                           (0 to 1), however bright either is
	Pearson's correlation      the same as Pearson's correlation, over only the voxels
	above the thresholds       above both channels' thresholds. NaN with fewer than 3
	                           such voxels
	Costes threshold           each channel's own threshold in the pair

COSTES' THRESHOLD (Costes et al. 2004) is found for each selection and each pair, with
every plane pooled. A line is fitted through the two channels' voxels. One channel's
threshold steps down one gray level at a time, and the other's follows the line. They
stop at the first step where the voxels that are not above both thresholds no longer
correlate. Every step is tried, so the same voxels always give the same thresholds.
	-If a pair has no threshold, its fractions, its threshold and its Pearson's
	 correlation above the thresholds are NaN. The end-of-run window counts these
	 pairs and says why. This is common in z stacks, because the haze above and
	 below the cell is shared by every channel, so the voxels below the thresholds
	 may never stop correlating. In one set of eight confocal cells, 24 of 48
	 pairs had no threshold.

SUBTRACT BACKGROUND takes the field background of the selection's z stack off
every voxel that Fraction of intensity colocalized adds up. It is the most common
raw value outside every outline in the field, over every plane, the same value
every 3D measurement subtracts.
	-Pearson's correlations, Fraction of volume and the voxels above the thresholds do
	 not change with it. Costes thresholds are reported on the original values.
	-A selection saved before Segmentation recorded this value uses the most common
	 value outside its own outline instead. The end-of-run window names it.
	-A selection whose background cannot be read on a channel you measure is skipped,
	 named and counted.

Results are saved as _Colocalization 3D Results.csv in the _Measurement -
Colocalization 3D folder, inside the _FluoroMAP Results folder.
	-WHEN YOU MEASURE IN A MASK, the folder and its files include the mask's name:
	 _Measurement - Colocalization 3D-Nuclear_Mask.
	-WHEN A CHANNEL USES A MASK AS ITS THRESHOLD, the names list every chosen
	 channel's threshold in channel order: _Measurement - Colocalization
	 3D-Costes- Mitochondrial_Mask. If you also measure in a mask, "at" separates
	 the two: _Measurement - Colocalization
	 3D-Nuclear_Mask-at-Costes-Mitochondrial_Mask.
	-ONE ROW PER SELECTION PER TICKED CHANNEL. The Channel column names the row's
	 channel. With every readout ticked and channels 2 and 4, Channel 2's row has:
		Selection_Volume_um3_3D                                 the outline's area
		                                                        times the stack's
		                                                        depth
		Pearson_Correlation_with_Channel4_3D
		Pearson_Correlation_above_Thresholds_with_Channel4_3D
		Fraction_of_Intensity_Colocalized_with_Channel4_3D      Channel 2's share
		                                                        where Channel 4 is
		                                                        above (M1)
		Fraction_of_Volume_Colocalized_with_Channel4_3D         the same share, of
		                                                        volume
		Costes_Threshold_with_Channel4_3D                       Channel 2's threshold
	-Every column ends in _3D, so you can load this file with Colocalization's
	 single-slice results in Measurement processing and tell the columns apart.
	-IN MASK AND OUTSIDE MASK COLUMNS have the mask's name before any unit and the
	 _3D: Selection_Volume_in_Nuclear_Mask_um3_3D,
	 Pearson_Correlation_with_Channel4_outside_Nuclear_Mask_3D.
	-A channel's columns with itself are NaN, and so is any value that cannot be
	 calculated. The app reads NaN as NA.
	-Selection_Volume_um3_3D is in cubic micrometers (um^3).

Colocalization 3D Settings.csv, saved beside the results, records the mask you
measured in and where it came from, the channels, the readouts, the background,
each channel's threshold, the planes per selection, the voxel size, and how many
selections were measured and skipped.
