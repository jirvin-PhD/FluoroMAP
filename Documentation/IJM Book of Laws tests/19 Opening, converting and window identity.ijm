// IJM Book of Laws tests: Opening, converting and window identity. One check per
// [TESTED] entry, named by the slug of its heading. The format and the
// assertions: run.ijm, lib.ijm.
//
// The Bio-Formats importer and exporter need a display, so the checks that
// call them are [display]. Every Bio-Formats import saves the options it used
// as the bioformats.* preferences, and the Windowless Importer's are the
// defaults; a check that changes one puts it back. A file a check writes is
// "ijmtest 19 ..." in the temp folder, and is deleted at its end.

//// run-bio-formats-importer-asks-only-when-its-option-string-does-not-name-the-file [display]
p = getDirectory("temp") + "ijmtest 19 importer.tif";
newImage("i", "16-bit black", 8, 6, 1);
setPixel(2, 3, 1234);
saveAs("Tiff", p);
close("*");
// every import saves its options as the preferences: keep them all, to put back
Prefs = "var f = new Packages.ij.Prefs().getClass().getDeclaredField('ijPrefs'); f.setAccessible(true);"
	+ "var all = f.get(null); var keys = all.keySet().toArray(); var mine = new java.util.Properties();"
	+ "for (var i = 0; i < keys.length; i++) if (String(keys[i]).indexOf('.bioformats.') == 0) mine.put(keys[i], all.get(keys[i]));";
q = eval("script", Prefs + "Packages.ij.IJ.setProperty('ijmtest.19', mine); 'kept';");
Same(q, "kept");
// Bio-Formats' first-use prompt, done, as in any installation that has imported before
q = call("ij.Prefs.set", "bioformats.firstTime", "false");
// a windowless preference, for all formats or for this file's reader, would keep it quiet too: off
q = call("ij.Prefs.set", "bioformats.windowless", "false");
q = call("ij.Prefs.set", "bioformats.windowless.TiffDelegate", "false");
s = Import(false, "open=[" + p + "]");  Same(s, "1 image, 1234, asked: ");
s = Import(true, "open=[" + p + "] autoscale color_mode=Default view=Hyperstack stack_order=XYCZT");
Same(s, "1 image, 1234, asked: ");
// the controls: with no file named, and with no option string at all, it asks
// for the file. Closing that window can cancel the macro, so each runs as one
// of its own, and should Watch miss the window it is closed within 20 s, not waited on
Guard = "var t = new java.lang.Thread(function () { while (true) { try { java.lang.Thread.sleep(20000); } catch (e) { return; }"
	+ " var ws = java.awt.Window.getWindows(); for (var i = 0; i < ws.length; i++) if (ws[i] instanceof java.awt.Dialog && ws[i].getTitle() == 'Open') ws[i].dispose(); } });"
	+ "t.setDaemon(true); t.start(); Packages.ij.IJ.setProperty('ijmtest.19.guard', t); '';";
q = eval("script", Guard);
// the Open window is closed unanswered: with Use JFileChooser off (Edit > Options >
// Input/Output, a preference), closing the native one makes the importer report
// an error, so the controls pin it on, and put it back after
jfc = eval("script", "'' + Packages.ij.Prefs.useJFileChooser;");
q = eval("script", "Packages.ij.Prefs.useJFileChooser = true; '';");
Watch("", "");
Runs('run("Bio-Formats Importer", "autoscale");');
w = Watched();
asked = startsWith(w, "Open");  Same(asked, 1);
n = nImages;  Same(n, 0);
Watch("", "");
Runs('run("Bio-Formats Importer");');
w = Watched();
asked = startsWith(w, "Open");  Same(asked, 1);
n = nImages;  Same(n, 0);
q = eval("script", "Packages.ij.Prefs.useJFileChooser = " + jfc + "; '';");
q = eval("script", "Packages.ij.IJ.getProperty('ijmtest.19.guard').interrupt(); Packages.ij.IJ.setProperty('ijmtest.19.guard', null); '';");
q = eval("script", Prefs + "for (var i = 0; i < keys.length; i++) if (String(keys[i]).indexOf('.bioformats.') == 0) all.remove(keys[i]);"
	+ "all.putAll(Packages.ij.IJ.getProperty('ijmtest.19')); Packages.ij.IJ.setProperty('ijmtest.19', null); 'put back';");
Same(q, "put back");
q = File.delete(p);
function Import(batch, options) {
	setBatchMode(batch);
	Watch("", "");
	run("Bio-Formats Importer", options);
	seen = Watched();
	res = "" + nImages + " image, " + getPixel(2, 3) + ", asked: " + seen;
	// with no ImageJ instance an image opened out of batch mode is still a
	// batch-mode image, which close("*") reaches only in batch mode
	setBatchMode(true);
	close("*");
	return res;
}

