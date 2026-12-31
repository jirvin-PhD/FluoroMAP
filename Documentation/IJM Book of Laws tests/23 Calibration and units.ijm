// IJM Book of Laws tests: Calibration and units. One check per [TESTED] entry, named
// by the slug of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// A Set Scale with "global" persists between macros, and while it is set every
// image reports it. So each check first clears it, on a scratch image, and
// sets every image's own scale explicitly.

//// run-set-scale-keeps-the-old-pixel-aspect-ratio-unless-the-options-say-pixel-1
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
newImage("aniso", "8-bit black", 100, 100, 1);
// 0.1 x 0.2 to start, so that keeping the aspect ratio differs from keeping the height or doing nothing
run("Properties...", "channels=1 slices=1 frames=1 pixel_width=0.1 pixel_height=0.2 voxel_depth=1 unit=micron");
run("Set Scale...", "distance=1 known=0.2 unit=micron");
getPixelSize(u, w, h);
s = d2s(w, 4) + " " + d2s(h, 4);   Same(s, "0.2000 0.4000");
a = d2s(getValue("Area"), 3);      Same(a, "800.000");
run("Set Scale...", "distance=1 known=0.2 pixel=1 unit=micron");
getPixelSize(u, w, h);
s = d2s(w, 4) + " " + d2s(h, 4);   Same(s, "0.2000 0.2000");
a = d2s(getValue("Area"), 3);      Same(a, "400.000");
// an uncalibrated image carries aspect 1, and pixel=1 on a square image changes nothing
newImage("square", "8-bit black", 100, 100, 1);
run("Set Scale...", "distance=1 known=0.2 unit=micron");
getPixelSize(u, w, h);
s = d2s(w, 4) + " " + d2s(h, 4);   Same(s, "0.2000 0.2000");
run("Set Scale...", "distance=1 known=0.2 pixel=1 unit=micron");
getPixelSize(u, w, h);
s = d2s(w, 4) + " " + d2s(h, 4);   Same(s, "0.2000 0.2000");
// the other fields left out keep the image's own values too: 0.5 um a pixel, then known=2 alone
newImage("omitted", "8-bit black", 100, 100, 1);
run("Set Scale...", "distance=2 known=1 pixel=1 unit=mm");
run("Set Scale...", "known=2");
getPixelSize(u, w, h);
s = d2s(w, 4) + " " + u;           Same(s, "1.0000 mm");

//// run-set-scale-on-a-stack-replaces-a-z-step-of-exactly-1-0-with-the-new-width
function Depth(d) {
	newImage("z", "8-bit black", 8, 8, 3);
	setVoxelSize(1, 1, d, "pixel");
	run("Set Scale...", "distance=1 known=0.108 pixel=1 unit=um");
	getVoxelSize(w, h, depth, u);
	close();
	return d2s(depth, 3);
}
a = Depth(1);
b = Depth(0.3);
c = Depth(2);
got = a + " " + b + " " + c;
Same(got, "0.108 0.300 2.000");
// a new stack records no z step, and carries 1.0
newImage("z", "8-bit black", 8, 8, 3);
getVoxelSize(w, h, d, u);
Same(d, 1);
// the fix: keep the depth across the call
setVoxelSize(1, 1, 1, "um");
getVoxelSize(w, h, d, u);
run("Set Scale...", "distance=1 known=0.108 pixel=1 unit=um");
getVoxelSize(w2, h2, d2, u2);
setVoxelSize(w2, h2, d, u2);
getVoxelSize(w3, h3, d3, u3);
Same(d3, 1);

//// pixel-in-set-scale-is-height-over-width
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
newImage("a", "8-bit black", 10, 10, 1);
run("Set Scale...", "distance=1 known=0.2 pixel=2 unit=micron");
getPixelSize(u, w, h);
s = d2s(w, 4) + " " + d2s(h, 4);   Same(s, "0.2000 0.4000");
newImage("b", "8-bit black", 10, 10, 1);
run("Set Scale...", "distance=1 known=0.2 pixel=0.5 unit=micron");
getPixelSize(u, w, h);
s = d2s(w, 4) + " " + d2s(h, 4);   Same(s, "0.2000 0.1000");

//// an-anisotropic-scale-survives-a-tiff-round-trip
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
p = getDirectory("temp") + "ijmtest 23 aniso.tif";
newImage("a", "8-bit black", 10, 10, 1);
run("Set Scale...", "distance=1 known=0.2 pixel=2 unit=micron");
saveAs("Tiff", p);
close();
open(p);
getPixelSize(u, w, h);
s = d2s(w, 4) + " " + d2s(h, 4);   Same(s, "0.2000 0.4000");
q = File.delete(p);

