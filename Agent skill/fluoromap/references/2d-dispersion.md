# Dispersion, 2D

How evenly a signal is spread inside each cell, however bright it is. Nothing is thresholded, so there is nothing to tune.

**Use it for** a protein that goes from diffuse to clustered, such as stress granules or aggregates, when counting the clusters isn't needed or isn't reliable. **Use another page to** count them (`2d-puncta.md`) or to measure where the signal sits against another stain (`2d-colocalization.md`).

## Block

```
Routine.1=Dispersion
Run.1=Dispersion
Dispersion.Channels=1
Dispersion.SubtractFieldBackground=1
Dispersion.Readouts=Intensity_Gini_Coefficient:1,0,0;Intensity_Coefficient_of_Variation:1,0,0;Half_Signal_Area_Fraction:1,0,0;Selection_Area_um2:1,0,0
Dispersion.Mask=
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | channels | the channels to measure. One row for each cell and channel |
| `SubtractFieldBackground` | `1`, `0` | changes all three statistics. With 0, a camera offset makes every cell look more even than it is. Never compare results made with and without it |
| `Readouts` | readouts | see below |
| `Mask` | mask | each part is measured as if it were a whole cell, so inside and outside don't add up to the total |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

| readout | what it says |
|---|---|
| `Intensity_Gini_Coefficient` | 0 when the signal is even, near 1 when a few pixels hold it all |
| `Intensity_Coefficient_of_Variation` | spread over mean. 0 when even, no upper limit. A few very bright pixels raise it most |
| `Half_Signal_Area_Fraction` | the share of the cell that holds half the signal. 0.5 when even, smaller when clustered |
| `Selection_Area_um2` | how big the cell is. Always keep it |

## Before you trust it

- **The outline changes the answer.** Empty ground inside an outline makes the signal look clustered. Look at the outlines in every condition.
- **So does cell size.** Be careful when the median area differs by more than about 20% between conditions, and say so in the report.
- A cell no brighter than its field has no value. FluoroMAP says how many there were.
