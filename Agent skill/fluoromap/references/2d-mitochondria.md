# Mitochondria, 2D

Finds the mitochondria in each cell and measures how much there is, how long the branches are and how fragmented the network is. The record's name is *Mitochondrial morphology*.

**Use it for** fission, fusion and content, on images where single mitochondria can be told apart. Structures thinner than about two pixels can't be measured. **For a second opinion with nothing to tune**, run `2d-mitochondria-nellie.md` as well.

## Block

```
Routine.1=Mitochondrial morphology
Run.1=Mitochondrial morphology
MitoMorphology.Channel=1
MitoMorphology.FoundBy=Thresholding settings
MitoMorphology.MinSizeUm2=0.05
MitoMorphology.DetailUm=2
MitoMorphology.LocalIntensityPct=5
MitoMorphology.PreBlur=1
MitoMorphology.BrightnessCutoffPct=20
MitoMorphology.Measures=Mito_Area_per_Selection_Area;Mean_Branch_Length_um;Ends_per_Mito_Length
MitoMorphology.Mask=
MitoMorphology.Output=population
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channel` | channel | the mitochondrial stain |
| `FoundBy` | `Thresholding settings`, `Smart settings` | a note of how a person chose the settings. It changes nothing |
| `MinSizeUm2` | 0 or more | smaller specks are dropped |
| `DetailUm` | above 0 | the neighborhood each pixel is compared with, in microns. **Try 2 and 3, since it changes the result a lot**: on the example images 1, 2 and 3 found 3, 9 and 12% of the cell to be mitochondria. Too small cuts one long mitochondrion into pieces |
| `LocalIntensityPct` | 0 or more | how much brighter than its neighborhood a pixel must be, as a percent of the cell's brightest mitochondria. **Larger is stricter** |
| `PreBlur` | 0 or more | blur before the threshold, in pixels |
| `BrightnessCutoffPct` | 0 to 100 | removes whole pieces with no pixel this bright, as a percent of the cell's brightest mitochondria. 0 is off |
| `Measures` | columns | the readouts to write, joined by `;`. In a mask add boxes, `Mito_Count:1,1,1` |
| `Mask` | mask | the region for the second and third boxes. The mitochondria are found over the whole cell either way |
| `Output` | `population`, `objects` | `objects` adds a file with a row for each mitochondrion |
| `MasksOnly` | optional `0`, `1` | 1 saves the mitochondria as masks and measures nothing. 0, or no such line, measures |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

| readout | what it says |
|---|---|
| `Mito_Area_per_Selection_Area` | content. The share of the cell that is mitochondria |
| `Mean_Branch_Length_um` | falls as mitochondria fragment |
| `Ends_per_Mito_Length` | rises as mitochondria fragment, whatever the amount of them |
| `Mito_Count_per_100_um2_Selection_Area`, `Mito_Count` | separate pieces. A connected network counts as one |
| `Mean_Inverse_Circularity`, `Mean_Aspect_Ratio`, `Mean_Solidity` | shape of the pieces. The first is what the field calls form factor |
| `Mean_Branch_Aspect_Ratio`, `Mean_Branch_Tortuosity` | how tubular and how winding the branches are |
| `Junctions_per_Mito_Length` | how branched the network is |
| `Mean_Mito_Width_um` | thickness. About 0.5 for dots and tubules alike, so only swelling moves it |
| `Mito_Area_um2`, `Mito_Length_um`, `Selection_Area_um2`, `N_Ends`, `N_Junctions`, `N_Branches` | totals |

Start with the first three.

## Is it right?

Look at the magenta outlines in the pictures.

- **Mitochondria you can see are not outlined:** lower `LocalIntensityPct`, and `BrightnessCutoffPct` for dim ones.
- **One long mitochondrion is outlined as several pieces:** raise `DetailUm`.
- **Haze or texture is outlined:** raise `LocalIntensityPct`.
- **Neighbors merge around the nucleus:** raise `LocalIntensityPct` or lower `PreBlur`. Some merging there is normal.
- **Swollen mitochondria that look like rings** in a stain of the outer membrane stay rings, or a C where the wall is thin. Don't spend rounds on it. Say that width, branch length and free ends are less certain in those cells.

Branch length, branch aspect ratio and width move with the threshold, so compare them only between runs with the same settings. A cell with no mitochondria has an area of 0 and no value for the averages.
