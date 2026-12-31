# The folder FluoroMAP needs

Everything FluoroMAP does rests on one layout. It reads the conditions from the folders' names and takes the images from inside them, and it looks nowhere else.

```
TNF experiment/            the experiment: the folder you give to FluoroMAP, and not one of the folders inside it
  Control/                 a folder for each condition, even when there is only one
    image 1.czi            the images, directly inside
    image 2.czi
  TNF 10 ng/
    image 1.czi
    image 2.czi
  _FluoroMAP Results - TNF experiment/      made by FluoroMAP, named after the experiment
```

`scripts/sort_images.py` checks a folder, and lays the images out in a new one when they don't fit. **Run it first, on the folder as you were given it.** It needs no Fiji, opens no image and changes nothing.

```
python scripts/sort_images.py --images <folder>
```

## The rules

| the rule | what happens otherwise |
|---|---|
| The experiment holds the conditions' folders | given a single condition's folder, FluoroMAP finds no images |
| Every image lies in a condition's folder, and not beside it | images beside the folders are passed over, and FluoroMAP says nothing |
| Images lie directly in that folder, not in folders inside it | deeper images are passed over in the same way. The one exception is a time series whose frames are separate files (`time-series.md`) |
| All images of a run are of one file type, the settings' `FileType` | files of other types are passed over |
| One file holds one image, with all its channels, slices and frames | a file of several images is left out, and a channel in a file of its own is taken for another image. See `preparing-files.md` |
| No two images of one condition have the same name before the ending | FluoroMAP stops |
| Every folder that holds images is a condition | test shots, beads and overviews are analyzed as conditions of their own. Leave them out |
| The conditions' names are what the tables and figures should say | codes such as `B02` end up in every table |
| No condition's name has `Cell` or `Selection` before a number and more words, as in `T Cell 3 days` | FluoroMAP stops. `T Cell-3 days` will do |
| One folder is one experiment | repeats on other days or animals are folders of their own, each analyzed against its own control, with the same settings |

Letters such as µ and α, spaces, commas and brackets are fine in names. The experiment's own path can't hold a `'` or a `|`. Don't take the root of a drive as the experiment, and keep its name short, because the path of every result holds it twice, and Windows can stop at 260 characters.

## When it doesn't fit

1. **Read what the check says.** `NAMES` shows how the files are called, shortened to what varies, as in `{WT, KO}_{DMSO, Drug}_{01 to 12}.tif`. Most answers are in there.
   If you or the person must see the images to say what they are, `--do look` opens them where they lie, and you sort them afterwards.
2. **Ask the person, all at once, and offer your own reading** so they only have to correct it: "I see WT and KO, each with DMSO and Drug. Are those your four conditions?" Find out:
   - **what names the condition**: a part of the file's name, a folder, or a well. For wells and codes ask for the plate map or the key
   - **what the numbers count**: fields, wells, dishes, days or animals. Fields and wells of one experiment go into one folder. Days and animals are repeats
   - **which condition is the control**, and whether the conditions fall into groups, such as two genotypes that got the same treatments
   - **what to leave out**: overviews, test shots, beads, projections. Pictures such as `.jpg` and `.png` files stay out by themselves when there are others
   - **what to call the experiment and where to put the sorted copy.** The results take its name. It needs as much room as the images

   Ask your other questions in the same message if you already have them (step 3 of the guide).
3. **Write the plan, and show it to them.** Nothing is copied yet.

   ```
   python scripts/sort_images.py --images <folder> --plan <plan.csv> --condition "(WT|KO)_(DMSO|Drug)"
   ```

   It prints how many images go into which condition and what is left out, with an `ASK` when the new names cross two things, such as two genotypes with the same treatments. The plan is a table with a row for each image: `file`, `condition` and `new name`. When no pattern fits, write the conditions into that table yourself. A blank condition leaves an image out.
4. **With their yes, lay the images out.**

   ```
   python scripts/sort_images.py --images <folder> --plan <plan.csv> --to "<new folder>"
   ```

   It copies the images, compares each copy with its file, writes `Where each image came from.csv` beside the conditions, and checks the new folder. If it is interrupted, the same command goes on where it stopped. `--link` gives each file a second name in place of a copy. That takes no room, and works on one disk only.
5. **Use the new folder as `--experiment` from here on**, and tell the person where it is, because their results will be in it. It is a copy already, so a run in it can't touch their files.

**Never move, rename, delete or change the person's own files**, even when they ask for the folder to be tidied. Lay out a copy, and let them delete the old one.

## Patterns for common layouts

`--condition` takes a regular expression. It is held against each file's path below the folder, such as `Day 1/WT_DMSO_03.tif`, and what stands in round brackets names the condition. Several brackets are joined by a space.

| the files | add | the conditions |
|---|---|---|
| `WT_DMSO_01.tif`, all in one folder | `--condition "(WT|KO)_(DMSO|Drug)"` | `WT DMSO`, `WT Drug`, `KO DMSO`, `KO Drug` |
| `Drug 10 uM_3.czi`, all in one folder | `--condition "^(.+)_\d+\."` | all that stands before the last number |
| `B02_s1.tif`, a plate's wells | `--condition "^([A-H]\d+)_" --map wells.csv` | what the map calls each well. It is a table with the columns `found` and `condition`, and wells with one name share a folder |
| `Ctrl/slide 2/image 1.tif` | `--condition "^([^/]+)/"` | the upper folder. Images with the same name get their lower folder's name in front |
| `Day 1/Ctrl/image 1.tif` | nothing: `Day 1` and `Day 2` fit, each by itself | or all in one, which takes fewer runs: `--condition "^(Day \d+)/([^/]+)/"` gives `Day 1 Ctrl` and so on. `app-measurement-processing.md` says how a figure keeps the days apart |
| `261203/veh_1.tif`, a folder for each day and the condition in the file's name | `--condition "^(\d+)/([a-z]+)_" --map days.csv` | what the map calls each pair. It finds `261203 veh`, which can become `Dec 3 Vehicle` |
| `Drug_2/image.tif`, a folder for each image | `--condition "^(.+)_\d+/"` | all that stands before the number. Images with the same name get their folder's name in front |
| all images show one condition | `--one "Control"` | `Control` |
| each image is a question of its own, such as one embryo | `--condition "([^/]+)\.[^.]+$"` | one for each image, by its name. Tables and figures tell folders apart, and not the images in them |
| overviews among the images | also `--leave-out "overview"` | |

## Files that hold more or less than one image

Join or cut them up first, with `--do prepare` (`preparing-files.md`). Then check and sort what it made, with `--link`, so the images don't take their room twice.
