// IJM Book of Laws tests: Bit depth, histograms and intensity scaling. One check per
// [TESTED] entry, named by the slug of its heading. The format and the
// assertions: run.ijm, lib.ijm.
//
// Each check runs at the bit depth its entry names. The Conversions options
// (scale, weighted) persist between checks, so every check that converts or
// reads an RGB histogram sets them.

//// past-an-image-s-depth-setpixel-and-changevalues-clamp-and-setcolor-aborts
newImage("d", "8-bit black", 6, 1, 1);
changeValues(0, 0, 300);
setPixel(0, 0, 256);  setPixel(1, 0, 300);  setPixel(2, 0, -1);
got = "" + getPixel(0, 0) + " " + getPixel(1, 0) + " " + getPixel(2, 0) + " " + getPixel(3, 0);
Same(got, "255 255 0 255");
newImage("d", "16-bit black", 6, 1, 1);
changeValues(0, 0, 70000);
setPixel(0, 0, 65536);  setPixel(1, 0, 70000);  setPixel(2, 0, -1);
got = "" + getPixel(0, 0) + " " + getPixel(1, 0) + " " + getPixel(2, 0) + " " + getPixel(3, 0);
Same(got, "65535 65535 0 65535");
Fails("newImage(\"s\", \"8-bit black\", 4, 4, 1); Mark(1); setColor(256); Mark(2);", "Argument out of 8-bit range (0-255)");
m = Marks();  Same(m, "1");
Fails("newImage(\"s\", \"16-bit black\", 4, 4, 1); Mark(1); setColor(65536); Mark(2);", "Argument out of 16-bit range (0-65535)");
m = Marks();  Same(m, "1");
Runs("newImage(\"s\", \"16-bit black\", 4, 4, 1); setColor(65535); floodFill(1, 1);");
// floodFill in the colour already there changes nothing, and returns
newImage("f", "16-bit black", 40, 40, 1);
run("Add...", "value=5");
setPixel(1, 1, 9);
setColor(5);
floodFill(10, 10);
got = "" + getPixel(10, 10) + " " + getPixel(1, 1);
Same(got, "5 9");
// 32-bit holds whole numbers exactly only to 2^24
newImage("t", "32-bit black", 2, 1, 1);
setPixel(0, 0, 16777217);  setPixel(1, 0, 16777219);
got = d2s(getPixel(0, 0), 0) + " " + d2s(getPixel(1, 0), 0);
Same(got, "16777216 16777220");
// from a script, ImageProcessor.set and imglib2's integer types wrap; putPixel clamps
js = "var ip = new Packages.ij.process.ShortProcessor(4, 1);"
	+ "ip.set(0, 65536); ip.set(1, 65537); ip.putPixel(2, 0, 65536); ip.setf(3, 65536);"
	+ "var bp = new Packages.ij.process.ByteProcessor(2, 1); bp.set(0, 256); bp.putPixel(1, 0, 256);"
	+ "var r = '' + ip.get(0) + ' ' + ip.get(1) + ' ' + ip.get(2) + ' ' + ip.get(3) + ' | ' + bp.get(0) + ' ' + bp.get(1);"
	+ "var u = new Packages.net.imglib2.type.numeric.integer.UnsignedShortType();"
	+ "u.setReal(65536); r += ' | ' + u.get(); u.setReal(65537); r += ' ' + u.get();"
	+ "u.setInteger(70000); r += ' ' + u.get(); u.setReal(65535.6); r += ' ' + u.get();"
	+ "var b = new Packages.net.imglib2.type.numeric.integer.UnsignedByteType();"
	+ "b.setReal(256); r += ' | ' + b.get(); b.setReal(-1); r += ' ' + b.get(); r;";
got = eval("script", js);
Same(got, "0 1 65535 0 | 0 255 | 0 1 4464 0 | 0 255");
// run("16-bit") is no way down from 32-bit labels: label = x + 1000 y, 100,000 of them
function Labels() {
	newImage("labels", "32-bit black", 1000, 100, 1);
	for (y = 0; y < 100; y++) for (x = 0; x < 1000; x++) setPixel(x, y, x + 1000 * y);
}
function Down() {
	run("16-bit");
	v = "" + getPixel(0, 50) + " " + getPixel(1, 50) + " " + getPixel(999, 99);
	getHistogram(vals, counts, 65536);
	k = 0;
	for (i = 0; i < 65536; i++) if (counts[i] > 0) k++;
	close();
	return v + " " + k;
}
Labels();
got = Down();
Same(got, "65535 65535 65535 2");
Labels();
resetMinAndMax();
got = Down();
Same(got, "32768 32768 65535 65536");
Labels();
setOption("ScaleConversions", false);
got = Down();
setOption("ScaleConversions", true);
Same(got, "50000 50001 65535 65536");

//// run-8-bit-scales-by-the-current-display-range-setminandmax-before-every-conversion
// 16-bit 5000 goes to 8-bit under two display ranges
function To8(hi) { newImage("a", "16-bit black", 4, 4, 1); setPixel(0, 0, 5000); setMinAndMax(0, hi); run("8-bit"); px = getPixel(0, 0); close(); return px; }
run("Conversions...", "scale");
v = To8(5000);    Same(v, 255);
v = To8(10000);   Same(v, 128);

