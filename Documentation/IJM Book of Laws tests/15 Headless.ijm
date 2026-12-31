// IJM Book of Laws tests: Headless. One check per [TESTED] entry, named by the slug
// of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// A rule about the launched process itself (its exit, its console, a run
// that ends) is checked from outside it, in "15 Headless launcher.sh".
// A rule that a command fails silently headless is checked unflagged:
// headless it asserts the failure, and in a JVM that is not headless the
// same lines are the control, doing the work.

//// unattended-getinfo-log-is-print-goes-to-stdout-so-write-what-must-be-read-back-to-a-file
inst = eval("script", "'' + (Packages.ij.IJ.getInstance() == null);");
if (inst != "true") Skip("needs no ImageJ main window: with one, print() keeps a Log");
before = getInfo("log");
Same(before, "");
print("ijmtest 15 line");
after = getInfo("log");
Same(after, "");
logNull = eval("script", "'' + (Packages.ij.IJ.getLog() == null);");
Same(logNull, "true");
// the line went to standard output: captured from a second interpreter
p = Printed("print(\"ijmtest 15 child\"); s = getInfo(\"log\"); Mark(lengthOf(s));");
went = indexOf(p, "ijmtest 15 child") >= 0;
Same(went, 1);
m = Marks();
Same(m, "0");

//// runmacro-path-arg-runs-another-macro-file-headless-and-an-exit-inside-it-ends-only-that-macro [headless]
p = getDirectory("temp") + "ijmtest 15 runMacro.ijm";
File.saveString('q = call("java.lang.System.setProperty", "ijmtest.15", getInfo("macro.filepath") + "|" + getArgument());\nexit();\nq = call("java.lang.System.setProperty", "ijmtest.15", "ran past exit");\n', p);
q = call("java.lang.System.setProperty", "ijmtest.15", "");
r = runMacro(p, "an argument");
got = call("java.lang.System.getProperty", "ijmtest.15");
Same(got, p + "|an argument");
q = File.delete(p);

//// analyze-particles-runs-headless-on-the-fiji-2-18-launcher
// three particles, raw-thresholded and then as a mask, for both outputs, in
// every run, headless included
setBatchMode(true);
newImage("M", "8-bit black", 64, 64, 1);
setColor(255);
makeRectangle(4, 4, 10, 10);  fill();
makeRectangle(30, 4, 6, 6);  fill();
makeOval(10, 30, 16, 16);  fill();
run("Select None");
setThreshold(255, 255);
run("Analyze Particles...", "display clear");
n = nResults;
setOption("BlackBackground", true);
run("Convert to Mask");
run("Analyze Particles...", "show=[Count Masks]");
m = nImages - 1;
got = "rows " + n + ", images made " + m;
Same(got, "rows 3, images made 1");

//// under-batch-analyze-particles-runs [display]
hl = eval("script", "'' + Packages.java.awt.GraphicsEnvironment.isHeadless();");
Same(hl, "false");
setBatchMode(true);
newImage("M", "8-bit black", 64, 64, 1);
setColor(255);
makeRectangle(4, 4, 10, 10);  fill();
makeRectangle(30, 4, 6, 6);  fill();
makeOval(10, 30, 16, 16);  fill();
getStatistics(disc);
run("Select None");
setThreshold(255, 255);
// Black background off, for the entry's inverting LUT
setOption("BlackBackground", false);
run("Convert to Mask");
run("Set Measurements...", "area redirect=None decimal=3");
run("Analyze Particles...", "display clear record");
n = nResults;  Same(n, 3);
a = getResult("Area", 0);  Same(a, 100);
a = getResult("Area", 1);  Same(a, 36);
a = getResult("Area", 2);  Same(a, disc);
x = getResult("XStart", 1);  Same(x, 30);
y = getResult("YStart", 1);  Same(y, 4);
// a size range that leaves the small square out
run("Analyze Particles...", "size=50-Infinity show=Masks");
t = getTitle();  Same(t, "Mask of M");
inv = is("Inverting LUT");  Same(inv, 1);
v = getPixel(8, 8);  Same(v, 255);
v = getPixel(32, 6);  Same(v, 0);
v = getPixel(18, 38);  Same(v, 255);

