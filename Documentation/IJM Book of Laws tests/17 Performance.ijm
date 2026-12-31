// IJM Book of Laws tests: Performance. One check per [TESTED] entry, named by the
// slug of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// A timing claim is checked as a ratio, best of several runs with the two
// sides interleaved, each side tens of milliseconds or more (getTime() steps
// by 1 ms). A ratio holds at half the rulebook's figure, which is in a comment;
// a claim given in milliseconds is the machine's, so only its direction is.

//// in-a-macro-loop-a-test-that-skips-a-getpixel-costs-more-than-the-getpixel
// Rulebook: guarded 63% and 118% slower (half: 30%); here a 51 x 51 box at 400 points, the guard keeping an annulus (37%)
setBatchMode(true);
newImage("ijmtest 17", "8-bit random", 400, 400, 1);
random("seed", 17);
cx = newArray(400);
cy = newArray(400);
for (i = 0; i < 400; i++) { cx[i] = 25 + floor(random() * 350); cy[i] = 25 + floor(random() * 350); }
tAll = 1e9;
tGuard = 1e9;
for (rep = 0; rep < 5; rep++) {
	t0 = getTime();
	for (i = 0; i < 400; i++) for (dy = -25; dy <= 25; dy++) for (dx = -25; dx <= 25; dx++) v = getPixel(cx[i] + dx, cy[i] + dy);
	tAll = minOf(tAll, getTime() - t0);
	t0 = getTime();
	for (i = 0; i < 400; i++) for (dy = -25; dy <= 25; dy++) for (dx = -25; dx <= 25; dx++) {
		d2 = dx * dx + dy * dy;
		if (d2 >= 324 && d2 <= 625) v = getPixel(cx[i] + dx, cy[i] + dy);
	}
	tGuard = minOf(tGuard, getTime() - t0);
}
ok = tGuard > 1.3 * tAll;
Same(ok, 1);

//// overlay-activateselection-i-addresses-objects-3-2-faster-than-roimanager-select-i [display]
// the manager's window is opened outside batch mode, as the entry's test had it: without one the two
// are as fast. Rulebook: 3.2x, 300 objects x 20 sweeps; here addressing alone, 300 x 2000, best of 5
setBatchMode(false);
roiManager("reset");
setBatchMode(true);
newImage("ijmtest 17", "8-bit black", 220, 640, 1);
for (i = 0; i < 300; i++) {
	makeRectangle(5 + (i % 10) * 20, 5 + floor(i / 10) * 20, 12, 12);
	roiManager("add");
	run("Add Selection...");
}
tMgr = 1e9;
tOv = 1e9;
for (rep = 0; rep < 5; rep++) {
	t0 = getTime();
	for (s = 0; s < 2000; s++) for (i = 0; i < 300; i++) roiManager("select", i);
	tMgr = minOf(tMgr, getTime() - t0);
	t0 = getTime();
	for (s = 0; s < 2000; s++) for (i = 0; i < 300; i++) Overlay.activateSelection(i);
	tOv = minOf(tOv, getTime() - t0);
}
roiManager("reset");
setBatchMode(false);
if (isOpen("ROI Manager")) { selectWindow("ROI Manager"); run("Close"); }
ok = tMgr > 1.6 * tOv;
Same(ok, 1);

//// one-histogram-of-a-label-image-times-a-mask-counts-every-component-at-once-439
// Rulebook: 439 ms against 1 ms at 1268 labels; one histogram call per label against one call for all
setBatchMode(true);
newImage("labels", "16-bit black", 400, 320, 1);
for (i = 0; i < 1268; i++) { setColor(i + 1); fillRect(2 + (i % 40) * 10, 2 + floor(i / 40) * 10, 6, 6); }
newImage("mask", "8-bit black", 400, 320, 1);
setColor(1);
fillRect(0, 0, 200, 320);
imageCalculator("Multiply create", "labels", "mask");
tPer = 1e9;
tOne = 1e9;
for (rep = 0; rep < 3; rep++) {
	t0 = getTime();
	perLabel = 0;
	for (lab = 1; lab <= 1268; lab++) { getHistogram(hv, hc, 2, lab - 1, lab); perLabel = perLabel + hc[1]; }
	tPer = minOf(tPer, getTime() - t0);
	t0 = getTime();
	for (k = 0; k < 500; k++) getHistogram(hv, hc, 65536);
	tOne = minOf(tOne, (getTime() - t0) / 500);
}
allLabels = 0;
for (lab = 1; lab <= 1268; lab++) allLabels = allLabels + hc[lab];
Same(allLabels, perLabel);
Same(allLabels, 640 * 36);
ok = tPer > 220 * tOne;
Same(ok, 1);

