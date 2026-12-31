// IJM Book of Laws tests: Text and file I/O. One check per [TESTED] entry, named by
// the slug of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// A check that compares files reads them with a few lines of eval("script"),
// given its paths in system properties so no path is quoted into the script.

//// file-openasstring-adds-a-line-break-to-a-file-that-does-not-end-in-one
// File.saveString writes the text as given; a file of 6,000 bytes with no line break at its end
path = getDirectory("temp") + "ijmtest 20 open.txt";
s = "0123456789";
s = s + s;  s = s + s + s;
line = s;
for (i = 0; i < 99; i++) s = s + line;
n = lengthOf(s);  Same(n, 6000);
File.saveString(s, path);
n = File.length(path);  Same(n, 6000);
t = File.openAsString(path);
n = lengthOf(t);  Same(n, 6001);
File.saveString("abc\n", path);
t = File.openAsString(path);
n = lengthOf(t);  Same(n, 4);
// openAsRawString adds nothing: n bytes when given n, and with none a 2,000,000-byte file whole
File.saveString(s, path);
t = File.openAsRawString(path, 100);
n = lengthOf(t);  Same(n, 100);
big = "0123456789";
for (i = 0; i < 5; i++) big = big + big + big + big + big + big + big + big + big + big;
File.saveString(big + big, path);
t = File.openAsRawString(path);
n = lengthOf(t);  Same(n, 2000000);
q = File.delete(path);

//// a-bare-number-in-a-string-loses-digits
s = "" + 1792099677956;   Same(s, "1.7921E12");
s = d2s(1792099677956, 0); Same(s, "1792099677956");
s = "" + 123456789012;    Same(s, "1.2346E11");
s = "" + 1234567;         Same(s, "1234567");
s = "" + 0.086250007;     Same(s, "0.08625");
s = d2s(0.086250007, 9);  Same(s, "0.086250007");
s = "known=" + 0.086250007;
Same(s, "known=0.08625");
// Dialog.getNumber()'s value put straight into a string is written by Java
q = call("ij.Macro.setOptions", "first=7 second=7 ");
Dialog.create("t");
Dialog.addNumber("First", 3);
Dialog.addNumber("Second", 3);
Dialog.show();
s = "" + Dialog.getNumber(); Same(s, "7.0");
n = Dialog.getNumber();
s = "" + n;                  Same(s, "7");
t = getTime();
s = "" + t;
e = indexOf(s, "E12");
ok = e > 0;
Same(ok, 1);
// where the switch begins: a whole number that fits a Java int is written whole
s = "" + 2147483647;      Same(s, "2147483647");
s = "" + 2147483648;      Same(s, "2.1475E9");
// any other value: four decimals, four significant digits below 0.1, nine digits
// in all above 10^5, zeros dropped; scientific from 10^9 and below 10^-5
s = "" + 1234.56789;      Same(s, "1234.5679");
s = "" + 123456.789;      Same(s, "123456.789");
s = "" + 98765432.123;    Same(s, "98765432.1");
s = "" + 0.001234567;     Same(s, "0.001235");
s = "" + 0.00001234567;   Same(s, "0.00001235");
s = "" + 2.5;             Same(s, "2.5");
s = "" + 1000000000.5;    Same(s, "1.0000E9");
s = "" + 0.0000099;       Same(s, "9.9000E-6");
s = "" + 0.000001234567;  Same(s, "1.2346E-6");
// arithmetic does not change the format: a count one rounding error above 3
// reads 3, but String.join, like Array.print, gives it four decimals beside a 3
c = 0.1 * 3 * 10;
ok = c == 3;              Same(ok, 0);
s = "" + c;               Same(s, "3");
a = newArray(3, c, 2147483648);
s = String.join(a, "|");  Same(s, "3|3.0000|2147483648.0000");
// a user function's value put straight into a string is written in full
function Third() { return 0.1 * 3; }
s = "" + Third();         Same(s, "0.30000000000000004");
x = Third();
s = "" + x;               Same(s, "0.3");

