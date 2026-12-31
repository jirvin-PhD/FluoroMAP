# CellProfiler export, time series

Saves every cell's channels, and its outline as a mask, as images that CellProfiler or any other software can read. It measures nothing and writes no table.

**Use it only when** the person wants to work in other software.

## Block

```
Routine.1=CellProfiler compatibility export T
Run.1=CellProfiler compatibility export T
CellProfilerExportT.SubtractFieldBackground=1
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `SubtractFieldBackground` | `1`, `0` | takes the field background off the saved channel images. Values below it become 0 |

## What it leaves

In each condition's folder, `Timecourse Colocalization Images/` with `<cell> Mask.tif` and one `<cell> Channel<N>.tif` for every channel, each with every frame. Don't rename them: the condition, image and cell are read from the names.

**In CellProfiler, add *Extract from image file headers* in the Metadata module.** Without it CellProfiler reads the first frame alone and shows no error. The time between frames is in the settings file only. `README.txt` of the Colocalization programs in Fiji's FluoroMAP folder has the patterns CellProfiler needs to read the names.
