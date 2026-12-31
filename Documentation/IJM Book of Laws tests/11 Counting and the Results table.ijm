// IJM Book of Laws tests: Counting and the Results table. One check per [TESTED]
// entry, named by the slug of its heading. The format and the assertions:
// run.ijm, lib.ijm.
//
// Only an ImageJ instance has a Results window: a check about the window
// closes it first and at its end.

//// where-analyze-particles-puts-its-rows-depends-on-whether-a-results-window-is-open [windows]
if (isOpen("Results")) close("Results");
setBatchMode(true);
newImage("blocks", "8-bit black", 100, 20, 1);
setColor(255);
fillRect(5, 5, 10, 10);
fillRect(25, 5, 10, 10);
fillRect(45, 5, 10, 10);
setThreshold(255, 255);
// no window, no display: the system table, unshown, adding up until something clears it
run("Analyze Particles...", "size=4-Infinity pixel show=Masks");
selectImage("blocks");
run("Analyze Particles...", "size=4-Infinity pixel show=Masks");
n = nResults;
Same(n, 6);
w = isOpen("Results");
Same(w, 0);
// display: the system table, shown, inside batch mode too
selectImage("blocks");
run("Analyze Particles...", "size=4-Infinity pixel display clear");
n = nResults;
Same(n, 3);
w = isOpen("Results");
Same(w, 1);
// a window open, no display: a private table, and nResults stays stale
selectImage("blocks");
fillRect(65, 5, 10, 10);
run("Analyze Particles...", "size=4-Infinity pixel");
n = nResults;
Same(n, 3);
// Clear Results empties the table but does not close the window, so the routing stays private
run("Clear Results");
w = isOpen("Results");
Same(w, 1);
run("Analyze Particles...", "size=4-Infinity pixel");
n = nResults;
Same(n, 0);
// display with the window open: the system table
run("Analyze Particles...", "size=4-Infinity pixel display");
n = nResults;
Same(n, 4);
// clear closes the window, and the rows go to the system table again
run("Analyze Particles...", "size=4-Infinity pixel clear");
w = isOpen("Results");
Same(w, 0);
n = nResults;
Same(n, 4);
if (isOpen("Results")) close("Results");

//// display-raises-the-results-window [windows]
OnScreen = "var w = Packages.ij.WindowManager.getWindow('Results'); (w != null && w.isShowing()) ? 'on screen' : 'none';";
if (isOpen("Results")) close("Results");
setBatchMode(true);
newImage("blocks", "8-bit black", 100, 20, 1);
setColor(255);
fillRect(5, 5, 10, 10);
fillRect(25, 5, 10, 10);
fillRect(45, 5, 10, 10);
setThreshold(255, 255);
w = eval("script", OnScreen);
Same(w, "none");
// a count by clear display, inside batch mode: the window comes on screen
run("Analyze Particles...", "size=4-Infinity pixel clear display");
n = nResults;
Same(n, 3);
w = eval("script", OnScreen);
Same(w, "on screen");
// close("Results") takes the table with the window
close("Results");
n = nResults;
Same(n, 0);
w = eval("script", OnScreen);
Same(w, "none");
// and out of batch mode the same
setBatchMode("exit and display");
selectImage("blocks");
run("Analyze Particles...", "size=4-Infinity pixel clear display");
w = eval("script", OnScreen);
Same(w, "on screen");
close("Results");
n = nResults;
Same(n, 0);

//// count-masks-always-emits-a-16-bit-label-image [display]
setBatchMode(true);
d = Depth("8-bit", 255);
Same(d, 16);
d = Depth("16-bit", 4000);
Same(d, 16);
d = Depth("32-bit", 0.5);
Same(d, 16);
// one object in a frame of the given depth, through Count Masks
function Depth(type, value) {
	newImage("one", type + " black", 40, 40, 1);
	setColor(value);
	fillRect(5, 5, 10, 10);
	setThreshold(value, value);
	run("Analyze Particles...", "size=4-Infinity pixel show=[Count Masks] clear");
	selectImage("Count Masks of one");
	depth = bitDepth();
	close("*");
	return depth;
}

