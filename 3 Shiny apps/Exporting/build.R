# =============================================================================
# Build the local app bundle FROM tracked sources
# =============================================================================
#
# WHY THIS EXISTS
#   The previous export folder held a HAND-EDITED copy of the app, and it
#   silently drifted 45 lines ahead of the source: it carried a
#   shinylive_file_input() workaround the source never had. Every deployment
#   shipped that copy, so the published app and the file under version control
#   were different programs - and the bug being chased lived only in the one
#   nobody was reading. That folder is deleted; this script replaces it.
#
#   The staged app.R is OVERWRITTEN from the tracked source on every run and
#   compared byte for byte before export, and each app's app.json is compared
#   with its source again after. Do not edit anything under build/ -
#   it is regenerated and gitignored. Edit the source.
#
# USAGE
#   Set the working directory to the repository root, then source this file.
#   Sourcing BUILDS NOTHING - it defines the command below:
#
#     setwd("<repository root>")
#     source("3 Shiny apps/Exporting/build.R")
#
#     build_apps()     # both apps, into one bundle
#
# ONE BUNDLE, TWO APPS, ONE RUNTIME
#   The apps are served from this machine by the FluoroMAP main menu, not from
#   a web host: "0 Main menu/App server.js" serves APPS_DIR on 127.0.0.1 and the
#   launcher opens a browser at it. Both apps are exported into the same folder,
#   each into its own subdirectory, and share a single copy of webR and of every
#   R package:
#
#     build/apps/
#       shinylive/              webR, the R packages, one merged metadata.rds
#       shinylive-sw.js
#       measurement-processing/ index.html + app.json
#       multi-replicate/        index.html + app.json
#
#   This is shinylive's own mechanism, not a workaround: export() takes a
#   subdir, and download_wasm_packages() MERGES each export's packages into
#   the existing metadata.rds rather than overwriting it [read from shinylive
#   0.5.0]. Each app's index.html reaches the runtime through ../shinylive/.
#   Before this, the two apps were built separately and were identical except
#   for app.json, metadata.rds and two packages only one of them uses.
#
#   THE TWO APPS ARE ALWAYS BUILT TOGETHER. Building one alone would mean
#   either deleting the other's runtime or keeping packages it no longer
#   needs. A build takes a few minutes.
#
#   The URL paths are the subdirectory names. The apps link to each other by
#   those paths ("/multi-replicate/"), and the manifest's links name them too,
#   so renaming a subdirectory is three edits: here, both app sources, and the
#   manifest. Check manifest.js asserts the manifest's side.
#
# NO HOST HEADERS
#   The Netlify-only files (_headers, robots.txt) are not written. The
#   _headers font rule would be the fix where a host compressed the bundled fonts and
#   webR trusted the compressed Content-Length, truncating every font: plots
#   rendered with no text at all (Shiny rulebook, "The deployment is a different
#   program from the app"). The local server never compresses anything, which
#   is the same guarantee from the other side. It is restated in App server.js,
#   and that is now where it has to hold.
#
# NOTE ON PACKAGES
#   shinylive bundles a WebAssembly R plus every package the app library()s.
#   Each dependency enlarges the bundle AND lengthens the boot before R can
#   answer anything - including a file upload.
# =============================================================================

ROOT <- getwd()

APP_SRCS <- c(
  "FluoroMAP Measurement processing" =
    "3 Shiny apps/Shiny app code/Measurement processing/FluoroMAP Measurement processing.R",
  "FluoroMAP Multi-replicate analysis" =
    "3 Shiny apps/Shiny app code/Multi-replicate analysis/FluoroMAP Multi-replicate analysis.R"
)

# The URL path each app is served under. See ONE BUNDLE above before renaming.
APP_SUBDIRS <- c(
  "FluoroMAP Measurement processing"   = "measurement-processing",
  "FluoroMAP Multi-replicate analysis" = "multi-replicate"
)

APPS_DIR <- "3 Shiny apps/Exporting/build/apps"

# What shinylive writes into every app's subdirectory that the local apps never
# use. edit/ is shinylive's in-browser code editor, a second page showing the
# app source.
NOT_SHIPPED <- c("edit")