//// open-on-a-native-file-is-bio-formats-with-no-option-pinned-and-it-asks-unless-a-windowless-preference-is-set [display]
// ICS: a format ImageJ has no reader of its own for
p = getDirectory("temp") + "ijmtest 19 native.ics";
newImage("n", "16-bit ramp", 64, 48, 2, 3, 1);
for (s = 1; s <= nSlices; s++) { setSlice(s); run("Add...", "value=" + (100 * s) + " slice"); }
run("Bio-Formats Exporter", "save=[" + p + "] compression=Uncompressed");
close();
was = call("ij.Prefs.get", "bioformats.windowless", "false");
wasIcs = call("ij.Prefs.get", "bioformats.windowless.ICS", "false");
wasA = call("ij.Prefs.get", "bioformats.autoscale", "true");
// the Windowless Importer's image; it saves bioformats.windowless as true
q = call("ij.Prefs.set", "bioformats.windowless", "false");
run("Bio-Formats Windowless Importer", "open=[" + p + "]");
b = Describe();
close();
now = call("ij.Prefs.get", "bioformats.windowless", "unset");
Same(now, "true");
// with both windowless preferences false, open() asks, and opens the same image
q = call("ij.Prefs.set", "bioformats.windowless", "false");
q = call("ij.Prefs.set", "bioformats.windowless.ICS", "false");
Watch("Bio-Formats", "OK");
open(p);
w = Watched();
a = Describe();
close();
Same(a, b);
asked = indexOf(w, "Bio-Formats Import Options") >= 0;
Same(asked, 1);
// with either one true, it does not ask
q = call("ij.Prefs.set", "bioformats.windowless.ICS", "true");
Watch("", "OK");
open(p);
w = Watched();
close("*");
Same(w, "");
q = call("ij.Prefs.set", "bioformats.windowless", "true");
q = call("ij.Prefs.set", "bioformats.windowless.ICS", "false");
Watch("", "OK");
open(p);
w = Watched();
close("*");
Same(w, "");
// nothing is pinned: a preference set just before open() decides
q = call("ij.Prefs.set", "bioformats.splitWindows", "true");
open(p);
n = nImages;
close("*");
q = call("ij.Prefs.set", "bioformats.splitWindows", "false");
Same(n, 2);
q = call("ij.Prefs.set", "bioformats.autoscale", "false");
open(p);
getMinAndMax(lo, hi);
close("*");
Same(hi, 65535);
q = call("ij.Prefs.set", "bioformats.autoscale", wasA);
q = call("ij.Prefs.set", "bioformats.windowless", was);
q = call("ij.Prefs.set", "bioformats.windowless.ICS", wasIcs);
q = File.delete(p);
function Describe() {
	getDimensions(w, h, c, z, t);
	d = "" + w + "x" + h + " c" + c + " z" + z + " t" + t + " " + bitDepth() + "-bit";
	for (k = 1; k <= c; k++) {
		Stack.setPosition(k, 2, 1);
		getMinAndMax(lo, hi);
		getRawStatistics(n, mean);
		d = d + "; " + getMetadata("Label") + " " + lo + ".." + hi + " mean " + d2s(mean, 3);
	}
	return d;
}

//// the-windowless-importer-ignores-its-option-string-and-the-saved-preferences-and-saves-its-own-over-them [display]
// the entry's route, the Windowless Importer, on two channels whose data span 1000..3000
p = getDirectory("temp") + "ijmtest 19 prefs.tif";
newImage("p", "16-bit black", 32, 32, 2, 1, 1);
run("Set...", "value=1000 stack");
makeRectangle(16, 0, 16, 32);
run("Set...", "value=3000 stack");
run("Select None");
saveAs("Tiff", p);
close();
wasA = call("ij.Prefs.get", "bioformats.autoscale", "true");
wasS = call("ij.Prefs.get", "bioformats.splitWindows", "false");
Wl = "Bio-Formats Windowless Importer";
// its option string changes nothing
r = Range(Wl, " autoscale=false");  Same(r, "1000..3000");
run(Wl, "open=[" + p + "] split_channels");
named = "split_channels named: " + nImages + " images";
close("*");
Same(named, "split_channels named: 1 images");
// nor do the preferences
q = call("ij.Prefs.set", "bioformats.autoscale", "false");
q = call("ij.Prefs.set", "bioformats.splitWindows", "true");
run(Wl, "open=[" + p + "]");
getMinAndMax(lo, hi);
s = "" + nImages + " images, " + lo + ".." + hi;
close("*");
Same(s, "1 images, 1000..3000");
// and it saves its own over them
a = call("ij.Prefs.get", "bioformats.autoscale", "unset");
sp = call("ij.Prefs.get", "bioformats.splitWindows", "unset");
s = "autoscale " + a + ", splitWindows " + sp;
Same(s, "autoscale true, splitWindows false");
// controls: the plain Importer reads its option string, so autoscale left out is off, and split_channels splits
Watch("Bio-Formats", "OK");
r = Range("Bio-Formats Importer", "");  Same(r, "0..65535");
run("Bio-Formats Importer", "open=[" + p + "] autoscale split_channels");
q = Watched();
n = nImages;
close("*");
Same(n, 2);
q = call("ij.Prefs.set", "bioformats.autoscale", wasA);
q = call("ij.Prefs.set", "bioformats.splitWindows", wasS);
q = File.delete(p);
function Range(how, extra) {
	run(how, "open=[" + p + "]" + extra);
	getMinAndMax(lo, hi);
	close();
	return "" + lo + ".." + hi;
}

//// bio-formats-exporter-is-about-4-slower-than-saveas-tiff [display]
d = getDirectory("temp");
pt = d + "ijmtest 19 saveAs.tif";
pe = d + "ijmtest 19 exporter.tif";
// the entry's image size, each channel its own values, and each writer at its best of three
setBatchMode(true);
newImage("x", "16-bit ramp", 2464, 2056, 3, 1, 1);
for (c = 1; c <= 3; c++) { setSlice(c); run("Add...", "value=" + (1000 * c) + " slice"); }
tS = 1e9;
tE = 1e9;
Watch("", "");
for (k = 0; k < 3; k++) {
	t0 = getTime();
	saveAs("Tiff", pt);
	t1 = getTime();
	run("Bio-Formats Exporter", "save=[" + pe + "] compression=Uncompressed");
	tS = minOf(tS, t1 - t0);
	tE = minOf(tE, getTime() - t1);
}
w = Watched();
asked = "the Exporter asked: " + w;
Same(asked, "the Exporter asked: ");
close("*");
// the same pixels
open(pt);
a = getTitle();
open(pe);
b = getTitle();
imageCalculator("Difference create stack", a, b);
Stack.getStatistics(n, mean, min, max);
Same(max, 0);
// about 4 times slower, at half that
s = "the Exporter at least 2x slower";
if (tE < 2 * tS) s = "the Exporter " + d2s(tE / tS, 1) + "x slower";
Same(s, "the Exporter at least 2x slower");
q = File.delete(pt);
q = File.delete(pe);

//// the-imagej-bio-formats-importer-has-no-reader-cache
// which classes a script reaches: bfconvert's is not shipped
Has = "var names = ['loci.formats.ImageReader', 'loci.formats.ImageWriter', 'loci.formats.Memoizer', 'loci.formats.tools.ImageConverter'];"
	+ "var s = ''; for (var i = 0; i < names.length; i++) { var how = 'present';"
	+ " try { java.lang.Class.forName(names[i], false, Packages.ij.IJ.getClassLoader()); } catch (e) { how = 'absent'; }"
	+ " s += names[i].substring(13) + ' ' + how + ', '; } s;";
