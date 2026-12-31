# Colocalization over time

How two channels overlap in each cell on every frame, summed up over time, for every pair of the channels you list. Read `time-series.md` first.

## Block

```
Routine.1=Colocalization T
Run.1=Colocalization T
ColocalizationT.Channels=1;2
ColocalizationT.Readouts=Pearson_Correlation:1,0,0;Pearson_Correlation_above_Thresholds:1,0,0;Fraction_of_Intensity_Colocalized:1,0,0;Fraction_of_Area_Colocalized:1,0,0;Costes_Threshold:1,0,0
ColocalizationT.SubtractFieldBackground=1
ColocalizationT.Mask=
ColocalizationT.Mask.Channel1=
ColocalizationT.Mask.Channel2=
ColocalizationT.Output=population
ColocalizationT.OverTime=1,0,0,0,0,0,0,1
ColocalizationT.ClockMode=Seconds
ColocalizationT.FrameIntervalS=60
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | two channels or more | every pair is measured |
| `Readouts` | readouts | see below. Each is worked out on every frame |
| `SubtractFieldBackground` | `1`, `0` | changes the fraction of intensity and nothing else |
| `Mask` | mask | the region for the second and third boxes, followed frame by frame |
| `Mask.Channel1` | mask | one line for each channel listed. Empty is Costes' threshold. A saved mask counts the pixels inside it as above threshold |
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
| `Fraction_of_Area_Colocalized` | the same share, of area |
| `Costes_Threshold` | the threshold found, in gray levels |

Each cell has one row for each channel, and the columns name the other one: `Fraction_of_Intensity_Colocalized_with_Channel2` on channel 1's row is channel 1's share inside channel 2. A channel's columns with itself are empty.

## Before you trust it

- **Some frames have no Costes threshold.** They are left out of the summaries, so the fractions can rest on fewer frames than Pearson's correlation does. FluoroMAP says how many.
- Fading doesn't change a correlation or a fraction, but the Costes threshold falls with it.
- **Channels must line up** (`settings-files.md`, *Channels that don't line up*). Channels taken one after the other also see a moving structure in two places, which no alignment undoes. Ask how they were taken before you read a low overlap as real.
- **The fractions are shares of light and of size, not of spots.** To count spots see *How many of the spots are shared* in `2d-colocalization.md`. The lines are the same with this kind's names: `Run.2=Puncta count T - Channel1-Puncta_Mask_Channel2`, `PunctaCountT.C1.Readouts=Puncta_Count:1,1,0` and `PunctaCountT.C1.Mask=_Measurement - Puncta_Channel2 T|Puncta_Mask_Channel2`.