# What webR's distribution carries that nothing loads, by its path in the
# bundle. tests/ is its test suite's TypeScript declarations (.d.ts). Every file
# left out is requests an upload does not make, and sites.imagej.net answers too
# many requests from one address with 403s (IJM Book of Laws, Headless).
RUNTIME_NOT_SHIPPED <- c("shinylive/webr/tests")

missing_src <- APP_SRCS[!file.exists(APP_SRCS)]
if (length(missing_src) > 0) {
  stop("Source(s) not found:\n  ", paste(missing_src, collapse = "\n  "),
       "\nSet the working directory to the repository root and try again.")
}

# THE SHARED HELPER BLOCK MUST BE IDENTICAL IN BOTH APPS.
#
# shinylive stages exactly one file, so the helpers the two apps share are
# duplicated verbatim rather than sourced - there is no deployable alternative.
# Duplication only stays safe if something checks it, and the failures it
# prevents are silent ones: the two copies of sample_skewness had already
# drifted to different zero-variance guards, and an SEM denominator differed
# between the apps. Neither errors; both change published numbers.
check_shared_block <- function() {
  extract <- function(path) {
    lines <- readLines(path, warn = FALSE)
    from  <- grep("^# BEGIN SHARED HELPER BLOCK$", lines)
    to    <- grep("^# END SHARED HELPER BLOCK$", lines)
    if (length(from) != 1 || length(to) != 1 || to <= from) {
      stop("Shared helper block delimiters missing or malformed in: ", path)
    }
    lines[from:to]
  }
  blocks <- lapply(APP_SRCS, extract)
  if (!identical(blocks[[1]], blocks[[2]])) {
    d <- which(blocks[[1]] != blocks[[2]][seq_along(blocks[[1]])])
    stop("The SHARED HELPER BLOCK differs between the two apps.\n",
         "First differing line (", d[1], " of the block):\n",
         "  ", names(APP_SRCS)[1], ": ", blocks[[1]][d[1]], "\n",
         "  ", names(APP_SRCS)[2], ": ", blocks[[2]][d[1]], "\n",
         "Edit BOTH copies. See the block header for why it is duplicated.")
  }
  cat("shared helper block: identical in both apps (",
      length(blocks[[1]]), " lines)\n", sep = "")
}

# --- bundled-package assertion ----------------------------------------------
# shinylive::export() finds dependencies by SCANNING the source for library(x)
# with a bare symbol. It never evaluates the file, so anything dynamic is
# invisible to it:
#
#   for (p in pkgs) library(p, character.only = TRUE)   # bundles NOTHING
#
# The export succeeds, the bundle looks normal, and the app dies at boot on
# whatever machine it is opened on - with an error that reads like a platform
# fault rather than a missing package. Only counting directories by hand
# catches it.
#
# So every package named by a literal library() call must have a directory in
# the bundle, or the build stops.
# Packages that ship INSIDE shinylive's base WebAssembly image rather than as
# a directory under webr/packages/. Measured on shinylive 0.5.0 by exporting
# the real app and listing which of its nine library() names appeared:
#
#   ls <site>/shinylive/webr/packages/
#
# VERSION-SENSITIVE. Re-measure after upgrading shinylive; a package that moves
# out of the base image and is not re-measured here turns this guard into a
# false pass, which is worse than no guard.
BASE_IMAGE <- c("shiny", "bslib", "jsonlite")

# Found by PARSING, not by grepping the text. A regex over the source also
# matches library(x) written inside a comment - which this very file's
# documentation contains, and which made the first version of this guard fail
# a build over a package named "x". It is the same trap the project guidelines
# record for the brace and paren checks: those counts include comments too.
library_calls <- function(path) {
  found <- character(0)
  walk <- function(e) {
    if (is.call(e)) {
      fn <- e[[1]]
      if (is.name(fn) && as.character(fn) %in% c("library", "require") &&
          length(e) >= 2 && is.name(e[[2]])) {
        found <<- c(found, as.character(e[[2]]))
      }
    }
    if (is.call(e) || is.pairlist(e)) {
      el <- as.list(e)
      for (i in seq_along(el)) {
        # The blank in df[, 1] - and a formal with no default - is the EMPTY
        # SYMBOL, which is R's missing-argument marker. Testing it with
        # is.symbol(p) does not work: merely referencing the binding raises
        # "argument is missing" before any predicate can run. It has to be
        # forced inside tryCatch.
        ok <- tryCatch({ force(el[[i]]); TRUE }, error = function(err) FALSE)
        if (ok) walk(el[[i]])
      }
    }
  }
  for (e in parse(path)) walk(e)
  unique(found)
}

