# cp_measure, 2D

Hundreds of features for each cell, measured by CellProfiler's own code. For profiling, or when someone asks for a CellProfiler feature by name. Nothing to tune. For one clear question, a FluoroMAP measurement is easier to read.

When the look's `TOOL cp_measure` line says it isn't installed, the first run downloads about 109 MB and puts new software on the person's computer. Ask first, then add `--install` to that run.

## Block

```
Routine.1=cp_measure
Run.1=cp_measure
CpMeasure.Channels=1
CpMeasure.Readouts=intensity:1,0,0;sizeshape:1,0,0
CpMeasure.Mask=
CpMeasure.Output=population
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | channels | one row for each cell and channel |
| `Readouts` | readouts | families of features, see below |
| `Mask` | mask | the region for the second and third boxes |
| `Output` | `population`, `objects` | `objects` adds a file with a row for each object of the mask. Not with `Nuclear_Mask` |

## Readouts

| readout | columns | what it says |
|---|---|---|
| `intensity` | 19 a channel | sum, mean, spread, quartiles, edge, and where the signal sits |
| `texture` | 52 a channel | Haralick's features, 3 pixels apart. Not on 32-bit images |
| `granularity` | 16 a channel | how much signal is in granules of each size |
| `radial_distribution` | 12 a channel | how the signal spreads from center to edge |
| `radial_zernikes` | 60 a channel | the signal's pattern as Zernike polynomials |
| `correlation` | 8 for each other channel | Pearson, Manders, RWC, Costes. Needs two channels |
| `sizeshape` | 75 | area, perimeter, axes, moments |
| `zernike` | 30 | the outline's shape as Zernike polynomials |
| `feret` | 2 | widest and narrowest width |

Column names start with `CPM_`.

## Before you trust it

- The field background is **not** subtracted. For brightness, `2d-intensity.md` is the better choice.
- Texture and granularity work in pixels, so compare only images with the same pixel size.
- With this many columns some will differ between conditions by chance. Don't pick the ones that do and report them as findings.
