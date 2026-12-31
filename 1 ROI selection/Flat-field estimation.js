//////////////////////////////////////////////////////////////////////////////
// FluoroMAP - flat-field estimation
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// Portions of this file are a JavaScript translation of BaSiCPy
// (https://github.com/peng-lab/BaSiCPy), release 2.0.0, commit
// c9c47abf179776aae398aa4a135e6025bee8ece3, from src/basicpy/basicpy.py and
// src/basicpy/_torch_routines.py.
// Changes from the original: the approximate fitting mode only; the flat-field
// only (no dark-field, no baseline-only fit, no autotune, no intensity sorting,
// no time-lapse correction); double precision throughout, where the original
// computes in single; the largest singular value by power iteration on the Gram
// matrix in place of an SVD; PyTorch's antialiased bilinear resize and its
// bilinear enlargement rewritten from their definitions; a per-pixel dark
// reference subtracted before the resize; and one addition, clipping handled
// at both ends in the resize (a working pixel reached by pixels at 0 takes the
// weighted median of its footprint; pixels at a plane's top value are left
// out), with a working pixel left mostly unusable passed through the
// original's fitting-weight path; and an optional origin that places a plane
// smaller than the camera back at its camera position, the pixels it does not
// cover left out the same way. No pipeline caller passes an origin: Image processing
// aligns after the flat-field, so every plane it hands over is the camera's
// size.
// Those portions remain available under the MIT License:
//
// Copyright 2022 BaSiCPy developing collaboration group
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.
//////////////////////////////////////////////////////////////////////////////
//
// ESTIMATES THE ILLUMINATION SHAPE S OF ONE CHANNEL FROM MANY FIELDS. The model
// is measured = baseline(field) x S(pixel), on pixels the dark level has
// already been taken off. S is the low-rank part, the cells the sparse part; S
// is kept smooth by soft-thresholding its 2D DCT.
//
// THE STEPS: shrinkPlane takes each field, one plane per field, down to the
// working size (128 x 128) exactly as PyTorch does; fit finds S there;
// growPlane enlarges S back to the image size. estimate does all three, and
// leaves clipped pixels out (see shrinkPlane) unless told not to.
//
// USED BY SETUP AND IMAGE PROCESSING through "Flat-field run.js" (Setup's
// flat-field step fits, both Image processing macros correct; see the guidelines, "The dark reference and flat-field
// correction"). Each plane's correction is the compiled Shared scripts/Flat field.groovy;
// applyPlane here is its reference. It
// was checked against BaSiCPy's own output on the Hyper7 reference before it
// was wired in.
//
// LOADED, NEVER RUN: evaluated on its own it defines FlatFieldBaSiC and does
// nothing else. WRITTEN TO THE INTERSECTION OF RHINO AND NASHORN: var only,
// Packages.* rather than Java.type, pure ASCII. Every hot loop is inside a
// function, on local variables and Float64Arrays (see zeros): Rhino reaches a
// Java array through a reflective wrapper, Nashorn slows on large plain arrays
// and on globals. Java arrays are touched only where pixels enter and leave.
//////////////////////////////////////////////////////////////////////////////

var FlatFieldBaSiC = {};

// BaSiCPy's defaults, as of the pinned release. Only these are used here.
FlatFieldBaSiC.DEFAULTS = {
	workingSize: 128,
	epsilon: 0.1,               // weight regularization
	maxIterations: 500,         // inner loop, per reweighting round
	maxReweightIterations: 10,
	optimizationTol: 1e-3,      // inner loop stops when |residual| / |images| falls to this
	reweightingTol: 1e-2,       // reweighting stops when S changes by this fraction
	rho: 1.5,                   // mu grows by this factor per iteration
	muCoef: 12.5,               // starting mu = muCoef / largest singular value
	maxMuCoef: 1e7              // mu stops at its start times this
};

// A zeroed array of n doubles. Float64Array, not a plain array: at the size of a
// set of fields (42 x 128 x 128) plain arrays ran 15 to 20 times slower on
// Nashorn, and Java double[] 5 times slower on Rhino; this is fast on both.
FlatFieldBaSiC.zeros = function (n) {
	return new Float64Array(n);
};

// ---- the resize ------------------------------------------------------------

/* PyTorch's antialiased bilinear resize, F.interpolate(mode="bilinear",
 * align_corners=True, antialias=True), one axis: what BaSiCPy uses to bring
 * every field down to the working size. A triangle filter widened by the scale,
 * centred at scale * (i + 0.5) with scale = (in - 1) / (out - 1), each output's
 * weights summing to 1. Matched against PyTorch's own weights, recovered by
 * resizing single-pixel images, to 3e-6 (PyTorch places the centres in single
 * precision). Returns, per output index, the first input index and its weights.
 */
FlatFieldBaSiC.shrinkWeights = function (nIn, nOut) {
	var scale = (nOut > 1) ? (nIn - 1) / (nOut - 1) : 0;
	var support = (scale >= 1) ? scale : 1;
	var invScale = (scale >= 1) ? 1 / scale : 1;
	var first = [], weights = [];
	for (var i = 0; i < nOut; i++) {
		var center = scale * (i + 0.5);
		var lo = Math.max(Math.floor(center - support + 0.5), 0);
		var hi = Math.min(Math.floor(center + support + 0.5), nIn);
		var w = [], total = 0;
		for (var j = lo; j < hi; j++) {
			var x = Math.abs((j - center + 0.5) * invScale);
			var v = (x < 1) ? 1 - x : 0;
			w.push(v);
			total += v;
		}
		if (total !== 0) for (var t = 0; t < w.length; t++) w[t] = w[t] / total;
		first.push(lo);
		weights.push(w);
	}
	return { first: first, weights: weights };
};

/* One plane of an ImageProcessor, the dark level taken off, down to size x
 * size, written into out from offset. wx and wy are shrinkWeights for the
 * plane's width and height; pass them in, they are the same for every field.
 *
 * dark is the zero level: one number, or the dark reference per pixel as a
 * Float64Array the size of the plane (darkPixels makes one). Measured
 * on the Hyper7 camera: the dark is not flat (its centre sits 0.36
 * grey levels above its corners) and carries a fixed pixel pattern, so a single
 * number leaves a shape the fit takes for illumination.
 *
 * valid, when given, turns on FluoroMAP's one addition to BaSiCPy: clipping is
 * handled at both ends. Clipping is judged on the raw value, before the dark
 * comes off: a pixel at 0 is clipped low, a pixel at the plane's top value
 * (the rule the field background uses) clipped high. Per working pixel:
 *   - its footprint holds a pixel clipped low: the weighted median of every
 *     pixel in it (the same triangle weights; high ones sort to the top);
 *   - otherwise: the weighted mean leaving high-clipped pixels out;
 *   - otherwise (nothing clipped): BaSiCPy's weighted mean exactly.
 * valid receives the share of its weight clipped at neither end; fit marks a
 * working pixel at half or less. scratch, when given, holds buffers reused
 * from field to field (estimate passes one). Without valid this is BaSiCPy's
 * resize exactly. Returns the counts clipped, the number of working pixels at
 * least half clipped low, and how many took the median.
 *
 * Why the two ends differ (measured with Hyper7 clipped synthetically,
 * against the unclipped fit): zeros are the low half of the background's
 * noise, so leaving them out reads the background brighter and was the worst
 * rule (largest error in S 0.079 at 13% zeros, against 0.034 keeping them and
 * 0.007 with the median); saturated pixels sit in cells, and leaving them out
 * was best (0.020 at 2%, against 0.031 keeping them). Once about 1% of working
 * pixels are half zeros, nothing recovers the background.
 *
 * origin, when given, places a smaller plane on the camera: { x, y, width,
 * height }, the camera's size and where the plane's pixel (0, 0) sat on it. A
 * plane shifted by whole pixels and trimmed has its pixel (i, j) at camera
 * pixel (i + x, j + y), with x and y different from image to image. The
 * flat-field belongs to the camera, so each plane is put back where its pixels
 * came from, the dark read at the same place, and the camera pixels the plane
 * does not cover left out like a clipped pixel (needs valid). Without this a
 * shifted image would put a different part of the illumination under the same
 * working pixel. No pipeline caller passes one; see the head of this file.
 */
FlatFieldBaSiC.shrinkPlane = function (ip, dark, wx, wy, out, offset, valid, scratch, origin) {
	var placed = (origin !== undefined && origin !== null);
	var w = placed ? origin.width : ip.getWidth(), h = placed ? origin.height : ip.getHeight();
	var px = ip.getPixels();
	var depth = ip.getBitDepth();
	var nx = wx.first.length;
	var exclude = (valid !== undefined && valid !== null);
	var perPixel = (typeof dark !== "number");
	// the top value from ImageJ's own statistics, at Java speed
	var top = exclude ? Packages.ij.process.ImageStatistics.getStatistics(ip, Packages.ij.measure.Measurements.MIN_MAX, null).max : NaN;
	/* Small helpers, each doing one thing on one kind of input. Measured on
	 * Nashorn, 42 Hyper7 fields: as one long function the shrink
	 * took 25.9 s with a per-pixel dark and 79.8 s with clipped pixels left out;
	 * split into helpers, 20.4 s and 34.9 s, with identical output. One long
	 * function also slowed for good once it had seen both a number and an array
	 * for the dark (29.6 s fresh, 70.3 s after).
	 */
	if (!scratch) scratch = {};
	var raw = new Float64Array(w), row = new Float64Array(w);
	var rows = new Float64Array(h * nx);
	var y;
	if (!exclude) {
		for (y = 0; y < h; y++) {
			FlatFieldBaSiC.readRow(px, depth, y * w, w, raw);
			if (perPixel) FlatFieldBaSiC.subtractRow(raw, dark, y * w, w, row);
			else FlatFieldBaSiC.subtractLevel(raw, dark, w, row);
			FlatFieldBaSiC.taps(row, wx, rows, y * nx);
		}
		FlatFieldBaSiC.columns(rows, wy, nx, out, offset);
		return { atZero: 0, atTop: 0, top: top, lowHalf: 0, medians: 0 };
	}
	if (!scratch.plane || scratch.plane.length != w * h) scratch.plane = new Float64Array(w * h);
	var plane = scratch.plane;
	var wsum = FlatFieldBaSiC.weightSums(wx);
	var counts = [0, 0];
	var dens = new Float64Array(h * nx), zws = new Float64Array(h * nx);
	var lowF = new Float64Array(w), keep = new Float64Array(w);
	var here = placed ? new Float64Array(w) : null;
	for (y = 0; y < h; y++) {
		if (placed) FlatFieldBaSiC.readPlaced(px, depth, y - origin.y, ip.getWidth(), ip.getHeight(), origin.x, w, raw, here);
		else FlatFieldBaSiC.readRow(px, depth, y * w, w, raw);
		if (perPixel) FlatFieldBaSiC.subtractRow(raw, dark, y * w, w, row);
		else FlatFieldBaSiC.subtractLevel(raw, dark, w, row);
		var clipped;
		if (placed) {
			FlatFieldBaSiC.copyPlaced(row, here, plane, y * w);
			clipped = FlatFieldBaSiC.flagRowPlaced(raw, here, top, w, lowF, keep, counts, row);
		} else {
			FlatFieldBaSiC.copyInto(row, plane, y * w);
			clipped = FlatFieldBaSiC.flagRow(raw, top, w, lowF, keep, counts);
		}
		if (clipped > 0) FlatFieldBaSiC.tapsClipped(row, lowF, keep, wx, rows, dens, zws, y * nx);
		else {
			FlatFieldBaSiC.taps(row, wx, rows, y * nx);
			FlatFieldBaSiC.copyInto(wsum, dens, y * nx);
		}
	}
	var res = FlatFieldBaSiC.columnsClipped(rows, dens, zws, wy, nx, out, valid, offset, plane, w, wx, scratch);
	return { atZero: counts[0], atTop: counts[1], top: top, lowHalf: res[0], medians: res[1] };
};