# The package directory is SHARED by every app in the bundle, so this proves
# each app's packages are present, not that they arrived for that app. That is
# the right question: at run time an app takes whatever the shared directory
# holds.
check_packages <- function(staged, site) {
  named <- setdiff(library_calls(staged), BASE_IMAGE)

  pkgdir  <- file.path(site, "shinylive", "webr", "packages")
  bundled <- if (dir.exists(pkgdir)) {
    list.dirs(pkgdir, recursive = FALSE, full.names = FALSE)
  } else character(0)

  missing <- setdiff(named, bundled)
  if (length(missing) > 0) {
    stop("These packages are library()'d but NOT in the bundle: ",
         paste(missing, collapse = ", "),
         "\nA dynamic library() call is invisible to shinylive's scanner, so",
         "\nthe export succeeds and the app dies at boot on whatever machine",
         "\nopens it. Use a literal library(name) for every dependency.")
  }
  cat("  packages: ", length(bundled), " in the bundle; ", length(named),
      " non-base library() call(s) satisfied\n", sep = "")
}

# --- which packages go in -----------------------------------------------------
#
# THE INSTALLED PACKAGES DECIDE, NOT CRAN'S NEWEST.
#
# shinylive 0.5.0 takes the app's own packages from the installed library but
# looks up what THEY need on CRAN, at the newest versions there, and then stops
# on any of those that is not installed [read from resolve_dependencies() and
# prepare_wasm_metadata()]. So a release of a package nobody here updated could
# stop the build: purrr 1.3.0 needs carrier and mirai, while the
# installed purrr and webR's copy of it, both 1.2.2, need neither.
#
# export_app() is shinylive::export() with that one lookup answered from the
# installed library, put back afterwards. Every export goes through it.
installed_dependencies <- function(pkgs, local = TRUE) {
  db   <- installed.packages()
  db   <- db[!duplicated(rownames(db)), , drop = FALSE]
  deps <- unlist(tools::package_dependencies(pkgs, db = db,
                                             which = c("Depends", "Imports"),
                                             recursive = TRUE),
                 use.names = FALSE)
  absent <- setdiff(c(pkgs, deps), rownames(db))
  if (length(absent) > 0) {
    stop("The bundle needs these packages and they are not installed: ",
         paste(absent, collapse = ", "))
  }
  # R's own packages are in webR itself
  base <- rownames(db)[db[, "Priority"] %in% "base"]
  unique(c(pkgs, setdiff(deps, base)))
}

export_app <- function(...) {
  theirs <- get0("resolve_dependencies", asNamespace("shinylive"), inherits = FALSE)
  if (!is.function(theirs) ||
      !identical(names(formals(theirs)), c("pkgs", "local"))) {
    stop("shinylive ", as.character(packageVersion("shinylive")), " no longer ",
         "finds dependencies through resolve_dependencies(pkgs, local).\n",
         "Read how it does now, and update export_app().")
  }
  utils::assignInNamespace("resolve_dependencies", installed_dependencies, "shinylive")
  on.exit(utils::assignInNamespace("resolve_dependencies", theirs, "shinylive"))
  shinylive::export(...)
}