//// ordering-tests-cheap-to-expensive-is-worth-2-55-when-the-cheap-test-rejects-most-candidates
// the entry's test: a mean (cheap) and a blurred copy (expensive), 1 object in 5 surviving the cheap one. Rulebook: 2.55x
setBatchMode(true);
newImage("Grid", "8-bit black", 220, 640, 1);
setColor(255);
for (i = 0; i < 300; i++) { makeRectangle(5 + (i % 10) * 20, 5 + floor(i / 10) * 20, 12, 12); fill(); }
tCheap = 1e9;
tDear = 1e9;
for (rep = 0; rep < 5; rep++) {
	t0 = getTime();
	for (s = 0; s < 10; s++) for (i = 0; i < 300; i++) {
		makeRectangle(5 + (i % 10) * 20, 5 + floor(i / 10) * 20, 12, 12);
		getRawStatistics(np, mean);
		if (i % 5 == 0) { run("Duplicate...", "title=Tmp"); run("Gaussian Blur...", "sigma=2"); close(); selectImage("Grid"); }
	}
	tCheap = minOf(tCheap, getTime() - t0);
	t0 = getTime();
	for (s = 0; s < 10; s++) for (i = 0; i < 300; i++) {
		makeRectangle(5 + (i % 10) * 20, 5 + floor(i / 10) * 20, 12, 12);
		run("Duplicate...", "title=Tmp"); run("Gaussian Blur...", "sigma=2"); getRawStatistics(np, mean); close(); selectImage("Grid");
		makeRectangle(5 + (i % 10) * 20, 5 + floor(i / 10) * 20, 12, 12);
		getRawStatistics(np, mean);
	}
	tDear = minOf(tDear, getTime() - t0);
}
ok = tDear > 1.3 * tCheap;
Same(ok, 1);

//// analyze-particles-as-a-size-gate-costs-per-object-so-a-mask-full-of-specks-is-its-worst-case [display]
// two 4 Mpx masks with the same 250,000 foreground pixels: 100 squares, or 250,000 one-pixel specks.
// Rulebook: 80-87 ms against 876-933 ms (10x) at a few hundred and 168,000-259,000 objects
setBatchMode(true);
setOption("BlackBackground", true);
newImage("squares", "8-bit black", 2000, 2000, 1);
setColor(255);
for (i = 0; i < 100; i++) fillRect(20 + (i % 10) * 198, 20 + floor(i / 10) * 198, 50, 50);
newImage("specks", "8-bit black", 2000, 2000, 1);
for (y = 1; y < 2000; y = y + 4) for (x = 1; x < 2000; x = x + 4) setPixel(x, y, 255);
tSq = 1e9;
tSp = 1e9;
for (rep = 0; rep < 3; rep++) {
	selectImage("squares");
	setThreshold(128, 255);
	t0 = getTime();
	for (k = 0; k < 4; k++) { run("Analyze Particles...", "size=5-Infinity pixel show=Masks"); close(); selectImage("squares"); }
	tSq = minOf(tSq, getTime() - t0);
	selectImage("specks");
	setThreshold(128, 255);
	t0 = getTime();
	for (k = 0; k < 4; k++) { run("Analyze Particles...", "size=5-Infinity pixel show=Masks"); close(); selectImage("specks"); }
	tSp = minOf(tSp, getTime() - t0);
}
ok = tSp > 5 * tSq;
Same(ok, 1);
// many size cutoffs cost one labelling: Count Masks' areas predict the gated mask at every cutoff
// (Count Masks numbers on from the Results table's last row, which the gates above filled)
run("Clear Results");
newImage("sizes", "8-bit black", 120, 20, 1);
for (i = 1; i <= 8; i++) fillRect(i * 13, 2, i, i % 3 + 1);
setThreshold(128, 255);
run("Analyze Particles...", "size=0-Infinity pixel show=[Count Masks]");
getHistogram(lv, area, 65536);
cuts = newArray(3, 7);
for (j = 0; j < 2; j++) {
	predicted = 0;
	for (lab = 1; lab <= 8; lab++) if (area[lab] >= cuts[j]) predicted = predicted + area[lab];
	selectImage("sizes");
	setThreshold(128, 255);
	run("Analyze Particles...", "size=" + cuts[j] + "-Infinity pixel show=Masks");
	getHistogram(mv, kept, 256);
	Same(kept[255], predicted);
}

