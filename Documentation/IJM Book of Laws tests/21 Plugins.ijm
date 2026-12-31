// IJM Book of Laws tests: Plugins. One check per [TESTED] entry, named by the slug
// of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// Analyze Particles and a Convolve kernel need a display, and Analyze
// Skeleton's rows an ImageJ instance. Registering Bio-Formats' Ext. functions
// ends a run under the launcher's -batch (rulebook, Headless), so the check that
// needs them is [windows]: it registers in the check's own interpreter there.

//// an-option-value-containing-a-space-needs-brackets
newImage("src", "8-bit", 4, 4, 1);
run("Duplicate...", "title=My preview");
t = getTitle();    Same(t, "My");
selectImage("src");
run("Duplicate...", "title=[My preview]");
t = getTitle();    Same(t, "My preview");

//// calling-java-with-call
// call() needs an exact String signature; a number-like argument is retried as an int, nothing else
Fails('x = call("java.lang.String.valueOf", "x");', "Could not find the method valueOf with 1 parameter(s)");
h = call("java.lang.Integer.toHexString", "255");
Same(h, "ff");
Fails('x = call("java.lang.Math.sqrt", "4");', "Could not find the method sqrt with 1 parameter(s)");
// a number crosses as text: "" + n keeps 4 decimals, d2s stops at 9, and %a hex comes back exact
n = 1 / 3;
s = "" + n;
Same(s, "0.3333");
s = d2s(n, 12);
Same(s, "0.333333333");
h = eval("script", "java.lang.String.format('%a', 1 / 3);");
Same(h, "0x1.5555555555555p-2");
v = parseFloat(h);
ok = v == n;
Same(ok, 1);
// a call() whose method returns null gives the number 0, and a string function on it stops the macro
r = call("ij.WindowManager.getFrame", "ijmtest 17 no such window");
Same(r, 0);
e = 0;
if (r == "") e = 1;
Same(e, 0);
Fails('r = call("ij.WindowManager.getFrame", "ijmtest 17 no such window"); n = lengthOf(r);', "String or array expected");
// a class looked up inside a guarded eval first
Guard = "try { Packages.java.lang.Class.forName('NAME', true, Packages.ij.IJ.getClassLoader()); 'yes'; } catch (e) { 'no'; }";
s = eval("script", replace(Guard, "NAME", "ij.IJ"));
Same(s, "yes");
s = eval("script", replace(Guard, "NAME", "NoSuchClass"));
Same(s, "no");

//// outside-headless-an-option-value-starting-0x-is-a-hexadecimal-integer-so-string-format-a-x-arrives-as-0 [display]
// Set... on a 32-bit image, which holds a float, and Set Scale's known distance, a double
function Set(text) {
	newImage("v", "32-bit black", 4, 4, 1);
	run("Set...", "value=" + text);
	px = getPixel(0, 0);
	close();
	return px;
}
function Float(x) {
	newImage("f", "32-bit black", 4, 4, 1);
	setPixel(0, 0, x);
	px = getPixel(0, 0);
	close();
	return px;
}
function Known(text) {
	newImage("s", "8-bit black", 10, 10, 1);
	run("Set Scale...", "distance=" + text + " known=1 unit=um");
	getPixelSize(unit, pw, ph);
	close();
	if (unit == "pixels") return 0;
	return 1 / pw;
}
x = 3;
hex = String.format("%a", x);
Same(hex, "0x1.8p1");
v = Set(hex);                         Same(v, 0);
v = Set("0x10");                      Same(v, 16);
// a negative one does not start 0x, and is exact
w = parseFloat(call("java.lang.Double.parseDouble", "-0x1.c48c6001f0acp2"));
v = Set("-0x1.c48c6001f0acp2");
f = Float(w);
exact = v == f;
Same(exact, 1);
// as the known distance, hex text is 0, and the scale is removed
k = Known(String.format("%a", 2.5));
Same(k, 0);
// %.17g carries every double exactly; d2s does not, at 9 decimals or 9 figures
x = sqrt(50);
k = Known(String.format("%.17g", x));
exact = k == x;
Same(exact, 1);
k = Known(d2s(x, 9));
exact = k == x;
Same(exact, 0);
k = Known(d2s(x, -9));
exact = k == x;
Same(exact, 0);