# THE BROWSER'S COPIES CAN BE NEWER THAN THE INSTALLED ONES. webR's repository
# offers one version of each package, its newest, and the bundle takes that
# whatever is installed here. A newer copy may need a package the installed one
# does not, or a later version of one in webR's base image: the export succeeds
# and the app dies at boot. So every package in the bundle has what its own
# DESCRIPTION asks for, at the version it asks for, or the build stops.
check_dependencies <- function(site) {
  webr_dir <- file.path(site, "shinylive", "webr")
  fields   <- c("Package", "Version", "Depends", "Imports")
  descs    <- list()
  add      <- function(lines) {
    d <- read.dcf(textConnection(lines), fields = fields)[1, ]
    descs[[d[["Package"]]]] <<- d
  }

  # webR's base image first, so a package fetched as well is judged as fetched
  meta <- jsonlite::fromJSON(file.path(webr_dir, "library.js.metadata"))$files
  gz   <- file.path(webr_dir, "library.data.gz")
  data <- memDecompress(readBin(gz, "raw", file.size(gz)), type = "gzip")
  for (row in grep("^/[^/]+/DESCRIPTION$", meta$filename)) {
    add(strsplit(rawToChar(data[(meta$start[row] + 1):meta$end[row]]), "\n")[[1]])
  }
  fetched <- list.files(file.path(webr_dir, "packages"), pattern = "\\.tgz$",
                        recursive = TRUE, full.names = TRUE)
  for (tgz in fetched) {
    desc <- grep("^[^/]+/DESCRIPTION$", untar(tgz, list = TRUE), value = TRUE)
    tmp  <- tempfile()
    untar(tgz, files = desc, exdir = tmp)
    add(readLines(file.path(tmp, desc), warn = FALSE))
    unlink(tmp, recursive = TRUE)
  }

  have <- vapply(descs, function(d) d[["Version"]], character(1))
  r_ver <- shinylive:::WEBR_R_VERSION
  own  <- rownames(installed.packages(priority = "base"))
  # webR itself holds R, R's own packages and the package webr, which httpuv's
  # shim imports, and lists none of them in the index above
  have <- c(have, R = r_ver, setNames(rep(r_ver, length(own)), own),
            webr = LICENSES_FOR[["webR"]])

  wrong <- character(0)
  for (d in descs) {
    needs <- c(d[["Depends"]], d[["Imports"]])
    needs <- trimws(unlist(strsplit(needs[!is.na(needs)], ",")))
    for (n in needs[nzchar(needs)]) {
      name <- sub("[[:space:](].*$", "", n)
      if (!name %in% names(have)) {
        wrong <- c(wrong, paste0(d[["Package"]], " ", d[["Version"]], " needs ",
                                 name, ", which is not in the bundle"))
      } else if (grepl(">=", n, fixed = TRUE)) {
        least <- gsub("^.*>=[[:space:]]*|[[:space:]]*\\).*$", "", n)
        if (package_version(have[[name]]) < package_version(least)) {
          wrong <- c(wrong, paste0(d[["Package"]], " ", d[["Version"]], " needs ",
                                   name, " ", least, " or later, and the bundle has ",
                                   have[[name]]))
        }
      }
    }
  }
  if (length(wrong) > 0) {
    stop("The bundle's packages do not fit together, and the app would die at ",
         "boot:\n  ", paste(wrong, collapse = "\n  "),
         "\nUpdate the installed packages to the versions webR offers, or wait ",
         "for a webR\nrelease that carries what they need.")
  }
  cat("  dependencies: ", length(descs), " packages, ", length(fetched),
      " of them fetched, each with what it needs\n", sep = "")
}

# THE SHIPPED COPY IS CHECKED AGAINST THE SOURCE, NOT ONLY THE STAGED ONE.
# app.json is what the browser actually runs, and the staging check above
# proves only what went IN to the export. An app.json that differs from the
# tracked file is the hand-edited-export failure this script exists for.
check_app_json <- function(src, appdir) {
  files <- jsonlite::fromJSON(file.path(appdir, "app.json"),
                              simplifyDataFrame = FALSE)
  names <- vapply(files, function(f) f$name, character(1))
  if (!identical(names, "app.R")) {
    stop("app.json in ", appdir, " should carry app.R alone, but carries: ",
         paste(names, collapse = ", "))
  }
  source <- rawToChar(readBin(src, "raw", file.size(src)))
  Encoding(source) <- "UTF-8"
  if (!identical(files[[1]]$content, source)) {
    stop("app.json in ", appdir, " does not match its source: ", src)
  }
  cat("  app.json: matches ", basename(src), "\n", sep = "")
}

