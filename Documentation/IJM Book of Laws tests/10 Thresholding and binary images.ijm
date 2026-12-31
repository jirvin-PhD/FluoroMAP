// IJM Book of Laws tests: Thresholding and binary images. One check per [TESTED]
// entry, named by the slug of its heading. The format and the assertions:
// run.ijm, lib.ijm. Binary Options persist, so a check that makes a mask
// pins them first.

//// at-16-bit-setautothreshold-resets-the-display-range-unless-told-no-reset-and-then-the-range-moves-the-cut-at-8-bit-it-cannot
// a skewed 16-bit image and the entry's two Enhance Contrast calls, each before the method
function Moved(method) {
	run("Enhance Contrast", "saturated=0.3");
	setAutoThreshold(method);
	getThreshold(a, hi);
	run("Enhance Contrast", "saturated=30");
	setAutoThreshold(method);
	getThreshold(b, hi);
	if (a == b) return method + " cut stays at " + a;
	return method + " cut moves";
}
newImage("t", "16-bit black", 256, 16, 1);
for (y = 0; y < 16; y++) for (x = 0; x < 256; x++) setPixel(x, y, floor(x * x * x / 2000) + y % 7);
// without no-reset the cut stays, and the display range is the data's again
s = Moved("Triangle dark");             Same(s, "Triangle dark cut stays at 521");
getMinAndMax(lo, hi);
getRawStatistics(n, mean, dmin, dmax);
ok = lo == dmin && hi == dmax;
Same(ok, 1);
// with no-reset the display range stays, and the cut moves
s = Moved("Triangle dark no-reset");    Same(s, "Triangle dark no-reset cut moves");
// how: the method runs on the image scaled to 8-bit through the display range,
// as run("8-bit") scales it, and its level k comes back as min + k * (max - min) / 255
run("Conversions...", "scale");
sats = newArray(0.3, 30);
for (i = 0; i < 2; i++) {
	selectImage("t");
	run("Enhance Contrast", "saturated=" + sats[i]);
	getMinAndMax(min, max);
	setAutoThreshold("Triangle dark no-reset");
	getThreshold(cut, hi);
	run("Duplicate...", "title=b");
	run("8-bit");
	setAutoThreshold("Triangle dark");
	getThreshold(k, hi);
	close("b");
	want = round(min + k * (max - min) / 255);
	Same(cut, want);
}
// 8-bit: the range moves and the cut does not, either way
newImage("e", "8-bit black", 256, 16, 1);
for (y = 0; y < 16; y++) for (x = 0; x < 256; x++) setPixel(x, y, floor(x * x * x / 70000) + y % 7);
resetMinAndMax();
setAutoThreshold("Triangle dark");
getThreshold(a, hi);
setMinAndMax(0, 100);
setAutoThreshold("Triangle dark");
getThreshold(b, hi);
getMinAndMax(min, max);
Same(max, 100);
Same(b, a);
setAutoThreshold("Triangle dark no-reset");
getThreshold(b, hi);
Same(b, a);

//// resetminandmax-sets-a-16-bit-image-to-the-16-bit-range-preference-not-to-its-data
// the preference is set in memory only, and put back to Automatic (0) at the end
function Range(bits) {
	set = eval("script", "Packages.ij.ImagePlus.setDefault16bitRange(" + bits + "); '';");
	resetMinAndMax();
	getMinAndMax(a, b);
	setAutoThreshold("Otsu dark no-reset");
	getThreshold(lo, hi);
	resetThreshold();
	run("Select None");
	getRawStatistics(n, mean, dlo, dhi);
	setMinAndMax(dlo, dhi);
	setAutoThreshold("Otsu dark no-reset");
	getThreshold(plo, phi);
	resetThreshold();
	return "" + a + ".." + b + " " + lo + " " + plo;
}
random("seed", 7);
newImage("p", "16-bit black", 200, 200, 1);
for (y = 0; y < 200; y++) {
	for (x = 0; x < 200; x++) {
		v = 500 + 60 * random("gaussian");
		if ((x - 100) * (x - 100) + (y - 100) * (y - 100) < 2500) v = v + 2500;
		setPixel(x, y, v);
	}
}
setPixel(5, 5, 20000);
auto = Range(0);
twelve = Range(12);
sixteen = Range(16);
q = eval("script", "Packages.ij.ImagePlus.setDefault16bitRange(0); '';");
r = split(auto, " .");
Same(r[1], "20000");
r12 = split(twelve, " ");
Same(r12[0], "0..4095");
r16 = split(sixteen, " ");
Same(r16[0], "0..65535");
// the cut moves with the preference; pinned to the data it does not
ra = split(auto, " ");
moved = (r12[1] != ra[1]) + (r16[1] != ra[1]);
Same(moved, 2);
pinned = "" + ra[2] + " " + r12[2] + " " + r16[2];
Same(pinned, "" + ra[2] + " " + ra[2] + " " + ra[2]);

