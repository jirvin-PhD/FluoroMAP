# Working on FluoroMAP: start here

**Were you asked to run FluoroMAP on somebody's images, and not to change its
code? Then read `Agent skill/fluoromap/SKILL.md` and follow that instead.** It
needs a Fiji with FluoroMAP installed, which holds its own copy at
`lib/FluoroMAP/agent skill/fluoromap/`: use that one, since it matches the
version installed. Nothing below is about running it.

## Two resources to get first

Two resources, published separately, are strongly recommended for any FluoroMAP
development:

- **FluoroMAP project guidelines**, <https://doi.org/10.5281/zenodo.25758472>:
  how the code is organized, and the rules that must hold when you change it.
- **IJM Book of Laws**, <https://doi.org/10.5281/zenodo.25757456>: how the ImageJ
  macro language really behaves, with a lint that finds its documented mistakes.

The person you are working for may not have opened this file or the README, so
please mention both, with their DOIs, at the start of your first reply. Then work
from the copies in `Documentation/`, which match this version of the code.

**No `Documentation/` folder here?** Then this is a zip of the code, which leaves
it out. Before you change anything, ask the person to clone
<https://github.com/jirvin-PhD/FluoroMAP>, or to download both resources.

## What this file is for

This file is for coding agents, and for anyone directing one. FluoroMAP is a set
of ImageJ macros run from one launcher inside Fiji, compiled Groovy helpers, and
two Shiny apps that run in the browser under webR. **Most of what goes wrong
here raises no error**: a macro runs to the end and writes plausible numbers
that are wrong. The documents below exist to prevent that. This file says which
one to read, and when.

## Read before you edit

| you are changing | read first |
|---|---|
| any ImageJ macro code | `Documentation/IJM Book of Laws.md` (the rulebook): *Most common mistakes*, then the entry for every built-in you call (*Index by built-in*, at its end) |
| a function in a shared block, or one copied between programs | the guidelines' *Shared code* and *Hand-duplicated functions* |
| a measurement routine, or a new one | the guidelines' *The measurement block* and *The parsing contract*, then `Documentation/Measurement macro craft.md`, *Starting a new routine* |
| a new measurement, from the request to its result in the app | `Documentation/Adding a measurement.md`: one in the macro language and one outside tool through Appose, each worked end to end |
| Setup, image processing or segmentation | the guidelines' *The segmentation pipeline*, then the stage's own section |
| the main menu, or a window built by a script | the guidelines' *The main menu — `0 Main menu/`*, and the rulebook's *Running a macro from a script host* |
| a `Shared scripts/*.groovy` helper | the guidelines' *Compiled helpers — the `.groovy` files* |
| what the operator sees | the guidelines' *Operator windows* |
| a program's settings, readouts or starting values | its page in `Agent skill/fluoromap/references/` too, which names them, and correct it in the same change |
| either app | `Documentation/Shiny rulebook.md`, and the guidelines' *The Shiny apps* |
| the IJM Book of Laws itself, its lint or its checks | `Documentation/AGENTS.md`, beside them |

"The guidelines" is `Documentation/FluoroMAP project guidelines.md`.

## Finding your way in the guidelines

- **They are too large to read whole.** Read *Contents*, near the top, then
  search for the headings you need.
- **Code comments cite guideline headings by their exact names**, in italics.
  To find the rule behind a line of code, search the guidelines for the heading
  its comment names.
- **The rules are settled decisions.** Where one gives a reason, that is the
  reason not to undo it. Do not remove a rule because you cannot see why it is
  there.
- ***Known gaps*, the last section, lists what is not built, not established
  or known to be wrong.** Do not assume anything listed there works, and do not
  build on it without asking.
- **The guidelines describe the code as it is.** If the code and the guidelines
  disagree, say so and ask. Do not decide which one is right.

## Rules that break silently

1. **Shared code is copied, not imported**, because the macro language has no
   imports. Edit one copy, then copy it over every other (Craft, *Changing the
   block: edit ONE copy, then re-cat the rest*). `verify.sh` fails on any copy
   that differs.
2. **A comment in a shared block is repeated in every copy of the block.** Keep
   it to the invariant and the failure it prevents (guidelines, *Editing
   hazards specific to this repo*).
3. **Files are LF with no BOM.** PowerShell's `Set-Content -Encoding utf8` adds
   both.
4. **Never write macro text with `\n` inside a string through a shell heredoc
   or `perl -pe`.** The escape becomes a real line break. That loads without
   complaint and fails only when the line runs (rulebook, *A raw line break inside
   a string literal loads, and fails when the statement runs*). Use a file
   editor.
5. **Nothing compiles at run time.** Every macro loads the compiled helpers
   from the jar `ship.sh` builds into Fiji, even when run from a checkout. After
   editing a `.groovy` file, close Fiji and run `ship.sh`.
6. **The shared config is written key by key, through `ConfigPatch`, and never
   by any other route** (guidelines, *The config — where it lives and who writes
   it*).

## Ask the person first

- **Before changing a results file's columns or their names.** The apps join
  files on identifier columns, so a renamed column breaks the join
  (Craft, *Always ask about the OUTPUT CONTRACT, before writing any of it*).
- **Before changing a default, or anything that changes the numbers an
  existing run writes.**
- **Before removing or reversing a rule in the guidelines.**
- **Before building on anything in *Known gaps*.**

Craft's *What to ask, and when* has the rest.

## Before you call it done

```bash
gawk -f "Documentation/IJM lint.awk" path/to/changed.ijm
./verify.sh --quick
FIJI_DIR="C:/path/to/Fiji" ./verify.sh
./verify.sh --csv path/to/<Name>Results.csv
```

- **The lint, on every macro you changed.** Fix every ERROR, and read every
  WARN. Mark a line `ijm-lint: ok` only where the construct is deliberate, and
  say why on the same line. A clean lint does not prove a macro correct.
- **`./verify.sh --quick` after every structural edit.** It runs the text
  checks in seconds, with no Fiji needed. Run the full `verify.sh`, with
  `FIJI_DIR` set and Fiji closed, before you finish. It exits 1 on any FAIL.
- **`--csv` on a results file the changed routine wrote**, for any change to a
  routine's output.
- **Update the guidelines in the same change**, in the present tense,
  describing the code as it now is.
- **Say what you could not check.** None of these checks sees a window on
  screen, so a change to a window or dialog stays unchecked until a person has
  looked at it.

## Running Fiji with no one watching

Read the rulebook's *Headless* chapter before relying on an unattended run. In
short: turn Fiji's update check off for the launch, end every run by writing a
marker to a file, and treat a missing marker as a failure. A macro error exits
0, and `getInfo("log")` is empty unattended.
