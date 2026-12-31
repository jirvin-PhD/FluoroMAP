FluoroMAP Hub:
FluoroMAP Measurement processing:
NOTE: requires the AnalyzeSkeleton plugin (comes with Fiji), and the internet
once, to install Nellie (about 140 MB)


Mitochondrial morphology (Nellie) measures mitochondria the way Mitochondrial
morphology does, but Nellie finds them.
	-Nellie: Lefebvre et al., Nellie: automated organelle segmentation,
	 tracking and hierarchical feature extraction in 2D/3D live-cell
	 microscopy, Nature Methods 22:751 (2025). Version 1.0.4, with its default
	 settings. There is nothing to tune
	-Every readout is Mitochondrial morphology's, measured by the same code, so
	 the two programs differ only in which pixels are mitochondria. Every
	 column starts with Nellie_, so you can combine the two results files in the
	 apps
	-For single-slice selections. Time series, z-stacks and z-stacks over time
	 have programs of their own
	-Each selection should be the outline of a single cell. Rectangular and oval
	 selections are not suitable
	-Structures thinner than about two pixels cannot be skeletonized reliably


Protocol:
1. In the FluoroMAP main menu, choose Single slice, then External programs, then
   Mitochondrial morphology (Nellie)
	-Choose the experiment folder or its _FluoroMAP Results folder. Either way
	 the program reads and writes in _FluoroMAP Results

1a. "Masks", only when another measurement saved masks for these selections
   (Nuclear_Mask, Mitochondrial_Mask, an Other structure's <Name>_Mask and the
   rest)
	-Measure with a mask measures every readout over the whole selection, and
	 also inside and outside that mask. Measure without a mask measures each
	 whole selection
	-Nellie finds the mitochondria over the whole selection either way
	-This program's own Nellie_Mitochondrial_Mask is not offered

2. One window
	-Output: Population, one row per selection, which the analysis apps read.
	 Per object also writes one row per mitochondrion in _Nellie Objects.csv,
	 which the apps cannot read
	-Mitochondrial channel: press the channel that holds the mitochondria. The
	 selection on the right shows the channel you press
	-The readouts, each with three boxes, Total, In mask and Outside mask (the
	 mask boxes only with a mask). The headline readouts are ticked to start
	-Measure, or Save masks only, which saves each selection's
	 Nellie_Mitochondrial_Mask and measures nothing
	-If the images have no pixel size in microns, the program asks for one

3. The first run installs Nellie
	-It downloads about 140 MB, once, into your home folder
	 (.local/share/appose/fluoromap/nellie). Later runs work offline
	-With no internet, or not enough disk space, the run stops and says what it
	 needs

4. Every selection is measured, about a second each


How Nellie finds the mitochondria:
	-Nellie's filter (a multiscale modified Frangi filter) runs on the
	 selection's whole image. Nellie's threshold (the lower of the triangle and
	 Otsu thresholds on log10 of the filtered values) makes the mask. Pixels that
	 touch, corners included, are one object. Objects smaller than a disc of 0.25
	 um radius are removed, and the edges are smoothed by a 3x3 majority
	-FluoroMAP makes three changes, so that a neighboring cell in the image has
	 little effect on the result (a bright one within about 1 um of the outline
	 can still move the edge of the mask):
	  -the filter's levels are taken from the pixels inside the outline. Its
	   smoothing still uses the whole image
	  -the threshold is taken from the pixels inside the outline
	  -the filtered image is set to 0 outside the outline before Nellie makes its
	   objects, so a mitochondrion that crosses the outline is cut there
	-Nellie's smoothing can add a pixel or two just outside the outline. Those are
	 removed, and the settings count them


Reading the results:
	-Nellie joins dots closer than its smoothing scale into short chains, so a
	 punctate cell comes out less fragmented than in Mitochondrial morphology.
	 Across cells the two agree well on the fragmentation readouts (Spearman's
	 rho 0.82 to 0.89 on 124 HyPer7 cells)
	-Nellie merges a dense perinuclear network into one large object, as
	 Mitochondrial morphology can. The Mito count then counts it once
	-Mitochondrial morphology's README explains each readout


Output:
	-_Measurement - Nellie/_Nellie Results.csv, one row per selection. Measured
	 in a mask, the folder and the file are named for it: _Measurement -
	 Nellie-<mask>/
	-_Measurement - Nellie/Masks/Nellie_Mitochondrial_Mask/: each selection's
	 mitochondria, each with its own number, saved on every run. Where a run
	 cannot measure a selection, it deletes that selection's mask from an earlier
	 run, and the end-of-run window counts the masks deleted
	-The settings file beside the results: the channel, the readouts, Nellie's
	 version and settings, the three changes above, and the counts
	-Diagnostics/Nellie per selection.csv, for checking a run: the number of
	 objects Nellie found, its threshold inside the outline and over the whole
	 image, the seconds, and the pixels removed at the outline
