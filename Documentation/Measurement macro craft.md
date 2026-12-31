# Measurement macro craft

How to build and troubleshoot a FluoroMAP measurement routine: their shape, their
shared block, their dialogs and window layout, and the mistakes that are cheap to
make in them.

**Section 13, *The guard that becomes the failure*, is the one to read if you
only read one.**

Pure ImageJ-language behaviour lives in **[IJM Book of Laws.md](IJM%20Book%20of%20Laws.md)** (the rulebook), under
*Window management*, *Dialogs*, *Counting and the Results table* and *Text and
file I/O*. What is in this file is specific to measurement macros.

---

## 1. The shared block is the first thing to check, not the last

A measurement routine is mostly block. Every routine carries a byte-identical
measurement block, and about twenty functions inside it are byte-identical to
their copies in the segmentation block as well — an edit to one of those is an
edit to **every macro in both families**, plus the utilities that hand-copy it.
See *Shared code* in the guidelines for which functions, and run `verify.sh` at
the repo root after any edit to them.

**The failure mode is silent.** The intent is to change one macro's behaviour,
and the function being edited turns out to live in the block:

| what looks local | what it actually is |
|---|---|
| `PlaceSourceWindow` / `PlacePreviewWindow`, to fix one macro's layout | block functions called by every routine |
| `AddImageNavChoice` / `HandleImageNav`, to reword one macro's dialog | same |

Nothing breaks at the time. The macro under the cursor behaves correctly and the
others quietly diverge, which the block hash check in `verify.sh` catches and
nothing else would.

**So: before editing any function in a measurement macro, find out whether it is
above or below the block marker.**

```bash
awk '/^\/\/=+$/{print "block starts at line " NR; exit}' "<macro>.ijm"
```

### Local shadow, or edit the block?

Both are correct answers and the choice is about intent, not convenience.

- **Local shadow** — the change belongs to this routine only. Give it a distinct
  name (`PlaceMitoPreview`), leave the block copy alone, and say in the comment
  why it is not in the block. Used here for the single-window overlay layout,
  which only one routine has.
- **Edit the block and propagate** — the behaviour is the family's. Then fix
  **every** call site, in every macro, and re-run the hash check.

When the operator says a shared behaviour is intentional, the answer is the
second one. Forking further is the wrong direction.

### A block function must not know one macro's vocabulary

`HandleImageNav` guarded on `Checkpoint == "Measurement"`. That is one macro
family's wording, and the moment another routine reworded its checkpoint the
guard silently stopped firing — the macro would load a new image on the pass that
leaves the loop and leave it on screen for nobody.

**Parameterise through a documented global** (`MeasureCheckpoint`), set by each
macro, listed in the block header's required-globals list. Unset must be the safe
direction: an empty string never matches, so a macro that never calls the
function is unaffected.

### Required globals are not paperwork

A block function that writes an undeclared enclosing-scope scalar **silently
creates a function-local instead** — no error, no effect, and the caller reads
zero. Every global a block function writes has to be declared at file scope in
every routine, and the block header has to say so. `MainWindowW`,
`MainWindowH`, `PaneRightX` and `MeasureCheckpoint` were all added this way.

---

## 2. Window layout is measured, never assumed

The rule is in the rulebook under *Window management*: **`setLocation(x, y, w, h)`
is a request.** ImageJ fits the
canvas and packs the frame, so the window that results is whatever the image's
aspect ratio allows.

Every layout complaint traces back to that:

| complaint | mechanism |
|---|---|
| "images stacked far apart side by side" | second pane placed at `x + requestedWidth` |
| "image floats level with the dialog" | `setLocation` sets the TOP-left; a pane packing shorter than asked keeps its top |
| bottom of the window cut off | `screenHeight` is the whole display, taskbar included |

**Size → measure with `getLocationAndSize` → move with the two-argument
`setLocation`.** That form moves the active window, which may not be the current
image, so the window must be the active one (rulebook, *Window management*). Order matters when two windows relate to each other: place the
right-hand one first, record its measured left edge, butt the left one against
it. That contract has to be written down, because a caller that gets it backwards
sees a gap rather than an error.

### Geometry is a judgement, and the arithmetic is worth doing first

Asked to make a single image "fill more of the screen", the obvious move — the
full-width layout that fixed the comparison panes — makes it **smaller**:

| placement | window on 1920×1080 | square field | 4:3 field |
|---|---|---|---|
| appraisal 60×86% | 1152 × 928 | 928 px | 864 px |
| work 70×92% | 1344 × 994 | **994 px** | **993 px** |
| full width + top band 96×81% | 1843 × 875 | 875 px | 875 px |

A **single** image on a wide monitor is bound by HEIGHT, so spending the top band
on the dialog costs more than the extra width returns until the image is about
1.9:1. Two panes competing for width are the opposite case. Work the numbers
before offering the layout.

### The dialog is part of the layout

These dialogs are tall — the mito one is 728 × 778, 72% of a 1080-tall screen —
so "dialog at the top, images at the bottom" is not always geometrically
possible. When a constraint like that decides the answer, put the numbers in
front of the operator and let them choose. Ask only when the constraint is real; most layout questions are
faster to answer by trying it.

