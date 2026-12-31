FluoroMAP Hub:
FluoroMAP Measurement processing:
NOTE: needs the internet once, to install cp_measure (about 109 MB)


cp_measure measures each selection with CellProfiler's own measurement code
	-cp_measure: Munoz AF, Treis T, Kalinin AA, Dasgupta S, Theis F, Carpenter
	 AE, Singh S. cp_measure: API-first feature extraction for image-based
	 profiling workflows. arXiv:2507.01163 (2025). Version 0.4.0, MIT license.
	 Its authors ask you to cite it when you publish results it measured
	-It is CellProfiler's measurement modules as a Python library, so you do not
	 need CellProfiler
	-Every setting is cp_measure's default, and there is nothing to tune
	-This README covers single slices. Z-stacks, T-series and Z-stacks + T-series
	 have programs and READMEs of their own in this folder


Protocol:
1. Run it from the main menu: Measurement selection, Single slice, cp_measure
   (under External programs)
	-On the main menu you can choose the experiment folder or its _FluoroMAP
	 Results folder. Either way the program reads and writes in _FluoroMAP
	 Results

1a. Masks. This window opens first, only when another measurement has saved
   masks for these selections (Nuclear_Mask, Mitochondrial_Mask, an Other
   structure's <Name>_Mask and the rest)
	-Measure with a mask measures the whole selection, and the parts inside and
	 outside the mask. Measure without a mask measures the whole selection only

2. Choose the channels and families in the cp_measure window
	-Output, shown only in a mask that can hold several objects per selection
	 (any mask but Nuclear_Mask): Population writes one row per selection and
	 channel, which the analysis apps read. Per object also writes one row per
	 object and channel to _cp_measure-<mask> Objects.csv beside the results,
	 which the apps cannot read
	-Measure these channels: press each channel to measure. A selection is shown
	 on the right, in the channel you pressed. Correlation needs two channels
	-The nine families are under two headings. Intensity has Intensity, Texture,
	 Granularity, Radial distribution, Radial Zernike and Correlation. Shape has
	 Size and shape, Zernike shape and Feret. None is ticked to start. Each has
	 three boxes, Total, In mask and Outside mask (the last two only with a
	 mask)
	-Select all ticks every family offered and Clear all unticks them. Pressing
	 a heading ticks the families under it, and pressing a family's name or
	 sentence ticks its boxes. Pressing again unticks them
	-On 32-bit images Texture is grayed out and Correlation leaves out Costes.
	 Both need the fixed range of gray levels an 8- or 16-bit image has

3. The first run installs cp_measure
	-It downloads about 109 MB once into your user folder
	 (.local/share/appose/fluoromap/cp_measure). Later runs work offline
	-With no internet, or too little disk space, the run stops and says what it
	 needs

4. Every selection is measured. A large cell takes 2 to 3 seconds with every
   family on three channels


The families:
	-Intensity: the sum, mean, spread, minimum, maximum, quartiles, median and
	 median absolute deviation of the pixel values, the sum, mean, spread,
	 minimum and maximum at the region's edge, the mass displacement, and the
	 positions of the signal's center of mass and brightest pixel
	-Size and shape: area, perimeter, axes, eccentricity, orientation, form
	 factor, solidity, extent, compactness, Euler number, radii, bounding box,
	 center, and the spatial, central, normalized and Hu moments and the inertia
	 tensor. The values are the same on every channel's row
	-Zernike shape: the outline's shape as Zernike polynomials to order 9
	-Feret: the narrowest and widest caliper widths
	-Texture: Haralick's 13 features at a distance of 3 pixels in 4 directions,
	 at 256 gray levels
	-Granularity: a spectrum of 16 granule sizes
	-Radial distribution: how the signal spreads from the center to the edge, in
	 4 rings scaled to the region
	-Radial Zernike: the signal's pattern over the region as Zernike polynomials
	 to degree 9, magnitudes and phases
	-Correlation, for each pair of channels chosen: Pearson's correlation and the
	 slope, Manders' coefficients and the rank weighted colocalization (RWC) at
	 15% of each channel's maximum, and Manders' coefficients at Costes'
	 automatic thresholds. Costes' thresholds are found once for each pair, with
	 the lower channel first, as CellProfiler does


How the pixels are measured:
	-Total is the selection's outline, In mask the part of it inside the mask,
	 and Outside mask the part outside the mask. Each is measured as one region
	-Per object measures each object of the mask on its own. Its number is the one
	 the measurement that saved the mask gave it. An object the outline crosses
	 is cut at the outline
	-Intensities are the image's own values. They are not rescaled, and the field
	 background is not subtracted
	-Every pixel outside the outline is set to 0 first. This changes only
	 granularity, the one family that reads pixels outside its region, as
	 CellProfiler does on a masked image
	-Intensity and Radial distribution are measured with an empty border one
	 pixel wide around the selection, so a rectangle's sides count as its edge
	-Texture divides the pixel values by the image's full range (255 or 65535)
	 and puts them in 256 gray levels, as CellProfiler does. A dim 16-bit image
	 therefore covers only a few gray levels
	-Granularity uses cp_measure's own fix from after version 0.4.0 for the
	 background (erosion and dilation in edge mode nearest). Without it, a
	 selection with a side of 20 to 35 pixels could give a different answer on
	 each run. Every other selection has the values of version 0.4.0
	-Sizes, lengths and positions are in microns, from each selection's own pixel
	 size. Areas are in square microns and angles in degrees or radians. A
	 moment's unit is microns to the power of its order plus 2
	-If a selection is not calibrated in microns, the run stops and names it.
	 Setup calibrates every image it converts


Column names:
	-A name is CPM_, CellProfiler's module (Intensity, Location, Area_Shape,
	 Texture, Granularity, Radial_Distribution or Correlation), cp_measure's
	 feature name with its words split by underscores, then the unit:
	 CPM_Intensity_Mean_Intensity, CPM_Area_Shape_Area_um2,
	 CPM_Texture_Contrast_3_00_256, CPM_Granularity_1
	-To find a feature in CellProfiler's documentation, join the words:
	 Mean_Intensity is MeanIntensity
	-In mask and Outside mask put _in_<mask> or _outside_<mask> before the unit:
	 CPM_Area_Shape_Area_in_Mitochondrial_Mask_um2
	-A correlation names the other channel. On Channel1's row,
	 CPM_Correlation_Pearson_with_Channel2 is Channel1 with Channel2. In the
	 names that end in _1 or _2, _1 is the row's own channel and _2 the other
	-Features that cp_measure always leaves empty are not written
	-These values are NaN: a channel's correlation with itself, every feature but
	 the area (0) of a part of the mask with no pixels, Granularity on a selection
	 under 8 pixels wide or tall, and Texture on one under 4


