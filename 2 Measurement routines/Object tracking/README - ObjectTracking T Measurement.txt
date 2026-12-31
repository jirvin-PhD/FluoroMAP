FluoroMAP Hub:
FluoroMAP Measurement processing:


Object tracking follows the objects inside each selection of a time series from
frame to frame: puncta, mitochondria, nuclei, or anything else a T-series
measurement saved as a mask
	-It does not find the objects itself. It follows the objects in a saved mask,
	 where each has its own number on each frame: Puncta count T's
	 Puncta_Mask_Channel<n>, Other structure T's <Name>_Mask, Mitochondrial
	 morphology T's Mitochondrial_Mask, Mitochondrial morphology T (Nellie)'s
	 Nellie_Mitochondrial_Mask or Many nuclei T's Many_Nuclei_Mask. Run one of
	 those on these selections first
	-It reads the selections Segmentation and Draw ROIs save for images with
	 frames: Timecourse Selections/ in each condition's folder in
	 _FluoroMAP Results
	-Results are one row per selection, so the analysis apps read them. A row per
	 track, per event or per object per frame is written only when you ask for it,
	 in files the apps cannot read
	-FluoroMAP draws no plots of tracks. Tick TrackMate file and open the
	 TrackMate folder in CellTracksColab for durations, speeds, directionality
	 and drawings of the tracks


A SERIES SETUP MERGED FROM SEPARATE FILES IS SKIPPED, because it has no frame
interval and so no speed. The end-of-run window counts them.

THE FRAMES ARE NOT ALIGNED HERE. In a series that drifts, every object seems to
move the same way. Turn on drift correction in Setup before you segment. The
end-of-run window says how many series were not registered.


Run Object tracking from the FluoroMAP main menu, with T-series chosen as the
type of data. In the main menu, choose the experiment folder or its _FluoroMAP
Results folder. Either way the program reads and writes in _FluoroMAP Results.

TRACK WHICH MASK? opens first when more than one mask with frames is saved for
these selections. Pick one. Nuclei T's Nuclear_Mask is grayed, because it has one
nucleus per selection and there is nothing to link. With no mask saved, the
program stops and says which programs to run first. A selection without the
mask, or with one saved before masks had numbered objects, is skipped and named.

