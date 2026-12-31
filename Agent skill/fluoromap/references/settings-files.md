# The settings files

A settings folder holds:

```
Repeat analysis settings/Segmentation settings.txt
Repeat analysis settings/Measurement settings.txt
Manifests/Flat field choice.txt        (the runner writes "none" if it is missing)
```

Both files are `key=value` lines, and capital letters matter in keys. `SegmentationCompleted` and `MeasuredAgainst` hold the time at which you write them, such as `2026-01-31 14:00:00`, the same in both files. The records repeat it.

Write the segmentation file from the lines about the images and **one** of the two blocks after them. An example's file works too (the list is at the end) if its images are about as bright as yours and its cells as large. One that matched the question but not the images found 172 cells of about 1,300. Then delete its lines that start with `Reference.` and `Exclusion.`, and `AgreementSkip`: they are about the example's own images.

## The lines about the images

Give a `ChannelUsed`, `CheckedChannel` and `ChannelContent` line for every channel.

```
Format=1
SegmentedBy=Segmentation
SegmentationCompleted=2026-01-31 14:00:00
ChannelsDetected=2
ChannelUsed1=1
ChannelUsed2=1
CheckedChannel1=1
CheckedChannel2=1
ChannelContent1=Cell
ChannelContent2=Nucleus
PixelSizeOverrideXUm=0
BitDepth=16
FileType=.tif
```

| line | meaning |
|---|---|
| `ChannelsDetected` | channels in each file. A file with another number stops the run |
| `ChannelUsed1` | 1 for a channel you need. 0 leaves it out: it isn't converted and nothing can be measured on it, but it still counts in `ChannelsDetected` and needs its other lines too |
| `ChannelContent1` | what the channel shows: `Cell` (the whole cell), `Nucleus`, `Other`, `Brightfield` or `LifetimeMap` |
| `CheckedChannel1` | 1 looks for clipped pixels in the channel. 0 for a lifetime image |
| `PixelSizeOverrideXUm` | the width of a pixel in µm, for images that have none or a wrong one. Ask the person for it. 0 uses the images' own. Images with neither are skipped, and the run stops with `No images found`. A size you type does not reach your images while `Reference.` lines of other images are in the file. **Nor does it reach images that state a size themselves**, even a wrong one, or the 1 µm that Fiji writes when it knows none. The look (`LINES`) and the run (`PROBLEM` and `add`) then print the lines that let it through |
| `BitDepth`, `FileType` | 8 or 16, and `.tif`, `.czi`, `.nd2` and so on, as the files end |
| `Exclusion.sat1`, `Exclusion.zero1` | `keep` or `exclude`, for images clipped at their brightest value or at 0. The number is the channel. When there are such images, `--do look` names the lines you need and the person decides. Without them the run stops |

FluoroMAP has nothing to compare new images with, so heed `--do look` when it says that they differ in channels, slices, time points, bit depth or pixel size. How many pixels wide and high they are may differ.

**Images with z slices** need the lines of `z-stacks.md` as well, and **images with time points**, or whose frames are separate files, those of `time-series.md`.

### Channels that don't line up

When the same edge shows twice, side by side, in two channels, the light path moved between them. That spoils colocalization, and little else. FluoroMAP can measure the shift on every image and undo it. Add these lines:

```
SetupAlignment=On
SetupAlignOffsets=Per-image
SetupAlignPrecision=Whole-pixel
ReferenceChannel=1
CorrectedChannel2=1
Align.Match2=bright
```

| line | meaning |
|---|---|
| `ReferenceChannel` | the channel that stays where it is |
| `CorrectedChannel2` | 1 moves channel 2. One line for each channel to move |
| `Align.Match2` | how channel 2 fits the reference: `bright` when both show the same things, `gaps` when one is dark where the other is bright, such as a nucleus and a stain around it. **Without this line FluoroMAP decides, and may move nothing** |
| `SetupAlignPrecision` | `Whole-pixel`, or `Sub-pixel`, which moves by parts of a pixel and so redraws the image |
| `SetupAlignOffsets` | `Per-image` measures the shift on every image. `Global` moves every image by offsets the person knows, see below |

