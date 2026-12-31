# IJM Book of Laws — how the ImageJ macro language actually behaves

The *rulebook*, for short. **Read the relevant entry before using any built-in it
names.** Most entries here describe a *silent* failure: the macro runs to
completion and produces plausible numbers that are wrong.

Measured on **ImageJ 1.54p**, in Fiji 2.16.0 and 2.18.0. `IJM Book of Laws tests/`,
beside this file, re-checks every [TESTED] entry on Fiji 2.18.0, one check per
entry, except the few its README names. A tag that names *rulebook tests* was
established there. Behavior has changed between builds before, so run the tests
on yours.

| tag | means |
|---|---|
| **[TESTED]** | Reproduced by an isolating test. Trust it. |
| **[OBSERVED]** | Seen reliably in real code, never isolated. The behavior is real; the stated *cause* may not be. |
| **[ASSUMED]** | Reasoned, not measured. **Do not build a guard on it without testing first.** |
| **[READ]**, *read from* | Taken from ImageJ's or the plugin's own code, not run. |

**This file is rules only.** What each check found on its last run is in
`IJM Book of Laws tests/Reports/`.

**How an entry reads.** Its heading states the rule in the words of the code it
governs. Its first word says how the mistake shows itself:

| word | means |
|---|---|
| **SILENT** | the macro runs on, with a wrong value or no effect, and nothing says so |
| **ABORT** | the macro stops with an error; **late** when that happens only as the line runs, so a branch no test takes hides it |
| **HANG** | unattended, the run stalls with nothing reported |
| **SLOW** | the result is right, at a cost that grows past what the work needs |
| **LOUD, ELSEWHERE** | the run is fine, and the failure lands on something else done from the same machine |

Then the evidence tag, and code where the fix is not obvious. An entry that
states a capability rather than a mistake has no word. **An entry with no tag
is advice**: a practice, not a claim about ImageJ.

## Most common mistakes

Each line is a mistake as it gets written, what it does, and the entry that has
the rule. They are ordered by how often they are made, not by chapter. **(lint)**
marks the ones `IJM lint.awk`, kept beside this file, finds in a macro's text:
`gawk -f "IJM lint.awk" file.ijm`.

1. **`if (i < a.length && a[i] == x)`**: `&&` and `||` evaluate both sides, so
   it aborts out of range. **(lint)** → *`&&` and `||` do not short-circuit*
2. **A comparison inside an argument list**, `f(a == b)` or
   `Dialog.addCheckbox("x", v == 1)`: `')' expected`. **(lint)** →
   *3. What an argument may hold*
3. **A string led by a number**, `label = n + " cells";`: NaN, silently. Lead
   with `""` or `d2s`, and keep a string between two numbers: `"" + 6 + 1` is
   `"7"`. **(lint, where the number is plainly one)** →
   *3. What an argument may hold*;
   *After a string, numbers next to each other are added first*
4. **A string-returning call leading an operator, a `return`, or a user
   function's argument, or as an element of `newArray`**: `s = F() + ","`,
   `if (F() == "x")`, `return F();`, `newArray("a", F())`,
   `G(Property.get(k))` stop with `Numeric return value expected`. Assign
   first. **(lint)** → *2. A string-returning call may not lead an operator*
5. **An array-returning call passed straight on**: `Dialog.addChoice(.., List(),
   ..)` throws, `Array.concat(a, F())` hands over 0, and `Array.concat(c,
   a.length)` throws `';' expected`. Assign first. **(lint)** → *4. An
   array-returning call may not be a built-in's argument*
6. **A function writing an outer variable that is not `var`**: a scalar becomes
   a local and the outer value never changes; an element write throws.
   Returning one that holds a string, `return NONE;`, gives NaN, silently.
   **(lint, for the write)** →
   *A function can read an outer variable but cannot write one*;
   *`return S;` of a variable the main code set without `var` gives NaN for a string, and aborts for an array*
7. **A function's ordinary local named like a file-scope `var`** (`t`, `k`,
   `path`): it writes the global. Code moved into a macro with more globals is
   where this happens. **(lint, for loop counters)** →
   *Inside a function, a `var`'s name is the global*
8. **A name, a function or an argument count that is wrong on a rarely taken
   path**: nothing complains until that line runs. **(lint)** →
   *Reading a name that was never declared throws, when its line runs*;
   *A call to a function no file defines fails only when it runs*;
   *A call with the wrong number of arguments fails at the call*
9. **Matching a key, a file name or a token with `==`**: string `==`, `!=` and
   `<` ignore case, and `startsWith`, `endsWith`, `indexOf` and `matches` do
   not. → *`==` between strings ignores case; the string functions do not*
10. **`setBatchMode("exit and display")` to show one picture mid-pass**: batch
    mode is off from then on, so every later working image comes on screen.
    `setBatchMode(false)` instead discards every hidden image but the active
    one. → *A helper that leaves batch mode must restore it*
11. **A window selected inside batch mode, then closed**: batch mode keeps it
    as the image to reselect, so the next `close(title)` or `close(pattern)`
    reselects it: with nothing left open the macro stops after an
    `Image -n not found` dialog, and with an image left open the closed one
    silently becomes current. →
    *`close(title)` reselects the image that was current, by ID, even one already closed*
12. **`newArray(v)` for a one-element list**: one number is a LENGTH, and the
    array is empty when `v < 1`, silently. **(lint, for a literal)** →
    *`newArray(x)` with one numeric argument is a length, never a value*
13. **`return a > b;`**: returns `a`; `return (s == "x");` throws. Write an
    explicit branch. **(lint)** →
    *`return a > b;` returns `a`, and `return (s == "x");` throws*
14. **A helper called between `selectImage` and the command meant for that
    image**: the helper leaves its own image current and the command lands
    there. → *An unqualified command acts on the current image, and after `close()` that is any survivor*
15. **A large or exact number concatenated bare**: `"" + getTime()` is
    `1.7921E12`, a fraction keeps four decimals. Use `d2s(x, n)`. → *A bare
    number in a string loses digits*
16. **A variable, parameter or function named after a built-in** (`dump`,
    `fill`, `split`, `Color`), **or a variable named after one of the macro's
    own functions**: an error that names neither. **(lint)** →
    *A built-in's name is not available for a variable or a function*;
    *A function's name is not available for a variable*
17. **`ceil(x)`**: not a built-in, so it aborts; `floor` works bare. Use
    `Math.ceil`. **(lint)** → *`ceil()` is not a built-in; `Math.ceil()` is*
18. **Reading an unattended run's silence as success**: under `ij.ImageJ -batch`
    an error or a dialog waits for an answer nobody gives; under the Fiji
    launcher an error ends the run with exit code 0, as registering `Ext.`
    functions can with `-batch`, and started from cmd or PowerShell nothing
    reaches a redirect. End every run by writing a marker. → *An unattended
    run's silence is not success: end every run by writing a marker*
19. **Trusting `eval("script")` to fail loudly**: a broken script returns `""`
    and the macro carries on. → *`eval("script")` returns `""` when the script fails, and the macro carries on*
20. **In script, a Java call mixing an int and a double, or syntax past ES5**:
    Nashorn refuses the overload; Rhino and Nashorn reject ES6. Use `x | 0`, and
    ES5. → *Where an `int` and a `float` overload share an arity, Rhino calls the `float` one*;
    *Which JavaScript engine answers is not fixed*
21. **`\n` written into a macro by a tool that expands escapes**: a raw line
    break inside a string loads and fails when that line runs. **(lint)** →
    *A raw line break inside a string literal loads, and fails when the statement runs*
22. **Hundreds of globals and a deep call chain**: one stack holds 999
    variables, and the 1000th is an error. → *Every live variable shares one stack of 1000*
23. **`resetMinAndMax()` to pin a 16-bit range to the data before a `no-reset`
    auto-threshold**: it sets the operator's *16-bit range* preference instead,
    so the cut moves from one machine to the next. Pin from `getRawStatistics`.
    → *`resetMinAndMax()` sets a 16-bit image to the 16-bit range preference, not to its data*
24. **`getHistogram(v, c, n)` at 8-bit with `n` other than 256**: the selection
    is dropped and `c[v]` is not the count at `v`. Take 256 bins at 8-bit. →
    *`getHistogram` is value-indexed at 8-bit and at 65536 bins, and scaled at 16-bit with 256*
25. **`Stack.setPosition(c, z, 1); run("Set...", "value=" + v)` on a
    composite**: in composite display mode a Process > Math command with no
    keyword changes every plane, so a per-plane loop leaves the last value
    everywhere, and `Translate...` moves every plane. Write `slice`. →
    *In composite mode, `run("Set...")` and the other Process > Math commands change every plane unless told `slice`*
26. **`count[label[i]]++;`**: `++` or `--` on an element indexed by anything but
    one name or number aborts when the line runs, and ends an unattended run
    with nothing said. Write `count[label[i]] += 1;`. **(lint)** →
    *`a[b[k]]++;` aborts: `++` and `--` as a statement take an element only by one name or number*
27. **A string array element leading `+` in a user function's argument**,
    `F(names[i] + " x")`: `')' expected`. Assign first, or lead with `""`.
    **(lint, where the array is plainly strings)** → *3. What an argument may hold*
28. **A rank filter at radius 0 to mean "off"**, `run("Mean...", "radius=" + r)`
    at `r = 0`: radius 0 is a 5-pixel cross, so the image changes. Skip the call
    at 0. → *`run("Mean...", "radius=0")` is a 5-pixel cross, not the identity; so are `Median`, `Minimum`, `Maximum` and `Variance`*
29. **A fixed block per group in a flat array**, `flat[g * 4000 + i]`: there is
    no array of arrays, and past its block a group overwrites the next or loses
    the rest, and a sum comes up short with no error. Keep a start position a
    group. → *An array element holds a number or a string, never an array, so a list per group lies in one flat array*
30. **Labels past an image's depth**: `setPixel` clamps, so every object past
    65535 becomes label 65535 with no error, and `setColor` ends the run. From a
    script, `ImageProcessor.set` and imglib2's integer types wrap instead: label
    65536 is written 0, the background. A 32-bit label image holds 16,777,216. →
    *Past an image's depth, `setPixel` and `changeValues` clamp, and `setColor` aborts*
31. **A converted TIFF's channel names, wavelengths or exposures read through
    Bio-Formats**: an ImageJ TIFF carries no OME, so they come back null. What
    the vendor stated is in the Info text, by its exact key. →
    *A TIFF saved from a Bio-Formats import keeps the file's original metadata as its Info text, and no OME field*
32. **A plain object as a map of more than 511 string keys in a script Nashorn
    runs**, built again in the same engine in the same key order, each key
    read, tested or checked with `o.hasOwnProperty(k)` before it is set: from
    the 512th key, keys go missing or read another key's value, more on each
    build, with no error, and not on every run. Use a `java.util.HashMap`. →
    *On Nashorn, an object of more than 511 keys built again with the same keys loses keys when each is looked up before it is set*

---

## Variables and scope

### `var x;` with no initializer reads as 0

**SILENT.** [TESTED] Not NaN. Only a name introduced with `var` defaults; any
other name that was never assigned throws (next entry).

### Reading a name that was never declared throws, when its line runs

**ABORT, late.** [TESTED; the timing on 1.54p, 2026-10-15] `Undefined variable`,
raised when the line runs, not when the macro loads: `if (0) x = NeverDeclared;`
loads and runs past. A read on a branch no test takes waits there for an
operator. A function's locals do not leak out, so a name assigned only inside
another function counts as never declared.

### A function can read an outer variable but cannot write one

**SILENT for a scalar, ABORT for an element.** [TESTED]

| from inside a function | result |
|---|---|
| read a scalar or array declared outside | works, at any call depth, except a string or array right after `return` (next entry) |
| **write** a scalar | **silently** creates a function-local; the outer value is unchanged |
| **write** an array element | **throws** `Undefined identifier` |

```
var Count = 0;
total = 0;
function Add(n) {
	Count = Count + n;   // works: Count is var
	total = total + n;   // SILENT: a new local; the main code's total stays 0
}
```

**Anything a function writes must be declared `var` at file scope.** Functions
can write `var` globals, scalars and elements alike. A parameter named like a
global shadows it and does not write through.

### `return S;` of a variable the main code set without `var` gives NaN for a string, and aborts for an array

**SILENT for a string, ABORT for an array.** [TESTED, rulebook tests, Fiji 2.18 /
1.54p, 2026-12-03, headless and `-batch`] Inside a function, a main-code
variable first after `return` is read as a number. With `S = "abc"`, `N = 7`
and `A = newArray(4, 5, 6)` in the main code:

| in the function | returns |
|---|---|
| `return S;`, also after an `if`, and `return S + "";` | **NaN**, with no error, and so does a caller that returns the call |
| `return A;` | **ABORT** at the caller's `r = F();`: `'[' or '.' expected` |
| `return (S);` | **ABORT**: `String enclosed in parens` |
| `return N;`, `return A[1];` | 7 and 5 |
| `return "" + S;`, or `t = S; return t;` | `"abc"` |
| `return S;` with `var S = "abc";` at file scope | `"abc"` |

The NaN then reads as a value: `if (r == "abc")` is false, and `print` writes
`NaN`. A constant a function returns, such as a sentinel, is declared `var`:

```
NONE = "<<none>>";
function Find(k) { ...; return NONE; }   // SILENT: NaN, so Find(k) == NONE is false
var NONE = "<<none>>";                    // right
```

### Inside a function, a `var`'s name is the global

**SILENT.** [TESTED, 1.54p, 2026-10-15] There is no local declaration. A
function that assigns a name the file declares with `var` writes the global,
whatever the function meant: `Path = "x";` in a helper replaced a `var Path`'s
value. So a helper's loop counter or scratch variable (`t`, `k`, `path`) changes
the macro's state whenever a global has that name. **Moving code into a macro
with more globals than its old home is where this happens**, and the macro it
came from shows nothing wrong. Give function locals names no global uses.

### Arrays pass by reference, and `b = a` aliases

**SILENT.** [TESTED]

```
function f(arr) { arr[0] = 999; }
a = newArray(1,2,3);  f(a);       // caller sees [999,2,3]: element writes go through

b = a;  b[0] = 999;               // a[0] is ALSO 999: one array, two names

function g(arr) { arr = Array.concat(arr, 4); }
g(a);                             // caller's length unchanged: rebinding does not go through
```

There is no copy by assignment; copy with `Array.concat(newArray(0), arr)`. A
function that grows an array hands it back through a global, not through its
parameter.

### `newArray(x)` with one numeric argument is a length, never a value

**SILENT.** [TESTED]

| call | length | element 0 |
|---|---|---|
| `newArray(3)` | 3 | 0 |
| `newArray(0.30)` | **0** | — |
| `newArray(v)`, `v = 0.30` | **0** | — |
| `newArray(1.00, 0.30)` | 2 | 1.00 |
| `newArray("x")` | 1 | `"x"` |

A fractional argument gives an empty array and an integer one that many zeros,
with no warning. The two-argument form and a lone string are values, so only
this case reinterprets what was written. A one-element list built this way is
empty, its loop never runs, and the result reads as "found nothing".

```
out = newArray(1);  out[0] = v;     // correct at any v
out = newArray(v);                   // EMPTY whenever v < 1
```

A template that substitutes a list into `newArray(...)` meets this when the list
has one value: write the list as text and `split` it.

### An array element holds a number or a string, never an array, so a list per group lies in one flat array

**ABORT, then SILENT.** [TESTED, 1.54p, headless]

`a[0] = b`, with `b` an array, ends the run, and so does `newArray(b, 3)`.
`Array.concat` flattens the arrays it is given. So a list per channel, per cell
or per anything else is one flat array, and how the groups are laid out in it
decides what happens when one of them is large:

```
//A fixed block a group: a capacity that nothing asked for
flat = newArray(groups * 4000);
flat[g * 4000 + i] = v;                   // item 4000 lands on the next group's first
if (i < 4000) flat[g * 4000 + i] = v;     // the guard: the item is lost instead

//A start position a group: each takes the room it needs
starts[g] = store.length;
store = Array.concat(store, list);
v = store[starts[g] + i];
```

Past its block, the first form overwrites the next group and the second drops
the item, and a slot nobody wrote reads 0, so a sum over the group comes up
short by exactly what was lost. Neither says anything. **Use start positions.**
A block "far larger than any real group" changes results the first time a group
outgrows it, and a limit saves little memory (*A macro array costs 44 bytes an
element, and `Array.concat` in a loop costs the square of the length*).

### A write past an array's end grows the array; a read past its end aborts

**SILENT, and ABORT late.** [TESTED]

```
flat = newArray(12);
flat[12] = 7;           // length 13, no error
flat[100] = 8;          // length 101, no error: flat[50] reads NaN
words = newArray("a", "b");
words[3] = "d";         // length 4: words[2] reads "undefined"
v = flat[200];          // ends the run
```

A gap reads **NaN**, where a slot from `newArray` reads 0, so one stray write far
past the end turns a sum over the array into NaN. An array too small for its data
never says so: only a read can fail. `setOption("ExpandableArrays", false)` makes
the write end the run as well, for that launch only.

### `Array.fill` takes a number alone, and a string fills the array with NaN

**SILENT.** [TESTED, 1.54p headless]

```
held = newArray(6);
Array.fill(held, "");                              // every element NaN, no error
if (held[0] != "") File.append(held[0], path);     // so this writes the line "NaN"
for (i = 0; i < 6; i++) held[i] = "";              // works
```

Give each element its string in a loop, or name them all in `newArray("", "",
"")`.

### A macro array costs 44 bytes an element, and `Array.concat` in a loop costs the square of the length

**SLOW**, for the loop. [TESTED, 1.54p, Java 21]
After garbage collection, on `IJ.currentMemory`, a numeric array took **44.2
bytes an element** at 100,000, 1,000,000 and 10,000,000 elements. A 32-bit image
took 4.7 bytes a pixel and a 16-bit image 2.1.

| held in | 1,000 items | a 4 MP field | a 32 MP field |
|---|---|---|---|
| a macro array | 44 kB | 177 MB | 1.4 GB |
| a 32-bit image | 4 kB | 16 MB | 128 MB |

So a thousand items are no reason for a limit, and a store with one slot a pixel
belongs in an image. `newArray(2000000000)` on a 1 GB heap ends the run,
unattended with no message.

Growing an array one `Array.concat` at a time copies it every time. Writing past
its end does not:

| items | `list = Array.concat(list, v)` | `list[i] = v` from `newArray(0)` | `list[i] = v` from `newArray(n)` |
|---|---|---|---|
| 10,000 | 740 ms | 3 ms | 3 ms |
| 20,000 | 2,714 ms | 5 ms | 2 ms |
| 40,000 | 10,781 ms | 11 ms | 6 ms |

`Array.concat` once a group, to join whole lists, costs nothing to speak of.

### `Array.rankPositions` keeps tied values in the order it was given

[TESTED, 1.54p, five seeded arrays of 500 values drawn from 20] The indices of
equal values come back in increasing order: the rank is stable. So to order by
one key with ties broken by another, sort by the second key first, then rank by
the first.

### `random("seed", n)` seeds the next noise command too, unless a `random()` comes first

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20; read from the
1.54p class files] Besides the macro's own `random()`, it leaves a seed that the
next `run("Add Specified Noise...")` takes up (`ImageProcessor.setRandomSeed`):
seeded, then two noise calls, gave the same two fields on every run. Every plain
`random()` or `random("gaussian")` clears a seed not yet taken up, so one draw
between the seed and the noise leaves the noise unseeded, and different every
run, with nothing to say so. Seed on the line before the first noise command;
the noise calls that follow continue its sequence. To give several images the
same noise, generate one field and add it to each.

### `"5" * 2` does not parse, and NaN accumulates

**ABORT, or SILENT.** [TESTED] `"5" * 2` is a parse error (`')' expected`):
a string literal coerces for `+` only, and only when a string leads (`n + " px"`
is arithmetic and gives NaN, *3. What an argument may hold*). Convert with
`parseInt` or `parseFloat`. `parseInt("")` and `parseInt("abc")` give NaN, and
NaN propagates through a sum: count in a loop rather than summing values that
might be NaN.

### `ceil()` is not a built-in; `Math.ceil()` is

**ABORT, late.** [TESTED, 1.54p, 2026-10-12] `x = ceil(2.3);` aborts on that
line, as a call to a function that does not exist; `Math.ceil(2.3)` gives 3 and
the bare `floor(2.7)` gives 2. The language's own names
(`ij.macro.MacroConstants`, 226 on 1.54p) include `floor`, `round`, `pow`,
`sqrt`, `abs`, `exp`, `log`, `minOf`, `maxOf` and `isNaN`, and neither `ceil`
nor `trunc`.

### Every live variable shares one stack of 1000

**ABORT.** [TESTED; rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20: a
macro of 990 variables at the top level runs, one of 1010 ends the run;
`Interpreter.STACK_SIZE` is 1000, and `push` raises `Stack overflow` once
`topOfStack` reaches 998] A macro holds at most 999 variables at once. The
globals, the main code's variables and the locals of every call still open share
them, one slot each, an array included: a recursion whose frame holds one
parameter stops 999 levels deep less the globals and main-code variables, and
with one local besides at half that. A local takes its slot when it is first
assigned, and a name assigned twice holds one, so an upper bound is the number
of distinct names assigned in each function along the longest call chain;
recursion adds a frame per level. Count it for a macro with a few hundred
globals and a deep chain.

---

## The parser

A bare user call is untyped, and each built-in reads its arguments its own way.
Five restrictions on where a call may go follow from that [TESTED]. **Treat
them as a floor, not a total**: only a few of the
contexts that type an expression have been isolated.

### 1. A user call may not begin the right of a compound assignment

**ABORT.** [TESTED] Whatever it returns: `n += f();` gives `'=' expected`.
Write `n = n + f();`.

### 2. A string-returning call may not lead an operator

**ABORT.** [TESTED] Concatenation or comparison, `Numeric return value expected`:

```
s = f() + ",";           // THROWS
if (f() == "abc")        // THROWS
s = "" + f() + ",";      // works: the "" types the expression
x = f(); if (x == "abc") // works
```

The parser types an expression from its first operand and assumes an untyped
call is numeric. A numeric-returning call is fine in every position tested
(`if (f() > 5)`, `if (f() == 3)`): the split is by return type, not by operator.
In `print` and `List.set` a call is read as a string whatever it returns
(restriction 3).

- **`return F();` of a string throws the same error** [TESTED, rulebook tests,
  Fiji 2.18 / 1.54p, 2026-10-20]: `return` reads a user call as a number.
  Assign it first: `v = F(); return v;`.
- **`newArray("a", F())` throws the same error** [TESTED, rulebook tests, 1.54p,
  headless, 2026-12-27]: an element that is a user call is read as a number,
  first in the list or after strings. A string variable, a string built-in and
  an expression led by a string are read as strings. Assign it first:
  `v = F(); a = newArray("a", v);`. A harness that runs macros with
  `setIgnoreErrors(true)` hides it: the element is 0 and the macro runs on.
- **Some string built-ins fail as a user function's argument** [TESTED, 1.54p,
  2026-10-15]: `G(Property.get("k"))` stops the macro, while `G(d2s(1, 2))`,
  `G(toUpperCase(s))`, `G(getTitle())` and `G(File.getName(p))` pass. Only these
  are known; assign a string built-in's value before it goes into a user
  function.

### 3. What an argument may hold

**ABORT, or SILENT.** [TESTED, 388 generated cases, 1.54p, headless; the
`setResult` column and the `s + f()` row]

Each function reads its arguments with its own reader: a user function's with
`pushArgs`, `print`'s and `List.set`'s as a string expression, `d2s`'s as a
number, and `setResult`'s value as a string when a string leads it and as a
number otherwise (the `Label` column's value always as a string, as `print`
reads it [read from `Functions.setResult`]). **None of them reads a
comparison**, and some read some
operators as something else. The rule is about what an argument contains, not
where a call may go.

| the argument | into a user function `f(E)` | into `print(E)` or `List.set(k, E)` | into `d2s(E, 0)` | as `setResult(c, row, E)`'s value |
|---|---|---|---|---|
| `a == b`, `a < b`, numbers or strings, anything leading | **fails** `')' expected` | **fails** `')' expected` | **fails** `',' expected` | **fails** `')' expected` |
| `n + 1`, `v[i] * 2`, `6 + 1` | works | works | works | works |
| `f() + 1` | works | **works, and prints `61`** | works | works: the number 7 |
| `f() * 2` | works | **fails** `')' expected` | works | works |
| `s + "x"`, `"ab" + "x"` | works | works | **NaN** | works |
| `t[i] + "x"`, a string element leading | **fails** `')' expected`, at the `+` | works | **NaN** | works |
| `n + "x"`, `v[i] + "x"`, `6 + "x"`, `f() + "x"` | **works, and delivers NaN** | works | **NaN** | **NaN** in the cell |
| `s + f()`, a string leading a user call | works: `ab6` | works: `ab6` | **NaN** | works: `ab6` |
| led by a string-returning call | **fails** `Numeric return value expected` (restriction 2) | works, except a comparison | **fails** the same | **fails** the same |

`n` and `v[i]` hold numbers, `s` and `t[i]` strings; `f()` returns a number
except in the last row. The messages are those of a macro that has already run
an `if` (*A macro starts in loose syntax, and its first `if` ends it*).

- **A comparison fails whatever leads it**, in all four readers. Only ImageJ's
  boolean reader takes one, a string comparison included, and it reads only
  these flags [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20; the list read
  from the 1.54p `Functions`]: `autoUpdate`, `setBatchMode` (but not a
  comparison that starts with a string: `setBatchMode(s == "x")` fails `')'
  expected`), the value of `setOption`, `Overlay.drawLabels`,
  `Overlay.useNamesAsLabels`, `Overlay.selectable`, `Roi.setAntiAlias`,
  `RoiManager.associateROIsWithSlices`, `RoiManager.restoreCentered`,
  `RoiManager.useNamesAsLabels`, `Plot.setLogScaleX`, `Plot.setLogScaleY`,
  `Plot.freeze` and `Plot.enableLive`. `Dialog.addCheckbox` is not one; it reads
  its default as a number, so `Dialog.addCheckbox("x", v == 1)` fails.
- **A string array element leading an operator fails only in a user function's
  argument.** `pushArgs` passes a string element alone and leaves what follows
  for the closing parenthesis. A numeric element, and any element in a
  built-in, is read whole: `List.set(t[i] + ".n", ...)` runs.

**Five shapes parse and deliver a wrong value**, with no error:

- **A number-led `+` is arithmetic**, wherever a number is read: in a user
  function's argument, in a numeric slot, as `setResult`'s value, and **in an
  assignment**. `label = count + " cells";` stores NaN. Only a string reader
  gets it right: `print(count + " cells")` prints `12 cells`.
- **After a string, numbers in a row are added before they are joined**: `"" + a
  + b + c` with 1, 0 and 1 is `"2"` (*After a string, numbers next to each other
  are added first*). **(lint, where the numbers are plainly numbers)**
- **Inside `print` and `List.set` a user call is a string**, whatever it
  returns: `print(f() + 1)` prints `61` where `f()` returns 6. A numeric
  built-in leading is read as a number: `print(abs(6) + 1)` prints `7` [TESTED,
  rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20].
- **Parentheses make a number.** `f((s + "x"))` and `print((s + "x"))` deliver
  NaN: the string is built, then read as a number. **A comparison too**:
  `("" + a) == ("" + b)`, with either side so wrapped, is NaN == NaN, false for
  any string that does not read as a number, so two identical strings compare
  unequal, silently; `"2"` against `2` compares true. Assign the strings first
  and compare the variables [TESTED: two macros, headless, every shape].
- **A string in a numeric slot is NaN, not an error**: `d2s("ab", 0)`,
  `d2s(s + "x", 0)`.

**The remedies are not interchangeable**: assigning a number-led concatenation
first is itself the first silent shape.

| the argument | do this | not this |
|---|---|---|
| a numeric comparison | `f((a == b))`, or `ok = a == b; f(ok);` | |
| a string comparison | `f((s == "ab"))`, or an explicit `if` | `ok = s == "ab";`, which fails; a string-returning call inside the parentheses fails too |
| a string element with an operator, into a user function | `p = t[i] + "x"; f(p);` | |
| a number-led concatenation | lead with a string: `"" + n + " px"` or `d2s(n, 0) + " px"` | parentheses or assignment: both give NaN |
| a user call leading `+` or `*`, into `print` or `List.set` | `v = f() + 1; print(v);` or `print((f() + 1))` | |

### 4. An array-returning call may not be a built-in's argument

**ABORT, or SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] A
user call that returns an array, passed straight on:

```
Dialog.addChoice("Method", MethodList(), current);   // THROWS  Array expected
items = MethodList();
Dialog.addChoice("Method", items, current);          // works
c = Array.concat(a, F());                            // SILENT: F's array arrives as 0
n = Len(F());                                        // works: a user function takes it whole
```

There is no `""` trick for an array: assign it. A built-in that takes an array
takes only an array variable or an array built-in, so it refuses the call,
`Array.print` too; the error names the line of the call and brackets the call,
`<MethodList>()`. `Array.concat` reads an argument that is neither an array nor
a string as a number, and a user call is neither: its array arrives as 0. Into a
user function the array passes whole, as a built-in's does: `Len(F())` and
`Len(newArray(1, 2, 3))` both pass 3. Scalar-returning calls as arguments are
fine (`parseInt(GetKey(lines, "n"))`).

**`Array.concat` takes an array variable whole**, so a property of one as its
argument stops the macro [TESTED, 1.54p headless, 2026-10-16]:

```
c = Array.concat(c, a.length);       // THROWS  ';' expected, bracketing a . <length>
c = Array.concat(a.length, c);       // THROWS  the same
n = a.length; c = Array.concat(c, n);          // works
c = Array.concat(c, d2s(a.length, 0));         // works: d2s reads its own argument
```

### 5. Some dotted built-ins refuse a string-returning call

**ABORT.** [TESTED, 1.54p] `Overlay.addSelection(RegionColor(0), 1)` throws
`')' expected`, bracketing the call:
`Overlay . addSelection ( <RegionColor> ( 0 ) , 1 ) ;`

| built-in | call returns | |
|---|---|---|
| `toUpperCase(Hue())`, plain | string | works |
| `d2s(Num(), 0)`, plain | numeric | works |
| `Overlay.activateSelection(Num())`, dotted | numeric | works |
| `Overlay.addSelection(Hue(), 1)`, **dotted** | **string** | **THROWS** |
| `Dialog.addMessage(Sum())`, dotted | string | works [2026-10-15] |

Plain built-ins take a string call; dotted ones may not, and which do is per
built-in. Treat `Overlay.*`, `Roi.*`, `Stack.*`, `Property.*`, `Table.*` and
`String.*` as suspect: `c = RegionColor(0); Overlay.addSelection(c, 1);`.

Only a bare CALL is untyped. A parameter or a local variable is typed by its
value and passes anywhere [TESTED]; `"" + f()` types a call. A user
call whose own argument is a built-in property is fine:
`RegionColor(Overlay.size)` [TESTED].

### A call returning a number is fine in these positions

[TESTED] `if (f())`, `if (!f())`, `print(f())`, `d2s(f(), 0)`, `UserFn(f())`,
`Dialog.addMessage(f())`, `for (i = 0; i < f(); i++)`, `a[f()]`, `f() + f()`,
with `f()` returning a number.

### `&&` and `||` do not short-circuit

**ABORT, or a side effect.** [TESTED] Both operands are always evaluated:

```
if (i < a.length && a[i] == x) ...        // ABORTS: index out of range
if (i < a.length) { if (a[i] == x) ... }  // correct
```

A call on the right of `&&` runs even when the left is false.

### After a string, numbers next to each other are added first

**SILENT.** **(lint, where the numbers are plainly numbers)** [TESTED, rulebook
tests, Fiji 2.18 / 1.54p, 2026-10-20] A concatenation led by a string still adds
the numeric terms that follow one another, and joins their sum:

| expression, `a` 6 and `b` 1 | result |
|---|---|
| `"" + 6 + 1`, `"" + a + b` | `"7"` |
| `"x" + (a) + (b)` | `"x7"`: parentheses do not separate them |
| `"x" + 2 - 1` | `"x1"` |
| `"x" + a + b + "y" + a + b` | `"x7y7"` |
| `"" + a + "," + b` | `"6,1"` |

Leading with a string (*3. What an argument may hold*) is not enough: **keep a
string between any two numbers**, `"" + a + "," + b`, or format each with `d2s`:
`"" + d2s(a, 0) + d2s(b, 0)`. A name built from two indices, `"cell" + c + z`,
is one sum, and collides with another pair without a word.

### `"" + true` is `"1"`: a boolean concatenates as `1` or `0`

[TESTED] `"" + false` is `"0"`, and `parseInt` reads both back without a `NaN`;
`true == 1` and `false == 0` also hold. So a `Dialog.getCheckbox()` result can
be written straight into a `key=value` settings file and read back with
`parseInt`.

### A built-in's name is not available for a variable or a function

**ABORT, with a misleading message.** [TESTED; the namespace head's
messages, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] A parameter or local
named after a built-in is not a variable: the token resolves to the built-in
first, and the error describes the built-in's signature, not your code:

| the name | that built-in's arity | error | what it brackets |
|---|---|---|---|
| `fill` | `fill()` takes none | `Number or numeric function expected` | `<fill>`, the operand |
| `floor` | `floor(n)` takes one | `'(' expected` | `<==>`, the operator after it |
| `Color`, read, or as a function's name | a namespace head | `'.' expected` | — |
| `Color` as a parameter, or assigned | a namespace head | a Java `NullPointerException`: `Cannot invoke "String.equals(Object)" because "name" is null` | — |

Nothing about the value, the position or the call site enters into it; the same
function with the parameter renamed runs. Two families are reserved:

- **Namespace heads**, which break a user FUNCTION name too: `Color`, `Roi`,
  `Stack`, `Overlay`, `Table`, `String`, `Array`, `File`, `Fit`, `List`,
  `Property`, `IJ`, `Math`, `Dialog`. Prefix a function that wants one.
- **Every built-in function name**, 226 on 1.54p. The trap is the ones that
  read as ordinary names: `fill`, `floor`, `round`, `abs`, `log`, `exp`,
  `pow`, `sqrt`, `split`, `replace`, `matches`, `reset`, `restore`,
  `snapshot`, `open`, `close`, `run`, `print`, `save`, `wait`, `write`,
  `random`, `call`, `eval`, `exec`, `is`, `dump`, `calibrate`, `requires`,
  `rename`. An output argument counts too: `getHistogram(v, sin, 256)`.

### A function's name is not available for a variable

**ABORT, with a misleading message.** [TESTED] Once a file
defines `function Twin(n)`, the token `Twin` is that function everywhere in the
file, wherever the definition sits. Each of these aborts before the next line:

- a top-level assignment, `Twin = newArray(3);`
- `var Twin;` once it is assigned, and `var Twin = 3;` once it is read
- a local of another function, `Twin = 1;`
- a parameter, `function F(Twin)`, once it is read
- an element, `Twin[0] = 1;`

For the assignment `Twin = newArray(3)` the error is `'(' expected`,
bracketing the operator after the name, as for a built-in that takes an
argument. The other shapes abort the same way unattended, where no message
shows. A longer name beside it, `TwinText`, runs, and
so does the call `Twin(1)`. **Before naming a new variable, search the file for
`function <name>(`**: a name chosen for what a value means can be one a helper
already took for something else.

### A call to a function no file defines fails only when it runs

**ABORT, late.** [TESTED, 1.54p, 2026-10-12] A call behind a false `if`, and
one inside a function never called, both load and let the macro run past them.
So code copied into several macros can call a function that only some of them
define, as long as a flag keeps the others off that path; everywhere else it is
a fault waiting on its branch.

### A comment with a broken end swallows the code after it

**ABORT, late, or SILENT.** [TESTED, 1.54p, 2026-12-22] A comment runs to the
next `*/`, so one ending `* /`, or with no end, takes in everything up to the
end of the next comment. The macro still loads. A function lost that way aborts
at its first call, and statements lost inside a function are skipped with no
message, their braces often balancing. The lint reports it (`swallowed-function`)
when a function is lost. After an edit that touches comment lines by pattern,
compare the count of `*/` lines before and after.

### A call with the wrong number of arguments fails at the call

**ABORT, late; unattended, a HANG.** [TESTED, 1.54p, 2026-10-12] A function of
three parameters called with two or with four stops at the call, before its
first line; there is no padding and no ignoring of extras. Under
`ij.ImageJ -batch` both hung the JVM with nothing on the console. **When a
helper's parameters change, find every call** (`grep -n "Helper("`) and count
each one's arguments: a call on a path the run never takes waits there.

### `==` between strings ignores case; the string functions do not

**SILENT.** [TESTED, 1.54p, 2026-10-15; `Interpreter.compareStrings`
uses `compareToIgnoreCase`] `"ROITool" == "roitool"` is true, `!=` false, and
`<` false either way. `startsWith`, `endsWith`, `indexOf` and `matches` respect
case. So a search written with `==` and a reader written with `startsWith` can
disagree about the same key. Where case matters (keys, file names on a
case-sensitive file system, tokens another program parses), compare with the
function the reader uses, or
`if (lengthOf(a) == lengthOf(b)) { if (startsWith(a, b)) ... }`, a
case-sensitive equality. A test's own `predicted == observed` passes a case
difference.

### `return a > b;` returns `a`, and `return (s == "x");` throws

**SILENT, or ABORT.** [TESTED, 1.54p, 2026-10-11]

```
return a > b;                          // SILENT: returns a, drops the rest
return (a > b);                        // works for numbers
return (toLowerCase(s) == "abc");      // THROWS  String enclosed in parens
if (a > b) return true; return false;  // the form to write
```

The bare form returns a plausible number when assigned, and fails only when used
as a condition: `if (Gt(3, 5))` stops in ImageJ's boolean check, since 3 is not
a boolean.

### `lengthOf(x + "s")` aborts: with a variable first it reads no sum

**ABORT.** **(lint)** [TESTED, rulebook tests, headless, 1.54p,
2026-11-07] With a variable first in its argument, `lengthOf` takes the
variable alone and the parser stops at the plus: `n = lengthOf(x + "cd");`,
`1 + lengthOf(x + "cd")` and `substring(x, lengthOf(x + "z") - 3, 6)` each end
the macro (`')' expected`), and nothing in the statement runs. An interpreter
run with `setIgnoreErrors(true)`, as some harnesses run a macro, instead records
`Statement cannot begin with ')'` and runs on with the variable's length (2 for
4), which is not how a macro runs. With a string literal first it is the whole
sum: `lengthOf("" + x + "cd")` and `lengthOf("zz" + x)` are 4. Assign the sum
first:

```
p = base + "_Slice";
n = substring(name, lengthOf(p), lengthOf(name) - 4);
```

### `a[b[k]]++;` aborts: `++` and `--` as a statement take an element only by one name or number

**ABORT, late; unattended, the run ends there with nothing said.** [TESTED,
 headless: in a second interpreter, and at the top level and in a
function of a `-batch` run; the GUI not run; the rule read from
`Interpreter.doArrayElementAssignment`] A
statement `a[i]++;` is taken as an increment only when the index is a single
token and the `;` follows the `++` at once. Any other shape is read as an
assignment and stops with `'=', '+=', '-=', '*=' or '/=' expected` when the line
runs; behind a false `if` it loads and runs past. It is an error, not a wrong
value: in the GUI, a Macro Error with that message.

| statement | result |
|---|---|
| `a[k]++;`, `a[2]++;`, `a[k] ++ ;` | works |
| `a[b[k]]++;`, `a[c + 1]++;`, `a[(k)]++;`, `a[f()]++;`, `a[-1 + 2]++;`, and each with `--` | **aborts** |
| `{ a[k]++ }`, no `;` after the `++` | **aborts** |
| `++a[k];`, whatever the index | **aborts**, `Statement cannot begin with '++'` |
| `a[b[k]] += 1;`, `a[b[k]] = a[b[k]] + 1;`, `a[c + 1] -= 1;` | works |
| `x = a[b[k]]++;` inside an expression, `for (j = 0; j < n; a[k]++)` | works |

```
count[label[i]]++;                       // ABORTS when the line runs
count[label[i]] += 1;                    // works
```

### A number literal is exact to 15 significant figures; `parseFloat("...")` always is

**SILENT.** [TESTED, 2,115 literals each against `parseFloat` of
its own text; the mechanism read from `ij.macro.Tokenizer`, which reads numbers
with `java.io.StreamTokenizer`] The tokenizer adds the digits up in a double
and divides once by a power of ten, so a literal is the double nearest to what
is written only while its digits, read as a whole number without the point and
leading zeros, are at most 2^53 = 9007199254740992, and it has at most 22
places after the point. Past either, it can be 1 or 2 ulp off; `parseFloat`
(`Double.parseDouble`) is exact at any length.

| literal | exact |
|---|---|
| 13, 14 or 15 significant figures | 900 of 900 |
| 16 figures | 293 of 300: the 7 off were all among the 28 whose digits exceed 2^53 |
| 17, 18, 19 figures | 218, 190, 158 of 300; the rest 1 or 2 ulp off |
| more than 22 places after the point (`0.000…01234567`) | 3 of 6 |
| E notation, `7.0710678118654755e0` | its mantissa is read the same way: 1 ulp off |

```
r = 7.0710678118654755;                 // SILENT: one ulp from sqrt(50), so r == sqrt(50) is false
r = parseFloat("7.0710678118654755");   // exactly sqrt(50)
```

A generated macro that carries a computed double in its text writes it inside
`parseFloat("...")` with 17 significant figures (`String.format("%.17g", x)`):
15 figures, the most a literal holds exactly, do not pin every double.

### A raw line break inside a string literal loads, and fails when the statement runs

**ABORT, late.** [TESTED, 1.54p, 2026-10-11] A string opened on one line and
closed on the next loads without complaint; the macro stops inside that
statement when it runs, which may be deep in a rare branch. The usual cause is
a tool that expanded `\n` into a real line break while writing the file. After
any scripted edit, scan for a line that ends inside an open string.

### `File.lastModified(path)` returns a string

**SILENT.** [TESTED, 1.54p, 2026-10-04] `lengthOf` of it is 13, and
`File.lastModified(p) + 1000` appends `1000` to the digits. Compared, it
compares text, which agrees only while both have the same number of digits;
`x = File.lastModified(a) > File.lastModified(b);` does not parse.
`parseFloat` it first, which keeps every millisecond.

### A string built-in as a bare statement prints its result to the Log

**SILENT.** A line holding only `getTitle();` or `call(...)` prints the value
[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20; read from
`Interpreter.doStatement`]: a line that calls a built-in and does nothing with
the result writes the result to the Log, unless it is empty or NaN. A numeric
built-in does the same
(`abs(-3);` prints 3), and so does a line that is only a string, a number, a
bracketed expression or `s.length`; a user function's value and an array are
not printed. `call("java.lang.System.setProperty", k, v)` returns the
property's previous value, so a bare reset prints old data. Assign it:
`old = call(...)`.

### A macro starts in loose syntax, and its first `if` ends it

[TESTED; the loops, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] Until
the first `if`, a missing comma or semicolon is put back rather than reported:
`r = d2s(6 2);` returns `6.00` before it, and fails with `',' expected` after.
`while` and `do` end it the same way. A `for` turns it off while the loop runs
and puts back what it found when the loop ends, so an `if`, `while` or `do`
inside a `for` ends it only until that loop ends; a `return` from inside a `for`
leaves it off. Beyond those missing separators it changes only the wording of an
error (140 argument shapes, run both ways): `x = s == "ab"` reads `';' expected`
strict and `Statement cannot begin with '=='` loose. **Before reading anything
into an unexpected message, ask whether an `if` has run yet.**

### Multiple-return built-ins write into their arguments

**SILENT.** `Stack.getPosition(c, z, t)` and `getRawStatistics(n, mean, min,
max, std, hist)` overwrite the variables passed to them [TESTED, rulebook tests,
Fiji 2.18 / 1.54p, 2026-10-20]; passing a loop counter silently
resets the loop. **Argument order is absolute**: omitting `std` shifts every
later value one place left, with no error, so `hist` receives the standard
deviation.

---

## Loops and control flow

[TESTED]

- `break` and `continue` both exist, in `for` and `while`. **`break` exits the
  INNER loop only**; `continue` likewise.
- **`do { ... } while (cond);` exists.**
- **The loop counter persists after the loop**: `for (i = 0; i < 4; i++) {}`
  leaves `i == 4` readable.
- **The body may assign the loop counter** and it takes effect, so `i = 99999;`
  is a valid early exit.
- **The `for` condition is re-evaluated every iteration.** A loop over
  `arr.length` that appends to `arr` in its own body never terminates. Growing a
  *different* array while iterating the source is safe.

---

## Selections

### `run("Duplicate...")` crops to an active selection, and with none copies the whole frame

**SILENT.** [TESTED] It crops to the bounding box of any active selection. With
**no** selection it copies the whole frame, so a failed selection transfer
produces a full-field image that saves cleanly and looks plausible.

### `run("Add Selection...")` goes before `run("Duplicate...")`, because a rectangle is not carried

**ABORT.** [TESTED] Duplicate carries the selection onto the copy for every
selection type except a rectangle:

| selection | `selectionType()` | carried onto the copy? |
|---|---|---|
| rectangle | 0 | **no**: the crop *is* the selection |
| oval / polygon / freehand / composite | 1 / 2 / 3 / 9 | yes |

```
run("Add Selection...");            // ROI onto the SOURCE overlay
run("Duplicate...", "duplicate");   // crops pixels and overlay together
```

Add Selection does not deselect, so the Duplicate still crops. The reverse order
fails on a rectangle with `This command requires a selection`. Code whose
selections all come from `Analyze Particles` never meets a rectangle, so the
reverse order works there and fails on a drawn one.

### The selection Duplicate carries lands at (0,0) on the copy

**SILENT.** [TESTED; `Duplicator` calls `setLocation(0, 0)` on it]
`Roi.getBounds` or `getSelectionBounds` on the copy reads the crop's own
coordinates, never where the region sat in the source. Read the bounds off the
source before duplicating.

### `run("Restore Selection")` centers a selection that does not fit the target

**SILENT.** [TESTED] A 60×60 ROI at (200,200) restored onto a 100×100 image comes
back at (20,20), exactly `(100-60)/2`. No clip, no error. Assert matching
dimensions before transferring selections between images. Within matching
dimensions the transfer is exact for every selection type, across loop
iterations and with both images hidden.

### `Restore Selection` brings back the selection saved last, not the last image's

**SILENT.** [TESTED, in batch mode and out of it; the saving read
from ij-1.54p] It reads one store. Switching images with `selectImage` or
`selectWindow` saves the selection of the image being **left** into it, and so do
`run("Select None")` and a bare `close()` of a hidden image.

So the order is load-bearing. Make a selection on A, switch to B, restore: you
get A's. Close A first, and the switch to B saves the selection of whatever
image became current instead; if that does not fit B it is centered (previous
entry), and the result is a valid selection and the wrong one.

- **`Roi.copy` and `Roi.paste` use a clipboard of their own** and neither center
  nor depend on what was saved: copy on A, close A, paste on B. Exact for every
  outline, in batch mode and out of it.

### `Create Selection` → `Restore Selection` transfers an irregular region exactly, while the source is current

**SILENT** otherwise. [TESTED] The shape, not its bounding box, but only if you
switch to the target while the source is still open and current: `Restore
Selection` brings back the selection saved last (previous entry), and closing
the source first hands it someone else's.

### `run("Select None")` then `run("Restore Selection")` on the same image puts back the exact selection

[TESTED, 2026-10-05, headless] With no image switch between the two calls, type,
bounds and pixel count matched on 15 real cell outlines (traced and freehand)
and on a type 9 composite, hidden in batch mode. `Select None` saves what it
clears, and nothing else was saved after it (*`Restore Selection` brings back
the selection saved last, not the last image's*).

### `run("Create Selection")` on a mask selects the foreground

[TESTED] Not the background. Getting this backwards would invert every region
silently.

### `run("Create Selection")` on a mask with no foreground leaves no selection

**SILENT, downstream.** [TESTED] `selectionType()` reads **-1**
afterwards. It does not abort and it does not select the whole frame, so the
empty case is testable after the fact. Guard it anyway: a `-1` reaching a later
`Clear`, `Measure` or `Duplicate` means each of those acts on the whole image.
`getRawStatistics(n, mean, min, max)` and a `max == 0` test cost one call and
name the condition where it arises, and are immune to an inverting LUT, since
they read values rather than display state.

### `run("Create Selection")` on a mask with a hole excludes the hole

[TESTED] A disc of 20108 px with a 716 px hole came back as a selection covering
19392 px at mean 255: foreground only. The selection is a composite with an
inner boundary.

- **`getValue("selection.size")` is the number of vertices, not the area**: 440
  on that disc. Count pixels with `getRawStatistics`.

### An overlapping shift-drag is one traced outline, not a composite

[TESTED] `makeRectangle`, then `setKeyDown("shift")` and a
`makeOval` that overlaps it, gives `selectionType()` **4**. Only parts that do not
touch give **9**. A test that needs a composite must draw one with a gap.

### An unqualified command acts on the current image, and after `close()` that is any survivor

**SILENT.** [TESTED] `run("Select None")` acts on the current image, so it must
come after `selectImage(...)`. It clears only that image; a selection on any
other survives. After `close()` the current image is an arbitrary survivor:
closing a third window left an unrelated image current, and an unqualified
`Select None` cleared that one. Identical inside and outside batch mode.

- **A helper that selects an image leaves its own choice current** [TESTED,
  rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20]. Called between `selectImage(...)`
  and the command meant for that image, it redirects the command: a
  `setThreshold` and a `Convert to Mask` landed on the helper's image, and the
  abort surfaces only later, in `Analyze Particles`, as `A threshold has not
  been set`. Select again after any helper call, or have the helper reselect
  what was current.

### `newImage`, `run("Duplicate...")` and `imageCalculator(... create)` leave their output current

[TESTED] The last is titled `Result of <A>`. Reading `getImageID()` straight
afterwards is safe for these three; it is **not** safe, in batch mode, after an
ImageJ2 command or a script that shows an image from another thread
(*`getImageID()` after a command that makes an image may still name the
source*).

### `run("Select None")` with no image open does not throw; `setColor()` and `resetThreshold()` do

**ABORT.** [TESTED] `setColor()` and `resetThreshold()` both throw
`There are no images open`. `Select None` does not, and
`setForegroundColor`/`setBackgroundColor` need no image either, which makes the
inconsistency easy to miss. In a reset helper, put nothing that takes an image
after `close("*")`.

### A selection scopes the filters, `Gaussian Blur...` included, and not a conversion

**SILENT.** [TESTED; `Gaussian Blur...`, rulebook tests, Fiji 2.18 / 1.54p,
2026-10-20] With a selection active, `Gaussian Blur` blurs inside it and leaves
the rest of the image as it was, so a selection left over from an earlier step
confines a blur meant for the whole image. `run("Select None")` before a blur
is load-bearing.

| command | scoped? |
|---|---|
| `Subtract...` / `Add...` / `Multiply...` / `Macro... code=v=…` | **yes** |
| `Clear` | yes: fills the selection |
| `Clear Outside` | yes: fills the **complement** |
| `Gaussian Blur...` | **yes**: a spike inside the selection spread, one outside stayed |
| `8-bit` and other conversions | no: whole image |
| `Convert to Mask` | no: whole image |
| `Gamma...` | **yes** [TESTED 2026-10-12: inside a rectangle 64 became 127, outside 192 stayed 192] |

### `run("Crop")` drops a rectangle and keeps any other selection; `run("Duplicate...")` of a rectangle leaves it on the source

**SILENT.** [TESTED, ImageJ 1.54p, `ij.ImageJ -batch` on Java 21, 2026-10-12;
the other selections, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] Cropped to a
rectangle, the image has **no** selection. Cropped to an oval, or any other
non-rectangular selection, it **keeps** it, moved to 0,0, and the pixels outside
it are not cleared: a scoped command that follows covers the oval, not the
image. After Duplicate of a rectangle the copy has none and
the source **still carries its rectangle**, so a scoped command that follows on
the copy covers all of it, and one that follows on the source, after a
`selectImage`, covers only the rectangle. Neither is a reason to drop the
`run("Select None")` before a scoped command: it costs a line and says what the
command will cover.

### `Clear` and `Clear Outside` fill with the background color, not zero

**SILENT.** [TESTED] On a binary mask with a white background set,
`Clear Outside` paints 255, foreground, and inverts the meaning of the image. Pin
`setBackgroundColor(0,0,0)` at the top of any macro that clears.

### `run("Make Inverse")` then `run("Set...", "value=0")` clears outside a selection without the background color

[TESTED, 2026-10-05, headless] Stretched afterwards, it gave the identical range
to `Clear Outside` under a black background on 36 real channels, traced and
freehand outlines. `Clear Outside` fills with the global background color
(*`Clear` and `Clear Outside` fill with the background color, not zero*), so
this route neither depends on that setting nor has to change it. A rectangle
covering the whole frame went through the `selectionType() >= 0` guard after
`Make Inverse` and left the frame untouched. **Guard it**: an unscoped `Set`
zeroes the whole image. On a composite in composite mode `Set...` reaches every
plane: write `value=0 slice` to clear one (*In composite mode, `run("Set...")`
and the other Process > Math commands change every plane unless told `slice`*).

### `getSelectionCoordinates(x, y)` returns the selection's own definition, and is its identity

[TESTED] Not a raster, and the only thing that reliably tells two selections
apart.

| selection | points returned | integer values? |
|---|---|---|
| rectangle | 4 | yes |
| polygon (3 vertices) | 3 | yes |
| freehand (360 points) | 360 | yes |
| oval, 60 × 40 | 64 | **no**: 124 of 128 values are subpixel |
| composite of two rectangles | 8: **both sub-regions**, not an outer hull | yes |

The read is deterministic, survives `run("Add Selection...")` and
`Overlay.activateSelection` unchanged, and behaves identically on a hidden
batch-mode image. So a string of `selectionType()` + bounds + every coordinate
is a usable identity for a selection. Format coordinates through `d2s(v, 2)`: an
oval's are subpixel, and bare concatenation rounds a number (*A bare number in a
string loses digits*).

### Bounds are not an identity, and neither are bounds plus area

**SILENT.** [TESTED] Two mirror-image triangles on one bounding box measured
identical bounds and identical pixel counts, 1200 each, and are different
regions. Anything keyed on either would merge them.

### `getSelectionCoordinates` with nothing selected aborts with `Selection required`

**ABORT.** [TESTED] It does not answer with the whole frame the way
`getBoundingRect` does.

### An oval or rectangle at fractional bounds is measured on whole-pixel bounds, and comes out larger

**SILENT.** [TESTED, ImageJ 1.54p, 2026-11-07] `makeOval` and `makeRectangle`
keep fractional bounds (`Roi.getFloatBounds` reads them back), but every
measurement takes the shape on whole-pixel bounds: the left and top edges
floored, the right and bottom rounded. So the shape measured is almost always
the larger:

| asked | pixels measured | its own area |
|---|---|---|
| `makeOval(80, 50, 40, 40)` | 1264 | 1256.6 |
| `makeOval(79.949, 49.930, 40.133, 40.133)` | 1313, as on (79, 49, 41, 41) | 1265.0 |
| `makeOval(80.4, 50.4, 39.2, 39.2)` | 1264, as on (80, 50, 40, 40) | 1206.9 |
| `makeOval(89.6, 59.6, 20.8, 20.8)` | 349, as on (89, 59, 21, 21) | 339.8 |
| `makeRectangle(79.6, 49.6, 20.8, 10.8)` | 231 | 224.6 |

A disc drawn at a measured center and radius therefore takes in up to a ring a
pixel wide, about 4% of a disc 40 pixels across, and a mean inside it is pulled
toward its surroundings. Round the bounds both ways before the call,
`makeOval(round(cx - r), round(cy - r), round(cx + r) - round(cx - r), ...)`,
and the shape measured is the one asked for, to the nearest pixel.

---

## Overlays

### Overlay entries keep the order they were added in, and survive a TIFF save

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-12-29] Index `i` is the entry
added `i`-th, and stays that entry's while nothing is removed. Saved with
`saveAs("Tiff")` and reopened, every entry came back with its shape, its name
and its place in the order.

### `Duplicate` carries the overlay onto the copy, moved to the crop, and drops entries outside it

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] With a selection, the copy
gets the entries that overlap the selection's bounds, their coordinates moved
with it. One partly outside keeps its whole shape, and one wholly outside is
left behind: six entries in, five out. A hidden overlay (`Overlay.hide`) is not
carried. Clear the overlay before duplicating if the copy is about to be
thresholded or measured.

### `Overlay.activateSelection(i)` leaves the selection active, so a later `Duplicate` crops

**SILENT.** [TESTED] After it `selectionType()` is the entry's own type (0 for a
rectangle), no longer -1, and a `Duplicate` crops to that entry.

### Activating an entry that has a position moves the image to it

**SILENT.** [TESTED] On a `c2 × t3` composite at frame 3,
`Overlay.activateSelection(0)` of an entry positioned `0,0,1` put the image on
frame 1. The selection stays active through a `Stack.setPosition` after it,
which then measures the frame set. Activate first, then set the frame to
measure. An entry with no position moves nothing (*`Overlay.addSelection` on a
stack does not tie the entry to the frame it was added on*).

### `Overlay.removeSelection(i)` compacts and renumbers

**SILENT.** [TESTED] A loop that removes while iterating forward by index skips
elements.

### `Add Selection` appends to the source image's overlay

**SILENT.** [TESTED] A loop that adds before duplicating grows the source as it
goes. Harmless if the loop bound was read beforehand; wrong if it is re-read
inside.

### `Add Selection` on a one-plane composite gives the entry no position

**SILENT.** [TESTED, batch mode, `ij.ImageJ -batch`, 2026-10-12] Added with
channel 2 of three current, `Roi.getPosition` read `c=0 z=0 t=0`, as on a single
image and an RGB. So drawing on a composite in place of an RGB snapshot leaves
every region showing on every channel.

### `Add Selection` on a hyperstack ties the entry to the current frame or plane

**SILENT.** [TESTED] `run("Add Selection...")` positions the entry
where the image stands: on a `c2 × t3` composite at frame 1 `Roi.getPosition`
read `0,0,1`, at frame 2 `0,0,2`, and on a crop of a `c2 × z3` stack `0,1,0`.
`Duplicate` and a ZIP save carry the position, so an outline meant for every
frame shows on one, and a reader that takes an entry on frame 1 as that frame's
own takes it. `Overlay.setPosition(0, 0, 0)` straight after the add puts it on
every plane, and that survives both. A one-plane composite from `newImage` gets
no position (above), but a crop of one made by `Make Composite` from a
two-plane stack got `0,1,0`: set it wherever the entry must be on every plane.

```
run("Add Selection...");
Overlay.setPosition(0, 0, 0);    // on every plane: the add put it on the current one
```

### `Add Selection` does not deduplicate

**SILENT.** [TESTED] Called twice on one unmoved selection it appends a second
identical entry, for every selection type. Where the operator drives it with the
`b` shortcut, a second press is indistinguishable from a second region: guard it
at the source, by comparing coordinates (*Selections*).

### Entries added from one unchanged selection are one object, so a per-frame position does not stick

**SILENT.** [TESTED headless, 2026-10-02] `Overlay.addSelection` three times on
one unchanged selection, each followed by `Overlay.setPosition(1, 1, f)` for
frames 2, 3 and 4, left all three entries on frame **4 4 4**: the last position
set moved every copy. With `run("Select None")` and `run("Restore Selection")`
between the adds they came back **2 3 4**. A new selection per add (`makeOval`
each time) is unaffected, which is why a loop drawing a fresh shape never meets
it.

### In script, an Overlay finds a selection by its shape, not by which object it is

**SILENT.** [TESTED, 1.54p, 2026-11-05, on both engines] `overlay.contains(roi)`
and `overlay.remove(roi)` go by `Roi.equals`, which compares the type, the
bounds and the length. Two entries of one shape are one to them: with `a` then
`b` of the same rectangle, `remove(b)` takes `a`. To take entries off and put
them back, keep the list, and `clear()` the overlay and `add` them again in
their order.

### `Overlay.addSelection` on a stack does not tie the entry to the frame it was added on

[TESTED] Unlike `run("Add Selection...")` on a hyperstack (*`Add Selection` on a
hyperstack ties the entry to the current frame or plane*), it gives the entry no
position. Added while sitting on frame 4 of a ten-frame stack, an entry did not
pull the stack back to frame 4 when activated from frame 1. It shows on every
frame, and `Overlay.setPosition(0)` is not needed to make it do so. Scrolling a
stack keeps every marked region in place.

### `Overlay.addSelection` accepts a fill, including an alpha-prefixed hex

[TESTED] `(color, width, "#40ffff00")` and `("", 0, "#5500ff00")` are both taken
without complaint, as is a plain color name in the fill slot. The fill can be
left out: `(color, width)`. `Overlay.remove` clears the whole overlay.

### An empty stroke is not an invisible one; a transparent hex stroke is

**SILENT.** [TESTED] Counted by flattening and counting every non-background
pixel, on one oval:

| added as | reads back | drawn |
|---|---|---|
| `("yellow", 1, "")` | `stroke=yellow fill=none` | 834 px |
| `("", 0, "")` | **`stroke=none fill=none`** | **834 px** |
| `("#00ffff00", 1, "")` | `stroke=#00ffff00` | **0 px** |
| `("#00000000", 0, "")` | `stroke=#00000000` | **0 px** |

An empty stroke reads back as `none` and then renders in the default ROI color
anyway: `roicolor` in `IJ_Prefs.txt`, yellow on a stock install. So
`Roi.getStrokeColor` returning `none` says nothing about whether the entry
appears. An entry meant to be stored but not seen needs an alpha of `00` in an
aarrggbb stroke.

- **`Overlay.hide` does not hide it either**: the entry still flattens, and the
  entries survive both `hide` and `show`.
- A transparent entry is what lets an overlay carry geometry that is saved but
  not drawn.

### An outline of a region with a hole traces the hole

**SILENT.** [TESTED] On a 140 px disc with a 30 px disc cleared from its center,
the holed selection drew 680 stroke pixels and a hole-filled copy of the same
region 560;
the difference of 120 is the hole's circumference (~94 for r=15). The areas
differ by 716 against a hole of ~707. A second ring appears a pixel outside
whatever else marks that hole, and reads as a region nobody added; where
something else marks the hole, the two lines land on each other and neither is
legible.

Fill the hole on a **copy** before drawing if the outline is meant to show only
the outer boundary. The filled region can be derived from the selection alone
where the mask is gone: `Create Mask` → `Fill Holes` → threshold → `Create
Selection` returns the outer boundary and transfers correctly [TESTED: bounds
identical across images]. Threshold rather than trusting the mask's polarity:
`Create Selection` on a binary image takes the foreground, and which value that
is depends on Binary Options and on whether the LUT inverts.

### Overlay entries pick up clicks and drags until `Overlay.selectable(false)`

**SILENT.** [TESTED] By default a click held still on an entry for more than 250
ms, or a quick ctrl or alt click, makes that entry the image's selection, and a
drag that starts inside it then moves the entry instead of drawing. Where an
operator has to draw on an image that already carries marks, a region covering
most of the field makes this happen often, and it presents as "the rectangle
tool does not work" while every other interaction looks normal.

`ij.gui.Overlay` carries `selectable` / `setDraggable` / `isSelectable`, and
`Overlay.selectable(false)` is reachable from the macro language. It leaves the
overlay itself alone (same entry count, same colors, survives a TIFF round
trip); it is a property of the overlay on the open image, not of what is saved.

- **A painting tool is no protection: a modifier click picks an entry up
  under the paintbrush** [TESTED, in the GUI with the
  StartupMacros paintbrush]. A click with ctrl, alt or cmd held, released on the
  pixel it was pressed on, makes the entry under it the image's selection. The
  entry stays in the overlay and is left moving, so the next stroke paints AND
  drags the drawn mark: an outline went from `60,10` to `146,32` under one
  stroke. `Overlay.selectable(false)` stopped it completely, with no selection
  and no movement, and the stroke still painted.
- **The test is in `ImageCanvas.mouseReleased`, not in a tool, and it has two
  branches** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20]. Both need the
  release on the pixel of the press. A quick ctrl or alt click (cmd on a Mac)
  picks the entry up only while the image holds no selection with any width at
  the release: under the rectangle, oval, text and hand tools and a macro tool
  such as the paintbrush, which leave none, it does; under the polygon,
  freehand, straight line, polyline, freeline, angle and point tools, which
  start a 1 x 1 selection on the press, under the wand, which traces one, and
  inside a selection the image already holds, it picks nothing up. A click held
  still for more than 250 ms picks the entry up with or without a modifier,
  selection or not, under every tool but polyline, freeline and the macro and
  plug-in tools in toolbar slots 15 and up. A click that moves by a pixel
  activates nothing, which is why it looks intermittent.

### With no selection and no threshold, `run("Create Mask")` masks the overlay

[TESTED, headless and in the GUI]

| overlay | the mask |
|---|---|
| one zero-transparent image entry (`Add Image...` with `zero`), alone | exactly the image's non-black pixels, 1200 of 1200 |
| the same image entry beside one outline | **the whole frame**, 86400 of 86400: every entry is filled, and an image entry is a frame-sized rectangle |
| emptied by removing its only entry | an empty `Mask`, not an error |
| no overlay at all | a macro error, *Area selection, overlay or thresholded image required* |

- **A threshold on the image replaces the overlay entirely.** The
  threshold is masked, the overlay ignored, and the new window is titled `mask`
  in lower case, so closing `Mask` does not catch it.
- **A pixel of brightness 1 or less is counted but not drawn.** A `(1,1,1)` patch
  of 100 px went into the mask and changed nothing a `Flatten` could see.
- **An open window titled `Mask` is drawn into.** Visible and 8-bit, it
  is reused and ORed with the new mask: its own 100 px plus 1200 came back as
  1300, in one window. Hidden in batch mode it is not found, and a second `Mask`
  appears beside the untouched first. Close every mask window first, in either
  case, and take the result as the newest image by index.

### One overlay can carry a separate region per frame of a hyperstack

[TESTED, headless] On a `c × z × t` hyperstack the record
survives everything a per-frame region has to cross.

```
makeRectangle(...);
Overlay.addSelection("yellow", 1);
Overlay.setPosition(1, 1, t);     // acts on the LAST entry added
...
Overlay.activateSelection(i);
Roi.getPosition(c, z, t);         // multiple-return: writes into its arguments
```

| | |
|---|---|
| position stored and read back per entry | **yes**, 5/5 |
| survives `run("Duplicate...", "duplicate")` | **yes**, and coordinates rebase on every entry |
| survives `saveAs("Tiff")` → `open()` | **yes** |
| an entry added by `Overlay.addSelection` with **no** `Overlay.setPosition` | reports **`t = 0`** |
| `Overlay.setPosition(0, 0, t)` | accepted, and reads back as `0,0,t` |

**`t = 0` is the sentinel for "every frame", not a missing value.** It is what an
unpositioned entry reports, which matches such an entry showing on every frame.
A reader can tell a whole-stack region from a per-frame one without a side
record.

### Never address per-frame overlay entries by index

**SILENT.** [TESTED] A frame with no region contributes no entry,
so the overlay is shorter than the stack and every index after the gap is off by
one. On a five-frame stack whose frame 3 has no region, index 2 holds frame 4:
a valid selection, so nothing errors and nothing is empty, and the measurement
is of the wrong frame for that frame and every one after it. A short overlay is
the ordinary case wherever regions come from thresholding: anything below the
cut in a given frame yields nothing for that frame.

**Walk the entries once and build frame → index from `Roi.getPosition`.** A
frame with no entry then reads as absent, so a caller can emit `NA` rather than
a neighbor's region.

- **`Roi.setName` is a working fallback** [TESTED]: names survive `Duplicate`
  and the TIFF round trip and stay attached to the right entry, so a reader can
  match on a name it wrote if positions are ever unavailable.

---

## Painting on an image

### `setTool("Paintbrush Tool")` gets whichever of two same-named paintbrushes the toolbar holds

**SILENT.** [TESTED, in the GUI on a StartupMacros toolbar; the
keyword fall-through and the built-in tool, rulebook tests, Fiji 2.18 / 1.54p,
2026-10-20] Fiji's StartupMacros installs a **macro tool**
called `Paintbrush Tool`, and ImageJ has a **built-in** `BrushTool` with the same
name. Which one a toolbar slot holds is the user's toolbar state.

- **`setTool("Paintbrush Tool")` matches toolbar slots only**, IDs 10 and 15-21
  [TESTED: slot 19, with `Toolbar.getPlugInTool` null, so the macro tool]. With
  no slot of that name it falls through to keyword matching, and "brush" selects
  the **selection** brush: every stroke becomes a selection and nothing is
  painted [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20].
- **`run("Paintbrush Tool Options...", "brush=N")` reaches the macro tool only**
  [TESTED: Prefs `startup.brush` followed `brush=7` then `brush=3`, and
  `brush.width` and `brush.overlay` did not move]. The built-in tool reads
  `brush.width` and `brush.overlay` once, when it is installed [TESTED, rulebook
  tests, Fiji 2.18 / 1.54p, 2026-10-20]: a width and overlay set after the tool
  was built changed nothing.
- **The macro tool paints exactly the foreground color into the pixels**, with
  `setLineWidth`, `moveTo` and `lineTo`: no antialiasing, 4725 of 4725 and 935
  of 935 changed pixels exactly the foreground [TESTED]. **Alt paints the
  background color**, black if it is black [TESTED], and ctrl-click is an
  ordinary click that leaves a dot [TESTED].
- **The built-in tool can paint onto an overlay instead**, a zero-transparent
  image entry named `[Brush]`, when `brush.overlay` was on at install, and its
  ctrl-click picks a new foreground color up from the image [TESTED, rulebook
  tests, Fiji 2.18 / 1.54p, 2026-10-20]. Painting there makes the image's whole
  overlay unselectable.

A macro that reads paint back has to check which tool it got: a toolbar slot at
all, the foreground and background still what it set once the operator is done,
and no `[Brush]` entry. Pin the background to the paint color too, or an alt
stroke paints something else. A modifier click picks an overlay entry up under
the paintbrush, and a click held still for more than 250 ms under most tools
(*Overlays*).

### One exact color is read back from an RGB image by thresholding each channel at its component and ANDing

[TESTED headless, on fourteen ramp LUTs] Split with `RGB Stack` and
one `Duplicate` per slice, then `setThreshold(v, v)` and `Convert to Mask` on each
8-bit image, at 0 and at 255 alike, then `imageCalculator("AND", ...)` twice. On
1504 px of strokes the result matched a pixel loop and a before/after difference
on every one of the fourteen, with no `imageCalculator` call on an RGB image.

- **`Flatten` added no pixel of the paint color** when it burned a yellow outline
  and a white disc into all fourteen renders. The blends at the edges of the
  marks never landed exactly on magenta or green.

### A ramp LUT already holds its end color wherever the display saturates

**SILENT.** [TESTED headless] The exact-color read is exact only
while the image cannot already hold the color: magenta paint on a Magenta ramp
found 2109 saturated pixels already magenta and read every one as paint. A ramp
from black to `(R,G,B)` holds only colors on that line, so magenta is absent from
every ramp not ending in magenta and green from every ramp not ending in green.
Check the image for the color before anything is painted.

### Taking the canvas off its own mouse listener lists stops every tool on that window

[TESTED, in the GUI, on a window shown with `setBatchMode("show")`] An
`ImageCanvas` registers itself as its own `MouseListener` and
`MouseMotionListener`, and nothing else listened on a plain window. Built-in,
macro and plug-in tools are all dispatched from those two handlers. Take the
canvas off both lists and add your own listener, and no tool acts on that window:
with the rectangle tool selected a drag made no selection, and with the
StartupMacros paintbrush selected a real stroke painted nothing. Put the canvas
back and normal handling returns. The toolbar is never changed.

- **The listener has to be Java or JavaScript.** The macro language has no event
  callbacks. `eval("script", ...)` runs on the macro's own thread, and the
  listener it attaches then runs on the event thread while the macro waits at a
  non-blocking dialog. Build the adapters from object literals with every
  interface method present, as for any script meant for both Rhino and Nashorn.
- **Pass SPACE through and panning survives.** While `IJ.spaceBarDown()` is true,
  hand presses, drags and releases to `canvas.mousePressed` and friends. Handle
  moves with `canvas.setCursor(sx, sy, ox, oy)`, which records where the mouse
  is, so `+` zooms about it, without running any tool.
- **`ImageJ.keyPressed` returns at once for a consumed event.** ImageJ's key
  handler is the `ImageJ` instance, registered on both the canvas and the
  `ImageWindow`. Put your key listener ahead of it on both (remove ImageJ's, add
  yours, add ImageJ's back) and consume only the keys you own. A consumed CTRL+Z
  never reached ImageJ's own Undo, and SPACE, left alone, still set
  `spaceBarDown`.
- **A hidden batch-mode image is reachable by its ID** from a listener, so a
  listener can hold a mask the operator never sees (*A hidden image is found by
  its ID from any thread while batch mode is on*).
- **It is cheap.** A handler that stamps a 2 px brush and calls `updateAndDraw`
  cost 0.8 to 1.2 ms per mouse event, on 1080 x 720 and on 2048 x 2048.

---

## ROI Manager

### With no manager window, a batch-mode population is lost on leaving batch mode

**SILENT.** [TESTED 2026-09-26; mechanism read from the ij-1.54p
bytecode] While batch mode is on and **no ROI Manager window exists**, every
manager call, `Analyze Particles ... add` and `roiManager("add")` alike, goes to a
hidden manager the interpreter holds (`Interpreter.getBatchModeRoiManager`).
Both `setBatchMode(false)` and `setBatchMode("exit and display")` discard it. The
count after that opens a new, empty window, and returns 0:

```
setBatchMode(true);                      // no manager window open
run("Analyze Particles...", "... add");
print(roiManager("count"));              // 2  <- the hidden manager
setBatchMode(false);
n = roiManager("count");                 // 0  <- and a window opens, empty
```

Only the first pass is lost. That count opened a real window, and with a window
open every later batch-mode population goes into it and survives. So a
per-image loop saves nothing from its first image and everything from the rest,
with no error, and a run started with the window already open loses nothing.

- **The fix: open the window OUT of batch mode**, before the first population:
  `if (!isOpen("ROI Manager")) run("ROI Manager...");`. `run("ROI Manager...")`
  **inside** batch mode opens the hidden one, not a window, and fixes nothing.
- **`isOpen("ROI Manager")` sees only the real window**, never the hidden one, so
  it is the test for whether a population is safe.
- **`close("ROI Manager")` loses the next batch-mode pass for the same reason**:
  it removes the window. A close in every teardown gives 2, 0, 0 over three
  passes; no close gives 2, 2, 2; one close, then five passes, gives 0, then 2,
  2, 2, 2. Populated OUT of batch mode, the same close in every teardown gives
  2, 2, 2: the loss is batch mode's, not the close's.
- **Closing the window does empty the manager**: passes without a reset
  accumulate 2, 4, 6; with a close they hold at 2.
- **A test of this must control the window at the start.** Any count made out of
  batch mode opens one, and with it open the loss does not appear.

### `close("ROI Manager")` with Show All active raises a modal dialog

**HANG**, unattended. [TESTED] It prompts *"Save the N displayed ROIs as an
overlay?"*:

| how entries got in | prompt on close? |
|---|---|
| `roiManager("add")` | no |
| `run("To ROI Manager")` | **yes**: it turns Show All on |
| `roiManager("add")` + `roiManager("Show All")` | **yes** |

Show All state persists across runs, which makes this look intermittent. Empty
the manager first, `roiManager("reset")`, and the close raises no prompt.

### Show All can put the manager's ROIs into a saved file

**SILENT.** [TESTED; `RoiManager.setOverlay` and
`FileSaver.getOverlay`, ij-1.54p] On a displayed image, Show All sets a list on
the image's canvas, not its overlay, and `saveAs("Tiff")` writes that list as the
file's overlay **when the image has no overlay of its own**: 3 of 3 entries
landed in a file whose image owned none. On a hidden image there is no canvas,
so Show All puts the ROIs into the image's own overlay instead, and they are
saved with it. A hidden image saved while the flag is merely on, not re-applied,
got nothing.

### `roiManager("count")` opens the manager window as a side effect

[TESTED] Only out of batch mode: inside it, with no window open, the call
creates the hidden manager instead (first entry of this chapter).

### The manager window opens at the `manager.loc` preference, centered with none

**SILENT.** [TESTED, Fiji 2.18 / 1.54p, Windows 11, 2026-12-03; read
from the 1.54p `RoiManager.showWindow`, `RoiManager.close` and
`Prefs.getLocation`] The window is built at the point ImageJ's preferences keep
under `manager.loc` (`"x,y"`), which every close of the manager writes, and with
none it is centered on ImageJ's screen. So where it appears is that operator's
history. Set the point before opening it, and it opens there:

```
ok = call("ij.Prefs.set", "manager.loc", "0,440");   // assigned: call() returns null here
run("ROI Manager...");                                // out of batch mode
```

The location is set before `show()`, so the window is never seen anywhere else.
Opening it costs no eval: the whole call, the window's build included, took 16
ms. A point counts only with room for the window on a screen (x + 100 and y + 40
inside it) and, the first time a session reads it, inside the usable screen;
anywhere else the window is centered. The preference is saved when ImageJ quits,
so the point outlives the session, as a close would make it anyway.

- **An open manager's position cannot be read through `call()`.** `RoiManager`
  overrides `toString` to `RoiManager[size=0, visible=true]`, so
  `call("ij.WindowManager.getFrame", "ROI Manager")` gives the count, not the
  bounds that the Log and the main window give (*Most window chores need no
  eval*). Reading or moving an open manager takes an eval:
  `WindowManager.getFrame('ROI Manager').setLocation(x, y)` (18 to 25 ms).
- **A move does not stick past a close.** The next opening goes back to
  `manager.loc`, which the close rewrote to wherever the window was.

### `roiManager("reset")` can throw `ArrayIndexOutOfBoundsException` from `FlatListUI.paintCell`

[OBSERVED; a race with Swing's painting, which no test can force] It is thrown
on Swing's event thread, while Swing is painting the manager's list. Results are
unaffected; the console fills with exceptions.

### `Overlay.activateSelection(i)` with `run("Create Mask")`, and `Analyze Particles ... show=Masks`, make masks without the manager

[TESTED, on known-area shapes]

- **`Overlay.activateSelection(i)` → `run("Create Mask")`** creates a new 8-bit
  window titled `Mask`, foreground 255 on background 0 (a visible 8-bit `Mask`
  already open is drawn into instead: *With no selection and no threshold,
  `run("Create Mask")` masks the overlay*). It honors a **composite** selection
  exactly, not its bounding box.
- **`Analyze Particles ... show=Masks`** produces `Mask of <title>`, 8-bit,
  max 255: a binary mask, not a label image.
---

## Measurement

A measurement reading the wrong region or channel returns a full table of
plausible numbers, and nothing downstream can tell.

### Every measurement honors a selection; only `run("Measure")` honors *Limit to threshold*

[TESTED]

| | honors a selection? | follows the current channel? | honors *Limit to threshold*? |
|---|---|---|---|
| `getRawStatistics` | **yes** | **yes** | **NO** |
| `getValue("...")` | **yes** | yes | **NO** |
| `getHistogram` | **yes** | yes | untested |
| `run("Measure")` | **yes**: the shape, not its bbox | **yes** | **YES** |
| measure after `Overlay.activateSelection(i)` | **yes**: the ROI, not the frame | yes | — |

`getValue("Mean")`, `getRawStatistics` and `run("Measure")` agree exactly on the
same ROI, but only while *Limit to threshold* is off.

### `run("Measure")` measures an irregular selection's shape, by every route

[TESTED, 20 of 20 readings] Directly, after `Stack.setChannel`, after `Create
Selection` → `Restore Selection` from a mask, and after
`Overlay.activateSelection`: a ring of 8400 px, a composite selection inside a
10000 px bounding box, measured 8400 px and the ring's mean, never the box's.
The selection survives a channel change with its type and pixel count intact, so
setting the ROI first and the channel second is safe.

### `getValue` ignores which columns `Set Measurements` ticks but follows its redirect, and adds no Results row

**ABORT, for a key that begins with no column name; SILENT, for one that only
begins with one.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20]
`getValue(key)` measures with every column switched on, whatever `Set
Measurements` ticks, so the shape keys resolve with no shape flags set: `Area`,
`Perim.`, `Circ.`, `AR`, `Round`, `Solidity`, `Major`, `Minor`, `Feret` and
`MinFeret` under `"area redirect=None decimal=3"` equal what `run("Measure")`
gives with those columns ticked, at 8, 16 and 32 bits. The same property makes
it ignore *Limit to threshold*. It does **not** ignore `redirect=`: with a
redirect set, `getValue("Mean")` on one image returned the target's mean. It
adds no rows to the system Results table, so a macro can build its own rows
with `setResult` and read `getValue` in the same loop.

- **Each `getValue` measures every column again, so several readouts of one
  selection cost one measurement each. `List.setMeasurements`, then
  `List.getValue` for each, costs one** [TESTED, rulebook tests, Fiji 2.18 /
  1.54p, 2026-11-18, headless]. With no redirect the values are `getValue`'s
  exactly (`Area`, `Mean`, `Median`, `StdDev` and `RawIntDen`, on a composite
  selection, at 8, 16 and 32 bits, with only area and mean ticked, and with
  *Limit to threshold* ticked or the image calibrated). **SILENT: it does not
  follow `redirect=`.** On S with `redirect=T`, `getValue("Mean")` read T and
  `List.setMeasurements` read S. Clear the redirect first
  (`run("Set Measurements...", "... redirect=None ...")`) wherever the two may
  be swapped. Five `getValue` calls become one measurement: a selection traced
  over a large image pays the shape columns once, not five times.

Spelling is exact: `Perim.` and `Circ.` carry a trailing dot, `Round` does not.
A key is passed on when it begins with a column name: one that begins with none
(`Perim`, `Circ`, `area`) aborts with `Invalid key`, but one that only begins
with one (`Round.`, `Roundness`, `Minimum`) returns **NaN** with no error.

- **Analyze Particles' `Circ.`, one particle at a time** [TESTED, 2026-10-23,
  1972 particles of real 8-bit masks, under `-batch`]: `doWand(x, y, 0,
  "8-connected")` on a 16-bit label image of the mask (one value a particle,
  labeled by `floodFill(x, y, "8-connected")`), from the particle's first pixel
  in raster order (on its top row, so the wand takes the outer outline),
  `getValue("Perim.")`, and `4 * PI * n / (perim * perim)` capped at 1 (`^` is
  exclusive OR in this language, not a power), `n` the particle's own pixel
  count, equal the command's `Circ.` to 1e-6 on every one. The command lists
  particles in that same raster order of first pixels. Holes are left out of
  `n`, as the command leaves them out of the area without *Include holes*.

### `getHistogram` and `getRawStatistics` count a selection's shape, not its box

**SILENT.** [TESTED, 2026-10-05, headless, synthetic 16-bit] Under a 100 x 100
oval, `getHistogram` summed to 7860 at both 256 and 65536 bins, the `n`
`getRawStatistics` returned, against a 10000-pixel bounding box. A composite of
two ovals with a gap (type 9) kept its count through the same calls. So an
auto-stretch that takes `nPixels` from the frame dimensions must clear the
selection first, or the two disagree; one meant to read inside an outline takes
`nPixels` from `getRawStatistics`, which with no selection is width x height.

### Each image keeps its own selection and current channel

[TESTED] State does not leak between images.

### Pixel counts come from `getRawStatistics`; `getStatistics` gives calibrated area

**SILENT.** [TESTED] With 1 pixel = 0.5 µm set, the same 2500-pixel region
reports 2500 raw pixels from `getRawStatistics(n, ...)`, and 625, the calibrated
area, from `getStatistics(n, ...)` and `getValue("Area")`. `getStatistics`'s
first argument is area, not a count. A size cutoff expressed in pixels silently
changes meaning the moment anything calls `run("Set Scale...")`.

### On a 32-bit image, an area and a pixel count leave out NaN pixels

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-12-29, headless] With
10 of the 100 pixels inside an outline NaN, `getRawStatistics`,
`getValue("Area raw")` and `getHistogram` count 90, and `getStatistics`,
`getValue("Area")`, `List.setMeasurements` and `run("Measure")` give the area of
90. So on a computed image that marks empty pixels NaN (a ratio, a lifetime),
one outline has a different area in each channel, and a fraction with such an
area under it can pass 1. Over NaN alone the area is 0, the mean NaN and the
minimum 1.7977E308. For the outline's own size, count it on an image that cannot
hold NaN:

```
getDimensions(w, h, channels, slices, frames);
newImage("Count", "8-bit black", w, h, 1);
run("Restore Selection");
getRawStatistics(n);                     // every pixel of the outline
close();
```

### *Limit to threshold* splits `run("Measure")` from the getters

**SILENT.** [TESTED] With `limit` set and a live threshold, on a 10000 px
selection containing 3600 px above the cut:

| | count | mean |
|---|---|---|
| `getRawStatistics` | 10000 | 78.4: **ignores limit** |
| `getValue("Mean")` | — | 78.4: **ignores limit** |
| `run("Measure")` | **3600** | **200: honors limit** |

- **`Measure` takes the intersection** of the threshold and the active
  selection, not the thresholded pixels outside it.
- **With no threshold live, `limit` is inert**: the measurement is unrestricted,
  not empty. In a per-cell loop that thresholds only some channels, it applies to
  some rows and not others.
- **`limit` persists across macro runs and across `close("*")`.** A single tick
  in the GUI changes every later `Measure` in every macro.
- **Omitting `limit` from a `Set Measurements` option string clears it.** The
  option string is complete (every unlisted checkbox is turned off), so a macro
  need only call `Set Measurements` to be safe from an inherited one.

### `redirect=` measures in another image, and a stale one aborts or measures a closed image: name `redirect=None`

**ABORT, or SILENT.** [TESTED; the closed target and the calibration, rulebook
tests, Fiji 2.18 / 1.54p, 2026-10-20] `Set Measurements ... redirect=Signal` then
`Analyze Particles` on a mask finds objects in the mask and measures intensity in
the redirected image, one row per object: the one-pass route to per-object
intensity, with no per-object loop.

- Per-object means come from the redirected image exactly, where the mask alone
  would give 255 for all.
- **Area is counted on the analyzed image and scaled by the target's
  calibration**: 400 px of an image with no scale, redirected to one at 0.5 µm
  a pixel, read 100.
- It survives batch mode and the target being renamed (the binding is to the
  image, not the title), and **follows the target's current channel**.

A redirect whose target has been closed does one of two things to the next
measurement, in that macro or a later one:

| the target was closed | the next measurement |
|---|---|
| from a window | **aborts**: `Redirect image ("Signal") not found.` |
| while hidden in batch mode | **reads the closed image's pixels**, with no error |

`Set Measurements` persists across runs, so a redirect left set by one macro
stops an unrelated one, or feeds it another image's intensities. **Name
`redirect=None` explicitly in every macro that measures.**

---

## Bit depth, histograms and intensity scaling

### Nominal bit depth does not describe the data

**SILENT.** A 12-bit camera image saved as 16-bit leaves the top of
the histogram permanently empty, so any calculation assuming a 65536 ceiling,
saturation detection especially, is wrong for it. Use the observed maximum,
never the nominal one.

### Past an image's depth, `setPixel` and `changeValues` clamp, and `setColor` aborts

**SILENT, and ABORT late.** [TESTED]

| | 8-bit | 16-bit |
|---|---|---|
| `setPixel(x, y, top + 1)`, or any value past the top | reads 255 | reads 65535 |
| `setPixel(x, y, -1)` | reads 0 | reads 0 |
| `changeValues(v, v, top + 1)` | reads 255 | reads 65535 |
| `setColor(top + 1)` | **ends the run** | **ends the run** |

They clamp and do not wrap. So an image's depth is a limit on the objects it can
number: a scan that writes labels with `setPixel` past 65535 merges every later
object into label 65535 with no error, and one that uses `setColor` and
`floodFill` stops at the 65536th. `floodFill` in the color already there changes
nothing and returns, so a label equal to the value a scan looks for is never
filled.

A 32-bit image holds exact whole numbers only to 16,777,216: `setPixel` of
16777217 reads 16777216, and of 16777219 reads 16777220. `getHistogram` has no
limit of its own: 1,000,000 bins over 1,000,000 labels each held exactly 1.

**From a script, `ImageProcessor.set` and imglib2's integer types wrap, where
`putPixel` clamps** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, imglib2 8.0.0,
2026-11-21]:

| written | 16-bit reads | 8-bit reads |
|---|---|---|
| `ip.set(i, top + 1)`, `ip.setf(i, top + 1)` | 0 | 0 |
| `ip.set(i, top + 2)` | 1 | |
| `ip.putPixel(x, y, top + 1)` | 65535 | 255 |
| imglib2 `UnsignedShortType` / `UnsignedByteType`, `setReal(top + 1)` | 0 | 0 |
| `UnsignedShortType.setInteger(70000)` | 4464 | |
| `UnsignedShortType.setReal(65535.6)`, rounded up past the top | 0 | |
| `UnsignedByteType.setReal(-1)` | | 255 |

So a script that numbers labels past the depth loses every 65536th object to
the background, and gives the rest the labels of earlier ones, with no error.
Refuse, or write 32-bit, before the count reaches the top.

`run("16-bit")` is no way down from 32-bit labels:

| before it | label 50000 | label 50001 | label 99999 | values left, of 100,000 |
|---|---|---|---|---|
| a new image, Scale when converting on, the default | 65535 | 65535 | 65535 | 2 |
| `resetMinAndMax()`, Scale when converting on | 32768 | 32768 | 65535 | 65536 |
| `setOption("ScaleConversions", false)` | 50000 | 50001 | 65535 | 65536 |

### `run("8-bit")` scales by the current display range: `setMinAndMax` before every conversion

**SILENT.** [TESTED] The same 16-bit value 5000 became 255 or 128 depending only
on `setMinAndMax`. Every threshold parameter then means a different physical
intensity in every image, and where brightness correlates with experimental
condition the segmentation drifts with condition: a systematic, biologically
plausible artifact.

### Set the range and convert to 8-bit to bake a display range into pixels; the LUT comes too

[TESTED] The result is a picture of the rendering, not of the data.
The LUT survives the conversion, so a channel carrying an assigned color comes
out in that color. Call `run("Grays")` first if the point is to judge
brightness, since a dark assigned color makes a dim frame harder to read.

### `setMinAndMax` stores an integer range at 16-bit

**SILENT.** [TESTED] `setMinAndMax(46.1172, 300.25)` reads back
through `getMinAndMax` as 46 and 300, so a bound taken from `getHistogram`'s
fractional `vals[]` moves by up to 0.5 gray levels. Immaterial to a rendering. A
test asserting that two routes chose the same range needs a tolerance, not
equality.

### A gamma curve put in the LUT changes no pixel, and is saved with every copy

**SILENT.** [TESTED, ImageJ 1.54p, `ij.ImageJ -batch` on Java 21, 2026-10-12]
`getLut`, then `setLut` with each entry moved along the ramp (entry i at
(i/255)^gamma of the way from entry 0 to entry 255), gives a gamma display with
no pixel changed:

| after | the curve | the display range |
|---|---|---|
| `setLut`, single 16-bit image | in place | kept |
| `setLut` on one channel of a composite | that channel only | every channel's kept |
| `setMinAndMax` afterwards | kept | the new one |
| `Duplicate...` (one channel or all) | carried | carried |
| `Z Project...` of a composite | carried, per channel | carried |
| `run("8-bit")` | carried (the pixels scale linearly by the range) | 0-255 |
| `run("RGB Color")` | **baked into the pixels** | - |

So a curve put on for a screen is saved with the image by anything that
duplicates, projects or converts it and then writes a TIFF; put the straight
ramp back first. An inverting LUT curves the same way (white to black).

- **`Merge Channels` drops it**: a source with a curved gray LUT still takes its
  slot's color, as a straight ramp. When a merge follows, curve the 8-bit pixels
  with `Gamma...` instead.
- **In a window too** [TESTED, a composite shown under `-macro`, rulebook tests,
  Fiji 2.18 / 1.54p, 2026-10-20]: `setLut` on channel 1 of a shown
  three-channel composite, then a redraw, curved channel 1 only and kept every
  channel's range. `setChannelLut` writes the old LUT's range onto the new one,
  and the next draw copies the range from a per-channel store that
  `setMinAndMax` has already updated [read from the 1.54p
  `CompositeImage.setChannelLut` and `updateImage`].

### `Gamma...` on 8-bit truncates

**SILENT.** [TESTED, ImageJ 1.54p, `ij.ImageJ -batch` on Java 21, 2026-10-12]
`value=0.5` on a
ramp gave 0, 127, 180, 255 for 0, 64, 128, 255, where `255 * (v/255)^0.5` rounded
is 0, 128, 181, 255. A LUT curve built with `round()` and the command differ by
one gray level at most: immaterial on a picture, not on a test asserting the two
agree.

### `getHistogram` is value-indexed at 8-bit and at 65536 bins, and scaled at 16-bit with 256

**SILENT, in `vals[]` at 16-bit.** [TESTED; `vals[]`, rulebook tests, Fiji 2.18 /
1.54p, 2026-10-20]

| call | behavior |
|---|---|
| 8-bit, 256 bins | **value-indexed**: `counts[v]` is the pixel count at `v` |
| 8-bit, other bin counts | **the selection is dropped**: the whole image is counted, rescaled over `[0, 257)`, so `v` lands in bin `floor(v × n / 257)` |
| 16-bit, 256 bins | **scaled** over `[min, max+1]`; `counts[]` is NOT value-indexed |
| 16-bit, 65536 bins | **value-indexed**; `vals[]` is not returned |
| 24-bit RGB, 256 bins | **value-indexed**, over the GRAY conversion (below) |

The 16-bit scaling spans `[min, max+1]`, not `[min, max]`: a label image holding
1..5 with `max = 5`, read with 256 bins, put its labels in bins 42, 85, 128, 170,
213, `floor(v × 256 / 6)`.

**At 16-bit, `vals[i]` is not the intensity bin `i` holds.** It steps by
`(max - min) / nBins` while the bins step by `(max - min + 1) / nBins`, so it
lags by `i / nBins` of an intensity: nothing at the bottom, almost one at the
top. On values 100..105, bin 213 holds 105 and `vals[213]` is 104.16. Take the
intensity from the index, `min + i × (max - min + 1) / nBins`, not from `vals[]`.

**SILENT at 8-bit with any count but 256** [TESTED]: over a
716-pixel oval of 50s, 1024 bins and 65536 bins each counted all 10000 pixels
of the image, with 50 in bins 199 and 12750. 16-bit honors the selection at
every count. Choose the count by depth:

```
bins = 256;                          // 8-bit and RGB
if (bitDepth() == 16) bins = 65536;
getHistogram(vals, counts, bins);
```

### At 16-bit, a width read off a 256-bin histogram is a function of the maximum

**SILENT.** [TESTED] The bin width is `(max - min + 1) / 256`,
so a width read off a 256-bin histogram (a peak's half width, a shoulder, a
knee) is scaled by the brightest pixel in the frame, not by the thing measured.
One speck of debris rescales it: a half width at half maximum came back as
`10.2` on a frame whose max was 1558 and `1.2` on one whose max was 209, from
backgrounds of the same width. Measure widths on the value-indexed histogram
(`getHistogram(v, c, 65536)` at 16-bit), where a bin is one intensity and nothing
rescales it.

### The mode can be the clip level, and then every mode-anchored statistic inverts

**SILENT.** [TESTED] Saturated pixels all land on one value while a
real background spreads over hundreds, so the most common value becomes the
saturation ceiling as soon as the clipped pile is taller than the tallest
background bin. That needs far less saturation than it sounds: it happened on 7
of 60 real channels at 1.74% to 4.59% saturated, and a synthetic sweep on a clean
frame put the crossover between 2% and 5% planted. Once the mode is the ceiling,
a width measured upward from it is 0 and anything divided by that width is 0, so
the brightest possible frame scores as the emptiest.

**Exclude the top value before taking the mode**: find it over `min .. subMax`,
where `subMax` is the highest value strictly below the maximum. On an
unsaturated frame this is free: it removes one value from a search over
thousands, and on a 23-field measurement it changed no number.

### A percentile read from a histogram moves in steps of range / bins

**SILENT.** [TESTED; the edge, rulebook tests, 2026-11-07]
`getHistogram(v, c, n, lo, hi)` over a selection's own range gives the bin's
lower edge, not the value, so one bright pixel coarsens every percentile read
from it. How much that matters depends on what the percentile is compared with.
20000 bins against 2,000,000, on real 16-bit crops:

| read from the percentile | what moved |
|---|---|
| a median absolute deviation of a few counts | the deviation by a median of 0.24%, up to 2%, and the mask by a median of 0.13% of its pixels, up to 2.2% |
| a spread of thousands of counts, P99.7 less P1 | the spread by at most 0.0065% |

### An RGB histogram is a gray histogram, and its scale is a preference

**SILENT.** [TESTED] `counts[v]` on 24-bit is the number of pixels
whose gray value is `v`, exact to the pixel. It says nothing about any channel.

- **A fully clipped single channel is invisible to `counts[255]`.** 400 pixels of
  pure red `(255,0,0)` landed in bin 85 and `counts[255]` was `0`, so "are there
  pixels at the top of the range" answers no on an image with a blown-out red
  channel.
- **Which bin depends on Edit > Options > Conversions.** Unweighted gives
  `(r+g+b)/3` and puts pure red at 85; *Weighted RGB conversions* gives
  `0.299r + 0.587g + 0.114b` and puts it at 76. It is a persistent preference, so
  an RGB histogram result is not reproducible without recording it, as with the
  import settings (*Opening, converting and window identity*).
  `call("ij.process.ColorProcessor.getWeightingFactors")` does not read it back:
  it returns the `double[]` stringified, `[D@5981f4a6`. Find it from where a
  known color lands.

### The five-argument `getHistogram` aborts at 8-bit and on RGB

**ABORT.** `getHistogram(vals, counts, nBins, histMin, histMax)` works at 16- and
32-bit. At 8-bit it aborts with
`16 or 32-bit image required to set histMin and histMax`, and on 24-bit RGB with
the identical message [TESTED].

Two bins over `[max-1, max]` put every pixel holding exactly `max` in
`counts[1]`: the best way to count pixels at one value, on 16/32-bit only. At
8-bit the plain 256-bin form is value-indexed, so `counts[max]` is correct there
anyway: the fix is a depth branch, not a different algorithm.

### The sixth argument of `getStatistics` is not value-indexed at 16-bit; `getRawStatistics`' is

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20; read from the
1.54p `Functions.getStatistics`] At 16-bit
`getStatistics(n, mean, min, max, std, hist)` returns 256 bins spread over
`[min, max+1]`, as `getHistogram` does with 256. `getRawStatistics` returns the
value-indexed histogram cut at the maximum: `max + 1` long, `hist[v]` the count
at `v` counted from 0, and `hist[v]` past `max` out of bounds
(`Index (255) out of 0-200 range` on an image whose maximum is 200), so a loop
to 255 over it aborts. At 8-bit both are value-indexed, 256 long.

```
getStatistics(n, mean, min, max, std, hist);
if (max < hist.length) count = hist[max];   // SILENT at 16-bit: false once max >= 256; under 256 it reads the wrong bin
```

On values 50..200, `hist[200]` held the 7 pixels at 168, and the 3 at 200 sat
in bin 254. It works at 8-bit and fails at 16-bit, which is why it survives
testing. **The guard reads as defensive and is the failure**: it turns an
out-of-bounds crash into a count that keeps its initial value, or one taken
from the wrong bin, that looks like a clean result. Take a count at a value
from `getRawStatistics`, or from `getHistogram(v, c, 65536)`.

### Bin a label image with the plain value-indexed form

**SILENT.** [TESTED; the explicit ranges, rulebook tests, Fiji 2.18 / 1.54p,
2026-10-20] At 16-bit an explicit range is binned as the default one is, over
`[histMin, histMax + 1]`. So the obvious `getHistogram(v, c, max + 1, 0, max + 1)`
loses a label: every label lands one bin low, and label 1 merges into the
background's bin 0. Use `getHistogram(v, c, 65536)` on the 16-bit label image
(preferred: no edge arithmetic), or `nBins = max + 1` over `[0, max]`, which
puts label `k` in bin `k`. Take the label from the index there: `vals[k]` is
`k × max / (max + 1)` (*`getHistogram` is value-indexed at 8-bit and at 65536
bins, and scaled at 16-bit with 256*).

### On a 32-bit image, find the highest value below the maximum with `changeValues` on a copy

[TESTED, headless] Saturated pixels, and hot pixels at the detector
limit, all sit on an image's top value, so the brightest part that is not
clipped is the highest value under the maximum. On 8- and 16-bit that is a walk
down a value-indexed histogram from `max - 1`. A 32-bit image has no
value-indexed histogram, and `max - 1` means nothing on non-integer data. This
does it exactly:

```
getRawStatistics(n, mean, min, max);
run("Duplicate...", "title=Scan");
changeValues(max, max, NaN);
getRawStatistics(nRest, meanRest, minRest, belowMax);
close("Scan");
```

- **`changeValues(v, v, NaN)` replaces exactly the pixels equal to `v`**, when
  `v` came from `getRawStatistics` on the same image. It kept apart the two
  closest levels a 16-bit source has after `2*sqrt`, 0.0039 apart at the top of
  the range.
- **Statistics skip NaN.** The count, the minimum and the maximum of the copy are
  those of the remaining pixels.
- **A frame holding one value leaves a count of 0.** Test the count before
  trusting `belowMax`.
- **Nothing puts the NaN back**, which is why it runs on a copy.

### A saved composite carries its LUTs and its display mode

[TESTED] A multi-channel TIFF written by `saveAs("Tiff")` comes back with each
channel's LUT and the display mode it was saved in. Read them back with
`Stack.getDisplayMode(mode)` and `getLut(r, g, b)` per channel: a LUT is
grayscale exactly when `r[i] == g[i] == b[i]` at every entry, and entry 255 names
the color of one that is not.

### A grayscale channel swamps a colored one in composite mode

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] Composite
blends additively, so white over blue is white. Assign Blue to channel 1, leave
channel 2 as Grays, and the cell shows white: the color looks unapplied while
the LUT is present, correct, and in use. This is a presentation choice, and
becomes a fault only when a screen changes what it shows: swapping a
single-channel view for a composite one silently removes a color the operator
chose; swapping the other way silently adds channels they were not judging.
Where a screen answers a question about one channel, show that channel:
`Stack.setDisplayMode("color")` then `Stack.setChannel(c)`.

- **A channel's position in the stack is not its original number** once other
  channels have been dropped. Asking a two-channel composite for channel 3 is
  silent: `Stack.setChannel` past the count clamps rather than throwing [TESTED].
- **`Stack.setDisplayMode` throws on anything that is not a composite**
  [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20]: *Stack required* on a
  single image, *Composite image required* on a stack, even one given two
  channels by `Stack.setDimensions`. `Stack.setChannel` throws on neither; on a
  single image it stays on channel 1. Guard on `is("composite")` before either.
  A one-channel file already shows its only channel, in its own LUT.

### Each channel's display range survives saving, `Subtract` and a crop

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] Three channels given
different ranges with `setMinAndMax`, in composite mode, kept every range and
the mode through `saveAs("Tiff")` and reopen,
`run("Subtract...", "value=50 slice")` on one channel at each frame, a
`Duplicate` of an oval selection, and that crop's own save and reopen, on a
single frame and on three. **`Subtract` does not move the range**, so a channel
with a background subtracted renders darker by that amount against it. In
composite mode the `slice` is what keeps it to one channel: without it the call
reaches every channel and frame (*A command that filters a stack acts on the
current plane unless its option string says `stack`, or the image is a
composite in composite mode*).

### `setMinAndMax` on an RGB image rewrites its pixels

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20; read from the
1.54p `ColorProcessor.setMinAndMax`] `setMinAndMax(50, 200)` turned
`100,150,200` into `85,170,255`, where a 16-bit control held its value: each
channel becomes `(int)(256 × (v − min) / (max − min))`, clamped to 0..255. It
first puts back the processor's snapshot, if it has one, and maps that.

- **With no snapshot** (a new image, a duplicate) it maps the pixels as they
  stand: a second call compounds (`59,204,255`), and neither `resetMinAndMax()`
  nor `setMinAndMax(0, 255)` puts them back.
- **A filter leaves a snapshot for Undo** (not under
  `setOption("DisableUndo", true)`), so after one it maps the pixels from
  before the filter: `setMinAndMax(0, 255)` after `run("Add...", "value=10")`
  undid the Add and a pixel set since, and a second call no longer compounds.
  `Invert`, `Gaussian Blur...` and `Multiply...` were undone the same way.

A display range meant to change nothing measured has to skip RGB.

### `run("Enhance Contrast", "saturated=X")` reads the selection's histogram and sets the whole channel's range

[TESTED, 2026-10-05, headless, synthetic 16-bit] With an oval over a dim region
beside a bright one it chose 400..432; with no selection, 100..20125. The
selection survives the call. Both ends come from inside, so the floor lands
inside the outlined region, not at the background.

### Converting 8-bit to 16-bit does not bake an inverting LUT into the values

[TESTED] Patches at 10 / 100 / 200 converted 8-bit → 16-bit under an inverting
LUT came back 10 / 100 / 200. The LUT flag itself survives the conversion.
`run("RGB Color")` does bake it in, as it does any LUT.
### An inverting LUT flips which side `dark` means: `run("Grays")` before thresholding a mask

**SILENT.** [TESTED] On the same image, `setAutoThreshold("Otsu dark")` chose
11..255 without an inverting LUT and 0..10 with one. Anything that
auto-thresholds an image straight out of `show=Masks` selects the complement of
what its author intended. `run("Grays")` before *thresholding* a mask is
load-bearing; before an 8-bit to 16-bit *conversion* it is unnecessary.

Which commands leave an inverting LUT on their output, with *Black background*
on:

| operation | inverting LUT? | depth |
|---|---|---|
| `Analyze Particles ... show=Masks` | **YES** | 8-bit |
| `Analyze Particles ... show=[Count Masks]` | no | 16-bit |
| `Convert to Mask` | no | 8-bit |
| `Create Mask` | no | 8-bit |

With it off, `Convert to Mask` and `Create Mask` leave one too [TESTED, rulebook
tests, Fiji 2.18 / 1.54p, 2026-12-29].

### `run("Enhance Contrast", "saturated=X")` is not a dependable auto-stretch

**SILENT.** [TESTED, 16-bit, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] It
takes the display range from fixed percentiles, so on any image dominated by
one enormous peak the percentile lands inside that peak and everything above it
compresses to nothing. The image still renders. At 16-bit the percentiles are
exact, on the value-indexed histogram: the top is the value where the count
from the top first exceeds `n × saturated / 200`. On 10000 pixels of background
with ten signal pixels from 2000 to 6500, `saturated=0.35` put the top inside
the background and all ten rendered as 255.

ImageJ's own B&C **Auto** button does not work this way [TESTED, pressed on the
B&C window, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20; read from the 1.54p
`ContrastAdjuster.autoAdjust`, `reset` and `windowActivated`]. On the 256-bin
histogram it treats any bin holding more than 1/10 of the pixels as empty,
walks in from both ends past bins holding no more than `nPixels/5000`, and sets
the range from the first bin that passes at each end, bin `i` taken as
`histMin + i × binSize` (at 16-bit `min + i × (max − min + 1) / 256`, not
`vals[i]`). When one bin passes, the range is the data's min..max; when none
does, Auto does what Reset does, and never retries without the suppression.
Each further press halves the divisor (`nPixels/2500`, `/1250`, ...), on
whatever image is current; it starts again at 5000 after Reset, after a press
that found no bin, and when the B&C window is activated from an image window,
as clicking into it after clicking an image does.

### B&C Auto puts its floor below the background, so an empty frame blows out

**SILENT.** [TESTED, 129 channels over two microscopes] The suppression
step deletes the background peak, and the inward walk from the dark end then
lands in the sparse scatter before where that peak was, so the floor sits under
the background (on a control field, background mode 69, floor 46). The
background is not merely visible but stretched across the display: 99.92% to
100% of every frame measured, 129 of 129, rendered above the floor. On a frame
with signal this is only unflattering; on a frame with none, the noise fills the
grayscale and an empty field renders as structured and bright. No tuning of the
walk fixes it, because the peak it needs to clear is deleted before it starts.

**To clip the background instead of stretching it**, take the floor from where
the background peak ends: find the mode on the value-indexed histogram
(excluding the top value, above), then walk up until the count has fallen to a
small fraction of its peak height and stayed there for a few consecutive values.
The persistence matters: counts in the tail are small and jumpy, and one low bin
by chance ends the walk inside the peak. The fraction is not delicate: anything
from 20% down to 1% of the modal count behaved equivalently on a widefield
camera and on a confocal, whose backgrounds differ in shape. It assumes nothing
about the background's width or shape, so it carries from one instrument to
another.

**The fraction alone fails when the background peak is short** [TESTED]: on a field the signal covers (confluent cells, 16-bit), the modal count
was 385 and the stain put 30 to 40 pixels on every value for tens of thousands
of values, so the count never fell below 5% of the peak and the walk ran to the
71st percentile, blacking out the cytoplasm. **Also stop where the descent off
the peak levels off**, whichever comes first: compare the mean count over a
window as wide as the peak's own bright-side half-width with the same window one
half-width further up, and stop at the first value where it no longer falls. The
scale is the peak's own, so it still assumes no width; a no-signal tail keeps
falling to the fraction, and on 267 channels from two microscopes this stop
changed the floor on no other. It also stops in a dip before a second, dim
population, which then renders as a haze rather than black. **Leave 0 out of the
mode** when zeros are not background (an edge strip from a registration shift),
as with the top value; on a frame whose own background is clipped at 0, this
puts the mode on the peak's tail and raises the floor a little (53 to 131 on one
12-bit field).

**The mode is not the background when cells fill the frame** [TESTED]: on a confluent 8-bit sheet the cells' own peak was the tallest, the empty
background a shorter peak at the dark end, and both stops above walked off the
cells to the 97th-98th percentile, leaving 1.7% to 3% of the frame visible. Look
below the mode as well: with d the mode's dark half-width (down to the first
value under half the modal count), **a value 1.5 d or more below the mode that
still holds half the modal count is a dimmer peak, and the floor is the valley
between them** (the value with the fewest pixels from that peak up to the mode).
One peak has fallen to about a fifth of its height 1.5 d down. **Only where the
modal count is large** (1000 or more): one value's count is a counting sample,
and on pure-noise 16-bit frames with modal counts up to 480 a chance dip and a
chance rise read as two peaks and lit most of the frame. On 686 channels from
several instruments this rule changed the floor on no other; the nearest miss, a
background with two levels, held half the modal count 1.2 d down. The histogram
alone cannot tell an empty background under cells from a second background
level, so two background levels further apart than that take the valley and show
the brighter one.

---

## Thresholding and binary images

### At 16-bit `setAutoThreshold` resets the display range unless told `no-reset`, and then the range moves the cut; at 8-bit it cannot

**SILENT.** [TESTED; the reset, rulebook tests, Fiji 2.18 / 1.54p,
2026-10-20] At 16-bit, `setAutoThreshold("Triangle dark")` sets the display
range to the data's min..max and cuts on the data: after `setMinAndMax(0, 500)`
on data reaching 8296, the cut was the full range's 521, and the range read
0..8296 afterwards. With `no-reset` in the method string the range stays, and
moves the cut: same image, same method, only `Enhance Contrast` between them:

| `saturated=` | display range | `Triangle dark no-reset` cut |
|---|---|---|
| 0.3 | 0 .. 6654 | **104** |
| 30 | 1 .. 16 | **7** |

Both cuts land inside their own display range: a 16-bit auto-threshold with
`no-reset` scales the image to 8-bit through the display range, as
`run("8-bit")` does, runs the method on that 256-level histogram, and maps its
8-bit cut `k` back as `min + k × (max − min) / 255`, rounded; a copy converted
to 8-bit predicted the cut exactly at both ranges [TESTED, rulebook tests, Fiji
2.18 / 1.54p, 2026-10-20; read from the 1.54p `ImageProcessor.setAutoThreshold`
and `scaleAndSetThreshold`]. A new range rebins the histogram, and the method
reads a different distribution. Without `no-reset` the range is first reset to
the data's, so the cut is on 256 levels of min..max, not on every value. At
8-bit it reads the data either way: identical thresholds after
`resetMinAndMax()` and `setMinAndMax(0, 100)`, with `no-reset` or without.

So **with `no-reset`, `run("Enhance Contrast", "saturated=X")` before
`setAutoThreshold` is load-bearing on a 16-bit image and inert on an 8-bit
one.** It writes no pixel values, but the threshold reads the range: the call
only moves the LUT, and deleting it changes the segmentation. **Without
`no-reset`, `setAutoThreshold` throws away any display range the macro set**,
and what the operator sees changes with it. As with `getHistogram`, an 8-bit
test says nothing about 16-bit: **whenever a histogram is involved, establish
the behavior at the depth you actually use.** An inverting LUT is a separate
route to the same kind of surprise (*Bit depth, histograms and intensity
scaling*), and `resetMinAndMax()` does not always set the range to the data
(*`resetMinAndMax()` sets a 16-bit image to the 16-bit range preference, not to
its data*).

### On one value everywhere `setAutoThreshold` returns that value as the cut, and every pixel passes it

**SILENT.** [TESTED, 1.54p, 2026-12-22, Otsu, Triangle, Default, Yen and Li at 3
depths, 4 option strings] A blank channel, a fully saturated one, or the empty
frames that fill out a time series stopped early, its display range fitted to it
(`resetMinAndMax()`, at 16-bit with the *16-bit range* preference on Automatic,
or no `no-reset` in the options):

| Image, all one value | the cut |
|---|---|
| above 0, any depth | that value, every pixel passes |
| 0, 8-bit or 16-bit, with `16-bit` in the options | 0, every pixel passes |
| 0, 8-bit, without it | Otsu: 0, every pixel passes. The others: above 0, none passes |
| 0, 16-bit, without it | `dark` alone: not set (-1). With `no-reset`, as 8-bit |
| 0, 32-bit | not set: -1, or below -1e6 with `no-reset` and `16-bit` |

**With `no-reset`, no `16-bit` option and a display range wider than the image**,
the cut lands a bin above the value instead and no pixel passes: 1,028 on a
16-bit image of 900s shown from 0 to 65,535. A test for a cut below 0 catches
neither. Test the range first:

```
getRawStatistics(n, mean, lo, hi);
setAutoThreshold("Otsu dark no-reset 16-bit");   // a 16-bit image: leave "16-bit" out at other depths
run("Convert to Mask");
if (hi <= lo) run("Set...", "value=0");   // one value everywhere: nothing found
```

### `resetMinAndMax()` sets a 16-bit image to the 16-bit range preference, not to its data

**SILENT.** [TESTED] With Edit › Options › Appearance ›
*16-bit range* at anything but *Automatic*, `resetMinAndMax()` on a 16-bit
image sets that fixed range, and a `no-reset` auto-threshold bins over it. The
preference is the operator's own and is saved between sessions, so the same
image is cut differently on another machine.

```
resetMinAndMax();                         // SILENT: the preference's range
setAutoThreshold("Otsu dark no-reset");

run("Select None");                       // works: the data's own range, whatever the preference
getRawStatistics(n, mean, lo, hi);
setMinAndMax(lo, hi);
setAutoThreshold("Otsu dark no-reset");
```

| *16-bit range* | `resetMinAndMax()` sets | Otsu cut | Triangle cut | pinned from `getRawStatistics`, Otsu |
|---|---|---|---|---|
| Automatic | 269..20000, the data | 888 | 888 | 888 |
| 12-bit | 0..4095 | 803 | 723 | 888 |
| 16-bit | 0..65535 | 1028 | 1285 | 888 |

`getRawStatistics` reads a selection's pixels only, hence `Select None` first;
put the selection back after pinning when the threshold should read its
histogram.

### `setAutoThreshold` at 16-bit takes 256 bins unless told `16-bit`, so one bright pixel can take the cut

**SILENT.** [TESTED] Bins span the whole range, so one pixel at the
top of it can put everything else in the first bins. Background 100, a quarter of
the field at 200, after `resetMinAndMax()`:

| | one pixel at 65535 | no such pixel |
|---|---|---|
| `setAutoThreshold("Otsu dark no-reset")` | cut **65535**: the object is not selected | cut 199 |
| `setAutoThreshold("Otsu dark no-reset 16-bit")` | cut 200 | |

The 16-bit form reads a value-indexed histogram. Without it a dim object beside
one saturated pixel can vanish, with a threshold that looks like any other.

**`16-bit` rescues that scene only while it has no noise** [TESTED, rulebook
tests, Fiji 2.18 / 1.54p, 2026-11-21]. With `Add Specified Noise...` at sd 1 to
20 (three seeds each), `Otsu dark no-reset 16-bit` beside the pixel at 65535
cut at 204 to 292 and kept 0 to 0.1% of the object. Without the pixel it cut at
104 to 149 and kept 99.3 to 100%. So on a dim field neither form survives one
pixel at the top of the range. Take the ceiling value out before the cut, or
check the cut against the data.

On real images neither form is safe: the next entry gives, for 177 channels of
16-bit crops, how far one pixel at 65535 moved each method's mask. With no such
pixel the two forms still differ: over 885 channels the 256-bin Otsu cut sat
higher in 857 [TESTED].

### `16-bit` suits Otsu, changes what other methods return, and is not inert at 8-bit or 32-bit

**SILENT.** [TESTED] None of these fails or warns. **Add it only for a
method you have measured, and only behind `bitDepth() == 16`.**

**At other depths it moves the cut.** At 8-bit every one of the 17 methods cut one
gray level lower (Otsu 130 to 129). At 32-bit every one cut one bin lower and kept
256 bins (Otsu 132.94 to 121.38 over a range of 2950).

**With `dark`, its lower bound is the dim side's own top level, so that level
passes** [TESTED, rulebook tests, 1.54p, 2026-12-29]. On equal parts of 100, 110,
200 and 210, Otsu gave 110 with `16-bit`, at 8 and at 16 bits, and the 110s
passed. The plain form at 8-bit gave 111.

**At 16-bit it does more than refine.** A method that reads the histogram's
shape or its bin numbers returns something else. Each method on 177 channels of
real 16-bit crops, no blur, the plain form's range pinned to the data, each move
a share of the plain form's mask:

| method | median move from the plain form | channels moved over 50% | median move from one pixel at 65535: plain, then `16-bit` (channels measured, where not all 177) |
|---|---|---|---|
| Otsu | 0.9% | 2 | 5.2%, 0.09% |
| IsoData | 0.8% | 2 | 7.5%, 0.08% |
| IJ_IsoData | 0.7% | 8 | 16.9%, 0 |
| Default | 1.0% | 5 | 15.6%, 0 |
| Mean | 1.8% | 1 | 14.8%, 0 |
| Li | 2.1% | 5 | 15.3%, 0 |
| Huang | 2.1% | 5 | 31.9%, 9.1% (13 channels) |
| Yen | 2.3% | 30 | 10.7%, 0 |
| MaxEntropy | 3.0% | 29 | 8.3%, 0 |
| RenyiEntropy | 3.4% | 25 | 5.2%, 0 (97 channels) |
| Percentile | 8.7% | 30 | 42.1%, 0 |
| Triangle | 17% | 25 | 88.4%, 48.5% |
| MinError | 22% | 30 | 52.3%, 0 |
| Shanbhag | 361% | 137 | 423%, 0.5% (33 channels) |
| Intermodes | 691% | 117 | 100%, 0, but over 50% in 66 channels |
| Moments | 720% | 151 | 61.9%, 0 |
| Minimum | 1034% | 119 | 100%, 0, but over 50% in 66 channels |

Which form is right is not measured here: the table says how far apart they are.
Triangle draws its line from the peak to the top of the range, so it stays tied to
the brightest pixel in both forms. Moments reads moments of the bin numbers, so a
value-indexed histogram brings the camera offset into them.

**It takes out the bins, not the method's own criterion.** With the pixel among
those read, Otsu can still isolate it by its between-class variance: over half the
mask moved in 25 of the 177 channels with `16-bit` and 26 without, 12 and 10 after
a 1.5 px Gaussian blur. Only a selection that leaves the pixel out escapes it.

**What else it does at 16-bit:**

| | plain form | `16-bit` |
|---|---|---|
| the display range | moves the cut (133, 93, 257 at the data's range, 0..100, 0..65535) | is not read (129, 129, 129) |
| a pixel at 60000 outside the selection, range pinned to the whole image | stretches the bins (287) | is not read (129, as on the selection's pixels alone) |
| upper bound from `getThreshold` | 65535 | 65535, but **255 when every pixel it read is under 256**, so pixels brighter than that outside a selection fall out of `setThreshold(lo, top)` |
| time on a crop of 0.4 to 2.4 million pixels | about 1 ms | 150 ms or under, but up to 3.6 s for Huang and 1.9 s for MaxEntropy, RenyiEntropy and Shanbhag, and about 12 s for Huang with a pixel at 65535 among those read |

**The `stack` form reads no display range in either form** (133 at the data's
range and at 0..100; `16-bit` 129 at both). Its upper bound is the data's maximum
without `16-bit` and 65535 with it. Over 10 real stacks most methods moved by a
median of 3% of the cut or less, but Triangle 27%, Moments 42%, Shanbhag 91%.

**On a smoothed image the bins hardly matter**: on 177 channels taken to 2 ×
their square root and blurred 2 px, 65536 bins against 256 moved an Otsu mask by
a median of 0.03%.

### `setAutoThreshold` is scoped by a selection, image-wide across slices, and `dark` selects the bright side

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] The cut is computed from
the selection's pixels alone: the same as on a crop of the selection. A
threshold is image-wide, not per-slice: set on slice 1, it is what slice 2
reads, and `Convert to Mask` on the stack without `calculate` applies it to
every slice. `Otsu` gave 0..199, `Otsu dark` 200..255, on an image of 100s and
200s; on an image holding exactly two values every method cuts just below the
upper one [read from the 1.54p `AutoThresholder.bilevel`].

### A misspelled `setAutoThreshold` method neither aborts nor falls back

**SILENT.** [TESTED] `setAutoThreshold("Triangel dark")` prints
`Invalid method ("Triangel")` to the Log and leaves the threshold unset at
-1..-1, and `Convert to Mask` in that state auto-thresholds, exactly as if no
threshold had been set. A typo becomes an unnamed auto-threshold two steps
later. Check the Log after editing any threshold string.

### `Convert to Mask` uses a threshold already set, and auto-thresholds when none is

[TESTED] On a four-level image (background 40, patches of 60 / 120 / 200), cuts
at 50, 100 and 150 gave 7200, 5200 and 3600 px of foreground, each matching its
construction, where a re-auto-threshold would have given one number three times.
So `setThreshold` → `Convert to Mask` is a real control. With no threshold set,
`Convert to Mask` runs an auto-threshold, not a fixed cut at 128.

### At 8-bit, a fractional lower threshold rounds up

[TESTED, 18 cases, GUI and headless] `setThreshold(64.75, 255)` then
`Convert to Mask` keeps pixels of 65 and above: the comparison is `v >= lower` on
the real number, not on a truncated one. A histogram prediction of a mask counts
from `ceil(lower)`. `setThreshold` stores the value unrounded, while the
threshold color model the window draws from marks from `(int) lower`: after
`setThreshold(64.75, 255)` entry 64 is red, so what the image shows and what
the mask gets differ by one gray level [TESTED, rulebook tests, Fiji 2.18 / 1.54p,
2026-10-20; read from the 1.54p `ImageProcessor.setThreshold`].

### At 16-bit `setThreshold` rounds its bounds to whole numbers; at 32-bit `Convert to Mask` compares floats

**SILENT.** [TESTED, headless, fixtures; read from the 1.54p
`Thresholder.applyShortOrFloatThreshold`; the 16-bit rounding, rulebook tests,
Fiji 2.18 / 1.54p, 2026-10-20]

- **At 32-bit** a pixel is kept when
  `getf(i) >= (float) lower && getf(i) <= (float) upper`. `setThreshold` stores
  the double unchanged, and the cast happens at the comparison, so
  `setThreshold(100.0000001, 1e30)` keeps pixels of exactly 100: the float
  nearest 100.0000001 is 100. Anything that predicts the mask in double
  arithmetic (a script, a plugin) must cast the cut to float first.
- **At 16-bit `setThreshold` rounds both bounds to the nearest whole number**,
  half up, and `getThreshold` reads them back rounded: a lower bound of 100.4
  keeps 100, one of 100.5 keeps from 101, and an upper bound of 100.6 keeps 101.
  At 8-bit the bound is not rounded (previous entry).

### One histogram predicts every threshold on a 32-bit image, except at a pixel on the cut

**SILENT, at a pixel on the cut.** [TESTED, 12 cases on 3 real
cells; the pixel on the cut, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20]
`getHistogram(v, c, nBins, lo, hi)` under a selection, with the bin width chosen
so every cut you will ask about falls on a bin edge (5120 bins over -256..256
puts one every 0.1), gives the pixel count of `setThreshold(cut, 1e30)` +
`Convert to Mask` within that selection to the pixel, provided no pixel holds a
cut's own value: sum the bins from the cut's bin up. A pixel that does is binned
in double and thresholded in float (previous entry), and the two can disagree:
one holding the float nearest 0.7, 0.69999999, falls in the bin below 0.7 and is
still kept by `setThreshold(0.7, 1e30)`. Of 51 cuts 0.1 apart, 20 were
mispredicted with pixels sitting on them, and none with every pixel 0.025 off
them. So a threshold's pixel count can be had without making its mask.

### A threshold multiplier acts only where the histogram has content between the old cut and the new

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] A multiplied
cut differs from the unmultiplied one by exactly the pixels between the two, so
it changes nothing when that interval is empty: on a background of 20 with
400 px at 60 and 900 at 120, `Otsu dark` cut at 61, and 1.5 × 61 = 91.5 kept the
same 900 px. A level added to fill the interval also changes the histogram the
auto-threshold reads, so the cut itself can move: 400 px at 65 took it to 66,
just above them, and 1500 at 75 to 21, while 400 at 75 left it at 61, and only
then did ×1.5 drop them. A test of a multiplier that adds a level must read the
cut again. On real data a threshold multiplier can be inert across a wide range
of settings without being broken.

### Binary polarity comes from Binary Options persisted from earlier sessions, unless set

**SILENT.** [TESTED, launcher sessions, rulebook tests, Fiji 2.18 / 1.54p,
2026-10-20; read from the 1.54p `Prefs.loadOptions`] `BlackBackground` is saved
in `IJ_Prefs.txt` with the other preferences when ImageJ quits, whether the
Binary Options command or a macro's `setOption` set it, and the next session
starts with it; with no preferences file it starts on. A mask's polarity
follows it: on, white objects on black; off, an inverting LUT, the pixels still
255 on 0. Set it explicitly:

```
setOption("BlackBackground", true);
run("Options...", "iterations=1 count=1 black");
```

### `Despeckle` on a mask is a 3×3 majority filter; `Smooth` then `Convert to Mask` is one only at a cut of 128

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] `Despeckle` on a 0/255 mask
keeps a pixel exactly when 5 or more of its 3×3 neighborhood are lit (at the
border, the edge pixels repeated outward). `Smooth` then `setThreshold(128,
255)` and `Convert to Mask` does the same. `Convert to Mask` with no threshold
set picks its own cut on the smoothed values instead: on random masks 15, 30 and
50% lit it kept pixels with at least 2, 3 and 4 of 9 lit, and on one 70% lit it
kept the dark side. Either majority fills single-pixel gaps and welds objects a
pixel apart into one: destructive anywhere object separation matters.

### `imageCalculator` is exact set algebra on 0/255 masks

[TESTED] On two 10000 px rectangles overlapping in 2500 px: `AND` → 2500,
`OR` → 17500, `Subtract` → 7500, `XOR` → 15000.

- **Every result held only 0 and 255**, no intermediate values.
- **`Subtract` clamps at 0 rather than wrapping**, so `0 - 255` does not light
  up the complement. On a mask the output cannot hold a negative; the clamp
  belongs to the output type, not to `Subtract` (the next entry but one).
- **`Subtract`'s operand order matters**, and for every operation, without
  `create`, the first operand is overwritten and no window opens. With `create`
  both sources are untouched.
- **An inverting LUT does not change the arithmetic**: a LUT is display state.
- **Addressing operands by TITLE hits the named windows**, not whatever has
  focus.

Address images by **ID**, not title: generated titles collide.

### `imageCalculator` on images of different sizes does not abort

**SILENT.** [TESTED] Only the overlap is computed: a 200×200 ANDed with a
100×100 kept its own values outside the smaller image. Assert dimensions
yourself.

### `imageCalculator("Subtract create", ...)` clamps in the first operand's type; write `32-bit` for a signed difference

**SILENT.** [TESTED] The result takes the **first operand's** type
[TESTED: read back as 16-bit], so an unsigned operand pair produces an unsigned
difference, and every pixel that went down lands on 0. On two 16-bit frames,
background 1000, patch dropped to 200:

| call | over the patch | patch extreme |
|---|---|---|
| `Subtract create 32-bit`, `Post`−`Pre` | **−800** | min −800: nothing clipped |
| `Subtract create`, `Post`−`Pre` (stays 16-bit) | **0** | max 0: everything clipped |
| `Subtract create`, `Pre`−`Post` | 800 | — |

The image saves, displays and thresholds perfectly, and finds nothing. The other
operand order works, which is what makes it silent: the same code is correct on
one pair and empty on its mirror, so a routine tested on a rise passes and fails
on a drop.

- **`Difference` is symmetric and needs no flag** [TESTED: 800 in both operand
  orders, 0 where nothing changed]. Prefer it wherever the direction of change is
  not known in advance. Where the sign is wanted as well as the magnitude,
  `Subtract create 32-bit` gives both in one image, but the `32-bit` must be
  written, not assumed.
- **`Max − Min` over a series needs no flag**: it cannot go below 0, so the
  clamp never fires.

### A local (adaptive) threshold is a Gaussian-blurred 32-bit copy subtracted, at OpenCV's sigma

[TESTED, scored against the `adaptiveThr` plugin on a real image] A Gaussian
blur is a weighted local mean, so subtracting a blurred copy and thresholding the
difference is exactly what an adaptive threshold does:

```
sigma = 0.3 * ((block - 1) * 0.5 - 1) + 0.8    // OpenCV's conversion
localMean = 32-bit copy, Gaussian Blur at sigma
diff      = 32-bit image  -  localMean
mask      = setThreshold(offset, 1e30) on diff  ->  Convert to Mask
```

- **SILENT: 32-bit before the subtract.** The difference is signed and
  `Subtract` on 8-bit clamps at 0, so every pixel below its local mean collapses
  onto a floor that is not there.
- **SILENT: the sigma is not a free choice.** `adaptiveThr [Weighted mean]`
  implements OpenCV's `ADAPTIVE_THRESH_GAUSSIAN_C`, which derives sigma from the
  block size by the formula above. Scored against the plugin at block 20:

  | sigma | Dice | recovered | spurious |
  |---|---|---|---|
  | **3.35, the formula** | **0.9933** | 0.9963 | 0.0099 |
  | 5.00, block/4 | 0.9261 | 0.9087 | 0.0537 |
  | 10.0, block/2 | 0.8075 | 0.8727 | **0.2887** |

  A blur too wide stops being local: it smooths across the objects themselves,
  so the subtraction leaves large-scale structure behind and the mask fattens.
  The failure is false foreground, 29% of the plugin's own area at block/2, and
  not an error.
- **The offset sign is inverted from the plugin's.** `adaptiveThr`'s `then=-10`
  equals `diff >= +10` here: negate the plugin's value.

Other routes, same image, best over a swept offset:

| route | best Dice |
|---|---|
| Gaussian local mean at OpenCV sigma | **0.993** |
| disc `Mean` filter, radius ≈ block/3 | 0.972 |
| `Auto Local Threshold [Mean]` (bundled with Fiji) | 0.925 |

### Niblack, Sauvola and Phansalkar are the wrong family for fluorescence

**SILENT.** [TESTED, scored against the `adaptiveThr` plugin on one real
fluorescence image] Best Dice 0.095, 0.016 and 0.654, marking 16×, 124× and
1.05× the plugin's foreground respectively. Each cuts from the local mean and
SD, and assumes every window contains both classes: true for dark text on paper,
false wherever background dominates the field. In an empty window the SD is only
noise, so Niblack's cut, `mean + k·SD`, falls inside that noise and passes a
large share of it. Sauvola's, `mean × (1 + k × (SD/r − 1))`, falls well below
the mean and passes everything: it marked essentially the whole frame.

### `Gaussian Blur` under sigma 0.7 px does not deliver its sigma

**SILENT.** [TESTED, 1.54p under `ij.ImageJ -batch`,
2026-10-12] An impulse of 1000 in a 64 x 64 32-bit image, blurred, and the
spread of the result about the center measured on one axis:

| sigma asked, px | sigma delivered, px |
|---|---|
| 0.20 | 0.003 (nothing moved) |
| 0.30 | 0.088 |
| 0.35 | 0.181 |
| 0.40 | 0.284 |
| 0.50 | 0.464 |
| 0.60 | 0.593 |
| 0.70, 0.80, 1.0, 1.5, 2.0 | within 0.2% |

The total is kept at every sigma, so nothing errors and nothing looks wrong.
The kernel is the Gaussian sampled at whole pixels, `exp(-x²/2σ²)`, normalized,
with nothing integrated over the pixel; once its weights at ±1 px are small its
variance falls short of σ². At 0.35 they are 0.017, 1 and 0.017, a variance of
0.033, which is what was measured [TESTED, rulebook tests, Fiji 2.18 / 1.54p,
2026-10-20; read from the 1.54p `GaussianBlur.makeGaussianKernel`].

**A scale ladder or difference of Gaussians that starts under 0.7 px measures
the kernel.** One built from 0.35 px up read every synthetic spot narrower than
0.9 px as 0.5 px, whatever its width [TESTED]. Started at
0.7 px and sized from the ratio of two neighboring responses instead, the same
spots read within 2% from 1 px up. A sigma set in microns (a pre-threshold blur,
a local mean) is weaker than its number says wherever the pixel size puts it
under 0.7 px, and does nothing under about 0.25 px.

### `run("Mean...", "radius=0")` is a 5-pixel cross, not the identity; so are `Median`, `Minimum`, `Maximum` and `Variance`

**SILENT.** [TESTED, a 24 × 24 random 32-bit image; the kernel
read from `RankFilters.makeLineRadii`, which takes every pixel within
`(int)(radius²) + 1` of the center] At radius 0 each of the five filters takes
the pixel and its four edge neighbors, edge pixels repeated outward, and every
pixel of the result equalled that cross for all five: `run("Mean...")` its
mean, `run("Median...")` its median, `run("Minimum...")` and
`run("Maximum...")` its least and greatest, `run("Variance...")` its variance
over 5. Mean left 1 pixel of 576 unchanged, Variance none. Any radius under 1
is the same cross; radius 1 is the 3 × 3 square. A setting that reaches 0 to
mean "off" has to skip the call:

```
run("Mean...", "radius=" + r);              // SILENT at r = 0: a 5-pixel mean
if (r > 0) run("Mean...", "radius=" + r);   // off at 0
```

### `Distance Map` counts the outside of the frame as foreground

**SILENT.** [TESTED; every call of `EDM.makeFloatEDM` in the
class files passes `edgesAreBackground` false] An object touching the frame is
measured as though it ran on past it: a 10 px strip along the left edge reads
10 at its edge pixel, not 1. Binary Options' *Pad edges when eroding* changes
nothing. No stock command measures to the frame; pad a copy of the mask
(background 0) with one pixel of background, and crop back:

```
run("Options...", "iterations=1 count=1 black edm=32-bit");   // the map comes as a new image
w = getWidth(); h = getHeight();
run("Duplicate...", "title=padded");                          // the mask itself stays as it was
run("Canvas Size...", "width=" + (w + 2) + " height=" + (h + 2) + " position=Center zero");
run("Distance Map");
selectImage("EDM of padded");
makeRectangle(1, 1, w, h);
run("Crop");                                                  // the strip's edge pixel now reads 1
```

**The new image's title is `EDM of ` and a shortened form of the source's**
(`ImagePlus.getShortTitle`) [TESTED, rulebook tests, Fiji 2.18 / 1.54p,
2026-12-29]. With a file extension, the extension and every space are taken
out: `cell pairs.tif` gave `EDM of cellpairs`. Without one, it is cut at its
first space: `cell pairs` gave `EDM of cell`. So `selectImage("EDM of " + t)`
finds it only for a title with neither.

### `Distance Map` is exact to 13 px from the background; past that a few pixels come out long

**SILENT.** [TESTED, 32-bit output against a brute-force
Euclidean distance on three made masks] Every pixel under 13 px from the
background was exact, about 58,700 of them. From 13.000 px on (5² + 12²), 0.2
to 0.5% of the pixels came out above the exact distance, by up to 0.047 px, and
none below: 160 of 32,700 on large discs and rectangles, 87 of 38,600 on
overlapping discs. A field of isolated background pixels was exact everywhere,
to 65 px. A distance used as a size (a radius from the map's maximum) is exact
for objects up to 26 px across, and within 0.05 px beyond.

### `Find Maxima` treats a 32-bit image titled `EDM of …` as a distance map

**SILENT.** [TESTED; the test read from `MaximumFinder`: 32-bit,
and the title starting `EDM of ` with its space, as cased] Distance Map's own
32-bit output is so titled. The same pixels under another title give other
maxima:

| the same 32-bit pixels | titled `EDM of …` | titled otherwise |
|---|---|---|
| a Distance Map of overlapping discs, prominence 0.1 | 8 maxima | 9 |
| the same, prominence 0.5 | 8, one a pixel to the left | 8 |
| a blurred noise field, prominence 0.1 / 0.5 | 106 / 54 | 50 / 19 |

`EDM ofpairs` and `edm of pairs` are not treated. So a copy of a distance map
renamed, or any other image named `EDM of …`, changes what
`run("Find Maxima...", "prominence=0.5 output=[Point Selection]")` finds:
keep the title on a distance map whose maxima are wanted as a distance map's,
and give anything else a title that does not start `EDM of `.

---

## Counting and the Results table

### Where `Analyze Particles` puts its rows depends on whether a Results window is open

**SILENT.** [TESTED, GUI, batch mode, 2026-09-27; read from the
1.54p class files (`ParticleAnalyzer.analyze`)]

| the call | a Results window | rows go to |
|---|---|---|
| with `display` | either | the system table, shown |
| without `display` | **open** | a private table, thrown away; `nResults` stays stale |
| without `display` | **none** | **the system table, unshown**; `nResults` counts them |

No window is the ordinary state of a batch-mode pass, so there every
`show=Masks` size gate adds its particles to the system table, and they stay
until something clears it: five blocks through `show=Masks` without `display`
left `nResults` at 5. `nResults` reads the system table
(`Analyzer.getResultsTable().getCounter()`, from the class files). `clear`
empties the system table before the call, and closes an open Results window if
there is one. The count this corrupts is the next Count Masks maximum
(*A Count Masks label is a Results-table row number*).

- **`display` opens the Results window inside batch mode** [TESTED, same run].
  After one `display` call the macro has a window until something closes it,
  and every later call without `display` gets a private table.
- **`run("Clear Results")` does not close it** [TESTED;
  `Analyzer.resetCounter` empties the table and the window's text and nothing
  more], so it does not return a macro to the no-window routing. `clear` in the
  option string, without `display`, does.

### `display` raises the Results window

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] A macro using the table
as scratch, counting components by `clear display` and reading `nResults`, puts
a window on screen it never wanted, inside batch mode and out.
`close("Results")` after the count discards the table, which is safe only once
the number has been read into a variable.

### Count Masks always emits a 16-bit label image

[TESTED] Whatever the source depth and however few objects, so `run("16-bit")`
on one is a no-op.

**SILENT past 65535 objects** [TESTED, batch mode]: 90,000
one-pixel objects gave labels up to 65535 with no error, label 65535 holding the
last 24,466 of them.

### A Count Masks label is a Results-table row number

**SILENT.** [TESTED, GUI, batch mode, 2026-09-27, and under
`ij.ImageJ -batch`, 2026-10-12; the mechanism read from the 1.54p
class files]

Each particle is drawn with the size of the table it was just recorded in, so
the maximum equals the object count only when that table started empty. With a
Results window open and no `display`, Count Masks records into a private table
that starts at 0, and the maximum is the count [TESTED, eleven cases, exact].
**With no Results window, or with `display`, the labels continue from the rows
already in the system table**: each maximum is the running total, and the masks
are right to the pixel. On five blocks:

| before the Count Masks call | maximum |
|---|---|
| no window, a `show=Masks` call without `display` | **10** |
| the same, Count Masks with `clear` | 5 |
| the same, after `run("Clear Results")` | 5 |
| a Results window open (a `clear display` call first) | 5, and `nResults` unmoved |

**Clear the table immediately before any Count Masks whose maximum is read**,
with `run("Clear Results")` or `clear` in its own option string, or count
another way. A label image used only through its labels (a loop from 1 to the
maximum that skips empty labels, a label histogram) stays right, and pays for
the empty labels. Headless there is never a Results window, so the running total
applies there too. The `ParticleAnalyzer` class called from script records into
whatever table the caller hands it, so a test that builds a fresh one cannot see
this.

### Label connected components with an 8-connected `floodFill`

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, headless, under `-batch`
and with an ImageJ instance] On a 16-bit copy of the mask, foreground a value no
label reaches (65535), scan rows top to bottom, each left to right, for an
unclaimed foreground pixel. At each, `setColor(n); floodFill(x, y,
"8-connected");` and go on. The result is `show=[Count Masks]` pixel for pixel,
labels included when the Results table is empty (*A Count Masks label is a
Results-table row number*): the analyzer numbers particles in the same scan
order and fills each 8-connected, leaving holes 0 and numbering a particle
inside a hole on its own. `floodFill(x, y)` alone is 4-connected and splits two
pixels that meet at a corner. One `getHistogram(values, counts, 65536)` of the
result gives every component's area. It needs no `Analyze Particles`, which
failed silently headless on Fiji 2.16 (*`Analyze Particles` runs headless on the
Fiji 2.18 launcher*). It is a macro loop, so slow on a mask of many objects; a
compiled labeler (*Performance*) runs headless at Java speed and matched the
command pixel for pixel. A headless stand-in built from the `ParticleAnalyzer`
class matches the command at 8-connected only (*`Analyze Particles` with `four`
also includes holes; the `ParticleAnalyzer` class does not*).

### `Analyze Particles` with `four` also includes holes; the `ParticleAnalyzer` class does not

**SILENT.** [TESTED, read from the 1.54p bytecode, then the command
against a reimplementation in the GUI]

In the command's dialog code (`ParticleAnalyzer.showDialog`), `four` sets
4-connected tracing **and ORs `INCLUDE_HOLES` into the options**. Nothing in the
option string says so. A `four` particle is therefore everything inside its
4-connected outer outline: holes filled, any speck inside absorbed, its size
that filled area, and `show=Masks` draws it filled. Without `four` (8-connected)
the particle is the component itself, holes excluded and an inner speck its own
particle.

**The class does not do the same.** `new ParticleAnalyzer(SHOW_MASKS +
FOUR_CONNECTED, ...)` ORs `INCLUDE_HOLES` into a local variable after the
options field is stored, so it never applies. The class then traces the
4-connected outline, flood-fills 8-connected from the start pixel, unbounded, on
a second copy, and counts only the flooded pixels inside the outline's box: a
third rule, neither the command's nor a 4-connected component. On large
connected regions it is quadratic: over 10 minutes on a 5 Mpx speckle mask.

**A headless stand-in for a `four` command must pass `FOUR_CONNECTED +
INCLUDE_HOLES`.** At 8-connected the class and the command agree [TESTED].

### `Analyze Particles ... add` keeps a particle's holes inside its selection

**SILENT.** [TESTED, 2026-11-01, ij 1.54p under `-batch`, a synthetic 8-bit
mask] Without *Include holes*, the particle a size filter judges excludes its
holes, but the selection `add` puts in the manager does not. Each one is the
traced outer outline (`selectionType()` 4): a 60 x 60 square with a 6 x 6 hole
gave `Area` 3600 against 3564 particle pixels, and `Roi.contains` was true at
the hole. A particle lying inside another's hole is a selection of its own,
inside the ring's selection, so the two overlap. So anything measured inside
such a selection counts its holes' pixels, and a mask's holes show only where
the mask itself is read. The `composite` keyword was not tried.

### What `saveAs("Results")` writes

[TESTED]

- **A leading unnamed row-number column**, then the real ones:
  ` ,Label,Area,Mean`. `read.csv` names it `X`.
- **`setResult("Label", row, s)` creates the Label column with or without
  `display`** in `Set Measurements`. `setResult` is what makes the column exist.
- **Rows built entirely by `setResult`, with `run("Measure")` never called, save
  correctly.** A macro that computes every column itself needs no dummy Measure.
- **`NaN` is written as the text `NaN`**, which `read.csv` reads as `NaN`
  (`is.na()` is TRUE of it).
- **A single column may hold both numbers and strings**: `111`, `"NA"`, `333`
  all survived. Forcing a column to one type is a precaution, not a requirement.
- **CRLF on Windows** [TESTED, Fiji 2.18 on Java 21, headless and in
  every GUI-written results file]. Read a saved table back with
  `File.openAsString`, which gives the lines without their carriage returns.
- **`saveAs("Results")` does not rename the Results window or detach the
  table.**
- **Text in a column other than the Label is quoted when it holds a comma**
  [TESTED]: `Ctrl, DMSO` is saved as `"Ctrl, DMSO"`, which a CSV
  reader reads back whole. A quote inside it is **not** doubled (`"say "hi",
  ok"`), so such a field does not read back. A line break in a text value is
  written as a backslash and an `n`, so a row is always one line.
- **Non-ASCII text is written as UTF-8** on Java 18 and later, whose default
  charset is UTF-8 [TESTED, `µ` as `c2 b5`];
  `File.openAsString` and `File.saveString` read and write it the same way.
- **`Table.deleteColumn("Label")` does not remove the Label** from the Results
  table [TESTED]: headless, the column is still saved, with no error;
  under `ij.ImageJ -batch` the run stopped there. To write a file without the
  Label, edit the saved text. Nor can a column be put in front of the others:
  one made by `setResult` lands after every column already there.
- **A value below `10^-decimal` is written in E notation, never as 0**
  [TESTED]: at `decimal=3`, 0.0004 is `4.000E-4` and 0.0009 is
  `9.000E-4`, while 0.001 is `0.001` and 0.0123456 is `0.012`. Above the
  switch, `decimal=` is the precision.
- **A comma in a label is written as a semicolon** [TESTED]:
  `Ctrl, DMSO` is saved as `Ctrl; DMSO`. Anything that matches the saved label
  against the name it came from compares with `,` turned into `;`.
- **An emptied table writes no file headless or under `-batch`, and with an
  ImageJ instance writes its heading line alone, over any file already
  there** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-12-04, headless, under
  the launcher's `-batch`, and under `-macro` with the ImageJ window hidden and
  shown]. While a Results window is open, `saveAs("Results")` saves that
  window's text: after every row is deleted, or after `Clear Results` once the
  window was shown, that is ` ,Label,Area`, and it **replaces the file at the
  path, with no error**. `updateResults` and `Table.deleteRows` open the
  window, in batch mode too. With no window (headless, under `-batch`, or after
  `Clear Results` of a table never shown) nothing is written, and a file
  already there is left as it was. So a run that measured nothing leaves no
  file, an older one or a heading-only one, by how it was run: test `nResults`
  before saving.

```
saveAs("Results", path);                       // SILENT when nothing was measured
if (nResults > 0) saveAs("Results", path);     // right: decide the empty case yourself
```

### A column first written on a late row reads `0` on every earlier row

**SILENT.** [TESTED] Earlier rows are backfilled with `0`, not blank, and in R
those read as the number zero, not `NA`. So a conditionally written column
reports 0 for every row that skipped it, which is a legal value and reads as
biology. Write every column on every row.

### `Analyze Particles ... clear display` wipes rows built by `setResult`

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20; the mechanism
read from the 1.54p class files] One hand-written row plus three particles gives
three rows. `clear` is not the cause: a measurement recorded in a Results table
that has had no measurement since it was last cleared, or since ImageJ started,
first empties it, `setResult` rows and all (`Analyzer.saveResults` resets a
table whose standard headings are unset; a clear unsets them, and neither
`setResult` nor `Set Measurements` sets them). That is `run("Measure")`, and
every Analyze Particles call whose rows go to that table: with `display` or
`clear`, or with no Results window open, which headless and under `-batch` is
always. With a Results window open, a call with neither goes to a private table
and the rows stay. After a measurement since the clear, `setResult` rows survive
the next count that has no `clear`. The Results table cannot serve as scratch
space and as an output accumulator at the same time: a macro that counts
particles between writing its own rows must buffer them elsewhere and populate
the table at the end.

### `run("Clear Results")` removes the Label column, and `getResultLabel` then throws a Java exception

**ABORT.** [TESTED]

```
java.lang.IllegalArgumentException: "Label" column not found
    at ij.measure.ResultsTable.getStringValue(ResultsTable.java:524)
    at ij.macro.Functions.getResultLabel(Functions.java:1295)
```

It is an uncaught Java exception, not a macro error: it writes an
`Exception.txt` window rather than the usual dialog, and nothing in the macro
language can catch it. Writing a label before any read avoids it, and the label
that comes back is the new one: `Clear Results` clears row labels as well as
values, and writing one recreates the column. **Guard any loop over
`getResultLabel` by confirming a Label column exists first.** Otherwise
`getResultLabel(row)` returns exactly what `setResult("Label", ...)` wrote,
including spaces and underscores.

---

## Batch mode

### `setBatchMode(false)` discards every hidden image but the active one

**ABORT, late.** [TESTED]

| call | effect on hidden images |
|---|---|
| `setBatchMode(false)` | displays the **active** one; the rest do not survive |
| `setBatchMode("exit and display")` | displays **all** of them |

The loss shows at the next `selectImage("<name>")`, which throws
`"<name>" not found` and points at the `selectImage`, not at the `setBatchMode`
that disposed of the image. `"exit and display"` keeps them all, but it leaves
batch mode for good: every image made after it comes on screen, so it is no way
to show one picture mid-pass (next entry).

### A helper that leaves batch mode must restore it

**SILENT.** [TESTED, 15/15] A helper called from both an interactive loop and a
batch pass leaves batch mode only if it entered it:

```
wasBatch = is("Batch Mode");
setBatchMode(true);
// ... work ...
if (!wasBatch) setBatchMode("exit and display");
```

One that exits unconditionally drops its caller out of batch mode for good:
every image the caller makes afterwards comes on screen, and a hidden image the
caller expected is gone or shown.

- **`is("Batch Mode")` returns 1 inside and 0 outside**, and reports correctly
  from inside a function at call depth 1 and 2.
- **Called from inside batch**, the helper leaves the caller in batch, and its
  images, including a non-active hidden one, survive.
- **Called from outside batch**, the caller comes back out and an image the
  helper created is visible.
- **`setBatchMode(true)` when already true is harmless.**

### Enter batch mode before the file loop, not inside a per-image function

**SILENT.** By the time a per-image function runs, `open()` has created a
window [OBSERVED].

### A rectangle selection does not appear on an image shown by `setBatchMode("show")`

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, paint events
counted at the canvas; the mechanism read from the 1.54p class files] `"show"`
displays the active image but stays in batch mode. What is drawn on the image
appears: `Overlay.addSelection`, `Overlay.show` and painted pixels all repaint
it, and so does an oval, polygon or line selection. A rectangle does not.
`makeRectangle`, alone of the selection functions, sets it without a repaint
while batch mode is on (`IJ.makeRectangle`), and on an image that has an overlay
every repaint skips a rectangle with no color of its own (`Roi.draw`; the oval,
polygon and line classes draw themselves and have no such test), so
`updateDisplay()` does not show it and neither does a rectangle the operator
drags. **`setBatchMode("exit and display")` shows it**, along with every other
hidden image, and ends batch mode. Without leaving batch mode, a rectangle given
its own color (`Roi.setStrokeColor`) is drawn, and on an image with no overlay
`updateDisplay()` shows it.

### `setBatchMode("show")` and `setBatchMode("hide")` are a pair

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] `"show"` puts the active
image on screen and stays in batch mode; the other hidden images stay hidden.
`"hide"` takes an image that is on screen off it, and it stays addressable by
name, pixels and all.

### `setBatchMode("hide")` on an image already hidden only selects it

[TESTED headless 2026-10-05; read from the 1.54p bytecode: it enters batch mode,
and hides and lists the image only if it has a window] So one call hides a
window that may or may not be on screen, with no `"exit and display"` first to
make sure, which would put every other hidden image on screen for that moment.

### `close(title)` reselects the image that was current, by ID, even one already closed

**A dialog, then the macro stops with no error; or SILENT.** [TESTED, rulebook
tests, Fiji 2.18 / 1.54p, 2026-10-20, with an ImageJ instance; the mechanism
read from the 1.54p class files] `close(pattern)` notes the current image before
it closes anything and, unless that image was among those it closed, reselects
it by ID at the end (`IJ.selectWindow(id)`). When that image is one already
closed:

- **if the close leaves no image open**, `Image -23642 not found or no images
  are open.` comes as a *Macro Error* dialog (`IJ.error`), and then the macro
  ends with no macro error: nothing after the `close` runs. This happens on any
  thread whose name ends in `Macro$` (`-macro`, *Plugins > Macros > Run*, the
  editor); a macro run by a script on a thread of its own runs on past the
  dialog.
- **if an image is still open**, there is no dialog: the closed image silently
  becomes the current image again (`getTitle()` names it, and `isOpen(id)` is
  true; `isOpen(title)` is false).

The bare ID names no title, and the close that raises it can be far from the
cause. Without an ImageJ instance (headless, `-batch`) neither route arises.

A window on screen becomes such a closed current image when it is selected
inside batch mode and then closed, by title or bare `close()`. Selecting it
enters it in batch mode's record of activations (`Interpreter.activateImage`);
closing it removes it from that record only when it is on batch mode's image
list (`removeBatchModeImage`); and while any image is listed, `getCurrentImage`
falls back to the last activation. An image put on screen with
`setBatchMode("show")`, selected, then closed, is the same case: `"show"` takes
it off the list. Selecting a live image afterwards does not cure it: once that
one is closed, by title or bare, while another hidden image is open, the closed
window is current again. **Close a window selected in batch mode with
`selectImage(t); setBatchMode("hide"); close();`**: `"hide"` lists it, so
`close()` takes it off both.

### `getImageID()` after a command that makes an image may still name the source

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20; the mechanism
read from the 1.54p class files] In batch mode the current image is kept per
thread (`WindowManager.setTempCurrentImage`), so an image that a command shows
from another thread is open but does not become the macro's current image. An
ImageJ2 command does that, such as `Frangi Vesselness` with the ImageJ window on
screen, and so does a script that shows an image on a thread of its own or on
the event thread. Out of batch mode the new window becomes current. The ImageJ
1.x commands tried (about 40, plugins included) make their output on the macro's
thread and leave it current. Record `n0 = nImages` before, and after it, if
`nImages > n0`, `selectImage(nImages)`: the new image is the last. The
signature: a "label image" that is silently the binary source, so its maximum is
255 on every pass.

### `Interpreter.removeBatchModeImage` keeps one hidden image out of an `"exit and display"`

[the list TESTED headless 2026-10-05, 11 of 11; what the exit shows TESTED,
rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, with an ImageJ instance]
`"exit and display"` shows
exactly the images on the interpreter's hidden list (`Interpreter.imageTable`),
and an image can be taken off that list and put back from script, untouched:

```
// off, in script, eval("script", ...): hold it in ImageJ's object store, keyed by name
imp = WindowManager.getImage(id);   // id from getImageID(), negative is fine
Interpreter.removeBatchModeImage(imp);
IJ.setProperty("key", imp);
// in the macro: setBatchMode("exit and display") shows the rest. To put it back, batch
// mode FIRST: addBatchModeImage does nothing outside it, and Interpreter.setBatchMode is not public
setBatchMode(true);
// on, in script again
Interpreter.addBatchModeImage(IJ.getProperty("key")); IJ.setProperty("key", null);
```

**While it is off the list it is not found by name**: `isOpen` is false and
`selectImage` fails, so nothing between the two calls may look for it. It comes
back with the same ID and its pixels intact. The script runs on the macro's own
thread (`Run$_mainMacro$` both). With an ImageJ instance, an exit while it is
off the list shows the others and not it. It then has no window and is found
neither by name nor by its ID, its pixels kept; put back, the next exit shows
it.

### A hidden image is found by its ID from any thread while batch mode is on

[Read from the 1.54p class files, 2026-10-15; TESTED off the event thread,
 under `-batch` and in a plain JVM; TESTED on a new thread
and on the event thread, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, headless,
under `-batch`, `-macro` and with the ImageJ window on screen]
`WindowManager.getImage(id)`
asks `Interpreter.getBatchModeImage(id)` first, and the flag it reads
(`batchMode`) and the list it searches (`imageTable`) are static, not per thread
or per interpreter. So a script the macro evaluates can read a hidden image's
pixels by the ID the macro hands it, and so can a window's code on the event
thread: the macro need not show anything for a script-built window to paint it.
The event thread finds them too, with the ImageJ window on screen as headless.
Once batch mode ends, the IDs find nothing; read the pixels while
it is on.

### `run("Add Selection...")` works inside batch mode

[TESTED, every selection type, in memory and after a TIFF round trip]

### A crop loop saved inside batch mode writes the same files, many times faster

[TESTED, byte for byte] The whole loop (select, `Add Selection`,
`Duplicate`, `saveAs("Tiff")`, `close()`) run inside batch mode wrote files
MD5-identical to the same loop run after leaving it: 24/24 traced cells from a
3-channel composite, 11/11 drawn selections of every type, 6/6 crops of a
2-channel 12-frame series. LUTs, display ranges, labels, calibration, overlays
and the selection in the header all came through. Nothing in the classes on
that path branches on batch mode.

**Leaving batch mode is what loses things**, never staying in it: the hidden
images (*`setBatchMode(false)` discards every hidden image but the active one*)
and a ROI Manager populated with no window (*ROI Manager*).

Out of batch mode every crop is a window, retitled with the real filename by
`saveAs`, and `Duplicate` of a multi-channel image deliberately waits 50 ms when
its copy has a window (`Duplicator.duplicateHyperstack`): 240 to 350 ms a crop
out of batch mode against 9 to 14 inside. The ratio depends on the machine and
the crop.

---

## Dialogs

### `Dialog.getNumber()` reads the numeric fields in the order they were added, sliders included

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] Adding a field
without adding its getter shifts every value below it by one. The same holds for
`getChoice()` over the choices, in its own sequence, and **reordering existing
fields is the same hazard as adding one**: nothing in a getter names the field
it reads, so a reorder that is not mirrored loads every value into its neighbor
and the macro runs on.

- **Checkboxes have their own getter sequence**, so `Dialog.getCheckbox()` is
  unaffected by the numbers and choices around it. Adding one checkbox to a
  dialog that has none cannot disturb the existing getters.

### `Dialog.create` is modal and `Dialog.createNonBlocking` is not; both hold the macro at `Dialog.show()`

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] Under `create` the image
windows cannot be touched, so a dialog that asks the operator to judge something
they must first **scroll, zoom or step a channel slider on** has to be
non-blocking, or the question cannot be answered. A non-blocking dialog returns
only through its own buttons or its close box: one closed by `dispose()` from
code leaves `Dialog.show()` waiting for ever.

### Dialog text is drawn in a proportional font

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, against the label's font
metrics] Space-padding two lines to equal character counts does not align what
follows them; it aligns them differently on every machine and for every value.
A plain message is drawn in the dialog's font, `Dialog` 12 times the GUI scale
(*Edit > Options > Appearance*); `Dialog.addMessage(text, size, color)` sets one
message's size and color, in `SansSerif`, and no `Dialog.` function sets a
face. The macro can measure, roughly: with an image open,
`setFont("SansSerif", 12)` then `getStringWidth(s)` gave the label's own widths
(12 px for `iiii`, 44 for `WWWW`, 3 for a space), except 1 px more for text
ending in `f`, which it measures to the ink; and once a font of 14 or more had
been set on that image it measured antialiased text, up to 2 px wider. So
padding with spaces lands within a few pixels at best: the only alignment that
holds is starting the text at the same column, which in practice means at the
start of its own line.

### `Dialog.getNumber()` returns an untouched field's default, not what it displays

**SILENT.** [TESTED]

| declaration | displays | returns |
|---|---|---|
| `addNumber("x", 5.5)` | `5.500` | 5.5 |
| `addNumber("x", 5.5, 0, 8, "")` | **`6`** | **5.5** |
| `addSlider("x", 0, 10, 4.5)` | **`5`** | **4.5** |

Decimal places are a presentation setting: the operator reads 6, presses OK, and
the macro proceeds with 5.5. Undeclared, they are inferred from the default: a
whole default renders whole (`5`), a fractional one with decimals (`5.500`).
**Writing a default as `5.00` does nothing**: `5.00` and `5` are the same double
and both display `5`. To control the rendering, declare it:
`addNumber(label, default, decimals, columns, units)`. A whole-numbered default
does not prevent typing a fraction: 7.25 typed into a field defaulting to 5 came
back as 7.25.

### A `run()` option whose text is what a numeric field displays gets the field's unrounded default, outside headless

**SILENT.** [TESTED, Gaussian Blur, its remembered sigma set to
2.123456789 so its field shows `2.12`; under the launcher's `-batch` without
`--headless`, where `ij.gui.GenericDialog` reads the options as in the GUI, and
headless; the GUI itself not run] In macro mode `GenericDialog.getNextNumber`
compares the option's text with the field's default text, and when they are
equal it returns the default value, unread: the same rule as the entry above.
Headless, `HeadlessGenericDialog` always parses the text.

| option | `ij.gui.GenericDialog` | headless |
|---|---|---|
| `sigma=2.12` | **2.123456789**, the remembered value | 2.12 |
| `sigma=2.120` | 2.12 | 2.12 |
| `sigma=2.123456789` | 2.123456789 | 2.123456789 |

It bites wherever a field's default holds more digits than it shows: a value a
command remembers (Gaussian Blur keeps a sigma only from interactive use, so a
macro's own calls do not set it), or one computed from the image. A macro that
writes the rounded number on show gets the remembered one in the GUI and its own
headless. Write a number for a command's option as `String.format("%.17g", x)`,
whose text no rounded display matches (`2.1200000000000001` for 2.12).

### `Dialog.addSlider` clamps an out-of-range default, and returns the clamped value

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] Unlike the
rounding above, this changes the returned value:

| `addSlider` | returned |
|---|---|
| range 0–10, default 7 | 7 |
| range 0–10, default **25** | **10** |
| range 5–10, default **1** | **5** |

`addNumber` does not clamp. **Headless nothing is clamped**: Fiji's headless
dialog stores the default as given, so the same three sliders returned 7, 25
and 1. A headless run records a value the GUI run never could. When restoring
saved settings into a slider, widen the range rather than trusting it: **a
settings file written from the returned value records the clamped number as
though the operator chose it.**

### `Dialog.addImage(s)` takes a file path, never an open image

**SILENT.** [TESTED in the GUI, 2026-10-03, Fiji 1.54p; predicted from
the class files, and the pixel content also checked headless by painting the
panel offscreen] `Dialog.addImage(s)` is `gd.addImage(IJ.openImage(s))`. To show
an image the macro has made, save it first and pass the path. The title of an
open image, or a path to nothing, adds **nothing**: no error, no Fiji dialog,
the macro runs on, and the dialog has no picture in it. Check
`File.exists(path)` before the call.

- **An empty string opens a file chooser**, because `Opener` asks for a path
  when it is given none: the system's, or Swing's when *Edit > Options >
  Input/Output > Use JFileChooser* is ticked. **Canceling it ends the macro
  there**, with no message: nothing after the call runs [TESTED, rulebook tests,
  Fiji 2.18 / 1.54p, 2026-10-20, both choosers]. ImageJ decides by the thread's
  name: a macro on a thread whose name does not end in `Macro$`, such as one
  run by `IJ.runMacroFile` on a script host's own thread, runs on. Swing's
  chooser takes about 2 s to end the macro.

### `Dialog.addImage` draws one plane through one LUT, and nothing on top

**SILENT.** [TESTED] The panel paints `getProcessor().createImage()`:

| the file passed | what the dialog shows |
|---|---|
| an 8-bit or RGB PNG | the pixels, exactly |
| a 16-bit TIFF saved with a display range | that range: 1000 and 3000 through 0-4000 drew 64 and 192 |
| a 2-channel composite TIFF with an overlay | **channel 1 alone, through its own LUT; no channel 2, no overlay**, although the file opened as a composite carrying its overlay |
| the same image after `run("Flatten")`, saved as PNG | both channels, and the overlay burned in |

So a composite, a mask outline or any overlay reaches a dialog only by
**Flatten, save as PNG, addImage**. A selection is not drawn either.

### `Dialog.addImage` reads its file once

[TESTED] It is read at `addImage`: the file can be deleted before
`Dialog.show` and the picture is still there. Nothing in the macro language can
change the picture while the dialog is open, because the macro holds no handle
to it. A picture that has to follow a setting needs a script-built dialog (the
last entry of this chapter).

### `Dialog.addImage` shows native pixels, never scaled, with no scroll

[TESTED] The panel asks for the image's width x height. A dialog that
comes out larger than the screen is clamped to the screen by the window system
and its layout squeezed: a 2400 x 2400 image gave a 1460 x 980 dialog, the
picture cropped, and **OK 828 px below the bottom of the screen**. Size the
picture before saving it (`run("Size...")`).

- **On a scaled display, Fiji on Java 8 gives the budget in logical pixels**
  [TESTED, 2026-10-03, a 2880 x 1920 display at 200% scaling; not measured on
  Java 21]. That Java is not DPI-aware, so ImageJ saw a 1440 x 960 screen (1440
  x 912 usable) and Windows stretched every window 2x: one dialog pixel is four
  screen pixels. There the whole dialog, fields included, had about 1400 x 850,
  so a 500 px picture already took a third of the width.
- **The same JRE run as a bare `java` command is DPI-aware** [OBSERVED,
  2026-10-03, a 200% display, Fiji on Java 8]: a Nashorn shell started with
  Fiji's bundled `java.exe` reported the usable screen as 2880 x 1824 where Fiji
  reported 1440 x 912. A window laid out from the screen size in a bare `java`
  process gets twice the room it gets in Fiji; size from Fiji, or pass the
  screen in.

### `Dialog.addImage` is not a field, and works in batch mode

[TESTED] An image goes on its own row, left-aligned, two columns wide,
5 px below what precedes it. `Dialog.addToSameRow()` before the second of two
puts them side by side with their top edges aligned. Number getters on either
side of one read their own fields unchanged. It works in batch mode and in a
non-blocking dialog, opens no window and adds no batch-mode image (`nImages`
unchanged), since `IJ.openImage` never shows what it opens. It costs 10 ms for a
2400 x 2400 PNG.

### From a script, `GenericDialog.addImage(ImagePlus)` takes an image in memory

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, painting the panel
offscreen; that `gd.repaint()` redraws it on screen is read from
`GenericDialog.repaint`] `GenericDialog.addImage(ImagePlus)` is public, and
`GenericDialog.repaint()` repaints every image panel, which paints from the
`ImagePlus`'s current processor each time. So a script-built dialog (*Running a
macro from a script host*) can show an image without a file, and change it
while the dialog is up by changing that image and calling `gd.repaint()`.
Native size and the one-plane rule hold there too: a composite shows its
current channel alone, through that channel's LUT.

---

## Window management

### The size in `setLocation(x, y, w, h)` is a request: measure before placing from it

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, Windows, 2026-10-20; read
from the 1.54p class files] ImageJ fits the canvas to the window and then packs
the frame around it, so the window is whatever the image's aspect ratio and
magnification allow, not the width and height asked for; two windows given
identical arguments come back different sizes. The canvas is fitted to the
bounds asked, zooming in as well as out: a 300x100 and a 100x300 image given
`setLocation(50, 60, 400, 400)` came back 400x184 at 124.67% and 153x400 at
113.33%. Anything computed
from the requested size is wrong by an amount that varies per image: a second
pane placed at `x + requestedWidth` drifts from the first by a gap that changes
with the image, and a window meant to sit on the bottom edge floats mid-screen,
since `setLocation` positions the top-left corner and the pane packed shorter
than asked.

```
setLocation(x, y, w, h);                              // request
getLocationAndSize(gx, gy, gw, gh);                   // what actually happened
setLocation(screenWidth - gw, screenHeight - gh - 60);  // place from the real size, clear of the taskbar
```

The two-argument `setLocation` relocates without re-packing, so it does not
disturb the size just measured; it moves the active window, so select the image
first. Anchoring to the right or bottom edge needs the
measurement; anchoring to the left or top does not. `screenWidth`/`screenHeight`
are the whole display, so a window sized to full height sits partly behind the
taskbar: leave a margin.

### `setLocation` cannot place a hidden image, and moves a window shown in batch mode

**SILENT.** [TESTED; the shown window, rulebook tests, Fiji 2.18 /
1.54p, 2026-10-20, Windows 11, 2026-11-07; read from the 1.54p
class files] A hidden image has no window to move: six images placed with
`setLocation` while hidden in batch mode landed 0 of 6 on target once revealed,
all at the cascade, and placed after `setBatchMode("exit and display")`, 6 of 6,
none overlapping. A window revealed with `setBatchMode("show")` is a window, and
both forms move it with batch mode still on: `setLocation(900, 300)` moved a
526x460 window from 700,250 to 900,300, and `setLocation(1500, 300, 600, 480)`
moved another, fitted its zoom (1.0 to 1.05) and packed it to 551x480. The
two-argument form moves whichever window is active, not the current image's
(*`setLocation(x, y)` moves the active window; `setLocation(x, y, w, h)` moves
the current image's*). The call does not throw, so a helper that places a hidden
image is a dead call, not a harmless one. Place after the exit:

```
setBatchMode(true);
// build the image
selectImage(title);          // nominates the survivor
setBatchMode(false);         // keeps ONLY the active image
setLocation(x, y, w, h);     // the current image's window, now that it has one
```

- **`run("Tile")` lays out windows shown in batch mode too** [TESTED]: 0 overlapping pairs with batch mode still on. On hidden windows it
  does nothing (next entry).

### `run("Tile")` does nothing to hidden windows

**SILENT.** [TESTED] Six images created in batch mode, tiled,
then revealed with `setBatchMode("exit and display")`, came back byte-identical
to the untouched cascade, 15 of 15 pairs overlapping. `Tile` walks ImageJ's
window list, and a hidden image is not in it.

### `getLocationAndSize` returns `0,0,0,0` for a freshly created hidden image

**SILENT.** [TESTED] A hidden image has no window to measure, so
size → measure → move cannot run until the image is displayed. A zero-width
window cannot overlap anything, so a check that scores a layout by counting
overlaps calls windows that do not exist a perfect tile: count zero-width
windows alongside it.

### A new window is zoomed out until the image fits below the toolbar

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, Windows, 2026-10-20; read
from the 1.54p `ImageWindow`] With no saved `image.loc` and the ImageJ window
near the top of the screen, a new window's first position is just below that
window (its bottom + 5). ImageJ then lowers the zoom one level at a time while
the image (not the window) would reach the bottom of the usable screen, or run
past its right edge once moved left to fit (to 5 px from the left edge at
most). So an image that would fit the screen at 100% still opens at 75% or less
when it is as tall as the space under the toolbar or taller, and its text and
lines are resampled: with 1319 px of space, 1318 px opened at 100%, 1319 px at
75%, 1979 px at 50%. At 100% the window itself runs past the bottom by its
title bar and borders, and a stack's by its slider too, which the choice does
not count. With *Open images at 100%* (Edit > Options > Appearance) on, the
image stays at 100% in a window cut to the screen instead. For 100%, keep the
image shorter than `(usable bottom) - (toolbar bottom + 5)`, show it, then move
the window up. `GUI.getMaxWindowBounds(component)` gives the usable screen with
the taskbar excluded.

### A window is on screen the moment ImageJ builds it, at its own zoom and place

**SILENT, on screen.** [read from the 1.54p bytecode, `ImagePlus.show`,
`ImageWindow` and `StackWindow`; seen, Windows 11, Fiji 2.18,
2026-11-07] Every way of revealing an image (`setBatchMode("show")`, `false`,
`"exit and display"`) builds its window through `ImagePlus.show`, and the window
is on screen before the macro's next line, at the zoom ImageJ picks from the
screen (previous entry) and at its cascade place. `ImageWindow`'s constructor
skips `show()` in batch mode, but `StackWindow`, the window of every stack and
multi-channel image, always calls it. A `setLocation(x, y, w, h)` after that
resizes, re-zooms and packs a window the operator can already see: a 3-channel
2048x2048 image went through 4 states on screen in 10 ms (shown at 502,5
1050x1084 zoom 0.5, stretched to 1500x1100, re-zoomed to 0.4863, packed to
1022x1100), and a placement that then centers the packed window adds a fifth. To
show a window only once it is finished, build it off the screens (the next two
entries).

### `ImageWindow.setNextLocation(x, y)` places the next window built, and only that one

**SILENT.** [TESTED, 2026-11-07; through `call()`, rulebook tests,
Fiji 2.18 / 1.54p, 2026-12-29] It sends the next window ImageJ builds to x, y;
the constructor clears it, so the window after that opens at the cascade
(611,233, then 1564,21). A macro sets it with no script: `q =
call("ij.gui.ImageWindow.setNextLocation", "" + x, "" + y);`, whole numbers,
since `call()` retries an argument that reads as a number as an `int`. A
location set and never used goes to whatever window is built next, anywhere, so
set it right before the call that shows the image, and only for an image that
has no window yet.

### A window built off every screen, fitted there and moved on once, is never seen unfinished

**SILENT.** [TESTED, Windows 11, one monitor at 100%, Fiji 2.18,
2026-11-07] With `ImageWindow.setNextLocation` at a point right of and below
the union of every screen's bounds, `setBatchMode("show")` built a 3-channel
2048x2048 `StackWindow` there in 44 ms, with no wait for activation, and Windows
left it there. `setLocation(x, y, w, h)` at that point fitted and packed it in
place (1022x1100, zoom 0.4863), and one `Window.setLocation(700, 250)` from
`eval("script")` brought it on: its first state on any screen was its last,
700,250 1022x1100 zoom 0.4863, the same bounds and zoom the same `setLocation`
gave on screen. Not checked on macOS, nor across monitors of different scale,
where the move on could rescale the window [ASSUMED].

### `setLocation(x, y)` moves the active window; `setLocation(x, y, w, h)` moves the current image's

**SILENT, or ABORT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, Windows,
2026-10-20; read from the 1.54p class files]

| form | moves | with no image open |
|---|---|---|
| `setLocation(x, y)` | `WindowManager.getActiveWindow()`: after `selectWindow("Log")`, the Log, even with an image current | moves the active window |
| `setLocation(x, y, w, h)` | the current image's window, when it has one | aborts: `There are no images open` |

So the two-argument form can move the Log, a table or another image while the
image meant stays where it was, and nothing says so. Place an image with the
four-argument form, and a text window through `eval` (*The Log is placed and
sized through `eval`, and the geometry sticks*), which names the window rather
than relying on which one is active.

### The Log and the Results window open at the geometry the last one saved, not at a platform default

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, Windows, 2026-10-20; read
from the 1.54p `TextWindow`] The Log opens where Prefs say a Log last closed
(`log.loc`, `log.width` and `log.height`, written as one closes); with none
saved, at 400x250, centered across ImageJ's screen and a quarter of the way
down. The Results window reads `results.loc`, `results.width` and
`results.height` the same way; either uses a saved geometry only when all three
are there. A table of any other name keeps none: it opens at its default size,
placed the same way. So the Log's and the Results window's size on a machine is
that operator's history. Code that assumes either arrives at a
usable size is assuming how it was last closed; set it (next entry).

### The Log is placed and sized through `eval`, and the geometry sticks

[TESTED]

```
eval("script", "var f = WindowManager.getFrame('Log'); if (f != null) { f.setLocation(" + x + ", " + y + "); f.setSize(" + w + ", " + h + "); }");
```

The geometry survives a `print()` of any number of lines (the Log does not grow
to fit), and `close("Log")` followed by the next `print()` recreating it: the
Log comes back placed. So one placement holds; it need not be re-applied after
printing or after a close. The resize is real: `600x300` → `900x220` was
confirmed by eye, not only read back from `getSize()`. A frame can report a
geometry the window manager declined, so a test that sets a window's shape
confirms it on screen. `WindowManager.getFrame(title)` returns null for a window
that does not exist, so the null check is the existence test; the Log exists as
soon as anything has printed to it.

- **The Log is not raised above an image** [TESTED, rulebook tests, Fiji 2.18 /
  1.54p, Windows, 2026-10-20; read from the 1.54p class files]: `print` appends
  to the Log's text and never calls `toFront`, so a Log behind an image stays
  behind it however much is printed. A print that finds no Log builds a new one,
  which opens in front (`TextWindow.create` ends in `show()`; seen once). Place
  it where images do not go, or raise it with `toFront()` through `eval`.
- **`close("Log")` destroys everything printed so far.** Re-print what must
  survive, or write it to disk.

### The main window moves only through `eval`, and `run("Main Window [enter]")` does not exist on macOS

**ABORT, on macOS.** [TESTED on Windows and macOS]

| goal | call | verdict |
|---|---|---|
| raise | `eval("script", "IJ.getInstance().toFront();")` | works on both |
| move | `eval("script", "IJ.getInstance().setLocation(" + x + ", " + y + ");")` | works on both; the only route |
| raise | `run("Main Window [enter]")` | Windows only; `Unrecognized command` on macOS |
| raise | `selectWindow("ImageJ")` | works on Windows [TESTED, 2026-10-07]; macOS not yet run |

Only `eval` names the main window: `setLocation(x, y, w, h)` is bound to the
current image, and `setLocation(x, y)` moves whichever window is active, which
is never the main window: after `selectWindow("ImageJ")` it left that where it
was (*`setLocation(x, y)` moves the active window; `setLocation(x, y, w, h)`
moves the current image's*). `run()` does not execute a string. It looks the
name up in ImageJ's command table, built from the menus as actually assembled,
and that assembly is platform-conditional: macOS uses the system screen menu
bar, and the main window is a floating toolbar. So avoiding `eval` does not by
itself make a macro portable: a menu label is a property of the platform, a
script engine a property of the install. Treat any `run()` naming a Window-menu
item as platform-dependent until tested on every target. `List.setCommands()`
loads the command table and `List.get(name)` returns `""` for an absent name,
which checks without aborting (but see the next entry).

- **Reading the position back works**, `IJ.getInstance().getLocation().x`,
  which makes a move testable rather than something to eyeball.
  `getSize().width` reads the same way [TESTED, rulebook tests, Fiji 2.18 / 1.54p,
  Windows, 2026-10-20]: after a resize it returns the new width, as the frame's
  own bounds do.

### The command table omits installed macros, which `run()` still finds

**SILENT.** [TESTED] `Paintbrush Tool Options...`, installed
by Fiji's StartupMacros, came back `""` from `List.get` while `run()` found and
ran it: `run()` falls back to the installed macros after the menu table. A guard
that asks only the menu table skips a command that works. Ask
`call("ij.plugin.MacroInstaller.isMacroCommand", name)` for those; it returned
`true`.

### The main window does not scale with the screen

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, Windows, 2026-10-20; read
from the 1.54p `Toolbar`] As ImageJ packs it, its width is the toolbar's
preferred width plus the frame's borders (609 + 8 + 8 = 625 px at GUI scale 1),
and the toolbar sets that from how many tools it holds and the GUI scale, while
`screenWidth`/`screenHeight` follow the monitor. A layout in screen
fractions is right everywhere except beside the toolbar, where the fraction that
clears it on a wide monitor sits underneath it on a narrow one. Measure it rather
than guessing.

### Raising a window steals focus

Fine once at the top of a pass; intolerable inside a per-image loop.

### Most window chores need no eval

[TESTED, 2026-10-07: Windows 10, Fiji 2.16 / Java 8, GUI with an
operator, 31/31; Windows 11, Fiji 2.18 / Java 21, GUI unattended, 20/20. Each
route was first read from the 1.54p class files. macOS not yet run.]

| chore | eval route | without an eval | best time, without against with (Fiji 2.16) |
|---|---|---|---|
| read a window's position and size | `eval` into `getX()`, `getWidth()`... | `call("ij.IJ.getInstance")`, `call("ij.WindowManager.getFrame", "Log")` | 0.0045 ms against 49 |
| close the Log | `WindowManager.getFrame('Log').close()` | `if (isOpen("Log")) print("\\Close");` | 25 ms against 98 |
| raise the toolbar | `IJ.getInstance().toFront()` | `selectWindow("ImageJ")` | 1.15 ms against 39 |

- **Reading bounds: `call()` returns the frame's `toString()`.** Neither
  `ij.ImageJ` nor `ij.text.TextWindow` overrides it, so it is AWT's
  `Component.paramString`:
  `ij.ImageJ[frame0,120,120,715x116,layout=...,title=...]`. After the bracket,
  the fields are name, x, y, `WIDTHxHEIGHT`. The numbers equal the eval's, and
  they follow a live move, so they are not cached. `RoiManager` does override
  it, and gives no bounds (*ROI Manager*).
- **Closing the Log: `\\Close` makes the same Java call as the eval**
  (`IJ.handleLogCommand` -> `TextWindow.close()`), through `print()` ->
  `Interpreter.log` -> `IJ.log`. The current image and the image count are
  unchanged, and a re-created Log comes back where it was placed. **The
  `isOpen("Log")` guard is not optional.** `IJ.log` builds a Log window before
  it looks at a `\\` command (the same reason `print("\\Clear")` opens one), so
  `print("\\Close")` with no Log open builds one and closes it: a flash on
  screen, and one more `TextWindow` in `Window.getWindows()`.
- **Raising the toolbar: `IJ.selectWindow(String)` checks for the title
  `"ImageJ"` first** and calls `ImageJ.toFront()`, the eval's own call. That is
  a string comparison in Java, not a menu-table lookup, so it is not expected to
  share `run("Main Window [enter]")`'s macOS failure; expected is not tested.
  The toolbar became the active window and came in front of a full-screen
  image, and the macro's current image did not move.
- **A window already in place need not be placed again, but compare against the
  geometry the platform granted, not the one asked for.** Asked for a 0 px wide
  Log, Windows gave it 136 px, and a check against the request placed it again
  on every pass. Read the bounds back after placing, keep them, and skip when the
  window still has them: two passes back to back then took 119 ms and two evals,
  then 5 ms and none.

### `selectWindow` on any window but the toolbar can wait up to 1 s

**SLOW.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, Windows, 2026-10-20; read
from the 1.54p class files] For any window other than the toolbar,
`IJ.selectWindow` raises it and then waits in 10 ms steps, up to 1 s, for
WindowManager to report it active; once that second is up, it records the window
as active itself. The toolbar returns at once; images, tables and ImageJ frames
report themselves (about 20 ms); a frame that cannot take focus costs 1 s. **Do
not use `selectWindow` for the Log**: the Log takes focus but never reports
itself, so `selectWindow("Log")` costs the full second whenever WindowManager
has another window active, as after any work on an image, a table or a frame. It
returns at once only when WindowManager already has the Log: just after a print
built it, or after an earlier `selectWindow("Log")`.

### Fiji started from a command line with `-macro` keeps the toolbar hidden

**SILENT.** [TESTED, rulebook tests (a launcher check), Fiji 2.18 / 1.54p, Windows,
2026-10-20] `call("ij.IJ.getInstance")` reads `0x0,invalid,hidden`, and the
toolbar stays hidden while the macro runs. A test about windows must check
`isVisible()` and refuse to run.

### The Console is not an ImageJ window, and the macro language cannot see it

**SILENT, or ABORT.** [TESTED, 22 of 22 and 19 of 19 cases, 2026-09-20, Windows, 2.16.0/1.54p; every claim read off the installed class
files first, then measured] Fiji's Console is a plain `javax.swing.JFrame`
titled `Console`, built by `org.scijava.ui.swing.sdi.SwingSDIUI` and handed to
`SwingConsolePane.setWindow`. It is never registered with `ij.WindowManager`,
whose `getWindow` and `getFrame` scan `nonImageList` only.

| route | what happens |
|---|---|
| `getList("window.titles")` | the console is absent; `Log` is present |
| `isOpen("Console")` | `0`, while `isOpen("Log")` is `1` |
| `eval("script", "WindowManager.getFrame('Console')")` | `null`, while `'Log'` is not |
| `close("Console")` | no abort and no effect: a silent no-op |
| `selectWindow("Console")` | aborts, `No window with the title "Console" found` |
| `run("Console")` | works, and re-shows a hidden console |

`close("Console")` is the dangerous one: a title that matches no window is not an
error, so the call reads as a teardown that ran.

### Only stderr opens the Console, and hiding it does not hold

**SILENT.** [TESTED]
`org.scijava.ui.console.AbstractConsolePane.outputOccurred` appends every event
and calls `show()` only when its source is `Source.STDERR`;
`SwingConsolePane.show()` returns at once when its `window` is null or already
visible. So stdout is recorded and never opens the window. There is no `hide()`,
and `append` never touches the `window` field. `java.awt.Window.getWindows()`
reaches the frame and `setVisible(false)` does hide it, but the next line on
stderr re-opens it: 82 ms after a bare `System.err.println`, 88 ms after a
printed exception, 111 ms measured from a `.js` host. `dispose()` is no better:
it destroys the peers, the field is still non-null, and the window was back 139
ms later.

### `pane.setWindow(null)` silences the Console and keeps its text

[TESTED] `show()` returns at once on a null window, so nothing pops,
while `append` keeps recording into the `ConsolePanel`. Suppressed for a whole
3000 ms watch, the text still landed (the document grew on every write, and the
lines were read in the window afterwards), and `setWindow(frame)` restored the
pop-up in 110 ms. Lifting it later loses nothing: silenced for the whole life of
a script's window and restored on its `windowClosed`, everything written while
it was silent was still in the window [TESTED 2026-09-20, from a script host].

```
// from a .js host; wrap it, because any of these can be absent
var c      = Packages.net.imagej.legacy.IJ1Helper.getLegacyContext();
var loader = c.getClass().getClassLoader();
var ui     = c.service(java.lang.Class.forName("org.scijava.ui.UIService", true, loader)).getDefaultUI();
var pane   = ui.getConsolePane();
pane.setWindow(null);      // silence;  setWindow(frame) puts it back
```

`Class.forName` through the context's own classloader rather than `.class`:
Rhino has no `.class` syntax on a type object and Nashorn does, so neither
engine's shortcut is portable. Both engines were measured on this code.

- **While detached, `Window > Console` is dead** [TESTED].
  `ShowConsole`'s whole body is that same `show()`, so neither the menu command
  nor `pane.show()` re-opens it. The frame is still findable by title while
  suppressed, and is the same object, so undoing it does not need a reference
  held since startup.
- **`ConsoleService.removeOutputListener(pane)` also holds** [TESTED]:
  unsubscribed for the full 3000 ms, back in 76 ms once resubscribed. **Prefer
  `setWindow(null)`.** Removing the listener stops `append` as well, so the
  output is lost rather than hidden, and the pane registers itself as a listener
  in its own constructor, which is a heavier thing to fight.
- **Wrap it in `try`/`catch`**, in a `.js` file or in `eval("script")`: a build
  with no SciJava context, no Swing UI or no console pane then costs nothing.
  There is no pure-IJM route (*`eval("script", …)` depends on the installation,
  and a build without an engine returns `""` and carries on*).
- **`Boolean.getBoolean("scijava.noConsole")` is read once, when the UI is
  built** (`AbstractSwingUI`), so the clean version of all of this is set at
  launch, not by anything a running program can do.

### `Window.getWindows()` keeps disposed windows

**SILENT.** [TESTED] A working Fiji held 47 AWT windows, 44 of them
neither visible nor displayable: disposed `GenericDialog`, `ImageWindow` and
`TextWindow` instances from earlier passes, including three `RoiManager`s and
four `Log`s. A disposed window stays in the list until it is collected, so a
search by title should filter on `isDisplayable()` or it may find a corpse.

---

## Headless

[TESTED — Windows 11, ImageJ 2.16.0/1.54p, launched as
`ImageJ-win64.exe --headless --console -macro <file>`. A headless runtime is a
property of the install; re-verify elsewhere.] An entry whose tag names no
launch of its own was tested this way. The rulebook tests re-checked each under the
Fiji 2.18 launcher, `fiji-windows-x64.exe`, on 2026-10-20, and an entry that
came out differently there says so.

### Every launch reads every update site: turn the check off for unattended runs

**LOUD, ELSEWHERE.** [OBSERVED 2026-10-23 — Fiji 2.18; the limits are the
sites.imagej.net administrator's, stated on forum.image.sc in January 2023]
Fiji checks its update sites as it starts, headless or not, reading each
enabled site's `db.xml.gz`. sites.imagej.net answers more than **10 reads of
one file per minute**, or **200 requests in 10 seconds** server-wide, from one
address with temporary `403 Forbidden`s, for every site it hosts. Unattended
runs in a loop or in parallel cross the first limit, and the 403s then land on
whatever else that address does: an Updater upload fails partway, at a
directory it cannot make or at the final unlock, with nothing pointing back at
the runs. Launch every unattended run with the check off; the property lasts
one launch:

    fiji-windows-x64.exe -Dimagej.updater.disableAutocheck=true --headless
    --console -macro <file> <arg>

**HAZARD: no `--` in that line.** [TESTED 2026-10-23, Fiji 2.18's launcher
configurator, `config/jaunch/jaunch-windows-x64.exe fiji-windows-x64 <args>`,
which prints the Java command without starting it] The launcher hands every
argument after a `--` to ImageJ's main class unread, so `--headless` there never
becomes `-Djava.awt.headless=true`: the JVM has a screen, and every window the
macro opens appears on it. A `-D` argument reaches the JVM wherever it sits.

An upload of a few hundred small files can cross the second limit by itself.
Upload with nothing else on the address reaching the server, and in batches.

### An unattended run's silence is not success: end every run by writing a marker

**SILENT, or HANG.** [TESTED, Fiji 2.18 / 1.54p on Java 21,
2026-10-15; the launcher's output, rulebook tests, 2026-10-20, and from cmd and
PowerShell by hand the same day; `exit and display` under the launcher, 15
runs, 2026-12-04] The two ways to run a macro unattended without
a headless JVM answer the same events differently, and neither's exit code says
that anything went wrong:

| event | `ij.ImageJ -batch` (ImageJ's main class on Fiji's jars) | `fiji-windows-x64.exe -batch` (the Fiji launcher) |
|---|---|---|
| the macro ends | exits 0 | exits 0, about 3 s in |
| any macro error: an undeclared name, an index into a `var` holding no array, a wrong argument count, a missing function, an error inside batch mode | **waits** on the Macro Error dialog, nothing on the console: reads as a hang | **exits 0**, about 3 s in, the error's text in its output |
| `exit("message")` | prints the message to stdout, exits 0 | exits 0, the message in its output |
| `showMessage(...)` | prints the message to stdout and carries on | carries on, the message in its output |
| `Dialog.show()` | **waits** | **waits**, with the dialog on screen |
| `setBatchMode("exit and display")`, then `selectImage` of that image | **stalls** at the `selectImage` | works by its ID. **By its title it fails on some runs** (3 of 10 with seven other launches starting beside it, 0 of 5 alone): the image is left with no window, `isOpen` of its title is false, and `selectImage` ends the run with `"<title>" not found` |
| `print(...)`, and the error of a failing `eval("script")` | to stdout | to its output |
| `run("Bio-Formats Macro Extensions")` | registers | **can end the run, silently** (*Under the launcher's `-batch`, registering macro extensions can end the run*) |

**The launcher's output reaches a redirect only when bash starts it.** Started
from Git Bash, a redirect of its output holds all of the above; started from cmd
or PowerShell, a redirect of its output gets nothing at all.

So answer every dialog with `call("ij.Macro.setOptions", ...)` before it (next
entry), take `setBatchMode("exit and display")` out of a macro run under
`ij.ImageJ -batch`, select an image by its ID, give every run a time limit, and
end every run by writing a marker: a missing marker is a failure, whatever the
exit code. Prefer `ij.ImageJ -batch`: it registers macro extensions, and its
stdout carries `print` and the messages.

### Under `ij.ImageJ -batch`, `Macro.setOptions` answers no dialog until the thread is renamed

**HANG.** [TESTED, rulebook tests (a launcher check), Fiji 2.18 / 1.54p on Java 21,
2026-12-29] `call("ij.Macro.setOptions", "width=7 ")` before `Dialog.create`
fills the dialog's fields and passes it, headless and under the launcher's
`-batch`. Under `ij.ImageJ -batch` the same lines wait on the dialog: ImageJ
reads the options only on a thread whose name starts with `Run$_`, and that
launch runs the macro on the thread `main`. Rename the thread once, at the top
of the macro:

```
q = eval("script", "Packages.java.lang.Thread.currentThread().setName('Run$_main'); 'ok';");
q = call("ij.Macro.setOptions", "width=7 ");      // now answers the next dialog
Dialog.create("Size");
```

### The Fiji 2.18 launcher's output reaches a redirect only from bash, and a macro error exits 0

**SILENT, or HANG.** [TESTED, rulebook tests (a launcher check), Fiji 2.18 / 1.54p
on Java 21, Windows 11, `fiji-windows-x64.exe --headless --console -macro
<file>`, 2026-10-20] `ImageJ-win64.exe` no longer exists there.

- **From cmd or PowerShell, `print()` reaches no redirect**: zero bytes on
  stdout and stderr, with or without `--console`. Started from Git Bash, the
  same redirect gets `print`, the messages and the errors. Started directly with
  `java`, `net.imagej.Main --headless` prints to standard output (*In a headless
  JVM, start `net.imagej.Main --headless`, not `ij.ImageJ -batch`*). Results
  that must survive however the run was started leave by `File.saveString` /
  `File.append`.
- **A macro error exits 0, silently**, as a finished macro does. The line before
  the error has run; the line after has not. Started directly with `java`,
  `net.imagej.Main --headless` exits 0 on the same error. A run waits instead
  under `ij.ImageJ -batch` with a display, on the error's dialog, and headless
  while a thread is still running (*A headless process can outlive its macro*).
  So give any such run a timeout.
- **Close any Fiji GUI first** [OBSERVED 2026-10-07]. With a GUI instance open,
  headless launches returned at once or hung with no output, consistent with
  the macro being handed to the running instance rather than run headless. Not
  isolated.

### Unattended, `getInfo("log")` is `""`: `print()` goes to stdout, so write what must be read back to a file

**SILENT.** [TESTED, under the Fiji launcher's `-batch` with and
without `--headless`, and its `-macro` headless; `ij.ImageJ -batch` not run,
since an error there raises a dialog] With no ImageJ main window
(`IJ.getInstance()` null), `IJ.log` sends each line to `System.out` and keeps no
Log, so `getInfo("log")` returns `""` before and after a `print()`, with no
error; the printed line reached stdout (captured in a second interpreter). A
macro that checks its own Log, or a harness that reads a child's Log, sees
nothing. Write what must be read back with `File.append`.

### A headless process can outlive its macro: decide "finished" from the marker, and kill by process ID

**HANG.**

- **Under `ImageJ-win64.exe` the process does not exit after the macro
  finishes** [OBSERVED, Fiji 2.16]. It lingers holding hundreds of megabytes,
  and repeated launches accumulate: kill it explicitly. A windowless ImageJ
  process is therefore not proof of an orphan; check its start time before
  killing, or a live run gets destroyed.
- **Under the Fiji 2.18 launcher, headless, the process ends only when its last
  thread that is not a daemon has ended** [TESTED, rulebook tests, Fiji 2.18 /
  1.54p, 2026-10-20]. Nothing calls `System.exit` after a headless macro:
  `net.imagej.Main` returns, and the JVM waits for its threads. A macro that
  started a thread from `eval("script")` wrote its last-line marker and stayed
  alive, idle, until killed. So did one whose script left an idle thread pool.
  With the thread a daemon, it exited 0. Under `-batch` it exited 0 with the
  thread still running, because the legacy layer calls `System.exit(0)` after a
  `-batch` macro. Runs that used Bio-Formats and a kept Nashorn engine have also
  outlived their marker, the cause not found [OBSERVED 2026-10-07]. Decide the
  state from three signals together: whether the process is alive, whether the
  log is still growing, and whether the macro wrote its own completion marker.
  Kill by the process ID you started, never by image name: another run may be
  the other `fiji-windows-x64` process.
- **A macro error does the same** [TESTED, as above]: an error after such a
  thread started left the process alive and idle, while an error with no thread
  running exits within seconds. A harness that compiles Groovy helpers through
  `eval("script")` has stayed idle after some errors and exited after others
  [OBSERVED 2026-10-09]. So an error and a slow step look alike: watch the log,
  and read a stall at 0 CPU as an error on the line after the last one logged.
### `exit(message)` is a deliberate end headless, not a death

[TESTED, one run] The message is printed to the console, the macro ends there,
and nothing after it runs. So a harness can tell a deliberate refusal from a
crash by the refusal's own text.

### `runMacro(path, arg)` runs another macro file headless, and an `exit()` inside it ends only that macro

[TESTED once, 2026-10-07] The caller carries on.
`getInfo("macro.filepath")` gives the running file's path headless [TESTED,
2026-10-07].

### `Analyze Particles` runs headless on the Fiji 2.18 launcher

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, `fiji-windows-x64.exe --headless`,
2026-10-20 and 2026-11-07] Three particles, raw-thresholded, gave 3 rows with
`display clear`, and `show=[Count Masks]` on the converted mask made its image.
**On Fiji 2.16, launched as `ImageJ-win64.exe --headless`, it failed silently**
[TESTED on 2.16, five variants: with `display`, with `clear`, with `show=[Count
Masks]`, on a converted mask, and on a raw thresholded image; not re-tested
since]: every one threw a `java.lang.NullPointerException` that was swallowed,
and the command produced neither an image nor results, `nResults` 0. A macro
that guards with `if (nImages == n0)` there sees the guard fire and carries on
with zero objects, which is a legal answer. So whether a headless count works is
a property of the install: confirm it on the one that will run the macro, and
make any guard around it abort rather than return a value.

### Under `-batch`, `Analyze Particles` runs

[TESTED once, 2026-10-08, Fiji 2.18 on Java 21, `fiji-windows-x64.exe -batch
<macro> <argument>`] That launch needs no screen session of its own, but it is
not headless: `java.awt.GraphicsEnvironment.isHeadless` reads `false`. On a
constructed mask of two squares and a disc, `display clear record` gave 3 rows
with the right areas and `XStart`/`YStart`, and `show=Masks` made `Mask of M`
holding exactly the particles in the size range, as 255 under an inverting LUT,
which it has whatever *Black background* says. So a macro that needs the command
can be run unattended this way instead of headless.

### Under the launcher's `-batch`, a splash stays on screen until another window opens; name the main class

[TESTED, Fiji 2.18 / app-launcher 2.3.1 on Java 21,
2026-10-22] The launcher starts `org.scijava.launcher.ClassLauncher`, which
shows a splash unless the JVM is headless, and hides it only when another
window becomes visible. A `-batch` run opens none, so the splash stays for the
whole run. `--no-splash` drops only its picture: a 146 x 14 progress bar stayed
on screen. `fiji-windows-x64.exe --main-class=net.imagej.Main -batch <macro>
<argument>` starts Fiji's main class directly and showed no window at all;
`Skeletonize (2D/3D)`, `Analyze Skeleton (2D/3D)` and `eval("script")` ran
there as under the plain launch. Check what a launch shows with
`java.awt.Window.getWindows()` and `isVisible()` from `eval("script")`.

### Under the launcher's `-batch`, registering macro extensions can end the run

**SILENT.** [TESTED; rulebook tests, Fiji 2.18 / 1.54p on Java 21,
2026-12-29] Under `fiji-windows-x64.exe -batch`,
`run("Bio-Formats Macro Extensions")` ends the macro at that line on some
launches and registers on others. Nothing is shown, and the process exits 0, as
it does after a finished macro. So any code that uses `Ext.` functions, a
Bio-Formats conversion included, can end there, and a run that stops silently
under the launcher's `-batch` is no evidence about the code.

The registration (`Functions.registerExtensions`) needs
`Interpreter.getInstance()` and, when it is null, calls `IJ.error("Macro must be
running to install macro extensions")` and returns [read from the 1.54p class
files]. **The launch decides it, and the macro cannot wait it out**: the value
is null from the macro's first lines to its end, and the registration ends the
run, or it is set throughout, and the registration works. Which one comes
depends on the timing of the launch. On one machine every launch ended there
while the machine was quiet; while it was busy, 4 of 26 launches at a high
priority did, and none of 11 at the normal one. What empties the value is not
known.

Headless, under `ij.ImageJ -batch`, and in a second interpreter a macro builds
from a script, the registration works every time. Run anything that registers
extensions headless, or under `ij.ImageJ -batch` with Fiji's `jars/*` and
`plugins/*` on the classpath.

### `Analyze Skeleton (2D/3D)` writes no rows without an ImageJ instance, and fails silently

**SILENT.** [TESTED; the cause, rulebook tests, Fiji 2.18 / 1.54p,
2026-10-20] Headless, and under `-batch`, which shows no window but is not
headless, it returned 0 rows on skeletons known by construction, with no
exception surfacing to the macro, and still made a correct *Tagged skeleton*
image. With an ImageJ instance (`-macro`, or Fiji started normally) the rows
arrive. So the rows need the instance, not a display. A total accumulated over
`nResults` then comes out as `0`, which is neither the right answer nor an
obviously wrong one: derive the count from something else, and make the guard
abort.

### Under the `-batch` launcher `Analyze Skeleton (2D/3D)` fills no Results table; with `show`, its `Branch information` table fills

**SILENT.** [TESTED, Fiji 2.18] The command runs and the
tagged skeleton is made, but `nResults` stays 0 with no error (previous entry).
With `show` in the options the `Branch information` table fills, and
`Table.get("Branch length", row, "Branch information")` reads it; read lengths
and skeleton IDs there, and junctions and ends from the tagged skeleton (70
junction, 30 end-point voxels). The same macro reads `nResults` in the GUI,
where the table fills. `show` opens the table as a window, one per run when it
is reset rather than closed (`Table.reset`).

To read the same results with no window, in the GUI or under `-batch`, call the
plugin's class with its silent flag through `eval("script")` [TESTED,
AnalyzeSkeleton_ 3.4.2]: `var as = new
Packages.sc.fiji.analyzeSkeleton.AnalyzeSkeleton_(); as.setup('', imp);
as.run(0, false, false, null, true, false);` (`imp` the skeleton's `ImagePlus`,
no pruning, no shortest path, silent), then `as.getGraphs()` (a graph per
skeleton; `getEdges()`, each edge's `getLength()` in calibrated units) and
`as.getResultImage(false)` (the tagged stack, 8-bit, without calibration: copy
it from the input). On five skeletons the branches, the skeletons with a branch
and the tagged stack equalled the command's with `prune=none show`, and the
summed length agreed within 1e-15, and no window opened. Return the numbers as
one string and test it for `""` (the script did not run) and an `ERROR|` prefix.

### `Bio-Formats Windowless Importer` does not run headless, and `run()` returns having opened nothing

**SILENT, then ABORT elsewhere.** [TESTED] It
constructs `loci.plugins.in.MainDialog` on its way to not showing it, and the
verifier rejects the class before a pixel is read:
`VerifyError: Bad type on operand stack`, because `MainDialog.rebuildDialog`
takes an `ij.gui.GenericDialog` where a `java.awt.Container` is wanted. The
"Windowless" in the name means it does not ask, not that it needs no GUI. It
fails loudly on the console and silently in the macro: ImageJ catches the
`VerifyError`, writes the trace to the console, and `run()` returns normally.
The macro walks on and dies at whatever next needs an image, for example a
`getDimensions` four lines later reporting `There are no images open`, which
names a call that was never the problem. The guard is `nImages`:

```
run("Bio-Formats Windowless Importer", "open=[" + p + "] ...");
if (nImages < 1) { /* headless, or the reader refused the file */ }
```

The Bio-Formats macro extensions are unaffected and run headless.

### `Ext.openImagePlus(path)` opens a proprietary format headless

[TESTED: CZI and OIB, 2464x2056 and 1024x1024, identical pixel statistics to the
windowless importer on the same file] It returns a normal image. Prefer it for a
headless pass. Under the launcher's `-batch` it is the other way round: the
windowless importer opens the file, and registering the extensions can end the
run (*Under the launcher's `-batch`, registering macro extensions can end the
run*).

### From a script, `loci.plugins.BF.openImagePlus` runs headless

[TESTED 2026-10-03, CZI, inside `eval("script")` in headless Fiji; the package
name, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20]
`loci.plugins.BF.openImagePlus(options)` with an `ImporterOptions` (`setId`,
`setOpenAllSeries`, `setVirtual`, `setQuiet`, `setStackFormat`
`VIEW_HYPERSTACK`, `setStackOrder` `ORDER_XYCZT`) returns one `ImagePlus` per
series. The package is `loci.plugins.in`, and
`Packages.loci.plugins.in.ImporterOptions` resolves as written, on Nashorn
(Java 21) and on Rhino 1.7.14: `in` is refused only as a name of your own,
`var in = 1;`.

### `is("Batch Mode")` is always `1` headless, and `setBatchMode(false)` still discards hidden images

**SILENT.** [TESTED; `setBatchMode(false)`, rulebook tests, Fiji 2.18 / 1.54p,
2026-10-20] It reads `1` at macro start before any `setBatchMode` call, and
still `1` after an explicit `setBatchMode(false)`, which nonetheless does what
it does with a display: it discards every hidden image but the active one (of
two, the second, active, survived). So a `setBatchMode(false)` taken for a
no-op headless loses images, and the save-and-restore idiom cannot be tested
headless:

```
wasBatch = is("Batch Mode");
setBatchMode(true);
...
if (!wasBatch) setBatchMode(false);   // headless: never runs
```

It always takes the "was already on" path, and a genuine batch-mode leak is
indistinguishable from correct behavior. Confirm any such restore in the GUI.

### `Find Maxima` runs headless, both output forms

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, headless, under `-batch`
and with an ImageJ instance] `output=[Segmented Particles]` creates
`<title> Segmented`, 8-bit, the particles 255 and the lines between them 0.
`output=[Point Selection]` sets a point selection, highest maximum first, that
`getSelectionCoordinates` reads. That pair is the headless-safe way to locate
objects: take the maxima as positions, filter them by value and by mask
membership with `getPixel`, and count them directly.

### These commands are byte-identical to the GUI

[TESTED, by diffing a full test log, GUI against headless] `newImage`, `fill`,
`Gaussian Blur`, `Median`, `Maximum`, `imageCalculator`, `setThreshold`,
`Convert to Mask`, `Watershed`, `setAutoThreshold`, `getHistogram`, `getPixel`,
`setPixel`, `floodFill`, `getStatistics`, `random`, `Create Mask`,
`Create Selection`, `Restore Selection`, `Overlay.activateSelection`.

### These ran headless without an error

[TESTED, 2026-09-16] `setBatchMode("show")` and `setBatchMode("hide")`,
`setLocation` on an image, `Dialog.setLocation`, `wait`, and `Flatten`, which
burned an overlay's stroke and filled disc into its RGB copy.

### `setTool` throws headless

**ABORT.** [TESTED] A `NullPointerException` inside `IJ.setTool`, since there is
no toolbar.

### `getInfo("java.awt.headless")` is `"true"` headless and `"Invalid key"` in the GUI

**SILENT.** [TESTED, both] Not `"false"`. So a macro that restores a tool only
when not headless tests `!= "true"`; a test for `"false"` never passes.

### `roiManager` throws headless, `roiManager("reset")` included

**ABORT.** [TESTED] A `java.awt.HeadlessException`, because even the hidden
batch-mode ROI Manager is built as a window object, though never shown
(*ROI Manager*), and the process exits.

- **Under the launcher's `-batch` it works, and never becomes a window**
  [TESTED, 2026-10-26, `--main-class=net.imagej.Main -batch`]: `run("ROI
  Manager...")`, out of batch mode, leaves `isOpen("ROI Manager")` at 0, and
  `RoiManager.getInstance()` is an instance that is not visible. Code that stops
  when that window is closed stops at once. The manager itself works: `Analyze
  Particles ... add` filled it, and `roiManager("count")` read it.

### A non-blocking dialog cannot run headless, and a plain one needs its options set before `Dialog.create`

**ABORT.** [TESTED, 2026-09-16; the timing, 2026-09-25]
`Dialog.createNonBlocking` stops the macro with `VerifyError: Bad type on
operand stack`, raised in `NonBlockingGenericDialog.windowActivated`, and the
process exits. `Dialog.create` with no macro options stops it with `Cannot
instantiate headless dialog except in macro mode`. The headless dialog is built,
and refuses, inside `Dialog.create` itself, so options set between `create` and
`show` arrive too late and stop the macro on the same message. Set them before
`Dialog.create` and it runs: the macro thread is named `Run$_...`, so
`call("ij.Macro.setOptions", "paint=Cyan brightness=[Two words] discard")`
applies to the next dialog. The options are still set after `Dialog.show`, so
set them again before every dialog. That is how a dialog loop is driven
headless; a macro that uses `Dialog.createNonBlocking` needs `Dialog.create` in
its place to run there.

### Headless, a dialog field reads the option keyed by the first word of its label

**SILENT.** [TESTED, 2026-09-16; the underscore, 2026-09-25] The key is the
first word, lowercased. A choice takes that value, with brackets round spaces,
or its own default when the key is absent. A checkbox reads 1 when its key is
present and 0 when it is not. Two fields whose labels start with the same word
read the same key: `pixel=0.3` filled both `Pixel width` and `Pixel height`. A
label with a leading underscore keys on it: `_Rolling ball radius` read
`_rolling=3`, and a checkbox whose label began `_No` was ticked by the bare key
`_no`.

### A text area ignores its option headless, so `Convolve` applies its default kernel

**SILENT.** [TESTED, 2026-09-25]
`run("Convolve...", "text1=[1 1 1\n1 0 1\n1 1 1\n]")` on a one-pixel impulse
gave 24 at the center and -1 on every pixel out to two away: the dialog's own
default 5 x 5 kernel, not the one passed. No error, no warning, and adding
`normalize` changed nothing. In `net.imagej.patcher.HeadlessGenericDialog`,
`addTextAreas` stores the default text and `getNextText` returns it, never
consulting the macro options that every other field type reads. So any command
whose dialog carries a text area takes its default text headless [TESTED beyond
`Convolve`, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20: headless, a text
selection's `Properties... ` took the name passed and kept its text; under
`-batch` and with an ImageJ instance it took both].

Counting skeleton endpoints with this convolution and a `setThreshold(0.5, 1.5)`
window, a skeleton pixel reads 24 minus its 5 x 5 neighbors under the default
kernel, nowhere near the window, so headless every component has 0 endpoints
and every count built on endpoints is wrong with no error. A headless endpoint
count must come from something else: a `getPixel` count of each skeleton pixel's
8-neighbors is the same rule with no command in the way, and it reproduced the
GUI's counts.

### A dialog listener is called headless, once

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, a dialog built from a
script; read from `net.imagej.patcher.HeadlessGenericDialog`]
`HeadlessGenericDialog.showDialog` resets the field counters, calls the
registered listener's `dialogItemChanged(gd, null)`, and resets them again,
which is what `GenericDialog` does in macro mode. So a plugin that reads its
parameters only in `dialogItemChanged` still gets them. `Gaussian Blur` is one:
it reads its sigma nowhere else, and it is byte-identical to the GUI (above).
Two limits, from the same class:

- **Only the first listener is kept**: `addDialogListener` ignores a second.
- **`getPreviewCheckbox()` returns null**, so a listener that reads the preview
  state throws after reading whatever came before it.

### The `adaptiveThr` plugin kills the JVM headless

**ABORT, and the process dies.** [TESTED, 2026-09-25, Fiji 2.16; not re-run on
2.18, where the plugin was not installed] On real 8-bit cell crops at `from=23`,
and on a synthetic 8-bit image at `from=20` and `from=23` with a gray LUT and a
color LUT, `run("adaptiveThr ", ...)` ended the process with
`EXCEPTION_UNCAUGHT_CXX_EXCEPTION` inside OpenCV's `cvAdaptiveThreshold`.
Nothing reaches the macro: the process is gone, and the JVM writes
`hs_err_pid<N>.log` into its working directory. It runs in the GUI [TESTED]. The cause is not established; the likely one is that its listener
reads the preview checkbox, which is null headless (previous entry) [ASSUMED].
Treat a plugin backed by native code as GUI-only until it has been run headless,
and launch headless runs from a scratch directory.

### `print("\\Clear")` prints the literal text headless

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] There is no Log
window to clear. Harmless, but the text lands in standard output, and a diff
against a GUI log shows it.

### Headless does not write `IJ_Prefs.txt`

**SILENT.** [TESTED] Preferences set with `run("Options...")` or
`run("Conversions...")` apply to the run and do not persist, so a headless run
cannot disturb an interactive install, and cannot rely on one either. Set every
option the macro depends on.

### In a headless JVM, start `net.imagej.Main --headless`, not `ij.ImageJ -batch`

**ABORT.** [TESTED, Fiji 2.18 / 1.54p on Java 21, 2026-10-16]
`ij.ImageJ -batch` with `-Djava.awt.headless=true` dies at the macro's first
`run(...)`: `IJ.run` builds the AWT menu bar and throws `HeadlessException`.
Started straight from `java`, without the launcher, this runs a macro headless:

```
java --add-opens=java.base/java.lang=ALL-UNNAMED -Dscijava.app.unlock-modules=true
     -Dscijava.context.strict=false -Djava.awt.headless=true
     -Dplugins.dir=<Fiji> -Dscijava.app.directory=<Fiji> -cp "<Fiji>/jars/*;<Fiji>/plugins/*"
     org.scijava.launcher.ClassLauncher net.imagej.Main --headless -macro <file> <arg>
```

Without `--add-opens` it fails at startup, `Invalid service:
net.imagej.legacy.LegacyService`; the flags are the launcher's own
(`config/jaunch/fiji.toml`). `print()` reaches standard output [TESTED, rulebook
tests, 2026-10-20]. It ran beside an open GUI ImageJ without reaching it: the
macro ran in its own process and wrote where it was told. With `-Duser.home` and
`-Djava.io.tmpdir` pointed at a scratch folder, its temp folder is that folder
too, and the shared `IJ_Prefs.txt` was not modified.

---

## Running a macro from a script host

A script host is a property of the install: re-verify these entries on any
platform other than the one their tags name.

### `IJ.runMacroFile()` is synchronous and runs the macro on the calling thread

[TESTED, Windows 10, ImageJ 2.16.0/1.54p, Java 8] Not a spawned thread, and not
the EDT unless the caller was already on it. A file the macro wrote is on disk
the instant the call returns, and the macro reads the caller's thread name as
its own.

### A child's `exit()` stops the child and returns to the caller; it does not propagate

[TESTED, Windows 10, ImageJ 2.16.0/1.54p, Java 8] The statement after `exit()`
does not run, the caller carries on, and the round trip takes about 13 ms. So a
long-lived host can run a macro that takes a normal early return without dying
with it. An exiting child does not cost the next launch: a second macro from the
same caller runs to completion, and no state carries across.

### `IJ.runMacroFile()` returns `"[aborted]"` for `exit()` and for an error alike

**SILENT.** [TESTED: `exit()` in one macro, a parse error in another; the caller
ran on after both, and a macro that returns nothing gives `null`] It returns the
macro's `return` value on a normal finish and the literal string `"[aborted]"`
on `exit()`, so a host can tell those from a finish without reading any files,
but not an abort (next entry). It cannot tell why: a deliberate `exit("no
channel count")` and a runtime error are the same value. Report it as "did not
finish"; a host that reports a bail as a crash, or a crash as a clean stop, is
worse.

### An abort (`Interpreter.abort()`, what Escape calls) returns `null`, like a macro that returns nothing

**SILENT.** [TESTED, Fiji 2.18 on Java 21, GUI] `exit()`,
`exit("message")` and a runtime error return `"[aborted]"`; an abort makes
`IJ.runMacroFile` return `null`, as a normal end with no `return` does. A host
cannot tell an abort from a macro that returns nothing.

### `Interpreter.getInstance().done()` is true after every ending

[TESTED, Fiji 2.18 on Java 21, GUI] `Interpreter.getInstance()`, read
inside an `eval("script")` (on the macro's thread), is that macro's interpreter.
Its `done()` reads true after a normal end, `exit()`, `exit("message")` once the
message is answered, an abort, and a runtime error, already while the Macro
Error dialog is still up. A window polling it closed within one 100 ms tick of
each.

### `exit()` inside batch mode does not leak batch mode

[TESTED, Windows 10, ImageJ 2.16.0/1.54p, Java 8] A child that entered batch
mode, opened an image and exited without cleaning up left `isBatchMode()`
false, zero visible images and zero hidden batch images: the interpreter tears
its own batch state down. Batch mode is process-wide, but a host does not need
to reset it between runs.

### `exit("message")` blocks on its dialog

**HANG**, with the ImageJ window; an unattended launch prints the message and
ends (*An unattended run's silence is not success: end every run by writing a
marker*). [TESTED, Windows 10, ImageJ 2.16.0/1.54p, Java 8] 3569 ms against 13
ms for the bare form: the difference is a person answering. **A sequence of
macros cannot be chained there with nobody at the screen if any of them can bail
with a message**, and the commonest exit form in real code is the one that
carries a message.

### `eval("script", …)` runs on the calling macro's thread

[TESTED, Windows 10, ImageJ 2.16.0/1.54p, Java 8] A child macro's `eval`
reported the same thread as the synchronous caller.

### `eval("script", …)` depends on the installation, and a build without an engine returns `""` and carries on

**SILENT.** [TESTED, rulebook tests (a launcher check), ImageJ 1.54p alone on Fiji
2.18's Java 21, 2026-10-20; the message box OBSERVED, one run of ImageJ alone
with its window, 2026-10-20] Whether a script engine is present is a property
of the build: ImageJ alone on Java 15 or later has none. There
`eval("script", …)` and `eval("js", …)` report `Could not find JavaScript
engine` and return `""`, and the macro carries on, however it was started. The
report goes to standard output under `-batch`; with the ImageJ window it is a
modal message that holds the macro until OK, at every call. So a missing engine
reads as a script that returned nothing (*`eval("script")` returns `""` when the
script fails, and the macro carries on*): give every successful path a value of
its own. Reach for the pure-IJM route wherever one exists, and treat any `eval`
as a portability cost paid deliberately.

### The second argument of `IJ.runMacroFile(path, arg)` is the macro's `getArgument()`, and nothing else

[read from the 1.54p class files; the command line TESTED, headless]
`Macro_Runner` hands it to `Interpreter.run(macro, arg)`, which only stores it.
ImageJ's command line, `-macro file arg`, makes the same call, and an argument
holding spaces arrived whole. So a host can hand a macro a path without changing
how it runs.

### A macro started from a Swing callback must go on its own thread

**HANG.** [TESTED, Windows 10, ImageJ 2.16.0/1.54p, Java 8] A macro run directly
in an `actionPerformed` occupies the EDT for its whole duration: a
`javax.swing.Timer` ticker, which fires on the EDT, did not advance a single
tick across a 3024 ms child. Every repaint and every event is frozen meanwhile.
A `waitForUser` or a non-blocking dialog opened by a macro that holds the EDT
could never be answered [ASSUMED].

```
// WRONG - the macro owns the EDT until it finishes
button.addActionListener(... { actionPerformed: function(e) {
    IJ.runMacroFile(path, "");
}});

// RIGHT - the callback returns immediately, the macro runs beside it
button.addActionListener(... { actionPerformed: function(e) {
    new java.lang.Thread(new java.lang.Runnable({ run: function() {
        IJ.runMacroFile(path, "");
    }})).start();
}});
```

On a background thread a blocking macro works normally: `waitForUser` opened,
accepted a click, and the macro ran past it, while the ticker kept climbing.

### A script-host window is a Swing window, with Swing's rules

Each rule here is ordinary Swing, which a script host makes easy to get wrong in
a way that looks like it worked.

#### `<div style='width:Npx'>` wraps the text and still reports a wider preferred width

**SILENT.** [TESTED, a window driven from a `.js` file in Fiji, Java 8] Swing's
HTML is 3.2 with partial CSS. `width` on a `div` wraps the content to that
width, and the view still reports a preferred width well past it. A `JButton`
whose content was given 252 px:

| markup | preferred width |
|---|---|
| no constraint | 510 px |
| `<div style='width:252px'>` | **357 px**, wrapped |
| `<table width=252 cellpadding=0 cellspacing=0>` | **282 px** = 252 + margins |

The div looks right on screen, since the text wraps where asked, while the
container adds up inflated preferred widths: in a `JScrollPane` it grows a
horizontal scrollbar over content with nothing to scroll sideways, and clips
whatever sits at the right-hand end of the widest row. **Use the table form for
any fixed-width HTML label.** A border is outside the HTML view and adds to it:
a label with a 2 px left inset needs `table width = column - 2`. Two pixels is
enough to put a panel back over its viewport.

#### Take the width from `scrollPane.getViewport().getWidth()`, not from the frame

[TESTED, a window driven from a `.js` file in Fiji, Java 8] Frame width minus an
estimate of borders, insets and scrollbar is wrong by a few pixels, and a few
pixels is the whole margin. The viewport's width already accounts for all of
it. Read it at render time, after the window is realised.

#### Swing HTML cannot express "as wide as my parent", so a resize has to rebuild

[TESTED, a window driven from a `.js` file in Fiji, Java 8] The widths above are
pixel counts baked in when the screen was built. Rebuild on `componentResized`,
guarded on a real change of several pixels: a drag fires a stream of events,
and rebuilding per pixel shows as flicker.

#### A `.js` script is not on the event dispatch thread: build and first render go in `SwingUtilities.invokeLater`

**SILENT.** [TESTED, a window driven from a `.js` file in Fiji, Java 8] A `.js`
file runs on `SciJava-<id>-Thread-N`, with `isEventDispatchThread()` **false**.
Swing components may only be touched from the EDT, so building a window and
rendering into it directly from the script is a violation from the first line.
It appears to work while there is one writer: the script draws the first screen,
and every later screen comes from a button callback, already on the EDT. Add a
resize listener, a timer, or any other EDT-side trigger, and two threads
interleave `removeAll()` and `add()` on the same panel: **every component in the
window was drawn twice**. Wrap the build and the first render in
`SwingUtilities.invokeLater`, and anything reading `UIManager` with them. A
component-count assertion (render twice, assert the child count is unchanged)
catches it.

#### Shown on the event thread, `setVisible(true)` queues `componentResized`, so it runs after the code that showed the window

[TESTED, rulebook tests, Fiji 2.18 / 1.54p on Java 21, 2026-10-20] Shown on the
event dispatch thread, a frame's `componentResized` had not run on the line
after `setVisible(true)`, and had 300 ms later: the event is queued, and runs
once the code that showed the window returns. Shown from any other thread, which
the entry above forbids, it runs on the event thread alongside that code
[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20: it ran about 50-60 ms after
`setVisible`, while that code still ran]. Either way the listener can run before
a first render queued after `setVisible`, so write it to do nothing until the
first render has filled what it reads.

#### `setFocusableWindowState(false)` and `setAutoRequestFocus(false)` keep a frame off the keyboard

[TESTED, Fiji 2.18 on Java 21, in the GUI] Such a frame,
repainting ten times a second beside a running macro, gained the focus 0 times
while a GenericDialog, a `waitForUser`, another script frame and the dialog of
`exit("message")` each opened and kept it. For a status window beside a macro's
dialogs; never for a window with buttons, which then cannot be answered from the
keyboard.

#### `button.doClick()` presses a window's buttons without a screen, for a test

[TESTED, ImageJ 1.54p, `ij.ImageJ -batch` on Java 21, through `eval("script")`,
2026-10-12] Under `-batch` (not headless: `isHeadless` reads false) a `JFrame`
can be built and never shown, and `button.doClick()` runs its `ActionListener`s
at once, on the calling thread, so the state they leave (a step, a display range
set on an `ImagePlus` in batch mode, an enabled flag) can be read on the next
line. It tests the listeners' logic only: it builds and presses off the event
dispatch thread, which *A `.js` script is not on the event dispatch thread*
forbids for a real window, and it shows nothing about layout or painting.

#### A combo box is sized and drawn closed from its renderer at index -1

[TESTED, a renderer driven from script: Rhino 1.7.14 and Nashorn on Java 21
under the default look and feel, and Fiji 2.18 headless under FlatLaf Light,
2026-10-28] The box asks its renderer for every entry at index `-1` to size
itself, and for the chosen entry at `-1` to draw itself closed; the open list
asks at each entry's own index. A renderer that added a 72 px picture and a
second line only at index 0 and up left the closed box exactly as large as
without them (165 × 27 px default, 173 × 24 px FlatLaf), with list rows
74 to 76 px tall. So the open list can carry what the closed box should not.

- **Set back at `-1` whatever the list's rows set.** A renderer returns one
  component for every cell, and `BasicComboBoxRenderer` sets its text on each
  call but its icon only when the entry is itself an icon [read from its
  source], so an icon left from a list row would be drawn in the closed box.
- **Read each cell before rendering the next** in a test: the component an
  earlier call returned now shows the later cell [TESTED: a check read a row's
  text after rendering another and saw the other's].

#### A combo box's open list is as wide as the box

[ASSUMED, read from the JDK's `BasicComboPopup` and `JPopupMenu` source; the
listener's logic TESTED, both engines, 2026-10-28; never watched on screen]
`BasicComboPopup.show()` fires the box's `popupMenuWillBecomeVisible`, then
sizes its scroll pane to the box's width, then shows the popup;
`JPopupMenu.setVisible(true)` fires the popup's own listeners and only then
makes the window from its preferred size. So entries wider than the box are
cut off at its edge, and widening the list from a listener on the box is undone
before it is seen. **Widen it from a `PopupMenuListener` on the popup itself**
(`box.getUI().getAccessibleChild(box, 0)`, a `JPopupMenu` holding a
`JScrollPane` under both the default look and feel and FlatLaf): set the scroll
pane's preferred, minimum and maximum size to the list's preferred width plus
the pane's insets. Called as `setVisible` calls it, such a listener widened an
89 px box's list to 190 px, and a second call changed nothing.

#### A popup never shown reads as invisible, and printing its parent skips it

[TESTED, Fiji 2.18 headless, FlatLaf Light, 2026-10-28] `JPopupMenu.isVisible()`
is true only while the popup is up, so a combo box's popup added to a panel
printed offscreen painted nothing. Size it, lay it out (`doLayout` down the
tree), and print it on its own: `popup.printAll(g.create(x, y, w, h))`.

### A dialog a macro cannot build, built from script inside the macro

[TESTED, in the GUI, 2026-10-02; the script's logic also run on both
engines in their shells. ImageJ 1.54p.] `eval("script", code)` runs on the
macro's own thread, and a script that builds an
`ij.gui.NonBlockingGenericDialog` and calls `showDialog()` there **holds the
macro until OK or Cancel**, as `Dialog.createNonBlocking` does, while the image
window **stays usable**: the channel slider scrolls and the image zooms with the
dialog up. The script returns its answers as one string.

- **Anything the macro language lacks can go in.** A row per item, a box grayed
  until another is ticked, a radio group, a choice that recolors the image the
  moment it changes: listeners attached by the script run on the event thread
  while the macro waits, and they can change the open image directly
  (`setChannelLut`, `setDisplayRange`, `updateAndDraw`).
- **A fixed picture does not need it.** `Dialog.addImage` puts one in an
  ordinary macro dialog (*Dialogs*). A picture that changes with a setting, or
  one shown without saving it to a file first, does need the script.
- **Swing works inside it.** A Swing `JPanel` added to an AWT `Panel`, and that
  panel added with `gd.addPanel`, sits in the dialog with the ordinary fields
  above and below it (`addChoice`, `addMessage`), and `getNextChoice` reads those
  fields as usual.
- **`Macro.setOptions` cannot answer it.** A recorded or scripted option string
  reaches the dialog's own fields, never a script's components, so a headless
  harness needs a scripted answer passed in by hand. In headless mode the dialog
  cannot be built at all; check `GraphicsEnvironment.isHeadless()` first.

- **A `GenericDialog` always has OK.** To replace OK and Cancel with buttons of
  its own, a script builds a modeless Swing `JDialog` instead, shows it with
  `SwingUtilities.invokeAndWait`, and parks the macro's thread on a
  `CountDownLatch` the buttons and the window's close release. The image stays
  usable under it, as under the ImageJ dialog [TESTED, rulebook tests, Fiji 2.18 /
  1.54p, 2026-10-20]: with the macro's thread parked, the event thread ran, the
  image window was not blocked, and a wheel event stepped its slice.

### AWT components do not paint offscreen; Swing ones do

**SILENT.** [TESTED, 2026-10-02, Nashorn shell, not headless] `printAll` into a
`BufferedImage` of a packed but never-shown `GenericDialog` gave a solid black
picture, native checkboxes and all; the same layout built from Swing components
painted correctly. So a screenshot of a script-built table can be taken without
showing it, but a picture of an ordinary ImageJ dialog cannot.

### `dispatchEvent` delivers a key event to its own component, focused or not; a posted one goes to the focus owner

[TESTED, rulebook tests, Fiji 2.18 / Java 21, 2026-10-20]
`component.dispatchEvent(keyEvent)` passes the event through the focus manager,
which keeps it on its own component unless it was posted, so the component's key
listeners get it whether or not it has keyboard focus: a canvas in a window that
could never take focus heard it. That is how to drive a key handler unattended.
Two things stop it. A component that is not showing, not focusable or not
enabled gets nothing: canvases beside it, one set `setFocusable(false)` and one
`setEnabled(false)`, heard nothing; for one of those, call each of its
`getKeyListeners()` in order, as AWT does. An event posted with
`EventQueue.postEvent` goes to whatever has keyboard focus, which a test does
not control, and with no window focused it goes nowhere.

### Every `eval("script")` starts from nothing, so a long script keeps its own engine

[TESTED, headless Fiji, ImageJ 1.54p, Java 8 (Nashorn), 2026-10-03] **Each call
gets a fresh engine.** Nothing a call defines survives into the next, so a macro
that calls into a large script file per image re-evaluates the whole file every
time, and every loop in it runs cold. On a 100 KB script: about 0.5 to 0.7 s to
evaluate it alone (1.8 s the first time), and one 5-megapixel
per-pixel pass 2.8 s in a fresh call against 0.7 s once the same engine had run
it a few times.

**Keep one engine in ImageJ's object store.** `IJ.setProperty(key, object)`
holds any Java object for the session, `IJ.getProperty(key)` returns it to a
later call, and `IJ.setProperty(key, null)` lets it go (it returned null
afterwards). The first call makes an engine with
`new javax.script.ScriptEngineManager().getEngineByName("nashorn")`, evaluates
the files into it once and stores it; every later call passes it only the
function call, as a string. One channel of one image took 4.9 s in a fresh call;
with a kept engine, two channels took 1.1 to 1.6 s an image after the first.

- **Name the stored engine by the files' sizes and modification times**, or an
  edited file keeps running as it was until ImageJ restarts.
- **Catch inside the call.** An exception thrown from the stored engine surfaces
  through `eval("script")`, uncaught, as an empty string (*`eval("script")`
  returns `""` when the script fails*, below); returning `"ERROR|" + e` from a
  `try` keeps it a value the macro can test.
- **Java objects cache across calls; script objects do not need to.** Images
  read once can stay in the same store, or in a `HashMap` kept there.
- **Without Nashorn** (Java 15 or later with no Nashorn jar), `getEngineByName`
  returns null: evaluate the files in the call itself, slower and otherwise the
  same.
- **Make the kept engine as `eval("script")` makes its own** [TESTED,
  Fiji 2.18 on Java 21, `-batch`; read from the 1.54p bytecode of
  `Macro_Runner.runJavaScript` and `JavaScriptEvaluator`]: each eval is `new
  ScriptEngineManager().getEngineByName("ECMAScript")` running
  `load("nashorn:mozilla_compat.js");` + `Editor.getJSPrefix("")` + the code (no
  `'use strict'`). Built that way from inside one eval, kept, and handed only
  the call afterwards, a 264 KB script that builds a window painted 47 pictures
  byte for byte the same as 47 fresh evals, at 0.11 s a picture against 0.58 s
  (the first, building the engine, 1.3 s). Key it on the source's `length()` and
  `hashCode()`, passed in a system property, so the macro need not hash the
  text.

### What an `eval("script")` builds outlives it: a window, a `javax.swing.Timer`, and the functions they call

[TESTED, Fiji 2.18 on Java 21, in the GUI, Nashorn and Rhino alike]
A frame built in one `eval("script")` (on the event thread, through
`invokeAndWait`) stays up after the eval returns, and its timer keeps firing on
the event thread every 100 ms, calling the script's own functions, for as long
as the macro runs: through 32-bit blurs in batch mode, a pixel loop, and a modal
dialog the macro is blocked in. Kept in ImageJ's object store (`IJ.setProperty`,
a `java.util.HashMap` holding the frame and the timer), it can be found and
changed by a later eval.

**So a window can follow a macro without an eval per update**: the macro writes
a system property with `call("java.lang.System.setProperty", k, v)`, about
20 us a call (3000 in 67 ms), and the timer reads it. A state reached the
window 20 ms after it was posted on average, 89 ms at worst, with a 100 ms
timer. Hold the window's state in Java collections, not script arrays: a script
array stored in a `HashMap` comes back as something else on Nashorn.

**A later eval can call the first one's functions on the macro's thread**
[TESTED, headless Fiji 2.18 on Java 21, Nashorn, 2026-11-03]: a
`java.util.function.Consumer` made in one eval (`new
java.util.function.Consumer({ accept: function(json) { ... } })`), kept in a
`HashMap` in the object store, and called from a later eval with a JSON string
ran on that eval's thread (`Run$_mainMacro$`) with the first eval's script
state intact: an array it pushed to kept both calls' values. Pass the later
eval's data as text (`JSON.stringify`) rather than its script objects.

### Fiji's version is its app class's, found by name; `getVersion()` answers ImageJ's

[TESTED, Fiji 2.18, `-batch`, 2026-10-26] In Fiji, `getVersion()` returns
`2.18.0/1.54p`, ImageJ 2's and ImageJ 1's, and the Fiji release is neither. Its
version is its app plugin's, from the jar's manifest:
`org.scijava.util.VersionUtils.getVersion(java.lang.Class.forName('sc.fiji.app.FijiApp'))`
in an `eval("script")` gave `2.18.1-SNAPSHOT-<commit hash>`. **The same class
reached as `Packages.sc.fiji.app.FijiApp` gave `""`**, the script failing
silently (*`eval("script")` returns `""` when the script fails*);
`Packages.net.imagej.ImageJ` failed the same way, and by name gave `2.18.0`.

### `getInfo("version")` reads an image property, and aborts when no image is open

**ABORT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, headless and in
the GUI] A key with no dot that `getInfo` does not know is looked up on the
active image, in its `Info` lines (`version: 7` gives `7`). With no image open
the macro stops with `There are no images open`, headless and in the GUI alike.
With an image open, `getInfo("version")` returns `""`, or that image's own
`version` line. `getVersion()` gives the version, with or without an image.

### `eval("script")` returns `""` when the script fails, and the macro carries on

**SILENT.** [TESTED, ImageJ 1.54p, `ij.ImageJ -batch` on Fiji 2.18's Java 21,
Nashorn, 2026-10-12; the GUI not run; where the error goes, rulebook tests, Fiji
2.18 / 1.54p, 2026-10-20] `r = eval("script", code);`, then the next line:

| the script | `r` | the macro |
|---|---|---|
| `'ok ' + (1 + 2);` (control) | `ok 3` | carries on |
| a syntax error (an unterminated string) | `""` | **carries on** |
| `throw new Error('boom');` | `""` | **carries on** |
| `null.foo;` (a TypeError) | `""` | **carries on** |
| a last value of `undefined` | `""` | carries on |

**A failed script and one that returned nothing are the same value.** The error
goes to `IJ.log`: with an ImageJ instance to the Log, where `getInfo("log")`
can find it, and without one to standard output, which under the Fiji launcher
reaches a redirect only from bash (*Headless*). A caller that tests
`r == ""`, or treats `""` as "nothing to do", takes a broken script for a quiet
one. **Give every successful path a value of its own**, and wrap the body in
`try { ... } catch (e) { return "ERROR|" + e; }` inside a function the script
calls, so a failure is a value that names itself.

- **A `\n` inside the script's own quotes breaks it.** The macro turns `\n`
  into a real line break before the script is read, so `"x.split('\n');"` holds
  an unterminated string and the call returns `""`. Write `'\\n'`. The lint
  reports it (`script-newline`).
- **The column in the message is offset on line 1.** ImageJ prepends its
  imports (`load("nashorn:mozilla_compat.js");importPackage(Packages.ij);...`,
  about 700 characters, on the script's first line, with no line break), so
  `<eval>:1:709` points near column 9 of your first line (where the
  unterminated string's quote was). The offset is not exact: a `throw` at
  column 1 was reported at 696. Line numbers are not shifted, and the message
  quotes the line.

### Which JavaScript engine answers is not fixed

[TESTED, rulebook tests, Fiji 2.18 / 1.54p on Java 21, 2026-10-20] Fiji has two
engines among its jars: Rhino (`rhino-1.7.14.jar`) and Nashorn, which Java 8 has
built in and Fiji 2.18 ships (`nashorn-core-15.6.jar`). **Nashorn** answered
`eval("script")` and ran `.js` files: the presence of the Rhino jar does not
decide it.

**Write to the ES5 floor regardless.** Nashorn left the JDK in Java 15, so a
host without that jar may answer with Rhino, or, ImageJ alone, with nothing.
`Packages.java.…`
fully-qualified, object-literal interface adapters (`new Runnable({run: …})`),
`var` only: no `let`/`const`, no arrow functions, no `Java.type`.

**The floor is the intersection of the engines, not the older one.** Rhino is
the older engine, and the more permissive one about inherited constants (the
next entry), so code written to Rhino alone breaks on Nashorn. Syntax that
parses on both is not the same as API that resolves on both; the entries below
are about the second.

#### Read a constant off the type that declares it, never off a class that only inherits it

**SILENT.** [TESTED, Rhino 1.7.14 and Nashorn on Java 8, same expression, both
engines] `DISPOSE_ON_CLOSE` is declared on the `WindowConstants` **interface**,
which `JFrame` implements. The two engines disagree about whether that counts:

| expression | Rhino | Nashorn |
|---|---|---|
| `JFrame.DISPOSE_ON_CLOSE` | `2` | **`undefined`** |
| `WindowConstants.DISPOSE_ON_CLOSE` | `2` | `2` |

**`undefined` reaches an `int` parameter as `0`.** `0` is
`DO_NOTHING_ON_CLOSE`, so `setDefaultCloseOperation(JFrame.DISPOSE_ON_CLOSE)`
produces a window whose close button does nothing: no error, no warning, and it
compiles clean on both engines. Any interface constant read through an
implementing class is a silent `0`/`null` on one engine and correct on the
other. A one-screen audit that reads every constant a file uses and asserts none
is `undefined` catches the whole class at once: run it under **both** engines,
with a control that *is* inherited-only, or it cannot tell a clean result from
an audit that is not looking.

#### A Java method named by a reserved word can be called dotted: `f.delete()`

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, Nashorn 15.6 and Rhino 1.7.14,
2026-10-20; also Java 8u441's built-in Nashorn] `java.io.File.delete()` is named
by a JavaScript reserved word. ES5 allows any name after a dot, and every engine
tried calls `f.delete()` and deletes the file; `f["delete"]()` works on all of
them too. A dotted call that did not run was seen once, on an older Java 8
Nashorn [OBSERVED, not reproduced]: in code that must run on an engine not
listed here, the bracket form costs nothing. `Packages.loci.plugins.in`
resolves dotted on both (*Headless*).

#### Where an `int` and a `float` overload share an arity, Rhino calls the `float` one

**ABORT, or SILENT.** [TESTED, Rhino 1.7.14 and Nashorn on Java 8, the same file
in each engine's shell, headless] A JavaScript number is a double, and the two
engines rank the Java types it could become differently.
`new java.awt.Color(0, 90, 0)` is `Color(int, int, int)` on Nashorn. On Rhino it
is `Color(float, float, float)`, which takes 0 to 1, and it threw
`Color parameter outside of expected range: Green`. Numbers a float overload
accepts are wrong silently. **Before calling a Java method with numbers from
script, list its overloads at that arity.** Where an `int` and a `float` version
both exist, call something that has only one.

- **Nashorn refuses a call that mixes the two** [TESTED, Fiji 2.18 on
  Java 21]: `g.drawString(s, 12, top + rh * i + 16)` threw
  `NoSuchMethodException: Can't unambiguously select between fixed arity
  signatures [(String, float, float), (String, int, int)]`, for argument types
  `Integer, Double`: the literal arrives as an `Integer`, the sum as a `Double`.
  Inside an `invokeAndWait` it surfaced only as an `InvocationTargetException`.
  Rhino ran the same line. **`x | 0` makes every coordinate an int32**, which
  both engines pass to the `int` overload.

#### A 16-bit gray level written into a `short[]` throws on Rhino and wraps on Nashorn

**ABORT on Rhino, SILENT on Nashorn.** [TESTED, Rhino 1.7.14 `-opt 9` and
Nashorn on Java 8, each engine's shell, writing into a `ShortProcessor`'s and a
`ByteProcessor`'s pixel array]

| stored | Nashorn | Rhino |
|---|---|---|
| `40000` into `short[]` | `-25536` (the right bits) | **throws** `Cannot convert 40000 to java.lang.Short` |
| `-25536` into `short[]` | `-25536` | `-25536` |
| `70000` into `short[]` | **`4464`, silently** | throws |
| `200` into `byte[]` | `-56` (the right bits) | throws |

**Store the signed value with the same bits** (`v >= 32768 ? v - 65536 : v`,
and 128/256 for a byte), and clamp to the bit depth first. Code that stores the
unsigned gray level works on Nashorn and dies on the first bright pixel on
Rhino; code that skips the clamp is silently wrong on Nashorn.

#### A `null` argument can make a constructor ambiguous

**ABORT.** [TESTED, Nashorn, Java 8; Rhino not tried] `new JDialog(owner,
"title", true)` with `owner` null threw `Can't unambiguously select between
fixed arity signatures`: `(Frame, String, boolean)`, `(Dialog, String, boolean)`
and `(Window, String, boolean)` all accept a null. `IJ.getInstance()` is null
outside a running ImageJ (a test shell, headless), so a dialog owned by it works
in Fiji and breaks under test. **Construct without the argument and set the rest
after** (`new JDialog()`, `setTitle`, `setModal`).

#### `JLayeredPane.add(c, JLayeredPane.PALETTE_LAYER)` puts `c` on layer 0 under Nashorn, and on 100 under Rhino

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, Nashorn 15.6 and Rhino
1.7.14, 2026-10-20] Two labels added to a
`JLayeredPane`, then a third with `add(label, JLayeredPane.PALETTE_LAYER)`:
under Nashorn `getLayer` read **0** and `getIndexOf` 2, with no error. A
component meant to float over a picture lands beside it on the picture's own
layer, and which one paints on top is left to chance. Nashorn hands the
`Integer` field over as a number (`typeof` is `number`) and calls
`add(Component, int)`, even for `Integer.valueOf(100)`: 100 is read as a
position, which `JLayeredPane` brings into range instead of throwing (a
`JPanel` throws `illegal component position`), and the layer stays 0. Rhino
keeps the field a Java `Integer` (`typeof` is `object`) and calls
`add(Component, Object)`, which sets the layer. Naming the overload,
`pane["add(java.awt.Component,java.lang.Object)"](c, JLayeredPane.PALETTE_LAYER)`,
gives 100 on both; with a bare `100` it gives 100 on Nashorn and 0 on Rhino,
which passes a `Double`, and the pane takes a layer only from an `Integer`.

**Set the layer, then add with no second argument**:
`pane.setLayer(c, 100); pane.add(c);` gave layer 100. `setLayer(Component, int)`
has one overload at that arity; `add` with two arguments has several.

#### Array type and function length decide script speed

[TESTED, Nashorn and Rhino 1.7.14 `-opt 9` shells, Java 8, 2026-10-02] 15
million multiply-adds over 688,000 values:

| array | Nashorn | Rhino |
|---|---|---|
| plain JavaScript array | **6.5 s** | 0.6 s |
| `Float64Array` | 0.4 s | 0.8 s |
| Java `double[]` | 0.3 s | **4.2 s** |

**`Float64Array` is the only type fast on both.** On 128 x 128 arrays plain
arrays were fine on Nashorn; the cost appears with size.

- **"Fast" is still script speed**: per-pixel work that must beat an ImageJ
  command needs compiled code (*Compiled speed from a macro, with nothing to
  install*).
- **On Nashorn a long function is slower than the same work split into small
  ones, and stays slow once it has seen two types for one argument.** One
  42-image pass: 25.9 s as one long function, 20.4 s split into helpers,
  identical output; the long version 29.6 s fresh and 70.3 s after one call
  with a number and one with an array for the same argument. Give each helper
  one job and one kind of input.

#### On Nashorn, an object of more than 511 keys built again with the same keys loses keys when each is looked up before it is set

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, Nashorn 15.6 under
`eval("script")` and Rhino 1.7.14 from the same eval, 2026-12-03, each case in
a fresh engine, 12 runs; and in a Nashorn shell, 30 fresh engines a case, which
gave the counts] In one engine, once an object has been built with more than
511 string keys, a later object built with the same keys in the same order,
each looked up before it is set, goes wrong from the 512th key set, with no
error. 600 keys, built 20 times:

| before each set | Nashorn | Rhino |
|---|---|---|
| read it, `if (o[k] !== undefined)`, or test it, `if (o[k])` | **wrong**: 17 to 19 of the 19 builds after the first | right |
| `o.hasOwnProperty(k)` | **wrong**, the same | right |
| `Object.prototype.hasOwnProperty.call(o, k)`, `k in o`, or nothing | right | right |
| read it, with number keys or numeric-string keys (`1`, `"1"`) | right | right |
| read it, 511 keys | right | right |
| read it, the keys in a new order each build | right | right |
| a `java.util.HashMap`, `containsKey(k)` then `put(k, v)` | right | right |

- **Each wrong build loses one key more than the build before.** On the
  *n*th, the 512th to the (511 + *n*)th key set are found before they are
  set, all read the value of the key set after them, and `for…in` comes up
  *n* short: 76 of 600 keys lost by the 120th build.
- **It comes and goes.** Now and then a build is right and the count starts
  again at one key: a garbage collection between two builds clears it (a
  `System.gc()` before each build kept 200 builds of 200 right). How much a
  run loses, and whether it shows at all, depends on when the JVM collects,
  so a test that passes once proves little, and a collection is not a fix.
  At 5,000 keys 2 builds of 8 went wrong, one key each, and the 512th key
  read `undefined`.
- **The first build is right**, so a test that builds the table once passes.
  The second may be built at another line of the script. A new key order is
  right the first time and wrong from its second build, at its own 512th key
  set. `Object.create(null)` fails the same way as `{}`.
- **A first build that only sets keys does not protect the builds after
  it**: read before each set, 4 of 30 engines still went wrong, from the 7th
  to the 19th build.
- **A fresh engine starts clean.** One build per `eval("script")` is safe,
  and a kept engine (*Every `eval("script")` starts from nothing*) that builds
  such a table per file meets it on the second file.
- **Hold a table that can pass 511 keys in a `java.util.HashMap`**, with
  strings and numbers in it, not script arrays (*What an `eval("script")`
  builds outlives it*).

```
var T = {};                                         // SILENT past 511 keys, built again
if (T[key] === undefined) order.push(key); T[key] = value;
var T = new java.util.HashMap();                    // right on both engines
if (!T.containsKey(key)) order.push(key); T.put(key, value);
```

---

## Performance

Every entry here is SLOW unless it says otherwise.
### In a macro loop, a test that skips a `getPixel` costs more than the `getPixel`

[TESTED] A box read that fetched every pixel, against one that tested each
pixel's distance first and fetched only those inside an annulus (about a third
of the box): the guarded version was 63% and 118% **slower** (1158 against
1889 ms for 195 maxima x 2601 px; 317 against 691 ms for 600 maxima x 441 px).
Two multiplies and two comparisons per pixel cost more than the `getPixel` they
avoided: every operator is an interpreter dispatch, and `getPixel` is one call
into Java.

**For work as cheap as a `getPixel`, the cost is the iteration, not what is
inside it.** Such a loop gets faster only by iterating fewer times. A test that
skips a whole command does pay (*Ordering tests cheap to expensive is worth
2.55×, when the cheap test rejects most candidates*). Shrink the bounds: a paint
loop cut from a 51x51 box to the 35x35 sub-box its radius could reach visits
2.1x fewer pixels, pixel-identical by XOR.

`&&` does not short-circuit (*The parser*), so a guard written as
`if (cheap && expensive)` pays for both every time. Nested `if`s skip the second
operand, but the loop still runs: nesting recovers the read, never the
iteration.

### `Overlay.activateSelection(i)` addresses objects 3.2× faster than `roiManager("select", i)`

[TESTED, 300 objects × 20 sweeps, best of 3; ratios only, absolute times are
machine-specific] `makeRectangle` from coordinates is 2.5× faster than the
manager, and the overlay beats it too. That is with the ROI Manager's window
open; with no window, in batch mode, the overlay and the manager are as fast.

### One histogram of a label image times a mask counts every component at once: 439×

[TESTED] Multiply a Count Masks label image by a 0/1 mask so every marked pixel
carries its component id, then take **one** histogram of the product:
per-component counts for all components in a single pass. At 1,268 labels, one
`getHistogram` per label took 439 ms and one for all 1 ms, with the same totals.

### Ordering tests cheap to expensive is worth 2.55×, when the cheap test rejects most candidates

[TESTED] Over 300 objects, a mean first, and a blurred `Duplicate` only for the
one in five it let through, ran 2.55× faster than both for every object.

- **A Dice threshold is often decided by the two counts alone** [TESTED]: Dice is at most
  2 min(|A|, |B|) / (|A| + |B|), so two masks more than about 2% apart in
  voxels cannot reach 0.99, and need no `imageCalculator` at all. In
  floating point the bound holds exactly (both are integers over the same
  sum). Keep the counts from where the masks were made rather than counting
  again.

### `Analyze Particles` as a size gate costs per object, so a mask full of specks is its worst case

[TESTED, GUI: 1.3-2.9 Mpx binary masks, best of 3,
`size=<min>-Infinity show=Masks`; GUI and headless, 2026-10-05:
2464 x 2056 masks from a real image, the command run as
`size=0-<N-1> pixel show=Masks` then `Grays`, threshold, `Convert to Mask` and
`imageCalculator("Subtract")` on the source] The command traces, measures and
draws every particle it finds, so its cost follows the object count, not the
pixel count:

| mask | objects | the command |
|---|---|---|
| 1.3-2.9 Mpx | 150-275 | 24-90 ms |
| cell-like, 5 Mpx, with the subtract tail | 433-1,221 | 80-87 ms |
| speckle from a raw threshold, 5 Mpx, with the subtract tail | 168,000-259,000 | **876-933 ms** |

#### At a few hundred objects nothing a script can reach beats the command

[TESTED]

| route | speed, the command's as 1 | pixel-identical? |
|---|---|---|
| the same `ParticleAnalyzer` class, built from `eval("script", ...)` | x0.14 to x0.43 | yes, 8-connected only: *Counting and the Results table* |
| MorphoLibJ `componentsLabeling(ip, 8, 32)` + `LabelImages.areaOpening`, from script | x0.08 to x0.18 | yes |
| MorphoLibJ `run("Size Opening 2D/3D", "min=N")` | x0.20 to x0.36 | **no**: *Plugins* |
| `show=[Count Masks]` + one 65536-bin histogram, which prices every cutoff at once | x0.48 to x0.66 | - |

#### An `eval("script")` per gate has lost before it starts

[TESTED, headless, 10 calls] One `eval("script", "'x'")` costs
**230-440 ms** before it does anything; the script routes lose to that overhead.
The figure is the machine's, not the language's, and the ranking held on both
machines measured:

- [TESTED once, 2026-10-07] On a second, faster machine, Fiji 2.18 / Java 21,
  the same bare eval was **100 ms**, a mean of 20 headless. Whole script files
  sent in as a call took 70-190 ms there.
- In the GUI on the slower machine, small window evals were **39-98 ms**, best
  of 5.
- A bare `call()` was **0.0045-0.01 ms** on both.

#### A compiled labeler reached without an eval beats the command at every object count measured

[TESTED, GUI, 11/11 pixel-identical to the command] 39-47 ms against
80-87 on the cell-like masks, 81-180 ms against 876-933 on the speckle masks, in
place on the mask, so the subtract tail goes too. It also runs headless, where
the command failed on Fiji 2.16 (*`Analyze Particles` runs headless on the Fiji
2.18 launcher*). How to build one: *Compiled speed from a macro, with nothing to
install*, below.

#### Many size cutoffs cost one labeling, not many gates

[TESTED] The `show=[Count Masks]` route's pixel counts predicted the
gated mask's pixel count exactly at every cutoff tried, for about the cost of
two gates.

### Compiled speed from a macro, with nothing to install

The entries here are [TESTED, 2026-10-05, Fiji 1.54p on Java 8
(Groovy 4.0.23 bundled), headless and GUI; absolute times from an x64 JVM under
emulation on ARM] unless they carry a tag of their own.

#### A script engine cannot do per-pixel work faster than ImageJ's own classes

[TESTED] A bare read loop over 5 Mpx took 250-500 ms on Nashorn,
typed arrays included (about 50-100 ns an element), where `System.arraycopy` of
the same array took 1 ms. Any pass a script makes over the pixels costs more
than the Java command it would replace.

#### Groovy, which Fiji ships, compiles to bytecode from one `eval("script")` per session

[TESTED]

```
var cls = new Packages.groovy.lang.GroovyClassLoader(Packages.ij.IJ.getClassLoader()).parseClass(src);
Packages.ij.IJ.setProperty(key, cls);                          // the class, for later calls
Packages.ij.IJ.setProperty(objKey, cls.newInstance());         // one instance to call
```

The first compile took 5-10 s; later ones in the same session about 1 s. Key the
kept class by the source file's size and modification time, so an edited file
compiles afresh. Ahead of time works too: `java -cp
groovy-4.0.23.jar;ij-1.54p.jar org.codehaus.groovy.tools.FileSystemCompiler -d
out X.groovy` gives a `.class` that needs only the Groovy runtime.

#### Under `@CompileStatic`, Groovy 4 still indexes arrays through `INVOKEDYNAMIC`

[TESTED] Every `a[i]` read or write compiles to an `INVOKEDYNAMIC`
bound by `IndyInterface.staticArrayAccess` (it allows negative indices), not to
an array load. A 5 Mpx gate written with subscripts sat at about 185 ms whatever
the work, twice the command on a mask of a few hundred objects. Through
`java.nio.ByteBuffer.wrap(a).get(i)` / `put(i, v)` and `IntBuffer` the same code
ran at 39-47 ms: those are plain virtual calls the JIT inlines. **Check with
ASM's `Textifier` that the per-pixel methods hold no `INVOKEDYNAMIC`.**
Subscripts are fine outside the loops.

- Also under static checking: `java.awt.Rectangle`'s `r.width` resolves to
  `getWidth()`, a `double`, and an `int` parameter then refuses it. Write
  `r.@width` for the field.

#### In Groovy 4, `>` and `>=` against NaN are true

[TESTED, Groovy 4.0.28 / Java 21] With `double` or `float` operands, `5 > NaN`,
`NaN > 5`, `>=` either way and an `if` on any of them come out **true**, and `<`
and `<=` false, under `@CompileStatic` and without it. Java gives false for all
of them. So `if (med > background)` runs when there is no background, and a cut
that is NaN keeps every pixel. Ask first: `if (!Double.isNaN(background) && med
> background)`. Java's NaN-proof `if (!(x > 0)) return;` no longer stops a NaN
either.

#### A method past 8000 bytes of bytecode is never compiled

[OBSERVED, 2026-11-03, Fiji 2.18 / Java 21] HotSpot does not JIT-compile a
method whose bytecode is over 8000 bytes (`-XX:+DontCompileHugeMethods`, on by
default, at `HugeMethodLimit` 8000), so its loops run in the interpreter for as
long as the program runs. A compiled helper's command written as one method of
10,392 bytes, its pixel loops inside it, took 3 to 7 s a confocal field; split
into one method per step, the largest about 1,250 bytes, the same work took
0.3 to 0.5 s, 0 pixels different. Nothing warns: the method runs, slowly. **Keep
each per-pixel method well under 8000 bytes, and read the sizes off ASM's
`Textifier` or `javap -c` with the `INVOKEDYNAMIC` check.**

#### A per-voxel loop that writes into a buffer passed in runs slower than one that writes into its own

[OBSERVED, 2026-12-04, Fiji 2.18 / Java 21] A per-voxel loop that read one
`FloatBuffer` and wrote into another passed in as an argument ran 3 times
slower under C2 than the same loop writing into a buffer allocated in the
method (10.5 s against 3.7 s on one thread, same values). The likely cause is
that the JIT cannot rule out the two buffers sharing memory, so it reloads
after every store; that cause was not isolated. **In a hot loop, write into
an output the method allocates, then copy it into the caller's buffer once
with `System.arraycopy`.** Check the gain by timing: the values do not
change, so only the clock shows it.

#### `Roi.contains(x, y)` per pixel walks the outline every time: fill a mask once

[TESTED, 2026-10-25, Fiji 2.18 / Java 21, 305 real 16-bit crops of 0.17-0.6 Mpx
with traced outlines of 1100-2400 vertices] Asked of every pixel in compiled
code, a traced outline's `contains` took a median 150-1070 ms a crop, up to 20
s. Read through `roi.getMask()` over the roi's bounds instead, the same count
took 1-2 ms, and **0 pixels disagreed with `contains`** on any crop. Filled once
into a full-size `ByteProcessor` (`setValue(255)`, `fill(roi)`) and used as a
mask, a percentile taken over it gave the same value on every crop. The cost
follows the vertex count, so it is invisible on a rectangle or a short polygon
and grows with the outline's length.

#### Reach the kept object with `call("ij.IJ.getProperty", key)`, not with another eval

[TESTED] `call()` loads the class through `IJ.getClassLoader()`,
invokes a static method with `String` arguments and returns **`toString()` of
whatever it returned**. So an object whose `toString()` does the work runs when
the macro asks ImageJ's object store for it:

```
old = call("java.lang.System.setProperty", "my.args", lo + " " + hi);   // assign it: a bare call prints (The parser)
r = call("ij.IJ.getProperty", objKey);                                  // toString() reads my.args and runs
```

**0.045 ms a call**, against 230-440 ms for an eval. Have `toString()` clear the
arguments as it reads them, so anything else that prints the object (a debug
listing of properties) does nothing. A class compiled by a `GroovyClassLoader`
is not on ImageJ's class loader, so `call("MyClass.method", ...)` cannot name
it; the object store is the way in.

The other way in, an `Ext.` function, is in *Plugins*
(`Functions.registerExtensions`). It answered in 0.010 ms, but it depends on the
running interpreter and shares one table with every other extension.

#### A jar is on Fiji's class path directly in `plugins/` or one folder below, never deeper

**SILENT.** [TESTED: headless, Fiji 2.18] Fiji 2.18's launcher builds
the class path from `jars/*.jar`, `jars/*/*.jar`, `plugins/*.jar` and
`plugins/*/*.jar` (`config/jaunch/fiji.toml`). A class in `plugins/X/x.jar` is
found through `IJ.getClassLoader()`; one in `plugins/X/Y/x.jar` is not, and
nothing says so. Once there, a macro reaches a class by
`call("Class.staticMethod", ...)`, or keeps an instance as above with
`Class.forName(name, true, IJ.getClassLoader()).newInstance()` in one eval. A
jar added while Fiji runs is not loaded until it restarts, and on Windows a
running Fiji holds its jars open, so one cannot be replaced under it.

#### Ahead of time, `FileSystemCompiler` writes the bytes `GroovyClassLoader` compiles

[TESTED: Fiji 2.18, Groovy 4.0.28] Compiled with
`org.codehaus.groovy.tools.FileSystemCompiler` against Fiji's own jars, a class
is byte for byte the class a `GroovyClassLoader` on the default configuration
compiles from the same source named as its file (12 of 12 class files, nested
classes included); `parseClass(String)` names the source `script<time>.groovy`,
which changes only the debug `SourceFile` attribute. So a class shipped in a jar
runs exactly what a run-time compile ran. Fiji 2.18's bundled Java is a JDK:
`jar.exe`, `javac.exe` and `javap.exe` sit beside `java.exe`, and
`jar --create --date=2000-01-01T00:00:00Z` makes the packed file depend on its
classes alone.

#### A class compiled at run time under a name a jar already holds is the compiled one

[TESTED: headless, Fiji 2.18] `new
GroovyClassLoader(IJ.getClassLoader()).parseClass(src)` defines the source's
class even when a jar on the class path holds a class of that name, and the
class's nested classes come from the same compile: a method added to a nested
class, absent from the jar's copy, was called without error. A run-time compile
and a jar of the same classes do not mix.

#### Groovy makes a field with no access modifier a property

**SILENT.** [TESTED: `javap`, Groovy 4.0.28] `static final String X = "..."`
compiles to a private field and a getter, so reflection's `getField("X")`
throws; `public static final String X = "..."` is a public field. In a
double-quoted Groovy string `$` interpolates; a generated constant goes in single
quotes.

### `setBatchMode(true)` is worth 3.45× for `open()` on a real image

[TESTED, 283 ms → 82 ms on a 2464×2056×3 16-bit TIFF] What batch mode suppresses
is the window.

### Batch mode hides a Bio-Formats import too; time leaving batch mode, not entering it

[TESTED] Leaving batch mode cost 233 ms after the Windowless Importer and 236 ms
after `open()`, so both images were hidden. Timed at the entry it looks like no
effect at all, because window construction is small next to a 1300 ms import.

### File opening

#### Timings drift by up to 3.3× between runs; treat a ratio below ~2× as unresolved

The same import of the same file on the same machine measured 1003, 1013, 1072,
1246, 1335 and 3335 ms across six runs, best of 3 every time. **Only
back-to-back readings within one session are comparable**, and even those move:
the same CZI/TIFF ratio came out 1.14× on one run and 1.60× on another.
Everything below is a 10×-class effect or is labeled provisional.

#### Bio-Formats is 14-29× slower than `open()` on the identical file

[TESTED] Bio-Formats took 1335 ms on a CZI and 1176 ms on the same image saved
as TIFF; `open()` took **82 ms** on that TIFF.

- **The cost is per pixel, not per plane** [TESTED]. Across a 3-plane 15.2 Mpx
  image and a 34-plane 35.7 Mpx stack, Bio-Formats held at 137 and 120 ms/Mpx
  while ms/plane differed 5.5×. Depth is not special; volume is.
- **The gap widens with image size**: 16.6× flat, 29.1× on the stack. `open()`
  is almost all fixed cost (126 ms for 15.2 Mpx, 147 ms for 35.7 Mpx: 2.35× the
  data for 17% more time), while Bio-Formats scales with volume.

#### The proprietary premium is format-specific

[OBSERVED, provisional] Native against its own TIFF, through Bio-Formats, was
1.14× and 1.60× for CZI on two runs, and 2.33× for Leica LOF.

#### 90% of a Bio-Formats open is the plane read

[TESTED, via `Ext.setId` vs `Ext.openImagePlus`, a 29.5 MB three-channel image]
Reader construction and metadata parse 47 ms (4%, and never cached); plane read
and ImagePlus assembly ~950 ms (**90%**); `saveAs("Tiff")` after it 36 ms.
**`Ext.openImagePlus` and the plugin importer cost the same** (1.07×): the two
IJM routes reach the same reader, so neither is a shortcut.

#### The Windowless Importer ignores `use_virtual_stack` and `specify_range`

**SILENT.** [TESTED] It ignores its whole option string (*The Windowless
Importer ignores its option string and the saved preferences, and saves its own
over them*): `is("Virtual Stack")` read 0 after the keyword, and `z_begin_1` /
`z_end_1` / `z_step_1` asking for 5 slices of 17 returned all 17. The plain
`Bio-Formats Importer` does make a virtual stack from the keyword. A virtual
stack is effectively read-only: pixel edits are discarded on slice change, so
anything that thresholds, blurs or converts cannot use one.

#### Per-file cost does not grow with folder size, while `groupFiles` is false

[TESTED] 1.01× at 201 files against 1. This holds because `groupFiles` was
false (the import preferences, *Opening, converting and window identity*).

#### Converting native to TIFF once pays back in ~1.1 reads

Anything read twice or more is cheaper converted, provided the disk is
available.

#### A TIFF's Info reads from its header in about 1 ms

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-12-03; the times on 121 TIFFs of
31 MB and one of 341 MB, the same build and day, warm]
`Opener.getTiffFileInfo(path)[0].info`, a static method, and `new
TiffDecoder(dir, name).getTiffInfo()[0].info` read the header alone, and give
the text `open()` then `getMetadata("Info")` gives. The header costs the same
whatever the pixels; an open grows with them:

| route | 31 MB TIFF | 341 MB TIFF |
|---|---|---|
| the header, in a script | 1.0 ms | 1.0 ms |
| `IJ.openImage(path).getProperty("Info")`, in a script | 13 ms | 99 ms |
| `open(path)` then `getMetadata("Info")` | 11 ms | 114 ms |
| the header through one `eval("script")` per file | 9 to 25 ms | 9 to 25 ms |
| the headers of 121 files through one `eval("script")` | 4.7 ms a file | |

**From a macro the eval is the cost**: one `eval("script")` of a constant took 8
to 19 ms at its best, warm, about as much as an `open()` of a 31 MB TIFF (*An
`eval("script")` per gate has lost before it starts*). Read many files' headers
in one eval, and take `getMetadata("Info")` from an image already open, which
costs nothing.

### On Nashorn, a global regular expression over a long text takes the square of its length: test it line by line

**SLOW.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, Nashorn 15.6 under
`eval("script")`, 2026-12-03; and on real Info texts of 322 KB and 4.7 MB]
A `re.exec(text)` loop with the `g` flag, and `text.match(/ = /g)`, took about
4× as long each time the text and its matches doubled. Split the text into
lines first, then test each line: that grows with the text.

| text, lines | `/ = /g` exec loop | `split('\n')`, then a test per line |
|---|---|---|
| 0.19 MB, 3,000 | 77 ms | 31 ms |
| 0.38 MB, 6,000 | 221 ms | 16 ms |
| 0.76 MB, 12,000 | 838 ms | 21 ms |
| 1.52 MB, 24,000 | 3,466 ms | 41 ms |

A keyword search of a 4.7 MB Info text as one global expression took 20 s,
and line by line 0.56 s. Rhino ran the same expression in 0.36 s.
`indexOf` of one exact key takes under 1 ms at 1.5 MB.

```
var re = /^([^\n]*?(?:exposure|gain)[^\n]*?) = /gim;   // SLOW on Nashorn
while ((m = re.exec(text)) !== null) n++;
var L = text.split('\n'), w = /exposure|gain/i;       // one test per line
for (var i = 0; i < L.length; i++) if (w.test(L[i])) n++;
```

### Running out of memory aborts the macro on the line that ran out

**ABORT; under `ij.ImageJ -batch`, SILENT.** [TESTED; rulebook tests,
Fiji 2.18 / 1.54p, Java 21] An `open()`, a Bio-Formats import or a `Duplicate`
that needs more than the heap ends the macro on that line. ImageJ's handler
(`IJ.outOfMemory`) writes five lines to the Log, the first `<Out of memory>`,
and calls `Macro.abort()`. The next line never runs, so a guard after the open,
`if (nImages == before)`, never sees it, and an unattended launcher exits 0.
**The guard goes before the open**: the image's size from its header
(`Ext.getSizeX`, `getSizeY`, `getSizeC`, `getSizeZ`, `getSizeT` and
`getPixelType`, or ImageJ's `TiffDecoder`), against the heap's maximum less what
it holds, `Runtime.maxMemory() - (totalMemory() - freeMemory())` read in one
`eval("script")` (`IJ.maxMemory()` and `IJ.currentMemory()` return strings in
the macro language).

**Not under `ij.ImageJ -batch`** [TESTED, rulebook tests; read from the 1.54p
`ij.ImageJ.main`, which calls `IJ.runMacroFile` itself, and `Macro.abort()`].
That launch runs the macro on the main thread, and `Macro.abort()` throws only
on a thread whose name ends in `Macro$`. Under the ImageJ window and the Fiji
launcher the macro stops, as above. Under `-batch` the handler writes its lines
and the macro runs on without the command's result: after a `Duplicate` that
ran out, the source is still the current image, and every line after it works
on the source. A run there that reaches its last line has not shown it had the
memory: judge it on its outputs against a run with room, and on its output
holding no `<Out of memory>`.

What each holds at its peak, as a multiple of the image's pixels, net of what
ImageJ held before (about 90 MB): the smallest heap that finished, on a 1.6 GB
16-bit series.

| operation | × the pixels |
|---|---|
| `open()` of a TIFF | 1.14 |
| `run("Bio-Formats Windowless Importer", ...)` | 1.14 |
| `open()`, then `Crop` | 1.14: the crop builds no second stack |
| `Concatenate` of two images, of the two together | 1.14: it copies nothing |
| `Duplicate...` of the whole image | 3.00 |
| the importer, then `Duplicate... channels=` of one of three channels, the source closed | 1.69 |
| the same keeping two of three, then `Merge Channels... create` | 2.11 |

An open image holds about 1.13 times its pixels after a collection, and the
overhead grows with the image: `open()` of one half the size took 1.12 to
1.19, where an overhead fixed in megabytes would have taken 1.28. These are
2048² planes on the small heaps' 1 to 4 MB regions, which round each plane up
(next entry): on another heap the same image holds another multiple.

### On G1, a plane larger than half a heap region costs whole regions: 2048² 16-bit planes take twice their bytes on a 24 GB heap

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, Java 21, 2026-12-09]
ImageJ holds each plane as one array. G1, the collector Fiji starts Java
with, puts an array larger than half a heap region in whole regions of its
own, and the rest of the last region stays empty. So a stack of such planes
costs its planes rounded up to whole regions, and a check that multiplies the
pixels by a factor measured on another heap is wrong by the ratio of the two
roundings, in either direction. The region follows the heap's maximum:

| max heap | 1920m | 2760m | 4888m | 8g | 16g | 23g, 24g |
|---|---|---|---|---|---|---|
| region | 1 MB | 2 MB | 4 MB | 4 MB | 8 MB | 16 MB |

What a plane costs over its bytes at 16 MB regions, a 24 GB heap:

| plane | bytes | × its bytes |
|---|---|---|
| 1024² 16-bit | 2 MiB | 1.0 |
| 2048² 16-bit | 8 MiB + 16 B | 2.0 |
| 2304² 16-bit | 10.1 MiB | 1.58 |
| 2560 × 2160 16-bit | 10.5 MiB | 1.52 |
| 2048² 32-bit | 16 MiB + 16 B | 2.0 |

A 1600 MiB stack of 2048² 16-bit planes held 2.007 times its bytes after two
collections on a 24 GB heap, 1.007 with `-XX:G1HeapRegionSize=32m`, 1.009
under `-XX:+UseParallelGC`, and a 1024² stack of the same size 1.008. A
factor found by bisecting the smallest heap that works is measured at that
heap's small regions: **measure at the heap that will run it**, with
`-XX:G1HeapRegionSize` set to its region, or count the regions. The region
is HotSpot's `G1HeapRegionSize`. Under ParallelGC nothing rounds, and
`--heap=24g` gives a `maxMemory` of 21,846 MB.

```
need = 1.15 * w * h * bytes * planes;    // SILENT: right at one region size only
// Nashorn only: Java.type
r = parseFloat(eval("script", "var T = Java.type('com.sun.management.HotSpotDiagnosticMXBean'); "
	+ "String(Packages.java.lang.management.ManagementFactory.getPlatformMXBean(T.class).getVMOption('G1HeapRegionSize').getValue());"));
s = w * h * bytes + 16;                  // one plane's array and its header
if (r > 0 && s > r / 2) s = Math.ceil(s / r) * r;   // whole regions; r is 0 under another collector
need = s * planes;
```

### Limits looked for and not met

[TESTED, 1.54p, headless, at these sizes] A Results
table took 400 columns, saved in full, and 200,000 rows. An image's Info took
1,000,000 characters, and kept them through a TIFF; a property took 1,000,000.
`File.openAsString` read 2,000,000 characters. Find Maxima's Point Selection held
90,000 points, and `getSelectionCoordinates` read them all.

---

## Stacks and hyperstacks

### A command that filters a stack acts on the current plane unless its option string says `stack`, or the image is a composite in composite mode

**SILENT, or HANG.** [TESTED, on a `c × 1 × t` hyperstack;
composite mode, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20; read from the 1.54p
`IJ.setupDialog`]

| command | with no keyword | whole stack |
|---|---|---|
| `Subtract...` / `Add...` / `Multiply...` | **current plane**, except **every plane** in composite mode (next entry but one) | add `stack` |
| `Gaussian Blur...` | **current plane**, except **every plane** in composite mode | add `stack`; `slice` keeps it to the plane in any mode |
| `Translate...` | **current plane**, except **every plane** in composite mode | add `stack`; `slice` keeps it to the plane in any mode |
| `Convert to Mask` | **raises a dialog**, *Convert Stack to Binary* | an option string |
| `Clear Outside` | **raises a dialog**, *Process Stack?* | add `stack` |
| `Analyze Particles` | **current plane only, silently**, except **every plane** in composite mode | add `stack` |
| `Canvas Size...` | whole stack already | — |
| `Crop` | whole stack already | — |

Everything that filters is per-plane; everything that resizes is whole-stack,
because a stack whose planes had different sizes could not exist. So a macro can
be half-correct on a stack, cropping every frame while shifting only one.
`Subtract` with no keyword changed 1 of 6 planes, and with `stack` 6 of 6.

- **On a composite in composite mode, a filter reaches every plane with no
  keyword**: `Subtract...`, `Gaussian Blur...`, `Translate...` and `Invert`
  each changed all six planes of a `2 × 1 × 3` composite, every channel and
  every frame. Only `slice` in the option string keeps it to the current plane,
  and the same image switched to color mode takes the current plane again.
- **`Translate...` with `x=3 y=2` moves content right and down**: a pixel at
  (5,5) lands at (8,7) [TESTED, headless, `interpolation=None`].

### An option string suppresses a stack's prompt, and does not by itself reach every plane

**HANG, unattended, or SILENT.** [TESTED; the forms that stay on one plane,
rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20; composite mode, the same,
2026-12-29; read from the 1.54p `IJ.setupDialog`] With no option string,
`Convert to Mask` asks (*Convert Stack to Binary*) and `Clear Outside` asks
(*Process Stack?*), and an unattended pass stops on the modal dialog;
`run("Clear Outside", "")` counts as none. Any option string answers the prompt,
and which planes it reaches then depends on the command:

| command | every plane | the current plane only |
|---|---|---|
| `Clear Outside`, and any command that asks *Process Stack?* | a string holding `stack` | **any other string**: `slice`, or a word it does not know |
| `Convert to Mask` | any string without `only`: `method=Default background=Dark black` | a string holding `only` |

So the prompt's absence says nothing about the planes: an option string that
omits `stack` puts `Clear Outside` on one plane without asking. **On a composite
in composite mode it is the other way round**: `Clear Outside` cleared all six
planes of a `2 × 1 × 3` with a word it does not know, and one plane with
`slice`.

### In composite mode, `run("Set...")` and the other Process > Math commands change every plane unless told `slice`

**SILENT.** [TESTED, 1.54p, `-batch`, batch mode on and off]
After `Stack.setPosition(2, 2, 1)` on a 16-bit hyperstack in composite display
mode, `Set...`, `Subtract...`, `Add...` and `Multiply...` with `value=7` changed
every plane: 9 of 9 on a `3 × 3`, 3 of 3 on a `3 × 1`, with a selection or
without. The same calls in `color` or `grayscale` mode, or on one channel,
changed only the current plane. With `slice` in the option string, only the
current plane, in every mode.

```
Stack.setPosition(c, z, 1);
run("Set...", "value=" + v + " slice");   // this plane only, in any display mode
```

So a per-plane loop on a composite, a value per plane inside a selection,
ends with the last value on every plane, and nothing reports it. Composite mode
travels: a `Duplicate` keeps it, and a TIFF saved in it reopens in it (*A saved
composite carries its LUTs and its display mode*). **Write `slice` on every
Process > Math command meant for one plane**, or `stack` for all of them.

- **`Translate...` does the same** [TESTED, headless, 1.54p,
  2026-11-07]. After `Stack.setPosition(2, 1, 1)` on a 3-channel 16-bit image in
  composite mode, `x=5 y=3 interpolation=None` moved all three channels; in
  `color` or `grayscale` mode, or with `slice`, only channel 2. On a 3 x 2
  stack shifted plane by plane, each call moved all six planes, every channel
  at every z, so each plane moved once per call, six times [rulebook tests, Fiji
  2.18 / 1.54p, 2026-11-07]. Write `slice` on a per-plane `Translate`.
  Code that styles an image and ends in `Stack.setDisplayMode("composite")`
  leaves it in composite mode, and a plane duplicated from it and saved reopens
  in it, while the Bio-Formats importer's `color_mode=Default` opened a
  3-channel TIFF in `grayscale` and a 4-channel CZI in `color`.

### `Analyze Particles` without `stack` counts one frame of a stack

**SILENT.** [TESTED, GUI] Two objects per frame across three frames:

| call | rows |
|---|---|
| `size=0-Infinity clear display` | **2**, frame 1 only |
| `size=0-Infinity clear display stack` | **6**, every frame |

On a composite in composite mode it counts every plane instead, every channel at
every frame, unless told `slice`: two objects a plane on a `2 × 1 × 3` gave 12
rows [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-12-29]. It raises no prompt,
unlike `Convert to Mask` and `Clear Outside`. The count is a legal number:
nothing in it distinguishes "two objects in this stack" from "two objects in
frame 1 of this stack", and a per-object loop built on it walks the right number
of objects on the wrong frame.

### `Concatenate...` joins N single-frame `c`-channel images as a `c × 1 × N` hyperstack, and single-channel ones as a z stack

[TESTED]

```
run("Concatenate...", "  title=Out image1=A image2=B image3=C");
```

The keys are the dialog labels: `all_open`, `image1`…`imageN`, `title`, `keep`,
`open` (*Open as 4D image*), with `-- None --` as the list terminator.

- **SILENT: single-channel sources go on z, not t.** Three one-channel,
  one-frame images join as `c=1, z=3, t=1`; two-channel ones as `c=2, z=1,
  t=3`. Declare the axis after the join; `Stack.setDimensions` moves no pixels:

  ```
  getDimensions(w, h, c, z, t);
  if (z > 1) Stack.setDimensions(c, 1, z * t);
  ```
- **With two channels or more, the result is a genuine hyperstack in XYCZT
  order**, channel varying fastest. No repair is needed.
- **The `-- None --` sentinel is optional** with explicit `imageN=` keys.
- **`keep` preserves the sources**; without it they are consumed, leaving only
  the result.
- **Slice labels survive**, every plane.
- **Calibration and frame interval survive when the sources agree**, including
  an interval set on the first source alone.
- **Address the sources with `imageN=`**: every type mismatch then aborts.
  `Concatenator` also has a path that only logs `Omitting <title> - image type
  not matched` [ASSUMED: the `all_open` route's].

### `Concatenate...` pads mismatched xy and discards mismatched calibration, with no error

**SILENT, or ABORT.** [TESTED]

| mismatch | behavior |
|---|---|
| bit depth | **refuses**: aborts, `Images do not all have the same dimensions or type` |
| channel count | **refuses**: same message |
| **xy dimensions** | **pads to the largest**, silently |
| **pixel calibration** | **discards both**, silently: the result is uncalibrated |
| **frame interval** | **keeps the first source's**, silently [TESTED]: two 2-channel series at 2.5 s and 5 s joined read 2.5 s |

Two 128×128 two-channel sources joined to a 96×96 one gave six planes at
128×128: the right count, the wrong frame, and a band of background where the
smaller field was not. An assertion that the result's `nSlices` equals the sum
of the inputs' cannot catch it. Joining 0.25 µm/px to 0.50 µm/px gave neither
but `1.0000 pixels`, so every size gate in real units downstream silently
becomes a gate in pixels. **Assert xy dimensions, pixel size and frame interval
across the inputs before joining, and re-assert calibration on the result**:
nothing in the return value says which of the cases occurred.

### `Z Project` with one non-channel axis projects that axis and keeps the channels

[TESTED] On a 2-channel 5-frame stack whose planes held
`channel*1000 + frame*10`, `Max` returned 1050 and 2050 and `Average` 1030 and
2030, both 16-bit, `c = 2` in and `c = 2` out. The composite stays a composite.
This is a different case from duplicating one channel out of a `c × t`
hyperstack, which leaves something `Stack.isHyperstack` reports as `0` (*One
channel duplicated out of a `c × t` hyperstack is not a hyperstack, and `Z
Project` projects its time axis*).

### `Average Intensity` keeps a 16-bit stack's depth and rounds, so a mean under 0.5 is written 0

**SILENT.** [TESTED, ImageJ 1.54p, `ij.ImageJ -batch`, 2026-10-26] Over three
planes holding 0, 0, 1 at one pixel and 0, 1, 1 at another, `Z Project`
`projection=[Average Intensity]` returned **16-bit** with **0 and 1**, not
32-bit with 0.33 and 0.67, on all four shapes tried: a plain one-channel stack,
a one-channel hyperstack with `all`, and a two-channel composite with and
without `all`.

- **A zero in the mean is not a pixel that was zero in every plane**: anything
  averaging under 0.5 is 0 too. Count zeros on the projection when the
  question is what later steps read, and on the planes when it is what the
  detector recorded.
- **A test asserting the mean is 32-bit fails here.** Check `bitDepth()` after
  projecting rather than assuming float.

### On a `c × z × t`, `Z Project` without `all` keeps only the current frame

**SILENT.** [TESTED, in and out of batch mode]

| option string, on a `c × z × t` | result |
|---|---|
| `start=1 stop=<z> projection=[…]` | `c × 1 × 1`: z projected **at the current frame, every other frame discarded** |
| `start=1 stop=<z> projection=[…] all` | `c × 1 × t`: **each frame projected over z independently** |

`all` is the *All time frames* checkbox, which `ZProjector` adds to its dialog
only when a stack carries both a z and a t axis, so the Recorder never emits it
from a plain z stack. Like every `GenericDialog` checkbox it reads false whenever
the option string omits it, whatever its GUI default (*Measurement*,
`Set Measurements`: the option string is complete, every unlisted checkbox is
turned off).

- **Which frame survives depends on where the stack is sitting** [TESTED]. On a `c=2, z=4, t=5` hyperstack whose planes held `c*1000 + z*100 + t`,
  the identical
  `run("Z Project...", "start=1 stop=4 projection=[Max Intensity]")` returned
  a `c=1` value of 1401 positioned at frame 1 and 1403 at frame 3;
  a merge over both axes would read 1405 both times. The survivor is wherever
  `Stack.setPosition`, the operator's scrolling or an earlier loop last left the
  image, and nothing in the result says which: axis counts, bit depth, channel
  count and composite-ness are identical either way.
- **`start=`/`stop=` still bound the z range under `all`**: `start=2 stop=3` on a
  `z=4 t=5` stack returned the max over z2–z3 for every frame.
- **`all` is inert when there is no time axis**: on a `c × z × 1` it projects z
  and leaves `t = 1`, as the call without it does, so one call can carry it
  unconditionally.

### A `stop=` built from the slice count truncates a time projection

**SILENT.** [TESTED] `"stop=" + slices` is right on a z stack and
wrong on a `c × 1 × t`, where `slices` is 1 and the axis being projected is t:
`stop=1` projects frame 1 only, 1101 where the max over all five frames, 1105,
was owed. The same stack with `stop=<t>` returned 1105. `all` does not rescue
it: the key chooses the axis and `start`/`stop` bound the extent along it, so a
range built from the wrong axis is wrong whichever key is present. **Build the
range from the axis being projected, not from `slices`.**

### To project time while z survives, flatten `(c,z)` onto the channel axis

[TESTED] No option selects the time axis, and none is needed:
the axes are a declaration over a fixed linear plane order, and
`Stack.setDimensions` moves no pixels.

```
id = getImageID();
getDimensions(w, h, c, z, t);
Stack.setDimensions(c * z, 1, t);                                  // declare, no copy
run("Z Project...", "start=1 stop=" + t + " projection=[Max Intensity] all");
projection = getImageID();
Stack.setDimensions(c, z, 1);                                      // the projection, declared back
selectImage(id);
Stack.setDimensions(c, z, t);                                      // and the source
selectImage(projection);
```

XYCZT varies channel fastest, so plane `k` of the flattened axis is a `(c,z)`
pair, and the projector's per-channel walk lands on that pair's time series:
`(c=1,z=1)` came back as the max over t, each z projected independently.

- It works on a **CompositeImage**, which is what `Merge Channels … create`
  produces, and the result is still a composite.
- It took eight flattened channels without complaint.
- **The source is restorable**, so it can run in place: re-declaring `(c, z, t)`
  afterwards returned every plane's value unchanged.
- It is pixel-identical to Fiji's `Re-order Hyperstack`, which transposes the
  planes physically [TESTED].
- **A composite keeps its look** [TESTED, batch mode]: a two-channel
  composite with its own LUTs and display ranges, flattened, projected with
  `[Average Intensity]` and declared back, came back a composite in its own
  mode with the source's LUTs and ranges, and so did the source.
- **A one-channel source comes back a composite of the wrong look.**
  **SILENT.** [TESTED, batch mode] An 8-bit `1 × 3 × 4` stack with
  the Fire LUT at 10 to 180, flattened to `3 × 1 × 4` and projected, returns a
  CompositeImage of three channels, and declared back to `1 × 3 × 1` it is still
  a CompositeImage (`is("composite")` 1), its LUT red and its range 0 to 255.
  Read the source's LUT and range (`getLut`, `getMinAndMax`) before flattening,
  copy the planes into a plain stack and set them on it.

### Swapping z and t with `Stack.setDimensions(c, t, z)` projects the wrong planes

**SILENT.** [TESTED] The projector groups `nt` consecutive planes,
and under the swapped declaration a group walks off the end of one z column into
the next timepoint: on `z=4, t=5` the first group is
`(z,t) = (1,1),(2,1),(3,1),(4,1),(1,2)`. The output shape is the correct
route's, `c × 1 × <n>`, re-declaring to `c × z × 1` without complaint, so an
assertion on the axis counts passes. The value it returns is 1401, exactly what
the call without `all` returns, so a spot check of the first plane after this
"fix" shows the number seen before it.

### Both one-pass projections match the duplicate-project-reassemble loop, 2–5× faster

[TESTED, batch mode, 512×512 × `c=2 z=7 t=12`] The two are `all` (z
projected per frame) and the flattened time projection above. Both are
pixel-identical to the loop, whole-stack `Difference` max 0. The loop is a
second implementation of a built-in assembled from `Concatenate`, so it carries
`Concatenate`'s silent padding and calibration loss, which the built-in does
not.

- **Calibration and pixel size survive both routes, and the frame interval
  survives `all`** [TESTED].
- **`Z Project` still destroys the slice labels**, with `all` exactly as without
  it (*Opening, converting and window identity*).

### `Grouped Z Project...` ignores `group` on a hyperstack

**SILENT.** [TESTED] `run("Grouped Z Project...", "projection=[Max
Intensity] group=4")` on a 40-plane `c=2, z=4, t=5` hyperstack returned two
planes, pixel-identical to an ordinary ungrouped `Z Project`, frame dropping and
all. On a single-channel 20-plane stack it returned one. The `group` key is
accepted and ignored. It is not a route to per-frame projection; use `all`.

### `Stack.setDimensions` re-labels the axes and moves no pixels

[TESTED] `Stack.setDimensions(1, 1, 6)` on a 6-plane stack, then
`Stack.setDimensions(2, 1, 3)`, left every plane's value unchanged in linear
order, and the `(c,z,t)` reads then matched the c-fastest XYCZT layout. It is
the deterministic repair for a stack whose axes are declared wrongly, but it
declares and does not rearrange, so it is correct only when the linear order
already matches the layout being asserted. That is why flattening `(c,z)` onto
the channel axis is correct and swapping the z and t declarations is not.

### `Stack.setChannel(n)` does not throw on a single image; `Stack.setDisplayMode` does

**ABORT, for the display calls.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p,
2026-10-20] `Stack.setChannel`, `setSlice`, `setFrame`, `setPosition` and
`getPosition` take any image and clamp: on a single image, a plain stack or an
RGB image, `Stack.setChannel(2)` leaves the position at channel 1, with no
error. These stop with `Stack required` on a single image, RGB included:
`setDisplayMode`, `getDisplayMode`, `setActiveChannels`, `getActiveChannels`,
`toggleChannel`, `setDimensions`, `getStatistics` and `swap`.
`setDisplayMode`, `getActiveChannels` and `toggleChannel` also stop, with
`Composite image required`, on a stack that is not a composite. Guard those
with `if (is("composite"))`; `nSlices > 1` lets a plain stack through.

### `Stack.setChannel` past the channel count clamps, so `nSlices` is not a channel-loop bound

**SILENT.** [TESTED, headless and GUI identical]
`Stack.setChannel(3)` on a two-channel image does not throw. It leaves the
position at the last channel, `c=2`, and the label read there is that channel's.

`nSlices` equals the channel count only on a single-z, single-t image. On any
image carrying z or t planes it is `c·z·t`, and a loop bounded on it walks past
the channel axis into a clamp that reports nothing. The corruption is not
uniform, which is what hides it: every iteration past the count re-reads the
last channel's label and overwrites that channel's entry, so every channel
before the last is correct and the last points at `nSlices`:

```
2 channels x 10 frames, nSlices = 20
  channelPosition[0] = 1     correct
  channelPosition[1] = 20    should be 2
```

On a three-channel series only channel 3 is wrong. Fed back through
`Stack.setChannel`, the clamp makes it accidentally correct. Fed to
`run("Duplicate...", "duplicate channels=" + n)`, it copies every channel, with
no error [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-12-29]. **Bound every
channel loop on the channel axis from `getDimensions`.**

### On a plain stack, `Duplicate` ignores `frames=`, `slices=` and `channels=`

**SILENT.** [TESTED] A one-channel series (`c1 z1 t5`,
`Stack.isHyperstack` 0, as `open()` gives one back), a one-channel z stack and
one channel duplicated out of a `c × t` composite are plain stacks. On each,
`"duplicate frames=3"`, `"duplicate channels=1 frames=3"`, `"duplicate
slices=3"`, `"duplicate frames=1"` and `"duplicate frames=1-2"` copied every
plane. `setSlice(n)` then a Duplicate without `duplicate` copies plane n alone,
and `"duplicate range=a-b"` planes a to b.

```
getDimensions(w, h, c, z, t);
if (c * z == 1) { setSlice(f); run("Duplicate...", "title=one"); }   // a plain stack
else run("Duplicate...", "title=one duplicate frames=" + f);
```

On a hyperstack, a Duplicate without `duplicate` copies a single plane, but only
outside composite mode (next entry).

### Without `duplicate`, `Duplicate` of a composite in composite mode copies every channel of the current plane

**SILENT.** [TESTED; rulebook tests, Fiji 2.18 / 1.54p, 2026-11-21,
headless] After `Stack.setPosition(2, 1, 3)` on a `3 × 1 × 4` composite,
`run("Duplicate...", "title=x")` returned:

| display mode | the copy |
|---|---|
| `composite` | **every channel of frame 3**: `3 × 1 × 1`, still a composite |
| `color`, `grayscale` | channel 2 of frame 3, one plane |

On a `2 × 3 × 2` composite at `(2, 2, 2)` it returned both channels at z 2 of
frame 2. A copy meant to be one channel's plane is then two or three channels,
which a gray picture of it shows as a dim merge, or black, with no
error. Composite mode travels (a saved composite reopens in it), so the mode a
program last set is not a guide. **Name the plane**: `duplicate channels=<c>
frames=<t>` copied channel 2 of frame 3 alone in all three modes, and with
`slices=<z>` added it copies one plane of a `c × z × t`. A one-channel series is
a plain stack, which ignores those keywords (entry above).

### `run("Duplicate...", "duplicate channels=1,2,4")` returns channel 1 alone

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] On a
4-channel, 3-frame composite it returned one channel, channel 1, with every
frame, and no error. A range works: `channels=1-2` returned two. The field is
split at spaces and dashes only, so a list with commas is one token that is not
a number, and reads as channel 1: `channels=2,4` returned channel 1 too. A set
with a gap cannot be taken in one call, and the obvious attempt hands back a
plausible one-channel image.

**Duplicate the whole image and delete the rest**, highest position first so no
deletion moves a channel still to be judged:
`Stack.setChannel(p); run("Delete Slice", "delete=channel");`. Every frame, LUT
and slice label of the channels left survived, the values were exact, and the
source was untouched.

- **Except down to one channel with no frames.** Cut to its first channel, a
  3-channel composite with one z and one t, or with two z planes, kept that
  channel's pixels and stopped being a composite. Hidden in batch mode it came
  back with a deleted channel's LUT (blue, channel 3's, on what had been the
  red channel 1; green, channel 2's, with two z planes); shown in a window,
  with its own. With frames left it stayed a composite with its own LUT and
  labels. The slice label stayed on the plane: `getMetadata("Label")` read it,
  while `getInfo("slice.label")` reads nothing on a one-plane image labeled
  with `setMetadata`. Guard the count, and duplicate a lone channel directly
  instead.

### One channel duplicated out of a `c × t` hyperstack is not a hyperstack, and `Z Project` projects its time axis

[TESTED] `Stack.isHyperstack` reads `0` on the result while
`getDimensions` still reports `t = 10`, and no `Hyperstack to Stack` is needed
before projecting. On a source whose every plane was filled with
`c*1000 + t*10`, `Min Intensity` gave `1010` and `Max Intensity` `1100`: frame 1
and frame 10 of the duplicated channel, so both the axis and the channel are the
intended ones.

### A plain hyperstack has one display range and one LUT for all its channels, and no display mode

**SILENT, then ABORT.** [TESTED] The Bio-Formats importer opens a
file of more than seven channels as a plain hyperstack (`is("composite")` 0),
and seven or fewer as a composite; `open()` gives a TIFF of any number back as a
composite. On the plain one a range set on channel 2 reads on channel 1, a LUT
set on channel 3 is channel 4's, and `Stack.setDisplayMode` aborts the macro,
with a `ClassCastException` on one the importer opened. `run("Make Composite",
"display=Composite")` makes it a composite, keeping the title, the image
properties, the selection and the calibration, under a new image ID. Of nine
channels or more the composite is in color mode, and
`Stack.setDisplayMode("composite")` leaves it there without an error.

```
getDimensions(w, h, c, z, t);
if (c > 1) { if (!is("composite")) run("Make Composite", "display=Composite"); }  // before an ID is taken
```

---

## Opening, converting and window identity

### `run("Bio-Formats Importer", ...)` asks only when its option string does not name the file

**A dialog when no file is named; unattended, a HANG.** [TESTED, rulebook tests,
Fiji 2.18 / 1.54p, 2026-10-20, under `-batch` and with an ImageJ instance] Given
`open=[<path>]`, alone or with the other options, it raised no window, inside
batch mode and out of it. Its options window is an `ij.gui.GenericDialog`, which
reads its fields from the option string and is never shown. Given an option
string without `open=`, or none at all, it asks for the file (*Open*). Closed
unanswered, that window opens nothing, and may end the macro. `open()` on a
native file (a microscope vendor's own format, such as CZI, ND2 or LIF) passes
no option string, and asks with *Bio-Formats Import Options* unless a windowless
preference is set (next entry). The **`Bio-Formats Windowless Importer`** never
asks, by construction rather than by preference, but reads nothing from its
option string past `open=` (*The Windowless Importer ignores its option string
and the saved preferences, and saves its own over them*).

### `open()` on a native file is Bio-Formats, with no option pinned, and it asks unless a windowless preference is set

**SILENT, or HANG.** [TESTED; the prompt and the preferences, rulebook tests, Fiji
2.18 / 1.54p, 2026-10-20] `open()` on a `.czi` returned the identical
dimensions, bit depth, display range and per-channel statistics as the
Windowless Importer. `HandleExtraFileTypes.class` (in `plugins/IO_-*.jar`) calls
`IJ.runPlugIn("loci.plugins.LociImporter", …)` with no option string at all. So:

- **Nothing is pinned**: no `view=`, no `stack_order=`, no `color_mode=`. Every
  setting comes from the saved preferences, read at the call: a
  `call("ij.Prefs.set", "bioformats.splitWindows", "true")`, or
  `"bioformats.autoscale", "false"`, just before `open()` reaches it.
- **It asks, with *Bio-Formats Import Options*, unless a windowless preference
  is true**: `bioformats.windowless`, or the format's own
  `bioformats.windowless.<Format>`. Every run of the Windowless Importer saves
  `bioformats.windowless` as true (*The Windowless Importer ignores its option
  string and the saved preferences, and saves its own over them*), so on a
  machine that has used it `open()` is quiet, and on one that has not, an
  unattended `open()` waits on the dialog.

**Name a Bio-Formats route for any file your own code did not write**:
`run("Bio-Formats Importer", "open=[...] ...")`, which takes its options from
its string, or the Windowless Importer, which always uses its own. Not because
`open()` reads such a file wrongly, but because whether it reads it right, and
whether it asks, is a property of the machine rather than of the macro. Neither
importer runs headless: use `Ext.openImagePlus` there (*Headless*).

### Choose `open()` or Bio-Formats by where the file came from, not by its extension

TIFFs written by your own ImageJ code carry ImageJ hyperstack metadata, so
`open()` restores their axes with no dialog and reads them 14 to 29× faster
(*Performance*). A dataset whose native format is `.tif` looks identical by
extension and should be read through Bio-Formats instead. Have the caller state
which case it is.

### The Windowless Importer ignores its option string and the saved preferences, and saves its own over them

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, and by hand
with the preferences saved on disk the same day] Each route into Bio-Formats
takes its options from a different place:

| route | its options | a key left out |
|---|---|---|
| `open()` on a native file | the saved preferences, read at the call | whatever was saved last |
| `run("Bio-Formats Importer", ...)` | its option string | off: no `autoscale`, a 0..65535 range |
| `run("Bio-Formats Windowless Importer", ...)` | **neither**: `split_channels` or `autoscale=false` in its string, and `splitWindows=true` or `autoscale=false` in the preferences, in memory or on disk, changed nothing; it autoscaled and kept the channels together | — |

**Then the Windowless Importer saves its options over the preferences**: after
it, `bioformats.autoscale` read true, `bioformats.splitWindows` false and
`bioformats.windowless` true, whatever they had held, and ImageJ writes them to
`IJ_Prefs.txt` when it quits. So one run of it changes what `open()` and an
interactive import do afterwards. The keys that steer `open()` (in
`IJ_Prefs.txt` each has a leading dot, which `ij.Prefs.get` and `ij.Prefs.set`
add themselves):

| preference | what it decides |
|---|---|
| `bioformats.autoscale` | display range, and `run("8-bit")` scales by that |
| `bioformats.stackFormat` | Hyperstack vs Standard ImageJ: whether the channel axis survives |
| `bioformats.stackOrder` | XYCZT vs other |
| `bioformats.splitWindows` | whether each channel opens in a window of its own |
| `bioformats.groupFiles`, `bioformats.mustGroup` | whether opening one file opens its filename neighbors |
| `bioformats.windowless`, `bioformats.windowless.<Format>` | whether `open()` asks: only when both are false |

`autoscale` is the dangerous one: on by default, and always on in the
Windowless Importer, it sets each image's display range from its own data, so
every image gets a different range, and `run("8-bit")` scales by exactly that.

**A macro can read them, and set them for `open()`**: `call("ij.Prefs.get",
key, default)` and `call("ij.Prefs.set", key, value)` both work. Code that
depends on these values should check them at startup and refuse to run on a
machine configured differently; that is the only way to turn a silent
cross-machine divergence into a message. A result measured on one machine is
not portable unless the log records these values: the folder-size finding in
*Performance* holds only because `groupFiles=false` on the machine it was
measured on.

### `Bio-Formats Exporter` is about 4× slower than `saveAs("Tiff")`

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20: 4.2× on a
2464 × 2056 × 3 16-bit image, each writer at its best of three, warm] It writes
the same pixels, and does not prompt in a macro. There is no reason to use it
for TIFF.

### The ImageJ Bio-Formats importer has no reader cache

[TESTED, rulebook tests, Fiji 2.18, 2026-10-20: which classes are present, and a
cached reader from a script; the rest read from the class files of Bio-Formats
8.5.0's `bio-formats_plugins` jar] `loci/formats/Memoizer.class` ships with
Bio-Formats, but no class of the plugins jar names it. `ImportProcess` wraps its
`ImageReader` in a `FileStitcher`, `ChannelFiller`, `ChannelSeparator`,
`DimensionSwapper`, `MinMaxCalculator` and `TileStitcher`, never a `Memoizer`.
So reader construction and metadata parsing are paid on every open, in every
session. `loci.formats.tools.ImageConverter` (`bfconvert`) is absent from a
stock Fiji. `ImageReader`, `ImageWriter` and `Memoizer` are present and
reachable from a script, `eval("script")` in a macro included: a `Memoizer`
built there wrote its memo on the first `setId` and read the second from it.
That is the route to a cached reader.

### A TIFF saved from a Bio-Formats import keeps the file's original metadata as its Info text, and no OME field

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, Bio-Formats 8.5.0,
2026-12-03, a `.fake` file; key for key on 306 TIFFs converted from CZI, ND2
and LOF files and 8 from OIB, LIF, LSM, ICS and OME-TIFF files] The importer
writes the file's original metadata, the vendor's own keys, into the Info text,
and `saveAs("Tiff")` writes that text back whole. A fact Bio-Formats holds only
in its OME model never reaches Info, and an ImageJ TIFF carries no OME-XML:

| in the source file | after the import | the saved TIFF, through `open()` | the saved TIFF, through Bio-Formats |
|---|---|---|---|
| an original-metadata key | an Info line | the same line | a global metadata key |
| an original key with an empty value | **dropped** | — | — |
| an OME-only fact: channel name, emission wavelength, plane exposure | **not in Info** | **gone** | **gone**: `getChannelName` null, no plane |

- **Info is `key = value` lines, sorted as Java sorts strings.** Bio-Formats'
  own keys begin with a space (` SizeC = 2`), so they come first.
  `Location = <the source's path>` is sorted in among the original keys, not
  put last. A line holding no ` = ` continues the value above it. Numbers read
  as Java writes them: `0.0`, `1.0E-7`.
- **A key that repeats is numbered** (next entry), and a value that is not
  text, such as a per-plane list of lengths, is dropped.
- **From a file of several series, Info holds the global keys and the imported
  series' own.**
- **A byte search of the TIFF finds no key.** ImageJ writes Info as UTF-16,
  big-endian, so the key's text is not in the file as written. Read it
  through ImageJ: `getMetadata("Info")` on the open image, or the header
  alone (*A TIFF's Info reads from its header in about 1 ms*).
- **An OME-only fact is read from the source**, which `Location` names, while
  the source still exists.

### An original-metadata key that repeats is numbered `#1` to `#N` in the order it occurs, and the number is no channel index

**SILENT.** [TESTED, a survey of 1,242 CZI and 20 ND2 images, Bio-Formats
8.5.0 / ImageJ 1.54p, 2026-12-03] A key that occurs once is bare. A repeated
one becomes `key #1` … `key #N`, in the order the vendor's file lists it,
zero-padded to the width of its own N.

| read | result |
|---|---|
| ND2 `Name #1` as channel 1's name | **the last channel's name**, on 20 of 20 files |
| `key #1` of a key with 10 or more entries | **nothing**: it is `key #01` |
| one key's padding assumed for another | **wrong**: `…\|DeviceRef\|Id #01` sits beside `…\|BeamPathNode\|…\|Id #1` in one Info |

Pad each key to its own count, and read entry n as channel n only where a key
that names the channel says so.

### Find an original-metadata value by its exact key, never by a word in it

**SILENT.** [TESTED, a survey of 1,242 CZI images and a LIF file, Bio-Formats
8.5.0 / ImageJ 1.54p, 2026-12-03] Original metadata lists the hardware fitted
as well as what was used, and a word turns up where it means something else:

| search | what it finds |
|---|---|
| `CSU`, for a spinning disk | `Scaling\|AutoScaling\|CameraAdapter = CameraAdapter.1xCSU` on 1,198 widefield images |
| `Objective\|Name`, for the objective | the turret list `HardwareSetting\|Configuration\|Device\|Objective\|Name #k`, whose `#1` was not the objective in use on any of 1,237 images |
| `Pinhole`, in a LIF | `…\|Pinhole`, and also `…\|PinholeAiry`, `…\|EmissionWavelengthForPinholeAiryCalculation` and `…\|StedBeamSelectionPinholeCoupling` |

```
if (indexOf(info, "CSU") >= 0) disk = 1;        // SILENT: a widefield camera adapter
k = indexOf("\n" + info, "\n" + key + " = ");   // the whole key, at the start of its line
```

Reach the one in use through the key that refers to it. In a CZI,
`Information|Image|ObjectiveRef|Id` holds the Id of the objective in use. Find
the k whose `Information|Instrument|Objective|Id #k` equals it, and read that
objective's other keys at k.

### Bio-Formats' CZI plane exposure takes the experiment's first tracks, inactive ones included

**SILENT.** [TESTED, a survey of 1,234 CZI images with a track list,
Bio-Formats 8.5.0, 2026-12-03] The OME plane exposure of channel n is the n-th
track of the experiment's track list, counted by position, whether or not that
track was acquired. Where an inactive track's exposure differs from the
acquired ones, the OME exposure is wrong: 19 images, such as 10, 150, 150 and
150 ms for 150 ms on all four channels.
`Information|Image|Channel|ExposureTime`, in nanoseconds, matched the acquired
tracks on all 1,234.

### A slice label belongs to a `(c,z,t)` plane, not to a channel

**SILENT.** [TESTED] `setMetadata("Label", …)` and `getMetadata("Label")` are
the only per-plane text an ImageJ image carries. `Stack.setChannel(2);
setMetadata(…)` writes the label at the current z only; read the same channel at
another z and it is empty, so labeling a z stack channel by channel labels one
z plane only. **To label a channel, loop c × z × t. To read a label, set the
plane explicitly**: reading at whatever z the caller left current can land on an
unlabeled plane and report "no labels" for a file that has them.

### `Z Project` drops every slice label; the other common operations keep them

**SILENT.** [TESTED]

| operation | label survives? |
|---|---|
| `saveAs("Tiff")` → `open()` | **yes**, on every plane of a c × t series, and on a single plane whose label is in its property set or that carries no property (*On a single-plane image, any property can cost the slice label*) [TESTED, 2026-09-25, headless] |
| `run("Duplicate...", "duplicate")` | yes |
| `run("Duplicate...", "duplicate channels=N")` | yes: the copy keeps the ORIGINAL label |
| `run("Duplicate...", "duplicate slices=N")` | yes |
| `run("Merge Channels...", "… create")` | yes: a compacted slot keeps its source's label |
| `Subtract Background`, `Gaussian Blur` | yes |
| **`run("Z Project...")`** | **NO: dropped, both Average and Max, and with `all` exactly as without it** |

Anything relying on labels across a projection must re-apply them from the
source afterwards.

### Test "labeled by my code?" by an exact match: Bio-Formats writes labels of its own

**SILENT.** [TESTED] A freshly imported image is almost never unlabeled:

```
c:1/3 - Image1.czi #1            (3-channel CZI)
c:1/2 z:1/17 - ZStackImage       (2-channel, 17-slice LOF)
```

Match exactly against the labels you write, never by emptiness and never by
prefix. An emptiness test answers "no" on every Bio-Formats import; a prefix
test on `"Channel"` would accept an acquisition channel genuinely named
`Channel 1`.

### `Merge Channels...` with non-contiguous slots inserts no blank channels

[TESTED] `c1=[A] c3=[B] create` produces a two-channel composite. So original
channel numbers can be used as slots, and the result's channel order is their
rank among the slots used.

### A single-slot `Merge Channels...` produces no composite

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] With `create`,
or with its one slot from `c4` on, nothing happens: no window appears, every
source stays open, and no message says so. A following `rename()` names
whatever image was active. Without `create`, one slot from `c1` to `c3` makes
an RGB image named `RGB` and closes its source, unless `keep`.

### The merge result is named `Composite` for a z stack and `Merged` for a time series

**ABORT, or SILENT.** [TESTED] Identical option string,
channel count and plane count; only the axis differs:

| sources | result window |
|---|---|
| `c × z × 1`, a z stack | **`Composite`** |
| `c × 1 × t`, a time series | **`Merged`** |

The merge itself is correct in both: `c=2 z=1 t=4`, every plane present, slot
order intact. So `isOpen("Composite")` tests "the merge worked *and* the sources
were not a time series": a guard on it aborts on time-series input, and an
unguarded `selectWindow("Composite")` selects the wrong image or throws.
**Address the result by what survives, not by name.** A successful merge closes
its sources and leaves the result current, so without `keep` `nImages` falls by
one less than the number of sources. Test that, and `rename()` straight after
makes everything downstream name-stable.

### A `cN` slot sets the channel color only when every source is grayscale

**SILENT.** [TESTED] The mapping `c1` Red, `c2` Green, `c3` Blue, `c4` Grays,
`c5` Cyan, `c6` Magenta, `c7` Yellow is applied only when every source in the
merge carries a plain grayscale LUT. If any source has a non-gray LUT, every
source keeps the LUT it came with, and the grayscale ones stay gray. It is
all-or-nothing across the merge, not a per-channel fallback, and the colored
source can be first or last:

| sources | result |
|---|---|
| `c1`,`c2`,`c3` all grayscale | `ch1` Red, `ch2` Green, `ch3` Blue |
| `c1`,`c2` grayscale, `c3` Magenta | `ch1` **Grays**, `ch2` **Grays**, `ch3` Magenta |

**It bites hardest after a Bio-Formats import.** `color_mode=Default` colors the
channels the acquisition metadata names and leaves the rest alone, so a colored
fluorescence channel merged with an uncolored transmitted one gives a composite
whose remaining channels are mutually indistinguishable, with no error.

**Do not use the slot number as a color instruction; set the LUT after the
merge.** `setLut` with a linear ramp to the target color is byte-identical
across all 256 entries to the built-in `run("Red")` and friends [TESTED], so the
ramp costs nothing and lifts the seven-color ceiling:

```
// R, G and B: the target color, each 0 to 255
r = newArray(256); g = newArray(256); b = newArray(256);
for (i = 0; i < 256; i++) { r[i] = (i*R)/255; g[i] = (i*G)/255; b[i] = (i*B)/255; }
setLut(r, g, b);      // acts on the CURRENT channel; set it first
```

### `Split Channels` hands each channel the composite's own planes, with its LUT and range, and closes the composite

[READ, the 1.54p ChannelSplitter and HyperStackReducer; TESTED, rulebook tests,
Fiji 2.18 / 1.54p, 2026-12-09] On a composite, `run("Split Channels")` makes one
image per channel, titled `C<n>-<title>`, each holding the composite's own pixel
arrays: no plane is copied. Each keeps its channel's LUT and display range, and
in grayscale mode each is gray, with its channel's range. The composite is
closed. Its properties and Info text are not carried (*Bio-Formats,
`IJ.openVirtual`, `Merge Channels` and `Z Project` drop properties*).

So a split, and closing the channels not wanted, drops channels without a copy.
`Duplicate... channels=N` copies every plane it keeps, so taking the wanted
channels one by one holds them twice until the source closes.

### A channel LUT survives saving, projection and duplication; `run("RGB Color")` bakes it in

[TESTED] A channel LUT survives `saveAs("Tiff")` and reopen, `Z Project` (Max
and Average alike), and `Duplicate channels=N`. `run("RGB Color")` bakes it into
the values: a Magenta channel at value 200 flattens to `R=200 G=0 B=200`.

### `run("RGB Color")` converts a plain image in place, and makes a new window from any composite

**SILENT, or HANG.** [TESTED; the one-channel composite and the composite with
z planes, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20]

| source | result |
|---|---|
| a plain single-channel image | **converts IN PLACE** |
| a composite of one plane per channel, one channel or several | **new window**, titled `<source> (RGB)`; source untouched |
| a composite with z planes | **asks first**, *Convert to RGB*: unattended, a HANG |

A plain image converted directly is destroyed: the window is still open and
`isOpen()` still returns true, it is simply RGB now. Convert a throwaway
duplicate and locate the result by `bitDepth() == 24`.

### Image properties

#### `Property.set(key, value)` keeps named text on the image, not on a plane

[TESTED, headless; read from the 1.54p class files first] Image
properties are the place for a value that has to travel with a file: a slice
label belongs to a (c,z,t) plane and can be lost by a projection, and the Info
text is free text Bio-Formats and other plugins write into.

| call | behavior |
|---|---|
| `Property.get(key)`, key absent | `""`, never 0 |
| `Property.getNumber(key)` | the stored text parsed as a number; **NaN** when absent or when the text is not one number (`"84,85,83"` is NaN, so a list is split by hand) |
| `Property.set(key, "")` | **removes the key**. `Property.get` then returns `""`; a stored `"0"` is kept |
| a key with dots, a comma-separated value | kept verbatim, including a 7999-character list of 2000 values |

Read a value back as text and convert it yourself, and assign it before it goes
into a user function: `G(Property.get("k"))` aborts (*2. A string-returning call
may not lead an operator*).

#### Bio-Formats, `IJ.openVirtual`, `Merge Channels` and `Z Project` drop properties; `Duplicate` and a TIFF round trip keep them

**SILENT.** [TESTED, headless; read from the 1.54p class files first;
the commands that make a new image and the Info text, rulebook tests, Fiji 2.18 /
1.54p, 2026-12-03; `Concatenate` headless, under `-batch` and under `-macro`
with the ImageJ window hidden and shown, 2026-12-04]

| operation | properties survive? |
|---|---|
| `run("Duplicate...", "duplicate")` with a traced selection, and with a rectangle after `Restore Selection` | **yes**: Duplicator copies the whole set onto every copy, with no batch-mode branch in the bytecode |
| `run("Duplicate...", "duplicate channels=N")` | **yes, every key**, including keys naming channels the copy no longer holds |
| `Add Selection`, a positioned per-frame overlay entry, `Select None` | yes |
| `saveAs("Tiff")` → `open()`, single plane, c × t series, a whole time series | **yes** |
| `Ext.openImagePlus` (Bio-Formats) of a file that carries them | **NO**, and the value is not in the Info text either |
| `IJ.openImage` (script) of a TIFF that carries them | **yes**, slice labels too [TESTED 2026-10-03] |
| `IJ.openVirtual` (script, a virtual stack) of the same TIFF, and `run("TIFF Virtual Stack...", "open=[...]")`, the same opener | **NO**: `getProp` returns null, though the slice labels survive [TESTED 2026-10-03]. The Info text, the calibration and a composite's mode, channel LUTs and display ranges are kept [READ, the 1.54p FileInfoVirtualStack and CompositeImage; TESTED, rulebook tests, 2026-12-09] |
| `saveAs` of that Bio-Formats-opened image | no: there is nothing left to save |
| `run("Merge Channels...", "... create")`, `run("Z Project...")`, `run("Make Substack...")`, `run("Split Channels")`, `run("Stack to Images")`, `run("Re-order Hyperstack ...")`, `imageCalculator("Add create stack", ...)` | **NO, and the Info text goes too**. Calibration is kept |
| `run("Concatenate...")` | **NO**. The Info text is kept, **unless the first source is in a window** and `keep` is off: it closes its sources before it copies the first one's Info, and closing a window empties an image's properties |
| `run("Scale...", "... create")`, `run("Reduce Dimensionality...", "... keep")`, `run("RGB Color", "slices keep")`, `Crop`, `8-bit`, `Hyperstack to Stack`, `Stack to Hyperstack`, `Make Composite` | yes, and the Info text |

- **The TIFF header still holds them** after `IJ.openVirtual`:
  `Opener.getTiffFileInfo(path)[0].properties`, key and value alternating
  [TESTED 2026-10-03]. **It is a static method**:
  `new Opener().getTiffFileInfo(path)` is "not a function" on Nashorn, so a
  script that reads it that way silently finds no properties.
- **`Duplicate` adds a key of its own, `UniqueName` = `true`**, to the copy of
  an image that is neither a hyperstack nor a composite: one plane or a plain
  stack. A hyperstack's or a composite's copy gets none, and the source never
  does. A TIFF keeps it [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-12-09;
  read from the 1.54p Duplicator first: the hyperstack branch returns before
  the line that sets it]. So a copy saved and the image itself saved are not
  the same file: they differ by that key.

#### On a single-plane image, any property can cost the slice label

**SILENT.** [TESTED; the mechanism read from the 1.54p class
files] FileSaver writes a one-plane image's label as its only slice label.
FileOpener puts a lone slice label back as the PROPERTY `Slice_Label`, and then,
if the file carried any properties, `setProperties` **replaces** the whole
property set with the file's. So a fresh plane labeled with
`setMetadata("Label", ...)` and given any property comes back from `saveAs` →
`open()` with **no label**, in either order of the two calls. A multi-plane
image keeps its labels, which are stored per plane.

**A `Duplicate` makes it safe** [TESTED]. It copies the label into
the copy's property set as `Slice_Label`, which is then saved and restored with
the rest: a labeled single-plane image, given properties and cropped by
`Duplicate`, gives a copy with both its label and its keys, whether the label
came from disk or was set in memory. A bare `saveAs` of the single-plane image
itself is the case that loses it.

**A label read from disk is safe** [TESTED, 2026-10-26, Fiji 2.18 under
`-batch`, every save in batch mode]. `open()` puts the lone label back as the
property `Slice_Label`, and a later save writes it with the rest. A one-plane
TIFF labeled on disk, opened (also after a byte-for-byte `File.copy`), given
properties and saved by a bare `saveAs("Tiff")`, comes back labeled. So does a
`Duplicate` crop of it saved as a ZIP. The loss needs a label set in memory on
a plane whose property set holds no `Slice_Label`: a new image, or one a merge
or calculator made. In that case, save through a `Duplicate`.

**`Property.setList` drops it** [TESTED, rulebook tests, Fiji 2.18 / 1.54p,
2026-11-21, headless]. A `Duplicate` of one plane of a stack is a one-plane
image carrying that plane's label as `Slice_Label`. `Property.setList` with a
list that holds no `Slice_Label`, as a stack's never does, replaces the set and
the key goes with it. `getInfo("slice.label")` and `getMetadata("Label")` then
read `""`, except that a label `getMetadata` read before the `setList` it
still reads after, so a read in memory says nothing about what a save keeps.
Saved as a ZIP or a TIFF and opened, every such copy came back with no label,
and a `Duplicate` made after the `setList` carried none either.

- **With an Info note and no `Slice_Label`, the label is the title and the
  note**: `getMetadata("Label")` reads the image's title, a line break, then the
  Info text, in memory, and again after the file is opened, when the title is
  the file's. A test for an empty label does not catch it.
- **Put the label back with `Property.set("Slice_Label", label)`** after the
  `setList`. It then reads in memory and after a ZIP or a TIFF round trip, with
  an Info note or without. `setMetadata("Label", label)` after the `setList`
  reads in memory and is lost by the save. With both set to different labels,
  `getMetadata("Label")` reads the plane's in memory and `Slice_Label`'s once
  opened.
- **A multi-plane image keeps every plane's label** through `Property.setList`
  and a save: one frame of a 2-channel series, one frame of a one-channel
  `1 × z × t` series, and a plain z stack labeled with `setMetadata`.

```
props = Property.getList;             // a stack's list: no Slice_Label
setSlice(t);
label = getMetadata("Label");
run("Duplicate...", "title=frame");   // one plane
Property.setList(props);
Property.set("Slice_Label", label);   // without it the saved frame opens unlabeled
```

#### `setMetadata("Info", "")` removes the Info text; `Property.set("Info", "")` leaves it

**SILENT.** [TESTED, 1.54p headless, 2026-10-16] The Info text
(Image › Show Info; what `FileOpener` and Bio-Formats put on an image, which a
TIFF of a converted CZI carries at ~650 KB) lives in the image's OBJECT store,
`getProperty("Info")`. `Property.*` works on the separate TEXT store.

| call | Info afterwards | a `Duplicate` of it | the saved TIFF |
|---|---|---|---|
| `setMetadata("Info", "")` | **gone** (null, not an empty string) | none | no Info block |
| `imp.setProperty("Info", null)`, from a script | gone | none | no Info block |
| `Property.set("Info", "")` | **untouched**, all of it | all of it | the same size to the byte |

- **Nothing else moves.** Pixels, calibration, every text property, slice
  labels, LUTs, display ranges and overlay entries came back identical, on 8-,
  16- and 32-bit images, a composite, a single plane and a c × t series; an
  image with its Info dropped measured identically to 9 decimals.
- **Calibration is not in Info.** Pixel size is the TIFF resolution tags plus
  `unit=` in the description, so dropping Info cannot touch it.
- **Dropping n characters shortens the TIFF by exactly `2n + 12` bytes**: UTF-16
  text, one (type, count) pair in the metadata header, one byte count. ImageJ
  writes no Info block at all for an empty or absent one.
- **`Duplicate` copies Info to every copy**, so a crop carries the source's
  whole Info unless it is dropped first.
- **`Merge Channels`, `Z Project`, `Split Channels` and others drop it**, and
  `Concatenate` drops it when the first source is in a window (*Bio-Formats,
  `IJ.openVirtual`, `Merge Channels` and `Z Project` drop properties;
  `Duplicate` and a TIFF round trip keep them*). Read the source's Info first,
  and set it on the result with `setMetadata("Info", ...)`.

---

## Text and file I/O

### `File.openAsString` adds a line break to a file that does not end in one

**SILENT.** [TESTED] A 6,000-byte file with no line break at its
end reads 6,001 characters; `"abc\n"` reads 4, none added. `File.openAsRawString`
adds nothing: `File.openAsRawString(path, n)` reads `n` bytes, and with no `n` it
read a 2,000,000-byte file whole.

### A bare number in a string loses digits

**SILENT.** [TESTED, 1.54p, `ij.ImageJ -batch`, 2026-10-15] A number
concatenated into a string is formatted by the interpreter, not written out:

| value | `"" + value` | `d2s(value, n)` |
|---|---|---|
| `getTime()`, 1792099677956 | `1.7921E12` | `1792099677956` (n = 0) |
| 123456789012 | `1.2346E11` | |
| 1234567 | `1234567` | |
| 0.086250007 | `0.08625` | `0.086250007` (n = 9) |

Whole numbers that fit a Java `int`, up to 2147483647, are written in full.
Every other number is rounded to four decimals, to four significant digits below
0.1, and to nine digits in all above 10^5 (`123456.789`, `98765432.1`), and its
trailing zeros are dropped; from 10^9 (2147483648 for a whole number), and below
10^-5, it is written in scientific notation with four decimals: `2.1475E9`,
`9.9000E-6` [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20; read from
`Interpreter.toString` and `IJ.d2s(x, 4, 9)`]. So a timestamp, a file size or a
pixel count written bare into a file name, a log or an option string loses its
digits silently; `"known=" + 0.086250007` sets a pixel size of 0.08625. **Write
every number that leaves the macro through `d2s(x, n)`**, or, where every digit
counts, `String.format("%.17g", x)` (*Plugins*). Arithmetic does not change the
format: `0.1 * 3 * 10`, a rounding error above 3, concatenates as `3`. A user
function's value put straight into a string is the exception: Java writes it in
full, so `"" + F()` and `print(F())` give `0.30000000000000004` where `x = F();
"" + x` gives `0.3`. So is `Dialog.getNumber()`: a field holding 7 gives `7.0`
from `"" + Dialog.getNumber()`, and `7` through a variable [TESTED, rulebook tests,
Fiji 2.18 / 1.54p, 2026-12-29]. `String.join` and `Array.print` differ again: they give
every number that is not a whole `int` four decimals and keep the zeros, so `0.1
* 3 * 10` prints `3.0000` beside a `3`, and 2147483648 prints `2147483648.0000`.

### `saveAs("ZIP")` is lossless, and `open()` gives back everything a TIFF does

[TESTED, 1.54p headless, 2026-10-16] ImageJ's TIFF writer cannot
compress; `saveAs("ZIP", path)` is its one lossless compressed format. It runs
the same `TiffEncoder` into a deflate `ZipOutputStream`, so the file holds one
entry that is the ImageJ TIFF, every metadata block included.

- **The entry is byte for byte what `saveAs("Tiff")` writes**, for every
  multi-plane image. **A one-plane image's entry is longer by `2n + 12` bytes**
  (n characters of slice label): the ZIP also stores the label as a labels
  block, where the TIFF keeps it only as the `Slice_Label` property. Same pixel
  bytes; it reopens identical, except the label of a one-plane image that
  carries properties but no `Slice_Label`, which both formats lose (*On a
  single-plane image, any property can cost the slice label*).
- **`open()` on the `.zip` gives back the image exactly**: every pixel (8-, 16-
  and 32-bit, NaN included), calibration, text properties, slice labels, LUTs,
  display ranges, overlay entries and their per-frame positions, and the frame
  interval. `IJ.openImage` from a script gives the same. Measurements read
  identically to 9 decimals.
- **The opened image's title is the entry's name, which is the ZIP file's
  name** with `.tif` for `.zip`, whatever the image was called when it was
  saved [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20];
  `getInfo("image.filename")` is the `.zip`. Name things from the file, not the
  title.
- **`Opener.getTiffFileInfo` on a `.zip` returns nothing**: reading properties
  out of a TIFF header (*Image properties*) does not reach inside a ZIP.
- **Size and cost**, three real 3-channel 16-bit crops (0.8 MB each without
  Info), best of 15 on one desktop: 2.34 MB as TIFF, 1.10 MB as ZIP; save 1 ms
  against 37, open 4 ms against 7.

### `open()` on a half-written TIFF or ZIP returns an image and carries on

**SILENT.** [TESTED, 1.54p headless, 2026-10-16] A file cut to half
its length, TIFF or ZIP alike: `open()` neither stops the macro nor leaves the
previous image current; a new image arrives and the macro goes on. The ZIP
prints `java.io.EOFException: Unexpected end of ZLIB input stream` to the
console; the TIFF says nothing. So an interrupted save is invisible to a reader
of either format; what the returned pixels hold was not examined.

### `open()` on a ZIP holds the inflated file beside the image: about twice the image at the end of the read

**ABORT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, Java 21, 2026-12-09; read
from the 1.54p `Opener.openZip`, `TiffDecoder` and `RandomAccessStream`]
`Opener.openZip`, which `open()` runs on a `.zip`, hands the entry's stream to
`TiffDecoder`, which wraps it in a `RandomAccessStream`, and `FileOpener` reads
every plane through that same stream. A `RandomAccessStream` over an
`InputStream` keeps every block it has read, so that it can seek back. So at
the end of the read it holds the whole inflated TIFF while the image holds its
planes: about twice the image, where the same image saved as a TIFF opens at
about once (*Running out of memory aborts the macro on the line that ran out*).
A 300 MB stack of 500 × 500 16-bit planes opened as a TIFF under a 512 MB
heap, and as a ZIP ran out of memory there.

**Read the planes from a fresh stream of the entry.** The header read as
`openZip` reads it, that stream closed, and the planes read from a new
`ZipInputStream` of the same entry through `Opener`'s own `openTiff2` (not
public in 1.54p, so reached by reflection) opened the same ZIP under 512 MB,
with the same pixels. `FileOpener` reads from the stream the file info holds,
and the stream it is given keeps nothing. A ZIP whose TIFF is compressed, or
holds more than one image record, needs `openZip`'s own route.

```
open(path);                    // a .zip: twice the image at the end of the read
// Nashorn only: Java.type and Java.to do not exist on Rhino
eval("script", "var p = '" + replace(path, "\\\\", "/") + "', Z = Java.type('java.util.zip.ZipInputStream'), F = Java.type('java.io.FileInputStream');"
	+ "var z = new Z(new F(p)), e = z.getNextEntry(), TD = Java.type('ij.io.TiffDecoder');"
	+ "var info = new TD(z, e.getName()).getTiffInfo(); z.close();"
	+ "if (info[0].inputStream != null) info[0].inputStream.close();"
	+ "var d = new Z(new F(p)); d.getNextEntry(); info[0].inputStream = d;"
	+ "var O = Java.type('ij.io.Opener'), m = O.class.getDeclaredMethod('openTiff2', Java.type('ij.io.FileInfo[]').class);"
	+ "m.setAccessible(true); var imp = m.invoke(new O(), Java.to([info], 'java.lang.Object[]')); d.close(); imp.show();");
```

### `split` splits on each character of its separator and drops empty values, except with `","`, `";"`, `"\n"` or a regex

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20; read from
`Functions.split` and `Tools.split`] A separator of several characters is a
set: `split("a-b_c", "-_")` gives three values. Such a split drops empty
values, so `split("a\t\tb", "\t")` gives two, and an empty field of a
tab-separated line moves every later one left. With no separator it splits on
white space, the same way. An empty string gives no values at all, whatever the
separator. Three cases differ:

- `"\n"` reads lines: `"\r\n"`, `"\r"` and `"\n"` each end one, so a CRLF file
  leaves no `"\r"`. An empty line is kept as `""`: `split("a\n\nb", "\n")` gives
  three parts. A last line break adds nothing.
- `","` and `";"` split on that character and keep every value:
  `split("a,,b,", ",")` gives four, the last `""`.
- A separator in parentheses is a regular expression and keeps every value:
  split a tab-separated line with `"(\t)"`.

### `File.delete()` as a bare statement prints `1` to the Log

**SILENT.** [TESTED] It echoes its return value, a bare `1` per call. Assign the
result to suppress it: `ok = File.delete(p);`

### A save onto a file another program has open stops the macro; renaming the file onto itself tests for it

**ABORT, late.** [TESTED headless and against Excel, Fiji 2.18 / 1.54p, Java 21,
Windows 11, 2026-12-21] Excel denies writing on every file it has open, and
`File.saveString`, `File.append` and `saveAs("Results", path)` onto one stop the
macro there, with the run's results unsaved. `File.delete(path)` returns `0`, goes
on and leaves the file. `File.rename(path, path)` tests for it: `0` while another
program denies writing, `1` for a free file, a read-only one and one only being
read. It changes nothing and takes under 0.2 ms.

```
ok = File.rename(path, path);
if (ok == 0) waitForUser("File in use", "Close this file, then press OK:\n" + path);
```

It returns `0` for a missing file too, so test `File.exists(path)` first. The
lock is a Windows one: on macOS and Linux the save goes through [ASSUMED].

### `File.copy(from, to)` copies byte for byte, and aborts when `from` is missing

**ABORT, late.** [TESTED headless, Fiji 2.18, 2026-10-16; the missing source,
rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] A 2-channel 3-frame TIFF copied with
`File.copy` came back byte for byte and opened with the same dimensions; the
call returned `0`, so its value is no success flag. A source that does not
exist stops the macro on that line: `Source file does not exist`. Test
`File.exists(from)` before the copy where the file may be gone, and
`File.exists(to)` after it. Assign the result, as with `File.delete`.

### Escape text for a JavaScript literal by looping over its characters, not with `replace()`

**SILENT.** [TESTED headless, 1.54p, 2026-10-06; the one-character pattern,
rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, and read from the 1.54p
`Functions.replace`] Building a JavaScript string literal for
`eval("script")`, the obvious escapes went wrong:

| call | result |
|---|---|
| `replace("a\nb", "\n", "\\\\n")`, at the top of a macro or inside a function | `a\\nb`, **two** backslashes: the script receives a literal backslash-n, not a line break |
| `replace("a\"b", "\"", "\\\\\"")` | `a\\"b`, which **ends the JavaScript literal** at the quote |

A pattern of one character is replaced literally, so every backslash in the
replacement arrives; a longer pattern is a regular expression, whose
replacement turns `\\` into one. The same replacement string therefore gives
one backslash or two depending on the pattern's length. The fix needs neither
case: build the literal one character at a time with `substring`, mapping
a backslash to two, a quote to backslash-quote and a line break to backslash-n
(`fromCharCode(92)` for the backslash). That form round-tripped a string holding
a quote, a backslash and a line break exactly.

### `getDirectory()` returns backslashes on Windows, and a generated macro's string literal reads them as escapes

**SILENT, or ABORT, late.** [TESTED, Windows 11] Every keyword
form returns the path with backslashes and one at the end: `getDirectory("temp")`
is `C:\Users\…\Temp\`, and so are `home`, `imagej`, `startup`, `plugins`,
`macros`, `luts`, `cwd`, `preferences`, `downloads`, `getDir`, and
`File.directory`. `getDirectory("image")`, `getInfo("image.directory")` and
`File.getDirectory(path)` give the separators the image was opened with. File
functions take either. Written into the text of a macro that is then run, the
path is read as escapes:

| the literal in the generated macro | what the string holds |
|---|---|
| `"C:\Users\me\AppData\Local\Temp\x.txt"` | `C:UsersmeAppDataLocalTempx.txt`: a backslash before a letter is dropped |
| `"C:\temp\new\x.tif"` | `C:`, a tab, `emp`, a line break, `ewx.tif` |
| `"C:\Users\me\AppData\Local\Temp\"`, the directory alone | the last `\"` escapes the quote, and the line stops with `';' expected` when it runs |

```
d = getDirectory("temp");
code = "open(\"" + d + "x.tif\");";                        // SILENT or ABORT in the generated macro
code = "open(\"" + replace(d, "\\\\", "/") + "x.tif\");";  // works: forward slashes, on every platform
```

Doubling each backslash (`replace(d, "\\\\", "\\\\\\\\")`) also reads back
exactly. A path passed as an argument (`runMacro(path, d)`) or in an option
string is not a literal and needs neither [ASSUMED: only the tokenizer reads
escapes].

### `print("\\Clear")` creates the Log window

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, with an ImageJ instance;
`IJ.log` opens the Log before it reads the command] `print()` creates the Log
window, and that includes `print("\\Clear")`. A clear at the top of a macro,
written to keep a previous run's lines out of this one's, raises an empty window
over whatever the operator was looking at before the macro has asked them
anything. Clear on the first line actually printed instead, a one-line guard
around the first `print`, so the window appears only when there is something in
it.

### A Log cleared for a progress readout loses its per-item lines

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, with an ImageJ
instance: the clear deletes every earlier line] `print("\\Clear")` before each
update makes the Log show
one current figure instead of a scrolling column, the right readout for a long
unattended pass. It also deletes every per-item line printed since the last
update, and those lines are usually the only record of which item was skipped,
failed or excluded, beside a summary that reports only how many. Pick one per
pass; with the progress readout, the per-item records go somewhere that
survives: a CSV, or a buffer flushed after the loop ends. **Closing the Log at
the end of a run is the same**: safe only once something else carries the
report, which in practice means a dialog the operator has to dismiss.

---

## Plugins

### A plugin's option-string keywords change between builds

**SILENT.** [OBSERVED across builds; one install cannot test it] Tubeness,
Analyze Skeleton, Remove Outliers and adaptiveThr have all changed keywords
across versions. Confirm each keyword with the Recorder against the installed
build, and guard the call with an `nImages` check so a plugin that silently
failed produces an error rather than downstream nonsense.

### An option value containing a space needs brackets

**SILENT.** [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20;
headless and `ij.gui.GenericDialog`] `title=[My preview]`, not `title=My
preview`. Without brackets the value truncates at the first space, and the rest
is read as a key the dialog does not have: `run("Duplicate...", "title=Gap
values")` names the copy `Gap`.

### Calling Java with `call()`

#### `call()` needs an exact `String` signature

**ABORT.** [TESTED] `call("java.lang.String.valueOf", "x")` stops the macro with
`Could not find the method valueOf with 1 parameter(s)`: `valueOf(Object)`
exists, `valueOf(String)` does not. An argument that parses as a number is
retried as an `int` parameter, nothing else.

#### A number crosses into a `call()` as text, and only `String.format("%a", n)` or `"%.17g"` carries it exactly

**SILENT.** [TESTED] `"" + n` keeps four decimals, or four
significant digits below 0.1; `d2s` stops at 9, since `IJ.d2s` caps the decimal
places at 9. Neither is exact. `String.format("%a", n)` writes the double in hex
(`0x1.058fcd6e9be09p9`), exact and locale-free, and `Double.parseDouble` reads
it back to the same bits (6 of 6 values; the macro's own `parseFloat` reads it
too). `String.format("%.17g", n)` is exact too [TESTED, `parseFloat` read 6 of 6 values back], and it is the one to use in a `run()`
option string, where hex arrives as 0 outside headless (*Outside headless, an
option value starting `0x` is a hexadecimal integer, so `String.format("%a", x)`
arrives as 0*). Use either for any cut a compiled class must apply exactly as a
built-in would.

#### A `call()` whose method returns null gives the number 0, not `""`

**SILENT, then ABORT, late.** [TESTED: GUI, Fiji 2.16; headless,
Fiji 2.18, 2026-10-07] `r = call("ij.WindowManager.getFrame", "no such window")`
does not abort. `r` holds the number 0: `"" + r` is `"0"`, `r == 0` is true,
`r == ""` is **false**. The first string function on it stops the macro with
`String or array expected` (`lengthOf(r)` did). **A test for "nothing came back"
written as `r == ""` never fires**, and the 0 flows on until something treats it
as text. Do not `call()` a method that can return null where "nothing" is a
possible answer; ask a built-in first (`isOpen("Log")` before
`getFrame("Log")`).

#### A `call()` naming a class that is not on the class path aborts the macro

**ABORT, late.** [TESTED: headless, Fiji 2.18] `r =
call("NoSuchClass.hello")` stops the macro there; headless nothing is printed
and the launcher exits 0. Where the class may be missing (a jar not installed),
look it up inside a guarded eval first [TESTED, rulebook tests, Fiji 2.18 / 1.54p,
2026-12-29]:

```
found = eval("script", "try { Packages.java.lang.Class.forName('" + name + "', true, Packages.ij.IJ.getClassLoader()); 'yes'; } catch (e) { 'no'; }");
```

### Outside headless, an option value starting `0x` is a hexadecimal integer, so `String.format("%a", x)` arrives as 0

**SILENT.** [TESTED, `Set...` on a 32-bit image and `Set Scale`'s
known distance, read back exactly; under the launcher's `-batch` without
`--headless`, where `ij.gui.GenericDialog` reads the options as in the GUI, and
headless; the GUI itself not run] `GenericDialog.getNextNumber` reads text that
starts `0x` with `Integer.parseInt(..., 16)`, and 0 when that fails, which it
does for every hex float. Headless, `HeadlessGenericDialog` reads every value
with `Double.parseDouble`, so the same macro is exact there.

| text in the option | `ij.gui.GenericDialog` | headless |
|---|---|---|
| `String.format("%a", x)`: `0x1.8p1`, `0x1.c48c6001f0acp2` | **0**; as Set Scale's known distance, the scale removed | exact |
| `-0x1.c48c6001f0acp2`, negative | exact: it does not start `0x` | exact |
| `0x10` | 16 | not run |
| `String.format("%.17g", x)` | **exact**, every value | exact |
| `String.format("%.16g", x)`, `d2s(x, 9)`, `d2s(x, -9)` | the value rounded: `sqrt(50)` arrives changed by each, `1/3` by both `d2s` | the same |
| `"" + x` | 4 decimals (*A bare number in a string loses digits*) | the same |

**Write a number into an option string with `String.format("%.17g", x)`**:
17 significant figures read back to the same double. `d2s` cannot carry one, at
9 decimals or 9 significant figures. `String.format` follows the JVM's default
locale (`en_US` where tested); under a locale with a decimal comma it would
write one [ASSUMED].

### MorphoLibJ's `Size Opening 2D/3D` labels at 4-connectivity; `Analyze Particles` traces at 8

**SILENT.** [TESTED] `BinaryImages.areaOpening` builds a
`FloodFillComponentsLabeling(4, 16)`. Two 15-pixel blocks touching only at a
corner are one 30-pixel object to `Analyze Particles` and two 15-pixel objects
to Size Opening, so a 21-pixel gate keeps the pair in one and drops both halves
in the other. On real masks the two differed by 0 to 53 pixels, never erroring.
From script, `componentsLabeling(ip, 8, 32)` agrees with `Analyze Particles` to
the pixel. Size Opening's option key is `min=` (the dialog's first word).

- **MorphoLibJ comes from the IJPB-plugins update site, not stock Fiji**: a hard
  dependency on every machine that runs the macro. `List.setCommands;
  List.get("Size Opening 2D/3D")` is `""` where it is missing.

### `run("Convolve...")` does not normalize its kernel unless the options say `normalize`

**SILENT.** [TESTED] The 8-neighbor kernel `[1 1 1 / 1 0 1 / 1 1 1]` on a 0/1
image returns the neighbor COUNT: the middle of a line reads exactly 2.
Normalized it would read 0.25, and an endpoint window of
`setThreshold(0.5, 1.5)` would select nothing on every image, with no error.
That is in the GUI. **Headless the kernel is not read at all** and the dialog's
default is applied instead, with exactly that result (*Headless*).

### `Find Connected Regions` opens a Cancel window on every call unless ImageJ is headless

**SILENT, headless.** [TESTED: the bytecode of VIB_ 4.0.0 and VIB-lib 2.2.0,
Fiji 2.18] The menu command (`util.Find_Connected_Regions`)
passes its options to `util.FindConnectedRegions.run(imp, diagonal,
imagePerRegion, imageAllRegions, showResults, mustHaveSameValue,
startFromPointROI, autoSubtract, valuesOver, minPoints, stopAfter, noUI)` with
`noUI` false, always. So every call makes a `CancelDialog` visible and shows its
result, in the GUI and under the `-batch` launcher alike, and a loop of
labelings floods the screen with windows; under `--headless` the dialog cannot
be built and the command fails silently: no error, and an all-0 image titled
`All connected regions (still generating...)`. With `noUI` true the class shows
neither and labels the same: on 47 cells and 94 masks, label for label and voxel
for voxel against the command. Both reset the system
Results table. `Results.allRegions` is the 16-bit label image, numbered in scan
order, with the source's calibration; call it from script and show it yourself,
which in batch mode keeps it hidden:

```
code = "(function() { try {"
	+ " var imp = Packages.ij.WindowManager.getImage(" + d2s(id, 0) + ");"
	+ " var res = new Packages.util.FindConnectedRegions().run(imp, true, false, true,"
	+ " false, false, false, false, 100.0, 1, (-1 | 0), true);"
	+ " var out = res.allRegions; if (out == null) return 'NONE';"
	+ " out.setTitle('Labels'); out.show(); return '' + out.getID();"
	+ " } catch (e) { return 'ERROR|' + e; } })();";
answer = eval("script", code);    // "" when the script did not run at all
```

### `Find Connected Regions` makes a pass over the whole stack for every region it finds

**SLOW.** [TESTED, 2026-10-22: VIB-lib 2.2.0's bytecode, and its
labels against a compiled flood on 1,491 masks] After each region it finds, kept
or dropped, `util.FindConnectedRegions.run` loops over every voxel of the stack
to retire that region's points, and it writes each kept region's label in
another full pass. A labeling costs about (regions found + regions kept) x
voxels, whatever the regions' size. On 300 x 300 x 36 masks: 0.3-1.7 s for 17-70
regions, 10-20 s for 800-1,300, against 15-50 ms for one flood per region
compiled in Groovy (*Compiled speed from a macro, with nothing to install*),
label for label the same.

What the class gives with the arguments above (an all-regions image, values
over 100, no same-value test), for a labeler that must equal it:
- a region is voxels **over** 100 (strictly), joined through the 6 face
  neighbors, or all 26 with `diagonal`, with no wrap at the edges; channels
  and frames count as planes;
- regions are numbered 1..N **in raster order (z, y, x) of their first voxel**,
  with no gap: one under `minPoints` voxels (`count >= minPoints` keeps) takes
  no number;
- `allRegions` is 16-bit, 0 elsewhere, with the source's calibration, the
  class's `backgroundAndSpectrum(min(N, 255))` LUT and a display range of 0 to
  max(N, 255); a label past 65535 wraps to 0, and at 32,768 regions a message
  window opens even with `noUI` [read from the bytecode];
- **with no region it is an all-0 image, never null**: the `'NONE'` branch
  above does not run [TESTED];
- a one-plane 8-bit image fails: the call above ended the run on a 7 x 5
  image [TESTED once]; 16-bit and RGB inputs throw [read from the bytecode].

### `run("TrackMate", ...)` gives a macro its result only through `save_to=`

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, TrackMate 8.1.6, 2026-11-21] TrackMate
ships with Fiji. Its macro call opens the image named by `image_path=`,
`image_id=` or `image_name=` (else the current one), detects, links, and with
`save_to=` writes a TrackMate file, which is the only result a macro can read
back. Each rule below was checked headless.

#### It starts from the settings the TrackMate window saved last

**SILENT.** `~/.trackmate/lastusedsettings.xml`, which the window rewrites at
every step, supplies the detector, the tracker, all their settings, the quality
filter, and every spot and track filter. The options change only the keys they
name. A track filter left there (`NUMBER_SPOTS` above 15) removed the only
track of a 10-frame series, so the same line gives different tracks on two
machines, or before and after anyone uses the window. No option turns this off.
Move the file aside for the call:

```
last = getDirectory("home") + ".trackmate" + File.separator + "lastusedsettings.xml";
moved = File.exists(last);
if (moved) q = File.rename(last, last + ".kept");
run("TrackMate", options);                       // the built-in defaults, plus the options
if (moved) q = File.rename(last + ".kept", last);
```

#### Its booleans read as true only from the word `true`

**SILENT.** `subpixel=`, `median=`, `use_gui=` and `display_results=` are true
for `true` in any case, and false for anything else, with no message. A macro
boolean concatenates as `1` (*`"" + true` is `"1"`*), so
`"subpixel=" + sub` turns sub-pixel localization off: the spots sat on whole
pixels.

```
run("TrackMate", "... subpixel=" + sub);         // SILENT: subpixel=1, read as false
if (sub) word = "true"; else word = "false";
run("TrackMate", "... subpixel=" + word);        // works
```

#### `channel=` past the image's channel count reads another plane

**SILENT.** Nothing compares it with the image. On 2 channels and 4 frames,
`channel=3` read each frame's spots from channel 1 of the next frame, and the
last frame's from its own channel 2. Check `channel <= nChannels` (from
`Stack.getDimensions`) before the call.

#### A frame interval of 0 is written as 1 `sec`

**SILENT.** The file says `timeinterval="1.0"` and `timeunits="sec"`, so speeds
per frame are labeled per second. An image with no frame interval is common
(*The Bio-Formats importer's z step is `PhysicalSizeZ`, and its frame interval
`TimeIncrement`, else the mean `DeltaT` step*; *A global `Set Scale` overrides
every image's own calibration*). A unit set on the image is kept:
`Stack.setFrameInterval(1); Stack.setTUnit("frame");` before saving gave
`timeunits="frame"`.

#### A time series stored as z is tracked as one 3D frame

**SILENT.** The window asks whether to swap z and t. The macro call does not:
10 frames stored as 10 slices gave `nframes="1"` and no track.
`Stack.setDimensions(c, 1, n)` first makes them frames (*`Stack.setDimensions`
re-labels the axes and moves no pixels*).

#### A failed run, or an option it does not know, returns normally

**SILENT.** Every failure is a log line and a return, and headless the log
goes to standard output only (*Unattended, `getInfo("log")` is `""`*). A
missing image saved nothing, and the macro went on. A mistyped key
(`max_gap_frames=6` for `max_frame_gap=`) was dropped and the default, 2, used.
Delete the `save_to=` file before the call and test that it exists after.

### An `Ext.` name present in the jar may still be unrecognized

**ABORT, late.** [TESTED, Bio-Formats 8.1.1 and 8.5.0]
`Ext.getImageCreationDate(d)` is registered and returns the acquisition
timestamp, or `""` where the format carries none.
`Ext.getImageAcquisitionDate(d)`, on the same TIFF in the same build, aborts the
macro with `Unrecognized Ext function`, naming the line of the call. There is no
`Ext.isRGB` either [TESTED, rulebook tests]: `Ext.getRGBChannelCount` is the call,
and an ImageJ RGB TIFF reads as an RGB channel count of 1, its samples as three
channels.

**Grepping the class for a name proves nothing**: both strings are in
`loci/plugins/macro/LociFunctions.class`. Two more pairs sit alongside it; the
registered name is the longer, and the bare OME-model name is the one not
exposed:

| registered as `Ext.` | also in the class, NOT an `Ext.` function |
|---|---|
| `getImageCreationDate` | `getImageAcquisitionDate` |
| `getPlaneTimingDeltaT` | `getPlaneDeltaT` |
| `getPlaneTimingExposureTime` | `getPlaneExposureTime` |

Each name in the second column is the `MetadataRetrieve` call the first one
makes, not a method of `LociFunctions` [read from the class files, Bio-Formats
8.5.0]: `MacroFunctions.buildExtensions` registers the class's public methods
by name. **Confirm an `Ext.` name by calling it, not by finding it.** The
abort comes at run time, not at parse, so it passes every static check and fires
the first time that branch runs, which for a metadata pre-pass can be long after
the code was written. A two-line macro that makes its own TIFF settles it, with
no image data.

### Registering `Ext.` functions replaces every earlier registration

**ABORT.** [read from the 1.54p bytecode; the merge below TESTED] A
macro has ONE extension table. `Functions.registerExtensions` puts a new
`Hashtable` on the running program before adding its own names, so after one
plugin registers, the previous plugin's `Ext.` calls stop the macro with
`Unrecognized Ext function`. It also needs `Interpreter.getInstance()`, the
static "current interpreter", and refuses with
`Macro must be running to install macro extensions` when that is null.

Adding names to the existing table instead works from a script (the table is
`Program.extensionRegistry`, reached by reflection from the interpreter's `pgm`
field), and an `Ext.` call then costs 0.010 ms; but a later registration by any
other plugin still replaces it. For one function of your own, the object-store
route in *Performance* (*Compiled speed from a macro, with nothing to install*)
avoids the table altogether.

### Where a plugin lands in the Plugins menu depends on how it is declared

**SILENT.** [TESTED: Fiji 2.18] The Plugins menu's middle part,
between its first two separators, is sorted alphabetically: it holds the
submenus jars declare and the classes ImageJ finds by their underscore. Anything
else is added after them, or below the second separator:

| declared as | lands |
|---|---|
| `Plugins, "Item", class` in the `plugins.config` of a jar whose own name has an underscore, at `plugins/` | item `Item`, sorted |
| class `Name_` in such a jar, with no `plugins.config` | item `Name `, sorted (the underscore becomes a space) |
| either jar in `plugins/Folder/` | submenu `Folder`, sorted, holding the item |
| `Plugins>Name, "Item", class` in any jar's `plugins.config` | submenu `Name`, sorted |
| `Plugins, "Item", class` in a jar whose name has no underscore, anywhere | item, after the sorted part |
| class `Name_` in a jar whose name has no underscore | nowhere: the jar is not searched |
| `Name_.js` (any script) under `plugins/` | a SciJava script command, below the second separator (read from an installation's menu; under `--plugins=<folder>` a script there is not registered at all) |

So a single item meant to sit among the others comes from an underscore-named
jar at `plugins/`; `plugins.config` alone in it is enough, with no class.
`ij.Menus.getMenuBar()` reads the order back under `-batch`; headless there is
no menu bar, though `Menus.getCommands()` still lists every command.

### `ij.plugin.Macro_Runner("<path>")` in `plugins.config` runs a script as a menu command

[TESTED: Fiji 2.18] A `.js` path, relative to the plugins folder, runs
under Nashorn (an inherited constant reads `undefined`) off the event thread,
its top-level `var`s global to its functions. The jar then needs no class of its
own. A command name must be unique across every menu.

### Skeleton topology

[TESTED]

| shape | true ends / junctions | by neighbor count | AnalyzeSkeleton |
|---|---|---|---|
| horizontal line | 2 / 0 | 2 ends, 0 junc | 2 / 0 |
| pure 45° diagonal | 2 / 0 | 2 ends, 0 junc | 2 / 0 |
| shallow staircase (2 along, 1 diagonal) | 2 / 0 | 2 ends, **0 junc** | 2 / 0 |
| T junction | 3 / 1 | 3 ends, **4 junc px** | 3 / 1 |
| X junction | 4 / 1 | 4 ends, **5 junc px** | 4 / 1 |

#### Neighbor count finds a thinned skeleton's endpoints exactly

[TESTED] Endpoint detection by neighbor count was exact on all five shapes
above.

#### A "neighbors ≥ 3" count is not a junction count

**SILENT.** [TESTED] It does not invent junctions on legal geometry: the shallow
staircase, which is what a thinned shallow-angle line looks like, gave zero. At
a real junction it flags the junction pixel **and every pixel adjacent to it**,
4–5 pixels for one junction. Use AnalyzeSkeleton's `# Junctions`: it marks
junction voxels by the same count (`# Junction voxels`) and counts each
connected group of them once.

#### A mask that is not minimally thin gives zero endpoints and one giant junction, from both detectors

**SILENT.** [TESTED] A unit staircase (right one, down one) has terminal pixels
with *two* neighbors and interior pixels with three or four, so no pixel has
exactly one neighbor. Endpoints came back **0** by neighbor count *and* **0**
from AnalyzeSkeleton, which saw one 49-pixel junction instead of a path; the
neighbor-count "junction" total grew linearly with length (19 at 10 steps, 59
at 30) while AnalyzeSkeleton's stayed at 1. `Skeletonize` removes 26 of that
shape's 51 pixels, so it cannot come out of a thinning step, but **the thinning
step is load-bearing for both detectors**: an un-thinned mask gives zero
endpoints and one giant junction rather than an error.

---

## Curve fitting

### `Fit.doFit` never says that a fit failed

**SILENT.** [TESTED, headless and GUI byte-identical; the flat line's
`b`, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20] There is no converged flag in
this API, no abort on unfittable data, and no NaN. A model fitted to data that
cannot support it returns a full set of finite parameters and an `rSquared`,
and every one of them is a number a results CSV will accept.
`Exponential Recovery` fitted to a flat line at 42 gave `rSquared` 0.00000000,
a 0.000000 and c 42.000000, and a `b` the data leave free, so wherever the
minimizer's random restarts end: 0.0825, −0.0175 and 0.02375 on three runs,
and `ln(2)/b` a finite number of either sign. Fitted to pure noise about 40,
`rSquared` 0.07722674, a 0.012572, b **−0.143599** and `ln(2)/b` **−4.83**.

### A fitted rate `b` can come back negative, and `ln(2)/b` is then a negative half-time

**SILENT.** [TESTED] Nothing constrains the sign of `b`. On noise the
fitter returned −0.1436, and `ln(2)/b` is then **−4.83**: not a large number,
not an obviously broken one, and it passes any range check written for a
quantity assumed positive.

**Gate on three things, not on `rSquared` alone:** `rSquared` above a floor, the
fitted amplitude above the noise, **and `b > 0`**. The sign test is free and is
the only one of the three that needs no threshold chosen by judgment.

### A near-perfect `rSquared` can come with a negative amplitude

**SILENT.** [TESTED] Fitted to a synthetic series that only
declines gently, with **no excitation in it at all** and nothing but 10%
acquisition photobleaching, `Exponential Recovery` returned:

```
rSquared  0.99988        a  -1.00374        b  0.00529
```

A smooth monotonic curve fits a smooth monotonic model almost exactly; the model
describes it with a *negative amplitude*. An R² floor set anywhere below 0.9999
admits this. The **amplitude sign** rejects it, and costs nothing. Noise can
give a low R² with a negative **rate**; a gentle decline gives a perfect R² with
a negative **amplitude**. Neither guard catches the other: **test both signs.**

### An equation name the build does not carry aborts `Fit.doFit`; check it against `Fit.getEquation`

**ABORT.** [TESTED: 25 equations on 2.16.0 / 1.54p] The abort is on the
`Fit.doFit` line, with `Unrecognized fit`. `Fit.nEquations` and
`Fit.getEquation(i, name, formula)` return the installed set with its formulae,
so the name a macro passes can be checked against the build rather than trusted
to a literal.

### `Exponential Recovery` and `Exponential with Offset` share a parameter order

[TESTED]

| | formula | `p(0)` | `p(1)` | `p(2)` |
|---|---|---|---|---|
| `Exponential Recovery` | `y = a*(1-exp(-b*x)) + c` | a | b | c |
| `Exponential with Offset` | `y = a*exp(-bx) + c` | a | b | c |

**`t½ = ln(2)/p(1)` is the same arithmetic for both**, so a rise and a decay
differ by the equation string and nothing else. `Fit.rSquared` returned exactly
1.00000000 on a noiseless curve of either shape, so on noiseless, unrounded
synthetic data anything below 1 is a fault in the test.

### `Fit` runs headless, `Fit.plot()` included

[TESTED, headless and GUI byte-identical; `Fit.plot()`, rulebook tests,
Fiji 2.18 / 1.54p, 2026-10-20] `Fit` is pure numerics: `Fit.doFit`, `Fit.p`,
`Fit.nParams`, `Fit.rSquared`, `Fit.nEquations` and `Fit.getEquation` alike.
`Fit.plot()` runs headless too: it makes the plot as an image, with no error,
and the macro carries on.

---

## Calibration and units

### Hold size parameters in microns, not pixels

**SILENT.** Size parameters held in pixels break silently on a change of
objective. Hold them in microns and convert to pixels inside the code. This is
the practical argument for treating pixel size as a required input rather than
an optional one.

### A normalization constant is a ruler; do not expose it as a setting

**SILENT.** Normalization constants define the units other parameters are
expressed in (the diameter other sizes are divided by, or the intensity other
levels are fractions of). Exposing such a constant to the user lets them rescale
every other setting at once, with no error and no visible cause. Measurements
can be exposed safely; the ruler they are measured against cannot.

### `run("Set Scale...")` keeps the old pixel aspect ratio unless the options say `pixel=1`

**SILENT.** [TESTED; the other fields, rulebook tests, Fiji 2.18 /
1.54p, 2026-12-29] The dialog's *Pixel aspect ratio* field takes the image's
present ratio when the option string omits it. So do the others, *Distance in
pixels* and the unit included: `known=2` alone, on an image at 0.5 µm a pixel,
set 1 µm. Name all four.

```
run("Set Scale...", "distance=1 known=0.2 unit=micron");          // SILENT: 0.2 x 0.4 um pixels stay 0.4 high
run("Set Scale...", "distance=1 known=0.2 pixel=1 unit=micron");  // works: both axes 0.2
```

The image is then *half* calibrated, and nothing says so: `getPixelSize`'s
second and third arguments disagree, `getValue("Area")` returns `n·pw·ph`, and
an image recalibrated to make its Area column trustworthy reports 800 µm² where
400 was meant. `pixel=1` is inert on an image that is already square. An
**uncalibrated** image carries aspect 1 and is not affected; the exposure is a
file stating some *other* unit with unequal pixels, which is exactly the case a
"recalibrate anything not in microns" branch exists to handle.

### `run("Set Scale...")` on a stack replaces a z step of exactly 1.0 with the new width

**SILENT.** [TESTED] A depth of 1.0 comes out of Set Scale equal
to the new pixel width; any other depth is kept (0.3 and 2.0 were). An image
that records no z step carries ImageJ's default depth, 1.0, so a true 1 µm step
and a missing one are both lost the same way.

```
run("Set Scale...", "distance=1 known=0.108 pixel=1 unit=um");   // SILENT: z 1.0 becomes 0.108

getVoxelSize(w, h, d, u);                                          // works: keep the depth
run("Set Scale...", "distance=1 known=0.108 pixel=1 unit=um");
getVoxelSize(w2, h2, d2, u2);
setVoxelSize(w2, h2, d, u2);
```

### `pixel=` in `Set Scale` is height over width

**SILENT.** [TESTED] `known=0.2 pixel=2` reads back 0.2 × 0.4, and
`known=0.2 pixel=0.5` reads back 0.2 × 0.1. To write a known anisotropic scale,
pass the **width** as `known=` and the ratio **height / width** as `pixel=`.
Backwards is a silent error of the ratio squared on every area: a factor of four
at 2:1.

### An anisotropic scale survives a TIFF round trip

[TESTED] 0.2 × 0.4 saved and reopened comes back 0.2 × 0.4.

### A z depth of 0 is kept where 1.0 is not

[TESTED] `setVoxelSize(w, h, 0, u)` reads back a depth of 0, and
0 survives a TIFF round trip, a non-global `Set Scale` and a `Duplicate`. So 0
can mark a stack whose z step was never stated, which 1.0 cannot: 1.0 is
ImageJ's default, indistinguishable from a real 1 µm step, and `Set Scale`
replaces it with the width (above).

### `Stack.setFrameInterval` and `Stack.setTUnit` write a series' clock, and it survives what calibration survives

[TESTED] Each of `s`, `sec`, `ms`, `min`, `h` and `us` reads back
from `Stack.getUnits` as written, before and after a TIFF round trip, and
`Stack.getFrameInterval()` returns the number in that unit, not in seconds. The
interval and its unit survive a non-global `Set Scale`, `setVoxelSize`,
`Translate` plane by plane, `Crop`, a `Duplicate` of a rectangle, a ZIP round
trip, and a `Concatenate` of sources that agree (a disagreeing one keeps the
first source's, *Stacks and hyperstacks*).

### The Bio-Formats importer's z step is `PhysicalSizeZ`, and its frame interval `TimeIncrement`, else the mean `DeltaT` step

- **z** [TESTED, Bio-Formats 8.5.0]: on 32 z stacks opened
  through the importer (CZI, ND2, OIB, LOF and ImageJ TIFF), the depth equalled
  `PhysicalSizeZ` in microns on every one. All 188 z stacks read across those
  formats stated it.
- **t** [TESTED, OME-TIFFs written to state each case, 5 of 5;
  and one ZEN CZI]: the frame interval is `TimeIncrement` converted to seconds
  (250 ms reads 0.25). Without one, it is the mean step of channel 0's `DeltaT`
  at z 0, which is (last − first) / (frames − 1); another channel's clock is
  ignored, and a `DeltaT` in ms is converted. With neither it is 0, and so it is
  when the file states no size in x, y or z, whatever its `TimeIncrement` or
  `DeltaT` [TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-11-07; Bio-Formats 8.5.0,
  nine OME-TIFFs]: the importer applies no
  calibration at all to such a file, the interval included, and a size in any
  one axis is enough, `PhysicalSizeX` alone or `PhysicalSizeZ` alone [read from
  the bytecode, `Calibrator.applyCalibration`]. A stated `TimeIncrement` of 0
  falls to the `DeltaT` mean, and a mean of 0 reads as 1 s; the mean is rounded
  to a float. A file stating only a z step opens at 1 x 1 `micron`, a pixel size
  it never stated. The
  importer sets no time unit, so the image always reads ImageJ's default,
  `sec`. A file with `DeltaT` and no `TimeIncrement` therefore carries an
  interval in ImageJ that `Ext.getPixelsTimeIncrement` cannot read (it throws,
  below).
- **ZEN states the achieved mean step as the interval, not the interval it
  was asked for** [OBSERVED, one ZEN blue 3.4 CZI]. The
  acquisition asked for 1 s (`TimeSeriesSetup|Interval|TimeSpan|Value`); the
  frames came 3.6 s apart, with two steps of 6.1 s; ZEN wrote
  `Information|Image|T|Interval|Increment` = 4.19011 s, channel 0's mean step
  to the last digit, and Bio-Formats reads that as `TimeIncrement`. So the
  importer's fallback and ZEN's own value are the same number, and neither is
  the setting.
- **As one constant interval, the mean step is the better clock** [TESTED on
  that file's `DeltaT`]: it puts the first and last frames on their recorded
  times and a middle frame 3.3 s early at worst, where the median step (3.64 s)
  puts every frame after the long steps about 5 s early.
- **Two series acquired with one setting do not state one interval** [OBSERVED,
  three ZEN series from one session]: 3.6812 s and 3.6797 s on 120 and 100
  frames, 0.04% apart, while a 10-frame series with the same two long steps
  states 4.19 s, 14% apart. A same-rate test therefore needs a tolerance:
  equality to four places refuses the two long series, and 1% passes them. No
  small tolerance passes the 10-frame one, where the two long steps weigh more:
  compare median steps for a short series.

### Bio-Formats reads an ImageJ TIFF's frame interval as seconds, whatever its unit

**SILENT.** [TESTED, ImageJ TIFFs at 2.5 s, 0.5 min and 250 ms;
Bio-Formats 8.5.0] ImageJ writes a series' interval into the TIFF description
as `finterval=` and its unit as `tunit=`. Bio-Formats reads `finterval` as the
`TimeIncrement` in seconds and ignores `tunit`: 0.5 min reads as 0.5 s, 250 ms
as 250 s, through the OME store and the importer alike. ImageJ's own reader
gets both. The z step (`spacing=`) is read right.

- **Read an ImageJ TIFF's clock from its description** where it matters:
  `TiffDecoder` on the header, then `finterval` and `tunit` (absent `tunit`
  is `sec`). A `.ome.tif` holds OME-XML instead and is not one.
- **Write an interval in seconds** where Bio-Formats may read the file later
  (the next entry): both readers then agree.

### Fiji's `open()` hands a file named `.ome.tif` to Bio-Formats

**SILENT.** [TESTED, Fiji 2.18 / 1.54p, not headless] Whatever the
file holds: an ImageJ TIFF saved under a `.ome.tif` name opens through
Bio-Formats, so its time unit is dropped (the entry above: 0.5 min opens as 0.5
s), and a depth of 0 opens as 1; its title is its name [the title: rulebook tests,
Fiji 2.18 / 1.54p, 2026-11-07]. The same file named `.tif` opens through
ImageJ's reader, both kept.
ImageJ's own `Opener` outside Fiji reads either name as a TIFF.

- **Trim `.ome` with the extension** when a file is named after an OME-TIFF
  source: `name.ome.tif` with `.tif` trimmed is `name.ome`, and the TIFF saved
  under it is opened by Bio-Formats from then on.

### A global `Set Scale` overrides every image's own calibration

**SILENT.** [TESTED] The *Global* tick persists
across macro runs and across `close("*")`. While it is set, a **new** image
(`newImage`) reports the global size, not `1 pixel`, and an **opened** file
carrying 0.5 µm/px reports the **global** 0.2. So any test of the form "this
image already states microns, so its own value is the true one" reads the global
and passes on it, and a per-image disagreement counter cannot fire: every image
agrees with every other.

- **Omitting `global` from the option string unticks it**, as it does any
  checkbox. `run("Set Scale...", "distance=0 known=0 unit=pixel")` on a scratch
  image clears the flag; the scratch image is then uncalibrated and can be
  closed.
- **The detector is a freshly created image.** A new image is uncalibrated
  unless a global is in force, so anything other than a size of 1 in `pixels`
  from `newImage` means one is. No file needed.
- **The global is the whole calibration, its z step and frame interval
  included** [TESTED]. Set on an 8 × 8 scratch image, it carries
  that image's depth, which `Set Scale` made equal to the new width (*`run("Set
  Scale...")` on a stack replaces a z step of exactly 1.0 with the new width*,
  and on a single image too), and a frame interval of 0. A z stack written at
  0.3 µm between slices then opened reading 0.108, the width, and a series at
  2.5 s reading 0. Cleared before the open, both read their own. So nothing may
  read a z step or a frame interval off an image opened while a global is in
  force: read it from the file's metadata instead.

### Clearing a global scale after a file is opened loses that file's own calibration

**SILENT.** [TESTED] Opening a file under a
global does not preserve its own value underneath. Clearing the flag
*afterwards* leaves that image reading **`1 pixel`**, its stored calibration
gone: worse than never clearing. Cleared *before* the open, the same file reads
its own 0.5 correctly. **Clear it before anything is opened, never mid-run.**

### A unit reads back plural: `unit=micron` returns `"microns"`

**SILENT.** [TESTED] A fresh image reports `"pixels"`, and a scale
written as `unit=micron` reads back as `"microns"`. Any comparison against a
literal `"pixel"` or `"micron"` therefore fails on a *correct* result. Test the
number and accept both forms of the word. `unit=um` is stored as the micro sign
and round-trips through a TIFF as `"µm"`.

### Bio-Formats reads a TIFF stating a resolution of 1 in no unit as 1 micron

**SILENT.** [TESTED, Fiji 2.18] A TIFF with XResolution 1,
ResolutionUnit None and an ImageJ description carrying no `unit=` line (what
tifffile.py writes by default) opens through Bio-Formats as `"microns"`, 1 x 1,
and `Ext.getPixelsPhysicalSizeX` returns 1 rather than leaving its sentinel.
ImageJ's own `open` reads the same file as `"pixels"`. So a test for the unit
`"pixels"` passes an uncalibrated file opened through Bio-Formats, and every
size is then pixels called microns. ResolutionUnit None tells nothing alone:
ImageJ writes it on its calibrated TIFFs too, keeping the unit in the
description. **ImageJ's reading of the header is the test**, about 30 ms and no
pixels: in a script, `new Packages.ij.io.TiffDecoder(dir,
name).getTiffInfo()[0]`, then `new
Packages.ij.io.FileOpener(fi).decodeDescriptionString(fi)`; `fi.unit` is then
empty for such a file and the unit for a calibrated one. Ask it only of an exact
1 x 1, and not of an OME-TIFF, whose OME scale ImageJ does not read.

### `Ext.getPixelsPhysicalSizeX/Y` reads a pixel size before the file is open

[TESTED, matched to five decimals on a CZI and on an
ImageJ-written TIFF] On a reader bound with `Ext.setId`, it returns the same
number `getPixelSize` reports once the file is open. So a pre-pass can survey a
folder's calibration without paying for an open, and it can read one back out
of a TIFF ImageJ wrote.

### When the value is absent, `Ext.getPixelsPhysicalSizeX` leaves its variable untouched

**SILENT.** [TESTED] Not 0, not NaN, and it does not throw. A
variable initialized to a sentinel comes back holding that sentinel, which is
how the absent case is detected at all. A variable **reused across a loop**
comes back holding the *previous file's* value: a plausible pixel size,
agreeing with everything around it, attached to a file that never carried one.
**Reset the sentinel inside the loop, per file.** Hoisting the declaration out
of the loop is the entire bug, and it reads as a tidy-up.
`getPixelsPhysicalSizeZ` is silent the same way.

### `Ext.getPixelsTimeIncrement` throws on a file that carries no increment

**ABORT; with an ImageJ instance, a HANG on a dialog first.** [TESTED] `NullPointerException` (`LociFunctions:553`), in the GUI as well as
headless. There is no `try`/`catch` in this language, so that call cannot be
made against arbitrary files at all: one file with no increment aborts the whole
pass. Read it in `eval("script")` instead, inside a `try`. **Absence is per
field, not per file**, and the family is not consistent: establish each field
separately.

### `Ext.getPixelsPhysicalSizeX` aborts on a size in a unit that is not a length

**ABORT; with an ImageJ instance, a HANG on a dialog first.** [TESTED, rulebook tests, Bio-Formats 8.5.0, 2026-11-07; read from the bytecode,
`LociFunctions`] It returns the size converted to microns, and a size the file
states in a unit that does not convert, `PhysicalSizeXUnit="pixel"` in an
OME-TIFF, makes the conversion null and ends the macro at the call: the next
line never runs. The macro records no error of its own. Bio-Formats writes the
exception's stack trace to the Log, or to standard output when there is none,
and calls `IJ.error("Bio-Formats Importer", "Macro error")`, which aborts the
macro. With an ImageJ instance that error is first a modal dialog, which holds
the macro until it is answered: an unattended `-macro` run waited on it until it
was stopped [the trace and the dialog: rulebook tests, headless, `-batch`, `-macro`
and the ImageJ window shown, Fiji 2.18 / 1.54p, 2026-11-07; read from the
bytecode, `MacroFunctions.handleExtension` and `WindowTools.reportException`].
One such file ends a pass that asks every file. The importer ignores the same
size (its `Calibrator` takes a size only when the unit converts) and opens the
file as uncalibrated. Read the size from the OME metadata in `eval("script")`
instead, inside a `try`: `s = getPixelsPhysicalSizeX(0)` is null when no size is
stated, and `s.value(UNITS.MICROMETER)` is null when the unit does not convert.

### Original metadata states each value in its vendor's unit, and "none" as 0 or −1

**SILENT.** [TESTED against Bio-Formats' OME values, a survey of 1,242 CZI,
20 ND2, 228 OIB, 8 LSM, 2 LOF and 2 LIF images, Bio-Formats 8.5.0 / ImageJ
1.54p, 2026-12-03] An Info line carries no unit, and the unit changes with the
vendor and the key:

| key | unit |
|---|---|
| CZI `Scaling\|Distance\|Value #k`, the pixel size | meters |
| CZI `Information\|Image\|Channel\|ExposureTime` | nanoseconds |
| CZI `…\|Channel\|EmissionWavelength`, `ExcitationWavelength` | nm |
| ND2 `dCalibration`, `dZStep` | µm |
| LSM `VoxelSizeX`, `VoxelSizeY` | µm |
| LIF and LOF `…\|ATLConfocalSettingDefinition\|Pinhole` | meters |
| OIB `EmissionWavelength`, `ExcitationWavelength` | nm |

| value | means |
|---|---|
| CZI wavelength `0`: 930 emission and 648 excitation values | the channel has none, a brightfield channel |
| CZI `HardwareSetting\|…\|NumericalAperture #k = 0`: 1,200 values | an empty turret position |
| ND2 `dPinholeDiameter = -1`, on 20 of 20 | not stated: OME has no pinhole either |
| ND2 `dObjectiveMag = -1`, on 20 of 20 | not stated: the magnification is in the objective's name |

Convert by the key's own unit, and take 0 and −1 as absent before any
arithmetic: a 0 nm emission averaged in, or a −1 pinhole, is a plausible wrong
number.

### Calibration survives every image derived from one source; `newImage` is the exception

[TESTED] `Duplicate` (plain, of a selection, and `duplicate
channels=n`), `Create Mask`, `8-bit`/`16-bit`/`32-bit`, `Gaussian Blur`,
`Convert to Mask`, `Fill Holes`, `Skeletonize (2D/3D)`, `imageCalculator` both
in place and with `create`, and `Analyze Particles` with `show=Masks` **and**
`show=[Count Masks]` all carry it. **Of the operations tried, only `newImage`
gives an uncalibrated image, and `Concatenate` of sources whose pixel sizes
differ** (*`Concatenate...` pads mismatched xy and discards mismatched
calibration, with no error*).

### `Analyze Skeleton (2D/3D)` returns calibrated branch length

[TESTED] Two straight skeletons of 100 and 50 px at 0.2 µm/px
summed through `Σ (# Branches × Average Branch Length)` to **30.0**, against
150.0 on the same image uncalibrated. Length units follow the image, so a
skeleton measured on a derived mask inherits whatever that mask carries.

### An `Analyze Particles` `size=` range is calibrated unless `pixel` is present

**SILENT.** [TESTED] At 0.2 µm/px, `size=2-Infinity` kept one of a
16 µm² and a 1 µm² object; `size=2-Infinity pixel` kept both; and the same
uncalibrated call kept both, the gate having silently become 2 *pixels*. A size
gate is therefore a second place calibration changes a result, separately from
what gets reported.

### `size=` in calibrated units becomes a pixel count, compared as `pixelCount >= min`

[TESTED, rulebook tests, Fiji 2.18 / 1.54p, 2026-10-20, the command under `-batch`,
`-macro` and with the ImageJ window shown] The value is divided by the image's
`pixelWidth * pixelHeight` in doubles: 0.15 um2 at 0.08625 um/px is 20.16 px, so
21 px is the smallest kept. Both ends are inclusive. The text is split at every
space and every `-`, so a minus sign is lost: `size=-5-100 pixel` is 5 to 100,
and no floor is below 0. A ceiling under the floor becomes no ceiling:
`size=30-10` keeps everything from 30 up.

### `pixel` governs the size range only; the `Area` column stays calibrated

**SILENT.** [TESTED] `size=0-Infinity pixel display` reports `Area`
in calibrated units, so code that passes `pixel` and then reads `Area` as a
pixel count is out by the pixel area. On any pixel smaller than one square
calibrated unit, so on almost every real image, every object then looks far too
small.

### `IntDen` is calibrated area × mean; `RawIntDen` is pixel count × mean

**SILENT.** [TESTED] They differ by exactly the area factor: 25× at
0.2 µm/px, 135× at 0.086. Ticking `integrated` puts both in the table under
names that do not say which is which, so a downstream consumer that picks the
wrong one is off by the square of the pixel size and the numbers stay plausible.

- `run("Measure")`'s `Area` and `getValue("Area")` agree, and both are
  calibrated. There is **no** `Set Measurements` option that turns `Area` into
  pixels: an undocumented `pixel` key in that option string is silently
  ignored.

---

## Data integrity in emitted results

### Write `NA`, never `0`, for an undefined ratio

**SILENT.** Zero is a legal measurement value, so it reads as biology and drags
condition means with it.

### An append-mode CSV needs a header guard

**SILENT.** Compare the existing header against the expected one and refuse to
append on mismatch. Misaligned rows beneath a valid header is the worst
available failure mode: nothing errors, and the numbers look right.

### A cross-check needs a second count that the same fault cannot also change

**SILENT.** Compute derived counts two independent ways, and print both; but
**two numbers only catch a fault that moves them apart.** A count compared
against a recount of the same broken thing agrees with itself. Derive the second
number from something the failure cannot reach: a structural total, a configured
value, or an invariant such as "at least one pixel holds the maximum".

---

## Index by built-in

Every built-in and command named in an entry's heading, its opening paragraph or
a bold lead, and the chapters that name it. A command's trailing `...` is left
off. Generated: `gawk -v mode=rulebook -f "IJM lint.awk" "IJM Book of Laws.md"` prints it
as it should read, and fails while this one is out of date. An entry that names
a built-in only in its body is not listed; search the file for it.

- `Array.concat` — Variables and scope; The parser
- `Array.fill` — Variables and scope
- `Array.rankPositions` — Variables and scope
- `Dialog.addImage` — Dialogs
- `Dialog.addMessage` — The parser; Dialogs
- `Dialog.addSlider` — Dialogs
- `Dialog.addToSameRow` — Dialogs
- `Dialog.create` — Dialogs; Headless
- `Dialog.createNonBlocking` — Dialogs; Headless; Running a macro from a script host
- `Dialog.getCheckbox` — The parser
- `Dialog.getNumber` — Dialogs
- `Dialog.setLocation` — Headless
- `Dialog.show` — Dialogs; Headless
- `Ext.getImageAcquisitionDate` — Plugins
- `Ext.getImageCreationDate` — Plugins
- `Ext.getPixelsPhysicalSizeX` — Calibration and units
- `Ext.getPixelsTimeIncrement` — Calibration and units
- `Ext.getRGBChannelCount` — Plugins
- `Ext.getSizeX` — Performance
- `Ext.isRGB` — Plugins
- `Ext.openImagePlus` — Headless; Performance
- `Ext.setId` — Performance; Calibration and units
- `File.append` — Headless; Text and file I/O
- `File.copy` — Text and file I/O
- `File.delete` — Text and file I/O
- `File.directory` — Text and file I/O
- `File.exists` — Dialogs; Text and file I/O
- `File.getDirectory` — Text and file I/O
- `File.lastModified` — The parser
- `File.openAsRawString` — Text and file I/O
- `File.openAsString` — Performance; Text and file I/O
- `File.rename` — Text and file I/O
- `File.saveString` — Text and file I/O
- `Fit.doFit` — Curve fitting
- `Fit.getEquation` — Curve fitting
- `Fit.nEquations` — Curve fitting
- `Fit.nParams` — Curve fitting
- `Fit.p` — Curve fitting
- `Fit.plot` — Curve fitting
- `Fit.rSquared` — Curve fitting
- `IJ.currentMemory` — Variables and scope; Performance
- `IJ.log` — Headless; Text and file I/O
- `IJ.maxMemory` — Performance
- `IJ.openVirtual` — Opening, converting and window identity
- `IJ.runMacroFile` — Running a macro from a script host
- `List.get` — Window management
- `List.setMeasurements` — Measurement
- `Math.ceil` — Variables and scope
- `Overlay.activateSelection` — Overlays; ROI Manager; Measurement; Headless; Performance
- `Overlay.addSelection` — The parser; Overlays; Batch mode
- `Overlay.hide` — Overlays
- `Overlay.remove` — Overlays
- `Overlay.removeSelection` — Overlays
- `Overlay.selectable` — Overlays
- `Overlay.setPosition` — Overlays
- `Overlay.show` — Batch mode
- `Property.set` — Opening, converting and window identity
- `Property.setList` — Opening, converting and window identity
- `Roi.contains` — Counting and the Results table; Performance
- `Roi.draw` — Batch mode
- `Roi.equals` — Overlays
- `Roi.getBounds` — Selections
- `Roi.getFloatBounds` — Selections
- `Roi.getPosition` — Overlays
- `Roi.setStrokeColor` — Batch mode
- `RoiManager.close` — ROI Manager
- `RoiManager.setOverlay` — ROI Manager
- `RoiManager.showWindow` — ROI Manager
- `Stack.getDimensions` — Plugins
- `Stack.getDisplayMode` — Bit depth, histograms and intensity scaling
- `Stack.getFrameInterval` — Calibration and units
- `Stack.getPosition` — The parser
- `Stack.getUnits` — Calibration and units
- `Stack.isHyperstack` — Stacks and hyperstacks
- `Stack.setChannel` — Measurement; Bit depth, histograms and intensity scaling; Stacks and hyperstacks; Opening, converting and window identity
- `Stack.setDimensions` — Stacks and hyperstacks; Plugins
- `Stack.setDisplayMode` — Bit depth, histograms and intensity scaling; Stacks and hyperstacks
- `Stack.setFrameInterval` — Plugins; Calibration and units
- `Stack.setPosition` — Overlays; Stacks and hyperstacks
- `Stack.setTUnit` — Plugins; Calibration and units
- `String.format` — Plugins
- `Table.get` — Headless
- `Table.reset` — Headless
- `abs` — Variables and scope; The parser
- `bitDepth` — Thresholding and binary images
- `call` — The parser; Window management; Headless; Performance; Plugins
- `changeValues` — Bit depth, histograms and intensity scaling
- `close` — Selections; ROI Manager; Counting and the Results table; Batch mode; Calibration and units
- `d2s` — The parser; Plugins
- `endsWith` — The parser
- `eval` — Window management; Headless; Running a macro from a script host; Performance; Opening, converting and window identity; Text and file I/O; Calibration and units
- `exit` — Headless; Running a macro from a script host
- `exp` — Variables and scope
- `fill` — Headless; Performance
- `floodFill` — Counting and the Results table; Headless
- `floor` — Variables and scope
- `getArgument` — Running a macro from a script host
- `getBoundingRect` — Selections
- `getDimensions` — Headless; Stacks and hyperstacks
- `getDir` — Text and file I/O
- `getDirectory` — Text and file I/O
- `getHistogram` — Measurement; Bit depth, histograms and intensity scaling; Thresholding and binary images; Counting and the Results table; Headless; Performance
- `getImageID` — Selections; Batch mode
- `getInfo` — Headless; Running a macro from a script host; Text and file I/O; Plugins
- `getLocationAndSize` — Window management
- `getLut` — Bit depth, histograms and intensity scaling
- `getMetadata` — Performance; Opening, converting and window identity
- `getMinAndMax` — Bit depth, histograms and intensity scaling
- `getPixel` — Headless; Performance
- `getPixelSize` — Calibration and units
- `getRawStatistics` — The parser; Selections; Measurement; Bit depth, histograms and intensity scaling
- `getResultLabel` — Counting and the Results table
- `getSelectionBounds` — Selections
- `getSelectionCoordinates` — Selections; Headless; Performance
- `getStatistics` — Measurement; Bit depth, histograms and intensity scaling; Headless; Stacks and hyperstacks
- `getStringWidth` — Dialogs
- `getTitle` — The parser
- `getValue` — Measurement
- `getVersion` — Running a macro from a script host
- `imageCalculator` — Selections; Painting on an image; Thresholding and binary images; Headless; Performance; Calibration and units
- `indexOf` — The parser
- `is` — Headless; Performance; Stacks and hyperstacks
- `isNaN` — Variables and scope
- `isOpen` — Plugins
- `lengthOf` — The parser; Plugins
- `log` — Variables and scope
- `makeOval` — Selections; Overlays
- `makeRectangle` — Selections; Batch mode; Performance
- `matches` — The parser
- `maxOf` — Variables and scope
- `minOf` — Variables and scope
- `nImages` — Dialogs; Headless; Plugins
- `nResults` — Counting and the Results table; Headless
- `nSlices` — Stacks and hyperstacks
- `newArray` — Variables and scope
- `newImage` — Selections; Overlays; Headless; Calibration and units
- `open` — Batch mode; Performance; Stacks and hyperstacks; Opening, converting and window identity; Text and file I/O; Calibration and units
- `parseFloat` — Variables and scope; The parser; Plugins
- `parseInt` — Variables and scope; The parser
- `pow` — Variables and scope
- `print` — The parser; Headless; Text and file I/O
- `putPixel` — Bit depth, histograms and intensity scaling
- `random` — Variables and scope; Headless
- `rename` — Opening, converting and window identity
- `replace` — Text and file I/O
- `resetMinAndMax` — Thresholding and binary images
- `resetThreshold` — Selections
- `roiManager` — ROI Manager; Headless; Performance
- `round` — Variables and scope; Bit depth, histograms and intensity scaling
- `run("16-bit")` — Counting and the Results table
- `run("8-bit")` — Bit depth, histograms and intensity scaling
- `run("Add Selection")` — Selections; Overlays; Batch mode
- `run("Add Specified Noise")` — Variables and scope
- `run("Add")` — Stacks and hyperstacks
- `run("Analyze Particles")` — Measurement; Counting and the Results table; Headless; Performance; Stacks and hyperstacks; Plugins; Calibration and units
- `run("Bio-Formats Importer")` — Opening, converting and window identity; Performance
- `run("Bio-Formats Macro Extensions")` — Headless
- `run("Bio-Formats Windowless Importer")` — Headless; Opening, converting and window identity
- `run("Clear Outside")` — Stacks and hyperstacks; Selections
- `run("Clear Results")` — Counting and the Results table
- `run("Concatenate")` — Stacks and hyperstacks; Opening, converting and window identity; Calibration and units
- `run("Console")` — Window management
- `run("Conversions")` — Headless
- `run("Convert to Mask")` — Painting on an image; Thresholding and binary images; Headless; Performance; Stacks and hyperstacks; Calibration and units
- `run("Convolve")` — Headless; Plugins
- `run("Create Mask")` — Overlays; ROI Manager; Headless; Calibration and units
- `run("Create Selection")` — Selections; Measurement; Headless
- `run("Crop")` — Selections; Calibration and units
- `run("Distance Map")` — Thresholding and binary images
- `run("Duplicate")` — Selections; Stacks and hyperstacks; Plugins; Overlays; Painting on an image; Bit depth, histograms and intensity scaling; Batch mode; Performance; Opening, converting and window identity; Calibration and units
- `run("Enhance Contrast")` — Bit depth, histograms and intensity scaling; Thresholding and binary images
- `run("Find Maxima")` — Thresholding and binary images; Headless
- `run("Flatten")` — Headless
- `run("Grays")` — Bit depth, histograms and intensity scaling; Performance
- `run("Grouped Z Project")` — Stacks and hyperstacks
- `run("Main Window [enter]")` — Window management
- `run("Make Composite")` — Stacks and hyperstacks; Overlays
- `run("Make Inverse")` — Selections
- `run("Maximum")` — Thresholding and binary images; Headless
- `run("Mean")` — Thresholding and binary images
- `run("Measure")` — Measurement; Counting and the Results table; Selections
- `run("Median")` — Thresholding and binary images; Headless
- `run("Merge Channels")` — Opening, converting and window identity
- `run("Minimum")` — Thresholding and binary images
- `run("Options")` — Headless
- `run("Paintbrush Tool Options")` — Window management
- `run("RGB Color")` — Bit depth, histograms and intensity scaling; Opening, converting and window identity
- `run("Restore Selection")` — Selections; Overlays; Measurement; Headless
- `run("Select None")` — Selections; Overlays
- `run("Set Measurements")` — Measurement; Counting and the Results table
- `run("Set Scale")` — Measurement; Calibration and units; Plugins
- `run("Set")` — Selections; Stacks and hyperstacks; Plugins
- `run("Size")` — Dialogs
- `run("Split Channels")` — Opening, converting and window identity
- `run("Subtract")` — Bit depth, histograms and intensity scaling; Thresholding and binary images; Stacks and hyperstacks
- `run("Tile")` — Window management
- `run("TrackMate")` — Plugins
- `run("Variance")` — Thresholding and binary images
- `run("Z Project")` — Stacks and hyperstacks; Opening, converting and window identity
- `run("adaptiveThr ")` — Headless
- `runMacro` — Headless
- `saveAs` — Overlays; ROI Manager; Bit depth, histograms and intensity scaling; Counting and the Results table; Batch mode; Performance; Opening, converting and window identity; Text and file I/O
- `screenHeight` — Window management
- `screenWidth` — Window management
- `selectImage` — Selections; Batch mode
- `selectWindow` — Selections; Window management
- `selectionType` — Selections; Overlays; Counting and the Results table
- `setAutoThreshold` — Bit depth, histograms and intensity scaling; Thresholding and binary images; Headless
- `setBackgroundColor` — Selections
- `setBatchMode` — Painting on an image; ROI Manager; Batch mode; Window management; Headless; Performance
- `setColor` — Selections; Bit depth, histograms and intensity scaling; Counting and the Results table
- `setFont` — Dialogs
- `setForegroundColor` — Selections
- `setKeyDown` — Selections
- `setLocation` — Selections; Window management; Headless
- `setLut` — Bit depth, histograms and intensity scaling
- `setMetadata` — Opening, converting and window identity
- `setMinAndMax` — Bit depth, histograms and intensity scaling; Thresholding and binary images
- `setOption` — Thresholding and binary images
- `setPixel` — Bit depth, histograms and intensity scaling; Headless
- `setResult` — The parser; Measurement; Counting and the Results table
- `setSlice` — Stacks and hyperstacks
- `setThreshold` — Painting on an image; Thresholding and binary images; Headless; Plugins
- `setTool` — Painting on an image; Headless
- `setVoxelSize` — Calibration and units
- `split` — Text and file I/O
- `sqrt` — Variables and scope
- `startsWith` — The parser
- `substring` — The parser
- `toString` — Performance
- `updateDisplay` — Batch mode
- `wait` — Headless
- `waitForUser` — Running a macro from a script host
