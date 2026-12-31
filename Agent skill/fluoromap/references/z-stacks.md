# Z stacks

Read this before any `3d-` page. It says when a stack is worth measuring in 3D, what to write in the segmentation settings, and what every 3D measurement has in common.

## 2D or 3D

A z stack can be measured two ways. **2D** flattens it to one image first and is what the `2d-` pages measure. **3D** measures every plane.

| measure in 2D | measure in 3D |
|---|---|
| widefield stacks that were not deconvolved: the blur fills the planes, and 3D measures the blur | confocal, spinning disk, light sheet, or deconvolved stacks |
| the total brightness of a cell, in any stack | colocalization, because two things at different depths look as if they overlap once they are flattened |
| cells in a flat layer | thick samples: organoids, embryos, tissue |
| fewer than about 5 planes | counts and volumes of things that lie over one another, such as foci in a nucleus or mitochondria around it |

The `MICROSCOPE` line of `--do look` gives what the file says about how the stack was taken. Without one, ask the person.

## In the segmentation settings

The outlines are always drawn on a flat image, whichever way you measure. These lines say how it is made and whether the planes are kept.

| line | accepts | what it does |
|---|---|---|
| `SaveZStacks` | `On`, `Off` | **`On` for every 3D measurement.** Keeps each cell's planes. They take space: 36 cells of 1 megapixel and 47 planes took 2 GB |
| `Z.ZMethod` | the names below | how a stack becomes one image |
| `Z.Microscope` | `Confocal`, `Widefield`, `NA` | needed by the two methods that use the sharpest slices. `NA` for the others |
| `Z.FocusChannel` | channel | the channel that the sharpest slice is found on. Use the whole-cell stain |
| `Z.FocusMode` | `Automatically detect most in-focus slice` | always this. The other choice, `Manually select most in-focus slice`, needs a person |
| `Z.AutoFocus` | `1` | the same choice again as a number. 0 means by hand |
| `ZStepOverrideUm` | 0 or more | the distance between planes in µm, for files that hold none. **Ask the person.** 0 uses the files' own |

| `Z.ZMethod` | the flat image | use it |
|---|---|---|
| `Max projection (all slices)` | the brightest value of every plane | to find outlines, spots and thin things. The usual choice |
| `Mean projection` | the average of the slices around the sharpest one | for brightness in 2D |
| `Max projection (set slice number)` | the brightest value of the slices around the sharpest one | when far planes hold debris |
| `Single slice` | the sharpest plane | for a lifetime image, and for 2D colocalization of a stack |

`Multiple slices` always needs a person. A maximum projection makes things look brighter and closer together, so don't measure brightness or colocalization in 2D on one.

`--do look` prints how many slices each file has. Its pictures show the stack flattened to the brightest value of every plane, and `images/planes/` has some of the planes side by side. **A file without a z step** is measured in 2D as usual, but no 3D measurement can read it.

## What every 3D measurement has in common

- **The outline goes straight through all the planes.** Each cell is a column, so planes above and below it are inside. Selection volume is the outline's area times the depth of the stack, not the cell's volume. Empty planes lower means and fractions.
- **So compare only stacks with the same number of planes, the same z step and the same exposure.** If they differ, say so and use readouts that don't depend on it: counts, sizes of single objects, ratios, Pearson's R.
- **Depth is blurred about three times as much as width**, and nothing corrects this. Small objects come out about three times too large. Their volumes can be compared with one another, not with the literature.
- **An object can be cut off at the first or last plane.** `QC_Touches_Stack_End_3D` marks cells where one is. When most cells have it, the stack was too short: tell the person. `StackEndBlank=1` leaves the size of such an object empty. The object still counts, and its brightness is still measured.
- **`SubtractBackground`** takes off the stack's own field background, one value for all planes. It isn't the 2D value. Results made with and without it can't be compared.
- Column names end in `_3D`. The rows carry the same condition, cell and image as the 2D results, so the two tables join.

## Masks

As in `settings-files.md`, but a 3D measurement takes only a mask that a 3D measurement saved. The folder names end in ` 3D`:

```
Intensity3D.Mask=_Measurement - Mitochondria 3D|Mitochondrial_Mask
```

## Is it right?

The pictures in `outlines/` and `outlines/close-ups/` show **one plane**, the one that holds most of what was found. The `OBJECTS` line says which. An object that is only on other planes is missing there, so don't take it for missed.

**`outlines/depth/` shows the depth.** It has one cell of middling size from each image, or the one large outline, seen from above and from the side, and up to 16 of its planes on a second picture. Every object has a color of its own:

- **Two things in one color were taken for one.** Things that lie over one another can be told apart only from the side.
- **One thing in two colors was cut in two.**
- **Objects on planes where you see nothing** are noise.

To see other cells this way, name them with `--cells`. When numbers are written, Puncta count and Mitochondrial morphology also save a picture of every cell with its planes, in `Diagnostics/Puncta count 3D review` and `Diagnostics/Mito morphology 3D review` of the measurement's folder. Look at those before you report.
