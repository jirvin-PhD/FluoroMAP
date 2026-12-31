# FluoroMAP

> **Want an AI agent to run FluoroMAP on your images?** Install FluoroMAP, then see [Running it with an AI agent](#running-it-with-an-ai-agent). The guide the agent follows is in `Agent skill/fluoromap/`, and it comes with the program.

> **Changing this code, or pointing a coding agent at it? Get these two resources first.** They are published separately, and both are strongly recommended for any FluoroMAP development:
>
> - **FluoroMAP project guidelines**, <https://doi.org/10.5281/zenodo.25758472>: how the code is organized, and the rules that must hold when you change it.
> - **IJM Book of Laws**, <https://doi.org/10.5281/zenodo.25757456>: how the ImageJ macro language really behaves, with a lint that finds its documented mistakes in a macro.
>
> Most mistakes in this code raise no error: a macro runs to the end and writes plausible numbers that are wrong. These two exist to prevent that. In the [GitHub repository](https://github.com/jirvin-PhD/FluoroMAP), `Documentation/` holds the copies that match this version of the code. The Zenodo archive and GitHub's own zip leave that folder out, so there take both from their records above.
>
> **Working through a coding agent?** The person directing it may never open this page, so agents are asked to mention both resources, with their DOIs, at the start of their first reply. `AGENTS.md` is where an agent starts.

FluoroMAP is an analysis platform for quantitative fluorescence microscopy, built as ImageJ macros with locally hosted Shiny apps for downstream analysis. It takes an experiment folder from raw images to per-cell measurements, statistics and plots, and records every setting it used beside its results.

- **Preparing images:** channel alignment, flat-field correction, z stacks, joining time series and drift correction.
- **Finding cells:** thresholded segmentation with Smart settings, Cellpose (Cellpose-SAM or cyto3), or hand-drawn selections.
- **Measuring:** intensity, colocalization, dispersion, outline shape, nuclei and the nuclear/cytoplasmic ratio, mitochondria, puncta and other structures, on single images, z stacks, time series and z stacks over time. Object tracking, FRAP and FDAP, and fluorescence lifetime have programs of their own.
- **Analyzing:** two apps that run in your browser from the main menu, for processing one replicate and for statistics and plots across replicates.

## Install

FluoroMAP runs inside [Fiji](https://fiji.sc).

1. In Fiji, choose **Help > Update**.
2. Choose **Manage update sites**, tick **FluoroMAP**, and close the list.
3. Choose **Apply changes**, then restart Fiji.

**Plugins > FluoroMAP** opens the main menu. FluoroMAP needs a Fiji that runs Java 21. It was developed and tested with Fiji 2.18 (ImageJ 1.54p) on Windows 11.

Cellpose segmentation is optional. The first time you press a model, FluoroMAP downloads its software and weights into your home folder, and needs no Python or administrator rights. Cellpose-SAM is about 1.5 GB to download and cyto3 about 0.4 GB, and both take about 2.6 GB on disk. On Windows or Linux with a graphics card it can use, the first one also downloads its GPU version, 2 to 3.5 GB more.

## Running it with an AI agent

An AI agent that can open files and run programs on your computer can take a folder of images to per-cell measurements, figures and a written brief. On FluoroMAP's main menu choose **Use with an AI agent**, at the bottom, copy the message and paste it into the agent. A chat website cannot do this. The agent asks about your images first, and shows you the cell outlines before it measures anything.

The agent may send your images, file names and results to the company that runs it. Do not use it with sensitive data unless your institution has approved that agent for it. This has been tested on Windows only.

## What is in this repository

| folder | what it holds |
|---|---|
| `0 Main menu/` | the launcher and the menu |
| `1 ROI selection/` | Setup, image processing and segmentation |
| `2 Measurement routines/` | the measurement programs, each with a README |
| `3 Shiny apps/` | the two analysis apps and their build |
| `Shared scripts/` | shared window scripts, the compiled helpers and the pinned Cellpose environments |
| `Agent skill/` | the guide, scripts and example settings an AI agent runs FluoroMAP with |
| `Update site/` | the Plugins menu entry |
| `Documentation/` | how the code is organized and the rules for changing it. Not in a zip of the code |

## Changing the code

Start from a clone of the [GitHub repository](https://github.com/jirvin-PhD/FluoroMAP), which has the documents. Read `Documentation/FluoroMAP project guidelines.md` first. It maps the code and says what must not be broken. Before writing ImageJ macro code, read `Documentation/IJM Book of Laws.md`, which records how the macro language really behaves, starting with its *Most common mistakes*. A coding agent starts at `AGENTS.md`, which says what to read for each kind of change and what to check before a change is done.

ImageJ macros cannot share code, so many functions are copied by hand between programs. After any structural edit, run `./verify.sh` from the repository root. It checks that every copy still matches, along with the syntax and the wiring between programs. Set `FIJI_DIR` to your Fiji folder to include the script engine checks.

```bash
FIJI_DIR="C:/path/to/Fiji" ./verify.sh
```

## Building from source

You only need this to change FluoroMAP. To use it, install it from its update site.

`ship.sh` compiles the helpers, builds the installed layout from this folder and copies it into a Fiji folder. Close Fiji first. Give it the Fiji folder that holds `jars` and `plugins`:

```bash
FIJI_DIR="/path/to/Fiji" bash ship.sh
```

It is one script, written for Windows, macOS and Linux and tested on Windows 11. It works from a git clone or an unpacked archive, and needs:

- **bash**. On Windows, use Git Bash, which comes with Git for Windows.
- **gawk**. Git for Windows includes it. On a Mac, `brew install gawk`.
- **Fiji with Java included**, as its standard downloads have. The helpers are compiled with Fiji's own Java.

The two analysis apps come here as source, not built. Build them before the first `ship.sh`, and again after changing an app. `--no-apps` stages everything but the apps. Building needs R and an internet connection. In R, with this folder as the working directory:

```r
install.packages(c("remotes", "shiny", "bslib", "dplyr", "tidyr", "ggplot2", "ggbeeswarm",
                   "ggridges", "sortable", "zip", "jsonlite", "DT"))
remotes::install_version("shinylive", "0.5.0", upgrade = "never")
source("3 Shiny apps/Exporting/build.R")
build_apps()
```

- **Use shinylive 0.5.0**, not CRAN's newest: the build is written for it, and stops on another version's runtime. The apps were built with R 4.6.1.
- The first build downloads shinylive's web files, about 430 MB. Later builds reuse them.
- The apps' R packages come from webR's own repository at the versions it offers that day, so a later build can hold newer ones. The build checks that they fit together, and stops and says why if they do not.

`bash ship.sh --help` lists the other options. `--dry-run` shows what would change and writes nothing to Fiji.

## Citing FluoroMAP

Cite FluoroMAP as <https://doi.org/10.5281/zenodo.25755005>. `CITATION.cff` holds the full citation.

Published separately:

| what | DOI |
|---|---|
| FluoroMAP example image sets, to learn the program with | <https://doi.org/10.5281/zenodo.25758828> |
| FluoroMAP project guidelines | <https://doi.org/10.5281/zenodo.25758472> |
| IJM Book of Laws | <https://doi.org/10.5281/zenodo.25757456> |
| SHOC image alignment, FluoroMAP's channel alignment as a plugin of its own | <https://doi.org/10.5281/zenodo.25756899> |

## License

Copyright (C) 2026 University of Rochester.

The program is licensed under the GNU General Public License, version 3 or later (`LICENSE.txt`). `Documentation/`, in the GitHub repository, is licensed under Creative Commons Attribution 4.0 International. `LICENSING.md` lists what each covers and the third-party components.