//// a-count-masks-label-is-a-results-table-row-number [windows]
if (isOpen("Results")) close("Results");
setBatchMode(true);
newImage("five", "8-bit black", 100, 20, 1);
setColor(255);
for (i = 0; i < 5; i++) fillRect(5 + 20 * i, 5, 10, 10);
setThreshold(255, 255);
// no window: a show=Masks call without display, then Count Masks
m = LabelMax("", 0);
Same(m, 10);
m = LabelMax("clear", 0);
Same(m, 5);
m = LabelMax("", 1);
Same(m, 5);
// a Results window open: a private table that starts at 0
selectImage("five");
run("Analyze Particles...", "size=4-Infinity pixel display clear");
selectImage("five");
run("Analyze Particles...", "size=4-Infinity pixel show=[Count Masks]");
n = nResults;
Same(n, 5);
selectImage("Count Masks of five");
getRawStatistics(n, mean, min, max);
Same(max, 5);
close();
// with display, the system table's five rows are counted on from, window open or not
selectImage("five");
run("Analyze Particles...", "size=4-Infinity pixel show=[Count Masks] display");
selectImage("Count Masks of five");
getRawStatistics(n, mean, min, max);
Same(max, 10);
if (isOpen("Results")) close("Results");
// the maximum label after a size gate, Count Masks given opt, the table cleared between if asked
function LabelMax(opt, clearBetween) {
	run("Clear Results");
	selectImage("five");
	run("Analyze Particles...", "size=4-Infinity pixel show=Masks");
	if (clearBetween) run("Clear Results");
	selectImage("five");
	run("Analyze Particles...", "size=4-Infinity pixel show=[Count Masks] " + opt);
	selectImage("Count Masks of five");
	getRawStatistics(n, mean, min, max);
	close();
	return max;
}

//// label-connected-components-with-an-8-connected-floodfill
// a ring with a dot in its hole, two squares meeting at a corner, and a
// component whose top row is above another's though it lies to its right
setBatchMode(true);
newImage("M", "8-bit black", 40, 40, 1);
Shapes(255);
setThreshold(255, 255);
run("Analyze Particles...", "show=[Count Masks]");
counted = getImageID();
newImage("L", "16-bit black", 40, 40, 1);
Shapes(65535);
n = Label(1);  Same(n, 5);
d = Differ(counted, "L");  Same(d, 0);
// numbered in scan order: the highest top row first, each row left to right
selectImage("L");
s = "" + getPixel(30, 2) + " " + getPixel(2, 5) + " " + getPixel(2, 10) + " " + getPixel(7, 15) + " " + getPixel(20, 20);
Same(s, "1 2 3 4 5");
// one histogram gives every component's area
getHistogram(vals, counts, 65536);
s = "" + counts[1] + " " + counts[2] + " " + counts[3] + " " + counts[4] + " " + counts[5];
Same(s, "24 12 108 4 32");
// floodFill's default is 4-connected: it splits the corner pair, and differs
newImage("F", "16-bit black", 40, 40, 1);
Shapes(65535);
n = Label(0);  Same(n, 6);
d = Differ(counted, "F");
ok = d > 0;  Same(ok, 1);
function Shapes(v) {
	setColor(v);
	makeRectangle(30, 2, 6, 4);  fill();
	makeRectangle(2, 5, 4, 3);  fill();
	makeRectangle(2, 10, 12, 12);  fill();
	makeRectangle(20, 20, 4, 4);  fill();
	makeRectangle(24, 24, 4, 4);  fill();
	setColor(0);
	makeRectangle(5, 13, 6, 6);  fill();
	setColor(v);
	makeRectangle(7, 15, 2, 2);  fill();
	run("Select None");
}
function Label(eight) {
	k = 0;
	for (y = 0; y < getHeight(); y++) for (x = 0; x < getWidth(); x++) {
		if (getPixel(x, y) == 65535) {
			k++;
			setColor(k);
			if (eight) floodFill(x, y, "8-connected");
			else floodFill(x, y);
		}
	}
	return k;
}
function Differ(a, b) {
	imageCalculator("Difference create", a, b);
	getStatistics(area, mean, min, max);
	close();
	return max;
}

//// analyze-particles-with-four-also-includes-holes-the-particleanalyzer-class-does-not [display]
// a square ring, 121 pixels filled and 72 without its hole, with a 1-pixel speck in the hole
newImage("ring", "8-bit black", 20, 20, 1);
setColor(255);
fillRect(2, 2, 11, 11);
setColor(0);
fillRect(4, 4, 7, 7);
setColor(255);
fillRect(7, 7, 1, 1);
setThreshold(255, 255);
id = getImageID();
n = Command("four show=Masks");  Same(n, 121);
n = Command("show=Masks");       Same(n, 73);
// the class: FOUR_CONNECTED alone leaves the hole out, with INCLUDE_HOLES it is the
// command's four, and at 8-connectivity the two agree
n = Class("FOUR_CONNECTED");                  Same(n, 73);
n = Class("FOUR_CONNECTED + PA.INCLUDE_HOLES");  Same(n, 121);
n = Class("0");                                  Same(n, 73);
// two 15-pixel blocks touching at a corner: at four the command keeps both, the class one
newImage("corner", "8-bit black", 16, 16, 1);
setColor(255);
fillRect(2, 2, 3, 5);
fillRect(5, 7, 3, 5);
setThreshold(255, 255);
id = getImageID();
n = Command("four show=Masks");  Same(n, 30);
n = Class("FOUR_CONNECTED");     Same(n, 15);
function Command(options) {
	selectImage(id);
	run("Analyze Particles...", options);
	getRawStatistics(px, mean);
	close();
	return px * mean / 255;
}
function Class(flags) {
	selectImage(id);
	return eval("script", ""
		+ "var PA = Packages.ij.plugin.filter.ParticleAnalyzer; var FOUR_CONNECTED = PA.FOUR_CONNECTED;"
		+ "var pa = new PA(PA.SHOW_MASKS + " + flags + ", 0, new Packages.ij.measure.ResultsTable(), 0, 1e9);"
		+ "pa.setHideOutputImage(true); pa.analyze(Packages.ij.IJ.getImage());"
		+ "'' + pa.getOutputImage().getProcessor().getHistogram()[255];");
}