// one row of Java pixels into a plain double array, unsigned
FlatFieldBaSiC.readRow = function (px, depth, base, w, raw) {
	var x;
	if (depth == 16) { for (x = 0; x < w; x++) raw[x] = px[base + x] & 0xffff; }
	else if (depth == 8) { for (x = 0; x < w; x++) raw[x] = px[base + x] & 0xff; }
	else { for (x = 0; x < w; x++) raw[x] = px[base + x]; }
};

FlatFieldBaSiC.subtractRow = function (raw, dark, base, w, row) {
	for (var x = 0; x < w; x++) row[x] = raw[x] - dark[base + x];
};

FlatFieldBaSiC.subtractLevel = function (raw, level, w, row) {
	for (var x = 0; x < w; x++) row[x] = raw[x] - level;
};

/* lowF[x] = 1 for a raw pixel at 0; keep[x] = 0 for a raw pixel at the top
 * value, else 1. Returns how many were clipped at either end.
 */
FlatFieldBaSiC.flagRow = function (raw, top, w, lowF, keep, counts) {
	var n = 0;
	for (var x = 0; x < w; x++) {
		var r = raw[x];
		if (r === 0) { lowF[x] = 1; keep[x] = 1; counts[0]++; n++; }
		else if (r === top) { lowF[x] = 0; keep[x] = 0; counts[1]++; n++; }
		else { lowF[x] = 0; keep[x] = 1; }
	}
	return n;
};

/* One camera row from a plane placed at (x0, iy) on it: raw holds the plane's
 * pixels where it covers the row and -1 elsewhere, here 1 and 0.
 */
FlatFieldBaSiC.readPlaced = function (px, depth, iy, iw, ih, x0, w, raw, here) {
	var x;
	for (x = 0; x < w; x++) { raw[x] = -1; here[x] = 0; }
	if (iy < 0 || iy >= ih) return;
	var base = iy * iw, mask = (depth == 16) ? 0xffff : ((depth == 8) ? 0xff : 0);
	for (x = 0; x < iw; x++) {
		raw[x0 + x] = (mask !== 0) ? (px[base + x] & mask) : px[base + x];
		here[x0 + x] = 1;
	}
};

// the row into the full plane, NaN where the plane does not cover it
FlatFieldBaSiC.copyPlaced = function (row, here, plane, at) {
	for (var x = 0; x < row.length; x++) plane[at + x] = (here[x] === 1) ? row[x] : NaN;
};

/* flagRow for a placed plane: a camera pixel it does not cover is left out
 * like a high-clipped one, and its value zeroed so the weighted sums stay
 * finite; it is not counted as clipped.
 */
FlatFieldBaSiC.flagRowPlaced = function (raw, here, top, w, lowF, keep, counts, row) {
	var n = 0;
	for (var x = 0; x < w; x++) {
		if (here[x] === 0) { lowF[x] = 0; keep[x] = 0; row[x] = 0; n++; continue; }
		var r = raw[x];
		if (r === 0) { lowF[x] = 1; keep[x] = 1; counts[0]++; n++; }
		else if (r === top) { lowF[x] = 0; keep[x] = 0; counts[1]++; n++; }
		else { lowF[x] = 0; keep[x] = 1; }
	}
	return n;
};

/* The share of each working pixel's weight that a plane placed at origin
 * covers: the triangle weights are separable, so it is the product of the two
 * axes' covered shares. size x size, row after row.
 */
FlatFieldBaSiC.coverage = function (wx, wy, origin, iw, ih) {
	var cx = FlatFieldBaSiC.coveredShare(wx, origin.x, iw), cy = FlatFieldBaSiC.coveredShare(wy, origin.y, ih);
	var nx = cx.length, ny = cy.length, out = new Float64Array(nx * ny);
	for (var j = 0; j < ny; j++) for (var i = 0; i < nx; i++) out[j * nx + i] = cy[j] * cx[i];
	return out;
};

FlatFieldBaSiC.coveredShare = function (wa, lo, len) {
	var n = wa.first.length, out = new Float64Array(n);
	for (var i = 0; i < n; i++) {
		var f = wa.first[i], ww = wa.weights[i], a = 0, t2 = 0;
		for (var t = 0; t < ww.length; t++) {
			t2 += ww[t];
			if (f + t >= lo && f + t < lo + len) a += ww[t];
		}
		out[i] = (t2 > 0) ? a / t2 : 0;
	}
	return out;
};

// each output's total weight, summed in the order tapsClipped sums it
FlatFieldBaSiC.weightSums = function (wx) {
	var nx = wx.first.length, s = new Float64Array(nx);
	for (var i = 0; i < nx; i++) { var ww = wx.weights[i]; for (var t = 0; t < ww.length; t++) s[i] += ww[t]; }
	return s;
};

FlatFieldBaSiC.copyInto = function (src, dst, at) {
	for (var i = 0; i < src.length; i++) dst[at + i] = src[i];
};

// along a row: the weighted sum per output
FlatFieldBaSiC.taps = function (row, wx, rows, at) {
	var nx = wx.first.length;
	for (var i = 0; i < nx; i++) {
		var lo = wx.first[i], ww = wx.weights[i], a = 0;
		for (var t = 0; t < ww.length; t++) a += ww[t] * row[lo + t];
		rows[at + i] = a;
	}
};

/* along a row holding clipped pixels: the weighted sum and weight of the pixels
 * not clipped high, and the weight of the pixels clipped low
 */
FlatFieldBaSiC.tapsClipped = function (row, lowF, keep, wx, rows, dens, zws, at) {
	var nx = wx.first.length;
	for (var i = 0; i < nx; i++) {
		var lo = wx.first[i], ww = wx.weights[i], a = 0, aw = 0, z = 0;
		for (var t = 0; t < ww.length; t++) {
			var wt = ww[t] * keep[lo + t];
			a += wt * row[lo + t];
			aw += wt;
			z += ww[t] * lowF[lo + t];
		}
		rows[at + i] = a;
		dens[at + i] = aw;
		zws[at + i] = z;
	}
};

// down the columns, a whole output row at a time so every read is in order
FlatFieldBaSiC.columns = function (rows, wy, nx, out, offset) {
	var ny = wy.first.length, acc = new Float64Array(nx), c;
	for (var j = 0; j < ny; j++) {
		var lo = wy.first[j], wv = wy.weights[j];
		for (c = 0; c < nx; c++) acc[c] = 0;
		for (var s = 0; s < wv.length; s++) {
			var ws = wv[s], rb = (lo + s) * nx;
			for (c = 0; c < nx; c++) acc[c] += ws * rows[rb + c];
		}
		for (c = 0; c < nx; c++) out[offset + j * nx + c] = acc[c];
	}
};

/* down the columns with clipping: per working pixel, the median where low
 * clipping reached it, else the mean of what is not clipped high. Returns
 * [working pixels at least half clipped low, working pixels given the median].
 */
FlatFieldBaSiC.columnsClipped = function (rows, dens, zws, wy, nx, out, valid, offset, plane, w, wx, scratch) {
	var ny = wy.first.length, acc = new Float64Array(nx), accD = new Float64Array(nx), accZ = new Float64Array(nx), c;
	var lowHalf = 0, medians = 0;
	var most = FlatFieldBaSiC.longest(wx) * FlatFieldBaSiC.longest(wy);
	if (!scratch.vals || scratch.vals.length < most) { scratch.vals = new Float64Array(most); scratch.wts = new Float64Array(most); }
	var vals = scratch.vals, wts = scratch.wts;
	for (var j = 0; j < ny; j++) {
		var lo = wy.first[j], wv = wy.weights[j];
		for (c = 0; c < nx; c++) { acc[c] = 0; accD[c] = 0; accZ[c] = 0; }
		for (var s = 0; s < wv.length; s++) {
			var ws = wv[s], rb = (lo + s) * nx;
			for (c = 0; c < nx; c++) { acc[c] += ws * rows[rb + c]; accD[c] += ws * dens[rb + c]; accZ[c] += ws * zws[rb + c]; }
		}
		for (c = 0; c < nx; c++) {
			var o = offset + j * nx + c;
			if (accZ[c] > 0) {
				var n = FlatFieldBaSiC.gatherFootprint(plane, w, wx.first[c], wx.weights[c], wy.first[j], wy.weights[j], vals, wts);
				out[o] = FlatFieldBaSiC.weightedMedian(vals, wts, n);
				medians++;
				if (accZ[c] >= 0.5) lowHalf++;
			} else {
				out[o] = (accD[c] > 0) ? acc[c] / accD[c] : 0;
			}
			valid[o] = accD[c] - accZ[c];
		}
	}
	return [lowHalf, medians];
};

// the longest list of weights any output of a shrink axis uses
FlatFieldBaSiC.longest = function (wa) {
	var m = 0;
	for (var i = 0; i < wa.weights.length; i++) if (wa.weights[i].length > m) m = wa.weights[i].length;
	return m;
};

/* A working pixel's footprint from the full plane into vals, its weights (the
 * product of the two axes' triangle weights) into wts; returns how many.
 */
FlatFieldBaSiC.gatherFootprint = function (plane, w, cx, wwx, cy, wwy, vals, wts) {
	var k = 0, nxw = wwx.length;
	for (var s = 0; s < wwy.length; s++) {
		var rb = (cy + s) * w + cx, wy0 = wwy[s];
		for (var t = 0; t < nxw; t++) {
			var v = plane[rb + t];
			// NaN: a camera pixel a placed plane does not cover
			if (v === v) { vals[k] = v; wts[k] = wy0 * wwx[t]; k++; }
		}
	}
	return k;
};

