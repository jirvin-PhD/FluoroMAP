// IJM Book of Laws tests: Stacks and hyperstacks. One check per [TESTED] entry,
// named by the slug of its heading. The format and the assertions: run.ijm,
// lib.ijm.
//
// Every plane of a test stack is its own constant, so a value read back names
// the plane it came from. For a projection the constant is c*1000 + z*100 + t:
// the max over z at (c=1, t=2) is 1402, over t at (c=1, z=1) 1105.

//// a-command-that-filters-a-stack-acts-on-the-current-plane-unless-its-option-string-says-stack-or-the-image-is-a-composite-in-composite-mode
// a 2 x 1 x 3 hyperstack; plane p holds 10 * p, and 200 at (5, 5); each run
// starts on plane 4 (c 2, t 2)
Build("color-mode");
run("Subtract...", "value=5");
v = Values(0, 0);  Same(v, "10 20 30 35 50 60");
run("Subtract...", "value=5 stack");
v = Values(0, 0);  Same(v, "5 15 25 30 45 55");
Build("color-mode");
run("Gaussian Blur...", "sigma=1");
v = Values(5, 5);  Same(v, "200 200 200 65 200 200");
Build("color-mode");
run("Translate...", "x=3 y=2 interpolation=None");
v = Values(8, 7);  Same(v, "10 20 30 200 50 60");
v = Values(5, 5);  Same(v, "200 200 200 40 200 200");
run("Translate...", "x=3 y=2 interpolation=None stack");
v = Values(8, 7);  Same(v, "200 200 200 40 200 200");
// resizing reaches every plane with no keyword
Build("color-mode");
makeRectangle(2, 2, 6, 6);
run("Crop");
v = "" + getWidth() + " " + nSlices + " | " + Values(3, 3);
Same(v, "6 6 | 200 200 200 200 200 200");
run("Canvas Size...", "width=10 height=10 position=Top-Left zero");
v = "" + getWidth() + " " + nSlices + " | " + Values(3, 3);
Same(v, "10 6 | 200 200 200 200 200 200");
// the entry: on a composite in composite mode, every plane with no keyword
Build("composite-mode");
run("Subtract...", "value=5");
v = "composite mode: " + Values(0, 0);  Same(v, "composite mode: 5 15 25 35 45 55");
Build("composite-mode");
run("Gaussian Blur...", "sigma=1");
v = "composite mode: " + Values(5, 5);  Same(v, "composite mode: 40 49 57 65 74 82");
// slice keeps it to the current plane, and so does color mode
Build("composite-mode");
run("Subtract...", "value=5 slice");
v = "slice: " + Values(0, 0);  Same(v, "slice: 10 20 30 35 50 60");
Build("composite-mode");
Stack.setDisplayMode("color");
run("Subtract...", "value=5");
v = "color mode: " + Values(0, 0);  Same(v, "color mode: 10 20 30 35 50 60");
// Translate in composite mode: every plane, every channel and every frame; slice keeps it to the plane
Build("composite-mode");
run("Translate...", "x=3 y=2 interpolation=None");
v = "composite mode: " + Values(8, 7);  Same(v, "composite mode: 200 200 200 200 200 200");
Build("composite-mode");
run("Translate...", "x=3 y=2 interpolation=None slice");
v = "slice: " + Values(8, 7);  Same(v, "slice: 10 20 30 200 50 60");
function Build(mode) {
	close("*");
	newImage("s", "8-bit " + mode, 10, 10, 2, 1, 3);
	for (p = 1; p <= 6; p++) {
		setSlice(p);
		setColor(10 * p);
		fillRect(0, 0, 10, 10);
		setPixel(5, 5, 200);
	}
	Stack.setPosition(2, 1, 2);
}
function Values(x, y) {
	s = "";
	for (p = 1; p <= nSlices; p++) {
		setSlice(p);
		s = s + " " + getPixel(x, y);
	}
	Stack.setPosition(2, 1, 2);
	return substring(s, 1);
}

//// an-option-string-suppresses-a-stack-s-prompt-and-does-not-by-itself-reach-every-plane [windows]
// three planes of 10 / 20 / 30, each with a 4 x 4 patch of 200 at (4, 4); a
// child marks the value at (0, 0) of each plane, 0 once a command reaches it
Def = 'setOption("BlackBackground", true); setBackgroundColor(0, 0, 0); newImage("s", "8-bit black", 10, 10, 3); for (p = 1; p <= 3; p++) { setSlice(p); setColor(10 * p); fillRect(0, 0, 10, 10); setColor(200); fillRect(4, 4, 4, 4); } setSlice(2); setThreshold(100, 255); makeRectangle(4, 4, 4, 4); ';
End = ' for (p = 1; p <= 3; p++) { setSlice(p); Mark(" " + getPixel(0, 0)); }';
// a form: the dialogs it raised (each closed as it opened), "|", then the planes it reached
function Form(code) { Watch("", ""); Runs(Def + code + End); w = Watched(); m = Marks(); return w + "|" + m; }
// no option string, or an empty one: a prompt
v = Form('run("Convert to Mask");');   p = substring(v, 0, indexOf(v, "|"));   Same(p, "Convert Stack to Binary: Method: Background: (modal); ");
v = Form('run("Clear Outside");');     p = substring(v, 0, indexOf(v, "|"));   Same(p, 'Process Stack?: Process all 3 images? There is no Undo if you select "Yes". (modal); ');
v = Form('run("Clear Outside", "");'); p = substring(v, 0, indexOf(v, "|"));   Same(p, 'Process Stack?: Process all 3 images? There is no Undo if you select "Yes". (modal); ');
// stack, or Convert to Mask's options without only: no prompt, and every plane
v = Form('run("Convert to Mask", "method=Default background=Dark black");');   Same(v, "| 0 0 0");
v = Form('run("Clear Outside", "stack");');                                  Same(v, "| 0 0 0");
// the entry: any other option string, no prompt, and the current plane only
v = Form('run("Convert to Mask", "method=Default background=Dark only black");');   Same(v, "| 10 0 30");
v = Form('run("Clear Outside", "slice");');                                       Same(v, "| 10 0 30");
v = Form('run("Clear Outside", "x");');                                           Same(v, "| 10 0 30");
// a 2 x 1 x 3 composite in composite mode: an unknown word reaches all six planes, slice one
Six = 'setBackgroundColor(0, 0, 0); newImage("s", "8-bit composite-mode", 10, 10, 2, 1, 3); for (p = 1; p <= 6; p++) { setSlice(p); setColor(10 * p); fillRect(0, 0, 10, 10); } Stack.setPosition(1, 1, 1); makeRectangle(4, 4, 4, 4); ';
EndSix = ' for (p = 1; p <= 6; p++) { setSlice(p); Mark(" " + getPixel(0, 0)); }';
Watch("", "");
Runs(Six + 'run("Clear Outside", "x");' + EndSix);      v = Marks();  Same(v, " 0 0 0 0 0 0");
Runs(Six + 'run("Clear Outside", "slice");' + EndSix);  v = Marks();  Same(v, " 0 20 30 40 50 60");
q = Watched();