//// a-z-depth-of-0-is-kept-where-1-0-is-not
p = getDirectory("temp") + "ijmtest 23 depth.tif";
newImage("z", "8-bit black", 8, 8, 3);
setVoxelSize(0.2, 0.2, 0, "um");
getVoxelSize(w, h, d, u);
Same(d, 0);
saveAs("Tiff", p);
close();
open(p);
getVoxelSize(w, h, d, u);
Same(d, 0);
run("Set Scale...", "distance=1 known=0.108 pixel=1 unit=um");
getVoxelSize(w, h, d, u);
Same(d, 0);
run("Duplicate...", "title=copy duplicate");
getVoxelSize(w, h, d, u);
Same(d, 0);
q = File.delete(p);

//// stack-setframeinterval-and-stack-settunit-write-a-series-clock-and-it-survives-what-calibration-survives
// each unit as written, and the interval in it, before and after a TIFF round trip
function Clock() {
	Stack.getUnits(x, y, z, time, value);
	i = Stack.getFrameInterval();
	return "" + d2s(i, 3) + " " + time;
}
p = getDirectory("temp") + "ijmtest 23 clock.tif";
units = newArray("s", "sec", "ms", "min", "h", "us");
before = "";  after = "";  want = "";
for (k = 0; k < units.length; k++) {
	newImage("t", "8-bit black", 16, 16, 1, 1, 5);
	Stack.setFrameInterval(2.5);
	Stack.setTUnit(units[k]);
	before = before + Clock() + ", ";
	saveAs("Tiff", p);
	close();
	open(p);
	after = after + Clock() + ", ";
	close();
	want = want + "2.500 " + units[k] + ", ";
}
Same(before, want);
Same(after, want);
// the clock survives Set Scale, setVoxelSize, Translate, Crop, a rectangle's Duplicate and a ZIP
newImage("t", "8-bit black", 16, 16, 1, 1, 5);
Stack.setFrameInterval(0.5);
Stack.setTUnit("min");
run("Set Scale...", "distance=1 known=0.2 unit=um");
setVoxelSize(0.2, 0.2, 1, "um");
for (f = 1; f <= 5; f++) { Stack.setFrame(f); run("Translate...", "x=1 y=0 interpolation=None slice"); }
makeRectangle(2, 2, 10, 10);
run("Crop");
c = Clock();  Same(c, "0.500 min");
makeRectangle(1, 1, 5, 5);
run("Duplicate...", "title=part duplicate");
c = Clock();  Same(c, "0.500 min");
z = getDirectory("temp") + "ijmtest 23 clock.zip";
saveAs("ZIP", z);
close();
open(z);
c = Clock();  Same(c, "0.500 min");
q = File.delete(z);
q = File.delete(p);

