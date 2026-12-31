// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// Portions of this file are a Groovy translation of TrackMate
// (https://github.com/trackmate-sc/TrackMate), release 8.1.6, tag TrackMate-8.1.6,
// commit 8ed293d7c4a1e93489e206eef482e04cf3eea77f, from src/main/java/fiji/plugin/trackmate/:
// tracking/overlap/OverlapTracker.java; tracking/jaqaman/SparseLAPFrameToFrameTracker.java,
// SegmentTracker.java, JaqamanLinker.java, costmatrix/LAPJV.java, SparseCostMatrix.java,
// DefaultCostMatrixCreator.java, JaqamanLinkingCostMatrixCreator.java,
// JaqamanSegmentCostMatrixCreator.java, GraphSegmentSplitter.java,
// costfunction/SquareDistCostFunction.java and FeaturePenaltyCostFunction.java;
// tracking/kalman/KalmanTracker.java and CVMKalmanFilter.java; features/edges/EdgeSpeedAnalyzer.java
// and DirectionalChangeAnalyzer.java; features/track/TrackDurationAnalyzer.java,
// TrackSpeedStatisticsAnalyzer.java, TrackMotilityAnalyzer.java and TrackBranchingAnalyzer.java;
// graph/ConvexBranchesDecomposition.java; action/CTCExporter.java. With them, the arithmetic of
// Jama 1.0.3's Matrix and LUDecomposition (public domain), which CVMKalmanFilter calls, and of
// imglib2 8.0.0's Util.percentile and Util.average, which the cost matrices and the track speeds
// call. Those portions:
//
//   TrackMate: your buddy for everyday tracking.
//   Copyright (C) 2010 - 2026 TrackMate developers.
//   This program is free software: you can redistribute it and/or modify it under the terms of the
//   GNU General Public License as published by the Free Software Foundation, either version 3 of
//   the License, or (at your option) any later version. This program is distributed in the hope
//   that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of
//   MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for
//   more details. You should have received a copy of the GNU General Public License along with
//   this program. If not, see <http://www.gnu.org/licenses/gpl-3.0.html>.
//
// The area rule on splits and merges (AREATEST below) re-expresses Mitometer's checkFissionArea.m
// and checkFusionArea.m (https://github.com/aelefebv/Mitometer, commit
// 9d5788ed7ca9908e9c136e469e2f1b8903d1cda0, Source Code/, GPL-3.0; Lefebvre et al., Nat Methods 18,
// 1091, 2021).
//
// CHANGES FROM TRACKMATE 8.1.6. Each is one bit of the changes= argument, all on unless a command
// says otherwise; changes=none, with frames=1 on overlap, is TrackMate 8.1.6's linking.
//   emptyframe  Overlap: an empty frame is a frame, so the sources always move on to the next
//               frame. TrackMate skips a pair with an empty side without moving its sources on
//               (OverlapTracker.process), so an empty first frame stops all linking (its issue
//               #260, fixed on the v9 branch by a87b605, in no release), and a run of empty frames
//               in the middle is bridged frame to frame however long it is. Here, a link across an
//               empty frame comes only from the gap pass, within its frames= limit.
//   single      LAP: an object no frame-to-frame link reached is a segment of one, start and end at
//               once, in every role of the segment step (gap closing, splitting, merging).
//               TrackMate's segments are the frame-to-frame graph's connected sets of 2 or more
//               (GraphSegmentSplitter), so a punctum seen once between two misses can never be
//               bridged: dim, blinking puncta come out as fragments (its issue #125, 2018, where
//               the maintainer gave this as the design).
//   areatest    LAP: Mitometer's rule after the segment step. A split counts only if the parent's
//               mean area before it, less its mean area after, equals the new piece's mean area
//               within the three pieces' combined standard deviation (|pre - (post + new)| <
//               sqrt(sd_pre^2 + sd_post^2 + sd_new^2)), and the product of the three coefficients
//               of variation is under 0.01; a merge is the mirror case (|post - (pre + lost)|). The
//               parent before and after need 2 objects each and the new or lost piece 3, as in
//               Mitometer's code. A split or merge that fails is not linked: the new piece starts a
//               track of its own, the lost piece's track ends. Each piece is its frame-to-frame
//               segment. Mitometer also asks that every frame of each piece be a confident match;
//               LAP's assignments are global and carry no such flag, so that part is not ported.
//               It guards against a thin connection flickering for one frame, which LAP alone
//               reads as a split and a merge. Standard deviations use n - 1, as MATLAB's std does.
//   occlusion   Kalman: the missed frames that end a track are counted since its last match. The
//               docs say "successive"; CVMKalmanFilter counts every miss over the track's life and
//               never resets, so a vesicle that pauses or dims three times is cut, matches between
//               or not.
//   kalmanstart Kalman: every frame from the first with objects is linked, and a track starts only
//               from two consecutive frames. KalmanTracker returns before linking anything when
//               the second frame with objects is the series' last (a series of two frames gets no
//               links), and its first track start joins the first two frames with objects across
//               any empty frames between, as if they were consecutive.
//   speeds      Features: the speeds leave out every link out of a split and into a merge (its
//               source has more than one successor, or its target more than one predecessor). A
//               piece breaking off moves the parent's centroid, which TrackMate's speeds read as
//               motion. Path length, turning rate and the rest keep every link, as TrackMate's do.
//   gapreach    LAP: gap closing across a frame difference of g frames reaches at most link= x g as
//               well as gap= (the cost at or below the square of the smaller). TrackMate gates every
//               gap-closing candidate by gap= alone from a frame difference of 1
//               (JaqamanSegmentCostMatrixCreator), so a segment end and a start on the next frame,
//               too far apart to link frame to frame, are joined as a "gap" with no frame missed,
//               out to gap=: an object moving faster than the link distance stands for is followed
//               anyway, and its step enters the speeds. Found on a real series
//               (11 of 255 one-frame links past link=, up to 1.73 times it). A frame
//               difference of 1 is then held to link=, and a gap over g frames to what the same
//               speed covers in them.
// Not TrackMate's, always so, and outside changes=:
//   - Objects are labels, one object a label a frame, on pixels. Positions are pixel centroids, and
//     overlap's IoU is shared pixels, holes included. TrackMate's label image detector traces each
//     label's outer contour (holes dropped, a label in two pieces two spots), by default smoothed,
//     and its IoU is of those polygons. On a label without holes and in one piece, with smoothing
//     off, the two agree to the last bits, which differ (a polygon's centroid against
//     a pixel mean). So a distance exactly at a limit, as a round number of pixels can be, may
//     fall on either side of it in the two.
//   - On z stacks, TrackMate's label image detector makes a mesh of each 3D label, whose centre and
//     volume are the mesh's; here they are the voxels'. To compare the linkers and not the
//     detector, give TrackMate's own LAP and Kalman trackers the port's objects as 3D spots.
//     TrackMate's overlap tracker reads 2D shapes only; overlap here is on voxels.
//   - Overlap's gap pass (frames= of 2 or more), which TrackMate's overlap tracker does not have.
//   - The cost's feature penalty is the object's area alone, one weight for every step
//     (areapenalty=); TrackMate takes a map of spot features a step. Kalman takes no penalty.
//   - Ties go to the lower frame and label. TrackMate's go to its spot IDs, set in detection
//     order, which its threads interleave, so its own ties are not repeatable.
//   - TrackMate's solver returns no assignment when every row is assigned by column reduction
//     (LAPJV.process, its early return), which its caller would then dereference. Its cost
//     matrices always leave a row free, so it is never reached; the port answers the assignment.
//   - The Cell Tracking Challenge files carry every object: one linked to nothing is a branch of
//     one frame. TrackMate's exporter writes only spots in tracks, and refuses a series with a
//     merge; here a merge is written as the merging branch ending (the link into a spot with
//     more than one predecessor is kept by kind, a frame-to-frame link first, then a gap, a
//     split, a merge, then the lower source).
//   - Where TrackMate's answer depends on its set order, the port's is the lower frame and label:
//     the first and last object of a track (Net_Displacement_um, Max_Distance_From_Start_um), when
//     a track starts or ends on two objects. Sums run in link order, so path length and turning
//     rate can differ from TrackMate's in the last bits.
//
// THE OBJECTS. A 16-bit label stack of one channel, either one plane a frame (z or t, not both) or
// a z stack a frame (planes and frames both, which needs dz=, microns a plane): label N on frame f
// is object N of frame f, as the thresholding programs save their masks (label N = Object_Number
// N, numbered per frame on a time series; the block's OpenSelectionLabels). An object's position
// is its pixel (voxel) centroid, the mean index times um= (microns a pixel) in x and y and times
// dz= in z (0 on one plane a frame); its area its pixel count times um^2 and its radius sqrt(area
// / pi), or on z stacks its volume, the voxel count times um^2 x dz, and the radius of the ball
// of that volume; its time (frame - 1) x s= (seconds a frame). Every distance is in x, y and z, as
// TrackMate's Spot.squareDistanceTo; the area test and the area penalty read the volume on z
// stacks, and overlap's IoU shares voxels plane by plane.
//
// Commands (arguments in fluoromap.tracking.args, a command then key=value fields, "|" between;
// the answer through toString()). Frames in answers count from 1. Each tracker keeps its objects
// and links on the instance, for objects, branches, features, values and ctc after it. Each
// tracker also takes dz=<um a plane>, needed on labels with planes and frames both.
//   overlap|labels=<id>|um=<um a pixel>|s=<s a frame>[|iou=0.1][|frames=2][|changes=all]
//       TrackMate's overlap tracker on pixels: each object of a frame takes the one object of the
//       frame before whose IoU with it is largest and above iou= (strictly), so one object may
//       feed two (a division) but none takes two. Then, when frames= is 2 or more, the gap pass:
//       each end (an object with no successor) and each start (no predecessor) frames 2 to
//       frames= apart, IoU above iou=, joined largest IoU first, each end and start once.
//   lap|labels=|um=|s=|link=<um>[|gap=0][|frames=2][|split=0][|merge=0][|areapenalty=0][|changes=all]
//       Jaqaman's two steps as TrackMate's sparse LAP tracker. Frame to frame: cost (d x P)^2, d
//       the distance in microns, P = 1 + 1.5 x areapenalty x |a - b| / ((a + b) / 2) on the two
//       areas (P = 1 with no penalty), a candidate below link^2 (strictly); "no link" costs 1.05 x
//       the largest candidate cost. Then over the segments: gap closing from a segment's end to a
//       start 1 to frames= frames later within gap= microns (with gapreach, also within link= x
//       the frames between them), merging from an end into the middle
//       of a segment on the next frame within merge=, splitting from a middle to a start on the
//       next frame within split= (each "within" at or below its square, as TrackMate's); "no
//       link" costs 1.05 x the 90th percentile of every candidate cost (the cost sorted, the
//       value at round((n - 1) x 0.9)). 0 turns a step off. Both steps are solved by TrackMate's
//       sparse Jonker-Volgenant solver, ported line for line.
//   kalman|labels=|um=|s=|start=<um>|search=<um>[|frames=2][|changes=all]
//       TrackMate's Kalman tracker: constant velocity in x, y and z, a frame the time step, the
//       process noise search / 3 in position and velocity, the measurement noise the mean radius
//       of the objects on the second frame with objects / 10, the initial covariance
//       Double.MIN_NORMAL. Each frame, every track's prediction is assigned to the objects within
//       search= (the cost the squared distance, "no link" 1.05 x the largest); a track missed
//       more than frames= times ends; and a track starts from two consecutive frames' objects
//       no track took, within start= (same rule), its first velocity their difference.
//   each tracker answers
//       OK|<objects>|<links>
//       <frame>,<label>,<frame>,<label>,<kind>        a link, earlier first, sorted; kind is
//                                                     link (frame to frame), gap, split or merge
//   links
//       the last tracker's links again, as it answered them
//   objects[|gaps=cut]
//       OK|<objects>, then Frame,Object_Number,Track,Branch,X_um,Y_um,Object_Area_um2,Radius_um and
//       a row an object. A track is a connected set of objects and links, numbered from 1 by its
//       earliest object (frame, then label); an object linked to nothing is a track of its own.
//       The radius is sqrt(area / pi), TrackMate's spot RADIUS for a label (SpotRoi.radius), so
//       these rows and the links are TrackMate's spots and edges without another pass over the
//       labels (with POSITION_T = (Frame - 1) x s=). On z stacks the columns are
//       Frame,Object_Number,Track,Branch,X_um,Y_um,Object_Volume_um3,Radius_um,Z_um
//   branches[|gaps=cut]
//       OK|<branches>, then Branch,Track,First_Frame,Last_Frame,Parent_Branch,Object_Count,
//       Starts_With,Ends_With and a row a branch. The branch cut is TrackMate's
//       ConvexBranchesDecomposition with middle links forbidden: a link is cut when its source has
//       more than one successor or its target more than one predecessor, and, with gaps=cut
//       (gaps=keep to keep them), when it skips a frame. Branches are numbered by their first
//       object; the parent is the branch before a cut link into the first object, 0 with none or
//       with two (a merge). Starts_With: start, split, merge, gap; Ends_With: end, split, merge,
//       gap.
//   features
//       OK|<tracks>|<columns>, then the header and a row a track of 2 or more objects (a track of
//       one has none, as in TrackMate): Track, First_Frame, Last_Frame, Object_Count,
//       Track_Duration_s (TRACK_DURATION), Net_Displacement_um (TRACK_DISPLACEMENT, first object
//       to last), Path_Length_um (TOTAL_DISTANCE_TRAVELED), Max_Distance_From_Start_um
//       (MAX_DISTANCE_TRAVELED, from the first object only), Mean_Speed_um_per_s,
//       Median_Speed_um_per_s (TrackMate's sorted[n / 2], the upper middle for an even count),
//       Min_Speed_um_per_s, Max_Speed_um_per_s, Speed_SD_um_per_s (n - 1), each link's speed its
//       length over its time, a gap's the mean over the gap; Straightness (CONFINEMENT_RATIO),
//       Net_Speed_um_per_s (MEAN_STRAIGHT_LINE_SPEED), Linearity_of_Forward_Progression,
//       Mean_Turning_Rate_rad_per_s (MEAN_DIRECTIONAL_CHANGE_RATE: per link whose source has one
//       predecessor, the angle between the two steps over the link's time), Gap_Count,
//       Longest_Gap_frames (missed frames), then by tracker: overlap Divisions; lap
//       Fission_Events, Fusion_Events (NUMBER_SPLITS, NUMBER_MERGES: objects with more than one
//       later, or earlier, neighbour and at most one the other way); kalman none.
//   ctc|labels=<id>|folder=<path>
//       The Cell Tracking Challenge result files into folder (made if missing): mask000.tif and
//       on (mask0000.tif past 999 frames), 16-bit, each object's pixels its branch number, and
//       res_track.txt, a line a branch, "L B E P": branch, first and last frame from 0, parent
//       (0 for none). Branches as branches|gaps=cut, after the merge rule above. The labels must
//       be the last tracker's. On z stacks each frame's file is a z stack of its planes (the
//       challenge's 3D masks). OK|<branches>|<frames>
//   values|labels=<id>|image=<id>[|slots=<c>[,<c>...]][|shape=1]
//       Every object of the last tracker, in its order: OK|<objects>|<slots>, then a line an object,
//       <Aspect_Ratio>,<Solidity>,<mean of each slot>. The labels must be the last tracker's, the
//       image their width, height, planes and frames, each slot a channel's place in it from 1.
//       shape=1 on one plane a frame gives the object's Aspect_Ratio and Solidity as getValue gives
//       them on its label made a selection (NaN otherwise); each slot's mean over its pixels
//       (voxels) on its frame is getValue("Mean")'s on that selection (the method's comment).
//   nop   OK|
// Numbers in answers are Double.toString's, which parseFloat reads back exactly.
//
// Reached as the other helpers are: from FluoroMAP-helpers.jar by the block's CompiledLoad, kept in
// ImageJ's property store (fluoromap.tracking.obj), called through call() with the arguments in
// fluoromap.tracking.args, by Object tracking and Object tracking 3D T (their TrackingCall).
//
// @CompileStatic; no array subscripts in the per-pixel and per-object loops (readPlane, objectsOf,
// sharePairs, hashAdd, hashGrow, pairsOut, bestSources, gapPass, linkFrames, segmentStep,
// segCandidates, jaqaman, rankOf, buildFull, colReduce, transfer, augRows, augment, kalmanRun,
// kalmanFrame, kfPredict, kfUpdate, mul, inverse, areaTest, pieceStats, adjacency, trackOf,
// trackFeatures, speedStats, cutBranches, paintFrame, tallyPlane, placePlane, gather16, gather8,
// gather32, shapeOf): Groovy 4 compiles a[i] to INVOKEDYNAMIC even when static (IJM Book of Laws,
// Performance). After any edit, check with ASM's Textifier that they hold none, and that the links
// have not moved.
import groovy.transform.CompileStatic
import ij.ImagePlus
import ij.ImageStack
import ij.WindowManager
import ij.gui.Roi
import ij.io.FileSaver
import ij.measure.Calibration
import ij.measure.Measurements
import ij.measure.ResultsTable
import ij.plugin.filter.Analyzer
import ij.plugin.filter.ThresholdToSelection
import ij.process.ByteProcessor
import ij.process.FloatProcessor
import ij.process.ImageProcessor
import ij.process.ImageStatistics
import ij.process.ShortProcessor
import java.nio.ByteBuffer
import java.nio.DoubleBuffer
import java.nio.FloatBuffer
import java.nio.IntBuffer
import java.nio.LongBuffer
import java.nio.ShortBuffer
import java.util.Arrays