//// in-composite-mode-run-set-and-the-other-process-math-commands-change-every-plane-unless-told-slice
// a 3 x 3 16-bit hyperstack at 100, at plane (2, 2, 1): how many planes a command changed
function Planes(mode, command, options) {
	newImage("h", "16-bit black", 8, 8, 3, 3, 1);
	run("Set...", "value=100 stack");
	Stack.setDisplayMode(mode);
	Stack.setPosition(2, 2, 1);
	run(command, options);
	moved = 0;
	for (p = 1; p <= nSlices; p++) {
		setSlice(p);
		if (getPixel(4, 4) != 100) moved++;
	}
	close();
	return moved;
}
got = "";
commands = newArray("Set...", "Subtract...", "Add...", "Multiply...");
for (k = 0; k < commands.length; k++) got = got + Planes("composite", commands[k], "value=7") + " ";
Same(got, "9 9 9 9 ");
// with a selection, too
newImage("h", "16-bit black", 8, 8, 3, 3, 1);
run("Set...", "value=100 stack");
Stack.setDisplayMode("composite");
Stack.setPosition(2, 2, 1);
makeRectangle(2, 2, 4, 4);
run("Set...", "value=7");
run("Select None");
changed = 0;
for (i = 1; i <= nSlices; i++) { setSlice(i); if (getPixel(4, 4) == 7) changed++; }
close();
Same(changed, 9);
// slice keeps it to one plane in every mode; color and grayscale change only that plane
got = "" + Planes("composite", "Set...", "value=7 slice") + " " + Planes("color", "Set...", "value=7") + " " + Planes("grayscale", "Set...", "value=7");
Same(got, "1 1 1");
// Translate does the same: at (2, 1, 1) of a 3-channel 16-bit image, x=5 y=3
// moves all three channels in composite mode; in color or grayscale mode, or
// with slice, channel 2 alone
function Shifted(mode, options) {
	newImage("t", "16-bit black", 16, 16, 3, 1, 1);
	for (c = 1; c <= 3; c++) { Stack.setChannel(c); setPixel(2, 2, 100); }
	Stack.setDisplayMode(mode);
	Stack.setPosition(2, 1, 1);
	run("Translate...", "x=5 y=3 interpolation=None" + options);
	s = "";
	for (c = 1; c <= 3; c++) { Stack.setChannel(c); if (getPixel(7, 5) == 100) s = s + c; }
	close();
	return s;
}
got = "" + Shifted("composite", "") + " " + Shifted("color", "") + " " + Shifted("grayscale", "") + " " + Shifted("composite", " slice");
Same(got, "123 2 2 2");
// shifted plane by plane on a 3 x 2 stack: each call moves all six planes,
// so each plane moves six times, from x 1 to 7; with slice, once
function PerPlane(options) {
	newImage("t", "16-bit black", 16, 16, 3, 2, 1);
	for (p = 1; p <= nSlices; p++) { setSlice(p); setPixel(1, 1, 100); }
	Stack.setDisplayMode("composite");
	for (z = 1; z <= 2; z++) {
		for (c = 1; c <= 3; c++) {
			Stack.setPosition(c, z, 1);
			run("Translate...", "x=1 y=0 interpolation=None" + options);
		}
	}
	s = "";
	for (p = 1; p <= nSlices; p++) {
		setSlice(p);
		for (x = 0; x < 16; x++) if (getPixel(x, 1) == 100) s = s + " " + x;
	}
	close();
	return s;
}
got = PerPlane("");        Same(got, " 7 7 7 7 7 7");
got = PerPlane(" slice");  Same(got, " 2 2 2 2 2 2");
// code that ends in Stack.setDisplayMode("composite") leaves the image in it,
// and a plane duplicated from it, saved, reopens in it
newImage("t", "16-bit black", 16, 16, 3, 2, 1);
Stack.setDisplayMode("grayscale");
Stack.setDisplayMode("composite");
Stack.getDisplayMode(mode);  Same(mode, "composite");
Stack.setPosition(1, 2, 1);
run("Duplicate...", "title=d duplicate slices=2");
Stack.getDisplayMode(mode);  Same(mode, "composite");
tif = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 18 composite plane.tif";
saveAs("Tiff", tif);
close("*");
open(tif);
Stack.getDisplayMode(mode);  Same(mode, "composite");
close("*");
q = File.delete(tif);
// the importer's color_mode=Default opens a 3-channel TIFF that states no
// display mode in grayscale
tif = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 18 three channels.ome.tif";
code = "(function() { try {"
	+ " var MT = Packages.loci.formats.MetadataTools;"
	+ " var m = MT.createOMEXMLMetadata();"
	+ " MT.populateMetadata(m, 0, 'img', false, 'XYCZT', 'uint16', 4, 4, 1, 3, 1, 1);"
	+ " var w = new Packages.loci.formats.out.OMETiffWriter(); w.setMetadataRetrieve(m); w.setId('" + tif + "');"
	+ " for (var c = 0; c < 3; c++) w.saveBytes(c, java.lang.reflect.Array.newInstance(java.lang.Byte.TYPE, 32)); w.close();"
	+ " var IO = Packages.loci.plugins['in'].ImporterOptions; var o = new IO(); o.setId('" + tif + "');"
	+ " o.setColorMode(IO.COLOR_MODE_DEFAULT); o.setStackOrder(IO.ORDER_XYCZT);"
	+ " var imp = Packages.loci.plugins.BF.openImagePlus(o)[0];"
	+ " return '' + imp.getNChannels() + ' channels, ' + ((imp instanceof Packages.ij.CompositeImage) ? imp.getModeAsString() : 'not composite');"
	+ " } catch (e) { return 'ERROR|' + e; } })();";