//// the-bio-formats-importer-s-z-step-is-physicalsizez-and-its-frame-interval-timeincrement-else-the-mean-deltat-step
// OME-TIFFs written to state each case, then opened through the importer (BF.openImagePlus)
function Write(path, z, c, t, sizeZ, increment, deltas, xy) {
	code = "(function() { try {"
		+ " var MT = Packages.loci.formats.MetadataTools, U = Packages.ome.units.UNITS;"
		+ " var Q = Packages.ome.units.quantity, NN = Packages.ome.xml.model.primitives.NonNegativeInteger;"
		+ " var m = MT.createOMEXMLMetadata();"
		+ " MT.populateMetadata(m, 0, 'img', false, 'XYZCT', 'uint8', 4, 4, " + z + ", " + c + ", " + t + ", 1);"
		+ " if (" + xy + " > 0) m.setPixelsPhysicalSizeX(new Q.Length(java.lang.Double.valueOf(0.1), U.MICROMETER), 0);"
		+ " if (" + xy + " == 1) m.setPixelsPhysicalSizeY(new Q.Length(java.lang.Double.valueOf(0.1), U.MICROMETER), 0);"
		+ " if (" + sizeZ + " > 0) m.setPixelsPhysicalSizeZ(new Q.Length(java.lang.Double.valueOf(" + sizeZ + "), U.MICROMETER), 0);"
		+ " var inc = '" + increment + "';"
		+ " if (inc != '') { var p = inc.split(' '); m.setPixelsTimeIncrement(new Q.Time(java.lang.Double.valueOf(p[0]), p[1] == 'ms' ? U.MILLISECOND : U.SECOND), 0); }"
		+ " var d = '" + deltas + "'.split(';');"
		+ " var n = 0;"
		+ " for (var ti = 0; ti < " + t + "; ti++) for (var ci = 0; ci < " + c + "; ci++) for (var zi = 0; zi < " + z + "; zi++) {"
		+ "  var k = zi + " + z + " * (ci + " + c + " * ti);"
		+ "  m.setPlaneTheZ(new NN(java.lang.Integer.valueOf(zi)), 0, k); m.setPlaneTheC(new NN(java.lang.Integer.valueOf(ci)), 0, k); m.setPlaneTheT(new NN(java.lang.Integer.valueOf(ti)), 0, k);"
		+ "  if (d.length > ci && d[ci] != '') { var e = d[ci].split(' '); var v = e[0].split(','); m.setPlaneDeltaT(new Q.Time(java.lang.Double.valueOf(v[ti]), e[1] == 'ms' ? U.MILLISECOND : U.SECOND), 0, k); }"
		+ "  n++;"
		+ " }"
		+ " var w = new Packages.loci.formats.out.OMETiffWriter(); w.setMetadataRetrieve(m); w.setId('" + path + "');"
		+ " var b = java.lang.reflect.Array.newInstance(java.lang.Byte.TYPE, 16);"
		+ " for (var i = 0; i < n; i++) w.saveBytes(i, b);"
		+ " w.close(); return 'ok';"
		+ " } catch (e) { return 'ERROR|' + e; } })();";
	return eval("script", code);
}
function Read(path) {
	code = "(function() { try {"
		+ " var imp = Packages.loci.plugins.BF.openImagePlus('" + path + "')[0];"
		+ " var c = imp.getCalibration();"
		+ " return c.pixelDepth.toFixed(3) + ' ' + c.frameInterval.toFixed(3) + ' ' + c.getTimeUnit();"
		+ " } catch (e) { return 'ERROR|' + e; } })();";
	return eval("script", code);
}
p = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 23 importer.ome.tif";
// z: PhysicalSizeZ; t: TimeIncrement converted to seconds
w = Write(p, 3, 1, 4, 0.7, "250 ms", "", 1);      Same(w, "ok");
r = Read(p);  Same(r, "0.700 0.250 sec");
// no TimeIncrement: the mean step of channel 0's DeltaT, (last - first) / (frames - 1)
w = Write(p, 1, 1, 4, 0, "", "0,1,3,6 s", 1);      Same(w, "ok");
r = Read(p);  Same(r, "1.000 2.000 sec");
// another channel's clock is ignored, and a DeltaT in ms is converted
w = Write(p, 1, 2, 4, 0, "", "0,1000,3000,6000 ms;0,10,20,90 s", 1);    Same(w, "ok");
r = Read(p);  Same(r, "1.000 2.000 sec");
// with neither it is 0
w = Write(p, 1, 1, 4, 0, "", "", 1);      Same(w, "ok");
r = Read(p);  Same(r, "1.000 0.000 sec");
// the same DeltaT in a file that states no size in x, y or z: 0
w = Write(p, 1, 1, 4, 0, "", "0,1,3,6 s", 0);      Same(w, "ok");
r = Read(p);  Same(r, "1.000 0.000 sec");
// a size in one axis is enough: x alone, or z alone
w = Write(p, 1, 1, 4, 0, "", "0,1,3,6 s", 2);      Same(w, "ok");
r = Read(p);  Same(r, "1.000 2.000 sec");
w = Write(p, 1, 1, 4, 0.7, "", "0,1,3,6 s", 0);    Same(w, "ok");
r = Read(p);  Same(r, "0.700 2.000 sec");
// and a TimeIncrement in a file stating no size reads 0 too
w = Write(p, 1, 1, 4, 0, "250 ms", "", 0);         Same(w, "ok");
r = Read(p);  Same(r, "1.000 0.000 sec");
q = File.delete(p);

//// bio-formats-reads-an-imagej-tiff-s-frame-interval-as-seconds-whatever-its-unit
function Both(path) {
	code = "(function() { try {"
		+ " var imp = Packages.loci.plugins.BF.openImagePlus('" + path + "')[0];"
		+ " var c = imp.getCalibration();"
		+ " return c.frameInterval.toFixed(3) + ' ' + c.getTimeUnit() + ' ' + c.pixelDepth.toFixed(3);"
		+ " } catch (e) { return 'ERROR|' + e; } })();";
	bf = eval("script", code);
	open(path);
	Stack.getUnits(x, y, z, time, value);
	getVoxelSize(w, h, d, u);
	ij = "" + d2s(Stack.getFrameInterval(), 3) + " " + time + " " + d2s(d, 3);
	close();
	return bf + " | " + ij;
}
p = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 23 clock.tif";
cases = newArray("2.5 sec", "0.5 min", "250 ms");
got = "";
for (k = 0; k < cases.length; k++) {
	c = split(cases[k], " ");
	newImage("t", "8-bit black", 8, 8, 1, 2, 3);
	setVoxelSize(0.2, 0.2, 0.7, "um");
	Stack.setFrameInterval(parseFloat(c[0]));
	Stack.setTUnit(c[1]);
	saveAs("Tiff", p);
	close();
	got = got + Both(p) + "; ";
}
Same(got, "2.500 sec 0.700 | 2.500 sec 0.700; 0.500 sec 0.700 | 0.500 min 0.700; 250.000 sec 0.700 | 250.000 ms 0.700; ");
q = File.delete(p);

