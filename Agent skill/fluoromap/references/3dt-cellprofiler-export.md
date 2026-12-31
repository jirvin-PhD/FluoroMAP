# CellProfiler export, time series with z

Saves every cell's channels, and its outline as a mask, as images that CellProfiler or any other software can read. It measures nothing and writes no table.

**Use it only when** the person wants to work in other software.

## Block

```
Routine.1=CellProfiler compatibility export 3D T
Run.1=CellProfiler compatibility export 3D T
CellProfilerExport3DT.SubtractBackground=1
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `SubtractBackground` | `1`, `0` | takes the field background off the saved channel images. Values below it become 0 |

## What it leaves

In each condition's folder, `Timecourse 3D Colocalization Images/` with `<cell> Mask.tif` and one `<cell> Channel<N> T<frame>.tif` for every channel and frame, each a z stack. Don't rename them: the condition, image and cell are read from the names.

In CellProfiler set *Process as 3D?* to Yes. It can't follow objects in 3D. These files take a lot of space, so check the free space first. `README.txt` of the Colocalization programs in Fiji's FluoroMAP folder has the patterns CellProfiler needs to read the names.