got = eval("script", code);
Same(got, "3 channels, grayscale");
q = File.delete(tif);

//// analyze-particles-without-stack-counts-one-frame-of-a-stack [display]
// frame t holds two squares, of side t + 1 and t + 4: the areas name the frame
newImage("s", "8-bit black", 32, 32, 1, 1, 3);
for (t = 1; t <= 3; t++) {
	Stack.setFrame(t);
	setColor(255);
	fillRect(2, 2, t + 1, t + 1);
	fillRect(16, 16, t + 4, t + 4);
}
Stack.setFrame(1);
setThreshold(128, 255);
run("Set Measurements...", "area redirect=None decimal=0");
run("Analyze Particles...", "size=0-Infinity clear display");
v = "" + nResults + ":";
for (i = 0; i < nResults; i++) v = v + " " + getResult("Area", i);
Same(v, "2: 4 25");
run("Analyze Particles...", "size=0-Infinity clear display stack");
v = "" + nResults + ":";
for (i = 0; i < nResults; i++) v = v + " " + getResult("Area", i);
Same(v, "6: 4 25 9 36 16 49");
// on a composite in composite mode, every plane; slice, or color mode, keeps it to one
Same2("composite", "", 12);
Same2("composite", " slice", 2);
Same2("color", "", 2);
function Same2(mode, word, want) {
	close("*");
	newImage("c", "8-bit composite-mode", 32, 32, 2, 1, 3);
	for (p = 1; p <= 6; p++) {
		setSlice(p);
		setColor(255);
		fillRect(2, 2, 4, 4);
		fillRect(16, 16, 6, 6);
	}
	Stack.setDisplayMode(mode);
	Stack.setPosition(1, 1, 1);
	setThreshold(128, 255);
	run("Analyze Particles...", "size=0-Infinity clear display" + word);
	Same(nResults, want);
}

//// concatenate-joins-n-single-frame-c-channel-images-as-a-c-1-n-hyperstack-and-single-channel-ones-as-a-z-stack
// three 1-channel, 1-frame images go on z, not t
for (i = 1; i <= 3; i++) newImage("U" + i, "16-bit black", 8, 8, 1, 1, 1);
run("Concatenate...", "  title=Out1 image1=U1 image2=U2 image3=U3");
getDimensions(w, h, nc, nz, nt);
v = "" + nc + " " + nz + " " + nt;
Same(v, "1 3 1");
close("Out1");
// three 2-channel images, 0.25 um/px, the frame interval set on the first only;
// channel c of image i holds c * 1000 + i and is labelled "i.c"
for (i = 1; i <= 3; i++) {
	newImage("S" + i, "16-bit black", 8, 8, 2, 1, 1);
	for (c = 1; c <= 2; c++) {
		Stack.setChannel(c);
		setColor(c * 1000 + i);
		fillRect(0, 0, 8, 8);
		setMetadata("Label", "" + i + "." + c);
	}
	setVoxelSize(0.25, 0.25, 1, "micron");
}
selectImage("S1");
Stack.setFrameInterval(2.5);
run("Concatenate...", "  title=Out image1=S1 image2=S2 image3=S3");
getDimensions(w, h, nc, nz, nt);
v = "" + nImages + " " + getTitle() + " " + nc + " " + nz + " " + nt + " " + Stack.isHyperstack;
Same(v, "1 Out 2 1 3 1");
v = "";
for (p = 1; p <= 6; p++) {
	setSlice(p);
	v = v + " " + getPixel(0, 0) + " " + getMetadata("Label");
}
Same(v, " 1001 1.1 2001 1.2 1002 2.1 2002 2.2 1003 3.1 2003 3.2");
Stack.setPosition(2, 1, 3);
v = getPixel(0, 0);
Same(v, 2003);
getPixelSize(unit, pw, ph);
v = "" + unit + " " + pw + " " + Stack.getFrameInterval();
Same(v, "microns 0.25 2.5");
// keep leaves the sources; the sentinel may close the list
for (i = 1; i <= 2; i++) newImage("K" + i, "16-bit black", 8, 8, 2, 1, 1);
run("Concatenate...", "  title=Out2 keep image1=K1 image2=K2 image3=[-- None --]");
getDimensions(w, h, nc, nz, nt);
v = "" + nImages + " " + nc + " " + nt;
Same(v, "4 2 2");

//// concatenate-pads-mismatched-xy-and-discards-mismatched-calibration-with-no-error
Def = 'newImage("A", "16-bit black", 8, 8, 2, 1, 1); newImage("B", "16-bit black", 8, 8, 2, 1, 1); ';
Fails(Def + 'newImage("C", "8-bit black", 8, 8, 2, 1, 1); run("Concatenate...", "  title=Out image1=A image2=B image3=C");', "Images do not all have the same dimensions or type");
Fails(Def + 'newImage("C", "16-bit black", 8, 8, 3, 1, 1); run("Concatenate...", "  title=Out image1=A image2=B image3=C");', "Images do not all have the same dimensions or type");
// xy: 16 x 16, 16 x 16 and 12 x 12, each filled with 500
for (i = 1; i <= 3; i++) {
	size = 16;
	if (i == 3) size = 12;
	newImage("X" + i, "16-bit black", size, size, 2, 1, 1);
	run("Set...", "value=500 stack");
}
run("Concatenate...", "  title=Xy image1=X1 image2=X2 image3=X3");
getDimensions(w, h, nc, nz, nt);
Stack.setPosition(1, 1, 3);
v = "" + w + " " + h + " " + nc + " " + nt + " " + getPixel(8, 8) + " " + getPixel(15, 15);
Same(v, "16 16 2 3 500 0");
// calibration: 0.25 and 0.50 um/px
newImage("C1", "16-bit black", 8, 8, 2, 1, 1);
setVoxelSize(0.25, 0.25, 1, "micron");
newImage("C2", "16-bit black", 8, 8, 2, 1, 1);
setVoxelSize(0.5, 0.5, 1, "micron");
run("Concatenate...", "  title=Cal image1=C1 image2=C2");
getPixelSize(unit, pw, ph);
v = "" + nSlices + " " + unit + " " + pw;
Same(v, "4 pixels 1");

