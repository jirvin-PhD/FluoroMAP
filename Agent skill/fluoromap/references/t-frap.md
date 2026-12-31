# FRAP and FDAP

Recovery after photobleaching (FRAP), or decay after photoactivation or photoconversion (FDAP): how fast the signal in the excited region comes back or fades, and how much of it does. The region can be a small spot, a whole nucleus or a whole cell.

**This one needs a person at the screen once.** FluoroMAP finds the region and the frame of the bleach by itself, but somebody has to confirm the region on every series:

1. Ask the person what was bleached, how wide it was in µm, and when they have a few minutes. `--do look` helps: when the region is large, its `JUMP` line names the two frames between which the light drops, and `images/frames/` shows both with a ruler in µm. Then write the settings below.
2. Start the run in the background with `--do all --copy --visible`. FluoroMAP opens on their screen, and the runner prints a `PERSON` line for each series.
3. On each series they move the frame slider to the excitation, check that the cyan region sits on the spot, and choose *Keep this series* or *The detection is wrong, exclude it*. They can't move the region. If it is wrong on many, change the settings and start again.
4. The rest runs by itself. To measure again with other settings, use `--do measure`, which needs nobody.

## Segmentation for FRAP

There are no cells to outline. This is the whole of `Segmentation settings.txt`, for series with one channel. More channels need their own `ChannelUsed`, `CheckedChannel`, `ChannelContent` and `ReferenceBrightness` lines (`settings-files.md` has the lines about the images):

```
Format=1
SegmentedBy=Draw ROIs
SegmentationCompleted=2026-01-31 14:00:00
ChannelsDetected=1
ChannelUsed1=1
CheckedChannel1=1
ChannelContent1=Cell
PixelSizeOverrideXUm=0
BitDepth=16
FileType=.tif
SegmentedObject=
BleachShape=Circle
BleachRadiusUm=2
BleachWidthUm=0
BleachHeightUm=0
BleachRadiusSetUm=2
BleachWidthSetUm=0
BleachHeightSetUm=0
BleachChannel=1
FrapBackgroundRegion=0
FrapSpotThreshold=Yen
FrapUnexcitedThreshold=Triangle
FrapUnexcitedRollingUm=0
ReferenceBrightness1=0
```

| line | accepts | what it does |
|---|---|---|
| `SegmentedBy` | `Draw ROIs` | always this |
| `SegmentedObject` | empty | always empty |
| `BleachShape` | `Circle`, `Rectangle`, `Variable` | the shape that was bleached. FluoroMAP puts a region of this shape and size where it finds the bleach, the same size in every series. `Variable` gives each series a circle of its own size, with the area found there |
| `BleachRadiusUm`, `BleachWidthUm`, `BleachHeightUm` | 0 or more | its size in microns: the radius for a circle, the other two for a rectangle. **Ask the person.** For whole nuclei take `Circle` with the radius of the smallest one, so that no cytoplasm gets in, and measure it in `images/frames/` on the frame after the bleach. A series in which the region found is more than twice or less than half as wide is left out, and the runner prints it as `skipped` with the reason. 0 measures it on the first series |
| `BleachRadiusSetUm`, `BleachWidthSetUm`, `BleachHeightSetUm` | the same again | the same three numbers |
| `BleachChannel` | channel | the channel that was bleached |
| `FrapBackgroundRegion` | `0`, `1` | 1 asks the person to draw a box on empty ground in every series |
| `FrapSpotThreshold` | `Otsu`, `Yen`, `Triangle`, `Default`, `Huang`, `Li`, `MaxEntropy`, `Moments` | how the spot is found. Start with `Yen` |
| `FrapUnexcitedThreshold` | the same names | how the part that wasn't bleached is found. Start with `Triangle` |
| `FrapUnexcitedRollingUm` | 0 or more | takes background wider than this away first. 0 is off |
| `ReferenceBrightness1`, one for each channel | `0` | always 0. FluoroMAP stops to ask when these lines are missing |

## Block

