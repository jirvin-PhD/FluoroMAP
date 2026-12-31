# Shiny rulebook — how Shiny, shinylive and webR actually behave

**Read the relevant entry before relying on any behaviour it names.** Like its
ImageJ sibling, most entries here describe a *silent* failure: the app runs,
renders, and is wrong — or dies in a way that looks like something else entirely.

Measured on **R 4.6.0 / shiny 1.14.0 / shinylive 0.5.0 / webR (wasm32,
R 4.6.0)**, Chrome 150 on Windows 11 and macOS. Behaviour has changed between
builds before. **A shinylive bundle does not run the local shiny**: read *The
bundle does not run your local shiny* before trusting a version-sensitive entry
in an exported app.

| tag | means |
|---|---|
| **[TESTED]** | Reproduced deliberately, usually with a control that makes it appear and disappear on demand. Trust it. |
| **[OBSERVED]** | Seen reliably in real code, never isolated. The behaviour is real; the stated *cause* may not be. |
| **[ASSUMED]** | Reasoned, not measured. **Do not build a guard on it without testing first.** |

This file is pure reference and carries no project specifics, so it can be
copied into any Shiny project. It is rules only.

---

## The deployment is a different program from the app

**`shinylive::export()` does not deploy your app; it builds a second one.**
[TESTED] The exported bundle contains a *copy* of the source. If anything edits
that copy, the exported app and the file under version control diverge with
nothing to warn you. A hand-edited export drifted 45 lines ahead of its source
here, and the bug being hunted existed only in the copy nobody was reading.

**Generate the bundle from the tracked source on every build, and assert the
staged copy matches byte for byte.** Never edit anything under the export
directory.

**In the browser the app runs inside an `<iframe>`.** [TESTED] The outer document
is a shinylive shell. Any inspection, scraping or automation must target
`iframe.app-frame`'s `contentDocument`; reading the top-level document returns an
empty page and looks like a failed render.

**The bundle does not run your local shiny.** [TESTED] shiny, bslib and jsonlite
come from webR's base image, not from the machine that built the bundle (see
*Dependency resolution*). Read from the page of a bundle built with shinylive
0.5.0 (web assets 0.10.12), against the packages installed on that machine:

| | local R | inside the bundle |
|---|---|---|
| shiny | 1.14.0 | **1.13.0** (served as `shiny-javascript-1.13.0.8000`) |
| bslib | 0.11.0 | 0.11.0 |

The same page loaded Bootstrap 5.3.8, selectize 0.15.2 and jQuery 3.7.1.

**A behaviour established with `runApp` or `testServer` is established on a
different shiny from the one the app runs.** Before relying on a
version-sensitive entry in an exported app, read `Shiny.version` inside
`iframe.app-frame`.

**webR sizes each file it pulls into the WASM filesystem from `Content-Length`,
so a compressing host truncates every one of them.** [TESTED]

`Content-Length` describes the **encoded** body. Serve a file with
`Content-Encoding: br` or `gzip` and it is the *compressed* size, while the body
the browser hands back is larger. Measured on an exported build, for every font
under webR's `/usr/share/fonts`:

```
content-length            202662     <- compressed
fetch() body after decode 431364     <- correct, matches the bundle on disk
size written into the VFS 202662     <- exactly the Content-Length
```

**The symptom is not "fonts are broken".** It is **every label, axis title and
legend entry silently missing from a plot that otherwise renders perfectly** —
bars, points, error bars, axis lines and ticks all correct. A truncated TTF
yields `strheight() == 0` while `strwidth()` still returns plausible numbers,
and text with zero height is laid out and drawn as nothing. No error, no
warning, no console message.

**The fix is host-side, and nothing in the app can substitute for it.** On
Netlify, a `_headers` rule on the affected path:

```
/shinylive/webr/vfs/usr/share/fonts/*
  Content-Type: application/octet-stream
  Cache-Control: no-transform
```

Netlify chooses what to compress by content type and leaves `octet-stream`
alone; `no-transform` is the standards-defined "do not re-encode". Confirmed:
`content-encoding` disappears, `content-length` becomes 431364, all fonts
usable, all text restored. It costs ~2 MB of extra download and a slower first
load, which is the correct trade.

**Setting `base_family` cannot rescue it.** Every family — `sans`, `serif`,
`mono`, `Noto Sans`, `Roboto`, `Montserrat` — reported the identical width and
zero height, because nothing resolves and they all fall back to the same broken
face. Some font files elsewhere in the bundle *were* intact, which is a red
herring: fontconfig could not reach them by name.

Three consequences worth keeping:

- **Any binary webR fetches into its filesystem can arrive truncated with no
  error** — fonts, package archives, the VFS image. Nothing checks a length.
  Compare `file.size()` inside R against the byte count in the bundle on disk.
- **`runApp` and `runStaticServer` cannot reproduce it.** `runApp` never touches
  the bundle at all, and a local static server sends no `Content-Length` with a
  compressed body (chunked), so there is nothing to mis-trust. "Works locally"
  means nothing for this class of fault.
- **Re-measure after any shinylive or webR upgrade.** This arrived with a
  runtime that began fetching the filesystem as individual files under `vfs/`;
  older bundles shipped one `library.data.gz` blob, which either arrives whole
  or fails loudly. A layout change upstream reopened it once and can again.

**Shiny renders plots through `agg_png` when `ragg` is installed, and `ragg` is
not in the webR bundle.** [TESTED] So a local run uses `agg_png`, which resolves
fonts through `systemfonts`, and the exported app falls back to `png()`/cairo —
a different font path entirely. `renderPlot`'s device therefore differs between
the two environments, and any font or text-metric question tested locally is
testing the wrong code.

---

## Serving a bundle yourself

**An exported bundle needs an HTTP server, and nothing more than a static one.**
[ASSUMED for `file://`, TESTED for the rest] A shinylive page registers a service
worker, and browsers allow that only from a secure context, which `file://` is
not and `http://127.0.0.1` is. Served from a plain Java `HttpServer` on
127.0.0.1, both apps of a real project booted, uploaded, ran, plotted and
downloaded in headless Chrome 154 with every other hostname unresolvable, so
nothing in the bundle reached the internet. What the server has to get right:

- **Never compress.** See the entry above: webR trusts `Content-Length`, and a
  compressed body carries the compressed length. Serving uncompressed with the
  exact byte count makes the font fault impossible rather than worked around.
- **Serve `.js` as JavaScript and `.wasm` as `application/wasm`.** Everything else
  can go as `application/octet-stream`, including the `.gz` and `.ttf` files webR
  pulls into its filesystem, and must not carry a `Content-Encoding`.