//// z-project-with-one-non-channel-axis-projects-that-axis-and-keeps-the-channels
// a 2-channel, 5-frame composite; plane (c, t) holds c * 1000 + t * 10
newImage("s", "16-bit composite-mode", 8, 8, 2, 1, 5);
for (c = 1; c <= 2; c++) for (t = 1; t <= 5; t++) {
	Stack.setPosition(c, 1, t);
	setColor(c * 1000 + t * 10);
	fillRect(0, 0, 8, 8);
}
methods = newArray("Max Intensity", "Average Intensity");
for (i = 0; i < 2; i++) {
	selectImage("s");
	run("Z Project...", "projection=[" + methods[i] + "]");
	getDimensions(w, h, nc, nz, nt);
	Stack.setChannel(1);
	v = "" + nc + " " + nz + " " + nt + " " + bitDepth() + " " + is("composite") + " " + getPixel(0, 0);
	Stack.setChannel(2);
	v = v + " " + getPixel(0, 0);
	if (i == 0) Same(v, "2 1 1 16 1 1050 2050");
	if (i == 1) Same(v, "2 1 1 16 1 1030 2030");
}

//// average-intensity-keeps-a-16-bit-stack-s-depth-and-rounds-so-a-mean-under-0-5-is-written-0
// three planes: 0, 0, 1 at one pixel and 0, 1, 1 at the other
function Fill(id) {
	selectImage(id);
	for (s = 1; s <= nSlices; s++) {
		setSlice(s);
		setPixel(0, 0, 0);  setPixel(1, 0, 0);
	}
	Stack.getDimensions(w, h, c, z, t);
	for (k = 0; k < z; k++) {
		Stack.setPosition(1, k + 1, 1);
		if (k == 2) setPixel(0, 0, 1);
		if (k >= 1) setPixel(1, 0, 1);
	}
}
function Projected(options) {
	run("Z Project...", options);
	r = "" + bitDepth() + ":" + getPixel(0, 0) + "," + getPixel(1, 0);
	close();
	return r;
}
newImage("plain", "16-bit black", 2, 1, 3);
id = getImageID();
Fill(id);
got = Projected("projection=[Average Intensity]");
Same(got, "16:0,1");
newImage("hyper", "16-bit black", 2, 1, 1, 3, 1);
id = getImageID();
Fill(id);
got = Projected("projection=[Average Intensity] all");
Same(got, "16:0,1");
newImage("two", "16-bit composite-mode", 2, 1, 2, 3, 1);
id = getImageID();
Fill(id);
got = Projected("projection=[Average Intensity] all");
Same(got, "16:0,1");
selectImage("two");
got = Projected("projection=[Average Intensity]");
Same(got, "16:0,1");

//// on-a-c-z-t-z-project-without-all-keeps-only-the-current-frame
CZT("s", 2, 4, 5);
// at frame 1 and at frame 3: one frame survives, the one the stack sits on
v = Project(1, "start=1 stop=4 projection=[Max Intensity]");
Same(v, "2 1 1: 1401");
v = Project(3, "start=1 stop=4 projection=[Max Intensity]");
Same(v, "2 1 1: 1403");
// all: each frame over z; start and stop still bound z
v = Project(1, "start=1 stop=4 projection=[Max Intensity] all");
Same(v, "2 1 5: 1401 1402 1403 1404 1405");
v = Project(1, "start=2 stop=3 projection=[Max Intensity] all");
Same(v, "2 1 5: 1301 1302 1303 1304 1305");
// all with no time axis: z projected, t stays 1
close("s");
CZT("s", 2, 4, 1);
v = Project(1, "start=1 stop=4 projection=[Max Intensity] all");
Same(v, "2 1 1: 1401");
function CZT(title, nc, nz, nt) {
	newImage(title, "16-bit black", 8, 8, nc, nz, nt);
	for (c = 1; c <= nc; c++) for (z = 1; z <= nz; z++) for (t = 1; t <= nt; t++) {
		Stack.setPosition(c, z, t);
		setColor(c * 1000 + z * 100 + t);
		fillRect(0, 0, 8, 8);
	}
}
// projects "s" from frame t, and returns the result's c z t and its channel-1 values
function Project(frame, options) {
	selectImage("s");
	Stack.setPosition(1, 1, frame);
	run("Z Project...", options);
	getDimensions(w, h, nc, nz, nt);
	s = "" + nc + " " + nz + " " + nt + ":";
	for (t = 1; t <= nt; t++) {
		Stack.setPosition(1, 1, t);
		s = s + " " + getPixel(0, 0);
	}
	close();
	return s;
}

//// a-stop-built-from-the-slice-count-truncates-a-time-projection
// a 2 x 1 x 5: plane (c, t) holds c * 1000 + 100 + t
newImage("s", "16-bit black", 8, 8, 2, 1, 5);
for (c = 1; c <= 2; c++) for (t = 1; t <= 5; t++) {
	Stack.setPosition(c, 1, t);
	setColor(c * 1000 + 100 + t);
	fillRect(0, 0, 8, 8);
}
getDimensions(w, h, channels, slices, frames);
ends = newArray("stop=" + slices, "stop=" + slices + " all", "stop=" + frames);
v = "";
for (i = 0; i < 3; i++) {
	selectImage("s");
	Stack.setPosition(1, 1, 1);
	run("Z Project...", "start=1 " + ends[i] + " projection=[Max Intensity]");
	v = v + " " + getPixel(0, 0);
	close();
}
Same(v, " 1101 1101 1105");