r = eval("script", Has);
Same(r, "ImageReader present, ImageWriter present, Memoizer present, tools.ImageConverter absent, ");
// a cached reader, built from eval("script"): the second open is read from the memo it wrote
p = getDirectory("temp") + "ijmtest 19 memo.tif";
newImage("i", "16-bit black", 8, 6, 1);
saveAs("Tiff", p);
close("*");
q = call("java.lang.System.setProperty", "ijmtest.19", p);
Memo = "var p = String(java.lang.System.getProperty('ijmtest.19')); var s = '';"
	+ "for (var k = 0; k < 2; k++) { var m = new Packages.loci.formats.Memoizer(new Packages.loci.formats.ImageReader(), 0);"
	+ " m.setId(p); s += m.getSizeX() + ' wide, from the memo ' + m.isLoadedFromMemo() + '; '; m.close(); }"
	+ "var f = new Packages.loci.formats.Memoizer(new Packages.loci.formats.ImageReader(), 0).getMemoFile(p);"
	+ "s + 'memo ' + (f != null && f['delete']());";
r = eval("script", Memo);
Same(r, "8 wide, from the memo false; 8 wide, from the memo true; memo true");
q = File.delete(p);

//// a-tiff-saved-from-a-bio-formats-import-keeps-the-file-s-original-metadata-as-its-info-text-and-no-ome-field [display]
// a .fake file: its .ini's [GlobalMetadata] is original metadata, and its [series_0] keys are OME only
setBatchMode(true);
d = getDirectory("temp");
fk = d + "ijmtest 19 fake&sizeC=2&sizeZ=3.fake";
p = d + "ijmtest 19 info.tif";
File.saveString("", fk);
ini = "[GlobalMetadata]\nScope|Objective|Name = Plan 40x/1.3 Oil\nEmpty|Key = \nZeta = last\nAlpha = first\n\n"
	+ "[series_0]\nChannelName_0 = DAPI\nChannelEmissionWavelength_0 = 461\nExposureTime_0 = 0.25\nExposureTimeUnit_0 = s\n";
File.saveString(ini, fk + ".ini");
// the OME channel name, emission, plane exposure and one global key, as Bio-Formats reads the file named by ijmtest.19
Ome = "var P = String(java.lang.System.getProperty('ijmtest.19'));"
	+ "var r = new Packages.loci.formats.ImageReader(); var m = Packages.loci.formats.MetadataTools.createOMEXMLMetadata();"
	+ "r.setMetadataStore(m); r.setId(P); var w = m.getChannelEmissionWavelength(0, 0);"
	+ "var x = m.getPlaneCount(0) > 0 ? m.getPlaneExposureTime(0, 0) : null;"
	+ "var s = m.getChannelName(0, 0) + ' ' + (w == null ? 'null' : w.value().intValue()) + ' '"
	+ " + (x == null ? 'none' : x.value().doubleValue()) + ' ' + r.getGlobalMetadata().get('Scope|Objective|Name');"
	+ "r.close(); s;";
q = call("java.lang.System.setProperty", "ijmtest.19", fk);
r = eval("script", Ome);                 Same(r, "DAPI 461 0.25 Plan 40x/1.3 Oil");
run("Bio-Formats Windowless Importer", "open=[" + fk + "]");
info = getMetadata("Info");
// Bio-Formats' own keys first, each with a leading space, then the original keys sorted, Location among them
lines = split(info, "\n");
kinds = "";
keys = "";
for (i = 0; i < lines.length; i++) {
	if (startsWith(lines[i], " ")) kinds = kinds + "c";
	else {
		kinds = kinds + "o";
		j = indexOf(lines[i], " = ");
		if (j > 0) keys = keys + substring(lines[i], 0, j) + ";";
	}
}
ok = matches(kinds, "c+o+");             Same(ok, 1);
Same(keys, "Alpha;Location;Scope|Objective|Name;Zeta;");
// the empty value is dropped, and the OME-only facts are not in Info
k = indexOf(info, "Empty|Key");          Same(k, -1);
k = indexOf(info, "DAPI");               Same(k, -1);
k = indexOf(info, "Exposure");           Same(k, -1);
// saveAs Tiff keeps the text whole, and Bio-Formats finds the keys in the TIFF and no OME
saveAs("Tiff", p);
close("*");
open(p);
info2 = getMetadata("Info");
close("*");
Same(info2, info);
q = call("java.lang.System.setProperty", "ijmtest.19", p);
r = eval("script", Ome);                 Same(r, "null null none Plan 40x/1.3 Oil");
// the file's bytes: big-endian, and the text is UTF-16, so its ASCII form is not there
Bytes = "var b = java.nio.file.Files.readAllBytes(java.nio.file.Paths.get(String(java.lang.System.getProperty('ijmtest.19'))));"
	+ "var s = new java.lang.String(b, 'ISO-8859-1');"
	+ "s.substring(0, 2) + ' ' + s.indexOf('Plan 40x') + ' ' + (s.indexOf('P\\u0000l\\u0000a\\u0000n\\u0000 \\u00004\\u00000\\u0000x') > 0);";
r = eval("script", Bytes);               Same(r, "MM -1 true");
q = File.delete(p);
q = File.delete(fk);
q = File.delete(fk + ".ini");

//// a-slice-label-belongs-to-a-c-z-t-plane-not-to-a-channel
newImage("h", "8-bit black", 8, 8, 2, 3, 1);
Stack.setPosition(1, 2, 1);
Stack.setChannel(2);
setMetadata("Label", "GFP");
Stack.setPosition(2, 2, 1);  a = getMetadata("Label");  Same(a, "GFP");
Stack.setPosition(2, 1, 1);  a = getMetadata("Label");  Same(a, "");
Stack.setPosition(2, 3, 1);  a = getMetadata("Label");  Same(a, "");
// a channel is labelled by a loop over its planes
for (z = 1; z <= 3; z++) {
	Stack.setPosition(2, z, 1);
	setMetadata("Label", "GFP");
}
Stack.setPosition(2, 3, 1);  a = getMetadata("Label");  Same(a, "GFP");
Stack.setPosition(1, 3, 1);  a = getMetadata("Label");  Same(a, "");

