# Measurement processing

One of FluoroMAP's two analysis apps. It turns the results files of **one experiment** into a figure, a summary table and a file that Multi-replicate analysis can compare with other experiments. `scripts/run_app.py` works the real app in a browser without a window, so the numbers and the figure are the app's own, and the person can open the same analysis in the app afterwards.

*Use it for*: a plot of a readout across conditions, values as a fold of the control, a ratio of two readouts in each cell, readouts of several measurements for the same cells, removing outliers, or getting an experiment ready for [Multi-replicate analysis](app-multi-replicate-analysis.md).

## Do it

1. **Load the files.** This prints the conditions and measurements the app found, and writes `Settings to edit.json` to the work folder. When the conditions' names cross two things, such as two cell lines that got the same treatments, it also writes `Settings to edit - with groups.json`, with the groups filled in. Ask the person whether they want them.

   ```
   python scripts/run_app.py --fiji <Fiji> --app measurement --files "<results>/_Measurement - Intensity/_Intensity Results.csv" --work <folder>
   ```

2. **Edit that file** and save it under a name that says what it shows, such as `Intensity fold.json`. The name becomes the results folder's name, and **a second run under the same name replaces the first**. Write `y_axis_title` for a reader, such as `Nucleus area (µm²)`, and put the control first in `condition_order`. What you leave out stays as the app has it.
3. **Run it**: the same command with `--settings "<folder>/Intensity fold.json"`. Several settings files in one command each get their own figure, about 5 s apiece after the first 15 s.
4. **Look at `Plot.png`**, read `Summary.csv`, and check both against *Is it right?* below.
5. **Let the person choose how the main readout is drawn**, with `--ways`, as described next.

Ask the person first, unless they already said:
- **The day of the experiment.** The app gives no results without it, and it is how replicates are told apart later. Don't make one up.
- **Which condition is the control**, and whether they want values as measured or as a fold of it.
- **What to call the conditions** in the figure, when the folder names are not what a reader should see.
- **Whether to leave out extreme values**, and by which rule (`outlier_test`). People rarely think of it by themselves, and it has to be settled before anybody has seen the result.

## Let the person choose

```
python scripts/run_app.py --fiji <Fiji> --app measurement --files <the same files> --work <folder> --settings "<folder>/NF-kB ratio.json" --ways
```

This draws the numbers of a settings file up to four ways, puts them side by side on `NF-kB ratio - ways.png`, and says in a `WAY` line what each is good for:

| | with groups | without groups |
|---|---|---|
| A | each group by itself, to compare the conditions inside it | bars |
| B | the groups side by side, to compare them under each condition | boxes, from 5 cells a condition |
| C | as A, with boxes, or with violins when there are hundreds of cells | violins, from 30 cells a condition |
| D | no groups, every condition by itself | |

Show the person the sheet and ask which one says what they want to say. **They pick once.** Each way is finished in a folder of its own, such as `NF-kB ratio - A`, with its settings file beside it. For the other readouts copy that settings file, and change `selected_measurement` and `y_axis_title`. If nobody can answer, take A and say so.

## Which files

- `_<Name> Results.csv` of any measurement, 2D, 3D, over time or FRAP: one row a cell. Also `_<Name> Merged Results.csv` of a joined time series, and `_<Name> Nucleus Results.csv` of Many nuclei, where each row and so each n is a nucleus.
- The table CellProfiler writes from FluoroMAP's exports, and the `Source data.csv` of an earlier run of this app.
- Not `Objects`, `Traces`, `Tracks` or `Events` files. The app refuses them, because their rows are not cells. `scripts/draw_curves.py` draws a `Traces` file (`time-series.md`) and `scripts/draw_tracks.py` a `Tracks` file (`t-tracking.md`).
- **Several files at once** when they measured the same outlines: one experiment, one segmentation, one kind of selection. The app matches the cells and keeps those found in every file, and says how many. A readout name that two files share gets the file's name in front, such as `Dispersion_Selection_Area_um2`.
- Never a file that was opened and saved in Excel. It changes names such as `10-1` into dates.

