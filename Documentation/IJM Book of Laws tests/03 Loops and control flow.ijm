// IJM Book of Laws tests: Loops and control flow. The chapter is one [TESTED] entry,
// a list, so it has one check, named by the chapter's slug.

//// loops-and-control-flow
// break and continue act on the inner loop only, in for and in while
n = 0;
for (i = 0; i < 3; i++) { for (j = 0; j < 3; j++) { if (j == 1) break; n++; } }
Same(n, 3);
n = 0;
for (i = 0; i < 3; i++) { for (j = 0; j < 3; j++) { if (j == 1) continue; n++; } }
Same(n, 6);
k = 0;  n = 0;
while (k < 4) { k++; if (k == 2) continue; if (k == 3) break; n++; }
Same(n, 1);
// do ... while exists
k = 0;
do { k++; } while (k < 3);
Same(k, 3);
// the counter persists, and assigning it in the body takes effect
for (i = 0; i < 4; i++) {}
Same(i, 4);
n = 0;
for (i = 0; i < 10; i++) { n++; i = 99999; }
Same(n, 1);
// the condition is read every pass: a loop growing its own array runs on
a = newArray(1, 2);
n = 0;
for (i = 0; i < a.length; i++) { a = Array.concat(a, 0); n++; if (n == 10) i = 99999; }
Same(n, 10);
src = newArray(1, 2);
out = newArray(0);
for (i = 0; i < src.length; i++) out = Array.concat(out, src[i]);
n = out.length;
Same(n, 2);