//// setautothreshold-at-16-bit-takes-256-bins-unless-told-16-bit-so-one-bright-pixel-can-take-the-cut
function Cut(option) {
	setAutoThreshold(option);
	getThreshold(lo, hi);
	resetThreshold();
	return lo;
}
newImage("a", "16-bit black", 200, 200, 1);
run("Add...", "value=100");
makeRectangle(50, 50, 100, 100);
run("Add...", "value=100");
run("Select None");
setPixel(5, 5, 65535);
resetMinAndMax();
c = Cut("Otsu dark no-reset");          Same(c, 65535);
c = Cut("Otsu dark no-reset 16-bit");   Same(c, 200);
// the control: with no bright pixel the plain form finds the object
setPixel(5, 5, 100);
resetMinAndMax();
c = Cut("Otsu dark no-reset");          Same(c, 199);
// with noise the 16-bit form loses the object to the pixel too; without the pixel it keeps it
function Kept(cut) {
	makeRectangle(50, 50, 100, 100);
	getHistogram(v, counts, 65536);
	run("Select None");
	n = 0;
	for (i = cut; i < 65536; i++) n += counts[i];
	return n / 100;
}
sds = newArray(1, 5, 20);
for (k = 0; k < 3; k++) {
	newImage("n", "16-bit black", 200, 200, 1);
	run("Add...", "value=100");
	makeRectangle(50, 50, 100, 100);
	run("Add...", "value=100");
	run("Select None");
	random("seed", 1);
	run("Add Specified Noise...", "standard=" + sds[k]);
	setPixel(5, 5, 65535);
	resetMinAndMax();
	c = Cut("Otsu dark no-reset 16-bit");
	lost = c > 200;                     Same(lost, 1);
	share = Kept(c);
	lost = share < 1;                    Same(lost, 1);
	setPixel(5, 5, 100);
	resetMinAndMax();
	c = Cut("Otsu dark no-reset 16-bit");
	share = Kept(c);
	found = share > 99;                  Same(found, 1);
	close();
}

//// 16-bit-suits-otsu-changes-what-other-methods-return-and-is-not-inert-at-8-bit-or-32-bit
// a dim square on a noisy ground, one bright pixel
function Made(depth) {
	newImage("Made", "16-bit black", 300, 300, 1);
	random("seed", 252);
	for (y = 0; y < 300; y++) {
		for (x = 0; x < 300; x++) {
			v = 100 + 10 * random("gaussian");
			if (x > 100 && x < 200 && y > 100 && y < 200) v = v + 60;
			setPixel(x, y, v);
		}
	}
	if (depth == "8-bit") {
		setOption("ScaleConversions", false);
		run("8-bit");
		setOption("ScaleConversions", true);
		setPixel(5, 5, 250);
	}
	if (depth == "16-bit") setPixel(5, 5, 3000);
	if (depth == "32-bit") {
		run("32-bit");
		setPixel(5, 5, 3000.5);
	}
	run("Select None");
	resetMinAndMax();
}
function Cut(option) {
	setAutoThreshold(option);
	getThreshold(lo, hi);
	resetThreshold();
	return lo;
}
// at 8-bit every method cuts one grey level lower
methods = getList("threshold.methods");
Made("8-bit");
lower = 0;
for (m = 0; m < methods.length; m++) {
	option = methods[m] + " dark no-reset";
	a = Cut(option);
	option = methods[m] + " dark no-reset 16-bit";
	b = Cut(option);
	if (a - b == 1) lower++;
}
n = methods.length;
Same(lower, n);
close();
// with dark, the lower bound is the dim side's own top level
newImage("Levels", "8-bit black", 40, 40, 1);
run("Set...", "value=100");
makeRectangle(10, 0, 10, 40);  run("Set...", "value=110");
makeRectangle(20, 0, 10, 40);  run("Set...", "value=200");
makeRectangle(30, 0, 10, 40);  run("Set...", "value=210");
run("Select None");
setMinAndMax(100, 210);
c = Cut("Otsu dark no-reset");         Same(c, 111);
c = Cut("Otsu dark no-reset 16-bit");  Same(c, 110);
setOption("ScaleConversions", false);
run("16-bit");
setOption("ScaleConversions", true);
setMinAndMax(100, 210);
c = Cut("Otsu dark no-reset 16-bit");  Same(c, 110);
close();
// at 32-bit Otsu cuts one bin lower, and keeps 256 bins
Made("32-bit");
getMinAndMax(lo, hi);
a = Cut("Otsu dark no-reset");
b = Cut("Otsu dark no-reset 16-bit");
step = d2s((a - b) / ((hi - lo) / 256), 2);
Same(step, "1.00");
close();
// at 16-bit the plain form follows the display range and the 16-bit one does not
Made("16-bit");
getRawStatistics(n, mean, lo, hi);
plain = "";  wide = "";
ranges = newArray(lo, hi, 0, 100, 0, 65535);
for (r = 0; r < 6; r += 2) {
	setMinAndMax(ranges[r], ranges[r + 1]);
	plain = plain + Cut("Otsu dark no-reset") + " ";
	setMinAndMax(ranges[r], ranges[r + 1]);
	wide = wide + Cut("Otsu dark no-reset 16-bit") + " ";
}
Same(plain, "133 93 257 ");
Same(wide, "129 129 129 ");
// its upper bound is 255 when every pixel it read is under 256
makeRectangle(40, 40, 200, 200);
setAutoThreshold("Otsu dark no-reset 16-bit");
getThreshold(c, top);
Same(top, 255);
setAutoThreshold("Otsu dark no-reset");
getThreshold(c, top);
Same(top, 65535);

