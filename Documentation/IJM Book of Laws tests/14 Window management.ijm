// IJM Book of Laws tests: Window management. One check per [TESTED] entry, named by
// the slug of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// Every check that moves the Log or the main window puts it back. A check
// flagged [gui] needs the ImageJ window on screen: Fiji started normally.

//// the-size-in-setlocation-x-y-w-h-is-a-request-measure-before-placing-from-it [windows]
newImage("ijmtest 14 wide", "8-bit ramp", 300, 100, 1);
setLocation(50, 60, 400, 400);
getLocationAndSize(x, y, w, h);
wide = "" + w + "x" + h;
// the canvas is fitted to the bounds asked, so the zoom changes, here upward
z = getZoom();
ok = z > 1;
Same(ok, 1);
newImage("ijmtest 14 tall", "8-bit ramp", 100, 300, 1);
setLocation(50, 60, 400, 400);
getLocationAndSize(x, y, w, h);
tall = "" + w + "x" + h;
same = 0;
if (wide == tall) same = 1;
Same(same, 0);
asked = 0;
if (wide == "400x400") asked++;
if (tall == "400x400") asked++;
Same(asked, 0);
// the two-argument form moves the active window, now the tall image, and keeps its size
selectImage("ijmtest 14 tall");
setLocation(80, 90);
getLocationAndSize(x, y, w, h);
g = "" + x + "," + y + " " + w + "x" + h;
Same(g, "80,90 " + tall);

//// setlocation-cannot-place-a-hidden-image-and-moves-a-window-shown-in-batch-mode [windows]
// the four-argument form, which acts on the current image's own window (the
// two-argument form moves the window WindowManager last made active)
setBatchMode(true);
newImage("ijmtest 14 hidden", "8-bit black", 120, 90, 1);
setLocation(301, 207, 300, 200);
newImage("ijmtest 14 shown", "8-bit black", 120, 90, 1);
setBatchMode("show");
setLocation(401, 307, 300, 200);
on = is("Batch Mode");
Same(on, 1);
p = Where();
Same(p, "401,307");
setBatchMode("exit and display");
selectImage("ijmtest 14 hidden");
p = Where();
landed = 0;
if (p == "301,207") landed = 1;
Same(landed, 0);
// placed after the exit, it lands (the control)
setLocation(301, 207, 300, 200);
p = Where();
Same(p, "301,207");
close("*");
// Tile lays out windows shown in batch mode too, batch mode still on
setBatchMode(true);
for (k = 0; k < 3; k++) { newImage("ijmtest 14 tile " + k, "8-bit ramp", 300, 220, 1); setBatchMode("show"); }
run("Tile");
on = is("Batch Mode");
Same(on, 1);
o = Overlaps("ijmtest 14 tile ", 3);
Same(o, "0 overlapping, 0 zero-width");
function Where() {
	getLocationAndSize(gx, gy, gw, gh);
	return "" + gx + "," + gy;
}
function Overlaps(t, n) {
	pairs = 0;
	zero = 0;
	for (oi = 0; oi < n; oi++) {
		selectImage(t + oi);
		getLocationAndSize(ax, ay, aw, ah);
		if (aw <= 0) zero++;
		for (oj = oi + 1; oj < n; oj++) {
			selectImage(t + oj);
			getLocationAndSize(bx, by, bw, bh);
			apart = 0;
			if (ax + aw <= bx) apart = 1;
			if (bx + bw <= ax) apart = 1;
			if (ay + ah <= by) apart = 1;
			if (by + bh <= ay) apart = 1;
			if (!apart) pairs++;
		}
	}
	return "" + pairs + " overlapping, " + zero + " zero-width";
}

//// run-tile-does-nothing-to-hidden-windows [windows]
setBatchMode(true);
for (k = 0; k < 3; k++) newImage("ijmtest 14 tile " + k, "8-bit ramp", 300, 220, 1);
run("Tile");
setBatchMode("exit and display");
o = Overlaps("ijmtest 14 tile ", 3);
Same(o, "3 overlapping, 0 zero-width");
// the control: the same windows, tiled once shown
run("Tile");
o = Overlaps("ijmtest 14 tile ", 3);
Same(o, "0 overlapping, 0 zero-width");
function Overlaps(t, n) {
	pairs = 0;
	zero = 0;
	for (oi = 0; oi < n; oi++) {
		selectImage(t + oi);
		getLocationAndSize(ax, ay, aw, ah);
		if (aw <= 0) zero++;
		for (oj = oi + 1; oj < n; oj++) {
			selectImage(t + oj);
			getLocationAndSize(bx, by, bw, bh);
			apart = 0;
			if (ax + aw <= bx) apart = 1;
			if (bx + bw <= ax) apart = 1;
			if (ay + ah <= by) apart = 1;
			if (by + bh <= ay) apart = 1;
			if (!apart) pairs++;
		}
	}
	return "" + pairs + " overlapping, " + zero + " zero-width";
}