//// morpholibj-s-size-opening-2d-3d-labels-at-4-connectivity-analyze-particles-traces-at-8 [display]
List.setCommands;
// a command that is not installed reads as ""
v = List.get("No Such Command 2D/3D");
Same(v, "");
if (List.get("Size Opening 2D/3D") == "") Skip("MorphoLibJ (update site IJPB-plugins) is not installed");
// Two 15-pixel blocks touching only at a corner.
newImage("m", "8-bit black", 16, 16, 1);
setColor(255);
fillRect(2, 2, 3, 5);
fillRect(5, 7, 3, 5);
run("Set Measurements...", "area redirect=None decimal=3");
setThreshold(255, 255);
run("Analyze Particles...", "size=21-Infinity pixel display clear");
n = nResults;
Same(n, 1);
a = getResult("Area", 0);
Same(a, 30);
resetThreshold();
// Size Opening keeps both blocks at a 10-pixel gate and drops both at 21
id = getImageID();
run("Size Opening 2D/3D", "min=10");
n = nImages;
Same(n, 2);
selectImage(nImages);
getRawStatistics(n, mean);
px = n * mean / 255;
Same(px, 30);
selectImage(id);
run("Size Opening 2D/3D", "min=21");
n = nImages;
Same(n, 3);
selectImage(nImages);
getRawStatistics(n, mean);
Same(mean, 0);

//// run-convolve-does-not-normalize-its-kernel-unless-the-options-say-normalize [display]
// the 8-neighbour kernel on a 0/1 line: its middle reads its neighbour count
newImage("line", "32-bit black", 9, 5, 1);
for (x = 1; x <= 7; x++) setPixel(x, 2, 1);
run("Duplicate...", "title=copy");
run("Convolve...", "text1=[1 1 1\n1 0 1\n1 1 1\n]");
v = getPixel(4, 2);
Same(v, 2);
selectImage("line");
run("Convolve...", "text1=[1 1 1\n1 0 1\n1 1 1\n] normalize");
v = getPixel(4, 2);
Same(v, 0.25);

//// an-ext-name-present-in-the-jar-may-still-be-unrecognized [windows]
p = getDirectory("temp") + "ijmtest 21 ext.tif";
newImage("e", "8-bit black", 8, 8, 1);
saveAs("Tiff", p);
close();
Reg = 'run("Bio-Formats Macro Extensions"); ';
Def = Reg + 'Ext.setId(getDirectory("temp") + "ijmtest 21 ext.tif"); ';
Runs(Def + 'Ext.getImageCreationDate(d); Ext.close(); Mark("[" + d + "]");');
m = Marks();
Same(m, "[]");
Runs(Def + "Ext.getPlaneTimingDeltaT(d, 0); Ext.getPlaneTimingExposureTime(d, 0); Ext.close();");
// a name that is not registered is refused at the call, file or none (an open
// reader would keep the file from being deleted)
Fails(Reg + "Mark(1); Ext.getImageAcquisitionDate(d); Mark(2);", "Unrecognized Ext function");
m = Marks();
Same(m, "1");
Fails(Reg + "Ext.getPlaneDeltaT(d, 0);", "Unrecognized Ext function");
Fails(Reg + "Ext.getPlaneExposureTime(d, 0);", "Unrecognized Ext function");
// the unrecognised names are in the class all the same
s = eval("script", ""
	+ "var in_ = Packages.ij.IJ.getClassLoader().getResourceAsStream('loci/plugins/macro/LociFunctions.class');"
	+ "var bytes = new Packages.java.io.ByteArrayOutputStream(); var b;"
	+ "while ((b = in_.read()) >= 0) bytes.write(b); in_.close();"
	+ "var s = new Packages.java.lang.String(bytes.toByteArray(), 'ISO-8859-1');"
	+ "'' + (s.indexOf('getImageAcquisitionDate') >= 0) + ' ' + (s.indexOf('getPlaneDeltaT') >= 0) + ' ' + (s.indexOf('getPlaneExposureTime') >= 0);");
Same(s, "true true true");
q = File.delete(p);

