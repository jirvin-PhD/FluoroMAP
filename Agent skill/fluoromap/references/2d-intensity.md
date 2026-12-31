# Intensity, 2D

How bright each cell is, on every channel you list, and the ratio of one channel to another. Nothing is thresholded, so there is nothing to tune.

**Use it for** reporters, stain levels, ratiometric sensors, and brightness inside or outside a saved mask. **Use another page for** nucleus against cytoplasm (`2d-nuclei.md`), how unevenly a signal is spread (`2d-dispersion.md`), or a structure that has to be found first (`2d-other-structure.md`).

## Block

```
Routine.1=Intensity
Run.1=Intensity
Intensity.Channels=1
Intensity.SubtractFieldBackground=1
Intensity.Readouts=Mean_Intensity:1,0,0;Selection_Area_um2:1,0,0
Intensity.Mask=
Intensity.Output=population
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | channels | the channels to measure. One row for each cell and channel |
| `SubtractFieldBackground` | `1`, `0` | takes the field background off the mean, median, sum and ratios |
| `Readouts` | readouts | see below |
| `Mask` | mask | the region for the second and third boxes |
| `Output` | `population`, `objects` | `objects` adds a file with a row for each object of the mask. Not with `Nuclear_Mask`, which holds one nucleus |
| `Ratios` | optional ratios | one channel's mean over another's. `1/2:1,0,0` is channel 1 over channel 2, with the same three boxes as a readout. Join several with `;` |

A ratio's first channel must be in `Channels`. The second need not be. The column is `Mean_Intensity_Ratio_to_Channel2`, on channel 1's rows.

## Readouts

| readout | what it says |
|---|---|
| `Mean_Intensity` | how bright the cell is on average |
| `Selection_Area_um2` | how big the cell is |
| `Median_Intensity` | the typical pixel, less swayed by a few bright ones |
| `Summed_Intensity` | the total signal, which grows with the cell's area |
| `Intensity_SD` | how uneven the brightness is. The background doesn't change it |

## Before you trust it

- Exposure, gain and light must be the same in every image. If they differ, tell the person before you compare anything.
- Images that were stretched to their own full brightness, one by one, can't be compared by brightness at all. 8-bit images that all reach exactly 255 are a sign of this.
- A negative value is a cell dimmer than its field. FluoroMAP keeps it, and so should you.
- The background taken off is the camera's and the medium's. Glow inside the cells needs an unstained control.