## Settings

| in the file | accepts | what it does |
|---|---|---|
| `experiment_date` | `MM/DD/YYYY` or `YYYY-MM-DD` | the day of the experiment. **Always needed** |
| `experiment_title` | text | the figure's title. Blank draws none. `CHECK` says when it is longer than the figure is wide, and it would be cut off |
| `selected_measurement` | a name the app listed | the readout to analyse, by the exact name printed, whatever you rename it to |
| `conditions` | one entry for each folder name | `display_name`: the name in the figure. `group`: a group's number. `plot_include`: `false` keeps it out of the figure and the results, and it can still be a reference in the math |
| `condition_order` | display names, left to right | give it whenever you give `conditions`. Names you leave out go to the end |
| `groups` | how many, and their names | a second factor, filled in for you in `Settings to edit - with groups.json`, and written `{"count": 2, "names": {"1": "WT", "2": "KO"}}`. Give `WT Ctrl` and `KO Ctrl` the same `display_name`, `Ctrl`, and different groups |
| `group_order` | group names | left to right |
| `measurement_renames` | `[{"from": ..., "to": ...}]` | another name to show for a readout |
| `math_operations` | a list, done from top to bottom | see *Math* |
| `outlier_test.fence` | `disabled`, `inner`, `outer` | leaves out cells more than 1.5 (`inner`) or 3 (`outer`) interquartile ranges outside the middle half of their condition. Only when the person wants it, and say how many it removed |
| `outlier_test.within` | `raw`, `post_math` | tested before or after the math. With a fold of the control use `raw`: with `post_math` an extreme control cell has already moved the mean that everything was divided by |
| `export.format` | `png`, `pdf`, `tiff`, `svg` | `pdf` and `svg` are for a paper or a drawing program. A `pdf` keeps its words as text, and an `svg` as shapes, which can't be typed over. The brief needs `png`, so for a paper draw the chosen figure once more as a `pdf` |
| `export.width`, `export.height` | inches | `Settings to edit.json` has 3.5 by 2.8 for up to four conditions, 5.5 by 3.4 for up to eight and 7.2 by 3.4 for more, which suits the brief. For a journal see *Sizes for a journal* |
| `export.dpi` | `150`, `300`, `600`, `1200` | dots per inch |

### Settings under `plot`

**Which plot.** With up to about 100 cells a condition, a bar or a box with `plot_dots`. With hundreds, a violin by itself, or a box without dots. Leave `include_violin` off with a bar or a box: their outlines cross, and both say the same. **Give every repeat of an experiment the same `y_min` and `y_max`**, or their figures can't be compared by eye.

