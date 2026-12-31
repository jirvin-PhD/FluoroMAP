# Other structure over time, with z

Finds one structure you name by a threshold through each cell's z stack on every frame, and sums its volume, its number of pieces and its brightness up over time. One block measures one structure.

**Use confocal or deconvolved stacks.** Read `z-stacks.md` and `time-series.md` first.

## Block

Change `Golgi` to your structure's name throughout: letters, digits and underscores, up to 30.

```
Routine.1=Other structure 3D T - Golgi
Run.1=Other structure 3D T - Golgi
OtherStructure3DT.Golgi.Channel=1
OtherStructure3DT.Golgi.Mode=Local (adaptive)
OtherStructure3DT.Golgi.SizeUm3=0.15
OtherStructure3DT.Golgi.RollingBallUm=2
OtherStructure3DT.Golgi.PreBlurPx=0.5
OtherStructure3DT.Golgi.SmoothingPx=1
OtherStructure3DT.Golgi.Strictness=1
OtherStructure3DT.Golgi.Thresholding=Otsu
OtherStructure3DT.Golgi.DetailUm=2
OtherStructure3DT.Golgi.LocalIntensity=3
OtherStructure3DT.Golgi.BrightnessFloor=2
OtherStructure3DT.Golgi.FillHoles=0
OtherStructure3DT.Golgi.Readouts=volume:1,0,0;volumefraction:1,0,0;count:1,0,0;touch:1,0,0;mean:1,0,0
OtherStructure3DT.Golgi.Channels=1
OtherStructure3DT.Golgi.SubtractBackground=1
OtherStructure3DT.Golgi.MasksOnly=0
OtherStructure3DT.Golgi.Masks=frame
OtherStructure3DT.Golgi.Mask=
OtherStructure3DT.Golgi.Output=population
OtherStructure3DT.Golgi.StackEndBlank=0
OtherStructure3DT.Golgi.OverTime=1,0,0,0,0,0,0,1
OtherStructure3DT.Golgi.ClockMode=Seconds
OtherStructure3DT.Golgi.FrameIntervalS=60
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channel` | channel | the channel the structure is found on |
| `Mode` | `Local (adaptive)`, `Global (auto threshold)` | Local compares each voxel with its neighborhood in 3D. It also finds a body that fills most of its outline, such as an organoid. Global takes one automatic threshold through each cell. Use it for very dim images. Global's threshold falls with a fading signal. Local's doesn't, so a faded structure can be lost. The lines below marked for the other mode do nothing, but must stay |
| `SizeUm3` | 0 or more | smaller pieces are dropped, in µm³ |
| `RollingBallUm` | 0 or more | takes away background wider than this, plane by plane. 0 is off. **A value smaller than the structure erases it** |
| `PreBlurPx` | 0 or more | blur before the threshold, in pixels |
| `SmoothingPx` | 0 or more | smooths the edge, in pixels. 2 can erase thin tubules |
| `Strictness` | above 0 | Global only. Multiplies the threshold, so higher is stricter |
| `Thresholding` | `Otsu`, `Triangle`, `Default`, `Yen` | Global only |
| `DetailUm` | above 0 | Local only. The size of the neighborhood, about the structure's own width |
| `LocalIntensity` | number | Local only. How far above its neighborhood a voxel must be, in noise widths |
| `BrightnessFloor` | number | Local only. How far above the field's background a voxel must be, in noise widths |
| `FillHoles` | `0`, `1` | 1 fills holes closed on every side |
| `Readouts` | readouts | see below. Each is worked out on every frame |
| `Channels` | channels or empty | what the brightness readouts are measured on. Needed as soon as one of them is listed |
| `SubtractBackground` | `1`, `0` | takes the z stack's own field background off the brightness readouts, frame by frame. It doesn't change what is found |
| `MasksOnly` | `0`, `1` | 1 saves the structure as masks and measures nothing |
| `Masks` | `frame`, `fixed` | `fixed` finds the structure once, on the average of all frames, saves that one mask for every frame and measures nothing. Use it to measure brightness in a region that stays put |
| `Mask` | mask | the region for the second and third boxes, on every plane and frame. It must come from a 3D T measurement |
| `Output` | `population`, `traces`, `objects` | `traces` adds a file with every frame's values. `objects` adds a row for each piece on each frame |
| `StackEndBlank` | `0`, `1` | 1 leaves size and shape empty for a piece that touches the stack's first or last plane, and may be cut off there. It is counted either way |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `ClockMode` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |

## Readouts

| readout | what it says |
|---|---|
| `volume` | volume of the outline and of the structure |
| `volumefraction` | the share of the outline's volume the structure takes up. Falls when the stack has more empty planes |
| `count`, `density` | how many separate pieces, and how many a µm³ |
| `touch` | 1 when a piece reaches the first or last plane, and may be cut off |
| `mean`, `intden` | brightness. Average and total, of the cell and of the structure |
| `intdenfraction` | brightness. The share of the cell's signal in the structure. It grows with the structure's size |
| `enrich` | brightness. The structure's average over the cell's. Above 1 when the signal gathers there |

The columns carry the name, and the summary before the unit: `Golgi_Volume_Mean_um3_3D`. Shape is measured by `3d-other-structure.md` only.

## Is it right?

Look at the magenta structure in the pictures, on early and late frames. If it looks wrong at every setting, try the other mode.

- **Haze or texture found:** raise `LocalIntensity`, then `BrightnessFloor` (Local), or `Strictness` (Global).
- **Structure missed:** lower them. If only its middle or nothing is found, `RollingBallUm` is too small, or 0 is better.
- **Large structure found only at its edge:** raise `DetailUm`, or use Global.

Volumes near the microscope's resolution come out about 3 times too large, because of the blur in z.
