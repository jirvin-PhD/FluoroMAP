# Many nuclei over time

Finds, counts and measures every nucleus in each outline on every frame, summed up over time.

**Use it for** outlines that hold many cells: how fast a colony or an embryo grows, or a whole field of cells. Read `time-series.md` first. **To follow each nucleus** or count divisions, run this and then `t-tracking.md`, which has the steps.

## Block

```
Routine.1=Many nuclei T
Run.1=Many nuclei T
ManyNucleiT.NuclearChannel=1
ManyNucleiT.Readouts=Nuclei_Count:1,0,0;Nuclei_Mean_Area_um2:1,0,0;Nuclei_Total_Area_um2:1,0,0
ManyNucleiT.Channels=
ManyNucleiT.SubtractFieldBackground=1
ManyNucleiT.MasksOnly=0
ManyNucleiT.Mask=
ManyNucleiT.Output=population
ManyNucleiT.OverTime=1,0,0,0,1,1,1,1
ManyNucleiT.ClockMode=Seconds
ManyNucleiT.FrameIntervalS=300
ManyNucleiT.NucleusThreshold=8
ManyNucleiT.SplitUm=0.5
ManyNucleiT.SmallestNucleusUm2=30
ManyNucleiT.ExcludeAtSelectionEdge=0
ManyNucleiT.OutlineBase=0
ManyNucleiT.ManyMethod=sam
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `NuclearChannel` | channel | the nuclear stain |
| `Readouts` | readouts | see below. Each is worked out on every frame |
| `Channels` | channels or empty | what the brightness readouts are measured on. Needed as soon as one of them is listed |
| `SubtractFieldBackground` | `1`, `0` | takes each frame's own field background off the means. 0 when the outline is the whole field, which leaves no empty ground to read |
| `MasksOnly` | `0`, `1` | 1 saves the nuclei as masks and measures nothing |
| `Mask` | mask | the region for the second and third boxes, followed frame by frame |
| `Output` | `population`, `traces` | `traces` adds a file with every frame's values |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `ClockMode` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |
| `NucleusThreshold` | above 0 | how much brighter than its surroundings a nucleus must be, on a scale of 2 x the square root of the gray level. Usually 2 to 80. Raise it if haze comes in, lower it if dim nuclei are missed. On images whose dark ground is already in the thousands the scale is squeezed, and 0.3 to 1 can be right |
| `SplitUm` | 0 or more | how deep a waist must be to part two touching nuclei, in microns. Lower splits more. 0 is off |
| `SmallestNucleusUm2` | 0 or more | smaller objects are dropped. Keep it near the real size, since the smoothing follows it |
| `ExcludeAtSelectionEdge` | `0`, `1` | 1 leaves out nuclei cut by the outline's edge. Those cut by the edge of the picture stay in, so with the whole field as the outline it does nothing |
| `OutlineBase` | `0`, `1` | 0 measures each nucleus's height from the frame's empty ground. 1 measures it from the middle level of the outline, for nuclei inside tissue that glows |
| `ManyMethod` | `sam`, `cyto3`, `Thresholding` | `sam` (Cellpose-SAM) and `cyto3` find the nuclei with Cellpose, a neural network, and `Thresholding` by brightness. With Cellpose, `NucleusThreshold`, `SplitUm` and `OutlineBase` do nothing, but the lines must stay |
| `ManyCellposeDiameter` | optional 0 or more | leave out. Cellpose measures the size itself on the new images |
| `ManyCellposeMeasured` | optional 0 or more | leave out |
| `ManyCellposeImagesSized` | optional 0 or more | leave out |
| `ManyCellposeSizePixelUm` | optional 0 or more | leave out |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

| readout | what it says |
|---|---|
| `Nuclei_Count` | how many nuclei |
| `Nuclei_Mean_Area_um2`, `Nuclei_Median_Area_um2` | how big one is |
| `Nuclei_Total_Area_um2` | how much area they take up |
| `Nuclei_Mean_Intensity` | brightness. The average over every nucleus |
| `Nuclei_Area_Fraction` | the share of the region the nuclei fill. Only with a mask |
| `Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio` | brightness. Nuclei over the rest of the region. Only with a mask |

## Cellpose or a threshold

**Start with Cellpose, as the block does,** when `--do look` says it runs on GPU. If it is not installed it has to be downloaded first, at least 1.5 GB for `sam` and 0.4 GB for `cyto3`: ask the person, then add `--install` to the run. On one graphics card `sam` took 0.9 seconds for a frame of 1,100 x 700 pixels, and `cyto3` 0.3. **For a threshold**, when there is no GPU or the person asks for one, write `ManyMethod=Thresholding`. It has to suit every frame, so settle it on the dimmest one and then look at the others for haze.

## Is it right?

Look at the magenta nuclei in the pictures, on early and late frames. Every nucleus should be filled once, with a gap where two meet.

- **With Cellpose**, missed, joined or cut up nuclei can't be tuned away: try the other model, or a threshold.
- **With a threshold:** lower `NucleusThreshold` when dim nuclei are missed. Raise it when haze or specks are counted, or raise the smallest size. Lower `SplitUm` when two nuclei are joined, and raise it when one is in pieces.
- **To leave out a single nucleus**, such as a polar body, or to count one found in pieces once, change the table and never the mask. Show the person each one in a picture and get a yes, count again from `Object Traces.csv`, which object tracking writes with `Output=objecttraces`, and name them all in the report.
- **Outlines far too large, in glowing tissue**, with a threshold: set `OutlineBase=1`.
- **A count that jumps from frame to frame** is the detection's, not the cells'. The runner's `OBJECTS` line has the count on every frame, and names the largest jump.

A frame with no nucleus counts as 0. There is no file with a row for each nucleus: object tracking writes that.
