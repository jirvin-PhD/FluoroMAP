FluoroMAP Hub:
FluoroMAP Measurement processing:


Outline shape measures the size and shape of each selection's outline: a cell's
outline on a set of cells, a nucleus's on a set of nuclei. Its program file is
named for cell morphology.
	-Identical acquisition settings and disabled auto-set exposure/detector-voltage are highly recommended but not required
	-Draw selections that follow the object. A rectangle or an oval gives the shape
	 of the box, not of the object inside it
	-The program checks the first selection and warns you if it is a rectangle or an
	 oval. Stop ends the run, and Measure anyway goes on. The end-of-run window
	 names the rectangles and ovals it measured


"CellMorphology Measurement.ijm"
Measures every selection in the "Individual Selections" folders.
In the main menu, choose the experiment folder or its _FluoroMAP Results folder.
Either way the program reads and writes in _FluoroMAP Results.
Results are saved as _Outline_Shape Results.csv in the _Measurement - Outline_Shape folder,
inside the _FluoroMAP Results folder.
Outline_Shape Settings.csv is saved beside it.
	-The outline is the one Segmentation saved, so it is only as good as the channel
	 you segmented on
	-Check the pixel size of your data first: open an image, then Image>Properties


WHAT IS MEASURED

The first window has a box for each of the ten readouts, with a line saying what
its column measures. Tick the ones you want, at least one. In the file's order:

	Size (in microns or square microns)
		Area                  Selection_Area_um2                 ticked to start
		Perimeter             Selection_Perimeter_um            ticked to start
		Major axis            Selection_Major_Axis_um
		Minor axis            Selection_Minor_Axis_um
		Feret diameter        Selection_Feret_Diameter_um
		Min Feret diameter    Selection_Min_Feret_Diameter_um
	Shape (no units)
		Aspect ratio          Selection_Aspect_Ratio         ticked to start
		Form factor           Selection_Form_Factor          ticked to start
		Roundness             Selection_Roundness
		Solidity              Selection_Solidity

They are ImageJ's Area, Perim., Major, Minor, Feret, MinFeret, AR, Circ., Round
and Solidity, in that order. Outline_Shape Settings.csv lists both names.
Major and minor axis are the axes of the ellipse ImageJ fits to the outline.
Aspect ratio is major / minor. The Feret diameter is the longest distance across
the outline and the min Feret diameter the narrowest width.

Every readout you tick appears in Measurement processing's list of
measurements, so tick only the ones you will use.

Repeat analysis measures the same readouts again on another experiment.

FORM FACTOR AND CIRCULARITY ARE THE SAME NUMBER. ImageJ defines Circ. as
4*pi*Area / Perimeter^2, which is the standard form factor. It is saved once, as
Selection_Form_Factor.

Angle, FeretX, FeretY and FeretAngle are not offered. They describe where the
cell sat in the image and which way it pointed, which says nothing about its
shape.


ONE ROW PER SELECTION, WITH CHANNEL 1 AS A PLACEHOLDER

An outline has the same shape on every channel, so each selection gets one row.
Measurement processing needs a Channel column, so every row says Channel 1
whichever channel you segmented on. Outline_Shape Settings.csv says so too.

Each row starts with Condition, Image, Selection, Channel, Measurement, Object
(Cell, Nucleus or Other) and Selection_Set, and the readouts follow.


CALIBRATION

Lengths are in microns and areas in square microns.

An image with its own pixel size in microns is measured with it. An image
without one is measured at the first selection's pixel size. If the first
selection has none either, a window asks you for it. The end-of-run window says
how many images had no pixel size of their own.

The end-of-run window counts the images whose pixel size differs from the first
selection's by more than 1% and names the first of them. They are measured with
their own pixel size. That is right for two objectives. If you used only one,
the metadata is wrong, so fix it and run again.


SKIPS

A selection with no outline, or with a line or a point that encloses no area,
gets no row. The end-of-run window counts the ones skipped and names up to 12.
Segmentation saves an outline with every selection, so a skip means a file was
changed or put there some other way.