//// analyze-particles-add-keeps-a-particle-s-holes-inside-its-selection [display]
// a 60 x 60 square with a 6 x 6 hole, Include holes off; in batch mode the manager is no window
setBatchMode(true);
setOption("BlackBackground", true);
run("Options...", "iterations=1 count=1 black");
newImage("m", "8-bit black", 100, 100, 1);
makeRectangle(20, 20, 60, 60);
run("Set...", "value=255");
makeRectangle(47, 47, 6, 6);
run("Set...", "value=0");
run("Select None");
// the particle a size filter judges excludes its hole
roiManager("reset");
run("Analyze Particles...", "size=3565-Infinity pixel add");
n = roiManager("count");  Same(n, 0);
run("Analyze Particles...", "size=3564-3564 pixel add");
n = roiManager("count");  Same(n, 1);
// the selection added keeps it: the traced outer outline
roiManager("select", 0);
t = selectionType();      Same(t, 4);
getStatistics(area, mean);
Same(area, 3600);
inHole = Roi.contains(50, 50);
Same(inHole, 1);
pixels = round(area * mean / 255);
Same(pixels, 3564);
// a particle inside the hole is a selection of its own, inside the ring's
roiManager("reset");
run("Select None");
makeRectangle(49, 49, 2, 2);
run("Set...", "value=255");
run("Select None");
run("Analyze Particles...", "size=0-Infinity pixel add");
n = roiManager("count");  Same(n, 2);
roiManager("select", 1);
getSelectionBounds(x, y, w, h);
got = "" + x + "," + y + "," + w + "," + h;
Same(got, "49,49,2,2");
roiManager("select", 0);
inside = Roi.contains(49, 49);
Same(inside, 1);
roiManager("reset");

//// what-saveas-results-writes
// headers and row numbers saved, the defaults
q = eval("script", "Packages.ij.Prefs.dontSaveHeaders = false; Packages.ij.Prefs.dontSaveRowNumbers = false; '';");
// no display in Set Measurements, and no Measure: every row by setResult, a NaN, a column of numbers and a string
run("Set Measurements...", "area mean redirect=None decimal=3");
setResult("Label", 0, "a b_c");
setResult("Area", 0, 111);
setResult("Mean", 0, NaN);
setResult("Label", 1, "d");
setResult("Area", 1, "NA");
setResult("Mean", 1, 2);
setResult("Label", 2, "e");
setResult("Area", 2, 333);
setResult("Mean", 2, 3);
p = getDirectory("temp") + "ijmtest 11 results.csv";
saveAs("Results", p);
s = File.openAsString(p);
q = File.delete(p);
lines = split(s, "\n");
Same(lines[0], " ,Label,Area,Mean");
Same(lines[1], "1,a b_c,111,NaN");
Same(lines[2], "2,d,NA,2");
Same(lines[3], "3,e,333,3");
// LF line ends, not CRLF
cr = indexOf(s, fromCharCode(13));
Same(cr, -1);
// A table with no rows: with no Results window, no file, and a file already there left as it was;
// with one open, its heading line alone, written over that file. The window exists only with an
// ImageJ instance, and updateResults and Table.deleteRows open it, in batch mode too.
inst = eval("script", "'' + (Packages.ij.IJ.getInstance() != null);");
heading = "no file";
older = "older\n";
if (inst == "true") {
	heading = " ,Label,Area\n";
	older = heading;
}
// cleared, never shown
run("Clear Results");
if (isOpen("Results")) {
	selectWindow("Results");
	run("Close");
}
s = Saved(p, 0);                       Same(s, "no file");
s = Saved(p, 1);                       Same(s, "older\n");
// every row deleted
setResult("Label", 0, "a");
setResult("Area", 0, 1);
Table.deleteRows(0, 0);
Same(nResults, 0);
s = Saved(p, 0);                       Same(s, heading);
s = Saved(p, 1);                       Same(s, older);
// cleared once shown
setResult("Label", 0, "a");
setResult("Area", 0, 1);
updateResults();
run("Clear Results");
s = Saved(p, 1);                       Same(s, older);
// every row deleted in batch mode
was = is("Batch Mode");
setBatchMode(true);
setResult("Label", 0, "a");
setResult("Area", 0, 1);
updateResults();
Table.deleteRows(0, 0);
s = Saved(p, 1);                       Same(s, older);
if (!was) setBatchMode(false);
// saveAs("Results") to sPath, over the line "older" when sPre: what the file holds after, or "no file"
function Saved(sPath, sPre) {
	sQ = File.delete(sPath);
	if (sPre) File.saveString("older\n", sPath);
	saveAs("Results", sPath);
	sS = "no file";
	if (File.exists(sPath)) sS = File.openAsString(sPath);
	sQ = File.delete(sPath);
	return sS;
}