//// analyze-skeleton-2d-3d-writes-no-rows-without-an-imagej-instance-and-fails-silently
// a cross: one junction, four branches. Headless and under -batch there is no
// ImageJ instance; under -macro there is
inst = eval("script", "'' + (Packages.ij.IJ.getInstance() != null);");
setBatchMode(true);
// a control: rows do reach this macro
newImage("M", "8-bit black", 8, 8, 1);
run("Measure");
n = nResults;
Same(n, 1);
close("M");
run("Clear Results");
newImage("S", "8-bit black", 32, 32, 1);
setColor(255);
drawLine(4, 16, 28, 16);
drawLine(16, 4, 16, 28);
run("Analyze Skeleton (2D/3D)", "prune=none");
n = nResults;
// it runs either way, and tags the skeleton
made = "no image";
if (nImages > 1) { selectImage(2); made = getTitle() + ", junction " + getPixel(16, 16) + ", end " + getPixel(4, 16); }
Same(made, "Tagged skeleton, junction 70, end 30");
// the entry: the rows arrive only with an instance
rows = "rows " + n + ", an instance " + inst;
if (inst == "true") Same(rows, "rows 1, an instance true");
else Same(rows, "rows 0, an instance false");

//// under-the-batch-launcher-analyze-skeleton-2d-3d-fills-no-results-table-with-show-its-branch-information-table-fills [display]
inst = eval("script", "'' + (Packages.ij.IJ.getInstance() != null);");
if (inst == "true") Skip("needs no ImageJ instance: with one, the Results table fills");
// a cross: one junction, four branches of 12 px
setBatchMode(true);
newImage("S", "8-bit black", 32, 32, 1);
setColor(255);
drawLine(4, 16, 28, 16);
drawLine(16, 4, 16, 28);
src = getImageID();
run("Clear Results");
run("Analyze Skeleton (2D/3D)", "prune=none show");
n = nResults;
Same(n, 0);
rows = Table.size("Branch information");
Same(rows, 4);
length = Table.get("Branch length", 0, "Branch information");
some = length > 0;
Same(some, 1);
selectImage("Tagged skeleton");
got = "" + getPixel(16, 16) + " " + getPixel(4, 16);
Same(got, "70 30");
// the class with its silent flag gives the same branches, and opens no window
selectImage(src);
code = "(function() { try {"
	+ " var imp = Packages.ij.WindowManager.getImage(" + d2s(src, 0) + ");"
	+ " var before = 0, after = 0, w = java.awt.Window.getWindows(), i;"
	+ " for (i = 0; i < w.length; i++) if (w[i].isVisible()) before++;"
	+ " var as = new Packages.sc.fiji.analyzeSkeleton.AnalyzeSkeleton_(); as.setup('', imp);"
	+ " as.run(0, false, false, null, true, false);"
	+ " var g = as.getGraphs(), n = 0;"
	+ " for (i = 0; i < g.length; i++) n += g[i].getEdges().size();"
	+ " w = java.awt.Window.getWindows();"
	+ " for (i = 0; i < w.length; i++) if (w[i].isVisible()) after++;"
	+ " return n + ' ' + (after - before);"
	+ " } catch (e) { return 'ERROR|' + e; } })();";
r = eval("script", code);
Same(r, "4 0");
t = eval("script", "var w = java.awt.Window.getWindows(); for (var i = 0; i < w.length; i++) if (('' + w[i].getName()).indexOf('Branch information') >= 0 || ('' + (w[i].getTitle ? w[i].getTitle() : '')).indexOf('Branch information') >= 0) w[i].dispose(); '';");

