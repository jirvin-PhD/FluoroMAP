# Object tracking, with z

Follows the objects of a saved 3D mask from frame to frame, through z as well: how fast they move, whether they wander or travel, how many move at all, and how often they split, join or divide.

**It finds nothing itself.** First add the block of the measurement that saves the mask, as `Routine.1`, with `Masks=frame` where it has that line: `3dt-puncta.md`, `3dt-mitochondria.md`, `3dt-mitochondria-nellie.md`, `3dt-other-structure.md` or `3dt-many-nuclei.md`. Then this one as `Routine.2`. **When an earlier run has saved that mask,** leave its block out and give that run's copy as `--experiment` with `--do measure`. The tracking takes seconds. Read `z-stacks.md` and `time-series.md` first.

## Block

```
Routine.1=Object tracking 3D T
Run.1=Object tracking 3D T-Puncta_Mask_Channel1
ObjectTracking3DT.Mask=_Measurement - Puncta_Channel1 3D T|Puncta_Mask_Channel1
ObjectTracking3DT.Linking=nearest
ObjectTracking3DT.SpeedUmPerS=1
ObjectTracking3DT.MissedFrames=2
ObjectTracking3DT.IntervalS=10
ObjectTracking3DT.Output=tracks
ObjectTracking3DT.Channels=
ObjectTracking3DT.SubtractFieldBackground=1
ObjectTracking3DT.ChallengeFiles=0
ObjectTracking3DT.TrackMateFile=0
ObjectTracking3DT.Kymographs=0
ObjectTracking3DT.Readouts=Tracks_Followed_3D:1;Median_Track_Speed_um_per_s_3D:1;Motile_Fraction_3D:1
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Mask` | mask to follow | the mask to follow. The measurement that saves it goes first in the same file. Not `Nuclear_Mask`, which holds one nucleus, and not a mask made with `Masks=fixed` |
| `Linking` | `nearest`, `motion`, `overlap` | `nearest` for things that move freely, such as spots, mitochondria and nuclei. It finds splits, joins and divisions. `motion` for transport along a neurite, where objects pass one another. It finds none of them. `overlap` for things that move much less than their own width between frames. It misses a division when the daughters no longer touch the place of the parent |
| `SpeedUmPerS` | above 0 | the fastest speed to follow, in µm a second. Times the seconds between frames, it is how far an object is looked for. See *How far to look*. Not used by `overlap`, but the line must stay |
| `MissedFrames` | whole 0 or more | frames in a row an object may be missed and keep its track |
| `IntervalS` | above 0 | seconds between frames. The images' own is used when they record one |
| `Output` | `population`, `tracks`, `objecttraces` | `tracks` adds a row for each track, and one for each split or join. `objecttraces` adds a row for each object on each frame as well |
| `Channels` | channels or empty | for `objecttraces`: the channels to read each object's brightness on |
| `SubtractFieldBackground` | `1`, `0` | takes the background off those brightnesses. 0 when the outline is the whole field |
| `ChallengeFiles` | `0`, `1` | 1 also writes Cell Tracking Challenge files |
| `TrackMateFile` | `0`, `1` | 1 also writes a TrackMate file for each selection, which CellTracksColab reads |
| `Kymographs` | `0`, `1` | 1 also draws a kymograph of each selection that was drawn as a line along a neurite |
| `Readouts` | track readouts | see below. One box each, so `:1` and not `:1,0,0` |

## Readouts

| readout | what it says |
|---|---|
| `Tracks_Followed_3D` | objects followed for 3 frames or more |
| `Median_Track_Speed_um_per_s_3D` | how fast the moving ones go. The still ones are not in it. Only where part of them stand still, see below |
| `Motile_Fraction_3D` | the share that got further than 8 times the jitter from where they started, from 0 to 1. Only where part of them stand still |
| `Fission_Events_per_min_3D`, `Fusion_Events_per_min_3D` | splits and joins a minute, for mitochondria, counted only when the volumes add up. With `nearest` only, and not on `Many_Nuclei_Mask`. Leave them out for spots: two that touch and part again count as both |
| `Divisions_3D` | objects that became two daughters. With `overlap`, and with `nearest` on `Many_Nuclei_Mask`. Check them, see below |

`Frame_Count`, `Short_Tracks` and `Jitter_um` are on every row, with `_3D`. The linking is TrackMate's, so cite that too (Ershov and others 2022, doi 10.1038/s41592-022-01507-1). FluoroMAP's records don't say it.

**The median speed and the motile fraction only hold where part of the objects stand still**, as some mitochondria in a cell do. FluoroMAP takes the stillest quarter for standing still, and how much those seem to move is the jitter. Where everything moves, as vesicles, growing microtubule tips and crawling cells do, the jitter comes out far too large, most moving objects count as still, and the review pictures draw them gray. On four movies in which every spot moved, the motile fraction said 4 to 6%. A `Jitter_um` of several pixels is the sign. Then leave both out and take the speed from the tracks file. Both are empty when nothing was followed for 10 frames or more.