//// getlocationandsize-returns-0-0-0-0-for-a-freshly-created-hidden-image [windows]
setBatchMode(true);
newImage("ijmtest 14 hidden", "8-bit black", 120, 90, 1);
getLocationAndSize(x, y, w, h);
g = "" + x + "," + y + "," + w + "," + h;
Same(g, "0,0,0,0");
// the control: once displayed it has a window to measure
setBatchMode("exit and display");
getLocationAndSize(x, y, w, h);
ok = w > 0;
Same(ok, 1);

//// a-new-window-is-zoomed-out-until-the-image-fits-below-the-toolbar [gui]
// the rule is for no saved image.loc and the ImageJ window near the top, which
// ImageWindow tests by comparing the window's y with the screen's x. A closing
// image window saves image.loc in memory, so earlier checks leave one: clear it
// before each window, and put the one found back at the end
Unsaved = "Prefs.set('image.loc', null); '';";
saved = eval("script", "'' + Prefs.get('image.loc', '');");
q = eval("script", Unsaved);
g = eval("script", "var ij = IJ.getInstance(), b = ij.getBounds(), r = GUI.getMaxWindowBounds(ij), e = Math.floor(r.height / 8);"
	+ "'' + (b.y - r.y < e && b.y - r.x < e) + ',' + (b.y + b.height + 5) + ',' + (r.y + r.height) + ',' + r.width + ',' + Prefs.open100Percent;");
p = split(g, ",");
if (p[0] != "true") {
	if (saved != "") q = eval("script", "Prefs.set('image.loc', '" + saved + "'); '';");
	Skip("the ImageJ window is not near the top of the screen");
}
top = parseInt(p[1]);
bottom = parseInt(p[2]);
space = bottom - top;
uw = parseInt(p[3]);
// Open images at 100% would undo the zoom: off, its default
q = eval("script", "Prefs.open100Percent = false; '';");
newImage("ijmtest 14 zoom", "8-bit ramp", 200, space - 1, 1);
z = getZoom();
Same(z, 1);
getLocationAndSize(x, y, w, h);
Same(y, top);
// the image is what must fit, not the window, which runs past the bottom
past = y + h > bottom;
Same(past, 1);
close();
// at exactly the space below the toolbar it is zoomed out (the code tests >=)
z = Opened(200, space);
Same(z, "0.75");
z = Opened(200, space + 1);
Same(z, "0.75");
// one level at a time while it still does not fit: 75% of 1.5 times is too tall
h15 = round(1.5 * space);
z = Opened(200, h15);
Same(z, "0.50");
// the right edge: a wide image is moved left to fit, to 5 px from the screen's
// edge at most, and zoomed out only when it still runs past
z = Opened(uw - 5, 80);
Same(z, "1.00");
z = Opened(uw + 1, 80);
Same(z, "0.75");
// with Open images at 100% on, it stays at 100% in a window cut to the screen
q = eval("script", "Prefs.open100Percent = true; '';");
q = eval("script", Unsaved);
newImage("ijmtest 14 zoom", "8-bit ramp", 200, space, 1);
z = getZoom();
getLocationAndSize(x, y, w, h);
close();
q = eval("script", "Prefs.open100Percent = " + p[4] + "; '';");
if (saved != "") q = eval("script", "Prefs.set('image.loc', '" + saved + "'); '';");
Same(z, 1);
e = y + h;
Same(e, bottom);
function Opened(ow, oh) {
	oq = eval("script", Unsaved);
	newImage("ijmtest 14 zoom", "8-bit ramp", ow, oh, 1);
	oz = getZoom();
	oz = d2s(oz, 2);
	close();
	return oz;
}

//// imagewindow-setnextlocation-x-y-places-the-next-window-built-and-only-that-one [windows]
// set from script, the next window built goes there; the one after does not
setBatchMode(false);
q = eval("script", "Packages.ij.gui.ImageWindow.setNextLocation(333, 222); '';");
newImage("ijmtest 14 first", "8-bit black", 200, 150, 1);
getLocationAndSize(x1, y1, w1, h1);
newImage("ijmtest 14 second", "8-bit black", 200, 150, 1);
getLocationAndSize(x2, y2, w2, h2);
got = "" + x1 + "," + y1;
Same(got, "333,222");
there = 0;
if (x2 == 333) { if (y2 == 222) there = 1; }
Same(there, 0);
// call() reaches it too, with the numbers as text
q = call("ij.gui.ImageWindow.setNextLocation", "" + 321, "" + 234);
newImage("ijmtest 14 third", "8-bit black", 200, 150, 1);
getLocationAndSize(x3, y3, w3, h3);
got = "" + x3 + "," + y3;
Same(got, "321,234");

