// IJM Book of Laws tests: Variables and scope. One check per [TESTED] entry, named
// by the slug of its heading. The format and the assertions: run.ijm, lib.ijm.

//// var-x-with-no-initializer-reads-as-0
var x;
Same(x, 0);

//// reading-a-name-that-was-never-declared-throws-when-its-line-runs
Runs("if (0) x = NeverDeclared;");
Fails("Mark(1); x = NeverDeclared; Mark(2);", "Undefined variable");
m = Marks();
Same(m, "1");
// a name assigned only inside another function counts as never declared
Fails("function F() { y = 1; } F(); x = y;", "Undefined variable");

//// a-function-can-read-an-outer-variable-but-cannot-write-one
var Count = 0;
var Arr = newArray(0, 0);
total = 5;
a = newArray(1, 2);
function Read() { return total + a[1]; }
function ReadDeeper() { return Read(); }
function Write() { total = 99; Count = 7; Arr[0] = 8; }    // ijm-lint: ok, the shape under test
function Shadow(Count) { Count = 50; }
Same(ReadDeeper(), 7);
Write();
Same(total, 5);
Same(Count, 7);
Same(Arr[0], 8);
Shadow(1);
Same(Count, 7);
Fails("a = newArray(1, 2); function W() { a[0] = 9; } W();", "Undefined identifier");

//// return-s-of-a-variable-the-main-code-set-without-var-gives-nan-for-a-string-and-aborts-for-an-array
S = "abc";
N = 7;
A = newArray(4, 5, 6);
var VS = "abc";
function RetS() { return S; }
function RetSIf(x) { if (x < 0) return "neg"; return S; }
function RetTrail() { return S + ""; }
function RetUp() { return RetS(); }
function RetN() { return N; }
function RetElem() { return A[1]; }
function RetLead() { return "" + S; }
function RetCopy() { cpT = S; return cpT; }
function RetVS() { return VS; }
r = RetS();          Same(r, NaN);
r = RetSIf(1);       Same(r, NaN);
r = RetTrail();      Same(r, NaN);
r = RetUp();         Same(r, NaN);
r = RetN();          Same(r, 7);
r = RetElem();       Same(r, 5);
r = RetLead();       Same(r, "abc");
r = RetCopy();       Same(r, "abc");
r = RetVS();         Same(r, "abc");
// the NaN reads as a value: a comparison with the string is false, and print writes NaN
k = "unequal";
r = RetS();
if (r == "abc") k = "equal";
Same(k, "unequal");
p = Printed('S = "abc"; function F() { return S; } r = F(); print("[" + r + "]");');
Same(p, "[NaN]\n");
// an array stops the macro at the caller's assignment; in parentheses the return itself stops it
Fails('A = newArray(4, 5, 6); function F() { return A; } Mark(1); r = F(); Mark(2);', "'[' or '.' expected");
m = Marks();
Same(m, "1");
Fails('S = "abc"; function F() { return (S); } r = F();', "String enclosed in parens");

//// inside-a-function-a-var-s-name-is-the-global
var Path = "kept";
function Helper() { Path = "x"; }
Helper();
Same(Path, "x");

//// arrays-pass-by-reference-and-b-a-aliases
function SetFirst(arr) { arr[0] = 999; }
function Grow(arr) { arr = Array.concat(arr, 4); }
a = newArray(1, 2, 3);
SetFirst(a);
Same(a[0], 999);
b = a;
b[1] = 888;
Same(a[1], 888);
Grow(a);
n = a.length;
Same(n, 3);
c = Array.concat(newArray(0), a);
c[2] = 777;
Same(a[2], 3);

//// newarray-x-with-one-numeric-argument-is-a-length-never-a-value
a = newArray(3);
n = a.length;  Same(n, 3);
Same(a[0], 0);
b = newArray(0.30);    // ijm-lint: ok, the shape under test
n = b.length;  Same(n, 0);
v = 0.30;
c = newArray(v);
n = c.length;  Same(n, 0);
d = newArray(1.00, 0.30);
n = d.length;  Same(n, 2);
Same(d[0], 1);
e = newArray("x");
n = e.length;  Same(n, 1);
Same(e[0], "x");