# --- third-party licenses ------------------------------------------------------
#
# EVERYTHING IN THE BUNDLE BUT THE TWO app.json FILES IS OTHER PEOPLE'S
# SOFTWARE: R, webR, shinylive's web assets and every R package, under their
# own licenses (GPL-2/GPL-3, MIT, BSD, Apache, OFL for the fonts). They ship
# inside the bundle, in licenses/, so they travel with the binaries they cover
# and stay out of the FluoroMAP plugin folder.
#
# What is written, all of it read from the bundle being shipped:
#   README.txt        one row per component: version, license, where its text is
#   packages/         each package's own LICENSE file, where it has one (MIT
#                     and BSD put the copyright holder there)
#   license texts/    the standard texts the License fields name, from this R
#                     installation's share/licenses
#   webR LICENSE.md, shinylive LICENSE.txt   copied from LICENSES_SRC
#
# THE PACKAGES COME FROM TWO PLACES. Those an app library()s are .tgz archives
# under webr/packages/. shiny, bslib, jsonlite and their dependencies are in
# webR's base image, packed into webr/library.data.gz, whose file index is
# library.js.metadata (byte offsets into the gunzipped data). Reading only the
# first would leave shiny itself without a notice.
#
# webR's and shinylive's licenses are not in the bundle at all. They are kept
# in LICENSES_SRC, fetched from the release tags in LICENSES_FOR, and the build
# stops when the bundle's versions move on from those tags.
LICENSES_SRC <- "3 Shiny apps/Exporting/Licenses"
LICENSES_FOR <- c(webR = "0.6.0", shinylive = "0.10.12")

# THE SOURCE OF A GPL DEVELOPMENT BUILD, pinned to the commit the bundle's copy
# was built from. GPL section 6 needs that exact source to be reachable, and
# CRAN does not hold a development build. httpuv is webR's shim, which names no
# URL: its bundled DESCRIPTION carries the Remotes: line commit 5558cf7 added,
# the newest on the webr branch. The build stops if the bundle's version moves
# on from the one the commit was checked against. The MIT development builds
# (shiny, later, sass) carry no source obligation and keep their own URL.
DEV_SOURCES <- list(
  httpuv = c(version = "1.6.6.9000",
             source  = "https://github.com/r-wasm/httpuv/tree/5558cf7aa7dbc840ce2e2c52ed9e473075f002a3")
)