---

## 3. The Log is a UI surface with one job at a time

Full detail is in the rulebook. The design rules that follow from it:

1. **Do not open it at startup.** `print()` creates the window, including
   `print("\\Clear")`. Clear on the first line actually printed.
2. **One job per pass.** A clearing progress readout deletes per-item narration.
   If the pass reports progress, its per-item records go to a CSV or to a buffer
   flushed when the loop ends.
3. **Percentages, not fractions.** `1/4 images converted` reads as *one image out
   of four*, which is what it says.
4. **Two lines: the operation, then the figure**, rewritten together, because the
   clear takes the label with it. Back-to-back passes otherwise restart the count
   with nothing on screen explaining why.
5. **Closing the Log at the end is only safe once a dialog carries the report.**
   In the ROI pipeline that dialog already existed. In the measurement family the
   Log *is* the report, so closing it means adding the dialog too.
6. **Close the Results window too, and get both shut before the operator sees a
   completion dialog.** A measurement routine leaves two windows behind, not
   one. The Results table is used two ways here — as scratch for component
   counts mid-pipeline, and as the vehicle the row buffer fills for
   `WriteResultsCSV` — so at the end it holds a finished run's rows and the next
   macro inherits them.

   **The two windows close at different points, and neither is free to move.**
   `close("Results")` lives **inside `WriteResultsCSV`**, between the `saveAs`
   and the dialog: it cannot go earlier, because the file is written *from* the
   table and closing first saves nothing, and it should not go later, because
   the dialog is the end of the run. `close("Log")` is the **macro's** job,
   immediately before that call: only the macro knows that its completion notes
   carry everything its Log held, and a close inside the block would delete the
   only record of anything a routine printed but did not note.

7. **A completed run raises exactly ONE dialog.** A second `waitForUser` after
   `WriteResultsCSV`'s own dialog means two windows to dismiss at the end of a
   finished run, and it cannot simply be deleted, because the Log is closed by
   then and its contents are the only remaining copy. So the report is
   **accumulated**
   through `AddCompletionNote(text)` and rendered by the one dialog.

   Parameterised through a global rather than through `WriteResultsCSV`'s
   signature: an argument would mean editing every call site for a value most
   of them do not have. **Unset is the safe direction** — an empty
   `CompletionNotes` adds no message at all, the same contract
   `MeasureCheckpoint` carries.

   **Notes are EXCEPTIONS, not a summary.** A run where nothing went wrong adds
   none, and the dialog stays two lines. Do not announce where the settings file was
   written: it is the same path on every run of every routine, so it is a line
   the operator learns to read past — and a dialog that always has something in
   it stops signalling that something is wrong. Facts that never vary belong in
   the README.

```
if (SkipCount > 0) AddCompletionNote(<names>);            // exceptions, not statistics
WriteSettingsCSV("<Routine>Settings.csv", keys, values);  // -> Measurement Settings/
close("Log");                                             // the notes carry the report
WriteResultsCSV("_<Routine>Results.csv", CellCount);       // saves, closes Results, ONE dialog
exit;
```

`ReportProgressStep(seen, total, shownStep, label, verb)` is the shared
implementation; the caller keeps `shownStep`. Count **every** item, including
ones skipped or already done, or a resumed run never reaches 100%.

---

## 4. Show the answer, do not ask the operator to assemble it

The mito visualizer showed the cell in one window and the detected mask in
another. That asks a person to register two images against each other by eye to
answer one question — does the boundary follow the structure.

**Drawing the mask onto the cell answers it in one place**, and the window can
then be half again as large because it is one window instead of two.

What was learned about doing it:

- **Overlay the image the algorithm actually sees.** Detection ran on a
  normalised, background-subtracted, blurred copy. Overlaying the raw channel
  would mean judging a boundary against pixels the threshold never saw.
- **Filled beat outline**, against expectation. On a cell carrying dozens of
  small structures, boundaries read as texture; a solid fill separates detected
  from not-detected at a glance, and what shows through around it is the answer.
  The outline variant was built, looked at, and deleted.

### A mark must not share a color with anything already on the image

Nuclear morphology draws two things on one preview — the segmented nucleus and
the cell it came from — and it took **three** attempts on real data:

| attempt | why it failed |
|---|---|
| orange outline + yellow outline | neighbouring hues. Two strokes that close read as one mark |
| white **fill** + yellow outline | the base is the nuclear channel auto-contrasted, so **the nucleus is the brightest thing in the image** — a white mark over white pixels reads as nothing, at any alpha |
| **magenta outline + yellow outline** | works |

**The middle one is the instructive failure**, because the reasoning behind it
was sound and still lost. The argument was that marks should differ by KIND
before color — a fill against a stroke being legible before either color is
decoded — and that is true. It just does not survive the mark being the same
color as the signal underneath it. **Check what color the subject already is
before choosing the mark**; on an auto-contrasted image the structure being
judged is by construction the brightest thing there, so white and pale grey are
never available.

Magenta wins because a grayscale base contains no magenta at all and it is the
furthest hue from the yellow already in use. Same reasoning would pick cyan.

