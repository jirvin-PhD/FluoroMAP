# Colocalization, 2D

How two channels overlap inside each cell, for every pair of the channels you list. Each channel's threshold is found by Costes' method, so there is nothing to tune.

**Use it for** whether two proteins sit in the same places. **For two kinds of spots or structures**, first save each one's mask (`2d-puncta.md`, `2d-other-structure.md`), then use the masks as the thresholds here. To count the spots that carry both, see *How many of the spots are shared* below.

## Block

```
Routine.1=Colocalization
Run.1=Colocalization
Colocalization.Channels=1;2
Colocalization.Readouts=Selection_Area_um2:1,0,0;Pearson_Correlation:1,0,0;Pearson_Correlation_above_Thresholds:1,0,0;Fraction_of_Intensity_Colocalized:1,0,0;Fraction_of_Area_Colocalized:1,0,0;Costes_Threshold:1,0,0
Colocalization.SubtractFieldBackground=1
Colocalization.Mask=
Colocalization.Mask.Channel1=
Colocalization.Mask.Channel2=
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | two channels or more | every pair is measured |
| `Readouts` | readouts | see below |
| `SubtractFieldBackground` | `1`, `0` | changes the fraction of intensity and nothing else |
| `Mask` | mask | the region for the second and third boxes. For the cytoplasm, use `Nuclear_Mask` and the third box |
| `Mask.Channel1` | mask | one line for each channel listed. Empty is Costes' threshold. A saved mask counts the pixels inside it as above threshold |

Two channels can't use the same mask, and the region's mask can't also be a threshold. With spots saved on both channels, the lines become:

```
Routine.3=Colocalization
Run.3=Colocalization-Puncta_Mask_Channel1-Puncta_Mask_Channel2
Colocalization.Mask.Channel1=_Measurement - Puncta_Channel1|Puncta_Mask_Channel1
Colocalization.Mask.Channel2=_Measurement - Puncta_Channel2|Puncta_Mask_Channel2
```

The two puncta blocks go in the same file as `Routine.1` and `Routine.2`. `Costes_Threshold` is then empty.

## Readouts

| readout | what it says |
|---|---|
| `Selection_Area_um2` | how big the cell is |
| `Pearson_Correlation` | whether the two rise and fall together, from -1 to 1. Uses every pixel in the cell and no threshold |
| `Pearson_Correlation_above_Thresholds` | the same, over pixels above both thresholds |
| `Fraction_of_Intensity_Colocalized` | Manders' coefficient. The share of this channel's signal that lies where the other channel is present |
| `Fraction_of_Area_Colocalized` | the same share, of area |
| `Costes_Threshold` | the threshold found, in gray levels |

Each cell has one row for each channel, and each column names the other channel: `Fraction_of_Intensity_Colocalized_with_Channel2` on channel 1's row is channel 1's share inside channel 2. A channel's columns with itself are empty.

## How many of the spots are shared

The fractions above are shares of light and of area, not of spots. **Ask the person which they mean**, whether they want a share or a number, and of which of the two proteins.

To count spots, use channel 2's as the mask of channel 1's count. Both blocks of `2d-puncta.md` go in the file, and these lines of channel 1's change:

```
Run.2=Puncta count - Channel1-Puncta_Mask_Channel2
PunctaCount.C1.Readouts=Puncta_Count:1,1,0;Mean_Puncta_Area_um2:1,0,0;Puncta_Density_per_um2:1,0,0
PunctaCount.C1.Mask=_Measurement - Puncta_Channel2|Puncta_Mask_Channel2
```

`Puncta_Count_in_Puncta_Mask_Channel2` over `Puncta_Count` is the share of channel 1's spots that touch one of channel 2's. For channel 2's share change its lines the same way. That run needs both masks saved already, so measure on the copy of the `MasksOnly=1` run in which you settled the spots.

**Then take chance off.** One shared pixel is enough to touch, so spots that lie side by side by accident count as well, and the denser they are the more. About c = 1 - exp(-d (√a1 + √a2)²) of them do, where a1 and a2 are the two `Mean_Puncta_Area_um2` and d is the other channel's `Puncta_Density_per_um2`. The share beyond chance is (share - c) / (1 - c). Work it out for each cell in a table of your own, and say so in the report. On simulated cells with about 70 spots of each kind:

| truly shared | touching | beyond chance | `Fraction_of_Intensity_Colocalized`, both masks as thresholds |
|---|---|---|---|
| 30% | 41% | 31% | 30% |
| 65% | 69% | 64% | 59% |

A higher `LocalIntensity` left the share beyond chance as it was and lowered the fraction to 28% and 56%. Where spots crowd in one part of the cell, chance is higher than the formula says.

## Before you trust it

- **Channels must line up.** A shift of a pixel or two lowers every value. If the images come from a microscope with a filter turret, ask whether the channels were aligned. If they weren't, FluoroMAP can do it: *Channels that don't line up* in `settings-files.md`.
- **Some cells have no Costes threshold**, and their fractions are empty. FluoroMAP says how many. If it is many, use Pearson's correlation, or masks as thresholds.
- Bleed-through from one channel into the other looks like colocalization. Ask for single-stained controls.
- Outlines that hold empty ground push a low Pearson's correlation up. On two example cells, outlines 80 pixels too wide took 0.08 to 0.11 and 0.12 to 0.16.