//// fiji-s-open-hands-a-file-named-ome-tif-to-bio-formats [display]
// one ImageJ TIFF, saved under two names; the windowless preference on, so open() does not ask
setBatchMode(true);
was = call("ij.Prefs.get", "bioformats.windowless", "false");
wasFirst = call("ij.Prefs.get", "bioformats.firstTime", "true");
q = call("ij.Prefs.set", "bioformats.firstTime", "false");
q = call("ij.Prefs.set", "bioformats.windowless", "true");
function Opened(path) {
	open(path);
	Stack.getUnits(x, y, z, time, value);
	getVoxelSize(w, h, d, u);
	t = getTitle();
	r = "" + d2s(Stack.getFrameInterval(), 3) + " " + time + " " + d2s(d, 3) + " ";
	if (t == File.getName(path)) r = r + "name";
	else if (endsWith(t, File.getName(path))) r = r + "path";
	else r = r + "[" + t + "]";
	close();
	return r;
}
d = getDirectory("temp");
newImage("t", "8-bit black", 8, 8, 1, 2, 3);
setVoxelSize(0.2, 0.2, 0, "um");
Stack.setFrameInterval(0.5);
Stack.setTUnit("min");
saveAs("Tiff", d + "ijmtest 23 named.tif");
saveAs("Tiff", d + "ijmtest 23 named.ome.tif");
close();
plain = Opened(d + "ijmtest 23 named.tif");
ome = Opened(d + "ijmtest 23 named.ome.tif");
// the default way: the windowless preference off, the importer's window answered
q = call("ij.Prefs.set", "bioformats.windowless", "false");
Watch("Bio-Formats", "OK");
asked = Opened(d + "ijmtest 23 named.ome.tif");
w = Watched();
q = call("ij.Prefs.set", "bioformats.windowless", was);
q = call("ij.Prefs.set", "bioformats.firstTime", wasFirst);
Same(plain, "0.500 min 0.000 name");
// its title is its name, however it is opened
Same(ome, "0.500 sec 1.000 name");
Same(asked, "0.500 sec 1.000 name");
q = File.delete(d + "ijmtest 23 named.tif");
q = File.delete(d + "ijmtest 23 named.ome.tif");

//// a-global-set-scale-overrides-every-image-s-own-calibration
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
p = getDirectory("temp") + "ijmtest 23 own.tif";
newImage("own", "8-bit black", 10, 10, 1);
run("Set Scale...", "distance=1 known=0.5 unit=micron");
saveAs("Tiff", p);
close();
newImage("anchor", "8-bit black", 10, 10, 1);
run("Set Scale...", "distance=1 known=0.2 unit=micron global");
// it outlives close("*"), and a new image and an opened file both report it
close("*");
newImage("fresh", "8-bit black", 10, 10, 1);
getPixelSize(u, w, h);
s = d2s(w, 4);                     Same(s, "0.2000");
open(p);
getPixelSize(u, w, h);
s = d2s(w, 4);                     Same(s, "0.2000");
// another macro sees it too
Runs('newImage("x", "8-bit black", 10, 10, 1); getPixelSize(u, w, h); Mark(d2s(w, 4));');
m = Marks();                       Same(m, "0.2000");
// an option string without "global" unticks it
newImage("scratch", "8-bit black", 10, 10, 1);
run("Set Scale...", "distance=0 known=0 unit=pixel");
close("*");
newImage("fresh", "8-bit black", 10, 10, 1);
getPixelSize(u, w, h);
s = u + " " + d2s(w, 4);           Same(s, "pixels 1.0000");
open(p);
getPixelSize(u, w, h);
s = d2s(w, 4);                     Same(s, "0.5000");
q = File.delete(p);

//// clearing-a-global-scale-after-a-file-is-opened-loses-that-file-s-own-calibration
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
p = getDirectory("temp") + "ijmtest 23 own.tif";
newImage("own", "8-bit black", 10, 10, 1);
run("Set Scale...", "distance=1 known=0.5 unit=micron");
saveAs("Tiff", p);
close();
newImage("anchor", "8-bit black", 10, 10, 1);
run("Set Scale...", "distance=1 known=0.2 unit=micron global");
close();
open(p);
id = getImageID();
getPixelSize(u, w, h);
s = d2s(w, 4);                     Same(s, "0.2000");
// cleared after the open: the file's own 0.5 is gone
newImage("scratch", "8-bit black", 10, 10, 1);
run("Set Scale...", "distance=0 known=0 unit=pixel");
close();
selectImage(id);
getPixelSize(u, w, h);
s = u + " " + d2s(w, 4);           Same(s, "pixels 1.0000");
close("*");
// cleared before the open: the file reads its own 0.5
open(p);
getPixelSize(u, w, h);
s = u + " " + d2s(w, 4);           Same(s, "microns 0.5000");
q = File.delete(p);

//// a-unit-reads-back-plural-unit-micron-returns-microns
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
p = getDirectory("temp") + "ijmtest 23 unit.tif";
mu = fromCharCode(181) + "m";
newImage("a", "8-bit black", 10, 10, 1);
getPixelSize(u, w, h);             Same(u, "pixels");
run("Set Scale...", "distance=1 known=0.2 unit=micron");
getPixelSize(u, w, h);             Same(u, "microns");
run("Set Scale...", "distance=1 known=0.2 unit=um");
getPixelSize(u, w, h);             Same(u, mu);
saveAs("Tiff", p);
close();
open(p);
getPixelSize(u, w, h);             Same(u, mu);
q = File.delete(p);