//// a-window-built-off-every-screen-fitted-there-and-moved-on-once-is-never-seen-unfinished [windows]
// a 3-channel 2048 x 2048 stack, its window built right of and below every screen,
// fitted and packed there, then moved on once; every state it had on a screen is noted
off = eval("script", "var r = null, ds = java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getScreenDevices();"
	+ " for (var i = 0; i < ds.length; i++) { var b = ds[i].getDefaultConfiguration().getBounds(); r = (r == null) ? b : r.union(b); }"
	+ " (r.x + r.width + 100) + ',' + (r.y + r.height + 100);");
p = split(off, ",");
ox = parseInt(p[0]);
oy = parseInt(p[1]);
q = eval("script", "Packages.ij.gui.ImageWindow.setNextLocation(" + ox + ", " + oy + "); '';");
setBatchMode(true);
newImage("ijmtest 14 off", "16-bit composite-mode", 2048, 2048, 3, 1, 1);
id = getImageID();
setBatchMode("show");
getLocationAndSize(x0, y0, w0, h0);
built = "" + x0 + "," + y0;
Same(built, "" + ox + "," + oy);
// note each state the window takes on any screen from here on
q = eval("script", "var w = Packages.ij.WindowManager.getImage(" + id + ").getWindow(), seen = new java.util.ArrayList();"
	+ " var ds = java.awt.GraphicsEnvironment.getLocalGraphicsEnvironment().getScreenDevices();"
	+ " function on(b) { for (var i = 0; i < ds.length; i++) if (ds[i].getDefaultConfiguration().getBounds().intersects(b)) return true; return false; }"
	+ " var l = new java.awt.event.ComponentAdapter({ componentMoved: function (e) { var b = w.getBounds(); if (on(b)) seen.add(b.x + ',' + b.y + ' ' + b.width + 'x' + b.height); },"
	+ "  componentResized: function (e) { var b = w.getBounds(); if (on(b)) seen.add(b.x + ',' + b.y + ' ' + b.width + 'x' + b.height); } });"
	+ " w.addComponentListener(l); Packages.ij.IJ.setProperty('ijmtest14.seen', seen); Packages.ij.IJ.setProperty('ijmtest14.l', l); '';");
setLocation(ox, oy, 1500, 1100);
getLocationAndSize(x1, y1, w1, h1);
z1 = getZoom();
q = eval("script", "var w = Packages.ij.WindowManager.getImage(" + id + ").getWindow();"
	+ " java.awt.EventQueue.invokeAndWait(function () { w.setLocation(700, 250); }); java.lang.Thread.sleep(300); '';");
getLocationAndSize(x2, y2, w2, h2);
seen = eval("script", "var w = Packages.ij.WindowManager.getImage(" + id + ").getWindow(); w.removeComponentListener(Packages.ij.IJ.getProperty('ijmtest14.l'));"
	+ " var s = Packages.ij.IJ.getProperty('ijmtest14.seen'), out = ''; for (var i = 0; i < s.size(); i++) out = out + s.get(i) + ';'; out;");
last = "" + x2 + "," + y2 + " " + w2 + "x" + h2;
Same(x2, 700);
Same(y2, 250);
// fitted off the screens: the size it keeps on; and every state seen on a screen is the last
size = "" + w1 + "x" + h1;
Same("" + w2 + "x" + h2, size);
states = split(seen, ";");
wrong = 0;
n = 0;
for (i = 0; i < states.length; i++) {
	if (states[i] != "") {
		n++;
		if (states[i] != last) wrong++;
	}
}
Same(wrong, 0);
// the control: the move on was seen, so the listener was listening
some = n > 0;
Same(some, 1);
// the control: the same setLocation on a screen gives the same bounds and zoom
close();
setBatchMode(true);
newImage("ijmtest 14 on", "16-bit composite-mode", 2048, 2048, 3, 1, 1);
setBatchMode("show");
setLocation(700, 250, 1500, 1100);
getLocationAndSize(x3, y3, w3, h3);
z3 = getZoom();
same = "" + w3 + "x" + h3 + " " + d2s(z3, 4);
Same(same, size + " " + d2s(z1, 4));

