# Dispersion, z stacks

How evenly a signal is spread through each cell's z stack, however bright it is. Nothing is thresholded.

**Use it for** a signal that clumps or spreads out without separate spots. **For separate spots** use `3d-puncta.md`. Read `z-stacks.md` first.

## Block

```
Routine.1=Dispersion 3D
Run.1=Dispersion 3D
Dispersion3D.Channels=1
Dispersion3D.SubtractBackground=1
Dispersion3D.Readouts=Intensity_Gini_Coefficient_3D:1,0,0;Intensity_Coefficient_of_Variation_3D:1,0,0;Half_Signal_Volume_Fraction_3D:1,0,0;Selection_Volume_um3_3D:1,0,0
Dispersion3D.Mask=
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | channels | the channels to measure. One row for each cell and channel |
| `SubtractBackground` | `1`, `0` | takes the z stack's own field background off every voxel, which all three statistics depend on |
| `Readouts` | readouts | see below |
| `Mask` | mask | the region for the second and third boxes, plane by plane. It must come from a z stack measurement |

## Readouts

| readout | what it says |
|---|---|
| `Intensity_Gini_Coefficient_3D` | how unevenly the signal is shared out. 0 is even, near 1 is all in a few spots. Brightness doesn't change it |
| `Intensity_Coefficient_of_Variation_3D` | spread over mean. No upper limit, and a few very bright spots raise it more than Gini |
| `Half_Signal_Volume_Fraction_3D` | the share of the cell that holds half the signal. 0.5 is even, 0.05 is very clumped |
| `Selection_Volume_um3_3D` | the outline's area times the stack's depth, not the cell's own volume |

## Before you trust it

- **Empty planes make a stack look more clumped.** Compare only stacks with the same number of planes and step, and never with a 2D run. On one confocal set the Gini coefficient was about 0.6 to 0.8.
- A cell that became much smaller has a lower Gini by itself. Look at the volume beside it.
- Blur in z smears small spots, so use confocal or deconvolved stacks.
