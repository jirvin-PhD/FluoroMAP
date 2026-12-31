//////////////////////////////////////////////////////////////////////////////
// FluoroMAP main menu - MANIFEST
// Copyright (C) 2026 University of Rochester
// Licensed under the GNU General Public License v3.0 or later; see LICENSE.txt.
//
// Every label, path, description and stage key the launcher shows lives here
// and nowhere else. The launcher renders this file; it knows how to read the
// config and the stage counts, and it knows nothing about what the entries MEAN.
// Adding a routine, rewording a description or reordering a group is an edit to
// this file alone.
//
// THIS IS THE ENTIRE OPERATOR-FACING SURFACE. The shipped update site carries no
// menu tree and no README files - the launcher window is the only thing an
// operator reads. Text that would have gone in a README goes in `detail` here.
// Write it for someone who has never seen the repository.
//
// ---------------------------------------------------------------------------
// HOW IT IS LOADED
//
// The launcher reads this file with IJ.openAsString() and eval()s it, rather
// than calling the host's load(). eval is core JavaScript; load() is a property
// of the script host, and WHICH host answers is not
// fixed - a .js file went to Nashorn on a build that also bundles Rhino.
//
// WRITTEN TO THE RHINO / ES5 FLOOR for the same reason. No let, no const, no
// arrow functions, no trailing commas. Nashorn accepts all of those and will
// stop existing: it was removed from the JDK in Java 15, and the fallback is the
// OLDER engine, not a newer one. See IJM Book of Laws.md, "Running a macro from a
// script host".
//
// ---------------------------------------------------------------------------
// PATHS ARE REPOSITORY-RELATIVE, AND THE SHIPPED TREE MIRRORS THE REPOSITORY
//
// `file` on every entry is the path as it appears in this repository. The
// staging script (ship.sh) copies that tree unchanged into Fiji.app/plugins/FluoroMAP/, so
// one manifest addresses both layouts and no path is ever rewritten between
// them. **Flattening or renumbering the shipped tree breaks every entry at
// once**, and it breaks them silently - the launcher would show a full menu of
// buttons that resolve to nothing.
//
// ---------------------------------------------------------------------------
// TOOLS THAT ARE NOT STAGES ARE DELIBERATELY ABSENT
//
// A tool that is not a pipeline stage is not in this manifest and its omission is a decision, not an
// oversight. Nothing reads what it writes, nothing
// depends on it having run, and deleting its output costs only the output.
// Do not add it back without deciding what a "not a stage" group means in a
// menu whose whole organising idea is stage order.
//
// ---------------------------------------------------------------------------
// FIELD REFERENCE
//
// group.branch      null shows the group always. Otherwise it must equal the
//                   Branch= stamp on Image processing's manifest ("Automated" /
//                   "Manual"), which the branch's Image processing writes as
//                   it starts a run; the launcher tracks only the matching
//                   branch, and both before either has run (IsTracked;
//                   `shared` entries always).
// group.ordered     true  = a sequence, drawn as a line of steps. Every entry is
//                           TRACKED: its mark on the line says done, started,
//                           or not run.
//                   false = independent entries in any order. Nothing is tracked
//                           unless it opts in with `staged`.
// group.sectionNotes  optional { "<section name>": "<note>" }. Rendered after
//                   that section's heading. Add one only where the section
//                   differs from what group.note already says - a note under
//                   every heading is a note nobody reads.
//
//                   NO GROUP USES IT AT PRESENT:
//                   a heading with a
//                   line of italics under it reads as something to get past,
//                   and what such a note says is already in the entries own
//                   blurbs and detail. The mechanism stays because the next
//                   group that needs a note should not have to rebuild it.
//
//                   A KEY THAT NAMES NO LIVE SECTION RENDERS NOTHING and reports
//                   nothing - the launcher looks it up by name and a miss is
//                   undefined, so a renamed section takes its note off the screen
//                   in silence. Renaming one is a two-place edit, and
//                   `Check manifest.js` is the only thing that catches a miss.
// group.sectionNeeds  optional { "<section name>": "<what it needs>" }. An amber
//                   tag after that section's heading, for a section that needs
//                   something an ordinary experiment does not have
//                   - a few words, as "Needs CellProfiler". Keys
//                   must name a live section, as for sectionNotes, and
//                   `Check manifest.js` asserts it the same way. NO GROUP USES
//                   IT AT PRESENT: a group with dataTypes draws its measures'
//                   headings, which carry no tag, and a measure's `needs` is
//                   the same tag on its own card (group.measures).
// group.dataTypes   optional, unordered groups only:
//                   [{ id, label, folders, none }], a row of equal buttons at
//                   the top of the group's screen saying what the operator's
//                   data is, one chosen at a time (Measurement selection and
//                   External programs, both FLUOROMAP_DATA_TYPES below:
//                   Single slice, Z-stacks, T-series, Z-stacks + T-series).
//                   A type is AVAILABLE when a condition folder of the
//                   experiment's results root holds one of its `folders` with
//                   a selection in it, a .zip or .tif file: the launcher reads
//                   the disk on every render (DataTypesFound), never the
//                   config. An unavailable type's button is greyed, and a
//                   press shows its `none` and changes nothing. THE FIRST IS
//                   THE DEFAULT whenever it is available, else the first
//                   available, else the first; `none` is the amber tag under
//                   the buttons while the type chosen has no selections. The
//                   choice is the screen's own state. A screen opened from
//                   another's dark bar (barOf) starts on the type that one is
//                   showing, when both have dataTypes. With dataTypes the
//                   group's cards are its `measures`, and every entry is one
//                   measure's program for one type.
// group.measures    with dataTypes: [{ id, label, section, blurb, planned,
//                   needs, detail }], the group's cards in this order, drawn
//                   the same on every type. On a type, a measure's card runs
//                   the entry whose `measure` is its id and whose `data` is the
//                   type. With no such entry it is greyed and runs nothing:
//                   tagged "Not built yet" when the type is in its `planned`,
//                   "Not for <type>" otherwise. Its card shows its own `label`
//                   on every type and the entry's blurb (a greyed card's
//                   is in its Info), each 55 characters or fewer, two lines on
//                   a card: a third line moves the cards under it off their
//                   places on one type; `section` is a heading as an entry's
//                   is, so measures sharing one sit together. A greyed card's
//                   Info shows its `detail`, when it has one, then lists the
//                   types the measure runs on. `needs`, optional, is an amber
//                   tag after the label on a card that runs a program, for a
//                   measure needing something an ordinary experiment does not
//                   have ("Needs CellProfiler"). A measure's id is unique
//                   across the whole file. `Check manifest.js` asserts the
//                   grid and prints every planned pair: the programs still
//                   to build.
//
// group.label      the group's own name, the heading on the group's own screen
//                   and on its Info screen, and the name other programs and the
//                   records call it by. Name the thing it does ("Thresholded
//                   segmentation"), not where it sits in the tree. The home-screen
//                   card says it too, unless the group has a homeLabel.
//
// group.homeLabel  optional: a shorter name for the group's home-screen card,
// group.homeBlurb  where its row's heading already says the rest, and a few words
//                   under it. The segmentation groups' cards are side by side, so
//                   each has to fit one line in a third of the width.
//
// group.barOf      optional: the id of the group whose screen opens this one,
//                   from a dark bar at the bottom, instead of a card on the home
//                   screen. The bar says this group's label. Back returns to
//                   that screen, on the type of data it was showing. One
//                   group per screen. barOf has to name a group.
//
// logo / logoWidth  repository-relative image for the home screen, and the width
//                   to scale it to. Read from the file at run time; a missing
//                   image costs the logo and nothing else.
// tagline           array of lines beside the logo, in the soft ink under the
//                   title. What FluoroMAP is, for somebody who has just
//                   installed it. One paragraph : each entry is
//                   a line break the reader sees.
//
// experimentInfo    array of lines. What the Info segment of the experiment
//                   card shows - the one home-screen Info with no group or
//                   link behind it, so its text lives at the top level rather
//                   than nested under one.
//
// experimentMap     the folder structure FluoroMAP needs, drawn at the top of the
//                   experiment's Info, over experimentInfo: `title`, `warning`
//                   (a line on amber across the panel) and `rows`, one per
//                   folder or image, top to bottom, as { level, kind, label,
//                   note }. `level` is how deep it sits, 0 the experiment
//                   folder, and `kind` "folder" or "image" is its picture. The
//                   launcher draws the lines between them from the levels.
//                   `note`, optional, is what the row is, beside it. The names
//                   are those of the paper's File structure panel.
//
// experimentNextStep
//                   array of lines. The message raised over the home screen the
//                   moment an experiment folder has been chosen.
//                   UNLIKE EVERY OTHER BLOCK HERE THESE LINES DO NOT WRAP - a
//                   JOptionPane splits on the newlines and lays out what it is
//                   given, so each entry is a line the reader sees at that
//                   length. Keep them short and hand-wrapped, which is the
//                   opposite of the rule for the Info panels below.
//
// links[].footer   true puts this link in the footer, at the right of every
//                   screen, rather than among the analysis apps, as label then
//                   blurb on one grey button. The Hub carries it:
//                   the apps are where an experiment's numbers go, the Hub is
//                   documentation for the whole pipeline, so it is reachable
//                   from anywhere, and Info screens do not each carry a
//                   button for it. Exactly one link should carry it; a footer
//                   link has no Info button, so it needs no `info`.
//
// agent             the footer's button for running FluoroMAP with an AI agent,
//                   beside the footer link, and the screen it opens. The
//                   launcher draws it only where the agent skill's guide is on
//                   disk (AgentGuide). `label` is the button's, `title` and
//                   `notes` (one line each) are the screen's, `message` is an
//                   array of lines the operator copies and gives to an agent as
//                   it is, `copy` is the copy button's label, and `copied` and
//                   `notCopied` are what it says after a press. In `message`
//                   {guide} becomes the guide's path and {fiji} the Fiji
//                   folder's, once each. The message says only what the person
//                   must say themselves: how to run FluoroMAP is the guide's,
//                   which updates with the program.
//
// links[].info      array of lines. What the Info segment of the link's card
//                   on the home screen shows, in place of opening it -
//                   PER-LINK, MIRRORING entry.detail, because a link is the
//                   home screen's version of a step. blurb stays short enough
//                   to sit under the label; this is where the longer account
//                   goes.
//
// group.info        array of lines. What the Info segment of the group's card on
//                   the home screen shows, before the operator opens it -
//                   what the group is for and what running it produces, as
//                   distinct from group.note, which is the one-line instruction
//                   shown on the group's OWN screen once you are already there.
//
// entry.measure     in a group with dataTypes: the id of the measure this entry
// entry.data        is a program for, and the id of the data type it reads.
//                   One entry per measure and type. Its `label` is the
//                   program's own name (its Info screen, its end-of-run window,
//                   a repeat's step list); the card shows the measure's. It
//                   carries no `section`: the measure's is drawn.
// entry.section     optional heading. Entries carrying the same section render
//                   in one frame under one heading, and the launcher only starts
//                   a new one when the value CHANGES - so entries sharing a
//                   section must sit together in this list. Splitting them
//                   produces the same heading twice rather than an error.
// entry.optional    true tags the step Optional, on its card and its Info
//                   screen. For a step that always applies and may be skipped
//                   (Quality check). Every step
//                   without it is required, and says nothing about it
//                   (no Required tag). The end-of-run
//                   window of the step before it offers two ways on: blue to
//                   this entry's `next`, white to this entry.
// entry.next       the id of what the program's end-of-run window offers as
//                   "Proceed to <its label>": another
//                   entry, which the launcher then runs; a group, whose screen
//                   it opens; or a link, whose app it opens. Absent, and the
//                   window offers only Accept and close. THIS IS THE ONE PLACE
//                   PIPELINE ORDER IS WRITTEN for that window - the programs
//                   name no step. Both groups' Setup entries name the one
//                   Setup, which flattens z stacks itself. `Check manifest.js`
//                   asserts every one names something.
// entry.straightOn  true: the program goes straight on to `next` when it ends,
//                   with no end-of-run window between them, and what that
//                   window would have said is shown on the next program's first
//                   window (Image processing straight into
//                   Segmentation). Only for a `next` that is a step whose first
//                   window shows it; started any other way, the program ends
//                   on its window as ever. `Check manifest.js` asserts it.
// entry.staged     TRACKED inside an unordered group: this entry shows a done
//                   or not-done mark while its neighbours show neither.
//
//                   EXACTLY ONE ENTRY USES IT - the CellProfiler export. That
//                   one has to happen before CellProfiler can read anything, so
//                   whether it has run is a fact about what you can do next.
//
//                   Every other measurement routine is deliberately untracked.
//                   They are independent and optional, so "has it run" is not
//                   progress - it is just whether you happened to want that
//                   number. A menu that recorded it would be reporting
//                   outstanding work where there is none, and it would make
//                   nine routines look like a checklist nobody finished.
//
//                   Ignored in an ordered group - everything there is tracked.
// entry.kind        absent (or "macro") runs entry.file through ImageJ.
//                   "external" runs entry.program instead - a separate
//                   application, not a macro. See the CellProfiler entry.
//
// entry.blurb       one line, shown under the label on the step's card and
//                   under the title of its Info screen. It says what the step
//                   does, and nothing about whether it is required: the line,
//                   the box and the Optional tag say that. No blurb or note ends
//                   in a period.
// entry.detail      array of lines, shown on the step's Info screen
//
//                   DO NOT HAND-WRAP THESE. Each line is a paragraph, drawn in
//                   the window's own proportional font and wrapped at the panel
//                   - so a line break here is a break the reader SEES, not a
//                   hint about width. Write one sentence or one paragraph per
//                   entry and let it wrap; use "" for a wider gap between
//                   paragraphs. The same goes for group.info, links[].info and
//                   experimentInfo.
//
//                   THREE MARKS AT THE START OF A LINE SHAPE IT:
//                     "## Heading"   a small heading in capitals over what follows
//                     "1. text"      a numbered stage, the number hanging
//                     "- text"       a bullet, hanging ("-text" too)
//                   and **text** anywhere is bold - for the name of a button
//                   the operator is told to press. Nothing else is markup: <, >
//                   and & print as themselves.
//
//                   Lines pre-wrapped to a fixed column - which some of these
//                   still are, from when the panel was monospaced and did not
//                   wrap - come out broken early and ragged. They are correct to
//                   rewrite as prose whenever one is being edited anyway.
//
//                   A PER-STEP TUTORIAL: give an entry `helpUrl` and its Info
//                   screen carries a button to it under the text. `helpLabel`
//                   and `helpBlurb` are the button's words and both belong here,
//                   not in the launcher. helpLabel defaults to "Watch the
//                   tutorial" because a button must have words on it; helpBlurb
//                   has NO default - leave it out and the button carries only
//                   the label, rather than a sentence the launcher made up about
//                   a video it has never seen. No entry has one yet.
// entry.writesStage the stage-counts key this entry records, or null. Order is
//                   in stageOrder below; RecordStageCount CLEARS every key after
//                   the one it writes, so re-running a stage invalidates what
//                   depended on it - which is what makes progress readable.
// entry.result      the file or folder this entry writes. Shown on the step's
//                   screen as "what this produces". It is ALSO what a tracked
//                   entry's mark is read from - but only a tracked one; on the
//                   untracked routines it is documentation and nothing else.
//                   Relative to the experiment's results root (the launcher's
//                   ResultsRoot: its _FluoroMAP Results). Led by "<condition>/",
//                   it is written in each condition and is there when any
//                   condition folder there holds the rest. A routine that keeps a
//                   record per structure or per channel names the part its record
//                   ends in as <structure name> or <channel> (StepSaves).
// entry.progressFile the file that says this stage has STARTED AND NOT FINISHED,
//                   relative to the experiment's results folder's "_FluoroMAP
//                   Documentation/", or absent. A tracked entry shows the in-progress
//                   mark while it exists. For a "* progress.txt" sidecar that is
//                   the whole rule: ConsolidateManifest deletes it as the stage
//                   finishes, so it outranks the done mark, and a re-run part way
//                   through reads as in progress. The folder must be the one
//                   DocFile() in the segmentation block files it under;
//                   Check manifest.js asserts both.
// entry.shared      true for a step every segmentation group carries and that
//                   belongs to no branch - Setup. It is tracked in every
//                   group whatever the experiment's branch (IsTracked), since
//                   its stage count describes the experiment, not a branch.
// entry.choices     [{ id, label, note }]: a step run by choosing one of
//                   several ways, drawn as one card per choice side by side
//                   in this order (ChoiceRow; Cellpose segmentation's models).
//                   NO CHOICE IS THE DEFAULT: every card has the same blue
//                   edge, none is tagged and none is on Enter. A card runs the
//                   step with its id in the ImageJ property FluoroMAP.choice
//                   (HandoffSet); the step run with no card pressed, as a
//                   resume after a crash, hands on "kept". Proceed to such a
//                   step opens its group's screen and runs nothing.
// group.installs    for a group whose choices install a program of their own
//                   (Cellpose's models). `helper` is the compiled helper that
//                   knows, by its file, class and property (HelperOf); `says`
//                   the words on a choice's card for each answer to its `runs`
//                   command, `unread` for none. `tools` are the buttons at the
//                   foot of the screen: `ask` is the Yes or No question first,
//                   `command` what the helper is told, and `says` a message for
//                   an answer that needs one, {} its second field.
// entry.hidden      true for a step on the line that is never drawn: there for
//                   a `next` and a `straightOn` to name, and run only through
//                   them (Cellpose's Segmentation, straight on from its model).
// entry.record      a measurement routine's name in the Measurement record:
//                   the first argument its macro gives WriteMeasurementEntry,
//                   and the name of its "<record> entry.txt". Repeat analysis
//                   finds the routine to run for each Routine.<n> line of a
//                   finished analysis's Measurement settings.txt by it; a name
//                   no entry carries is a routine the menu does not run.
//                   `Check manifest.js` holds each to its macro, and requires
//                   one on every entry whose macro writes an entry. One ending
//                   " - " is a lead: the macro writes a record per structure or
//                   per channel after it ("Puncta count - Channel2").
//
// repeat            the Repeat analysis bar, under the home screen's line:
//                   id, label, blurb and info as a link's, and
//                     start  the entry a repeat starts at; it then follows
//                            each entry's `next` while that names an entry,
//                            and asks before an `optional` one (the checkpoint)
//                     app    the link opened at the end when the start window
//                            ticks a saved Measurement processing result
//                   `Check manifest.js` asserts all of it.
//
// ---------------------------------------------------------------------------
// FIELDS FOR AN "external" ENTRY ONLY
//
// entry.program.name        what to call it in a message
// entry.program.candidates  absolute paths, searched IN ORDER; first hit wins.
//                           A miss names every path tried - "CellProfiler is not
//                           installed" is useless to someone who installed it
//                           somewhere else.
// entry.program.args        argv template. "{project}" resolves against the
//                           FluoroMAP root, "{experiment}" against the config's
//                           FilePath, "{results}" against its results root
//                           (the launcher's ResultsRoot: _FluoroMAP Results when
//                           the experiment holds one). Passed as a real argument
//                           vector, never joined into a command line - a path
//                           with a space in it is the normal case here, not the
//                           exception.
// entry.program.detach      true  = start it and return. For a program the
//                                   operator then WORKS IN: there is no exit code
//                                   worth waiting for and blocking this window
//                                   until they close it would be absurd.
//                           false/absent = wait for the exit code.
// entry.projectFile         repository-relative, substituted for {project}
//
//////////////////////////////////////////////////////////////////////////////