//// set-the-range-and-convert-to-8-bit-to-bake-a-display-range-into-pixels-the-lut-comes-too
// 1000, 2000, 3000 under a 1000..3000 range and a red LUT
function Build() { newImage("b", "16-bit black", 3, 1, 1); setPixel(0, 0, 1000); setPixel(1, 0, 2000); setPixel(2, 0, 3000); run("Red"); setMinAndMax(1000, 3000); }
run("Conversions...", "scale");
Build();
run("8-bit");
s = "" + getPixel(0, 0) + " " + getPixel(1, 0) + " " + getPixel(2, 0);   Same(s, "0 128 255");
getLut(r, g, b);
s = "" + r[255] + " " + g[255] + " " + b[255];   Same(s, "255 0 0");
// Grays first gives the same pixels under a grey LUT
Build();
run("Grays");
run("8-bit");
s = "" + getPixel(0, 0) + " " + getPixel(1, 0) + " " + getPixel(2, 0);   Same(s, "0 128 255");
getLut(r, g, b);
s = "" + r[255] + " " + g[255] + " " + b[255];   Same(s, "255 255 255");

//// setminandmax-stores-an-integer-range-at-16-bit
newImage("a", "16-bit ramp", 64, 64, 1);
setMinAndMax(46.1172, 300.25);
getMinAndMax(lo, hi);
Same(lo, 46);
ok = hi == round(hi);   Same(ok, 1);
// a control: 32-bit keeps the fraction
newImage("b", "32-bit ramp", 64, 64, 1);
setMinAndMax(46.1172, 300.25);
getMinAndMax(lo, hi);
s = d2s(lo, 4);         Same(s, "46.1172");

//// a-gamma-curve-put-in-the-lut-changes-no-pixel-and-is-saved-with-every-copy [windows]
// gamma 0.5: entry 64 of a straight ramp, 64, becomes round(255 * sqrt(64 / 255)) = 128.
// 5000 under a 0..20000 range draws through entry 64. The table runs in batch
// mode, the last part on a composite in a window.
function Curve() {
	getLut(r, g, b);
	for (i = 0; i < 256; i++) {
		k = pow(i / 255, 0.5);
		r[i] = round(r[0] + k * (r[255] - r[0]));
		g[i] = round(g[0] + k * (g[255] - g[0]));
		b[i] = round(b[0] + k * (b[255] - b[0]));
	}
	setLut(r, g, b);
}
function Entry64() { getLut(r, g, b); return maxOf(r[64], maxOf(g[64], b[64])); }
setBatchMode(true);
run("Conversions...", "scale");
newImage("g", "16-bit black", 8, 8, 1);
setPixel(0, 0, 5000);
setMinAndMax(0, 20000);
Curve();
v = getPixel(0, 0);     Same(v, 5000);
getMinAndMax(lo, hi);   Same(hi, 20000);
e = Entry64();          Same(e, 128);
setMinAndMax(0, 10000);
e = Entry64();          Same(e, 128);
getMinAndMax(lo, hi);   Same(hi, 10000);
setMinAndMax(0, 20000);
run("Duplicate...", "title=d");
e = Entry64();          Same(e, 128);
path = getDirectory("temp") + "ijmtest 09 gamma.tif";
saveAs("Tiff", path);
close();
open(path);
e = Entry64();          Same(e, 128);
q = File.delete(path);
// 8-bit carries it, with the pixels scaled linearly; RGB Color bakes it in
selectImage("g");  run("Duplicate...", "title=e");  run("8-bit");
v = getPixel(0, 0);     Same(v, 64);
e = Entry64();          Same(e, 128);
getMinAndMax(lo, hi);   s = "" + lo + " " + hi;   Same(s, "0 255");
selectImage("g");  run("Duplicate...", "title=c");  run("RGB Color");
v = getPixel(0, 0) & 255;   Same(v, 128);
// one channel of a composite: that channel only, every range kept; Z Project carries both
newImage("k", "16-bit composite-mode", 8, 8, 2, 2, 1);
Stack.setChannel(2);  setMinAndMax(0, 2000);
Stack.setChannel(1);  setMinAndMax(0, 1000);
Curve();
e = Entry64();          Same(e, 128);
getMinAndMax(lo, hi);   Same(hi, 1000);
Stack.setChannel(2);
e = Entry64();          Same(e, 64);
getMinAndMax(lo, hi);   Same(hi, 2000);
run("Z Project...", "projection=[Max Intensity]");
Stack.setChannel(1);  e = Entry64();   Same(e, 128);
Stack.setChannel(2);  e = Entry64();   Same(e, 64);
// Merge Channels drops it: the source takes its slot's colour as a straight ramp
newImage("m1", "16-bit black", 8, 8, 1);  Curve();
newImage("m2", "16-bit black", 8, 8, 1);
run("Merge Channels...", "c1=m1 c2=m2 create");
Stack.setChannel(1);
getLut(r, g, b);
s = "" + r[64] + " " + g[64] + " " + b[64];   Same(s, "64 0 0");
// a composite in a window: the curve on channel 1, a redraw, and every range kept
setBatchMode(false);
newImage("w", "16-bit composite-mode", 8, 8, 3, 1, 1);
shown = eval("script", "'' + (Packages.ij.IJ.getImage().getWindow() != null);");
Same(shown, "true");
Stack.setChannel(3);  setMinAndMax(0, 3000);
Stack.setChannel(2);  setMinAndMax(0, 2000);
Stack.setChannel(1);  setMinAndMax(0, 1000);
Curve();
updateDisplay();
s = "";
for (c = 1; c <= 3; c++) { Stack.setChannel(c); getMinAndMax(lo, hi); e = Entry64(); s = s + hi + "/" + e + " "; }
Same(s, "1000/128 2000/64 3000/64 ");