//// registering-ext-functions-replaces-every-earlier-registration
// R(name) registers a one-function extension, as a plugin does; A(name) puts a
// name into the table already there, by reflection
Js = ""
	+ "var ED = Packages.ij.macro.ExtensionDescriptor;"
	+ "var who = String(Packages.java.lang.System.getProperty('ijmtest.ext'));"
	+ "function Ext(name) {"
	+ "  var ext = new Packages.ij.macro.MacroExtension({"
	+ "    handleExtension: function (n, args) { return null; },"
	+ "    getExtensionFunctions: function () {"
	+ "      var d = ED.newDescriptor(name, ext);"
	+ "      var a = Packages.java.lang.reflect.Array.newInstance(d.getClass(), 1);"
	+ "      a[0] = d; return a; } });"
	+ "  return ext; }"
	+ "function Reg(name) { Packages.ij.macro.Functions.registerExtensions(Ext(name)); }"
	+ "function Field(o, f) { var x = o.getClass().getDeclaredField(f); x.setAccessible(true); return x.get(o); }"
	+ "function Add(name) {"
	+ "  var t = Field(Field(Packages.ij.macro.Interpreter.getInstance(), 'pgm'), 'extensionRegistry');"
	+ "  t.put(name, Ext(name).getExtensionFunctions()[0]); }";
q = call("java.lang.System.setProperty", "ijmtest.js", Js);
Def = ""
	+ 'function R(n) { q = call("java.lang.System.setProperty", "ijmtest.ext", n); '
	+ 'q = eval("script", call("java.lang.System.getProperty", "ijmtest.js") + "Reg(who);"); } '
	+ 'function A(n) { q = call("java.lang.System.setProperty", "ijmtest.ext", n); '
	+ 'q = eval("script", call("java.lang.System.getProperty", "ijmtest.js") + "Add(who);"); } ';
Runs(Def + 'R("a"); Ext.a();');
Fails(Def + 'R("a"); R("b"); Mark(1); Ext.b(); Mark(2); Ext.a(); Mark(3);', "Unrecognized Ext function");
m = Marks();
Same(m, "12");
// added to the table, both names answer; a later registration replaces them both
Runs(Def + 'R("a"); A("b"); Ext.a(); Ext.b();');
Fails(Def + 'R("a"); A("b"); R("c"); Ext.c(); Mark(1); Ext.b();', "Unrecognized Ext function");
m = Marks();
Same(m, "1");

//// skeleton-topology [windows]
// under -batch Analyze Skeleton runs, but no row reaches the Results table
// each shape as "ends junction-pixels" by neighbour count | "ends junctions" by Analyze Skeleton
Canvas();  Seg(5, 30, 1, 0, 51);                          r = Both();  Same(r, "2 0 | 2 0");
Canvas();  Seg(5, 5, 1, 1, 51);                           r = Both();  Same(r, "2 0 | 2 0");
Canvas();  Stairs(20, 1, 1);                              r = Both();  Same(r, "2 0 | 2 0");
Canvas();  Seg(5, 10, 1, 0, 51);  Seg(30, 11, 0, 1, 40);  r = Both();  Same(r, "3 4 | 3 1");
Canvas();  Seg(5, 30, 1, 0, 51);  Seg(30, 5, 0, 1, 51);   r = Both();  Same(r, "4 5 | 4 1");
// a unit staircase is not minimally thin: no endpoints from either, one giant junction
Canvas();  Stairs(10, 0, 1);                              r = Both();  Same(r, "0 19 | 0 1");
Canvas();  Stairs(30, 0, 1);                              r = Both();  Same(r, "0 59 | 0 1");
Canvas();  Stairs(25, 0, 1);                              r = Both();  Same(r, "0 49 | 0 1");
v = getResult("# Junction voxels", 0);                               Same(v, 49);
selectImage("s");
run("Skeletonize (2D/3D)");
getRawStatistics(np, mp);
px = np * mp / 255;                                                  Same(px, 25);
function Canvas() {
	close("*");
	newImage("s", "8-bit black", 64, 64, 1);
}
function Seg(x0, y0, dx, dy, len) {
	for (i = 0; i < len; i++) setPixel(x0 + i * dx, y0 + i * dy, 255);
}
// each step one pixel right, then one more at (dx, dy): (1, 1) is the shallow
// staircase, (0, 1) the unit one
function Stairs(steps, dx, dy) {
	x = 5;
	y = 5;
	setPixel(x, y, 255);
	for (i = 0; i < steps; i++) {
		x++;
		setPixel(x, y, 255);
		x = x + dx;
		y = y + dy;
		setPixel(x, y, 255);
	}
}
function Both() {
	e = 0;
	j = 0;
	for (y = 1; y < 63; y++) {
		for (x = 1; x < 63; x++) {
			if (getPixel(x, y) > 0) {
				n = -1;
				for (dy = -1; dy <= 1; dy++) {
					for (dx = -1; dx <= 1; dx++) {
						if (getPixel(x + dx, y + dy) > 0) n++;
					}
				}
				if (n == 1) e++;
				if (n >= 3) j++;
			}
		}
	}
	run("Clear Results");
	run("Analyze Skeleton (2D/3D)", "prune=none");
	ae = 0;
	aj = 0;
	for (row = 0; row < nResults; row++) {
		ae = ae + getResult("# End-point voxels", row);
		aj = aj + getResult("# Junctions", row);
	}
	return "" + e + " " + j + " | " + ae + " " + aj;
}