- **An image FluoroMAP isn't sure of stays as it was**, beside others that were moved. The runner shows `ANSWERED Channel 2: outlier alignments` with a picture, and `_FluoroMAP Documentation/Manifests/Channel alignment manifest.csv` says `Not aligned at review`. Don't compare colocalization between moved and unmoved images. Show the person.
- **The shifts should be alike** in images taken on one day. The plot in `windows/` shows them all. Shifts that scatter are guesses: leave alignment off and say so.
- Two stains with nothing in common can't be aligned to each other.

**When the person has measured the shift**, on an image of beads for example, give it once for all images. This works for any two stains. In place of the lines above:

```
SetupAlignment=On
SetupAlignOffsets=Global
SetupAlignPrecision=Whole-pixel
Align.GlobalOffsets=1|0,-7|0,4|0,-7|0,4
Align.GlobalFrom=typed
```

`Align.GlobalOffsets` holds the channel that stays, how many pixels each channel moves to the right, how many it moves down, and both once more. Here channel 1 stays and channel 2 moves 7 pixels to the left and 4 down. Give one number for each channel, 0 for one that stays. Look at both channels of one image afterwards, because an offset with the wrong sign doubles the shift.

## Finding the cells with Cellpose, the default

Cellpose is a neural network with one thing to set, the width of a cell. On four public image sets with published outlines it matched or beat thresholds that had been tuned for each set (F1 0.79 against 0.78, 0.99 against 0.97, 0.92 against 0.84, 0.91 against 0.82). Use it when `--do look` says it runs on GPU, or that this computer has a GPU it can use. If it is not installed, ask first: `sam` downloads about 1.5 GB, `cyto3` 0.4 GB, and the GPU version 2 to 3.5 GB more. With their yes, add `--install` to the run.

**Run one Cellpose job at a time.** Two on one graphics card can hang it.

```
CellMaskChannel=1
CellSizeUm2=100
ThresholdPath=cytoplasmic
SplitMethod=Cellpose
SplitKeepNoNucleus=1
SplitEdge=Whole
CellposeModel=sam
CellposeMeasured=120
CellposeDiameter=60
CellposeMeasuredImages=1
CellposeNucleusChannel=2
CellposeNucleiChannel=0
SplitNucChannel=0
CellposeMoreChannels=0
```

| line | meaning |
|---|---|
| `CellMaskChannel` | the channel to outline: the whole-cell stain. **With a single channel, give that one, and `CellposeNucleusChannel=0`.** A faint signal from the whole cell is enough: in the example `Puncta over time` Cellpose finds the cells on the channel of the granules |
| `CellSizeUm2` | smaller objects are dropped, in µm² |
| `CellposeModel` | `sam` (Cellpose-SAM, more accurate) or `cyto3` (older and faster) |
| `CellposeMeasured` | **the width of a typical cell in pixels.** See below |
| `CellposeDiameter` | for `sam`: half of `CellposeMeasured` when that is over 90, otherwise 0. For `cyto3`: the same number as `CellposeMeasured` |
| `CellposeMeasuredImages` | any number above 0. Without it the segmentation record says that no size was used |
| `CellposeNucleusChannel` | the nuclear channel, shown to Cellpose beside the cells. **Give it whenever there is one.** 0 is none. On a confluent sheet it found 1,325 cells with it and 556 without |
| `CellposeMoreChannels` | `sam` only: more channels to show it, joined by commas, three in all. 0 is none |
| `SplitKeepNoNucleus` | 1 keeps every cell. **To leave out cells in which no nucleus is found**, set it to 0 and give the lines in the next two rows |
| `CellposeNucleiChannel`, `SplitNucChannel` | the nuclear channel, the same in both. FluoroMAP stops with an error when only the first is there. 0 is none |
| `CellposeNucleiMeasured`, `CellposeNucleiDiameter`, `CellposeNucleiMeasuredImages` | the width of a nucleus in pixels, by the same rules as the three lines for cells. When nuclei are missed, their cells are left out |
| `SplitEdge` | cells at the image edge: `Whole` leaves out those that look cut off, `Remove` leaves out all that touch it, `Keep` keeps all. For size and shape use `Remove`. Anything counted or added up in a cell, such as spots or network length, needs whole cells, so `Whole` or `Remove`. An animal or tissue that runs out of the picture can only be kept, so give its counts for each µm² or µm³. For an amount for each µm² of cell, a mean or a ratio, `Keep` will do as well. A Cellpose outline can stop a few pixels short of the edge, and then counts as whole. The runner's `EDGE` line names those. For a brightness ratio they made no difference on the images tested |