//// gamma-on-8-bit-truncates
newImage("g", "8-bit black", 4, 1, 1);
setPixel(1, 0, 64);  setPixel(2, 0, 128);  setPixel(3, 0, 255);
run("Gamma...", "value=0.5");
s = "" + getPixel(0, 0) + " " + getPixel(1, 0) + " " + getPixel(2, 0) + " " + getPixel(3, 0);
Same(s, "0 127 180 255");

//// gethistogram-is-value-indexed-at-8-bit-and-at-65536-bins-and-scaled-at-16-bit-with-256
// 8-bit, 256 bins: counts[v] is the count at v, and vals[v] is v
newImage("a", "8-bit black", 10, 10, 1);
for (i = 0; i < 5; i++) setPixel(i, 0, 200);
getHistogram(v, c, 256);
s = "" + c[200] + " " + v[200];     Same(s, "5 200");
// 8-bit, 64 bins: accepted, and rescaled, every pixel still counted
getHistogram(v, c, 64);
n = c.length;
total = 0;
for (i = 0; i < n; i++) total = total + c[i];
s = "" + n + " " + total;   Same(s, "64 100");
// 16-bit, 256 bins: 0..5 with max 5 spans [0, 6], so label k lands in bin floor(k * 256 / 6)
newImage("L", "16-bit black", 6, 1, 1);
for (k = 1; k <= 5; k++) setPixel(k, 0, k);
getHistogram(v, c, 256);
s = "" + c[42] + " " + c[85] + " " + c[128] + " " + c[170] + " " + c[213];     Same(s, "1 1 1 1 1");
// the entry: vals[i] lags the intensity bin i holds by i / 256; bin 213 holds 5,
// and vals[213] is 213 * 5 / 256
s = "vals[213] " + d2s(v[213], 2);     Same(s, "vals[213] 4.16");
// 16-bit, 65536 bins: value-indexed, and vals[] is not returned
getHistogram(v2, c2, 65536);
s = "" + c2[1] + " " + c2[2] + " " + c2[3] + " " + c2[4] + " " + c2[5];     Same(s, "1 1 1 1 1");
Fails('newImage("L", "16-bit black", 6, 1, 1); getHistogram(v, c, 65536); x = v[5];', "Array expected");
// RGB, 256 bins: value-indexed over the grey conversion, (30 + 60 + 90) / 3 = 60
run("Conversions...", "scale");
newImage("rgb", "RGB black", 4, 4, 1);
setPixel(0, 0, (30 << 16) + (60 << 8) + 90);
getHistogram(v, c, 256);
s = "" + c[60] + " " + c[0];     Same(s, "1 15");

//// at-16-bit-a-width-read-off-a-256-bin-histogram-is-a-function-of-the-maximum
// the same background, 100..119 ten times each, alone and with one pixel at 5219:
// it spans 20 bins of 256 in the first and one bin in the second
function Bg(title, speck) { newImage(title, "16-bit black", 20, 10, 1); for (y = 0; y < 10; y++) for (x = 0; x < 20; x++) setPixel(x, y, 100 + x); if (speck > 0) setPixel(0, 0, speck); }
function Bins(nBins) { getHistogram(v, c, nBins); nz = 0; for (i = 0; i < c.length; i++) if (c[i] > 0) nz++; return nz; }
Bg("a", 0);
k = Bins(256);      Same(k, 20);
k = Bins(65536);    Same(k, 20);
Bg("b", 5219);
k = Bins(256);      Same(k, 2);
k = Bins(65536);    Same(k, 21);
// the width is (max - min + 1) / 256 = 20: 5199 lands in bin 254, where (max - min) / 256 would give 255
setPixel(1, 0, 5199);
getHistogram(v, c, 256);
s = "" + c[0] + " " + c[254] + " " + c[255];    Same(s, "198 1 1");

//// the-mode-can-be-the-clip-level-and-then-every-mode-anchored-statistic-inverts
// a 16-bit background of 10000 px on 1000..1098, peaking at 200 px on 1049, and a pile at the clip level 4095
function Build(pile) {
	newImage("f", "16-bit black", 10000 + pile, 1, 1);
	x = 0;
	for (k = -49; k <= 49; k++) for (j = 0; j < 4 * (50 - abs(k)); j++) { setPixel(x, 0, 1049 + k); x++; }
	for (j = 0; j < pile; j++) { setPixel(x, 0, 4095); x++; }
}
function ModeOf(c, lo, hi) { best = lo; for (i = lo; i <= hi; i++) if (c[i] > c[best]) best = i; return best; }
function UpWidth(c, m) { up = 0; while (c[m + up + 1] * 2 >= c[m]) up++; return up; }
// a pile shorter than the tallest background bin leaves the mode in the background
Build(150);
getHistogram(v, c, 65536);
m = ModeOf(c, 0, 65535);    Same(m, 1049);
w = UpWidth(c, m);          Same(w, 25);
// a taller one, 2.4% of the frame, is the mode, and the half width above it is 0
Build(250);
getHistogram(v, c, 65536);
m = ModeOf(c, 0, 65535);    Same(m, 4095);
w = UpWidth(c, m);          Same(w, 0);
// excluding the top value puts the mode back on the background
getRawStatistics(n, mean, min, max);
subMax = max - 1;
while (c[subMax] == 0) subMax--;
m = ModeOf(c, min, subMax); Same(m, 1049);