/* The weighted median of v[0..n) with weights w: the smallest value whose
 * cumulative weight, in ascending order, reaches half the total. Quickselect
 * with a three-way partition, so expected time is linear in n. Reorders v and w.
 */
FlatFieldBaSiC.weightedMedian = function (v, w, n) {
	var total = 0, i, tv, tw;
	for (i = 0; i < n; i++) total += w[i];
	var target = 0.5 * total, lo = 0, hi = n - 1;
	while (lo < hi) {
		var a = v[lo], b = v[(lo + hi) >> 1], c = v[hi];
		var pivot = (a < b) ? ((b < c) ? b : ((a < c) ? c : a)) : ((a < c) ? a : ((b < c) ? c : b));
		// three-way partition, summing each side's weight as it goes
		var lt = lo, gt = hi, k = lo, wl = 0, wg = 0, wAll = 0;
		while (k <= gt) {
			var x = v[k], wk = w[k];
			wAll += wk;
			if (x < pivot) {
				v[k] = v[lt]; v[lt] = x; w[k] = w[lt]; w[lt] = wk;
				wl += wk; lt++; k++;
			} else if (x > pivot) {
				v[k] = v[gt]; v[gt] = x; w[k] = w[gt]; w[gt] = wk;
				wg += wk; gt--;
			} else k++;
		}
		var we = wAll - wl - wg;
		if (target <= wl) hi = lt - 1;
		else if (target <= wl + we) return pivot;
		else { target -= wl + we; lo = gt + 1; }
	}
	return v[lo];
};

/* S at size x size back up to the image, as BaSiCPy does it: plain bilinear,
 * align_corners=True, no antialiasing. Returns a FloatProcessor.
 */
FlatFieldBaSiC.growPlane = function (small, size, width, height) {
	var fp = new Packages.ij.process.FloatProcessor(width, height);
	var px = fp.getPixels();
	var sx = (width > 1) ? (size - 1) / (width - 1) : 0;
	var sy = (height > 1) ? (size - 1) / (height - 1) : 0;
	var x0 = [], x1 = [], fx = [];
	for (var x = 0; x < width; x++) {
		var src = x * sx, i0 = Math.floor(src);
		if (i0 > size - 1) i0 = size - 1;
		x0[x] = i0; x1[x] = (i0 < size - 1) ? i0 + 1 : i0; fx[x] = src - i0;
	}
	for (var y = 0; y < height; y++) {
		var srcy = y * sy, j0 = Math.floor(srcy);
		if (j0 > size - 1) j0 = size - 1;
		var j1 = (j0 < size - 1) ? j0 + 1 : j0, fy = srcy - j0;
		var r0 = j0 * size, r1 = j1 * size, base = y * width;
		for (var x3 = 0; x3 < width; x3++) {
			var a = small[r0 + x0[x3]] * (1 - fx[x3]) + small[r0 + x1[x3]] * fx[x3];
			var b = small[r1 + x0[x3]] * (1 - fx[x3]) + small[r1 + x1[x3]] * fx[x3];
			px[base + x3] = a * (1 - fy) + b * fy;
		}
	}
	return fp;
};

// ---- the dark reference ----------------------------------------------------

/* A dark reference ImageProcessor as a Float64Array, read once: the shrink
 * reads it for every field, and Rhino reaches Java arrays slowly.
 */
FlatFieldBaSiC.darkPixels = function (ip) {
	var n = ip.getWidth() * ip.getHeight();
	var px = ip.convertToFloatProcessor().getPixels();
	var d = new Float64Array(n);
	for (var i = 0; i < n; i++) d[i] = px[i];
	return d;
};

/* The dark reference: the mean of every plane of every stack in stacks (an
 * array of ImageStacks, all the same size). The caller decides what is pooled.
 * By default that is one channel's planes (across files, time points, z):
 * channels acquired simultaneously can come from different cameras, or from
 * different regions of one sensor through an image splitter, and then each has
 * its own dark. Channels share one dark only when they share a camera and its
 * whole sensor, as on the Hyper7 microscope (its three channels' darks agreed
 * within 0.006 grey levels). Returns the mean as a FloatProcessor, and what the
 * checks need: frames, mean level, read noise (the mean per-pixel standard
 * deviation across frames, when there are two or more), and the share of raw
 * pixels at 0.
 */
FlatFieldBaSiC.darkReference = function (stacks) {
	var acc = FlatFieldBaSiC.darkBegin(stacks[0].getWidth(), stacks[0].getHeight());
	for (var s = 0; s < stacks.length; s++) {
		var st = stacks[s];
		for (var k = 1; k <= st.getSize(); k++) if (FlatFieldBaSiC.darkAdd(acc, st.getProcessor(k)) !== "") return null;
	}
	return FlatFieldBaSiC.darkFinish(acc);
};

/* The same, a frame at a time, so a dark set never has to sit in memory:
 * darkBegin(width, height), darkAdd(acc, ip) per frame ("" or why it was
 * refused), darkFinish(acc). darkReference is these three.
 */
FlatFieldBaSiC.darkBegin = function (w, h) {
	return { w: w, h: h, sum: new Float64Array(w * h), sq: new Float64Array(w * h), frames: 0, zeros: 0 };
};

FlatFieldBaSiC.darkAdd = function (acc, ip) {
	if (ip.getWidth() != acc.w || ip.getHeight() != acc.h)
		return "an image of " + ip.getWidth() + " x " + ip.getHeight() + " pixels cannot be combined with dark images of " + acc.w + " x " + acc.h;
	var n = acc.w * acc.h, px = ip.getPixels(), depth = ip.getBitDepth();
	var mask = (depth == 16) ? 0xffff : ((depth == 8) ? 0xff : 0);
	acc.zeros += FlatFieldBaSiC.darkSums(px, mask, acc.sum, acc.sq, n);
	acc.frames++;
	return "";
};

// one frame into the running sums; returns how many of its pixels were 0
FlatFieldBaSiC.darkSums = function (px, mask, sum, sq, n) {
	var zeros = 0, v;
	for (var i = 0; i < n; i++) {
		v = (mask !== 0) ? (px[i] & mask) : px[i];
		if (v === 0) zeros++;
		sum[i] += v;
		sq[i] += v * v;
	}
	return zeros;
};

FlatFieldBaSiC.darkFinish = function (acc) {
	var w = acc.w, h = acc.h, n = w * h, frames = acc.frames, sum = acc.sum, sq = acc.sq, i;
	var fp = new Packages.ij.process.FloatProcessor(w, h);
	var out = fp.getPixels();
	var total = 0, noise = 0;
	for (i = 0; i < n; i++) {
		var m = sum[i] / frames;
		out[i] = m;
		total += m;
		if (frames > 1) noise += Math.sqrt(Math.max(0, (sq[i] - frames * m * m) / (frames - 1)));
	}
	return {
		dark: fp, frames: frames, mean: total / n,
		readNoise: (frames > 1) ? noise / n : NaN,
		zeroShare: acc.zeros / (n * frames)
	};
};

// ---- the 2D DCT ------------------------------------------------------------

/* The orthonormal DCT-II matrix, n x n, row k = frequency: what torch_dct's
 * dct_2d(norm="ortho") computes. dct2(X) = C X C', idct2(Y) = C' Y C.
 */
FlatFieldBaSiC.dctMatrix = function (n) {
	var c = new Float64Array(n * n);
	for (var k = 0; k < n; k++) {
		var scale = (k === 0) ? Math.sqrt(1 / n) : Math.sqrt(2 / n);
		for (var i = 0; i < n; i++) c[k * n + i] = scale * Math.cos(Math.PI * (2 * i + 1) * k / (2 * n));
	}
	return c;
};

// out = C X C'  (t is scratch, n x n)
FlatFieldBaSiC.dct2 = function (x, out, c, t, n) {
	var i, j, k, a, row;
	for (i = 0; i < n * n; i++) t[i] = 0;
	for (i = 0; i < n; i++) {
		row = i * n;
		for (k = 0; k < n; k++) {
			a = c[row + k];
			if (a === 0) continue;
			var xr = k * n;
			for (j = 0; j < n; j++) t[row + j] += a * x[xr + j];
		}
	}
	for (i = 0; i < n; i++) {
		row = i * n;
		for (j = 0; j < n; j++) {
			var cr = j * n, acc = 0;
			for (k = 0; k < n; k++) acc += t[row + k] * c[cr + k];
			out[row + j] = acc;
		}
	}
};

// out = C' Y C  (t is scratch, n x n)
FlatFieldBaSiC.idct2 = function (y, out, c, t, n) {
	var i, j, k, a, cr;
	for (i = 0; i < n * n; i++) t[i] = 0;
	for (k = 0; k < n; k++) {
		cr = k * n;
		var yr = k * n;
		for (i = 0; i < n; i++) {
			a = c[cr + i];
			var tr = i * n;
			for (j = 0; j < n; j++) t[tr + j] += a * y[yr + j];
		}
	}
	for (i = 0; i < n * n; i++) out[i] = 0;
	for (i = 0; i < n; i++) {
		var row = i * n;
		for (k = 0; k < n; k++) {
			a = t[row + k];
			cr = k * n;
			for (j = 0; j < n; j++) out[row + j] += a * c[cr + j];
		}
	}
};

// ---- the fit ---------------------------------------------------------------

/* The largest singular value of the fields as an N x M matrix (BaSiCPy takes
 * it from an SVD). Here: the largest eigenvalue of the N x N Gram matrix, by
 * power iteration, square-rooted. The fields are positive, so the leading
 * eigenvector is positive and the iteration starts on its side.
 */
FlatFieldBaSiC.spectralNorm = function (im, nImg, m) {
	var g = [], i, j, p;
	for (i = 0; i < nImg; i++) {
		for (j = i; j < nImg; j++) {
			var acc = 0, oi = i * m, oj = j * m;
			for (p = 0; p < m; p++) acc += im[oi + p] * im[oj + p];
			g[i * nImg + j] = acc;
			g[j * nImg + i] = acc;
		}
	}
	var v = [], w = [], lambda = 0, last = -1;
	for (i = 0; i < nImg; i++) v[i] = 1 / Math.sqrt(nImg);
	for (var it = 0; it < 10000; it++) {
		var norm = 0;
		for (i = 0; i < nImg; i++) {
			var s = 0;
			for (j = 0; j < nImg; j++) s += g[i * nImg + j] * v[j];
			w[i] = s;
			norm += s * s;
		}
		norm = Math.sqrt(norm);
		for (i = 0; i < nImg; i++) v[i] = w[i] / norm;
		lambda = norm;
		if (Math.abs(lambda - last) <= 1e-15 * lambda) break;
		last = lambda;
	}
	return Math.sqrt(lambda);
};