- **Put the colors in named constants**, with the alternatives *and the ones
  already ruled out* in a comment beside them. Color is the setting most likely
  to be revised after the first look at real data, and the fourth revision
  should not re-try the first. Note the mechanics there too: a stroke takes a
  plain ImageJ color name, a fill takes `#aarrggbb` with **alpha first**.
- **A 1-pixel structure cannot be outlined.** Stroking the boundary of a skeleton
  puts a contour down each side — a hollow 3-px line where there was a crisp
  1-px one. For a line structure the fill IS the line.
- **Offering a second view as an option is not free.** No preview here offers the
  bare mask beside the outlined image: the question those screens ask is *"is
  that boundary in the right place"*, which can only be answered against the
  pixels the boundary was drawn from, so the bare mask is the weaker view every
  time, and offering it costs a choice and two branches. **A choice that is almost never the
  right one still costs a decision on every pass.**

  The test to apply: does the alternative view answer a *different* question the
  operator actually asks here? For mito's intermediates, yes. For a boundary
  judgement, no — and two modes then means the operator can pick the one that
  hides the defect. Where a mode is dropped, leave the recipe to rebuild it in
  the comment; both removals here did.
- **A color key becomes necessary** the moment four marks share one image.
- **A MARK'S WEIGHT MATTERS AS MUCH AS ITS COLOR.** A toroid ring was stroked at
  2 px on structures whose lumen is 4–5 px across. The stroke is drawn *on* the
  boundary, so half of it falls inside the hole — the mark was covering the exact
  detail it was pointing at. At 1 px it still reads and the lumen stays visible.
  **Check the mark against the smallest feature it will be drawn on**, not
  against a large one.
- **Differences in weight are a second axis when color runs out.** Two
  yellow marks at 2 px and 1 px are at least distinguishable. That is a patch,
  not a fix — but it is free.

### Visual choices are settled by looking, and the reasoning loses

Visual decisions made by argument here have a poor record, and each was
corrected in seconds once it was on screen:

| reasoned | what happened |
|---|---|
| a single large object wants an outline, so the fill does not hide the pixels being judged | orange-on-yellow was illegible; the argument was about the wrong problem |
| a fill against a stroke is legible before either color is decoded | true, and irrelevant — white was the signal's own color |
| the per-hole rule rejects noise at source, so the cutoff can come down to 4 | at 4 the marginal detections were not rings; back to 5 |

**So build the cheap version, look at it, and expect two or three rounds.** The
corollary is to make those rounds cheap: named constants for colors and widths,
the alternatives listed beside them, and the ones already rejected recorded so
round four does not re-try round one.

---

## 5. Dialog craft

- **Getter order mirrors adder order, positionally, with no names.** Reordering
  fields is exactly as dangerous as adding one: every value lands in its
  neighbour and the preview rebuilds without complaint. Reorder both lists in the
  same edit and verify them side by side.
- **Non-blocking when the operator must touch an image** to answer — scrolling a
  channel slider to find the mitochondria cannot be done under a modal dialog.
- **Name a field for what it does, in the unit it is measured in.** "Background
  rejection … x sigma" named neither the quantity nor the scale; "Mito brightness
  cutoff … x noise above cell median" is the same number and needs no
  explanation underneath. Renaming a field is also a sweep: the settings CSV key,
  the warning messages that mention it, and the routine README all carry the old
  name.
- **Order the fields the way they are tuned**, not the way they were implemented.
- **Do not fake columns with spaces** — proportional font. Put the thing that
  must align at the start of its own line.
- **Every count through `d2s(x, 0)`.**
- **A field that is re-shown every pass must default to what the operator last
  chose.** In a visualization loop the numeric fields get this free, because the
  loop feeds its own output back as the next default. A `Dialog.addChoice` with
  a hard-coded default does not, and the mismatch is invisible in code review:
  `AddImageNavChoice` reset to "Re-render image" on every pass, so an operator
  stepping through cells re-selected "Assess different image" every single time.
  **Watch the guard when you fix one of these** — an unset global reads as the
  NUMBER 0, and `addChoice` given a default that is not in its list *adds it*
  rather than ignoring it, so the dropdown grows a `0` option.
- Defaults are a workflow decision and the cheapest thing to change. Expect
  several rounds of them, and keep them in one declaration block where they can
  be read at a glance.
- **Explain the field, not the domain.** A dialog gains a paragraph every time
  something is subtle, and each one costs the operator a re-read on every run
  forever. The cell morphology set-picker shipped with a three-line note on what
  a form factor is; it was cut the same day. **If it is true on every run and
  never changes, it belongs in the README and the settings CSV** — both are
  there to be looked up, and neither has to be dismissed.

### A choice that changes the COLUMNS is made once, before the loop

Cell morphology offers a base set of four descriptors and an extended set of
ten. That choice is a dialog at the top of the run, before the first cell opens,
and it is not revisitable.

**That is a correctness requirement, not a workflow preference.** A column first
written on a late row backfills every earlier row with `0`, not blank, and zero
is a legal measurement that reads as biology. A per-cell or mid-run choice would
produce exactly that. Deciding once and holding the key list in one array makes
every row structurally identical for free.