//// a-percentile-read-from-a-histogram-moves-in-steps-of-range-bins
// 100 to 199, 400 pixels each: the median is 149.5; then one pixel at 60000
function Median() {
	getHistogram(values, counts, 256);
	total = 0;
	for (i = 0; i < 256; i++) total = total + counts[i];
	sum = 0;
	for (i = 0; i < 256; i++) {
		sum = sum + counts[i];
		if (sum >= total / 2) return values[i];
	}
}
newImage("p", "16-bit black", 200, 200, 1);
for (y = 0; y < 200; y++) for (x = 0; x < 200; x++) setPixel(x, y, 100 + (x + 200 * y) % 100);
resetMinAndMax();
m = Median();
near = abs(m - 149.5) < 2;
Same(near, 1);
setPixel(0, 0, 60000);
resetMinAndMax();
m = Median();
far = abs(m - 149.5) > 40;
Same(far, 1);
// the value read is a bin's lower edge, on the grid of range / bins
step = (60000 - 100) / 256;
k = (m - 100) / step;
edge = abs(k - round(k)) < 0.01;
Same(edge, 1);

//// an-rgb-histogram-is-a-gray-histogram-and-its-scale-is-a-preference
// 400 px of pure red, 100 px of (30, 60, 90), the rest black
newImage("rgb", "RGB black", 50, 50, 1);
setColor(255, 0, 0);    fillRect(0, 0, 20, 20);
setColor(30, 60, 90);   fillRect(20, 0, 10, 10);
run("Conversions...", "scale");
getHistogram(v, c, 256);
s = "" + c[85] + " " + c[255] + " " + c[60];    Same(s, "400 0 100");
run("Conversions...", "scale weighted");
getHistogram(v, c, 256);
s = "" + c[76] + " " + c[85];                   Same(s, "400 0");
w = call("ij.process.ColorProcessor.getWeightingFactors");
ok = startsWith(w, "[D@");                      Same(ok, 1);
run("Conversions...", "scale");

//// the-five-argument-gethistogram-aborts-at-8-bit-and-on-rgb
Msg = "16 or 32-bit image required to set histMin and histMax";
Fails('newImage("a", "8-bit black", 8, 8, 1); getHistogram(v, c, 2, 0, 255);', Msg);
Fails('newImage("a", "RGB black", 8, 8, 1); getHistogram(v, c, 2, 0, 255);', Msg);
// at 16- and 32-bit it works, and two bins over [max-1, max] hold the pixels at max in counts[1]
types = newArray("16-bit", "32-bit");
for (t = 0; t < 2; t++) {
	newImage("a", types[t] + " black", 10, 10, 1);
	run("Set...", "value=4999");
	for (i = 0; i < 7; i++) setPixel(i, 0, 5000);
	getRawStatistics(n, mean, min, max);
	getHistogram(v, c, 2, max - 1, max);
	s = "" + c[0] + " " + c[1];     Same(s, "93 7");
}
// at 8-bit the plain form is value-indexed, so counts[max] is the count there
newImage("b", "8-bit black", 10, 10, 1);
run("Set...", "value=199");
for (i = 0; i < 7; i++) setPixel(i, 0, 200);
getHistogram(v, c, 256);
Same(c[200], 7);

//// the-sixth-argument-of-getstatistics-is-not-value-indexed-at-16-bit-getrawstatistics-is
// 16-bit, its minimum above 0: 97 px of 1000, one of 3000 and two of 5000.
// getRawStatistics' is indexed by the value itself, from 0
newImage("a", "16-bit black", 10, 10, 1);
run("Set...", "value=1000");
setPixel(0, 0, 5000);  setPixel(1, 0, 5000);  setPixel(2, 0, 3000);
getRawStatistics(n, mean, min, max, std, hist);
len = hist.length;
s = "" + len + " " + hist[max] + " " + hist[3000] + " " + hist[min] + " " + hist[min - 1];   Same(s, "5001 2 1 97 0");
getStatistics(n, mean, min, max, std, hist);
len = hist.length;
Same(len, 256);
ok = max < len;     Same(ok, 0);
// under 256 the guard passes and reads the wrong bin: 50..200 spread over 256
// bins puts the 3 px of 200 in bin 254, and bin 200 holds the 7 px of 168
newImage("b", "16-bit black", 10, 10, 1);
run("Set...", "value=50");
for (i = 0; i < 7; i++) setPixel(i, 0, 168);
for (i = 0; i < 3; i++) setPixel(i, 1, 200);
getStatistics(n, mean, min, max, std, hist);
s = "" + hist[max] + " " + hist[254];     Same(s, "7 3");
// getRawStatistics' is max + 1 long, here shorter than 256, and past max out of bounds
getRawStatistics(n, mean, min, max, std, hist);
len = hist.length;
s = "" + len + " " + hist[max];     Same(s, "201 3");
Fails('newImage("c", "16-bit black", 4, 4, 1); setPixel(0, 0, 200); getRawStatistics(n, mean, min, max, std, h); x = h[255];', "Index (255) out of 0-200 range");
// 8-bit: both value-indexed, 256 long
newImage("c", "8-bit black", 10, 10, 1);
setPixel(0, 0, 200);
getStatistics(n, mean, min, max, std, hist);
len = hist.length;
s = "" + len + " " + hist[max];     Same(s, "256 1");
getRawStatistics(n, mean, min, max, std, hist);
len = hist.length;
s = "" + len + " " + hist[max];     Same(s, "256 1");

