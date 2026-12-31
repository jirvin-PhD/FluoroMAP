# CellProfiler export, 2D

Saves every cell's channels, and its outline as a mask, as images that CellProfiler or any other software can read. It measures nothing and writes no table.

**Use it only when** the person wants to work in other software. For CellProfiler's features inside FluoroMAP use `2d-cp-measure.md`, and for colocalization `2d-colocalization.md`.

## Block

```
Routine.1=CellProfiler compatibility export
Run.1=CellProfiler compatibility export
CellProfilerExport.SubtractFieldBackground=1
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `SubtractFieldBackground` | `1`, `0` | takes the field background off the saved channel images. Pixels below it become 0. Manders' coefficients need it |

## What it leaves

In each condition's folder, `CellProfiler Images/` with `<cell> Mask.tif` and one `<cell> Channel<N>.tif` for every channel. Don't rename them: the condition, image and cell are read from the names. A new export deletes the one before it.

For colocalization in CellProfiler itself, FluoroMAP's menu has a ready pipeline for these images: *2D colocalization example*, under *External programs*. It opens CellProfiler, which is a separate download, and the person runs it there. Its results load into [Measurement processing](app-measurement-processing.md).
