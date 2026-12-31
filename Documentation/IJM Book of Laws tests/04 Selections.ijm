// IJM Book of Laws tests: Selections. One check per [TESTED] entry, named by the
// slug of its heading. The format and the assertions: run.ijm, lib.ijm.

//// run-duplicate-crops-to-an-active-selection-and-with-none-copies-the-whole-frame
newImage("src", "8-bit black", 100, 80, 1);
makePolygon(10, 20, 60, 25, 30, 70);
getSelectionBounds(x, y, w, h);
run("Duplicate...", "title=crop");
Same(getWidth(), w);
Same(getHeight(), h);
selectImage("src");
run("Select None");
run("Duplicate...", "title=whole");
Same(getWidth(), 100);
Same(getHeight(), 80);

//// run-add-selection-goes-before-run-duplicate-because-a-rectangle-is-not-carried
// each: the source's selectionType, then the copy's
function Carried() {
	s = "" + selectionType();
	run("Duplicate...", "title=copy");
	s = s + " " + selectionType();
	close();
	selectImage("src");
	return s;
}
newImage("src", "8-bit black", 200, 200, 1);
fx = newArray(20, 60, 40);
fy = newArray(20, 20, 50);
makeRectangle(20, 20, 40, 30);       r = Carried();  Same(r, "0 -1");
makeOval(20, 20, 40, 30);            r = Carried();  Same(r, "1 1");
makePolygon(20, 20, 60, 20, 40, 50); r = Carried();  Same(r, "2 2");
makeSelection("freehand", fx, fy);   r = Carried();  Same(r, "3 3");
makeRectangle(20, 20, 40, 30);
setKeyDown("shift");
makeRectangle(100, 20, 40, 30);
setKeyDown("none");
r = Carried();
Same(r, "9 9");
// Add Selection first does not deselect, so the copy is cropped and carries the entry
makeRectangle(20, 20, 40, 30);
run("Add Selection...");
Same(selectionType(), 0);
run("Duplicate...", "title=both");
Same(getWidth(), 40);
Same(Overlay.size, 1);
Fails('newImage("s", "8-bit black", 50, 50, 1); makeRectangle(5, 5, 20, 20); run("Duplicate...", "title=c"); run("Add Selection...");', "This command requires a selection");

//// the-selection-duplicate-carries-lands-at-0-0-on-the-copy
newImage("src", "8-bit black", 100, 100, 1);
makeOval(30, 40, 20, 10);
run("Duplicate...", "title=copy");
getSelectionBounds(x, y, w, h);
Roi.getBounds(rx, ry, rw, rh);
b = "" + x + "," + y + " " + w + "x" + h + "; " + rx + "," + ry + " " + rw + "x" + rh;
Same(b, "0,0 20x10; 0,0 20x10");
selectImage("src");
getSelectionBounds(x, y, w, h);
b = "" + x + "," + y + " " + w + "x" + h;
Same(b, "30,40 20x10");

//// run-restore-selection-centers-a-selection-that-does-not-fit-the-target
function Shape(k) {
	fx = newArray(10, 90, 50, 12);
	fy = newArray(10, 30, 95, 60);
	if (k == 0) makeRectangle(200, 200, 60, 60);
	if (k == 1) makeOval(150, 160, 70, 50);
	if (k == 2) makeSelection("freehand", fx, fy);
	if (k == 3) { makeRectangle(20, 20, 40, 40); setKeyDown("shift"); makeOval(100, 20, 40, 30); setKeyDown("none"); }
}
function Outline() {
	getSelectionCoordinates(x, y);
	s = "" + selectionType();
	for (i = 0; i < x.length; i++) s = s + " " + d2s(x[i], 2) + "," + d2s(y[i], 2);
	return s;
}
newImage("small", "8-bit black", 100, 100, 1);
newImage("big", "8-bit black", 300, 300, 1);
makeRectangle(200, 200, 60, 60);
selectImage("small");
run("Restore Selection");
getSelectionBounds(x, y, w, h);
b = "" + x + "," + y + " " + w + "x" + h;
Same(b, "20,20 60x60");
// within matching dimensions it is exact, for each type, in a loop, both images hidden
close("*");
setBatchMode(true);
newImage("a", "8-bit black", 300, 300, 1);
newImage("b", "8-bit black", 300, 300, 1);
for (k = 0; k < 4; k++) {
	selectImage("a");
	Shape(k);
	want = Outline();
	selectImage("b");
	run("Restore Selection");
	got = Outline();
	Same(got, want);
}