//// z-project-drops-every-slice-label-the-other-common-operations-keep-them
// a c x z x t hyperstack, each plane labelled by its position
All = "c1z1t1 c2z1t1 c1z2t1 c2z2t1 c1z1t2 c2z1t2 c1z2t2 c2z2t2";
newImage("src", "8-bit black", 8, 8, 2, 2, 2);
for (k = 1; k <= nSlices; k++) {
	setSlice(k);
	Stack.getPosition(c, z, t);
	setMetadata("Label", "c" + c + "z" + z + "t" + t);
}
p = getDirectory("temp") + "ijmtest 19 labels.tif";
saveAs("Tiff", p);
close();
open(p);
id = getImageID();
s = Labels();  Same(s, All);
run("Duplicate...", "duplicate");
s = Labels();  Same(s, All);
run("Subtract Background...", "rolling=5 stack");
run("Gaussian Blur...", "sigma=1 stack");
s = Labels();  Same(s, All);
selectImage(id);
run("Duplicate...", "title=ch2 duplicate channels=2");
s = Labels();  Same(s, "c2z1t1 c2z2t1 c2z1t2 c2z2t2");
selectImage(id);
run("Duplicate...", "duplicate slices=2");
s = Labels();  Same(s, "c1z2t1 c2z2t1 c1z2t2 c2z2t2");
selectImage(id);
run("Duplicate...", "title=ch1 duplicate channels=1");
// slot 3, compacted to channel 2, keeps its source's labels
run("Merge Channels...", "c1=[ch1] c3=[ch2] create");
s = Labels();  Same(s, All);
selectImage(id);
run("Z Project...", "projection=[Max Intensity]");
s = Labels();  Same(s, "- -");
selectImage(id);
run("Z Project...", "projection=[Average Intensity] all");
s = Labels();  Same(s, "- - - -");
// a single plane keeps its label through a TIFF round trip
newImage("one", "8-bit black", 8, 8, 1);
setMetadata("Label", "only");
saveAs("Tiff", p);
close();
open(p);
s = Labels();  Same(s, "only");
q = File.delete(p);
function Labels() {
	ls = "";
	for (i = 1; i <= nSlices; i++) {
		setSlice(i);
		lab = getMetadata("Label");
		if (lab == "") lab = "-";
		if (i > 1) ls = ls + " ";
		ls = ls + lab;
	}
	return ls;
}

//// test-labeled-by-my-code-by-an-exact-match-bio-formats-writes-labels-of-its-own [display]
p = getDirectory("temp") + "ijmtest 19 bf labels.tif";
newImage("u", "8-bit black", 8, 8, 2, 3, 1);
saveAs("Tiff", p);
close();
// written with no labels, and ImageJ's own reader finds none
open(p);
Stack.setPosition(2, 3, 1);
a = getMetadata("Label");
close();
Same(a, "");
run("Bio-Formats Windowless Importer", "open=[" + p + "]");
Stack.setPosition(2, 3, 1);
a = getMetadata("Label");
Same(a, "c:2/2 z:3/3 - ijmtest 19 bf labels.tif");
q = File.delete(p);

//// merge-channels-with-non-contiguous-slots-inserts-no-blank-channels
newImage("A", "8-bit black", 8, 8, 1);
run("Set...", "value=10");
newImage("B", "8-bit black", 8, 8, 1);
run("Set...", "value=30");
run("Merge Channels...", "c3=[A] c1=[B] create");
getDimensions(w, h, c, z, t);
Same(c, 2);
// the order is the slots' rank, not the order they are written in
Stack.setChannel(1);  v = getPixel(0, 0);  Same(v, 30);
Stack.setChannel(2);  v = getPixel(0, 0);  Same(v, 10);

//// a-single-slot-merge-channels-produces-no-composite
newImage("A", "8-bit black", 8, 8, 1);
newImage("B", "8-bit black", 8, 8, 1);
run("Merge Channels...", "c1=[A] create");
s = Titles();  Same(s, "A B");
// so a rename meant for the result names the image that was active
rename("merged");
s = Titles();  Same(s, "A merged");
// a slot from c4 on makes any merge a composite: still nothing
run("Merge Channels...", "c4=[A]");
s = Titles();  Same(s, "A merged");
// without create, one of slots c1 to c3 makes an RGB image and closes its source
run("Merge Channels...", "c2=[A]");
s = Titles();  Same(s, "merged RGB");
// the control: two slots make the composite, and close their sources
newImage("C", "8-bit black", 8, 8, 1);
run("Merge Channels...", "c1=[merged] c2=[C] create");
s = Titles();  Same(s, "RGB Composite");
function Titles() {
	ts = getList("image.titles");
	tj = "";
	for (i = 0; i < ts.length; i++) {
		if (i > 0) tj = tj + " ";
		tj = tj + ts[i];
	}
	return tj;
}

//// the-merge-result-is-named-composite-for-a-z-stack-and-merged-for-a-time-series
newImage("Z1", "8-bit black", 8, 8, 1, 4, 1);
newImage("Z2", "8-bit black", 8, 8, 1, 4, 1);
run("Merge Channels...", "c1=[Z1] c2=[Z2] create");
s = getTitle();
Same(s, "Composite");
getDimensions(w, h, c, z, t);
s = "" + c + " " + z + " " + t;
Same(s, "2 4 1");
close("*");
newImage("T1", "8-bit black", 8, 8, 1, 1, 4);
newImage("T2", "8-bit black", 8, 8, 1, 1, 4);
run("Merge Channels...", "c1=[T1] c2=[T2] create");
titles = getList("image.titles");
n = titles.length;
Same(n, 1);
Same(titles[0], "Merged");
getDimensions(w, h, c, z, t);
s = "" + c + " " + z + " " + t;
Same(s, "2 1 4");
ok = isOpen("Composite");
Same(ok, 0);

