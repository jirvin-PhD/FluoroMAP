// IJM Book of Laws tests: Batch mode. One check per [TESTED] entry, named by the
// slug of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// A child macro (Fails, Runs) starts out of batch mode with no hidden images,
// whatever its caller holds: a check that needs hidden images in a child
// builds them there.

//// setbatchmode-false-discards-every-hidden-image-but-the-active-one [windows]
Shown = "var i = Packages.ij.WindowManager.getCurrentImage(); (i != null && i.getWindow() != null) ? '1' : '0';";
setBatchMode(true);
newImage("A", "8-bit black", 8, 8, 1);
newImage("B", "8-bit black", 8, 8, 1);
setBatchMode(false);
n = nImages;
Same(n, 1);
t = getTitle();
Same(t, "B");
s = eval("script", Shown);
Same(s, "1");
// the loss shows at the next selectImage of a lost image, which names it
Fails('setBatchMode(true); newImage("A", "8-bit black", 8, 8, 1); newImage("B", "8-bit black", 8, 8, 1); setBatchMode(false); Mark(1); selectImage("A");', '"A" not found');
m = Marks();
Same(m, "1");
// "exit and display" displays all of them, and leaves batch mode for good
close("*");
setBatchMode(true);
newImage("A", "8-bit black", 8, 8, 1);
newImage("B", "8-bit black", 8, 8, 1);
setBatchMode("exit and display");
n = nImages;
Same(n, 2);
selectImage("A");
s = eval("script", Shown);
Same(s, "1");
newImage("C", "8-bit black", 8, 8, 1);
s = eval("script", Shown);
Same(s, "1");

//// a-helper-that-leaves-batch-mode-must-restore-it [windows]
Shown = "var i = Packages.ij.WindowManager.getCurrentImage(); (i != null && i.getWindow() != null) ? '1' : '0';";
// is("Batch Mode") is 0 outside and 1 inside, at call depth 1 and 2 too
setBatchMode(false);
b = Depth2();
Same(b, 0);
setBatchMode(true);
b = is("Batch Mode");
Same(b, 1);
b = Depth1();
Same(b, 1);
b = Depth2();
Same(b, 1);
// setBatchMode(true) when already true is harmless
newImage("K1", "8-bit black", 8, 8, 1);
newImage("K2", "8-bit black", 8, 8, 1);
setBatchMode(true);
n = nImages;
Same(n, 2);
// called from inside batch: the caller stays in, and its non-active hidden image survives
Helper();
b = is("Batch Mode");
Same(b, 1);
ok = isOpen("K1");
Same(ok, 1);
// one that exits unconditionally drops its caller out for good: later images come on screen
Exiter();
b = is("Batch Mode");
Same(b, 0);
newImage("Later", "8-bit black", 8, 8, 1);
s = eval("script", Shown);
Same(s, "1");
// called from outside batch: the caller comes back out, and the helper's image is visible
close("*");
Helper();
b = is("Batch Mode");
Same(b, 0);
t = getTitle();
Same(t, "Made");
s = eval("script", Shown);
Same(s, "1");
function Helper() {
	wasBatch = is("Batch Mode");
	setBatchMode(true);
	newImage("Made", "8-bit black", 8, 8, 1);
	if (!wasBatch) setBatchMode("exit and display");
}
function Exiter() {
	setBatchMode(true);
	newImage("Made", "8-bit black", 8, 8, 1);
	setBatchMode("exit and display");
}
function Depth1() { return is("Batch Mode"); }
function Depth2() { return Depth1(); }

//// a-rectangle-selection-does-not-appear-on-an-image-shown-by-setbatchmode-show [windows]
// what reaches the screen, without an eye: the paint events the event queue hands the
// canvas of S, counted; and what a paint draws, the canvas painted offscreen and one pixel read
Listen = "var n = new java.util.concurrent.atomic.AtomicInteger(0), c = Packages.ij.WindowManager.getImage('S').getCanvas();"
	+ "var l = new java.awt.event.AWTEventListener({ eventDispatched: function (ev) { if (ev.getSource() === c) n.incrementAndGet(); } });"
	+ "java.awt.Toolkit.getDefaultToolkit().addAWTEventListener(l, java.awt.AWTEvent.PAINT_EVENT_MASK);"
	+ "Packages.ij.IJ.setProperty('ijmtest12.l', l); Packages.ij.IJ.setProperty('ijmtest12.n', n); '';";
