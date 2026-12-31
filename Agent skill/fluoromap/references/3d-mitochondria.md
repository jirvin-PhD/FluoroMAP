# Mitochondria, z stacks

Finds the mitochondria through each cell's z stack and measures how much there is, how long the branches are and how fragmented the network is. The record's name is *Mitochondrial morphology 3D*.

**Use it for** fission, fusion, swelling and content where mitochondria lie over one another, on **confocal or deconvolved stacks only**. On a widefield stack it measures the blur: use `2d-mitochondria.md` on the projection. **For a second opinion with nothing to tune**, run `3d-mitochondria-nellie.md` as well. Read `z-stacks.md` first.

## Block

```
Routine.1=Mitochondrial morphology 3D
Run.1=Mitochondrial morphology 3D
MitoMorphology3D.Channel=1
MitoMorphology3D.FoundBy=Thresholding settings
MitoMorphology3D.MinVolUm3=0.15
MitoMorphology3D.DetailUm=2
MitoMorphology3D.LocalIntensityPct=5
MitoMorphology3D.PreBlur=1
MitoMorphology3D.BrightnessCutoffPct=20
MitoMorphology3D.InPlaneRidge=1
MitoMorphology3D.AxialRatio=3
MitoMorphology3D.Measures=Mito_Volume_per_Selection_Area_3D;Mean_Branch_Length_um_3D;Mito_Width_um_3D;Ends_per_Mito_Length_3D;QC_Touches_Stack_End_3D
MitoMorphology3D.Mask=
MitoMorphology3D.Output=population
MitoMorphology3D.StackEndBlank=0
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
| `Measures` | columns | the readouts to write, joined by `;`. In a mask add boxes, `Mito_Count_3D:1,1,1` |
| `Mask` | mask | the region for the second and third boxes, plane by plane. It must come from a z stack measurement |
| `Output` | `population`, `objects` | `objects` adds a file with a row for each mitochondrion |
| `StackEndBlank` | `0`, `1` | 1 leaves size and shape empty for a mitochondrion that touches the stack's first or last plane, and may be cut off there. It is counted either way |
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

Start with the ones in the block.

## Is it right?

While you settle the settings with `MasksOnly=1`, look at the runner's pictures, which show the plane with the most mitochondria. After the real run look at `Diagnostics/Mito morphology 3D review` in the measurement's folder, which has a picture of each cell with its planes. The outlines are filled in there, so judge the edges on the runner's pictures.

- **Mitochondria you can see are not outlined:** lower `LocalIntensityPct`, and `BrightnessCutoffPct` for dim ones.
- **One long mitochondrion is outlined as several pieces:** raise `DetailUm`.
- **Haze or texture is outlined:** raise `LocalIntensityPct`.
- **Neighbors merge around the nucleus:** raise `LocalIntensityPct` or lower `PreBlur`. Some merging there is normal.
- **Swollen mitochondria that look like rings** in a stain of the outer membrane. Holes up to 1.5 µm² are filled, and a larger ring stays open and is traced as a ring or a C. No setting changes that: more `PreBlur` closes some and merges neighbors, and `InPlaneRidge=0` fills them and melts thin tubules together. Don't spend rounds on it. Say that width, branch length and free ends are less certain in those cells.

Branch length, width and volume move with the threshold, so compare them only between runs with the same settings. A cell takes about 5 to 20 seconds.
