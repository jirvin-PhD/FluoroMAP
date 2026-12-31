// IJM Book of Laws tests: Overlays. One check per [TESTED] entry, named by the slug
// of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// Checks that Flatten run in batch mode: on a shown window, a repaint can race
// the Flatten (both draw the same Roi objects) and add the selection's handles.

//// overlay-entries-keep-the-order-they-were-added-in-and-survive-a-tiff-save
setBatchMode(true);
newImage("o", "8-bit black", 100, 80, 1);
makeRectangle(10, 10, 20, 15);
Roi.setName("first");
Overlay.addSelection("red", 1);
makeOval(40, 20, 12, 18);
Roi.setName("second");
Overlay.addSelection("yellow", 1);
makePolygon(60, 5, 80, 5, 70, 30);
Roi.setName("third");
Overlay.addSelection("green", 1);
run("Select None");
want = Entries();
Same(want, "first 0 10,10,20,15 | second 1 40,20,12,18 | third 2 60,5,20,25 | ");
p = getDirectory("temp") + "ijmtest 05 overlay.tif";
saveAs("Tiff", p);
close("*");
open(p);
got = Entries();
Same(got, want);
q = File.delete(p);
// every entry in order: its name, its type, its bounds
function Entries() {
	s = "";
	n = Overlay.size;
	for (i = 0; i < n; i++) {
		Overlay.activateSelection(i);
		getSelectionBounds(x, y, w, h);
		s = s + Roi.getName + " " + selectionType() + " " + x + "," + y + "," + w + "," + h + " | ";
	}
	return s;
}

//// duplicate-carries-the-overlay-onto-the-copy-moved-to-the-crop-and-drops-entries-outside-it
newImage("src", "8-bit black", 200, 120, 1);
for (i = 0; i < 5; i++) {
	makeRectangle(50 + 10 * i, 50, 5, 5);
	Overlay.addSelection("yellow", 1);
}
makeRectangle(5, 5, 5, 5);
Overlay.addSelection("red", 1);
makeRectangle(40, 40, 70, 30);
run("Duplicate...", "title=crop");
n = Overlay.size;
Same(n, 5);
rebased = 0;
for (i = 0; i < n; i++) {
	Overlay.activateSelection(i);
	getSelectionBounds(x, y, w, h);
	if (x == 10 + 10 * i) { if (y == 10) rebased++; }
}
Same(rebased, 5);
// the whole image, a crop and a hidden overlay
close("*");
setBatchMode(true);
newImage("src", "8-bit black", 100, 80, 1);
makeRectangle(10, 10, 20, 20);
Overlay.addSelection("red", 1);
makeOval(60, 40, 20, 20);
Overlay.addSelection("red", 1);
makeRectangle(40, 20, 20, 20);
Overlay.addSelection("red", 1);
run("Select None");
run("Duplicate...", "title=copy");
n = Overlay.size;
Same(n, 3);
// a crop takes the elements it overlaps, moved with it, one partly outside whole
selectImage("src");
makeRectangle(50, 30, 40, 40);
run("Duplicate...", "title=crop");
n = Overlay.size;
Same(n, 2);
b = "";
for (k = 0; k < 2; k++) {
	Overlay.activateSelection(k);
	getSelectionBounds(x, y, w, h);
	b = b + x + "," + y + "," + w + "," + h + " ";
}
Same(b, "10,10,20,20 -10,-10,20,20 ");
// a hidden overlay is not carried (the control: the source still has it)
selectImage("src");
run("Select None");
Overlay.hide;
run("Duplicate...", "title=hidden");
n = Overlay.size;
Same(n, 0);
selectImage("src");
n = Overlay.size;
Same(n, 3);

//// overlay-activateselection-i-leaves-the-selection-active-so-a-later-duplicate-crops
newImage("src", "8-bit black", 200, 100, 1);
makeRectangle(100, 10, 30, 40);
Overlay.addSelection("yellow", 1);
run("Select None");
Same(selectionType(), -1);
Overlay.activateSelection(0);
Same(selectionType(), 0);
run("Duplicate...", "title=copy");
w = getWidth();   Same(w, 30);
h = getHeight();  Same(h, 40);