//// restore-selection-brings-back-the-selection-saved-last-not-the-last-image-s
function Bounds() {
	getSelectionBounds(x, y, w, h);
	return "" + x + "," + y + " " + w + "x" + h;
}
newImage("b", "8-bit black", 100, 100, 1);
newImage("a", "8-bit black", 100, 100, 1);
// leaving an image saves its selection, by selectImage and by selectWindow
makeRectangle(10, 10, 20, 20);
selectImage("b");
run("Restore Selection");
s = Bounds();
Same(s, "10,10 20x20");
selectImage("a");
makeRectangle(12, 12, 20, 20);
selectWindow("b");
run("Restore Selection");
s = Bounds();
Same(s, "12,12 20x20");
// so does Select None, of the selection it clears
makeRectangle(50, 50, 30, 30);
run("Select None");
run("Restore Selection");
s = Bounds();
Same(s, "50,50 30x30");
// Roi.copy and Roi.paste: a clipboard of their own, and no centring
newImage("c", "8-bit black", 300, 300, 1);
makeOval(50, 50, 70, 60);
Roi.copy();
close();
selectImage("b");
makeRectangle(1, 1, 5, 5);
run("Select None");
Roi.paste();
s = Bounds();
Same(s, "50,50 70x60");
// and so does a bare close() of a hidden image
setBatchMode(true);
newImage("h", "8-bit black", 100, 100, 1);
makeRectangle(5, 60, 15, 25);
close();
run("Restore Selection");
s = Bounds();
Same(s, "5,60 15x25");

//// create-selection-restore-selection-transfers-an-irregular-region-exactly-while-the-source-is-current
setOption("BlackBackground", true);
setBatchMode(true);
newImage("target", "8-bit black", 100, 100, 1);
newImage("source", "8-bit black", 100, 100, 1);
setColor(255);
fillOval(10, 10, 50, 30);
fillRect(40, 30, 30, 30);
run("Create Selection");
getRawStatistics(n);
getSelectionBounds(x, y, w, h);
getSelectionCoordinates(xs, ys);
a = String.join(xs) + " " + String.join(ys);
selectImage("target");
run("Restore Selection");
getRawStatistics(m);
getSelectionCoordinates(xt, yt);
b = String.join(xt) + " " + String.join(yt);
Same(m, n);
Same(b, a);
// the shape, not its box
ok = n < w * h;
Same(ok, 1);

//// run-select-none-then-run-restore-selection-on-the-same-image-puts-back-the-exact-selection
// freehand, traced and composite, hidden in batch mode: type, bounds and pixel count
function Shape() { getSelectionBounds(x, y, w, h); getRawStatistics(n); return "" + selectionType() + " " + x + " " + y + " " + w + " " + h + " " + n; }
function Trip() { run("Select None"); ty = selectionType(); run("Restore Selection"); s = Shape(); return "" + ty + " " + s; }
setBatchMode(true);
newImage("r", "8-bit black", 200, 200, 1);
makeRectangle(20, 20, 60, 20);  run("Set...", "value=255");
makeRectangle(20, 40, 20, 60);  run("Set...", "value=255");
xs = newArray(30, 90, 150, 120, 60, 20);
ys = newArray(20, 40, 30, 140, 170, 100);
makeSelection("freehand", xs, ys);
t = selectionType();  Same(t, 3);
b = Shape();  r = Trip();  Same(r, "-1 " + b);
doWand(25, 25);
t = selectionType();  Same(t, 4);
b = Shape();  r = Trip();  Same(r, "-1 " + b);
makeOval(100, 100, 30, 30);
setKeyDown("shift");  makeOval(150, 150, 30, 30);  setKeyDown("none");
t = selectionType();  Same(t, 9);
b = Shape();  r = Trip();  Same(r, "-1 " + b);

