# Time series

Read this before any `t-` or `3dt-` page. It says what to write in the segmentation settings and what every measurement over time has in common. For a series with z planes read `z-stacks.md` too.

## In the segmentation settings

| line | accepts | what it does |
|---|---|---|
| `IP.MaskMode` | the two below | how many outlines each cell gets |
| `SetupDrift` | `On`, `Off` | shifts every frame onto the first one. **`On` when the whole field moves**, as it does when a stage drifts. It corrects x and y, not z |
| `FrameIntervalOverride` | 0 or more | the time between frames, for files that hold none. **Ask the person.** 0 uses the files' own |
| `FrameIntervalUnit` | `ms`, `s`, `min`, `h` | the unit of that number |
| `SaveZStacks` | `On`, `Off` | `On` for a `3dt-` measurement, which needs the planes |
| `SetupSeries` | `On`, `Off` | `On` joins separate files into one series. See *Frames in separate files* |

**One outline for the whole series** is the usual choice:

```
IP.MaskMode=One mask for the whole series (projection)
```

It is drawn on all the frames laid over one another, so it covers everywhere the cell went, and it works with Cellpose. Everything inside it is then measured on every frame. **A cell that crawls far gets a large outline that is partly empty.** That lowers means and fractions and leaves counts and tracks alone.

**An outline for every frame** follows a cell that moves or changes shape. It works with a threshold only, and only for cells that don't touch, because FluoroMAP can't part touching cells frame by frame. When cells move and touch, see *Cells that move*:

```
IP.MaskMode=A mask per frame (tracks objects that move or change shape)
SplitMethod=Hand
Separation.Mode=auto
```

Don't measure the brightness of the stain that was outlined this way: the outline grows as the stain gets brighter, which hides part of the change.

`--do look` prints how many time points each file has, and `images/frames/` shows up to eight of them side by side, z stacks flattened. Ask the person for the time between frames if it isn't in the files, and never guess it: every speed and slope goes by it.

**A `JUMP` line** means that a whole field got brighter or dimmer from one frame to the next, and `images/frames/` then has both frames. Ask what happened there. A change over such a step is a before and an after, so give those two and no slope.

### Cells that move

Look at `images/frames/` before you choose, and tell the person which of these their series is:

| the cells | what works |
|---|---|
| stay in their place, or creep less than their own width | one outline for the whole series |
| move, and don't touch each other | an outline for every frame |
| move and touch | neither. After a while one outline for the series holds a neighbor, and outlines for every frame can't be parted |

**For cells that move and touch** there are two ways left:

- **Follow their nuclei**, for speed and divisions: *Nuclei in a field* in `t-tracking.md`.
- **Measure every frame as an image of its own.** `--do prepare --each-frame` makes a file of each frame (`preparing-files.md`). Then outline them with Cellpose and measure them with the `2d-` pages. The number at the end of each name gives the time, and the runner's `FRAMES` line how to work it out. **The cells aren't linked from frame to frame**, so nothing can be said about the change in a single cell. Give one number for each field and frame, such as the mean spots in a cell, and plot those. On four movies of cells under heat stress, spots counted this way rose and fell as in the authors' own counts (correlation 0.97 and 1.00).

### Drift

The runner's pictures show it: an outline that fits the first frame and not the last. FluoroMAP measures the drift of every frame by itself. When it isn't sure of a frame it asks a person. The runner answers those windows the way they open, which is what FluoroMAP recommends, and saves a picture of each in the work folder's `windows/`. Look at them. **Images 200 pixels wide or less are always left as they are**, because they are too small to search.

`_FluoroMAP Documentation/Manifests/Frame drift manifest.csv` has a line for every frame. `dx` and `dy` are the pixels it was moved, and `Result` says why:

| `Result` | meaning |
|---|---|
| `Reference` | the frame that all others are moved onto |
| `Corrected`, `Corrected at review` | moved |
| `No drift` | it was in place |
| `Not corrected at review`, `Nearest clear frame 10 - two likely shifts` | FluoroMAP wasn't sure and left the frame where it was |

A few frames left where they were do little harm when the ones around them barely moved. **When most frames of a series are left**, the picture has nothing steady to go by, such as a field in which every cell crawls. Turn `SetupDrift` off then and say so, because a series in which some frames were moved and others weren't can jump more than it did before.