//// a-cn-slot-sets-the-channel-color-only-when-every-source-is-grayscale
Merge7 = "c1=[A] c2=[B] c3=[C] c4=[D] c5=[E] c6=[F] c7=[G] create";
Src("A"); Src("B"); Src("C"); Src("D"); Src("E"); Src("F"); Src("G");
run("Merge Channels...", Merge7);
s = Colors();  Same(s, "Red Green Blue Grays Cyan Magenta Yellow");
close("*");
Src("A"); Src("B"); Src("C");
run("Magenta");
run("Merge Channels...", "c1=[A] c2=[B] c3=[C] create");
s = Colors();  Same(s, "Grays Grays Magenta");
close("*");
Src("A");
run("Magenta");
Src("B"); Src("C");
run("Merge Channels...", "c1=[A] c2=[B] c3=[C] create");
s = Colors();  Same(s, "Magenta Grays Grays");
// a linear ramp to the color is the built-in LUT, entry for entry
run("Magenta");
getLut(r1, g1, b1);
off = 0;
for (i = 0; i < 256; i++) {
	if (r1[i] != (i * 255) / 255) off++;
	if (g1[i] != 0) off++;
	if (b1[i] != (i * 255) / 255) off++;
}
Same(off, 0);
function Src(title) {
	newImage(title, "8-bit ramp", 16, 4, 1);
}
function Colors() {
	names = newArray("Red", "Green", "Blue", "Grays", "Cyan", "Magenta", "Yellow");
	tops = newArray("255,0,0", "0,255,0", "0,0,255", "255,255,255", "0,255,255", "255,0,255", "255,255,0");
	getDimensions(w, h, c, z, t);
	cs = "";
	for (k = 1; k <= c; k++) {
		Stack.setChannel(k);
		getLut(r, g, b);
		top = "" + r[255] + "," + g[255] + "," + b[255];
		for (j = 0; j < tops.length; j++) {
			if (top == tops[j]) top = names[j];
		}
		if (k > 1) cs = cs + " ";
		cs = cs + top;
	}
	return cs;
}

//// split-channels-hands-each-channel-the-composite-s-own-planes-with-its-lut-and-range-and-closes-the-composite
newImage("sp", "16-bit composite-mode ramp", 16, 12, 3, 2, 2);
Stack.setChannel(1);
run("Green");
setMinAndMax(10, 20000);
Stack.setChannel(2);
run("Magenta");
setMinAndMax(20, 30000);
Stack.setChannel(3);
run("Grays");
setMinAndMax(30, 40000);
id = getImageID();
q = eval("script", "var imp = Packages.ij.IJ.getImage(); Packages.java.lang.System.getProperties().put('ijt.split.px', imp.getStack().getPixels(imp.getStackIndex(2, 2, 2))); 'kept';");
run("Split Channels");
x = isOpen(id);                           Same(x, 0);
selectImage("C2-sp");
n = nSlices;                              Same(n, 4);
getMinAndMax(lo, hi);
s = "" + lo + " " + hi;                  Same(s, "20 30000");
getLut(r, g, b);
s = "" + r[255] + " " + g[255] + " " + b[255];  Same(s, "255 0 255");
// the same array, not a copy of it
s = eval("script", "var imp = Packages.ij.IJ.getImage(); var p = Packages.java.lang.System.getProperties(); var w = p.get('ijt.split.px'); p.remove('ijt.split.px'); '' + (imp.getStack().getPixels(imp.getStackIndex(1, 2, 2)) === w);");
Same(s, "true");
close("*");
// in grayscale mode each channel is grey, with its own range
newImage("sg", "16-bit composite-mode ramp", 16, 12, 2, 1, 1);
Stack.setChannel(1);
run("Green");
setMinAndMax(10, 20000);
Stack.setChannel(2);
run("Magenta");
setMinAndMax(20, 30000);
Stack.setDisplayMode("grayscale");
run("Split Channels");
selectImage("C2-sg");
getMinAndMax(lo, hi);
s = "" + lo + " " + hi;                  Same(s, "20 30000");
getLut(r, g, b);
s = "" + r[255] + " " + g[255] + " " + b[255];  Same(s, "255 255 255");
close("*");

//// a-channel-lut-survives-saving-projection-and-duplication-run-rgb-color-bakes-it-in
newImage("m", "8-bit black", 8, 8, 2, 3, 1);
Stack.setDisplayMode("composite");
for (z = 1; z <= 3; z++) {
	Stack.setPosition(2, z, 1);
	run("Set...", "value=200 slice");
}
Stack.setChannel(1);
run("Grays");
setMinAndMax(0, 255);
Stack.setChannel(2);
run("Magenta");
setMinAndMax(0, 255);
p = getDirectory("temp") + "ijmtest 19 lut.tif";
saveAs("Tiff", p);
close();
open(p);
id = getImageID();
Stack.setChannel(2);  s = Top();  Same(s, "255,0,255");
run("Duplicate...", "duplicate channels=2");
s = Top();  Same(s, "255,0,255");
selectImage(id);
run("Z Project...", "projection=[Average Intensity]");
Stack.setChannel(2);  s = Top();  Same(s, "255,0,255");
selectImage(id);
run("Z Project...", "projection=[Max Intensity]");
Stack.setChannel(2);  s = Top();  Same(s, "255,0,255");
// on the projection: RGB Color on a z stack opens a dialog first
run("RGB Color");
v = getPixel(0, 0);
s = "" + ((v >> 16) & 255) + "," + ((v >> 8) & 255) + "," + (v & 255);
Same(s, "200,0,200");
q = File.delete(p);
function Top() {
	getLut(r, g, b);
	return "" + r[255] + "," + g[255] + "," + b[255];
}

//// run-rgb-color-converts-a-plain-image-in-place-and-makes-a-new-window-from-any-composite
// a multi-channel composite: a new window, and the source untouched
newImage("multi", "8-bit black", 8, 8, 2, 1, 1);
s = ToRGB();           Same(s, "converted into a new window, multi (RGB)");
selectImage("multi");
bd = bitDepth();       Same(bd, 8);
close("*");
// a plain image: converted in place
newImage("plain", "8-bit black", 8, 8, 1);
s = ToRGB();           Same(s, "converted in place");
// a one-channel composite: a new window too, and the source untouched
newImage("one", "8-bit black", 8, 8, 1);
run("Make Composite", "display=Composite");
ok = is("composite");  Same(ok, 1);
s = ToRGB();           Same(s, "converted into a new window, one (RGB)");
selectImage("one");
s = "" + bitDepth() + "-bit, composite " + is("composite");
Same(s, "8-bit, composite 1");
// a composite with z planes asks first (not headless, where the dialog could not show)
hl = eval("script", "'' + Packages.java.awt.GraphicsEnvironment.isHeadless();");
if (hl == "false") {
	close("*");
	newImage("zs", "8-bit black", 8, 8, 2, 3, 1);
	Watch("", "");
	run("RGB Color");
	w = Watched();
	asked = startsWith(w, "Convert to RGB");
	Same(asked, 1);
}
function ToRGB() {
	id = getImageID();
	run("RGB Color");
	how = "converted into a new window, " + getTitle();
	if (getImageID() == id) how = "converted in place";
	if (bitDepth() != 24) how = "not converted";
	return how;
}

