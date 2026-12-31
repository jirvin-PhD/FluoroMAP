FluoroMAP Hub:
FluoroMAP Measurement processing:


Object tracking 3D T follows the objects inside each selection of a time series
with z, through z as well as x and y: puncta, mitochondria, nuclei, or anything
else a Z-stacks + T-series measurement saved as a mask
	-It works like Object tracking, with the same windows, linking, readouts and
	 files. Read README - ObjectTracking T Measurement.txt for what each means.
	 Every distance and speed is in x, y and z, each object has a volume where
	 Object tracking has an area, and the turning rate is the angle between two
	 steps in 3D. What else differs is below
	-It does not find the objects itself. It follows the objects in a saved mask,
	 where each has its own number on each frame: Puncta count 3D T's
	 Puncta_Mask_Channel<n>, Other structure 3D T's <Name>_Mask, Mitochondrial
	 morphology 3D T's Mitochondrial_Mask, Mitochondrial morphology 3D T
	 (Nellie)'s Nellie_Mitochondrial_Mask or Many nuclei 3D T's Many_Nuclei_Mask.
	 Run one of those on these selections first
	-It reads the selections Segmentation and Draw ROIs save for a time series
	 with z when Save full z stacks is On in Setup: Timecourse 3D Selections/ in
	 each condition's folder in _FluoroMAP Results
	-Results are one row per selection. Every value column ends in _3D


A SELECTION TOO LARGE FOR IMAGEJ'S MEMORY IS SKIPPED. The window says how much
memory the largest selection needs, and the end-of-run window names each one left
out with what it needs. To track them, give ImageJ more memory in
Edit > Options > Memory & Threads.

A SERIES SETUP MERGED FROM SEPARATE FILES IS SKIPPED, because it has no frame
interval and so no speed.

THE FRAMES ARE NOT ALIGNED HERE. Setup's drift correction aligns them in x and y
only, and the end-of-run window says how many series were not registered.


Run Object tracking 3D T from the FluoroMAP main menu, with Z-stacks +
T-series chosen as the type of data.

THE WINDOWS are Object tracking's: TRACK WHICH MASK? (masks with planes and
frames), HOW DO THESE OBJECTS MOVE?, then one window with the settings. In it:
	-Subtract field background subtracts each frame's z stack background from the
	 objects' means. It is the most common value outside every outline of the
	 field, over all the planes. It is offered when the first series that can be
	 tracked has it
	-Preview also passes over a selection with a single plane or frame, or with
	 no pixel size in microns

PIXEL SIZE. Every series must have its own pixel size in microns and z step. One
without them is skipped and named, as is one with a single plane or frame. The
window gives the search distance in pixels at the first series' size, and the
end-of-run window counts series at another size.

WHAT DIFFERS IN THE FILES:
	_Object_Tracking 3D T-<mask> Tracks.csv   Object tracking's columns, with
	  _3D on each value and Mean_Object_Volume_um3_3D for the mean area
	_Object_Tracking 3D T-<mask> Events.csv   Centroid_Z_um_3D after the y,
	  Volume_Before_um3_3D, Volume_After_um3_3D and Volume_Change_Fraction_3D.
	  Volumes are compared where Object tracking compares areas
	_Object_Tracking 3D T-<mask> Object Traces.csv   Centroid_X_um_3D,
	  Centroid_Y_um_3D and Centroid_Z_um_3D, Step_um_3D, Moving_Step_3D,
	  Object_Volume_um3_3D, then Mean_Intensity_Channel<n>_3D for each channel
	  chosen, the mean over the object's voxels on that frame. There is no
	  Aspect_Ratio or Solidity

POSITIONS in the traces and events files are ImageJ's centroids through z. X and y
are measured from the corner of the whole field, and z from the stack's first
plane. The TrackMate file uses TrackMate's convention, half a voxel less on each
axis.

CELL TRACKING CHALLENGE FILES are Object tracking's, with each frame a z stack, the
challenge's 3D format.

TRACKMATE FILE. Each spot has its z, and its radius is that of a ball of the
object's volume. TrackMate opens the z stack Setup saved for the field under the
tracks.
	-> That stack is from before drift correction. On a registered series the
	   tracks sit on the registered frames, so they will not line up with it
	-> In TrackMate the volume columns have the unit in the name:
	   Object_Volume_um3_3D (micron^3) and Mean_Object_Volume_um3_3D (micron^3)

A CHECK PICTURE PER SELECTION, every run: Diagnostics/Object tracking 3D T
review/<condition> <selection>.png. It shows each frame's brightest voxel through
the planes, so tracks at different depths are drawn over one another.

Object_Tracking 3D T-<mask> Settings.csv, beside the results file, has everything
Object tracking's has, with the memory the run needed and the selections left out
as too large or unreadable. Repeat analysis repeats a run with the same answers.

If you applied another experiment's settings with Repeat analysis, every window
opens on them, and you can change them. Anything that does not apply here opens at
its usual default.