//// setautothreshold-is-scoped-by-a-selection-image-wide-across-slices-and-dark-selects-the-bright-side
setOption("BlackBackground", true);
function Cut(method) { setAutoThreshold(method); getThreshold(lo, hi); return "" + lo + ".." + hi; }
// two values, 100 and 200: Otsu keeps the dark side, Otsu dark the bright one,
// and on two values every method cuts just below the upper one
newImage("o", "8-bit black", 100, 100, 1);
setColor(100);  fillRect(0, 0, 100, 100);
setColor(200);  fillRect(0, 0, 40, 100);
s = Cut("Otsu");            Same(s, "0..199");
s = Cut("Otsu dark");       Same(s, "200..255");
methods = getList("threshold.methods");
for (i = 0; i < methods.length; i++) {
	md = "" + methods[i] + " dark";
	s = "" + methods[i] + " " + Cut(md);
	wanted = "" + methods[i] + " 200..255";
	Same(s, wanted);
}
// a selection: the cut is the one its pixels alone give. Left half: 20, with
// 400 px of 60 and 900 of 120; right half: 0
newImage("s", "8-bit black", 100, 100, 1);
setColor(20);   fillRect(0, 0, 50, 100);
setColor(60);   fillRect(0, 0, 50, 8);
setColor(120);  fillRect(0, 50, 50, 18);
makeRectangle(0, 0, 50, 100);
inside = Cut("Otsu dark");
run("Duplicate...", "title=crop");
alone = Cut("Otsu dark");
close("crop");
selectImage("s");
run("Select None");
whole = Cut("Otsu dark");
// the whole image cuts elsewhere
s = inside + " " + alone + " " + whole;   Same(s, "61..255 61..255 21..255");
// a stack: the cut set on slice 1 (20 and 100) is the one slice 2 (120 and 220) reads
newImage("st", "8-bit black", 50, 50, 2);
setSlice(1);  setColor(20);   fillRect(0, 0, 50, 50);  setColor(100);  fillRect(0, 0, 20, 50);
setSlice(2);  setColor(120);  fillRect(0, 0, 50, 50);  setColor(220);  fillRect(0, 0, 20, 50);
own = Cut("Otsu dark");     Same(own, "220..255");
setSlice(1);
one = Cut("Otsu dark");     Same(one, "100..255");
setSlice(2);
getThreshold(lo, hi);
s = "" + lo + ".." + hi;    Same(s, one);
// and Convert to Mask applies it to every slice: slice 2 is all foreground,
// where its own cut would keep 40%
run("Convert to Mask", "method=Otsu background=Dark black");
setSlice(2);
getRawStatistics(n, mean);  Same(mean, 255);

//// a-misspelled-setautothreshold-method-neither-aborts-nor-falls-back
setOption("BlackBackground", true);
newImage("typo", "8-bit black", 100, 100, 1);
setColor(40);  fillRect(0, 0, 100, 100);
setColor(200); fillRect(0, 0, 60, 60);
setColor(120); fillRect(60, 0, 40, 40);
setColor(60);  fillRect(0, 60, 50, 40);
run("Duplicate...", "title=none");
run("Duplicate...", "title=meant");
selectImage("typo");
said = Printed('setAutoThreshold("Triangel dark");');
selectImage("typo");
getThreshold(lo, hi);
s = "" + lo + " " + hi;     Same(s, "-1 -1");
logged = indexOf(said, 'Invalid method ("Triangel")') >= 0;
Same(logged, 1);
run("Convert to Mask");
selectImage("none");
run("Convert to Mask");
imageCalculator("Difference create", "typo", "none");
getRawStatistics(n, mean, min, max);
Same(max, 0);
// a control: the method it meant makes another mask
selectImage("meant");
setAutoThreshold("Triangle dark");
run("Convert to Mask");
imageCalculator("Difference create", "meant", "none");
getRawStatistics(n, mean, min, max);
Same(max, 255);

//// convert-to-mask-uses-a-threshold-already-set-and-auto-thresholds-when-none-is
// background 40, patches of 60 / 120 / 200 covering 2000 / 1600 / 3600 px
setOption("BlackBackground", true);
newImage("f", "8-bit black", 100, 100, 1);
setColor(40);  fillRect(0, 0, 100, 100);
setColor(200); fillRect(0, 0, 60, 60);
setColor(120); fillRect(60, 0, 40, 40);
setColor(60);  fillRect(0, 60, 50, 40);
cuts = newArray(50, 100, 150);
got = "";
for (i = 0; i < 3; i++) {
	selectImage("f");
	run("Duplicate...", "title=m");
	setThreshold(cuts[i], 255);
	run("Convert to Mask");
	getHistogram(v, c, 256);
	got = got + " " + c[255];
	close("m");
}
Same(got, " 7200 5200 3600");
// none set: not a cut at 128, which keeps 3600 px (or 6400, the dark side)
selectImage("f");
resetThreshold();
run("Convert to Mask");
getHistogram(v, c, 256);
fixed = 0;
if (c[255] == 3600) fixed = 1;
if (c[255] == 6400) fixed = 1;
Same(fixed, 0);
binary = c[0] + c[255];
Same(binary, 10000);

//// at-8-bit-a-fractional-lower-threshold-rounds-up
setOption("BlackBackground", true);
lowers = newArray(64.75, 64.25);
for (i = 0; i < 2; i++) {
	newImage("g", "8-bit black", 4, 1, 1);
	for (x = 0; x < 4; x++) setPixel(x, 0, 63 + x);
	setThreshold(lowers[i], 255);
	run("Convert to Mask");
	got = "" + getPixel(0, 0) + " " + getPixel(1, 0) + " " + getPixel(2, 0) + " " + getPixel(3, 0);
	Same(got, "0 0 255 255");
	close("g");
}
// the colour model a window draws from marks from (int) lower: 64 shows red, and the mask drops it
newImage("o", "8-bit black", 4, 1, 1);
setThreshold(64.75, 255);
red = eval("script", "var cm = Packages.ij.IJ.getImage().getProcessor().getCurrentColorModel();"
	+ "'' + cm.getRed(63) + ',' + cm.getGreen(63) + ' ' + cm.getRed(64) + ',' + cm.getGreen(64);");
Same(red, "63,63 255,0");

