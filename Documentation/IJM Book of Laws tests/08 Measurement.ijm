// IJM Book of Laws tests: Measurement. One check per [TESTED] entry, named by the
// slug of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// Each image is built so that a wrong region or channel gives a number that is
// none of the right ones. Set Measurements persists between checks, so every
// check that measures sets it, redirect=None included.

//// every-measurement-honors-a-selection-only-run-measure-honors-limit-to-threshold
// ch1: background 10, patch 200; ch2: background 90, patch 30 (frame means 21.875, 86.25)
function Paint(x, y, w, h, v) { makeRectangle(x, y, w, h); run("Set...", "value=" + v); run("Select None"); }
function MeasureRow() { run("Measure"); return "" + getResult("Area", nResults - 1) + " " + getResult("Mean", nResults - 1); }
run("Set Measurements...", "area mean redirect=None decimal=3");
newImage("m", "8-bit black", 200, 200, 2, 1, 1);
Stack.setChannel(1);  Paint(0, 0, 200, 200, 10);  Paint(20, 20, 50, 50, 200);
Stack.setChannel(2);  Paint(0, 0, 200, 200, 90);  Paint(20, 20, 50, 50, 30);
makeRectangle(20, 20, 50, 50);
getRawStatistics(n, mean);  Same(n, 2500);  Same(mean, 30);
v = getValue("Mean");       Same(v, 30);
getHistogram(vals, counts, 256);
Same(counts[30], 2500);     Same(counts[90], 0);
r = MeasureRow();           Same(r, "2500 30");
run("Add Selection...");
run("Select None");
Overlay.activateSelection(0);
r = MeasureRow();           Same(r, "2500 30");
// limit, with a live threshold: a 100 x 100 box holding the 2500 px patch, mean 57.5
Stack.setChannel(1);
makeRectangle(0, 0, 100, 100);
setThreshold(100, 255);
run("Set Measurements...", "area mean limit redirect=None decimal=3");
getRawStatistics(n, mean);  Same(n, 10000);  Same(mean, 57.5);
v = getValue("Mean");       Same(v, 57.5);
r = MeasureRow();           Same(r, "2500 200");
run("Set Measurements...", "area mean redirect=None decimal=3");

//// run-measure-measures-an-irregular-selection-s-shape-by-every-route
// a 100 x 100 ring round a 40 x 40 hole, 8400 px; ch1 ring 50 and hole 250 (box
// mean 82), ch2 ring 120 and hole 20 (box mean 104)
function Paint(x, y, w, h, v) { makeRectangle(x, y, w, h); run("Set...", "value=" + v); run("Select None"); }
function MeasureRow() { run("Measure"); return "" + getResult("Area", nResults - 1) + " " + getResult("Mean", nResults - 1); }
run("Set Measurements...", "area mean redirect=None decimal=3");
run("Options...", "iterations=1 count=1 black");
newImage("m", "8-bit black", 200, 200, 2, 1, 1);
Stack.setChannel(1);  Paint(50, 50, 100, 100, 50);   Paint(80, 80, 40, 40, 250);
Stack.setChannel(2);  Paint(50, 50, 100, 100, 120);  Paint(80, 80, 40, 40, 20);
Stack.setChannel(1);
makeRectangle(50, 50, 100, 100);
setKeyDown("alt");  makeRectangle(80, 80, 40, 40);  setKeyDown("none");
t = selectionType();    Same(t, 9);
r = MeasureRow();       Same(r, "8400 50");
// after a channel change: the selection keeps its type and its pixel count
Stack.setChannel(2);
t = selectionType();    Same(t, 9);
getRawStatistics(n);    Same(n, 8400);
r = MeasureRow();       Same(r, "8400 120");
// after Create Selection on a mask, then Restore Selection
run("Select None");
newImage("mask", "8-bit black", 200, 200, 1);
Paint(50, 50, 100, 100, 255);  Paint(80, 80, 40, 40, 0);
run("Create Selection");
selectImage("m");
run("Restore Selection");
r = MeasureRow();       Same(r, "8400 120");
// after Overlay.activateSelection
run("Add Selection...");
run("Select None");
Overlay.activateSelection(0);
r = MeasureRow();       Same(r, "8400 120");