//// bio-formats-windowless-importer-does-not-run-headless-and-run-returns-having-opened-nothing
hl = eval("script", "'' + Packages.java.awt.GraphicsEnvironment.isHeadless();");
p = getDirectory("temp") + "ijmtest 15 importer.tif";
setBatchMode(true);
newImage("src", "16-bit black", 8, 6, 1);
setPixel(2, 3, 1234);
saveAs("Tiff", p);
close("*");
run("Bio-Formats Windowless Importer", "open=[" + p + "]");
n = nImages;
if (hl == "true") Same(n, 0);
else { Same(n, 1); v = getPixel(2, 3); Same(v, 1234); }
q = File.delete(p);

//// ext-openimageplus-path-opens-a-proprietary-format-headless [headless]
// no proprietary file can be built: a TIFF goes through the same reader call
p = getDirectory("temp") + "ijmtest 15 ext.tif";
setBatchMode(true);
newImage("src", "16-bit black", 8, 6, 1);
setPixel(2, 3, 1234);
saveAs("Tiff", p);
close("*");
run("Bio-Formats Macro Extensions");
Ext.openImagePlus(p);
n = nImages;  Same(n, 1);
w = getWidth();  Same(w, 8);
v = getPixel(2, 3);  Same(v, 1234);
q = File.delete(p);

//// from-a-script-loci-plugins-bf-openimageplus-runs-headless [headless]
p = getDirectory("temp") + "ijmtest 15 bf.tif";
setBatchMode(true);
newImage("src", "16-bit black", 8, 6, 1);
setPixel(2, 3, 1234);
saveAs("Tiff", p);
close("*");
q = call("java.lang.System.setProperty", "ijmtest.15", p);
Open = "var o = new IO(); o.setId(java.lang.System.getProperty('ijmtest.15'));"
	+ "o.setOpenAllSeries(true); o.setVirtual(false); o.setQuiet(true);"
	+ "o.setStackFormat(IO.VIEW_HYPERSTACK); o.setStackOrder(IO.ORDER_XYCZT);"
	+ "var imps = Packages.loci.plugins.BF.openImagePlus(o);"
	+ "imps.length + ' ' + imps[0].getWidth() + ' ' + imps[0].getProcessor().getPixel(2, 3);";
r = eval("script", "var IO = Packages.loci.plugins['in'].ImporterOptions;" + Open);
Same(r, "1 8 1234");
// the package written with a dot resolves as well
r = eval("script", "var IO = Packages.loci.plugins.in.ImporterOptions;" + Open);
Same(r, "1 8 1234");
// in as a name of your own is refused, and a refused script returns ""
r = eval("script", "var in = 1; 'accepted';");
Same(r, "");
q = File.delete(p);

//// is-batch-mode-is-always-1-headless-and-setbatchmode-false-still-discards-hidden-images [headless]
function Titles() { s = "open:"; for (i = 1; i <= nImages; i++) { selectImage(i); s = s + " " + getTitle(); } return s; }
b = is("Batch Mode");
Same(b, 1);
newImage("a", "8-bit black", 8, 8, 1);
newImage("b", "8-bit black", 8, 8, 1);
t = Titles();
Same(t, "open: a b");
setBatchMode(false);
b = is("Batch Mode");
Same(b, 1);
// the entry: it still discards the hidden image that is not active
t = Titles();
Same(t, "open: b");