Compared with CellProfiler 4.2.8, on 10 cells with three channels, using the
images and masks that FluoroMAP's CellProfiler compatibility program writes:
	-Intensity, Size and shape, Zernike shape, Feret, Texture and Radial Zernike
	 agree to 1 part in 10,000 or better on nearly every value
	-Radial distribution agrees within 1% on 97% of values
	-Granularity agrees within 1% on 90% of values, with a median difference of
	 0.3%. Its first size differs most (1.7% at the median)
	-Correlation agrees within 0.1% on every value
	-Area, mean and sum are the same as in FluoroMAP's Intensity and Outline
	 shape. The axes are not: Outline shape scales its fitted ellipse to the
	 selection's area, and cp_measure takes the axes from the moments


Output:
	-_Measurement - cp_measure/_cp_measure Results.csv in _FluoroMAP Results, one
	 row per selection and channel. When you measure in a mask, the names include
	 it (_Measurement - cp_measure-<mask>/)
	-cp_measure Settings.csv, saved beside the results, records the channels, the
	 families, cp_measure's version and settings, and how many selections were
	 measured and skipped
	-With Per object, _cp_measure-<mask> Objects.csv beside the results
	-A selection has no row if it has no usable outline, no mask saved or a
	 different bit depth from the first one, or if cp_measure could not measure
	 it. The end-of-run window names these. Do not upload the results of a run
	 that reports a MISMATCH