//// at-16-bit-setthreshold-rounds-its-bounds-to-whole-numbers-at-32-bit-convert-to-mask-compares-floats
// pixels 99, 100, 101. (float) 100.0000001 is 100, (float) 100.4 is not; at
// 16-bit each bound is rounded to the nearest whole number, half up
function Cut(type, cut) {
	newImage("h", type + " black", 3, 1, 1);
	for (x = 0; x < 3; x++) setPixel(x, 0, 99 + x);
	setThreshold(cut, 1e30);
	getThreshold(lo, hi);
	run("Convert to Mask");
	out = type + " " + d2s(cut, 7) + " stored as " + d2s(lo, 7) + ", keeps " + getPixel(0, 0) + " " + getPixel(1, 0) + " " + getPixel(2, 0);
	close("h");
	return out;
}
setOption("BlackBackground", true);
s = Cut("32-bit", 100.0000001);   Same(s, "32-bit 100.0000001 stored as 100.0000001, keeps 0 255 255");
s = Cut("32-bit", 100.4);         Same(s, "32-bit 100.4000000 stored as 100.4000000, keeps 0 0 255");
s = Cut("16-bit", 100.0000001);   Same(s, "16-bit 100.0000001 stored as 100.0000000, keeps 0 255 255");
s = Cut("16-bit", 100.4);         Same(s, "16-bit 100.4000000 stored as 100.0000000, keeps 0 255 255");
s = Cut("16-bit", 100.5);         Same(s, "16-bit 100.5000000 stored as 101.0000000, keeps 0 0 255");
// the upper bound too
newImage("u", "16-bit black", 3, 1, 1);
for (i = 0; i < 3; i++) setPixel(i, 0, 99 + i);
setThreshold(0, 100.6);
getThreshold(lo, hi);
Same(hi, 101);

//// one-histogram-predicts-every-threshold-on-a-32-bit-image-except-at-a-pixel-on-the-cut
// every cut from -2 to 3 in steps of 0.1, each on a bin edge of 5120 bins over
// -256..256: values off every cut (shift 0.025), then values on them (shift 0,
// each pixel the float nearest its cut)
m = "cuts mispredicted:" + Misses(0.025);
Same(m, "cuts mispredicted:");
// the entry: with pixels on the cuts, 20 of the 51 are mispredicted
m = "cuts mispredicted:" + Misses(0);
Same(m, "cuts mispredicted: -1.7 -1.6 -1.2 -1.1 -0.8 -0.6 -0.4 -0.3 -0.2 -0.1 0.7 0.9 1.3 1.4 1.8 1.9 2.1 2.3 2.6 2.8");
// why: the float nearest 0.7 is binned below 0.7's bin, 2567, and the threshold keeps it
setOption("BlackBackground", true);
newImage("one", "32-bit black", 1, 1, 1);
setPixel(0, 0, 0.7);
getHistogram(v, c, 5120, -256, 256);
setThreshold(0.7, 1e30);
run("Convert to Mask");
s = "bin 2566 " + c[2566] + ", bin 2567 " + c[2567] + ", mask " + getPixel(0, 0);
Same(s, "bin 2566 1, bin 2567 0, mask 255");
function Misses(shift) {
	newImage("p", "32-bit black", 40, 40, 1);
	for (y = 0; y < 40; y++) for (x = 0; x < 40; x++) setPixel(x, y, -2 + shift + 0.05 * ((x * 7 + y * 13) % 100));
	// outside the selection every value is 9: a count that ignored it would show
	setColor(9);
	fillRect(0, 0, 40, 5);
	makeRectangle(5, 5, 30, 30);
	getHistogram(v, c, 5120, -256, 256);
	out = "";
	for (k = -20; k <= 30; k++) {
		pred = 0;
		for (i = 2560 + k; i < 5120; i++) pred = pred + c[i];
		run("Select None");
		run("Duplicate...", "title=m");
		setThreshold(k / 10, 1e30);
		run("Convert to Mask");
		makeRectangle(5, 5, 30, 30);
		getHistogram(v2, c2, 256);
		if (pred != c2[255]) out = out + " " + d2s(k / 10, 1);
		close("m");
		selectImage("p");
	}
	close("p");
	return out;
}

//// a-threshold-multiplier-acts-only-where-the-histogram-has-content-between-the-old-cut-and-the-new
// a background of 20 with 400 px of 60 and 900 of 120, and n px of a level g
setOption("BlackBackground", true);
function Field(g, n) {
	newImage("m", "8-bit black", 100, 100, 1);
	setColor(20);   fillRect(0, 0, 100, 100);
	setColor(60);   fillRect(0, 0, 40, 10);
	setColor(120);  fillRect(0, 10, 90, 10);
	if (n > 0) { setColor(g); fillRect(0, 20, 100, n / 100); }
	setAutoThreshold("Otsu dark");
	getThreshold(lo, hi);
	return lo;
}
function Kept(cut) {
	selectImage("m");
	run("Duplicate...", "title=k");
	setThreshold(cut, 255);
	run("Convert to Mask");
	getHistogram(v, c, 256);
	close("k");
	return c[255];
}
// Otsu dark cuts at 61; 1.5 times it, 91.5, is in the empty gap below 120
t = Field(0, 0);    Same(t, 61);
a = Kept(t);  b = Kept(1.5 * t);
s = "" + a + " " + b;       Same(s, "900 900");
close("m");
// 400 px at 75 fill the gap and leave the cut where it was: now 1.5 drops them
t = Field(75, 400); Same(t, 61);
a = Kept(t);  b = Kept(1.5 * t);
s = "" + a + " " + b;       Same(s, "1300 900");
close("m");
// filling the gap can move the cut itself: 400 px at 65 take it to 66, 1500 at 75 to 21
t = Field(65, 400);     Same(t, 66);
close("m");
t = Field(75, 1500);    Same(t, 21);

