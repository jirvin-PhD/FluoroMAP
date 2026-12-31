FluoroMAP Hub:
FluoroMAP Measurement processing:


Timecourse measures how the intensity of each selection changes over a time series:
the size and timing of a response, spikes, drift and signal quality
	-It gives one row per selection per channel, like the other measurements
	-It reads the Timecourse Selections folder in each condition, which Segmentation
	 and Draw ROIs write for images with frames. Selections from single frames cannot
	 be measured here
	-On the main menu you can choose the experiment folder or its _FluoroMAP
	 Results folder (a copy works too, under any name). Either way the program
	 reads and writes in _FluoroMAP Results
	-Series that Setup merged from separate files are measured differently (see MERGED
	 SERIES)
	-To be quantitative, acquisition settings must be identical, and auto-exposure and
	 auto-detector-voltage must be off

Run it from the main menu: Measurement selection, T-series, Intensity (under
Non-thresholding measurements).


CHOOSE THE READOUTS FOR YOUR QUESTION. A calcium transient, a slow accumulation, a
bleaching decay and an oscillation can all have the same difference between start
and end. Tick the readouts you want. Each has three boxes, Total, In mask and
Outside mask, and every ticked box becomes a column. Without a mask, only Total
can be ticked. A readout that cannot be measured is NaN.


THE WINDOWS open in this order:

	Masks                                    only when another measurement has saved
	                                         masks with frames for these selections:
	                                         Measure with a mask or Measure without a
	                                         mask
	Timecourse                               the channels, the field background, the
	                                         timing, the baseline, spikes and
	                                         drift, and the fading correction
	Timecourse - measurements to return      the Output (Population, Per object or
	                                         Time traces), then the 26 readouts

If every series was merged from separate files, one window opens instead,
Timecourse - merged series. If only some were, the two windows open, and the
second has a section for the merged series.

	-No channel is chosen to start, and Continue shows a red line until you choose one
	-If a number cannot be used, the window comes back with a red line and keeps
	 the values you typed


THE TIMECOURSE WINDOW:

	Report times and rates in         Seconds or Frame numbers only (see below)
	Time between frames               filled in from the first series, or 1 if
	                                  that series records none, so check it. In
	                                  Seconds, a series whose recorded interval
	                                  differs by more than 1% is skipped and
	                                  named. Measure series with another interval
	                                  in their own run
	How many frames                   the frames at the start of each series that
	                                  F0 is the average of. 10 to start
	A spike starts at                 how far above F0 a spike must rise, in
	                                  widths of the baseline noise. 3 to start
	Ignore a new spike within         the number of frames after a spike starts in
	                                  which another does not count. 5 to start
	Average the start and end over    the frames averaged at each end for the
	                                  drift readouts. 5 to start
	Correct for fading by             Do not correct, Use a channel that does not
	                                  respond, or Fit each trace on its own (see
	                                  PHOTOBLEACHING)


SECONDS OR FRAME NUMBERS

Eight of the readouts need the time between frames. If you choose Frame numbers
only, they are measured in frames and named for it:

	Seconds                        Frame numbers only
	Time_to_Peak_s                 Time_to_Peak_frames
	AUC_s                          AUC_frames
	Rise_Slope_per_s               Rise_Slope_per_frame
	Decay_Tau_s                    Decay_Tau_frames
	Linear_Slope_per_min           Linear_Slope_per_frame
	Event_Rate_per_min             Event_Rate_per_frame
	Mean_Inter_Event_Interval_s    Mean_Inter_Event_Interval_frames
	Bleach_Tau_s                   Bleach_Tau_frames

	-Choose frame numbers when the speed of the change does not matter, not to
	 avoid typing the interval. You would lose the area under the curve and the
	 decay time in seconds
	-Every other column is the same either way, and so are the fits and the fading
	 correction
	-Do not pool rows measured in frames with rows measured in seconds. The column
	 names differ


THE READOUTS, under the headings of the measurements window:

1) SIZE AND TIMING OF THE RESPONSE  (against F0)
	F0_Baseline_Intensity     the baseline average (F0), in raw intensity units
	Peak_Delta_F_over_F0      the largest (F - F0)/F0 after the baseline
	Time_to_Peak              from the end of the baseline to that peak
	AUC                       the area under the delta F/F0 curve
	Rise_Slope                the least-squares slope from the end of the baseline
	                          to the peak
	Decay_Tau                 the time constant of an exponential fitted from the
	                          peak onward
	Decay_R_Squared           that fit's R squared
	Decay_Fit_OK              1 when the fit can be trusted. Read it before using
	                          Decay_Tau
	Plateau_Delta_F_over_F0   the level the fitted decay settles to

	-Decay_Tau is a time constant (tau), not a half-time. Multiply it by ln(2) =
	 0.693 for a half-time, which is what FRAP reports
	-A decay fit is trusted only when its R squared is 0.5 or more, it falls, and
	 it reached half of its fall before the end of the series. Otherwise Decay_Tau
	 is NaN and Decay_Fit_OK is 0
	-A decay too fast for your frame rate, with less than 5% of it left at the
	 frame after its peak, also has Decay_Tau NaN and Decay_Fit_OK 0. The
	 end-of-run window counts these separately. To measure them, acquire frames
	 closer together

2) REPEATED SPIKES OR OSCILLATIONS
	Event_Count                 how many times the trace rose above F0 + k x the
	                            baseline noise
	Event_Rate                  that count divided by the time observed
	Mean_Inter_Event_Interval   the average spacing between spikes
	Mean_Event_Amplitude        the average spike size, in delta F/F0
	Max_Event_Amplitude         the largest spike size
	Duty_Cycle_Fraction         the share of frames above the threshold

	-Spikes are counted over the whole recording, baseline included
	-The count depends on the threshold and the spacing you set, so report them
	 with it. The settings file has both

3) DRIFT ACROSS THE RECORDING  (raw brightness, before any fading correction)
	Linear_Slope                 the overall slope of the raw trace
	Start_Mean_Intensity         the average brightness over the first N frames
	End_Mean_Intensity           the average brightness over the last N frames
	End_Minus_Start_Intensity    the difference
	Fraction_Frames_Increasing   the share of steps from one frame to the next
	                             that go up

	-N is Average the start and end over, in the Timecourse window
	-End_Minus_Start_Intensity is the weakest readout here, and is unticked to
	 start. It is the same for a transient that returned to baseline and a cell
	 that never responded

4) SIGNAL QUALITY, AND HOW FAR TO TRUST THE REST OF THE ROW
	Trace_SD                how much the whole trace scatters
	Trace_CV                that scatter divided by the trace's average
	Signal_to_Noise_Ratio   (peak - F0) / baseline noise
	Baseline_SD             the baseline noise
	Max_Minus_Min_over_F0   the brightest minus the dimmest, over F0

	-Use this group to judge the rest of the row. A peak of 0.2 is a clear
	 response when the baseline noise is 0.01, and means nothing when it is 0.2

5) FADING
	Bleach_Tau              the time constant of the fading that was corrected. It
	                        is ticked to start only when you choose a correction

Every row also has:
	Mask_Area_um2       the area of the outline
	Frame_Count         the frames in the series
	Segment_Count       always 1 for a series acquired as one file
	Spans_Join          always 0 for a series acquired as one file
	Bleach_Corrected    1 when the fading correction was applied to that row

The response, spike and signal quality readouts use the trace after the fading
correction. The drift readouts use the trace before it, because the correction
removes the trend they measure.


THE SAME OUTLINE IS USED ON EVERY FRAME, the one the selection was cut with. An
outline redrawn on each frame would grow as the cell brightens and take in dim
pixels at its edge, which would hide part of the response.

	-If a cell moves, the outline covers everywhere it went. Its Mask_Area_um2 is
	 larger than its neighbors', and background in the outline lowers its
	 intensity
	-If your series drift, turn on Time drift in Setup before you segment
	-Outlines that Segmentation saved for each frame are not used here