Px = "function px(x, y) { var c = Packages.ij.WindowManager.getImage('S').getCanvas();"
	+ " var bi = new java.awt.image.BufferedImage(c.getWidth(), c.getHeight(), java.awt.image.BufferedImage.TYPE_INT_RGB);"
	+ " var g = bi.getGraphics(); c.paint(g); g.dispose(); return (bi.getRGB(x, y) & 0xffffff) == 0 ? 'not drawn' : 'drawn'; }";
// the operator's drag: mouse events handed to the canvas on the event thread, as in 06
Drag = "var E = java.awt.event.MouseEvent, c = Packages.ij.WindowManager.getImage('S').getCanvas();"
	+ "function post(id, x, y, mods) { java.awt.EventQueue.invokeAndWait(new java.lang.Runnable({ run: function () {"
	+ " c.dispatchEvent(new E(c, id, java.lang.System.currentTimeMillis(), mods, x, y, 1, false, E.BUTTON1)); } })); java.lang.Thread.sleep(60); }"
	+ "post(E.MOUSE_PRESSED, 60, 100, 1024); java.lang.Thread.sleep(200);"
	+ "for (var i = 1; i <= 3; i++) post(E.MOUSE_DRAGGED, 60 + 10 * i, 100 + 10 * i, 1024);"
	+ "post(E.MOUSE_RELEASED, 90, 130, 0); java.lang.Thread.sleep(400); '';";
oldTool = toolID;
setTool("rectangle");
setBatchMode(true);
newImage("S", "8-bit black", 200, 150, 1);
setBatchMode("show");
wait(700);
q = eval("script", Listen);
// with no overlay: makeRectangle repaints nothing; a repaint then draws the selection
makeRectangle(100, 60, 40, 30);
r = Seen(100, 75);
Same(r, "not repainted, drawn");
updateDisplay();
r = Seen(100, 75);
Same(r, "repainted, drawn");
// what is drawn on the image does appear: an overlay element, Overlay.show, painted pixels
run("Select None");
makeRectangle(10, 10, 30, 30);
Overlay.addSelection("red", 1);
run("Select None");
r = Seen(10, 25);
Same(r, "repainted, drawn");
Overlay.hide;
wait(300);
q = eval("script", "'' + Packages.ij.IJ.getProperty('ijmtest12.n').getAndSet(0);");
Overlay.show;
r = Seen(10, 25);
Same(r, "repainted, drawn");
setColor(255);
fillRect(150, 100, 10, 10);
r = Seen(155, 105);
Same(r, "repainted, drawn");
// with an overlay, a rectangle of the default colour is skipped by every paint
makeRectangle(100, 60, 40, 30);
r = Seen(100, 75);
Same(r, "not repainted, not drawn");
updateDisplay();
r = Seen(100, 75);
Same(r, "repainted, not drawn");
// an oval in the same place is drawn: makeOval repaints, and only a rectangle is skipped
run("Select None");
wait(300);
q = eval("script", "'' + Packages.ij.IJ.getProperty('ijmtest12.n').getAndSet(0);");
makeOval(100, 60, 40, 30);
r = Seen(100, 75);
Same(r, "repainted, drawn");
// a rectangle the operator drags is skipped too
run("Select None");
q = eval("script", Drag);
t = selectionType();
Same(t, 0);
r = Seen(60, 115);
Same(r, "repainted, not drawn");
// a colour of its own draws it, and so does leaving batch mode
Roi.setStrokeColor("cyan");
r = Seen(60, 115);
Same(r, "repainted, drawn");
makeRectangle(100, 60, 40, 30);
setBatchMode("exit and display");
r = Seen(100, 75);
Same(r, "repainted, drawn");
// the control: out of batch mode, makeRectangle on the same image repaints and is drawn
makeRectangle(20, 100, 30, 30);
r = Seen(20, 115);
Same(r, "repainted, drawn");
q = eval("script", "java.awt.Toolkit.getDefaultToolkit().removeAWTEventListener(Packages.ij.IJ.getProperty('ijmtest12.l')); '';");
setTool(oldTool);
// after a moment: were paints handed to the canvas since the last look, and is x,y drawn
function Seen(x, y) {
	wait(400);
	n = eval("script", "'' + Packages.ij.IJ.getProperty('ijmtest12.n').getAndSet(0);");
	p = eval("script", Px + " px(" + x + ", " + y + ");");
	s = "repainted, ";
	if (n == "0") s = "not repainted, ";
	return s + p;
}

