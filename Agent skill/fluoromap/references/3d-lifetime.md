# Fluorescence lifetime, z stacks

The average fluorescence lifetime of each cell in nanoseconds through its z stack, from a FLIM image that was already fitted and exported as TIFF by the microscope's software. FluoroMAP does not fit decays. Read `z-stacks.md` first.

**The channels and numbers below come from the person's own fit and export. Ask for them. Never guess them, and never take them from this page.**

## Block

```
Routine.1=Fluorescence lifetime 3D
Run.1=Fluorescence lifetime 3D
Lifetime3D.Form=components
Lifetime3D.Channels=1;2
Lifetime3D.ComponentLifetimes=0.6;3.2
Lifetime3D.Readouts=Intensity_Weighted_Lifetime_ns_3D:1,0,0;Fitted_Voxel_Fraction_3D:1,0,0;Selection_Volume_um3_3D:1,0,0
Lifetime3D.Mask=
Lifetime3D.Output=population
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Form` | `components`, `image` | what the export holds |
| `Channels` | two channels | components: the first and the second component. image: the lifetime image, then the intensity image |
| `Readouts` | readouts | see below |
| `Mask` | mask | the region for the second and third boxes, plane by plane. It must come from a z stack measurement |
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
| `Intensity_Weighted_Lifetime_ns_3D` | the lifetime, each voxel weighted by its photons |
| `Fitted_Voxel_Fraction_3D` | the share of the outline the fit covered. Low means dim or badly fitted, or many planes above and below the cell |
| `Selection_Volume_um3_3D` | the outline's area times the stack's depth |

For an export with a lifetime image and an intensity image, use `Form=image`, `Channels=2;1` for a lifetime image on channel 2, and `Scale=0.001` in place of `ComponentLifetimes`.

## Before you trust it

- In the segmentation settings, a lifetime image needs `ChannelContent<N>=LifetimeMap` and `CheckedChannel<N>=0`. FluoroMAP can't tell it from an intensity image.
- A fit leaves the voxels it could not fit at 0, and FluoroMAP asks about images with many of them. Those zeros belong there, so add `Exclusion.zero<N>=keep` for each such channel.
- FluoroMAP stops, and says why, if either channel was flat-field corrected, if the two were moved apart by channel alignment, or if nothing reaches 0.1 ns at the scale given.
- No background is subtracted, on purpose.
- Lifetimes that all sit outside about 0.1 to 10 ns mean the scale or the channels are wrong. Ask again.
- Report changes as a difference in ns, not as a ratio.