/* BaSiCPy's ApproximateFit._step, flat-field only (D_R is zero throughout and
 * drops out). One pass of the inner loop; returns the residual norm ratio.
 * st carries every array; mu is updated on it.
 */
FlatFieldBaSiC.step = function (st) {
	var nImg = st.nImg, m = st.m, n = st.n;
	var im = st.im, ir = st.ir, yv = st.y, wt = st.w, b = st.b;
	var s = st.s, sHat = st.sHat, temp = st.temp, tHat = st.tHat;
	var mu = st.mu, f, p, o, v, thr, ib;

	// S from its DCT coefficients; the mean over fields of what S x B leaves
	FlatFieldBaSiC.idct2(sHat, s, st.c, st.t, n);
	for (p = 0; p < m; p++) temp[p] = 0;
	for (f = 0; f < nImg; f++) {
		o = f * m;
		var bf = b[f];
		for (p = 0; p < m; p++) temp[p] += im[o + p] - ir[o + p] - s[p] * bf + yv[o + p] / mu;
	}
	for (p = 0; p < m; p++) temp[p] = temp[p] / nImg;

	// S's coefficients take that step, then the smoothness threshold
	FlatFieldBaSiC.dct2(temp, tHat, st.c, st.t, n);
	thr = st.smoothness / mu;
	for (p = 0; p < m; p++) {
		v = sHat[p] + tHat[p];
		var av = Math.abs(v) - thr;
		sHat[p] = (av > 0) ? ((v > 0) ? av : -av) : 0;
	}
	FlatFieldBaSiC.idct2(sHat, s, st.c, st.t, n);

	// the sparse residual (the cells), each pixel thresholded by its own weight
	for (f = 0; f < nImg; f++) {
		o = f * m;
		var bf2 = b[f];
		for (p = 0; p < m; p++) {
			ib = s[p] * bf2;
			v = ir[o + p] + (im[o + p] - ib - ir[o + p] + yv[o + p] / mu);
			thr = wt[o + p] / mu;
			var av2 = Math.abs(v) - thr;
			ir[o + p] = (av2 > 0) ? ((v > 0) ? av2 : -av2) : 0;
		}
	}

	// each field's baseline: its mean once the residual is out, over the mean of all
	var sums = [], total = 0;
	for (f = 0; f < nImg; f++) {
		o = f * m;
		var acc = 0;
		for (p = 0; p < m; p++) acc += im[o + p] - ir[o + p];
		sums[f] = acc;
		total += acc;
	}
	var meanR = total / (nImg * m);
	for (f = 0; f < nImg; f++) {
		var bv = (sums[f] / m) / meanR;
		b[f] = (bv > 0) ? bv : 0;
	}

	// the dual variable, and the residual the loop stops on
	var ss = 0;
	for (f = 0; f < nImg; f++) {
		o = f * m;
		var bf3 = b[f];
		for (p = 0; p < m; p++) {
			var fr = im[o + p] - s[p] * bf3 - ir[o + p];
			yv[o + p] += mu * fr;
			ss += fr * fr;
		}
	}
	st.mu = Math.min(mu * st.rho, st.maxMu);
	return Math.sqrt(ss) / st.imageNorm;
};

/* BaSiCPy's ApproximateFit.calc_weights: each pixel's weight falls with how far
 * the residual takes it from its field's baseline, normalised to mean 1. A
 * working pixel marked unusable (st.ws 0) has its weight cut by epsilon, as
 * BaSiCPy does for a pixel its fitting_weight sets to 0.
 */
FlatFieldBaSiC.weights = function (st) {
	var nImg = st.nImg, m = st.m, ir = st.ir, w = st.w, s = st.s, b = st.b;
	var meanS = 0, f, p, o;
	for (p = 0; p < m; p++) meanS += s[p];
	meanS = meanS / m;
	var total = 0;
	for (f = 0; f < nImg; f++) {
		o = f * m;
		var level = b[f] * meanS + 1e-6;
		for (p = 0; p < m; p++) {
			var v = 1 / (Math.abs(ir[o + p] / level) + st.epsilon);
			if (st.ws !== null && st.ws[o + p] === 0) v = v * st.epsilon;
			w[o + p] = v;
			total += v;
		}
	}
	var k = (nImg * m) / total;
	for (p = 0; p < nImg * m; p++) w[p] = w[p] * k;
};

/* The fit. im: nImg fields at size x size, row after row, dark already off.
 * opts: any of DEFAULTS to override, and optionally valid (what shrinkPlane
 * wrote) with minValid: a working pixel whose usable share is minValid or less
 * is marked unusable and goes through BaSiCPy's fitting_weight path (weight
 * epsilon, left out of each field's starting baseline); and progress, a
 * function told (round, iteration) after every inner iteration, for a progress
 * readout. Returns S (mean 1) at size x size, each field's baseline, and
 * everything the comparison with BaSiCPy needs.
 */
FlatFieldBaSiC.fit = function (im, nImg, size, opts) {
	var o = {}, key;
	for (key in FlatFieldBaSiC.DEFAULTS) o[key] = FlatFieldBaSiC.DEFAULTS[key];
	if (opts) for (key in opts) o[key] = opts[key];
	var n = size, m = n * n, all = nImg * m, f, p, i;
	var c = FlatFieldBaSiC.dctMatrix(n);
	var t = FlatFieldBaSiC.zeros(m);

	// the smoothness weight: the summed DCT magnitude of the mean field, mean 1
	var meanD = FlatFieldBaSiC.zeros(m), md = 0;
	for (f = 0; f < nImg; f++) for (p = 0; p < m; p++) meanD[p] += im[f * m + p];
	for (p = 0; p < m; p++) { meanD[p] = meanD[p] / nImg; md += meanD[p]; }
	md = md / m;
	for (p = 0; p < m; p++) meanD[p] = meanD[p] / md;
	var dMean = FlatFieldBaSiC.zeros(m), smooth = 0;
	FlatFieldBaSiC.dct2(meanD, dMean, c, t, n);
	for (p = 0; p < m; p++) smooth += Math.abs(dMean[p]);
	smooth = smooth / 400 * 0.5;

	var sigma = FlatFieldBaSiC.spectralNorm(im, nImg, m);
	var initMu = o.muCoef / sigma;
	var imageNorm = 0;
	for (i = 0; i < all; i++) imageNorm += im[i] * im[i];
	imageNorm = Math.sqrt(imageNorm);

	var st = {
		nImg: nImg, n: n, m: m, im: im, c: c, t: t,
		ir: null, y: null, w: FlatFieldBaSiC.zeros(all), b: [], s: FlatFieldBaSiC.zeros(m), sHat: FlatFieldBaSiC.zeros(m),
		temp: FlatFieldBaSiC.zeros(m), tHat: FlatFieldBaSiC.zeros(m),
		mu: initMu, rho: o.rho, maxMu: initMu * o.maxMuCoef,
		smoothness: smooth, imageNorm: imageNorm, epsilon: o.epsilon
	};
	// working pixels too clipped to use: BaSiCPy's fitting_weight == 0
	var ws = null, marked = 0;
	if (opts && opts.valid) {
		var minValid = (opts.minValid !== undefined) ? opts.minValid : 0.5;
		ws = new Float64Array(all);
		for (i = 0; i < all; i++) {
			ws[i] = (opts.valid[i] > minValid) ? 1 : 0;
			if (ws[i] === 0) marked++;
		}
		if (marked === 0) ws = null;
	}
	st.ws = ws;
	var wTotal = 0;
	for (i = 0; i < all; i++) { st.w[i] = (ws === null || ws[i] === 1) ? 1 : o.epsilon; wTotal += st.w[i]; }
	for (i = 0; i < all; i++) st.w[i] = st.w[i] * all / wTotal;

	// each field's starting baseline: its mean over the mean of all, usable pixels only
	var grand = 0, grandN = 0, fieldMean = [];
	for (f = 0; f < nImg; f++) {
		var a = 0, an = 0;
		for (p = 0; p < m; p++) {
			if (ws === null || ws[f * m + p] === 1) { a += im[f * m + p]; an++; }
		}
		fieldMean[f] = (an > 0) ? a / an : NaN;
		grand += a;
		grandN += an;
	}
	grand = grand / grandN;

	var iterations = [], innerConverged = [], residuals = [];
	var lastS = null, sNorm = null, meanS = 1, score = null, converged = true, round = 0, inner = true;
	var ones = FlatFieldBaSiC.zeros(m);
	for (p = 0; p < m; p++) ones[p] = 1;

	for (round = 0; round < o.maxReweightIterations; round++) {
		// every round starts from a flat S and the fields' own brightness
		FlatFieldBaSiC.dct2(ones, st.sHat, c, t, n);
		for (f = 0; f < nImg; f++) st.b[f] = isNaN(fieldMean[f]) ? 0 : fieldMean[f] / grand;
		st.ir = FlatFieldBaSiC.zeros(all);
		st.y = FlatFieldBaSiC.zeros(all);
		st.mu = initMu;
		var k = 0, ratio = Infinity;
		while (ratio > o.optimizationTol && k < o.maxIterations) {
			ratio = FlatFieldBaSiC.step(st);
			k++;
			// opts.progress, if given, is told the round and iteration; it changes nothing
			if (o.progress) o.progress(round, k);
		}
		inner = k < o.maxIterations;
		iterations.push(k);
		innerConverged.push(inner);
		residuals.push(ratio);

		// S x mean(B), then to mean 1: BaSiCPy's I_B.mean(dim=0) - D_R, and S / mean(S)
		var meanB = 0;
		for (f = 0; f < nImg; f++) meanB += st.b[f];
		meanB = meanB / nImg;
		sNorm = FlatFieldBaSiC.zeros(m);
		meanS = 0;
		for (p = 0; p < m; p++) { sNorm[p] = st.s[p] * meanB; meanS += sNorm[p]; }
		meanS = meanS / m;
		for (p = 0; p < m; p++) sNorm[p] = sNorm[p] / meanS;

		FlatFieldBaSiC.weights(st);

		if (lastS !== null) {
			var diff = 0, base = 0;
			for (p = 0; p < m; p++) { diff += Math.abs(sNorm[p] - lastS[p]); base += Math.abs(lastS[p]); }
			// BaSiCPy takes the larger of a flat-field and a "dark-field" score, both
			// computed from S (the second does not read the dark-field at all)
			var madFlat = diff / base;
			var madDark = (diff < 1e-7) ? 0 : diff / Math.max(base, 1e-6);
			score = Math.max(madFlat, madDark);
			if (score <= o.reweightingTol) break;
		}
		lastS = sNorm;
	}
	if (round >= o.maxReweightIterations) round = o.maxReweightIterations - 1;
	if (round == o.maxReweightIterations - 1 && !inner) converged = false;

	var baseline = [];
	for (f = 0; f < nImg; f++) baseline[f] = st.b[f] * meanS;
	return {
		flat: sNorm, baseline: baseline, size: n,
		smoothness: smooth, spectralNorm: sigma, initMu: initMu, imageNorm: imageNorm,
		rounds: iterations.length, iterations: iterations, innerConverged: innerConverged,
		residuals: residuals, reweightScore: score, converged: converged,
		// 1 where a working pixel was fitted, 0 where it was marked unusable; null if none was
		markedUnusable: marked, usable: ws
	};
};

