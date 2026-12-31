// IJM Book of Laws tests: The parser. One check per [TESTED] entry, named by the
// slug of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// A child macro that runs "if (1) {}" first is in strict syntax, as real code
// is after its first if; the rulebook's messages are the strict ones unless an
// entry says otherwise (a-macro-starts-in-loose-syntax-and-its-first-if-ends-it).

//// 1-a-user-call-may-not-begin-the-right-of-a-compound-assignment
Runs("n = 1; n += 2;");
Fails("function N() { return 2; } n = 1; n += N();", "'=' expected");
Fails('function S() { return "b"; } n = "a"; n += S();', "'=' expected");
Runs("function N() { return 2; } n = 1; n = n + N();");

//// 2-a-string-returning-call-may-not-lead-an-operator
Def = 'function S() { return "abc"; } ';
Fails(Def + 's = S() + ",";', "Numeric return value expected");
Fails(Def + 'if (S() == "abc") x = 1;', "Numeric return value expected");
Runs(Def + 's = "" + S() + ","; x = S(); if (x == "abc") y = 1;');
Runs("function N() { return 6; } if (N() > 5) x = 1; if (N() == 6) y = 1;");
// return F(); of a string too, and assigned first it returns
Fails(Def + 'function G() { return S(); } x = G();', "Numeric return value expected");
Runs(Def + 'function G() { v = S(); return v; } x = G(); Mark(x);');
m = Marks();
Same(m, "abc");
// an element of newArray too, first or after strings, and assigned first it is held
Fails(Def + 'a = newArray(S(), "x");', "Numeric return value expected");
Fails(Def + 'a = newArray("x", S());', "Numeric return value expected");
Runs(Def + 'v = S(); a = newArray("x", v, toUpperCase("de"), "f" + S()); x = a[1] + a[2] + a[3]; Mark(x);');
m = Marks();
Same(m, "abcDEfabc");
Runs("function N() { return 6; } a = newArray(1, N()); Mark(a[1]);");
m = Marks();
Same(m, "6");
// with errors ignored the element is 0 and the macro runs on
e = Ignoring(Def + 'a = newArray("x", S()); Mark(a[1]);');
m = Marks();
Same(m, "0");
// a string built-in as a user function's argument
Def = 'function G(v) { return v; } newImage("t", "8-bit", 4, 4, 1); ';
Fails(Def + 'Property.set("k", "v"); x = G(Property.get("k"));', "Numeric return value expected");
Runs(Def + 's = "ab"; p = "a/b.tif"; w = G(d2s(1, 2)); x = G(toUpperCase(s)); y = G(getTitle()); z = G(File.getName(p));');

//// 3-what-an-argument-may-hold
Def = "if (1) {} function N() { return 6; } function U(p) { return p; } ";
// a comparison fails in all three readers; ImageJ's boolean reader takes one
Fails(Def + "x = U(6 == 6);", "')' expected");
Fails(Def + "print(6 < 9);", "')' expected");
Fails(Def + 'List.set("k", 6 == 6);', "')' expected");
Fails(Def + "x = d2s(6 == 6, 0);", "',' expected");
Runs(Def + "autoUpdate(6 == 6);");
// the flags it reads take a comparison, of strings too: autoUpdate's, setBatchMode's,
// setOption's value, and those of these Overlay., Roi., Plot. and RoiManager. functions
Img = 'newImage("t", "8-bit", 8, 8, 1); makeRectangle(1, 1, 3, 3); run("Add Selection..."); ';
Runs(Def + 's = "ab"; autoUpdate(s == "ab"); b = is("Batch Mode"); setBatchMode(b == 1);');
// setBatchMode reads an argument that starts with a string as a string
Fails(Def + 's = "ab"; setBatchMode(s == "ab");', "')' expected");
Runs(Def + Img + "Overlay.drawLabels(6 == 6); Overlay.useNamesAsLabels(6 == 6); Overlay.selectable(6 == 6); Roi.setAntiAlias(6 == 6);");
Runs(Def + 'Plot.create("p", "x", "y", newArray(1, 2), newArray(1, 2)); Plot.setLogScaleX(6 == 6); Plot.setLogScaleY(6 == 6); Plot.freeze(6 == 6); Plot.enableLive(6 == 6);');
// the RoiManager. flags are ImageJ settings, so each is given its own value back
Get = "var P = Packages.ij.Prefs; var f = java.lang.Class.forName('ij.plugin.frame.RoiManager').getDeclaredField('restoreCentered');"
	+ " f.setAccessible(true); '' + (P.showAllSliceOnly ? 1 : 0) + ',' + (f.get(null) ? 1 : 0) + ',' + (P.useNamesAsLabels ? 1 : 0);";
