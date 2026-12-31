# Multi-replicate analysis

The second of FluoroMAP's analysis apps. It compares **several experiments**: each one is reduced to one mean for each condition, the mean of all its cells, and those means are plotted and tested. `scripts/run_app.py` works the real app in a browser without a window, and the person can open the same analysis in the app afterwards.

*Use it for*: a figure or a p-value for an experiment that was repeated. It needs the exports of [Measurement processing](app-measurement-processing.md) from every repeat.

## Do it

1. **Make one Replicate Data file for each experiment** with Measurement processing. All of them need the same readout, the same names for the conditions, the same `y_axis_title`, the same math and the same outlier test. Run every experiment with a copy of one settings file, changing only the date.
2. **Load them**, replicate 1 first. This prints what the app found and writes `Settings to edit.json`.

   ```
   python scripts/run_app.py --fiji <Fiji> --app replicates --files "<1>/Replicate Data (12-01-2026).csv" "<2>/Replicate Data (12-08-2026).csv" "<3>/Replicate Data (12-15-2026).csv" --work <folder>
   ```

3. **Edit that file**, save it under a name that says what it shows, and run the same command with `--settings "<that file>"`.
4. **Look at `Plot.png`**, read `Test results.csv`, and check both against *Is it right?* below.

## What counts as a replicate

A replicate is an independent repeat: another day, another passage, another animal. Fields of view, wells of one plate and cells are not. If all the images come from one day, there is one replicate, there is nothing to test, and the person should hear that plainly. When it isn't clear from the folders, ask. File names can give it away: images named for the wells `B02`, `C02` and `D02` look like one plate.

Ask as well **whether each condition sat in the same place every time**, such as the same column of the plate, or was always imaged last. That would repeat as faithfully as the treatment, and no test can tell them apart. If it did, say so in the report.

One file is one replicate. If several were measured together in one experiment folder, see *Several replicates in one experiment folder* in [Measurement processing](app-measurement-processing.md).

## Choosing the test

**The person chooses the comparison before seeing any p-value.** Ask which conditions they planned to compare. Don't run several tests and report the best.

| the experiment | `compare` | `paired` | `test` |
|---|---|---|---|
| every repeat has every condition, the usual design | `within` | `yes` | `paired_t` |
| values are a fold of the control | `within` | `yes` | `paired_t`. The control is 1 in every replicate, so it has no spread for an unpaired test to use |
| each condition came from different animals or patients | `within` | `no` | `welch` |
| groups such as WT and KO, within each condition | `between` | as above | as above |
| every group and condition with every other | `all` | `no` | `welch`. This one can't pair |

