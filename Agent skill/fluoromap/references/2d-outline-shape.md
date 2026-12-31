# Outline shape, 2D

The size and shape of the outlines themselves: cells if cells were outlined, nuclei if nuclei were. Nothing is thresholded, so there is nothing to tune.

**Use it for** spreading, rounding, elongation and nuclear size on a nuclei-only stain. **Use `2d-nuclei.md`** for nuclei inside whole-cell outlines.

## Block

```
Routine.1=Outline shape
Run.1=Outline shape
CellMorphology.Columns=Selection_Area_um2;Selection_Perimeter_um;Selection_Aspect_Ratio;Selection_Form_Factor
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Columns` | columns | the readouts to write, joined by `;`. No boxes and no mask |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

| readout | what it says |
|---|---|
| `Selection_Area_um2` | area |
| `Selection_Perimeter_um` | length of the outline |
| `Selection_Major_Axis_um`, `Selection_Minor_Axis_um` | length and width of the ellipse that fits best |
| `Selection_Feret_Diameter_um`, `Selection_Min_Feret_Diameter_um` | longest and narrowest distance across |
| `Selection_Aspect_Ratio` | 1 is round, larger is longer |
| `Selection_Form_Factor` | 1 is a circle, lower is stretched or ragged. The same number as ImageJ's circularity |
| `Selection_Roundness` | 1 is round. Ignores a ragged edge |
| `Selection_Solidity` | 1 has no dents, lower has dents or lobes |

The results have one row for each cell and always say channel 1, whichever channel was outlined.

## Before you trust it

- The numbers are only as good as the outlines. Smoothing and size settings in the segmentation change perimeter, form factor and solidity, so every condition needs the same ones.
- Cells cut by the image edge have the wrong size and shape. Use `SplitEdge=Remove` in the segmentation settings. Some cut off cells still pass when their outline stops a few pixels short of the edge. The runner's `EDGE` line names them. Say whether the result changes without them.
- Rectangles and ovals drawn by hand measure the box, not the cell.