//// bin-a-label-image-with-the-plain-value-indexed-form
// labels 1..5 of 10, 20, 30, 40 and 50 px on 50 px of a 16-bit background of 0.
// Counts reads bins 1..max
function Counts(c, max) { out = ""; for (i = 1; i <= max; i++) out = out + c[i] + " "; return out; }
newImage("L", "16-bit black", 20, 10, 1);
for (k = 1; k <= 5; k++) { makeRectangle(k * (k - 1) / 2, 0, k, 10); run("Set...", "value=" + k); }
run("Select None");
getRawStatistics(n, mean, min, max);
getHistogram(v, c, 65536);
s = Counts(c, max);     Same(s, "10 20 30 40 50 ");
getHistogram(v, c, max + 1, 0, max);
s = Counts(c, max);     Same(s, "10 20 30 40 50 ");
// there vals[k] is k * max / (max + 1), not k
s = d2s(v[5], 2);       Same(s, "4.17");
// the entry: over [0, max+1] every label lands one bin low, and label 1 joins
// the background in bin 0
getHistogram(v, c, max + 1, 0, max + 1);
s = "" + c[0] + " | " + Counts(c, max);     Same(s, "60 | 20 30 40 50 0 ");

//// on-a-32-bit-image-find-the-highest-value-below-the-maximum-with-changevalues-on-a-copy
// 100 px: 3 at 2*sqrt(65535), 5 at 2*sqrt(65534), 0.0039 below, the rest at 100
newImage("f", "32-bit black", 10, 10, 1);
run("Set...", "value=100");
for (i = 0; i < 3; i++) setPixel(i, 0, 2 * sqrt(65535));
for (i = 0; i < 5; i++) setPixel(i, 1, 2 * sqrt(65534));
below = getPixel(0, 1);
getRawStatistics(n, mean, min, max);
run("Duplicate...", "title=Scan");
changeValues(max, max, NaN);
getRawStatistics(nRest, meanRest, minRest, belowMax);
close("Scan");
s = "" + nRest + " " + minRest;     Same(s, "97 100");
same = belowMax == below;           Same(same, 1);
// a frame holding one value leaves a count of 0
newImage("u", "32-bit black", 10, 10, 1);
run("Set...", "value=7");
getRawStatistics(n, mean, min, max);
changeValues(max, max, NaN);
getRawStatistics(nRest);            Same(nRest, 0);

//// a-saved-composite-carries-its-luts-and-its-display-mode
// channels Blue, Grays and Magenta, saved in two display modes
function Luts() {
	out = "";
	for (k = 1; k <= 3; k++) {
		Stack.setChannel(k);
		getLut(r, g, b);
		grey = 1;
		for (i = 0; i < 256; i++) { if (r[i] != g[i]) grey = 0; if (g[i] != b[i]) grey = 0; }
		if (grey) out = out + "grey ";
		else out = out + r[255] + "," + g[255] + "," + b[255] + " ";
	}
	return out;
}
path = getDirectory("temp") + "ijmtest 09 composite.tif";
modes = newArray("color", "composite");
for (j = 0; j < 2; j++) {
	newImage("c", "8-bit composite-mode", 8, 8, 3, 1, 1);
	Stack.setChannel(1);  run("Blue");
	Stack.setChannel(2);  run("Grays");
	Stack.setChannel(3);  run("Magenta");
	Stack.setDisplayMode(modes[j]);
	saveAs("Tiff", path);
	close();
	open(path);
	Stack.getDisplayMode(mode);
	ok = 0;
	if (mode == modes[j]) ok = 1;
	Same(ok, 1);
	s = Luts();       Same(s, "0,0,255 grey 255,0,255 ");
	close();
}
q = File.delete(path);

//// a-grayscale-channel-swamps-a-colored-one-in-composite-mode
// channel 1 Blue at 255 everywhere; channel 2 Grays at 255 on the left half
// (painted in color mode: in composite mode Set fills every channel)
function Rgb(x) { v = getPixel(x, 0); return "" + ((v >> 16) & 255) + "," + ((v >> 8) & 255) + "," + (v & 255); }
newImage("c", "8-bit color-mode", 8, 8, 2, 1, 1);
Stack.setChannel(1);  run("Blue");   run("Set...", "value=255");
Stack.setChannel(2);  run("Grays");  makeRectangle(0, 0, 4, 8);  run("Set...", "value=255");  run("Select None");
Stack.setDisplayMode("composite");
run("RGB Color");
lit = Rgb(0);   unlit = Rgb(6);
s = lit + " " + unlit;          Same(s, "255,255,255 0,0,255");
close();
// shown alone, in color mode, channel 1 is blue where the grey one swamped it
selectImage("c");
Stack.setDisplayMode("color");
Stack.setChannel(1);
run("RGB Color");
lit = Rgb(0);                   Same(lit, "0,0,255");
close();
// Stack.setChannel past the count clamps to the last channel
selectImage("c");
Stack.setChannel(3);
Stack.getPosition(ch, z, f);    Same(ch, 2);
// on a single image it stays on channel 1; Stack.setDisplayMode throws there,
// and on any stack that is not a composite, even one given two channels
Runs('newImage("s", "8-bit black", 8, 8, 1); Stack.setChannel(2); Stack.getPosition(c, z, t); Mark(c);');
m = Marks();    Same(m, "1");
Fails('newImage("s", "8-bit black", 8, 8, 1); Stack.setDisplayMode("color");', "Stack required");
Fails('newImage("p", "8-bit black", 8, 8, 4); Stack.setDimensions(2, 2, 1); Stack.setDisplayMode("color");', "Composite image required");
// is("composite") tells them apart
Runs('newImage("p", "8-bit black", 8, 8, 4); Stack.setDimensions(2, 2, 1); a = is("composite"); Mark("" + a);');
m = Marks();    Same(m, "0");
selectImage("c");
ok = is("composite");   Same(ok, 1);

