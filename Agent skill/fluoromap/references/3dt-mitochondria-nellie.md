# Mitochondria over time with z, found by Nellie

The same readouts as `3dt-mitochondria.md`, on mitochondria found by Nellie in 3D, with nothing to tune. It also measures how fast they move through x, y and z. It needs 3 planes or more, and confocal or deconvolved stacks.

**Use it for** an answer that doesn't depend on settings, or to check the other program's. When the look's `TOOL Nellie` line says it isn't installed, the first run of any Nellie program downloads about 140 MB and puts new software on the person's computer. Ask first, then add `--install` to that run. Read `z-stacks.md` and `time-series.md` first.

## Block

```
Routine.1=Mitochondrial morphology 3D T (Nellie)
Run.1=Mitochondrial morphology 3D T (Nellie)
Nellie3DT.Channel=1
Nellie3DT.Measures=Mito_Volume_per_Selection_Area_3D;Mean_Branch_Length_um_3D;Ends_per_Mito_Length_3D
Nellie3DT.Motility=Mito_Speed_um_per_s_3D;Mito_Tracked_Fraction_3D
Nellie3DT.Mask=
Nellie3DT.Masks=frame
Nellie3DT.Output=population
Nellie3DT.StackEndBlank=0
Nellie3DT.OverTime=1,0,0,0,0,0,0,1
Nellie3DT.Clock=Seconds
Nellie3DT.IntervalS=30
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channel` | channel | the mitochondrial stain |
| `Measures` | columns | the readouts to write, joined by `;`. In a mask add boxes, `Mito_Count_3D:1,1,1`. Each is worked out on every frame |
| `Motility` | columns or empty | readouts from Nellie's own tracking, joined by `;`, without boxes. Empty measures none and is faster |
| `Mask` | mask | the region for the second and third boxes, on every plane and frame. It must come from a 3D T measurement |
| `Masks` | `frame`, `fixed` | `fixed` finds the mitochondria once, on the average of all frames, saves that one mask for every frame and measures nothing. Use it to measure brightness in a region that stays put |
| `Output` | `population`, `traces`, `objects` | `traces` adds a file with every frame's values. `objects` adds a row for each mitochondrion on each frame |
| `StackEndBlank` | `0`, `1` | 1 leaves size and shape empty for a mitochondrion that touches the stack's first or last plane, and may be cut off there. It is counted either way |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `Clock` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `IntervalS` | above 0 | seconds between frames. The images' own is used when they record one |
| `MasksOnly` | optional `0`, `1` | 1 saves the mitochondria as masks and measures nothing. 0, or no such line, measures |

## Readouts

| readout | what it says |
|---|---|
| `Mito_Volume_per_Selection_Area_3D`, `Mean_Branch_Length_um_3D`, `Mito_Width_um_3D`, `Mito_Length_per_Selection_Area_3D`, `Junctions_per_Mito_Length_3D`, `Ends_per_Mito_Length_3D`, `Mito_Count_3D`, `Mito_Count_per_100_um2_Selection_Area_3D`, `Selection_Area_um2_3D`, `Mito_Volume_um3_3D`, `Mito_Length_um_3D`, `N_Ends_3D`, `N_Junctions_3D`, `N_Branches_3D`, `Mito_Depth_um_3D`, `Depth_Brightness_3D`, `QC_Touches_Stack_End_3D`, `QC_Hot_Pixels_3D` | as in `3d-mitochondria.md`. The hot pixels are always 0 here |
| `Mito_Speed_um_per_s_3D` | motility. How fast they move |
| `Mito_Relative_Speed_um_per_s_3D` | motility. Movement within each branch, with the branch's own drift taken out |
| `Mito_Acceleration_um_per_s_per_s_3D`, `Mito_Relative_Angular_Speed_per_s_3D`, `Mito_Relative_Acceleration_um_per_s_per_s_3D`, `Mito_Relative_Angular_Acceleration_per_s_per_s_3D` | motility. How the speed changes, and how branches turn |
| `Mito_Directionality_3D` | motility. How straight the movement within each branch is |
| `Mito_Tracked_Fraction_3D` | motility. The share of mitochondria that could be followed. Always keep it with a speed |

The names in the settings file have no prefix. The columns in the results start with `Nellie_`.

## Is it right?

Look at the magenta outlines in the pictures. If they are wrong there is nothing to adjust: use `3dt-mitochondria.md`.

**The speed is never 0.** Noise alone gives a still cell a few hundredths of a micron a second, so compare with a control. A drifting stage adds its own speed: turn on `SetupDrift` in segmentation. A rod that slides along its own length can't be seen to move.

**As the signal fades**, the count and the shapes can change by themselves. `Nellie_Fade_Factor_Last_3D` is the brightness of the last frame over the first one's. Read every change beside it.
