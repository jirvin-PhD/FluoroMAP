FluoroMAP Hub:
FluoroMAP Measurement processing:


Colocalization measures how two channels overlap inside each selection's outline, for
every pair of channels you tick: Pearson's correlation, Manders' coefficients, the
fraction of area colocalized, and Pearson's correlation above the thresholds. Each
channel's threshold is either Costes' or a mask saved by another measurement. Every
readout can also be measured inside and outside a saved mask. Nothing else needs
installing.
	-README.txt in this folder describes the CellProfiler example and the CellProfiler
	 compatibility programs, which save each selection for other software
	-On the same images, Pearson's correlation agrees with CellProfiler's to 1e-8
	-This program works with any type of segmentation


Run it from the main menu: Measurement selection, Single slice, Colocalization
(under Non-thresholding measurements). It measures every selection in the
Individual Selections folders. On the main menu you can choose the experiment
folder or its _FluoroMAP Results folder (a copy works too, under any name). Either
way the program reads and writes in _FluoroMAP Results. Repeat analysis runs it
again with the mask, channels, readouts, field background and thresholds you chose
the first time.

MASKS. This window opens first, only when another measurement has saved masks for
these selections. Thresholding measurements such as Mitochondria and Nuclei save
one per selection. Choose Measure with a mask or Measure without a mask. If
several masks are saved, the next window lists them and you pick one. Masks with
other planes or frames than the selections are not offered. The mask you pick is
the region: readouts ticked In mask or Outside mask are measured inside or outside
it. A selection without that mask is skipped, named in the end-of-run window and
counted in the settings.

THE FIRST WINDOW has a button per channel and the readouts, beside a randomly chosen
selection. Pressing a channel shows it on the selection.
	-Choose two or more channels, then press Measure. Every pair is measured, the
	 lower channel first: 2, 3 and 4 give 2 with 3, 2 with 4 and 3 with 4.
	-READOUTS have three boxes each: Total, In mask and Outside mask. Total is ticked
	 to start, and all three are when you measure in a mask. The two mask boxes are
	 grayed when you don't.
		Over the whole selection     Selection area, Pearson's correlation
		At each channel's threshold  Pearson's correlation above the thresholds,
		                             Fraction of intensity colocalized,
		                             Fraction of area colocalized, Costes threshold
	-SUBTRACT FIELD BACKGROUND is ticked to start. It changes Fraction of intensity
	 colocalized and nothing else, so it is grayed when that readout is not ticked. It
	 is not shown when the selections have no field background recorded.

TOTAL, IN MASK AND OUTSIDE MASK are three parts of the selection, each measured on its
own:
	Total          every pixel inside the outline
	In mask        inside the outline and inside the mask
	Outside mask   inside the outline and outside the mask
	-Costes' thresholds are found again in each part, so a part's threshold can differ
	 from Total's. In a small part there may be none, and that pair is NaN there.
	-If the mask covers none of the selection, or all of it, one part is empty. Its
	 area is 0 and its other readouts are NaN. The end-of-run window counts these.
	-To measure colocalization in the cytoplasm of whole cells, measure in
	 Nuclear_Mask and tick Outside mask.

THE THRESHOLDS WINDOW comes next, only when other masks are saved for these
selections. Each channel you chose has a row of buttons: Costes, then each saved
mask with the program that saved it. Every row starts on Costes. Back returns to
the first window. When no other mask is saved, every channel uses Costes.
	-The mask you measure in cannot also be a channel's threshold, so it is not
	 listed.
	-Two channels cannot use the same mask. They would count the same pixels, and
	 every fraction would be 1.
	-The results folder's name lists the masks and thresholds (below), and it can
	 be at most 100 characters. If it would be longer, choose Costes for a channel
	 or choose fewer channels.

WHEN A CHANNEL USES A MASK AS ITS THRESHOLD:
	-The pixels inside the mask count as above threshold in that channel. With Costes,
	 the pixels above the Costes threshold do.
	-For example, with Mitochondrial_Mask for Channel 1 and Nuclear_Mask for
	 Channel 2, Channel 1's fraction of intensity is the share of its intensity
	 inside Mitochondrial_Mask that is also inside Nuclear_Mask. Channel 2's is
	 the reverse.
	-Pearson's correlation still covers the whole selection. Pearson's correlation
	 above the thresholds covers the pixels that count in both channels.
	-A Costes channel paired with it keeps the threshold Costes' method finds for the
	 two channels. If there is none, that pair's fractions and Pearson's correlation
	 above the thresholds are NaN.
	-The channel with the mask has no Costes threshold, so that column is NaN.
	-If the mask is empty, that channel's fractions are NaN and the other channel's
	 are 0.
	-A selection without the mask is skipped, named in the end-of-run window and
	 counted in the settings.

