# Other structure, z stacks

Finds one structure you name by a threshold through each cell's z stack, and measures its volume, its number of pieces, its shape and its brightness: ER, Golgi, lysosomes, an organoid's body and its lumen. One block measures one structure.

**Use confocal or deconvolved stacks.** Read `z-stacks.md` first.

## Block

Change `Golgi` to your structure's name throughout: letters, digits and underscores, up to 30.

```
Routine.1=Other structure 3D - Golgi
Run.1=Other structure 3D - Golgi
OtherStructure3D.Golgi.Channel=1
OtherStructure3D.Golgi.Mode=Local (adaptive)
OtherStructure3D.Golgi.SizeUm3=0.15
OtherStructure3D.Golgi.RollingBallUm=2
OtherStructure3D.Golgi.PreBlurPx=0.5
OtherStructure3D.Golgi.SmoothingPx=1
OtherStructure3D.Golgi.Strictness=1
OtherStructure3D.Golgi.Thresholding=Otsu
OtherStructure3D.Golgi.DetailUm=2
OtherStructure3D.Golgi.LocalIntensity=3
OtherStructure3D.Golgi.BrightnessFloor=2
OtherStructure3D.Golgi.FillHoles=0
OtherStructure3D.Golgi.LargestOnly=0
OtherStructure3D.Golgi.Readouts=volume:1,0,0;volumefraction:1,0,0;count:1,0,0;touch:1,0,0;mean:1,0,0
OtherStructure3D.Golgi.Channels=1
OtherStructure3D.Golgi.SubtractBackground=1
OtherStructure3D.Golgi.MasksOnly=0
OtherStructure3D.Golgi.Mask=
OtherStructure3D.Golgi.Output=population
OtherStructure3D.Golgi.StackEndBlank=0
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channel` | channel | the channel the structure is found on |
| `Mode` | `Local (adaptive)`, `Global (auto threshold)` | Local compares each voxel with its neighborhood in 3D. It also finds a body that fills most of its outline, such as an organoid. Global takes one automatic threshold through each cell. Use it for very dim images. The lines below marked for the other mode do nothing, but must stay |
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
| `LargestOnly` | `0`, `1` | 1 keeps only the largest piece in each outline. For a structure that is one body, such as an organoid |
| `Readouts` | readouts | see below |
| `Channels` | channels or empty | what the brightness readouts are measured on. Needed as soon as one of them is listed |
| `SubtractBackground` | `1`, `0` | takes the z stack's own field background off the brightness readouts. It doesn't change what is found |
| `MasksOnly` | `0`, `1` | 1 saves the structure as masks and measures nothing |
| `Mask` | mask | the region for the second and third boxes, plane by plane. It must come from a z stack measurement |
| `Output` | `population`, `objects` | `objects` adds a file with a row for each piece |
| `StackEndBlank` | `0`, `1` | 1 leaves size and shape empty for a piece that touches the stack's first or last plane, and may be cut off there. It is counted either way |

## Readouts

| readout | what it says |
|---|---|
| `volume` | volume of the outline and of the structure |
| `volumefraction` | the share of the outline's volume the structure takes up. Falls when the stack has more empty planes |
| `count`, `density` | how many separate pieces, and how many a µm³ |
| `touch` | 1 when a piece reaches the first or last plane, and may be cut off |
| `surface`, `major`, `middle`, `minor`, `sphericity`, `solidity` | size and shape of the whole structure, all pieces taken together. Only for things many times larger than the blur, such as organoids |
| `cavity` | the space it encloses, such as an organoid's lumen. Not counted when open at the first or last plane |
| `mean`, `intden` | brightness. Average and total, of the cell and of the structure |
| `intdenfraction` | brightness. The share of the cell's signal in the structure. It grows with the structure's size |
| `enrich` | brightness. The structure's average over the cell's. Above 1 when the signal gathers there |

The columns carry the name: `Golgi_Volume_um3_3D`, `Golgi_Mean_Intensity_3D`.

## Is it right?

Look at the magenta structure in the pictures. If it looks wrong at every setting, try the other mode.

- **Haze or texture found:** raise `LocalIntensity`, then `BrightnessFloor` (Local), or `Strictness` (Global).
- **Structure missed:** lower them. If only its middle or nothing is found, `RollingBallUm` is too small, or 0 is better.
- **Large structure found only at its edge:** raise `DetailUm`, or use Global.

Volumes near the microscope's resolution come out about 3 times too large, because of the blur in z. Compare only stacks taken alike. Where nothing is found the volume and count are 0 and the averages are empty.

**For an organoid**, set `LargestOnly=1` and `DetailUm` near its own width, and take `volume`, `sphericity`, `solidity` and `cavity`. The body's mask then gives `3d-many-nuclei.md` its share of nuclei.
