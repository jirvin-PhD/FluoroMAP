# Puncta, z stacks

Counts bright spots through each cell's z stack, such as foci, vesicles, granules and lysosomes. One block counts one channel.

**Use confocal or deconvolved stacks.** On a widefield stack, light from above and below the plane is counted too, so use `2d-puncta.md` on the projection there. Read `z-stacks.md` first.

## Block

For channel 2, change `Channel1` to `Channel2` and `C1` to `C2` throughout.

```
Routine.1=Puncta count 3D - Channel1
Run.1=Puncta count 3D - Channel1
PunctaCount3D.C1.FoundBy=Thresholding settings
PunctaCount3D.C1.BgRadiusUm=0.5
PunctaCount3D.C1.PreBlurUm=0.1
PunctaCount3D.C1.LocalIntensity=3
PunctaCount3D.C1.BrightnessCutoff=25
PunctaCount3D.C1.MinVolUm3=0.02
PunctaCount3D.C1.MaxVolUm3=50
PunctaCount3D.C1.Split=1
PunctaCount3D.C1.SplitRadiusUm=0.2
PunctaCount3D.C1.TrimZ=1
PunctaCount3D.C1.TrimXY=1
PunctaCount3D.C1.HotPixelRepair=1
PunctaCount3D.C1.Readouts=Puncta_Count_3D:1,0,0;Puncta_Density_per_100_um2_3D:1,0,0;Selection_Area_um2_3D:1,0,0;QC_Touches_Stack_End_3D:1,0,0
PunctaCount3D.C1.Mask=
PunctaCount3D.C1.MasksOnly=0
PunctaCount3D.C1.Output=population
PunctaCount3D.C1.StackEndBlank=0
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
| `Readouts` | readouts | see below |
| `Mask` | mask | the region for the second and third boxes, plane by plane. It must come from a z stack measurement |
| `MasksOnly` | `0`, `1` | 1 saves the spots as masks and measures nothing |
| `Output` | `population`, `objects` | `objects` adds a file with a row for each spot |
| `StackEndBlank` | `0`, `1` | 1 leaves size and shape empty for a spot that touches the stack's first or last plane, and may be cut off there. It is counted either way |

## Readouts

| readout | what it says |
|---|---|
| `Puncta_Count_3D` | how many. The main readout. A spot counts once however many planes it spans |
| `Puncta_Density_per_100_um2_3D` | the count for each 100 µm² of the outline |
| `Selection_Area_um2_3D` | how big the outline is |
| `Mean_Puncta_Volume_um3_3D`, `Total_Puncta_Volume_um3_3D` | size, **with the microscope's blur in it**, about 3 times too tall. Compare only cells imaged alike, and don't report it as the true size |
| `QC_Touches_Stack_End_3D` | 1 when a counted spot reaches the first or last plane |
| `Background_3D`, `Background_Width_3D`, `Brightness_Cut_3D`, `Local_Median_3D`, `Noise_Width_3D`, `First_Plane_3D`, `Last_Plane_3D`, `Hot_Pixels_3D` | what the detector read in each cell. For checking. First box only |

## Is it right?

While you settle the settings with `MasksOnly=1`, look at the runner's pictures, which show the plane with the most spots, and always at `outlines/depth/` too, which has the other planes and the view from the side. After the real run look at `Diagnostics/Puncta count 3D review` in the measurement's folder. It shows a selection's planes with the spots outlined, and side views.

- **Specks counted in cells with no spots:** raise `MinVolUm3` if they are smaller than the real spots, or else `BrightnessCutoff`, then `LocalIntensity`.
- **The cell's own edge, the bright rim around a nucleus, or a fold, counted as spots:** lower `BgRadiusUm`, or raise `LocalIntensity` in small steps. On one set 5 in place of 3 cleared the rims, and 8 lost faint spots. `BrightnessCutoff` can't tell a rim from a spot.
- **The surface of a thick body that glows, such as a worm, counted as spots:** raise `LocalIntensity`. Only `outlines/depth/` shows this.
- **Clear spots missed, or none found in a whole image:** lower `BrightnessCutoff` if they are dim, or else `LocalIntensity`.
- **Clusters counted as one:** keep `Split=1`, and lower `SplitRadiusUm`, then `BgRadiusUm`.
- **Fewer spots in a grainier image** may only be a difference in light. Count at several values of `LocalIntensity`. On four simulated stacks of 1,500 spots each, the two clear ones gave 1,409 to 1,481 and 1,331 to 1,469 at every value from 5 to 12, and far too many at 3, where the surface of the body was counted. The two grainy ones gave 1,353 and 1,345 at 5, 546 and 697 at 8, and next to nothing at 12. Take the lowest value at which the clear images are level, and call the grainy ones' counts estimates. `BrightnessCutoff=25` left nothing in the grainy ones, and 4 was low enough.
- Check a condition that should have no spots. Its count should be near 0.

The background is read outside every outline, over the whole stack. Where it can't be read the cutoff is not applied, and FluoroMAP names the cell. Where cells leave little empty ground it can be read off dim cells, and the cutoff then asks for too much and drops real spots (*A crowded field* in `2d-puncta.md`). `Background_Width_3D` and `Brightness_Cut_3D` among the readouts show what was used for each cell. When the width differs 3 times or more between images, count once more with `BrightnessCutoff=0` and compare.

**For spots in each µm³** of a thick body such as a worm or an embryo, measure the body in the same run with a block from `3d-other-structure.md`, with `Mode=Global (auto threshold)`, `RollingBallUm=0`, `FillHoles=1`, `LargestOnly=1` and the readout `volume`, and divide by it. The outline won't do, because it runs through the empty planes as well.

A run takes a few seconds a cell. Two channels' spots are compared afterwards in `3d-colocalization.md`, with the two masks as thresholds.