//// activating-an-entry-that-has-a-position-moves-the-image-to-it
setBatchMode(true);
newImage("h", "8-bit composite-mode", 64, 64, 2, 1, 3);
for (f = 1; f <= 3; f++) {
	Stack.setPosition(1, 1, f);
	run("Set...", "value=" + d2s(10 * f, 0) + " slice");
}
Stack.setPosition(1, 1, 1);
makeRectangle(10, 10, 20, 20);
run("Add Selection...");
run("Select None");
Stack.setPosition(1, 1, 3);
Overlay.activateSelection(0);
Stack.getPosition(c, z, t);
Same(t, 1);
// the selection stays through a setPosition after it, which measures the frame set
Stack.setPosition(1, 1, 3);
getRawStatistics(n, mean);
Same("" + selectionType() + " " + mean, "0 30");

//// overlay-removeselection-i-compacts-and-renumbers
newImage("src", "8-bit black", 200, 100, 1);
AddWidths(newArray(20, 30, 40));
Overlay.removeSelection(0);
n = Overlay.size;  Same(n, 2);
Overlay.activateSelection(0);
getSelectionBounds(x, y, w, h);
Same(w, 30);
// a forward loop removing every 20 px entry skips the one after each removal
Overlay.remove;
AddWidths(newArray(20, 20, 30, 20));
for (i = 0; i < Overlay.size; i++) {
	Overlay.activateSelection(i);
	getSelectionBounds(x, y, w, h);
	if (w == 20) Overlay.removeSelection(i);
}
n = Overlay.size;  Same(n, 2);
Overlay.activateSelection(0);
getSelectionBounds(x, y, w, h);
Same(w, 20);
function AddWidths(widths) {
	for (j = 0; j < widths.length; j++) {
		makeRectangle(10 + 45 * j, 10, widths[j], 20);
		Overlay.addSelection("yellow", 1);
	}
	run("Select None");
}

//// add-selection-appends-to-the-source-image-s-overlay
newImage("src", "8-bit black", 200, 100, 1);
makeRectangle(10, 10, 20, 20);
Overlay.addSelection("yellow", 1);
makeRectangle(100, 10, 30, 30);
Overlay.addSelection("yellow", 1);
// the bound read once: the source grows, and each pass still crops its own entry
n = Overlay.size;
cut = "";
for (i = 0; i < n; i++) {
	selectImage("src");
	Overlay.activateSelection(i);
	run("Add Selection...");
	run("Duplicate...", "title=crop");
	cut = cut + getWidth() + " ";
	close();
}
Same(cut, "20 30 ");
selectImage("src");
n = Overlay.size;  Same(n, 4);
// the bound re-read on every pass: the loop does not end, and is stopped at 20
k = 0;
for (i = 0; i < Overlay.size; i++) {
	Overlay.activateSelection(i);
	run("Add Selection...");
	k++;
	if (k == 20) i = 99999;
}
Same(k, 20);

//// add-selection-on-a-one-plane-composite-gives-the-entry-no-position
setBatchMode(true);
p = AddSelectionPosition("8-bit black", 3);
Same(p, "0 0 0");
// the control: a position set on that entry is read back
Overlay.setPosition(2, 1, 1);
Overlay.activateSelection(0);
Roi.getPosition(c, z, t);
Same(c, 2);
// as on a single image and an RGB
p = AddSelectionPosition("8-bit black", 1);
Same(p, "0 0 0");
p = AddSelectionPosition("RGB black", 1);
Same(p, "0 0 0");
function AddSelectionPosition(type, channels) {
	newImage("c", type, 64, 64, channels, 1, 1);
	if (channels > 1) {
		Same(is("composite"), 1);
		Stack.setChannel(2);
	}
	makeRectangle(10, 10, 20, 20);
	run("Add Selection...");
	Overlay.activateSelection(0);
	Roi.getPosition(c, z, t);
	return "" + c + " " + z + " " + t;
}

//// add-selection-on-a-hyperstack-ties-the-entry-to-the-current-frame-or-plane
setBatchMode(true);
newImage("h", "8-bit composite-mode", 64, 64, 2, 1, 3);
Stack.setPosition(1, 1, 2);
makeRectangle(10, 10, 20, 20);
run("Add Selection...");
run("Select None");
Overlay.activateSelection(0);
Roi.getPosition(c, z, t);
Same("" + c + " " + z + " " + t, "0 0 2");
// on a z stack, its plane
newImage("z", "8-bit composite-mode", 64, 64, 2, 3, 1);
Stack.setPosition(1, 3, 1);
makeRectangle(10, 10, 20, 20);
run("Add Selection...");
run("Select None");
Overlay.activateSelection(0);
Roi.getPosition(c, z, t);
Same("" + c + " " + z + " " + t, "0 3 0");
// put on every plane straight after, a Duplicate carries that
Overlay.setPosition(0, 0, 0);
run("Select None");
makeRectangle(5, 5, 40, 40);
run("Duplicate...", "title=d duplicate");
Overlay.activateSelection(0);
Roi.getPosition(c, z, t);
Same("" + c + " " + z + " " + t, "0 0 0");