//// each-channel-s-display-range-survives-saving-subtract-and-a-crop
// three 16-bit channels of 500 under 0..1000, 0..2000 and 100..3000, in
// composite mode, on one frame and on three
function Ranges() {
	out = "";
	for (c = 1; c <= 3; c++) { Stack.setChannel(c); getMinAndMax(lo, hi); out = out + lo + "-" + hi + " "; }
	Stack.getDisplayMode(mode);
	return out + mode;
}
want = "0-1000 0-2000 100-3000 composite";
path = getDirectory("temp") + "ijmtest 09 ranges.tif";
crop = getDirectory("temp") + "ijmtest 09 ranges crop.tif";
frames = newArray(1, 3);
for (f = 0; f < 2; f++) {
	nf = frames[f];
	newImage("r", "16-bit composite-mode", 40, 40, 3, 1, nf);
	run("Set...", "value=500 stack");
	Stack.setChannel(1);  setMinAndMax(0, 1000);
	Stack.setChannel(2);  setMinAndMax(0, 2000);
	Stack.setChannel(3);  setMinAndMax(100, 3000);
	saveAs("Tiff", path);
	close();
	open(path);
	s = Ranges();   Same(s, want);
	// Subtract on channel 2, frame by frame: its pixels drop, and no range moves.
	// slice keeps it to the plane: in composite mode a filter otherwise reaches all
	for (t = 1; t <= nf; t++) { Stack.setPosition(2, 1, t); run("Subtract...", "value=50 slice"); }
	v2 = getPixel(5, 5);
	Stack.setPosition(1, 1, nf);
	v1 = getPixel(5, 5);
	s = "" + v2 + " " + v1;     Same(s, "450 500");
	s = Ranges();   Same(s, want);
	makeOval(5, 5, 20, 20);
	run("Duplicate...", "title=crop duplicate");
	s = Ranges();   Same(s, want);
	saveAs("Tiff", crop);
	close();
	open(crop);
	s = Ranges();   Same(s, want);
	close("*");
}
q = File.delete(path);
q = File.delete(crop);

//// setminandmax-on-an-rgb-image-rewrites-its-pixels
// each channel becomes (int) (256 * (v - min) / (max - min)), at most 255
function Rgb() { p = getPixel(0, 0); return "" + ((p >> 16) & 255) + "," + ((p >> 8) & 255) + "," + (p & 255); }
newImage("c", "RGB black", 4, 4, 1);
setPixel(0, 0, (100 << 16) + (150 << 8) + 200);
setMinAndMax(50, 200);
s = Rgb();      Same(s, "85,170,255");
// it maps the pixels as they stand: a second call compounds, and neither a
// reset nor the full range puts them back
setMinAndMax(50, 200);
s = Rgb();      Same(s, "59,204,255");
resetMinAndMax();
setMinAndMax(0, 255);
s = Rgb();      Same(s, "59,204,255");
// after a filter, which leaves a snapshot for Undo, it maps the snapshot: the Add
// is undone, and so is a pixel set since, and a second call no longer compounds
setOption("DisableUndo", false);
newImage("f", "RGB black", 4, 4, 1);
setPixel(0, 0, (100 << 16) + (150 << 8) + 200);
run("Add...", "value=10");
s = Rgb();      Same(s, "110,160,210");
setPixel(1, 0, (255 << 16) + (255 << 8) + 255);
setMinAndMax(0, 255);
s = Rgb();      Same(s, "100,150,200");
v = getPixel(1, 0) & 255;   Same(v, 0);
setMinAndMax(50, 200);
setMinAndMax(50, 200);
s = Rgb();      Same(s, "85,170,255");
// a 16-bit control holds its value
newImage("h", "16-bit black", 4, 4, 1);
setPixel(0, 0, 100);
setMinAndMax(50, 200);
v = getPixel(0, 0);     Same(v, 100);

//// run-enhance-contrast-saturated-x-reads-the-selection-s-histogram-and-sets-the-whole-channel-s-range
// 16-bit: background 100, a dim region ramping 400..432, a bright region of 20000
newImage("e", "16-bit black", 300, 100, 1);
run("Set...", "value=100");
for (y = 20; y < 80; y++) for (x = 20; x < 86; x++) setPixel(x, y, 400 + (x - 20) % 33);
makeRectangle(200, 20, 60, 60);
run("Set...", "value=20000");
makeOval(25, 25, 50, 50);
run("Enhance Contrast", "saturated=0.35");
t = selectionType();    Same(t, 1);
run("Select None");
getMinAndMax(lo, hi);
inside = 0;
if (lo >= 400) { if (hi <= 432) inside = 1; }
Same(inside, 1);
v = getPixel(220, 40);  Same(v, 20000);
// a control: with no selection the range reaches the background and the bright region
run("Enhance Contrast", "saturated=0.35");
getMinAndMax(lo, hi);
ok = lo < 400;          Same(ok, 1);
ok = hi > 10000;        Same(ok, 1);