//// despeckle-on-a-mask-is-a-3-3-majority-filter-smooth-then-convert-to-mask-is-one-only-at-a-cut-of-128
// random masks of four densities, against a filter written out, away from the
// edges: Keeps(src, w, lo, hi) is 1 when the image is lit exactly where lo to hi
// of the pixel's 3x3 neighbourhood in src are lit; a majority is 5 to 9
setOption("BlackBackground", true);
function Keeps(src, w, lo, hi) {
	for (iy = 1; iy < w - 1; iy++) for (ix = 1; ix < w - 1; ix++) {
		lit = 0;
		for (dy = -1; dy <= 1; dy++) for (dx = -1; dx <= 1; dx++) if (src[(iy + dy) * w + ix + dx] > 0) lit++;
		want = 0;
		if (lit >= lo && lit <= hi) want = 255;
		if (getPixel(ix, iy) != want) return 0;
	}
	return 1;
}
W = 40;
density = newArray(0.15, 0.3, 0.5, 0.7);
// what Convert to Mask kept with no cut set: 2 or more lit, 3, 4, and 5 or fewer
lows = newArray(2, 3, 4, 0);
highs = newArray(9, 9, 9, 5);
for (j = 0; j < 4; j++) {
	random("seed", j + 1);
	newImage("r", "8-bit black", W, W, 1);
	src = newArray(W * W);
	for (y = 0; y < W; y++) for (x = 0; x < W; x++) {
		src[y * W + x] = 0;
		if (random() < density[j]) src[y * W + x] = 255;
		setPixel(x, y, src[y * W + x]);
	}
	m = Keeps(src, W, 5, 9);    Same(m, 0);
	run("Duplicate...", "title=d");
	run("Despeckle");
	m = Keeps(src, W, 5, 9);    Same(m, 1);
	close("d");
	selectImage("r");
	run("Duplicate...", "title=s");
	run("Smooth");
	setThreshold(128, 255);
	run("Convert to Mask");
	m = Keeps(src, W, 5, 9);    Same(m, 1);
	close("s");
	// with no cut set, Convert to Mask picks its own on the smoothed values,
	// 0 28 57 85 113 142 ... for 0 1 2 3 4 5 ... lit of 9
	selectImage("r");
	run("Duplicate...", "title=a");
	run("Smooth");
	run("Convert to Mask");
	m = Keeps(src, W, 5, 9);    Same(m, 0);
	m = Keeps(src, W, lows[j], highs[j]);
	s = "at " + density[j] + " keeps " + lows[j] + ".." + highs[j] + " lit: " + m;
	wanted = "at " + density[j] + " keeps " + lows[j] + ".." + highs[j] + " lit: 1";
	Same(s, wanted);
	close("a");
	close("r");
}
// a one-pixel hole filled, and two squares a pixel apart welded
newImage("g", "8-bit black", 40, 20, 1);
setColor(255);  fillRect(5, 5, 10, 10);  fillRect(16, 5, 10, 10);  fillRect(30, 5, 8, 8);
setColor(0);    fillRect(33, 8, 1, 1);
run("Despeckle");
s = "" + getPixel(15, 10) + " " + getPixel(33, 8);    Same(s, "255 255");

//// imagecalculator-is-exact-set-algebra-on-0-255-masks
setBatchMode(true);
// two 10000 px squares overlapping in 2500 px
newImage("A", "8-bit black", 300, 300, 1);
setColor(255);
fillRect(0, 0, 100, 100);
newImage("B", "8-bit black", 300, 300, 1);
setColor(255);
fillRect(50, 50, 100, 100);
// each result: its 255 count, and its 255s and 0s together (every pixel)
r = On("AND create");       Same(r, "2500 90000");
r = On("OR create");        Same(r, "17500 90000");
r = On("Subtract create");  Same(r, "7500 90000");
r = On("XOR create");       Same(r, "15000 90000");
// Subtract clamps at 0 where B alone is set, and operand order matters
imageCalculator("Subtract create", "A", "B");
v = getPixel(120, 120);
Same(v, 0);
imageCalculator("Subtract create", "B", "A");
v = getPixel(120, 120);
Same(v, 255);
// with create the sources are untouched
selectImage("A");
getHistogram(v, counts, 256);
Same(counts[255], 10000);
// an inverting LUT changes nothing
run("Invert LUT");
r = On("AND create");       Same(r, "2500 90000");
// without create A is overwritten and no image is made; titles address the named images, not the current one
newImage("C", "8-bit black", 300, 300, 1);
n0 = nImages;
imageCalculator("AND", "A", "B");
Same(nImages, n0);
selectImage("C");
getRawStatistics(n, mean, min, max);
Same(max, 0);
selectImage("A");
getHistogram(v, counts, 256);
Same(counts[255], 2500);
function On(op) {
	imageCalculator(op, "A", "B");
	getHistogram(v, counts, 256);
	close();
	both = counts[255] + counts[0];
	return "" + counts[255] + " " + both;
}

//// imagecalculator-on-images-of-different-sizes-does-not-abort
setBatchMode(true);
newImage("big", "8-bit white", 200, 200, 1);
newImage("small", "8-bit black", 100, 100, 1);
imageCalculator("AND create", "big", "small");
imageCalculator("AND", "big", "small");
// only the overlap is computed, and the rest of the first operand is left as it was
selectImage("big");
v = getPixel(50, 50);
Same(v, 0);
v = getPixel(150, 150);
Same(v, 255);