The same array then feeds the settings CSV, so **what was emitted is recorded
from the emitted list rather than re-stated by hand.** Recording the set by name
only — "Base measurements" — would keep agreeing with itself after someone
edited the tiering.

---

## 6. Guards, and not building for cases that cannot happen

A measurement routine that reaches a cell it cannot measure has two honest
options: skip it loudly, or produce numbers that are wrong. The guards exist
because a `NaN` threshold does not error — it thresholds nothing in particular
and returns a full row of plausible values.

**But do not build an accounting system around an event that should never
occur.** Everything in `Individual Selections/` was written by segmentation;
anything an operator rejected was moved out of that folder. A skip
therefore means the input is not what the pipeline wrote, or the wrong channel
was chosen at setup. That is a defect signal, so it belongs **in the operator's
face** — named in the completion dialog — not filed to a CSV nobody opens. A
skipped-cells CSV was built and removed for exactly that reason.

The distinction worth keeping: **the guard is not the reporting.** Keep the
guard; size the reporting to how often it can fire.

---

## 7. Editing macros with scripts

Sweeps are the usual shape of an edit here. Three ways they go wrong, all
cheaply caught, all worth checking for:

- **A regex over numbers hits numeric literals.** Renumbering `0.1 → 1.1` across
  the pipeline also rewrote `screenHeight * 0.12` into `1.12`. Anchor on context,
  and grep for what the pattern would catch *before* running it.
- **Shell quoting eats backslashes.** `print("\\Clear")` written through a
  `printf` heredoc arrived as `print("\Clear")`, which prints the word instead of
  clearing. Verify byte-exactly:

  ```bash
  grep -n 'Clear")' "<macro>.ijm" | cat -A
  ```

- **A multi-line `perl -0pi` substitution that does not match fails silently.**
  Two of seven edits in one script did nothing and the script reported success.
  Count the substitutions and print the count.
- **`$(find …)` unquoted splits on the spaces in these paths.** Every folder in
  this repo has spaces in its name. Use `find … | while read -r f`, and quote
  every expansion.

### Changing the block: edit ONE copy, then re-cat the rest

Hand-editing six copies of the same function is how they drift. The block is
defined as everything from the first `^//=+$` line to EOF, so a propagation is a
split and a join — and because the split point is a regex, not a line number, it
works on files whose heads are wildly different lengths.

```bash
SRC="2 Measurement routines/Intensity/Intensity Measurement.ijm"   # edited copy
awk '/^\/\/=+$/{p=1} p' "$SRC" | tr -d '\r' > /tmp/newblock
find "2 Measurement routines" -name '*.ijm' | while read -r f; do
  awk '/^\/\/=+$/{exit} {print}' "$f" | tr -d '\r' > /tmp/head
  cat /tmp/head /tmp/newblock > /tmp/joined && cp /tmp/joined "$f"
done
```

The `tr -d '\r'` on both halves is not optional on Windows — `core.autocrlf` is
true under Git for Windows' default install, and a single CR that survives is invisible in every diff.

**A block change that adds a global needs a second sweep**, because the
declaration lives above the banner in each file and the propagation will not
touch it. Anchor on a declaration every macro already has:

```bash
find "2 Measurement routines" -name '*.ijm' | while read -r f; do
  grep -q '^var CompletionNotes' "$f" || \
    sed -i 's|^var MainWindowH = 0$|var MainWindowH = 0\nvar CompletionNotes = ""|' "$f"
done
```

Then **assert the declaration is present and above the banner in every routine** — a
block function writing an undeclared global silently creates a local, so a file
the sed missed fails by doing nothing:

```bash
find "2 Measurement routines" -name '*.ijm' | while read -r f; do
  n=$(awk '/^\/\/=+$/{print NR; exit}' "$f")
  awk -v L="$n" -v F="$f" 'NR<L && /^var CompletionNotes = ""$/{x++} END{if(!x) print "MISSING: " F}' "$f"
done
```

After any sweep, re-run the family checks — they are what caught the block
divergences:

```bash
# per family: every block hash identical, braces and parens balanced, no dup fns
find "2 Measurement routines" -name '*.ijm' -print0 | while IFS= read -r -d '' f; do
  blk=$(awk '/^\/\/=+$/{p=1} p' "$f" | md5sum | cut -c1-10)
  ob=$(awk '{o+=gsub(/\{/,"{"); c+=gsub(/\}/,"}")} END{print (o==c)?"OK":"BAD"}' "$f")
  pb=$(awk '{o+=gsub(/\(/,"("); c+=gsub(/\)/,")")} END{print (o==c)?"OK":"BAD"}' "$f")
  dup=$(grep -o '^function [A-Za-z_][A-Za-z0-9_]*' "$f" | sort | uniq -d | wc -l)
  printf '  %-46s block=%s brace=%s paren=%s dup=%s\n' "$(basename "$f" .ijm)" "$blk" "$ob" "$pb" "$dup"
done

# cross-family: the ten that must be BYTE-identical with the segmentation block.
# IsReservedFolder, RaiseMainWindow and PlaceLogWindow are deliberately absent -
# same code, trimmed comments, so they hash DIFFERS without anything being wrong.
# Diff them by hand if you touch one.
for fn in ActualChannel CleanFileList CsvSafe FolderHasMatch GetStoredParameter \
          ReportProgressStep TimeStamp autoBrightnessContrast \
          autoBrightnessContrastFor autoBrightnessWholeFrame; do
  a=$(awk -v F="function $fn" 'index($0,F)==1{p=1} p{print} p&&/^\}$/{exit}' \
        "1 ROI selection/1 Setup.ijm" | md5sum | cut -c1-8)
  b=$(awk -v F="function $fn" 'index($0,F)==1{p=1} p{print} p&&/^\}$/{exit}' \
        "2 Measurement routines/Intensity/Intensity Measurement.ijm" | md5sum | cut -c1-8)
  [ "$a" = "$b" ] && printf '  %-24s OK\n' "$fn" || printf '  %-24s DIFFERS\n' "$fn"
done
```

There is no way to syntax-check an `.ijm` without running it, and running a
measurement macro means answering its dialogs. Brace, paren and quote balance
plus a byte-exact read of the changed lines is as far as static checking goes —
after that it is the operator at the keyboard, which is why every change
should be small enough to describe in one sentence when it is handed over.

---

## 8. What to ask, and when

Three questions were worth asking and got answered in one round each: the
renumbering scheme, the scope of a rename, and how a 778 px dialog should share
the screen with two images. Each would have produced a wrong build if guessed.

Two were not worth asking and were answered by doing the work: which base image
to overlay, and whether to keep an outline mode. Both were visible in a second
once built, and the operator's reaction settled them faster than a question
would have.

**The rule that separates them:** ask when the answer depends on something only
the operator can see — their screen, their data, their intent for a stage that
does not exist yet. Build when the answer is visible the moment it is on screen.

### Always ask about the OUTPUT CONTRACT, before writing any of it

Cell morphology was built from four questions asked in one round: which
descriptors, what goes in the `Channel` field, how calibration is handled, and
what to do with a selection shape the measurement cannot describe. All four
changed the CSV. None of them was visible on screen.

**And check a dictated spec for collisions before implementing it.** A later
instruction named "Form Factor" among the base measurements and "Circularity"
among the extended ones. In ImageJ these are one quantity — `Circ.` is defined
as `4π·Area / Perimeter²`, which *is* the form factor — so building it as
written would have emitted two columns holding identical numbers under different
names, and put both in the app's measurement dropdown where they would agree
with each other forever and look like corroboration. Aspect Ratio appeared in
both lists too.

Neither is the kind of thing an operator notices in a spec, and neither shows up
in testing, because the macro runs and the CSV opens. **A synonym in a column
list is a defect. Say so before building, then build the deduplicated version
and name the assumption.**

---

## 9. Emitting exactly the columns you mean

`run("Measure")` writes whatever `Set Measurements` is holding. Enabling the
shape battery to get `Solidity` also gets `Angle`, `FeretX`, `FeretY` and
`FeretAngle` — where the cell sat inside its crop and which way it was pointing,
which are properties of the field of view. Every one of them then appears in the
app's measurement dropdown with nothing marking it as junk.

**Build the row yourself instead.** `setResult` + `getValue` gives an exact
column set, and both halves are established: a row built entirely by `setResult`
with `run("Measure")` never called saves correctly [rulebook], and
`getValue` honours the active selection and returns calibrated areas and lengths
[rulebook].

```
moRow = nResults;
moLbl = MakeLabel(1, 1, CleanName);
setResult("Label", moRow, moLbl);           // the Label, which WriteResultsCSV splits
for (mk = 0; mk < ShapeKeys.length; mk++) {
    moVal = getValue(ShapeKeys[mk]);          // measured under ImageJ's key
    setResult(ShapeColumns[mk], moRow, moVal); // written under the column's name
}
```

- **Keys are ImageJ's own Results-table headings, spelled exactly.** `Perim.`
  and `Circ.` carry a trailing dot; `Round` does not. `getValue` stops the run on
  an unknown key, but a key that only begins with a column name (`Areaa`) returns
  NaN.
- **A column is not named with the key.** ImageJ's headings are one word or an
  abbreviation (`Area`, `Circ.`, `AR`), which says nothing in a results file, so
  the column names go in a second array built beside the keys, position for
  position (`Selection_Area_um2`, `Selection_Form_Factor`, `Selection_Aspect_Ratio`;
  guidelines, *Conventions every routine follows*).
- **`getValue` measures with ImageJ's full statistics set**, independent of
  what `Set Measurements` ticks, though it follows its `redirect=` — which is the
  same reason the rulebook records that it ignores *Limit to threshold*. So the descriptor list does not have to be
  repeated in an option string.
- **`Set Measurements` is still called**, for two things that have nothing to do
  with columns: `decimal=` sets the precision the table is SAVED with, and the
  option string is complete, so naming `redirect=None` and omitting `limit`
  clears an inherited one. Both persist across macro runs.