//// image-properties
// Property.set keeps named text on the image, not on a plane
newImage("p", "8-bit black", 8, 8, 2, 1, 3);
id = getImageID();
v = Property.get("ijt.absent");        Same(v, "");
x = Property.getNumber("ijt.absent");  Same(x, NaN);
Property.set("ijt.n", "84,85,83");
x = Property.getNumber("ijt.n");       Same(x, NaN);
Property.set("ijt.n", "12.5");
x = Property.getNumber("ijt.n");       Same(x, 12.5);
Property.set("ijt.zero", "0");
Property.set("ijt.gone", "x");
Property.set("ijt.gone", "");
s = Property.getList();
k = indexOf(s, "ijt.gone");            Same(k, -1);
values = "100";
for (i = 1; i < 2000; i++) values = values + "," + (100 + i % 900);
Property.set("ijt.a.b.c", values);
Stack.setPosition(2, 1, 3);
v = Property.get("ijt.a.b.c");         Same(v, values);
n = lengthOf(v);                       Same(n, 7999);
v = Property.get("ijt.zero");          Same(v, "0");
Fails('newImage("t", "8-bit", 4, 4, 1); Property.set("k", "v"); function G(v) { return v; } x = G(Property.get("k"));', "Numeric return value expected");
// Duplicate, with a traced selection and as one channel, an overlay entry and Select None keep them
selectImage(id);
makePolygon(1, 1, 6, 1, 3, 6);
run("Duplicate...", "duplicate");
v = Property.get("ijt.zero");          Same(v, "0");
selectImage(id);
run("Select None");
run("Duplicate...", "duplicate channels=2");
v = Property.get("ijt.a.b.c");         Same(v, values);
selectImage(id);
makeRectangle(1, 1, 3, 3);
run("Add Selection...");
run("Select None");
v = Property.get("ijt.zero");          Same(v, "0");
// Duplicate adds UniqueName, true, to the copy of an image that is neither a
// hyperstack nor a composite, and never to the source; a TIFF keeps it
selectImage(id);
run("Duplicate...", "duplicate");
v = Property.get("UniqueName");        Same(v, "");
newImage("u", "8-bit black", 8, 8, 1, 1, 3);
run("Duplicate...", "duplicate");
v = Property.get("UniqueName");        Same(v, "true");
q = getDirectory("temp") + "ijmtest 21 unique.tif";
saveAs("Tiff", q);
close();
open(q);
v = Property.get("UniqueName");        Same(v, "true");
close();
ok = File.delete(q);
selectImage("u");
v = Property.get("UniqueName");        Same(v, "");
newImage("u1", "8-bit black", 8, 8, 1);
run("Duplicate...", "title=u2");
v = Property.get("UniqueName");        Same(v, "true");
newImage("u3", "8-bit black", 8, 8, 1, 4, 3);
run("Duplicate...", "duplicate");
v = Property.get("UniqueName");        Same(v, "");
newImage("u4", "8-bit color-mode black", 8, 8, 2, 1, 1);
run("Duplicate...", "duplicate");
v = Property.get("UniqueName");        Same(v, "");
close("u*");
// a TIFF round trip keeps them; IJ.openImage keeps them and the slice labels;
// IJ.openVirtual and Bio-Formats drop them, and the TIFF header still holds them
setMetadata("Label", "lab6");
p = getDirectory("temp") + "ijmtest 21 props.tif";
saveAs("Tiff", p);
open(p);
v = Property.get("ijt.a.b.c");         Same(v, values);
q = call("java.lang.System.setProperty", "ijmtest.p", p);
s = eval("script", ""
	+ "var P = Packages.java.lang.System.getProperty('ijmtest.p'); var IJ = Packages.ij.IJ;"
	+ "var a = IJ.openImage(P); var b = IJ.openVirtual(P);"
	+ "var o = new Packages.loci.plugins['in'].ImporterOptions(); o.loadOptions(); o.setId(P);"
	+ "var c = Packages.loci.plugins.BF.openImagePlus(o)[0];"
	+ "var f = Packages.ij.io.Opener.getTiffFileInfo(P)[0].properties; var h = '';"
	+ "for (var i = 0; i < f.length; i++) h += f[i] + ';';"
	+ "[String(a.getProp('ijt.zero')), String(a.getStack().getSliceLabel(6)), String(b.getProp('ijt.zero')),"
	+ " String(b.getStack().getSliceLabel(6)), String(c.getProp('ijt.zero')), String(c.getInfoProperty()).indexOf('ijt.zero') < 0,"
	+ " h.indexOf('ijt.zero;0;') >= 0].join(' ');");
