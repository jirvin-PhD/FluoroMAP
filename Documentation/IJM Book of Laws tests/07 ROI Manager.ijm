// IJM Book of Laws tests: ROI Manager. One check per [TESTED] entry, named by the
// slug of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// The runner does not reset the ROI Manager between checks. A check that
// depends on it closes the window first, and empties it before every close,
// so that close("ROI Manager") cannot raise its Show All prompt.

//// with-no-manager-window-a-batch-mode-population-is-lost-on-leaving-batch-mode [display]
if (isOpen("ROI Manager")) { roiManager("reset"); close("ROI Manager"); }
// a pass: count in batch mode, window then, window after leaving, count after leaving
r = Pass("false", "particles");
Same(r, "2 0 0 0");
// that count opened a window, and with it open the next pass survives
w = isOpen("ROI Manager");
Same(w, 1);
r = Pass("false", "particles");
Same(r, "2 1 1 2");
// close("ROI Manager") removes the window, and "add" with "exit and display" loses the pass too
// (emptied first: Analyze Particles turned Show All on, which would prompt)
roiManager("reset");
close("ROI Manager");
r = Pass("exit and display", "add");
Same(r, "2 0 0 0");
// opened inside batch mode it is the hidden manager, and fixes nothing
roiManager("reset");
close("ROI Manager");
setBatchMode(true);
run("ROI Manager...");
setBatchMode(false);
r = Pass("false", "add");
Same(r, "2 0 0 0");
// the fix: open the window out of batch mode
roiManager("reset");
close("ROI Manager");
run("ROI Manager...");
r = Pass("false", "add");
Same(r, "2 1 1 2");
function Pass(leave, how) {
	setBatchMode(true);
	newImage("Mask", "8-bit black", 100, 100, 1);
	setColor(255);
	fillRect(10, 10, 20, 20);
	fillRect(60, 60, 20, 20);
	roiManager("reset");
	if (how == "add") {
		makeRectangle(10, 10, 20, 20);
		roiManager("add");
		makeRectangle(60, 60, 20, 20);
		roiManager("add");
	} else {
		setThreshold(255, 255);
		run("Analyze Particles...", "size=10-Infinity pixel add");
	}
	inBatch = roiManager("count");
	during = isOpen("ROI Manager");
	close("Mask");
	newImage("Other", "8-bit black", 100, 100, 1);
	if (leave == "false") setBatchMode(false);
	else setBatchMode(leave);
	before = isOpen("ROI Manager");
	after = roiManager("count");
	return "" + inBatch + " " + during + " " + before + " " + after;
}

//// close-roi-manager-with-show-all-active-raises-a-modal-dialog [display]
setBatchMode(false);
if (isOpen("ROI Manager")) { roiManager("reset"); close("ROI Manager"); }
newImage("t", "8-bit black", 50, 50, 1);
// roiManager("add") alone, Show All off: no prompt
Watch("ROI Manager", "Discard");
run("ROI Manager...");
roiManager("Show None");
makeRectangle(5, 5, 10, 10);
roiManager("add");
close("ROI Manager");
w = Watched();
Same(w, "");
// run("To ROI Manager") turns Show All on
Watch("ROI Manager", "Discard");
makeRectangle(5, 5, 10, 10);
run("Add Selection...");
run("Select None");
run("To ROI Manager");
close("ROI Manager");
w = Watched();
Same(w, "ROI Manager: Save the 1 displayed ROIs as an overlay? (modal); ");
// roiManager("add") then roiManager("Show All")
Watch("ROI Manager", "Discard");
run("ROI Manager...");
makeRectangle(5, 5, 10, 10);
roiManager("add");
makeRectangle(20, 20, 10, 10);
roiManager("add");
roiManager("Show All");
close("ROI Manager");
w = Watched();
Same(w, "ROI Manager: Save the 2 displayed ROIs as an overlay? (modal); ");
// emptied first, with Show All still on: no prompt
Watch("ROI Manager", "Discard");
run("ROI Manager...");
makeRectangle(5, 5, 10, 10);
roiManager("add");
roiManager("Show All");
roiManager("reset");
close("ROI Manager");
w = Watched();
Same(w, "");