//// saveas-zip-is-lossless-and-open-gives-back-everything-a-tiff-does
newImage("pin", "8-bit", 4, 4, 1); run("Set Scale...", "distance=0 known=0 unit=pixel"); close();
d = getDirectory("temp") + "ijmtest 20 ";
q = call("java.lang.System.setProperty", "ijmtest20.zip", d + "zipped.zip");
q = call("java.lang.System.setProperty", "ijmtest20.tif", d + "zipped.tif");
// the ZIP's entries, its one entry's length less the TIFF's, whether they are equal; and the entry's name
Cmp = "var S = java.lang.System; var z = new java.util.zip.ZipFile(S.getProperty('ijmtest20.zip'));"
	+ " var es = z.entries(); var e = es.nextElement(); var n = 1; S.setProperty('ijmtest20.entry', e.getName());"
	+ " while (es.hasMoreElements()) { es.nextElement(); n++; }"
	+ " var b = z.getInputStream(e).readAllBytes(); z.close();"
	+ " var t = java.nio.file.Files.readAllBytes(new java.io.File(S.getProperty('ijmtest20.tif')).toPath());"
	+ " n + ' ' + (b.length - t.length) + ' ' + java.util.Arrays.equals(b, t);";
// a 2-channel 2-frame 16-bit image carrying each kind of metadata
newImage("zipped", "16-bit random", 40, 30, 2, 1, 2);
run("Duplicate...", "title=ref duplicate");
ref = getImageID();
selectImage("zipped");
run("Set Scale...", "distance=1 known=0.25 pixel=1 unit=micron");
Stack.setFrameInterval(2.5);
Property.set("k", "v");
Stack.setPosition(2, 1, 2);
setMetadata("Label", "lab");
run("Green");
setMinAndMax(100, 9000);
makeRectangle(3, 4, 5, 6);
run("Add Selection...");
Overlay.setPosition(2, 1, 2);
run("Select None");
saveAs("Tiff", d + "zipped.tif");
rename("zipped");
saveAs("ZIP", d + "zipped.zip");
close();
r = eval("script", Cmp);
Same(r, "1 0 true");
open(d + "zipped.zip");
back = getImageID();
f = getInfo("image.filename");        Same(f, "ijmtest 20 zipped.zip");
entry = call("java.lang.System.getProperty", "ijmtest20.entry");
t = getTitle();                       Same(t, entry);
// the entry: the entry, and so the title, is the ZIP file's name
s = "titled zipped when saved, opens as " + t;
Same(s, "titled zipped when saved, opens as ijmtest 20 zipped.tif");
imageCalculator("Difference create 32-bit stack", back, ref);
Stack.getStatistics(n, mean, min, max);
Same(max, 0);
close();
selectImage(back);
getPixelSize(u, w, h);
s = u + " " + w;                      Same(s, "microns 0.25");
fi = Stack.getFrameInterval();        Same(fi, 2.5);
p = Property.get("k");                Same(p, "v");
Stack.setPosition(2, 1, 2);
lab = getMetadata("Label");           Same(lab, "lab");
getLut(rr, gg, bb);
s = "" + rr[255] + " " + gg[255] + " " + bb[255];   Same(s, "0 255 0");
getMinAndMax(lo, hi);
s = "" + lo + " " + hi;                             Same(s, "100 9000");
Overlay.activateSelection(0);
Roi.getPosition(c, z, fr);
s = "" + c + " " + z + " " + fr;                    Same(s, "2 1 2");
getSelectionBounds(x, y, sw, sh);
s = "" + x + " " + y + " " + sw + " " + sh;         Same(s, "3 4 5 6");
// Opener.getTiffFileInfo reads the .tif and not the .zip
r = eval("script", "var O = Packages.ij.io.Opener; var S = java.lang.System;"
	+ " var a = O.getTiffFileInfo(S.getProperty('ijmtest20.tif')); var b = O.getTiffFileInfo(S.getProperty('ijmtest20.zip'));"
	+ " (a == null ? 'none' : 'some') + ' ' + (b == null ? 'none' : 'some');");
