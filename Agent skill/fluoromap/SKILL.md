---
name: fluoromap
description: Runs FluoroMAP, the fluorescence microscopy analysis program for Fiji/ImageJ, with nobody at the screen, from a folder of images to per-cell measurements, figures, statistics and a written brief. Covers single images, z stacks, time series, object tracking and FRAP. Use when someone wants cells segmented or measured with FluoroMAP, wants images sorted into the folders FluoroMAP needs, wants a FluoroMAP analysis repeated on new images, wants FluoroMAP results plotted or compared between experiments, or asks what a FluoroMAP result or setting means.
compatibility: Needs a Fiji with FluoroMAP installed and Python 3.8 or newer, with no extra packages. Works best with a graphics card that Cellpose can use. Figures, statistics and the brief's PDF need Chrome, Edge or Chromium, and curves and tracks Python's pandas and matplotlib. Tested on Windows only.
---

# Running FluoroMAP

FluoroMAP turns a folder of microscope images into outlines (one saved selection for each cell) and measurements (one row for each cell). A person runs it through windows. You run it through **Repeat analysis**, the part of FluoroMAP that carries out a whole analysis from two settings files. `scripts/run_fluoromap.py` starts it and answers its questions. `scripts/run_app.py` then makes figures and statistics with FluoroMAP's own apps, `scripts/draw_curves.py` and `scripts/draw_tracks.py` draw curves over time and tracks, which the apps can't, `scripts/leave_out.py` takes cells out of the results by a rule, and `scripts/make_brief.py` puts it all on a few pages for the person.

Never edit FluoroMAP's own files, and never write your own segmentation or measurement in place of FluoroMAP's.

## What it runs on

**The scripts are Python 3, 3.8 or newer, and only the two that draw curves and tracks need packages.** The part that runs inside Fiji is JavaScript, and Fiji brings what that needs. Write your own arithmetic on a results table in Python too: its `csv` module is enough. Don't open the tables in Excel, which turns names such as `10-1` into dates, and write no ImageJ macros. The commands in these pages start in the folder of this file. From anywhere else, give each script its whole path.

On a Mac or Linux the command is usually `python3`. On Windows, `python` is often only a link to the Microsoft Store, and answers `Python was not found`. Try `py -3`, then the Python that FluoroMAP's Cellpose uses, which needs no installing: `<home>/.local/share/appose/fluoromap/cellpose-sam/.pixi/envs/default/python.exe`, where `<home>` is `C:/Users/<name>`, or `bin/python` in place of `python.exe` on a Mac or Linux. With `nellie` in place of `cellpose-sam` it has pandas and matplotlib too. If none of these is there, ask the person before you install one.

## Steps

**An analysis is finished when the person holds the brief of step 13**, and not when the numbers are there. The scripts end with a `next` line that says what follows.

1. **Check the folder, before anything else.** FluoroMAP takes the conditions from the folders' names and the images from inside them, and it looks nowhere else:

   ```
   TNF experiment/       the experiment: the folder you give to FluoroMAP
     Control/            a folder for each condition, even when there is only one
       image 1.czi       the images, directly inside it
       image 2.czi
     TNF 10 ng/
       image 1.czi
   ```

   As soon as somebody points you to images, run `python scripts/sort_images.py --images <folder>` on them. It opens no image, changes nothing, and ends with `FITS` or `DOES NOT FIT`.
   - **If it doesn't fit, lay the images out anew**, by `references/folder-structure.md`. Ask the person what the names don't tell you, show them which image goes where, and with their yes let the script copy the images into a new folder. That one is the experiment from then on. If the images have to be seen first, `--do look` opens them where they lie. **Never move, rename or delete the person's own files.**
   - **If it fits, read its `NAMES` and `ASK` lines all the same.** Test shots, two cell lines or two days in the folders' names are for the person to explain.
   - **Each file has to hold one image with all its channels, slices and frames.** `.lif` files hold several, some microscopes write each channel, slice or frame as a file of its own, and some TIFFs don't say whether their pages are channels, slices or frames. `references/preparing-files.md` puts all three right.
   - **An experiment that was repeated**, on another day or with other animals, is another folder, run with the same settings. It takes fewer runs to have them all in one experiment, with the repeat in each folder's name: `Day 1 Ctrl`, `Day 1 Drug`, `Day 2 Ctrl` and so on. `references/app-measurement-processing.md` says how a figure then keeps them apart.