- **Revalidate rather than cache blindly** (`Cache-Control: no-cache` plus an
  ETag) if the bundle is ever replaced in place. A second load of 240 requests
  then moved 0.5 MB, almost all of it 304s. It did not boot faster: start-up is
  R loading, not transfer.

**Serving locally removes the download, not the start-up.** [TESTED - one cold
start of a 9-package app, Chrome 154, webR 0.6.0, timed from the browser and
from a timestamped server log] Ready at 25.2 s:

| from | to | what |
|---|---|---|
| 0 s | 2.2 s | page, `R.wasm`, R prints its banner |
| 2.3 s | 9.5 s | webR's base image (`library.data.gz`, 15 MB): unpacked and mounted, shiny and its dependencies with it |
| 9.5 s | 12.4 s | all 46 package archives fetched and unpacked one by one, 49 MB. **The only part a local server shortens** |
| 12.4 s | 25.2 s | namespaces loaded (5.2 s), the app source evaluated (0.9 s), the first render (3.1 s), the Shiny session started (about 3.3 s, the remainder) |

About 3 of the 25 seconds were transfer. The rest is single-threaded
WebAssembly R doing work that a native R session also does, more slowly. A
lighter app is the lever, not a faster host. The last row was
split by timing each namespace on its own: here ggplot2's ten cost 1.7 s and dplyr's eight 1.3 s, so dropping
peripheral packages buys well under a second each.

**Shinylive unpacks every bundled package on every start.** [read from
shinylive 0.10.12's `.mount_vfs_images`] It first tries to mount each package
as a filesystem image, and when the bundle holds a plain `.tgz` with no image
metadata (what `shinylive::export()` 0.5.0 writes) it falls back to
`download.file()` and R's own `untar()`. Nothing is kept between visits.

**A bootswatch theme is compiled from Sass on every start.** [TESTED - bslib
0.11.0, webR 0.6.0] bslib ships precompiled CSS for `bs_theme(version = 5)`
and none for `bs_theme(version = 5, bootswatch = "flatly")` (checked with
`bslib:::precompiled_css_path()`), and webR has no cache that survives a
reload. So the first page render compiles the theme in WebAssembly: 3.1 s for
the first `renderTags()` of a real app's ui, 0.7 s for the second, with the CSS
cached. The cost is invisible natively, where sass caches across sessions.

**Several apps can share one runtime, by shinylive's own design.** [TESTED -
shinylive 0.5.0] `export(appdir, destdir, subdir = "name")` puts the app in
`destdir/name/` and the runtime in `destdir/shinylive/`, and
`download_wasm_packages()` reads the existing `metadata.rds` and merges into it
rather than overwriting it [read from the installed package]. Two apps exported
this way ran from one 115 MB folder, each with all of its packages. Clear the
folder once and export every app into it; clearing it per app deletes the
runtime the earlier apps stand on.

**An app needs its server until it has fetched everything it will use, which
is not when it opens.** [TESTED - Chrome 154, shinylive 0.5.0, for after a run;
OBSERVED - by a person, for before one] With the server stopped
mid-session after an analysis had run, a plot option was changed, the analysis
re-ran and drew a new plot, and a download came back, all without error, while
a `fetch` to the server failed. **But stopped after the app had opened and
before its first run, a CSV still uploaded and Run Analysis hung on its spinner
for good**: the first run fetches what opening did not (the cause, files
fetched on first use, is the best fit, not isolated). A reload fails either
way, with the browser's own "refused to connect" page. So a server that dies
with its host process can cost an open app everything, and the app has to say
so: a page that asks the server for its own address on a timer, with
`cache: "no-store"`, sees it go within seconds (FluoroMAP's `fiji_watch()`).

**Any web page can send a server on 127.0.0.1 a request with a body, and the
browser asks nobody first.** [TESTED - headless Chrome 156, a
page on `http://localhost:<other port>` against a server on `127.0.0.1`] A
`fetch` with `mode: "no-cors"` and a `text/plain` body, a `navigator.sendBeacon`
and a hidden `<form method="post" enctype="text/plain">` each reached the
server, body and all; the page could not read any answer. What the browser does
stop is a request it must ask about first: one with a custom header, or a
content type outside the three a form can send. For those only the question
(`OPTIONS`) arrives, and an answer without `Access-Control-Allow-*` means the
request itself is never sent. A `GET` of a data file arrived too, and the page
could not read the reply. **So a local server that does anything on a request
must check the request itself**: `Host`, `Origin` and a secret only its own
page holds, in a header. A `no-cors` fetch that sets that header sends it
without it.

**The service worker passes a request for any other path straight to the
server.** [TESTED - headless Chrome 156, shinylive 0.5.0] From inside
the app's frame, which the worker controls, `POST`s of 27 bytes, 1 MB and 50 MB
to `/fluoromap/save` reached the server byte for byte (SHA-256 compared), the
50 MB in 256 ms, carrying `Origin: http://127.0.0.1:<port>` and `Sec-Fetch-Site:
same-origin`.

**The page can ask for a download itself.** [TESTED - the same, through a real
analysis] `fetch(document.getElementById('<downloadHandler id>').href)` from the
app's frame returns what the link would have saved: status 200,
`application/zip`, `Content-Disposition: attachment; filename="<name>"`, the
same files. It runs the same `downloadHandler`, its `req()` gates included,
so a page can do something else with an export without a second copy of the
code that builds it.

**The JDK's HTTP server has no request timeout unless told, and is told once
per JVM.** [TESTED - Java 21 (Zulu 21.0.7); read from its
`ServerConfig` bytecode and its source]
`sun.net.httpserver.maxReqTime` and `maxRspTime` (seconds, default -1: off) are
read into static finals when the first server in the JVM is made; set later,
they do nothing until the JVM restarts. The request timer starts at a
connection's first byte, before the request waits for a thread, and runs until
its body is read, so time in the executor's queue counts: with 32 threads, 32
clients that asked for a large file and never read it had every later request
dropped as it queued. **`jdk.httpserver.maxConnections` jammed**: once ninety
stalled clients reached a cap of 64, the server refused every new connection,
the flood long gone; without the cap it answered throughout. A task the
executor rejects only closes that connection (the dispatcher catches
`Throwable`).

**An upload refused before it is read can lose its answer.** [TESTED - Java 21
(Zulu 21.0.7), Windows 11] Closing a connection with bytes of the request still
unread resets it, and the reset takes the response with it, so the page sees a
network failure in place of the status and the reason. A refused upload of 200 KB
lost its answer now and then, one of 1 MB every time. Send the response, flush
it, then read the request body to its end, up to a limit, before closing the
exchange: 900 of 900 answers then arrived.

**shinylive does not hand the page's query string to the app.** [TESTED - the
same; read from `shinylive.js`, which reads only its own `_shinylive-mode` and
`webworker` parameters] Opened at `/measurement-processing/?save=<x>`, the app's
own frame sat at `/measurement-processing/app_<id>/` with no query, so
`session$clientData$url_search` cannot see it. A script in the app reads it
from its parent frame, which is the same origin.