IN A MASK

	In mask        the outline's pixels inside the mask, on each frame
	Outside mask   the outline's pixels outside it, on each frame
	Total          the whole outline. A mask does not change it

Each part has its own trace, and every readout is measured from it as for the
selection, with its own F0, fading correction, decay fit, spikes and drift.

	-The field background is subtracted from each part's trace on each frame
	-If you correct with a channel that does not respond, each part is corrected
	 with that channel measured in the same part. If you fit each trace on its
	 own, one part can be corrected and another not
	-A part has no value on a frame where it has no pixels, and its readouts use
	 only the other frames. A readout left with too few frames is NaN. A part with
	 no pixels on any frame is NaN throughout, with an area of 0

A part's columns have _in_<mask> or _outside_<mask> before the unit:

	Peak_Delta_F_over_F0_in_Nuclear_Mask
	Time_to_Peak_outside_Nuclear_Mask_s
	Linear_Slope_in_Nuclear_Mask_per_min

Each part ticked also has three columns of its own:

	Mask_Area_in_<mask>_um2       the part's area, averaged over every frame (0 on
	                              a frame where it has no pixels)
	Frame_Count_in_<mask>         the frames where the part has pixels
	Bleach_Corrected_in_<mask>    1 when that part's trace was corrected for fading

A selection whose mask is not saved, or does not fit it, is skipped and named in
the end-of-run window.


PHOTOBLEACHING

Every frame bleaches the sample a little, so late frames are dimmer than early
ones from the imaging alone. A condition imaged for longer loses more, which can
look like a biological effect.

	-Use a channel that does not respond, if you have one, is the best correction.
	 The trace is divided by an exponential fitted to that channel
	-Fit each trace on its own corrects only traces that mostly fall (no more than
	 35% of steps go up). Fitting a trace that responds would remove the response
	-Bleach_Corrected is set for each row. Check it before you pool rows, and do
	 not pool corrected and uncorrected rows


SUBTRACT FIELD BACKGROUND

This box is under the channels and ticked to start. It is shown only when the
selections have a field background: the most common dim pixel value outside the
selections of the same field, which Segmentation and Draw ROIs record for every
channel on every frame. Each frame's value is subtracted from that frame's mean,
before the fading correction. The channel used to correct for fading has its own
background subtracted.

	-Every intensity readout, delta F/F0, Signal_to_Noise_Ratio, Trace_CV and the
	 spike threshold change with it. Do not compare results measured with it and
	 without it. The settings line "Subtract field background" says which a file
	 is
	-A cell whose baseline is not above the background is NaN in every F/F0 column


MERGED SERIES

A series Setup merged from separate files has no frame interval, so the readouts
above do not apply. Each acquisition is measured on its own, and you judge what
the changes mean.

	Mean_Intensity_Acq1, Acq2 ...     the mean brightness inside the outline at
	                                  that acquisition, with its own field
	                                  background subtracted if you ticked it
	Delta_F_over_F0_Acq2, Acq3 ...    that brightness minus the first
	                                  acquisition's, divided by the first's
	Mask_Area_um2                     always written
	Acquisition_Count                 always written: how many acquisitions the
	                                  series has

	-Acq numbers count each series' acquisitions in the order Setup merged them,
	 so Acq3 may not be the same moment in every series
	-The columns run to the longest series. A shorter one is NaN past its last
	 acquisition, and the end-of-run window names it
	-In a mask, each part ticked has its own columns
	 (Mean_Intensity_Acq1_in_Nuclear_Mask) and its area. An acquisition where a
	 part has no pixels is NaN
	-If the first acquisition is at or below 0, every change is NaN
	-A selection whose frames do not match Setup's record of the merge is skipped
	 and named
	-Setup leaves out a whole series if one of its acquisitions is excluded for
	 saturation, and lists it in
	 Skipped images - preparation.csv