was = eval("script", Get);
pv = split(was, ",");
Runs(Def + "RoiManager.associateROIsWithSlices(" + pv[0] + " == 1); RoiManager.restoreCentered(" + pv[1] + " == 1); RoiManager.useNamesAsLabels(" + pv[2] + " == 1);");
now = eval("script", Get);
Same(now, was);
// the comparison's value is what arrives
Runs(Def + 'setOption("ExpandableArrays", 6 == 6); a = newArray(1); a[3] = 1;');
Fails(Def + 'setOption("ExpandableArrays", 6 == 7); a = newArray(1); a[3] = 1;', "Index (3) out of range");
Fails(Def + Img + 'Overlay.addSelection("red", 6 == 6);', "')' expected");
// a user call leading * fails in print; a string element leading + fails in a user function only
Fails(Def + "print(N() * 2);", "')' expected");
Fails(Def + 't = newArray("ab", "cd"); x = U(t[0] + "x");', "')' expected");
Runs(Def + 't = newArray("ab", "cd"); print(t[0] + "x"); v = newArray(6, 2); x = U(v[0] + 1);');
// four shapes that parse and deliver a wrong value
function N() { return 6; }
function U(p) { return p; }
n = 6;
s = "ab";
x = U(n + 1);         Same(x, 7);
x = U(n + "x");       Same(x, NaN);    // ijm-lint: ok, the shape under test
label = n + " cells"; Same(label, NaN);    // ijm-lint: ok, the shape under test
List.set("k", N() + 1);
v = List.get("k");    Same(v, "61");
// a numeric built-in leading is read as a number
List.set("k", abs(6) + 1);
v = List.get("k");    Same(v, "7");
p = Printed("print(abs(6) + 1); print(abs(6) * 2);");
Same(p, "7\n12\n");
x = U((s + "x"));     Same(x, NaN);
eq = 0;
if (("" + s) == ("" + s)) eq = 1;
Same(eq, 0);
a = "2";
b = 2;
eq = 0;
if (("" + a) == ("" + b)) eq = 1;
Same(eq, 1);
x = d2s("ab", 0);     Same(x, NaN);
x = d2s(s + "x", 0);  Same(x, NaN);
// the remedies
Runs(Def + "a = 1; b = 1; x = U((a == b)); ok = a == b; y = U(ok);");
Fails(Def + 's = "ab"; ok = s == "ab";', "';' expected");

//// 4-an-array-returning-call-may-not-be-a-built-in-s-argument
// a built-in that takes an array refuses a user call's, at the call; with an
// ImageJ instance the error dialog brackets the call (without one, dialog
// options let a dialog be built headless)
inst = eval("script", "'' + (Packages.ij.IJ.getInstance() != null);");
NL = fromCharCode(10);
Def = 'function MethodList() { return newArray("a", "b"); } current = "a"; ';
if (inst != "true") Def = Def + 'q = call("ij.Macro.setOptions", "x"); ';
Def = Def + 'Dialog.create("t"); Mark(1);' + NL;
if (inst == "true") Watch("Macro Error", "");
Fails(Def + 'Dialog.addChoice("Method", MethodList(), current);' + NL + "Mark(2);", "Array expected");
m = Marks();
Same(m, "1");
if (inst == "true") {
	w = Watched();
	k = indexOf(w, 'Array expected in line 2 Dialog . addChoice ( "Method" , <MethodList> ( ) , current ) ;');
	ok = k >= 0;
	Same(ok, 1);
}
Runs(Def + 'items = MethodList(); Dialog.addChoice("Method", items, current);');
Fails("function F() { return newArray(7, 8, 9); } Array.print(F());", "Array expected");
// Array.concat takes it as 0, with no error (a string it keeps); a user function takes it whole
function F() { return newArray(7, 8, 9); }
function Len(arr) { return arr.length; }
c = Array.concat(newArray(1), F());    // ijm-lint: ok, the shape under test
n = c.length;
Same(n, 2);
Same(c[1], 0);
c = Array.concat(newArray(1), "s");
Same(c[1], "s");
n = Len(F());    // ijm-lint: ok, the shape under test
Same(n, 3);
n = Len(newArray(1, 2, 3));
Same(n, 3);
// Array.concat refuses an array's property
Def = "if (1) {} a = newArray(1, 2); c = newArray(0); ";
Fails(Def + "c = Array.concat(c, a.length);", "';' expected");
Fails(Def + "c = Array.concat(a.length, c);", "';' expected");
Runs(Def + "n = a.length; c = Array.concat(c, n); c = Array.concat(c, d2s(a.length, 0));");