//// setlocation-x-y-moves-the-active-window-setlocation-x-y-w-h-moves-the-current-image-s [windows]
Geom = "var f = WindowManager.getFrame('Log'); f.getX() + ',' + f.getY();";
print("ijmtest 14 Log");
g0 = eval("script", Geom);
// with no image open, the four-argument form errors, whatever was selected
Fails("selectWindow(\"ImageJ\"); setLocation(43, 23, 520, 260);", "There are no images open");
Fails("selectWindow(\"Log\"); setLocation(17, 340, 520, 260);", "There are no images open");
// the two-argument form moves the active window: after selectWindow("Log"), the Log
Runs("selectWindow(\"Log\"); setLocation(37, 219);");
g = eval("script", Geom);
Same(g, "37,219");
// so with an image current, it moves the Log and leaves the image where it was
newImage("ijmtest 14 current", "8-bit black", 120, 90, 1);
getLocationAndSize(x0, y0, w, h);
selectWindow("Log");
setLocation(333, 222);
g = eval("script", Geom);
Same(g, "333,222");
getLocationAndSize(x, y, w, h);
g = "" + x + "," + y;
was = "" + x0 + "," + y0;
Same(g, was);
// the four-argument form moves the image
setLocation(353, 242, 120, 90);
getLocationAndSize(x, y, w, h);
g = "" + x + "," + y;
Same(g, "353,242");
p = split(g0, ",");
q = eval("script", "WindowManager.getFrame('Log').setLocation(" + p[0] + ", " + p[1] + "); '';");

//// the-log-and-the-results-window-open-at-the-geometry-the-last-one-saved-not-at-a-platform-default [windows]
// the Log as it opens with no geometry saved in Prefs (a closing Log saves its
// own): 400x250
Geom = "var f = WindowManager.getFrame('Log'); f.getX() + ',' + f.getY() + ',' + f.getWidth() + 'x' + f.getHeight();";
if (isOpen("Log")) print("\\Close");
loc = call("ij.Prefs.get", "log.loc", "");
w = call("ij.Prefs.get", "log.width", "");
h = call("ij.Prefs.get", "log.height", "");
q = call("ij.Prefs.set", "log.loc", "");
print("ijmtest 14 Log");
g = eval("script", Geom);
p = split(g, ",");
Same(p[2], "400x250");
// centred across ImageJ's screen, a quarter of the way down
b = eval("script", "var r = GUI.getMaxWindowBounds(IJ.getInstance()); r.x + ',' + r.y + ',' + r.width + ',' + r.height;");
r = split(b, ",");
x = parseInt(r[0]) + floor((parseInt(r[2]) - 400) / 2);
y = parseInt(r[1]) + floor((parseInt(r[3]) - 250) / 4);
at = p[0] + "," + p[1];
Same(at, "" + x + "," + y);
// the entry: with a geometry in Prefs, the Log opens there
print("\\Close");
q = call("ij.Prefs.set", "log.loc", "41,380");
q = call("ij.Prefs.set", "log.width", "600");
q = call("ij.Prefs.set", "log.height", "300");
print("ijmtest 14 Log again");
g = eval("script", Geom);
Same(g, "41,380,600x300");
print("\\Close");
q = call("ij.Prefs.set", "log.loc", loc);
q = call("ij.Prefs.set", "log.width", w);
q = call("ij.Prefs.set", "log.height", h);
// the Results window reads results.loc, .width and .height the same way, and
// uses them only when all three are there: a location with no width is default
Geom = replace(Geom, "'Log'", "'Results'");
if (isOpen("Results")) close("Results");
loc = call("ij.Prefs.get", "results.loc", "");
w = call("ij.Prefs.get", "results.width", "");
h = call("ij.Prefs.get", "results.height", "");
q = call("ij.Prefs.set", "results.loc", "43,377");
q = call("ij.Prefs.set", "results.width", "0");
setResult("A", 0, 1);
updateResults();
g = eval("script", Geom);
p = split(g, ",");
Same(p[2], "400x250");
run("Clear Results");
close("Results");
q = call("ij.Prefs.set", "results.loc", "43,377");
q = call("ij.Prefs.set", "results.width", "611");
q = call("ij.Prefs.set", "results.height", "303");
setResult("A", 0, 1);
updateResults();
g = eval("script", Geom);
Same(g, "43,377,611x303");
// a table of any other name keeps none: it does not take the Results geometry
Table.create("ijmtest 14 table");
Table.set("A", 0, 1);
Table.update;
g = eval("script", replace(Geom, "'Results'", "'ijmtest 14 table'"));
ok = indexOf(g, "x") > 0;
Same(ok, 1);
used = 0;
if (g == "43,377,611x303") used = 1;
Same(used, 0);
close("ijmtest 14 table");
run("Clear Results");
close("Results");
q = call("ij.Prefs.set", "results.loc", loc);
q = call("ij.Prefs.set", "results.width", w);
q = call("ij.Prefs.set", "results.height", h);