**A service worker outlives the server that installed it, and belongs to the
address, not the server.** [TESTED - headless Chrome] A page another program served on a localhost port registered a
worker for that address; once the real server had the port, the worker still
saw every navigation there first, the address's query string included, and
every request the page made. So a secret on the address, or in a header the
page sends, is only as safe as the address: **a local server whose port is
fixed serves an address any program on the machine could have prepared while
it was down.** A port drawn at random each time leaves nothing prepared.

**The browser's cache barely shortens a shinylive start.** [TESTED - headless
Chrome 156, a full bundle] An open at an
address the browser had never visited, with nothing cached, no compiled
WebAssembly and no service worker yet, took as long as one at an address with
all of it cached, about 9 s either way, within the spread between runs. The
start is webR's own work; fetching the bundle over the loopback is a small
part of it. Whether the browser itself had just started made about a second.

---

## Dependency resolution — how packages silently vanish

**`shinylive::export()` resolves packages with `renv::dependencies()`, which
scans source text and never evaluates it.** [TESTED]

| written as | bundled? |
|---|---|
| `library(dplyr)` | yes |
| `suppressPackageStartupMessages(library(dplyr))` | **yes** — renv walks the parse tree |
| `for (p in pkgs) library(p, character.only = TRUE)` | **NO** |

A dynamic `library()` is correct R and invisible to the scanner. **The export
succeeds, the bundle looks normal, and the app dies at boot on whatever machine
opens it** — with an error that reads like a platform fault rather than a missing
package.

**`renv::dependencies()` honours `.gitignore`.** [TESTED] This is the nastiest
one in this file. Staging the app inside a path the repository ignores makes renv
skip the directory entirely, find nothing, and produce a bundle with **zero
packages**. Measured:

```
renv::dependencies("<repo>/…/staging")            -> character(0)
same directory, ignore rule removed               -> all 9 packages
same file passed directly, not the directory      -> all 9 packages
```

**Stage builds in `tempdir()`, outside the repository.** A temp directory has no
ignore file and cannot acquire one.

**`renv::dependencies()` on a *directory* scans every file in it.** [TESTED] A
stray analysis script beside `app.R` adds its packages to the bundle. Stage
exactly the one file you intend to publish.

**Some packages ship inside webR's base image and never appear under
`webr/packages/`.** [TESTED] Measured on shinylive 0.5.0: `shiny`, `bslib` and
`jsonlite` are in the base image; `dplyr`, `tidyr`, `ggplot2`, `DT`, `zip` are
bundled as directories. A guard that asserts "every `library()`'d package has a
directory" therefore needs a base-image allowlist, and that list is
version-sensitive.

**A new release on CRAN can stop an export with nothing changed on your
machine.** [TESTED] shinylive 0.5.0 finds the app's own packages in the installed
library but looks up what *they* need on CRAN, at the newest versions there, then
stops on any that is not installed: `$ operator is invalid for atomic vectors`,
under a warning `no package 'x' was found`. The named package is usually not
needed. An app using `tidyr` stopped on `carrier` once CRAN's purrr was 1.3.0,
with purrr 1.2.2, which does not need it, both installed and in webR's
repository. Before installing the named package, read
`packageDescription(p)$Imports` of the installed one that is said to need it.

**The files bundled are the versions webR's repository offers, not the installed
ones.** [OBSERVED] Read from `get_wasm_assets()`: it warns when the two differ and
bundles webR's. A newer copy can need a package, or a version of one in the base
image, that the bundle lacks. Read each bundled package's `DESCRIPTION` and
check that everything it asks for is there.

**A package that another one asks for only when it is used is not bundled, and
nothing says so before a user meets it.** [TESTED] `ggsave("plot.svg")` needs
svglite, which ggplot2 only suggests. The export succeeds, the app runs, and the
first person to choose SVG gets `The package "svglite" is required to save as SVG`.
Try every format and every option in the exported app, not in a local R that has
the package.

**R's own graphics devices work in webR without a package.** [TESTED] webR 0.6.0
has cairo, and `svg()`, `cairo_pdf()`, `pdf()`, `png()` and `tiff()` all write a
good file. `ggsave(path, device = svg)` gives an SVG without svglite. What differs
is the text:

| device | letters | characters |
|---|---|---|
| `svg()` | drawn as shapes, no `<text>` element, so not editable | all |
| `svglite` | text | not tried in webR |
| `cairo_pdf()` | text, the font embedded | all |
| `pdf()`, what `ggsave` uses for `.pdf` | text, in Helvetica | **Latin-1 only: any other becomes `*`** |

**`pdf()` in webR turns every character outside Latin-1 into an asterisk, with no
warning.** [TESTED] A condition named `TNF-α` is labelled `TNF-*`, and an en dash, ≥
or a subscript goes the same way, where the same figure as PNG is right. µ as the
micro sign (U+00B5) survives and as the Greek letter (U+03BC) does not. Hand `ggsave`
`cairo_pdf` instead, and look at a PDF drawn in the exported app, with a Greek letter
in it.

**Bundle weight is dominated by a few packages, and the dependency graph is not
where you would guess.** [TESTED] Read `packageDescription(p)$Imports` rather
than inferring from the bundled list — an htmlwidget pulls `knitr` and
`rmarkdown`; `stringr` pulls `stringi`, which was 13.7 MB of a 106 MB bundle.
Removing a package removes only what *uniquely* depended on it.

---

## webR is single-threaded, and that shapes everything

**R runs in a Web Worker. While R computes, it answers nothing** — no output, no
input handler, no upload, no heartbeat. [TESTED]

**Worker stack size comes from the OS, not the browser.** [OBSERVED — the
platform split is measured; the OS-thread explanation is the best fit, not a
measured cause.] The same bundle rendered on Windows and killed R on macOS in
Chrome, Firefox *and* Safari. Three engines agreeing on one OS is the signature:
it is not a browser bug.

**A deep reactive chain can exhaust that stack and kill R outright.** [TESTED]

```
RangeError: Maximum call stack size exceeded    at R.wasm
Error in unknown source: evaluation nested too deeply: infinite recursion / options(expressions=)?
```

**The message is misleading.** This is *not* R's `expressions` limit — that is
5000 on every platform and would fail everywhere. It is the C/wasm stack, which R
reports with the same wording. Raising `options(expressions=)` does not help.