2. **Take a first look** with `--do look`, which needs no settings. It opens every image, prints what the files say about themselves and the microscope and whether Cellpose can run here, and saves pictures. All of that stays on the computer. **Looking at a picture sends it to the company that runs your model**, so open none until the person has said that the images may leave the computer. If they have said so already, look at them now, because the pictures raise questions of their own.
3. **Ask the person, all at once**, whatever you haven't been told. Read the page of the measurement they seem to need first (step 4), because some have questions of their own:
   - what each channel shows, what is to be measured, and which folder is the control
   - every `ASK` line the look printed, such as a missing pixel size
   - for z stacks, whether they are confocal or widefield, if the look's `MICROSCOPE` line doesn't say. For time series, whether something was added or changed during the recording, and when
   - whether all images were taken with the same light and exposure
   - which cells to leave out: those cut off at the image's edge, and those that don't show the stain. When cells or nuclei are counted, also what counts as one: dividing, dead or broken up ones
   - what they would count as an effect, before anybody has seen a number
   - for the figures: what to call the conditions, the day of the experiment, which the app can't do without, whether to show values as measured or as a fold of the control, and whether to leave out extreme values. One figure shows one readout
   - **whether the conditions fall into groups**, such as two genotypes that got the same treatments, and what they want to compare: the treatments within each genotype, or the genotypes under each treatment
   - for a p-value also: the date of each repeat, whether each one had its own cells and its own treatment, and which conditions they planned to compare. Read `references/app-multi-replicate-analysis.md` before you ask, because these have to be settled before anybody has seen a number
   - whether the images may leave the computer

   Don't guess any of these, and don't run on a made-up pixel size, z step or time between frames, because sizes and speeds go by them.
4. **Choose the measurement** from the table below and read its page. For z stacks read `references/z-stacks.md` first, and for time series `references/time-series.md`. They say what to add to the segmentation settings.
5. **Make two rough guesses** for each condition from the pictures of the look: **how crowded the cells are**, and **how many pixels wide one cell is**, against the red ruler and with its dim outer part. A z stack is shown flattened. `images/` has whole images, all of them when there are 12 or fewer and else three of each condition, and `images/close-ups/` a part of each, enlarged. `images/planes/` and `images/frames/` show several slices and frames of one image side by side. **For a time series, see there whether each cell stays in its place.** If cells move and touch each other, FluoroMAP can't give one number for each cell over time. Tell the person now, with what `references/time-series.md` offers instead.
6. **Choose how to find the cells.** **Use Cellpose**, a neural network, when it has a GPU here. Use a threshold when it has none, or when the person asks for one, and then how crowded the cells are decides where to start. This is yours to choose, so don't put it to the person as a question. A whole worm, embryo, organoid or sheet of cells needs a threshold too, because Cellpose looks for cells and can miss it. `references/settings-files.md` has both ways, each with a block to copy, and what every line means.
7. **Get the outlines right.** Run with `--do segment`, then look at every picture in the work folder's `outlines/`, against the list under *Judging outlines*. With more than six images, `outlines/sheets/` has them twelve to a page: look at every page, then open the whole picture of each image that looks odd and of one or two from every condition. Change one or two settings a round, or you won't know which one helped, and run again until they are right. In a crowded field look in `outlines/filled/` too, where every cell is colored in: a gap that cells enclose passes for a cell when only lines are drawn. Judge outlines on the pictures alone, never on the measurements they lead to, and use the same settings for every condition.
8. **Settle the measurement's settings.** If it finds something inside the cells, such as nuclei or spots, run `--do measure` with `--copy` and `MasksOnly=1`, which draws what it finds and writes no tables. The runner still prints how many it found, so choose by the pictures and not by which condition comes out ahead. Look at the pictures of every condition against *Judging what was found*, first of all at the one the `SHOW` line names. Adjust and run again until they are right, then set `MasksOnly=0`.
9. **Show the person both, the outlines and what was found inside them, and get a yes before you measure.** For what was found there is `outlines/To approve - <what>.png`: the same part of a few images as it is and marked, and of a time series the first frame too. You will accept outlines and spots a person would not. Ask what they can see there: whether each outline holds one whole cell, which marks are wrong, and what was missed. Which setting puts it right is for you to find out. To reject single cells they can use Quality check on FluoroMAP's menu, which the runner skips. If nobody can answer, go on, and say at the top of your report that nobody approved them.
10. **Run everything** with `--do all`, or `--do measure` when the outlines you want are already saved.
11. **Read the results** (`references/results.md`). The cells whose values stand far out can be drawn by name, so look at them before you believe them. **Cells you agreed to leave out in step 3 go now**, with `scripts/leave_out.py`, and everything after this is made from the tables it writes. With the same settings a run finds the same outlines and the same things again, so there is no need to check that.
12. **Make the figures**, by `references/app-measurement-processing.md`. Draw the main readout several ways with `--ways`, show the person the sheet it makes, and let them pick one: each group by itself or side by side, as bars, boxes or violins. Draw the other readouts the way they picked. The two `draw_` scripts make curves over time and tracks (`references/time-series.md`, `references/t-tracking.md`), and need a Python with pandas and matplotlib (*What it runs on*). For a p-value over repeated experiments go on to `references/app-multi-replicate-analysis.md`.
13. **Hand over the results, and a brief**, by `references/brief.md`. `scripts/make_brief.py` puts the figures, an image of each condition with its outlines, and the same cells enlarged with what was measured in them on a few pages, and fills in the numbers. The words are yours: what the answer is, which settings you used and why, what was left out, and what FluoroMAP said under `Messages from each step` in `Repeat analysis record.txt`. Show it to the person as a draft, and change what they ask for. Don't change a setting after you have seen which way the result goes. If you find a fault only now, such as real spots that were passed over, tell the person, correct it, run every condition again, and give them both results.