//// 5-some-dotted-built-ins-refuse-a-string-returning-call
Def = 'function Hue() { return "red"; } function Num() { return 0; } newImage("t", "8-bit", 8, 8, 1); makeRectangle(1, 1, 3, 3); ';
Fails(Def + "Overlay.addSelection(Hue(), 1);", "')' expected");
Runs(Def + 's = toUpperCase(Hue()); t = d2s(Num(), 0); c = Hue(); Overlay.addSelection(c, 1); Overlay.activateSelection(Num());');
// with dialog options set, a headless macro may build a dialog it never shows
Runs(Def + 'q = call("ij.Macro.setOptions", "x"); Dialog.create("t"); Dialog.addMessage(Hue());');
// a parameter is typed by its value, and a user call may take a property
Runs(Def + 'function Add(c) { Overlay.addSelection(c, 1); } Add(Hue());');
function RegionColor(i) { return "red"; }
newImage("t", "8-bit", 8, 8, 1);
c = RegionColor(Overlay.size);
Same(c, "red");

//// a-call-returning-a-number-is-fine-in-these-positions
function N() { return 1; }
function U(p) { return p; }
x = 0;  if (N()) x = 1;   Same(x, 1);
x = 0;  if (!N()) x = 1;  Same(x, 0);
print(N());
s = d2s(N(), 0);          Same(s, "1");
x = U(N());               Same(x, 1);
q = call("ij.Macro.setOptions", "x");
Dialog.create("t");
Dialog.addMessage(N());
k = 0;
for (i = 0; i < N(); i++) k++;
Same(k, 1);
a = newArray(5, 6);
x = a[N()];               Same(x, 6);
x = N() + N();            Same(x, 2);

//// and-do-not-short-circuit
var Calls = 0;
function Side() { Calls = Calls + 1; return 1; }
Fails("a = newArray(1); i = 5; if (i < a.length && a[i] == 0) x = 1;", "Index (5) out of");
Runs("a = newArray(1); i = 5; if (i < a.length) { if (a[i] == 0) x = 1; }");
if (0 && Side()) x = 1;
Same(Calls, 1);
if (1 || Side()) x = 1;
Same(Calls, 2);

//// after-a-string-numbers-next-to-each-other-are-added-first
a = 6;
b = 1;
s = "" + 6 + 1;                    Same(s, "7");      // ijm-lint: ok, the shape under test
s = "" + a + b;                    Same(s, "7");
s = "x" + (a) + (b);               Same(s, "x7");
s = "x" + 2 - 1;                   Same(s, "x1");
s = "x" + a + b + "y" + a + b;     Same(s, "x7y7");
// the remedies: a string between them, or d2s each
s = "" + a + "," + b;              Same(s, "6,1");
s = "x" + d2s(a, 0) + d2s(b, 0);   Same(s, "x61");

//// true-is-1-a-boolean-concatenates-as-1-or-0
s = "" + true;
Same(s, "1");
s = "" + false;
Same(s, "0");
n = parseInt("" + true);
Same(n, 1);
n = parseInt("" + false);
Same(n, 0);
ok = true == 1;
Same(ok, 1);
ok = false == 0;
Same(ok, 1);
// a checkbox's value into a key=value line and back
q = call("ij.Macro.setOptions", "keep");
Dialog.create("ijmtest 13 flags");
Dialog.addCheckbox("Keep", false);
Dialog.addCheckbox("Drop", true);
Dialog.show();
k = Dialog.getCheckbox();
d = Dialog.getCheckbox();
List.setList("keep=" + k + "\ndrop=" + d);
k = parseInt(List.get("keep"));
d = parseInt(List.get("drop"));
List.clear();
Same(k, 1);
Same(d, 0);

