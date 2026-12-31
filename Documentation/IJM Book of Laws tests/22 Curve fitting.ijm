// IJM Book of Laws tests: Curve fitting. One check per [TESTED] entry, named by the
// slug of its heading. The format and the assertions: run.ijm, lib.ijm.
//
// Every fit is to a series built from known parameters, or to the series the
// entries were measured on (seeded noise, a bleaching trace), rebuilt here.

//// fit-dofit-never-says-that-a-fit-failed
// a flat line at 42: with a at 0 the data leave b free, so b is wherever the
// minimizer's random restarts end, and only its being a number is asserted
x = Array.getSequence(41);
y = newArray(41);
Array.fill(y, 42);
Fit.doFit("Exponential Recovery", x, y);
v = d2s(Fit.rSquared, 8);  Same(v, "0.00000000");
v = "" + d2s(Fit.p(0), 6) + " " + d2s(Fit.p(2), 6);   Same(v, "0.000000 42.000000");
h = log(2) / Fit.p(1);
ok = abs(h) < 1e9;         Same(ok, 1);
// the entries' noise, about 40
random("seed", 61);
for (i = 0; i < 41; i++) y[i] = 40 + 4 * random("gaussian");
Fit.doFit("Exponential Recovery", x, y);
v = d2s(Fit.rSquared, 8);  Same(v, "0.07722674");
v = d2s(Fit.p(0), 6);      Same(v, "0.012572");
v = d2s(Fit.p(1), 6);      Same(v, "-0.143599");
v = d2s(log(2) / Fit.p(1), 2);  Same(v, "-4.83");

//// a-fitted-rate-b-can-come-back-negative-and-ln-2-b-is-then-a-negative-half-time
// a curve built with b = -0.05 comes back with it, and the half-time is negative
x = Array.getSequence(41);
y = newArray(41);
for (i = 0; i < 41; i++) y[i] = 10 * (1 - exp(0.05 * i)) + 5;
Fit.doFit("Exponential Recovery", x, y);
v = d2s(Fit.p(1), 6);  Same(v, "-0.050000");
v = d2s(Fit.rSquared, 8);  Same(v, "1.00000000");
v = d2s(log(2) / Fit.p(1), 2);  Same(v, "-13.86");

//// a-near-perfect-rsquared-can-come-with-a-negative-amplitude
// the entries' trace with no excitation: 10% bleaching over 40 frames 0.5 s
// apart, stored as 16-bit (truncated), normalised to frame 1, fitted from frame 6
k = -log(0.9) / 19.5;
x = newArray(35);
y = newArray(35);
for (i = 0; i < 35; i++) {
	x[i] = i * 0.5;
	y[i] = floor(1000 * exp(-k * (i + 5) * 0.5)) / 1000;
}
Fit.doFit("Exponential Recovery", x, y);
v = d2s(Fit.rSquared, 5);  Same(v, "0.99988");
v = d2s(Fit.p(0), 5);      Same(v, "-1.00374");
v = d2s(Fit.p(1), 5);      Same(v, "0.00529");
// and the same decline without the rounding: exp(-kx) is a = -1, b = k, c = 1 exactly
for (i = 0; i < 35; i++) y[i] = exp(-k * x[i]);
Fit.doFit("Exponential Recovery", x, y);
v = d2s(Fit.rSquared, 8);  Same(v, "1.00000000");
v = d2s(Fit.p(0), 2);      Same(v, "-1.00");

//// an-equation-name-the-build-does-not-carry-aborts-fit-dofit-check-it-against-fit-getequation
Def = "x = newArray(0, 1, 2, 3); y = newArray(1, 3, 5, 7); ";
Runs(Def + 'Fit.doFit("Straight Line", x, y);');
Fails(Def + 'Mark(1); Fit.doFit("Straight line fit", x, y); Mark(2);', "Unrecognized fit");
m = Marks();
Same(m, "1");
n = Fit.nEquations;
Same(n, 25);
found = "";
for (i = 0; i < n; i++) {
	Fit.getEquation(i, name, formula);
	if (name == "Exponential Recovery") found = found + "R";
	if (name == "Straight line fit") found = found + "X";
}
Same(found, "R");

//// exponential-recovery-and-exponential-with-offset-share-a-parameter-order
Fit.getEquation(13, name, formula);
Same(name, "Exponential Recovery");
Same(formula, "y = a*(1-exp(-b*x)) + c");
Fit.getEquation(11, name, formula);
Same(name, "Exponential with Offset");
Same(formula, "y = a*exp(-bx) + c");
x = Array.getSequence(41);
y = newArray(41);
for (i = 0; i < 41; i++) y[i] = 50 * (1 - exp(-0.2 * i)) + 30;
Fit.doFit("Exponential Recovery", x, y);
v = "" + d2s(Fit.p(0), 6) + " " + d2s(Fit.p(1), 6) + " " + d2s(Fit.p(2), 6) + " " + d2s(Fit.rSquared, 8);
Same(v, "50.000000 0.200000 30.000000 1.00000000");
for (i = 0; i < 41; i++) y[i] = 60 * exp(-0.15 * i) + 25;
Fit.doFit("Exponential with Offset", x, y);
v = "" + d2s(Fit.p(0), 6) + " " + d2s(Fit.p(1), 6) + " " + d2s(Fit.p(2), 6) + " " + d2s(Fit.rSquared, 8);
Same(v, "60.000000 0.150000 25.000000 1.00000000");

//// fit-runs-headless-fit-plot-included [headless]
x = newArray(0, 1, 2, 3);
y = newArray(1, 3, 5, 7);
Fit.doFit("Straight Line", x, y);
v = "" + Fit.nParams + " " + d2s(Fit.p(0), 4) + " " + d2s(Fit.p(1), 4) + " " + d2s(Fit.rSquared, 4);
Same(v, "2 1.0000 2.0000 1.0000");
n = Fit.nEquations;
Same(n, 25);
Fit.getEquation(0, name, formula);
Same(name, "Straight Line");
// the entry: Fit.plot() runs headless too, makes the plot as an image, and the macro goes on
Runs('x = newArray(0, 1, 2, 3); y = newArray(1, 3, 5, 7); Fit.doFit("Straight Line", x, y); Fit.plot(); Mark("went on, images: " + nImages);');
m = Marks();
Same(m, "went on, images: 1");
