# cp_measure over time, with z

Hundreds of features for each cell through its z stack on every frame, summed up over time, measured by CellProfiler's own code. For profiling, or when someone asks for a CellProfiler feature by name. Nothing to tune. For one clear question, a FluoroMAP measurement is easier to read. Read `z-stacks.md` and `time-series.md` first.

When the look's `TOOL cp_measure` line says it isn't installed, the first run of any cp_measure program downloads about 109 MB and puts new software on the person's computer. Ask first, then add `--install` to that run.

## Block

```
Routine.1=cp_measure 3D T
Run.1=cp_measure 3D T
CpMeasure3DT.Channels=1
CpMeasure3DT.Readouts=intensity:1,0,0;sizeshape:1,0,0
CpMeasure3DT.Mask=
CpMeasure3DT.Output=population
CpMeasure3DT.OverTime=1,0,0,0,0,0,0,1
CpMeasure3DT.ClockMode=Seconds
CpMeasure3DT.FrameIntervalS=60
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | channels | one row for each cell and channel |
| `Readouts` | readouts | families of features, see below. **Each summary in `OverTime` adds a column for every feature**, so tick few |
| `Mask` | mask | the region for the second and third boxes, on every plane and frame. It must come from a 3D T measurement |
| `Output` | `population`, `traces`, `objects` | `traces` adds a file with every frame's values. `objects` adds a file with a row for each object of the mask. Not with `Nuclear_Mask` |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `ClockMode` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |

## Readouts

| readout | what it says |
|---|---|
| `intensity` | sum, mean, spread, quartiles, edge, and where the signal sits. 21 a channel |
| `texture` | Haralick's features, 3 pixels apart. 169 a channel. Not on 32-bit images |
| `granularity` | how much signal is in granules of each size. 16 a channel |
| `correlation` | Pearson, Manders, RWC, Costes. 8 for each other channel. Needs two channels |
| `sizeshape` | volume, surface, axes, moments. 208 |

Column names start with `CPM_` and end in `_3D`.

## Before you trust it

- The field background is **not** subtracted. For brightness, `3dt-intensity.md` is the better choice.
- Texture and granularity work in pixels, so compare only images with the same pixel size and z step.
- Where the z step and the pixel size differ by more than 2%, which is usual, axis lengths, mass displacement, normalized moments and the inertia tensor are empty.
- With this many columns some will differ between conditions by chance. Don't pick the ones that do and report them as findings.