//// bio-formats-reads-a-tiff-stating-a-resolution-of-1-in-no-unit-as-1-micron
// a 4 x 4 8-bit TIFF written byte by byte: XResolution 1, ResolutionUnit None, and an
// ImageJ description with no unit= line, as tifffile.py writes by default
dir = getDirectory("temp");
p = dir + "ijmtest 23 unitless.tif";
code = "(function() { try {"
	+ " var B = java.nio.ByteBuffer.allocate(400).order(java.nio.ByteOrder.LITTLE_ENDIAN);"
	+ " var desc = 'ImageJ=1.11a\\nimages=1\\n';"
	+ " var n = 13, ifd = 8, data = ifd + 2 + n * 12 + 4;"
	+ " var dOff = data, xOff = dOff + desc.length + 1, yOff = xOff + 8, pOff = yOff + 8;"
	+ " B.put(73).put(73).putShort(42).putInt(ifd);"
	+ " B.putShort(n);"
	+ " function e(tag, type, count, v) { B.putShort(tag).putShort(type).putInt(count); if (type == 3 && count == 1) { B.putShort(v).putShort(0); } else B.putInt(v); }"
	+ " e(256, 3, 1, 4); e(257, 3, 1, 4); e(258, 3, 1, 8); e(259, 3, 1, 1); e(262, 3, 1, 1);"
	+ " e(270, 2, desc.length + 1, dOff); e(273, 4, 1, pOff); e(277, 3, 1, 1); e(278, 3, 1, 4);"
	+ " e(279, 4, 1, 16); e(282, 5, 1, xOff); e(283, 5, 1, yOff); e(296, 3, 1, 1);"
	+ " B.putInt(0);"
	+ " for (var i = 0; i < desc.length; i++) B.put(desc.charCodeAt(i)); B.put(0);"
	+ " B.putInt(1).putInt(1).putInt(1).putInt(1);"
	+ " for (var i = 0; i < 16; i++) B.put(i * 10);"
	+ " var out = new java.io.FileOutputStream('" + replace(p, "\\\\", "/") + "');"
	+ " out.write(B.array(), 0, B.position()); out.close();"
	+ " return 'ok';"
	+ " } catch (x) { return 'ERROR|' + x; } })();";
w = eval("script", code);
Same(w, "ok");
// ImageJ's own open reads it as pixels
open(p);
getPixelSize(unit, pw, ph);
Same(unit, "pixels");
close();
// Bio-Formats as 1 x 1 microns
code = "(function() { try {"
	+ " var imp = Packages.loci.plugins.BF.openImagePlus('" + replace(p, "\\\\", "/") + "')[0];"
	+ " var c = imp.getCalibration(); return c.getUnits() + ' ' + c.pixelWidth + ' ' + c.pixelHeight;"
	+ " } catch (x) { return 'ERROR|' + x; } })();";
bf = eval("script", code);
Same(bf, "microns 1 1");
run("Bio-Formats Macro Extensions");
Ext.setId(p);
x = -1;
Ext.getPixelsPhysicalSizeX(x);
Ext.close();
Same(x, 1);
// the test: ImageJ's reading of the header leaves the unit empty here, and gives it for a calibrated file
function Unit(dir, name) {
	r = eval("script", "(function() { var fi = new Packages.ij.io.TiffDecoder('" + replace(dir, "\\\\", "/") + "', '" + name + "').getTiffInfo()[0];"
		+ " new Packages.ij.io.FileOpener(fi).decodeDescriptionString(fi); return fi.unit == null ? '' : '' + fi.unit; })();");
	return r;
}
u = Unit(dir, "ijmtest 23 unitless.tif");
Same(u, "");
newImage("cal", "8-bit black", 4, 4, 1);
run("Set Scale...", "distance=1 known=1 unit=um");
saveAs("Tiff", dir + "ijmtest 23 calibrated.tif");
close();
u = Unit(dir, "ijmtest 23 calibrated.tif");
some = lengthOf(u) > 0;
Same(some, 1);
q = File.delete(p);
q = File.delete(dir + "ijmtest 23 calibrated.tif");

//// ext-getpixelsphysicalsizex-y-reads-a-pixel-size-before-the-file-is-open
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
p = getDirectory("temp") + "ijmtest 23 ext.tif";
newImage("a", "8-bit black", 10, 10, 1);
run("Set Scale...", "distance=1 known=0.2 pixel=2 unit=micron");
saveAs("Tiff", p);
close();
run("Bio-Formats Macro Extensions");
Ext.setId(p);
x = -1;
y = -1;
Ext.getPixelsPhysicalSizeX(x);
Ext.getPixelsPhysicalSizeY(y);
Ext.close();
Same(nImages, 0);
open(p);
getPixelSize(u, w, h);
s = d2s(w, 5) + " " + d2s(h, 5);   Same(s, "0.20000 0.40000");
s = d2s(x, 5) + " " + d2s(y, 5);   Same(s, "0.20000 0.40000");
close();
q = File.delete(p);