@CompileStatic
class FluoroMapTracking {

	static final String ARGS = "fluoromap.tracking.args"

	// The changes from TrackMate 8.1.6, a bit each (the header)
	static final int EMPTYFRAME = 1
	static final int SINGLE = 2
	static final int AREATEST = 4
	static final int OCCLUSION = 8
	static final int KALMANSTART = 16
	static final int SPEEDS = 32
	static final int GAPREACH = 64
	static final int ALL = 127

	// Link kinds
	static final int LINK = 0
	static final int GAP = 1
	static final int SPLIT = 2
	static final int MERGE = 3

	// The objects of the last tracker, in frame then label order
	int nObj = 0
	int nFrames = 0
	// Planes a frame (1 for one plane a frame) and microns a plane
	int nZ = 1
	double dz = 0d
	int width = 0
	int height = 0
	IntBuffer oFrame = IntBuffer.allocate(0)
	IntBuffer oLabel = IntBuffer.allocate(0)
	IntBuffer oCount = IntBuffer.allocate(0)
	DoubleBuffer oX = DoubleBuffer.allocate(0)
	DoubleBuffer oY = DoubleBuffer.allocate(0)
	DoubleBuffer oZ = DoubleBuffer.allocate(0)
	DoubleBuffer oArea = DoubleBuffer.allocate(0)
	DoubleBuffer oRadius = DoubleBuffer.allocate(0)
	DoubleBuffer oT = DoubleBuffer.allocate(0)
	IntBuffer fStart = IntBuffer.allocate(0)
	IntBuffer fCount = IntBuffer.allocate(0)
	// Its links
	Ints lSrc = new Ints()
	Ints lDst = new Ints()
	Ints lKind = new Ints()
	String tracker = ""
	int changes = ALL
	double um = 1d
	double sec = 1d
	boolean ready = false

	// Working space, kept between calls
	IntBuffer tCount = IntBuffer.allocate(65536)
	LongBuffer tSumX = LongBuffer.allocate(65536)
	LongBuffer tSumY = LongBuffer.allocate(65536)
	LongBuffer tSumZ = LongBuffer.allocate(65536)
	IntBuffer lutA = filled(65536, -1)
	IntBuffer lutB = filled(65536, -1)
	LongBuffer hKey = LongBuffer.allocate(1024)
	IntBuffer hVal = IntBuffer.allocate(1024)
	int hMask = 1023
	int hUsed = 0
	// The pairs sharePairs found: object of the first plane, of the second, pixels shared
	Ints pA = new Ints()
	Ints pB = new Ints()
	Ints pN = new Ints()

	// A growable int list, read and written through a buffer
	static class Ints {
		int[] a = new int[16]
		IntBuffer b = IntBuffer.wrap(a)
		int n = 0
		void add(int v) {
			if (n == a.length) {
				a = Arrays.copyOf(a, a.length * 2)
				b = IntBuffer.wrap(a)
			}
			b.put(n, v)
			n++
		}
		int get(int i) {
			return b.get(i)
		}
		void set(int i, int v) {
			b.put(i, v)
		}
		void clear() {
			n = 0
		}
	}

	// A growable double list
	static class Dbls {
		double[] a = new double[16]
		DoubleBuffer b = DoubleBuffer.wrap(a)
		int n = 0
		void add(double v) {
			if (n == a.length) {
				a = Arrays.copyOf(a, a.length * 2)
				b = DoubleBuffer.wrap(a)
			}
			b.put(n, v)
			n++
		}
		double get(int i) {
			return b.get(i)
		}
		void clear() {
			n = 0
		}
	}

	static IntBuffer filled(int n, int v) {
		int[] a = new int[n]
		Arrays.fill(a, v)
		return IntBuffer.wrap(a)
	}

	String toString() {
		String a = System.getProperty(ARGS)
		if (a == null) return "FluoroMAP tracking (no arguments set)"
		System.clearProperty(ARGS)
		try {
			String[] t = a.split("\\|", -1)
			Map<String, String> kv = new HashMap<String, String>()
			for (int i = 1; i < t.length; i++) {
				String f = t[i]
				int e = f.indexOf("=")
				if (e <= 0) return "ERROR|not key=value [" + f + "]"
				kv.put(f.substring(0, e).trim(), f.substring(e + 1).trim())
			}
			String c = t[0].trim()
			if (c == "nop") return "OK|"
			if (c == "overlap") return overlap(kv)
			if (c == "lap") return lap(kv)
			if (c == "kalman") return kalman(kv)
			if (c == "objects") return objects(kv)
			if (c == "links") return ready ? linksAnswer() : "ERROR|no tracker has run"
			if (c == "branches") return branches(kv)
			if (c == "features") return features()
			if (c == "ctc") return ctc(kv)
			if (c == "values") return values(kv)
			return "ERROR|unknown command [" + a + "]"
		} catch (Throwable e) {
			return "ERROR|" + e
		}
	}

	static double need(Map<String, String> kv, String k) {
		String v = kv.get(k)
		if (v == null || v.isEmpty()) throw new IllegalArgumentException("missing " + k + "=")
		return Double.parseDouble(v)
	}

	static double opt(Map<String, String> kv, String k, double dflt) {
		String v = kv.get(k)
		if (v == null || v.isEmpty()) return dflt
		return Double.parseDouble(v)
	}

	static int changesOf(String v) {
		if (v == null || v.isEmpty() || v == "all") return ALL
		if (v == "none") return 0
		int m = 0
		for (String s : v.split(",")) {
			String w = s.trim()
			if (w == "emptyframe") m |= EMPTYFRAME
			else if (w == "single") m |= SINGLE
			else if (w == "areatest") m |= AREATEST
			else if (w == "occlusion") m |= OCCLUSION
			else if (w == "kalmanstart") m |= KALMANSTART
			else if (w == "speeds") m |= SPEEDS
			else if (w == "gapreach") m |= GAPREACH
			else throw new IllegalArgumentException("unknown change [" + w + "]")
		}
		return m
	}

	// ------------------------------------------------------------------ the objects

	/* Reads the label stack into the objects: frame, label, pixel (voxel) count, centroid in
	 * microns, area (volume), radius, time. One channel, and one plane a frame, or with planes and
	 * frames both a z stack a frame, which needs dz= (microns a plane). null when it is fine, or
	 * what is wrong
	 */
	String load(Map<String, String> kv) {
		ready = false
		int id = (int) need(kv, "labels")
		ImagePlus imp = WindowManager.getImage(id)
		if (imp == null) return "no label image " + id
		if (imp.getBitDepth() != 16) return "the labels are not 16-bit"
		if (imp.getNChannels() != 1) return "the labels are not one channel"
		um = need(kv, "um")
		sec = need(kv, "s")
		if (!(um > 0d) || !(sec > 0d)) return "um= and s= must be above 0"
		nZ = (imp.getNSlices() > 1 && imp.getNFrames() > 1) ? imp.getNSlices() : 1
		dz = 0d
		if (nZ > 1) {
			dz = need(kv, "dz")
			if (!(dz > 0d)) return "dz= must be above 0"
		}
		changes = changesOf(kv.get("changes"))
		ImageStack st = imp.getStack()
		nFrames = st.getSize().intdiv(nZ)
		width = imp.getWidth()
		height = imp.getHeight()
		Ints fr = new Ints(), lab = new Ints(), cnt = new Ints()
		Dbls xs = new Dbls(), ys = new Dbls(), zs = new Dbls()
		int[] fs = new int[nFrames]
		int[] fc = new int[nFrames]
		IntBuffer FS = IntBuffer.wrap(fs), FC = IntBuffer.wrap(fc)
		for (int f = 0; f < nFrames; f++) {
			int top = 0
			for (int z = 0; z < nZ; z++) {
				ShortBuffer P = plane(st, f, z)
				top = Math.max(top, readPlane(P, width, height, z))
			}
			FS.put(f, fr.n)
			objectsOf(f, top, fr, lab, cnt, xs, ys, zs)
			FC.put(f, fr.n - FS.get(f))
		}
		nObj = fr.n
		int m = Math.max(nObj, 1)
		oFrame = IntBuffer.wrap(Arrays.copyOf(fr.a, m))
		oLabel = IntBuffer.wrap(Arrays.copyOf(lab.a, m))
		oCount = IntBuffer.wrap(Arrays.copyOf(cnt.a, m))
		oX = DoubleBuffer.wrap(Arrays.copyOf(xs.a, m))
		oY = DoubleBuffer.wrap(Arrays.copyOf(ys.a, m))
		oZ = DoubleBuffer.wrap(Arrays.copyOf(zs.a, m))
		oArea = DoubleBuffer.allocate(m)
		oRadius = DoubleBuffer.allocate(m)
		oT = DoubleBuffer.allocate(m)
		measures()
		fStart = FS
		fCount = FC
		lSrc = new Ints()
		lDst = new Ints()
		lKind = new Ints()
		return null
	}

	// Plane z of frame f's pixels (the one cast, kept out of the loops)
	ShortBuffer plane(ImageStack st, int f, int z) {
		return ShortBuffer.wrap((short[]) st.getPixels(f * nZ + z + 1))
	}

	// One plane's pixel count and coordinate sums per label, its plane z; the highest label
	int readPlane(ShortBuffer P, int w, int h, int z) {
		int top = 0
		int i = 0
		for (int y = 0; y < h; y++) {
			for (int x = 0; x < w; x++) {
				int v = P.get(i) & 0xffff
				i++
				if (v == 0) continue
				tCount.put(v, tCount.get(v) + 1)
				tSumX.put(v, tSumX.get(v) + x)
				tSumY.put(v, tSumY.get(v) + y)
				tSumZ.put(v, tSumZ.get(v) + z)
				if (v > top) top = v
			}
		}
		return top
	}

	// The labels present on frame f, lowest first, as objects; the tallies cleared
	void objectsOf(int f, int top, Ints fr, Ints lab, Ints cnt, Dbls xs, Dbls ys, Dbls zs) {
		for (int v = 1; v <= top; v++) {
			int c = tCount.get(v)
			if (c == 0) continue
			fr.add(f)
			lab.add(v)
			cnt.add(c)
			xs.add(um * ((double) tSumX.get(v) / (double) c))
			ys.add(um * ((double) tSumY.get(v) / (double) c))
			zs.add(dz * ((double) tSumZ.get(v) / (double) c))
			tCount.put(v, 0)
			tSumX.put(v, 0L)
			tSumY.put(v, 0L)
			tSumZ.put(v, 0L)
		}
	}

	/* An object's area (pixels x um^2) and the radius of the disc of that area, TrackMate's spot
	 * RADIUS for a label; on a z stack its volume (voxels x um^2 x dz) and the radius of the ball
	 * of that volume
	 */
	void measures() {
		double cell = nZ > 1 ? um * um * dz : um * um
		for (int o = 0; o < nObj; o++) {
			double a = ((double) oCount.get(o)) * cell
			oArea.put(o, a)
			oRadius.put(o, nZ > 1 ? Math.pow(3d * a / (4d * Math.PI), 1d / 3d) : Math.sqrt(a / Math.PI))
			oT.put(o, ((double) oFrame.get(o)) * sec)
		}
	}

