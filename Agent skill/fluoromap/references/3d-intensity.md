# Intensity, z stacks

How bright each cell is through its whole z stack, on every channel you list. Nothing is thresholded, so there is nothing to tune.

**Use it for** stain or reporter levels in 3D, and brightness inside or outside a saved 3D mask. Read `z-stacks.md` first: the outline runs through every plane, empty ones included.

## Block

```
Routine.1=Intensity 3D
Run.1=Intensity 3D
Intensity3D.Channels=1
Intensity3D.SubtractBackground=1
Intensity3D.Readouts=Mean_Intensity_3D:1,0,0;Selection_Volume_um3_3D:1,0,0
Intensity3D.Mask=
Intensity3D.Output=population
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | channels | the channels to measure. One row for each cell and channel |
| `SubtractBackground` | `1`, `0` | takes the z stack's own field background off the mean, median and sum |
| `Readouts` | readouts | see below |
| `Mask` | mask | the region for the second and third boxes, plane by plane. It must come from a z stack measurement |
| `Output` | `population`, `objects` | `objects` adds a file with a row for each object of the mask. Not with `Nuclear_Mask`, which holds one nucleus |

## Readouts

| readout | what it says |
|---|---|
| `Mean_Intensity_3D` | the average over every plane. Empty planes pull it down |
| `Summed_Intensity_3D` | the total signal. With the background taken off, empty planes add almost nothing, so it is the safest for cells of different height |
| `Selection_Volume_um3_3D` | the outline's area times the stack's depth. **Not the cell's own volume** |
| `Median_Intensity_3D` | the middle voxel. Often an empty one in a tall stack |
| `Intensity_SD_3D` | how uneven the brightness is |

## Before you trust it

- Compare only stacks with the same number of planes, step and exposure. More empty planes lower the mean.
- Keep `SubtractBackground=1`. Without it the empty planes add the camera's offset to the sum.
- A ratio of two channels is made afterwards from their two rows, `Mean_Intensity_3D` over `Mean_Intensity_3D`. There is no ratio line here.