- **Every row gets its Label, built by `MakeLabel`.** `WriteResultsCSV` splits
  it into the identifier columns the CSV opens with and leaves no Label in the
  file (guidelines, *The identifier columns*). Every other column is a
  measurement to the app, and `saveAs` writes them in creation order. **Never
  make a column named `Object`**: the block makes it last, and the rewrite
  stops when it is not the last column.

**The cross-check has to gain a third number when you do this.** File-list total
and loop counter do not bracket the failure, because rows are built by
code that neither of them touches. Compare rows *built* against `nResults` — the
table the CSV is actually written from — and report the disagreement.

---

## 10. Calibration is per image, and adopting beats overwriting

Half a shape battery is calibrated (`Area`, `Perim.`, `Major`, `Minor`, `Feret`,
`MinFeret`) and half is dimensionless (`Circ.`, `AR`, `Round`, `Solidity`). So a
folder holding a mix of calibrated and uncalibrated images produces **one `Area`
column carrying square microns on some rows and square pixels on others** — no
error, no warning, and the two differ by a factor that reads as biology.

The rule that came out of it:

1. **Resolve the pixel size once**, from the first queued cell. `ResolvePixelSize`
   adopts the image's own value only when it is already in microns, and prompts
   otherwise.
2. **Apply it per image, and only where the image does not already state
   microns.** An image carrying its own micron calibration keeps it — two
   objectives in one experiment is a real situation, and overwriting the second
   with the first's pixel size silently rescales every length it produced. Any
   other unit — `pixel`, `inch`, `nm` — is overwritten, because an area in
   square nanometres sitting in a square-micron column is the same failure.
3. **Count and name a disagreement; do not correct it.** It is either two
   objectives, which is fine, or a metadata fault, which is not, and only the
   operator can tell those apart.

Copy the conditional form, as Mito morphology has it: `Set Scale` runs only on an
image that does not already state microns.

---

## 11. Starting a new routine

`Adding a measurement.md` walks one new measurement through from the request to
its result in the app, the menu entry, the README, the record and the checks
included. This section is the craft of the macro itself.

**The head is a copy of the closest existing routine; the block is never typed.**
Write the macro-specific half to a scratch file, then join the block on with the
same split-and-cat used for propagation. It lands byte-identical and the hash
check confirms it before ImageJ ever sees it.

Which template:

| the new routine… | copy the head of |
|---|---|
| walks cells and measures, no tuning | **Intensity** |
| has a threshold or a segmentation to tune | **Mito morphology** — two dialogs and a visualization loop |
| emits shape descriptors | **Cell morphology** — the `setResult`/`getValue` row builder |

Then, before running it:

- **Declare every block-required global at file scope**, including the ones this
  routine never uses. The list is in the block's own header. A block function
  that writes an undeclared enclosing-scope scalar silently creates a local.
- **Initialise string globals to `""`.** A bare `var` reads as the NUMBER 0, so
  an emptiness test compares 0 against a string and never matches.
- **Set `MeasureCheckpoint`** if there is a visualization loop; leave it unset if
  there is not. Unset never matches, which is the safe direction.
- **Write one distinctly-named results CSV** through `WriteResultsCSV`, which
  saves it in the results root (`ResultsPath`), and, if there is anything
  tunable, a settings CSV through `WriteSettingsCSV`, which files it in
  `Measurement Settings/` under `MeasurementDocFolder()`.
- **Build every path on `ResultsPath` or `MeasurementDocFolder()`, never on
  `FilePath`.** `FilePath` is the folder chosen in the main menu.
  `ResolveResultsPath`, which `ReadMeasurementConfig` calls, sets `ResultsPath`
  to the experiment's results folder, `FilePath + ResultsFolderName(FilePath)
  + "/"` (`_FluoroMAP Results - <experiment>/`), once segmentation has saved
  into it, and to `FilePath` otherwise, so a routine reads and writes at one
  level whichever folder the menu names, and never creates a results folder
  itself. An experiment holding its results folder under another name stops
  the routine there (`RefuseMisnamedResults`). A harness that sets `FilePath`
  calls `ResolveResultsPath` after it. `verify.sh` fails a
  `FilePath +` anywhere in a measurement routine outside those two.
- **Assign `MeasurementDocFolder()` alone before building on it**
  (`d = MeasurementDocFolder();` then `d + "Manifests/..."`): a
  string-returning call that leads an operator stops the macro (rulebook, *The
  parser*, restriction 2), and `verify.sh` fails any other form.
- **Never a `//====` line above the block.** The identity check takes the FIRST
  match and would hash a different span. Use `// =====` with a space for section
  banners, which is what every macro here already does.
- **Run the language-level greps** before handing it over. None of these:
  a compound assignment starting with a user call; a string-returning call
  leading a binary operator; a bare comparison in any argument list, which
  needs parentheses or a variable; a string array element leading an operator
  in a user function's arguments; a number-led concatenation such as
  `n + " px"` where a number is read, in a user function's arguments or an
  assignment, which gives NaN without an error (lead with `""` or `d2s(...)`);
  a bounds guard relying on `&&` short-circuiting. The rulebook, *The parser*,
  restriction 3, has the full table.

