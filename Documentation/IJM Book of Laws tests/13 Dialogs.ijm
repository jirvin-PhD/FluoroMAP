// IJM Book of Laws tests: Dialogs. One check per [TESTED] entry, named by the slug
// of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// Where the entry is not about what the operator sees, ij.Macro.setOptions
// before Dialog.create puts the dialog in macro mode: it is built in full and
// never shown, and a script reads it from Window.getWindows() by its title.
// Where it is, the dialog is shown and Watch presses its OK.
//
// Panels: the image panels of the newest dialog titled ijmtest.want, each
// painted offscreen at its own size and sampled at the points in ijmtest.at.

//// dialog-getnumber-reads-the-numeric-fields-in-the-order-they-were-added-sliders-included
// With an ImageJ instance each dialog is shown and Watch presses OK; without one, options set
// before Dialog.create answer it: every field its default, the box ticked by its key.
// Pass 0: numbers, a slider, choices and a box. Pass 1: a number and a choice added near the
// top. Pass 2: Third moved above Second. Pass 3: pass 0 without its box. All are read by the
// same getters.
inst = eval("script", "'' + (Packages.ij.IJ.getInstance() != null);");
Want = newArray("1 2 3 green square 1", "1 9 2 large green 1", "1 3 2 green square 1", "1 2 3 green square");
for (pass = 0; pass < 4; pass++) {
	if (inst != "true") q = call("ij.Macro.setOptions", "tick");
	Dialog.create("ijmtest 13 order");
	if (pass == 1) Dialog.addChoice("Size", newArray("small", "large"), "large");
	Dialog.addNumber("First", 1);
	if (pass == 1) Dialog.addNumber("Added", 9);
	Dialog.addChoice("Colour", newArray("red", "green"), "green");
	if (pass != 3) Dialog.addCheckbox("Tick", true);
	if (pass == 2) Dialog.addNumber("Third", 3);
	Dialog.addSlider("Second", 0, 10, 2);
	if (pass != 2) Dialog.addNumber("Third", 3);
	Dialog.addChoice("Shape", newArray("disc", "square"), "square");
	if (inst == "true") Watch("ijmtest 13 order", "OK");
	Dialog.show();
	if (inst == "true") {
		w = Watched();
		ok = startsWith(w, "ijmtest 13 order: ") && endsWith(w, " (modal); ");
		Same(ok, 1);
	}
	a = Dialog.getNumber();
	b = Dialog.getNumber();
	c = Dialog.getNumber();
	s1 = Dialog.getChoice();
	s2 = Dialog.getChoice();
	got = "" + a + " " + b + " " + c + " " + s1 + " " + s2;
	if (pass != 3) {
		t = Dialog.getCheckbox();
		got = got + " " + t;
	}
	Same(got, Want[pass]);
}

//// dialog-create-is-modal-and-dialog-createnonblocking-is-not-both-hold-the-macro-at-dialog-show [windows]
Watch("ijmtest 13 hold", "OK");
Dialog.create("ijmtest 13 hold modal");
Dialog.addMessage("one");
Dialog.show();
Dialog.createNonBlocking("ijmtest 13 hold modeless");
Dialog.addMessage("two");
Dialog.show();
w = Watched();
Same(w, "ijmtest 13 hold modal: one (modal); ijmtest 13 hold modeless: two; ");
// A child marks before and after Dialog.show(), an image window behind it. Answer starts a thread
// that finds the dialog, notes the marks as it opens and 500 ms on, and whether the image
// window is blocked by a modal dialog, then presses OK
newImage("ijmtest 13 behind", "8-bit ramp", 100, 80, 3);
id = getImageID();
Answer = "var S = java.lang.System; S.setProperty('ijmtest13.seen', 'no dialog');"
	+ "var t = new java.lang.Thread(new java.lang.Runnable({ run: function () { var d = null;"
	+ " for (var k = 0; k < 400 && d == null; k++) { var ws = java.awt.Window.getWindows();"
	+ "  for (var j = 0; j < ws.length; j++) if (ws[j] instanceof java.awt.Dialog && ws[j].isShowing() && ('' + ws[j].getTitle()) == 'ijmtest 13 held') d = ws[j];"
	+ "  if (d == null) java.lang.Thread.sleep(25); }"
	+ " if (d == null) return;"
	+ " var at = '' + S.getProperty('ijmtest.mark'); java.lang.Thread.sleep(500); var blocked = 'unknown';"
	+ " try { var mb = java.lang.Class.forName('java.awt.Window').getDeclaredMethod('isModalBlocked'); mb.setAccessible(true);"
	+ "  blocked = '' + mb.invoke(Packages.ij.WindowManager.getImage(" + id + ").getWindow()); } catch (e) { blocked = 'unreadable'; }"
	+ " S.setProperty('ijmtest13.seen', 'open ' + at + ', 500 ms on ' + S.getProperty('ijmtest.mark') + ', image blocked ' + blocked);"
	+ " var b = d.getButtons()[0]; java.awt.EventQueue.invokeLater(new java.lang.Runnable({ run: function () {"
	+ "  b.dispatchEvent(new java.awt.event.ActionEvent(b, java.awt.event.ActionEvent.ACTION_PERFORMED, 'OK')); } })); } }));"
	+ "t.start(); '';";
