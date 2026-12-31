# CellProfiler export, z stacks

Saves every cell's channels, and its outline as a mask, as images that CellProfiler or any other software can read. It measures nothing and writes no table.

**Use it only when** the person wants to work in other software.

## Block

```
Routine.1=CellProfiler compatibility export 3D
Run.1=CellProfiler compatibility export 3D
CellProfilerExport3D.SubtractBackground=1
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `SubtractBackground` | `1`, `0` | takes the field background off the saved channel images. Values below it become 0 |

## What it leaves

In each condition's folder, `3D Colocalization Images/` with `<cell> Mask.tif` and one `<cell> Channel<N>.tif` for every channel, each a z stack. Don't rename them: the condition, image and cell are read from the names.

The mask is the outline through every plane, not the cell's volume. In CellProfiler set *Process as 3D?* to Yes. A cell can take 64 MB, so check the free space first. `README.txt` of the Colocalization programs in Fiji's FluoroMAP folder has the patterns CellProfiler needs to read the names.