/* Field by field, so a channel's fields never have to sit in memory together:
 *
 *   var acc = FlatFieldBaSiC.begin(width, height, dark, opts);
 *   FlatFieldBaSiC.add(acc, ip, condition);      // once per field, any order
 *   var r = FlatFieldBaSiC.finish(acc);          // the fit
 *
 * begin takes the plane size every field must have, the dark (one number, or
 * the dark reference as an ImageProcessor of that size) and the options (any
 * of DEFAULTS, plus excludeClipped: false to switch FluoroMAP's clipping rule
 * off); it returns null when the dark is not that size. add shrinks the field
 * at once and keeps only its working-size copy, about 256 KB a field at
 * 128 x 128; it returns "" or, for a plane of another size, the reason it was
 * refused. finish fits and returns fit's result with
 * input, valid, the clipping counts, conditions (one per field added, in
 * order), and the full-size flat-field as a FloatProcessor (flatFull).
 */
FlatFieldBaSiC.begin = function (width, height, dark, opts) {
	var size = (opts && opts.workingSize) ? opts.workingSize : FlatFieldBaSiC.DEFAULTS.workingSize;
	var dk = dark;
	if (typeof dark !== "number") {
		if (dark.getWidth() != width || dark.getHeight() != height) return null;
		dk = FlatFieldBaSiC.darkPixels(dark);
	}
	return {
		width: width, height: height, size: size, opts: opts || {},
		wx: FlatFieldBaSiC.shrinkWeights(width, size), wy: FlatFieldBaSiC.shrinkWeights(height, size),
		dark: dk,
		// clipping handled at both ends (see shrinkPlane) unless opts.excludeClipped is false
		exclude: !(opts && opts.excludeClipped === false),
		fields: [], valids: [], covers: [], conditions: [],
		atZero: 0, atTop: 0, lowHalf: 0, medians: 0, scratch: {}
	};
};

/* origin, optional, { x, y }: where the plane's pixel (0, 0) sat on the camera,
 * for a plane smaller than the camera (one shifted and trimmed; see
 * shrinkPlane). begin's width and height are then the camera's, and the plane
 * must lie inside it. Flat-field run.js passes none, so each of its fields must
 * be the camera's size.
 */
FlatFieldBaSiC.add = function (acc, ip, condition, origin) {
	var iw = ip.getWidth(), ih = ip.getHeight(), place = null;
	if (origin !== undefined && origin !== null) {
		if (!acc.exclude) return "a placed plane needs the clipping rule on";
		if (!(origin.x >= 0) || !(origin.y >= 0) || origin.x + iw > acc.width || origin.y + ih > acc.height)
			return "a " + iw + " x " + ih + " plane at (" + origin.x + ", " + origin.y + ") does not fit a " + acc.width + " x " + acc.height + " camera";
		// a plane covering the whole camera is placed nowhere
		if (iw != acc.width || ih != acc.height) place = { x: origin.x, y: origin.y, width: acc.width, height: acc.height };
	} else if (iw != acc.width || ih != acc.height)
		return "an image of " + iw + " x " + ih + " pixels cannot be combined with images of " + acc.width + " x " + acc.height;
	var m = acc.size * acc.size;
	var small = new Float64Array(m), valid = acc.exclude ? new Float64Array(m) : null;
	var counts = FlatFieldBaSiC.shrinkPlane(ip, acc.dark, acc.wx, acc.wy, small, 0, valid, acc.scratch, place);
	var cover = (place === null) ? null : FlatFieldBaSiC.coverage(acc.wx, acc.wy, place, iw, ih);
	/* A working pixel the plane only partly covers is still the mean of real
	 * camera pixels, centred a few pixels inward, so its usable share is judged
	 * against what is covered, as for any other: only clipping marks it. Marking
	 * every pixel covered by half or less (the first version) left about 20,000
	 * working pixels of 42 trimmed Hyper7 fields at weight epsilon, and the
	 * flat-field moved 1.3e-2 from the untrimmed fit, against 5e-3 for ignoring
	 * the shift altogether.
	 */
	if (cover !== null) for (var p = 0; p < m; p++) valid[p] = (cover[p] > 0) ? valid[p] / cover[p] : 0;
	acc.fields.push(small);
	acc.valids.push(valid);
	acc.covers.push(cover);
	acc.conditions.push((condition === undefined || condition === null) ? "" : String(condition));
	acc.atZero += counts.atZero;
	acc.atTop += counts.atTop;
	acc.lowHalf += counts.lowHalf;
	acc.medians += counts.medians;
	return "";
};

FlatFieldBaSiC.finish = function (acc) {
	var size = acc.size, m = size * size, nImg = acc.fields.length, f, p, key;
	acc.scratch = null;
	var im = new Float64Array(nImg * m), valid = acc.exclude ? new Float64Array(nImg * m) : null;
	for (f = 0; f < nImg; f++) {
		var src = acc.fields[f];
		for (p = 0; p < m; p++) im[f * m + p] = src[p];
		if (valid !== null) { var vs = acc.valids[f]; for (p = 0; p < m; p++) valid[f * m + p] = vs[p]; }
	}
	// how much of each working pixel the placed planes cover; null if none was placed
	var cover = null;
	for (f = 0; f < nImg; f++) {
		if (acc.covers[f] === null) continue;
		if (cover === null) { cover = new Float64Array(nImg * m); for (p = 0; p < nImg * m; p++) cover[p] = 1; }
		var cs = acc.covers[f];
		for (p = 0; p < m; p++) cover[f * m + p] = cs[p];
	}
	acc.fields = null; acc.valids = null; acc.covers = null;
	var fitOpts = {};
	for (key in acc.opts) fitOpts[key] = acc.opts[key];
	if (valid !== null) fitOpts.valid = valid;
	var r = FlatFieldBaSiC.fit(im, nImg, size, fitOpts);
	r.input = im;
	r.valid = valid;
	r.cover = cover;
	r.fields = nImg;
	r.width = acc.width;
	r.height = acc.height;
	r.conditions = acc.conditions;
	r.excludedAtZero = acc.atZero;
	r.excludedAtTop = acc.atTop;
	// the share of working pixels at least half clipped low: the background is
	// gone where this is high, and no rule recovers it (about 1% measured)
	r.lowHalfShare = acc.lowHalf / (nImg * m);
	r.mediansUsed = acc.medians;
	r.flatFull = FlatFieldBaSiC.growPlane(r.flat, size, acc.width, acc.height);
	return r;
};

/* One channel, start to end, from a stack holding one plane per field: begin,
 * add every plane, finish. dark is one number, or the dark reference as an
 * ImageProcessor; conditions, optional, one label per plane.
 */
FlatFieldBaSiC.estimate = function (stack, dark, opts, conditions) {
	var acc = FlatFieldBaSiC.begin(stack.getWidth(), stack.getHeight(), dark, opts);
	if (acc === null) return null;
	for (var f = 0; f < stack.getSize(); f++)
		FlatFieldBaSiC.add(acc, stack.getProcessor(f + 1), conditions ? conditions[f] : "");
	return FlatFieldBaSiC.finish(acc);
};

// ---- the confidence check ---------------------------------------------------

/* Whether this flat-field should be applied: FluoroMAP's own check, not
 * BaSiCPy's. One pass over what the fit already holds, no refits (refitting
 * on subsets is too slow).
 *
 * Each field gives its own rough estimate of the shading: its background (the
 * cells, more than FG_NOISE robust noise widths above the fit's background
 * model, masked out, and so is every working pixel the fit left out as
 * clipped), divided by its background median, smoothed with a
 * Gaussian of SMOOTH working pixels, scaled to mean 1, read as an edge loss.
 * Their spread across fields gives a 95% interval on the fit's own edge loss
 * (1.96 x sample SD / sqrt(fields)); grouped by condition, a one-way ANOVA asks
 * whether the conditions disagree. Measured against eight-group
 * jackknife refits: interval margins 0.5, 1.4 and 5.1 points on Hyper7 Blue,
 * Green and DeepRed against the jackknife's 0.35, 1.35 and 4.5; the condition
 * test separated Hyper7 (p 0.30 to 0.65) from a confocal set whose conditions
 * disagreed (p 1e-6 and 0.003).
 *
 * The thresholds are provisional, set on six channels from two datasets.
 */
FlatFieldBaSiC.QC = {
	fgNoise: 5,           // a working pixel this many robust noise widths above the background model is a cell
	smooth: 12,           // Gaussian sigma for each field's own estimate, working pixels
	marginRatio: 1 / 3,   // correct only if the 95% margin is at most this share of the edge loss
	conditionP: 0.01,     // conditions disagree below this p
	sMin: 0.6,            // a flat-field outside this range is not an illumination pattern
	sMax: 1.4,
	lowHalfMax: 0.01,     // working pixels at least half clipped low: the background is gone above this
	minFields: 10         // the BaSiC paper's working minimum
};

/* Edge loss of an n x n map, percent: 100 x (1 - corners / centre), each the
 * mean of a box a tenth of the side (12 px at 128), the centre box centred.
 */
FlatFieldBaSiC.edgeLoss = function (s, n) {
	var b = Math.floor(n / 10), c0 = Math.floor(n / 2) - Math.floor(b / 2);
	var centre = FlatFieldBaSiC.boxMean(s, n, c0, c0, b);
	var corners = (FlatFieldBaSiC.boxMean(s, n, 0, 0, b) + FlatFieldBaSiC.boxMean(s, n, 0, n - b, b)
		+ FlatFieldBaSiC.boxMean(s, n, n - b, 0, b) + FlatFieldBaSiC.boxMean(s, n, n - b, n - b, b)) / 4;
	return 100 * (1 - corners / centre);
};

FlatFieldBaSiC.boxMean = function (s, n, r0, c0, b) {
	var a = 0;
	for (var r = r0; r < r0 + b; r++) for (var c = c0; c < c0 + b; c++) a += s[r * n + c];
	return a / (b * b);
};

/* The median of v[0..n), as numpy computes it: for an even count, the mean of
 * the two middle values. Copies v.
 */