Kind = newArray("create", "createNonBlocking");
Blocked = newArray("true", "false");
for (i = 0; i < 2; i++) {
	q = eval("script", Answer);
	Runs("Mark(1); Dialog." + Kind[i] + "('ijmtest 13 held'); Dialog.addMessage('x'); Dialog.show(); Mark(2);");
	m = Marks();
	Same(m, "12");
	s = call("java.lang.System.getProperty", "ijmtest13.seen");
	Same(s, "open 1, 500 ms on 1, image blocked " + Blocked[i]);
}

//// dialog-text-is-drawn-in-a-proportional-font [display]
// Fonts packs the dialog unshown and reads each message label: its font, its colour, and the
// widths its metrics give each of Strs
Strs = newArray("iiii", "WWWW", " ", "Threshold:", "Mean grey value", "0123456789", "fff");
joined = String.join(Strs, "|");
q = call("java.lang.System.setProperty", "ijmtest13.strs", joined);
Fonts = "var A = java.awt, d = null, ws = A.Window.getWindows(), strs = ('' + java.lang.System.getProperty('ijmtest13.strs')).split('|');"
	+ "for (var i = 0; i < ws.length; i++) if (ws[i] instanceof A.Dialog && ('' + ws[i].getTitle()) == 'ijmtest 13 font') d = ws[i];"
	+ "function find(c, out) { if (c instanceof A.Label) out.push(c);"
	+ " if (c instanceof A.Container) { var k = c.getComponents(); for (var i = 0; i < k.length; i++) find(k[i], out); } }"
	+ "d.pack(); var ls = [], o = []; find(d, ls);"
	+ "for (var i = 0; i < ls.length; i++) { var f = ls[i].getFont(), m = ls[i].getFontMetrics(f);"
	+ " var s = f.getName() + '|' + f.getSize() + '|' + (ls[i].getForeground().getRGB() & 0xffffff);"
	+ " for (var j = 0; j < strs.length; j++) s += '|' + m.stringWidth(strs[j]); o.push(s); }"
	+ "o.join(';');";
gs = eval("script", "'' + Packages.ij.Prefs.getGuiScale();");
gs = parseFloat(gs);
q = call("ij.Macro.setOptions", "x");
Dialog.create("ijmtest 13 font");
Dialog.addMessage("iiii WWWW");
Dialog.addMessage("sized", 20, "red");
f = eval("script", Fonts);
Dialog.show();
labels = split(f, ";");
plain = split(labels[0], "|");
// a plain message is in the dialog's font, Dialog 12 times the GUI scale; four narrow letters
// against four wide ones in it, and a space 3 px
s = "" + plain[0] + " " + plain[1];
size = round(12 * gs);
Same(s, "Dialog " + size);
ok = parseInt(plain[4]) > 2 * parseInt(plain[3]);
Same(ok, 1);
Same(plain[5], 3);
// a size and a colour passed to addMessage set that message's font: SansSerif at that size
sized = split(labels[1], "|");
s = "" + sized[0] + " " + sized[1] + " " + sized[2];
size = round(20 * gs);
Same(s, "SansSerif " + size + " 16711680");
// getStringWidth needs an open image. On a fresh one, SansSerif at the label's size gives the
// label's widths, except past the end of a final f, where it measures to the ink
Fails("w = getStringWidth('iiii');", "There are no images open");
newImage("ijmtest 13 font", "8-bit black", 10, 10, 1);
setFont("SansSerif", parseInt(plain[1]));
for (j = 0; j < 6; j++) {
	w = getStringWidth(Strs[j]);
	Same(w, plain[3 + j]);
}
w = getStringWidth("fff");
ok = w > parseInt(plain[9]);
Same(ok, 1);
// once a font of 14 or more has been set on that image, it measures antialiased, and differs
setFont("SansSerif", 20);
w = getStringWidth("x");
setFont("SansSerif", parseInt(plain[1]));
w = getStringWidth("WWWW");
ok = w != parseInt(plain[4]);
Same(ok, 1);