**The width of a cell.** FluoroMAP does not measure it in a repeat, and says nothing when it is wrong. Read it off the pictures of `--do look` with the red ruler, across the whole cell with its dim outer part, and not across the nucleus. **A number that is too small does more harm than one that is too large.** On films of crowded cells about 100 pixels wide, 60 found 243 outlines, many of them drawn close around the nucleus. 92, 115 and 140 found 274, 276 and 267, nearly all of them whole cells. On an example with 76 cells 258 pixels wide, 80 found 48, and 170 to 390 found 73 or more. `sam` treats every width up to 90 pixels alike, so for cells that really are that small the number makes no difference. With `cyto3` it always matters.

After a run the runner prints the width Cellpose was given beside the width of the middle outline. When they don't fit it prints a `PROBLEM`, with numbers to try next. Otherwise leave it: on eight images of macrophages, widths of 150, 180 and 220 pixels matched the published outlines equally well.

**Outlines over dark ground** are nuclei of cells that the whole-cell stain doesn't show. A size cutoff rarely removes them without losing real cells. Keep them, and agree with the person before you measure to leave such cells out of the results by their brightness (`results.md`).

`SplitMethod=CellposeBorders` takes the outlines from the threshold below and only the borders between cells from Cellpose. It needs the lines of both blocks, with the nuclear channel in `SplitNucChannel`. Without that Cellpose isn't shown the nuclei, and a confluent sheet gave 462 cells instead of 950.

## Finding the cells with a threshold

Use this when Cellpose has no GPU here, when the person doesn't want the download, or when they ask for a threshold. If its outlines stay wrong, as they can on crowded cells, offer the person Cellpose without a GPU. It counted the same cells and took about a minute an image instead of 2 seconds.

**First make two rough guesses** from the pictures of `--do look`: how much of the field is cell, and how many pixels wide one cell is. They set where to start:

| the whole-cell channel | `CellBlockUm` (Detail size) | `CellOffset` | `CellCloseUm` | `CellHazeFrac` | `SplitNucContrast` |
|---|---|---|---|---|---|
| **confluent or nearly**: more than about half the field is cell | **very high**: 10 times the image's width in µm | 1 | 2 | 0.1 | 2 |
| apart, and less than about 100 pixels wide | **high**: the image's width in µm | 1 | 1 | 0.1 | 8 |
| apart, and wider than that | 10 | 0.1 | 4 | 0.2 | 8 |

A low Detail size finds edges, so in a sheet of cells it finds almost nothing. From the image's width up it works as one cut for the whole field. In a crowded field a missed nucleus joins two cells, so `SplitNucContrast` starts low there: on a confluent sheet 8 found 718 cells and 1.5 found 1,269. For confluent cells tell the person that Cellpose would do better.

```
CellMaskChannel=1
CellBlockUm=450
CellOffset=1
CellGlobalPct=95
CellCloseUm=1
CellHazeFrac=0.1
CellSizeUm2=100
CellSeedLevel=0.75
CellMedianPx=4
CellFillLevel=0.1
ThresholdPath=cytoplasmic
SplitMethod=Nuclei
SplitNucChannel=2
SplitNucContrast=8
SplitNucSplitUm=1
SplitNucMinUm2=30
SplitNucBlurUm=0.5
SplitNucOpen=0.5
SplitNucTrim=0.7
SplitRemoveIsolated=0
SplitDimEdges=0
SplitDimRemoval=0.3
SplitKeepNoNucleus=0
SplitEdge=Whole
```