//// when-the-value-is-absent-ext-getpixelsphysicalsizex-leaves-its-variable-untouched
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
d = getDirectory("temp") + "ijmtest 23 ";
newImage("none", "8-bit black", 10, 10, 1);
saveAs("Tiff", d + "none.tif");
close();
newImage("cal", "8-bit black", 10, 10, 1);
run("Set Scale...", "distance=1 known=0.3 unit=micron");
saveAs("Tiff", d + "cal.tif");
close();
run("Bio-Formats Macro Extensions");
x = -1;
z = -1;
Ext.setId(d + "none.tif");
Ext.getPixelsPhysicalSizeX(x);
Ext.getPixelsPhysicalSizeZ(z);
Ext.close();
Same(x, -1);
Same(z, -1);
// reused across files, it hands on the previous file's value
Ext.setId(d + "cal.tif");
Ext.getPixelsPhysicalSizeX(x);
Ext.close();
s = d2s(x, 4);                     Same(s, "0.3000");
Ext.setId(d + "none.tif");
Ext.getPixelsPhysicalSizeX(x);
Ext.close();
s = d2s(x, 4);                     Same(s, "0.3000");
q = File.delete(d + "none.tif");
q = File.delete(d + "cal.tif");

//// ext-getpixelstimeincrement-throws-on-a-file-that-carries-no-increment
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
d = getDirectory("temp") + "ijmtest 23 ";
newImage("t1", "8-bit black", 10, 10, 1);
saveAs("Tiff", d + "t1.tif");
close();
newImage("t3", "8-bit black", 10, 10, 1, 1, 3);
Stack.setFrameInterval(2);
saveAs("Tiff", d + "t3.tif");
close();
// closeFileOnly lets go of the file and keeps the metadata, so a macro that
// stops leaves no file open
Def = 'run("Bio-Formats Macro Extensions"); d = getDirectory("temp") + "ijmtest 23 "; t = -1; Ext.setId(d + ';
// a control: the file with an increment answers
Runs(Def + '"t3.tif"); Ext.closeFileOnly(); Ext.getPixelsTimeIncrement(t); Ext.close(); Mark(t);');
m = Marks();                       Same(m, "2");
// on the file without one the macro stops at the call: Bio-Formats writes the
// exception to the Log, and where there is a screen raises an error, closed here
Watch("Bio-Formats Importer", "");
p = Printed(Def + '"t1.tif"); Ext.closeFileOnly(); Mark(1); Ext.getPixelsTimeIncrement(t); Mark(2);');
w = Watched();
m = Marks();                       Same(m, "1");
k = indexOf(p, "java.lang.NullPointerException");
ok = k >= 0;                       Same(ok, 1);
q = File.delete(d + "t1.tif");
q = File.delete(d + "t3.tif");

//// ext-getpixelsphysicalsizex-aborts-on-a-size-in-a-unit-that-is-not-a-length
// an OME-TIFF stating PhysicalSizeX 0.5 in the unit "pixel", which does not convert to microns
p = replace(getDirectory("temp"), "\\\\", "/") + "ijmtest 23 pixel unit.ome.tif";
code = "(function() { try {"
	+ " var MT = Packages.loci.formats.MetadataTools, U = Packages.ome.units.UNITS, Q = Packages.ome.units.quantity;"
	+ " var m = MT.createOMEXMLMetadata();"
	+ " MT.populateMetadata(m, 0, 'img', false, 'XYZCT', 'uint8', 4, 4, 1, 1, 1, 1);"
	+ " m.setPixelsPhysicalSizeX(new Q.Length(java.lang.Double.valueOf(0.5), U.PIXEL), 0);"
	+ " m.setPixelsPhysicalSizeY(new Q.Length(java.lang.Double.valueOf(0.5), U.PIXEL), 0);"
	+ " var w = new Packages.loci.formats.out.OMETiffWriter(); w.setMetadataRetrieve(m); w.setId('" + p + "');"
	+ " w.saveBytes(0, java.lang.reflect.Array.newInstance(java.lang.Byte.TYPE, 16)); w.close(); return 'ok';"
	+ " } catch (e) { return 'ERROR|' + e; } })();";
