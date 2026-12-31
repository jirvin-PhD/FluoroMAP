// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// Object tracking's TrackMate file:
// one selection's tracks built into a TrackMate Model and written
// by TrackMate's own TmXmlWriter, so TrackMate and CellTracksColab read
// FluoroMAP's tracks. The one place a TrackMate class is used: the linking
// (Shared scripts/Tracking.groovy) uses none. If a later TrackMate changes
// these classes, the file is not written, the run says so, and no number
// changes.
//
// Loaded by the routine (OtTrackMateWrite) from the root the main menu passes
// and evaluated through eval("script") with one call appended:
//   TrackMateExport.write()   answers OK|<spots>|<tracks>, or ERROR|<what>
// Its data comes in the Java property fluoromap.trackmate.data, lines of
// "|"-separated fields, read and cleared here:
//   path|<the .xml to write>
//   image|<the field's file name>        folder|<where it sits>
//   size|<width px>|<height px>|<frames>  the field's, when its file is not there
//   calibration|<um a pixel>|<s a frame>
//   log|<a line for the file's log>
//   spot|<id>|<frame from 0>|<x um>|<y um>|<t s>|<radius um>|<Object_Number>|
//        <Object_Area_um2>|<Track_Number>|<Lineage_Number>[|<z um>]
// and from Object tracking 3D T, on z stacks:
//   depth|<planes>|<um a plane>
//   spotkeys|<the four spot columns' names, comma-separated>|<their dimensions>|
//        <units>
//   trackkeys|<the seventeen track columns' names>|<their dimensions>|<units>
//        in SPOT_KEYS' and TRACK_KEYS' order, which name them in its files;
//        <units> is <column>=<unit> pairs, comma-separated, for a value
//        TrackMate has no dimension for (a volume, micron^3), declared NONE
//        and given that unit in its name and short name, which TrackMate
//        shows, as it shows an AREA's micron^2
//   edge|<source id>|<target id>         a link inside one track
//   track|<Track_Number>|<name>|<Lineage_Number>|<Frames_Present>|
//        <Track_Duration_s>|<Net_Displacement_um>|<Path_Length_um>|
//        <Max_Distance_From_Start_um>|<Mean_Speed_um_per_s>|
//        <Median_Speed_um_per_s>|<Net_Speed_um_per_s>|<Straightness>|
//        <Linearity_of_Forward_Progression>|<Mean_Turning_Rate_rad_per_s>|
//        <Gap_Count>|<Longest_Gap_frames>|<Motile_Track>|<Mean_Object_Area_um2>
//
// What CellTracksColab needs (its xml_loader.py, read on GitHub for the
// design): the Model's units, the feature declarations with isint, spots with
// VISIBILITY 1 (setVisible), each track's TRACK_ID and edges and the track
// under FilteredTracks, POSITION_X, POSITION_Y, POSITION_T and FRAME. Each
// FluoroMAP track is its own TrackMate track: the routine sends no edge across
// a fission or fusion (decision 15). A track of one object has no edge, so it
// is a spot in no TrackMate track, as in TrackMate. FluoroMAP's values are
// declared under their own column names (decision 18): TrackMate's analyzers
// are not run.
//
// ES5, ASCII, for whichever engine eval("script") hands it (IJM Book of Laws,
// Which JavaScript engine answers is NOT fixed).
var TrackMateExport = {
	SPOT_KEYS: ["Object_Number", "Object_Area_um2", "Track_Number", "Lineage_Number"],
	SPOT_DIMS: ["NONE", "AREA", "NONE", "NONE"],
	SPOT_INT: [true, false, true, true],
	TRACK_KEYS: ["Track_Number", "Lineage_Number", "Frames_Present", "Track_Duration_s", "Net_Displacement_um",
		"Path_Length_um", "Max_Distance_From_Start_um", "Mean_Speed_um_per_s", "Median_Speed_um_per_s",
		"Net_Speed_um_per_s", "Straightness", "Linearity_of_Forward_Progression", "Mean_Turning_Rate_rad_per_s",
		"Gap_Count", "Longest_Gap_frames", "Motile_Track", "Mean_Object_Area_um2"],
	TRACK_DIMS: ["NONE", "NONE", "NONE", "TIME", "LENGTH", "LENGTH", "LENGTH", "VELOCITY", "VELOCITY",
		"VELOCITY", "NONE", "NONE", "ANGLE_RATE", "NONE", "NONE", "NONE", "AREA"],
	// Motile_Track is not an int: it is NaN with no jitter, which an int would write as 0
	TRACK_INT: [true, true, true, false, false, false, false, false, false, false, false, false, false,
		true, true, false, false],

	// A TrackMate Dimension by name. One this TrackMate does not have stops the file, said, never
	// declared NONE in its place: a value under NONE shows no unit, so a unit would be lost unseen
	dim: function(name) {
		var D = Packages.fiji.plugin.trackmate.Dimension;
		try {
			return D.valueOf(name);
		} catch (e) {
			throw "this TrackMate has no dimension " + name;
		}
	},

	// <column>=<unit> pairs, comma-separated, as an object by column; empty for none
	units: function(text) {
		var out = {};
		if (text == null) return out;
		var pairs = String(text).split(",");
		for (var u = 0; u < pairs.length; u++) {
			var at = pairs[u].indexOf("=");
			if (at > 0) out[pairs[u].substring(0, at)] = pairs[u].substring(at + 1);
		}
		return out;
	},

	// The declarations TrackMate's FeatureModel takes: keys, names, short names, dimensions, isint.
	// A column given a unit is named, and short-named, "<column> (<unit>)"
	declare: function(keys, dims, ints, units) {
		var ju = Packages.java.util;
		var out = { keys: new ju.ArrayList(), names: new ju.HashMap(), shorts: new ju.HashMap(),
			dims: new ju.HashMap(), ints: new ju.HashMap() };
		for (var k = 0; k < keys.length; k++) {
			var shown = keys[k];
			if (units.hasOwnProperty(keys[k])) shown = keys[k] + " (" + units[keys[k]] + ")";
			out.keys.add(keys[k]);
			out.names.put(keys[k], shown);
			out.shorts.put(keys[k], shown);
			out.dims.put(keys[k], this.dim(dims[k]));
			out.ints.put(keys[k], ints[k] ? Packages.java.lang.Boolean.TRUE : Packages.java.lang.Boolean.FALSE);
		}
		return out;
	},

	num: function(s) {
		return parseFloat(String(s));
	},

	write: function() {
		var sp = Packages.java.lang.System;
		var tm = Packages.fiji.plugin.trackmate;
		var raw = sp.getProperty("fluoromap.trackmate.data");
		if (raw == null) return "ERROR|no data";
		sp.clearProperty("fluoromap.trackmate.data");
		var lines = String(raw).split("\n");
		var path = "", image = "", folder = "", logLine = "";
		var w = 1, h = 1, frames = 1, um = 1, dt = 1, planes = 1, dz = 1.0;
		var spotKeys = this.SPOT_KEYS, spotDims = this.SPOT_DIMS, trackKeys = this.TRACK_KEYS, trackDims = this.TRACK_DIMS;
		var spotUnits = {}, trackUnits = {};
		var spots = [], edges = [], tracks = [];
		for (var i = 0; i < lines.length; i++) {
			var f = lines[i].split("|");
			if (f[0] == "path") path = f[1];
			else if (f[0] == "image") image = f[1];
			else if (f[0] == "folder") folder = f[1];
			else if (f[0] == "log") logLine = f.slice(1).join("|");
			else if (f[0] == "size") {
				w = this.num(f[1]);
				h = this.num(f[2]);
				frames = this.num(f[3]);
			} else if (f[0] == "calibration") {
				um = this.num(f[1]);
				dt = this.num(f[2]);
			} else if (f[0] == "depth") {
				planes = this.num(f[1]);
				dz = this.num(f[2]);
			} else if (f[0] == "spotkeys") {
				spotKeys = String(f[1]).split(",");
				spotDims = String(f[2]).split(",");
				spotUnits = this.units(f[3]);
			} else if (f[0] == "trackkeys") {
				trackKeys = String(f[1]).split(",");
				trackDims = String(f[2]).split(",");
				trackUnits = this.units(f[3]);
			} else if (f[0] == "spot") spots.push(f);
			else if (f[0] == "edge") edges.push(f);
			else if (f[0] == "track") tracks.push(f);
		}
		if (path == "") return "ERROR|no path";
		if (spotKeys.length != this.SPOT_KEYS.length || trackKeys.length != this.TRACK_KEYS.length) return "ERROR|the columns sent are not the export's";

		var model = new tm.Model();
		model.setPhysicalUnits("micron", "sec");
		var fm = model.getFeatureModel();
		var sd = this.declare(spotKeys, spotDims, this.SPOT_INT, spotUnits);
		fm.declareSpotFeatures(sd.keys, sd.names, sd.shorts, sd.dims, sd.ints);
		var td = this.declare(trackKeys, trackDims, this.TRACK_INT, trackUnits);
		fm.declareTrackFeatures(td.keys, td.names, td.shorts, td.dims, td.ints);

		// Each object a spot, by the routine's id; quality 1
		var byId = {};
		model.beginUpdate();
		try {
			for (var s = 0; s < spots.length; s++) {
				var g = spots[s];
				var z = g.length > 11 ? this.num(g[11]) : 0.0;
				var spot = new tm.Spot(this.num(g[3]), this.num(g[4]), z, this.num(g[6]), 1.0);
				spot.setName("Track " + g[9]);
				spot.putFeature("POSITION_T", Packages.java.lang.Double.valueOf(this.num(g[5])));
				for (var q = 0; q < 4; q++) spot.putFeature(spotKeys[q], Packages.java.lang.Double.valueOf(this.num(g[7 + q])));
				model.addSpotTo(spot, Packages.java.lang.Integer.valueOf(this.num(g[2]) | 0));
				byId[g[1]] = spot;
			}
			for (var e = 0; e < edges.length; e++) {
				var a = byId[edges[e][1]], b = byId[edges[e][2]];
				if (a == null || b == null) throw "an edge names a spot not sent: " + edges[e].join("|");
				model.addEdge(a, b, 0.0);
			}
		} finally {
			model.endUpdate();
		}
		model.getSpots().setVisible(true);

		// Each TrackMate track is one FluoroMAP track: its name and values from that track's row
		var rows = {};
		for (var t = 0; t < tracks.length; t++) rows[tracks[t][1]] = tracks[t];
		var trackModel = model.getTrackModel();
		var ids = trackModel.trackIDs(false).toArray();
		var named = 0;
		for (var k = 0; k < ids.length; k++) {
			var id = ids[k];
			var one = trackModel.trackSpots(id).iterator().next();
			var number = String(Math.round(one.getFeature(spotKeys[2]).doubleValue()));
			var row = rows[number];
			if (row == null) throw "no track row for track " + number;
			trackModel.setName(id, row[2]);
			fm.putTrackFeature(id, trackKeys[0], Packages.java.lang.Double.valueOf(this.num(row[1])));
			for (var c = 1; c < trackKeys.length; c++) {
				fm.putTrackFeature(id, trackKeys[c], Packages.java.lang.Double.valueOf(this.num(row[c + 2])));
			}
			named++;
		}

		// The field's prepared image, named so TrackMate opens the movie under the tracks; its own
		// size when its file is there, else the size the routine sent
		var tif = new Packages.java.io.File(folder + image);
		if (tif.isFile()) {
			try {
				var fi = Packages.ij.io.Opener.getTiffFileInfo(tif.getPath());
				if (fi != null && fi.length > 0) {
					w = fi[0].width;
					h = fi[0].height;
				}
			} catch (e2) {
				// the size sent stands
			}
		}
		var imp = Packages.ij.IJ.createImage(image, "8-bit black", w | 0, h | 0, 1, planes | 0, frames | 0);
		var cal = imp.getCalibration();
		cal.pixelWidth = um;
		cal.pixelHeight = um;
		cal.pixelDepth = planes > 1 ? dz : 1.0;
		cal.setUnit("micron");
		cal.frameInterval = dt;
		cal.setTimeUnit("sec");
		var settings = new tm.Settings(imp);
		settings.imageFileName = image;
		settings.imageFolder = folder;

		var out = new Packages.java.io.File(path);
		var writer = new tm.io.TmXmlWriter(out);
		writer.appendLog(logLine);
		writer.appendModel(model);
		writer.appendSettings(settings);
		writer.writeToFile();
		imp.close();
		if (!out.isFile()) return "ERROR|the writer wrote no file";
		return "OK|" + spots.length + "|" + named;
	}
};