//// show-all-can-put-the-manager-s-rois-into-a-saved-file [windows]
setBatchMode(false);
if (isOpen("ROI Manager")) { roiManager("reset"); close("ROI Manager"); }
run("ROI Manager...");
p = getDirectory("temp") + "ijmtest 07 show all ";
newImage("Shown", "8-bit black", 100, 100, 1);
makeRectangle(5, 5, 10, 10);
roiManager("add");
makeOval(30, 30, 20, 10);
roiManager("add");
makeRectangle(60, 60, 10, 10);
roiManager("add");
run("Select None");
roiManager("Show All");
n = Overlay.size;
Same(n, 0);
saveAs("Tiff", p + "shown.tif");
// a hidden image has no canvas: the flag alone puts nothing in its file, Show All re-applied makes its own overlay
setBatchMode(true);
newImage("Hidden", "8-bit black", 100, 100, 1);
saveAs("Tiff", p + "hidden.tif");
close();
newImage("Applied", "8-bit black", 100, 100, 1);
roiManager("Show All");
n = Overlay.size;
Same(n, 3);
saveAs("Tiff", p + "applied.tif");
roiManager("Show None");
roiManager("reset");
close("*");
n = OverlayIn(p + "shown.tif");
Same(n, 3);
n = OverlayIn(p + "hidden.tif");
Same(n, 0);
n = OverlayIn(p + "applied.tif");
Same(n, 3);
function OverlayIn(path) {
	open(path);
	entries = Overlay.size;
	close();
	q = File.delete(path);
	return entries;
}

//// roimanager-count-opens-the-manager-window-as-a-side-effect [display]
if (isOpen("ROI Manager")) { roiManager("reset"); close("ROI Manager"); }
// inside batch mode it makes the hidden manager instead, which holds entries but is no window
setBatchMode(true);
newImage("t", "8-bit black", 50, 50, 1);
makeRectangle(5, 5, 10, 10);
roiManager("add");
n = roiManager("count");
Same(n, 1);
w = isOpen("ROI Manager");
Same(w, 0);
// out of batch mode, no window until the count
setBatchMode(false);
w = isOpen("ROI Manager");
Same(w, 0);
n = roiManager("count");
w = isOpen("ROI Manager");
Same(w, 1);

//// overlay-activateselection-i-with-run-create-mask-and-analyze-particles-show-masks-make-masks-without-the-manager [display]
setBatchMode(true);
newImage("cells", "8-bit black", 100, 100, 1);
setColor(255);
fillRect(10, 10, 20, 20);
fillRect(60, 60, 20, 20);
setThreshold(255, 255);
// two squares: a composite selection, 800 px against a 4900 px bounding box
run("Create Selection");
Overlay.addSelection("red", 1);
Overlay.addSelection("red", 1, "#4000ff00");
n = Overlay.size;
Same(n, 2);
Overlay.activateSelection(0);
run("Create Mask");
selectImage("Mask");
Same(bitDepth(), 8);
getHistogram(v, counts, 256);
Same(counts[255], 800);
Same(counts[0], 9200);
selectImage("cells");
run("Select None");
run("Analyze Particles...", "size=10-Infinity pixel show=Masks");
selectImage("Mask of cells");
Same(bitDepth(), 8);
getRawStatistics(n, mean, min, max);
Same(max, 255);
selectImage("cells");
Overlay.remove;
n = Overlay.size;
Same(n, 0);

//// the-manager-window-opens-at-the-manager-loc-preference-centered-with-none [windows]
// under the launcher's -batch the manager never becomes a window
where = "var f = Packages.ij.WindowManager.getFrame('ROI Manager'); String(f.getX() + ',' + f.getY());";
if (isOpen("ROI Manager")) { selectWindow("ROI Manager"); run("Close"); }
ok = call("ij.Prefs.set", "manager.loc", "60,140");
run("ROI Manager...");
got = eval("script", where);
Same(got, "60,140");
// closing it writes the point it was at
q = eval("script", "Packages.ij.WindowManager.getFrame('ROI Manager').setLocation(90, 170); '';");
selectWindow("ROI Manager");
run("Close");
kept = call("ij.Prefs.get", "manager.loc", "none");
Same(kept, "90,170");
run("ROI Manager...");
got = eval("script", where);
Same(got, "90,170");
selectWindow("ROI Manager");
run("Close");
// a point with no room for the window on a screen counts as none: centered
ok = call("ij.Prefs.set", "manager.loc", "-5000,-5000");
run("ROI Manager...");
got = eval("script", where);
mid = eval("script", "var f = Packages.ij.WindowManager.getFrame('ROI Manager'); var g = new Packages.java.awt.Frame(); g.setSize(f.getWidth(), f.getHeight()); "
	+ "Packages.ij.gui.GUI.centerOnImageJScreen(g); String(g.getX() + ',' + g.getY());");
Same(got, mid);
selectWindow("ROI Manager");
run("Close");
