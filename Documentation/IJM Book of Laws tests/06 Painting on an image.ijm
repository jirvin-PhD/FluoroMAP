// IJM Book of Laws tests: Painting on an image. One check per [TESTED] entry, named
// by the slug of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// The tools are driven by mouse events handed to the image's canvas on the
// event thread, the path a real click takes from the window to the tool. The
// drag is a JavaScript string the check passes to eval("script"): the points
// are in ijmtest.path ("x,y x,y ..."), the modifier keys in ijmtest.mods.

//// settool-paintbrush-tool-gets-whichever-of-two-same-named-paintbrushes-the-toolbar-holds [windows]
// Drag selects the tool of ID ijmtest.tool for the stroke (-1: the current one) and puts
// back the one it found, so a check that stops leaves the toolbar as it was
Drag = "var S = Packages.java.lang.System, E = Packages.java.awt.event.MouseEvent, T = Packages.java.lang.Thread;"
	+ "var c = Packages.ij.WindowManager.getCurrentImage().getCanvas(), m = parseInt(S.getProperty('ijmtest.mods'));"
	+ "var TB = Packages.ij.gui.Toolbar, tu = parseInt(S.getProperty('ijmtest.tool')), t0 = TB.getToolId();"
	+ "function post(id, xy, mods) { Packages.java.awt.EventQueue.invokeAndWait(new Packages.java.lang.Runnable({ run: function () {"
	+ " c.dispatchEvent(new E(c, id, S.currentTimeMillis(), mods, parseInt(xy[0]), parseInt(xy[1]), 1, false, E.BUTTON1)); } })); T.sleep(60); }"
	+ "var p = ('' + S.getProperty('ijmtest.path')).split(' '), xy = p[0].split(',');"
	+ "try {"
	+ " if (tu >= 0) TB.getInstance().setTool(tu);"
	+ " post(E.MOUSE_PRESSED, xy, m | 1024); T.sleep(200);"
	+ " for (var i = 1; i < p.length; i++) { xy = p[i].split(','); post(E.MOUSE_DRAGGED, xy, m | 1024); }"
	+ " post(E.MOUSE_RELEASED, xy, m); T.sleep(400);"
	+ "} finally { TB.getInstance().setTool(t0); } '';";