//// add-selection-does-not-deduplicate
newImage("src", "8-bit black", 100, 100, 1);
for (k = 0; k < 5; k++) {
	if (k == 0) makeRectangle(10, 10, 20, 20);
	if (k == 1) makeOval(10, 10, 30, 20);
	if (k == 2) makePolygon(10, 10, 40, 15, 20, 40);
	if (k == 3) makeLine(5, 5, 50, 60);
	if (k == 4) makePoint(30, 30);
	run("Add Selection...");
	run("Add Selection...");
}
n = Overlay.size;
Same(n, 10);
// the two oval entries are the same shape
Overlay.activateSelection(2);
getSelectionCoordinates(x1, y1);
Overlay.activateSelection(3);
getSelectionCoordinates(x2, y2);
j1 = String.join(x1) + ";" + String.join(y1);
j2 = String.join(x2) + ";" + String.join(y2);
Same(j2, j1);

//// entries-added-from-one-unchanged-selection-are-one-object-so-a-per-frame-position-does-not-stick
p = FramesOfThreeAdds(0);
Same(p, "444");
// a Select None and Restore Selection between the adds, or a new selection per add
p = FramesOfThreeAdds(1);
Same(p, "234");
p = FramesOfThreeAdds(2);
Same(p, "234");
function FramesOfThreeAdds(way) {
	newImage("s", "8-bit black", 64, 64, 1, 1, 4);
	makeRectangle(10, 10, 20, 20);
	for (f = 2; f <= 4; f++) {
		if (way == 1) { run("Select None"); run("Restore Selection"); }
		if (way == 2) makeRectangle(10, 10, 20, 20);
		Overlay.addSelection("yellow", 1);
		Overlay.setPosition(1, 1, f);
	}
	s = "";
	for (i = 0; i < Overlay.size; i++) {
		Overlay.activateSelection(i);
		Roi.getPosition(c, z, t);
		s = s + t;
	}
	close();
	return s;
}

//// in-script-an-overlay-finds-a-selection-by-its-shape-not-by-which-object-it-is
// a then b, of the same rectangle and different names: remove(b) takes a; contains
// answers for a shape never added; a different rectangle (the control) is not found
r = eval("script", ""
	+ "var R = Packages.ij.gui.Roi, o = new Packages.ij.gui.Overlay();"
	+ "var a = new R(10, 10, 20, 20); a.setName('a');"
	+ "var b = new R(10, 10, 20, 20); b.setName('b');"
	+ "var c = new R(11, 10, 20, 20); c.setName('c');"
	+ "o.add(a); o.add(b); o.remove(b);"
	+ "var s = o.size() + ' ' + o.get(0).getName();"
	+ "var p = new Packages.ij.gui.Overlay(); p.add(a);"
	+ "s + ' ' + p.contains(b) + ' ' + p.contains(c);");
Same(r, "1 b true false");
// the way round it: keep the list, clear, and add back in order
r = eval("script", ""
	+ "var R = Packages.ij.gui.Roi, o = new Packages.ij.gui.Overlay();"
	+ "var a = new R(10, 10, 20, 20); a.setName('a');"
	+ "var b = new R(10, 10, 20, 20); b.setName('b');"
	+ "o.add(a); o.add(b);"
	+ "var keep = o.toArray(); o.clear();"
	+ "for (var i = 0; i < keep.length; i++) if (keep[i] !== b) o.add(keep[i]);"
	+ "o.size() + ' ' + o.get(0).getName();");
Same(r, "1 a");