//// getvalue-ignores-which-columns-set-measurements-ticks-but-follows-its-redirect-and-adds-no-results-row
// an oval over a 40 x 20 patch of 100: each shape key, read with only area ticked,
// equals run("Measure")'s with the shape columns ticked, at 8, 16 and 32 bits
keys = newArray("Area", "Perim.", "Circ.", "AR", "Round", "Solidity", "Major", "Minor", "Feret", "MinFeret");
types = newArray("8-bit", "16-bit", "32-bit");
for (k = 0; k < 3; k++) {
	newImage("g", types[k] + " black", 100, 100, 1);
	makeRectangle(20, 20, 40, 20);
	run("Set...", "value=100");
	makeOval(10, 10, 60, 40);
	run("Clear Results");
	run("Set Measurements...", "area perimeter fit shape feret's redirect=None decimal=3");
	run("Measure");
	// read before the next Set Measurements, which drops these columns from a shown table
	want = "";
	for (i = 0; i < keys.length; i++) { r = getResult(keys[i], 0); want = want + " " + d2s(r, 4); }
	run("Set Measurements...", "area redirect=None decimal=3");
	got = "";
	for (i = 0; i < keys.length; i++) { v = getValue(keys[i]); got = got + " " + d2s(v, 4); }
	Same(got, want);
	ok = indexOf(want, "NaN") < 0;
	Same(ok, 1);
	// no row added by the ten reads
	n = nResults;
	Same(n, 1);
	close();
}
// Limit to threshold ticked, with a live threshold: the whole oval still
newImage("t", "8-bit black", 100, 100, 1);
makeRectangle(20, 20, 40, 20);
run("Set...", "value=100");
makeOval(10, 10, 60, 40);
setThreshold(50, 255);
run("Set Measurements...", "area mean limit redirect=None decimal=3");
v = getValue("Area");  Same(v, 1892);
// the control: Measure honours it, the patch alone
run("Measure");
a = getResult("Area", nResults - 1);  Same(a, 800);
run("Set Measurements...", "area mean redirect=None decimal=3");
// it follows redirect=: on S it reads T's pixels
newImage("T", "8-bit black", 50, 50, 1);
run("Set...", "value=77");
newImage("S", "8-bit black", 50, 50, 1);
run("Set...", "value=5");
run("Set Measurements...", "area mean redirect=T decimal=3");
v = getValue("Mean");  Same(v, 77);
run("Set Measurements...", "area mean redirect=None decimal=3");
v = getValue("Mean");  Same(v, 5);
// List.setMeasurements does not follow it: on S with redirect=T it reads S
run("Set Measurements...", "area mean redirect=T decimal=3");
List.setMeasurements;
v = List.getValue("Mean");  Same(v, 5);
List.clear();
run("Set Measurements...", "area mean redirect=None decimal=3");
// with no redirect, List.setMeasurements gives getValue's values exactly, with only area and
// mean ticked: a composite selection on noise, at 8, 16 and 32 bits; plain, with Limit to
// threshold ticked and a threshold set, and calibrated
lkeys = newArray("Area", "Mean", "Median", "StdDev", "RawIntDen");
lmodes = newArray("plain", "limit", "calibrated");
for (k = 0; k < 3; k++) {
	for (lm = 0; lm < 3; lm++) {
		newImage("L", types[k] + " ramp", 120, 80, 1);
		run("Add Specified Noise...", "standard=20");
		run("Set Measurements...", "area mean redirect=None decimal=3");
		if (lmodes[lm] == "limit") {
			setAutoThreshold("Default dark");
			run("Set Measurements...", "area mean limit redirect=None decimal=3");
		}
		if (lmodes[lm] == "calibrated") run("Set Scale...", "distance=4 known=1 unit=um");
		makeOval(5, 5, 50, 40);
		setKeyDown("shift");
		makeRectangle(70, 20, 30, 50);
		setKeyDown("none");
		g = newArray(5);
		for (i = 0; i < 5; i++) g[i] = getValue(lkeys[i]);
		List.setMeasurements;
		same = 1;
		for (i = 0; i < 5; i++) {
			lv = List.getValue(lkeys[i]);
			if (lv != g[i]) same = 0;
		}
		List.clear();
		Same(same, 1);
		close();
	}
}
run("Set Measurements...", "area mean redirect=None decimal=3");
// a key that begins with no column name aborts; one that only begins with one is NaN
Fails('newImage("g", "8-bit black", 10, 10, 1); Mark(1); v = getValue("Perim"); Mark(2);', "Invalid key");
m = Marks();
Same(m, "1");
Fails('newImage("g", "8-bit black", 10, 10, 1); v = getValue("Circ");', "Invalid key");
Fails('newImage("g", "8-bit black", 10, 10, 1); v = getValue("area");', "Invalid key");
Runs('newImage("g", "8-bit black", 10, 10, 1); if (0) v = getValue("Perim"); a = getValue("Round."); b = getValue("Roundness"); c = getValue("Minimum"); Mark("" + a + " " + b + " " + c);');
m = Marks();
Same(m, "NaN NaN NaN");