//// setbatchmode-show-and-setbatchmode-hide-are-a-pair [windows]
OnScreen = "var i = Packages.ij.WindowManager.getImage('P'); (i != null && i.getWindow() != null && i.getWindow().isShowing()) ? 'on screen' : 'hidden';";
setBatchMode(true);
newImage("P", "8-bit black", 40, 40, 1);
setPixel(1, 1, 5);
newImage("Q", "8-bit black", 40, 40, 1);
s = eval("script", OnScreen);
Same(s, "hidden");
// show: the active image comes on screen, batch mode stays on, the other hidden image stays
selectImage("P");
setBatchMode("show");
s = eval("script", OnScreen);
Same(s, "on screen");
b = is("Batch Mode");
Same(b, 1);
ok = isOpen("Q");
Same(ok, 1);
OnQ = replace(OnScreen, "'P'", "'Q'");
s = eval("script", OnQ);
Same(s, "hidden");
// hide: off the screen, and still found by name, pixels and all
selectImage("P");
setBatchMode("hide");
s = eval("script", OnScreen);
Same(s, "hidden");
selectImage("Q");
selectImage("P");
v = getPixel(1, 1);
Same(v, 5);
// and on screen again
setBatchMode("show");
s = eval("script", OnScreen);
Same(s, "on screen");

//// setbatchmode-hide-on-an-image-already-hidden-only-selects-it
setBatchMode(true);
newImage("H1", "8-bit black", 8, 8, 1);
setPixel(1, 1, 7);
id = getImageID();
newImage("H2", "8-bit black", 8, 8, 1);
selectImage(id);
setBatchMode("hide");
b = is("Batch Mode");
Same(b, 1);
n = nImages;
Same(n, 2);
i = getImageID();
same = i == id;
Same(same, 1);
v = getPixel(1, 1);
Same(v, 7);
// listed once: one close takes it off the list
close();
n = nImages;
Same(n, 1);
ok = isOpen(id);
Same(ok, 0);

//// close-title-reselects-the-image-that-was-current-by-id-even-one-already-closed [windows]
// route 1: a window on screen, selected inside batch mode, then closed by title
Route1 = "newImage('V', '8-bit black', 40, 40, 1); setBatchMode(true); newImage('H', '8-bit black', 40, 40, 1); selectImage('V'); close('V');";
// route 2: put on screen by "show", selected, then closed
Route2 = "setBatchMode(true); newImage('V', '8-bit black', 40, 40, 1); setBatchMode('show'); newImage('H', '8-bit black', 40, 40, 1); selectImage('V'); close();";
// a later close that leaves nothing open: the error as a dialog, and the macro ends there, with no error
Watch("Macro Error", "");
Runs(Route1 + " Mark(1); close('H'); Mark(2);");
m = Marks();
Same(m, "1");
w = Watched();
ok = startsWith(w, "Macro Error: Image -") && endsWith(w, " not found or no images are open. (modal); ");
Same(ok, 1);
Watch("Macro Error", "");
Runs(Route2 + " Mark(1); close('*'); Mark(2);");
m = Marks();
Same(m, "1");
w = Watched();
ok = startsWith(w, "Macro Error: Image -");
Same(ok, 1);
// with an image left open, no dialog: the closed image silently becomes the current one, open by its ID
Watch("Macro Error", "");
Runs("newImage('V', '8-bit black', 40, 40, 1); v = getImageID(); setBatchMode(true); newImage('H', '8-bit black', 40, 40, 1); newImage('K', '8-bit black', 40, 40, 1); selectImage('V'); close('V'); close('H'); t = getTitle(); Mark(t); o = isOpen('V'); Mark(o); o = isOpen(v); Mark(o);");
m = Marks();
Same(m, "V01");
w = Watched();
Same(w, "");
// selecting a live image afterwards does not cure it: once that one is closed, the closed window is current again
Watch("Macro Error", "");
Runs("newImage('V', '8-bit black', 40, 40, 1); setBatchMode(true); newImage('H', '8-bit black', 40, 40, 1); newImage('K', '8-bit black', 40, 40, 1); selectImage('V'); close('V'); selectImage('H'); close(); Mark(1); close('K'); Mark(2);");
m = Marks();
Same(m, "1");
w = Watched();
ok = startsWith(w, "Macro Error: Image -");
Same(ok, 1);
// the cure, either route: list it again before closing it
Watch("Macro Error", "");
Runs("newImage('V', '8-bit black', 40, 40, 1); setBatchMode(true); newImage('H', '8-bit black', 40, 40, 1); selectImage('V'); setBatchMode('hide'); close(); close('H'); Mark(1);");
m = Marks();
Same(m, "1");
Runs("setBatchMode(true); newImage('V', '8-bit black', 40, 40, 1); setBatchMode('show'); newImage('H', '8-bit black', 40, 40, 1); selectImage('V'); setBatchMode('hide'); close(); close('*'); Mark(1);");
m = Marks();
Same(m, "1");
w = Watched();
Same(w, "");
// on a thread of a script's own, whose name does not end in Macro$, the macro runs on past the dialog
Watch("Macro Error", "");
q = call("java.lang.System.setProperty", "ijmtest.mark", "");
q = call("java.lang.System.setProperty", "ijmtest12.worker", "if (1) {}\n" + Route1 + " Mark(1); close('H'); Mark(2);\n"
	+ "function Mark(s) { t_m = call('java.lang.System.getProperty', 'ijmtest.mark'); t_q = call('java.lang.System.setProperty', 'ijmtest.mark', t_m + s); }\n");
