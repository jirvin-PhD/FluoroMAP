# Puncta over time

Finds bright spots in each cell on every frame, then sums each readout up over time. One block counts one channel. The spots are found afresh on every frame. **To follow them**, run this first and then `t-tracking.md`.

Read `time-series.md` first. **With no stain for the whole cell**, outline the cells on the spots' own channel. Its faint light from the rest of the cell is usually enough for Cellpose (`CellMaskChannel` in `settings-files.md`).

## Block

For channel 2, change `Channel1` to `Channel2` and `C1` to `C2` throughout.

```
Routine.1=Puncta count T - Channel1
Run.1=Puncta count T - Channel1
PunctaCountT.C1.FoundBy=Thresholding settings
PunctaCountT.C1.BgRadiusUm=0.5
PunctaCountT.C1.PreBlurUm=0.1
PunctaCountT.C1.LocalIntensity=3
PunctaCountT.C1.BrightnessCutoff=8
PunctaCountT.C1.MinUm2=0.03
PunctaCountT.C1.MaxUm2=100
PunctaCountT.C1.Watershed=1
PunctaCountT.C1.Readouts=Puncta_Count:1,0,0;Puncta_Density_per_um2:1,0,0;Mean_Puncta_Area_um2:1,0,0
PunctaCountT.C1.Mask=
PunctaCountT.C1.MasksOnly=0
PunctaCountT.C1.Output=population
PunctaCountT.C1.SubtractFieldBackground=1
PunctaCountT.C1.Masks=frame
PunctaCountT.C1.OverTime=1,0,0,0,0,0,0,1
PunctaCountT.C1.Clock=Seconds
PunctaCountT.C1.IntervalS=10
```

**These values suit pixels of about 0.09 µm.** In coarser ones they mark bright rims and seams between cells. At about 0.33 µm begin with the example `Puncta over time`: `BgRadiusUm=1`, `PreBlurUm=0.2`, `LocalIntensity=12`, `BrightnessCutoff=8` and `MinUm2=0.4`. *Where to start* in `2d-puncta.md` has values for 0.65 µm.

## Settings

| line | accepts | what it does |
|---|---|---|
| `FoundBy` | `Thresholding settings`, `Smart settings` | a note of how a person chose the settings. It changes nothing |
| `BgRadiusUm` | above 0 | size of the neighborhood a spot is compared with, in microns. 0.75 to 1.5 times the diameter of the smallest spot. Too large marks bright rims and folds |
| `PreBlurUm` | 0 or more | blur against noise before the search, in microns. Usually 0.05 to 0.3 |
| `LocalIntensity` | 0 or more | how far above its neighborhood a spot must be, in noise widths. Usually 1 to 10 |
| `BrightnessCutoff` | 0 or more | how far above the frame's own field background the brightest pixel of a spot must be, in background widths. With the whole field as the outline the background is the most common value of the whole picture. 0 is off. **This is what gives 0 in a cell with no spots** |
| `MinUm2` | 0 or more | smaller objects are dropped, in µm². Set it to about 4 pixels' area: 0.03 at 0.086 µm a pixel, 1.7 at 0.65 µm. |
| `MaxUm2` | above 0 | larger objects are dropped |
| `Watershed` | `1`, `0` | 1 parts touching spots |
| `Readouts` | readouts | see below. Each is worked out on every frame |
| `Mask` | mask | the region for the second and third boxes, followed frame by frame |
| `MasksOnly` | `0`, `1` | 1 saves the spots as masks and measures nothing |
| `Output` | `population`, `traces`, `objects` | `traces` adds a file with every frame's values. `objects` adds a row for each spot on each frame |
| `SubtractFieldBackground` | `1`, `0` | takes each frame's own field background off `Mean_Puncta_Intensity` |
| `Masks` | `frame`, `fixed` | `fixed` finds the spots once, on the average of all frames, saves that one mask for every frame and measures nothing. Use it to measure brightness in a region that stays put |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `Clock` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `IntervalS` | above 0 | seconds between frames. The images' own is used when they record one |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

| readout | what it says |
|---|---|
| `Puncta_Count` | how many. The main readout |
| `Puncta_Density_per_um2` | the count over the cell's area |
| `Selection_Area_um2` | how big the outline is. The same on every frame |
| `Mean_Puncta_Area_um2`, `Total_Puncta_Area_um2`, `Puncta_Area_Fraction` | size and cover. A brighter spot is outlined larger, so they fall as the cell fades |
| `Mean_Puncta_Intensity` | how bright the spots are |

## Is it right?

Look at the magenta spots in the pictures. The whole pictures show the frame with the most spots, which the runner's `OBJECTS` line names, and the close-ups four frames. Start with `outlines/To approve - Puncta_Mask_Channel1.png`, which has the first frame and the fullest one of a series from each condition, as they are and marked, and show it to the person too. **If spots form during the recording, there should be hardly any in the first frame.** Magenta around nuclei and along edges there means that `LocalIntensity` is too low: on the example `Puncta over time` 3 found 6 to 9 a cell before there were any, and 12 next to none.

- **Specks counted in cells with no spots:** raise `MinUm2` if they are smaller than the real spots, or else `BrightnessCutoff`, then `LocalIntensity`. A cutoff of about 8 suited one widefield microscope and about 25 one confocal.
- **The cell's own edge, the bright rim around a nucleus, or a fold, counted as spots:** lower `BgRadiusUm`, or raise `LocalIntensity` in small steps. On one set 5 in place of 3 cleared the rims, and 8 lost faint spots. `BrightnessCutoff` can't tell a rim from a spot.
- **Clear spots missed:** lower `LocalIntensity`. If they are dim, lower `BrightnessCutoff`.
- **Clusters counted as one:** keep `Watershed=1` and lower `BgRadiusUm`.
- **A falling count can be fading.** `Fade_Factor_Last` is the brightness of the last frame over the middle one's. When it is small, dim spots fell below the cutoff. The cutoff is not lowered with the cell, because the camera's noise doesn't fade.