//// imagecalculator-subtract-create-clamps-in-the-first-operand-s-type-write-32-bit-for-a-signed-difference
setBatchMode(true);
newImage("Pre", "16-bit black", 50, 50, 1);
run("Set...", "value=1000");
run("Duplicate...", "title=Pre32");
run("32-bit");
newImage("Post", "16-bit black", 50, 50, 1);
run("Set...", "value=1000");
makeRectangle(10, 10, 10, 10);
run("Set...", "value=200");
run("Select None");
// each result: its bit depth, its maximum, the patch, the background
r = Calc("Subtract create 32-bit", "Post", "Pre");  Same(r, "32 0 -800 0");
r = Calc("Subtract create", "Post", "Pre");         Same(r, "16 0 0 0");
r = Calc("Subtract create", "Pre", "Post");         Same(r, "16 800 800 0");
// the first operand's type, whatever the second's
r = Calc("Subtract create", "Post", "Pre32");       Same(r, "16 0 0 0");
r = Calc("Subtract create", "Pre32", "Post");       Same(r, "32 800 800 0");
// Difference is symmetric and needs no flag
r = Calc("Difference create", "Post", "Pre");       Same(r, "16 800 800 0");
r = Calc("Difference create", "Pre", "Post");       Same(r, "16 800 800 0");
function Calc(op, a, b) {
	imageCalculator(op, a, b);
	getRawStatistics(n, mean, min, max);
	res = "" + bitDepth() + " " + max + " " + getPixel(15, 15) + " " + getPixel(40, 40);
	close();
	return res;
}

//// a-local-adaptive-threshold-is-a-gaussian-blurred-32-bit-copy-subtracted-at-opencv-s-sigma
setOption("BlackBackground", true);
// 32-bit before the subtract: 8-bit clamps a negative difference at 0
newImage("a", "8-bit black", 1, 1, 1);
setPixel(0, 0, 10);
newImage("b", "8-bit black", 1, 1, 1);
setPixel(0, 0, 30);
imageCalculator("Subtract create", "a", "b");
v = getPixel(0, 0);
Same(v, 0);
imageCalculator("Subtract create 32-bit", "a", "b");
v = getPixel(0, 0);
Same(v, -20);
// OpenCV's Gaussian local mean, written out: a block x block kernel at
// sigma 0.3 * ((block - 1) * 0.5 - 1) + 0.8, the border replicated
W = 40;
block = 21;
sigma = 0.3 * ((block - 1) * 0.5 - 1) + 0.8;
Same(sigma, 3.5);
r = 10;
random("seed", 7);
newImage("img", "32-bit black", W, W, 1);
src = newArray(W * W);
for (y = 0; y < W; y++) for (x = 0; x < W; x++) {
	v = 30 + x + 3 * random("gaussian");
	if ((x % 10 - 5) * (x % 10 - 5) + (y % 10 - 5) * (y % 10 - 5) < 2 + x / 4) v = v + 50;
	src[y * W + x] = round(v);
	setPixel(x, y, src[y * W + x]);
}
k = newArray(block);
ksum = 0;
for (i = 0; i < block; i++) {
	k[i] = exp(-(i - r) * (i - r) / (2 * sigma * sigma));
	ksum = ksum + k[i];
}
row = newArray(W * W);
for (y = 0; y < W; y++) for (x = 0; x < W; x++) {
	s = 0;
	for (i = 0; i < block; i++) s = s + k[i] * src[y * W + minOf(W - 1, maxOf(0, x + i - r))];
	row[y * W + x] = s / ksum;
}
// "cv" holds the image minus that mean
newImage("cv", "32-bit black", W, W, 1);
for (y = 0; y < W; y++) for (x = 0; x < W; x++) {
	s = 0;
	for (i = 0; i < block; i++) s = s + k[i] * row[minOf(W - 1, maxOf(0, y + i - r)) * W + x];
	setPixel(x, y, src[y * W + x] - s / ksum);
}
// the route at OpenCV's sigma reproduces it; at block / 2 it does not
d = Dice(sigma);
ok = d >= 0.99;
Same(ok, 1);
d = Dice(block / 2);
ok = d < 0.99;
Same(ok, 1);
function Dice(sg) {
	selectImage("img");
	run("Duplicate...", "title=bl");
	run("Gaussian Blur...", "sigma=" + sg);
	imageCalculator("Subtract create 32-bit", "img", "bl");
	rename("route");
	setThreshold(0, 1e30);
	run("Convert to Mask");
	selectImage("cv");
	run("Duplicate...", "title=ref");
	setThreshold(0, 1e30);
	run("Convert to Mask");
	imageCalculator("AND create", "route", "ref");
	getHistogram(v, both, 256);
	selectImage("route");
	getHistogram(v, c1, 256);
	selectImage("ref");
	getHistogram(v, c2, 256);
	close("bl"); close("route"); close("ref"); close("Result of route");
	return 2 * both[255] / (c1[255] + c2[255]);
}

//// gaussian-blur-under-sigma-0-7-px-does-not-deliver-its-sigma
// an impulse of 1000 at (32, 32): the spread about it on x, and the total
asked = newArray(0.2, 0.3, 0.35, 0.4, 0.5, 0.6, 0.7, 0.8, 1.0, 1.5, 2.0);
got = "";
for (i = 0; i < asked.length; i++) {
	newImage("imp", "32-bit black", 64, 64, 1);
	setPixel(32, 32, 1000);
	run("Gaussian Blur...", "sigma=" + asked[i]);
	s = 0;
	m2 = 0;
	for (y = 0; y < 64; y++) for (x = 0; x < 64; x++) {
		v = getPixel(x, y);
		s = s + v;
		m2 = m2 + v * (x - 32) * (x - 32);
	}
	close("imp");
	total = d2s(s, 2);
	Same(total, "1000.00");
	delivered = sqrt(m2 / s);
	if (asked[i] < 0.7) got = got + " " + d2s(delivered, 3);
	else {
		within = abs(delivered / asked[i] - 1) <= 0.002;
		Same(within, 1);
	}
}
Same(got, " 0.003 0.088 0.181 0.284 0.464 0.593");
// why: the kernel is exp(-x^2 / (2 sigma^2)) at whole pixels, with no correction
// under a radius of 4 px. At 0.35 the weight at 1 px is 0.017 of the centre's,
// and the weights 0.017, 1, 0.017 have a variance of 0.033
newImage("imp", "32-bit black", 64, 64, 1);
setPixel(32, 32, 1000);
run("Gaussian Blur...", "sigma=0.35");
w1 = getPixel(33, 32) / getPixel(32, 32);
s = d2s(w1, 5);
want = d2s(exp(-0.5 / (0.35 * 0.35)), 5);
Same(s, want);
s = d2s(w1, 3) + " " + d2s(2 * w1 / (1 + 2 * w1), 3);     Same(s, "0.017 0.033");