### Frames in separate files

Put the files of each series into a subfolder of their own, inside the condition's folder: `experiment/condition/series 1/frame 01.tif`. Then:

```
SetupSeries=On
Series.SeriesOrder=Number at the end of the filename
```

`Series.SeriesOrder` can also be `Acquisition time from the raw file` or `File modification date`.

**A joined series has no time between frames, whatever you store.** Only `t-intensity.md` measures it, one value for each file. Its table is then `_Intensity T Merged Results.csv`, with a column for each file: `Mean_Intensity_Acq1`, `Mean_Intensity_Acq2`, and the change over the first, `Delta_F_over_F0_Acq2`. For anything else, join the frames into one file with a frame interval first, and tell the person that you did.

## What every measurement over time has in common

**Each readout is measured on every frame, then summed up.** `OverTime` says how, with eight 0 or 1 in this order:

| | summary | in the column's name |
|---|---|---|
| 1 | average of all frames | `Mean` |
| 2 | standard deviation | `SD` |
| 3 | lowest | `Min` |
| 4 | highest | `Max` |
| 5 | first frame | `First` |
| 6 | last frame | `Last` |
| 7 | last minus first | `Change` |
| 8 | slope of a straight line through all frames | `Slope` |

So `1,0,0,0,0,0,0,1` gives the average and the slope. The summary comes before the unit: `Selection_Area_Mean_um2`, `Selection_Area_Slope_um2_per_min`.

- **Change against a slope.** The slope uses every frame and is less noisy, but it is only right for something that goes steadily one way. For something that goes up and comes back, use `Max` and `Last`, or the traces.
- **A frame with no value is left out, not counted as 0.** `Frame_Count` says how many frames were used.
- **`traces`** adds a file with every frame's values: one row for each cell and frame. Write it whenever you want a curve, and always look at some curves before you trust a slope. The Measurement processing app can't read this file. `scripts/draw_curves.py` draws it: a thin line for each image, a thick one for each condition, and a table of the numbers. Cells that `leave_out.py` took out (`results.md`) stay out, unless you add `--all`. `--doubling` draws every doubling as the same step, for cells that divide. For a figure that it can't draw, write your own script on that table and keep the numbers as they are.

```
python scripts/draw_curves.py --measurement "<results>/_Measurement - Puncta_Channel1 T" --readout Puncta_Count --order "Ctrl;Drug" --work <folder>
```

- **`objects`** numbers the things it finds afresh on every frame. Object 3 on frame 1 isn't object 3 on frame 2. To follow them use `t-tracking.md`, or `3dt-tracking.md`. With `Output=objecttraces` it writes the place, size and brightness of each one on every frame.

**The clock.** `Seconds` gives slopes per minute. The run uses the time between frames that the first series records, and the number in the settings only when the files record none. Series whose own time differs by more than 1% are skipped and named, so measure them in a run of their own. `Frame numbers only` gives slopes per frame. Never pool the two.

**`Masks=fixed`** finds a structure once, on the average of all frames, and saves that one mask for every frame. It measures nothing. Use it to measure brightness in a region that stays put, as in this pair, each with the rest of its own block. Turn on the second box of the readouts, as in `Peak_Delta_F_over_F0:0,1,0`, or nothing is measured inside the mask:

```
Routine.1=Mitochondrial morphology T
Run.1=Mitochondrial morphology T-Fixed
MitoMorphologyT.Masks=fixed
Routine.2=Timecourse
Run.2=Timecourse-Mitochondrial_Mask_Fixed
Timecourse.Mask=_Measurement - Mitochondria T|Mitochondrial_Mask_Fixed
```

With `Masks=frame` the region is found again on every frame, and a dimming signal can shrink it.

**Mask names** are those of `settings-files.md`. The folder names end in ` T`, or ` 3D T` for a series with z planes, and a measurement takes only masks of its own kind.

## Before you trust it

- **Bleaching looks like a loss.** Compare every change with a control that was imaged the same way. `t-intensity.md` measures the bleaching and can correct for it.
- **The number of cells is not the number of frames.** One row is one cell. Never use the rows of the traces file as replicates.
- **Large series.** A 3D series that doesn't fit into Fiji's memory is skipped and named at the end. Tell the person to give ImageJ more memory in Edit > Options > Memory & Threads.