	// TrackMate's Spot.squareDistanceTo: dx^2 + dy^2 + dz^2 summed in that order from 0 (z 0 on one plane a frame)
	double sqd(int a, int b) {
		double s = 0d
		double dx = oX.get(a) - oX.get(b)
		s += dx * dx
		double dy = oY.get(a) - oY.get(b)
		s += dy * dy
		double dz = oZ.get(a) - oZ.get(b)
		s += dz * dz
		return s
	}

	/* SquareDistCostFunction, or FeaturePenaltyCostFunction with the area alone: d2 (MIN_NORMAL
	 * when 0) x P x P, P = 1 + w x 1.5 x |a - b| / ((a + b) / 2)
	 */
	double cost(int a, int b, double w) {
		double d1 = sqd(a, b)
		double d2 = (d1 == 0d) ? Double.MIN_NORMAL : d1
		if (w == 0d) return d2
		double pen = 1d
		double fa = oArea.get(a), fb = oArea.get(b)
		double nd = (fa == -fb) ? 0d : Math.abs(fa - fb) / ((fa + fb) / 2d)
		if (!Double.isNaN(nd)) pen += w * 1.5d * nd
		return d2 * pen * pen
	}

	void addLink(int a, int b, int kind) {
		lSrc.add(a)
		lDst.add(b)
		lKind.add(kind)
	}

	void setLut(IntBuffer lut, int f, int v) {
		int s = fStart.get(f), e = s + fCount.get(f)
		for (int o = s; o < e; o++) lut.put(oLabel.get(o), v < 0 ? -1 : o)
	}

	// ------------------------------------------------------------------ shared pixels

	/* Every pair of a label on frame fa and one on frame fb sharing pixels (voxels, plane z with
	 * plane z), as objects, into pA, pB and pN, sorted by the second frame's object then the first's
	 */
	void sharePairs(ImageStack st, int fa, int fb) {
		hashClear()
		int n = width * height
		long run = -1L
		int len = 0
		for (int z = 0; z < nZ; z++) {
			ShortBuffer A = plane(st, fa, z)
			ShortBuffer B = plane(st, fb, z)
			for (int i = 0; i < n; i++) {
				int a = A.get(i) & 0xffff
				int b = B.get(i) & 0xffff
				long k = (a == 0 || b == 0) ? -1L : ((((long) a) << 16) | (long) b)
				if (k != run) {
					if (run >= 0L) hashAdd(run, len)
					run = k
					len = 0
				}
				len++
			}
		}
		if (run >= 0L) hashAdd(run, len)
		setLut(lutA, fa, 0)
		setLut(lutB, fb, 0)
		pairsOut(fStart.get(fa), fCount.get(fa), fStart.get(fb))
		setLut(lutA, fa, -1)
		setLut(lutB, fb, -1)
	}

	void hashClear() {
		int cap = hMask + 1
		for (int i = 0; i < cap; i++) hKey.put(i, 0L)
		hUsed = 0
	}

	void hashAdd(long k, int c) {
		if (2 * (hUsed + 1) > hMask + 1) hashGrow()
		int i = (int) ((k * 0x9E3779B97F4A7C15L) >>> 40) & hMask
		while (true) {
			long h = hKey.get(i)
			if (h == k) {
				hVal.put(i, hVal.get(i) + c)
				return
			}
			if (h == 0L) {
				hKey.put(i, k)
				hVal.put(i, c)
				hUsed++
				return
			}
			i = (i + 1) & hMask
		}
	}

	void hashGrow() {
		int cap = hMask + 1
		LongBuffer oK = hKey
		IntBuffer oV = hVal
		hKey = LongBuffer.allocate(cap * 2)
		hVal = IntBuffer.allocate(cap * 2)
		hMask = cap * 2 - 1
		hUsed = 0
		for (int i = 0; i < cap; i++) {
			long k = oK.get(i)
			if (k != 0L) hashAdd(k, oV.get(i))
		}
	}

	// The hash's pairs in order: the second plane's object, then the first's (each counted within
	// its frame, so the key stays under 2^33 and the slot fits the low 24 bits)
	void pairsOut(int a0, int na, int b0) {
		int cap = hMask + 1
		if (cap > 0xffffff) throw new IllegalStateException("too many label pairs between two frames")
		long[] keys = new long[Math.max(hUsed, 1)]
		LongBuffer K = LongBuffer.wrap(keys)
		int m = 0
		for (int i = 0; i < cap; i++) {
			long k = hKey.get(i)
			if (k == 0L) continue
			int a = lutA.get((int) (k >>> 16)) - a0
			int b = lutB.get((int) (k & 0xffffL)) - b0
			long key = ((long) b) * (long) (na + 1) + (long) a
			K.put(m, (key << 24) | (long) i)
			m++
		}
		Arrays.sort(keys, 0, m)
		pA.clear()
		pB.clear()
		pN.clear()
		for (int j = 0; j < m; j++) {
			long q = K.get(j)
			int slot = (int) (q & 0xffffffL)
			long k = hKey.get(slot)
			pA.add(lutA.get((int) (k >>> 16)))
			pB.add(lutB.get((int) (k & 0xffffL)))
			pN.add(hVal.get(slot))
		}
	}

	// ------------------------------------------------------------------ overlap

	String overlap(Map<String, String> kv) {
		String e = load(kv)
		if (e != null) return "ERROR|" + e
		double minIoU = opt(kv, "iou", 0.1d)
		int frames = (int) opt(kv, "frames", 2d)
		ImageStack st = WindowManager.getImage((int) need(kv, "labels")).getStack()
		tracker = "overlap"
		/* OverlapTracker.process: frame pairs in order; a pair with an empty side is skipped, and
		 * TrackMate keeps its sources (emptyframe moves them on)
		 */
		int sf = 0
		for (int tf = 1; tf < nFrames; tf++) {
			if (fCount.get(sf) == 0 || fCount.get(tf) == 0) {
				if ((changes & EMPTYFRAME) != 0) sf = tf
				continue
			}
			sharePairs(st, sf, tf)
			bestSources(minIoU)
			sf = tf
		}
		if (frames >= 2) gapPass(st, minIoU, frames)
		return finish()
	}

	/* FindBestSourceTask, for every target: the source of largest IoU above the minimum, the first
	 * of equals; pairs sharing no pixel are not candidates
	 */
	void bestSources(double minIoU) {
		int j = 0
		while (j < pA.n) {
			int t = pB.get(j)
			double ct = (double) oCount.get(t)
			double maxIoU = minIoU
			int best = -1
			while (j < pA.n && pB.get(j) == t) {
				int s = pA.get(j)
				double inter = (double) pN.get(j)
				double union = ((double) oCount.get(s)) + ct - inter
				double iou = inter / union
				if (iou > maxIoU) {
					maxIoU = iou
					best = s
				}
				j++
			}
			if (best >= 0) addLink(best, t, LINK)
		}
	}

	/* The gap pass, FluoroMAP's: ends (no successor) and starts (no predecessor) 2 to frames apart,
	 * IoU above the minimum, joined largest IoU first, then lower end, then lower start
	 */
	void gapPass(ImageStack st, double minIoU, int frames) {
		int[] succ = new int[nObj + 1]
		int[] pred = new int[nObj + 1]
		IntBuffer S = IntBuffer.wrap(succ), P = IntBuffer.wrap(pred)
		for (int k = 0; k < lSrc.n; k++) {
			S.put(lSrc.get(k), S.get(lSrc.get(k)) + 1)
			P.put(lDst.get(k), P.get(lDst.get(k)) + 1)
		}
		Ints cE = new Ints(), cS = new Ints()
		Dbls cI = new Dbls()
		for (int fs = 2; fs < nFrames; fs++) {
			if (!hasWhere(P, fs, 0)) continue
			for (int fe = Math.max(0, fs - frames); fe <= fs - 2; fe++) {
				if (!hasWhere(S, fe, 0)) continue
				sharePairs(st, fe, fs)
				for (int j = 0; j < pA.n; j++) {
					int a = pA.get(j), b = pB.get(j)
					if (S.get(a) != 0 || P.get(b) != 0) continue
					double inter = (double) pN.get(j)
					double iou = inter / (((double) oCount.get(a)) + ((double) oCount.get(b)) - inter)
					if (iou > minIoU) {
						cE.add(a)
						cS.add(b)
						cI.add(iou)
					}
				}
			}
		}
		// Largest IoU first, then the lower end, then the lower start, each end and start once
		while (true) {
			int best = -1
			for (int k = 0; k < cE.n; k++) {
				int a = cE.get(k), b = cS.get(k)
				if (S.get(a) != 0 || P.get(b) != 0) continue
				if (best < 0) {
					best = k
					continue
				}
				double d = cI.get(k) - cI.get(best)
				if (d > 0d || (d == 0d && (a < cE.get(best) || (a == cE.get(best) && b < cS.get(best))))) best = k
			}
			if (best < 0) break
			int a = cE.get(best), b = cS.get(best)
			addLink(a, b, GAP)
			S.put(a, 1)
			P.put(b, 1)
		}
	}

	// Whether frame f holds an object whose count in C is v
	boolean hasWhere(IntBuffer C, int f, int v) {
		int s = fStart.get(f), e = s + fCount.get(f)
		for (int o = s; o < e; o++) if (C.get(o) == v) return true
		return false
	}

	// ------------------------------------------------------------------ LAP

	String lap(Map<String, String> kv) {
		String e = load(kv)
		if (e != null) return "ERROR|" + e
		double link = need(kv, "link")
		double gap = opt(kv, "gap", 0d)
		int frames = (int) opt(kv, "frames", 2d)
		double split = opt(kv, "split", 0d)
		double merge = opt(kv, "merge", 0d)
		double w = opt(kv, "areapenalty", 0d)
		tracker = "lap"
		// SparseLAPFrameToFrameTracker: each pair of consecutive frames with objects on both
		for (int f = 0; f + 1 < nFrames; f++) {
			if (fCount.get(f) > 0 && fCount.get(f + 1) > 0) linkFrames(f, f + 1, link * link, w)
		}
		// SegmentTracker
		if (gap > 0d || split > 0d || merge > 0d) segmentStep(gap, frames, split, merge, w, link)
		if ((changes & AREATEST) != 0) areaTest()
		return finish()
	}

	// JaqamanLinkingCostMatrixCreator then JaqamanLinker, one frame pair: candidates under thr
	void linkFrames(int f0, int f1, double thr, double w) {
		Ints cs = new Ints(), ct = new Ints()
		Dbls cc = new Dbls()
		int s0 = fStart.get(f0), s1 = s0 + fCount.get(f0)
		int t0 = fStart.get(f1), t1 = t0 + fCount.get(f1)
		for (int s = s0; s < s1; s++) {
			for (int t = t0; t < t1; t++) {
				double c = cost(s, t, w)
				if (c < thr) {
					cs.add(s)
					ct.add(t)
					cc.add(c)
				}
			}
		}
		Ints won = new Ints()
		jaqaman(cs, ct, cc, 1d, won)
		for (int k = 0; k < won.n; k++) {
			int c = won.get(k)
			addLink(cs.get(c), ct.get(c), LINK)
		}
	}

	/* The segment step: GraphSegmentSplitter's starts, ends and middles of the frame-to-frame
	 * chains (with single, an unlinked object is a segment of one), then
	 * JaqamanSegmentCostMatrixCreator's candidates, solved at the 90th percentile; link is the
	 * frame-to-frame distance, which gapreach holds gap closing to per frame spanned
	 */
	void segmentStep(double gap, int frames, double split, double merge, double w, double link) {
		int[] nx = new int[nObj + 1]
		int[] pv = new int[nObj + 1]
		Arrays.fill(nx, -1)
		Arrays.fill(pv, -1)
		IntBuffer NX = IntBuffer.wrap(nx), PV = IntBuffer.wrap(pv)
		for (int k = 0; k < lSrc.n; k++) {
			NX.put(lSrc.get(k), lDst.get(k))
			PV.put(lDst.get(k), lSrc.get(k))
		}
		// Role of each object: 1 start, 2 end, 3 both (a segment of one), 4 middle, 0 none
		int[] role = new int[nObj + 1]
		IntBuffer R = IntBuffer.wrap(role)
		for (int o = 0; o < nObj; o++) {
			boolean p = PV.get(o) >= 0, n = NX.get(o) >= 0
			int r = 0
			if (!p && n) r = 1
			else if (p && !n) r = 2
			else if (p && n) r = 4
			else if ((changes & SINGLE) != 0) r = 3
			R.put(o, r)
		}
		Ints cs = new Ints(), ct = new Ints(), ck = new Ints()
		Dbls cc = new Dbls()
		segCandidates(R, gap > 0d, gap * gap, frames, merge > 0d, merge * merge, split > 0d, split * split, w, link, cs, ct, ck, cc)
		Ints won = new Ints()
		jaqaman(cs, ct, cc, 0.9d, won)
		for (int k = 0; k < won.n; k++) {
			int c = won.get(k)
			addLink(cs.get(c), ct.get(c), ck.get(c))
		}
	}