//// to-project-time-while-z-survives-flatten-c-z-onto-the-channel-axis
// a 2 x 4 x 5 composite: plane (c, z, t) holds c * 1000 + z * 100 + t
newImage("s", "16-bit composite-mode", 8, 8, 2, 4, 5);
for (c = 1; c <= 2; c++) for (z = 1; z <= 4; z++) for (t = 1; t <= 5; t++) {
	Stack.setPosition(c, z, t);
	setColor(c * 1000 + z * 100 + t);
	fillRect(0, 0, 8, 8);
}
getDimensions(w, h, c, z, t);
Stack.setDimensions(c * z, 1, t);
run("Z Project...", "start=1 stop=" + t + " projection=[Max Intensity] all");
Stack.setDimensions(c, z, 1);
rename("p");
v = "" + is("composite") + ":" + Values(c, z, 1);
Same(v, "1: 1105 2105 1205 2205 1305 2305 1405 2405");
// the source, declared back, holds every plane where it was
selectImage("s");
Stack.setDimensions(c, z, t);
v = Values(c, z, t);
want = Linear(c, z, t);
Same(v, want);
// Re-order Hyperstack moves the planes; projected, it is the same image
run("Re-order Hyperstack ...", "channels=[Channels (c)] slices=[Frames (t)] frames=[Slices (z)]");
run("Z Project...", "start=1 stop=" + t + " projection=[Max Intensity] all");
Stack.setDimensions(c, z, 1);
rename("r");
imageCalculator("Difference create stack", "p", "r");
Stack.getStatistics(n, mean, min, max);
Same(max, 0);
// the value of every plane, c fastest
function Values(nc, nz, nt) {
	s = "";
	for (k = 1; k <= nt; k++) for (j = 1; j <= nz; j++) for (i = 1; i <= nc; i++) {
		Stack.setPosition(i, j, k);
		s = s + " " + getPixel(0, 0);
	}
	return s;
}
function Linear(nc, nz, nt) {
	s = "";
	for (k = 1; k <= nt; k++) for (j = 1; j <= nz; j++) for (i = 1; i <= nc; i++) s = s + " " + (i * 1000 + j * 100 + k);
	return s;
}

//// swapping-z-and-t-with-stack-setdimensions-c-t-z-projects-the-wrong-planes
// a 2 x 4 x 5: plane (c, z, t) holds c * 1000 + z * 100 + t; the max over t at
// (c=1, z=1) is 1105
newImage("s", "16-bit black", 8, 8, 2, 4, 5);
for (c = 1; c <= 2; c++) for (z = 1; z <= 4; z++) for (t = 1; t <= 5; t++) {
	Stack.setPosition(c, z, t);
	setColor(c * 1000 + z * 100 + t);
	fillRect(0, 0, 8, 8);
}
Stack.setDimensions(2, 5, 4);
run("Z Project...", "start=1 stop=5 projection=[Max Intensity] all");
getDimensions(w, h, nc, nz, nt);
Stack.setDimensions(2, 4, 1);
Stack.setPosition(1, 1, 1);
v = "" + nc + " " + nz + " " + nt + " " + getPixel(0, 0);
Same(v, "2 1 4 1401");

//// both-one-pass-projections-match-the-duplicate-project-reassemble-loop-2-5-faster
// 2 x 7 x 12 planes of 512 x 512, in batch mode, 0.5 um/px,
// 3 s a frame, every plane labelled; plane (c, z, t) holds c * 1000 + z * 100 + t
setBatchMode(true);
newImage("s", "16-bit black", 512, 512, 2, 7, 12);
for (c = 1; c <= 2; c++) for (z = 1; z <= 7; z++) for (t = 1; t <= 12; t++) {
	Stack.setPosition(c, z, t);
	setColor(c * 1000 + z * 100 + t);
	fillRect(0, 0, 512, 512);
	setMetadata("Label", "x");
}
setVoxelSize(0.5, 0.5, 1, "micron");
Stack.setFrameInterval(3);
// routes 0 and 1 project z per frame, 2 and 3 t per slice: one pass, then the
// loop. A route's time is 8 runs back to back (over 100 ms for the fastest),
// the best of 4 rounds after a warm-up round
best = newArray(1e9, 1e9, 1e9, 1e9);
for (r = 0; r < 5; r++) for (k = 0; k < 4; k++) {
	t0 = getTime();
	for (j = 0; j < 8; j++) { close("R" + k); Route(k); rename("R" + k); }
	if (r > 0) best[k] = minOf(best[k], getTime() - t0);
}
names = newArray("z per frame", "", "t per slice");
for (k = 0; k < 4; k += 2) {
	imageCalculator("Difference create stack", "R" + k, "R" + (k + 1));
	Stack.getStatistics(n, mean, min, max);
	Same(max, 0);
	selectImage("R" + k);
	getPixelSize(unit, pw, ph);
	v = "" + unit + " " + pw + " [" + getMetadata("Label") + "]";
	Same(v, "microns 0.5 []");
	// the entry measured 2-5x; 1.5x leaves room for a loaded machine
	x = best[k + 1] / best[k];
	want = names[k] + ": the one pass is at least 1.5x faster";
	v = want;
	if (x < 1.5) v = names[k] + ": the one pass is " + d2s(x, 2) + "x faster";
	Same(v, want);
}
selectImage("R0");
v = Stack.getFrameInterval();
Same(v, 3);
function Route(k) {
	selectImage("s");
	if (k == 0) run("Z Project...", "start=1 stop=7 projection=[Max Intensity] all");
	if (k == 2) {
		Stack.setDimensions(14, 1, 12);
		run("Z Project...", "start=1 stop=12 projection=[Max Intensity] all");
		Stack.setDimensions(2, 7, 1);
		selectImage("s");
		Stack.setDimensions(2, 7, 12);
		selectImage("MAX_s");
	}
	if (k == 1 || k == 3) {
		keys = "";
		count = 12;
		last = 7;
		if (k == 3) { count = 7; last = 12; }
		for (i = 1; i <= count; i++) {
			selectImage("s");
			if (k == 1) run("Duplicate...", "title=f duplicate frames=" + i);
			if (k == 3) run("Duplicate...", "title=f duplicate slices=" + i);
			run("Z Project...", "start=1 stop=" + last + " projection=[Max Intensity]");
			rename("P" + i);
			close("f");
			keys = keys + " image" + i + "=P" + i;
		}
		run("Concatenate...", "  title=C" + keys);
		if (k == 3) Stack.setDimensions(2, 7, 1);
	}
}