w = eval("script", code);
Same(w, "ok");
// asked through the macro extensions, the size ends the macro at the call: the
// macro records no error and the line after never runs. Bio-Formats writes the
// exception's stack trace to the Log and calls IJ.error("Bio-Formats Importer",
// "Macro error"), which aborts the macro: with an ImageJ instance, after a modal
// dialog, here answered as it opens
Ask = "if (1) {} run(\"Bio-Formats Macro Extensions\"); Ext.setId(\"" + p + "\"); x = -1; Mark(1); Ext.getPixelsPhysicalSizeX(x); Mark(2);";
inst = eval("script", "'' + (Packages.ij.IJ.getInstance() != null);");
headless = eval("script", "'' + java.awt.GraphicsEnvironment.isHeadless();");
if (headless != "true") Watch("Bio-Formats Importer", "OK");
Runs(Ask);
seen = "";
if (headless != "true") seen = Watched();
m = Marks();  Same(m, "1");
if (inst == "true") Same(seen, "Bio-Formats Importer: Macro error (modal); ");
if (headless != "true") Watch("Bio-Formats Importer", "OK");
q = Printed(Ask);
if (headless != "true") seen = Watched();
traced = indexOf(q, "java.lang.reflect.InvocationTargetException") >= 0;
Same(traced, 1);
m = Marks();  Same(m, "1");
// the control: a file stating its size in microns goes on past the call
c = replace(p, "pixel unit", "micron unit");
w = eval("script", replace(replace(code, "U.PIXEL", "U.MICROMETER"), p, c));
Same(w, "ok");
q = Printed("if (1) {} run(\"Bio-Formats Macro Extensions\"); Ext.setId(\"" + c + "\"); x = -1; Mark(1); Ext.getPixelsPhysicalSizeX(x); Mark(2);");
m = Marks();  Same(m, "12");
q = File.delete(c);
// the importer ignores the same size, and opens the file uncalibrated
code = "(function() { try {"
	+ " var imp = Packages.loci.plugins.BF.openImagePlus('" + p + "')[0];"
	+ " return '' + imp.getCalibration().scaled();"
	+ " } catch (e) { return 'ERROR|' + e; } })();";
scaled = eval("script", code);
Same(scaled, "false");
// the way round it: the OME metadata, read in script, gives null for another unit
code = "(function() { try {"
	+ " var svc = new Packages.loci.common.services.ServiceFactory().getInstance(java.lang.Class.forName('loci.formats.services.OMEXMLService'));"
	+ " var meta = svc.createOMEXMLMetadata(); var r = new Packages.loci.formats.ImageReader(); r.setMetadataStore(meta); r.setId('" + p + "');"
	+ " var v = meta.getPixelsPhysicalSizeX(0).value(Packages.ome.units.UNITS.MICROMETER); r.close();"
	+ " return v == null ? 'null' : '' + v;"
	+ " } catch (e) { return 'ERROR|' + e; } })();";
um = eval("script", code);
Same(um, "null");
q = File.delete(p);

//// calibration-survives-every-image-derived-from-one-source-newimage-is-the-exception [display]
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
run("Options...", "iterations=1 count=1 black");
newImage("base", "8-bit black", 100, 100, 1);
run("Set Scale...", "distance=1 known=0.2 unit=micron");
setColor(255);
makeRectangle(10, 10, 30, 30);
fill();
makeRectangle(20, 20, 5, 5);
setColor(0);
fill();
run("Select None");
run("Duplicate...", "title=plain");                 Cal("Duplicate");
selectImage("base");
makeRectangle(5, 5, 50, 50);
run("Duplicate...", "title=crop");                  Cal("Duplicate of a selection");
selectImage("base");
makeRectangle(5, 5, 50, 50);
run("Create Mask");
selectImage("Mask");                                Cal("Create Mask");
selectImage("plain");
run("32-bit");                                      Cal("32-bit");
run("16-bit");                                      Cal("16-bit");
run("8-bit");                                       Cal("8-bit");
run("Gaussian Blur...", "sigma=1");                 Cal("Gaussian Blur");
selectImage("crop");
setThreshold(128, 255);
run("Convert to Mask");                             Cal("Convert to Mask");
run("Fill Holes");                                  Cal("Fill Holes");
run("Duplicate...", "title=skel");
run("Skeletonize (2D/3D)");                         Cal("Skeletonize");
imageCalculator("AND", "crop", "skel");
selectImage("crop");                                Cal("imageCalculator in place");
imageCalculator("Subtract create 32-bit", "crop", "skel");
                                                    Cal("imageCalculator create");
selectImage("base");
run("Select None");
setThreshold(255, 255);
n = nImages;
run("Analyze Particles...", "size=0-Infinity show=Masks");
selectImage(nImages);                               Cal("Analyze Particles show=Masks");
selectImage("base");
run("Analyze Particles...", "size=0-Infinity show=[Count Masks]");
selectImage(nImages);                               Cal("Analyze Particles show=[Count Masks]");
// both Analyze Particles runs made an image (a control: the command ran)
k = nImages - n;
Same(k, 2);
newImage("c", "8-bit black", 10, 10, 2, 1, 1);
run("Set Scale...", "distance=1 known=0.2 unit=micron");
run("Duplicate...", "title=c2 duplicate channels=2");
                                                    Cal("Duplicate channels=2");
newImage("new", "8-bit black", 10, 10, 1);
getPixelSize(u, w, h);
s = u + " " + d2s(w, 4);
Same(s, "pixels 1.0000");
function Cal(what) {
	getPixelSize(cu, cw, ch);
	got = what + ": " + cu + " " + d2s(cw, 4) + " " + d2s(ch, 4);
	Same(got, what + ": microns 0.2000 0.2000");
}