## Which measurement

A page's name is a kind and a measurement, such as `references/3d-puncta.md`. The kinds are `2d-` for single images and flattened z stacks, `3d-` for z stacks, `t-` for time series, and `3dt-` for time series with z slices.

| the question | page | kinds |
|---|---|---|
| How bright is each cell? One channel against another? How does it respond over time? | `intensity` | all |
| Does a protein move into or out of the nucleus? How big is the nucleus? | `nuclei` | all |
| How many spots, such as foci, vesicles or granules? | `puncta` | all |
| How much mitochondria, and how long or connected? | `mitochondria`, or `mitochondria-nellie` with nothing to tune | all |
| How much of another structure, such as Golgi or fibers? | `other-structure` | all |
| Do two stains overlap? | `colocalization` | all |
| Is a signal even or clumped? | `dispersion` | all |
| How many nuclei in a colony, organoid, embryo or whole field? | `many-nuclei` | all |
| How big is each cell, and what shape? | `outline-shape` | `2d-`, `t-` |
| How fast do spots, mitochondria or nuclei move? Do they wander or travel? Do they split, join or divide? | `tracking` | `t-`, `3dt-` |
| How fast does a bleached spot or nucleus recover? | `frap` | `t-` |
| Fluorescence lifetimes (FLIM)? | `lifetime` | all |
| Hundreds of features for profiling? | `cp-measure`, `cellprofiler-export` | all |

Several measurements can go in one run, and one can be made inside what another one found, such as the brightness of a protein in the mitochondria (`references/settings-files.md`).

## Judging outlines

An outline should hold one cell and follow its edge. The pictures show brightness on a log scale and nuclei in blue, so dim ground and dim cells can be told apart. Look for each of these in every image:

- **Cells missed, or cut into pieces.** With Cellpose, compare the width you gave with the cells and with what the runner prints. With a threshold, look at the blue nuclei: if whole cells with a nucleus have no outline, lower `SplitNucContrast`. If dim parts of cells are cut away, lower `CellGlobalPct` to 10, then 5, then 3, and go back a step when dark gaps get outlined.
- **Two cells in one outline.** With Cellpose, show it the nuclear channel. With a threshold, one of the nuclei was missed: lower `SplitNucContrast`. If both were found but not parted, lower `SplitNucSplitUm`. `--outline-channel` draws the outlines on the nuclei.
- **Specks, or outlines over empty ground.** Raise `CellSizeUm2`.
- **Outlines drawn tight around the nucleus** in a crowded field. They spoil areas and shapes, and what lies near the cell's edge isn't counted. Most often Cellpose was given too small a width (*The width of a cell* in `references/settings-files.md`), so try a larger one. A nucleus to cytoplasm ratio hardly changes with them, so don't drop them for that.
- **With a threshold, is the space between cells ground, or dim cell?** Compare it with the emptiest part of the field. If it is just as dark, it is ground, and outlines that hold it are wrong: raise `CellOffset`, raise `CellGlobalPct` toward 100, or raise `SplitDimRemoval`. If it is brighter, it may be the cells' own dim edges. Which to outline is the person's decision, so show them both.
- **Cells that change size between conditions.** The runner prints how many outlines each image has and how wide the middle one is. If they are much narrower in one condition, see whether they run along the edge you can see. If they do, the cells really are smaller, and that is a result. If they stop short of it, the outlines follow the stain and not the cell. Areas, densities and mean intensities then can't be compared between the conditions, and counts shift too. Tell the person.
- **Over time, outlines that fit the first frame and not the last**, in `outlines/frames/`. If the whole field moved, turn on `SetupDrift`. If single cells moved, see *Cells that move* in `references/time-series.md`.

## Judging what was found

Cells are drawn in yellow and what was found in magenta. A cell in which nothing was found is orange, and `outlines/Nothing found.csv` lists them all. `outlines/` has whole images. `outlines/close-ups/` has one cell of middling size from each, enlarged, with the plain image beside or above it, or a small window when cells are small. `outlines/details/` has a part of it enlarged up to eight times, and shows **the same spot after every try** on the same outlines, so compare your tries there. To see other cells, name them by the first three columns of a results table: `--do pictures --cells "Drug/image 1/3;Drug/image 1/7"`, with the run's own copy as `--experiment` and the same `--settings`, draws them into `outlines/cells/`. Look for:

- **Things you can see and it missed, or outlined that aren't there.** The measurement's page says which setting to change.
- **Noise.** Every program finds something, even in a channel that holds nothing. Shapes of one size, spread evenly over a grainy picture with nothing you recognize under them, are noise. Raise the threshold until they are gone. If nothing is left, and you see nothing there either, that is the answer, so tell the person.
- **Settings that fit one condition only.** Look at the dimmest and the brightest image of each.
- **Images taken with less light, which can seem to hold less.** Try four or five values of the threshold, each on every image. Where things stand clear of the noise the count stays level, and any value there will do. Where it keeps falling the count is an estimate: give its range, and don't call it a difference between the conditions.
- **What a flat picture can't show.** For a z stack it is one plane, and for a series a few frames. `outlines/depth/` has one cell of each stack from above, from the side and plane by plane, with every object in a color of its own. The folders that the runner names under `look at` have a picture of every cell with all its planes, or with its tracks. Splits, joins and divisions have pictures of their own in `outlines/events/`.

## Running it

```
python scripts/run_fluoromap.py --fiji <Fiji folder> --experiment <folder> --work <folder> --do look
python scripts/run_fluoromap.py --fiji <Fiji folder> --experiment <folder> --settings <folder> --work <folder> --do segment --copy
```

It checks the settings, runs Fiji out of sight, prints each step, and exits with 0 only when every step finished. Four small images take about 20 seconds, and four with 700 cells each a minute or two. Keep the settings folder outside the experiment. `log.txt` in the work folder has everything FluoroMAP said.

**Give every try its own `--work` folder, and add `--copy`** to work on a copy of the images made there: a run replaces the outlines and results that are already in the experiment. To measure a try's outlines, give that copy as `--experiment` with `--do measure`. Add `--copy` there too if you want to keep the results it already has. Copies take room, above all for z stacks, so delete the work folders of tries you have dropped.

**At the end, hand the results over.** They are in the last copy, not with the person's images. Copy its folder `_FluoroMAP Results - <experiment>` into the experiment that the run was a copy of, and FluoroMAP will find it there. If there is one already, ask first. A run without `--copy` writes there directly. If you laid the images out anew in step 1, that new folder is the experiment, so tell the person where it is: FluoroMAP finds results only beside the images they came from. Make the brief after this, so it lies with the results.

**For large stacks and long series**, settle the settings first on a small experiment, a folder with one image of each condition. A run is stopped after 30 minutes unless you give `--minutes`.

**Run one Cellpose job at a time.** Two on one graphics card can hang it.

