# Files that hold more or less than one image

FluoroMAP takes **one image from each file, with all its channels, slices and frames in it**. It leaves out a file that holds several images, and it can't put channels together that are files of their own. `--do prepare` makes a new experiment that fits, in the work folder. The person's files stay as they are.

```
python scripts/run_fluoromap.py --fiji <Fiji folder> --experiment <folder> --work <folder> --do prepare
```

It gives the path of the new experiment and checks its folders. When it says `FITS`, use that path as `--experiment` from then on, and start again with `--do look`. `Where each image came from.csv` in it names the files behind each image.

| the files | add | what it does |
|---|---|---|
| one file holds several images: a `.lif`, or a `.czi` or `.nd2` with scenes or positions | nothing | makes one file of each image |
| each channel is a file, such as `well A1_w1.tif`, `well A1_w2.tif` | `--channels "_w(\d)"` | puts the channels of each image into one file |
| each slice is a file | `--planes "_z(\d+)"` | puts the slices of each stack into one file |
| each frame is a file | `--frames "_t(\d+)"` | puts the frames of each series into one file |
| the file's pages are read as something they aren't, such as two stains as two time points | `--pages channels` | makes copies that say what the pages are |
| every frame of a series is to be measured by itself | `--each-frame` | makes a file of every frame. When to do this: *Cells that move* in `time-series.md` |

## Joining files

The text in quotes is a regular expression for the part of the file name that counts, with **one pair of round brackets around the number or word**. Files whose names are the same without that part become one image. Give several at once when names count several things: `--channels "_w(\d)" --planes "_z(\d+)"`. Words work too, `--channels "_(DAPI|GFP)"`, and the channels then come in the order you wrote them.

- The run prints which channel is which, as in `joining 3 channels: channel 1 = 1, channel 2 = 2`. Check it against what the person said.
- An image that lacks a file is left out, with a `PROBLEM` line that names what is missing.
- Files that don't match the pattern are copied as they are. Pictures such as `.jpg` and `.png` files stay behind when there are others.
- Where each image has a folder for its files, such as `Ctrl/cell 1/t01.tif`, it comes out as one file in the folder above: `Ctrl/cell 1.tif`.
- **What separate files can't know** is the distance between slices and the time between frames. Ask the person, and give them as `ZStepOverrideUm` (`z-stacks.md`) and `FrameIntervalOverride` (`time-series.md`).

## Pages that are read as something else

A TIFF that wasn't saved by Fiji or a microscope often doesn't say what its pages are, and FluoroMAP then takes them for time points. Fiji itself writes `slices` for channels that were stacked by hand. The first look asks about it (`ASK what the ... pages`), and `images/frames/` or `images/planes/` shows the pages side by side. Two pages that show different stains are channels.

- `--pages channels`, `--pages slices` or `--pages frames` when all pages are one of these.
- **Several at once: the one that changes from page to page comes first**, and one of them can go without its number. `--pages "2 channels, slices"` is for both channels of a slice and then the next slice, `--pages "slices, 2 channels"` for all slices of one channel and then those of the next.
- Channels that the file does state stay. `--pages slices` turns 2 channels with 20 time points into 2 channels with 20 slices.
- It works on every file of the experiment that has more than one page, and together with `--channels`, `--planes`, `--frames` and `--each-frame`.
- The `PAGES` line says what the copies hold. Look at them again with `--do look`.

## Cutting up files

The `CUT` line names every image by the name it has in the file. Pixels, pixel size, exposure times and what the file says about the microscope are carried over.

**Then see whether the images are sorted into conditions.** The run checks the new folder and ends with `FITS` or `DOES NOT FIT yet`. A file that lay in the experiment folder itself gets a folder of its own name, and that is rarely a condition. Ask the person which image belongs to which one, by those names, and lay them out with `scripts/sort_images.py` (`folder-structure.md`). `--link` saves the room of a second copy.

**A file with images of different kinds**, such as an overview at low power beside the real images, gives a `CUT` line for each kind. Leave out the ones that don't belong, and tell the person which.
