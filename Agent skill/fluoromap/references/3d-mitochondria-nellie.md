# Mitochondria found by Nellie, z stacks

The same readouts as `3d-mitochondria.md`, on mitochondria found by Nellie in 3D, with nothing to tune. It needs 3 planes or more, and confocal or deconvolved stacks.

**Use it for** an answer that doesn't depend on settings, or to check the other program's. When the look's `TOOL Nellie` line says it isn't installed, the first run of any Nellie program downloads about 140 MB and puts new software on the person's computer. Ask first, then add `--install` to that run. Read `z-stacks.md` first.

## Block

```
Routine.1=Mitochondrial morphology 3D (Nellie)
Run.1=Mitochondrial morphology 3D (Nellie)
Nellie3D.Channel=1
Nellie3D.Measures=Mito_Volume_per_Selection_Area_3D;Mean_Branch_Length_um_3D;Mito_Width_um_3D;Ends_per_Mito_Length_3D;QC_Touches_Stack_End_3D
Nellie3D.Mask=
Nellie3D.Output=population
Nellie3D.StackEndBlank=0
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channel` | channel | the mitochondrial stain |
| `Measures` | columns | the readouts to write, joined by `;`. In a mask add boxes, `Mito_Count_3D:1,1,1` |
| `Mask` | mask | the region for the second and third boxes, plane by plane. It must come from a z stack measurement |
| `Output` | `population`, `objects` | `objects` adds a file with a row for each mitochondrion |
| `StackEndBlank` | `0`, `1` | 1 leaves size and shape empty for a mitochondrion that touches the stack's first or last plane, and may be cut off there. It is counted either way |
| `MasksOnly` | optional `0`, `1` | 1 saves the mitochondria as masks and measures nothing. 0, or no such line, measures |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

| readout | what it says |
|---|---|
| `Mito_Volume_per_Selection_Area_3D`, `Mean_Branch_Length_um_3D`, `Mito_Width_um_3D`, `Mito_Length_per_Selection_Area_3D`, `Junctions_per_Mito_Length_3D`, `Ends_per_Mito_Length_3D`, `Mito_Count_3D`, `Mito_Count_per_100_um2_Selection_Area_3D`, `Selection_Area_um2_3D`, `Mito_Volume_um3_3D`, `Mito_Length_um_3D`, `N_Ends_3D`, `N_Junctions_3D`, `N_Branches_3D`, `Mito_Depth_um_3D`, `Depth_Brightness_3D`, `QC_Touches_Stack_End_3D`, `QC_Hot_Pixels_3D` | as in `3d-mitochondria.md`. The hot pixels are always 0 here |

The names in the settings file have no prefix. The columns in the results start with `Nellie_`.

## Is it right?

Look at the magenta outlines in the pictures. If they are wrong there is nothing to adjust: use `3d-mitochondria.md`. With planes 0.2 to 0.3 µm apart, Nellie can join tubes that lie one plane above another. The blur in z makes volumes about 3 times too large.