//// overlay-addselection-on-a-stack-does-not-tie-the-entry-to-the-frame-it-was-added-on
// each: the frame that activating the entry from frame 1 leaves current, and
// whether a Flatten of frame 7 draws it
setBatchMode(true);
r = AddedOnFrame4(0);
Same(r, "1 drawn");
// the control: an entry given position 4 (one channel, one slice: not a
// hyperstack, so the one-number position)
r = AddedOnFrame4(4);
Same(r, "4 not drawn");
function AddedOnFrame4(position) {
	newImage("s", "8-bit black", 64, 64, 1, 1, 10);
	Stack.setFrame(4);
	makeRectangle(10, 10, 20, 20);
	Overlay.addSelection("yellow", 1);
	if (position > 0) Overlay.setPosition(position);
	run("Select None");
	Stack.setFrame(1);
	Overlay.activateSelection(0);
	Stack.getPosition(c, z, t);
	run("Select None");
	Stack.setFrame(7);
	// "slice" flattens the current frame; a bare Flatten asks about the whole stack
	run("Flatten", "slice");
	drawn = "not drawn";
	for (y = 0; y < 64; y++) for (x = 0; x < 64; x++) if ((getPixel(x, y) & 0xffffff) != 0) drawn = "drawn";
	close("*");
	return "" + t + " " + drawn;
}

//// overlay-addselection-accepts-a-fill-including-an-alpha-prefixed-hex
newImage("t", "RGB black", 100, 100, 1);
makeRectangle(10, 10, 30, 30);
Overlay.addSelection("yellow", 2, "#40ffff00");
makeRectangle(50, 10, 30, 30);
Overlay.addSelection("", 0, "#5500ff00");
makeRectangle(10, 50, 30, 30);
Overlay.addSelection("red", 1, "blue");
Overlay.activateSelection(0);
f = Roi.getFillColor;  Same(f, "#40ffff00");
Overlay.activateSelection(1);
f = Roi.getFillColor;  Same(f, "#5500ff00");
Overlay.activateSelection(2);
f = Roi.getFillColor;  Same(f, "blue");

//// an-empty-stroke-is-not-an-invisible-one-a-transparent-hex-stroke-is
// each: the stroke an entry reads back, then the pixels a Flatten draws of it,
// on a 120 px circle: the size the entry's 834 implies
setBatchMode(true);
r = StrokeDrawn("yellow", 1, 0);     Same(r, "yellow 834");
r = StrokeDrawn("", 0, 0);           Same(r, "none 834");
r = StrokeDrawn("#00ffff00", 1, 0);  Same(r, "#00ffff00 0");
r = StrokeDrawn("#00000000", 0, 0);  Same(r, "#00000000 0");
// Overlay.hide does not keep the entry out of a Flatten, and it survives hide and show
r = StrokeDrawn("yellow", 1, 1);     Same(r, "yellow 834, 1 entry");
function StrokeDrawn(stroke, width, hide) {
	newImage("o", "8-bit black", 140, 140, 1);
	makeOval(10, 10, 120, 120);
	Overlay.addSelection(stroke, width, "");
	Overlay.activateSelection(0);
	s = Roi.getStrokeColor;
	run("Select None");
	if (hide) Overlay.hide;
	run("Flatten");
	drawn = 0;
	for (y = 0; y < 140; y++) for (x = 0; x < 140; x++) if ((getPixel(x, y) & 0xffffff) != 0) drawn++;
	close();
	s = s + " " + drawn;
	if (hide) { Overlay.show; s = s + ", " + Overlay.size + " entry"; }
	close();
	return s;
}

//// an-outline-of-a-region-with-a-hole-traces-the-hole
// a 140 px disc with a 30 px hole: the sizes the entry's 560 and 716 imply
setBatchMode(true);
run("Options...", "iterations=1 count=1 black");
newImage("disc", "8-bit black", 200, 200, 1);
setColor(255);
fillOval(30, 30, 140, 140);
setColor(0);
fillOval(85, 85, 30, 30);
run("Create Selection");
getRawStatistics(holedArea);
n = OutlinePixels(0);   Same(n, 680);
// 120 of them are a ring round the hole
n = OutlinePixels(75);  Same(n, 120);
// the remedy, made on the mask and restored onto the disc with its bounds
run("Create Mask");
run("Fill Holes");
setThreshold(255, 255);
run("Create Selection");
selectImage("disc");
run("Restore Selection");
getSelectionBounds(bx, by, bw, bh);
b = "" + bx + "," + by + " " + bw + "x" + bh;
Same(b, "30,30 140x140");
getRawStatistics(filledArea);
n = OutlinePixels(0);   Same(n, 560);
n = OutlinePixels(75);  Same(n, 0);
hole = filledArea - holedArea;
Same(hole, 716);
function OutlinePixels(inset) {
	// red pixels of the selection drawn as a red overlay outline and flattened,
	// counted inset px in from every edge (75: within 10 px of the hole)
	id = getImageID();
	Overlay.addSelection("red", 1);
	run("Select None");
	run("Flatten");
	drawn = 0;
	for (y = inset; y < 200 - inset; y++) {
		for (x = inset; x < 200 - inset; x++) {
			v = getPixel(x, y);
			if (((v >> 16) & 255) != ((v >> 8) & 255)) drawn++;
		}
	}
	close();
	selectImage(id);
	Overlay.activateSelection(0);
	Overlay.remove;
	return drawn;
}

