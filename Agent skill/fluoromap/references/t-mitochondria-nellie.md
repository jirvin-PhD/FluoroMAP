# Mitochondria over time, found by Nellie

The same readouts as `t-mitochondria.md`, on mitochondria found by Nellie, a published program with nothing to tune. It also measures how fast they move, from Nellie's own tracking.

**Use it for** an answer that doesn't depend on settings, or to check the other program's. When the look's `TOOL Nellie` line says it isn't installed, the first run of any Nellie program downloads about 140 MB and puts new software on the person's computer. Ask first, then add `--install` to that run. Read `time-series.md` first.

## Block

```
Routine.1=Mitochondrial morphology T (Nellie)
Run.1=Mitochondrial morphology T (Nellie)
NellieT.Channel=1
NellieT.Measures=Mito_Area_per_Selection_Area;Mean_Branch_Length_um;Ends_per_Mito_Length
NellieT.Motility=Mito_Speed_um_per_s;Mito_Tracked_Fraction
NellieT.Mask=
NellieT.Masks=frame
NellieT.Output=population
NellieT.OverTime=1,0,0,0,0,0,0,1
NellieT.Clock=Seconds
NellieT.IntervalS=10
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channel` | channel | the mitochondrial stain |
| `Measures` | columns | the readouts to write, joined by `;`. In a mask add boxes, `Mito_Count:1,1,1`. Each is worked out on every frame |
| `Motility` | columns or empty | readouts from Nellie's own tracking, joined by `;`, without boxes. Empty measures none and is about four times faster |
| `Mask` | mask | the region for the second and third boxes, followed frame by frame |
| `Masks` | `frame`, `fixed` | `fixed` finds the mitochondria once, on the average of all frames, saves that one mask for every frame and measures nothing. Use it to measure brightness in a region that stays put |
| `Output` | `population`, `traces`, `objects` | `traces` adds a file with every frame's values. `objects` adds a row for each mitochondrion on each frame |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `Clock` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `IntervalS` | above 0 | seconds between frames. The images' own is used when they record one |
| `MasksOnly` | optional `0`, `1` | 1 saves the mitochondria as masks and measures nothing. 0, or no such line, measures |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

| readout | what it says |
|---|---|
| `Mito_Area_per_Selection_Area`, `Mean_Branch_Length_um`, `Ends_per_Mito_Length`, `Mito_Count_per_100_um2_Selection_Area`, `Mean_Inverse_Circularity`, `Mean_Aspect_Ratio`, `Mean_Solidity`, `Mito_Count`, `Mean_Branch_Aspect_Ratio`, `Mean_Branch_Tortuosity`, `Junctions_per_Mito_Length`, `Mean_Mito_Width_um`, `Mito_Area_um2`, `Mito_Length_um`, `Selection_Area_um2`, `N_Ends`, `N_Junctions`, `N_Branches` | as in `2d-mitochondria.md` |
| `Mito_Speed_um_per_s` | motility. How fast they move |
| `Mito_Relative_Speed_um_per_s` | motility. Movement within each branch, with the branch's own drift taken out |
| `Mito_Acceleration_um_per_s_per_s`, `Mito_Relative_Angular_Speed_per_s`, `Mito_Relative_Acceleration_um_per_s_per_s`, `Mito_Relative_Angular_Acceleration_per_s_per_s` | motility. How the speed changes, and how branches turn |
| `Mito_Directionality` | motility. How straight the movement within each branch is |
| `Mito_Tracked_Fraction` | motility. The share of mitochondria that could be followed. Always keep it with a speed |

The names in the settings file have no prefix. The columns in the results start with `Nellie_`.

## Is it right?

Look at the magenta outlines in the pictures. If they are wrong there is nothing to adjust: use `t-mitochondria.md`.

**The speed is never 0.** Noise alone gives a still cell a few hundredths of a micron a second, so compare with a control. A drifting stage adds its own speed: turn on `SetupDrift` in segmentation. A rod that slides along its own length can't be seen to move.

**As the signal fades**, the count and the shapes can change by themselves. `Nellie_Fade_Factor_Last` is the brightness of the last frame over the first one's. Read every change beside it.