//// dialog-getnumber-returns-an-untouched-field-s-default-not-what-it-displays [windows]
// Fields: the text fields of the newest dialog of that title, as f[0], f[1], ...
Fields = "var f = [], d = null, ws = java.awt.Window.getWindows();"
	+ "for (var i = 0; i < ws.length; i++) if (ws[i] instanceof java.awt.Dialog && ('' + ws[i].getTitle()) == 'ijmtest 13 numbers') d = ws[i];"
	+ "function find(c) { if (c instanceof java.awt.TextField) f.push(c);"
	+ " if (c instanceof java.awt.Container) { var k = c.getComponents(); for (var i = 0; i < k.length; i++) find(k[i]); } } find(d);";
Dialog.create("ijmtest 13 numbers");
Dialog.addNumber("a", 5.5);
Dialog.addNumber("b", 5.5, 0, 8, "");
Dialog.addSlider("c", 0, 10, 4.5);
Dialog.addNumber("d", 5);
Dialog.addNumber("e", 5.00);
Dialog.addNumber("f", 5);
// the operator types 7.25 into f, and presses OK on the dialog as shown
q = eval("script", Fields + "f[5].setText('7.25'); '';");
Watch("ijmtest 13 numbers", "OK");
Dialog.show();
w = Watched();
Same(w, "ijmtest 13 numbers: a b c d e f (modal); ");
a = Dialog.getNumber();
b = Dialog.getNumber();
c = Dialog.getNumber();
d = Dialog.getNumber();
e = Dialog.getNumber();
f = Dialog.getNumber();
shown = eval("script", Fields + "var s = []; for (var i = 0; i < f.length; i++) s.push('' + f[i].getText()); s.join('|');");
Same(shown, "5.500|6|5|5|5|7.25");
Same(a, 5.5);
Same(b, 5.5);
Same(c, 4.5);
Same(d, 5);
Same(e, 5);
Same(f, 7.25);

//// a-run-option-whose-text-is-what-a-numeric-field-displays-gets-the-field-s-unrounded-default-outside-headless
// Gaussian Blur's remembered sigma set to 2.123456789, so its field shows 2.12; put back to 2.0 at the end
function Remember(v) {
	was = eval("script", "var f = new Packages.ij.plugin.filter.GaussianBlur().getClass().getDeclaredField('sigmaS');"
		+ " f.setAccessible(true); f.setDouble(null, " + v + "); '' + f.getDouble(null);");
	return was;
}
function Blur(src, text) {
	selectImage(src);
	run("Duplicate...", "title=blur");
	run("Gaussian Blur...", "sigma=" + text);
	return getImageID();
}
function Differ(a, b) {
	imageCalculator("Difference create 32-bit", a, b);
	getRawStatistics(n, mean, lo, hi);
	close();
	return hi;
}
// as text: "" + a number keeps four decimals
q = Remember("2.123456789");
newImage("impulse", "32-bit black", 41, 41, 1);
setPixel(20, 20, 1000);
src = getImageID();
shown = Blur(src, "2.12");
exact = Blur(src, "2.123456789");
written = Blur(src, "2.120");
long = Blur(src, "2.1200000000000001");
q = Remember("2.0");
headless = eval("script", "'' + java.awt.GraphicsEnvironment.isHeadless();");
// the control: the blur can tell 2.12 from 2.123456789
d = Differ(exact, written);
apart = d > 0;
Same(apart, 1);
d = Differ(written, long);
Same(d, 0);
d1 = Differ(shown, exact);
d2 = Differ(shown, written);
if (headless == "true") {
	// headless every value is parsed: sigma=2.12 is 2.12
	Same(d2, 0);
	same = d1 > 0;
	Same(same, 1);
} else {
	// ij.gui.GenericDialog: the text the field shows gives the remembered value
	Same(d1, 0);
	same = d2 > 0;
	Same(same, 1);
	// the rule itself, on a dialog built in script with its options set as run() sets them
	r = eval("script", "(function() { try {"
		+ " var t = java.lang.Thread.currentThread(), out = '';"
		+ " var texts = ['2.12', '2.120', '2.123456789'];"
		+ " for (var i = 0; i < texts.length; i++) {"
		+ "  Packages.ij.Macro.setOptions(t, 'value=' + texts[i] + ' ');"
		+ "  var gd = new Packages.ij.gui.GenericDialog('ijmtest 13'); gd.addNumericField('Value:', 2.123456789, 2);"
		+ "  gd.showDialog(); out = out + gd.getNextNumber() + ' ';"
		+ " }"
		+ " Packages.ij.Macro.setOptions(t, null); return out;"
		+ " } catch (e) { return 'ERROR|' + e; } })();");
	Same(r, "2.123456789 2.12 2.123456789 ");
}