write_licenses <- function(site) {
  webr_dir <- file.path(site, "shinylive", "webr")

  # Versions, from the bundle itself.
  mjs <- readLines(file.path(webr_dir, "webr.mjs"), warn = FALSE)
  webr_ver <- regmatches(mjs, regexpr("webr\\.r-wasm\\.org/v[0-9.]+/", mjs))
  webr_ver <- unique(gsub("^webr\\.r-wasm\\.org/v|/$", "", webr_ver))
  sl_ver   <- shinylive:::assets_version()
  r_ver    <- shinylive:::WEBR_R_VERSION
  if (!identical(webr_ver, LICENSES_FOR[["webR"]]) ||
      !identical(sl_ver, LICENSES_FOR[["shinylive"]])) {
    stop("The bundle is webR ", paste(webr_ver, collapse = "/"), " and shinylive ",
         sl_ver, ", but the licenses in ", LICENSES_SRC, " were fetched for webR ",
         LICENSES_FOR[["webR"]], " and shinylive ", LICENSES_FOR[["shinylive"]],
         ".\nFetch both again from those projects' release tags and update ",
         "LICENSES_FOR.")
  }

  out <- file.path(site, "licenses")
  unlink(out, recursive = TRUE)
  dir.create(file.path(out, "packages"), recursive = TRUE)
  dir.create(file.path(out, "license texts"))

  pkgs <- list()
  add_pkg <- function(desc_text, license_text, where) {
    d <- read.dcf(textConnection(desc_text),
                  fields = c("Package", "Version", "License", "URL"))
    has <- !is.null(license_text)
    if (has) {
      writeLines(license_text, file.path(out, "packages",
                 paste0(d[1, "Package"], " LICENSE.txt")), useBytes = TRUE)
    }
    pkgs[[d[1, "Package"]]] <<- c(d[1, ], where = where, file = has)
  }

  # 1. The archives under webr/packages/.
  for (tgz in list.files(file.path(webr_dir, "packages"), pattern = "\\.tgz$",
                         recursive = TRUE, full.names = TRUE)) {
    members <- untar(tgz, list = TRUE)
    want <- members[grepl("^[^/]+/(DESCRIPTION|LICEN[CS]E(\\.md)?)$", members)]
    tmp <- tempfile()
    untar(tgz, files = want, exdir = tmp)
    desc <- want[grepl("/DESCRIPTION$", want)]
    lic  <- want[!grepl("/DESCRIPTION$", want)]
    add_pkg(readLines(file.path(tmp, desc), warn = FALSE),
            if (length(lic)) readLines(file.path(tmp, lic[1]), warn = FALSE),
            "fetched at run time")
    unlink(tmp, recursive = TRUE)
  }

  # 2. webR's base image.
  meta <- jsonlite::fromJSON(file.path(webr_dir, "library.js.metadata"))$files
  gz   <- file.path(webr_dir, "library.data.gz")
  data <- memDecompress(readBin(gz, "raw", file.size(gz)), type = "gzip")
  slice <- function(row) {
    rawToChar(data[(meta$start[row] + 1):meta$end[row]])
  }
  for (row in grep("^/[^/]+/DESCRIPTION$", meta$filename)) {
    pkg  <- sub("^/([^/]+)/DESCRIPTION$", "\\1", meta$filename[row])
    lrow <- match(paste0("/", pkg, c("/LICENSE", "/LICENCE", "/LICENSE.md")),
                  meta$filename)
    lrow <- lrow[!is.na(lrow)]
    add_pkg(strsplit(slice(row), "\n")[[1]],
            if (length(lrow)) strsplit(slice(lrow[1]), "\n")[[1]],
            "webR base image")
  }

  # 3. The standard texts any License field names. R and the webR binaries are
  # GPL-2 and GPL-3 whatever the packages say. "GPL (>= 2)" means either.
  fields  <- vapply(pkgs, function(p) p[["License"]], character(1))
  texts   <- list.files(R.home("share/licenses"))
  texts   <- texts[texts != "license.db"]
  needed  <- c("GPL-2", "GPL-3")
  for (t in texts) {
    pat <- paste0("(^|[^A-Za-z])", gsub("([.+])", "\\\\\\1", t), "($|[^0-9.])")
    if (any(grepl(pat, fields))) needed <- c(needed, t)
  }
  if (any(grepl("(^|[^L])GPL \\(>= ?2", fields))) needed <- c(needed, "GPL-2", "GPL-3")
  if (any(grepl("(^|[^L])GPL \\(>= ?3", fields))) needed <- c(needed, "GPL-3")
  if (any(grepl("LGPL \\(>= ?2", fields))) needed <- c(needed, "LGPL-2", "LGPL-2.1", "LGPL-3")
  if (any(grepl("Apache", fields))) needed <- c(needed, "Apache-2.0")
  needed <- sort(unique(needed))
  file.copy(file.path(R.home("share/licenses"), needed),
            file.path(out, "license texts", paste0(needed, ".txt")))

  file.copy(file.path(LICENSES_SRC, "webR LICENSE.md"), out)
  file.copy(file.path(LICENSES_SRC, "shinylive LICENSE.txt"), out)

  # 4. The index.
  pkgs <- pkgs[order(tolower(names(pkgs)))]

  # A version ending .8000 or .9000 is a development build, not a CRAN
  # release, so CRAN does not hold its source. Each one is listed with the URL
  # field of its own DESCRIPTION, which is usually a project website rather
  # than a source repository, or with its pinned source from DEV_SOURCES.
  dev <- Filter(function(p) grepl("\\.[89][0-9]{3}$", p[["Version"]]), pkgs)
  dev_lines <- vapply(names(dev), function(n) {
    pin <- DEV_SOURCES[[n]]
    if (!is.null(pin)) {
      if (!identical(dev[[n]][["Version"]], pin[["version"]])) {
        stop("The bundle's ", n, " is ", dev[[n]][["Version"]], ", but its ",
             "source in DEV_SOURCES was pinned for ", pin[["version"]],
             ".\nFind the commit this build came from and update DEV_SOURCES.")
      }
      return(sprintf("             %-12s %-12s %s", n, dev[[n]][["Version"]], pin[["source"]]))
    }
    url <- dev[[n]][["URL"]]
    url <- if (is.na(url)) "(no URL in its DESCRIPTION)" else trimws(strsplit(url, ",")[[1]][1])
    sprintf("             %-12s %-12s %s", n, dev[[n]][["Version"]], url)
  }, character(1))
  row_of <- function(name, ver, lic, where) {
    sprintf("  %-16s %-12s %-34s %s", name, ver, lic, where)
  }
  lines <- c(
    "Third-party software in the FluoroMAP analysis apps",
    "===================================================",
    "",
    "The two analysis apps run R inside the browser. Everything in the folder",
    "above this one except the two app.json files is other people's software,",
    "distributed with FluoroMAP under the licenses listed here. FluoroMAP's own",
    "license is LICENSE.txt in the FluoroMAP plugin folder.",
    "",
    "Standard license texts are in 'license texts'. A package's own LICENSE",
    "file, which for MIT and BSD names its copyright holder, is in 'packages'.",
    "",
    "Runtime",
    "-------",
    row_of("R", r_ver, "GPL-2 | GPL-3", "license texts/GPL-2.txt, GPL-3.txt"),
    row_of("webR", webr_ver, "GPL-3 (binaries); see file", "webR LICENSE.md"),
    row_of("shinylive", sl_ver, "MIT", "shinylive LICENSE.txt"),
    "",
    "webR LICENSE.md also lists what the webR binaries contain,",
    "including the Noto fonts (SIL Open Font License), PCRE2, XZ Utils and the",
    "compiler runtime libraries, with links to each one's source.",
    "",
    sprintf("R packages (%d)", length(pkgs)),
    "--------------",
    row_of("package", "version", "license", "how it is loaded"),
    vapply(names(pkgs), function(n) {
      p <- pkgs[[n]]
      row_of(n, p[["Version"]], p[["License"]],
             paste0(p[["where"]], if (p[["file"]] == "TRUE") "; packages/" else ""))
    }, character(1)),
    "",
    "Source code",
    "-----------",
    paste0("  R          https://cran.r-project.org/src/base/R-4/R-", r_ver, ".tar.gz"),
    paste0("  webR       https://github.com/r-wasm/webr/tree/v", webr_ver),
    paste0("  shinylive  https://github.com/posit-dev/shinylive/tree/v", sl_ver),
    "  packages   built for WebAssembly by the webR project from the CRAN",
    "             sources of the versions above: https://cran.r-project.org/package=<name>",
    if (length(dev)) c(
    "             except these development builds, which are not CRAN releases.",
    "             Each is listed with the address its own DESCRIPTION gives,",
    "             or, for a GPL one, its source at the commit it was built from:",
    dev_lines)
  )
  con <- file(file.path(out, "README.txt"), open = "wb")
  writeBin(charToRaw(paste0(paste(lines, collapse = "\n"), "\n")), con)
  close(con)

  cat("  licenses: ", length(pkgs), " packages, ", length(needed),
      " license texts -> ", out, "\n", sep = "")
}

