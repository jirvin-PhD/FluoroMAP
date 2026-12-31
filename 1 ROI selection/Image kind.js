/* IMAGE KIND - is a file an intensity image FluoroMAP can measure?
 *
 * Setup asks this of the representative image when it is chosen, and of every
 * other source file before its metadata scan reads it (1 Setup.ijm,
 * ImageKindOf). FluoroMAP measures intensity images: x and y, channels that
 * are stains, z slices, time points. Some files Bio-Formats opens carry
 * another axis folded into one of those, and would be measured as nonsense
 * with no error anywhere:
 *
 *   lifetime   photon arrival-time bins (TCSPC FLIM) on T or C, or a
 *              frequency-domain FLIM file
 *   spectral   bands of one emission spectrum (a lambda scan) on C, T or Z
 *   other      any other extra axis Bio-Formats labels: polarization, phase,
 *              frequency, rotation, angle, illumination, tile
 *   unreadable no Bio-Formats reader knows the format
 *   damaged    a reader knows the format and could not read the file: cut
 *              short, empty, still being written or held by another program
 *
 * Bio-Formats' own macro extension aborts the macro on the last two, with no
 * sentence the operator can act on.
 *
 * ImageKind.of(path) answers "" for an intensity image, otherwise
 * "<kind>|<planes>|<axis>|<label>|<steps>":
 *   planes  how many planes the axis holding the extra steps has (0 unknown)
 *   axis    Z, C or T ("" unknown)
 *   label   what the steps are, in words: Bio-Formats' description or type of
 *           an "other" axis ("" when it states nothing usable), or, for
 *           damaged, the exception's class and message
 *   steps   how many of those planes are one run of the extra axis, when that
 *           is not all of them ("" otherwise): 8 lifetime bins repeated over 3
 *           frames is planes 24, steps 8; 10 spectral bands beside one
 *           transmitted channel is planes 11, steps 10
 * The answer holds no "|" or line break of its own. Headers only: no pixel is
 * read.
 *
 * Four tests, in this order (they flag none of 17,330
 * ordinary files):
 *  1. setId throws: UnknownFormatException is unreadable, any other throw is
 *     damaged and carries what was thrown.
 *  2. a labelled axis: Bio-Formats' modulo annotation on T, C or Z (OME-TIFF
 *     ModuloAlong*, Becker & Hickl .sdt, PicoQuant .bin, Lambert .fli).
 *  3. a lifetime format: the reader is one of LIFETIME_FORMATS. Some .sdt
 *     files carry no label (PhasorPy's tcspc.sdt).
 *  4. a wavelength scan: a run of SPECTRAL_MIN_CHANNELS or more neighbouring
 *     channels whose wavelengths step evenly (within SPECTRAL_EVEN_NM) by
 *     SPECTRAL_MAX_STEP_NM or less. A wavelength is the emission wavelength in
 *     nanometres, whatever unit the file states it in, when the channel's name
 *     is empty or holds that number (ZEN's unmixed CZIs keep the raw bands'
 *     wavelengths under stain names, nameAgrees), else a channel name
 *     that is one (Zeiss .lsm lambda files state no emission and name each
 *     channel by its band, "423"), and only between SPECTRAL_LOW_NM and
 *     SPECTRAL_HIGH_NM: names "001" to "005" are not a ladder. A run, not
 *     every channel, so a transmitted-light channel beside the bands does not
 *     hide them. Or Leica's own record of a lambda scan, a valid detection
 *     definition whose step count is the length of T, C or Z: Bio-Formats puts
 *     a Leica lambda scan on T with no label.
 * A script error after the file is open answers "" (the file is then read as
 * it was before this check existed), never a refusal of a file Setup can read.
 *
 * A CONVERTED TIFF (Acquisition keys.js, AcquisitionKeys.resolve):
 * test 1 runs on the TIFF itself, the file Setup opens. Tests 2 to 4 run on
 * its original when the file its Info names exists and matches it. With the
 * original gone they run on the Info (infoTests): a modulo label, OME's alone,
 * is lost; a Location in a lifetime format (.sdt, .spc, .bin, .fli) answers
 * lifetime, since the TIFF holds what the importer read of it; the ladder and
 * Leica's record read the Info's keys.
 *
 * Evaluated after Acquisition keys.js (Setup's ImageKindOf). Written to the
 * Rhino/Nashorn intersection, pure ASCII (verify.sh).
 */