//// dialog-addslider-clamps-an-out-of-range-default-and-returns-the-clamped-value
// shown and answered by Watch with an ImageJ instance, answered by options without one;
// headless, the dialog is Fiji's headless stand-in, which clamps nothing
inst = eval("script", "'' + (Packages.ij.IJ.getInstance() != null);");
headless = eval("script", "'' + java.awt.GraphicsEnvironment.isHeadless();");
if (inst != "true") q = call("ij.Macro.setOptions", "x");
Dialog.create("ijmtest 13 clamp");
Dialog.addSlider("In range", 0, 10, 7);
Dialog.addSlider("Above", 0, 10, 25);
Dialog.addSlider("Below", 5, 10, 1);
Dialog.addNumber("Number", 25);
if (inst == "true") Watch("ijmtest 13 clamp", "OK");
Dialog.show();
if (inst == "true") {
	w = Watched();
	Same(w, "ijmtest 13 clamp: In range Above Below Number (modal); ");
}
a = Dialog.getNumber();
b = Dialog.getNumber();
c = Dialog.getNumber();
d = Dialog.getNumber();
Same(a, 7);
if (headless == "true") {
	Same(b, 25);
	Same(c, 1);
} else {
	Same(b, 10);
	Same(c, 5);
}
// the control: a number field keeps the 25 the slider gave up
Same(d, 25);

//// dialog-addimage-s-takes-a-file-path-never-an-open-image [display]
Panels = "var S = Packages.java.lang.System, A = Packages.java.awt, d = null, ws = A.Window.getWindows();"
	+ "for (var i = 0; i < ws.length; i++) if (ws[i] instanceof A.Dialog && ('' + ws[i].getTitle()) == ('' + S.getProperty('ijmtest.want'))) d = ws[i];"
	+ "function panels(c, out) { if (c instanceof Packages.ij.gui.ImagePanel) out.push(c);"
	+ " if (c instanceof A.Container) { var k = c.getComponents(); for (var i = 0; i < k.length; i++) panels(k[i], out); } }"
	+ "var ps = [], at = '' + S.getProperty('ijmtest.at', ''), pts = at == '' ? [] : at.split(' '), out = []; if (d != null) panels(d, ps);"
	+ "for (var i = 0; i < ps.length; i++) { var z = ps[i].getPreferredSize(), bi = new A.image.BufferedImage(z.width, z.height, 1), g = bi.createGraphics();"
	+ " ps[i].paint(g); g.dispose(); var s = z.width + 'x' + z.height;"
	+ " for (var j = 0; j < pts.length; j++) { var xy = pts[j].split(','), v = bi.getRGB(parseInt(xy[0]), parseInt(xy[1]));"
	+ "  s += ' ' + ((v >> 16) & 255) + ',' + ((v >> 8) & 255) + ',' + (v & 255); } out.push(s); }"
	+ "out.length + (out.length > 0 ? ': ' + out.join(' | ') : '');";
