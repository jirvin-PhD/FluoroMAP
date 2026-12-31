// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
//////////////////////////////////////////////////////////////////////////////
// IMAGE AGREEMENT - Setup's check of every image against the representative
// image on how it was acquired.
//
// OME FIELDS, and only those the representative states. Which fields a file
// carries depends on the instrument, not the format: the
// objective model is the one field every file of every format states. A file
// that states none of a field the representative states is not compared on
// it; it is counted as stating none, never as a disagreement.
// Two exceptions, vendor keys by Acquisition keys.js:
// a Zeiss CZI's exposure is Information|Image|Channel|ExposureTime
// (acquired), and a converted TIFF whose original file is gone is read from
// its Info by the survey's rules (fromInfo). Which route each file took is
// its MetadataFrom (AcquisitionKeys.resolve).
//
// Evaluated by Setup in two ways (AgreementRead, AgreementCall), each after
// Acquisition keys.js:
//   alone, for the reader:   ImageAgreement.offer, .readChunk, .judge, and in
//                            a repeat .offerRow, .judgeRow, .fromStored
//   after Options sheet.js, for the window:   ImageAgreement.review
// ES5 that Rhino and Nashorn both run, pure ASCII; evaluated bare it runs
// nothing.
//
// THE PARAMETERS (KEYS, in the order every list and window shows them):
//   exposure   Plane ExposureTime, distinct values per channel, ms       measured channels
//              (a CZI's Information|Image|Channel|ExposureTime, one value)
//   light      Channel LightSourceSettings Attenuation                     measured channels
//   gain       DetectorSettings Gain and Offset                            measured channels
//   pinhole    Channel PinholeSize, um                                     measured channels
//   identity   Channel Name, Excitation, Emission, light source wavelength every channel
//   objective  the Objective's Model, through the image's ObjectiveSettings
//   pixel      PhysicalSizeX and Y, um
//   zstep      PhysicalSizeZ, um, only when the representative is a z stack
//   frame      the frame interval, s, only when the representative has frames:
//              the one FluoroMAP converts at (clock). What the Bio-Formats
//              importer puts in (interval), an ImageJ TIFF's own finterval
//              and tunit first (ijClock), unless the frames' own times
//              (frameTimes) put their median step more than TOL from it
//   bits       pixel type and SignificantBits
// Numbers agree within TOL of the larger, wavelengths to the nearest nm,
// text exactly. Channel c of the file is the representative's channel c, the
// channel table's row c + 1.
//
// THE CACHE, Manifests/Acquisition metadata manifest.csv: one row per source
// file (CACHE_HEAD), read again only when the file's size or modified time
// changed, or it failed last time. Channel fields hold one value per channel
// joined by "|", "" for a channel that states none; an exposure is its
// distinct values joined by "/".
//////////////////////////////////////////////////////////////////////////////
var ImageAgreement = {
	TOL: 0.01,
	// THE FRAME TIMES' TWO TOLERANCES (clock). A step this many times the
	// median step or more is a pause: midway between a usual step (1x) and a
	// frame skipped (2x), so a dropped frame or a dish taken off the stage is
	// always one, and jitter never is. Every step within EVEN of the median is
	// even spacing: a multi-position run's steps wander by up to 4.9% on 180 s
	// (S-BIAD3204's TAK243 scene 10), so 10% leaves room for that
	PAUSE: 1.5,
	EVEN: 0.10,
	// The micron sign built at run time, so this file stays plain ASCII
	UM: String.fromCharCode(181) + "m",
	KEYS: ["exposure", "light", "gain", "pinhole", "identity", "objective", "pixel", "zstep", "frame", "bits"],
	HEADS: { exposure: "Exposure", light: "Light level", gain: "Detector gain and offset", pinhole: "Pinhole",
		identity: "Channel identity", objective: "Objective", pixel: "Pixel size", zstep: "Z step", frame: "Frame interval",
		bits: "Bit depth" },
	// Measured channels only, or every channel
	MEASURED: { exposure: true, light: true, gain: true, pinhole: true },
	CHANNEL_KEYS: { exposure: true, light: true, gain: true, pinhole: true, identity: true },
	CACHE_HEAD: ["Condition", "File", "Size", "Modified", "Error", "Channels", "SizeZ", "SizeT", "Exposure", "Light", "Gain",
		"Offset", "Pinhole", "Name", "Excitation", "Emission", "LightWavelength", "Objective", "PixelX", "PixelY",
		"ZStep", "FrameInterval", "PixelType", "SignificantBits", "FrameStated", "FrameTiming", "MetadataFrom"],
	PER_CHANNEL: { Exposure: true, Light: true, Gain: true, Offset: true, Pinhole: true, Name: true, Excitation: true,
		Emission: true, LightWavelength: true },

	// ================= text and files =================

	str: function(v) { return (v === null || v === undefined) ? "" : ("" + v); },
	// A value as the cache holds it: no comma, tab, line break, bar or quote
	clean: function(v) {
		return this.str(v).replace(/[\r\n\t,|"]+/g, " ").replace(/^\s+|\s+$/g, "");
	},
	readText: function(p) {
		var f = new Packages.java.io.File(p);
		if (!f.exists()) return "";
		return "" + new Packages.java.lang.String(Packages.java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8");
	},
	writeText: function(p, text) {
		var w = new Packages.java.io.OutputStreamWriter(new Packages.java.io.FileOutputStream(p), "UTF-8");
		w.write(text);
		w.close();
	},
	lines: function(text) {
		var out = [];
		var parts = ("" + text).replace(/\r/g, "").split("\n");
		for (var i = 0; i < parts.length; i++) if (parts[i] != "") out.push(parts[i]);
		return out;
	},
	// One CSV cell, quoted when it holds a comma or a quote, as Setup's CsvSafe
	cell: function(v) {
		var s = this.str(v);
		if (s.indexOf(",") < 0 && s.indexOf("\"") < 0) return s;
		return "\"" + s.replace(/"/g, "\"\"") + "\"";
	},
	// One CSV line's cells, quotes honoured
	cells: function(line) {
		var out = [], cur = "", q = false;
		for (var i = 0; i < line.length; i++) {
			var c = line.charAt(i);
			if (q) {
				if (c == "\"") {
					if (i + 1 < line.length && line.charAt(i + 1) == "\"") { cur += "\""; i++; }
					else q = false;
				} else cur += c;
			} else if (c == "\"") q = true;
			else if (c == ",") { out.push(cur); cur = ""; }
			else cur += c;
		}
		out.push(cur);
		return out;
	},

	// ================= reading one file =================

	blank: function() {
		var rec = {};
		for (var i = 0; i < this.CACHE_HEAD.length; i++) rec[this.CACHE_HEAD[i]] = this.PER_CHANNEL[this.CACHE_HEAD[i]] ? [] : "";
		return rec;
	},
	// A number as the cache holds it
	numText: function(n) {
		if (n === null || n === undefined) return "";
		var x = Number(n);
		return isNaN(x) ? "" : ("" + x);
	},
	// A quantity in unit, as a number; its own value and unit when it cannot be
	// converted (then compared as text); "" for none
	qty: function(q, unit) {
		if (q === null || q === undefined) return "";
		try {
			var v = q.value(unit);
			if (v !== null && v !== undefined) return this.numText(v);
		} catch (e) { /* not convertible */ }
		try {
			return this.clean(this.numText(q.value()) + " " + q.unit().getSymbol());
		} catch (e2) { return ""; }
	},
	// A getter's answer, or null when it throws
	get: function(f) {
		try {
			var v = f();
			return (v === undefined) ? null : v;
		} catch (e) { return null; }
	},
	// Seconds in one time unit, NaN for one not known here, "" the second: the
	// measurement routines' SecondsPerTimeUnit
	secondsPer: function(unit) {
		var u = this.str(unit).toLowerCase();
		var per = { "": 1, s: 1, sec: 1, secs: 1, second: 1, seconds: 1, ms: 0.001, msec: 0.001, millisecond: 0.001,
			milliseconds: 0.001, us: 0.000001, usec: 0.000001, min: 60, mins: 60, minute: 60, minutes: 60, h: 3600, hr: 3600,
			hour: 3600, hours: 3600 };
		per[String.fromCharCode(181) + "s"] = 0.000001;
		return per.hasOwnProperty(u) ? per[u] : NaN;
	},
	// AN IMAGEJ TIFF'S OWN FRAME INTERVAL, in seconds, from the finterval and
	// tunit of its description; "" when it is no ImageJ TIFF or states none.
	// The importer reads finterval and not tunit, so 0.5 min reads as 0.5 s.
	// A unit not known here keeps its words, compared as text
	ijClock: function(path) {
		var low = this.str(path).toLowerCase();
		if (!/\.tiff?$/.test(low) || /\.ome\.tiff?$/.test(low)) return "";
		try {
			var f = new Packages.java.io.File(path);
			var fis = new Packages.ij.io.TiffDecoder(f.getParent() + Packages.java.io.File.separator, f.getName()).getTiffInfo();
			if (fis === null || fis.length == 0 || fis[0].description === null) return "";
			var d = "" + fis[0].description;
			if (d.indexOf("ImageJ=") != 0) return "";
			var fi = /(^|\n)finterval=([^\n]*)/.exec(d);
			if (!fi) return "";
			var v = Number(fi[2]);
			if (isNaN(v) || v <= 0) return "";
			var tu = /(^|\n)tunit=([^\n]*)/.exec(d);
			var unit = tu ? tu[2].replace(/^\s+|\s+$/g, "") : "sec";
			var per = this.secondsPer(unit);
			if (isNaN(per)) return this.clean(this.numText(v) + " " + unit);
			return this.numText(v * per);
		} catch (e) { return ""; }
	},
	// THE FRAME INTERVAL AS THE IMPORTER PUTS IT IN, in seconds [TESTED,
	// read from the Bio-Formats 8.5.0 bytecode,
	// Calibrator.applyCalibration]. An ImageJ TIFF's own finterval first, which
	// the conversion reads itself. Otherwise the importer calibrates a file only
	// when it states a size in x, y or z, and then the interval with the rest:
	// with none, every interval reads 0, whatever the file states. So: with a
	// size, TimeIncrement, a stated 0 falling to the mean step of channel 0's
	// DeltaT at z 0, and a mean of 0 read as 1 s, as the importer reads it; else
	// none (""). Asked of series 0 with frames only. What the file states, the
	// clock's stated: clock decides whether the frames' own times replace it
	interval: function(meta, reader, path) {
		var U = Packages.ome.units.UNITS;
		var nt = reader.getSizeT();
		if (nt < 2) return "";
		var ij = this.ijClock(path);
		if (ij != "") return ij;
		var self = this;
		var sizes = [
			function() { return meta.getPixelsPhysicalSizeX(0); },
			function() { return meta.getPixelsPhysicalSizeY(0); },
			function() { return meta.getPixelsPhysicalSizeZ(0); }
		];
		var sized = false;
		for (var q = 0; q < sizes.length; q++) {
			// A length in microns: qty gives a bare number only for a convertible unit
			var len = self.qty(self.get(sizes[q]), U.MICROMETER);
			if (len != "" && !isNaN(Number(len))) sized = true;
		}
		if (!sized) return "";
		var ti = this.get(function() { return meta.getPixelsTimeIncrement(0); });
		if (ti !== null) {
			var s = this.qty(ti, U.SECOND);
			if (s != "" && !isNaN(Number(s)) && Number(s) != 0) return (Number(s) > 0) ? s : "";
		}
		var at = this.planeTimes(meta, nt);
		var sum = 0, n = 0;
		for (var k = 1; k < nt; k++) {
			if (isNaN(at[k]) || isNaN(at[k - 1])) continue;
			sum += at[k] - at[k - 1];
			n++;
		}
		if (n == 0) return "";
		if (sum / n == 0) return "1";
		if (!(sum / n > 0)) return "";
		return this.numText(sum / n);
	},
	// Channel 0's DeltaT at z 0 per frame of series 0, in seconds, NaN for a
	// frame stating none, a DeltaT in a unit that is not a time, or no plane
	planeTimes: function(meta, nt) {
		var U = Packages.ome.units.UNITS;
		var at = [];
		for (var t = 0; t < nt; t++) at.push(NaN);
		var np = 0;
		try { np = meta.getPlaneCount(0); } catch (e) { np = 0; }
		for (var p = 0; p < np; p++) {
			var pp = p;
			var z = this.get(function() { return meta.getPlaneTheZ(0, pp); });
			var c = this.get(function() { return meta.getPlaneTheC(0, pp); });
			var tt = this.get(function() { return meta.getPlaneTheT(0, pp); });
			if (z === null || c === null || tt === null) continue;
			if (Number(z.getValue()) != 0 || Number(c.getValue()) != 0) continue;
			var ti2 = Number(tt.getValue());
			if (!(ti2 >= 0 && ti2 < nt)) continue;
			var d = this.qty(this.get(function() { return meta.getPlaneDeltaT(0, pp); }), U.SECOND);
			if (d == "" || isNaN(Number(d))) continue;
			at[ti2] = Number(d);
		}
		return at;
	},
	// THE FRAMES' OWN TIMES, the plane times above, only
	// when every frame states one and they strictly increase; null otherwise,
	// and then nothing here changes what the file is read at
	frameTimes: function(meta, nt) {
		if (nt < 2) return null;
		var at = this.planeTimes(meta, nt);
		for (var k = 0; k < at.length; k++) {
			if (isNaN(at[k])) return null;
			if (k > 0 && !(at[k] > at[k - 1])) return null;
		}
		return at;
	},
	// A number to the microsecond, as the ledger and the times are written
	us: function(x) { return Number(Number(x).toFixed(6)); },
	// THE ONE RULE FOR A FILE'S FRAME INTERVAL, the one the agreement check
	// compares (read's FrameInterval) and the conversion writes before any
	// override: stated, what the importer puts in (interval), unless the
	// frames' own times (frameTimes, times) give a median step more than TOL
	// from it, or the file states none, when it is the median step. Answers
	//   used      that interval, s ("" for none)
	//   stated    the importer's, s ("" for none)
	//   recorded  the median step, s ("" with no times)
	//   state     none (no usable times, so used is stated), agrees (used is
	//             stated, no pause), differs (used is the median, no pause),
	//             uneven (a pause, a step PAUSE times the median or more)
	//   even      every step within EVEN of the median
	//   min, max  the shortest and longest steps, s
	//   pauses    [frame before it, 1-based, the step, s, the next frame's time
	//             from frame 1, s] per pause
	//   times     each frame's time from frame 1, s
	clock: function(stated, times) {
		var out = { used: this.str(stated), stated: this.str(stated), recorded: "", state: "none", even: true,
			min: "", max: "", pauses: [], times: [] };
		if (!times || times.length < 2) return out;
		var steps = [];
		for (var k = 1; k < times.length; k++) steps.push(times[k] - times[k - 1]);
		var sorted = steps.slice(0).sort(function(a, b) { return a - b; });
		var n = sorted.length;
		var med = (n % 2 == 1) ? sorted[(n - 1) / 2] : (sorted[n / 2 - 1] + sorted[n / 2]) / 2;
		for (var t = 0; t < times.length; t++) out.times.push(this.us(times[t] - times[0]));
		out.recorded = this.numText(this.us(med));
		out.min = this.numText(this.us(sorted[0]));
		out.max = this.numText(this.us(sorted[n - 1]));
		for (var j = 0; j < steps.length; j++) {
			if (Math.abs(steps[j] - med) > this.EVEN * med) out.even = false;
			if (steps[j] >= this.PAUSE * med) out.pauses.push([j + 1, this.us(steps[j]), out.times[j + 1]]);
		}
		var s = Number(out.stated);
		var agrees = (out.stated != "" && !isNaN(s) && s > 0 && this.near(s, med));
		if (!agrees) out.used = out.recorded;
		out.state = (out.pauses.length > 0) ? "uneven" : (agrees ? "agrees" : "differs");
		return out;
	},
	// A file's clock (series 0), from its reader: an empty one for a single frame
	clockOf: function(meta, reader, path) {
		var nt = reader.getSizeT();
		if (nt < 2) return { used: "", stated: "", recorded: "", state: "", even: true, min: "", max: "", pauses: [], times: [] };
		return this.clock(this.interval(meta, reader, path), this.frameTimes(meta, nt));
	},
	// ONE FILE'S CLOCK FOR SETUP, each field led by its letter (Setup's split
	// drops an empty field): OK|u:used|s:stated|r:recorded|k:state|n:min|x:max|
	// e:1 or 0 (even)|p:pauses, each "frame:step:time" and space-separated|
	// t:the times, comma-separated. ERROR|<why> when it cannot be read
	clockLine: function(path) {
		var rec = this.read(path);
		if (rec.Error != "") return "ERROR|" + rec.Error;
		var c = rec.Clock;
		if (!c) return "ERROR|no clock read";
		var pz = [];
		for (var i = 0; i < c.pauses.length; i++) pz.push(c.pauses[i].join(":"));
		return ["OK", "u:" + c.used, "s:" + c.stated, "r:" + c.recorded, "k:" + c.state, "n:" + c.min, "x:" + c.max,
			"e:" + (c.even ? "1" : "0"), "p:" + pz.join(" "), "t:" + c.times.join(",")].join("|");
	},
	// Each of several files' clockLine, one line each in the order given, the
	// paths one per line: one script compiled for the lot
	clockLines: function(paths) {
		var ps = ("" + paths).split("\n"), out = [];
		for (var i = 0; i < ps.length; i++) {
			if (ps[i] == "") continue;
			var line;
			try { line = this.clockLine(ps[i]); } catch (e) { line = "ERROR|" + this.clean("" + e); }
			out.push(line.replace(/[\r\n]+/g, " "));
		}
		return out.join("\n");
	},
	// THE ACQUISITION FIELDS OF A BOUND FILE'S IMAGE im (nc channels), from
	// OME: { Exposure, Light, Gain, Offset, Pinhole, Name, Excitation,
	// Emission, LightWavelength } one value per channel as the cache holds
	// it, and Objective. A Zeiss CZI's exposure is its vendor key's instead,
	// Information|Image|Channel|ExposureTime:
	// OME's is the experiment's first N tracks, inactive ones included,
	// and wrong when there is one. A list the Id guard or the count rule
	// refuses states none (D2); with no list, OME's as before
	acquired: function(b, im, nc) {
		var self = this;
		var meta = b.meta, reader = b.reader;
		var U = Packages.ome.units.UNITS;
		var a = { Exposure: [], Light: [], Gain: [], Offset: [], Pinhole: [], Name: [], Excitation: [], Emission: [],
			LightWavelength: [], Objective: "" };
		var c;
		for (c = 0; c < nc; c++) {
			var cc = c;
			var att = this.get(function() { return meta.getChannelLightSourceSettingsAttenuation(im, cc); });
			// A Float: seven figures, so 0.9 is not 0.8999999761581421
			a.Light.push((att === null || att.getValue() === null) ? "" : this.numText(Number(Number(att.getValue()).toPrecision(7))));
			var g = this.get(function() { return meta.getDetectorSettingsGain(im, cc); });
			a.Gain.push(g === null ? "" : this.numText(g));
			var o = this.get(function() { return meta.getDetectorSettingsOffset(im, cc); });
			a.Offset.push(o === null ? "" : this.numText(o));
			a.Pinhole.push(this.qty(this.get(function() { return meta.getChannelPinholeSize(im, cc); }), U.MICROMETER));
			a.Name.push(this.clean(this.get(function() { return meta.getChannelName(im, cc); })));
			a.Excitation.push(this.qty(this.get(function() { return meta.getChannelExcitationWavelength(im, cc); }), U.NANOMETER));
			a.Emission.push(this.qty(this.get(function() { return meta.getChannelEmissionWavelength(im, cc); }), U.NANOMETER));
			a.LightWavelength.push(this.qty(this.get(function() { return meta.getChannelLightSourceSettingsWavelength(im, cc); }), U.NANOMETER));
			a.Exposure.push([]);
		}
		// Each channel's distinct exposures, from its planes
		var np = 0;
		try { np = meta.getPlaneCount(im); } catch (e1) { np = 0; }
		for (var p = 0; p < np; p++) {
			var pp = p;
			var theC = this.get(function() { return meta.getPlaneTheC(im, pp); });
			if (theC === null) continue;
			var ci = Number(theC.getValue());
			if (isNaN(ci) || ci < 0 || ci >= nc) continue;
			var ev = this.qty(this.get(function() { return meta.getPlaneExposureTime(im, pp); }), U.MILLISECOND);
			if (ev != "" && a.Exposure[ci].indexOf(ev) < 0) a.Exposure[ci].push(ev);
		}
		for (c = 0; c < nc; c++) {
			a.Exposure[c].sort(function(x, y) { return Number(x) - Number(y); });
			a.Exposure[c] = a.Exposure[c].join("/");
		}
		if (("" + reader.getFormat()) == "Zeiss CZI") {
			var ex = AcquisitionKeys.cziExposure(AcquisitionKeys.fromReader(reader), nc);
			if (ex !== null) {
				for (c = 0; c < nc; c++) a.Exposure[c] = (AcquisitionKeys.isRefused(ex) || ex[c] === null) ? "" : this.numText(ex[c]);
			}
		}
		// The objective, through the image's own link
		var oid = this.get(function() { return meta.getObjectiveSettingsID(im); });
		if (oid !== null) {
			var ni = 0;
			try { ni = meta.getInstrumentCount(); } catch (e2) { ni = 0; }
			for (var i = 0; i < ni && a.Objective == ""; i++) {
				var ii = i;
				var no = 0;
				try { no = meta.getObjectiveCount(ii); } catch (e3) { no = 0; }
				for (var k = 0; k < no; k++) {
					var kk = k;
					var id = this.get(function() { return meta.getObjectiveID(ii, kk); });
					if (id === null || ("" + id) != ("" + oid)) continue;
					a.Objective = this.clean(this.get(function() { return meta.getObjectiveModel(ii, kk); }));
					break;
				}
			}
		}
		return a;
	},
	// THE SAME FIELDS FROM A CONVERTED TIFF'S INFO (the info route), by
	// AcquisitionKeys.fields: the source's channels, as the cache holds them
	fromInfo: function(T, fmt, nc) {
		var f = AcquisitionKeys.fields(T, fmt, nc);
		var a = { Objective: (f.Objective === null) ? "" : this.clean(f.Objective) };
		for (var h in this.PER_CHANNEL) {
			var vals = f[h], out = [];
			for (var c = 0; c < nc; c++) {
				var v = (vals === null || c >= vals.length) ? null : vals[c];
				if (v === null) out.push("");
				else if (h == "Name") out.push(this.clean(v));
				else if (h == "Light") out.push(this.numText(Number(Number(v).toPrecision(7))));
				else out.push(this.numText(v));
			}
			a[h] = out;
		}
		return a;
	},
	// The acquisition fields a, of the source's channels, in the TIFF's nc
	// slots by map (AcquisitionKeys.mapChannels); every channel none when the
	// slots cannot be placed
	// The route's map of the TIFF's slots (through every TIFF in between, by
	// their labels), when it has one per slot of the nc read here; else null
	slotMap: function(res, nc) {
		return (res.map !== null && res.map.length == nc) ? res.map : null;
	},
	toSlots: function(rec, a, map, nc) {
		for (var h in this.PER_CHANNEL) {
			var out = [];
			for (var c = 0; c < nc; c++) {
				var s = (map === null || c >= map.length) ? -1 : map[c];
				out.push((s >= 0 && s < a[h].length) ? a[h][s] : "");
			}
			rec[h] = out;
		}
		rec.Objective = a.Objective;
	},
	// EVERY FIELD OF A FILE'S SERIES 0, the header only. Its route
	// (AcquisitionKeys.resolve, MetadataFrom) says where the acquisition
	// fields come from: the file itself (source), the native file a converted
	// TIFF was made from (original), the TIFF's Info (info), or nowhere
	// (none). The dimensions, scale, timing and bit depth are always the
	// file's own: it is what gets measured
	read: function(path) {
		var self = this;
		var rec = this.blank();
		var b = null, res = null;
		var U = Packages.ome.units.UNITS;
		try {
			res = AcquisitionKeys.resolve(path);
			b = AcquisitionKeys.bind(path);
			var reader = b.reader, meta = b.meta;
			reader.setSeries(0);
			var im = 0;
			var nc = 0;
			try { nc = meta.getChannelCount(im); } catch (e0) { nc = reader.getSizeC(); }
			rec.Channels = "" + nc;
			rec.SizeZ = "" + reader.getSizeZ();
			rec.MetadataFrom = res.route;
			var c, h;
			if (res.route == "source") {
				var a = this.acquired(b, im, nc);
				for (h in this.PER_CHANNEL) rec[h] = a[h];
				rec.Objective = a.Objective;
			} else if (res.route == "original") {
				var o = res.bound;
				var on = 0;
				try { on = o.meta.getChannelCount(res.series); } catch (e5) { on = o.reader.getSizeC(); }
				this.toSlots(rec, this.acquired(o, res.series, on), this.slotMap(res, nc), nc);
			} else if (res.route == "info") {
				this.toSlots(rec, this.fromInfo(res.table, res.fmt, res.nSource), this.slotMap(res, nc), nc);
			} else {
				for (h in this.PER_CHANNEL) {
					rec[h] = [];
					for (c = 0; c < nc; c++) rec[h].push("");
				}
			}
			rec.PixelX = this.qty(this.get(function() { return meta.getPixelsPhysicalSizeX(im); }), U.MICROMETER);
			rec.PixelY = this.qty(this.get(function() { return meta.getPixelsPhysicalSizeY(im); }), U.MICROMETER);
			rec.ZStep = this.qty(this.get(function() { return meta.getPixelsPhysicalSizeZ(im); }), U.MICROMETER);
			rec.SizeT = "" + reader.getSizeT();
			// The one rule (clock): the importer's, or the frames' own median step.
			// Clock is the whole answer, kept off the cache (toRow writes CACHE_HEAD)
			rec.Clock = this.clockOf(meta, reader, path);
			rec.FrameInterval = rec.Clock.used;
			rec.FrameStated = rec.Clock.stated;
			rec.FrameTiming = rec.Clock.state;
			rec.PixelType = this.clean(this.get(function() { return meta.getPixelsType(im); }));
			var sb = this.get(function() { return meta.getPixelsSignificantBits(im); });
			rec.SignificantBits = (sb === null) ? "" : this.numText(sb.getValue());
		} catch (e) {
			rec.Error = this.clean("" + e).substring(0, 160);
			rec.MetadataFrom = "";
		}
		AcquisitionKeys.close(b);
		if (res !== null) AcquisitionKeys.close(res.bound);
		return rec;
	},

	// ================= the cache =================

	toRow: function(rec) {
		var out = [];
		for (var i = 0; i < this.CACHE_HEAD.length; i++) {
			var h = this.CACHE_HEAD[i];
			var v = rec[h];
			if (this.PER_CHANNEL[h]) v = v.join("|");
			out.push(this.cell(v));
		}
		return out.join(",");
	},
	fromCells: function(c) {
		var rec = this.blank();
		for (var i = 0; i < this.CACHE_HEAD.length; i++) {
			var h = this.CACHE_HEAD[i];
			var v = (i < c.length) ? c[i] : "";
			if (this.PER_CHANNEL[h]) rec[h] = (v == "" && rec.Channels == "0") ? [] : v.split("|");
			else rec[h] = v;
		}
		// A channel field holds exactly one value per channel
		var nc = parseInt(rec.Channels, 10);
		if (isNaN(nc)) nc = 0;
		for (var h2 in this.PER_CHANNEL) {
			var a = rec[h2];
			if (!(a instanceof Array)) a = [];
			while (a.length < nc) a.push("");
			if (a.length > nc) a.length = nc;
			rec[h2] = a;
		}
		return rec;
	},
	loadCache: function(cachePath) {
		var map = {};
		var ls = this.lines(this.readText(cachePath));
		if (ls.length < 1 || ls[0] != this.CACHE_HEAD.join(",")) return map;
		for (var i = 1; i < ls.length; i++) {
			var rec = this.fromCells(this.cells(ls[i]));
			map[rec.Condition + "\t" + rec.File] = rec;
		}
		return map;
	},
	saveCache: function(cachePath, map, order) {
		var out = [this.CACHE_HEAD.join(",")];
		for (var i = 0; i < order.length; i++) {
			if (map[order[i]]) out.push(this.toRow(map[order[i]]));
		}
		this.writeText(cachePath, out.join("\n") + "\n");
	},
	// The source list Setup writes: condition, file (as the metadata manifest
	// names it), the full path, one per line, tab-separated
	sources: function(listPath) {
		var out = [];
		var ls = this.lines(this.readText(listPath));
		for (var i = 0; i < ls.length; i++) {
			var p = ls[i].split("\t");
			if (p.length < 3) continue;
			out.push({ cond: p[0], file: p[1], path: p[2], key: p[0] + "\t" + p[1] });
		}
		return out;
	},
	// Sources from..from+count-1 of the list read into the cache when theirs is
	// stale; on the last chunk the cache keeps the listed sources alone.
	// Answers "OK|<read>|<failed>"
	readChunk: function(listPath, cachePath, from, count) {
		var src = this.sources(listPath);
		var map = this.loadCache(cachePath);
		var nRead = 0, nFail = 0;
		var to = Math.min(src.length, from + count);
		for (var i = from; i < to; i++) {
			var s = src[i];
			var f = new Packages.java.io.File(s.path);
			var size = "" + Number(f.length());
			var mod = "" + Number(f.lastModified());
			var old = map[s.key];
			if (old && old.Size == size && old.Modified == mod && old.Error == "") continue;
			var rec = this.read(s.path);
			rec.Condition = s.cond;
			rec.File = s.file;
			rec.Size = size;
			rec.Modified = mod;
			map[s.key] = rec;
			nRead++;
			if (rec.Error != "") nFail++;
		}
		var order = [];
		if (to >= src.length) {
			for (var j = 0; j < src.length; j++) order.push(src[j].key);
		} else {
			for (var k in map) order.push(k);
		}
		this.saveCache(cachePath, map, order);
		return "OK|" + nRead + "|" + nFail;
	},

	// ================= what is stated, and its words =================

	// A number for the window: four significant figures, no trailing zeros
	show: function(v) {
		var s = this.str(v);
		var n = Number(s);
		if (s == "" || isNaN(n)) return s;
		if (Math.abs(n) >= 10000) return "" + Math.round(n);
		var t = n.toPrecision(4);
		if (t.indexOf("e") >= 0) return "" + n;
		if (t.indexOf(".") >= 0) t = t.replace(/0+$/, "").replace(/\.$/, "");
		return t;
	},
	// A channel's value of key k in the record, for the window; "" when stated none
	value: function(rec, k, c) {
		var self = this;
		var at = function(field) { return (c < rec[field].length) ? rec[field][c] : ""; };
		if (k == "exposure") {
			var e = at("Exposure");
			if (e == "") return "";
			var parts = e.split("/");
			for (var i = 0; i < parts.length; i++) parts[i] = self.show(parts[i]);
			return parts.join(" or ") + (isNaN(Number(parts[0])) ? "" : " ms");
		}
		if (k == "light") return this.show(at("Light"));
		if (k == "gain") {
			var g = at("Gain"), o = at("Offset");
			if (g == "" && o == "") return "";
			if (o == "") return "gain " + this.show(g);
			if (g == "") return "offset " + this.show(o);
			return "gain " + this.show(g) + ", offset " + this.show(o);
		}
		if (k == "pinhole") {
			var p = at("Pinhole");
			return (p == "") ? "" : this.show(p) + (isNaN(Number(p)) ? "" : " " + this.UM);
		}
		if (k == "identity") {
			var nm = at("Name"), ex = at("Excitation"), em = at("Emission"), lw = at("LightWavelength");
			var wl = "";
			var nmOf = function(v) { return isNaN(Number(v)) ? v : "" + Math.round(Number(v)); };
			if (ex != "" && em != "") wl = nmOf(ex) + " / " + nmOf(em) + " nm";
			else if (ex != "") wl = nmOf(ex) + " nm";
			else if (em != "") wl = nmOf(em) + " nm";
			else if (lw != "") wl = nmOf(lw) + " nm";
			if (nm != "" && wl != "") return nm + ", " + wl;
			return (nm != "") ? nm : wl;
		}
		return "";
	},
	// A whole-image key's value, for the window
	whole: function(rec, k) {
		if (k == "objective") return rec.Objective;
		if (k == "pixel") {
			if (rec.PixelX == "") return "";
			var x = this.show(rec.PixelX), y = this.show(rec.PixelY);
			var unit = isNaN(Number(rec.PixelX)) ? "" : " " + this.UM + " per pixel";
			if (y != "" && !this.near(rec.PixelX, rec.PixelY)) return x + " x " + y + unit;
			return x + unit;
		}
		if (k == "zstep") {
			if (rec.ZStep == "") return "";
			return this.show(rec.ZStep) + (isNaN(Number(rec.ZStep)) ? "" : " " + this.UM + " between slices");
		}
		if (k == "frame") {
			if (rec.FrameInterval == "") return "";
			return this.show(rec.FrameInterval) + (isNaN(Number(rec.FrameInterval)) ? "" : " s between frames");
		}
		if (k == "bits") {
			var t = rec.PixelType;
			if (t == "") return "";
			var m = /^(u?int|float|double|bit)(\d*)$/.exec(t);
			var word = t;
			if (t == "float") word = "32-bit float";
			else if (t == "double") word = "64-bit float";
			else if (m && m[2] != "") word = m[2] + "-bit";
			if (rec.SignificantBits != "") word = word + ", " + rec.SignificantBits + " bits used";
			return word;
		}
		return "";
	},
	// The channels key k covers, as 0-based indices
	channels: function(rec, k, meas) {
		var nc = parseInt(rec.Channels, 10);
		if (isNaN(nc)) nc = 0;
		var out = [];
		for (var c = 0; c < nc; c++) {
			if (this.MEASURED[k] && meas.indexOf(c + 1) < 0) continue;
			out.push(c);
		}
		return out;
	},
	measList: function(measCsv) {
		var out = [];
		var p = ("" + measCsv).split(",");
		for (var i = 0; i < p.length; i++) {
			var n = parseInt(p[i], 10);
			if (!isNaN(n)) out.push(n);
		}
		return out;
	},
	// What the representative states for key k, in the window's words; ""
	// when it states nothing the key could compare
	stated: function(rec, k, meas) {
		if (!this.CHANNEL_KEYS[k]) {
			if (k == "zstep" && !(parseInt(rec.SizeZ, 10) > 1)) return "";
			if (k == "frame" && !(parseInt(rec.SizeT, 10) > 1)) return "";
			return this.whole(rec, k);
		}
		var cs = this.channels(rec, k, meas);
		var parts = [];
		for (var i = 0; i < cs.length; i++) {
			var v = this.value(rec, k, cs[i]);
			if (v != "") parts.push("Ch" + (cs[i] + 1) + " " + v);
		}
		return parts.join("  " + String.fromCharCode(183) + "  ");
	},
	// THE METADATA AGREEMENT CHECK's rows: "OK", then
	// "section<tab>key<tab>head<tab>text" per key the representative states, in
	// KEYS order, and last "route<tab><MetadataFrom>" when the route is known
	// (Setup's parsers skip a line of fewer than four fields); "ERROR|<why>"
	// when it cannot be read. The OK tells a representative stating nothing
	// from a script that failed and answered ""
	offer: function(path, measCsv) {
		var rec = this.read(path);
		if (rec.Error != "") return "ERROR|" + rec.Error;
		return this.offerRec(rec, measCsv);
	},
	// The same rows for a stored reference (a repeat: analysis 1's
	// representative, kept in its repeat settings), read by fromStored
	offerRow: function(colsCsv, rowCsv, measCsv) {
		var rec = this.fromStored(colsCsv, rowCsv);
		if (rec.Error != "") return "ERROR|" + rec.Error;
		return this.offerRec(rec, measCsv);
	},
	offerRec: function(rec, measCsv) {
		var meas = this.measList(measCsv);
		var out = ["OK"];
		for (var i = 0; i < this.KEYS.length; i++) {
			var k = this.KEYS[i];
			var text = this.stated(rec, k, meas);
			if (text == "") continue;
			if (k == "exposure") text = text + ". Untick if exposure was set automatically.";
			if (k == "frame") text = text + ". Untick if timing does not matter to your measurement.";
			out.push((this.CHANNEL_KEYS[k] ? "Channel settings" : "General settings") + "\t" + k + "\t" + this.HEADS[k] + "\t" + text);
		}
		if (this.str(rec.MetadataFrom) != "") out.push("route\t" + rec.MetadataFrom);
		return out.join("\n");
	},
	// THE RECORD'S LINE ON WHERE THE SOURCES' ACQUISITION DETAILS CAME FROM,
	// counted over the cache's MetadataFrom: "" when no source is a TIFF that
	// lacks its original (every one read from a native file or its original).
	// Row by row, not by for-in over loadCache's map: on Nashorn a for-in over
	// an object of more than 511 keys can miss some
	routeLine: function(cachePath) {
		var ls = this.lines(this.readText(cachePath));
		var n = { source: 0, original: 0, info: 0, none: 0 };
		if (ls.length < 1 || ls[0] != this.CACHE_HEAD.join(",")) return "";
		for (var i = 1; i < ls.length; i++) {
			var r = this.str(this.fromCells(this.cells(ls[i])).MetadataFrom);
			if (r == "source" || r == "original" || r == "info" || r == "none") n[r]++;
		}
		if (n.info + n.none == 0) return "";
		var parts = [];
		if (n.source + n.original > 0) parts.push((n.source + n.original) + " read from the original files");
		if (n.info > 0) parts.push(n.info + " from a TIFF's own record");
		if (n.none > 0) parts.push(n.none + (n.none == 1 ? " TIFF" : " TIFFs") + " stating none");
		return "Acquisition details: " + parts.join(", ");
	},
	// THE REPRESENTATIVE KEPT FOR A LATER ANALYSIS (Setup's repeat settings):
	// the file's cache row, read now, in CACHE_HEAD order, so a later Setup can
	// compare its images with this one without the file (fromCells reads it
	// back); "ERROR|<why>" when it cannot be read
	referenceRow: function(path) {
		var rec = this.read(path);
		if (rec.Error != "") return "ERROR|" + rec.Error;
		return this.toRow(rec);
	},
	// That row read back: each CACHE_HEAD field taken by its name among the
	// columns the row was written under (Reference.MetadataColumns), so a row
	// kept under other columns still reads, a column it lacks as stated none
	fromStored: function(colsCsv, rowCsv) {
		var cols = this.cells(this.str(colsCsv)), vals = this.cells(this.str(rowCsv)), c = [];
		for (var i = 0; i < this.CACHE_HEAD.length; i++) {
			var at = cols.indexOf(this.CACHE_HEAD[i]);
			c.push((at >= 0 && at < vals.length) ? vals[at] : "");
		}
		return this.fromCells(c);
	},

	// ================= the comparison =================

	near: function(a, b) {
		var x = Number(a), y = Number(b);
		if (isNaN(x) || isNaN(y)) return ("" + a) == ("" + b);
		if (x == y) return true;
		return Math.abs(x - y) <= this.TOL * Math.max(Math.abs(x), Math.abs(y));
	},
	// Two numbers, or two sets of them joined by "/" (a channel's exposures),
	// that agree: every value of each within TOL of one of the other's, so a
	// stack whose planes jitter about one exposure agrees with that exposure
	nearAll: function(a, b) {
		var p = ("" + a).split("/"), q = ("" + b).split("/");
		var self = this;
		var covered = function(xs, ys) {
			for (var i = 0; i < xs.length; i++) {
				var hit = false;
				for (var j = 0; j < ys.length && !hit; j++) if (self.near(xs[i], ys[j])) hit = true;
				if (!hit) return false;
			}
			return true;
		};
		return covered(p, q) && covered(q, p);
	},
	sameNm: function(a, b) {
		var x = Number(a), y = Number(b);
		if (isNaN(x) || isNaN(y)) return ("" + a) == ("" + b);
		return Math.round(x) == Math.round(y);
	},
	// One channel field: 1 agrees, 0 differs, -1 the file states none,
	// 2 the representative states none (not compared)
	one: function(rep, file, how) {
		if (rep == "") return 2;
		if (file == "") return -1;
		if (how == "text") return (rep == file) ? 1 : 0;
		if (how == "nm") return this.sameNm(rep, file) ? 1 : 0;
		return this.nearAll(rep, file) ? 1 : 0;
	},
	// The fields behind a channel key, and how each compares
	FIELDS_OF: {
		exposure: [["Exposure", "num"]], light: [["Light", "num"]], gain: [["Gain", "num"], ["Offset", "num"]],
		pinhole: [["Pinhole", "num"]],
		identity: [["Name", "text"], ["Excitation", "nm"], ["Emission", "nm"], ["LightWavelength", "nm"]]
	},
	// Key k for one file: { state: 1 agrees, 0 differs, -1 states none, 2 not
	// compared; diff: the channels that differ }. Differs wins over none
	compare: function(rep, rec, k, meas) {
		var res = { state: 2, diff: [] };
		var states = [];
		if (this.CHANNEL_KEYS[k]) {
			var cs = this.channels(rep, k, meas);
			var fs = this.FIELDS_OF[k];
			for (var i = 0; i < cs.length; i++) {
				var c = cs[i];
				var chDiff = false;
				for (var j = 0; j < fs.length; j++) {
					var rv = (c < rep[fs[j][0]].length) ? rep[fs[j][0]][c] : "";
					var fv = (c < rec[fs[j][0]].length) ? rec[fs[j][0]][c] : "";
					var s = this.one(rv, fv, fs[j][1]);
					states.push(s);
					if (s == 0) chDiff = true;
				}
				if (chDiff) res.diff.push(c);
			}
		} else if (k == "objective") {
			states.push(this.one(rep.Objective, rec.Objective, "text"));
		} else if (k == "pixel") {
			states.push(this.one(rep.PixelX, rec.PixelX, "num"));
			states.push(this.one(rep.PixelY, rec.PixelY, "num"));
		} else if (k == "zstep") {
			if (parseInt(rep.SizeZ, 10) > 1) states.push(this.one(rep.ZStep, rec.ZStep, "num"));
		} else if (k == "frame") {
			if (parseInt(rep.SizeT, 10) > 1) states.push(this.one(rep.FrameInterval, rec.FrameInterval, "num"));
		} else if (k == "bits") {
			states.push(this.one(rep.PixelType, rec.PixelType, "text"));
			states.push(this.one(rep.SignificantBits, rec.SignificantBits, "text"));
		}
		var any = function(v) { for (var q = 0; q < states.length; q++) if (states[q] == v) return true; return false; };
		if (any(0)) res.state = 0;
		else if (any(-1)) res.state = -1;
		else if (any(1)) res.state = 1;
		return res;
	},

	// The image list Setup writes for the review: index, condition, image (the
	// file later stages read), and its source's condition, file and full path,
	// one per line, tab-separated; an image with no source found is left out
	images: function(imagesPath) {
		var out = [];
		var ls = this.lines(this.readText(imagesPath));
		for (var i = 0; i < ls.length; i++) {
			var p = ls[i].split("\t");
			if (p.length < 6) continue;
			out.push({ index: parseInt(p[0], 10), cond: p[1], image: p[2], key: p[3] + "\t" + p[4], path: this.canon(p[5]) });
		}
		return out;
	},
	canon: function(p) {
		try { return "" + new Packages.java.io.File(p).getCanonicalPath(); } catch (e) { return "" + p; }
	},
	// One row's sentence: what differs, against the representative's value;
	// who names the representative, "the representative image" when ""
	sentence: function(rep, k, recs, diffs, who) {
		var self = this;
		var repName = (this.str(who) == "") ? "the representative image" : this.str(who);
		var joinWords = function(a) {
			if (a.length <= 1) return a.join("");
			return a.slice(0, a.length - 1).join(", ") + " and " + a[a.length - 1];
		};
		var orWords = function(a) {
			var b = a.slice(0, 3);
			var t = (b.length <= 1) ? b.join("") : b.slice(0, b.length - 1).join(", ") + " or " + b[b.length - 1];
			if (a.length > 3) t = t + " among others";
			return t;
		};
		if (this.CHANNEL_KEYS[k]) {
			var chans = [];
			for (var i = 0; i < diffs.length; i++) for (var j = 0; j < diffs[i].length; j++) {
				if (chans.indexOf(diffs[i][j]) < 0) chans.push(diffs[i][j]);
			}
			chans.sort(function(a, b) { return a - b; });
			if (chans.length != 1) {
				var names = [];
				for (var n = 0; n < chans.length; n++) names.push("Ch" + (chans[n] + 1));
				return joinWords(names) + " differ from " + repName + ".";
			}
			var c = chans[0];
			var vals = [];
			for (var r = 0; r < recs.length; r++) {
				var v = this.value(recs[r], k, c);
				if (v != "" && vals.indexOf(v) < 0) vals.push(v);
			}
			var verb = (k == "identity") ? " is " : " at ";
			var repVerb = (k == "identity") ? " has " : " is at ";
			return "Ch" + (c + 1) + verb + orWords(vals) + ", where " + repName + repVerb + this.value(rep, k, c) + ".";
		}
		var ws = [];
		for (var w = 0; w < recs.length; w++) {
			var wv = this.whole(recs[w], k);
			if (wv != "" && ws.indexOf(wv) < 0) ws.push(wv);
		}
		var repV = this.whole(rep, k);
		if (k == "objective") {
			if (ws.length == 1) return "Taken with " + ws[0] + ", where " + repName + " was taken with " + repV + ".";
			return "Taken with " + ws.length + " other objectives, where " + repName + " was taken with " + repV + ".";
		}
		return orWords(ws) + ", where " + repName + " is " + repV + ".";
	},
	// THE COMPARISON for the Image exclusion review. Each image is judged by its
	// source's cache row against the representative's (read here); the
	// representative is never judged against itself. Writes, tab-separated:
	//   membersPath  "<key>\t<image index>", one per image that differs
	//   viewPath     "<key>\tH\t<column>..."         the View table's columns
	//                "<key>\tR\t<value>..."          the representative's
	//                "<key>\tI\t<index>\t<condition>\t<image>\t<d|s>:<value>..."
	//   comparedPath "<image index>", one per image whose source was read, so
	//                Setup can tell an image that agrees from one not compared
	// and answers "OK", then a line per key that differs, in KEYS order:
	// "<key>\t<head>\t<sentence>\t<images>"; "ERROR|<why>" when the
	// representative cannot be read
	judge: function(imagesPath, cachePath, repPath, keysCsv, measCsv, membersPath, viewPath, comparedPath) {
		var rep = this.read(repPath);
		if (rep.Error != "") return "ERROR|" + rep.Error;
		return this.judgeRec(imagesPath, cachePath, rep, this.canon(repPath), keysCsv, measCsv, membersPath, viewPath, comparedPath, "");
	},
	// THE SAME COMPARISON AGAINST A STORED ROW, for a repeat, which has no
	// representative image of its own (Setup's repeat mode): analysis 1's,
	// its cache row and the columns it was written under (fromStored). No
	// image is its source, so every image is compared; who names it in each
	// sentence ("analysis 1's representative image")
	judgeRow: function(imagesPath, cachePath, colsCsv, rowCsv, keysCsv, measCsv, membersPath, viewPath, comparedPath, who) {
		var rep = this.fromStored(colsCsv, rowCsv);
		if (rep.Error != "") return "ERROR|" + rep.Error;
		return this.judgeRec(imagesPath, cachePath, rep, "", keysCsv, measCsv, membersPath, viewPath, comparedPath, who);
	},
	// The comparison against the record rep, whose own source is repFile ("" for
	// none); who as sentence takes it
	judgeRec: function(imagesPath, cachePath, rep, repFile, keysCsv, measCsv, membersPath, viewPath, comparedPath, who) {
		var meas = this.measList(measCsv);
		var keys = ("" + keysCsv).split(",");
		var map = this.loadCache(cachePath);
		var imgs = this.images(imagesPath);
		var members = [], view = [], out = ["OK"];
		var compared = [];
		for (var ci = 0; ci < imgs.length; ci++) {
			var cr = map[imgs[ci].key];
			if (imgs[ci].path == repFile || (cr && cr.Error == "")) compared.push(imgs[ci].index);
		}
		this.writeText(comparedPath, compared.join("\n") + (compared.length ? "\n" : ""));
		for (var ki = 0; ki < this.KEYS.length; ki++) {
			var k = this.KEYS[ki];
			if (keys.indexOf(k) < 0) continue;
			if (this.stated(rep, k, meas) == "") continue;
			var keep = [], keepRecs = [], keepDiffs = [];
			for (var i = 0; i < imgs.length; i++) {
				// The representative's own source is the reference
				if (imgs[i].path == repFile) continue;
				var rec = map[imgs[i].key];
				if (!rec || rec.Error != "") continue;
				var res = this.compare(rep, rec, k, meas);
				if (res.state != 0) continue;
				keep.push(imgs[i]);
				keepRecs.push(rec);
				keepDiffs.push(res.diff);
			}
			if (keep.length == 0) continue;
			out.push(k + "\t" + this.HEADS[k] + "\t" + this.sentence(rep, k, keepRecs, keepDiffs, who) + "\t" + keep.length);
			// The View table: a column per channel the key covers, or one
			var cols = [];
			var cs = this.CHANNEL_KEYS[k] ? this.channels(rep, k, meas) : [];
			var heads = [], repVals = [];
			if (cs.length > 0) {
				for (var q = 0; q < cs.length; q++) {
					if (this.value(rep, k, cs[q]) == "") continue;
					cols.push(cs[q]);
					heads.push("Ch" + (cs[q] + 1));
					repVals.push(this.value(rep, k, cs[q]));
				}
			} else {
				heads.push(this.HEADS[k]);
				repVals.push(this.whole(rep, k));
			}
			view.push(k + "\tH\t" + heads.join("\t"));
			view.push(k + "\tR\t" + repVals.join("\t"));
			for (var m = 0; m < keep.length; m++) {
				members.push(k + "\t" + keep[m].index);
				var row = [k, "I", keep[m].index, keep[m].cond, keep[m].image];
				if (cols.length > 0) {
					for (var x = 0; x < cols.length; x++) {
						var fv = this.value(keepRecs[m], k, cols[x]);
						var d = keepDiffs[m].indexOf(cols[x]) >= 0;
						row.push((d ? "d:" : "s:") + (fv == "" ? "not stated" : fv));
					}
				} else {
					var wv = this.whole(keepRecs[m], k);
					row.push("d:" + (wv == "" ? "not stated" : wv));
				}
				view.push(row.join("\t"));
			}
		}
		this.writeText(membersPath, members.join("\n") + (members.length ? "\n" : ""));
		this.writeText(viewPath, view.join("\n") + (view.length ? "\n" : ""));
		return out.join("\n");
	},

	// ================= the Image exclusion window =================
	//
	// Built on Options sheet.js, evaluated before this file: its look (face,
	// label, sentence, button, heading) and its present(), which shows, waits
	// and answers. THE SPEC:
	//   title      the window's title, and the heading in it
	//   note       lines under the heading, "\n" between them
	//   sections   [ { head, note, warn, rows: [ { key, head, text, n, start } ] } ];
	//              a section with no row is not drawn. warn: true draws it as
	//              a yellow warning above the white card, its rows opening on
	//              Keep (Setup's saturated images and pixels at zero). A
	//              row's start, "keep" or "exclude", is the answer it opens on
	//              (a repeat's stored answer); absent, its section's
	//   of         the images checked, each row's "of"
	//   members    the members file: "<key>\t<image index>" per line
	//   view       the view file (judge's format; Setup adds the saturation
	//              and zero rows' lines in it)
	//   unit       "image" (the saturation and metadata review, after
	//              conversion; absent reads as it) or "file" (the structure
	//              review, before conversion)
	//   reference  what the View calls the representative, "the
	//              representative image" when absent
	//   scripted   "" for the operator; anything else is the answer
	// In the image review every row opens on Keep. In the
	// file review every row opens on Exclude but a warning's: a file of another
	// structure cannot be converted coherently and excluded later. A row's
	// start says otherwise in either. THE ANSWER:
	// "<key>=keep" or "<key>=exclude" per row, then "button=Continue"; CLOSED
	// when the window was closed; HEADLESS with no screen.
	PICKED: 0xE5F1FB,
	ROW_TEXT_W: 360,
	// The warning's yellow and its edge; its heading is the sheet's AMBER
	WARN_BG: 0xFFF4CE,
	WARN_EDGE: 0xE3C66E,

	// Which images each row names, from the members file
	membership: function(path) {
		var out = {};
		var ls = this.lines(this.readText(path));
		for (var i = 0; i < ls.length; i++) {
			var p = ls[i].split("\t");
			if (p.length < 2) continue;
			if (!out[p[0]]) out[p[0]] = [];
			out[p[0]].push(parseInt(p[1], 10));
		}
		return out;
	},
	// The images every row set to Exclude names, each counted once
	excludedCount: function(T) {
		var seen = {}, n = 0;
		for (var i = 0; i < T.rows.length; i++) {
			if (T.choice[i] != 1) continue;
			var ids = T.members[T.rows[i].key] || [];
			for (var j = 0; j < ids.length; j++) {
				if (seen[ids[j]]) continue;
				seen[ids[j]] = true;
				n++;
			}
		}
		return n;
	},
	totalText: function(T) {
		var n = this.excludedCount(T);
		var u = this.str(T.spec.unit) == "file" ? "file" : "image";
		if (n == 0) return "No " + u + "s will be excluded.";
		if (n == 1) return "1 " + u + " will be excluded.";
		return n + " " + u + "s will be excluded.";
	},
	paintChoice: function(b, on) {
		var awt = Packages.java.awt, sw = Packages.javax.swing, O = OptionsSheet;
		b.setBackground(new awt.Color(on ? this.PICKED : O.GREY));
		b.setForeground(new awt.Color(on ? O.BLUE : O.INK));
		b.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(on ? O.BLUE : O.EDGE), on ? 2 : 1),
			on ? sw.BorderFactory.createEmptyBorder(7, 15, 7, 15) : sw.BorderFactory.createEmptyBorder(8, 16, 8, 16)));
	},
	smallButton: function(label) {
		var awt = Packages.java.awt, sw = Packages.javax.swing, O = OptionsSheet;
		var b = new sw.JButton("" + label);
		b.setUI(new sw.plaf.basic.BasicButtonUI());
		b.setFont(O.face(awt.Font.BOLD, 13));
		b.setOpaque(true);
		b.setFocusPainted(false);
		b.setCursor(awt.Cursor.getPredefinedCursor(awt.Cursor.HAND_CURSOR));
		return b;
	},
	place: function(card, comp, x, y, anchor, left, weight, span) {
		var awt = Packages.java.awt;
		var g = new awt.GridBagConstraints();
		g.gridx = x; g.gridy = y; g.gridwidth = span;
		g.anchor = anchor; g.weightx = weight;
		if (span > 1) g.fill = awt.GridBagConstraints.HORIZONTAL;
		g.insets = new awt.Insets(span > 1 ? 0 : 10, left, span > 1 ? 2 : 10, 0);
		card.add(comp, g);
	},
	// Row i's Keep and Exclude, one chosen
	choiceButtons: function(T, i) {
		var awt = Packages.java.awt, sw = Packages.javax.swing;
		var self = this;
		var p = new sw.JPanel(new awt.GridLayout(1, 2, 6, 0));
		p.setOpaque(false);
		var pair = [];
		var press = function(k) {
			return new awt.event.ActionListener({ actionPerformed: function(e) {
				if (T.answer != null) return;
				T.choice[i] = k;
				self.paintChoice(pair[0], k == 0);
				self.paintChoice(pair[1], k == 1);
				T.total.setText(self.totalText(T));
			} });
		};
		var names = ["Keep", "Exclude"];
		for (var k = 0; k < 2; k++) {
			var b = this.smallButton(names[k]);
			b.addActionListener(press(k));
			p.add(b);
			pair.push(b);
		}
		this.paintChoice(pair[0], T.choice[i] == 0);
		this.paintChoice(pair[1], T.choice[i] == 1);
		T.pairs.push(pair);
		return p;
	},
	// A section's note under its heading, a line per "\n", in card's rows from
	// y; returns the next row
	sectionNote: function(card, sec, y) {
		var awt = Packages.java.awt, O = OptionsSheet;
		if (this.str(sec.note) == "") return y;
		var sn = this.str(sec.note).split("\n");
		for (var q = 0; q < sn.length; q++) {
			var nlab = O.label(sn[q], O.face(awt.Font.PLAIN, 13), O.SOFT);
			var ng = new awt.GridBagConstraints();
			ng.gridx = 0; ng.gridy = y++; ng.gridwidth = 4; ng.anchor = awt.GridBagConstraints.NORTHWEST;
			ng.insets = new awt.Insets(q == 0 ? 6 : 0, 0, 0, 0);
			card.add(nlab, ng);
		}
		return y;
	},
	// The answer a row opens on, 1 Exclude or 0 Keep: its own start when it
	// has one, else its section's
	startOf: function(row, start) {
		var s = this.str(row.start);
		if (s == "keep") return 0;
		if (s == "exclude") return 1;
		return start;
	},
	// A section's rows in card from row y, each opening on start (1 Exclude,
	// 0 Keep) or its own (startOf): the sentence, the count, View, Keep and
	// Exclude; returns the next row. A row with fixed: 'exclude' has no choice:
	// "Excluded" stands in place of the buttons and it answers exclude
	addRows: function(T, card, rows, y, start) {
		var awt = Packages.java.awt, sw = Packages.javax.swing, O = OptionsSheet;
		var W = awt.GridBagConstraints.WEST;
		for (var i = 0; i < rows.length; i++) {
			var r = { key: this.str(rows[i].key), head: this.str(rows[i].head), text: this.str(rows[i].text),
				n: parseInt(rows[i].n, 10) };
			var at = T.rows.length;
			var fixed = this.str(rows[i].fixed) == "exclude";
			T.rows.push(r);
			T.choice.push(fixed ? 1 : this.startOf(rows[i], start));
			this.place(card, O.sentence(r.head, r.text, false, this.ROW_TEXT_W), 0, y, W, 0, 1, 1);
			var cnt = O.label("<html><div align=right><b>" + r.n + "</b> of " + T.spec.of
				+ "<br><font color=#505050>" + this.str(T.spec.unit == "file" ? "files" : "images") + "</font></div></html>",
				O.face(awt.Font.PLAIN, 13), O.INK);
			this.place(card, cnt, 1, y, awt.GridBagConstraints.EAST, 16, 0, 1);
			var vb = this.smallButton("View");
			vb.setBackground(new awt.Color(O.GREY));
			vb.setForeground(new awt.Color(O.INK));
			vb.setBorder(sw.BorderFactory.createCompoundBorder(
				sw.BorderFactory.createLineBorder(new awt.Color(O.EDGE), 1),
				sw.BorderFactory.createEmptyBorder(8, 16, 8, 16)));
			vb.addActionListener(this.viewPress(T, at));
			T.views.push(vb);
			this.place(card, vb, 2, y, W, 16, 0, 1);
			if (fixed) {
				// Kept in step with the rows, so pairs[i] is still row i's
				T.pairs.push(null);
				this.place(card, O.label("Excluded", O.face(awt.Font.BOLD, 13), O.INK), 3, y, W, 24, 0, 1);
			} else {
				this.place(card, this.choiceButtons(T, at), 3, y, W, 24, 0, 1);
			}
			y++;
		}
		return y;
	},
	// A WARNING SECTION: the card's rows in a yellow box of their own, its
	// heading amber over a rule in the box's edge, its rows opening on Keep
	warnBox: function(T, sec) {
		var awt = Packages.java.awt, sw = Packages.javax.swing, O = OptionsSheet;
		var box = new sw.JPanel(new awt.GridBagLayout());
		box.setBackground(new awt.Color(this.WARN_BG));
		box.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(this.WARN_EDGE), 1),
			sw.BorderFactory.createEmptyBorder(6, 12, 6, 12)));
		box.setAlignmentX(0);
		var hd = new sw.JPanel(new awt.BorderLayout());
		hd.setOpaque(false);
		hd.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createMatteBorder(0, 0, 1, 0, new awt.Color(this.WARN_EDGE)),
			sw.BorderFactory.createEmptyBorder(0, 0, 4, 0)));
		hd.add(O.label(this.str(sec.head), O.face(awt.Font.BOLD, 15), O.AMBER), awt.BorderLayout.CENTER);
		var hg = new awt.GridBagConstraints();
		hg.gridx = 0; hg.gridy = 0; hg.gridwidth = 4;
		hg.anchor = awt.GridBagConstraints.NORTHWEST; hg.fill = awt.GridBagConstraints.HORIZONTAL;
		hg.insets = new awt.Insets(6, 0, 2, 0);
		box.add(hd, hg);
		var y = this.sectionNote(box, sec, 1);
		this.addRows(T, box, sec.rows, y, 0);
		return box;
	},
	build: function(spec) {
		var awt = Packages.java.awt, sw = Packages.javax.swing, O = OptionsSheet;
		var self = this;
		var T = { spec: spec, answer: null, rows: [], choice: [], pairs: [], views: [], viewFrames: [], buttons: [],
			members: this.membership(spec.members), viewLines: this.lines(this.readText(spec.view)),
			reply: new Packages.java.util.concurrent.atomic.AtomicReference(),
			latch: new Packages.java.util.concurrent.CountDownLatch(1) };
		var f = new sw.JFrame(this.str(spec.title));
		var ijFrame = Packages.ij.IJ.getInstance();
		if (ijFrame != null && ijFrame.getIconImage() != null) f.setIconImage(ijFrame.getIconImage());
		f.setDefaultCloseOperation(sw.WindowConstants.DO_NOTHING_ON_CLOSE);
		T.frame = f;
		var root = new sw.JPanel();
		root.setLayout(new sw.BoxLayout(root, sw.BoxLayout.Y_AXIS));
		root.setBackground(new awt.Color(O.BG));
		root.setBorder(sw.BorderFactory.createEmptyBorder(18, 20, 18, 20));
		root.add(O.label(this.str(spec.title), O.face(awt.Font.BOLD, 18), O.INK));
		var nl = this.str(spec.note).split("\n");
		if (this.str(spec.note) != "") {
			root.add(sw.Box.createVerticalStrut(8));
			for (var n = 0; n < nl.length; n++) root.add(O.label(nl[n], O.face(awt.Font.PLAIN, 14), O.INK));
		}
		root.add(sw.Box.createVerticalStrut(14));
		var card = new sw.JPanel(new awt.GridBagLayout());
		card.setBackground(new awt.Color(O.CARD));
		card.setBorder(sw.BorderFactory.createCompoundBorder(
			sw.BorderFactory.createLineBorder(new awt.Color(O.FRAME), 1),
			sw.BorderFactory.createEmptyBorder(6, 12, 6, 12)));
		card.setAlignmentX(0);
		var y = 0, drawn = 0, warned = 0;
		var secs = spec.sections ? spec.sections : [];
		for (var s = 0; s < secs.length; s++) {
			var sec = secs[s];
			var rows = sec.rows ? sec.rows : [];
			if (rows.length == 0) continue;
			// A warning goes above the card, which is added after the loop
			if (sec.warn === true) {
				if (warned > 0) root.add(sw.Box.createVerticalStrut(12));
				root.add(this.warnBox(T, sec));
				warned++;
				continue;
			}
			var hd = O.heading(this.str(sec.head), "");
			var hg = new awt.GridBagConstraints();
			hg.gridx = 0; hg.gridy = y++; hg.gridwidth = 4;
			hg.anchor = awt.GridBagConstraints.NORTHWEST; hg.fill = awt.GridBagConstraints.HORIZONTAL;
			hg.insets = new awt.Insets(drawn == 0 ? 6 : 20, 0, 2, 0);
			card.add(hd, hg);
			drawn++;
			y = this.sectionNote(card, sec, y);
			// On Keep in the image review, on Exclude in the file review (THE SPEC)
			y = this.addRows(T, card, rows, y, this.str(spec.unit) == "file" ? 1 : 0);
		}
		// The card only with a section in it: a warning alone stands by itself
		if (drawn > 0) {
			if (warned > 0) root.add(sw.Box.createVerticalStrut(12));
			root.add(card);
		}
		root.add(sw.Box.createVerticalStrut(10));
		T.total = O.label(" ", O.face(awt.Font.BOLD, 13), O.INK);
		T.total.setText(this.totalText(T));
		root.add(T.total);
		root.add(sw.Box.createVerticalStrut(14));
		var brow = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
		brow.setOpaque(false);
		brow.setAlignmentX(0);
		var go = O.button("Continue", true);
		go.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) {
			self.closeViews(T);
			O.finish(T, self.answer(T));
		} }));
		brow.add(go);
		T.buttons.push(go);
		root.add(brow);
		f.getRootPane().setDefaultButton(go);
		var none = function(e) {};
		f.addWindowListener(new awt.event.WindowListener({
			windowClosing: function(e) { self.closeViews(T); O.finish(T, "CLOSED"); },
			windowOpened: none, windowClosed: none, windowIconified: none,
			windowDeiconified: none, windowActivated: none, windowDeactivated: none
		}));
		f.setContentPane(root);
		f.pack();
		return T;
	},
	answer: function(T) {
		var out = [];
		for (var i = 0; i < T.rows.length; i++) out.push(T.rows[i].key + "=" + (T.choice[i] == 1 ? "exclude" : "keep"));
		out.push("button=Continue");
		return out.join("\n");
	},
	viewPress: function(T, i) {
		var self = this;
		return new Packages.java.awt.event.ActionListener({ actionPerformed: function(e) {
			if (T.answer != null) return;
			var V = self.viewBuild(T, i);
			var f = V.frame;
			T.viewFrames.push(f);
			f.setLocationRelativeTo(T.frame);
			f.setVisible(true);
		} });
	},
	// Every View still open goes with the window that opened it
	closeViews: function(T) {
		for (var i = 0; i < T.viewFrames.length; i++) {
			try { T.viewFrames[i].dispose(); } catch (e) { /* already gone */ }
		}
		T.viewFrames = [];
	},
	// Row i's images, from the view file: "<key>\tH", "\tR", "\tI" lines
	viewData: function(T, key) {
		var d = { heads: [], rep: [], items: [] };
		for (var i = 0; i < T.viewLines.length; i++) {
			var p = T.viewLines[i].split("\t");
			if (p[0] != key || p.length < 2) continue;
			if (p[1] == "H") d.heads = p.slice(2);
			else if (p[1] == "R") d.rep = p.slice(2);
			else if (p[1] == "I" && p.length >= 5) d.items.push({ cond: p[3], image: p[4], cells: p.slice(5) });
		}
		return d;
	},
	// THE VIEW: the row's images in a table, the representative's values above
	// it, a differing value in bold blue; Close. Built and shown in the
	// script, so a View needs no round trip to the macro
	viewBuild: function(T, i) {
		var awt = Packages.java.awt, sw = Packages.javax.swing, O = OptionsSheet;
		var r = T.rows[i];
		var d = this.viewData(T, r.key);
		var f = new sw.JFrame(r.head);
		f.setDefaultCloseOperation(sw.WindowConstants.DISPOSE_ON_CLOSE);
		var root = new sw.JPanel();
		root.setLayout(new sw.BoxLayout(root, sw.BoxLayout.Y_AXIS));
		root.setBackground(new awt.Color(O.BG));
		root.setBorder(sw.BorderFactory.createEmptyBorder(18, 20, 18, 20));
		var u = this.str(T.spec.unit) == "file" ? "files" : "images";
		root.add(O.label(r.head + " - " + d.items.length + " " + (d.items.length == 1 ? u.replace(/s$/, "") : u),
			O.face(awt.Font.BOLD, 18), O.INK));
		root.add(sw.Box.createVerticalStrut(8));
		if (d.rep.length > 0) {
			var rp = [];
			for (var k = 0; k < d.rep.length; k++) rp.push((d.heads.length > 1 ? d.heads[k] + " " : "") + d.rep[k]);
			var who = this.str(T.spec.reference);
			if (who == "") who = "the representative image";
			who = who.charAt(0).toUpperCase() + who.substring(1);
			root.add(O.label(who + ": " + rp.join("  " + String.fromCharCode(183) + "  "), O.face(awt.Font.PLAIN, 14), O.INK));
			root.add(sw.Box.createVerticalStrut(12));
		}
		var cols = ["Condition", "Image"].concat(d.heads);
		var model = new sw.table.DefaultTableModel(d.items.length | 0, cols.length | 0);
		var names = new Packages.java.util.Vector();
		for (var c = 0; c < cols.length; c++) names.add("" + cols[c]);
		model.setColumnIdentifiers(names);
		var marks = [];
		for (var j = 0; j < d.items.length; j++) {
			model.setValueAt("" + d.items[j].cond, j, 0);
			model.setValueAt("" + d.items[j].image, j, 1);
			var mk = [false, false];
			for (var x = 0; x < d.heads.length; x++) {
				var cell = (x < d.items[j].cells.length) ? d.items[j].cells[x] : "";
				var diff = cell.indexOf("d:") == 0;
				if (cell.indexOf("d:") == 0 || cell.indexOf("s:") == 0) cell = cell.substring(2);
				model.setValueAt(cell, j, x + 2);
				mk.push(diff);
			}
			marks.push(mk);
		}
		var table = new sw.JTable(model);
		table.setFont(O.face(awt.Font.PLAIN, 13));
		table.setRowHeight(22);
		table.setShowGrid(false);
		table.setIntercellSpacing(new awt.Dimension(0, 0));
		table.setDefaultEditor(Packages.java.lang.Class.forName("java.lang.Object"), null);
		table.getTableHeader().setFont(O.face(awt.Font.BOLD, 13));
		table.getTableHeader().setReorderingAllowed(false);
		var rend = new sw.table.TableCellRenderer({
			getTableCellRendererComponent: function(t, v, sel, foc, row, col) {
				var l = new sw.JLabel(" " + (v == null ? "" : v));
				l.setOpaque(true);
				l.setBackground(new awt.Color((row % 2) ? 0xF7F7F7 : 0xFFFFFF));
				var odd = (row < marks.length && col < marks[row].length) ? marks[row][col] : false;
				l.setFont(O.face(odd ? awt.Font.BOLD : awt.Font.PLAIN, 13));
				l.setForeground(new awt.Color(odd ? O.BLUE : O.INK));
				return l;
			}
		});
		var cm = table.getColumnModel();
		for (var c2 = 0; c2 < cols.length; c2++) {
			cm.getColumn(c2).setCellRenderer(rend);
			cm.getColumn(c2).setPreferredWidth(c2 == 0 ? 110 : (c2 == 1 ? 220 : 120));
		}
		var sp = new sw.JScrollPane(table);
		var width = 330 + 120 * d.heads.length;
		sp.setPreferredSize(new awt.Dimension(width | 0, Math.min(22 * d.items.length + 28, 22 * 18 + 28) | 0));
		sp.setAlignmentX(0);
		sp.setBorder(sw.BorderFactory.createLineBorder(new awt.Color(O.FRAME), 1));
		root.add(sp);
		root.add(sw.Box.createVerticalStrut(14));
		var row = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.LEFT, 0, 0));
		row.setOpaque(false);
		row.setAlignmentX(0);
		var close = O.button("Close", true);
		close.addActionListener(new awt.event.ActionListener({ actionPerformed: function(e) { f.dispose(); } }));
		row.add(close);
		root.add(row);
		f.getRootPane().setDefaultButton(close);
		f.setContentPane(root);
		f.pack();
		return { frame: f, table: table, model: model, marks: marks, close: close };
	},
	review: function(spec) {
		var self = this;
		return OptionsSheet.present(spec, function(s) { return self.build(s); });
	}
};
