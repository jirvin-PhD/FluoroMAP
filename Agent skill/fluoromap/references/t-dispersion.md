# Dispersion over time

How evenly a signal is spread in each cell on every frame, summed up over time. Nothing is thresholded.

**Use it for** a protein that gathers or spreads out during the recording. **For separate spots** use `t-puncta.md`. Read `time-series.md` first.

## Block

```
Routine.1=Dispersion T
Run.1=Dispersion T
DispersionT.Channels=1
DispersionT.SubtractFieldBackground=1
DispersionT.Readouts=Intensity_Gini_Coefficient:1,0,0;Intensity_Coefficient_of_Variation:1,0,0;Half_Signal_Area_Fraction:1,0,0
DispersionT.Mask=
DispersionT.Output=population
DispersionT.OverTime=1,0,0,0,0,0,0,1
DispersionT.ClockMode=Seconds
DispersionT.FrameIntervalS=60
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | channels | the channels to measure. One row for each cell and channel |
| `SubtractFieldBackground` | `1`, `0` | takes each frame's own field background off every pixel, which all three statistics depend on |
| `Readouts` | readouts | see below. Each is worked out on every frame |
| `Mask` | mask | the region for the second and third boxes, followed frame by frame |
| `Output` | `population`, `traces` | `traces` adds a file with every frame's values |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `ClockMode` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

| readout | what it says |
|---|---|
| `Intensity_Gini_Coefficient` | how unevenly the signal is shared out. 0 is even, near 1 is all in a few spots. Brightness doesn't change it |
| `Intensity_Coefficient_of_Variation` | spread over mean. No upper limit, and a few very bright spots raise it more than Gini |
| `Half_Signal_Area_Fraction` | the share of the cell that holds half the signal. 0.5 is even, 0.05 is very clumped |
| `Selection_Area_um2` | the area. The whole outline's is the same on every frame and on every row anyway, so list it only with boxes for a mask |

## Before you trust it

- A cell that moves is measured inside an outline that covers everywhere it went, and the empty ground in it makes the signal look more clumped.
- Fading doesn't change the three until the signal is close to the background. Then they jump, so look at the last frames in the traces.