//// a-built-in-s-name-is-not-available-for-a-variable-or-a-function
Fails("function P(fill) { if (fill == 1) x = 1; } P(1);", "Number or numeric function expected");
Fails("function P(floor) { if (floor == 1) x = 1; } P(1);", "'(' expected");
Runs("function P(fil) { if (fil == 1) x = 1; } P(1);");
// a namespace head: read, or as a function's name, '.' expected; assigned, or
// as a parameter, a Java exception
Fails("x = Color;", "'.' expected");
Fails("Color = 1;", "NullPointerException");
Fails("function P(Color) { if (Color == 1) x = 1; } P(1);", "NullPointerException");
Fails("function Roi() { return 1; } x = Roi();", "'.' expected");
Fails("if (1) {} dump = 1;", "';' expected");
Fails('newImage("h", "8-bit", 4, 4, 1); getHistogram(v, sin, 256);', "");

//// a-function-s-name-is-not-available-for-a-variable
// the definition sits after the use, and each shape aborts before its next line
F = "\nfunction Twin(n) { return n; }\n";
Fails("if (1) {} Mark(1); Twin = newArray(3); Mark(2);" + F, "'(' expected");
m = Marks();  Same(m, "1");
Fails("var Twin;\nif (1) {} function SetTwin() { Twin = newArray(3); } Mark(1); SetTwin(); Mark(2);" + F, "");
m = Marks();  Same(m, "1");
Fails("var Twin = 3;\nif (1) {} Mark(1); x = Twin; Mark(2);" + F, "");
Fails("if (1) {} function G() { Twin = 1; } Mark(1); G(); Mark(2);" + F, "");
m = Marks();  Same(m, "1");
Fails("if (1) {} function G(Twin) { return Twin + 1; } Mark(1); x = G(2); Mark(2);" + F, "");
m = Marks();  Same(m, "1");
Fails("if (1) {} Mark(1); Twin[0] = 1; Mark(2);" + F, "");
m = Marks();  Same(m, "1");
// the control: a longer name beside it runs, and so does the call
Runs("if (1) {} TwinText = newArray(3); x = Twin(1);" + F);

//// a-call-to-a-function-no-file-defines-fails-only-when-it-runs
Runs("if (0) Nowhere(1);");
Runs("function Never() { Nowhere(1); } x = 1;");
Fails("Mark(1); Nowhere(1); Mark(2);", "Undefined identifier");
m = Marks();
Same(m, "1");

//// a-call-with-the-wrong-number-of-arguments-fails-at-the-call
Def = "function T(a, b, c) { Mark(1); } ";
Runs(Def + "if (0) T(1, 2);");
Fails(Def + "T(1, 2);", "");
m = Marks();
Same(m, "");
Fails(Def + "T(1, 2, 3, 4);", "");
m = Marks();
Same(m, "");
Runs(Def + "T(1, 2, 3);");
m = Marks();
Same(m, "1");

//// between-strings-ignores-case-the-string-functions-do-not
a = "ROITool";
b = "roitool";
eq = 0;  if (a == b) eq = 1;   Same(eq, 1);
ne = 0;  if (a != b) ne = 1;   Same(ne, 0);
lt = 0;  if (a < b) lt = 1;  if (b < a) lt = 1;  Same(lt, 0);
Same(startsWith(a, "roi"), 0);
Same(endsWith(a, "tool"), 0);
Same(indexOf(a, "roi"), -1);
Same(matches(a, b), 0);

//// return-a-b-returns-a-and-return-s-x-throws
function Gt(a, b) { return a > b; }    // ijm-lint: ok, the shape under test
function GtP(a, b) { return (a > b); }
Same(Gt(3, 5), 3);
Same(GtP(3, 5), 0);
Same(GtP(5, 3), 1);
Fails('function R(s) { return (s == "x"); } y = R("x");', "String enclosed in parens");
Fails('function R(s) { return (toLowerCase(s) == "abc"); } y = R("ABC");', "String enclosed in parens");
Fails("function Gt(a, b) { return a > b; } if (Gt(3, 5)) x = 1;", "Boolean expression expected");