//// the-log-is-placed-and-sized-through-eval-and-the-geometry-sticks [windows]
Geom = "var f = WindowManager.getFrame('Log'); f == null ? 'none' : f.getX() + ',' + f.getY() + ',' + f.getWidth() + 'x' + f.getHeight();";
print("ijmtest 14 Log");
g0 = eval("script", Geom);
q = eval("script", "var f = WindowManager.getFrame('Log'); if (f != null) { f.setLocation(41, 380); f.setSize(600, 300); } '';");
g = eval("script", Geom);
Same(g, "41,380,600x300");
for (k = 0; k < 300; k++) print("ijmtest 14 line " + k);
g = eval("script", Geom);
Same(g, "41,380,600x300");
close("Log");
g = eval("script", Geom);
Same(g, "none");
print("ijmtest 14 Log again");
g = eval("script", Geom);
Same(g, "41,380,600x300");
// the Log is not raised above an image: what is on top at a point inside the
// Log is read off the screen. Both windows go in the always-on-top band, the
// Log first, so that no other application covers them; print changes nothing
// about their order unless it raises the Log.
newImage("ijmtest 14 cover", "RGB black", 760, 420, 1);
setColor(255, 0, 255);
fillRect(0, 0, 760, 420);
At = "var lg = WindowManager.getFrame('Log'), im = WindowManager.getImage('ijmtest 14 cover').getWindow(), r = new java.awt.Robot();"
	+ "function at(x, y) { var c = r.getPixelColor(x, y); return (c.getRed() > 200 && c.getGreen() < 60 && c.getBlue() > 200) ? 'image' : 'other'; }"
	+ "var c = im.getCanvas(), o = c.getLocationOnScreen();"
	+ "function inside(x, y) { return x > o.x && y > o.y && x < o.x + c.getWidth() && y < o.y + c.getHeight(); }";
q = eval("script", At + "im.setLocation(11, 330); lg.setAlwaysOnTop(true); im.setAlwaysOnTop(true); '';");
wait(300);
for (k = 0; k < 300; k++) print("ijmtest 14 line over the image " + k);
wait(300);
// a point in the Log, and a control point in the image beside it
s = eval("script", At + "(inside(341, 530) && inside(681, 530)) ? at(341, 530) + ',' + at(681, 530) : 'outside,outside';");
q = eval("script", At + "lg.toFront(); '';");
wait(300);
raised = eval("script", At + "at(341, 530);");
q = eval("script", At + "lg.setAlwaysOnTop(false); im.setAlwaysOnTop(false); '';");
close("ijmtest 14 cover");
p = split(g0, ",x");
q = eval("script", "var f = WindowManager.getFrame('Log'); f.setLocation(" + p[0] + ", " + p[1] + "); f.setSize(" + p[2] + ", " + p[3] + "); '';");
p = split(s, ",");
if (p[1] != "image") Skip("the image is not what the screen shows beside the Log");
if (raised != "other") Skip("a raised Log is not what the screen shows");
Same(p[0], "image");

//// the-main-window-moves-only-through-eval-and-run-main-window-enter-does-not-exist-on-macos [gui]
Pos = "var p = IJ.getInstance().getLocation(); p.x + ',' + p.y;";
Active = "'' + IJ.getInstance().isActive();";
p0 = eval("script", Pos);
q = eval("script", "IJ.getInstance().setLocation(37, 19); '';");
p = eval("script", Pos);
Same(p, "37,19");
// getSize().width reads a resize back the same way, as the frame's own bounds say
w0 = eval("script", "var d = IJ.getInstance().getSize(); d.width + ',' + d.height;");
d = split(w0, ",");
w1 = parseInt(d[0]) + 37;
q = eval("script", "IJ.getInstance().setSize(" + w1 + ", " + d[1] + "); '';");
w = eval("script", "'' + IJ.getInstance().getSize().width;");
Same(w, w1);
r = call("ij.IJ.getInstance");
i = indexOf(r, "[");
r = substring(r, i + 1);
r = split(r, ",x");
Same(r[3], w1);
q = eval("script", "IJ.getInstance().setSize(" + w0 + "); '';");
// setLocation after selecting the main window does not move it
newImage("ijmtest 14 cover", "8-bit ramp", 800, 500, 1);
selectWindow("ImageJ");
setLocation(111, 77);
p = eval("script", Pos);
Same(p, "37,19");
// raising it, each time from behind the image: the eval, the menu command on
// Windows, and selectWindow
a = Behind();
Same(a, "false");
q = eval("script", "IJ.getInstance().toFront(); '';");
wait(500);
a = eval("script", Active);
Same(a, "true");
os = getInfo("os.name");
if (startsWith(os, "Mac")) Fails("run(\"Main Window [enter]\");", "Unrecognized command");
else {
	a = Behind();
	Same(a, "false");
	run("Main Window [enter]");
	wait(500);
	a = eval("script", Active);
	Same(a, "true");
}
a = Behind();
Same(a, "false");
selectWindow("ImageJ");
wait(500);
a = eval("script", Active);
Same(a, "true");
p = split(p0, ",");
q = eval("script", "IJ.getInstance().setLocation(" + p[0] + ", " + p[1] + "); '';");
function Behind() {
	selectImage("ijmtest 14 cover");
	wait(500);
	return eval("script", "'' + IJ.getInstance().isActive();");
}