q = eval("script", "var I = Packages.ij.macro.Interpreter, S = java.lang.System, fs = [], kept = [];"
	+ " ['instance', 'batchMode', 'imageTable', 'imageActivations'].forEach(function (n) { var f = I.class.getDeclaredField(n); f.setAccessible(true); fs.push(f); kept.push(f.get(null)); });"
	+ " var t = new java.lang.Thread(new java.lang.Runnable({ run: function () { new I().run('' + S.getProperty('ijmtest12.worker'), ''); } }), 'ijmtest 12 worker');"
	+ " t.start(); t.join(); for (var k = 0; k < fs.length; k++) fs[k].set(null, kept[k]); '';");
m = Marks();
Same(m, "12");
w = Watched();
ok = startsWith(w, "Macro Error: Image -");
Same(ok, 1);

//// getimageid-after-a-command-that-makes-an-image-may-still-name-the-source
// in batch mode each thread has its own current image: one shown from another thread leaves the macro's where it was
setBatchMode(true);
newImage("source", "8-bit black", 20, 20, 1);
src = getImageID();
q = eval("script", "var t = new java.lang.Thread(new java.lang.Runnable({ run: function () {"
	+ " new Packages.ij.ImagePlus('made', new Packages.ij.process.ByteProcessor(10, 10)).show(); } })); t.start(); t.join(); '';");
n = nImages;
Same(n, 2);
id = getImageID();
same = id == src;
Same(same, 1);
// the fix: the new image is the last one
selectImage(n);
t = getTitle();
Same(t, "made");
// the control: shown on the macro's own thread, it is current
q = eval("script", "new Packages.ij.ImagePlus('here', new Packages.ij.process.ByteProcessor(10, 10)).show(); '';");
t = getTitle();
Same(t, "here");
// a command that does it: an ImageJ2 command, whose output is shown only with the ImageJ window on screen
gui = eval("script", "var ij = Packages.ij.IJ.getInstance(); '' + (ij != null && ij.isVisible());");
if (gui == "true") {
	newImage("v src", "32-bit ramp", 64, 64, 1);
	src = getImageID();
	run("Frangi Vesselness", "input=[v src] dogauss=false spacingstring=[1, 1] scalestring=[2]");
	n = nImages;
	Same(n, 5);
	id = getImageID();
	same = id == src;
	Same(same, 1);
	selectImage(n);
	t = getTitle();
	Same(t, "result");
}