oldTool = toolID;
oldFg = getValue("rgb.foreground");
oldBg = getValue("rgb.background");
oldBrush = call("ij.Prefs.get", "startup.brush", "10");
// the StartupMacros toolbar: the name finds a slot (10, 15-21) holding the macro tool
setTool(0);
setTool("Paintbrush Tool");
id = toolID;
name = call("ij.IJ.getToolName");
plug = "" + call("ij.gui.Toolbar.getPlugInTool");
setTool(oldTool);
q = call("java.lang.System.setProperty", "ijmtest.tool", "" + id);
slot = id == 10;
if (id >= 15) { if (id <= 21) slot = 1; }
Same(slot, 1);
Same(name, "Paintbrush Tool");
Same(plug, "null");
// the options command writes the macro tool's Prefs key only
w0 = call("ij.Prefs.get", "brush.width", "");
o0 = call("ij.Prefs.get", "brush.overlay", "");
run("Paintbrush Tool Options...", "brush=7");
b7 = call("ij.Prefs.get", "startup.brush", "");
run("Paintbrush Tool Options...", "brush=3");
b3 = call("ij.Prefs.get", "startup.brush", "");
w1 = call("ij.Prefs.get", "brush.width", "");
o1 = call("ij.Prefs.get", "brush.overlay", "");
Same(b7, "7");
Same(b3, "3");
Same(w1, w0);
Same(o1, o0);
// a stroke paints exactly the foreground, alt the background, ctrl-click a dot
setForegroundColor(255, 0, 255);
setBackgroundColor(0, 255, 0);
newImage("ijmtest 06 paint", "RGB black", 200, 150, 1);
q = call("java.lang.System.setProperty", "ijmtest.path", "20,20 60,40 120,100 150,60");
q = call("java.lang.System.setProperty", "ijmtest.mods", "0");
q = eval("script", Drag);
c = Colors();
Same(c, "magenta>0 green=0 other=0");
q = call("java.lang.System.setProperty", "ijmtest.path", "20,130 100,120 180,130");
q = call("java.lang.System.setProperty", "ijmtest.mods", "512");
q = eval("script", Drag);
c = Colors();
Same(c, "magenta>0 green>0 other=0");
// a ctrl-click far from both strokes
q = call("java.lang.System.setProperty", "ijmtest.path", "185,10");
q = call("java.lang.System.setProperty", "ijmtest.mods", "128");
q = eval("script", Drag);
dot = getPixel(185, 10) & 16777215;
Same(dot, 16711935);
c = Colors();
Same(c, "magenta>0 green>0 other=0");
// with no slot of that name the keywords decide, and "brush" is the selection brush:
// the slot is renamed for the one call, and the oval type and tool are put back after the drag
newImage("ijmtest 06 brush", "8-bit black", 200, 150, 1);
q = call("java.lang.System.setProperty", "ijmtest.path", "30,30 80,60 120,90");
q = call("java.lang.System.setProperty", "ijmtest.mods", "0");
q = call("java.lang.System.setProperty", "ijmtest.tool", "-1");
Fall = "var TB = Packages.ij.gui.Toolbar, tb = TB.getInstance(), fn = tb.getClass().getDeclaredField('names'), fo = tb.getClass().getDeclaredField('ovalType');"
	+ "fn.setAccessible(true); fo.setAccessible(true);"
	+ "var names = fn.get(tb), slot = -1, ok = false, o0 = fo.getInt(null), t0 = TB.getToolId(), got = '';"
	+ "for (var i = 0; i < names.length; i++) if (names[i] != null && String(names[i]) == 'Paintbrush Tool') slot = i;"
	+ "var drag = function () {" + Drag + "};"
	+ "try {"
	+ " try { names[slot] = 'Paintbrush Tool (renamed)'; ok = Packages.ij.IJ.setTool('Paintbrush Tool'); } finally { names[slot] = 'Paintbrush Tool'; }"
	+ " got = ok + ' ' + TB.getToolId() + ' ' + TB.getToolName(); drag();"
	+ "} finally { fo.setInt(null, o0); tb.setTool(t0); }"
	+ "got;";
r = eval("script", Fall);
Same(r, "true 1 brush");
selected = selectionType() >= 0;
Same(selected, 1);
getRawStatistics(n, mean, min, max);
Same(max, 0);
t = toolID;
Same(t, oldTool);
// Pref: for one call the two keys hold ijmtest.prefs ("<width> <overlay>"), and after it
// they are put back as they were, an absent one removed
Pref = "var PF = Packages.java.lang.Class.forName('ij.Prefs', true, Packages.ij.IJ.getClassLoader()).getDeclaredField('ijPrefs'); PF.setAccessible(true);"
	+ "var PS = PF.get(null), PK = ['.brush.width', '.brush.overlay'], P0 = [PS.get(PK[0]), PS.get(PK[1])];"
	+ "var PV = ('' + Packages.java.lang.System.getProperty('ijmtest.prefs')).split(' ');"
	+ "function PSet(v) { for (var i = 0; i < 2; i++) { if (v[i] == null) PS.remove(PK[i]); else PS.put(PK[i], v[i]); } }";
// the built-in BrushTool, made without joining the toolbar: Toolbar.instance is null
// for its run(), which reads the Prefs and then finds no toolbar to install into
Make = Pref + "var S = Packages.java.lang.System, TB = Packages.ij.gui.Toolbar, tb = TB.getInstance(), fi = tb.getClass().getDeclaredField('instance'); fi.setAccessible(true);"
	+ "var t = new Packages.ij.plugin.tool.BrushTool(), fb = t.getClass().getDeclaredField('brushInstance'); fb.setAccessible(true);"
	+ "PSet(PV); try {"
	+ " Packages.java.awt.EventQueue.invokeAndWait(new Packages.java.lang.Runnable({ run: function () {"
	+ "  var b = fb.get(null); fi.set(null, null); try { t.run(''); } finally { fi.set(null, tb); fb.set(null, b); } } }));"
	+ "} finally { PSet(P0); }"
	+ "S.getProperties().put('ijmtest.brush' + S.getProperty('ijmtest.which'), t); '' + (TB.getPlugInTool() == null);";
