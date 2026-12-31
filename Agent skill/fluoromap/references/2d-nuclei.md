# Nuclei, 2D

Finds the nucleus inside each whole-cell outline. Measures its size and shape, and on any channel the brightness of nucleus and cytoplasm and the ratio between them.

**Use it for** translocation into or out of the nucleus, and nuclear size and shape. **Use another page for** a selection that holds many cells (`2d-many-nuclei.md`). It stops if the outlines are nuclei: measure those with `2d-outline-shape.md` and `2d-intensity.md`.

## Block

```
Routine.1=Nuclear morphology
Run.1=Nuclear morphology
NuclearMorphology.NuclearChannel=2
NuclearMorphology.Readouts=Nucleus_Area_um2:1,0,0;Nucleus_Object_Count:1,0,0;Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio:1,0,0;Selection_Mean_Intensity:1,0,0
NuclearMorphology.Channels=1
NuclearMorphology.SubtractFieldBackground=1
NuclearMorphology.MasksOnly=0
NuclearMorphology.Mask=
NuclearMorphology.LocalIntensityPercent=8
NuclearMorphology.EdgeSmoothingPx=4
NuclearMorphology.SplitUm=0
NuclearMorphology.SmallestNucleusUm2=20
```

For nuclei under about 20 pixels wide write `EdgeSmoothingPx=2`.

For the Automatic threshold, put these three lines in place of the last four:

```
NuclearMorphology.Thresholding=Otsu
NuclearMorphology.SizeCutoffUm2=30
NuclearMorphology.SmoothingPx=2
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `NuclearChannel` | channel | the nuclear stain |
| `Readouts` | readouts | see below |
| `Channels` | channels or empty | what the brightness readouts are measured on. Needed as soon as one of them is listed |
| `SubtractFieldBackground` | `1`, `0` | takes the field background off every mean. Without it, ratios are pulled toward 1 |
| `MasksOnly` | `0`, `1` | 1 saves the nuclei as masks and measures nothing |
| `Mask` | mask | the region for the second and third boxes |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

### Local, the default

Start with this one. It suits dim nuclei, touching nuclei, and stains some cells may lack.

| line | accepts | what it does |
|---|---|---|
| `LocalIntensityPercent` | 0 to 100 | how far a pixel must stand above its surroundings, as a percent of the nucleus's own brightness. Usually 4 to 30. Raise it for a tighter outline, lower it for a looser one or a dim nucleus |
| `EdgeSmoothingPx` | 0 or more | smooths the edge. Start at 2 when nuclei are under about 20 pixels wide, because 4 smooths small ones away |
| `SplitUm` | 0 or more | parts touching nuclei at a neck. 0 is off, and a lower value above 0 splits more. Leave it off for lobed nuclei |
| `SmallestNucleusUm2` | 0 or more | smaller objects are dropped |

### Automatic

The other way, for one bright nucleus in a darker cell. It finds something in nearly every cell, even one with no nuclear stain.

| line | accepts | what it does |
|---|---|---|
| `Thresholding` | `Otsu` | always this |
| `SizeCutoffUm2` | 0 or more | smaller objects are dropped |
| `SmoothingPx` | 0 or more | smooths the edge |

## Readouts

| readout | what it says |
|---|---|
| `Nucleus_Area_um2`, `Nucleus_Perimeter_um`, `Nucleus_Major_Axis_um`, `Nucleus_Minor_Axis_um`, `Nucleus_Feret_Diameter_um`, `Nucleus_Min_Feret_Diameter_um` | size |
| `Nucleus_Aspect_Ratio`, `Nucleus_Form_Factor`, `Nucleus_Roundness`, `Nucleus_Solidity` | shape, as in `2d-outline-shape.md` |
| `Nucleus_Object_Count` | nuclear objects found in the cell. Only the largest is measured. Always keep it |
| `Selection_Area_um2` | area of the cell, and of the cytoplasm |
| `Nucleus_Area_Fraction` | the share of the cell each takes up |
| `Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio` | brightness. Above 1 when the nucleus is brighter |
| `Selection_Mean_Intensity`, `Selection_Integrated_Density` | brightness. Average and total of the cell, the nucleus and the cytoplasm |
| `Nucleus_Integrated_Density_Fraction` | brightness. The share of the cell's signal each holds |
| `Nucleus_to_Selection_Mean_Intensity_Ratio` | brightness. Each one's average over the cell's |

A readout named for one region also writes the others in its line: `Selection_Mean_Intensity` gives three columns.

## Is it right?

Look at the magenta nuclei in the pictures.

- **Smaller than the stain:** lower `LocalIntensityPercent`, or try Automatic. **Larger, with a halo:** raise `LocalIntensityPercent`.
- **Two nuclei in one shape:** set `SplitUm`, starting at 0.5 and going down. Too low cuts single nuclei in half.
- **Many cells with a count of 2 or more:** fragments come in (raise `SmallestNucleusUm2`, or `LocalIntensityPercent`), a neighbor's nucleus is inside the outline, or the cells have two nuclei.
- **Cells skipped:** no nucleus was found. The threshold or the smallest size is too high, small nuclei were smoothed away (of 8,977 cells with nuclei 10 to 13 pixels wide, 140 were skipped at an `EdgeSmoothingPx` of 4 and 44 at 2), or the cell has no nucleus.

A dim cytoplasm makes the ratio very large, or `NaN`, because it is divided by almost nothing. Compare the ratio's median as well as its mean, and look at `Cytoplasm_Mean_Intensity` beside it.

**A ratio near 0** can be a nucleus without the protein in an outline that holds a strip of a neighbor's cytoplasm. A threshold makes these in crowded fields. Count the cells whose `Nucleus_Mean_Intensity` is near 0, and give the result with and without them.

**When the protein moves into the nucleus the cytoplasm dims**, and outlines found on that channel with a threshold can shrink toward the nucleus in just those cells. On one sheet they were 10 to 14% smaller than Cellpose's in treated cells and no smaller in the control. Compare the outlines between conditions.

**With an activity reporter that moves**, such as one for ERK or Akt, ask the person which direction means active. A ratio of 1 is not the line between on and off: compare with the control. Only a sample known to be off shows what off looks like.

**The nuclear stain can shine into the protein's channel** and raise the ratio in every condition alike. A sample with the nuclear stain alone shows it.

If images were stretched to full brightness one by one, the ratio still holds with the field background taken off, apart from clipped pixels. The mean intensities don't.
