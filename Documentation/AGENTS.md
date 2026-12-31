# Using the IJM Book of Laws: start here

This file is for coding agents, and for anyone directing one.
`IJM Book of Laws.md`, the *rulebook* for short, records how the ImageJ macro
language actually behaves. **Most of its entries describe a mistake that raises
no error**: the macro runs to the end and gives plausible numbers that are wrong. Use it as below whenever you write, edit or
review ImageJ macro code, in a `.ijm` file or as macro text inside a script.

## Before you write

1. **Read *Most common mistakes*, at the top of `IJM Book of Laws.md`.** A line marked
   **(lint)** is one `IJM lint.awk` catches. Every other line you have to catch
   yourself.
2. **Look up every built-in you are about to call** in *Index by built-in*, at
   the end, and read the entries it lists.
3. **Search the file rather than reading it whole.** Each heading states its
   rule in the words of the code it governs, so a search for a built-in's name
   finds its rules.

## How far to trust an entry

| tag | what to do with it |
|---|---|
| **[TESTED]** | act on it. A check in `IJM Book of Laws tests/` re-proves it |
| **[OBSERVED]** | the behavior is real, but the stated cause may not be. Do not build on the cause |
| **[READ]**, *read from* | taken from ImageJ's or the plugin's own code, not run. Run it before you rely on it |
| **[ASSUMED]** | reasoned, not measured. Do not build a guard on it without testing it first |
| no tag | advice: a practice, not a claim about ImageJ |

An entry's first word says how the mistake shows itself. **SILENT means no
error will tell you.** Check the value, not whether an error appeared. ABORT,
**late**, means the macro stops only when the line runs, so a branch no test
takes hides it.

**Every tag holds for the build it was measured on.** On another Fiji or ImageJ
build, run the checks (below) before relying on a rule. Plugin option strings
change between builds most often.

## After you write

```bash
gawk -f "IJM lint.awk" file.ijm
gawk -v warn=0 -f "IJM lint.awk" file.ijm
```

- **One finding per line**: `file:line: ERROR|WARN rule: message (rulebook entry)`.
  It exits 1 if it printed any ERROR. The second command prints ERRORs only.
- **Fix every ERROR.** A [TESTED] entry says that line aborts, hangs or gives a
  wrong value.
- **Read every WARN.** The line is legal, but it has the shape a documented
  mistake takes.
- **Mark a line `ijm-lint: ok` only where the construct is deliberate**, and
  say why on the same line.
- **A clean lint does not prove a macro correct.** It types a value only where
  the text says so, and misses what it cannot type.

## Running a macro with no one watching

Read the *Headless* chapter first. Its rules, in short:

- **Turn the update check off for the launch** (*Every launch reads every update
  site: turn the check off for unattended runs*):
  `fiji-windows-x64.exe -Dimagej.updater.disableAutocheck=true --headless --console -macro <file> <arg>`.
- **A macro error exits 0.** End every run by writing a marker to a file, and
  treat a missing marker as a failure, whatever the exit code (*An unattended
  run's silence is not success: end every run by writing a marker*).
- **Write what you need to read back to a file.** `getInfo("log")` is `""`
  unattended.
- **The process can outlive its macro.** Decide that a run has finished from
  the marker, and stop the process by its ID.
- **Do not write macro text holding `\n` through a shell heredoc or
  `perl -pe`.** The escape becomes a real line break inside the string, which
  loads and fails only when the line runs (*A raw line break inside a string
  literal loads, and fails when the statement runs*). Use a file editor.

## When Fiji and the rulebook disagree

- **Do not change a rule from one observation.** Isolate it first: write a
  check in `IJM Book of Laws tests/` (*Writing a check*, in its README), give it the
  slug of the entry's heading as its id, and run it.
- **Tag a new rule [TESTED] only once its check passes.** Until then it is
  [OBSERVED] or [ASSUMED].
- **Write the rule, not the story.** That means a heading that states the rule
  in the code's words, the failure word, the tag, and wrong and right code
  where the fix is not obvious. How it was found does not go in the rulebook.
- **After any edit to the rulebook**, check its index and its coverage:

```bash
gawk -v mode=rulebook -f "IJM lint.awk" "IJM Book of Laws.md"
cd "IJM Book of Laws tests" && gawk -f coverage.awk "../IJM Book of Laws.md" *.ijm *launcher.sh
```

- **After a Fiji upgrade, run every check**, with no Fiji open. A FAIL means
  that entry, as written, does not hold on the new build:

```bash
bash "IJM Book of Laws tests/run all.sh" <Fiji folder>
IJMTEST_RUNS="headless" bash "IJM Book of Laws tests/run all.sh" <Fiji folder>
```

The second command makes the one run that puts nothing on the screen.
