# Intensity over time

How each cell's brightness changes over a time series: the size and timing of a response, its decay, spikes and slow drift. On FluoroMAP's menu it is Intensity for T-series, and its record's name is *Timecourse*.

**Use it for** calcium transients, reporters that switch on, slow accumulation, oscillations. **Use another page for** bleaching or photoactivating a spot (`t-frap.md`), or nucleus against cytoplasm over time (`t-nuclei.md`). Read `time-series.md` first.

## Block

```
Routine.1=Timecourse
Run.1=Timecourse
Timecourse.Channels=1
Timecourse.SubtractFieldBackground=1
Timecourse.Mask=
Timecourse.Output=traces
Timecourse.ClockMode=Seconds
Timecourse.FrameIntervalS=10
Timecourse.BaselineMode=A set number of frames at the start
Timecourse.BaselineFrames=10
Timecourse.EventK=3
Timecourse.EventRefractoryFrames=5
Timecourse.TrendWindowFrames=5
Timecourse.BleachMode=Do not correct
Timecourse.BleachChannel=0
Timecourse.Readouts=F0_Baseline_Intensity:1,0,0;Peak_Delta_F_over_F0:1,0,0;Time_to_Peak_s:1,0,0;AUC_s:1,0,0;Decay_Tau_s:1,0,0;Decay_R_Squared:1,0,0;Decay_Fit_OK:1,0,0;Linear_Slope_per_min:1,0,0;Start_Mean_Intensity:1,0,0;End_Mean_Intensity:1,0,0;Trace_SD:1,0,0;Signal_to_Noise_Ratio:1,0,0;Baseline_SD:1,0,0
```

## Settings

| line | accepts | what it does |
|---|---|---|
| `Channels` | channels | the channels to measure. One row for each cell and channel |
| `SubtractFieldBackground` | `1`, `0` | takes each frame's own field background off the trace, before anything else |
| `Mask` | mask | the region for the second and third boxes, followed frame by frame |
| `Output` | `population`, `traces`, `objects` | `traces` adds a file with every frame's brightness, raw and corrected. Always look at it. `objects` adds a row for each object of the mask on each frame |
| `ClockMode` | `Seconds`, `Frame numbers only` | times in seconds or in frames. The readouts' names change with it |
| `FrameIntervalS` | above 0 | seconds between frames. The images' own is used when they record one |
| `BaselineMode` | `A set number of frames at the start` | always this |
| `BaselineFrames` | above 0 | frames at the start that make the baseline, F0. **Set it to the frames before the stimulus**. The two noise readouts, `Baseline_SD` and `Signal_to_Noise_Ratio`, need 3 or more |
| `EventK` | above 0 | a spike starts this many noise widths above F0 |
| `EventRefractoryFrames` | 0 or more | frames after a spike starts in which another doesn't count |
| `TrendWindowFrames` | above 0 | frames averaged at each end for the start and end brightness |
| `BleachMode` | `Do not correct`, `Use a channel that does not respond`, `Fit each trace on its own` | correction for fading. The second is the best one. The third corrects only traces that mostly fall, and would remove a real slow fall |
| `BleachChannel` | channel or 0 | the channel that does not respond, for the second way. 0 with the others |
| `Readouts` | readouts | see below. Take the names that fit `ClockMode` |
| `MergedReadouts` | optional merged | only for series that Setup joined from separate files: `Mean_Intensity:1,0,0;Delta_F_over_F0:1,0,0` |
| `PixelSizeUm` | optional above 0 | only for outlines with no size in microns |

## Readouts

| readout | what it says |
|---|---|
| `F0_Baseline_Intensity` | size of the response. The baseline, in gray levels |
| `Peak_Delta_F_over_F0` | size of the response. The largest change after the baseline |
| `Time_to_Peak_s`, `Time_to_Peak_frames` | from the end of the baseline to the peak |
| `AUC_s`, `AUC_frames` | area under the curve, size and duration together |
| `Rise_Slope_per_s`, `Rise_Slope_per_frame` | how fast it rose |
| `Decay_Tau_s`, `Decay_Tau_frames` | how fast it fell, as a time constant. Times 0.693 for a half-time. Only where `Decay_Fit_OK` is 1 |
| `Decay_R_Squared`, `Decay_Fit_OK` | whether that fit can be trusted. Always list them with the decay |
| `Plateau_Delta_F_over_F0` | the level it settles to |
| `Event_Count`, `Event_Rate_per_min`, `Event_Rate_per_frame` | spikes, and how often. They depend on `EventK` and `EventRefractoryFrames`, so report those too |
| `Mean_Inter_Event_Interval_s`, `Mean_Inter_Event_Interval_frames` | the average time between spikes |
| `Mean_Event_Amplitude`, `Max_Event_Amplitude`, `Duty_Cycle_Fraction` | spike size, and the share of frames above the threshold |
| `Linear_Slope_per_min`, `Linear_Slope_per_frame` | slow change over the whole recording, before any fading correction |
| `Start_Mean_Intensity`, `End_Mean_Intensity` | brightness at the two ends |
| `End_Minus_Start_Intensity`, `Fraction_Frames_Increasing` | the difference, and the share of steps that go up. The difference is the weakest readout here |
| `Trace_SD`, `Trace_CV`, `Baseline_SD`, `Max_Minus_Min_over_F0` | scatter and noise |
| `Signal_to_Noise_Ratio` | the peak over the baseline's noise. **Judge every other value by it** |
| `Bleach_Tau_s`, `Bleach_Tau_frames` | the fading that was corrected |

Pick the group that fits the question. A brief spike, a slow rise and fading can all have the same difference between start and end.

## Is it right?

Open the traces file and plot a few cells of each condition.

- **The baseline must be flat and before the stimulus.** With too many baseline frames the response is part of F0, and every value shrinks.
- **Noise passes for a response** when the peak is under about 3 times `Baseline_SD`. The largest of many noisy frames is always above 0.
- **Everything falls slowly:** the sample is bleaching. Correct with a channel that does not respond, or compare with a control that wasn't stimulated.
- **Values near a background of 0** make the change over F0 huge or empty. Such cells don't have the reporter.
- `Decay_Fit_OK` is 0 when the trace never fell by half, or fell within one frame. That is not a failure, only no answer.