//// the-command-table-omits-installed-macros-which-run-still-finds [windows]
List.setCommands();
t = List.get("Paintbrush Tool Options...");
u = List.get("Tile");
List.clear();
Same(t, "");
ok = lengthOf(u) > 0;
Same(ok, 1);
m = call("ij.plugin.MacroInstaller.isMacroCommand", "Paintbrush Tool Options...");
Same(m, "true");
// run() finds it: the StartupMacros options macro writes its Prefs key
old = call("ij.Prefs.get", "startup.brush", "10");
run("Paintbrush Tool Options...", "brush=9");
b = call("ij.Prefs.get", "startup.brush", "");
Same(b, "9");
run("Paintbrush Tool Options...", "brush=" + old);

//// the-main-window-does-not-scale-with-the-screen [gui]
// its width is the toolbar's, which Toolbar sets from its button count and
// size, plus the frame's borders; the screen's width is not in it
w = eval("script", "var ij = IJ.getInstance(), i = ij.getInsets();"
	+ "ij.getWidth() + ',' + (Toolbar.getInstance().getPreferredSize().width + i.left + i.right);");
p = split(w, ",");
Same(p[0], p[1]);

//// most-window-chores-need-no-eval [gui]
Geom = "var f = WindowManager.getFrame('Log'); f == null ? 'none' : f.getX() + ',' + f.getY() + ',' + f.getWidth() + 'x' + f.getHeight();";
Main = "var f = IJ.getInstance(); f.getX() + ',' + f.getY() + ',' + f.getWidth() + 'x' + f.getHeight();";
LogFrames = "var n = 0, ws = java.awt.Window.getWindows(); for (var i = 0; i < ws.length; i++) if (ws[i] instanceof java.awt.Frame && ('' + ws[i].getTitle()) == 'Log') n++; '' + n;";
print("ijmtest 14 Log");
g0 = eval("script", Geom);
p0 = eval("script", Main);
// call() reads a frame's bounds from its toString, live
q = eval("script", "WindowManager.getFrame('Log').setBounds(11, 301, 433, 211); IJ.getInstance().setLocation(37, 19); '';");
r = call("ij.WindowManager.getFrame", "Log");
b = Bounds(r);
Same(b, "11,301,433x211");
r = call("ij.IJ.getInstance");
b = Bounds(r);
e = eval("script", Main);
Same(b, e);
// print("\\Close") behind isOpen closes the Log, and only the Log
newImage("ijmtest 14 current", "8-bit black", 120, 90, 1);
id = getImageID();
n = nImages;
if (isOpen("Log")) print("\\Close");
there = isOpen("Log");
Same(there, 0);
i = getImageID();
Same(i, id);
i = nImages;
Same(i, n);
// unguarded, with no Log, it builds one to close it
c0 = eval("script", LogFrames);
print("\\Close");
c1 = eval("script", LogFrames);
built = parseInt(c1) - parseInt(c0);
Same(built, 1);
// a re-created Log comes back where it was placed
print("ijmtest 14 Log again");
g = eval("script", Geom);
Same(g, "11,301,433x211");
// selectWindow("ImageJ") raises the main window and leaves the current image
selectImage(id);
wait(500);
a = eval("script", "'' + IJ.getInstance().isActive();");
Same(a, "false");
selectWindow("ImageJ");
wait(500);
a = eval("script", "'' + IJ.getInstance().isActive();");
Same(a, "true");
i = getImageID();
Same(i, id);
// the geometry granted is not the one asked for: a 0 px wide Log
q = eval("script", "WindowManager.getFrame('Log').setSize(0, 211); '';");
g = eval("script", Geom);
p = split(g, ",x");
if (startsWith(getInfo("os.name"), "Windows")) Same(p[2], "136");
p = split(g0, ",x");
q = eval("script", "var f = WindowManager.getFrame('Log'); f.setLocation(" + p[0] + ", " + p[1] + "); f.setSize(" + p[2] + ", " + p[3] + "); '';");
p = split(p0, ",x");
q = eval("script", "IJ.getInstance().setLocation(" + p[0] + ", " + p[1] + "); '';");
function Bounds(raw) {
	parts = split(substring(raw, indexOf(raw, "[") + 1), ",");
	return parts[1] + "," + parts[2] + "," + parts[3];
}