**Each nested reactive costs roughly 30 stack frames** of promise-domain and
stack-capture machinery. [OBSERVED] A seven-deep chain evaluated with no data —
every level failing and propagating a silent error back up through all of it —
was enough to overflow. Flattening five reactives into one, and turning a
reactive whose inputs were already `isolate()`d into a plain function, fixed it.

> **Design rule.** Depth in the reactive graph is a runtime cost, not a style
> preference. A plain function call costs one frame; a reactive costs thirty.
> If a reactive's inputs are all `isolate()`d, it was never a reactive.

**R dying looks exactly like R being slow.** Both leave the page rendered and
unresponsive. The only way to tell them apart is a heartbeat (below).

**First `ggplot` render under webR took over two minutes** in one measurement
[OBSERVED], with a blank panel throughout. Any UI that offers no feedback during
that window will be read as hung — and a second click queues more work onto the
one thread.

---

## File upload is a handshake, not a transfer

**`fileInput` does not POST the file when you pick it.** [TESTED] The sequence
is:

1. the client asks R for an upload slot (`uploadInit`, over the socket)
2. **R answers** with a job id and a URL
3. *only then* does the browser POST the bytes, and the progress bar moves

**A progress bar frozen at exactly zero means R never answered step 2.** It is
not evidence that the transfer failed — nothing was ever asked to transfer.
Reproduced on demand by blocking R in a busy loop, then picking a file: zero
upload requests issued, bar at zero, and the upload completing normally the
moment R freed up.

**Consequences.** If R is dead or busy, no amount of waiting helps and no
client-side workaround helps either. Adding a "Load" button that reads
`input$csv_file$datapath` fixes nothing — that input is empty *because* the
handshake never completed.

**Corollary for diagnosis:** a stalled upload is a symptom of R's state, so
diagnose R first and the transport second. Doing it the other way round cost this
project two rounds of work on an innocent subsystem.

**A page script can put a file into a `fileInput` itself, and Shiny uploads it
as a file the person picked.** [TESTED, Chrome 156, shinylive] Build a `File`
from the bytes, set it on the input through a `DataTransfer`
(`dt.items.add(file); input.files = dt.files`), then dispatch `change` with
`bubbles: true`. The handshake above runs, the field's own text box shows the
name, and R's `input$<id>` arrives with `name` and `datapath` as for any
upload. **Shiny then triggers `shiny:inputchanged` on `document`, with `name`
the input's id, once the upload is in**: wait for it before the next, so two
uploads never overlap. The input must be on the page and bound first: a row
added by `insertUI` is not there when an `observeEvent` that made it returns,
but a `session$onFlushed` callback registered after the `insertUI` call runs
after it, so a custom message sent from there reaches the page once the row
has. A file field cannot be emptied from R: to empty one, remove it and insert
a fresh one.

**A shinylive upload stops at 5 MiB unless the app says otherwise, and past about
250 MiB it stalls without a word.** [TESTED - Chrome, webR] Shiny reads
`shiny.maxRequestSize` in `uploadInit`, 5 MiB when unset, and the field's bar says
"Maximum upload size exceeded". With `options(shiny.maxRequestSize = -1)` a 250 MiB
CSV of 3.3 million rows was read in a minute, and one of 300 MiB showed "Upload
complete" and was never read, with nothing else said, in 10 minutes. **Set a limit
at what the app has been measured to read**, so a larger file gets the refusal and
not the stall.

---

## Reactivity traps

**`eventReactive` with no dependents does not watch its event.** [TESTED] It is
lazy: if nothing is subscribed when the event fires, the event is simply missed,
and a later subscriber sees nothing. Symptom: **the first button click does
nothing and the second works**, because by then the chain is subscribed.

This bites the moment you add an early guard to the outputs that read it:

```r
# BEFORE: summary_table read analyzed_data() on every flush, so the
#         eventReactive always had a dependent.
# AFTER:  req(analysis_complete()) halts first, nothing reads analyzed_data,
#         and the plot_trigger change that should have fired it is gone.
```

**Prefer a plain `reactive()` gated on a counter**, with `isolate()` preserving
the "only recompute on demand" semantics:

```r
analyzed <- reactive({
  req(trigger() > 0)
  isolate({ ...expensive... })
})
```

A plain reactive has no event to miss: it recomputes whenever it is read after
the trigger changed.

**`observeEvent` on a `reactive()` fires on every INVALIDATION, not on a changed
value — but on a `reactiveVal` it fires only on a changed value.** [TESTED] The
asymmetry is the trap: the two read identically at the call site and behave
differently.

```r
constant <- reactive({ upstream(); c("a","b","c") })   # value never changes
observeEvent(constant(), { fires(fires() + 1L) })      # fires EVERY time
rv <- reactiveVal("same")
observeEvent(rv(), { rv_fires(rv_fires() + 1L) })      # fires ONCE
```

Measured over three invalidations: the reactive's observer fired three extra
times, the reactiveVal's fired none. `reactiveVal` skips invalidation on an
identical value; a `reactive()` has no such dedupe, so anything downstream of it
re-runs whether or not the value moved.

**This is how a "load defaults when new data arrives" observer eats a restore.**
Such an observer is written `observeEvent(derived_from_data(), { ...defaults... })`
and guarded with "skip while a restore is pending". That holds only while the
restore is pending. Then:

1. the restore pushes a value into a text input,
2. the browser **echoes it back** a flush or two later,
3. the echo invalidates something the derived reactive depends on,
4. the derived reactive re-runs — **to exactly the same value** — and the
   observer fires again,
5. by now the restore has finished and cleared its flag, so the guard is open,
   and the defaults overwrite everything that was just restored.

On screen the settings apply and then un-apply themselves, with no error. **It
cannot be reproduced without a browser**: `testServer` has nothing to echo the
pushed value back, so the chain never re-runs and the bug is invisible there.
Every stage was verified in the running app; the browser echo as the specific
trigger is the best fit rather than an isolated cause. [OBSERVED]

**Guard on the DATA, not on the phase.** Ask whether the thing you are about to
initialise has actually changed:

```r
observeEvent(unique_conditions(), {
  if (!is.null(isolate(pending_settings()))) return()
  uc <- unique_conditions()
  known <- names(isolate(cond_display()))
  if (!is.null(known) && setequal(known, as.character(uc))) return()   # <- this
  ...assign defaults...
})
```

Same rule as the input bridges below: an unchanged value is silence, and silence
may not overwrite state.

**A value an observer publishes is stale inside the observer that just changed
its input; the `reactive()` it is computed from is not.** [TESTED - shiny 1.14.0
`testServer`, the reactive as the control] The dedupe pattern above, an observer
copying a `reactive()` into a `reactiveVal` that only changes on a new value,
publishes in the NEXT flush. Measured, after `src(2)` in an observer:

| read in that observer | value |
|---|---|
| `derived()`, a `reactive(src() * 10)` | **20**: recomputed on read |
| `store()`, filled by `observe(store(derived()))` | **10**: the old value |
| `store()` after the next flush | 20 |

So an observer that assigns state and then asks what that state produces, in
the same run, gets the answer from before the assignment if it asks the store.
No error: a restore that compared a settings file against it reported the
restored names as missing, and reordered them. **Read the `reactive()` there,
and keep the store for renderers and observers that run later.**

**`req(a, b)` evaluates left to right and stops at the first failure.** [TESTED]
If `a` halts, `b` is never evaluated — so **no reactive dependency on `b` is
registered**, and `b` arriving later invalidates nothing. Put the input that
arrives late *first*:

```r
req(input$selected_measurement)   # registers the dependency
req(expensive_chain())            # then the expensive check
```

**`conditionalPanel` hides its contents; it does not remove them.** [TESTED] The
element is in the DOM from page load, so `getElementById` is truthy forever. Any
JS that asks "is this panel showing?" must test **visibility**, not existence. A
guard written the obvious way suppressed an entire overlay and produced no error.

**Test visibility with `el.getClientRects().length > 0`, NOT `offsetParent`.**
[TESTED] `offsetParent` is **always `null` for a `position: fixed` element**,
regardless of whether it is visible — and overlays, the usual subject of this
question, are exactly what is `position: fixed`. Replacing an existence check
with `offsetParent !== null` swaps a test that is always true for one that is
always false; the second failure is worse, because the guard now looks correct
and silently never fires. Measured on an overlay that was plainly on screen and
read as hidden. `getClientRects()` returns an empty list when the element or any
ancestor is `display: none`, and a rect otherwise, whatever the positioning.

**`outputOptions(suspendWhenHidden = FALSE)` makes an output evaluate on the
first flush, before any data exists.** Useful for having a plot ready behind a
hidden panel — but it means that output runs its whole chain with nothing loaded.
Give such outputs a cheap first guard (a `reactiveVal`, not the expensive chain).

**A `renderPlot` THAT DRAWS INTO A ZERO-WIDTH CONTAINER KILLS R UNDER webR.**
[TESTED — in two apps]

A container a `conditionalPanel` is hiding reports **width 0** to the client
whatever its CSS says — a `display: none` element has no box, so an explicit
`plotOutput(width = "768px")` does not save you. The device `renderPlot` opens
there fails with `invalid 'width' argument`, and that failure takes the R
process down.

**The symptom is not an error message.** R simply stops answering: the websocket
stays open, the page looks alive, and every subsequent click — including inputs
with nothing to do with the plot — does nothing. It reads as a dead button, not
a dead plot.

**THE FIX IS TO GUARD ON THE CLIENT'S OWN MEASUREMENT**, which is the
precondition the device actually has:

```r
output$plot <- renderPlot({
  w <- session$clientData$output_plot_width
  req(!is.null(w), w > 0)
  ...
})
```

The output re-renders by itself once the browser reports a real width, so
nothing is lost.

**`suspendWhenHidden = FALSE` makes it far more likely, but is not the whole
story.** It causes the output to re-render on every invalidation while still
hidden, so the fatal draw is attempted repeatedly. Removing it fixed one app.
**But a second app WITHOUT that option died the same way**, because revealing
the panel and un-suspending the output happen in the SAME flush: the first draw
still uses the size the client last reported, which for a never-shown plot is
zero. Suspension narrows the window; only the width guard closes it.

**One such error at boot can be survivable** — an app logged it, kept serving
uploads, and only died later at the Run Analysis draw. Do not read "it booted
fine" as "this is not the problem".

**It cannot be reproduced locally.** `runApp` renders through `agg_png` (ragg),
which is not in the webR bundle and tolerates the zero width; the exported app
falls back to `png()`/cairo, which does not. One more case of "works locally"
meaning nothing.

**A DT or table output is fine to leave unsuspended** — it opens no graphics
device. The rule is about the device, not about the option.

> Found with the stderr tracer below, in one build, twice. Both times the
> markers ran clean through the entire reactive chain and stopped at "about to
> draw". Before that, three rounds went into theorising about reactive depth
> while the width error sat in the console dismissed in writing as
> "pre-existing noise".

**`renderPlot`'s `res` IS A NUMBER, FIXED WHEN THE OUTPUT IS CREATED. Only
`width` and `height` may be functions.** [TESTED - shiny 1.14.0: `res = function()
144` is accepted when the output is defined, and reading the output then fails
with "non-numeric argument to binary operator"]

So a `renderPlot` preview cannot follow an export size the user types. Its
device is the container's pixels at a fixed dpi, which makes it a figure of
whatever size in inches the box happens to be. Text set in points for a 3.5 in
export takes about 2.3 times more of the figure than a 768 px box at 96 dpi (8
in) showed it taking: the preview looks right and the download does not.

**Preview through `renderImage` instead, from the same function that writes the
download**, at the export's size in inches and a dpi that fills the box, times
`session$clientData$pixelratio`. The preview is then the download at a lower
resolution. A device sized from the export cannot hit the zero-width fault
above, but keep the width guard: a render into a hidden panel is still wasted
work, and under webR it is the slowest kind.

---

## Pushing a value to the browser and reading it back

This is the trap behind an entire class of "the settings applied and then
un-applied themselves" bugs. Four separate faults in one app traced to it.

**`updateXInput()` changes the BROWSER. R's copy of the input does not catch up
until the browser echoes it back.** [TESTED] So this is always wrong:

```r
updateTextInput(session, "title", value = saved)
# ... later, same flush or the next one:
if (input$title == saved) ...      # still holds the OLD value
```

Any decision that depends on what you just pushed must be made from state R
already owns. Record the intent in a `reactiveVal` at the moment you push.

**Shiny does NOT forget last-sent input values when `renderUI` rebuilds an
input.** [TESTED — shiny 1.14.0] `InputNoResendDecorator.forget()` is reachable
only through the explicit `Shiny.forgetLastInputValue()`; nothing in the unbind
path calls it. **An input recreated with an unchanged value sends nothing.**

Consequence: a `renderUI` whose only reactive dependency is the *values* it
renders will not re-render when something else changes the order, the layout, or
anything the values do not capture — and nothing downstream will fire. If an
output must be rebuilt on demand, give it an explicit nonce `reactiveVal` to
depend on. Do not rely on a value change to imply a render.

**A `selectInput` whose selected value is not among its choices does not keep
that value, and the two ways of setting it fail in opposite directions.**
[TESTED - shiny 1.13.0 in a shinylive bundle and 1.14.0 locally, each against a
control]