dir = getDirectory("temp");
path = dir + "ijmtest 13 picture.png";
newImage("ijmtest 13 picture", "8-bit white", 40, 30, 1);
saveAs("PNG", path);
close();
newImage("ijmtest 13 open", "8-bit white", 40, 30, 1);
n0 = nImages;
q = call("java.lang.System.setProperty", "ijmtest.at", "");
q = call("ij.Macro.setOptions", "x");
Dialog.create("ijmtest 13 path");
Dialog.addImage(path);
q = call("java.lang.System.setProperty", "ijmtest.want", "ijmtest 13 path");
p = eval("script", Panels);
Same(p, "1: 40x30");
Dialog.show();
// an open image's title, and a path to nothing, add nothing and raise nothing
Watch("", "");
q = call("ij.Macro.setOptions", "x");
Dialog.create("ijmtest 13 title");
Dialog.addImage("ijmtest 13 open");
Dialog.addImage(dir + "ijmtest 13 no such file.png");
q = call("java.lang.System.setProperty", "ijmtest.want", "ijmtest 13 title");
p = eval("script", Panels);
Same(p, "0");
Dialog.show();
w = Watched();
Same(w, "");
n1 = nImages;
Same(n1, n0);
q = File.delete(path);
// An empty string opens a file chooser, the system's or Swing's as the Input/Output option says.
// Cancelled (Watch closes it), it ends the macro there with no message; a macro on a script
// host's own thread, whose name does not end in "Macro$", runs on. Dog closes any chooser still
// up 5 s after it opened, so one that Watch misses fails the check instead of hanging the run
Dog = "var S = java.lang.System; S.setProperty('ijmtest13.dog', 'on');"
	+ "var t = new java.lang.Thread(new java.lang.Runnable({ run: function () { var since = new java.util.HashMap();"
	+ " for (var k = 0; k < 480 && ('' + S.getProperty('ijmtest13.dog')) == 'on'; k++) { var ws = java.awt.Window.getWindows(), now = S.currentTimeMillis();"
	+ "  for (var j = 0; j < ws.length; j++) if (ws[j] instanceof java.awt.Dialog && ws[j].isShowing() && ('' + ws[j].getTitle()) == 'Open') {"
	+ "   if (!since.containsKey(ws[j])) since.put(ws[j], now); else if (now - since.get(ws[j]) > 5000) ws[j].dispose(); }"
	+ "  java.lang.Thread.sleep(250); } } })); t.setDaemon(true); t.start(); '';";
old = eval("script", "'' + Packages.ij.Prefs.useJFileChooser;");
q = eval("script", Dog);
p = replace(dir, "\\\\", "/") + "ijmtest 13 empty.ijm";
File.saveString("q = call('java.lang.System.setProperty', 'ijmtest13.m', 'A'); Dialog.create('ijmtest 13 empty'); Dialog.addImage(''); q = call('java.lang.System.setProperty', 'ijmtest13.m', 'AB');", p);
Swing = newArray("false", "true");
for (k = 0; k < 2; k++) {
	q = eval("script", "Packages.ij.Prefs.useJFileChooser = " + Swing[k] + "; '';");
	Watch("", "");
	Runs("Mark(1); q = call('ij.Macro.setOptions', 'x'); Dialog.create('ijmtest 13 empty'); Dialog.addImage(''); Mark(2);");
	w = Watched();
	Same(w, "Open:  (modal); ");
	m = Marks();
	Same(m, "1");
	q = call("java.lang.System.setProperty", "ijmtest13.m", "");
	Watch("", "");
	r = eval("script", "var t = new java.lang.Thread(new java.lang.Runnable({ run: function () { Packages.ij.IJ.runMacroFile('" + p + "', ''); } }));"
		+ "t.start(); t.join(30000); '' + java.lang.System.getProperty('ijmtest13.m');");
	w = Watched();
	Same(w, "Open:  (modal); ");
	Same(r, "AB");
}
q = call("java.lang.System.setProperty", "ijmtest13.dog", "off");
q = eval("script", "Packages.ij.Prefs.useJFileChooser = " + old + "; '';");
q = File.delete(p);

//// dialog-addimage-draws-one-plane-through-one-lut-and-nothing-on-top [display]
Panels = "var S = Packages.java.lang.System, A = Packages.java.awt, d = null, ws = A.Window.getWindows();"
	+ "for (var i = 0; i < ws.length; i++) if (ws[i] instanceof A.Dialog && ('' + ws[i].getTitle()) == ('' + S.getProperty('ijmtest.want'))) d = ws[i];"
	+ "function panels(c, out) { if (c instanceof Packages.ij.gui.ImagePanel) out.push(c);"
	+ " if (c instanceof A.Container) { var k = c.getComponents(); for (var i = 0; i < k.length; i++) panels(k[i], out); } }"
	+ "var ps = [], at = '' + S.getProperty('ijmtest.at', ''), pts = at == '' ? [] : at.split(' '), out = []; if (d != null) panels(d, ps);"
	+ "for (var i = 0; i < ps.length; i++) { var z = ps[i].getPreferredSize(), bi = new A.image.BufferedImage(z.width, z.height, 1), g = bi.createGraphics();"
	+ " ps[i].paint(g); g.dispose(); var s = z.width + 'x' + z.height;"
	+ " for (var j = 0; j < pts.length; j++) { var xy = pts[j].split(','), v = bi.getRGB(parseInt(xy[0]), parseInt(xy[1]));"
	+ "  s += ' ' + ((v >> 16) & 255) + ',' + ((v >> 8) & 255) + ',' + (v & 255); } out.push(s); }"
	+ "out.length + (out.length > 0 ? ': ' + out.join(' | ') : '');";