| in the window | key | unit | what it does |
|---|---|---|---|
| Detail size | `CellBlockUm` | µm | size of the neighborhood each pixel is compared with |
| Local intensity | `CellOffset` | square-root brightness | how far above its surroundings a pixel must be, on a scale of 2 x the square root of the gray level (an 8-bit image reaches 32 on it, a 16-bit one 512). Raise it if background is outlined, lower it if dim cells are missed. When the dark ground itself is already in the thousands the scale is squeezed, and far smaller values are right. At a high Detail size anything up to 2 does much the same. At a low one it runs from 0.025 for a very dim stain to 10 for a very bright 16-bit one |
| Global intensity | `CellGlobalPct` | % | adds everything brighter than this share of the image's own brightness range (15 on a 0 to 255 image is gray 38) to the cells already found. Stored as 100 minus the window's value, and 100 is off. Lower it to 10, 5, then 3 when dim or flat parts of cells are cut away, and no further than dark gaps stay dark: on four image sets 3 helped two and hurt two. **It goes by each image's brightest pixel**, so one value cuts at a different gray level in every image. The look's `IMAGE` lines give each image's range and its darkest tenth, to work out where. Compare how much of each condition it outlines |
| Pixel bridging | `CellCloseUm` | µm | gaps up to this wide are closed |
| Min bridging brightness | `CellHazeFrac` | 0 to 1 | how bright a pixel must be to be bridged |
| Size cutoff | `CellSizeUm2` | µm² | smaller objects are dropped |
| Seed strength | `CellSeedLevel` | square-root brightness | drops pieces with no pixel this far above their surroundings. 0 is off |
| Smoothing | `CellMedianPx` | px | smooths the outline |
| Hole fill brightness | `CellFillLevel` | 0 to 1 | how bright a hole must be to be filled. Raise it if gaps between crowded cells are filled |

A line left out takes FluoroMAP's own default, which the runner names. When one condition is crowded and the other sparse, `CellGlobalPct` mostly fills the crowded one, and `CellOffset` with `CellBlockUm` sets the edges in the sparse one.

### Separating cells that touch

| key | meaning |
|---|---|
| `SplitMethod` | `Nuclei` (one cell for each nucleus, needs a nuclear channel), `NucleusSplit` (nuclei themselves), `CellposeBorders`, or `Hand` (a person cuts) |
| `SplitNucChannel` | the nuclear channel |
| `SplitNucContrast` | Nucleus threshold. How far above its surroundings a nucleus must be, on the same square-root scale. Usually 1.5 to 50. Lower it if nuclei are missed, which shows as two or more nuclei in one outline, raise it if the cytoplasm lights up in the nuclear channel |
| `SplitNucSplitUm` | Nucleus split, µm. How deep a waist must be to part two touching nuclei. Lower it if two cells share an outline, raise it if one cell is cut in two |
| `SplitNucMinUm2` | Smallest nucleus area, µm² |
| `SplitNucBlurUm`, `SplitNucOpen`, `SplitNucTrim` | shape of the nuclei found. Rarely changed |
| `SplitDimRemoval` | Dim area removal, 0 to 0.9. Trims the dim rim of each cell. 0 is off. Lower it if dim cytoplasm is cut away |
| `SplitDimEdges` | Neighbors meet at dim edges, 0 or 1. Meant for stains that fade from the nucleus to the cell's edge. It can make borders much worse, so compare with and without it. Leave it off for a protein that leaves the nucleus: on one sheet it lost 16% of the control's cells and 3% of the treated ones |
| `SplitRemoveIsolated` | 1 leaves out nuclei with no stained cell around them |
| `SplitKeepNoNucleus` | 0 leaves out objects with no nucleus, 1 keeps them |
| `SplitEdge` | as under Cellpose |

## Other things to outline

- **Nuclei**, when they are what is measured: `CellMaskChannel` on the nuclear channel, `Nucleus` as its `ChannelContent`, and `ThresholdPath=nucleus`. With Cellpose, give it the width of a nucleus and `CellposeNucleusChannel=0`. With a threshold, use `SplitMethod=NucleusSplit` and start from the example *2D outline shape*.
- **A whole worm, embryo or organoid**, kept as one object. Use a threshold, because Cellpose looks for cells: it found nothing in any of four pictures of worms. This block outlined those four and four mouse embryos without a change:

```
CellMaskChannel=1
CellBlockUm=1000
CellOffset=2
CellGlobalPct=100
CellSeedLevel=0.75
CellCloseUm=5
CellMedianPx=4
CellHazeFrac=0.1
CellSizeUm2=500
CellFillLevel=0.12
ThresholdPath=cytoplasmic
SplitMethod=Hand
SplitKeepNoNucleus=1
SplitEdge=Keep
Separation.Mode=auto
```

  If the outline stands off the body, in the blur around it, raise `CellOffset`. One blastocyst needed 30. If dim parts are missing, lower it. If one body comes in pieces, raise `CellCloseUm` to the width of the gaps, and set `CellHazeFrac=0` when the gaps are dark.