//// selectwindow-on-any-window-but-the-toolbar-can-wait-up-to-1-s [windows]
// two ImageJ frames that WindowManager knows, one of which cannot take focus
q = eval("script", "function f(t, x, focus) { var w = new Packages.ij.plugin.frame.PlugInFrame(t); w.setFocusableWindowState(focus);"
	+ " w.setBounds(x, 300, 300, 200); WindowManager.addWindow(w); w.setVisible(true); }"
	+ "f('ijmtest 14 ordinary', 500, true); f('ijmtest 14 unfocusable', 850, false); '';");
print("ijmtest 14 Log");
wait(500);
tOrdinary = Took("ijmtest 14 ordinary");
tToolbar = Took("ImageJ");
tUnfocusable = Took("ijmtest 14 unfocusable");
// the Log takes focus, and is still waited for: it never tells WindowManager it is active
tLog = Took("Log");
// at once again it returns: the timed-out wait recorded it as active itself
tAgain = Took("Log");
active =eval("script", "var w = java.awt.KeyboardFocusManager.getCurrentKeyboardFocusManager().getActiveWindow(); w == null ? 'none' : '' + w.getTitle();");
q = eval("script", "WindowManager.getFrame('ijmtest 14 ordinary').close(); WindowManager.getFrame('ijmtest 14 unfocusable').close(); '';");
// the control: a frame that takes focus ends the wait
if (tOrdinary >= 1000) Skip("no window was given focus");
ok = tOrdinary < 500;
Same(ok, 1);
ok = tToolbar < 100;
Same(ok, 1);
ok = tUnfocusable >= 1000 && tUnfocusable < 1500;
Same(ok, 1);
ok = tLog >= 1000 && tLog < 1500;
Same(ok, 1);
ok = tAgain < 500;
Same(ok, 1);
Same(active, "Log");
function Took(title) {
	t0 = getTime();
	selectWindow(title);
	return getTime() - t0;
}

//// the-console-is-not-an-imagej-window-and-the-macro-language-cannot-see-it [gui]
Frame = "var f = null, ws = java.awt.Window.getWindows(); for (var i = 0; i < ws.length; i++) if (('' + ws[i].getClass().getName()) == 'javax.swing.JFrame'"
	+ " && ('' + ws[i].getTitle()) == 'Console' && ws[i].isDisplayable()) f = ws[i];";
print("ijmtest 14 Log");
// the rig: the Console is there, a plain JFrame
vis0 = eval("script", Frame + "f == null ? 'none' : '' + f.isVisible();");
ok = 1;
if (vis0 == "none") ok = 0;
Same(ok, 1);
titles = getList("window.titles");
hasLog = 0;
hasConsole = 0;
for (k = 0; k < titles.length; k++) {
	if (titles[k] == "Log") hasLog = 1;
	if (titles[k] == "Console") hasConsole = 1;
}
Same(hasLog, 1);
Same(hasConsole, 0);
c = isOpen("Console");
Same(c, 0);
c = isOpen("Log");
Same(c, 1);
f = eval("script", "'' + (WindowManager.getFrame('Console') == null) + ' ' + (WindowManager.getFrame('Log') == null);");
Same(f, "true false");
// close("Console") neither aborts nor closes it
q = eval("script", Frame + "f.setVisible(true); '';");
Runs("close(\"Console\");");
v = eval("script", Frame + "'' + f.isVisible();");
Same(v, "true");
// selectWindow aborts through Macro.abort(), which a child macro reports as a
// clean end: the line after it must not run, and ImageJ keeps the message
Runs("Mark(1); selectWindow(\"Console\"); Mark(2);");
m = Marks();
Same(m, "1");
e = call("ij.IJ.getErrorMessage");
Same(e, "No window with the title \"Console\" found.");
// run("Console") re-shows a hidden console
q = eval("script", Frame + "f.setVisible(false); '';");
run("Console");
wait(300);
v = eval("script", Frame + "'' + f.isVisible();");
Same(v, "true");
q = eval("script", Frame + "f.setVisible(" + vis0 + "); '';");

//// only-stderr-opens-the-console-and-hiding-it-does-not-hold [gui]
Frame = "var f = null, ws = java.awt.Window.getWindows(); for (var i = 0; i < ws.length; i++) if (('' + ws[i].getClass().getName()) == 'javax.swing.JFrame'"
	+ " && ('' + ws[i].getTitle()) == 'Console' && ws[i].isDisplayable()) f = ws[i];";
