# Many nuclei, 2D

Finds, counts and measures every nucleus in each selection.

**Use it for** selections that hold many cells: organoids, colonies, tissue, or a whole field outlined as one (`settings-files.md`, *Other things to outline*). **Use `2d-nuclei.md`** when each selection is one cell. It stops if the selections are nuclei.

## Block

```
Routine.1=Many nuclei
Run.1=Many nuclei
ManyNuclei.NuclearChannel=1
ManyNuclei.Readouts=Nuclei_Count:1,0,0;Nuclei_Mean_Area_um2:1,0,0;Nuclei_Total_Area_um2:1,0,0
ManyNuclei.Channels=
ManyNuclei.SubtractFieldBackground=1
ManyNuclei.MasksOnly=0
ManyNuclei.Mask=
ManyNuclei.NucleusThreshold=8
ManyNuclei.SplitUm=0.5
ManyNuclei.SmallestNucleusUm2=30
ManyNuclei.ExcludeAtSelectionEdge=0
ManyNuclei.OutlineBase=0
ManyNuclei.ManyMethod=sam
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `NuclearChannel` | channel | the nuclear stain |
| `Readouts` | readouts | see below |
| `Channels` | channels or empty | what the brightness readouts are measured on. Needed as soon as one of them is listed |
| `SubtractFieldBackground` | `1`, `0` | takes the field background off the means |
| `MasksOnly` | `0`, `1` | 1 saves the nuclei as masks and measures nothing |
| `Mask` | mask | the region for the second and third boxes |
| `NucleusThreshold` | above 0 | how much brighter than its surroundings a nucleus must be, on a scale of 2 x the square root of the gray level. Usually 2 to 80. Raise it if haze comes in, lower it if dim nuclei are missed. On images whose dark ground is already in the thousands the scale is squeezed, and 0.3 to 1 can be right |
| `SplitUm` | 0 or more | how deep a waist must be to part two touching nuclei, in microns. Lower splits more. 0 is off |
| `SmallestNucleusUm2` | 0 or more | smaller objects are dropped. The smoothing of the outlines follows it, so keep it near the real size |
| `ExcludeAtSelectionEdge` | `0`, `1` | 1 leaves out nuclei cut by the selection's edge. Those cut by the edge of the picture stay in, so with the whole field as the outline it does nothing |
| `OutlineBase` | `0`, `1` | 0 measures each nucleus's height from the empty ground of the field. 1 measures it from the middle level of the selection, for nuclei inside tissue that glows |
| `ManyMethod` | `sam`, `cyto3`, `Thresholding` | `sam` (Cellpose-SAM) and `cyto3` find the nuclei with Cellpose, a neural network, and `Thresholding` by brightness. With Cellpose, `NucleusThreshold`, `SplitUm` and `OutlineBase` do nothing, but the lines must stay |
| `ManyCellposeDiameter` | optional 0 or more | leave out. Cellpose measures the size itself on the new images |
| `ManyCellposeMeasured` | optional 0 or more | leave out |
| `ManyCellposeImagesSized` | optional 0 or more | leave out |
| `ManyCellposeSizePixelUm` | optional 0 or more | leave out |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

**Start with Cellpose, as the block does,** when `--do look` says it runs on GPU. On the example both models counted the same nuclei as a tuned threshold (63 and 63 against 62.5, the middle selection of four). **For a threshold**, when there is no GPU or the person asks for one, write `ManyMethod=Thresholding`. If Cellpose is not installed it has to be downloaded first, at least 1.5 GB for `sam` and 0.4 GB for `cyto3`: ask the person, then add `--install` to the run.

## Readouts

| readout | what it says |
|---|---|
| `Nuclei_Count` | how many nuclei |
| `Nuclei_Mean_Area_um2`, `Nuclei_Median_Area_um2` | how big one is |
| `Nuclei_Total_Area_um2` | how much area they cover |
| `Nuclei_Mean_Intensity` | brightness. The average over every nucleus |
| `Nuclei_Area_Fraction` | the share of the region the nuclei fill. Only with a mask |
| `Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio` | brightness. Nuclei over the rest of the region. Only with a mask |

A second file, `_Many nuclei Nucleus Results.csv`, has a row for each nucleus with its area, shape, position and brightness.

## Is it right?

Look at the magenta nuclei in the pictures. Every nucleus should be filled once, with a gap where two meet.

- **With Cellpose**, missed, joined or cut up nuclei can't be tuned away: try the other model, or a threshold.
- **With a threshold:** lower `NucleusThreshold` when dim nuclei are missed. Raise it when haze or specks are counted, or raise `SmallestNucleusUm2`. Lower `SplitUm` when two nuclei are joined, and raise it when one is in pieces. Set `OutlineBase=1` when outlines come out far too large, in glowing tissue.
- **To leave out a single nucleus**, such as a polar body, or to count one found in pieces once, change the table and never the mask. Show the person each one in a picture and get a yes, count again from the second file, which has a row for each nucleus, and name them all in the report.

A selection with no nucleus has no row. FluoroMAP names it.