	void segCandidates(IntBuffer R, boolean gc, double gThr, int frames, boolean mg, double mThr, boolean sp, double sThr, double w,
			double link, Ints cs, Ints ct, Ints ck, Dbls cc) {
		boolean reach = (changes & GAPREACH) != 0
		for (int e = 0; e < nObj; e++) {
			int re = R.get(e)
			if (re != 2 && re != 3) continue
			int fe = oFrame.get(e)
			// Gap closing: segment starts 1 to frames later
			if (gc) {
				for (int f = fe + 1; f <= fe + frames && f < nFrames; f++) {
					// gapreach: no further than the frame-to-frame distance for each frame spanned
					double thr = gThr
					if (reach) {
						double r = link * (double) (f - fe)
						if (r * r < thr) thr = r * r
					}
					int s0 = fStart.get(f), s1 = s0 + fCount.get(f)
					for (int s = s0; s < s1; s++) {
						int rs = R.get(s)
						if (rs != 1 && rs != 3) continue
						double c = cost(e, s, w)
						if (c > thr) continue
						cs.add(e)
						ct.add(s)
						ck.add(GAP)
						cc.add(c)
					}
				}
			}
			// Merging: middles on the next frame
			if (mg && fe + 1 < nFrames) {
				int s0 = fStart.get(fe + 1), s1 = s0 + fCount.get(fe + 1)
				for (int m = s0; m < s1; m++) {
					if (R.get(m) != 4) continue
					double c = cost(e, m, w)
					if (c > mThr) continue
					cs.add(e)
					ct.add(m)
					ck.add(MERGE)
					cc.add(c)
				}
			}
		}
		// Splitting: from middles to starts on the next frame
		if (!sp) return
		for (int m = 0; m < nObj; m++) {
			if (R.get(m) != 4) continue
			int fm = oFrame.get(m)
			if (fm + 1 >= nFrames) continue
			int s0 = fStart.get(fm + 1), s1 = s0 + fCount.get(fm + 1)
			for (int s = s0; s < s1; s++) {
				int rs = R.get(s)
				if (rs != 1 && rs != 3) continue
				double c = cost(m, s, w)
				if (c > sThr) continue
				cs.add(m)
				ct.add(s)
				ck.add(SPLIT)
				cc.add(c)
			}
		}
	}

	/* JaqamanLinker with DefaultCostMatrixCreator: the candidates (source cs, target ct, cost cc)
	 * as the top-left of the cost matrix, rows the distinct sources and columns the distinct
	 * targets each in ascending order; "no link" (top right, bottom left) factor 1.05 x the
	 * largest cost (percentile 1) or the cost at that percentile; the bottom right the transpose
	 * of the top left, every cost the smaller of the two "no link" costs. The candidates the
	 * solver assigns, row by row, into won
	 */
	void jaqaman(Ints cs, Ints ct, Dbls cc, double percentile, Ints won) {
		int n = cs.n
		if (n == 0) return
		int[] rows = distinctSorted(cs)
		int[] cols = distinctSorted(ct)
		int nR = rows.length, nC = cols.length
		if (n > 0xffffff || ((long) nR) * (long) nC >= (1L << 39)) throw new IllegalStateException("too many candidates for one assignment")
		// Each candidate's row and column, then the candidates in (row, column) order
		long[] key = new long[n]
		LongBuffer K = LongBuffer.wrap(key)
		rankOf(cs, ct, rows, cols, nC, n, K)
		Arrays.sort(key)
		double alt = 1.05d * altBase(cc, percentile)
		SparseCM full = buildFull(K, n, nR, nC, cc, alt)
		int[] x = lapjv(full)
		IntBuffer X = IntBuffer.wrap(x)
		for (int i = 0; i < nR; i++) {
			int j = X.get(i)
			if (j < nC) won.add(candidateAt(K, n, i, j, nC))
		}
	}

	static int[] distinctSorted(Ints v) {
		int[] a = Arrays.copyOf(v.a, v.n)
		Arrays.sort(a)
		int m = 0
		IntBuffer A = IntBuffer.wrap(a)
		for (int i = 0; i < a.length; i++) {
			if (i == 0 || A.get(i) != A.get(m - 1)) {
				A.put(m, A.get(i))
				m++
			}
		}
		return Arrays.copyOf(a, m)
	}

	// Each candidate's key: (row x nC + column) << 24 | the candidate
	static void rankOf(Ints cs, Ints ct, int[] rows, int[] cols, int nC, int n, LongBuffer K) {
		for (int k = 0; k < n; k++) {
			int r = Arrays.binarySearch(rows, cs.get(k))
			int c = Arrays.binarySearch(cols, ct.get(k))
			long rc = ((long) r) * (long) nC + (long) c
			K.put(k, (rc << 24) | (long) k)
		}
	}

	static int candidateAt(LongBuffer K, int n, int i, int j, int nC) {
		long rc = ((long) i) * (long) nC + (long) j
		int lo = 0, hi = n - 1
		while (lo <= hi) {
			int mid = (lo + hi) >>> 1
			long v = K.get(mid) >>> 24
			if (v < rc) lo = mid + 1
			else if (v > rc) hi = mid - 1
			else return (int) (K.get(mid) & 0xffffffL)
		}
		throw new IllegalStateException("no candidate at " + i + "," + j)
	}

	/* DefaultCostMatrixCreator.computeAlternativeCosts: imglib2's Util.max for percentile 1, else
	 * Util.percentile: the value at min(n - 1, max(0, round((n - 1) x p))) of the sorted costs
	 */
	static double altBase(Dbls cc, double percentile) {
		int n = cc.n
		if (percentile == 1d) {
			double m = cc.get(0)
			for (int i = 0; i < n; i++) {
				double v = cc.get(i)
				if (v > m) m = v
			}
			return m
		}
		double[] s = Arrays.copyOf(cc.a, n)
		Arrays.sort(s)
		int pos = Math.min(n - 1, Math.max(0, (int) Math.round(((double) (n - 1)) * percentile)))
		return DoubleBuffer.wrap(s).get(pos)
	}

	// A sparse cost matrix as TrackMate's SparseCostMatrix holds it: cc, kk, number, start
	static class SparseCM {
		int nRows
		int nCols
		double[] cc
		int[] kk
		int[] number
		int[] start
	}

	/* The full matrix of JaqamanLinker: [tl tr; bl br], tl the candidates (columns sorted in each
	 * row), tr and bl diagonal at alt, br tl's transpose at alt (the smaller "no link" cost)
	 */
	SparseCM buildFull(LongBuffer K, int n, int nR, int nC, Dbls cc, double alt) {
		int N = nR + nC
		int card = 2 * n + nR + nC
		SparseCM m = new SparseCM()
		m.nRows = N
		m.nCols = N
		m.cc = new double[card]
		m.kk = new int[card]
		m.number = new int[N]
		m.start = new int[N]
		DoubleBuffer CC = DoubleBuffer.wrap(m.cc)
		IntBuffer KK = IntBuffer.wrap(m.kk), NUM = IntBuffer.wrap(m.number), ST = IntBuffer.wrap(m.start)
		// The columns' rows, for the transpose
		int[] colN = new int[nC]
		IntBuffer CN = IntBuffer.wrap(colN)
		int pos = 0
		int k = 0
		for (int r = 0; r < nR; r++) {
			ST.put(r, pos)
			int c0 = pos
			while (k < n && Math.floorDiv(K.get(k) >>> 24, (long) nC) == (long) r) {
				long q = K.get(k)
				int c = (int) ((q >>> 24) % (long) nC)
				int cand = (int) (q & 0xffffffL)
				KK.put(pos, c)
				CC.put(pos, cc.get(cand))
				CN.put(c, CN.get(c) + 1)
				pos++
				k++
			}
			KK.put(pos, nC + r)
			CC.put(pos, alt)
			pos++
			NUM.put(r, pos - c0)
		}
		// Bottom rows: (c, alt) then (nC + r, alt) for each r with a candidate in column c, r rising
		int[] colAt = new int[nC]
		IntBuffer CA = IntBuffer.wrap(colAt)
		int p2 = pos
		for (int c = 0; c < nC; c++) {
			ST.put(nR + c, p2)
			NUM.put(nR + c, 1 + CN.get(c))
			KK.put(p2, c)
			CC.put(p2, alt)
			CA.put(c, p2 + 1)
			p2 += 1 + CN.get(c)
		}
		for (int r = 0; r < nR; r++) {
			int s = ST.get(r), e = s + NUM.get(r) - 1
			for (int q = s; q < e; q++) {
				int c = KK.get(q)
				int at = CA.get(c)
				KK.put(at, nC + r)
				CC.put(at, alt)
				CA.put(c, at + 1)
			}
		}
		return m
	}

	/* TrackMate's LAPJV.process, the sparse Jonker-Volgenant solver: column reduction, reduction
	 * transfer, two passes of augmenting row reduction, augmentation. The row assignments
	 */
	static int[] lapjv(SparseCM cm) {
		int nR = cm.nRows, nC = cm.nCols
		int[] x = new int[nR]
		int[] y = new int[nC]
		double[] v = new double[nC]
		int[] col = new int[nC]
		int[] free = new int[nR]
		IntBuffer X = IntBuffer.wrap(x), Y = IntBuffer.wrap(y), COL = IntBuffer.wrap(col), FREE = IntBuffer.wrap(free)
		DoubleBuffer V = DoubleBuffer.wrap(v)
		DoubleBuffer CC = DoubleBuffer.wrap(cm.cc)
		IntBuffer KK = IntBuffer.wrap(cm.kk), NUM = IntBuffer.wrap(cm.number), ST = IntBuffer.wrap(cm.start)
		for (int j = 0; j < nC; j++) COL.put(j, j)
		colReduce(nR, nC, X, Y, V, CC, KK, NUM, ST)
		int f = transfer(nR, X, V, FREE, CC, KK, NUM, ST)
		if (f > 0) {
			for (int count = 0; count < 2; count++) f = augRows(f, X, Y, V, FREE, CC, KK, NUM, ST)
			augment(f, nC, X, Y, V, COL, FREE, cm, CC, KK, NUM, ST)
		}
		int[] out = new int[nR]
		IntBuffer O = IntBuffer.wrap(out)
		for (int i = 0; i < nR; i++) O.put(i, X.get(i) - 1)
		return out
	}

	static void colReduce(int nR, int nC, IntBuffer X, IntBuffer Y, DoubleBuffer V, DoubleBuffer CC, IntBuffer KK, IntBuffer NUM, IntBuffer ST) {
		for (int j = 0; j < nC; j++) V.put(j, Double.MAX_VALUE)
		for (int i = 0; i < nR; i++) {
			int e = ST.get(i) + NUM.get(i)
			for (int k = ST.get(i); k < e; k++) {
				int j = KK.get(k)
				if (CC.get(k) < V.get(j)) {
					V.put(j, CC.get(k))
					Y.put(j, i + 1)
				}
			}
		}
		for (int j = nC - 1; j >= 0; j--) {
			int i = Y.get(j) - 1
			if (X.get(i) == 0) {
				X.put(i, j + 1)
			} else {
				if (X.get(i) > 0) X.put(i, -X.get(i))
				Y.put(j, 0)
			}
		}
	}

	static int transfer(int nR, IntBuffer X, DoubleBuffer V, IntBuffer FREE, DoubleBuffer CC, IntBuffer KK, IntBuffer NUM, IntBuffer ST) {
		int f = 0
		for (int i = 0; i < nR; i++) {
			int xi = X.get(i)
			if (xi == 0) {
				FREE.put(f, i)
				f++
				continue
			} else if (xi < 0) {
				X.put(i, -xi)
			} else {
				int j1 = xi - 1
				double min = Double.MAX_VALUE
				int e = ST.get(i) + NUM.get(i)
				for (int k = ST.get(i); k < e; k++) {
					int j = KK.get(k)
					if (j != j1) {
						if (CC.get(k) - V.get(j) < min) min = CC.get(k) - V.get(j)
					}
				}
				V.put(j1, V.get(j1) - min)
			}
		}
		return f
	}

	static int augRows(int f0, IntBuffer X, IntBuffer Y, DoubleBuffer V, IntBuffer FREE, DoubleBuffer CC, IntBuffer KK, IntBuffer NUM, IntBuffer ST) {
		int k = 0
		int f = 0
		while (k < f0) {
			int i = FREE.get(k)
			k++
			double v0 = Double.MAX_VALUE
			int j0 = 0, j1 = -1
			double vj = Double.MAX_VALUE
			int e = ST.get(i) + NUM.get(i)
			for (int kj = ST.get(i); kj < e; kj++) {
				int j = KK.get(kj)
				double h = CC.get(kj) - V.get(j)
				if (h < vj) {
					if (h > v0) {
						vj = h
						j1 = j
					} else {
						vj = v0
						v0 = h
						j1 = j0
						j0 = j
					}
				}
			}
			int i0 = Y.get(j0) - 1
			if (v0 < vj) {
				V.put(j0, V.get(j0) - (vj - v0))
			} else {
				if (i0 >= 0) {
					j0 = j1
					i0 = Y.get(j1) - 1
				}
			}
			if (i0 >= 0) {
				if (v0 < vj) {
					k--
					FREE.put(k, i0)
				} else {
					FREE.put(f, i0)
					f++
				}
			}
			X.put(i, j0 + 1)
			Y.put(j0, i + 1)
		}
		return f
	}

	static void augment(int f0, int nC, IntBuffer X, IntBuffer Y, DoubleBuffer V, IntBuffer COL, IntBuffer FREE, SparseCM cm,
			DoubleBuffer CC, IntBuffer KK, IntBuffer NUM, IntBuffer ST) {
		double[] d = new double[nC]
		int[] pred = new int[nC]
		DoubleBuffer D = DoubleBuffer.wrap(d)
		IntBuffer PRED = IntBuffer.wrap(pred)
		int[] kka = cm.kk
		for (int f = 0; f < f0; f++) {
			int i1 = FREE.get(f)
			int low = 0, up = 0
			for (int j = 0; j < nC; j++) D.put(j, Double.MAX_VALUE)
			int e1 = ST.get(i1) + NUM.get(i1)
			for (int k = ST.get(i1); k < e1; k++) {
				int j = KK.get(k)
				D.put(j, CC.get(k) - V.get(j))
				PRED.put(j, i1)
			}
			int last = 0
			int i = 0
			int j = -1
			double min = Double.MAX_VALUE
			boolean found = false
			while (true) {
				last = low
				min = D.get(COL.get(up))
				up++
				for (int k = up; k < nC; k++) {
					j = COL.get(k)
					double h = D.get(j)
					if (h <= min) {
						if (h < min) {
							up = low
							min = h
						}
						COL.put(k, COL.get(up))
						COL.put(up, j)
						up++
					}
				}
				for (int h = low; h < up; h++) {
					j = COL.get(h)
					if (Y.get(j) == 0) {
						found = true
						break
					}
				}
				if (found) break
				while (true) {
					int j1 = COL.get(low)
					low++
					i = Y.get(j1) - 1
					int kj1 = Arrays.binarySearch(kka, ST.get(i), ST.get(i) + NUM.get(i), j1)
					if (kj1 >= 0) {
						double u1 = CC.get(kj1) - V.get(j1) - min
						for (int k = up; k < nC; k++) {
							j = COL.get(k)
							int kj = Arrays.binarySearch(kka, ST.get(i), ST.get(i) + NUM.get(i), j)
							if (kj < 0) continue
							double h = CC.get(kj) - V.get(j) - u1
							if (h < D.get(j)) {
								D.put(j, h)
								PRED.put(j, i)
								if (h == min) {
									if (Y.get(j) == 0) {
										found = true
										break
									}
									COL.put(k, COL.get(up))
									COL.put(up, j)
									up++
								}
							}
						}
						if (found) break
					}
					if (low == up) break
				}
				if (found) break
				if (low != up) break
			}
			for (int k = 0; k < last; k++) {
				int j0 = COL.get(k)
				V.put(j0, V.get(j0) + D.get(j0) - min)
			}
			while (true) {
				i = PRED.get(j)
				Y.put(j, i + 1)
				int k = j
				j = X.get(i) - 1
				X.put(i, k + 1)
				if (i1 == i) break
			}
		}
	}