//// lengthof-x-s-aborts-with-a-variable-first-it-reads-no-sum
// with a variable first, the parser stops at the plus, the macro ends, and
// nothing in the statement runs: the three shapes of the entry
Fails("if (1) {} x = \"ab\"; Mark(1); n = lengthOf(x + \"cd\"); Mark(2);", "')' expected");
m = Marks();  Same(m, "1");
Fails("if (1) {} x = \"ab\"; Mark(1); Mark(1 + lengthOf(x + \"cd\")); Mark(2);", "')' expected");
m = Marks();  Same(m, "1");
Fails("if (1) {} x = \"abcdef\"; Mark(1); Mark(substring(x, lengthOf(x + \"z\") - 3, 6)); Mark(2);", "')' expected");
m = Marks();  Same(m, "1");
// run with errors ignored, the interpreter records another error and runs on
// with the variable's length
e = Ignoring("if (1) {} x = \"ab\"; n = lengthOf(x + \"cd\"); Mark(n);");
Same(e, "Statement cannot begin with ')'");
m = Marks();  Same(m, "2");
// with a string literal first it is the whole sum
x = "ab";
n = lengthOf("" + x + "cd");   Same(n, 4);
n = lengthOf("zz" + x);        Same(n, 4);
// the fix: assign the sum first
p = x + "cd";
n = lengthOf(p);               Same(n, 4);

//// a-b-k-aborts-and-as-a-statement-take-an-element-only-by-one-name-or-number
Runs("if (1) {} a = newArray(4); k = 1; a[k]++; a[2]++; a[k] ++ ; a[k]--; a[k]++; Mark(\"\" + a[1] + \",\" + a[2]);");
m = Marks();  Same(m, "2,1");
Head = "if (1) {} a = newArray(4); b = newArray(1, 2); k = 0; c = 0; function f() { return 1; } Mark(1); ";
shapes = newArray("a[b[k]]++;", "a[c + 1]++;", "a[(k)]++;", "a[f()]++;", "a[-1 + 2]++;", "a[b[k]]--;", "a[c + 1]--;");
got = "";
for (i = 0; i < shapes.length; i++) {
	code = Head + shapes[i] + " Mark(2);";
	Fails(code, "'=', '+=', '-=', '*=' or '/=' expected");
	m = Marks();
	got = got + m;
}
Same(got, "1111111");
// behind a false if it loads and runs past
Runs("if (1) {} a = newArray(4); b = newArray(1, 2); k = 0; if (0) a[b[k]]++;");
// the fix
Runs("if (1) {} a = newArray(4); b = newArray(1, 2); k = 0; a[b[k]] += 1; Mark(a[1]);");
m = Marks();  Same(m, "1");

//// a-number-literal-is-exact-to-15-significant-figures-parsefloat-always-is
r = 7.0710678118654755;    // ijm-lint: ok, the shape under test
ok = r == sqrt(50);
Same(ok, 0);
r = parseFloat("7.0710678118654755");
ok = r == sqrt(50);
Same(ok, 1);
// 300 literals of 15 significant figures, each against parseFloat of its own text,
// in a macro of their own; and 300 of 17, the control that a miss can be seen
function Off(figures) {
	random("seed", 246);
	code = "if (1) {} n = 0;\n";
	for (i = 0; i < 300; i++) {
		x = 1 + 9 * random();
		f = "%." + (figures - 1) + "f";
		t = String.format(f, x);
		code = code + "if (" + t + " != parseFloat(\"" + t + "\")) n++;\n";
	}
	code = code + "Mark(n);\n";
	Runs(code);
	m = Marks();
	return parseInt(m);
}
n15 = Off(15);
Same(n15, 0);
n17 = Off(17);
some = n17 > 0;
Same(some, 1);

//// a-raw-line-break-inside-a-string-literal-loads-and-fails-when-the-statement-runs
NL = fromCharCode(10);
Broken = 's = "ab' + NL + 'cd";' + NL;
Runs("if (0) {" + NL + Broken + "}");
Runs("function Never() {" + NL + Broken + "}");
Fails("if (1) {} Mark(1);" + NL + Broken + "Mark(2);", "';' expected");
m = Marks();
Same(m, "1");

