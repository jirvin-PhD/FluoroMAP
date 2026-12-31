//////////////////////////////////////////////////////////////////////////////
// FluoroMAP - flat-field correction, the run
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//////////////////////////////////////////////////////////////////////////////
//
// WHAT SETUP AND IMAGE PROCESSING CALL to estimate and show the flat-field
// (Setup's flat-field step) and to apply it (Image processing), on
// top of "Flat-field estimation.js" (the BaSiCPy port, FlatFieldBaSiC), and
// what the options sheet that opens Setup calls to measure the dark set when
// the darkfield folder is chosen. A macro hands it one call at a time. The macros'
// FlatFieldCall keeps one script engine for the run with both files evaluated
// in it once; where Java has no Nashorn, both files are evaluated with every
// call. Either way a call relies on nothing from an
// earlier one but what is on disk and the image cache (CACHE), so every call
// reads what it needs and writes what it found.
//
//   measureDarks(darkDir, exts, refDir, progress)      the options sheet: the dark set, per dark channel
//   darks(refDir, darkDir, exts, nData, channels, label)   the stored dark reference, checked
//   estimate(listPath, c, title, stagingDir, diagDir, refDir, nData, label)  one channel's fit and check
//   dialog(specPath, stagingDir, diagDir, darkName, refDir, nData)    the operator's choice
//   correct(title, diagDir, choice, refDir, nData)     one open image, in place
//
// Each returns a string the macro can read: "OK|..." or "ERROR|<reason>". A
// label, where taken, is the Log line that shows the percent done (percent).
//
//
// Files, all under the results folder's _FluoroMAP Documentation/:
//   Dark reference/Dark reference.txt         the dark set's record (key=value)
//   Dark reference/Dark reference Channel<d>.tif   per channel of the DARK SET
//   Staging/Flat field Channel<c>.json        a finished channel's fit (saveFit),
//                                             so a crash costs nothing
//   Diagnostics/Flat field/Flat field Channel<c>.tif   at camera size, 32-bit
//   Diagnostics/Flat field/Flat field.csv
//   Flatfield heat maps/Flat field Channel<c>.png   the heat map, for the operator
//   Flatfield heat maps/Flat fields.png              all of them side by side
//
// CAMERA COORDINATES. The flat-field and the dark are the camera's, so every
// image is fitted and corrected at camera size, before Image processing shifts
// and crops its channels (Channel offset correction's match, applied straight
// after the correction). An image of another size is left out with the reason.
//
// Same engine rules as the port: var only, Packages.*, pure ASCII, the
// intersection of Rhino and Nashorn.
//////////////////////////////////////////////////////////////////////////////

var FlatFieldRun = {};

// Changes when what a saved fit means changes, so an old one is not reused.
FlatFieldRun.VERSION = "1.0";

FlatFieldRun.MARKER = "FluoroMAP darkfield images.txt";

// ---- small helpers -----------------------------------------------------------