//// converting-8-bit-to-16-bit-does-not-bake-an-inverting-lut-into-the-values [display]
// patches of 10, 100 and 200: a baked inverting LUT would give 245, 155 and 55
function Paint(x, y, w, h, v) { makeRectangle(x, y, w, h); run("Set...", "value=" + v); run("Select None"); }
function Lut(title) { selectImage(title); return "" + is("Inverting LUT") + " " + bitDepth(); }
run("Options...", "iterations=1 count=1 black");
newImage("p", "8-bit black", 30, 10, 1);
Paint(0, 0, 10, 10, 10);  Paint(10, 0, 10, 10, 100);  Paint(20, 0, 10, 10, 200);
run("Invert LUT");
run("16-bit");
s = "" + getPixel(5, 5) + " " + getPixel(15, 5) + " " + getPixel(25, 5);   Same(s, "10 100 200");
s = Lut("p");       Same(s, "1 16");
// which operations leave one: only show=Masks
newImage("m", "8-bit black", 30, 30, 1);
Paint(5, 5, 10, 10, 255);
setThreshold(255, 255);
run("Analyze Particles...", "size=0-Infinity pixel show=Masks");
s = Lut("Mask of m");           Same(s, "1 8");
selectImage("m");
run("Analyze Particles...", "size=0-Infinity pixel show=[Count Masks]");
s = Lut("Count Masks of m");    Same(s, "0 16");
selectImage("m");
run("Create Mask");
s = Lut("mask");                Same(s, "0 8");
selectImage("m");
run("Convert to Mask");
s = Lut("m");                   Same(s, "0 8");
// with Black background off, Convert to Mask and Create Mask leave one too
setOption("BlackBackground", false);
newImage("off", "8-bit black", 30, 30, 1);
Paint(5, 5, 10, 10, 255);
setThreshold(255, 255);
run("Convert to Mask");
s = Lut("off");                 Same(s, "1 8");
close("*");
newImage("off2", "8-bit black", 30, 30, 1);
makeRectangle(5, 5, 10, 10);
run("Create Mask");
s = Lut("Mask");                Same(s, "1 8");
setOption("BlackBackground", true);
// RGB Color bakes an inverting LUT in: a value of 10 reads 245
newImage("rgb", "8-bit black", 30, 10, 1);
Paint(0, 0, 10, 10, 10);
run("Invert LUT");
run("RGB Color");
v = getPixel(5, 5) & 255;       Same(v, 245);

//// an-inverting-lut-flips-which-side-dark-means-run-grays-before-thresholding-a-mask
// patches of 10, 100 and 200 on 0
function Paint(x, y, w, h, v) { makeRectangle(x, y, w, h); run("Set...", "value=" + v); run("Select None"); }
function Cut() { setAutoThreshold("Otsu dark"); getThreshold(lo, hi); return "" + lo + " " + hi; }
newImage("p", "8-bit black", 200, 200, 1);
Paint(10, 10, 40, 40, 10);  Paint(80, 10, 40, 40, 100);  Paint(150, 10, 40, 40, 200);
s = Cut();          Same(s, "11 255");
run("Invert LUT");
s = Cut();          Same(s, "0 10");
run("Grays");
s = Cut();          Same(s, "11 255");

//// run-enhance-contrast-saturated-x-is-not-a-dependable-auto-stretch [windows]
// a 16-bit frame of 10000 px: background noise of sd 4 about 1000, and ten
// signal pixels at 2000, 2500 .. 6500
random("seed", 2);
newImage("e", "16-bit black", 100, 100, 1);
for (y = 0; y < 100; y++) for (x = 0; x < 100; x++) setPixel(x, y, round(1000 + 4 * random("gaussian")));
for (j = 0; j < 10; j++) setPixel(j, 0, 2000 + 500 * j);
run("Enhance Contrast", "saturated=0.35");
getMinAndMax(lo, hi);
// the top is a fixed percentile: the value where the count from the top first
// exceeds n * 0.35 / 200 = 17, inside the background
getHistogram(v, c, 65536);
top = 65535;
sum = c[top];
while (sum <= 17) { top--; sum = sum + c[top]; }
Same(hi, top);
ok = hi < 1100;     Same(ok, 1);
// rendered, the ten signal values are one grey level
run("Conversions...", "scale");
run("Duplicate...", "title=e8");
run("8-bit");
s = "";
for (j = 0; j < 10; j++) s = s + getPixel(j, 0) + " ";
Same(s, "255 255 255 255 255 255 255 255 255 255 ");
close("e8");
// a control: saturated=0 spans the data
selectImage("e");
run("Enhance Contrast", "saturated=0");
getMinAndMax(lo, hi);     Same(hi, 6500);
// B&C's Auto, pressed on the B&C window. Frames a and b are 16-bit over 0..255,
// so a 256-bin histogram is their values: n = 10000, a bin over n/10 is left out
// of the walk, and the first press walks past bins of n/5000 = 2 or fewer
function Put(k, v, n) { for (u = 0; u < n; u++) { setPixel(k % 100, floor(k / 100), v); k++; } return k; }
// Press(): presses Auto once the dialog's thread waits (a press while it works
// is lost), and returns the range once it waits again
function Press() { pressed = eval("script", Auto); getMinAndMax(lo, hi); return "" + lo + "-" + hi; }
Find = "var ws = java.awt.Window.getWindows(); var ca = null;"
	+ "for (var i = 0; i < ws.length; i++) if (ws[i].getClass().getName() == 'ij.plugin.frame.ContrastAdjuster' && ws[i].isShowing()) ca = ws[i];";
Auto = Find
	+ "function find(c) { if (java.awt.Button.class.isInstance(c) && ('' + c.getLabel()) == 'Auto') return c;"
	+ " if (java.awt.Container.class.isInstance(c)) { var k = c.getComponents(); for (var j = 0; j < k.length; j++) { var r = find(k[j]); if (r != null) return r; } } return null; }"
	+ "function idle() { var th = ca.getClass().getDeclaredField('thread'); th.setAccessible(true); var d = ca.getClass().getDeclaredField('doAutoAdjust'); d.setAccessible(true);"
	+ " return !d.getBoolean(ca) && ('' + th.get(ca).getState()) == 'WAITING'; }"
	+ "var b = (ca == null) ? null : find(ca);"
	+ "for (var t = 0; b != null && t < 100 && !idle(); t++) java.lang.Thread.sleep(20);"
	+ "if (b != null) ca.actionPerformed(new java.awt.event.ActionEvent(b, 1001, 'Auto'));"
	+ "for (var t = 0; b != null && t < 150 && !idle(); t++) java.lang.Thread.sleep(20);"
	+ "'' + (b != null);";