dir = getDirectory("temp");
// a 16-bit TIFF saved with a display range of 0-4000: 1000 and 3000 draw 64 and 192
newImage("ijmtest 13 16", "16-bit black", 200, 100, 1);
makeRectangle(0, 0, 100, 100);
run("Set...", "value=1000");
makeRectangle(100, 0, 100, 100);
run("Set...", "value=3000");
run("Select None");
setMinAndMax(0, 4000);
saveAs("Tiff", dir + "ijmtest 13 16.tif");
// a composite, channel 1 red 200 on the left, channel 2 green 150 on the right,
// a filled yellow overlay rectangle on the left; then the same flattened
newImage("ijmtest 13 comp", "8-bit black", 200, 100, 2, 1, 1);
if (!is("composite")) run("Make Composite", "display=Composite");
Stack.setDisplayMode("composite");
Stack.setChannel(1);
makeRectangle(0, 0, 100, 100);
run("Set...", "value=200 slice");
run("Red");
setMinAndMax(0, 255);
Stack.setChannel(2);
makeRectangle(100, 0, 100, 100);
run("Set...", "value=150 slice");
run("Green");
setMinAndMax(0, 255);
Stack.setChannel(1);
makeRectangle(20, 40, 40, 20);
Overlay.addSelection("", 0, "#FFFF00");
run("Select None");
saveAs("Tiff", dir + "ijmtest 13 comp.tif");
run("Flatten");
saveAs("PNG", dir + "ijmtest 13 flat.png");
// the control: the file opens as a composite carrying its overlay
open(dir + "ijmtest 13 comp.tif");
c = is("composite");
Same(c, 1);
n = Overlay.size;
Same(n, 1);
q = call("ij.Macro.setOptions", "x");
Dialog.create("ijmtest 13 planes");
Dialog.addImage(dir + "ijmtest 13 16.tif");
Dialog.addImage(dir + "ijmtest 13 comp.tif");
Dialog.addImage(dir + "ijmtest 13 flat.png");
q = call("java.lang.System.setProperty", "ijmtest.want", "ijmtest 13 planes");
q = call("java.lang.System.setProperty", "ijmtest.at", "10,10 150,10 40,50");
p = eval("script", Panels);
Same(p, "3: 200x100 64,64,64 192,192,192 64,64,64 | 200x100 200,0,0 0,0,0 200,0,0 | 200x100 200,0,0 0,150,0 255,255,0");
Dialog.show();
q = File.delete(dir + "ijmtest 13 16.tif");
q = File.delete(dir + "ijmtest 13 comp.tif");
q = File.delete(dir + "ijmtest 13 flat.png");

//// dialog-addimage-reads-its-file-once [display]
Panels = "var S = Packages.java.lang.System, A = Packages.java.awt, d = null, ws = A.Window.getWindows();"
	+ "for (var i = 0; i < ws.length; i++) if (ws[i] instanceof A.Dialog && ('' + ws[i].getTitle()) == ('' + S.getProperty('ijmtest.want'))) d = ws[i];"
	+ "function panels(c, out) { if (c instanceof Packages.ij.gui.ImagePanel) out.push(c);"
	+ " if (c instanceof A.Container) { var k = c.getComponents(); for (var i = 0; i < k.length; i++) panels(k[i], out); } }"
	+ "var ps = [], at = '' + S.getProperty('ijmtest.at', ''), pts = at == '' ? [] : at.split(' '), out = []; if (d != null) panels(d, ps);"
	+ "for (var i = 0; i < ps.length; i++) { var z = ps[i].getPreferredSize(), bi = new A.image.BufferedImage(z.width, z.height, 1), g = bi.createGraphics();"
	+ " ps[i].paint(g); g.dispose(); var s = z.width + 'x' + z.height;"
	+ " for (var j = 0; j < pts.length; j++) { var xy = pts[j].split(','), v = bi.getRGB(parseInt(xy[0]), parseInt(xy[1]));"
	+ "  s += ' ' + ((v >> 16) & 255) + ',' + ((v >> 8) & 255) + ',' + (v & 255); } out.push(s); }"
	+ "out.length + (out.length > 0 ? ': ' + out.join(' | ') : '');";