//// compiled-speed-from-a-macro-with-nothing-to-install
// a script's loop over 5 million elements against System.arraycopy of them (rulebook: 250-500 ms against 1 ms)
r = eval("script", "var S = java.lang.System; var n = 5000000; var B = java.lang.Byte.TYPE;"
	+ "var a = java.lang.reflect.Array.newInstance(B, n); var b = java.lang.reflect.Array.newInstance(B, n); var tl = 1e15; var tc = 1e15;"
	+ "for (var rep = 0; rep < 3; rep++) { var t0 = S.nanoTime(); var s = 0; for (var i = 0; i < n; i++) s += a[i]; tl = Math.min(tl, S.nanoTime() - t0);"
	+ " t0 = S.nanoTime(); for (var k = 0; k < 50; k++) S.arraycopy(a, 0, b, 0, n); tc = Math.min(tc, (S.nanoTime() - t0) / 50); }"
	+ "tl > 20 * tc ? 'script slower' : 'loop ' + tl + ' ns, copy ' + tc + ' ns';");
Same(r, "script slower");
// Groovy compiled from one eval, kept in ImageJ's object store, run by call() through toString()
r = eval("script", "var src = \"class Ijmtest17Sum { String toString() { String[] a = System.getProperty('ijmtest17.args').split(' ');"
	+ " System.setProperty('ijmtest17.args', ''); return '' + (Integer.parseInt(a[0]) + Integer.parseInt(a[1])) } }\";"
	+ "var cls = new Packages.groovy.lang.GroovyClassLoader(Packages.ij.IJ.getClassLoader()).parseClass(src);"
	+ "Packages.ij.IJ.setProperty('ijmtest17.sum', cls.newInstance()); 'compiled';");
Same(r, "compiled");
q = call("java.lang.System.setProperty", "ijmtest17.args", "20 22");
r = call("ij.IJ.getProperty", "ijmtest17.sum");
Same(r, "42");
// such a call against an eval (rulebook: 0.045 ms against 230-440 ms)
tCall = 1e9;
tEval = 1e9;
for (rep = 0; rep < 3; rep++) {
	t0 = getTime();
	for (k = 0; k < 10000; k++) { q = call("java.lang.System.setProperty", "ijmtest17.args", "1 2"); r = call("ij.IJ.getProperty", "ijmtest17.sum"); }
	tCall = minOf(tCall, (getTime() - t0) / 10000);
	t0 = getTime();
	for (k = 0; k < 5; k++) r = eval("script", "'x'");
	tEval = minOf(tEval, (getTime() - t0) / 5);
}
q = eval("script", "Packages.ij.IJ.setProperty('ijmtest17.sum', null); 'gone';");
ok = tEval > 20 * tCall;
Same(ok, 1);

//// setbatchmode-true-is-worth-3-45-for-open-on-a-real-image [windows]
// a 2464 x 2056 x 3 16-bit TIFF opened into a window, and inside batch mode. Rulebook: 283 ms against 82 ms
p = getDirectory("temp") + "ijmtest 17 open.tif";
setBatchMode(true);
newImage("ijmtest 17", "16-bit ramp", 2464, 2056, 3);
saveAs("Tiff", p);
close("*");
setBatchMode(false);
tShown = 1e9;
tHidden = 1e9;
for (rep = 0; rep < 3; rep++) {
	t0 = getTime();
	for (k = 0; k < 6; k++) { open(p); close("*"); }
	tShown = minOf(tShown, getTime() - t0);
	setBatchMode(true);
	t0 = getTime();
	for (k = 0; k < 6; k++) { open(p); close("*"); }
	tHidden = minOf(tHidden, getTime() - t0);
	setBatchMode(false);
}
q = File.delete(p);
ok = tShown > 1.7 * tHidden;
Same(ok, 1);

//// batch-mode-hides-a-bio-formats-import-too-time-leaving-batch-mode-not-entering-it [windows]
// a Windowless Importer import, and open() as the control: hidden in batch mode, shown on leaving it
p = getDirectory("temp") + "ijmtest 17 import.tif";
setBatchMode(true);
newImage("ijmtest 17", "16-bit ramp", 512, 512, 3);
saveAs("Tiff", p);
close("*");
for (j = 0; j < 2; j++) {
	setBatchMode(true);
	if (j == 0) run("Bio-Formats Windowless Importer", "open=[" + p + "]");
	if (j == 1) open(p);
	id = getImageID();
	js = "'' + (Packages.ij.WindowManager.getImage(" + id + ").getWindow() != null);";
	w = eval("script", js);
	Same(w, "false");
	setBatchMode("exit and display");
	w = eval("script", js);
	Same(w, "true");
	close("*");
}
q = File.delete(p);