//// grouped-z-project-ignores-group-on-a-hyperstack
// a 2 x 4 x 5 and a 1 x 4 x 5: plane (c, z, t) holds c * 1000 + z * 100 + t;
// group=4 is ignored, and the result is an ungrouped Z Project's: frame 1 only
for (nc = 2; nc >= 1; nc--) {
	newImage("s", "16-bit black", 8, 8, nc, 4, 5);
	for (c = 1; c <= nc; c++) for (z = 1; z <= 4; z++) for (t = 1; t <= 5; t++) {
		Stack.setPosition(c, z, t);
		setColor(c * 1000 + z * 100 + t);
		fillRect(0, 0, 8, 8);
	}
	Stack.setPosition(1, 1, 1);
	run("Grouped Z Project...", "projection=[Max Intensity] group=4");
	g = Planes();
	selectImage("s");
	run("Z Project...", "start=1 stop=4 projection=[Max Intensity]");
	plain = Planes();
	if (nc == 2) Same(g, " 1401 2401");
	if (nc == 1) Same(g, " 1401");
	Same(g, plain);
	close("*");
}
function Planes() {
	s = "";
	for (p = 1; p <= nSlices; p++) {
		setSlice(p);
		s = s + " " + getPixel(0, 0);
	}
	return s;
}


//// stack-setdimensions-re-labels-the-axes-and-moves-no-pixels
// six planes holding 10 .. 60
newImage("s", "8-bit black", 4, 4, 6);
for (p = 1; p <= 6; p++) {
	setSlice(p);
	setColor(10 * p);
	fillRect(0, 0, 4, 4);
}
Stack.setDimensions(1, 1, 6);
Stack.setDimensions(2, 1, 3);
v = "";
for (p = 1; p <= 6; p++) {
	setSlice(p);
	v = v + " " + getPixel(0, 0);
}
Same(v, " 10 20 30 40 50 60");
// (c, t) reads c fastest
v = "";
for (t = 1; t <= 3; t++) for (c = 1; c <= 2; c++) {
	Stack.setPosition(c, 1, t);
	v = v + " " + getPixel(0, 0);
}
Same(v, " 10 20 30 40 50 60");

//// stack-setchannel-n-does-not-throw-on-a-single-image-stack-setdisplaymode-does
// a single image, a plain stack at slice 3, an RGB image: no error, and channel 1
Runs('newImage("s", "8-bit black", 20, 20, 1); Stack.setChannel(2); Stack.getPosition(c, z, t); Mark(c);'
	+ ' newImage("p", "8-bit black", 20, 20, 4); setSlice(3); Stack.setChannel(2); Stack.getPosition(c, z, t); Mark(" " + c + "," + z);'
	+ ' newImage("r", "RGB black", 20, 20, 1); Stack.setChannel(2); Stack.getPosition(c, z, t); Mark(" " + c);');
m = Marks();
Same(m, "1 1,3 1");
// setSlice, setFrame and setPosition clamp on a single image as well
Runs('newImage("s", "8-bit black", 20, 20, 1); Stack.setSlice(3); Stack.setFrame(2); Stack.setPosition(2, 2, 2); Stack.getPosition(c, z, t); Mark("" + c + "," + z + "," + t);');
m = Marks();
Same(m, "1,1,1");
calls = newArray('setDisplayMode("color")', 'getDisplayMode(mode)', 'setActiveChannels("1")', 'getActiveChannels(s)', 'toggleChannel(1)', 'setDimensions(1, 1, 1)', 'getStatistics(n, mean)', 'swap(1, 1)');
for (i = 0; i < calls.length; i++) Fails('newImage("s", "8-bit black", 20, 20, 1); Stack.' + calls[i] + ';', "Stack required");
// on a plain stack three of them stop, and the rest run
comp = newArray('setDisplayMode("color")', 'getActiveChannels(s)', 'toggleChannel(1)');
for (i = 0; i < comp.length; i++) Fails('newImage("p", "8-bit black", 20, 20, 4); Stack.' + comp[i] + ';', "Composite image required");
Runs('newImage("p", "8-bit black", 20, 20, 4); Stack.getDisplayMode(mode); Stack.setActiveChannels("1"); Stack.setDimensions(1, 4, 1); Stack.getStatistics(n, mean); Stack.swap(1, 2);');
// the control: on a composite the display call runs
Runs('newImage("c", "8-bit black", 20, 20, 2, 1, 1); Stack.setDisplayMode("color"); Stack.setChannel(2); Stack.getPosition(c, z, t); Mark(c);');
m = Marks();
Same(m, "2");

//// stack-setchannel-past-the-channel-count-clamps-so-nslices-is-not-a-channel-loop-bound
newImage("h", "8-bit black", 4, 4, 2, 1, 10);
Same(nSlices, 20);
Stack.setPosition(2, 1, 1);
setMetadata("Label", "second");
Stack.setPosition(1, 1, 1);
Stack.setChannel(3);
Stack.getPosition(c, z, t);
Same(c, 2);
label = getInfo("slice.label");
Same(label, "second");
// a channel loop bounded on nSlices: the last channel's entry ends at nSlices
pos = newArray(2);
for (i = 1; i <= nSlices; i++) {
	Stack.setChannel(i);
	Stack.getPosition(c, z, t);
	pos[c - 1] = i;
}
Same(pos[0], 1);
Same(pos[1], 20);
// Duplicate given a channel past the count: every channel and frame, no error
run("Duplicate...", "title=past duplicate channels=5");
getDimensions(w, h, c, z, t);
v = "" + c + " " + z + " " + t;
Same(v, "2 1 10");