// THE TYPES OF DATA, WRITTEN ONCE: Measurement selection and External programs
// draw the same bar from this list (group.dataTypes), so a type's folders and
// words cannot differ between the two screens, and a type carried from one to
// the other is the same type. Each type reads its own folder of selections,
// which Segmentation writes: z kept with Save full z stacks, a time series for
// an image with frames (FRAP Series on the FRAP path), both together for an
// image with z and frames kept. Single slice is first, and the default.
var FLUOROMAP_DATA_TYPES = [
	{ id: "single", label: "Single slice",
	  folders: ["Individual Selections", "Individual Cells"],
	  none: "No single-slice selections in this experiment yet. Segmentation and Draw ROIs write them" },
	{ id: "z", label: "Z-stacks",
	  folders: ["3D Selections"],
	  none: "No z-stack selections in this experiment. Segmentation and Draw ROIs write them when Save full z stacks is on in Experiment settings" },
	{ id: "t", label: "T-series",
	  folders: ["Timecourse Selections", "FRAP Series"],
	  none: "No time series selections in this experiment. Segmentation and Draw ROIs write them for images with frames" },
	{ id: "zt", label: "Z-stacks + T-series",
	  folders: ["Timecourse 3D Selections"],
	  none: "No selections with both z and time in this experiment. Segmentation and Draw ROIs write them for images with z and frames when Save full z stacks is on" }
];

// SETUP'S INFO, one text: the three segmentations run the one Setup, so each
// one's Setup entry shows this. In the order of Setup's windows and steps.
var FLUOROMAP_SETUP_DETAIL = [
	"Run Setup first. Every later program uses what you set here. You can come back at any time: your answers are kept, and finished steps are not done " +
	"again unless something they depend on has changed or you choose to run them again.",
	"## Representative image",
	"The first time you open an experiment, press **Choose representative image** and choose one image from the experiment folder. Setup reads the file " +
	"type, the channels and the calibration from it.",
	"To use another one later, press **Choose different...** on the Representative image row of Experiment settings. Your settings are kept, unless the new " +
	"image has other channels or another file type.",
	"## Channels",
	"A table lists every channel. Choose which to include, and give each one a Channel type (Whole cell, Nucleus, Other or Brightfield) and a display " +
	"color.",
	"The Channel type of the channel you segment is recorded on every selection, so the measurement programs and the analysis apps know what they measured. " +
	"In Hand-drawn segmentation, Image processing asks what you are drawing around instead.",
	"Colors change only how images are shown, never what is measured. Choose Brightfield for a brightfield channel, or it will look nearly black.",
	"Channel identity and Experiment description are optional and in your own words, such as the stain or the protein. Both are written into the " +
	"Segmentation and Measurement records.",
	"Press **Continue to settings** to go on. Closing the window ends Setup without saving.",
	"## Experiment settings",
	"One window holds the rest of the settings. Press **Convert images to tiffs** when they are right, or **Back** to return to the channels.",
	"- **Pixel size**, **Z step** and **Frame interval** are read from the images, and you can change them. Setup needs a pixel size, and a z step for z " +
	"stacks, before it goes on",
	"- **Darkfield images** are pictures taken with no light, and are optional. Setup measures the camera's dark level from them, and flat-field correction " +
	"needs them. The experiment folder's Info on the home screen says how to take them",
	"- **Flat-field correction** evens out the lighting across the field",
	"- **Save full z stacks** keeps every plane of each selection, which the Z-stacks measurements need. For a time series it keeps every frame too, for " +
	"the Z-stacks + T-series measurements",
	"- **Merge time series** joins each sub-folder of a condition folder into one time series. Images that are already time series do not need it",
	"- **Channel alignment** and **Time drift** correct shifts between channels and between frames. Turn them on only if your images need it",
	"If you later change the pixel size or which channels are included, Setup converts the images again.",
	"## Image checks",
	"Next, choose which channels to scan for clipped pixels, and which acquisition settings should match the representative image. Every image is checked " +
	"as it is converted.",
	"## Z stacks",
	"Z stacks are flattened to 2D, because segmentation works on 2D images. On an example stack, choose a max or mean projection of the in-focus slices, a " +
	"max projection of every slice, one slice or several slices.",
	"Setup can find the in-focus slices itself, from a reference channel, or you can pick them on each stack, shown without its name. How far the in-focus " +
	"slices reach depends on whether the microscope is widefield or confocal, which is read from the file when it says.",
	"To measure intensity, use a mean projection or a single slice, not a max projection. For colocalization, consider a single slice, because signals at " +
	"different depths overlap in a projection and look colocalized.",
	"## Image exclusion",
	"After the conversion, Setup lists the images that are saturated, were acquired with other settings than the representative image, or have pixels " +
	"clipped at 0. An image is listed when more than 0.05% of a channel's pixels are at its brightest value, or at 0. Every image is kept unless you " +
	"exclude it, and the list is shown again each time you run Setup.",
	"Setup also warns you if the darkfield images are brighter than the images' backgrounds.",
	"## Time series",
	"With Merge time series on, each sub-folder of a condition folder (Experiment/Condition/Series 1/images) becomes one time series. Images beside the " +
	"sub-folders stay single images.",
	"The Frame order row says what orders the frames: the number at the end of each file name, the acquisition time stored in the file, or the file's " +
	"modified date. If two files have the same number or time, their series is not joined.",
	"A preview lists every series, with its files in order in the Log, before anything is joined.",
	"## Flat-field correction",
	"Each fluorescence channel's illumination is estimated from your own images and shown as a heat map with a recommendation. Tick the channels to " +
	"correct.",
	"## Channel alignment",
	"Some widefield microscopes shift the image a little each time they change filter cubes. This matters most for colocalization.",
	"- **Per-image** measures the shift in each image. Untick any channel you do not want moved, and choose from pictures how each one matches the " +
	"reference channel: maximum correlation when the same structures are bright in both, or minimum correlation when one fills the gaps in the other. Then " +
	"review the images whose shift is far from the rest",
	"- **Global** moves every image by the same shift, from bead images or shifts you already know",
	"Whole-pixel alignment changes no pixel value. Sub-pixel alignment is finer, but resampling changes pixel values and noise. Every image is cropped by " +
	"the largest shift.",
	"## Time drift",
	"Every frame of a time series is matched to its first frame, so each cell stays where it was. Frames Setup is unsure of are shown over frame 1 for you " +
	"to judge. Each series is cropped to remove the empty edge its drift leaves.",
	"## Prepared images",
	"Last, Setup writes the images Image processing opens: corrected, aligned and joined into time series, without the ones you excluded. Segmentation or " +
	"Draw ROIs clears them when it finishes. To segment again, run Setup again first, which only has to write them again."
];