//// file-opening [display]
// Bio-Formats against open() on the same TIFF (rulebook: 14-29x)
setBatchMode(true);
p = getDirectory("temp") + "ijmtest 17 file.tif";
newImage("ijmtest 17", "16-bit ramp", 2464, 2056, 3);
saveAs("Tiff", p);
close("*");
tOpen = 1e9;
tBF = 1e9;
for (rep = 0; rep < 3; rep++) {
	t0 = getTime();
	for (k = 0; k < 3; k++) { open(p); close("*"); }
	tOpen = minOf(tOpen, getTime() - t0);
	t0 = getTime();
	for (k = 0; k < 3; k++) { run("Bio-Formats Windowless Importer", "open=[" + p + "]"); close("*"); }
	tBF = minOf(tBF, getTime() - t0);
}
ok = tBF > 8 * tOpen;
Same(ok, 1);
// use_virtual_stack through the Windowless Importer, the entry's route, gives no virtual stack;
// the control: the plain Importer makes one, so the keyword is live on this build
q = File.delete(p);
newImage("ijmtest 17", "16-bit ramp", 256, 256, 3, 17, 1);
saveAs("Tiff", p);
close("*");
run("Bio-Formats Windowless Importer", "open=[" + p + "] use_virtual_stack");
v = is("Virtual Stack");
Same(v, 0);
close("*");
Watch("Bio-Formats", "OK");
run("Bio-Formats Importer", "open=[" + p + "] use_virtual_stack");
q = Watched();
v = is("Virtual Stack");
Same(v, 1);
close("*");
// specify_range asked for 5 slices of 17 returns all 17 (last: it saves the defaults over the prefs the Importer saved)
run("Bio-Formats Windowless Importer", "open=[" + p + "] specify_range z_begin_1=3 z_end_1=7 z_step_1=1");
getDimensions(w, h, c, z, f);
Same(z, 17);
close("*");
q = File.delete(p);
// a TIFF's Info from its header alone, both ways: the text open() gives, in a fraction of an open's time
newImage("ijmtest 17", "16-bit ramp", 2048, 2048, 4);
info = "";
for (i = 0; i < 300; i++) info = info + "Key " + i + " = value " + i + "\n";
setMetadata("Info", info);
saveAs("Tiff", p);
close("*");
open(p);
got = getMetadata("Info");
close("*");
Same(got, info);
q = call("java.lang.System.setProperty", "ijmtest.17", p);
Head = "var P = String(java.lang.System.getProperty('ijmtest.17')); var f = new java.io.File(P);"
	+ "var a = '' + Packages.ij.io.Opener.getTiffFileInfo(P)[0].info;"
	+ "var b = '' + new Packages.ij.io.TiffDecoder(f.getParent() + java.io.File.separator, f.getName()).getTiffInfo()[0].info;"
	+ "var th = 1e12, to = 1e12, c = '';"
	+ "for (var k = 0; k < 5; k++) { var t0 = java.lang.System.nanoTime(); var h = Packages.ij.io.Opener.getTiffFileInfo(P)[0].info;"
	+ " th = Math.min(th, java.lang.System.nanoTime() - t0); t0 = java.lang.System.nanoTime(); var im = Packages.ij.IJ.openImage(P);"
	+ " c = '' + im.getProperty('Info'); to = Math.min(to, java.lang.System.nanoTime() - t0); im.close(); }"
	+ "(a == c) + ' ' + (b == c) + ' ' + (to > 5 * th);";
s = eval("script", Head);
Same(s, "true true true");
q = File.delete(p);

//// on-nashorn-a-global-regular-expression-over-a-long-text-takes-the-square-of-its-length-test-it-line-by-line [headless]
// lines "...KeyN = value N": a / = /g exec loop over 6,000 of them and over 24,000, against a split, then a test per line
Grow = "var out = 'not Nashorn';"
	+ "if (typeof Java !== 'undefined') {"
	+ " var base = ''; for (var i = 0; i < 6000; i++) base += 'Information|Image|Channel|Detector|Setting|Key' + i + ' = value ' + i + '\\n';"
	+ " var big = base + base + base + base;"
	+ " var exec = function(t) { var t0 = java.lang.System.nanoTime(); var re = / = /g, n = 0; while (re.exec(t) !== null) n++;"
	+ " return [(java.lang.System.nanoTime() - t0) / 1e6, n]; };"
	+ " var lines = function(t) { var t0 = java.lang.System.nanoTime(); var L = t.split('\\n'), w = / = /, n = 0;"
	+ " for (var i = 0; i < L.length; i++) if (w.test(L[i])) n++; return [(java.lang.System.nanoTime() - t0) / 1e6, n]; };"
	+ " exec(base); var a = exec(base), b = exec(big), c = lines(big);"
	+ " out = a[1] + ' ' + b[1] + ' ' + c[1] + ' ' + (b[0] > 8 * a[0]) + ' ' + (b[0] > 10 * c[0]); }"
	+ "out;";
