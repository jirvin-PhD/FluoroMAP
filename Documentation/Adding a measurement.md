# Adding a measurement

How to add one measurement to FluoroMAP from the request to the result in the
analysis app, in two worked cases: a program written in the ImageJ macro
language (Part 1), and an outside Python tool run through Appose (Part 2).
Each case gives the request, what to settle before writing code, the files
touched, the build, the checks and what you see when it works.

This is a route through the other documents, not a replacement for them.
Read these first:

- `AGENTS.md`, at the repository's root.
- The IJM Book of Laws (the rulebook): *Most common mistakes*, then the entry for
  every built-in you call.
- The guidelines: *The measurement block*, *Each measurement's own folder,
  masks and the readout boxes*, *Conventions every routine follows* and
  *The parsing contract*.
- `Measurement macro craft.md`: *What to ask, and when*, *Emitting exactly the
  columns you mean* and *Starting a new routine*.

| word | means here |
|---|---|
| measure | one card on Measurement selection or External programs, drawn the same on every type of data |
| type of data | Single slice, Z-stacks, T-series or Z-stacks + T-series; `single`, `z`, `t` and `zt` in the menu file |
| program | one `.ijm` file, one measure on one type of data |
| the block | the measurement block: everything from a program's first `^//=+$` line to its end, byte-identical in every program |
| the head | everything above the block, the program's own code |
| `<P>` | the program's own function prefix (`Intensity`, `Dispersion`, `Cpm`) |
| the record | the program's name in the Measurement record: the first argument of `WriteMeasurementEntry`, and the menu entry's `record` |
| the menu file | `0 Main menu/FluoroMAP menu manifest.js`, every word the main menu shows |

Paths to code are the repository's. The documents and the lint are in
`Documentation/`. In a checkout that keeps them at its root, leave
`Documentation/` out of the commands.

---

## Part 1. A measurement in the macro language

**The worked example is Dispersion**: how evenly a signal is spread through
each selection. It measures the selection as it is, with nothing to tune, and
is built as Intensity is. Open its files beside these steps.

### 1.1 The request, and what to settle first

The request: *"Measure how evenly a signal is spread through each selection,
on single slices."*

Settle these with the person, in one round, before writing code. Each one
changes the results file, and none of them shows on screen (craft, *Always ask
about the OUTPUT CONTRACT, before writing any of it*):

1. **The readouts and their column names, with units.** Name each for what it
   measures, in capitalised words joined by underscores, the unit last:
   Dispersion's are `Intensity_Gini_Coefficient`,
   `Intensity_Coefficient_of_Variation`, `Half_Signal_Area_Fraction` and
   `Selection_Area_um2`. Look for two names for one quantity: a synonym in a
   column list is a defect.
2. **The types of data.** One program per type. A type still to build is
   planned, and the card says Not built yet. A type the measure cannot apply
   to is left out, and the card says Not for that type.
3. **Whether it finds a structure.** A thresholding measurement finds
   something inside each selection and saves it as a mask other measurements
   can use. A non-thresholding one measures the selection as it is.