//// find-connected-regions-opens-a-cancel-window-on-every-call-unless-imagej-is-headless
List.setCommands;
c = List.get("Find Connected Regions");
if (c == "") Skip("Find Connected Regions (VIB) is not installed");
// three blocks over 100 on a three-plane stack
newImage("src", "8-bit black", 40, 40, 3);
setSlice(1);  makeRectangle(2, 2, 5, 5);    run("Set...", "value=200 slice");
setSlice(2);  makeRectangle(20, 20, 6, 4);  run("Set...", "value=200 slice");
setSlice(3);  makeRectangle(30, 5, 3, 3);   run("Set...", "value=200 slice");
run("Select None");
setSlice(1);
src = getImageID();
function Windows() {
	return eval("script", "var w = java.awt.Window.getWindows(), n = 0;"
		+ " for (var i = 0; i < w.length; i++) if (w[i].isVisible() && ('' + w[i].getClass().getName()).indexOf('Cancel') >= 0) n++; '' + n;");
}
// the class with noUI true: labels, opens nothing, and resets the Results table
setResult("x", 0, 1);
before = Windows();
code = "(function() { try {"
	+ " var imp = Packages.ij.WindowManager.getImage(" + d2s(src, 0) + ");"
	+ " var res = new Packages.util.FindConnectedRegions().run(imp, true, false, true,"
	+ " false, false, false, false, 100.0, 1, (-1 | 0), true);"
	+ " var out = res.allRegions; if (out == null) return 'NONE';"
	+ " out.setTitle('Labels'); out.show(); return '' + out.getID();"
	+ " } catch (e) { return 'ERROR|' + e; } })();";