//// gethistogram-and-getrawstatistics-count-a-selection-s-shape-not-its-box
function HistSum(nBins) { getHistogram(v, c, nBins); sum = 0; for (i = 0; i < c.length; i++) sum = sum + c[i]; return sum; }
newImage("h", "16-bit ramp", 300, 200, 1);
makeOval(20, 20, 100, 100);
getRawStatistics(n);    Same(n, 7860);
s = HistSum(256);       Same(s, 7860);
s = HistSum(65536);     Same(s, 7860);
// a composite of two ovals with a gap
setKeyDown("shift");  makeOval(160, 20, 100, 100);  setKeyDown("none");
t = selectionType();    Same(t, 9);
getRawStatistics(n);    Same(n, 15720);
s = HistSum(256);       Same(s, 15720);
s = HistSum(65536);     Same(s, 15720);
run("Select None");
getRawStatistics(n);    Same(n, 60000);

//// each-image-keeps-its-own-selection-and-current-channel
// A: channel 2 holds 30, a rectangle; B: channel 3 holds 70, an oval
newImage("A", "8-bit black", 100, 100, 3, 1, 1);
Stack.setChannel(2);  run("Set...", "value=30");
makeRectangle(10, 10, 30, 30);
newImage("B", "8-bit black", 100, 100, 3, 1, 1);
t = selectionType();    Same(t, -1);
Stack.setChannel(3);  run("Set...", "value=70");
makeOval(50, 50, 20, 20);
selectImage("A");
Stack.getPosition(c, z, f);       Same(c, 2);
getSelectionBounds(x, y, w, h);
s = "" + selectionType() + " " + x + " " + y + " " + w + " " + h;   Same(s, "0 10 10 30 30");
getRawStatistics(n, mean);        Same(mean, 30);
selectImage("B");
Stack.getPosition(c, z, f);       Same(c, 3);
getSelectionBounds(x, y, w, h);
s = "" + selectionType() + " " + x + " " + y + " " + w + " " + h;   Same(s, "1 50 50 20 20");
getRawStatistics(n, mean);        Same(mean, 70);

//// pixel-counts-come-from-getrawstatistics-getstatistics-gives-calibrated-area
// 1 pixel = 0.5 um: a 2500 px region is 625 um2
run("Set Measurements...", "area mean redirect=None decimal=3");
newImage("s", "8-bit black", 100, 100, 1);
run("Set Scale...", "distance=2 known=1 pixel=1 unit=micron");
makeRectangle(10, 10, 50, 50);
getRawStatistics(n);    Same(n, 2500);
getStatistics(area);    Same(area, 625);
a = getValue("Area");   Same(a, 625);
// uncalibrated, they agree: the difference is the scale
run("Set Scale...", "distance=0 known=0 pixel=1 unit=pixel");
getStatistics(area);    Same(area, 2500);

//// on-a-32-bit-image-an-area-and-a-pixel-count-leave-out-nan-pixels
// 1 pixel = 0.5 um; 10 of the outline's 100 pixels are NaN: 90 px, 22.5 um2
newImage("s", "32-bit black", 20, 20, 1);
run("Set...", "value=10");
makeRectangle(0, 0, 5, 2);  run("Set...", "value=NaN");
setVoxelSize(0.5, 0.5, 1, "micron");
run("Set Measurements...", "area mean redirect=None decimal=3");
makeRectangle(0, 0, 10, 10);
getRawStatistics(n, mean);           Same(n, 90);  Same(mean, 10);
a = getValue("Area raw");            Same(a, 90);
getHistogram(values, counts, 256);
sum = 0;
for (i = 0; i < 256; i++) sum = sum + counts[i];
Same(sum, 90);
getStatistics(area);                 Same(area, 22.5);
a = getValue("Area");                Same(a, 22.5);
List.setMeasurements;
a = List.getValue("Area");           Same(a, 22.5);
run("Measure");
a = getResult("Area", nResults - 1); Same(a, 22.5);
// the outline's own size, on an image that cannot hold NaN
getDimensions(w, h, channels, slices, frames);
newImage("Count", "8-bit black", w, h, 1);
run("Restore Selection");
getRawStatistics(n);                 Same(n, 100);
close();
// NaN alone
selectImage("s");
makeRectangle(0, 0, 5, 2);
getStatistics(area, mean, min);      Same(area, 0);
none = isNaN(mean);                  Same(none, 1);
top = min > 1e308;                   Same(top, 1);