| set by | the box shows | the server receives |
|---|---|---|
| `selectInput(..., choices = c("a", "b"), selected = "zzz")` | `a`, the first choice | **`a`**, sent as if chosen |
| control: `selected = "b"` | `b` | `b` |
| `updateSelectInput(..., choices = c("a", "b"), selected = "zzz")` | **nothing: the box is empty** | **nothing**; the server keeps its previous value |
| control: `selected = "a"` | `a` | `a` |

Neither warns. R renders the first case as a `<select>` with no option marked
selected; the browser selects the first and the binding sends it. So a value
that has left its choice list, such as a renamed option or a stale value from a
settings file, either becomes the first choice in state, through any observer
that copies the input, or leaves a blank box over a server value nobody can see.

**A `renderUI` that builds a select with a fixed `selected` default hits the
first row whenever state disagrees with that default.** [TESTED - the control
row above, with the entry above for an unchanged value] The rebuilt select sends
its default unless the default equals the last value sent, and the input's
reader writes it over whatever state had been restored. Build the select from
state read through `isolate()`, and give the render a nonce for the case where
nothing else it depends on changes.

**Do not write the fallback by hand either.** `if (v %in% choices) v else
choices[1]` in an update is the first row made explicit. To keep a value that
has left the list, append it as a choice, labelled as missing, so the browser's
echo equals state.

**A "am I mid-operation?" flag cannot be read at the top of an observer as a
guard.** [TESTED] Two independent reasons, and both must be understood:

1. `req(busy_flag() == FALSE)` makes the flag a **dependency**. Clearing it at
   the end of the operation re-fires every observer that was guarding on it —
   which is exactly the moment their inputs are most stale.
2. Even with `isolate()`, the flag has usually already been cleared. If the
   operation's own phase transitions are themselves observers, they all run to
   completion before an observer *they* invalidated gets its turn. Traced an
   observer reading `step=idle` while the operation was plainly still in flight.

**There is no moment to guard on. Guard on the data instead:**

> **Propagate input CHANGES, never input VALUES.** Keep a plain (non-reactive)
> environment shadowing the last value each input was seen to hold. Treat an
> input as news only when it *exists* and *differs* from the shadow. An input
> that does not exist carries no information, and an unchanged input is silence
> — neither may overwrite state.

```r
input_seen <- new.env(parent = emptyenv())
input_news <- function(id) {
  v <- input[[id]]                       # read unconditionally: registers the dep
  if (is.null(v)) return(NULL)
  old <- if (exists(id, input_seen, inherits = FALSE))
           get(id, input_seen, inherits = FALSE) else NULL
  if (identical(old, v)) return(NULL)
  assign(id, v, input_seen)
  v
}
```

**The deeper fix is not to ask the question.** If the values live in
server-side `reactiveVal`s and the UI renders *from* them, restoring or
resetting is a plain assignment and there is nothing to verify. Every polling
gate of the form "have the values I pushed come back yet?" is a symptom of state
living in the browser. See the reactive-depth rule above: those gates are also
`invalidateLater` chains, and they are the first thing to time out under webR.

**A two-way binding needs both directions to be one-way.** State → UI reads
state through `isolate()` where a re-render would steal focus. UI → state is the
only place inputs are read. `reactiveVal` skips invalidation on an identical
value, so the round trip terminates on the first repeat rather than looping.

**The echo of a push can reach R after the operator's next change, and R
cannot tell it from a pick.** [TESTED - shiny 1.14.0 locally, Chrome, against a
control; not yet measured in a shinylive bundle] The browser applies a push when
the message carrying it arrives, and sends the echo then. If the operator
changes another input faster than R answers, that change is already queued
ahead of the echo, so R reads the echo in a later state than the one it pushed
for. A bridge that kept a select's value only while a given tool was showing
kept the echo of a push made for a different tool. Measured with seven tool
changes in a row, each flush taking about 500 ms, one run at each spacing:

| bridge reads | 0 ms apart | 30 ms | 120 ms | 300 ms |
|---|---|---|---|---|
| the select's own input, kept only while the right tool shows | kept | kept | **lost** | kept |
| a pick event sent by the browser, below | kept | kept | kept | kept |

Which spacing loses it depends on how the changes interleave with R's flushes,
so a pass at one spacing proves nothing, and under webR a flush can take
seconds. The echo only does harm where the pushed value is not the state, as
when a push replaces a value the new choice list lacks: a push of the state
itself echoes what state already holds.

**Tell the two apart in the browser.** Shiny triggers `shiny:updateinput` on
the element just before it applies a push, and the push's `change` event
follows in the same task. Probed on a selectize select: one `updateinput` then
one `change` per push, and a bare `change` for each pick, including one made
through the dropdown with real mouse events. So a `change` without an
`updateinput` before it is the operator's:

```js
var pushing = false;
$(document).on('shiny:updateinput', '#x', function () {
  pushing = true;
  setTimeout(function () { pushing = false; }, 0);
});
$(document).on('change', '#x', function () {
  if (!pushing) Shiny.setInputValue('x_pick', $(this).val(), {priority: 'event'});
});
```

R keeps the state from `input$x_pick` and never from `input$x`.

---

## Client-side traps

**`Shiny.setInputValue` on one id, called repeatedly in a single tick, is
coalesced.** [OBSERVED] Sending N chunks in a `for` loop delivers only the last.
Space them one per event-loop turn (`setTimeout(step, 0)`), or the receiver sees
a transport failure that never happened.

**`{priority: 'event'}` re-fires on identical values; the default does not.**
[TESTED] Use the default when re-initialising a control after a re-render —
event priority makes an unchanged value look like a fresh user action.

**`requestAnimationFrame` does not fire while the document is hidden.**
[TESTED] `setTimeout` does. A debounce built on rAF latches its pending flag
forever in a background tab, and whatever it guarded never runs — silently.
Measured directly: with the tab hidden, rAF never ran while `setTimeout` did.
**Never debounce Shiny-facing work with rAF.**

**A hidden document also stops Shiny finishing a render, and a test harness
reads that as a broken app.** [OBSERVED - shiny 1.14.0, Chrome, in an automation
pane reporting `document.visibilityState` "hidden"] While the page stayed hidden:

- outputs revealed by a `conditionalPanel` stayed `recalculating` and empty, and
  a `renderPlot` got no width, so it drew nothing
- a DT table with server-side processing stayed empty: the server's value had
  arrived, carrying the URL the table fetches its rows from, and no rows came
- a CSS transition did not advance: `getComputedStyle()` read a button's old
  background after its class had changed, and the new one once the transition
  was taken out

All of it resumes when the page is visible.
`await Shiny.bindAll(document.documentElement)` makes a hidden page report output
visibility and size from layout, which is enough to exercise a render. It
bypasses the path a visible page uses, so say so wherever a result depends on it.
The cause is a best fit, not isolated: Shiny reports visibility and size from
observers that a hidden document does not service.