Merged series are saved in a file of their own, _Intensity T Merged Results.csv,
so they are not pooled with the others.


OUTPUT, the first row of the measurements window and of the merged series' window:

	Population    one row per selection and channel, in the results file the
	              analysis apps read
	Per object    the same results file, and a second file with a row per object
	              of the mask, frame and channel. It is offered only in a mask
	              that can hold several objects per selection (any mask but
	              Nuclear_Mask, which holds one nucleus)
	Time traces   the same results file, and a second file with a row per
	              selection, channel and frame, so you can check any result
	              against its trace

The analysis apps cannot read the objects or traces file.

TIME TRACES writes _Intensity T Traces.csv:

	Label                      the channel, condition, selection and image
	Frame                      from 1
	Time_s                     seconds from the first frame (Time_frames, from 0,
	                           in Frame numbers only)
	Region                     only in a mask: Total, In mask or Outside mask
	Raw_Mean_Intensity         the mean inside the outline, with the field
	                           background subtracted if you ticked it
	Corrected_Mean_Intensity   after the fading correction
	Delta_F_over_F0            against F0

Merged series go to _Intensity T Merged Traces.csv, with Label, Frame,
Acquisition, Region in a mask, and Mean_Intensity.

PER OBJECT writes _Intensity T-<mask> Objects.csv, and _Intensity T-<mask> Merged
Objects.csv for merged series:

	Label              the channel, condition, selection and image
	Frame              from 1
	Time_s             seconds from the first frame (Time_frames, from 0, in Frame
	                   numbers only). Merged series have Acquisition here
	Object_Number      the object's number on that frame
	Part               always In mask
	Mean_Intensity     over the object's own pixels on that frame
	Object_Area_um2
	Median_Intensity
	Summed_Intensity
	Intensity_SD

	-Object_Number is the number the measurement that saved the mask gave each one
	 on that frame. If the mask was saved before masks held object numbers, the
	 objects are found here instead: mask pixels joined by a side or a corner are
	 one object, numbered by each object's first pixel, row by row. An object the
	 outline crosses is cut at the outline
	-OBJECTS ARE NOT FOLLOWED FROM FRAME TO FRAME: object 3 on frame 1 and object
	 3 on frame 2 need not be the same object. Object tracking follows objects
	 across frames
	-Each frame's field background is subtracted if you ticked it. Objects are not
	 corrected for fading
	-Values have four decimals


Results are saved in _FluoroMAP Results, in _Measurement - Intensity T/_Intensity
T Results.csv. When you measure in a mask, the names include it: _Measurement -
Intensity T-<mask>/_Intensity T-<mask> Results.csv.
	-Each row has Condition, Image, Selection, Channel, Object (Cell, Nucleus,
	 Other or Unknown) and Selection_Set, then the readouts. Selection_Set says
	 which segmentation the selections came from. Measurement processing does not
	 merge files where it differs
	-If you measured one channel, the app shows the column names as they are. If
	 you measured several, it puts the channel first, for example Channel1
	 Peak_Delta_F_over_F0

Intensity T Settings.csv, saved beside the results, records every setting, where
the time between frames came from, which trace each group of readouts uses, the
pixel size, whether the series were drift corrected, and how many were measured
and skipped. The experiment's _Measurement record.txt has a shorter entry with the
choices you made, which Repeat analysis reads.


Read the end-of-run window when the program finishes. It names or counts:
	-Selections skipped, with the reason
	-Traces that could not be corrected for fading. If there are many, check
	 Bleach_Corrected before you pool any rows
	-Decay fits that were rejected, and decays too fast for the frame rate
	-Series with a different pixel size from the one used. Each is measured with
	 its own. Check that you meant to use two objectives
	-Series that were not drift corrected on every frame
	-If you chose Frame numbers only, a reminder not to pool these rows with rows
	 measured in seconds
	-Any mismatch between the files found and the rows written. Do not upload the
	 results of a run that reports one
