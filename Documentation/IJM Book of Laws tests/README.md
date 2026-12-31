# IJM Book of Laws tests

One check for every entry of `IJM Book of Laws.md` (the *rulebook*) tagged
**[TESTED]**. Each check asserts the rule its entry states, on synthetic inputs, and the suite writes one
report: each entry's id, PASS or FAIL, and the ImageJ version it ran on. A FAIL
means the entry, as written, does not hold on that build.

Run it after an ImageJ or Fiji upgrade, before relying on the rules: each check
is short, tests one entry, and leaves nothing to interpret.

## Running it

Close any Fiji first. From a shell with bash and gawk (Git Bash on Windows):

```
bash "run all.sh" <Fiji folder> [report]
```

It runs the suite four times, one after another, because Fiji runs a macro
unattended in several ways and some rules are about one of them:

| run | launch | runs the checks flagged |
|---|---|---|
| headless | `fiji-windows-x64.exe --headless --console -macro run.ijm` | unflagged, `[headless]` |
| a display | `fiji-windows-x64.exe -batch run.ijm` | unflagged, `[display]` |
| an ImageJ instance | `fiji-windows-x64.exe -macro run.ijm` | unflagged, `[display]`, `[windows]` |
| the ImageJ window | `fiji-windows-x64.exe -macro gui.ijm` | everything but `[headless]` |

then each chapter's launcher script (`NN ... launcher.sh`), which checks rules
about the launcher itself from outside it, and merges the reports into one
(`report.txt` beside this file by default).

| launcher script | what it starts |
|---|---|
| `10 Thresholding and binary images launcher.sh` | `ij.ImageJ -batch`, each with a home folder of its own |
| `14 Window management launcher.sh` | the Fiji launcher's `-macro`, which shows the ImageJ window for a moment, and `ij.ImageJ -batch` |
| `15 Headless launcher.sh` | the Fiji launcher headless and under `-batch`, `ij.ImageJ -batch`, `net.imagej.Main` from `java`, and the launcher's configurator, which only prints the Java command |
| `17 Performance launcher.sh` | the Fiji launcher headless under a 512 MB heap, running out of memory on purpose, which ends any run it happens in |
| `21 Plugins launcher.sh` | the Fiji launcher on scratch plugins folders (`--plugins=`), under `-batch` with the main class named, which shows nothing |

The headless run, the configurator, `17 Performance launcher.sh` and
`21 Plugins launcher.sh` put nothing on the screen. The
`-batch` run shows the launcher's splash for its whole length, and its
`[display]` checks open small dialogs and windows; the two `-macro` runs show
the ImageJ window and every image and dialog a check opens. To make some of
the runs only, name them in `IJMTEST_RUNS`, from `headless display windows
shown launcher`:

```
IJMTEST_RUNS="headless" bash "run all.sh" <Fiji folder> [report]
```

Every run starts with `-Dimagej.updater.disableAutocheck=true`, since each
launch otherwise reads every update site (*Every launch reads every update
site*), and with a home folder of its own (`-Duser.home`), which is removed
after the run, so nothing under the user's home, ImageJ's preferences
included, is read or written.

A command-line launch keeps the ImageJ window hidden, so `gui.ijm` first shows
it as a normal start does, through the UI service's default UI, and then runs
`run.ijm`. Each run's Fiji is stopped, not quit. To run the suite in a Fiji started normally
instead, choose *Plugins > Macros > Run...*, pick `run.ijm`, and merge the
report it writes beside it, `report gui.txt`, with the others. The
Bio-Formats checks change the import preferences in memory, and ImageJ saves
its preferences when it quits, so copy `IJ_Prefs.txt` first and put it back
after:

```
bash "run all.sh" --merge report.txt "report headless.txt" "report display.txt" "report windows.txt" "report gui.txt"
```

`run.ijm` alone takes an optional argument, `<report>|<file filter>|<check
filter>`, which keeps only the chapter files and the checks whose names contain
the filters; `run all.sh` passes its third and fourth arguments as those.

## Reading the report

```
IJM Book of Laws tests
ImageJ 2.18.0/1.54p, Java 21.0.7, Windows 11 10.0
runs: headless, -batch, -macro, -macro, window shown, launcher

## 01 Variables and scope
PASS	var-x-with-no-initializer-reads-as-0
...
FAIL	random-seed-n-does-not-seed-the-plugins	#3 want noise after random(seed) differs, got noise after random(seed) repeats
...
214 PASS, 31 FAIL, 2 SKIP
END
```