```
Routine.1=FRAP and FDAP
Run.1=FRAP and FDAP
FRAP.Channels=1
FRAP.SubtractFieldBackground=1
FRAP.CorrectMode=Divide by fitted curve
FRAP.Readouts=Half_Time_s:1,0,0;Mobile_Fraction:1,0,0;Excitation_Depth:1,0,0;Fit_R_Squared:1,0,0;Fit_Converged:1,0,0;Prebleach_Frames:1,0,0
FRAP.Mask=
FRAP.Output=traces
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | channels | the channels to measure. For photoconversion list both: one falls and recovers, the other rises and decays, and FluoroMAP sees which by itself |
| `SubtractFieldBackground` | `1`, `0` | takes the field background off before anything else. It changes every readout. With `FrapBackgroundRegion=1` the box the person drew is used in its place |
| `CorrectMode` | `Divide by fitted curve`, `Divide by raw values` | how fading from the imaging is corrected, with the part of the cell that wasn't bleached. **`Divide by fitted curve` is the one to take**: it adds less noise. Where a whole nucleus or much of a cell was bleached, the rest drops in one step too, which a smooth curve can't follow. FluoroMAP then divides that series by the raw values by itself, and says so in a `said` line. `Divide by raw values` does so for every series |
| `Readouts` | readouts | see below |
| `Mask` | mask | the region for the second and third boxes, followed frame by frame |
| `Output` | `population`, `traces` | `traces` adds a file with every frame's values |
| `FrameIntervalS` | optional above 0 | only for series that record no time between frames |

## Readouts

| readout | what it says |
|---|---|
| `Half_Time_s` | how long the spot took to go half of the way back. Only where `Fit_Converged` is 1 |
| `Mobile_Fraction`, `Immobile_Fraction` | how much of what was bleached came back, and how much never did |
| `Excitation_Depth` | how deep the bleach was, as a share of the level before. Negative for a rise |
| `Fit_R_Squared`, `Fit_Converged` | whether the fit can be trusted. Always list them |
| `Fit_Plateau` | the level it tends to, where 1 is the level before |
| `Decay_Model` | 1 where the spot rose and a decay was fitted, 0 for a recovery |
| `Excitation_Frame`, `Prebleach_Frames` | the last frame before the bleach, and how many frames came before it |
| `Unexcited_Decay_Rate_per_s` | how fast the part that wasn't bleached faded. Empty where that part dropped at the bleach and raw values were used. With `CorrectMode=Divide by raw values` it is always given, and then holds that drop too |
| `Excited_Region_Area_um2` | how big the spot is |

## Is it right?

Draw the normalized trace of every series, with your own conditions after `--order`. 1 is the level before the bleach:

```
python scripts/draw_curves.py --measurement "<results>/_Measurement - FRAP" --readout Normalized_Intensity --cells --order "Ctrl;Drug" --work <folder>
```

- **Before the bleach every trace should lie flat at 1.** If it climbs or falls there, the correction doesn't fit: take the other `CorrectMode` for every condition and measure again.
- **The spot is in the wrong place or missing:** `Diagnostics/FRAP detection.csv` in `_FluoroMAP Documentation` says what was found in each series. Give the real size, or try another `FrapSpotThreshold`.
- **A half-time longer than the recording** is not measured but guessed, so FluoroMAP leaves it empty. The series was too short.
- **A recovery over by the next frame** is empty too: the frames are too far apart.
- **Compare the depth between conditions.** A shallow bleach gives a noisy half-time.
- **Half-times compare only between regions of the same size.** FluoroMAP gives no diffusion coefficient.
- **When a whole nucleus or much of a cell was bleached,** the half-time says how fast the protein comes in from the rest of the cell, not how fast it moves inside. What comes in leaves the rest, which is also what FluoroMAP corrects fading with, so mobile fractions read high. How high goes by how large the bleached area is beside the rest. `Diagnostics/FRAP detection.csv` has that share for each series, as `SpotToUnexcRatio`. Compare conditions only where it is alike, and give it in the report.