path = getDirectory("temp") + "ijmtest 13 once.png";
newImage("ijmtest 13 once", "8-bit black", 120, 80, 1);
makeRectangle(0, 0, 60, 80);
run("Set...", "value=60");
makeRectangle(60, 0, 60, 80);
run("Set...", "value=200");
run("Select None");
saveAs("PNG", path);
q = call("ij.Macro.setOptions", "x");
Dialog.create("ijmtest 13 once");
Dialog.addImage(path);
// the file is overwritten with other pixels, then deleted, before the dialog shows
run("Invert");
saveAs("PNG", path);
gone = File.delete(path);
Same(gone, 1);
q = call("java.lang.System.setProperty", "ijmtest.want", "ijmtest 13 once");
q = call("java.lang.System.setProperty", "ijmtest.at", "10,10 100,10");
p = eval("script", Panels);
Same(p, "1: 120x80 60,60,60 200,200,200");
Dialog.show();

//// dialog-addimage-shows-native-pixels-never-scaled-with-no-scroll [windows]
// Measure reads the dialog as it stood on screen, once OK has closed it: its
// image panel painted offscreen, its height, its OK against the usable screen
Measure = "var A = java.awt, d = null, ws = A.Window.getWindows();"
	+ "for (var i = 0; i < ws.length; i++) if (ws[i] instanceof A.Dialog && ('' + ws[i].getTitle()) == 'ijmtest 13 big') d = ws[i];"
	+ "function find(c, cls, out) { if (c instanceof cls) out.push(c);"
	+ " if (c instanceof A.Container) { var k = c.getComponents(); for (var i = 0; i < k.length; i++) find(k[i], cls, out); } }"
	+ "var p = [], sp = [], jp = []; find(d, Packages.ij.gui.ImagePanel, p); find(d, A.ScrollPane, sp); find(d, javax.swing.JScrollPane, jp);"
	+ "var z = p[0].getPreferredSize(), bi = new A.image.BufferedImage(z.width, z.height, 1), g = bi.createGraphics(); p[0].paint(g); g.dispose();"
	+ "var b = d.getButtons()[0], o = javax.swing.SwingUtilities.convertPoint(b.getParent(), b.getX(), b.getY(), d);"
	+ "var scr = A.GraphicsEnvironment.getLocalGraphicsEnvironment().getMaximumWindowBounds();"
	+ "z.width + 'x' + z.height + ' scroll ' + (sp.length + jp.length) + ' shorter than its picture ' + (d.getHeight() < z.height)"
	+ " + ' OK below the screen ' + (d.getY() + o.y + b.getHeight() > scr.y + scr.height) + ' pixels ' + (bi.getRGB(1200, 5) & 255) + ' ' + (bi.getRGB(2390, 5) & 255);";
path = getDirectory("temp") + "ijmtest 13 big.png";
setBatchMode(true);
newImage("ijmtest 13 big", "8-bit ramp", 2400, 2400, 1);
saveAs("PNG", path);
close();
setBatchMode(false);
Dialog.create("ijmtest 13 big");
Dialog.addMessage("2400 x 2400, larger than the screen");
Dialog.addImage(path);
Watch("ijmtest 13 big", "OK");
Dialog.show();
w = Watched();
Same(w, "ijmtest 13 big: 2400 x 2400, larger than the screen (modal); ");
got = eval("script", Measure);
Same(got, "2400x2400 scroll 0 shorter than its picture true OK below the screen true pixels 128 254");
q = File.delete(path);

//// dialog-addimage-is-not-a-field-and-works-in-batch-mode [display]
// Layout packs the dialog without showing it and reads its two image panels:
// their GridBag constraints, and where they sit beside each other
Layout = "var S = Packages.java.lang.System, A = Packages.java.awt, d = null, ws = A.Window.getWindows();"
	+ "for (var i = 0; i < ws.length; i++) if (ws[i] instanceof A.Dialog && ('' + ws[i].getTitle()) == 'ijmtest 13 rows') d = ws[i];"
	+ "function find(c, cls, out) { if (c instanceof cls) out.push(c);"
	+ " if (c instanceof A.Container) { var k = c.getComponents(); for (var i = 0; i < k.length; i++) find(k[i], cls, out); } }"
	+ "d.pack(); var p = [], f = []; find(d, Packages.ij.gui.ImagePanel, p); find(d, A.TextField, f);"
	+ "var L = p[0].getParent().getLayout(), c0 = L.getConstraints(p[0]), c1 = L.getConstraints(p[1]), cf = L.getConstraints(f[0]);"
	+ "d.getClass().getSimpleName() + ' panels ' + p.length + ' width ' + c0.gridwidth + ' anchor ' + c0.anchor + ' top inset ' + c0.insets.top"
	+ " + ' own row ' + (c0.gridy > cf.gridy) + ' beside ' + (p[1].getX() >= p[0].getX() + p[0].getWidth()) + ' tops ' + (p[1].getY() == p[0].getY());";
