# Many nuclei, z stacks

Finds, counts and measures every nucleus in each outline, through its z stack.

**Use it for** outlines that hold many cells: organoids, embryos, colonies, tissue. Give each organoid an outline of its own. **Use confocal or deconvolved stacks.** Read `z-stacks.md` first.

**With only the nuclei stained** there is nothing to outline an organoid or embryo by. Give each an image of its own, and use the whole field as its outline (`settings-files.md`, *Other things to outline*).

**Ask the person what counts as a nucleus:** dividing ones, dead ones, and in embryos the polar bodies. Those are as large as the nuclei of later stages, so no size tells them apart.

## Block

```
Routine.1=Many nuclei 3D
Run.1=Many nuclei 3D
ManyNuclei3D.NuclearChannel=1
ManyNuclei3D.Readouts=Nuclei_Count_3D:1,0,0;Nuclei_Mean_Volume_um3_3D:1,0,0;Nuclei_Total_Volume_um3_3D:1,0,0
ManyNuclei3D.Channels=
ManyNuclei3D.SubtractBackground=1
ManyNuclei3D.MasksOnly=0
ManyNuclei3D.Mask=
ManyNuclei3D.StackEndBlank=0
ManyNuclei3D.LocalIntensity=6
ManyNuclei3D.ManySmoothingPx=4
ManyNuclei3D.SplitUm=0.5
ManyNuclei3D.SmallestNucleusUm3=123.6
ManyNuclei3D.ExcludeAtSelectionEdge=0
ManyNuclei3D.ManyMethod=sam
ManyNuclei3D.ManyFlowSmoothingUm=0.22
ManyNuclei3D.ManyFlowSmoothingZUm=0.4
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `NuclearChannel` | channel | the nuclear stain |
| `Readouts` | readouts | see below |
| `Channels` | channels or empty | what the brightness readouts are measured on. Needed as soon as one of them is listed |
| `SubtractBackground` | `1`, `0` | takes the z stack's own field background off the means. 0 when the outline is the whole field, which leaves no empty ground to read |
| `MasksOnly` | `0`, `1` | 1 saves the nuclei as masks and measures nothing |
| `Mask` | mask | the region for the second and third boxes, plane by plane. It must come from a z stack measurement |
| `StackEndBlank` | `0`, `1` | 1 leaves size and shape empty for a nucleus that touches the stack's first or last plane, and may be cut off there. It is counted either way |
| `LocalIntensity` | above 0 | how much brighter than its surroundings a voxel must be, on a scale of 2 x the square root of the gray level. Usually 1.5 to 48. Raise it if haze comes in, lower it if dim nuclei are missed. On images whose dark ground is already in the thousands the scale is squeezed, and 0.3 to 1 can be right |
| `ManySmoothingPx` | 0 or more | smooths the edges in 3D, in pixels. Too much joins crowded nuclei |
| `SplitUm` | 0 or more | how deep a neck must be to part two touching nuclei, in microns. Lower splits more. 0 is off |
| `SmallestNucleusUm3` | 0 or more | smaller objects are dropped |
| `ExcludeAtSelectionEdge` | `0`, `1` | 1 leaves out nuclei cut by the outline's edge. Those cut by the edge of the picture stay in, so with the whole field as the outline it does nothing |
| `ManyMethod` | `sam`, `cyto3`, `Thresholding` | `sam` (Cellpose-SAM) and `cyto3` find the nuclei with Cellpose, a neural network, and `Thresholding` by brightness. With Cellpose, `LocalIntensity`, `ManySmoothingPx` and `SplitUm` do nothing, but the lines must stay |
| `ManyFlowSmoothingUm` | optional 0 or more | with Cellpose this line must be there. How far its findings are smoothed across, in µm. Leave it at 0.22. Four times as much joined some nuclei in crowded stacks and gave more specks in empty ones |
| `ManyFlowSmoothingZUm` | optional 0 or more | with Cellpose this line must be there. The same in z. Leave it at 0.4 |
| `ManyCellposeDiameter` | optional 0 or more | leave out. Cellpose measures the size itself on the new images |
| `ManyCellposeMeasured` | optional 0 or more | leave out |
| `ManyCellposeImagesSized` | optional 0 or more | leave out |
| `ManyCellposeSizePixelUm` | optional 0 or more | leave out |

## Readouts

| readout | what it says |
|---|---|
| `Nuclei_Count_3D` | how many nuclei |
| `Nuclei_Mean_Volume_um3_3D`, `Nuclei_Median_Volume_um3_3D` | how big one is |
| `Nuclei_Total_Volume_um3_3D` | how much volume they take up |
| `Nuclei_Mean_Intensity_3D` | brightness. The average over every nucleus |
| `Nuclei_Volume_Fraction_3D` | the share of the region the nuclei fill. Only with a mask |
| `Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio_3D` | brightness. Nuclei over the rest of the region. Only with a mask |

A second file, `_Many nuclei 3D Nucleus Results.csv`, has a row for each nucleus with its volume, shape, position and brightness.

## Cellpose or a threshold

**Start with Cellpose, as the block does,** when `--do look` says it runs on GPU. If it is not installed it has to be downloaded first, at least 1.5 GB for `sam` and 0.4 GB for `cyto3`: ask the person, then add `--install` to the run. Against nuclei drawn by hand it did better than a threshold in crowded stacks: in the last four frames of four mouse embryos `sam` found 89% of them and the better of two thresholds 79%, and in one large blastocyst it matched 44 nuclei, against 38 for a threshold tuned on it.

- **Take `sam`, not `cyto3`.** `cyto3` is about three times faster, but it outlined noise in nearly every frame of those embryos, up to 156 objects around 7 nuclei.
- **It takes time and memory**, because it searches every plane in three directions. On one graphics card a stack of 51 planes of 130 x 130 pixels took 12 seconds, and one of 172 planes of 720 x 730 pixels 7 minutes. When the computer hasn't the memory for an outline, FluoroMAP stops and says how much it would take. Use a threshold then. A try with `MasksOnly=1` and then the real run make the search twice. When it is slow, write `MasksOnly=0` from the start, and don't open the table before the pictures are approved.
- **`sam` too outlines noise when a stack is nearly empty**, because it scales every stack to its own brightness. One embryo's first frame gave 58 specks beside its 3 nuclei. More smoothing makes that worse. Raising `SmallestNucleusUm3` takes out most, but not all, because some specks are as large as a dividing nucleus. Brightness parts them: those specks were up to 10 gray levels above the dark ground, and the nuclei 35 and more. Count only the rows of the second file with a `Nucleus_Mean_Intensity_3D` above a gray level that you set by the pictures, and say so in the report.

**For a threshold**, when there is no GPU or the person asks for one, write `ManyMethod=Thresholding`. `LocalIntensity=6` suits stacks with room between the nuclei. For a crowded, dim one try 3.

## Is it right?

Look at the magenta nuclei in the pictures. Every nucleus should be filled once, with a gap where two meet. In `outlines/depth/` every nucleus has a color of its own. Look at the view from the side, because two nuclei that lie over one another look like one from above. A darker seam where two colors meet speaks for two nuclei, and even brightness across it for one that was cut in two.

- **With Cellpose**, missed, joined or cut up nuclei can't be tuned away: try a threshold.
- **With a threshold:** lower `LocalIntensity` when dim nuclei are missed. Raise it when haze or specks are counted, or raise the smallest size. Lower `SplitUm` when two nuclei are joined, and raise it when one is in pieces.
- **To leave out a single nucleus**, such as a polar body, or to count one found in pieces once, change the table and never the mask. Show the person each one in a picture and get a yes, count again from the second file, which has a row for each nucleus, and name them all in the report.
- **Flat nuclei in pieces** with a threshold: lower `ManySmoothingPx`.

With a threshold, two nuclei of the same brightness that overlap in z, with no darker seam, stay one nucleus. Blur in z makes them taller than they are. An outline with no nucleus has no row, and FluoroMAP names it.