//// an-array-element-holds-a-number-or-a-string-never-an-array-so-a-list-per-group-lies-in-one-flat-array
Fails("b = newArray(1, 2); a = newArray(2); Mark(1); a[0] = b; Mark(2);", "Arrays of arrays not supported");
m = Marks();  Same(m, "1");
Fails("b = newArray(1, 2); Mark(1); c = newArray(b, 3); Mark(2);", "'[' or '.' expected");
m = Marks();  Same(m, "1");
c = Array.concat(newArray(1, 2), newArray(3, 4, 5));
n = c.length;  Same(n, 5);
Same(c[2], 3);
// a fixed block of 4 a group: group 0's fifth item lands on group 1's first,
// and a slot nobody wrote reads 0
flat = newArray(2 * 4);
for (i = 0; i < 5; i++) flat[0 * 4 + i] = 1;
Same(flat[4], 1);
Same(flat[5], 0);
// start positions: each group takes the room it needs
store = newArray(0);
starts = newArray(2);
starts[0] = store.length;
store = Array.concat(store, newArray(1, 1, 1, 1, 1));
starts[1] = store.length;
store = Array.concat(store, newArray(2, 2));
k = starts[1] + 1;
v = store[k];
Same(v, 2);

//// a-write-past-an-array-s-end-grows-the-array-a-read-past-its-end-aborts
flat = newArray(12);
flat[12] = 7;
n = flat.length;  Same(n, 13);
flat[100] = 8;
n = flat.length;  Same(n, 101);
v = flat[50];
gap = isNaN(v);
Same(gap, 1);
Same(flat[5], 0);
words = newArray("a", "b");
words[3] = "d";
n = words.length;  Same(n, 4);
Same(words[2], "undefined");
Fails("flat = newArray(12); Mark(1); v = flat[200]; Mark(2);", "Index (200) out of 0-11 range");
m = Marks();  Same(m, "1");
Runs("if (0) { flat = newArray(12); v = flat[200]; }");
// ExpandableArrays off makes the write end the run as well; put back at once
Fails("setOption(\"ExpandableArrays\", false); flat = newArray(12); Mark(1); flat[12] = 1; Mark(2);", "Index (12) out of range");
setOption("ExpandableArrays", true);
m = Marks();  Same(m, "1");

//// a-macro-array-costs-44-bytes-an-element-and-array-concat-in-a-loop-costs-the-square-of-the-length
function Used() {
	q = call("java.lang.System.gc");
	q = call("java.lang.System.gc");
	u = IJ.currentMemory();
	return parseFloat(u);
}
// a reading is the change in the whole heap, so what another thread allocates or frees
// between its two ends counts in it (the window-shown run has such threads): the middle of three
function PerElement() {
	pe = newArray(3);
	for (pi = 0; pi < 3; pi++) {
		big = newArray(1);
		pb = Used();
		big = newArray(1000000);
		pa = Used();
		pe[pi] = (pa - pb) / 1000000;
	}
	big = newArray(1);
	Array.sort(pe);
	return pe[1];
}
per = PerElement();
near = abs(per - 44) < 4;
Same(near, 1);
// hidden in batch mode: a shown image also holds the buffer it is drawn from
list = newArray(1);
setBatchMode(true);
before = Used();
newImage("m", "32-bit black", 3163, 3163, 1);
after = Used();
// about its depth: 4 bytes and a little more
per = (after - before) / (3163 * 3163);
near = abs(per - 4) < 1;
Same(near, 1);
close();
// growing by Array.concat is quadratic; writing past the end is not
function Concat(n) {
	t0 = getTime();
	grown = newArray(0);
	for (i = 0; i < n; i++) grown = Array.concat(grown, i);
	return getTime() - t0;
}
function Write(n) {
	t0 = getTime();
	grown = newArray(0);
	for (i = 0; i < n; i++) grown[i] = i;
	return getTime() - t0;
}
// the best of three: another program's load only ever adds time
a = 1/0; b = 1/0; w = 1/0;
for (r = 0; r < 3; r++) {
	a = minOf(a, Concat(10000));
	b = minOf(b, Concat(20000));
	w = minOf(w, Write(20000));
}
square = b > 2.8 * a;
Same(square, 1);
far = b > 20 * maxOf(w, 1);
Same(far, 1);

//// array-rankpositions-keeps-tied-values-in-the-order-it-was-given
// five seeded arrays of 500 values drawn from 20; ties must come back in increasing index
function Disorder(a, r) {
	wrong = 0;
	for (j = 1; j < r.length; j++) {
		if (a[r[j]] < a[r[j - 1]]) wrong++;
		if (a[r[j]] == a[r[j - 1]]) { if (r[j] < r[j - 1]) wrong++; }
	}
	return wrong;
}
random("seed", 4);
bad = 0;
for (k = 0; k < 5; k++) {
	a = newArray(500);
	for (i = 0; i < 500; i++) a[i] = floor(random() * 20);
	r = Array.rankPositions(a);
	bad = bad + Disorder(a, r);
}
Same(bad, 0);
// the control: the same count catches two tied indices swapped
a = newArray(3, 1, 3, 2);
r = newArray(1, 3, 2, 0);
c = Disorder(a, r);
Same(c, 1);