//// find-maxima-runs-headless-both-output-forms
// three peaks of different heights in a row, in every run, headless included
setBatchMode(true);
newImage("p", "32-bit black", 64, 32, 1);
for (y = 0; y < 32; y++) for (x = 0; x < 64; x++) {
	v = 100 * exp(-(pow(x - 12, 2) + pow(y - 16, 2)) / 32) + 150 * exp(-(pow(x - 32, 2) + pow(y - 16, 2)) / 32);
	setPixel(x, y, v + 200 * exp(-(pow(x - 52, 2) + pow(y - 16, 2)) / 32));
}
run("Find Maxima...", "prominence=10 output=[Point Selection]");
getSelectionCoordinates(xs, ys);
s = "points:";
for (i = 0; i < xs.length; i++) s = s + " " + xs[i] + "," + ys[i];
Same(s, "points: 52,16 32,16 12,16");
run("Select None");
run("Find Maxima...", "prominence=10 output=[Segmented Particles]");
t = getTitle();  Same(t, "p Segmented");
// the particles 255, cut by a line of 0 between each two peaks, and nothing else
z = 0;
for (x = 0; x < 64; x++) if (getPixel(x, 16) == 0) z++;
getHistogram(vals, counts, 256);
other = getWidth() * getHeight() - counts[0] - counts[255];
s = "" + bitDepth() + "-bit, peaks " + getPixel(12, 16) + " " + getPixel(32, 16) + " " + getPixel(52, 16) + ", 0 in their row " + z + ", other values " + other;
Same(s, "8-bit, peaks 255 255 255, 0 in their row 2, other values 0");

//// these-commands-are-byte-identical-to-the-gui
// each step's pixels as one exact number; the numbers are an ImageJ
// instance's (the -macro run), and every run must give them
setBatchMode(true);
setOption("BlackBackground", true);
random("seed", 15);
newImage("a", "32-bit black", 32, 32, 1);
for (y = 0; y < 32; y++) for (x = 0; x < 32; x++) setPixel(x, y, random() * 100);
// two overlapping discs, for Watershed to cut
setColor(400);
makeOval(4, 8, 14, 14);
fill();
makeOval(15, 8, 14, 14);
fill();
run("Select None");
g = Digest();  Same(g, "75252851.033114");
run("Gaussian Blur...", "sigma=1.5");
g = Digest();  Same(g, "75212858.281479");
run("Duplicate...", "title=b");
run("Median...", "radius=2");
g = Digest();  Same(g, "74449898.042889");
run("Maximum...", "radius=1");
g = Digest();  Same(g, "89217564.946129");
imageCalculator("Subtract create 32-bit", "b", "a");
g = Digest();  Same(g, "14004706.663860");
selectImage("a");
setAutoThreshold("Otsu dark");
getThreshold(lo, hi);
g = d2s(lo, 9);  Same(g, "209.738645127");
setThreshold(lo, hi);
run("Convert to Mask");
g = Digest();  Same(g, "36216120.000000");
run("Watershed");
g = Digest();  Same(g, "34901085.000000");
setColor(128);
floodFill(9, 15);
getHistogram(v, counts, 256);
getStatistics(area, mean);
g = "" + counts[0] + " " + counts[128] + " " + counts[255] + " " + d2s(mean, 9);  Same(g, "739 152 133 52.120117188");
setThreshold(128, 128);
run("Create Selection");
getSelectionBounds(x, y, w, h);
g = "" + x + " " + y + " " + w + " " + h;  Same(g, "4 8 13 14");
run("Create Mask");
g = Digest();  Same(g, "18414825.000000");
selectImage("a");
run("Select None");
run("Restore Selection");
getSelectionBounds(x, y, w, h);
g = "" + x + " " + y + " " + w + " " + h;  Same(g, "4 8 13 14");
run("Add Selection...");
run("Select None");
Overlay.activateSelection(0);
getSelectionBounds(x, y, w, h);
g = "" + x + " " + y + " " + w + " " + h;  Same(g, "4 8 13 14");
function Digest() {
	getDimensions(dw, dh, dc, dz, df);
	sum = 0;
	for (j = 0; j < dh; j++) for (i = 0; i < dw; i++) sum = sum + getPixel(i, j) * (1 + i + j * dw);
	return d2s(sum, 6);
}