**`selectizeInput()` puts `form-control` on its select; `selectInput()` does
not, and selectize copies the select's classes onto both its wrapper and its
open list.** [TESTED - shiny 1.14.0, Chrome, the two side by side] So any rule
written for `.form-control` also sizes a `selectizeInput`'s wrapper and list.
Measured under a rule giving `.form-control` a 30px height and padding: the
wrapper padded its box 8px in and 3px down and shrank its text a second time,
and the list was held to 30px with its options drawn below it on nothing, which
reads as a transparent dropdown. The same control built with `selectInput()`
carried no such class and was unaffected. Switching one to the other to get
`options` changes its styling silently; scope a reset to
`.selectize-control.form-control` and `.selectize-dropdown.form-control`.

**A selectize list opens downward whatever is below it, so a `position: fixed`
footer covers it.** [TESTED - shiny 1.14.0, selectize 0.15.2, headless Chrome
with the page visible, against the fix removed in-page] The list is drawn inside
the control's wrapper, absolutely positioned under the control, and a fixed
footer at a higher z-index draws over it. The options it covers cannot be
clicked, and nothing reports it. Measured: a control 44px above a footer opened
a 202px list from 652 to 854px, with the footer's top at 694.

- **selectize's own `auto_position` plugin does not fix it.** It compares the
  list against `window.innerHeight`, not the footer. [read from the 0.15.2
  source, not run]
- **Wrap `Selectize.prototype.positionDropdown`.** `open()` shows the list with
  `visibility: hidden`, calls `positionDropdown()`, then makes it visible, so a
  wrapper reads the list's real height before anything is drawn. Scroll and
  resize call it again while the list is open. Patching the prototype also
  covers a select that is rebuilt later. Have the wrapper toggle a class that
  sets `top: auto !important; bottom: 100%`. The `!important` is needed because
  `positionDropdown` writes `top` inline. Measured: the same list then drew from
  402 to 604px.
- **Open it upward only when it does not fit below and there is more room
  above.** A list forced upward near the top of the window opens past its top
  edge.
- **selectize stops the `mousedown` on its control from propagating**, so a
  delegated handler on the document never sees the press. A capture-phase
  listener does, and it runs before selectize opens the list. [TESTED] This is
  the other route: deciding at the press. It cannot know the list's height.

**A `uiOutput` that holds anything is `display: contents`, so a width or a
flex basis set on it does nothing.** [TESTED - shiny 1.14.0, Chrome, against a
control; not measured in a shinylive bundle] Shiny's own stylesheet
(`shiny-sass.css`) carries `div:where(.shiny-html-output):has(> *) { display:
contents; }`, beside the same rule for a shown `conditionalPanel`. The
output's box disappears and its children lay out in its parent directly.
Measured: two lists rendered into `uiOutput(..., style = "flex: 0 0 230px;
width: 230px;")` drew at their content widths, 212 and 187px, and the output
measured 0 wide; the same outputs each inside a `div` carrying that style drew
at 220px, the slot less the list's own margins. No warning. **Size a wrapper
div, not the output.**

**A disabled Bootstrap button never shows its `title`.** [TESTED - Bootstrap
5.3.8, against controls] Bootstrap 5 gives `.btn:disabled` `pointer-events:
none`, so the pointer hits whatever is behind the button and its `title` is never
hovered. Measured with `document.elementFromPoint()` at the button's centre:

| | element under the pointer |
|---|---|
| disabled `.btn` carrying a `title` | the untitled `div` behind it |
| control: an enabled `.btn` carrying a `title` | the button, with its `title` |
| disabled `.btn` inside a titled `span` (`display: inline-block`) | the `span`, with its `title` |

The tooltip it removes is exactly the one explaining why the button is disabled,
and it goes silently. Put the `title` on a wrapper.

**Use a `MutationObserver`, not a timeout after `shiny:value`,** to re-bind
JavaScript to content that `renderUI` rebuilds. [TESTED] Guessing how long a
render takes is the same class of bug as everything else in this file.

**`shiny:busy` / `shiny:idle` are the reliable client-side signal for "R is
working".** [TESTED] Two rules for anything that hides on idle:

- require that work actually **started** (a `shiny:busy` seen) before arming the
  hide — Shiny is idle in the gap between a click and the flush it triggers
- require idle to **hold** for a few hundred ms, since it fires between flushes

---

## Diagnostics must not be written in R

**An R-rendered status panel freezes exactly when the interesting thing
happens.** [TESTED] If R is blocked or dead, an output that reports R's state
cannot render. Anything diagnosing R must be painted by JavaScript on its own
timer.

**Messages sent with `session$sendCustomMessage` are lost if R dies mid-flush.**
[TESTED] Shiny batches outbound messages and flushes them at the *end* of a
cycle. A progress marker sent that way never arrives in precisely the case you
built it for.

**`cat(..., file = stderr())` reaches the browser console immediately** under
shinylive [TESTED], and survives R dying afterwards. That makes stderr the only
reliable channel for a startup tracer — print a marker before each output
evaluates, and the last marker before the crash names the culprit. That single
technique located a fatal bug in one deploy cycle after two rounds of guessing.

**shinylive paints *everything* on stderr red and labels it `preload error`.**
[TESTED] Package attach messages, masking notices and your own `cat` all appear
as errors. A red console is not evidence of a fault. Wrap `library()` calls in
`suppressPackageStartupMessages()` to quiet ~40 lines of noise that report
nothing.

**A minimal heartbeat is worth more than any log.** [TESTED] The client pings an
input once a second and R echoes it back; the client displays the *gap*. This
distinguishes the three states that otherwise look identical:

| `R silent for` | meaning |
|---|---|
| ~1 s | healthy |
| grows without bound, heartbeats stop | **R is dead** |
| spikes then recovers | R was busy |

---

## Reading numbers back from a CSV

**R's number reader is not correctly rounded, so a double written at 17
significant digits can read back one step away.** [TESTED - R 4.6.1 ucrt on
Windows 11; not measured under webR] `sprintf("%.17g", x)` is the exact decimal of
`x`, and a correctly rounded reader maps it back to `x`. `read.csv`,
`type.convert` and `as.numeric` agree with each other and not with that:

| doubles read from | written back as | read again: not identical |
|---|---|---|
| 20,000 each: 3-decimal, 3-digit scientific, 9- and 15-significant-digit text | `%.15g` | **0 of 80,000** |
| 16- or 17-digit text | `%.15g`, then `%.17g` where 15 differ | **9-24%**: of 60,000, 9,438 one step away, 596 two, 7 three; at most 5.3e-16 of the value |
| any | `%a` (hex) | 0 |

