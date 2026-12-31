# Mitochondria over time

Finds the mitochondria in each cell on every frame and sums each readout up over time, such as how fragmented the network is. The record's name is *Mitochondrial morphology T*. They are found afresh on every frame. **To follow them**, or to count fission and fusion, run this first and then `t-tracking.md`.

Read `time-series.md` first.

## Block

```
Routine.1=Mitochondrial morphology T
Run.1=Mitochondrial morphology T
MitoMorphologyT.Channel=1
MitoMorphologyT.FoundBy=Thresholding settings
MitoMorphologyT.MinSizeUm2=0.05
MitoMorphologyT.DetailUm=2
MitoMorphologyT.LocalIntensityPct=5
MitoMorphologyT.PreBlur=1
MitoMorphologyT.BrightnessCutoffPct=20
MitoMorphologyT.Measures=Mito_Area_per_Selection_Area;Mean_Branch_Length_um;Ends_per_Mito_Length
MitoMorphologyT.Mask=
MitoMorphologyT.Masks=frame
MitoMorphologyT.Output=population
MitoMorphologyT.OverTime=1,0,0,0,1,1,1,1
MitoMorphologyT.Clock=Seconds
MitoMorphologyT.IntervalS=10
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channel` | channel | the mitochondrial stain |
| `FoundBy` | `Thresholding settings`, `Smart settings` | a note of how a person chose the settings. It changes nothing |
| `MinSizeUm2` | 0 or more | smaller specks are dropped |
| `DetailUm` | above 0 | the neighborhood each pixel is compared with, in microns. **Try 2 and 3, since it changes the result a lot.** Too small cuts one long mitochondrion into pieces |
| `LocalIntensityPct` | 0 or more | how much brighter than its neighborhood a pixel must be, as a percent of the frame's brightest mitochondria. **Larger is stricter** |
| `PreBlur` | 0 or more | blur before the threshold, in pixels |
| `BrightnessCutoffPct` | 0 to 100 | removes whole pieces with no pixel this bright, as a percent of the frame's brightest mitochondria. 0 is off |
| `Measures` | columns | the readouts to write, joined by `;`. In a mask add boxes, `Mito_Count:1,1,1`. Each is worked out on every frame |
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
| `Mito_Area_per_Selection_Area` | content. The share of the outline that is mitochondria |
| `Mean_Branch_Length_um` | falls as mitochondria fragment |
| `Ends_per_Mito_Length` | rises as mitochondria fragment, whatever the amount of them |
| `Mito_Count_per_100_um2_Selection_Area`, `Mito_Count` | separate pieces. A connected network counts as one |
| `Mean_Inverse_Circularity`, `Mean_Aspect_Ratio`, `Mean_Solidity`, `Mean_Branch_Aspect_Ratio`, `Mean_Branch_Tortuosity`, `Junctions_per_Mito_Length`, `Mean_Mito_Width_um` | shape, as in `2d-mitochondria.md` |
| `Mito_Area_um2`, `Mito_Length_um`, `Selection_Area_um2`, `N_Ends`, `N_Junctions`, `N_Branches` | totals |

## Is it right?

Look at the magenta outlines in the pictures, on early and late frames.

- **Mitochondria you can see are not outlined:** lower `LocalIntensityPct`, and `BrightnessCutoffPct` for dim ones.
- **One long mitochondrion is outlined as several pieces:** raise `DetailUm`.
- **Haze or texture is outlined:** raise `LocalIntensityPct`.
- **Neighbors merge around the nucleus:** raise `LocalIntensityPct` or lower `PreBlur`. Some merging there is normal.
- **Swollen mitochondria that look like rings** in a stain of the outer membrane stay rings, or a C where the wall is thin. Don't spend rounds on it. Say that width, branch length and free ends are less certain in those cells.

Each frame's threshold follows that frame's brightest mitochondria, so the same ones are found as the cell fades. A cell that moves is measured only where its outline is.