| in the file | accepts | what it does |
|---|---|---|
| `plot_tool` | `comparison`, `distribution`, `scatter` | conditions side by side, a curve of values for each condition, or one readout against another |
| `plot_type` | `bar`, `box`, `violin` | for `comparison` |
| `plot_order_mode` | `conditions`, `groups`, `separated` | with two groups or more: groups side by side within each condition, conditions within each group, or each group as a block of its own |
| `y_axis_title` | text | also the name of the value column in Replicate Data, so **give every replicate the same one**. `CHECK` says when it is longer than the figure is high, and it would be cut off |
| `plot_units` | text | shown after the title |
| `plot_y_percent` | `true`, `false` | 1.5 is written 150%. `y_min` and `y_max` stay in the table's numbers, so 100% is 1 |
| `y_min`, `y_max` | a number as text, or blank | limits of the measured axis. Bars start at 0 by themselves. When a few extreme cells squash everything else, a lower `y_max` cuts the view and leaves the means and boxes as they are. `CHECK` says how many cells then aren't drawn, and the brief says it under the figure |
| `y_cut_from`, `y_cut_to` | numbers as text, or blank | leaves this range out of the axis |
| `plot_dots` | `true`, `false` | a point for each cell |
| `dot_size`, `dot_opacity` | points, and 0 to 1 | 1.5 and 0.5 unless you say otherwise. Smaller and fainter when there are hundreds |
| `bar_width` | 0.1 to 1.5 | width of the bars, boxes and violins. 0.8 unless you say otherwise |
| `include_violin` | `true`, `false` | a violin behind a bar or box |
| `plot_errorbars` | `true`, `false` | the mean and its standard error (SEM). On unless you say otherwise. A violin's only line is this one, so leave it on there |
| `plot_n_count` | `true`, `false` | writes n |
| `n_count_descriptor` | text, such as `cells` | what n counts |
| `plot_color` | `classic`, `grayscale`, `pastel`, `bold`, `dark`, `paired`, `viridis`, `accent`, `blues` | colours go by group, so one group is one colour |
| `group_names_as` | `legend`, `axis` | where the group names go |
| `legend_pos` | `top`, `bottom`, `left`, `right` | |
| `x_label_angle` | `auto`, `0`, `45`, `90` | |
| `plot_gridlines` | `disabled`, `horizontal`, `vertical`, `all` | |
| `plot_title_size`, `y_font_size`, `y_axis_text_size`, `x_font_size`, `group_font_size`, `n_font_size` | points | 9, 8, 7, 7, 7, 6 in `Settings to edit.json`, which suits one journal column. The app's own are 10, 9, 8, 8, 8, 7 |
| `dist_palette` | `solid`, `viridis`, `magma`, `plasma`, `cividis`, `blues`, `grayscale` | for `distribution` |
| `dist_smoothing` | 0.2 to 5 | for `distribution`. Below 1 is rougher, above 1 smoother, and too smooth hides a second peak |
| `scatter_x`, `scatter_y` | names the app listed | for `scatter` |
| `scatter_layout` | `facet_condition`, `facet_group`, `single` | a panel for each condition, for each group, or one |
| `scatter_fit` | `true`, `false` | a straight line and its R squared |

Every other plot setting is in the `Settings.json` of any finished run, with the value it had. Copy a line from there and change it.

### Sizes for a journal

These are the app's own. Ask which journal and how many columns wide. The text sizes stand in the order `plot_title_size`, `y_font_size`, `y_axis_text_size`, `x_font_size`, `group_font_size`, `n_font_size`, and last `brackets.text_pt`, which only Multi-replicate analysis has.

| for | width x height, in inches | text, in points |
|---|---|---|
| Nature | 3.5 x 2.8, 4.72 x 3.4, 7.2 x 4.5 | 7, 7, 6, 6, 6, 6, 7 |
| Nature Communications | 3.46 x 2.8, 7.09 x 4.4 | 7, 7, 6, 6, 6, 6, 7 |
| Cell Press | 3.35 x 2.7, 4.49 x 3.3, 6.85 x 4.3 | 8, 8, 7, 7, 7, 6, 8 |
| Science | 3.54 x 2.8, 7.2 x 4.5 | 9, 8, 7, 7, 7, 6, 9 |
| PNAS | 3.43 x 2.7, 4.49 x 3.3, 7.01 x 4.4 | 9, 8, 7, 7, 7, 6, 9 |
| PLOS | 5.2 x 3.8, 7.5 x 4.7 | 10, 9, 8, 8, 8, 8, 10 |
| JCB | 3.35 x 2.7, 7 x 4.4 | 9, 8, 8, 8, 8, 8, 9 |
| EMBO Press | 3.43 x 2.7, 7.09 x 4.4 | 8, 8, 7, 7, 7, 7, 8 |
| JBC | 3.35 x 2.7, 5 x 3.7, 6.89 x 4.3 | 9, 8, 8, 8, 8, 8, 9 |
| Elsevier | 3.54 x 2.8, 5.51 x 4, 7.48 x 4.7 | 8, 7, 7, 7, 7, 6, 8 |
| ACS | 3.33 x 2.7, 7 x 4.4 | 8, 7, 7, 7, 7, 6, 8 |
| Frontiers | 3.35 x 2.7, 7.09 x 4.4 | 10, 9, 8, 8, 8, 8, 10 |
| a whole slide | 13.33 x 7.5, 10 x 7.5 | 28, 24, 20, 20, 20, 18, 24 |