The one thing static checking cannot reach is whether the dialogs make sense,
which is why the first hand-over should be small enough to describe in a
sentence.

---

## 12. Batch mode is part of the operator experience, not just a speed-up

Every routine that shows a preview builds it in several steps — open, duplicate,
subtract background, blur, threshold, filter, analyse — and un-hidden the
operator watches all of it. `ShowChannelReference` was the worst case: it walks
every channel calling `Enhance Contrast`, so the window opened and then redrew
once per channel on every single run.

**The rule: nothing is shown until it is finished.**

```
setBatchMode(true);
// open, process, build the preview
selectImage("Original Image");   // NOMINATES the survivor
setBatchMode(false);             // keeps ONLY the active image
PlaceWindow("Original Image");   // place what actually appeared
```

- **`setBatchMode(false)` keeps only the ACTIVE image and disposes every other
  hidden one**. That is not a side effect to work around — it is the
  cleanup. Selecting the window you want and leaving batch mode removes the
  mask, the intermediate copies and the source in one step, with no `close()`
  list to keep in sync with whatever the pipeline happened to create.
- **Placement comes after the exit.** Inside batch mode there is no window yet,
  so a `Place…` call belongs at the call site, not at the foot of the function
  that builds the image. Moving it out is usually the only structural change.
- **A branch that wants TWO windows needs `"exit and display"`**, which shows
  *all* hidden images — so it is only safe if the pipeline closes its own
  intermediates.
- **Re-enter batch before the teardown**, ahead of anything that might load a new
  image — `HandleImageNav` can open a whole cell through `LoadRandomImage`, and
  it would flash up un-previewed. `setBatchMode(true)` when already true is
  harmless, so the top of the next pass needs no knowledge of how the
  last one ended.
- **A helper called from both a hidden and a visible pass must save and restore
  batch state**, not exit unconditionally. `MitoPipeline` does, which
  is why wrapping its caller in batch mode composed correctly with no change to
  it.

**Placement calls do not throw on a hidden image**, so a shared placement helper
reached from inside a batched loop is safe. It places nothing, though: a hidden
image has no window, so the call does nothing; a window shown with
`setBatchMode("show")` is placed by either form (rulebook, *Window management*).

---

## 13. The guard that becomes the failure

**The most expensive bug here is a bounds check.**

Suppose each hole has to be attributed to the object containing it.
That comes from `redirect=`: run `Analyze Particles` on the hole mask, and read
each hole's `Mean` from the label image as its owner. Then:

```
mlC = round(mlOwner);
if (mlC < 1) continue;
if (mlC > n) continue;      // <- this line
```

When the redirect does not bind, `Mean` comes from the hole mask itself — 255 — and
`255 > nComp` is true for any cell with fewer than 255 components, which is all
of them. **Every hole is skipped, every lumen reads zero, and no object can be a
ring at any cutoff.** No error, no warning, plausible output.

This is the shape the rulebook already records against `getRawStatistics`'s sixth
argument: *"The guard reads as defensive and IS the failure — it converts an
out-of-bounds crash into a permanent zero that looks like a clean result."*

**When a guard's else-branch is `continue`, `return` or a default value, ask what
that value looks like downstream.** If it is indistinguishable from a legitimate
result, the guard is hiding the failure rather than handling it. Either make it
loud — count it, name it in the completion notes — or restructure so the
condition cannot arise.

### Reframe the question to delete the mapping

The fix was not a better guard. It was noticing that **the attribution was never
needed.**

`Analyze Particles` already finds connected components and rejects the ones below
a pixel count. Filtering the holes *before* attributing them turns "the largest
single hole in this component is big enough" into "did anything survive", which
the existing `labelHistogram` answers without knowing which hole belongs to
which component. One `Analyze Particles` call replaced the redirect, the Results
table read, the owner arithmetic and the guard.

**A computation that needs a cross-reference you have to construct is worth one
attempt at reframing before it is worth building.**

### Prefer a mechanism already working in the same file

`redirect=` is rulebook-documented and `[TESTED]`, and it still failed here. `show=Masks` and `labelHistogram` were already running in that exact
function on that exact data. **Documented-but-untried in this context is a weaker
guarantee than untidy-but-running ten lines up.** Reach for the local mechanism
first; a test establishes that something *can* work, not that it will in
a context the test did not cover.

### A threshold on an aggregate cannot see the configuration

The original lumen test summed every enclosed background pixel. Five scattered
one-pixel gaps and one real five-pixel ring produce the same total, and the
ragged one is far more common — so the cutoff was measuring the wrong thing, and
had been quietly inflated from 2 to 5 to compensate for it.

**Whenever a cutoff is applied to a sum, count or mean, ask what different
arrangements reach the same number**, and whether the ones you want to reject are
among them. If they are, the test belongs on the parts rather than the total.

---

## 14. Replacing a dependency is a measurement, not a judgement

Mito's local threshold called the `adaptiveThr` plugin. Removing it looked like a
transcription job and was not: the replacement segmented visibly worse, and it
took two wrong answers before a direct test settled it in one run.

### The tell is usually already in the comment