//// overlay-entries-pick-up-clicks-and-drags-until-overlay-selectable-false [windows]
// Synthetic events go to the canvas's own mouse handlers: a click held still for
// 300 ms, a drag from the same point, then a quick ctrl-click. Tool: rectangle.
// Mouse() selects its tool, with plain rectangle and oval types, and puts all three back.
for (arm = 0; arm < 2; arm++) {
	View(arm);
	Mouse(0, 50, 50, 300, 0);
	getSelectionBounds(x, y, w, h);
	picked = "" + selectionType() + " " + x + "," + y;
	Mouse(0, 60, 55, 50, 0);
	getSelectionBounds(x, y, w, h);
	dragged = "" + x + "," + y;
	run("Select None");
	Overlay.activateSelection(0);
	getSelectionBounds(x, y, w, h);
	stroke = Roi.getStrokeColor;
	entry = "" + Overlay.size + " " + x + "," + y;
	Same(stroke, "yellow");
	View(arm);
	Mouse(0, 50, 50, 0, 128);
	ctrl = selectionType();
	if (arm == 0) {
		Same(picked, "0 10,10");
		Same(entry, "1 20,15");
		Same(ctrl, 0);
	}
	if (arm == 1) {
		Same(picked, "-1 0,0");
		Same(dragged, "50,50");
		Same(entry, "1 10,10");
		Same(ctrl, -1);
	}
}
// a quick ctrl and alt click per tool, by toolbar ID: what selection the image held
// at the release, and whether the entry was picked up. Text: 9, hand: 12, angle: 14.
ids = newArray(0, 1, 9, 12, 2, 3, 4, 5, 6, 14, 7, 8);
s = "";
for (k = 0; k < ids.length; k++) {
	c = Click(ids[k], 128, 150);
	a = Click(ids[k], 512, 150);
	if (a != c) c = c + " but alt " + a;
	s = s + ids[k] + ": " + c + "; ";
}
Same(s, "0: 0 0x0 picked; 1: 1 0x0 picked; 9: 0 0x0 picked; 12: none picked; 2: 2 1x1; 3: 3 1x1; 4: 5 1x1; 5: 6 1x1; 6: 7 1x1; 14: 8 1x1; 7: 10 1x1; 8: 4 100x100; ");
// held still past 250 ms it picks up under these too, but not polyline or freeline
s = "";
slow = newArray(2, 8, 5, 6);
for (k = 0; k < slow.length; k++) { c = Click(slow[k], 128, 400); s = s + slow[k] + ": " + c + "; "; }
Same(s, "2: 2 1x1 picked; 8: 4 100x100 picked; 5: 6 1x1; 6: 7 1x1; ");
// a quick ctrl click inside a selection the image already holds keeps it
View(0);
makeRectangle(40, 40, 20, 20);
Mouse(0, 50, 50, 150, 128);
getSelectionBounds(x, y, w, h);
kept = "" + x + "," + y + " " + w + "x" + h;
Same(kept, "40,40 20x20");
// the StartupMacros paintbrush, where the toolbar holds it, picks up under both, and
// held still past 250 ms with neither it picks nothing up
brush = eval("script", "'' + Packages.ij.gui.Toolbar.getInstance().getToolId('Paintbrush Tool');");
if (brush >= 10) {
	c = Click(brush, 128, 150);
	a = Click(brush, 512, 150);
	p = Click(brush, 0, 400);
	s = c + "; " + a + "; " + p;
	Same(s, "none picked; none picked; none");
}
// a ctrl click released a pixel from its press picks nothing up
View(0);
Mouse(0, 51, 50, 150, 128);
t = selectionType();
Same(t, -1);
function View(arm) {
	close("*");
	newImage("view", "8-bit black", 100, 100, 1);
	makeRectangle(10, 10, 80, 80);
	Overlay.addSelection("yellow", 1);
	run("Select None");
	if (arm == 1) Overlay.selectable(false);
}
function Click(tool, mods, hold) {
	View(0);
	Mouse(tool, 50, 50, hold, mods);
	held = call("java.lang.System.getProperty", "ijmtest.held");
	getSelectionBounds(x, y, w, h);
	if (selectionType() == 0) { if (x == 10) { if (w == 80) held = held + " picked"; } }
	return held;
}
function Mouse(tool, x1, y1, hold, mods) {
	// with the tool of that ID: press at 50,50, hold, drag to x1,y1 if that is elsewhere,
	// release there; mods are extended (128 ctrl, 512 alt). ijmtest.held: the selection
	// at the release. The tool and the two types are put back even if this stops.
	js = "var ic = Packages.ij.WindowManager.getCurrentImage().getCanvas(), imp = ic.getImage();"
		+ "var ME = Packages.java.awt.event.MouseEvent, T = Packages.java.lang.Thread;"
		+ "var TB = Packages.ij.gui.Toolbar, tb = TB.getInstance(), fr = tb.getClass().getDeclaredField('rectType'), fo = tb.getClass().getDeclaredField('ovalType');"
		+ "fr.setAccessible(true); fo.setAccessible(true);"
		+ "var r0 = fr.getInt(null), o0 = fo.getInt(null), t0 = TB.getToolId();"
		+ "function ev(id, x, y, m) { return new ME(ic, id, Packages.java.lang.System.currentTimeMillis(), m, ic.screenX(x), ic.screenY(y), 1, false, ME.BUTTON1); }"
		+ "try {"
		+ " fr.setInt(null, 0); fo.setInt(null, 0); tb.setTool(" + tool + ");"
		+ " T.sleep(400);"
		+ " ic.mousePressed(ev(ME.MOUSE_PRESSED, 50, 50, " + mods + " | 1024));"
		+ " T.sleep(" + hold + ");"
		+ " if (" + x1 + " != 50) ic.mouseDragged(ev(ME.MOUSE_DRAGGED, " + x1 + ", " + y1 + ", " + mods + " | 1024));"
		+ " var r = imp.getRoi();"
		+ " Packages.java.lang.System.setProperty('ijmtest.held', (r == null) ? 'none' : r.getType() + ' ' + r.getBounds().width + 'x' + r.getBounds().height);"
		+ " ic.mouseReleased(ev(ME.MOUSE_RELEASED, " + x1 + ", " + y1 + ", " + mods + "));"
		+ " T.sleep(200);"
		+ "} finally { fr.setInt(null, r0); fo.setInt(null, o0); tb.setTool(t0); } '';";
	r = eval("script", js);
}