dir = getDirectory("temp");
setBatchMode(true);
newImage("ijmtest 13 a", "8-bit white", 100, 60, 1);
saveAs("PNG", dir + "ijmtest 13 a.png");
close();
newImage("ijmtest 13 b", "8-bit black", 100, 60, 1);
saveAs("PNG", dir + "ijmtest 13 b.png");
close();
n0 = nImages;
q = call("ij.Macro.setOptions", "x");
Dialog.createNonBlocking("ijmtest 13 rows");
Dialog.addNumber("Before", 3.25);
Dialog.addImage(dir + "ijmtest 13 a.png");
Dialog.addToSameRow();
Dialog.addImage(dir + "ijmtest 13 b.png");
Dialog.addNumber("After", 7.5);
n1 = nImages;
Same(n1, n0);
g = eval("script", Layout);
Same(g, "NonBlockingGenericDialog panels 2 width 2 anchor 17 top inset 5 own row true beside true tops true");
Dialog.show();
before = Dialog.getNumber();
after = Dialog.getNumber();
Same(before, 3.25);
Same(after, 7.5);
q = File.delete(dir + "ijmtest 13 a.png");
q = File.delete(dir + "ijmtest 13 b.png");

//// from-a-script-genericdialog-addimage-imageplus-takes-an-image-in-memory [display]
// a dialog built unshown with two images no file holds: a grey one made in the script, and the
// macro's composite (channel 1 red on the left, channel 2 green on the right). Each panel is
// painted offscreen, before and after the grey image's pixels change and gd.repaint()
setBatchMode(true);
newImage("ijmtest 13 comp", "8-bit black", 60, 20, 2, 1, 1);
if (!is("composite")) run("Make Composite", "display=Composite");
Stack.setDisplayMode("composite");
Stack.setChannel(1);
makeRectangle(0, 0, 30, 20);
run("Set...", "value=200 slice");
run("Red");
setMinAndMax(0, 255);
Stack.setChannel(2);
makeRectangle(30, 0, 30, 20);
run("Set...", "value=150 slice");
run("Green");
setMinAndMax(0, 255);
Stack.setChannel(1);
run("Select None");
id = getImageID();
r = eval("script", "var A = java.awt;"
	+ "function find(c, out) { if (c instanceof Packages.ij.gui.ImagePanel) out.push(c);"
	+ " if (c instanceof A.Container) { var k = c.getComponents(); for (var i = 0; i < k.length; i++) find(k[i], out); } }"
	+ "function Paint(p, x, y) { var z = p.getPreferredSize(), bi = new A.image.BufferedImage(z.width, z.height, 1), g = bi.createGraphics();"
	+ " p.paint(g); g.dispose(); var v = bi.getRGB(x, y); return z.width + 'x' + z.height + ' ' + ((v >> 16) & 255) + ',' + ((v >> 8) & 255) + ',' + (v & 255); }"
	+ "var grey = Packages.ij.IJ.createImage('ijmtest 13 memory', '8-bit black', 120, 40, 1); grey.getProcessor().setValue(60); grey.getProcessor().fill();"
	+ "var comp = Packages.ij.WindowManager.getImage(" + id + ");"
	+ "var gd = new Packages.ij.gui.GenericDialog('ijmtest 13 memory'); gd.addImage(grey); gd.addImage(comp); var ps = []; find(gd, ps);"
	+ "var before = Paint(ps[0], 5, 5); grey.getProcessor().setValue(200); grey.getProcessor().fill(); gd.repaint(); var after = Paint(ps[0], 5, 5);"
	+ "var c1 = Paint(ps[1], 5, 5) + ' ' + Paint(ps[1], 45, 5); comp.setC(2); var c2 = Paint(ps[1], 45, 5); gd.dispose();"
	+ "ps.length + ' panels | ' + before + ' then ' + after + ' | ' + c1 + ' | ' + c2;");
// the composite paints its current channel alone, through that channel's LUT
Same(r, "2 panels | 120x40 60,60,60 then 120x40 200,200,200 | 60x20 200,0,0 60x20 0,0,0 | 60x20 0,150,0");