//// run-create-selection-on-a-mask-selects-the-foreground
// black background: the mask is 255 on 0
setOption("BlackBackground", true);
newImage("mask", "8-bit black", 100, 100, 1);
setColor(255);
fillRect(10, 10, 20, 40);
run("Create Selection");
getRawStatistics(n, mean);
Same(n, 800);
Same(mean, 255);
close();
// white background: Convert to Mask gives 255 under an inverting LUT, and that is selected
setOption("BlackBackground", false);
newImage("src", "8-bit black", 100, 100, 1);
setColor(200);
fillRect(10, 10, 20, 40);
setThreshold(100, 255);
run("Convert to Mask");
run("Create Selection");
getRawStatistics(n, mean);
Same(n, 800);
Same(mean, 255);
setOption("BlackBackground", true);

//// run-create-selection-on-a-mask-with-no-foreground-leaves-no-selection
setOption("BlackBackground", true);
newImage("empty", "8-bit black", 50, 50, 1);
// a selection first, so that -1 is the command's doing
makeRectangle(5, 5, 10, 10);
run("Create Selection");
t = selectionType();
Same(t, -1);
// the guard: the maximum names the condition
getRawStatistics(n, mean, min, max);
Same(max, 0);

//// run-create-selection-on-a-mask-with-a-hole-excludes-the-hole
// a 160 px disc with a 30 px disc cleared from its centre: 20108 - 716 px
run("Options...", "iterations=1 count=1 black");
newImage("disc", "8-bit black", 200, 200, 1);
setColor(255);
fillOval(20, 20, 160, 160);
setColor(0);
fillOval(85, 85, 30, 30);
getHistogram(v, counts, 256);
fg = counts[255];
Same(fg, 19392);
run("Create Selection");
getRawStatistics(n, mean);
Same(n, fg);
Same(mean, 255);
Same(selectionType(), 9);
// selection.size counts vertices, not pixels
size = getValue("selection.size");
getSelectionCoordinates(xs, ys);
vertices = xs.length;
Same(size, vertices);
Same(size, 440);

//// an-overlapping-shift-drag-is-one-traced-outline-not-a-composite
newImage("t", "8-bit black", 100, 100, 1);
makeRectangle(10, 10, 40, 40);
setKeyDown("shift");
makeOval(30, 30, 40, 40);
setKeyDown("none");
Same(selectionType(), 4);
makeRectangle(10, 10, 20, 20);
setKeyDown("shift");
makeOval(60, 60, 20, 20);
setKeyDown("none");
Same(selectionType(), 9);

//// an-unqualified-command-acts-on-the-current-image-and-after-close-that-is-any-survivor
// the selectionType of the survivor close() left current, after a Select None, then of the other
function Scenario() {
	newImage("a", "8-bit black", 50, 50, 1);
	makeRectangle(5, 5, 10, 10);
	newImage("b", "8-bit black", 50, 50, 1);
	makeRectangle(20, 20, 10, 10);
	newImage("c", "8-bit black", 50, 50, 1);
	close();
	run("Select None");
	s = "" + selectionType();
	cur = getTitle();
	other = "a";
	if (cur == "a") other = "b";
	selectImage(other);
	s = s + " " + selectionType();
	close("*");
	return s;
}
r = Scenario();
Same(r, "-1 0");
setBatchMode(true);
r = Scenario();
Same(r, "-1 0");
// a helper that selects another image redirects what follows it: the threshold and
// the mask land on the helper's image, and Analyze Particles stops on this one
setBatchMode(false);
Make = 'setOption("BlackBackground", true);'
	+ ' newImage("ref", "8-bit black", 60, 60, 1); makeRectangle(5, 5, 10, 10); run("Set...", "value=150"); run("Select None");'
	+ ' newImage("cells", "8-bit black", 60, 60, 1); makeRectangle(30, 30, 20, 20); run("Set...", "value=200"); run("Select None");'
	+ ' selectImage("cells"); m = Peek();';
Peek = ' function Peek() { selectImage("ref"); getRawStatistics(n, mean); return mean; }';
Fails(Make + ' setThreshold(100, 255); run("Convert to Mask"); Mark(getTitle() + " " + is("binary"));'
	+ ' selectImage("cells"); run("Analyze Particles...", "size=0-Infinity"); Mark(" ran");' + Peek, "A threshold has not been set");