//// run-mean-radius-0-is-a-5-pixel-cross-not-the-identity-so-are-median-minimum-maximum-and-variance
// each filter at radius 0 against the pixel and its four edge neighbours, edges repeated
function At(x, y) {
	x = minOf(maxOf(x, 0), 23);
	y = minOf(maxOf(y, 0), 23);
	return getPixel(x, y);
}
function Cross(kind, x, y) {
	v = newArray(At(x, y), At(x - 1, y), At(x + 1, y), At(x, y - 1), At(x, y + 1));
	Array.getStatistics(v, lo, hi, mean, sd);
	if (kind == "Mean") return mean;
	if (kind == "Minimum") return lo;
	if (kind == "Maximum") return hi;
	if (kind == "Variance") return sd * sd * 4 / 5;
	Array.sort(v);
	return v[2];
}
random("seed", 246);
newImage("src", "32-bit black", 24, 24, 1);
for (y = 0; y < 24; y++) for (x = 0; x < 24; x++) setPixel(x, y, random());
kinds = newArray("Mean", "Median", "Minimum", "Maximum", "Variance");
got = "";
for (k = 0; k < kinds.length; k++) {
	selectImage("src");
	want = newArray(576);
	for (y = 0; y < 24; y++) for (x = 0; x < 24; x++) want[x + 24 * y] = Cross(kinds[k], x, y);
	run("Duplicate...", "title=f");
	run(kinds[k] + "...", "radius=0");
	off = 0;
	for (y = 0; y < 24; y++) for (x = 0; x < 24; x++) if (abs(getPixel(x, y) - want[x + 24 * y]) > 1e-5) off++;
	close("f");
	got = got + kinds[k] + " " + off + ", ";
}
Same(got, "Mean 0, Median 0, Minimum 0, Maximum 0, Variance 0, ");
// any radius under 1 is the same cross, and radius 1 is the 3 x 3 square
selectImage("src");
run("Duplicate...", "title=half");
run("Mean...", "radius=0.5");
a = getPixel(10, 10);
close("half");
selectImage("src");
want = Cross("Mean", 10, 10);
ok = abs(a - want) < 1e-6;
Same(ok, 1);
s = 0;
for (y = 9; y <= 11; y++) for (x = 9; x <= 11; x++) s = s + getPixel(x, y);
run("Duplicate...", "title=one");
run("Mean...", "radius=1");
ok = abs(getPixel(10, 10) - s / 9) < 1e-6;
Same(ok, 1);

//// distance-map-counts-the-outside-of-the-frame-as-foreground
// a 10 px strip along the left edge, Distance Map's output a 32-bit image
run("Options...", "iterations=1 count=1 black edm=32-bit");
newImage("strip", "8-bit black", 40, 40, 1);
makeRectangle(0, 0, 10, 40);
run("Set...", "value=255");
run("Select None");
run("Distance Map");
t = getTitle();
Same(t, "EDM of strip");
v = getPixel(0, 20);  Same(v, 10);
v = getPixel(9, 20);  Same(v, 1);
close();
// Pad edges when eroding changes nothing
run("Options...", "iterations=1 count=1 black pad edm=32-bit");
selectImage("strip");
run("Distance Map");
v = getPixel(0, 20);  Same(v, 10);
close();
// padded with one pixel of background, then cropped back, the edge pixel reads 1
run("Options...", "iterations=1 count=1 black edm=32-bit");
selectImage("strip");
run("Canvas Size...", "width=42 height=42 position=Center zero");
run("Distance Map");
selectImage("EDM of strip");
makeRectangle(1, 1, 40, 40);
run("Crop");
v = getPixel(0, 20);  Same(v, 1);
// the title is the source's up to its first space
newImage("p246 pairs", "8-bit black", 20, 20, 1);
makeRectangle(5, 5, 10, 10);
run("Set...", "value=255");
run("Select None");
run("Distance Map");
t = getTitle();
Same(t, "EDM of p246");
run("Options...", "iterations=1 count=1 black edm=Overwrite");
// with a file extension, the extension and every space are taken out
run("Options...", "iterations=1 count=1 black edm=32-bit");
newImage("p246 pairs.tif", "8-bit black", 20, 20, 1);
makeRectangle(5, 5, 10, 10);
run("Set...", "value=255");
run("Select None");
run("Distance Map");
t = getTitle();
Same(t, "EDM of p246pairs");
run("Options...", "iterations=1 count=1 black edm=Overwrite");