var ImageKind = (function () {
	var LIFETIME_FORMATS = ["SPCImage Data", "SPC FIFO Data", "PicoQuant Bin", "LI-FLIM"];
	var SPECTRAL_MIN_CHANNELS = 5;
	var SPECTRAL_MAX_STEP_NM = 30;
	var SPECTRAL_EVEN_NM = 2;
	var SPECTRAL_LOW_NM = 350;
	var SPECTRAL_HIGH_NM = 900;

	// Text safe inside an answer: no field separator, no line break, not too long
	function clean(s) {
		if (s == null) return "";
		var t = String(s).replace(/[|\r\n\t]+/g, " ").replace(/^\s+|\s+$/g, "");
		if (t.length > 160) t = t.substring(0, 157) + "...";
		return t;
	}

	// Bio-Formats' words for an "other" axis: its description, else its type,
	// "" when it states neither, or only "other"
	function axisLabel(m) {
		var d = clean(m.typeDescription);
		if (d != "" && d.toLowerCase() != "null") return d.toLowerCase();
		var t = clean(m.type).toLowerCase();
		if (t == "" || t == "null" || t == "other") return "";
		return t;
	}

	function words(m, axis, size) {
		if (m == null) return null;
		if (m.length() <= 1) return null;
		var type = clean(m.type).toLowerCase();
		var kind = "other";
		if (type == "lifetime") kind = "lifetime";
		if (type == "spectra" || type == "lambda") kind = "spectral";
		var label = kind == "other" ? axisLabel(m) : type;
		return { kind: kind, n: size, axis: axis, label: label, steps: m.length() < size ? m.length() : "" };
	}

	// Whether a channel's name agrees with its stated emission: no name, or a
	// name holding a number within SPECTRAL_EVEN_NM of it ("415", "415-424",
	// "ChS1 415"). ZEN's unmixed channels keep the raw scan's band wavelengths
	// by position under stain names ("LD_PMT" at 415, "ER_PMT" at 468), which
	// is no spectrum: their names contradict the number, so it is not a band.
	function nameAgrees(name, nm) {
		if (name == null) return true;
		var s = clean(name);
		if (s == "" || s.toLowerCase() == "null") return true;
		var nums = s.match(/\d+(\.\d+)?/g);
		if (nums == null) return false;
		for (var k = 0; k < nums.length; k++) {
			if (Math.abs(parseFloat(nums[k]) - nm) <= SPECTRAL_EVEN_NM) return true;
		}
		return false;
	}

	// A channel's band in nanometres from its stated emission (nm, or null)
	// and its name, or null
	function band(emNm, name) {
		var nm = emNm;
		// A stated emission the channel's name contradicts is not a band
		if (nm != null && !nameAgrees(name, nm)) return null;
		if (nm == null) {
			var hit = name == null ? null : /^\s*(\d{3}(\.\d+)?)\s*(nm)?\s*$/i.exec(String(name));
			if (hit != null) nm = parseFloat(hit[1]);
		}
		if (nm == null || isNaN(nm)) return null;
		if (nm < SPECTRAL_LOW_NM || nm > SPECTRAL_HIGH_NM) return null;
		return nm;
	}

	// One channel's wavelength in nanometres, or null, from image im's OME
	function wavelength(meta, im, c) {
		var nm = null;
		var em = null;
		var name = null;
		try { name = meta.getChannelName(im, c); } catch (e3) { name = null; }
		try { em = meta.getChannelEmissionWavelength(im, c); } catch (e1) { em = null; }
		if (em != null) {
			try {
				var v = em.value(Packages.ome.units.UNITS.NANOMETER);
				if (v != null) nm = v.doubleValue();
			} catch (e2) { nm = null; }
		}
		return band(nm, name);
	}

	// The longest run of neighbouring wavelengths (null for none) stepping
	// evenly, rising or falling
	function ladderRun(nm) {
		var n = nm.length;
		var best = 0;
		for (var i = 0; i + 1 < n; i++) {
			if (nm[i] == null || nm[i + 1] == null) continue;
			var d = nm[i + 1] - nm[i];
			if (d == 0 || Math.abs(d) > SPECTRAL_MAX_STEP_NM) continue;
			var len = 2;
			for (var j = i + 1; j + 1 < n; j++) {
				if (nm[j + 1] == null) break;
				var dj = nm[j + 1] - nm[j];
				if (dj == 0 || Math.abs(dj) > SPECTRAL_MAX_STEP_NM) break;
				if ((dj > 0) != (d > 0)) break;
				if (Math.abs(dj - d) > SPECTRAL_EVEN_NM) break;
				len++;
			}
			if (len > best) best = len;
		}
		return best;
	}

	// Leica's record of a lambda scan: the step counts, when a definition is
	// valid. From key tables or Java maps (AcquisitionKeys.each): a reader's
	// global and series metadata, or a TIFF's Info
	function leicaSteps(sources) {
		var valid = 0;
		var steps = [];
		for (var m = 0; m < sources.length; m++) {
			AcquisitionKeys.each(sources[m], function (key, val) {
				key = String(key);
				val = String(val);
				if (/LambdaEmission #\d+\|ValidLambdaDetectionDefinition$/.test(key) && val == "1") valid++;
				if (/LambdaEmission #\d+\|LambdaDetectionStepCount$/.test(key)) steps.push(parseInt(val, 10));
			});
		}
		if (valid == 0) return [];
		return steps;
	}

	function answer(kind, n, axis, label, steps) {
		return kind + "|" + n + "|" + axis + "|" + clean(label) + "|" + steps;
	}

	// A Leica step count the length of T, C or Z: a lambda scan on that axis
	function leicaAnswer(steps, sizeT, sizeC, sizeZ) {
		var axes = [["T", sizeT], ["C", sizeC], ["Z", sizeZ]];
		for (var s = 0; s < steps.length; s++) {
			for (var a = 0; a < axes.length; a++) {
				if (steps[s] > 1 && steps[s] == axes[a][1]) return answer("spectral", steps[s], axes[a][0], "", "");
			}
		}
		return "";
	}

	// Tests 2 to 4 on a bound file's series s (r, meta)
	function tests(r, meta, s) {
		var out = "";
		r.setSeries(s);
		var sizeT = r.getSizeT();
		var sizeC = r.getEffectiveSizeC();
		var sizeZ = r.getSizeZ();
		var mods = [words(r.getModuloT(), "T", sizeT), words(r.getModuloC(), "C", sizeC), words(r.getModuloZ(), "Z", sizeZ)];
		// Lifetime first, then spectral, then any other label
		var order = ["lifetime", "spectral", "other"];
		for (var o = 0; o < order.length && out == ""; o++) {
			for (var i = 0; i < mods.length; i++) {
				if (mods[i] != null && mods[i].kind == order[o]) {
					out = answer(mods[i].kind, mods[i].n, mods[i].axis, mods[i].label, mods[i].steps);
					break;
				}
			}
		}
		if (out == "" && LIFETIME_FORMATS.indexOf(String(r.getFormat())) >= 0) {
			out = answer("lifetime", sizeT > 1 ? sizeT : 0, sizeT > 1 ? "T" : "", "", "");
		}
		if (out == "") {
			var nm = [];
			for (var c = 0; c < sizeC; c++) nm.push(wavelength(meta, s, c));
			var run = ladderRun(nm);
			if (run >= SPECTRAL_MIN_CHANNELS) out = answer("spectral", sizeC, "C", "", run < sizeC ? run : "");
		}
		if (out == "") out = leicaAnswer(leicaSteps([r.getGlobalMetadata(), r.getSeriesMetadata()]), sizeT, sizeC, sizeZ);
		return out;
	}

	// A CONVERTED TIFF WHOSE ORIGINAL IS GONE (res, AcquisitionKeys.resolve's
	// info route), the TIFF itself bound (r): what its Info still says. A
	// modulo label is OME's alone and is lost. A Location in a lifetime
	// format: the TIFF holds what the importer read of it, arrival-time bins
	// as planes. The wavelength ladder over the TIFF's channels, each its
	// source channel's emission and name (Acquisition keys.js, the CZI, OIB
	// and LSM rules). Leica's own lambda record, a key like any other
	function infoTests(r, res) {
		r.setSeries(0);
		var sizeT = r.getSizeT();
		var sizeC = r.getEffectiveSizeC();
		var sizeZ = r.getSizeZ();
		if (AcquisitionKeys.lifetimePath(AcquisitionKeys.get(res.table, "Location"))) {
			return answer("lifetime", sizeT > 1 ? sizeT : 0, sizeT > 1 ? "T" : "", "", "");
		}
		var f = AcquisitionKeys.fields(res.table, res.fmt, res.nSource);
		var em = AcquisitionKeys.mapField(f.Emission, res.map, sizeC);
		var names = AcquisitionKeys.mapField(f.Name, res.map, sizeC);
		var nm = [];
		for (var c = 0; c < sizeC; c++) nm.push(band(em === null ? null : em[c], names === null ? null : names[c]));
		var run = ladderRun(nm);
		if (run >= SPECTRAL_MIN_CHANNELS) return answer("spectral", sizeC, "C", "", run < sizeC ? run : "");
		return leicaAnswer(leicaSteps([res.table]), sizeT, sizeC, sizeZ);
	}

	function of(path) {
		var r = new Packages.loci.formats.ImageReader();
		var meta = Packages.loci.formats.MetadataTools.createOMEXMLMetadata();
		try {
			r.setMetadataStore(meta);
			r.setId(path);
		} catch (e) {
			try { r.close(); } catch (e2) { }
			// Rhino wraps a Java exception (javaException), Nashorn hands it over bare
			var je = e;
			try { if (e != null && e.javaException) je = e.javaException; } catch (e5) { }
			var cls = "";
			try { cls = String(je.getClass().getName()); } catch (e6) { cls = ""; }
			if (cls == "loci.formats.UnknownFormatException") return answer("unreadable", 0, "", "", "");
			var why = String(e);
			try { why = je.getClass().getSimpleName() + ": " + je.getMessage(); } catch (e7) { }
			return answer("damaged", 0, "", why, "");
		}
		// Tests 2 to 4: on the file itself; on a converted TIFF's original when
		// it exists and matches; on a TIFF's Info when its original is gone
		// (AcquisitionKeys.resolve, Acquisition keys.js)
		var out = "";
		var res = null;
		try { res = AcquisitionKeys.resolve(path); } catch (e8) { res = null; }
		try {
			if (res !== null && res.route == "original") out = tests(res.bound.reader, res.bound.meta, res.series);
			else if (res !== null && res.route == "info") out = infoTests(r, res);
			else out = tests(r, meta, 0);
		} catch (e3) {
			out = "";
		}
		if (res !== null) AcquisitionKeys.close(res.bound);
		try { r.close(); } catch (e4) { }
		return out;
	}

	return { of: of };
})();