- **A CSV round trip is exact only for data that arrived with 15 or fewer
  significant digits.** Write it with `%.15g`, which also keeps it short.
- **`write.csv` prints 15 significant digits whatever the data holds**, so it
  rounds anything longer silently.
- **Hex is exact and unreadable in a spreadsheet.** Searching nearby 17-digit
  decimals for one the reader maps back fixed some values and not all.

**A column of names that are bare numbers reads back as integer, quoted or
not, and `as.character()` afterwards cannot undo it.** [TESTED - R 4.6.1, dplyr
1.2.1, shiny 1.14.0 `testServer`, against named values as the control]
`write.csv` quotes a character column, and `read.csv` strips the quotes before
`type.convert` runs:

| written | `read.csv` gives | then `as.character()` |
|---|---|---|
| `"01","02"` | integer 1, 2 | `"1"`, `"2"`: **the leading zero is gone** |
| `"",""` | logical `NA`, `NA` | |
| control: `"Ctrl","Drug"` | character | |
| `"01","02"`, read with `colClasses` naming the column `"character"` | `"01"`, `"02"` | |

So `01` and `1` become one name. Anything that treats the column as text fails:

- a `vapply(..., character(1))` over display names stopped with "result is type
  'integer'", inside an observer, and `testServer` reported the session
  destroyed. That was on load, before the operator had done anything. An
  unhandled observer error is also documented to end a live session; that part
  was not measured here.
- `bind_rows()` refuses one file whose names are numbers with one whose names
  are not: "Can't combine `..1$Condition` <integer> and `..2$Condition`
  <character>".

**Read name columns as text at the read, with `colClasses`.** Coercing after the
read, with `as.character()`, keeps the crash away and loses the zero. Name only
the columns the file has: otherwise `read.csv` warns "not all columns named in
'colClasses' exist", so read the header first. A blank name then reads as `""`,
not `NA`.

**`read.csv`'s time grows with the square of the number of columns.** [TESTED -
R 4.6.1 on Windows 11, 50 rows of 6-decimal numbers; not measured under webR]

| columns | `read.csv` |
|---|---|
| 500 | 0.04 s |
| 2,000 | 0.6 s |
| 8,000 | 12 s |

`scan(path, what = "", sep = ",", quote = "\"")` on the file itself reads the
same fields in one pass: make a matrix of them, then `type.convert()` each
column. Check first with `count.fields()` that every line has as many fields as
the header, or the rows shift.

**A `DT::datatable` of thousands of columns takes seconds to build, before the
browser draws any of it.** [TESTED - DT, 20,652 columns, 10 rows a page: 9 s]
Give a preview its first columns, and say how many there are.

---

## Testing traps

**On Windows, R cannot open a file whose path passes 260 characters, although
`list.files()` lists it and `zip::unzip()` wrote it.** [TESTED - R 4.6.1, Windows
11, where long paths are not enabled] A zip extracted under a deep directory
lists every file, and `file.exists()` returns `FALSE` and `file()` fails with
"No such file or directory" on each one - which reads as the file never having
been written. Measured on a 275-character path; the same zip extracted under
`tempdir()` opened normally. Keep test output under a short root.

**A Chrome test profile under a deep directory cannot open storage, and shinylive
reports that as a missing service worker.** [OBSERVED - headless Chrome 154,
Windows 11; the fix was confirmed, the cause was not isolated] With
`--user-data-dir` about 190 characters deep, the console showed "Service Worker
registration failed", then shinylive threw "ServiceWorker controller was not
found!" and no app frame ever appeared, while R itself booted. Underneath,
`navigator.serviceWorker.register()` rejected with "Failed to access storage",
`caches.open()` failed with "Unexpected internal error", and the server logged the
browser aborting its own request for the service worker script. **It reads as a
server fault and is not one.** The same browser with the profile at `%TEMP%\fmc`
ran the app. Before blaming a server, call `caches.open('x')` in the page: if that
fails, the rig is broken.

**A browser pane embedded in a desktop app may not run a shinylive app.** [OBSERVED -
an embedded Chrome 152] `navigator.serviceWorker.register()` rejected with
"An unknown error occurred when fetching the script" while the same script
fetched with 200 and a JavaScript type, and `caches.open()` worked; shinylive
then threw "ServiceWorker controller was not found!". Headless Chrome with a
fresh short-path profile ran the same bundle from the same server.

**A harness that sets an iframe's `src` and polls it finds the page it had.**
[TESTED - headless Chrome 156] Right after `src` changes the frame still holds
the old document until the new one commits, so polling for "the app is
connected" returned the previous app, connected, and every check of the second
app was made on the first. Make a new iframe for each app.

**`return()` inside a `testServer()` expression is an error.** [TESTED - shiny
1.14.0] The expression is evaluated, not called, so a `return()` stops the whole
script with "no function to return from, jumping to top level". Anything printed
before it has already appeared, which makes a partial run look complete. Branch
with `if` instead.

**A `reactiveVal` given a value identical to the one it holds invalidates
nothing, in a test as in the app.** [TESTED - shiny 1.14.0] Re-assigning the same
fixture to simulate a new upload fires no observer that watches it, so a check
that expects a reset reports on a reset that never happened. Assign a value that
differs.

**`testServer` cannot see anything that happens in the browser.** [TESTED -
shiny 1.14.0] No `update*Input` reaches an input there, and `MockShinySession`
records none of the messages. Nor can it see a class toggled by a custom message,
or what a select box shows. A claim about any of those needs a browser, and the
browser needs a visible page: see *Client-side traps*.

**A select rebuilt by `renderUI` sends nothing back in `testServer`, so R's
copy of the input keeps its old value, and setting it to that value again is not
a change.** [TESTED - shiny 1.14.0, through a reader that acts only on changed
input values] In a browser, rebuilding a select around a reset state makes the
browser send the reset value. In `testServer` nothing is sent. A test that then
"chooses" the value the input already held tested nothing: measured failing, and
passing once the test first set the value the browser would have echoed.
**Before a `setInputs()` that follows a rebuild, set what the browser would have
sent.**

**An error inside a `downloadHandler` is an HTTP 500, and the whole download is
lost.** [TESTED] Nothing on the page says why. In a handler that zips several files,
one plot that cannot be drawn takes every table with it. Catch what can fail by
itself, put something in its place, and tell the user with a notification.

**`output$<id>` of a `downloadHandler` returns the path of the file it wrote.**
[TESTED - shiny 1.14.0] So an export can be unzipped and its CSVs and settings
file asserted on without a browser. A `req()` that halts inside `content` makes
that read an error, so wrap a read that is meant to be refused in `try()` and
assert on the error.