// Activate: what the B&C window hears when it is activated from an image window
Activate = Find + "var iw = Packages.ij.IJ.getImage().getWindow();"
	+ "java.awt.EventQueue.invokeAndWait(new java.lang.Runnable({ run: function () {"
	+ " ca.windowActivated(new java.awt.event.WindowEvent(ca, java.awt.event.WindowEvent.WINDOW_ACTIVATED, iw, 0, 0)); } }));"
	+ "'' + (iw != null);";
// a reset follows the 16-bit range preference: automatic, the data's min..max
q = eval("script", "Packages.ij.ImagePlus.setDefault16bitRange(0); '';");
newImage("a", "16-bit black", 100, 100, 1);
k = Put(0, 0, 1);  k = Put(k, 255, 1);  k = Put(k, 5, 2);  k = Put(k, 10, 3);  k = Put(k, 20, 5);
k = Put(k, 200, 5);  k = Put(k, 230, 3);  k = Put(k, 150, 980);  k = Put(k, 100, 9000);
resetMinAndMax();
run("Brightness/Contrast...");
up = "";
for (t = 0; t < 40; t++) { up = eval("script", Find + "'' + (ca != null);"); if (up == "true") t = 99; else wait(50); }
Same(up, "true");
selectImage("a");
r = Press();    Same(r, "10-230");
// each further press halves the divisor: n/2500 here
r = Press();    Same(r, "20-200");
// n/1250 leaves one bin, 150, and then the range is the data's
r = Press();    Same(r, "0-255");
// another image does not start the count again. Frame c spans 1000..1511, so a
// bin is two values: at n/625 only bin 150 passes, and the range is the data's
newImage("c", "16-bit black", 100, 100, 1);
k = Put(0, 1000, 1);  k = Put(k, 1511, 1);  k = Put(k, 1021, 3);  k = Put(k, 1401, 3);  k = Put(k, 1300, 494);  k = Put(k, 1200, 9498);
r = Press();    Same(r, "1000-1511");
// activating the B&C window from the image window does: at n/5000 bins 10 and
// 200 pass, and bin i is taken as 1000 + 2i
act = eval("script", Activate);     Same(act, "true");
r = Press();    Same(r, "1020-1400");
// two bins over n/10 and nothing else over the cut: the walks cross, and Auto
// resets the range to the data's rather than retry without the suppression
newImage("b", "16-bit black", 100, 100, 1);
k = Put(0, 0, 1);  k = Put(k, 255, 1);  k = Put(k, 100, 4999);  k = Put(k, 150, 4999);
setMinAndMax(120, 130);
r = Press();    Same(r, "0-255");
// as Reset does, it starts the count again: 3 px at 50 and at 200 pass at n/5000, not at n/2500
for (p = 0; p < 3; p++) { setPixel(p, 99, 50); setPixel(p, 98, 200); }
r = Press();    Same(r, "50-200");
q = eval("script", "var ws = java.awt.Window.getWindows(); for (var i = 0; i < ws.length; i++) if (ws[i].getClass().getName() == 'ij.plugin.frame.ContrastAdjuster') ws[i].close(); '';");

//// b-c-auto-puts-its-floor-below-the-background-so-an-empty-frame-blows-out
// an empty 16-bit field: noise of sd 2 about 1000, so the modal bins hold over
// a tenth of the frame each and Auto suppresses them. Auto itself is ImageJ's
// ContrastAdjuster.autoAdjust, called on an instance no window was built for.
function Auto() {
	js = "var imp = Packages.ij.IJ.getImage();"
		+ "var C = imp.getClass().getClassLoader().loadClass('ij.plugin.frame.ContrastAdjuster');"
		+ "var f = java.lang.Class.forName('sun.misc.Unsafe').getDeclaredField('theUnsafe');"
		+ "f.setAccessible(true);"
		+ "var ca = f.get(null).allocateInstance(C);"
		+ "var ms = C.getDeclaredMethods(); var m = null;"
		+ "for (var i = 0; i < ms.length; i++) if (ms[i].getName() == 'autoAdjust') m = ms[i];"
		+ "m.setAccessible(true);"
		+ "try { m.invoke(ca, imp, imp.getProcessor()); } catch (e) {}"
		+ "'' + imp.getDisplayRangeMin();";
	return eval("script", js);
}
random("seed", 1);
newImage("e", "16-bit black", 128, 128, 1);
for (y = 0; y < 128; y++) for (x = 0; x < 128; x++) setPixel(x, y, round(1000 + 2 * random("gaussian")));
resetMinAndMax();
getRawStatistics(n, mean, min, max);
getHistogram(v, c, 65536);
m = min;
for (i = min; i <= max; i++) if (c[i] > c[m]) m = i;
ok = c[m] > n / 10;         Same(ok, 1);
r = Auto();
ran = lengthOf(r) > 0;      Same(ran, 1);
getMinAndMax(lo, hi);
// a control: the range is Auto's, not the data's
ok = lo > min;              Same(ok, 1);
// the floor is under the background's mode, and the frame renders above it
ok = lo < m;                Same(ok, 1);
above = 0;
for (i = lo + 1; i <= max; i++) above = above + c[i];
ok = above / n > 0.99;      Same(ok, 1);