FlatFieldBaSiC.median = function (v, n) {
	var a = new Float64Array(n), i;
	for (i = 0; i < n; i++) a[i] = v[i];
	if (n % 2 == 1) return FlatFieldBaSiC.kth(a, n, (n - 1) / 2);
	var lo = FlatFieldBaSiC.kth(a, n, n / 2 - 1);
	var hi = FlatFieldBaSiC.kth(a, n, n / 2);
	return (lo + hi) / 2;
};

// the k-th smallest of a[0..n), zero-based; reorders a
FlatFieldBaSiC.kth = function (a, n, k) {
	var lo = 0, hi = n - 1;
	while (lo < hi) {
		var x = a[lo], y = a[(lo + hi) >> 1], z = a[hi];
		var pivot = (x < y) ? ((y < z) ? y : ((x < z) ? z : x)) : ((x < z) ? x : ((y < z) ? z : y));
		var lt = lo, gt = hi, i = lo;
		while (i <= gt) {
			var v = a[i];
			if (v < pivot) { a[i] = a[lt]; a[lt] = v; lt++; i++; }
			else if (v > pivot) { a[i] = a[gt]; a[gt] = v; gt--; }
			else i++;
		}
		if (k < lt) hi = lt - 1;
		else if (k <= gt) return pivot;
		else lo = gt + 1;
	}
	return a[lo];
};

/* A separable Gaussian blur of an n x n map, as scipy.ndimage.gaussian_filter
 * does it: kernel radius round(4 sigma), edges mirrored about the pixel edge
 * ("reflect": d c b a | a b c d).
 */
FlatFieldBaSiC.gaussian = function (src, n, sigma) {
	var r = Math.floor(4 * sigma + 0.5), w = 2 * r + 1, k = new Float64Array(w), sum = 0, i, j, t;
	for (t = -r; t <= r; t++) { k[t + r] = Math.exp(-0.5 * (t / sigma) * (t / sigma)); sum += k[t + r]; }
	for (t = 0; t < w; t++) k[t] = k[t] / sum;
	// where position p - r .. p + r lands after mirroring
	var idx = new Float64Array(n + 2 * r);
	for (t = 0; t < n + 2 * r; t++) idx[t] = FlatFieldBaSiC.reflect(t - r, n);
	var tmp = new Float64Array(n * n), out = new Float64Array(n * n), pad = new Float64Array(n + 2 * r);
	FlatFieldBaSiC.blurDown(src, tmp, n, k, w, idx);
	for (i = 0; i < n; i++) FlatFieldBaSiC.blurRow(tmp, out, i * n, n, k, w, idx, pad);
	return out;
};

// down the columns, a whole row at a time so every read is in order
FlatFieldBaSiC.blurDown = function (src, tmp, n, k, w, idx) {
	for (var i = 0; i < n; i++) {
		var rb = i * n;
		for (var t = 0; t < w; t++) {
			var kt = k[t], sb = idx[i + t] * n;
			for (var j = 0; j < n; j++) tmp[rb + j] += kt * src[sb + j];
		}
	}
};

// along one row, from a copy padded with its mirrored edges
FlatFieldBaSiC.blurRow = function (tmp, out, rb, n, k, w, idx, pad) {
	var t, j;
	for (t = 0; t < n + w - 1; t++) pad[t] = tmp[rb + idx[t]];
	for (j = 0; j < n; j++) {
		var a = 0;
		for (t = 0; t < w; t++) a += k[t] * pad[j + t];
		out[rb + j] = a;
	}
};

FlatFieldBaSiC.reflect = function (p, n) {
	while (p < 0 || p >= n) p = (p < 0) ? -p - 1 : 2 * n - p - 1;
	return p;
};

/* One field's own shading estimate as an edge loss: its pixels not masked as
 * cells, divided by their median, smoothed (a weighted blur: the blur of the
 * masked values over the blur of the mask), kept where the mask's blur is over
 * 0.05, scaled to mean 1 there, and 1 elsewhere. NaN if no background is left.
 */
FlatFieldBaSiC.fieldEstimate = function (im, off, fg, n, sigma) {
	var m = n * n, p, bg = new Float64Array(m), nb = 0;
	for (p = 0; p < m; p++) if (fg[off + p] === 0) bg[nb++] = im[off + p];
	if (nb === 0) return NaN;
	var med = FlatFieldBaSiC.median(bg, nb);
	var num = new Float64Array(m), wm = new Float64Array(m);
	for (p = 0; p < m; p++) {
		var keep = (fg[off + p] === 0) ? 1 : 0;
		wm[p] = keep;
		num[p] = keep * im[off + p] / med;
	}
	var gn = FlatFieldBaSiC.gaussian(num, n, sigma), gd = FlatFieldBaSiC.gaussian(wm, n, sigma);
	var g = new Float64Array(m), have = new Float64Array(m), tot = 0, cnt = 0;
	for (p = 0; p < m; p++) {
		if (gd[p] > 0.05) { g[p] = gn[p] / gd[p]; have[p] = 1; tot += g[p]; cnt++; }
	}
	if (cnt === 0) return NaN;
	var mean = tot / cnt;
	for (p = 0; p < m; p++) g[p] = (have[p] === 1) ? g[p] / mean : 1;
	return FlatFieldBaSiC.edgeLoss(g, n);
};

/* The confidence check. fitResult is what fit or estimate returned; im the
 * working-size fields it was fitted on (estimate's result carries them as
 * input); conditions, optional, one label per field. Returns the numbers and a
 * recommendation, "correct" or "do not correct", with its reasons.
 */
FlatFieldBaSiC.confidence = function (fitResult, im, nImg, size, conditions, qc) {
	var q = {}, key;
	for (key in FlatFieldBaSiC.QC) q[key] = FlatFieldBaSiC.QC[key];
	if (qc) for (key in qc) q[key] = qc[key];
	var n = size, m = n * n, all = nImg * m, f, p, s = fitResult.flat, b = fitResult.baseline;

	// cells: well above the fit's background model, by a robust noise width
	var e = new Float64Array(all);
	for (f = 0; f < nImg; f++) for (p = 0; p < m; p++) e[f * m + p] = im[f * m + p] - b[f] * s[p];
	var med = FlatFieldBaSiC.median(e, all);
	var dev = new Float64Array(all);
	for (p = 0; p < all; p++) dev[p] = Math.abs(e[p] - med);
	var noise = 1.4826 * FlatFieldBaSiC.median(dev, all);
	var fg = new Float64Array(all);
	for (p = 0; p < all; p++) fg[p] = (e[p] > q.fgNoise * noise) ? 1 : 0;
	e = null; dev = null;
	// a working pixel a placed plane does not reach at all holds no reading
	if (fitResult.cover) for (p = 0; p < all; p++) if (fitResult.cover[p] <= 0) fg[p] = 1;
	/* NOR DOES ONE THE FIT LEFT OUT. A working pixel whose whole
	 * footprint is saturated holds 0 (columnsClipped), far BELOW the background
	 * model, so the cell test above passes it as background, and a saturated cell
	 * becomes a black hole in its field's background: one near the centre reads
	 * as a dark centre. Measured on Hyper7 Green capped at 600 and 400 (2.7% and
	 * 3.9% of pixels saturated): one field read -86.9%, the 95% interval widened
	 * to 8.7-19.8% and -17.4-46.2%, and a fit that was fine was refused ("the
	 * fields do not agree"). Masking what the fit masked, the interval stays 12.7
	 * to 15.8% at every cap, against 12.3 to 15.4% unclipped.
	 */
	if (fitResult.usable) for (p = 0; p < all; p++) if (fitResult.usable[p] === 0) fg[p] = 1;

	// each field's own estimate
	var per = [], used = [];
	for (f = 0; f < nImg; f++) {
		var est = FlatFieldBaSiC.fieldEstimate(im, f * m, fg, n, q.smooth);
		per.push(est);
		if (!isNaN(est)) used.push(f);
	}
	var k = used.length, mean = 0, ss = 0, i;
	for (i = 0; i < k; i++) mean += per[used[i]];
	mean = (k > 0) ? mean / k : NaN;
	for (i = 0; i < k; i++) ss += (per[used[i]] - mean) * (per[used[i]] - mean);
	var sd = (k > 1) ? Math.sqrt(ss / (k - 1)) : NaN;
	var estimate = FlatFieldBaSiC.edgeLoss(s, n);
	var margin = (k > 1) ? 1.96 * sd / Math.sqrt(k) : NaN;

	// the conditions
	var cond = null;
	if (conditions) {
		var groups = {}, names = [];
		for (i = 0; i < k; i++) {
			var lab = String(conditions[used[i]]);
			if (!groups.hasOwnProperty(lab)) { groups[lab] = []; names.push(lab); }
			groups[lab].push(per[used[i]]);
		}
		cond = FlatFieldBaSiC.anova(groups, names);
	}

	var sMin = Infinity, sMax = -Infinity;
	for (p = 0; p < m; p++) { if (s[p] < sMin) sMin = s[p]; if (s[p] > sMax) sMax = s[p]; }
	var lowHalf = (fitResult.lowHalfShare !== undefined) ? fitResult.lowHalfShare : 0;

	var reasons = [];
	if (nImg < q.minFields) reasons.push("fewer than " + q.minFields + " fields");
	if (sMin < q.sMin || sMax > q.sMax) reasons.push("flat-field outside " + q.sMin + " to " + q.sMax + " (not an illumination pattern)");
	if (lowHalf >= q.lowHalfMax) reasons.push("background clipped at 0 (" + (100 * lowHalf).toFixed(1) + "% of working pixels at least half zeros)");
	if (isNaN(margin) || margin > q.marginRatio * Math.abs(estimate)) reasons.push("the fields do not agree (95% interval " + (estimate - margin).toFixed(1) + " to " + (estimate + margin).toFixed(1) + "%)");
	if (cond !== null && !isNaN(cond.p) && cond.p < q.conditionP) reasons.push("the conditions disagree (p = " + cond.p.toPrecision(2) + ")");

	return {
		estimate: estimate, perField: per, fieldsUsed: k, perFieldMean: mean, sd: sd, margin: margin,
		ciLow: estimate - margin, ciHigh: estimate + margin, noise: noise,
		condition: cond, sMin: sMin, sMax: sMax, lowHalfShare: lowHalf, fields: nImg,
		recommend: (reasons.length === 0) ? "correct" : "do not correct", reasons: reasons
	};
};

/* One-way ANOVA over groups (label -> array of values). Returns F, the degrees
 * of freedom, p, and each group's mean; p is NaN when there are fewer than two
 * groups or no within-group freedom.
 */
