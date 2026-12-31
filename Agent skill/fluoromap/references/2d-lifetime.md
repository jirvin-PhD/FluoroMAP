# Fluorescence lifetime, 2D

The average fluorescence lifetime of each cell in nanoseconds, from a FLIM image that was already fitted and exported as TIFF by the microscope's software. FluoroMAP does not fit decays.

**The channels and numbers below come from the person's own fit and export. Ask for them. Never guess them, and never take them from this page.**

## Block

A fit with two fixed lifetimes, exported as one channel for each component:

```
Routine.1=Fluorescence lifetime
Run.1=Fluorescence lifetime
Lifetime.Form=components
Lifetime.Channels=1;2
Lifetime.ComponentLifetimes=0.6;3.2
Lifetime.Readouts=Intensity_Weighted_Lifetime_ns:1,0,0;Fitted_Pixel_Fraction:1,0,0;Selection_Area_um2:1,0,0
Lifetime.Mask=
Lifetime.Output=population
```

For an export with a lifetime image and an intensity image, put these lines in place of the third to fifth:

```
Lifetime.Form=image
Lifetime.Channels=2;1
Lifetime.Scale=0.001
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Form` | `components`, `image` | what the export holds |
| `Channels` | two channels | components: the first and the second component. image: the lifetime image, then the intensity image |
| `Readouts` | readouts | see below |
| `Mask` | mask | the region for the second and third boxes |
| `Output` | `population`, `objects` | `objects` adds a file with a row for each object of the mask |

### components

| line | accepts | what it does |
|---|---|---|
| `ComponentLifetimes` | two numbers above 0 | the fixed lifetime of each component in ns, in the order of `Channels` |

### image

| line | accepts | what it does |
|---|---|---|
| `Scale` | above 0 | what one gray level of the lifetime image stands for, in ns. LAS X writes 0.001 |

## Readouts

| readout | what it says |
|---|---|
| `Intensity_Weighted_Lifetime_ns` | the lifetime, each pixel weighted by its photons |
| `Fitted_Pixel_Fraction` | the share of the cell the fit covered. Low means dim or badly fitted |
| `Selection_Area_um2` | how big the cell is |

## Before you trust it

- In the segmentation settings, a lifetime image needs `ChannelContent<N>=LifetimeMap` and `CheckedChannel<N>=0`. FluoroMAP can't tell it from an intensity image.
- A fit leaves the pixels it could not fit at 0, and FluoroMAP asks about images with many of them. Those zeros belong there, so add `Exclusion.zero<N>=keep` for each such channel.
- FluoroMAP stops, and says why, if either channel was flat-field corrected, if the two were moved apart by channel alignment, if z stacks were flattened by a maximum projection, or if no pixel reaches 0.1 ns at the scale given.
- No background is subtracted, on purpose.
- Lifetimes that all sit outside about 0.1 to 10 ns mean the scale or the channels are wrong. Ask again.
- Report changes as a difference in ns, not as a ratio.
