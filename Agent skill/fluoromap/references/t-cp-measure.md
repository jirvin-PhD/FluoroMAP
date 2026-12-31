# cp_measure over time

Hundreds of features for each cell on every frame, summed up over time, measured by CellProfiler's own code. For profiling, or when someone asks for a CellProfiler feature by name. Nothing to tune. For one clear question, a FluoroMAP measurement is easier to read. Read `time-series.md` first.

When the look's `TOOL cp_measure` line says it isn't installed, the first run of any cp_measure program downloads about 109 MB and puts new software on the person's computer. Ask first, then add `--install` to that run.

## Block

```
Routine.1=cp_measure T
Run.1=cp_measure T
CpMeasureT.Channels=1
CpMeasureT.Readouts=intensity:1,0,0;sizeshape:1,0,0
CpMeasureT.Mask=
CpMeasureT.Output=population
CpMeasureT.OverTime=1,0,0,0,0,0,0,1
CpMeasureT.ClockMode=Seconds
CpMeasureT.FrameIntervalS=60
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | channels | one row for each cell and channel |
| `Readouts` | readouts | families of features, see below. **Each summary in `OverTime` adds a column for every feature**, so tick few |
| `Mask` | mask | the region for the second and third boxes, followed frame by frame |
| `Output` | `population`, `traces`, `objects` | `traces` adds a file with every frame's values. `objects` adds a file with a row for each object of the mask. Not with `Nuclear_Mask` |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `ClockMode` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |

## Readouts

| readout | what it says |
|---|---|
| `intensity` | sum, mean, spread, quartiles, edge, and where the signal sits. 19 a channel |
| `texture` | Haralick's features, 3 pixels apart. 52 a channel. Not on 32-bit images |
| `granularity` | how much signal is in granules of each size. 16 a channel |
| `radial_distribution` | how the signal spreads from center to edge. 12 a channel |
| `radial_zernikes` | the signal's pattern as Zernike polynomials. 60 a channel |
| `correlation` | Pearson, Manders, RWC, Costes. 8 for each other channel. Needs two channels |
| `sizeshape` | area, perimeter, axes, moments. 75 |
| `zernike` | the outline's shape as Zernike polynomials. 30 |
| `feret` | widest and narrowest width. 2 |

Column names start with `CPM_`.

## Before you trust it

- The field background is **not** subtracted. For brightness, `t-intensity.md` is the better choice.
- Texture and granularity work in pixels, so compare only images with the same pixel size.
- With this many columns some will differ between conditions by chance. Don't pick the ones that do and report them as findings.