FlatFieldBaSiC.anova = function (groups, names) {
	var kg = names.length, nT = 0, grand = 0, means = {}, i, j;
	for (i = 0; i < kg; i++) {
		var g = groups[names[i]], a = 0;
		for (j = 0; j < g.length; j++) a += g[j];
		means[names[i]] = a / g.length;
		nT += g.length;
		grand += a;
	}
	grand = grand / nT;
	var ssb = 0, ssw = 0;
	for (i = 0; i < kg; i++) {
		var gg = groups[names[i]], mu = means[names[i]];
		ssb += gg.length * (mu - grand) * (mu - grand);
		for (j = 0; j < gg.length; j++) ssw += (gg[j] - mu) * (gg[j] - mu);
	}
	var d1 = kg - 1, d2 = nT - kg;
	if (d1 < 1 || d2 < 1) return { F: NaN, df1: d1, df2: d2, p: NaN, means: means };
	var F = (ssw > 0) ? (ssb / d1) / (ssw / d2) : Infinity;
	var p = (F === Infinity) ? 0 : FlatFieldBaSiC.betaInc(d2 / 2, d1 / 2, d2 / (d2 + d1 * F));
	return { F: F, df1: d1, df2: d2, p: p, means: means };
};

/* The regularized incomplete beta function I_x(a, b): the F distribution's
 * upper tail is I_{d2/(d2 + d1 F)}(d2/2, d1/2). A continued fraction, evaluated
 * by the modified Lentz method, on whichever side of the mean converges fast.
 */
FlatFieldBaSiC.betaInc = function (a, b, x) {
	if (x <= 0) return 0;
	if (x >= 1) return 1;
	var lbt = FlatFieldBaSiC.logGamma(a + b) - FlatFieldBaSiC.logGamma(a) - FlatFieldBaSiC.logGamma(b)
		+ a * Math.log(x) + b * Math.log(1 - x);
	if (x < (a + 1) / (a + b + 2)) return Math.exp(lbt) * FlatFieldBaSiC.betaFraction(a, b, x) / a;
	return 1 - Math.exp(lbt) * FlatFieldBaSiC.betaFraction(b, a, 1 - x) / b;
};

FlatFieldBaSiC.betaFraction = function (a, b, x) {
	var tiny = 1e-300, c = 1, d = 1 - (a + b) * x / (a + 1), h, mm, num, del;
	if (Math.abs(d) < tiny) d = tiny;
	d = 1 / d;
	h = d;
	for (mm = 1; mm <= 10000; mm++) {
		var m2 = 2 * mm;
		num = mm * (b - mm) * x / ((a + m2 - 1) * (a + m2));
		d = 1 + num * d; if (Math.abs(d) < tiny) d = tiny;
		c = 1 + num / c; if (Math.abs(c) < tiny) c = tiny;
		d = 1 / d; h *= d * c;
		num = -(a + mm) * (a + b + mm) * x / ((a + m2) * (a + m2 + 1));
		d = 1 + num * d; if (Math.abs(d) < tiny) d = tiny;
		c = 1 + num / c; if (Math.abs(c) < tiny) c = tiny;
		d = 1 / d; del = d * c; h *= del;
		if (Math.abs(del - 1) < 1e-15) break;
	}
	return h;
};

// log Gamma(z) for z > 0: the Lanczos approximation (g = 7, nine terms)
FlatFieldBaSiC.logGamma = function (z) {
	var cf = [0.99999999999980993, 676.5203681218851, -1259.1392167224028, 771.32342877765313,
		-176.61502916214059, 12.507343278686905, -0.13857109526572012,
		9.9843695780195716e-6, 1.5056327351493116e-7];
	if (z < 0.5) return Math.log(Math.PI / Math.abs(Math.sin(Math.PI * z))) - FlatFieldBaSiC.logGamma(1 - z);
	z -= 1;
	var x = cf[0];
	for (var i = 1; i < 9; i++) x += cf[i] / (z + i);
	var t = z + 7.5;
	return 0.5 * Math.log(2 * Math.PI) + (z + 0.5) * Math.log(t) - t + Math.log(x);
};

// ---- applying the correction -----------------------------------------------

/* One plane corrected: (raw - dark) / S + level, returned as a new
 * ImageProcessor of the same bit depth. The input is not changed.
 *
 * flat is the flat-field at full size (a FloatProcessor, as growPlane makes,
 * or a Float64Array); dark one number or a Float64Array the size of the plane
 * (darkPixels makes one); level the constant added back, normally the dark's
 * mean, so the image keeps a raw image's levels and the field mode, taken
 * later, removes it with the background.
 *
 * Rules, so that what later steps rely on
 * survives:
 *   - a raw 0 stays 0: its true value is unknown, and 0 is what the field
 *     background and 1.3's edge strip mean by clipped;
 *   - pixels at the plane's top value (saturated, by the rule the saturation
 *     QC and the field background use) are all set to the corrected plane's
 *     highest value, so they are still the top and still found. Left as
 *     acquired, a lifted pixel near an edge could rise above them;
 *   - any other pixel is at least 1, never 0, so it is not mistaken for a
 *     clipped one;
 *   - 8- and 16-bit results are rounded to the nearest grey level and kept in
 *     range; 32-bit is written as computed.
 * Setup checks saturation on raw pixels before any of this, so the operator
 * filters problem images first.
 *
 * origin, optional, { x, y, width, height }: for a plane shifted and trimmed
 * after acquisition, where its pixel (0, 0) sat on the camera and the
 * camera's size; flat and dark are then the camera's, and each pixel is
 * corrected with the flat-field and dark of the camera pixel it came from.
 *
 * Returns { ip, zerosKept, topSet, topValue, raisedToOne, clampedHigh }.
 */
FlatFieldBaSiC.applyPlane = function (ip, flat, dark, level, origin) {
	var w = ip.getWidth(), h = ip.getHeight(), n = w * h;
	var depth = ip.getBitDepth();
	var s = (flat instanceof Float64Array) ? flat : FlatFieldBaSiC.darkPixels(flat);
	if (origin !== undefined && origin !== null) {
		s = FlatFieldBaSiC.cropArray(s, origin.width, origin.x, origin.y, w, h);
		if (typeof dark !== "number") dark = FlatFieldBaSiC.cropArray(dark, origin.width, origin.x, origin.y, w, h);
	}
	var top = Packages.ij.process.ImageStatistics.getStatistics(ip, Packages.ij.measure.Measurements.MIN_MAX, null).max;
	var raw = new Float64Array(n), cor = new Float64Array(n);
	FlatFieldBaSiC.readRow(ip.getPixels(), depth, 0, n, raw);
	var perPixel = (typeof dark !== "number");
	var hi = perPixel ? FlatFieldBaSiC.correctPixels(raw, s, dark, level, cor, n)
		: FlatFieldBaSiC.correctLevel(raw, s, dark, level, cor, n);
	var ceiling = (depth == 8) ? 255 : ((depth == 16) ? 65535 : Infinity);
	var counts = FlatFieldBaSiC.finishPlane(raw, cor, n, top, hi, ceiling, depth != 32);
	var fp = new Packages.ij.process.FloatProcessor(w, h);
	var px = fp.getPixels();
	for (var i = 0; i < n; i++) px[i] = cor[i];
	var out;
	// the values are already whole and in range, so the conversion only changes type
	if (depth == 16) out = fp.convertToShortProcessor(false);
	else if (depth == 8) out = fp.convertToByteProcessor(false);
	else out = fp;
	counts.ip = out;
	return counts;
};

// the w x h block at (x0, y0) of a row-after-row array W wide
FlatFieldBaSiC.cropArray = function (src, W, x0, y0, w, h) {
	var out = new Float64Array(w * h);
	for (var y = 0; y < h; y++) {
		var sb = (y0 + y) * W + x0, ob = y * w;
		for (var x = 0; x < w; x++) out[ob + x] = src[sb + x];
	}
	return out;
};

// the correction with a per-pixel dark; returns the highest corrected value
FlatFieldBaSiC.correctPixels = function (raw, s, dark, level, cor, n) {
	var hi = -Infinity;
	for (var i = 0; i < n; i++) {
		var v = (raw[i] - dark[i]) / s[i] + level;
		cor[i] = v;
		if (v > hi) hi = v;
	}
	return hi;
};

FlatFieldBaSiC.correctLevel = function (raw, s, dark, level, cor, n) {
	var hi = -Infinity;
	for (var i = 0; i < n; i++) {
		var v = (raw[i] - dark) / s[i] + level;
		cor[i] = v;
		if (v > hi) hi = v;
	}
	return hi;
};

/* The rules: raw zeros back to 0, every top-value pixel to the plane's highest
 * corrected value, everything else at least 1; rounded and kept in range when
 * whole is true.
 */
FlatFieldBaSiC.finishPlane = function (raw, cor, n, top, hi, ceiling, whole) {
	var zeros = 0, tops = 0, ones = 0, clamped = 0;
	var topOut = whole ? Math.min(Math.floor(hi + 0.5), ceiling) : hi;
	for (var i = 0; i < n; i++) {
		var r = raw[i];
		if (r === 0) { cor[i] = 0; zeros++; continue; }
		if (r === top) { cor[i] = topOut; tops++; continue; }
		if (whole) {
			var v = Math.floor(cor[i] + 0.5);
			if (v < 1) { v = 1; ones++; }
			else if (v > ceiling) { v = ceiling; clamped++; }
			cor[i] = v;
		}
	}
	return { zerosKept: zeros, topSet: tops, topValue: topOut, raisedToOne: ones, clampedHigh: clamped };
};

// ---- showing the correction --------------------------------------------------

/* The flat-field as a picture for the operator (BaSiC shows
 * its user what it estimated, and FluoroMAP must too). The same image goes in
 * the dialog that asks whether to correct and, as a PNG, in the documentation.
 *
 * Drawn to look like BaSiCPy's own figure (matplotlib's imshow with a colour
 * bar): the viridis colour map, each panel scaled to its
 * own smallest and largest value, the values as S itself (1.000 = the field's
 * average), "nice" colour-bar ticks, a title above, a black frame. The panel
 * keeps the image's own proportions, though the fit works on a square.
 */
FlatFieldBaSiC.HEAT = {
	// viridis at eleven evenly spaced points (van der Walt and Smith, CC0),
	// interpolated between; within a few levels of matplotlib's 256-entry table
	colours: [0x440154, 0x482576, 0x414487, 0x35608d, 0x2a788e, 0x21908c, 0x22a884, 0x43bf71, 0x7ad151, 0xbbdf27, 0xfde725],
	mapWidth: 360,
	barWidth: 16,
	gap: 26,
	margin: 10,
	titleFont: 15,
	tickFont: 13,
	maxTicks: 9
};