`Reports/` holds the report of the published run. The whole suite takes about
seven minutes.

- An id is the slug of the rulebook heading it tests: lower case, every run of
  characters other than a-z and 0-9 made one `-`. A chapter with no headings of
  its own (*Loops and control flow*) is one entry, named by the chapter.
- A FAIL says why: `#k want X, got Y` is the check's k-th assertion; `stopped:`
  is an error the check did not expect; `did not reach its end` and `asserted
  nothing` are checks that went wrong.
- SKIP: no run had what the check needs.
- *Verdicts that differ between runs*, at the end, lists any check that passed
  one way and failed another.
- The last line is `END`. A report without it comes from a run that died: under
  the Fiji launcher an error exits 0 and `print()` reaches nothing.
- `RIG IS BROKEN` means the harness misjudged checks whose verdicts are known,
  run before any chapter, and nothing else was reported.

## Coverage

```
gawk -f coverage.awk "../IJM Book of Laws.md" *.ijm *launcher.sh
```

lists every [TESTED] entry with no check, and every check whose id is no
heading, and counts what is left untested. An entry is [TESTED] when the first
evidence tag in its text names TESTED. An entry tagged [OBSERVED] with a
[TESTED] part (*PARTLY TESTED*) has a check of the tested part only. An entry
with no tag is advice, a practice rather than a claim about ImageJ, and has no
check. With `-v list=1` it also lists every entry's tag, and every [OBSERVED]
or [ASSUMED] part of an entry: each is kept because this suite cannot reach it,
for a reason its rulebook tag states.

Five [TESTED] entries have no check, and the script lists them.
*Niblack, Sauvola and Phansalkar are the wrong family for fluorescence*
(`niblack-sauvola-and-phansalkar-are-the-wrong-family-for-fluorescence`): its
evidence is an agreement score against the `adaptiveThr` plugin on a real
field. On synthetic data the score depends on how the field is drawn, so a
check would measure its own design rather than ImageJ. The other four rest on
vendor files, which this suite does not hold: their evidence is a survey of the
original metadata of converted CZI, ND2, OIB, LSM, LIF and LOF files, each
value compared with Bio-Formats' OME value.

- *An original-metadata key that repeats is numbered `#1` to `#N` in the order
  it occurs, and the number is no channel index*
  (`an-original-metadata-key-that-repeats-is-numbered-1-to-n-in-the-order-it-occurs-and-the-number-is-no-channel-index`)
- *Find an original-metadata value by its exact key, never by a word in it*
  (`find-an-original-metadata-value-by-its-exact-key-never-by-a-word-in-it`)
- *Bio-Formats' CZI plane exposure takes the experiment's first tracks,
  inactive ones included*
  (`bio-formats-czi-plane-exposure-takes-the-experiment-s-first-tracks-inactive-ones-included`)
- *Original metadata states each value in its vendor's unit, and "none" as 0
  or −1* (`original-metadata-states-each-value-in-its-vendor-s-unit-and-none-as-0-or-1`)

One part of a checked entry is not checked, since it needs a real file: in *In
composite mode, `run("Set...")` and the other Process > Math commands change
every plane unless told `slice`*, the importer opening a 4-channel CZI in
`color`. The 3-channel TIFF beside it is checked.

## How it works

- `run.ijm` reads each chapter file, splits it into checks, and runs each as a
  macro of its own in a fresh `ij.macro.Interpreter`, with `lib.ijm` appended.
  An error in one check ends only that check.