//// with-no-selection-and-no-threshold-run-create-mask-masks-the-overlay
setBatchMode(true);
newImage("view", "8-bit black", 120, 80, 1);
newImage("layer", "RGB black", 120, 80, 1);
setColor(255, 0, 255);  fillRect(10, 10, 100, 10);
setColor(1, 1, 1);      fillRect(10, 40, 10, 10);
setColor(2, 2, 2);      fillRect(40, 40, 10, 10);
selectImage("view");
run("Add Image...", "image=layer x=0 y=0 opacity=100 zero");
close("layer");
n = MaskPixels();  Same(n, 1200);
// the (1,1,1) patch is counted, and a Flatten does not draw it
run("Flatten");
n = NonZero();     Same(n, 1100);
close();
// a hidden window titled Mask is not drawn into: a second Mask appears
newImage("Mask", "8-bit black", 120, 80, 1);
selectImage("view");
run("Create Mask");
titles = getList("image.titles");
masks = 0;
for (i = 0; i < titles.length; i++) { if (titles[i] == "Mask") masks++; }
Same(masks, 2);
close("Mask");
close("Mask");
// beside an outline every entry is filled, and the image entry is the whole frame
selectImage("view");
makeRectangle(50, 50, 20, 20);
Overlay.addSelection("yellow", 2);
n = MaskPixels();  Same(n, 9600);
// emptied by removing its entries: an empty mask, not an error
Overlay.removeSelection(1);
Overlay.removeSelection(0);
n = MaskPixels();  Same(n, 0);
// a threshold replaces the overlay, and the window is titled mask in lower case
makeRectangle(50, 50, 20, 20);
Overlay.addSelection("yellow", 2);
run("Select None");
setColor(200);
fillRect(0, 0, 30, 30);
setThreshold(100, 255);
run("Create Mask");
title = getTitle();
lower = startsWith(title, "mask");
Same(lower, 1);
n = NonZero();     Same(n, 900);
// no overlay at all: a macro error
Fails('newImage("b", "8-bit black", 64, 64, 1); run("Create Mask");', "Area selection, overlay or thresholded image required");
function MaskPixels() {
	run("Select None");
	resetThreshold();
	id = getImageID();
	run("Create Mask");
	px = NonZero();
	close();
	selectImage(id);
	return px;
}
function NonZero() {
	getHistogram(v, counts, 256);
	return getWidth() * getHeight() - counts[0];
}