answer = eval("script", code);
after = Windows();
Same(after, before);
n = nResults;  Same(n, 0);
labels = parseInt(answer);
ok = labels < 0;
Same(ok, 1);
selectImage(labels);
got = "" + bitDepth() + " " + nSlices;
Same(got, "16 3");
Stack.getStatistics(voxels, mean, lo, hi);
Same(hi, 3);
headless = eval("script", "'' + java.awt.GraphicsEnvironment.isHeadless();");
if (headless == "true") {
	// headless the dialog cannot be built, and the command fails: silently, an empty
	// image left titled as still generating
	selectImage(src);
	n0 = nImages;
	run("Find Connected Regions", "allow_diagonal display_one_image regions_for_values_over=100 minimum_number_of_points=1 stop_after=-1");
	made = nImages - n0;
	Same(made, 1);
	t = getTitle();
	Same(t, "All connected regions (still generating...)");
	Stack.getStatistics(voxels, mean, lo, hi);
	Same(hi, 0);
} else {
	// with a display every call opens one, and the labels match the class's voxel for voxel
	// with a display every call opens one, closed again before the command returns: watched as it opens
	selectImage(src);
	q = eval("script", "var seen = new java.util.ArrayList(); var l = new java.awt.event.AWTEventListener({ eventDispatched: function (e) {"
		+ " if (e.getID() == java.awt.event.WindowEvent.WINDOW_OPENED) seen.add('' + e.getWindow().getClass().getName()); } });"
		+ " java.awt.Toolkit.getDefaultToolkit().addAWTEventListener(l, java.awt.AWTEvent.WINDOW_EVENT_MASK);"
		+ " Packages.ij.IJ.setProperty('ijmtest21.l', l); Packages.ij.IJ.setProperty('ijmtest21.seen', seen); '';");
	run("Find Connected Regions", "allow_diagonal display_one_image regions_for_values_over=100 minimum_number_of_points=1 stop_after=-1");
	wait(500);
	opened = eval("script", "java.awt.Toolkit.getDefaultToolkit().removeAWTEventListener(Packages.ij.IJ.getProperty('ijmtest21.l'));"
		+ " var s = Packages.ij.IJ.getProperty('ijmtest21.seen'), out = ''; for (var i = 0; i < s.size(); i++) out = out + s.get(i) + ';'; out;");
	more = indexOf(opened, "Cancel") >= 0;
	Same(more, 1);
	q = eval("script", "var w = java.awt.Window.getWindows();"
		+ " for (var i = 0; i < w.length; i++) if (('' + w[i].getClass().getName()).indexOf('Cancel') >= 0) w[i].dispose(); '';");
	cmd = getImageID();
	imageCalculator("Difference create stack", cmd, labels);
	Stack.getStatistics(voxels, mean, lo, differ);
	Same(differ, 0);
}

//// find-connected-regions-makes-a-pass-over-the-whole-stack-for-every-region-it-finds
List.setCommands;
c = List.get("Find Connected Regions");
if (c == "") Skip("Find Connected Regions (VIB) is not installed");
// the class as the entry calls it; returns the label image's ID, its time in ms after a colon
function Label(diagonal) {
	target = getImageID();
	code = "(function() { try {"
		+ " var imp = Packages.ij.WindowManager.getImage(" + d2s(target, 0) + ");"
		+ " var t0 = java.lang.System.nanoTime();"
		+ " var res = new Packages.util.FindConnectedRegions().run(imp, " + diagonal + ", false, true,"
		+ " false, false, false, false, 100.0, 1, (-1 | 0), true);"
		+ " var ms = (java.lang.System.nanoTime() - t0) / 1e6;"
		+ " var out = res.allRegions; if (out == null) return 'NONE';"
		+ " out.show(); return '' + out.getID() + ':' + ms;"
		+ " } catch (e) { return 'ERROR|' + e; } })();";
	return eval("script", code);
}
function Id(answer) {
	p = split(answer, ":");
	return parseInt(p[0]);
}
// numbering: raster order (z, y, x) of the first voxel, voxels strictly over 100,
// 6 face neighbours unless diagonal
newImage("n", "8-bit black", 20, 20, 2);
setSlice(1);
setPixel(15, 2, 200);
setPixel(3, 8, 200);  setPixel(4, 9, 200);
setPixel(10, 12, 100);
setSlice(2);
setPixel(1, 1, 200);
a = Label("false");
id = Id(a);
selectImage(id);
setSlice(1);
got = "" + getPixel(15, 2) + "," + getPixel(3, 8) + "," + getPixel(4, 9) + "," + getPixel(10, 12);
setSlice(2);
got = got + "," + getPixel(1, 1);
Same(got, "1,2,3,0,4");
selectImage("n");
a = Label("true");
id = Id(a);
selectImage(id);
setSlice(1);
got = "" + getPixel(3, 8) + "," + getPixel(4, 9);
Same(got, "2,2");
// with no region it is an all-0 image, never null
newImage("none", "8-bit black", 20, 20, 2);
a = Label("false");
none = startsWith(a, "NONE");
Same(none, 0);
id = Id(a);
selectImage(id);
Stack.getStatistics(voxels, mean, lo, hi);
Same(hi, 0);
// the cost: a pass over the stack for every region found; 20 regions against 500 on one stack size
function Spots(count) {
	newImage("spots", "8-bit black", 100, 100, 20);
	k = 0;
	for (z = 1; z <= 20 && k < count; z++) {
		setSlice(z);
		for (y = 2; y < 100 && k < count; y += 4) for (x = 2; x < 100 && k < count; x += 4) { setPixel(x, y, 200); k++; }
	}
	answer = Label("false");
	p = split(answer, ":");
	return parseFloat(p[1]);
}
// the first call also loads the class: a warm-up
warm = Spots(20);
few = Spots(20);
many = Spots(500);
slower = many > 8 * few;
Same(slower, 1);