// a stroke with that tool: its own handlers called as the canvas calls them, on the event thread
Stroke = Pref + "var S = Packages.java.lang.System, E = Packages.java.awt.event.MouseEvent, T = Packages.java.lang.Thread;"
	+ "var imp = Packages.ij.WindowManager.getCurrentImage(), c = imp.getCanvas(), m = parseInt(S.getProperty('ijmtest.mods'));"
	+ "var t = S.getProperties().get('ijmtest.brush' + S.getProperty('ijmtest.which'));"
	+ "function ev(id, xy, mods) { return new E(c, id, S.currentTimeMillis(), mods, c.screenX(parseInt(xy[0])), c.screenY(parseInt(xy[1])), 1, false, E.BUTTON1); }"
	+ "function edt(f) { Packages.java.awt.EventQueue.invokeAndWait(new Packages.java.lang.Runnable({ run: f })); T.sleep(40); }"
	+ "var p = ('' + S.getProperty('ijmtest.path')).split(' '), xy = p[0].split(',');"
	+ "PSet(PV); try {"
	+ " edt(function () { t.mousePressed(imp, ev(E.MOUSE_PRESSED, xy, m | 1024)); });"
	+ " for (var i = 1; i < p.length; i++) { xy = p[i].split(','); edt(function () { t.mouseDragged(imp, ev(E.MOUSE_DRAGGED, xy, m | 1024)); }); }"
	+ " edt(function () { t.mouseReleased(imp, ev(E.MOUSE_RELEASED, xy, m)); });"
	+ "} finally { PSet(P0); } '';";
q = call("java.lang.System.setProperty", "ijmtest.prefs", "7 false");
q = call("java.lang.System.setProperty", "ijmtest.which", "1");
r = eval("script", Make);
Same(r, "true");
// from here on each call puts 21 and true in the keys
q = call("java.lang.System.setProperty", "ijmtest.prefs", "21 true");
// the first tool still paints 7 px wide, into the pixels
setForegroundColor(255, 0, 255);
newImage("ijmtest 06 width", "RGB black", 200, 120, 1);
q = call("java.lang.System.setProperty", "ijmtest.path", "20,60 80,60 160,60");
q = call("java.lang.System.setProperty", "ijmtest.mods", "0");
q = eval("script", Stroke);
n = Column();
got = "" + n + " px, " + Overlay.size + " entries";
Same(got, "7 px, 0 entries");
// one made now paints 21 px wide onto a zero-transparent image entry named [Brush]
q = call("java.lang.System.setProperty", "ijmtest.which", "2");
r = eval("script", Make);
newImage("ijmtest 06 overlay", "RGB black", 200, 120, 1);
q = eval("script", Stroke);
getRawStatistics(n, mean, min, max);
Same(max, 0);
e = eval("script", "var o = Packages.ij.WindowManager.getCurrentImage().getOverlay(), r = o.get(0);"
	+ "'' + o.size() + ' ' + r.getName() + ' ' + r.getClass().getSimpleName() + ' ' + r.getZeroTransparent();");
Same(e, "1 [Brush] ImageRoi true");
run("Select None");
run("Flatten");
n = Column();
Same(n, 21);
// its ctrl-click takes the foreground from the pixel under it and paints nothing
q = call("java.lang.System.setProperty", "ijmtest.which", "1");
newImage("ijmtest 06 pick", "RGB black", 200, 120, 1);
setColor(0, 128, 255);
fillRect(10, 10, 40, 40);
q = call("java.lang.System.setProperty", "ijmtest.path", "30,30");
q = call("java.lang.System.setProperty", "ijmtest.mods", "128");
q = eval("script", Stroke);
fg = getValue("rgb.foreground");
Same(fg, 33023);
c = Colors();
Same(c, "magenta=0 green=0 other=1600");
// put back: the BrushTools dropped; the Prefs keys are as they were
q = eval("script", "var P = Packages.java.lang.System.getProperties(); P.remove('ijmtest.brush1'); P.remove('ijmtest.brush2'); '';");
w2 = call("ij.Prefs.get", "brush.width", "");
o2 = call("ij.Prefs.get", "brush.overlay", "");
Same(w2, w0);
Same(o2, o0);
run("Paintbrush Tool Options...", "brush=" + oldBrush);
setForegroundColor((oldFg >> 16) & 255, (oldFg >> 8) & 255, oldFg & 255);
setBackgroundColor((oldBg >> 16) & 255, (oldBg >> 8) & 255, oldBg & 255);
setTool(oldTool);
function Column() {
	// magenta pixels in column 100
	cn = 0;
	for (cy = 0; cy < getHeight(); cy++) { if ((getPixel(100, cy) & 16777215) == 16711935) cn++; }
	return cn;
}
function Colors() {
	nm = 0; ng = 0; no = 0;
	for (y = 0; y < getHeight(); y++) for (x = 0; x < getWidth(); x++) {
		p = getPixel(x, y) & 16777215;
		if (p == 16711935) nm++; else if (p == 65280) ng++; else if (p != 0) no++;
	}
	s = "magenta=0";
	if (nm > 0) s = "magenta>0";
	if (ng > 0) s = s + " green>0"; else s = s + " green=0";
	return s + " other=" + no;
}