- **Compare with a reference** (`ref_mode` `reference`, `ref_level` the control's name) when only comparisons with the control matter. `pairwise` compares every pair and so needs a stronger correction.
- **Correct for several comparisons**: `holm` whenever there is more than one. `bonferroni` is stricter for no gain, and `BH` is for long exploratory lists.
- **Rank tests need more replicates.** With 3 replicates Mann-Whitney can't give less than 0.10, and Wilcoxon can't give less than 0.25. The app says so. Nobody can tell from 3 to 5 values whether they are normally distributed, so `normality` is a judgement, not something to test for here. What is compared are means of many cells, which are usually close to normal, so with few replicates take `yes`. The app then remarks that it can't check this, which is no error.
- Two replicates can be tested and mean little. One can't.

## Settings

| in the file | accepts | what it does |
|---|---|---|
| `experiment_title` | text | the figure's title. `CHECK` says when it is too long for the figure's width |
| `condition_order`, `group_order` | names, left to right | the names after any renaming. **Always set the conditions' order**: the file you were given has them by the alphabet, so the control may stand last |
| `replicates.condition_renames`, `replicates.group_renames` | `"<replicate>___<name in its file>": "<name to use>"` | makes the names of all replicates the same, such as `"2___control": "Ctrl"`. The settings file you were given lists every one |
| `replicates.condition_include`, `replicates.group_include` | the same keys, `true` or `false` | leaves a condition or group of one replicate out |
| `outlier_test.fence` | `disabled`, `inner`, `outer` | the outlier test of Measurement processing, for files that were exported without one. The app never tests a replicate twice, and refuses when only some were tested another way |
| `statistics.compare` | `none`, `within`, `between`, `all` | no test, conditions within each group, groups within each condition, everything with everything |
| `statistics.ref_mode` | `pairwise`, `reference` | every pair, or each one with the reference |
| `statistics.ref_level` | a condition for `within`, a group for `between`, `<group> × <condition>` for `all` | the reference |
| `statistics.paired` | `yes`, `no` | |
| `statistics.normality` | `yes`, `no` | |
| `statistics.correction` | `none`, `holm`, `bonferroni`, `BH` | |
| `statistics.test` | `welch`, `student`, `paired_t`, `mann_whitney`, `wilcoxon`, `ks`, `permutation` | the test that runs. Give it as well as `paired` and `normality`: `welch` for `no` and `yes`, `paired_t` for `yes` and `yes`, `mann_whitney` for `no` and `no`, `wilcoxon` for `yes` and `no` |
| `brackets.show` | `true`, `false` | brackets over the comparisons |
| `brackets.threshold` | `0.05`, `0.01`, `0.001` | draws those below it. A p-value above 0.05 can't be drawn, so give it in the caption. The brief has all of them beside the figure |
| `brackets.label` | `stars`, `p-value` | |
| `brackets.text_pt` | points | the size of what the brackets say. 11 unless you say otherwise, which suits stars and is large for p-values |
| `export.width`, `export.height`, `export.dpi` | as in Measurement processing | |
| `export.format` | `png`, `pdf`, `tiff`, `svg` | as in the first app. The brief needs `png` |

### Settings under `plot`

| in the file | accepts | what it does |
|---|---|---|
| `plot_type` | `superplot`, `bar`, `box`, `violin` | a superplot draws every cell, coloured by replicate, behind the replicates' means |
| `include_beeswarm`, `include_violin` | `true`, `false` | the cells and the violin. Both are on unless you say otherwise, so for a plain bar set both to `false` |
| `dots` | `true`, `false` | a point for each replicate's mean |
| `replicate_lines` | `true`, `false` | joins the means of one replicate. Good for a paired test |
| `show_replicate_legend` | `true`, `false` | says which colour is which replicate. **Off unless you turn it on.** They are called 1, 2 and 3, in the order of `--files`, so tell the reader which is which |
| `cell_dot_size`, `cell_dot_opacity` | points, and 0 to 1 | the cells of a superplot. 1.5 and 0.35 unless you say otherwise. With 1,000 cells or more a condition try 0.6, or the last replicate's cells hide the others |
| `bar_width` | 0.1 to 1.5 | as in Measurement processing |
| `errorbars` | `true`, `false` | mean and SEM of the replicates |
| `y_axis_title`, `units` | text | |
| `y_min`, `y_max`, `y_cut_from`, `y_cut_to` | numbers as text, or blank | as in Measurement processing |
| `y_percent` | `true`, `false` | |
| `n_descriptor`, `n_cell_descriptor` | text, such as `experiments` and `cells` | what the two numbers beside n count |
| `order_mode` | `separated`, `conditions`, `groups` | with two groups or more |
| `rep_color` | `okabe`, `classic`, `bold`, `dark`, `viridis`, `grayscale`, `pastel`, `paired`, `accent`, `blues` | the replicates' colours. `okabe` is safe for colour-blind readers |
| `color` | `classic`, `grayscale`, `pastel`, `bold`, `dark`, `paired`, `viridis`, `accent`, `blues` | the groups' colours |
| `group_names_as` | `legend`, `axis` | |
| `legend_pos` | `top`, `bottom`, `left`, `right` | |
| `x_label_angle` | `auto`, `0`, `45`, `90` | |
| `title_size`, `y_title_size`, `y_axis_size`, `x_size`, `group_size`, `n_size` | points | for a journal, see *Sizes for a journal* in Measurement processing |

These names are not the ones Measurement processing uses. Every other setting is in the `Settings.json` of any finished run.

## What it writes

| file | what it is |
|---|---|
| `Plot.png` | the figure |
| `Test results.csv` | each comparison: replicates, test, statistic, p-value, corrected p-value, and a note when a test could not run |
| `Summary.csv` | for each condition, over the replicates' means: mean, SD, SEM, and n, the number of replicates |
| `Replicate means.csv` | each replicate's mean for each condition, with its number of cells |
| `Settings.json`, `Source data/` | the whole analysis. In the app, upload the files in `Source data`, then `Settings.json`, and it is on the screen again |

In FluoroMAP the app is in the main menu, as *Multi-replicate analysis*. Keep the results in a folder of their own beside the experiments, since they belong to all of them. The brief takes the figure with its numbers and tests (*Repeated experiments* in [The brief](brief.md)).

## Is it right?

- **n is the number of experiments**, not cells, in `Summary.csv` and in the figure.
- **Every replicate has every condition**, under the same name. The app names each missing pair as it loads. A paired test does not run otherwise.
- **The replicates agree on the direction.** Read `Replicate means.csv`. One experiment that goes the other way is worth a look at its images before any test.
- **The corrected p-value is the one to report**, with the name of the test, the correction and n. Say what was compared and how many comparisons were made.
- **Give the size of the difference beside every p-value.** `Test results.csv` doesn't hold it. Take the mean of each condition over the replicates from `Summary.csv`, and the differences replicate by replicate from `Replicate means.csv`.
- **A p-value above 0.05 is not evidence of no difference**, above all with three replicates. Say that the experiment does not show one.
- **A very small p-value from three replicates is partly luck too.** The test takes the scatter from three numbers, and three numbers can agree by chance. Report it, and don't build on how small it is.