Same(r, "some none");
// a one-plane 32-bit piece cut by Duplicate: the entry is 2n + 12 bytes
// longer, n the length of its slice label, and a NaN comes back
close("*");
newImage("one", "32-bit black", 8, 8, 1);
setPixel(2, 3, NaN);
setMetadata("Label", "abcd");
run("Duplicate...", "title=piece");
saveAs("Tiff", d + "zipped.tif");
saveAs("ZIP", d + "zipped.zip");
r = eval("script", Cmp);
Same(r, "1 20 false");
open(d + "zipped.zip");
v = getPixel(2, 3);
ok = isNaN(v);
Same(ok, 1);
lab = getMetadata("Label");
Same(lab, "abcd");
q = File.delete(d + "zipped.zip");
q = File.delete(d + "zipped.tif");

//// open-on-a-half-written-tiff-or-zip-returns-an-image-and-carries-on
d = getDirectory("temp") + "ijmtest 20 half";
Cut = "var S = java.lang.System; var F = java.nio.file.Files;"
	+ " var b = F.readAllBytes(new java.io.File(S.getProperty('ijmtest20.whole')).toPath());"
	+ " F.write(new java.io.File(S.getProperty('ijmtest20.cut')).toPath(), java.util.Arrays.copyOf(b, (b.length / 2) | 0));"
	+ " '' + b.length;";
newImage("whole", "16-bit random", 200, 200, 3);
saveAs("Tiff", d + " whole.tif");
saveAs("ZIP", d + " whole.zip");
close("*");
ext = newArray("tif", "zip");
said = newArray("", "java.io.EOFException: Unexpected end of ZLIB input stream\n");
for (i = 0; i < 2; i++) {
	q = call("java.lang.System.setProperty", "ijmtest20.whole", d + " whole." + ext[i]);
	q = call("java.lang.System.setProperty", "ijmtest20.cut", d + "." + ext[i]);
	r = eval("script", Cut);
	ok = parseInt(r) > 100000;
	Same(ok, 1);
	// an image held current, which open() returning with nothing would leave current
	p = Printed('newImage("held", "8-bit black", 10, 10, 1); held = getImageID(); open(getDirectory("temp") + "ijmtest 20 half.'
		+ ext[i] + '"); Mark(nImages); ok = getImageID() != held; Mark(ok);');
	m = Marks();
	Same(m, "21");
	p = replace(p, "\r", "");
	Same(p, said[i]);
	close("*");
	q = File.delete(d + "." + ext[i]);
	q = File.delete(d + " whole." + ext[i]);
}

//// split-splits-on-each-character-of-its-separator-and-drops-empty-values-except-with-n-or-a-regex
CR = fromCharCode(13);
LF = fromCharCode(10);
TAB = fromCharCode(9);
// any other separator is a set of characters, and an empty value between two is dropped
t = split("a-b_c", "-_");          s = String.join(t, "|");  Same(s, "a|b|c");
t = split("a" + TAB + TAB + "b", "\t");  s = String.join(t, "|");  Same(s, "a|b");
// with none, white space
t = split("a  b" + TAB + "c");    s = String.join(t, "|");  Same(s, "a|b|c");
// "\n" reads lines: CRLF, CR and LF each end one, an empty line is kept, a last break adds none
t = split("a" + CR + LF + "b" + CR + LF + CR + LF + "c" + CR + LF, "\n");
s = String.join(t, "|");           Same(s, "a|b||c");
t = split("a" + CR + "b", "\n");   s = String.join(t, "|");  Same(s, "a|b");
// "," and ";" split on that one character and keep every value, the last included
t = split("a,,b,", ",");           s = String.join(t, "|");  Same(s, "a||b|");
t = split("a;;b", ";");            s = String.join(t, "|");  Same(s, "a||b");
// a separator in brackets is a regular expression, and keeps them too
t = split("a" + TAB + TAB + "b", "(" + TAB + ")");  s = String.join(t, "|");  Same(s, "a||b");
// an empty string gives no values at all
t = split("", ",");                n = t.length;  Same(n, 0);