m = Marks();
Same(m, "ref 1");
// the control: selected again after the helper, the same lines run
Runs(Make + ' selectImage("cells"); setThreshold(100, 255); run("Convert to Mask"); run("Analyze Particles...", "size=0-Infinity"); Mark("ran");' + Peek);
m = Marks();
Same(m, "ran");

//// newimage-run-duplicate-and-imagecalculator-create-leave-their-output-current
newImage("A", "8-bit black", 20, 20, 1);
newImage("B", "8-bit black", 20, 20, 1);
t = getTitle();
Same(t, "B");
selectImage("A");
run("Duplicate...", "title=D");
t = getTitle();
Same(t, "D");
imageCalculator("Add create", "A", "B");
t = getTitle();
Same(t, "Result of A");

//// run-select-none-with-no-image-open-does-not-throw-setcolor-and-resetthreshold-do
Runs('close("*"); run("Select None"); setForegroundColor(255, 255, 255); setBackgroundColor(0, 0, 0); Mark(1);');
m = Marks();
Same(m, "1");
Fails('close("*"); setColor(255);', "There are no images open");
// resetThreshold stops through IJ.error, which leaves the interpreter no message: its text is in the Log
p = Printed('close("*"); q = call("ij.IJ.redirectErrorMessages"); Mark(1); resetThreshold(); Mark(2);');
m = Marks();
Same(m, "1");
p = String.trim(p);
Same(p, "No Image: There are no images open");

//// a-selection-scopes-the-filters-gaussian-blur-included-and-not-a-conversion
// a 64 field with a selected square: returns the value inside, then outside
function Scoped(cmd, options) {
	newImage("s", "8-bit black", 40, 40, 1);
	run("Add...", "value=64");
	makeRectangle(10, 10, 20, 20);
	run(cmd, options);
	s = "" + getPixel(15, 15) + " " + getPixel(2, 2);
	close();
	return s;
}
setBackgroundColor(0, 0, 0);
r = Scoped("Add...", "value=10");          Same(r, "74 64");
r = Scoped("Subtract...", "value=10");     Same(r, "54 64");
r = Scoped("Multiply...", "value=2");      Same(r, "128 64");
r = Scoped("Macro...", "code=v=200");      Same(r, "200 64");
r = Scoped("Clear", "");                   Same(r, "0 64");
r = Scoped("Clear Outside", "");           Same(r, "64 0");
r = Scoped("Gamma...", "value=0.5");       Same(r, "127 64");
// Gaussian Blur, on a spike inside the selection and one outside (a uniform field cannot show a blur)
newImage("g", "32-bit black", 60, 60, 1);
setPixel(20, 20, 1000);
setPixel(45, 45, 1000);
makeRectangle(10, 10, 20, 20);
run("Gaussian Blur...", "sigma=2");
r = "no effect at all";
if (getPixel(20, 20) != 1000) r = "scoped";
if (getPixel(45, 45) != 1000) r = "whole image";
Same(r, "scoped");
// the control: with no selection the same blur spreads a spike
run("Select None");
run("Gaussian Blur...", "sigma=2");
ok = getPixel(45, 45) < 1000;
Same(ok, 1);
// a conversion and Convert to Mask come out the same with a selection as without
setOption("BlackBackground", true);
for (k = 0; k < 2; k++) {
	newImage("v", "16-bit ramp", 64, 64, 1);
	setMinAndMax(0, 65535);
	if (k == 0) makeRectangle(10, 10, 20, 20);
	run("8-bit");
	p = "8-bit " + getPixel(50, 5) + " " + getPixel(15, 15);
	setThreshold(100, 255);
	run("Convert to Mask");
	p = p + ", mask " + getPixel(50, 5) + " " + getPixel(15, 15) + " " + getPixel(5, 5);
	close();
	if (k == 0) withSelection = p;
}
Same(withSelection, p);

