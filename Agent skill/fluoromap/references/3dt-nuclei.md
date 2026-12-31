# Nuclei over time, with z

Finds the nucleus inside each whole-cell outline through its z stack on every frame, and sums its volume, its shape and the nuclear / cytoplasmic ratio up over time. The record's name is *Nuclei 3D T*.

**Use confocal or deconvolved stacks.** For outlines that hold many cells use `3dt-many-nuclei.md`. It stops if the outlines are nuclei. Read `z-stacks.md` and `time-series.md` first.

## Block

```
Routine.1=Nuclei 3D T
Run.1=Nuclei 3D T
NuclearMorphology3DT.NuclearChannel=2
NuclearMorphology3DT.Readouts=Nucleus_Volume_um3_3D:1,0,0;Nucleus_Object_Count_3D:1,0,0;QC_Touches_Stack_End_3D:1,0,0;Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio_3D:1,0,0
NuclearMorphology3DT.Channels=1
NuclearMorphology3DT.SubtractBackground=1
NuclearMorphology3DT.MasksOnly=0
NuclearMorphology3DT.Masks=frame
NuclearMorphology3DT.Mask=
NuclearMorphology3DT.LocalIntensityPercent=15
NuclearMorphology3DT.EdgeSmoothingPx=4
NuclearMorphology3DT.SplitUm=0
NuclearMorphology3DT.SmallestNucleusUm3=65
NuclearMorphology3DT.StackEndBlank=0
NuclearMorphology3DT.Output=traces
NuclearMorphology3DT.OverTime=1,0,0,1,1,1,1,1
NuclearMorphology3DT.ClockMode=Seconds
NuclearMorphology3DT.FrameIntervalS=60
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `NuclearChannel` | channel | the nuclear stain |
| `Readouts` | readouts | see below. Each is worked out on every frame |
| `Channels` | channels or empty | what the brightness readouts are measured on. Needed as soon as one of them is listed |
| `SubtractBackground` | `1`, `0` | takes the z stack's own field background off every mean, frame by frame |
| `MasksOnly` | `0`, `1` | 1 saves the nuclei as masks and measures nothing |
| `Masks` | `frame`, `fixed` | `fixed` finds the nucleus once, on the average of all frames, saves that one mask for every frame and measures nothing. Use it to measure brightness in a region that stays put |
| `Mask` | mask | the region for the second and third boxes, on every plane and frame. It must come from a 3D T measurement |
| `LocalIntensityPercent` | 0 to 100 | how far a voxel must stand above its surroundings, as a percent of the nucleus's own brightness. Raise it for a tighter outline, lower it for a looser one or a dim nucleus |
| `EdgeSmoothingPx` | 0 or more | smooths the edge. Start at 2 when nuclei are under about 20 pixels wide, because 4 smooths small ones away |
| `SplitUm` | 0 or more | parts touching nuclei at a neck. 0 is off, and a lower value above 0 splits more. Leave it off for lobed nuclei |
| `SmallestNucleusUm3` | 0 or more | smaller objects are dropped |
| `StackEndBlank` | `0`, `1` | 1 leaves size and shape empty for a nucleus that touches the stack's first or last plane, and may be cut off there. It is counted either way |
| `Output` | `population`, `traces` | `traces` adds a file with every frame's values |
| `OverTime` | eight boxes | how to sum up the frames, in this order: mean, SD, lowest, highest, first, last, change, slope |
| `ClockMode` | `Seconds`, `Frame numbers only` | slopes per minute or per frame |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |

## Readouts

| readout | what it says |
|---|---|
| `Nucleus_Volume_um3_3D`, `Nucleus_Surface_Area_um2_3D`, `Nucleus_Major_Axis_um_3D`, `Nucleus_Middle_Axis_um_3D`, `Nucleus_Minor_Axis_um_3D` | size. **The blur in z makes nuclei taller than they are**, so compare only stacks taken alike |
| `Nucleus_Sphericity_3D`, `Nucleus_Solidity_3D` | shape. 1 for a ball, and 1 for a nucleus without dents |
| `Nucleus_Object_Count_3D` | nuclear objects found in the cell. Only the largest is measured. Always keep it |
| `Selection_Volume_um3_3D`, `Nucleus_Volume_Fraction_3D` | volume of the outline and the cytoplasm, and each one's share, on the planes the nucleus spans |
| `QC_Touches_Stack_End_3D` | 1 when the nucleus reaches the first or last plane, and may be cut off. Always keep it |
| `Nuclear_to_Cytoplasmic_Mean_Intensity_Ratio_3D` | brightness. Above 1 when the nucleus is brighter |
| `Selection_Mean_Intensity_3D`, `Selection_Integrated_Density_3D` | brightness. Average and total of the outline, the nucleus and the cytoplasm |
| `Nucleus_Integrated_Density_Fraction_3D` | brightness. The share of the signal each holds |
| `Nucleus_to_Selection_Mean_Intensity_Ratio_3D` | brightness. Each one's average over the outline's |

## Is it right?

Look at the magenta nuclei in the pictures, on early and late frames.

- **Smaller than the stain:** lower `LocalIntensityPercent`. **Larger, with a halo:** raise it.
- **Two nuclei in one shape:** set `SplitUm`, starting at 0.5 and going down.
- **Many cells with a count of 2 or more:** fragments come in (raise the smallest size, or `LocalIntensityPercent`), or a neighbor's nucleus is inside the outline.
- **Cells skipped:** no nucleus was found. The threshold or the smallest size is too high, or the cell has none.
- **`Frame_Count_3D` below the number of frames:** some frames had no nucleus. They are left out, not counted as 0.