//// one-exact-color-is-read-back-from-an-rgb-image-by-thresholding-each-channel-at-its-component-and-anding
setOption("BlackBackground", true);
newImage("ijmtest 06 render", "8-bit ramp", 200, 100, 1);
run("RGB Color");
setColor(255, 0, 255);
fillRect(10, 10, 20, 5);
// near misses of one unit, which a tolerant reading would take
setColor(254, 0, 255);
fillRect(10, 30, 20, 5);
setColor(255, 1, 255);
fillRect(40, 30, 10, 5);
render = getImageID();
m = ExactMask(render, 255, 0, 255);
getHistogram(v, h, 256);
Same(h[255], 100);
selectImage(render);
n = 0;
for (y = 0; y < 100; y++) for (x = 0; x < 200; x++) { if ((getPixel(x, y) & 16777215) == 16711935) n++; }
Same(n, 100);
// a yellow outline burned in across the marks adds no pixel of the paint color
makeRectangle(20, 5, 40, 30);
Overlay.addSelection("yellow", 3);
run("Select None");
run("Flatten");
flat = getImageID();
m2 = ExactMask(flat, 255, 0, 255);
imageCalculator("Subtract create", m2, m);
getHistogram(v, h, 256);
Same(h[255], 0);
function ExactMask(id, r, g, b) {
	selectImage(id);
	run("Duplicate...", "title=[ijmtest 06 split]");
	run("RGB Stack");
	st = getImageID();
	comp = newArray(r, g, b);
	ids = newArray(3);
	for (k = 0; k < 3; k++) {
		selectImage(st);
		setSlice(k + 1);
		run("Duplicate...", "title=[ijmtest 06 channel]");
		setThreshold(comp[k], comp[k]);
		run("Convert to Mask");
		ids[k] = getImageID();
	}
	imageCalculator("AND", ids[0], ids[1]);
	imageCalculator("AND", ids[0], ids[2]);
	selectImage(st);
	close();
	selectImage(ids[0]);
	return ids[0];
}

//// a-ramp-lut-already-holds-its-end-color-wherever-the-display-saturates
// columns 0-99 hold 0-99, columns 100-119 hold 220-239: past a display max of 200
newImage("ijmtest 06 ramp", "8-bit black", 120, 10, 1);
for (x = 0; x < 120; x++) {
	v = x;
	if (x >= 100) v = 120 + x;
	for (y = 0; y < 10; y++) setPixel(x, y, v);
}
src = getImageID();
run("Duplicate...", "title=[ijmtest 06 magenta]");
run("Magenta");
setMinAndMax(0, 200);
run("RGB Color");
n = CountColor(16711935);
Same(n, 200);
selectImage(src);
run("Duplicate...", "title=[ijmtest 06 green]");
run("Green");
setMinAndMax(0, 200);
run("RGB Color");
n = CountColor(16711935);
Same(n, 0);
n = CountColor(65280);
Same(n, 200);
function CountColor(rgb) {
	cn = 0;
	for (cy = 0; cy < getHeight(); cy++) for (cx = 0; cx < getWidth(); cx++) { if ((getPixel(cx, cy) & 16777215) == rgb) cn++; }
	return cn;
}