//// these-ran-headless-without-an-error [headless]
newImage("t", "8-bit black", 40, 40, 1);
setBatchMode("show");
setBatchMode("hide");
setLocation(10, 10);
q = call("ij.Macro.setOptions", "x");
Dialog.create("t");
Dialog.setLocation(5, 5);
Dialog.show();
wait(1);
makeOval(4, 4, 10, 10);
Overlay.addSelection("red", 1, "red");
makeRectangle(20, 20, 10, 10);
Overlay.addSelection("green", 1);
run("Select None");
run("Flatten");
d = bitDepth();  Same(d, 24);
v = getPixel(9, 9) & 0xffffff;  Same(v, 0xff0000);
v = getPixel(20, 25) & 0xffffff;  Same(v, 0x00ff00);
v = getPixel(25, 25) & 0xffffff;  Same(v, 0);

//// settool-throws-headless [headless]
Runs('if (0) setTool("rectangle");');
Fails('setTool("rectangle");', "NullPointerException");

//// getinfo-java-awt-headless-is-true-headless-and-invalid-key-in-the-gui
// a JVM that is not headless, the GUI's included, has no such property
hl = eval("script", "'' + Packages.java.awt.GraphicsEnvironment.isHeadless();");
v = getInfo("java.awt.headless");
if (hl == "true") Same(v, "true");
else Same(v, "Invalid key");

//// roimanager-throws-headless-roimanager-reset-included [headless]
Fails('roiManager("reset");', "HeadlessException");
Fails('newImage("t", "8-bit black", 8, 8, 1); makeRectangle(1, 1, 3, 3); roiManager("add");', "HeadlessException");

//// a-non-blocking-dialog-cannot-run-headless-and-a-plain-one-needs-its-options-set-before-dialog-create [headless]
q = call("ij.Macro.setOptions", "");
Fails('Mark(1); Dialog.createNonBlocking("t"); Mark(2); Dialog.show();', "VerifyError: Bad type on operand stack");
m = Marks();  Same(m, "1");
// with no options a plain one refuses inside Dialog.create, so options set after it are too late
Fails('Mark(1); Dialog.create("t"); Mark(2); q = call("ij.Macro.setOptions", "n=2"); Dialog.show();', "Cannot instantiate headless dialog except in macro mode");
m = Marks();  Same(m, "1");
q = call("ij.Macro.setOptions", "n=2");
Dialog.create("t");
Dialog.addNumber("n", 1);
Dialog.show();
n = Dialog.getNumber();
Same(n, 2);
// the macro thread's name is what lets setOptions reach the dialog
t = eval("script", "'' + java.lang.Thread.currentThread().getName();");
ok = startsWith(t, "Run$_");
Same(ok, 1);
// and the options are still set after Dialog.show
o = call("ij.Macro.getOptions");
Same(o, "n=2 ");

//// headless-a-dialog-field-reads-the-option-keyed-by-the-first-word-of-its-label [headless]
q = call("ij.Macro.setOptions", "paint=Cyan brightness=[Two words] discard pixel=0.3 _rolling=3 _no");
Dialog.create("t");
Dialog.addChoice("Paint color", newArray("Red", "Cyan"), "Red");
Dialog.addChoice("Brightness level", newArray("One", "Two words"), "One");
Dialog.addChoice("Mode", newArray("A", "B"), "B");
Dialog.addCheckbox("Discard all", false);
Dialog.addCheckbox("Keep all", true);
Dialog.addNumber("Pixel width", 1);
Dialog.addNumber("Pixel height", 1);
Dialog.addNumber("_Rolling ball radius", 50);
Dialog.addCheckbox("_No smoothing", false);
Dialog.show();
s = Dialog.getChoice();  Same(s, "Cyan");
s = Dialog.getChoice();  Same(s, "Two words");
s = Dialog.getChoice();  Same(s, "B");
b = Dialog.getCheckbox();  Same(b, 1);
b = Dialog.getCheckbox();  Same(b, 0);
v = Dialog.getNumber();  Same(v, 0.3);
v = Dialog.getNumber();  Same(v, 0.3);
v = Dialog.getNumber();  Same(v, 3);
b = Dialog.getCheckbox();  Same(b, 1);

