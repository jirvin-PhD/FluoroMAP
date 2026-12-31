# Colocalization, z stacks

How two channels overlap through each cell's z stack, for every pair of the channels you list. Each channel's threshold is found by Costes' method, or is a saved 3D mask.

**For two kinds of spots or structures**, save each one's mask first (`3d-puncta.md`, `3d-other-structure.md`), then use the masks as the thresholds here. Read `z-stacks.md` first.

## Block

```
Routine.1=Colocalization 3D
Run.1=Colocalization 3D
Colocalization3D.Channels=1;2
Colocalization3D.Readouts=Selection_Volume_um3_3D:1,0,0;Pearson_Correlation:1,0,0;Pearson_Correlation_above_Thresholds:1,0,0;Fraction_of_Intensity_Colocalized:1,0,0;Fraction_of_Volume_Colocalized:1,0,0;Costes_Threshold:1,0,0
Colocalization3D.SubtractBackground=1
Colocalization3D.Mask=
Colocalization3D.Mask.Channel1=
Colocalization3D.Mask.Channel2=
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | two channels or more | every pair is measured |
| `Readouts` | readouts | see below |
| `SubtractBackground` | `1`, `0` | changes the fraction of intensity and nothing else |
| `Mask` | mask | the region for the second and third boxes, plane by plane. It must come from a z stack measurement |
| `Mask.Channel1` | mask | one line for each channel listed. Empty is Costes' threshold. A saved mask counts the voxels inside it as above threshold |

## Readouts

| readout | what it says |
|---|---|
| `Selection_Volume_um3_3D` | the outline's area times the stack's depth, not the cell's own volume |
| `Pearson_Correlation` | whether the two rise and fall together, from -1 to 1. Uses the whole outline and no threshold |
| `Pearson_Correlation_above_Thresholds` | the same, above both thresholds only |
| `Fraction_of_Intensity_Colocalized` | Manders' coefficient. The share of this channel's signal that lies where the other channel is present |
| `Fraction_of_Volume_Colocalized` | the same share, of volume |
| `Costes_Threshold` | the threshold found, in gray levels |

Each cell has one row for each channel, and the columns name the other one: `Fraction_of_Intensity_Colocalized_with_Channel2` on channel 1's row is channel 1's share inside channel 2. A channel's columns with itself are empty.

## Before you trust it

- **Many cells have no Costes threshold in 3D**, because haze above and below the cell is in every channel. In one set of eight confocal cells it was half of the pairs. Their fractions are empty. Use Pearson's correlation, or masks as thresholds.
- **Blur in z joins what is apart.** Two structures a few hundred nanometers apart in z look as if they overlap. Use confocal or deconvolved stacks, and compare only stacks from one microscope with the same settings.
- **Channels must line up.** FluoroMAP can align them in x and y (`settings-files.md`, *Channels that don't line up*), not in z, where channels can focus at different depths.
- Two channels that both fade above and below the cell correlate there too.
- **The fractions are shares of light and of size, not of spots.** To count spots see *How many of the spots are shared* in `2d-colocalization.md`. The lines are the same with this kind's names: `Run.2=Puncta count 3D - Channel1-Puncta_Mask_Channel2`, `PunctaCount3D.C1.Readouts=Puncta_Count_3D:1,1,0` and `PunctaCount3D.C1.Mask=_Measurement - Puncta_Channel2 3D|Puncta_Mask_Channel2`. The formula for chance there is for flat images.