//// interpreter-removebatchmodeimage-keeps-one-hidden-image-out-of-an-exit-and-display
// the [TESTED] part: the image comes off the hidden list and goes back, untouched
Off = "var imp = Packages.ij.WindowManager.getImage('Held'); Packages.ij.macro.Interpreter.removeBatchModeImage(imp); Packages.ij.IJ.setProperty('ijmtest12.held', imp); '';";
On = "Packages.ij.macro.Interpreter.addBatchModeImage(Packages.ij.IJ.getProperty('ijmtest12.held')); Packages.ij.IJ.setProperty('ijmtest12.held', null); '';";
// while off the list it is not found by name (in a child, which builds its own)
Fails('setBatchMode(true); newImage("Held", "8-bit black", 8, 8, 1); newImage("Other", "8-bit black", 8, 8, 1); q = eval("script", "' + Off + '"); selectImage("Other"); Mark(1); selectImage("Held");', "not found");
m = Marks();
Same(m, "1");
setBatchMode(true);
newImage("Held", "8-bit black", 8, 8, 1);
setPixel(2, 2, 9);
id = getImageID();
newImage("Other", "8-bit black", 8, 8, 1);
q = eval("script", Off);
ok = isOpen("Held");
Same(ok, 0);
n = nImages;
Same(n, 1);
// back on: batch mode first, from the macro; same ID, same pixels
setBatchMode(true);
q = eval("script", On);
ok = isOpen("Held");
Same(ok, 1);
selectImage("Held");
i = getImageID();
same = i == id;
Same(same, 1);
v = getPixel(2, 2);
Same(v, 9);
// with an ImageJ instance, an exit while it is off shows the rest and not it; it then has no
// window and no ID, its pixels kept, and once put back the next exit shows it
inst = eval("script", "'' + (Packages.ij.IJ.getInstance() != null);");
if (inst == "true") {
	Where = "function on(i) { return (i != null && i.getWindow() != null && i.getWindow().isShowing()) ? 'on screen' : 'no window'; }"
		+ " var o = Packages.ij.WindowManager.getImage('Other'), b = Packages.ij.WindowManager.getImage(" + id + "), h = Packages.ij.IJ.getProperty('ijmtest12.held');"
		+ " if (h == null) h = b; 'Other ' + on(o) + ', Held ' + on(h) + ', by ID ' + (b == null ? 'none' : 'found') + ', pixel ' + h.getProcessor().getPixel(2, 2);";
	selectImage("Other");
	q = eval("script", Off);
	setBatchMode("exit and display");
	s = eval("script", Where);
	Same(s, "Other on screen, Held no window, by ID none, pixel 9");
	ok = isOpen("Held");
	Same(ok, 0);
	setBatchMode(true);
	q = eval("script", On);
	setBatchMode("exit and display");
	s = eval("script", Where);
	Same(s, "Other on screen, Held on screen, by ID found, pixel 9");
}

//// a-hidden-image-is-found-by-its-id-from-any-thread-while-batch-mode-is-on
setBatchMode(true);
newImage("Far", "8-bit black", 8, 8, 1);
setPixel(3, 3, 77);
id = getImageID();
newImage("Near", "8-bit black", 8, 8, 1);
v = OffThread(id);
Same(v, "77");
// and the event thread, with the ImageJ window on screen too
v = OnEdt(id);
Same(v, "77");
// once batch mode ends, the ID finds nothing
setBatchMode(false);
v = OffThread(id);
Same(v, "none");
v = OnEdt(id);
Same(v, "none");
// a new thread reads the pixel of the image with this ID
function OffThread(id) {
	s = eval("script", "var out = ['none']; var t = new Packages.java.lang.Thread(new Packages.java.lang.Runnable({ run: function () {"
		+ " var imp = Packages.ij.WindowManager.getImage(" + id + "); if (imp != null) out[0] = '' + imp.getProcessor().getPixel(3, 3); } }));"
		+ " t.start(); t.join(); out[0];");
	return s;
}
// the same, on the event thread
function OnEdt(id) {
	s = eval("script", "var out = ['none']; Packages.java.awt.EventQueue.invokeAndWait(new Packages.java.lang.Runnable({ run: function () {"
		+ " var imp = Packages.ij.WindowManager.getImage(" + id + "); if (imp != null) out[0] = '' + imp.getProcessor().getPixel(3, 3); } }));"
		+ " out[0];");
	return s;
}