//// taking-the-canvas-off-its-own-mouse-listener-lists-stops-every-tool-on-that-window [windows]
Drag = "var S = Packages.java.lang.System, E = Packages.java.awt.event.MouseEvent, T = Packages.java.lang.Thread;"
	+ "var c = Packages.ij.WindowManager.getCurrentImage().getCanvas(), m = parseInt(S.getProperty('ijmtest.mods'));"
	+ "function post(id, xy, mods) { Packages.java.awt.EventQueue.invokeAndWait(new Packages.java.lang.Runnable({ run: function () {"
	+ " c.dispatchEvent(new E(c, id, S.currentTimeMillis(), mods, parseInt(xy[0]), parseInt(xy[1]), 1, false, E.BUTTON1)); } })); T.sleep(60); }"
	+ "var p = ('' + S.getProperty('ijmtest.path')).split(' '), xy = p[0].split(',');"
	+ "post(E.MOUSE_PRESSED, xy, m | 1024); T.sleep(200);"
	+ "for (var i = 1; i < p.length; i++) { xy = p[i].split(','); post(E.MOUSE_DRAGGED, xy, m | 1024); }"
	+ "post(E.MOUSE_RELEASED, xy, m); T.sleep(400); '';";
// Detach takes the canvas off both lists and adds a listener that counts what reaches it
Detach = "var S = Packages.java.lang.System, c = Packages.ij.WindowManager.getCurrentImage().getCanvas(), V = Packages.java.awt.event;"
	+ "S.setProperty('ijmtest.heard', '0');"
	+ "function hear(e) { S.setProperty('ijmtest.heard', '' + (parseInt(S.getProperty('ijmtest.heard')) + 1)); }"
	+ "var ml = new V.MouseListener({ mousePressed: hear, mouseReleased: hear, mouseClicked: hear, mouseEntered: hear, mouseExited: hear });"
	+ "var mm = new V.MouseMotionListener({ mouseDragged: hear, mouseMoved: hear });"
	+ "c.removeMouseListener(c); c.removeMouseMotionListener(c); c.addMouseListener(ml); c.addMouseMotionListener(mm);"
	+ "S.getProperties().put('ijmtest.ml', ml); S.getProperties().put('ijmtest.mm', mm); '';";
Attach = "var S = Packages.java.lang.System, c = Packages.ij.WindowManager.getCurrentImage().getCanvas(), P = S.getProperties();"
	+ "c.removeMouseListener(P.get('ijmtest.ml')); c.removeMouseMotionListener(P.get('ijmtest.mm'));"
	+ "c.addMouseListener(c); c.addMouseMotionListener(c); P.remove('ijmtest.ml'); P.remove('ijmtest.mm'); '';";
oldTool = toolID;
oldFg = getValue("rgb.foreground");
setForegroundColor(255, 255, 255);
setTool("rectangle");
setBatchMode(true);
newImage("ijmtest 06 canvas", "8-bit black", 200, 150, 1);
setBatchMode("show");
// the canvas is its own mouse and motion listener, and the only one
own = eval("script", "var c = Packages.ij.WindowManager.getCurrentImage().getCanvas(), a = c.getMouseListeners(), b = c.getMouseMotionListeners();"
	+ " '' + a.length + ' ' + (a[0] === c) + ' ' + b.length + ' ' + (b[0] === c);");
Same(own, "1 true 1 true");
q = call("java.lang.System.setProperty", "ijmtest.path", "30,30 80,60 120,90");
q = call("java.lang.System.setProperty", "ijmtest.mods", "0");
q = eval("script", Drag);
t = selectionType();
Same(t, 0);
run("Select None");
q = eval("script", Detach);
q = eval("script", Drag);
t = selectionType();
Same(t, -1);
// the press, the two drags and the release reached the new listener
heard = call("java.lang.System.getProperty", "ijmtest.heard");
Same(heard, "4");
setTool("Paintbrush Tool");
pb = toolID;
q = eval("script", Drag);
getRawStatistics(n, mean, min, max);
Same(max, 0);
// put back, and both tools act again; the toolbar was never changed
q = eval("script", Attach);
t = toolID;
Same(t, pb);
q = eval("script", Drag);
getRawStatistics(n, mean, min, max);
Same(max, 255);
setTool("rectangle");
q = eval("script", Drag);
t = selectionType();
Same(t, 0);
setForegroundColor((oldFg >> 16) & 255, (oldFg >> 8) & 255, oldFg & 255);
setTool(oldTool);