//// analyze-skeleton-2d-3d-returns-calibrated-branch-length [windows]
// under -batch, as headless, the plugin returns no rows
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
// two one-pixel lines, 101 and 51 px long: skeletons of 100 and 50 px
newImage("lines", "8-bit black", 200, 200, 1);
setColor(255);
setLineWidth(1);
drawLine(20, 60, 120, 60);
drawLine(20, 100, 70, 100);
run("Set Scale...", "distance=1 known=0.2 unit=micron");
total = SkeletonLength();
s = d2s(total, 4);                 Same(s, "30.0000");
// a control: the same lines uncalibrated give the length in pixels
selectImage("lines");
run("Set Scale...", "distance=0 known=0 unit=pixel");
total = SkeletonLength();
s = d2s(total, 4);                 Same(s, "150.0000");
function SkeletonLength() {
	run("Clear Results");
	run("Analyze Skeleton (2D/3D)", "prune=none");
	sum = 0;
	for (i = 0; i < nResults; i++) sum = sum + getResult("# Branches", i) * getResult("Average Branch Length", i);
	return sum;
}

//// an-analyze-particles-size-range-is-calibrated-unless-pixel-is-present [display]
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
run("Set Measurements...", "area redirect=None decimal=3");
// squares of 20 x 20 and 5 x 5 px: 16 and 1 um2 at 0.2 um/px
newImage("squares", "8-bit black", 100, 100, 1);
setColor(255);
makeRectangle(10, 10, 20, 20);
fill();
makeRectangle(60, 60, 5, 5);
fill();
run("Select None");
setThreshold(255, 255);
run("Set Scale...", "distance=1 known=0.2 unit=micron");
run("Analyze Particles...", "size=2-Infinity clear display");
Same(nResults, 1);
run("Analyze Particles...", "size=2-Infinity pixel clear display");
Same(nResults, 2);
run("Set Scale...", "distance=0 known=0 unit=pixel");
run("Analyze Particles...", "size=2-Infinity clear display");
Same(nResults, 2);

//// size-in-calibrated-units-becomes-a-pixel-count-compared-as-pixelcount-min [display]
setBatchMode(true);
setOption("BlackBackground", true);
// a calibrated size= is divided by the pixel area and compared as pixelCount >= min: 0.15 um2 at
// 0.08625 um/px is 20.16 px, so of objects of 3, 20, 21 and 50 px, 21 and 50 (71 px) are kept.
// The text splits at spaces and at every "-", so a minus sign is lost: -5-100 is 5 to 100; a
// ceiling under the floor is no ceiling; both ends are inclusive
newImage("gate", "8-bit black", 40, 12, 1);
setColor(255);
fillRect(2, 2, 1, 3);
fillRect(6, 2, 4, 5);
fillRect(13, 2, 3, 7);
fillRect(20, 2, 10, 5);
run("Properties...", "channels=1 slices=1 frames=1 pixel_width=0.08625 pixel_height=0.08625 voxel_depth=1 unit=um");
Gate = newArray("size=0.15-Infinity", "size=[0.15 Infinity]", "size=-5-100 pixel", "size=30-10 pixel", "size=21-21 pixel");
Kept = newArray(71, 71, 91, 50, 21);
for (j = 0; j < 5; j++) {
	selectImage("gate");
	setThreshold(128, 255);
	run("Analyze Particles...", Gate[j] + " show=Masks");
	getHistogram(mv, kept, 256);
	Same(kept[255], Kept[j]);
	close();
}

//// pixel-governs-the-size-range-only-the-area-column-stays-calibrated [display]
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
run("Set Measurements...", "area redirect=None decimal=3");
newImage("square", "8-bit black", 100, 100, 1);
setColor(255);
makeRectangle(10, 10, 20, 20);
fill();
run("Select None");
setThreshold(255, 255);
run("Set Scale...", "distance=1 known=0.2 unit=micron");
run("Analyze Particles...", "size=0-Infinity pixel clear display");
Same(nResults, 1);
a = d2s(getResult("Area", 0), 3);  Same(a, "16.000");

//// intden-is-calibrated-area-mean-rawintden-is-pixel-count-mean
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
newImage("filled", "8-bit black", 200, 200, 1);
run("Set Scale...", "distance=1 known=0.2 unit=micron");
makeRectangle(50, 50, 100, 100);
setColor(100);
fill();
run("Set Measurements...", "area mean integrated redirect=None decimal=3");
run("Clear Results");
run("Measure");
a = d2s(getResult("Area", 0), 3);        Same(a, "400.000");
v = d2s(getValue("Area"), 3);            Same(v, "400.000");
i = d2s(getResult("IntDen", 0), 3);      Same(i, "40000.000");
r = d2s(getResult("RawIntDen", 0), 3);   Same(r, "1000000.000");
f = d2s(getResult("RawIntDen", 0) / getResult("IntDen", 0), 3);
Same(f, "25.000");
// a "pixel" key in Set Measurements is ignored
run("Set Measurements...", "area mean integrated pixel redirect=None decimal=3");
run("Clear Results");
run("Measure");
a = d2s(getResult("Area", 0), 3);        Same(a, "400.000");