//// run-add-selection-works-inside-batch-mode
setBatchMode(true);
p = getDirectory("temp") + "ijmtest 12 add selection.tif";
newImage("sel", "8-bit black", 100, 100, 1);
makeRectangle(80, 40, 10, 10);
run("Set...", "value=255");
// one entry of each selection type, 0 to 10
fx = newArray(40, 50, 60, 45);
fy = newArray(40, 35, 50, 60);
lx = newArray(5, 15, 25);
ly = newArray(90, 85, 95);
makeRectangle(5, 5, 20, 10);              run("Add Selection...");
makeOval(30, 5, 20, 10);                  run("Add Selection...");
makePolygon(5, 40, 25, 40, 15, 60);       run("Add Selection...");
makeSelection("freehand", fx, fy);        run("Add Selection...");
doWand(82, 42);                           run("Add Selection...");
makeLine(70, 40, 90, 60);                 run("Add Selection...");
makeLine(5, 80, 20, 90, 35, 80);          run("Add Selection...");
makeSelection("freeline", fx, fy);        run("Add Selection...");
makeSelection("angle", lx, ly);           run("Add Selection...");
makeRectangle(55, 5, 10, 10);
setKeyDown("shift");  makeOval(55, 20, 10, 10);  setKeyDown("none");
run("Add Selection...");
makePoint(80, 80);                        run("Add Selection...");
// in memory, and after a TIFF round-trip: every entry, of its own type
t = Types();
Same(t, "0 1 2 3 4 5 6 7 8 9 10 ");
saveAs("Tiff", p);
close();
open(p);
q = File.delete(p);
t = Types();
Same(t, "0 1 2 3 4 5 6 7 8 9 10 ");
function Types() {
	types = "";
	for (k = 0; k < Overlay.size; k++) {
		Overlay.activateSelection(k);
		types = types + selectionType() + " ";
	}
	return types;
}

//// a-crop-loop-saved-inside-batch-mode-writes-the-same-files-many-times-faster [windows]
p = getDirectory("temp") + "ijmtest 12 crop ";
q = call("java.lang.System.setProperty", "ijmtest12.crop", p);
setBatchMode(false);
newImage("src", "16-bit ramp", 160, 60, 2, 1, 1);
Stack.setChannel(2);
run("Invert", "slice");
// ms a loop, inside batch mode and then out of it; inside, ten loops a timing, as one takes about 10 ms
setBatchMode(true);
tIn = Best(10, "in ");
setBatchMode(false);
tOut = Best(1, "out ");
// every pair byte-identical; a control: two different crops are not
s = eval("script", "var F = Packages.java.nio.file.Files, P = Packages.java.nio.file.Paths, A = Packages.java.util.Arrays;"
	+ " var p = '' + Packages.java.lang.System.getProperty('ijmtest12.crop'); var n = 0;"
	+ " function b(x) { return F.readAllBytes(P.get(p + x + '.tif')); }"
	+ " for (var k = 0; k < 12; k++) if (A.equals(b('out ' + k), b('in ' + k))) n++;"
	+ " n + ' ' + (A.equals(b('out 0'), b('out 2')) ? 1 : 0);");
Same(s, "12 0");
// the ratio is machine- and crop-specific (these crops give over 100x): the check holds the bottom of the range
fast = tOut >= 20 * tIn;
Same(fast, 1);
for (k = 0; k < 12; k++) {
	q = File.delete(p + "out " + k + ".tif");
	q = File.delete(p + "in " + k + ".tif");
}
// the best of three timings of n loops, per loop
function Best(n, tag) {
	best = 1e9;
	for (r = 0; r < 3; r++) {
		t0 = getTime();
		for (i = 0; i < n; i++) Loop(tag);
		best = minOf(best, (getTime() - t0) / n);
	}
	return best;
}
// select, Add Selection, Duplicate, save, close: twelve crops, rectangles and ovals
function Loop(tag) {
	selectImage("src");
	Overlay.remove;
	for (c = 0; c < 12; c++) {
		selectImage("src");
		if (c % 2 == 0) makeRectangle(5 + 12 * c, 10, 20, 30);
		else makeOval(5 + 12 * c, 10, 20, 30);
		run("Add Selection...");
		run("Duplicate...", "title=crop duplicate");
		saveAs("Tiff", p + tag + c + ".tif");
		close();
	}
}