The blur width went in as `window/2`, documented as *"this file's convention
rather than a reconstruction of the plugin's"*. That sentence is a confession.
It says, in writing, that a number governing the output was chosen by reasoning
when the thing being reproduced was still installed and could have been measured.

It was nearly **3× too wide** — a local mean that broad stops being local, smooths
across the objects themselves, and adds a third again as much foreground.

**When you find yourself writing "our convention", "approximately", or "close
enough to" about a number that decides an output, that is the sentence to
replace with a measurement.**

### Measure against the thing you are removing, while you still can

A reference implementation on disk is a gift with an expiry date. Run the
plugin and every candidate on the same cells and score them by Dice,
recovered fraction and spurious fraction, **sweeping the parameter** so that a
method matching at a different setting was not mistaken for one that could not
match at all.

That distinction is the whole design. It separated three outcomes that argument
could not:

| | |
|---|---|
| right method, wrong parameter | Gaussian at the correct sigma — **0.993** |
| right family, slightly worse | disc `Mean` 0.972, bundled `Auto Local Threshold` 0.925 |
| **wrong family entirely** | Niblack/Sauvola/Phansalkar at 16×, 124×, 1.05× the foreground |

The last row is the one reasoning would never have produced. Those methods are
excellent — for document binarisation, where every local window contains both
text and paper. On a cell with large empty regions the local spread is only
noise, so the threshold sits on top of it and everything passes.

### State the translation, and check whether it is one

Removing a dependency changes numbers, and the honest question is *by how much*.
Two separate claims, and only measuring tells them apart:

- **The sigma was a genuine behaviour change** — the reconstruction had to be
  corrected to match.
- **The offset was only a sign flip.** The sweep landed on
  exactly `+10` against the plugin's `-10`, so they translate by negation and
  runs either side of the change are comparable.

**Say which of those you have, in the file and in the README.** "Not comparable"
and "negate it" are very different instructions to give someone reproducing a
past run, and only one of them was true.

### Bundled and hand-installed are not the same dependency

`adaptiveThr` is installed by the operator. `AnalyzeSkeleton` and
`Auto Local Threshold` ship with Fiji. **There is no `try`/`catch` in this
language**, so a missing command aborts the run rather than degrading — which
makes "does the operator have to install this" the line that matters, not "is it
a plugin".

Worth separating explicitly when the question comes up, because the reflex answer
("no plugins") rules out capable, maintained code for no gain.

### Post-change defaults are part of the change

The reconstruction dropped the smoothing the plugin did internally, so the
macro's own blur field (`Pre-threshold blur`) had to absorb it: 0.5 → 1.00, found
by running it, not by inspection. **After swapping an implementation, re-check every default
that fed it**; a parameter's meaning can survive while its correct value does
not.

---

## 15. Building for a range you do not control

### A neighbourhood operation must never see a boundary you created

Puncta detection clipped each cell to its outline and then band-passed it. That
puts a **cliff** at the boundary — full signal inside, zero outside — and a
band-pass responds to a step edge exactly as it does to a punctum. The outline
lit up as a ridge, maxima were found all along it, and the cell read as a ring of
puncta that were not there. Brighter cell, worse effect, so it looked like
biology.

**The rule: filter on the unclipped data, restrict afterwards.** Any operation
with a kernel — blur, band-pass, local mean, rank filter — must see the real
pixels next to the boundary. The order is:

```
filter the whole crop        // the kernel sees real neighbours
estimate statistics by SELECTION inside the region   // restricts without altering
detect
AND with the region mask     // discards, rather than changing anything
```

A selection restricts what is *counted*; `Clear Outside` changes what is
*there*. Only the first is safe upstream of a kernel.

The residue is honest and small: an object straddling the boundary is clipped to
its inside part, so its area is under-reported. **Under-reporting a real object
is a different class of error from inventing objects**, and worth saying out
loud in the README so the trade is visible.

### When one method cannot span the range, expose the regime

Other structure has to handle whatever an operator points it at, an ER, a Golgi or
anything else. No single threshold covers that:

- a **global** auto-threshold needs two populations in the histogram, which a
  cell-filling structure does not provide
- a **local** rule's per-cell median is a background estimate only while the
  structure is a *minority* of the pixels

Both fail quietly at their own edge. The answer is a **mode** the operator chooses,
rather than a cleverer single method or an attempt to detect the regime
automatically — the operator can see which case they are in, and an
auto-detector would be one more thing that is silently wrong.

**Write down where each mode breaks, in the README, next to the choice.** A
dialog that offers two options without saying when to pick which has moved the
problem rather than solved it.

### A stub that accepts input is worse than a missing feature

A dialog that offers a choice whose function is empty takes a channel, runs the
batch and writes a CSV with no rows for it, and nothing anywhere says why.

A feature that is absent announces itself. **A feature that accepts your input
and discards it does not** — and a stub can sit there long enough to be recorded
as a known state rather than an open bug. If something must ship unfinished, it
should refuse its input, not swallow it.

When the operator pushes back on something that was built, separate the part that
was asked for from the part that was overreach, then remove the overreach and
keep the guard.
