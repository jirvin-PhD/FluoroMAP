# Outline shape over time

The size and shape of each frame's own outline, summed up over time: spreading, rounding, elongation.

**It needs an outline for every frame**, which FluoroMAP makes with a threshold only, and only for cells that don't touch. Set these three lines in the segmentation settings, with the threshold block of `settings-files.md`:

```
IP.MaskMode=A mask per frame (tracks objects that move or change shape)
SplitMethod=Hand
Separation.Mode=auto
```

**With Cellpose or splitting by nuclei there is one outline for all frames**, and this measurement skips every series, since a shape that is drawn once never changes. For cells that touch, measure `Nucleus_Area_um2` and the other nuclear shapes over time instead (`t-nuclei.md`), or have the person cut the cells apart by hand (`Separation.Mode=hand`). Read `time-series.md` first.

## Block

```
Routine.1=Outline shape T
Run.1=Outline shape T
CellMorphologyT.Readouts=Selection_Area_um2:1,0,0;Selection_Perimeter_um:1,0,0;Selection_Aspect_Ratio:1,0,0;Selection_Form_Factor:1,0,0
CellMorphologyT.OverTime=1,1,0,0,1,1,1,1
CellMorphologyT.Output=traces
CellMorphologyT.ClockMode=Seconds
CellMorphologyT.FrameIntervalS=300
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Readouts` | readouts | see below. Only the first box counts, since a shape has no part inside a mask |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `Output` | `population`, `traces` | `traces` adds a file with every frame's values |
| `ClockMode` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

| readout | what it says |
|---|---|
| `Selection_Area_um2` | area |
| `Selection_Perimeter_um` | length of the outline |
| `Selection_Major_Axis_um`, `Selection_Minor_Axis_um` | length and width of the ellipse that fits best |
| `Selection_Feret_Diameter_um`, `Selection_Min_Feret_Diameter_um` | longest and narrowest distance across |
| `Selection_Aspect_Ratio` | 1 is round, larger is longer |
| `Selection_Form_Factor` | 1 is a circle, lower is stretched or ragged |
| `Selection_Roundness` | 1 is round. Ignores a ragged edge |
| `Selection_Solidity` | 1 has no dents, lower has dents or lobes |

## Before you trust it

- **A cell that fades can seem to shrink**, because each frame's outline follows that frame's threshold. Compare its area with its brightness over time.
- **The outlines jump from frame to frame** when cells touch. Look at the traces of a few cells before you read a slope.
- `Frame_Count` is the number of frames that had an outline. The others are left out, not counted as 0.
- The results have one row for each cell and always say channel 1.