// one colour, packed RGB, for t from 0 (the scale's bottom) to 1 (its top)
FlatFieldBaSiC.heatColour = function (t) {
	var c = FlatFieldBaSiC.HEAT.colours, last = c.length - 1;
	var x = Math.max(0, Math.min(1, t)) * last;
	var i = Math.min(Math.floor(x), last - 1), f = x - i;
	var a = c[i], b = c[i + 1];
	var r = Math.round(((a >> 16) & 255) * (1 - f) + ((b >> 16) & 255) * f);
	var g = Math.round(((a >> 8) & 255) * (1 - f) + ((b >> 8) & 255) * f);
	var bl = Math.round((a & 255) * (1 - f) + (b & 255) * f);
	return (r << 16) | (g << 8) | bl;
};

/* Colour-bar ticks as matplotlib places them: the finest step from 1, 2, 2.5
 * and 5 times a power of ten that puts no more than maxTicks inside the scale.
 * Returns { values, decimals }.
 */
FlatFieldBaSiC.niceTicks = function (lo, hi, maxTicks) {
	var span = hi - lo;
	if (!(span > 0)) return { values: [lo], decimals: 3 };
	var p = Math.pow(10, Math.floor(Math.log(span / maxTicks) / Math.LN10) - 1), mults = [1, 2, 2.5, 5], step = 0, k, j;
	for (k = 0; k < 6 && step === 0; k++) {
		for (j = 0; j < mults.length; j++) {
			var s = mults[j] * p * Math.pow(10, k);
			if (Math.floor(hi / s + 1e-9) - Math.ceil(lo / s - 1e-9) + 1 <= maxTicks) { step = s; break; }
		}
	}
	var dec = 0;
	while (dec < 6 && Math.abs(Math.round(step * Math.pow(10, dec)) - step * Math.pow(10, dec)) > 1e-6) dec++;
	var values = [];
	for (var t = Math.ceil(lo / step - 1e-9); t <= Math.floor(hi / step + 1e-9); t++) values.push(t * step);
	return { values: values, decimals: dec };
};

/* The heat map of one flat-field. flat is the working-size flat-field (fit's
 * flat, size x size, mean 1); width and height the image's own, for its
 * proportions; title the panel's title (BaSiCPy's figure reads, for example,
 * "Channel1 Hyper7 Green: flat-field S"); scale, optional, { min, max } to use
 * in place of this flat-field's own. Returns an RGB ColorProcessor.
 */
FlatFieldBaSiC.heatMap = function (flat, size, width, height, title, scale) {
	var H = FlatFieldBaSiC.HEAT, m = H.margin, i, x, y;
	var lo = Infinity, hi = -Infinity;
	for (i = 0; i < size * size; i++) { if (flat[i] < lo) lo = flat[i]; if (flat[i] > hi) hi = flat[i]; }
	if (scale) { lo = scale.min; hi = scale.max; }
	var span = (hi > lo) ? hi - lo : 1;
	var ticks = FlatFieldBaSiC.niceTicks(lo, hi, H.maxTicks), labels = [];
	for (i = 0; i < ticks.values.length; i++) labels.push(ticks.values[i].toFixed(ticks.decimals));

	// measure the labels in the tick font, to size the panel
	var probe = new Packages.ij.process.ColorProcessor(10, 10);
	probe.setFont(new Packages.java.awt.Font("SansSerif", Packages.java.awt.Font.PLAIN, H.tickFont));
	var labelW = 0;
	for (i = 0; i < labels.length; i++) labelW = Math.max(labelW, probe.getStringWidth(labels[i]));
	var mw = H.mapWidth, mh = Math.round(mw * height / width);
	var titleH = H.titleFont + 10;
	var W = m + mw + H.gap + H.barWidth + 5 + labelW + m;
	var Ht = m + titleH + mh + m;
	var cp = new Packages.ij.process.ColorProcessor(W, Ht);
	var px = cp.getPixels();
	for (i = 0; i < W * Ht; i++) px[i] = 0xffffff;

	// the image, enlarged to the panel, each pixel coloured on this scale
	var big = FlatFieldBaSiC.growPlane(flat, size, mw, mh).getPixels();
	var top = m + titleH, mx = m;
	for (y = 0; y < mh; y++)
		for (x = 0; x < mw; x++)
			px[(top + y) * W + mx + x] = FlatFieldBaSiC.heatColour((big[y * mw + x] - lo) / span);

	// the colour bar, its top the scale's top
	var bx = mx + mw + H.gap;
	for (y = 0; y < mh; y++) {
		var col = FlatFieldBaSiC.heatColour(1 - y / (mh - 1));
		for (x = 0; x < H.barWidth; x++) px[(top + y) * W + bx + x] = col;
	}

	// frames, ticks, labels, title
	var black = new Packages.java.awt.Color(0x000000);
	cp.setColor(black);
	cp.drawRect(mx - 1, top - 1, mw + 2, mh + 2);
	cp.drawRect(bx - 1, top - 1, H.barWidth + 2, mh + 2);
	cp.setAntialiasedText(true);
	cp.setFont(new Packages.java.awt.Font("SansSerif", Packages.java.awt.Font.PLAIN, H.tickFont));
	for (i = 0; i < ticks.values.length; i++) {
		var ty = top + Math.round((1 - (ticks.values[i] - lo) / span) * (mh - 1));
		cp.drawLine(bx + H.barWidth, ty, bx + H.barWidth + 3, ty);
		cp.drawString(labels[i], bx + H.barWidth + 5, ty + Math.round(H.tickFont / 2) - 1);
	}
	cp.setFont(new Packages.java.awt.Font("SansSerif", Packages.java.awt.Font.PLAIN, H.titleFont));
	cp.drawString(title, mx + Math.round((mw - cp.getStringWidth(title)) / 2), m + H.titleFont + 2);
	return cp;
};

/* Several panels in one row, as BaSiCPy's figure sets its channels side by
 * side: an array of ColorProcessors, top-aligned on white.
 */
FlatFieldBaSiC.sideBySide = function (panels) {
	var W = 0, Ht = 0, k;
	for (k = 0; k < panels.length; k++) { W += panels[k].getWidth(); Ht = Math.max(Ht, panels[k].getHeight()); }
	var cp = new Packages.ij.process.ColorProcessor(W, Ht);
	var px = cp.getPixels();
	for (var i = 0; i < W * Ht; i++) px[i] = 0xffffff;
	var x0 = 0;
	for (k = 0; k < panels.length; k++) {
		cp.insert(panels[k], x0, 0);
		x0 += panels[k].getWidth();
	}
	return cp;
};

// ---- surviving a crash -------------------------------------------------------

/* One channel's finished fit and confidence result, kept on disk, so a crash
 * after it (ImageJ can die without warning) costs nothing: Image
 * processing saves each channel as soon as it is done and, on a rerun, reloads
 * what it finds instead of fitting again. Not an exchange format: one JSON file
 * per channel, read back only by this file.
 *
 * Kept: the working-size flat-field at full double precision (the full-size one
 * is regrown from it exactly), the baselines, the fit's counts, the conditions,
 * the confidence result, and key, a caller's description of the inputs (for
 * example the field list, the dark's frame count and mean, the options): a file
 * whose key differs is not reused. Not kept: the working-size fields
 * themselves, which nothing needs once the confidence result exists.
 *
 * The file is written under a temporary name and renamed into place in one step,
 * so a crash part-way leaves the old file or none, never half of one.
 */
FlatFieldBaSiC.SAVE_VERSION = 1;

FlatFieldBaSiC.saveFit = function (path, r, qc, key) {
	var plainFlat = [], i;
	for (i = 0; i < r.flat.length; i++) plainFlat.push(r.flat[i]);
	var per = [];
	for (i = 0; i < qc.perField.length; i++) per.push(isNaN(qc.perField[i]) ? null : qc.perField[i]);
	var fit = {
		flat: plainFlat, size: r.size, width: r.width, height: r.height, fields: r.fields,
		baseline: r.baseline, conditions: r.conditions, iterations: r.iterations,
		innerConverged: r.innerConverged, residuals: r.residuals, converged: r.converged,
		reweightScore: r.reweightScore, smoothness: r.smoothness, spectralNorm: r.spectralNorm,
		initMu: r.initMu, imageNorm: r.imageNorm, rounds: r.rounds, markedUnusable: r.markedUnusable,
		excludedAtZero: r.excludedAtZero, excludedAtTop: r.excludedAtTop,
		lowHalfShare: r.lowHalfShare, mediansUsed: r.mediansUsed
	};
	var conf = {};
	for (var k in qc) conf[k] = qc[k];
	conf.perField = per;
	var text = JSON.stringify({ version: FlatFieldBaSiC.SAVE_VERSION, key: String(key), fit: fit, confidence: conf });
	try {
		var target = new Packages.java.io.File(path).toPath();
		var temp = new Packages.java.io.File(path + ".writing").toPath();
		Packages.java.nio.file.Files.write(temp, new Packages.java.lang.String(text).getBytes("UTF-8"));
		Packages.java.nio.file.Files.move(temp, target, Packages.java.nio.file.StandardCopyOption.REPLACE_EXISTING,
			Packages.java.nio.file.StandardCopyOption.ATOMIC_MOVE);
	} catch (e) {
		return "could not save " + path + ": " + e;
	}
	return "";
};

/* A saved channel back, or null when the file is missing, unreadable, from
 * another version of this file, or saved for other inputs (its key differs):
 * in every such case the caller fits again. Returns { result, confidence },
 * result carrying what applyPlane, heatMap and the records need, with flatFull
 * regrown. A number that was NaN or infinite in the confidence result (a margin
 * with one field, an F with no spread) comes back as null, JSON having neither;
 * the per-field estimates come back as NaN, as they went in.
 */
FlatFieldBaSiC.loadFit = function (path, key) {
	var data;
	try {
		var f = new Packages.java.io.File(path);
		if (!f.isFile()) return null;
		var text = String(new Packages.java.lang.String(Packages.java.nio.file.Files.readAllBytes(f.toPath()), "UTF-8"));
		data = JSON.parse(text);
	} catch (e) {
		return null;
	}
	if (!data || data.version !== FlatFieldBaSiC.SAVE_VERSION || data.key !== String(key) || !data.fit || !data.confidence) return null;
	var fit = data.fit, n = fit.size;
	if (!fit.flat || fit.flat.length !== n * n || !(fit.width > 0) || !(fit.height > 0)) return null;
	var flat = new Float64Array(n * n), i;
	for (i = 0; i < n * n; i++) {
		if (typeof fit.flat[i] !== "number" || !isFinite(fit.flat[i])) return null;
		flat[i] = fit.flat[i];
	}
	var r = {};
	for (var k in fit) r[k] = fit[k];
	r.flat = flat;
	r.flatFull = FlatFieldBaSiC.growPlane(flat, n, fit.width, fit.height);
	var conf = data.confidence;
	var per = [];
	for (i = 0; i < conf.perField.length; i++) per.push((conf.perField[i] === null) ? NaN : conf.perField[i]);
	conf.perField = per;
	return { result: r, confidence: conf };
};
