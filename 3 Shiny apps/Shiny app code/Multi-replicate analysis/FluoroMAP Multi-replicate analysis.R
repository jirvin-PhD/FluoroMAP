# =============================================================================
# FluoroMAP Multi-replicate analysis - Cross-Experiment Summary & Visualization
# =============================================================================
#
# PURPOSE
#   Companion app to FluoroMAP. Takes per-cell "Replicate Data" CSVs exported
#   by FluoroMAP (one per biological replicate) and provides multi-replicate
#   analysis. Per-replicate condition means are computed from the individual
#   values (a preprocessing step); the replicate is the statistical unit:
#     1. Upload multiple per-cell replicate files, one or several at a time;
#        a file holding several replicates is split into them (Split)
#     2. Per-replicate condition/group renaming and include/exclude
#     2b. An outlier test on the cells of replicates exported without one
#     3. Pooled-replicates statistics (Mean, SD, SEM over replicates)
#     4. Publication-ready bar plots (mean ± SEM + replicate dots)
#     5. Statistical testing, chosen before Run Analysis and run with it, with
#        significance brackets
#     6. Export results as a zip (plot, summaries, test results, settings, and
#        the uploaded files as a Source data folder)
#
#
# INPUT FORMAT
#   Each replicate CSV is a "Replicate Data" export from FluoroMAP: one row
#   PER CELL. It carries the identifier columns Group and Condition (and,
#   optionally, Experiment_Date plus the Image/CellNumber cell-traceability
#   columns) plus EXACTLY ONE numeric value column — the analyzed measurement
#   with all math operations already applied, named after the plot's y-axis
#   title. Because FluoroMAP bakes the math in and exports a single value
#   column, there is no ambiguity here about which column to use; the value
#   column is standardized internally to "Value". Image/CellNumber are kept in
#   the per-cell reservoir for traceability but are not used by the stats/plot.
#   An Outlier_Test column, where present, records the outlier test the file
#   went through upstream; it is read once per file and not carried further.
#
#
# DATA FLOW
#   rep_upload (one or many files, each a new slot) → file_store (reactiveVal;
#       holds standardized PER-CELL frames: identifiers + a single "Value")
#     [Split: one slot's frame → one slot per replicate, each holding its
#       conditions' rows, in the same place; see split_parts()]
#     → upstream_set (each file's outlier record, classified)
#     → replicate_cell_data (row-bind of per-cell frames)
#       → replicate_data (the per-replicate means of the files AS UPLOADED:
#           raw names, no fence; what decides whether the data changed, and
#           what the per-replicate rename UI lists)
#         → per-replicate rename UI (cond_{rep}_{idx}, group_{rep}_{idx})
#           → sync observers → cond_rename_map / group_rename_map (stores)
#       → fence_result (on the cells: the per-replicate renames and include
#           filters, then the outlier test the next run applies, then the
#           PREPROCESSING: collapse the per-cell "Value" to one Mean per
#           Replicate x Group x Condition, reconstructing the summary shape the
#           pipeline below expects, so the replicate stays the unit. Renames
#           come before the means, so a merge within a replicate counts once)
#         → pooled_cell_data → analyzed_cell_data (factor levels; the
#             individual values feeding the beeswarm/box/violin/SuperPlot
#             layers)
#         → pooled_data (the per-replicate means fence_result took)
#               → pooled_summary (immediate cross-rep stats for upload preview)
#               → pooled_conditions / pooled_groups
#                 → sortables, from upload, beside the preview (live reorder,
#                   stored_cond_order / stored_group_order)
#                 → [Run Analysis → data snapshot + analysis_complete(TRUE)
#                    + the statistics settings (stat_state) run on that
#                    snapshot → stat_results_data → brackets + results table]
#                   → analyzed_data (applies the stored order as factor levels)
#                     → transformed_data → transformed_summary (cross-rep stats)
#                       → summary_plot_obj → plot + download
#
#
# KEY DESIGN DECISIONS
#   - Statistical unit is the replicate (not the cell). This holds even when
#     the plot draws individual cells: the swarm/box/violin layers are a
#     DISPLAY of the distribution, and every statistic, error bar and n is
#     computed from the per-replicate means.
#   - Replicate-mean markers and per-cell layers are different things drawn on
#     the same axes. Replicate means carry the color/shape coding; per-cell
#     values are the cloud behind them.
#   - Error bars are between-replicate SEM
#   - THERE ARE NO MATH OPERATIONS IN THIS APP, DELIBERATELY. The measurement
#     arrives with math already applied by the Measurement processing app, which is
#     why a Replicate Data file carries exactly one value column. Do not add
#     them here for parity with that app.
#   - THE OUTLIER TEST IS HERE, and never runs twice on a replicate.
#     It fences cells within a replicate,
#     the same test as the Measurement processing app, for replicates exported
#     without one; each file's Outlier_Test record decides what is allowed. The
#     rules are at classify_outlier_set().
#   - Per-replicate renames: each replicate has independent rename fields
#   - Upload slots are decoupled from data: adding a slot does not
#     invalidate the reactive data chain (file_store is only written
#     when an actual file is uploaded, not when a slot is added)
#   - An upload row's IDENTITY is a stable key; its replicate NUMBER is its
#     position in slot_keys(). Removing a replicate from the middle renumbers
#     every replicate after it without moving a single widget id.
#   - A row is one replicate, not one file: Split turns a file of several
#     replicates into one row each, as if each replicate's rows had been
#     uploaded on their own. Nothing downstream knows a split happened.
#   - Sortables render from upload, in the data section beside the preview; a
#     drag stores the order (stored_cond_order, stored_group_order), which the
#     run and the figure both read, so reordering updates the plot in real
#     time. analyzed_snapshot decouples post-analysis plotting from
#     rename/include changes.
#   - Statistics run with Run Analysis, on the same snapshot, from settings
#     held in server state (stat_state); there is no Run Statistics button.
#     No test is the default, and settings that cannot run on the data are
#     skipped with a note rather than blocking the analysis. A settings file
#     carries them and a restore runs them.
#   - The controls describe the NEXT run, the display the LAST one, and Run
#     analysis says when they disagree (run_stale, run_inputs()). Download is
#     unavailable meanwhile, and the figure keeps the last run's names
#     (display_levels()).
#
# =============================================================================


# =============================================================================
# LIBRARIES & CONSTANTS
# =============================================================================
# Wrapped because shinylive paints EVERYTHING on stderr red and labels it
# "preload error" - package attach messages and masking notices included. That
# is ~40 lines of noise reporting nothing, in the one console an operator would
# look at to find a real fault. The parse-tree scanner that resolves
# dependencies sees through the wrapper, so nothing is lost from the bundle.
suppressPackageStartupMessages(library(shiny))
suppressPackageStartupMessages(library(bslib))
suppressPackageStartupMessages(library(dplyr))
suppressPackageStartupMessages(library(tidyr))
suppressPackageStartupMessages(library(ggplot2))
suppressPackageStartupMessages(library(ggbeeswarm))
suppressPackageStartupMessages(library(sortable))
suppressPackageStartupMessages(library(zip))
suppressPackageStartupMessages(library(jsonlite))
# A LITERAL library() call, which is load-bearing. shinylive resolves
# dependencies by scanning the parse tree without evaluating it, so anything
# dynamic is invisible to the scanner: the export succeeds, the bundle looks
# normal, and the app dies at boot on whatever machine opens it. build.R
# asserts that every package named here has a directory in the bundle.
suppressPackageStartupMessages(library(DT))
# Shiny refuses an upload past shiny.maxRequestSize, and with nothing set that is
# 5 MiB, about 80,000 rows of a small results file. 250 MiB is the largest measured
# to read in the browser (3.3 million rows). Set no higher: at
# 300 MiB the upload reports complete and the file is then never read, with nothing
# said, where past this limit the field says the upload is too large.
options(shiny.maxRequestSize = 250 * 1024^2)
# NOTE: scipen/digits are set per-session in the server function to avoid
# polluting global R options in multi-session deployments.

# =============================================================================
# SHARED HELPER BLOCK
# =============================================================================
# DUPLICATED VERBATIM, BYTE FOR BYTE, IN BOTH APPS:
#   3 Shiny apps/Shiny app code/Measurement processing/FluoroMAP Measurement processing.R
#   3 Shiny apps/Shiny app code/Multi-replicate analysis/FluoroMAP Multi-replicate analysis.R
#
# It is duplicated rather than sourced because shinylive::export() stages
# exactly ONE file. A second tracked .R file would either be left out of the
# bundle - and the app dies at boot, with an error that reads like a platform
# fault - or be dragged in wholesale by renv::dependencies(), which scans every
# file in the staged directory and would add that file's packages to the
# bundle. There is no deployable way to share source between the two apps.
#
# EDIT BOTH COPIES, ALWAYS. verify.sh at the repo root checks they are
# identical (its app_shared_block check); the BEGIN and END delimiters below
# are what it matches on.
#
# WHY THIS EXISTS AT ALL. The two apps had already drifted, in exactly the way
# that does not announce itself: sample_skewness carried different
# zero-variance guards, and the SEM denominator differed between the apps AND
# between two functions inside one of them. Neither errors. Both change
# published numbers.
# =============================================================================
# BEGIN SHARED HELPER BLOCK

# Null-coalescing operator. Defined explicitly rather than relying on a
# transitive package export (base R >= 4.4, ggplot2, rlang, ...), so behavior
# is identical across environments, including Shinylive/webR where the
# package search path may differ.
`%||%` <- function(a, b) if (is.null(a)) b else a

# Named lookup that returns `default` when the name is absent.
#
# `x[["missing"]]` on an ATOMIC vector is an error - "subscript out of bounds" -
# while on a list it quietly returns NULL. The condition state in both apps is a
# mix of both, and these are read inside renderUI, where one error blanks an
# entire panel rather than one row. Every state read goes through this.
pick <- function(x, key, default = NULL) {
  if (is.null(x) || is.null(key) || is.na(key)) return(default)
  if (!key %in% names(x)) return(default)
  v <- x[[key]]
  if (is.null(v) || (length(v) == 1L && is.na(v))) default else v
}

# Coerces a group-count input to a safe positive integer. A numericInput can
# yield NA (field cleared) or a non-positive/fractional value; seq_len(NA)
# and 1:NA both error, so every consumer routes through this.
safe_group_count <- function(x) {
  x <- suppressWarnings(as.integer(x))
  if (length(x) != 1L || is.na(x) || x < 1L) 1L else x
}

# Adjusted Fisher-Pearson standardized moment coefficient (matches Excel SKEW
# and e1071::skewness type = 2). Defined here to avoid adding e1071 as a
# Shinylive dependency. Requires n >= 3; returns NA otherwise.
#
# THE VARIANCE GUARD IS TESTED RELATIVELY, NOT AGAINST ZERO. A constant vector
# gives s == 0 and a 0/0 standardized moment, but so does a vector of large
# near-equal values whose sd is tiny and non-zero - the cube sum there is
# numerical noise amplified by 1/s^3. A test of length(unique(x)) == 1L
# catches only the exact case.
sample_skewness <- function(x, na.rm = FALSE) {
  if (na.rm) x <- x[!is.na(x)]
  n <- length(x)
  if (n < 3) return(NA_real_)
  m <- mean(x)
  s <- sd(x)
  if (is.na(s) || abs(s) < .Machine$double.eps * max(1, abs(m))) {
    return(NA_real_)
  }
  (n / ((n - 1) * (n - 2))) * sum(((x - m) / s)^3)
}

# Columns of a "Replicate Data" export that are metadata rather than the
# measurement.
#
# LOAD-BEARING IN BOTH DIRECTIONS, WHICH IS WHY IT IS SHARED. The Measurement
# processing app names its exported value column after the plot's y-axis
# title, and must not let that name collide with one of these. The
# Multi-replicate analysis app identifies the value column as the one numeric
# column that is NOT one of these. The two lists are the same contract read
# from opposite ends, and while they were written separately they disagreed:
# the exporter's copy omitted "Replicate", so a y-axis title of "Replicate"
# produced a file the importer could not see a measurement in and rejected as
# malformed - blaming the file for a fault in the writer.
#
# Image and CellNumber must stay listed. CellNumber is bare digits, so it
# re-reads from CSV as numeric and would otherwise be indistinguishable from
# the measurement.
#
# OBJECT_COL, what the selections are (see THE OBJECT, below), is text like
# Outlier_Test, and listed so that it is read as text and never as a value.
#
# Outlier_Test is the record of the outlier test (see OUTLIER TEST, below). It
# is TEXT, and that is what lets an older Multi-replicate analysis read a file
# carrying it: that app looks for the one NUMERIC column not listed here, so a
# text column it has never heard of is ignored rather than counted as a second
# measurement.
OUTLIER_TEST_COL <- "Outlier_Test"
OBJECT_COL       <- "Object"

IDENTIFIER_COLS <- c("Group", "Condition", "Experiment_Date", "Replicate",
                     "Image", "CellNumber", OUTLIER_TEST_COL, OBJECT_COL)

# --- OUTLIER TEST: the fence, and the record of it ---------------------------
#
# IQR-fence outlier classification within each `by` group. Returns
# list(filtered, outliers, n_removed).
#
# SHARED SO THAT BOTH APPS APPLY ONE FENCE. Measurement processing fences the
# cells of each Group x Condition. Multi-replicate analysis fences the cells of
# each Replicate x Group x Condition, which is the same test applied later, to
# a replicate exported without one. Two copies of this arithmetic is how the
# apps would come to disagree about which cell is an outlier.
#
# A MISSING VALUE LEAVES WITH NEITHER HALF while a fence is active. Its
# comparison is NA and filter() keeps a row only on TRUE, so an NA row is in
# neither `filtered` nor `outliers`. Every statistic in both apps drops NA
# anyway, so no mean or n moves; only the row is gone.
compute_outlier_filter <- function(dat, measure, cutoff,
                                   by = c("Group", "Condition")) {
  multiplier <- if (cutoff == "inner") 1.5 else 3.0

  classified <- dat |>
    group_by(!!!syms(by)) |>
    mutate(
      .Q1 = quantile(.data[[measure]], 0.25, na.rm = TRUE),
      .Q3 = quantile(.data[[measure]], 0.75, na.rm = TRUE),
      .IQR = .Q3 - .Q1,
      .is_outlier = .data[[measure]] < (.Q1 - multiplier * .IQR) |
                    .data[[measure]] > (.Q3 + multiplier * .IQR)
    ) |>
    ungroup()

  outliers <- classified |> filter(.is_outlier) |> select(-starts_with("."))
  filtered <- classified |> filter(!.is_outlier) |> select(-starts_with("."))

  list(
    filtered  = filtered,
    outliers  = if (nrow(outliers) > 0) outliers else NULL,
    n_removed = nrow(outliers)
  )
}

# The record. Measurement processing writes one of these on every row of a
# Replicate Data export, in OUTLIER_TEST_COL, and Multi-replicate analysis
# reads it to decide whether it may fence that replicate itself. A replicate
# fenced in both apps is filtered twice, by two different distributions, and
# nothing in the figure would say so.
#
# THE FENCE AND THE DATA IT CLASSIFIED, because either one can make a second
# fence wrong. "raw" is the values as measured; "post_math" is the values after
# the math operations, which are the values the export carries. Only a
# post-math fence can be repeated downstream, where the math is already baked
# in: a raw-data fence cannot be reproduced there.
#
# THE STRINGS ARE THE CONTRACT. They are read back by exact match, and anything
# else is unreadable, which the reader treats as a fence it cannot match.
OUTLIER_TEST_MARKERS <- list(
  "none"                        = c(fence = "disabled", data = NA_character_),
  "inner fence, post-math data" = c(fence = "inner",    data = "post_math"),
  "inner fence, raw data"       = c(fence = "inner",    data = "raw"),
  "outer fence, post-math data" = c(fence = "outer",    data = "post_math"),
  "outer fence, raw data"       = c(fence = "outer",    data = "raw")
)

# The marker for a fence ("disabled", "inner", "outer") and the data it
# classified ("raw", "post_math"; ignored with no fence). Anything else is a
# fault in the caller, and stops rather than writing a marker that is wrong.
outlier_test_marker <- function(fence, data) {
  for (m in names(OUTLIER_TEST_MARKERS)) {
    v <- OUTLIER_TEST_MARKERS[[m]]
    if (identical(unname(v["fence"]), fence) &&
        (identical(fence, "disabled") || identical(unname(v["data"]), data))) {
      return(m)
    }
  }
  stop("No outlier test marker for fence '", fence, "' on '", data, "' data")
}

# Reads one file's OUTLIER_TEST_COL back. `values` is that column, or NULL for
# a file without one - every export written before the column existed, which
# counts as no test (see the project guidelines).
#
# Returns list(state, fence, data, value, recorded):
#   state     "none"        no test, or no record of one
#             "fenced"      a known fence on known data
#             "unreadable"  blank, more than one value, or not a marker
#   recorded  FALSE when the file had no such column
parse_outlier_test <- function(values) {
  if (is.null(values)) {
    return(list(state = "none", fence = "disabled", data = NA_character_,
                value = NA_character_, recorded = FALSE))
  }
  v <- unique(trimws(as.character(values)))
  if (length(v) != 1L || is.na(v) || !v %in% names(OUTLIER_TEST_MARKERS)) {
    return(list(state = "unreadable", fence = NA_character_,
                data = NA_character_, value = paste(v, collapse = " | "),
                recorded = TRUE))
  }
  m <- OUTLIER_TEST_MARKERS[[v]]
  list(state    = if (identical(unname(m["fence"]), "disabled")) "none" else "fenced",
       fence    = unname(m["fence"]),
       data     = unname(m["data"]),
       value    = v,
       recorded = TRUE)
}

# --- SOURCE DATA: the marker on Measurement processing's Source data file ----
#
# Every Measurement processing download carries "Source data.csv": the parsed,
# joined per-cell data a run started from, before any rename, group, exclusion,
# math operation or outlier fence. Measurement processing reads it back as a
# third input format beside ImageJ and CellProfiler results.
#
# IT IS RECOGNISED BY THIS COLUMN, NEVER BY ITS SHAPE. Condition + Image +
# CellNumber + numbers is also the shape of a Replicate Data export, whose
# values have already been through the math: accepted as source data they would
# be processed a second time, with no error and a plausible plot. So the file
# carries SOURCE_DATA_COL on every row, holding SOURCE_DATA_FORMAT, and nothing
# else this pipeline writes has that column.
#
# SHARED because both apps have to recognise it: Measurement processing to read
# it, Multi-replicate analysis to refuse it by name rather than as a file that
# happens to lack a Group column. The value is TEXT, so an app that has never
# heard of the column cannot count it as a measurement.
SOURCE_DATA_COL    <- "FluoroMAP_Source_Data"
SOURCE_DATA_FORMAT <- "v1.0"

# --- THE OBJECT: what the selections are -------------------------------------
#
# Every FluoroMAP measurement program writes OBJECT_COL on every row of its
# results: what the selections were drawn around, read off the selections
# themselves - Cell, Nucleus or Other, or Unknown for a set that carries no
# record of it. One value per file. Measurement processing refuses to merge
# files whose kinds differ, since it pairs them selection by selection, and
# writes the kind on every row of its Source data and Replicate Data;
# Multi-replicate analysis pools replicates of different kinds but says so on
# their rows, since pooling is the operator's judgment, not a pairing.
#
# NOT RECORDED IS THREE THINGS, AND NONE OF THEM IS A DISAGREEMENT: no column (a
# file measured before the column existed, or CellProfiler output), a blank one
# (an export of a set that recorded none) and Unknown (selections cut before
# they were stamped). Each reads as NA and is never compared.

# The noun for `n` of `obj` in a count a person reads: "1 nucleus", "286
# nuclei". Anything but Cell and Nucleus is a selection.
object_noun <- function(obj, n) {
  one <- length(n) == 1L && !is.na(n) && n == 1
  if (identical(obj, "Cell")) return(if (one) "cell" else "cells")
  if (identical(obj, "Nucleus")) return(if (one) "nucleus" else "nuclei")
  if (one) "selection" else "selections"
}

# The noun an n annotation carries when its field is left blank: "cells" or
# "nuclei", and nothing for any other kind, which only the operator can name.
object_n_unit <- function(obj) {
  if (identical(obj, "Cell")) return("cells")
  if (identical(obj, "Nucleus")) return("nuclei")
  ""
}

# The values that record no kind. See NOT RECORDED above.
OBJECT_NOT_RECORDED <- c("", "Unknown")

# One file's OBJECT_COL -> list(object, fault). `values` is the column, or NULL
# for a file without one. object is the one kind every row records, or NA when
# the file records none; fault names why the column cannot be read, or is NULL.
#
# THE ONE FAULT IS TWO VALUES IN ONE FILE - two kinds, or a kind on some rows and
# none on others. One file is one selection set, so no program writes that.
parse_object_col <- function(values) {
  if (is.null(values)) return(list(object = NA_character_, fault = NULL))
  raw <- trimws(as.character(values))
  raw[is.na(raw)] <- ""
  v <- raw
  v[v %in% OBJECT_NOT_RECORDED] <- ""
  u <- unique(v)
  if (length(u) > 1L) {
    shown <- unique(raw)
    shown[!nzchar(shown)] <- "blank"
    return(list(object = NA_character_,
                fault = paste0("has more than one kind of selection in its ",
                               "Object column (", paste(shown, collapse = ", "),
                               ")")))
  }
  if (length(u) == 0L || !nzchar(u)) return(list(object = NA_character_, fault = NULL))
  list(object = u, fault = NULL)
}

# A FILE OF MORE THAN ONE ROW PER SELECTION IS NOT A RESULTS FILE, and neither
# app reads one. A measurement writes, only when the operator asks, files
# beside its results in its _Measurement - <Name> folder: _<Name> Objects.csv,
# a row per object (PER_OBJECT_COL), _<Name> Traces.csv, a row per selection,
# channel and frame (PER_FRAME_COL), and _<Name> Object Traces.csv, both. Each
# opens with the selection's Label, so it joins to the results, and so a parser
# that reads Labels would take one uploaded by hand and count its objects or
# frames as selections: an n many times too large, with nothing said. Load
# from folder never serves them; an upload is refused by these two columns,
# which no population results file carries (its columns are the identifiers,
# Object, Selection_Set and readouts, none named exactly either).
PER_OBJECT_COL <- "Object_Number"
PER_FRAME_COL  <- "Frame"
# Object tracking's own two: _<Name> Tracks.csv, a row per track, and
# _<Name> Events.csv, a row per split, join or division
PER_TRACK_COL  <- "Track_Number"
PER_EVENT_COL  <- "Event_Number"

# What a file with columns `cols` holds when it is not one row per selection,
# as list(kind, results), or NULL when it is. `kind` is the words for it;
# `results` is the measurement's results file to load instead,
# "_<Name> Results.csv", when `fname` is named as a measurement names these
# files, and NULL when it is not.
per_row_data <- function(cols, fname = NULL) {
  obj   <- PER_OBJECT_COL %in% cols
  frame <- PER_FRAME_COL %in% cols
  track <- PER_TRACK_COL %in% cols
  event <- PER_EVENT_COL %in% cols
  if (!obj && !frame && !track && !event) return(NULL)
  kind <- if (obj && frame) "per-object time trace data"
          else if (event) "per-event data"
          else if (track) "per-track data"
          else if (obj) "per-object data" else "time trace data"
  b <- basename(fname %||% "")
  pat <- "^(_.+?) (Object Traces|Objects|Traces|Tracks|Events)( \\([0-9]+\\))?\\.[Cc][Ss][Vv]$"
  results <- if (grepl(pat, b, perl = TRUE)) paste0(sub(pat, "\\1", b, perl = TRUE), " Results.csv")
  list(kind = kind, results = results)
}

# read.csv() ON A FILE OF MANY COLUMNS TAKES MINUTES: its time grows with the
# square of the columns, and cp_measure over time in a mask writes 10,000 of
# them (78 s for 144 rows). csv_fields() reads such a file's fields in one pass
# as a matrix of text, its first row the header, and read_csv_file() makes of
# it the data frame read.csv() would. A file csv_fields() does not take (fewer
# than WIDE_CSV columns, or lines of different lengths) goes to read.csv().
WIDE_CSV <- 500L
csv_fields <- function(path) {
  if (identical(readBin(path, "raw", 3L), as.raw(c(0xEF, 0xBB, 0xBF)))) return(NULL)
  n <- tryCatch(suppressWarnings(utils::count.fields(path, sep = ",", quote = "\"", comment.char = "",
                                                     blank.lines.skip = FALSE)), error = function(e) NULL)
  if (length(n) < 2L || anyNA(n) || n[1] < WIDE_CSV || any(n != n[1])) return(NULL)
  text <- scan(path, what = "", sep = ",", quote = "\"", comment.char = "", quiet = TRUE,
               na.strings = character(0), blank.lines.skip = FALSE)
  if (length(text) != length(n) * n[1]) return(NULL)
  text <- matrix(text, ncol = n[1], byrow = TRUE)
  if (!all(nzchar(text[1, ], keepNA = TRUE))) return(NULL)
  text
}
# read.csv(path, check.names = FALSE), the columns named in `as_text` read as
# text. With `as_written`, every column is text and "NA" is not missing.
read_csv_file <- function(path, as_text = character(0), as_written = FALSE) {
  text <- csv_fields(path)
  if (is.null(text)) {
    if (as_written) return(read.csv(path, check.names = FALSE, colClasses = "character",
                                    na.strings = character(0)))
    return(read.csv(path, check.names = FALSE,
                    colClasses = if (length(as_text)) setNames(rep("character", length(as_text)), as_text) else NA))
  }
  cols <- text[1, ]
  df <- lapply(seq_along(cols), function(i) {
    x <- text[-1, i]
    if (as_written) return(x)
    if (cols[i] %in% as_text) return(replace(x, x == "NA", NA_character_))
    type.convert(x, as.is = TRUE)
  })
  names(df) <- cols
  structure(df, class = "data.frame", row.names = seq_len(nrow(text) - 1L))
}

# `cols` of a CSV as the text the file holds, for columns that name things and
# are never written missing. read.csv reads the field "NA" as missing even in a
# column read as character, so a condition named "NA" came back as NA and fell
# out of every mean and n; and, told nothing, it reads a name that looks like a
# number as one, so the images "1.10" and "1.1" both came back as 1.1. The file
# is read again with every column as text and no missing-value string, and the
# `cols` it has are taken from that read; every other column is `df`'s.
#
# ONLY FOR NAMES THAT ARE NEVER MISSING. write.csv writes a missing text value
# as a bare NA and the name as a quoted "NA", and read.csv strips the quotes
# before it compares: a column that can be missing reads "NA" for it here.
with_text_cols <- function(df, path, cols) {
  cols <- intersect(cols, names(df))
  if (length(cols) == 0L) return(df)
  raw <- read_csv_file(path, as_written = TRUE)
  if (nrow(raw) != nrow(df)) stop("the file read as two different lengths")
  for (cl in cols) df[[cl]] <- raw[[cl]]
  df
}

# A CSV read as data, whatever its text encoding, as list(df, path), or NULL
# when it cannot be read. FluoroMAP writes UTF-8. Excel's plain "CSV" on Windows
# writes Windows-1252, and one accent or micro sign in it is not UTF-8, which
# stops the first function that looks at the name. Such a file is written again
# as UTF-8 to a temporary file, and `path` names that one, for the second reads
# with_text_cols() and read_source_data_csv() make.
read_any_csv <- function(path) {
  valid <- function(df) {
    text <- c(list(names(df)), df[vapply(df, is.character, logical(1))])
    all(vapply(text, function(x) all(validUTF8(x[!is.na(x)])), logical(1)))
  }
  df <- tryCatch(suppressWarnings(read_csv_file(path)), error = function(e) NULL)
  if (!is.null(df) && valid(df)) return(list(df = df, path = path))
  lines <- tryCatch(suppressWarnings(readLines(path, warn = FALSE, encoding = "bytes")),
                    error = function(e) character(0))
  if (length(lines) == 0L || all(validUTF8(lines))) {
    if (is.null(df)) return(NULL)
    return(list(df = df, path = path))
  }
  for (enc in c("windows-1252", "latin1")) {
    text <- tryCatch(iconv(lines, enc, "UTF-8"), error = function(e) NA_character_)
    if (anyNA(text)) next
    again <- tempfile(fileext = ".csv")
    writeLines(text, again, useBytes = TRUE)
    df <- tryCatch(suppressWarnings(read_csv_file(again)), error = function(e) NULL)
    if (!is.null(df) && valid(df)) return(list(df = df, path = again))
  }
  NULL
}

# TRUE when a file's header is split by semicolons, as Excel writes a CSV where
# the comma is the decimal mark.
semicolon_csv <- function(path) {
  h <- tryCatch(suppressWarnings(readLines(path, n = 1L, warn = FALSE, encoding = "bytes")),
                error = function(e) character(0))
  if (length(h) == 0L) return(FALSE)
  count <- function(ch) sum(charToRaw(h[1]) == charToRaw(ch))
  count(";") >= 2L && count(";") > count(",")
}

# A number box's value, or its default. An emptied box sends NA, which %||%
# keeps and ggplot2 refuses, taking the whole plot with it. `low` and `high` are
# the ends of what the plot can draw.
num_or <- function(v, d, low = 0, high = Inf) {
  v <- suppressWarnings(as.numeric(v))
  if (length(v) != 1L || !is.finite(v) || v < low || v > high) d else v
}

# The name a download zip is given: the experiment title made filesystem-safe,
# or "FluoroMAP" when it is blank.
#
# ONLY THE ZIP CARRIES IT. The files inside have plain names - Plot.png,
# Summary.csv, Settings.json - because the zip already says which experiment
# they belong to. Every file used to repeat it in brackets, which with no title
# typed read "Plot (FluoroMAP_summary).png".
sanitize_export_base <- function(title, fallback = "FluoroMAP") {
  base <- if (!is.null(title) && nchar(trimws(title)) > 0) trimws(title) else fallback
  gsub("[^A-Za-z0-9_-]", "_", base)
}

# Workaround for Chromium Issue 468227: the default downloadButton sets a
# `download` attribute that prevents Shinylive downloads in Chrome-based
# browsers. NAMED EXPLICITLY rather than shadowing shiny::downloadButton -
# a top-level `downloadButton <- function(...)` masks the real one for the
# whole file, including any call that did not want the workaround, and the
# masking is invisible at every call site.
chromium_download_button <- function(...) {
  tag <- shiny::downloadButton(...)
  tag$attribs$download <- NULL
  tag
}

# Builds the input-change reader used by the UI -> state bridges. Call once
# per session inside server(): `input_news <- make_input_news(input)`.
#
# AN INPUT BRIDGE PROPAGATES INPUT *CHANGES*, NEVER INPUT *VALUES*. That
# distinction is the whole correctness argument for the settings restore, and
# it was reached by measurement after two weaker guards each failed on a
# different case.
#
# THE PROBLEM. A restore assigns state and re-renders the panels from it, but
# the browser cannot answer until a later flush. A bridge that copies the whole
# input family on every run cannot tell "the operator set this to X" from "this
# still reads X because the re-render has not been applied yet", and the second
# reading overwrites the restore.
#
# WHY THE OBVIOUS GUARD DOES NOT WORK. `req(restore_step() == "idle")` fails
# twice over. It makes restore_step a DEPENDENCY, so finishing a restore
# re-fires every bridge; and the restore's own step transitions are themselves
# observers, so they all run to completion before an invalidated bridge gets
# its turn - by which time the restore is over and the flag reads "idle". There
# is no moment to guard on. A "NULL means not built yet" rule fixes only the
# fields that do not exist, and leaves the ones that exist holding stale values.
#
# THE RULE. An input is news only if it EXISTS and DIFFERS from the last value
# the browser was seen to hold. Silence is not information, and an unchanged
# value is silence.
#
# `input_seen` is a plain environment, not a reactiveVal: it is bookkeeping for
# the bridges and must not invalidate anything when it changes.
make_input_news <- function(input) {
  input_seen <- new.env(parent = emptyenv())
  function(id) {
    # Read unconditionally so the reactive dependency is registered even when
    # the answer is "no news".
    v <- input[[id]]
    if (is.null(v)) return(NULL)
    old <- if (exists(id, envir = input_seen, inherits = FALSE)) {
      get(id, envir = input_seen, inherits = FALSE)
    } else NULL
    if (identical(old, v)) return(NULL)
    assign(id, v, envir = input_seen)
    v
  }
}

# ---- The house figure style --------------------------------------------------
#
# THE FRAME EVERY FIGURE IN BOTH APPS IS DRAWN IN, and the rules for how it
# scales with the size of the figure. It is in the shared block because two
# copies of a theme drift into two slightly different figures and nothing
# notices. Each builder still adds its own scales, and the elements that name an
# axis by role, since a ridgeline puts the measurement on x.
#
# TEXT SIZES ARE REAL POINT SIZES AT THE EXPORTED SIZE. A figure drawn at 8 in
# with 12 pt labels and shrunk into a 3.5 in journal column prints those labels
# at about 5 pt, below what journals accept. Drawn at the column's own width with
# 7 pt labels, it prints them at 7 pt. So each preset sets the export size and
# every text size together.
#
# THE WIDTHS ARE THE JOURNALS' OWN, converted to inches at 2 decimals from the
# value each states, and read from each journal's author guidelines.
# The text sizes sit inside
# each journal's stated range for text in figures (Nature 5-7 pt, Frontiers at
# least 8, and so on). The heights are a starting point: journals give a
# maximum height, not a height, so each is 0.8 of the width for one column,
# 0.73 for one and a half and 0.625 for two, the proportions of the three
# General presets, and every one is inside its journal's maximum.
#
# `journal` groups the presets under a heading each in the Plot size preset
# dropdown both apps show; General is the three that came first.
# `bracket` is the significance-bracket label, Multi-replicate analysis only.
# LARGER THAN THE AXIS TEXT ON PURPOSE: an asterisk is a small raised glyph, and
# at the axis text's size the stars read as specks.
#
# Presets that share a width and every text size (JCB and JBC at one column)
# are the same figure; the dropdown keeps whichever the operator chose.
fig_preset <- function(journal, label, width, height, pt) {
  c(list(journal = journal, label = label, width = width, height = height),
    as.list(pt))
}
# title, y_title, y_axis, x, group, n, bracket - in points.
preset_pt <- function(title, y_title, y_axis, x, group, n, bracket) {
  c(title = title, y_title = y_title, y_axis = y_axis, x = x, group = group,
    n = n, bracket = bracket)
}
# Nature's floor is 5 pt; every size here is at least 6 because every text-size
# field's minimum is 6.
PT_NATURE    <- preset_pt(7, 7, 6, 6, 6, 6, 7)     # 5-7 pt
PT_CELL      <- preset_pt(8, 8, 7, 7, 7, 6, 8)     # about 6-8 pt
PT_SCIENCE   <- preset_pt(9, 8, 7, 7, 7, 6, 9)     # 6-9 pt (2025 guide)
PT_PNAS      <- preset_pt(9, 8, 7, 7, 7, 6, 9)     # 6-12 pt
PT_PLOS      <- preset_pt(10, 9, 8, 8, 8, 8, 10)   # 8-12 pt
PT_JCB       <- preset_pt(9, 8, 8, 8, 8, 8, 9)     # 8 pt for most text
PT_EMBO      <- preset_pt(8, 8, 7, 7, 7, 7, 8)     # about 7-8 pt
PT_JBC       <- preset_pt(9, 8, 8, 8, 8, 8, 9)     # type at least 2 mm high
PT_ELSEVIER  <- preset_pt(8, 7, 7, 7, 7, 6, 8)     # 7 pt, at least 6
PT_ACS       <- preset_pt(8, 7, 7, 7, 7, 6, 8)     # at least 4.5 pt
PT_FRONTIERS <- preset_pt(10, 9, 8, 8, 8, 8, 10)   # at least 8 pt
PT_SLIDE     <- preset_pt(28, 24, 20, 20, 20, 18, 24)  # 18 pt or larger

FIGURE_PRESETS <- list(
  single  = fig_preset("General", "Single column", 3.5, 2.8,
                       preset_pt(9, 8, 7, 7, 7, 6, 10)),
  onehalf = fig_preset("General", "1.5 column", 5.5, 4.0,
                       preset_pt(10, 9, 8, 8, 8, 7, 11)),
  full    = fig_preset("General", "Full width", 7.2, 4.5,
                       preset_pt(11, 10, 9, 9, 9, 8, 12)),
  # Nature: 89 mm, 120-136 mm (the narrower end), 183 mm.
  nature_1   = fig_preset("Nature", "Nature 1 col", 3.50, 2.8, PT_NATURE),
  nature_15  = fig_preset("Nature", "Nature 1.5 col", 4.72, 3.4, PT_NATURE),
  nature_2   = fig_preset("Nature", "Nature 2 col", 7.20, 4.5, PT_NATURE),
  # Nature Communications: 88 mm, 180 mm; no font size stated, so Nature's.
  natcomm_1  = fig_preset("Nature Communications", "Nat Commun 1 col", 3.46, 2.8, PT_NATURE),
  natcomm_2  = fig_preset("Nature Communications", "Nat Commun 2 col", 7.09, 4.4, PT_NATURE),
  # Cell Press: 8.5 cm, 11.4 cm, 17.4 cm. Arial only.
  cell_1     = fig_preset("Cell Press", "Cell 1 col", 3.35, 2.7, PT_CELL),
  cell_15    = fig_preset("Cell Press", "Cell 1.5 col", 4.49, 3.3, PT_CELL),
  cell_full  = fig_preset("Cell Press", "Cell full width", 6.85, 4.3, PT_CELL),
  # Science, 2025 preparation guide: 9 cm, 18.3 cm. Its web page still gives
  # an older three-column layout; the guide is the newer.
  science_1  = fig_preset("Science", "Science 1 col", 3.54, 2.8, PT_SCIENCE),
  science_2  = fig_preset("Science", "Science 2 col", 7.20, 4.5, PT_SCIENCE),
  # PNAS: 8.7 cm, 11.4 cm, 17.8 cm.
  pnas_1     = fig_preset("PNAS", "PNAS 1 col", 3.43, 2.7, PT_PNAS),
  pnas_15    = fig_preset("PNAS", "PNAS 1.5 col", 4.49, 3.3, PT_PNAS),
  pnas_2     = fig_preset("PNAS", "PNAS 2 col", 7.01, 4.4, PT_PNAS),
  # PLOS gives no columns: a text column of at most 13.2 cm and a maximum of
  # 19.05 cm.
  plos_text  = fig_preset("PLOS", "PLOS text col", 5.20, 3.8, PT_PLOS),
  plos_max   = fig_preset("PLOS", "PLOS max width", 7.50, 4.7, PT_PLOS),
  # JCB: 85 mm, and at most 7 in wide.
  jcb_1      = fig_preset("JCB", "JCB 1 col", 3.35, 2.7, PT_JCB),
  jcb_full   = fig_preset("JCB", "JCB full width", 7.00, 4.4, PT_JCB),
  # EMBO Press: 87 mm, 180 mm.
  embo_1     = fig_preset("EMBO Press", "EMBO 1 col", 3.43, 2.7, PT_EMBO),
  embo_2     = fig_preset("EMBO Press", "EMBO 2 col", 7.09, 4.4, PT_EMBO),
  # JBC: 8.5 cm, 12.7 cm, 17.5 cm. It sets type by height, at least 2 mm,
  # which is about 8 pt.
  jbc_1      = fig_preset("JBC", "JBC 1 col", 3.35, 2.7, PT_JBC),
  jbc_15     = fig_preset("JBC", "JBC 1.5 col", 5.00, 3.7, PT_JBC),
  jbc_2      = fig_preset("JBC", "JBC 2 col", 6.89, 4.3, PT_JBC),
  # Elsevier, all its journals without their own rule: 90, 140, 190 mm.
  elsevier_1  = fig_preset("Elsevier", "Elsevier 1 col", 3.54, 2.8, PT_ELSEVIER),
  elsevier_15 = fig_preset("Elsevier", "Elsevier 1.5 col", 5.51, 4.0, PT_ELSEVIER),
  elsevier_2  = fig_preset("Elsevier", "Elsevier 2 col", 7.48, 4.7, PT_ELSEVIER),
  # ACS: up to 240 pt and 504 pt wide.
  acs_1      = fig_preset("ACS", "ACS 1 col", 3.33, 2.7, PT_ACS),
  acs_2      = fig_preset("ACS", "ACS 2 col", 7.00, 4.4, PT_ACS),
  # Frontiers: 85 mm, 180 mm.
  frontiers_1 = fig_preset("Frontiers", "Frontiers 1 col", 3.35, 2.7, PT_FRONTIERS),
  frontiers_2 = fig_preset("Frontiers", "Frontiers 2 col", 7.09, 4.4, PT_FRONTIERS),
  # A whole PowerPoint slide: widescreen 13.333 x 7.5 in, and 4:3.
  slide_169  = fig_preset("Slides", "Slide 16:9", 13.33, 7.5, PT_SLIDE),
  slide_43   = fig_preset("Slides", "Slide 4:3", 10.00, 7.5, PT_SLIDE)
)

# THE PLOT SIZE PRESET DROPDOWN NAMES THE PRESET THE FIELDS MATCH; it is not a
# setting. The fields a preset sets - the export size and the text sizes - are
# what the figure, the settings file and a restore read, and the dropdown's
# value is computed from them every time one changes, so it can never go on
# naming a preset after a field it set was edited. Each app's server holds the
# two observers that keep them in step, under "Plot size preset".
#
# The input that holds each field both apps' presets set, keyed as in
# FIGURE_PRESETS. `bracket` is not here: only Multi-replicate analysis draws
# brackets, and it adds that field to its own list.
PRESET_FIELD_KEYS <- c(width = "export_width", height = "export_height",
                       title = "plot_title_size", y_title = "y_font_size",
                       y_axis = "y_axis_text_size", x = "x_font_size",
                       group = "group_font_size", n = "n_font_size")

# Grouped by journal, in FIGURE_PRESETS order, under a heading per journal. The
# list is chosen from, not typed into, as every select in both apps is.
#
# CUSTOM IS NOT A CHOICE. It is what the box shows, as its grey placeholder,
# when the fields match no preset: a state the fields are in, never something
# to pick. As a choice it had nothing to apply, and choosing it read to the
# operator as cutting the dropdown loose from the fields.
PRESET_CHOICES <- local({
  j <- vapply(FIGURE_PRESETS, function(p) p$journal, "")
  lapply(split(names(FIGURE_PRESETS), factor(j, levels = unique(j))),
         function(keys) setNames(keys, vapply(FIGURE_PRESETS[keys],
                                              function(p) p$label, "")))
})

# The key of the preset that every field in `v` equals, or "custom". `v` is a
# list named like a preset's fields (width, height, title, ...) holding what
# the inputs hold; a field that is empty or not a number matches nothing.
#
# EVERY FIELD `v` NAMES IS COMPARED, AND ONLY THOSE. Measurement processing
# passes the eight in PRESET_FIELD_KEYS. Multi-replicate analysis passes those
# and the bracket-label size, which its presets set as well, so a bracket size
# edited away from its preset turns that app's dropdown to Custom.
#
# `prefer` WINS WHEN IT MATCHES TOO. Two presets can be the same figure (JCB
# and JBC at one column share a width and every size), and the first in the
# list would otherwise replace the one the operator chose the moment the
# fields echoed back.
matching_preset <- function(v, prefer = NULL) {
  hits <- function(k) {
    pr <- FIGURE_PRESETS[[k]]
    length(v) > 0 && all(vapply(names(v), function(f) {
      x <- suppressWarnings(as.numeric(v[[f]]))
      length(x) == 1L && !is.na(x) && !is.null(pr[[f]]) &&
        abs(x - pr[[f]]) < 1e-9
    }, logical(1)))
  }
  if (!is.null(prefer) && prefer %in% names(FIGURE_PRESETS) && hits(prefer)) {
    return(prefer)
  }
  for (k in names(FIGURE_PRESETS)) if (hits(k)) return(k)
  "custom"
}

# LINES AND POINTS SCALE WITH THE TEXT, as theme_classic() scales its own lines
# from base_size. Every line weight and point size in both apps was chosen for
# the 12 pt axis text they used before the presets, so 12 pt is the reference
# at which nothing changes: a settings file carrying 12 pt draws every mark at
# its old size, and a 7 pt single-column figure draws them at 7/12 of it. Point
# sizes are millimetres to ggplot, so without this a single-column SuperPlot was
# mostly replicate markers. A cleared field reads NA, which must not reach a
# linewidth.
LINE_REF_PT <- 12

# The violin's outline. Dark grey rather than black: a violin trimmed to its
# data runs a thin tail out to each extreme cell, and in black those tails read
# as the heaviest marks on the figure.
VIOLIN_OUTLINE <- "grey30"

line_scale <- function(axis_text_pt) {
  s <- suppressWarnings(as.numeric(axis_text_pt)) / LINE_REF_PT
  if (length(s) != 1L || !is.finite(s)) return(1)
  max(0.4, min(s, 2.5))
}

# The x-label angle when the control is on Auto: horizontal when the widest
# label fits its slot, 45 degrees when it would run into its neighbour.
#
# AN ESTIMATE FROM CHARACTER COUNTS, NOT A MEASUREMENT. No graphics device is
# open while a plot is built, and opening one to measure text would draw into
# whatever device is current. 0.55 em per character over-estimates most labels,
# so Auto errs towards angling; the operator can always choose an angle. The
# panel is taken as the figure less 0.9 in of axis and margin.
#
# The widest LINE, not the whole label: a label wrapped by wrap_label() is as
# wide as its longest line.
auto_label_angle <- function(labels, size_pt, fig_width_in, n_slots) {
  labels <- as.character(labels)
  if (length(labels) == 0 || n_slots < 1) return(0)
  slot_in   <- max(0.1, fig_width_in - 0.9) / n_slots
  widest_in <- widest_line(labels) * 0.55 * size_pt / 72
  if (widest_in <= 0.9 * slot_in) 0 else 45
}

# The angle a builder draws with: the operator's own, or Auto's estimate.
label_angle <- function(choice, labels, size_pt, fig_width_in, n_slots) {
  if (is.null(choice) || identical(choice, "auto")) {
    return(auto_label_angle(labels, size_pt, fig_width_in, n_slots))
  }
  a <- suppressWarnings(as.numeric(choice))
  if (length(a) != 1L || is.na(a)) 0 else a
}

# ---- Long names break onto further lines -------------------------------------
#
# A NAME LONGER THAN LABEL_WRAP_CHARS IS DRAWN ON SEVERAL LINES, wherever a
# figure draws a condition or group name. A 60-character folder name drawn on
# one line, angled to 45 degrees by Auto, took most of the figure's height and
# left the panel a strip of empty space. 15 characters is
# about what one slot holds horizontally at 8 pt on a 1.5-column figure with
# six conditions, and it keeps the common short names - siCtrl, 4HNE 10uM + NAC
# - on one line. A fixed limit, as asked for; not a setting.
#
# It breaks after a space, underscore, hyphen, slash or full stop where it can,
# keeping the underscore, hyphen, slash or stop at the end of the line and
# dropping the space, and splits a longer unbroken run at the limit.
#
# DISPLAY ONLY. Two different names can wrap to the same text ("abcdefghijklmnop"
# and "abcdefghijklmno p" both give "abcdefghijklmno\np"), so a builder wraps
# the labels a scale shows and never a value that places data: a factor level
# built from wrapped names would draw those two conditions into one row.
LABEL_WRAP_CHARS <- 15

wrap_label <- function(x, width = LABEL_WRAP_CHARS) {
  one <- function(s) {
    if (is.na(s) || nchar(s) <= width) return(s)
    # Each piece ends at a break character, which stays with the piece before
    # it; the last piece may end at the end of the name instead.
    pieces <- regmatches(s, gregexpr("[^ _/.-]*[ _/.-]|[^ _/.-]+$", s,
                                     perl = TRUE))[[1]]
    lines <- character(0)
    cur   <- ""
    for (p in pieces) {
      # A trailing space never counts towards the limit: it is dropped at a
      # break. A run longer than a whole line is split at the limit.
      while (nchar(sub(" $", "", p)) > width) {
        if (nzchar(cur)) { lines <- c(lines, cur); cur <- "" }
        lines <- c(lines, substr(p, 1, width))
        p <- substr(p, width + 1, nchar(p))
      }
      if (nchar(sub(" $", "", paste0(cur, p))) <= width) {
        cur <- paste0(cur, p)
      } else {
        lines <- c(lines, cur)
        cur   <- p
      }
    }
    lines <- trimws(c(lines, cur))
    paste(lines[nzchar(lines)], collapse = "\n")
  }
  vapply(as.character(x), one, character(1), USE.NAMES = FALSE)
}

# AN ANGLED X-AXIS NAME HOLDS A 30-CHARACTER LINE, NOT 15. A second line of angled
# text lands in the next condition's slot, so "Wortmannin 150 nM", broken after
# 150, ran its "nM" into the label beside it on a 21-bar figure.
# A name past 30 still breaks, as one that long would otherwise take
# the figure's height.
LABEL_WRAP_CHARS_ANGLED <- 30

wrap_x_label <- function(x, angle) {
  wrap_label(x, if (angle == 0) LABEL_WRAP_CHARS else LABEL_WRAP_CHARS_ANGLED)
}

# How many lines each label is drawn on, and the most characters on any line of
# any of them - what an estimate of a label's width has to use once a label
# can hold line breaks.
label_lines <- function(x) {
  x <- as.character(x)
  if (!length(x)) return(integer(0))
  vapply(strsplit(x, "\n", fixed = TRUE), function(l) max(1L, length(l)), integer(1))
}
widest_line <- function(x) {
  l <- unlist(strsplit(as.character(x), "\n", fixed = TRUE))
  l <- l[!is.na(l)]
  if (!length(l)) 0L else max(nchar(l))
}

# The guide for a legend: above or below the panel, as many columns as fit
# across the figure; beside it, one column.
#
# ggplot lays a legend above the panel out in as few rows as it can and does
# not know how wide the figure is, so twelve keys carrying an r-squared each
# ran off the right edge of a 5.5 in figure. Estimated from character counts,
# like auto_label_angle() but at 0.5 em, which measured closer for mixed-case
# keys; a key is its label plus 0.35 in of swatch and gap.
legend_guide <- function(labels, legend_pt, fig_width_in, position) {
  labels <- as.character(labels)
  if (!(position %in% c("top", "bottom")) || length(labels) == 0) {
    return(guide_legend())
  }
  key_in <- widest_line(labels) * 0.5 * legend_pt / 72 + 0.35
  cols   <- max(1L, min(length(labels), floor((fig_width_in - 0.4) / key_in)))
  guide_legend(ncol = cols, byrow = TRUE)
}

# The frame: theme_classic, the title, axis lines and ticks, gridlines, panel
# border, facet strips, legend box, caption and margins.
#
# IT ADDS NO SCALE, AND THAT IS A RULE RATHER THAN AN OVERSIGHT. The builders
# disagree about what fill means - identity scales on the comparison plot and
# the SuperPlot, a continuous gradient on a ridgeline - and ggplot replaces a
# duplicate scale with only a message, which shinylive's all-red console hides.
#
# IT GOES ON BEFORE ANY OTHER theme(). theme_classic() replaces the whole theme,
# so a theme() added earlier is erased, silently.
#
# THE n COUNT IS THE SUBTITLE when a builder passes one: right-aligned above the
# panel. Inside the panel's top corner it collided with tall data and with
# significance brackets.
#
# Facet strips carry no box. theme_classic's black-outlined strip was the
# heaviest ink on a twelve-panel scatter.
apply_house_theme <- function(p, title, title_pt, axis_pt, strip_pt, legend_pt,
                              n_pt, grid_choice, show_lines, border_choice,
                              show_legend, has_guide, legend_pos,
                              legend_title = FALSE, subtitle = NULL) {
  s    <- line_scale(axis_pt)
  base <- axis_pt * 13 / 12
  grid_line    <- element_line(colour = "grey88", linewidth = 0.3 * s)
  grid_y_el    <- if (grid_choice %in% c("horizontal", "all")) grid_line
                  else element_blank()
  grid_x_el    <- if (grid_choice %in% c("vertical", "all"))   grid_line
                  else element_blank()
  axis_line_el <- if (show_lines) element_line(linewidth = 0.45 * s, colour = "black")
                  else element_blank()
  axis_tick_el <- if (show_lines) element_line(linewidth = 0.35 * s, colour = "black")
                  else element_blank()
  border_el    <- switch(border_choice,
    "light" = element_rect(colour = "black", fill = NA, linewidth = 0.3 * s),
    "dark"  = element_rect(colour = "black", fill = NA, linewidth = 1.0 * s),
    element_blank()
  )

  p +
    labs(title    = if (!is.null(title) && nzchar(trimws(title))) title else NULL,
         subtitle = subtitle) +
    theme_classic(base_size = base) +
    theme(
      plot.title         = element_text(hjust = 0.5, face = "bold", size = title_pt,
                                        margin = margin(b = 0.5 * base)),
      plot.subtitle      = element_text(hjust = 1, face = "italic", colour = "grey30",
                                        size = n_pt, margin = margin(b = 0.4 * base)),
      axis.line          = axis_line_el,
      axis.ticks         = axis_tick_el,
      axis.ticks.length  = unit(0.15 * s, "cm"),
      panel.grid.major.y = grid_y_el,
      panel.grid.major.x = grid_x_el,
      panel.border       = border_el,
      strip.background   = element_blank(),
      strip.text         = element_text(size = strip_pt, colour = "black",
                                        margin = margin(b = 0.3 * base)),
      panel.spacing      = unit(0.8 * base, "pt"),
      legend.title       = if (legend_title) element_text(size = legend_pt, face = "bold")
                           else element_blank(),
      legend.text        = element_text(size = legend_pt),
      legend.position    = if (show_legend && has_guide) legend_pos else "none",
      legend.key.size    = unit(legend_pt * 0.04, "cm"),
      legend.margin      = margin(b = -2 * s),
      plot.caption       = element_text(size = max(5, strip_pt - 1), colour = "grey35",
                                        hjust = 0),
      plot.margin        = margin(t = 8 * s, r = 14 * s, b = 6 * s, l = 6 * s)
    )
}

# THE GROUP ROW UNDER A SIDE-BY-SIDE LAYOUT.
#
# Groups laid side by side are told apart by position, and position alone does
# not say which block is which. A side-by-side figure whose marks were neutral
# named its groups nowhere: no legend, since nothing was colored by group, and
# no label. This row names each block beneath its condition labels, under a
# rule spanning the block.
#
# INSERTED INTO THE DRAWN TABLE, NOT ADDED TO THE PLOT. ggplot2 has no second
# row of axis labels - a second axis guide at the bottom is discarded on merge -
# so the row goes into the gtable directly below the bottom axis, the one place
# that is under the condition labels whatever their angle. It is drawn by a
# small ggplot over the panel's own x range, so each name stays centred on its
# block, and it needs no grid:: call (shinylive bundles a whole package for any
# pkg:: it sees).
#
# summary_plot_obj() STAYS A ggplot and this runs only in save_figure(), through
# finish_figure(). The plot checks read layers through ggplot_build(), and a
# gtable has none.
#
# The builder records the blocks in the plot's meta slot (ggplot2 4.0): a
# data.frame(label, xmin, xmax) in data units, the text size and the rule
# weight. A table without exactly one bottom axis is returned unchanged.
#
# EACH BLOCK HAS ITS OWN RULE, spanning its own bars, so the gap between two
# groups is a gap in the line.
add_block_row <- function(g, b, pnl, bl) {
  xr  <- b$layout$panel_params[[1]]$x.range
  axb <- g$layout[g$layout$name == "axis-b", , drop = FALSE]
  if (nrow(axb) != 1 || length(xr) != 2) return(g)

  # A GROUP NAME WRAPPED BY wrap_label() TAKES SEVERAL LINES, and the row grows
  # to hold its longest. Every label is padded with blank lines to that many,
  # so each is one box of one height and a one-line name sits level with the
  # FIRST line of a wrapped neighbour rather than its last: the text is
  # anchored at its foot, and grid counts trailing blank lines in a text's
  # height (measured: a name plus two blank lines is exactly as tall as three
  # lines). Line spacing 0.9, as the axis labels have; each line past the first
  # then adds 1.08 of the text size, and a one-line row is the 2.3 it always
  # was.
  nl <- max(label_lines(bl$blocks$label), 1L)
  blocks <- bl$blocks
  blocks$label <- paste0(blocks$label,
                         strrep("\n", nl - label_lines(blocks$label)))
  row <- ggplot(blocks) +
    geom_segment(aes(x = xmin, xend = xmax, y = 0.92, yend = 0.92),
                 linewidth = bl$lw, colour = "black") +
    geom_text(aes(x = (xmin + xmax) / 2, y = 0, label = label),
              size = bl$size_pt / .pt, vjust = 0, lineheight = 0.9,
              colour = "black") +
    coord_cartesian(xlim = xr, ylim = c(0, 1), expand = FALSE, clip = "off") +
    theme_void()
  rg <- ggplotGrob(row)
  g  <- gtable::gtable_add_rows(g, unit(bl$size_pt * (2.3 + 1.1 * (nl - 1)), "pt"),
                                pos = axb$b)
  gtable::gtable_add_grob(g, rg$grobs[[which(rg$layout$name == "panel")[1]]],
                          t = axb$b + 1, l = pnl$l, r = pnl$r, clip = "off",
                          name = "block-labels")
}

# WHERE EACH MEMBER OF A DODGED SLOT SITS. One row per pair of an axis category
# (x, its slot number k) and a dodged level (fill) that the data holds, with the
# member's centre in `pos`: the members present at a slot packed side by side
# about its middle, k + (i - (n + 1) / 2) * dodge_w / n_max, where n counts the
# members present there and n_max is the most any slot holds.
#
# EVERY MEMBER IS ONE WIDTH, a 1 / n_max share of the slot, and a slot with
# fewer members is centred rather than left with a hole. position_dodge()
# divides each slot among the members present THERE, so in an incomplete
# design - a condition one group has and another lacks - the lone member was
# drawn twice as wide as its neighbours, while the swarm, sized to a share of
# the slot, stayed narrow inside it. Every dodged layer takes its x from here
# now, through dodge_x(), with no position adjustment, and the replicate means,
# the significance brackets and the group row read the same table.
dodge_slots <- function(summ, x_var, fill_var, dodge_w) {
  x_lv <- levels(droplevels(as.factor(summ[[x_var]])))
  f_lv <- levels(droplevels(as.factor(summ[[fill_var]])))
  m <- do.call(rbind, lapply(seq_along(x_lv), function(k) {
    here <- f_lv[f_lv %in% as.character(summ[[fill_var]][summ[[x_var]] == x_lv[k]])]
    if (!length(here)) return(NULL)
    data.frame(x = x_lv[k], fill = here, slot = k, n = length(here),
               i = seq_along(here), stringsAsFactors = FALSE)
  }))
  if (is.null(m)) return(NULL)
  m$pos <- m$slot + (m$i - (m$n + 1) / 2) * dodge_w / max(m$n)
  m
}

# Each row's x under dodge_slots(): the centre of the member it belongs to.
dodge_x <- function(df, slots, x_var, fill_var) {
  slots$pos[match(paste(df[[x_var]], df[[fill_var]], sep = "\r"),
                  paste(slots$x, slots$fill, sep = "\r"))]
}

# WHERE EACH BAR SITS ON THE SIDE-BY-SIDE LAYOUT: one block per group, in level
# order, holding the conditions that group has, in level order, dodge_w apart,
# and the blocks facet_gap apart. One row per Condition-and-Group pair present.
#
# POSITIONS COME FROM THE PAIRS THAT EXIST, NOT FROM THE FULL GRID. Each block
# is sized to its own membership and the offset accumulates, so unequal blocks
# still abut with one gap between them. Over the full grid, a condition one
# group lacks left a labelled empty slot in that group's block - and in
# Measurement processing, where each condition belongs to exactly one group,
# every block was mostly holes: 12 bars spread across 24 slots, measured.
block_slots <- function(summ, dodge_w, facet_gap) {
  cond_lv <- levels(droplevels(as.factor(summ$Condition)))
  grp_lv  <- levels(droplevels(as.factor(summ$Group)))
  pairs <- unique(data.frame(Condition = as.character(summ$Condition),
                             Group = as.character(summ$Group),
                             stringsAsFactors = FALSE))
  pairs$gi <- match(pairs$Group, grp_lv)
  pairs <- pairs[order(pairs$gi, match(pairs$Condition, cond_lv)), ]
  pairs$ci <- ave(rep(1L, nrow(pairs)), pairs$gi, FUN = cumsum)
  block_n  <- tabulate(pairs$gi, length(grp_lv))
  starts   <- c(0, head(cumsum(block_n * dodge_w + facet_gap), -1))
  pairs$x_pos <- (pairs$ci - 1) * dodge_w + 1 + starts[pairs$gi]
  rownames(pairs) <- NULL
  pairs
}

# THE SIDE-BY-SIDE AXIS ENDS 0.6 PAST ITS OUTER BARS' CENTRES, the padding a
# discrete axis gives its first and last category, so both layouts start the
# same distance from the y axis. As an additive expansion it was 0.6 past the
# outer MARKS instead - the continuous range already includes their width - so
# the side-by-side figure opened with a three-times-wider gap.
block_x_extent <- function(x_pos) {
  expand_limits(x = range(x_pos) + c(-0.6, 0.6))
}

# The group row for a DODGED layout: one entry per member of dodge_slots(), as
# wide as the member's mark.
#
# A BUILDER ASKS FOR IT ONLY WHEN NOTHING ELSE NAMES THE GROUPS: two or more of
# them, Condition on the axis, and no legend because no mark is colored by
# group. Grey violins dodged by group used to name their groups nowhere, and
# grey is the SuperPlot's default.
#
# NEIGHBOURING SLOTS THAT EACH HOLD ONE MEMBER OF THE SAME GROUP MERGE into one
# block. In Measurement processing every condition belongs to exactly one group,
# so each slot has one member, and naming them one by one printed "siCtrl" six
# times with the labels touching; merged, it is the nested axis the side-by-side
# layout draws.
dodge_members <- function(slots, bar_w) {
  if (is.null(slots) || !nrow(slots)) return(NULL)
  half <- bar_w / max(slots$n) / 2
  m <- data.frame(label = slots$fill, xmin = slots$pos - half,
                  xmax = slots$pos + half, slot = slots$slot,
                  sole = slots$n == 1, stringsAsFactors = FALSE)
  if (nrow(m) < 2) return(m[, c("label", "xmin", "xmax")])
  keep <- rep(TRUE, nrow(m))
  last <- 1L
  for (i in 2:nrow(m)) {
    if (m$sole[i] && m$sole[last] && m$slot[i] == m$slot[last] + 1 &&
        identical(m$label[i], m$label[last])) {
      m$xmax[last] <- m$xmax[i]
      m$slot[last] <- m$slot[i]
      keep[i] <- FALSE
    } else {
      last <- i
    }
  }
  m[keep, c("label", "xmin", "xmax")]
}

# THE TRUNCATION MARK: a white band across the panel where the axis is cut, so a
# bar or violin crossing the cut is visibly interrupted, and on the axis line a
# gap between two short slashes. Drawn on the table, like the group row,
# because the slashes sit on the axis line, which is outside the panel.
#
# ggplot2's own element_grob() and unit() draw it, so no grid:: call is needed
# (see add_block_row()). `cut$npc` is the gap's bottom and top as a fraction of
# the panel's height, which y_axis_plan() knows exactly because the limits are
# set with no expansion.
add_axis_cut <- function(g, pnl, cut) {
  y0 <- cut$npc[1]; y1 <- cut$npc[2]
  band <- element_grob(element_rect(fill = "white", colour = NA),
                       x = 0.5, y = (y0 + y1) / 2, width = 1, height = y1 - y0)
  g <- gtable::gtable_add_grob(g, band, t = pnl$t, l = pnl$l, clip = "on",
                               name = "axis-cut-band")
  axl <- g$layout[g$layout$name == "axis-l", , drop = FALSE]
  if (nrow(axl) != 1) return(g)
  cover <- element_grob(element_rect(fill = "white", colour = NA),
                        x = unit(1, "npc"), y = (y0 + y1) / 2,
                        width = unit(8, "pt"), height = y1 - y0)
  marks <- element_grob(element_line(colour = "black", linewidth = cut$lw),
                        x = unit(rep(1, 4), "npc") + unit(c(-4, 4, -4, 4), "pt"),
                        y = unit(c(y0, y0, y1, y1), "npc") + unit(c(-2.5, 2.5, -2.5, 2.5), "pt"),
                        id.lengths = c(2, 2))
  gtable::gtable_add_grob(g, list(cover, marks), t = axl$t, l = axl$l,
                          clip = "off", name = c("axis-cut-cover", "axis-cut-marks"))
}

# What the drawn table needs beyond the plot: the truncation mark and the group
# row, from the plot's meta slot. With neither, the plot itself is returned and
# ggsave draws it as it always did.
finish_figure <- function(p) {
  bl  <- p@meta$fluoromap_blocks
  cut <- p@meta$fluoromap_cut
  rows <- !is.null(bl) && NROW(bl$blocks) >= 2
  if (!rows && is.null(cut)) return(p)
  b   <- ggplot_build(p)
  g   <- ggplot_gtable(b)
  pnl <- g$layout[g$layout$name == "panel", , drop = FALSE]
  if (nrow(pnl) != 1) return(p)
  if (!is.null(cut)) g <- add_axis_cut(g, pnl, cut)
  if (rows) g <- add_block_row(g, b, pnl, bl)
  g
}

# THE ONE ROUTE BY WHICH A FIGURE BECOMES A FILE, for the on-screen preview and
# the download alike, so the two cannot disagree about what was drawn.
#
# AN SVG AND A PDF ARE DRAWN BY R'S OWN svg() AND cairo_pdf(), handed to ggsave as
# its device, because the ones it takes by itself fail here. For an SVG that is
# the package svglite, which is not in the bundle: ggsave stops. For a PDF it is
# pdf(), whose font holds Latin-1 only: a Greek letter, an en dash or a subscript
# comes out as an asterisk, and nothing says so. svg() draws the letters as
# shapes: the figure looks the same on every computer, and its words cannot be
# retyped. cairo_pdf() keeps them as text and puts the font in the file.
save_figure <- function(p, path, width, height, dpi) {
  device <- switch(sub(".*[.]", "", path), svg = svg, pdf = cairo_pdf)
  ggsave(path, plot = finish_figure(p), device = device, width = width,
         height = height, dpi = dpi, bg = "white")
}

# THE DOWNLOAD'S FIGURE, WHICH NEVER COSTS THE DOWNLOAD. A format's graphics
# device can be missing or fail, and the tables and the settings do not depend on
# it: an error here, uncaught, is a download that fails whole. So the format asked
# for is tried, then a PNG in its place, and with neither the download goes out
# without a figure. The operator is told both times. Returns the name of the file
# written into `dir`, NULL for none.
save_figure_or_png <- function(p, dir, stem, format, width, height, dpi) {
  try_format <- function(f) {
    nm <- paste0(stem, ".", f)
    tryCatch({
      save_figure(p, file.path(dir, nm), width, height, dpi)
      nm
    }, error = function(e) e)
  }
  got <- try_format(format)
  if (is.character(got)) return(got)
  why <- conditionMessage(got)
  if (!identical(format, "png")) {
    instead <- try_format("png")
    if (is.character(instead)) {
      showNotification(
        paste0("Could not export as ", toupper(format), " (", why,
               "). Saved plot as PNG instead."),
        type = "warning", duration = 10
      )
      return(instead)
    }
    why <- conditionMessage(instead)
  }
  showNotification(
    paste0("The plot could not be saved (", why,
           "). The download holds every other file."),
    type = "warning", duration = 15
  )
  NULL
}

# The export size in inches, from the two numeric fields. A field being typed
# into reads NA or NULL, and a device opened with that fails - under webR a
# failed device can take R down - so an unusable value falls back to the
# default instead of reaching ggsave.
figure_size <- function(width, height, fallback) {
  num <- function(v, d) {
    v <- suppressWarnings(as.numeric(v))
    if (length(v) != 1L || !is.finite(v) || v < 1 || v > 20) d else v
  }
  list(width  = num(width,  fallback$export_width),
       height = num(height, fallback$export_height))
}

# ---- The y axis: set limits, and an optional truncation ----------------------
#
# THE LIMITS ARE SET, NOT EXPANDED. Each builder works out the lowest and
# highest thing it draws, and the coordinate system takes the limits with no
# expansion. That is what lets significance brackets and their labels be fitted
# exactly, and what tells the truncation mark where the gap is on the panel.
#
# A TRUNCATION cuts a region out of the y axis, for a figure in which one
# condition - typically a positive control - sits an order of magnitude above
# the rest and flattens them. ggplot2 has no broken axis, deliberately; the
# add-on that provides one (ggbreak) composes separate plots, which the plot
# checks cannot read and which would add packages to the bundle. Here it is ONE
# plot drawn through a piecewise coordinate transform: slope 1 below the cut,
# the cut squeezed into a thin gap, the part above compressed. coord_transform()
# applies it after the stats, so violins and boxes keep their true shapes, and
# layer data stays in data units, so every ggplot_build() check still reads
# real values.

# A number typed into a text field, or NA. as.numeric(NULL) is numeric(0), not
# NA, and `if` on logical(0) is an error that takes the whole plot with it.
parse_axis_number <- function(x) {
  v <- suppressWarnings(as.numeric(x))
  if (length(v) != 1L || !is.finite(v)) NA_real_ else v
}

# THE Y AXIS A BUILDER DRAWS, from `ext` - every y value on the figure - the two
# typed limits and the three truncation fields.
#
# The padding is what each app's scale expansion used to give: a bar sits
# exactly on its floor with 8% of the height above; anything else gets
# `floor_pad` below and `top_pad` above (5% and 5% in Measurement processing, 3%
# and 8% in Multi-replicate analysis). A typed limit is used exactly as typed;
# a pair that crosses is ignored.
#
# WITH A CUT, THE PADDING IS MEASURED ON WHAT IS DRAWN, NOT ON THE DATA RANGE.
# 5% of a range that runs up to a positive control ten times the rest sank the
# floor to -25 under data starting at 10. The floor's room is taken from the
# part below the cut, and the top's from the drawn height.
#
# The plan carries `top`, the highest data the axis shows, and `fixed_hi`, so a
# caller that needs more room above - significance brackets - can raise `hi`
# with y_axis_plan() without moving anything else.
y_axis_auto <- function(ext, anchored, user_lo, user_hi, cut_from, cut_to, share_pct,
                        floor_pad = 0.05, top_pad = 0.05) {
  ext <- ext[is.finite(ext)]
  if (length(ext) == 0) ext <- c(0, 1)
  d_lo <- min(ext); d_hi <- max(ext); r <- d_hi - d_lo
  if (r <= 0) r <- max(abs(d_hi), 1)
  if (!is.na(user_lo) && !is.na(user_hi) && user_hi <= user_lo) {
    user_lo <- NA_real_; user_hi <- NA_real_
  }
  pad <- if (anchored) 0.08 else top_pad
  top <- if (is.na(user_hi)) d_hi else min(d_hi, user_hi)
  lo  <- if (!is.na(user_lo)) user_lo else if (anchored) d_lo else d_lo - floor_pad * r
  cut <- axis_cut(cut_from, cut_to, lo, top)
  if (!is.null(cut) && is.na(user_lo) && !anchored && cut[1] > d_lo) {
    lo <- d_lo - floor_pad * (cut[1] - d_lo)
  }
  s <- parse_axis_number(share_pct)
  s <- if (is.na(s)) 0.3 else s / 100

  # The transform does not depend on hi, so it is found first and hi is padded
  # in drawn units; then the plan is made again with the final hi.
  plan <- y_axis_plan(lo, max(top, lo + r * 1e-6), cut, s, top)
  hi   <- if (!is.na(user_hi)) user_hi
          else plan$inv(plan$fwd(top) + pad * (plan$fwd(top) - lo))
  plan <- y_axis_plan(lo, hi, cut, s, top)
  plan$top      <- top
  plan$share    <- s
  plan$fixed_hi <- !is.na(user_hi)
  plan
}

# The same axis with its top raised to `hi` - room for significance brackets.
# Nothing below moves: the cut's compression is measured on the data (`top`),
# not on hi.
y_axis_raise <- function(plan, hi) {
  up <- y_axis_plan(plan$lo, hi, plan$cut, plan$share, plan$top)
  up$top      <- plan$top
  up$share    <- plan$share
  up$fixed_hi <- plan$fixed_hi
  up
}

# The cut to draw, as c(from, to), or NULL: both ends typed, from below to, and
# something on either side of it. A cut below the axis floor or above the
# highest data separates nothing.
axis_cut <- function(from, to, lo, top) {
  a <- parse_axis_number(from); b <- parse_axis_number(to)
  if (is.na(a) || is.na(b) || b <= a || a <= lo || b >= top) return(NULL)
  c(a, b)
}

# The y axis from lo to hi: maps between data and the drawn scale (fwd, inv),
# the transform coord_transform() takes, and the tick breaks. With no cut the
# maps are the identity and ggplot chooses the breaks.
#
# THE PART ABOVE THE CUT GETS `share` OF THE HEIGHT the data occupies, and never
# more than its natural scale: a positive control at ten times the rest gets
# 30%, not 90%, and a short upper part is not stretched. `top` is the highest
# DATA, so brackets above it add height rather than squeezing the data. The gap
# is 4% of the height. The breaks are chosen per part, since one set of breaks
# across the cut would pile labels up inside the gap.
y_axis_plan <- function(lo, hi, cut = NULL, share = 0.3, top = hi) {
  if (is.null(cut)) {
    id <- function(y) y
    return(list(fwd = id, inv = id, trans = NULL, breaks = waiver(),
                lo = lo, hi = hi, cut = NULL))
  }
  a   <- cut[1]; b <- cut[2]
  L   <- a - lo
  s   <- max(0.05, min(share, 0.9))
  U   <- min(top - b, L * s / (1 - s))
  k   <- U / (top - b)
  gw  <- 0.04 * (L + U)
  fwd <- function(y) ifelse(y <= a, y,
                     ifelse(y <= b, a + (y - a) / (b - a) * gw, a + gw + (y - b) * k))
  inv <- function(t) ifelse(t <= a, t,
                     ifelse(t <= a + gw, a + (t - a) / gw * (b - a), b + (t - a - gw) / k))
  lower  <- scales::extended_breaks()(c(lo, a))
  upper  <- scales::extended_breaks(n = 3)(c(b, hi))
  list(fwd = fwd, inv = inv,
       trans  = scales::new_transform("fluoromap_cut", fwd, inv),
       breaks = c(lower[lower >= lo & lower <= a], upper[upper >= b & upper <= hi]),
       lo = lo, hi = hi, cut = cut, gap = c(a, a + gw),
       npc = (c(a, a + gw) - lo) / (fwd(hi) - lo))
}

# The coordinate system for a plan: its exact limits on y.
#
# THE X AXIS KEEPS ITS SCALE'S EXPANSION. `expand = FALSE` switches it off on
# both axes, and the first bar or violin then sat on the y axis line. Per side:
# top, right, bottom, left.
Y_EXACT_X_PADDED <- c(top = FALSE, right = TRUE, bottom = FALSE, left = TRUE)
y_axis_coord <- function(plan) {
  if (is.null(plan$trans)) {
    coord_cartesian(ylim = c(plan$lo, plan$hi), expand = Y_EXACT_X_PADDED)
  } else {
    coord_transform(y = plan$trans, ylim = c(plan$lo, plan$hi),
                    expand = Y_EXACT_X_PADDED)
  }
}

# THE PERCENT TICK: the measurement axis's tick labels
# times 100 with a % sign, so 0.25 reads 25%. Every fraction the pipeline
# writes runs 0 to 1 (AreaFraction, MobileFraction, SignalFraction ...).
#
# LABELS ONLY. The data, the statistics, the exported numbers and the limits
# typed into Min, Max and Truncate all stay fractions; a value already in
# percent would read a hundred times too large, which the operator sees at once.
# scales:: is already in the bundle as a ggplot2 import, so this adds nothing.
axis_value_labels <- function(percent) {
  if (isTRUE(percent)) scales::label_percent() else waiver()
}

# THE PREVIEW IS THE EXPORT AT SCREEN RESOLUTION: the same size in inches,
# written by the same save_figure(), at a dpi that fills the preview box. Every
# text size, line weight and label angle on screen is what the download
# carries, at any size. renderPlot cannot do this - its `res` is fixed when the
# output is created, so its preview was an 8 x 6 in figure whatever the export
# size said.
PREVIEW_BOX <- c(width = 768, height = 640)
preview_spec <- function(width_in, height_in, pixelratio = 1) {
  ppi <- min(PREVIEW_BOX[["width"]] / width_in, PREVIEW_BOX[["height"]] / height_in)
  pr  <- suppressWarnings(as.numeric(pixelratio))
  if (length(pr) != 1L || !is.finite(pr) || pr < 1) pr <- 1
  list(width  = round(width_in * ppi),
       height = round(height_in * ppi),
       dpi    = ppi * min(pr, 3))
}

# ---- Tables on screen show three significant figures --------------------------
#
# EVERY NUMBER IN A DATA TABLE ON SCREEN - the upload previews and the summaries
# - IS SHOWN TO THREE SIGNIFICANT FIGURES, a count
# excepted: n is a tally, not a measurement. Display only. The table is handed a
# rounded copy; every calculation and every download keeps full precision.
#
# ROUNDED HERE, IN R, NOT BY DT's formatSignif. That calls JavaScript's
# toPrecision, which at three digits writes any value of 1000 or more in
# exponent form (1234.5 as 1.23e+3) and pads a whole number with zeros (12 as
# 12.0). signif() gives 1230 and 12, and 0.00031234 as 0.000312.
PREVIEW_SIG_FIGS <- 3
preview_signif <- function(df, exempt = "n") {
  num <- setdiff(names(df)[vapply(df, is.numeric, logical(1))], exempt)
  df[num] <- lapply(df[num], signif, digits = PREVIEW_SIG_FIGS)
  df
}

# ---- The About this app card --------------------------------------------------
#
# DESCRIPTION, NOT CONTROL, AND IT HAS TO LOOK IT. These lines as a bare
# paragraph in the weight and color of the controls under them would read as control, and the two
# links would be the only colored text on the page before an upload. The tinted
# panel and muted text mark it as reading matter; the controls stay on white.
# Each app passes its own lines
# and its own links.
#
# THE BUTTONS ARE LINKS: tags$a styled as .btn, not actionButton. They keep a
# real href, so a new tab, a middle-click and a copied address all still work,
# and they need no server code. Outline, so nothing here competes with Run
# Analysis. The arrow is an HTML entity because neither app loads an icon
# library, and icon() would add fontawesome to the shinylive bundle for one
# glyph.
#
# max-content with unwrapped lines: the panel is as wide as its longest line and
# never re-flows. A narrow window scrolls sideways, as it does for every other
# section.
#
# `links` is a named character vector: the button text, then the address.
app_intro <- function(lines, links) {
  tagList(
    tags$style(HTML("
    .app-intro {
      width: max-content;
      margin-top: 10px;
      padding: 10px 16px 12px;
      background: #f3f6f8;
      border: 1px solid #dde3e8;
      border-radius: 6px;
      color: #46586a;
    }
    .app-intro-label {
      font-size: 0.75em;
      font-weight: 700;
      letter-spacing: 0.06em;
      text-transform: uppercase;
      color: #5d6d7e;
      margin-bottom: 4px;
    }
    .app-intro ul { margin: 0 0 10px; padding-left: 18px; }
    .app-intro li { white-space: nowrap; }
    .app-intro-links { display: flex; gap: 10px; }
    .app-intro-arrow { margin-left: 5px; }
  ")),
    div(class = "app-intro",
      div(class = "app-intro-label", "About this app"),
      tags$ul(lapply(lines, tags$li)),
      div(class = "app-intro-links",
        lapply(names(links), function(label) {
          tags$a(class = "btn btn-outline-primary btn-sm",
                 href = links[[label]], target = "_blank",
                 label,
                 tags$span(class = "app-intro-arrow", HTML("&#8599;")))
        })
      )
    )
  )
}

# ---- Which way a dropdown opens -----------------------------------------------
#
# A LIST THAT OPENS DOWNWARD CAN OPEN UNDERNEATH THE BOTTOM BAR. The bar is
# position: fixed at a z-index of 1000, and selectize draws its list in the page
# beneath it, so a select within a list's height of the bar opened into the bar
# and its options could not be clicked. The Math operands, the last thing on the
# page before a run, could not be chosen at all. Every select in both apps goes
# through this, so none can.
#
# UP ONLY WHEN THE LIST DOES NOT FIT BELOW AND THERE IS MORE ROOM ABOVE. Forced
# up, a list near the top of the window opens past its top edge: the statistics
# sentence in Multi-replicate analysis was measured 90px past it. The room below
# ends at the bar's top edge, not the window's, which is what selectize's own
# auto_position plugin gets wrong here.
#
# THE LIST IS MEASURED, NOT ESTIMATED. selectize's open() shows the list hidden,
# calls positionDropdown(), then makes it visible, so a wrapper on
# positionDropdown reads the list's real height before anything is drawn. Scroll
# and resize call it again while the list is open, so the side follows the
# control as the page moves. It wraps the PROTOTYPE, so a select rebuilt by
# renderUI or by a choices update is covered without binding anything to it.
#
# A select inside the bar is left to the bar's own rule, which always opens it up.
dropdown_side <- function() {
  tagList(
    tags$style(HTML("
    .selectize-control.open-up .selectize-dropdown {
      top: auto !important;
      bottom: 100%;
      margin: 0 0 2px 0;
    }
  ")),
    tags$script(HTML("
    (function () {
      function place(inst) {
        var wrap = inst.$wrapper[0];
        if (!inst.isOpen || wrap.closest('#bottom-bar')) return;
        var ctl   = inst.$control[0].getBoundingClientRect();
        var bar   = document.getElementById('bottom-bar');
        var floor = window.innerHeight;
        if (bar) floor = Math.min(floor, bar.getBoundingClientRect().top);
        var need  = inst.$dropdown[0].offsetHeight + 2;
        var below = floor - ctl.bottom;
        wrap.classList.toggle('open-up', need > below && ctl.top > below);
      }
      function patch() {
        var S = window.Selectize;
        if (!S || !S.prototype || !S.prototype.positionDropdown) return false;
        if (S.prototype.positionDropdown.sideChosen) return true;
        var orig = S.prototype.positionDropdown;
        var wrapped = function () {
          orig.apply(this, arguments);
          // A throw here would stop open() before it makes the list visible,
          // so a fault in choosing the side must cost only the side.
          try { place(this); } catch (e) { }
        };
        wrapped.sideChosen = true;
        S.prototype.positionDropdown = wrapped;
        return true;
      }
      if (!patch()) {
        var tries = 0;
        var t = setInterval(function () {
          if (patch() || ++tries > 100) clearInterval(t);
        }, 100);
      }
    })();
  "))
  )
}

# FIJI MUST STAY OPEN WHILE AN APP IS IN USE, AND THE PAGE SAYS SO WHEN IT IS
# NOT. Fiji's main menu serves both apps ("0 Main menu/App server.js"), and not
# everything an app uses is fetched as it opens: with Fiji closed after the app
# had loaded, a CSV still uploaded and Run Analysis hung on its spinner for good.
# So the page asks the server for the app's own page every
# FIJI_BEAT_MS, and after two misses in a row puts a red bar across the top; an
# answer takes it away again (Fiji reopened, and an app opened from its menu,
# which starts the server again).
#
# PAINTED BY JAVASCRIPT ON setInterval, never by R: R may be the thing that is
# stuck, and setInterval runs in a hidden tab where requestAnimationFrame does
# not (Shiny rulebook, Client-side traps; Diagnostics must not be written in R).
# HEAD of "../", the app's own page, which shinylive's service worker passes
# to the server, and cache "no-store", so the browser cannot answer it itself.
fiji_watch <- function() {
  tagList(
    tags$style(HTML("
      #fiji-gone { position: fixed; top: 0; left: 0; right: 0; z-index: 2000;
        display: none; background: #f2dede; color: #a94442;
        border-bottom: 2px solid #ebccd1; padding: 12px 24px;
        font-size: 15px; font-weight: 600; text-align: center; }
    ")),
    div(id = "fiji-gone", role = "alert",
        paste0("Fiji has been closed. This app needs Fiji and the FluoroMAP menu open ",
               "in the background. Open them again, then open this app again from the menu.")),
    tags$script(HTML("
    (function () {
      var FIJI_BEAT_MS = 5000, misses = 0;
      function bar(on) {
        var b = document.getElementById('fiji-gone');
        if (b) b.style.display = on ? 'block' : 'none';
      }
      function beat() {
        fetch('../', { method: 'HEAD', cache: 'no-store', credentials: 'omit' }).then(function () {
          misses = 0;
          bar(false);
        }, function () {
          misses++;
          if (misses >= 2) bar(true);
        });
      }
      setInterval(beat, FIJI_BEAT_MS);
    })();
  "))
  )
}

# The order to draw a past run's levels in, taken from the operator's CURRENT
# drag order. Both apps' figures level a past run with it.
#
#   present  the level names the run produced, in the run's own order
#   live     the current drag order, as display names (NULL keeps `present`)
#   now      named list, one entry per present level: the display name(s) the
#            raw conditions behind that level carry NOW
#
# A NAME THE LIVE ORDER NO LONGER CARRIES IS PLACED, NOT DROPPED. It is a name
# renamed since the run, so it goes wherever its raw conditions sit in the live
# order under their new names. Anything that cannot be placed at all goes last,
# in the run's order. Never NA.
#
# WHAT THIS AVOIDS. Keeping only the levels the live order
# named makes factor() turn the rows of any other level into NA. Measured: a
# condition renamed after a run redrew at once as a bar labelled NA, moved last,
# and a renamed group lost its fill, before anyone clicked Run Analysis. With
# nothing edited since the run, every level is in the live order and the result
# is exactly what keeping only the live levels gives.
order_run_levels <- function(present, live, now) {
  if (is.null(live)) return(present)
  pos <- match(present, live)
  for (i in which(is.na(pos))) {
    m <- match(now[[present[i]]], live)
    if (any(!is.na(m))) pos[i] <- min(m, na.rm = TRUE)
  }
  present[order(pos, seq_along(present), na.last = TRUE)]
}

# Names a spreadsheet seems to have converted.
#
# A results or Replicate Data CSV opened in a spreadsheet and saved again comes
# back with every name that reads as a number or a date rewritten in its own
# cell: a condition 01 is saved as 1, 1.10 as 1.1, 1-2 as 2-Jan. FluoroMAP wrote
# them as text and reads them as text (with_text_cols), so the re-saved file
# joins nothing, or pools 1 beside 01 as two conditions, with no error. Nothing
# can undo it here, since 1 may have been 01 or 001, so a file is only flagged,
# against the files it is loaded with.
#
#   mine     one file's names (a condition, image or group column)
#   others   the same column's names in every other file loaded with it
#
# A name is flagged only when the other files lack it, and either
#   - it is a number written as a spreadsheet writes one (no leading zero, no
#     trailing zero, no exponent) and another file has the same number written
#     otherwise: 1 beside 01, 1.1 beside 1.10. The file holding 01 is the one
#     FluoroMAP wrote, and is not flagged
#   - or it reads as a date in a spreadsheet's form and no other file has one.
#
# Returns a named character vector: the names are the flagged names, the values
# what the other files hold for the same number ("" for a date). Empty when
# nothing is flagged, or when there are no other files to compare with.
SPREADSHEET_MONTHS <- "(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*"
SPREADSHEET_DATE_RE <- paste0(
  "^(\\d{1,2}[-/ ]", SPREADSHEET_MONTHS, "([-/ ]\\d{2,4})?",
  "|", SPREADSHEET_MONTHS, "[-/ ]\\d{2,4}",
  "|\\d{1,2}/\\d{1,2}/\\d{2,4}",
  "|\\d{4}-\\d{1,2}-\\d{1,2}",
  "|\\d{1,2}\\.\\d{1,2}\\.\\d{2,4})$")

spreadsheet_converted <- function(mine, others) {
  clean <- function(x) {
    x <- unique(as.character(x))
    x[!is.na(x) & nzchar(x)]
  }
  mine   <- clean(mine)
  others <- clean(others)
  none   <- setNames(character(0), character(0))
  if (length(mine) == 0 || length(others) == 0) return(none)
  new_names  <- setdiff(mine, others)
  only_there <- setdiff(others, mine)
  if (length(new_names) == 0) return(none)

  as_number <- function(x) {
    v <- suppressWarnings(as.numeric(x))
    v[!grepl("^-?[0-9]*\\.?[0-9]+$", x)] <- NA_real_
    v
  }
  written_plain <- function(x, v) {
    !is.na(v) & x == vapply(v, function(z) {
      if (is.na(z)) "" else format(z, scientific = FALSE, trim = TRUE, digits = 15)
    }, character(1))
  }
  v_new   <- as_number(new_names)
  v_there <- as_number(only_there)
  out <- none
  for (i in which(written_plain(new_names, v_new))) {
    match_there <- only_there[!is.na(v_there) & v_there == v_new[i]]
    if (length(match_there) > 0) {
      out <- c(out, setNames(paste(match_there, collapse = ", "), new_names[i]))
    }
  }
  is_date <- function(x) grepl(SPREADSHEET_DATE_RE, x, ignore.case = TRUE)
  if (!any(is_date(others))) {
    dated <- new_names[is_date(new_names)]
    out <- c(out, setNames(rep("", length(dated)), dated))
  }
  out
}

# One file's flagged names, as a phrase for its status line or a notification:
# "its conditions 1, 2 look converted to numbers by a spreadsheet (the others
# have 01, 02)". NULL when nothing is flagged. `what` is the column's noun,
# singular then plural.
spreadsheet_converted_text <- function(hits, what) {
  if (length(hits) == 0) return(NULL)
  phrase <- function(names_, tail) {
    one <- length(names_) == 1
    paste0("its ", if (one) what[1] else what[2], " ",
           paste(names_, collapse = ", "), if (one) " looks" else " look",
           " converted to ", tail)
  }
  nums  <- hits[nzchar(hits)]
  dates <- hits[!nzchar(hits)]
  parts <- character(0)
  if (length(nums) > 0) {
    parts <- c(parts, phrase(names(nums), paste0(
      "numbers by a spreadsheet (the others have ",
      paste(unname(nums), collapse = ", "), ")")))
  }
  if (length(dates) > 0) {
    parts <- c(parts, phrase(names(dates), "dates by a spreadsheet"))
  }
  paste(parts, collapse = ", and ")
}

# END SHARED HELPER BLOCK


# Minimum metadata every uploaded Replicate Data file must contain, alongside
# exactly one numeric value column.
REQUIRED_META <- c("Group", "Condition")

# Canonical internal name for the per-cell value column. Each file's value
# column (named after its y-axis title, which can differ between files) is
# renamed to this on ingest so row-binding is name-agnostic.
VALUE_COL <- "Value"

# Single source of truth for all plot default values. Referenced by:
#   - The accordion UI (initial values)
#   - summary_plot_obj() (%||% fallbacks)
#   - reset_plot_defaults (update* calls)
PLOT_DEFAULTS <- list(
  experiment_title = "",
  plot_type     = "superplot",
  color         = "classic",
  # The Group palette above colors bars, boxes and violins; this one colors
  # the individual points and the replicate means. They are two different
  # variables and deserve two different controls.
  rep_color     = "okabe",
  # The tone a layer falls back to when its "Color by ..." tick is off. "dark"
  # reproduces what those fallbacks were hardcoded to before this was a
  # setting, so an existing settings file renders identically.
  neutral_tone  = "dark",
  gridlines     = "disabled",
  border        = "disabled",
  legend_pos    = "top",
  # How the figure names its groups, "legend" or "axis". See has_group_guide in
  # summary_plot_obj().
  group_names_as = "legend",
  # SIDE BY SIDE BY DEFAULT, BECAUSE THE DEFAULT PLOT IS A SUPERPLOT. A
  # SuperPlot spends color on the replicate, so Group is carried by position:
  # each group a block, named on the row beneath the condition labels (see
  # add_block_row()). Dodged, a grey violin per group left the groups told
  # apart by nothing but order.
  order_mode    = "separated",
  facet_spacing = 0.5,
  # AUTO: horizontal when the labels fit their slots, angled when they would
  # collide. A fixed 45 degrees tilted "WT" and "KO" for no reason.
  x_label_angle = "auto",
  # THE TEXT SIZES AND THE EXPORT SIZE ARE THE 1.5-COLUMN PRESET, read from it
  # rather than copied, so the default figure and the preset button cannot
  # disagree. See FIGURE_PRESETS in the shared block for why text sizes and
  # figure size have to move together.
  title_size    = FIGURE_PRESETS$onehalf$title,
  y_title_size  = FIGURE_PRESETS$onehalf$y_title,
  y_axis_size   = FIGURE_PRESETS$onehalf$y_axis,
  x_size        = FIGURE_PRESETS$onehalf$x,
  group_size    = FIGURE_PRESETS$onehalf$group,
  n_size        = FIGURE_PRESETS$onehalf$n,
  n_case        = "n",
  # The two nouns in the n annotation: "n = 3 replicates, 572 cells". Both are
  # editable - the second was hardcoded as "cells", which is wrong for nuclei,
  # organoids, fields of view, or anything else a row might be.
  n_descriptor  = "replicates",
  # Blank, which means the noun the replicates record: "cells" or "nuclei",
  # from their Object column (object_n_unit()). Any other kind has none.
  n_cell_descriptor = "",
  bar_width     = 0.8,
  # POINT SIZES SCALE WITH THE TEXT, like line weights (line_scale()), so a
  # single-column figure is not all marker. These draw at two thirds of their
  # value with the 1.5-column preset's 8 pt text; a settings file carrying 12 pt
  # text and the old sizes draws exactly as it did.
  dot_size      = 2.5,
  dot_opacity   = 0.7,
  cell_dot_size = 1.5,
  # SEPARATE FROM dot_opacity, AND IT HAS TO BE. One control drove both the 3-5
  # replicate-mean markers and a swarm of several hundred cells. Those layers
  # want opposite values: mean markers need to read as solid, and a dense swarm
  # needs to be faint enough to show density rather than a filled blob. Sharing
  # one number means every setting is wrong for one of them.
  cell_dot_opacity = 0.35,
  # Replicate-mean markers. These were fixed at size 5 with a heavy outline and
  # full opacity, which on a real nine-condition figure buries the distribution
  # they are supposed to sit on top of. Opaque now that a thin border, not
  # size, is what separates them from the cells.
  mean_opacity  = 1,
  # THE BORDER AROUND EACH REPLICATE MEAN: "white", "black" or "none".
  #
  # A mean is the color of its own cells, so without a border it sinks into
  # them - measured on the render, the light-blue mean all but vanished into
  # light-blue cells. The border is a slightly larger point of the border color
  # drawn underneath, NOT a fillable shape (21-25) with fill = replicate: that
  # would put replicate colors on the fill scale the Group legend is keyed to,
  # draw a marker glyph into every Group key, and offer five shapes against the
  # nine replicate shapes. The underlay changes no scale and no legend.
  mean_outline  = "white",
  # HOW FAR SIDEWAYS A CONDITION'S REPLICATE MEANS MAY MOVE, as a fraction of
  # the mark width (the bar, or its dodged share of the slot). 0 stacks them on
  # one vertical line, where they cover each other and the error bar.
  #
  # THE MEANS MOVE ONLY AS FAR AS THEY NEED TO (place_rep_means()): each sits
  # on the centre line unless another mean is in the way, and never outside
  # the violin when one is drawn. Replicate 1 was leftmost in every condition
  # at a fixed offset, which put a mean outside a narrow violin and let two
  # means at one height cover each other. Placement is deterministic, so a
  # download matches its preview.
  mean_spread   = 1,
  # THIN LINES JOINING EACH REPLICATE'S MEANS ALONG THE X AXIS, within one
  # group or block. Off by default: they say the replicates are PAIRED - one
  # experiment ran every condition - which is the operator's knowledge, not the
  # data's. Where it holds, they show the effect repeating replicate by
  # replicate.
  replicate_lines = FALSE,
  # THEIR WIDTH, scaled with the text like every line (line_scale()). 0.4 is
  # what they were drawn at before it was a setting.
  replicate_lines_width  = 0.4,
  # THEIR BORDER, "white", "black" or "none": the same lines, wider, in this
  # color, drawn underneath, as the replicate means get one. White by default,
  # like the means', so a line crossing a cloud of cells
  # stays readable.
  replicate_lines_border = "white",
  # WHICH VARIABLE EACH LAYER'S COLOR CARRIES. ggplot allows one scale per
  # aesthetic, so the assignment is fixed and uniform across every plot type:
  #
  #   fill   = Group      bars, boxes, violin bodies
  #   color = Replicate  individual points, replicate means
  #   shape  = Replicate  both, independently toggleable
  #
  # Each layer can opt out of its scale and take a fixed neutral instead, which
  # is what these three control. Turning all of them off gives an entirely
  # monochrome figure, and the violin's works the same way as
  # everything else.
  color_means_by_rep   = TRUE,
  color_points_by_rep  = TRUE,
  # GREY BY DEFAULT. In a SuperPlot color belongs to the replicate, and a
  # group-colored violin put a second palette under the replicate colors - a
  # green replicate's cells disappeared into a green violin. Group is carried by
  # the side-by-side blocks instead. The tick is still there for bar and box
  # figures that want it.
  color_violin_by_group = FALSE,
  # Fraction of a dodged slot the beeswarm may occupy. Below 1 so adjacent
  # groups keep a visible gap; the corral enforces it (see the swarm layer).
  swarm_width   = 0.8,
  # Violin fill opacity. The outline is always drawn; this is how solid the
  # body is behind the points sitting in it.
  violin_opacity = 0.25,
  # HOW GROUP IS SHOWN IN A SUPERPLOT, where color is already spoken for.
  #
  # A SuperPlot spends color on the REPLICATE - that is the entire point of
  # the idiom - so a second categorical factor has nowhere obvious to go. The
  # three options are genuinely different trades, not cosmetic variants:
  #
  # THERE IS NO "Group shown by" SETTING ANY MORE.
  #
  # It existed because SuperPlot mean markers were filled shapes with
  # fill = Replicate, which took the fill scale away from Group and left Group
  # with nowhere to go - so it had to be given the violin outline, or nothing,
  # via a dropdown that applied to one plot type only. Now that fill belongs to
  # Group on every plot type, Group is carried by the bar, box or violin like
  # any other variable, and "color the violin by group or not" is just
  # color_violin_by_group above. Two earlier answers to this question - a
  # colored violin outline and an invisible legend-only layer - are both gone.
  # Scales with the text; 4.5 draws at 3.0 with the 1.5-column preset.
  mean_marker_size = 4.5,
  # THE GRAND-MEAN CROSSBAR, AND WHETHER IT IS DRAWN AT ALL.
  #
  # It had no control of its own. It was drawn under `is_super && show_errorbars`,
  # which is two faults in one condition:
  #
  #   - on a SuperPlot it could not be switched off without also losing the
  #     error bars, because one checkbox governed both marks
  #   - on Box and Violin it was never drawn, so those types carried NO mark for
  #     the mean at all - and a box shows a median while every statistic this
  #     app computes is a mean of replicate means
  #
  # Ported from the Measurement processing app, where the same gap was found and the
  # same toggle added. NOT DRAWN ON A BAR in either app, whatever this is set
  # to: a bar's top edge IS the mean, so a crossbar there draws a line along an
  # edge already on the figure.
  #
  # It still requires the error bars, and that is deliberate rather than
  # leftover: "Mean ± SEM" is ONE summary layer, and this chooses whether the
  # mean inside it is marked explicitly. Both apps behave the same way.
  mean_marker   = TRUE,
  # ONE PALETTE PER LAYER, WHERE THE LAYER ENCODES SOMETHING OF ITS OWN.
  #
  # Ported from the Measurement processing app, but only half of it. There, all four
  # layers got independent palettes. HERE THE POINTS AND THE REPLICATE MEANS
  # MUST KEEP SHARING ONE - see the rep_color control - because matching a
  # cloud to its mean marker by color is how a reader judges whether the
  # replicates agree, and that is the whole point of a SuperPlot. `rep_color`
  # changes that shared palette; it does not split it.
  #
  # What genuinely wanted its own: the violin, which otherwise takes the same
  # fill as the bar it sits on top of, and the Mean ± SEM marks, which had no
  # color control at all.
  #
  # "match" follows the figure-wide Group palette, so a figure built before
  # these existed renders identically.
  violin_color  = "match",
  mean_color    = "match",
  # ERROR BARS AND THE CROSSBAR STAY BLACK BY DEFAULT. The argument against
  # coloring them still stands - an error bar is a statement about uncertainty,
  # not a category - so this is opt-in.
  color_mean_by_group = FALSE,
  errbar_cap    = 0.15,
  y_axis_title  = "Mean",
  units         = "",
  y_min         = "",
  y_max         = "",
  # A TRUNCATION OF THE Y AXIS: the region from y_cut_from to y_cut_to is cut
  # out. Blank is no cut. See y_axis_plan() in the shared block.
  #
  # y_cut_share IS A FIXED CAP, NOT A SETTING: the part above the cut is drawn
  # at its natural scale and never takes more than this percent of the height.
  # It has no "Upper part (%)" field, as in Measurement
  # processing, because a cap changes nothing while the part above is short,
  # which is the usual case.
  y_cut_from    = "",
  y_cut_to      = "",
  y_cut_share   = 30,
  axis_lines    = TRUE,
  y_title       = TRUE,
  y_values      = TRUE,
  y_percent     = FALSE,   # tick labels x 100 with %; see axis_value_labels()
  y_units       = TRUE,
  errorbars     = TRUE,
  dots          = TRUE,
  # TRUE BECAUSE THE DEFAULT PLOT TYPE IS SuperPlot, AND THESE ARE NOT
  # OPTIONAL TO IT. A SuperPlot is the distribution, the points inside it and
  # the replicate means on top; with both of these FALSE the default view would
  # open as bare mean markers on an empty panel.
  #
  # The observer that switches them on when SuperPlot is SELECTED cannot cover
  # this: it is ignoreInit = TRUE, so it never fires for the value the app
  # starts with. Defaults have to be internally consistent on their own.
  include_beeswarm   = TRUE,
  include_violin     = TRUE,
  # PLAIN CIRCLES FOR THE CELLS. At 1.2 pt and 35% opacity, triangles and
  # squares read as texture rather than as a code.
  #
  # THE REPLICATE MEANS ARE ALWAYS CIRCLES, with no setting. Nine glyphs of
  # unequal weight make an open + or asterisk read
  # as a different kind of mark, so a replicate looks like an outlier because
  # of its glyph; color, and place_rep_means(), tell the means apart.
  shape_by_replicate = FALSE,
  # Default OFF: the published SuperPlot convention is that replicate color
  # coding conveys agreement between replicates without needing to name them,
  # and a second legend crowds the figure. Available for when the replicates
  # themselves need to be identified.
  show_replicate_legend = FALSE,
  n_count       = TRUE,
  legend        = TRUE,
  bracket_show  = TRUE,
  bracket_threshold = "0.05",
  bracket_tip   = 0.02,
  bracket_lwd   = 0.4,
  # IN POINTS, like every other text size, and the preset's. It was passed to
  # geom_text as millimetres under a label reading "pt", so the old default of
  # 5 drew stars at about 14 pt. A settings file that stores the old value in
  # millimetres is converted on restore; see restore of `brackets`.
  bracket_text_sz = FIGURE_PRESETS$onehalf$bracket,
  bracket_y_nudge = 4,
  # 8% of the data range between stacked brackets. 6% was measured against an
  # 8 x 6 in canvas; on the smaller preset panels a lower bracket's stars sat
  # on the line of the one above.
  bracket_step  = 8,
  bracket_label = "stars",
  export_width  = FIGURE_PRESETS$onehalf$width,
  export_height = FIGURE_PRESETS$onehalf$height,
  export_dpi    = "300",
  export_format = "png"
)

# What a plot type implies for the two optional layers, given what the operator
# currently has switched on. PURE — no session, no input, no side effects — so
# the whole policy is one table that can be reasoned about without a browser.
#
# `cur` is the CURRENT layer state, and returning it unchanged is what makes a
# layer sticky: switching Bar -> Box must not resurrect a violin the operator
# deliberately turned off. Only a rule that names a layer overrides them.
#
#   superplot  both ON   - a SuperPlot IS the distribution, the points inside
#                          it and the replicate means on top. Group is carried
#                          by position and the group row under the axis, not
#                          by the violin, which is grey by default.
#   bar / box  violin OFF - both already show a summary shape, and a violin on
#                          top of one is two competing summaries of the same
#                          data in the same space.
#   violin     violin ON  - that type is defined as this layer with nothing
#                          underneath it.
#
# The operator can switch any of it back afterwards; these apply on a CHANGE of
# plot type only. See plot_layers in server() for who calls this and why the
# result is not read back out of the browser.
reconcile_layers <- function(type, cur) {
  switch(type,
    superplot = list(beeswarm = TRUE,         violin = TRUE),
    bar       = list(beeswarm = cur$beeswarm, violin = FALSE),
    box       = list(beeswarm = cur$beeswarm, violin = FALSE),
    violin    = list(beeswarm = cur$beeswarm, violin = TRUE),
    cur)
}

# Replicate color/shape coding (used across all plot types; never legended).
# Okabe-Ito qualitative palette — colorblind-safe and matches the orange/blue/
# grey convention of published SuperPlots. Recycled if replicates exceed 9.
REP_COLORS <- c("#E69F00", "#56B4E9", "#009E73", "#CC79A7", "#0072B2",
                "#D55E00", "#F0E442", "#999999", "#000000")

# Palettes for the REPLICATE coding, selectable independently of the Group
# palette. Until now this was REP_COLORS alone with no control anywhere, so the
# individual points and replicate means could only ever be those nine colors.
#
# HELD AS LITERAL HEX RATHER THAN BUILT FROM scale_*_brewer(). rep_cols is a
# named vector handed to scale_color_manual, not a ggplot scale constructor,
# so a palette function would have to be called for its values anyway - and
# hardcoding removes any question about which package supplies it inside the
# webR bundle. Nine entries each because rep_palette() recycles beyond that.
#
# Okabe-Ito leads and is the default: it is the one set here chosen for
# colorblind safety, and replicate color is the whole mechanism by which a
# reader judges whether repeats agree.
# Neutral tones for a layer that has opted out of its color scale. Two values
# per tone because the marks and the violin body need very different weights:
# a point at the violin's grey would vanish into it.
NEUTRAL_TONES <- list(
  dark   = list(mark = "grey20", violin = "grey80"),
  medium = list(mark = "grey45", violin = "grey87"),
  light  = list(mark = "grey65", violin = "grey93")
)

REPLICATE_PALETTES <- list(
  okabe     = REP_COLORS,
  classic   = c("#66C2A5", "#FC8D62", "#8DA0CB", "#E78AC3", "#A6D854",
                "#FFD92F", "#E5C494", "#B3B3B3", "#4D4D4D"),
  bold      = c("#E41A1C", "#377EB8", "#4DAF4A", "#984EA3", "#FF7F00",
                "#FFFF33", "#A65628", "#F781BF", "#999999"),
  dark      = c("#1B9E77", "#D95F02", "#7570B3", "#E7298A", "#66A61E",
                "#E6AB02", "#A6761D", "#666666", "#333333"),
  viridis   = c("#440154", "#472D7B", "#3B528B", "#2C728E", "#21908C",
                "#27AD81", "#5DC863", "#AADC32", "#FDE725"),
  grayscale = c("#1A1A1A", "#4D4D4D", "#808080", "#B3B3B3", "#D9D9D9",
                "#333333", "#666666", "#999999", "#CCCCCC"),
  # ADDED SO THE REPLICATE SELECTOR OFFERS THE SAME RANGE AS THE GROUP ONE.
  # Purely additive: the six above keep their exact values, so no existing
  # figure and no existing settings file changes. Same hardcoded-hex reasoning
  # as the rest of this list.
  pastel    = c("#FBB4AE", "#B3CDE3", "#CCEBC5", "#DECBE4", "#FED9A6",
                "#FFFFCC", "#E5D8BD", "#FDDAEC", "#F2F2F2"),
  paired    = c("#A6CEE3", "#1F78B4", "#B2DF8A", "#33A02C", "#FB9A99",
                "#E31A1C", "#FDBF6F", "#FF7F00", "#CAB2D6"),
  accent    = c("#7FC97F", "#BEAED4", "#FDC086", "#FFFF99", "#386CB0",
                "#F0027F", "#BF5B17", "#666666", "#1B9E77"),
  blues     = c("#F7FBFF", "#DEEBF7", "#C6DBEF", "#9ECAE1", "#6BAED6",
                "#4292C6", "#2171B5", "#08519C", "#08306B")
)

# Shapes for replicate coding, when "Points as shapes" is on.
#
# SOLID ONLY. The whole glyph is set by `color`, which is the aesthetic
# replicate owns on every plot type. A filled/outlined set (21-25) was used for
# SuperPlot markers while their interior carried the replicate color, but that
# took `fill` away from Group and forced a separate mechanism for encoding it;
# with fill returned to Group, an outlined glyph would show replicate as a thin
# ring and there is nothing to gain from it.
# The open shapes after the ninth keep a tenth replicate and later ones apart.
REP_SHAPES_SOLID  <- c(16, 15, 17, 18, 3, 8, 7, 4, 10,
                       1, 0, 2, 5, 6, 12, 13, 14, 9, 11)

# Replicate ids in counting order: 1, 2, ... 10, not 1, 10, 2 as text sorts.
sort_reps <- function(reps) {
  reps <- unique(as.character(reps))
  reps[order(suppressWarnings(as.numeric(reps)), reps)]
}

# Map a set of replicate ids to a named color/shape vector (stable ordering by
# sorted id) so the swarm and the mean markers share identical coding.
#
# NO TWO REPLICATES SHARE A COLOR. Past the palette's end come the mixes of two
# of its own colors, so the first nine keep theirs whatever is loaded after.
rep_palette <- function(reps, values) {
  reps <- sort_reps(reps)
  n <- length(reps)
  if (is.character(values) && n > length(values)) {
    base <- values
    for (step in seq_len(length(base) - 1L)) {
      for (i in seq_len(length(base) - step)) {
        if (length(values) >= n) break
        mix <- colorRampPalette(base[c(i, i + step)])(3)[2]
        if (!mix %in% values) values <- c(values, mix)
      }
    }
  }
  setNames(values[((seq_len(n) - 1) %% length(values)) + 1], reps)
}

# THE PANEL'S HEIGHT IN POINTS, ESTIMATED: the figure's height less what sits
# above and below the panel - margins, the title, the n count, a legend above or
# below, the x-axis labels at their angle, and the group row. It is what turns a
# bracket label's size in points into data units, so each label gets the room
# it needs. An estimate, like auto_label_angle(): nothing can measure text while
# the plot is built. Its errors change only how much room the labels get, and
# the character widths it assumes err wide, which gives them more.
#
# A WRAPPED NAME IS TALLER, AND COUNTS SO (wrap_label(), shared block). Each
# line after the first adds 1.1 of its text size, the axis labels' and the group
# row's line spacing: `x_labels` are the labels as drawn, `group_row` is how
# many lines the group row's longest label takes (0 when there is no row), and
# `legend_lines` the same for the Group legend's keys. A label's width is its
# longest line (widest_line()). Names that fit one line give the estimate it
# always gave.
estimate_panel_pt <- function(fig_h_in, s, axis_pt, has_title, title_pt,
                              show_n, n_pt, legend_rows, legend_pt,
                              x_labels, x_pt, x_angle, group_row,
                              legend_lines = 1L, group_row_pt = x_pt) {
  base   <- axis_pt * 13 / 12
  widest <- widest_line(x_labels) * 0.55 * x_pt
  tall   <- (max(label_lines(x_labels), 1L) - 1) * 1.1 * x_pt
  x_band <- if (x_angle == 0) 1.2 * x_pt + tall
            else if (x_angle == 90) widest
            else (widest + x_pt + tall) * 0.71
  used <- 14 * s + 0.15 * 28.35 * s + 0.8 * base + x_band +
          (if (has_title) 1.2 * title_pt + 0.5 * base else 0) +
          (if (show_n) 1.2 * n_pt + 0.4 * base else 0) +
          legend_rows * (1.5 * legend_pt + 4) +
          (if (legend_rows > 0) (legend_lines - 1) * 1.1 * legend_pt else 0) +
          (if (group_row > 0) (2.3 + 1.1 * (group_row - 1)) * group_row_pt else 0)
  max(72, fig_h_in * 72 - used)
}

# THE PANEL'S WIDTH IN POINTS, ESTIMATED the same way: the figure's width less
# the plot margins, the y tick labels and ticks, the y title, and a legend at
# the left or right. It turns a replicate mean's diameter in points into x
# units, so place_rep_means() can keep the means apart. Its errors change only
# how much room the means are given.
estimate_panel_width_pt <- function(fig_w_in, s, axis_pt, y_labels, show_y_values,
                                    show_y_title, y_title_pt, legend_side_pt = 0) {
  y_text <- if (show_y_values) widest_line(y_labels) * 0.55 * axis_pt + 0.2 * axis_pt
            else 0
  used <- 20 * s + 0.15 * 28.35 * s + y_text +
          (if (show_y_title) 1.8 * y_title_pt else 0) + legend_side_pt
  max(72, fig_w_in * 72 - used)
}

# A SOLID POINT'S DIAMETER IN POINTS, from ggplot2's size and stroke: the glyph
# is drawn at size * .pt + stroke * .stroke / 2 points, a solid circle (shape
# 16) spans 0.75 of that, and its outline adds the stroke's width again.
point_diameter_pt <- function(size, stroke = 0.5) {
  lwd_pt <- stroke * .stroke / 2 * 72 / 96
  0.75 * (size * .pt + stroke * .stroke / 2) + lwd_pt
}

# THE VIOLIN'S HALF-WIDTH AT A HEIGHT, in x units, as geom_violin() draws it
# here: stat_ydensity's density (nrd0 bandwidth, 512 points, trimmed to the
# data's range), scaled so its widest point is half the drawn width
# (scale = "width"). Returns a function of y; 0 outside the data's range, and
# NULL where no violin is drawn (fewer than two distinct values).
violin_halfwidth <- function(values, width) {
  values <- values[is.finite(values)]
  if (length(unique(values)) < 2) return(NULL)
  d  <- stats::density(values, bw = stats::bw.nrd0(values), n = 512,
                       from = min(values), to = max(values))
  hw <- d$y / max(d$y) * width / 2
  function(y) stats::approx(d$x, hw, xout = y, yleft = 0, yright = 0)$y
}

# WHERE EACH REPLICATE MEAN SITS SIDEWAYS, as an offset from its mark's centre
# in x units. A swarm of the means, one mark at a time: each mean goes as near
# the centre line as it can without touching a mean already placed, and never
# outside the room it is given.
#
#   y        the means, in DRAWN units (plan$fwd()), so a truncation counts
#   room     each mean's largest allowed offset, in x units: half the mark,
#            times the operator's Spread, and inside the violin where one is
#            drawn (its half-width at that height less the mean's radius)
#   d_pt     the mean's diameter in points, its border included
#   x_pt     points per x unit; y_pt points per drawn y unit
#   side     -1 or 1, the side a mean tries first when both are free; lower
#            replicates go left, so the replicates keep roughly their order
#   keep_out each mean's half-width of the centre strip it must not sit in,
#            in points; 0 for none. The SEM bar's strip, for the means beside
#            it (place_means()).
#
# Means are placed lowest first. Where every free spot inside the room is
# taken, the mean goes to the spot inside the room farthest from the others
# and the strip, so it may touch them but still never leaves its violin.
place_rep_means <- function(y, room, d_pt, x_pt, y_pt, side,
                            keep_out = rep(0, length(y))) {
  n   <- length(y)
  off <- numeric(n)
  if (n == 0) return(off)
  dy_all <- y * y_pt
  placed <- integer(0)
  for (i in order(y, side)) {
    # A mean with no value is not drawn, and takes up no room.
    if (!is.finite(dy_all[i])) next
    r <- max(0, room[i], na.rm = TRUE) * x_pt
    near <- placed[abs(dy_all[placed] - dy_all[i]) < d_pt]
    ko   <- max(0, keep_out[i], na.rm = TRUE)
    if (!length(near) && ko == 0) { placed <- c(placed, i); next }
    # Each near mean forbids an interval of offsets, in points, and so does
    # the strip.
    half <- sqrt(pmax(0, d_pt^2 - (dy_all[near] - dy_all[i])^2))
    lo <- c(off[near] * x_pt - half, if (ko > 0) -ko)
    hi <- c(off[near] * x_pt + half, if (ko > 0) ko)
    blocked <- function(x) any(x > lo + 1e-9 & x < hi - 1e-9)
    # The free offsets nearest the centre are 0 or an interval's edge.
    cand <- c(0, lo, hi)
    cand <- cand[abs(cand) <= r + 1e-9]
    free <- cand[!vapply(cand, blocked, logical(1))]
    if (length(free)) {
      best <- free[order(abs(free), -sign(free) * side[i])][1]
    } else {
      grid <- seq(-r, r, length.out = 41)
      # The strip's edge counts as a mean's centre-to-centre distance d_pt.
      gap  <- vapply(grid, function(x) min(c(sqrt((x - off[near] * x_pt)^2 +
                                                  (dy_all[near] - dy_all[i])^2),
                                             if (ko > 0) abs(x) - ko + d_pt)),
                     numeric(1))
      best <- grid[order(-round(gap, 6), abs(grid))][1]
    }
    off[i] <- best / x_pt
    placed <- c(placed, i)
  }
  off
}

# THE SIGNIFICANCE BRACKETS, STACKED IN DRAWN UNITS. `plan` is the y axis
# (y_axis_plan()), so a bracket above a truncation is spaced by what the eye
# sees rather than by data units, which are compressed there.
#
# Narrowest first, each at its base plus `nudge`, then pushed up until it is
# `step` above every bracket it overlaps. STEP IS AT LEAST THE LABEL'S HEIGHT
# plus a gap, passed in already converted from points: a percentage of the data
# range alone left a star sitting on the line of the bracket above whenever the
# figure was small or the range tall. Brackets whose ends touch count as
# overlapping, so their tips never meet.
#
# A BRACKET IS NEVER LEFT IN A TRUNCATION'S GAP, where the white band would
# hide it; it is lifted to just above the cut.
stack_brackets <- function(br, plan, nudge, step) {
  br <- br[order(br$xmax - br$xmin), , drop = FALSE]
  out_of_gap <- function(t) {
    if (!is.null(plan$gap) && t > plan$gap[1] - 1e-9 && t < plan$gap[2] + nudge) {
      plan$gap[2] + nudge
    } else t
  }
  t <- vapply(plan$fwd(br$y_base) + nudge, out_of_gap, numeric(1))
  if (nrow(br) > 1) {
    for (i in 2:nrow(br)) {
      for (j in 1:(i - 1)) {
        overlap <- br$xmin[i] <= br$xmax[j] && br$xmax[i] >= br$xmin[j]
        if (overlap && t[i] < t[j] + step) t[i] <- out_of_gap(t[j] + step)
      }
    }
  }
  br$t <- t
  br$y_position <- plan$inv(t)
  br
}

# Test registry: maps display labels to internal values.
# TEST_PARAMS encodes the paired/normality settings for bidirectional
# sync between the test selector and the paired/normality dropdowns.
ALL_TESTS <- c(
  "Welch\u2019s t-test"           = "welch",
  "Student\u2019s t-test"         = "student",
  "Paired t-test"                 = "paired_t",
  "Mann-Whitney U test"           = "mann_whitney",
  "Wilcoxon signed-rank test"     = "wilcoxon",
  "Kolmogorov-Smirnov test"       = "ks",
  "Permutation test"              = "permutation"
)

UNPAIRED_TESTS <- ALL_TESTS[!ALL_TESTS %in% c("paired_t", "wilcoxon")]

TEST_PARAMS <- list(
  welch        = list(paired = "no",  normality = "yes"),
  student      = list(paired = "no",  normality = "yes"),
  paired_t     = list(paired = "yes", normality = "yes"),
  mann_whitney = list(paired = "no",  normality = "no"),
  wilcoxon     = list(paired = "yes", normality = "no"),
  ks           = list(paired = "no",  normality = "no"),
  permutation  = list(paired = "no",  normality = "no")
)

# The statistics settings' defaults: the static controls start from them, the
# server's stat_state starts from them, and a settings restore falls back to
# them for any field a file does not carry. One list, so the three cannot
# disagree.
STAT_DEFAULTS <- list(
  compare     = "none",
  ref_mode    = "pairwise",
  ref_level   = "",
  paired      = "yes",
  normality   = "yes",
  correction  = "none",
  show_all    = FALSE,
  chosen_test = "welch"
)

# The values each statistics select can hold, for checking a restored file.
STAT_CHOICES <- list(
  compare    = c("none", "between", "within", "all"),
  ref_mode   = c("pairwise", "reference"),
  paired     = c("no", "yes"),
  normality  = c("yes", "no"),
  correction = c("none", "holm", "bonferroni", "BH")
)

# The test a set of statistics settings runs, from a list with the fields of
# STAT_DEFAULTS. Pure, so the run, the settings file and the test dropdown all
# resolve it one way.
#   No test               -> "none"
#   Show all tests on     -> the test chosen from the full list
#   Show all tests off    -> derived from pairing and normality
# Every condition against every other cannot pair, so there a paired test
# becomes its unpaired equivalent, as the run always did.
effective_test_of <- function(s) {
  if (identical(s$compare, "none")) return("none")
  test <- if (isTRUE(s$show_all)) {
    s$chosen_test
  } else if (identical(s$normality, "yes")) {
    if (identical(s$paired, "yes")) "paired_t" else "welch"
  } else {
    if (identical(s$paired, "yes")) "wilcoxon" else "mann_whitney"
  }
  if (identical(s$compare, "all")) {
    test <- switch(test, paired_t = "welch", wilcoxon = "mann_whitney", test)
  }
  test
}


# =============================================================================
# UTILITY FUNCTIONS
# =============================================================================


# Map a p-value to conventional significance stars.
p_to_stars <- function(p) {
  if (is.na(p)) return("NA")
  if (p < 0.001) return("***")
  if (p < 0.01)  return("**")
  if (p < 0.05)  return("*")
  "ns"
}

# Run a single pairwise statistical test on two vectors.
# Dispatches to the appropriate test function based on test_type.
# Guards against insufficient data (n < 2) and paired length mismatches.
#
# THE RANK TESTS ARE EXACT at the sizes replicates come in (R's own rule: under
# 50 values). The large-sample approximation gave 0.012 for 5 against 5 fully
# separated, where the test's own answer is 0.008, and for 3 against 3 a p-value
# the test cannot give.
run_one_test <- function(x, y, test_type = "welch") {
  if (length(x) < 2 || length(y) < 2) {
    return(list(
      p.value = NA_real_, statistic = NA_real_,
      method  = "Fewer than 2 replicates"
    ))
  }
  is_paired <- test_type %in% c("paired_t", "wilcoxon")
  if (is_paired && length(x) != length(y)) {
    return(list(
      p.value = NA_real_, statistic = NA_real_,
      method  = "The replicates do not pair"
    ))
  }
  tryCatch({
    result <- switch(test_type,
      welch        = t.test(x, y, var.equal = FALSE),
      student      = t.test(x, y, var.equal = TRUE),
      paired_t     = t.test(x, y, paired = TRUE),
      mann_whitney = suppressWarnings(wilcox.test(x, y)),
      wilcoxon     = suppressWarnings(wilcox.test(x, y, paired = TRUE)),
      ks           = suppressWarnings(ks.test(x, y)),
      permutation  = perm_test_impl(x, y),
      stop("Unknown test type: ", test_type)
    )
    list(
      p.value   = result$p.value,
      statistic = unname(result$statistic),
      method    = result$method
    )
  }, error = function(e) {
    list(p.value = NA_real_, statistic = NA_real_,
         method  = paste0("Error: ", e$message))
  })
}

# Two-sample permutation test comparing means.
# Exact enumeration when choose(n_total, n_x) <= 10000; Monte Carlo otherwise.
perm_test_impl <- function(x, y) {
  obs_diff <- abs(mean(x) - mean(y))
  combined <- c(x, y)
  nx       <- length(x)
  n_total  <- length(combined)
  n_perms  <- choose(n_total, nx)
  # Two equal differences of means can differ in their last digits, by more the
  # larger the values, so what counts as a tie is a share of the values
  tie      <- 1e-9 * max(abs(combined), obs_diff)

  if (n_perms <= 10000) {
    perms <- combn(n_total, nx)
    perm_diffs <- apply(perms, 2, function(idx) {
      abs(mean(combined[idx]) - mean(combined[-idx]))
    })
    p_value <- mean(perm_diffs >= obs_diff - tie)
    method  <- paste0("Exact permutation test (", ncol(perms), " permutations)")
  } else {
    n_mc <- 10000
    # SEEDED, AND THE SEED IS DERIVED FROM THE DATA, NOT FIXED.
    #
    # An unseeded Monte Carlo p-value differs every time the same comparison is
    # run on the same numbers. That breaks the promise the settings JSON makes:
    # restore a saved analysis and the p-values - and therefore which brackets
    # cross the significance threshold and which stars are drawn - can come back
    # different. A published figure has to be reproducible from its settings
    # file.
    #
    # Deriving the seed from the data rather than pinning a constant keeps
    # different comparisons statistically independent of one another, while
    # making any single comparison repeatable. The seed is restored afterwards
    # so this does not perturb the session's RNG stream.
    old_seed <- if (exists(".Random.seed", .GlobalEnv)) {
      get(".Random.seed", .GlobalEnv)
    } else NULL
    on.exit({
      if (is.null(old_seed)) {
        suppressWarnings(rm(".Random.seed", envir = .GlobalEnv))
      } else {
        assign(".Random.seed", old_seed, envir = .GlobalEnv)
      }
    }, add = TRUE)
    set.seed(sum(utf8ToInt(paste(format(sort(combined), digits = 12),
                                 collapse = ""))) %% .Machine$integer.max)
    perm_diffs <- replicate(n_mc, {
      idx <- sample(n_total, nx)
      abs(mean(combined[idx]) - mean(combined[-idx]))
    })
    # PLUS ONE ABOVE AND BELOW (Phipson and Smyth 2010). The observed labelling
    # is one of the permutations, and a random sample may miss every one as
    # extreme as it, so the plain proportion can be 0: a p-value no permutation
    # test can give. Counting the observed one bounds the p-value below by
    # 1 / (n_mc + 1). The exact branch above needs no such term: combn()
    # enumerates the observed labelling itself.
    p_value <- (sum(perm_diffs >= obs_diff - tie) + 1) /
               (n_mc + 1)
    method  <- paste0("Permutation test (", n_mc, " Monte Carlo samples)")
  }

  list(p.value = p_value, statistic = mean(x) - mean(y), method = method)
}

# Check whether all compared levels share the same set of replicate IDs.
# Returns character(0) if valid, or a character vector of issue descriptions.
#
# SPLIT ON THE LEVELS PRESENT, NOT ON THE FACTOR. The analyzed data carries
# Condition and Group as factors over every level in the experiment, and
# tapply() over a factor returns an entry - NULL - for each level with no rows.
# A group that simply lacks one condition then compared its real replicate set
# against NULL and reported mismatched replicate IDs for a design that pairs
# perfectly, which blocked the paired test. Measured with KO missing DrugB in
# every replicate: one false issue "within", none from the character values.
# as.character() splits on the levels a group actually has, which is the
# question being asked, and gives the same answer on the pooled data.
validate_pairing <- function(td, compare) {
  issues <- character(0)

  if (compare == "within") {
    for (g in unique(td$Group)) {
      gd    <- td[td$Group == g, ]
      conds <- unique(gd$Condition)
      if (length(conds) < 2) next
      rep_sets <- tapply(gd$Replicate, as.character(gd$Condition),
                         function(r) sort(unique(r)), simplify = FALSE)
      ref <- rep_sets[[1]]
      for (nm in names(rep_sets)[-1]) {
        if (!identical(rep_sets[[nm]], ref)) {
          issues <- c(issues, paste0(
            "Group \u2018", g,
            "\u2019: mismatched replicate IDs across conditions"
          ))
          break
        }
      }
    }
  } else if (compare == "between") {
    for (cond in unique(td$Condition)) {
      cd   <- td[td$Condition == cond, ]
      grps <- unique(cd$Group)
      if (length(grps) < 2) next
      rep_sets <- tapply(cd$Replicate, as.character(cd$Group),
                         function(r) sort(unique(r)), simplify = FALSE)
      ref <- rep_sets[[1]]
      for (nm in names(rep_sets)[-1]) {
        if (!identical(rep_sets[[nm]], ref)) {
          issues <- c(issues, paste0(
            "Condition \u2018", cond,
            "\u2019: mismatched replicate IDs across groups"
          ))
          break
        }
      }
    }
  }

  issues
}

# The label of one Group x Condition pair, as the reference list and the run
# both write it.
cell_label <- function(group, condition) {
  paste(group, condition, sep = " \u00d7 ")
}

# How many comparisons a statistics spec makes on a data frame. The count under
# the settings and the skip rule both use it, so the number on screen is the
# number the run makes.
#
# A comparison to reference counts only in a context that holds the reference.
# A group lacking that condition has nothing to compare against it, and the run
# makes no pairs there (compute_statistics()).
count_comparisons <- function(td, spec) {
  if (is.null(td) || nrow(td) == 0 || identical(spec$test, "none")) return(0)
  ref <- if (identical(spec$ref_mode, "reference")) spec$ref_level %||% "" else NULL
  in_context <- function(lv) {
    lv <- unique(as.character(lv))
    if (length(lv) < 2) return(0)
    if (is.null(ref)) return(choose(length(lv), 2))
    if (ref %in% lv) length(lv) - 1 else 0
  }
  grp  <- as.character(td$Group)
  cond <- as.character(td$Condition)
  switch(spec$compare,
    within  = sum(vapply(unique(grp),  function(g) in_context(cond[grp == g]),  numeric(1))),
    between = sum(vapply(unique(cond), function(k) in_context(grp[cond == k]), numeric(1))),
    all     = in_context(cell_label(grp, cond)),
    0)
}

# Why a statistics spec cannot run on a data frame, or NULL when it can. The
# sentence names the cause only; the caller says whether the statistics will be
# skipped or were.
#
# SKIP, AND SAY SO. When the settings cannot run on the data, the analysis still
# runs and draws the plot with no statistics, and this says why. It is the rule
# the Measurement processing app follows for a math operation that names nothing.
# Each of these used to fail differently, and silently or fatally:
#   - a paired test on replicate sets that differ disabled Run statistics, and
#     running it anyway would have paired only the shared replicates
#   - a reference that named nothing fell back to every pair
#   - one Group x Condition under every-to-every closed the session in combn()
stats_skip_reason <- function(td, spec) {
  if (identical(spec$test, "none")) return(NULL)
  if (is.null(td)) return("There is no data to compare.")
  # A row with no level name would be counted into every comparison beside the
  # real rows, inflating n with NA values. Say so rather than compute it.
  if (anyNA(td$Condition) || anyNA(td$Group)) {
    return("Some rows have no condition or group name.")
  }
  if (identical(spec$ref_mode, "reference")) {
    ref <- spec$ref_level %||% ""
    if (!nzchar(ref)) return("Choose a reference to compare to.")
    present <- switch(spec$compare,
      within  = as.character(td$Condition),
      between = as.character(td$Group),
      all     = cell_label(as.character(td$Group), as.character(td$Condition)),
      character(0))
    if (!ref %in% present) {
      what <- switch(spec$compare, within = "condition", between = "group",
                     "group and condition pair")
      return(paste0("The reference \u201c", ref, "\u201d is not a ", what,
                    " in this data."))
    }
  }
  if (spec$test %in% c("paired_t", "wilcoxon") &&
      spec$compare %in% c("within", "between")) {
    issues <- validate_pairing(td, spec$compare)
    if (length(issues) > 0) {
      return(paste0("A paired test needs the same replicates in every compared ",
                    "level. ", paste(issues, collapse = "; "), "."))
    }
  }
  if (count_comparisons(td, spec) == 0) {
    return("These settings make no comparisons in this data.")
  }
  NULL
}

# Run a statistics spec on the analyzed data. Returns list(results, reason): the
# comparison table, or NULL when nothing ran, and why nothing ran, or NULL.
#
# A PLAIN FUNCTION OF ITS TWO ARGUMENTS. It reads no input and no state, so Run
# Analysis and a settings restore run exactly the same code, and a test can call
# it without a session. It was the body of the Run statistics observer, which
# read its settings out of the browser.
compute_statistics <- function(td, spec) {
  reason <- stats_skip_reason(td, spec)
  if (!is.null(reason) || identical(spec$test, "none")) {
    return(list(results = NULL, reason = reason))
  }

  test_type  <- spec$test
  compare    <- spec$compare
  ref_mode   <- spec$ref_mode
  ref_level  <- spec$ref_level
  correction <- spec$correction

  # The pairing follows the test, so the values extracted match the test run.
  is_paired <- test_type %in% c("paired_t", "wilcoxon")

  results_list <- list()

  # Comparison pairs among one context's levels.
  #
  # NO PAIRS, NEVER EVERY PAIR, WHERE THE REFERENCE IS ABSENT. This used to fall
  # back to combn() whenever the reference was not among the levels, which
  # silently turned a comparison to reference into every pairwise comparison:
  # measured as 6 rows where 4 were asked for, with nothing on screen to say so.
  # A context without the reference now contributes nothing, and a reference
  # missing from the data entirely never gets here (stats_skip_reason()). Fewer
  # than two levels make no pairs, where combn() raised an error that closed the
  # session.
  make_pairs <- function(lvls) {
    lvls <- as.character(lvls)
    if (length(lvls) < 2) return(list())
    if (identical(ref_mode, "reference")) {
      if (!ref_level %in% lvls) return(list())
      return(lapply(setdiff(lvls, ref_level), function(l2) c(ref_level, l2)))
    }
    combn(lvls, 2, simplify = FALSE)
  }

  # Paired values are matched by replicate; unpaired values are taken whole.
  # A replicate mean that is missing (no cell with a value) is left out here,
  # and a pair missing either half, so n1 and n2 count what the test is given:
  # t.test dropped it silently while the table counted it, and the permutation
  # test and the n < 2 guard took it as a value.
  get_values <- function(data, col_name, pair) {
    if (is_paired) {
      x_df   <- data[data[[col_name]] == pair[1], c("Replicate", "Mean")]
      y_df   <- data[data[[col_name]] == pair[2], c("Replicate", "Mean")]
      merged <- merge(x_df, y_df, by = "Replicate", suffixes = c("_x", "_y"))
      merged <- merged[!is.na(merged$Mean_x) & !is.na(merged$Mean_y), , drop = FALSE]
      list(x = merged$Mean_x, y = merged$Mean_y)
    } else {
      x <- data$Mean[data[[col_name]] == pair[1]]
      y <- data$Mean[data[[col_name]] == pair[2]]
      list(x = x[!is.na(x)], y = y[!is.na(y)])
    }
  }

  # Within groups: for each group, compare conditions
  if (compare == "within") {
    for (g in unique(td$Group)) {
      gd <- td[td$Group == g, ]
      for (pair in make_pairs(unique(gd$Condition))) {
        vals <- get_values(gd, "Condition", pair)
        res  <- run_one_test(vals$x, vals$y, test_type = test_type)
        results_list[[length(results_list) + 1]] <- data.frame(
          Compare_Mode = "within",
          Group1 = g, Group2 = g,
          Condition1 = pair[1], Condition2 = pair[2],
          n1 = length(vals$x), n2 = length(vals$y),
          Statistic = res$statistic, p.value = res$p.value,
          Test = res$method, stringsAsFactors = FALSE
        )
      }
    }
  }

  # Between groups: for each condition, compare groups
  if (compare == "between") {
    for (cond in unique(td$Condition)) {
      cd <- td[td$Condition == cond, ]
      for (pair in make_pairs(unique(cd$Group))) {
        vals <- get_values(cd, "Group", pair)
        res  <- run_one_test(vals$x, vals$y, test_type = test_type)
        results_list[[length(results_list) + 1]] <- data.frame(
          Compare_Mode = "between",
          Group1 = pair[1], Group2 = pair[2],
          Condition1 = cond, Condition2 = cond,
          n1 = length(vals$x), n2 = length(vals$y),
          Statistic = res$statistic, p.value = res$p.value,
          Test = res$method, stringsAsFactors = FALSE
        )
      }
    }
  }

  # Every Group x Condition pair against every other
  if (compare == "all") {
    cells      <- unique(td[, c("Group", "Condition")])
    cells$Cell <- cell_label(cells$Group, cells$Condition)
    cell_of    <- cell_label(td$Group, td$Condition)

    for (pair in make_pairs(cells$Cell)) {
      x_vals <- td$Mean[cell_of == pair[1]]
      y_vals <- td$Mean[cell_of == pair[2]]
      x_vals <- x_vals[!is.na(x_vals)]
      y_vals <- y_vals[!is.na(y_vals)]
      c1     <- cells[cells$Cell == pair[1], ]
      c2     <- cells[cells$Cell == pair[2], ]

      res <- run_one_test(x_vals, y_vals, test_type = test_type)
      results_list[[length(results_list) + 1]] <- data.frame(
        Compare_Mode = "all",
        Group1 = c1$Group[1], Group2 = c2$Group[1],
        Condition1 = c1$Condition[1], Condition2 = c2$Condition[1],
        n1 = length(x_vals), n2 = length(y_vals),
        Statistic = res$statistic, p.value = res$p.value,
        Test = res$method, stringsAsFactors = FALSE
      )
    }
  }

  if (length(results_list) == 0) {
    return(list(results = NULL,
                reason  = "These settings make no comparisons in this data."))
  }

  results <- do.call(rbind, results_list)

  # Normalize Group/Condition columns to character. The every-to-every rows take
  # theirs from a factor column, and bracket_data() indexes named vectors with
  # these columns: a factor would index by integer code rather than by label,
  # which is right only when the level order happens to match.
  for (col in c("Group1", "Group2", "Condition1", "Condition2")) {
    if (is.factor(results[[col]])) {
      results[[col]] <- as.character(results[[col]])
    }
  }

  if (correction != "none" && nrow(results) > 1) {
    results$p.adj <- p.adjust(results$p.value, method = correction)
  } else {
    results$p.adj <- results$p.value
  }

  results$Sig <- vapply(results$p.adj, p_to_stars, character(1))

  list(results = results, reason = NULL)
}

# Why each comparison of compute_statistics() has no p-value, "" where it has one.
stat_notes <- function(results) {
  none <- is.na(results$p.value)
  note <- ifelse(none, sub("^Error: ", "", results$Test), "")
  note[none & (results$n1 < 2 | results$n2 < 2)] <- "Fewer than 2 replicates"
  note[none & grepl("essentially constant", results$Test)] <-
    "No variation between replicates"
  note
}

# The download's Test results.csv: the rows of the page's Test results, with the
# test and the correction named on every row and no value rounded. Test is the
# test that was asked for, Method what ran (an exact or a sampled version of it).
# Straight apostrophes: Excel reads a CSV's curly one as three characters.
stat_export <- function(results, spec) {
  note <- stat_notes(results)
  data.frame(
    Group_1             = results$Group1,
    Condition_1         = results$Condition1,
    Group_2             = results$Group2,
    Condition_2         = results$Condition2,
    Replicates_1        = results$n1,
    Replicates_2        = results$n2,
    Test                = gsub("\u2019", "'", names(ALL_TESTS)[match(spec$test, ALL_TESTS)]),
    Method              = ifelse(note == "", results$Test, ""),
    Statistic           = results$Statistic,
    P_Value             = results$p.value,
    P_Value_Correction  = switch(spec$correction, holm = "Holm", bonferroni = "Bonferroni",
                                 BH = "Benjamini-Hochberg", "None"),
    P_Value_Corrected   = results$p.adj,
    Significance        = results$Sig,
    Note                = note,
    stringsAsFactors    = FALSE
  )
}

# An Outliers.csv from either app: the cells a fence removed, with the fence
# named in a text column, Fence. It carries the metadata and one number column,
# so it passed as a replicate and pooled the removed cells in as measured ones.
# A measurement titled "Fence" is a number column, and is not this.
is_outliers_file <- function(df) {
  "Fence" %in% names(df) && !is.numeric(df[["Fence"]])
}

# Numeric value column(s) in a Replicate Data frame: everything that is not
# an identifier column and is numeric. In the current export format this is a
# single column, but the helper returns all matches so callers can validate.
value_cols <- function(df) {
  cand <- setdiff(names(df), IDENTIFIER_COLS)
  if (length(cand) == 0) return(character(0))
  cand[vapply(cand, function(nm) is.numeric(df[[nm]]), logical(1))]
}

# A file is a valid Replicate Data file if it has the required metadata and
# EXACTLY ONE numeric value column.
#
# EXACTLY ONE, NOT AT LEAST ONE. A FluoroMAP export always carries one - the
# analyzed measurement, math already applied - so a file with two is not a
# FluoroMAP export, and there is no basis for choosing between them. The
# previous rule accepted it and silently analyzed value_cols(df)[[1]], which is
# whichever column happened to come first in the CSV. That is a wrong answer
# with no error attached to it, and the operator has no way to notice: the
# status line goes green and the plot looks entirely reasonable.
valid_rep_format <- function(df) {
  if (is.null(df) || !is.data.frame(df)) return(FALSE)
  # A row per object or per frame is no replicate (per_row_data, shared block).
  if (!is.null(per_row_data(names(df)))) return(FALSE)
  if (!all(REQUIRED_META %in% names(df))) return(FALSE)
  if (is_outliers_file(df)) return(FALSE)
  # One kind of selection per file: two would be two sets' worth of different
  # things in one replicate. No Object column is a file exported before it
  # existed, and reads as not recorded.
  if (!is.null(parse_object_col(df[[OBJECT_COL]])$fault)) return(FALSE)
  length(value_cols(df)) == 1L
}

# Standardize an uploaded per-cell frame: keep the identifier columns present
# (including the Image/CellNumber traceability columns, so cell provenance
# survives into replicate_cell_data for a future SuperPlot) plus the single
# value column (renamed to VALUE_COL). Returns NULL for an invalid file - which
# includes a file carrying more than one candidate value column, rather than
# silently picking the first.
#
# NO Replicate COLUMN IS WRITTEN HERE, AND THAT IS DELIBERATE. Stamping it at
# read time from the slot number is correct only while
# a slot never changes its position. Removing a replicate from the
# middle renumbers every slot after it, and a number baked into the stored frame
# at upload time does not move with it: the frame would keep claiming to be
# replicate 3 while sitting in position 2, and every rename keyed by position
# would land on the wrong replicate. replicate_cell_data() assigns Replicate
# from the slot's CURRENT position instead, so there is one place that decides
# it and nothing to keep in sync.
#
# OUTLIER_TEST_COL IS KEPT HERE AND DROPPED AT THE ROW-BIND. It is one value
# per FILE, and upstream_set() reads it per stored frame, where a file that
# never had the column is still distinguishable from one that has it blank.
# Once row-bound, bind_rows() fills a missing column with NA and the two cases
# become the same. OBJECT_COL is one value per file too, read per stored frame
# by rep_object(), and goes at the same place.
#
# WHAT WAS MEASURED IS KEPT, in its own column (REP_MEASURE_COL), since the value
# column loses its name here. Like the two above it is one value per file, read
# per stored frame and dropped at the row-bind.
REP_MEASURE_COL <- ".Measured"

standardize_rep_cells <- function(df) {
  if (!valid_rep_format(df)) return(NULL)
  vc   <- value_cols(df)[[1]]
  keep <- intersect(c("Experiment_Date", OUTLIER_TEST_COL, OBJECT_COL, "Image",
                      "CellNumber", "Group", "Condition"), names(df))
  out  <- df[, c(keep, vc), drop = FALSE]
  names(out)[names(out) == vc] <- VALUE_COL
  out[[REP_MEASURE_COL]] <- rep(vc, nrow(out))
  # GROUP AND CONDITION ARE NAMES, SO THEY ARE TEXT, whatever read.csv made of
  # them. A condition folder named 1, 2, 3 - usual for a CellProfiler
  # Metadata_Condition - reads back as integer, and the first vapply(...,
  # character(1)) over display names then failed and ended the session on
  # load, before any rename.
  # Text also lets a renamed replicate and an unrenamed one bind: an integer
  # column and a character one do not.
  for (col in intersect(c("Group", "Condition"), names(out))) {
    out[[col]] <- as.character(out[[col]])
  }
  out
}

# One uploaded Replicate Data CSV, read with its identifier columns as TEXT.
# The only reader of an upload: read_rep_path() stores what it returns and
# build_rep_fault() explains what it rejected, so the two cannot disagree.
#
# A CONDITION NAMED WITH A NUMBER STAYS TEXT. Condition folders are often
# numbered, and Measurement processing exports the name unchanged unless the
# operator renames it. read.csv type-converts after removing the quotes, so a
# quoted "01" arrived as the integer 1: the leading zero was gone, a replicate
# with numbered conditions would not row-bind with one whose conditions are
# named, and the display-name lookups, which expect text, ended the session.
# Group, Image and CellNumber are identifiers in the same way. A blank
# identifier reads as "", as it always did in a column holding any text.
#
# READ TWICE because only the columns the file has may be named: read.csv warns
# about a colClasses name it cannot find. Group and Condition, never missing,
# are then read as the file holds them (with_text_cols), so a condition named
# "NA" stays one.
read_rep_csv <- function(path) {
  got <- read_any_csv(path)
  if (is.null(got)) stop("could not be read")
  df   <- got$df
  path <- got$path
  ids <- intersect(IDENTIFIER_COLS, names(df))
  if (length(ids) == 0) return(df)
  df <- read_csv_file(path, as_text = ids)
  with_text_cols(df, path, c("Group", "Condition"))
}

# What one stored replicate frame's selections are, or NA when it does not
# record it (see NOT RECORDED in the shared block).
rep_object <- function(df) {
  if (is.null(df)) return(NA_character_)
  parse_object_col(df[[OBJECT_COL]])$object
}

# What one stored replicate frame measured, as its file names it.
rep_measure <- function(df) {
  if (is.null(df)) return(NA_character_)
  as.character(df[[REP_MEASURE_COL]])[1]
}

# The replicate that already holds this file, or NA. A file saved again by a
# spreadsheet differs in its bytes and not in what was read from it.
loaded_twin <- function(bytes, df, keys, fs, sources) {
  for (i in seq_along(keys)) {
    if (identical(sources[[keys[i]]]$bytes, bytes) || identical(fs[[keys[i]]], df)) {
      return(i)
    }
  }
  NA_integer_
}

# Every kind the stored frames `fs` record, not-recorded ones left out.
rep_set_kinds <- function(fs) {
  unique(stats::na.omit(vapply(fs, rep_object, character(1))))
}

# The one kind the stored frames `fs` record, or NA when none records one or
# they record several - a pooled set of mixed kinds has no single noun.
rep_set_object <- function(fs) {
  kinds <- rep_set_kinds(fs)
  if (length(kinds) == 1L) kinds else NA_character_
}

# Styled status span. One place decides the three colors the upload rows use.
status_span <- function(color, text) {
  tags$span(style = paste0("color: ", color, "; font-size: 0.85em;"), text)
}

STATUS_OK   <- "#5cb85c"
STATUS_BAD  <- "#d9534f"
STATUS_IDLE <- "#999"
STATUS_WARN <- "#8a6d3b"

# Red status span naming why a file was rejected, or NULL if the file is a valid
# Replicate Data export.
#
# ONLY CALLED FOR A FILE read_rep_path() HAS ALREADY REJECTED, by the upload
# handler, which puts the span's text in its notification. A valid file is
# reported on by its row's mismatch status instead, which needs the pooled data
# rather than the CSV.
build_rep_fault <- function(file_input) {
  if (is.null(file_input)) return(NULL)
  df <- tryCatch(
    read_rep_csv(file_input$datapath),
    error = function(e) NULL
  )
  if (is.null(df)) {
    return(status_span(STATUS_BAD, "\u2717 could not be read as a CSV file"))
  }
  if (semicolon_csv(file_input$datapath)) {
    return(status_span(STATUS_BAD, paste0(
      "\u2717 is separated by semicolons. Upload the file Measurement processing wrote")))
  }
  # A measurement's per-object or time trace file, named for what it is: it
  # has no Group, and refused only for that it would send the operator to
  # add one. Its results go through Measurement processing first.
  per_row <- per_row_data(names(df), file_input$name)
  if (!is.null(per_row)) {
    return(status_span(STATUS_BAD, paste0(
      "\u2717 ", per_row$kind, ", which Multi-replicate analysis does not read. Load the measurement's ",
      per_row$results %||% "results file (its name ends in Results.csv)",
      " into Measurement processing, and upload the Replicate Data it exports here")))
  }
  # A Measurement processing Source data file, named as one. Without this it
  # is refused only as a file missing Group, which sends the operator looking
  # for a fault in a file that is fine and simply belongs in the other app.
  if (SOURCE_DATA_COL %in% names(df)) {
    return(status_span(STATUS_BAD,
                       "\u2717 a Source data file. Load it into Measurement processing"))
  }
  if (is_outliers_file(df)) {
    return(status_span(STATUS_BAD,
                       "\u2717 an Outliers file. It holds the cells an outlier test removed"))
  }
  missing_meta <- setdiff(REQUIRED_META, names(df))
  if (length(missing_meta) > 0) {
    return(status_span(STATUS_BAD,
                       paste0("\u2717 missing columns: ",
                              paste(missing_meta, collapse = ", "))))
  }
  obj <- parse_object_col(df[[OBJECT_COL]])
  if (!is.null(obj$fault)) {
    return(status_span(STATUS_BAD, paste0("\u2717 ", obj$fault)))
  }
  # Name the columns in both failure cases. A status line that only says the
  # file is wrong sends the operator back to a CSV with no idea what to look
  # for - and in the too-many case the columns it found ARE the answer.
  vc <- value_cols(df)
  if (length(vc) == 0) {
    if (nrow(df) == 0) return(status_span(STATUS_BAD, "\u2717 has no rows"))
    # A measurement with text in it, or decimal commas, is read as text
    text <- setdiff(names(df), IDENTIFIER_COLS)
    if (length(text) == 0) {
      return(status_span(STATUS_BAD, "\u2717 has no measurement column"))
    }
    x   <- as.character(df[[text[1]]])
    if (!any(!is.na(x) & nzchar(trimws(x)))) {
      return(status_span(STATUS_BAD, paste0("\u2717 \u201c", text[1], "\u201d holds no values")))
    }
    bad <- which(!is.na(x) & nzchar(trimws(x)) & is.na(suppressWarnings(as.numeric(x))))
    return(status_span(STATUS_BAD, paste0(
      "\u2717 the values in \u201c", text[1], "\u201d are not all numbers",
      if (length(bad) > 0) paste0(" (row ", bad[1] + 1L, " holds ", x[bad[1]], ")"))))
  }
  if (length(vc) > 1) {
    return(status_span(
      STATUS_BAD,
      paste0("\u2717 holds ", length(vc), " measurement columns (",
             paste(vc, collapse = ", "),
             ") instead of one. Upload the file Measurement processing wrote")))
  }
  NULL
}

# --- The download's Source data folder ---------------------------------------
#
# Every download carries a "Source data" folder: each replicate file as it was
# uploaded, byte for byte. Uploaded back into an empty set with the
# download's Settings.json, it reproduces the analysis.

# The name one replicate's file is given in that folder:
# "Replicate <n> - <the name it was uploaded under>".
#
# THE NUMBER IS THE REPLICATE'S POSITION, the number the Replicate column and
# the settings file's per-replicate keys use, so a file can be matched to its
# rows. It also keeps the names apart: two replicates measured on one day
# both arrive as "Replicate Data (<that date>).csv".
#
# A PREFIX ALREADY THERE IS REPLACED, NOT STACKED. A folder uploaded back in and
# downloaded again would otherwise grow "Replicate 1 - Replicate 1 - ...".
source_file_name <- function(pos, width, uploaded) {
  base <- sub("^Replicate [0-9]+ - ", "", basename(uploaded %||% ""))
  base <- gsub("[\\\\/:*?\"<>|]", "_", base)
  if (!nzchar(base)) base <- "Replicate Data.csv"
  paste0("Replicate ", formatC(pos, width = width, flag = "0"), " - ", base)
}

# The order an upload of several files adds its replicates in.
#
# A SOURCE DATA FOLDER GOES BACK IN ITS OWN ORDER. The settings file keys every
# rename and exclusion by replicate position, and the order a browser hands over
# several files is its own, so a folder uploaded back could put replicate 2's
# file in position 1 and every setting would land on the wrong replicate,
# silently. When every name carries a distinct "Replicate <n> - " prefix, the
# files are placed by it. Anything else keeps the browser's order, as before.
batch_upload_order <- function(fnames) {
  n <- suppressWarnings(as.integer(sub("^Replicate ([0-9]+) - .*$", "\\1", fnames)))
  if (anyNA(n) || anyDuplicated(n) > 0) return(seq_along(fnames))
  order(n)
}

# --- Group x Condition pair identity ----------------------------------------
#
# Mismatch detection compares PAIRS, so a pair needs a string it can be
# compared and de-duplicated by.
#
# THE SEPARATOR IS A CONTROL CHARACTER, NOT ANYTHING PRINTABLE. A group or a
# condition may legitimately contain " x ", "-", "_" or "/" - operators name
# them after treatments and timepoints - and a separator that can occur inside
# a name makes two different pairs compare equal. U+001F is the ASCII unit
# separator; it cannot appear in a CSV field that R read as a name.
PAIR_SEP <- "\u001f"

pair_key <- function(group, condition) paste0(group, PAIR_SEP, condition)

# Quoted, human-readable form of one pair key, for a status line.
pair_label <- function(key) {
  parts <- strsplit(key, PAIR_SEP, fixed = TRUE)[[1]]
  paste0("\u201c", parts[1], " \u00d7 ", parts[2], "\u201d")
}

pair_labels <- function(keys) {
  paste(vapply(keys, pair_label, character(1)), collapse = ", ")
}

# --- One replicate row ---------------------------------------------------------
#
# A ROW IS ONE LOADED FILE. There is one upload control above the
# rows, taking one CSV or several, and every file it accepts becomes a new row
# after the last; a rejected file never becomes a row. So a row has no file
# chooser of its own and is never empty: it shows the file's name, its status
# and its remove button. Replacing one replicate's file is remove, then upload.
#
# THE ROW'S IDENTITY IS A STABLE KEY, NOT ITS POSITION, and that is what makes
# removing a replicate from the middle safe. A key is minted once, never reused,
# and never moves; every element id in the row and every store entry is built
# from it. The visible "Replicate n" is rendered server-side from the key's
# CURRENT position, so a removal renumbers every row below without touching an
# id. When ids were positions, removing replicate 2 of 3 pointed the old id 2,
# which Shiny still held the deleted file under, at the surviving replicate.
#
# Keys are minted "s<n>" from a counter that only ever goes up.
rep_slot_row <- function(key, filename) {
  div(
    id    = paste0("rep_slot_", key),
    class = "rep-upload-row",
    style = "display: flex; align-items: center; gap: 10px;",
    div(style = "font-weight: bold; min-width: 100px;",
        uiOutput(paste0("rep_label_", key), inline = TRUE)),
    # The name the file was uploaded under, fixed at upload: a key's file never
    # changes. A long name is cut with an ellipsis and shown whole on hover.
    div(style = paste0("width: 300px; flex-shrink: 0; overflow: hidden; ",
                       "text-overflow: ellipsis; white-space: nowrap;"),
        title = filename, filename),
    # Per-row remove, immediately right of the name so the buttons form a fixed
    # column: the status text beside them is variable-length, and a button
    # placed after it would sit at a different x on every row.
    #
    # A PLAIN BUTTON WITH A data ATTRIBUTE, NOT AN actionButton. One delegated
    # JS handler serves every row, so there is no per-slot observer to create,
    # destroy or leak - and the rows are created by insertUI, so a handler bound
    # directly at page load would have caught only the first one anyway.
    #
    # Outlined, not solid. Filled red is the loudest color on the page, and it
    # was permanently on for a destructive action nobody is about to take; the
    # fill returns on hover, when they are.
    div(style = "width: 34px; flex-shrink: 0;",
        tags$button(type  = "button",
                    class = "btn btn-outline-danger btn-sm rep-remove",
                    `data-slot` = key,
                    title = "Remove this replicate",
                    HTML("&minus;"))),
    # Split, for a file that holds several replicates (see split_parts()). In
    # its own fixed column after remove, so both buttons line up on every row.
    # The same delegated-handler pattern as remove.
    div(style = "width: 46px; flex-shrink: 0;",
        tags$button(type  = "button",
                    class = "btn btn-outline-secondary btn-sm rep-split",
                    `data-slot` = key,
                    title = "This file holds several replicates: split it",
                    "Split")),
    # `min-width: 0` is load-bearing: a flex item defaults to min-width:auto,
    # which refuses to shrink below its longest unbreakable run and would push
    # the row wider than the page rather than wrapping the status text.
    div(style = "flex: 1 1 auto; min-width: 0;",
        uiOutput(paste0("rep_status_", key)))
  )
}

# Rewrite the replicate number in every "n___rawname" key after the replicate at
# `removed_pos` is deleted, dropping that replicate's own entries.
#
# THE RENAME AND INCLUDE STORES ARE KEYED BY POSITION, AND SO IS THE SETTINGS
# FILE. Removing replicate 2 of 3 renumbers the third replicate to 2, so every
# "3___" key has to move down with it. Without this the surviving replicate
# renders as if it had never been configured - all its renames and exclusions
# silently reverting - while the deleted replicate's settings sit in the store
# waiting to be applied to whatever lands in its position next.
#
# The raw level name is everything after the FIRST "___". A level can contain
# that sequence itself, and splitting on all of them truncates it.
renumber_position_keys <- function(store, removed_pos) {
  cur <- store()
  if (length(cur) == 0) return(invisible(NULL))
  out <- list()
  for (k in names(cur)) {
    m <- regmatches(k, regexec("^([0-9]+)___(.*)$", k))[[1]]
    if (length(m) != 3L) {           # not a position key; leave it alone
      out[[k]] <- cur[[k]]
      next
    }
    pos <- as.integer(m[2])
    if (pos == removed_pos) next
    new_pos <- if (pos > removed_pos) pos - 1L else pos
    out[[paste0(new_pos, "___", m[3])]] <- cur[[k]]
  }
  store(out)
}

# Where each saved position's file is loaded now, from the file names a settings
# file recorded by position (data_fingerprint$files) and the names loaded:
#   NULL     nothing to move: the same order, or no names recorded
#   integer  to[saved position] = current position, NA where none was loaded
#   NA       the files cannot be matched: other files, or one name twice
# THE STORES ARE KEYED BY POSITION, so the same files uploaded in another order
# put replicate 1's renames and exclusions on whichever file came first.
position_remap <- function(saved, current) {
  saved <- as.character(unlist(saved))
  if (length(saved) == 0 || identical(saved, current)) return(NULL)
  s <- saved[nzchar(saved)]
  cur <- current[nzchar(current)]
  if (anyDuplicated(s) > 0 || anyDuplicated(cur) > 0 || !setequal(s, cur)) return(NA)
  to <- match(saved, current)
  to[!nzchar(saved)] <- NA_integer_
  to
}

# A settings file with every part that has not the shape this app writes left
# out, as list(ps, dropped). A file edited by hand, or damaged, may hold a text
# where a list belongs, and one such part ended the session with every loaded
# file in it.
clean_settings <- function(ps) {
  dropped <- FALSE
  lose    <- function() { dropped <<- TRUE; NULL }
  one     <- function(v) is.atomic(v) && length(v) == 1L && !is.na(v)
  many    <- function(v) is.null(v) || is.atomic(v) ||
                         (is.list(v) && all(vapply(v, one, logical(1))))
  named   <- function(v) is.list(v) && (length(v) == 0L || !is.null(names(v)))
  # The entries of a section that hold one value each. {} is read as a list of 0
  values  <- function(v) {
    if (is.null(v)) return(NULL)
    if (!named(v)) return(lose())
    ok <- vapply(v, one, logical(1))
    if (!all(ok | vapply(v, is.null, logical(1)))) lose()
    v[ok]
  }
  for (k in c("plot", "brackets", "export", "statistics")) ps[[k]] <- values(ps[[k]])
  if (!is.null(ps$replicates) && !named(ps$replicates)) ps$replicates <- lose()
  for (k in names(ps$replicates)) {
    v <- values(ps$replicates[[k]])
    ps$replicates[[k]] <- if (grepl("_renames$", k)) lapply(v, as.character) else v
  }
  if (!is.null(ps$data_fingerprint) && !named(ps$data_fingerprint)) {
    ps$data_fingerprint <- lose()
  }
  for (k in names(ps$data_fingerprint)) {
    if (!many(ps$data_fingerprint[[k]])) ps$data_fingerprint[[k]] <- lose()
  }
  for (k in c("condition_order", "group_order")) {
    if (!many(ps[[k]])) ps[[k]] <- lose()
    if (!is.null(ps[[k]])) ps[[k]] <- as.character(unlist(ps[[k]]))
  }
  if (!is.null(ps$experiment_title) && !one(ps$experiment_title)) {
    ps$experiment_title <- lose()
  }
  list(ps = ps, dropped = dropped)
}

# A position-keyed map ("n___rawname") with each position n moved to to[n], an
# entry whose position has no place in `to` dropped. A key that is not a
# position key is left alone; the level is everything after the FIRST "___".
remap_position_keys <- function(map, to) {
  out <- list()
  for (k in names(map)) {
    m <- regmatches(k, regexec("^([0-9]+)___(.*)$", k))[[1]]
    if (length(m) != 3L) {
      out[[k]] <- map[[k]]
      next
    }
    p <- as.integer(m[2])
    np <- if (p >= 1L && p <= length(to)) to[p] else NA_integer_
    if (is.na(np)) next
    out[[paste0(np, "___", m[3])]] <- map[[k]]
  }
  out
}

# --- Splitting one file into several replicates --------------------------------
#
# A FILE IS NOT ALWAYS ONE REPLICATE. The usual set is one
# Replicate Data file per experiment day, and that is what a row assumes. Some
# experiments image several replicates in one session, each as its own
# condition folder ("Ctrl 1", "Ctrl 2", "Ctrl 3"), and so measure them into one
# file. The Split button on a row assigns each of the file's conditions to a
# replicate and names it, and the row becomes one row per replicate, where it
# stood.
#
# A SPLIT IS AN UPLOAD OF EACH REPLICATE'S ROWS, AND NOTHING ELSE. Each new row
# holds the rows of the file its conditions carry - the file's own lines, byte
# for byte - and the names chosen are ordinary per-replicate renames. Nothing
# downstream knows a split happened: the replicate number, the outlier record,
# the mismatch check, the statistics and the settings file all work as they do
# for uploaded files. That is also why the download needs nothing new: its
# Source data folder holds each replicate's rows as a file of its own, and
# uploaded back with the Settings.json it reproduces the run.

# The file's conditions grouped into replicates. `raws` are the raw condition
# names, `reps` the replicate number chosen for each (text, as a select sends
# it). Returns one vector of raw names per replicate, in ascending order of the
# numbers chosen, or NULL when fewer than two replicates were chosen: there is
# then nothing to split. The numbers order the replicates and nothing else, so
# 1 and 3 with no 2 is two replicates.
split_parts <- function(raws, reps) {
  n <- suppressWarnings(as.integer(reps))
  if (length(raws) == 0 || length(n) != length(raws) || anyNA(n)) return(NULL)
  used <- sort(unique(n))
  if (length(used) < 2) return(NULL)
  lapply(used, function(u) raws[n == u])
}

# The bytes of an uploaded file with only the rows `keep` marks: its header
# line, then each kept data line exactly as uploaded. `keep` has one entry per
# row read.csv read from the file. NULL when the lines cannot be matched to
# those rows.
#
# A ROW IS A LINE IN EVERY FILE MEASUREMENT PROCESSING WRITES, and that is the
# only assumption here. read.csv skips blank lines, so they are skipped here
# too; a field holding a line break would put one row on two lines, and the
# count below would then disagree with the rows read. That is refused rather
# than guessed, and the caller reads the result back to prove it.
split_source_bytes <- function(bytes, keep) {
  txt <- tryCatch(rawToChar(bytes), error = function(e) NULL)
  if (is.null(txt)) return(NULL)
  lines <- strsplit(txt, "\n", fixed = TRUE, useBytes = TRUE)[[1]]
  filled <- which(!grepl("^[[:space:]]*$", lines, useBytes = TRUE))
  if (length(filled) < 1L || length(filled) - 1L != length(keep)) return(NULL)
  out <- c(lines[filled[1]], lines[filled[-1]][keep])
  ends_nl <- length(bytes) > 0 && bytes[length(bytes)] == as.raw(10L)
  charToRaw(paste0(paste(out, collapse = "\n"), if (ends_nl) "\n" else ""))
}

# Whether `bytes`, read the way an upload is read, give back the rows
# `expected` holds: the same cells, under the same names, with the same values.
# A replicate's rows that fail this would not load on their own, so the
# download's Source data folder could not reproduce the run.
#
# VALUES ARE COMPARED AS NUMBERS, NOT AS COLUMNS. A replicate whose values all
# happen to be whole numbers reads back as integer where the whole file read as
# double; that is the same data.
split_part_reads_back <- function(bytes, expected) {
  tmp <- tempfile(fileext = ".csv")
  on.exit(unlink(tmp), add = TRUE)
  writeBin(bytes, tmp)
  got <- tryCatch(standardize_rep_cells(read_rep_csv(tmp)),
                  error = function(e) NULL)
  if (is.null(got) || nrow(got) != nrow(expected)) return(FALSE)
  ids <- intersect(c("Group", "Condition", "Image", "CellNumber",
                     "Experiment_Date"), names(expected))
  if (!setequal(names(got), names(expected))) return(FALSE)
  for (col in ids) {
    if (!identical(as.character(got[[col]]), as.character(expected[[col]]))) {
      return(FALSE)
    }
  }
  isTRUE(all.equal(as.numeric(got[[VALUE_COL]]),
                   as.numeric(expected[[VALUE_COL]]), tolerance = 0))
}

# The name a replicate split out of a file is shown and saved under:
# "<file> (split j of k).csv". A name already carrying a split suffix keeps
# only the newest, so a part split again does not stack them.
split_file_name <- function(uploaded, j, k) {
  base <- sub("\\.csv$", "", uploaded %||% "", ignore.case = TRUE)
  base <- sub(" \\(split [0-9]+ of [0-9]+\\)$", "", base)
  if (!nzchar(base)) base <- "Replicate Data"
  paste0(base, " (split ", j, " of ", k, ").csv")
}

# A position-keyed store ("n___rawname") after the replicate at `pos` becomes
# length(part_levels) replicates starting at `pos`. Entries before `pos` stay;
# entries after it move down by the replicates added; each entry of `pos`
# itself goes to every new replicate whose levels include its raw name, and
# nowhere else. `part_levels` holds one vector of raw names per new replicate,
# in the dimension the store is keyed by. A plain list in, a plain list out.
#
# THE SAME KEY RULE AS renumber_position_keys(): the raw name is everything
# after the FIRST "___", and a key that is not a position key is left alone.
split_position_keys <- function(map, pos, part_levels) {
  if (length(map) == 0) return(map)
  k   <- length(part_levels)
  out <- list()
  for (key in names(map)) {
    m <- regmatches(key, regexec("^([0-9]+)___(.*)$", key))[[1]]
    if (length(m) != 3L) {
      out[[key]] <- map[[key]]
      next
    }
    p <- as.integer(m[2])
    if (p < pos) {
      out[[key]] <- map[[key]]
    } else if (p > pos) {
      out[[paste0(p + k - 1L, "___", m[3])]] <- map[[key]]
    } else {
      for (j in seq_len(k)) {
        if (m[3] %in% part_levels[[j]]) {
          out[[paste0(pos + j - 1L, "___", m[3])]] <- map[[key]]
        }
      }
    }
  }
  out
}

# Pooled-replicates summary statistics. Groups by Group × Condition, then
# computes Mean, SD, SEM, Median, IQR, Skewness of the per-replicate
# "Mean" column. Uses across() to avoid column-name shadowing.
compute_replicate_summary <- function(df) {
  stat_cols <- paste0("Mean",
                      c("_Mean", "_SD", "_SEM", "_Median", "_IQR", "_Skewness"))

  df |>
    group_by(Group, Condition) |>
    summarise(
      across(Mean, list(
        Mean     = ~mean(.x, na.rm = TRUE),
        SD       = ~sd(.x, na.rm = TRUE),
        # THE DENOMINATOR COUNTS NON-MISSING VALUES, NOT ROWS. Every other
        # statistic here drops NA via na.rm, so an sd computed over k values
        # divided by sqrt(n) with n > k understates SEM by sqrt(n/k) - about
        # 18% with one replicate missing out of three. It does not warn, it
        # does not error, and it makes error bars too small, which is the
        # direction that changes conclusions. collapse_to_replicate_summary()
        # in this same file already counted correctly; the two disagreed.
        SEM      = ~sd(.x, na.rm = TRUE) / sqrt(sum(!is.na(.x))),
        Median   = ~median(.x, na.rm = TRUE),
        IQR      = ~IQR(.x, na.rm = TRUE),
        Skewness = ~sample_skewness(.x, na.rm = TRUE)
      )),
      n = sum(!is.na(Mean)),
      .groups = "drop"
    ) |>
    rename_with(~sub("^Mean_", "", .x), all_of(stat_cols)) |>
    relocate(n, .after = SEM) |>
    arrange(Group, Condition)
}

# PREPROCESSING STEP: collapse per-cell "Replicate Data" into the per-replicate
# summary the rest of the pipeline expects. For each Replicate x Group x
# Condition it reduces the individual VALUE_COL values to a single Mean (plus
# per-replicate SD/SEM/n for the preview). The output column is named "Mean"
# so every downstream consumer (compute_replicate_summary, stats, plot) is
# unchanged.
#
# Two-stage aggregation: cells -> per-replicate Mean here, then per-replicate
# Mean -> pooled-replicates stats in compute_replicate_summary(). This is what
# keeps the replicate (not the cell) as the statistical unit.
collapse_to_replicate_summary <- function(cells) {
  out <- cells |>
    group_by(Replicate, Group, Condition) |>
    summarise(
      Mean = mean(.data[[VALUE_COL]], na.rm = TRUE),
      SD   = sd(.data[[VALUE_COL]], na.rm = TRUE),
      n    = sum(!is.na(.data[[VALUE_COL]])),
      .groups = "drop"
    ) |>
    mutate(SEM = if_else(n > 0, SD / sqrt(n), NA_real_)) |>
    relocate(SEM, .after = SD)

  # Carry the per-replicate experiment date through as metadata if present.
  if ("Experiment_Date" %in% names(cells)) {
    dates <- cells |>
      group_by(Replicate) |>
      summarise(Experiment_Date = dplyr::first(Experiment_Date), .groups = "drop")
    out <- left_join(out, dates, by = "Replicate")
  }

  out |> arrange(Replicate, Group, Condition)
}

# One replicate's display names for `x`, its raw Group or Condition values,
# looked up from the RAW value in one pass. `map` is a rename store keyed
# "rep___rawname"; an absent or empty entry keeps the raw name. Returns `x`
# itself when nothing is renamed, so an unrenamed column keeps its type.
#
# ONE LOOKUP, NEVER ONE RENAME AFTER ANOTHER. A loop that renames
# the column in place, raw name by raw name, so a later rename also catches the
# rows an earlier one has just produced. Measured: swapping Ctrl and
# Drug in one replicate - the correction per-replicate renames exist for, a
# folder labelled the wrong way round - turned BOTH into Ctrl, cells and all,
# and A->B with B->C turned both into C. No error, and every status line green.
rename_levels <- function(x, map, r) {
  raws <- unique(x)
  new  <- vapply(raws, function(raw) {
    v <- map[[paste0(r, "___", raw)]]
    if (is.null(v) || !nzchar(v)) as.character(raw) else as.character(v)
  }, character(1), USE.NAMES = FALSE)
  if (identical(new, as.character(raws))) return(x)
  new[match(x, raws)]
}

# Apply per-replicate include filters and renames to a Group/Condition-keyed
# data frame, one replicate at a time (keys are "rep___rawname"). The include
# filters and the lookups read RAW names, so it must run on data that still
# carries them: fence_result() applies it to the per-cell data, before the
# replicate means are taken.
#
# THE MEANS ARE TAKEN AFTER THIS, NOT BEFORE, and that is what makes a merge
# count once. Renaming two conditions of one replicate to the same name says
# they are one condition: their cells pool into one replicate mean, as a merge
# does in Measurement processing. Applied to means already taken per raw
# folder, the merge left two rows for one replicate - measured: n 4
# from 3 replicates, SEM over 4, and a paired test that paired replicate 1
# twice - with no warning anywhere.
pool_replicates <- function(rd, cm, gm, im, gim) {
  reps <- unique(rd$Replicate)
  dfs <- lapply(reps, function(r) {
    rep_df     <- rd[rd$Replicate == r, , drop = FALSE]
    rep_conds  <- unique(rep_df$Condition)
    rep_groups <- unique(rep_df$Group)

    # Exclude conditions unchecked for this replicate (default = included)
    for (raw in rep_conds) {
      key <- paste0(r, "___", raw)
      if (!is.null(im[[key]]) && !isTRUE(im[[key]])) {
        rep_df <- rep_df[rep_df$Condition != raw, , drop = FALSE]
      }
    }
    # Exclude groups unchecked for this replicate (default = included)
    for (raw in rep_groups) {
      key <- paste0(r, "___", raw)
      if (!is.null(gim[[key]]) && !isTRUE(gim[[key]])) {
        rep_df <- rep_df[rep_df$Group != raw, , drop = FALSE]
      }
    }
    # Apply the renames, each dimension in one lookup from its raw names.
    rep_df$Condition <- rename_levels(rep_df$Condition, cm, r)
    rep_df$Group     <- rename_levels(rep_df$Group,     gm, r)
    rep_df
  })
  bind_rows(dfs)
}

# --- The outlier test ---------------------------------------------------------
#
# THE SAME FENCE AS MEASUREMENT PROCESSING, ON THE SAME UNIT: the cells of one
# condition in one replicate, before that replicate's mean is taken. It is
# there for an operator who exported without one and would otherwise have to
# go back and redo every replicate. It is never a fence over replicate means -
# with 3 to 5 of them an IQR has nothing to work with, and dropping a whole
# replicate is a far larger claim than dropping one cell.
#
# A REPLICATE IS NEVER FENCED TWICE. Each file records the test it went
# through (OUTLIER_TEST_COL, read by parse_outlier_test() in the shared block),
# and what this app may do follows from the whole set of records:
#
#   upstream records                          mode       here         Download
#   none fenced (no column counts as none)    free       any fence    yes
#   all fenced, all by the same test          refused    none         yes
#   some fenced, all post-math, one fence     complete   that fence,  once a run
#                                                        on the rest  applies it
#   anything else: a raw-data fence in a      blocked    none         no
#   partial set, two different tests, or a
#   record that cannot be read
#
# ONLY A POST-MATH FENCE CAN BE COMPLETED HERE. The values arrive with the math
# already applied, so a fence here classifies post-math values; a replicate
# fenced on raw data upstream was filtered by a test this app cannot repeat.
# "Blocked" sends the operator back to Measurement processing, and Download
# stays off, because the set as loaded mixes replicates filtered by different
# rules and nothing in the figure would say so.

# Classifies the loaded set. `reps` is a list of list(rep, marker), one per
# replicate with data, `marker` from parse_outlier_test(). Returns
# list(mode, lock, targets, reps): `lock` is the one fence "complete" allows,
# and `targets` the replicates a fence here may touch.
classify_outlier_set <- function(reps) {
  if (length(reps) == 0) {
    return(list(mode = "empty", lock = NA_character_, targets = integer(0),
                reps = reps))
  }
  nums   <- vapply(reps, function(r) as.integer(r$rep), integer(1))
  states <- vapply(reps, function(r) r$marker$state, character(1))
  fenced <- states != "none"
  values <- vapply(reps[fenced], function(r) r$marker$value, character(1))
  datas  <- vapply(reps[fenced], function(r) r$marker$data, character(1))
  out <- function(mode, lock = NA_character_, targets = integer(0)) {
    list(mode = mode, lock = lock, targets = targets, reps = reps)
  }

  if (!any(fenced)) return(out("free", targets = nums))

  one_test <- !any(states == "unreadable") && length(unique(values)) == 1L
  if (all(fenced)) return(out(if (one_test) "refused" else "blocked"))

  if (one_test && all(datas == "post_math")) {
    return(out("complete", lock = reps[fenced][[1]]$marker$fence,
               targets = nums[!fenced]))
  }
  out("blocked")
}

# Fences the cells of the `targets` replicates with `fence`, each Replicate x
# Group x Condition on its own, and leaves every other replicate untouched.
# Returns list(filtered, outliers, n_removed), as compute_outlier_filter()
# does. Row order is kept: replicates in the order they arrive, and within a
# replicate the order compute_outlier_filter() keeps.
fence_replicates <- function(cells, fence, targets) {
  if (is.null(cells) || nrow(cells) == 0 || identical(fence, "disabled") ||
      length(targets) == 0) {
    return(list(filtered = cells, outliers = NULL, n_removed = 0L))
  }
  kept <- list()
  hits <- list()
  for (r in unique(cells$Replicate)) {
    d <- cells[cells$Replicate == r, , drop = FALSE]
    if (r %in% targets) {
      res <- compute_outlier_filter(d, VALUE_COL, fence,
                                    by = c("Replicate", "Group", "Condition"))
      d <- as.data.frame(res$filtered)
      if (!is.null(res$outliers)) hits[[length(hits) + 1L]] <- res$outliers
    }
    kept[[length(kept) + 1L]] <- d
  }
  outliers <- if (length(hits) > 0) as.data.frame(bind_rows(hits)) else NULL
  list(filtered  = as.data.frame(bind_rows(kept)),
       outliers  = outliers,
       n_removed = if (is.null(outliers)) 0L else nrow(outliers))
}

# "replicate 2" or "replicates 2, 3", for the outlier test's notes.
replicate_list_text <- function(nums) {
  paste0("replicate", if (length(nums) != 1) "s" else "", " ",
         paste(nums, collapse = ", "))
}

# Each replicate's record as the notes print it: the marker, "none (no
# record)" for a file written before the column existed, or the unreadable
# value quoted.
upstream_record_text <- function(r) {
  m <- r$marker
  txt <- switch(m$state,
    none       = if (isTRUE(m$recorded)) "none" else "none (no record)",
    fenced     = m$value,
    unreadable = paste0("unreadable (\"", m$value, "\")"))
  paste0("replicate ", r$rep, ": ", txt)
}

# The fences, labelled as Measurement processing labels them.
OUTLIER_FENCE_CHOICES <- c("Disabled"                     = "disabled",
                           "Inner fence (1.5 \u00d7 IQR)" = "inner",
                           "Outer fence (3.0 \u00d7 IQR)" = "outer")

# The line under the outlier test's control, saying what the set allows and
# why. NULL when there is nothing to say.
#
# THE REFUSALS NAME WHAT THE FILES SAY, not just that something is wrong: which
# replicates were fenced, by what, and in the blocked case every replicate's
# record, because that list is the operator's to-do in Measurement processing.
outlier_set_note <- function(set) {
  note <- function(color, ...) {
    tags$p(style = paste0("color: ", color, "; font-size: 0.85em; ",
                          "margin-bottom: 8px; max-width: 760px;"), ...)
  }
  fenced   <- Filter(function(r) r$marker$state != "none", set$reps)
  fenced_n <- vapply(fenced, function(r) as.integer(r$rep), integer(1))
  upstream <- if (length(fenced) > 0) fenced[[1]]$marker$value else ""

  switch(set$mode,
    # Nothing to say while every fence is allowed.
    free = NULL,
    complete = note("#8a6d3b",
      paste0(sub("^r", "R", replicate_list_text(fenced_n)),
             if (length(fenced_n) == 1) " was" else " were",
             " given an outlier test in Measurement processing (", upstream,
             "). Choose the same test here for ", replicate_list_text(set$targets),
             ", then run the analysis to download")),
    refused = note("#666",
      paste0("Every replicate already had an outlier test in Measurement ",
             "processing (", upstream, "), so none can be run here")),
    blocked = note(STATUS_BAD,
      tags$strong(paste0("The replicates had different outlier tests in ",
                         "Measurement processing, so they cannot be compared. ")),
      paste0(sub("^r", "R", paste(vapply(set$reps, upstream_record_text,
                                          character(1)), collapse = "; ")),
             ". Export each replicate from Measurement processing with the ",
             "same outlier test and upload them again to download")),
    NULL)
}

# =============================================================================
# UI
# =============================================================================
# Shorthand for the default values the static controls below initialise from.
# The plot and statistics panels are built here rather than in a renderUI, so
# PLOT_DEFAULTS has to be reachable at UI-construction time.
pd <- PLOT_DEFAULTS

# Shared styling for the plot settings column (see SECTION 5: PLOT in the UI),
# Measurement processing's, with one addition for layers whose fields take two
# lines.
#
# The Color and display section is a stack of cards (.viz-card in the
# stylesheet): the whole figure, then one per layer, the layer's checkbox in the
# card's header and its fields in the body. One row per layer, led by a
# fixed-width label, does not fit:
# the column is too narrow for a label and six fields side by side, so the label
# went into the header, and the two layers with the most fields put their
# encoding ticks on a line above their sizes.
#
# A FIXED HEIGHT FOR A LAYER'S FIELDS, WHETHER OR NOT THEY ARE SHOWING.
#
# A layer's fields appear when its checkbox is ticked. Without a reserved height
# that grows the card and pushes every layer below it down the column - so the
# tick you were aiming at moves because of the one you just clicked. Reserving
# the height costs a little vertical space and removes the movement entirely.
#
# MEASURED IN THE BROWSER, NOT DERIVED. Re-measure if a control is ever added
# to a layer: untick it and check that the cards below move by zero. One line
# of fields is a compact input's label-above-control stack, 54.7px, in a body
# with 6px of padding top and bottom that min-height counts, since Bootstrap
# sets box-sizing: border-box on everything: 67px, as in Measurement
# processing. Two lines are the ticks' line (30px), the 4px gap and a line of
# fields: 30 + 4 + 54.7 + 12 = 100.7, measured, so 101px.
#
# The body centres what it holds, so a layer that is off shows its Not drawn
# note in the middle of the space its fields keep.
VIZ_LAYER_BODY   <- "min-height: 67px; display: flex; align-items: center;"
VIZ_LAYER_BODY_2 <- "min-height: 101px; display: flex; align-items: center;"
VIZ_LABEL <- "font-size: 0.9em; color: #333; font-weight: 500;"
# NOWRAP IS LOAD-BEARING, NOT A PREFERENCE. A fields line that wraps grows past
# its reserved height, which is exactly what the fixed height exists to prevent:
# the palettes stop forming a column and the ticks no longer sit level with the
# inputs. If a line does not fit, give the card a second line (VIZ_LINES)
# rather than letting it wrap.
VIZ_FIELDS <- paste0("display: flex; align-items: flex-end; gap: 14px; ",
                     "flex-wrap: nowrap;")
# The lines of a card whose fields take more than one, stacked.
VIZ_LINES <- "display: flex; flex-direction: column; gap: 4px;"
# A checkbox sitting in a row of labelled inputs has no label above it, so it
# needs lifting to sit on the same baseline as the input boxes rather than their
# labels. flex-shrink: 0 and nowrap so a two-word label keeps its own line
# rather than being squeezed and broken across two, which would grow the row
# past its reserved height just as a wrapping row does.
VIZ_INLINE_TICK <- paste0("padding-bottom: 6px; flex: 0 0 auto; ",
                          "white-space: nowrap;")
# The encoding ticks ("Color by ...", "Points as shapes") lead every fields
# line, so they get a FIXED width and form a column down the section. Without
# it each layer would start its fields at a different x, which is what made
# them read as scattered when they trailed the numeric inputs instead.
VIZ_ENC_TICK <- paste0("padding-bottom: 6px; flex: 0 0 140px; ",
                       "white-space: nowrap;")
# A row of the other sections: labelled inputs side by side, bottom-aligned so
# the input boxes line up whatever their label heights. Nowrap, and the column
# is wide enough for the widest row; a row that wrapped would put its second
# half under a label it does not belong to.
PANEL_ROW <- paste0("display: flex; align-items: flex-end; gap: 14px; ",
                    "flex-wrap: nowrap; margin-bottom: 6px;")
# A checkbox leading a row of labelled inputs (Legend, N count, Axis lines).
# Fixed width so the inputs after it start at one x down the section.
PANEL_ROW_TICK <- paste0("padding-bottom: 6px; flex: 0 0 95px; ",
                         "white-space: nowrap;")
# THE Y AXIS SECTION'S LEAD COLUMN. Each of its rows starts with what it
# switches or names - a Show tick, or the Limits and Truncate captions, which
# say what their Min and Max, From and To are parts of - at one width, so the
# fields after it line up down the section. The ticks come first, before the
# options they govern. 145px holds the longest, "Show
# units in title".
Y_LEAD_TICK  <- paste0("padding-bottom: 6px; flex: 0 0 145px; ",
                       "white-space: nowrap;")
Y_LEAD_LABEL <- paste0("flex: 0 0 145px; padding-bottom: 7px; font-size: 0.85em; ",
                       "color: #555; white-space: nowrap;")
# The per-layer palette dropdown's slot. Fixed width so the violin's and the
# Mean ± SEM palettes read as one column.
#
# THE DROPDOWN IS NOT HIDDEN BEHIND ITS LAYER'S COLOR TICK, AND THAT IS A BUG
# FIX RATHER THAN A PREFERENCE. Wrapped in a conditionalPanel it initialises
# inside a display:none container, and selectize sizes itself at that moment:
# revealed later it measured 96px against the 55px of one that had been visible
# all along (Measurement processing), breaking the reserved height. The cost is
# a control that does nothing while its layer is neutral, and it lets the
# operator pick a palette before ticking the box rather than after.
VIZ_PAL_SLOT <- "flex: 0 0 125px;"

# --- Plot size preset -------------------------------------------------------
#
# The dropdown in the strip NAMES THE PRESET THE FIELDS MATCH; it is not a
# setting. PRESET_FIELD_KEYS, PRESET_CHOICES and matching_preset() are in the
# shared block, since Measurement processing's dropdown is the same one.
#
# THIS APP'S PRESETS ALSO SET THE BRACKET LABELS, larger than the axis text on
# purpose (see FIGURE_PRESETS), so the bracket size is one of the fields the
# dropdown compares: edited away from its preset, it turns the box to Custom.
#
# A DROPDOWN, NOT THREE BUTTONS, for the General presets only. A plain
# dropdown would keep naming a preset after a field it set
# was edited; this one cannot, because its value is computed from the fields
# every time one changes.
PRESET_FIELDS <- c(PRESET_FIELD_KEYS, bracket = "bracket_text_sz")
PRESET_DEFAULT_FIELDS <- list(width = PLOT_DEFAULTS$export_width,
                              height = PLOT_DEFAULTS$export_height,
                              title = PLOT_DEFAULTS$title_size,
                              y_title = PLOT_DEFAULTS$y_title_size,
                              y_axis = PLOT_DEFAULTS$y_axis_size,
                              x = PLOT_DEFAULTS$x_size,
                              group = PLOT_DEFAULTS$group_size,
                              n = PLOT_DEFAULTS$n_size,
                              bracket = PLOT_DEFAULTS$bracket_text_sz)

# Choices for the per-layer palette selectors. "match" follows the figure-wide
# Group palette, so a layer left alone renders exactly as it did before these
# controls existed.
#
# LABELS ARE SHORT ON PURPOSE. A selected value too long for its slot wraps to
# two lines, which grows the row past the fixed height the strip depends on -
# measured in the Measurement processing app, where a 19-character label took a row
# from 58px to 99px while its neighbours stayed put.
LAYER_PALETTES <- c("Match group" = "match",
                    "Classic"   = "classic",
                    "Grayscale" = "grayscale",
                    "Pastel"    = "pastel",
                    "Bold"      = "bold",
                    "Dark"      = "dark",
                    "Paired"    = "paired",
                    "Viridis"   = "viridis",
                    "Accent"    = "accent",
                    "Blues"     = "blues")

# --- Title ---
ui <- page_fluid(theme = bs_theme(version = 5, bootswatch = "flatly"),
                 div(style = "display: flex; align-items: center; gap: 15px;",
                     tags$h2("FluoroMAP: Multi-replicate analysis", style = "margin: 0;"),
                     tags$img(
                       src = paste0("data:image/png;base64,", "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"),
                       height = "77px",
                       alt = "FluoroMAP Logo",
                       style = "padding-top: 4px;"
                     )
                 ),
                 
  # --- Info ---
  #
  # The About this app card, built by app_intro() in the shared block, as
  # Measurement processing's is.
  app_intro(
    lines = c(
      "Upload the Replicate Data CSV from each replicate's Measurement processing download",
      "Put the replicate files in one folder first, so you can upload them all at once",
      "Rename, group, reorder or leave out conditions, and choose a statistical test, or leave it at No test. Then press Run Analysis to run the test and make the plot",
      "If a replicate was exported without an outlier test, you can run one here. No replicate is tested twice",
      "Each download includes a Settings file. Upload it to restore the analysis",
      "It also includes a Source data folder. Upload its files together, then the Settings file, to repeat the analysis"
    ),
    links = c(
      "FluoroMAP: Measurement processing" = "/measurement-processing/",
      "FluoroMAP Hub" = "https://jirvin-phd.github.io/FluoroMAP-Hub/"
    )
  ),

  # Every select opens away from the bottom bar when it would otherwise open
  # under it, the statistics sentence's included; see dropdown_side() in the
  # shared block.
  dropdown_side(),
  # A red bar when Fiji, which serves this app, has been closed; see
  # fiji_watch() in the shared block.
  fiji_watch(),

    hr(),

  # --- CSS (consolidated) ---
  tags$style(HTML("
    body { padding-bottom: 110px; }
    #bottom-bar .form-group,
    #bottom-bar .mb-3 { margin-bottom: 0; }
    #bottom-bar .progress { display: none; }
    #bottom-bar .selectize-dropdown {
      top: auto !important;
      bottom: 100%;
    }
    .rep-upload-row { margin-bottom: 4px; }
    .split-row { display: flex; align-items: center; gap: 12px; }
    .split-row .shiny-input-container { margin-bottom: 4px; }
    .split-raw { width: 220px; overflow: hidden; text-overflow: ellipsis;
                 white-space: nowrap; }
    .split-head { font-weight: bold; font-size: 0.85em; color: #666;
                  margin-bottom: 4px; }
    .rep-upload-wrapper .progress { display: none; }
    .rep-upload-wrapper .shiny-input-container { margin-bottom: 0; }
    .section-header {
      display: block;
      font-weight: bold;
      margin-bottom: 8px;
    }
    .condition-row {
      display: flex;
      align-items: center;
      margin-bottom: 10px;
    }
    .condition-left {
      display: flex;
      align-items: center;
      min-width: 285px;
      margin-right: 20px;
    }
    .condition-label { min-width: 250px; }
    .condition-row .form-group { margin-bottom: 0; }
    .overall-section .control-label { display: none; }
    .overall-section .form-group { margin-bottom: 0; }
    .overall-section .shiny-options-group { padding-top: 0; }
    .overall-section .checkbox,
    .overall-section .form-check { margin-top: 2px; margin-bottom: 2px; }
    .overall-section { max-width: 280px; word-wrap: break-word; overflow-wrap: break-word; }
    .config-row { margin-bottom: 20px; }
    .plot-checks .shiny-input-container {
      width: auto !important;
      margin-bottom: 0 !important;
    }
    .plot-checks .checkbox,
    .plot-checks .form-check {
      margin-top: 0 !important;
      margin-bottom: 0 !important;
    }
    /* Compact inputs, SCOPED TO THE PLOT STRIP AND THE SETTINGS COLUMN, as in
       Measurement processing. Three things spend vertical height in a column
       of stacked controls: labels above every input, Bootstrap's default 38px
       control height, and the per-input bottom margin. Tightening all three
       inside these two containers keeps the column short enough that the
       preview beside it stays in view, without hiding a single control.

       THE SCOPE IS THE POINT. The rest of the page, the Statistics sentences
       above all, keeps the standard sizing it was designed against.

       NO DOUBLE QUOTES ANYWHERE IN THIS STYLESHEET. It is one R string inside
       tags$style(HTML(...)), so a quoted phrase in a CSS comment closes that
       string and the file stops parsing. Use single quotes. */
    .viz-compact .control-label {
      font-size: 0.78em;
      font-weight: 500;
      margin-bottom: 1px;
      color: #555;
    }
    .viz-compact .form-group,
    .viz-compact .shiny-input-container { margin-bottom: 3px; }
    .viz-compact .form-control,
    .viz-compact .selectize-input {
      height: 30px;
      min-height: 30px;
      padding: 3px 8px;
      font-size: 0.85em;
      line-height: 1.4;
    }
    /* selectize renders its own inner wrapper; without this the dropdown keeps
       the default height and the columns stop lining up. */
    .viz-compact .selectize-input > input,
    .viz-compact .selectize-input > .item { line-height: 22px; }
    .viz-compact .selectize-dropdown { font-size: 0.85em; }
    /* A SELECTED VALUE THAT WRAPS GROWS ITS LINE, which is the one thing a
       layer's reserved height exists to prevent, and a value longer than its
       box prints over the caret and past the border. Clip the box as well as
       the item, with an ellipsis so a clipped name still reads as clipped,
       and keep room for the caret. */
    .viz-compact .selectize-input,
    .viz-compact .selectize-input > .item,
    .viz-compact .selectize-input .item {
      white-space: nowrap;
      overflow: hidden;
      text-overflow: ellipsis;
      max-width: 100%;
    }
    .viz-compact .selectize-input { padding-right: 26px; }
    /* OFF THE BASELINE. .selectize-input is inline-block, so it sits on its
       parent's text baseline and the line box reserves 6px for descenders
       under it: in Measurement processing a select's stack measured 61px
       against a numeric input's 55px, and in a bottom-aligned row its box sat
       6px above theirs. */
    .viz-compact .selectize-input { vertical-align: top; }
    /* The open dropdown is free to wrap: that is where the full name has to
       be readable, and it is not constrained by the row rhythm. */
    .viz-compact .selectize-dropdown .option { white-space: normal; }
    .viz-compact .checkbox label,
    .viz-compact .form-check-label { font-size: 0.9em; }
    /* THE PLOT SETTINGS COLUMN, beside the preview. A FIXED WIDTH, as in
       Measurement processing: the column would otherwise shrink-wrap
       whichever sections are open and change width as one opens, moving the
       whole column under the cursor. */
    .plot-panel {
      flex: 0 0 600px;
      width: 600px;
      padding: 8px 10px 10px 10px;
      background: #f5f7f8;
      border: 1px solid #e3e7ea;
      border-radius: 5px;
    }
    /* The strip above the plot. Its width is 100% of a max-content block
       whose widest child is the plot row, so it ends flush with the
       settings column at every window size. */
    .plot-strip {
      margin-bottom: 10px;
      padding: 8px 14px;
      background: #f5f7f8;
      border: 1px solid #e3e7ea;
      border-radius: 5px;
    }
    .plot-strip .shiny-input-container { margin-bottom: 0; }
    /* selectizeInput, unlike selectInput, puts form-control on the select,
       and selectize copies it to its wrapper and its open list (Shiny rulebook).
       The size preset is the one here. The compact field rules then padded
       its box 8px in and 3px down and shrank its text a second time, and held
       its open list to 30px with the options drawn below it on nothing, which
       read as a transparent list. The box inside draws the field. */
    .viz-compact .selectize-control.form-control {
      padding: 0;
      height: auto;
      font-size: inherit;
      line-height: inherit;
    }
    .viz-compact .selectize-dropdown.form-control {
      height: auto;
      min-height: 0;
      padding: 0;
      line-height: inherit;
    }
    /* The text typed into a select - and its placeholder, the size preset's
       grey Custom - at the size of a selected value, not 16px. */
    .viz-compact .selectize-input > input { font-size: inherit; }
    /* The size presets are some thirty-four options under fourteen journal
       headings; at selectize's default 200px the open list showed six. */
    .plot-strip #plot_size_preset + .selectize-control .selectize-dropdown-content {
      max-height: 420px;
    }
    /* COLOR AND DISPLAY, AS CARDS: one for the whole figure, one per
       layer. The header names the part - for a layer it is the layer's
       checkbox - and the body holds its fields. */
    .viz-card {
      background: #fff;
      border: 1px solid #dde3e8;
      border-radius: 5px;
      margin-bottom: 8px;
    }
    .viz-card-head {
      display: flex;
      align-items: center;
      min-height: 30px;
      padding: 2px 10px;
      background: #eef2f5;
      border-bottom: 1px solid #dde3e8;
      border-radius: 5px 5px 0 0;
      white-space: nowrap;
    }
    .viz-card-head:last-child {
      border-bottom: none;
      border-radius: 5px;
    }
    .viz-card-head label,
    .viz-card-title {
      font-weight: 600;
      color: #2c3e50;
    }
    .viz-card-title { font-size: 0.9em; }
    .viz-card-body { padding: 6px 10px; }
    .viz-card-off {
      font-size: 0.85em;
      font-style: italic;
      color: #999;
    }
    .plot-panel-head {
      display: flex;
      align-items: center;
      justify-content: space-between;
      margin-bottom: 8px;
    }
    .plot-panel-head .form-group,
    .plot-panel-head .shiny-input-container { margin-bottom: 0; }
    /* rem, NOT em: bslib wraps each header button in an h2, so an em
       size is a fraction of the heading's and drew a 61px header. */
    .plot-panel .accordion-button {
      padding: 8px 12px;
      font-size: 0.95rem;
      font-weight: 600;
      color: #333;
    }
    .plot-panel .accordion-button:not(.collapsed) {
      background: #eef2f4;
      box-shadow: none;
    }
    .plot-panel .accordion-body { padding: 10px 12px 6px 12px; }
    /* A read-only select shows no text cursor; see the script below. */
    .selectize-input > input[readonly] { caret-color: transparent; }
    .stat-sentence {
      display: flex;
      align-items: center;
      gap: 8px;
      margin-bottom: 8px;
      flex-wrap: wrap;
    }
    .stat-sentence .form-group,
    .stat-sentence .mb-3 { margin-bottom: 0; }
    .stat-label {
      font-weight: bold;
      white-space: nowrap;
    }
  ")),

  # --- JS: every dropdown is chosen from, never typed into ------------------
  #
  # SELECTIZE LETS AN OPERATOR TYPE INTO A SELECT TO FILTER IT, and nothing in
  # this app needs that: every select is a short list, and none makes a value
  # from what is typed. Selects are for choosing only, as in
  # Measurement processing.
  #
  # THE TEXT BOX IS MADE READ-ONLY AS IT TAKES FOCUS, one listener on the
  # document rather than a setting per select, because Shiny rebuilds a
  # select's selectize whenever an update changes its choices, and a rebuilt
  # one would come back typeable. A read-only box still takes the arrow keys,
  # Enter and Escape, so the list is still worked from the keyboard; letters do
  # nothing. The Statistics sentences' own focusin listener, below, only
  # chooses which way a list opens, so the two do not meet.
  tags$script(HTML("
    document.addEventListener('focusin', function (e) {
      var t = e.target;
      if (t && t.tagName === 'INPUT' && t.closest &&
          t.closest('.selectize-input')) {
        t.readOnly = true;
      }
    }, true);
  ")),

  # THERE IS NO MATH-OPERATION JS HERE, AND THERE SHOULD NOT BE. A handler
  # binding 'select[id^=op_type_]' would have nothing to bind: this
  # app has no math UI and never creates those elements.
  # Math is deliberately absent - see KEY DESIGN DECISIONS at the top of this
  # file. Dead JS that references an absent feature reads
  # to the next person as an unfinished port.

  # --- JS: the per-row remove and split buttons ---
  #
  # DELEGATED, because no row exists at page load. A handler bound directly to
  # the buttons at startup would catch none of them; every row is added by
  # insertUI, and a dead button looks exactly like a working one.
  #
  # The setFileLabel handler that stood here wrote a batch-loaded file's name
  # into its row's empty file field. The rows have no file field now; they
  # print the name themselves.
  tags$script(HTML("
    $(document).on('click', '#rep_container .rep-remove', function () {
      Shiny.setInputValue('rm_rep_click',
                          $(this).attr('data-slot'),
                          {priority: 'event'});
    });
    $(document).on('click', '#rep_container .rep-split', function () {
      Shiny.setInputValue('split_rep_click',
                          $(this).attr('data-slot'),
                          {priority: 'event'});
    });
  ")),

  # --- JS: grey the pairing control out for every-to-every ---
  #
  # The handler that enabled and disabled a Run statistics button stood here.
  # It went with the button: statistics run with Run Analysis, and settings that
  # cannot run are skipped with a note instead of blocking a button.
  tags$script(HTML("
    Shiny.addCustomMessageHandler('toggleStatsPaired', function(data) {
      var sel = document.getElementById('stat_paired');
      if (sel) {
        sel.disabled = !data.enabled;
        sel.style.opacity = data.enabled ? '1' : '0.5';
      }
    });
  ")),

  # ===========================================================================
  # DIAGNOSTICS PANEL
  # ===========================================================================
  # Painted by JavaScript on its own timer, NOT by R. An R-rendered panel
  # freezes exactly when the interesting thing happens and cannot report the
  # condition it exists to measure.
  #
  # It answers three questions that are otherwise invisible:
  #
  #   Is R answering?   heartbeat + "R silent for". webR runs R on a single
  #                     thread, and Shiny's upload is a handshake - the browser
  #                     asks R for a slot and only POSTs once R replies. A busy
  #                     R leaves the progress bar at exactly zero, which reads
  #                     as a failed transfer when in fact nothing was ever sent.
  #   Did the POST start?  every upload XHR, with its status. No entry at all
  #                     means the handshake never completed.
  #   Did JS break?     window.onerror + unhandledrejection. A throw during page
  #                     init can leave Shiny's input bindings half-attached: the
  #                     filename appears (the browser fills that in) while no
  #                     upload is ever requested. Nothing reaches R, so nothing
  #                     can be logged there.
  #
  # THIS APP HAS A LONGER BLOCKING OPERATION THAN ITS SIBLING. An exact
  # permutation test enumerates up to 10,000 combinations in R, single-threaded,
  # with the socket unanswered throughout. Without a heartbeat that is
  # indistinguishable from a crash.
  #
  # Kept in the shipped app rather than a debug copy: a test copy that merely
  # RESEMBLES the app can only report on the copy.
  # ===========================================================================
  tags$script(HTML("
    (function () {
      var loadT = Date.now(), lastPong = null, bootMs = null, pongs = 0;
      var xhrLog = [], jsErr = [];

      window.addEventListener('error', function (e) {
        jsErr.push((e.message || 'error') + ' @ ' +
                   (e.filename || '?').split('/').pop() + ':' + (e.lineno || '?'));
      });
      window.addEventListener('unhandledrejection', function (e) {
        jsErr.push('unhandled promise: ' + (e.reason && e.reason.message ? e.reason.message : e.reason));
      });

      var oOpen = XMLHttpRequest.prototype.open, oSend = XMLHttpRequest.prototype.send;
      XMLHttpRequest.prototype.open = function (m, u) {
        this.__u = String(u || ''); return oOpen.apply(this, arguments);
      };
      XMLHttpRequest.prototype.send = function () {
        var self = this;
        if (self.__u.indexOf('upload') !== -1) {
          var rec = { t: Date.now() - loadT, status: null, err: null };
          xhrLog.push(rec);
          self.addEventListener('load',  function () { rec.status = self.status; });
          self.addEventListener('error', function () { rec.err = 'network error'; });
        }
        return oSend.apply(this, arguments);
      };

      $(document).on('shiny:connected', function () {
        Shiny.addCustomMessageHandler('diag_pong', function (n) {
          if (bootMs === null) bootMs = Date.now() - loadT;
          lastPong = Date.now(); pongs = n;
        });
        var i = 0;
        setInterval(function () { Shiny.setInputValue('diag_hb', ++i, {priority: 'event'}); }, 1000);
        Shiny.setInputValue('diag_hb', ++i, {priority: 'event'});
      });

      setInterval(function () {
        var el = document.getElementById('diagbody');
        if (!el) return;
        var silent = lastPong === null ? null : Date.now() - lastPong;
        var L = [];
        L.push('page open    ' + ((Date.now() - loadT) / 1000).toFixed(0) + ' s');
        L.push('R first answer ' + (bootMs === null ? 'NEVER' : (bootMs / 1000).toFixed(1) + ' s'));
        L.push('R silent for ' + (silent === null ? '(never answered)' :
               (silent / 1000).toFixed(1) + ' s' + (silent > 3000 ? '  << BLOCKED' : '')));
        L.push('heartbeats   ' + pongs);
        L.push('upload XHRs  ' + (xhrLog.length === 0 ? '0  << none started' : xhrLog.length));
        xhrLog.forEach(function (r, i) {
          L.push('  #' + (i + 1) + ' +' + (r.t / 1000).toFixed(1) + 's ' +
                 (r.err ? r.err : (r.status === null ? 'pending' : 'HTTP ' + r.status)));
        });
        L.push('JS errors    ' + jsErr.length);
        jsErr.slice(0, 4).forEach(function (m) { L.push('  ' + m.slice(0, 70)); });
        el.textContent = L.join('\\n');
      }, 500);

      window.diagToggle = function () {
        var b = document.getElementById('diagbody');
        b.style.display = (b.style.display === 'none') ? 'block' : 'none';
      };
    })();
  ")),
  tags$style(HTML("
      #diagpanel { position: fixed; top: 8px; right: 8px; z-index: 2000;
                   background: rgba(255,251,230,0.97); border: 1px solid #e0c000;
                   border-radius: 4px; padding: 6px 8px; font-size: 11px;
                   font-family: ui-monospace, Consolas, monospace; max-width: 330px; }
      #diagpanel button { font-size: 10px; padding: 0 5px; margin-bottom: 3px; }
      #diagbody { white-space: pre; margin: 0; }
  ")),
  # Collapsed by default: it is an instrument, not part of the analysis.
  tags$div(id = "diagpanel",
           tags$button("diagnostics", onclick = "diagToggle(); return false;",
                       class = "btn btn-light btn-sm"),
           tags$pre(id = "diagbody", style = "display: none;",
                    "starting...")),

  # ===========================================================================
  # BUSY OVERLAY — reading CSVs, running the analysis, running statistics
  # ===========================================================================
  # Blocks interaction the way the settings-restore overlay does, for the three
  # operations here that take real time.
  #
  # DRIVEN ENTIRELY BY JAVASCRIPT, off Shiny's shiny:busy and shiny:idle events.
  # It cannot be an R output: R is single threaded under webR, so an R-rendered
  # overlay would appear only once the work it is meant to cover had already
  # finished. Same reason the diagnostics panel is painted by JS.
  #
  # Under webR the first plot render has been measured at over two minutes with
  # no visual feedback at all - long enough that the honest reading of the
  # screen was "it has hung".
  # ===========================================================================
  tags$style(HTML("
    #busy-overlay {
      position: fixed;
      top: 0; left: 0; right: 0; bottom: 0;
      z-index: 1049;
      background: rgba(255, 255, 255, 0.85);
      display: none;
      align-items: center;
      justify-content: center;
      pointer-events: all;
    }
    #busy-overlay .restore-message { text-align: center;
      padding: 40px 60px; background: #fff; border-radius: 8px;
      box-shadow: 0 4px 24px rgba(0,0,0,0.15); }
    #busy-overlay .spinner { display: inline-block;
      width: 28px; height: 28px; border: 3px solid #ddd;
      border-top-color: #2c3e50; border-radius: 50%;
      animation: restore-spin 0.8s linear infinite;
      margin-bottom: 12px; }
    #busy-stuck { display: none; margin-top: 14px;
      font-size: 0.85em; color: #8a6d3b; }
    #busy-stuck a { cursor: pointer; text-decoration: underline; }
  ")),
  div(id = "busy-overlay",
      div(class = "restore-message",
          div(class = "spinner"),
          tags$br(),
          tags$strong(id = "busy-message", "Working..."),
          div(id = "busy-stuck",
              "Still working. ",
              tags$a(onclick = "fmDismissBusy(); return false;",
                     "Hide this message"))
      )
  ),
  tags$script(HTML("
    (function () {
      var armed = false, sawBusy = false, idleT = null, stuckT = null, armT = null;

      function el(id) { return document.getElementById(id); }

      function show(msg) {
        // The settings-restore overlay owns the screen when it is up.
        //
        // Tested with getClientRects(), and BOTH simpler tests are wrong here.
        // conditionalPanel hides its contents rather than removing them, so
        // #restore-overlay is in the DOM from page load and a plain
        // getElementById check is true forever - that suppresses this overlay
        // entirely. Replacing it with offsetParent !== null breaks it the other
        // way: offsetParent is ALWAYS null for a position:fixed element, so the
        // check never fires and this overlay can paint on top of the restore
        // overlay.
        //
        // getClientRects() returns an empty list when the element or any
        // ancestor is display:none, and a rect otherwise, regardless of
        // positioning. It is the test that answers the question being asked.
        var r = el('restore-overlay');
        if (r && r.getClientRects().length > 0) return;
        var o = el('busy-overlay'); if (!o) return;
        el('busy-message').textContent = msg;
        el('busy-stuck').style.display = 'none';
        o.style.display = 'flex';
        armed = true; sawBusy = false;
        clearTimeout(stuckT); clearTimeout(armT);
        // If R died, nothing will ever come back. Offer a way out rather than
        // leaving the operator staring at a spinner that cannot end.
        stuckT = setTimeout(function () {
          var s = el('busy-stuck'); if (s) s.style.display = 'block';
        }, 45000);
        // If no work ever starts, the click did nothing - do not hold the page.
        armT = setTimeout(function () { if (!sawBusy) hide(); }, 8000);
      }

      function hide() {
        armed = false; sawBusy = false;
        clearTimeout(idleT); clearTimeout(stuckT); clearTimeout(armT);
        var o = el('busy-overlay'); if (o) o.style.display = 'none';
      }
      window.fmDismissBusy = hide;

      $(document).on('shiny:busy', function () {
        if (armed) sawBusy = true;
        clearTimeout(idleT);
      });

      // Shiny goes idle between flushes as well as at the end, so require that
      // work has actually STARTED, then that idle has held for a moment. Hiding
      // on the first idle closes the overlay in the gap between the click and
      // the flush it triggers.
      $(document).on('shiny:idle', function () {
        if (!armed || !sawBusy) return;
        clearTimeout(idleT);
        idleT = setTimeout(hide, 700);
      });

      $(document).on('change', '#rep_upload', function () {
        show('Reading CSVs...');
      });
      // Run Analysis also runs the statistics, which makes it the one that most
      // needs this: an exact permutation test enumerates up to 10,000
      // combinations in R with the socket unanswered throughout.
      $(document).on('click', '#run_analysis', function () { show('Running analysis...'); });
    })();
  ")),

  # =========================================================================
  # SECTION 1: DATA — upload, summary, include/exclude
  # =========================================================================
  h4("Data", style = "margin-bottom: 12px;"),

  # THE SUMMARY TABLE IS BELOW THE UPLOAD ROWS, NOT BESIDE THEM, AND THAT IS A
  # LEGIBILITY FIX RATHER THAN A PREFERENCE.
  #
  # A table in a second column forces the upload column to
  # a fixed 580px. A row spends 100px on its label, 300px on the file field and
  # 34px on the remove button (46px more on Split), so the
  # status line was left with about 120px -
  # and the status line is now the longest text on the page, because a mismatch
  # names every pair it is missing. Measured on a real 2-group x 5-condition
  # experiment: one status wrapped into a column roughly 40 lines tall, pushing
  # the second upload row most of a screen below the first.
  #
  # Stacked, the status has the full page width and the table below it is no
  # longer competing for the same horizontal space.
  div(
    # ONE UPLOAD CONTROL, FOR ONE CSV OR SEVERAL.
    # Every file it accepts becomes a new
    # replicate after the last one, so a set can be built one file at a time
    # or all at once, and nothing already loaded is touched. Above the rows, so
    # it never moves as they are added.
    div(class = "rep-upload-wrapper",
        style = "width: 300px; margin-bottom: 10px;",
        fileInput("rep_upload", NULL, multiple = TRUE,
                  accept = ".csv", buttonLabel = "Upload CSVs",
                  placeholder = "One or more Replicate Data files")),

    # The replicates, one row per loaded file, each added by insertUI. Empty
    # until the first upload.
    #
    # THERE IS NO GLOBAL REMOVE BUTTON. It could only ever delete the LAST slot,
    # so removing replicate 2 of 4 meant deleting 4, then 3, then re-uploading
    # two files - and the renames and include flags for both went with them,
    # because the removal purges the stores for the slot it drops. Each row
    # carries its own remove button instead.
    div(id = "rep_container", style = "margin-bottom: 10px;"),

    # Mismatch warning (rendered server-side)
    uiOutput("mismatch_warning"),

    # Replicate summary + overall include checkboxes, below the warning box.
    conditionalPanel(
      condition = "output.data_loaded",
      div(style = "margin-top: 6px;",
        h5("Replicate summary"),
        div(style = "display: flex; align-items: flex-start; gap: 30px;",
          uiOutput("replicate_summary_ui"),
          div(
            uiOutput("overall_include_groups_ui"),
            div(style = "margin-top: 12px;"),
            uiOutput("overall_include_ui")
          )
        )
      )
    )
  ),


  # =========================================================================
  # SECTION 2: REPLICATES — per-replicate view and editing
  # =========================================================================
  conditionalPanel(condition = "output.data_loaded", hr()),

  # The per-replicate configuration, the drag lists and the per-replicate
  # preview, in ONE ROW THAT NEVER WRAPS, AT FIXED WIDTHS: the configuration
  # column is 315px and each drag list a 230px slot, so the lists start 345px
  # in and the preview 841px in, whatever the window. A window narrower than
  # the row scrolls sideways, as the rest of the app does.
  #
  # 315px IS WHAT THE COLUMN HOLDS: the 300px replicate selector, and rename
  # rows of a 285px .condition-left, its 20px right margin and the 8px indent.
  # Every one is a fixed width, so no name widens it. 580px would leave
  # a gap of empty page before the lists.
  conditionalPanel(
    condition = "output.data_loaded",
    h4("Replicates", style = "margin-bottom: 12px;"),
    div(style = paste0("display: flex; flex-wrap: nowrap; ",
                       "align-items: flex-start; gap: 30px;"),
      div(style = "flex: 0 0 315px; width: 315px;",
        uiOutput("replicate_selector"),

        # Groups: replicate rename fields
        div(class = "config-row",
            style = "padding-left: 8px;",
            uiOutput("group_rename_ui")
        ),

        # Conditions: replicate rename fields
        div(style = "padding-left: 8px;",
            uiOutput("Condition_Inputs")
        )
      ),

      # THE RUNNING ORDER, BESIDE THE NAMES IT ORDERS. Under the plot's
      # settings column it would show only after a run; here it is
      # set from upload, as in Measurement processing, where the lists are in
      # Data organization. A drag order is live, not something Run Analysis
      # applies, and both the run and the figure read it from state.
      #
      # EACH LIST IN A SLOT OF FIXED WIDTH, so neither list's width, nor the
      # preview's place, depends on how long the names are; a long name wraps
      # inside its entry. 230px holds the longer title, "Drag to reorder
      # conditions:", on one line.
      #
      # THE SLOT IS A div OF ITS OWN, NOT A STYLE ON THE uiOutput. Shiny's
      # stylesheet makes an output that holds anything display: contents
      # (shiny-sass.css, div:where(.shiny-html-output):has(> *)), so a width
      # set on it is ignored: measured, the lists drew at their content widths,
      # 212px and 187px.
      div(style = "flex: 0 0 466px; display: flex; gap: 6px;",
        div(style = "flex: 0 0 230px; width: 230px;", uiOutput("condition_order")),
        div(style = "flex: 0 0 230px; width: 230px;", uiOutput("group_order"))
      ),

      div(style = "flex: none;",
        uiOutput("rep_preview_ui")
      )
    )
  ),
  conditionalPanel(condition = "output.data_loaded", hr()),

  # =========================================================================
  # SECTION 3: OUTLIER TEST - for replicates exported without one
  # =========================================================================
  # SHOWN FROM UPLOAD, WITH NO TOGGLE, like Statistics below. What this section
  # can offer depends on what the files say was done to them upstream, and when
  # it can offer nothing - the set was already fenced, or fenced in ways this
  # app cannot even out - the reason has to be on screen whether or not anyone
  # went looking for it. See classify_outlier_set().
  #
  # Like the statistics, the choice here applies at Run Analysis. The count
  # beside it describes the last run.
  conditionalPanel(condition = "output.data_loaded",
    h4("Outlier test", style = "margin-bottom: 12px;"),
    uiOutput("outlier_panel"),
    uiOutput("outlier_info")
  ),
  conditionalPanel(condition = "output.data_loaded", hr()),

  # =========================================================================
  # SECTION 4: STATISTICS - the test the next run applies
  # =========================================================================
  # ABOVE THE PLOT, AND SHOWN FROM UPLOAD. Choosing a test needs the design of
  # the experiment, not the figure: which levels are compared, whether the
  # replicates pair, and what correction the comparisons need are all known
  # before anything is drawn. The section used to appear only after Run
  # Analysis, below the plot, so the first figure could never carry the
  # statistics the operator had already decided on.
  #
  # THE RESULTS ARE NOT IN THIS SECTION. These controls describe the NEXT run;
  # the results table describes the LAST one, so it stays below the plot with
  # everything else that run produced.
  #
  # No test is the first choice and the default. Every other control here
  # refines a comparison, so they hide while there is none, and a figure only
  # carries brackets when someone chose the test behind them.
  conditionalPanel(condition = "output.data_loaded",
    tagList(
      h4("Statistics", style = "margin-bottom: 12px;"),

      # Sentence 1: Compare ... using ...
      # Internal values match their operation:
      #   "none"    → no statistics
      #   "within"  → iterate groups, compare conditions within each group
      #   "between" → iterate conditions, compare groups within each condition
      div(class = "stat-sentence",
        span(class = "stat-label", "Compare"),
        selectInput("stat_compare", NULL,
                    choices = c("No test" = "none",
                                "Between groups, for each condition" = "between",
                                "Between conditions, in each group" = "within",
                                "Every condition to every other condition" = "all"),
                    selected = STAT_DEFAULTS$compare, width = "320px"),
        # A shown conditionalPanel is display: contents (Shiny's own stylesheet,
        # shiny-sass.css), so these three join the sentence's flex row as if
        # written inline, as the reference panel inside them already does.
        # Give the panel no inline display: it would outrank the rule that
        # hides it.
        conditionalPanel(
          condition = "input.stat_compare != 'none'",
          span(class = "stat-label", "using"),
          selectInput("stat_ref_mode", NULL,
                      choices = c("Pairwise comparison" = "pairwise",
                                  "Comparison to reference:" = "reference"),
                      selected = STAT_DEFAULTS$ref_mode, width = "240px"),
          conditionalPanel(
            condition = "input.stat_ref_mode == 'reference'",
            uiOutput("stat_ref_level_ui")
          )
        )
      ),

      conditionalPanel(
        condition = "input.stat_compare != 'none'",

        # Sentence 2: My data is ... and requires ...
        div(class = "stat-sentence",
          span(class = "stat-label", "My data is"),
          selectInput("stat_paired", NULL,
                      choices = c("Unpaired" = "no", "Paired" = "yes"),
                      selected = STAT_DEFAULTS$paired, width = "120px"),
          span(class = "stat-label", ", "),
          selectInput("stat_normality", NULL,
                      choices = c("Normally distributed" = "yes",
                                  "Not normally distributed" = "no"),
                      selected = STAT_DEFAULTS$normality, width = "215px"),
          span(class = "stat-label", ", and requires"),
          selectInput("stat_correction", NULL,
                      choices = c("No" = "none", "Holm" = "holm",
                                  "Bonferroni" = "bonferroni",
                                  "Benjamini-Hochberg" = "BH"),
                      selected = STAT_DEFAULTS$correction, width = "185px"),
          span(class = "stat-label", "p-value correction")
        ),

        # The smallest p-value the test can give, when that is above 0.05.
        # Advisory: it skips nothing.
        uiOutput("stat_n_warning"),

        # Test selector (replaces the static "Determined test" display)
        div(class = "stat-sentence",
          span(class = "stat-label", "Test:"),
          selectInput("stat_test", NULL,
                      choices = c("Welch\u2019s t-test" = "welch"),
                      selected = STAT_DEFAULTS$chosen_test, width = "270px"),
          div(style = "padding-bottom: 3px;",
            input_switch("show_all_tests", "Show all tests",
                         value = STAT_DEFAULTS$show_all)
          )
        ),

        # Comparison count, and why the next run will skip its statistics
        uiOutput("stat_comparison_count"),
        uiOutput("stat_note")
      )
    )
  ),
  # On analysis_done, not data_loaded: before a run nothing sits below the
  # Statistics section, and a rule there would be a stray one.
  conditionalPanel(condition = "output.analysis_done", hr()),

  # =========================================================================
  # SECTION 5: PLOT - the strip, the preview and the settings column
  # =========================================================================
  # STATIC DOM, NOT renderUI. Built by output$plot_ui in a renderUI gated on
  # analysis_complete(), these controls would be
  # absent from the document until the first analysis finished, and a
  # settings restore pushes plot styling with fire-and-forget update*Input
  # calls - which Shiny DISCARDS SILENTLY when the target input is not in the
  # DOM. Restoring a settings file before running an analysis would therefore
  # apply the renames and the order and quietly drop every plot setting.
  #
  # conditionalPanel hides rather than removes, so the inputs exist from page
  # load and any push lands. Everything genuinely dynamic in here was already
  # delegated to a nested uiOutput/imageOutput, so nothing is lost by making
  # the container static.
  #
  # THE SAME LAYOUT AS MEASUREMENT PROCESSING'S PLOT SECTION: the
  # settings nearly every figure changes in a strip above the plot, and every
  # other one in a fixed column beside the preview, in the section named for
  # the part of the figure it changes. This app has one kind of plot, so it
  # has no Plot type switch, and it has one section Measurement processing
  # does not: Significance brackets.
  conditionalPanel(condition = "output.analysis_done",
    # WIDTH: MAX-CONTENT, so this block is exactly as wide as the plot row
    # below whatever the window is. The strip is 100% of it and so always ends
    # flush with the settings column, and nothing here narrows, wraps or
    # re-flows with the screen: a window narrower than the row scrolls
    # sideways, as the rest of the app does.
    div(style = "width: max-content;",
      h4("Plot", style = "margin-bottom: 12px;"),

      # =======================================================================
      # THE STRIP: THE SETTINGS NEARLY EVERY FIGURE CHANGES, ALWAYS IN VIEW
      # ABOVE THE PLOT. Everything else is in the settings column beside the
      # preview, grouped by the part of the figure it changes.
      #
      # What every figure has first, at fixed widths - the title, its size and
      # the size preset - then the data comparison and its layout.
      #
      # EVERY INPUT ID IS THE ONE IT WAS. Moving a control changes where it is
      # declared and what it is labelled, never its id, so every settings file
      # restores unchanged.
      # =======================================================================
      div(class = "plot-strip viz-compact",
          div(style = PANEL_ROW,
              # The id is still experiment_title, so settings files restore
              # unchanged and the download's zip is still named from it.
              textInput("experiment_title", "Plot title",
                        placeholder = "e.g., 4HNE MitoStressors",
                        width = "175px"),
              # With the title it sizes: the text and its size are one
              # element, and they are not split.
              numericInput("plot_title_size", "Title size (pt)",
                           value = pd$title_size, min = 6, max = 36,
                           step = 1, width = "95px"),
              # NOT A SETTING. It reads the export size and the text sizes,
              # the bracket labels' included, and names the preset they match,
              # or shows a grey Custom; choosing a preset pushes its values
              # into those fields, which are what the figure, the settings
              # file and a restore read. See the observers under "Plot size
              # preset" in the server.
              selectizeInput("plot_size_preset", "Plot size preset",
                             choices = PRESET_CHOICES,
                             selected = matching_preset(PRESET_DEFAULT_FIELDS),
                             width = "160px",
                             options = list(placeholder = "Custom")),
              # Labelled Data comparison, as in Measurement processing; the
              # id stays plot_type, which settings files key on.
              selectInput("plot_type", "Data comparison",
                          choices = c("Bar"       = "bar",
                                      "SuperPlot" = "superplot",
                                      "Box"       = "box",
                                      "Violin"    = "violin"),
                          selected = pd$plot_type, width = "125px"),
              selectInput("plot_order_mode", "X-axis grouping",
                          choices = c("By conditions" = "conditions",
                                      "By groups" = "groups",
                                      "Groups side-by-side" = "separated"),
                          selected = pd$order_mode, width = "175px"),
              conditionalPanel(
                condition = "input.plot_order_mode == 'separated'",
                numericInput("facet_spacing", "Group gap",
                             value = pd$facet_spacing, min = 0, max = 5,
                             step = 0.1, width = "90px")
              )
          ),

          # THE LAYERS, ONE TICK EACH, ON THE STRIP'S SECOND LINE: which layers
          # are drawn changes on nearly every figure.
          # These ticks are the layers' only on/off controls. Their cards in
          # Color and display keep their names and their fields, which show
          # while the layer is drawn and give way to Not drawn when it is not.
          # Declared here once: an id declared twice stops responding.
          #
          # "Paired data lines" is the replicate_lines layer: the lines say the
          # replicates are paired, which is the operator's knowledge. Its card
          # in Color and display holds its width and border.
          div(class = "plot-checks",
              style = paste0("display: flex; align-items: center; gap: 22px; ",
                             "flex-wrap: nowrap; margin-top: 2px;"),
              checkboxInput("replicate_lines", "Paired data lines",
                            value = pd$replicate_lines),
              checkboxInput("plot_dots", "Replicate means",
                            value = pd$dots),
              checkboxInput("include_beeswarm", "Individual points",
                            value = pd$include_beeswarm),
              # Redundant when the data comparison IS a violin - that type is
              # defined as this layer with nothing underneath it.
              conditionalPanel(
                condition = "input.plot_type != 'violin'",
                checkboxInput("include_violin", "Violin",
                              value = pd$include_violin)
              ),
              conditionalPanel(
                condition = "input.plot_type == 'violin'",
                tags$span("Violin is the data comparison",
                          style = paste0(VIZ_LABEL, " color: #888; font-style: italic;"))
              ),
              checkboxInput("plot_errorbars", "Mean ± SEM",
                            value = pd$errorbars)
          )
      ),

      # =======================================================================
      # THE PREVIEW ON THE LEFT, THE REST OF THE SETTINGS ON THE RIGHT, AT
      # FIXED WIDTHS, NEVER WRAPPED.
      #
      # IT MUST NOT WRAP. In Measurement processing it did at first, so that on
      # a narrow window the column dropped under the preview - and the preview
      # is sticky, and a sticky element is confined by its whole container, not
      # by its flex line. So it slid down over the column as the operator
      # scrolled: some controls painted over the image and the rest lay under
      # it, where a click landed on the plot. On screen the settings looked
      # broken.
      # =======================================================================
      div(style = paste0("display: flex; flex-wrap: nowrap; ",
                         "align-items: flex-start; gap: 20px;"),
        # STICKY, so the figure stays in view while the operator scrolls down
        # the settings beside it. Safe only because the row cannot wrap: the
        # column is always beside the preview, never under it.
        #
        # AN IMAGE OUTPUT, NOT A PLOT OUTPUT: the preview is the export itself,
        # written by save_figure() at screen resolution, so its height follows
        # the export's shape. See preview_spec() in the shared block.
        div(style = "position: sticky; top: 12px; flex: 0 0 768px;",
            imageOutput("summary_plot", width = "768px", height = "auto"),
            uiOutput("bracket_note")),

        div(style = "flex: 0 0 600px;",
          div(class = "plot-panel viz-compact",
            # The reset heads the column rather than sitting in any section
            # because it resets ALL of PLOT_DEFAULTS, the strip's included.
            div(class = "plot-panel-head",
                tags$span("Plot settings", style = VIZ_LABEL),
                actionButton("reset_plot_defaults", "Reset to defaults",
                             class = "btn-sm",
                             style = paste0("font-size: 11px; padding: 2px 10px; ",
                                            "color: #666; border-color: #ccc; ",
                                            "background: #fff;"))
            ),

            # =================================================================
            # ONE LEVEL OF SECTIONS, SEVERAL OPEN AT ONCE, in the order
            # of Measurement processing: y axis, x axis, legend and n
            # count, color and display, frame, then this app's significance
            # brackets, then export. Only the Y axis section starts open.
            #
            # conditionalPanel HIDES ITS CONTENTS; IT DOES NOT REMOVE THEM, and
            # a closed section keeps its inputs in the DOM as well, so a restore
            # reaches every one. It also means an input id declared twice
            # collides exactly as if the two were siblings - the browser binds
            # whichever it reaches first and the other silently stops
            # responding. Check for duplicates after touching this block.
            # =================================================================
            accordion(
              id = "plot_panel", multiple = TRUE, open = "y_axis",

              # --- Y axis ------------------------------------------------------
              # Its text, whether each part shows, its sizes, its limits and
              # its truncation: everything about the measurement axis.
              accordion_panel(
                value = "y_axis", title = "Y axis",
                # THE SHOW TICKS LEAD THEIR ROWS, in the lead column the
                # Limits and Truncate captions share (Y_LEAD_TICK).
                div(style = PANEL_ROW,
                    div(class = "plot-checks", style = Y_LEAD_TICK,
                        checkboxInput("plot_y_title", "Show title",
                                      value = pd$y_title)),
                    textInput("y_axis_title", "Title",
                              value = pd$y_axis_title, width = "200px"),
                    numericInput("y_font_size", "Title size (pt)",
                                 value = pd$y_title_size, min = 6, max = 36,
                                 step = 1, width = "95px")
                ),
                div(style = PANEL_ROW,
                    div(class = "plot-checks", style = Y_LEAD_TICK,
                        checkboxInput("plot_y_units", "Show units in title",
                                      value = pd$y_units)),
                    textInput("plot_units", "Units",
                              placeholder = "e.g., a.u.", width = "100px")
                ),
                div(style = PANEL_ROW,
                    div(class = "plot-checks", style = Y_LEAD_TICK,
                        checkboxInput("plot_y_values", "Show values",
                                      value = pd$y_values)),
                    numericInput("y_axis_text_size", "Values size (pt)",
                                 value = pd$y_axis_size, min = 6, max = 36,
                                 step = 1, width = "110px")
                ),
                div(style = PANEL_ROW,
                    div(class = "plot-checks", style = Y_LEAD_TICK,
                        checkboxInput("plot_y_percent", "Values as percent",
                                      value = pd$y_percent))
                ),
                div(style = PANEL_ROW,
                    div(style = Y_LEAD_LABEL, "Limits"),
                    textInput("y_min", "Min", placeholder = "Auto", width = "110px"),
                    textInput("y_max", "Max", placeholder = "Auto", width = "110px")
                ),
                div(style = PANEL_ROW,
                    div(style = Y_LEAD_LABEL, "Truncate"),
                    textInput("y_cut_from", "From",
                              placeholder = "None", width = "110px"),
                    # NO "UPPER PART (%)" FIELD. It set a cap on the height
                    # above the cut, not a height, so it changed nothing
                    # whenever the part above was already short, which is the
                    # usual case, so it has no field, as in Measurement
                    # processing. The cap is fixed at PLOT_DEFAULTS$y_cut_share.
                    textInput("y_cut_to", "To",
                              placeholder = "None", width = "110px"))
              ),

              # --- X axis ------------------------------------------------------
              # The condition labels. The group row under them is drawn at the
              # same size.
              accordion_panel(
                value = "x_axis", title = "X axis",
                div(style = PANEL_ROW,
                    selectInput("x_label_angle", "Label angle",
                                choices = c("Auto" = "auto",
                                            "Horizontal (0°)" = "0",
                                            "Angled (45°)" = "45",
                                            "Vertical (90°)" = "90"),
                                selected = pd$x_label_angle, width = "165px"),
                    numericInput("x_font_size", "Label size (pt)",
                                 value = pd$x_size, min = 6, max = 36,
                                 step = 1, width = "105px")
                )
              ),

              # --- Legend & n count --------------------------------------------
              # TWO LEGENDS: the Group legend, and the Replicate legend, which
              # is off by default. Both are drawn only while Legend is ticked,
              # at its position and its label size.
              accordion_panel(
                value = "legend", title = "Legend & n count",
                div(style = PANEL_ROW,
                    div(class = "plot-checks", style = PANEL_ROW_TICK,
                        checkboxInput("plot_legend", "Legend", value = pd$legend)),
                    selectInput("legend_pos", "Position",
                                choices = c("Top" = "top", "Bottom" = "bottom",
                                            "Right" = "right", "Left" = "left"),
                                selected = pd$legend_pos, width = "125px"),
                    numericInput("group_font_size", "Label size (pt)",
                                 value = pd$group_size, min = 6, max = 36,
                                 step = 1, width = "105px")
                ),
                # By groups puts the groups on the axis itself, so there is
                # nothing to choose.
                conditionalPanel(
                  condition = "input.plot_order_mode != 'groups'",
                  div(style = PANEL_ROW,
                      selectInput("group_names_as", "Group names",
                                  choices = c("Colored legend" = "legend",
                                              "Labels under the axis" = "axis"),
                                  selected = pd$group_names_as, width = "190px"))
                ),
                div(style = PANEL_ROW,
                    div(class = "plot-checks", style = VIZ_INLINE_TICK,
                        checkboxInput("show_replicate_legend", "Replicate legend",
                                      value = pd$show_replicate_legend))
                ),
                div(style = PANEL_ROW,
                    div(class = "plot-checks", style = PANEL_ROW_TICK,
                        checkboxInput("plot_n_count", "N count", value = pd$n_count)),
                    selectInput("n_count_case", "Written as",
                                choices = c("n" = "n", "N" = "N"),
                                selected = pd$n_case, width = "90px"),
                    numericInput("n_font_size", "Size (pt)",
                                 value = pd$n_size, min = 6, max = 36,
                                 step = 1, width = "80px")
                ),
                # The two nouns in "n = 3 replicates, 572 cells". A row is not
                # always a cell - it may be a nucleus, an organoid or a field.
                # Under the n count's own fields, past its tick.
                div(style = PANEL_ROW,
                    div(style = PANEL_ROW_TICK),
                    textInput("n_count_descriptor", "Replicate unit",
                              value = pd$n_descriptor, width = "140px",
                              placeholder = "e.g. mice"),
                    textInput("n_count_cell_descriptor", "Individual unit",
                              value = pd$n_cell_descriptor, width = "140px",
                              placeholder = "e.g. nuclei")
                )
              ),

              # --- Color and display -------------------------------------------
              # The marks that stand for the data: which are drawn, and their
              # color, size and opacity.
              #
              # A STACK OF CARDS, ONE PER PART: the whole figure first, then
              # each layer. As one run of rows it read as a single undivided
              # list. Each card's header names its part; a layer's
              # header is its checkbox. See .viz-card in the stylesheet.
              accordion_panel(
                value = "display", title = "Color and display",

                # --- Whole figure ------------------------------------------------
                # The figure-wide colors, which the per-layer palettes fall
                # back to, and the width of every slot. Always shown, so no
                # reserved height. NOT .plot-checks: that class sets width:
                # auto on every input and would shrink these selects to their
                # text.
                div(class = "viz-card",
                    div(class = "viz-card-head",
                        tags$span("Whole figure", class = "viz-card-title")),
                    div(class = "viz-card-body",
                      div(style = VIZ_LINES,
                        div(style = VIZ_FIELDS,
                            # Group palette: bars, boxes, violin bodies.
                            selectInput("plot_color", "Group palette",
                                        choices = c("Classic" = "classic", "Grayscale" = "grayscale",
                                                    "Pastel" = "pastel", "Bold" = "bold",
                                                    "Dark" = "dark", "Paired" = "paired",
                                                    "Viridis" = "viridis", "Accent" = "accent",
                                                    "Blues" = "blues"),
                                        selected = pd$color, width = "135px"),
                            # Replicate palette: individual points and replicate
                            # means. ONE CONTROL FOR BOTH, DELIBERATELY. They
                            # encode the same variable, and a reader judges
                            # reproducibility by matching a cloud to its mean
                            # marker by color - separate palettes would cut that
                            # link.
                            selectInput("rep_color", "Replicate palette",
                                        choices = c("Okabe-Ito (colorblind-safe)" = "okabe",
                                                    "Classic" = "classic", "Bold" = "bold",
                                                    "Dark" = "dark", "Viridis" = "viridis",
                                                    "Grayscale" = "grayscale",
                                                    "Pastel" = "pastel", "Paired" = "paired",
                                                    "Accent" = "accent", "Blues" = "blues"),
                                        selected = pd$rep_color, width = "205px"),
                            # What a layer becomes when its "Color by ..." tick
                            # is off.
                            selectInput("neutral_tone", "Neutral tone",
                                        choices = c("Dark" = "dark", "Medium" = "medium",
                                                    "Light" = "light"),
                                        selected = pd$neutral_tone, width = "115px")
                        ),
                        # A line of its own: the three colors fill the first.
                        div(style = VIZ_FIELDS,
                            numericInput("bar_width", "Bar width",
                                         value = pd$bar_width, min = 0.1, max = 1.5,
                                         step = 0.05, width = "95px"))
                      )
                    )
                ),

                # ===============================================================
                # ONE CARD PER LAYER: its name in the header, its fields in the
                # body. THE LAYER'S ON/OFF TICK IS ON THE STRIP'S SECOND LINE
                # not here; the card still follows it. The body
                # keeps its height when the layer is off (VIZ_LAYER_BODY, and
                # VIZ_LAYER_BODY_2 for a layer whose fields take two lines), and
                # says so, rather than standing empty.
                #
                # Replicate means first, the statistical unit, drawn on every
                # plot type; then the paired lines joining them; then the
                # individual points; then the violin; then Mean ± SEM, the
                # summary layer.
                # ===============================================================

                # --- Replicate means ---------------------------------------------
                # TWO LINES: what the markers encode, then their size and look.
                # One line of six fields does not fit the column.
                div(class = "viz-card plot-checks",
                    div(class = "viz-card-head",
                        tags$span("Replicate means", class = "viz-card-title")),
                    div(class = "viz-card-body", style = VIZ_LAYER_BODY_2,
                      conditionalPanel(
                        condition = "input.plot_dots",
                        div(style = VIZ_LINES,
                          div(style = VIZ_FIELDS,
                              div(style = VIZ_ENC_TICK,
                                  checkboxInput("color_means_by_rep", "Color by replicate",
                                                value = pd$color_means_by_rep))
                          ),
                          div(style = VIZ_FIELDS,
                              # Two size fields for two genuinely different
                              # marks: a small dot over a bar, versus the large
                              # glyph that is the focus of a SuperPlot.
                              conditionalPanel(
                                condition = "input.plot_type == 'superplot'",
                                numericInput("mean_marker_size", "Size",
                                             value = pd$mean_marker_size, min = 0.5,
                                             max = 12, step = 0.5, width = "72px")
                              ),
                              conditionalPanel(
                                condition = "input.plot_type != 'superplot'",
                                numericInput("dot_size", "Size",
                                             value = pd$dot_size, min = 0.3, max = 5,
                                             step = 0.1, width = "72px")
                              ),
                              numericInput("mean_opacity", "Opacity",
                                           value = pd$mean_opacity, min = 0.05,
                                           max = 1, step = 0.05, width = "82px"),
                              # IN A SLOT OF ITS OWN WIDTH, as the palettes are:
                              # .plot-checks sets width: auto on every input in
                              # a layer card, and a select that is a flex item
                              # shrank to its text, 77px, with its caret against
                              # the value. In a fixed slot it fills the slot.
                              div(style = "flex: 0 0 90px;",
                                  selectInput("mean_outline", "Border",
                                              choices = c("White" = "white", "Black" = "black",
                                                          "None" = "none"),
                                              selected = pd$mean_outline, width = "100%")),
                              numericInput("mean_spread", "Spread",
                                           value = pd$mean_spread, min = 0, max = 1,
                                           step = 0.05, width = "78px")
                          )
                        )
                      ),
                      conditionalPanel(
                        condition = "!input.plot_dots",
                        tags$span("Not drawn", class = "viz-card-off"))
                    )
                ),

                # --- Paired data lines -------------------------------------------
                # Their width and border. The border is the
                # lines again, wider, in its color, underneath, as the means'
                # border is. They join each replicate's means, so they are
                # drawn only while the means are.
                div(class = "viz-card plot-checks",
                    div(class = "viz-card-head",
                        tags$span("Paired data lines", class = "viz-card-title")),
                    div(class = "viz-card-body", style = VIZ_LAYER_BODY,
                      conditionalPanel(
                        condition = "input.replicate_lines",
                        div(style = VIZ_FIELDS,
                            numericInput("replicate_lines_width", "Width",
                                         value = pd$replicate_lines_width, min = 0.1,
                                         max = 3, step = 0.1, width = "72px"),
                            # In a slot of its own width, as the means' Border is.
                            div(style = "flex: 0 0 90px;",
                                selectInput("replicate_lines_border", "Border",
                                            choices = c("White" = "white", "Black" = "black",
                                                        "None" = "none"),
                                            selected = pd$replicate_lines_border,
                                            width = "100%"))
                        )
                      ),
                      conditionalPanel(
                        condition = "!input.replicate_lines",
                        tags$span("Not drawn", class = "viz-card-off"))
                    )
                ),

                # --- Individual points -------------------------------------------
                div(class = "viz-card plot-checks",
                    div(class = "viz-card-head",
                        tags$span("Individual points", class = "viz-card-title")),
                    div(class = "viz-card-body", style = VIZ_LAYER_BODY_2,
                      conditionalPanel(
                        condition = "input.include_beeswarm",
                        div(style = VIZ_LINES,
                          div(style = VIZ_FIELDS,
                              div(style = VIZ_ENC_TICK,
                                  checkboxInput("color_points_by_rep", "Color by replicate",
                                                value = pd$color_points_by_rep)),
                              # Offered on every plot type: at 1.2pt and 35%
                              # opacity solid glyphs are hard to tell apart, but
                              # that is a legibility judgement for the operator,
                              # not a limit.
                              div(style = VIZ_ENC_TICK,
                                  checkboxInput("shape_by_replicate", "Points as shapes",
                                                value = pd$shape_by_replicate))
                          ),
                          div(style = VIZ_FIELDS,
                              numericInput("swarm_width", "Spread",
                                           value = pd$swarm_width, min = 0.1, max = 1,
                                           step = 0.05, width = "78px"),
                              numericInput("cell_dot_size", "Size",
                                           value = pd$cell_dot_size, min = 0.1,
                                           max = 4, step = 0.1, width = "72px"),
                              numericInput("cell_dot_opacity", "Opacity",
                                           value = pd$cell_dot_opacity, min = 0.05,
                                           max = 1, step = 0.05, width = "82px")
                          )
                        )
                      ),
                      conditionalPanel(
                        condition = "!input.include_beeswarm",
                        tags$span("Not drawn", class = "viz-card-off"))
                    )
                ),

                # --- Violin ------------------------------------------------------
                # Its fields show on the Violin data comparison as well, whatever
                # the tick holds: that type is this layer with nothing
                # underneath it.
                div(class = "viz-card plot-checks",
                    div(class = "viz-card-head",
                        tags$span("Violin", class = "viz-card-title")),
                    div(class = "viz-card-body", style = VIZ_LAYER_BODY,
                      conditionalPanel(
                        condition = "input.include_violin || input.plot_type == 'violin'",
                        div(style = VIZ_FIELDS,
                            # "By group" rather than "by replicate": a violin is
                            # a density over ALL replicates pooled, so there is
                            # no per-replicate violin to color.
                            div(style = VIZ_ENC_TICK,
                                checkboxInput("color_violin_by_group", "Color by group",
                                              value = pd$color_violin_by_group)),
                            # ITS OWN PALETTE, BECAUSE IT OTHERWISE TAKES THE
                            # SAME FILL AS THE BAR IT SITS ON TOP OF. "Match
                            # group" shares the bar's palette, so an existing
                            # figure is unchanged. In a slot that is always
                            # present; see VIZ_PAL_SLOT for why it is not
                            # hidden behind the color tick.
                            div(style = VIZ_PAL_SLOT,
                                selectInput("violin_color", "Palette",
                                            choices = LAYER_PALETTES,
                                            selected = pd$violin_color,
                                            width = "100%")),
                            numericInput("violin_opacity", "Fill opacity",
                                         value = pd$violin_opacity, min = 0, max = 1,
                                         step = 0.05, width = "95px")
                        )
                      ),
                      conditionalPanel(
                        condition = "!(input.include_violin || input.plot_type == 'violin')",
                        tags$span("Not drawn", class = "viz-card-off"))
                    )
                ),

                # --- Mean ± SEM --------------------------------------------------
                # Moved here from the old Data marks panel, where its tick read
                # Error bars and its palette appeared only under its color tick.
                # The tick is on the strip's second line now.
                div(class = "viz-card plot-checks",
                    div(class = "viz-card-head",
                        tags$span("Mean ± SEM", class = "viz-card-title")),
                    div(class = "viz-card-body", style = VIZ_LAYER_BODY,
                      conditionalPanel(
                        condition = "input.plot_errorbars",
                        div(style = VIZ_FIELDS,
                            # THE Mean ± SEM MARKS ARE BLACK UNLESS THIS IS
                            # TICKED; see PLOT_DEFAULTS for why that remains the
                            # default. The tick and the palette lead this card
                            # in the same two slots as the violin's, so the
                            # palettes form one column.
                            div(style = VIZ_ENC_TICK,
                                checkboxInput("color_mean_by_group", "Color by group",
                                              value = pd$color_mean_by_group)),
                            div(style = VIZ_PAL_SLOT,
                                selectInput("mean_color", "Palette",
                                            choices = LAYER_PALETTES,
                                            selected = pd$mean_color,
                                            width = "100%")),
                            # The grand-mean crossbar. OFFERED ONLY WHERE IT DOES
                            # SOMETHING: a bar's top edge is already the mean.
                            conditionalPanel(
                              condition = "input.plot_type != 'bar'",
                              div(style = VIZ_ENC_TICK,
                                  checkboxInput("mean_marker", "Mean marker",
                                                value = pd$mean_marker))
                            ),
                            conditionalPanel(
                              condition = "input.plot_type == 'bar'",
                              div(style = VIZ_ENC_TICK,
                                  tags$span("Mean shown by the bar",
                                            style = paste0(VIZ_LABEL,
                                              " color: #888; font-style: italic;")))
                            ),
                            numericInput("errbar_cap_width", "Cap width",
                                         value = pd$errbar_cap, min = 0, max = 0.5,
                                         step = 0.05, width = "92px")
                        )
                      ),
                      conditionalPanel(
                        condition = "!input.plot_errorbars",
                        tags$span("Not drawn", class = "viz-card-off"))
                    )
                )
              ),

              # --- Frame -------------------------------------------------------
              # The lines that are not data: the axis lines, the grid and the
              # box around the panel.
              accordion_panel(
                value = "frame", title = "Frame",
                div(style = PANEL_ROW,
                    div(class = "plot-checks", style = PANEL_ROW_TICK,
                        checkboxInput("plot_axis_lines", "Axis lines",
                                      value = pd$axis_lines)),
                    selectInput("plot_gridlines", "Gridlines",
                                choices = c("Disabled" = "disabled",
                                            "Horizontal lines" = "horizontal",
                                            "Vertical lines" = "vertical",
                                            "All lines" = "all"),
                                selected = pd$gridlines, width = "160px"),
                    selectInput("plot_border", "Border",
                                choices = c("Disabled" = "disabled",
                                            "Light" = "light", "Dark" = "dark"),
                                selected = pd$border, width = "115px")
                )
              ),

              # --- Significance brackets ---------------------------------------
              # This app's own section, after Frame and before Export.
              # The on/off switch lives with the bracket settings.
              # The label size is one of the fields the size preset sets.
              accordion_panel(
                value = "brackets", title = "Significance brackets",
                div(style = PANEL_ROW,
                    div(class = "plot-checks", style = VIZ_INLINE_TICK,
                        checkboxInput("bracket_show", "Show brackets",
                                      value = pd$bracket_show)),
                    selectInput("bracket_threshold", "Show if p <",
                                choices = c("0.05" = "0.05", "0.01" = "0.01",
                                            "0.001" = "0.001"),
                                selected = pd$bracket_threshold, width = "110px"),
                    selectInput("bracket_label", "Label format",
                                choices = c("Stars" = "stars", "p-value" = "p-value"),
                                selected = pd$bracket_label, width = "120px"),
                    numericInput("bracket_text_sz", "Text size (pt)",
                                 value = pd$bracket_text_sz, min = 4, max = 24,
                                 step = 0.5, width = "110px")
                ),
                div(style = PANEL_ROW,
                    numericInput("bracket_tip", "Tip length",
                                 value = pd$bracket_tip, min = 0, max = 0.2,
                                 step = 0.01, width = "110px"),
                    numericInput("bracket_lwd", "Line weight",
                                 value = pd$bracket_lwd, min = 0.1, max = 2,
                                 step = 0.1, width = "110px"),
                    numericInput("bracket_y_nudge", "Y offset (%)",
                                 value = pd$bracket_y_nudge, min = 0, max = 40,
                                 step = 1, width = "110px"),
                    numericInput("bracket_step", "Step size (%)",
                                 value = pd$bracket_step, min = 1, max = 40,
                                 step = 1, width = "110px")
                )
              ),

              # --- Export settings ---------------------------------------------
              accordion_panel(
                value = "export", title = "Export settings",
                # THE JOURNAL SIZES ARE THE PLOT SIZE PRESET IN THE STRIP, which
                # sets these two fields and every text size together, the
                # bracket labels' included, because a text size is only right
                # for one figure size. Editing either field here turns that
                # dropdown to Custom.
                div(style = PANEL_ROW,
                    numericInput("export_width", "Width (in)",
                                 value = pd$export_width, min = 2, max = 20,
                                 step = 0.5, width = "90px"),
                    numericInput("export_height", "Height (in)",
                                 value = pd$export_height, min = 2, max = 20,
                                 step = 0.5, width = "90px"),
                    selectInput("export_dpi", "DPI",
                                choices = c("150 (Draft)" = "150",
                                            "300 (Standard)" = "300",
                                            "600 (High quality)" = "600",
                                            "1200 (Line art)" = "1200"),
                                selected = pd$export_dpi, width = "160px"),
                    selectInput("export_format", "Format",
                                choices = c("PNG" = "png", "TIFF" = "tiff",
                                            "PDF" = "pdf", "SVG" = "svg"),
                                selected = pd$export_format, width = "90px")
                )
              )
            )
          )
          # The drag lists are in the Replicates section, beside the names
          # they order.
        )
      )
    )
  ),


  # =========================================================================
  # STATISTICS RESULTS - what the last run's tests found
  # =========================================================================
  # Below the plot, apart from the settings. The Statistics section above
  # describes the next run; this table, like the plot, describes the last one.
  #
  # stat_results_ui renders nothing until statistics have run, and brings its
  # own rule and heading when they have, so a run with No test leaves no empty
  # section and no doubled rule behind.
  conditionalPanel(condition = "output.analysis_done",
    uiOutput("stat_results_ui")
  ),
  conditionalPanel(condition = "output.analysis_done", hr()),


  # =========================================================================
  # BOTTOM BAR: Run Analysis, Download Results, Upload Settings
  # =========================================================================
  #
  # RUN ANALYSIS HAS TWO STATES, AND THEY ARE ONE BOX. The second line appears
  # when the display no longer matches the settings. The bar must never move
  # under the pointer, so both states share one height, the 46px the button
  # had from its padding (16px text at line-height 1.5, 10px top and bottom,
  # the 2px border), now declared, and one width, sized for the longer state
  # as in Measurement processing (154px there: the note at 12px is 122.4px in
  # Lato and 128.1px in Arial, plus padding and border). The shades are
  # Measurement processing's: lighter, not darker, since Bootstrap already
  # darkens this button on hover and press.
  tags$style(HTML("
    #bottom-bar #run_analysis {
      display: inline-flex;
      flex-direction: column;
      align-items: center;
      justify-content: center;
      width: 154px;
      height: 46px;
      padding: 0 10px;
      flex-shrink: 0;
      white-space: nowrap;
      text-align: center;
      font-size: 16px;
      font-weight: 600;
    }
    #bottom-bar #run_analysis .run-label {
      display: block;
      line-height: 1.15;
    }
    #bottom-bar #run_analysis .run-stale-note { display: none; }
    #bottom-bar #run_analysis.run-stale {
      --bs-btn-bg: #415b76;
      --bs-btn-border-color: #415b76;
      --bs-btn-hover-bg: #37506a;
      --bs-btn-hover-border-color: #37506a;
      --bs-btn-active-bg: #2f455b;
      --bs-btn-active-border-color: #2f455b;
    }
    #bottom-bar #run_analysis.run-stale .run-stale-note {
      display: block;
      font-size: 12px;
      font-weight: 400;
      line-height: 1.2;
    }
  ")),
  tags$script(HTML("
    Shiny.addCustomMessageHandler('update_run_btn', function(msg) {
      var stale = Array.isArray(msg.stale) ? msg.stale[0] : msg.stale;
      $('#run_analysis').toggleClass('run-stale', stale === true);
    });
  ")),
  div(
    id = "bottom-bar",
    style = paste0(
      "position: fixed; bottom: 0; left: 0; right: 0; ",
      "z-index: 1000; background: #fff; ",
      "border-top: 2px solid #ddd; padding: 14px 24px; ",
      "display: flex; align-items: center; gap: 16px;"
    ),

    # 1. Run Analysis — primary action, visible when data is loaded
    #
    # TWO SPANS, ONE OF THEM HIDDEN UNTIL THE DISPLAY IS OUT OF DATE. The
    # server toggles a class on the button (run_stale, update_run_btn); nothing
    # re-renders it. Both states are one rule set, in the stylesheet below, as
    # in Measurement processing.
    conditionalPanel(
      condition = "output.data_loaded",
      actionButton("run_analysis",
                   tagList(
                     tags$span(class = "run-label", "Run analysis"),
                     tags$span(class = "run-stale-note",
                               "(settings have changed)")),
                   class = "btn-primary btn-lg")
    ),

    # THERE IS NO RUN STATISTICS BUTTON. Run Analysis runs the statistics chosen
    # in the Statistics section, on the same snapshot as the plot, and No test
    # there is how an operator asks for none.

    # 2. Download Results - export step, visible after analysis. Rendered by
    # the server, because the outlier test can hold it grayed out: see
    # download_ui.
    conditionalPanel(
      condition = "output.analysis_done",
      uiOutput("download_ui")
    ),

    # 3. Upload Settings - far right, visible when data is loaded
    conditionalPanel(
      condition = "output.data_loaded",
      div(style = "margin-left: auto; width: 280px; flex-shrink: 0;",
          fileInput("json_file", "Upload settings JSON", accept = ".json"))
    )
  ),

  # --- Settings restoration overlay ---
  tags$style(HTML("
    #restore-overlay {
      position: fixed;
      top: 0; left: 0; right: 0; bottom: 0;
      z-index: 1050;
      background: rgba(255, 255, 255, 0.85);
      display: flex;
      align-items: center;
      justify-content: center;
      pointer-events: all;
    }
    #restore-overlay .restore-message {
      text-align: center;
      padding: 40px 60px;
      background: #fff;
      border-radius: 8px;
      box-shadow: 0 4px 24px rgba(0,0,0,0.15);
    }
    #restore-overlay .spinner {
      display: inline-block;
      width: 28px; height: 28px;
      border: 3px solid #ddd;
      border-top-color: #2c3e50;
      border-radius: 50%;
      animation: restore-spin 0.8s linear infinite;
      margin-bottom: 12px;
    }
    @keyframes restore-spin {
      to { transform: rotate(360deg); }
    }
  ")),
  conditionalPanel(
    condition = "output.restore_active",
    div(id = "restore-overlay",
        div(class = "restore-message",
            div(class = "spinner"),
            tags$br(),
            tags$strong("Applying settings..."),
            tags$br(),
            tags$span(style = "color: #666; font-size: 0.9em;",
                      "Loading your settings")
        )
    )
  )
)


# =============================================================================
# SERVER
# =============================================================================
server <- function(input, output, session) {

  # Scope display options to this session; restore on disconnect. Set globally
  # at file scope would leak into every other session sharing the
  # R process.
  old_opts <- options(scipen = 999, digits = 2)
  session$onSessionEnded(function() options(old_opts))

  # The input-change reader used by every UI -> state bridge below. One per
  # session: the environment it closes over shadows what the BROWSER was last
  # seen to hold, which is meaningless across sessions.
  input_news <- make_input_news(input)

  # Diagnostics heartbeat. The browser pings once a second and this echoes back;
  # the panel measures the GAP, which is the only thing that distinguishes "R is
  # busy" from "R is dead" - both leave the page rendered and unresponsive.
  # Deliberately the cheapest possible observer, so it answers whenever R is
  # able to answer at all and its silence means R is genuinely blocked rather
  # than that the reply was expensive.
  observeEvent(input$diag_hb, {
    session$sendCustomMessage("diag_pong", input$diag_hb)
  })

  # Reference to the server environment for observer handle storage
  # from inside local() blocks (avoids <<- operator).
  srv_env <- environment()


  # ===========================================================================
  # REACTIVE STATE
  # ===========================================================================
  # All primary mutable state in one place. Dedup-pattern helper stores
  # (.pooled_summary_store, .pooled_conds_store, etc.) remain co-located
  # with their respective observer chains for readability.
  #
  # Upload management:
  #   slot_keys         — ORDERED stable keys, one per upload row. Position in
  #                       this vector IS the replicate number; the key itself is
  #                       only ever a widget id. Removing an element renumbers
  #                       every replicate after it, and nothing else moves.
  #   file_store        — per-slot data frames, keyed by STABLE KEY (not by
  #                       replicate number, which changes under them)
  #
  # Per-replicate rename/include:
  #   cond_rename_map   — condition renames, keyed "rep___rawname"
  #   group_rename_map  — group renames, keyed "rep___rawname"
  #   cond_include_map  — condition include flags, keyed "rep___rawname"
  #   group_include_map — group include flags, keyed "rep___rawname"
  #
  # Ordering:
  #   stored_cond_order — persists condition drag-and-drop order
  #   stored_group_order — persists group drag-and-drop order
  #
  # Analysis:
  #   analysis_complete  — TRUE after Run Analysis; gates post-analysis UI
  #   analyzed_snapshot  — pooled_data frozen at Run Analysis time
  #
  # Statistics:
  #   stat_state         - the statistics settings: comparison, reference,
  #                        pairing, normality, correction, the full-list toggle
  #                        and the test chosen from it. The dropdowns are a view
  #                        of it; see the STATISTICS section
  #   stat_results_data  - comparison results table from the last run
  #   stats_complete     - TRUE when the last run produced results
  #   stat_run           - the spec the last run used, and why it skipped its
  #                        statistics, if it did
  #
  # Outlier test (see the OUTLIER TEST section):
  #   outlier_fence      - "disabled" | "inner" | "outer", the operator's choice
  #                        for the NEXT run. input$outlier_cutoff has one reader.
  #                        The run applies outlier_plan(), which is this choice
  #                        only where the upstream records allow it
  #   outlier_resync     - nonce; re-renders the outlier panel from state
  #   run_outlier        - what the LAST run's fence did: the fence, the
  #                        replicates it touched and the cells it removed
  #
  # Is the display out of date? (see run_inputs()):
  #   last_run_inputs    - run_inputs() as they stood when the last run started
  #   run_stale          - TRUE when the display no longer matches what a run
  #                        would now produce. One writer; the button's note and
  #                        the Download gate read it
  #
  # Settings restoration:
  #   pending_settings   — parsed JSON from a loaded settings file; consumed
  #                        by the settings restoration pipeline, then cleared
  #   restore_step       — tracks settings restoration phase:
  #                        "idle" → "propagating" → "phase2_apply"
  #                                → "done" → "idle"
  #                        No gates and no polling remain: everything restored
  #                        is either state R owns, or a static input nothing
  #                        waits on.
  #
  # restore_test_intent, which held the test a restore was asking for, is gone:
  # the "Show all tests" toggle reads stat_state now, and the state is the
  # intent.
  # ---------------------------------------------------------------------------
  # No rows until the first upload: every row is a loaded file.
  slot_keys            <- reactiveVal(character(0))
  file_store           <- reactiveVal(list())

  # Monotonic counter behind the keys. A plain value, not a reactiveVal: minting
  # a key must not invalidate anything, and a key is never reused, so nothing
  # downstream can care what it currently reads.
  srv_env$slot_seq <- 0L

  # Each loaded replicate file as it was uploaded, list(name, bytes), keyed by
  # STABLE KEY like file_store, for the download's Source data folder. file_store
  # cannot supply it: it holds the trimmed frame the analysis reads, and
  # standardize_rep_cells() drops every column the analysis does not use. A
  # PLAIN list, not a reactiveVal, for the reason slot_seq gives: only the
  # download reads it. Written by keep_source_file().
  srv_env$source_files <- list()

  cond_rename_map      <- reactiveVal(list())
  group_rename_map     <- reactiveVal(list())
  cond_include_map     <- reactiveVal(list())
  group_include_map    <- reactiveVal(list())

  stored_cond_order    <- reactiveVal(NULL)
  stored_group_order   <- reactiveVal(NULL)

  # Counter; bump it to force the per-replicate and overall panels to re-render
  # FROM state. Needed because those panels deliberately read state through
  # isolate() - re-rendering on every state change would rebuild a text field
  # under the cursor mid-keystroke - so a restore that changes only names, or
  # only the include flags, invalidates nothing and leaves the DOM disagreeing
  # with state. The next input event then writes the stale DOM value straight
  # back over the restore.
  ui_resync            <- reactiveVal(0L)
  # The same for one side alone: a tick in either panel redraws the other, and
  # not the one being clicked.
  overall_resync       <- reactiveVal(0L)
  rep_resync           <- reactiveVal(0L)

  analysis_complete    <- reactiveVal(FALSE)
  analyzed_snapshot    <- reactiveVal(NULL)
  analyzed_cell_snapshot <- reactiveVal(NULL)
  stat_results_data    <- reactiveVal(NULL)
  stats_complete       <- reactiveVal(FALSE)
  stat_run             <- reactiveVal(NULL)
  outlier_fence        <- reactiveVal("disabled")
  outlier_resync       <- reactiveVal(0L)
  run_outlier          <- reactiveVal(NULL)
  last_run_inputs      <- reactiveVal(NULL)
  run_stale            <- reactiveVal(FALSE)
  # A reactiveValues, not eight reactiveVals: one node in the graph, and each
  # field still invalidates only its own readers.
  stat_state           <- do.call(reactiveValues, STAT_DEFAULTS)

  pending_settings     <- reactiveVal(NULL)
  restore_step         <- reactiveVal("idle")

  # LAYER VISIBILITY IS SERVER STATE. THE CHECKBOXES ARE A VIEW OF IT.
  #
  # Everything that draws reads plot_layers; nothing that draws reads
  # input$include_*. updateCheckboxInput() is still called, but only to make
  # the tick LOOK right — if that message is late, or arrives at a browser
  # whose R process has stalled, the FIGURE IS STILL CORRECT.
  #
  # WHAT THIS REPLACES, AND WHY. The old design pushed the checkbox and let the
  # plot read the input back, so the figure depended on a three-hop round trip:
  # browser -> R -> browser -> R. It also rendered once in the MIDDLE of that
  # trip, in a state inconsistent by construction — plot_type = "bar" still
  # carrying the SuperPlot's violin and every individual cell, which is the
  # most expensive draw this app can produce. Any platform where that middle
  # draw is slow or fatal loses the correction, because the correcting message
  # is still queued inside the process that stalled. That is the reported
  # Windows/macOS split; see the Shiny rulebook, "Pushing a value to the browser
  # and reading it back" and the worker-stack entry under webR.
  #
  # A reactiveValues, not two reactiveVals, because the pair is always read and
  # written together and one container is one node in the graph rather than
  # two. Its identical-value dedupe is load-bearing — see the bridges below.
  plot_layers <- reactiveValues(
    beeswarm = PLOT_DEFAULTS$include_beeswarm,
    violin   = PLOT_DEFAULTS$include_violin
  )

  # Shadow of the plot type the layers were last reconciled against. A PLAIN
  # value, not a reactiveVal: it must invalidate nothing, and under webR a
  # reactive costs roughly thirty stack frames where a variable costs none.
  seen_plot_type <- PLOT_DEFAULTS$plot_type


  # ===========================================================================
  # UI VISIBILITY FLAGS
  # ===========================================================================
  output$data_loaded <- reactive({
    !is.null(replicate_data()) && nrow(replicate_data()) > 0
  })
  outputOptions(output, "data_loaded", suspendWhenHidden = FALSE)

  output$analysis_done <- reactive({ analysis_complete() })
  outputOptions(output, "analysis_done", suspendWhenHidden = FALSE)

  output$restore_active <- reactive({
    restore_step() %in% c("propagating", "phase2_apply")
  })
  outputOptions(output, "restore_active", suspendWhenHidden = FALSE)


  # ===========================================================================
  # DATA PIPELINE: Upload Management, Ingestion, Validation
  # ===========================================================================
  # One upload control adds rows; each row's OWN (-) button removes it. Every
  # row is one loaded file (see rep_slot_row()). Rows are put into
  # the DOM with insertUI and taken out with removeUI, never rebuilt by a
  # renderUI, so adding a replicate redraws nothing above it.
  #
  # IDENTITY AND POSITION ARE DIFFERENT THINGS HERE, and separating them is what
  # makes removing a replicate from the middle safe.
  #
  #   identity  a stable key ("s3"), minted once, never reused, never moved.
  #             Every element id in the row and every store entry is built
  #             from it.
  #   position  where the key sits in slot_keys(). THIS is the replicate number:
  #             the row label, the Replicate column, the rename map keys.
  #
  # So removing replicate 2 of 3 drops one element from slot_keys(), and the
  # third replicate becomes the second everywhere that reads a position - while
  # its row keeps the ids it was built with and cannot be confused with the
  # deleted row's.
  # ===========================================================================

  # --- Shared file reading/validation ---

  # Reads a per-cell Replicate Data file and standardizes it to identifiers +
  # a single VALUE_COL. The individual values are retained (needed for the
  # SuperPlot layers); collapsing to per-replicate means happens later in
  # replicate_data(). Returns NULL for anything that is not a valid export, and
  # a file it returns NULL for never becomes a row.
  read_rep_path <- function(path) {
    df <- tryCatch(
      read_rep_csv(path),
      error = function(e) NULL
    )
    standardize_rep_cells(df)
  }

  # Records the file behind one slot for the Source data folder, or forgets it.
  # Called wherever a slot's file_store entry is written, with the same verdict:
  # a file standardize_rep_cells() rejected was never read by the analysis, so
  # it is not source data.
  keep_source_file <- function(key, path, name, valid) {
    srv_env$source_files[[key]] <- if (valid) {
      list(name = name, bytes = readBin(path, "raw", n = file.size(path)))
    }
  }

  # --- Slot lifecycle --------------------------------------------------------

  # Wires up one row's server side: its label and its status line. Called once
  # per key, as its row is added. There is no per-row observer: a row's file is
  # read once, by the upload handler, before the row exists.
  #
  # The outputs are created BEFORE the row is inserted into the DOM, which is
  # fine - Shiny binds them when the element arrives.
  make_slot_server <- function(key) {
    local({
      k <- key

      # The label is an output, not static text, so a removal renumbers every
      # row below it with no JS and no relabelling pass.
      output[[paste0("rep_label_", k)]] <- renderUI({
        pos <- match(k, slot_keys())
        if (is.na(pos)) return(NULL)
        tags$span(paste0("Replicate ", pos))
      })

      output[[paste0("rep_status_", k)]] <- renderUI({ slot_status_ui(k) })
    })
  }

  # Mint a key, wire it up, and put the row on screen: after the last row, or
  # immediately before the row of key `before` (a split puts its replicates
  # where the file's row stood). Returns the key.
  add_slot <- function(filename, before = NULL) {
    srv_env$slot_seq <- srv_env$slot_seq + 1L
    key <- paste0("s", srv_env$slot_seq)
    make_slot_server(key)
    if (is.null(before)) {
      insertUI(selector = "#rep_container", where = "beforeEnd",
               ui = rep_slot_row(key, filename))
    } else {
      insertUI(selector = paste0("#rep_slot_", before), where = "beforeBegin",
               ui = rep_slot_row(key, filename))
    }
    key
  }

  # Take a row off screen. Does NOT touch slot_keys or any store.
  teardown_slot <- function(key) {
    removeUI(selector = paste0("#rep_slot_", key))
  }

  # --- Upload: one file or several, each a new replicate after the last --------
  #
  # NOTHING ALREADY LOADED IS TOUCHED. The files join the
  # end of the set in the order below, and every rename and include choice made
  # on the replicates already there stays where it was: those are keyed by
  # position, and appending moves no position.
  #
  # A REJECTED FILE NEVER BECOMES A ROW. The notification names each one and
  # why, with the reasons a row's status line used to give.
  observeEvent(input$rep_upload, {
    req(input$rep_upload)

    # Several files go in by their "Replicate <n> - " prefix when every one
    # has a distinct one, so a download's Source data folder keeps its own
    # order; see batch_upload_order(). That restores a run's settings exactly
    # only into an empty set, since the settings are keyed by position.
    ord    <- batch_upload_order(input$rep_upload$name)
    paths  <- input$rep_upload$datapath[ord]
    fnames <- input$rep_upload$name[ord]

    keys     <- slot_keys()
    fs       <- file_store()
    keys0    <- keys
    fs0      <- fs
    rejected <- character(0)
    mixed    <- character(0)
    other    <- character(0)
    for (j in seq_along(paths)) {
      df <- read_rep_path(paths[j])
      if (is.null(df)) {
        # build_rep_fault() takes a fileInput-shaped list and returns the red
        # status span the rows once showed; its text is the reason.
        fault  <- build_rep_fault(list(datapath = paths[j], name = fnames[j]))
        reason <- if (is.null(fault)) "not a Replicate Data export"
                  else as.character(fault$children[[1]])
        rejected <- c(rejected, paste0(fnames[j], ": ", reason))
        next
      }
      # THE SAME FILE AGAIN IS NOT ANOTHER REPLICATE. It would raise n and shrink
      # the SEM with no new data.
      bytes <- readBin(paths[j], "raw", n = file.size(paths[j]))
      twin  <- loaded_twin(bytes, df, keys, fs, srv_env$source_files)
      if (!is.na(twin)) {
        rejected <- c(rejected, paste0(fnames[j], ": already loaded as replicate ", twin))
        next
      }
      # Another measurement is loaded and said, as another kind is below: it may
      # be the same one renamed in one export.
      measured <- unique(vapply(fs[keys], rep_measure, character(1)))
      if (length(measured) > 0 && !rep_measure(df) %in% measured) {
        other <- c(other, paste0(
          fnames[j], ": measured \u201c", rep_measure(df), "\u201d, and the replicates loaded measured ",
          paste0("\u201c", measured, "\u201d", collapse = " and ")))
      }
      # A REPLICATE OF ANOTHER KIND IS LOADED, AND SAID. Replicates of nuclei
      # pooled with replicates of cells are averaged into one bar, which is
      # wrong unless they measured the same quantity two ways - the
      # operator's to judge, so the file loads, the notification names it and
      # every row of the set says its kind (kind_status_ui). Read against the
      # set as it stands, files accepted earlier in this upload included.
      have <- rep_set_kinds(fs[keys])
      mine <- rep_object(df)
      if (length(have) > 0 && !is.na(mine) && !mine %in% have) {
        mixed <- c(mixed, paste0(
          fnames[j], ": its selections are ", object_noun(mine, 2),
          ", and the replicates loaded are ",
          paste(vapply(have, object_noun, character(1), n = 2), collapse = " and ")))
      }
      key <- add_slot(fnames[j])
      keys <- c(keys, key)
      fs[[key]] <- df
      keep_source_file(key, paths[j], fnames[j], TRUE)
    }
    slot_keys(keys)
    file_store(fs)

    # NAMES A SPREADSHEET SEEMS TO HAVE CONVERTED, as this upload newly shows
    # them: a file of this upload, or one loaded earlier that the new files now
    # contradict. The row's status line keeps saying it (converted_status_ui).
    converted <- character(0)
    for (k in keys) {
      now_txt <- converted_text_for(k, fs, keys)
      was_txt <- if (k %in% keys0) converted_text_for(k, fs0, keys0) else NULL
      if (!is.null(now_txt) && !identical(now_txt, was_txt)) {
        converted <- c(converted, paste0(
          "Replicate ", match(k, keys), ", ",
          srv_env$source_files[[k]]$name %||% "", ": ", now_txt))
      }
    }
    if (length(converted) > 0) {
      showNotification(
        tags$div(
          tags$strong("Names a spreadsheet seems to have changed"),
          tags$ul(style = "margin: 4px 0 0 0; padding-left: 18px;",
                  lapply(converted, tags$li)),
          tags$div(style = "margin-top: 4px;",
                   paste0("They no longer match the other replicates. Upload ",
                          "the file Measurement processing wrote"))),
        type = "warning", duration = 15)
    }

    if (length(mixed) > 0) {
      showNotification(
        tags$div(
          tags$strong("Replicates of different kinds are pooled"),
          tags$ul(style = "margin: 4px 0 0 0; padding-left: 18px;",
                  lapply(mixed, tags$li)),
          tags$div(style = "margin-top: 4px;",
                   "Check that they measured the same thing, or remove them.")),
        type = "warning", duration = 15)
    }

    if (length(other) > 0) {
      showNotification(
        tags$div(
          tags$strong("Replicates of different measurements are pooled"),
          tags$ul(style = "margin: 4px 0 0 0; padding-left: 18px;",
                  lapply(other, tags$li)),
          tags$div(style = "margin-top: 4px;",
                   "Check that they are the same measurement, or remove them")),
        type = "warning", duration = 15)
    }

    if (length(rejected) > 0) {
      showNotification(
        tags$div(
          tags$strong(paste0(length(rejected), " file",
                             if (length(rejected) != 1) "s" else "",
                             " not loaded")),
          tags$ul(style = "margin: 4px 0 0 0; padding-left: 18px;",
                  lapply(rejected, tags$li))),
        type = if (length(rejected) == length(paths)) "error" else "warning",
        duration = 12)
    }
  })

  # --- Remove ONE replicate, wherever it sits --------------------------------
  #
  # The id arrives from the delegated click handler as the row's STABLE KEY, not
  # its position, so this acts on the row the operator clicked even if rows
  # above it were added or removed since the page was drawn.
  #
  # ORDER MATTERS IN ONE PLACE: the position is read before slot_keys is
  # rewritten, because it is what the renumbering below is relative to.
  # Everything else here is a reactiveVal write, and those do not take effect
  # until the flush ends - so the chain downstream sees one consistent state and
  # never a half-removed one.
  observeEvent(input$rm_rep_click, {
    key  <- as.character(input$rm_rep_click)
    keys <- slot_keys()
    pos  <- match(key, keys)

    # A click on a row that is already gone. The last row can be removed: with
    # every row a loaded file, an empty set is a real state, not a broken one.
    if (is.na(pos)) return()

    teardown_slot(key)

    # file_store and the source files are keyed by the STABLE key, so the
    # removed slot's entries come out and nothing else has to move.
    fs <- file_store()
    if (key %in% names(fs)) {
      fs[[key]] <- NULL
      file_store(fs)
    }
    srv_env$source_files[[key]] <- NULL

    # The rename and include stores are keyed by POSITION, so they do have to
    # move: this drops the removed replicate's entries and shifts every entry
    # below it up by one, keeping each surviving replicate's configuration
    # attached to the replicate it was set on.
    renumber_position_keys(cond_rename_map,   pos)
    renumber_position_keys(group_rename_map,  pos)
    renumber_position_keys(cond_include_map,  pos)
    renumber_position_keys(group_include_map, pos)

    slot_keys(keys[-pos])
  })

  # --- Split ONE file into several replicates ----------------------------------
  #
  # The reasoning is at split_parts(). The dialog lists the file's conditions,
  # each with the replicate it belongs to and the name to use;
  # Split replaces the row with one row per replicate, where it stood.
  #
  # THE DIALOG'S INPUT IDS CARRY A NONCE. Shiny does not forget an input's last
  # value when its element is rebuilt (Shiny rulebook), so a second dialog reusing
  # the first one's ids could be read before its own values arrived.
  #
  # The values are read once, when Split is pressed, and nowhere else: they are
  # a form, not state. The name fields commit on blur, so a name typed just
  # before the click is in.
  srv_env$split_target <- NULL
  srv_env$split_seq    <- 0L

  split_input <- function(kind, i) {
    input[[paste0("split_", kind, "_", srv_env$split_target$nonce, "_", i)]]
  }

  observeEvent(input$split_rep_click, {
    key  <- as.character(input$split_rep_click)
    pos  <- match(key, slot_keys())
    df   <- file_store()[[key]]
    if (is.na(pos) || is.null(df)) return()
    raws <- unique(df$Condition)
    name <- srv_env$source_files[[key]]$name %||% paste0("replicate ", pos)

    if (length(raws) < 2) {
      showNotification(paste0("Replicate ", pos, " holds one condition, so ",
                              "there is nothing to split it into."),
                       type = "warning", duration = 8)
      return()
    }

    srv_env$split_seq    <- srv_env$split_seq + 1L
    nonce                <- srv_env$split_seq
    srv_env$split_target <- list(key = key, nonce = nonce, raws = raws)
    output$split_msg     <- renderUI(NULL)

    cm      <- cond_rename_map()
    choices <- as.character(seq_along(raws))
    rows <- lapply(seq_along(raws), function(i) {
      div(class = "split-row",
          div(class = "split-raw", title = raws[i], raws[i]),
          div(textInput(paste0("split_name_", nonce, "_", i), NULL,
                        value = disp_of(cm, pos, raws[i]),
                        placeholder = raws[i], width = "220px",
                        updateOn = "blur")),
          div(selectInput(paste0("split_rep_", nonce, "_", i), NULL,
                          choices = choices, selected = "1",
                          selectize = FALSE, width = "80px")))
    })

    showModal(modalDialog(
      title = paste0("Split replicate ", pos, " into replicates"),
      tags$p(paste0(
        "Use this when one file holds several replicates, such as Ctrl 1, ",
        "Ctrl 2 and Ctrl 3. Give each its replicate number and the name to use. ",
        "Conditions with one name become one condition")),
      tags$p(style = "color: #666; font-size: 0.9em;",
             "File: ", tags$strong(name)),
      div(class = "split-row split-head",
          div(class = "split-raw", "Condition in the file"),
          div(style = "width: 220px;", "Name to use"),
          div(style = "width: 80px;", "Replicate")),
      rows,
      uiOutput("split_msg"),
      footer = tagList(modalButton("Cancel"),
                       actionButton("split_apply", "Split",
                                    class = "btn-primary")),
      size = "l", easyClose = FALSE
    ))
  })

  # Refuse inside the dialog, which stays open with the operator's entries.
  split_refuse <- function(text) {
    output$split_msg <- renderUI(
      tags$p(style = "margin-top: 8px;", status_span(STATUS_BAD, text)))
  }

  observeEvent(input$split_apply, {
    t <- srv_env$split_target
    if (is.null(t)) return()
    keys <- slot_keys()
    pos  <- match(t$key, keys)
    df   <- file_store()[[t$key]]
    src  <- srv_env$source_files[[t$key]]
    # The row went while the dialog was open.
    if (is.na(pos) || is.null(df) || is.null(src)) {
      srv_env$split_target <- NULL
      removeModal()
      return()
    }

    n     <- length(t$raws)
    reps   <- vapply(seq_len(n), function(i) {
      as.character(split_input("rep", i) %||% "1")
    }, character(1))
    chosen <- vapply(seq_len(n), function(i) {
      trimws(as.character(split_input("name", i) %||% ""))
    }, character(1))
    chosen[!nzchar(chosen)] <- t$raws[!nzchar(chosen)]

    parts <- split_parts(t$raws, reps)
    if (is.null(parts)) {
      split_refuse("✗ Give the conditions at least two different replicates")
      return()
    }
    k <- length(parts)

    # Each replicate's rows of the file, as bytes and as the frame the
    # analysis reads, proved to be the same rows before anything changes.
    frames <- list()
    bytes  <- list()
    for (j in seq_len(k)) {
      keep <- df$Condition %in% parts[[j]]
      b    <- split_source_bytes(src$bytes, keep)
      fr   <- df[keep, , drop = FALSE]
      rownames(fr) <- NULL
      if (is.null(b) || !split_part_reads_back(b, fr)) {
        split_refuse(paste0(
          "✗ The file could not be split. Upload the file Measurement ",
          "processing wrote"))
        return()
      }
      frames[[j]] <- fr
      bytes[[j]]  <- b
    }

    # --- Rows, files and source bytes -----------------------------------------
    new_keys <- character(k)
    for (j in seq_len(k)) {
      fname       <- split_file_name(src$name, j, k)
      new_keys[j] <- add_slot(fname, before = t$key)
      srv_env$source_files[[new_keys[j]]] <- list(name = fname, bytes = bytes[[j]])
    }
    teardown_slot(t$key)
    srv_env$source_files[[t$key]] <- NULL

    fs <- file_store()
    fs[[t$key]] <- NULL
    for (j in seq_len(k)) fs[[new_keys[j]]] <- frames[[j]]

    # --- The position-keyed stores --------------------------------------------
    # Every replicate after this one moves down by k - 1; this one's entries go
    # to the new replicates holding the level they name. Then the names chosen
    # are written as ordinary per-replicate renames.
    part_groups <- lapply(parts, function(p) unique(df$Group[df$Condition %in% p]))
    cm_before   <- cond_rename_map()
    cm <- split_position_keys(cm_before, pos, parts)
    for (j in seq_len(k)) {
      for (raw in parts[[j]]) {
        nm <- chosen[match(raw, t$raws)]
        cm[[map_key(pos + j - 1L, raw)]] <- if (identical(nm, raw)) NULL else nm
      }
    }
    cond_include_map(split_position_keys(cond_include_map(), pos, parts))
    group_rename_map(split_position_keys(group_rename_map(), pos, part_groups))
    group_include_map(split_position_keys(group_include_map(), pos, part_groups))
    cond_rename_map(cm)

    # A new name takes the drag-order slot of the name it replaces, as a
    # rename in the panel does (see carry_order()).
    ord <- stored_cond_order()
    if (length(ord) > 0) {
      ord <- as.character(ord)
      for (i in seq_len(n)) {
        old <- disp_of(cm_before, pos, t$raws[i])
        if (identical(old, chosen[i]) || chosen[i] %in% ord) next
        at <- match(old, ord)
        if (!is.na(at)) ord <- append(ord, chosen[i], after = at)
      }
      stored_cond_order(ord)
    }

    file_store(fs)
    slot_keys(append(keys[-pos], new_keys, after = pos - 1L))

    # The per-replicate and overall panels re-render from the new state.
    ui_resync(ui_resync() + 1L)

    srv_env$split_target <- NULL
    removeModal()
    showNotification(paste0("Replicate ", pos, " is now replicates ", pos,
                            if (k == 2L) " and " else " to ", pos + k - 1L),
                     type = "message", duration = 6)
  })

  # --- Reset analysis state when data changes ---
  # Depends on replicate_data() (not slot_keys) so adding an empty slot
  # does not reset analysis.
  observe({
    replicate_data()
    if (isolate(analysis_complete())) {
      analysis_complete(FALSE)
      analyzed_snapshot(NULL)
      analyzed_cell_snapshot(NULL)
      # THE DRAGGED ORDER STAYS. A replicate added after a run has the same
      # conditions, and dragging them into place again for each one is lost
      # work. reconcile_levels() leaves out names that are gone and puts new
      # ones at the end. The lists re-render from it.
      ui_resync(isolate(ui_resync()) + 1L)
      # THE STATISTICS MUST GO TOO, AND THEY DID NOT.
      #
      # Removing a replicate with (-), or uploading a different file, cleared
      # the analysis but left stat_results_data and stats_complete standing.
      # bracket_data() reads both, so the significance brackets - and the whole
      # results table - stayed on screen carrying p-values computed on a
      # replicate set that no longer exists. Nothing said so: the figure simply
      # kept its stars while the data underneath it changed.
      stat_results_data(NULL)
      stats_complete(FALSE)
      stat_run(NULL)
      # And the outlier record, which the Download gate reads: a fence the last
      # run applied to a set that has since changed completes nothing.
      run_outlier(NULL)
      last_run_inputs(NULL)
    }
  })

  # --- Core data reactives ---

  # Raw per-cell data, row-bound across all uploaded replicates. Holds the
  # individual values that feed the beeswarm/box/violin/SuperPlot layers (via
  # pooled_cell_data -> analyzed_cell_data). Every file was standardized to the
  # same VALUE_COL on ingest, so the row-bind is clean regardless of what each
  # file's value column was originally named.
  #
  # THIS IS WHERE THE REPLICATE NUMBER IS DECIDED, AND IT IS THE ONLY PLACE.
  # It is the slot's CURRENT position in slot_keys(), assigned at bind time
  # rather than stamped onto the frame when the file was read. A number written
  # at read time is correct only until a replicate is removed from the middle:
  # every slot after it moves up one, and a frame carrying the number it had on
  # upload would then disagree with its own row label, its rename map keys and
  # its color in the plot - silently, because nothing checks.
  #
  # Iterating over slot_keys() rather than over file_store() is also what keeps
  # the order stable: a list's insertion order is not the row order once a slot
  # has been removed and another added.
  replicate_cell_data <- reactive({
    keys <- slot_keys()
    fs   <- file_store()
    dfs  <- list()
    for (i in seq_along(keys)) {
      d <- fs[[keys[i]]]
      if (is.null(d)) next          # empty slot, or a file that was rejected
      d$Replicate <- i
      # The file's outlier record is read per file, by upstream_set(), and its
      # object by rep_set_object(); see standardize_rep_cells() for why neither
      # can survive the bind.
      d[[OUTLIER_TEST_COL]] <- NULL
      d[[OBJECT_COL]] <- NULL
      d[[REP_MEASURE_COL]] <- NULL
      dfs[[length(dfs) + 1L]] <- d
    }
    if (length(dfs) == 0) return(NULL)
    bind_rows(dfs)
  })

  # PREPROCESSING: collapse the per-cell values to one Mean per Replicate x
  # Group x Condition. This reconstructs the summary shape every downstream
  # reactive already expects, so the pipeline below is unchanged and the
  # replicate stays the statistical unit.
  #
  # UNFENCED. This is what the files hold, and what decides whether the DATA
  # changed - the reset above, the replicate list, the pairs the files carry.
  # The analysis reads the fenced copy, fence_result()$summary, through
  # pooled_data(); see the OUTLIER TEST section.
  replicate_data <- reactive({
    cells <- replicate_cell_data()
    if (is.null(cells)) return(NULL)
    collapse_to_replicate_summary(cells)
  })

  n_valid_reps <- reactive({
    rd <- replicate_data()
    if (is.null(rd)) return(0L)
    length(unique(rd$Replicate))
  })

  # The file each replicate position holds, as uploaded, "" for an empty or
  # rejected slot. A "Replicate <n> - " prefix (source_file_name()) is left off,
  # so a Source data folder uploaded back in matches. The settings file records
  # these, and a restore matches them with position_remap().
  replicate_file_names <- function() {
    keys <- slot_keys()
    fs   <- file_store()
    src  <- srv_env$source_files
    vapply(keys, function(k) {
      if (is.null(fs[[k]]) || is.null(src[[k]])) return("")
      sub("^Replicate [0-9]+ - ", "", basename(src[[k]]$name %||% ""))
    }, character(1), USE.NAMES = FALSE)
  }

  # THE INDIVIDUAL UNIT FIELD SHOWS WHAT BLANK MEANS: the noun the replicates
  # record. Only the placeholder is pushed, never the value, so nothing is
  # echoed back and the operator's text is never touched.
  observe({
    unit <- object_n_unit(rep_set_object(file_store()))
    updateTextInput(session, "n_count_cell_descriptor",
                    placeholder = if (nzchar(unit)) unit else "e.g. nuclei")
  })

  # --- Value-stable publication ------------------------------------------------
  #
  # Recompute when the source changes, but only PUBLISH - and therefore only
  # invalidate anything downstream - when the result actually differs.
  #
  # WHY A reactiveVal IS REQUIRED IN THE MIDDLE. A reactive invalidates its
  # dependents every time it re-executes, whatever it returns; only reactiveVal
  # skips invalidation on an unchanged value. pooled_data() fires on every
  # keystroke in a rename field, and these values are read by nearly every
  # renderer on the page, so without the reactiveVal one keystroke rebuilds
  # everything.
  #
  # WHY IT IS BUILT LIKE THIS. Each of these was three reactive contexts - a raw
  # reactive, an observer, and a reactive accessor - and there were five of them.
  # Each nested reactive costs roughly 30 stack frames of promise-domain and
  # stack-capture machinery, and the webR worker's stack size comes from the OS:
  # a deep enough chain killed R outright on macOS in the sibling app, which
  # presented as a broken file upload rather than as anything to do with depth.
  # `compute` is a plain function and the accessor returned is a plain function,
  # so only the observer is reactive. Reading the accessor still registers the
  # dependency in the caller, because it reads the reactiveVal.
  stable_value <- function(compute, empty = NULL, same = identical) {
    store <- reactiveVal(empty)
    observe({
      new_val <- compute()
      if (!same(new_val, isolate(store()))) store(new_val)
    })
    function() {
      val <- store()
      req(length(val) > 0)
      val
    }
  }

  # Set-valued variant: two orderings of the same names are not a change.
  stable_set <- function(compute) {
    stable_value(compute, empty = character(0), same = setequal)
  }

  # --- Replicate summary (appears on upload, before Run Analysis) ---
  pooled_summary <- stable_value(function() {
    pd <- req(pooled_data())
    if (nrow(pd) == 0) return(NULL)
    compute_replicate_summary(pd)
  })

  # DT rather than renderTable, matching the Measurement processing app.
  #
  # renderTable formats numbers through R's `digits` option, which this session
  # sets to 2 - so a mean of 0.00031 rendered as "0.00" and two conditions an
  # order of magnitude apart looked identical. Significant figures instead of
  # decimal places is the right rule for fluorescence intensities that span
  # several orders of magnitude between experiments: three of them, from
  # preview_signif() in the shared block.
  #
  # n IS A COUNT, AND IS EXEMPT FROM THAT RULE. Significant figures are right
  # for an intensity and wrong for a tally: the replicate summary rendered a
  # count of 2 as "2.0000", which reads as a measured quantity rather than a
  # number of replicates. Both call sites carry an n - rep_preview_table
  # selects it by name - so the exemption belongs here rather than at either.
  dt_table <- function(df, page = 10) {
    dt <- datatable(
      preview_signif(df, exempt = "n"),
      options  = list(pageLength = page, autoWidth = FALSE, dom = "tip"),
      rownames = FALSE,
      style    = "default",
      class    = "display compact"
    )
    if ("n" %in% names(df) && is.numeric(df$n)) {
      dt <- formatRound(dt, columns = "n", digits = 0)
    }
    dt
  }

  output$replicate_summary_ui <- renderUI({
    req(pooled_summary())
    DTOutput("replicate_summary_table")
  })

  output$replicate_summary_table <- renderDT({
    req(pooled_summary())
    dt_table(pooled_summary() |>
               select(-any_of(c("Median", "IQR", "Skewness"))))
  })

  # ===========================================================================
  # MISMATCH DETECTION
  # ===========================================================================
  # WHAT THE GROUND TRUTH IS. The reference is REPLICATE 1 - or, if slot 1 is
  # empty, the lowest-numbered replicate that has data. Every other replicate is
  # graded against the set of Group x Condition pairs the reference carries, and
  # the reference's own status line says so rather than reporting a verdict on
  # itself.
  #
  # THE REFERENCE IS READ FROM THE POOLED DATA, NOT FROM THE UPLOADED FILE, so
  # renaming or excluding something in replicate 1 MOVES the reference and
  # re-grades every other replicate against the new one. That is the point: the
  # mismatch this app creates is a rename applied to one replicate only, and a
  # reference taken from the raw CSV cannot see it.
  #
  # COMPARISON IS ON PAIRS, NOT ON THE TWO DIMENSIONS SEPARATELY, and that is
  # the fix. The old check asked two independent questions - does every
  # replicate have the same set of groups, and the same set of conditions - and
  # a replicate can answer yes to both while still missing a cell of the grid.
  # Three groups with two conditions each, against three groups where one of
  # them has only one condition: identical group sets, identical condition sets,
  # one missing pair. That pair is then summarised from one replicate instead of
  # two, its n is silently halved, and the old check reported nothing at all.
  #
  # EXCLUDING A LEVEL COUNTS AS A MISMATCH, because an excluded pair really is
  # absent from the pooled result and its n really is lower. Per-replicate
  # renaming and excluding are both deliberate - replicates legitimately arrive
  # with different folder names for the same condition, and a bad well
  # legitimately gets dropped - so this reports rather than forbids. But it must
  # report, because the failure is invisible in the figure: a bar carrying half
  # the n of the ones beside it, looking entirely normal.
  # ===========================================================================

  # Display-name Group x Condition pairs each replicate carries AFTER renames
  # and include filters. Keyed by replicate number as a character string, which
  # is what split() produces.
  rep_pair_sets <- reactive({
    rd <- replicate_data()
    if (is.null(rd) || nrow(rd) == 0) return(list())
    pd <- pooled_data()
    if (is.null(pd) || nrow(pd) == 0) return(list())
    lapply(split(pair_key(as.character(pd$Group), as.character(pd$Condition)),
                 as.integer(pd$Replicate)),
           function(x) sort(unique(x)))
  })

  # The same pairs BEFORE any rename or exclusion - what the files themselves
  # carry. Only used to tell a mismatch the operator created from one that
  # arrived in the CSVs, because the two have different remedies.
  #
  # A plain function, not a reactive: it is called from inside one, so reading
  # replicate_data() here registers the dependency in the caller, and it costs
  # one stack frame instead of the ~30 a nested reactive costs in the webR
  # worker.
  raw_pair_sets <- function() {
    rd <- replicate_data()
    if (is.null(rd) || nrow(rd) == 0) return(list())
    lapply(split(pair_key(as.character(rd$Group), as.character(rd$Condition)),
                 as.integer(rd$Replicate)),
           function(x) sort(unique(x)))
  }

  # Lowest replicate number that has data. NA when nothing is loaded.
  reference_rep <- reactive({
    sets <- rep_pair_sets()
    if (length(sets) == 0) return(NA_integer_)
    min(as.integer(names(sets)))
  })

  # Status line for one replicate's upload row: green when it is the reference
  # or agrees with it, red when it does not.
  pair_status_ui <- function(pos) {
    sets <- rep_pair_sets()
    mine <- sets[[as.character(pos)]]

    # It has a valid file but no pairs, which can only mean everything in it was
    # unchecked. Worth naming: the replicate is loaded and contributing nothing.
    if (is.null(mine) || length(mine) == 0) {
      return(status_span(
        STATUS_BAD,
        "✗ everything in this replicate is excluded"))
    }

    n_pair   <- length(mine)
    pair_txt <- paste0(n_pair, " group × condition pair",
                       if (n_pair != 1) "s" else "")

    # One replicate loaded: there is nothing for it to be consistent with yet.
    if (length(sets) < 2) {
      return(status_span(STATUS_OK, paste0("✓ ", pair_txt)))
    }

    ref <- reference_rep()
    if (pos == ref) {
      return(status_span(
        STATUS_OK,
        paste0("✓ ", pair_txt,
               ". The other replicates are checked against this one")))
    }

    ref_set <- sets[[as.character(ref)]]
    missing <- setdiff(ref_set, mine)
    extra   <- setdiff(mine, ref_set)

    # AGREEMENT IS REPORTED AS THE PAIR COUNT ALONE. It used to add ", matches
    # replicate 1", which says nothing the reference's own line does not already
    # say and cost a line of wrap on every healthy row. Green is the verdict;
    # only disagreement needs words.
    if (length(missing) == 0 && length(extra) == 0) {
      return(status_span(STATUS_OK, paste0("✓ ", pair_txt)))
    }

    # NAME THE PAIRS, do not just count them. A status line that says a
    # replicate differs sends the operator back to a rename panel with nothing
    # to look for; the pair that is missing IS the answer.
    parts <- character(0)
    if (length(missing) > 0) {
      parts <- c(parts, paste0("missing ", pair_labels(missing)))
    }
    if (length(extra) > 0) {
      parts <- c(parts, paste0("not in replicate ", ref, ": ",
                               pair_labels(extra)))
    }
    status_span(STATUS_BAD, paste0("✗ ", paste(parts, collapse = ", ")))
  }

  # The status line for one replicate row: how its group x condition pairs
  # compare with the reference replicate's. Every row holds a file that parsed;
  # a rejected file was named in the upload's notification and never got a row.
  slot_status_ui <- function(key) {
    pos <- match(key, slot_keys())
    if (is.na(pos)) return(NULL)                  # row is on its way out
    fs <- file_store()
    if (is.null(fs[[key]])) return(NULL)
    tagList(pair_status_ui(pos), kind_status_ui(key, fs), measure_status_ui(key, fs),
            converted_status_ui(key, fs))
  }

  # What a spreadsheet seems to have done to one replicate's names, against the
  # other replicates loaded (spreadsheet_converted(), shared block), as a
  # phrase; NULL when nothing is flagged. A replicate re-saved in a spreadsheet
  # has 1 where the others have 01, so its condition pools as a condition of
  # its own and the design stops pairing, with no error.
  converted_text_for <- function(key, fs, keys) {
    others <- setdiff(keys[vapply(keys, function(k) !is.null(fs[[k]]), logical(1))], key)
    if (is.null(fs[[key]]) || length(others) == 0) return(NULL)
    cols <- list(Group = c("group", "groups"), Condition = c("condition", "conditions"))
    said <- character(0)
    for (col in names(cols)) {
      said <- c(said, spreadsheet_converted_text(
        spreadsheet_converted(fs[[key]][[col]],
                              unlist(lapply(fs[others], `[[`, col))),
        cols[[col]]))
    }
    if (length(said) == 0) NULL else paste(said, collapse = ", and ")
  }

  # The row's flagged names, in amber, for as long as the set holds the files
  # that show it: the upload's notification goes, and this stays.
  converted_status_ui <- function(key, fs) {
    txt <- converted_text_for(key, fs, slot_keys())
    if (is.null(txt)) return(NULL)
    status_span(STATUS_WARN, paste0(" \u00b7 \u26a0 ", txt))
  }

  # The row's kind, in amber, ONLY while the set holds more than one: then every
  # row that records one says it, so a mixed pool stays visible after the
  # upload's notification has gone. A row recording none says nothing.
  kind_status_ui <- function(key, fs) {
    kinds <- rep_set_kinds(fs[slot_keys()])
    mine  <- rep_object(fs[[key]])
    if (length(kinds) < 2 || is.na(mine)) return(NULL)
    status_span(STATUS_WARN, paste0(" \u00b7 \u26a0 ", object_noun(mine, 2),
                                    ", in a pool of ",
                                    paste(vapply(kinds, object_noun, character(1), n = 2),
                                          collapse = " and ")))
  }

  # What the row's file measured, in the same way, only while the set holds more
  # than one measurement.
  measure_status_ui <- function(key, fs) {
    all <- unique(vapply(fs[slot_keys()], rep_measure, character(1)))
    if (length(all) < 2) return(NULL)
    status_span(STATUS_WARN, paste0(" \u00b7 \u26a0 measured \u201c",
                                    rep_measure(fs[[key]]), "\u201d"))
  }

  # Explanatory footer under the upload rows.
  #
  # The per-row status lines now name every offending replicate and every
  # offending pair, so this does NOT repeat them. It carries the one thing a
  # status line has no room for - what to DO about it - and the two cases have
  # different answers.
  output$mismatch_warning <- renderUI({
    sets <- rep_pair_sets()
    if (length(sets) < 2) return(NULL)

    ref     <- reference_rep()
    ref_set <- sets[[as.character(ref)]]
    others  <- setdiff(names(sets), as.character(ref))
    bad     <- others[!vapply(others,
                              function(nm) setequal(sets[[nm]], ref_set),
                              logical(1))]
    if (length(bad) == 0) return(NULL)

    # Did the FILES agree while the display pairs do not? Then this was
    # introduced here, by a rename or an exclusion, and not by the uploaded
    # data - which is worth saying, because the remedy is entirely different.
    raw      <- raw_pair_sets()
    raw_same <- length(raw) > 1 &&
      all(vapply(raw[-1], setequal, logical(1), raw[[1]]))

    tags$div(
      style = paste0(
        "background-color: #fcf8e3; border: 1px solid #faebcc; ",
        "border-radius: 4px; padding: 10px 15px; margin-bottom: 10px; ",
        "color: #8a6d3b; font-size: 0.9em; ",
        "max-height: 150px; overflow-y: auto; word-wrap: break-word; ",
        "max-width: 600px;"
      ),
      tags$strong(paste0("⚠ ", length(bad), " of ", length(sets),
                         " replicates differ from replicate ", ref)),
      tags$div(
        style = "margin-top: 4px;",
        paste0("The rows above say what each replicate has or lacks compared ",
               "with replicate ", ref)),
      tags$div(
        style = "margin-top: 6px; font-style: italic;",
        if (raw_same) {
          paste0("The files match, so a name or an exclusion was changed in only ",
                 "some replicates. Make the same change in every replicate")
        } else {
          "A condition in only some replicates has a lower n"
        }
      )
    )
  })


  # ===========================================================================
  # RENAME & INCLUDE SYSTEM
  # ===========================================================================
  # Per-replicate rename persistence. Each rename is stored in a reactiveVal
  # list keyed by "rep___rawname". When the user switches the replicate
  # viewer, the stores retain all values. The sync observers only write for
  # the currently viewed replicate, guarded against NULL inputs during the
  # brief window between a dropdown switch and the renderUI re-render.
  #
  # Overall include checkboxes provide a pooled-replicates toggle. A condition
  # is checked overall if ANY replicate still includes it. Toggling the
  # overall checkbox propagates to all per-replicate entries sharing that
  # display name.
  # ===========================================================================

  output$replicate_selector <- renderUI({
    req(replicate_data())
    reps    <- sort(unique(replicate_data()$Replicate))
    choices <- setNames(reps, paste0("Replicate ", reps))
    current <- isolate(input$view_replicate)
    selected <- if (!is.null(current) && as.integer(current) %in% reps) {
      current
    } else {
      reps[1]
    }
    div(
      style = "margin-bottom: 12px; max-width: 300px;",
      selectInput("view_replicate", "View replicate",
                  choices = choices, selected = selected, width = "100%")
    )
  })

  # --- Per-replicate preview (to the right of the selector) ---
  output$rep_preview_ui <- renderUI({
    req(pooled_data(), input$view_replicate)
    rep_id <- as.integer(input$view_replicate)
    tagList(
      h5(paste0("Replicate ", rep_id, " preview")),
      DTOutput("rep_preview_table")
    )
  })

  output$rep_preview_table <- renderDT({
    req(pooled_data(), input$view_replicate)
    rep_id <- as.integer(input$view_replicate)
    dt_table(pooled_data() |>
               filter(Replicate == rep_id) |>
               select(any_of(c("Group", "Condition", "Mean", "SD", "SEM", "n"))))
  })

  # ===========================================================================
  # PER-REPLICATE CONFIGURATION — STATE IS THE SOURCE OF TRUTH
  # ===========================================================================
  # The four maps hold what the rename/include controls MEAN:
  #
  #   cond_rename_map / group_rename_map    "rep___rawname" -> display name
  #   cond_include_map / group_include_map  "rep___rawname" -> include?
  #
  # The UI renders FROM them; the bridges below are the only readers of the
  # per-replicate inputs; a settings restore is a plain assignment plus a
  # ui_resync() bump. Nothing downstream reads a browser input any more.
  #
  # WHAT THIS REPLACES, AND WHY. There were eight observers here forming a
  # two-way binding: four read the inputs and wrote the maps, and four pushed
  # the maps back with update*Input. Four faults followed from that shape.
  #
  #   1. A bridge that copies the WHOLE input family on every run cannot tell
  #      "the operator set this" from "this still reads the old value because a
  #      re-render has not been applied yet". The second reading silently
  #      overwrote the first - which is what made settings restore unfixable
  #      without this rewrite.
  #   2. The push-back observers were redundant with the renderers, which
  #      already read the maps. Two writers for one piece of screen.
  #   3. The overall <-> per-replicate pair could ping-pong, and was held
  #      together by a setequal() "has my push come back yet?" comparison.
  #   4. The condition and group halves were copy-paste twins, and had already
  #      drifted: the renderers treated a rename of "" as a real name while the
  #      observers treated it as absent.
  #
  # Every dimension-specific behaviour now goes through ONE parameterised
  # implementation, so condition and group cannot disagree again.
  # ===========================================================================

  # --- Dimension helpers (plain functions: one stack frame, not thirty) ------

  map_key <- function(rep_id, raw) paste0(rep_id, "___", raw)

  rep_levels_for <- function(rd, dim, rep_id) {
    unique(rd[[dim]][rd$Replicate == as.integer(rep_id)])
  }

  # Display name for one raw level in one replicate. An empty rename is NOT a
  # name - it means "unset" - and falls back to the raw value.
  disp_of <- function(rename_map, rep_id, raw) {
    v <- rename_map[[map_key(rep_id, raw)]]
    if (is.null(v) || !nzchar(v)) raw else v
  }

  # Include flag for one raw level in one replicate. ABSENT MEANS INCLUDED:
  # the maps are sparse and only carry entries the operator has touched.
  inc_of <- function(include_map, rep_id, raw) {
    v <- include_map[[map_key(rep_id, raw)]]
    is.null(v) || isTRUE(v)
  }

  # Display names that at least one replicate still includes.
  included_displays <- function(rd, dim, rename_map, include_map, all_names) {
    if (length(all_names) == 0) return(character(0))
    keep <- vapply(all_names, function(disp) {
      for (r in unique(rd$Replicate)) {
        for (raw in rep_levels_for(rd, dim, r)) {
          if (identical(disp_of(rename_map, r, raw), disp) &&
              inc_of(include_map, r, raw)) {
            return(TRUE)
          }
        }
      }
      FALSE
    }, logical(1))
    all_names[keep]
  }

  # How many replicates each display name appears in, ignoring include state.
  # Drives the "(x3)" annotation beside the overall checkboxes.
  display_rep_counts <- function(rd, dim, rename_map, all_names) {
    counts <- setNames(integer(length(all_names)), all_names)
    for (r in unique(rd$Replicate)) {
      seen <- unique(vapply(rep_levels_for(rd, dim, r),
                            function(raw) disp_of(rename_map, r, raw),
                            character(1)))
      for (d in intersect(seen, all_names)) counts[[d]] <- counts[[d]] + 1L
    }
    counts
  }

  # Checkbox labels carrying the replicate count.
  count_labels <- function(all_names, counts) {
    lapply(all_names, function(name) {
      n <- counts[[name]]
      if (!is.na(n) && n > 1) {
        tags$span(name, tags$span(style = "color: #999;",
                                  paste0(" (×", n, ")")))
      } else {
        tags$span(name)
      }
    })
  }

  # --- UI -> state bridges ---------------------------------------------------
  # One observer per (dimension, kind), built from one implementation.
  #
  # Each reads every input in its family through input_news(), so it invalidates
  # when any of them changes and treats an unchanged value as silence. See
  # make_input_news() in the shared helper block for why that rule is the whole
  # correctness argument, and why guarding on a mid-restore flag is not.
  #
  # restore_step is consulted through isolate() - not as a dependency - to
  # discard a genuinely stale echo sent just before a settings file was loaded.
  # It is belt and braces, not the mechanism.

  # Keep a renamed condition's, or group's, place in the drag order.
  #
  # A NEW NAME TAKES THE SLOT OF THE NAME IT REPLACED. The drag list keeps the
  # names it knows and appends any it does not, so a renamed condition arrives
  # last, and the next run draws it there (measured: with DrugB dragged
  # first, renaming Ctrl to Vehicle turned DrugB, Ctrl, DrugA into DrugB, DrugA,
  # Vehicle). The Measurement processing app carries a rename only when the old name
  # is gone everywhere and the new one did not already exist. A rename entered
  # replicate by replicate never satisfies that, because by the time the old
  # name is gone the new one exists in the replicates renamed earlier. So this
  # traces raw levels instead:
  #   1. each raw level of the replicate on screen whose name changed from old
  #      to new puts new immediately after old, unless new is already in the
  #      order (a merge into an existing name keeps that name's slot)
  #   2. then any name that no replicate's raw level carries any more leaves
  # Vehicle lands beside Ctrl with the first replicate, and Ctrl leaves with the
  # last.
  #
  # Called by the rename bridge in the observer that writes the map, so the names
  # and the order never disagree for a flush. A settings restore assigns both
  # directly and never passes through here. An exclusion is not a rename: the
  # drag list drops an excluded name, and re-including it still appends it.
  carry_order <- function(order, before, after, rd, dim, rep_id) {
    if (is.null(order) || length(order) == 0) return(order)
    order <- as.character(order)
    for (raw in rep_levels_for(rd, dim, rep_id)) {
      old <- disp_of(before, rep_id, raw)
      new <- disp_of(after,  rep_id, raw)
      if (identical(old, new) || new %in% order) next
      pos <- match(old, order)
      if (!is.na(pos)) order <- append(order, new, after = pos)
    }
    carried <- unlist(lapply(unique(rd$Replicate), function(r) {
      vapply(rep_levels_for(rd, dim, r),
             function(raw) disp_of(after, r, raw), character(1))
    }), use.names = FALSE)
    order[order %in% carried]
  }

  bind_rep_inputs <- function(dim, prefix, store, coerce, order_store = NULL,
                              ticks = FALSE) {
    observe({
      rep_id <- req(input$view_replicate)
      rd     <- req(replicate_data())
      raws   <- rep_levels_for(rd, dim, rep_id)
      before <- isolate(store())
      cur    <- before
      news   <- FALSE
      for (i in seq_along(raws)) {
        v <- input_news(paste0(prefix, rep_id, "_", i))
        if (is.null(v)) next
        cur[[map_key(rep_id, raws[i])]] <- coerce(v, raws[i])
        news <- TRUE
      }
      if (!news || isolate(restore_step()) != "idle") return()
      if (!is.null(order_store)) {
        order_store(carry_order(isolate(order_store()), before, cur, rd, dim,
                                rep_id))
      }
      store(cur)
      # The overall boxes show whether any replicate still has a name in
      if (ticks && any(vapply(raws, function(x) {
        !identical(inc_of(before, rep_id, x), inc_of(cur, rep_id, x))
      }, logical(1)))) overall_resync(isolate(overall_resync()) + 1L)
    })
  }

  # A cleared rename field falls back to the raw name rather than storing "".
  # The spaces around it go: "Drug " would be another condition that looks the same.
  keep_name <- function(v, raw) {
    v <- trimws(v)
    if (nzchar(v)) v else raw
  }
  keep_flag <- function(v, raw) isTRUE(v)

  bind_rep_inputs("Condition", "cond_",          cond_rename_map,   keep_name,
                  order_store = stored_cond_order)
  bind_rep_inputs("Group",     "group_",         group_rename_map,  keep_name,
                  order_store = stored_group_order)
  bind_rep_inputs("Condition", "include_",       cond_include_map,  keep_flag, ticks = TRUE)
  bind_rep_inputs("Group",     "group_include_", group_include_map, keep_flag, ticks = TRUE)

  # --- Overall checkbox groups -> every replicate ----------------------------
  #
  # input_news() CANNOT SERVE A checkboxGroupInput. Shiny reports "nothing
  # checked" as NULL, which input_news() correctly reads as "no information" -
  # but here emptiness IS information: it is how an operator excludes the last
  # condition. NULL is normalised to character(0) before the change test, with
  # the shadow kept locally rather than bending the shared helper.
  #
  # The first sighting only establishes the baseline. Without that, the empty
  # value seen before the group has rendered would read as "the operator
  # unchecked everything" and exclude the entire dataset on load.
  overall_seen <- new.env(parent = emptyenv())

  bind_overall <- function(input_id, dim, rename_store, include_store, all_fn) {
    observe({
      raw_v   <- input[[input_id]]            # read first: registers the dep
      checked <- if (is.null(raw_v)) character(0) else as.character(raw_v)
      rd      <- isolate(replicate_data())
      req(rd)

      old <- if (exists(input_id, envir = overall_seen, inherits = FALSE)) {
        get(input_id, envir = overall_seen, inherits = FALSE)
      } else NULL
      assign(input_id, checked, envir = overall_seen)
      if (is.null(old)) return()                       # baseline only
      if (setequal(old, checked)) return()             # unchanged is silence
      if (isolate(restore_step()) != "idle") return()

      cm  <- isolate(rename_store())
      im  <- isolate(include_store())
      all <- isolate(all_fn())

      # SECOND GUARD, AND IT IS NOT A POLLING GATE. If the boxes already agree
      # with what state implies, this is the renderer's own output coming back
      # after a rename changed the display names - not an operator action. One
      # comparison, once, with nothing waiting on it.
      if (setequal(checked, included_displays(rd, dim, cm, im, all))) return()

      # ONLY THE NAMES CLICKED. Setting every name from the boxes put a condition
      # left out of one replicate back into it, because its box here is ticked
      # while any replicate still has it.
      clicked <- union(setdiff(old, checked), setdiff(checked, old))
      new_im  <- im
      changed <- FALSE
      for (r in unique(rd$Replicate)) {
        for (raw in rep_levels_for(rd, dim, r)) {
          key  <- map_key(r, raw)
          if (!disp_of(cm, r, raw) %in% clicked) next
          want <- disp_of(cm, r, raw) %in% checked
          if (!identical(want, inc_of(im, r, raw))) {
            new_im[[key]] <- want
            changed <- TRUE
          }
        }
      }
      if (changed) {
        include_store(new_im)
        rep_resync(isolate(rep_resync()) + 1L)
      }
    })
  }

  # WRAPPED IN A CLOSURE, NOT PASSED DIRECTLY. all_display_conditions() and
  # all_display_groups() are defined further down the server body, and an
  # argument is evaluated where the call is written - passing the symbol here
  # would fail at server start with "object not found". A closure body is not
  # evaluated until it is called, by which time both exist.
  bind_overall("overall_include", "Condition",
               cond_rename_map, cond_include_map,
               function() all_display_conditions())
  bind_overall("overall_include_groups", "Group",
               group_rename_map, group_include_map,
               function() all_display_groups())

  # --- State -> UI -----------------------------------------------------------
  #
  # THE FOUR update*Input PUSH-BACK OBSERVERS THAT STOOD HERE ARE GONE. These
  # renderers already read the maps, so the pushes were a second writer for the
  # same pixels, and they were the half of the two-way binding that made a
  # restore unverifiable.
  #
  # State is read through isolate() so typing in a rename field does not rebuild
  # the panel under the cursor mid-keystroke. That is also why ui_resync() is
  # read reactively: a restore that changes only names invalidates nothing here,
  # and the DOM would keep the old values while state held the new ones - at
  # which point the next input event writes the stale value back over the
  # restore. Bumping the nonce forces the panel to re-render FROM state.

  rep_config_rows <- function(dim, prefix_inc, prefix_name, include_map,
                              rename_map, rep_id, raws) {
    lapply(seq_along(raws), function(i) {
      raw <- raws[i]
      div(class = "condition-row",
          div(class = "condition-left",
              div(style = "margin-right: 5px; padding-top: 8px;",
                  checkboxInput(paste0(prefix_inc, rep_id, "_", i),
                                label = NULL,
                                value = inc_of(include_map, rep_id, raw),
                                width = "auto")),
              div(class = "condition-label",
                  textInput(paste0(prefix_name, rep_id, "_", i), NULL,
                            value = disp_of(rename_map, rep_id, raw),
                            placeholder = raw, width = "250px"))
          )
      )
    })
  }

  output$group_rename_ui <- renderUI({
    req(replicate_data(), input$view_replicate)
    ui_resync()
    rep_resync()
    rep_id <- input$view_replicate
    rd     <- replicate_data()
    div(
      span(class = "section-header", "Replicate groups"),
      rep_config_rows("Group", "group_include_", "group_",
                      isolate(group_include_map()), isolate(group_rename_map()),
                      rep_id, rep_levels_for(rd, "Group", rep_id))
    )
  })

  output$Condition_Inputs <- renderUI({
    req(replicate_data(), input$view_replicate)
    ui_resync()
    rep_resync()
    rep_id <- input$view_replicate
    rd     <- replicate_data()
    div(
      span(class = "section-header", "Replicate conditions"),
      rep_config_rows("Condition", "include_", "cond_",
                      isolate(cond_include_map()), isolate(cond_rename_map()),
                      rep_id, rep_levels_for(rd, "Condition", rep_id))
    )
  })

  # Overall checkbox groups. Both render entirely from state, including which
  # boxes are ticked, so nothing has to be pushed to them.
  overall_panel <- function(input_id, header, dim, all_names,
                            rename_map, include_map, rd) {
    div(class = "overall-section",
      span(class = "section-header", header),
      checkboxGroupInput(
        input_id, label = NULL,
        choiceNames  = count_labels(all_names,
                                    display_rep_counts(rd, dim, rename_map,
                                                       all_names)),
        choiceValues = all_names,
        selected     = included_displays(rd, dim, rename_map, include_map,
                                         all_names))
    )
  }

  output$overall_include_ui <- renderUI({
    all_conds <- req(all_display_conditions())
    ui_resync()
    overall_resync()
    overall_panel("overall_include", "Overall conditions", "Condition",
                  all_conds, isolate(cond_rename_map()),
                  isolate(cond_include_map()), isolate(replicate_data()))
  })

  output$overall_include_groups_ui <- renderUI({
    all_grps <- req(all_display_groups())
    ui_resync()
    overall_resync()
    overall_panel("overall_include_groups", "Overall groups", "Group",
                  all_grps, isolate(group_rename_map()),
                  isolate(group_include_map()), isolate(replicate_data()))
  })


  # ===========================================================================
  # OUTLIER TEST
  # ===========================================================================
  # The fence, when it may run, and what the last run did. The rules and the
  # decision table are at classify_outlier_set(); this is the wiring.
  #
  #   file_store -> upstream_set()            what each file says was done to it
  #   upstream_set + outlier_fence -> outlier_plan()    what the next run applies
  #   replicate_cell_data + renames/includes + outlier_plan -> fence_result()
  #     -> pooled_data / pooled_cell_data -> [Run Analysis] -> run_outlier
  #
  # THE CHOICE APPLIES AT RUN ANALYSIS, as the statistics do, and not live as
  # in Measurement processing. The statistics run only at Run Analysis, on the
  # snapshot, so a fence that moved the plot live would put brackets on a
  # figure drawn from data they were not computed on.
  # ===========================================================================

  # What each loaded replicate says was done to it upstream, classified. Keyed
  # by position, the same replicate number replicate_cell_data() assigns.
  upstream_set <- reactive({
    keys <- slot_keys()
    fs   <- file_store()
    reps <- list()
    for (i in seq_along(keys)) {
      d <- fs[[keys[i]]]
      if (is.null(d)) next
      reps[[length(reps) + 1L]] <- list(
        rep    = i,
        marker = parse_outlier_test(d[[OUTLIER_TEST_COL]]))
    }
    classify_outlier_set(reps)
  })

  # What the next run applies: the operator's fence where the set allows it,
  # and "disabled" everywhere else. A plain function; its reads subscribe the
  # caller.
  #
  # THE RULES ARE ENFORCED HERE, NOT ONLY IN THE PANEL. The panel offers only
  # what is allowed, but a settings restore, or a set that changed under a
  # chosen fence, can leave outlier_fence() holding something that is not, and
  # the run must not apply it.
  outlier_plan <- function() {
    set     <- upstream_set()
    fence   <- outlier_fence()
    allowed <- switch(set$mode,
      free     = fence,
      complete = if (identical(fence, set$lock)) fence else "disabled",
      "disabled")
    list(fence   = allowed,
         targets = if (identical(allowed, "disabled")) integer(0) else set$targets)
  }

  # The next run's data: the uploaded cells with the per-replicate renames and
  # include filters applied, then the outlier test, then one mean per
  # Replicate x Group x Condition.
  #
  # IN THAT ORDER, AND EACH STEP IS LOAD-BEARING.
  #   renames first - the means are taken over DISPLAY names, so two
  #     conditions of one replicate renamed to one name pool their cells into
  #     one replicate mean and count once (see pool_replicates()).
  #   includes first - an excluded condition is never fenced, so the count
  #     and the Outliers CSV hold only cells that would have been analysed.
  #   fence before the means - it removes cells, not replicates.
  # The fence therefore classifies a merged condition as one, as Measurement
  # processing does. It also recomputes on a rename, which costs one pass over
  # the cells, and pooled_cell_data() made that pass on every rename anyway.
  #
  # ONE REACTIVE WHERE replicate_data() STOOD, not a layer under it, so
  # pooled_data -> fence_result -> replicate_cell_data is no deeper than the
  # pooled_data -> replicate_data -> replicate_cell_data chain. Each
  # nested reactive costs roughly thirty frames of the webR worker's stack
  # (Shiny rulebook). replicate_data() stays, unfenced and unrenamed, for what
  # needs the files as uploaded.
  fence_result <- reactive({
    cells <- replicate_cell_data()
    if (is.null(cells)) return(NULL)
    pooled <- pool_replicates(cells, cond_rename_map(), group_rename_map(),
                              cond_include_map(), group_include_map())
    plan <- outlier_plan()
    res  <- fence_replicates(pooled, plan$fence, plan$targets)
    list(cells    = res$filtered,
         summary  = collapse_to_replicate_summary(res$filtered),
         outliers = res$outliers,
         fence    = plan$fence,
         targets  = plan$targets)
  })

  # Record what the fence did, for the count, the Download gate and the
  # export. Called by Run Analysis and by the settings restore's run, in the
  # observer that took the snapshot, so it describes the same moment.
  #
  # The removed cells already carry the renames and include filters, because
  # fence_result() applies those first: the count and the Outliers CSV name
  # only cells that would otherwise have been analysed, under the figure's
  # names.
  record_outlier_run <- function() {
    isolate({
      fr  <- fence_result()
      out <- fr$outliers
      if (!is.null(out) && nrow(out) == 0) out <- NULL
      run_outlier(list(
        fence     = fr$fence %||% "disabled",
        targets   = fr$targets %||% integer(0),
        outliers  = out,
        n_removed = if (is.null(out)) 0L else nrow(out)))
    })
  }

  # An upload, a replacement or a removal clears the choice, as it does in
  # Measurement processing: a fence chosen for one set of files is not a
  # decision about the next, and the set's rules may have changed with it. The
  # nonce re-renders the panel from the cleared state; without it the select
  # could go on showing the old fence over a state that no longer holds it.
  observeEvent(file_store(), {
    outlier_fence("disabled")
    outlier_resync(isolate(outlier_resync()) + 1L)
  }, ignoreInit = TRUE)

  # --- The one reader of input$outlier_cutoff --------------------------------
  # News only, never mid-restore, and above the run's priority, for the reasons
  # bind_stat_input() gives: a change and a Run Analysis click that reach R in
  # one flush must be in state before the run reads it.
  observe({
    v <- input_news("outlier_cutoff")
    if (is.null(v) || isolate(restore_step()) != "idle") return()
    if (!v %in% OUTLIER_FENCE_CHOICES) return()
    if (!identical(v, isolate(outlier_fence()))) outlier_fence(v)
  }, priority = 10)

  # --- The panel: the choice the set allows, and why ---------------------------
  #
  # THE SELECT RENDERS FROM STATE, through isolate(), with the two nonces for
  # the two ways state changes behind it: a restore (ui_resync) and a new
  # upload (outlier_resync). Built with a fixed default, a restored fence would
  # be sent back as Disabled and lost (Shiny rulebook, the selectInput entry).
  output$outlier_panel <- renderUI({
    set <- upstream_set()
    ui_resync()
    outlier_resync()
    fence <- isolate(outlier_fence())

    choices <- switch(set$mode,
      free     = OUTLIER_FENCE_CHOICES,
      complete = OUTLIER_FENCE_CHOICES[OUTLIER_FENCE_CHOICES %in%
                                         c("disabled", set$lock)],
      NULL)

    tagList(
      if (!is.null(choices)) {
        div(class = "stat-sentence",
          span(class = "stat-label", "Cutoff"),
          selectInput("outlier_cutoff", NULL, choices = choices,
                      selected = if (fence %in% choices) fence else "disabled",
                      width = "260px"))
      },
      outlier_set_note(set)
    )
  })

  # What the last run's fence removed. Red, like the count in Measurement
  # processing, because it is the one number here that changes published
  # values. It describes the LAST run, so it says so: the select above it
  # describes the next one.
  output$outlier_info <- renderUI({
    if (!isTRUE(analysis_complete())) return(NULL)
    run <- run_outlier()
    if (is.null(run) || identical(run$fence, "disabled")) return(NULL)
    n <- run$n_removed
    tags$p(
      style = paste0("color: #d9534f; font-weight: bold; font-size: 0.85em; ",
                     "margin-top: 4px;"),
      paste0("Last run: ", n, " outlier", if (n != 1) "s" else "",
             " removed, ", run$fence, " fence on ",
             replicate_list_text(run$targets)),
      if (n > 0) tags$span(style = "font-weight: normal; font-style: italic;",
                           " (download results to view)")
    )
  })

  # Why Download is unavailable, or NULL when it is not. Read by the button and
  # by the handler: a download is an ordinary GET, so the button alone is not a
  # gate (see download_ui).
  #
  # BLOCKED: the loaded set mixes replicates filtered by different tests, and
  # nothing here can even them out. COMPLETE: some replicates were fenced
  # upstream and the rest are not fenced yet, which is the same mix until a run
  # applies the fence to them.
  #
  # OUT OF DATE: the zip's settings file is written from state and its tables
  # from the last run, so while the two differ it would not reproduce its own
  # figure.
  download_block <- function() {
    if (isTRUE(run_stale())) return("Run analysis to download")
    set <- upstream_set()
    if (identical(set$mode, "blocked")) {
      return("The replicates had different outlier tests. See Outlier test")
    }
    if (identical(set$mode, "complete")) {
      run <- run_outlier()
      if (is.null(run) || !identical(run$fence, set$lock) ||
          !setequal(run$targets, set$targets)) {
        return(paste0("Run analysis with the ", set$lock, " fence on ",
                      replicate_list_text(set$targets), " to download"))
      }
    }
    NULL
  }

  # Assign the fence a settings file carries, before the restore's own run
  # applies it. A fence the loaded set does not allow is not assigned, and the
  # operator is told why rather than finding it silently gone. A block that is
  # not a list is treated as absent: $ on anything else in a hand-edited file
  # is an error, and it would stop the whole restore rather than this part.
  restore_outlier_test <- function(ps) {
    ot    <- if (is.list(ps$outlier_test)) ps$outlier_test else NULL
    saved <- as.character(ot$fence %||% "disabled")
    if (length(saved) != 1L || !saved %in% OUTLIER_FENCE_CHOICES) {
      saved <- "disabled"
    }
    set     <- isolate(upstream_set())
    allowed <- switch(set$mode,
      free     = OUTLIER_FENCE_CHOICES,
      complete = c("disabled", set$lock),
      "disabled")
    if (!saved %in% allowed) {
      showNotification(
        paste0("The saved outlier test (", saved, " fence) was not applied: ",
               switch(set$mode,
                 complete = paste0("only the ", set$lock, " fence can complete ",
                                   "this set."),
                 refused  = "every replicate was already fenced.",
                 "the replicates were filtered by different outlier tests.")),
        type = "warning", duration = 12)
      saved <- "disabled"
    }
    outlier_fence(saved)
  }


  # ===========================================================================
  # POOLED DATA & ANALYSIS
  # ===========================================================================
  # pooled_data() is the central reactive: the per-replicate means after the
  # renames, the include/exclude filters and the outlier test, all applied in
  # fence_result(). Everything downstream (sortables, analysis, plot) reads
  # from it.
  #
  # Dedup patterns: pooled_conditions/groups and all_display_conditions/groups
  # use the .raw → .store → observe → public pattern so downstream reactives
  # only re-fire when the actual set of names changes, not on every lazy
  # population of the rename map during view switches.
  # ===========================================================================

  #
  # BOTH ARE READ FROM fence_result(), which applies the renames, the include
  # filters and the outlier test chosen for the next run, in that order. So the
  # next run is in everything that describes it - the replicate summary, the
  # per-replicate preview, the statistics readouts - and Run Analysis
  # snapshots it with no step of its own. With no fence and nothing renamed or
  # excluded, it IS the uploaded data. The fence never removes every measured
  # value of a pair (the one nearest the median always survives), so the
  # mismatch check reads the same pairs either way; only a pair with no
  # measured value at all, every row NA, leaves under a fence (see
  # compute_outlier_filter()).
  pooled_data <- reactive({
    req(fence_result())$summary
  })

  # Per-cell counterpart of pooled_data. Feeds the beeswarm/box/violin/SuperPlot
  # layers, so a cell the fence removed leaves the cloud as well as the mean.
  pooled_cell_data <- reactive({
    fr <- fence_result()
    if (is.null(fr) || is.null(fr$cells) || nrow(fr$cells) == 0) return(NULL)
    fr$cells
  })

  # --- Pooled conditions/groups ---
  pooled_conditions <- stable_set(function() {
    unique(req(pooled_data())$Condition)
  })

  pooled_groups <- stable_set(function() {
    unique(req(pooled_data())$Group)
  })

  # --- All display names (ignoring the include filter; for the Overall UI) ---
  # Every raw level in every replicate, mapped through the rename map. Both
  # dimensions go through one implementation. disp_of() is the same helper the
  # panels render with,
  # so a name cannot mean one thing in the checkbox list and another in
  # the rename field.
  all_displays_for <- function(dim, rename_map) {
    rd <- req(replicate_data())
    cm <- rename_map()
    unique(unlist(lapply(unique(rd$Replicate), function(r) {
      vapply(rep_levels_for(rd, dim, r),
             function(raw) disp_of(cm, r, raw), character(1))
    }), use.names = FALSE))
  }

  all_display_conditions <- stable_set(function() {
    all_displays_for("Condition", cond_rename_map)
  })

  all_display_groups <- stable_set(function() {
    all_displays_for("Group", group_rename_map)
  })

  # --- Analysis trigger ---
  # Run Analysis snapshots pooled_data() and sets the analysis gate, then runs
  # the statistics on that snapshot (run_statistics(), in the STATISTICS
  # section). Post-analysis, only sortable reorder (factor-level changes)
  # updates the plot in real time. Renames, includes and statistics settings
  # take effect at the next run.
  #
  # The gate is set before the statistics run, so nothing the statistics do can
  # keep the plot from appearing.

  observeEvent(input$run_analysis, {
    if (NROW(pooled_data()) == 0) {
      showNotification("Every condition is left out, so there is nothing to analyze",
                       type = "warning", duration = 8)
      return()
    }
    analyzed_snapshot(pooled_data())
    analyzed_cell_snapshot(pooled_cell_data())
    record_outlier_run()
    analysis_complete(TRUE)
    run_statistics()
    last_run_inputs(tryCatch(isolate(run_inputs()), error = function(e) NULL))
  })

  # --- Is the display out of date? --------------------------------------------
  #
  # Run Analysis is the one place the analysis runs, so after a run an edit can
  # leave the figure, the test results and the brackets describing settings no
  # longer in force, with nothing on screen to say so. This is what the button
  # says instead, and what holds Download back: a download in that window wrote
  # a summary, a means file and a settings file that described three different
  # analyses (measured, Statistics before Run Analysis plan, 4).
  #
  # WHAT COUNTS IS WHAT A RUN READS: each replicate's condition and group names
  # and include ticks, the statistics spec the run would use, and the fence the
  # run would apply. The drag orders, the plot and bracket styling, the export
  # settings and the title are applied live, so the display never disagrees
  # with them, and comparing one would light the button for a change already on
  # screen. Pairing, normality and Show all tests count only through the test
  # they select (stats_spec()).
  #
  # CANONICAL, NOT RAW STATE. The rename and include maps are sparse: an absent
  # key, a key holding the raw name and a key holding "" all mean the raw name,
  # and an absent include key means included. A restore assigns the maps from
  # the file and the bridges write a key for every field the browser reports,
  # so identical() on the maps would light the button with nothing changed.
  # Every (replicate, raw level) pair is resolved through disp_of() and
  # inc_of() instead, in sorted order.
  #
  # The pairs are kept, with replicate and raw name, because display_levels()
  # reads the last run's copy to place a name renamed since.
  #
  # A plain function, read inside the one observer below.
  run_inputs <- function() {
    rd <- replicate_data()
    if (is.null(rd) || nrow(rd) == 0) return(NULL)
    reps <- sort(unique(as.integer(rd$Replicate)))
    pairs <- function(dim, rename_map, include_map) {
      rm <- rename_map()
      im <- include_map()
      rows <- lapply(reps, function(r) {
        raws <- sort(as.character(rep_levels_for(rd, dim, r)))
        list(rep = rep(r, length(raws)), raw = raws,
             display = vapply(raws, function(x) disp_of(rm, r, x), character(1),
                              USE.NAMES = FALSE),
             include = vapply(raws, function(x) inc_of(im, r, x), logical(1),
                              USE.NAMES = FALSE))
      })
      list(rep     = unlist(lapply(rows, `[[`, "rep")),
           raw     = unlist(lapply(rows, `[[`, "raw")),
           display = unlist(lapply(rows, `[[`, "display")),
           include = unlist(lapply(rows, `[[`, "include")))
    }
    plan <- outlier_plan()
    list(
      condition = pairs("Condition", cond_rename_map, cond_include_map),
      group     = pairs("Group", group_rename_map, group_include_map),
      stats     = stats_spec(),
      fence     = list(fence = plan$fence, targets = sort(as.integer(plan$targets)))
    )
  }

  # THE ONE WRITER OF run_stale. The && short-circuits, so before a run this
  # reads nothing. The run takes its snapshot, runs its statistics and copies
  # run_inputs() in one observer, so the copy describes exactly the state the
  # run read. An edit that reaches R in the same flush but after the click
  # lights the button, which errs safe: one more click clears it.
  observe({
    run_stale(isTRUE(analysis_complete()) &&
                !identical(last_run_inputs(), run_inputs()))
  })

  # A reactiveVal re-fires an observer only when its value changes, so the
  # button hears about a flip and nothing else. A class toggle in the page, as
  # in Measurement processing, so no re-render can lose the state.
  observeEvent(run_stale(), {
    session$sendCustomMessage("update_run_btn", list(stale = run_stale()))
  })

  # Reconcile a stored drag order against the names that actually exist now.
  #
  # THIS IS WHAT STOPS RENAMED ROWS SILENTLY DISAPPEARING, and it is the reason
  # the two callers below do not level against a raw sortable value.
  #
  # The sortable publishes DISPLAY names. Renaming a condition therefore
  # invalidates the stored order until the drag list re-renders and republishes,
  # and there is a flush in between. Levelling a factor against an order that
  # names conditions which no longer exist maps every renamed row to NA - and
  # NA rows do not error, they VANISH. Out of the plot, out of the summary, out
  # of the statistics, out of the exported CSV, with no message anywhere. The
  # same defect was found and fixed in the Measurement processing app; see
  # effective_cond_levels() there and section 3 of the settings-restore handoff.
  #
  # A plain function, not a reactive: it is called from inside reactives, so
  # reading input$ here registers the dependency in the caller, and it costs one
  # stack frame instead of the ~30 a nested reactive costs in the webR worker.
  reconcile_levels <- function(order, present) {
    present <- as.character(present)
    if (is.null(order) || length(order) == 0) return(present)
    kept <- intersect(as.character(order), present)
    c(kept, setdiff(present, kept))
  }

  # THE ORDER IS READ FROM STATE, NEVER FROM THE DRAG LISTS' INPUTS. The lists
  # are on screen from upload (in the Replicates section), so
  # their inputs exist before any run and before any restore. Read first, as
  # they were while the lists appeared only after a run, the order already on
  # screen beat an order a settings file had just assigned: the restore's run,
  # its statistics and its figure all used the list's old order. The bridges
  # below copy every drag into state, so a drag still redraws at once.
  effective_cond_levels <- function() {
    reconcile_levels(stored_cond_order(), pooled_conditions())
  }

  effective_group_levels <- function() {
    reconcile_levels(stored_group_order(), pooled_groups())
  }

  # The levels to draw a past run's names in: the run's own names, ordered by
  # the live drag order.
  #
  # NOT THE LIVE NAMES. Levelled against effective_*_levels(), which are the
  # names the NEXT run would produce, a condition renamed in every replicate
  # since the run turned its rows NA and left the figure, an excluded one did
  # the same, and a renamed group lost its fill, all before anyone clicked Run
  # analysis. The run's names
  # are every name the snapshot holds, so nothing becomes NA. A name the live
  # order no longer carries is placed where its (replicate, raw level) pairs sit
  # now under their new names, read from the last run's run_inputs() and the
  # live maps (order_run_levels(), shared block); anything still unplaceable
  # goes last, in the run's order. With nothing edited since the run, the run's
  # names are the live ones and the result is the live order exactly.
  #
  #   dim   "Condition" or "Group"
  #   vals  the snapshot's column
  display_levels <- function(dim, vals) {
    present <- unique(as.character(vals))
    is_cond <- identical(dim, "Condition")
    live    <- if (is_cond) effective_cond_levels() else effective_group_levels()
    last    <- last_run_inputs()[[if (is_cond) "condition" else "group"]]
    if (is.null(last)) return(order_run_levels(present, live, list()))
    rm <- if (is_cond) cond_rename_map() else group_rename_map()
    now <- lapply(present, function(n) {
      k <- which(last$display == n)
      unique(vapply(k, function(i) disp_of(rm, last$rep[i], last$raw[i]),
                    character(1)))
    })
    names(now) <- present
    order_run_levels(present, live, now)
  }

  # Reads from analyzed_snapshot (frozen at Run Analysis time) and applies
  # factor levels from the drag order in state, so dragging to reorder updates
  # the plot immediately without re-running analysis.
  analyzed_data <- reactive({
    snapshot <- req(analyzed_snapshot())

    cond_levels <- display_levels("Condition", snapshot$Condition)
    grp_levels  <- display_levels("Group", snapshot$Group)

    snapshot |>
      mutate(
        Condition = factor(Condition, levels = cond_levels),
        Group     = factor(Group, levels = grp_levels)
      ) |>
      arrange(Group, Condition, Replicate)
  })

  # Per-cell analyzed data: same factor levels as analyzed_data(), frozen at
  # Run Analysis. Replicate is a factor (sorted) so color/shape coding is stable
  # and shared between the swarm and the replicate-mean markers. Feeds the
  # beeswarm/box/violin/SuperPlot layers.
  analyzed_cell_data <- reactive({
    snapshot <- analyzed_cell_snapshot()
    if (is.null(snapshot) || nrow(snapshot) == 0) return(NULL)

    # Must resolve levels IDENTICALLY to analyzed_data() above. These two frames
    # are drawn on the same axes - replicate means over a per-cell cloud - so
    # any divergence here puts the swarm under the wrong bar. So the levels are
    # the means snapshot's, the same call analyzed_data() makes.
    means       <- req(analyzed_snapshot())
    cond_levels <- display_levels("Condition", means$Condition)
    grp_levels  <- display_levels("Group", means$Group)

    snapshot |>
      mutate(
        Condition = factor(Condition, levels = cond_levels),
        Group     = factor(Group, levels = grp_levels),
        Replicate = factor(Replicate, levels = sort(unique(Replicate)))
      ) |>
      arrange(Group, Condition, Replicate)
  })

  # --- Sortables ---
  #
  # RENDERED FROM STATE, AND RE-RENDERED WHEN STATE CHANGES BEHIND THEM. The
  # stored order is read through isolate() so that a drag does not rebuild the
  # list under the operator's cursor. So a restore, which assigns an order
  # without changing any name, would invalidate nothing and leave the list
  # showing the old order, and the next drag would publish that old order back
  # over the restore. ui_resync() is what re-renders them: the restore bumps
  # it, and so does the reset that clears the order when the data changes.
  #
  # The bridges ignore the lists while a restore is in progress, as Measurement
  # processing's does: the restore has already assigned the order the rebuilt
  # list is about to publish.
  output$condition_order <- renderUI({
    pc <- pooled_conditions()
    req(pc)
    ui_resync()

    current_order <- isolate(stored_cond_order())
    if (!is.null(current_order)) {
      kept   <- intersect(current_order, pc)
      added  <- setdiff(pc, current_order)
      ordered_names <- c(kept, added)
    } else {
      ordered_names <- pc
    }

    label_list <- as.list(ordered_names)
    names(label_list) <- ordered_names

    div(rank_list(
      text     = "Drag to reorder conditions:",
      labels   = label_list,
      input_id = "condition_levels"
    ))
  })

  observeEvent(input$condition_levels, {
    if (isolate(restore_step()) != "idle") return()
    stored_cond_order(input$condition_levels)
  })

  output$group_order <- renderUI({
    pg <- pooled_groups()
    req(pg)
    ui_resync()

    current_order <- isolate(stored_group_order())
    if (!is.null(current_order)) {
      kept   <- intersect(current_order, pg)
      added  <- setdiff(pg, current_order)
      ordered_names <- c(kept, added)
    } else {
      ordered_names <- pg
    }

    label_list <- as.list(ordered_names)
    names(label_list) <- ordered_names

    div(rank_list(
      text     = "Drag to reorder groups:",
      labels   = label_list,
      input_id = "group_levels"
    ))
  })

  observeEvent(input$group_levels, {
    if (isolate(restore_step()) != "idle") return()
    stored_group_order(input$group_levels)
  })

  # --- Transformed data & summary ---
  #
  # transformed_data() IS analyzed_data(), and it is a plain function rather
  # than a reactive because there is nothing for it to do. It stood as a
  # `reactive({ req(analyzed_data()); analyzed_data() })` passthrough left over
  # from the sibling app's math-operations stage, which this app deliberately
  # does not have (see KEY DESIGN DECISIONS at the top of this file). An empty
  # reactive is not free: it is a whole extra promise-domain context, ~30 stack
  # frames, on the path every plot and export takes.
  #
  # Kept as a named indirection rather than deleted so the two apps' pipelines
  # still read the same way, and so the several call sites do not all have to
  # change to say something else.
  transformed_data <- function() {
    req(analyzed_data())
  }

  # NO FILTER BY THE LIVE NAMES. One stood here, keeping only the conditions
  # pooled_conditions() held, and one in summary_plot_obj(): they removed the
  # rows the live levelling had turned NA. display_levels() gives every row of
  # the run a real level, so all such a filter could do now is drop a condition
  # the run produced, such as one excluded since, from the figure that run drew.
  transformed_summary <- reactive({
    req(transformed_data()) |>
      compute_replicate_summary()
  })


  # ===========================================================================
  # VISUALIZATION
  # ===========================================================================
  # Publication-ready bar plot with replicate dots. Key differences from
  # the per-cell FluoroMAP app: dots are per-replicate Mean values (3–5
  # per condition), minimal jitter (0.03), N annotation reports replicate
  # count. There is no measurement selector: each file carries a single value
  # column (the analyzed measurement, math already applied) that is collapsed
  # upstream to a per-replicate "Mean", which the plot reads.
  #
  # Three order modes:
  #   "conditions"  — X = Condition, Dodge = Group (default)
  #   "groups"      — X = Group, Dodge = Condition (swapped)
  #   "separated"   — X = Condition, fill = Group, groups placed side-by-side
  #                   with computed x positions (no facets)
  #
  # bracket_data() computes significance bracket positions from stat results.
  # CRITICAL ALIGNMENT: bracket factor levels and x-position formulas MUST
  # match summary_plot_obj() exactly, or brackets will misalign with bars.
  # ===========================================================================

  # DOES THE PLOT ACTUALLY DRAW INDIVIDUAL CELL VALUES?
  #
  # ONE PREDICATE, TWO CALLERS, AND THAT IS THE ENTIRE POINT. bracket_data()
  # uses it to raise the bracket baseline clear of the swarm, and
  # summary_plot_obj() uses it to size the y-axis headroom. They had separate
  # inline copies of this test and the copies disagreed about SuperPlot: the
  # bracket side counted "superplot" as always drawing cells, the headroom side
  # never did. Both were wrong, in opposite directions, so a SuperPlot got
  # either stars clipped off the top of the panel (brackets placed above cells
  # the headroom calculation did not know about) or stars floating in empty
  # space (brackets pushed up to a per-cell maximum that was never drawn).
  #
  # "superplot" is deliberately NOT in this list. A SuperPlot draws cells only
  # through the beeswarm or violin overlay, which the first two clauses already
  # cover; the plot type alone draws only replicate means and a grand-mean line.
  plot_draws_cells <- function() {
    ptype <- input$plot_type %||% PLOT_DEFAULTS$plot_type
    isTRUE(plot_layers$beeswarm) ||
      isTRUE(plot_layers$violin) ||
      ptype %in% c("box", "violin")
  }

  bracket_data <- reactive({
    if (!isTRUE(stats_complete())) return(NULL)
    if (!isTRUE(input$bracket_show %||% PLOT_DEFAULTS$bracket_show)) return(NULL)

    results <- stat_results_data()
    summ    <- transformed_summary()
    if (is.null(results) || nrow(results) == 0 || is.null(summ)) return(NULL)

    # Match summary_plot_obj's factor handling: drop unused levels so that
    # seq_along(levels(...)) produces positions identical to ggplot2's
    # internal x-axis mapping.
    summ <- summ |>
      mutate(Condition = droplevels(Condition),
             Group     = droplevels(Group))

    # Plot geometry (must match summary_plot_obj)
    bar_w   <- num_or(input$bar_width, PLOT_DEFAULTS$bar_width)
    dodge_w <- bar_w + 0.02

    conditions <- levels(summ$Condition)
    groups     <- levels(summ$Group)

    if (length(conditions) == 0 || length(groups) == 0) return(NULL)

    # Order mode determines which variable maps to the x-axis vs dodge/facet
    order_mode   <- input$plot_order_mode %||% PLOT_DEFAULTS$order_mode
    by_groups    <- identical(order_mode, "groups")
    by_separated <- identical(order_mode, "separated")

    # Filter by significance threshold
    threshold <- as.numeric(input$bracket_threshold %||% PLOT_DEFAULTS$bracket_threshold)
    vis <- results[!is.na(results$p.adj) & results$p.adj < threshold, , drop = FALSE]
    if (nrow(vis) == 0) return(NULL)

    # Force character type for all lookup columns. stat_results_data may
    # contain factors (from for-loop iteration over factor columns) or
    # characters (from combn coercion). Named-vector indexing with factors
    # uses integer codes, not labels — wrong when level order differs.
    vis$Group1     <- as.character(vis$Group1)
    vis$Group2     <- as.character(vis$Group2)
    vis$Condition1 <- as.character(vis$Condition1)
    vis$Condition2 <- as.character(vis$Condition2)

    # Guard: only keep rows whose Group/Condition values exist in summary
    valid <- vis$Group1 %in% groups & vis$Group2 %in% groups &
             vis$Condition1 %in% conditions & vis$Condition2 %in% conditions
    vis <- vis[valid, , drop = FALSE]
    if (nrow(vis) == 0) return(NULL)

    # Compute bar tops before mode-specific branching (all modes need this).
    # CRITICAL: include replicate dots — individual Mean values can exceed
    # Mean + SEM (especially at n = 3–5), causing brackets to overlap dots
    # if only the error bar cap is used.
    summ$bar_top <- summ$Mean + summ$SEM

    raw_td <- transformed_data()
    if (!is.null(raw_td) && nrow(raw_td) > 0) {
      raw_filt <- raw_td[raw_td$Condition %in% conditions &
                         raw_td$Group %in% groups, , drop = FALSE]
      if (nrow(raw_filt) > 0) {
        dot_max <- aggregate(Mean ~ Group + Condition, data = raw_filt,
                             FUN = max, na.rm = TRUE)
        names(dot_max)[names(dot_max) == "Mean"] <- "dot_ceiling"
        summ <- merge(summ, dot_max, by = c("Group", "Condition"), all.x = TRUE)
        summ$bar_top <- pmax(summ$bar_top, summ$dot_ceiling, na.rm = TRUE)
      }
    }

    # When the active plot draws individual data (box/violin/SuperPlot, or a
    # beeswarm/violin overlay), the per-cell values can far exceed Mean + SEM.
    # Raise bar_top to the per-cell max so brackets clear the swarm/box. A keyed
    # tapply lookup avoids a second merge (which could reorder factor levels).
    draws_cells <- plot_draws_cells()
    cell_td <- analyzed_cell_data()
    if (draws_cells && !is.null(cell_td) && nrow(cell_td) > 0) {
      cell_filt <- cell_td[cell_td$Condition %in% conditions &
                           cell_td$Group %in% groups, , drop = FALSE]
      if (nrow(cell_filt) > 0) {
        agg <- tapply(cell_filt$Value,
                      paste(cell_filt$Group, cell_filt$Condition, sep = "\r"),
                      max, na.rm = TRUE)
        key_summ <- paste(summ$Group, summ$Condition, sep = "\r")
        summ$bar_top <- pmax(summ$bar_top, unname(agg[key_summ]), na.rm = TRUE)
      }
    }

    # ---- Mode-specific x positions and all_bars lookup ----------------------
    # Each mode computes: vis$xmin, vis$xmax, vis$panel, all_bars (x, bar_top, panel)
    # The panel column restricts y_base lookup and stacking to the same
    # visual region (same facet panel in separated mode, whole plot otherwise).

    if (by_separated) {
      # Separated mode: single continuous axis with computed x positions.
      # All bracket types are drawable (no facet panels to cross). The
      # positions are block_slots()', the table the plot itself is laid out on.
      facet_gap <- num_or(input$facet_spacing, PLOT_DEFAULTS$facet_spacing)
      bs  <- block_slots(summ, dodge_w, facet_gap)
      at  <- setNames(bs$x_pos, paste(bs$Group, bs$Condition, sep = "\r"))

      vis$xmin <- unname(at[paste(vis$Group1, vis$Condition1, sep = "\r")])
      vis$xmax <- unname(at[paste(vis$Group2, vis$Condition2, sep = "\r")])
      # A comparison naming a pair the plot does not draw has nowhere to go.
      vis <- vis[!is.na(vis$xmin) & !is.na(vis$xmax), , drop = FALSE]
      if (nrow(vis) == 0) return(NULL)
      vis$panel <- "all"

      all_bars <- data.frame(
        x       = unname(at[paste(summ$Group, summ$Condition, sep = "\r")]),
        bar_top = summ$bar_top,
        panel   = "all"
      )
    } else {
      # Dodged modes: one variable on the x axis, the other dodged within each
      # slot, at the member centres the plot itself draws - see dodge_slots().
      # This computed a share per level of the dodged variable whether or not
      # the slot held it, which in a design missing a combination put brackets
      # beside the members they named.
      x_var    <- if (by_groups) "Group" else "Condition"
      fill_var <- if (by_groups) "Condition" else "Group"
      slots    <- dodge_slots(summ, x_var, fill_var, dodge_w)

      vis$xmin <- dodge_x(data.frame(Group = vis$Group1, Condition = vis$Condition1),
                          slots, x_var, fill_var)
      vis$xmax <- dodge_x(data.frame(Group = vis$Group2, Condition = vis$Condition2),
                          slots, x_var, fill_var)
      # A comparison naming a pair the plot does not draw has nowhere to go.
      vis <- vis[!is.na(vis$xmin) & !is.na(vis$xmax), , drop = FALSE]
      if (nrow(vis) == 0) return(NULL)
      vis$panel <- "all"

      all_bars <- data.frame(
        x       = dodge_x(summ, slots, x_var, fill_var),
        bar_top = summ$bar_top,
        panel   = "all"
      )
    }

    # Bail if any lookup failed (would happen if character values somehow
    # don't match the named vector keys despite the %in% guard above)
    if (anyNA(vis$xmin) || anyNA(vis$xmax)) return(NULL)

    # Ensure xmin <= xmax
    swap <- vis$xmin > vis$xmax
    if (any(swap)) {
      tmp <- vis$xmin[swap]
      vis$xmin[swap] <- vis$xmax[swap]
      vis$xmax[swap] <- tmp
    }

    # ---- Compute y positions (panel-aware) ----------------------------------
    vis$y_base <- NA_real_
    for (i in seq_len(nrow(vis))) {
      # Find bars spanned by this bracket within the same panel
      spanned <- all_bars$x >= vis$xmin[i] - 1e-9 &
                 all_bars$x <= vis$xmax[i] + 1e-9 &
                 all_bars$panel == vis$panel[i]
      if (any(spanned)) {
        vis$y_base[i] <- max(all_bars$bar_top[spanned])
      } else {
        # Fallback: max of the two compared bars specifically
        left  <- summ$bar_top[as.character(summ$Group) == vis$Group1[i] &
                              as.character(summ$Condition) == vis$Condition1[i]]
        right <- summ$bar_top[as.character(summ$Group) == vis$Group2[i] &
                              as.character(summ$Condition) == vis$Condition2[i]]
        both  <- c(left, right)
        vis$y_base[i] <- if (length(both) > 0) max(both) else max(all_bars$bar_top)
      }
    }

    # Drop any brackets where y_base couldn't be resolved
    vis <- vis[!is.na(vis$y_base) & is.finite(vis$y_base), , drop = FALSE]
    if (nrow(vis) == 0) return(NULL)

    # THE VERTICAL LAYOUT IS NOT DONE HERE ANY MORE. Stacking the brackets and
    # fitting the axis to them need the axis itself - its limits, a truncation,
    # the label size in points and the figure's height - and those are
    # summary_plot_obj()'s. See stack_brackets(). This returns where each
    # bracket spans and what it must clear.

    # Annotation format: stars (default) or p-values
    label_fmt <- input$bracket_label %||% PLOT_DEFAULTS$bracket_label
    if (identical(label_fmt, "p-value")) {
      vis$annotation <- ifelse(
        vis$p.adj < 0.001,
        "p < 0.001",
        paste0("p = ", formatC(vis$p.adj, format = "f", digits = 3))
      )
    } else {
      vis$annotation <- vis$Sig
    }

    # A bracket that a typed y-axis maximum would clip is dropped by the
    # builder, once it knows where each one lands.
    vis[, c("xmin", "xmax", "y_base", "annotation"), drop = FALSE]
  })

  # --- summary_plot_obj: ggplot object shared by the preview and export ---
  summary_plot_obj <- reactive({
    req(transformed_summary(), transformed_data())

    pd <- PLOT_DEFAULTS  # shorthand

    summ <- transformed_summary() |>
      mutate(Condition = droplevels(Condition),
             Group     = droplevels(Group))
    # No filter by the live names (see transformed_summary()).
    raw  <- transformed_data() |>
      mutate(Condition = droplevels(Condition),
             Group     = droplevels(Group))

    # Per-cell individual values for beeswarm/box/violin/SuperPlot layers.
    # May be NULL until the data has been (re-)snapshotted at Run Analysis.
    cells <- analyzed_cell_data()
    if (!is.null(cells)) {
      cells <- cells |>
        mutate(Condition = droplevels(Condition),
               Group     = droplevels(Group))
      if (nrow(cells) == 0) cells <- NULL
    }

    # Shared replicate coding: colors + shapes keyed by replicate id, identical
    # for the swarm and the mean markers. Both `raw` and `cells` carry Replicate
    # as a factor over the same levels so mapping is consistent.
    rep_levels <- sort_reps(c(as.character(raw$Replicate),
                              if (!is.null(cells)) as.character(cells$Replicate)))
    raw$Replicate <- factor(raw$Replicate, levels = rep_levels)
    if (!is.null(cells)) cells$Replicate <- factor(cells$Replicate, levels = rep_levels)
    # Falls back to Okabe-Ito if a settings file names a palette this build does
    # not have - a missing palette must not blank every mark on the figure.
    rep_pal_name  <- input$rep_color %||% pd$rep_color
    rep_cols      <- rep_palette(rep_levels,
                                 REPLICATE_PALETTES[[rep_pal_name]] %||%
                                   REPLICATE_PALETTES$okabe)
    rep_shapes_so <- rep_palette(rep_levels, REP_SHAPES_SOLID)

    title <- input$experiment_title

    # N-label.
    #
    # NAMES BOTH COUNTS WHEN INDIVIDUAL CELLS ARE ON SCREEN. n has always meant
    # replicates here, and that is correct - the replicate is the statistical
    # unit, and it is what every test and error bar is computed on. But printed
    # beside a beeswarm of several hundred points, a bare "n = 3" reads as a
    # claim about the dots the eye is looking at. Naming both removes the
    # ambiguity without changing what anything is computed on.
    #
    # When no cells are drawn the label is byte-for-byte what it always was, so
    # existing bar figures do not change.
    n_range  <- range(summ$n)
    n_letter <- input$n_count_case       %||% pd$n_case
    n_desc   <- input$n_count_descriptor %||% pd$n_descriptor
    if (n_range[2] == 1 && identical(trimws(n_desc), pd$n_descriptor)) n_desc <- "replicate"

    n_label <- if (n_range[1] == n_range[2]) {
      paste0(n_letter, " = ", n_range[1])
    } else {
      paste0(n_letter, " = ", n_range[1], "\u2013", n_range[2])
    }

    if (!is.null(cells) && plot_draws_cells()) {
      # BOTH NOUNS ARE THE OPERATOR'S. The second was hardcoded to "cells",
      # which is wrong the moment a row is a nucleus, an organoid, a field of
      # view or a whole animal. Left blank it is the noun the replicates record
      # ("cells", "nuclei"), and for any other kind that half is just a number,
      # as a blank first field is.
      rep_noun  <- trimws(n_desc)
      cell_noun <- trimws(input$n_count_cell_descriptor %||% pd$n_cell_descriptor)
      if (!nzchar(cell_noun)) cell_noun <- object_n_unit(rep_set_object(file_store()))

      # A RANGE ACROSS CONDITIONS, NOT A GRAND TOTAL.
      #
      # "960 cells" is the sum over every condition and every replicate, which
      # tells a reader nothing about any single bar - and reads as though each
      # one rests on 960 observations. What matters is how many individuals sit
      # behind a condition, so the count is taken PER CONDITION with the
      # replicates pooled (the same pooling the summary statistics use), and
      # reported as its range. Matches the replicate count immediately before
      # it, which is already a range.
      # Only cells with a value: a mean area of puncta is blank for a cell with
      # none, and that cell is in no mean here.
      counted  <- cells[!is.na(cells$Value), , drop = FALSE]
      per_cond <- table(interaction(counted$Group, counted$Condition, drop = TRUE))
      if (length(per_cond) == 0) per_cond <- 0L
      cr <- range(as.integer(per_cond))
      cell_txt <- if (cr[1] == cr[2]) {
        format(cr[1], big.mark = ",")
      } else {
        paste0(format(cr[1], big.mark = ","), "–", format(cr[2], big.mark = ","))
      }

      n_label <- paste0(
        n_label, if (nzchar(rep_noun)) paste0(" ", rep_noun) else "",
        ", ", cell_txt,
        if (nzchar(cell_noun)) paste0(" ", cell_noun) else ""
      )
    } else if (nzchar(trimws(n_desc))) {
      n_label <- paste0(n_label, " ", trimws(n_desc))
    }

    # --- Order mode: determines which variable maps to x vs fill -----------
    # "conditions"  — X = Condition, Dodge = Group (default dodged layout)
    # "groups"      — X = Group, Dodge = Condition (swapped dodged layout)
    # "separated"   — X = Condition, Fill = Group, faceted by Group (no dodge)
    order_mode   <- input$plot_order_mode %||% pd$order_mode
    by_groups    <- identical(order_mode, "groups")
    by_separated <- identical(order_mode, "separated")

    if (by_groups) {
      x_var    <- "Group"
      fill_var <- "Condition"
    } else {
      # Both "conditions" and "separated" use Condition on x, Group as fill
      x_var    <- "Condition"
      fill_var <- "Group"
    }
    n_fill <- length(unique(summ[[fill_var]]))

    # --- Read plot styling inputs (all use PLOT_DEFAULTS as fallback) --------
    color_choice   <- input$plot_color       %||% pd$color
    grid_choice    <- input$plot_gridlines    %||% pd$gridlines
    show_lines     <- isTRUE(input$plot_axis_lines %||% pd$axis_lines)
    border_choice  <- input$plot_border       %||% pd$border
    legend_pos     <- input$legend_pos        %||% pd$legend_pos
    show_titles    <- isTRUE(input$plot_y_title     %||% pd$y_title)
    show_y_values  <- isTRUE(input$plot_y_values    %||% pd$y_values)
    y_percent      <- isTRUE(input$plot_y_percent   %||% pd$y_percent)
    show_units     <- isTRUE(input$plot_y_units     %||% pd$y_units)
    show_errorbars <- isTRUE(input$plot_errorbars   %||% pd$errorbars)
    show_mean_mk   <- isTRUE(input$mean_marker      %||% pd$mean_marker)
    show_dots      <- isTRUE(input$plot_dots        %||% pd$dots)
    show_n         <- isTRUE(input$plot_n_count     %||% pd$n_count)
    show_legend    <- isTRUE(input$plot_legend       %||% pd$legend)

    title_size_pt <- num_or(input$plot_title_size, pd$title_size)
    y_size_pt     <- num_or(input$y_font_size, pd$y_title_size)
    y_ax_size_pt  <- num_or(input$y_axis_text_size, pd$y_axis_size)
    x_size_pt     <- num_or(input$x_font_size, pd$x_size)
    grp_size_pt   <- num_or(input$group_font_size, pd$group_size)
    n_size_pt     <- num_or(input$n_font_size, pd$n_size)

    # The angle is resolved after the layout is known, since Auto needs the
    # number of label slots. The figure's width is the export's.
    x_choice      <- input$x_label_angle %||% pd$x_label_angle
    fig           <- figure_size(input$export_width, input$export_height, pd)
    # Every mark's line weight in proportion to the text; see line_scale().
    lw            <- line_scale(y_ax_size_pt)
    bar_w         <- num_or(input$bar_width, pd$bar_width)
    dot_sz        <- num_or(input$dot_size, pd$dot_size)
    # dot_opacity is retained in the settings file for backward compatibility
    # with v2.2 exports, but the replicate-mean markers read mean_opacity now -
    # one control for one mark, whichever plot type is drawing it.
    dot_alpha     <- num_or(input$dot_opacity, pd$dot_opacity, 0, 1)
    cell_sz       <- num_or(input$cell_dot_size, pd$cell_dot_size)
    # Its own control. A swarm of several hundred cells and 3-5 replicate-mean
    # markers want opposite opacities, and they shared one number.
    cell_alpha    <- num_or(input$cell_dot_opacity, pd$cell_dot_opacity, 0, 1)
    # Swarm width as a FRACTION OF ITS OWN SLOT, not an absolute x distance.
    # The slot narrows as groups are added, so an absolute width that looked
    # right with two groups overlaps with four.
    swarm_frac    <- num_or(input$swarm_width, pd$swarm_width)
    violin_alpha  <- num_or(input$violin_opacity, pd$violin_opacity, 0, 1)
    # TRUE  = Group colors the violin outline
    # FALSE = every mark black, Group appears only via the phantom legend layer
    # Neutral fallbacks for a layer that has opted out of its color scale.
    # Falls back to "dark" if a settings file names a tone this build lacks.
    ntone          <- NEUTRAL_TONES[[input$neutral_tone %||% pd$neutral_tone]] %||%
                        NEUTRAL_TONES$dark
    NEUTRAL_MARK   <- ntone$mark
    NEUTRAL_VIOLIN <- ntone$violin
    mean_sz       <- num_or(input$mean_marker_size, pd$mean_marker_size)
    errbar_cap    <- num_or(input$errbar_cap_width, pd$errbar_cap)

    plot_type <- input$plot_type          %||% pd$plot_type
    # FROM SERVER STATE, NOT FROM THE CHECKBOXES. This is the whole point of
    # plot_layers: the figure must not depend on the browser having echoed
    # back a value R pushed it. See plot_layers in the declarations above.
    inc_bees  <- isTRUE(plot_layers$beeswarm)
    inc_viol  <- isTRUE(plot_layers$violin)
    shape_rep      <- isTRUE(input$shape_by_replicate %||% pd$shape_by_replicate)
    mean_alpha    <- num_or(input$mean_opacity, pd$mean_opacity, 0, 1)
    col_means      <- isTRUE(input$color_means_by_rep %||% pd$color_means_by_rep)
    col_points     <- isTRUE(input$color_points_by_rep %||% pd$color_points_by_rep)
    col_violin     <- isTRUE(input$color_violin_by_group %||%
                             pd$color_violin_by_group)
    col_mean       <- isTRUE(input$color_mean_by_group %||%
                             pd$color_mean_by_group)
    pal_violin     <- input$violin_color %||% pd$violin_color
    pal_mean       <- input$mean_color   %||% pd$mean_color
    is_super  <- identical(plot_type, "superplot")
    show_rep_legend <- isTRUE(input$show_replicate_legend %||%
                              pd$show_replicate_legend)
    mean_border    <- input$mean_outline %||% pd$mean_outline
    mean_spread    <- min(num_or(input$mean_spread, pd$mean_spread), 1)
    rep_lines      <- isTRUE(input$replicate_lines %||% pd$replicate_lines)
    rep_lines_w    <- num_or(input$replicate_lines_width, pd$replicate_lines_width)
    if (rep_lines_w == 0) rep_lines_w <- pd$replicate_lines_width
    rep_lines_border <- input$replicate_lines_border %||% pd$replicate_lines_border

    bracket_df    <- bracket_data()
    bracket_tip   <- num_or(input$bracket_tip, pd$bracket_tip)
    bracket_lwd   <- num_or(input$bracket_lwd, pd$bracket_lwd)
    bracket_tsz   <- num_or(input$bracket_text_sz, pd$bracket_text_sz)
    has_brackets  <- !is.null(bracket_df) && nrow(bracket_df) > 0

    # PARSED THROUGH A LENGTH GUARD, WHICH IS NOT DECORATION. See
    # parse_axis_number(): as.numeric(NULL) is numeric(0), not NA, and a test on
    # it fails with "missing value where TRUE/FALSE needed" - taking the whole
    # plot with it. input$y_min is only ever "" rather than NULL once the plot
    # panel has rendered, so this hides until something evaluates the plot
    # before that: the download handler, or a restore that runs the analysis
    # before the panel exists.
    y_min_val <- parse_axis_number(input$y_min)
    y_max_val <- parse_axis_number(input$y_max)

    # --- Scales & theme elements --------------------------------------------
    #
    # EVERY COLOR IS RESOLVED TO LITERAL HEX HERE, AND NO ggplot SCALE MAPS
    # ANY OF THEM. That is what lets three layer families carry three
    # independent palettes at once.
    #
    # ggplot2 allows exactly ONE scale per aesthetic, and this app has more
    # demands than aesthetics: the bar/box and the violin both want `fill`, and
    # the points, the replicate means AND the error bars all want `color`. The
    # mapping is therefore done in the data - each layer gets a column of
    # ready-made colors - and the plot adds scale_*_identity(), which passes
    # them through untouched.
    #
    # `shape` is NOT converted. Only one variable ever maps it (Replicate), so
    # its ordinary scale still works and still produces its own guide.
    #
    # The cost is the legends, which an identity scale cannot infer. Both are
    # built by hand further down - see legend_breaks.
    brewer_values <- function(nm, n) {
      v <- suppressWarnings(scales::brewer_pal(palette = nm)(n))
      v <- v[!is.na(v)]
      # A brewer palette runs out beyond its maximum and ggplot pads with NA,
      # which draws a BLANK mark. Interpolating keeps its character and removes
      # the hole; below the maximum this is never reached, so nothing changes.
      if (length(v) < n) v <- colorRampPalette(v)(n)
      v
    }
    # Returns exactly what the old scale_*_ constructors produced, so a figure
    # with every layer on "match" is unchanged.
    palette_values <- function(name, n) {
      n <- max(1L, n)
      switch(name,
        "grayscale" = scales::grey_pal(start = 0.4, end = 0.85)(n),
        "viridis"   = scales::viridis_pal()(n),
        "pastel"    = brewer_values("Pastel1", n),
        "bold"      = brewer_values("Set1", n),
        "dark"      = brewer_values("Dark2", n),
        "paired"    = brewer_values("Paired", n),
        "accent"    = brewer_values("Accent", n),
        "blues"     = brewer_values("Blues", n),
        brewer_values("Set2", n)
      )
    }
    # A layer's palette choice, with "match" deferring to the figure-wide one.
    layer_palette <- function(choice, levels) {
      nm <- if (is.null(choice) || identical(choice, "match")) color_choice
            else choice
      setNames(palette_values(nm, length(levels)), levels)
    }

    # The gridlines, axis lines, ticks and border are apply_house_theme()'s, in
    # the shared block. What stays here names an axis by role.
    y_title_el   <- if (show_titles)
                      element_text(size = y_size_pt, color = "black",
                                   margin = margin(r = 0.6 * y_size_pt))
                    else element_blank()

    dodge_w <- bar_w + 0.02

    # --- Build plot ---------------------------------------------------------
    # Separated layout ("groups side-by-side") is a bar-only nicety on a
    # continuous x-axis. Per-cell overlays and the non-bar types need a
    # categorical x, so anything other than a plain bar uses the dodged layout.
    # SIDE-BY-SIDE IS AVAILABLE TO EVERY PLOT TYPE NOW, not just plain bars.
    #
    # It was gated to `plot_type == "bar" && !inc_bees && !inc_viol`, which made
    # it useless for exactly the case that needs it most. In a SuperPlot color
    # belongs to the REPLICATE - that is the whole point of the idiom, it is how
    # a reader sees whether the repeats agree - so there is no color left for
    # Group, and position is the only honest place to put it. Every published
    # SuperPlot solves a second factor positionally, by faceting or by nesting
    # on the axis, rather than by spending a second color scale.
    use_separated <- by_separated

    # --- Resolve every layer's color into the data ---------------------------
    #
    # One column per layer family, holding the literal color each row is drawn
    # in. A layer whose color tick is off gets its neutral repeated, which is
    # how it opts out without needing a second code path.
    #
    # Group rides `fill` on the bar/box and the violin; Replicate rides `color`
    # on the points and the means, from ONE shared palette - see rep_color. The
    # Mean ± SEM marks also ride `color`, which is why `color` has to be an
    # identity scale: two different palettes cannot share one real scale.
    grp_levels_all <- levels(summ[[fill_var]])
    if (is.null(grp_levels_all))
      grp_levels_all <- sort(unique(as.character(summ[[fill_var]])))

    main_cols   <- layer_palette("match",   grp_levels_all)   # bar / box
    violin_cols <- layer_palette(pal_violin, grp_levels_all)
    mean_cols   <- layer_palette(pal_mean,   grp_levels_all)

    grp_col_of <- function(df, pal, on, neutral) {
      if (!on) return(rep(neutral, nrow(df)))
      unname(pal[as.character(df[[fill_var]])])
    }
    rep_col_of <- function(df, on, neutral) {
      if (!on) return(rep(neutral, nrow(df)))
      unname(rep_cols[as.character(df$Replicate)])
    }

    summ$.main_col <- grp_col_of(summ, main_cols, TRUE,     NEUTRAL_MARK)
    summ$.mean_col <- grp_col_of(summ, mean_cols, col_mean, "black")
    raw$.rep_col   <- rep_col_of(raw,  col_means,  NEUTRAL_MARK)
    if (!is.null(cells)) {
      cells$.vi_col <- grp_col_of(cells, violin_cols, col_violin, NEUTRAL_VIOLIN)
      cells$.pt_col <- rep_col_of(cells, col_points, NEUTRAL_MARK)
      # The box reads the per-cell frame, the bar reads the summary; they are
      # the same layer as far as the palette is concerned, so both carry it.
      cells$.main_col <- grp_col_of(cells, main_cols, TRUE, NEUTRAL_MARK)
    }

    # Replicate shape values, for the individual points only: they map shape
    # when their toggle is on, and otherwise take a fixed glyph outside aes()
    # and ignore the scale. The replicate means are always circles (see
    # shape_by_replicate in PLOT_DEFAULTS).
    # SOLID SHAPES. The filled/outlined set (21-25) existed for the SuperPlot
    # markers, whose interior was the replicate color; replicate rides `color`
    # on every plot type now, so an outlined glyph would show it only as a thin
    # ring.
    rep_shape_vals   <- rep_shapes_so
    fixed_shape      <- 16L
    cell_fixed_shape <- fixed_shape

    # --- The replicate means, their border, and the replicate lines ----------
    #
    # ONE IMPLEMENTATION FOR BOTH LAYOUTS. Each branch hands over its means in
    # `mean_frame`, each at the centre of its mark in `.xc` with its mark's key
    # in `.key`, the mark's width, and the cells its violin is drawn from.
    # On the dodged layout `.xc` sits on a discrete axis, which ggplot places
    # exactly as it places the significance brackets.
    #
    # THE MEANS ARE PLACED AFTER THE Y AXIS IS SET, and drawn there, above
    # every other layer but the brackets: how close two means are on the page
    # depends on the axis's range, which the brackets raise. Each moves sideways
    # only as far as it must to clear the others, inside the violin where one
    # is drawn (place_rep_means()).
    m_size   <- (if (is_super) mean_sz else dot_sz) * lw
    m_stroke <- 0.5 + 1.1 * lw
    mean_frame <- NULL
    mean_mark_w <- NULL
    mean_violin <- NULL
    # Mean ± SEM per mark, at the mark's centre in `.xc`, with the error bar's
    # cap width and the crossbar's width; set by each layout branch.
    sum_frame <- NULL
    sum_cap_w <- 0
    sum_bar_w <- 0

    place_means <- function(md, plan, x_range, panel_h_pt, panel_w_pt) {
      md$.mx <- md$.xc
      if (nrow(md) == 0 || mean_spread <= 0) return(md)
      x_pt <- panel_w_pt / diff(x_range)
      y_pt <- panel_h_pt / (plan$fwd(plan$hi) - plan$lo)
      bordered <- mean_border %in% c("white", "black")
      d_pt <- point_diameter_pt(m_size, if (bordered) m_stroke else 0.5)
      r_x  <- point_diameter_pt(m_size, 0.5) / 2 / x_pt
      cap  <- mean_spread * mean_mark_w / 2
      side <- ifelse(match(as.character(md$Replicate), rep_levels) <=
                       (length(rep_levels) + 1) / 2, -1, 1)
      for (k in unique(md$.key)) {
        i    <- which(md$.key == k)
        room <- rep(cap, length(i))
        if (!is.null(mean_violin)) {
          hw <- violin_halfwidth(mean_violin$Value[mean_violin$.key == k],
                                 mean_mark_w)
          if (!is.null(hw)) room <- pmin(room, pmax(0, hw(md$Mean[i]) - r_x))
        }
        # THE MEANS STEP OFF THE SEM BAR. A mean whose
        # disc would touch the bar - its line and its caps, from Mean - SEM to
        # Mean + SEM - keeps its centre at least the cap's half-width plus its
        # own radius from the centre line, so the bar stays in view between
        # them. The crossbar is wider than the room, so it cannot be cleared;
        # it is drawn above the means instead (add_summary_layers()).
        yy <- plan$fwd(md$Mean[i]) * y_pt
        ko <- rep(0, length(i))
        if (show_errorbars && !is.null(sum_frame)) {
          sr <- sum_frame[sum_frame$.key == k, , drop = FALSE]
          if (nrow(sr) == 1 && is.finite(sr$SEM)) {
            dy <- pmax(0, plan$fwd(sr$Mean - sr$SEM) * y_pt - yy,
                          yy - plan$fwd(sr$Mean + sr$SEM) * y_pt)
            on_bar <- is.finite(dy) & dy < d_pt / 2
            ko[on_bar] <- sum_cap_w / 2 * x_pt +
                          sqrt((d_pt / 2)^2 - dy[on_bar]^2) + 0.5
          }
        }
        md$.mx[i] <- md$.xc[i] + place_rep_means(yy / y_pt, room, d_pt, x_pt,
                                                 y_pt, side[i], ko)
      }
      md
    }

    # (d) Mean ± SEM, and (e) the grand-mean crossbar. DRAWN ABOVE THE
    # REPLICATE MEANS, EDGED IN THE MEANS' BORDER COLOR:
    # under them, a group whose means sat around its grand mean hid both. The
    # edge is the same marks again, wider, in the border color, drawn first,
    # as the means' own border is; with the means off, or their border None,
    # there is no edge.
    #
    # BLACK BY DEFAULT. An error bar is a statement about uncertainty in the
    # summary, not a category; it is colorable because the operator asked, and
    # .mean_col is "black" repeated while color_mean_by_group is off.
    #
    # DRAWN FOR EVERY PLOT TYPE: box and violin show the per-CELL distribution
    # while every statistic here is computed on the per-REPLICATE means, and
    # the mean ± SEM over them is what stops a reader taking the box for what
    # was tested. The crossbar has its own tick (mean_marker) but needs the
    # error bars, and is never drawn on a bar, whose top edge is the mean.
    add_summary_layers <- function(p) {
      if (!show_errorbars || is.null(sum_frame) || nrow(sum_frame) == 0) return(p)
      cross <- show_mean_mk && draw_as != "bar"
      if (show_dots && mean_border %in% c("white", "black")) {
        edge <- 1.4 * lw
        p <- p + geom_errorbar(
          data = sum_frame, aes(x = .xc, ymin = Mean - SEM, ymax = Mean + SEM),
          inherit.aes = FALSE, colour = mean_border, width = sum_cap_w,
          linewidth = 0.45 * lw + edge)
        if (cross) {
          p <- p + geom_errorbar(
            data = sum_frame, aes(x = .xc, ymin = Mean, ymax = Mean),
            inherit.aes = FALSE, colour = mean_border, width = sum_bar_w,
            linewidth = 0.7 * lw + edge)
        }
      }
      p <- p + geom_errorbar(
        data = sum_frame,
        aes(x = .xc, ymin = Mean - SEM, ymax = Mean + SEM, colour = .mean_col),
        inherit.aes = FALSE, width = sum_cap_w, linewidth = 0.45 * lw)
      if (cross) {
        p <- p + geom_errorbar(
          data = sum_frame, aes(x = .xc, ymin = Mean, ymax = Mean, colour = .mean_col),
          inherit.aes = FALSE, width = sum_bar_w, linewidth = 0.7 * lw)
      }
      p
    }

    # THE BORDER IS AN UNDERLAY: the same point, in the border color, with a
    # heavier stroke, drawn first. A solid glyph's stroke widens it, so the
    # colored mean on top leaves a ring of the border color around itself. See
    # mean_outline in PLOT_DEFAULTS for why this is not a fillable shape.
    add_mean_layers <- function(p, md) {
      if (!show_dots || nrow(md) == 0) return(p)

      if (rep_lines) {
        # THE LINES' BORDER IS AN UNDERLAY TOO: the same lines, 0.6 wider at
        # 12 pt text, in the border color, drawn first. All of the underlay
        # goes down before any line, so where two replicates' lines cross,
        # both stay visible.
        #
        # A BORDERED LINE IS OPAQUE. At the 0.7 the lines have always had, the
        # border showed through them: over a black border every replicate's
        # color turned muddy. The border keeps the 0.7, and with no border the
        # lines are drawn exactly as they were.
        bordered <- rep_lines_border %in% c("white", "black")
        if (bordered) {
          p <- p + geom_line(
            data = md,
            aes(x = .mx, y = Mean,
                group = interaction(Replicate, .data[[fill_var]])),
            inherit.aes = FALSE, colour = rep_lines_border,
            linewidth = (rep_lines_w + 0.6) * lw, alpha = 0.7,
            show.legend = FALSE)
        }
        p <- p + geom_line(
          data = md,
          aes(x = .mx, y = Mean, colour = .rep_col,
              group = interaction(Replicate, .data[[fill_var]])),
          inherit.aes = FALSE, linewidth = rep_lines_w * lw,
          alpha = if (bordered) 1 else 0.7,
          show.legend = FALSE)
      }

      if (mean_border %in% c("white", "black")) {
        p <- p + geom_point(data = md, aes(x = .mx, y = Mean), inherit.aes = FALSE,
                            colour = mean_border, shape = fixed_shape, size = m_size,
                            stroke = m_stroke, alpha = mean_alpha,
                            show.legend = FALSE)
      }

      p + geom_point(data = md, aes(x = .mx, y = Mean, colour = .rep_col),
                     inherit.aes = FALSE, shape = fixed_shape, size = m_size,
                     alpha = mean_alpha, show.legend = show_rep_legend)
    }

    if (use_separated) {
      # ----- Separated layout: Group encoded by POSITION on a continuous axis -
      #
      # Every layer maps to a computed x_pos rather than a categorical x, and
      # each needs an explicit `group=` because ggplot cannot infer grouping
      # from a continuous position - without it a violin collapses to one shape
      # spanning the whole axis, silently.
      # FROM THE PAIRS THAT EXIST, not the full grid of conditions by groups,
      # which in a design missing a combination left a labelled empty slot in
      # that group's block. See block_slots().
      facet_gap <- num_or(input$facet_spacing, pd$facet_spacing)
      cell_pos  <- block_slots(summ, dodge_w, facet_gap)

      xy <- cell_pos[, c("Condition", "Group", "x_pos")]
      summ_s  <- merge(summ, xy, by = c("Condition", "Group"))
      raw_s   <- merge(raw,  xy, by = c("Condition", "Group"))
      cells_s <- if (!is.null(cells)) merge(cells, xy,
                                            by = c("Condition", "Group")) else NULL

      needs_cells <- plot_type %in% c("box", "violin")
      if (needs_cells && is.null(cells_s)) {
        showNotification(
          "There are no single values to draw, so bars are shown",
          type = "warning", duration = 8, id = "cells-missing")
      }
      draw_as <- if (needs_cells && is.null(cells_s)) "bar" else plot_type
      show_violin <- (inc_viol || draw_as == "violin") && !is.null(cells_s)

      # One label slot per bar, which is what Auto sizes the angle against.
      # Auto measures the names as wrapped upright (see wrap_label()), and an
      # angled name then goes on its longer line (see wrap_x_label()).
      # The breaks stay at the bars' positions, so a wrap cannot merge two.
      x_labels <- wrap_label(cell_pos$Condition)
      n_slots  <- nrow(cell_pos)
      x_angle  <- label_angle(x_choice, x_labels, x_size_pt, fig$width, n_slots)
      x_labels <- wrap_x_label(cell_pos$Condition, x_angle)

      # The group row save_figure() draws under the condition labels, one
      # entry per block, spanning its bars. See add_block_row().
      blk <- do.call(rbind, lapply(split(cell_pos, cell_pos$gi), function(b) {
        data.frame(label = wrap_label(as.character(b$Group[1])),
                   xmin  = min(b$x_pos) - bar_w / 2,
                   xmax  = max(b$x_pos) + bar_w / 2,
                   stringsAsFactors = FALSE)
      }))

      p <- ggplot() +
        scale_x_continuous(breaks = cell_pos$x_pos, labels = x_labels,
                           expand = expansion(0)) +
        block_x_extent(cell_pos$x_pos)

      # Every layer reads its own pre-resolved color column, so each carries
      # its own palette without competing for a scale.

      # (a) main filled geom
      if (draw_as == "bar") {
        p <- p + geom_col(
          data = summ_s, aes(x = x_pos, y = Mean, fill = .main_col),
          width = bar_w, color = "black", linewidth = 0.3 * lw)
      } else if (draw_as == "box") {
        p <- p + geom_boxplot(
          data = cells_s,
          aes(x = x_pos, y = Value, fill = .main_col, group = x_pos),
          width = bar_w, color = "black", linewidth = 0.3 * lw,
          outlier.shape = NA)
      }

      # (b) violin. ONE FORM, NOT TWO: the neutral case is not a
      # separate call with a fixed fill, and the fill comes from .vi_col either
      # way - the violin's own palette, or the neutral tone repeated.
      if (show_violin) {
        p <- p + geom_violin(
          data = cells_s,
          aes(x = x_pos, y = Value, fill = .vi_col, group = x_pos),
          width = bar_w, colour = VIOLIN_OUTLINE, alpha = violin_alpha,
          linewidth = 0.3 * lw, scale = "width", trim = TRUE)
      }

      # (c) individual points.
      # ASSIGNED, NOT TESTED INLINE: the scales section after this if/else
      # reads draw_swarm to decide whether a color or shape scale is needed,
      # and it has to be set on BOTH layout branches. Testing the condition
      # inline here left it undefined in this one, and side-by-side mode failed
      # with "object 'draw_swarm' not found" the moment the scales were built.
      draw_swarm <- inc_bees && !is.null(cells_s)
      if (draw_swarm) {
        spread_w <- (bar_w * swarm_frac) / 2
        # Color comes from .pt_col - the replicate palette, or the neutral tone
        # repeated. SHAPE IS STILL A REAL MAPPING: only Replicate ever uses it,
        # so its ordinary scale still works and still produces its own guide.
        cell_aes_s <-
          if (shape_rep) {
            aes(x = x_pos, y = Value, colour = .pt_col, shape = Replicate,
                group = x_pos)
          } else {
            aes(x = x_pos, y = Value, colour = .pt_col, group = x_pos)
          }
        args_s <- list(data = cells_s, mapping = cell_aes_s,
                       width = spread_w, method = "quasirandom",
                       size = cell_sz * lw, alpha = cell_alpha,
                       show.legend = show_rep_legend)
        if (!shape_rep)  args_s$shape  <- cell_fixed_shape
        p <- p + do.call(geom_quasirandom, args_s)
      }

      # (d, e) Mean ± SEM and the grand-mean crossbar, drawn above the means
      # after the y axis is set; see add_summary_layers().
      sum_frame <- transform(summ_s, .xc = x_pos, .key = x_pos)
      sum_cap_w <- errbar_cap
      sum_bar_w <- bar_w * 0.7

      # (f) replicate means, colored by replicate from .rep_col - the SAME
      # palette the points use, which is what lets a reader match a cloud to
      # its mean marker. Placed and drawn after the y axis is set; see
      # place_means().
      mean_frame   <- transform(raw_s, .xc = x_pos, .key = x_pos)
      mean_mark_w  <- bar_w
      mean_violin  <- if (show_violin) transform(cells_s, .key = x_pos) else NULL
      mean_x_range <- range(cell_pos$x_pos) + c(-0.6, 0.6)   # block_x_extent()

    } else {
      # ----- Categorical dodged layout: all plot types + overlays -----
      #
      # THE BLANK LAYER TRAINS THE DISCRETE AXIS FIRST, whatever else is drawn.
      # The replicate means and the brackets place themselves by number on this
      # axis; if they were the only layers, the axis would come out continuous
      # and label its breaks 1, 2, 3 instead of the conditions.
      #
      # THE SCALE WRAPS THE LABELS IT DRAWS, and the categories stay the names:
      # every layer places its marks by the unwrapped level, so a wrap cannot
      # merge two conditions.
      # One label slot per category on the axis, as drawn at the angle Auto picks
      # from the names wrapped upright.
      x_levels <- levels(droplevels(summ[[x_var]]))
      n_slots  <- length(x_levels)
      x_angle  <- label_angle(x_choice, wrap_label(x_levels), x_size_pt, fig$width,
                              n_slots)
      x_labels <- wrap_x_label(x_levels, x_angle)
      blk      <- NULL

      p <- ggplot() + geom_blank(data = summ, aes(x = .data[[x_var]], y = Mean)) +
        scale_x_discrete(labels = function(x) wrap_x_label(x, x_angle))

      # EVERY LAYER SITS AT ITS MEMBER'S CENTRE FROM dodge_slots(), one width
      # for all of them, and none uses position_dodge() - see dodge_slots() for
      # why. bracket_data() reads the same table, so a bracket lands on the
      # member it names.
      slots    <- dodge_slots(summ, x_var, fill_var, dodge_w)
      n_max    <- max(slots$n)
      mark_w   <- bar_w / n_max
      summ$.xd <- dodge_x(summ, slots, x_var, fill_var)
      raw$.xd  <- dodge_x(raw,  slots, x_var, fill_var)
      if (!is.null(cells)) cells$.xd <- dodge_x(cells, slots, x_var, fill_var)

      # (a) Main filled geom.
      #
      # THERE IS NO "violin" BRANCH HERE ANY MORE, DELIBERATELY. Choosing the
      # Violin plot type and ticking the Violin checkbox used to build two
      # DIFFERENT layers with different fills, outlines and opacities, so the
      # same figure looked different depending on which route produced it. The
      # plot type now means only "no bar or box underneath" and the violin is
      # drawn by the one implementation in (b), whichever way it was asked for.
      #
      # NEEDS_CELLS FALLS BACK TO BARS RATHER THAN DRAWING NOTHING. Box and
      # violin read the per-cell frame, and `cells` is NULL until the per-cell
      # snapshot has been taken. Without a fallback NO main geom was added and
      # the panel rendered as bare axes - indistinguishable from "the data is
      # empty", which it is not.
      needs_cells <- plot_type %in% c("box", "violin")
      if (needs_cells && is.null(cells)) {
        showNotification(
          "There are no single values to draw, so bars are shown",
          type = "warning", duration = 8, id = "cells-missing"
        )
      }
      draw_as <- if (needs_cells && is.null(cells)) "bar" else plot_type

      if (draw_as == "bar") {
        p <- p + geom_col(
          data = summ, aes(x = .xd, y = Mean, fill = .main_col, group = .xd),
          color = "black", linewidth = 0.3 * lw, width = mark_w)
      } else if (draw_as == "box") {
        p <- p + geom_boxplot(
          data = cells,
          aes(x = .xd, y = Value, fill = .main_col, group = .xd),
          width = mark_w, color = "black", linewidth = 0.3 * lw,
          outlier.shape = NA)
      }
      # "violin" and "superplot" draw no filled main geom - see (b).

      # (b) The violin. ONE implementation, reached two ways: the Violin
      # checkbox, or the Violin plot type (which is exactly "this, with nothing
      # underneath"). Fill opacity is an operator setting either way.
      #
      # WHICH AESTHETIC GROUP OWNS DEPENDS ON THE PLOT TYPE, and this is the
      # only place it varies:
      #   bar / box / violin   fill = Group   (the violin is filled per group)
      #   SuperPlot            color = Group (fill is taken by replicate, so
      #                        Group rides the OUTLINE instead)
      # In SuperPlot this outline is also what puts Group in the legend at all.
      # THE SAME LAYER ON EVERY PLOT TYPE. The outline is always VIOLIN_OUTLINE;
      # the body takes the Group fill, or a neutral grey when the operator has
      # switched that off. There is no SuperPlot special case - fill
      # belongs to Group everywhere, so the violin carries it the same way a
      # bar does.
      # ONE FORM, NOT TWO. The neutral case is not a separate call with
      # a fixed fill; the fill comes from .vi_col either way - the violin's own
      # palette, or the neutral tone repeated. IT DOES NOT SHARE THE BAR'S
      # PALETTE unless the operator leaves it on "Match group".
      show_violin <- (inc_viol || draw_as == "violin") && !is.null(cells)
      if (show_violin) {
        p <- p + geom_violin(
          data = cells,
          aes(x = .xd, y = Value, fill = .vi_col, group = .xd),
          width = mark_w, colour = VIOLIN_OUTLINE,
          alpha = violin_alpha, linewidth = 0.3 * lw,
          scale = "width", trim = TRUE)
      }

      # (c) Individual points, spread by local density so the cloud follows the
      # violin's shape rather than a packing artifact.
      #
      # THE PACKED BEESWARM OPTION IS GONE. It bounded fine once corralled, but
      # its envelope is a consequence of how many points had to fit side by
      # side, not of the density - so a block of tied values became a straight
      # bar exactly where the violin is narrowest, contradicting the outline it
      # sits inside. Measured, mean horizontal offset in the densest y-band
      # against the sparsest: quasirandom 50.4x, packed beeswarm 3.9x.
      #
      # quasirandom's `width` is a HALF-width - measured, 0.18 produced a 0.352
      # total spread - so it takes half the slot allowance to occupy the column.
      #
      # THE SLOT IS THE MEMBER'S SHARE, dodge_w / n_max, the same for every
      # member. It was dodge_w / n_fill, which a condition only one group has
      # drew as a narrow strip inside a double-width violin.
      draw_swarm <- inc_bees && !is.null(cells)
      if (draw_swarm) {
        slot_w   <- dodge_w / n_max
        spread_w <- (slot_w * swarm_frac) / 2

        # Color comes from .pt_col - the replicate palette, or the neutral tone
        # repeated when the tick is off, which is how this layer opts out.
        # SHAPE IS STILL A REAL MAPPING and still has its own scale: only
        # Replicate ever uses it, so there is nothing for it to collide with.
        # Two explicit branches rather than an assembled aes() - aes() is
        # non-standard evaluation, and building one with quote()/do.call()
        # makes where `x_var` gets looked up a matter of luck.
        cell_aes <-
          if (shape_rep) {
            aes(x = .xd, y = Value, colour = .pt_col, shape = Replicate,
                group = .xd)
          } else {
            aes(x = .xd, y = Value, colour = .pt_col, group = .xd)
          }
        cell_args <- list(
          data = cells, mapping = cell_aes,
          width = spread_w, method = "quasirandom",
          size = cell_sz * lw, alpha = cell_alpha, show.legend = show_rep_legend)
        if (!shape_rep)  cell_args$shape  <- cell_fixed_shape
        p <- p + do.call(geom_quasirandom, cell_args)
      }

      # (d, e) Mean ± SEM and the grand-mean crossbar, at each member's centre,
      # drawn above the means after the y axis is set; see
      # add_summary_layers().
      sum_frame <- transform(summ, .xc = .xd, .key = .xd)
      sum_cap_w <- errbar_cap / n_max
      sum_bar_w <- mark_w * 0.7

      # THERE IS NO PHANTOM LEGEND LAYER, AND THE IDEA WAS RETIRED ON EVIDENCE.
      #
      # A zero-opacity color-mapped layer plus guides(override.aes) does work -
      # it was built and measured, a legend key renders at alpha = 0. But seen
      # on a real figure the result is actively misleading: the legend shows a
      # teal key and an orange key while every centre line, error bar and
      # outline in the panel is black. A reader looks for the colored marks
      # the legend promises and there are none.
      #
      # So "Not shown" now means exactly that. Nothing encodes Group, no color
      # scale is created, and no group legend appears - which is honest, and is
      # what the option is for. Use it when Group is obvious from context, or
      # choose "Groups side-by-side" to encode it by position instead.

      # (f) Replicate-mean markers. CIRCLES COLORED BY REPLICATE, ON EVERY
      # PLOT TYPE, from .rep_col - THE SAME PALETTE THE POINTS USE. That sharing
      # is the SuperPlot idiom, not an oversight: a reader judges whether the
      # replicates agree by matching a cloud to its mean marker by color, and
      # splitting the two palettes would cut that link. rep_color changes the
      # shared palette; nothing splits it.
      #
      # SuperPlot markers are not filled shapes (21-24) with fill =
      # Replicate and a black border, which would take the fill scale away
      # from Group and force a separate fill apparatus. The border
      # is an underlay that touches no scale - see add_mean_layers().
      #
      # WHERE EACH MEAN SITS: the centre of the member it belongs to, from
      # dodge_slots(), moved sideways within the member's own width as far as
      # place_means() needs. Placed and drawn after the y axis is set.
      mean_frame   <- transform(raw, .xc = .xd, .key = .xd)
      mean_mark_w  <- mark_w
      mean_violin  <- if (show_violin) transform(cells, .key = .xd) else NULL
      # The discrete axis's default expansion, 0.6 past the outer categories.
      mean_x_range <- c(1 - 0.6, n_slots + 0.6)
    }

    # --- Scales and legends ----------------------------------------------------
    #
    # WHICH VARIABLE OWNS WHICH AESTHETIC:
    #   bar / box / violin   fill = Group      color, shape = Replicate
    #   SuperPlot            fill = Replicate  color = Group, shape = Replicate
    #
    # A SUPERPLOT USED TO CARRY NO LEGEND AT ALL. Its fill scale was Replicate
    # with guide = "none", the Group legend was forced off by legend.position,
    # and Group was encoded by dodge position alone - so the one plot type whose
    # entire purpose is showing replicate structure labelled neither its groups
    # nor its replicates.
    #
    # The replicate legend is opt-in and OFF by default. Published SuperPlots
    # generally omit it: the color coding is there to show whether replicates
    # agree, which reads without naming them, and a second legend crowds the
    # figure. The Group legend is not optional in the same way - there is
    # nowhere else on the figure that group membership appears.
    rep_guide <- if (show_rep_legend) "legend" else "none"

    # BOTH IDENTITY SCALES ARE ALWAYS ADDED, because every layer now maps a
    # resolved color column whether or not it encodes anything - a neutral
    # layer maps one repeated value. Without the scale ggplot would read those
    # hex strings as categories and invent a palette for them.
    #
    # THE GUIDES ARE BUILT BY HAND, because an identity scale infers none.
    # There are two variables to key here, and they sit on different
    # aesthetics, so both legends can coexist:
    #
    #   fill   -> Group      keyed to whichever filled layer is drawn
    #   color -> Replicate  keyed to the shared points/means palette
    #
    # The Mean ± SEM marks also ride `color`. They deliberately get NO key: the
    # color scale carries one guide, Replicate has the better claim to it, and
    # Group is already named by the fill legend. A colored error bar is
    # matching decoration, not a third encoding.
    fills_by_group <- draw_as %in% c("bar", "box") ||
                      (show_violin && col_violin)
    # THE GROUPS ARE NAMED ONCE, by the colored legend or by the row under the
    # axis. By groups has neither to choose: its legend keys the conditions.
    names_as <- input$group_names_as %||% pd$group_names_as
    has_group_guide <- fills_by_group && n_fill > 1 &&
                       (by_groups || identical(names_as, "legend"))

    # The Legend tick decides whether they are named at all. A legend would key
    # nothing when no mark is colored by group, the grey violin that is the
    # SuperPlot's default, so the row names them then, whichever was chosen.
    if (use_separated && (has_group_guide || !show_legend)) blk <- NULL

    # Groups dodged inside each condition, with no legend naming them: name each
    # member on the group row instead. See dodge_members().
    if (show_legend && !use_separated && !by_groups && n_fill > 1 &&
        !has_group_guide) {
      blk <- dodge_members(slots, bar_w)
      # Wrapped after dodge_members() merges neighbours by name, never before.
      if (!is.null(blk)) blk$label <- wrap_label(blk$label)
    }

    # Replicate rides `color`, which a points or means layer may have opted
    # out of, and `shape` on the points alone.
    colors_by_rep <- (draw_swarm && col_points) || (show_dots && col_means)
    shapes_by_rep  <- draw_swarm && shape_rep

    # Which filled layer's palette the Group legend should describe. The main
    # geom if one is drawn, otherwise the violin.
    fill_legend_pal <- if (draw_as %in% c("bar", "box")) main_cols else violin_cols

    # BOTH LEGENDS' KEYS ARE NAMES, wrapped as drawn (wrap_label()). The
    # replicate keys are the replicates' numbers today, which never reach the
    # limit; they are wrapped too so the color and shape guides keep identical
    # labels, which is what lets ggplot merge them into one legend.
    key_names <- wrap_label(names(fill_legend_pal))

    p <- p +
      scale_fill_identity(
        guide  = if (has_group_guide)
                   legend_guide(key_names, grp_size_pt, fig$width, legend_pos)
                 else "none",
        breaks = if (has_group_guide) unname(fill_legend_pal),
        labels = if (has_group_guide) key_names,
        name   = fill_var) +
      scale_colour_identity(
        guide  = if (colors_by_rep && show_rep_legend) "legend" else "none",
        breaks = if (colors_by_rep && show_rep_legend) unname(rep_cols),
        labels = if (colors_by_rep && show_rep_legend) wrap_label(names(rep_cols)),
        name   = "Replicate")

    # SHAPE KEEPS ITS ORDINARY SCALE. Only Replicate ever maps it, so there is
    # nothing for it to collide with and it still produces its own guide.
    if (shapes_by_rep) {
      p <- p + scale_shape_manual(values = rep_shape_vals, guide = rep_guide,
                                  labels = wrap_label, name = "Replicate")
    }

    # Build y-axis label
    y_label <- {
      ytitle <- input$y_axis_title
      units  <- input$plot_units
      lbl <- if (!is.null(ytitle) && nchar(trimws(ytitle)) > 0)
        trimws(ytitle) else "Mean"
      if (show_units && !is.null(units) && nchar(trimws(units)) > 0)
        paste0(lbl, " (", trimws(units), ")")
      else
        lbl
    }

    p <- p + labs(x = NULL, y = y_label)

    # THE SHARED THEME GOES ON FIRST, AND THAT ORDER IS LOAD-BEARING.
    # apply_house_theme() calls theme_classic(), which REPLACES the theme
    # wholesale; a theme() set before it is silently erased.
    #
    # Legend titles appear only when there are TWO legends to tell apart. With
    # one legend the title is redundant clutter; with a Group legend and a
    # Replicate legend side by side, an untitled pair is genuinely ambiguous.
    #
    # A LEGEND ONLY WHEN SOMETHING ON THE PANEL ACTUALLY CARRIES A KEY.
    # n_fill > 1 is not that test. With the violin left grey, Group is mapped to
    # nothing, so counting group levels would reserve legend space for a guide
    # no scale produces. has_group_guide asks the real question: does any
    # visible mark encode Group? (`!is_super` was once in this test too, and
    # switched the legend off for SuperPlots unconditionally.)
    p <- apply_house_theme(
      p,
      title       = title,        title_pt  = title_size_pt,
      axis_pt     = y_ax_size_pt, strip_pt  = x_size_pt,
      legend_pt   = grp_size_pt,  n_pt      = n_size_pt,
      grid_choice = grid_choice,  show_lines = show_lines,
      border_choice = border_choice,
      show_legend = show_legend,
      has_guide   = has_group_guide || show_rep_legend,
      legend_pos  = legend_pos,
      legend_title = show_rep_legend,
      subtitle    = if (show_n) n_label else NULL
    )

    # The axis half, which names y as the measurement axis.
    x_hjust <- if (x_angle == 0) 0.5 else 1
    x_vjust <- if (x_angle == 0) 1 else if (x_angle == 90) 0.5 else 1
    p <- p +
      theme(
        axis.title.y = y_title_el,
        axis.text.x  = element_text(angle = x_angle, hjust = x_hjust,
                                    vjust = x_vjust,
                                    size = x_size_pt, color = "black"),
        axis.text.y  = if (show_y_values)
          element_text(size = y_ax_size_pt, color = "black") else element_blank()
      )

    # ---- The y axis: set limits, a truncation, and room for the brackets ---
    #
    # EVERY Y VALUE THE FIGURE DRAWS, from which the limits are set exactly
    # (y_axis_auto(), shared block). The scale used to find its own range and
    # have a multiplier added for the brackets, and that sum was wrong twice
    # over: the bracket lines are layers, so the range already held them and the
    # multiplier added their height again, while the label above the top line
    # was in neither and could run off the panel.
    cells_drawn <- !is.null(cells) && plot_draws_cells()
    y_ext <- c(if (draw_as == "bar") c(0, summ$Mean),
               if (show_errorbars) c(summ$Mean - summ$SEM, summ$Mean + summ$SEM),
               if (show_dots) raw$Mean,
               if (cells_drawn) cells$Value)
    plan <- y_axis_auto(y_ext, draw_as == "bar", y_min_val, y_max_val,
                        input$y_cut_from, input$y_cut_to,
                        pd$y_cut_share,
                        floor_pad = 0.03, top_pad = 0.08)

    # The panel's height in points, which the brackets and the replicate means
    # both convert through.
    panel_pt <- estimate_panel_pt(
      fig$height, lw, y_ax_size_pt,
      has_title = !is.null(title) && nzchar(trimws(title)), title_size_pt,
      show_n, n_size_pt,
      legend_rows = if (show_legend && legend_pos %in% c("top", "bottom"))
                      has_group_guide + (show_rep_legend && colors_by_rep) else 0,
      grp_size_pt, x_labels, x_size_pt, x_angle,
      group_row = if (NROW(blk) >= 2) max(label_lines(blk$label)) else 0L,
      legend_lines = if (has_group_guide) max(label_lines(key_names)) else 1L,
      group_row_pt = grp_size_pt)

    if (has_brackets) {
      # THE BRACKETS AND THE AXIS ARE FITTED TOGETHER, in drawn units.
      #
      # A label's height is in points; the axis is in data units. The panel's
      # height (estimate_panel_pt()) converts one to the other, and that
      # conversion depends on the axis's own range - which the brackets raise.
      # So: stack them, raise the top to clear the highest label, and repeat
      # until the top stops moving. A few brackets settle in two or three
      # rounds, and many take more. Where they would squeeze the data into under
      # a tenth of the panel, or be taller than it, the axis stays where the data
      # still had about a fifth, those that do not fit are left out, and the line
      # under the plot says how many (bracket_note).
      #
      # THE STEP BETWEEN STACKED BRACKETS IS AT LEAST THE LABEL'S HEIGHT, so a
      # star never sits on the line above; the operator's step percentage is
      # the floor. A typed y maximum is not raised: brackets whose label would
      # pass it are dropped instead, as they always were.
      label_pt  <- 1.35 * bracket_tsz
      nudge_pct <- (num_or(input$bracket_y_nudge, pd$bracket_y_nudge)) / 100
      step_pct  <- (num_or(input$bracket_step, pd$bracket_step))    / 100
      layout_for <- function(pl) {
        u  <- (pl$fwd(pl$hi) - pl$lo) / panel_pt   # drawn units per point
        dt <- pl$fwd(pl$top) - pl$lo              # the data's drawn height
        list(u = u, dt = dt,
             br = stack_brackets(bracket_df, pl, nudge = nudge_pct * dt,
                                 step = max(step_pct * dt, (label_pt + 3) * u)))
      }
      lay <- layout_for(plan)
      kept    <- list(plan = plan, lay = lay)
      settled <- FALSE
      for (round in 1:300) {
        need <- max(lay$br$t) + (label_pt + 2) * lay$u
        tol  <- 1e-6 * lay$dt
        if (plan$fixed_hi || need <= plan$fwd(plan$hi) + tol) {
          settled <- TRUE
          break
        }
        share <- lay$dt / (plan$fwd(plan$hi) - plan$lo)
        if (share < 0.1) break
        if (share > 0.2) kept <- list(plan = plan, lay = lay)
        plan <- y_axis_raise(plan, plan$inv(need))
        lay  <- layout_for(plan)
      }
      if (!settled) {
        plan <- kept$plan
        lay  <- kept$lay
      }
      keep <- lay$br$t + label_pt * lay$u <= plan$fwd(plan$hi) + 1e-6 * lay$dt
      p@meta$fluoromap_brackets_left_out <- sum(!keep)
      bracket_df <- lay$br[keep, , drop = FALSE]
      tip_t      <- bracket_tip * lay$dt
      has_brackets <- nrow(bracket_df) > 0
    }

    # THE REPLICATE MEANS, placed now that the axis is final (place_means()).
    # The panel's width counts a legend beside it.
    if (!is.null(mean_frame)) {
      y_tick_txt <- if (!is.numeric(plan$breaks)) "000"
                    else if (y_percent) scales::label_percent()(plan$breaks)
                    else format(plan$breaks, trim = TRUE)
      side_legend <- show_legend && legend_pos %in% c("left", "right") &&
                     (has_group_guide || (show_rep_legend && colors_by_rep))
      legend_w <- if (side_legend)
                    (widest_line(c(if (has_group_guide) key_names,
                                   if (show_rep_legend) c("Replicate", names(rep_cols)))) *
                       0.55 + 3) * grp_size_pt
                  else 0
      panel_w_pt <- estimate_panel_width_pt(fig$width, lw, y_ax_size_pt, y_tick_txt,
                                            show_y_values, show_titles, y_size_pt,
                                            legend_w)
      p <- add_mean_layers(p, place_means(mean_frame, plan, mean_x_range,
                                          panel_pt, panel_w_pt))
    }
    p <- add_summary_layers(p)

    p <- p + scale_y_continuous(breaks = plan$breaks,
                                labels = axis_value_labels(y_percent)) +
      y_axis_coord(plan)

    # The truncation mark, for save_figure() to draw; see add_axis_cut().
    if (!is.null(plan$cut)) {
      p@meta$fluoromap_cut <- list(npc = plan$npc, lw = 0.45 * lw)
    }

    if (has_brackets) {
      # Manual bracket drawing replaces ggsignif, which mispositions
      # annotations in manual mode (renders one label for the layer
      # instead of one per bracket). Each bracket = horizontal bar +
      # two vertical tips + centered annotation text.
      #
      # The tip is bracket_tip of the data's DRAWN height, measured down from
      # the line in drawn units, so it is the same length above a truncation.
      bdf <- data.frame(
        xmin       = bracket_df$xmin,
        xmax       = bracket_df$xmax,
        y_position = bracket_df$y_position,
        annotation = bracket_df$annotation,
        x_mid      = (bracket_df$xmin + bracket_df$xmax) / 2,
        y_tip      = plan$inv(bracket_df$t - tip_t),
        stringsAsFactors = FALSE
      )

      # Horizontal bracket line
      p <- p + geom_segment(
        data = bdf,
        aes(x = xmin, xend = xmax, y = y_position, yend = y_position),
        inherit.aes = FALSE,
        linewidth = bracket_lwd,
        color = "black"
      )
      # Left tip
      p <- p + geom_segment(
        data = bdf,
        aes(x = xmin, xend = xmin, y = y_position, yend = y_tip),
        inherit.aes = FALSE,
        linewidth = bracket_lwd,
        color = "black"
      )
      # Right tip
      p <- p + geom_segment(
        data = bdf,
        aes(x = xmax, xend = xmax, y = y_position, yend = y_tip),
        inherit.aes = FALSE,
        linewidth = bracket_lwd,
        color = "black"
      )
      # Annotation text (one label per bracket, centered). The size is in
      # POINTS, like every other text size here; geom_text takes millimetres,
      # hence the / .pt.
      p <- p + geom_text(
        data = bdf,
        aes(x = x_mid, y = y_position, label = annotation),
        inherit.aes = FALSE,
        vjust  = -0.3,
        size   = bracket_tsz / .pt,
        color  = "black"
      )
    }

    # THE GROUP ROW, recorded for save_figure() to draw under the axis: the
    # side-by-side blocks, or the dodged members when nothing else names the
    # groups. finish_figure() ignores fewer than two.
    if (!is.null(blk)) {
      p@meta$fluoromap_blocks <- list(blocks = blk, size_pt = grp_size_pt,
                                      lw = 0.45 * lw)
    }

    p
  })

  # --- Reset all plot styling controls to PLOT_DEFAULTS ---
  observeEvent(input$reset_plot_defaults, {
    pd <- PLOT_DEFAULTS
    # The title stays: it says what the experiment is, not how the plot looks,
    # and it names the download.
    updateTextInput(session,    "y_axis_title",      value = pd$y_axis_title)
    updateTextInput(session,    "plot_units",         value = pd$units)
    updateSelectInput(session,  "plot_order_mode",    selected = pd$order_mode)
    updateNumericInput(session, "facet_spacing",      value = pd$facet_spacing)
    updateNumericInput(session, "plot_title_size",    value = pd$title_size)
    updateNumericInput(session, "y_font_size",        value = pd$y_title_size)
    updateNumericInput(session, "y_axis_text_size",   value = pd$y_axis_size)
    updateNumericInput(session, "x_font_size",        value = pd$x_size)
    updateNumericInput(session, "group_font_size",    value = pd$group_size)
    updateNumericInput(session, "n_font_size",        value = pd$n_size)
    updateSelectInput(session,  "n_count_case",       selected = pd$n_case)
    updateTextInput(session,    "n_count_descriptor", value = pd$n_descriptor)
    updateTextInput(session,    "n_count_cell_descriptor", value = pd$n_cell_descriptor)
    updateSelectInput(session,  "plot_color",         selected = pd$color)
    updateSelectInput(session,  "rep_color",          selected = pd$rep_color)
    updateSelectInput(session,  "neutral_tone",       selected = pd$neutral_tone)
    updateSelectInput(session,  "plot_gridlines",     selected = pd$gridlines)
    updateSelectInput(session,  "plot_border",        selected = pd$border)
    updateSelectInput(session,  "legend_pos",         selected = pd$legend_pos)
    updateSelectInput(session,  "group_names_as",     selected = pd$group_names_as)
    updateSelectInput(session,  "x_label_angle",      selected = pd$x_label_angle)
    updateNumericInput(session, "bar_width",           value = pd$bar_width)
    updateNumericInput(session, "dot_size",            value = pd$dot_size)
    updateNumericInput(session, "dot_opacity",         value = pd$dot_opacity)
    updateNumericInput(session, "cell_dot_size",       value = pd$cell_dot_size)
    updateNumericInput(session, "cell_dot_opacity",    value = pd$cell_dot_opacity)
    updateNumericInput(session, "swarm_width",         value = pd$swarm_width)
    updateNumericInput(session, "violin_opacity",      value = pd$violin_opacity)
    updateNumericInput(session, "mean_marker_size",    value = pd$mean_marker_size)
    updateNumericInput(session, "errbar_cap_width",    value = pd$errbar_cap)
    # Shadow and state move with the push, same reason as the restore path
    # below: the reconciler must not fire on the echo and re-derive layers the
    # defaults have already stated.
    seen_plot_type <<- pd$plot_type
    plot_layers$beeswarm <- isTRUE(pd$include_beeswarm)
    plot_layers$violin   <- isTRUE(pd$include_violin)
    updateSelectInput(session,  "plot_type",           selected = pd$plot_type)
    updateCheckboxInput(session, "include_beeswarm",   value = pd$include_beeswarm)
    updateCheckboxInput(session, "include_violin",     value = pd$include_violin)
    updateCheckboxInput(session, "shape_by_replicate", value = pd$shape_by_replicate)
    updateNumericInput(session, "mean_opacity",        value = pd$mean_opacity)
    updateSelectInput(session,  "mean_outline",        selected = pd$mean_outline)
    updateNumericInput(session, "mean_spread",         value = pd$mean_spread)
    updateCheckboxInput(session, "replicate_lines",    value = pd$replicate_lines)
    updateNumericInput(session, "replicate_lines_width",  value = pd$replicate_lines_width)
    updateSelectInput(session,  "replicate_lines_border", selected = pd$replicate_lines_border)
    updateCheckboxInput(session, "color_means_by_rep",   value = pd$color_means_by_rep)
    updateCheckboxInput(session, "color_points_by_rep",  value = pd$color_points_by_rep)
    updateCheckboxInput(session, "color_violin_by_group", value = pd$color_violin_by_group)
    updateCheckboxInput(session, "color_mean_by_group",   value = pd$color_mean_by_group)
    updateSelectInput(session,  "violin_color",        selected = pd$violin_color)
    updateSelectInput(session,  "mean_color",          selected = pd$mean_color)
    updateCheckboxInput(session, "show_replicate_legend", value = pd$show_replicate_legend)
    updateTextInput(session,    "y_min",               value = pd$y_min)
    updateTextInput(session,    "y_max",               value = pd$y_max)
    updateTextInput(session,    "y_cut_from",          value = pd$y_cut_from)
    updateTextInput(session,    "y_cut_to",            value = pd$y_cut_to)
    updateCheckboxInput(session, "plot_axis_lines",   value = pd$axis_lines)
    updateCheckboxInput(session, "plot_y_title",      value = pd$y_title)
    updateCheckboxInput(session, "plot_y_values",     value = pd$y_values)
    updateCheckboxInput(session, "plot_y_percent",    value = pd$y_percent)
    updateCheckboxInput(session, "plot_y_units",      value = pd$y_units)
    updateCheckboxInput(session, "plot_errorbars",    value = pd$errorbars)
    updateCheckboxInput(session, "mean_marker",       value = pd$mean_marker)
    updateCheckboxInput(session, "plot_dots",         value = pd$dots)
    updateCheckboxInput(session, "plot_n_count",      value = pd$n_count)
    updateCheckboxInput(session, "plot_legend",       value = pd$legend)
    updateCheckboxInput(session, "bracket_show",      value = pd$bracket_show)
    updateSelectInput(session,  "bracket_threshold",  selected = pd$bracket_threshold)
    updateSelectInput(session,  "bracket_label",      selected = pd$bracket_label)
    updateNumericInput(session, "bracket_tip",        value = pd$bracket_tip)
    updateNumericInput(session, "bracket_lwd",        value = pd$bracket_lwd)
    updateNumericInput(session, "bracket_text_sz",    value = pd$bracket_text_sz)
    updateNumericInput(session, "bracket_y_nudge",    value = pd$bracket_y_nudge)
    updateNumericInput(session, "bracket_step",       value = pd$bracket_step)
    updateNumericInput(session, "export_width",       value = pd$export_width)
    updateNumericInput(session, "export_height",      value = pd$export_height)
    updateSelectInput(session,  "export_dpi",         selected = pd$export_dpi)
    updateSelectInput(session,  "export_format",      selected = pd$export_format)
  })

  # --- Plot size preset ------------------------------------------------------
  #
  # NOT A SETTING, and not in the settings file, PLOT_DEFAULTS or the reset:
  # the dropdown names whichever preset the size, text-size and bracket-size
  # fields match, and those fields are what the figure, the settings file and
  # a restore read. See matching_preset() in the shared block. The same two
  # observers as Measurement processing's, over PRESET_FIELDS.
  #
  # shown_preset IS WHAT THIS SESSION LAST PUT IN THE DROPDOWN, held in state
  # because R's copy of the input lags the browser (Shiny rulebook, "Pushing a
  # value to the browser and reading it back"). Every decision below is made
  # from it, never from input$plot_size_preset, which may still hold the
  # value being replaced.
  shown_preset <- reactiveVal(matching_preset(PRESET_DEFAULT_FIELDS))

  # FIELDS -> DROPDOWN. Whenever a size field changes - typed, restored, reset
  # or pushed by a preset - name the preset they now match, or, when they
  # match none, empty the box so it shows its grey Custom placeholder.
  #
  # EMPTYING THE BOX IS WHAT KEEPS A PRESET CHOOSABLE AGAIN. The browser sends
  # the emptied value, so choosing the very preset the fields were edited away
  # from is a change and reapplies it (measured in Measurement processing).
  observe({
    v <- lapply(PRESET_FIELDS, function(id) input[[id]])
    k <- matching_preset(v, prefer = isolate(shown_preset()))
    if (!identical(k, isolate(shown_preset()))) {
      shown_preset(k)
      updateSelectizeInput(session, "plot_size_preset",
                           selected = if (identical(k, "custom")) character(0) else k)
    }
  })

  # DROPDOWN -> FIELDS. A preset chosen by hand pushes its values, the
  # bracket labels' included; the fields' echo then reaches the observer
  # above, which finds them matching and does nothing.
  #
  # An echo of a value this session pushed equals shown_preset and is ignored,
  # and so is the empty box, which is not a choice.
  observeEvent(input$plot_size_preset, {
    key <- input$plot_size_preset
    if (identical(key, isolate(shown_preset()))) return()
    pr <- FIGURE_PRESETS[[key]]
    if (is.null(pr)) return()
    shown_preset(key)
    updateNumericInput(session, "export_width",     value = pr$width)
    updateNumericInput(session, "export_height",    value = pr$height)
    updateNumericInput(session, "plot_title_size",  value = pr$title)
    updateNumericInput(session, "y_font_size",      value = pr$y_title)
    updateNumericInput(session, "y_axis_text_size", value = pr$y_axis)
    updateNumericInput(session, "x_font_size",      value = pr$x)
    updateNumericInput(session, "group_font_size",  value = pr$group)
    updateNumericInput(session, "n_font_size",      value = pr$n)
    updateNumericInput(session, "bracket_text_sz",  value = pr$bracket)
  }, ignoreInit = TRUE)

  # --- plot type -> layer state ---------------------------------------------
  #
  # The policy itself is reconcile_layers() at the top of the file. This is
  # only the wiring, and two details in it are load-bearing.
  #
  # priority = 100 SO THIS SETTLES THE STATE BEFORE ANYTHING DRAWS. Outputs are
  # created by ShinySession$defineOutput with a plain observe() and therefore
  # sit at priority 0, so a higher number is guaranteed to run first within the
  # same flush. Without it the order is registration order — which happens to
  # be correct today only because this block sits above output$summary_plot,
  # and would invert silently if either moved. This is what collapses the type
  # switch from two renders to one, and the render it removes is the
  # inconsistent one.
  #
  # THE SHADOW, NOT ignoreInit, IS WHAT STOPS A SPURIOUS FIRST RUN. It is also
  # updated BEFORE the restore guard, deliberately: during a restore the type
  # genuinely has changed and the shadow must track it, or this would fire
  # again the moment restore_step went idle and undo the restored layers.
  #
  # restore_step is read plainly rather than through isolate() because an
  # observeEvent handler body is already isolated; it is a check, not a
  # dependency.
  observeEvent(input$plot_type, {
    ty <- input$plot_type
    if (is.null(ty) || identical(ty, seen_plot_type)) return()
    seen_plot_type <<- ty

    # A restore pushes plot_type and the checkboxes together and is entitled to
    # combinations this function would override — "Bar with a violin overlay"
    # is a legitimate saved figure. Let the restore's own pushes stand; their
    # echoes reach plot_layers through the bridges below.
    if (restore_step() != "idle") return()

    want <- reconcile_layers(ty, list(beeswarm = plot_layers$beeswarm,
                                      violin   = plot_layers$violin))

    # State first: from here the figure is already correct.
    plot_layers$beeswarm <- want$beeswarm
    plot_layers$violin   <- want$violin

    # Then cosmetics. Nothing downstream waits on these landing.
    updateCheckboxInput(session, "include_beeswarm", value = want$beeswarm)
    updateCheckboxInput(session, "include_violin",   value = want$violin)
  }, ignoreInit = TRUE, priority = 100)

  # --- checkbox -> layer state ----------------------------------------------
  #
  # The only place a layer input is read. One way, and deliberately unguarded
  # by restore_step: an echo is an echo, and if it carries a restored value
  # then applying it is exactly right. Guarding here would be a silent data
  # loss rather than a safety net — input_news() assigns its shadow BEFORE
  # returning, so a discarded echo is marked seen and never arrives anywhere.
  #
  # Nothing loops. The echo of a value this session just pushed is identical to
  # what plot_layers already holds, and ReactiveValues$set returns early on an
  # identical value, so the state -> UI -> state trip dies on the first repeat.
  local({
    for (id in c("include_beeswarm", "include_violin")) local({
      this <- id
      key  <- sub("^include_", "", this)
      observe({
        v <- input_news(this)
        if (is.null(v)) return()
        plot_layers[[key]] <- isTRUE(v)
      })
    })
  })

  # Render the plot.
  #
  # THE PREVIEW IS THE EXPORT, drawn by save_figure() at screen resolution - see
  # preview_spec() in the shared block. A renderImage rather than a renderPlot,
  # because renderPlot's resolution is fixed when the output is created and so
  # could only ever preview an 8 x 6 in figure.
  output$summary_plot <- renderImage({
    # NEVER DRAW WHILE THE CONTAINER IS HIDDEN.
    #
    # When this was a renderPlot, its device took its size from the container,
    # and a container the conditionalPanel is still hiding reports width 0 to
    # the client whatever its CSS says - a display:none element has no box. The
    # device failed with "invalid 'width' argument", and under webR that
    # failure took the R process down: the websocket stayed open, the page
    # looked alive, and every later click did nothing. It bit at one moment:
    # Run Analysis reveals the panel AND un-suspends this output in the same
    # flush, so the first draw used the size the client last reported - zero.
    # Local runApp could not reproduce it (ragg tolerates the zero width).
    #
    # The renderImage sizes its own device from the export, so that failure
    # cannot recur here. The guard stays: it is still the client's own
    # statement that the plot can be seen, and a render nobody can see is the
    # slowest wasted work this app can do under webR. The output re-renders by
    # itself once the browser reports a real width.
    w <- session$clientData$output_summary_plot_width
    req(!is.null(w), w > 0)
    p <- req(summary_plot_obj())

    size <- figure_size(input$export_width, input$export_height, PLOT_DEFAULTS)
    spec <- preview_spec(size$width, size$height,
                         session$clientData$pixelratio %||% 1)
    path <- tempfile(fileext = ".png")
    save_figure(p, path, size$width, size$height, spec$dpi)
    list(src = path, contentType = "image/png",
         width = spec$width, height = spec$height,
         alt = "Preview of the exported figure")
  }, deleteFile = TRUE)

  # A SIGNIFICANT PAIR WITH NO BRACKET READS AS NOT SIGNIFICANT, so the ones that
  # did not fit are counted here (the bracket fit in summary_plot_obj()).
  output$bracket_note <- renderUI({
    n <- tryCatch(summary_plot_obj()@meta$fluoromap_brackets_left_out,
                  error = function(e) NULL)
    if (is.null(n) || n == 0) return(NULL)
    tags$p(style = "color: #8a6d3b; font-size: 0.85em; margin-top: 6px;",
           paste0(n, if (n == 1) " bracket does" else " brackets do",
                  " not fit and ", if (n == 1) "is" else "are", " left out. ",
                  if (is.na(parse_axis_number(input$y_max))) "Make the figure taller"
                  else "Raise the Y maximum",
                  " or the bracket text smaller to show ",
                  if (n == 1) "it" else "them"))
  })

  # ===========================================================================
  # STATISTICS
  # ===========================================================================
  # Decision-tree UI determines the appropriate statistical test from five
  # inputs: comparison axis, reference mode, pairing, normality, correction.
  # "No test" on the comparison axis means no statistics at all.
  #
  # THE SETTINGS ARE SERVER STATE, stat_state. The dropdowns are a view of it:
  # each has exactly one reader below, and nothing else reads input$stat_*.
  # They used to live only in the browser, which three things could not survive:
  #   - Run Analysis now runs the statistics, and a settings restore runs its own
  #     analysis before its pushes reach the browser, so neither could read the
  #     settings back from the dropdowns
  #   - with Show all tests off the test was derived by pushing to the browser,
  #     so input$stat_test trailed the pairing and normality it came from
  #   - the reference dropdown was rebuilt with no selected value, so a drag or
  #     a rename snapped it back to its first level
  #
  # THERE IS NO RUN STATISTICS BUTTON. Run Analysis snapshots the data and runs
  # the statistics on that snapshot in the same observer (run_statistics()), so
  # a figure and its brackets always come from one moment. An operator who
  # wants no statistics leaves Compare at No test.
  #
  # The settings, the count and the note describe the NEXT run and read the
  # current pooled data. The results table and the brackets describe the LAST
  # run, and a drag does not clear them: order changes which level is listed
  # first, never a p-value.
  #
  # Data flow:
  #   dropdowns -> one reader each -> stat_state -> stats_spec()
  #     -> [Run Analysis] compute_statistics() on the snapshot
  #       -> stat_results_data (the table), stat_run (the spec, any reason)
  #         -> stat_results_ui, stat_results_table
  #         -> bracket_data -> brackets in summary_plot_obj
  # ===========================================================================

  # The test the next run uses, and the whole spec it runs. Plain functions:
  # called inside a render or an observer, their reads subscribe the caller.
  effective_test <- function() {
    effective_test_of(list(compare     = stat_state$compare,
                           show_all    = stat_state$show_all,
                           chosen_test = stat_state$chosen_test,
                           paired      = stat_state$paired,
                           normality   = stat_state$normality))
  }

  stats_spec <- function() {
    test <- effective_test()
    if (identical(test, "none")) return(list(test = "none"))
    # NONE CHOSEN IS THE FIRST ONE, which is what the list shows. The browser
    # does not send again a value it has already sent, so after settings saved
    # without a reference the list showed one that was not in force.
    ref <- stat_state$ref_level
    if (identical(stat_state$ref_mode, "reference") && !nzchar(ref)) {
      ref <- tryCatch(next_run_ref_levels(stat_state$compare)[1],
                      error = function(e) NA_character_)
      if (length(ref) != 1L || is.na(ref)) ref <- ""
    }
    list(test       = test,
         compare    = stat_state$compare,
         ref_mode   = stat_state$ref_mode,
         ref_level  = if (identical(stat_state$ref_mode, "reference")) ref else NULL,
         correction = stat_state$correction)
  }

  # The test the test dropdown names, which is what the settings file records:
  # the test effective_test() runs, or with No test chosen, the one it would run
  # once a comparison is picked.
  dropdown_test <- function() {
    compare <- stat_state$compare
    effective_test_of(list(
      compare     = if (identical(compare, "none")) "between" else compare,
      show_all    = stat_state$show_all,
      chosen_test = stat_state$chosen_test,
      paired      = stat_state$paired,
      normality   = stat_state$normality))
  }

  # The reference levels the next run can offer for a comparison, in the order
  # the plot will draw them.
  next_run_ref_levels <- function(compare) {
    switch(compare,
      within  = effective_cond_levels(),
      between = effective_group_levels(),
      all     = {
        pairs <- unique(pooled_data()[, c("Group", "Condition")])
        pairs <- pairs[order(match(pairs$Group, effective_group_levels()),
                             match(pairs$Condition, effective_cond_levels())), ]
        cell_label(pairs$Group, pairs$Condition)
      },
      character(0))
  }

  # --- UI -> state: one reader per statistics input ---------------------------
  #
  # A value is applied only when the browser changed it (input_news()) AND it
  # differs from state. The second test is what keeps a restore standing. The
  # restore assigns state, then pushes the dropdowns; each echo equals the state
  # it was pushed from, so its reader stays silent. An operator's change differs
  # from state and is applied, with its side effects. Comparing against the
  # input shadow instead would read a restore's echo as a fresh change.
  #
  # restore_step is checked through isolate(), as the per-replicate bridges do:
  # belt and braces against a stale echo sent just before a file loaded.
  #
  # accept() decides whether a value may be written at all. on_change() runs
  # after it is, isolated, for side effects that belong to an operator's change
  # and never to an echo.
  #
  # PRIORITY ABOVE THE RUN. When a dropdown change and a Run Analysis click reach
  # R in one flush, observers of equal priority run in the order they were
  # invalidated. Measured with the click queued first: without a priority the run
  # used the test from before the change (Welch), and with it the new one
  # (Wilcoxon). At a higher priority every reader has written state before any
  # run reads it, whatever order the browser sent them in.
  bind_stat_input <- function(id, key, coerce = identity,
                              accept = function() TRUE, on_change = NULL) {
    force(id); force(key); force(coerce); force(accept); force(on_change)
    observe({
      v <- input_news(id)
      if (is.null(v) || isolate(restore_step()) != "idle") return()
      v <- coerce(v)
      if (identical(v, isolate(stat_state[[key]])) || !isTRUE(isolate(accept()))) return()
      stat_state[[key]] <- v
      if (!is.null(on_change)) isolate(on_change(v))
    }, priority = 10)
  }

  bind_stat_input("stat_compare", "compare", on_change = function(v) {
    # A reference belongs to its comparison: a condition name means nothing in a
    # list of groups. Switching comparison clears a reference the new list does
    # not hold, so that list opens on its first level rather than flagging a
    # name from another list as missing.
    ref <- stat_state$ref_level
    if (!identical(v, "none") && nzchar(ref) && !ref %in% next_run_ref_levels(v)) {
      stat_state$ref_level <- ""
    }
  })
  bind_stat_input("stat_ref_mode",   "ref_mode")
  bind_stat_input("stat_ref_level",  "ref_level")
  bind_stat_input("stat_paired",     "paired")
  bind_stat_input("stat_normality",  "normality")
  bind_stat_input("stat_correction", "correction")

  bind_stat_input("show_all_tests", "show_all", coerce = isTRUE,
                  on_change = function(v) {
    # Opening the full list keeps the test last chosen from it only while that
    # test still fits the pairing and normality; otherwise the list opens on the
    # test those settings derive, which is the one the dropdown was showing.
    if (!isTRUE(v)) return()
    p <- TEST_PARAMS[[stat_state$chosen_test]]
    fits <- !is.null(p) && identical(p$paired, stat_state$paired) &&
            identical(p$normality, stat_state$normality)
    if (!fits) {
      stat_state$chosen_test <- effective_test_of(list(
        compare   = if (identical(stat_state$compare, "all")) "all" else "between",
        show_all  = FALSE,
        paired    = stat_state$paired,
        normality = stat_state$normality))
    }
  })

  # With the full list open the dropdown is a choice, and choosing a test sets
  # the pairing and normality that describe it. With it closed the dropdown only
  # shows the derived test, and its echo is not a choice.
  bind_stat_input("stat_test", "chosen_test",
                  accept = function() stat_state$show_all,
                  on_change = function(v) {
    p <- TEST_PARAMS[[v]]
    if (is.null(p)) return()
    stat_state$paired    <- p$paired
    stat_state$normality <- p$normality
    updateSelectInput(session, "stat_paired",    selected = p$paired)
    updateSelectInput(session, "stat_normality", selected = p$normality)
  })

  # --- State -> the test dropdown and the pairing control ---------------------
  #
  # The test dropdown shows the test the next run uses: with Show all tests on,
  # the full list (only the unpaired tests for every-to-every) with the chosen
  # test selected; otherwise the one derived test as a single option. Pushes are
  # cosmetic, since the run reads effective_test() and never the dropdown, and a
  # push that changes nothing sends nothing back.
  observe({
    compare <- stat_state$compare
    if (isTRUE(stat_state$show_all)) {
      choices  <- if (identical(compare, "all")) UNPAIRED_TESTS else ALL_TESTS
      chosen   <- stat_state$chosen_test
      selected <- if (chosen %in% choices) chosen else unname(choices[1])
    } else {
      derived <- effective_test()
      if (identical(derived, "none")) return()
      choices  <- setNames(derived, names(ALL_TESTS)[ALL_TESTS == derived])
      selected <- derived
    }
    updateSelectInput(session, "stat_test", choices = choices, selected = selected)
  })

  # Every-to-every cannot pair: it forces Unpaired, in state, and greys the
  # pairing control out.
  observeEvent(stat_state$compare, {
    is_all <- identical(stat_state$compare, "all")
    if (is_all && !identical(stat_state$paired, "no")) {
      stat_state$paired <- "no"
      updateSelectInput(session, "stat_paired", selected = "no")
    }
    session$sendCustomMessage("toggleStatsPaired", list(enabled = !is_all))
  })

  # --- Readouts: they describe the NEXT run -----------------------------------

  # Reference level selector
  #
  # RENDERED FROM STATE. The choices are the next run's levels, and the selected
  # value is the reference in stat_state, so a drag or a rename that rebuilds the
  # list keeps the reference. Built with no selected value, a rebuilt list
  # selected its first level, and the browser sent that back as the reference
  # (measured: after a drag, the new first level). A reference the list no
  # longer holds, such as a condition renamed since it was chosen, is kept and
  # shown as missing, never replaced, and the note says the statistics will be
  # skipped. Renames are not carried into it: they are entered one replicate at a
  # time, so a rename passes through a state where both names exist.
  #
  # ui_resync() re-renders it after a settings restore assigns a reference.
  output$stat_ref_level_ui <- renderUI({
    compare <- stat_state$compare
    req(compare != "none")
    ui_resync()
    choices <- next_run_ref_levels(compare)
    req(length(choices) > 0)
    ref <- isolate(stat_state$ref_level)
    if (nzchar(ref) && !ref %in% choices) {
      choices  <- c(setNames(choices, choices),
                    setNames(ref, paste0(ref, " (missing)")))
      selected <- ref
    } else {
      selected <- if (nzchar(ref)) ref else choices[[1]]
    }
    selectInput("stat_ref_level", NULL, choices = choices, selected = selected,
                width = "180px")
  })

  # How many comparisons the next run makes.
  output$stat_comparison_count <- renderUI({
    spec <- stats_spec()
    if (identical(spec$test, "none")) return(NULL)
    n_cmp <- count_comparisons(pooled_data(), spec)
    tags$span(
      paste0(n_cmp, " comparison", if (n_cmp != 1) "s"),
      style = "font-size: 0.85em; color: #666; display: block; margin-top: -4px;"
    )
  })

  # What few replicates cannot show. It skips nothing.
  output$stat_n_warning <- renderUI({
    if (identical(stat_state$compare, "none")) return(NULL)
    n    <- pooled_summary()$n
    test <- effective_test()
    # THE SMALLEST P-VALUE A RANK OR PERMUTATION TEST CAN GIVE at the largest n
    # here. With 3 replicates it is 0.10, or 0.25 paired, so nothing can be
    # significant whatever the data. This card once advised such a test there.
    most  <- max(n)
    least <- switch(test,
      wilcoxon     = 2 / 2^most,
      mann_whitney = ,
      ks           = ,
      permutation  = 2 / choose(2 * most, most),
      0)
    if (least <= 0.05) return(NULL)
    tags$p(style = "color: #8a6d3b; font-size: 0.85em; font-style: italic;",
           paste0("With ", most, " replicates this test cannot give a p-value below ",
                  formatC(least, format = "f", digits = 2)))
  })

  # Why the next run will skip its statistics, if it will.
  #
  # THE ONE PLACE A SPEC'S PROBLEM IS SHOWN. It replaces the paired-validation
  # warning, which said this for one of the cases, and the disabled Run
  # statistics button, which said nothing at all.
  output$stat_note <- renderUI({
    spec <- stats_spec()
    if (identical(spec$test, "none")) return(NULL)
    reason <- stats_skip_reason(pooled_data(), spec)
    if (is.null(reason)) return(NULL)
    tags$p(style = "color: #d9534f; font-size: 0.85em; margin-bottom: 8px;",
           paste(reason, "Statistics will be skipped."))
  })

  # --- Run --------------------------------------------------------------------

  # Run the statistics spec on the data the analysis just snapshotted, and store
  # what ran. Called by Run Analysis and by the settings restore's run, in the
  # observer that took the snapshot, so the results come from the same moment as
  # the figure. isolate(): both callers are observers, and a run must not
  # subscribe them to the settings.
  #
  # A FAILURE HERE NEVER TAKES THE ANALYSIS WITH IT. Both callers set
  # analysis_complete() first, and any error becomes the stored reason: an error
  # left to escape an observer closes the session.
  #
  # The data is stats_data(), below, not transformed_data().
  run_statistics <- function() {
    isolate({
      spec <- stats_spec()
      out  <- tryCatch(
        compute_statistics(
          if (identical(spec$test, "none")) NULL else stats_data(), spec),
        error = function(e) list(
          results = NULL,
          reason  = paste0("The statistics could not run: ",
                           conditionMessage(e), "."))
      )
      stat_results_data(out$results)
      stats_complete(!is.null(out$results))
      stat_run(list(spec = spec, reason = out$reason))
    })
  }

  # The snapshot the statistics run on, levelled against its OWN names.
  #
  # NOT transformed_data(). That levels the snapshot against pooled_conditions()
  # and pooled_groups(), whose stores only catch up in the flush after the rename
  # and include maps change, and a settings restore changes the maps and runs the
  # statistics in one observer. Measured: a restore that undid a rename ran its
  # statistics against the old names, turned the restored condition's rows into
  # NA, and stored comparisons against an empty level, with n inflated from 3 to 6
  # and 9 and every p-value NA. The snapshot's own names are always current, and
  # the drag order still decides which level is listed first.
  stats_data <- function() {
    snap <- analyzed_snapshot()
    if (is.null(snap) || nrow(snap) == 0) return(NULL)
    snap |>
      mutate(
        Condition = factor(Condition, levels = reconcile_levels(
          stored_cond_order(), unique(snap$Condition))),
        Group     = factor(Group, levels = reconcile_levels(
          stored_group_order(), unique(snap$Group)))
      ) |>
      arrange(Group, Condition, Replicate)
  }

  # Assign the statistics settings a settings file carries, before the restore's
  # own run uses them. Each field is checked against the values its control
  # allows and falls back to STAT_DEFAULTS. A statistics block that is not a list
  # is treated as absent: $ on anything else in a hand-edited file is an error,
  # and it would stop the whole restore rather than this part of it.
  #
  # THE FILE'S COMPARISON IS RESTORED AS SAVED, No test included, and the
  # restore's run then runs it, so a saved analysis comes back with its tests
  # and brackets. The writer records the state the last run ran (Download is
  # unavailable while run_stale()). A saved reference the loaded data lacks is
  # kept and shown as missing, and the run skips the statistics and says why.
  #
  # The file records the test the dropdown showed, not whether the full list was
  # open. It was open exactly when that test is not the one the pairing and
  # normality derive, as for Kolmogorov-Smirnov or the permutation test.
  restore_statistics <- function(ps) {
    s <- if (is.list(ps$statistics)) ps$statistics else list()
    valid_field <- function(key) {
      v <- s[[key]]
      if (is.character(v) && length(v) == 1 && v %in% STAT_CHOICES[[key]]) v
      else STAT_DEFAULTS[[key]]
    }

    saved_compare <- valid_field("compare")
    paired        <- valid_field("paired")
    normality     <- valid_field("normality")
    test          <- s$test
    if (!(is.character(test) && length(test) == 1 && test %in% ALL_TESTS)) {
      test <- STAT_DEFAULTS$chosen_test
    }
    derived <- effective_test_of(list(
      compare   = if (identical(saved_compare, "none")) "between" else saved_compare,
      show_all  = FALSE,
      paired    = paired,
      normality = normality))
    ref <- s$ref_level

    stat_state$compare     <- saved_compare
    stat_state$ref_mode    <- valid_field("ref_mode")
    stat_state$ref_level   <- if (is.character(ref) && length(ref) == 1) ref else ""
    stat_state$paired      <- paired
    stat_state$normality   <- normality
    stat_state$correction  <- valid_field("correction")
    stat_state$show_all    <- !identical(test, derived)
    stat_state$chosen_test <- test
  }

  # --- Results: they describe the LAST run ------------------------------------
  output$stat_results_ui <- renderUI({
    run <- stat_run()
    if (is.null(run) || identical(run$spec$test, "none")) return(NULL)

    # A section heading of its own, at the page's h4. It was an h5 inside the
    # Statistics section; below the plot, "Results" alone would read as the
    # plot's.
    heading <- h4("Test results", style = "margin-bottom: 12px;")

    # A run that skipped its statistics says why, where its table would be.
    if (!is.null(run$reason)) {
      return(tagList(
        hr(), heading,
        tags$p(style = "color: #d9534f; font-size: 0.85em;",
               paste(run$reason, "Statistics were skipped."))
      ))
    }

    results <- stat_results_data()
    req(results)

    # THE CAPTION NAMES THE CORRECTION THE RESULTS WERE COMPUTED WITH. It read
    # the live dropdown, so changing the correction after a run relabelled
    # unadjusted p-values as adjusted (measured).
    correction <- run$spec$correction
    tagList(
      hr(),
      heading,
      tags$p(
        style = "font-size: 0.85em; color: #666; font-style: italic;",
        # The test that was asked for. The first row's own record named that row's
        # error, or R's name for the test, over every other row.
        paste0(names(ALL_TESTS)[match(run$spec$test, ALL_TESTS)], ", ",
               switch(correction,
                 holm       = "p-values corrected with Holm",
                 bonferroni = "p-values corrected with Bonferroni",
                 BH         = "p-values corrected with Benjamini-Hochberg",
                 "p-values not corrected"))
      ),
      DTOutput("stat_results_table")
    )
  })

  output$stat_results_table <- renderDT({
    req(stat_results_data())
    results <- stat_results_data()

    display <- data.frame(
      Context = switch(results$Compare_Mode[1],
        "within"  = paste0("Group: ", results$Group1),
        "between" = paste0("Condition: ", results$Condition1),
        "all"     = rep("", nrow(results))
      ),
      `Level 1` = if (results$Compare_Mode[1] == "between")
        results$Group1 else results$Condition1,
      `Level 2` = if (results$Compare_Mode[1] == "between")
        results$Group2 else results$Condition2,
      n1 = results$n1,
      n2 = results$n2,
      Statistic = round(results$Statistic, 4),
      p = formatC(results$p.value, format = "g", digits = 4),
      `p (adj)` = formatC(results$p.adj, format = "g", digits = 4),
      Sig = results$Sig,
      check.names = FALSE,
      stringsAsFactors = FALSE
    )

    # Why a comparison has no p-value, only where one has none
    if (anyNA(results$p.value)) display$Note <- stat_notes(results)

    # For "all" mode, show full cell names and drop empty Context column
    if (all(display$Context == "")) {
      display$`Level 1` <- cell_label(results$Group1, results$Condition1)
      display$`Level 2` <- cell_label(results$Group2, results$Condition2)
      display$Context <- NULL
    }

    # NOT routed through dt_table(): every column here is already formatted to
    # its own rule \u2014 Statistic rounded, both p-value columns through formatC at
    # 4 significant figures \u2014 so applying formatSignif on top would re-format
    # strings that are deliberately not numbers, and silently undo the "p <
    # 0.001" style formatting the stats section produces.
    datatable(
      display,
      options  = list(pageLength = 15, autoWidth = FALSE, dom = "tip"),
      rownames = FALSE,
      style    = "default",
      class    = "display compact"
    )
  })

  # ===========================================================================
  # EXPORT
  # ===========================================================================
  # One download: a zip named for the plot title, holding
  #
  #   Plot.<format>          the figure
  #   Summary.csv            one row per Group x Condition, statistics across
  #                          the replicate means: the bars, the error bars and
  #                          what the tests compare. n counts replicates
  #   Replicate means.csv    one row per replicate x Group x Condition: that
  #                          replicate's cells summarised, with its date and
  #                          Outlier_Test. The dots. n counts cells
  #   Test results.csv       one row per comparison, as on the page, only when
  #                          the last run ran a test (stat_export())
  #   Settings.json          everything a restore needs
  #   Source data/           every replicate file as it was uploaded,
  #                          "Replicate <n> - <its name>.csv"
  #   Outliers.csv           only when the last run's fence removed cells
  #
  # "Replicate means" WAS "Replicate Data", the name Measurement processing
  # gives its per-cell export - the file this app reads. Two files of different
  # shapes under one name, with the brackets that used to follow it gone, could
  # not be told apart in a folder.
  # ===========================================================================

  # The button, live or grayed out. download_block() says why it is grayed.
  #
  # A REAL DISABLED ELEMENT, NEVER THE LIVE LINK STYLED GRAY: the download is an
  # ordinary GET behind the link's href, so a gray link would still download.
  # THE TITLE IS ON A WRAPPER: Bootstrap gives a disabled .btn
  # pointer-events: none, so a title on the button itself never shows (Shiny
  # rulebook). Both as in Measurement processing's Download.
  output$download_ui <- renderUI({
    reason <- download_block()
    look <- paste0("white-space: nowrap; flex-shrink: 0; ",
                   "font-size: 16px; padding: 10px 22px; font-weight: 600; ",
                   "background-color: #27ae60; border-color: #1e8449; color: #fff;")
    if (!is.null(reason)) {
      return(tags$span(
        title = reason,
        style = "display: inline-block; cursor: not-allowed;",
        tags$button(type = "button", class = "btn btn-lg", disabled = NA,
                    style = paste0(look, "filter: grayscale(60%); opacity: 0.65;"),
                    "Download as zip")))
    }
    chromium_download_button("download_results", "Download as zip",
                             class = "btn-lg", style = look)
  })

  output$download_results <- downloadHandler(
    filename = function() {
      base <- sanitize_export_base(input$experiment_title)
      paste0(base, "_replicate_results.zip")
    },
    content = function(file) {
      # THE GATE IS HERE AS WELL AS ON THE BUTTON. A reload, a bookmarked link
      # or a restored tab can reach this with no button on screen.
      req(is.null(download_block()))
      req(transformed_summary(), transformed_data(), summary_plot_obj())

      # The title names the zip (filename above) and nothing inside it.
      tmpdir <- file.path(tempdir(), paste0("fluoromap_rep_", format(Sys.time(), "%Y%m%d%H%M%S")))
      dir.create(tmpdir, showWarnings = FALSE, recursive = TRUE)
      on.exit(unlink(tmpdir, recursive = TRUE), add = TRUE)

      # --- 1. Plot ---
      exp_fmt  <- input$export_format %||% PLOT_DEFAULTS$export_format
      exp_w    <- num_or(input$export_width, PLOT_DEFAULTS$export_width)
      exp_h    <- num_or(input$export_height, PLOT_DEFAULTS$export_height)
      exp_dpi  <- as.numeric(input$export_dpi %||% PLOT_DEFAULTS$export_dpi)

      # Written by save_figure(), THE SAME CALL THE PREVIEW MAKES, so the file
      # is the figure that was on screen. figure_size() keeps a half-typed width
      # from reaching the device.
      exp_size  <- figure_size(exp_w, exp_h, PLOT_DEFAULTS)
      plot_name <- save_figure_or_png(summary_plot_obj(), tmpdir, "Plot", exp_fmt,
                                      exp_size$width, exp_size$height, exp_dpi)

      # --- 2. Pooled-replicates summary (Mean, SD, SEM, n per condition) ---
      summary_name <- "Summary.csv"
      summary_path <- file.path(tmpdir, summary_name)
      write.csv(transformed_summary(), summary_path, row.names = FALSE)

      # --- 3. Joined per-replicate data (one row per replicate × condition) ---
      joined_name <- "Replicate means.csv"
      joined_path <- file.path(tmpdir, joined_name)
      # With each replicate's outlier test, wherever it ran: the fence the last
      # run applied here, or the file's own record. In the marker vocabulary
      # (OUTLIER_TEST_MARKERS), and always post-math when applied here, which is
      # the only data this app can fence. A file with no record reads "none",
      # the decision upstream_set() follows. Which replicates were fenced HERE
      # is in the settings file, under outlier_test.
      run       <- run_outlier()
      up_reps   <- upstream_set()$reps
      rep_tests <- vapply(up_reps, function(r) {
        if (!is.null(run) && !identical(run$fence, "disabled") &&
            r$rep %in% run$targets) {
          outlier_test_marker(run$fence, "post_math")
        } else if (identical(r$marker$state, "none")) {
          "none"
        } else {
          r$marker$value
        }
      }, character(1))
      names(rep_tests) <- vapply(up_reps, function(r) as.character(r$rep),
                                 character(1))
      joined <- transformed_data() |>
        mutate(!!OUTLIER_TEST_COL := unname(rep_tests[as.character(Replicate)]))
      write.csv(joined, joined_path, row.names = FALSE)

      # --- 4. Settings JSON for reproducibility ---
      pd <- PLOT_DEFAULTS

      # WRITTEN FROM STATE, WHICH IS WHAT A RESTORE READS IT BACK INTO. While
      # this read the inputs, save and restore went through different doors:
      # anything the browser had not echoed back was absent from the file, and
      # the file is the only record.
      settings <- list(
        fluoromap_replicates_version = "1.0",
        experiment_title = input$experiment_title %||% "",
        condition_order  = effective_cond_levels(),
        group_order      = effective_group_levels(),
        data_fingerprint = list(
          conditions = pooled_conditions(),
          groups     = pooled_groups(),
          n_reps     = n_valid_reps(),
          # The file in each position, so a restore puts the per-replicate
          # settings below back on their files (position_remap())
          files      = replicate_file_names()
        ),
        # THE PER-REPLICATE CONFIGURATION, WHICH THIS FILE DID NOT CARRY AT ALL
        # UNTIL NOW. Version 2.1 saved the orders, the plot styling, the
        # brackets and the statistics - everything cheap to redo - and silently
        # dropped the renames and include flags, which are the only part that
        # takes the operator real time. A "reproducible analysis" that loses the
        # naming is not one.
        #
        # Keys are "slot___rawname"; a key naming a slot or level the loaded
        # data does not have is inert on restore.
        replicates = list(
          condition_renames = cond_rename_map(),
          group_renames     = group_rename_map(),
          condition_include = cond_include_map(),
          group_include     = group_include_map()
        ),
        plot = list(
          plot_type     = input$plot_type         %||% pd$plot_type,
          color         = input$plot_color       %||% pd$color,
          rep_color     = input$rep_color        %||% pd$rep_color,
          neutral_tone  = input$neutral_tone     %||% pd$neutral_tone,
          order_mode    = input$plot_order_mode   %||% pd$order_mode,
          facet_spacing = num_or(input$facet_spacing, pd$facet_spacing),
          y_axis_title  = input$y_axis_title      %||% pd$y_axis_title,
          units         = input$plot_units        %||% pd$units,
          title_size    = num_or(input$plot_title_size, pd$title_size),
          y_title_size  = num_or(input$y_font_size, pd$y_title_size),
          y_axis_size   = num_or(input$y_axis_text_size, pd$y_axis_size),
          x_size        = num_or(input$x_font_size, pd$x_size),
          group_size    = num_or(input$group_font_size, pd$group_size),
          n_size        = num_or(input$n_font_size, pd$n_size),
          n_case        = input$n_count_case      %||% pd$n_case,
          n_descriptor  = input$n_count_descriptor %||% pd$n_descriptor,
          n_cell_descriptor = input$n_count_cell_descriptor %||% pd$n_cell_descriptor,
          gridlines     = input$plot_gridlines    %||% pd$gridlines,
          border        = input$plot_border       %||% pd$border,
          legend_pos    = input$legend_pos        %||% pd$legend_pos,
          group_names_as = input$group_names_as   %||% pd$group_names_as,
          x_label_angle = input$x_label_angle     %||% pd$x_label_angle,
          bar_width     = num_or(input$bar_width, pd$bar_width),
          dot_size      = num_or(input$dot_size, pd$dot_size),
          dot_opacity   = num_or(input$dot_opacity, pd$dot_opacity, 0, 1),
          cell_dot_size = num_or(input$cell_dot_size, pd$cell_dot_size),
          cell_dot_opacity = num_or(input$cell_dot_opacity, pd$cell_dot_opacity, 0, 1),
          swarm_width   = num_or(input$swarm_width, pd$swarm_width),
          violin_opacity = num_or(input$violin_opacity, pd$violin_opacity, 0, 1),
          mean_marker_size = num_or(input$mean_marker_size, pd$mean_marker_size),
          errbar_cap    = num_or(input$errbar_cap_width, pd$errbar_cap),
          y_min         = input$y_min             %||% pd$y_min,
          y_max         = input$y_max             %||% pd$y_max,
          y_cut_from    = input$y_cut_from        %||% pd$y_cut_from,
          y_cut_to      = input$y_cut_to          %||% pd$y_cut_to,
          # y_cut_share is not written: the cap is fixed,
          # and a file carrying it restores to the fixed
          # cap. A file without it falls
          # back to the same 30.
          axis_lines    = input$plot_axis_lines   %||% pd$axis_lines,
          y_title       = input$plot_y_title      %||% pd$y_title,
          y_values      = input$plot_y_values     %||% pd$y_values,
          y_percent     = input$plot_y_percent    %||% pd$y_percent,
          y_units       = input$plot_y_units      %||% pd$y_units,
          errorbars     = input$plot_errorbars    %||% pd$errorbars,
          mean_marker   = input$mean_marker       %||% pd$mean_marker,
          dots          = input$plot_dots         %||% pd$dots,
          # Saved from state, so a settings file records what was DRAWN rather
          # than what the browser happened to be showing.
          include_beeswarm   = isTRUE(plot_layers$beeswarm),
          include_violin     = isTRUE(plot_layers$violin),
          shape_by_replicate = input$shape_by_replicate %||% pd$shape_by_replicate,
          mean_opacity  = num_or(input$mean_opacity, pd$mean_opacity, 0, 1),
          mean_outline  = input$mean_outline      %||% pd$mean_outline,
          mean_spread   = num_or(input$mean_spread, pd$mean_spread),
          replicate_lines = input$replicate_lines %||% pd$replicate_lines,
          replicate_lines_width  = num_or(input$replicate_lines_width, pd$replicate_lines_width),
          replicate_lines_border = input$replicate_lines_border %||% pd$replicate_lines_border,
          color_means_by_rep = input$color_means_by_rep %||% pd$color_means_by_rep,
          color_points_by_rep = input$color_points_by_rep %||% pd$color_points_by_rep,
          color_violin_by_group = input$color_violin_by_group %||% pd$color_violin_by_group,
          color_mean_by_group   = input$color_mean_by_group %||% pd$color_mean_by_group,
          violin_color  = input$violin_color %||% pd$violin_color,
          mean_color    = input$mean_color   %||% pd$mean_color,
          show_replicate_legend = input$show_replicate_legend %||% pd$show_replicate_legend,
          n_count       = input$plot_n_count      %||% pd$n_count,
          legend        = input$plot_legend       %||% pd$legend
        ),
        brackets = list(
          show          = input$bracket_show       %||% pd$bracket_show,
          threshold     = input$bracket_threshold  %||% pd$bracket_threshold,
          label         = input$bracket_label      %||% pd$bracket_label,
          tip           = num_or(input$bracket_tip, pd$bracket_tip),
          lwd           = num_or(input$bracket_lwd, pd$bracket_lwd),
          # IN POINTS, UNDER A NEW KEY. `text_sz` held millimetres; a restore
          # converts it, so a file written before the change keeps its size.
          text_pt       = num_or(input$bracket_text_sz, pd$bracket_text_sz),
          y_nudge       = num_or(input$bracket_y_nudge, pd$bracket_y_nudge),
          step          = num_or(input$bracket_step, pd$bracket_step)
        ),
        # From stat_state, like the rest of this file: nothing reads
        # input$stat_* outside its one reader. test is the test the dropdown
        # names, which is what a restore reads back. Download is unavailable
        # while run_stale(), so state here is what the last run ran.
        #
        # ref_level IS THE REFERENCE ITSELF, written whatever the mode, as the
        # state holds it: without it a restored comparison to a reference ran
        # against the first level. "" is none chosen yet.
        statistics = list(
          compare    = stat_state$compare,
          ref_mode   = stat_state$ref_mode,
          ref_level  = stat_state$ref_level,
          paired     = stat_state$paired,
          normality  = stat_state$normality,
          correction = stat_state$correction,
          test       = dropdown_test()
        ),
        # THE OUTLIER TEST THE EXPORTED FIGURE WAS DRAWN WITH: the last run's
        # fence, and the replicates it was applied to. The run's, not the
        # select's: the two agree whenever Download is open, since a changed
        # fence makes run_stale(), and the run's record is the one that names
        # the replicates it reached. A restore reads `fence` back and checks it
        # against the loaded set (restore_outlier_test()). A file without this
        # block restores to no fence.
        # I() keeps `applied_to` an array when it holds one replicate.
        outlier_test = list(
          fence      = run$fence %||% "disabled",
          applied_to = I(as.integer(run$targets %||% integer(0)))
        ),
        export = list(
          width  = exp_w,
          height = exp_h,
          dpi    = as.character(exp_dpi),
          format = exp_fmt
        )
      )

      json_name <- "Settings.json"
      json_path <- file.path(tmpdir, json_name)
      writeLines(toJSON(settings, auto_unbox = TRUE, pretty = TRUE),
                 json_path)

      files_to_zip <- c(plot_name, summary_name, joined_name, json_name)

      # --- 5. Test results CSV (only when the last run ran a test) ------------
      # The run's own spec, as the page's caption reads it, not the controls'.
      tests <- stat_results_data()
      if (!is.null(tests) && nrow(tests) > 0) {
        tests_name <- "Test results.csv"
        write.csv(stat_export(tests, stat_run()$spec),
                  file.path(tmpdir, tests_name), row.names = FALSE)
        files_to_zip <- c(files_to_zip, tests_name)
      }

      # --- 6. Outliers CSV (only when the last run's fence removed cells) -----
      # The cells, under the names the figure uses, with the replicate each came
      # from and the fence that removed it. The value column is the uploaded
      # measurement under its internal name.
      if (!is.null(run) && !is.null(run$outliers) && nrow(run$outliers) > 0) {
        outlier_csv_name <- "Outliers.csv"
        outlier_export <- run$outliers |>
          mutate(Fence = outlier_test_marker(run$fence, "post_math")) |>
          select(any_of(c("Experiment_Date", "Replicate", "Group",
                          "Condition", "Image", "CellNumber")),
                 all_of(VALUE_COL), Fence) |>
          arrange(Replicate, Group, Condition)
        write.csv(outlier_export, file.path(tmpdir, outlier_csv_name),
                  row.names = FALSE)
        files_to_zip <- c(files_to_zip, outlier_csv_name)
      }

      # --- 7. Source data: every replicate file as it was uploaded ------------
      # Byte for byte, under source_file_name(). Every replicate that loaded,
      # including one whose conditions are all excluded: it was still the input.
      # A rejected file never reached the analysis and is not here. The folder
      # matches the figure because any change to the uploads clears the run,
      # and with it the transformed_summary() the gate at the top requires.
      keys   <- slot_keys()
      fs     <- file_store()
      src    <- srv_env$source_files
      loaded <- keys[vapply(keys, function(k) !is.null(fs[[k]]) && !is.null(src[[k]]),
                            logical(1))]
      if (length(loaded) > 0) {
        dir.create(file.path(tmpdir, "Source data"))
        width <- nchar(length(keys))
        for (k in loaded) {
          writeBin(src[[k]]$bytes,
                   file.path(tmpdir, "Source data",
                             source_file_name(match(k, keys), width, src[[k]]$name)))
        }
        files_to_zip <- c(files_to_zip, "Source data")
      }

      zip::zip(file, files_to_zip, root = tmpdir)
    }
  )


  # ===========================================================================
  # SETTINGS SAVE/LOAD
  # ===========================================================================
  # Restores a previously exported settings JSON.
  #
  #   "idle" → "propagating" → "phase2_apply" → "done" → "idle"
  #
  #   propagating   ASSIGN the per-replicate rename/include state, the
  #                 statistics and the fence, validate the fingerprint against
  #                 the names they produce, set the orders, and run the
  #                 analysis. No waiting, no verifying.
  #   phase2_apply  push plot styling, brackets, export and statistics.
  #                 Fire and forget.
  #
  # WHY THERE IS ALMOST NOTHING LEFT HERE. This was a nine-state machine with
  # four invalidateLater gates, two expected-value lists, an attempt counter and
  # a pushed-flag. All of it existed to answer one question - "have the values I
  # pushed to the browser come back yet?" - which had to be asked because the
  # analysis read its configuration out of browser inputs.
  #
  # IT COULD NOT WORK. Phase 1 set analysis_complete(FALSE), which tore down the
  # panel holding the sortables, and the gates that followed blocked on
  # input$plot_color and input$condition_levels - inputs only that panel
  # produces. Worse, the sortable gate compared input$condition_levels against
  # the stored order while output$condition_order read that order through
  # isolate(), so a settings file changing the ORDER but not the NAMES
  # invalidated nothing, republished nothing, and timed out after ~6 s.
  #
  # THE 6 s BUDGETS WOULD NOT HAVE SURVIVED DEPLOYMENT EITHER. They were tuned
  # locally; a single flush under webR has been measured at over two minutes, so
  # every gate here would have timed out in the browser even with the bug above
  # fixed. Raising the numbers is not the fix - not needing them is.
  #
  # The rename/include maps and the orders now live in reactiveVals that R owns,
  # so there is nothing to verify: the analysis cannot run before the state is
  # right, because it reads the state.
  # ===========================================================================

  # --- JSON upload handler ---
  # The JSON fileInput is hidden until data is loaded (conditionalPanel in
  # UI), so replicate_data() is guaranteed non-NULL here.
  observeEvent(input$json_file, {
    ps <- tryCatch({
      json_text <- paste(readLines(input$json_file$datapath, warn = FALSE),
                         collapse = "\n")
      fromJSON(json_text, simplifyVector = TRUE, simplifyDataFrame = FALSE)
    }, error = function(e) NULL)
    # WHOSE FILE IT IS, BEFORE ANYTHING CHANGES. Both apps name theirs
    # Settings.json, and the other one's cleared this app's statistics, outlier
    # test and title and then said "Settings applied."
    refusal <- if (!is.list(ps) || is.null(names(ps))) {
      "This is not a FluoroMAP settings file, or it is damaged. Nothing was changed"
    } else if (is.null(ps$fluoromap_replicates_version)) {
      if (!is.null(ps$fluoromap_version)) {
        "These settings are from Measurement processing. Load them there"
      } else {
        "This is not a Settings.json from Multi-replicate analysis. Nothing was changed"
      }
    }
    if (!is.null(refusal)) {
      showNotification(refusal, type = "error", duration = 12)
      return()
    }
    cleaned <- clean_settings(ps)
    ps      <- cleaned$ps
    if (cleaned$dropped) {
      showNotification(paste0("Some settings in this file could not be read, so ",
                              "the defaults are used for them"),
                       type = "warning", duration = 12)
    }

    pending_settings(ps)

    # Inert, no downstream cascade.
    updateTextInput(session, "experiment_title",
                    value = ps$experiment_title %||% "")

    restore_step("propagating")
  })

  # --- Propagation: validate, assign state, run ---
  observe({
    ps   <- pending_settings()
    step <- restore_step()
    req(ps, step == "propagating")

    rd <- tryCatch(replicate_data(), error = function(e) NULL)
    if (is.null(rd) || nrow(rd) == 0) {
      # No data to apply the settings TO. Say so and end the restore rather
      # than sitting behind the overlay forever waiting for a file that is
      # never coming.
      showNotification(
        "Load the replicate files first, then the settings",
        type = "error", duration = 10
      )
      pending_settings(NULL)
      restore_step("done")
      return()
    }

    # --- Apply per-replicate renames and include flags ------------------------
    #
    # THESE WERE NOT SAVED AT ALL BEFORE, LET ALONE RESTORED. The settings file
    # carried the orders, the plot styling and the statistics, and silently
    # dropped the one thing that costs the operator real time: renaming and
    # excluding conditions and groups replicate by replicate. Loading a settings
    # file therefore rebuilt everything cheap and nothing expensive.
    #
    # Assignment, not a push. The maps ARE the source of truth (see the
    # per-replicate configuration section), so the analysis below reads exactly
    # what is set here, and there is nothing to verify.
    #
    # Keys are "slot___rawname". A key naming a slot or a raw level the current
    # data does not have is simply inert - pool_replicates() only ever looks up
    # keys it builds from the data it has.
    #
    # BY FILE, WHERE THE SETTINGS FILE SAYS WHICH FILE EACH POSITION HELD: the
    # same files uploaded in another order are put back on their own files
    # (position_remap()); files that cannot be matched are warned of below.
    r  <- ps$replicates
    to <- position_remap(ps$data_fingerprint$files, replicate_file_names())
    if (!is.null(r)) {
      as_map <- function(x) if (is.null(x)) list() else as.list(x)
      by_file <- function(x) if (is.numeric(to)) remap_position_keys(x, to) else x
      cond_rename_map(by_file(as_map(r$condition_renames)))
      group_rename_map(by_file(as_map(r$group_renames)))
      cond_include_map(by_file(lapply(as_map(r$condition_include), isTRUE)))
      group_include_map(by_file(lapply(as_map(r$group_include), isTRUE)))
    }

    # --- Apply statistics settings ---
    # Assigned to stat_state here, before the run below, because the run uses
    # them. See restore_statistics() in the STATISTICS section.
    restore_statistics(ps)

    # --- Apply the outlier test ---
    # Assigned before the run below, which applies it, and checked against
    # what the loaded set allows. See restore_outlier_test().
    restore_outlier_test(ps)

    # --- Data fingerprint validation, against the restored state -------------
    #
    # AFTER EVERY ASSIGNMENT ABOVE, BECAUSE THE FILE RECORDS WHAT THEY PRODUCE:
    # the names the operator saw, after renames, exclusions and the fence. They
    # are read from pooled_data(), which recomputes in this observer, and NOT
    # from pooled_conditions() or pooled_groups(). Those are stores that catch
    # up in the next flush (see stats_data()), so here they still hold the names
    # from before the restore. Compared with those, a restored rename was
    # reported as a condition "from settings not found", and the orders below,
    # reconciled against them, dropped the renamed name, which then fell to the
    # end of the drag order.
    restored  <- tryCatch(pooled_data(), error = function(e) NULL)
    names_now <- function(col) {
      v <- unique(restored[[col]])
      if (length(v) > 0) v
    }
    cur_conds <- names_now("Condition")
    cur_grps  <- names_now("Group")

    fp       <- ps$data_fingerprint
    warnings <- character(0)

    if (length(to) == 1L && is.na(to)) {
      warnings <- c(warnings, paste0(
        "These settings were saved with other files (",
        paste(unlist(fp$files), collapse = ", "), "). Names and exclusions were ",
        "applied in order, so check that each is on the right replicate"
      ))
    }

    if (!is.null(fp)) {
      saved_conds <- fp$conditions
      saved_grps  <- fp$groups

      if (!is.null(saved_conds) && !is.null(cur_conds) &&
          !setequal(saved_conds, cur_conds)) {
        new_c   <- setdiff(cur_conds, saved_conds)
        dropped <- setdiff(saved_conds, cur_conds)
        warnings <- c(warnings, paste(c(
          if (length(dropped) > 0)
            paste0("The settings have conditions that are not loaded: ",
                   paste(dropped, collapse = ", ")),
          if (length(new_c) > 0)
            paste0("These conditions are not in the settings, so they use the defaults: ",
                   paste(new_c, collapse = ", "))
        ), collapse = ". "))
      }

      if (!is.null(saved_grps) && !is.null(cur_grps) &&
          !setequal(saved_grps, cur_grps)) {
        warnings <- c(warnings, paste0(
          "The groups are not the ones saved (saved: ",
          paste(saved_grps, collapse = ", "), ", loaded: ",
          paste(cur_grps, collapse = ", "), ")"
        ))
      }

      saved_n <- fp$n_reps
      cur_n   <- tryCatch(n_valid_reps(), error = function(e) NULL)
      if (!is.null(saved_n) && !is.null(cur_n) && !identical(as.integer(saved_n),
                                                             as.integer(cur_n))) {
        warnings <- c(warnings, paste0(
          "These settings were saved with ", saved_n, " replicate",
          if (saved_n != 1) "s", ", and ", cur_n, if (cur_n == 1) " is" else " are",
          " loaded",
          if (as.integer(saved_n) > cur_n) ". Settings for the missing ones were not used"
        ))
      }
    }

    # The last step says "Settings applied" when this has not
    srv_env$restore_said <- length(warnings) > 0
    if (length(warnings) > 0) {
      showNotification(
        tags$div(
          tags$strong("Settings applied. Check these:"),
          tags$ul(lapply(warnings, tags$li))
        ),
        type = "warning", duration = 15
      )
    }

    # --- Apply condition and group order ---
    # Reconciled against the restored names above, for the same reason.
    if (!is.null(ps$condition_order) && !is.null(cur_conds)) {
      stored_cond_order(reconcile_levels(ps$condition_order, cur_conds))
    }
    if (!is.null(ps$group_order) && !is.null(cur_grps)) {
      stored_group_order(reconcile_levels(ps$group_order, cur_grps))
    }

    # A reference saved blank is the first level (stats_spec()), settled here
    # from the restored names: its levels are read from the stores that still
    # hold the old ones, and a renamed first level would be passed over.
    if (identical(stat_state$ref_mode, "reference") && !nzchar(stat_state$ref_level) &&
        !is.null(cur_conds) && !is.null(cur_grps)) {
      conds <- reconcile_levels(stored_cond_order(), cur_conds)
      grps  <- reconcile_levels(stored_group_order(), cur_grps)
      first <- switch(stat_state$compare,
        within  = conds[1],
        between = grps[1],
        all     = {
          pairs <- unique(restored[, c("Group", "Condition")])
          pairs <- pairs[order(match(pairs$Group, grps), match(pairs$Condition, conds)), ]
          cell_label(pairs$Group, pairs$Condition)[1]
        },
        "")
      if (length(first) == 1L && !is.na(first)) stat_state$ref_level <- as.character(first)
    }

    # Re-render the per-replicate and overall panels FROM the state just
    # assigned. Without this the DOM keeps the old values whenever the restore
    # changed something that invalidates neither renderer - and the next input
    # event writes those stale values straight back over the restore. The
    # reference dropdown and the outlier panel re-render from it too.
    ui_resync(isolate(ui_resync()) + 1L)

    # --- Run the analysis, and its statistics ---
    # Directly, in this same observer. Everything it reads is state that was
    # assigned above, so there is nothing to wait for and nothing to verify.
    #
    # NOTE WHAT IS NOT HERE: analysis_complete(FALSE). Setting it was half the
    # original bug - it tore down the panel containing the sortables, which were
    # the only producers of the inputs the gates then blocked on.
    analyzed_snapshot(pooled_data())
    analyzed_cell_snapshot(pooled_cell_data())
    record_outlier_run()
    analysis_complete(TRUE)
    run_statistics()
    last_run_inputs(tryCatch(isolate(run_inputs()), error = function(e) NULL))

    restore_step("phase2_apply")
  })

  # --- Phase 2: push plot, bracket, export and statistics settings ---
  #
  # FIRE AND FORGET, AND DELIBERATELY SO. These are static inputs and nothing
  # downstream is WRONG if one lands a flush late - the plot simply re-renders
  # when it arrives. Verifying them bought nothing and cost three polling gates.
  observe({
    req(restore_step() == "phase2_apply")

    ps <- isolate(pending_settings())
    if (is.null(ps)) {
      restore_step("done")
      return()
    }
    pd <- PLOT_DEFAULTS

    # --- Apply plot styling ---
    p <- ps$plot
    if (!is.null(p)) {
      # MOVE THE SHADOW WITH THE PUSH, OR THE RESTORE UNDOES ITSELF.
      #
      # restore_step alone does not protect this, and the comment that used to
      # say it did was wrong. The guard is checked when the plot_type ECHO
      # arrives, which is a later flush — by which time this observer has
      # already run "done" -> "idle" and the flag reads idle. The reconciler
      # then fires on a legitimately restored "Bar with a violin overlay" and
      # strips the violin back off.
      #
      # Assigning the shadow here makes the echo identical to what the
      # reconciler has already seen, so it returns without touching the
      # layers. State is restored below, in the same flush, for the same
      # reason: nothing waits on a browser round trip.
      seen_plot_type <<- p$plot_type %||% pd$plot_type
      plot_layers$beeswarm <- isTRUE(p$include_beeswarm %||% pd$include_beeswarm)
      plot_layers$violin   <- isTRUE(p$include_violin   %||% pd$include_violin)
      updateSelectInput(session,  "plot_type",          selected = p$plot_type %||% pd$plot_type)
      updateSelectInput(session,  "plot_color",         selected = p$color %||% pd$color)
      updateSelectInput(session,  "rep_color",          selected = p$rep_color %||% pd$rep_color)
      updateSelectInput(session,  "neutral_tone",       selected = p$neutral_tone %||% pd$neutral_tone)
      updateSelectInput(session,  "plot_order_mode",    selected = p$order_mode %||% pd$order_mode)
      updateNumericInput(session, "facet_spacing",      value = p$facet_spacing %||% pd$facet_spacing)
      updateTextInput(session,    "y_axis_title",       value = p$y_axis_title %||% pd$y_axis_title)
      updateTextInput(session,    "plot_units",         value = p$units %||% pd$units)
      updateNumericInput(session, "plot_title_size",    value = p$title_size %||% pd$title_size)
      updateNumericInput(session, "y_font_size",        value = p$y_title_size %||% pd$y_title_size)
      updateNumericInput(session, "y_axis_text_size",   value = p$y_axis_size %||% pd$y_axis_size)
      updateNumericInput(session, "x_font_size",        value = p$x_size %||% pd$x_size)
      updateNumericInput(session, "group_font_size",    value = p$group_size %||% pd$group_size)
      updateNumericInput(session, "n_font_size",        value = p$n_size %||% pd$n_size)
      updateSelectInput(session,  "n_count_case",       selected = p$n_case %||% pd$n_case)
      updateTextInput(session,    "n_count_descriptor", value = p$n_descriptor %||% pd$n_descriptor)
      updateTextInput(session,    "n_count_cell_descriptor", value = p$n_cell_descriptor %||% pd$n_cell_descriptor)
      updateSelectInput(session,  "plot_gridlines",     selected = p$gridlines %||% pd$gridlines)
      updateSelectInput(session,  "plot_border",        selected = p$border %||% pd$border)
      updateSelectInput(session,  "legend_pos",         selected = p$legend_pos %||% pd$legend_pos)
      updateSelectInput(session,  "group_names_as",     selected = p$group_names_as %||% pd$group_names_as)
      updateSelectInput(session,  "x_label_angle",      selected = p$x_label_angle %||% pd$x_label_angle)
      updateNumericInput(session, "bar_width",          value = p$bar_width %||% pd$bar_width)
      updateNumericInput(session, "dot_size",           value = p$dot_size %||% pd$dot_size)
      updateNumericInput(session, "dot_opacity",        value = p$dot_opacity %||% pd$dot_opacity)
      updateNumericInput(session, "cell_dot_size",      value = p$cell_dot_size %||% pd$cell_dot_size)
      updateNumericInput(session, "cell_dot_opacity",   value = p$cell_dot_opacity %||% pd$cell_dot_opacity)
      updateNumericInput(session, "swarm_width",        value = p$swarm_width %||% pd$swarm_width)
      updateNumericInput(session, "violin_opacity",     value = p$violin_opacity %||% pd$violin_opacity)
      updateNumericInput(session, "mean_marker_size",   value = p$mean_marker_size %||% pd$mean_marker_size)
      updateNumericInput(session, "errbar_cap_width",   value = p$errbar_cap %||% pd$errbar_cap)
      updateTextInput(session,    "y_min",              value = p$y_min %||% pd$y_min)
      updateTextInput(session,    "y_max",              value = p$y_max %||% pd$y_max)
      updateTextInput(session,    "y_cut_from",         value = p$y_cut_from %||% pd$y_cut_from)
      updateTextInput(session,    "y_cut_to",           value = p$y_cut_to %||% pd$y_cut_to)
      updateCheckboxInput(session, "plot_axis_lines",   value = p$axis_lines %||% pd$axis_lines)
      updateCheckboxInput(session, "plot_y_title",      value = p$y_title %||% pd$y_title)
      updateCheckboxInput(session, "plot_y_values",     value = p$y_values %||% pd$y_values)
      updateCheckboxInput(session, "plot_y_percent",    value = p$y_percent %||% pd$y_percent)
      updateCheckboxInput(session, "plot_y_units",      value = p$y_units %||% pd$y_units)
      updateCheckboxInput(session, "plot_errorbars",    value = p$errorbars %||% pd$errorbars)
      # Absent from any settings file written before this control existed, so
      # the %||% supplies the current default rather than leaving whatever the
      # session happened to hold.
      updateCheckboxInput(session, "mean_marker",       value = p$mean_marker %||% pd$mean_marker)
      updateCheckboxInput(session, "plot_dots",         value = p$dots %||% pd$dots)
      updateCheckboxInput(session, "include_beeswarm",  value = p$include_beeswarm %||% pd$include_beeswarm)
      updateCheckboxInput(session, "include_violin",    value = p$include_violin %||% pd$include_violin)
      updateCheckboxInput(session, "shape_by_replicate", value = p$shape_by_replicate %||% pd$shape_by_replicate)
      updateNumericInput(session, "mean_opacity",       value = p$mean_opacity %||% pd$mean_opacity)
      updateSelectInput(session,  "mean_outline",       selected = p$mean_outline %||% pd$mean_outline)
      updateNumericInput(session, "mean_spread",        value = p$mean_spread %||% pd$mean_spread)
      updateCheckboxInput(session, "replicate_lines",   value = p$replicate_lines %||% pd$replicate_lines)
      # Absent from any settings file written before these existed, so the %||%
      # supplies the current default, as for the means' border.
      updateNumericInput(session, "replicate_lines_width",  value = p$replicate_lines_width %||% pd$replicate_lines_width)
      updateSelectInput(session,  "replicate_lines_border", selected = p$replicate_lines_border %||% pd$replicate_lines_border)
      updateCheckboxInput(session, "color_means_by_rep",   value = p$color_means_by_rep %||% pd$color_means_by_rep)
      updateCheckboxInput(session, "color_points_by_rep",  value = p$color_points_by_rep %||% pd$color_points_by_rep)
      updateCheckboxInput(session, "color_violin_by_group", value = p$color_violin_by_group %||% pd$color_violin_by_group)
      # Absent from any settings file written before these existed, so the %||%
      # supplies the current default rather than whatever the session held.
      updateCheckboxInput(session, "color_mean_by_group",  value = p$color_mean_by_group %||% pd$color_mean_by_group)
      updateSelectInput(session,  "violin_color",       selected = p$violin_color %||% pd$violin_color)
      updateSelectInput(session,  "mean_color",         selected = p$mean_color %||% pd$mean_color)
      updateCheckboxInput(session, "show_replicate_legend", value = p$show_replicate_legend %||% pd$show_replicate_legend)
      updateCheckboxInput(session, "plot_n_count",      value = p$n_count %||% pd$n_count)
      updateCheckboxInput(session, "plot_legend",       value = p$legend %||% pd$legend)
    }

    # --- Apply bracket settings ---
    b <- ps$brackets
    if (!is.null(b)) {
      updateCheckboxInput(session, "bracket_show",      value = b$show %||% pd$bracket_show)
      updateSelectInput(session,   "bracket_threshold", selected = b$threshold %||% pd$bracket_threshold)
      updateSelectInput(session,   "bracket_label",     selected = b$label %||% pd$bracket_label)
      updateNumericInput(session,  "bracket_tip",       value = b$tip %||% pd$bracket_tip)
      updateNumericInput(session,  "bracket_lwd",       value = b$lwd %||% pd$bracket_lwd)
      # `text_pt` is points. A file written before it carries `text_sz`, which
      # was millimetres; converted, the stars keep the size they were drawn at.
      updateNumericInput(session,  "bracket_text_sz",
                         value = b$text_pt %||%
                                 (if (!is.null(b$text_sz)) round(b$text_sz * .pt, 1)) %||%
                                 pd$bracket_text_sz)
      updateNumericInput(session,  "bracket_y_nudge",   value = b$y_nudge %||% pd$bracket_y_nudge)
      updateNumericInput(session,  "bracket_step",      value = b$step %||% pd$bracket_step)
    }

    # --- Apply export settings ---
    e <- ps$export
    if (!is.null(e)) {
      updateNumericInput(session, "export_width",  value = e$width %||% pd$export_width)
      updateNumericInput(session, "export_height", value = e$height %||% pd$export_height)
      updateSelectInput(session,  "export_dpi",    selected = e$dpi %||% pd$export_dpi)
      updateSelectInput(session,  "export_format", selected = e$format %||% pd$export_format)
    }

    # --- Apply statistics settings ---
    #
    # STATE WAS ASSIGNED IN THE PROPAGATION STEP, and the restore's run used it.
    # These pushes only make the controls show that state; each echo equals the
    # state it was pushed from, so its reader stays silent. The test dropdown and
    # the reference dropdown need no push here, since both are views of state.
    #
    # WHAT IS GONE: restore_test_intent, which recorded the saved test so the
    # "Show all tests" observer would not read a stale input$stat_test. That
    # observer reads stat_state now, and working out whether the full list was
    # open moved into restore_statistics().
    updateSelectInput(session,   "stat_compare",    selected = isolate(stat_state$compare))
    updateSelectInput(session,   "stat_ref_mode",   selected = isolate(stat_state$ref_mode))
    updateSelectInput(session,   "stat_paired",     selected = isolate(stat_state$paired))
    updateSelectInput(session,   "stat_normality",  selected = isolate(stat_state$normality))
    updateSelectInput(session,   "stat_correction", selected = isolate(stat_state$correction))
    updateCheckboxInput(session, "show_all_tests",  value    = isolate(stat_state$show_all))

    pending_settings(NULL)
    restore_step("done")
    if (!isTRUE(srv_env$restore_said)) {
      showNotification("Settings applied", type = "message", duration = 3)
    }
  })

  # THERE ARE NO GATE OBSERVERS. What stood here was four of them: a data
  # pipeline gate, a post-analysis UI gate keyed on input$plot_color, a sortable
  # gate comparing input$condition_levels against the stored order, and a
  # settling gate polling input$plot_color again to decide when the plot had
  # "settled". None of them was answering a correctness question; all four were
  # asking the browser to confirm a value R had just sent it.

  # Reset restore_step to idle after "done" so the overlay clears, the input
  # bridges above resume, and the flag is ready for the next restoration.
  observe({
    req(restore_step() == "done")
    restore_step("idle")
  })

}


shinyApp(ui, server)