FlatFieldRun.readText = function (p) {
	try {
		var f = new Packages.java.io.File(p);
		if (!f.isFile()) return null;
		return String(new Packages.java.lang.String(Packages.java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8"));
	} catch (e) {
		return null;
	}
};

// written under a temporary name and renamed into place, as saveFit does
FlatFieldRun.writeText = function (p, text) {
	var target = new Packages.java.io.File(p).toPath();
	var temp = new Packages.java.io.File(p + ".writing").toPath();
	Packages.java.nio.file.Files.write(temp, new Packages.java.lang.String(text).getBytes("UTF-8"));
	Packages.java.nio.file.Files.move(temp, target, Packages.java.nio.file.StandardCopyOption.REPLACE_EXISTING,
		Packages.java.nio.file.StandardCopyOption.ATOMIC_MOVE);
};

FlatFieldRun.saveTiff = function (ip, p) {
	var temp = p + ".writing.tif";
	new Packages.ij.io.FileSaver(new Packages.ij.ImagePlus("", ip)).saveAsTiff(temp);
	Packages.java.nio.file.Files.move(new Packages.java.io.File(temp).toPath(), new Packages.java.io.File(p).toPath(),
		Packages.java.nio.file.StandardCopyOption.REPLACE_EXISTING, Packages.java.nio.file.StandardCopyOption.ATOMIC_MOVE);
};

FlatFieldRun.savePng = function (ip, p) {
	new Packages.ij.io.FileSaver(new Packages.ij.ImagePlus("", ip)).saveAsPng(p);
};

FlatFieldRun.status = function (s) { Packages.ij.IJ.showStatus(s); };

/* The percent readout in the Log. Setup prints a line naming the
 * step (for example "Estimating Channel 2 (2 of 3)") and passes the same text
 * as label; this rewrites that last line as "<label>: <n>%" whenever the whole
 * percent changes. Returns a function taking the fraction done, 0 to 1; with no
 * label it does nothing, so a call without one writes nothing to the Log.
 */
FlatFieldRun.percent = function (label) {
	if (!label) return function (fraction) {};
	var last = -1;
	return function (fraction) {
		var p = Math.floor(100 * Math.max(0, Math.min(1, fraction)));
		if (p === last) return;
		last = p;
		Packages.ij.IJ.log("\\Update:" + label + ": " + p + "%");
	};
};

FlatFieldRun.endsWithAny = function (name, exts) {
	var lower = name.toLowerCase();
	for (var i = 0; i < exts.length; i++) {
		// From a length test: a name one shorter than the extension ("log", ".tif")
		// would match lastIndexOf's -1
		var at = lower.length - exts[i].length;
		if (exts[i] !== "" && at >= 0 && lower.lastIndexOf(exts[i]) === at) return true;
	}
	return false;
};

FlatFieldRun.isTiff = function (p) { return FlatFieldRun.endsWithAny(p, [".tif", ".tiff"]); };

// "Channel3" -> 3; anything else -> 0
FlatFieldRun.labelChannel = function (label) {
	if (label === null) return 0;
	var m = /^Channel(\d+)$/.exec(String(label));
	return m ? parseInt(m[1], 10) : 0;
};

/* Every plane of a non-TIFF file, through Bio-Formats, every series, as a
 * hyperstack in XYCZT order: an array of ImagePluses.
 */
FlatFieldRun.openBioFormats = function (p, virtual) {
	var IO = Packages.loci.plugins["in"].ImporterOptions;
	var o = new IO();
	o.setId(p);
	o.setOpenAllSeries(true);
	o.setQuiet(true);
	o.setVirtual(virtual);
	o.setStackFormat(IO.VIEW_HYPERSTACK);
	o.setStackOrder(IO.ORDER_XYCZT);
	return Packages.loci.plugins.BF.openImagePlus(o);
};

/* One image to read planes from without loading all of them: a TIFF this
 * pipeline wrote opened as a virtual stack, its properties (which a virtual
 * open drops) read from the file's own header; anything else through
 * Bio-Formats, first series. Returns { imp, props } or null.
 */
FlatFieldRun.openForPlanes = function (p) {
	if (FlatFieldRun.isTiff(p)) {
		var imp = Packages.ij.IJ.openVirtual(p);
		if (imp === null) return null;
		var props = {};
		var fi = Packages.ij.io.Opener.getTiffFileInfo(p);
		if (fi !== null && fi.length > 0 && fi[0].properties !== null) {
			var pr = fi[0].properties;
			for (var i = 0; i + 1 < pr.length; i += 2) props[String(pr[i])] = String(pr[i + 1]);
		}
		return { imp: imp, props: props };
	}
	var imps = FlatFieldRun.openBioFormats(p, true);
	if (imps === null || imps.length === 0) return null;
	return { imp: imps[0], props: {} };
};

/* Which channel position (1-based) of imp holds config channel c: by the
 * "Channel<n>" label the pipeline writes, or, on an image carrying no labels
 * at all (a raw file, where position n is channel n), c itself. 0 if absent.
 */
FlatFieldRun.positionOf = function (imp, c, raw, props) {
	var nC = imp.getNChannels(), st = imp.getStack(), k, any = false;
	for (k = 1; k <= nC; k++) {
		var n = FlatFieldRun.labelChannel(FlatFieldRun.planeLabel(imp, st, k, props));
		if (n > 0) any = true;
		if (n === c) return k;
	}
	if ((!any || raw) && c <= nC) return c;
	return 0;
};

/* Channel position k's label. A one-plane TIFF that carries any property comes
 * back with its lone slice label as the property Slice_Label instead [rulebook,
 * Image properties], which is how 1.3 saves a one-channel image; props, when
 * given, are the file's own (a virtual open drops them).
 */
FlatFieldRun.planeLabel = function (imp, st, k, props) {
	var label = st.getSliceLabel(imp.getStackIndex(k, 1, 1));
	if (label !== null && String(label) !== "") return String(label);
	if (imp.getStackSize() !== 1) return null;
	if (props && props["Slice_Label"]) return String(props["Slice_Label"]);
	var p = imp.getProp("Slice_Label");
	return (p !== null) ? String(p) : null;
};

// ---- the dark reference ------------------------------------------------------

/* MEASURED WHEN THE DARKFIELD FOLDER IS SELECTED, by the main menu, and read by
 * everything after it: one record per experiment, in _FluoroMAP
 * Documentation/Dark reference/ in _FluoroMAP Results (refDir, with its
 * trailing slash). The folder is named by hand in the main menu
 * (DARK_REFERENCE_REL), in both Image processing macros (DocPath + "Dark
 * reference/"), and in DarkMeanFor,
 * copied into both Image processing macros (the darkfield notice) and both
 * macro 3s (the stamp on the cells): move one, move all.
 *
 * PER CHANNEL OF THE DARK SET, not of the images. When the folder is selected
 * the images' channel count may not be known (Setup has not run), so which dark
 * channel serves which image channel is decided where it is read (darkFor).
 *
 * Dark reference.txt is key=value, one per line, so a macro reads it with
 * File.openAsString and GetStoredParameter as it reads the config:
 *   Version, DarkfieldFolder, Computed, Extensions, Files, File<i>,
 *   Signature (MD5 of each file's name, size and time), DarkChannels, Width,
 *   Height, and per dark channel d: Channel<d>.Frames, .Mean, .ReadNoise,
 *   .ZeroShare, .FixedPatternSD, .Exposure, .Image
 * and last, written by the options sheet that opens Setup (DarkWriteFlatField)
 * once it is answered, after measureDarks writes the rest,
 *   FlatField (Yes or No: the operator's answer to whether to correct with
 *   these images; Setup's FlatFieldStep skips the fits unless it is Yes)
 * Dark reference Channel<d>.tif is that channel's mean frame, 32-bit.
 */
FlatFieldRun.DARK_RECORD = "Dark reference.txt";

FlatFieldRun.darkImageName = function (d) { return "Dark reference Channel" + d + ".tif"; };

/* The dark set in darkDir, measured and written to refDir: every image file
 * whose name ends in one of exts ("|"-separated), every series, every plane
 * (channel, z, time point), averaged per channel of the dark set, so a time
 * series of dark frames counts each frame. Every file must have the same
 * channel count and frame size. The images go first and the record last, so a
 * record never names an image that is not there; on an error nothing is
 * written. progress, if given, is called with (index, count) before each file,
 * and once more with (count, count) when every file has been read.
 * Returns "OK|Channel<d>=frames,mean,read noise;..." or "ERROR|<reason>".
 */
FlatFieldRun.measureDarks = function (darkDir, exts, refDir, progress) {
	var extList = String(exts).toLowerCase().split("|"), i, d, s, z, t;
	var dir = new Packages.java.io.File(darkDir);
	var names = dir.list();
	if (names === null) return "ERROR|The darkfield folder could not be read: " + darkDir;
	var files = [];
	for (i = 0; i < names.length; i++) {
		var nm = String(names[i]);
		if (nm.charAt(0) === "." || nm === FlatFieldRun.MARKER) continue;
		if (!new Packages.java.io.File(dir, nm).isFile()) continue;
		if (FlatFieldRun.endsWithAny(nm, extList)) files.push(nm);
	}
	files.sort();
	if (files.length === 0) return "ERROR|The darkfield folder holds no images (" + extList.join(", ") + ")";

	var acc = [], darkChannels = -1, w = -1, h = -1, exposure = [];
	for (i = 0; i < files.length; i++) {
		if (progress) progress(i, files.length);
		FlatFieldRun.status("Measuring darkfield images: " + Math.floor(100 * i / files.length) + "%");
		Packages.ij.IJ.showProgress(i, files.length);
		FlatFieldRun.exposures(String(new Packages.java.io.File(dir, files[i]).getPath()), exposure);
		var imps;
		try {
			imps = FlatFieldRun.openBioFormats(String(new Packages.java.io.File(dir, files[i]).getPath()), false);
		} catch (e) {
			return "ERROR|Dark image " + files[i] + " could not be opened: " + e;
		}
		if (imps === null || imps.length === 0) return "ERROR|Dark image " + files[i] + " could not be opened";
		for (s = 0; s < imps.length; s++) {
			var imp = imps[s], nC = imp.getNChannels(), st = imp.getStack();
			if (darkChannels < 0) {
				darkChannels = nC;
				w = imp.getWidth();
				h = imp.getHeight();
				for (d = 1; d <= nC; d++) acc[d] = FlatFieldBaSiC.darkBegin(w, h);
			}
			if (nC !== darkChannels) return "ERROR|The dark images do not all have the same channels (" + darkChannels + " and " + nC + ")";
			for (d = 1; d <= nC; d++) {
				for (z = 1; z <= imp.getNSlices(); z++) {
					for (t = 1; t <= imp.getNFrames(); t++) {
						var msg = FlatFieldBaSiC.darkAdd(acc[d], st.getProcessor(imp.getStackIndex(d, z, t)));
						if (msg !== "") return "ERROR|Dark image " + files[i] + ": " + msg;
					}
				}
			}
			imp.close();
		}
	}
	if (progress) progress(files.length, files.length);
	Packages.ij.IJ.showProgress(1, 1);
	FlatFieldRun.status("Saving the dark reference");

	var stamp = new Packages.java.text.SimpleDateFormat("yyyy-MM-dd HH:mm:ss").format(new Packages.java.util.Date());
	var lines = ["Version=" + FlatFieldRun.VERSION, "DarkfieldFolder=" + dir.getName(), "Computed=" + stamp,
		"Extensions=" + extList.join("|"), "Files=" + files.length];
	var sig = [];
	for (i = 0; i < files.length; i++) {
		var ff = new Packages.java.io.File(dir, files[i]);
		lines.push("File" + (i + 1) + "=" + files[i]);
		sig.push(files[i] + " " + ff.length() + " " + ff.lastModified());
	}
	lines.push("Signature=" + FlatFieldRun.md5(sig.join("\n")), "DarkChannels=" + darkChannels, "Width=" + w, "Height=" + h);
	new Packages.java.io.File(refDir).mkdirs();
	var summary = [];
	for (d = 1; d <= darkChannels; d++) {
		var r = FlatFieldBaSiC.darkFinish(acc[d]);
		acc[d] = null;
		FlatFieldRun.saveTiff(r.dark, refDir + FlatFieldRun.darkImageName(d));
		var p = "Channel" + d + ".";
		lines.push(p + "Frames=" + r.frames, p + "Mean=" + r.mean, p + "ReadNoise=" + r.readNoise, p + "ZeroShare=" + r.zeroShare,
			p + "FixedPatternSD=" + FlatFieldRun.spatialSD(r.dark, r.mean),
			p + "Exposure=" + (exposure[d] ? exposure[d].join("; ") : ""), p + "Image=" + FlatFieldRun.darkImageName(d));
		summary.push("Channel" + d + "=" + r.frames + "," + r.mean + "," + r.readNoise);
	}
	// a channel image a larger earlier dark set left behind
	var left = new Packages.java.io.File(refDir).list();
	for (i = 0; left !== null && i < left.length; i++) {
		var m = /^Dark reference Channel(\d+)\.tif$/.exec(String(left[i]));
		if (m && parseInt(m[1], 10) > darkChannels) new Packages.java.io.File(refDir + left[i])["delete"]();
	}
	FlatFieldRun.writeText(refDir + FlatFieldRun.DARK_RECORD, lines.join("\n") + "\n");
	FlatFieldRun.status("");
	return "OK|" + summary.join(";");
};

/* Each plane's exposure time as Bio-Formats reports it, value and unit, added
 * to found[channel] (1-based) when not already there. Recorded, not judged or
 * converted. A Zeiss CZI's comes from its own key instead,
 * Information|Image|Channel|ExposureTime (Acquisition keys.js, loaded first):
 * Bio-Formats fills a CZI's plane exposures from the experiment's first
 * tracks by position, inactive ones included, so a track ZEN did not acquire
 * gives its exposure to a channel it did whenever it comes first. A CZI
 * whose key list is refused (an unmixed file's Id guard) records none; one
 * with no list, the planes' as before. A file it cannot read adds nothing;
 * the dark reference does not depend on it.
 */
FlatFieldRun.exposures = function (path, found) {
	var reader = null;
	var add = function (d, text) {
		if (!found[d]) found[d] = [];
		if (found[d].indexOf(text) < 0) found[d].push(text);
	};
	try {
		var svc = new Packages.loci.common.services.ServiceFactory().getInstance(Packages.java.lang.Class.forName("loci.formats.services.OMEXMLService"));
		var meta = svc.createOMEXMLMetadata();
		reader = new Packages.loci.formats.ImageReader();
		reader.setMetadataStore(meta);
		reader.setMetadataFiltered(true);
		reader.setId(path);
		var czi = String(reader.getFormat()) == "Zeiss CZI";
		for (var s = 0; s < meta.getImageCount(); s++) {
			if (czi && s < reader.getSeriesCount()) {
				reader.setSeries(s);
				var nC = meta.getChannelCount(s);
				var ex = AcquisitionKeys.cziExposure(AcquisitionKeys.fromReader(reader), nC);
				if (ex !== null) {
					if (!AcquisitionKeys.isRefused(ex)) {
						for (var k = 0; k < nC; k++) if (ex[k] !== null) add(k + 1, Number(ex[k]) + " ms");
					}
					continue;
				}
			}
			for (var p = 0; p < meta.getPlaneCount(s); p++) {
				var e = meta.getPlaneExposureTime(s, p), c = meta.getPlaneTheC(s, p);
				if (e === null || c === null) continue;
				add(Number(c.getValue()) + 1, Number(e.value()) + " " + String(e.unit().getSymbol()));
			}
		}
	} catch (err) {
		// no exposure from this file
	}
	try {
		if (reader !== null) reader.close();
	} catch (err2) {
		// nothing to close
	}
};

// hex MD5 of a string's UTF-8 bytes
FlatFieldRun.md5 = function (text) {
	var dg = Packages.java.security.MessageDigest.getInstance("MD5").digest(new Packages.java.lang.String(text).getBytes("UTF-8"));
	var out = "";
	for (var i = 0; i < dg.length; i++) out += ((dg[i] & 0xff) + 0x100).toString(16).substring(1);
	return out;
};

/* The spread of the mean dark frame between pixels (sample SD about its mean):
 * the camera's fixed pattern, plus what is left of the noise after averaging,
 * read noise / sqrt(frames).
 */
FlatFieldRun.spatialSD = function (fp, mean) {
	var px = fp.getPixels(), n = px.length, ss = 0, v;
	for (var i = 0; i < n; i++) {
		v = px[i] - mean;
		ss += v * v;
	}
	return (n > 1) ? Math.sqrt(ss / (n - 1)) : NaN;
};

/* The record in refDir as an object of its keys (strings), or null when there
 * is none or an image it names is missing.
 */
FlatFieldRun.readDarks = function (refDir) {
	var text = FlatFieldRun.readText(refDir + FlatFieldRun.DARK_RECORD);
	if (text === null) return null;
	var rec = {}, lines = text.split(/\r?\n/);
	for (var i = 0; i < lines.length; i++) {
		var cut = lines[i].indexOf("=");
		if (cut > 0) rec[lines[i].substring(0, cut)] = lines[i].substring(cut + 1);
	}
	var n = parseInt(rec.DarkChannels, 10);
	if (!(n >= 1)) return null;
	for (var d = 1; d <= n; d++) if (!new Packages.java.io.File(refDir + FlatFieldRun.darkImageName(d)).isFile()) return null;
	return rec;
};

/* Image channel c's dark, for images with nData channels. A dark set with one
 * channel serves every channel (one camera); with nData channels, channel c's
 * dark is its channel c (each channel may have its own camera or sensor
 * region); anything else is refused. Returns { frames,
 * mean, readNoise, zeroShare, fixedPatternSD, width, height, darkChannels,
 * files, darkChannel, image, key } or { error }. key names what makes a fit
 * stale: the files, not when they were measured.
 */
FlatFieldRun.darkFor = function (refDir, c, nData) {
	var rec = FlatFieldRun.readDarks(refDir);
	if (rec === null) return { error: "there is no dark reference: choose the darkfield folder again in Setup's Experiment settings" };
	var nC = parseInt(rec.DarkChannels, 10), n = parseInt(nData, 10), ch = parseInt(c, 10);
	if (nC !== 1 && nC !== n)
		return { error: "The dark images have " + nC + " channels and the images " + n + ": a dark set needs one channel, or one per channel of the images" };
	var d = (nC === 1) ? 1 : ch;
	if (!(d >= 1 && d <= nC)) return { error: "the dark images have no Channel " + c };
	var p = "Channel" + d + ".";
	return {
		frames: parseInt(rec[p + "Frames"], 10), mean: parseFloat(rec[p + "Mean"]), readNoise: parseFloat(rec[p + "ReadNoise"]),
		zeroShare: parseFloat(rec[p + "ZeroShare"]), fixedPatternSD: parseFloat(rec[p + "FixedPatternSD"]),
		width: parseInt(rec.Width, 10), height: parseInt(rec.Height, 10), darkChannels: nC, files: parseInt(rec.Files, 10),
		darkChannel: d, image: refDir + FlatFieldRun.darkImageName(d),
		key: "version " + rec.Version + "; folder " + rec.DarkfieldFolder + "; files " + rec.Signature + "; dark channel " + d
	};
};

/* What Setup calls before the fits: the dark reference the main
 * menu stored, checked against the images (darkFor) for each channel in
 * channels (config numbers, "1,3"). Measured here instead, into the same
 * place, only when there is no record or it describes another folder: a
 * darkfield folder marked before the menu measured on selection. Returns
 * "OK|Channel<c>=frames,mean,read noise,zero share,width,height,dark
 * channels,files;..." or "ERROR|<reason>".
 */
FlatFieldRun.darks = function (refDir, darkDir, exts, nData, channels, label) {
	var want = String(channels).split(","), lines = [];
	var show = FlatFieldRun.percent(label);
	var rec = FlatFieldRun.readDarks(refDir);
	if (rec === null || rec.DarkfieldFolder !== String(new Packages.java.io.File(darkDir).getName())) {
		// The operator's FlatField answer survives the measurement, which writes
		// the record without it (the main menu appends it after measuring)
		var recPath = refDir + "Dark reference.txt";
		var was = FlatFieldRun.readText(recPath);
		var answer = was === null ? null : /^FlatField=.*$/m.exec(was);
		var made = FlatFieldRun.measureDarks(darkDir, exts, refDir, function (i, n) { show(i / n); });
		if (made.indexOf("OK|") !== 0) return made;
		if (answer !== null) {
			var now = FlatFieldRun.readText(recPath);
			if (now !== null) {
				if (now !== "" && now.charAt(now.length - 1) !== "\n") now = now + "\n";
				FlatFieldRun.writeText(recPath, now + answer[0] + "\n");
			}
		}
	}
	show(1);
	for (var k = 0; k < want.length; k++) {
		var dk = FlatFieldRun.darkFor(refDir, want[k], nData);
		if (dk.error) return "ERROR|" + dk.error;
		lines.push("Channel" + want[k] + "=" + [dk.frames, dk.mean, dk.readNoise, dk.zeroShare, dk.width, dk.height, dk.darkChannels, dk.files].join(","));
	}
	return "OK|" + lines.join(";");
};

// ---- one channel's estimate --------------------------------------------------

/* The share of dark pixels at 0 above which the camera's offset is taken to
 * clip the dark level, so the zero level, and with it the size of the shading,
 * is unknown. The same 1% as the port's low-clip rule.
 */
FlatFieldRun.DARK_ZERO_MAX = 0.01;

/* Channel c's flat-field from the fields listed in listPath (one per line:
 * "<absolute path>\t<condition>"), one plane per field: the first frame of a
 * time series (frames of one field put the same cells in
 * the same place, so more of them would read cells as illumination and narrow
 * the confidence interval falsely). Then the confidence check, and both saved
 * (Staging) with the full-size flat-field (Diagnostics) and its heat map
 * (Flatfield heat maps), the map written whether or not the channel is
 * corrected.
 * The dark is the stored reference in refDir, for images of nData channels.
 * Reuses a saved fit whose inputs match. label, if given, is the Log line to
 * carry the percent done (FlatFieldRun.percent). Returns "OK|<summary>" or
 * "ERROR|why".
 *
 * THE PERCENT IS SHARED BY TIME, MEASURED ON HYPER7 (42 fields):
 * reading and shrinking the images is about the first 45% (35 s), the fit the
 * next 45% (35 s), the confidence check the rest (6 to 8 s). The fit's share
 * follows its iterations, counted against the two rounds of about 25 that every
 * fit measured so far has taken; a fit that runs longer holds just under 90%
 * until it ends.
 */
FlatFieldRun.READ_SHARE = 0.45;
FlatFieldRun.FIT_SHARE = 0.45;
FlatFieldRun.FIT_ROUNDS = 2;
FlatFieldRun.FIT_ITERATIONS = 25;

FlatFieldRun.estimate = function (listPath, c, title, stagingDir, diagDir, refDir, nData, label) {
	var show = FlatFieldRun.percent(label);
	show(0);
	var dk = FlatFieldRun.darkFor(refDir, c, nData);
	if (dk.error) return "ERROR|" + dk.error;
	var listText = FlatFieldRun.readText(listPath);
	if (listText === null) return "ERROR|The field list could not be read";
	var lines = listText.split(/\r?\n/), fields = [], i;
	for (i = 0; i < lines.length; i++) {
		if (lines[i] === "") continue;
		var tab = lines[i].indexOf("\t");
		fields.push({ path: (tab < 0) ? lines[i] : lines[i].substring(0, tab), cond: (tab < 0) ? "" : lines[i].substring(tab + 1) });
	}
	var key = "run " + FlatFieldRun.VERSION + "; save " + FlatFieldBaSiC.SAVE_VERSION + "; channel " + c + "; dark " + dk.key + "; fields " + listText;
	var jsonPath = stagingDir + "Flat field Channel" + c + ".json";
	var saved = FlatFieldBaSiC.loadFit(jsonPath, key);
	if (saved !== null) {
		FlatFieldRun.writeDiagnostics(saved.result, c, title, diagDir, false);
		show(1);
		// reused=1: nothing on disk was rewritten, which Setup's choice file relies on
		return "OK|reused=1;" + FlatFieldRun.summary(saved.result, saved.confidence);
	}

	var darkImp = Packages.ij.IJ.openImage(dk.image);
	if (darkImp === null) return "ERROR|The dark reference for Channel " + c + " could not be read";
	var R = FlatFieldRun.READ_SHARE, F = FlatFieldRun.FIT_SHARE, NR = FlatFieldRun.FIT_ROUNDS, NI = FlatFieldRun.FIT_ITERATIONS;
	var acc = FlatFieldBaSiC.begin(darkImp.getWidth(), darkImp.getHeight(), darkImp.getProcessor(), {
		progress: function (round, k) { show(R + F * Math.min(0.99, (round + Math.min(1, k / NI)) / NR)); }
	});
	var skipped = [], absent = 0, wrongSize = 0;
	for (i = 0; i < fields.length; i++) {
		show(R * i / fields.length);
		FlatFieldRun.status("Flat-field: Channel " + c + ", reading field " + (i + 1) + " of " + fields.length);
		Packages.ij.IJ.showProgress(i, fields.length);
		var o = null, openError = "";
		try {
			o = FlatFieldRun.openForPlanes(fields[i].path);
		} catch (e) {
			o = null;
			openError = " (" + e + ")";
		}
		if (o === null) { skipped.push(fields[i].path + ": could not be opened" + openError); continue; }
		var imp = o.imp, raw = !FlatFieldRun.isTiff(fields[i].path);
		var k = FlatFieldRun.positionOf(imp, c, raw, o.props);
		if (k === 0) { absent++; imp.close(); continue; }
		var ip = imp.getStack().getProcessor(imp.getStackIndex(k, 1, 1));
		var msg = FlatFieldBaSiC.add(acc, ip, fields[i].cond);
		if (msg !== "") { wrongSize++; skipped.push(fields[i].path + ": " + msg); }
		imp.close();
	}
	Packages.ij.IJ.showProgress(1, 1);
	var n = acc.fields.length;
	if (n < 2) {
		var why = "Channel " + c + ": " + n + " field" + (n === 1 ? "" : "s") + " could be used";
		if (wrongSize > 0) why += "; " + wrongSize + " are not the dark images' size";
		else if (absent > 0) why += "; " + absent + " do not hold this channel";
		else if (skipped.length > 0) why += "; " + skipped[0];
		return "ERROR|" + why;
	}
	FlatFieldRun.status("Flat-field: Channel " + c + ", fitting " + n + " fields");
	show(R);
	var r = FlatFieldBaSiC.finish(acc);
	show(R + F);
	var qc = FlatFieldBaSiC.confidence(r, r.input, r.fields, r.size, r.conditions);

	// FluoroMAP's checks on the dark, beside the port's on the fit
	if (dk.zeroShare > FlatFieldRun.DARK_ZERO_MAX)
		qc.reasons.push("dark images clipped at 0 (" + (100 * dk.zeroShare).toFixed(1) + "% of pixels): raise the camera offset");
	var sorted = new Float64Array(r.input.length);
	for (i = 0; i < r.input.length; i++) sorted[i] = r.input[i];
	if (FlatFieldBaSiC.median(sorted, sorted.length) <= 0) qc.reasons.push("the dark images are not darker than the images");
	if (skipped.length > 0) qc.reasons.push(skipped.length + " field" + (skipped.length === 1 ? "" : "s") + " left out");
	// a field left out is a note, not a reason to refuse; the rest are
	var refuse = false;
	for (i = 0; i < qc.reasons.length; i++) if (qc.reasons[i].indexOf(" left out") < 0) refuse = true;
	qc.recommend = refuse ? "do not correct" : "correct";
	qc.skipped = skipped;
	qc.absent = absent;

	var err = FlatFieldBaSiC.saveFit(jsonPath, r, qc, key);
	FlatFieldRun.writeDiagnostics(r, c, title, diagDir, true);
	show(1);
	if (err !== "") return "ERROR|" + err;
	return "OK|" + FlatFieldRun.summary(r, qc);
};

FlatFieldRun.summary = function (r, qc) {
	return "fields=" + qc.fieldsUsed + ";estimate=" + qc.estimate + ";margin=" + qc.margin + ";recommend=" + qc.recommend;
};

/* THE HEAT MAPS ARE FOR THE OPERATOR TO FIND (too buried
 * in Diagnostics), so they go in Flatfield heat maps/ in the documentation
 * folder, beside Diagnostics rather than inside it. The data (the .tif, Flat
 * field.csv) stays in Diagnostics/Flat field/. diagDir is that folder, so the
 * documentation folder is two up.
 */
FlatFieldRun.HEAT_MAP_FOLDER = "Flatfield heat maps";

FlatFieldRun.heatMapDir = function (diagDir) {
	var docs = new Packages.java.io.File(diagDir).getParentFile().getParentFile();
	var d = new Packages.java.io.File(docs, FlatFieldRun.HEAT_MAP_FOLDER);
	if (!d.isDirectory()) d.mkdirs();
	return String(d.getPath()).replace(/\\/g, "/") + "/";
};

/* A heat map left in diagDir is removed once the new
 * one is in place, so the two never disagree. `delete` is a reserved word,
 * reached by bracket as a precaution for an older Java 8 Nashorn (see the main
 * menu's MarkerClear).
 */
FlatFieldRun.retireOldPng = function (oldPath, newPath) {
	var o = new Packages.java.io.File(oldPath);
	if (o.isFile() && new Packages.java.io.File(newPath).isFile()) o["delete"]();
};

// the full-size flat-field and the heat map, written unless already there
FlatFieldRun.writeDiagnostics = function (r, c, title, diagDir, force) {
	var tif = diagDir + "Flat field Channel" + c + ".tif";
	var png = FlatFieldRun.heatMapDir(diagDir) + "Flat field Channel" + c + ".png";
	if (force || !new Packages.java.io.File(tif).isFile()) FlatFieldRun.saveTiff(r.flatFull, tif);
	if (force || !new Packages.java.io.File(png).isFile())
		FlatFieldRun.savePng(FlatFieldBaSiC.heatMap(r.flat, r.size, r.width, r.height, title + ": flat-field S"), png);
	FlatFieldRun.retireOldPng(diagDir + "Flat field Channel" + c + ".png", png);
};

// ---- the operator's choice ---------------------------------------------------

/* The decision, one column per channel, laid out wide and shown at the top of
 * the screen: the heat map, what it means in numbers, the
 * recommendation and a tick box set to it. specPath lists the channels, one
 * per line: "<c>\t<title>\tOK" or "<c>\t<title>\tERROR\t<reason>". Returns
 * "<c>=1,<c>=0,..." or "CANCEL", and writes Flat field.csv and Flat fields.png
 * with the choice. Headless (a harness), the recommendations are the answer.
 */
FlatFieldRun.dialog = function (specPath, stagingDir, diagDir, darkName, refDir, nData) {
	var spec = FlatFieldRun.readText(specPath);
	if (spec === null) return "ERROR|No flat-field channels to show";
	var rows = spec.split(/\r?\n/), cols = [], i;
	for (i = 0; i < rows.length; i++) {
		if (rows[i] === "") continue;
		var f = rows[i].split("\t");
		var col = { c: f[0], title: f[1], ok: f[2] === "OK", error: (f.length > 3) ? f[3] : "" };
		if (col.ok) {
			var data = null;
			try { data = JSON.parse(FlatFieldRun.readText(stagingDir + "Flat field Channel" + col.c + ".json")); } catch (e) { data = null; }
			if (data === null || !data.fit || !data.confidence) { col.ok = false; col.error = "its saved fit could not be read"; }
			else { col.fit = data.fit; col.qc = data.confidence; }
		}
		cols.push(col);
	}
	var answer = null;
	if (Packages.java.awt.GraphicsEnvironment.isHeadless()) {
		answer = [];
		for (i = 0; i < cols.length; i++) answer.push(cols[i].c + "=" + ((cols[i].ok && cols[i].qc.recommend === "correct") ? 1 : 0));
		answer = answer.join(",");
	} else {
		answer = FlatFieldRun.showDialog(cols, darkName);
	}
	if (answer !== "CANCEL") FlatFieldRun.writeRecords(cols, answer, diagDir, darkName, refDir, nData);
	return answer;
};

// "1=1,3=0" -> { "1": true, "3": false }
FlatFieldRun.parseChoice = function (choice) {
	var out = {}, parts = String(choice).split(",");
	for (var i = 0; i < parts.length; i++) {
		var kv = parts[i].split("=");
		if (kv.length === 2) out[kv[0]] = (kv[1] === "1");
	}
	return out;
};

FlatFieldRun.pct = function (v, d) { return (v === null || isNaN(v)) ? "-" : Number(v).toFixed(d); };

// the lines under a channel's heat map
FlatFieldRun.describe = function (col) {
	if (!col.ok) return ["Cannot be estimated:", col.error];
	var q = col.qc, out = [];
	out.push("Corners " + FlatFieldRun.pct(q.estimate, 1) + "% dimmer than the center");
	out.push("95% interval " + FlatFieldRun.pct(q.ciLow, 1) + " to " + FlatFieldRun.pct(q.ciHigh, 1) + "%, " + q.fieldsUsed + " images");
	if (q.condition && q.condition.p !== null && !isNaN(q.condition.p))
		out.push("Conditions " + (q.condition.p < FlatFieldBaSiC.QC.conditionP ? "differ" : "agree") + " (p = " + Number(q.condition.p).toPrecision(2) + ")");
	if (q.recommend === "correct") out.push("Recommended: correct");
	else out.push("Not recommended:");
	for (var i = 0; i < q.reasons.length; i++) out.push(q.reasons[i]);
	return out;
};

// A FRAME, NOT A DIALOG OWNED BY IMAGEJ (these windows
// could not be clicked to or Alt-Tabbed to). On Windows an owned dialog has no
// taskbar button and no place in Alt-Tab; a frame has both, under ImageJ's
// icon. It does not float above ImageJ's windows, so it can go behind one;
// the taskbar brings it back.
// A frame cannot be modal, so the caller waits on a latch the window releases
// when it goes. The
// caller is Setup's macro thread, never the event thread, which the
// wait would freeze.
FlatFieldRun.showDialog = function (cols, darkName) {
	var sw = Packages.javax.swing;
	var result = { answer: "CANCEL", latch: new Packages.java.util.concurrent.CountDownLatch(1) };
	var holder = { dlg: null };
	sw.SwingUtilities.invokeAndWait(new Packages.java.lang.Runnable({ run: function () {
		var d = FlatFieldRun.buildDialog(cols, darkName, result);
		holder.dlg = d.dlg;
		d.dlg.setVisible(true);
		// It comes up after minutes of estimation, and the operator may be in
		// another program: on Windows toFront alone only flashes the taskbar
		// button, so the window is put on top and back, as SmartRound.run does
		d.dlg.setAlwaysOnTop(true);
		d.dlg.toFront();
		d.dlg.setAlwaysOnTop(false);
	} }));
	try {
		result.latch.await();
	} catch (e) {
		// The macro was aborted while the window was up
		var gone = holder.dlg;
		if (gone !== null) sw.SwingUtilities.invokeLater(new Packages.java.lang.Runnable({ run: function () { gone.dispose(); } }));
		return "CANCEL";
	}
	return result.answer;
};

/* The dialog, built, laid out and placed, not shown: result.answer is set by
 * its buttons. Apart from showDialog so a test can paint it without a window.
 * On the event thread.
 */
FlatFieldRun.buildDialog = function (cols, darkName, result) {
	var sw = Packages.javax.swing, awt = Packages.java.awt;
	var screen = awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();
	var n = cols.length;
	// one column per channel across the screen; the map sized to fit
	var colW = Math.min(480, Math.floor((screen.width - 80) / n) - 24);
	var mapW = Math.max(140, colW - 120);
	var saveW = FlatFieldBaSiC.HEAT.mapWidth;
	var boxes = [];
	var dlg;
	(function () {
		// For its icon only: the frame has no owner
		var owner = Packages.ij.IJ.getInstance();
		dlg = new sw.JFrame("Flat-field correction");
		// ImageJ's icon on the taskbar button, not Java's
		if (owner !== null && owner.getIconImage() !== null) dlg.setIconImage(owner.getIconImage());
		dlg.setDefaultCloseOperation(sw.WindowConstants.DISPOSE_ON_CLOSE);
		// However it goes - OK, Cancel or the window's close - the waiting caller
		// is released. A test builds it with no latch
		var noop = function (e) {};
		dlg.addWindowListener(new awt.event.WindowListener({
			windowClosed: function (e) { if (result.latch) result.latch.countDown(); },
			windowOpened: noop, windowClosing: noop, windowIconified: noop,
			windowDeiconified: noop, windowActivated: noop, windowDeactivated: noop
		}));
		var root = new sw.JPanel(new awt.BorderLayout(0, 10));
		root.setBorder(sw.BorderFactory.createEmptyBorder(12, 14, 12, 14));
		root.add(new sw.JLabel("Estimated from this experiment's images and the darkfield folder " + darkName + ". Tick the channels to correct."), awt.BorderLayout.NORTH);
		var row = new sw.JPanel(new awt.GridLayout(1, n, 18, 0));
		for (var k = 0; k < n; k++) {
			var col = cols[k];
			var p = new sw.JPanel();
			p.setLayout(new sw.BoxLayout(p, sw.BoxLayout.Y_AXIS));
			if (col.ok) {
				FlatFieldBaSiC.HEAT.mapWidth = mapW;
				var flat = new Float64Array(col.fit.flat.length);
				for (var j = 0; j < flat.length; j++) flat[j] = col.fit.flat[j];
				var cp = FlatFieldBaSiC.heatMap(flat, col.fit.size, col.fit.width, col.fit.height, col.title + ": flat-field S");
				FlatFieldBaSiC.HEAT.mapWidth = saveW;
				var pic = new sw.JLabel(new sw.ImageIcon(cp.createImage()));
				pic.setAlignmentX(awt.Component.LEFT_ALIGNMENT);
				p.add(pic);
			} else {
				var t = new sw.JLabel(col.title);
				t.setFont(t.getFont().deriveFont(awt.Font.BOLD));
				t.setAlignmentX(awt.Component.LEFT_ALIGNMENT);
				p.add(t);
			}
			var lines = FlatFieldRun.describe(col);
			var html = "<html><body style='width:" + (colW - 10) + "px'>";
			for (var m = 0; m < lines.length; m++) html += (m > 0 ? "<br>" : "") + FlatFieldRun.escape(lines[m]);
			html += "</body></html>";
			var text = new sw.JLabel(html);
			text.setAlignmentX(awt.Component.LEFT_ALIGNMENT);
			p.add(sw.Box.createVerticalStrut(6));
			p.add(text);
			var box = new sw.JCheckBox("Correct " + col.title);
			box.setSelected(col.ok && col.qc.recommend === "correct");
			box.setEnabled(col.ok);
			box.setAlignmentX(awt.Component.LEFT_ALIGNMENT);
			p.add(sw.Box.createVerticalStrut(6));
			p.add(box);
			boxes.push(box);
			row.add(p);
		}
		root.add(row, awt.BorderLayout.CENTER);
		var buttons = new sw.JPanel(new awt.FlowLayout(awt.FlowLayout.RIGHT, 8, 0));
		var ok = new sw.JButton("OK"), cancel = new sw.JButton("Cancel");
		ok.addActionListener(new awt.event.ActionListener({ actionPerformed: function (e) {
			var a = [];
			for (var b = 0; b < boxes.length; b++) a.push(cols[b].c + "=" + (boxes[b].isSelected() ? 1 : 0));
			result.answer = a.join(",");
			dlg.dispose();
		} }));
		cancel.addActionListener(new awt.event.ActionListener({ actionPerformed: function (e) { dlg.dispose(); } }));
		buttons.add(ok);
		buttons.add(cancel);
		root.add(buttons, awt.BorderLayout.SOUTH);
		dlg.setContentPane(root);
		dlg.getRootPane().setDefaultButton(ok);
		dlg.pack();
		// wide, at the top of the screen, centred
		var w = Math.min(dlg.getWidth(), screen.width), h = Math.min(dlg.getHeight(), screen.height);
		dlg.setBounds(screen.x + Math.max(0, Math.round((screen.width - w) / 2)), screen.y, w, h);
	})();
	return { dlg: dlg, boxes: boxes };
};

FlatFieldRun.escape = function (s) {
	return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
};

FlatFieldRun.csvCell = function (s) {
	var t = String(s);
	return (/[",\n]/.test(t)) ? "\"" + t.replace(/"/g, "\"\"") + "\"" : t;
};

/* Flat field.csv, one row per channel with the operator's choice, and the heat
 * maps side by side in Flat fields.png, in Flatfield heat maps/.
 */
FlatFieldRun.writeRecords = function (cols, answer, diagDir, darkName, refDir, nData) {
	var choice = FlatFieldRun.parseChoice(answer), rows = [], panels = [], i;
	rows.push("Channel,Images used,Corners dimmer than center (%),95% interval from (%),95% interval to (%),Conditions p,Flat-field lowest,Flat-field highest,Recommendation,Reasons,Corrected,Darkfield folder,Dark frames");
	for (i = 0; i < cols.length; i++) {
		var col = cols[i], q = col.qc, dk = FlatFieldRun.darkFor(refDir, col.c, nData);
		var cells = [col.title];
		if (col.ok) {
			cells.push(q.fieldsUsed, FlatFieldRun.pct(q.estimate, 2), FlatFieldRun.pct(q.ciLow, 2), FlatFieldRun.pct(q.ciHigh, 2),
				(q.condition && q.condition.p !== null) ? Number(q.condition.p).toPrecision(3) : "",
				FlatFieldRun.pct(q.sMin, 4), FlatFieldRun.pct(q.sMax, 4),
				q.recommend === "correct" ? "Correct" : "Do not correct", q.reasons.join("; "));
			var flat = new Float64Array(col.fit.flat.length);
			for (var j = 0; j < flat.length; j++) flat[j] = col.fit.flat[j];
			panels.push(FlatFieldBaSiC.heatMap(flat, col.fit.size, col.fit.width, col.fit.height, col.title + ": flat-field S"));
		} else {
			cells.push("", "", "", "", "", "", "", "Cannot be estimated", col.error);
		}
		cells.push(choice[col.c] ? "Yes" : "No", darkName, dk.error ? "" : dk.frames);
		var esc = [];
		for (var e = 0; e < cells.length; e++) esc.push(FlatFieldRun.csvCell(cells[e]));
		rows.push(esc.join(","));
	}
	FlatFieldRun.writeText(diagDir + "Flat field.csv", rows.join("\n") + "\n");
	if (panels.length > 0) {
		var all = FlatFieldRun.heatMapDir(diagDir) + "Flat fields.png";
		FlatFieldRun.savePng(FlatFieldBaSiC.sideBySide(panels), all);
		FlatFieldRun.retireOldPng(diagDir + "Flat fields.png", all);
	}
};

// ---- the correction ----------------------------------------------------------

/* The open image with this ID (or title), corrected in place: every plane of
 * every chosen channel (choice "<c>=1,..."), with that channel's flat-field
 * and dark (the stored reference in refDir, for images of nData channels).
 * The image must be the camera's size: Image processing corrects before it
 * shifts and crops. By ID, which finds a batch-mode image. Marks the image
 * FluoroMAP.FlatField so it is never corrected twice. Returns "OK|<counts>" or
 * "ERROR|<reason>".
 *
 * EACH PLANE IS CORRECTED BY THE COMPILED HELPER, Shared scripts/Flat
 * field.groovy (FluoroMapFlatField.applyInPlace), which the calling macro
 * loads into ImageJ's property store first (Setup's FlatFieldLoad through the
 * block's CompiledLoad, the utilities' FlatFieldHelperLoad). Without it the
 * image is not corrected: there is no second correction here.
 */
FlatFieldRun.correct = function (title, diagDir, choice, refDir, nData) {
	var imp = (typeof title === "number") ? Packages.ij.WindowManager.getImage(title) : Packages.ij.WindowManager.getImage(String(title));
	if (imp === null) return "ERROR|No open image " + title;
	var done = imp.getProp("FluoroMAP.FlatField");
	if (done !== null && String(done) !== "") return "OK|already corrected";
	var helper = Packages.ij.IJ.getProperty("fluoromap.flatfield.obj");
	if (helper === null) return "ERROR|The compiled flat-field correction is not loaded (Shared scripts/Flat field.groovy)";
	var chosen = FlatFieldRun.parseChoice(choice), st = imp.getStack();
	var nC = imp.getNChannels(), nZ = imp.getNSlices(), nT = imp.getNFrames();
	var corrected = [], counts = { planes: 0, zeros: 0, tops: 0, ones: 0, clamped: 0 };
	for (var k = 1; k <= nC; k++) {
		var c = FlatFieldRun.labelChannel(FlatFieldRun.planeLabel(imp, st, k, null));
		if (c === 0 && nC === 1) c = FlatFieldRun.onlyChosen(chosen);
		if (c === 0 || !chosen[String(c)]) continue;
		var dk = FlatFieldRun.darkFor(refDir, c, nData);
		var flatIp = FlatFieldRun.cached(diagDir + "Flat field Channel" + c + ".tif");
		var darkIp = dk.error ? null : FlatFieldRun.cached(dk.image);
		if (dk.error || flatIp === null || darkIp === null) return "ERROR|The flat-field or dark reference for Channel " + c + " is missing";
		var W = flatIp.getWidth(), H = flatIp.getHeight();
		if (imp.getWidth() != W || imp.getHeight() != H)
			return "ERROR|" + imp.getWidth() + " x " + imp.getHeight() + " against " + W + " x " + H + " dark images";
		if (imp.getBitDepth() != 8 && imp.getBitDepth() != 16) return "ERROR|A " + imp.getBitDepth() + "-bit image cannot be flat-field corrected";
		for (var z = 1; z <= nZ; z++) {
			for (var t = 1; t <= nT; t++) {
				var ip = st.getProcessor(imp.getStackIndex(k, z, t));
				// zeros kept, maximum pixels set, the value they were set to, raised to 1, capped
				var res = helper.applyInPlace(ip, flatIp.getPixels(), darkIp.getPixels(), W, dk.mean, 0, 0);
				counts.planes++;
				counts.zeros += res[0];
				counts.tops += res[1];
				counts.ones += res[3];
				counts.clamped += res[4];
			}
		}
		corrected.push("Channel" + c);
	}
	if (corrected.length > 0) imp.setProp("FluoroMAP.FlatField", corrected.join(","));
	return "OK|channels=" + corrected.join(" ") + ";planes=" + counts.planes + ";zeros=" + counts.zeros + ";tops=" + counts.tops
		+ ";raised=" + counts.ones + ";clamped=" + counts.clamped;
};

/* The flat-field and dark images, read once per run and kept between calls in
 * ImageJ's own store for objects (IJ.setProperty), keyed by path, time and
 * size, since every call starts from nothing: reading and converting them for
 * every image cost about a second per channel. Image processing empties it
 * when the loop ends (forget).
 */
FlatFieldRun.CACHE = "FluoroMAP flat-field images";

FlatFieldRun.cached = function (path) {
	var cache = Packages.ij.IJ.getProperty(FlatFieldRun.CACHE);
	if (cache === null) {
		cache = new Packages.java.util.HashMap();
		Packages.ij.IJ.setProperty(FlatFieldRun.CACHE, cache);
	}
	var f = new Packages.java.io.File(path);
	if (!f.isFile()) return null;
	var key = path + "|" + f.lastModified() + "|" + f.length();
	var ip = cache.get(key);
	if (ip === null) {
		var imp = Packages.ij.IJ.openImage(path);
		if (imp === null) return null;
		ip = imp.getProcessor();
		cache.put(key, ip);
	}
	return ip;
};

FlatFieldRun.forget = function () {
	Packages.ij.IJ.setProperty(FlatFieldRun.CACHE, null);
	return "OK|";
};

// the one chosen channel, for an unlabelled single-channel image; 0 if not one
FlatFieldRun.onlyChosen = function (chosen) {
	var only = 0, count = 0;
	for (var key in chosen) if (chosen[key]) { only = parseInt(key, 10); count++; }
	return (count === 1) ? only : 0;
};