//// one-overlay-can-carry-a-separate-region-per-frame-of-a-hyperstack
newImage("h", "8-bit black", 120, 100, 2, 2, 5);
for (f = 1; f <= 5; f++) {
	Stack.setPosition(2, 2, f);
	makeRectangle(20 + 10 * f, 30, 8, 8);
	Overlay.addSelection("yellow", 1);
	Overlay.setPosition(1, 1, f);
}
makeRectangle(30, 60, 8, 8);
Overlay.addSelection("cyan", 1);
makeRectangle(50, 60, 8, 8);
Overlay.addSelection("cyan", 1);
Overlay.setPosition(0, 0, 3);
p = Positions();
Same(p, "1:1:1@30 1:1:2@40 1:1:3@50 1:1:4@60 1:1:5@70 ?:?:0@30 0:0:3@50 ");
makeRectangle(20, 20, 80, 60);
run("Duplicate...", "title=crop duplicate");
p = Positions();
Same(p, "1:1:1@10 1:1:2@20 1:1:3@30 1:1:4@40 1:1:5@50 ?:?:0@10 0:0:3@30 ");
path = getDirectory("temp") + "ijmtest 05 positions.tif";
saveAs("Tiff", path);
close("*");
open(path);
p = Positions();
Same(p, "1:1:1@10 1:1:2@20 1:1:3@30 1:1:4@40 1:1:5@50 ?:?:0@10 0:0:3@30 ");
q = File.delete(path);
function Positions() {
	// c:z:t@x of each entry; the rule says nothing of an unpositioned entry's c and z
	s = "";
	for (i = 0; i < Overlay.size; i++) {
		Overlay.activateSelection(i);
		Roi.getPosition(c, z, t);
		getSelectionBounds(x, y, w, h);
		cz = "" + c + ":" + z;
		if (i == 5) cz = "?:?";
		s = s + cz + ":" + t + "@" + x + " ";
	}
	run("Select None");
	return s;
}

//// never-address-per-frame-overlay-entries-by-index
newImage("g", "8-bit black", 100, 60, 2, 1, 5);
for (f = 1; f <= 5; f++) {
	if (f == 3) continue;
	Stack.setFrame(f);
	makeRectangle(10 * f, 10, 8, 8);
	Roi.setName("frame " + f);
	Overlay.addSelection("yellow", 1);
	Overlay.setPosition(1, 1, f);
}
n = Overlay.size;
Same(n, 4);
Overlay.activateSelection(2);
Roi.getPosition(c, z, t);
Same(t, 4);
// walked once, frame -> index leaves frame 3 absent
index = newArray(-1, -1, -1, -1, -1, -1);
for (i = 0; i < Overlay.size; i++) {
	Overlay.activateSelection(i);
	Roi.getPosition(c, z, t);
	index[t] = i;
}
Same(index[3], -1);
Same(index[4], 2);
// names survive Duplicate and a TIFF round trip, on the right entries
run("Select None");
run("Duplicate...", "title=copy duplicate");
path = getDirectory("temp") + "ijmtest 05 names.tif";
saveAs("Tiff", path);
close("*");
open(path);
named = 0;
for (i = 0; i < Overlay.size; i++) {
	Overlay.activateSelection(i);
	Roi.getPosition(c, z, t);
	name = Roi.getName;
	want = "frame " + t;
	if (name == want) named++;
}
Same(named, 4);
q = File.delete(path);