	// ------------------------------------------------------------------ the area test

	/* Mitometer's checkFissionArea and checkFusionArea on each split and merge link, each piece
	 * its frame-to-frame segment; a link that fails is removed
	 */
	void areaTest() {
		int[] nx = new int[nObj + 1]
		int[] pv = new int[nObj + 1]
		Arrays.fill(nx, -1)
		Arrays.fill(pv, -1)
		IntBuffer NX = IntBuffer.wrap(nx), PV = IntBuffer.wrap(pv)
		for (int k = 0; k < lSrc.n; k++) {
			if (lKind.get(k) != LINK) continue
			NX.put(lSrc.get(k), lDst.get(k))
			PV.put(lDst.get(k), lSrc.get(k))
		}
		Ints keep = new Ints()
		double[] st = new double[9]
		DoubleBuffer S = DoubleBuffer.wrap(st)
		for (int k = 0; k < lSrc.n; k++) {
			int kind = lKind.get(k)
			boolean ok = true
			if (kind == SPLIT) {
				int m = lSrc.get(k), s = lDst.get(k)
				// Parent before: its segment up to m; after: past m; new: s's segment
				ok = pieceStats(PV, NX, m, true, S, 0) >= 2 && pieceStats(PV, NX, NX.get(m), false, S, 3) >= 2
				ok = ok && pieceStats(PV, NX, s, false, S, 6) >= 3
				if (ok) ok = areaRule(S, false)
			} else if (kind == MERGE) {
				int e = lSrc.get(k), m = lDst.get(k)
				ok = pieceStats(PV, NX, PV.get(m), true, S, 0) >= 2 && pieceStats(PV, NX, m, false, S, 3) >= 2
				ok = ok && pieceStats(PV, NX, e, true, S, 6) >= 3
				if (ok) ok = areaRule(S, true)
			}
			if (ok) keep.add(k)
		}
		Ints a = new Ints(), b = new Ints(), c = new Ints()
		for (int i = 0; i < keep.n; i++) {
			int k = keep.get(i)
			a.add(lSrc.get(k))
			b.add(lDst.get(k))
			c.add(lKind.get(k))
		}
		lSrc = a
		lDst = b
		lKind = c
	}

	/* The areas of a segment piece: from object o backwards to the segment's start (back) or
	 * forwards to its end; count, mean (nanmean), sd (n - 1) into S at off, off+1, off+2
	 */
	int pieceStats(IntBuffer PV, IntBuffer NX, int o, boolean back, DoubleBuffer S, int off) {
		int n = 0
		double sum = 0d
		int p = o
		while (p >= 0) {
			sum += oArea.get(p)
			n++
			p = back ? PV.get(p) : NX.get(p)
		}
		double mean = sum / (double) n
		double ss = 0d
		p = o
		while (p >= 0) {
			double d = oArea.get(p) - mean
			ss += d * d
			p = back ? PV.get(p) : NX.get(p)
		}
		S.put(off, (double) n)
		S.put(off + 1, mean)
		S.put(off + 2, n > 1 ? Math.sqrt(ss / (double) (n - 1)) : Double.NaN)
		return n
	}

	// pre at 0, post at 3, the new or lost piece at 6
	static boolean areaRule(DoubleBuffer S, boolean fusion) {
		double pre = S.get(1), post = S.get(4), piece = S.get(7)
		double sPre = S.get(2), sPost = S.get(5), sPiece = S.get(8)
		double diff = fusion ? Math.abs(post - (pre + piece)) : Math.abs(pre - (post + piece))
		double sd = Math.sqrt(sPre * sPre + sPost * sPost + sPiece * sPiece)
		double cv = (sPost / post) * (sPre / pre) * (sPiece / piece)
		if (Double.isNaN(cv)) cv = Double.POSITIVE_INFINITY
		return diff < sd * 1d && cv < 0.01d
	}

	// ------------------------------------------------------------------ Kalman

	// A track's filter: state X (6), covariance P (36), prediction XP (6), its object, misses
	int kfN = 0
	DoubleBuffer kX = DoubleBuffer.allocate(0)
	DoubleBuffer kP = DoubleBuffer.allocate(0)
	DoubleBuffer kXP = DoubleBuffer.allocate(0)
	IntBuffer kSpot = IntBuffer.allocate(0)
	IntBuffer kMiss = IntBuffer.allocate(0)
	// The filter's matrices, CVMKalmanFilter's: A, H, Q, R, and working space
	DoubleBuffer mA = DoubleBuffer.allocate(36)
	DoubleBuffer mAT = DoubleBuffer.allocate(36)
	DoubleBuffer mH = DoubleBuffer.allocate(18)
	DoubleBuffer mHT = DoubleBuffer.allocate(18)
	DoubleBuffer mQ = DoubleBuffer.allocate(36)
	DoubleBuffer mR = DoubleBuffer.allocate(9)
	DoubleBuffer w1 = DoubleBuffer.allocate(36)
	DoubleBuffer w2 = DoubleBuffer.allocate(36)
	DoubleBuffer w3 = DoubleBuffer.allocate(36)
	DoubleBuffer w4 = DoubleBuffer.allocate(36)
	DoubleBuffer w5 = DoubleBuffer.allocate(36)
	DoubleBuffer wLU = DoubleBuffer.allocate(36)
	DoubleBuffer wCol = DoubleBuffer.allocate(6)
	IntBuffer wPiv = IntBuffer.allocate(6)

	String kalman(Map<String, String> kv) {
		String e = load(kv)
		if (e != null) return "ERROR|" + e
		double start = need(kv, "start")
		double search = need(kv, "search")
		int frames = (int) opt(kv, "frames", 2d)
		tracker = "kalman"
		kalmanRun(search, frames, start)
		return finish()
	}

	/* KalmanTracker.process. TrackMate: the first frame with objects, the next frame with objects
	 * (returning, nothing linked, when either is the last frame), then every frame from that second
	 * one; with kalmanstart, every frame after the first with objects
	 */
	void kalmanRun(double search, int maxGap, double start) {
		double maxCost = search * search
		double maxInitialCost = start * start
		int first = 0
		while (first < nFrames && fCount.get(first) == 0) first++
		if (first >= nFrames - 1) return
		int second = first + 1
		while (second < nFrames && fCount.get(second) == 0) second++
		if (second >= nFrames) return
		boolean fixed = (changes & KALMANSTART) != 0
		if (!fixed && second == nFrames - 1) return
		double posStd = search / 3d
		double velStd = search / 3d
		double meanRadius = 0d
		int s0 = fStart.get(second), s1 = s0 + fCount.get(second)
		for (int o = s0; o < s1; o++) meanRadius += oRadius.get(o)
		meanRadius /= (double) fCount.get(second)
		double measStd = meanRadius / 10d
		kfSetup(posStd, velStd, measStd)
		Ints active = new Ints()
		// The objects of the previous frame no link reached
		Ints prevOrphans = new Ints()
		int from = fixed ? first + 1 : second
		addRange(prevOrphans, first)
		for (int f = from; f < nFrames; f++) {
			active = kalmanFrame(f, active, prevOrphans, maxCost, maxInitialCost, maxGap, posStd, velStd, measStd)
		}
	}

	void addRange(Ints to, int f) {
		int s = fStart.get(f), e = s + fCount.get(f)
		for (int o = s; o < e; o++) to.add(o)
	}

	/* One frame of KalmanTracker: predictions assigned to the measurements, then new tracks from
	 * the previous frame's orphans to this frame's, then the missed tracks; prevOrphans becomes
	 * this frame's orphans. The tracks still running
	 */
	Ints kalmanFrame(int f, Ints active, Ints prevOrphans, double maxCost, double maxInitialCost, int maxGap,
			double posStd, double velStd, double measStd) {
		int m0 = fStart.get(f), m1 = m0 + fCount.get(f)
		int[] taken = new int[Math.max(m1 - m0, 1)]
		IntBuffer TK = IntBuffer.wrap(taken)
		int[] matched = new int[Math.max(active.n, 1)]
		IntBuffer MT = IntBuffer.wrap(matched)
		for (int i = 0; i < active.n; i++) kfPredict(active.get(i))
		if (active.n > 0 && m1 > m0) {
			Ints cs = new Ints(), ct = new Ints()
			Dbls cc = new Dbls()
			for (int i = 0; i < active.n; i++) {
				int kf = active.get(i)
				for (int t = m0; t < m1; t++) {
					double c = predCost(kf, t)
					if (c < maxCost) {
						cs.add(i)
						ct.add(t)
						cc.add(c)
					}
				}
			}
			Ints won = new Ints()
			jaqaman(cs, ct, cc, 1d, won)
			for (int k = 0; k < won.n; k++) {
				int c = won.get(k)
				int i = cs.get(c), t = ct.get(c)
				int kf = active.get(i)
				addLink(kSpot.get(kf), t, LINK)
				kfUpdate(kf, t)
				kSpot.put(kf, t)
				if ((changes & OCCLUSION) != 0) kMiss.put(kf, 0)
				TK.put(t - m0, 1)
				MT.put(i, 1)
			}
		}
		Ints orphans = new Ints()
		for (int t = m0; t < m1; t++) if (TK.get(t - m0) == 0) orphans.add(t)
		Ints born = new Ints()
		if (prevOrphans.n > 0 && orphans.n > 0) {
			Ints cs = new Ints(), ct = new Ints()
			Dbls cc = new Dbls()
			for (int i = 0; i < prevOrphans.n; i++) {
				int s = prevOrphans.get(i)
				for (int j = 0; j < orphans.n; j++) {
					int t = orphans.get(j)
					double c = cost(s, t, 0d)
					if (c < maxInitialCost) {
						cs.add(s)
						ct.add(t)
						cc.add(c)
					}
				}
			}
			Ints won = new Ints()
			jaqaman(cs, ct, cc, 1d, won)
			for (int k = 0; k < won.n; k++) {
				int c = won.get(k)
				int s = cs.get(c), t = ct.get(c)
				int kf = kfNew(s, t, posStd, velStd, measStd)
				born.add(kf)
				addLink(s, t, LINK)
				TK.put(t - m0, 1)
			}
		}
		prevOrphans.clear()
		for (int t = m0; t < m1; t++) if (TK.get(t - m0) == 0) prevOrphans.add(t)
		// The tracks missed this frame
		Ints next = new Ints()
		for (int i = 0; i < active.n; i++) {
			int kf = active.get(i)
			if (MT.get(i) == 0) {
				kMiss.put(kf, kMiss.get(kf) + 1)
				for (int q = 0; q < 6; q++) kX.put(kf * 6 + q, kXP.get(kf * 6 + q))
				if (kMiss.get(kf) > maxGap) continue
			}
			next.add(kf)
		}
		for (int i = 0; i < born.n; i++) next.add(born.get(i))
		return next
	}

	// The squared distance from filter kf's prediction to object t (SquareDistCostFunction)
	double predCost(int kf, int t) {
		double s = 0d
		double dx = kXP.get(kf * 6) - oX.get(t)
		s += dx * dx
		double dy = kXP.get(kf * 6 + 1) - oY.get(t)
		s += dy * dy
		double dz = kXP.get(kf * 6 + 2) - oZ.get(t)
		s += dz * dz
		return (s == 0d) ? Double.MIN_NORMAL : s
	}

	void kfSetup(double posStd, double velStd, double measStd) {
		int cap = Math.max(nObj, 1)
		kfN = 0
		kX = DoubleBuffer.allocate(cap * 6)
		kXP = DoubleBuffer.allocate(cap * 6)
		kP = DoubleBuffer.allocate(cap * 36)
		kSpot = IntBuffer.allocate(cap)
		kMiss = IntBuffer.allocate(cap)
		for (int i = 0; i < 36; i++) {
			mA.put(i, 0d)
			mQ.put(i, 0d)
		}
		for (int i = 0; i < 6; i++) mA.put(i * 6 + i, 1d)
		for (int i = 0; i < 3; i++) mA.put(i * 6 + 3 + i, 1d)
		transpose(mA, 6, 6, mAT)
		for (int i = 0; i < 18; i++) mH.put(i, 0d)
		for (int i = 0; i < 3; i++) mH.put(i * 6 + i, 1d)
		transpose(mH, 3, 6, mHT)
		for (int i = 0; i < 3; i++) {
			mQ.put(i * 6 + i, posStd * posStd)
			mQ.put((3 + i) * 6 + 3 + i, velStd * velStd)
		}
		for (int i = 0; i < 9; i++) mR.put(i, 0d)
		for (int i = 0; i < 3; i++) mR.put(i * 3 + i, 1d * (measStd * measStd))
	}

	// CVMKalmanFilter's constructor from KalmanTracker.estimateInitialState: the second spot's
	// position and its difference from the first; P = I x Double.MIN_NORMAL
	int kfNew(int s, int t, double posStd, double velStd, double measStd) {
		int kf = kfN
		kfN++
		int o = kf * 6
		kX.put(o, oX.get(t))
		kX.put(o + 1, oY.get(t))
		kX.put(o + 2, oZ.get(t))
		kX.put(o + 3, oX.get(t) - oX.get(s))
		kX.put(o + 4, oY.get(t) - oY.get(s))
		kX.put(o + 5, oZ.get(t) - oZ.get(s))
		int p = kf * 36
		for (int i = 0; i < 36; i++) kP.put(p + i, 0d * Double.MIN_NORMAL)
		for (int i = 0; i < 6; i++) kP.put(p + i * 6 + i, 1d * Double.MIN_NORMAL)
		kSpot.put(kf, t)
		kMiss.put(kf, 0)
		return kf
	}

