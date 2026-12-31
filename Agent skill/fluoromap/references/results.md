# What a run leaves behind

Everything goes in `_FluoroMAP Results - <experiment>/` inside the experiment folder. The images are not changed.

| where | what |
|---|---|
| `<condition>/Individual Selections/` | one zip for each cell: its image and its outline |
| `_Measurement - <name>/_<name> Results.csv` | the results table |
| `_Measurement - <name>/_<name> Objects.csv` | with `Output=objects`, one row for each spot, nucleus or other object |
| `_Measurement - <name>/_<name> Traces.csv` | over time, with `Output=traces`: one row for each cell and frame |
| `_Measurement - <name>/_<name> Tracks.csv`, `Events.csv`, `Object Traces.csv` | object tracking: one row for each track, one for each split, join or division, and with `Output=objecttraces` one for each object on each frame, with its place, size and brightness |
| `_Measurement - <name>/_<name> Merged Results.csv` | a series joined from separate files, with a column for each file |
| `_Measurement - <name>/_<name> Nucleus Results.csv` | Many nuclei, except over time: one row for each nucleus. The `Results.csv` beside it has one for each selection. Over time, object tracking's `Object Traces.csv` has the nuclei one by one |
| `_Measurement - <name>/Diagnostics/` | pictures of what was found in each cell, for puncta, 3D mitochondria and tracks. The runner names them under `look at` |
| `_Measurement - <name>/Masks/` | what a measurement found, as masks another measurement can use. The pixels of each object hold its number: `Selection` in `Nucleus Results.csv`, `Object_Number` in `Object Traces.csv` |
| `_Segmentation record.txt`, `_Measurement record.txt` | what was done, with every setting, in words |
| `_FluoroMAP Documentation/Diagnostics/Cell positions.csv` | where each cell sits in its image |
| `_FluoroMAP Documentation/Diagnostics/Splitting per image.csv` | how many objects each image lost, and why: at the edge, no nucleus, more than one nucleus, a nucleus with no cell around it |
| `_FluoroMAP Documentation/Diagnostics/Cells at the image edge.csv` | every cell that touches the edge, kept or left out, with the reason |
| `_FluoroMAP Documentation/Diagnostics/Field background.csv` | the background of every image and channel (`Background`), the width of its noise (`BackgroundWidth`), and anything wrong with it (`Flag`) |
| `_FluoroMAP Documentation/Diagnostics/Images with no cells.csv` | images in which Cellpose found nothing |
| `_FluoroMAP Documentation/Records/Repeat analysis record.txt` | this run, step by step, with every notice |
| `_FluoroMAP Documentation/Repeat analysis settings/` | the settings files this analysis can be repeated from |
| `_RESULTS - Brief/` | the briefs you made (`brief.md`), a folder for each. FluoroMAP leaves folders that start with `_RESULTS` alone when it runs again |

The runner's work folder has two tables beside its pictures, `outlines/Nothing found.csv` and `outlines/Near the edge.csv`: the cells in which nothing was found, and those that stop just short of the image's edge and may be cut off. They name a cell as a results table does. FluoroMAP's own records stop after 15 names, so take the skipped cells from the first one. `Field background.csv` and `Cell positions.csv` are different: there an image keeps the ending of its file, `A1.tif`.

A results table has one row for each cell: `Condition`, `Image`, `Selection`, `Channel`, `Object`, then the readouts, units in the column names. `Measurement` counts the measurements of one cell, and `Selection_Set` marks which outlines were measured. `Image` and `Selection` are short names: image `A1`, selection `10` is `A1.tif`, `Selection 10 A1.zip` in `Cell positions.csv`.

**A value can be `NaN` or empty**, when it couldn't be worked out for that cell, such as a ratio over a cytoplasm no brighter than the background. Leave these out before you take a median, and say how many there were.

**Look at the cells that stand far out before you report them.** `--do pictures --cells "Drug/image 1/3"` draws them by the names in the table. A ratio of 9 among ratios of 1 is often a bad outline, a dead cell or a very dim one.