## Speed and direction from the tracks file

The tracks file has a row for each object that was followed. `scripts/draw_tracks.py` gives every outline one number, its middle track, and draws them all:

```
python scripts/draw_tracks.py --measurement "<results>/_Measurement - Object_Tracking 3D T-Puncta_Mask_Channel1" --readout Mean_Speed_um_per_s_3D --work <folder>
```

| the question | `--readout` | how to read it |
|---|---|---|
| How fast do they move? | `Mean_Speed_um_per_s_3D` | For cells add `--times 3600`, for µm an hour. The speed of something that wanders comes out lower with more time between frames, so compare only movies with the same interval |
| Do they wander or travel? | `Straightness_3D` with `--frames 10` | 1 is a straight line. Things that wander come out lower the longer they are followed: about 0.3 on 10 frames, 0.2 on 20 and 0.1 on 50 means no direction at all |
| | `Mean_Turning_Rate_rad_per_s_3D` with `--times` and the seconds between frames | 1.6 is a new direction at every step, near 0 is straight on |
| How far do they get? | `Max_Distance_From_Start_um_3D` | |

On four simulated movies of spots the speeds came within 2% of the true ones and the straightness within 0.02. On two movies of HeLa nuclei the speeds came within 14% of tracking by hand. FluoroMAP doesn't say whether objects share a direction, and it works out no diffusion coefficient. `Output=objecttraces` writes every object's place on every frame for either. n counts outlines or movies, never tracks.

## How far to look

FluoroMAP's own 1 µm a second suits spots imaged every few seconds. For cells imaged every half hour it would look 1,800 µm far, across the whole field.

1. Run the measurement that makes the mask by itself, with `MasksOnly=1`, until the pictures are right.
2. The runner's `MOVES` line says how far objects move from frame to frame and which `SpeedUmPerS` to write: 1.5 times the step that 99 of 100 stay under, or 1.25 nucleus widths if that is further and divisions are wanted. If images differ, take the largest and use it for all.
3. Set `MasksOnly=0` and run both.

For mitochondria no such line is printed, because they split and join all the time. Start at 1, or 2 for `motion`, and judge the review pictures.

## Is it right?

Look at the picture for each selection in `Diagnostics/Object tracking 3D T review`: the tracks on the last frame, moving ones in color, still ones gray.

- **Tracks broken into pieces**, where many end with `Lost` (`Ends_With` in the tracks file) and new ones start close by a frame or two later: raise `SpeedUmPerS`, or `MissedFrames`. Where nothing starts close by, the objects really vanished, as vesicles and microtubule tips do.
- **Long straight jumps between neighbors:** lower `SpeedUmPerS`.
- **Objects that flicker on and off** are the mask's fault, not the tracking's. Tune the measurement that made the mask.
- **Everything moves the same way:** the field drifts. Turn on `SetupDrift` in segmentation (`time-series.md`).
- **Is the interval short enough?** An object must move less between frames than the distance to its neighbor. If it doesn't, no setting can follow it. Tell the person.
- **Never report divisions, splits or joins without looking at them.** A nucleus that the mask cuts in two on one frame counts as a division. `outlines/events/` shows up to 24 of each image, two frames before to two after. Count how many are real and report that share too. If many are false, correct the mask first.
- **A total can be close by luck.** On two movies of HeLa nuclei taken every 30 minutes, `nearest` at the speed above counted 47 and 155 divisions, and people counted 42 and 138. It had found 67 and 75% of the real ones, and 60 and 66% of those it counted were real. `overlap` found 5 and 7%. Missed ones hide in the tracks file as tracks that start with `Appeared` away from the edge.

Every series needs its own pixel size, z step and time between frames. A selection too large for Fiji's memory is skipped and named at the end.

## Nuclei in a field

This is how to answer how fast cells move, or how often they divide, when their nuclei are stained:

1. Outline the whole field (`settings-files.md`, *Other things to outline*).
2. Find the nuclei: the block of `3dt-many-nuclei.md` by itself, with `Output=traces`, `SubtractBackground=0` and `MasksOnly=1`. Every nucleus it misses or cuts in two breaks a track.
3. Take the speed from the `MOVES` line, the one for divisions if you want them.
4. Run both. Many nuclei stays `Routine.1`, with `MasksOnly=0`. `Routine.2` follows them:

```
Routine.2=Object tracking 3D T
Run.2=Object tracking 3D T-Many_Nuclei_Mask
ObjectTracking3DT.Mask=_Measurement - Many nuclei 3D T|Many_Nuclei_Mask
ObjectTracking3DT.Linking=nearest
ObjectTracking3DT.Readouts=Tracks_Followed_3D:1;Divisions_3D:1
```

  and the other lines of the block above.

One row is one field, so n counts fields. The tracks file has a row for each nucleus.