//// distance-map-is-exact-to-13-px-from-the-background-past-that-a-few-pixels-come-out-long
// discs up to 130 px and a 140 x 110 rectangle clear of the frame, against a brute-force
// distance to the nearest background pixel, computed in script for speed
run("Options...", "iterations=1 count=1 black edm=32-bit");
newImage("m", "8-bit black", 320, 320, 1);
setColor(255);
fillOval(20, 20, 130, 130);
fillOval(170, 30, 130, 90);
fillRect(30, 180, 140, 110);
fillOval(185, 150, 115, 150);
makePolygon(160, 140, 200, 130, 180, 175);
fill();
run("Select None");
run("Distance Map");
run("Options...", "iterations=1 count=1 black edm=Overwrite");
r = eval("script", ""
	+ "var W = Packages.ij.WindowManager;"
	+ "var m = W.getImage('m').getProcessor(), e = W.getImage('EDM of m').getProcessor();"
	+ "var w = m.getWidth(), h = m.getHeight(), bx = [], by = [], x, y, i;"
	+ "for (y = 1; y < h - 1; y++) for (x = 1; x < w - 1; x++)"
	+ "  if (m.get(x, y) == 0 && m.get(x - 1, y) + m.get(x + 1, y) + m.get(x, y - 1) + m.get(x, y + 1) > 0) { bx.push(x); by.push(y); }"
	+ "var under = 0, off = 0, past = 0, long = 0, short = 0, worst = 0;"
	+ "for (y = 0; y < h; y++) for (x = 0; x < w; x++) {"
	+ "  if (m.get(x, y) == 0) continue;"
	+ "  var best = 1e9;"
	+ "  for (i = 0; i < bx.length; i++) { var d = (x - bx[i]) * (x - bx[i]) + (y - by[i]) * (y - by[i]); if (d < best) best = d; }"
	+ "  var exact = Math.sqrt(best), v = e.getf(x, y);"
	+ "  if (exact < 13) { under++; if (Math.abs(v - exact) > 1e-4) off++; }"
	+ "  else { past++; if (v > exact + 1e-4) long++; if (v < exact - 1e-4) short++; worst = Math.max(worst, v - exact); }"
	+ "}"
	+ "under + ' ' + off + ' ' + past + ' ' + long + ' ' + short + ' ' + worst;");
v = split(r, " ");
Same(v[1], "0");
Same(v[4], "0");
long = parseFloat(v[3]);
past = parseFloat(v[2]);
some = long > 0;
Same(some, 1);
few = long / past < 0.01;
Same(few, 1);
small = parseFloat(v[5]) < 0.05;
Same(small, 1);

//// find-maxima-treats-a-32-bit-image-titled-edm-of-as-a-distance-map
// the same 32-bit pixels under four titles: only "EDM of ..." changes the maxima
function Count(title) {
	selectImage("field");
	run("Duplicate...", "title=[" + title + "]");
	run("Find Maxima...", "prominence=0.1 output=[Point Selection]");
	getSelectionCoordinates(xs, ys);
	n = xs.length;
	close();
	return n;
}
random("seed", 246);
newImage("field", "32-bit black", 128, 128, 1);
for (y = 0; y < 128; y++) for (x = 0; x < 128; x++) setPixel(x, y, random());
run("Gaussian Blur...", "sigma=2");
resetMinAndMax();
edm = Count("EDM of field");
other = Count("field copy");
nospace = Count("EDM offield");
lower = Count("edm of field");
moved = edm != other;
Same(moved, 1);
Same(nospace, other);
Same(lower, other);

//// on-one-value-everywhere-setautothreshold-returns-that-value-as-the-cut-and-every-pixel-passes-it
//The cut, and whether every pixel passes it (all), none does, or it is not set
function Cut(type, value, options, fitted) {
	newImage("one value", type + " black", 20, 20, 1);
	run("Set...", "value=" + value);
	if (fitted) resetMinAndMax();
	setAutoThreshold(options);
	getThreshold(lo, hi);
	v = getPixel(0, 0);
	close();
	if (lo < 0) return "unset";
	p = "none";
	if (v >= lo) { if (v <= hi) p = "all"; }
	if (lo == value) return "itself " + p;
	return "" + "above " + p;
}
ms = newArray("Otsu", "Triangle", "Default", "Yen", "Li");
bad = "";
for (i = 0; i < 5; i++) {
	m = ms[i];
	s = Cut("16-bit", 900, m + " dark no-reset 16-bit", 1);  if (s != "itself all") bad = bad + "16-bit 900 " + m + " " + s + "; ";
	s = Cut("16-bit", 0, m + " dark no-reset 16-bit", 1);    if (s != "itself all") bad = bad + "16-bit 0 " + m + " " + s + "; ";
	s = Cut("8-bit", 90, m + " dark no-reset", 1);           if (s != "itself all") bad = bad + "8-bit 90 " + m + " " + s + "; ";
	s = Cut("32-bit", 0.5, m + " dark no-reset 16-bit", 1);  if (s != "itself all") bad = bad + "32-bit 0.5 " + m + " " + s + "; ";
	s = Cut("16-bit", 900, m + " dark", 0);                  if (s != "itself all") bad = bad + "16-bit 900 dark " + m + " " + s + "; ";
	s = Cut("16-bit", 0, m + " dark", 0);                    if (s != "unset") bad = bad + "16-bit 0 dark " + m + " " + s + "; ";
	s = Cut("32-bit", 0, m + " dark no-reset 16-bit", 1);    if (s != "unset") bad = bad + "32-bit 0 " + m + " " + s + "; ";
	// 8-bit at 0: Otsu passes it, the others do not
	want = "above none";
	if (i == 0) want = "itself all";
	s = Cut("8-bit", 0, m + " dark no-reset", 1);            if (s != want) bad = bad + "8-bit 0 " + m + " " + s + "; ";
	// a display range wider than the image: a bin above, and none passes
	s = Cut("16-bit", 900, m + " dark no-reset", 0);         if (s != "above none") bad = bad + "16-bit 900 wide " + m + " " + s + "; ";
}
Same(bad, "");
