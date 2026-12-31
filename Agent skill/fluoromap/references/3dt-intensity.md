# Intensity over time, with z

How bright each cell is through its whole z stack on every frame, summed up over time. Or, with the kinetic readouts, the size and timing of a response as `t-intensity.md` measures it.

**Use it for** reporters followed in 3D. If the question doesn't need z, `t-intensity.md` on the projection is faster. Read `z-stacks.md` and `time-series.md` first.

## Block

```
Routine.1=Intensity 3D T
Run.1=Intensity 3D T
Intensity3DT.Channels=1
Intensity3DT.SubtractBackground=1
Intensity3DT.Mask=
Intensity3DT.Output=population
Intensity3DT.ClockMode=Seconds
Intensity3DT.FrameIntervalS=60
Intensity3DT.Readouts=Mean_Intensity_3D:1,0,0
Intensity3DT.OverTime=1,0,0,0,0,0,0,1
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | channels | the channels to measure. One row for each cell and channel |
| `SubtractBackground` | `1`, `0` | takes the z stack's own field background off the mean, median and sum, frame by frame |
| `Mask` | mask | the region for the second and third boxes, on every plane and frame. It must come from a 3D T measurement |
| `Output` | `population`, `traces`, `objects` | `traces` adds a file with every frame's values. `objects` adds a row for each object of the mask on each frame |
| `ClockMode` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |

### Summaries, the default

| line | accepts | what it does |
|---|---|---|
| `Readouts` | readouts | see below. Each is worked out on every frame |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |

### Kinetics

In place of the two lines above, for the readouts of `t-intensity.md`. Start from 10 baseline frames, 3, 5, 5, `Do not correct` and 0.

| line | accepts | what it does |
|---|---|---|
| `OverMode` | `Kinetics` | always this |
| `BaselineFrames` | above 0 | frames at the start that make the baseline, F0. **Set it to the frames before the stimulus**. The two noise readouts, `Baseline_SD` and `Signal_to_Noise_Ratio`, need 3 or more |
| `EventK` | above 0 | a spike starts this many noise widths above F0 |
| `EventRefractoryFrames` | 0 or more | frames after a spike starts in which another doesn't count |
| `TrendWindowFrames` | above 0 | frames averaged at each end for the start and end brightness |
| `BleachMode` | `Do not correct`, `Use a channel that does not respond`, `Fit each trace on its own` | correction for fading. The second is the best one. The third corrects only traces that mostly fall, and would remove a real slow fall |
| `BleachChannel` | channel or 0 | the channel that does not respond, for the second way. 0 with the others |
| `Kinetics` | kinetics | the readouts, as in `Peak_Delta_F_over_F0:1,0,0`. The names are those in `t-intensity.md`, without `_3D` |

## Readouts

| readout | what it says |
|---|---|
| `Mean_Intensity_3D` | the average over every plane |
| `Summed_Intensity_3D` | the total signal, safest for cells of different height |
| `Median_Intensity_3D` | the middle voxel |
| `Intensity_SD_3D` | how uneven the brightness is |
| `Selection_Volume_um3_3D` | the outline's area times the stack's depth. The same on every frame, and written on every row anyway |

## Before you trust it

- The outline doesn't move and runs through every plane. A cell that moves is measured only where the outline is.
- Keep `SubtractBackground=1`: the planes above and below the cell otherwise add to F0 and shrink the response.
- A series too large for Fiji's memory is skipped and named at the end (`time-series.md`).