4. **Masks and output.** Every readout has Total, In mask and Outside mask
   boxes unless a part has no meaning for it. Per object is offered only where
   there are objects (those the program finds, or a saved mask's, never
   `Nuclear_Mask`'s), Time traces only on a time series.
5. **The field background box**, for a readout of intensity the saved
   background should come off.
6. **Settings.** Prefer none. A setting must never need calibrating outside
   FluoroMAP, and every default is the person's to approve.

What is visible the moment it is built, such as a window's layout or a
wording, is settled by building it and showing it, not by asking.

### 1.2 The files

| file | holds | Dispersion's |
|---|---|---|
| `2 Measurement routines/<folder>/<Name> Measurement.ijm` | the program: its head, then the block | `Subcellular distribution/Dispersion/Dispersion Measurement.ijm` |
| `README.txt` beside it, or `README - <program file>.txt` for a second program in the folder | the protocol window by window, the readouts, the columns and the output, for a reader of the folder | `README.txt`, and `README - Dispersion 3D Measurement.txt` for its sibling |
| the menu file | the measure, and one entry for each type it runs on | measure `dispersion`, entry `m-dispersion` |
| `FluoroMAP project guidelines.md` | the program's section and its row in *The measurement routines*' table; a *Hand-duplicated functions* row for any function shared with another program; *Known gaps* for what is not built, with the card counts there | *Dispersion in a mask*, *Dispersion 3D*, *Dispersion T*, *Dispersion 3D T* |
| `Agent skill/fluoromap/` | a page in `references/` for each type it runs on, and its row in `SKILL.md`'s table, so an AI agent can run it | `2d-dispersion.md` and its siblings |
| `verify.sh` | usually nothing: `shared_names` finds a function defined in two programs by itself. A named group only for a set that must stay whole, as the 4D reader's | nothing |
| a test of your own | 1.4 | |

**Nothing in the analysis apps changes.** They read every column that is not
an identifier (*The parsing contract*).

### 1.3 Build it

**1. Choose the template**, by type of data and kind (craft, *Starting a new
routine*):

| the new program | copy the head of | it reads |
|---|---|---|
| Single slice, measures the selection as it is | Intensity, `Intensity/Intensity Measurement.ijm` | `Individual Selections/`, through the block's `BuildFileList` and `OpenImage` |
| Single slice, a threshold to tune | Mito morphology, `Morphology/Mitochondrial morphology/MitoMorphology Measurement.ijm` | the same |
| Single slice, shape descriptors | Outline shape, `Morphology/Cell morphology/CellMorphology Measurement.ijm` | the same |
| Z-stacks | Intensity 3D | `3D Selections/`, through the hand-copied `Build3DFileList`, `Open3DImage` and `Read3DBackground` |
| T-series | Dispersion T | `Timecourse Selections/`, through Timecourse's hand-copied readers |
| Z-stacks + T-series | Intensity 3D T | `Timecourse 3D Selections/`, through the 4D reader's nine hand-copied functions (*The 4D reader*) |

Build the Single slice program first, then each other type from its own
template. A function that does the same thing in two programs keeps one body
in both, or `verify.sh` fails it. Give a function its own name where your copy
must differ.

**2. Copy the head and make it yours.** Write the head to a scratch file and
join the block on with craft's split and join (*Changing the block: edit ONE
copy, then re-cat the rest*). Never type or paste the block. Then rename:

- `var MeasureName = "<Name>";`, among the globals declared above the block.
  It names the
  folder `_Measurement - <Name>`, the results `_<Name> Results.csv` and the
  settings `<Name> Settings.csv`. It is unique across programs and carries the
  type (`Dispersion 3D T`).
- The record, the first argument of `WriteMeasurementEntry` (`"Dispersion"`).
  It becomes a file name, so it holds no slash.
- The template's prefix on every function of its own, with
  `<P>RepeatSettings`, `<P>RepeatApply`, `<P>AppliedDefaults` and the harness
  global `<P>SetupScripted` among them.
- The repeat keys' prefix (`Dispersion.Channels`, `Dispersion.Readouts`).

Keep every global the block's header lists declared at file scope, a string
one as `""`: a block function writing an undeclared global makes a local and
does nothing.

**3. The readout catalogue.** One function sets the readouts as parallel
arrays, which every window and writer walks, so a label cannot drift between
the sheet, the settings and the repeat. Dispersion's
`BuildDispersionReadouts`:

| array | Dispersion's first entry |
|---|---|
| `ReadCol`, the column | `"Intensity_Gini_Coefficient"` |
| `ReadLabel`, the sheet's row | `"Gini coefficient"` |
| `ReadHead`, a heading over the rows | `"Readouts"` |
| `ReadText`, the descriptor under the row | `"Intensity_Gini_Coefficient: How unevenly the signal is shared among the region's pixels, ..."` |
| `ReadOn`, Total, In mask and Outside mask ticked at the start | `"1,0,0"` |

The block's `ReadoutRows` draws a row each with its three boxes,
`ReadoutTicks` reads them back, and `ReadoutColumn` names a part's column:
`Mean_Intensity_in_Mitochondrial_Mask`.

**4. `MeasureOne`, one selection.**