HOW DO THESE OBJECTS MOVE? Three ways, with the suggested one in blue:
	Link by nearest            for organelles moving freely in a cell body.
	                           Finds splits and merges. This is the one suggested
	Link by predicted motion   for transport along a neurite, where objects
	                           pass one another. Finds no splits or merges, and a
	                           pause can break a track
	Link by overlap            for objects larger than their step, such as
	                           nuclei or cells in a field. A split is a
	                           division
	On Many_Nuclei_Mask, use Link by nearest for nuclei that move about their own
	size or more between frames. A split is then a division, and nuclei are never
	joined. The readouts are Divisions instead of Fission and Fusion. Link by
	overlap misses most divisions there.
	The linking is TrackMate 8.1.6's, with a few changes: an object seen on only
	one frame can be linked across a gap, and by nearest a split or merge counts
	only when the areas before and after it add up (Mitometer's rule).

THEN ONE WINDOW, top to bottom, then Measure.
	LINKING
	  Fastest speed to follow   um/s. Starts at 1.0 for nearest and 2.0 for
	              predicted motion. Multiplied by the time between frames, it is
	              how far an object is looked for from one frame to the next, and
	              the window gives that distance in um and pixels. Too low breaks
	              a fast object's track, too high joins neighbors. Cells and
	              nuclei need far less than 1.0: lower it until that distance is
	              a little over one nucleus wide. Not asked for overlap
	  Frames an object may be missed   Starts at 2. An object missed for up to
	              that many frames in a row keeps its track. Missed for longer, its
	              track ends and a new one starts
	  Time between frames   s. Starts at what the first series' file records
	  Preview, Another selection   draws the check picture (below) of one
	              selection at these settings, beside the window. Use it to judge
	              the speed and the missed frames before you press Measure.
	              Selections the run will skip are passed over. If it will skip
	              them all, the window says why
	OUTPUT        Population, the results file the apps read. Per track also
	              writes the tracks and events files. Per-object time traces
	              writes those and the object traces file
	INTENSITY IN THESE CHANNELS   for Per-object time traces: each object's
	              mean intensity in each channel you choose, on each frame
	SUBTRACT FIELD BACKGROUND   subtracts each frame's own field background
	              from those intensities
	CELL TRACKING CHALLENGE FILES, TRACKMATE FILE   a box each (below)
	READOUTS      the ones this linking offers. Tick at least one

Readouts, one row per selection:
	Tracks_Followed - how many objects were followed for 3 frames or more
	Median_Track_Speed_um_per_s - how fast the moving objects move: the median of
	 the motile tracks' mean speeds
	Motile_Fraction - the share of the tracks followed that moved further than
	 the jitter, from 0 to 1
	Fission_Events_per_min (nearest) - how often one object split into two,
	 counted only where the areas add up, per minute of the series
	Fusion_Events_per_min (nearest) - how often two objects joined into one,
	 counted the same way
	Divisions (overlap, and nearest on Many_Nuclei_Mask) - how many objects
	 split into two daughters, each with its own track
Always written:
	Frame_Count - the frames in the series
	Short_Tracks - objects followed for under 3 frames. They are in the tracks
	 file and left out of every readout
	Jitter_um - how far a still object seems to move (below)

WHERE A TRACK STARTS AND ENDS. A counted fission or fusion ends the tracks before
it and starts new ones after it, and each new track names its parents
(Parent_Tracks). Tracks joined by events share a Lineage_Number, the lowest track
number among them. A missed frame does not end a track. No step crosses an event,
so a piece breaking off is not counted as movement of its parent. An object that
fades below the mask's threshold is lost, and its track ends there.

THE JITTER, AND WHAT COUNTS AS MOVING. These rules are fixed:
	Jitter_um     how much the positions of the stillest quarter of the
	              selection's tracks spread, using tracks followed for 10 frames
	              or more (the root mean square distance of each one's positions
	              from their mean). NaN when no track is that long, and
	              Motile_Fraction and Median_Track_Speed_um_per_s are
	              then NaN too
	Motile        a track that gets further than 8 jitters from its start on any
	              frame
	Moving step   a step longer than 4 jitters for each frame it spans
	-> In a selection where everything moves, the jitter comes out high and fewer
	   tracks count as motile. Check Jitter_um
	-> A still object's speed is not 0, because of the jitter. That is why the
	   median speed uses the motile tracks only

Results are saved in _FluoroMAP Results, in a folder named for the mask:
_Measurement - Object_Tracking-<mask>/_Object_Tracking-<mask> Results.csv.

An extra file is written only when it has rows. The end-of-run window says which
one was not written and why.

PER TRACK writes two files beside the results. The analysis apps cannot read them:
	_Object_Tracking-<mask> Tracks.csv   a row per track, short ones too:
	  Label (which selection and channel), Track_Number, Lineage_Number,
	  First_Frame, Last_Frame, Frames_Present, Starts_With (Series start,
	  Appeared, Fission, Fusion, Division), Ends_With (Series end, Lost, Fission,
	  Fusion, Division), Parent_Tracks, then TrackMate's track features:
	  Track_Duration_s, Net_Displacement_um (first object to last),
	  Path_Length_um, Max_Distance_From_Start_um, Mean_Speed_um_per_s and
	  Median_Speed_um_per_s (each step's length over its time, a step across
	  missed frames over the frames it spans), Net_Speed_um_per_s,
	  Straightness (net over path), Linearity_of_Forward_Progression (net
	  speed over mean speed), Mean_Turning_Rate_rad_per_s (the angle between
	  two steps in a row over the second's time, a step of no length left
	  out), Gap_Count, Longest_Gap_frames, then Motile_Track and
	  Mean_Object_Area_um2. A track of one object has no speeds (NaN)
	_Object_Tracking-<mask> Events.csv   a row per possible split and merge,
	  counted or not, in frame order: Label, Event_Number, Event_Type, Frame (the
	  first with the pieces), Time_s, Centroid_X_um and Centroid_Y_um (the parent
	  of a fission, or the object a fusion made, in the field), Tracks_Before,
	  Tracks_After, Area_Before_um2 and Area_After_um2 (each piece's mean area
	  over the frames it was linked), Area_Change_Fraction, Event_Counted, and
	  Not_Counted_Reason. An event is not counted when a piece is seen for too few
	  frames (the parent needs 2 before and 2 after, the new or lost piece 3), when
	  the areas differ by more than their spread, when they are the same on every
	  frame (so there is no spread to compare with), or when they vary too much.
	  Predicted motion finds no splits or merges, so it writes no events file. By
	  overlap, every division counts

PER-OBJECT TIME TRACES writes the tracks and events files, and
_Object_Tracking-<mask> Object Traces.csv: a row per track per frame, from its
first frame to its last. Label, Track_Number, Frame, Time_s, Object_Number
(the object's number in the mask on that frame), Centroid_X_um and Centroid_Y_um
(in the field), Step_um (from the frame it was last seen), Moving_Step,
Object_Area_um2, Aspect_Ratio, Solidity, then Mean_Intensity_Channel<n> for each
channel chosen. A frame where the object was missed has Object_Number 0 and NaN.

POSITIONS in the traces and events files are ImageJ's centroids, measured from the
corner of the whole field. The per-object rows of Puncta count T are measured from
the corner of the selection's own crop, so the two differ by the selection's
place in the field. The TrackMate file uses TrackMate's convention, half a pixel
less on each axis. Distances, steps and speeds are the same in all of them.

CELL TRACKING CHALLENGE FILES: Tracking challenge/<condition>/<image>
Selection <n>/ in the measurement's folder, with a label picture per frame
(mask000.tif on, each object numbered by its track) and res_track.txt (track,
first and last frame from 0, parent). The format has no gaps and only one parent.
A gap is written as a new track with the old one as its parent. At a fusion one
track goes on and the other ends. FluoroMAP's own files have both.

TRACKMATE FILE: TrackMate/<condition>/<experiment folder>/<image>
Selection <n>.xml, written with TrackMate. Each object is a spot, with
FluoroMAP's values under their column names.
	-> TrackMate opens the field's prepared image under the tracks, or a blank
	   image of the same size when that image has moved
	-> Each FluoroMAP track is its own TrackMate track, named with its parents
	   ("Track 23, from 5"). The links across a fission or fusion are left out,
	   because CellTracksColab cannot read a track that splits
	-> In CellTracksColab, point the TrackMate notebook at the TrackMate folder.
	   The two folders above each file are its Condition and Repeat
	-> If TrackMate is missing or has changed, the file is not written and the
	   end-of-run window says so. The measurements are not affected

A run does not delete the TrackMate and Tracking challenge files of an earlier run.
The end-of-run window says how many are still there. Delete them before you point
another program at the folder, or it will read them too.

A CHECK PICTURE PER SELECTION, every run: Diagnostics/Object tracking
review/<condition> <selection>.png in the measurement's folder, the tracks
drawn over the series' last frame:
	-The outline is yellow. Each moving track has its own color, a still one is
	 gray, and a step across missed frames is dashed. A dot with the track's
	 number marks where it is on that frame
	-A white diamond is a counted fission or division, a white square a counted
	 fusion, a gray diamond a possible split or merge that was not counted, and a
	 cross the end of a short track
	-On the right, up to three rows of four frames show the first counted split,
	 the first counted fusion, the first gap that was bridged, and, if there is
	 room, the first event not counted, with a sentence on each
	-Preview draws the same picture

PIXEL SIZE. Each series is tracked at its own pixel size when it has one in
microns, and otherwise at the run's. The end-of-run window counts series whose
size differs from the first's and names the first of them. A series whose time
between frames differs from the first's by more than 1% is skipped and named.
Track those in a separate run.

Object_Tracking-<mask> Settings.csv, beside the results file, has the mask, every
setting and fixed rule, the files written and every count. Repeat analysis repeats
a run with the same answers.

The end-of-run window lists what to check: the selections skipped and why, series
not registered, series with no recorded place in the field (their positions are
then measured from the crop's corner), other pixel sizes, and pictures or files
that could not be made. A MISMATCH line means the numbers of selections or rows do
not agree. Do not upload that run's results.

If you applied another experiment's settings with Repeat analysis, every window
opens on them, and you can change them. Anything that does not apply here opens at
its usual default.
