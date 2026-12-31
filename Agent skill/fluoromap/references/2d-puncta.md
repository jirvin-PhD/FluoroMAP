# Puncta, 2D

Counts bright spots in each cell, such as foci, vesicles, granules and lysosomes, and measures how much area they cover. One block counts one channel. For a second channel add a second block with its own number. **For the share of one channel's spots that lie on the other's**, see `2d-colocalization.md`.

**Use another page for** a few large structures (`2d-other-structure.md`), or for a signal that only becomes uneven without separate spots (`2d-dispersion.md`).

**With no stain for the whole cell**, outline the cells on the spots' own channel. Its faint light from the rest of the cell is usually enough for Cellpose (`CellMaskChannel` in `settings-files.md`).

## Block

For channel 2, change `Channel1` to `Channel2` and `C1` to `C2` throughout.

```
Routine.1=Puncta count - Channel1
Run.1=Puncta count - Channel1
PunctaCount.C1.FoundBy=Thresholding settings
PunctaCount.C1.BgRadiusUm=0.5
PunctaCount.C1.PreBlurUm=0.1
PunctaCount.C1.LocalIntensity=3
PunctaCount.C1.BrightnessCutoff=8
PunctaCount.C1.MinUm2=0.03
PunctaCount.C1.MaxUm2=100
PunctaCount.C1.Watershed=1
PunctaCount.C1.Readouts=Puncta_Count:1,0,0;Puncta_Density_per_um2:1,0,0;Selection_Area_um2:1,0,0;Mean_Puncta_Area_um2:1,0,0
PunctaCount.C1.Mask=
PunctaCount.C1.MasksOnly=0
PunctaCount.C1.Output=population
PunctaCount.C1.SubtractFieldBackground=1
```

## Where to start

The block suits fine pixels. In coarser ones a spot is only a few pixels wide and needs other values:

| one pixel | `BgRadiusUm` | `PreBlurUm` | `LocalIntensity` | `BrightnessCutoff` | `MinUm2` | from |
|---|---|---|---|---|---|---|
| about 0.09 µm | 0.5 | 0.1 | 3 | 8 | 0.03 | the block |
| about 0.33 µm | 1 | 0.2 | 12 | 8 | 0.4 | the example `Puncta over time` |
| about 0.65 µm | 0.75 to 2 | 0.25 to 0.3 | 1.3 to 4 | 5 to 8 | 1.2 to 1.7 | the example `2D puncta`, which has the lower `LocalIntensity`, and another set |

Take the row closest to your images as a first try. How far spots stand out differs from stain to stain, so the pictures decide. For `BgRadiusUm`, count the pixels across a small spot in `outlines/details/`. The words above each picture say how many pixels it is wide, and how many microns.

## Settings

| line | accepts | what it does |
|---|---|---|
| `FoundBy` | `Thresholding settings`, `Smart settings` | a note of how a person chose the settings. It changes nothing |
| `BgRadiusUm` | above 0 | size of the neighborhood a spot is compared with, in microns. Start at 0.75 to 1.5 times the diameter of the smallest spot. Too large marks bright rims and folds. Under one pixel it is raised to one pixel, and the records still show the smaller number |
| `PreBlurUm` | 0 or more | blur against noise before the search, in microns. Usually 0.05 to 0.3 |
| `LocalIntensity` | 0 or more | how far above its neighborhood a spot must be, in noise widths. Usually 1 to 12. Noise is read inside each cell, so a cell full of spots raises its own bar |
| `BrightnessCutoff` | 0 or more | how far above the field's background the brightest pixel of a spot must be, in background widths. 0 is off. **This is what gives 0 in a cell with no spots** |
| `MinUm2` | 0 or more | smaller objects are dropped, in µm². Set it to about 4 pixels' area: 0.03 at 0.086 µm a pixel, 1.7 at 0.65 µm |
| `MaxUm2` | above 0 | larger objects are dropped |
| `Watershed` | `1`, `0` | 1 parts touching spots |
| `Readouts` | readouts | see below |
| `Mask` | mask | the region for the second and third boxes |
| `MasksOnly` | `0`, `1` | 1 saves the spots as masks and measures nothing |
| `Output` | `population`, `objects` | `objects` adds a file with a row for each spot: its center in µm from the left and top of the cell's own picture, its area and its brightness. With a mask, `Part` says `In mask`, `Outside mask`, or `Both` for a spot that the mask's edge crosses |
| `SubtractFieldBackground` | `1`, `0` | takes the field background off `Mean_Puncta_Intensity` and nothing else |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

| readout | what it says |
|---|---|
| `Puncta_Count` | how many. The main readout |
| `Puncta_Density_per_um2` | the count over the cell's area |
| `Selection_Area_um2` | how big the cell is. Always keep it |
| `Mean_Puncta_Area_um2`, `Total_Puncta_Area_um2`, `Puncta_Area_Fraction` | size and cover. A brighter spot is outlined larger, so compare these only where brightness is similar |
| `Mean_Puncta_Intensity` | how bright the spots are |

## Is it right?

Look at the magenta spots in the pictures, in every condition. Start with `outlines/To approve - Puncta_Mask_Channel1.png`, which has the same part of a few images as it is and marked. **Would you have pointed at each of these in the plain picture?** Show it to the person too, because the count is only as good as their yes.

- **Specks counted in cells with no spots:** raise `MinUm2` if they are smaller than the real spots, or else `BrightnessCutoff`, then `LocalIntensity`. A cutoff of about 8 suited one widefield microscope and about 25 one confocal, so expect to change it.
- **The cell's own edge, the bright rim around a nucleus, or a fold, counted as spots:** lower `BgRadiusUm`, or raise `LocalIntensity` in small steps. On two sets 5 in place of 3 cleared them, and on one of those 8 lost faint spots. `BrightnessCutoff` can't tell a rim from a spot.
- **Clear spots missed:** lower `LocalIntensity`. If they are dim, lower `BrightnessCutoff`.
- **Clusters counted as one:** keep `Watershed=1` and lower `BgRadiusUm`.
- Check a condition that should have no spots. Its count should be near 0.

The background is read outside every outline. On a field with no empty ground it is too high and spots are lost, and on images already background-subtracted (3 or below) the cutoff is not applied, which FluoroMAP says at the end. `_FluoroMAP Documentation/Diagnostics/Field background.csv` shows it for each image.

### A crowded field

`BrightnessCutoff` counts in widths of the field's background, which is read outside every outline. Where the cells leave little empty ground, that width is read off dim cells and comes out several times too wide. The cutoff then asks for far more in that image than in the others, its spots are dropped, and FluoroMAP says nothing. In one set of twelve images the width ran from 3 to 19 gray levels, and the image with 19 had 2 spots with a cutoff of 8 and 31 without.

The runner's `CUTOFF` line has what the cutoff asks for in the easiest and the hardest image, in gray levels. **When it says that this is no longer one rule for all images, use `BrightnessCutoff=0` for every image**, and keep specks out with `LocalIntensity` and `MinUm2` instead. This is yours to settle. Then show the person the spots, which they can judge. If specks stay that these two can't remove without losing real spots, go back to the cutoff, and write in the brief that it drops more spots in the crowded images.
