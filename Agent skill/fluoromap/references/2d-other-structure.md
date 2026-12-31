# Other structure, 2D

Finds one structure you name by a threshold and measures its area, its share of the cell, its number of pieces and its brightness: ER, Golgi, nucleoli, lysosomes, a stained region. One block measures one structure. The name goes into the file, the folder and the columns.

**Use another page for** the nucleus (`2d-nuclei.md`), mitochondria (`2d-mitochondria.md`) or counting small spots (`2d-puncta.md`).

## Block

Change `Golgi` to your structure's name throughout: letters, digits and underscores, up to 30.

```
Routine.1=Other structure - Golgi
Run.1=Other structure - Golgi
OtherStructure.Golgi.Channel=1
OtherStructure.Golgi.Mode=Local (adaptive)
OtherStructure.Golgi.SizeUm2=0.15
OtherStructure.Golgi.RollingBallUm=2
OtherStructure.Golgi.PreBlurPx=0.5
OtherStructure.Golgi.SmoothingPx=2
OtherStructure.Golgi.Strictness=1
OtherStructure.Golgi.Thresholding=Otsu
OtherStructure.Golgi.DetailUm=2
OtherStructure.Golgi.LocalIntensity=3
OtherStructure.Golgi.BrightnessFloor=2
OtherStructure.Golgi.FillHoles=0
OtherStructure.Golgi.Readouts=area:1,0,0;areafraction:1,0,0;count:1,0,0;mean:1,0,0
OtherStructure.Golgi.Channels=1
OtherStructure.Golgi.SubtractFieldBackground=1
OtherStructure.Golgi.MasksOnly=0
OtherStructure.Golgi.Mask=
OtherStructure.Golgi.Output=population
```

## Settings

Every line must be there, also those the chosen mode doesn't use.

| line | accepts | what it does |
|---|---|---|
| `Channel` | channel | the channel the structure is found on |
| `Mode` | `Local (adaptive)`, `Global (auto threshold)` | Local compares each pixel with its neighborhood. For sparse, bright structures that fill less than half the cell. Global takes one automatic threshold in each cell. For large, continuous ones, though it cuts holes in one that fills most of the cell. The lines below marked for the other mode do nothing, but must stay |
| `SizeUm2` | 0 or more | smaller pieces are dropped |
| `RollingBallUm` | 0 or more | takes away background wider than this. 0 is off. **A value smaller than the structure erases it** |
| `PreBlurPx` | 0 or more | blur before the threshold, in pixels |
| `SmoothingPx` | 0 or more | smooths the edge, in pixels |
| `Strictness` | above 0 | Global only. Multiplies the threshold, so higher is stricter |
| `Thresholding` | `Otsu`, `Triangle`, `Default`, `Yen` | Global only |
| `DetailUm` | above 0 | Local only. The size of the neighborhood, about the structure's own width |
| `LocalIntensity` | number | Local only. How far above its neighborhood a pixel must be, in local noise |
| `BrightnessFloor` | number | Local only. How far above the cell's middle level a pixel must be, in noise |
| `FillHoles` | `0`, `1` | 1 fills holes inside a piece |
| `Readouts` | readouts | see below |
| `Channels` | channels or empty | what the brightness readouts are measured on. Needed as soon as one of them is listed |
| `SubtractFieldBackground` | `1`, `0` | takes the field background off the brightness readouts. It doesn't change what is found |
| `MasksOnly` | `0`, `1` | 1 saves the structure as masks and measures nothing |
| `Mask` | mask | the region for the second and third boxes |
| `Output` | `population`, `objects` | `objects` adds a file with a row for each piece |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

| readout | what it says |
|---|---|
| `area` | area of the cell and of the structure |
| `areafraction` | the share of the cell the structure takes up |
| `count` | how many separate pieces |
| `mean`, `intden` | brightness. Average and total, of the cell and of the structure |
| `intdenfraction` | brightness. The share of the cell's signal in the structure. It grows with the structure's size |
| `enrich` | brightness. The structure's average over the cell's. Above 1 when the signal gathers there |

The columns carry the name: `Golgi_Area_um2`, `Golgi_Mean_Intensity`.

## Is it right?

Look at the magenta outlines in the pictures. If the structure looks wrong at every setting, try the other mode.

- **Haze or texture found:** raise `LocalIntensity`, then `BrightnessFloor` (Local), or `Strictness` (Global).
- **Structure missed:** lower them. If only its middle or nothing is found, `RollingBallUm` is too small.
- **Large structure found only at its edge:** raise `DetailUm`, or use Global.

Where nothing is found the area and count are 0 and the averages are empty.