- The outline is overlay entry 0 (`SelectionROI`).
- Every level, statistic and object comes from inside the outline, or from
  the saved field background (*The field background*), never from the crop
  around it. A `Make Inverse` is followed at once by clearing what it selects
  (`verify.sh`'s `outside_reads`).
- Build each row yourself: `MakeLabel(channel, measurement, CleanName)` into
  `Label`, then `setResult` under your column names, with values from
  `getValue` under ImageJ's keys. Never `run("Measure")` for a row (craft,
  *Emitting exactly the columns you mean*).
- Write every column on every row. A column first written on a late row reads
  0 on the rows before it.
- An undefined value is NaN, never 0. A part with pixels in which nothing was
  found reads 0 for a count, a sum or a fraction, and NaN for a mean. A part
  with no pixels at all is NaN, except its area, which is 0.
- A thresholding program saves what it found with `SaveSelectionMask`, as
  labels, one file per selection, so other measurements can measure in it
  (*Each measurement's own folder, masks and the readout boxes*).

**5. The main body, in the template's order.** Intensity's:

```
ReadMeasurementConfig();                      // the results root, from FilePath alone
BuildFileList();                              // every selection; stop, saying so, if none
Build<P>Readouts();
RepeatRun = <P>RepeatApply();                 // a repeat answers every window
if (RepeatRun == 0) {
    AskMaskUse();                             // "Masks", only when a mask is saved
    <P>AppliedDefaults();                     // windows open on applied settings
    // a reference selection on screen, then
    SetupDialog();                            // the options sheet
}
// the pass, in batch mode: OpenImage(f); MeasureOne(f); for every selection
// three counts into the completion notes: the file list, the loop, the rows
Write<P>Settings();                           // WriteSettingsCSV, then WriteMeasurementEntry
close("Log");
WriteResultsCSV(MeasureResultsName(), CellCount);   // the CSV, then the end-of-run window
```

**6. Repeat analysis.** Copy the template's repeat functions and rename them:
the three entry points below and every reader they call (Intensity's
`IntensityRepeatRead*` and `IntensityRepeatRaw*`). `<P>RepeatSettings` returns the run's answers as `<Prefix>.<Key>=<value>`
lines, the fourth argument of `WriteMeasurementEntry`. Every run keeps its own,
so a program run in two masks is repeated in both. `<P>RepeatApply` reads
them back in a repeat and answers every window, and anything this run cannot
offer (a channel, a mask, a readout) stops the run, naming it.
`<P>AppliedDefaults` reads the same keys leniently, to open the windows on
them (*Repeat analysis*; *Repeat analysis settings*).

**7. The settings record.** Two pairs of key and value arrays from the same
values. The settings file's, given to `WriteSettingsCSV`: the sheet's answers
in its words and order, then what the program did without asking, marked
`(fixed)`, then the channels, the `Selections` line, the pixel size and the
counts (*Conventions every routine follows*). The record's, given to
`WriteMeasurementEntry`: the fields the operator was shown, in the order they
were met, `""` for one not shown this run, then the selections measured and
each skip that is not 0 (*The Measurement record*).

**8. The README.** Copy the template's and rewrite every line. It opens with
the two link lines, `FluoroMAP Hub:` and `FluoroMAP Measurement processing:`,
then says what the program measures, each readout and its column, each window
in the order it opens, and where the results go.

**9. The menu entry.** The measure goes in Measurement selection's `measures`,
under its section, and one entry per type follows with the other entries:

```js
{ id: "dispersion", label: "Dispersion", section: "Non-thresholding measurements",
  blurb: "How evenly a signal is spread through each selection",
  planned: [] },
```

```js
{
    id: "m-dispersion",
    measure: "dispersion",
    data: "single",
    label: "Dispersion",
    file: "2 Measurement routines/Subcellular distribution/Dispersion/Dispersion Measurement.ijm",
    record: "Dispersion",
    next: "link-single",
    blurb: "How evenly a signal is spread through each selection",
    detail: [
        "<what it measures and how, a paragraph a string>",
        "",
        "<what each window asks, and where the results are saved>"
    ],
    result: "_Measurement - Dispersion/"
},
```

- `record` equals the program's `WriteMeasurementEntry` name, or
  `Check manifest.js` fails. Repeat analysis finds the program by it.
- `next: "link-single"` makes the end-of-run window's Proceed open
  Measurement processing.
- `planned` lists the types still to build. A type in neither `planned` nor
  an entry is Not for that type.
- A blurb is 52 characters or fewer, or it wraps and moves the cards under it.
- `detail` is what the operator reads on the program's Info screen. Write it
  for someone who has never seen the repository.
- The menu file is ES5, for Rhino: no `let`, `const`, arrow functions or
  trailing commas.

**Operator text**, in every sheet, note, blurb and `detail`: short and plain,
no semicolons, no em dashes, no closing period on a blurb, and never the word
"manifest".

**10. The guidelines**, in the same change and the present tense, describing
the program as it is: its section under *The measurement routines*, its row in
that section's table of folders and outputs, a *Hand-duplicated functions* row
for each function it shares, the *Repository map* if it adds a folder, and
*Known gaps* for anything not built or not established, with the card counts.
No dates, no names and no history.

### 1.4 Checks

Fix every failure before going on.

```bash
gawk -f "Documentation/IJM lint.awk" "2 Measurement routines/<folder>/<Name> Measurement.ijm"
./verify.sh --quick
```

- **The lint**: fix every ERROR and read every WARN. Mark a line
  `ijm-lint: ok` only where the construct is deliberate, with the reason on
  that line.
- **`--quick`**, the text checks, no Fiji: the block joined byte for byte
  (`block_identity`), copied functions identical (`shared_names`,
  `hand_copies`), brackets, no string broken across a line, paths built on the
  results root (`results_folder`) and nothing read outside the outline
  (`outside_reads`).

**Then your test.** None of these checks runs the program, so write a test
that does, headless:

1. **Build an experiment with known answers** in a temporary folder:
   `_FluoroMAP Results - <experiment>/<condition>/Individual Selections/Selection <n> <image>.zip`.
   Each selection is made as Segmentation makes one: an ImageJ ZIP of the
   crop, the outline as overlay entry 0, calibrated in microns, with its
   `FluoroMAP.Object` and `FluoroMAP.SelectionSet` properties (*Every
   selection says what it is*). Make every readout's value known by
   construction: an even region, a region whose signal sits in a few pixels,
   halves that add up to the whole, a mask in and outside the outline, a part
   with no pixels.
2. **Copy the program and change two things.** Set its `<P>SetupScripted`
   global from a Java property in front of its first statement, so the sheet
   is answered with no window. The answer is the text the sheet would return,
   one `key=value` line per row. Comment out `setTool`, which stops a headless
   run. A sheet left unanswered stops a headless run, saying there is no
   screen.
3. **Write a driver macro**, which does what the main menu does:
   - writes `FilePath=<experiment folder>` into `FluoroMAP Config.txt` in
     `getDirectory("preferences")`, the only key a program reads;
   - answers "Masks", which opens whenever a mask is saved for the
     selections, through the Java property `fluoromap.scripted.maskuse`
     (`button=Measure with a mask`, or `button=Measure without a mask`)
     and, with several masks, `fluoromap.scripted.maskpick` (`pick=k0` for
     the first);
   - runs the copy in an `ij.macro.Interpreter` of its own, from a script
     `eval`, with errors ignored and **the repository's root as its
     argument**: `CompiledLoad` and `EndOfRun` read the root from
     `getArgument()`, and the copy's `exit` then ends the copy, not the
     driver, which reads its error message back;
   - writes its results to a file, and a last line to mark the end.
4. **Run Fiji headless, in a home of its own**, as the rulebook's *Headless*
   says: `-Dimagej.updater.disableAutocheck=true` and
   `-Duser.home=<test home>` before `--headless`, and no `--`. The test home
   keeps the driver's config out of the person's own. A missing last line is
   a failure, since a macro error exits 0.
5. **Check every value** against an independent computation on the same
   pixels, such as Python, then the column names, the identifier columns, the
   settings and the record entry.
6. **Foils**: broken copies of the program that must each fail the check, for
   example a part written under another part's column, the outline not
   applied, or a NaN written as 0. A check no foil fails proves nothing.

Then, with Fiji closed:

```bash
FIJI_DIR="C:/path/to/Fiji" ./verify.sh
./verify.sh --quick --csv "<test folder>/_FluoroMAP Results - <experiment>/_Measurement - <Name>/_<Name> Results.csv"
```

- **The full run**, a few minutes: `menu_checkers` runs `Check manifest.js`
  on both script engines (the entry's file exists, `record` is the program's,
  one program per measure and type, no planned type with a program). Run
  `Check manifest.js` yourself to see each screen's grid.
- **`--csv`**: the file the apps will be given opens with the identifier
  columns, every row's identifiers are whole numbers and the `Object` column
  holds one value.

**Say what you could not check.** No check sees a window, so the sheet, the
reference selection and the end-of-run window stay unchecked until a person
has looked at them.

### 1.5 What you see when it works

1. **The menu.** Measurement selection on Single slice shows the card under
   its section, with the blurb under its label. Its Info screen shows the
   entry's `detail`. On a type with no program the card is greyed, and its
   Info lists the types the measure runs on.
2. **The run.** "Masks" when another measurement saved masks for these
   selections, then the sheet: the channel buttons, a row for each readout with
   its three boxes, the field background box. The pass runs in batch mode.
   The end-of-run window gives the notes and **Proceed to Measurement
   processing**.
3. **The disk**, in the experiment's `_FluoroMAP Results - <experiment>/`:

   ```
   _Measurement - Dispersion/
       _Dispersion Results.csv          a row per selection and channel
       Dispersion Settings.csv
   _FluoroMAP Documentation/Measurement Settings/
       Dispersion entry.txt             the program's part of the Measurement record
   ```

   Measured in a mask, the folder is `_Measurement - Dispersion-<Mask>` and
   the entry `Dispersion-<Mask> entry.txt`. The
   results open `Condition,Image,Selection,Channel,Measurement,Object,Selection_Set`,
   then the readouts (*The identifier columns*).
4. **The app.** Load `_Dispersion Results.csv` in Measurement processing. Its
   row reads `✓ ImageJ · <n> cells, <k> conditions`, the noun from the
   `Object` column. Each readout is in the measurement list, as
   `Channel<N> <column>` when the file holds more than one channel. A file the
   app refuses is named with what it could not read. Fix the program, not
   the app.

---

## Part 2. An outside tool through Appose

**The worked example is cp_measure**: CellProfiler's measurement code as a
Python library (cp_measure 0.4.0, MIT), measuring each selection inside
FluoroMAP with no CellProfiler installed. Appose, which Fiji ships, builds the
tool's Python environment with pixi the first time it runs and keeps one Python
worker, which the macro reaches through a compiled Groovy helper. Cellpose
segmentation and Mito morphology (Nellie) run the same way.

All of Part 1 applies to the programs. This part adds the environment, the
helper, the install and shipping.

### 2.1 The request, and what to establish first

The request: *"Add cp_measure to External programs. It accepts any type of
data and allows defining a mask."*

Before building, establish each of these by running the tool, not from its
documentation, and report them to the person (craft, *Replacing a dependency
is a measurement, not a judgement*):

1. **The license**, and how the tool asks to be cited.
2. **That it installs on Windows**, and on Linux and Apple-silicon macOS, from
   conda-forge and PyPI with no compiler: solve a pixi lock for those
   platforms and run the tool from it. A tool that needs a build step on
   Windows cannot be installed this way. Note the download size, which the
   operator is told.
3. **What it measures on each type of data**, on shapes with known answers: a
   disc, a ball, a constant image, 8-, 16- and 32-bit. Four of cp_measure's
   nine families give nothing at all on a 3D label image, silently.
4. **Whether it takes arrays or files.** Arrays go through shared memory and
   nothing is written. A tool that reads files needs a fresh work folder for
   every call (Nellie's `freshWork`, *Mito morphology (Nellie)*).
5. **Whether it reads pixels outside the region it is given.** FluoroMAP sets
   every pixel outside the outline to 0 before the call, so a reader outside
   its region is moved by that (cp_measure's granularity is).
6. **The reference to score it against**: the original program, and
   FluoroMAP's own readouts where the definitions match.

**Ask the person before downloading anything.**

### 2.2 The files

| file | holds | cp_measure's |
|---|---|---|
| `Shared scripts/<tool> environment/pixi.toml` and `pixi.lock` | the pinned environment | `Shared scripts/cp_measure environment/` |
| `Shared scripts/<Tool>.groovy` | the compiled helper | `Shared scripts/CpMeasure.groovy` |
| a program per type, each with a README | as Part 1 | `2 Measurement routines/cp_measure/CpMeasure Measurement.ijm`, and its 3D, T and 3D T programs beside it |
| the menu file | the measure in External programs' `measures`, and an entry per type built | measure `cpmeasure`, entries `m-cpmeasure` (Single slice), `m-cpmeasure3d` (Z-stacks), `m-cpmeasuret` (T-series) and `m-cpmeasure3dt` (Z-stacks + T-series) |
| `ship.sh` | a `rule()` line sending the environment to `lib/FluoroMAP/` | the `cp_measure environment` line |
| `verify.sh` | `check_long_imports`, which names each Appose helper's file, extended to yours, and the functions the programs share added to `HAND_COPIES` | both |
| `LICENSING.md` | a section for a tool downloaded at first use | *cp_measure: downloaded at first use, not shipped* |
| `FluoroMAP project guidelines.md` | Part 1's, plus the helper's row in *Compiled helpers — the `.groovy` files* and the environment in *The three roots* | *cp_measure*, and the sections under it for each type |

### 2.3 Build it

**1. The environment.** A `pixi.toml` pinning Python, the tool, `appose` and
every package the tool needs to exact versions, for `win-64`, `linux-64` and
`osx-arm64`, and the `pixi.lock` solved from it:

```bash
pixi lock --manifest-path "Shared scripts/<tool> environment/pixi.toml"
```

The helper installs with `PIXI_LOCKED=true`, so a lock that no longer matches
the toml is refused, never solved again. Take the pins of an environment
already shipped where they fit (cp_measure takes Nellie's numpy, scipy and
scikit-image), so the shared cache holds one copy of each. The toml's header
says what the environment is for and where it is installed.

**2. The helper.** Copy the closest one: `CpMeasure.groovy` for a tool that
takes arrays, `Nellie.groovy` for one that reads files. Rename the class
(`FluoroMap<Tool>`, one top-level class, in no package) and its keys
(`fluoromap.<prop>.*`). No underscore in the file name. One command a call,
its fields joined by `|`, every answer starting `OK|` or naming its failure:

| command | does | answers |
|---|---|---|
| `status\|<root>` | whether the environment is installed | `OK\|ready`, or `OK\|install\|<MB to download>` |
| `install\|<root>\|<step row>` | builds the environment once, through Appose and pixi, into Appose's folder under `fluoromap/<tool>/`, beside the cache the other tools share | `OK\|installed\|<s>`, `NONET\|<what failed>` or `NOSPACE\|<MB needed>\|<MB free>` |
| `start\|<root>` | starts one Python worker for the Fiji session | `OK\|` and the versions, for the record |
| the tool's own commands (cp_measure's `columns` and `measure`) | the image and labels through shared memory, the values back as text | `OK\|` and a line per label |
| `stop` | ends the worker | `OK\|stopped` |

Keep from the template: numpy imported on the worker's main thread first,
one builder for install and start, Fiji's proxy passed to pixi, and the
`LONG_HOME`, `windows()` and `LONG_IMPORTS` text, identical in every Appose
helper, so a home folder of 80 characters or more still imports on Windows.
Keep `@CompileStatic` and every method under 8000 bytes of bytecode
(*Compiled helpers — the `.groovy` files*). The file's header gives every
command and every rule.

**3. The macro side**, in each program's head, copied from cp_measure's and
renamed:

- `<P>Load()`, one line:
  `CompiledLoad("<Tool>.groovy", "FluoroMap<Tool>", "<prop>", "<what it is>");`
- `<P>CallRaw(args)`, which sets `fluoromap.<prop>.args` and reads the
  instance's answer, and `<P>Call(args)`, which stops the run on any answer
  not starting `OK|`.
- `<P>Prepare()`, called **after the sheet**, so a run closed at the sheet
  downloads nothing: `status`, then `install` with a Log line giving the
  download size and a plain stop for `NONET|` and `NOSPACE|`, then `start`.
  Check what the worker says it can do against what the program offers
  (cp_measure's families on z stacks) and stop if they differ.
- Stop the worker when the pass ends. A Python worker left running keeps a
  headless Fiji from exiting.

**4. Hand the tool FluoroMAP's meaning, and convert what comes back:**

- Every pixel outside the outline set to 0. The region as labels: the outline
  as one label for Total, the outline and the mask for In mask, the outline
  less the mask for Outside mask, and a labelled mask's objects for Per
  object.
- The image's own counts, never rescaled to the data. Where the tool needs
  another form, convert it as the original program does, and say so in the
  record (cp_measure's texture is given the counts over the bit depth's range,
  as CellProfiler reads them).
- Sizes, lengths and positions in microns from the calibration, the unit in
  the column name. Intensities in counts.
- Column names with the tool's prefix and its own feature names, so a reader
  can look them up: `CPM_Intensity_Mean_Intensity`,
  `CPM_Intensity_Mean_Intensity_in_<Mask>`. `_3D` last. A feature the tool
  always leaves empty is not written.
- A family a type or bit depth cannot measure is greyed on the sheet, saying
  why, never left off without a word.

**5. Settings.** The tool's own defaults, each written in the settings
record. Offer none.

**6. The record.** The tool's version and its libraries' (from `start`),
every fixed setting, the rule for the pixels, the units, the counts, the time
spent in the tool, and the citation.

**7. The menu.** The measure goes in External programs' `measures`, under its
section, with a `detail` saying what the tool is and that its first run
installs it, with the download size. One entry per type, as in Part 1, and
`planned` for the types still to come.

**8. Shipping.** A `rule()` line in `ship.sh` sends
`Shared scripts/<tool> environment/` to
`lib/FluoroMAP/<tool> environment/`: the Updater carries no `.toml` or `.lock`
under `plugins/`, so the helper reads them from `lib/` in an installation and
from `Shared scripts/` in a checkout. The helper itself needs no line, since
`ship.sh` compiles every `Shared scripts/*.groovy` into the helpers' jar
(*Shipping to the update site*).

**9. Licensing.** A section in `LICENSING.md`: what FluoroMAP ships (the two
pinned files and the helper), what is downloaded at first use and from where,
and each package's license. The README and the record cite the tool.

### 2.4 Checks

Part 1's checks, and these:

- **A checkout runs the jar's helper, not the source.** Every program loads
  its helper from the jar `ship.sh` builds into Fiji, and from a checkout the
  jar must record the source's SHA-256, or the program stops (*Compiled
  helpers — the `.groovy` files*). So a test compiles the working tree's
  helper in its own Fiji with Groovy's class loader, puts the instance in
  `fluoromap.<prop>.obj` and the key `CompiledLoad` computes for a checkout,
  `jar <path> <size> <modified>`, in `fluoromap.<prop>.key`, and
  `CompiledLoad` then takes that instance.
- **A run from the menu needs the jar rebuilt.** Close Fiji and run
  `ship.sh`, as `AGENTS.md` says. It writes into the person's Fiji
  installation, so tell them first.
- **Test on an environment already installed**, copied into the test's own
  home folder, so no test downloads anything.
- **Four tests, each with foils:**
  1. the helper in Fiji against the worker's own code run in plain Python on
     the same arrays, and known answers: a disc's area in microns, a constant
     image's mean, Pearson's 1 on two identical channels, In mask and Outside
     mask adding up to Total, and the refusals;
  2. which features the tool gives on each type of data and bit depth, and
     which read pixels outside their label;
  3. each program end to end, as Part 1's test;
  4. real selections against the reference, reported as how the tool scores.
     cp_measure gives CellProfiler's values on 99.6% to 100% of values in
     seven of its nine families, Costes included once each pair is fitted
     once, as CellProfiler fits it.
- **The full `verify.sh`**: `long_imports`, once extended to your helper,
  holds its import prefix to the other helpers', and `hand_copies` holds the
  functions your programs share.

### 2.5 What you see when it works

As in Part 1, with these differences:

1. **The card is on External programs**, the dark bar on Measurement
   selection, which opens on the type Measurement selection was showing.
2. **The first run installs the tool.** The sheet's note says it will and how
   much it downloads. After Measure, the Log says the install has started and
   the status bar shows its progress, then the pass runs. Later runs start
   the worker in seconds, with no internet.
3. **The record names the tool's version and cites it.** The columns start
   with its prefix and load into Measurement processing like any other
   program's.