//// run-crop-drops-a-rectangle-and-keeps-any-other-selection-run-duplicate-of-a-rectangle-leaves-it-on-the-source
// Crop of a rectangle: no selection; the width shows the crop ran
newImage("c", "8-bit black", 60, 60, 1);
makeRectangle(10, 10, 20, 30);
run("Crop");
r = "cropped to " + getWidth() + ", selectionType " + selectionType();
Same(r, "cropped to 20, selectionType -1");
// Crop of an oval keeps it, at 0,0, and clears nothing outside it
newImage("o", "8-bit black", 60, 60, 1);
run("Set...", "value=50");
makeOval(10, 10, 20, 30);
run("Crop");
getSelectionBounds(x, y, w, h);
r = "cropped to " + getWidth() + ", selectionType " + selectionType() + " at " + x + "," + y + " " + w + "x" + h + ", corner " + getPixel(0, 0);
Same(r, "cropped to 20, selectionType 1 at 0,0 20x30, corner 50");
newImage("s", "8-bit black", 60, 60, 1);
makeRectangle(10, 10, 20, 20);
run("Duplicate...", "title=copy");
Same(selectionType(), -1);
run("Add...", "value=5");
Same(getPixel(0, 0), 5);
selectImage("s");
getSelectionBounds(x, y, w, h);
b = "" + x + "," + y + " " + w + "x" + h;
Same(b, "10,10 20x20");
run("Add...", "value=5");
r = "" + getPixel(15, 15) + " " + getPixel(2, 2);
Same(r, "5 0");

//// clear-and-clear-outside-fill-with-the-background-color-not-zero
newImage("m", "8-bit black", 40, 40, 1);
makeRectangle(10, 10, 20, 20);
setBackgroundColor(255, 255, 255);
run("Clear Outside");
Same(getPixel(2, 2), 255);
run("Clear");
Same(getPixel(15, 15), 255);
setBackgroundColor(0, 0, 0);
run("Clear");
Same(getPixel(15, 15), 0);

//// run-make-inverse-then-run-set-value-0-clears-outside-a-selection-without-the-background-color
// a traced L of 107 on 7, so that a zeroed outside is not the original, under a white background colour
function Build(title) {
	newImage(title, "8-bit black", 100, 100, 1);
	makeRectangle(20, 20, 60, 20);  run("Set...", "value=100");
	makeRectangle(20, 40, 20, 40);  run("Set...", "value=100");
	run("Select None");
	run("Add...", "value=7");
	doWand(25, 25);
}
setBackgroundColor(255, 255, 255);
Build("a");
run("Make Inverse");
if (selectionType() >= 0) run("Set...", "value=0");
s = "" + getPixel(25, 25) + " " + getPixel(5, 5);    Same(s, "107 0");
// a control: Clear Outside paints the background colour
Build("b");
run("Clear Outside");
v = getPixel(5, 5);     Same(v, 255);
// the same image as Clear Outside under a black background
setBackgroundColor(0, 0, 0);
Build("c");
run("Clear Outside");
imageCalculator("Difference create", "a", "c");
getRawStatistics(n, mean, min, max);   Same(max, 0);
// a selection covering the frame leaves none after Make Inverse, so the guard holds
selectImage("c");
makeRectangle(0, 0, 100, 100);
run("Make Inverse");
t = selectionType();    Same(t, -1);
// and with none, Set zeroes the whole image
run("Set...", "value=0");
getRawStatistics(n, mean, min, max);   Same(max, 0);