- **A colony, or a sheet of cells that fills most of the picture**, kept as one object: start from the example *2D many nuclei*.
- **Outlines a person draws**, when they ask for it or nothing automatic works. Write these after the lines about the images, in place of a block for finding cells, and run with `--visible`: FluoroMAP opens on their screen, waits while they draw on each image, and does the rest by itself.

```
SegmentedBy=Draw ROIs
SegmentedObject=Cell
ROITool=Freehand
BleachShape=Disabled
ReferenceBrightness1=0
ReferenceBrightness2=0
```

  Give a `ReferenceBrightness` line for every channel, or FluoroMAP asks how bright to show them. `ROITool` is `Freehand`, `Polygon`, `Oval` or `Rectangle`, and the person can change it while they draw.

- **The whole field as one outline**, to count the nuclei in it or to follow them over time. A cutoff that every pixel passes does it, in place of the block for a threshold:

```
CellMaskChannel=1
CellBlockUm=1000
CellOffset=-1000
CellGlobalPct=100
CellSeedLevel=0
CellCloseUm=0
CellMedianPx=0
CellHazeFrac=0
CellSizeUm2=1
CellFillLevel=0
ThresholdPath=cytoplasmic
SplitMethod=Hand
SplitKeepNoNucleus=1
SplitEdge=Keep
Separation.Mode=auto
```

  The channel must not be called `Nucleus`. When nuclei are the only stain, write `Cell` as its `ChannelContent`. One row is then one field, so n counts fields. No empty ground is left outside the outline, so set the block's background line to 0, `SubtractFieldBackground` or in most blocks for z stacks `SubtractBackground`, and expect FluoroMAP to say that the fields were flagged. Nuclei cut by the edge of the picture are counted, whatever `ExcludeAtSelectionEdge` says. **For spots only when the whole picture lies inside cells**, as in films taken at the glass under large cells. Puncta count judges a spot against everything else inside its outline, so empty ground in there changes what counts: on four fields of separate cells whole-field counts were off by a quarter or more. Outline the cells for those.

## Measurement settings.txt

It starts with three lines, then has one block for each measurement:

```
Format=1
Source=<any name>
MeasuredAgainst=2026-01-31 14:00:00
```

**Each measurement has a page of its own, with a block to copy**, what every line accepts, its readouts, and how to tell whether the result is right. The page's name starts with what it reads: `2d-` single images, `3d-` z stacks, `t-` time series, `3dt-` time series with z slices. Read the page before you write the block. The values in the blocks are FluoroMAP's own starting values, not values that fit your images.

These rules hold for every measurement:

- **Several measurements** go in one file, numbered `Routine.1`, `Run.1`, `Routine.2`, `Run.2` and so on. Every `Run` name must be different. Put each one's lines right after its own `Routine` and `Run`, before the next `Routine`.
- **Channels** are the numbers in the original images, joined by `;` as in `1;3`. A channel the outlines don't have stops the run.
- **Readouts** are `name:1,0,0`, joined by `;`. The three boxes are the whole cell, the part inside the mask and the part outside it. List only the ones you want. A name the measurement doesn't have stops the run.
- **`SubtractFieldBackground=1`** takes away the most common dim level of the field, read outside every outline. Use 0 when the images are already background-subtracted, or when the field has no empty ground, since the level is then the cells' own. Compare only results made with the same choice.
- **`PixelSizeUm`** is needed only when the images have no pixel size. It is better to give the size in the segmentation settings, `PixelSizeOverrideXUm`, before the outlines are made.

### Measuring inside a mask

A measurement that finds something (nuclei, mitochondria, spots, a structure) saves it as a mask. Another measurement can then measure inside and outside it, such as the brightness of a protein in the mitochondria.

1. Put both measurements in the file, in any order. FluoroMAP runs the one that saves the mask first. Two that each need the other's mask stop the run, unless both masks are saved already, as in the copy of a `MasksOnly=1` run.
2. In the other one, name the folder and the mask, and add the mask to its `Run` name:

```
Routine.2=Intensity
Run.2=Intensity-Mitochondrial_Mask
Intensity.Mask=_Measurement - Mitochondria|Mitochondrial_Mask
```

3. Turn on the boxes: `Mean_Intensity:1,1,1`. The columns are then `Mean_Intensity`, `Mean_Intensity_in_Mitochondrial_Mask` and `Mean_Intensity_outside_Mitochondrial_Mask`.

