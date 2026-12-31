# Mitochondria over time, with z

Finds the mitochondria through each cell's z stack on every frame and sums each readout up over time. The record's name is *Mitochondrial morphology 3D T*. **To follow them**, run this first and then `3dt-tracking.md`.

**Confocal or deconvolved stacks only.** Read `z-stacks.md` and `time-series.md` first.

## Block

```
Routine.1=Mitochondrial morphology 3D T
Run.1=Mitochondrial morphology 3D T
MitoMorphology3DT.Channel=1
MitoMorphology3DT.FoundBy=Thresholding settings
MitoMorphology3DT.MinVolUm3=0.15
MitoMorphology3DT.DetailUm=2
MitoMorphology3DT.LocalIntensityPct=5
MitoMorphology3DT.PreBlur=1
MitoMorphology3DT.BrightnessCutoffPct=20
MitoMorphology3DT.InPlaneRidge=1
MitoMorphology3DT.AxialRatio=3
MitoMorphology3DT.Measures=Mito_Volume_per_Selection_Area_3D;Mean_Branch_Length_um_3D;Mito_Width_um_3D;Ends_per_Mito_Length_3D;QC_Touches_Stack_End_3D
MitoMorphology3DT.Mask=
MitoMorphology3DT.Masks=frame
MitoMorphology3DT.Output=population
MitoMorphology3DT.StackEndBlank=0
MitoMorphology3DT.OverTime=1,0,0,0,1,1,1,1
MitoMorphology3DT.Clock=Seconds
MitoMorphology3DT.IntervalS=30
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channel` | channel | the mitochondrial stain |
| `FoundBy` | `Thresholding settings`, `Smart settings` | a note of how a person chose the settings. It changes nothing |
| `MinVolUm3` | 0 or more | smaller specks are dropped, in µm³ |
| `DetailUm` | 1 or more | the neighborhood each voxel is compared with, in microns. Try 2 and 3. Too small cuts one long mitochondrion into pieces |
| `LocalIntensityPct` | above 0 | how much brighter than its neighborhood a voxel must be, as a percent of the cell's brightest mitochondria. **Larger is stricter** |
| `PreBlur` | 0 or more | blur in each plane before the threshold, in pixels |
| `BrightnessCutoffPct` | 0 to 100 | removes whole pieces with no voxel this bright, as a percent of the cell's brightest mitochondria. 0 is off |
| `InPlaneRidge` | `1`, `0` | 1 keeps a voxel only where the signal peaks in its plane. Without it the outlines are about 60% too wide and neighbors merge |
| `AxialRatio` | above 0 | how many times longer the microscope's blur is in z than in the plane. 3 suits a confocal with an oil objective. Leave it unless you measured it |
| `Measures` | columns | the readouts to write, joined by `;`. In a mask add boxes, `Mito_Count_3D:1,1,1`. Each is worked out on every frame |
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
| `Mito_Volume_per_Selection_Area_3D` | content. Volume for each µm² of outline. **The blur in z makes volumes about 3 times too large**, so compare only stacks taken alike |
| `Mean_Branch_Length_um_3D` | falls as mitochondria fragment. Not comparable with the 2D program's |
| `Mito_Width_um_3D` | thickness in the plane. Rises with swelling |
| `Ends_per_Mito_Length_3D` | rises as mitochondria fragment, whatever the amount of them |
| `Junctions_per_Mito_Length_3D` | how branched the network is |
| `Mito_Length_per_Selection_Area_3D` | network length for each µm² of outline |
| `Mito_Count_3D`, `Mito_Count_per_100_um2_Selection_Area_3D` | separate pieces. A dense network is split at its narrow contacts first |
| `QC_Touches_Stack_End_3D` | 1 when mitochondria reach the first or last plane, and may be cut off. Always keep it. When some cells have it, give the result with and without them |
| `Depth_Brightness_3D` | the brightest mitochondria in the upper half of the cell's depth over those in the lower half. Far from 1 means the dimmer half may be undercounted. On four confocal stacks it was 0.79 to 1.08 |
| `Mito_Depth_um_3D` | how deep the mitochondria reach |
| `QC_Hot_Pixels_3D` | camera pixels repaired |
| `Selection_Area_um2_3D`, `Mito_Volume_um3_3D`, `Mito_Length_um_3D`, `N_Ends_3D`, `N_Junctions_3D`, `N_Branches_3D` | totals |

## Is it right?

Look at the magenta outlines in the pictures, on early and late frames.

- **Mitochondria you can see are not outlined:** lower `LocalIntensityPct`, and `BrightnessCutoffPct` for dim ones.
- **One long mitochondrion is outlined as several pieces:** raise `DetailUm`.
- **Haze or texture is outlined:** raise `LocalIntensityPct`.
- **Neighbors merge around the nucleus:** raise `LocalIntensityPct` or lower `PreBlur`. Some merging there is normal.
- **Swollen mitochondria that look like rings** in a stain of the outer membrane. Holes up to 1.5 µm² are filled, and a larger ring stays open and is traced as a ring or a C. No setting changes that: more `PreBlur` closes some and merges neighbors, and `InPlaneRidge=0` fills them and melts thin tubules together. Don't spend rounds on it. Say that width, branch length and free ends are less certain in those cells.

It measures every frame's whole stack, so a run can take minutes a cell. A cell too large for Fiji's memory is skipped and named at the end.
