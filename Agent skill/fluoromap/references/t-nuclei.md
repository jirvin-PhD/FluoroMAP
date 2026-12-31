# Nuclei over time

Finds the nucleus inside each whole-cell outline on every frame, and sums its size, its shape and the nuclear / cytoplasmic ratio up over time. The record's name is *Nuclei T*.

**Use it for** translocation as it happens. For outlines that hold many cells use `t-many-nuclei.md`. It stops if the outlines are nuclei. Read `time-series.md` first.

## Block

```
Routine.1=Nuclei T
Run.1=Nuclei T
NuclearMorphologyT.NuclearChannel=2
NuclearMorphologyT.Readouts=Nucleus_Area_um2:1,0,0;Nucleus_Object_Count:1,0,0;Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio:1,0,0;Selection_Mean_Intensity:1,0,0
NuclearMorphologyT.Channels=1
NuclearMorphologyT.SubtractFieldBackground=1
NuclearMorphologyT.MasksOnly=0
NuclearMorphologyT.Masks=frame
NuclearMorphologyT.Mask=
NuclearMorphologyT.LocalIntensityPercent=8
NuclearMorphologyT.EdgeSmoothingPx=4
NuclearMorphologyT.SplitUm=0
NuclearMorphologyT.SmallestNucleusUm2=20
NuclearMorphologyT.Output=traces
NuclearMorphologyT.OverTime=1,0,0,1,1,1,1,1
NuclearMorphologyT.ClockMode=Seconds
NuclearMorphologyT.FrameIntervalS=60
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `NuclearChannel` | channel | the nuclear stain |
| `Readouts` | readouts | see below. Each is worked out on every frame |
| `Channels` | channels or empty | what the brightness readouts are measured on. Needed as soon as one of them is listed |
| `SubtractFieldBackground` | `1`, `0` | takes each frame's own field background off every mean. Without it, ratios are pulled toward 1 |
| `MasksOnly` | `0`, `1` | 1 saves the nuclei as masks and measures nothing |
| `Masks` | `frame`, `fixed` | `fixed` finds the nucleus once, on the average of all frames, saves that one mask for every frame and measures nothing. Use it to measure brightness in a region that stays put |
| `Mask` | mask | the region for the second and third boxes, followed frame by frame |
| `Output` | `population`, `traces` | `traces` adds a file with every frame's values |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `ClockMode` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

### Local, the default

| line | accepts | what it does |
|---|---|---|
| `LocalIntensityPercent` | 0 to 100 | how far a pixel must stand above its surroundings, as a percent of the nucleus's own brightness. Raise it for a tighter outline, lower it for a looser one or a dim nucleus |
| `EdgeSmoothingPx` | 0 or more | smooths the edge. Start at 2 when nuclei are under about 20 pixels wide, because 4 smooths small ones away |
| `SplitUm` | 0 or more | parts touching nuclei at a neck. 0 is off, and a lower value above 0 splits more. Leave it off for lobed nuclei |
| `SmallestNucleusUm2` | 0 or more | smaller objects are dropped |

### Automatic

In place of the four lines above, for one bright nucleus in a darker cell. Start from `Otsu`, 30 and 2.

| line | accepts | what it does |
|---|---|---|
| `Thresholding` | `Otsu` | always this |
| `SizeCutoffUm2` | 0 or more | smaller objects are dropped |
| `SmoothingPx` | 0 or more | smooths the edge |

## Readouts

| readout | what it says |
|---|---|
| `Nucleus_Area_um2`, `Nucleus_Perimeter_um`, `Nucleus_Major_Axis_um`, `Nucleus_Minor_Axis_um`, `Nucleus_Feret_Diameter_um`, `Nucleus_Min_Feret_Diameter_um` | size |
| `Nucleus_Aspect_Ratio`, `Nucleus_Form_Factor`, `Nucleus_Roundness`, `Nucleus_Solidity` | shape, as in `2d-outline-shape.md` |
| `Nucleus_Object_Count` | nuclear objects found in the cell. Only the largest is measured. Always keep it |
| `Selection_Area_um2`, `Nucleus_Area_Fraction` | area of the outline and the cytoplasm, and each one's share |
| `Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio` | brightness. Above 1 when the nucleus is brighter |
| `Selection_Mean_Intensity`, `Selection_Integrated_Density` | brightness. Average and total of the outline, the nucleus and the cytoplasm |
| `Nucleus_Integrated_Density_Fraction` | brightness. The share of the signal each holds |
| `Nucleus_to_Selection_Mean_Intensity_Ratio` | brightness. Each one's average over the outline's |

A slope or a mean hides a protein that goes in and comes out again. For translocation take the highest and the last as well, and plot the traces.

## Is it right?

Look at the magenta nuclei in the pictures, on early and late frames.

- **Smaller than the stain:** lower `LocalIntensityPercent`. **Larger, with a halo:** raise it.
- **Two nuclei in one shape:** set `SplitUm`, starting at 0.5 and going down.
- **Many cells with a count of 2 or more:** fragments come in (raise the smallest size, or `LocalIntensityPercent`), or a neighbor's nucleus is inside the outline.
- **Cells skipped:** no nucleus was found. The threshold or the smallest size is too high, or the cell has none.
- **`Frame_Count` below the number of frames:** some frames had no nucleus. They are left out, not counted as 0.

The ratio doesn't change when both regions fade alike. `2d-nuclei.md` lists what else can fool it.
