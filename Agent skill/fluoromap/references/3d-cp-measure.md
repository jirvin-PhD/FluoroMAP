# cp_measure, z stacks

Hundreds of features for each cell through its z stack, measured by CellProfiler's own code. For profiling, or when someone asks for a CellProfiler feature by name. Nothing to tune. For one clear question, a FluoroMAP measurement is easier to read. Read `z-stacks.md` first.

When the look's `TOOL cp_measure` line says it isn't installed, the first run of any cp_measure program downloads about 109 MB and puts new software on the person's computer. Ask first, then add `--install` to that run.

## Block

```
Routine.1=cp_measure 3D
Run.1=cp_measure 3D
CpMeasure3D.Channels=1
CpMeasure3D.Readouts=intensity:1,0,0;sizeshape:1,0,0
CpMeasure3D.Mask=
CpMeasure3D.Output=population
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | channels | one row for each cell and channel |
| `Readouts` | readouts | families of features, see below |
| `Mask` | mask | the region for the second and third boxes, plane by plane. It must come from a z stack measurement |
| `Output` | `population`, `objects` | `objects` adds a file with a row for each object of the mask. Not with `Nuclear_Mask` |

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

- The field background is **not** subtracted. For brightness, `3d-intensity.md` is the better choice.
- Texture and granularity work in pixels, so compare only images with the same pixel size and z step.
- Where the z step and the pixel size differ by more than 2%, which is usual, axis lengths, mass displacement, normalized moments and the inertia tensor are empty.
- With this many columns some will differ between conditions by chance. Don't pick the ones that do and report them as findings.
