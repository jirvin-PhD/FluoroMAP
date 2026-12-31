//////////////////////////////////////////////////////////////////////////////
// MICROSCOPE TYPE - what an image file's metadata says about the microscope
// that made it, for Setup's z step: "Confocal" for an optically sectioned
// acquisition, "Widefield" for a widefield one, "" when it says neither or the
// file cannot be read. The Flatten z stacks window opens on the answer, and
// asks when there is none.
//
// Read in this order, and only as far as an answer:
//   1. OME's acquisition mode per channel, which Bio-Formats fills for Zeiss
//      CZI. Any sectioned channel makes the image confocal.
//   2. The vendor's own keys (fromVendor), for formats that leave OME's empty:
//      Nikon NIS ("Modality", "Modality #n") lists EVERY mode on the light
//      path - a spinning-disk acquisition reads "Widefield Fluorescence,
//      Spinning Disk Confocal" - so a confocal mode anywhere wins, whatever
//      the order of the list; Olympus FluoView ("Observation Mode" LSM,
//      "[Channel n Parameters] Confocal" ON); Zeiss CZI
//      ("Information|Image|Channel|AcquisitionMode #n", once its Id guard
//      passes, Acquisition keys.js), any sectioned channel; a pinhole stated
//      by Leica (ATLConfocalSettingDefinition) or a Zeiss LSM's one detection
//      channel, which only a confocal has.
// Never a bare word anywhere: Zeiss widefield files carry a camera adapter
// named CameraAdapter.1xCSU, which a search for "CSU" would call confocal.
//
// A CONVERTED TIFF (AcquisitionKeys.resolve): its original, when the file its
// Info names exists and matches, is read as above; otherwise its Info, which
// is the vendor's key table, by the vendor keys alone (OME is not in it).
//
// One call: MicroscopeType.of(path). Setup evaluates this file after
// Acquisition keys.js, with the call appended (ZMicroscopeOf); ES5 only, for
// Rhino and Nashorn alike.
//////////////////////////////////////////////////////////////////////////////
var MicroscopeType = {
	// OME acquisition modes that section optically, and those that do not
	SECTIONED: ["LaserScanningConfocalMicroscopy", "SpinningDiskConfocal", "SlitScanConfocal",
		"SweptFieldConfocal", "MultiPhotonMicroscopy", "SecondHarmonicGenerationImaging",
		"StructuredIllumination", "SPIM", "STED"],
	WIDE: ["WideField", "BrightField"],

	of: function(path) {
		var res = null, b = null, out = "";
		try {
			res = AcquisitionKeys.resolve(path);
			if (res.route == "info") {
				out = MicroscopeType.fromVendor(res.table, res.nSource);
			} else if (res.route != "none") {
				var im = 0;
				if (res.route == "original") {
					b = res.bound;
					im = res.series;
				} else {
					b = AcquisitionKeys.bind(path);
				}
				out = MicroscopeType.fromOme(b.meta, im);
				if (out == "") {
					var nC = 0;
					try { nC = b.meta.getChannelCount(im); } catch (e0) { nC = b.reader.getSizeC(); }
					out = MicroscopeType.fromVendor(AcquisitionKeys.fromReader(b.reader), nC);
				}
			}
		} catch (e) {
			out = "";
		}
		AcquisitionKeys.close(b);
		if (res !== null && res.bound !== b) AcquisitionKeys.close(res.bound);
		return out;
	},

	// Image im's channels: any sectioned one is confocal
	fromOme: function(meta, im) {
		if (meta.getImageCount() <= im) return "";
		var wide = false;
		for (var c = 0; c < meta.getChannelCount(im); c++) {
			var m = null;
			try {
				m = meta.getChannelAcquisitionMode(im, c);
			} catch (e) {
				m = null;
			}
			if (m === null) continue;
			var v = "" + m;
			if (MicroscopeType.SECTIONED.indexOf(v) >= 0) return "Confocal";
			if (MicroscopeType.WIDE.indexOf(v) >= 0) wide = true;
		}
		return wide ? "Widefield" : "";
	},

	// The vendor keys named above, from a key table (AcquisitionKeys: a
	// reader's, or a TIFF's Info) of nC channels, or a Java map of them
	fromVendor: function(src, nC) {
		var T = AcquisitionKeys.asTable(src);
		var confocal = false, wide = false;
		AcquisitionKeys.each(T, function(k, v) {
			if (/^Modality( #\d+)?$/.test(k)) {
				if (/confocal|spinning disk/i.test(v)) confocal = true;
				else if (/widefield|wide-field|wide field/i.test(v)) wide = true;
			}
			if (k == "Observation Mode" && /^\s*LSM\s*$/.test(v)) confocal = true;
			if (/^\[Channel \d+ Parameters\] Confocal$/.test(k) && /^\s*ON\s*$/i.test(v)) confocal = true;
		});
		// Zeiss CZI: each channel's mode, by the Id guard and the count rule
		var modes = AcquisitionKeys.cziChannel(T, "AcquisitionMode", nC, function(v) { return AcquisitionKeys.text(v); }, false);
		if (modes !== null && !AcquisitionKeys.isRefused(modes)) {
			for (var c = 0; c < modes.length; c++) {
				var m = (modes[c] === null) ? "" : modes[c];
				if (MicroscopeType.SECTIONED.indexOf(m) >= 0 || /confocal|spinning disk/i.test(m)) confocal = true;
				else if (MicroscopeType.WIDE.indexOf(m) >= 0 || /widefield|wide-field|wide field/i.test(m)) wide = true;
			}
		}
		// A pinhole: Leica's confocal setting, or a Zeiss LSM's detection channel
		if (AcquisitionKeys.leicaKey(T, "Pinhole") !== null) confocal = true;
		var ph = AcquisitionKeys.num(AcquisitionKeys.get(T, "DetectionChannel Pinhole Diameter"));
		if (ph !== null && ph > 0) confocal = true;
		if (confocal) return "Confocal";
		if (wide) return "Widefield";
		return "";
	}
};
