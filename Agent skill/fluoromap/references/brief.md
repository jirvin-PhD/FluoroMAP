# The brief

An analysis ends with a brief: a few pages the person can read in five minutes, print or send on. It has the answer, the figures they picked, an image of each condition with its outlines, the same cells enlarged with what was measured in them, how it was done and what was left out. `scripts/make_brief.py` puts it together from the finished results. You write the words.

## Do it

1. **Hand the results over first**, into the person's own experiment (*Running it* in the guide), or into the folder you laid out for them in step 1 there. `CHECK` says when they are still in a run's own copy. Have the figures picked (`app-measurement-processing.md`). The brief belongs beside the results, and says where they are.
2. **Run it without words.** `--plots` takes the folders that `run_app.py` wrote, the main figure first.

   ```
   python scripts/make_brief.py --fiji <Fiji folder> --experiment <folder> --plots "<work>/NF-kB ratio - A" --work <folder>
   ```

   It draws the pictures, prints `NUMBERS` for every condition, and writes `Brief text to edit.json` with everything filled in that the results know.
3. **Write the words** in that file, by the table below.
4. **Run it again**, the same command with `--text "<that file>"`. The brief is then in the results folder, in `_RESULTS - Brief/<its title>/`: `Brief.pdf` to read and print, `Brief.html` with the same pages, and `Pictures/` with every picture by itself, for slides.
5. **Look at `Preview.png`**, which it names, against *Is it right?* below.
6. **Show the person the brief as a draft** and ask what to change. Say the answer in two or three sentences beside it, where the brief and the results are, and what they should look at. Then change the words, the figures or the cells shown, and run step 4 again. The same title replaces the last one.

## The words

| part | what to write |
|---|---|
| `title` | the finding, in one line: `TNF moves NF-kB into the nucleus of both cell lines` |
| `question` | what the person asked, in their words |
| `answer` | two or three sentences. What changed, from what to what, and whether every image shows it |
| `approved` | who said yes, and to what, such as `you: the outlines and the spots, on pictures of all 16 images`. Leave it blank when nobody did. The brief then says so at the top |
| `how` | a list: how the cells were outlined, what was measured on which channel, and each setting you changed from its starting value, with the reason |
| `left_out` | filled in with what FluoroMAP and `leave_out.py` left out. Add the images and conditions that you or the person left out, and why |
| `to_check` | a list of what the person should look at: an image that disagrees, cells whose values stand far out, a setting the result depends on |
| `captions` | filled in for the figures of both apps. You write the ones for other `--pictures` |
| `show` | the cell shown of each condition, as `image/number`. Filled in |
| `counted` | what the rows of the table are, such as `cells` or `embryos` |
| `status` | `Draft` until the person is content, then blank |

- **Take every number from the `NUMBERS` lines.** `CHECK` names a number in the title or the answer that is in no table and is no ratio of two that are. Correct it, or say where it comes from. A dose or a time that the person told you is in no table either, and can stay. So can a number you worked out from another table, such as the time to half of the highest count, when `how` says how you got it. The names of these lines mean nothing to the person, so keep them out of the brief. A ratio of two ratios, such as one group's fold change against another's, is more than it can check: work that out once more yourself.
- **A p-value comes only from Multi-replicate analysis**, which compares repeated experiments. One experiment has none, so say that if the person expected one. The brief says why. `PROBLEM` names a p-value in your words that no test gave.
- **Say what doesn't fit.** If one image of four goes the other way, that belongs in the answer, not under `to_check`.
- Write for a biologist. A setting's name means nothing to them, so say what it does.

## What it shows

- **Which cells.** Of each condition, the image whose cells lie closest to the condition's middle, and in it the cell closest to the middle in every readout shown, and in size. The middle is the median, and for counts the mean. Nobody picked them by eye, and the brief says that. Change `show` when the person asks for another cell. The brief then says it was chosen by hand.
- **How bright.** The enlarged cells have one scale, and one brightness range for each channel, so conditions can be compared by eye. The whole images are each brightened by themselves, because they are there to judge the outlines.
- **More than six conditions**: six are shown, from the first to the last. Name the ones you want in `show`, and only those are.
- **Several readouts**: give every figure's folder to `--plots`. The same cells are shown for each measurement, with what it found.
- **Curves over time, tracks, or any other picture**: add them with `--pictures <png> ...`, and write a caption for each under its file name.
- **Over time** it shows four frames, and for FRAP the frame before the bleach, the first after it and two later ones. For a z stack it shows the plane where most was found.

## Repeated experiments

Give the figure of [Multi-replicate analysis](app-multi-replicate-analysis.md) as `--pictures "<its folder>/Plot.png"`. It comes first in the brief, with the mean of every replicate and the tests beside it, and `NUMBERS` lists them for your words.

- **All repeats in one experiment folder**: give `--plots` the figure of each repeat. Draw them 3.5 by 2.8 inches, so that each has its table beside it, and with one `y_min` and `y_max`, so that they can be compared. `show` then names the folder too: `Day 2 Ctrl/image 1/7`.
- **An experiment folder for each repeat**: make the brief in one of them, with that repeat's figure in `--plots`. The pictures are then from that repeat only, so say which one it is under `how`. If the person wants to see the others, make a brief for each.

## Is it right?

- **The pictures show what the answer says.** If the shown cells look alike and the answer says they differ, look at more cells before you hand it over (`--do pictures --cells`).
- **The outlines in the whole images hold up.** This is where the person will look first.
- **What was found is what you would point at.** Magenta around empty ground or past clear spots means the measurement needs another round.
- **The words fit the figures**: the same conditions, in the same order, by the same names.
- **`PROBLEM` lines are settled.** `was not made from the numbers that are in ... now` means that the results were measured again after the figure was drawn, or `leave_out.py` has not run since: run that and the app again.