s = eval("script", Grow);
if (s == "not Nashorn") Skip("the script engine here is not Nashorn");
Same(s, "6000 24000 24000 true true");

//// on-g1-a-plane-larger-than-half-a-heap-region-costs-whole-regions-2048-16-bit-planes-take-twice-their-bytes-on-a-24-gb-heap
// at this run's own region r: 16-bit planes of 0.55 r cost a whole region, 1.82 times their bytes (held
// over 1.6), and planes of 0.45 r their bytes (under 1.15), each stack about 256 MB, held after two collections
setBatchMode(true);
G1Region = "var out = 'none'; try { var T = Java.type('com.sun.management.HotSpotDiagnosticMXBean'); "
	+ "var mx = Packages.java.lang.management.ManagementFactory.getPlatformMXBean(T.class); "
	+ "if (String(mx.getVMOption('UseG1GC').getValue()) == 'true') out = String(mx.getVMOption('G1HeapRegionSize').getValue()); } "
	+ "catch (x) { out = 'none'; } out;";
G1Held = "var r = Packages.java.lang.Runtime.getRuntime(); Packages.java.lang.System.gc(); Packages.java.lang.System.gc(); "
	+ "String(r.totalMemory() - r.freeMemory());";
rs = eval("script", G1Region);
if (rs == "none") Skip("this Java does not run G1");
r = parseFloat(rs);
ratios = newArray(2);
shares = newArray(0.55, 0.45);
for (k = 0; k < 2; k++) {
	h = round(shares[k] * r / 4096);
	n = maxOf(8, round(268435456 / r));
	before = parseFloat(eval("script", G1Held));
	newImage("ijmtest 17 g1", "16-bit black", 2048, h, n);
	after = parseFloat(eval("script", G1Held));
	close();
	ratios[k] = (after - before) / (2048 * h * 2 * n);
}
ok = ratios[0] > 1.6;
Same(ok, 1);
ok = ratios[1] < 1.15;
Same(ok, 1);

//// limits-looked-for-and-not-met
// a Results table of 400 columns, saved in full, and one of 200,000 rows
setBatchMode(true);
run("Clear Results");
for (c = 0; c < 400; c++) setResult("Column_" + c, 0, c);
updateResults();
path = getDirectory("temp") + "ijmtest 17 columns.csv";
saveAs("Results", path);
t = File.openAsString(path);
lines = split(t, "\n");
heads = split(lines[0], ",");
n = heads.length;
ok = n >= 400;
Same(ok, 1);
last = heads[n - 1];
Same(last, "Column_399");
q = File.delete(path);
run("Clear Results");
for (r = 0; r < 200000; r++) setResult("Value", r, r);
n = nResults;
Same(n, 200000);
v = getResult("Value", 199999);
Same(v, 199999);
run("Clear Results");
// a million characters in an image's Info, through a TIFF, and in a property
s = "0123456789";
for (i = 0; i < 5; i++) s = s + s + s + s + s + s + s + s + s + s;
n = lengthOf(s);  Same(n, 1000000);
newImage("info", "8-bit black", 8, 8, 1);
setMetadata("Info", s);
path = getDirectory("temp") + "ijmtest 17 info.tif";
saveAs("Tiff", path);
close();
open(path);
t = getMetadata("Info");
n = lengthOf(t);  Same(n, 1000000);
Property.set("ijmtest17", s);
t = Property.get("ijmtest17");
n = lengthOf(t);  Same(n, 1000000);
close();
q = File.delete(path);
// File.openAsString reads 2,000,000 characters
path = getDirectory("temp") + "ijmtest 17 text.txt";
File.saveString(s + s, path);
t = File.openAsString(path);
n = lengthOf(t);
ok = n >= 2000000;
Same(ok, 1);
q = File.delete(path);
// Find Maxima's Point Selection holds 90,000 points, and getSelectionCoordinates reads them
newImage("points", "8-bit black", 600, 600, 1);
for (y = 0; y < 600; y += 2) for (x = 0; x < 600; x += 2) setPixel(x, y, 255);
run("Find Maxima...", "prominence=10 output=[Point Selection]");
getSelectionCoordinates(xs, ys);
n = xs.length;  Same(n, 90000);