	// predict(): Xp = A X; P = A (P A') + Q
	void kfPredict(int kf) {
		mul(mA, 0, 6, 6, kX, kf * 6, 1, kXP, kf * 6)
		mul(kP, kf * 36, 6, 6, mAT, 0, 6, w1, 0)
		mul(mA, 0, 6, 6, w1, 0, 6, w2, 0)
		for (int i = 0; i < 36; i++) kP.put(kf * 36 + i, w2.get(i) + mQ.get(i))
	}

	/* update(Xm): TEMP = H (P H') + R; K = (P H') inverse(TEMP); X = Xp + K (Xm - H Xp);
	 * P = (I - K H) P
	 */
	void kfUpdate(int kf, int t) {
		int po = kf * 36, xo = kf * 6
		mul(kP, po, 6, 6, mHT, 0, 3, w1, 0)            // P H', 6 x 3
		mul(mH, 0, 3, 6, w1, 0, 3, w2, 0)              // H (P H'), 3 x 3
		for (int i = 0; i < 9; i++) w2.put(i, w2.get(i) + mR.get(i))
		inverse(w2, 3, w3)                             // TEMP^-1, 3 x 3
		mul(kP, po, 6, 6, mHT, 0, 3, w1, 0)            // P H' again
		mul(w1, 0, 6, 3, w3, 0, 3, w4, 0)              // K, 6 x 3
		mul(mH, 0, 3, 6, kXP, xo, 1, w5, 0)            // H Xp, 3 x 1
		w5.put(0, oX.get(t) - w5.get(0))
		w5.put(1, oY.get(t) - w5.get(1))
		w5.put(2, oZ.get(t) - w5.get(2))
		mul(w4, 0, 6, 3, w5, 0, 1, w1, 0)              // K (Xm - H Xp), 6 x 1
		for (int i = 0; i < 6; i++) kX.put(xo + i, kXP.get(xo + i) + w1.get(i))
		mul(w4, 0, 6, 3, mH, 0, 6, w2, 0)              // K H, 6 x 6
		for (int i = 0; i < 6; i++) {
			for (int j = 0; j < 6; j++) {
				double id = (i == j) ? 1d : 0d
				w3.put(i * 6 + j, id - w2.get(i * 6 + j))
			}
		}
		mul(w3, 0, 6, 6, kP, po, 6, w2, 0)
		for (int i = 0; i < 36; i++) kP.put(po + i, w2.get(i))
	}

	/* Jama's Matrix.times: C (m x p) = A (m x n) B (n x p), each element summed from 0 over k in
	 * order; row-major, at offsets
	 */
	static void mul(DoubleBuffer A, int ao, int m, int n, DoubleBuffer B, int bo, int p, DoubleBuffer C, int co) {
		for (int j = 0; j < p; j++) {
			for (int i = 0; i < m; i++) {
				double s = 0d
				for (int k = 0; k < n; k++) s += A.get(ao + i * n + k) * B.get(bo + k * p + j)
				C.put(co + i * p + j, s)
			}
		}
	}

	static void transpose(DoubleBuffer A, int m, int n, DoubleBuffer T) {
		for (int i = 0; i < m; i++) {
			for (int j = 0; j < n; j++) T.put(j * m + i, A.get(i * n + j))
		}
	}

	// Jama's LUDecomposition(A).solve(identity): the inverse of the n x n A into out
	void inverse(DoubleBuffer A, int n, DoubleBuffer out) {
		DoubleBuffer LU = wLU, colj = wCol
		IntBuffer piv = wPiv
		for (int i = 0; i < n * n; i++) LU.put(i, A.get(i))
		for (int i = 0; i < n; i++) piv.put(i, i)
		for (int j = 0; j < n; j++) {
			for (int i = 0; i < n; i++) colj.put(i, LU.get(i * n + j))
			for (int i = 0; i < n; i++) {
				int kmax = Math.min(i, j)
				double s = 0d
				for (int k = 0; k < kmax; k++) s += LU.get(i * n + k) * colj.get(k)
				colj.put(i, colj.get(i) - s)
				LU.put(i * n + j, colj.get(i))
			}
			int p = j
			for (int i = j + 1; i < n; i++) {
				if (Math.abs(colj.get(i)) > Math.abs(colj.get(p))) p = i
			}
			if (p != j) {
				for (int k = 0; k < n; k++) {
					double t = LU.get(p * n + k)
					LU.put(p * n + k, LU.get(j * n + k))
					LU.put(j * n + k, t)
				}
				int k = piv.get(p)
				piv.put(p, piv.get(j))
				piv.put(j, k)
			}
			if (j < n && LU.get(j * n + j) != 0d) {
				for (int i = j + 1; i < n; i++) LU.put(i * n + j, LU.get(i * n + j) / LU.get(j * n + j))
			}
		}
		for (int j = 0; j < n; j++) {
			if (LU.get(j * n + j) == 0d) throw new RuntimeException("Matrix is singular.")
		}
		for (int i = 0; i < n; i++) {
			for (int j = 0; j < n; j++) out.put(i * n + j, piv.get(i) == j ? 1d : 0d)
		}
		for (int k = 0; k < n; k++) {
			for (int i = k + 1; i < n; i++) {
				for (int j = 0; j < n; j++) out.put(i * n + j, out.get(i * n + j) - out.get(k * n + j) * LU.get(i * n + k))
			}
		}
		for (int k = n - 1; k >= 0; k--) {
			for (int j = 0; j < n; j++) out.put(k * n + j, out.get(k * n + j) / LU.get(k * n + k))
			for (int i = 0; i < k; i++) {
				for (int j = 0; j < n; j++) out.put(i * n + j, out.get(i * n + j) - out.get(k * n + j) * LU.get(i * n + k))
			}
		}
	}

	// ------------------------------------------------------------------ the answer

	// The links sorted, the answer written
	String finish() {
		int n = lSrc.n
		long[] key = new long[Math.max(n, 1)]
		LongBuffer K = LongBuffer.wrap(key)
		long m = (long) nObj + 1L
		for (int k = 0; k < n; k++) K.put(k, (((long) lSrc.get(k)) * m + (long) lDst.get(k)) * 4L + (long) lKind.get(k))
		Arrays.sort(key, 0, n)
		Ints a = new Ints(), b = new Ints(), c = new Ints()
		for (int k = 0; k < n; k++) {
			long q = K.get(k)
			long st = q >>> 2
			a.add((int) Math.floorDiv(st, m))
			b.add((int) (st % m))
			c.add((int) (q & 3L))
		}
		lSrc = a
		lDst = b
		lKind = c
		ready = true
		return linksAnswer()
	}

	// The kept links, sorted, as a tracker answers them
	String linksAnswer() {
		int n = lSrc.n
		StringBuilder sb = new StringBuilder(32 + 24 * n)
		sb.append("OK|").append(nObj).append('|').append(n)
		for (int k = 0; k < n; k++) {
			int s = lSrc.get(k), t = lDst.get(k)
			sb.append('\n').append(oFrame.get(s) + 1).append(',').append(oLabel.get(s)).append(',')
			sb.append(oFrame.get(t) + 1).append(',').append(oLabel.get(t)).append(',').append(kindName(lKind.get(k)))
		}
		return sb.toString()
	}

	static String kindName(int k) {
		if (k == LINK) return "link"
		if (k == GAP) return "gap"
		if (k == SPLIT) return "split"
		return "merge"
	}

	// ------------------------------------------------------------------ the graph

	// Successors and predecessors of each object as offsets into lists, from links whose bit in use is set
	static class Adj {
		int[] sN
		int[] sAt
		int[] sL
		int[] pN
		int[] pAt
		int[] pL
	}

	// use: 1 for each link in use, or null for every link
	Adj adjacency(IntBuffer use) {
		Adj g = new Adj()
		g.sN = new int[nObj + 1]
		g.pN = new int[nObj + 1]
		g.sAt = new int[nObj + 1]
		g.pAt = new int[nObj + 1]
		IntBuffer SN = IntBuffer.wrap(g.sN), PN = IntBuffer.wrap(g.pN), SA = IntBuffer.wrap(g.sAt), PA = IntBuffer.wrap(g.pAt)
		int n = lSrc.n
		int used = 0
		for (int k = 0; k < n; k++) {
			if (use != null && use.get(k) == 0) continue
			SN.put(lSrc.get(k), SN.get(lSrc.get(k)) + 1)
			PN.put(lDst.get(k), PN.get(lDst.get(k)) + 1)
			used++
		}
		int s = 0, p = 0
		for (int o = 0; o < nObj; o++) {
			SA.put(o, s)
			PA.put(o, p)
			s += SN.get(o)
			p += PN.get(o)
		}
		SA.put(nObj, s)
		PA.put(nObj, p)
		g.sL = new int[Math.max(used, 1)]
		g.pL = new int[Math.max(used, 1)]
		IntBuffer SL = IntBuffer.wrap(g.sL), PL = IntBuffer.wrap(g.pL)
		int[] fs = Arrays.copyOf(g.sAt, nObj + 1), fp = Arrays.copyOf(g.pAt, nObj + 1)
		IntBuffer FS = IntBuffer.wrap(fs), FP = IntBuffer.wrap(fp)
		for (int k = 0; k < n; k++) {
			if (use != null && use.get(k) == 0) continue
			int a = lSrc.get(k), b = lDst.get(k)
			SL.put(FS.get(a), k)
			FS.put(a, FS.get(a) + 1)
			PL.put(FP.get(b), k)
			FP.put(b, FP.get(b) + 1)
		}
		return g
	}

	// Each object's track, numbered from 1 by its earliest object; links in use only
	int[] trackOf(IntBuffer use) {
		int[] parent = new int[nObj + 1]
		IntBuffer P = IntBuffer.wrap(parent)
		for (int o = 0; o < nObj; o++) P.put(o, o)
		for (int k = 0; k < lSrc.n; k++) {
			if (use != null && use.get(k) == 0) continue
			int a = root(P, lSrc.get(k)), b = root(P, lDst.get(k))
			if (a < b) P.put(b, a)
			else if (b < a) P.put(a, b)
		}
		int[] tr = new int[nObj + 1]
		IntBuffer T = IntBuffer.wrap(tr)
		int next = 0
		for (int o = 0; o < nObj; o++) {
			int r = root(P, o)
			if (r == o) {
				next++
				T.put(o, next)
			} else {
				T.put(o, T.get(r))
			}
		}
		return tr
	}

	static int root(IntBuffer P, int o) {
		int r = o
		while (P.get(r) != r) r = P.get(r)
		int q = o
		while (P.get(q) != r) {
			int nq = P.get(q)
			P.put(q, r)
			q = nq
		}
		return r
	}

	/* The branch cut: a link cut when its source has more than one successor, its target more
	 * than one predecessor, or (gaps) it skips a frame. Each object's branch, numbered from 1 by
	 * its first object, into br; each branch's parent, first and last object, object count and
	 * how it starts and ends, into the lists
	 */
	int cutBranches(IntBuffer use, boolean cutGaps, int[] br, Ints bParent, Ints bFirst, Ints bLast, Ints bCount, Ints bStart, Ints bEnd) {
		Adj g = adjacency(use)
		IntBuffer SN = IntBuffer.wrap(g.sN), PN = IntBuffer.wrap(g.pN), SA = IntBuffer.wrap(g.sAt), PA = IntBuffer.wrap(g.pAt)
		IntBuffer SL = IntBuffer.wrap(g.sL), PL = IntBuffer.wrap(g.pL)
		IntBuffer B = IntBuffer.wrap(br)
		for (int o = 0; o < nObj; o++) B.put(o, 0)
		int nb = 0
		for (int o = 0; o < nObj; o++) {
			// A branch starts where no kept link comes in
			int keptIn = -1
			if (PN.get(o) == 1) {
				int k = PL.get(PA.get(o))
				if (!cutLink(k, SN, PN, cutGaps)) keptIn = k
			}
			if (keptIn >= 0) continue
			nb++
			int parent = 0, how = 0
			if (PN.get(o) == 1) {
				int k = PL.get(PA.get(o))
				int pa = lSrc.get(k)
				parent = B.get(pa)
				how = SN.get(pa) > 1 ? 1 : 3
			} else if (PN.get(o) > 1) {
				how = 2
			}
			int p = o
			int count = 1
			B.put(p, nb)
			while (true) {
				if (SN.get(p) != 1) break
				int k = SL.get(SA.get(p))
				if (cutLink(k, SN, PN, cutGaps)) break
				p = lDst.get(k)
				B.put(p, nb)
				count++
			}
			int end = 0
			if (SN.get(p) > 1) end = 1
			else if (SN.get(p) == 1) {
				int k = SL.get(SA.get(p))
				int q = lDst.get(k)
				end = PN.get(q) > 1 ? 2 : 3
			}
			bParent.add(parent)
			bFirst.add(o)
			bLast.add(p)
			bCount.add(count)
			bStart.add(how)
			bEnd.add(end)
		}
		return nb
	}

	boolean cutLink(int k, IntBuffer SN, IntBuffer PN, boolean cutGaps) {
		int a = lSrc.get(k), b = lDst.get(k)
		if (SN.get(a) > 1 || PN.get(b) > 1) return true
		return cutGaps && oFrame.get(b) - oFrame.get(a) > 1
	}

	static String startName(int h) {
		if (h == 1) return "split"
		if (h == 2) return "merge"
		if (h == 3) return "gap"
		return "start"
	}

	static String endName(int h) {
		if (h == 1) return "split"
		if (h == 2) return "merge"
		if (h == 3) return "gap"
		return "end"
	}