//// getselectioncoordinates-x-y-returns-the-selection-s-own-definition-and-is-its-identity
// Points(): how many points, then how many of their 2n values are not whole.
// Ident(): the type, the bounds and every coordinate, as one string.
function Points() {
	getSelectionCoordinates(x, y);
	n = 0;
	for (i = 0; i < x.length; i++) {
		if (x[i] != round(x[i])) n++;
		if (y[i] != round(y[i])) n++;
	}
	return "" + x.length + " " + n;
}
function Ident() {
	getSelectionBounds(bx, by, bw, bh);
	getSelectionCoordinates(x, y);
	s = "" + selectionType() + " " + bx + "," + by + " " + bw + "x" + bh;
	for (i = 0; i < x.length; i++) s = s + " " + d2s(x[i], 2) + "," + d2s(y[i], 2);
	return s;
}
newImage("t", "8-bit black", 200, 200, 1);
fx = newArray(360);
fy = newArray(360);
for (k = 0; k < 360; k++) { fx[k] = round(90 + 50 * cos(k * PI / 180)); fy[k] = round(90 + 50 * sin(k * PI / 180)); }
makeRectangle(20, 20, 60, 40);        p = Points();  Same(p, "4 0");
makePolygon(20, 20, 80, 20, 20, 60);  p = Points();  Same(p, "3 0");
makeSelection("freehand", fx, fy);    p = Points();  Same(p, "360 0");
makeOval(20, 20, 60, 40);             p = Points();  Same(p, "64 124");
makeRectangle(20, 20, 40, 40);
setKeyDown("shift");
makeRectangle(100, 20, 40, 40);
setKeyDown("none");
p = Points();
Same(p, "8 0");
// both sub-regions: the inner edges, x = 60 and x = 100, are among the points
getSelectionCoordinates(x, y);
inner = 0;
for (j = 0; j < x.length; j++) { if (x[j] == 60) inner++; if (x[j] == 100) inner++; }
Same(inner, 4);
// deterministic, unchanged through the overlay, the same on a hidden image
makeOval(20, 20, 60, 40);
id1 = Ident();
id2 = Ident();
Same(id2, id1);
run("Add Selection...");
run("Select None");
Overlay.activateSelection(0);
id3 = Ident();
Same(id3, id1);
setBatchMode(true);
newImage("hidden", "8-bit black", 200, 200, 1);
makeOval(20, 20, 60, 40);
id4 = Ident();
Same(id4, id1);

//// bounds-are-not-an-identity-and-neither-are-bounds-plus-area
newImage("t", "8-bit black", 200, 200, 1);
ax = newArray(20, 80, 20);
ay = newArray(20, 20, 60);
bx = newArray(80, 80, 20);
by = newArray(20, 60, 60);
makeSelection("polygon", ax, ay);
getSelectionBounds(x, y, w, h);
boundsA = "" + x + "," + y + " " + w + "x" + h;
getRawStatistics(nA);
inA = selectionContains(70, 25);
makeSelection("polygon", bx, by);
getSelectionBounds(x, y, w, h);
boundsB = "" + x + "," + y + " " + w + "x" + h;
getRawStatistics(nB);
inB = selectionContains(70, 25);
Same(boundsB, boundsA);
Same(nA, 1200);
Same(nB, 1200);
// and they are different regions
Same(inA, 1);
Same(inB, 0);

//// getselectioncoordinates-with-nothing-selected-aborts-with-selection-required
Fails('newImage("t", "8-bit black", 10, 20, 1); getSelectionCoordinates(x, y);', "Selection required");
// getBoundingRect answers the same case with the whole frame
newImage("t", "8-bit black", 10, 20, 1);
getBoundingRect(x, y, w, h);
b = "" + x + "," + y + " " + w + "x" + h;
Same(b, "0,0 10x20");

//// an-oval-or-rectangle-at-fractional-bounds-is-measured-on-whole-pixel-bounds-and-comes-out-larger
function Pixels() {
	getStatistics(area);
	return area;
}
newImage("o", "8-bit black", 200, 200, 1);
makeOval(80, 50, 40, 40);                         a = Pixels();  Same(a, 1264);
makeOval(79.949, 49.930, 40.133, 40.133);         a = Pixels();  Same(a, 1313);
makeOval(79, 49, 41, 41);                         a = Pixels();  Same(a, 1313);
makeOval(80.4, 50.4, 39.2, 39.2);                 a = Pixels();  Same(a, 1264);
makeOval(89.6, 59.6, 20.8, 20.8);                 a = Pixels();  Same(a, 349);
makeOval(89, 59, 21, 21);                         a = Pixels();  Same(a, 349);
makeRectangle(79.6, 49.6, 20.8, 10.8);            a = Pixels();  Same(a, 231);
// the bounds are kept: Roi.getFloatBounds reads them back
makeOval(79.949, 49.930, 40.133, 40.133);
Roi.getFloatBounds(x, y, w, h);
got = d2s(x, 3) + " " + d2s(y, 3) + " " + d2s(w, 3);
Same(got, "79.949 49.930 40.133");
// the fix: rounded both ways, the shape measured is the one asked for
cx = 100.021;  cy = 70.0;  r = 20.066;
makeOval(round(cx - r), round(cy - r), round(cx + r) - round(cx - r), round(cy + r) - round(cy - r));
a = Pixels();  Same(a, 1264);