- `child.js` is that step: it runs a macro's text in a fresh interpreter, catches
  the error, and returns the interpreter's own message. It also puts back what
  an error changes in the caller (the current interpreter, batch mode, the
  batch-mode image list, `IJ`'s record of the macro interpreter), and with an
  ImageJ instance closes the error's dialog, *Macro Error* or *No Image*.
- `lib.ijm` holds the assertions. `Fails` and `Runs` use `child.js` again, so a
  check can run a construct that aborts and look at the abort from outside.
  `watch.js` is `Watch`'s dialog answerer.
- A rule about the launcher process itself (its exit code, what reaches
  standard output, a run that ends silently), about a start the four runs are
  not (`-macro` with the window left hidden, ImageJ alone with no script
  engine), or about what a later session reads back (a saved preference)
  cannot be checked from inside a run. A chapter's `NN <chapter> launcher.sh`
  checks those, each marked `#### <id>`, by launching its own small macros,
  and writes a report in the same format. A preference is saved only under a
  scratch `user.home`, never the user's own.
- Before any chapter, `run.ijm` runs four checks whose verdicts are known (a
  pass, a failed assertion, an unexpected error, an expected one) and stops if
  any comes out otherwise.

## Writing a check

A chapter file is named `NN <chapter title>.ijm`, `NN` its place in the rulebook.
`//// <id>` starts a check, and the check is the macro code up to the next one.

```
//// reading-a-name-that-was-never-declared-throws-when-its-line-runs
Runs("if (0) x = NeverDeclared;");
Fails("Mark(1); x = NeverDeclared; Mark(2);", "Undefined variable");
m = Marks();
Same(m, "1");
```

| assertion | holds when |
|---|---|
| `Same(got, want)` | `"" + got` equals `"" + want`, case and all |
| `Fails(code, part)` | `code`, run as a macro of its own, stops with an error whose message contains `part` (`""` accepts any error) |
| `Runs(code)` | `code`, run as a macro of its own, ends without an error |
| `Ignoring(code)` | returns the error `code`, run as a macro of its own with errors ignored (`setIgnoreErrors`), recorded, `""` for none |
| `Marks()` | returns what the last such macro passed to `Mark(s)`, which it is given, in order |
| `Printed(code)` | returns what `code`, run as a macro of its own, wrote to the Log (to standard output when there is none, as headless) |
| `Watch(title, button)` | from now on, each dialog whose title contains `title` (`""`: every dialog) is noted and answered at once: `button` is pressed, or with `""` it is closed |
| `Watched()` | stops that, and returns `<title>: <its text> (modal); ` for each dialog seen |
| `Skip(reason)` | ends the check, reported SKIP: something it needs, a plugin say, is not installed |

Images a `Fails` or `Runs` macro opens stay open, and with an ImageJ instance
the last of them is the current image: select the check's own image after one.

A flag after the id says what the check needs: `[headless]` a headless JVM,
`[display]` one that is not headless, `[windows]` an ImageJ instance, so that
images and dialogs reach the screen, `[gui]` the ImageJ window on screen. An
unflagged check runs in all three unattended runs.

**A check obeys the rulebook it tests.** It is ordinary macro code, so every
entry applies to it. The ones that bite:

- No comparison inside an argument: `ok = a == b; Same(ok, 1);` for numbers, an
  explicit `if` for strings. A string comparison `==` ignores case.
- Assign a call's result before passing it on: `m = Marks(); Same(m, "1");`.
  Assign an array's `.length` too.
- Lead a concatenation with a string, and keep a string between any two
  numbers: `"" + n + " px"`, `"" + a + "," + b`. Numbers next to each other
  are added first: `"" + 6 + 1` is `"7"`.
- `""` + a number keeps four decimal places: compare a fraction with `d2s`, or
  compare numbers first (`ok = a == b;`).
- Give `var` no name a helper might reuse; `lib.ijm`'s own names begin `t_`.
- A `call(...)` whose value is not wanted is still assigned: `q = call(...);`.

**What a check is.**

- It asserts the heading's rule, and the entry's specific claims (a table's
  rows, a message, a number) where that costs a line or two. It does not
  assert the entry's [OBSERVED] or [ASSUMED] parts.
- Synthetic inputs only, built in the check: `newImage`, `setPixel`,
  `makeRectangle`, a file it writes. No image data, nothing outside the check.
- An ABORT rule runs the offending code through `Fails`, with `Mark` and
  `Runs` for *late*: the line before ran, and the same code behind a branch not
  taken runs.
- A rule whose wrong answer is "nothing happened" gets a control that shows
  something can happen: noise was added, the command did run.
- A child macro that runs `if (1) {}` first is in strict syntax, as real code
  is after its first `if`, and gives the rulebook's messages (*A macro starts in
  loose syntax*).
- State the check depends on is set in the check: Binary Options, colors, Set
  Measurements, the ROI Manager, batch mode. Between checks the runner closes
  every image and clears the Results table, and nothing else. A check starts
  in batch mode headless and under `-batch` (a macro run with no ImageJ
  instance is put in it), and out of it under `-macro`.
- A file it writes goes in `getDirectory("temp")`, named `ijmtest NN ...` for
  its chapter, and is deleted at the end.
- Short. One line of comment where the reason for a line is not plain from the
  code.