**A cell that doesn't show the stain still gets numbers**, and its ratios mean nothing: they can look ordinary, or be negative. Agree with the person on a brightness below which a cell doesn't count, before anybody sees the answer, and take those cells out by the next section.

## Leaving cells out

`scripts/leave_out.py` takes cells out by a rule: those cut off at the image's edge, those too dim to show the stain, or single ones by name. Settle the rule before you see the answer.

```
python scripts/leave_out.py --tables "<results>/_Measurement - Nuclei/_Nuclei Results.csv" --edge "<work>/outlines/Near the edge.csv" --below "Selection_Mean_Intensity=12"
```

FluoroMAP's own table stays as it is. Beside it lie then `_Nuclei kept Results.csv` and `_Nuclei left out.csv`, which has every cell that went and why. **Make the figures, the curves and the brief from the kept tables.** Give the app `_Nuclei kept Results.csv`. The curves and tracks leave the same cells out by themselves, and the brief says how many went, and why.

- **One command holds all the rules**, because each run starts from all cells again. `--above` takes out what lies over a limit, and `--cells "Drug/image 1/3;Drug/image 2/*" --why "out of focus"` one cell and a whole image by name.
- **Several measurements of the same cells** go under one `--tables`, and a cell that goes, goes from all of them. A rule on brightness needs a measurement that has it, with the field background taken off. Nuclei and Intensity do. Beside spots or mitochondria, measure Intensity on the same channel in the same run.
- **Which brightness?** Draw the dimmest cells (`--do pictures --cells`) and agree on a number of gray levels. `--below "Mean_Intensity=BackgroundWidth"` goes by the width of each image's own background instead. On clean images that is 1 to 3 gray levels, which lets nearly every cell through. In a crowded field it is read off dim cells and far too wide. A `NOTE` says when it differs much between the images.
- **Give the person the result with and without them.** `MEANS` has both. `CHECK` says when a rule takes far more cells from one condition than from another, which can make a difference by itself, or hide one.
- **The edge list belongs to one run's outlines.** Take it from the work folder of the run that made them.

## Reading the numbers

**Cells from one image or one dish are not independent replicates.** Take one number for each image first, such as the median of its cells. Average the images of a replicate, then compare replicates. **The apps don't do this**: they take the mean of all cells of a condition, whichever image they came from, so an image with many cells counts for more. Work out the images' own numbers beside it, and say so when one image makes the difference.

**A few images can agree by chance.** With two images in each of two conditions, both of one lie above both of the other 1 time in 3 when nothing is going on, whichever way round. With three images each it is 1 time in 10, with four 1 in 35, and with five 1 in 126.

**Testing.** With one replicate for each condition, or when you don't know which images belong to which, give the numbers image by image, describe the difference and don't test it. For a question such as "from which dose", agree with the person on what counts as an effect before you measure.

**Mean or median.** FluoroMAP's apps plot and test the mean of the cells. A ratio often has a few cells far above the rest, and they pull its mean up. The first app's `Summary.csv` has both. When they don't tell the same story, give both and say so, and remove extreme cells only when the person asks for it (`outlier_test` in the app).

**With settings written by hand** the records say `Metadata not compared`, `Not determinable` and name no FluoroMAP version for the settings. That is expected: there is no earlier analysis to compare with.

**`fields were flagged when the selections were made`** can mean that no empty ground was left to read the background from, which spoils every number that has it taken off. `Field background.csv` has the reason for each image. `pixels at zero ... kept in Setup` is only the clipped images you chose to keep.

**For a figure**, a fold of the control or a ratio of two readouts, use FluoroMAP's own app on these tables: `app-measurement-processing.md`. **For the brief** that every analysis ends with: `brief.md`. **For a p-value** over repeated experiments, use the second app on what the first one exports: `app-multi-replicate-analysis.md`.