| saved by | the folder | the mask |
|---|---|---|
| Nuclei | `_Measurement - Nuclei` | `Nuclear_Mask` |
| Many nuclei | `_Measurement - Many nuclei` | `Many_Nuclei_Mask` |
| Mitochondria | `_Measurement - Mitochondria` | `Mitochondrial_Mask` |
| Mitochondria found by Nellie | `_Measurement - Nellie` | `Nellie_Mitochondrial_Mask` |
| Puncta on channel 1 | `_Measurement - Puncta_Channel1` | `Puncta_Mask_Channel1` |
| Other structure named Golgi | `_Measurement - Golgi` | `Golgi_Mask` |

For z stacks the folder's name ends in ` 3D`, for time series in ` T`, and for both in ` 3D T`, as in `_Measurement - Mitochondria 3D T|Mitochondrial_Mask`. A measurement takes only masks of its own kind. The mask's name stays the same, except that `Masks=fixed` (`time-series.md`) adds `_Fixed` to it.

- A spot or mitochondrion that the mask's edge crosses counts on both sides, so the two can add up to more than the whole. One pixel is enough.
- Outside `Nuclear_Mask` is not always cytoplasm. In a cell with two nuclei the second one is part of it. For nucleus against cytoplasm use the readouts of `2d-nuclei.md`.

## The examples

In `assets/example settings/`, each tested on its own image set. Thresholds on the square-root scale (`CellOffset`, `CellSeedLevel`, `SplitNucContrast`) fit the example's own brightness. Values from 16-bit images are usually far too high for 8-bit ones.

| example | depth | pixel | channels | how cells are separated | measurement |
|---|---|---|---|---|---|
| 2D colocalization | 8-bit | 0.0706 µm | Other, Other, Cell | drawn by hand | Colocalization |
| 2D dispersion | 16-bit | 0.145 µm | Cell | Cellpose | Dispersion |
| 2D intensity | 16-bit | 0.0862 µm | Other, Cell | threshold, Cellpose borders | Intensity |
| 2D many nuclei | 16-bit | 0.656 µm | Nucleus, Other, Other, Cell, Other | none, each object saved whole | Many nuclei |
| 2D mitochondria | 16-bit | 0.0862 µm | Other, Cell, Nucleus | Cellpose | Mitochondrial morphology |
| 2D nuclear translocation | 16-bit | 1.17 µm | Cell, Nucleus | by nuclei | Nuclear morphology |
| 2D other structures | 16-bit | 0.0706 µm | Nucleus, Other, Other, Other, Cell, Other | none, each object saved whole | Other structure - Lysosomes |
| 2D outline shape | 16-bit | 0.656 µm | Nucleus, Other, Other, Other, Other | nuclei split from each other | Outline shape |
| 2D puncta | 8-bit | 0.65 µm | Cell, Nucleus | by nuclei | Puncta count - Channel1 |
| 3D blastocyst nuclei | 16-bit | 0.101 µm, 0.5 µm a slice | Cell | none, each object saved whole | Many nuclei 3D |
| 3D colocalization | 16-bit | 0.252 µm, 0.75 µm a slice | Other, Nucleus, Cell | Cellpose | Colocalization 3D |
| 3D colocalization over time | 16-bit | 0.252 µm, 0.75 µm a slice | Other, Nucleus, Cell | Cellpose | Colocalization 3D T |
| 3D many nuclei | 16-bit | 0.8 µm, 1.75 µm a slice | Cell | none, each object saved whole | Many nuclei 3D |
| 3D mitochondria | 16-bit | 0.109 µm, 0.2 µm a slice | Nucleus, Other, Cell, Other | Cellpose | Mitochondrial morphology 3D |
| 3D puncta | 16-bit | 0.066 µm, 0.3 µm a slice | Nucleus, Other, Other | nuclei split from each other | Puncta count 3D - Channel2 |
| FRAP | 16-bit | 0.311 µm | Cell | drawn by hand | FRAP and FDAP |
| Fluorescence lifetime | 16-bit | 1.52 µm | Other, Cell | Cellpose | Fluorescence lifetime T |
| Nuclei over time | 16-bit | 1.6 µm | Cell, Nucleus | by nuclei | Nuclei T |
| Puncta over time | 16-bit | 0.326 µm | Cell | Cellpose | Puncta count T - Channel1 |