//// on-a-plain-stack-duplicate-ignores-frames-slices-and-channels
setBatchMode(true);
newImage("s", "8-bit black", 16, 16, 5);
for (i = 1; i <= 5; i++) {
	setSlice(i);
	run("Set...", "value=" + d2s(10 * i, 0) + " slice");
}
Stack.setDimensions(1, 1, 5);
Same(Stack.isHyperstack, 0);
src = getImageID();
keys = newArray("frames=3", "channels=1 frames=3", "frames=1", "frames=1-2");
for (k = 0; k < keys.length; k++) {
	selectImage(src);
	run("Duplicate...", "title=d duplicate " + keys[k]);
	Same(nSlices, 5);
	close();
}
// a one-channel z stack alike
selectImage(src);
Stack.setDimensions(1, 5, 1);
run("Duplicate...", "title=d duplicate slices=3");
Same(nSlices, 5);
close();
// one plane: setSlice, then a Duplicate without duplicate; a range: range=
selectImage(src);
setSlice(3);
run("Duplicate...", "title=d");
getRawStatistics(n, mean);
Same("" + nSlices + " " + mean, "1 30");
close();
selectImage(src);
run("Duplicate...", "title=d duplicate range=2-3");
Same(nSlices, 2);
close();
// one channel out of a c x t composite is a plain stack too
newImage("c", "8-bit composite-mode", 16, 16, 2, 1, 5);
run("Duplicate...", "title=one duplicate channels=2");
Same(Stack.isHyperstack, 0);
run("Duplicate...", "title=d duplicate frames=1");
Same(nSlices, 5);

//// without-duplicate-duplicate-of-a-composite-in-composite-mode-copies-every-channel-of-the-current-plane
setBatchMode(true);
// each plane holds c * 100 + t
newImage("c", "16-bit black", 8, 8, 3, 1, 4);
for (i = 1; i <= nSlices; i++) {
	setSlice(i);
	Stack.getPosition(c, z, t);
	run("Set...", "value=" + d2s(c * 100 + t, 0) + " slice");
}
src = getImageID();
modes = newArray("composite", "color", "grayscale");
wants = newArray("3 1 1 composite 103 203 303", "1 1 1 plain 203", "1 1 1 plain 203");
for (m = 0; m < 3; m++) {
	selectImage(src);
	Stack.setDisplayMode(modes[m]);
	Stack.setPosition(2, 1, 3);
	run("Duplicate...", "title=plain");
	s = Copied();                      Same(s, wants[m]);
	close();
	// the plane named: channel 2 of frame 3 alone, in every mode
	selectImage(src);
	run("Duplicate...", "title=named duplicate channels=2 frames=3");
	s = Copied();                      Same(s, "1 1 1 plain 203");
	close();
}
// with z: every channel at the current z and frame; slices= names the plane
newImage("z", "16-bit black", 8, 8, 2, 3, 2);
for (i = 1; i <= nSlices; i++) {
	setSlice(i);
	Stack.getPosition(c, z, t);
	run("Set...", "value=" + d2s(c * 100 + z * 10 + t, 0) + " slice");
}
Stack.setDisplayMode("composite");
zid = getImageID();
Stack.setPosition(2, 2, 2);
run("Duplicate...", "title=plain");
s = Copied();                          Same(s, "2 1 1 composite 122 222");
close();
selectImage(zid);
run("Duplicate...", "title=named duplicate channels=2 slices=2 frames=2");
s = Copied();                          Same(s, "1 1 1 plain 222");
function Copied() {
	getDimensions(cw, ch, cc, cz, ct);
	cs = "" + cc + " " + cz + " " + ct + " ";
	if (is("composite")) cs = cs + "composite";
	else cs = cs + "plain";
	for (ci = 1; ci <= nSlices; ci++) {
		setSlice(ci);
		cs = cs + " " + d2s(getPixel(0, 0), 0);
	}
	return cs;
}