// Shows waits up to 2 s for the Console to be visible, and says whether it was
Shows = "var S = java.lang.System, t0 = S.currentTimeMillis(), f = null;"
	+ "while (S.currentTimeMillis() - t0 < 2000) { var ws = java.awt.Window.getWindows();"
	+ " for (var i = 0; i < ws.length; i++) if (ws[i] instanceof java.awt.Frame && ('' + ws[i].getTitle()) == 'Console' && ws[i].isVisible()) f = ws[i];"
	+ " if (f != null) break; java.lang.Thread.sleep(20); } '' + (f != null);";
vis0 = eval("script", Frame + "f == null ? 'none' : '' + f.isVisible();");
ok = 1;
if (vis0 == "none") ok = 0;
Same(ok, 1);
// stdout is never shown
q = eval("script", Frame + "f.setVisible(false); java.lang.System.out.println('ijmtest 14 stdout'); '';");
v = eval("script", Shows);
Same(v, "false");
// stderr shows it, again after a hide, and again after a dispose
q = eval("script", "java.lang.System.err.println('ijmtest 14 stderr'); '';");
v = eval("script", Shows);
Same(v, "true");
q = eval("script", Frame + "f.setVisible(false); java.lang.System.err.println('ijmtest 14 stderr again'); '';");
v = eval("script", Shows);
Same(v, "true");
q = eval("script", Frame + "f.dispose(); java.lang.System.err.println('ijmtest 14 stderr after dispose'); '';");
v = eval("script", Shows);
Same(v, "true");
q = eval("script", Frame + "f.setVisible(" + vis0 + "); '';");

//// pane-setwindow-null-silences-the-console-and-keeps-its-text [gui]
Pane = "var c = Packages.net.imagej.legacy.IJ1Helper.getLegacyContext(), loader = c.getClass().getClassLoader();"
	+ "var pane = c.service(java.lang.Class.forName('org.scijava.ui.UIService', true, loader)).getDefaultUI().getConsolePane();"
	+ "var f = null, ws = java.awt.Window.getWindows(); for (var i = 0; i < ws.length; i++) if (('' + ws[i].getClass().getName()) == 'javax.swing.JFrame'"
	+ " && ('' + ws[i].getTitle()) == 'Console' && ws[i].isDisplayable()) f = ws[i];"
	+ "function text(k) { var n = 0; if (k instanceof javax.swing.JTextPane) n += k.getDocument().getLength();"
	+ " if (k instanceof java.awt.Container) { var a = k.getComponents(); for (var i = 0; i < a.length; i++) n += text(a[i]); } return n; }";
Shows = "var S = java.lang.System, t0 = S.currentTimeMillis(), f = null;"
	+ "while (S.currentTimeMillis() - t0 < 2000) { var ws = java.awt.Window.getWindows();"
	+ " for (var i = 0; i < ws.length; i++) if (ws[i] instanceof java.awt.Frame && ('' + ws[i].getTitle()) == 'Console' && ws[i].isVisible()) f = ws[i];"
	+ " if (f != null) break; java.lang.Thread.sleep(20); } '' + (f != null);";
vis0 = eval("script", Pane + "'' + f.isVisible();");
ok = 0;
if (vis0 == "true") ok = 1;
if (vis0 == "false") ok = 1;
Same(ok, 1);
// silenced: stderr shows nothing, and the text still lands
n0 = eval("script", Pane + "f.setVisible(false); pane.setWindow(null); '' + text(pane.getComponent());");
q = eval("script", "java.lang.System.err.println('ijmtest 14 written while silent'); '';");
v = eval("script", Shows);
Same(v, "false");
n1 = eval("script", Pane + "'' + text(pane.getComponent());");
grew = parseInt(n1) > parseInt(n0);
Same(grew, 1);
// while detached, Window > Console is dead
run("Console");
v = eval("script", Shows);
Same(v, "false");
// put back, stderr shows it again
q = eval("script", Pane + "pane.setWindow(f); java.lang.System.err.println('ijmtest 14 restored'); '';");
v = eval("script", Shows);
Same(v, "true");
q = eval("script", Pane + "f.setVisible(" + vis0 + "); '';");

//// window-getwindows-keeps-disposed-windows [windows]
newImage("ijmtest 14 corpse", "8-bit black", 64, 64, 1);
r = eval("script", "var imp = WindowManager.getCurrentImage(), w = imp.getWindow(); imp.close(); java.lang.Thread.sleep(300);"
	+ "var n = 0, ws = java.awt.Window.getWindows(); for (var i = 0; i < ws.length; i++) if (ws[i] === w) n++;"
	+ "n + ' listed, displayable ' + w.isDisplayable();");
Same(r, "1 listed, displayable false");
there = isOpen("ijmtest 14 corpse");
Same(there, 0);