//// random-seed-n-seeds-the-next-noise-command-too-unless-a-random-comes-first
random("seed", 7);
r1 = random();
random("seed", 7);
r2 = random();
same = r1 == r2;
Same(same, 1);
// a control: unseeded, two runs of the noise differ
r = Repeats(0, 0);   Same(r, "differs");
// seeded on the line before, two noise calls in a row repeat
r = Repeats(7, 0);   Same(r, "repeats");
// the entry: a random() between the seed and the noise unseeds it
r = Repeats(7, 1);   Same(r, "differs");
function Repeats(n, between) {
	a = Noise(n, between);
	b = Noise(n, between);
	if (a == b) return "repeats";
	return "differs";
}
// the means of two noise fields, one after the other
function Noise(n, between) {
	newImage("noise", "32-bit black", 64, 64, 1);
	if (n > 0) random("seed", n);
	if (between) q = random();
	run("Add Specified Noise...", "standard=10");
	getRawStatistics(nPixels, mean);
	run("Add Specified Noise...", "standard=10");
	getRawStatistics(nPixels, mean2);
	close();
	s = "" + d2s(mean, 6) + " " + d2s(mean2, 6);
	return s;
}

//// 5-2-does-not-parse-and-nan-accumulates
Fails('print("5" * 2);', "')' expected");
Fails('x = "5" * 2;', "");
t = "5" + 2;
Same(t, "52");
Same(parseInt(""), NaN);
Same(parseInt("abc"), NaN);
s = 1 + parseInt("abc") + 2;
Same(s, NaN);
n = 3;
label = n + " px";    // ijm-lint: ok, the shape under test
Same(label, NaN);

//// ceil-is-not-a-built-in-math-ceil-is
Runs("if (0) x = ceil(2.3);");
Fails("x = ceil(2.3);", "Undefined identifier");
Fails("x = trunc(2.3);", "Undefined identifier");
Same(Math.ceil(2.3), 3);
Same(floor(2.7), 2);

//// every-live-variable-shares-one-stack-of-1000
// Each level marks one x, so the marks count the levels reached. The stack takes
// 999 (STACK_SIZE 1000; push refuses at topOfStack 998), and Mark holds 3 of
// them at the deepest level (s, t_m, t_q): 996 are left for the frames.
Fails('function R(n) { Mark("x"); R(n + 1); } R(1);', "Stack overflow");
m = Marks();  n = lengthOf(m);  Same(n, 996);
// a second slot a frame halves the depth: a local, an array, a name assigned twice
Fails('function R(n) { x = n; Mark("x"); R(n + 1); } R(1);', "Stack overflow");
m = Marks();  n = lengthOf(m);  Same(n, 498);
Fails('function R(n) { x = newArray(100); Mark("x"); R(n + 1); } R(1);', "Stack overflow");
m = Marks();  n = lengthOf(m);  Same(n, 498);
Fails('function R(n) { x = n; x = n + 1; Mark("x"); R(n + 1); } R(1);', "Stack overflow");
m = Marks();  n = lengthOf(m);  Same(n, 498);
// a local takes its slot when first assigned: one assigned after the call holds none
Fails('function R(n) { Mark("x"); R(n + 1); x = n; } R(1);', "Stack overflow");
m = Marks();  n = lengthOf(m);  Same(n, 996);
// two globals and two of the main code's variables come off the same stack
Fails('var g1 = 1; var g2 = 2; function R(n) { Mark("x"); R(n + 1); } a = 1; b = 2; R(1);', "Stack overflow");
m = Marks();  n = lengthOf(m);  Same(n, 992);

//// array-fill-takes-a-number-alone-and-a-string-fills-the-array-with-nan
a = newArray(3);
Array.fill(a, 7);
Same("" + a[0] + "," + a[2], "7,7");
b = newArray(3);
Array.fill(b, "x");   // ijm-lint: ok the rule under test
n = 0;
for (i = 0; i < 3; i++) if (isNaN(b[i])) n++;
Same(n, 3);
// so an empty string is no empty string either
c = newArray(2);
Array.fill(c, "");   // ijm-lint: ok the rule under test
s = "" + c[0];
Same(s, "NaN");
// one element at a time holds it
for (i = 0; i < 2; i++) c[i] = "";
s = c[0];
Same(s, "");