WHAT IS MEASURED, for each pair, over every pixel inside the outline:
	Pearson's correlation      how closely the two channels rise and fall together
	                           (-1 to 1)
	Fraction of intensity      Manders' coefficient: of one channel's intensity in
	colocalized                the pixels above its threshold, the share in pixels
	                           where the other channel is above its threshold too
	                           (0 to 1). Manders' M1 for the lower channel, M2 for
	                           the higher. Bright pixels count for more than dim ones
	Fraction of area           of one channel's area above its threshold, the share
	colocalized                where the other channel is above its threshold too
	                           (0 to 1). Every pixel counts the same. With a mask for
	                           each channel, it is the share of one mask inside the
	                           other
	Pearson's correlation      the same as Pearson's correlation, over only the pixels
	above the thresholds       above both channels' thresholds. Coloc 2's "above
	                           threshold" Pearson uses the pixels above either
	                           threshold instead. NaN with fewer than 3 such pixels
	Costes threshold           each channel's own threshold in the pair, so you can
	                           check where each selection was cut

TWO PUNCTA CHANNELS, or any two saved masks: run Puncta count once per channel,
then this program with each channel's own Puncta_Mask_Channel<N> as its threshold.
Fraction of area colocalized is then the share of one channel's puncta area inside
the other channel's puncta. Fraction of intensity colocalized is the same share
weighted by brightness.

SUBTRACT FIELD BACKGROUND takes each channel's field background off every pixel
that Fraction of intensity colocalized adds up. The value is the one every other
measurement subtracts.
	-Without it, the background adds the same amount to every pixel. That pulls the
	 fraction of intensity toward the fraction of area, most of all in dim cells.
	-Pearson's correlations and Fraction of area do not change with it, and the same
	 pixels are above the thresholds. Costes thresholds are reported on the original
	 pixel values.
	-If a channel's pixels above threshold are on average no brighter than the
	 background, its fraction of intensity is NaN.

COSTES' THRESHOLD (Costes et al. 2004) is found for each selection and each pair,
inside the outline:
	-A line is fitted through the two channels' pixels. One channel's threshold
	 steps down one gray level at a time, and the other's follows the line. They
	 stop at the first step where the pixels that are not above both thresholds no
	 longer correlate (Pearson's correlation of 0 or less). Every step is tried,
	 so the same pixels always give the same thresholds.
	-One channel's threshold is a whole gray level. The other's lies on the line,
	 so it can have decimals.
	-CellProfiler's Manders (Costes) works out the fraction the same way. Coloc 2
	 divides by the channel's whole intensity, background included, so its values
	 are lower.
	-SOME PAIRS HAVE NO THRESHOLD. The pixels below may still correlate at every
	 level (as with bleed-through), the two channels may not correlate at all, a
	 channel may have one value everywhere inside the outline, or the selection
	 may be 32-bit, which has no gray levels to step through. The fractions, the
	 threshold and Pearson's correlation above the thresholds are then NaN.
	 Pearson's correlation is still measured. The end-of-run window counts these
	 pairs and says why.
	-Saturated pixels are counted like any other.

Results are saved as _Colocalization Results.csv in the _Measurement - Colocalization
folder, inside the _FluoroMAP Results folder.
	-WHEN YOU MEASURE IN A MASK, the folder and its files include the mask's name:
	 _Measurement - Colocalization-Nuclear_Mask.
	-WHEN A CHANNEL USES A MASK AS ITS THRESHOLD, the names list every chosen
	 channel's threshold in channel order. Channel 1 at Costes and Channel 2 at
	 Mitochondrial_Mask give _Measurement -
	 Colocalization-Costes-Mitochondrial_Mask. If you also measure in a mask, "at"
	 separates the two: _Measurement - Colocalization-Nuclear_Mask-at-
	 Puncta_Mask_Channel2-Costes.
	-ONE ROW PER SELECTION PER TICKED CHANNEL. The Channel column names the row's
	 channel. With every readout ticked and channels 2 and 4, Channel 2's row has:
		Selection_Area_um2                                   the area of the whole
		                                                     selection
		Pearson_Correlation_with_Channel4
		Pearson_Correlation_above_Thresholds_with_Channel4
		Fraction_of_Intensity_Colocalized_with_Channel4      Channel 2's share
		                                                     where Channel 4 is
		                                                     above (M1)
		Fraction_of_Area_Colocalized_with_Channel4           the same share, of area
		Costes_Threshold_with_Channel4                       Channel 2's threshold
	 Channel 4's row has the same columns ending in _with_Channel2, with Channel
	 4's own shares (M2) and threshold. Pearson's correlation is the same on both
	 rows.
	-IN MASK AND OUTSIDE MASK COLUMNS have the mask's name before any unit:
	 Selection_Area_in_Nuclear_Mask_um2,
	 Pearson_Correlation_with_Channel4_outside_Nuclear_Mask.
	-Every row has every column, so a channel's columns with itself are NaN. In
	 Measurement processing, leave those unticked.
	-A value that cannot be calculated is NaN, which the app reads as NA.
	-Selection_Area_um2 is in square micrometers (um^2) if your images have a
	 pixel size.

Colocalization Settings.csv, saved beside the results, records the mask you
measured in and where it came from, the channels, the readouts, the field
background, each channel's threshold, and how many selections were measured and
skipped.

If your microscope has a rotating filter turret, align the channels in Setup first. An
offset of a pixel or two between channels lowers both coefficients.