//// a-text-area-ignores-its-option-headless-so-convolve-applies-its-default-kernel
// headless the 5 x 5 default (24 at the centre, -1 round it) replaces the kernel passed
hl = eval("script", "'' + Packages.java.awt.GraphicsEnvironment.isHeadless();");
setBatchMode(true);
newImage("i", "32-bit black", 9, 9, 1);
setPixel(4, 4, 1);
run("Convolve...", "text1=[1 1 1\n1 0 1\n1 1 1\n]");
c = getPixel(4, 4);
d = getPixel(6, 6);
e = getPixel(4, 1);
if (hl == "true") { Same(c, 24); Same(d, -1); Same(e, 0); }
else { Same(c, 0); Same(d, 0); v = getPixel(5, 5); Same(v, 1); }
// a second command with a text area: a text selection's Properties, whose
// text area holds the selection's text; its name field, read headless too,
// shows the dialog ran
newImage("t", "8-bit black", 100, 40, 1);
makeText("old", 2, 2);
run("Properties... ", "name=nm text1=[new]");
t = eval("script", "var r = Packages.ij.IJ.getImage().getRoi(); r.getName() + ' ' + r.getText();");
if (hl == "true") Same(t, "nm old\n");
else Same(t, "nm new\n");

//// a-dialog-listener-is-called-headless-once [headless]
// a dialog built in a script, with two counting listeners
q = call("ij.Macro.setOptions", "n=2");
Script = "var D = Packages.ij.gui.GenericDialog; var calls = [0, 0]; var seen = '';"
	+ "function L(k) { return new Packages.ij.gui.DialogListener({ dialogItemChanged: function (g, e) {"
	+ " calls[k]++; seen += (e == null ? 'null' : 'an event') + ' read ' + g.getNextNumber() + ', '; return true; } }); }"
	+ "var gd = new D('t'); gd.addNumericField('n', 1, 0); gd.addPreviewCheckbox(null);"
	+ "gd.addDialogListener(L(0)); gd.addDialogListener(L(1)); gd.showDialog();"
	+ "var r = 'calls ' + calls[0] + ' ' + calls[1] + ', ' + seen + 'then ' + gd.getNextNumber() + ', preview ' + gd.getPreviewCheckbox();"
	+ "var gd2 = new D('t2'); gd2.addNumericField('n', 1, 0); gd2.addDialogListener(L(1)); gd2.showDialog();"
	+ "r + '; alone ' + calls[1];";
r = eval("script", Script);
// the first listener once, with no event, between two counter resets; the second never
Same(r, "calls 1 0, null read 2, then 2, preview null; alone 1");
// a listener that reads the preview state throws after what came before it
Script = "var got = 'nothing'; var gd = new Packages.ij.gui.GenericDialog('t'); gd.addNumericField('n', 1, 0); gd.addPreviewCheckbox(null);"
	+ "gd.addDialogListener(new Packages.ij.gui.DialogListener({ dialogItemChanged: function (g, e) {"
	+ " got = 'read ' + g.getNextNumber(); g.getPreviewCheckbox().getState(); got += ', then the preview'; return true; } }));"
	+ "var threw = 'no'; try { gd.showDialog(); } catch (x) { threw = 'yes'; } got + ', threw ' + threw;";
r = eval("script", Script);
Same(r, "read 2, threw yes");
q = call("ij.Macro.setOptions", "");

//// print-clear-prints-the-literal-text-headless [headless]
// there is no Log: each line goes to standard output, the command as text
p = Printed('print("a"); print("\\\\Clear"); print("b");');
Same(p, "a\n\\Clear\nb\n");