//// file-delete-as-a-bare-statement-prints-1-to-the-log
d = getDirectory("temp") + "ijmtest 20 delete ";
File.saveString("x", d + "a.txt");
File.saveString("x", d + "b.txt");
p = Printed('d = getDirectory("temp") + "ijmtest 20 delete "; print("control"); q = File.delete(d + "a.txt"); File.delete(d + "b.txt");');
p = replace(p, "\r", "");
Same(p, "control\n1\n");
ok = File.exists(d + "b.txt");
Same(ok, 0);

//// file-copy-from-to-copies-byte-for-byte-and-aborts-when-from-is-missing
d = getDirectory("temp") + "ijmtest 20 copy ";
newImage("c", "8-bit random", 30, 20, 2, 1, 3);
saveAs("Tiff", d + "a.tif");
close();
Copy = 'd = getDirectory("temp") + "ijmtest 20 copy "; r = File.copy(d + ';
Runs(Copy + '"a.tif", d + "b.tif"); Mark(r);');
m = Marks();
Same(m, "0");
q = call("java.lang.System.setProperty", "ijmtest20.a", d + "a.tif");
q = call("java.lang.System.setProperty", "ijmtest20.b", d + "b.tif");
r = eval("script", "var S = java.lang.System; var F = java.nio.file.Files;"
	+ " '' + F.mismatch(new java.io.File(S.getProperty('ijmtest20.a')).toPath(), new java.io.File(S.getProperty('ijmtest20.b')).toPath());");
Same(r, -1);
open(d + "b.tif");
getDimensions(w, h, c, z, t);
s = "" + w + " " + h + " " + c + " " + z + " " + t;
Same(s, "30 20 2 1 3");
// a copy from a file that is not there stops the macro on that line, and only there
Fails('Mark(1); ' + Copy + '"none.tif", d + "c.tif"); Mark(2);', "Source file does not exist");
m = Marks();
Same(m, "1");
Runs(Copy + '"a.tif", d + "b.tif"); if (0) r = File.copy(d + "none.tif", d + "c.tif");');
q = File.delete(d + "a.tif");
q = File.delete(d + "b.tif");
q = File.delete(d + "c.tif");

//// escape-text-for-a-javascript-literal-by-looping-over-its-characters-not-with-replace
BS = fromCharCode(92);
// a control: the replacement holds two backslashes and an n
n = lengthOf("\\\\n");
Same(n, 3);
// a one-character pattern is replaced literally: both backslashes arrive, at
// the top of a macro and inside a function after two other replace calls alike
s = "at the top of a macro: " + replace("a\nb", "\n", "\\\\n");
Same(s, "at the top of a macro: a" + BS + BS + "nb");
s = AfterTwoReplaces("a\nb");
Same(s, "a" + BS + BS + "nb");
// a longer pattern is a regular expression, whose replacement makes the two one
s = replace("a\nb", "\nb", "\\\\nb");
Same(s, "a" + BS + "nb");
s = replace("a\"b", "\"", "\\\\\"");
Same(s, "a" + BS + BS + "\"b");
// the loop round-trips a quote, a backslash and a line break
orig = "q\"b" + BS + "n\nz";
lit = JsLiteral(orig);
back = eval("script", "\"" + lit + "\";");
Same(back, orig);
function AfterTwoReplaces(s) {
	s = replace(s, "\\\\", "\\\\\\\\");
	s = replace(s, "\"", "\\\\\"");
	s = replace(s, "\n", "\\\\n");
	return s;
}
function JsLiteral(s) {
	b = fromCharCode(92);
	out = "";
	for (i = 0; i < lengthOf(s); i++) {
		c = substring(s, i, i + 1);
		if (c == b) c = b + b;
		else if (c == "\"") c = b + "\"";
		else if (c == "\n") c = b + "n";
		out = out + c;
	}
	return out;
}

