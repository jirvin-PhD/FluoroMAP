# Mitochondria found by Nellie, 2D

The same readouts as `2d-mitochondria.md`, on mitochondria found by Nellie, a published program with nothing to tune.

**Use it for** an answer that doesn't depend on settings, or to check the other program's. When the look's `TOOL Nellie` line says it isn't installed, the first run downloads about 140 MB and puts new software on the person's computer. Ask first, then add `--install` to that run.

## Block

```
Routine.1=Mitochondrial morphology (Nellie)
Run.1=Mitochondrial morphology (Nellie)
Nellie.Channel=1
Nellie.Measures=Mito_Area_per_Selection_Area;Mean_Branch_Length_um;Ends_per_Mito_Length
Nellie.Mask=
Nellie.Output=population
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channel` | channel | the mitochondrial stain |
| `Measures` | columns | the readouts to write, joined by `;`. In a mask add boxes, `Mito_Count:1,1,1` |
| `Mask` | mask | the region for the second and third boxes |
| `Output` | `population`, `objects` | `objects` adds a file with a row for each mitochondrion |
| `MasksOnly` | optional `0`, `1` | 1 saves the mitochondria as masks and measures nothing. 0, or no such line, measures |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

The names in the settings file have no prefix. The columns in the results start with `Nellie_`.

| readout | what it says |
|---|---|
| `Mito_Area_per_Selection_Area`, `Mean_Branch_Length_um`, `Ends_per_Mito_Length`, `Mito_Count_per_100_um2_Selection_Area`, `Mean_Inverse_Circularity`, `Mean_Aspect_Ratio`, `Mean_Solidity`, `Mito_Count`, `Mean_Branch_Aspect_Ratio`, `Mean_Branch_Tortuosity`, `Junctions_per_Mito_Length`, `Mean_Mito_Width_um`, `Mito_Area_um2`, `Mito_Length_um`, `Selection_Area_um2`, `N_Ends`, `N_Junctions`, `N_Branches` | as in `2d-mitochondria.md` |

## Is it right?

Look at the magenta outlines in the pictures. If they are wrong there is nothing to adjust: use `2d-mitochondria.md`. Nellie joins dots that lie close together into short chains, so a cell full of dots looks less fragmented here.