| `--do` | |
|---|---|
| `look` | the images as they are, before any settings, also when their folder doesn't fit yet. First run `sort_images.py` (step 1) |
| `prepare` | a copy with one file for each image, when the files hold more or less than that, or don't say what their pages are (`references/preparing-files.md`) |
| `segment` | outlines only |
| `measure` | measures the outlines that are saved in the experiment |
| `all` | both |
| `pictures` | draws the outlines and finds of a finished run again, or with `--cells` only the cells you name |

| the runner prints | what it means |
|---|---|
| `ALIKE`, `SIZES`, `MICROSCOPE`, `TAKEN`, `WRITTEN` | what the image files say. A look covers one folder, so compare these lines yourself between repeated experiments |
| `CELLPOSE`, `TOOL` | whether Cellpose has a GPU here, and what is installed or would be downloaded |
| `next` | what follows now, in the steps above |
| `PROBLEM` | something is wrong and nobody else will say so. Settle it before you go on |
| `CHECK`, `CUTOFF` | a setting that may not suit these images, and why. `CUTOFF` is explained under *A crowded field* in `references/2d-puncta.md` |
| `SHOW` | the picture to judge what was found by, and to show the person for their yes |
| `JUMP` | a whole field gets dimmer or brighter from one frame to the next. Find out why |
| `ASK`, `decide` | a question for the person, and the line that stores the answer |
| `LINES`, `add` | lines to copy into `Segmentation settings.txt` as they are |
| `NAMES`, `FITS`, `DOES NOT FIT` | after `prepare`: how the new files are called, and whether FluoroMAP can take their folder (`references/folder-structure.md`) |
| `STEP`, `QUESTION` | how far FluoroMAP is, and what it asked and got as an answer from your `--do`. Nothing for you to do |
| `ANSWERED` | FluoroMAP asked something more, and the runner gave the answer FluoroMAP recommends. Look at the picture it names |
| `skipped` | an image that was left out, and why |
| `said` | FluoroMAP's own notices |
| `SIZE`, `width`, `EDGE` | how wide the outlines are, the width Cellpose was given, and outlines that may be cut off at the image's edge |
| `OBJECTS`, `MOVES`, `EVENTS` | how many things were found, over time on every frame (`outlines/Objects per frame.csv` for long series), how far they move between frames, which only object tracking needs to know, and how many splits, joins or divisions were counted |
| `results`, `outlines`, `look at` | what to read and look at |
| `PERSON` | with `--visible`: what FluoroMAP is waiting for the person to do |
| `WINDOW`, `MESSAGE`, `END` | why a step shows `stopped` |

## Traps

- **Cellpose believes the cell width you give it.** A wrong one loses or cuts up cells and FluoroMAP says nothing. Heed the runner's `width` and `PROBLEM` lines.
- **A wrong pixel size shows nowhere else.** The runner's `SIZE` line gives the middle outline in µm. Most mammalian cells in culture are 10 to 60 µm across, and nuclei 5 to 25. Outside that, ask again. A wrong z step or time between frames shows nowhere at all.
- **A misspelled segmentation setting is not reported by FluoroMAP.** It uses its default and carries on, so the outlines and numbers change and nothing says so. The runner checks for this first. Don't go around it.
- **Global intensity is stored upside down.** The window's 70 is `CellGlobalPct=30`.
- **`SplitMethod` with an unknown word means By hand**, which needs a person. `SplitMethod=Hand` runs by itself only with `Separation.Mode=auto`, which saves every outlined object whole.

## Stop and ask the person when

- the images don't lie as FluoroMAP needs them, and their names don't say for certain which condition each belongs to
- a run would download something. The runner stops and says how much. Add `--install` only with their yes
- a person must do something by hand: draw or cut outlines (`SegmentedBy=Draw ROIs`, `SplitMethod=Hand` without `Separation.Mode=auto`), pick slices (`Z.ZMethod=Multiple slices`), or confirm the spots of a FRAP analysis. When they are ready, start the run in the background with `--visible`. FluoroMAP opens on their screen and waits for them, and does everything else by itself
- images differ in channels, pixel size or bit depth, or some are clipped: whether to leave an image out is the person's decision
- outlines are still wrong after about six rounds: show the best ones and say what is wrong with them
- a run would replace a results folder you didn't make