# --- staging -----------------------------------------------------------------
#
# STAGING LIVES IN tempdir(), OUTSIDE THE REPOSITORY, AND THAT IS LOAD-BEARING.
#
# shinylive::export() finds an app's packages with renv::dependencies(), and
# renv HONOURS .gitignore. Staging inside the repo under a path this project
# ignores therefore makes renv skip the directory, find no dependencies, and
# produce a bundle with ZERO packages. The export still succeeds and the site
# still looks normal - the app just dies at boot on whatever machine opens it,
# with an error that reads like a platform fault.
#
# Measured, not assumed:
#   renv::dependencies("<repo>/.../staging")                 -> character(0)
#   same directory, with the ignore rule removed             -> all 9 packages
#
# tempdir() has no ignore file and cannot acquire one.
stage_app <- function(src, label) {
  staging <- file.path(tempdir(), "fluoromap_staging",
                       gsub("[^A-Za-z0-9]", "_", label))

  # The staging directory holds exactly one file. shinylive::export() bundles
  # EVERY file in appdir, so a stray CSV or a second script would ship
  # alongside the app.
  unlink(staging, recursive = TRUE)
  dir.create(staging, recursive = TRUE, showWarnings = FALSE)

  # file.copy rather than readLines/writeLines: a round trip through R's text
  # connections would rewrite line endings.
  if (!file.copy(src, file.path(staging, "app.R"), overwrite = TRUE)) {
    stop("Could not stage app.R from: ", src)
  }

  staged <- file.path(staging, "app.R")
  if (!identical(readBin(src, "raw", file.size(src)),
                 readBin(staged, "raw", file.size(staged)))) {
    stop("Staged app.R does not match the source byte for byte: ", src)
  }
  cat("  staged ", src, " (", file.size(staged), " bytes)\n", sep = "")
  staging
}

