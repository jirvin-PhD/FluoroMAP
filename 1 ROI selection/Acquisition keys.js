// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
//////////////////////////////////////////////////////////////////////////////
// ACQUISITION KEYS - a file's acquisition settings from the vendor's own keys,
// for Setup's metadata readers (Image agreement.js, Image kind.js, Microscope
// type.js, Flat-field run.js).
//
// TWO PLACES THE KEYS LIVE, ONE TABLE.
//   A native file:   Bio-Formats' global and series metadata of a bound reader,
//                    filtered as the importer filters it (fromReader).
//   A converted TIFF: its Info text, which IS that table, written by the
//                    importer (parse): "key = value" lines, sorted, the core
//                    keys (" SizeC", " PixelType", ...) led by a space, a line
//                    with no " = " continuing the value above, and last
//                    "Location = <the source's path>".
// A fact a vendor key states reads back from the TIFF by the same rule as from
// the source.
//
// REPEATED KEYS. Bio-Formats numbers a repeated key "key #1".."key #N", zero
// padded to the width of N, and leaves a key seen once bare. The number is
// the order the vendor wrote it in, never a channel by itself. A per-channel
// list is read only when it holds exactly one value per channel, numbered 1
// to N with no gap (THE COUNT RULE), else it is refused: a channel stating
// nothing shifts every later one.
//
// ND2: NEVER "Name #n", "Exposure #n" or "Modality #n" AS CHANNEL n. Those
// lists are not in channel order ("Name #1" is the last channel's name on 20
// of 20 files in the survey). An ND2's channel facts come from the plane
// blocks of its text description alone (nd2Planes), block n channel n-1, and
// only when there are exactly as many blocks as channels.
// CZI: "Information|Image|Channel|..." lists are read only once their Id list
// reads Channel:0 .. Channel:N-1 (THE ID GUARD): a processed or unmixed CZI
// keeps the acquired channels' block, under other Ids.
//
// THE ROUTES (resolve): how a file's acquisition settings are found.
//   source    not an ImageJ TIFF: the file itself, as Bio-Formats reads it
//   original  an ImageJ TIFF whose Location names a file that exists and
//             matches it (the same core sizes and pixel type, and the same
//             acquisition date where the format states one): that file
//   info      an ImageJ TIFF with an Info whose original is gone or does not
//             match: the Info, by the rules here (fields)
//   none      an ImageJ TIFF with no Info: nothing
// A TIFF's own image always gives its dimensions, scale, timing and bit
// depth: it is what gets measured. Location is followed at most twice (a TIFF
// made from a TIFF), and a path already seen stops it.
// CHANNELS. Slot c of a TIFF is source channel N-1 when its plane carries
// FluoroMAP's "Channel<N>" label; with no labels, channel c only when the TIFF
// has as many channels as the source. Otherwise no channel fact is stated.
//
// ES5 that Rhino and Nashorn both run, pure ASCII (verify.sh); evaluated bare
// it runs nothing. Values are canonical: lengths in microns, wavelengths in
// nm, exposure in ms, text trimmed, null for none.
//////////////////////////////////////////////////////////////////////////////
var AcquisitionKeys = (function () {
	var NUM = /[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/;
	var CZ = "Information|Image|Channel|";
	var MICRO_S = String.fromCharCode(181) + "s";
	// A plane block's exposure line, its unit ms, s, us or the micro sign's s
	var EXPOSURE = new RegExp("Exposure:\\s*([0-9.]+)\\s*(ms|s|us|" + MICRO_S + ")");
	// A Location's format, from its extension; one not here has no rules
	var FORMATS = { czi: "czi", nd2: "nd2", oib: "oib", oif: "oib", lif: "lif", lof: "lof", lsm: "lsm", ics: "ics", ids: "ics" };
	// Formats that hold photon arrival times (Image kind's lifetime test)
	var LIFETIME_EXT = ["sdt", "spc", "bin", "fli"];
	// Each format's acquisition date key, for the match test
	var DATE_KEY = { czi: "Information|Image|AcquisitionDateAndTime", nd2: "TextInfoItem_9",
		oib: "[Acquisition Parameters Common] ImageCaputreDate" };
	// How long a folder's existence is trusted, ms (the engines that are kept)
	var FOLDER_TTL = 60000;

	// ================= values =================

	function str(v) { return (v === null || v === undefined) ? "" : ("" + v); }
	function trim(v) { return str(v).replace(/^\s+|\s+$/g, ""); }
	function num(v) {
		if (v === null || v === undefined) return null;
		var m = NUM.exec(str(v));
		if (!m) return null;
		var x = Number(m[0]);
		return isNaN(x) ? null : x;
	}
	function text(v) {
		var s = trim(v);
		return (s == "") ? null : s;
	}
	// A number, none when 0 or negative (the vendors' "none")
	function pos(v) {
		var x = num(v);
		return (x !== null && x > 0) ? x : null;
	}
	function nsMs(v) {
		var x = num(v);
		return (x === null) ? null : x / 1e6;
	}
	function mUm(v) {
		var x = num(v);
		return (x === null) ? null : x * 1e6;
	}
	function refused(why) { return { refused: why }; }
	function isRefused(v) { return v !== null && typeof v == "object" && !(v instanceof Array) && v.refused !== undefined; }
	function nulls(n) {
		var out = [];
		for (var i = 0; i < n; i++) out.push(null);
		return out;
	}
	function allNull(a) {
		for (var i = 0; i < a.length; i++) if (a[i] !== null) return false;
		return true;
	}

	// ================= the key table =================

	// d holds the keys and values, core the importer's core keys by name,
	// their space gone; keys the keys in the order met. Java maps, not
	// objects: on Nashorn an object of more than 511 keys, built again with
	// the same keys, has hasOwnProperty find keys not yet put and for-in miss
	// keys (a CZI's table holds thousands)
	function newTable() {
		return { d: new Packages.java.util.HashMap(), keys: [], core: new Packages.java.util.HashMap(), lists: null };
	}
	function put(T, k, v) {
		var kk = str(k);
		if (!T.d.containsKey(kk)) T.keys.push(kk);
		T.d.put(kk, str(v));
		T.lists = null;
	}
	function has(T, k) { return T.d.containsKey(str(k)); }
	function get(T, k) {
		var v = T.d.get(str(k));
		return (v === null || v === undefined) ? null : ("" + v);
	}
	function core(T, name) {
		var v = T.core.get(str(name));
		return (v === null || v === undefined) ? null : ("" + v);
	}
	// The first of several keys with a value that is not blank
	function first(T, names) {
		for (var i = 0; i < names.length; i++) {
			var v = get(T, names[i]);
			if (v !== null && trim(v) != "") return v;
		}
		return null;
	}
	// The numbered lists, indexed once: { at: base -> its place in lists,
	// lists: [[{ n, v }]] }, the bases in a Java map for the reason above
	function index(T) {
		if (T.lists !== null) return T.lists;
		var L = { at: new Packages.java.util.HashMap(), lists: [] };
		for (var i = 0; i < T.keys.length; i++) {
			var m = /^(.*) #(\d+)$/.exec(T.keys[i]);
			if (!m) continue;
			var b = m[1];
			if (!L.at.containsKey(b)) {
				L.at.put(b, new Packages.java.lang.Integer(L.lists.length));
				L.lists.push([]);
			}
			L.lists[Number(L.at.get(b))].push({ n: parseInt(m[2], 10), v: get(T, T.keys[i]) });
		}
		T.lists = L;
		return L;
	}
	// A key's values in the vendor's order: { vals, how } with how "numbered"
	// (1..N), "gap" (numbers missing or repeated) or "bare" (one, unnumbered);
	// null when absent
	function listed(T, base) {
		var L = index(T), b = str(base);
		if (L.at.containsKey(b)) {
			var items = L.lists[Number(L.at.get(b))].slice(0).sort(function (x, y) { return x.n - y.n; });
			var vals = [], how = "numbered";
			for (var i = 0; i < items.length; i++) {
				vals.push(items[i].v);
				if (items[i].n != i + 1) how = "gap";
			}
			return { vals: vals, how: how };
		}
		if (has(T, base)) return { vals: [get(T, base)], how: "bare" };
		return null;
	}
	// Every key and value, of a table or of a Java map, to fn(key, value)
	function each(src, fn) {
		if (src === null || src === undefined) return;
		if (src.keys instanceof Array && src.d !== undefined) {
			for (var i = 0; i < src.keys.length; i++) fn(src.keys[i], get(src, src.keys[i]));
			return;
		}
		var it = src.keySet().iterator();
		while (it.hasNext()) {
			var k = it.next();
			fn("" + k, str(src.get(k)));
		}
	}

	// A table as it is, or a Java map's keys and values as one
	function asTable(src) {
		if (src !== null && src !== undefined && src.keys instanceof Array && src.d !== undefined) return src;
		var T = newTable();
		each(src, function (k, v) { put(T, k, v); });
		return T;
	}

	// AN INFO TEXT AS A TABLE. A line holding " = " starts a key (the text
	// before its first " = "); a line with none continues the value above; a
	// key led by a space is a core key
	function parse(info) {
		var T = newTable();
		var lines = str(info).split("\n");
		// The text's own last line break leaves an empty line, which would
		// continue the last key's value with one
		while (lines.length > 0 && /^\r?$/.test(lines[lines.length - 1])) lines.pop();
		var last = null, lastCore = false;
		for (var i = 0; i < lines.length; i++) {
			var line = lines[i];
			if (line.length > 0 && line.charAt(line.length - 1) == "\r") line = line.substring(0, line.length - 1);
			var j = line.indexOf(" = ");
			if (j > 0) {
				last = line.substring(0, j);
				lastCore = (last.charAt(0) == " ");
				if (lastCore) {
					last = trim(last);
					T.core.put(last, line.substring(j + 3));
				} else put(T, last, line.substring(j + 3));
			} else if (last !== null) {
				if (lastCore) T.core.put(last, core(T, last) + "\n" + line);
				else T.d.put(last, get(T, last) + "\n" + line);
			}
		}
		return T;
	}

	// THE SAME TABLE FROM A BOUND READER: global metadata, then the current
	// series' over it, as the importer merges them
	function fromReader(reader) {
		var T = newTable();
		var maps = [reader.getGlobalMetadata(), reader.getSeriesMetadata()];
		for (var m = 0; m < maps.length; m++) {
			if (maps[m] === null) continue;
			var it = maps[m].keySet().iterator();
			while (it.hasNext()) {
				var k = it.next();
				var v = maps[m].get(k);
				if (v === null) continue;
				put(T, "" + k, "" + v);
			}
		}
		return T;
	}

	// A format's name from a path's extension: czi, nd2, oib, lif, lof, lsm,
	// ics; null for any other
	function formatOf(path) {
		var m = /\.([A-Za-z0-9]+)\s*$/.exec(str(path));
		if (!m) return null;
		var e = m[1].toLowerCase();
		return FORMATS.hasOwnProperty(e) ? FORMATS[e] : null;
	}
	// Whether a path's extension is a lifetime format's
	function lifetimePath(path) {
		var m = /\.([A-Za-z0-9]+)\s*$/.exec(str(path));
		return m ? LIFETIME_EXT.indexOf(m[1].toLowerCase()) >= 0 : false;
	}

	// ================= the rules =================

	// One value per channel, by the count rule; null when the key is absent
	function perChannel(T, base, nC, conv) {
		var l = listed(T, base);
		if (l === null) return null;
		if (l.vals.length != nC) return refused(l.vals.length + " values for " + nC + " channels (" + base + ")");
		if (l.how == "gap") return refused("numbering has gaps (" + base + ")");
		var out = [];
		for (var i = 0; i < l.vals.length; i++) out.push(conv(l.vals[i]));
		return out;
	}

	// ---- CZI ----
	// The Id guard: Information|Image|Channel|Id reads Channel:0..Channel:N-1,
	// or is absent
	function cziIdsOk(T, nC) {
		var l = listed(T, CZ + "Id");
		if (l === null) return true;
		if (l.vals.length != nC) return false;
		for (var i = 0; i < nC; i++) if (text(l.vals[i]) != "Channel:" + i) return false;
		return true;
	}
	// Information|Image|Channel|<leaf> #n as channel n-1, once the Id guard
	// passes. With fill, a list shorter than the channels goes onto the
	// channels whose ContrastMethod is Fluorescence, in order, when there are
	// exactly as many of them as values (a brightfield channel has no emission)
	function cziChannel(T, leaf, nC, conv, fill) {
		var full = CZ + leaf;
		var l = listed(T, full);
		if (l === null) return null;
		if (!cziIdsOk(T, nC)) return refused("Information|Image|Channel|Id is not Channel:0.." + (nC - 1));
		var v = perChannel(T, full, nC, conv);
		if (fill && isRefused(v) && l.how != "gap" && l.vals.length < nC) {
			var cm = listed(T, CZ + "ContrastMethod");
			if (cm !== null && cm.vals.length == nC && cm.how != "gap") {
				var fl = [];
				for (var i = 0; i < nC; i++) if (text(cm.vals[i]) == "Fluorescence") fl.push(i);
				if (fl.length == l.vals.length) {
					var out = nulls(nC);
					for (var j = 0; j < fl.length; j++) out[fl[j]] = conv(l.vals[j]);
					return out;
				}
			}
		}
		return v;
	}
	// Each channel's exposure, ms: what ZEN recorded per acquired channel. OME's
	// plane exposure is the experiment's first N tracks, inactive ones too
	// (wrong when one is inactive); this was right on all 1,234
	function cziExposure(T, nC) { return cziChannel(T, "ExposureTime", nC, nsMs, false); }
	// The light level as attenuation: 1 - Intensity / 100, else Attenuation.
	// None at 100 %, as Bio-Formats states none there (50 % reads 0.5)
	function cziAttenuation(T, nC) {
		var a = cziChannel(T, "Intensity", nC, function (v) {
			var x = num(v);
			if (x === null) return null;
			var att = Math.round((1 - x / 100) * 1e6) / 1e6;
			return (att == 0) ? null : att;
		}, false);
		if (a !== null) return a;
		return cziChannel(T, "Attenuation", nC, num, false);
	}
	// The objective the image names (Information|Image|ObjectiveRef|Id),
	// looked up among the instrument's, never the turret's
	function cziObjective(T) {
		var ref = text(get(T, "Information|Image|ObjectiveRef|Id"));
		var ids = listed(T, "Information|Instrument|Objective|Id");
		if (ref === null || ids === null) return null;
		var vals = listed(T, "Information|Instrument|Objective|Manufacturer|Model");
		if (vals === null || vals.vals.length != ids.vals.length) return null;
		for (var i = 0; i < ids.vals.length; i++) if (text(ids.vals[i]) == ref) return text(vals.vals[i]);
		return null;
	}

	// ---- ND2 ----
	// The plane blocks of NIS-Elements' text description: the TextInfoItem
	// whose text holds "Plane #1:" (TextInfoItem_5 on every file seen, found,
	// not assumed). One object per block, by its number, or null when there
	// is no such text or the blocks are not numbered 1..N
	function nd2Planes(T) {
		var hits = [];
		for (var i = 0; i < T.keys.length; i++) {
			var k = T.keys[i];
			if (k.indexOf("TextInfoItem") == 0 && str(get(T, k)).indexOf("Plane #1:") >= 0) hits.push(k);
		}
		if (hits.length == 0) return null;
		hits.sort();
		var src = str(get(T, hits[0])).replace(/\r\n/g, "\n").replace(/\r/g, "\n");
		var re = /^[^\S\n]*Plane #(\d+):[^\S\n]*$/gm;
		var heads = [], m;
		while ((m = re.exec(src)) !== null) {
			heads.push({ n: parseInt(m[1], 10), start: m.index, end: m.index + m[0].length });
			if (m[0].length == 0) re.lastIndex++;
		}
		var out = [];
		for (var h = 0; h < heads.length; h++) {
			if (heads[h].n != h + 1) return null;
			var body = src.substring(heads[h].end, (h + 1 < heads.length) ? heads[h + 1].start : src.length);
			var cut = /\n(?:Z Stack Loop|Time Loop|XY Positions|Time Schedule|Large Image)/.exec(body);
			if (cut) body = body.substring(0, cut.index);
			var p = {};
			var lines = body.split("\n");
			for (var j = 0; j < lines.length; j++) {
				var s = trim(lines[j]);
				var nm = /^Name:\s*(.*)$/.exec(s);
				if (nm && p.Name === undefined) p.Name = trim(nm[1]);
				var md = /^Modality:\s*(.*)$/.exec(s);
				if (md) p.Modality = trim(md[1]);
				var ex = EXPOSURE.exec(s);
				if (ex && p.Exposure === undefined) {
					var per = { ms: 1, s: 1000, us: 0.001 };
					per[MICRO_S] = 0.001;
					var x = Number(ex[1]);
					if (!isNaN(x)) p.Exposure = x * per[ex[2]];
				}
			}
			out.push(p);
		}
		return (out.length > 0) ? out : null;
	}
	// One plane-block field per channel, by the count rule
	function nd2Field(P, field, nC) {
		if (P === null) return null;
		if (P.length != nC) return refused(P.length + " plane blocks for " + nC + " channels");
		var out = [];
		for (var i = 0; i < P.length; i++) out.push((P[i][field] === undefined || P[i][field] === "") ? null : P[i][field]);
		return allNull(out) ? null : out;
	}

	// ---- OIB and OIF ----
	function oibChannel(T, field, nC, conv) {
		var out = [];
		for (var c = 0; c < nC; c++) {
			var v = get(T, "[Channel " + (c + 1) + " Parameters] " + field);
			out.push(v === null ? null : conv(v));
		}
		return allNull(out) ? null : out;
	}

	// ---- Leica LOF and LIF ----
	// The acquisition's own setting: the sequential block's when there is one,
	// else the image's ATLConfocalSettingDefinition. LIF numbers each element
	function leicaKey(T, leaf) {
		var esc = leaf.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
		var pats = [new RegExp("^Image( #0)?\\|LDM_Block_Sequential( #\\d+)?\\|ATLConfocalSettingDefinition( #0)?\\|" + esc + "$"),
			new RegExp("^Image( #0)?\\|ATLConfocalSettingDefinition( #0)?\\|" + esc + "$")];
		for (var p = 0; p < pats.length; p++) {
			var hits = [];
			for (var i = 0; i < T.keys.length; i++) if (pats[p].test(T.keys[i])) hits.push(T.keys[i]);
			if (hits.length > 0) {
				hits.sort();
				return get(T, hits[0]);
			}
		}
		return null;
	}

	// ---- Zeiss LSM ----
	// A bare DetectionChannel key: the one detection channel's, on channel 0
	// alone (as OME puts it). Numbered, more than one detection channel: refused
	function lsmOneDetector(T, key, nC, conv) {
		var l = listed(T, key);
		if (l === null) return null;
		if (l.how != "bare") return refused(l.vals.length + " detection channels (" + key + ")");
		var out = nulls(nC);
		if (nC > 0) out[0] = conv(l.vals[0]);
		return allNull(out) ? null : out;
	}

	// THE AGREEMENT CHECK'S FIELDS FROM A TABLE, per format, by the rules the
	// survey validated against OME with no disagreement, and nothing else
	// (decision D4): each per-channel field an array of nC values (null for a
	// channel stating none), or null; Objective a text or null. refused names
	// each field a rule refused, and why. A field with no rule is null.
	// No gain for OIB or LSM, and no offset for CZI: their keys
	// (AnalogPMTGain, DetectionChannel Detector Gain, Information|Image|
	// Channel|Offset) agree with OME's detector, but the check reads the
	// channel's detector settings, which Bio-Formats leaves empty for them
	// (228 of 228 OIB, 8 of 8 LSM, 1,208 of 1,208 CZI): a TIFF
	// would state a value its source never does
	function fields(T, fmt, nC) {
		var out = { Exposure: null, Light: null, Gain: null, Offset: null, Pinhole: null, Name: null, Excitation: null,
			Emission: null, LightWavelength: null, Objective: null, refused: {} };
		var set = function (f, v) {
			if (isRefused(v)) { out.refused[f] = v.refused; return; }
			if (v === null || (v instanceof Array && allNull(v))) return;
			out[f] = v;
		};
		if (fmt == "czi") {
			set("Exposure", cziExposure(T, nC));
			set("Light", cziAttenuation(T, nC));
			set("Pinhole", cziChannel(T, "PinholeSize", nC, pos, false));
			set("Name", cziChannel(T, "Name", nC, text, false));
			set("Excitation", cziChannel(T, "ExcitationWavelength", nC, pos, true));
			set("Emission", cziChannel(T, "EmissionWavelength", nC, pos, true));
			out.Objective = cziObjective(T);
		} else if (fmt == "nd2") {
			var P = nd2Planes(T);
			set("Exposure", nd2Field(P, "Exposure", nC));
			set("Name", nd2Field(P, "Name", nC));
			out.Objective = text(first(T, ["wsObjectiveName", "sObjective"]));
		} else if (fmt == "oib") {
			set("Name", oibChannel(T, "CH Name", nC, text));
			set("Excitation", oibChannel(T, "ExcitationWavelength", nC, pos));
			set("Emission", oibChannel(T, "EmissionWavelength", nC, pos));
			set("LightWavelength", oibChannel(T, "ExcitationWavelength", nC, pos));
			out.Objective = text(get(T, "ObjectiveLens Name"));
		} else if (fmt == "lsm") {
			set("Pinhole", lsmOneDetector(T, "DetectionChannel Pinhole Diameter", nC, pos));
			set("Name", perChannel(T, "ChannelName", nC, text));
		} else if (fmt == "lif" || fmt == "lof") {
			var ph = mUm(leicaKey(T, "Pinhole"));
			if (ph !== null && ph > 0) {
				var all = [];
				for (var c = 0; c < nC; c++) all.push(ph);
				set("Pinhole", all);
			}
			out.Objective = text(leicaKey(T, "ObjectiveName"));
		}
		return out;
	}

	// ================= files =================

	function isTiffPath(path) {
		var low = str(path).toLowerCase();
		return /\.tiff?$/.test(low) && !/\.ome\.tiff?$/.test(low);
	}
	// AN IMAGEJ TIFF'S HEADER, no pixels, as ijClock and Setup's InventedScale
	// read it: { info, labels, channels, slices, frames, width, height }, the
	// counts from its description (FileSaver writes each one above 1). null for
	// a path that is no .tif or .tiff (an OME-TIFF is not), or a file that is
	// no ImageJ TIFF
	function tiff(path) {
		if (!isTiffPath(path)) return null;
		try {
			var f = new Packages.java.io.File(str(path));
			if (!f.isFile()) return null;
			var fis = new Packages.ij.io.TiffDecoder(f.getParent() + Packages.java.io.File.separator, f.getName()).getTiffInfo();
			if (fis === null || fis.length == 0) return null;
			var fi = fis[0];
			var d = (fi.description === null) ? "" : ("" + fi.description);
			if (d.indexOf("ImageJ=") != 0) return null;
			var count = function (name) {
				var m = new RegExp("(^|\\n)" + name + "=([^\\n]*)").exec(d);
				var n = m ? parseInt(m[2], 10) : NaN;
				return (isNaN(n) || n < 1) ? 1 : n;
			};
			var info = (fi.info === null) ? "" : ("" + fi.info);
			var labels = [];
			if (fi.sliceLabels !== null) for (var i = 0; i < fi.sliceLabels.length; i++) labels.push(str(fi.sliceLabels[i]));
			return { info: info, labels: labels, channels: count("channels"), slices: count("slices"), frames: count("frames"),
				width: Number(fi.width), height: Number(fi.height) };
		} catch (e) {
			return null;
		}
	}
	// A path as loop detection compares it: absolute, one case (Windows)
	function samePathKey(p) {
		try {
			return "k" + ("" + new Packages.java.io.File(str(p)).getAbsolutePath()).toLowerCase();
		} catch (e) {
			return "k" + str(p).toLowerCase();
		}
	}

	// WHETHER A PATH EXISTS, its folder asked once: an offline network path can
	// keep Windows waiting for seconds, so each folder is asked once (for
	// FOLDER_TTL, in an engine that is kept), and a drive letter this machine
	// does not have is not asked at all. The folders in a Java map, as the
	// table's are
	var folders = new Packages.java.util.HashMap(), foldersAt = 0, roots = null;
	function exists(path) {
		var p = str(path);
		if (p == "") return false;
		try {
			var f = new Packages.java.io.File(p);
			if (!f.isAbsolute()) return false;
			// the folders and drive letters asked again after FOLDER_TTL (a drive
			// mounted later in a kept engine)
			var now = Number(Packages.java.lang.System.currentTimeMillis());
			if (now - foldersAt > FOLDER_TTL) {
				folders.clear();
				roots = null;
				foldersAt = now;
			}
			var dm = /^([A-Za-z]):/.exec(p);
			if (dm) {
				if (roots === null) {
					roots = {};
					var rs = Packages.java.io.File.listRoots();
					for (var r = 0; r < rs.length; r++) {
						var rm = /^([A-Za-z]):/.exec("" + rs[r].getPath());
						if (rm) roots[rm[1].toUpperCase()] = true;
					}
				}
				if (!roots.hasOwnProperty(dm[1].toUpperCase())) return false;
			}
			var dir = f.getParentFile();
			if (dir === null) return false;
			var key = "" + dir.getPath();
			if (!folders.containsKey(key)) folders.put(key, dir.isDirectory() ? "yes" : "no");
			if (("" + folders.get(key)) != "yes") return false;
			return f.isFile();
		} catch (e) {
			return false;
		}
	}

	// A reader bound to a file, header only, filtered as the importer filters,
	// with an OME store: { reader, meta }. Throws as setId throws
	function bind(path) {
		var svc = new Packages.loci.common.services.ServiceFactory().getInstance(
			Packages.java.lang.Class.forName("loci.formats.services.OMEXMLService"));
		var meta = svc.createOMEXMLMetadata();
		var reader = new Packages.loci.formats.ImageReader();
		reader.setMetadataStore(meta);
		reader.setMetadataFiltered(true);
		try {
			reader.setId(str(path));
		} catch (e) {
			try { reader.close(); } catch (e2) { /* nothing to close */ }
			throw e;
		}
		return { reader: reader, meta: meta };
	}
	function close(b) {
		try { if (b !== null && b.reader !== null) b.reader.close(); } catch (e) { /* nothing to close */ }
	}

	// The series a TIFF's Info came from: the core " Series <n> Name" key's n
	function seriesOf(T) {
		var it = T.core.keySet().iterator();
		while (it.hasNext()) {
			var m = /^Series ?(\d+) Name$/.exec("" + it.next());
			if (m) return parseInt(m[1], 10);
		}
		return 0;
	}
	// WHETHER A BOUND FILE IS THE ONE AN INFO DESCRIBES: the same core sizes
	// and pixel type, in the series the Info came from, and the same
	// acquisition date where the format states one. A moved folder leaves
	// Location naming whatever is at that path now
	function matches(reader, T, fmt) {
		try {
			var s = seriesOf(T);
			if (s >= reader.getSeriesCount()) return false;
			reader.setSeries(s);
			var sizes = [["SizeX", reader.getSizeX()], ["SizeY", reader.getSizeY()], ["SizeC", reader.getSizeC()],
				["SizeZ", reader.getSizeZ()], ["SizeT", reader.getSizeT()]];
			for (var i = 0; i < sizes.length; i++) {
				var v = core(T, sizes[i][0]);
				if (v === null || trim(v) != ("" + Number(sizes[i][1]))) return false;
			}
			var pt = core(T, "PixelType");
			if (pt === null || trim(pt) != ("" + Packages.loci.formats.FormatTools.getPixelTypeString(reader.getPixelType()))) return false;
			if (DATE_KEY.hasOwnProperty(fmt)) {
				var a = text(get(T, DATE_KEY[fmt]));
				var b = text(get(fromReader(reader), DATE_KEY[fmt]));
				if (a !== b) return false;
			}
			return true;
		} catch (e) {
			return false;
		}
	}

	// A TIFF's channel slots as source channels (0-based): by its "Channel<N>"
	// labels, every slot labelled, each N a source channel and none twice; with
	// no such label on any slot, slot c is channel c when the counts agree;
	// else (some slots labelled, some not) null
	function mapChannels(labels, nTiff, nSource) {
		var out = [], seen = {}, nLabelled = 0;
		for (var c = 0; c < nTiff; c++) {
			var m = (c < labels.length) ? /^Channel(\d+)$/.exec(str(labels[c])) : null;
			if (!m) continue;
			nLabelled++;
			var n = parseInt(m[1], 10) - 1;
			if (n < 0 || n >= nSource || seen.hasOwnProperty("k" + n)) return null;
			seen["k" + n] = true;
			out.push(n);
		}
		if (nLabelled > 0) return (nLabelled == nTiff) ? out : null;
		if (nTiff != nSource) return null;
		out = [];
		for (var i = 0; i < nTiff; i++) out.push(i);
		return out;
	}
	// The first TIFF's slots as the native file's channels, through each TIFF
	// in between: chain[0] the TIFF read, each next the TIFF its Location names
	// ({ labels, channels }), the last one's slots mapped onto the native
	// file's nSource channels, each earlier one's onto the next TIFF's
	function chainMap(chain, nSource) {
		var last = chain.length - 1;
		var m = mapChannels(chain[last].labels, chain[last].channels, nSource);
		for (var i = last - 1; i >= 0 && m !== null; i--) {
			var inner = mapChannels(chain[i].labels, chain[i].channels, chain[i + 1].channels);
			if (inner === null) return null;
			var out = [];
			for (var c = 0; c < inner.length; c++) out.push(m[inner[c]]);
			m = out;
		}
		return m;
	}
	// A per-channel field of the source, put in the TIFF's slots
	function mapField(vals, map, nTiff) {
		if (vals === null) return null;
		if (map === null) return null;
		var out = [];
		for (var c = 0; c < nTiff; c++) out.push((map[c] < vals.length) ? vals[map[c]] : null);
		return allNull(out) ? null : out;
	}

	// THE ROUTE A FILE IS READ BY. Answers
	//   route     source, original, info or none
	//   path      the file the acquisition settings come from: the original
	//             on its route, else the file itself
	//   series    the series to read there
	//   bound     on the original route, the original, bound ({ reader, meta }):
	//             the caller reads it and closes it (AcquisitionKeys.close)
	//   table     on the info route, the Info as a table
	//   fmt       on the info route, the source's format (formatOf Location)
	//   nSource   on the info route, the source's channel count (" SizeC")
	//   map       on the original and info routes, the TIFF's slots as source
	//             channels, or null when they cannot be placed
	//   tiff      the TIFF's header (tiff), null on the source route
	function resolve(path) {
		var out = { route: "source", path: str(path), series: 0, bound: null, table: null, fmt: null, nSource: 0, map: null, tiff: null };
		var t0 = tiff(path);
		if (t0 === null) return out;
		out.tiff = t0;
		if (t0.info == "") {
			out.route = "none";
			return out;
		}
		var T = parse(t0.info);
		// An Info naming no Location is not the importer's key table (another
		// program's text): the file is read itself, as any source
		if (text(get(T, "Location")) === null) {
			out.tiff = null;
			return out;
		}
		out.route = "info";
		out.table = T;
		// Follow Location: through a TIFF that is itself a conversion (its
		// header matching the Info that names it) to the native file. chain:
		// the TIFFs passed, whose labels map the first one's slots
		var seen = {};
		seen[samePathKey(path)] = true;
		var cur = T, chain = [t0];
		for (var hop = 0; hop < 2; hop++) {
			var loc = text(get(cur, "Location"));
			if (loc === null || seen.hasOwnProperty(samePathKey(loc))) break;
			seen[samePathKey(loc)] = true;
			if (!exists(loc)) break;
			var t1 = tiff(loc);
			if (t1 !== null) {
				// a TIFF in between: it must be the image its Info describes
				if (t1.info == "" || !tiffMatches(t1, cur)) break;
				cur = parse(t1.info);
				out.table = cur;
				chain.push(t1);
				continue;
			}
			var fmt = formatOf(loc);
			var b = null;
			try {
				b = bind(loc);
			} catch (e) {
				b = null;
			}
			if (b !== null && matches(b.reader, cur, fmt)) {
				out.route = "original";
				out.path = loc;
				out.series = seriesOf(cur);
				out.bound = b;
				out.nSource = Number(b.reader.getSizeC());
				out.map = chainMap(chain, out.nSource);
				return out;
			}
			close(b);
			break;
		}
		out.fmt = formatOf(get(out.table, "Location"));
		var sc = num(core(out.table, "SizeC"));
		out.nSource = (sc === null) ? 0 : sc;
		out.map = chainMap(chain, out.nSource);
		return out;
	}
	// A TIFF's header against the Info that names it as its Location
	function tiffMatches(t, T) {
		var want = [["SizeX", t.width], ["SizeY", t.height], ["SizeC", t.channels], ["SizeZ", t.slices], ["SizeT", t.frames]];
		for (var i = 0; i < want.length; i++) {
			var v = core(T, want[i][0]);
			if (v === null || trim(v) != ("" + want[i][1])) return false;
		}
		return true;
	}

	return {
		// values
		num: num, text: text, isRefused: isRefused,
		// the table
		parse: parse, fromReader: fromReader, asTable: asTable, get: get, core: core, listed: listed, each: each, formatOf: formatOf,
		lifetimePath: lifetimePath,
		// the rules
		perChannel: perChannel, cziIdsOk: cziIdsOk, cziChannel: cziChannel, cziExposure: cziExposure, nd2Planes: nd2Planes,
		leicaKey: leicaKey, fields: fields,
		// files and routes
		isTiffPath: isTiffPath, tiff: tiff, exists: exists, bind: bind, close: close, matches: matches,
		mapChannels: mapChannels, mapField: mapField, resolve: resolve
	};
})();