	String objects(Map<String, String> kv) {
		if (!ready) return "ERROR|no tracker has run"
		boolean cut = kv.get("gaps") != "keep"
		int[] tr = trackOf(null)
		int[] br = new int[nObj + 1]
		cutBranches(null, cut, br, new Ints(), new Ints(), new Ints(), new Ints(), new Ints(), new Ints())
		IntBuffer T = IntBuffer.wrap(tr), B = IntBuffer.wrap(br)
		boolean deep = nZ > 1
		StringBuilder sb = new StringBuilder(64 + 80 * nObj)
		sb.append("OK|").append(nObj)
		if (deep) sb.append("\nFrame,Object_Number,Track,Branch,X_um,Y_um,Object_Volume_um3,Radius_um,Z_um")
		else sb.append("\nFrame,Object_Number,Track,Branch,X_um,Y_um,Object_Area_um2,Radius_um")
		for (int o = 0; o < nObj; o++) {
			sb.append('\n').append(oFrame.get(o) + 1).append(',').append(oLabel.get(o)).append(',').append(T.get(o)).append(',')
			sb.append(B.get(o)).append(',').append(String.valueOf(oX.get(o))).append(',').append(String.valueOf(oY.get(o))).append(',')
			sb.append(String.valueOf(oArea.get(o))).append(',').append(String.valueOf(oRadius.get(o)))
			if (deep) sb.append(',').append(String.valueOf(oZ.get(o)))
		}
		return sb.toString()
	}

	String branches(Map<String, String> kv) {
		if (!ready) return "ERROR|no tracker has run"
		boolean cut = kv.get("gaps") != "keep"
		int[] tr = trackOf(null)
		int[] br = new int[nObj + 1]
		Ints bp = new Ints(), bf = new Ints(), bl = new Ints(), bc = new Ints(), bs = new Ints(), be = new Ints()
		int nb = cutBranches(null, cut, br, bp, bf, bl, bc, bs, be)
		IntBuffer T = IntBuffer.wrap(tr)
		StringBuilder sb = new StringBuilder(64 + 64 * nb)
		sb.append("OK|").append(nb).append("\nBranch,Track,First_Frame,Last_Frame,Parent_Branch,Object_Count,Starts_With,Ends_With")
		for (int b = 0; b < nb; b++) {
			int f = bf.get(b), l = bl.get(b)
			int count = bc.get(b)
			sb.append('\n').append(b + 1).append(',').append(T.get(f)).append(',').append(oFrame.get(f) + 1).append(',')
			sb.append(oFrame.get(l) + 1).append(',').append(bp.get(b)).append(',').append(count).append(',')
			sb.append(startName(bs.get(b))).append(',').append(endName(be.get(b)))
		}
		return sb.toString()
	}

	// ------------------------------------------------------------------ track features

	String features() {
		if (!ready) return "ERROR|no tracker has run"
		int[] tr = trackOf(null)
		IntBuffer T = IntBuffer.wrap(tr)
		Adj g = adjacency(null)
		int nT = 0
		for (int o = 0; o < nObj; o++) if (T.get(o) > nT) nT = T.get(o)
		// Each track's objects and links, in order
		int[] tN = new int[nT + 1]
		int[] tL = new int[nT + 1]
		IntBuffer TN = IntBuffer.wrap(tN), TL = IntBuffer.wrap(tL)
		for (int o = 0; o < nObj; o++) TN.put(T.get(o), TN.get(T.get(o)) + 1)
		for (int k = 0; k < lSrc.n; k++) TL.put(T.get(lSrc.get(k)), TL.get(T.get(lSrc.get(k))) + 1)
		String events = tracker == "overlap" ? ",Divisions" : (tracker == "lap" ? ",Fission_Events,Fusion_Events" : "")
		String head = "Track,First_Frame,Last_Frame,Object_Count,Track_Duration_s,Net_Displacement_um,Path_Length_um," +
			"Max_Distance_From_Start_um,Mean_Speed_um_per_s,Median_Speed_um_per_s,Min_Speed_um_per_s,Max_Speed_um_per_s," +
			"Speed_SD_um_per_s,Straightness,Net_Speed_um_per_s,Linearity_of_Forward_Progression,Mean_Turning_Rate_rad_per_s," +
			"Gap_Count,Longest_Gap_frames" + events
		int cols = head.split(",").length
		StringBuilder sb = new StringBuilder(256 + 256 * nT)
		int rows = 0
		StringBuilder body = new StringBuilder()
		// Objects grouped by track, in object order; links likewise
		int[] objAt = groupStarts(TN, nT)
		int[] linkAt = groupStarts(TL, nT)
		int[] objs = new int[Math.max(nObj, 1)]
		int[] lnks = new int[Math.max(lSrc.n, 1)]
		IntBuffer OA = IntBuffer.wrap(Arrays.copyOf(objAt, nT + 2)), LA = IntBuffer.wrap(Arrays.copyOf(linkAt, nT + 2))
		IntBuffer OBJ = IntBuffer.wrap(objs), LNK = IntBuffer.wrap(lnks)
		for (int o = 0; o < nObj; o++) {
			int t = T.get(o)
			OBJ.put(OA.get(t), o)
			OA.put(t, OA.get(t) + 1)
		}
		for (int k = 0; k < lSrc.n; k++) {
			int t = T.get(lSrc.get(k))
			LNK.put(LA.get(t), k)
			LA.put(t, LA.get(t) + 1)
		}
		IntBuffer O0 = IntBuffer.wrap(objAt), L0 = IntBuffer.wrap(linkAt)
		double[] out = new double[24]
		DoubleBuffer V = DoubleBuffer.wrap(out)
		for (int t = 1; t <= nT; t++) {
			int nl = TL.get(t)
			if (nl == 0) continue
			trackFeatures(OBJ, O0.get(t), TN.get(t), LNK, L0.get(t), nl, g, V)
			rows++
			body.append('\n').append(t)
			body.append(',').append((int) V.get(0)).append(',').append((int) V.get(1)).append(',').append((int) V.get(2))
			for (int c = 3; c <= 15; c++) body.append(',').append(String.valueOf(V.get(c)))
			body.append(',').append((int) V.get(18)).append(',').append((int) V.get(19))
			if (tracker == "overlap") body.append(',').append((int) V.get(20))
			else if (tracker == "lap") body.append(',').append((int) V.get(20)).append(',').append((int) V.get(21))
		}
		sb.append("OK|").append(rows).append('|').append(cols).append('\n').append(head).append(body)
		return sb.toString()
	}

	static int[] groupStarts(IntBuffer N, int nT) {
		int[] at = new int[nT + 2]
		IntBuffer A = IntBuffer.wrap(at)
		int s = 0
		for (int t = 0; t <= nT; t++) {
			A.put(t, s)
			s += N.get(t)
		}
		A.put(nT + 1, s)
		return at
	}

	/* One track's features, TrackMate's analyzers, into V: 0 first frame, 1 last frame, 2 objects,
	 * 3 duration, 4 displacement, 5 path, 6 max distance, 7 mean, 8 median, 9 min, 10 max, 11 sd
	 * of the speeds, 12 straightness, 13 net speed, 14 linearity, 15 turning rate, 16 and 17
	 * unused, 18 gaps, 19 longest gap, 20 splits, 21 merges
	 */
	void trackFeatures(IntBuffer OBJ, int o0, int no, IntBuffer LNK, int l0, int nl, Adj g, DoubleBuffer V) {
		IntBuffer SN = IntBuffer.wrap(g.sN), PN = IntBuffer.wrap(g.pN), PA = IntBuffer.wrap(g.pAt), PL = IntBuffer.wrap(g.pL)
		// TrackDurationAnalyzer: the first object of least time and of greatest time
		double minT = Double.POSITIVE_INFINITY, maxT = Double.NEGATIVE_INFINITY
		int startO = -1, endO = -1
		for (int i = 0; i < no; i++) {
			int o = OBJ.get(o0 + i)
			double t = oT.get(o)
			if (t < minT) {
				minT = t
				startO = o
			}
			if (t > maxT) {
				maxT = t
				endO = o
			}
		}
		double duration = maxT - minT
		double disp = Math.sqrt(sqd(startO, endO))
		// TrackMotilityAnalyzer: the first object by frame
		int first = startO
		double total = 0d
		double maxDsq = Double.NEGATIVE_INFINITY, maxD = 0d
		double sumAngle = 0d
		int nAngle = 0
		int gaps = 0, longest = 0
		double[] sp = new double[nl]
		DoubleBuffer SP = DoubleBuffer.wrap(sp)
		int ns = 0
		for (int i = 0; i < nl; i++) {
			int k = LNK.get(l0 + i)
			int a = lSrc.get(k), b = lDst.get(k)
			double d2 = sqd(a, b)
			double d = Math.sqrt(d2)
			total += d
			double dFirst = sqd(first, b)
			if (dFirst > maxDsq) {
				maxDsq = dFirst
				maxD = Math.sqrt(maxDsq)
			}
			// DirectionalChangeAnalyzer: defined when the source has one predecessor
			if (PN.get(a) == 1) {
				int pk = PL.get(PA.get(a))
				int p = lSrc.get(pk)
				double dx1 = oX.get(a) - oX.get(p), dy1 = oY.get(a) - oY.get(p), dz1 = oZ.get(a) - oZ.get(p)
				double dx2 = oX.get(b) - oX.get(a), dy2 = oY.get(b) - oY.get(a), dz2 = oZ.get(b) - oZ.get(a)
				double c0 = dy1 * dz2 - dz1 * dy2, c1 = dz1 * dx2 - dx1 * dz2, c2 = dx1 * dy2 - dy1 * dx2
				double sumSq = 0d
				sumSq += c0 * c0
				sumSq += c1 * c1
				sumSq += c2 * c2
				double angle = Math.atan2(Math.sqrt(sumSq), dx1 * dx2 + dy1 * dy2 + dz1 * dz2)
				double rate = angle / (oT.get(b) - oT.get(a))
				if (!Double.isNaN(rate)) {
					sumAngle += rate
					nAngle++
				}
			}
			// TrackSpeedStatisticsAnalyzer, with speeds leaving out links out of splits and into merges
			boolean event = SN.get(a) > 1 || PN.get(b) > 1
			if (!((changes & SPEEDS) != 0 && event)) {
				double dt = oT.get(a) - oT.get(b)
				SP.put(ns, d / Math.abs(dt))
				ns++
			}
			// TrackBranchingAnalyzer's gaps
			int gl = Math.abs(oFrame.get(b) - oFrame.get(a)) - 1
			if (gl > 0) {
				gaps++
				if (longest < gl) longest = gl
			}
		}
		speedStats(sp, ns, V)
		double vMean = V.get(7)
		V.put(0, (double) (oFrame.get(startO) + 1))
		V.put(1, (double) (oFrame.get(endO) + 1))
		V.put(2, (double) no)
		V.put(3, duration)
		V.put(4, disp)
		V.put(5, total)
		V.put(6, maxD)
		double netSpeed = disp / duration
		V.put(12, disp / total)
		V.put(13, netSpeed)
		V.put(14, netSpeed / vMean)
		V.put(15, sumAngle / (double) nAngle)
		V.put(18, (double) gaps)
		V.put(19, (double) longest)
		// Splits and merges: an object with more than one later (earlier) neighbour and at most one
		// the other way
		int splits = 0, merges = 0
		for (int i = 0; i < no; i++) {
			int o = OBJ.get(o0 + i)
			int earlier = PN.get(o), later = SN.get(o)
			if (earlier == 1 && later == 1) continue
			if (earlier <= 1 && later > 1) splits++
			else if (later <= 1 && earlier > 1) merges++
		}
		V.put(20, (double) splits)
		V.put(21, (double) merges)
	}

	/* TrackSpeedStatisticsAnalyzer on the n speeds: sorted; median sorted[n / 2]; mean imglib2's
	 * Util.average (each speed / n, summed in order); sd TMUtils.standardDeviation (n - 1). NaN
	 * with no speed
	 */
	static void speedStats(double[] sp, int n, DoubleBuffer V) {
		if (n == 0) {
			for (int c = 7; c < 12; c++) V.put(c, Double.NaN)
			return
		}
		Arrays.sort(sp, 0, n)
		DoubleBuffer S = DoubleBuffer.wrap(sp)
		double cnt = (double) n
		double mean = 0d
		for (int i = 0; i < n; i++) mean += S.get(i) / cnt
		double variance = 0d
		for (int i = 0; i < n; i++) {
			double dx = S.get(i) - mean
			variance += dx * dx
		}
		variance /= (double) (n - 1)
		V.put(7, mean)
		V.put(8, S.get(n >> 1))
		V.put(9, S.get(0))
		V.put(10, S.get(n - 1))
		V.put(11, Math.sqrt(variance))
	}

	// ------------------------------------------------------------------ each object's values

