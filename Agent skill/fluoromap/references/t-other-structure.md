# Other structure over time

Finds one structure you name by a threshold in each cell on every frame, and sums its area, its number of pieces and its brightness up over time. One block measures one structure. Read `time-series.md` first, and `2d-other-structure.md` for what suits which structure.

## Block

Change `Golgi` to your structure's name throughout: letters, digits and underscores, up to 30.

```
Routine.1=Other structure T - Golgi
Run.1=Other structure T - Golgi
OtherStructureT.Golgi.Channel=1
OtherStructureT.Golgi.Mode=Local (adaptive)
OtherStructureT.Golgi.SizeUm2=0.15
OtherStructureT.Golgi.RollingBallUm=2
OtherStructureT.Golgi.PreBlurPx=0.5
OtherStructureT.Golgi.SmoothingPx=2
OtherStructureT.Golgi.Strictness=1
OtherStructureT.Golgi.Thresholding=Otsu
OtherStructureT.Golgi.DetailUm=2
OtherStructureT.Golgi.LocalIntensity=3
OtherStructureT.Golgi.BrightnessFloor=2
OtherStructureT.Golgi.FillHoles=0
OtherStructureT.Golgi.Readouts=area:1,0,0;areafraction:1,0,0;count:1,0,0;mean:1,0,0
OtherStructureT.Golgi.Channels=1
OtherStructureT.Golgi.SubtractFieldBackground=1
OtherStructureT.Golgi.MasksOnly=0
OtherStructureT.Golgi.Masks=frame
OtherStructureT.Golgi.Mask=
OtherStructureT.Golgi.Output=population
OtherStructureT.Golgi.OverTime=1,0,0,0,0,0,0,1
OtherStructureT.Golgi.ClockMode=Seconds
OtherStructureT.Golgi.FrameIntervalS=60
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channel` | channel | the channel the structure is found on |
| `Mode` | `Local (adaptive)`, `Global (auto threshold)` | Local compares each pixel with its neighborhood. For sparse, bright structures that fill less than half the cell. Global takes one automatic threshold in each cell. For large, continuous ones. The lines below marked for the other mode do nothing, but must stay |
| `SizeUm2` | 0 or more | smaller pieces are dropped, in µm² |
| `RollingBallUm` | 0 or more | takes away background wider than this. 0 is off. **A value smaller than the structure erases it** |
| `PreBlurPx` | 0 or more | blur before the threshold, in pixels |
| `SmoothingPx` | 0 or more | smooths the edge, in pixels |
| `Strictness` | above 0 | Global only. Multiplies the threshold, so higher is stricter |
| `Thresholding` | `Otsu`, `Triangle`, `Default`, `Yen` | Global only |
| `DetailUm` | above 0 | Local only. The size of the neighborhood, about the structure's own width |
| `LocalIntensity` | number | Local only. How far above its neighborhood a pixel must be, in noise widths |
| `BrightnessFloor` | number | Local only. How far above the cell's middle level a pixel must be, in noise widths |
| `FillHoles` | `0`, `1` | 1 fills holes inside a piece |
| `Readouts` | readouts | see below. Each is worked out on every frame |
| `Channels` | channels or empty | what the brightness readouts are measured on. Needed as soon as one of them is listed |
| `SubtractFieldBackground` | `1`, `0` | takes each frame's own field background off the brightness readouts. It doesn't change what is found |
| `MasksOnly` | `0`, `1` | 1 saves the structure as masks and measures nothing |
| `Masks` | `frame`, `fixed` | `fixed` finds the structure once, on the average of all frames, saves that one mask for every frame and measures nothing. Use it to measure brightness in a region that stays put |
| `Mask` | mask | the region for the second and third boxes, followed frame by frame |
| `Output` | `population`, `traces`, `objects` | `traces` adds a file with every frame's values. `objects` adds a row for each piece on each frame |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `ClockMode` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

| readout | what it says |
|---|---|
| `area` | area of the outline and of the structure |
| `areafraction` | the share of the outline the structure takes up |
| `count` | how many separate pieces |
| `mean`, `intden` | brightness. Average and total, of the cell and of the structure |
| `intdenfraction` | brightness. The share of the cell's signal in the structure. It grows with the structure's size |
| `enrich` | brightness. The structure's average over the cell's. Above 1 when the signal gathers there |

The columns carry the name, and the summary before the unit: `Golgi_Area_Mean_um2`.

## Is it right?

Look at the magenta outlines in the pictures. If the structure looks wrong at every setting, try the other mode.

- **Haze or texture found:** raise `LocalIntensity`, then `BrightnessFloor` (Local), or `Strictness` (Global).
- **Structure missed:** lower them. If only its middle or nothing is found, `RollingBallUm` is too small, or 0 is better.
- **Large structure found only at its edge:** raise `DetailUm`, or use Global.

Each frame's threshold follows that frame's own signal, so the same structure is found as the cell fades. Where nothing is found the area and count are 0 and the averages are empty.
