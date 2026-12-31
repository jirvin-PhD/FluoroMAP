# Licensing

This file covers this repository and what the FluoroMAP update site installs
into Fiji. It is installed as `plugins/FluoroMAP/LICENSING.txt`.

`LICENSE.txt` holds the GNU General Public License text verbatim and must not be
edited. This file says what that license covers.

## FluoroMAP: GNU General Public License v3.0 or later

Copyright (C) 2026 University of Rochester

Everything FluoroMAP installs is licensed under the GNU General Public License,
either version 3 of the License, or (at your option) any later version. The
exceptions are the third-party components listed below. The license covers:

| installed at | what |
|---|---|
| `plugins/FluoroMAP/` | every `.ijm` macro and `.js` script, the `README.txt` files, `FluoroMAP-helpers.jar` (compiled from the `.groovy` helpers in `Shared scripts/`), `Build.txt` and this file |
| `plugins/FluoroMAP_.jar` | the Plugins menu entry |
| `images/FluoroMAP/` | `FluoroMAP cute logo.png`, FluoroMAP's logo, and the pictures in `Channel type examples/` |
| `lib/FluoroMAP/` | `Colocalization.cpproj`, the CellProfiler pipeline, the two pinned files of each Cellpose model in `Cellpose environments/`, Nellie's pinned files in `Nellie environment/`, cp_measure's two pinned files in `cp_measure environment/`, the agent skill in `agent skill/`, and the two apps' source (the `app.json` files in `Apps/`) |

Full text: `LICENSE.txt`, installed beside the macros, or
<https://www.gnu.org/licenses/gpl-3.0.txt>