## Math

Each entry has five parts: `{"within": "Conditions", "type": "Divide", "operand1": "All", "operand2": "Ctrl", "ref_scope": "pooled"}`. Operands are **display names**, or `All`. The second is the reference and its mean is used, except with `Add`, where the first one is.

| wanted | entries, in order |
|---|---|
| fold of the control | `Conditions`, `Divide`, `All`, `Ctrl` |
| each group as a fold of its own control | the same entry. A reference is always taken from the cell's own group |
| KO as a fold of WT, condition by condition | `Groups`, `Divide`, `All`, `WT` |
| background taken off, then a fold | `Conditions`, `Subtract`, `All`, `No stain`, then `Conditions`, `Divide`, `All`, `Ctrl`. Set `plot_include` to `false` for `No stain` |
| a ratio of two readouts in each cell | `Measurements`, `Divide`, `operand1` the selected measurement, `operand2` the other, both by the names the app listed |
| percent of the control | the fold, with `plot_y_percent` `true` |

- `type` is `Divide`, `Multiply`, `Subtract` or `Add`.
- `ref_scope` matters only when a group has no reference of its own: `pooled` uses the mean of the reference in the other groups, `exclude` leaves the group out. The app says which cells that touched. Tell the person.
- **`Conditions`, `Divide`, `All`, `All` divides every condition by its own mean**, so every one becomes 1. It is almost never what is meant.
- A name that is not in the data is skipped, and the runner prints it as a PROBLEM.

## Several replicates in one experiment folder

Folders such as `Day 1 Ctrl`, `Day 1 Drug`, `Day 2 Ctrl`, `Day 2 Drug` are several experiments measured together. The numbers come out the same as from a folder for each, with fewer runs. Make one settings file for each replicate: `plot_include` is `true` for its folders only, `display_name` is `Ctrl` and `Drug` for those, and the date is that replicate's day. In the other folders leave the name as it is. Give each file 3.5 by 2.8 inches, for `Settings to edit.json` chose a size that suits all the folders in one figure. Then every fold is of that replicate's own control, and each run gives a Replicate Data file for [Multi-replicate analysis](app-multi-replicate-analysis.md).

## What it writes

One folder for each settings file, in the work folder:

| file | what it is |
|---|---|
| `Plot.png` | the figure. `Plot - Distribution` and `Plot - Scatter` for the other two tools |
| `Summary.csv` | for each condition: mean, SD, SEM, n, median, interquartile range (IQR) and skewness |
| `Replicate Data (<date>).csv` | every cell's value after the math. The input of Multi-replicate analysis |
| `Outliers.csv` | the cells an outlier test left out |
| `Settings.json`, `Source data.csv` | the whole analysis. In the app, upload Source data, then `Settings.json` with *Upload settings JSON*, and it is on the screen again |

The app's own button saves to `<experiment>/_FluoroMAP Results - <experiment>/_RESULTS - Measurement processing/`, in a folder for each analysis. Copy the finished folder there, in the person's own experiment and not in a work copy, so they find it. In FluoroMAP the app is in the main menu, as *Measurement processing*.

## Is it right?

- **n is the number of cells you expect.** Compare it with the rows of the results file. Fewer means cells without a value, an outlier test, or files that did not match in full.
- **The control is 1** after a fold with `raw` or no outlier test. If it isn't, the math used another reference.
- **One mean, by hand.** Average one condition's column in the results file and find it in `Summary.csv`, before any math.
- **The images agree.** The app pools all cells of a condition, whichever image they came from, so an image with many cells counts for more. Work out each image's own mean or median from the results table and see whether they tell the same story (`results.md`).
- **Every PROBLEM line is settled.** It names a setting the app did not take, or an operation it skipped.
- **Don't write a p-value from this app's numbers.** Cells of one experiment are not independent repeats, so their SEM is small however little the experiment would repeat. The comparison belongs in Multi-replicate analysis, with one value for each experiment.