//// limit-to-threshold-splits-run-measure-from-the-getters
// a 100 x 100 selection holds 3600 px of 200 and 6400 of 10 (mean 78.4); 3600 px of 200 lie outside it
function Paint(x, y, w, h, v) { makeRectangle(x, y, w, h); run("Set...", "value=" + v); run("Select None"); }
function MeasureRow() { run("Measure"); return "" + getResult("Area", nResults - 1) + " " + getResult("Mean", nResults - 1); }
// limit is set by another macro, which then closes every image
Runs('newImage("x", "8-bit black", 8, 8, 1); run("Set Measurements...", "area mean limit redirect=None decimal=3"); close("*");');
newImage("t", "8-bit black", 200, 200, 1);
Paint(0, 0, 200, 200, 10);  Paint(20, 20, 60, 60, 200);  Paint(120, 120, 60, 60, 200);
makeRectangle(0, 0, 100, 100);
setThreshold(128, 255);
getRawStatistics(n, mean);  Same(n, 10000);  Same(mean, 78.4);
v = getValue("Mean");       Same(v, 78.4);
r = MeasureRow();           Same(r, "3600 200");
// with no threshold live, limit is inert
resetThreshold();
r = MeasureRow();           Same(r, "10000 78.4");
// an option string that omits limit clears it
setThreshold(128, 255);
run("Set Measurements...", "area mean redirect=None decimal=3");
r = MeasureRow();           Same(r, "10000 78.4");

//// redirect-measures-in-another-image-and-a-stale-one-aborts-or-measures-a-closed-image-name-redirect-none [windows]
// Mask: squares of 10, 20 and 30 px a side at 255. Signal: the same squares,
// 100, 150, 200 in ch1 and 40, 60, 80 in ch2; without redirect every mean is 255
function Paint(x, y, w, h, v) { makeRectangle(x, y, w, h); run("Set...", "value=" + v); run("Select None"); }
setBatchMode(true);
newImage("Signal", "8-bit black", 200, 60, 2, 1, 1);
newImage("Mask", "8-bit black", 200, 60, 1);
for (k = 0; k < 3; k++) {
	x = 20 + 60 * k;
	w = 10 + 10 * k;
	selectImage("Mask");  Paint(x, 10, w, w, 255);
	selectImage("Signal");
	Stack.setChannel(1);  Paint(x, 10, w, w, 100 + 50 * k);
	Stack.setChannel(2);  Paint(x, 10, w, w, 40 + 20 * k);
}
// set on channel 1, then the target is renamed and moved to channel 2
Stack.setChannel(1);
run("Set Measurements...", "area mean redirect=Signal decimal=3");
rename("Renamed");
Stack.setChannel(2);
selectImage("Mask");
setThreshold(255, 255);
run("Analyze Particles...", "size=0-Infinity pixel display clear");
n = nResults;           Same(n, 3);
s = "";
for (i = 0; i < nResults; i++) s = s + getResult("Area", i) + " " + getResult("Mean", i) + " ";
Same(s, "100 40 400 60 900 80 ");
// Area: counted on the analysed image, scaled by the target's calibration
newImage("Scaled", "8-bit black", 20, 20, 1);
run("Set...", "value=77");
run("Set Scale...", "distance=2 known=1 unit=um");
newImage("Plain", "8-bit black", 20, 20, 1);
run("Set Scale...", "distance=0 known=0 unit=pixel");
run("Set Measurements...", "area mean redirect=Scaled decimal=3");
run("Clear Results");
run("Measure");
s = "" + getResult("Area", 0) + " " + getResult("Mean", 0);
Same(s, "100 77");
// a target closed while hidden: the next macro measures the closed image's pixels
Plain = 'run("Clear Results"); newImage("Plain", "8-bit black", 20, 20, 1); run("Measure"); Mark("mean " + getResult("Mean", 0));';
newImage("Signal", "8-bit black", 20, 20, 1);
run("Set...", "value=77");
run("Set Measurements...", "area mean redirect=Signal decimal=3");
close("Signal");
Runs(Plain);
m = Marks();
Same(m, "mean 77");
// a target closed from a window: the next macro stops
setBatchMode(false);
newImage("Signal", "8-bit black", 20, 20, 1);
run("Set Measurements...", "area mean redirect=Signal decimal=3");
close("Signal");
Fails(Plain, "not found");
run("Set Measurements...", "area mean redirect=None decimal=3");
Runs(Plain);
m = Marks();
Same(m, "mean 0");