var FLUOROMAP_MANIFEST = {

	schema: 1,
	title: "FluoroMAP",

	// Read from the PNG at run time by javax.swing.ImageIcon. NOT the base64 in
	// "3 Shiny apps/Shiny app code/logo_base64.txt" - that exists because a
	// shinylive bundle has to inline its assets, and a desktop window has a
	// filesystem. Repository-relative like every other path here, and it must be
	// on the staging script's ship list or the home screen loses its logo without
	// otherwise failing.
	logo: "3 Shiny apps/FluoroMAP cute logo.png",
	logoWidth: 200,

	tagline: [
		"A complete environment for fluorescence microscopy image analysis. Segment cells, nuclei, or any other region of interest, quantify observations " +
		"within these selections, then process results and analyze replicates"
	],

	experimentMap: {
		title: "Your folders must be set up like this",
		warning: "FluoroMAP will not work without this file structure",
		rows: [
			{ level: 0, kind: "folder", label: "Experiment", note: "The folder you select" },
			{ level: 1, kind: "folder", label: "Condition 1", note: "One folder for each condition" },
			{ level: 2, kind: "image", label: "Image 1", note: "That condition's images, directly inside its folder" },
			{ level: 2, kind: "image", label: "Image 2" },
			{ level: 2, kind: "image", label: "..." },
			{ level: 1, kind: "folder", label: "Condition 2" },
			{ level: 2, kind: "image", label: "Image 1" },
			{ level: 2, kind: "image", label: "Image 2" },
			{ level: 2, kind: "image", label: "..." },
			{ level: 1, kind: "folder", label: "..." }
		]
	},

	experimentInfo: [
		"## Set up your folders first",
		"1. Make one folder for the experiment. This is the folder you select, not one of the condition folders.",
		"2. Inside it, make one folder for each condition, even if there is only one. The folder's name becomes the condition's name in your results.",
		"3. Put each condition's images directly inside its folder.",
		"## What FluoroMAP does with anything else",
		"- Images loose in the experiment folder are ignored",
		"- Folders inside a condition folder are skipped, unless you tell Setup they hold time series",
		"- Every folder inside the experiment folder is analyzed as a condition, except the darkfield folder and _FluoroMAP Results",
		"## Representative image",
		"After you select this experiment folder, Setup asks for one representative image from it, " +
		"on its first window: press **Choose representative image**. Setup reads the file type and the " +
		"channels from that image.",
		"To change the image later, press **Choose different...** on the Representative image row of " +
		"Setup's Experiment settings. The experiment's settings are kept, unless the new image has other channels or another file type.",
		"## Darkfield images (optional)",
		"Most microscopes light the middle of the field more than its edges, so the same " +
		"cell measures dimmer near the edge. Flat-field correction removes that. At the " +
		"end, Setup estimates each channel's illumination from your own images with BaSiC " +
		"(Peng et al. 2017, as implemented in BaSiCPy), shows it to you as a heat map with " +
		"a recommendation, and corrects only the channels you tick, in the images it prepares for Image processing.",
		"It needs darkfield images, which are pictures taken with no light reaching the camera. " +
		"Close the shutter or turn off the light source, then take 5 to 10 images with the " +
		"same camera settings as your experiment: same exposure, binning, gain and image " +
		"size. Take them with the same channels as your images, or as a single channel when every " +
		"channel uses the same camera. It takes about a minute.",
		"Put them in a folder inside the experiment folder, then choose that folder on the " +
		"Experiment settings window of Setup: press **Select folder...** on the Darkfield " +
		"images row. FluoroMAP never analyzes that folder as a condition. Without a darkfield " +
		"folder, no flat-field correction is done.",
		"Setup reads the folder's images straight away to measure the camera's dark level, " +
		"which can take a minute. The Log shows how far it has got. The Flat-field correction " +
		"row then asks whether to correct the flat field with them: Yes or No. Either way, the " +
		"dark level is recorded on every selection. Separate images and one time series of " +
		"dark frames both work. If you change the images in the folder, choose it again with " +
		"**Change...**. **Clear** stops using darkfield images.",
		"Choosing an experiment keeps its darkfield folder only if Setup has already measured " +
		"that folder for this experiment. A darkfield folder copied in from another experiment " +
		"must be chosen again in Setup.",
		"## _FluoroMAP Results",
		"Everything FluoroMAP writes for an experiment goes into one folder inside the experiment " +
		"folder, named after it: an experiment folder called **Hela day 3** gets " +
		"**_FluoroMAP Results - Hela day 3**. It holds each condition's selections, under the condition's own name, " +
		"the Segmentation and Measurement records, every results CSV, and the documentation they are " +
		"built from. Your image folders are left as they were.",
		"To share an analysis, share the _FluoroMAP Results folder: its name says which experiment it came from. " +
		"It can be chosen here in place of an " +
		"experiment folder, under any name and from anywhere, and every measurement runs on it as it is. " +
		"Setup, Image processing and Segmentation need the experiment folder itself, which holds the original images.",
		"If you rename an experiment folder after analyzing it, rename its _FluoroMAP Results folder to match. " +
		"Until then, every FluoroMAP program stops and says the name to give it."
	],

	/* Raised over the home screen the instant an experiment folder is chosen. It
	 * exists because the experiment block is the one action on that screen which
	 * finishes without opening anything: the chooser closes and, apart from a
	 * folder name, nothing appears to have happened.
	 *
	 * IT NAMES NO BRANCH. Only Image processing records one, on its manifest,
	 * so at this moment nothing has picked Automated or Manual. Both branches'
	 * Setup entries run the one Setup, which is what makes one sentence cover
	 * both.
	 *
	 * It says what is next. It is not a gate - see the launcher header.
	 *
	 * The last line is for an experiment chosen again after it was segmented.
	 * Choosing replaces the config, and the measurement programs need nothing
	 * from it but the folder, so Setup is not a step there.
	 */
	experimentNextStep: [
		"Experiment set.",
		"",
		"Next, choose a segmentation option and run its Setup step.",
		"Setup asks for one representative image first.",
		"If you have darkfield images, choose their folder in Setup's Experiment settings.",
		"If this experiment already has selections, you can go straight to measurement."
	],

	// The analysis apps. These open a web browser rather than running anything.
	// An `app` link is one of the two analysis apps, which run from this machine:
	// the launcher serves them locally (App server.js) and opens the browser at
	// them. Its value is the app's folder in the bundle and its URL path, set by
	// APP_SUBDIRS in "3 Shiny apps/Exporting/build.R"; the two apps link to each
	// other by the same paths. A `url` link is a web page, and the Hub is the only
	// thing in this manifest that reaches outside the machine.
	links: [
		{
			id: "link-single",
			label: "Measurement processing",
			app: "measurement-processing",
			blurb: "Merge, check and plot one replicate's results",
			info: [
				"Opens in your browser and runs on this computer. Your data are not sent anywhere.",
				"Load the CSV results files your measurements saved, for one replicate at a time. CellProfiler results work too. Several files from the same selections " +
				"are merged, so each selection has all its measurements in one row.",
				"Then rename, group or leave out conditions, add an outlier test or math if you want them, and plot each measurement.",
				"The download holds the plot, a summary, the settings and the Replicate Data file that Multi-replicate analysis reads. **Save to experiment folder** " +
				"saves the same files in _FluoroMAP Results.",
				"To combine replicates, run this on each one first, then open Multi-replicate analysis."
			]
		},
		{
			id: "link-pooled",
			label: "Multi-replicate analysis",
			app: "multi-replicate",
			blurb: "Combine replicates, run statistical tests and build final plots",
			info: [
				"Opens in your browser and runs on this computer. Your data are not sent anywhere.",
				"Load the Replicate Data file from each replicate's Measurement processing download. It does not read the measurement CSV files themselves, so run " +
				"Measurement processing on each replicate first.",
				"Statistics are run on the replicate means, not on every selection, so the number of selections does not inflate the significance.",
				"The download holds the plot, a summary, the replicate means, the test results and the settings.",
				"If a replicate was exported without an outlier test, you can run one here. No replicate is tested twice."
			]
		},
		{
			id: "link-hub",
			footer: true,
			label: "FluoroMAP Hub",
			url: "https://jirvin-phd.github.io/FluoroMAP-Hub/",
			blurb: "Tutorials, FAQs and downloads"
		}
	],

	// The footer's button beside the Hub, and its screen. See the field
	// reference at the top.
	agent: {
		id: "agent",
		label: "Use with an AI agent",
		title: "Use FluoroMAP with an AI agent",
		notes: [
			"Paste this message into an AI agent that can open files and run programs on this computer, such as Claude Code, OpenAI Codex, or Gemini CLI. A chat website cannot do this. You may edit the prompt as needed as long as file paths for the skills document and Fiji remain intact",
			"The agent may send your images, file names and results to the company that runs it. Do not use with sensitive data unless your institution has approved that agent for it"
		],
		message: [
			"Please help me analyze my microscopy images with FluoroMAP, a plugin installed in Fiji on this computer.",
			"",
			"FluoroMAP guide for AI agents:",
			"{guide}",
			"",
			"My Fiji folder:",
			"{fiji}",
			"",
			"Read the guide first and follow it. Use it and its scripts from that folder, without copying or changing them. If you can't open that folder or run programs on this computer, stop and tell me.",
			"",
			"Before you run anything, ask me:",
			"- where my images are",
			"- what each channel shows",
			"- what I want to measure",
			"- which condition is the control",
			"",
			"Show me the cell outlines and wait for my approval before you measure anything."
		],
		copy: "Copy message",
		copied: "Copied",
		notCopied: "It could not be copied. Select the message and copy it yourself"
	},

	/* REPEAT ANALYSIS: a finished analysis run again on
	 * the experiment open in the menu, with its settings - for replicates.
	 * Drawn as a bar under the home screen's line; Repeat analysis.js runs it.
	 * The chain is the Thresholded branch's, from `start` along each `next`, and
	 * the Hand-drawn segmentation's, from its first entry, for an analysis drawn
	 * by hand (Repeat analysis.js, BranchStartId); the routines are the entries whose `record` the finished analysis lists.
	 */
	repeat: {
		id: "repeat-analysis",
		label: "Repeat analysis",
		blurb: "Run a finished analysis again on this experiment, all of it or one part, or load its settings",
		start: "auto-setup",
		app: "link-single",
		info: [
			"Choose a folder that holds a finished analysis: its experiment folder, its _FluoroMAP Results folder, " +
			"or any folder above it that holds no other analysis. FluoroMAP finds the settings that analysis kept, " +
			"and runs Setup, Image processing, Segmentation or Draw ROIs, and each measurement it ran on the experiment open here, " +
			"with the same settings.",
			"It is meant for replicates: the same microscope, stain and acquisition settings. Settings from one kind " +
			"of image are not expected to work on another kind.",
			"A time series is measured at the frame interval the new images record. The first analysis's interval is used only where they record none.",
			"It repeats every kind of segmentation. Where the first analysis drew its outlines in Draw ROIs, or cut " +
			"touching objects by hand in Segmentation, the repeat stops there for you to draw or cut on the new images, " +
			"and runs every step before and after it as usual.",
			"## Before it starts",
			"A window shows the analysis in two parts, its segmentation steps and its measurements, each with a button that runs " +
			"that part alone. What needs you is in amber. A choice that cannot be used here is grey, with the reason under it.",
			"- **Run start to finish** runs each program in turn, with no settings windows. A program asks only the " +
			"questions the first analysis has no saved answer for.",
			"- **Run segmentation only** runs the same steps and stops before the measurements. Use it to look over the " +
			"selections first, or to measure something else. Any measurement program you open afterward starts on the first " +
			"analysis's settings, and Run measurements only runs them all.",
			"- **Run measurements only** measures the selections this experiment already has, exactly as the first analysis " +
			"measured its own. Use it when this experiment is already segmented, whichever settings or program made its selections. " +
			"Nothing before the measurements runs or changes.",
			"- **Apply settings only** puts the settings in place, with the first analysis's dark reference and flat " +
			"field, and runs nothing. Each program then opens on those settings, free to change.",
			"If this experiment already has results, Run start to finish and Run segmentation only ask once. **Keep and exit** leaves " +
			"them as they are. **Overwrite and continue** replaces them, and no program asks again. Run segmentation only replaces " +
			"the selections but not the measurements made on them, so measure again after it.",
			"Run measurements only asks first when these measurements already have results here, when this experiment's " +
			"channels are not the first analysis's, or when one of the measurements cannot run on its selections. " +
			"Channels are matched by number, so Channel 2 is measured the way Channel 2 was.",
			"## While it runs",
			"A small window lists the steps and marks each one as it finishes. It sits at the top of the screen, beside " +
			"each program's own step list, or at the bottom right when there is no room there.",
			"Setup asks you to pick in-focus slices only if the first analysis picked them by hand. The Image exclusion " +
			"review and the alignment outlier review appear only if the new images need them.",
			"After Segmentation or Draw ROIs you choose whether to run the quality check.",
			"Draw ROIs, or Segmentation's paint screen, opens for you only if the first analysis drew or cut by hand. If " +
			"you close it part way, press Repeat analysis again to go on from the image you stopped at.",
			"Hand edits from the first analysis, on the paint screen and in the quality check, are not repeated.",
			"A measurement the first analysis ran more than once, such as Puncta count on two channels, or Intensity on whole " +
			"selections and again in a mask, is repeated each time, with that run's own settings. A run that saves a mask " +
			"comes before the runs that measure in it.",
			"If a measurement stops, for example because the new images lack its channel, **Go on without it** leaves it out " +
			"and runs the rest. **Stop here** keeps the finished steps for later.",
			"If ImageJ closes part way, press **Repeat analysis** again, or accept the offer when the menu next opens. " +
			"The repeat goes on from the step it stopped at.",
			"## When it ends",
			"At the end, a record shows what each step reported, anything left out, and the number of selections in each condition, next " +
			"to the first analysis's. It is saved in the _FluoroMAP Documentation folder, under Records.",
			"If the first analysis saved results in Measurement processing, Measurement processing opens at the end, " +
			"and the record lists each saved result. For now, open each one there and run it again yourself."
		]
	},

	// The ordered stage chain, as RecordStageCount knows it. The launcher reads
	// these keys out of
	// <experiment>/_FluoroMAP Results - <experiment>/_FluoroMAP Documentation/FluoroMAP stage counts.txt
	stageOrder: [
		"PreparedOutputs",
		"ProcessedOutputs",
		"CellsSaved",
		"CellsKept"
	],

	groups: [

	// =====================================================================
	// CELLPOSE SEGMENTATION: another way to segment.
	// Setup as for the others; then one press of a model runs Image processing
	// in its Cellpose mode and Segmentation straight on, nothing asked; Quality
	// check optional. Segmentation is a step of the line that is never drawn
	// (hidden): the model's press runs through it.
	{
		id: "roi-cellpose",
		label: "Cellpose segmentation",
		homeLabel: "Cellpose",
		homeBlurb: "Deep learning model",
		branch: "Cellpose",
		ordered: true,
		note: "Cellpose, a deep-learning model trained on many kinds of cells and nuclei, outlines your objects. Use it for crowded cells, or cells with no nucleus channel. For cells with fine processes, Thresholded segmentation with Cellpose borders keeps more of each cell. Run Setup, then choose a model",
		info: [
			"Cellpose outlines cells and nuclei with a deep-learning model trained on many kinds of images (Stringer et al. 2021, Pachitariu et al. 2025). It works " +
			"on the images Setup prepared, corrected and aligned.",
			"Choose one of two models. Either one outlines every image and saves the selections in the background, and you can look them over in Quality check.",
			"- **Cellpose-SAM** is newer and more accurate, but slower",
			"- **cyto3** is older and faster, and the most widely used",
			"## Installing",
			"The first run of each model downloads it once into your user folder, about 1.5 GB for Cellpose-SAM and 0.4 GB for cyto3. On Windows and Linux with a " +
			"graphics card it can use, the first one also downloads its GPU version, 2 to 3.5 GB more. No administrator rights are needed, and later runs need no " +
			"internet.",
			"It has been tested on Windows with AMD graphics cards, on Macs with Apple silicon and on Linux with an NVIDIA card. NVIDIA cards on Windows should work but have not been tested. It " +
			"cannot be installed on a Mac with an Intel processor.",
			"**Clear Cellpose installations** deletes both models from this computer, for when an installation does not work. Each downloads again on its next run.",
			"## GPU or CPU",
			"Cellpose runs on GPU when this computer has a graphics card it can use, and on CPU otherwise. Each model tests GPU against CPU once, on its first run, " +
			"and keeps to the faster. Its button says which.",
			"**Reset CPU vs GPU decision** makes each model test GPU against CPU again, for when this computer has a new graphics card."
		],
		// What each model runs on, on its card, and the two buttons at the foot
		// of the screen. The words for what Cellpose.groovy
		// answers to `runs`, `clear` and `forget`
		installs: {
			helper: { file: "Cellpose.groovy", cls: "FluoroMapCellpose", prop: "cellpose" },
			says: {
				gpu: "Runs on GPU",
				cpu: "Runs on CPU",
				undecided: "Installed, GPU or CPU undecided",
				none: "Not installed"
			},
			unread: "Status not available",
			tools: [
				{
					id: "cellpose-clear",
					label: "Clear Cellpose installations",
					command: "clear",
					ask: [
						"Are you sure?\n",
						"This deletes both Cellpose models from this computer.",
						"Each downloads again on its next run.\n",
						"Images and results are not touched."
					],
					says: {
						INUSE: ["Cellpose is still in use, so nothing was deleted.\n", "Close all Fiji windows, restart Fiji and try again."],
						LEFT: ["Cellpose was cleared, but {} files could not be deleted.\n", "Restart Fiji and clear again to remove them."]
					}
				},
				{
					id: "cellpose-reset",
					label: "Reset CPU vs GPU decision",
					command: "forget",
					ask: [
						"Are you sure?\n",
						"Each Cellpose model tests GPU against CPU again on its next run."
					],
					says: {
						CPU: ["Cellpose stays on CPU: {}."]
					}
				}
			]
		},
		entries: [

		{
			id: "cp-setup",
			label: "Setup",
			file: "1 ROI selection/1 Setup.ijm",
			next: "cp-run",
			blurb: "Describe your channels, then convert, check and correct your images",
			detail: FLUOROMAP_SETUP_DETAIL,
			writesStage: "PreparedOutputs",
			progressFile: "Staging/Prepared images progress.txt",
			shared: true
		},

		{
			id: "cp-run",
			label: "Cellpose model",
			file: "1 ROI selection/Automated ROI selection/2 Image processing automatic.ijm",
			next: "cp-separation",
			straightOn: true,
			blurb: "Choose one. Cellpose outlines every image and saves the selections",
			// The model cards, side by side, in this order; none is recommended,
			// so both are blue and neither is on Enter. A
			// press runs this step with its id handed to Image processing
			choices: [
				{ id: "sam", label: "Cellpose-SAM", note: "Newest and most accurate. Slower. Its first run downloads at least 1.5 GB" },
				{ id: "cyto3", label: "cyto3", note: "Older and faster, and the most widely used. Its first run downloads at least 0.4 GB" }
			],
			detail: [
				"Press a model to start. Choose the channel to segment, the segmentation options and the smallest object to keep, and the nuclei channel if Nuclei " +
				"assisted segmentation is On.",
				"Image processing then outlines every image and Segmentation saves every selection, in the background, with one window showing how far it has got.",
				"## The models",
				"**Cellpose-SAM** (Pachitariu, Rariden and Stringer 2025) is the newest model and the most accurate on most image sets, but several times slower than " +
				"cyto3. It was trained on objects up to about 120 pixels across, so FluoroMAP first measures your objects on up to 10 of your images. If they are over " +
				"90 pixels across, every image is scaled so they are about 60 pixels across, and the Segmentation record says so.",
				"**cyto3** (Stringer and Pachitariu 2025) is an older, faster general model, and the most widely used. It needs the typical object size, so its own " +
				"size model measures up to 10 of your images. Their median is used for every image and recorded.",
				"## The options",
				"- **Cells at the image edge** sets which objects at the edge are kept",
				"- **Nuclei assisted segmentation** also gives Cellpose a nuclei channel, which helps it separate touching cells. Turn it on if some images come back " +
				"with almost no cells. A cell touching the edge can then be kept when its nucleus is whole and clear of the edge. It roughly doubles the processing " +
				"time",
				"- **No-nucleus handling** removes objects with no nucleus, or keeps them",
				"- **The smallest object** is set by clicking a white circle or typing a size. Anything smaller is removed at the end",
				"## The first run",
				"The first run of each model installs it before any image is outlined: Python, Cellpose and the model, in the versions FluoroMAP was tested with. That " +
				"is about 1.5 GB for Cellpose-SAM and 0.4 GB for cyto3, and 2 to 3.5 GB more, once, for the GPU version on Windows or Linux with a graphics card it can " +
				"use. Without internet it stops and says so.",
				"The model, its version and every setting are written into the Segmentation record."
			],
			writesStage: "CellsSaved",
			progressFile: "Staging/Image processing progress.txt"
		},

		{
			id: "cp-separation",
			label: "Segmentation",
			file: "1 ROI selection/Automated ROI selection/3 Cell separation.ijm",
			next: "cp-qc",
			hidden: true,
			blurb: "Save every selection Cellpose outlined",
			detail: [
				"Runs straight after Cellpose, asks nothing, and saves every selection Cellpose outlined, one file per selection, for the measurement programs.",
				"Every selection records that Cellpose outlined it, and what it was drawn around, which is the Channel type you gave that channel in Setup."
			],
			writesStage: "CellsSaved",
			progressFile: "Staging/Cell separation progress.txt"
		},

		{
			id: "cp-qc",
			label: "Quality check",
			file: "1 ROI selection/Automated ROI selection/3.5 Optional quality check.ijm",
			next: "measurement",
			optional: true,
			blurb: "Look over your selections, and click any to remove or separate. Blinded",
			detail: [
				"Shows every saved selection on pages, blinded: no file or condition is named. Every selection on a page is at the same scale, with a scale bar.",
				"## Marking selections",
				"- Click a selection once to leave it out of your analysis (red)",
				"- Click it twice if it is two objects that were not separated (yellow)",
				"- A third click clears the mark",
				"## The pages",
				"The first window asks which order to show them in: smallest to largest, largest to smallest, or random. On the first pages, set the page size, the " +
				"scale bar and the colors, then press **Accept settings and draw all pages**. After that, pages turn instantly. **Previous page** goes back one.",
				"## After the last page",
				"Each yellow selection opens with Segmentation's paintbrush. Paint between the objects to separate them, and each piece is saved as a new selection. If " +
				"you paint nothing, the selection stays as it is.",
				"Selections you left out, and the originals of the ones you separated, are moved to a folder within Individual Selections.",
				"If Segmentation is run again, this check starts over on the new set. Time series are not checked."
			],
			writesStage: "CellsKept",
			progressFile: "Staging/Quality check progress.txt"
		}

		]
	},

	// =====================================================================
	{
		id: "roi-automated",
		label: "Thresholded segmentation",
		homeLabel: "Thresholding",
		homeBlurb: "Find objects by brightness",
		branch: "Automated",
		ordered: true,
		note: "Finds objects by their brightness on one channel, which can show whole cells, nuclei or anything else, and separates touching ones automatically or by hand. Run programs in order",
		info: [
			"Works best with a marker that fills the whole cell, such as a cytosolic dye, or with a nuclear stain to outline nuclei.",
			"Setup prepares your images. Image processing then asks which channel to threshold, and you fit the threshold to your images with Smart settings or the " +
			"thresholding preview.",
			"## Touching objects",
			"- **By nuclei** gives each nucleus its own cell. It needs a nuclear stain",
			"- **Cellpose borders** separates cells where Cellpose draws their borders, and keeps everything the threshold found",
			"- **By hand** has you paint between touching objects",
			"When the channel shows nuclei, touching ones are separated as they are found.",
			"## Stains",
			"In our experience the CellTracker dyes are the easiest cytosolic stains to use and are well tolerated: CellTracker Green CMFDA for live or fixed " +
			"cells, and CellTracker Blue CMF2HC for live cells.",
			"A membrane dye such as CellMask works only if it also fills the cell. If the inside is as dark as the background, Fill holes leaves it empty.",
			"## Z stacks, time series and alignment",
			"Setup flattens z stacks to 2D for segmentation. With Save full z stacks on, each selection's whole stack is saved too, for the 3D measurements.",
			"Setup can also join several acquisitions of one field into a time series, such as a baseline and a treatment, and align the channels, which widefield " +
			"microscopes with a filter turret may need."
		],
		entries: [

		{
			id: "auto-setup",
			label: "Setup",
			file: "1 ROI selection/1 Setup.ijm",
			next: "auto-processing",
			blurb: "Describe your channels, then convert, check and correct your images",
			detail: FLUOROMAP_SETUP_DETAIL,
			writesStage: "PreparedOutputs",
			progressFile: "Staging/Prepared images progress.txt",
			shared: true
		},


		{
			id: "auto-processing",
			label: "Image processing",
			file: "1 ROI selection/Automated ROI selection/2 Image processing automatic.ijm",
			next: "auto-separation",
			straightOn: true,
			blurb: "Choose a channel, fit the threshold to your images, and choose how touching objects are separated",
			detail: [
				"## Before it starts",
				"Choose the channel to threshold. The outlines are drawn around what it shows, which is its Channel type from Setup. With only one channel to choose " +
				"from, this question is skipped.",
				"Image processing works on the images Setup prepared, which are corrected, aligned and without the ones you excluded. If you change anything in Setup, " +
				"run it to the end before you start Image processing.",
				"When the channel shows nuclei, FluoroMAP's nucleus finder does the thresholding, with a preview and settings of its own, and separates touching nuclei " +
				"as it finds them.",
				"## Thresholding",
				"Press **Smart settings** (the default) to choose from pictures, or **Thresholding settings** to set each value yourself on the thresholding preview.",
				"## Smart settings",
				"First, click the white circle that matches your smallest object's area, or type a size and press **Update circle**. Then press **Use this size**.",
				"Each round shows your image several times, side by side, each with a different outline from a different combination of settings. They run from least " +
				"to most of the image outlined, with the number of objects under each. The first is the outline you already have, labeled Current settings.",
				"Click the outline closest to right. One click marks it Refine, a second Refine upwards (outline more), a third Refine downwards (outline less), and a " +
				"fourth Refine again. Then press one of these:",
				"- **Refine current image** searches around it on the same image",
				"- **Refine new image** tries it on the next image",
				"- **View many images** shows it on ten other images. Click one there to refine on that image, accept the outlines if they all look right, or press Close window to go back",
				"- **Accept outlines, exit smart settings** saves it and shows it in the thresholding preview",
				"Later rounds show only outlines that cover about as much of the image as your pick, or more or less of it after Refine upwards or Refine downwards. If " +
				"you pick outlines with the same number of objects twice in a row on an image, later rounds on that image show only that number.",
				"If none of the outlines suit, mark Current settings Refine. The next round searches further out and leaves out the ones you passed over. If a round " +
				"finds too few outlines worth showing, it widens the search by itself, and the Log says why.",
				"**Hide object mask** takes the outlines off to show the signal under them. **Brighter**, **Darker** and **Reset** change only the picture, never the " +
				"outlines, and **Outline color** is there for channels the outlines are hard to see on. You can also change global intensity, smoothing and minimum " +
				"object size, from the next round on.",
				"You can work in another program while a round renders. Its window comes to the front when it is ready. If ImageJ closes part way through, the next run " +
				"offers to go on from the same round.",
				"## Thresholding preview",
				"Change a value and press **Re-render overlay** to see it, or **Assess different image** to try it on another image. **Smart settings** is there too.",
				"**Accept settings and continue** goes on to the segmentation method. **Save and exit** saves the settings and stops with nothing processed, and the " +
				"next run starts at thresholding again. Closing the window stops Image processing.",
				"**Debug: Walk through thresholding steps** shows what each step does. The next render stops after every step and shows its picture beside the channel. " +
				"Press **Next step** or **Previous step** to move through them, or **Skip to the outline** to see the result.",
				"## Segmentation method",
				"- **By nuclei** gives one object per nucleus. It is the default when there is a nucleus channel",
				"- **Cellpose borders** also runs Cellpose on every image, and divides the mask where Cellpose draws the cells' borders. Everything the threshold found " +
				"is kept. It takes longer than the other methods, especially when run on CPU, and its first run downloads the model",
				"- **By hand** leaves touching objects whole, for you to separate in Segmentation",
				"**Cells at the image edge** sets which objects at the edge By nuclei and Cellpose borders keep.",
				"**One nucleus per cell** removes objects with no nucleus, and, with By nuclei, objects with more than one. Keep objects keeps them all. By nuclei " +
				"gives each nucleus its own piece, so a cell that truly has two nuclei is saved as two cells.",
				"In an image whose nuclei are too dim to find, the cells are removed too. Diagnostics/Splitting per image.csv lists how many each image lost.",
				"## The run",
				"Image processing then thresholds every image with nothing more to answer, and saves a mask of each for Segmentation. The thresholding is made for " +
				"cells and nuclei, not for objects smaller than about 10 square microns, such as bacteria.",
				"Segmentation starts as soon as it finishes. After By nuclei or Cellpose borders it runs with no window, and its end window says what both programs " +
				"did.",
				"If a run stops part way, the next one goes on with the channel and settings it started with.",
				"## Running it again",
				"Segmentation clears the images Setup prepared when it finishes. To run Image processing again after that, run Setup first, which prepares them again."
			],
			writesStage: "ProcessedOutputs",
			progressFile: "Staging/Image processing progress.txt"
		},

		{
			id: "auto-separation",
			label: "Segmentation",
			file: "1 ROI selection/Automated ROI selection/3 Cell separation.ijm",
			next: "auto-qc",
			blurb: "Saves every selection to be measured. After By hand, you first paint between touching objects. Blinded",
			detail: [
				"Starts by itself as soon as Image processing finishes.",
				"## After an automatic method",
				"Every object is saved as Image processing separated it, with no images shown and nothing to answer. The end window says what both programs did. Look " +
				"over the result in Quality check.",
				"## After By hand",
				"Choose **Separate automatically** to save every object whole, with no images shown, or **Separate by hand** to cut each image yourself. All included " +
				"channels are shown together, each in its own color, with each thresholded outline in yellow.",
				"- Paint a line between touching objects to separate them. Paint appears only inside the outlines, and everything painted is cut",
				"- Paint over debris, or objects half off the image, until each piece is smaller than the white circle, and it is not saved",
				"- Ctrl+Z (Cmd+Z on a Mac) takes back the last stroke",
				"- Hold Alt (Option on a Mac) while painting for a much wider brush, to clear an area",
				"- The brightness and paint color buttons change only what you see, not what is saved. Both carry over to the next image",
				"**Save outlines** keeps the cuts and opens the next image. **Save no outlines** skips the image, and nothing is saved from it. After the last image, " +
				"every image's selections are saved together, and nothing more is needed from you.",
				"If you stop part way, the images already cut are kept. Start it again and choose **Resume**.",
				"## What is saved",
				"The selections are in Individual Selections, by condition, in _FluoroMAP Results. Each one records what it was drawn around, which is the thresholding " +
				"channel's Channel type.",
				"Each selection also records its image's background in each channel: the most common dim pixel value outside the selections. Nothing is subtracted " +
				"here. Each measurement asks whether to subtract it.",
				"In 2D still images, a cell photographed in two overlapping images is kept once. The copy is moved to a Repeated cells folder within Individual " +
				"Selections.",
				"The working images in each condition's Temp folder are deleted when it finishes.",
				"## Running it again",
				"An experiment holds one set of selections. To separate again, run Setup and Image processing first. The new set replaces the old one, along with what " +
				"Quality check rejected from it, and replaces a set drawn in Hand-drawn segmentation.",
				"If a run stopped after every image was done, for example because a file it writes was open in another program, run it again and choose **Finish the " +
				"interrupted run**. It writes the records and clears Temp without changing any selection."
			],
			writesStage: "CellsSaved",
			progressFile: "Staging/Cell separation progress.txt"
		},

		{
			id: "auto-qc",
			label: "Quality check",
			file: "1 ROI selection/Automated ROI selection/3.5 Optional quality check.ijm",
			next: "measurement",
			optional: true,
			blurb: "Look over your selections, and click any to remove or separate. Blinded",
			detail: [
				"Shows every saved selection on pages, blinded: no file or condition is named. Every selection on a page is at the same scale, with a scale bar.",
				"## Marking selections",
				"- Click a selection once to leave it out of your analysis (red)",
				"- Click it twice if it is two objects that were not separated (yellow)",
				"- A third click clears the mark",
				"## The pages",
				"The first window asks which order to show them in: smallest to largest, largest to smallest, or random. On the first pages, set the page size, the " +
				"scale bar and the colors, then press **Accept settings and draw all pages**. After that, pages turn instantly. **Previous page** goes back one.",
				"## After the last page",
				"Each yellow selection opens with Segmentation's paintbrush. Paint between the objects to separate them, and each piece is saved as a new selection. If " +
				"you paint nothing, the selection stays as it is.",
				"Selections you left out, and the originals of the ones you separated, are moved to a folder within Individual Selections.",
				"If Segmentation is run again, this check starts over on the new set. Time series are not checked."
			],
			writesStage: "CellsKept",
			progressFile: "Staging/Quality check progress.txt"
		}

		]
	},

	// =====================================================================
	{
		id: "roi-manual",
		label: "Hand-drawn segmentation",
		homeLabel: "Hand-drawn",
		homeBlurb: "Draw outlines yourself",
		branch: "Manual",
		ordered: true,
		note: "Draw outlines of any shape on your images. Run programs in order",
		info: [
			"Best for immunohistochemistry, tissue, or any experiment without a suitable whole-cell marker.",
			"Setup prepares your images. Image processing then makes the pictures you draw on, and Draw ROIs saves each outline as a selection.",
			"## Z stacks, time series and alignment",
			"Setup flattens z stacks to 2D for segmentation. With Save full z stacks on, each selection's whole stack is saved too, for the 3D measurements.",
			"Setup can also join several acquisitions of one field into a time series, such as a baseline and a treatment, and align the channels, which widefield " +
			"microscopes with a filter turret may need.",
			"## FRAP and FDAP",
			"FRAP and FDAP experiments are set up here, at the start of Image processing. When you choose a region shape there, the excited region is found from " +
			"the data, not drawn. The series keep all their frames, and are saved in FRAP Series instead of Individual Selections.",
			"Z stacks are not flattened for these experiments. A FRAP series must already be one plane per channel per frame, and Image processing stops at one " +
			"that is not."
		],
		entries: [

		{
			id: "man-setup",
			label: "Setup",
			file: "1 ROI selection/1 Setup.ijm",
			next: "man-processing",
			blurb: "Describe your channels, then convert, check and correct your images",
			detail: FLUOROMAP_SETUP_DETAIL,
			writesStage: "PreparedOutputs",
			progressFile: "Staging/Prepared images progress.txt",
			shared: true
		},


		{
			id: "man-processing",
			label: "Image processing",
			file: "1 ROI selection/Manual ROI selection/2 Image processing.ijm",
			next: "man-roi",
			blurb: "Make the pictures you draw on",
			detail: [
				"Works on the images Setup prepared, which are corrected, aligned and joined into time series, and shows each channel in the color you chose there.",
				"First, choose what your outlines will be drawn around (Whole cell, Nucleus or Other), or that the images are FRAP or FDAP series. This is recorded on " +
				"every selection, so the measurement programs and the analysis apps know what they measured.",
				"Next, set how bright the pictures are, on a preview of one of your images, so you can see what you will outline. This changes only how they are shown, " +
				"not the pixel values.",
				"Each image's channels are then merged into one picture for Draw ROIs, with nothing more to answer.",
				"## FRAP and FDAP series",
				"Choose the region shape, the excited channel and whether to subtract extracellular background. Then check the detection and its thresholds on one of " +
				"your series until you are satisfied. If a run stops part way, the next one keeps these answers and does not ask again.",
				"## Running it again",
				"Draw ROIs clears the images Setup prepared when it finishes. To run Image processing again after that, run Setup first, which prepares them again."
			],
			writesStage: "ProcessedOutputs",
			progressFile: "Staging/Image processing progress.txt"
		},

		{
			id: "man-roi",
			label: "Draw ROIs",
			file: "1 ROI selection/Manual ROI selection/3 ROI selection.ijm",
			next: "man-qc",
			blurb: "Draw your outlines and save them as selections to measure. Blinded",
			detail: [
				"Images are shown in random order, without their names.",
				"## Drawing",
				"- Choose the ROI tool to draw with at the start. The toolbar can change it on any image",
				"- Draw an outline, then press b to add it. Add as many as you need. Pressing b twice on the same outline saves it once",
				"- The brightness buttons change only what you see, not what is saved, and carry over to the next image. Reset returns to the standard brightness",
				"**Save selections** keeps what you added and opens the next image. **Save no selections** skips the image, and nothing is saved from it.",
				"After the last image, every image's selections are saved together, and nothing more is needed from you. A FRAP series is saved as soon as you confirm " +
				"it.",
				"If you stop part way, the images already drawn are kept. Start it again and choose **Resume**.",
				"## What is saved",
				"The selections are in Individual Selections, by condition, in _FluoroMAP Results.",
				"Each selection records its image's background in each channel: the most common dim pixel value outside the selections. Nothing is subtracted here. " +
				"Each measurement asks whether to subtract it.",
				"The working images in each condition's Temp folder are deleted when it finishes.",
				"## Running it again",
				"An experiment holds one set of selections. To draw again, run Setup and Image processing first. The new set replaces the old one, including one made " +
				"in Thresholded or Cellpose segmentation.",
				"If a run stopped after every image was done, for example because a file it writes was open in another program, run it again and choose **Finish the " +
				"interrupted run**. It writes the records, checks the saved selections and clears Temp."
			],
			writesStage: "CellsSaved",
			progressFile: "Staging/ROI selection progress.txt"
		},

		{
			id: "man-qc",
			label: "Quality check",
			file: "1 ROI selection/Automated ROI selection/3.5 Optional quality check.ijm",
			next: "measurement",
			optional: true,
			blurb: "Look over your selections, and click any to remove or separate. Blinded",
			detail: [
				"Shows every saved selection on pages, blinded: no file or condition is named. Every selection on a page is at the same scale, with a scale bar.",
				"## Marking selections",
				"- Click a selection once to leave it out of your analysis (red)",
				"- Click it twice if it is two objects that were not separated (yellow)",
				"- A third click clears the mark",
				"## The pages",
				"The first window asks which order to show them in: smallest to largest, largest to smallest, or random. On the first pages, set the page size, the " +
				"scale bar and the colors, then press **Accept settings and draw all pages**. After that, pages turn instantly. **Previous page** goes back one.",
				"## After the last page",
				"Each yellow selection opens with a paintbrush. Paint between the objects to separate them, and each piece is saved as a new selection. If you paint " +
				"nothing, the selection stays as it is.",
				"A piece smaller than the white circle at the top left, 5% of the selection, is not saved.",
				"Selections you left out, and the originals of the ones you separated, are moved to a folder within Individual Selections.",
				"If Draw ROIs is run again, this check starts over on the new set. Time series and FRAP or FDAP series are not checked."
			],
			writesStage: "CellsKept",
			progressFile: "Staging/Quality check progress.txt"
		}

		]
	},

	// =====================================================================
	{
		id: "measurement",
		label: "Measurement selection",
		branch: null,
		ordered: false,
		note: "Choose your type of data, then a measurement. Upload its CSV to Measurement processing",
		// THE TYPE OF DATA CHOOSES THE PROGRAM (FLUOROMAP_DATA_TYPES, above)
		dataTypes: FLUOROMAP_DATA_TYPES,

		// THE CARDS, IN THREE KINDS:
		// thresholding measurements first, which find a structure inside each
		// selection, then the ones that measure the selection as it is, then the
		// specialist ones, each for one kind of experiment. Each card is drawn on every type of data;
		// `planned` names the types its program is still to be written for, and a
		// type neither built nor planned is one the measurement does not apply to.
		// Nuclei's Single slice program carries the nuclear / cytoplasmic ratio,
		// and Other structure's is what Subcellular
		// compartments became, one structure the operator names. Mitochondria
		// (Nellie) is under External programs.
		measures: [
			{ id: "nuclei", label: "Nuclei", section: "Thresholding measurements",
			  blurb: "The nucleus in each selection, its shape and N/C ratio",
			  planned: [] },
			// Every nucleus of a selection that holds many cells, its own
			// measurement beside Nuclei
			{ id: "manynuclei", label: "Many nuclei", section: "Thresholding measurements",
			  blurb: "Every nucleus in each selection, counted and measured",
			  planned: [] },
			{ id: "mito", label: "Mitochondria", section: "Thresholding measurements",
			  blurb: "The mitochondrial network inside each selection",
			  planned: [] },
			{ id: "puncta", label: "Puncta", section: "Thresholding measurements",
			  blurb: "Bright spots inside each selection, counted",
			  planned: [] },
			{ id: "other", label: "Other structure", section: "Thresholding measurements",
			  blurb: "Any other structure, found by a threshold",
			  planned: [] },
			{ id: "intensity", label: "Intensity", section: "Non-thresholding measurements",
			  blurb: "How bright a signal is in each selection",
			  planned: [] },
			{ id: "coloc", label: "Colocalization", section: "Non-thresholding measurements",
			  blurb: "Pearson's correlation and Manders' coefficients",
			  planned: [] },
			{ id: "dispersion", label: "Dispersion", section: "Non-thresholding measurements",
			  blurb: "How evenly a signal is spread through each selection",
			  planned: [] },
			// Not for Z-stacks: a 3D selection is its 2D
			// outline through every plane, so its shape is the 2D shape. On a time
			// series it reads the per-frame outlines the per-frame route saves
			{ id: "outline", label: "Outline shape", section: "Non-thresholding measurements",
			  blurb: "Area, roundness and other shape of each outline",
			  planned: [] },
			// SPECIALIST MEASUREMENTS LAST, in this order:
			// each is for one kind of experiment, a time series, a bleach or a
			// FLIM export, on every type of data
			{ id: "tracking", label: "Object tracking", section: "Specialist measurements",
			  blurb: "Objects followed from frame to frame through a time series",
			  planned: [] },
			{ id: "frap", label: "FRAP / FDAP", section: "Specialist measurements",
			  blurb: "Half-times after photobleaching or photoactivation",
			  planned: [] },
			// One card whatever the export holds: the
			// program's sheet asks whether it is two fitted component amplitudes
			// or a lifetime image with its intensity. Its rows go to Measurement
			// processing like any other measurement's
			{ id: "lifetime", label: "Fluorescence lifetime", section: "Specialist measurements",
			  blurb: "Intensity-weighted lifetime within selections",
			  planned: [] }
		],
		info: [
			"Each program measures every selection saved in segmentation.",
			"## Type of data",
			"Choose it at the top of the screen: Single slice, Z-stacks, T-series, or Z-stacks + T-series. FluoroMAP runs the program written for that type. A type " +
			"with no selections in this experiment is grayed, and so is a measurement with no program for the type chosen.",
			"## Kinds of measurement",
			"- **Thresholding measurements** find a structure inside every selection, such as nuclei, mitochondria or puncta, and measure it",
			"- **Non-thresholding measurements** measure the selection as it is",
			"- **Specialist measurements** are each for one kind of experiment: Object tracking for a time series, FRAP / FDAP for a bleach or photoactivation, and " +
			"Fluorescence lifetime for a FLIM export",
			"Mitochondria (Nellie), cp_measure and the CellProfiler programs are under External programs.",
			"## What the selections show",
			"Every selection says what it was drawn around: a whole cell, a nucleus or something else. Each program measures one kind at a time, and you decide " +
			"which measurements make sense for which kind.",
			"Nuclei finds the one nucleus inside a cell, and Many nuclei finds every nucleus inside a selection of many cells. Neither runs on a set of nuclei. " +
			"Measure those with Outline shape and Intensity."
		],

		// THE ENTRIES ARE THE PROGRAMS, one per measure and type of data, by
		// measure in the order above. The screen draws `measures`, so this list
		// carries no sections. FluoroMAP's own Colocalization sits beside
		// Intensity. Nellie's and CellProfiler's programs
		// are in the External programs group below.
		entries: [

		{
			id: "m-intensity",
			measure: "intensity",
			data: "single",
			label: "Intensity",
			file: "2 Measurement routines/Intensity/Intensity Measurement.ijm",
			record: "Intensity",
			next: "link-single",
			blurb: "Mean, median and summed intensity of each selection",
			detail: [
				"The mean, median and summed intensity of each selection, its spread (SD) and its area, on the channels you choose. Measure several channels in one run " +
				"to compare them side by side.",
				"",
				"Mean intensity ratios divides one channel's mean by another's, for a ratiometric sensor or to compare two stains. Add as many pairs as you need.",
				"",
				"Every readout can also be measured inside and outside a mask saved by another measurement. In a mask of several objects, Per object also measures each " +
				"object on its own, in a file the analysis apps cannot read.",
				"",
				"Subtract field background takes off each channel's own background, measured outside the selections in the same image.",
				"",
				"Intensity is a relative measure. To compare images, acquire them all with the same settings, with auto-exposure and automatic detector voltage off. " +
				"Include controls for autofluorescence and baseline signal, or the values cannot be interpreted.",
				"",
				"Works on selections of any shape, boxes and ovals included.",
				"",
				"Results saved in the _Measurement - Intensity folder in _FluoroMAP Results, or _Measurement - Intensity-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Intensity/"
		},

		{
			id: "m-coloc",
			measure: "coloc",
			data: "single",
			label: "Colocalization",
			file: "2 Measurement routines/Colocalization/Colocalization Measurement.ijm",
			record: "Colocalization",
			next: "link-single",
			blurb: "Pearson's correlation and Manders' coefficients",
			detail: [
				"Pearson's correlation and Manders' coefficients between every pair of channels you tick, inside each selection's outline",
				"",
				"Manders' coefficients count each channel's pixels above its threshold. For each channel the threshold is either Costes', found separately for each selection " +
				"and each pair of channels, or a mask saved by another measurement. If the pixels below every possible Costes threshold still correlate, there is no threshold and the coefficients are NaN",
				"",
				"Every readout can also be measured inside and outside a mask saved by another measurement, with Costes' threshold found again in each part. " +
				"That mask cannot also be a channel's threshold",
				"",
				"Each ticked channel gets a row per selection, with the readouts you tick for every other ticked channel: Pearson's correlation, " +
				"Pearson's correlation above the thresholds, the fraction of its intensity colocalized (Manders' coefficient), the " +
				"fraction of its area colocalized, which is how far the two masks overlap, without counting intensity, and its Costes threshold",
				"",
				"Subtract field background takes off each channel's own background when the fraction of its intensity colocalized is worked out. It changes no other readout, and the pixels that count stay the same",
				"",
				"If your microscope switches filter cubes, align the channels in Setup. An offset of a pixel or two lowers every coefficient",
				"",
				"Results saved in the _Measurement - Colocalization folder in _FluoroMAP Results, or one named for the masks used"
			],
			result: "_Measurement - Colocalization/"
		},

		{
			id: "m-compartments",
			measure: "other",
			data: "single",
			label: "Other structure",
			file: "2 Measurement routines/Subcellular distribution/Subcellular compartments/Subcellular compartments.ijm",
			// One record per structure, "Other structure - <Name>": Repeat analysis
			// maps every record starting with this one to this program
			record: "Other structure - ",
			next: "link-single",
			blurb: "A structure you name, found by a threshold",
			detail: [
				"Name the structure (ER, Golgi, lysosomes...), choose the channel it is stained on, and it is found inside each selection by a threshold, tuned on a " +
				"preview: Global, one threshold for the whole selection, or Local, which compares each pixel with the brightness around it",
				"",
				"Readouts: its area and share of the selection, how many separate pieces, and on the channels you choose its mean intensity, " +
				"integrated density, share of the selection's integrated density and mean intensity against the selection's",
				"",
				"The structure is saved as <name>_Mask for the other measurements, and Save masks only saves it without measuring. Every " +
				"readout can also be measured inside and outside a mask saved by another measurement",
				"",
				"One structure per run: run it again under another name for a second. For the nucleus or the nuclear / cytoplasmic ratio, use Nuclei",
				"",
				"To be quantitative, acquisition settings must be identical and auto-exposure must be off",
				"",
				"Results saved in a _Measurement - <name> folder in _FluoroMAP Results, or _Measurement - <name>-<mask> when measured in a saved mask"
			],
			result: "_Measurement - <structure name>/"
		},

		{
			id: "m-compartmentst",
			measure: "other",
			data: "t",
			label: "Other structure T",
			file: "2 Measurement routines/Subcellular distribution/Subcellular compartments/Subcellular compartments T.ijm",
			// One record per structure, "Other structure T - <Name>", as the 2D program's
			record: "Other structure T - ",
			next: "link-single",
			blurb: "A structure you name, found on every frame",
			detail: [
				"Finds the structure on every frame of each time series, inside the selection's outline, with Other structure's threshold. The " +
				"threshold follows each frame's own signal. Each readout is then summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"You tune the settings on a frame from a series picked at random. The structure is saved as <name>_Mask with a plane for every frame, for " +
				"Object tracking to read. Its pieces have the same numbers as that frame's Per object rows.",
				"",
				"One mask for every frame, chosen on the first window, finds the structure once on each series' mean over time and saves it as <name>_Mask_Fixed on every frame. Use it to measure intensity in a region that stays put. This option measures nothing itself.",
				"",
				"Reads the time series saved for images with frames. Series merged from separate files have no frame " +
				"interval, so they are not measured here. Timecourse measures those.",
				"",
				"Results saved in a _Measurement - <name> T folder in _FluoroMAP Results, or _Measurement - <name> T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - <structure name> T/"
		},

		{
			id: "m-compartments3d",
			measure: "other",
			data: "z",
			label: "Other structure 3D",
			file: "2 Measurement routines/Subcellular distribution/Subcellular compartments/Subcellular compartments 3D.ijm",
			// One record per structure, "Other structure 3D - <Name>", as the 2D program's
			record: "Other structure 3D - ",
			next: "link-single",
			blurb: "A structure you name, found through every plane",
			detail: [
				"Finds the structure through each selection's whole z stack, inside the selection's outline, with Other structure's threshold, and joins " +
				"its pieces across planes. It then measures volume, count and intensity in 3D, and you tick which readouts to save.",
				"",
				"The structure is saved as <name>_Mask, a z stack. Its pieces have the same numbers as the Per object rows.",
				"",
				"Reads the 3D selections saved when Save full z stacks is On. Use confocal or deconvolved stacks only.",
				"",
				"Volumes include the microscope's blur in z, so compare them only between selections imaged with the same settings. Columns end in _3D.",
				"",
				"Results saved in a _Measurement - <name> 3D folder in _FluoroMAP Results, or _Measurement - <name> 3D-<mask> when measured in a saved mask"
			],
			result: "_Measurement - <structure name> 3D/"
		},

		{
			id: "m-compartments3dt",
			measure: "other",
			data: "zt",
			label: "Other structure 3D T",
			file: "2 Measurement routines/Subcellular distribution/Subcellular compartments/Subcellular compartments 3D T.ijm",
			// One record per structure, "Other structure 3D T - <Name>", as the 2D program's
			record: "Other structure 3D T - ",
			next: "link-single",
			blurb: "A structure you name, through every plane and frame",
			detail: [
				"Finds the structure through each selection's whole z stack on every frame of a time series, inside the selection's outline, with Other structure 3D's threshold. The " +
				"threshold follows each frame's own signal. Each readout is then summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"You tune the settings on a frame from a series picked at random. The structure is saved as <name>_Mask with every plane and frame. " +
				"Its objects have the same numbers as that frame's Per object rows. Per object and Time traces write files the analysis apps cannot read.",
				"",
				"One mask for every frame, chosen on the first window, finds the structure once on each series' mean over time and saves it as <name>_Mask_Fixed on every plane and frame. Use it to measure intensity in a region that stays put. This option measures nothing itself.",
				"",
				"Reads the time series with z saved when Save full z stacks is On. A selection too large for ImageJ's memory is skipped and listed when the run ends. " +
				"Series merged from separate files have no frame interval, so they are not measured. Use confocal or deconvolved stacks only.",
				"",
				"Volumes include the microscope's blur in z. Columns end in _3D.",
				"",
				"Results saved in a _Measurement - <name> 3D T folder in _FluoroMAP Results, or _Measurement - <name> 3D T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - <structure name> 3D T/"
		},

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
				"How evenly a signal is spread through each selection, on the channels you choose: the Gini coefficient, the coefficient of variation (CV) and the " +
				"share of the area holding half the signal.",
				"",
				"A signal packed into fewer pixels gives a higher Gini coefficient and CV, and a smaller half-signal area. None of them needs a threshold or has units, " +
				"and making the whole signal brighter does not change them.",
				"",
				"Background does change them, because it makes any signal look more even. Subtract field background takes it off first. Acquire every image with the " +
				"same settings, with auto-exposure off.",
				"",
				"Every readout can also be measured inside and outside a mask saved by another measurement.",
				"",
				"Results saved in the _Measurement - Dispersion folder in _FluoroMAP Results, or _Measurement - Dispersion-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Dispersion/"
		},

		{
			id: "m-lifetime",
			measure: "lifetime",
			data: "single",
			label: "Fluorescence lifetime",
			file: "2 Measurement routines/Fluorescence lifetime/Fluorescence lifetime Measurement.ijm",
			record: "Fluorescence lifetime",
			next: "link-single",
			blurb: "Intensity-weighted lifetime within selections",
			detail: [
				"Reports each selection's intensity-weighted lifetime in ns from a FLIM export, " +
				"the share of its pixels with a fitted lifetime, and its area",
				"",
				"Takes either the two fitted component amplitudes with the lifetimes they were fitted at, " +
				"or a lifetime image with its intensity image",
				"",
				"Each pixel is weighted by its photons. Pixels without a fitted lifetime are left out, and no background is subtracted",
				"",
				"Fit the decays in the microscope's own software first. The lifetime is only as good as that fit",
				"",
				"Results saved in the _Measurement - Fluorescence lifetime folder in _FluoroMAP Results, or _Measurement - Fluorescence lifetime-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Fluorescence lifetime/"
		},

		{
			id: "m-lifetimet",
			measure: "lifetime",
			data: "t",
			label: "Fluorescence lifetime T",
			file: "2 Measurement routines/Fluorescence lifetime/Fluorescence lifetime T Measurement.ijm",
			record: "Fluorescence lifetime T",
			next: "link-single",
			blurb: "Intensity-weighted lifetime, frame by frame",
			detail: [
				"Fluorescence lifetime on every frame of a time series, inside the selection's outline: each selection's intensity-weighted " +
				"lifetime in ns, the share of its pixels with a fitted lifetime, and its area. Each readout is then summarized over " +
				"time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"Takes either the two fitted component amplitudes with the lifetimes they were fitted at, or a " +
				"lifetime image with its intensity image. Each pixel is weighted by its photons. No background is subtracted, and fading is not corrected.",
				"",
				"Reads the time series in Timecourse Selections/. Series merged from separate files have no frame interval, " +
				"so they are not measured.",
				"",
				"Every readout can also be measured inside and outside a mask with frames saved by another measurement. Time " +
				"traces also saves each frame's values in a file of its own, which the analysis apps cannot read.",
				"",
				"Results saved in the _Measurement - Fluorescence lifetime T folder in _FluoroMAP Results, or _Measurement - Fluorescence lifetime T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Fluorescence lifetime T/"
		},

		{
			id: "m-lifetime3d",
			measure: "lifetime",
			data: "z",
			label: "Fluorescence lifetime 3D",
			file: "2 Measurement routines/Fluorescence lifetime/Fluorescence lifetime 3D Measurement.ijm",
			record: "Fluorescence lifetime 3D",
			next: "link-single",
			blurb: "Intensity-weighted lifetime through every plane",
			detail: [
				"Fluorescence lifetime inside each selection's outline, through every plane: its intensity-weighted lifetime in ns, the " +
				"share of its voxels with a fitted lifetime, and its volume.",
				"",
				"Takes either the two fitted component amplitudes with the lifetimes they were fitted at, or " +
				"a lifetime image with its intensity image. Each voxel is weighted by its photons, so planes without a fitted lifetime add nothing. No background is subtracted.",
				"",
				"Reads the 3D selections saved when Save full z stacks is On. Every readout can also be measured inside and outside a mask with z planes saved by another measurement.",
				"",
				"Results saved in the _Measurement - Fluorescence lifetime 3D folder in _FluoroMAP Results, or _Measurement - Fluorescence lifetime 3D-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Fluorescence lifetime 3D/"
		},

		{
			id: "m-lifetime3dt",
			measure: "lifetime",
			data: "zt",
			label: "Fluorescence lifetime 3D T",
			file: "2 Measurement routines/Fluorescence lifetime/Fluorescence lifetime 3D T Measurement.ijm",
			record: "Fluorescence lifetime 3D T",
			next: "link-single",
			blurb: "Intensity-weighted lifetime in z, frame by frame",
			detail: [
				"Fluorescence lifetime 3D's readouts on every frame of a time series, inside the selection's outline through every plane: its intensity-weighted lifetime in " +
				"ns, the share of its voxels with a fitted lifetime, and its volume. Each readout is then summarized over " +
				"time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"Takes either the two fitted component amplitudes with the lifetimes they were fitted at, or a " +
				"lifetime image with its intensity image. Each voxel is weighted by its photons, so planes without a fitted lifetime add nothing. No background is subtracted, and fading is not corrected.",
				"",
				"Reads the time series with z saved when Save full z stacks is On. A selection too large for ImageJ's memory is skipped and listed when the run ends. " +
				"Series merged from separate files have no frame interval, so they are not measured.",
				"",
				"Every readout can also be measured inside and outside a mask with planes and frames saved by another " +
				"measurement. Time traces also saves each frame's values in a file of its own, which the analysis apps cannot read.",
				"",
				"Results saved in the _Measurement - Fluorescence lifetime 3D T folder in _FluoroMAP Results, or _Measurement - Fluorescence lifetime 3D T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Fluorescence lifetime 3D T/"
		},

		{
			id: "m-puncta",
			measure: "puncta",
			data: "single",
			label: "Puncta count",
			file: "2 Measurement routines/Puncta count/PunctaCount Measurement.ijm",
			record: "Puncta count - ",
			next: "link-single",
			blurb: "Bright spots counted and measured in each selection",
			detail: [
				"For separate bright spots, such as vesicles, foci and aggregates.",
				"",
				"One channel is counted in each run, with a results file and a mask of its own. For another channel, run it again. " +
				"Colocalization measures how two channels' puncta overlap, on the masks the two runs saved.",
				"",
				"To be quantitative, acquisition settings must be identical and auto-exposure must be off.",
				"",
				"A punctum is found where it is brighter than its surroundings by Local intensity, counted in noise widths. It is kept only if it also reaches " +
				"the Brightness cutoff, above the background outside the selection. The cutoff is what gives a count of zero in a selection with no puncta, so check it on a negative control.",
				"",
				"The first window asks which channel shows the puncta, which folder to test settings on, and how to set the thresholding. Blinded " +
				"(random selection), the default, takes selections from every folder and does not show their names.",
				"",
				"Smart settings searches on two selections side by side, a column per setting. Click a column to refine it, click an " +
				"image in it again for more puncta, again for fewer, then press Run next round. The first round takes a minute or two. Accept settings takes a " +
				"column marked Refine on both. Minimum puncta size is not searched. It removes objects of 3 pixels or fewer unless you change it on the preview. " +
				"If ImageJ closes part way through, the first window next time offers to resume at the round you were on.",
				"",
				"Thresholding settings skips the search and opens the preview directly. Re-render overlay redraws in place. Assess " +
				"different image opens another selection from the folder chosen under it. Hide puncta shows the signal under the " +
				"magenta. Smart settings searches again on this selection. Accept settings measures.",
				"",
				"Results saved in a _Measurement - Puncta_Channel<n> folder in _FluoroMAP Results, or _Measurement - Puncta_Channel<n>-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Puncta_<channel>/"
		},

		{
			id: "m-mitomorph",
			measure: "mito",
			data: "single",
			label: "Mitochondrial morphology",
			file: "2 Measurement routines/Morphology/Mitochondrial morphology/MitoMorphology Measurement.ijm",
			record: "Mitochondrial morphology",
			next: "link-single",
			blurb: "Network shape and skeleton of mitochondria",
			detail: [
				"**Resolution matters most here.** Structures thinner than about two pixels cannot be skeletonized reliably, so an image with too few pixels across a " +
				"mitochondrion gives wrong numbers that still look reasonable. Check your pixel size before running this on a whole experiment.",
				"The first window asks which channel holds the mitochondria (press one and the selection beside it shows that channel) and how to set the thresholding.",
				"## Smart settings",
				"The default. It compares settings on two selections, one above the other, a column per setting. Click a column to refine it, click an image in it " +
				"again to outline more, again to outline less, then press **Run next round**. **New selection for row 1** and **New selection for row 2** each draw " +
				"another selection at random, and no name is shown, so you judge blinded. **View many selections** shows the marked column on up to ten others.",
				"**Accept settings** takes a column marked Refine on both. Your pick goes to the settings screen, where everything can still be changed.",
				"It searches the pre-threshold blur, the detail size and local intensity. The size cutoff and the brightness cutoff stay as they are on the settings " +
				"screen. Local intensity " +
				"and the brightness cutoff are both a share of the selection's brightest mitochondria, so a dim cell is judged like a bright one, and a cell that has " +
				"lost mitochondria reads as having less.",
				"If ImageJ closes part way through, the first window next time offers to go on from the same round.",
				"## Thresholding settings",
				"Skips the search and opens the settings screen directly. Press **Smart settings** there at any time to search from the settings on screen, or **Accept " +
				"settings and measure all images** when they are right.",
				"## Readouts",
				"Expanded measurements opens next, with a box for each readout:",
				"- The network: mean branch length, free ends and junctions per um, and mitochondrial width",
				"- Object count and shape: mito count, aspect ratio, form factor and solidity",
				"- Totals, such as mito area and skeleton length, and quality-control columns",
				"Mito area per selection area, mean branch length and free ends per um of network are ticked to start with. Press **Measure** to measure every image, " +
				"or **Save masks only** to save the mitochondria found and measure nothing.",
				"Results saved in the _Measurement - Mitochondria folder in _FluoroMAP Results, or _Measurement - Mitochondria-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Mitochondria/"
		},

		{
			id: "m-mitomorph-t",
			measure: "mito",
			data: "t",
			label: "Mitochondrial morphology T",
			file: "2 Measurement routines/Morphology/Mitochondrial morphology/MitoMorphology T Measurement.ijm",
			record: "Mitochondrial morphology T",
			next: "link-single",
			blurb: "Mitochondrial network, frame by frame",
			detail: [
				"Finds the mitochondria on every frame of each time series, inside the selection's outline, as Mitochondrial morphology does. The thresholds " +
				"follow each frame's own signal. Each network readout is then summarized over time, and you tick which summaries " +
				"to save (mean, SD, lowest, highest, first, last, change, slope). Their change and slope show fragmentation over time.",
				"",
				"You tune the settings on each series' middle frame. The mitochondria are saved as Mitochondrial_Mask with a plane for every frame, for Object " +
				"tracking to read. They have the same numbers as that frame's Per object rows.",
				"",
				"One mask for every frame, chosen on the first window, finds the mitochondria once on each series' mean over time and saves them as Mitochondrial_Mask_Fixed on every frame. Use it to measure intensity in a region that stays put. This option measures nothing itself.",
				"",
				"Reads the time series saved for images with frames. Series merged from separate files have no frame " +
				"interval, so they are not measured here. Timecourse measures those.",
				"",
				"Results saved in the _Measurement - Mitochondria T folder in _FluoroMAP Results, or _Measurement - Mitochondria T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Mitochondria T/"
		},

		{
			id: "m-cellmorph",
			measure: "outline",
			data: "single",
			label: "Outline shape",
			file: "2 Measurement routines/Morphology/Cell morphology/CellMorphology Measurement.ijm",
			record: "Outline shape",
			next: "link-single",
			blurb: "Area, roundness and other shape of each outline",
			detail: [
				"The shape of each selection's outline: area, perimeter, Feret diameters, aspect ratio, form factor, roundness and solidity. Outlines of cells give " +
				"cell shape, and outlines of nuclei give nucleus shape.",
				"",
				"Shape depends less on exposure than intensity does, but use the same acquisition settings for every image where you can.",
				"",
				"Not for box or oval selections, which only give the shape of the box. It warns you if it finds any.",
				"",
				"Results saved in the _Measurement - Outline_Shape folder in _FluoroMAP Results"
			],
			result: "_Measurement - Outline_Shape/"
		},

		{
			id: "m-cellmorph-t",
			measure: "outline",
			data: "t",
			label: "Outline shape T",
			file: "2 Measurement routines/Morphology/Cell morphology/CellMorphology T Measurement.ijm",
			record: "Outline shape T",
			next: "link-single",
			blurb: "Shape of each frame's outline, over time",
			detail: [
				"Outline shape's readouts (area, perimeter, aspect ratio, form factor and the rest), measured on each frame's own outline. Each readout is " +
				"then summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"Reads the outlines Segmentation saves for each frame when Image processing makes a mask per frame. Selections with " +
				"one outline for all frames, and series merged from separate files, are counted but not measured.",
				"",
				"Time traces also writes each frame's values to a file of its own, which the analysis apps cannot read.",
				"",
				"Results saved in the _Measurement - Outline_Shape T folder in _FluoroMAP Results"
			],
			result: "_Measurement - Outline_Shape T/"
		},

		{
			id: "m-nuclearmorph",
			measure: "nuclei",
			data: "single",
			label: "Nuclei",
			file: "2 Measurement routines/Morphology/Nuclear morphology/NuclearMorphology Measurement.ijm",
			record: "Nuclear morphology",
			next: "link-single",
			blurb: "Nucleus shape, and the nucleus against the cytoplasm",
			detail: [
				"The nucleus is found on a nuclear stain inside each cell's outline by FluoroMAP's nucleus finder, at a share of that nucleus's own brightness, so a dim nucleus and a bright one are outlined alike. " +
				"The largest object is taken as the nucleus, and its holes are filled. Other objects are left out of both the nucleus and the cytoplasm. " +
				"Choose the settings from pictures with Smart settings, or set them yourself beside a preview",
				"",
				"Readouts: its shape (area, perimeter, aspect ratio, form factor and more), and on the channels you choose the nuclear / cytoplasmic ratio, " +
				"each region's mean intensity and integrated density, and their shares of the cell",
				"",
				"Every readout can also be measured inside and outside a mask saved by another measurement. The nucleus is saved as Nuclear_Mask for other measurements, " +
				"and Save masks only saves it without measuring",
				"",
				"For a set of whole cells. It does not run on a set of nuclei. Measure their shape with Outline shape and their intensity with Intensity",
				"",
				"Requires a nuclear stain such as Hoechst or DAPI. Identical acquisition settings are recommended but not required",
				"",
				"Results saved in the _Measurement - Nuclei folder in _FluoroMAP Results, or _Measurement - Nuclei-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Nuclei/"
		},

		{
			id: "m-nuclearmorph-t",
			measure: "nuclei",
			data: "t",
			label: "Nuclei T",
			file: "2 Measurement routines/Morphology/Nuclear morphology/NuclearMorphology T Measurement.ijm",
			record: "Nuclei T",
			next: "link-single",
			blurb: "Nucleus and N/C ratio, frame by frame",
			detail: [
				"The nucleus is found on every frame of each time series, inside the selection's outline, by FluoroMAP's nucleus finder, which follows each " +
				"frame's own signal. Its shape, its intensities and the nuclear / cytoplasmic ratio are measured on every frame. Each readout is then " +
				"summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, " +
				"slope). The ratio's change and slope show a translocation over time.",
				"",
				"You choose the settings with Smart settings or beside a preview, on a frame from a selection picked at random. The nucleus is saved as Nuclear_Mask with a plane for every frame.",
				"",
				"One mask for every frame, chosen on the first window, finds the nucleus once on each selection's mean over time and saves it as Nuclear_Mask_Fixed on every frame. Use it to measure intensity in a region that stays put. This option measures nothing itself.",
				"",
				"Reads the time series saved for images with frames. Series merged from separate files have no frame " +
				"interval, so they are not measured here. Timecourse measures those.",
				"",
				"Results saved in the _Measurement - Nuclei T folder in _FluoroMAP Results, or _Measurement - Nuclei T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Nuclei T/"
		},

		{
			id: "m-nuclearmorph3d",
			measure: "nuclei",
			data: "z",
			label: "Nuclei 3D",
			file: "2 Measurement routines/Morphology/Nuclear morphology/NuclearMorphology 3D Measurement.ijm",
			record: "Nuclei 3D",
			next: "link-single",
			blurb: "Nucleus volume, 3D shape and N/C ratio",
			detail: [
				"The nucleus is found through each selection's whole z stack, inside the selection's outline, by FluoroMAP's nucleus finder, at a share of that nucleus's own brightness. Its volume, surface " +
				"area, sphericity, axes and solidity are measured in 3D, with its intensities and the nuclear / cytoplasmic ratio. The cytoplasm " +
				"is measured on the planes the nucleus spans.",
				"",
				"A nucleus that touches the first or last plane may be cut off by the end of the stack. You choose whether to measure it as found or leave its size and shape blank. Either way it is counted and listed.",
				"Choose the settings from pictures with Smart settings, or set them yourself beside a preview. The nucleus is saved as Nuclear_Mask, a z stack.",
				"",
				"Reads the 3D selections saved when Save full z stacks is On. Use confocal or deconvolved stacks only.",
				"",
				"Volumes and shapes include the microscope's blur in z, so compare them only between selections imaged with the same settings. Columns end in _3D.",
				"",
				"Results saved in the _Measurement - Nuclei 3D folder in _FluoroMAP Results, or _Measurement - Nuclei 3D-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Nuclei 3D/"
		},

		{
			id: "m-nuclearmorph3dt",
			measure: "nuclei",
			data: "zt",
			label: "Nuclei 3D T",
			file: "2 Measurement routines/Morphology/Nuclear morphology/NuclearMorphology 3D T Measurement.ijm",
			record: "Nuclei 3D T",
			next: "link-single",
			blurb: "Nucleus volume, shape and N/C ratio, frame by frame",
			detail: [
				"The nucleus is found in 3D through each selection's whole z stack on every frame of a time series, inside the selection's outline, by FluoroMAP's " +
				"nucleus finder, which follows each frame's own signal. Its volume, surface area, sphericity, " +
				"axes and solidity, its intensities and the nuclear / cytoplasmic ratio are measured on every frame. The cytoplasm is measured on the planes " +
				"the nucleus spans. Each readout is then summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"A nucleus that touches the first or last plane may be cut off by the end of the stack. You choose whether to measure it as found or leave its size and shape " +
				"blank on that frame, and those frames are counted. You choose the settings with Smart settings or beside a preview, on a frame from a selection picked at random. The nucleus is saved as Nuclear_Mask with planes and frames.",
				"",
				"One mask for every frame, chosen on the first window, finds the nucleus once on each selection's mean over time and saves it as Nuclear_Mask_Fixed on every plane and frame. Use it to measure intensity in a region that stays put. This option measures nothing itself.",
				"",
				"Reads the time series with z saved when Save full z stacks is On. A selection too large for ImageJ's memory is skipped and listed when the run ends. " +
				"Series merged from separate files have no frame interval, so they are not measured. Use confocal or deconvolved stacks only.",
				"",
				"Volumes and shapes include the microscope's blur in z, so compare them only between selections imaged with the same settings. Columns end in _3D.",
				"",
				"Results saved in the _Measurement - Nuclei 3D T folder in _FluoroMAP Results, or _Measurement - Nuclei 3D T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Nuclei 3D T/"
		},

		// MANY NUCLEI, every nucleus of a selection that holds many cells, a
		// measurement of its own beside Nuclei
		{
			id: "m-manynuclei",
			measure: "manynuclei",
			data: "single",
			label: "Many nuclei",
			file: "2 Measurement routines/Morphology/Many nuclei/ManyNuclei Measurement.ijm",
			record: "Many nuclei",
			next: "link-single",
			blurb: "Every nucleus in each selection, counted and measured",
			detail: [
				"Every nucleus inside each selection is found on a nuclear stain, by FluoroMAP's nucleus finder or by Cellpose, then counted and measured. You choose which on " +
				"the first window. Where the selection's outline cuts a nucleus, the part inside is measured or the nucleus is left out",
				"",
				"Readouts, one row per selection: how many nuclei it holds, their mean, median and total area, " +
				"and on the channels you choose their mean intensity. In a mask saved by another measurement, also the nuclei's share of it and the nuclear / cytoplasmic ratio",
				"",
				"A second results file has a row per nucleus: its size, shape, position and intensities",
				"",
				"The nuclei are saved as Many_Nuclei_Mask, each with its own number, for the other measurements. Save masks only saves it without measuring",
				"",
				"For selections that hold many cells, such as an embryo, an organoid or a colony. It does not run on a set of nuclei. Measure their shape with Outline shape and their intensity with Intensity",
				"",
				"Results saved in the _Measurement - Many nuclei folder in _FluoroMAP Results, or _Measurement - Many nuclei-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Many nuclei/"
		},

		{
			id: "m-manynuclei-t",
			measure: "manynuclei",
			data: "t",
			label: "Many nuclei T",
			file: "2 Measurement routines/Morphology/Many nuclei/ManyNuclei T Measurement.ijm",
			record: "Many nuclei T",
			next: "link-single",
			blurb: "Every nucleus counted and measured, frame by frame",
			detail: [
				"Every nucleus inside each selection is found on every frame of a time series, by FluoroMAP's nucleus finder or by Cellpose, then counted and measured on that frame. " +
				"A frame with no nucleus counts 0",
				"",
				"The readouts are Many nuclei's. Each readout is then summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope). One row per selection",
				"",
				"You tune the settings on a frame from a selection picked at random",
				"",
				"The nuclei are saved as Many_Nuclei_Mask with a plane for every frame. Run Object tracking on it to follow each nucleus from frame to frame and count divisions",
				"",
				"For selections that hold many cells, such as an embryo, an organoid or a colony. It does not run on a set of nuclei. Measure their shape with Outline shape and their intensity with Timecourse",
				"",
				"Reads the time series saved for images with frames. Series merged from separate files have no frame interval, so they are not measured here. Timecourse measures those",
				"",
				"Results saved in the _Measurement - Many nuclei T folder in _FluoroMAP Results, or _Measurement - Many nuclei T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Many nuclei T/"
		},

		{
			id: "m-manynuclei3d",
			measure: "manynuclei",
			data: "z",
			label: "Many nuclei 3D",
			file: "2 Measurement routines/Morphology/Many nuclei/ManyNuclei 3D Measurement.ijm",
			record: "Many nuclei 3D",
			next: "link-single",
			blurb: "Every nucleus counted, its volume and 3D shape",
			detail: [
				"Every nucleus inside each selection is found in 3D through its whole z stack, by FluoroMAP's nucleus finder or by Cellpose, then counted and measured",
				"",
				"Readouts, one row per selection: how many nuclei it holds, their mean, median and total volume, " +
				"and on the channels you choose their mean intensity. In a mask saved by another measurement, also the nuclei's share of it and the nuclear / cytoplasmic ratio",
				"",
				"A second results file has a row per nucleus: its size, shape, position and intensities. Puncta count 3D measured in Many_Nuclei_Mask adds the puncta in each nucleus",
				"",
				"The nuclei are saved as Many_Nuclei_Mask, a z stack, each with its own number",
				"",
				"For selections that hold many cells, such as an embryo, an organoid or a colony. It does not run on a set of nuclei. Measure their intensity with Intensity 3D",
				"",
				"Reads the 3D selections saved when Save full z stacks is On. Use confocal or deconvolved stacks only",
				"",
				"Volumes and shapes include the microscope's blur in z, so compare them only between selections imaged with the same settings. Columns end in _3D",
				"",
				"Results saved in the _Measurement - Many nuclei 3D folder in _FluoroMAP Results, or _Measurement - Many nuclei 3D-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Many nuclei 3D/"
		},

		{
			id: "m-manynuclei3dt",
			measure: "manynuclei",
			data: "zt",
			label: "Many nuclei 3D T",
			file: "2 Measurement routines/Morphology/Many nuclei/ManyNuclei 3D T Measurement.ijm",
			record: "Many nuclei 3D T",
			next: "link-single",
			blurb: "Every nucleus counted, its volume, frame by frame",
			detail: [
				"Every nucleus inside each selection is found in 3D through its whole z stack on every frame of a time series, by FluoroMAP's nucleus finder or by Cellpose, " +
				"then counted and measured on that frame. A frame with no nucleus counts 0",
				"",
				"The readouts are Many nuclei 3D's. Each readout is then summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope). One row per selection",
				"",
				"You tune the settings on a frame from a selection picked at random",
				"",
				"The nuclei are saved as Many_Nuclei_Mask with planes and frames. Run Object tracking on it to follow each nucleus through z from frame to frame and count divisions",
				"",
				"For selections that hold many cells, such as an embryo, an organoid or a colony. It does not run on a set of nuclei. Measure their intensity with Intensity 3D T",
				"",
				"Reads the time series with z saved when Save full z stacks is On. Use confocal or deconvolved stacks only. A selection " +
				"too large for ImageJ's memory is skipped and listed when the run ends. Series merged from separate files have no frame interval, so they are not measured",
				"",
				"Volumes include the microscope's blur in z, so compare them only between selections imaged with the same settings. Columns end in _3D",
				"",
				"Results saved in the _Measurement - Many nuclei 3D T folder in _FluoroMAP Results, or _Measurement - Many nuclei 3D T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Many nuclei 3D T/"
		},

		// THE Z-STACK PROGRAMS read 3D Selections/, which Cell separation writes
		// only when asked to, and each row's Label is its 2D selection's, so a 2D
		// and a 3D results file join in the app.
		{
			id: "m-puncta3d",
			measure: "puncta",
			data: "z",
			label: "Puncta count 3D",
			file: "2 Measurement routines/Puncta count 3D/PunctaCount3D Measurement.ijm",
			record: "Puncta count 3D - ",
			next: "link-single",
			blurb: "Puncta counted in 3D, once each across planes",
			detail: [
				"Counts puncta through each selection's whole z stack, with Puncta count's detection extended " +
				"to 3D. Puncta about 1 um or more apart in z are counted separately.",
				"",
				"Reads the 3D selections saved when Save full z stacks is On. Use confocal or deconvolved stacks only.",
				"Smart settings compares settings on two selections side by side, on all planes at once or one plane at a time.",
				"",
				"One channel is counted in each run, with a results file and a mask of its own. For another channel, run it again. " +
				"Colocalization 3D measures how two channels' puncta overlap, on the masks the two runs saved.",
				"",
				"Volumes include the microscope's blur in z, so compare them only between selections imaged with the " +
				"same settings. Columns end in _3D and join the same channel's 2D Puncta count file by selection.",
				"",
				"Results saved in a _Measurement - Puncta_Channel<n> 3D folder in _FluoroMAP Results, or _Measurement - Puncta_Channel<n> 3D-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Puncta_<channel> 3D/"
		},

		{
			id: "m-puncta3dt",
			measure: "puncta",
			data: "zt",
			label: "Puncta count 3D T",
			file: "2 Measurement routines/Puncta count 3D/PunctaCount3D T Measurement.ijm",
			record: "Puncta count 3D T - ",
			next: "link-single",
			blurb: "Puncta counted in 3D on every frame",
			detail: [
				"Finds puncta through each selection's whole z stack on every frame of a time series, inside the selection's outline, as Puncta count 3D does. Each readout is " +
				"then summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"You tune the settings on each series' middle frame, by hand or with Smart settings. The brightness cutoff stays the same number of background widths above each frame's own background, " +
				"so it is not lowered as the cell fades. Each row shows how much the cell faded. Every frame's puncta are saved as labels with planes and frames.",
				"",
				"One channel is counted in each run, with a results file and a mask of its own. For another channel, run it again.",
				"",
				"One mask for every frame, chosen on the setup window, finds the puncta once on each series' mean over time and saves them as Puncta_Mask_Channel<n>_Fixed on every plane and frame. Use it to measure intensity in a region that stays put. This option measures nothing itself.",
				"",
				"Per object also writes a row per punctum and frame. Puncta are numbered on each frame, not followed from frame to frame, and the analysis apps cannot read that file.",
				"",
				"Reads the time series with z saved when Save full z stacks is On. Use confocal or deconvolved stacks only. A selection " +
				"too large for ImageJ's memory is skipped and listed when the run ends. Series merged from separate files have no frame interval, so they are not measured.",
				"",
				"Volumes include the microscope's blur in z, so compare them only between selections imaged with the same settings. Columns end in _3D.",
				"",
				"Results saved in a _Measurement - Puncta_Channel<n> 3D T folder in _FluoroMAP Results, or _Measurement - Puncta_Channel<n> 3D T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Puncta_<channel> 3D T/"
		},

		{
			id: "m-punctat",
			measure: "puncta",
			data: "t",
			label: "Puncta count T",
			file: "2 Measurement routines/Puncta count/PunctaCount T Measurement.ijm",
			record: "Puncta count T - ",
			next: "link-single",
			blurb: "Puncta counted on every frame",
			detail: [
				"Finds puncta on every frame of each time series, inside the selection's outline, as Puncta count does. Each readout " +
				"is then summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"You tune the settings on each series' middle frame. The brightness cutoff stays the same number of background widths above each frame's own background, " +
				"so it is not lowered as the cell fades. Each row shows how much the cell faded. Every frame's puncta are saved as labels, for Object tracking to read.",
				"",
				"One channel is counted in each run, with a results file and a mask of its own. For another channel, run it again.",
				"",
				"One mask for every frame, chosen on the first window, finds the puncta once on each series' mean over time and saves them as Puncta_Mask_Channel<n>_Fixed on every frame. Use it to measure intensity in a region that stays put. This option measures nothing itself.",
				"",
				"Reads the time series saved for images with frames. Series merged from separate files have no frame " +
				"interval, so they are not measured here. Timecourse measures those.",
				"",
				"Results saved in a _Measurement - Puncta_Channel<n> T folder in _FluoroMAP Results, or _Measurement - Puncta_Channel<n> T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Puncta_<channel> T/"
		},

		{
			id: "m-mitomorph3d",
			measure: "mito",
			data: "z",
			label: "Mitochondrial morphology 3D",
			file: "2 Measurement routines/Morphology/Mitochondrial morphology 3D/MitoMorphology3D Measurement.ijm",
			record: "Mitochondrial morphology 3D",
			next: "link-single",
			blurb: "Mitochondrial network through the whole z stack",
			detail: [
				"Finds the mitochondria in 3D with Mitochondrial morphology's steps, then builds a 3D skeleton. It measures the length, " +
				"ends, junctions and width of the network through each selection's whole depth, without a projection that would merge layers.",
				"",
				"Reads the 3D selections saved when Save full z stacks is On. Use confocal or deconvolved stacks only. On a " +
				"widefield stack, much of the depth you measure is the microscope's blur.",
				"",
				"Smart settings shows two selections in 3D, with a different setting in each column. Click the column " +
				"that looks best. Render in 3D opens it in a window to turn, and a button shows the planes.",
				"",
				"The settings are the 2D program's, plus the in-plane ridge and the axial blur ratio. Volumes include " +
				"the microscope's blur in z, so compare them only between selections imaged with the " +
				"same settings. Columns end in _3D and join the 2D Mitochondrial morphology file by selection.",
				"",
				"Results saved in the _Measurement - Mitochondria 3D folder in _FluoroMAP Results, or _Measurement - Mitochondria 3D-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Mitochondria 3D/"
		},

		{
			id: "m-mitomorph3dt",
			measure: "mito",
			data: "zt",
			label: "Mitochondrial morphology 3D T",
			file: "2 Measurement routines/Morphology/Mitochondrial morphology 3D/MitoMorphology3D T Measurement.ijm",
			record: "Mitochondrial morphology 3D T",
			next: "link-single",
			blurb: "Mitochondrial network in 3D, on every frame",
			detail: [
				"Measures the network through each selection's whole z stack on every frame of a time series, inside the selection's outline, as Mitochondrial morphology 3D does. Each readout " +
				"is then summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"Every frame uses the same settings. The thresholds are relative to that frame's own brightest mitochondria, so mitochondria are still found as a series fades. " +
				"You tune the settings in Mitochondrial morphology 3D's windows, on frames taken from the series.",
				"",
				"One mask for every frame, chosen on the first window, finds the mitochondria once on each series' mean over time and saves them as Mitochondrial_Mask_Fixed on every plane and frame. Use it to measure intensity in a region that stays put. This option measures nothing itself.",
				"",
				"Per object also writes a row per mitochondrion and frame. Mitochondria are numbered on each frame alone, not followed from frame to frame, " +
				"and the analysis apps cannot read that file.",
				"",
				"Reads the time series with z saved when Save full z stacks is On. Use confocal or deconvolved stacks only. A selection " +
				"too large for ImageJ's memory is skipped and listed when the run ends. Series merged from separate files have no frame interval, so they are not measured.",
				"",
				"Columns end in _3D.",
				"",
				"Results saved in the _Measurement - Mitochondria 3D T folder in _FluoroMAP Results, or _Measurement - Mitochondria 3D T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Mitochondria 3D T/"
		},

		{
			id: "m-intensity3d",
			measure: "intensity",
			data: "z",
			label: "Intensity 3D",
			file: "2 Measurement routines/Intensity/Intensity 3D Measurement.ijm",
			record: "Intensity 3D",
			next: "link-single",
			blurb: "Mean intensity through every plane of each selection",
			detail: [
				"The intensity inside each selection's outline, through every plane: its mean, " +
				"median, summed intensity and spread, and the volume.",
				"",
				"Reads the 3D selections saved when Save full z stacks is On. Empty planes above and below the cell are included, so compare only " +
				"selections imaged with the same settings over the same z range.",
				"",
				"Every readout can also be measured inside and outside a mask with z planes saved by another measurement. " +
				"In a mask of several objects, Per object also measures each object on its own, in a file the analysis apps cannot read.",
				"",
				"Results saved in the _Measurement - Intensity 3D folder in _FluoroMAP Results, or _Measurement - Intensity 3D-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Intensity 3D/"
		},

		{
			id: "m-intensity3dt",
			measure: "intensity",
			data: "zt",
			label: "Intensity 3D T",
			file: "2 Measurement routines/Intensity/Intensity 3D T Measurement.ijm",
			record: "Intensity 3D T",
			next: "link-single",
			blurb: "Intensity through every plane, on every frame",
			detail: [
				"Measures Intensity 3D's readouts through each selection's whole z stack on every frame of a time series, inside the selection's outline. Each readout is " +
				"then summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"With Measure over time by set to Kinetics, it gives Timecourse's readouts instead, from each frame's mean through the z stack: F0, the peak and its " +
				"timing, the decay, spikes, drift and fading.",
				"",
				"Each frame's field background, taken from its own z stack, can be subtracted. Every readout can also be measured inside and outside a mask with planes and frames saved by another measurement.",
				"",
				"In a mask of several objects, Per object also writes a row per object, frame and channel. Objects are numbered on each frame as that frame's mask numbers them, " +
				"not followed from frame to frame, and the analysis apps cannot read that file.",
				"",
				"Reads the time series with z saved when Save full z stacks is On. A selection too large for ImageJ's memory is skipped and listed when the run ends. " +
				"Series merged from separate files have no frame interval, so they are not measured.",
				"",
				"Columns end in _3D.",
				"",
				"Results saved in the _Measurement - Intensity 3D T folder in _FluoroMAP Results, or _Measurement - Intensity 3D T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Intensity 3D T/"
		},

		{
			id: "m-dispersion3d",
			measure: "dispersion",
			data: "z",
			label: "Dispersion 3D",
			file: "2 Measurement routines/Subcellular distribution/Dispersion/Dispersion 3D Measurement.ijm",
			record: "Dispersion 3D",
			next: "link-single",
			blurb: "How evenly a signal spreads through the z stack",
			detail: [
				"Dispersion through each selection's whole depth, inside the selection's outline on every plane: the " +
				"Gini coefficient, the coefficient of variation and the share of the volume holding half the signal.",
				"",
				"Reads the 3D selections saved when Save full z stacks is On. Empty planes above and below " +
				"the cell are included, so compare only selections imaged with the same settings over the same z range. Do " +
				"not compare with the 2D Dispersion.",
				"",
				"Every readout can also be measured inside and outside a mask with z planes saved by another measurement.",
				"",
				"Results saved in the _Measurement - Dispersion 3D folder in _FluoroMAP Results, or _Measurement - Dispersion 3D-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Dispersion 3D/"
		},

		{
			id: "m-dispersiont",
			measure: "dispersion",
			data: "t",
			label: "Dispersion T",
			file: "2 Measurement routines/Subcellular distribution/Dispersion/Dispersion T Measurement.ijm",
			record: "Dispersion T",
			next: "link-single",
			blurb: "How evenly a signal spreads, frame by frame",
			detail: [
				"Dispersion on every frame of a time series, inside the selection's outline: the Gini coefficient, the " +
				"coefficient of variation and the share of the area holding half the signal. Each readout is then summarized over " +
				"time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"Reads the time series in Timecourse Selections/. Series merged from separate files have no frame interval, so " +
				"they are not measured here. Timecourse measures those.",
				"",
				"Every readout can also be measured inside and outside a mask with frames saved by another measurement. Time " +
				"traces also saves each frame's values in a file of its own, which the analysis apps cannot read.",
				"",
				"Results saved in the _Measurement - Dispersion T folder in _FluoroMAP Results, or _Measurement - Dispersion T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Dispersion T/"
		},

		{
			id: "m-dispersion3dt",
			measure: "dispersion",
			data: "zt",
			label: "Dispersion 3D T",
			file: "2 Measurement routines/Subcellular distribution/Dispersion/Dispersion 3D T Measurement.ijm",
			record: "Dispersion 3D T",
			next: "link-single",
			blurb: "How evenly a signal spreads in z, frame by frame",
			detail: [
				"Dispersion 3D's readouts through each selection's whole z stack on every frame of a time series, inside the selection's outline: the Gini coefficient, " +
				"the coefficient of variation and the share of the volume holding half the signal. Each readout is then " +
				"summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"The outline is measured on every plane. Empty planes above and below the cell are included, so compare only selections imaged with the same settings over the same z range.",
				"",
				"Each frame's field background, taken from its own z stack, can be subtracted. Every readout can also be measured inside and outside a mask with planes and frames saved by another measurement.",
				"",
				"Reads the time series with z saved when Save full z stacks is On. A selection too large for ImageJ's memory is skipped and listed when the run ends. " +
				"Series merged from separate files have no frame interval, so they are not measured.",
				"",
				"Columns end in _3D.",
				"",
				"Results saved in the _Measurement - Dispersion 3D T folder in _FluoroMAP Results, or _Measurement - Dispersion 3D T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Dispersion 3D T/"
		},

		{
			id: "m-coloc3d",
			measure: "coloc",
			data: "z",
			label: "Colocalization 3D",
			file: "2 Measurement routines/Colocalization/Colocalization 3D Measurement.ijm",
			record: "Colocalization 3D",
			next: "link-single",
			blurb: "Pearson's and Manders' coefficients over every plane",
			detail: [
				"Pearson's correlation and Manders' coefficients between every pair of channels you " +
				"tick, inside the selection's outline on every plane.",
				"",
				"Manders' coefficients count each channel's voxels above its threshold. For each channel the threshold is either Costes', found separately " +
				"for each selection and each pair of channels, or a mask with z planes saved by another measurement.",
				"",
				"The fraction of a channel's volume colocalized is how far the two masks overlap, without counting intensity. Subtract background " +
				"takes off each channel's own background when the fraction of its intensity colocalized is worked out. It changes no other readout, and the voxels that count stay the same.",
				"",
				"Every readout can also be measured inside and outside a mask with z planes saved by another measurement, each part on its own. " +
				"That mask cannot also be a channel's threshold.",
				"",
				"Reads the 3D selections saved when Save full z stacks is On. Light is blurred more in z than across the plane, and " +
				"channels can be at different depths, so compare only selections imaged with the same settings. Do not compare with the 2D program.",
				"",
				"Results saved in the _Measurement - Colocalization 3D folder in _FluoroMAP Results, or one named for the masks used"
			],
			result: "_Measurement - Colocalization 3D/"
		},

		{
			id: "m-coloct",
			measure: "coloc",
			data: "t",
			label: "Colocalization T",
			file: "2 Measurement routines/Colocalization/Colocalization T Measurement.ijm",
			record: "Colocalization T",
			next: "link-single",
			blurb: "Pearson's and Manders' coefficients on every frame",
			detail: [
				"Pearson's correlation and Manders' coefficients between every pair of channels you tick, on every frame of each " +
				"time series, inside the selection's outline. Each readout is then summarized over time, and you tick which " +
				"summaries to save, such as the mean and slope.",
				"",
				"Manders' coefficients count each channel's pixels above its threshold. For each channel the threshold is either Costes', found " +
				"separately for each selection, pair of channels and frame, or a mask with frames saved by another measurement.",
				"",
				"The fraction of a channel's area colocalized is how far the two masks overlap, without counting intensity. Subtract field " +
				"background takes off each channel's own background on each frame when the fraction of its intensity colocalized is worked out. It changes no other readout, and the pixels that count stay the same.",
				"",
				"Every readout can also be measured inside and outside a mask with frames saved by another measurement, frame by frame, each part on its own. " +
				"That mask cannot also be a channel's threshold.",
				"",
				"Reads the time series saved for images with frames. Series merged from separate files have no frame " +
				"interval, so they are not measured here. Timecourse measures those.",
				"",
				"Results saved in the _Measurement - Colocalization T folder in _FluoroMAP Results, or one named for the masks used"
			],
			result: "_Measurement - Colocalization T/"
		},

		{
			id: "m-coloc3dt",
			measure: "coloc",
			data: "zt",
			label: "Colocalization 3D T",
			file: "2 Measurement routines/Colocalization/Colocalization 3D T Measurement.ijm",
			record: "Colocalization 3D T",
			next: "link-single",
			blurb: "Pearson's and Manders' coefficients in z, over time",
			detail: [
				"Pearson's correlation and Manders' coefficients between every pair of channels you tick, on every frame of a time series with z, inside the selection's outline on " +
				"every plane. Each readout is then summarized over time, and you tick which summaries to save, such as the mean and slope.",
				"",
				"Manders' coefficients count each channel's voxels above its threshold. For each channel the threshold is either Costes', found separately for each " +
				"selection, pair of channels and frame, or a mask with z planes and frames saved by another measurement.",
				"",
				"The fraction of a channel's volume colocalized is how far the two masks overlap, without counting intensity. Subtract background " +
				"takes off each channel's own background on each frame when the fraction of its intensity colocalized is worked out. It changes no other readout, and the voxels that count stay the same.",
				"",
				"Every readout can also be measured inside and outside a mask with z planes and frames saved by another measurement, each part on its own. " +
				"That mask cannot also be a channel's threshold.",
				"",
				"Reads the time series with z saved when Save full z stacks is On. A selection too large for ImageJ's memory is skipped and listed when the run ends. " +
				"Series merged from separate files have no frame interval, so they are not measured.",
				"",
				"Columns end in _3D.",
				"",
				"Results saved in the _Measurement - Colocalization 3D T folder in _FluoroMAP Results, or one named for the masks used"
			],
			result: "_Measurement - Colocalization 3D T/"
		},

		// Always measured in a mask with frames, so its folder always carries the
		// mask's name (_Measurement - Object_Tracking-<mask>). result names the
		// plain folder, as every measurement's does, which a masked run adds to
		{
			id: "m-trackingt",
			measure: "tracking",
			data: "t",
			label: "Object tracking",
			file: "2 Measurement routines/Object tracking/ObjectTracking T Measurement.ijm",
			record: "Object tracking",
			next: "link-single",
			blurb: "Objects followed from frame to frame",
			detail: [
				"Links the objects a T thresholding program saved for each selection (Puncta count T, Other structure T, Mitochondrial morphology T, Mitochondrial morphology T (Nellie), or Many nuclei T) from frame to frame: " +
				"by nearest object, by predicted motion along a neurite, or by overlap. A track is one object between fissions, fusions and divisions.",
				"",
				"One row per selection: tracks followed, the median speed of the moving tracks, the motile fraction, and fission and fusion per minute or divisions. A " +
				"row per track and event, or per object per frame, can also be saved, in files the analysis apps cannot read. Cell " +
				"Tracking Challenge files and a TrackMate file for TrackMate and CellTracksColab each have their own box to tick.",
				"",
				"Series merged from separate files have no frame interval, so they are not measured.",
				"",
				"Results saved in the _Measurement - Object_Tracking-<mask> folder in _FluoroMAP Results"
			],
			result: "_Measurement - Object_Tracking/"
		},

		{
			id: "m-tracking3dt",
			measure: "tracking",
			data: "zt",
			label: "Object tracking 3D T",
			file: "2 Measurement routines/Object tracking/ObjectTracking 3D T Measurement.ijm",
			record: "Object tracking 3D T",
			next: "link-single",
			blurb: "Objects followed from frame to frame through z",
			detail: [
				"Links the objects a Z-stacks + T-series thresholding program saved for each selection " +
				"(Puncta count 3D T, Other structure 3D T, Mitochondrial morphology 3D T, Mitochondrial morphology 3D T (Nellie), or Many nuclei 3D T) from frame to frame through z: " +
				"by nearest object, by predicted motion, or by overlap. A track is one object between fissions and fusions.",
				"",
				"Object tracking's readouts and files, worked out in x, y and z. Each value column ends in _3D.",
				"",
				"Reads the time series with z saved when Save full z stacks is On. A selection too large for ImageJ's memory is skipped and listed when the run ends. " +
				"Series merged from separate files have no frame interval, so they are not measured.",
				"",
				"Results saved in the _Measurement - Object_Tracking 3D T-<mask> folder in _FluoroMAP Results"
			],
			result: "_Measurement - Object_Tracking 3D T/"
		},

		{
			id: "m-timecourse",
			measure: "intensity",
			data: "t",
			label: "Timecourse",
			file: "2 Measurement routines/Timecourse/Timecourse Measurement.ijm",
			record: "Timecourse",
			next: "link-single",
			blurb: "Response size, timing, events and drift over time",
			detail: [
				"Measures how each selection's brightness changes over time, such as a calcium transient, a slow accumulation, a bleaching decay or an oscillation. " +
				"Each selection gets one row per channel.",
				"It reads only the time series that Segmentation and Draw ROIs save for images with frames.",
				"## Readouts",
				"Tick the ones you want, and each becomes a column:",
				"- **Size and timing of the response**: F0, peak, time to peak, area under the curve, rise slope, decay time constant and plateau",
				"- **Repeated spikes or oscillations**: how many, how often, how far apart, how big, and the share of the recording spent above threshold",
				"- **Drift across the recording**: slope, start and end brightness, end minus start, and the share of steps going up",
				"- **Signal quality**: SD, CV, signal to noise, baseline noise and range over F0",
				"- **Fading**: how fast the sample faded from the imaging",
				"End minus start is the least reliable, because a response that came back to baseline and a cell that never responded give the same value.",
				"Use the signal quality readouts to judge the rest of a row. A peak of 0.2 is a clear response on a trace with a baseline noise of 0.01, and means " +
				"nothing on a trace with a baseline noise of 0.2.",
				"## Time",
				"First decide how time is counted. In seconds, a wrong frame interval makes every time, rate, slope and area under the curve wrong. In frame numbers, " +
				"those readouts are counted in frames and named for it, such as Decay_Tau_frames. Choose frame numbers when the speed of the change does not matter to " +
				"you.",
				"## F0",
				"F0 is the average of the first frames of each trace. You say how many in the window.",
				"## The outline",
				"Every frame is measured inside the same outline, the selection's own. An outline redrawn on each frame would grow as the object brightens and take in " +
				"dim pixels at its edge, which would hide part of the response.",
				"A cell that moved has a much larger area than its neighbors, because its outline covers everywhere it went, and its intensity is lowered by the " +
				"background it moved over. The mask area is on every row, so you can check.",
				"## Photobleaching",
				"Every frame bleaches the sample a little, so late frames are dimmer than early ones from the imaging alone. The condition imaged for longer loses " +
				"more, which can look like a biological effect.",
				"The best correction is a structural channel that does not respond. Fitting the trace itself is also offered, but only for traces that mostly decline, " +
				"because a fit to a responding trace removes the response. Check the Bleach_Corrected column, and do not pool corrected and uncorrected measurements.",
				"## Series merged from separate files",
				"These have no frame interval, even when the files were ordered by when they were acquired, so they get a results file of their own. Each selection has " +
				"one brightness per acquisition and its change from the first, in columns Acq1, Acq2 and so on.",
				"## Files",
				"Time traces saves the curve behind each row in a file of its own. In a mask of several objects, Per object saves a row per object, frame and channel, " +
				"numbered on each frame and not followed from frame to frame. The analysis apps cannot read either file.",
				"Results saved in the _Measurement - Intensity T folder in _FluoroMAP Results, merged series in a second file beside them"
			],
			result: "_Measurement - Intensity T/"
		},

		{
			id: "m-frap",
			measure: "frap",
			data: "t",
			label: "FRAP / FDAP",
			file: "2 Measurement routines/FRAP/FRAP Measurement.ijm",
			record: "FRAP and FDAP",
			next: "link-single",
			blurb: "Half-times after photobleaching or photoactivation",
			detail: [
				"Measures how fast fluorescence returns to a photobleached region (FRAP), or how fast it leaves a photoactivated or photoconverted one (FDAP). Each " +
				"channel you measure gets its own row and its own fit.",
				"## Which experiments",
				"It runs only on FRAP and FDAP experiments set up in Hand-drawn segmentation, by choosing a region shape at the start of Image processing. On any other " +
				"experiment it stops and says why. Thresholded segmentation cuts single objects out of each field, which would lose both the background and the region " +
				"that was not excited.",
				"Series merged from separate files cannot be measured. They have no frame interval, and a recovery or a decay needs one.",
				"## The excited region",
				"You do not draw it. It is found from the frames just before and after the excitation, which differ only where the laser went, and is placed at the " +
				"fixed size you set. Half-time scales with the square of the region's radius, so a slightly larger circle on the treated cells alone would give a " +
				"difference with no biological cause.",
				"## The fit",
				"A bad fit gives a wrong half-time that can look reasonable. Tick R squared and Converged, and check them before you use a row. Set Output to Time " +
				"traces to save the curves, in _FRAP Traces.csv, and check a half-time against the curve it came from.",
				"A channel that was not excited gets NaN instead of a half-time. Photoconversion needs no extra setting: the green channel drops and is fitted as a " +
				"recovery, and the red rises and is fitted as a decay.",
				"No diffusion coefficient is reported. Working one out needs accurate bleach geometry and a shape factor, and getting either wrong gives a wrong number " +
				"that still looks reasonable.",
				"Every readout can also be fitted inside and outside a mask with frames saved by another measurement, on the part of each excited region it covers.",
				"Results saved in the _Measurement - FRAP folder in _FluoroMAP Results, or _Measurement - FRAP-<mask> when measured in a saved mask"
			],
			result: "_Measurement - FRAP/"
		}


		]
	},

	// =====================================================================
	// EXTERNAL PROGRAMS: measurements and programs that come
	// from outside FluoroMAP, not on the home screen. Measurement selection's
	// dark bar opens this screen (barOf), on the type of data that screen is
	// showing. Drawn as Measurement selection is: the same types of data,
	// and a card per measure on every type.
	// The CellProfiler 3D program is standalone, and so are
	// its T-series and Z-stacks + T-series twins, so the
	// colocalization example is Single slice's alone.
	{
		id: "external-programs",
		label: "External programs",
		barOf: "measurement",
		branch: null,
		ordered: false,
		note: "Choose your type of data, then a program from outside FluoroMAP. Their results upload to Measurement processing",
		dataTypes: FLUOROMAP_DATA_TYPES,

		// cp_measure runs on every type of data, one
		// program per type in the entries below
		measures: [
			// Nellie (Lefebvre et al. 2025) finds the mitochondria, at its own
			// defaults, and Mitochondria's code measures them: a measure
			// of its own
			{ id: "nellie", label: "Mitochondria (Nellie)", section: "Thresholding measurements",
			  blurb: "The mitochondria Nellie finds in each selection",
			  planned: [] },
			{ id: "cpmeasure", label: "cp_measure", section: "Non-thresholding measurements",
			  blurb: "CellProfiler's object measurements, run in FluoroMAP",
			  planned: [] },
			{ id: "cellprofiler", label: "CellProfiler compatibility", section: "CellProfiler",
			  blurb: "Selections saved in a form CellProfiler can read",
			  planned: [] },
			{ id: "cellprofiler-coloc", label: "2D colocalization example", section: "CellProfiler",
			  blurb: "A colocalization pipeline to run in CellProfiler",
			  needs: "Needs CellProfiler",
			  planned: [] }
		],
		info: [
			"Measurements and programs that come from outside FluoroMAP, chosen by your type of data as on Measurement selection. " +
			"The screen opens on the type Measurement selection was showing",
			"",
			"In Mitochondria (Nellie), Nellie (Lefebvre et al. 2025) finds the mitochondria in each selection, and the Mitochondria program's code measures " +
			"them. Its first run installs Nellie, about 140 MB from the internet, once",
			"",
			"cp_measure measures each selection with CellProfiler's measurement code, run as a Python library inside FluoroMAP, so CellProfiler is not needed. " +
			"It is installed the first time it runs, about 109 MB from the internet, once. It runs on every type of data",
			"",
			"The CellProfiler compatibility programs, one for each type of data, save each selection's channels, and its outline as a mask, " +
			"in a form CellProfiler or other software can read. They measure nothing themselves",
			"",
			"The 2D colocalization example opens CellProfiler to measure colocalization on the Single slice files. There is no pipeline for the other types. " +
			"CellProfiler is a separate, free download. Its results can be uploaded to Measurement processing"
		],

		// THE ENTRIES ARE THE PROGRAMS, one per measure and type of data, as on
		// Measurement selection
		entries: [

		{
			id: "m-nellie",
			measure: "nellie",
			data: "single",
			label: "Mitochondrial morphology (Nellie)",
			file: "2 Measurement routines/Morphology/Mitochondrial morphology (Nellie)/NellieMorphology Measurement.ijm",
			record: "Mitochondrial morphology (Nellie)",
			next: "link-single",
			blurb: "The mitochondria Nellie finds in each selection",
			detail: [
				"Nellie (Lefebvre et al. 2025, Nature Methods) finds each selection's mitochondria, at its own defaults, with " +
				"nothing to tune. Mitochondria's own code then measures them, so the readouts mean the same in both programs, " +
				"which differ only in which pixels are mitochondria.",
				"",
				"The first run installs Nellie, about 140 MB from the internet, once.",
				"",
				"There is one window. Press the mitochondrial channel, and the selection beside it shows that channel. Then tick " +
				"the readouts, each with its Total, In mask and Outside mask boxes, and press Measure or Save masks only. Columns " +
				"start with Nellie_, so their names differ from Mitochondria's in the apps.",
				"",
				"FluoroMAP changes Nellie only at the outline. Its filter levels and its threshold are taken over the selection's own " +
				"pixels, and its objects are made inside the outline, so a neighbor's mitochondria are never counted. Nellie " +
				"joins dots closer than its smoothing scale into short chains, so on a fragmented cell it reads less fragmented " +
				"than Mitochondria does.",
				"",
				"Results saved in the _Measurement - Nellie folder in _FluoroMAP Results, or _Measurement - Nellie-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Nellie/"
		},

		{
			id: "m-nellie3d",
			measure: "nellie",
			data: "z",
			label: "Mitochondrial morphology 3D (Nellie)",
			file: "2 Measurement routines/Morphology/Mitochondrial morphology 3D (Nellie)/NellieMorphology3D Measurement.ijm",
			record: "Mitochondrial morphology 3D (Nellie)",
			next: "link-single",
			blurb: "Mitochondria Nellie finds through the z stack",
			detail: [
				"Nellie (Lefebvre et al. 2025, Nature Methods) finds each selection's mitochondria in 3D, at " +
				"its own defaults, with nothing to tune. Mitochondrial morphology 3D's own code then " +
				"measures them, so the readouts mean the same in both programs.",
				"",
				"Reads the 3D selections saved when Save full z stacks is On. Use confocal or deconvolved stacks only. " +
				"On a widefield stack, much of the depth you measure is the microscope's blur. Nellie's paper checked 3D on light-sheet " +
				"and Allen Cell data.",
				"",
				"The first run installs Nellie, about 140 MB from the internet, once. There is one window: choose the channel and the " +
				"readouts, then press Measure or Save masks only. Columns start with Nellie_ and end in _3D. Volumes include the " +
				"microscope's blur in z, so compare them only between selections imaged with the same settings.",
				"",
				"Results saved in the _Measurement - Nellie 3D folder in _FluoroMAP Results, or _Measurement - Nellie 3D-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Nellie 3D/"
		},

		{
			id: "m-nelliet",
			measure: "nellie",
			data: "t",
			label: "Mitochondrial morphology T (Nellie)",
			file: "2 Measurement routines/Morphology/Mitochondrial morphology (Nellie)/NellieMorphology T Measurement.ijm",
			record: "Mitochondrial morphology T (Nellie)",
			next: "link-single",
			blurb: "Mitochondria Nellie finds, frame by frame",
			detail: [
				"Nellie (Lefebvre et al. 2025, Nature Methods) finds each time series' mitochondria on every frame, " +
				"inside the selection's outline, at its own defaults, with nothing to tune. Mitochondrial morphology's own code measures each frame. " +
				"Each readout is then summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"Nellie's motility readouts, how fast the mitochondria move, are offered too. If a series was not drift corrected, they " +
				"include the stage's drift, and the end-of-run window says so. Nellie's threshold can change as a series fades, so " +
				"each row shows how much its selection faded.",
				"",
				"Per object also writes a row per mitochondrion and frame, numbered on each frame alone, and the analysis apps cannot read that file.",
				"",
				"One mask for every frame, chosen in the window, has Nellie find the mitochondria once on each series' mean over time and saves them as Nellie_Mitochondrial_Mask_Fixed on every frame. Use it to measure intensity in a region that stays put. This option measures nothing itself.",
				"",
				"Reads the time series saved for images with frames. Series merged from separate files have no frame " +
				"interval, so they are not measured. The mask is saved as Nellie_Mitochondrial_Mask with a plane for every frame.",
				"",
				"The first run installs Nellie, about 140 MB from the internet, once. Columns start with Nellie_.",
				"",
				"Results saved in the _Measurement - Nellie T folder in _FluoroMAP Results, or _Measurement - Nellie T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Nellie T/"
		},

		{
			id: "m-nellie3dt",
			measure: "nellie",
			data: "zt",
			label: "Mitochondrial morphology 3D T (Nellie)",
			file: "2 Measurement routines/Morphology/Mitochondrial morphology 3D (Nellie)/NellieMorphology3D T Measurement.ijm",
			record: "Mitochondrial morphology 3D T (Nellie)",
			next: "link-single",
			blurb: "Mitochondria Nellie finds in 3D, on every frame",
			detail: [
				"Nellie (Lefebvre et al. 2025, Nature Methods) finds each selection's mitochondria in 3D on every frame of a time series, at its own defaults, with nothing to tune. Mitochondrial " +
				"morphology 3D's own code measures each frame. Each readout is then summarized over time, and you tick " +
				"which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"Nellie's threshold does not drop evenly with the signal, so on a fading series a readout can change from brightness alone. Each row shows how much its series faded.",
				"",
				"Nellie's motility readouts, how fast the mitochondria move through x, y and z, are offered too, from Nellie's own tracking " +
				"in 3D. If a series was not drift corrected, they include the stage's drift, and the end-of-run window says " +
				"so. Drift is corrected in x and y, not z.",
				"",
				"Per object also writes a row per mitochondrion and frame, numbered on each frame alone, and the analysis apps cannot read that file.",
				"",
				"One mask for every frame, chosen in the window, has Nellie find the mitochondria once on each series' mean over time and saves them as Nellie_Mitochondrial_Mask_Fixed on every plane and frame. Use it to measure intensity in a region that stays put. This option measures nothing itself.",
				"",
				"The first run installs Nellie, about 140 MB from the internet, once. There is one window: choose the channel and the readouts, then press Measure or Save masks " +
				"only. Reads the time series with z saved when Save full z stacks is On. Columns start with Nellie_ and end in _3D.",
				"",
				"Results saved in the _Measurement - Nellie 3D T folder in _FluoroMAP Results, or _Measurement - Nellie 3D T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - Nellie 3D T/"
		},

		// cp_measure (Munoz et al. 2025), CellProfiler's measurement code as a
		// Python library, run through Appose by CpMeasure.groovy: an
		// External programs measurement on every type of data
		{
			id: "m-cpmeasure",
			measure: "cpmeasure",
			data: "single",
			label: "cp_measure",
			file: "2 Measurement routines/cp_measure/CpMeasure Measurement.ijm",
			record: "cp_measure",
			next: "link-single",
			blurb: "CellProfiler's measurements of each selection",
			detail: [
				"cp_measure 0.4.0 (Mu\u00f1oz et al. 2025) is CellProfiler's measurement code as a Python library. " +
				"It measures each selection in every family you tick, at its own defaults, with nothing to tune, so CellProfiler is not needed.",
				"",
				"The first run installs cp_measure, about 109 MB from the internet, once.",
				"",
				"There is one window. Press each channel to measure (Correlation needs two), then tick the families to measure. The nine families are under two headings, Intensity and Shape, each with its Total, In mask " +
				"and Outside mask boxes. None is ticked to start. Select all ticks every family offered, a heading ticks the families under it, and a family's name ticks its own " +
				"boxes. Each family writes every feature cp_measure gives, with sizes in microns and intensities in the image's own " +
				"counts. Per object measures each object of a saved mask on its own row.",
				"",
				"Columns start with CPM_ and keep cp_measure's feature names, with underscores between the words, so you can look each one up in CellProfiler's documentation.",
				"",
				"Results saved in the _Measurement - cp_measure folder in _FluoroMAP Results, or _Measurement - cp_measure-<mask> when measured in a saved mask"
			],
			result: "_Measurement - cp_measure/"
		},

		{
			id: "m-cpmeasure3d",
			measure: "cpmeasure",
			data: "z",
			label: "cp_measure 3D",
			file: "2 Measurement routines/cp_measure/CpMeasure 3D Measurement.ijm",
			record: "cp_measure 3D",
			next: "link-single",
			blurb: "CellProfiler's measurements through the z stack",
			detail: [
				"cp_measure 0.4.0 measures each 3D selection through its whole z stack, in 3D, with CellProfiler's measurement code, at its own defaults.",
				"",
				"Reads the 3D selections saved when Save full z stacks is On. Intensity, Size and shape, Texture, Granularity and Correlation measure the " +
				"stack. Zernike shape, Feret and the two radial families are grayed: cp_measure measures them on a single plane only.",
				"",
				"The first run installs cp_measure, about 109 MB, once, shared with the Single slice program. Columns start with CPM_ and end in _3D.",
				"",
				"Results saved in the _Measurement - cp_measure 3D folder in _FluoroMAP Results, or _Measurement - cp_measure 3D-<mask> when measured in a saved mask"
			],
			result: "_Measurement - cp_measure 3D/"
		},

		{
			id: "m-cpmeasuret",
			measure: "cpmeasure",
			data: "t",
			label: "cp_measure T",
			file: "2 Measurement routines/cp_measure/CpMeasure T Measurement.ijm",
			record: "cp_measure T",
			next: "link-single",
			blurb: "CellProfiler's measurements on every frame",
			detail: [
				"cp_measure 0.4.0 measures each time series on every frame, inside the selection's outline, with CellProfiler's measurement code at its own defaults. Each feature is " +
				"then summarized over time, and you tick which summaries to save (mean, SD, lowest, highest, first, last, change, slope).",
				"",
				"Every feature is a column for each summary and part ticked, so a row can hold hundreds of columns. The window says how many features each family gives.",
				"",
				"Reads the time series saved for images with frames. Series merged from separate files have no frame interval, so they are not " +
				"measured. Time traces writes every frame, and Per object a row per object and frame, numbered on each frame alone. The analysis apps cannot read those files.",
				"",
				"The first run installs cp_measure, about 109 MB, once, shared with the other cp_measure programs. Columns start with CPM_.",
				"",
				"Results saved in the _Measurement - cp_measure T folder in _FluoroMAP Results, or _Measurement - cp_measure T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - cp_measure T/"
		},

		{
			id: "m-cpmeasure3dt",
			measure: "cpmeasure",
			data: "zt",
			label: "cp_measure 3D T",
			file: "2 Measurement routines/cp_measure/CpMeasure 3D T Measurement.ijm",
			record: "cp_measure 3D T",
			next: "link-single",
			blurb: "CellProfiler's measurements in 3D, on every frame",
			detail: [
				"cp_measure 0.4.0 measures each selection's z stack in 3D on every frame of a time series, with CellProfiler's measurement code at its own defaults. Each feature " +
				"is then summarized over time, and you tick which summaries to save.",
				"",
				"Reads the time series with z saved when Save full z stacks is On. Intensity, Size and shape, Texture, Granularity and Correlation measure " +
				"the stack. Zernike shape, Feret and the two radial families are grayed: cp_measure measures them on a single plane only.",
				"",
				"On a z stack Size and shape and Granularity take a second or more a frame, so a run can take many minutes. The status line shows the time left. A selection " +
				"too large for ImageJ's memory is skipped and listed when the run ends.",
				"",
				"The first run installs cp_measure, about 109 MB, once. Columns start with CPM_ and end in _3D.",
				"",
				"Results saved in the _Measurement - cp_measure 3D T folder in _FluoroMAP Results, or _Measurement - cp_measure 3D T-<mask> when measured in a saved mask"
			],
			result: "_Measurement - cp_measure 3D T/"
		},

		{
			id: "m-cellprofiler",
			measure: "cellprofiler",
			data: "single",
			label: "CellProfiler compatibility program",
			staged: true,
			file: "2 Measurement routines/Colocalization/CellProfiler compatibility macro.ijm",
			record: "CellProfiler compatibility export",
			next: "m-coloc-pipeline",
			blurb: "Saves each selection's channels and its outline mask",
			detail: [
				"Saves each selection's channels, and its outline as a mask, for CellProfiler or other software",
				"",
				"Run this before the 2D colocalization example, the card beside it. " +
				"FluoroMAP measures colocalization itself, with Colocalization on Measurement selection",
				"",
				"CellProfiler cannot read ImageJ outlines, so each one is saved as a black and white mask",
				"",
				"Each condition gets a CellProfiler Images folder in _FluoroMAP Results, with one mask per selection and one image per channel in use",
				"",
				"If your microscope has a rotating filter turret, align the channels in Setup first. An offset of a few pixels changes the colocalization readouts"
			],
			result: "<condition>/CellProfiler Images/"
		},

		// The 2D CellProfiler export's 3D twin, a program of its own: no next,
		// because nothing in FluoroMAP reads what it writes
		{
			id: "m-cellprofiler3d",
			measure: "cellprofiler",
			data: "z",
			label: "CellProfiler compatibility program 3D",
			staged: true,
			file: "2 Measurement routines/Colocalization/CellProfiler compatibility macro 3D.ijm",
			record: "CellProfiler compatibility export 3D",
			blurb: "Saves each selection's z stacks and its outline mask",
			detail: [
				"Saves each selection's z stack per channel, and its outline as a mask on every plane",
				"",
				"The 3D version of the CellProfiler compatibility program, for measuring each selection in 3D in other software. " +
				"No FluoroMAP step uses these files, and there is no CellProfiler pipeline for them.",
				"",
				"Reads the 3D selections saved when Save full z stacks is On. For each selection it writes one z stack per " +
				"channel, every plane kept with its pixel size and voxel depth, and one mask stack with the outline filled on every plane.",
				"",
				"Each condition gets a 3D Colocalization Images folder. Files are named as in the 2D program. " +
				"In CellProfiler, set Process as 3D to Yes in NamesAndTypes.",
				"",
				"Offers to subtract the field background of each selection's z stack, which is the most common value outside all the outlines in its field, over every plane.",
				"",
				"The mask is the outline through the whole stack, so the planes above and below the cell are inside it. The files " +
				"for each selection take about three times the disk space of its 3D selection."
			],
			result: "<condition>/3D Colocalization Images/"
		},

		// The CellProfiler export's T-series twin, a program
		// of its own: no next, because nothing in FluoroMAP reads what it writes.
		// The frames stay one stack per channel, which CellProfiler 4.2.8 splits
		// into frames itself when its Metadata module reads the file headers
		{
			id: "m-cellprofilert",
			measure: "cellprofiler",
			data: "t",
			label: "CellProfiler compatibility program T",
			staged: true,
			file: "2 Measurement routines/Colocalization/CellProfiler compatibility macro T.ijm",
			record: "CellProfiler compatibility export T",
			blurb: "Saves each time series' channels and outline mask",
			detail: [
				"Saves each time series' channels with every frame kept, and its outline as a mask on every frame",
				"",
				"The CellProfiler compatibility program for time series, for measuring each selection over time in other software. No FluoroMAP " +
				"step uses these files, and there is no CellProfiler pipeline for them.",
				"",
				"Reads the time series saved for images with frames. For each selection it writes one time stack per channel, " +
				"every frame kept with its pixel size and frame interval, and one mask stack with the outline filled on every frame.",
				"",
				"Each condition gets a Timecourse Colocalization Images folder. Files are named as in the 2D program. " +
				"In CellProfiler, add Extract from image file headers to the Metadata module, so each frame is read as an image of its own. " +
				"Without it CellProfiler reads frame 1 alone.",
				"",
				"Offers to subtract each frame's field background, which is the most common value outside all the outlines in its field on that frame.",
				"",
				"Series merged from separate files are exported whole, and the settings say where each acquisition starts."
			],
			result: "<condition>/Timecourse Colocalization Images/"
		},

		// The Z-stacks + T-series twin, standalone as the 3D
		// one is. CellProfiler 4.2.8 reads a volume as one channel's z stack per
		// file, so each frame of each channel is a file of its own
		{
			id: "m-cellprofiler3dt",
			measure: "cellprofiler",
			data: "zt",
			label: "CellProfiler compatibility program 3D T",
			staged: true,
			file: "2 Measurement routines/Colocalization/CellProfiler compatibility macro 3D T.ijm",
			record: "CellProfiler compatibility export 3D T",
			blurb: "Saves each frame's z stacks and its outline mask",
			detail: [
				"Saves each selection's z stack per channel on every frame, one file a frame, and its outline as a mask on every plane",
				"",
				"The CellProfiler compatibility program for z stacks through time. No FluoroMAP " +
				"step uses these files, and there is no CellProfiler pipeline for them.",
				"",
				"CellProfiler reads a 3D image as one z stack per channel per file, so each channel gets a file for every frame, with the frame " +
				"in its name (T01, T02 and so on). The same mask z stack is used for every frame.",
				"",
				"Each condition gets a Timecourse 3D Colocalization Images folder. In CellProfiler, set Process as 3D to Yes in NamesAndTypes, " +
				"read the frame from the file name, and match the mask on the selection alone.",
				"",
				"Offers to subtract each frame's field background, which is the most common value outside all the outlines in its field on that frame, over every plane.",
				"",
				"A selection too large for ImageJ's memory is skipped and listed when the run ends. The files for each selection take about three times the disk space of the selection itself."
			],
			result: "<condition>/Timecourse 3D Colocalization Images/"
		},

		{
			id: "m-coloc-pipeline",
			measure: "cellprofiler-coloc",
			data: "single",
			label: "2D colocalization example",
			kind: "external",
			blurb: "Opens a CellProfiler pipeline. Read its Info first",
			detail: [
				"An example of FluoroMAP's selections measured in other software. FluoroMAP measures colocalization itself " +
				"with Colocalization on Measurement selection, with Manders' coefficients at Costes' threshold found inside each selection",
				"",
				"Run CellProfiler compatibility first, on the card beside this one",
				"CellProfiler is a free download",
				"",
				"",
				"Once the pipeline is open, proceed with the following steps to set up your measurement:",
				"1. The left toolbar indicates steps in the measurement pipeline. Click on 'Images'",
				"",
				"2. Drag the experiment's _FluoroMAP Results folder into the viewing area. Folders named 'CellProfiler Images' will be detected",
				"",
				"3. Click on the 'Metadata' tab and verify information is being read properly from data. 'Series' and 'Frame' will always be zero",
				"",
				"4. Click on the 'Names and Types' tab. Here is where you will define which channels are to be measured for colocalization. Channels 1 and 2 are configured by default",
				"",
				"5. Replace only the number of the channel you want changed in the two places its name is stated",
				"",
				"6. Select 'MeasureColocalization' tab. Select the two channels you want to compare and deselect any you don't",
				"",
				"7. Select 'ExportToSpreadsheet'",
				"",
				"8. Results are saved in the _FluoroMAP Results folder. Change 'Output file location' to save them somewhere else",
				"",
				"9. Click 'Press button to select measurements'",
				"",
				"10. Click the (+) next to 'Image' and ensure Metadata is checked",
				"",
				"11. Click the (+) next to 'SelectionMask' and check the readouts you want. Manders is highly recommended, and Correlation (Pearson R) is also a common readout.",
				"",
				"12. Click 'Analyze Images'. This can take a while on a large experiment"
			],
			// Searched in order. The first that exists wins; if none do, the launcher
			// names every path it tried rather than reporting a vague failure.
			program: {
				name: "CellProfiler",
				candidates: [
					"C:/Program Files/CellProfiler/CellProfiler.exe",
					"C:/Program Files (x86)/CellProfiler/CellProfiler.exe",
					"/Applications/CellProfiler.app/Contents/MacOS/cp",
					"/usr/local/bin/cellprofiler"
				],
				/* {project} and {results} are substituted by the launcher: the
				 * results root holds CellProfiler Images/ and the results CSVs.
				 *
				 * NO -c AND NO -r. Those two are what make CellProfiler run headless
				 * and start immediately; without them it opens its window with the
				 * project loaded, which is the whole point of this entry. -i and -o
				 * still preset the default input and output folders.
				 */
				args: ["-p", "{project}",
				       "-i", "{results}",
				       "-o", "{results}"],

				/* Launch and let go. CellProfiler outlives this call by design, so
				 * there is nothing to wait for and nothing to report an exit code on.
				 * inheritIO() matters more than it looks: a detached process whose
				 * output pipe nobody drains blocks forever once the buffer fills.
				 */
				detach: true
			},
			projectFile: "2 Measurement routines/Colocalization/Colocalization.cpproj",
			result: "DATA.csv"
		}

		]
	}

	]
};