Same(s, "0 lab6 null lab6 null true true");
close("*");
// TIFF Virtual Stack, the same opener, keeps the Info text, the calibration and a composite's mode, LUTs and ranges
newImage("v", "16-bit color-mode ramp", 16, 12, 2, 3, 1);
run("Properties...", "pixel_width=0.25 pixel_height=0.25 voxel_depth=0.5 unit=micron");
Stack.setChannel(1);
run("Green");
setMinAndMax(100, 30000);
Stack.setChannel(2);
run("Magenta");
setMinAndMax(200, 40000);
setMetadata("Info", "Alpha = 1");
Property.set("ijt.k", "v");
saveAs("Tiff", p);
close();
run("TIFF Virtual Stack...", "open=[" + p + "]");
x = is("Virtual Stack");               Same(x, 1);
v = getMetadata("Info");               Same(v, "Alpha = 1");
v = Property.get("ijt.k");             Same(v, "");
getPixelSize(vu, vw, vh);
getVoxelSize(vw2, vh2, vd, vu2);
s = "" + vw + " " + vu + " " + vd;     Same(s, "0.25 microns 0.5");
Stack.getDisplayMode(m);               Same(m, "color");
Stack.setChannel(2);
getMinAndMax(lo, hi);
s = "" + lo + " " + hi;                Same(s, "200 40000");
getLut(r, g, b);
s = "" + r[255] + " " + g[255] + " " + b[255];  Same(s, "255 0 255");
close();
// on a single plane, any property costs the slice label, in either order; a Duplicate keeps both
newImage("one", "8-bit black", 8, 8, 1);
setMetadata("Label", "lab");
Property.set("ijt.k", "v");
s = RoundTrip(p);                      Same(s, "|v");
newImage("one", "8-bit black", 8, 8, 1);
Property.set("ijt.k", "v");
setMetadata("Label", "lab");
s = RoundTrip(p);                      Same(s, "|v");
newImage("one", "8-bit black", 8, 8, 1);
setMetadata("Label", "lab");
Property.set("ijt.k", "v");
makeRectangle(0, 0, 4, 4);
run("Duplicate...", "title=crop");
s = RoundTrip(p);                      Same(s, "lab|v");
// Property.setList drops a one-plane copy's Slice_Label, and a ZIP or a TIFF then
// opens with no label; Property.set("Slice_Label", ...) puts it back, setMetadata
// and a Duplicate do not
pz = getDirectory("temp") + "ijmtest 21 props.zip";
newImage("ser", "8-bit black", 8, 8, 1, 1, 4);
for (i = 1; i <= 4; i++) {
	setSlice(i);
	setMetadata("Label", "Channel1");
}
Property.set("ijt.k", "v");
sid = getImageID();
sl = Property.getList();
OnePlaneOf(sid, sl, "");
v = Property.get("Slice_Label");       Same(v, "");
v = getInfo("slice.label");            Same(v, "");
v = getMetadata("Label");              Same(v, "");
s = RoundTrip(p);                      Same(s, "|v");
OnePlaneOf(sid, sl, "");
s = RoundZip(pz);                      Same(s, "|v");
// a label read before the setList still reads after it, and the save loses it all the same
OnePlaneOf(sid, sl, "read");
v = getMetadata("Label");              Same(v, "Channel1");
v = Property.get("Slice_Label");       Same(v, "");
s = RoundZip(pz);                      Same(s, "|v");
OnePlaneOf(sid, sl, "Slice_Label");
v = getMetadata("Label");              Same(v, "Channel1");
s = RoundTrip(p);                      Same(s, "Channel1|v");
OnePlaneOf(sid, sl, "Slice_Label");
s = RoundZip(pz);                      Same(s, "Channel1|v");
OnePlaneOf(sid, sl, "setMetadata");
v = getMetadata("Label");              Same(v, "Channel1");
s = RoundZip(pz);                      Same(s, "|v");
OnePlaneOf(sid, sl, "Duplicate");
s = RoundZip(pz);                      Same(s, "|v");
// with an Info note and no Slice_Label the label is the title, a line break and the note
selectImage(sid);
setMetadata("Info", "a note");
sl = Property.getList();
OnePlaneOf(sid, sl, "");
v = getMetadata("Label");              Same(v, "fr\na note");
s = RoundZip(pz);                      Same(s, "ijmtest 21 props.tif\na note|v");
OnePlaneOf(sid, sl, "Slice_Label");
s = RoundTrip(p);                      Same(s, "Channel1|v");
OnePlaneOf(sid, sl, "Slice_Label");
s = RoundZip(pz);                      Same(s, "Channel1|v");
close("*");
// the plane's label reads in memory, Slice_Label once opened
newImage("one", "8-bit black", 8, 8, 1);
setMetadata("Label", "plane");
Property.set("Slice_Label", "prop");
Property.set("ijt.k", "v");
v = getMetadata("Label");              Same(v, "plane");
s = RoundZip(pz);                      Same(s, "prop|v");
// a multi-plane image keeps every plane's label through setList and a save
newImage("two", "8-bit black", 8, 8, 2, 1, 4);
for (i = 1; i <= nSlices; i++) {
	setSlice(i);
	Stack.getPosition(c, z, t);
	setMetadata("Label", "Channel" + d2s(c, 0));
}
Property.set("ijt.k", "v");
sl = Property.getList();
run("Duplicate...", "title=fr duplicate frames=2");
Property.setList(sl);
s = PlaneLabels(pz);                   Same(s, "Channel1 Channel2|v");
newImage("zt", "8-bit black", 8, 8, 1, 3, 2);
for (i = 1; i <= nSlices; i++) {
	setSlice(i);
	setMetadata("Label", "Channel1");
}
Property.set("ijt.k", "v");
sl = Property.getList();
run("Duplicate...", "title=fr duplicate frames=2");
Property.setList(sl);
s = PlaneLabels(pz);                   Same(s, "Channel1 Channel1 Channel1|v");
newImage("zs", "8-bit black", 8, 8, 3);
Property.setList(sl);
for (i = 1; i <= nSlices; i++) {
	setSlice(i);
	setMetadata("Label", "Channel1");
}
s = PlaneLabels(pz);                   Same(s, "Channel1 Channel1 Channel1|v");
q = File.delete(pz);
// setMetadata("Info", "") removes the Info text, Property.set("Info", "") does not,
// and each character of it costs 2 bytes of TIFF and the block 12 more
info = "";
for (i = 0; i < 100; i++) info = info + "abcdefghij";
newImage("i", "8-bit black", 8, 8, 1);
setMetadata("Info", info);
Property.set("Info", "");
s = getMetadata("Info");               Same(s, info);
run("Duplicate...", "title=dup");
s = getMetadata("Info");               Same(s, info);
saveAs("Tiff", p);
n1 = File.length(p);
setMetadata("Info", "");
s = eval("script", "'' + Packages.ij.IJ.getImage().getProperty('Info');");
Same(s, "null");
saveAs("Tiff", p);
n0 = File.length(p);
d = n1 - n0;                           Same(d, 2012);
q = File.delete(p);
// the commands that make a new image: what each result keeps of the Info text, a property and the calibration
r = KeptBy("Merge Channels");          Same(r, "- - 0.25 microns");
setMetadata("Info", "Alpha = 1");
s = getMetadata("Info");               Same(s, "Alpha = 1");
r = KeptBy("Z Project");               Same(r, "- - 0.25 microns");
r = KeptBy("Make Substack");           Same(r, "- - 0.25 microns");
r = KeptBy("Split Channels");          Same(r, "- - 0.25 microns");
r = KeptBy("Stack to Images");         Same(r, "- - 0.25 microns");
r = KeptBy("Re-order Hyperstack");     Same(r, "- - 0.25 microns");
r = KeptBy("imageCalculator create");  Same(r, "- - 0.25 microns");
// Concatenate closes its sources, then copies the first one's Info, and closing a window empties
// it: with an ImageJ instance the sources are shown, so the Info goes, unless in batch mode or with keep
inst = eval("script", "'' + (Packages.ij.IJ.getInstance() != null);");
want = "Info - 0.25 microns";
if (inst == "true") want = "- - 0.25 microns";
r = KeptBy("Concatenate");             Same(r, want);
r = KeptBy("Concatenate keep");        Same(r, "Info - 0.25 microns");
r = KeptBy("Concatenate in batch mode");  Same(r, "Info - 0.25 microns");
r = KeptBy("Duplicate channel");       Same(r, "Info property 0.25 microns");
r = KeptBy("Scale create");            Same(r, "Info property 0.5 microns");
r = KeptBy("Reduce Dimensionality");   Same(r, "Info property 0.25 microns");
r = KeptBy("RGB Color");               Same(r, "Info property 0.25 microns");
r = KeptBy("Crop");                    Same(r, "Info property 0.25 microns");
r = KeptBy("8-bit");                   Same(r, "Info property 0.25 microns");
r = KeptBy("Hyperstack to Stack");     Same(r, "Info property 0.25 microns");
r = KeptBy("Stack to Hyperstack");     Same(r, "Info property 0.25 microns");
r = KeptBy("Make Composite");          Same(r, "Info property 0.25 microns");
close("*");
// a 2 x 3 image with an Info text, a property and a calibration, then kOp: "Info" or "-", "property" or "-", the pixel width
function KeptBy(kOp) {
	close("*");
	newImage("src", "16-bit ramp", 32, 24, 2, 3, 1);
	run("Properties...", "pixel_width=0.25 pixel_height=0.25 voxel_depth=0.5 unit=micron");
	setMetadata("Info", "Alpha = 1\nBeta = 2");
	Property.set("ijt.k", "v");
	kSrc = getImageID();
	if (kOp == "Duplicate channel") run("Duplicate...", "title=out duplicate channels=2");
	if (kOp == "Merge Channels") {
		run("Duplicate...", "title=c1 duplicate channels=1");
		selectImage(kSrc);
		run("Duplicate...", "title=c2 duplicate channels=2");
		run("Merge Channels...", "c1=c1 c2=c2 create");
	}
	if (kOp == "Z Project") run("Z Project...", "projection=[Max Intensity]");
	if (kOp == "Make Substack") run("Make Substack...", "channels=1-2 slices=1-2");
	if (kOp == "Split Channels") run("Split Channels");
	if (kOp == "Stack to Images") run("Stack to Images");
	if (kOp == "Re-order Hyperstack") run("Re-order Hyperstack ...", "channels=[Slices (z)] slices=[Channels (c)] frames=[Frames (t)]");
	if (kOp == "imageCalculator create") {
		run("Duplicate...", "title=k3 duplicate");
		imageCalculator("Add create stack", "k3", "k3");
	}
	kWas = is("Batch Mode");
	if (startsWith(kOp, "Concatenate")) {
		if (kOp == "Concatenate in batch mode") setBatchMode(true);
		run("Duplicate...", "title=k1 duplicate");
		selectImage(kSrc);
		run("Duplicate...", "title=k2 duplicate");
		kKeep = "";
		if (kOp == "Concatenate keep") kKeep = " keep";
		run("Concatenate...", "  title=out" + kKeep + " open image1=k1 image2=k2");
	}
	if (kOp == "Scale create") run("Scale...", "x=0.5 y=0.5 z=1.0 interpolation=Bilinear average process create title=out");
	if (kOp == "Reduce Dimensionality") run("Reduce Dimensionality...", "channels keep");
	if (kOp == "RGB Color") run("RGB Color", "slices keep");
	if (kOp == "Crop") {
		makeRectangle(2, 2, 10, 10);
		run("Crop");
	}
	if (kOp == "8-bit") run("8-bit");
	if (kOp == "Hyperstack to Stack") run("Hyperstack to Stack");
	if (kOp == "Stack to Hyperstack") {
		run("Hyperstack to Stack");
		run("Stack to Hyperstack...", "order=xyczt(default) channels=2 slices=3 frames=1 display=Color");
	}
	if (kOp == "Make Composite") run("Make Composite", "display=Composite");
	kInfo = getMetadata("Info");
	kI = "-";
	if (kInfo == "Alpha = 1\nBeta = 2") kI = "Info";
	kProp = Property.get("ijt.k");
	kP = "-";
	if (kProp == "v") kP = "property";
	getPixelSize(kU, kW, kH);
	if (!kWas && is("Batch Mode")) setBatchMode(false);
	return kI + " " + kP + " " + kW + " " + kU;
}
function RoundTrip(path) {
	saveAs("Tiff", path);
	close();
	open(path);
	lab = getMetadata("Label");
	w = Property.get("ijt.k");
	close();
	return lab + "|" + w;
}
function RoundZip(path) {
	saveAs("ZIP", path);
	close();
	open(path);
	lab = getMetadata("Label");
	w = Property.get("ijt.k");
	close();
	return lab + "|" + w;
}
// plane 2 of the stack opId as a one-plane copy "fr", opList's properties set on it, then opFix
function OnePlaneOf(opId, opList, opFix) {
	selectImage(opId);
	setSlice(2);
	opLab = getMetadata("Label");
	run("Duplicate...", "title=fr");
	if (opFix == "read") opRead = getMetadata("Label");
	Property.setList(opList);
	if (opFix == "Slice_Label") Property.set("Slice_Label", opLab);
	if (opFix == "setMetadata") setMetadata("Label", opLab);
	if (opFix == "Duplicate") {
		opMid = getImageID();
		run("Duplicate...", "title=fr2");
		selectImage(opMid);
		close();
		selectImage("fr2");
	}
}
function PlaneLabels(path) {
	saveAs("ZIP", path);
	close();
	open(path);
	pl = "";
	for (pli = 1; pli <= nSlices; pli++) {
		setSlice(pli);
		lab = getMetadata("Label");
		if (pli > 1) pl = pl + " ";
		pl = pl + lab;
	}
	w = Property.get("ijt.k");
	close();
	return pl + "|" + w;
}