//// file-lastmodified-path-returns-a-string
p = getDirectory("temp") + "ijmtest 02 lastModified.txt";
File.saveString("x", p);
t = File.lastModified(p);
n = lengthOf(t);
Same(n, 13);
u = File.lastModified(p) + 1000;
Same(u, t + "1000");
Fails('p = getDirectory("temp") + "ijmtest 02 lastModified.txt"; x = File.lastModified(p) > File.lastModified(p);', "");
v = d2s(parseFloat(t), 0);
Same(v, t);
q = File.delete(p);

//// a-string-built-in-as-a-bare-statement-prints-its-result-to-the-log
// each a statement of its own; an assigned call prints nothing
Pre = 'newImage("TheTitle", "8-bit", 4, 4, 1); s = "abc"; q = call("java.lang.System.setProperty", "ijmtest02.k", "old"); ';
p = Printed(Pre + 'print("control"); getTitle(); toUpperCase(s); call("java.lang.System.setProperty", "ijmtest02.k", "new"); q = getTitle();');
Same(p, "control\nTheTitle\nABC\nold\n");
// a numeric built-in too, a bare string, number or bracket, and s.length; an
// empty value, NaN, a user call and an array print nothing
p = Printed(Pre + 'abs(-3); Math.abs(-2); "text"; 7; (1 + 2); s.length; List.get("none"); parseInt("x"); function U() { return "u"; } U(); Array.sort(newArray(2, 1));');
Same(p, "3\n2\ntext\n7\n3\n3\n");
q = call("java.lang.System.setProperty", "ijmtest02.k", "");

//// a-macro-starts-in-loose-syntax-and-its-first-if-ends-it
Runs("r = d2s(6 2); Mark(r);");
m = Marks();
Same(m, "6.00");
Fails("if (1) {} r = d2s(6 2);", "',' expected");
Fails('s = "ab"; x = s == "ab";', "Statement cannot begin with '=='");
Fails('if (1) {} s = "ab"; x = s == "ab";', "';' expected");
// while and do end it too; a for turns it off while it runs, and only then
Fails("k = 0; while (k < 1) k++; r = d2s(6 2);", "',' expected");
Fails("k = 0; do { k++; } while (k < 1); r = d2s(6 2);", "',' expected");
Fails("for (i = 0; i < 1; i++) { r = d2s(6 2); }", "',' expected");
Runs("for (i = 0; i < 1; i++) {} r = d2s(6 2);");
// the for puts back what it found, so an if inside it ends it only until the loop
// ends; a return from inside the loop skips that
Runs("for (i = 0; i < 1; i++) { if (1) {} } r = d2s(6 2);");
Fails("function F() { for (i = 0; i < 2; i++) return 1; } z = F(); r = d2s(6 2);", "',' expected");

//// multiple-return-built-ins-write-into-their-arguments
newImage("r", "8-bit ramp", 4, 4, 2, 3, 4);
// a loop counter passed in is overwritten, here by the minimum, 0, on every pass
k = 0;
for (i = 0; i < 3; i++) { getRawStatistics(n, mean, i); k++; if (k == 10) i = 99; }
Same(k, 10);
k = 0;
for (i = 0; i < 3; i++) { getRawStatistics(n, mean, lo); k++; if (k == 10) i = 99; }
Same(k, 3);
// the order is absolute: with std left out, std lands where the histogram was meant to
getRawStatistics(n, mean, min, max, std, hist);
getRawStatistics(n2, mean2, min2, max2, hist2);
Same(hist2, std);
n = hist.length;
Same(n, 256);
c = 9;  z = 9;  t = 9;
Stack.setPosition(2, 1, 3);
Stack.getPosition(c, z, t);
s = "" + c + " " + z + " " + t;
Same(s, "2 1 3");

//// a-comment-with-a-broken-end-swallows-the-code-after-it
// statements between a broken end and the next comment's end never run
Runs("Mark('a');\n/* one * /\nMark('b');\n/* two */\nMark('c');");
m = Marks();  Same(m, "ac");
Runs("Mark('a');\n/* one */\nMark('b');\n/* two */\nMark('c');");
m = Marks();  Same(m, "abc");
// a function lost that way: the macro loads, and stops at the first call
Fails("Mark('a');\nx = Lost();\nMark('b');\n/* one * /\nfunction Lost() { return 1; }\n/* two */", "");
m = Marks();  Same(m, "a");
Runs("x = Kept();\n/* one */\nfunction Kept() { return 1; }\n/* two */");