**Source for the compiled helpers.** `FluoroMAP-helpers.jar` is compiled from
the `.groovy` files in `Shared scripts/`, which the update site does not
install. They are in this repository, and each release's complete source is
published in its Zenodo record (<https://doi.org/10.5281/zenodo.25755005>). `Build.txt` names the revision an installation was built from.

**SHOC image alignment.** Channel alignment and drift correction in `1 Setup.ijm`,
five of the scripts installed from `Shared scripts/` (`Image metadata.js`,
`Offsets plot.js`, `Offsets windows.js`, `Program settings.js` and
`Sampling calculator.js`), and `Correlation.groovy`, compiled into
`FluoroMAP-helpers.jar`, are SHOC image alignment's, copied from its
build `78158988878b`. SHOC image alignment is Copyright (C) 2026 University of
Rochester, as FluoroMAP is, under the same GPL-3.0-or-later, so they are covered
above and carry no other terms.

In plain terms: you may use, study, modify and share this software freely,
including commercially. If you distribute it, modified or not, you must pass on
the same freedoms: ship the source, keep it under the GPL, and state what you
changed. Running it on your own images and publishing the results carries no
obligation at all, and your data and your findings remain entirely your own.

## The rest of this repository

The program's source files, `ship.sh` and `verify.sh` are under the same GPL
license. `Documentation/`, which an archive of the code leaves
out, is under the Creative Commons Attribution 4.0 International license, as
`Documentation/LICENSE.md` says.

## Third-party components that ship

### BaSiCPy (MIT)

`plugins/FluoroMAP/1 ROI selection/Flat-field estimation.js`, the flat-field
estimation, is in part a JavaScript translation of **BaSiCPy**
(https://github.com/peng-lab/BaSiCPy, release 2.0.0). BaSiCPy is under the MIT
License, which permits including it in a GPL-3.0 program. The file is
distributed under the GPL-3.0-or-later with the rest of FluoroMAP. The translated
portions also remain available under the MIT License: the file's header carries
BaSiCPy's copyright notice and permission text in full, with a list of what was
changed from the original. BaSiCPy's license file is installed verbatim at
`plugins/FluoroMAP/licenses/BaSiCPy LICENSE.txt`.

The original BaSiC (https://github.com/marrlab/BaSiC) and its Fiji plugin are
under CC BY-NC-ND 4.0, which permits neither derivatives nor inclusion in a
GPL program. Nothing in FluoroMAP is taken from them.

### The information icon (public domain)

`images/FluoroMAP/Info icon.png` is rendered from
[File:Information icon.svg](https://commons.wikimedia.org/wiki/File:Information_icon.svg)
on Wikimedia Commons, which its author, El T, released into the public domain.
It carries no conditions; the credit here is a courtesy.

### The analysis apps' runtime (various)

`lib/FluoroMAP/Apps/` is a shinylive export of the two Shiny analysis apps.
Apart from the two `app.json` files, which are FluoroMAP's, everything in it is
other people's software: R, webR, shinylive's web assets and the R packages,
under their own licenses (GPL-2, GPL-3, MIT, BSD, Apache-2.0, and OFL for the
fonts). Their license texts are installed with them in
`lib/FluoroMAP/Apps/licenses/`, whose `README.txt` lists each component's
version, its license and where the license text is.

## What FluoroMAP uses but does not ship

FluoroMAP runs inside Fiji and installs no part of it. Its macros run Fiji's
commands: ImageJ's own commands, the Bio-Formats importer, Analyze Skeleton
(2D/3D), Skeletonize (2D/3D) and Find Connected Regions. Its helpers and
scripts also call Fiji's libraries directly:

| library | license |
|---|---|
| ImageJ 1.x | public domain |
| ImageJ2 (`net.imagej`) | BSD-2-Clause |
| Bio-Formats | GPL-2.0-or-later (`formats-gpl`), BSD-2-Clause (`formats-api`) |
| VIB-lib (Find Connected Regions) | GPL-3.0-or-later |
| JTransforms 2.4 | MPL-1.1 / GPL-2.0-or-later / LGPL-2.1-or-later |

All of these are compatible with the GPL-3.0-or-later. VIB-lib is GPL-3.0-or-later
itself, so the helpers could not be relicensed under a permissive license while
they call it.

Colocalization hands `Colocalization.cpproj` to **CellProfiler**
(BSD-3-Clause), a separate program the user installs.

### Cellpose segmentation: downloaded at first use, not shipped

Cellpose segmentation installs its software on the user's machine the first
time a model is used, from each project's own source, into one folder of the
user's home (`.local/share/appose/fluoromap/`). Thresholded segmentation's
Cellpose borders method uses the same two models and installs the same way,
into the same folder. None of it is in FluoroMAP's
installation or on its update site. FluoroMAP ships only its own two pinned
files for each model, a `pixi.toml` and a `pixi.lock` that name the versions.

| component | version | license | reaches the user |
|---|---|---|---|
| Appose (Java) | 0.12.0 | BSD-2-Clause | ships with Fiji |
| Appose (Python) | 0.12.0 | BSD-2-Clause | downloaded, PyPI |
| pixi | 0.58.0 | BSD-3-Clause | downloaded by Appose, GitHub releases |
| Cellpose | 4.2.1.1 and 3.1.1.3 | BSD-3-Clause | downloaded, PyPI |
| Python, PyTorch and the packages they need | as pinned in each `pixi.lock` | each its own (Python: PSF; PyTorch and NumPy: BSD-3-Clause) | downloaded, conda-forge and PyPI |
| Cellpose-SAM weights `cpsam` | Hugging Face `mouseland/cellpose-sam`, revision `7c61431b` | the repository is tagged BSD-3-Clause | downloaded, checked by SHA-256 |
| cyto3 weights | cellpose.org | no separate terms stated | downloaded, checked by SHA-256 |

**The models' training data is non-commercial.** Cellpose's README states: "All
Cellpose models are trained on data that is licensed under CC-BY-NC." FluoroMAP
does not redistribute the weights, but anyone using these models, commercially
above all, should read that statement and Cellpose's own terms.

### Nellie: downloaded at first use, not shipped

Mitochondrial morphology (Nellie) installs Nellie the same way, the first time
it runs, into the same folder (`nellie/`). FluoroMAP ships only its pinned
files: a `pixi.toml`, a `pixi.lock` and `napari-placeholder/`, an empty package
that stands in for napari, which Nellie requires but its measuring code never
imports. The helper that runs Nellie, `Nellie.groovy`, subclasses one of
Nellie's classes (`Label`) at run time. It holds no copy of Nellie's code.

| component | version | license | reaches the user |
|---|---|---|---|
| Nellie | 1.0.4 (commit d638a7c) | CC BY 4.0 | downloaded, PyPI |
| Python and the packages Nellie needs | as pinned in its `pixi.lock` | each its own (Python: PSF; NumPy, SciPy, scikit-image and pandas: BSD-3-Clause) | downloaded, conda-forge and PyPI |

**Attribution, as CC BY 4.0 asks.** Nellie (c) 2024 by Austin E. Y. T.
Lefebvre, licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/),
from https://github.com/aelefebv/nellie. FluoroMAP changes how two of its steps
are applied: its threshold is taken over the selection's outline, and its image
is zeroed outside the outline before it labels objects. Every run's settings
record states both changes and the version, and cites Lefebvre et al., Nature
Methods 22:751 (2025).

### cp_measure: downloaded at first use, not shipped

The cp_measure measurement installs cp_measure the same way, the first time it
runs, into the same folder (`cp_measure/`). FluoroMAP ships only its two pinned
files, a `pixi.toml` and a `pixi.lock`. The helper that runs it,
`CpMeasure.groovy`, calls cp_measure's own functions at run time and holds no
copy of its code.

| component | version | license | reaches the user |
|---|---|---|---|
| cp_measure | 0.4.0 | MIT, "Copyright (c) 2025 Alán F. Muñoz" | downloaded, PyPI |
| centrosome | 1.3.4 | BSD-3-Clause, Broad Institute | downloaded, PyPI |
| mahotas | 1.4.19 | MIT (its PyPI metadata; its wheel carries no license file) | downloaded, PyPI |
| Python and the other packages cp_measure needs | as pinned in its `pixi.lock` | each its own (Python: PSF; NumPy, SciPy and scikit-image: BSD-3-Clause) | downloaded, conda-forge and PyPI |

The MIT and BSD-3-Clause licenses permit use from a GPL-3.0 program. Every
run's settings record names cp_measure's version and cites Muñoz et al.,
arXiv:2507.01163 (2025), as cp_measure asks.

Appose's license is taken from the releases FluoroMAP uses (the Java jar's own
`pom.xml` and the `LICENSE.txt` at its `appose-0.12.0` tag, and PyPI's metadata
for the Python package), all BSD-2-Clause. The project's website gives Apache
2.0 instead, which does not match these releases.