//// run-duplicate-duplicate-channels-1-2-4-returns-channel-1-alone
// Planes(): channels and frames, then each plane's value/label, channel by channel
function Planes() {
	getDimensions(w, h, c, z, t);
	s = "" + c + "c " + t + "t:";
	for (ch = 1; ch <= c; ch++) for (f = 1; f <= t; f++) { Stack.setPosition(ch, 1, f); s = s + " " + getPixel(0, 0) + "/" + getInfo("slice.label"); }
	return s;
}
function Lut() { getLut(r, g, b); return "" + r[255] + "," + g[255] + "," + b[255]; }
// Build(): every plane holds 100 x channel + frame, labelled cCtT, LUTs red, green, blue, magenta
function Build(title, channels, slices, frames) {
	newImage(title, "16-bit black", 16, 16, channels, slices, frames);
	luts = newArray("Red", "Green", "Blue", "Magenta");
	for (ch = 1; ch <= channels; ch++) {
		for (z = 1; z <= slices; z++) for (f = 1; f <= frames; f++) {
			Stack.setPosition(ch, z, f);
			run("Set...", "value=" + (100 * ch + f));
			setMetadata("Label", "c" + ch + "t" + f);
		}
		Stack.setChannel(ch);
		run(luts[ch - 1]);
	}
}
// a check starts out of batch mode only with an ImageJ instance, where images are shown;
// it stays hidden until the shown cuts, so that no other window can become current
shown = !is("Batch Mode");
setBatchMode(true);
Build("src", 4, 1, 3);
one = "1c 3t: 101/c1t1 102/c1t2 103/c1t3";
run("Duplicate...", "title=d duplicate channels=1,2,4");
p = Planes();  Same(p, one);
// a list is not read at all: 2,4 gives channel 1 as well
selectImage("src");
run("Duplicate...", "title=e duplicate channels=2,4");
p = Planes();  Same(p, one);
selectImage("src");
run("Duplicate...", "title=f duplicate channels=1-2");
p = Planes();  Same(p, "2c 3t: 101/c1t1 102/c1t2 103/c1t3 201/c2t1 202/c2t2 203/c2t3");
// the whole image, then the channel deleted: every frame, label and LUT of the rest
selectImage("src");
run("Duplicate...", "title=cut duplicate");
Stack.setChannel(3);
run("Delete Slice", "delete=channel");
p = Planes();  Same(p, "3c 3t: 101/c1t1 102/c1t2 103/c1t3 201/c2t1 202/c2t2 203/c2t3 401/c4t1 402/c4t2 403/c4t3");
kept = "";
for (k = 1; k <= 3; k++) { Stack.setChannel(k); l = Lut(); kept = kept + l + " "; }
Same(kept, "255,0,0 0,255,0 255,0,255 ");
selectImage("src");
p = Planes();  Same(p, "4c 3t: 101/c1t1 102/c1t2 103/c1t3 201/c2t1 202/c2t2 203/c2t3 301/c3t1 302/c3t2 303/c3t3 401/c4t1 402/c4t2 403/c4t3");
// one channel with frames left is still a composite, with its own LUT and labels
Build("framed", 3, 1, 2);
Stack.setChannel(3);  run("Delete Slice", "delete=channel");
Stack.setChannel(2);  run("Delete Slice", "delete=channel");
p = Planes();
l = Lut();
c = is("composite");
p = p + " " + l + " " + c;
Same(p, "1c 2t: 101/c1t1 102/c1t2 255,0,0 1");
// with no frames left, one plane or two z planes, it is not: hidden in batch mode the LUT
// is a deleted channel's (blue on one plane, green on two), shown in a window its own.
// Value, composite, the label by getInfo and by getMetadata (on one plane getInfo reads
// none), the LUT
function Cut(slices) {
	Build("three", 3, slices, 1);
	Stack.setChannel(3);  run("Delete Slice", "delete=channel");
	Stack.setChannel(2);  run("Delete Slice", "delete=channel");
	Stack.setPosition(1, 1, 1);
	lut = Lut();
	return "" + getPixel(0, 0) + " " + is("composite") + " [" + getInfo("slice.label") + "|" + getMetadata("Label") + "] " + lut;
}
plane = Cut(1);  Same(plane, "101 0 [|c1t1] 0,0,255");
plane = Cut(2);  Same(plane, "101 0 [c1t1|c1t1] 0,255,0");
// shown, each cut is the only image open, so no other window can become current
if (shown) {
	close("*");
	setBatchMode(false);
	plane = Cut(1);  Same(plane, "101 0 [|c1t1] 255,0,0");
	close("*");
	plane = Cut(2);  Same(plane, "101 0 [c1t1|c1t1] 255,0,0");
}

//// one-channel-duplicated-out-of-a-c-t-hyperstack-is-not-a-hyperstack-and-z-project-projects-its-time-axis
newImage("h", "16-bit black", 4, 4, 2, 1, 10);
for (c = 1; c <= 2; c++) {
	for (t = 1; t <= 10; t++) {
		Stack.setPosition(c, 1, t);
		run("Set...", "value=" + (c * 1000 + t * 10));
	}
}
run("Duplicate...", "title=one duplicate channels=1");
hs = Stack.isHyperstack;
Same(hs, 0);
getDimensions(w, h, c, z, t);
d = "" + c + " " + z + " " + t;
Same(d, "1 1 10");
run("Z Project...", "projection=[Min Intensity]");
Same(getPixel(0, 0), 1010);
selectImage("one");
run("Z Project...", "projection=[Max Intensity]");
Same(getPixel(0, 0), 1100);

//// a-plain-hyperstack-has-one-display-range-and-one-lut-for-all-its-channels-and-no-display-mode [display]
// The importer's part (a file of more than seven channels opened plain) needs
// Bio-Formats, and is not checked here; this is a plain hyperstack made by setDimensions
setBatchMode(true);
newImage("p", "16-bit ramp", 32, 32, 30);
Stack.setDimensions(10, 1, 3);
Same("" + is("composite") + " " + Stack.isHyperstack, "0 1");
Stack.setChannel(1);
setMinAndMax(0, 100);
Stack.setChannel(2);
setMinAndMax(0, 500);
Stack.setChannel(1);
getMinAndMax(lo, hi);
Same(hi, 500);
r = newArray(256);
g = newArray(256);
b = newArray(256);
for (i = 0; i < 256; i++) r[i] = i;
Stack.setChannel(3);
setLut(r, g, b);
Stack.setChannel(4);
getLut(r4, g4, b4);
Same("" + r4[255] + " " + g4[255], "255 0");
Fails('newImage("q", "8-bit black", 16, 16, 6); Stack.setDimensions(3, 1, 2); Stack.setDisplayMode("composite");', "");
// open() gives its TIFF back a composite
tif = getDirectory("temp") + "ijmtest plain10.tif";
saveAs("Tiff", tif);
close();
open(tif);
Same(is("composite"), 1);
close();
del = File.delete(tif);
// Make Composite: the title, a property, the selection and the calibration kept, a new ID
newImage("p", "16-bit ramp", 32, 32, 30);
Stack.setDimensions(10, 1, 3);
rename("named");
id = getImageID();
Property.set("ijmtest.k", "kept");
setVoxelSize(0.25, 0.25, 1, "micron");
makeRectangle(2, 2, 10, 10);
run("Make Composite", "display=Composite");
getPixelSize(u, pw, ph);
k = Property.get("ijmtest.k");
Same("" + is("composite") + " " + getTitle() + " " + k + " " + selectionType() + " " + pw, "1 named kept 0 0.25");
idNow = getImageID();
moved = 1;
if (idNow == id) moved = 0;
Same(moved, 1);
// of ten channels it is in color mode, and composite mode is not taken
Stack.getDisplayMode(m);
Same(m, "color");
Stack.setDisplayMode("composite");
Stack.getDisplayMode(m);
Same(m, "color");
