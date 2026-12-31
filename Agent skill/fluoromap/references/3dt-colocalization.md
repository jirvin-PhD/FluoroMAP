# Colocalization over time, with z

How two channels overlap through each cell's z stack on every frame, summed up over time, for every pair of the channels you list. Read `z-stacks.md` and `time-series.md` first.

## Block

```
Routine.1=Colocalization 3D T
Run.1=Colocalization 3D T
Colocalization3DT.Channels=1;2
Colocalization3DT.Readouts=Pearson_Correlation:1,0,0;Pearson_Correlation_above_Thresholds:1,0,0;Fraction_of_Intensity_Colocalized:1,0,0;Fraction_of_Volume_Colocalized:1,0,0;Costes_Threshold:1,0,0
Colocalization3DT.SubtractBackground=1
Colocalization3DT.Mask=
Colocalization3DT.Mask.Channel1=
Colocalization3DT.Mask.Channel2=
Colocalization3DT.Output=population
Colocalization3DT.OverTime=1,0,0,0,0,0,0,1
Colocalization3DT.ClockMode=Seconds
Colocalization3DT.FrameIntervalS=60
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | two channels or more | every pair is measured |
| `Readouts` | readouts | see below. Each is worked out on every frame |
| `SubtractBackground` | `1`, `0` | changes the fraction of intensity and nothing else |
| `Mask` | mask | the region for the second and third boxes, on every plane and frame. It must come from a 3D T measurement |
| `Mask.Channel1` | mask | one line for each channel listed. Empty is Costes' threshold. A saved mask counts the voxels inside it as above threshold |
| `Output` | `population`, `traces` | `traces` adds a file with every frame's values |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `ClockMode` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |

## Readouts

| readout | what it says |
|---|---|
| `Pearson_Correlation` | whether the two rise and fall together, from -1 to 1. Uses the whole outline and no threshold |
| `Pearson_Correlation_above_Thresholds` | the same, above both thresholds only |
| `Fraction_of_Intensity_Colocalized` | Manders' coefficient. The share of this channel's signal that lies where the other channel is present |
| `Fraction_of_Volume_Colocalized` | the same share, of volume |
| `Costes_Threshold` | the threshold found, in gray levels |

Each cell has one row for each channel, and the columns name the other one: `Fraction_of_Intensity_Colocalized_with_Channel2` on channel 1's row is channel 1's share inside channel 2. A channel's columns with itself are empty.

## Before you trust it

- **Many frames have no Costes threshold in 3D**, because haze above and below the cell is in every channel. They are left out of the summaries of the fractions. Use Pearson's correlation, or masks as thresholds.
- **Channels must line up** (`settings-files.md`, *Channels that don't line up*). Blur in z joins what is apart, and channels can focus at different depths. Compare only series from one microscope with the same settings.
- The outline doesn't move, so a cell that moves is measured only where it is.
- **The fractions are shares of light and of size, not of spots.** To count spots see *How many of the spots are shared* in `2d-colocalization.md`. The lines are the same with this kind's names: `Run.2=Puncta count 3D T - Channel1-Puncta_Mask_Channel2`, `PunctaCount3DT.C1.Readouts=Puncta_Count_3D:1,1,0` and `PunctaCount3DT.C1.Mask=_Measurement - Puncta_Channel2 3D T|Puncta_Mask_Channel2`. The formula for chance there is for flat images.