//// run-trackmate-gives-a-macro-its-result-only-through-save-to
// Every run saves its TrackMate file, which is read back as text. The run's own
// home folder holds lastusedsettings.xml, which the window writes.
dir = getDirectory("temp");
xml = dir + "ijmtest 21 tm.xml";
last = getDirectory("home") + ".trackmate" + File.separator + "lastusedsettings.xml";
q = File.delete(last);
// One 3 x 3 spot a plane, brighter column to its right so a sub-pixel fit lands off the grid.
// "along": the spot moves 2 px per plane in z or t. "planes": x says which (c, t) plane it is in.
function Movie(path, w, nc, nz, nt, how) {
	newImage("m", "16-bit black", w, 32, nc, nz, nt);
	for (tt = 1; tt <= nt; tt++) for (zz = 1; zz <= nz; zz++) for (cc = 1; cc <= nc; cc++) {
		Stack.setPosition(cc, zz, tt);
		if (how == "along") x0 = 10 + 2 * (tt + zz - 2);
		else x0 = 8 + 14 * ((cc - 1) + 2 * (tt - 1));
		for (yy = 0; yy < 32; yy++) for (xx = 0; xx < w; xx++) setPixel(xx, yy, 100);
		for (yy = 15; yy <= 17; yy++) {
			for (xx = x0 - 1; xx <= x0 + 1; xx++) setPixel(xx, yy, 900);
			setPixel(x0 + 2, yy, 500);
		}
	}
	saveAs("Tiff", path);
	close();
}
function Attr(s, name) {
	i = indexOf(s, name + "=\"");
	if (i < 0) return "absent";
	i = i + lengthOf(name) + 2;
	return substring(s, i, indexOf(s, "\"", i));
}
function Tally(s, part) {
	hits = 0;
	i = indexOf(s, part);
	while (i >= 0) { hits++; i = indexOf(s, part, i + 1); }
	return hits;
}
function Saved(path) {
	if (!File.exists(path)) return "";
	return File.openAsString(path);
}
along = dir + "ijmtest 21 along t.tif";
Movie(along, 64, 1, 1, 10, "along");
opts = "radius=1.5 threshold=10 max_distance=5 max_gap_distance=5 max_frame_gap=2";
// A boolean is read as true only from the word true
q = File.delete(xml);
sub = true;
run("TrackMate", "image_path=[" + along + "] " + opts + " subpixel=" + sub + " save_to=[" + xml + "]");
s = Saved(xml);
a = Attr(s, "DO_SUBPIXEL_LOCALIZATION");    Same(a, "false");
x = parseFloat(Attr(s, "POSITION_X"));
whole = x == round(x);                       Same(whole, 1);
q = File.delete(xml);
run("TrackMate", "image_path=[" + along + "] " + opts + " subpixel=TRUE save_to=[" + xml + "]");
s = Saved(xml);
a = Attr(s, "DO_SUBPIXEL_LOCALIZATION");    Same(a, "true");
x = parseFloat(Attr(s, "POSITION_X"));
whole = x == round(x);                       Same(whole, 0);
// No frame interval: a frame is written as 1 sec; a frame unit set on the image is kept
n = Tally(s, "<TrackID ");                     Same(n, 1);
a = Attr(s, "timeunits");                    Same(a, "sec");
a = Attr(s, "timeinterval");                 Same(a, "1.0");
open(along);
Stack.setFrameInterval(1);
Stack.setTUnit("frame");
clocked = dir + "ijmtest 21 frame unit.tif";
saveAs("Tiff", clocked);
close();
q = File.delete(xml);
run("TrackMate", "image_path=[" + clocked + "] " + opts + " save_to=[" + xml + "]");
s = Saved(xml);
a = Attr(s, "timeunits");                    Same(a, "frame");
// A series stored as z is one 3D frame and gives no track; Stack.setDimensions makes it a series
asz = dir + "ijmtest 21 along z.tif";
Movie(asz, 64, 1, 10, 1, "along");
q = File.delete(xml);
run("TrackMate", "image_path=[" + asz + "] " + opts + " save_to=[" + xml + "]");
s = Saved(xml);
a = Attr(s, "nframes");                      Same(a, "1");
n = Tally(s, "<TrackID ");                     Same(n, 0);
open(asz);
Stack.setDimensions(1, 1, 10);
saveAs("Tiff", asz);
close();
q = File.delete(xml);
run("TrackMate", "image_path=[" + asz + "] " + opts + " save_to=[" + xml + "]");
s = Saved(xml);
n = Tally(s, "<TrackID ");                     Same(n, 1);
// A channel past the count is used: on 2 channels x 4 frames, channel=3 reads frame 0's spot from
// channel 1 of frame 1 (x 36); channel=2 reads its own (x 22)
planes = dir + "ijmtest 21 planes.tif";
Movie(planes, 128, 2, 1, 4, "planes");
q = File.delete(xml);
run("TrackMate", "image_path=[" + planes + "] radius=1.5 threshold=10 max_distance=40 subpixel=false channel=3 save_to=[" + xml + "]");
s = Saved(xml);
f0 = substring(s, indexOf(s, "<SpotsInFrame frame=\"0\""));
a = Attr(f0, "POSITION_X");                  Same(a, "36.0");
q = File.delete(xml);
run("TrackMate", "image_path=[" + planes + "] radius=1.5 threshold=10 max_distance=40 subpixel=false channel=2 save_to=[" + xml + "]");
s = Saved(xml);
f0 = substring(s, indexOf(s, "<SpotsInFrame frame=\"0\""));
a = Attr(f0, "POSITION_X");                  Same(a, "22.0");
// An option it does not know is dropped, and a failed run returns normally
q = File.delete(xml);
run("TrackMate", "image_path=[" + along + "] " + opts + " max_gap_frames=6 save_to=[" + xml + "]");
s = Saved(xml);
a = Attr(s, "MAX_FRAME_GAP");                Same(a, "2");
q = File.delete(xml);
// paths written into the child macro's text take forward slashes (Text and file I/O)
fd = replace(dir, "\\\\", "/");
Runs("run(\"TrackMate\", \"image_path=[" + fd + "ijmtest 21 no such file.tif] save_to=[" + fd + "ijmtest 21 tm.xml]\"); Mark(1);");
m = Marks();                                 Same(m, "1");
saved = File.exists(xml);                    Same(saved, 0);
// The settings the window saved last are the call's starting point: a track filter left there
// (NUMBER_SPOTS above 15) removes the 10-spot track
js = "var P = Packages.fiji.plugin.trackmate;"
	+ "var g = P.io.SettingsPersistence.getDefaultSettings(Packages.ij.IJ.openImage('" + fd + "ijmtest 21 along t.tif'));"
	+ "g.addTrackFilter(new P.features.FeatureFilter('NUMBER_SPOTS', 15.0, true));"
	+ "P.io.SettingsPersistence.saveLastUsedSettings(g, P.Logger.VOID_LOGGER); 'saved';";
r = eval("script", js);                      Same(r, "saved");
q = File.delete(xml);
run("TrackMate", "image_path=[" + along + "] " + opts + " save_to=[" + xml + "]");
s = Saved(xml);
n = Tally(s, "<TrackID ");                     Same(n, 0);
// the remedy: move the file aside for the call
q = File.rename(last, last + ".kept");
q = File.delete(xml);
run("TrackMate", "image_path=[" + along + "] " + opts + " save_to=[" + xml + "]");
s = Saved(xml);
n = Tally(s, "<TrackID ");                     Same(n, 1);
q = File.rename(last + ".kept", last);
back = File.exists(last);                    Same(back, 1);
q = File.delete(last);
q = File.delete(xml);
q = File.delete(along);
q = File.delete(clocked);
q = File.delete(asz);
q = File.delete(planes);