	/* values|labels=<id>|image=<id>[|slots=<c>[,<c>...]][|shape=1]: every object of the last
	 * tracker, in its order, OK|<objects>|<slots>, then a line an object, <AR>,<Solidity>,<mean>...
	 * The labels must be the last tracker's; the image has their width, height, planes and frames,
	 * each slot a channel's place in it from 1. With shape=1 and one plane a frame, the object's
	 * Aspect_Ratio and Solidity as getValue gives them on its label made a selection (Create
	 * Selection): its pixels made a mask the size of their bounds, traced by ThresholdToSelection,
	 * and measured by ImageJ's own Analyzer with the labels' calibration, the same outline at
	 * another place, so the same numbers; NaN otherwise. Each slot's mean over the object's pixels
	 * (voxels) on its frame, as getValue("Mean") gives it on that selection: the values gathered in
	 * the order ImageJ walks a selection (plane by plane, rows top to bottom, left to right) and
	 * measured with ImageStatistics and the image's calibration, as Object statistics.groovy does.
	 * One pass over a frame's labels sorts every object's pixels at once, where a selection an object
	 * traces the whole plane each time.
	 */
	String values(Map<String, String> kv) {
		if (!ready) return "ERROR|no tracker has run"
		ImagePlus limp = WindowManager.getImage((int) need(kv, "labels"))
		if (limp == null) return "ERROR|no label image"
		if (limp.getWidth() != width || limp.getHeight() != height || limp.getStackSize() != nFrames * nZ || limp.getBitDepth() != 16)
			return "ERROR|the labels are not the last tracker's"
		ImagePlus simp = WindowManager.getImage((int) need(kv, "image"))
		if (simp == null) return "ERROR|no image"
		if (simp.getWidth() != width || simp.getHeight() != height || simp.getNFrames() != nFrames || simp.getNSlices() != nZ)
			return "ERROR|the image has not the labels' size, planes and frames"
		String sl = kv.get("slots")
		Ints slots = new Ints()
		if (sl != null && !sl.isEmpty()) {
			for (String s : sl.split(",")) {
				int c = (int) Double.parseDouble(s.trim())
				if (c < 1 || c > simp.getNChannels()) return "ERROR|no channel " + c
				slots.add(c)
			}
		}
		int bits = simp.getBitDepth()
		if (slots.n > 0 && bits != 8 && bits != 16 && bits != 32) return "ERROR|the image is " + bits + "-bit"
		boolean shape = kv.get("shape") == "1" && nZ == 1
		ImageStack lst = limp.getStack()
		ImageStack sst = simp.getStack()
		Calibration lcal = limp.getCalibration()
		Calibration scal = simp.getCalibration()
		int n = width * height
		// a value a column: AR, Solidity, then each slot's mean, object by object
		int cols = 2 + slots.n
		double[] val = new double[Math.max(nObj, 1) * cols]
		DoubleBuffer VAL = DoubleBuffer.wrap(val)
		for (int i = 0; i < nObj * cols; i++) VAL.put(i, Double.NaN)
		for (int f = 0; f < nFrames; f++) {
			int s0 = fStart.get(f), no = fCount.get(f)
			if (no == 0) continue
			// Each object's voxels, index z x n + i, ascending within it: the walking order
			int[] cnt = new int[no], first = new int[no], cur = new int[no]
			IntBuffer CN = IntBuffer.wrap(cnt), FI = IntBuffer.wrap(first), CU = IntBuffer.wrap(cur)
			setLut(lutA, f, 0)
			for (int z = 0; z < nZ; z++) tallyPlane(plane(lst, f, z), n, s0, CN)
			int total = 0
			for (int k = 0; k < no; k++) {
				FI.put(k, total)
				CU.put(k, total)
				total += CN.get(k)
			}
			int[] at = new int[Math.max(total, 1)]
			IntBuffer AT = IntBuffer.wrap(at)
			for (int z = 0; z < nZ; z++) placePlane(plane(lst, f, z), n, z, s0, CU, AT)
			setLut(lutA, f, -1)
			if (shape) {
				for (int k = 0; k < no; k++) {
					shapeOf(AT, FI.get(k), CN.get(k), lcal, VAL, (s0 + k) * cols)
				}
			}
			for (int q = 0; q < slots.n; q++) {
				int c = slots.get(q)
				if (bits == 16) {
					short[] g = new short[Math.max(total, 1)]
					ShortBuffer G = ShortBuffer.wrap(g)
					for (int k = 0; k < no; k++) CU.put(k, FI.get(k))
					for (int z = 0; z < nZ; z++) {
						ShortBuffer P = ShortBuffer.wrap((short[]) sst.getPixels(simp.getStackIndex(c, z + 1, f + 1)))
						gather16(P, G, AT, CU, FI, CN, no, (z + 1) * n, z * n)
					}
					for (int k = 0; k < no; k++) {
						int a = FI.get(k), m = CN.get(k)
						ShortProcessor gp = new ShortProcessor(m, 1, Arrays.copyOfRange(g, a, a + m), null)
						VAL.put((s0 + k) * cols + 2 + q, ImageStatistics.getStatistics(gp, Measurements.MEAN, scal).mean)
					}
				} else if (bits == 8) {
					byte[] g = new byte[Math.max(total, 1)]
					ByteBuffer G = ByteBuffer.wrap(g)
					for (int k = 0; k < no; k++) CU.put(k, FI.get(k))
					for (int z = 0; z < nZ; z++) {
						ByteBuffer P = ByteBuffer.wrap((byte[]) sst.getPixels(simp.getStackIndex(c, z + 1, f + 1)))
						gather8(P, G, AT, CU, FI, CN, no, (z + 1) * n, z * n)
					}
					for (int k = 0; k < no; k++) {
						int a = FI.get(k), m = CN.get(k)
						ByteProcessor gp = new ByteProcessor(m, 1, Arrays.copyOfRange(g, a, a + m), null)
						VAL.put((s0 + k) * cols + 2 + q, ImageStatistics.getStatistics(gp, Measurements.MEAN, scal).mean)
					}
				} else {
					float[] g = new float[Math.max(total, 1)]
					FloatBuffer G = FloatBuffer.wrap(g)
					for (int k = 0; k < no; k++) CU.put(k, FI.get(k))
					for (int z = 0; z < nZ; z++) {
						FloatBuffer P = FloatBuffer.wrap((float[]) sst.getPixels(simp.getStackIndex(c, z + 1, f + 1)))
						gather32(P, G, AT, CU, FI, CN, no, (z + 1) * n, z * n)
					}
					for (int k = 0; k < no; k++) {
						int a = FI.get(k), m = CN.get(k)
						FloatProcessor gp = new FloatProcessor(m, 1, Arrays.copyOfRange(g, a, a + m), null)
						VAL.put((s0 + k) * cols + 2 + q, ImageStatistics.getStatistics(gp, Measurements.MEAN, scal).mean)
					}
				}
			}
		}
		StringBuilder sb = new StringBuilder(32 + 24 * cols * Math.max(nObj, 1))
		sb.append("OK|").append(nObj).append('|').append(slots.n)
		for (int o = 0; o < nObj; o++) {
			sb.append('\n')
			for (int c = 0; c < cols; c++) {
				if (c > 0) sb.append(',')
				sb.append(String.valueOf(VAL.get(o * cols + c)))
			}
		}
		return sb.toString()
	}

	// Each object's pixels on one plane counted, by the frame's label to object table (lutA)
	void tallyPlane(ShortBuffer L, int n, int s0, IntBuffer CN) {
		for (int i = 0; i < n; i++) {
			int v = L.get(i) & 0xffff
			if (v == 0) continue
			int o = lutA.get(v)
			if (o < 0) continue
			CN.put(o - s0, CN.get(o - s0) + 1)
		}
	}

	// Each object's pixels on plane z put in its run, ascending
	void placePlane(ShortBuffer L, int n, int z, int s0, IntBuffer CU, IntBuffer AT) {
		int base = z * n
		for (int i = 0; i < n; i++) {
			int v = L.get(i) & 0xffff
			if (v == 0) continue
			int o = lutA.get(v)
			if (o < 0) continue
			int k = o - s0
			AT.put(CU.get(k), base + i)
			CU.put(k, CU.get(k) + 1)
		}
	}

	// The values of plane [lo, hi) of each object's run, at their places in G
	static void gather16(ShortBuffer P, ShortBuffer G, IntBuffer AT, IntBuffer CU, IntBuffer FI, IntBuffer CN, int no, int hi, int lo) {
		for (int k = 0; k < no; k++) {
			int e = FI.get(k) + CN.get(k)
			int c = CU.get(k)
			while (c < e && AT.get(c) < hi) {
				G.put(c, P.get(AT.get(c) - lo))
				c++
			}
			CU.put(k, c)
		}
	}

	static void gather8(ByteBuffer P, ByteBuffer G, IntBuffer AT, IntBuffer CU, IntBuffer FI, IntBuffer CN, int no, int hi, int lo) {
		for (int k = 0; k < no; k++) {
			int e = FI.get(k) + CN.get(k)
			int c = CU.get(k)
			while (c < e && AT.get(c) < hi) {
				G.put(c, P.get(AT.get(c) - lo))
				c++
			}
			CU.put(k, c)
		}
	}

	static void gather32(FloatBuffer P, FloatBuffer G, IntBuffer AT, IntBuffer CU, IntBuffer FI, IntBuffer CN, int no, int hi, int lo) {
		for (int k = 0; k < no; k++) {
			int e = FI.get(k) + CN.get(k)
			int c = CU.get(k)
			while (c < e && AT.get(c) < hi) {
				G.put(c, P.get(AT.get(c) - lo))
				c++
			}
			CU.put(k, c)
		}
	}

	/* One object's AR and Solidity (one plane a frame) into V at v0 and v0 + 1: its m pixels from
	 * AT at a made a mask of their bounds, traced, measured by ImageJ's Analyzer
	 */
	void shapeOf(IntBuffer AT, int a, int m, Calibration lcal, DoubleBuffer V, int v0) {
		if (m == 0) return
		int x0 = Integer.MAX_VALUE, y0 = Integer.MAX_VALUE, x1 = -1, y1 = -1
		for (int j = a; j < a + m; j++) {
			int i = AT.get(j)
			int x = i % width, y = i.intdiv(width)
			if (x < x0) x0 = x
			if (x > x1) x1 = x
			if (y < y0) y0 = y
			if (y > y1) y1 = y
		}
		int bw = x1 - x0 + 1, bh = y1 - y0 + 1
		ByteProcessor ip = new ByteProcessor(bw, bh)
		ByteBuffer M = bytesOf(ip)
		for (int j = a; j < a + m; j++) {
			int i = AT.get(j)
			int x = i % width, y = i.intdiv(width)
			M.put((y - y0) * bw + (x - x0), (byte) 255)
		}
		ip.setThreshold(255d, 255d, ImageProcessor.NO_LUT_UPDATE)
		ImagePlus mimp = new ImagePlus("FluoroMAP object", ip)
		Roi roi = ThresholdToSelection.run(mimp)
		if (roi == null) return
		ip.resetThreshold()
		mimp.setCalibration(lcal)
		mimp.setRoi(roi)
		int meas = Measurements.AREA | Measurements.ELLIPSE | Measurements.SHAPE_DESCRIPTORS
		ImageStatistics st = mimp.getStatistics(meas)
		ResultsTable rt = new ResultsTable()
		new Analyzer(mimp, meas, rt).saveResults(st, roi)
		V.put(v0, rt.getValue("AR", 0))
		V.put(v0 + 1, rt.getValue("Solidity", 0))
	}

	// A mask's pixels (the one cast, kept out of the loops)
	static ByteBuffer bytesOf(ByteProcessor ip) {
		return ByteBuffer.wrap((byte[]) ip.getPixels())
	}

	// ------------------------------------------------------------------ Cell Tracking Challenge

	String ctc(Map<String, String> kv) {
		if (!ready) return "ERROR|no tracker has run"
		int id = (int) need(kv, "labels")
		String folder = kv.get("folder")
		if (folder == null || folder.isEmpty()) return "ERROR|missing folder="
		ImagePlus imp = WindowManager.getImage(id)
		if (imp == null) return "ERROR|no label image " + id
		if (imp.getWidth() != width || imp.getHeight() != height || imp.getStackSize() != nFrames * nZ || imp.getBitDepth() != 16)
			return "ERROR|the labels are not the last tracker's"
		IntBuffer use = ctcLinks()
		int[] br = new int[nObj + 1]
		Ints bp = new Ints(), bf = new Ints(), bl = new Ints(), bc = new Ints(), bs = new Ints(), be = new Ints()
		int nb = cutBranches(use, true, br, bp, bf, bl, bc, bs, be)
		if (nb > 65535) return "ERROR|more than 65535 branches"
		File dir = new File(folder)
		if (!dir.isDirectory() && !dir.mkdirs()) return "ERROR|cannot make " + folder
		// One run's frames only: a longer series tracked here before left frames past this one's end
		for (File old : dir.listFiles()) {
			if (old.getName() ==~ /mask\d{3,4}\.tif/ && !old.delete()) return "ERROR|cannot replace " + old.getPath()
		}
		StringBuilder sb = new StringBuilder(32 * nb)
		for (int b = 0; b < nb; b++) {
			sb.append(b + 1).append(' ').append(oFrame.get(bf.get(b))).append(' ').append(oFrame.get(bl.get(b))).append(' ').append(bp.get(b)).append('\n')
		}
		new File(dir, "res_track.txt").setText(sb.toString(), "UTF-8")
		ImageStack st = imp.getStack()
		String fmt = nFrames > 999 ? "mask%04d.tif" : "mask%03d.tif"
		IntBuffer B = IntBuffer.wrap(br)
		for (int f = 0; f < nFrames; f++) {
			String name = String.format(Locale.ROOT, fmt, Integer.valueOf(f))
			String path = new File(dir, name).getPath()
			setLut(lutA, f, 0)
			if (nZ == 1) {
				ShortProcessor sp = new ShortProcessor(width, height)
				paintFrame(plane(st, f, 0), ShortBuffer.wrap((short[]) sp.getPixels()), B)
				new FileSaver(new ImagePlus(name, sp)).saveAsTiff(path)
			} else {
				// The challenge's 3D masks are a z stack a frame
				ImageStack ms = new ImageStack(width, height)
				for (int z = 0; z < nZ; z++) {
					ShortProcessor sp = new ShortProcessor(width, height)
					paintFrame(plane(st, f, z), ShortBuffer.wrap((short[]) sp.getPixels()), B)
					ms.addSlice(sp)
				}
				new FileSaver(new ImagePlus(name, ms)).saveAsTiffStack(path)
			}
			setLut(lutA, f, -1)
		}
		return "OK|" + nb + "|" + nFrames
	}

	void paintFrame(ShortBuffer L, ShortBuffer M, IntBuffer B) {
		int n = width * height
		for (int i = 0; i < n; i++) {
			int v = L.get(i) & 0xffff
			if (v == 0) continue
			int o = lutA.get(v)
			if (o >= 0) M.put(i, (short) B.get(o))
		}
	}

	/* The links the challenge's format can hold: into an object with more than one predecessor,
	 * one is kept, a frame-to-frame link first, then a gap, a split, a merge, then the lower
	 * source
	 */
	IntBuffer ctcLinks() {
		int n = lSrc.n
		IntBuffer use = IntBuffer.allocate(Math.max(n, 1))
		int[] best = new int[nObj + 1]
		Arrays.fill(best, -1)
		IntBuffer BE = IntBuffer.wrap(best)
		for (int k = 0; k < n; k++) {
			int b = lDst.get(k)
			int c = BE.get(b)
			if (c < 0 || lKind.get(k) < lKind.get(c) || (lKind.get(k) == lKind.get(c) && lSrc.get(k) < lSrc.get(c))) BE.put(b, k)
		}
		for (int k = 0; k < n; k++) use.put(k, BE.get(lDst.get(k)) == k ? 1 : 0)
		return use
	}
}