# --- build commands ----------------------------------------------------------

build_apps <- function() {
  # Checked before every export, so a drifted helper block stops the build
  # rather than shipping two apps that compute a statistic differently.
  check_shared_block()

  # Cleared ONCE, then both apps go in. Clearing per app would delete the
  # first app's runtime under it.
  unlink(APPS_DIR, recursive = TRUE)
  # A build that stops part way is deleted. Its app.json files already match
  # the source, which is all ship.sh reads of the bundle, so a runtime missing
  # its licenses or still holding what is not shipped would pass and ship.
  built <- FALSE
  on.exit(if (!built) unlink(APPS_DIR, recursive = TRUE), add = TRUE)

  for (label in names(APP_SRCS)) {
    cat("\n=== ", label, " -> /", APP_SUBDIRS[[label]], "/ ===\n", sep = "")
    staging <- stage_app(APP_SRCS[[label]], label)
    # The title is the browser tab's. Without it every app's tab reads
    # "Shiny App", and an operator with both open cannot tell them apart.
    export_app(appdir = staging, destdir = APPS_DIR,
               subdir = APP_SUBDIRS[[label]],
               template_params = list(title = label))
    check_packages(file.path(staging, "app.R"), APPS_DIR)
    check_app_json(APP_SRCS[[label]],
                   file.path(APPS_DIR, APP_SUBDIRS[[label]]))
  }
  check_dependencies(APPS_DIR)

  for (sub in APP_SUBDIRS) {
    unlink(file.path(APPS_DIR, sub, NOT_SHIPPED), recursive = TRUE)
  }
  # Asserted, because an unlink() of a path that is not there succeeds quietly:
  # the first version of this pointed at the bundle root, where edit/ is not.
  left <- list.dirs(APPS_DIR, full.names = FALSE)
  left <- left[basename(left) %in% NOT_SHIPPED]
  if (length(left) > 0) {
    stop("Still in the bundle after removal: ", paste(left, collapse = ", "))
  }
  unlink(file.path(APPS_DIR, RUNTIME_NOT_SHIPPED), recursive = TRUE)
  left <- RUNTIME_NOT_SHIPPED[file.exists(file.path(APPS_DIR, RUNTIME_NOT_SHIPPED))]
  if (length(left) > 0) {
    stop("Still in the bundle after removal: ", paste(left, collapse = ", "))
  }

  write_licenses(APPS_DIR)
  built <- TRUE

  files <- list.files(APPS_DIR, recursive = TRUE, all.files = TRUE)
  mb    <- sum(file.size(file.path(APPS_DIR, files))) / 1024^2
  cat("\nBuilt ", APPS_DIR, ": ", length(files), " files, ",
      sprintf("%.1f", mb), " MB\n", sep = "")
  cat("Open it from the FluoroMAP main menu. The launcher serves this folder\n")
  cat("when it runs from the repository.\n")
  invisible(APPS_DIR)
}

cat("FluoroMAP build commands loaded. Nothing has been built yet.\n\n")
cat("  build_apps()     ->  ", APPS_DIR, "\n", sep = "")