//// getdirectory-returns-backslashes-on-windows-and-a-generated-macro-s-string-literal-reads-them-as-escapes
os = getInfo("os.name");
if (!startsWith(os, "Windows")) Skip("not Windows");
// every keyword form: backslashes, and one at the end
keys = newArray("temp", "home", "imagej", "startup", "plugins", "macros", "luts", "cwd", "preferences", "downloads");
bad = "";
for (i = 0; i < keys.length; i++) {
	d = getDirectory(keys[i]);
	if (indexOf(d, "/") >= 0 || !endsWith(d, "\\")) bad = bad + keys[i] + " ";
}
Same(bad, "");
path = getDirectory("temp") + "ijmtest 20 dir.tif";
newImage("d", "8-bit black", 4, 4, 1);
saveAs("Tiff", path);
close();
open(path);
d = File.directory;
back = endsWith(d, "\\");
Same(back, 1);
close();
q = File.delete(path);
// written into a generated macro, the path is read as escapes
d = "C:\\Users\\me\\AppData\\Local\\Temp\\";
Runs("if (1) {} s = \"" + d + "x.txt\"; Mark(s);");
m = Marks();
Same(m, "C:UsersmeAppDataLocalTempx.txt");
Runs("if (1) {} s = \"C:\\temp\\new\\x.tif\"; Mark(s);");
m = Marks();
Same(m, "C:\temp\new" + "x.tif");
Fails("if (1) {} s = \"" + d + "\"; Mark(s);", "';' expected");
// the fix: forward slashes; doubled backslashes read back too
f = replace(d, "\\\\", "/");
Runs("if (1) {} s = \"" + f + "x.txt\"; Mark(s);");
m = Marks();
Same(m, "C:/Users/me/AppData/Local/Temp/x.txt");
g = replace(d, "\\\\", "\\\\\\\\");
Runs("if (1) {} s = \"" + g + "\"; Mark(s);");
m = Marks();
Same(m, d);

//// print-clear-creates-the-log-window [windows]
if (isOpen("Log")) { selectWindow("Log"); run("Close"); }
ok = isOpen("Log");    Same(ok, 0);
print("\\Clear");
ok = isOpen("Log");    Same(ok, 1);
s = getInfo("log");    Same(s, "");

//// a-log-cleared-for-a-progress-readout-loses-its-per-item-lines [windows]
print("\\Clear");
print("item 1 skipped");
print("item 2 failed");
s = getInfo("log");    Same(s, "item 1 skipped\nitem 2 failed\n");
// a clear deletes every line before it
print("\\Clear");
print("2 of 10");
s = getInfo("log");    Same(s, "2 of 10\n");

//// a-save-onto-a-file-another-program-has-open-stops-the-macro-renaming-the-file-onto-itself-tests-for-it
os = getInfo("os.name");
if (indexOf(os, "Windows") < 0) Skip("the lock is a Windows one");
path = getDirectory("temp") + "ijm rulebook open file.txt";
File.saveString("kept\n", path);
ok = File.rename(path, path);
Same(ok, 1);
// another program's open file, as Excel holds one: reading shared, writing and deleting not
q = eval("script", "var o = Packages.com.sun.nio.file.ExtendedOpenOption, set = new Packages.java.util.HashSet();"
	+ "set.add(Packages.java.nio.file.StandardOpenOption.READ); set.add(o.NOSHARE_WRITE); set.add(o.NOSHARE_DELETE);"
	+ "Packages.ij.IJ.setProperty('ijmtest.held', Packages.java.nio.channels.FileChannel.open(Packages.java.nio.file.Paths.get('" + replace(path, "\\\\", "/") + "'), set)); 'held';");
Same(q, "held");
ok = File.rename(path, path);
Same(ok, 0);
ok = File.delete(path);
Same(ok, 0);
Fails("Mark(1); File.saveString('new', '" + replace(path, "\\\\", "/") + "'); Mark(2);", "");
m = Marks();  Same(m, "1");
Fails("Mark(1); File.append('more', '" + replace(path, "\\\\", "/") + "'); Mark(2);", "");
m = Marks();  Same(m, "1");
q = eval("script", "Packages.ij.IJ.getProperty('ijmtest.held').close(); Packages.ij.IJ.setProperty('ijmtest.held', null); '';");
s = File.openAsString(path);
Same(s, "kept\n");
Runs("File.saveString('new', '" + replace(path, "\\\\", "/") + "');");
ok = File.delete(path);
// a missing file reads as in use, so File.exists comes first
ok = File.rename(path, path);
Same(ok, 0);
