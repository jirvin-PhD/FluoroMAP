# Puncta over time, with z

Finds bright spots through each cell's z stack on every frame, then sums each readout up over time. One block counts one channel. The spots are found afresh on every frame. **To follow them**, run this first and then `3dt-tracking.md`.

Read `z-stacks.md` and `time-series.md` first.

## Block

For channel 2, change `Channel1` to `Channel2` and `C1` to `C2` throughout.

```
Routine.1=Puncta count 3D T - Channel1
Run.1=Puncta count 3D T - Channel1
PunctaCount3DT.C1.FoundBy=Thresholding settings
PunctaCount3DT.C1.BgRadiusUm=0.5
PunctaCount3DT.C1.PreBlurUm=0.1
PunctaCount3DT.C1.LocalIntensity=3
PunctaCount3DT.C1.BrightnessCutoff=25
PunctaCount3DT.C1.MinVolUm3=0.02
PunctaCount3DT.C1.MaxVolUm3=50
PunctaCount3DT.C1.Split=1
PunctaCount3DT.C1.SplitRadiusUm=0.2
PunctaCount3DT.C1.TrimZ=1
PunctaCount3DT.C1.TrimXY=1
PunctaCount3DT.C1.HotPixelRepair=1
PunctaCount3DT.C1.Masks=frame
PunctaCount3DT.C1.Readouts=Puncta_Count_3D:1,0,0;Puncta_Density_per_100_um2_3D:1,0,0
PunctaCount3DT.C1.Mask=
PunctaCount3DT.C1.MasksOnly=0
PunctaCount3DT.C1.Output=population
PunctaCount3DT.C1.StackEndBlank=0
PunctaCount3DT.C1.OverTime=1,0,0,0,0,0,0,1
PunctaCount3DT.C1.ClockMode=Seconds
PunctaCount3DT.C1.FrameIntervalS=10
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `FoundBy` | `Thresholding settings`, `Smart settings` | a note of how a person chose the settings. It changes nothing |
| `BgRadiusUm` | above 0 | size of the neighborhood a spot is compared with, in x and y, in microns. 0.75 to 1.5 times the diameter of the smallest spot |
| `PreBlurUm` | 0 or more | blur against noise before the search, in microns. Three times as much in z |
| `LocalIntensity` | 0 or more | how far above the cell's middle level a voxel must be, in noise widths. Usually 1 to 10 |
| `BrightnessCutoff` | 0 or more | how far above the field's background the brightest voxel of a spot must be, in background widths. 0 is off. **This is what gives 0 in a cell with no spots.** 25 suits a clear confocal stack, and a dim or grainy one needs far less, down to 4 |
| `MinVolUm3` | 0 or more | smaller objects are dropped, in µm³ |
| `MaxVolUm3` | above 0 | larger objects are dropped |
| `Split` | `1`, `0` | 1 parts touching spots, one for each peak |
| `SplitRadiusUm` | above 0 | two peaks closer than this are one spot, in microns. Three times as much in z |
| `TrimZ` | `1`, `0` | 1 keeps a voxel only where the signal peaks along z. It parts spots stacked above one another |
| `TrimXY` | `1`, `0` | 1 does the same within each plane. Without it the outlines are about twice as wide |
| `HotPixelRepair` | `1`, `0` | 1 repairs camera pixels that are bright and flat on every plane |
| `Masks` | `frame`, `fixed` | `fixed` finds the spots once, on the average of all frames, saves that one mask for every frame and measures nothing. Use it to measure brightness in a region that stays put |
| `Readouts` | readouts | see below. Each is worked out on every frame |
| `Mask` | mask | the region for the second and third boxes, on every plane and frame. It must come from a 3D T measurement |
| `MasksOnly` | `0`, `1` | 1 saves the spots as masks and measures nothing |
| `Output` | `population`, `traces`, `objects` | `traces` adds a file with every frame's values. `objects` adds a row for each spot on each frame |
| `StackEndBlank` | `0`, `1` | 1 leaves size and shape empty for a spot that touches the stack's first or last plane, and may be cut off there. It is counted either way |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `ClockMode` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |

## Readouts

| readout | what it says |
|---|---|
| `Puncta_Count_3D` | how many. The main readout. A spot counts once however many planes it spans |
| `Puncta_Density_per_100_um2_3D` | the count for each 100 µm² of the outline |
| `Selection_Area_um2_3D` | the area. The whole outline's is on every row anyway, so list it only with boxes for a mask |
| `Mean_Puncta_Volume_um3_3D`, `Total_Puncta_Volume_um3_3D` | size, **with the microscope's blur in it**, about 3 times too tall. Compare only cells imaged alike, and don't report it as the true size |
| `QC_Touches_Stack_End_3D` | 1 when a counted spot reaches the first or last plane |
| `Background_3D`, `Background_Width_3D`, `Brightness_Cut_3D`, `Local_Median_3D`, `Noise_Width_3D`, `First_Plane_3D`, `Last_Plane_3D`, `Hot_Pixels_3D` | what the detector read in each cell. For checking. First box only |

## Is it right?

Look at the runner's pictures. The whole pictures show the frame with the most spots, which the runner's `OBJECTS` line names, and the close-ups four frames.

- **Specks counted in cells with no spots:** raise `MinVolUm3` if they are smaller than the real spots, or else `BrightnessCutoff`, then `LocalIntensity`.
- **The cell's own edge, the bright rim around a nucleus, or a fold, counted as spots:** lower `BgRadiusUm`, or raise `LocalIntensity` in small steps. On one set 5 in place of 3 cleared the rims, and 8 lost faint spots. `BrightnessCutoff` can't tell a rim from a spot.
- **The surface of a thick body that glows, such as a worm, counted as spots:** raise `LocalIntensity`. Only `outlines/depth/` shows this.
- **Clear spots missed, or none found in a whole image:** lower `BrightnessCutoff` if they are dim, or else `LocalIntensity`.
- **Clusters counted as one:** keep `Split=1`, and lower `SplitRadiusUm`, then `BgRadiusUm`.
- **Fewer spots in a grainier image** may only be a difference in light. Count at several values of `LocalIntensity`. On four simulated stacks of 1,500 spots each, the two clear ones gave 1,409 to 1,481 and 1,331 to 1,469 at every value from 5 to 12, and far too many at 3, where the surface of the body was counted. The two grainy ones gave 1,353 and 1,345 at 5, 546 and 697 at 8, and next to nothing at 12. Take the lowest value at which the clear images are level, and call the grainy ones' counts estimates. `BrightnessCutoff=25` left nothing in the grainy ones, and 4 was low enough.
- Check a condition that should have no spots. Its count should be near 0.
- **A falling count can be fading.** `Fade_Factor_Last_3D` is the brightness of the last frame over the middle one's. When it is small, dim spots fell below the cutoff. The cutoff is not lowered with the cell, because the camera's noise doesn't fade.