//// a-column-first-written-on-a-late-row-reads-0-on-every-earlier-row
// headers and row numbers saved, the defaults
q = eval("script", "Packages.ij.Prefs.dontSaveHeaders = false; Packages.ij.Prefs.dontSaveRowNumbers = false; '';");
for (i = 0; i < 3; i++) setResult("Always", i, 7);
setResult("Late", 2, 5);
v = getResult("Late", 0);
Same(v, 0);
v = getResult("Late", 1);
Same(v, 0);
// and on disk, 0 rather than blank
p = getDirectory("temp") + "ijmtest 11 late.csv";
saveAs("Results", p);
s = File.openAsString(p);
q = File.delete(p);
lines = split(s, "\n");
Same(lines[1], "1,7,0");

//// analyze-particles-clear-display-wipes-rows-built-by-setresult
setBatchMode(true);
newImage("blocks", "8-bit black", 100, 20, 1);
setColor(255);
fillRect(5, 5, 10, 10);
fillRect(25, 5, 10, 10);
fillRect(45, 5, 10, 10);
setThreshold(255, 255);
// one hand-written row, then three particles: three rows, the hand-written column gone
r = Wiped("clear display");
Same(r, "3 rows, Mine absent");
// clear is not what does it: any count into the system table, and Measure, empties a table of setResult rows alone
r = Wiped("display");
Same(r, "3 rows, Mine absent");
r = Wiped("show=Masks");
Same(r, "3 rows, Mine absent");
run("Clear Results");
setResult("Mine", 0, 42);
selectImage("blocks");
run("Measure");
r = Rows();
Same(r, "1 rows, Mine absent");
// with a Results window open, a count with neither clear nor display goes to a private table, and the row stays
inst = eval("script", "'' + (Packages.ij.IJ.getInstance() != null);");
if (inst == "true") {
	run("Clear Results");
	setResult("Mine", 0, 42);
	updateResults();
	selectImage("blocks");
	run("Analyze Particles...", "size=4-Infinity pixel");
	r = Rows();
	Same(r, "1 rows, Mine present");
}
// the control: after a measurement since the clear, a setResult row survives the next count
if (isOpen("Results")) close("Results");
run("Clear Results");
selectImage("blocks");
run("Measure");
setResult("Mine", 1, 42);
selectImage("blocks");
run("Analyze Particles...", "size=4-Infinity pixel display");
r = Rows();
Same(r, "5 rows, Mine present");
if (isOpen("Results")) close("Results");
// a fresh table, one setResult row, then a count with these options
function Wiped(opt) {
	if (isOpen("Results")) close("Results");
	run("Clear Results");
	setResult("Mine", 0, 42);
	selectImage("blocks");
	run("Analyze Particles...", "size=4-Infinity pixel " + opt);
	close("Mask of blocks");
	rows = Rows();
	return rows;
}
function Rows() {
	heads = String.getResultsHeadings;
	m = "absent";
	if (indexOf(heads, "Mine") >= 0) m = "present";
	return "" + nResults + " rows, Mine " + m;
}

//// run-clear-results-removes-the-label-column-and-getresultlabel-then-throws-a-java-exception
setResult("Label", 0, "x");
setResult("A", 0, 1);
s = getResultLabel(0);
Same(s, "x");
run("Clear Results");
// a Java exception, not a macro error: the interpreter records no message of its own
Fails('setResult("A", 0, 1); s = getResultLabel(0);', 'exception java.lang.IllegalArgumentException: "Label" column not found');
// writing a label first recreates the column, and it reads back exactly
run("Clear Results");
setResult("A", 0, 1);
setResult("Label", 0, "new label_1");
s = getResultLabel(0);
Same(s, "new label_1");
