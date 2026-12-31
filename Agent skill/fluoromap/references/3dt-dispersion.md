# Dispersion over time, with z

How evenly a signal is spread through each cell's z stack on every frame, summed up over time. Read `z-stacks.md` and `time-series.md` first.

## Block

```
Routine.1=Dispersion 3D T
Run.1=Dispersion 3D T
Dispersion3DT.Channels=1
Dispersion3DT.SubtractBackground=1
Dispersion3DT.Readouts=Intensity_Gini_Coefficient_3D:1,0,0;Intensity_Coefficient_of_Variation_3D:1,0,0;Half_Signal_Volume_Fraction_3D:1,0,0
Dispersion3DT.Mask=
Dispersion3DT.Output=population
Dispersion3DT.OverTime=1,0,0,0,0,0,0,1
Dispersion3DT.ClockMode=Seconds
Dispersion3DT.FrameIntervalS=60
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | channels | the channels to measure. One row for each cell and channel |
| `SubtractBackground` | `1`, `0` | takes the z stack's own field background off every voxel, frame by frame |
| `Readouts` | readouts | see below. Each is worked out on every frame |
| `Mask` | mask | the region for the second and third boxes, on every plane and frame. It must come from a 3D T measurement |
| `Output` | `population`, `traces` | `traces` adds a file with every frame's values |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `ClockMode` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |

## Readouts

| readout | what it says |
|---|---|
| `Intensity_Gini_Coefficient_3D` | how unevenly the signal is shared out. 0 is even, near 1 is all in a few spots. Brightness doesn't change it |
| `Intensity_Coefficient_of_Variation_3D` | spread over mean. No upper limit, and a few very bright spots raise it more than Gini |
| `Half_Signal_Volume_Fraction_3D` | the share of the cell that holds half the signal. 0.5 is even, 0.05 is very clumped |
| `Selection_Volume_um3_3D` | the volume. The whole outline's is on every row anyway, so list it only with boxes for a mask |

## Before you trust it

Empty planes make a stack look more clumped, so compare only series with the same number of planes and step. A cell that moves is measured only where the outline is.
