# =============================================================================
# FluoroMAP Measurement processing - Fluorescence Microscopy Analysis Platform
# =============================================================================
#
# PURPOSE
#   Processes per-cell fluorescence measurements exported from the FluoroMAP
#   ImageJ macro pipeline or from CellProfiler, or the Source data file one of
#   its own downloads carries, and provides:
#     0. Merge of SEVERAL measurement CSVs that measured the same cells, so one
#        cell carries its intensity, its mito morphology and its puncta count
#        in the same row
#     1. Condition rename, grouping, and drag-and-drop ordering
#     1b. Measurement renames, a label over the original column name
#     2. Measurement selection with multi-channel support
#     3. Sequential math operations (f`old-change, normalization, cross-channel)
#     4. Summary statistics and publication-ready plots (bar, box, violin)
#     5. Zip export (plot, summary, per-cell Replicate Data, settings JSON, and
#        the Source data the run started from)
#
#
# DATA FLOW
#   upload rows → file_store (one parse record per row, keyed by stable key)
#     → joined_sources (per-file pivot to one row per cell, then INNER JOIN on
#       the cell key; collisions qualified by the row's name)
#     → tidy_data (the joined frame)
#     → unique_conditions → condition UI (rename, group assign, drag-and-drop)
#     → [Run Analysis button → plot_trigger increments]
#     → analyzed_data (applies renames, groups, factor levels)
#     → summary_data / measurement_summary (raw summary stats)
#     → transformed_data (applies math operations, isolated until Run Analysis)
#     → transformed_summary (recomputes stats on transformed data)
#     → summary_plot_obj → plot + download
#
#
# KEY PATTERNS
#   - plot_trigger() (counter) gates all analysis; incremented by a single
#     Run Analysis button. Math inputs read via isolate() so the plot only
#     re-renders on button press.
#   - The outlier test and math operations are offered from upload, before
#     the first run, because they configure it. The math rows take their
#     choices from condition_mapping(), the same reading of the condition
#     state analyzed_data() makes at Run Analysis, so the first run resolves
#     every operand exactly as the rows show it.
#   - Condition ordering is decoupled from typing: the condition_levels
#     observer detects genuine drags (same display-name set, different
#     sequence) and ignores rename-triggered re-renders.
#   - Each uploaded file is pivoted wider ON ITS OWN, before the join, so each
#     Channel×Measurement becomes its own column (e.g., "Channel1
#     Mean_Intensity") and neither is ever a join key. A name that two files
#     would both write is qualified with the row's name
#     ("Intensity_Selection_Area_um2"); everything unique keeps
#     its bare name, so one uploaded file behaves exactly as it always has.
#   - Unchecked conditions are excluded from the plot but remain available
#     as math operation references. Filtering uses raw_Condition (original
#     folder names) so it works correctly even when multiple raw conditions
#     share a display name.
#
#
# LABEL FORMAT (from ImageJ macro)
#   "Channel<N> Measurement<N> <ConditionFolder> Cell|Selection <CellNum> <ImageFilename>"
#
# =============================================================================


# =============================================================================
# LIBRARIES & UTILITIES
# =============================================================================
suppressPackageStartupMessages(library(shiny))
suppressPackageStartupMessages(library(bslib))
suppressPackageStartupMessages(library(dplyr))
suppressPackageStartupMessages(library(tidyr))
suppressPackageStartupMessages(library(ggplot2))
# geom_quasirandom, for the per-cell swarm. A LITERAL library() call, which is
# load-bearing: shinylive resolves dependencies by scanning the parse tree
# without evaluating it, so anything dynamic is invisible to the scanner - the
# export succeeds, the bundle looks normal, and the app dies at boot on whatever
# machine opens it. build.R asserts every package named here has a directory in
# the bundle. The cross app already ships this one under the same runtime.
suppressPackageStartupMessages(library(ggbeeswarm))
# A LITERAL library() CALL, WHICH IS THE ONLY FORM shinylive's SCANNER SEES.
# It resolves dependencies with renv::dependencies(), which reads the source
# text and never evaluates it, so a dynamic library(p, character.only = TRUE)
# bundles NOTHING - the export succeeds, the bundle looks normal, and the app
# dies at boot with an error that reads like a platform fault.
#
# ggridges 0.5.7 is in the webR repo and adds ~2.2 MB. Its only non-base import
# that is not already here is withr, which is inside webR's base image and costs
# nothing - measured by exporting a throwaway app, not assumed.
suppressPackageStartupMessages(library(ggridges))
suppressPackageStartupMessages(library(sortable))
suppressPackageStartupMessages(library(zip))
suppressPackageStartupMessages(library(jsonlite))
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

# The outlier test's Within when nothing has chosen one: at start, when the
# panel is collapsed, on a new upload, and on restoring a file with no fence.
#
# POST-MATH, NOT RAW. Post-math values are what the
# Replicate Data export carries, so a post-math fence is the only kind
# Multi-replicate analysis can repeat on replicates exported without one. A
# raw-data fence on some replicates and none on others cannot be evened out
# there, and the operator has to come back here. With no math operation the
# two settings filter identical values.
OUTLIER_WITHIN_DEFAULT <- "post_math"

# Single source of truth for all plot default values. Referenced by:
#   - The plot UI (initial values)
#   - summary_plot_obj() (%||% fallbacks)
#   - reset_plot_defaults (update* calls)
#   - the settings JSON writer, and the restore that reads it back
#
# FIVE COPIES BEFORE THIS EXISTED, AND THEY HAPPENED TO AGREE. That is the
# argument for the list, not against it: they agreed by luck, nothing checked
# them, and every control added from here on would have had to be written out in
# all five places. The Multi-replicate analysis app reached the same shape for the same
# reason - the two lists deliberately use the same KEY names for the controls
# the two apps share, so a setting can be found in either file by the same name
# even where the input ids differ.
#
# NAMES ARE THE CROSS APP'S, NOT THE INPUT IDS. `color` is input `plot_color`,
# `errbar_cap` is `errbar_cap_width`, and so on. Keeping the two lists readable
# side by side is worth more than matching the ids, which are historical.
#
# `experiment_title` IS NOT HERE, and that is a real difference from the cross
# app rather than an omission. There it is a plot title and the reset button
# clears it; here it is experiment metadata sitting beside experiment_date, and
# it names the download. Resetting the plot must not blank it.
PLOT_DEFAULTS <- list(
  # WHICH OF THE THREE PLOTTING TOOLS IS SHOWING.
  #
  #   "comparison"    bars, boxes and violins across conditions - everything
  #                   this app drew before the split, unchanged
  #   "distribution"  a ridgeline: one row per Group x Condition, the
  #                   measurement on x, the fill a gradient over the VALUE
  #   "scatter"       two measurements per cell, one against the other
  #
  # THEY ARE SEPARATE TOOLS RATHER THAN MODES OF ONE, because ggplot2 allows
  # exactly one scale per aesthetic and the three disagree about what fill and
  # color mean. Forcing one framework to serve all three is what produces
  # compensating apparatus - a "Group shown by" dropdown, a grand-mean fallback -
  # and this project already built and deleted that once.
  #
  # Each tool owns its own blocks in the Data layers section and its own keys
  # below. Nothing here is shared between them except the frame: the theme, the
  # fonts, the border and the legend box, which is apply_house_theme().
  plot_tool     = "comparison",
  plot_type     = "bar",
  # WHICH VARIABLE GOES ON THE X AXIS, AND HOW THE OTHER ONE IS SHOWN.
  #   "conditions" - x = Condition, Group dodged inside each condition
  #   "groups"     - x = Group,     Condition dodged inside each group
  #   "separated"  - x = Condition, Groups placed side by side along the axis
  # The first two are the same dodged layout with the two variables swapped.
  # The third puts Group on POSITION rather than inside a slot, which is the
  # only encoding that survives when every mark on the figure is neutral.
  order_mode    = "conditions",
  # Gap between group blocks in the side-by-side layout, in x-axis units.
  facet_spacing = 0.5,
  color         = "classic",
  gridlines     = "disabled",
  border        = "disabled",
  legend_pos    = "top",
  # How a comparison figure names its groups, "legend" or "axis". See
  # has_group_guide in summary_plot_obj().
  group_names_as = "legend",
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
  # Blank, which means the noun the data records: "cells" or "nuclei", from the
  # files' Object column (object_n_unit()). A set of any other kind has none,
  # and the operator types one - a row may be an organoid or a field of view.
  n_descriptor  = "",
  bar_width     = 0.8,
  # THE PER-CELL DOTS, which is why this matches the cross app's
  # `cell_dot_size` and not its `dot_size`, which belongs to its replicate-mean
  # markers - they have no analogue here, and this layer is the same layer.
  #
  # POINT SIZES SCALE WITH THE TEXT, like line weights (line_scale()), so a
  # single-column figure is not all marker. 1.5 draws at 1.0 with the 1.5-column
  # preset's 8 pt text, and a settings file carrying 12 pt text and the old 1.2
  # draws exactly as it did.
  dot_size      = 1.5,
  dot_opacity   = 0.5,
  # Fraction of a dodged slot the swarm may occupy, NOT an absolute x distance.
  # The slot narrows as groups are added, so an absolute width that looked right
  # with two groups overlaps with four. Below 1 so adjacent groups keep a gap.
  swarm_width   = 0.8,
  errbar_cap    = 0.15,
  # WHICH VARIABLE EACH LAYER'S COLOR CARRIES. ggplot2 allows exactly one scale
  # per aesthetic, so the assignment is fixed:
  #
  #   fill   = Group   bars, boxes, violin bodies
  #   color = Group   individual points, when they are colored at all
  #
  # There is no Replicate dimension in this app, so `color` and `shape` are
  # free; the cross app spends both of them on the replicate and needs a much
  # larger apparatus as a result. Each layer here can opt out of its scale and
  # take a fixed neutral instead, which is what these two control.
  #
  # POINTS DEFAULT TO NEUTRAL, WHICH IS WHAT THEY ALREADY WERE. They were
  # hardcoded grey; making that a setting must not change the default figure.
  color_points_by_group = FALSE,
  color_violin_by_group = TRUE,
  # ERROR BARS WERE ALWAYS BLACK, AND THE DEFAULT KEEPS THEM THAT WAY.
  #
  # The reasoning against coloring them still stands and is worth keeping:
  # an error bar is a statement about uncertainty in the summary, not a
  # category, so coloring it by group encodes nothing the position does not
  # already say. It is available because the operator asked for it, not
  # because it is usually the right choice.
  color_mean_by_group = FALSE,
  # ONE PALETTE PER LAYER.
  #
  # ggplot2 allows exactly one scale per aesthetic, and four layers wanting
  # four independent palettes is more than `fill` and `color` can carry
  # between them. The plot therefore resolves every color to a literal hex in
  # the data and uses identity scales - see palette_values() and the scales
  # section in summary_plot_obj().
  #
  # "match" follows the figure-wide Group palette, so a figure built before
  # these existed renders identically.
  #
  # POINTS DEFAULT TO Dark2 RATHER THAN "match", AND THAT IS THE POINT. With
  # the same palette as the bars, a point colored by group is the exact color
  # of the bar it sits on and disappears into it. Dark2 is the same hue family
  # as the default Set2 but much darker - #1B9E77 against #66C2A5 - so the dots
  # still read as their group while staying visible.
  points_color  = "dark",
  violin_color  = "match",
  mean_color    = "match",
  # The tone a layer falls back to when its "Color by group" tick is off.
  neutral_tone  = "dark",
  # Violin fill opacity. The outline is always drawn; this is how solid the body
  # is behind the points sitting in it.
  violin_opacity = 0.25,
  # FALSE BECAUSE THE DEFAULT PLOT TYPE IS BAR, and a bar already shows the
  # mean. A violin on top of one is two competing summaries of the same data in
  # the same space. The plot-type observer switches it on for Violin and off
  # again for Bar and Box; defaults have to be internally consistent on their
  # own regardless, because that observer is ignoreInit and never fires for the
  # value the app starts with.
  include_violin = FALSE,
  # The mean crossbar. Drawn on box and violin, where nothing else shows the
  # mean; suppressed on a bar, whose top IS the mean. See the layer for why
  # that is a rule in the code rather than a default the operator has to know.
  mean_marker   = TRUE,

  # --- Tool 2: distribution (ridgeline) --------------------------------------
  #
  # A CONTINUOUS PALETTE, AND A SEPARATE KEY FROM plot_color. This tool puts the
  # measurement VALUE on fill rather than a category, so the figure-wide Group
  # palette - which is a set of discrete hues - has nothing to offer it. Two
  # keys, because they answer different questions and a shared one would force
  # a categorical choice onto a continuous scale.
  #
  # SOLID BY DEFAULT. A gradient over the value repeats what the x axis already
  # says, and ggridges draws it as hundreds of slivers whose seams show as
  # vertical stripes. The gradients stay available; a settings file naming one
  # restores it.
  dist_palette   = "solid",
  # SMOOTHING IS A MULTIPLIER OF THE AUTOMATIC BANDWIDTH, NOT A BANDWIDTH.
  #
  # A raw bandwidth in measurement units is unusable:
  # a bandwidth is in the same units as the data, so the value that means
  # "slightly smoother" is about 3 for an intensity in the thousands and about
  # 0.05 for a circularity between 0 and 1. The operator had no way to know
  # which, and either one changed the figure enormously for a small edit.
  #
  # As a multiple of what the kernel would have chosen anyway, 1 always means
  # "leave it alone", 0.5 always means "half as smooth", 2 always means "twice".
  # Scale-free, and the same numbers mean the same thing on every measurement.
  #
  # EXACTLY 1 OMITS THE ARGUMENT ENTIRELY so ggridges applies its own rule, and
  # the default figure is byte-identical to one drawn before this control
  # existed rather than merely close to it.
  #
  # It is load-bearing rather than cosmetic either way: set too smooth it erases
  # the second mode this tool exists to find, set too rough it invents modes
  # that are not there.
  dist_smoothing = 1,
  # How far each ridge may ride up over the row above it. Slight overlap is what
  # makes a ridgeline readable rather than a stack of separate panels.
  dist_overlap   = 1.2,
  # TAIL TRIM, AS A PERCENTAGE OF EACH ROW'S OWN PEAK HEIGHT.
  #
  # ggridges takes this as a FRACTION, and exposing the fraction directly was
  # actively misleading: 0.5 reads like "trim a little" and actually means "draw
  # nothing below half the peak", which erases everything except the very top of
  # the curve. Every row looked like it had vanished.
  #
  # As a percent the number says what it does - 1 means the curve is drawn down
  # to 1% of its own maximum - and the control is capped at 25, above which a
  # ridgeline stops being one. Divided by 100 on the way into the geom.
  dist_trim_pct  = 1,
  # A rule at each row's baseline, running the full width of the panel.
  #
  # ON BY DEFAULT, because a ridgeline without them is hard to read honestly: the
  # curves overlap, so where one row ends and the next begins is ambiguous, and a
  # reader comparing a peak against the row above it has no shared reference to
  # measure from. The line is what makes the stack a set of aligned axes rather
  # than a pile of shapes.
  dist_baselines  = TRUE,

  # --- Tool 3: scatter -------------------------------------------------------
  #
  # THE AXIS PICKS ARE FOR THE FIGURE ONLY. They must never reach
  # analysis_pipeline(), the summary table or an export column name - that is
  # selected_measurement's job, and it is what the outlier fence and the math
  # operations key on. Blank means "not chosen yet"; the builder fills them from
  # the first two measurements when it can.
  scatter_x      = "",
  scatter_y      = "",
  # One linear fit per condition, with its confidence band and an r-squared.
  # NO p-VALUE AND NO TEST, on any layout. Per-cell n inside a single biological
  # replicate is not a biological n; a full statistical comparison is the
  # Multi-replicate analysis app's job. See the plan document.
  scatter_fit    = TRUE,
  # Twelve bands on one set of axes occlude each other; twelve small panels do
  # not. Faceting by condition is the default for that reason.
  scatter_layout = "facet_condition",
  # Scales with the text like every point size; see dot_size.
  scatter_size   = 1.5,
  scatter_alpha  = 0.5,
  # 2D density contours. OFF by default and gated on MASS - geom_density_2d
  # calls MASS::kde2d, ggplot2 carries MASS on Suggests rather than Imports, so
  # it reaches the bundle only because the source names it explicitly.
  scatter_contours = FALSE,
  # MONOCHROME IS AN OPTION AGAIN, and this is what restores the exact figure
  # the scatter drew before the palette was wired into every layout.
  #
  # Unticked, the points take the Neutral tone - the same fixed grey the
  # comparison plot's layers fall back to - so "Dark" reproduces the old look
  # one for one. The Grayscale palette is NOT the same thing: it is a graded
  # ramp across the conditions, so twelve conditions get twelve different greys
  # rather than one.
  #
  # Ticked by default, which is the behaviour as it stands.
  scatter_color_by_cond = TRUE,
  # THE ONLY GENUINELY NEW AXIS CONTROLS IN THIS WORK, and they exist because
  # the scatter is the only tool with a measurement on BOTH axes.
  #
  # Everywhere else `y_min`/`y_max` mean "limits on the measurement axis" and
  # each builder applies them to whichever axis that is - y on the comparison
  # plot, x on the ridgeline. Here y_min/y_max keep the Y measurement and these
  # two take the X one. Named for the tool so nobody reads them as limits on the
  # comparison plot's x, which is categorical and has none.
  scatter_x_min  = "",
  scatter_x_max  = "",
  # THE SCATTER'S AXIS TITLES. Blank titles an axis by its measurement, which is
  # what the scatter always drew; a field holds only a title the operator typed.
  # Blank rather than filled from the pickers, unlike y_axis_title, so nothing
  # has to tell a typed title from a written one. Each keeps its typed title
  # when that axis's measurement changes, as the Y title does.
  scatter_x_title = "",
  scatter_y_title = "",
  # HANDED STRAIGHT BACK TO THE MEASUREMENT-SYNC OBSERVER, which is why the
  # default is blank rather than a title. The observer fills the field with the
  # selected measurement name unless the operator has chosen a title of their
  # own; reset clears that "chosen" flag rather than writing a value here. See
  # ytitle_chosen for why that decision is made from state R owns.
  y_axis_title  = "",
  units         = "",
  y_min         = "",
  y_max         = "",
  # A TRUNCATION OF THE MEASUREMENT AXIS, comparison plot only: the region from
  # y_cut_from to y_cut_to is cut out. Blank is no cut. See y_axis_plan() in the
  # shared block.
  #
  # y_cut_share IS A FIXED CAP, NOT A SETTING: the part above the cut is drawn
  # at its natural scale and never takes more than this percent of the height.
  # There is no "Upper part (%)" field, because a cap changes
  # nothing while the part above is short, which is the usual case.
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
  n_count       = TRUE,
  legend        = TRUE,
  export_width  = FIGURE_PRESETS$onehalf$width,
  export_height = FIGURE_PRESETS$onehalf$height,
  export_dpi    = "300",
  export_format = "png"
)

# What a plot type implies for the optional violin layer, given what the
# operator currently has switched on. PURE — no session, no input, no side
# effects — so the whole policy is one table that can be reasoned about
# without a browser.
#
# `cur` is the CURRENT layer state, and returning it unchanged is what makes
# the layer sticky: switching Bar -> Box must not resurrect a violin the
# operator deliberately turned off. Only a rule that names it overrides them.
#
#   bar / box  violin OFF - both already show a summary shape, and a violin on
#                           top of one is two competing summaries of the same
#                           data in the same space.
#   violin     violin ON  - that type is defined as this layer with nothing
#                           underneath it.
#
# SAME SHAPE AS THE MULTI-REPLICATE ANALYSIS APP'S, ONE LAYER SHORT. There is
# no beeswarm input here and no SuperPlot type, so those rows are absent rather
# than inert. If a type is ever added to one app, the tables stop matching on
# purpose.
#
# The operator can switch it back afterwards; this applies on a CHANGE of plot
# type only. See plot_layers in server() for who calls it and why the result is
# not read back out of the browser.
reconcile_layers <- function(type, cur) {
  switch(type,
    bar    = list(violin = FALSE),
    box    = list(violin = FALSE),
    violin = list(violin = TRUE),
    cur)
}

# Neutral tones for a layer that has opted out of its color scale. Two values
# per tone because the marks and the violin body need very different weights: a
# point at the violin's grey would vanish into it.
#
# BYTE-IDENTICAL TO THE CROSS APP'S. The per-cell points here were hardcoded to
# "grey25" and "dark" makes them "grey20" - a five-unit shift, which is below
# what anyone can see on a 1.2pt dot at 50% opacity. Keeping the two apps'
# constant identical is worth more than reproducing the old value exactly,
# because a shared constant that differs by a hair is the kind of drift the
# block-identity check exists to catch elsewhere.
NEUTRAL_TONES <- list(
  dark   = list(mark = "grey20", violin = "grey80"),
  medium = list(mark = "grey45", violin = "grey87"),
  light  = list(mark = "grey65", violin = "grey93")
)

# The summary statistics of summary_data(), one block for every statistic.
#   dat          — data frame (already grouped)
#   measure_cols — the column to summarise: summary_data() passes one measure
# n counts that measure's values, as the SEM does: a cell with none for it (a
# mean puncta area with no puncta, a NaN) is no part of the n beside the mean.
summarise_measurements <- function(dat, measure_cols) {
  dat |>
    summarise(
      across(all_of(measure_cols), list(
        Mean     = ~mean(.x, na.rm = TRUE),
        SD       = ~sd(.x, na.rm = TRUE),
        SEM      = ~sd(.x, na.rm = TRUE) / sqrt(sum(!is.na(.x))),
        Median   = ~median(.x, na.rm = TRUE),
        IQR      = ~IQR(.x, na.rm = TRUE),
        Skewness = ~sample_skewness(.x, na.rm = TRUE)
      )),
      n = sum(!is.na(.data[[measure_cols[[1]]]])),
      .groups = "drop"
    )
}

# Constructs the group_names vector and condition-to-group-name map used
# by analyzed_data().
#
# TAKES STATE, NOT `input`. Reading input$Group_<i> and
# input$cond_groups directly would make the analysis depend on values having
# round-tripped through the browser - the reason the settings restore needed a
# polling gate at all. Its arguments come from the group_names() and
# cond_group() reactiveVals, which a restore can simply assign.
#   n_groups    — integer, number of groups
#   group_names — character vector of group names, indexed 1..n_groups
#   cond_group  — named list/vector: raw condition name -> group index
#   conditions  — character vector of raw condition names
# Returns list(group_names, group_map).
build_group_lookup <- function(n_groups, group_names, cond_group, conditions) {
  n_groups <- safe_group_count(n_groups)
  gn <- vapply(seq_len(n_groups), function(i) {
    val <- if (i <= length(group_names)) group_names[[i]] else NULL
    if (is.null(val) || is.na(val) || val == "") paste("Group", i) else val
  }, character(1))

  group_map <- vapply(as.character(conditions), function(c) {
    g <- pick(cond_group, c, 1L)
    g <- if (is.null(g) || is.na(g)) 1L else as.integer(g)
    # CLAMP IS LOAD-BEARING NOW THAT ASSIGNMENTS LIVE IN STATE. While these
    # came from the radio matrix, an index above n_groups was impossible -
    # the radios only existed for 1..n. A reactiveVal outlives a group-count
    # change, so lowering the count leaves assignments pointing past the end,
    # and gn[g] would hand back NA. An NA group name silently drops every row
    # for that condition out of the plot's Group factor.
    if (g < 1L || g > n_groups) g <- 1L
    gn[g]
  }, character(1))

  list(group_names = gn, group_map = group_map)
}

# --- Sort and group by name -------------------------------------------------
#
# The Data organization button. Both halves read the numbers in a condition's
# display name, and a name with no number is left alone by both.
#
# A NUMBER KEEPS ITS DECIMAL PART, so "Drug 0.5 uM" reads as 0.5 rather than as
# a 0 followed by a last number of 5.
NAME_NUMBER_PATTERN <- "[0-9]+(?:\\.[0-9]+)?"

# For each name: the exact text before its last number, less the spaces at its
# ends, which a field does not show, and the value of that number. NA for a name
# with no number.
name_number_parts <- function(x) {
  x    <- as.character(x)
  hits <- gregexpr(NAME_NUMBER_PATTERN, x, perl = TRUE)
  last_at  <- vapply(hits, function(h) as.integer(h[length(h)]), integer(1))
  last_len <- vapply(hits, function(h) {
    as.integer(attr(h, "match.length")[length(h)])
  }, integer(1))
  none <- last_at < 1L
  before_last <- trimws(substr(x, 1L, last_at - 1L))
  last <- suppressWarnings(as.numeric(substr(x, last_at,
                                             last_at + last_len - 1L)))
  before_last[none] <- NA_character_
  last[none]        <- NA_real_
  list(before_last = before_last, last = last)
}

# Digit runs padded to one width, so "Drug2" sorts ahead of "Drug10" as text.
natural_name_key <- function(x) {
  hits <- gregexpr("[0-9]+", x)
  regmatches(x, hits) <- lapply(regmatches(x, hits), function(d) {
    paste0(strrep("0", pmax(0L, 20L - nchar(d))), d)
  })
  x
}

# Names reordered by the text before the last number, then by that number
# ascending. A name with no number keeps the slot it holds, and names level on
# both keep their order. method = "radix" so the order does not depend on the
# locale, which differs between a local R and webR.
name_number_order <- function(display_names) {
  parts <- name_number_parts(display_names)
  has   <- !is.na(parts$last)
  key   <- natural_name_key(parts$before_last[has])
  moved <- which(has)[order(tolower(key), key, parts$last[has],
                            method = "radix")]
  display_names[has] <- display_names[moved]
  display_names
}

# For each name: its first word and the name without it. `word` is NA, and `rest`
# the name as it was, for a name with no number, for one whose first word has no
# letter, which is a dose ("10 nM") and not a name, and for a one-word name,
# which would leave nothing to call the condition.
name_first_word <- function(x) {
  x    <- as.character(x)
  text <- trimws(x)
  word <- sub("[[:space:]].*$", "", text)
  rest <- trimws(substring(text, nchar(word) + 1L))
  has  <- !is.na(name_number_parts(x)$last) & grepl("[[:alpha:]]", word) &
    nzchar(rest)
  word[!has] <- NA_character_
  rest[!has] <- x[!has]
  list(word = word, rest = rest)
}

# One group for each distinct first word, numbered in the order of
# `display_names`. A name that gives no word stays in the group it is in now,
# `kept_group`, by that group's name. NULL when no name gives one. Returns
# list(names, index, conditions), the last two parallel to the input,
# `conditions` being the names with the group's word taken off.
name_word_groups <- function(display_names, kept_group) {
  parts <- name_first_word(display_names)
  has   <- !is.na(parts$word)
  if (!any(has)) return(NULL)
  group  <- ifelse(has, parts$word, as.character(kept_group))
  groups <- unique(group)
  list(names = groups, index = match(group, groups), conditions = parts$rest)
}

# The order of the rows in the Conditions list, from each row's display name,
# that name's place in the order in force, and its group.
#
# A NAME IN MORE THAN ONE GROUP LISTS THE ROWS GROUP BY GROUP. "1 uM" under two
# drugs would otherwise put the drugs' rows in turn down the list.
condition_row_order <- function(display, display_pos, group) {
  shared <- any(vapply(split(group, display),
                       function(g) length(unique(g)) > 1L, logical(1)))
  if (shared) order(group, display_pos) else order(display_pos, group)
}


# =============================================================================
# RENAMES, AND WHAT A MATH OPERAND IS ALLOWED TO BECOME
# =============================================================================
# A math operand names a condition, a group or a measurement column by its
# DISPLAY name, which the operator can change at any time. Two things went
# wrong here, silently, and these functions are the fix for both.
#
#   1. A rename left the operand naming nothing. Measured: renaming the
#      reference of "Divide All By Ctrl" to "Control" made the next run skip
#      the operation (correct), and then...
#   2. ...the operand box fell back to its first choice, "All", the browser
#      sent that back as though chosen, and the run after became "Divide All
#      By All", which normalises every condition to its own mean. One intended
#      setup, three different figures, no message.
#
# So a rename is CARRIED into the operands where it is unambiguous, and an
# operand that still names nothing is KEPT and shown as missing, never
# replaced. Plain functions at file scope, so they can be tested without a
# session.

# Which display names one edit renamed, and to what.
#
# `old` and `new` carry the same KEYS - raw condition names, or group indices -
# with the display name each had before and after the edit. Returns a named
# chr: names are the old display names, values the new ones.
#
# A name is carried only when all three hold:
#   1. nothing in `new` still carries it - it really went away
#   2. every key that carried it now carries the same one name - not a split
#   3. that name was not already in use - a rename, not a merge
#
# ANYTHING ELSE IS LEFT ALONE ON PURPOSE. A merge pools two folders under one
# name and a split divides one; which of them an operand meant is a decision,
# not a lookup. Guessing is how an operand ends up pointing at a different
# condition with nothing on screen to say so. Left alone, it shows as missing.
rename_map <- function(old, new) {
  keys <- intersect(names(old), names(new))
  out  <- character(0)
  if (length(keys) == 0) return(out)
  old  <- old[keys]
  new  <- new[keys]
  for (nm in unique(unname(old))) {
    if (nm %in% new) next
    to <- unique(unname(new[old == nm]))
    if (length(to) != 1L || to %in% old) next
    out[[nm]] <- to
  }
  out
}

# `x` with every name that `renames` carried replaced by its new name.
carry_names <- function(x, renames) {
  if (length(renames) == 0 || length(x) == 0) return(x)
  hit <- x %in% names(renames)
  x[hit] <- unname(renames[x[hit]])
  x
}

# The math operations with the operands of ONE Within kind carried through
# `renames`. A condition rename says nothing about a group, or a measurement
# column, that happens to share the name, so only rows of that kind change.
# "All" is the operand keyword rather than a name, and is never touched.
carry_math_renames <- function(ops, renames, within) {
  if (length(renames) == 0 || length(ops) == 0) return(ops)
  lapply(ops, function(op) {
    if (!identical(op$within %||% "Conditions", within)) return(op)
    for (f in c("operand1", "operand2")) {
      v <- op[[f]]
      if (is.null(v) || identical(v, "All")) next
      op[[f]] <- carry_names(v, renames)
    }
    op
  })
}

# The Within choices for one math row. Groups is offered when there is more
# than one group to choose between, OR when the row already says Groups:
# taking the choice away used to convert the row to Conditions, which turned
# its group operands into condition operands without anyone choosing that.
math_within_choices <- function(n_groups, within) {
  if (n_groups > 1 || identical(within, "Groups")) {
    c("Conditions", "Groups", "Measurements")
  } else {
    c("Conditions", "Measurements")
  }
}

# The choices one operand box offers, as label = value.
#
# A VALUE THAT IS NOT AMONG THEM IS KEPT AND LABELLED MISSING, NEVER REPLACED.
# Kept, it reaches apply_math_ops() unchanged, and that skips an operation
# whose operand names nothing - which math_note says in words. Replaced by the
# first choice, it was the second half of the fault described above.
#
# `shown` labels measurement columns with their renamed names (see
# resolve_measurement_renames()); the values stay the original names, which is
# what an operand holds.
math_operand_choices <- function(within, value, cond_levels, group_names,
                                 measurements, shown = NULL) {
  within <- within %||% "Conditions"
  base <- switch(within,
                 Measurements = measurements,
                 Groups       = c("All", group_names),
                 c("All", cond_levels))
  base    <- unique(as.character(base))
  choices <- if (identical(within, "Measurements")) {
    measurement_choices(base, shown)
  } else {
    setNames(base, base)
  }
  if (!is.null(value) && !is.na(value) && nzchar(value) && !value %in% base) {
    choices <- c(choices, setNames(value, paste0(value, " (missing)")))
  }
  choices
}

# Which operands of each operation name nothing in the data. One entry per
# operation that has any: list(op = index, kind = "condition" | "group" |
# "measurement", names = the operands that are missing). For a Measurements
# row "All" counts as missing, because it names no column and the run skips it.
stale_math_operands <- function(ops, cond_levels, group_names, measurements) {
  out <- list()
  for (i in seq_along(ops)) {
    op     <- ops[[i]]
    within <- op$within %||% "Conditions"
    valid  <- switch(within,
                     Measurements = measurements,
                     Groups       = c("All", group_names),
                     c("All", cond_levels))
    vals <- c(op$operand1, op$operand2)
    vals <- vals[!is.na(vals) & nzchar(vals)]
    gone <- unique(vals[!vals %in% valid])
    if (length(gone) == 0) next
    out[[length(out) + 1L]] <- list(
      op    = i,
      kind  = switch(within, Measurements = "measurement",
                     Groups = "group", "condition"),
      names = gone)
  }
  out
}

# --- Measurement renames ------------------------------------------------------
#
# A RENAMED MEASUREMENT KEEPS ITS ORIGINAL NAME AS ITS IDENTITY. The column in
# the data is never renamed; the new name is a label, applied wherever a
# measurement name is shown or written. So the selected measurement, the Math
# operands under Within Measurements, the scatter's axes and the settings file
# all keep naming the column whatever is typed, and editing or removing a
# rename row cannot leave any of them naming nothing. Condition names work the
# other way, and need rename_map() above to carry each rename into what refers
# to them. Renames are applied live: a
# rename changes no number, and a name already in use is refused, so two
# measurements can never merge the way two conditions do.
#
# THE ROWS ARE ONE LOOKUP FROM THE ORIGINAL NAMES, applied in order: each row
# sees the names the rows above it produced, which is what its dropdown shows.
# A row whose name is blank or unchanged does nothing. A row is skipped, and
# rename_note says why, when its measurement is not in the data, when its name
# is already shown by another measurement, or when the name is one an export
# writes as a column of its own.

# The names no measurement may be renamed to. Evaluated at call time, because
# CELL_KEY_FULL is defined further down this file. "Fence" is a column of
# Outliers.csv.
measurement_rename_reserved <- function() {
  unique(c(IDENTIFIER_COLS, CELL_KEY_FULL, "raw_Condition", SOURCE_DATA_COL,
           OBJECT_COL, "Fence"))
}

# Resolves the rename rows against the measurement columns present.
#
#   shown    named chr, original name -> the name shown for it
#   before   one entry per row: `shown` as it stood before that row applied,
#            which is what the row's own dropdown lists
#   skipped  list(row, from, to, why) for each row that was refused; `why` is
#            "missing", "reserved" or "in_use"
resolve_measurement_renames <- function(measurements, renames,
                                        reserved = measurement_rename_reserved()) {
  measurements <- as.character(measurements)
  shown   <- setNames(measurements, measurements)
  before  <- vector("list", length(renames))
  skipped <- list()
  for (i in seq_along(renames)) {
    before[[i]] <- shown
    from <- as.character(renames[[i]]$from %||% "")
    to   <- as.character(renames[[i]]$to   %||% "")
    if (length(from) != 1L || is.na(from) || !nzchar(from)) next
    to <- if (length(to) != 1L || is.na(to)) "" else trimws(to)

    why <- if (!from %in% measurements) {
      "missing"
    } else if (!nzchar(to) || identical(to, shown[[from]])) {
      NULL
    } else if (to %in% reserved) {
      "reserved"
    } else if (to %in% shown[names(shown) != from]) {
      "in_use"
    } else {
      shown[[from]] <- to
      NULL
    }
    if (!is.null(why)) {
      skipped[[length(skipped) + 1L]] <- list(row = i, from = from, to = to,
                                              why = why)
    }
  }
  list(shown = shown, before = before, skipped = skipped)
}

# `x`, a vector of original measurement names, as shown. A name `shown` does
# not carry is returned unchanged.
shown_measurement <- function(x, shown) {
  hit <- x %in% names(shown)
  x[hit] <- unname(shown[x[hit]])
  x
}

# A select's choices over measurement columns: the original names as values,
# labelled with the names shown.
measurement_choices <- function(measurements, shown) {
  setNames(measurements, shown_measurement(measurements, shown))
}

# The choices one rename row's dropdown offers: the measurements as the rows
# above it left them. A measurement the data does not carry is kept and
# labelled missing, as math_operand_choices() keeps an operand, so the
# browser's echo equals state.
rename_row_choices <- function(before, value) {
  choices <- setNames(names(before), unname(before))
  if (!is.null(value) && length(value) == 1L && !is.na(value) &&
      nzchar(value) && !value %in% names(before)) {
    choices <- c(choices, setNames(value, paste0(value, " (missing)")))
  }
  choices
}


# compute_outlier_filter() is in the SHARED HELPER BLOCK above: Multi-replicate
# analysis applies the same fence to replicates exported without one.


# =============================================================================
# CELLPROFILER INGEST
# =============================================================================
# CellProfiler output does not carry the composite Label the ImageJ macros
# write. It has one column per metadata field and one per module measurement,
# so it cannot go through the Label regex at all. These functions reshape it
# into the same frame tidy_data() produces for ImageJ:
#
#   Channel, Measurement, Condition, Image, CellNumber, <measurements>
#
# They are PLAIN FUNCTIONS, not reactives. Everything downstream sits on a
# reactive chain that has already been flattened once because its depth killed
# R inside the WebAssembly worker on macOS; putting a hundred lines of
# reshaping into another nested reactive would walk straight back into it.
# Plain functions also mean this is testable without a browser, which is how
# the port below was checked against the standalone tidyverse script.
#
# The contract with CellProfiler is written on the CellProfiler side, inside
# Colocalization.cpproj's Metadata module - a binary file that cannot be
# diffed. It produces Metadata_Condition, Metadata_ImageID and Metadata_CellID.
# Nothing checks that the two agree; a mismatch surfaces as blank columns here,
# not as an error there.
# =============================================================================

CP_META_DROP <- c("ImageNumber", "ObjectNumber")
CP_CHANNEL_RE <- "Channel[0-9]+"

# Measurement columns are everything that is neither metadata nor a
# CellProfiler bookkeeping column. Order-agnostic: CellProfiler is not
# consistent about whether metadata comes before or after the measurements.
#
# THE FileName_/PathName_ EXCLUSION IS LOAD-BEARING, and a real export is what
# revealed it. CellProfiler writes one bookkeeping column per loaded image:
#
#   FileName_Channel1   "Cell 1 Snap-39325 Channel1.tif"
#   PathName_Channel1   "C:\...\CellProfiler Images"
#   FileName_Mask       ...
#
# Those names CONTAIN "Channel1" and "Channel2". Treated as measurements they
# look like single-channel columns, which flips the reshaping into its
# split-by-channel case: every cell becomes one row per channel and the real
# colocalization values are copied across both. On the operator's 343-cell
# export that produced 686 rows - every n doubled, and SEM computed over
# duplicated values, so it would read as roughly 1/sqrt(2) of the truth. No
# error anywhere. The standalone tidier still does exactly this.
#
# The numeric test is the backstop rather than the primary rule: a measurement
# is a number, and CellProfiler may add bookkeeping columns this prefix list
# has never heard of.
cp_measurement_cols <- function(df) {
  cols <- names(df)
  cols <- cols[!grepl("^Metadata_", cols) &
               !grepl("^(FileName|PathName|URL)_", cols) &
               !(cols %in% CP_META_DROP)]
  cols[vapply(df[cols], is.numeric, logical(1))]
}

# Every Channel<N> named by a column. A colocalization metric names two
# ("Correlation_Manders_Channel1_Channel2"); an intensity metric names one.
cp_channel_refs <- function(x) regmatches(x, gregexpr(CP_CHANNEL_RE, x))

# CellProfiler measurement columns are Module_Metric_Channel_Object, and its
# per-object files leave the object off. The module prefix is dropped, and so is
# the object where every column ends in the same word: that is what an object
# name is. Any other last part says which measurement it is - the ring in
# "FracAtD_1of4", the order in "Zernike_3_1", the axis in "Center_X" - and
# dropping it made several columns one, holding only the first.
#
# A NAME THAT WOULD BE A BARE NUMBER, OR THE SAME AS ANOTHER, KEEPS ITS MODULE
# ("Granularity_1", and "Location_Center_X" beside "AreaShape_Center_X").
cp_trim_name <- function(x) {
  last  <- unique(sub(".*_", "", x))
  chan  <- paste0("^", CP_CHANNEL_RE, "$")
  # One column alone cannot show a shared ending, so its last part is taken for
  # an object only where it follows a channel
  shared <- length(last) == 1L && grepl("^[A-Za-z][A-Za-z0-9]+$", last) &&
    !grepl(chan, last) &&
    (length(x) > 1L || grepl(paste0("_", CP_CHANNEL_RE, "_[^_]+$"), x[1])) &&
    all(lengths(strsplit(x, "_", fixed = TRUE)) > 2L)
  whole <- if (shared) sub("_[^_]+$", "", x) else x
  short <- sub("^[^_]+_", "", whole)
  keep  <- grepl("^[0-9]+$", short) | short %in% short[duplicated(short)]
  short[keep] <- whole[keep]
  short
}

# Reshape one CellProfiler export. Returns the app's internal frame.
#
# Three cases, following the standalone tidier:
#   1. No column names a single channel - a pure colocalization run, where
#      every metric names a PAIR. There is no channel to attribute a row to.
#      The standalone script leaves Channel blank here; this fills it with 1
#      and leaves the pair in the column name, because a blank Channel makes
#      the whole file unselectable downstream and loses information for
#      nothing.
#   2. Every single-channel column names the SAME channel - use it, and strip
#      it from the names.
#   3. They name DIFFERENT channels - split so each cell x channel is its own
#      row, which is exactly the shape the ImageJ path produces. Pair columns,
#      and columns that name no channel (AreaShape), are carried onto every
#      channel row since they belong to no single one. A measurement taken in
#      some channels only is blank on the others' rows.
cp_tidy <- function(df) {
  if (!"Metadata_ImageID" %in% names(df)) {
    stop("Not a CellProfiler export: no Metadata_ImageID column.")
  }
  df <- df[!is.na(df$Metadata_ImageID) & nzchar(df$Metadata_ImageID), , drop = FALSE]

  meas <- cp_measurement_cols(df)
  if (length(meas) == 0) stop("CellProfiler export has no measurement columns.")

  refs   <- cp_channel_refs(meas)
  n_ref  <- lengths(refs)
  single <- meas[n_ref == 1]
  multi  <- meas[n_ref != 1]   # a pair of channels, or none

  # ImageJ's results table writes a comma in a Label as a semicolon (IJM Book of Laws,
  # saveAs("Results")), so the ImageJ side of a join holds "a;b" for the name
  # "a,b", and parse_imagej_columns() reads the identifier columns the same
  # way: the names are written that way here too, or the two never meet
  base <- data.frame(
    Condition  = gsub(",", ";", as.character(df$Metadata_Condition %||% NA), fixed = TRUE),
    Image      = gsub(",", ";", as.character(df$Metadata_ImageID), fixed = TRUE),
    CellNumber = as.character(df$Metadata_CellID %||% NA),
    stringsAsFactors = FALSE
  )

  if (length(single) == 0) {
    # CASE 1
    out <- cbind(Channel = "1", Measurement = "1", base,
                 df[, meas, drop = FALSE])
  } else {
    chans <- unique(unlist(refs[match(single, meas)]))
    if (length(chans) == 1) {
      # CASE 2
      keep <- df[, c(single, multi), drop = FALSE]
      names(keep)[seq_along(single)] <- sub(paste0("_", chans), "",
                                            single, fixed = TRUE)
      out <- cbind(Channel = sub("Channel", "", chans),
                   Measurement = "1", base, keep)
    } else {
      # CASE 3
      chans <- chans[order(as.integer(sub("Channel", "", chans)))]
      parts <- lapply(chans, function(ch) {
        cols <- single[vapply(refs[match(single, meas)],
                              function(r) identical(r[1], ch), logical(1))]
        keep <- df[, c(cols, multi), drop = FALSE]
        names(keep)[seq_along(cols)] <- sub(paste0("_", ch), "", cols,
                                            fixed = TRUE)
        cbind(Channel = sub("Channel", "", ch), Measurement = "1", base, keep)
      })
      out <- as.data.frame(dplyr::bind_rows(parts))
    }
  }

  meta_out <- c("Channel", "Measurement", "Condition", "Image", "CellNumber")
  val_cols <- setdiff(names(out), meta_out)
  names(out)[match(val_cols, names(out))] <- cp_trim_name(val_cols)

  # CellNumber is a metadata STRING from a filename regex; the ImageJ path
  # yields a bare number. Strip anything non-numeric, and a leading zero, so
  # both sides agree: the metadata is read as text, so "01" stays "01".
  out$CellNumber <- sub("^0+(?=[0-9])", "", gsub("[^0-9]", "", out$CellNumber), perl = TRUE)
  out[order(out$Image, out$CellNumber, out$Channel), , drop = FALSE]
}

# Does this look like CellProfiler output? Used only to word read_source()'s
# refusal when no parser accepts the file, never to choose a parser: the format
# is the parser that succeeds, and guessing at it from the column names is how a
# file gets parsed as something it is not.
looks_like_cellprofiler <- function(cols) {
  "Metadata_ImageID" %in% cols && !("Label" %in% cols)
}


# =============================================================================
# MULTI-SOURCE INGEST — several measurement CSVs joined per cell
# =============================================================================
# Every routine measures the SAME cells and writes its own CSV, and until now
# the files never met: cross-routine analysis - does fragmentation track puncta
# count WITHIN a cell - happened in someone's spreadsheet. These functions join
# them, so one cell carries its intensity, its mito morphology and its puncta
# count in one row.
#
# THE JOIN KEY IS THE CELL, AND NOTHING ELSE.
#
#   Condition + ROIType + CellNumber + Image
#
# It is guaranteed consistent because every routine builds its identifiers
# through the same MakeLabel() and TidyResultsCSV() in the shared measurement
# block, which is why they are in the block. ROIType leaves the key the moment a CellProfiler
# file joins the set - that path measures objects and emits no Cell/Selection
# token at all - so a mixed set keys on Condition + Image + CellNumber.
# join_key_for() derives this rather than hard-coding it.
#
# EACH FILE IS PIVOTED TO ONE-ROW-PER-CELL **BEFORE** THE JOIN, AND THAT IS THE
# WHOLE DESIGN. It is not a performance choice.
#
# Channel and Measurement are per-file dimensions. Intensity measures channels
# 1 and 2; MitoMorphology measures channel 3; Subcellular Compartments numbers
# its sub-regions from whichever compartments were enabled, so its Measurement2
# may be a nucleus while Mito's Measurement1 is the whole cell. Joining long
# frames on the cell key would multiply rows across each file's channels, and
# joining on Measurement would silently pair a nucleus with a mitochondrion.
# Pivoting first folds each file's own Channel and Measurement into ITS OWN
# column names, so both dimensions stop being join keys and become part of a
# name that says which file it came from. The join is then genuinely 1:1.
#
# The pivot is the identical call analyzed_data() used to make, so a single
# uploaded file produces byte-identical column names and exports to before.
# =============================================================================

# The cell's identity. ROIType is included but optional - see join_key_for().
CELL_KEY_FULL <- c("Condition", "ROIType", "Image", "CellNumber")

# Everything an internal long frame carries that is not a measurement.
INTERNAL_META <- c("Channel", "Measurement", CELL_KEY_FULL)

# Sorts "1","2","10" as numbers, falling back to string order for anything
# that is not an integer. FILE SCOPE, not inside the server: it is a pure
# function, and under webR a plain call costs one stack frame where a reactive
# costs roughly thirty.
numeric_sort <- function(x) x[order(suppressWarnings(as.integer(x)), x)]

# A uiOutput that is NOT BLANK until R first answers.
#
# uiOutput builds exactly this - a tag carrying the output id and the
# shiny-html-output class - and replaces its contents on the first flush. Given
# seed content it does the same thing, but WARNS every time ("Unnamed elements
# in ... will be replaced with dynamic UI"), which is true and is the point, and
# which shinylive would print in red on every page load and every added row.
#
# Written out instead. The contract is one id and one class; there is nothing
# else in uiOutput to reproduce.
seeded_ui_output <- function(id, ...) {
  span(id = id, class = "shiny-html-output", ...)
}

# The experiment date, or NULL if what was typed is not one.
#
# NAMED parse_ RATHER THAN valid_ BECAUSE THE REACTIVE THAT WRAPS IT TAKES THAT
# NAME. A reactive is itself a function, so a reactive called valid_experiment_date
# whose body called valid_experiment_date(x) would call ITSELF with an argument
# rather than reaching this - and it would fail at the first read, not at parse.
#
# A PLAIN FUNCTION AT FILE SCOPE so it can be exercised without a browser. The
# download gate is the only thing standing between a typo and an export stamped
# with a date that does not exist, and a gate that cannot be tested is not one.
#
# WHAT THE RULE IS ACTUALLY FOR, because it is not this app's own.
#
# THE MULTI-REPLICATE ANALYSIS APP NEVER PARSES THIS FIELD. Checked in its source:
# Experiment_Date is in its IDENTIFIER_COLS, so value_cols() excludes it BY NAME
# and its content is never read as a measurement; standardize_rep_cells() keeps
# the column and collapse_to_replicate_summary() carries first(Experiment_Date)
# per replicate. There is no as.Date anywhere in it. So the downstream app
# imposes NO format at all - it needs a string, and any string survives.
#
# The requirement is therefore human rather than mechanical: what lands in the
# Multi-replicate analysis app's table has to read as a date to whoever opens
# it. That is a much weaker rule than a single fixed format, and pinning it to
# MM/DD/YYYY alone rejected input that is perfectly good downstream - ISO
# especially.
#
# WHAT COUNTS:
#
#   1/5/26   01/05/2026   1-5-2026     month/day/year, 2- or 4-digit year
#   2026-01-05   2026/1/5              ISO, four-digit year first
#
#   13/1/26   2/30/26   5 Jan 2026   ""      -> NULL
#
# WHICH ORDER IS DECIDED BY WHERE THE FOUR-DIGIT YEAR IS, not by the separator.
# 2026-01-05 and 01-05-2026 are both hyphenated and mean different things; the
# only thing that distinguishes them is which end carries the year.
#
# IT IS A REAL PARSE, NOT A SHAPE MATCH. 13/01/2026 and 02/30/2026 satisfy any
# reasonable regex and neither is a day. as.Date() with an explicit format
# returns NA for both, which is the check that matters.
#
# %y IS TWO DIGITS AND R DECIDES THE CENTURY: strptime maps 00-68 to 20xx and
# 69-99 to 19xx. That is the platform's rule, not this app's.
#
# RETURNS THE ORIGINAL STRING, NOT THE PARSED DATE. Every export writes what the
# operator typed; normalising it here would silently rewrite the stamp on their
# files, and the Multi-replicate analysis app shows that string verbatim.
parse_experiment_date <- function(x) {
  if (is.null(x)) return(NULL)
  x <- trimws(as.character(x))
  if (length(x) != 1L || is.na(x) || !nzchar(x)) return(NULL)

  norm <- gsub("-", "/", x)
  fmt <- if (grepl("^[0-9]{4}/[0-9]{1,2}/[0-9]{1,2}$", norm)) {
    "%Y/%m/%d"                                   # ISO, year first
  } else if (grepl("^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$", norm)) {
    "%m/%d/%Y"
  } else if (grepl("^[0-9]{1,2}/[0-9]{1,2}/[0-9]{2}$", norm)) {
    "%m/%d/%y"
  } else {
    return(NULL)
  }

  d <- suppressWarnings(as.Date(norm, format = fmt))
  if (is.na(d)) NULL else x
}

# A dimension qualifies the name ONLY when it actually varies WITHIN ITS OWN
# FILE, so a single-channel single-region file - which is every Intensity and
# Dispersion CSV - keeps bare names and its exported columns are unchanged:
#
#   1 channel,  1 region   ->  "Mean_Intensity"
#   N channels, 1 region   ->  "Channel1 Mean_Intensity"
#   1 channel,  M regions  ->  "Measurement2 Mean_Intensity"
#   N channels, M regions  ->  "Channel1 Measurement2 Mean_Intensity"
#
# MUST agree exactly with the names_glue in pivot_source() below.
#
# A CONSEQUENCE WORTH KNOWING. A file that measured only channel 3 yields a
# bare "Puncta_Count", not "Channel3 Puncta_Count", because nothing varies inside
# that file.
# The channel it was measured on is recorded in the routine's settings CSV,
# not in the column name - which is exactly how a single-channel file has
# always behaved here, and changing it would rename every existing export.
measurement_colname <- function(base, ch = NULL, ms = NULL) {
  paste0(if (!is.null(ch)) paste0("Channel", ch, " "),
         if (!is.null(ms)) paste0("Measurement", ms, " "),
         base)
}

# Default label for one upload row, derived from the filename the operator
# chose. Each measurement writes _<Name> Results.csv in its own
# _Measurement - <Name> folder, <Name> being the program and the mask it
# measured in (_Intensity-Mitochondrial_Mask Results.csv), and an experiment
# measured before that holds _IntensityResults.csv, _MitoMorphologyResults.csv
# and so on at the top of its results folder. Either way each file is named
# for what measured it, precisely so two cannot overwrite each other, so
# stripping the extension and the "Results" tail gives a usable name for free:
# Intensity-Mitochondrial_Mask, Intensity. Only the file's own name is read,
# never a folder before it (basename), so a file Load from folder brings in
# as _Measurement - <Name>/_<Name> Results.csv labels as <Name> too. The
# operator can overwrite it in the row's text field.
source_label_from_name <- function(fname) {
  b <- sub("\\.[Cc][Ss][Vv]$", "", basename(fname %||% ""))
  # A browser that has downloaded the same file twice appends " (1)". Strip it
  # BEFORE "Results", or "IntensityResults (1)" keeps the whole tail because
  # "Results" is no longer at the end. Two files that reduce to the same label
  # are separated by dedupe_labels(), which is the right place for it.
  b <- sub("[ _-]*\\([0-9]+\\)$", "", b)
  b <- sub("[ _-]*[Rr]esults$", "", b)
  # The underscore every results file's name starts with, so the label is the
  # routine's name and not "_Intensity".
  b <- sub("^_", "", b)
  b <- trimws(gsub("[^A-Za-z0-9 ._-]", "", b))
  if (!nzchar(b)) "Source" else b
}

# Two rows may legitimately carry the same label - the operator typed "Mito"
# twice, or uploaded two copies of a filename. TWO SOURCES SHARING A LABEL
# WOULD COLLAPSE TWO COLUMNS INTO ONE, silently, so later duplicates are
# suffixed rather than left to clash.
dedupe_labels <- function(labels) {
  out <- character(length(labels))
  seen <- character(0)
  for (i in seq_along(labels)) {
    lab <- labels[i]
    n <- 2L
    while (lab %in% seen) {
      lab <- paste0(labels[i], " ", n)
      n <- n + 1L
    }
    out[i] <- lab
    seen <- c(seen, lab)
  }
  out
}

# --- ImageJ results: the identifier columns ----------------------------------
#
# Every FluoroMAP measurement program writes the selection's identity as
# columns of their own, first, then OBJECT_COL, then the measurements
# (TidyResultsCSV() in the shared measurement block):
#
#   Condition, Image, Selection, Channel, Measurement, Object, Selection_Set,
#   <measurements>
#
# A results file written before them carries the same identity in one Label
# column, which split_labels() reads (THE LABEL, below). Both come out as the
# same long frame, so the two kinds of file merge with each other.
IMAGEJ_ID_COLS <- c("Condition", "Image", "Selection", "Channel", "Measurement")

# The three identifier columns no other format carries: a file holding any of
# them was meant as ImageJ results, which is how a refusal is worded.
IMAGEJ_ID_MARKERS <- c("Selection", "Channel", "Measurement")

# THE SELECTION SET a results file measured, in SET_COL on every row: the
# selections' own stamp, then the time of the Segmentation record they were
# measured against (SelectionSetValue() in the shared measurement block), as
# S<14 digits>-<14 digits or "none">. Selection numbers restart with every
# segmentation, so the numbers of two sets overlap almost completely, and only
# this says they are not the same selections.
#
# AN ATTRIBUTE OF THE FILE, as OBJECT_COL is. "Unknown" or blank is not recorded:
# a set made before the stamp, or CellProfiler output, which is not a disagreement.
SET_COL <- "Selection_Set"
SET_NOT_RECORDED <- c("", "Unknown")

# One file's SET_COL -> list(set, fault), as parse_object_col() for OBJECT_COL.
parse_set_col <- function(values) {
  if (is.null(values)) return(list(set = NA_character_, fault = NULL))
  v <- trimws(as.character(values))
  v[is.na(v)] <- ""
  v[v %in% SET_NOT_RECORDED] <- ""
  u <- unique(v)
  if (length(u) > 1L) {
    return(list(set = NA_character_,
                fault = "has more than one selection set in its Selection_Set column"))
  }
  if (length(u) == 0L || !nzchar(u)) return(list(set = NA_character_, fault = NULL))
  list(set = u, fault = NULL)
}

# A set's 14 digits as a person reads them, on the 12-hour clock. Built from the
# digits and no date class, so the words do not depend on webR's locale.
set_time_shown <- function(digits) {
  if (!grepl("^[0-9]{14}$", digits)) return(digits)
  h <- as.integer(substr(digits, 9, 10))
  sprintf("%s-%s-%s %d:%s:%s %s", substr(digits, 1, 4), substr(digits, 5, 6),
          substr(digits, 7, 8), if (h %% 12L == 0L) 12L else h %% 12L,
          substr(digits, 11, 12), substr(digits, 13, 14),
          if (h < 12L) "AM" else "PM")
}

# Why these files cannot be joined on their selections, or NULL. `sets` is each
# file's set, NA for one that records none, in `labels`' order. A nucleus
# results file's set is N and the 14 digits of the Many nuclei run that numbered
# its nuclei, so files from two numberings name different nuclei by one number.
selection_set_fault <- function(sets, labels) {
  u <- unique(stats::na.omit(sets))
  if (length(u) <= 1L) return(NULL)
  cut_of <- function(s) substring(sub("-.*$", "", s), 2)
  if (all(startsWith(u, "N"))) {
    has <- which(!is.na(sets))
    shown <- vapply(has, function(i) {
      paste0(labels[i], ": numbered ", set_time_shown(cut_of(sets[i])))
    }, character(1))
    return(paste0("these files measured nuclei numbered by different Many nuclei runs (",
                  paste(shown, collapse = ", "),
                  "). Measure them again so they come from one Many nuclei run, or ",
                  "load only the files from one run"))
  }
  if (length(unique(cut_of(u))) > 1L) {
    has <- which(!is.na(sets))
    shown <- vapply(has, function(i) {
      paste0(labels[i], if (startsWith(sets[i], "N")) ": numbered " else ": segmented ",
             set_time_shown(cut_of(sets[i])))
    }, character(1))
    return(paste0("these files measured different selection sets (",
                  paste(shown, collapse = ", "),
                  "). Measure them again from the current selections, or load ",
                  "only the files from one segmentation"))
  }
  paste0("these files measured the same selections at different stages of ",
         "segmentation. Measure them again from the current selections")
}

# The labels of the files that record no set when others do, or none.
set_unchecked_labels <- function(sets, labels) {
  none <- is.na(sets)
  if (!any(none) || all(none)) return(character(0))
  labels[none]
}

# Which rows of `df` carry identifiers the analysis cannot read: a blank
# Condition or Image, or a Selection, Channel or Measurement that is not a
# whole number. `df` holds them as the file's text (read_source()).
bad_imagej_id_rows <- function(df) {
  txt   <- lapply(df[IMAGEJ_ID_COLS], function(x) trimws(as.character(x)))
  blank <- function(x) is.na(x) | !nzchar(x)
  whole <- function(x) !is.na(x) & grepl("^[0-9]+$", x)
  blank(txt$Condition) | blank(txt$Image) |
    !whole(txt$Selection) | !whole(txt$Channel) | !whole(txt$Measurement)
}

# One ImageJ results CSV in the identifier columns -> the app's internal LONG
# frame, or NULL.
#
# EVERY COLUMN BUT THE IDENTIFIERS AND OBJECT_COL IS A MEASUREMENT, wherever it
# stands: column order carries nothing on this path. A column with no name is
# not one either: ImageJ's row-number column, which the programs do not
# write but a file saved again by hand may hold.
#
# EVERY ROW, as for the Label: one row whose identifiers cannot be read
# rejects the file, for the reason given at parse_imagej_source().
#
# A COMMA IN A CONDITION OR AN IMAGE IS READ AS A SEMICOLON. The file holds the
# name as it is, but a Label file holds it with ";" (ImageJ's results table
# writes a Label's comma so), and so does cp_tidy(), so that one folder is one
# name to every file it is merged with.
#
# ROIType IS "Selection" ON EVERY ROW. The Selection column holds the number a
# Label's "Selection <n>" or, for an older set, "Cell <n>" did, and
# read_source() reads a Label's Cell as Selection, so these files merge with
# Label files of the same selections on the full key.
#
# EACH NAME IS TRIMMED AS THE LABEL REGEX TRIMS IT: the condition at both ends,
# the image at its start only, since the regex's last group runs to the end of
# the Label. Trimmed further, an image name ending in a space would be two
# names to an old and a new file of the same selections.
parse_imagej_columns <- function(df) {
  cols <- names(df)
  if (!all(IMAGEJ_ID_COLS %in% cols) || "Label" %in% cols) return(NULL)
  if (nrow(df) == 0 || any(bad_imagej_id_rows(df))) return(NULL)

  obj <- parse_object_col(df[[OBJECT_COL]])
  if (!is.null(obj$fault)) return(NULL)
  sel_set <- parse_set_col(df[[SET_COL]])
  if (!is.null(sel_set$fault)) return(NULL)

  meas <- setdiff(cols, c(IMAGEJ_ID_COLS, OBJECT_COL, SET_COL))
  meas <- meas[nzchar(trimws(meas))]
  id_text <- function(cl, which = "both") trimws(as.character(df[[cl]]), which = which)
  name_text <- function(cl, which = "both") gsub(",", ";", id_text(cl, which), fixed = TRUE)
  long <- data.frame(
    Channel     = id_text("Channel"),
    Measurement = id_text("Measurement"),
    Condition   = name_text("Condition"),
    ROIType     = "Selection",
    Image       = name_text("Image", "left"),
    CellNumber  = id_text("Selection"),
    stringsAsFactors = FALSE
  )
  list(
    long = cbind(long[INTERNAL_META], df[, meas, drop = FALSE]),
    base_measures = meas,
    object = obj$object,
    selection_set = sel_set$set
  )
}

# Why a file carrying any of IMAGEJ_ID_MARKERS cannot be read as ImageJ
# results, for read_source()'s status line.
imagej_columns_fault <- function(df) {
  cols <- names(df)
  missing <- setdiff(IMAGEJ_ID_COLS, cols)
  if ("Label" %in% cols && length(missing) == 0) {
    return(paste0("has both a Label column and the identifier columns - ",
                  "a measurement program writes one or the other"))
  }
  if (length(missing) > 0) {
    return(paste0("is missing the identifier column",
                  if (length(missing) > 1) "s", " ",
                  paste(missing, collapse = ", "),
                  " - ImageJ results need Condition, Image, Selection, ",
                  "Channel and Measurement"))
  }
  n_bad <- sum(bad_imagej_id_rows(df))
  if (n_bad > 0) {
    return(paste0("has identifiers the analysis cannot read on ", n_bad, " of ",
                  nrow(df), if (nrow(df) == 1) " row" else " rows",
                  " - Condition and Image must be filled in, and Selection, ",
                  "Channel and Measurement must be whole numbers"))
  }
  obj <- parse_object_col(df[[OBJECT_COL]])
  if (!is.null(obj$fault)) {
    return(paste0(obj$fault, " - a measurement program writes one kind of ",
                  "selection per file"))
  }
  sel_set <- parse_set_col(df[[SET_COL]])
  if (!is.null(sel_set$fault)) {
    return(paste0(sel_set$fault, " - a measurement program measures one ",
                  "selection set per file"))
  }
  "could not read the ImageJ results"
}

# --- THE LABEL: ImageJ results written before the identifier columns ---------
#
# `df` with the FluoroMAP Label split into its six fields. A Label the regex
# does not match comes back with ALL SIX NA - every group is required, so a
# match never leaves one empty - and that NA is how a malformed row is told.
split_labels <- function(df) {
  df |>
    extract(
      Label,
      into = c("Channel", "Measurement", "Condition", "ROIType", "CellNumber", "Image"),
      regex = "Channel(\\d+)\\s+Measurement(\\d+)\\s+(.+?)\\s+(Cell|Selection)\\s+(\\d+)\\s+(.+)",
      remove = FALSE
    )
}

# How many rows of `df` carry a Label split_labels() cannot read, or NA when
# there is no single Label column to read. read_source() prints it in the
# row's status line; parse_imagej_source() refuses on the same NA test.
count_bad_labels <- function(df) {
  if (sum(names(df) == "Label") != 1L) return(NA_integer_)
  sum(is.na(split_labels(df)$ROIType))
}

# One ImageJ results CSV with a Label column -> the app's internal LONG frame,
# or NULL.
#
# Same regex and the same "every column right of Label is a measurement" rule
# the app has always used, with one reserved name: OBJECT_COL, what the
# selections are, which every FluoroMAP measurement program writes on every row
# (a file measured before it existed has none, and reads as not recorded).
# Column order is load-bearing on this path. A file that also carries every
# identifier column is neither format, and parse_imagej_columns() declines it
# too.
parse_imagej_source <- function(df) {
  cols <- colnames(df)
  if (all(IMAGEJ_ID_COLS %in% cols)) return(NULL)
  label_idx <- which(cols == "Label")
  if (length(label_idx) != 1L || label_idx >= length(cols)) return(NULL)
  meas <- setdiff(cols[(label_idx + 1):length(cols)], OBJECT_COL)

  result <- split_labels(df)

  # EVERY ROW, NOT THE FIRST. Label format is controlled by the upstream ImageJ
  # macros, so a Label that does not parse means the wrong CSV was uploaded or
  # a macro wrote a bad one. There is no partial success: one malformed row
  # rejects every row.
  #
  # Test every row: a malformed row that got through would come back with all
  # six fields NA. It would count as a cell in an NA condition, and its NA
  # Channel and Measurement would make pivot_source() see two of each, so every
  # measurement in the file would be renamed "Channel1 Measurement1 <name>"
  # beside a "ChannelNA MeasurementNA <name>" twin. No error.
  if (nrow(result) == 0 || anyNA(result$ROIType)) return(NULL)

  # EVERY ROW AGAIN, for the object: one file is one selection set, so a second
  # value is not ImageJ output from this pipeline. No column is not a fault.
  obj <- parse_object_col(df[[OBJECT_COL]])
  if (!is.null(obj$fault)) return(NULL)

  list(
    long = result |> select(all_of(INTERNAL_META), all_of(meas)),
    base_measures = meas,
    object = obj$object
  )
}

# One CellProfiler export -> the same internal long frame, or NULL.
#
# cp_tidy() emits no ROIType, and that is correct rather than an omission:
# CellProfiler measures objects, and the ROI came from the ImageJ mask
# upstream. join_key_for() drops ROIType from the key when any source lacks it.
# Nor does it carry OBJECT_COL, so its record's object is NA: not recorded,
# which the merge never counts as a disagreement.
parse_cp_source <- function(df) {
  out <- tryCatch(cp_tidy(df), error = function(e) NULL)
  if (is.null(out) || nrow(out) == 0) return(NULL)
  list(
    long = out,
    base_measures = setdiff(names(out), INTERNAL_META)
  )
}

# --- Source data: the third input format ------------------------------------
#
# "Source data.csv" is written into every download by write_source_data() and
# read back here. It is tidy_data() as the run found it: one row per cell, the
# cell's identity, and every measurement under the name the analysis used,
# already qualified by channel, sub-region and - on a collision - source file.
# Nothing the operator did afterwards is in it: no rename, group, exclusion,
# math operation or outlier fence.
#
# AND THE OBJECT AND THE SELECTION SET, in OBJECT_COL and SET_COL on every row:
# the one value of the files it was read from, blank when none recorded it. A
# file written before a column has none of it and reads as not recorded.
#
# IT RE-ENTERS THE CHAIN WITH NOTHING LEFT TO PIVOT. Channel and Measurement are
# 1 on every row, so pivot_source() keeps every column name exactly as written,
# and a Source data file loaded alone reproduces the measurement names - and so
# the saved selection and math operations - of the run that wrote it.
#
# RECOGNISED BY SOURCE_DATA_COL ONLY, never by its shape: see the marker's
# comment in the shared block for the Replicate Data file that shape would let
# in.

# Why a file carrying SOURCE_DATA_COL cannot be read, or NULL if it can. One set
# of rules with two readers: parse_source_data() refuses on it, and read_source()
# prints it in the row's status line.
#
# FILES FROM BEFORE 1.0 ARE READ TOO: v1 is the file without OBJECT_COL, v2
# without SET_COL, and v3 is the file as it is now. What it lacks reads as not
# recorded.
SOURCE_DATA_READABLE <- c("v1", "v2", "v3", SOURCE_DATA_FORMAT)

source_data_fault <- function(df) {
  fmt <- unique(trimws(as.character(df[[SOURCE_DATA_COL]])))
  if (length(fmt) != 1L || !fmt %in% SOURCE_DATA_READABLE) {
    return(paste0("is a Source data file in a format this version cannot read (",
                  paste(fmt, collapse = ", "), ")"))
  }
  missing <- setdiff(c("Condition", "Image", "CellNumber"), names(df))
  if (length(missing) > 0) {
    return(paste0("is a Source data file missing ",
                  paste(missing, collapse = ", ")))
  }
  obj <- parse_object_col(df[[OBJECT_COL]])
  if (!is.null(obj$fault)) return(paste0("is a Source data file that ", obj$fault))
  sel_set <- parse_set_col(df[[SET_COL]])
  if (!is.null(sel_set$fault)) return(paste0("is a Source data file that ", sel_set$fault))
  if (length(setdiff(names(df), c(SOURCE_DATA_COL, OBJECT_COL, SET_COL, CELL_KEY_FULL))) == 0) {
    return("is a Source data file with no measurement columns")
  }
  # ONE ROW PER CELL, OR IT IS NOT SOURCE DATA. pivot_source() has nothing to
  # pivot here, so a repeated cell would reach the summaries as two cells and
  # count twice in every n.
  if (anyDuplicated(df[, intersect(CELL_KEY_FULL, names(df)), drop = FALSE]) > 0) {
    return("is a Source data file with more than one row for the same selection")
  }
  NULL
}

# A Source data file, read with its identifiers as TEXT.
#
# read.csv reads a condition folder named "01" as the number 1, and a
# CellNumber as an integer, which then will not join with the text CellNumber
# an ImageJ file yields: dplyr refuses the join outright. Only the columns the
# file has are named here, because read.csv warns about a colClasses name it
# cannot find. Condition and Image, never missing, are read as the file holds
# them (with_text_cols), so a condition named "NA" stays one.
read_source_data_csv <- function(path, cols) {
  ids <- intersect(c(SOURCE_DATA_COL, OBJECT_COL, SET_COL, CELL_KEY_FULL), cols)
  df <- read_csv_file(path, as_text = ids)
  with_text_cols(df, path, c("Condition", "Image"))
}

# One Source data file -> the internal long frame, or NULL. `df` comes from
# read_source_data_csv().
parse_source_data <- function(df) {
  if (!SOURCE_DATA_COL %in% names(df)) return(NULL)
  if (!is.null(source_data_fault(df))) return(NULL)
  id   <- intersect(CELL_KEY_FULL, names(df))
  meas <- setdiff(names(df), c(SOURCE_DATA_COL, OBJECT_COL, SET_COL, CELL_KEY_FULL))
  list(
    long = cbind(Channel = "1", Measurement = "1", df[, c(id, meas), drop = FALSE]),
    base_measures = meas,
    object = parse_object_col(df[[OBJECT_COL]])$object,
    selection_set = parse_set_col(df[[SET_COL]])$set
  )
}

# A number as text that reads back as the same number, as short as it can be.
#
# write.csv PRINTS 15 SIGNIFICANT DIGITS, and a CellProfiler value carries up to
# 17, so the default writer rounds those silently. 15 digits are tried first and
# 17 used only where 15 do not read back identical, so a value ImageJ printed to
# three decimals is still written as three decimals. NaN stays NaN, NA stays NA.
#
# EXACT FOR IMAGEJ, WITHIN A FEW ROUNDING STEPS FOR CELLPROFILER. R's own reader
# is not correctly rounded. Measured on R 4.6.1, 20,000 values of each
# kind: every value read from text of up to 15 significant digits - which is
# all ImageJ output - came back identical, while 9-24% of values read from 16-
# or 17-digit text came back one to three steps away, at most about 5e-16 of the
# value. That happens even at 17 digits: the reader lands on a neighbouring
# double from the correct decimal. A search of nearby decimals fixed only some; a hex float
# would fix all, and would be unreadable in a spreadsheet.
exact_number_text <- function(x) {
  s <- sprintf("%.15g", x)
  short <- is.finite(x) & suppressWarnings(as.numeric(s)) != x
  s[short] <- sprintf("%.17g", x[short])
  s[is.na(x) & !is.nan(x)] <- NA_character_
  s
}

# Writes "Source data.csv": SOURCE_DATA_COL first, OBJECT_COL second holding
# `object` (blank for NA), SET_COL third holding `selection_set` (blank for NA),
# then `dat` unchanged.
#
# QUOTES GO ON THE TEXT COLUMNS ONLY. The numbers are strings by the time they
# are written, and quoted they would still read back as numbers, but the file is
# meant to be opened by a person as well.
write_source_data <- function(dat, path, object, selection_set = NA_character_) {
  out <- data.frame(SOURCE_DATA_FORMAT, if (is.na(object)) "" else object,
                    if (is.na(selection_set)) "" else selection_set, dat,
                    check.names = FALSE, stringsAsFactors = FALSE)
  names(out)[1:3] <- c(SOURCE_DATA_COL, OBJECT_COL, SET_COL)
  text_cols <- which(!vapply(out, is.numeric, logical(1)))
  dbl <- vapply(out, is.double, logical(1))
  out[dbl] <- lapply(out[dbl], exact_number_text)
  write.csv(out, path, row.names = FALSE, quote = unname(text_cols))
}

# Read and parse ONE upload row. Returns a record describing what happened;
# `ok = FALSE` carries the reason, which is what the row's status line prints.
#
# A PLAIN FUNCTION, NOT A REACTIVE, and deliberately so. The chain downstream
# has already been flattened once because its depth killed R inside the
# WebAssembly worker on macOS; one reactive per upload row would put that
# straight back, and the row count is now unbounded.
read_source <- function(path, fname) {
  # EVERY RETURN CARRIES source AND name, THE FAILURES INCLUDED, so a row's
  # status line and the settings record can both say which parser was used.
  fail <- function(msg, src = NA_character_) {
    list(ok = FALSE, err = msg, source = src, name = fname)
  }

  got  <- read_any_csv(path)
  df   <- got$df
  path <- got$path %||% path
  # A FILE OF OBJECTS OR FRAMES IS REFUSED FIRST, by its columns (per_row_data,
  # shared block), before any parser sees it: it opens with a Label, so
  # parse_imagej_source would read it and n would count objects or frames as
  # selections. Its header alone is enough, so even an empty one says what it
  # is.
  per_row <- if (!is.null(df)) per_row_data(names(df), fname)
  if (!is.null(per_row)) {
    return(fail(paste0("Not loaded. ", basename(fname %||% "This file"), " is ", per_row$kind,
                       ", which Measurement processing does not read. Load the measurement's ",
                       per_row$results %||% "results file (its name ends in Results.csv)")))
  }
  if (semicolon_csv(path)) {
    return(fail(paste0("is separated by semicolons. Save it with commas, or load the ",
                       "file FluoroMAP wrote")))
  }
  # Excel's "Unicode text", and a workbook renamed .csv, hold zero bytes, and
  # read.csv makes a header of whatever comes before the first
  if (is.null(df) || any(tryCatch(readBin(path, "raw", 1000L), error = function(e) raw(0)) == 0)) {
    return(fail("is not a plain CSV file. Save it as CSV, separated by commas"))
  }
  if (nrow(df) == 0) return(fail("has no rows"))
  # CellProfiler's metadata and ImageJ's identifier columns as the file holds
  # them (with_text_cols): read.csv makes the image IDs "1.10" and "1.1" one
  # number, a condition folder "01" the number 1, and a condition named "NA" a
  # missing value. ImageJ's are taken only when all of them are there, so a
  # Source data or Replicate Data file's Condition and Image are left alone.
  text_cols <- c(grep("^Metadata_", names(df), value = TRUE),
                 if (all(IMAGEJ_ID_COLS %in% names(df))) IMAGEJ_ID_COLS)
  df <- tryCatch(with_text_cols(df, path, text_cols), error = function(e) NULL)
  if (is.null(df)) return(fail("could not be read as a CSV file"))

  # THE FORMAT IS DEMONSTRATED, NOT GUESSED. Every parser is run and the one
  # that SUCCEEDS is the answer.
  #
  # THIS REPLACES AN OPERATOR-SET RADIO, and it is a stronger rule than the one
  # it replaces rather than a relaxation of it. The old guidance was that
  # detection may only ever warn, never switch, because guessing at a format is
  # how a file gets parsed as something it is not. That objection is to
  # SNIFFING - deciding from the shape of the column names and then parsing on
  # the strength of that guess. Nothing here guesses: each parser is a total
  # function that returns NULL unless the file genuinely satisfies it, so a
  # file that is not ImageJ output CANNOT come back from the ImageJ parser.
  #
  # The three are disjoint by construction, which is why exactly one can win:
  #
  #   ImageJ               parse_imagej_columns needs Condition, Image,
  #                        Selection, Channel and Measurement, every row of
  #                        them readable, and no Label; parse_imagej_source,
  #                        for a file written before those columns, needs a
  #                        column literally named Label, with columns to its
  #                        right, every row of which matches the FluoroMAP
  #                        Label regex, and not all five. Neither other format
  #                        has a Label, Selection, Channel or Measurement
  #                        column.
  #   parse_cp_source      needs Metadata_ImageID. Neither other format has
  #                        Metadata_ anything.
  #   parse_source_data    needs SOURCE_DATA_COL, which only this app's own
  #                        Source data file carries.
  #
  # A wrong answer therefore requires a file carrying two of those markers,
  # which no tool in this pipeline produces. That case is still handled below
  # rather than left to chance.
  ij <- parse_imagej_columns(df) %||% parse_imagej_source(df)
  cp <- parse_cp_source(df)
  # Only a file carrying the marker is read a second time, with its identifiers
  # as text; see read_source_data_csv().
  is_sd <- SOURCE_DATA_COL %in% names(df)
  sd_df <- if (is_sd) {
    tryCatch(read_source_data_csv(path, names(df)), error = function(e) NULL)
  }
  sd <- if (!is.null(sd_df)) parse_source_data(sd_df)

  if (is.null(ij) && is.null(cp) && is.null(sd)) {
    # Say what was actually missing. "Could not parse file" sends someone to
    # look at the wrong thing; naming the absent column sends them to the macro
    # or the CellProfiler pipeline that should have written it.
    why <- if (is_sd) {
      source_data_fault(sd_df %||% df) %||% "could not be read as a CSV file"
    } else if (looks_like_cellprofiler(names(df))) {
      paste0("looks like CellProfiler output, but no numeric measurement ",
             "columns were found")
    } else if (OUTLIER_TEST_COL %in% names(df)) {
      "is a Replicate Data file. Load it into Multi-replicate analysis"
    } else if (any(IMAGEJ_ID_MARKERS %in% names(df))) {
      imagej_columns_fault(df)
    } else if ("Label" %in% names(df)) {
      # HOW MANY ROWS, so one stray row reads as one stray row and not as the
      # wrong file. No count when every Label parsed: the refusal was then
      # about the columns, and "0 rows" would send them looking at the Labels.
      n_bad <- count_bad_labels(df)
      obj   <- parse_object_col(df[[OBJECT_COL]])
      where <- if (!is.na(n_bad) && n_bad > 0) {
        paste0(" on ", n_bad, " of ", nrow(df),
               if (nrow(df) == 1) " row" else " rows")
      } else ""
      # Every Label read, so it was the object: two kinds in one file.
      if (identical(n_bad, 0L) && !is.null(obj$fault)) {
        paste0(obj$fault, " - a measurement program writes one kind of ",
               "selection per file")
      } else {
        paste0("has a Label column the analysis cannot read", where,
               " - it must be ",
               "Channel<n> Measurement<n> <Condition> Cell|Selection <n> <Image>")
      }
    } else {
      paste0("is not a results file this app reads. FluoroMAP results need ",
             "Condition, Image, Selection, Channel and Measurement columns, and ",
             "CellProfiler results need Metadata_ImageID")
    }
    return(fail(why))
  }

  # Two parsers succeeding is not possible with anything this pipeline writes,
  # but it is resolved deterministically rather than by whichever was tried
  # first: ImageJ is the native path and carries the ROI type and the object,
  # which the CellProfiler path cannot supply; Source data is a copy of what one
  # of those two read, so it comes last.
  parsed <- ij %||% cp %||% sd
  source <- if (!is.null(ij)) "imagej" else if (!is.null(cp)) "cellprofiler" else "source_data"

  if (length(parsed$base_measures) == 0) {
    return(fail("no measurement columns", source))
  }

  long <- parsed$long
  # A CELL IS A SELECTION. A Label from an older set, read from Individual
  # Cells/, reads "Cell <n>", and so does a Source data file written from one.
  # The macros now write that number in the Selection column, read as
  # "Selection", so a Cell left standing would keep a file written before the
  # change from merging with one written after, of the same selections.
  if ("ROIType" %in% names(long)) long$ROIType[long$ROIType %in% "Cell"] <- "Selection"
  key  <- intersect(CELL_KEY_FULL, names(long))

  # ONE ROW PER SELECTION, CHANNEL AND REGION. Rows pasted in twice would count
  # as more selections, an n too large and an SEM too small, with nothing said.
  twice <- sum(duplicated(long[, c("Channel", "Measurement", key), drop = FALSE]))
  if (twice > 0) {
    return(fail(if (source == "cellprofiler" && !"Metadata_CellID" %in% names(df)) {
      "has no Metadata_CellID column, so the selections of an image cannot be told apart"
    } else {
      paste0("has more than one row for the same selection (", twice,
             if (twice == 1) " extra row" else " extra rows", ")")
    }, source))
  }

  # ONLY NUMBERS ARE MEASUREMENTS. A column of text (a note added in a
  # spreadsheet, or numbers written with decimal commas) would be offered, give
  # a mean of NA with a full n, and stop the plot. It is left out and named. A
  # comma is not read as a decimal mark, since "12,345" may be either.
  meas   <- parsed$base_measures
  blank  <- function(x) is.na(x) | !nzchar(trimws(as.character(x)))
  text   <- meas[!vapply(meas, function(m) {
    is.numeric(long[[m]]) || all(blank(long[[m]]))
  }, logical(1))]
  for (m in setdiff(meas, text)) if (!is.numeric(long[[m]])) long[[m]] <- NA_real_
  meas <- setdiff(meas, text)
  if (length(meas) == 0) {
    return(fail("has no measurement columns that hold only numbers", source))
  }
  long <- long[, setdiff(names(long), text), drop = FALSE]
  list(
    ok            = TRUE,
    long          = long,
    left_out      = text,
    base_measures = meas,
    source        = source,
    name          = fname,
    object        = parsed$object %||% NA_character_,
    selection_set = parsed$selection_set %||% NA_character_,
    conditions    = unique(long$Condition),
    channels      = numeric_sort(unique(long$Channel)),
    sub_regions   = numeric_sort(unique(long$Measurement)),
    n_cells       = nrow(unique(long[, key, drop = FALSE]))
  )
}

# LONG -> ONE ROW PER CELL, with this file's own Channel and Measurement folded
# into its column names.
#
# WITHOUT PIVOTING Measurement, a file carrying sub-regions puts several rows on
# the same Image + CellNumber. pivot_wider does not error on that - it produces
# LIST-COLUMNS, silently, and every summary downstream would be computed over a
# mixture of regions.
pivot_source <- function(long, base_measures) {
  mc <- length(unique(long$Channel)) > 1
  mm <- length(unique(long$Measurement)) > 1
  id <- intersect(CELL_KEY_FULL, names(long))

  if (!mc && !mm) {
    return(long |> select(all_of(id), all_of(base_measures)))
  }

  facets <- c(if (mc) "Channel", if (mm) "Measurement")
  # MUST match measurement_colname() above, in the same order.
  glue <- paste0(if (mc) "Channel{Channel} ",
                 if (mm) "Measurement{Measurement} ",
                 "{.value}")

  long |>
    select(all_of(id), all_of(facets), all_of(base_measures)) |>
    pivot_wider(
      names_from  = all_of(facets),
      values_from = all_of(base_measures),
      names_glue  = glue
    )
}

# Qualify a column with its source's label ONLY when two sources would
# otherwise write the same column name.
#
# Intensity writes Selection_Area_um2 and Mean_Intensity; CellMorphology writes
# Selection_Area_um2, Selection_Perimeter_um, Selection_Form_Factor. A naive join yields
# Selection_Area_um2.x / Selection_Area_um2.y or drops one. This makes them
# Intensity_Selection_Area_um2 and CellMorphology_Selection_Area_um2, and leaves
# everything unique alone -
# extending the existing "qualify the name ONLY when it actually varies" rule
# rather than replacing it, so ONE uploaded file is never renamed and its
# exported columns and saved settings keep working.
#
# THE CLASH IS TESTED ON THE FINAL NAME, NOT THE BASE NAME. Intensity's channel
# 1 "Selection_Area_um2" and Dispersion's channel 2 "Selection_Area_um2" have already
# become "Channel1 Selection_Area_um2" and "Channel2 Selection_Area_um2" by this point
# and do not clash, so neither is qualified.
namespace_sources <- function(wides, labels) {
  cols <- lapply(wides, function(w) setdiff(names(w), CELL_KEY_FULL))
  all_cols <- unlist(cols, use.names = FALSE)
  clash <- unique(all_cols[duplicated(all_cols)])
  if (length(clash) == 0) return(wides)

  for (i in seq_along(wides)) {
    hit <- intersect(names(wides[[i]]), clash)
    if (length(hit) > 0) {
      names(wides[[i]])[match(hit, names(wides[[i]]))] <-
        paste0(labels[i], "_", hit)
    }
  }
  wides
}

# The upload set a settings file describes, normalised to one record per row.
#
# READS BOTH SHAPES. A file written before the multi-file merge carries a
# single `csv_source` string and no `sources` array; it restores as a one-row
# set, which is exactly what it was. A file written by this build carries
# `sources` AND a `csv_source` holding the first row's parser, so it also
# restores in an older build rather than silently losing the setting. Neither
# side has to know about the other.
saved_sources <- function(ps) {
  if (is.null(ps)) return(list())
  src <- ps$sources
  if (!is.null(src) && length(src) > 0) {
    return(lapply(src, function(s) list(
      label      = as.character(s$label %||% ""),
      file       = as.character(s$file %||% ""),
      csv_source = as.character(s$csv_source %||% "imagej"),
      n_cells    = suppressWarnings(as.integer(s$n_cells %||% NA))
    )))
  }
  if (!is.null(ps$csv_source)) {
    return(list(list(label = "", file = "",
                     csv_source = as.character(ps$csv_source),
                     n_cells = NA_integer_)))
  }
  list()
}

# The columns every source can key on. ROIType survives only when EVERY source
# has one, which in practice means an all-ImageJ set.
join_key_for <- function(wides) {
  Reduce(intersect, lapply(wides, function(w) intersect(CELL_KEY_FULL, names(w))))
}

# INNER JOIN ON THE INTERSECTION. Identical cell sets are NOT required, and
# requiring them would reject most real uploads: routines skip cells
# independently and by design - a cell with no usable mito signal fails in
# MitoMorphology and succeeds in Intensity - so the sets differ on nearly
# every run. The overlap is reported in the status line instead.
join_sources <- function(wides) {
  key <- join_key_for(wides)
  if (length(key) == 0) return(NULL)
  Reduce(function(a, b) inner_join(a, b, by = key), wides)
}


# --- One upload row ----------------------------------------------------------
#
# THE ROW'S IDENTITY IS A STABLE KEY, NOT ITS POSITION, and that is what makes
# removing a file from the middle safe.
#
# Widget ids built from the slot NUMBER would mean removing file 2 of 3 and
# renumbering 3 down to 2 points input$csv_file_2 - which Shiny still holds the
# DELETED file in, because nothing clears an input's server-side value - at the
# surviving file. Its file-watch observer would then write the removed file's
# data back into the slot on the next invalidation, with no error and a status
# line that looks entirely normal. Ported from the Multi-replicate analysis app, which
# hit exactly that.
#
# A key is minted once, never reused, and never moves. The visible "File n" is
# rendered server-side from the key's CURRENT position, so a removal renumbers
# every row without touching a single widget id.
FIRST_SLOT_KEY <- "s1"

#' @param pos the row's position at the moment it is built, used ONLY to seed
#'   the label so the row is not briefly blank. The live value still comes from
#'   the renderUI, which is what renumbers on a removal.
src_slot_row <- function(key, pos = 1L) {
  div(
    id    = paste0("src_slot_", key),
    class = "src-upload-row",
    style = "display: flex; align-items: flex-start; gap: 10px; margin-bottom: 4px;",
    # SEEDED, SO THE ROW ARRIVES WHOLE.
    #
    # These two cells are uiOutputs, so their text is written by R on the FIRST
    # FLUSH - a beat after the static page paints. The row therefore appeared
    # with a blank space where "File 1" and the name belong, and filled in
    # afterwards, which reads as the page loading in two stages.
    #
    # uiOutput passes its ... straight to the container tag, so anything given
    # here is real HTML in the initial page and is replaced the moment the
    # render arrives. The renderUI is unchanged and still the authority: it is
    # what renumbers every row when one is removed from the middle, which is
    # why the label cannot simply be static.
    div(style = "font-weight: bold; min-width: 58px; padding-top: 7px;",
        seeded_ui_output(paste0("src_label_", key),
                         tags$span(paste0("File ", pos)))),
    div(style = "width: 260px; flex-shrink: 0;",
        fileInput(paste0("csv_file_", key), NULL,
                  accept = c(".csv", "text/csv", "text/plain"))),
    # THERE IS NO CSV-SOURCE CONTROL. The format is established by parsing,
    # not by asking - read_source() runs both parsers and the one that succeeds
    # is the answer, and the two cannot both succeed on anything this pipeline
    # writes. The row REPORTS what it read instead, in its status line, which
    # is the same information without a question the operator had to answer
    # correctly before the file would load.
    #
    # The label that qualifies this file's columns when they collide with
    # another file's. Defaults from the filename; the operator can shorten it.
    #
    # THE LABEL IS SHOWN, AND THE FIELD IS WHAT HIDES. The other
    # way round, an always-visible empty box reading "from filename", while the
    # name it would set was discoverable only by reading the join banner. So
    # the column would cost 150px on every row and display nothing. Now the derived
    # name is the visible thing and clicking it opens the editor - which is
    # both smaller and strictly more informative, since these names are exactly
    # what the banner and the qualified column names use.
    #
    # The input stays in the DOM either way, merely hidden, because Shiny has
    # to keep it bound to read it back. Hiding an INPUT is safe; the
    # suspend-when-hidden trap in the rulebook is about outputs.
    #
    # updateOn = "blur", NOT THE DEFAULT PER-KEYSTROKE BINDING. This name feeds
    # the column names, so every keystroke would otherwise re-run the join, the
    # preview table and everything downstream of them - and a ggplot redraw
    # under webR has been measured at over two minutes. Committing on blur or
    # Enter costs one recompute per edit and needs no timer, which matters:
    # polling and debouncing mechanisms time out in the browser.
    div(class = "src-name-cell", style = "width: 150px; flex-shrink: 0;",
        div(class = "src-name-show", `data-slot` = key,
            # Seeded with the same empty state the renderUI produces for a row
            # with no name yet, which is what every row starts as. Same reason
            # as the label above: without it the cell is blank until R answers.
            seeded_ui_output(paste0("src_name_text_", key),
                             tags$span(class = "src-name-label src-name-empty",
                                       "unnamed"),
                             tags$span(class = "src-name-pencil", HTML("&#9998;")))),
        div(class = "src-name-edit",
            textInput(paste0("src_name_", key), NULL,
                      placeholder = "name this file", updateOn = "blur"))),
    # A PLAIN BUTTON WITH A data ATTRIBUTE, NOT AN actionButton. One delegated
    # JS handler serves every row, so there is no per-slot observer to create,
    # destroy or leak - and the rows are created by insertUI, so a handler
    # bound directly at page load would have caught only the first one.
    #
    # Outlined, not solid. Filled red is the loudest color on the page, and it
    # was permanently on for a destructive action nobody is about to take; the
    # fill returns on hover, when they are.
    div(style = "width: 34px; flex-shrink: 0; padding-top: 3px;",
        conditionalPanel(
          condition = "output.can_remove_src",
          tags$button(type  = "button",
                      class = "btn btn-outline-danger btn-sm src-remove",
                      `data-slot` = key,
                      title = "Remove this file",
                      HTML("&minus;"))
        )),
    # `min-width: 0` is load-bearing: a flex item defaults to min-width:auto,
    # which refuses to shrink below its longest unbreakable run and would push
    # the row wider than the page rather than wrapping the status text.
    div(style = "flex: 1 1 auto; min-width: 0; padding-top: 8px;",
        uiOutput(paste0("src_status_", key)))
  )
}


# =============================================================================
# UI
# =============================================================================
# Shorthand for the default values the static plot controls initialise from.
# The plot panel is built here rather than in a renderUI - see the
# conditionalPanel comment on it - so PLOT_DEFAULTS has to be reachable at
# UI-construction time.
#
# FILE SCOPE, SO THE SERVER SEES IT TOO. The settings writer and the restore
# observer read `pd` from here; summary_plot_obj and reset_plot_defaults declare
# their own local copy, which shadows this one with the identical value.
pd <- PLOT_DEFAULTS

# Shared styling for the plot settings column (see the PLOT SECTION in the UI).
#
# The Color and display section is a stack of cards (.viz-card in the
# stylesheet): the whole figure, then one per layer, the layer's checkbox in the
# card's header and its fields in the body. Before the column existed each layer
# was one row of a wide box, led by a fixed-width label; the column is too
# narrow for a label and five fields side by side, so the label went above.
#
# A FIXED HEIGHT FOR THE FIELDS LINE, WHETHER OR NOT THE FIELDS ARE SHOWING.
#
# A layer's fields appear when its checkbox is ticked. Without a reserved height
# that grows the block and pushes every layer below it down the column - so the
# tick you were aiming at moves because of the one you just clicked. Reserving
# the height costs a little vertical space and removes the movement entirely.
#
# The tallest thing a fields line actually contains, MEASURED IN THE BROWSER
# rather than derived, is a compact input's label-above-control stack,
# 54.7px for a select and a numeric input alike since the selects came off the
# text baseline (see .viz-compact .selectize-input in the stylesheet). The
# .viz-compact rules take the control from 38px to 30px and shrink the label,
# which is where the height saving comes from.
#
# THE RESERVATION ONLY WORKS WHILE IT IS >= THE TALLEST CONTENT. It was 56px in
# the old Visualization box and stopped reserving anything when the palette
# dropdowns arrived, because a select then stood 6px taller than a numeric
# input on its phantom baseline space; it went to 60, and the rows measured 63.
#
# RE-MEASURE THIS, DO NOT RE-DERIVE IT, if a control is ever added to a layer.
# Two rounds went into arithmetic that described a DOM rather than a rule; the
# check that settles it is toggling a layer off and confirming the layers below
# shift by zero.
#
# 67px SINCE THE LAYERS BECAME CARDS, and the fields line did not grow. The
# body is now a card body with 6px of padding top and bottom, and Bootstrap sets
# box-sizing: border-box on everything, so min-height counts the padding: 56
# reserved 44px of content against a 54.7px line, and unticking a layer moved
# the cards below it up 11px. 54.7 + 12 = 66.7.
#
# The body centres what it holds, so a layer that is off shows its Not drawn
# note in the middle of the space its fields keep.
VIZ_LAYER_BODY <- "min-height: 67px; display: flex; align-items: center;"
VIZ_LABEL <- "font-size: 0.9em; color: #333; font-weight: 500;"
# NOWRAP IS LOAD-BEARING, NOT A PREFERENCE. A fields line that wraps grows past
# its reserved height, which is exactly what the fixed height exists to prevent:
# the palettes stop forming a column and the ticks no longer sit level with the
# inputs. If a line genuinely does not fit, widen the column rather than letting
# it wrap - the height guarantee is worth more than the horizontal space.
VIZ_FIELDS <- paste0("display: flex; align-items: flex-end; gap: 14px; ",
                     "flex-wrap: nowrap;")
# The encoding ticks lead every fields line, so they get a FIXED width and form
# a column down the section. Without it each layer would start its palette at a
# different x, which is what made them read as scattered when they trailed the
# numeric inputs instead.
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
# A caption leading a row whose inputs are named for a part of something
# (Min, Max; From, To), saying what they are parts of.
PANEL_ROW_LABEL <- paste0("flex: 0 0 62px; padding-bottom: 7px; font-size: 0.85em; ",
                          "color: #555; white-space: nowrap;")
# THE Y AXIS SECTION'S LEAD COLUMN. Each of its rows starts with what it
# switches or names - a Show tick, or the Limits and Truncate captions - at
# one width, so the fields after it line up down the section. The ticks come
# first, before the options they govern. 145px holds the
# longest, "Show units in title".
Y_LEAD_TICK  <- paste0("padding-bottom: 6px; flex: 0 0 145px; ",
                       "white-space: nowrap;")
Y_LEAD_LABEL <- paste0("flex: 0 0 145px; padding-bottom: 7px; font-size: 0.85em; ",
                       "color: #555; white-space: nowrap;")
PANEL_NOTE <- "font-size: 0.8em; color: #888;"
# The per-layer palette dropdown's slot. Fixed width so the three layers'
# palettes read as one column.
#
# THE DROPDOWN IS NOT HIDDEN BEHIND ITS LAYER'S COLOR TICK, AND THAT IS A BUG
# FIX RATHER THAN A PREFERENCE. Wrapped in a conditionalPanel it initialises
# inside a display:none container, and selectize sizes itself at that moment:
# revealed later it measured 96px against the 55px of the one that had been
# visible all along, which pushed two of the three rows to 99px while the third
# stayed at 58 - the exact row-rhythm break the fixed height exists to prevent.
#
# The cost is a control that does nothing while its layer is neutral. That is
# the lesser fault here, and it lets the operator pick a palette before ticking
# the box rather than after.
#
# NO BOTTOM PADDING. It carried 3px, which with the select standing on its
# baseline space put the palette box 9px above the numeric boxes beside it;
# with the select off the baseline the 3px alone left it 3px high.
VIZ_PAL_SLOT <- "flex: 0 0 125px;"

# Choices shared by the three per-layer palette dropdowns. "match" follows the
# figure-wide Group palette, so a layer left alone renders exactly as it did
# before these controls existed.
# --- Plot size preset -------------------------------------------------------
#
# The dropdown in the strip NAMES THE PRESET THE FIELDS MATCH; it is not a
# setting. A preset is a figure size and six text sizes (FIGURE_PRESETS, in the
# shared block), and the fields that hold them are what the figure, the
# settings file and a restore read.
#
# THE PRESET DROPDOWN CANNOT GO STALE.
# A plain dropdown would keep naming a preset
# after the operator had edited a field it set. This one
# cannot go stale, because its value is computed from
# the fields every time one changes, and reads Custom the moment they stop
# matching a preset.
#
# PRESET_FIELD_KEYS, PRESET_CHOICES and matching_preset() are in the shared
# block, which both apps' dropdowns read. The defaults stay here because
# PLOT_DEFAULTS is each app's own.
PRESET_DEFAULT_FIELDS <- list(width = PLOT_DEFAULTS$export_width,
                              height = PLOT_DEFAULTS$export_height,
                              title = PLOT_DEFAULTS$title_size,
                              y_title = PLOT_DEFAULTS$y_title_size,
                              y_axis = PLOT_DEFAULTS$y_axis_size,
                              x = PLOT_DEFAULTS$x_size,
                              group = PLOT_DEFAULTS$group_size,
                              n = PLOT_DEFAULTS$n_size)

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
                  tags$h2("FluoroMAP: Measurement processing", style = "margin: 0;"),
                  tags$img(
                    src = paste0("data:image/png;base64,", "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"),
                    height = "77px",
                    alt = "FluoroMAP Logo",
                    style = "padding-top: 4px;"
                  )
                ),
                # --- Info ---
                #
                # The About this app card, built by app_intro() in the shared
                # block, which both apps call with their own lines and links.
                app_intro(
                  lines = c(
                    "Upload the CSV results files that FluoroMAP's measurement programs save, or CellProfiler's",
                    "Upload several results files from the same selections to merge them: matching selections are joined into one row, and each new measurement becomes another column",
                    "Rename, group, reorder or leave out conditions, and add an outlier test or math if you want them. Then press Run Analysis to make the summary and the plot",
                    "Each download includes a Settings file. Upload it to restore the analysis",
                    "It also includes a Source data file, which you can upload in place of the original results files",
                    "Analyze one replicate at a time here, then take the downloads to Multi-replicate analysis for statistical tests and publication-ready plots"
                  ),
                  links = c(
                    "FluoroMAP: Multi-replicate analysis" = "/multi-replicate/",
                    "FluoroMAP Hub" = "https://jirvin-phd.github.io/FluoroMAP-Hub/"
                  )
                ),
                # Every select opens away from the bottom bar when it would
                # otherwise open under it; see dropdown_side() in the shared
                # block.
                dropdown_side(),
                # A red bar when Fiji, which serves this app, has been closed;
                # see fiji_watch() in the shared block.
                fiji_watch(),
                hr(),
                # --- Data section ------------------------------------------
                #
                # THE PREVIEW IS BELOW THE UPLOAD ROWS, NOT BESIDE THEM, AND
                # THAT IS A LEGIBILITY FIX RATHER THAN A PREFERENCE.
                #
                # The preview used to sit in a second column, which forced the
                # upload column to a fixed 580px. A row now spends 58px on its
                # label, 260px on the file field, 190px on the source toggle,
                # 150px on the name and 34px on the remove button - so the
                # status line was left with nothing, and the status line is the
                # longest text on the page, because it names every file's cell
                # count and the size of the overlap between them.
                #
                # Stacked, the status has the full page width and the preview
                # below it does not compete for the same horizontal
                # space. The Multi-replicate analysis app stacks its status the same way for the
                # same reason; see the comment above its rep_container.
                h4("Data upload", style = "margin-bottom: 12px;"),

                # THE TITLE AND THE DATE ARE NOT ABOVE THE UPLOAD ROWS.
                #
                # They do not sit above the upload rows as a block of experiment
                # metadata, which is what they are, but neither is answered at
                # upload time and having them first made them read as something
                # to fill in before anything would work.
                #
                # The title is now "Plot title" in the plot section, where it
                # is what an operator is actually looking at when they name a
                # figure - the Multi-replicate analysis app has always had it there.
                # The date is in the bottom bar beside the measurement picker,
                # because it gates the download and belongs next to it.
                #
                # NEITHER INPUT ID CHANGED, so every settings file still
                # restores and the export filename still comes from the title.

                # --- Upload row chrome -------------------------------------
                #
                # THE PROGRESS BAR IS SUPPRESSED, and its absence is the single
                # biggest reduction in weight here. Shiny's fileInput leaves a
                # filled "Upload complete" bar under the control permanently,
                # so every row carried a second line of solid dark pixels
                # reporting something the row's own status line already says.
                # The Multi-replicate analysis app suppresses exactly this on its
                # upload rows; this is the same rule.
                #
                # THERE IS NO CAPTION ROW. The columns name
                # themselves: the file field reads "Browse... / No file
                # selected", and the name is the name.
                tags$style(HTML("
    .src-upload-row .progress { display: none; }
    .src-upload-row .form-group,
    .src-upload-row .mb-3 { margin-bottom: 0; }
    .src-upload-row .input-group { font-size: 0.9em; }
    /* Click-to-edit name: the text is what shows, the field is what hides. */
    .src-name-cell .src-name-edit { display: none; }
    .src-name-cell.editing .src-name-show { display: none; }
    .src-name-cell.editing .src-name-edit { display: block; }
    .src-name-show {
      cursor: text;
      padding: 6px 8px 6px 0;
      font-size: 0.9em;
      border-bottom: 1px dashed transparent;
      white-space: nowrap;
      overflow: hidden;
      text-overflow: ellipsis;
    }
    .src-name-show:hover { border-bottom-color: #adb5bd; }
    .src-name-empty { color: #adb5bd; font-style: italic; }
    /* OPACITY, NOT display OR visibility. The pencil only appears on hover,
       but it must still occupy its space when hidden - collapsing it would
       shift the name sideways every time the pointer crossed the row, which
       is a worse tell than the icon itself. */
    .src-name-pencil {
      color: #6c757d;
      font-size: 0.85em;
      margin-left: 5px;
      vertical-align: 1px;
      opacity: 0;
      transition: opacity 0.12s ease-in-out;
    }
    .src-name-show:hover .src-name-pencil { opacity: 1; }
    .src-upload-row .src-name-edit input { font-size: 0.9em; padding: 5px 8px; }
  ")),

                # Upload slot container. The first row is rendered statically so
                # the page is not briefly empty at load; every row after it
                # arrives via insertUI. All rows - the first included - are built
                # by the same function and carry the same kind of stable key, so
                # the first row is not a special case the server has to protect.
                div(id = "src_container", src_slot_row(FIRST_SLOT_KEY)),

                # The caption beside (+) explains the merge, and it is shown
                # ONLY while there is one row. It teaches the idea once; after
                # a second row exists the operator has plainly understood it,
                # and the join status line below carries the concept from then
                # on - "2 files, 412 cells in common" IS the explanation.
                #
                # LOAD FROM FOLDER sits beside (+), and only in a window the
                # FluoroMAP menu opened (load_src_ui): it fills the rows with
                # the experiment's own results files (THE EXPERIMENT FOLDER
                # script), one row each, and each comes out with its row's own
                # (-) like any upload.
                div(style = "display: flex; align-items: center; gap: 12px; margin-top: 6px;",
                    actionButton("add_src", "+", class = "btn-success btn-sm"),
                    uiOutput("load_src_ui", inline = TRUE),
                    uiOutput("add_src_hint", inline = TRUE)
                ),

                # Overlap reporting for the joined set: how many cells each file
                # holds and how many they have in common. Rendered server-side.
                div(style = "margin-top: 8px;", uiOutput("join_status")),

                # Data preview. The MEASUREMENT SUMMARY used to sit directly
                # under it and is now its own section between Math and Plot -
                # it reports the result of the math, so it belongs after the
                # controls that produce it rather than beside the raw upload.
                # Ruled off from the upload rows above it, the same way every
                # other section is. The preview reports what came OUT of the
                # merge; the rows above set up what goes into it.
                conditionalPanel(condition = "output.csv_uploaded", hr()),
                div(style = "max-width: 1300px;",
                    uiOutput("data_right_panel_ui")
                ),
                conditionalPanel(condition = "output.csv_uploaded", hr()),

                # --- JS: per-row remove button ---
                #
                # DELEGATED, because the rows do not all exist at page load. A
                # handler bound directly to the buttons at startup would catch
                # only the first row; every row added by insertUI afterwards
                # would have a dead button, and a dead button looks exactly like
                # a working one.
                tags$script(HTML("
    $(document).on('click', '#src_container .src-remove', function () {
      Shiny.setInputValue('rm_src_click',
                          $(this).attr('data-slot'),
                          {priority: 'event'});
    });

    // --- Click-to-edit file name ---
    //
    // Purely a view swap: the textInput is always in the DOM and always bound,
    // so R reads it exactly as before and nothing here touches its value. The
    // field commits on blur, which is also what closes the editor - one
    // gesture, one recompute.
    //
    // DELEGATED, like the remove button, because rows arrive via insertUI.
    $(document).on('click', '#src_container .src-name-show', function () {
      var cell = $(this).closest('.src-name-cell');
      cell.addClass('editing');
      var el = cell.find('input[type=text]')[0];
      if (!el) return;
      // Seed the field from the name on display, so opening the editor on a
      // filename-derived name lets you amend it rather than retype it.
      if (!el.value) {
        // The LABEL span only - never the whole cell, which also holds the
        // pencil glyph and would seed the field with it.
        var lbl = $(this).find('.src-name-label');
        el.value = lbl.hasClass('src-name-empty') ? '' : lbl.text().trim();
      }
      // Remember what it held on opening, so Escape can put it back.
      el.setAttribute('data-opened-with', el.value);

      // TWO CLOSERS, AND BOTH ARE LOAD-BEARING. Do not simplify to one.
      //
      // This one - a NATIVE, DIRECT, one-shot blur listener - is the primary,
      // and it is what closes the editor when the operator clicks away. blur
      // does not bubble, so it must be bound on the element itself; being
      // native it also sidesteps jQuery 3.7.1, which routes focusin/focusout
      // through a leverageNative shim keyed to the browser's real focus
      // events. Measured: of five listeners on one element, a dispatched
      // FocusEvent reached the native one and NO jQuery one - delegated or
      // direct, right down to a handler bound on document.
      //
      // IT CANNOT BE TESTED IN A HEADLESS PANE, which is why the delegated
      // focusout below stays. A document whose window does not hold system
      // focus dispatches no focus or blur events at all: activeElement still
      // updates, so the page looks focused, but el.blur() fires nothing.
      // Measured directly - document.hasFocus() false, activeElement correct,
      // native blur listener never called. So the click-away path is reasoned,
      // not measured, while the Enter/Escape path below is measured.
      el.addEventListener('blur', function () { cell.removeClass('editing'); },
                          {once: true});

      el.focus();
      el.select();
    });

    // The second closer. jQuery's .blur() below is a .trigger(), which walks
    // the ancestor chain itself and so reaches a DELEGATED handler without
    // needing the browser to dispatch anything - which is exactly why the
    // Enter/Escape path can be verified when the click-away path cannot.
    // Harmless when the native listener has already fired: removing a class
    // twice costs nothing.
    $(document).on('focusout', '#src_container .src-name-edit input', function () {
      $(this).closest('.src-name-cell').removeClass('editing');
    });

    // Enter commits, Escape cancels. Blur is what Shiny commits on, so Escape
    // has to put the old value back BEFORE giving up focus - otherwise a
    // cancel would commit whatever had been typed.
    $(document).on('keydown', '#src_container .src-name-edit input', function (e) {
      if (e.key === 'Escape') $(this).val($(this).attr('data-opened-with') || '');
      if (e.key === 'Enter' || e.key === 'Escape') $(this).blur();
    });
  ")),

                # --- JS: Group radio bridge ---
                # Condition-to-group radios are raw HTML (not shiny::radioButtons),
                # so this script collects their state into input$cond_groups via
                # Shiny.setInputValue. Also fires after Condition_Inputs re-renders.
                tags$script(HTML("
    function collectGroups() {
      var groups = {};
      $('input[type=radio][name^=cond_group_]:checked').each(function() {
        var cond = $(this).attr('name').replace('cond_group_', '');
        groups[cond] = $(this).val();
      });
      Shiny.setInputValue('cond_groups', groups);
    }
    $(document).on('change', 'input[type=radio][name^=cond_group_]', collectGroups);
    $(document).on('shiny:value', function(e) {
      if (e.name === 'Condition_Inputs') setTimeout(collectGroups, 100);
    });
  ")),

                # --- JS: Math operation preposition labels (By/To) ---
                tags$script(HTML("
    $(document).on('change', 'select[id^=op_type_]', function() {
      var i = this.id.replace('op_type_', '');
      var preps = {Divide: 'By', Multiply: 'By', Subtract: 'By', Add: 'To'};
      $('#op_prep_' + i).text(preps[$(this).val()] || '...');
    });
  ")),

                # --- JS: Legend position picks ---
                # Sends input$legend_pos_pick when the OPERATOR changes the
                # legend position box, and never for a push from R. Shiny fires
                # shiny:updateinput on the element just before it applies a
                # push, and the push's change event follows in the same task, so
                # a change with no updateinput before it is the operator's.
                # `full` says the pick was made from the four-choice list rather
                # than the ridgeline's Right and Left. See the legend_pos
                # observers in the server for why input$legend_pos cannot say.
                tags$script(HTML("
    var legendPushing = false;
    $(document).on('shiny:updateinput', '#legend_pos', function () {
      legendPushing = true;
      setTimeout(function () { legendPushing = false; }, 0);
    });
    $(document).on('change', '#legend_pos', function () {
      if (legendPushing) return;
      var opts = this.selectize ? this.selectize.options : {};
      Shiny.setInputValue('legend_pos_pick',
        {value: $(this).val(), full: 'top' in opts}, {priority: 'event'});
    });
  ")),

                # --- JS: Outlier toggle button appearance ---
                tags$script(HTML("
    Shiny.addCustomMessageHandler('update_outlier_btn', function(msg) {
      var btn = $('#outlier_toggle');
      if (msg.expanded) {
        btn.text('\\u2212').removeClass('btn-success').addClass('btn-danger');
      } else {
        btn.text('+').removeClass('btn-danger').addClass('btn-success');
      }
    });

    // Run Analysis says when the display no longer matches the settings. A
    // class toggle, never a re-render: the button and its two spans are static,
    // and the bottom bar's stylesheet decides what each state shows.
    Shiny.addCustomMessageHandler('update_run_btn', function(msg) {
      var stale = Array.isArray(msg.stale) ? msg.stale[0] : msg.stale;
      $('#run_analysis').toggleClass('run-stale', stale === true);
    });
  ")),

                # ===============================================================
                # DIAGNOSTICS PANEL
                # ===============================================================
                # Painted by JavaScript on its own timer, NOT by R. An
                # R-rendered panel freezes exactly when the interesting thing
                # happens and cannot report the condition it exists to measure.
                #
                # It answers three questions that are otherwise invisible:
                #
                #   Is R answering?   heartbeat + "R silent for". webR runs R on
                #                     a single thread, and Shiny's upload is a
                #                     handshake - the browser asks R for a slot
                #                     and only POSTs once R replies. A busy R
                #                     leaves the progress bar at exactly zero,
                #                     which reads as a failed transfer when in
                #                     fact nothing was ever sent.
                #   Did the POST start?  every upload XHR, with its status.
                #                     No entry at all means the handshake never
                #                     completed.
                #   Did JS break?     window.onerror + unhandledrejection. A
                #                     throw during page init can leave Shiny's
                #                     input bindings half-attached: the filename
                #                     appears (the browser fills that in) while
                #                     no upload is ever requested. Nothing
                #                     reaches R, so nothing can be logged there.
                #
                # Kept in the shipped app rather than a debug copy: a test copy that
                # merely RESEMBLES the app can only report on the copy.
                # ===============================================================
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
                # Collapsed by default: it is an instrument, not part of the
                # analysis. Kept in the shipped app rather than a debug copy
                # because the fault it was built for - R dying inside the
                # WebAssembly worker - is invisible from R and reappears only
                # on someone else's machine.
                tags$div(id = "diagpanel",
                         tags$button("diagnostics", onclick = "diagToggle(); return false;",
                                     class = "btn btn-light btn-sm"),
                         tags$pre(id = "diagbody", style = "display: none;",
                                  "starting...")),

                # --- Static CSS for condition panel layout ---
                tags$style(HTML("
      .radio-column-container {
        display: flex;
        gap: 20px;
        margin-bottom: 15px;
      }
      .radio-column {
        display: flex;
        flex-direction: column;
        align-items: center;
        min-width: 120px;
        flex: 0 0 120px;
      }
      .radio-column-header {
        font-weight: bold;
        margin-bottom: 10px;
        text-align: center;
        width: 100%;
      }
      .radio-column input[type='radio'] {
        margin: 35px 0 8px 0;
        cursor: pointer;
      }
      .condition-row {
        display: flex;
        align-items: center;
        margin-bottom: 10px;
      }
      .condition-row .checkbox {
        margin-top: 0;
        margin-bottom: 0;
      }
      .condition-row .form-group {
        margin-bottom: 0;
      }
      .condition-left {
        display: flex;
        align-items: center;
        min-width: 275px;
        margin-right: 0;
      }
      .condition-label {
        min-width: 250px;
      }
      .condition-source-label {
        font-size: 0.85em;
        color: #666;
        font-style: italic;
        margin-bottom: 1px;
        line-height: 1.2;
      }
      .header-column {
        display: flex;
        flex-direction: column;
        align-items: center;
        min-width: 120px;
        flex: 0 0 120px;
      }
      .group-input-column {
        display: flex;
        flex-direction: column;
        align-items: center;
        min-width: 120px;
        flex: 0 0 120px;
      }
      .group-input-column input {
        width: 100%;
        text-align: center;
      }
      .plot-checks .shiny-input-container {
        width: auto !important;
        margin-bottom: 0 !important;
      }
      .plot-checks .checkbox,
      .plot-checks .form-check {
        margin-top: 0 !important;
        margin-bottom: 0 !important;
      }
      /* Compact inputs, SCOPED TO THE PLOT SETTINGS COLUMN.
         Three things spend vertical height in a column of stacked controls:
         labels above every input, Bootstrap's default 38px control height, and
         the per-input bottom margin. Tightening all three inside this one
         container keeps the column short enough that the preview beside it
         stays in view, without hiding a single control.

         THE SCOPE IS THE POINT. The rest of the page keeps the standard sizing
         it was designed against, and the bottom bar its measured 46px. */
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
      /* selectize renders its own inner wrapper; without this the dropdown
         keeps the default height and the columns stop lining up. */
      .viz-compact .selectize-input > input,
      .viz-compact .selectize-input > .item { line-height: 22px; }
      .viz-compact .selectize-dropdown { font-size: 0.85em; }
      /* A SELECTED VALUE THAT WRAPS GROWS THE ROW, WHICH IS THE ONE THING THE
         fixed row height exists to prevent. Measured: with the long
         match-group-palette label selected, the .item wrapped to two lines at
         44px against the 22px of a short label, taking its row from 58px to
         99px while the row above stayed at 58 - the palette dropdowns stopped
         forming a column and the layer ticks stopped lining up with the inputs.

         The label was shortened as well, but that only postpones the problem to
         the next long palette name; this is the rule that makes it structural.
         Ellipsis rather than clipping so a truncated name still reads as
         truncated.

         NO DOUBLE QUOTES ANYWHERE IN THIS BLOCK. The whole stylesheet is one R
         string inside tags$style(HTML(...)), so a quoted phrase in a CSS
         comment closes that string and the file stops parsing. Naming the
         palette label in quotes here did exactly that: the server started,
         served nothing, and the browser showed an empty page that read as a
         layout bug for several rounds. Use single quotes if a comment here ever
         needs to quote something. */
      /* CLIP THE BOX, NOT ONLY THE ITEM, AND RESERVE ROOM FOR THE CARET.
         Clipping .item alone was not enough: the item is laid out at the full
         inner width, so a long value still printed over the caret and past the
         right border. A merged upload qualifies measurement names by source,
         channel and sub-region, so the selected one is routinely longer than
         any box it will fit in - Intensity_Selection_Area_um2 and
         CellMorphology_Selection_Form_Factor both
         overflow a 215px control. Same rule the bottom bar already carries. */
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
         under it: a select's stack measured 61px against a numeric input's
         55px, and in a bottom-aligned row its box sat 6px above theirs. The
         Math and Cutoff rows carry the same fix; see the note there. */
      .viz-compact .selectize-input { vertical-align: top; }
      /* The open dropdown is free to wrap: that is where the full name has to
         be readable, and it is not constrained by the row rhythm. */
      .viz-compact .selectize-dropdown .option { white-space: normal; }
      .viz-compact .checkbox label,
      .viz-compact .form-check-label { font-size: 0.9em; }
      /* THE PLOT SETTINGS COLUMN, beside the preview. A FIXED WIDTH, set by
         its widest row, the Individual points fields line: the column would
         otherwise shrink-wrap whichever sections are open and change width
         as one opens, moving the whole column under the cursor. 600px is
         also what the Customize-plot overlay it replaced took. */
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
         and selectize copies it to its wrapper, which then took the compact
         field padding above: the box sat 8px in and 3px down inside its slot,
         and its text, shrunk by the compact size twice, drew at 11.6px against
         the 13.6px of every other select. The box inside draws the field; the
         wrapper draws nothing. */
      .viz-compact .selectize-control.form-control {
        padding: 0;
        height: auto;
        font-size: inherit;
        line-height: inherit;
      }
      /* SELECTIZE COPIES THE CLASS TO ITS OPEN LIST TOO. The compact field
         height then held the list to 30px, the options ran on below it with
         nothing behind them, and the open list read as transparent. */
      .viz-compact .selectize-dropdown.form-control {
        height: auto;
        min-height: 0;
        padding: 0;
        line-height: inherit;
      }
      /* The text typed into a select - and its placeholder, the size
         preset's grey Custom - at the size of a selected value, not 16px. */
      .viz-compact .selectize-input > input { font-size: inherit; }
      /* The size presets are some thirty-four options under fourteen journal
         headings; at selectize's default 200px the open list showed six. */
      .plot-strip #plot_size_preset + .selectize-control .selectize-dropdown-content {
        max-height: 420px;
      }
      /* THE TOOL, AS A SEGMENTED CONTROL IN ITS OWN TINTED BOX. It decides
         which figure is drawn and which settings exist, so it is set apart
         from the settings every figure has, before it, and from the tool's
         own, after it. The chosen tool is filled in the navy of Run Analysis.

         Shiny writes each option as label.radio-inline holding an input and
         a span. The input is made invisible, not removed: it stays in the tab
         order, the arrow keys still move between tools, and the binding still
         reads it. The span is the visible button.

         THE TINT IS ON THE BUTTONS, NOT THE WHOLE CONTROL, so the group's own
         label, Plot type, sits above the box like every other label in the
         strip. */
      .tool-switch { flex: none; }
      /* The label centred over its three buttons, which it names as one. */
      .tool-switch .shiny-input-container > .control-label {
        display: block;
        text-align: center;
      }
      .tool-switch .form-group,
      .tool-switch .shiny-input-container { margin-bottom: 0; }
      .tool-switch .shiny-options-group {
        display: flex;
        gap: 3px;
        padding: 2px;
        background: #e3ecf4;
        border: 1px solid #b9cadb;
        border-radius: 6px;
      }
      .tool-switch .radio-inline {
        position: relative;
        margin: 0;
        padding: 0;
      }
      .tool-switch .radio-inline input {
        position: absolute;
        opacity: 0;
        width: 1px;
        height: 1px;
      }
      /* 30px TALL, AS EVERY FIELD IN THE STRIP IS: 20px of line, 2px above
         and below each button, 2px of box padding and 1px of border each
         side. At 34px it lifted its label 3px above the others. */
      .tool-switch .radio-inline span {
        display: block;
        padding: 2px 14px;
        border-radius: 4px;
        line-height: 20px;
        font-size: 0.88em;
        font-weight: 600;
        color: #2c3e50;
        cursor: pointer;
        white-space: nowrap;
      }
      .tool-switch .radio-inline:hover input:not(:checked) + span { background: #cfdce8; }
      .tool-switch .radio-inline input:checked + span { background: #2c3e50; color: #fff; }
      .tool-switch .radio-inline input:focus-visible + span {
        outline: 2px solid #3498db;
        outline-offset: 1px;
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
    ")),

                # --- Every dropdown is chosen from, never typed into ---------
                #
                # SELECTIZE LETS AN OPERATOR TYPE INTO A SELECT TO FILTER IT, and
                # nothing in this app needs that: every select is a short list,
                # and none makes a value from what is typed. Selects are for choosing only.
                #
                # THE TEXT BOX IS MADE READ-ONLY AS IT TAKES FOCUS, one listener
                # on the document rather than a setting per select, because Shiny
                # rebuilds a select's selectize whenever an update changes its
                # choices, and a rebuilt one would come back typeable. A read-only
                # box still takes the arrow keys, Enter and Escape, so the list is
                # still worked from the keyboard; letters do nothing.
                tags$script(HTML("
                  document.addEventListener('focusin', function (e) {
                    var t = e.target;
                    if (t && t.tagName === 'INPUT' && t.closest &&
                        t.closest('.selectize-input')) {
                      t.readOnly = true;
                    }
                  }, true);
                ")),

                # --- Label / control alignment on the Math and Cutoff rows ---
                #
                # A LABEL BESIDE A SELECT SAT 6px BELOW THE TEXT IN IT, and the
                # cause is not the label. `.selectize-input` is
                # display: inline-block, so it sits on its parent's text
                # BASELINE and the line box reserves room for descenders under
                # it: the control is 44px tall, its wrapper measures 50px, and
                # the extra 6px is invisible space along the bottom. The flex
                # row then centres "Cutoff" against a box whose lower 6px is
                # not there, which reads as the label hanging low.
                #
                # vertical-align: top takes the control off the baseline, so
                # the wrapper's height becomes the control's height and every
                # label in the row lines up with the text beside it. Fixing the
                # phantom height is why nothing here nudges the label by a
                # hard-coded offset - that would have to be re-tuned for every
                # font size and control height.
                #
                # THE SECOND 3px IS INSIDE THE CONTROL. Its selected item is an
                # inline-block sitting at the top of a content box taller than
                # itself, so the text rides high within its own border. Laying
                # the control out as a flex row centres the item against the
                # box, and min-height holds the control at the height it had
                # when inline formatting was setting it - without that it
                # collapses from 44px to 38px and reads as a smaller control
                # than every other one on the page.
                #
                # 44px IS BOOTSTRAP'S form-control HEIGHT IN THIS THEME, and it
                # is the one number here that would need re-measuring if the
                # theme changed. It fails loudly rather than silently: the row
                # would visibly stop matching the controls around it.
                #
                # Measured, with the rule added and removed on the live page:
                # label-to-text offset 6px -> 3px -> 0px, control height 44px
                # throughout, dropdown still opening below the control.
                #
                # STATIC, NOT INSIDE math_ui's renderUI, so the Cutoff row is
                # styled whether or not a math row has ever been rendered.
                tags$style(HTML("
                  .math-op-row .selectize-input {
                    vertical-align: top;
                    display: flex;
                    align-items: center;
                    min-height: 44px;
                  }
                ")),

                # --- Organization section: groups + condition management ---
                conditionalPanel(
                  condition = "output.csv_uploaded",
                  h4("Data organization", style = "margin-bottom: 12px;")
                ),
                # THE ORDER LISTS SIT TO THE RIGHT OF THE GROUP MATRIX, and
                # move right with it. Every operator sets the running order,
                # so it belongs with the conditions it orders rather than in
                # the plot's settings. The
                # matrix block is sized by its content (flex: none), so each
                # group column added pushes the lists further right instead of
                # squeezing them. Nothing wraps: a matrix too wide for the
                # window scrolls sideways, as the rest of the app does.
                #
                # Available from upload, not from the first run: a drag order
                # is live, not something Run Analysis applies, and the list
                # reads its order from state either way.
                div(style = paste0("display: flex; flex-wrap: nowrap; ",
                                   "align-items: flex-start; gap: 40px;"),
                    div(style = "flex: none;",
                        # The button takes the 275px over the condition names,
                        # so Analysis groups stays over its radio columns.
                        div(style = "display: flex; align-items: flex-start;",
                            div(style = "flex: 0 0 275px;",
                                conditionalPanel(
                                  condition = "output.csv_uploaded",
                                  actionButton(
                                    "organize_by_name",
                                    "Sort and group by name",
                                    class = "btn-outline-primary btn-sm",
                                    title = paste0(
                                      "Sorts conditions by the last number in ",
                                      "each name, makes the first word of each ",
                                      "name its group and takes that word off ",
                                      "the name"))
                                )),
                            uiOutput("groups_input")),
                        uiOutput("Condition_Inputs")),
                    # The group list renders only when there is more than one
                    # group.
                    div(style = "flex: none; display: flex; gap: 6px;",
                        uiOutput("condition_order"),
                        uiOutput("group_order"))
                ),
                conditionalPanel(condition = "output.csv_uploaded", hr()),

                # --- Rename measurements section ---
                #
                # After Data organization and before the Outlier test, laid
                # out as Math is: its heading, its rows and its (+) and (-)
                # all render in rename_ui, under the same upload gate. The
                # skipped-rename notes sit under the rows they belong to.
                div(uiOutput("rename_ui"),
                    uiOutput("rename_note")),
                conditionalPanel(condition = "output.csv_uploaded", hr()),

                # --- Outlier test section ---
                #
                # AVAILABLE FROM UPLOAD, NOT FROM THE FIRST RUN, and so is Math
                # below. Both configure the analysis Run Analysis performs, so
                # they belong before the click. Gated on the first run, they
                # appeared only after it, and seeing what had been set took a
                # second click. The summary and the plot are what the run
                # PRODUCES, so they stay behind it.
                conditionalPanel(
                  condition = "output.csv_uploaded",
                  h4("Outlier test", style = "margin-bottom: 12px;"),
                  uiOutput("outlier_panel"),
                  div(style = "margin-top: 5px;",
                    actionButton("outlier_toggle", "+",
                                 class = "btn-success btn-sm")
                  )
                ),
                conditionalPanel(condition = "output.csv_uploaded", hr()),

                div(uiOutput("math_ui"),
                    # Renders only for operations whose reference is
                    # missing from part of the data; see
                    # math_ref_gaps(). Sits between the rows and the
                    # notes because it belongs to the rows above it.
                    uiOutput("math_scope_ui"),
                    uiOutput("math_note")),
                conditionalPanel(condition = "output.analysis_done", hr()),

                # --- Measurement summary -------------------------------------
                #
                # A SECTION OF ITS OWN, between Math and Plot, with the same
                # rule as every other: an hr() before it and an hr() after,
                # both gated on the analysis having run so the page carries no
                # stray rules before there is anything to divide.
                #
                # It reads from transformed_summary(), so it shows the numbers
                # AFTER the math operations above it and after any outlier
                # fence - which is why it belongs downstream of both rather
                # than beside the upload rows, where it used to sit reporting
                # the result of controls the eye had not reached yet.
                #
                # h4, not the h5 it was: it is a section heading now, level
                # with Data, Data organization, Outlier test, Math and Plot.
                conditionalPanel(
                  condition = "output.analysis_done",
                  div(style = "max-width: 1300px;",
                      h4("Measurement summary", style = "margin-bottom: 12px;"),
                      DTOutput("summary_table"))
                ),
                conditionalPanel(condition = "output.analysis_done", hr()),


                # ===============================================================
                # PLOT SECTION (static DOM - always present, visibility toggled)
                # Using conditionalPanel so the plot output exists in the DOM
                # before analysis. It suspends while hidden and draws once the
                # panel appears; see the note after output$summary_plot.
                # ===============================================================
                conditionalPanel(
                  condition = "output.analysis_done",
                  # WIDTH: MAX-CONTENT, so this block is exactly as wide as the
                  # plot row below whatever the window is. The strip is 100% of
                  # it and so always ends flush with the settings column, and
                  # nothing here narrows, wraps or re-flows with the screen: a
                  # window narrower than the row scrolls sideways, as the rest
                  # of the app does.
                  div(style = "width: max-content;",
                  h4("Plot", style = "margin-bottom: 12px;"),

                  # =====================================================
                  # THE STRIP: THE SETTINGS NEARLY EVERY FIGURE CHANGES,
                  # ALWAYS IN VIEW ABOVE THE PLOT. Everything else is in the
                  # settings column beside the preview, grouped by the part of
                  # the figure it changes.
                  #
                  # THREE PARTS, LEFT TO RIGHT:
                  #   1. what every figure has - the title, its size and the
                  #      size preset. FIRST AND AT FIXED WIDTHS, so they sit
                  #      at the same x whichever tool is chosen; after the tool
                  #      they moved every time the tool's own controls changed.
                  #   2. the tool, set apart in its own tinted box: it decides
                  #      which figure is drawn and which settings exist.
                  #   3. the tool's own controls, and nothing else.
                  #
                  # EVERY INPUT ID IS THE ONE IT WAS. Moving a control changes
                  # where it is declared and what it is labelled, never its id,
                  # so every settings file restores unchanged.
                  # =====================================================
                  div(class = "plot-strip viz-compact",
                      div(style = PANEL_ROW,
                          # THE SAME INPUT IT ALWAYS WAS - the id is still
                          # experiment_title, so settings files restore
                          # unchanged and the export filename still comes from
                          # it.
                          #
                          # IT IS DELIBERATELY ABSENT FROM Reset to defaults.
                          # This string names the download zip, so a reset that
                          # blanked it would silently rename an operator's
                          # export to FluoroMAP_<measurement> while appearing to
                          # change only styling.
                          textInput("experiment_title", "Plot title",
                                    placeholder = "e.g., 4HNE MitoStressors",
                                    width = "175px"),
                          # With the title it sizes: the text and its size are
                          # one element, and they are not split.
                          numericInput("plot_title_size", "Title size (pt)",
                                       value = pd$title_size, min = 6, max = 36,
                                       step = 1, width = "95px"),
                          # NOT A SETTING. It reads the export size and the six
                          # text sizes and names the preset they match, or
                          # Custom; choosing a preset pushes its values into
                          # those fields, which are what the figure, the
                          # settings file and a restore read. See the observers
                          # under "Plot size preset" in the server.
                          # 160px holds the longest name, Elsevier 1.5 col;
                          # the title field gave up the 25px, so the strip
                          # is as wide as it was.
                          selectizeInput("plot_size_preset", "Plot size preset",
                                         choices = PRESET_CHOICES,
                                         selected = matching_preset(PRESET_DEFAULT_FIELDS),
                                         width = "160px",
                                         options = list(placeholder = "Custom")),
                          # THE TOOL, AS A SEGMENTED CONTROL IN A TINTED BOX -
                          # see .tool-switch in the stylesheet. Radio buttons
                          # underneath, rather than a dropdown: three options
                          # that are always all available, and a reader should
                          # see the other two without opening anything.
                          #
                          # THE OPERATOR CALLS THIS THE PLOT TYPE, and the
                          # label says so; the Bar / Box / Violin choice after
                          # it is labelled Data comparison. The ids stay
                          # plot_tool and plot_type, which settings files key
                          # on, so in the code "tool" still means this one.
                          div(class = "tool-switch",
                              radioButtons("plot_tool", "Plot type",
                                           choices = c("Comparison"   = "comparison",
                                                       "Distribution" = "distribution",
                                                       "Scatter"      = "scatter"),
                                           selected = pd$plot_tool, inline = TRUE)),
                          conditionalPanel(
                            condition = "input.plot_tool == 'comparison'",
                            div(style = "display: flex; align-items: flex-end; gap: 14px;",
                                selectInput("plot_type", "Data comparison",
                                            choices = c("Bar"    = "bar",
                                                        "Box"    = "box",
                                                        "Violin" = "violin"),
                                            selected = pd$plot_type, width = "125px"),
                                selectInput("plot_order_mode", "X-axis grouping",
                                            choices = c("By conditions" = "conditions",
                                                        "By groups" = "groups",
                                                        "Groups side-by-side" = "separated"),
                                            selected = pd$order_mode, width = "175px"),
                                conditionalPanel(
                                  condition = "input.plot_order_mode == 'separated'",
                                  numericInput("facet_spacing", "Group gap",
                                               value = pd$facet_spacing, min = 0,
                                               max = 5, step = 0.1, width = "90px")
                                )
                            )
                          ),
                          # THE SCATTER'S AXIS PICKERS ARE RENDERED SERVER-SIDE
                          # because their choices are the measurement columns
                          # of whatever was uploaded, which is not known when
                          # the UI is built. They are FOR THE FIGURE ONLY -
                          # selected_measurement still drives the analysis, the
                          # outlier fence, the math operations and every export
                          # column name.
                          conditionalPanel(
                            condition = "input.plot_tool == 'scatter'",
                            div(style = "display: flex; align-items: flex-end; gap: 14px;",
                                uiOutput("scatter_axis_picks",
                                         style = "display: flex; align-items: flex-end; gap: 14px;"),
                                selectInput("scatter_layout", "Layout",
                                            choices = c("Facet by condition" = "facet_condition",
                                                        "Facet by group"     = "facet_group",
                                                        "Single panel"       = "single"),
                                            selected = pd$scatter_layout, width = "155px")
                            )
                          )
                      )
                  ),

                  # =====================================================
                  # THE PREVIEW ON THE LEFT, THE REST OF THE SETTINGS ON THE
                  # RIGHT, AT FIXED WIDTHS, NEVER WRAPPED.
                  #
                  # IT MUST NOT WRAP. It did at first, so that on a narrow
                  # window the column dropped under the preview - and the
                  # preview is sticky, and a sticky element is confined by its
                  # whole container, not by its flex line. So it slid down over
                  # the column as the operator scrolled: some controls painted
                  # over the image and the rest lay under it, where a click
                  # landed on the plot. On screen the settings looked broken.
                  # =====================================================
                  div(style = paste0("display: flex; flex-wrap: nowrap; ",
                                     "align-items: flex-start; gap: 20px;"),
                    # STICKY, so the figure stays in view while the operator
                    # scrolls down the settings beside it. Safe only because the
                    # row cannot wrap: the column is always beside the preview,
                    # never under it.
                    #
                    # AN IMAGE OUTPUT, NOT A PLOT OUTPUT: the preview is the
                    # export itself, written by save_figure() at screen
                    # resolution, so its height follows the export's shape. See
                    # preview_spec() in the shared block.
                    div(style = "position: sticky; top: 12px; flex: 0 0 768px;",
                        imageOutput("summary_plot", width = "768px", height = "auto")),

                    div(class = "plot-panel viz-compact",
                      # The reset heads the column rather than sitting in any
                      # section because it resets ALL of PLOT_DEFAULTS, the
                      # strip's included. It leaves the tool and the plot title
                      # alone; see reset_plot_defaults.
                      div(class = "plot-panel-head",
                          tags$span("Plot settings", style = VIZ_LABEL),
                          actionButton("reset_plot_defaults", "Reset to defaults",
                                       class = "btn-sm",
                                       style = paste0("font-size: 11px; padding: 2px 10px; ",
                                                      "color: #666; border-color: #ccc; ",
                                                      "background: #fff;"))
                      ),

                      # =====================================================
                      # ONE LEVEL OF SECTIONS, SEVERAL OPEN AT ONCE, in the
                      # order: y axis, x axis, legend and n count,
                      # color and display, frame, export.
                      #
                      # conditionalPanel HIDES ITS CONTENTS; IT DOES NOT REMOVE
                      # THEM. Every tool's controls are in the DOM from page
                      # load whichever tool is showing, so any JavaScript
                      # asking "is this showing?" must test VISIBILITY with
                      # getClientRects().length, never existence and never
                      # offsetParent. It also means an input id declared twice
                      # collides exactly as if the two were siblings - the
                      # browser binds whichever it reaches first and the other
                      # silently stops responding. Grep for duplicates after
                      # touching this block.
                      #
                      # EACH CONTROL IS SHOWN ONLY FOR THE TOOLS IT GOVERNS. A
                      # control that cannot change the figure in front of you
                      # is the same fault as the old Error-bars tick that did
                      # nothing on Box, and hiding is the cure in both
                      # directions.
                      # =====================================================
                      # Only the Y axis section starts open.
                      accordion(
                        id = "plot_panel", multiple = TRUE, open = "y_axis",

                        # --- Y axis --------------------------------------
                        # THE AXIS THE MEASUREMENT IS ON. That is y on the
                        # comparison plot and the scatter, and X ON THE
                        # RIDGELINE, whose measurement runs across and whose
                        # conditions are stacked down the left. Each builder
                        # applies these to the axis they are ABOUT rather than
                        # the one they are named after, so on the ridgeline this
                        # section is titled X axis and the next one Y axis. A
                        # title naming the wrong axis is a control that says it
                        # does something it does not.
                        accordion_panel(
                          value = "y_axis",
                          title = tagList(
                            conditionalPanel("input.plot_tool != 'distribution'", "Y axis"),
                            conditionalPanel("input.plot_tool == 'distribution'", "X axis")),
                          # ON THE SCATTER BOTH AXES CARRY A MEASUREMENT, so
                          # y_axis_title, which follows the measurement to
                          # analyze, names neither of them and is swapped for
                          # the scatter's own Y title; its X title is in the X
                          # axis section. The ticks, sizes and units style both.
                          conditionalPanel(
                            condition = "input.plot_tool == 'scatter'",
                            tags$div(style = paste0(PANEL_NOTE, " margin-bottom: 6px;"),
                                     "This title is for the Y axis. The other settings change both axes")
                          ),
                          # THE SHOW TICKS LEAD THEIR ROWS, in the lead column the
                          # Limits and Truncate captions share (Y_LEAD_TICK).
                          div(style = PANEL_ROW,
                              div(class = "plot-checks", style = Y_LEAD_TICK,
                                  checkboxInput("plot_y_title", "Show title",
                                                value = pd$y_title)),
                              conditionalPanel(
                                condition = "input.plot_tool != 'scatter'",
                                textInput("y_axis_title", "Title",
                                          value = pd$y_axis_title, width = "200px")),
                              # Blank, the axis is titled by its measurement;
                              # the placeholder says so.
                              conditionalPanel(
                                condition = "input.plot_tool == 'scatter'",
                                textInput("scatter_y_title", "Title",
                                          value = pd$scatter_y_title,
                                          placeholder = "Y measurement", width = "200px")),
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
                          # The measurement axis on every tool: y on the
                          # comparison plot and the scatter, x on the ridgeline.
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
                          # A TRUNCATION, on the comparison plot only: its
                          # measurement axis is y and its categories need no
                          # scale. The ridgeline and scatter have nothing to cut.
                          conditionalPanel(
                            condition = "input.plot_tool == 'comparison'",
                            div(style = PANEL_ROW,
                                div(style = Y_LEAD_LABEL, "Truncate"),
                                textInput("y_cut_from", "From",
                                          placeholder = "None", width = "110px"),
                                # NO "UPPER PART (%)" FIELD. It set a cap on
                                # the height above the cut, not a height, so
                                # it changed nothing whenever the part above
                                # was already short, which is the usual case;
                                # so it has no field. The cap is fixed at
                                # PLOT_DEFAULTS$y_cut_share.
                                textInput("y_cut_to", "To",
                                          placeholder = "None", width = "110px"))
                          )
                        ),

                        # --- X axis --------------------------------------
                        # THE AXIS THE CONDITIONS ARE ON: x on the comparison
                        # plot, Y on the ridgeline (see the Y axis section). On
                        # the scatter the x axis is the X measurement, and the
                        # conditions are the facet titles.
                        accordion_panel(
                          value = "x_axis",
                          title = tagList(
                            conditionalPanel("input.plot_tool != 'distribution'", "X axis"),
                            conditionalPanel("input.plot_tool == 'distribution'", "Y axis")),
                          # The scatter's X title, first in the section as the
                          # Y title is in its own. Shown and sized by the Y axis
                          # section's controls, which style both axes there.
                          conditionalPanel(
                            condition = "input.plot_tool == 'scatter'",
                            div(style = PANEL_ROW,
                                textInput("scatter_x_title", "Title",
                                          value = pd$scatter_x_title,
                                          placeholder = "X measurement", width = "200px"))),
                          div(style = PANEL_ROW,
                              # THE RIDGELINE HAS NOTHING ON THIS AXIS TO ANGLE.
                              # Its condition labels are stacked down the left,
                              # where an angle would only make them harder to
                              # read.
                              conditionalPanel(
                                condition = "input.plot_tool != 'distribution'",
                                selectInput("x_label_angle", "Label angle",
                                            choices = c("Auto"                 = "auto",
                                                        "Horizontal (0\u00b0)" = "0",
                                                        "Angled (45\u00b0)"    = "45",
                                                        "Vertical (90\u00b0)"  = "90"),
                                            selected = pd$x_label_angle, width = "165px")
                              ),
                              numericInput("x_font_size", "Label size (pt)",
                                           value = pd$x_size, min = 6, max = 36,
                                           step = 1, width = "105px")
                          ),
                          # The scatter is the only tool with a measurement on
                          # x, so it is the only one with x limits.
                          conditionalPanel(
                            condition = "input.plot_tool == 'scatter'",
                            div(style = PANEL_ROW,
                                div(style = PANEL_ROW_LABEL, "Limits"),
                                textInput("scatter_x_min", "Min",
                                          placeholder = "Auto", width = "110px"),
                                textInput("scatter_x_max", "Max",
                                          placeholder = "Auto", width = "110px")),
                            tags$div(style = PANEL_NOTE,
                                     "Label size also sets the size of the panel titles")
                          )
                        ),

                        # --- Legend & n count ----------------------------
                        accordion_panel(
                          value = "legend", title = "Legend & n count",
                          div(style = PANEL_ROW,
                              div(class = "plot-checks", style = PANEL_ROW_TICK,
                                  checkboxInput("plot_legend", "Legend", value = pd$legend)),
                              # THERE IS NO LEGEND TO POSITION IN THE DEFAULT
                              # SCATTER LAYOUT. Faceting by condition names each
                              # one in its strip, so the key is suppressed and
                              # this dropdown governs nothing. The condition
                              # below mirrors the has_guide rule in
                              # build_scatter_plot(); if that rule changes,
                              # change this with it. Group names under the axis
                              # leave no legend to position either.
                              conditionalPanel(
                                condition = paste0("(input.plot_tool != 'scatter' || ",
                                                   "input.scatter_layout != 'facet_condition') && ",
                                                   "!(input.plot_tool == 'comparison' && ",
                                                   "input.plot_order_mode != 'groups' && ",
                                                   "input.group_names_as == 'axis')"),
                                selectInput("legend_pos", "Position",
                                            choices = c("Top"    = "top",
                                                        "Bottom" = "bottom",
                                                        "Right"  = "right",
                                                        "Left"   = "left"),
                                            selected = pd$legend_pos, width = "125px")
                              ),
                              numericInput("group_font_size", "Label size (pt)",
                                           value = pd$group_size, min = 6, max = 36,
                                           step = 1, width = "105px")
                          ),
                          # By groups puts the groups on the axis itself, so
                          # there is nothing to choose.
                          conditionalPanel(
                            condition = paste0("input.plot_tool == 'comparison' && ",
                                               "input.plot_order_mode != 'groups'"),
                            div(style = PANEL_ROW,
                                selectInput("group_names_as", "Group names",
                                            choices = c("Colored legend" = "legend",
                                                        "Labels under the axis" = "axis"),
                                            selected = pd$group_names_as, width = "190px"))
                          ),
                          div(style = PANEL_ROW,
                              div(class = "plot-checks", style = PANEL_ROW_TICK,
                                  checkboxInput("plot_n_count", "N count", value = pd$n_count)),
                              selectInput("n_count_case", "Written as",
                                          choices = c("n" = "n", "N" = "N"),
                                          selected = pd$n_case, width = "90px"),
                              # The noun in "n = 42 cells". Blank is the noun
                              # the data records, which the placeholder shows
                              # (n_unit()); a row may also be an organoid or a
                              # field.
                              textInput("n_count_descriptor", "Individual unit",
                                        value = pd$n_descriptor, width = "140px",
                                        placeholder = "e.g. nuclei"),
                              numericInput("n_font_size", "Size (pt)",
                                           value = pd$n_size, min = 6, max = 36,
                                           step = 1, width = "80px")
                          )
                        ),

                        # --- Color and display ---------------------------
                        # The marks that stand for the data: which are drawn,
                        # and their color, width, size and opacity.
                        #
                        # A STACK OF CARDS, ONE PER PART: the whole figure
                        # first, then each layer. As one run of rows it read as
                        # a single undivided list, when it is four separate things. Each
                        # card's header names its part; a layer's header is its
                        # checkbox. See .viz-card in the stylesheet.
                        accordion_panel(
                          value = "display", title = "Color and display",

                          # --- Whole figure ------------------------------
                          # The figure-wide colors, which the per-layer
                          # palettes below fall back to, and the width of the
                          # comparison plot's slots. Always shown, so no
                          # reserved height. NOT .plot-checks: that class sets
                          # width: auto on every input and would shrink these
                          # selects to their text.
                          div(class = "viz-card",
                              div(class = "viz-card-head",
                                  tags$span("Whole figure", class = "viz-card-title")),
                              div(class = "viz-card-body",
                                div(style = VIZ_FIELDS,
                                  # The ridgeline's fill: one solid tone, or a
                                  # gradient over the value. CONTINUOUS when it
                                  # is a gradient, and therefore a different
                                  # control from the Group palette rather than
                                  # more entries in it.
                                  conditionalPanel(
                                    condition = "input.plot_tool == 'distribution'",
                                    selectInput("dist_palette", "Fill",
                                                choices = c("Solid"     = "solid",
                                                            "Viridis"   = "viridis",
                                                            "Magma"     = "magma",
                                                            "Plasma"    = "plasma",
                                                            "Cividis"   = "cividis",
                                                            "Blues"     = "blues",
                                                            "Grayscale" = "grayscale"),
                                                selected = pd$dist_palette, width = "135px")
                                  ),
                                  # The Group palette survives into the scatter,
                                  # where color carries Condition, but not into
                                  # the distribution, whose fill is a continuous
                                  # gradient with its own selector.
                                  conditionalPanel(
                                    condition = "input.plot_tool != 'distribution'",
                                    div(style = "display: flex; align-items: flex-end; gap: 14px;",
                                        selectInput("plot_color", "Group palette",
                                                    choices = c("Classic"   = "classic",
                                                                "Grayscale" = "grayscale",
                                                                "Pastel"    = "pastel",
                                                                "Bold"      = "bold",
                                                                "Dark"      = "dark",
                                                                "Paired"    = "paired",
                                                                "Viridis"   = "viridis",
                                                                "Accent"    = "accent",
                                                                "Blues"     = "blues"),
                                                    selected = pd$color, width = "135px"),
                                        # What a layer becomes when its "Color
                                        # by group" tick is off.
                                        selectInput("neutral_tone", "Neutral tone",
                                                    choices = c("Dark"   = "dark",
                                                                "Medium" = "medium",
                                                                "Light"  = "light"),
                                                    selected = pd$neutral_tone, width = "115px")
                                    )
                                  ),
                                  # BAR WIDTH GOVERNS THE COMPARISON PLOT ALONE.
                                  # It sets the bar, the box, the violin and the
                                  # swarm's slot; a ridgeline and a scatter have
                                  # no such slot and read it nowhere.
                                  conditionalPanel(
                                    condition = "input.plot_tool == 'comparison'",
                                    numericInput("bar_width", "Bar width",
                                                 value = pd$bar_width, min = 0.1, max = 1.5,
                                                 step = 0.05, width = "95px")
                                  )
                                )
                              )
                          ),

                          # =================================================
                          # ONE CARD PER LAYER: its checkbox in the header, its
                          # fields in the body. The body keeps its height when
                          # the layer is off (VIZ_LAYER_BODY), and says so,
                          # rather than standing empty.
                          # =================================================
                          conditionalPanel(
                            condition = "input.plot_tool == 'comparison'",

                            # --- Individual points ------------------------
                            # THE PER-CELL LAYER. Every dot is one cell; there
                            # is no replicate here. The input id stays
                            # plot_dots so settings files written before the
                            # layer rows existed still restore.
                            div(class = "viz-card plot-checks",
                                div(class = "viz-card-head",
                                    checkboxInput("plot_dots", "Individual points",
                                                  value = pd$dots)),
                                div(class = "viz-card-body", style = VIZ_LAYER_BODY,
                                  conditionalPanel(
                                    condition = "input.plot_dots",
                                    div(style = VIZ_FIELDS,
                                        div(style = VIZ_ENC_TICK,
                                            checkboxInput("color_points_by_group",
                                                          "Color by group",
                                                          value = pd$color_points_by_group)),
                                        # PER-LAYER PALETTE, IN A FIXED-WIDTH SLOT
                                        # THAT IS ALWAYS PRESENT. The three
                                        # layers' dropdowns form a column, and
                                        # they only stay in it if the slot
                                        # survives its own contents being hidden.
                                        div(style = VIZ_PAL_SLOT,
                                            selectInput("points_color", "Palette",
                                                        choices = LAYER_PALETTES,
                                                        selected = pd$points_color,
                                                        width = "100%")),
                                        numericInput("swarm_width", "Spread",
                                                     value = pd$swarm_width, min = 0.1,
                                                     max = 1, step = 0.05, width = "78px"),
                                        numericInput("dot_size", "Size",
                                                     value = pd$dot_size, min = 0.3,
                                                     max = 5, step = 0.1, width = "72px"),
                                        numericInput("dot_opacity", "Opacity",
                                                     value = pd$dot_opacity, min = 0.05,
                                                     max = 1, step = 0.05, width = "82px")
                                    )
                                  ),
                                  conditionalPanel(
                                    condition = "!input.plot_dots",
                                    tags$span("Not drawn", class = "viz-card-off"))
                                )
                            ),

                            # --- Violin -----------------------------------
                            div(class = "viz-card plot-checks",
                                div(class = "viz-card-head",
                                    # Redundant when the plot type IS a violin -
                                    # that type is defined as this layer with
                                    # nothing underneath it.
                                    conditionalPanel(
                                      condition = "input.plot_type != 'violin'",
                                      checkboxInput("include_violin", "Violin",
                                                    value = pd$include_violin)
                                    ),
                                    conditionalPanel(
                                      condition = "input.plot_type == 'violin'",
                                      tags$span("Violin", class = "viz-card-title")
                                    )
                                ),
                                div(class = "viz-card-body", style = VIZ_LAYER_BODY,
                                  conditionalPanel(
                                    condition = "input.include_violin || input.plot_type == 'violin'",
                                    div(style = VIZ_FIELDS,
                                        div(style = VIZ_ENC_TICK,
                                            checkboxInput("color_violin_by_group",
                                                          "Color by group",
                                                          value = pd$color_violin_by_group)),
                                        div(style = VIZ_PAL_SLOT,
                                            selectInput("violin_color", "Palette",
                                                        choices = LAYER_PALETTES,
                                                        selected = pd$violin_color,
                                                        width = "100%")),
                                        numericInput("violin_opacity", "Fill opacity",
                                                     value = pd$violin_opacity, min = 0,
                                                     max = 1, step = 0.05, width = "95px")
                                    )
                                  ),
                                  conditionalPanel(
                                    condition = "!(input.include_violin || input.plot_type == 'violin')",
                                    tags$span("Not drawn", class = "viz-card-off"))
                                )
                            ),

                            # --- Mean and SEM -----------------------------
                            div(class = "viz-card plot-checks",
                                div(class = "viz-card-head",
                                    checkboxInput("plot_errorbars", "Mean ± SEM",
                                                  value = pd$errorbars)),
                                div(class = "viz-card-body", style = VIZ_LAYER_BODY,
                                  conditionalPanel(
                                    condition = "input.plot_errorbars",
                                    div(style = VIZ_FIELDS,
                                        # The color tick and the palette lead
                                        # this card in the same two slots as the
                                        # cards above, so the three dropdowns
                                        # form one column.
                                        div(style = VIZ_ENC_TICK,
                                            checkboxInput("color_mean_by_group",
                                                          "Color by group",
                                                          value = pd$color_mean_by_group)),
                                        div(style = VIZ_PAL_SLOT,
                                            selectInput("mean_color", "Palette",
                                                        choices = LAYER_PALETTES,
                                                        selected = pd$mean_color,
                                                        width = "100%")),
                                        # THE MEAN-MARKER TICK IS OFFERED ONLY
                                        # WHERE IT DOES SOMETHING. A bar's top IS
                                        # the mean, so a crossbar on one draws a
                                        # line along an edge that is already
                                        # there.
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
                                                     value = pd$errbar_cap, min = 0,
                                                     max = 0.5, step = 0.05, width = "92px")
                                    )
                                  ),
                                  conditionalPanel(
                                    condition = "!input.plot_errorbars",
                                    tags$span("Not drawn", class = "viz-card-off"))
                                )
                            )
                          ),

                          # --- Distribution: the ridges --------------------
                          conditionalPanel(
                            condition = "input.plot_tool == 'distribution'",

                            # The header is a title, not a checkbox. Every card
                            # in the comparison set is an optional LAYER and its
                            # tick is the header; the ridges are not optional -
                            # they are the tool - so there is nothing to switch
                            # off.
                            div(class = "viz-card plot-checks",
                                div(class = "viz-card-head",
                                    tags$span("Ridges", class = "viz-card-title")),
                                div(class = "viz-card-body", style = VIZ_LAYER_BODY,
                                    div(style = VIZ_FIELDS,
                                        # A MULTIPLE OF THE AUTOMATIC BANDWIDTH,
                                        # so 1 is "as chosen", 0.5 is half as
                                        # smooth and 2 is twice - the same numbers
                                        # on every measurement.
                                        numericInput("dist_smoothing", "Smoothing (×)",
                                                     value = pd$dist_smoothing, min = 0.2,
                                                     max = 5, step = 0.1, width = "110px"),
                                        numericInput("dist_overlap", "Row overlap",
                                                     value = pd$dist_overlap, min = 0.1,
                                                     max = 5, step = 0.1, width = "100px"),
                                        # PERCENT OF EACH ROW'S OWN PEAK. Capped at
                                        # 25: the underlying fraction ran to 0.5,
                                        # which drew nothing below half the peak.
                                        numericInput("dist_trim_pct", "Trim tails (%)",
                                                     value = pd$dist_trim_pct, min = 0,
                                                     max = 25, step = 0.5, width = "115px"),
                                        div(style = VIZ_ENC_TICK,
                                            checkboxInput("dist_baselines", "Baselines",
                                                          value = pd$dist_baselines))
                                    )
                                )
                            )
                          ),

                          # --- Scatter: points and fit ---------------------
                          conditionalPanel(
                            condition = "input.plot_tool == 'scatter'",

                            div(class = "viz-card plot-checks",
                                div(class = "viz-card-head",
                                    tags$span("Points", class = "viz-card-title")),
                                div(class = "viz-card-body", style = VIZ_LAYER_BODY,
                                    div(style = VIZ_FIELDS,
                                        # Unticked, the points take the Neutral
                                        # tone instead of the Group palette - the
                                        # same opt-out the comparison plot's
                                        # layers have, and what restores the
                                        # monochrome scatter exactly.
                                        div(style = VIZ_ENC_TICK,
                                            checkboxInput("scatter_color_by_cond",
                                                          "Color by condition",
                                                          value = pd$scatter_color_by_cond)),
                                        numericInput("scatter_size", "Size",
                                                     value = pd$scatter_size, min = 0.3,
                                                     max = 5, step = 0.1, width = "72px"),
                                        numericInput("scatter_alpha", "Opacity",
                                                     value = pd$scatter_alpha, min = 0.05,
                                                     max = 1, step = 0.05, width = "82px"),
                                        div(style = VIZ_ENC_TICK,
                                            checkboxInput("scatter_contours",
                                                          "Density contours",
                                                          value = pd$scatter_contours))
                                    )
                                )
                            ),

                            # THE FIT CARRIES AN r-SQUARED AND NEVER A p-VALUE.
                            # Per-cell n inside one biological replicate is not
                            # a biological n, and a p-value here would be quoted
                            # as though it were. Statistical comparison is the
                            # Multi-replicate analysis app's job. The rule is
                            # written at the layer, in build_scatter_plot.
                            # A header with no body: the fit has nothing to set.
                            div(class = "viz-card plot-checks",
                                div(class = "viz-card-head",
                                    checkboxInput("scatter_fit", "Fit + R²",
                                                  value = pd$scatter_fit))
                            )
                          )
                        ),

                        # --- Frame ---------------------------------------
                        # The lines that are not data: the axis lines, the
                        # grid and the box around the panel.
                        accordion_panel(
                          value = "frame", title = "Frame",
                          div(style = PANEL_ROW,
                              div(class = "plot-checks", style = PANEL_ROW_TICK,
                                  checkboxInput("plot_axis_lines", "Axis lines",
                                                value = pd$axis_lines)),
                              selectInput("plot_gridlines", "Gridlines",
                                          choices = c("Disabled"         = "disabled",
                                                      "Horizontal lines" = "horizontal",
                                                      "Vertical lines"   = "vertical",
                                                      "All lines"        = "all"),
                                          selected = pd$gridlines, width = "160px"),
                              selectInput("plot_border", "Border",
                                          choices = c("Disabled" = "disabled",
                                                      "Light"    = "light",
                                                      "Dark"     = "dark"),
                                          selected = pd$border, width = "115px")
                          )
                        ),

                        # --- Export settings -----------------------------
                        accordion_panel(
                          value = "export", title = "Export settings",
                          # THE JOURNAL SIZES ARE THE PLOT SIZE PRESET IN THE
                          # STRIP, which sets these two fields and every text
                          # size together, because a text size is only right
                          # for one figure size. Editing either field here
                          # turns that dropdown to Custom.
                          div(style = PANEL_ROW,
                              numericInput("export_width", "Width (in)",
                                           value = pd$export_width, min = 2, max = 20,
                                           step = 0.5, width = "90px"),
                              numericInput("export_height", "Height (in)",
                                           value = pd$export_height, min = 2, max = 20,
                                           step = 0.5, width = "90px"),
                              selectInput("export_dpi", "DPI",
                                          choices = c("150 (Draft)"        = "150",
                                                      "300 (Standard)"     = "300",
                                                      "600 (High quality)" = "600",
                                                      "1200 (Line art)"    = "1200"),
                                          selected = pd$export_dpi, width = "160px"),
                              selectInput("export_format", "Format",
                                          choices = c("PNG"  = "png",
                                                      "TIFF" = "tiff",
                                                      "PDF"  = "pdf",
                                                      "SVG"  = "svg"),
                                          selected = pd$export_format, width = "90px")
                          )
                        )
                      )
                    )
                  )
                  )
                ),
                conditionalPanel(condition = "output.analysis_done", hr()),

                # --- Fixed bottom bar ---
                tags$style(HTML("
                  /* A FALLBACK ONLY. The real value is measured and written by
                     the script below, because this bar CHANGES HEIGHT: the
                     download button appears after the first analysis, and the
                     measurement dropdown appears with the first upload. Any
                     constant here is wrong for at least one of those states,
                     which is what left the last rows of the page underneath
                     it. Keep this smaller than the tallest state, not larger -
                     an over-large value is dead space on every screen. */
                  body { padding-bottom: 72px; }
                  #bottom-bar .form-group,
                  #bottom-bar .mb-3 { margin-bottom: 0; }
                  #bottom-bar .progress { display: none; }
                  #bottom-bar .selectize-dropdown {
                    top: auto !important;
                    bottom: 100%;
                  }
                  /* Same reason as the math operands: a merge qualifies
                     measurement names by source, channel and sub-region, so
                     the selected one can be far longer than the box. Clip it
                     here and let the open dropdown wrap, rather than let the
                     text print over the caret. */
                  #bottom-bar .selectize-input,
                  #bottom-bar .selectize-input > .item {
                    overflow: hidden;
                    text-overflow: ellipsis;
                    white-space: nowrap;
                  }
                  #bottom-bar .selectize-input { padding-right: 28px; }
                  #bottom-bar .selectize-dropdown .option { white-space: normal; }

                  /* ONE HEIGHT FOR EVERY CONTROL IN THE BAR.
                     THREE WIDGET TYPES SIT IN THIS ROW AND EACH COMPUTED ITS
                     OWN HEIGHT. A btn-lg derives its height from font size plus
                     padding; a plain textInput takes Bootstrap's default
                     form-control height; and a selectInput is not an input at
                     all once selectize has replaced it, so it carries a third
                     set of paddings. Three different boxes, three different
                     heights, in a row whose whole job is to look like one row.
                     Bottom-aligning them does not fix it - flex-end lines up
                     the bottoms of boxes that are still different sizes, so the
                     tops stay ragged and the dropdown still overhangs.
                     Declaring the height stops each widget deriving its own.
                     46px is the btn-lg it has to match: 16px text at Bootstrap
                     line-height 1.5 is 24px, plus the 10px padding top and
                     bottom, plus 2px of border. Change the button padding and
                     this has to change with it. */
                  #bottom-bar .btn,
                  #bottom-bar .form-control,
                  #bottom-bar .selectize-input {
                    height: 46px;
                    min-height: 46px;
                    box-sizing: border-box;
                  }
                  /* The box being the right height is only half of it: the text
                     inside has to sit on the same line too, or the values look
                     staggered even when the borders agree. 24px is the content
                     box - 46 less the 20px of padding and the 2px border. */
                  #bottom-bar .form-control,
                  #bottom-bar .selectize-input,
                  #bottom-bar .selectize-input > input,
                  #bottom-bar .selectize-input > .item {
                    line-height: 24px;
                  }
                  #bottom-bar .form-control,
                  #bottom-bar .selectize-input {
                    padding-top: 10px;
                    padding-bottom: 10px;
                  }
                  /* selectize draws its caret positioned against the box, so it
                     has to be re-centred once the box height is fixed. */
                  #bottom-bar .selectize-control.single .selectize-input:after {
                    margin-top: -3px;
                  }

                  /* RUN ANALYSIS HAS TWO STATES, AND THEY ARE ONE BOX.
                     The second line appears when the display no longer matches
                     the settings. This bar is a row the pointer must never see
                     move, so both states share the 46px height every control
                     here is held at, and one WIDTH, sized for the longer state:
                     the note is about 30px wider than the label, and a
                     shrink-wrapped button would shove the whole bar sideways
                     each time it toggled. The rule the download slot beside it
                     already follows.
                     154px IS MEASURED, NOT DERIVED. The note at 12px is 122.4px
                     in Lato and 128.1px in Arial, the widest fallback, plus 10px
                     of padding each side and the border, with a little spare.
                     Re-measure if either string changes.
                     A column flexbox centres one line or two in the same box,
                     so the states differ only in what they show. */
                  #bottom-bar #run_analysis {
                    display: inline-flex;
                    flex-direction: column;
                    align-items: center;
                    justify-content: center;
                    width: 154px;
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
                  /* LIGHTER, NOT DARKER. Bootstrap already darkens this button
                     on hover and on press, #253544 and #233240 against the
                     #2c3e50 it rests at, so a darker out-of-date shade would
                     read as a button being held down. Same hue, same
                     saturation, more light, and its own darker hover. White
                     text stays above 7:1. */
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
                # THE BODY'S BOTTOM PADDING IS MEASURED FROM THE BAR, NOT GUESSED.
                #
                # The bar is position:fixed, so it is out of flow and the page
                # can scroll underneath it. Whatever padding the body carries has
                # to equal the bar's CURRENT height - and that height changes at
                # least twice in a session, as the measurement dropdown and then
                # the download button appear. A constant is wrong in some state
                # by construction, and the symptom is the last row of the page
                # sitting under the bar where it cannot be read or clicked.
                #
                # ResizeObserver rather than a timer: it fires on the layout
                # change itself, so there is no interval to tune and nothing to
                # be wrong during. It is also why this cannot be an R output -
                # R is single threaded under webR and would answer after the
                # fact, which is the same reason the busy overlay is painted by
                # JavaScript.
                tags$script(HTML("
    (function () {
      function fit() {
        var b = document.getElementById('bottom-bar');
        if (!b) return;
        var h = b.getBoundingClientRect().height;
        if (h > 0) document.body.style.paddingBottom = (h + 8) + 'px';
      }
      function arm() {
        var b = document.getElementById('bottom-bar');
        if (!b) { setTimeout(arm, 100); return; }
        fit();
        if (window.ResizeObserver) new ResizeObserver(fit).observe(b);
        window.addEventListener('resize', fit);
        // conditionalPanel reveals its children by changing display, which is
        // not a resize of the bar's own box in every browser - so re-measure
        // whenever Shiny finishes a flush as well.
        $(document).on('shiny:idle', fit);
      }
      if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', arm);
      } else { arm(); }
    })();
  ")),
                div(id = "bottom-bar",
                    style = paste0("position: fixed; bottom: 0; left: 0; right: 0; ",
                                   "z-index: 1000; background: #fff; ",
                                   # 14px was a touch tall for a bar that is
                                   # always on screen; 10px keeps the controls
                                   # clear of the border without the bar
                                   # claiming a strip of every page.
                                   "border-top: 2px solid #ddd; padding: 10px 24px; ",
                                   # BOTTOM-ALIGNED, NOT CENTRED.
                                   #
                                   # Two of these controls are label-over-input
                                   # stacks and two are bare buttons. Centring
                                   # centres the whole STACK, so the input boxes
                                   # sit lower than the buttons by half a
                                   # label's height and the buttons read as
                                   # floating above the row.
                                   #
                                   # flex-end lines up the things an operator
                                   # actually points at - the button faces and
                                   # the input boxes - and lets the labels rise
                                   # above them, which is where labels belong.
                                   "display: flex; align-items: flex-end; ",
                                   "gap: 16px;"),

                    # 1. Run Analysis
                    #
                    # TWO SPANS, ONE OF THEM HIDDEN UNTIL THE DISPLAY IS OUT OF
                    # DATE. The server toggles a class on the button (see
                    # run_stale and update_run_btn); nothing re-renders it.
                    # Its geometry and both states live in the bottom bar's
                    # stylesheet above, not in an inline style, so the two
                    # states are one rule set.
                    conditionalPanel(
                      condition = "output.csv_uploaded",
                      actionButton("run_analysis",
                                   tagList(
                                     tags$span(class = "run-label",
                                               "Run Analysis"),
                                     tags$span(class = "run-stale-note",
                                               "(settings have changed)")),
                                   class = "btn-primary btn-lg")
                    ),

                    # 2. Measurement selector
                    conditionalPanel(
                      condition = "output.csv_uploaded",
                      div(style = "min-width: 250px; flex-shrink: 0;",
                          uiOutput("measurement_select"))
                    ),

                    # 3. Download Results
                    #
                    # SITS BESIDE THE DATE, because the date is what gates it.
                    # Second in the bar, with the measurement picker between
                    # the two, it would put the control and the field it depends on
                    # at opposite ends of the bar - and the message that appears
                    # in its place points RIGHT, at the field.
                    conditionalPanel(
                      condition = "output.analysis_done",
                      uiOutput("download_ui")
                    ),

                    # 4. Experiment date — REQUIRED BEFORE ANYTHING DOWNLOADS.
                    #
                    # It moved here from the top of the Data section because
                    # this is where it matters: it stamps every exported row and
                    # it is the one field the export cannot do without. A NULL
                    # here used to make mutate() add no Experiment_Date column
                    # and the following select() fail with "Column
                    # `Experiment_Date` doesn't exist" - which reads as a data
                    # fault and was an unset input. Requiring it removes that
                    # failure rather than guarding it.
                    #
                    # Sits beside the measurement picker, so the two things the
                    # download depends on are next to the download.
                    conditionalPanel(
                      condition = "output.csv_uploaded",
                      div(style = "width: 150px; flex-shrink: 0;",
                          textInput("experiment_date", "Experiment date",
                                    placeholder = "MM/DD/YYYY", width = "150px"))
                    ),

                    # 5. Upload Settings — far right
                    conditionalPanel(
                      condition = "output.csv_uploaded",
                      div(style = "width: 300px; flex-shrink: 0; margin-left: auto;",
                          fileInput("json_file", "Upload settings JSON", accept = ".json"))
                    )
                ),

                # --- THE EXPERIMENT FOLDER ------------------------------------
                #
                # Load from folder reads the experiment's measurement results
                # files into the upload rows, beside (+) and never instead of
                # an upload; Save to experiment folder writes the export into the
                # experiment's _FluoroMAP Results/_RESULTS - Measurement processing/,
                # beside Download and never instead of it. Both go through
                # Fiji's own server ("0 Main menu/App server.js", THE DOORS).
                # The page does all of it, and R never sees the token:
                #
                #   1. The menu opens this app at ?save=<token>. The token is
                #      read from the address (this frame's or a parent's: the
                #      app runs in shinylive's frame) and taken off the address
                #      bar at once, so it is not left on screen, in a copied
                #      link, or in the history entry.
                #   2. /fluoromap/check trades that LINK token, once, for a
                #      SESSION token, which this script keeps in a variable and
                #      sends from then on: the address is not a secret (it
                #      passed through a command line, and stays in the page's
                #      navigation record), so the token it carried is spent
                #      before anything is saved, and could not have saved. Only
                #      then is save_target sent to R, with the experiment's
                #      name, which puts both buttons up.
                #   3. On a Save press, the page requests the export from the
                #      Download link's own address - the same request a
                #      Download press makes, through the same downloadHandler,
                #      so the folder holds what the zip would - and posts it to
                #      /fluoromap/save with the token, named as the zip is
                #      named (from its Content-Disposition). The server
                #      unpacks it; save_result tells R what happened.
                #   4. On a Load press, /fluoromap/list names the results
                #      files there, which the server picks by name, place and
                #      first line: the older names at the top of the results
                #      folder, and each measurement's own, named on the wire
                #      as "_Measurement - <Name>/_<Name> Results.csv";
                #      /fluoromap/read brings each in by that name. Each comes
                #      in as a file under its own name alone, the part after
                #      the slash, as a file picked by hand would. load_request
                #      gives R the wire names, and R puts each whose file no
                #      row holds yet into an empty row or a new one (load_fill,
                #      sent once the new rows are on the page). Each is then
                #      dropped into its row's own file field, so it uploads,
                #      parses and joins exactly as a file chosen by hand does,
                #      one at a time; load_result tells R what happened.
                #      Files of different kinds never join, so when those
                #      brought in hold more than one (Cells, Nuclei, Other, by
                #      their Object column), a small window asks which kind to
                #      load before load_request, and only that kind goes on.
                #
                # A refusal (403) is any wrong check, and the server says no
                # more than that; the likeliest cause is a FluoroMAP update or
                # a restarted Fiji since this page was opened. The paths and
                # the header are App server.js's: move one, move the other.
                tags$script(HTML("
    (function () {
      var token = null, w = window;
      for (var depth = 0; depth < 4 && w; depth++) {
        try {
          var m = /[?&]save=([0-9a-f]{32})(?:&|$)/.exec(w.location.search);
          if (m) {
            token = m[1];
            w.history.replaceState(w.history.state, '', w.location.pathname + w.location.hash);
            break;
          }
        } catch (e) { }
        if (w.parent === w) break;
        w = w.parent;
      }
      if (!token) return;

      function door(path, body, type) {
        var headers = { 'X-FluoroMAP-Token': token };
        if (type) headers['Content-Type'] = type;
        return fetch(path, { method: 'POST', headers: headers, body: body,
                             credentials: 'omit', cache: 'no-store', redirect: 'error' });
      }

      // What the check found, told to R once Shiny is up: the experiment's
      // name, or that this window cannot save or load. A link refused here was spent
      // or expired (another window, an old address, someone else first), and
      // the operator is told so rather than left without a button.
      var target = null, refused = false, told = false;
      function announce() {
        if (!(window.Shiny && Shiny.shinyapp && Shiny.shinyapp.isConnected())) return;
        if (target !== null) Shiny.setInputValue('save_target', target);
        if (refused && !told) {
          told = true;
          Shiny.setInputValue('save_unavailable', Date.now(), { priority: 'event' });
        }
      }
      $(document).on('shiny:connected', announce);
      door('/fluoromap/check', null, null).then(function (r) {
        return r.ok ? r.json() : null;
      }).then(function (j) {
        token = null;
        if (j && typeof j.token === 'string' && /^[0-9a-f]{32}$/.test(j.token)
              && typeof j.experiment === 'string' && j.experiment !== '') {
          token = j.token;
          target = j.experiment;
        } else {
          refused = true;
        }
        announce();
      }, function () { token = null; refused = true; announce(); });

      // The zip's own name, less .zip: what Download would have called it.
      function zipName(disposition) {
        var n = null, m = /filename\\*=UTF-8''([^;]+)/i.exec(disposition);
        if (m) { try { n = decodeURIComponent(m[1]); } catch (e) { n = null; } }
        if (n === null) { m = /filename=\"([^\"]*)\"/i.exec(disposition); if (m) n = m[1]; }
        return n ? n.replace(/[.]zip$/i, '') : 'FluoroMAP';
      }

      var busy = false;
      function said(ok, text) {
        busy = false;
        var b = document.getElementById('save_to_experiment');
        if (b) {
          b.disabled = false;
          if (b.getAttribute('data-label')) b.textContent = b.getAttribute('data-label');
        }
        Shiny.setInputValue('save_result', { ok: ok, text: text, at: Date.now() },
                            { priority: 'event' });
      }

      $(document).on('click', '#save_to_experiment', function () {
        if (busy) return;
        if (!token) {
          said(false, 'Open Measurement processing again from the FluoroMAP menu, then save.');
          return;
        }
        var a = document.getElementById('download_summary');
        if (!a || !a.getAttribute('href')) { said(false, 'Run the analysis first.'); return; }
        busy = true;
        this.setAttribute('data-label', this.textContent);
        this.disabled = true;
        this.textContent = 'Saving...';
        var name = 'FluoroMAP';
        fetch(a.href, { cache: 'no-store', credentials: 'same-origin' }).then(function (r) {
          if (!r.ok) throw new Error('The export could not be made. Run the analysis again.');
          name = zipName(r.headers.get('content-disposition') || '');
          return r.arrayBuffer();
        }).then(function (buf) {
          var b = new Uint8Array(buf);
          if (b.length < 4 || b[0] !== 0x50 || b[1] !== 0x4b) {
            throw new Error('The export was not a zip. Run the analysis again.');
          }
          return door('/fluoromap/save?name=' + encodeURIComponent(name), buf, 'application/zip')
            .then(null, function () {
              throw new Error('Fiji did not answer. If FluoroMAP is still open, try again, ' +
                              'and if it was closed, use Download instead.');
            });
        }).then(function (r) {
          return r.json().then(null, function () { return {}; }).then(function (j) {
            if (r.status === 403) {
              throw new Error('FluoroMAP did not accept the save. Open Measurement processing ' +
                              'again from the FluoroMAP menu, then save.');
            }
            if (!r.ok) throw new Error(j.error || 'FluoroMAP could not save the export.');
            return j;
          });
        }).then(function (j) {
          said(true, j.experiment + '/' + j.within + '/' + j.folder);
        }, function (e) {
          said(false, e && e.message ? e.message : 'FluoroMAP could not save the export.');
        });
      });

      // --- Load from folder ---
      //
      // Every file is brought in first, and only then are their names handed
      // to R, so no row is made for a file that did not arrive. Kept here by
      // the name the server gave it until R says which row each goes in
      // (load_fill). A file in a measurement's own folder is named on the wire
      // as <folder>/<file>, and comes in as a file named <file> alone, the
      // name its row then shows and its label comes from.
      var loading = false, fetched = {}, loadFrom = '', passedOver = [], leftOut = [];
      function loadSaid(ok, text, loaded, skipped) {
        loading = false;
        fetched = {};
        var b = document.getElementById('load_from_folder');
        if (b) {
          b.disabled = false;
          if (b.getAttribute('data-label')) b.textContent = b.getAttribute('data-label');
        }
        Shiny.setInputValue('load_result', { ok: ok, text: text || '', from: loadFrom,
                                             loaded: loaded || [], skipped: skipped || [],
                                             passed: passedOver, left: leftOut, at: Date.now() },
                            { priority: 'event' });
      }
      function fijiGone() {
        throw new Error('Fiji did not answer. If FluoroMAP is still open, try again, ' +
                        'and if it was closed, upload the files by hand instead.');
      }
      // A refusal, thrown in the server's own words where it gave any.
      function refusal(r) {
        return r.json().then(null, function () { return {}; }).then(function (j) {
          if (r.status === 403) {
            throw new Error('FluoroMAP did not accept the request. Open Measurement processing ' +
                            'again from the FluoroMAP menu, then load.');
          }
          throw new Error(j.error || 'FluoroMAP could not read the results files.');
        });
      }

      // ONE KIND OF SELECTION A LOAD. Files of different
      // kinds never join (joined_sources), so when the files brought in hold
      // more than one, a small window asks which to load: Cells, Nuclei or
      // Other, each a button, one no file holds greyed. A file's kind is its
      // Object column on its first row: Cell, Nucleus, or Other for any other
      // kind recorded. A file recording none (no Object column, blank or
      // Unknown: measured before the column, or cut before the stamp) goes with
      // Cells, as nearly every such file is. Only the kind chosen is loaded,
      // and the rest are named in the load's message (leftOut).
      var NL = String.fromCharCode(10), CR = String.fromCharCode(13);
      var KINDS = [['Cell', 'Cells'], ['Nucleus', 'Nuclei'], ['Other', 'Other']];
      function csvCells(line) {
        var out = [], cur = '', q = false;
        for (var i = 0; i < line.length; i++) {
          var c = line.charAt(i);
          if (q) {
            if (c === '\"' && line.charAt(i + 1) === '\"') { cur += c; i++; }
            else if (c === '\"') q = false;
            else cur += c;
          } else if (c === '\"') q = true;
          else if (c === ',') { out.push(cur); cur = ''; }
          else cur += c;
        }
        out.push(cur);
        return out;
      }
      function kindOf(file) {
        return file.text().then(function (t) {
          var lines = t.split(NL, 2);
          if (lines.length < 2) return 'Cell';
          var at = csvCells(lines[0].split(CR).join('')).indexOf('Object');
          if (at < 0) return 'Cell';
          var v = (csvCells(lines[1].split(CR).join(''))[at] || '').trim();
          if (v === 'Nucleus') return 'Nucleus';
          if (v === '' || v === 'Cell' || v === 'Unknown') return 'Cell';
          return 'Other';
        });
      }
      function askKind(count) {
        return new Promise(function (resolve) {
          var back = document.createElement('div');
          back.style.cssText = 'position:fixed;top:0;left:0;right:0;bottom:0;z-index:1060;' +
            'background:rgba(0,0,0,0.25);display:flex;align-items:center;justify-content:center;';
          var box = document.createElement('div');
          box.style.cssText = 'background:#fff;border-radius:6px;padding:16px 20px;' +
            'box-shadow:0 4px 20px rgba(0,0,0,0.2);text-align:center;';
          var head = document.createElement('div');
          head.textContent = 'Load which results?';
          head.style.cssText = 'font-weight:600;margin-bottom:12px;';
          box.appendChild(head);
          KINDS.forEach(function (k) {
            var b = document.createElement('button');
            b.type = 'button';
            b.className = 'btn btn-outline-primary btn-sm';
            b.style.margin = '0 4px';
            b.textContent = k[1];
            b.disabled = count[k[0]] === 0;
            if (count[k[0]] > 0) b.title = count[k[0]] + (count[k[0]] === 1 ? ' file' : ' files');
            b.addEventListener('click', function () {
              document.body.removeChild(back);
              resolve(k[0]);
            });
            box.appendChild(b);
          });
          back.appendChild(box);
          document.body.appendChild(back);
        });
      }
      function oneKind(names) {
        return Promise.all(names.map(function (n) { return kindOf(fetched[n]); })).then(function (kinds) {
          var count = { Cell: 0, Nucleus: 0, Other: 0 }, held = 0;
          kinds.forEach(function (k) { count[k]++; });
          KINDS.forEach(function (k) { if (count[k[0]] > 0) held++; });
          if (held < 2) return names;
          return askKind(count).then(function (pick) {
            var chosen = [];
            names.forEach(function (n, i) {
              if (kinds[i] === pick) chosen.push(n);
              else leftOut.push(n);
            });
            return chosen;
          });
        });
      }

      $(document).on('click', '#load_from_folder', function () {
        if (loading) return;
        if (!token) {
          loadSaid(false, 'Open Measurement processing again from the FluoroMAP menu, then load.');
          return;
        }
        loading = true;
        fetched = {};
        loadFrom = '';
        passedOver = [];
        leftOut = [];
        this.setAttribute('data-label', this.textContent);
        this.disabled = true;
        this.textContent = 'Loading...';
        var names = [];
        door('/fluoromap/list', null, null).then(function (r) {
          return r.ok ? r.json() : refusal(r);
        }, fijiGone).then(function (j) {
          loadFrom = (j.experiment || '') + '/' + (j.from || '');
          passedOver = j.passed_over || [];
          var files = j.files || [];
          if (files.length === 0) {
            throw new Error('No measurement results files can be loaded from ' + loadFrom + '.' +
                            (passedOver.length ? '' : ' Run a measurement first, or upload a file.'));
          }
          var next = Promise.resolve();
          files.forEach(function (f) {
            next = next.then(function () {
              return door('/fluoromap/read?name=' + encodeURIComponent(f.name), null, null)
                .then(function (r) { return r.ok ? r.blob() : refusal(r); }, fijiGone)
                .then(function (b) {
                  if (b.size !== f.bytes) throw new Error(f.name + ' did not arrive whole. Load again.');
                  fetched[f.name] = new File([b], f.name.split('/').pop(), { type: 'text/csv' });
                  names.push(f.name);
                });
            });
          });
          return next;
        }).then(function () {
          return oneKind(names);
        }).then(function (chosen) {
          Shiny.setInputValue('load_request', { names: chosen, at: Date.now() }, { priority: 'event' });
        }, function (e) {
          loadSaid(false, e && e.message ? e.message : 'FluoroMAP could not read the results files.');
        });
      });

      // ONE FILE INTO ITS ROW'S OWN FILE FIELD, as a file dropped on it: the
      // field is given the file and told it changed, and Shiny uploads it as
      // it uploads any. Resolved when the upload is in (Shiny's own
      // shiny:inputchanged for that field), so the next waits for it. The row
      // may still be on its way onto the page, so it is looked for a while.
      function dropInto(key, file) {
        return new Promise(function (resolve, reject) {
          if (!file) { reject(new Error('A results file was lost on its way to its row. Load again.')); return; }
          var id = 'csv_file_' + key, tries = 0;
          (function attempt() {
            var el = document.getElementById(id);
            if (!el) {
              if (++tries > 50) { reject(new Error('The row for ' + file.name + ' did not appear. Load again.')); return; }
              setTimeout(attempt, 100);
              return;
            }
            var settled = false, timer = null;
            function finish(ev) {
              if (settled || (ev && ev.name !== id)) return;
              settled = true;
              clearTimeout(timer);
              $(document).off('shiny:inputchanged', finish);
              resolve();
            }
            timer = setTimeout(function () {
              if (settled) return;
              settled = true;
              $(document).off('shiny:inputchanged', finish);
              reject(new Error(file.name + ' was not taken in. Remove its row and load again.'));
            }, 300000);
            $(document).on('shiny:inputchanged', finish);
            var dt = new DataTransfer();
            dt.items.add(file);
            el.files = dt.files;
            el.dispatchEvent(new Event('change', { bubbles: true }));
          })();
        });
      }

      // R's answer to load_request: the row for each file it took, and the
      // files it left out because a row holds them already.
      Shiny.addCustomMessageHandler('load_fill', function (m) {
        var fill = (m && m.fill) || [], skipped = (m && m.skipped) || [];
        var done = [], next = Promise.resolve();
        fill.forEach(function (f) {
          next = next.then(function () { return dropInto(f.key, fetched[f.name]); })
                     .then(function () { done.push(f.name); });
        });
        next.then(function () { loadSaid(true, '', done, skipped); }, function (e) {
          loadSaid(false, e && e.message ? e.message : 'A results file could not be put in its row.',
                   done, skipped);
        });
      });
    })();
  ")),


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
                ),

                # ===============================================================
                # BUSY OVERLAY — reading a CSV, and running the analysis
                # ===============================================================
                # Blocks interaction the way the settings-restore overlay does,
                # for the two other operations that take real time.
                #
                # DRIVEN ENTIRELY BY JAVASCRIPT, off Shiny's shiny:busy and
                # shiny:idle events. It cannot be an R output: R is single
                # threaded under webR, so an R-rendered overlay would appear
                # only once the work it is meant to cover had already finished.
                # The same reason the diagnostics panel is painted by JS.
                #
                # Under webR the first plot render has been measured at over two
                # minutes, with no visual feedback at all - long enough that the
                # honest reading of the screen was "it has hung".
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
        // getElementById check is true forever - that suppressed this overlay
        // entirely. Replacing it with offsetParent !== null then broke it the
        // other way: offsetParent is ALWAYS null for a position:fixed element,
        // so the check never fired and this overlay could paint on top of the
        // restore overlay. Measured while testing the settings restore, where
        // the restore overlay was plainly on screen and read as hidden.
        //
        // getClientRects() returns an empty list when the element or any
        // ancestor is display:none, and a rect otherwise, regardless of
        // positioning. It is the test that answers the question actually
        // being asked.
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
      // work has actually STARTED, then that idle has held for a moment.
      // Hiding on the first idle closes the overlay in the gap between the
      // click and the flush it triggers.
      $(document).on('shiny:idle', function () {
        if (!armed || !sawBusy) return;
        clearTimeout(idleT);
        idleT = setTimeout(hide, 700);
      });

      // DELEGATED SELECTORS, because the upload rows do not all exist at page
      // load: rows 2+ are added by insertUI, so a handler bound directly to
      // '#csv_file_s1' at startup would catch only the first row and every row
      // added afterwards would silently show no progress at all.
      $(document).on('change', '#src_container input[type=file]', function () {
        show('Reading CSV...');
      });
      $(document).on('click', '#run_analysis', function () { show('Running analysis...'); });
    })();
  "))

)


# =============================================================================
# SERVER
# =============================================================================
server <- function(input, output, session) {

  # The server's own environment, so the upload-slot helpers below can write
  # PLAIN (non-reactive) values into it - the key counter and the per-slot
  # observer handles. Both must invalidate nothing: minting a key is not a
  # data change, and under webR a reactive costs roughly thirty stack frames
  # where a variable costs none.
  srv_env <- environment()

  # Scope display options to this session; restore on disconnect.
  old_opts <- options(scipen = 999, digits = 2)
  session$onSessionEnded(function() options(old_opts))

  # Diagnostics heartbeat. The browser pings once a second and this echoes
  # back; the panel measures the GAP. Deliberately the cheapest possible
  # observer, so it answers whenever R is able to answer at all and its silence
  # means R is genuinely busy rather than that the reply was expensive.
  observeEvent(input$diag_hb, {
    session$sendCustomMessage("diag_pong", input$diag_hb)
  })

  # ===========================================================================
  # REACTIVE STATE
  # ===========================================================================
  # All mutable state in one place. Each reactiveVal listed with its purpose
  # and which section reads/writes it.
  #
  #   display_order    — raw condition names in render order; set by data
  #                      upload, drag events, Run Analysis, and settings
  #                      restore; read by Condition_Inputs
  #
  #   --- CONDITION STATE: the source of truth for the Organization panel ---
  #   These six hold what the condition inputs mean. The UI renders FROM them
  #   and the inputs write INTO them; nothing downstream reads the browser
  #   inputs directly any more.
  #
  #   THE ANALYSIS READS THESE, NOT `input`, AND THAT IS THE WHOLE POINT.
  #   While conditions_vec(), included_raw_conditions() and build_group_lookup()
  #   read input$cond_name_<c>, input$cond_show_<c>, input$cond_groups and
  #   input$Group_<i>, a settings restore could not run the analysis until every
  #   one of those had been pushed to the browser and echoed back - so it pushed,
  #   then polled four gates for six seconds asking "did you get that yet?", and
  #   gave up if they had not all answered. That machine could only ever succeed
  #   when it had nothing to change. State that R owns cannot fail to arrive, so
  #   a restore is now an assignment and the gates are gone.
  #
  #   cond_display     — named chr: raw condition name -> display name
  #   cond_group       — named int: raw condition name -> group index
  #   cond_include     — named lgl: raw condition name -> show in plot?
  #   cond_order       — chr: display names in drag order (was stored_order)
  #   group_names      — chr: group names, indexed 1..n_groups
  #   n_groups_state   — int: number of analysis groups
  #
  #   ui_resync        — counter; bump it to force the condition UI to
  #                      re-render FROM state. Needed because the panel
  #                      deliberately does not re-render on a rename (that
  #                      would steal focus mid-keystroke), so a restore that
  #                      changes only names or only order invalidates nothing
  #                      and would leave the DOM disagreeing with state - at
  #                      which point the next input event writes the stale DOM
  #                      value back over the restored one.
  #
  #   analysis_complete — TRUE after first Run Analysis; gates post-analysis
  #                      UI (summary, plot, downloads). The outlier test and
  #                      math configure the run, so they are offered from
  #                      upload rather than gated on it
  #   plot_trigger     — counter incremented by Run Analysis; gates all
  #                      analysis reactives; analyzed_data() gates on it
  #                      with req(plot_trigger() > 0) rather than being an
  #                      eventReactive, which missed the first event whenever
  #                      nothing was subscribed to it
  #   math_ops         — list of math operation rows, each
  #                      list(within, type, operand1, operand2,
  #                      ref_scope). Source of
  #                      truth for the same reason the condition state is:
  #                      math_ui rendered from isolate(input$op_cond2_i), so
  #                      the final analysis re-render discarded whatever a
  #                      restore had pushed. n_ops() is its length.
  #   meas_renames     - list of measurement rename rows, each
  #                      list(from, to): the original column name and the
  #                      name typed for it. Source of truth for the same
  #                      reason as math_ops; n_renames() is its length. See
  #                      resolve_measurement_renames()
  #   pending_settings — parsed JSON from a loaded settings file; consumed
  #                      by the settings restoration pipeline, then cleared
  #   restore_step     — tracks settings restoration phase:
  #                      "idle" → "propagating" → "phase2_apply" → "done"
  #                             → "idle"
  #                      No gates and no polling remain: everything restored is
  #                      either state R owns, or a static input nothing waits on.
  #   outlier_expanded — TRUE when outlier test panel is visible
  #   outlier_fence    — "disabled" | "inner" | "outer". THE ANALYSIS CHAIN
  #                      DEPENDS ON THIS, NOT ON input$outlier_cutoff. See the
  #                      OUTLIER TEST section for why the input cannot serve.
  #   outlier_mode     - "raw" | "post_math", the outlier test's Within. State
  #                      rather than an input so a settings file can restore
  #                      it; input$outlier_within has one reader
  #   last_run_inputs  - run_inputs() as they stood when the last run started.
  #                      NULL before any run, and cleared by a new upload
  #   run_stale        - TRUE when the display no longer matches what a run
  #                      would now produce. Written by ONE observer; drives the
  #                      Run Analysis note and the grayed Download
  # ---------------------------------------------------------------------------
  # --- Upload management -----------------------------------------------------
  #
  #   slot_keys   — ORDERED stable keys, one per upload row. Position in this
  #                 vector is the visible "File n" and the order the joined
  #                 columns appear in; the key itself is only ever a widget id.
  #   file_store  — per-slot parse RECORDS (the list read_source() returns),
  #                 keyed by STABLE KEY, not by position, which changes under
  #                 them. A rejected file and an empty slot are the same state:
  #                 both are simply absent, and that is what the row's status
  #                 line reads.
  #
  # File data is decoupled from slot count: file_store is only written when a
  # file is actually uploaded, so adding an empty row with (+) does not
  # invalidate the data chain.
  slot_keys            <- reactiveVal(FIRST_SLOT_KEY)
  file_store           <- reactiveVal(list())

  # Monotonic counter behind the keys, and the per-slot observer handles. PLAIN
  # values in srv_env, not reactiveVals - see the comment on srv_env above.
  srv_env$slot_seq       <- 1L
  srv_env$slot_observers <- list()

  display_order        <- reactiveVal(NULL)

  cond_display         <- reactiveVal(NULL)
  cond_group           <- reactiveVal(NULL)
  cond_include         <- reactiveVal(NULL)
  cond_order           <- reactiveVal(NULL)
  # Drag order for the GROUP axis. Holds display names, exactly as cond_order
  # does, so renaming a group invalidates it the same way and it needs the same
  # reconciliation - see effective_group_levels().
  group_order          <- reactiveVal(NULL)
  group_names          <- reactiveVal(NULL)
  n_groups_state       <- reactiveVal(1L)
  ui_resync            <- reactiveVal(0L)

  math_ops             <- reactiveVal(list())
  meas_renames         <- reactiveVal(list())

  analysis_complete    <- reactiveVal(FALSE)
  plot_trigger         <- reactiveVal(0)
  pending_settings     <- reactiveVal(NULL)
  restore_step         <- reactiveVal("idle")
  outlier_expanded     <- reactiveVal(FALSE)
  outlier_fence        <- reactiveVal("disabled")
  outlier_mode         <- reactiveVal(OUTLIER_WITHIN_DEFAULT)
  last_run_inputs      <- reactiveVal(NULL)
  # The math rows the last run was asked for. The pipeline recomputes for a new
  # measurement or fence too, and then has to use these, not the rows as they
  # stand: rows edited and put back left the plot and every file on the edited
  # ones, with nothing marked out of date.
  last_run_math        <- reactiveVal(list())
  run_stale            <- reactiveVal(FALSE)

  # LAYER VISIBILITY IS SERVER STATE. THE CHECKBOX IS A VIEW OF IT.
  #
  # Everything that draws reads plot_layers; nothing that draws reads
  # input$include_violin. updateCheckboxInput() is still called, but only to
  # make the tick LOOK right — if that message is late, or arrives at a browser
  # whose R process has stalled, the FIGURE IS STILL CORRECT.
  #
  # WHAT THIS REPLACES, AND WHY. The old design pushed the checkbox and let the
  # plot read the input back, so the figure depended on a three-hop round trip:
  # browser -> R -> browser -> R. It also rendered once in the MIDDLE of that
  # trip, in a state inconsistent by construction. Any platform where that
  # middle draw is slow or fatal loses the correction, because the correcting
  # message is still queued inside the process that stalled. See the Shiny
  # rulebook, "Pushing a value to the browser and reading it back" and the
  # worker-stack entry under webR.
  #
  # A reactiveValues rather than a reactiveVal so this stays byte-comparable
  # with the Multi-replicate analysis app, which carries two layers in the
  # same container.
  plot_layers <- reactiveValues(
    violin = PLOT_DEFAULTS$include_violin
  )

  # Shadow of the plot type the layer was last reconciled against. A PLAIN
  # value, not a reactiveVal: it must invalidate nothing, and under webR a
  # reactive costs roughly thirty stack frames where a variable costs none.
  seen_plot_type <- PLOT_DEFAULTS$plot_type

  # Row count, derived. Reading this rather than math_ops() gives a dependency
  # on how MANY operations there are without one on what they SAY — which is
  # what lets math_ui rebuild when a row is added and stay put while a
  # dropdown changes.
  n_ops <- reactive({ length(math_ops()) })
  # The same, for the rename rows and rename_ui.
  n_renames <- reactive({ length(meas_renames()) })

  MATH_OP_DEFAULT <- list(within = "Conditions", type = "Divide",
                          operand1 = "All", operand2 = "All",
                          ref_scope = "pooled")


  # ===========================================================================
  # UI VISIBILITY FLAGS
  # ===========================================================================
  # conditionalPanel reads these via JS; suspendWhenHidden = FALSE is required
  # because these outputs have no visible UI slot.
  #
  # csv_uploaded READS STATE, NOT THE INPUT. `!is.null(input$csv_file)`
  # cannot survive several rows: Shiny never
  # clears an input's server-side value, so a removed row's fileInput still
  # reads as populated and the whole post-upload UI would stay open over no
  # data at all.
  output$csv_uploaded <- reactive({ length(loaded_sources()) > 0 })
  outputOptions(output, "csv_uploaded", suspendWhenHidden = FALSE)

  output$analysis_done <- reactive({ analysis_complete() })
  outputOptions(output, "analysis_done", suspendWhenHidden = FALSE)

  # Drives the per-row remove buttons: on every row while there are two or
  # more, and on the last one only while it holds a file, which its (-) then
  # takes out (rm_src_click). An empty last row has nothing to remove.
  output$can_remove_src <- reactive({
    keys <- slot_keys()
    length(keys) > 1 || (length(keys) == 1 && !is.null(file_store()[[keys]]))
  })
  outputOptions(output, "can_remove_src", suspendWhenHidden = FALSE)

  output$restore_active <- reactive({
    restore_step() %in% c("propagating", "phase2_apply")
  })
  outputOptions(output, "restore_active", suspendWhenHidden = FALSE)


  # ===========================================================================
  # DATA PIPELINE: Upload rows -> per-file parse -> per-cell join
  # ===========================================================================
  # A row is added with (+) and removed with its OWN (-) button. Rows are put
  # into the DOM with insertUI and taken out with removeUI, never rebuilt by a
  # renderUI: a renderUI would recreate every fileInput on every change, and a
  # recreated fileInput loses the filename it is displaying.
  #
  # IDENTITY AND POSITION ARE DIFFERENT THINGS HERE, and separating them is
  # what makes removing a file from the middle safe.
  #
  #   identity  a stable key ("s3"), minted once, never reused, never moved.
  #             Every widget id in the row is built from it.
  #   position  where the key sits in slot_keys(). THIS is the visible
  #             "File n" and the order the joined columns appear in.
  #
  # Each slot gets a file-watch observer whose handle is stored in
  # slot_observers. On removal the observer is destroyed, or it goes on writing
  # into file_store for a row that is no longer on screen.
  #
  # The chain is:
  #   file_store -> joined_sources -> tidy_data -> Measurements
  # which is the same depth the single-file chain had (file_store and
  # joined_sources stand where raw_data stood). Depth in the reactive graph is
  # a runtime cost here, not a style preference - a chain seven deep evaluated
  # with no data overflowed the WebAssembly worker's stack and killed R
  # outright on macOS - so the parsing and joining are PLAIN FUNCTIONS at file
  # scope called from one reactive, rather than a reactive per stage.
  # ===========================================================================

  # --- Slot lifecycle --------------------------------------------------------

  # Wires up one row's server side: its label, its status line, and the
  # observer that ingests whatever is dropped into its fileInput. Called once
  # per key, for the static first row at session start and for every row added
  # after. The outputs are created BEFORE the row is inserted into the DOM,
  # which is fine - Shiny binds them when the element arrives.
  make_slot_server <- function(key) {
    local({
      k   <- key
      fid <- paste0("csv_file_", k)

      # The label is an output, not static text, so a removal renumbers every
      # row below it with no JS and no relabelling pass.
      output[[paste0("src_label_", k)]] <- renderUI({
        pos <- match(k, slot_keys())
        if (is.na(pos)) return(NULL)
        tags$span(paste0("File ", pos))
      })

      output[[paste0("src_status_", k)]] <- renderUI({ slot_status_ui(k) })

      # The name on display, which is what the click-to-edit cell shows. It is
      # the SAME string the join uses to qualify this file's columns and the
      # same one the status banner names, so what is on the row and what is in
      # a column heading can never disagree.
      output[[paste0("src_name_text_", k)]] <- renderUI({
        lab <- label_for_key(k)
        # THE PENCIL IS PART OF THE AFFORDANCE, not decoration. A dashed
        # underline on hover only tells somebody the text is editable once
        # they have already put the pointer on it, which is too late to be
        # what makes them try. The pencil says so at rest.
        pencil <- tags$span(class = "src-name-pencil", HTML("&#9998;"))
        # THE LABEL CARRIES ITS OWN CLASS so the editor can seed itself from
        # the name alone. Reading the whole cell's
        # text() would sweep the pencil glyph into the field.
        if (is.null(lab)) {
          return(tagList(
            tags$span(class = "src-name-label src-name-empty", "unnamed"),
            pencil))
        }
        tagList(
          tags$span(class = "src-name-label",
                    title = paste0("Click to rename “", lab, "”"), lab),
          pencil)
      })

      # ONE DEPENDENCY: the file. It used to depend on the row's source radio
      # as well, so that flipping it re-read the file under the other parser.
      # read_source() now settles the format itself, so there is nothing to
      # flip and nothing to re-read.
      obs <- observe({
        fi <- input[[fid]]
        if (is.null(fi)) return()
        # No file may end the session, whatever it holds
        rec <- tryCatch(read_source(fi$datapath, fi$name), error = function(e) {
          list(ok = FALSE, err = "could not be read", source = NA_character_, name = fi$name)
        })
        current <- isolate(file_store())
        # A file in the place of one already read may be another experiment's
        if (isTRUE(current[[k]]$ok)) forget_date("a file was replaced")
        current[[k]] <- rec
        file_store(current)
      })

      srv_env$slot_observers[[k]] <- obs
    })
  }

  # THE DATE BELONGS TO THE FILES IT WAS TYPED FOR. Left standing over another
  # experiment's files, it would name and stamp the new Replicate Data with the
  # old day, and Download would already be open. Conditions left out stay out
  # when the names match, so they are named too.
  forget_date <- function(why) {
    if (!is.null(isolate(pending_settings()))) return(invisible())
    if (!nzchar(trimws(isolate(input$experiment_date) %||% ""))) return(invisible())
    updateTextInput(session, "experiment_date", value = "")
    inc  <- isolate(cond_include())
    gone <- names(inc)[!vapply(inc, isTRUE, logical(1))]
    showNotification(
      paste0("The experiment date was cleared because ", why, ". Enter it again",
             if (length(gone) > 0) paste0(". Still left out: ", paste(gone, collapse = ", "))),
      type = "message", duration = 10)
  }

  # Mint a key, wire it up, and put the row on screen. Returns the key.
  add_slot <- function() {
    srv_env$slot_seq <- srv_env$slot_seq + 1L
    key <- paste0("s", srv_env$slot_seq)
    make_slot_server(key)
    # The seed only has to be right at the moment of insertion; the renderUI
    # takes over on the next flush and owns it from then on.
    insertUI(selector = "#src_container", where = "beforeEnd",
             ui = src_slot_row(key, pos = length(slot_keys()) + 1L))
    key
  }

  # Take a row off screen and kill its observer. Does NOT touch slot_keys or
  # file_store - the callers differ in what they want done with the data.
  teardown_slot <- function(key) {
    removeUI(selector = paste0("#src_slot_", key))
    if (!is.null(srv_env$slot_observers[[key]])) {
      srv_env$slot_observers[[key]]$destroy()
      srv_env$slot_observers[[key]] <- NULL
    }
  }

  # The first row is already in the static UI; it still needs its server side.
  make_slot_server(FIRST_SLOT_KEY)

  observeEvent(input$add_src, {
    slot_keys(c(slot_keys(), add_slot()))
  })

  # --- Remove ONE file, wherever it sits -------------------------------------
  #
  # The id arrives from the delegated click handler as the row's STABLE KEY,
  # not its position, so this acts on the row the operator clicked even if rows
  # above it were added or removed since the page was drawn.
  observeEvent(input$rm_src_click, {
    key  <- as.character(input$rm_src_click)
    keys <- slot_keys()
    pos  <- match(key, keys)

    # A click on a row that is already gone, or on the last one standing
    # while it holds nothing.
    if (is.na(pos)) return()
    if (length(keys) <= 1 && is.null(file_store()[[key]])) return()

    teardown_slot(key)

    # file_store is keyed by the STABLE key, so the removed slot's entry comes
    # out and nothing else has to move.
    fs <- file_store()
    if (key %in% names(fs)) {
      fs[[key]] <- NULL
      file_store(fs)
    }

    # THE LAST ROW IS REPLACED BY AN EMPTY ONE, not left out: the page always
    # has a row to upload into. A fileInput cannot be emptied from R, so the
    # row holding the file goes and a new one, with a new key, takes its
    # place; it is File 1, so the list is emptied before the row is made.
    if (length(keys) <= 1) {
      forget_date("no files are loaded")
      slot_keys(character(0))
      slot_keys(add_slot())
    } else {
      slot_keys(keys[-pos])
    }
  })

  # --- Load from folder -------------------------------------------------------
  #
  # The page has brought in the experiment's results files (THE EXPERIMENT
  # FOLDER script) and asks which row each goes in. A file a row holds already,
  # by name, is left out, so pressing Load twice, or after uploading one of the
  # files by hand, adds nothing twice; a row's (-) takes one out to load it
  # again. The rest go into the rows that hold nothing yet, first to last, then
  # into new rows, in the order the server listed them.
  #
  # ASKED BY THE SERVER'S NAME, HELD BY THE FILE'S. The page asks for each file
  # by the name the server gave it, which for a measurement's own folder is
  # "_Measurement - <Name>/_<Name> Results.csv", and drops it into its row as
  # a file named "_<Name> Results.csv" alone. A row holds a file by that name,
  # however it came, so a request is matched on its basename(); the server's
  # name is what load_fill hands back, since that is how the page keeps it.
  #
  # THE PAGE IS TOLD ONCE THE NEW ROWS ARE ON IT. insertUI sends a row when
  # the flush ends (session$onFlushed), and an onFlushed callback registered
  # after it runs after it, so load_fill never names a row the page has not
  # been sent.
  observeEvent(input$load_request, {
    asked <- as.character(unlist(input$load_request$names %||% list()))
    asked <- unique(asked[!is.na(asked) & nzchar(asked)])
    keys <- slot_keys()
    fs   <- file_store()
    held <- unlist(lapply(keys, function(k) {
      c(fs[[k]]$name, input[[paste0("csv_file_", k)]]$name)
    }))
    in_row  <- basename(asked) %in% held
    skipped <- asked[in_row]
    empty <- keys[vapply(keys, function(k) {
      is.null(fs[[k]]) && is.null(input[[paste0("csv_file_", k)]])
    }, logical(1))]

    fill <- list()
    for (nm in asked[!in_row]) {
      if (length(empty) > 0) {
        k <- empty[1]
        empty <- empty[-1]
      } else {
        k <- add_slot()
        slot_keys(c(slot_keys(), k))
      }
      fill[[length(fill) + 1L]] <- list(key = k, name = nm)
    }
    session$onFlushed(function() {
      session$sendCustomMessage("load_fill", list(fill = fill, skipped = as.list(skipped)))
    }, once = TRUE)
  })

  # What Load from folder did, as the page reports it once every file is in
  # its row: what came in, from where, what was in a row already, and each
  # results file the server found but passed over, with why (not FluoroMAP's
  # first line, empty, too large, not a plain file or folder, or held by
  # another program). How each file parsed is its own row's status line. What
  # came in, and what was in a row, are named as their rows show them, by the
  # file's own name; what was passed over keeps its folder, so it can be found.
  observeEvent(input$load_result, {
    r       <- input$load_result
    from    <- as.character(r$from %||% "")[1]
    text    <- as.character(r$text %||% "")[1]
    loaded  <- basename(as.character(unlist(r$loaded %||% list())))
    skipped <- basename(as.character(unlist(r$skipped %||% list())))
    passed  <- r$passed %||% list()
    said <- character(0)
    if (length(loaded) > 0) {
      said <- c(said, paste0("Loaded ", length(loaded), " results file",
                             if (length(loaded) != 1) "s", " from ", from, ": ",
                             paste(loaded, collapse = ", "), "."))
    }
    if (length(skipped) > 0) {
      one <- length(skipped) == 1
      said <- c(said, paste0(paste(skipped, collapse = ", "),
                             if (one) " is" else " are", " already loaded."))
    }
    for (p in passed) {
      nm  <- as.character(p$name %||% "")[1]
      why <- as.character(p$why %||% "")[1]
      if (nzchar(nm) && nzchar(why)) said <- c(said, paste0(nm, " was not loaded, because ", why, "."))
    }
    # The files of the kinds not chosen in the page's window (ONE KIND OF
    # SELECTION A LOAD), by their own names
    left <- basename(as.character(unlist(r$left %||% list())))
    if (length(left) > 0) {
      one <- length(left) == 1
      said <- c(said, paste0(paste(left, collapse = ", "), " measured another kind of ",
                             "selection, so ", if (one) "it was" else "they were",
                             " not loaded."))
    }
    if (isTRUE(r$ok)) {
      if (length(said) == 0) said <- "Nothing was loaded."
      showNotification(paste(said, collapse = " "), type = "message", duration = 12)
    } else {
      showNotification(paste(c(paste0("Not loaded. ", text), said), collapse = " "),
                       type = "error", duration = 15)
    }
  })

  # --- The loaded set, in row order ------------------------------------------

  # Every row that holds a SUCCESSFULLY PARSED file, in the order the rows are
  # on screen. Rejected files and empty rows are both absent, which is what
  # makes "no entry in file_store" and "this file was rejected" the same state
  # the status line reads.
  loaded_sources <- reactive({
    fs <- file_store()
    recs <- lapply(slot_keys(), function(k) {
      r <- fs[[k]]
      if (is.null(r) || !isTRUE(r$ok)) return(NULL)
      r$key <- k
      r
    })
    recs[!vapply(recs, is.null, logical(1))]
  })

  # TRUE when the upload set is exactly one Source data file, which stands in
  # for the whole set it was written from. The settings restore reads this to
  # compare it with the saved merge rather than with the saved files. A PLAIN
  # FUNCTION, for the reason label_for_key() below gives.
  loaded_is_source_data <- function() {
    recs <- loaded_sources()
    length(recs) == 1L && identical(recs[[1]]$source, "source_data")
  }

  # The label each loaded file's columns are qualified with on a collision.
  #
  # Three sources of truth, in order: what the operator typed, what a settings
  # restore asked for, and the filename. Duplicates are suffixed last, so two
  # sources can never collapse into one column.
  #
  # THE RESTORE OVERRIDE IS STATE R OWNS, not a value read back out of the
  # browser. updateTextInput changes the BROWSER; R's copy of the input does
  # not catch up until the browser echoes it back, and on a field bound to
  # blur there is no guarantee it ever does. Recording the intent here at the
  # moment it is pushed means the column names are right whether the echo
  # arrives or not.
  label_override <- reactiveVal(list())

  # What a settings restore asked the scatter's two axes to be, recorded at the
  # moment it was pushed. NULL means nothing has been restored this session.
  #
  # SAME REASON AS label_override ABOVE. The pickers are rendered by a renderUI,
  # so a value pushed at them with updateSelectInput can be read back stale, or
  # lost entirely if the renderUI rebuilds before the browser echoes. State R
  # already owns cannot be lost that way.
  scatter_axis_override <- reactiveVal(NULL)

  source_labels <- reactive({
    recs <- loaded_sources()
    if (length(recs) == 0) return(character(0))
    ov <- label_override()
    labs <- vapply(recs, function(r) {
      typed <- trimws(input[[paste0("src_name_", r$key)]] %||% "")
      if (nzchar(typed)) return(typed)
      restored <- trimws(pick(ov, r$key, "") %||% "")
      if (nzchar(restored)) return(restored)
      source_label_from_name(r$name)
    }, character(1))
    dedupe_labels(labs)
  })

  # The label a given row currently carries, or NULL if that row holds no
  # parsed file. A PLAIN FUNCTION reading two reactives, not a third reactive
  # of its own: it is called once per row renderer, and under webR a reactive
  # costs roughly thirty stack frames where a call costs one.
  label_for_key <- function(key) {
    recs <- loaded_sources()
    if (length(recs) == 0) return(NULL)
    i <- match(key, vapply(recs, function(r) as.character(r$key), character(1)))
    if (is.na(i)) NULL else source_labels()[i]
  }

  # --- The join --------------------------------------------------------------
  #
  # ONE REACTIVE, doing pivot -> namespace -> join, and returning the frame
  # alongside everything the status line needs to explain it. Splitting these
  # into a reactive each would add three levels to a graph whose depth has
  # already killed R once in this app.
  #
  # Returns a list, ALWAYS - never NULL - so callers can read $err without a
  # second guard:
  #   ok      TRUE when $data holds a joined frame
  #   data    one row per cell, or NULL
  #   err     why not, for the status line
  #   labels / counts   per-file names and cell counts, in row order
  #   n_common          rows in the join
  #   key               the columns actually joined on
  joined_sources <- reactive({
    recs <- loaded_sources()
    labs <- source_labels()
    n    <- length(recs)

    if (n == 0) {
      return(list(ok = FALSE, data = NULL, err = NULL, labels = character(0),
                  counts = integer(0), n_common = 0L, key = character(0)))
    }

    counts <- vapply(recs, function(r) as.integer(r$n_cells), integer(1))

    # THE OBJECT IS A HARD MISMATCH, NOT A LOW OVERLAP. Files whose selections
    # are different kinds - cells in one, nuclei in the other - did not measure
    # the same things, and the join would pair them by selection number with no
    # error. A file that does not record its object (CellProfiler output, a
    # file measured before the column existed, Unknown) is not a disagreement;
    # the overlap line says it was not checked.
    objs <- unique(stats::na.omit(vapply(recs, function(r) as.character(r$object),
                                         character(1))))
    if (length(objs) > 1) {
      return(list(ok = FALSE, data = NULL,
                  err = paste0("these files measured different kinds of ",
                               "selection (", paste(objs, collapse = " and "),
                               "), so they cannot be matched"),
                  labels = labs, counts = counts, n_common = 0L,
                  key = character(0)))
    }

    # THE SELECTION SET IS A HARD MISMATCH TOO, for the same reason: numbers
    # restart with every segmentation, so an experiment segmented again beside
    # a CSV from its earlier set overlaps in full, and the join would pair
    # unrelated selections with no error. A file recording none is not a
    # disagreement; the overlap line says it was not checked.
    set_err <- selection_set_fault(
      vapply(recs, function(r) as.character(r$selection_set), character(1)), labs)
    if (!is.null(set_err)) {
      return(list(ok = FALSE, data = NULL, err = set_err,
                  labels = labs, counts = counts, n_common = 0L,
                  key = character(0)))
    }

    wides <- lapply(recs, function(r) pivot_source(r$long, r$base_measures))
    wides <- namespace_sources(wides, labs)

    key <- join_key_for(wides)
    if (length(key) == 0) {
      return(list(ok = FALSE, data = NULL,
                  err = "these files share no selection identifiers",
                  labels = labs, counts = counts, n_common = 0L,
                  key = character(0)))
    }

    dat <- Reduce(function(a, b) inner_join(a, b, by = key), wides)

    if (nrow(dat) == 0) {
      return(list(ok = FALSE, data = NULL,
                  err = paste0("these files share no selections, so they are ",
                               "probably from different experiments"),
                  labels = labs, counts = counts, n_common = 0L, key = key))
    }

    list(ok = TRUE, data = dat, err = NULL, labels = labs, counts = counts,
         n_common = nrow(dat), key = key)
  })

  # --- The app's internal frame ----------------------------------------------
  #
  # ONE ROW PER CELL: Condition, ROIType (ImageJ sets only), Image, CellNumber,
  # and one column per measurement, already qualified by the channel, the
  # sub-region and - on a collision - the source file.
  #
  # THIS IS WIDE WHERE IT USED TO BE LONG. Channel and Measurement are folded
  # into the column names by pivot_source() before the join rather than by
  # analyzed_data() after it, because they are per-FILE dimensions: a file that
  # measured channel 3 and a file that measured channels 1 and 2 have no
  # common channel axis to pivot on afterwards. analyzed_data() therefore no
  # longer pivots; it maps conditions to groups and sets factor levels.
  tidy_data <- reactive({
    j <- joined_sources()
    req(j$ok)
    j$data
  })

  # What the loaded set's selections are: the one OBJECT_COL value its files
  # record, or NA when none records one (CellProfiler output only) or they
  # disagree, which the join refuses. A PLAIN FUNCTION reading loaded_sources(),
  # for the stack-depth reason label_for_key() gives.
  set_object <- function() {
    recs <- loaded_sources()
    objs <- unique(stats::na.omit(vapply(recs, function(r) as.character(r$object),
                                         character(1))))
    if (length(objs) == 1L) objs else NA_character_
  }

  # The one selection set the loaded files record, or NA when none records one
  # or they disagree, which the join refuses. Plain, as set_object() is.
  set_selection_set <- function() {
    recs <- loaded_sources()
    sets <- unique(stats::na.omit(vapply(recs, function(r) as.character(r$selection_set),
                                         character(1))))
    if (length(sets) == 1L) sets else NA_character_
  }

  # The noun after an n count: what the operator typed, or - left blank - the
  # set's own ("cells", "nuclei"; nothing for any other kind).
  n_unit <- function(typed) {
    t <- trimws(typed %||% "")
    if (nzchar(t)) t else object_n_unit(set_object())
  }

  # THE FIELD SHOWS WHAT BLANK MEANS. Only the placeholder is pushed, never the
  # value, so nothing is echoed back and the operator's text is never touched.
  observe({
    unit <- object_n_unit(set_object())
    updateTextInput(session, "n_count_descriptor",
                    placeholder = if (nzchar(unit)) unit else "e.g. nuclei")
  })

  # --- Measurement names -----------------------------------------------------
  #
  # READ OFF THE ACTUAL COLUMNS, NOT REBUILT FROM THE DIMENSIONS.
  #
  # Constructing these twice - once by measurement_colname() for the
  # dropdown and once by a names_glue in analyzed_data() for the columns - would need
  # a comment warning that the two MUST agree exactly, because a dropdown
  # naming a column that does not exist matches nothing, silently. Now that the
  # pivot happens before this point, the names can simply be read, and the two
  # cannot disagree.
  Measurements <- reactive({
    req(tidy_data())
    setdiff(names(tidy_data()), CELL_KEY_FULL)
  })

  # Kept as its own name because roughly twenty call sites read it. With the
  # pivot moved upstream the qualified and unqualified lists are the same list.
  effective_measurements <- reactive({ Measurements() })

  # The rename rows resolved against the columns present. See
  # resolve_measurement_renames(). A PLAIN FUNCTION, like condition_mapping():
  # called from a render or an observer, its reads register there, at one stack
  # frame rather than the ~30 a reactive costs in the webR worker. With no
  # joinable data there are no measurements and nothing is renamed.
  meas_resolution <- function() {
    ms <- tryCatch(Measurements(), error = function(e) character(0))
    resolve_measurement_renames(ms, meas_renames())
  }

  # Original measurement names -> the names shown for them. Everything that
  # shows or writes a measurement name goes through this; everything that
  # selects a column keeps the original.
  meas_label <- function(x) shown_measurement(x, meas_resolution()$shown)

  # The channels and sub-regions present ACROSS THE WHOLE SET, unioned. Nothing
  # in the analysis reads these - the pivot does not happen here -
  # but the settings file records them and its restore warns when they change,
  # which is still worth knowing.
  detected_channels <- reactive({
    recs <- loaded_sources()
    req(length(recs) > 0)
    numeric_sort(unique(unlist(lapply(recs, function(r) r$channels))))
  })

  detected_measurements <- reactive({
    recs <- loaded_sources()
    req(length(recs) > 0)
    numeric_sort(unique(unlist(lapply(recs, function(r) r$sub_regions))))
  })

  # --- Status lines ----------------------------------------------------------

  status_span <- function(color, text) {
    tags$span(style = paste0("color: ", color, "; font-size: 0.85em;"), text)
  }

  # The whole status line for one upload row, chosen by what the slot holds.
  slot_status_ui <- function(key) {
    if (is.na(match(key, slot_keys()))) return(NULL)   # row is on its way out

    rec <- file_store()[[key]]
    if (is.null(rec)) return(status_span("#999", "awaiting upload"))
    if (!isTRUE(rec$ok)) {
      return(status_span("#d9534f", paste0("✗ ", rec$err %||% "could not parse file")))
    }

    # THE DETECTED FORMAT IS REPORTED HERE because it is not set
    # anywhere. With no radio the operator has no other view of which
    # parser ran, and that is worth seeing - it is the one fact about the file
    # the app worked out for itself rather than read off the page.
    nc  <- length(rec$conditions)
    fmt <- switch(rec$source,
                  cellprofiler = "CellProfiler",
                  source_data  = "Source data",
                  "ImageJ")
    status_span("#5cb85c", paste0(
      "✓ ", fmt, " · ",
      rec$n_cells, " ", object_noun(rec$object, rec$n_cells),
      ", ", nc, " condition", if (nc != 1) "s" else "",
      # A column that is not numbers is no measurement (read_source())
      if (length(rec$left_out) > 0) {
        one <- length(rec$left_out) == 1
        paste0(". ", paste(rec$left_out, collapse = ", "),
               if (one) " holds" else " hold", " text, so ",
               if (one) "it was" else "they were", " left out")
      }
    ))
  }

  # The files of the set that record no kind, named, when others do; NULL
  # otherwise. `labels` is the join's, in loaded_sources() order. A PLAIN
  # FUNCTION, called from join_status only.
  unchecked_note <- function(labels) {
    objs <- vapply(loaded_sources(), function(r) as.character(r$object), character(1))
    if (length(objs) != length(labels)) return(NULL)
    none <- is.na(objs)
    if (!any(none) || all(none)) return(NULL)
    tags$div(style = "color: #666; margin-top: 3px;",
             paste0(paste(labels[none], collapse = ", "),
                    if (sum(none) == 1) " does not say what its selections are, so it was"
                    else " do not say what their selections are, so they were",
                    " not checked against the others (", object_noun(set_object(), 2),
                    ")"))
  }

  # The files of the set that record no selection set when others do, named;
  # NULL otherwise. A PLAIN FUNCTION, called from join_status only.
  set_unchecked_note <- function(labels) {
    sets <- vapply(loaded_sources(), function(r) as.character(r$selection_set), character(1))
    if (length(sets) != length(labels)) return(NULL)
    none <- set_unchecked_labels(sets, labels)
    if (length(none) == 0L) return(NULL)
    tags$div(style = "color: #666; margin-top: 3px;",
             paste0(paste(none, collapse = ", "),
                    if (length(none) == 1L) " does not say which selection set it measured, so it was"
                    else " do not say which selection set they measured, so they were",
                    " not checked against the others"))
  }

  # The files of the set whose conditions or images look converted by a
  # spreadsheet, each against the others (spreadsheet_converted(), shared
  # block), as amber lines for the merge status; NULL when none. Said beside
  # the refusal too, since a re-saved file usually shares no selection with the
  # rest and is then refused as "different experiments". A PLAIN FUNCTION,
  # called from join_status only.
  converted_note <- function(labels) {
    recs <- loaded_sources()
    if (length(recs) < 2 || length(recs) != length(labels)) return(NULL)
    cols <- list(Condition = c("condition", "conditions"),
                 Image     = c("image", "images"))
    lines <- character(0)
    for (i in seq_along(recs)) {
      said <- character(0)
      for (col in names(cols)) {
        mine   <- recs[[i]]$long[[col]]
        others <- unlist(lapply(recs[-i], function(r) r$long[[col]]))
        said <- c(said, spreadsheet_converted_text(
          spreadsheet_converted(mine, others), cols[[col]]))
      }
      if (length(said) > 0) {
        lines <- c(lines, paste0(labels[i], ": ", paste(said, collapse = ", and "), "."))
      }
    }
    if (length(lines) == 0) return(NULL)
    tags$div(style = "color: #8a6d3b; margin-top: 3px;",
             lapply(lines, tags$div),
             tags$div(paste0("A results file opened and saved again in a ",
                             "spreadsheet loses names like these. Load the ",
                             "file FluoroMAP wrote.")))
  }

  # The caption beside (+), always shown. It says what the merge DOES and what
  # it needs in one sentence - stating only the constraint
  # ("only measurements of the same cells can be merged"), which warns somebody
  # off without telling them what they are being offered.
  output$add_src_hint <- renderUI({
    tags$span(style = "font-size: 0.85em; color: #666;",
              "You can add more measurements of the same selections")
  })

  # LOAD FROM FOLDER, beside (+), only in a window the FluoroMAP menu opened:
  # save_target() is the same accepted token Save to experiment folder uses. The page's
  # own script does the loading (THE EXPERIMENT FOLDER).
  output$load_src_ui <- renderUI({
    target <- save_target()
    if (is.null(target)) return(NULL)
    tags$button(
      id = "load_from_folder", type = "button", class = "btn btn-sm",
      style = "background-color: #2c3e50; border-color: #2c3e50; color: #fff;",
      title = paste0("Loads every results file FluoroMAP wrote for ", target),
      "Load from folder")
  })

  # --- Overlap reporting -----------------------------------------------------
  #
  # THE ONE THING A PER-ROW STATUS CANNOT SAY. Routines skip cells
  # independently and by design, so the sets differ on nearly every real run
  # and the interesting number is how many cells survived the join, next to
  # what each file brought to it.
  output$join_status <- renderUI({
    j <- joined_sources()
    n <- length(j$labels)

    if (n == 0) return(NULL)

    if (!is.null(j$err)) {
      return(tags$div(
        style = paste0("padding: 8px 12px; border-left: 4px solid #d9534f; ",
                       "background: #fdf2f2; font-size: 0.88em;"),
        # paste0, not two tag children: htmltools puts whitespace between
        # children, which lands the sentence's full stop after a space.
        tags$strong("Cannot merge these files: "), paste0(j$err, "."),
        converted_note(j$labels)
      ))
    }
    if (!isTRUE(j$ok) || n < 2) return(NULL)

    smallest <- min(j$counts)
    frac     <- if (smallest > 0) j$n_common / smallest else 0

    # THE PER-FILE COUNTS ARE ONLY NEWS WHEN A FILE LOST CELLS TO THE JOIN.
    # Each row already prints its own cell count, so when every file matched
    # in full - which is the ordinary case for routines run over one
    # experiment - "(CellMorphology 142, Intensity 142)" repeats two rows to
    # say that nothing happened. Shown only when some file brought more cells
    # than survived, which is exactly the case worth reading.
    dropped  <- any(j$counts != j$n_common)
    per_file <- if (dropped) {
      paste0(" (", paste(paste0(j$labels, " ", j$counts), collapse = ", "), ")")
    } else {
      NULL
    }

    # A thin overlap is not an error - a routine may genuinely have skipped
    # most cells - but it is the shape a half-matched upload has, so it is
    # worth saying out loud rather than leaving in the arithmetic.
    thin <- frac < 0.5
    tags$div(
      style = paste0("padding: 8px 12px; border-left: 4px solid ",
                     if (thin) "#f0ad4e" else "#5cb85c",
                     "; background: ", if (thin) "#fdf7ec" else "#f2f9f2",
                     "; font-size: 0.88em;"),
      tags$strong(paste0(n, " files · ", j$n_common, " ",
                         object_noun(set_object(), j$n_common), " in common")),
      per_file,
      if (!("ROIType" %in% j$key))
        tags$div(style = "color: #666; margin-top: 3px;",
                 "Matched by condition, image and selection number"),
      # WHAT WAS NOT CHECKED: a file recording no kind beside files that do.
      # Its selections are taken to be what theirs are, and that is the
      # operator's to confirm, so it is said rather than left to the refusal.
      unchecked_note(j$labels),
      set_unchecked_note(j$labels),
      # A file a spreadsheet re-saved, which joins only where its names
      # survived (an image named Snap-01.tif beside a condition 01 made 1).
      converted_note(j$labels),
      if (thin)
        tags$div(style = "color: #8a6d3b; margin-top: 3px;",
                 paste0("Only ", round(frac * 100), "% of the smallest file's ",
                        "selections matched. Check that every file came from ",
                        "the same experiment."))
    )
  })

  # THE SELECTED MEASUREMENT IS SERVER STATE. THE DROPDOWN IS A VIEW OF IT.
  #
  # WHY IT CANNOT LIVE ONLY IN THE BROWSER, now that files can be added and
  # removed. This dropdown is a renderUI, so it is REBUILT whenever the
  # measurement list invalidates - which used to happen once, when the single
  # CSV arrived, and now happens every time a file is added, removed, renamed
  # or re-parsed. A rebuilt selectInput takes whatever `selected` it is handed,
  # so with `selected = NULL` every one of those events silently reset the
  # analysis to the first measurement in the list.
  #
  # It also broke the settings restore, which is where it was caught: the
  # restore's updateSelectInput lands, and then this renderUI rebuilds over the
  # top of it reading pending_settings() - by then already cleared - so the
  # restored measurement was replaced by the first alphabetically. Measured: a
  # settings file naming "Morph_Area" came back as "Intensity_Area".
  #
  # The intent is recorded in R the moment either side changes it, and the
  # renderer reads it through isolate(), so a rebuild preserves the selection
  # and nothing has to be echoed back from the browser to be trusted.
  measurement_intent <- reactiveVal(NULL)

  observeEvent(input$selected_measurement, {
    measurement_intent(input$selected_measurement)
  }, ignoreInit = TRUE)

  output$measurement_select <- renderUI({
    req(effective_measurements())
    choices <- effective_measurements()
    ps   <- isolate(pending_settings())
    want <- if (!is.null(ps) && !is.null(ps$selected_measurement)) {
      ps$selected_measurement
    } else {
      isolate(measurement_intent())
    }
    # A measurement that no longer exists - the file carrying it was removed,
    # or a collision renamed it - falls back to the list's first entry, which
    # is what selectInput does with NULL.
    sel <- if (!is.null(want) && want %in% choices) want else NULL
    # Labelled with the renamed names, valued with the original ones, so a
    # rename rebuilds this over the same selection and the browser sends
    # nothing back.
    selectInput("selected_measurement", "Measurement to analyze",
                choices = measurement_choices(choices, meas_resolution()$shown),
                selected = sel,
                width = "250px")
  })


  # ===========================================================================
  # CONDITION SETUP: Discovery, Rename UI, Group Assignment, Ordering
  # ===========================================================================
  # Builds the condition management interface:
  #   unique_conditions → groups_input + Condition_Inputs (rename fields,
  #   plot-inclusion checkboxes, group radio matrix) → conditions_vec
  #   → condition_order (drag-and-drop rank_list)
  #
  # STATE IS THE SOURCE OF TRUTH, NOT THE INPUTS. The flow is one-way in each
  # direction and the two halves are kept apart deliberately:
  #
  #   state -> UI    the renderers below read cond_display() etc., isolated
  #                  wherever a re-render would steal focus mid-keystroke
  #   UI -> state    the "input bridges" below are the ONLY writers that read
  #                  input$cond_name_<c>, input$cond_show_<c>, input$cond_groups
  #                  and input$Group_<i>
  #   restore -> state   a plain assignment, plus a ui_resync() bump
  #
  # Ordering logic: display_order stores raw condition names in the order
  # Condition_Inputs renders them. It updates on new data, actual drag
  # events, and Run Analysis — but NOT on rename keystrokes (the observer
  # compares raw-name order and skips when only display names changed).
  # Within conditions sharing a display name, rows sub-sort by group.
  # ===========================================================================

  # X-AXIS GROUPING FOLLOWS THE GROUP COUNT ACROSS ONE AND SEVERAL: more than one
  # group opens side by side, and back at one it returns to the default. A choice
  # the operator made stays, since only the default moves to side by side, and
  # only side by side moves back. Called where an operator or the button changes
  # the count. A restore sets group_count_seen and its saved layout instead.
  #
  # A PLAIN VARIABLE, NOT n_groups_state(), which a cleared field reads as 1:
  # backspacing a 2 to type a 3 would read as a return to one group and back.
  group_count_seen <- 1L
  follow_group_count <- function(now) {
    was <- group_count_seen
    group_count_seen <<- now
    mode <- isolate(input$plot_order_mode) %||% PLOT_DEFAULTS$order_mode
    if (was == 1L && now > 1L && identical(mode, PLOT_DEFAULTS$order_mode)) {
      updateSelectInput(session, "plot_order_mode", selected = "separated")
    } else if (was > 1L && now == 1L && identical(mode, "separated")) {
      updateSelectInput(session, "plot_order_mode",
                        selected = PLOT_DEFAULTS$order_mode)
    }
  }

  # Distinct condition labels (raw folder names) from the parsed CSV.
  unique_conditions <- reactive({
    req(tidy_data())
    unique(tidy_data()$Condition)
  })

  # --- Initialise condition state when new data arrives ---
  # Skips when pending settings exist — the settings propagation observer
  # sets state instead, and would otherwise be overwritten by these defaults.
  #
  # IT ALSO SKIPS WHEN THE CONDITION SET HAS NOT ACTUALLY CHANGED, and that
  # guard is load-bearing now that a merge exists.
  #
  # observeEvent fires on INVALIDATION, not on a changed value, and
  # unique_conditions() now sits downstream of the source labels: renaming a
  # file re-runs the join, which re-runs this, over a condition set that is
  # identical every time. Without the guard, every one of those re-runs
  # silently reset every rename, group assignment, inclusion tick and drag
  # order to defaults.
  #
  # THE CASE THAT CAUGHT IT WAS A SETTINGS RESTORE, and it is worth recording
  # because nothing about it looks like a data change. The restore pushes each
  # row's saved name into its text field; the browser echoes the new value back
  # a flush or two later; source_labels() invalidates; the join re-runs; this
  # observer fires — and by then pending_settings() has been cleared, so the
  # guard above no longer holds and the renames that had just been restored
  # were wiped. On screen the settings applied and then un-applied themselves.
  # Reproducible in a browser only: testServer has no browser to echo.
  observeEvent(unique_conditions(), {
    if (!is.null(isolate(pending_settings()))) return()
    uc <- unique_conditions()
    known <- names(isolate(cond_display()))
    if (!is.null(known) && setequal(known, as.character(uc))) return()
    display_order(uc)
    cond_display(setNames(as.character(uc), as.character(uc)))
    cond_group(setNames(as.list(rep(1L, length(uc))), as.character(uc)))
    cond_include(setNames(rep(TRUE, length(uc)), as.character(uc)))
    cond_order(unique(as.character(uc)))
    n_groups_state(1L)
    follow_group_count(1L)
    group_names("Group 1")
    ui_resync(isolate(ui_resync()) + 1L)
  })

  # --- Input bridges: UI -> state ---
  # One observer per family rather than one per condition. Each reads every
  # input in its family, so it invalidates when any of them changes, and
  # writes the whole named vector back.
  #
  # THESE PROPAGATE INPUT *CHANGES*, NEVER INPUT *VALUES*. That distinction is
  # the whole correctness argument, and it was reached by measurement after two
  # weaker guards each failed on a different case.
  #
  # THE PROBLEM. A restore assigns state and re-renders the panel from it, but
  # the browser cannot answer until a later flush. A bridge that copies the
  # whole input family on every run cannot tell "the operator set this to X"
  # from "this still reads X because the re-render has not been applied yet",
  # and the second reading overwrites the restore. Traced directly:
  #
  #   TRACE gnames bridge: step=idle n=3 vals=[Group 1|Group 2|Group 3]
  #   TRACE analyzed_data: n=3 gnames=[Group 1|Group 2|Group 3]
  #   TRACE gnames bridge: step=idle n=3 vals=[Vehicle|Low dose|High dose]
  #
  # The analysis ran between the clobber and the echo, so the plot carried
  # "Group 1" while the field on screen read "Vehicle".
  #
  # WHY THE OBVIOUS GUARD DOES NOT WORK. `req(restore_step() == "idle")` fails
  # twice over. It makes restore_step a DEPENDENCY, so finishing a restore
  # re-fires every bridge; and - the reason the trace says `step=idle` while a
  # restore is plainly in progress - the restore's own step transitions are
  # themselves observers, so they all run to completion before an invalidated
  # bridge gets its turn. By the time the bridge runs, the restore is over.
  # There is no moment to guard on. A "NULL means not built yet" rule fixed
  # groups 2 and 3, whose fields did not exist, and left group 1 broken,
  # because its field existed and held a stale value.
  #
  # THE RULE. An input is only news if it EXISTS and DIFFERS from the last
  # value the browser was seen to hold. Silence is not information, and a
  # value that has not changed is silence. See input_news() below.
  #
  # restore_step is still consulted, through isolate() so it is not a trigger,
  # to discard a genuinely stale echo - a keystroke sent just before the
  # settings file was loaded. It is belt and braces, not the mechanism.
  #
  # Nothing loops. reactiveVal skips invalidation on an identical value, so
  # the state -> UI -> state round trip terminates on the first repeat.

  # The input's value if it exists and has changed since last seen, else NULL.
  # Built here rather than at file scope because the environment it closes over
  # shadows what THIS session's browser was last seen to hold. See
  # make_input_news() in the shared helper block for why the rule is what it is.
  input_news <- make_input_news(input)

  # The input id of a condition's text box or tick. Shiny reads what follows a
  # colon in an input's name as its type, and stops on one it does not know, so
  # a colon in a condition's name is written another way here. "cond_name_"
  # rather than "cond_", or a condition named "groups" would take the id the
  # group buttons report through.
  cond_input_id <- function(kind, name) {
    paste0("cond_", kind, "_", gsub(":", "%3A", gsub("%", "%25", name, fixed = TRUE), fixed = TRUE))
  }

  observe({
    uc   <- unique_conditions()
    req(uc)
    keys <- as.character(uc)
    cur  <- isolate(cond_display())
    out  <- vapply(keys, function(c) pick(cur, c, c), character(1))
    was  <- out
    news <- FALSE
    for (c in keys) {
      v <- input_news(cond_input_id("name", c))
      if (is.null(v)) next
      out[[c]] <- if (v == "") c else v   # field cleared: fall back to raw
      news <- TRUE
    }
    if (!news || isolate(restore_step()) != "idle") return()

    # A RENAME IS CARRIED WHERE THE NAME IS STORED, IN THE SAME WRITE AS THE
    # NAME ITSELF. Math operands and the drag order both hold display names,
    # so a rename would leave them naming something that does not exist:
    # the operand would then fall back to "All", and the drag list append the
    # renamed condition after every other one, so it would be drawn last.
    #
    # Here rather than in an observer on cond_display(), for three reasons.
    # The names and what refers to them change in one flush, so nothing ever
    # sees one updated without the other. `was` is state R already owns, so
    # no shadow copy has to be kept. And a settings restore assigns all three
    # directly, never through this bridge, so a restored operand is never
    # rewritten by it. See rename_map() for which renames are carried.
    renames <- rename_map(setNames(was, keys), setNames(out, keys))
    if (length(renames) > 0) {
      math_ops(carry_math_renames(isolate(math_ops()), renames, "Conditions"))
      ord <- isolate(cond_order())
      if (!is.null(ord)) cond_order(carry_names(ord, renames))
    }
    cond_display(setNames(out, keys))
  })

  observe({
    uc   <- unique_conditions()
    req(uc)
    keys <- as.character(uc)
    cur  <- isolate(cond_include())
    out  <- vapply(keys, function(c) isTRUE(pick(cur, c, TRUE)), logical(1))
    news <- FALSE
    for (c in keys) {
      v <- input_news(cond_input_id("show", c))
      if (is.null(v)) next
      out[[c]] <- isTRUE(v)
      news <- TRUE
    }
    if (!news || isolate(restore_step()) != "idle") return()
    cond_include(setNames(out, keys))
  })

  # The group radios are raw HTML collected by the JS bridge into
  # input$cond_groups on a setTimeout, so this bridge inherits that hop's
  # timing. Nothing waits on it any more — a late arrival now costs a
  # re-render, not a six-second gate that gives up and applies nothing.
  observe({
    ga <- input$cond_groups
    uc <- isolate(unique_conditions())
    req(uc)
    if (isolate(restore_step()) != "idle") return()
    cur  <- isolate(cond_group())
    vals <- lapply(as.character(uc), function(c) {
      as.integer(pick(ga, c, pick(cur, c, 1L)))
    })
    cond_group(setNames(vals, as.character(uc)))
  })

  observe({
    typed <- input$Groups
    n <- safe_group_count(typed)
    if (isolate(restore_step()) != "idle") return()
    n_groups_state(n)
    if (length(typed) == 1L && !is.na(typed)) follow_group_count(n)
  })

  observe({
    n    <- n_groups_state()
    cur  <- isolate(group_names())
    out  <- vapply(seq_len(n), function(i) {
      if (i <= length(cur)) cur[[i]] else paste("Group", i)
    }, character(1))
    news <- FALSE
    for (i in seq_len(n)) {
      v <- input_news(paste0("Group_", i))
      if (is.null(v)) next
      out[i] <- if (v == "") paste("Group", i) else v
      news <- TRUE
    }
    if (!news || isolate(restore_step()) != "idle") return()
    # Keep the names of groups above the current count. Lowering the count and
    # raising it again would otherwise discard what the operator typed: the
    # inputs themselves survive removal from the DOM, but state mirroring only
    # the visible ones does not, and the panel renders from state now.
    if (length(cur) > n) out <- c(out, cur[(n + 1L):length(cur)])

    # THE SAME CARRY AS THE CONDITION BRIDGE, keyed by group INDEX, into the
    # Within Groups operands and the group drag order. The order needs it for
    # a reason of its own: effective_group_levels() discards a saved order the
    # moment its names stop matching, so renaming one group used to throw away
    # the order of every group.
    #
    # Both sides go through build_group_lookup(), which is what turns an empty
    # field into "Group <i>", so they are compared as the names the analysis
    # will actually use.
    idx      <- as.character(seq_len(n))
    was_eff  <- build_group_lookup(n, cur, NULL, character(0))$group_names
    out_eff  <- build_group_lookup(n, out, NULL, character(0))$group_names
    renames  <- rename_map(setNames(was_eff, idx), setNames(out_eff, idx))
    if (length(renames) > 0) {
      math_ops(carry_math_renames(isolate(math_ops()), renames, "Groups"))
      go <- isolate(group_order())
      if (!is.null(go)) group_order(carry_names(go, renames))
    }
    group_names(out)
  })

  # Group count selector. Renders from n_groups_state() via isolate() so it
  # rebuilds on new data or a restore (ui_resync) but NOT while the user is
  # typing in it — re-rendering a numericInput under the cursor resets it
  # mid-keystroke. Condition_Inputs reads n_groups_state() reactively to
  # rebuild the radio matrix when the count changes.
  output$groups_input <- renderUI({
    req(tidy_data())
    ui_resync()
    n <- isolate(safe_group_count(n_groups_state()))
    div(
      h5("Analysis groups", style = "margin-bottom: 6px;"),
      # Centred: it holds a single digit between two stepper arrows, and left
      # alignment puts that digit hard against the left edge with the whole
      # field empty to its right.
      tags$style(HTML("#Groups { text-align: center; }")),
      numericInput("Groups", NULL, value = n, min = 1, width = "120px")
    )
  })

  # --- Condition panel ---
  # Builds group name inputs, condition rename fields, plot-inclusion
  # checkboxes, and group-assignment radio buttons.
  #
  # Radios are raw HTML (not shiny::radioButtons) for the column-matrix
  # layout; their state is collected by the JS bridge → input$cond_groups.
  #
  # EVERY VALUE COMES FROM STATE, read through isolate(). It used to come from
  # isolate(input$...) with a pending_settings() override layered on top, which
  # is why a restore had to push values at the browser and then wait for them:
  # the panel could not show a restored value until the browser had one. Now a
  # restore assigns state and bumps ui_resync, and the panel renders it.
  #
  # Re-render triggers: n_groups_state() (group count change), display_order()
  # (new data or actual drag), ui_resync() (a restore). Typing into rename
  # fields and toggling radios/checkboxes do NOT cause re-renders — that would
  # steal focus on every keystroke.
  output$Condition_Inputs <- renderUI({
    req(display_order())
    ui_resync()

    n_groups <- safe_group_count(n_groups_state())

    st_display <- isolate(cond_display())
    st_group   <- isolate(cond_group())
    st_include <- isolate(cond_include())
    st_gnames  <- isolate(group_names())

    tagList(
      # --- Header row: group name fields above radio columns ---
      div(class = "condition-row",
          div(class = "condition-left", style = "width: 275px; flex-shrink: 0;",
              h5("Conditions", style = "margin: 0; padding-left: 25px;")
          ),
          div(class = "radio-column-container",
              style = "margin-bottom: 0;",
              lapply(seq_len(n_groups), function(i) {
                current_val <- if (i <= length(st_gnames)) st_gnames[[i]] else NULL
                # AN UNTOUCHED GROUP RENDERS EMPTY, SO ITS DEFAULT SHOWS AS THE
                # GREY PLACEHOLDER RATHER THAN AS TYPED TEXT. Nobody names a
                # group "Group 1"; carrying that string as the field's VALUE
                # made a default look like a decision, and hid the placeholder
                # that says what it will be called if left alone.
                #
                # Nothing downstream changes: "" already means "Group i"
                # everywhere it is read - in build_group_lookup(), in the input
                # bridge and in the settings writer - so this is a change to
                # what is displayed, not to what anything computes.
                if (!is.null(current_val) &&
                    identical(as.character(current_val), paste("Group", i))) {
                  current_val <- ""
                }
                div(class = "group-input-column",
                    textInput(
                      inputId = paste0("Group_", i),
                      label   = NULL,
                      value   = current_val,
                      placeholder = paste("Group", i),
                      width = "120px"
                    )
                )
              })
          )
      ),

      # --- Condition rows: checkbox + rename field + radio buttons ---
      lapply(display_order(), function(c) {
        key <- as.character(c)

        current_val <- pick(st_display, key, key)

        selected_group <- as.integer(pick(st_group, key, 1L))
        # A group index above the current count would check no radio at all,
        # leaving the row silently unassigned. Same reason build_group_lookup
        # clamps: state outlives a group-count change, the radios do not.
        if (selected_group < 1L || selected_group > n_groups) selected_group <- 1L

        include_val <- isTRUE(pick(st_include, key, TRUE))

        div(class = "condition-row",
            div(class = "condition-left",
                div(style = "margin-right: 5px; padding-top: 8px;",
                    checkboxInput(cond_input_id("show", c), label = NULL,
                                  value = include_val, width = "auto")
                ),
                div(class = "condition-label",
                    tags$div(
                      class = "condition-source-label",
                      paste0("Source: ", c)
                    ),
                    textInput(cond_input_id("name", c), NULL,
                              value = if (!is.null(current_val)) current_val else c,
                              placeholder = c,
                              width = "250px")
                )
            ),
            div(class = "radio-column-container",
                lapply(seq_len(n_groups), function(i) {
                  div(class = "radio-column",
                      tags$input(
                        type = "radio",
                        name = paste0("cond_group_", c),
                        value = i,
                        checked = if(i == selected_group) "checked" else NULL
                      )
                  )
                })
            )
        )
      })
    )
  })

  # --- Condition naming helpers ---

  # Maps raw condition labels → display names. Named character vector:
  # names = raw labels, values = display names. A thin read of cond_display();
  # the name is kept because a dozen call sites read it and it still describes
  # what it returns.
  conditions_vec <- reactive({
    req(cond_display())
    cond_display()
  })

  # Raw condition names (folder names) with plot-inclusion checked.
  # Uses raw names so filtering works correctly even when multiple raw
  # conditions share a display name.
  included_raw_conditions <- reactive({
    uc <- unique_conditions()
    req(uc)
    inc <- cond_include()
    if (is.null(inc)) return(uc)
    keep <- vapply(as.character(uc), function(c) {
      isTRUE(pick(inc, c, TRUE))
    }, logical(1))
    uc[keep]
  })

  # --- Condition ordering ---

  # Computes raw condition name order from display names, sub-sorted by
  # group assignment within each display name. Used by the drag observer,
  # the Run Analysis handler and the settings restore.
  group_aware_raw_order <- function(sort_names) {
    uc    <- unique_conditions()
    conds <- conditions_vec()
    ga    <- cond_group()

    raw_info <- data.frame(
      raw     = uc,
      display = conds[uc],
      group   = vapply(as.character(uc), function(c) {
        as.integer(pick(ga, c, 1L))
      }, integer(1)),
      stringsAsFactors = FALSE
    )
    raw_info$display_pos <- match(raw_info$display, sort_names)
    raw_info$display_pos[is.na(raw_info$display_pos)] <- nrow(raw_info) + 1L
    raw_info <- raw_info[condition_row_order(raw_info$display,
                                             raw_info$display_pos,
                                             raw_info$group), ]
    raw_info$raw
  }

  # Splices a reordered VISIBLE subset back into the full remembered order.
  #
  # THE REORDER LIST SHOWS ONLY THE TICKED CONDITIONS, SO WHAT IT PUBLISHES IS
  # A SUBSET, AND cond_order() MUST NOT BECOME THAT SUBSET. The contract
  # effective_cond_levels() relies on is that cond_order() names EVERY display
  # name: it honours the stored order only while setequal(saved, disp) holds,
  # so a subset there is silently discarded and the drag order stops working
  # the moment anything is unticked. This returns a permutation of all_names
  # in every case.
  #
  # Names the operator cannot see keep the slots they already held, so
  # unticking a condition and ticking it again puts it back where it was
  # rather than at the end of the list.
  splice_visible_order <- function(full, visible, all_names) {
    visible <- intersect(as.character(visible), all_names)   # drop stale names
    base    <- c(intersect(full, all_names), setdiff(all_names, full))
    slots   <- which(base %in% visible)
    if (length(slots) != length(visible)) return(base)
    base[slots] <- visible
    base
  }

  # The one bridge from the sortable into state. Only updates the condition
  # row order (display_order) on genuine drags — detected when the SET of
  # display names is unchanged but their SEQUENCE differs. Rename-triggered
  # re-renders change the set, so they are correctly ignored.
  #
  # Guarded on restore_step for the same reason as the other bridges: a
  # restore assigns cond_order and re-renders the list, and the rank_list
  # republishes the OLD order once on the way past.
  observeEvent(input$condition_levels, {
    # isolate() is redundant inside an observeEvent handler, which is already
    # isolated — it is written explicitly so that converting this to observe()
    # cannot silently make restore_step a trigger. See the input bridges above
    # for what that costs.
    if (isolate(restore_step()) != "idle") return()

    # conditions_vec() is read inside the handler, which observeEvent already
    # isolates, so this registers no dependency: only the sortable fires this.
    all_names  <- unique(unname(conditions_vec()))

    prev_order <- cond_order()
    new_names  <- splice_visible_order(prev_order, input$condition_levels,
                                       all_names)
    cond_order(new_names)

    is_drag   <- !is.null(prev_order) &&
                 setequal(new_names, prev_order) &&
                 !identical(new_names, prev_order)

    if (is_drag) {
      display_order(group_aware_raw_order(new_names))
    }
  })

  # The condition level order actually in force: the drag order while it still
  # describes the current display names, and the display names otherwise.
  #
  # THE RECONCILIATION IS LOAD-BEARING, and its absence is a silent data fault.
  # cond_order holds DISPLAY names, so renaming a condition invalidates it until
  # the drag list re-renders and republishes — and that list lives inside the
  # post-analysis panel, so before the first Run Analysis it has never rendered
  # at all. Levelling the Condition factor against an order naming conditions
  # that no longer exist turns every renamed one into NA: the rows do not error,
  # they vanish from the summary and the plot.
  #
  # This is the same reconciliation output$condition_order does when deciding
  # whether to honour the stored order, and the two must agree.
  effective_cond_levels <- reactive({
    disp  <- unique(unname(conditions_vec()))
    saved <- cond_order()
    if (!is.null(saved) && setequal(saved, disp)) saved else disp
  })

  # --- Sort and group by name ---
  #
  # ASSIGNS STATE AND BUMPS ui_resync, as a settings restore does, so nothing
  # waits on the browser. Reads the display names, the ones in the fields.
  #
  # THE NAMES THE LAST PRESS LEFT ARE REMEMBERED, SO PRESSING AGAIN ONLY SORTS.
  # Each press takes a word off, so a double click on "Celltype1 Drug1 10 nM"
  # would otherwise replace the group Celltype1 with Drug1.
  organized_names <- NULL

  observeEvent(input$organize_by_name, {
    if (isolate(restore_step()) != "idle") return()
    disp <- conditions_vec()
    keys <- names(disp)
    if (all(is.na(name_number_parts(unname(disp))$last))) {
      showNotification("No condition name has a number, so nothing changed",
                       type = "message", duration = 5)
      return()
    }

    full_order <- name_number_order(effective_cond_levels())
    keys_shown <- keys[order(match(unname(disp), full_order))]
    held <- build_group_lookup(n_groups_state(), group_names(), cond_group(),
                               keys_shown)$group_map[keys_shown]
    already <- identical(unname(disp), unname(organized_names[keys]))
    groups <- if (!already) {
      name_word_groups(unname(disp[keys_shown]), unname(held))
    }

    new_disp <- disp
    if (!is.null(groups)) {
      new_disp[keys_shown] <- groups$conditions

      # An operand follows its condition only where the new name is that
      # condition's alone. "1 uM" under two drugs is a merge, which rename_map()
      # leaves to the operator, so the operand shows as missing.
      renames <- rename_map(disp, new_disp)
      renames <- renames[!renames %in% new_disp[duplicated(new_disp)]]
      math_ops(carry_math_renames(math_ops(), renames, "Conditions"))

      cond_display(new_disp)
      organized_names <<- new_disp
      n_groups_state(length(groups$names))
      follow_group_count(length(groups$names))
      group_names(groups$names)
      cond_group(setNames(as.list(groups$index), keys_shown))
      group_order(groups$names)
    }

    # GROUP BY GROUP, UNLESS A NAME IS NOW IN SEVERAL GROUPS. A name in several
    # groups is one level, so the groups cannot each have their own stretch of
    # the order. Those are sorted again on the short names, which keeps every
    # group ascending: the full names' order would put 10 uM ahead of 5 uM for a
    # group holding 5 uM when another holds only 1 and 10.
    shown <- unname(new_disp[keys_shown])
    held_group <- vapply(keys_shown, function(k) {
      as.integer(pick(cond_group(), k, 1L))
    }, integer(1))
    new_order <- if (anyDuplicated(shown)) {
      name_number_order(unique(shown))
    } else {
      shown[order(held_group)]
    }
    cond_order(new_order)

    # After the names and groups, which it reads.
    display_order(group_aware_raw_order(new_order))
    ui_resync(isolate(ui_resync()) + 1L)
  })

  # --- Group ordering ---
  #
  # WHY A SORTABLE AT ALL, WHEN GROUPS ARE ALREADY NUMBERED. The group index is
  # an assignment, not a display order: to move group 3 in front of group 1 by
  # renumbering, every condition assigned to either has to be reassigned. That
  # is a lot of clicking to change the order of two bars, and it changes what
  # the data MEANS as a side effect of changing how it looks.
  #
  # It matters more than it did before this phase: "By groups" puts Group on the
  # x axis and "Groups side-by-side" lays the blocks out along it, so group order
  # is now a visible property of the figure in two of the three layouts.
  #
  # The names come from build_group_lookup(), so they are the operator's group
  # names in index order until a drag says otherwise.
  group_display_names <- function() {
    build_group_lookup(n_groups_state(), group_names(), cond_group(),
                       unique_conditions())$group_names
  }

  observeEvent(input$group_levels, {
    # isolate() is redundant inside observeEvent and is written explicitly for
    # the same reason as in the condition bridge: converting this to observe()
    # must not silently make restore_step a trigger.
    if (isolate(restore_step()) != "idle") return()
    group_order(input$group_levels)
  })

  # THE SAME RECONCILIATION AS effective_cond_levels(), AND FOR THE SAME REASON.
  # group_order holds display names, so renaming a group invalidates it until
  # the drag list re-renders. Levelling the Group factor against an order naming
  # groups that no longer exist maps every renamed row to NA - and NA rows do not
  # error, they VANISH from the plot, the summary and the export.
  effective_group_levels <- reactive({
    present <- group_display_names()
    saved   <- group_order()
    if (!is.null(saved) && setequal(saved, present)) saved else present
  })

  output$group_order <- renderUI({
    present <- group_display_names()
    ui_resync()
    req(length(present) > 1)   # one group has no order to choose

    current <- isolate(group_order())
    ordered_names <- if (!is.null(current) && setequal(current, present))
                       current else present

    label_list <- as.list(ordered_names)
    names(label_list) <- ordered_names

    div(rank_list(
      text     = "Drag to reorder groups:",
      labels   = label_list,
      input_id = "group_levels"
    ))
  })

  # Drag-and-drop rank_list for condition ordering. Operates on unique
  # display names; conditions sharing a name collapse into a single
  # entry (annotated with count, e.g., "Treatment1 (×2)").
  #
  # IT LISTS ONLY THE TICKED CONDITIONS. An unticked one is filtered out of the
  # summary, the plot and every export, so a slot for it in the running order is
  # a control that cannot do anything - and worse, it reads as one that should:
  # dragging an excluded condition to the top moves nothing, which looks like
  # the sortable is broken rather than like the condition is off.
  #
  # THE ORDER IT PUBLISHES IS THEREFORE A SUBSET, AND THE BRIDGE ABOVE SPLICES
  # IT BACK. cond_order() keeps naming every display name; see
  # splice_visible_order() for why that contract cannot be relaxed.
  #
  # ui_resync() IS LOAD-BEARING, NOT DECORATION. This output otherwise
  # invalidates on conditions_vec() and included_raw_conditions() alone —
  # cond_order() is read through isolate() so that a drag does not rebuild the
  # list under the operator's cursor. A settings file that changes the ORDER but
  # not the display names therefore invalidates nothing at all: the list never
  # re-renders, sortable's onLoad capture never fires, and
  # input$condition_levels keeps its old value. That is precisely the case the
  # old restore could not handle, and adding suspendWhenHidden alone would not
  # have fixed it.
  output$condition_order <- renderUI({
    conds <- conditions_vec()
    # READ REACTIVELY, NOT ISOLATED. Ticking a box changes cond_include() and
    # nothing else, so without this dependency the list would keep offering a
    # condition that had just been excluded until something unrelated forced a
    # re-render.
    inc   <- as.character(included_raw_conditions())
    ui_resync()

    all_names     <- unique(unname(conds))
    display_names <- unique(unname(conds[inc]))
    current_order <- isolate(cond_order())

    # The remembered order over every display name, then cut down to the ones
    # on show. Doing it in that sequence is what keeps the visible entries in
    # their dragged sequence rather than in discovery order.
    base          <- c(intersect(current_order, all_names),
                       setdiff(all_names, current_order))
    ordered_names <- intersect(base, display_names)

    # Every condition is unticked. rank_list would render an empty frame, which
    # reads as a failed render; say what happened instead.
    if (length(ordered_names) == 0) {
      return(div(style = "font-size: 0.85em; color: #888; font-style: italic;",
                 "No conditions included."))
    }

    label_list <- lapply(ordered_names, function(name) {
      # Counts the INCLUDED raw conditions only, so the tally matches the
      # number of rows the plot will actually draw under that name.
      count <- sum(conds[inc] == name)
      if (count > 1) {
        paste0(name, " (\u00d7", count, ")")
      } else {
        name
      }
    })
    names(label_list) <- ordered_names

    div(rank_list(
      text = "Drag to reorder conditions (top = first):",
      labels = label_list,
      input_id = "condition_levels"
    )
    )
  })


  # ===========================================================================
  # ANALYSIS ENGINE
  # ===========================================================================
  # Run Analysis button → plot_trigger() increments → analyzed_data() fires
  # → summary_data() → measurement_summary(). Tidy preview hides once
  # analysis has run.
  # ===========================================================================

  # --- Run Analysis trigger ---
  observeEvent(input$run_analysis, {
    analysis_complete(TRUE)
    last_run_math(math_ops())
    plot_trigger(plot_trigger() + 1)

    # Recompute condition row order from current sortable + group assignments
    sort_names <- effective_cond_levels()
    display_order(group_aware_raw_order(sort_names))

    bump_summary()

    # What this run reads, so run_stale can tell when the display stops
    # matching the settings. Last, so a snapshot that cannot be taken - no
    # joinable data - costs nothing above it.
    last_run_inputs(tryCatch(run_inputs(), error = function(e) NULL))
  })

  # --- Is the display out of date? --------------------------------------------
  #
  # Run Analysis stays the one place the analysis runs, and the math is read
  # through isolate() so a dropdown does not redraw the plot. So after a run,
  # an edit can leave the display describing settings that are no longer the
  # ones in force, with nothing on screen to say so. Measured: a math operation
  # changed after a run left the table at its old values until a second click.
  # This is what the button says instead.
  #
  # WHAT COUNTS IS WHAT A RUN READS AND NOTHING ELSE APPLIES: condition names,
  # group assignment, group names and count, the math operations and the
  # measurement columns. The measurement choice, the outlier fence, the
  # inclusion ticks, the drag orders and every styling control are applied
  # live, so the display can never disagree with them, and comparing one would
  # light the button for a change that is already on screen.
  #
  # CANONICAL, NOT RAW STATE, AND THAT IS REQUIRED RATHER THAN TIDY. A restore
  # writes cond_group() and cond_display() keyed in one order and the input
  # bridges write them in another, so identical() on the raw vectors fails after
  # a restore with nothing changed. Keys are sorted, each condition's group is
  # the NAME it resolves to - so a lowered group count's clamp counts, and an
  # empty group added or renamed does not - and every math operation is the
  # same five fields in the same order.
  #
  # A plain function, read inside the one observer below.
  run_inputs <- function() {
    disp <- conditions_vec()
    keys <- sort(names(disp))
    gl   <- build_group_lookup(n_groups_state(), group_names(), cond_group(),
                               keys)
    list(
      keys    = keys,
      display = unname(disp[keys]),
      group   = unname(gl$group_map[keys]),
      columns = Measurements(),
      math    = lapply(math_ops(), function(op) {
        vapply(names(MATH_OP_DEFAULT), function(f) {
          as.character(op[[f]] %||% MATH_OP_DEFAULT[[f]])
        }, character(1))
      })
    )
  }

  # THE ONE WRITER OF run_stale. The && short-circuits, so before a run this
  # reads nothing downstream of the upload.
  #
  # One race, and it errs safe. The snapshot is taken in the click's observer
  # and the run reads its inputs later in the same flush, so an edit queued
  # between the two makes the button say the settings have changed when the
  # run in fact used them. One more click clears it. The reverse cannot happen:
  # a run only ever reads state at least as new as its snapshot.
  observe({
    run_stale(isTRUE(analysis_complete()) &&
                !identical(last_run_inputs(), run_inputs()))
  })

  # A reactiveVal re-fires an observer only when its value changes, so the
  # button hears about a flip and nothing else. The class toggle is done by a
  # JavaScript handler beside update_outlier_btn, not by re-rendering the
  # button, so no rebuild can ever lose the state.
  observeEvent(run_stale(), {
    session$sendCustomMessage("update_run_btn", list(stale = run_stale()))
  })

  # THE SUMMARY TABLE REDRAWS ON A NONCE, NOT ON THE ORGANISATION STATE.
  #
  # It used to render straight from transformed_summary(), which reads the
  # condition renames, the group assignments, the include ticks and both drag
  # orders. Every one of those is edited by hand, so the table redrew on each
  # keystroke and each drag - and a DT redraw moves the rows under the cursor,
  # which caused misclicks in the panel directly above it.
  #
  # THE PLOT STILL UPDATES LIVE ON A DRAG, DELIBERATELY. That is a designed
  # feature - reordering is a visual decision and you want to see it. The two
  # now answer different questions: the plot shows what you are arranging, the
  # table shows what you last analysed.
  #
  # A NONCE, AND NOT A SNAPSHOT reactiveVal, AND THE DIFFERENCE IS WHERE THE
  # WORK HAPPENS.
  #
  # The first attempt cached transformed_summary() into a reactiveVal from an
  # observer. That put the six-deep cascade - analysis_pipeline ->
  # transformed_data -> outlier_pre_math -> analyzed_data and back up - inside
  # an observer's stack instead of a render context, and IT KILLED R IN THE
  # DEPLOYED BUNDLE. Each nested reactive costs roughly 30 stack frames of
  # promise-domain machinery, webR runs R in a Web Worker whose stack comes from
  # the OS, and the symptom is not an error: R simply stops answering. The
  # websocket stays open, the page looks alive, every click does nothing. Local
  # runApp cannot reproduce it - native R has a far larger stack - so it took a
  # run against the real bundle to see at all.
  #
  # The cascade is evaluated where it always was, in the output's own render
  # context. All this does is decide WHEN that render happens.
  summary_nonce <- reactiveVal(0L)
  bump_summary  <- function() summary_nonce(isolate(summary_nonce()) + 1L)

  # WHAT BUMPS IT: a change to the ANALYSIS, never to the ORGANISATION.
  # Run Analysis above; the measurement and the outlier settings here. All three
  # handlers are depth-one reads that touch no reactive chain.
  observeEvent(input$selected_measurement, {
    if (isTRUE(isolate(analysis_complete()))) bump_summary()
  }, ignoreInit = TRUE)

  # TWO OBSERVERS, NOT ONE ON list(cutoff, within), BECAUSE THE TWO CONTROLS ARE
  # NOT NEWS UNDER THE SAME CONDITIONS.
  #
  # Watching the pair together as list(input$outlier_cutoff,
  # input$outlier_within). ignoreInit skips an observer's own first run, but
  # NEITHER INPUT EXISTS AT THAT POINT - both are created later, when the panel
  # is opened - so their NULL -> default transitions arrive afterwards as
  # genuine events and rebuilt the summary table for a click that had changed
  # nothing.
  #
  # A fence change is always news: it is the thing that decides whether values
  # are filtered at all, and reactiveVal has already discarded the non-changes.
  observeEvent(outlier_fence(), {
    if (isTRUE(isolate(analysis_complete()))) bump_summary()
  }, ignoreInit = TRUE)

  # "Within" is news only while a fence is selected. With none, it governs
  # nothing and a rebuild would be for show - which is exactly what opening the
  # panel used to trigger.
  #
  # Watches outlier_mode(), the state, not the input: the input is read in one
  # place only, the same rule as the cutoff. See OUTLIER TEST.
  observeEvent(outlier_mode(), {
    if (isTRUE(isolate(analysis_complete())) && outlier_active()) bump_summary()
  }, ignoreInit = TRUE)

  # Reset analysis state on new CSV upload
  #
  # THE FENCE MUST BE CLEARED HERE, NOT JUST THE PANEL. Collapsing the panel
  # only hides the controls; the filter is outlier_fence(), and leaving it set
  # would carry a fence chosen for the previous experiment silently onto the new
  # one - filtering values out of every statistic with the panel shut and
  # nothing on screen saying so.
  # WATCHES file_store, NOT A fileInput. With several upload rows there is no
  # single input to watch, and Shiny never clears an input's server-side value -
  # so a removed row's fileInput would still read as populated and a removal
  # would reset nothing. file_store is written on every upload, every source
  # toggle that re-parses a file, and every removal, which is exactly the set of
  # events that invalidate an analysis.
  observeEvent(file_store(), {
    analysis_complete(FALSE)
    plot_trigger(0)
    outlier_expanded(FALSE)
    outlier_fence("disabled")
    outlier_mode(OUTLIER_WITHIN_DEFAULT)
    session$sendCustomMessage("update_outlier_btn", list(expanded = FALSE))
    # A snapshot of the previous data's run describes nothing on screen now.
    last_run_inputs(NULL)
  })

  # --- Tidy preview table (consumed by data_right_panel_ui) ---
  # THE FIRST PREVIEW_COLS COLUMNS ONLY. cp_measure over time in a mask gives
  # 10,000, which take 9 s to send and more than a browser can draw.
  PREVIEW_COLS <- 60L
  output$tidy_preview <- renderDT({
    req(tidy_data())
    # The measurement columns headed with their shown names. The cell key
    # columns are not measurements and keep theirs.
    dat <- tidy_data()
    dat <- dat[seq_len(min(ncol(dat), PREVIEW_COLS))]
    names(dat) <- meas_label(names(dat))
    # Three significant figures, from preview_signif() in the shared block.
    # Every number here is a measurement: the cell key columns are text.
    datatable(
      preview_signif(dat),
      options = list(
        pageLength = 10,
        autoWidth = FALSE,
        dom = "tip"
      ),
      rownames = FALSE,
      style = "default",
      class = "display compact"
    )
  })

  # --- Right panel: preview table only; summary table is in static HTML ---
  output$data_right_panel_ui <- renderUI({
    if (!is.null(tidy_data())) {
      tagList(
        h5("Data preview"),
        if (ncol(tidy_data()) > PREVIEW_COLS)
          tags$div(style = "color: #666; margin-bottom: 6px;", sprintf("The first %d of %s columns. Every measurement is in the Measurement to analyze menu",
            PREVIEW_COLS, format(ncol(tidy_data()), big.mark = ","))),
        DTOutput("tidy_preview")
      )
    }
  })

  # --- The condition mapping --------------------------------------------------
  #
  # ONE READING OF THE CONDITION STATE, AND BOTH THE RUN AND THE MATH ROWS TAKE
  # IT. analyzed_data() calls this inside its isolate() at Run Analysis. The
  # math rows call it live, because they configure the NEXT run and have to
  # offer exactly the names that run will resolve their operands against.
  #
  # The math rows do not read their choices out of analyzed_data(),
  # which does not exist until the first Run Analysis, so the rows could not be
  # offered before it. Reading the same three things analyzed_data() reads
  # would be enough in principle; calling the same function is what stops the
  # two copies drifting apart.
  #
  # A PLAIN FUNCTION, NOT A REACTIVE: called from inside a render or an
  # observer, its reads register as that caller's dependencies, at one stack
  # frame rather than the ~30 a reactive costs in the webR worker.
  #
  #   conds        named chr, raw condition -> display name
  #   gl           build_group_lookup(): group names by index, and the group
  #                name each raw condition resolves to
  #   cond_levels  display names in the order the run levels Condition by
  condition_mapping <- function() {
    list(
      conds       = conditions_vec(),
      gl          = build_group_lookup(n_groups_state(), group_names(),
                                       cond_group(), unique_conditions()),
      cond_levels = effective_cond_levels()
    )
  }

  # --- Main analysis reactive ---
  # Fired by plot_trigger(). Three transforms:
  #   1. Maps raw condition labels → display names (conditions_vec)
  #   2. Maps conditions → group names (via cond_groups radio state)
  #   3. Sets Condition/Group factor levels from drag-drop and group order
  # For multi-channel data, pivots wider so each Channel×Measurement becomes
  # its own column (e.g., "Channel1 Mean_Intensity").
  # A PLAIN reactive() GATED ON plot_trigger, NOT AN eventReactive.
  #
  # It was eventReactive(plot_trigger(), ..., ignoreInit = TRUE), and that
  # broke the moment the outputs above stopped reading it unconditionally: AN
  # eventReactive WITH NO DEPENDENTS DOES NOT WATCH ITS EVENT. Once
  # summary_table and summary_plot began halting early on analysis_complete(),
  # nothing read this until analysis_complete flipped - by which point the
  # plot_trigger change that should have fired it had already happened and was
  # gone. The first "Run Analysis" click silently produced nothing and a second
  # click was needed, because by then the chain was subscribed.
  #
  # A plain reactive has no event to miss: it recomputes whenever it is read
  # after plot_trigger has changed. The isolate() preserves the original
  # semantics - renames, group edits and reordering do NOT re-run the analysis,
  # only pressing Run Analysis does.
  analyzed_data <- reactive({
    req(plot_trigger() > 0)
    isolate({
    req(tidy_data(), conditions_vec())
    # The same reading the math rows offer their choices from. See
    # condition_mapping() above.
    mapping <- condition_mapping()
    conds   <- mapping$conds
    gl      <- mapping$gl

    # Condition levels come from state, so they are right whether or not the
    # rank_list has ever rendered. It lived inside the plot panel, gated on
    # analysis_complete, so on the first Run Analysis it had not - and while
    # this read input$condition_levels that meant the very run a settings
    # restore triggered was the one run with no order at all. It is in Data
    # organization now, but the rule stands: read the order from state.
    cond_levels <- mapping$cond_levels

    # THE PIVOT USED TO BE HERE AND IS NOW UPSTREAM, in pivot_source(), one
    # file at a time. Channel and Measurement are per-FILE dimensions - a file
    # that measured channel 3 and a file that measured channels 1 and 2 share
    # no channel axis to pivot on once they have been joined - so folding them
    # into the column names has to happen before the join, not after it.
    # tidy_data() therefore already carries one row per cell, and what is left
    # here is the condition mapping the analysis has always done.
    #
    # Image and CellNumber are carried through, not dropped, so per-cell
    # traceability survives into analysis_pipeline() and the exported Replicate
    # Data. They are unused by the plot and the summary, which reference
    # columns by name.
    tidy_data() |>
      mutate(
        raw_Condition = Condition,
        Group = gl$group_map[Condition],
        Condition = conds[Condition]
      ) |>
      mutate(
        Condition = factor(Condition, levels = cond_levels),
        # Two groups given one name are one group, as two conditions are
        Group = factor(Group, levels = unique(gl$group_names))
      ) |>
      arrange(Group, Condition, Image, CellNumber) |>
      select(Group, Condition, raw_Condition, Image, CellNumber,
             all_of(Measurements()))
    })
  })

  # Summary table display. Reads from transformed_summary() so math
  # operations are reflected. Hides Median/IQR/Skewness from display.
  # Consumed by data_right_panel_ui in the top-right area.

  output$summary_table <- renderDT({
    # MUST COME FIRST, AND MUST BE THE CHEAP CHECK.
    #
    # suspendWhenHidden = FALSE (below) forces this to evaluate during the very
    # first flush, before any CSV exists. Without this guard it went straight
    # into req(transformed_summary()), which descends six nested reactives -
    # transformed_summary -> outlier_filtered_data -> outlier_post_math ->
    # transformed_data -> outlier_pre_math -> analyzed_data - every one of them
    # wrapped in Shiny's promise-domain and stack-capture machinery, and every
    # one of them failing and propagating a silent error back up through it.
    #
    # ON macOS THAT OVERFLOWED THE STACK AND KILLED R OUTRIGHT, about a second
    # after connecting, with "Maximum call stack size exceeded" from R.wasm.
    # webR runs R in a Web Worker and worker stack size comes from the OS, not
    # the browser, so the identical bundle survived on Windows and died in all
    # three macOS browsers. R never recovered, so the file-upload handshake
    # could never be answered and the progress bar sat at zero forever - which
    # read as a broken upload and cost a long hunt in the wrong place.
    #
    # analysis_complete() is a plain reactiveVal. Reading it halts here, at
    # depth one, instead of unwinding a six-deep cascade. Keep it first; a
    # req() below it is not a guard, it is a passenger.
    req(analysis_complete())
    # THE NONCE IS THE ONLY REACTIVE DEPENDENCY BEYOND analysis_complete().
    # transformed_summary() is read through isolate(), so the renames, the group
    # assignments, the include ticks and both drag orders do not redraw this
    # table - only Run Analysis, a measurement change or an outlier change does.
    # See summary_nonce for why the read stays here rather than in an observer.
    summary_nonce()
    df <- isolate(transformed_summary())
    req(df)
    df <- df |> select(-any_of(c("Median", "IQR", "Skewness")))
    # Three significant figures, from preview_signif() in the shared block.
    # n IS A COUNT, AND IS EXEMPT. Through a significant-figure rule it came
    # out as "15.000" - three decimal places on a number of cells, which reads
    # as a measurement rather than a tally.
    dt <- datatable(
      preview_signif(df, exempt = "n"),
      options = list(
        pageLength = 10,
        autoWidth = FALSE,
        dom = "tip"
      ),
      rownames = FALSE,
      style = "default",
      class = "display compact"
    )
    if ("n" %in% names(df) && is.numeric(df$n)) {
      dt <- formatRound(dt, columns = "n", digits = 0)
    }
    dt
  })
  # Render even while the conditionalPanel is hidden so the table is
  # ready when the panel appears on the first Run Analysis click.
  outputOptions(output, "summary_table", suspendWhenHidden = FALSE)


  # ===========================================================================
  # MEASUREMENT RENAMES
  # ===========================================================================
  # "Rename <measurement> To <name>", one row per rename, added with (+) and
  # removed from the end with (-), as the Math rows are. The rows are state
  # (meas_renames), resolved by resolve_measurement_renames(), and the result
  # is a LABEL: no column is renamed, so nothing the analysis selects changes.
  # See that function for the rules, and meas_label() for where it is read.
  #
  # APPLIED LIVE, NOT AT RUN ANALYSIS, and so kept out of run_inputs(). A
  # rename changes no number, so the display is never out of date because of
  # one. The name field commits when it loses focus or on Enter
  # (updateOn = "blur"), so the plot's axis title redraws once per rename
  # rather than on every pause in typing.
  # ===========================================================================

  observeEvent(input$add_rename, {
    rows <- meas_renames()
    # The first measurement no row renames yet, so each (+) offers a new one.
    ms   <- tryCatch(Measurements(), error = function(e) character(0))
    used <- vapply(rows, function(r) as.character(r$from %||% ""), character(1))
    free <- setdiff(ms, used)
    from <- if (length(free) > 0) free[[1]] else if (length(ms) > 0) ms[[1]] else ""
    meas_renames(c(rows, list(list(from = from, to = ""))))
  })
  observeEvent(input$remove_rename, {
    rows <- meas_renames()
    if (length(rows) > 0) meas_renames(rows[-length(rows)])
  })
  # Adding, removing or re-parsing a file changes which measurement columns
  # exist, so the renames are cleared with the math operations, by the same
  # rule.
  observeEvent(file_store(), { meas_renames(list()) })

  # --- Input bridge: rename rows -> meas_renames ---
  # The math bridge's rule: propagate CHANGES, never values, and write nothing
  # while a restore is running. A restore assigns meas_renames directly.
  RENAME_INPUT_PREFIX <- c(from = "mr_from_", to = "mr_to_")

  observe({
    n <- n_renames()
    req(n > 0)
    rows <- isolate(meas_renames())
    news <- FALSE
    for (i in seq_len(n)) {
      for (field in names(RENAME_INPUT_PREFIX)) {
        v <- input_news(paste0(RENAME_INPUT_PREFIX[[field]], i))
        if (is.null(v)) next
        rows[[i]][[field]] <- v
        news <- TRUE
      }
    }
    if (!news || isolate(restore_step()) != "idle") return()
    meas_renames(rows)
  })

  # --- The rows ---
  # VALUES COME FROM meas_renames(), READ THROUGH isolate(), and the rows
  # rebuild only on a row added or removed, a restore or new data (ui_resync)
  # and the upload gate - never on a rename, which would rebuild the field
  # being typed in. The choice observer below carries each rename into the
  # dropdowns of the rows after it.
  #
  # THE SAME UPLOAD GATE AS math_ui, so the two sections appear together. The
  # rows use the Math rows' class, and so their layout and the selects'
  # label alignment.
  output$rename_ui <- renderUI({
    req(length(loaded_sources()) > 0)
    n    <- n_renames()
    ui_resync()
    rows <- isolate(meas_renames())
    res  <- isolate(meas_resolution())

    tagList(
      # THE NAME FIELD IS THE DROPDOWN'S HEIGHT. A text field is 38px here and
      # a select 44px (see the Math and Cutoff alignment rule), so beside each
      # other the field read as the smaller control. Measured in Chrome.
      tags$style(HTML(".rename-row .form-control { height: 44px; }")),

      h4("Rename measurements", style = "margin-bottom: 12px;"),

      if (n > 0) {
        lapply(seq_len(n), function(i) {
          r <- rows[[i]]
          from_val <- as.character(r$from %||% "")
          div(class = "math-op-row rename-row",
              span(class = "math-op-prep", "Rename"),
              # 260px, as the Math operands are, for the same long merged
              # names.
              selectInput(paste0("mr_from_", i), NULL,
                          choices  = rename_row_choices(res$before[[i]], from_val),
                          selected = from_val,
                          width    = "260px"),
              span(class = "math-op-prep", "To"),
              textInput(paste0("mr_to_", i), NULL,
                        value    = as.character(r$to %||% ""),
                        width    = "260px",
                        updateOn = "blur"))
        })
      },

      div(style = "margin-top: 5px;",
          actionButton("add_rename", "+", class = "btn-success btn-sm"),
          if (n > 0) actionButton("remove_rename", "\u2212",
                                  class = "btn-danger btn-sm"))
    )
  })

  # Keep every row's dropdown current: a rename in one row relabels the rows
  # after it, and new data relabels them all. Choices and selection go in ONE
  # updateSelectInput, and the selection is always the row's state, whether or
  # not the list still has it; see math's choice observer for why both hold.
  observe({
    rows <- meas_renames()
    n    <- length(rows)
    req(n > 0)
    res  <- meas_resolution()
    for (i in seq_len(n)) {
      from_val <- as.character(rows[[i]]$from %||% "")
      updateSelectInput(session, paste0("mr_from_", i),
                        choices  = rename_row_choices(res$before[[i]], from_val),
                        selected = from_val)
    }
  })

  # A refused rename, in red under the rows: it leaves a name the operator
  # typed off every figure and export, so it is not a hint. The same style as
  # the Math rows' skipped-operation notes.
  output$rename_note <- renderUI({
    req(n_renames() > 0)
    skipped <- meas_resolution()$skipped
    if (length(skipped) == 0) return(NULL)

    tagList(lapply(skipped, function(s) {
      what <- switch(s$why,
        missing  = paste0("\u201c", s$from, "\u201d",
                          " is not a measurement in this data"),
        reserved = paste0("\u201c", s$to, "\u201d",
                          " is a column name the exports use"),
        paste0("\u201c", s$to, "\u201d", " is already a measurement name"))
      tags$p(style = paste("font-size: 0.85em; color: #d9534f;",
                           "margin-top: 6px; font-weight: bold;"),
             paste0("Rename ", s$row, ": ", what,
                    ", so this rename will be skipped."))
    }))
  })


  # ===========================================================================
  # OUTLIER TEST
  # ===========================================================================
  # IQR-based outlier detection on the selected measurement column.
  # The "Within" dropdown controls where filtering is applied, and both paths
  # run inside analysis_pipeline() rather than as separate reactives:
  #   Raw data:       analyzed_data → [filter] → math
  #   Post-math data: analyzed_data → math → [filter]
  #
  # analysis_pipeline()$data is what transformed_summary, the plot and the
  # export handler consume; $pre and $post carry the two classifications.
  #
  # The (+) toggle reveals the cutoff and within dropdowns; the (-) toggle
  # resets both to defaults and restores all outliers.
  #
  # ---------------------------------------------------------------------------
  # THE ANALYSIS CHAIN DEPENDS ON outlier_fence(), NEVER ON input$outlier_cutoff,
  # AND THAT IS WHAT STOPS THE (+) BUTTON REDRAWING THE PLOT.
  #
  # THE PROBLEM. Opening the panel is not a request to filter anything - the
  # operator has not chosen a fence yet. But opening it CREATES the cutoff
  # select, so input$outlier_cutoff goes from NULL to "disabled", and that is a
  # change like any other: it invalidated analysis_pipeline(), which redrew the
  # plot and rebuilt the summary table for a result identical to the one already
  # on screen. Under webR a ggplot redraw has been measured at over two minutes
  # with a blank panel throughout, so the cost of that no-op is the whole app
  # appearing to hang the moment you click (+).
  #
  # outlier_active() reading outlier_expanded() made it worse, not better: the
  # flag flips in the same flush the input appears in, so there were two
  # invalidations for one click.
  #
  # THE FIX IS A reactiveVal IN THE MIDDLE, because a reactiveVal SKIPS
  # INVALIDATION ON AN UNCHANGED VALUE and a reactive cannot. Opening the panel
  # writes "disabled" over "disabled" and nothing downstream hears about it.
  # Choosing a fence writes "inner" and everything recomputes, once.
  #
  # IT ALSO FIXES A STALENESS BUG THAT WAS THERE ALL ALONG. Collapsing the panel
  # destroys the select, but Shiny does NOT clear an input's server-side value:
  # R's copy of input$outlier_cutoff still read "inner" after the control was
  # gone. outlier_expanded() in the gate was what covered for that. The fence is
  # now set explicitly on collapse, so there is no stale value to cover for, and
  # the gate is one thing rather than two that have to agree.
  # ===========================================================================

  # --- Toggle observer ---
  observeEvent(input$outlier_toggle, {
    if (outlier_expanded()) {
      # Collapsing: reset the fence, which restores every filtered-out value.
      # This is a REAL change and it should invalidate - unlike opening. The
      # Within goes back to its default with it, so reopening the panel shows
      # both controls at their defaults, as the header above says.
      outlier_expanded(FALSE)
      outlier_fence("disabled")
      outlier_mode(OUTLIER_WITHIN_DEFAULT)
      session$sendCustomMessage("update_outlier_btn", list(expanded = FALSE))
    } else {
      outlier_expanded(TRUE)
      session$sendCustomMessage("update_outlier_btn", list(expanded = TRUE))
    }
  })

  # --- The one reader of input$outlier_cutoff --------------------------------
  # Everything else reads outlier_fence(). Writing the same value back is free:
  # reactiveVal compares before it invalidates.
  observeEvent(input$outlier_cutoff, {
    outlier_fence(input$outlier_cutoff %||% "disabled")
  }, ignoreNULL = FALSE)

  # --- The one reader of input$outlier_within --------------------------------
  # The same rule as the cutoff: everything else reads outlier_mode(). It became
  # state so a settings file can restore it - see the restore, and why the
  # panel below renders from state.
  observeEvent(input$outlier_within, {
    outlier_mode(input$outlier_within %||% OUTLIER_WITHIN_DEFAULT)
  })

  # --- Outlier panel UI (cutoff + within dropdowns, info text) ---
  #
  # BOTH SELECTS RENDER FROM STATE, NOT FROM FIXED DEFAULTS, OR A RESTORE UNDOES
  # ITSELF. They were built selecting "disabled" and "raw" every time. Restoring
  # an inner fence opens the panel; a select built showing Disabled is sent
  # back by the browser as "disabled"; the one reader above writes that into
  # the fence, and the restored filter is gone before anyone sees it. Built from
  # state, the browser's echo equals the state and changes nothing.
  #
  # ui_resync() IS WHAT A RESTORE ONTO AN OPEN PANEL NEEDS. outlier_expanded()
  # stays TRUE there, so nothing else this depends on changes, and without the
  # nonce the selects would keep their old values over a restored fence: a
  # filter running behind a control that reads Disabled.
  output$outlier_panel <- renderUI({
    if (!outlier_expanded()) return(NULL)
    ui_resync()

    tagList(
      div(class = "math-op-row",
        span(class = "math-op-prep", "Cutoff"),
        selectInput("outlier_cutoff", NULL,
                    choices = c("Disabled"                     = "disabled",
                                "Inner fence (1.5 \u00d7 IQR)" = "inner",
                                "Outer fence (3.0 \u00d7 IQR)" = "outer"),
                    selected = isolate(outlier_fence()),
                    width = "260px"),
        span(class = "math-op-prep", "Within"),
        selectInput("outlier_within", NULL,
                    choices = c("Raw data"       = "raw",
                                "Post-math data" = "post_math"),
                    selected = isolate(outlier_mode()),
                    width = "180px"),
        # IN THE ROW, not under it. The count is the result of the two controls
        # beside it and belongs on the same line: how many values a fence
        # removes is the number that decides whether the fence was the right
        # one, and it should be readable without moving the eye off the control
        # that set it.
        uiOutput("outlier_info", inline = TRUE)
      )
    )
  })

  # --- Helper: is outlier test active? ---
  #
  # A plain function, not a reactive: it is called from inside reactives, so
  # reading outlier_fence() here registers the dependency in the caller, and it
  # costs one stack frame instead of the ~30 a nested reactive costs in the webR
  # It also does not consult outlier_expanded() - see above.
  outlier_active <- function() {
    !identical(outlier_fence(), "disabled")
  }

  # The pre-math filter, the math, the post-math filter and the accessors that
  # used to live here are now one reactive, analysis_pipeline(), defined below
  # next to the math it calls. Five reactive contexts became one; on macOS the
  # nesting they added was enough to exhaust webR's worker stack and kill R.

  # --- Outlier count, beside the controls ------------------------------------
  #
  # RED, AND DELIBERATELY SO. This was grey italic, styled like the hint text it
  # sat under, and it reports the one thing in this panel that changes published
  # numbers: how many measured values have been dropped from every statistic,
  # every error bar and every n on the figure. That is not a hint.
  #
  # GATED ON THE FENCE, NOT ON THE PANEL BEING OPEN, so it cannot disagree with
  # the filter that actually ran - the pipeline is gated on the same value.
  output$outlier_info <- renderUI({
    if (!outlier_active()) return(NULL)
    # THE CHEAP CHECK COMES BEFORE THE PIPELINE. The panel is available from
    # upload, so a fence can be chosen before any run, and reading the pipeline
    # then halts inside analyzed_data() three reactives down. See summary_table
    # for the six-deep version of that halt, which killed R on macOS. The count
    # is the result of a run, so there is nothing to show until one happens.
    if (!isTRUE(analysis_complete())) return(NULL)

    n_removed <- active_outlier_result()$n_removed

    tags$span(
      style = paste0("font-size: 0.85em; color: #d9534f; font-weight: bold; ",
                     "margin-left: 12px; white-space: nowrap;"),
      paste0(n_removed, " outlier", if (n_removed != 1) "s" else "",
             " removed"),
      tags$span(
        style = "font-weight: normal; font-style: italic;",
        " (download results to view)")
    )
  })


  # ===========================================================================
  # MATH OPERATIONS
  # ===========================================================================
  # Sequential transforms (fold-change, normalization, cross-channel
  # arithmetic, etc.) on per-cell data:
  #   analysis_pipeline() → transformed_summary
  # (the pre-filter, the math and the post-filter all run inside that one
  # reactive; see the comment on its definition for why the chain was flattened)
  #
  # Operation grammar:
  #   Divide/Multiply/Subtract [term1] By [term2] → modifies term1
  #   Add                      [term1] To [term2] → modifies term2
  #
  # Three Within modes:
  #   Conditions:   per-group-mean arithmetic on the selected measurement
  #   Groups:       per-condition-mean arithmetic (symmetric to Conditions)
  #   Measurements: row-wise arithmetic between two measurement columns
  #
  # "All" expands to all conditions/groups. Operations are sequential and
  # read via isolate(); re-fires on plot_trigger() only.
  # ===========================================================================

  observeEvent(input$add_op, {
    math_ops(c(math_ops(), list(MATH_OP_DEFAULT)))
  })
  observeEvent(input$remove_op, {
    ops <- math_ops()
    if (length(ops) > 0) math_ops(ops[-length(ops)])
  })
  # Adding, removing or re-parsing a file changes which measurement columns
  # exist, so an operand chosen against the previous set may no longer name
  # anything. Cleared rather than carried over — a math row silently pointing at
  # a column that is gone is worse than no math row.
  observeEvent(file_store(), { math_ops(list()) })

  # --- Input bridge: math dropdowns -> math_ops ---
  # Same rule as the condition bridges above: propagate CHANGES, never values.
  # Without it, the analysis re-render that follows a restore reads the
  # dropdowns back out of the DOM before the browser has applied the restored
  # selection, and silently reverts every operand to the first choice.
  MATH_INPUT_PREFIX <- c(within   = "op_within_", type     = "op_type_",
                         operand1 = "op_cond1_",  operand2 = "op_cond2_",
                         # Rendered by math_scope_ui only for the
                         # operations that have a reference gap, so this
                         # input is absent most of the time. The bridge
                         # reads every field of every row and skips the
                         # NULLs, so an absent control needs no special
                         # case here.
                         ref_scope = "op_scope_")

  observe({
    n <- n_ops()
    req(n > 0)
    ops  <- isolate(math_ops())
    news <- FALSE
    for (i in seq_len(n)) {
      was_within <- ops[[i]]$within %||% "Conditions"
      for (field in names(MATH_INPUT_PREFIX)) {
        v <- input_news(paste0(MATH_INPUT_PREFIX[[field]], i))
        if (is.null(v)) next
        ops[[i]][[field]] <- v
        news <- TRUE
      }

      # CHANGING A ROW'S WITHIN RESETS ITS OPERANDS, HERE, IN STATE.
      #
      # A condition name means nothing in a Groups box, and a group name
      # nothing among measurement columns. The reset used to happen by
      # accident: the choice observer fell back to the new list's first entry
      # and the browser sent it back. That fallback is not used, because the same
      # move silently turned a renamed reference into "All", so the reset is
      # made explicitly instead, to "All" or to the first measurement column,
      # which is what the fallback would have shown.
      #
      # COMPARED WITH STATE, NOT WITH THE INPUT SHADOW. After a restore the
      # browser echoes each row's Within back; input_news() reports that as
      # news, because the shadow had never seen it, but state already holds
      # the same value, so nothing is reset and the restored operands survive.
      # Applied after every field is read, so operand values that arrived in
      # the same batch as a Within change - chosen under the old Within - do
      # not outlive it.
      now_within <- ops[[i]]$within %||% "Conditions"
      if (!identical(now_within, was_within)) {
        first <- "All"
        if (identical(now_within, "Measurements")) {
          ms <- tryCatch(isolate(effective_measurements()),
                         error = function(e) character(0))
          if (length(ms) > 0) first <- ms[[1]]
        }
        ops[[i]]$operand1 <- first
        ops[[i]]$operand2 <- first
      }
    }
    if (!news || isolate(restore_step()) != "idle") return()
    math_ops(ops)
  })

  # --- Math UI ---
  # Renders one row per operation. An observer (below) keeps each row's
  # dropdown choices current via updateSelectInput.
  #
  # VALUES COME FROM math_ops(), READ THROUGH isolate(). They used to come from
  # isolate(input$op_cond2_<i>) and so on, and that is why a restored operand
  # never survived: this output depended on analyzed_data(), the restore ends by
  # re-running the analysis, and the resulting re-render read the dropdowns back
  # out of a DOM that had not yet applied the restored selection. Measured — a
  # settings file naming "Treated 1" as the second operand came back as "All".
  #
  # CHOICES COME FROM condition_mapping(), ALSO THROUGH isolate(). They came
  # from analyzed_data(), which does not exist before the first Run Analysis,
  # and that alone is why Math could not be offered until after a run.
  #
  # WHAT REBUILDS THE ROWS, AND WHAT DELIBERATELY DOES NOT. n_ops() (a row
  # added or removed), ui_resync() (a restore, or new data) and the upload gate
  # do. math_ops() does not, so changing a dropdown does not rebuild the row
  # underneath the operator. The mapping does not either: a rename writes
  # cond_display() on every pause in typing and a drag rewrites cond_order(),
  # and rebuilding every row's selectize on each of those is churn under webR
  # and flicker on screen. The choice observer pushes new choices into the rows
  # that already exist instead.
  output$math_ui <- renderUI({
    # The same condition output$csv_uploaded reports, which is what gates the
    # Outlier test's panel, so the two sections appear and disappear together.
    req(length(loaded_sources()) > 0)
    n   <- n_ops()
    ui_resync()
    ops <- isolate(math_ops())

    # Only a row needs the mapping. The heading and the (+) render without it,
    # so a mapping that cannot be read - no joinable data - cannot take them
    # down with it.
    if (n > 0) {
      mapping      <- isolate(condition_mapping())
      meas_choices <- isolate(effective_measurements())
      meas_shown   <- isolate(meas_resolution()$shown)
      n_groups     <- length(mapping$gl$group_names)
    }

    prep_map <- c(Divide = "By", Multiply = "By",
                  Subtract = "By", Add = "To")

    tagList(
      tags$style(HTML("
        .math-op-row {
          display: flex;
          align-items: center;
          gap: 10px;
          margin-bottom: 5px;
        }
        .math-op-row .form-group {
          margin-bottom: 0;
        }
        .math-op-prep {
          font-weight: bold;
          min-width: 40px;
          text-align: center;
        }
        /* MEASUREMENT NAMES GOT LONGER WHEN THE MERGE ARRIVED, and these boxes
           did not. A single file yields Selection_Area_um2; a merge yields
           CellMorphology_Selection_Area_um2; two merged two-channel files yield
           Intensity_Channel1 Selection_Area_um2. At the old 160px the text
           ran straight out of the control and printed over the dropdown caret.
           Widened below, and clipped with an ellipsis here so that a longer
           name still degrades instead of overlapping. */
        .math-op-row .selectize-input,
        .math-op-row .selectize-input > .item {
          overflow: hidden;
          text-overflow: ellipsis;
          white-space: nowrap;
        }
        .math-op-row .selectize-input { padding-right: 28px; }
        /* The OPEN dropdown wraps instead, so the full name is always readable
           at the moment it is being chosen. */
        .math-op-row .selectize-dropdown .option { white-space: normal; }
      ")),

      h4("Math", style = "margin-bottom: 12px;"),

      if (n > 0) {
        lapply(1:n, function(i) {
          op         <- ops[[i]] %||% MATH_OP_DEFAULT
          op_val     <- op$type     %||% "Divide"
          c1_val     <- op$operand1 %||% "All"
          c2_val     <- op$operand2 %||% "All"
          within_val <- op$within   %||% "Conditions"

          # The same builders the choice observer pushes with, so a row is
          # built exactly as it is later updated - including an operand that
          # names nothing, which stays selected and reads as missing.
          c1_choices <- math_operand_choices(within_val, c1_val,
                                             mapping$cond_levels,
                                             mapping$gl$group_names,
                                             meas_choices, meas_shown)
          c2_choices <- math_operand_choices(within_val, c2_val,
                                             mapping$cond_levels,
                                             mapping$gl$group_names,
                                             meas_choices, meas_shown)

          prep <- if (!is.null(op_val)) prep_map[[op_val]] else "By"

          div(class = "math-op-row",
              span(class = "math-op-prep", "Within"),
              selectInput(paste0("op_within_", i), NULL,
                          choices = math_within_choices(n_groups, within_val),
                          selected = within_val,
                          width = "160px"),
              selectInput(paste0("op_type_", i), NULL,
                          choices = c("Divide", "Multiply", "Subtract", "Add"),
                          selected = op_val,
                          width = "120px"),
              # 260px, not 160. These two hold MEASUREMENT names when Within is
              # Measurements, and a merge qualifies those names by source,
              # channel and sub-region - so beside a single file's
              # "Selection_Area_um2" sits "Intensity_Channel1 Selection_Area_um2". The
              # condition and
              # group operands are unaffected but share the width, because two
              # boxes flanking the preposition that are different sizes read as
              # two different kinds of control.
              selectInput(paste0("op_cond1_", i), NULL,
                          choices = c1_choices,
                          selected = c1_val,
                          width = "260px"),
              span(id = paste0("op_prep_", i), class = "math-op-prep", prep),
              selectInput(paste0("op_cond2_", i), NULL,
                          choices = c2_choices,
                          selected = c2_val,
                          width = "260px")
          )
        })
      },

      div(style = "margin-top: 5px;",
          actionButton("add_op", "+", class = "btn-success btn-sm"),
          if (n > 0) actionButton("remove_op", "\u2212", class = "btn-danger btn-sm")
      )
    )
  })

  # Keep every row's choices current: when Within changes, and when the
  # conditions or groups the choices come from are renamed, regrouped,
  # reordered or recounted.
  #
  # Operand choices MUST be set in the same updateSelectInput call as the
  # selected value: set separately, the saved operand is not yet in the choice
  # set when it is selected, and it is silently dropped.
  #
  # IT READS condition_mapping() REACTIVELY, AND math_ui DOES NOT. math_ui no
  # longer rebuilds when the conditions change (see its comment), so this is
  # the only thing that carries a rename or a new group into rows that already
  # exist. For the same reason it pushes the Within choices as well: a group
  # count raised from one to two would otherwise not offer Groups until
  # something unrelated rebuilt the rows.
  #
  # THE SELECTED VALUE IS ALWAYS THE OPERAND IN STATE, WHETHER OR NOT THE LIST
  # STILL HAS IT. This used to select the list's first entry instead, and the
  # browser sent that back as though the operator had chosen it: a renamed
  # reference condition became "All", and "Divide All By Ctrl" became "Divide
  # All By All" on the next run. math_operand_choices() keeps a value the list
  # lacks, labelled missing, so the echo is identical to state and changes
  # nothing. The operator's own Within change still resets the operands, but
  # explicitly, in the input bridge above.
  observe({
    ops <- math_ops()
    n   <- length(ops)
    req(n > 0)

    mapping      <- condition_mapping()
    meas_choices <- effective_measurements()
    # A measurement rename relabels the operands of every Within
    # Measurements row from here, as a condition rename does the others.
    meas_shown   <- meas_resolution()$shown
    n_groups     <- length(mapping$gl$group_names)

    for (i in seq_len(n)) {
      wv <- ops[[i]]$within   %||% "Conditions"
      c1 <- ops[[i]]$operand1 %||% "All"
      c2 <- ops[[i]]$operand2 %||% "All"

      updateSelectInput(session, paste0("op_within_", i),
                        choices = math_within_choices(n_groups, wv),
                        selected = wv)
      updateSelectInput(session, paste0("op_cond1_", i),
                        choices = math_operand_choices(wv, c1,
                                                       mapping$cond_levels,
                                                       mapping$gl$group_names,
                                                       meas_choices, meas_shown),
                        selected = c1)
      updateSelectInput(session, paste0("op_cond2_", i),
                        choices = math_operand_choices(wv, c2,
                                                       mapping$cond_levels,
                                                       mapping$gl$group_names,
                                                       meas_choices, meas_shown),
                        selected = c2)
    }
  })

  # Which operations are asking for a reference that part of the data does not
  # have. Returns a list keyed by operation index; each entry names the axis
  # that is short ("group" or "condition"), the reference, and which levels of
  # that axis lack it. Empty list when nothing is missing.
  #
  # THIS IS A PRESENCE CHECK, AND IT IS DELIBERATELY NOT THE ONE THE NOTE USES.
  # Its job is to decide whether to OFFER the control, and for that it has to
  # answer the moment the operator picks a reference - before any Run Analysis,
  # from the levels already on screen. analysis_pipeline()$math_fallbacks
  # answers the different question of what actually happened, which needs the
  # run itself: the pre-math outlier pass can remove rows, and operation 2 runs
  # on operation 1's output. See apply_math_ops().
  #
  # A PLAIN FUNCTION, NOT A REACTIVE, and for the reason the file gives
  # everywhere else: a reactive context costs ~30 stack frames and this has
  # exactly one consumer. Called from inside a render, its reads of
  # math_ops() and of the condition state register as that render's own
  # dependencies - the same pattern as group_display_names().
  #
  # It reads math_ops() UNISOLATED on purpose: this feeds a small block of
  # its own rather than the operation rows, so re-rendering on a dropdown
  # change costs nothing and steals no focus. math_ui() must stay isolated
  # from math_ops(); this must not.
  math_ref_gaps <- function() {
    ops <- math_ops()
    if (length(ops) == 0) return(list())

    # WHICH CONDITIONS SIT IN WHICH GROUP, FROM THE CONDITION STATE AND NOT
    # FROM analyzed_data(). That frame does not exist before the first Run
    # Analysis, and the math rows are offered from upload. The pairs are the
    # ones analyzed_data() would hold: every raw condition has at least one
    # cell, because unique_conditions() is read off the data itself.
    #
    # Sorted by group index and then by the condition order the run levels
    # by, which is the order analyzed_data() arranges its rows in, so the
    # names listed beside the control come out in the same sequence they did.
    mapping <- condition_mapping()
    raw     <- names(mapping$gl$group_map)
    present <- unique(data.frame(Group     = unname(mapping$gl$group_map),
                                 Condition = unname(mapping$conds[raw]),
                                 stringsAsFactors = FALSE))
    present <- present[order(match(present$Group, mapping$gl$group_names),
                             match(present$Condition, mapping$cond_levels)), ,
                       drop = FALSE]
    if (nrow(present) == 0) return(list())

    all_groups <- unique(present$Group)
    all_conds  <- unique(present$Condition)

    out <- list()
    for (i in seq_along(ops)) {
      op     <- ops[[i]]
      within <- op$within %||% "Conditions"
      type   <- op$type   %||% "Divide"
      if (within == "Measurements") next

      # The reference is the second operand for Divide/Multiply/Subtract and
      # the first for Add, matching apply_math_ops().
      ref <- if (type == "Add") op$operand1 else op$operand2
      if (is.null(ref) || ref == "All") next

      if (within == "Groups") {
        # Reference is a GROUP; the table is joined on Condition, so what can
        # be short is a condition that group never carried.
        have    <- present$Condition[present$Group == ref]
        missing <- setdiff(all_conds, have)
        axis    <- "condition"
      } else {
        # Reference is a CONDITION; joined on Group, so whole groups go short.
        have    <- present$Group[present$Condition == ref]
        missing <- setdiff(all_groups, have)
        axis    <- "group"
      }

      # A reference that exists nowhere is a stale operand, not a gap;
      # apply_math_ops() skips such an operation entirely.
      if (length(have) == 0 || length(missing) == 0) next

      out[[as.character(i)]] <- list(op = i, ref = ref, axis = axis,
                                     missing = missing)
    }
    out
  }

  # The reference-scope control. ONE BLOCK BENEATH THE ROWS, NOT A SIXTH BOX IN
  # EACH ROW, and rendered only for the operations that actually have a gap.
  #
  # WHY NOT IN THE ROW. output$math_ui depends on n_ops() and reads math_ops()
  # through isolate() precisely so that changing a dropdown does not rebuild
  # the row under the operator - that is what makes a restored operand survive.
  # A control that has to APPEAR when operand2 changes therefore cannot live
  # inside that render without giving up the property. It gets its own output,
  # which re-renders freely because nothing in it holds focus.
  #
  # WHY ONLY WHEN IT APPLIES. An experiment whose reference is present in every
  # group has no decision to make here, and a control that does nothing reads
  # as one that is broken. math_ref_gaps() is empty in that case and this
  # renders nothing at all.
  output$math_scope_ui <- renderUI({
    # No run needed, and no guard needed for it: math_ref_gaps() reads
    # math_ops() first and returns before touching anything else when there
    # are no operations.
    gaps <- math_ref_gaps()
    if (length(gaps) == 0) return(NULL)

    ops   <- isolate(math_ops())
    multi <- length(ops) > 1

    rows <- lapply(unname(gaps), function(g) {
      cur <- ops[[g$op]]$ref_scope %||% "pooled"
      lbl <- paste0(if (multi) paste0("Operation ", g$op, ": ") else "",
                    paste(g$missing, collapse = ", "),
                    if (length(g$missing) == 1) " has no " else " have no ",
                    "\u201c", g$ref, "\u201d")

      div(class = "math-scope-row",
          span(class = "math-scope-label", lbl),
          selectInput(paste0("op_scope_", g$op), NULL,
                      choices = setNames(c("pooled", "exclude"),
                                         c(paste("Use the mean from other",
                                                 if (g$axis == "group") "groups" else "conditions"),
                                           "Leave out of the analysis")),
                      selected = cur, width = "250px"))
    })

    tagList(
      tags$style(HTML("
        .math-scope-row {
          display: flex; align-items: center; gap: 8px; margin-top: 4px;
        }
        .math-scope-row .form-group { margin-bottom: 0; }
        .math-scope-label {
          font-size: 0.85em; color: #666; font-style: italic;
        }
      ")),
      div(style = "margin-top: 6px;", rows)
    )
  })

  # Notes beneath the math rows. Three kinds, and they are independent:
  #
  #   - an operand that names nothing in the data, from the CURRENT state,
  #     because it describes what the next run will do: skip that operation.
  #     Red, like the outlier count, and for the same reason - it changes
  #     published numbers, so it is not a hint
  #   - what each "Within Measurements" row changes, because the output column
  #     keeps its name while no longer holding that measurement
  #   - what happened to a missing reference, REPORTED FROM THE RUN rather than
  #     from math_ref_gaps(). Imputing a blank from other groups is an
  #     assumption that belongs in a methods section, so the number used and
  #     where it came from are stated, not implied.
  #
  # It used to return NULL unless a Measurements operation existed; all kinds
  # now accumulate and any subset of them can show.
  output$math_note <- renderUI({
    ops <- math_ops()
    n   <- length(ops)
    req(n > 0, input$selected_measurement)

    # AN OPERAND THAT NAMES NOTHING IS KEPT, NOT REPLACED (see
    # math_operand_choices()), and apply_math_ops() skips its operation. The
    # box says "(missing)"; this says what that does to the analysis.
    # tryCatch, because a mapping that cannot be read - no joinable data - must
    # not take the other notes down with it.
    stale <- tryCatch({
      mapping <- condition_mapping()
      stale_math_operands(ops, mapping$cond_levels, mapping$gl$group_names,
                          effective_measurements())
    }, error = function(e) list())

    skip_notes <- vapply(stale, function(s) {
      quoted <- paste0("\u201c", s$names, "\u201d")
      paste0("Operation ", s$op, ": ", paste(quoted, collapse = " and "),
             if (length(quoted) == 1L) paste0(" is not a ", s$kind)
             else paste0(" are not ", s$kind, "s"),
             " in this data, so this operation will be skipped")
    }, character(1))

    notes <- character(0)

    # WHAT A WITHIN MEASUREMENTS ROW CHANGES, because the column keeps its name
    # while no longer holding that measurement. It can be another one than the
    # measurement selected, and then a later row may still read it.
    stale_at <- vapply(stale, function(s) as.integer(s$op), integer(1))
    rows <- lapply(ops, function(op) {
      add <- identical(op$type, "Add")
      list(target = if (add) op$operand2 else op$operand1,
           ref    = if (add) op$operand1 else op$operand2)
    })
    is_meas <- vapply(ops, function(op) identical(op$within, "Measurements"), logical(1))
    for (i in setdiff(which(is_meas), stale_at)) {
      a <- meas_label(rows[[i]]$target)
      b <- meas_label(rows[[i]]$ref)
      notes <- c(notes, if (identical(rows[[i]]$target, input$selected_measurement)) {
        paste0("\u201c", a, "\u201d will show ",
               switch(ops[[i]]$type %||% "Divide",
                      Divide   = paste(a, "divided by", b),
                      Multiply = paste(a, "multiplied by", b),
                      Subtract = paste(a, "minus", b),
                      paste(a, "plus", b)))
      } else {
        later <- which(is_meas & seq_along(ops) > i)
        used  <- any(vapply(later, function(j) identical(rows[[j]]$ref, rows[[i]]$target),
                            logical(1)))
        if (!used) paste0("Operation ", i, " changes \u201c", a,
                          "\u201d, not the measurement selected")
      })
    }

    # tryCatch, because this output must not be what takes the panel down when
    # the pipeline is halted on a req() or mid-flight.
    #
    # AND ONLY ONCE A RUN HAS HAPPENED. The rows exist from upload, so this
    # renders before any run, when reading the pipeline would halt inside
    # analyzed_data() - the halting chain the cheap check in summary_table is
    # there to avoid. What a missing reference led to is a fact about a run,
    # so before one there is nothing to report.
    fb <- if (isTRUE(analysis_complete())) {
      tryCatch(analysis_pipeline()$math_fallbacks, error = function(e) NULL)
    }

    # These counts are all read by a person deciding whether to trust a figure,
    # so they are written out rather than templated: "1 cells" reads as a bug
    # in the app and undermines the number beside it.
    pl <- function(n, w) paste0(n, " ", w, if (n == 1L) "" else "s")

    named <- function(x) {
      x <- as.character(x)
      if (length(x) < 2L) return(x)
      paste(paste(x[-length(x)], collapse = ", "), "and", x[length(x)])
    }
    for (f in (fb %||% list())) {
      lead <- paste0("Operation ", f$op, ": ")
      ref  <- if (identical(f$kind, "zero_cells")) meas_label(f$ref) else f$ref
      ref  <- paste0("\u201c", ref, "\u201d")
      one  <- length(f$names %||% f$gap_names) == 1L

      # The run did not do this operation, or could not for some of the values.
      # Red, as a missing operand is: the numbers are not what the row asks for.
      # A name that is nowhere in the data has its own line above.
      if (identical(f$kind, "no_values")) {
        if (!f$op %in% stale_at) {
          skip_notes <- c(skip_notes, paste0(
            lead, ref, " has no values for this measurement, so this operation was skipped"))
        }
        next
      }
      if (identical(f$kind, "zero")) {
        skip_notes <- c(skip_notes, if (identical(f$ref, "All")) {
          paste0(lead, "the mean of ", named(f$names), " is 0, so ",
                 if (one) "it" else "they", " cannot be divided by it and ",
                 if (one) "is" else "are", " blank")
        } else {
          paste0(lead, "the mean of ", ref, " is 0",
                 if (!isTRUE(f$only)) paste0(" for ", named(f$names)),
                 ", so nothing ", if (!isTRUE(f$only)) "there ",
                 "can be divided by it and the values are blank")
        })
        next
      }
      if (identical(f$kind, "zero_cells")) {
        skip_notes <- c(skip_notes, paste0(
          lead, pl(f$n_rows, "selection"), if (f$n_rows == 1L) " has " else " have ",
          "a ", ref, " of 0, so ", if (f$n_rows == 1L) "it" else "they",
          " cannot be divided and ", if (f$n_rows == 1L) "is" else "are", " left out"))
        next
      }

      lead <- paste0(lead, named(f$gap_names), if (one) " has no " else " have no ", ref)
      notes <- c(notes, if (identical(f$scope, "exclude")) {
        paste0(lead, ", so ", pl(f$n_rows, "selection"),
               if (f$n_rows == 1L) " was" else " were", " left out of the analysis")
      } else {
        paste0(lead, ", so the mean of ", ref, " in the other ",
               if (identical(f$axis, "group")) "groups" else "conditions", " (",
               signif(f$pooled, 4), ", ", pl(f$ref_cells, "selection"), ") was used")
      })
    }

    if (length(notes) == 0 && length(skip_notes) == 0) return(NULL)

    tagList(
      lapply(skip_notes, function(txt) {
        tags$p(style = paste("font-size: 0.85em; color: #d9534f;",
                             "margin-top: 6px; font-weight: bold;"),
               txt)
      }),
      lapply(notes, function(txt) {
        tags$p(style = paste("font-size: 0.85em; color: #666;",
                             "margin-top: 6px; font-style: italic;"),
               txt)
      })
    )
  })

  # Finds the rows an operation has no reference for, and applies ref_scope.
  #
  # `gap_axis` is the column the reference table was joined on, so it names
  # WHAT is short of a reference: joining on Group means whole groups are,
  # joining on Condition means whole conditions are. Expects `.ref_mean` and
  # `.in_target` already on the frame; rows outside the target set are left
  # alone whatever their reference, because the operation was never going to
  # touch them.
  #
  # Neither `.ref_mean` nor `.in_target` can be NA-valued in the comparison
  # sense - is.na() returns a real logical and %in% never yields NA - so `gap`
  # needs no na.rm handling.
  resolve_ref_gaps <- function(dat, gap_axis, scope, pooled_ref) {
    gap <- is.na(dat$.ref_mean) & dat$.in_target
    if (!any(gap)) {
      return(list(data = dat, gap_names = character(0), n_rows = 0L))
    }

    gap_names <- unique(as.character(dat[[gap_axis]][gap]))
    n_rows    <- sum(gap)

    dat <- if (identical(scope, "exclude")) {
      # DROPPED, NOT NA-ED. Leaving them as NA makes
      # summarise_measurements() count rows with n(), so the summary reports
      # the full cell count beside a NaN mean - a row that asserts it measured
      # 40 cells and declines to say what they were.
      dat[!gap, , drop = FALSE]
    } else {
      dat$.ref_mean[gap] <- pooled_ref
      dat
    }

    list(data = dat, gap_names = gap_names, n_rows = n_rows)
  }

  # --- Math operations ---
  # A PLAIN FUNCTION, NOT A REACTIVE, AND THAT IS THE POINT.
  #
  # A reactive({...}) sitting in the middle of a seven-deep
  # cascade. Every reactive context costs ~30 stack frames of Shiny
  # promise-domain and stack-capture machinery, and on macOS that cascade
  # exhausts webR's worker stack and kills R outright. A function call costs
  # one frame. See analysis_pipeline() below.
  #
  # The math inputs were already read through isolate(), so they were never
  # reactive dependencies; taking the operations as an argument loses nothing.
  # The caller holds the plot_trigger() dependency.
  #
  # A MISSING REFERENCE USED TO DESTROY EVERY GROUP THAT LACKED IT, SILENTLY.
  #
  # Both per-mean branches below build a reference table and left_join it. When
  # the reference is a SPECIFIC condition, that table has one row per group the
  # condition appears in, and the join is on Group - so a group where the
  # condition was never imaged gets .ref_mean = NA, x - NA is NA, and every
  # cell in that group leaves the analysis. Measured on three groups with an
  # autofluorescence blank imaged only in the first: 4 of 7 rows destroyed, two
  # whole groups gone from the plot, no error and no warning.
  #
  # AND IT IS NOT AN EXOTIC SETUP. The commonest way in is a well-formed design
  # that lost one coverslip: every group has Ctrl/Drug/Blank, one Blank is
  # dropped in handling, and that group vanishes from the figure.
  #
  # The "Within Groups" branch fails the same way mirrored - it joins on
  # Condition, so a reference GROUP missing one condition wipes that condition
  # everywhere. Putting the blank in a group of its own, which looks like the
  # obvious workaround, is worse: its single condition matches nothing and all
  # three real groups die.
  #
  # ref_scope SAYS WHAT TO DO ABOUT IT, per operation row:
  #
  #   "pooled"   use the group's own reference where it exists, and the pooled
  #              mean of EVERY reference cell where it does not. Reduces to a
  #              plain broadcast when the reference exists in only one group,
  #              which is the autofluorescence case, and repairs a single hole
  #              without disturbing the matched groups, which is the lost
  #              coverslip case. The default.
  #
  #   "exclude"  drop the affected rows outright. See resolve_ref_gaps().
  #
  # THE POOLED MEAN IS CELL-WEIGHTED - the mean over every reference cell,
  # wherever it lives - because that is how every other mean in this app is
  # computed and a second convention would need explaining at each call site.
  #
  # ref == "All" CANNOT REACH ANY OF THIS. That branch groups and joins on the
  # same two keys, so every row matches itself and no reference can be missing.
  # Only the specific-reference branches are guarded.
  #
  # Returns list(data, fallbacks). fallbacks is what actually happened, one
  # entry per operation that hit a gap, and it is the only honest source for
  # the note: the pre-math outlier filter runs BEFORE this, and operation 2
  # runs on operation 1's output, so a presence check taken from analyzed_data()
  # can understate the damage.
  apply_math_ops <- function(dat, measure, ops) {
    n         <- length(ops)
    fallbacks <- list()
    say <- function(...) fallbacks[[length(fallbacks) + 1L]] <<- list(...)
    # Dividing by a mean of 0 leaves nothing: which groups or conditions, and why
    say_zero <- function(i, op_type, ref, axis) {
      if (!identical(op_type, "Divide")) return(invisible())
      z <- dat$.in_target & !is.na(dat$.ref_mean) & dat$.ref_mean == 0
      if (!any(z)) return(invisible())
      who <- if (ref == "All") paste(dat$Group[z], dat$Condition[z])
             else as.character(dat[[if (axis == "group") "Group" else "Condition"]][z])
      say(op = i, ref = ref, kind = "zero", axis = axis, names = unique(who),
          only = ref != "All" && length(unique(dat[[if (axis == "group") "Group" else "Condition"]])) == 1L)
    }

    if (n > 0) {
      for (i in 1:n) {
        op_within <- ops[[i]]$within
        op_type   <- ops[[i]]$type
        cond1     <- ops[[i]]$operand1
        cond2     <- ops[[i]]$operand2
        ref_scope <- ops[[i]]$ref_scope %||% "pooled"

        if (is.null(op_within)) op_within <- "Conditions"
        if (is.null(op_type) || is.null(cond1) || is.null(cond2)) next

        op_fn <- switch(op_type,
                        Divide   = function(a, b) if_else(b == 0, NA_real_, a / b),
                        Multiply = `*`,
                        Subtract = `-`,
                        Add      = `+`
        )

        # --- Within Measurements: row-wise arithmetic between columns ---
        # Nothing to reference and nothing to miss: both operands are columns
        # on the same row, so this branch has no gap to resolve.
        if (op_within == "Measurements") {
          if (op_type %in% c("Divide", "Multiply", "Subtract")) {
            target_col <- cond1
            ref_col    <- cond2
          } else {
            target_col <- cond2
            ref_col    <- cond1
          }

          if (target_col %in% names(dat) && ref_col %in% names(dat)) {
            if (identical(op_type, "Divide")) {
              z <- sum(!is.na(dat[[target_col]]) & !is.na(dat[[ref_col]]) & dat[[ref_col]] == 0)
              if (z > 0) say(op = i, ref = ref_col, kind = "zero_cells", n_rows = z)
            }
            # AS DOUBLES: a whole-number column is read as integer, whose product
            # or sum above 2,147,483,647 is NA in R
            dat <- dat |>
              mutate(!!sym(target_col) := op_fn(
                as.numeric(.data[[target_col]]), as.numeric(.data[[ref_col]])
              ))
          }

        # --- Within Groups: per-condition-mean arithmetic ---
        } else if (op_within == "Groups") {
          if (op_type %in% c("Divide", "Multiply", "Subtract")) {
            target <- cond1
            ref    <- cond2
          } else {
            target <- cond2
            ref    <- cond1
          }

          all_groups    <- levels(dat$Group)
          target_groups <- if (target == "All") all_groups else target

          # When ref is "All", each group uses its own per-condition mean
          # (self-normalization). Otherwise, only the ref group's mean.
          if (ref == "All") {
            ref_means <- dat |>
              group_by(Condition, Group) |>
              summarise(.ref_mean = mean(.data[[measure]], na.rm = TRUE),
                        .groups = "drop")
          } else {
            ref_rows <- dat |> filter(Group == ref)
            # A REFERENCE THAT NAMES NOTHING IS A NO-OP, NOT AN ANNIHILATION.
            # A rename can leave an operand pointing at a group that no longer
            # exists; joining against an empty table would NA the entire
            # frame. Skipping leaves the data as it was.
            if (nrow(ref_rows) == 0) {
              say(op = i, ref = ref, kind = "no_values")
              next
            }
            pooled_ref <- mean(ref_rows[[measure]], na.rm = TRUE)
            # AND SO IS A REFERENCE WHOSE VALUES HAVE ALL GONE. An earlier
            # operation can NA out the reference - a divide by zero maps to
            # NA_real_ - and then there is nothing anywhere to reference.
            #
            # THIS IS ALSO WHAT GUARANTEES "exclude" CANNOT EMPTY THE FRAME.
            # A finite pooled mean means at least one level carries a usable
            # reference; that level's own rows are therefore never gaps, so
            # they always survive the drop.
            if (!is.finite(pooled_ref)) {
              say(op = i, ref = ref, kind = "no_values")
              next
            }
            ref_means  <- ref_rows |>
              group_by(Condition) |>
              summarise(.ref_mean = mean(.data[[measure]], na.rm = TRUE),
                        .groups = "drop")
          }

          join_by <- if (ref == "All") c("Condition", "Group") else "Condition"

          dat <- dat |>
            left_join(ref_means, by = join_by) |>
            mutate(.in_target = Group %in% target_groups)

          if (ref != "All") {
            res <- resolve_ref_gaps(dat, "Condition", ref_scope, pooled_ref)
            dat <- res$data
            if (res$n_rows > 0) {
              fallbacks[[length(fallbacks) + 1L]] <- list(
                op = i, ref = ref, scope = ref_scope, axis = "condition",
                gap_names = res$gap_names, n_rows = res$n_rows,
                pooled = pooled_ref, ref_cells = sum(is.finite(ref_rows[[measure]])),
                ref_levels = nrow(ref_means))
            }
          }

          say_zero(i, op_type, ref, "condition")
          dat <- dat |>
            mutate(
              !!sym(measure) := if_else(
                .in_target,
                op_fn(.data[[measure]], .ref_mean),
                .data[[measure]]
              )
            ) |>
            select(-.ref_mean, -.in_target)

        # --- Within Conditions: per-group-mean arithmetic ---
        } else {
          if (op_type %in% c("Divide", "Multiply", "Subtract")) {
            target <- cond1
            ref    <- cond2
          } else {
            target <- cond2
            ref    <- cond1
          }

          all_conds    <- levels(dat$Condition)
          target_conds <- if (target == "All") all_conds else target

          if (ref == "All") {
            ref_means <- dat |>
              group_by(Group, Condition) |>
              summarise(.ref_mean = mean(.data[[measure]], na.rm = TRUE),
                        .groups = "drop")
          } else {
            ref_rows <- dat |> filter(Condition == ref)
            # Same guard as the Groups branch above, same reason.
            if (nrow(ref_rows) == 0) {
              say(op = i, ref = ref, kind = "no_values")
              next
            }
            pooled_ref <- mean(ref_rows[[measure]], na.rm = TRUE)
            # AND SO IS A REFERENCE WHOSE VALUES HAVE ALL GONE. An earlier
            # operation can NA out the reference - a divide by zero maps to
            # NA_real_ - and then there is nothing anywhere to reference.
            #
            # THIS IS ALSO WHAT GUARANTEES "exclude" CANNOT EMPTY THE FRAME.
            # A finite pooled mean means at least one level carries a usable
            # reference; that level's own rows are therefore never gaps, so
            # they always survive the drop.
            if (!is.finite(pooled_ref)) {
              say(op = i, ref = ref, kind = "no_values")
              next
            }
            ref_means  <- ref_rows |>
              group_by(Group) |>
              summarise(.ref_mean = mean(.data[[measure]], na.rm = TRUE),
                        .groups = "drop")
          }

          join_by <- if (ref == "All") c("Group", "Condition") else "Group"

          dat <- dat |>
            left_join(ref_means, by = join_by) |>
            mutate(.in_target = Condition %in% target_conds)

          if (ref != "All") {
            res <- resolve_ref_gaps(dat, "Group", ref_scope, pooled_ref)
            dat <- res$data
            if (res$n_rows > 0) {
              fallbacks[[length(fallbacks) + 1L]] <- list(
                op = i, ref = ref, scope = ref_scope, axis = "group",
                gap_names = res$gap_names, n_rows = res$n_rows,
                pooled = pooled_ref, ref_cells = sum(is.finite(ref_rows[[measure]])),
                ref_levels = nrow(ref_means))
            }
          }

          say_zero(i, op_type, ref, "group")
          dat <- dat |>
            mutate(
              !!sym(measure) := if_else(
                .in_target,
                op_fn(.data[[measure]], .ref_mean),
                .data[[measure]]
              )
            ) |>
            select(-.ref_mean, -.in_target)
        }
      }
    }

    list(data = dat, fallbacks = fallbacks)
  }


  # --- The analysis pipeline, in ONE reactive ---
  #
  # This replaces a five-reactive chain:
  #   outlier_pre_math -> transformed_data -> outlier_post_math
  #     -> outlier_filtered_data -> (active_outlier_result)
  #
  # THE CHAIN DEPTH WAS NOT A STYLE PROBLEM, IT WAS THE BUG. Reading the
  # summary table meant nesting seven reactive contexts, each wrapped in
  # Shiny's promise-domain and stack-capture machinery. webR runs R in a Web
  # Worker whose stack size comes from the OS, and macOS gives workers a
  # smaller one than Windows, so the identical bundle rendered fine on Windows
  # and blew the stack on macOS - killing R outright, permanently, about a
  # second in. A dead R cannot answer the file-upload handshake either, which
  # is why this first showed up as an upload that never started.
  #
  # Order is load-bearing and unchanged: pre-math filter, then math, then
  # post-math filter. In "raw" mode the post pass is a passthrough over data
  # that was already filtered; in "post_math" mode the pre pass is.
  analysis_pipeline <- reactive({
    req(analyzed_data(), input$selected_measurement)
    plot_trigger()

    measure <- input$selected_measurement
    dat     <- analyzed_data()
    cutoff  <- outlier_fence()
    active  <- !identical(cutoff, "disabled")

    # THE DEPENDENCY ON "Within" IS REGISTERED ONLY WHILE A FENCE IS SELECTED,
    # and that is deliberate rather than an oversight. With no fence, `mode` is
    # not used by anything below, so subscribing to it would mean a redraw every
    # time the operator moved a dropdown that currently governs nothing.
    #
    # Nothing is missed by it. Selecting a fence changes outlier_fence(), which
    # re-runs this reactive, and THAT run registers the dependency - so a later
    # change to "Within" invalidates normally. The condition can only go from
    # not-subscribed to subscribed in the same flush that already recomputes.
    mode <- if (active) outlier_mode() else "raw"

    pre <- if (active && mode == "raw") {
      compute_outlier_filter(dat, measure, cutoff)
    } else {
      list(filtered = dat, outliers = NULL, n_removed = 0L)
    }

    # apply_math_ops returns the data AND what it had to do about
    # missing references, because only the run itself knows: the pre pass
    # above may already have removed rows, and each operation runs on the
    # last one's output. math_note() reports from this, not from a
    # presence check over analyzed_data().
    math_result <- apply_math_ops(pre$filtered, measure, isolate(last_run_math()))
    dat         <- math_result$data

    # WHETHER THE MATH CHANGED THE MEASUREMENT, read from the values rather
    # than from math_ops(). An operation can be skipped for a missing
    # reference, or can rewrite a different column, and either leaves this
    # one untouched. Only the Replicate Data export reads it: a raw-data fence
    # over values the math left alone classified exactly the values exported,
    # and is recorded as post-math (see OUTLIER_TEST_MARKERS).
    math_changed <- !identical(pre$filtered[[measure]], dat[[measure]])

    post <- if (active && mode == "post_math") {
      compute_outlier_filter(dat, measure, cutoff)
    } else {
      list(filtered = dat, outliers = NULL, n_removed = 0L)
    }

    list(data = post$filtered, pre = pre, post = post, mode = mode,
         fence = cutoff, math_fallbacks = math_result$fallbacks,
         math_changed = math_changed)
  })

  # Whichever classification is doing real work, for the info text and the
  # exported outliers CSV.
  #
  # The mode is taken from the pipeline's own run rather than read again here.
  # Reading input$outlier_within a second time could disagree with the pass that
  # actually filtered - they are read in different flushes - and the count shown
  # beside the control would then describe a filter that never ran.
  #
  # THE INCLUDED CONDITIONS ONLY, as every figure and export. The fence runs
  # per Group x Condition over every condition, so an unticked one's outliers
  # were counted beside the control and written to Outliers.csv, though none of
  # its cells is in anything else. Live with the ticks, as the summary is.
  active_outlier_result <- reactive({
    p   <- analysis_pipeline()
    res <- if (identical(p$mode, "post_math")) p$post else p$pre
    if (!is.null(res$outliers)) {
      kept <- res$outliers[res$outliers$raw_Condition %in% included_raw_conditions(), ,
                           drop = FALSE]
      res$outliers  <- if (nrow(kept) > 0) kept else NULL
      res$n_removed <- nrow(kept)
    }
    res
  })


  # --- The levels every tool draws with ---------------------------------------
  #
  # ONE FUNCTION FOR THE SUMMARY AND ALL THREE PLOT BUILDERS, which each carried
  # their own copy of the same re-level, with comments insisting the copies
  # "MUST RESOLVE LEVELS IDENTICALLY". Now they cannot do otherwise.
  #
  # THE DISPLAY IS THE LAST RUN; THE ORDER IS THE OPERATOR'S CURRENT ONE. The
  # frame comes from analysis_pipeline(), which a run produced, so its Condition
  # and Group names are the ones that run resolved. A drag is applied live, as
  # it always was. A rename is not, until Run Analysis, and Run Analysis says
  # so on its own button. So a name renamed since the run keeps drawing under
  # the run's name, placed through its raw conditions where they now sit.
  #
  # Expects `dat` to be the pipeline frame, filtered and droplevels()'d, so it
  # still carries raw_Condition. A plain function, like the builders it serves.
  display_levels <- function(dat) {
    mapping <- condition_mapping()
    raw_of  <- function(col, lv) {
      unique(as.character(dat$raw_Condition[dat[[col]] == lv]))
    }
    conds  <- levels(dat$Condition)
    groups <- levels(dat$Group)
    list(
      condition = order_run_levels(
        conds, mapping$cond_levels,
        setNames(lapply(conds, function(lv) {
          unique(unname(mapping$conds[raw_of("Condition", lv)]))
        }), conds)),
      group = order_run_levels(
        groups, effective_group_levels(),
        setNames(lapply(groups, function(lv) {
          unique(unname(mapping$gl$group_map[raw_of("Group", lv)]))
        }), groups))
    )
  }

  # Recomputes summary stats from transformed per-cell data, filtered to
  # included conditions only. Reactive to checkbox state (not gated by Run
  # Analysis) so the plot and N count update immediately on toggle.
  #
  # Uses across() to avoid a name collision: if the measurement column is
  # "Mean", a flat summarise(Mean = mean(...)) shadows the input column
  # after the first assignment. across() produces uniquely-named intermediates.
  transformed_summary <- reactive({
    req(analysis_pipeline(), input$selected_measurement)

    measure <- input$selected_measurement
    measure_cols <- paste0(measure,
                           c("_Mean", "_SD", "_SEM", "_Median", "_IQR", "_Skewness"))
    inc_raw <- included_raw_conditions()
    req(length(inc_raw) > 0)

    # BOTH AXES ARE RE-LEVELLED HERE, NOT IN analyzed_data(). That reactive is
    # gated on plot_trigger with its body isolate()d, so a level assigned there
    # only takes effect on the next Run Analysis - which is right for the
    # analysis and wrong for a drag. display_levels() reads the drag orders, so
    # this stays reactive to a drag.
    dat <- analysis_pipeline()$data |>
      filter(raw_Condition %in% inc_raw) |>
      mutate(Condition = droplevels(Condition),
             Group     = droplevels(Group))
    lv <- display_levels(dat)

    result <- dat |>
      group_by(Group, Condition) |>
      summarise_measurements(measure) |>
      rename_with(~sub(paste0(measure, "_"), "", .x, fixed = TRUE), all_of(measure_cols)) |>
      relocate(n, .after = SEM) |>
      arrange(Group, Condition)

    # Re-level both factors from display_levels(), which keeps every level
    # present. The old intersect-with-the-live-order rule dropped any level the
    # live order did not name, and factor() then turned those rows into NA -
    # and NA rows do not error, they vanish or draw as a category called NA.
    result |>
      mutate(Condition = factor(Condition, levels = lv$condition),
             Group     = factor(Group,     levels = lv$group))
  })


  # ===========================================================================
  # VISUALIZATION
  # ===========================================================================
  # Builds the summary plot for whichever tool is chosen. Its controls are
  # declared statically in the UI, in the plot settings column beside the
  # preview; the scatter's axis pickers are the one set rendered here.
  #
  # summary_plot_obj() is a stored reactive so the preview and downloadHandler
  # share the same object. All styling controls are reactive (not gated by
  # Run Analysis) so the plot updates immediately when adjusted.
  #
  # The preview and the download are both written by save_figure(), at the
  # export's size in inches, so text sizing on screen is the export's. See
  # preview_spec() in the shared block.
  # ===========================================================================

  # --- The plot builders -----------------------------------------------------
  #
  # ONE REACTIVE, AND THE BUILDERS BELOW IT ARE PLAIN FUNCTIONS.
  #
  # A reactive costs roughly 30 stack frames of promise-domain and stack-capture
  # machinery; a plain call costs one. This chain has already been flattened once
  # because its depth overflowed the WebAssembly worker stack and killed R
  # outright on macOS - see the comment on summary_table - so one reactive per
  # plot type would walk straight back into it.
  #
  # Each builder is defined INSIDE server(), so it closes over input, plot_layers
  # and every reactive it reads. Reading a reactive from a plain function still
  # registers the dependency, because the reactive context is dynamic rather than
  # lexical. The dependency graph is therefore identical to the one this code had
  # as a single reactive.
  #
  # DO NOT HOIST THE input$ READS UP INTO summary_plot_obj(). Several of them are
  # CONDITIONAL - input$facet_spacing is read only inside the side-by-side branch
  # - and a conditional read is a conditional DEPENDENCY. Hoisting them would
  # subscribe the plot to controls that govern nothing in the layout currently
  # showing, so it would redraw every time the operator touched a field the
  # figure cannot see. The reads stay inside the branches that need them.
  # The scatter's two axis pickers, over whatever measurement columns the upload
  # actually produced.
  #
  # RENDERED FROM Measurements(), WHICH IS READ OFF THE COLUMNS rather than
  # rebuilt from the channel and sub-region dimensions. A picker naming a column
  # that does not exist matches nothing, silently, and that is exactly the
  # failure the app removed when the pivot moved upstream. Do not reconstruct
  # these names.
  #
  # THE DEFAULTS ARE THE FIRST TWO DISTINCT COLUMNS, not the selected
  # measurement twice: x against itself is a perfect diagonal with r-squared 1,
  # which looks like a working figure and says nothing.
  output$scatter_axis_picks <- renderUI({
    ms <- Measurements()
    req(length(ms) > 0)

    keep <- function(want, fallback) {
      if (!is.null(want) && nzchar(want) && want %in% ms) want else fallback
    }

    # A RESTORED VALUE OUTRANKS THE INPUT, and only while it is still valid.
    #
    # The override is state R owns, set the moment a restore pushed the rest of
    # the panel. Reading input$scatter_x first would lose the restore: R's copy
    # of an input does not catch up until the browser echoes it, so at the
    # moment this re-renders it may still hold the value the restore was
    # replacing - and rendering that would overwrite the restored figure with
    # the old one, silently.
    #
    # A saved column the current upload does not carry is simply not honoured;
    # keep() falls through to the input and then to the first two distinct
    # measurements. It is never an error - the operator may legitimately restore
    # a settings file onto a different experiment.
    ov <- scatter_axis_override()
    x_sel <- keep(ov$x, keep(input$scatter_x, ms[1]))
    y_sel <- keep(ov$y, keep(input$scatter_y,
                             if (length(ms) > 1) ms[2] else ms[1]))

    # 180px, NOT THE 235 THEY HAD. They sit in the strip above the plot after
    # the title, its size, the size preset and the tool, and the strip is the
    # plot row's fixed width. A long merged name is clipped with an ellipsis in
    # the box and reads in full in the open dropdown (.viz-compact rules).
    #
    # Labelled with the renamed names; the values, and so the saved picks,
    # stay the original column names.
    choices <- measurement_choices(ms, meas_resolution()$shown)
    tagList(
      selectInput("scatter_x", "X measurement", choices = choices,
                  selected = x_sel, width = "180px"),
      selectInput("scatter_y", "Y measurement", choices = choices,
                  selected = y_sel, width = "180px")
    )
  })

  # Top and bottom are withdrawn on the ridgeline, whose guide is a colorbar.
  #
  # THE CHOICES ARE REWRITTEN RATHER THAN THE CONTROL DUPLICATED. Two
  # selectInputs sharing the id `legend_pos` behind two conditionalPanels would
  # put two same-id elements in the document; the browser binds the first and
  # the second silently stops responding. One control, choices rewritten when
  # the tool changes.
  #
  # A value that is no longer offered has to be replaced, not left standing:
  # selectize keeps showing a selection that is not in its list, and the figure
  # would then disagree with the box. build_distribution_plot() coerces it too,
  # which is the half that holds for a settings file carrying "top".
  #
  # THE OPERATOR'S CHOICE IS STATE, AND LEAVING THE RIDGELINE PUTS IT BACK.
  # Entering the ridgeline pushes "right" over a Top or a Bottom, and the
  # browser echoes it. The way out used to select input$legend_pos, which by
  # then held that echo: one visit to the ridgeline moved a comparison legend
  # from Top to Right, silently. legend_pos_chosen is the last value picked on
  # a tool that offers all four, and every push of this control, the reset's
  # and the restore's included, goes through push_legend_pos() and selects from
  # it. input$legend_pos is never read to decide a push (Shiny rulebook, pushing a
  # value to the browser and reading it back).
  legend_pos_chosen   <- reactiveVal(PLOT_DEFAULTS$legend_pos)
  legend_ridge_pushed <- FALSE   # which list the browser was last sent

  push_legend_pos <- function(ridge) {
    chosen <- isolate(legend_pos_chosen())
    legend_ridge_pushed <<- ridge
    if (ridge) {
      updateSelectInput(session, "legend_pos",
        choices  = c("Right" = "right", "Left" = "left"),
        selected = if (chosen %in% c("left", "right")) chosen else "right")
    } else {
      updateSelectInput(session, "legend_pos",
        choices  = c("Top" = "top", "Bottom" = "bottom",
                     "Right" = "right", "Left" = "left"),
        selected = chosen)
    }
  }

  # Only a change of list is pushed. Comparison to Scatter keeps the four
  # choices, and the box already holds the operator's pick.
  observeEvent(input$plot_tool, {
    if (restore_step() != "idle") return()
    ridge <- identical(input$plot_tool, "distribution")
    if (ridge != legend_ridge_pushed) push_legend_pos(ridge)
  }, ignoreInit = TRUE)

  # The operator's pick, into state. One made from the ridgeline's Right and
  # Left is not kept: it places the colorbar, and the choice made for the other
  # tools comes back on the way out.
  #
  # READ FROM legend_pos_pick, NEVER FROM input$legend_pos. Every push moves
  # input$legend_pos as well, and when the operator changes tool faster than R
  # answers, the echo of an earlier push lands after the next tool change and
  # reads as a pick. Measured: seven tool clicks 120 ms apart, a
  # bridge on input$legend_pos keyed on the tool, and a Top legend ended on
  # Right. Only the browser knows which changes were the operator's, so the JS
  # block "Legend position picks" reports those and nothing else. It is an
  # event, not a setting: nothing saves or restores it.
  observeEvent(input$legend_pos_pick, {
    pk <- input$legend_pos_pick
    if (isTRUE(pk$full)) legend_pos_chosen(pk$value)
  })

  # The typed date if it is one, NULL otherwise. One reactive, read by the
  # download gate and by the handler itself, so the button and the file can
  # never disagree about whether the date was acceptable.
  valid_experiment_date <- reactive({
    parse_experiment_date(input$experiment_date)
  })

  # The experiment Save to experiment folder writes into and Load from folder reads from,
  # by its folder's name, or NULL. Sent by the page only after Fiji's server
  # accepted the page's token, so NULL means neither button. A label and
  # nothing more: where a save lands and what a load reads are decided by the
  # server from the token, never by anything R sends.
  save_target <- reactive({
    v <- input$save_target
    if (is.character(v) && length(v) == 1L && !is.na(v) && nzchar(v)) v else NULL
  })

  # A restored pair of axes stops applying the moment the operator picks
  # something else.
  #
  # PROPAGATE THE CHANGE, NOT THE VALUE, AND NEVER GUARD ON restore_step().
  # The obvious guard - "clear it unless a restore is in flight" - does not
  # work here and the reason is already written down elsewhere in this file:
  # restore_step reads "idle" again by the time an echo arrives, so the echo of
  # the value the restore REPLACED would clear the override before the restored
  # value ever landed.
  #
  # input_news() answers the question that can be answered: an id is news only
  # when it exists and differs from what it was last seen to hold. News that
  # matches what the restore asked for is the restore landing; news that does
  # not is the operator moving a picker, and only that clears the override.
  observe({
    vx <- input_news("scatter_x")
    vy <- input_news("scatter_y")
    if (is.null(vx) && is.null(vy)) return()

    ov <- isolate(scatter_axis_override())
    if (is.null(ov)) return()

    x <- if (is.null(vx)) isolate(input$scatter_x) else vx
    y <- if (is.null(vy)) isolate(input$scatter_y) else vy
    if (identical(x, ov$x) && identical(y, ov$y)) return()

    scatter_axis_override(NULL)
  })

  # The frame every tool draws inside is apply_house_theme(), in the shared
  # block, so these three tools and the Multi-replicate analysis figure cannot
  # drift into four slightly different figures.
  #
  # IT NAMES NO AXIS BY ROLE. axis.title.y, axis.text.x and axis.text.y stay
  # with their builders, because a ridgeline puts the measurement on x and the
  # categories on y and a shared rule about "the y axis" would be wrong for it.
  #
  # PARAMETERS RATHER THAN input$ READS, deliberately. A builder states what it
  # is asking for, and every read happens only in the tool that needs it - which
  # is the dependency-graph problem described on the builders below.
  # ---- Palettes, shared by every tool that resolves colors ----------------
  #
  # HOISTED OUT OF build_comparison_plot() so the scatter uses the SAME
  # implementation rather than a second copy. Two copies of a palette function
  # is exactly the drift the shared-block check exists to catch elsewhere in
  # this project - one of them would gain a fix and the other would not.
  #
  # PURE, and that is why these two moved and layer_palette did not: it closes
  # over the figure-wide color choice, which is a comparison-plot control.
  # A BREWER PALETTE RUNS OUT, AND WHAT IT HANDS BACK IS NA.
  #
  # Every ColorBrewer palette has a maximum n - Set2 stops at 8, Pastel1 at 9.
  # Ask for more and RColorBrewer returns only its maximum, ggplot pads the
  # remaining levels with NA, and an NA fill draws a BLANK BAR. No error, and
  # a figure that looks finished with four of its twelve bars missing.
  #
  # Latent until this phase and now reachable in ordinary use: fill used to
  # carry Group, and there are rarely more than a handful of those. "By
  # groups" puts CONDITION on fill, and twelve conditions is a normal
  # experiment. Measured on the 12-condition fixture: Classic 8 colors and 4
  # NAs, Pastel 9 and 3. Viridis and Grayscale are generated rather than
  # tabulated and were already fine at any n.
  #
  # Interpolating the palette across the levels it cannot cover keeps its
  # character and removes the hole. IDENTICAL OUTPUT BELOW THE MAXIMUM: this
  # is the same palette function scale_*_brewer calls internally, so for any n
  # the palette can serve, the ramp is never reached and existing figures do
  # not change.
  # colorRampPalette IS CALLED UNQUALIFIED, DELIBERATELY. Writing
  # grDevices::colorRampPalette made shinylive's scanner treat grDevices as a
  # dependency and bundle a whole package directory for it - measured, the
  # Measurement processing bundle carried one the Multi-replicate analysis
  # bundle did not.
  # grDevices is a base package and is attached in every R session including
  # webR's, so the qualifier bought nothing and cost download weight.
  brewer_values <- function(nm, n) {
    v <- suppressWarnings(scales::brewer_pal(palette = nm)(n))
    v <- v[!is.na(v)]
    if (length(v) < n) v <- colorRampPalette(v)(n)
    v
  }

  # EVERY PALETTE IS RESOLVED TO LITERAL HEX, AND NOTHING USES A ggplot SCALE
  # TO MAP IT. That is what lets four layers carry four independent palettes.
  #
  # ggplot2 allows exactly ONE scale per aesthetic. The bar/box and the violin
  # both want `fill`; the points and the error bars both want `color`. Two
  # aesthetics cannot serve four independent palettes, so the mapping is done
  # here instead: each layer gets a column of ready-made colors and the plot
  # adds scale_*_identity(), which passes them through untouched.
  #
  # The cost is the legend, which an identity scale cannot infer. It is built
  # explicitly further down - see legend_breaks.
  #
  # These return the SAME values the old scale_*_ constructors produced, so a
  # figure whose layers are all left on "match" is unchanged.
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

  # has_guide is passed IN to apply_house_theme() rather than inferred. Whether
  # a legend key means anything is a question only the builder can answer - the
  # comparison plot asks whether some layer encodes group, and a ridgeline has
  # no categorical guide at all. Reserving a legend for an encoding that is not
  # on the panel is the failure this app already fixed once.
  build_comparison_plot <- function() {
    req(transformed_summary(), analysis_pipeline(), input$selected_measurement)

    pd <- PLOT_DEFAULTS  # shorthand; shadows the UI-scope copy deliberately

    measure <- input$selected_measurement
    summ    <- transformed_summary()
    inc_raw <- included_raw_conditions()
    raw     <- analysis_pipeline()$data |>
      filter(raw_Condition %in% inc_raw) |>
      mutate(Condition = droplevels(Condition),
             Group     = droplevels(Group))

    # Re-level raw data from current sortable state (summ inherits its levels
    # from transformed_summary; raw needs its own re-level so dot positions
    # match bar positions after a drag).
    #
    # MUST RESOLVE LEVELS IDENTICALLY TO transformed_summary(). These two frames
    # are drawn on the same axes - a swarm of cells under the bar summarising
    # them - so any divergence here puts the cloud under the wrong bar, with no
    # error and a figure that looks fine. Both call display_levels() on the
    # same filtered frame, which is what makes that structural.
    lv  <- display_levels(raw)
    raw <- raw |>
      mutate(Condition = factor(Condition, levels = lv$condition),
             Group     = factor(Group,     levels = lv$group))

    # READ REACTIVELY, NOT THROUGH isolate(). Under isolate() the plot title did
    # not follow the field: typing one left the figure unchanged until some
    # other control happened to invalidate the plot, which reads as the title
    # being ignored. The cross app reads it plainly and so does this now.
    title   <- input$experiment_title

    # n-label: display the range of per-condition counts
    # Uses n_count_case (n vs N) and n_count_descriptor (custom suffix).
    # Descriptor left blank is the set's own noun (n_unit()); the user can set
    # it to "ROIs", "organoids", etc.
    n_case       <- input$n_count_case %||% pd$n_case
    n_descriptor <- n_unit(input$n_count_descriptor %||% pd$n_descriptor)
    roi_suffix <- if (nchar(trimws(n_descriptor)) > 0) paste0(" ", trimws(n_descriptor))
                  else ""
    n_range <- range(summ$n)
    n_label <- if (n_range[1] == n_range[2]) {
      paste0(n_case, " = ", n_range[1], roi_suffix)
    } else {
      paste0(n_case, " = ", n_range[1], "\u2013", n_range[2], roi_suffix)
    }

    n_groups <- length(unique(summ$Group))

    # ---- Read all styling inputs ----
    plot_type      <- input$plot_type %||% pd$plot_type
    order_mode     <- input$plot_order_mode %||% pd$order_mode
    color_choice   <- input$plot_color %||% pd$color
    grid_choice    <- input$plot_gridlines %||% pd$gridlines
    show_lines     <- isTRUE(input$plot_axis_lines %||% pd$axis_lines)
    border_choice  <- input$plot_border %||% pd$border
    legend_pos     <- input$legend_pos %||% pd$legend_pos
    show_titles    <- isTRUE(input$plot_y_title %||% pd$y_title)
    show_units     <- isTRUE(input$plot_y_units %||% pd$y_units)
    show_errorbars <- isTRUE(input$plot_errorbars %||% pd$errorbars)
    show_dots      <- isTRUE(input$plot_dots %||% pd$dots)
    show_n         <- isTRUE(input$plot_n_count %||% pd$n_count)
    show_y_values  <- isTRUE(input$plot_y_values %||% pd$y_values)
    y_percent      <- isTRUE(input$plot_y_percent %||% pd$y_percent)
    show_legend    <- isTRUE(input$plot_legend %||% pd$legend)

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
    dot_alpha     <- num_or(input$dot_opacity, pd$dot_opacity, 0, 1)
    errbar_cap    <- num_or(input$errbar_cap_width, pd$errbar_cap)
    swarm_frac    <- num_or(input$swarm_width, pd$swarm_width)
    violin_alpha  <- num_or(input$violin_opacity, pd$violin_opacity, 0, 1)
    # FROM SERVER STATE, NOT FROM THE CHECKBOX. This is the whole point of
    # plot_layers: the figure must not depend on the browser having echoed
    # back a value R pushed it. See plot_layers in the declarations above.
    inc_viol      <- isTRUE(plot_layers$violin)
    col_points    <- isTRUE(input$color_points_by_group %||%
                            pd$color_points_by_group)
    col_violin    <- isTRUE(input$color_violin_by_group %||%
                            pd$color_violin_by_group)
    col_mean      <- isTRUE(input$color_mean_by_group %||%
                            pd$color_mean_by_group)
    show_mean_mk  <- isTRUE(input$mean_marker %||% pd$mean_marker)
    pal_points    <- input$points_color %||% pd$points_color
    pal_violin    <- input$violin_color %||% pd$violin_color
    pal_mean      <- input$mean_color   %||% pd$mean_color

    # Neutral fallbacks for a layer that has opted out of its color scale.
    # Falls back to "dark" if a settings file names a tone this build lacks - a
    # missing tone must not blank every mark on the figure.
    ntone          <- NEUTRAL_TONES[[input$neutral_tone %||% pd$neutral_tone]] %||%
                        NEUTRAL_TONES$dark
    NEUTRAL_MARK   <- ntone$mark
    NEUTRAL_VIOLIN <- ntone$violin

    # PARSED THROUGH A LENGTH GUARD, WHICH IS NOT DECORATION. See
    # parse_axis_number(): as.numeric(NULL) is numeric(0), not NA, and a test on
    # it fails with "missing value where TRUE/FALSE needed" - taking the whole
    # plot with it. input$y_min is only ever "" rather than NULL once the plot
    # panel has rendered, but the download handler calls summary_plot_obj()
    # directly and can reach it before that.
    y_min_val <- parse_axis_number(input$y_min)
    y_max_val <- parse_axis_number(input$y_max)

    # ---- Derived theme elements ----
    # The palette, as EITHER a fill or a color scale.
    #
    # The legend variable rides `fill` on the bars, boxes and violins, and
    # `color` on the individual points when those are colored. ggplot2 allows
    # one scale per aesthetic, so those are two scales - same variable, same
    # palette. THEY MUST SHARE A NAME OR GGPLOT DRAWS TWO IDENTICAL LEGENDS
    # side by side rather than merging them, which is why the name is a
    # parameter rather than a literal: in "By groups" mode the fill is
    # Condition, not Group, and a hardcoded "Group" would be both wrong and
    # unmergeable the moment the two callers disagreed.
    #
    # One definition serving both aesthetics so they cannot drift.

    # A layer's palette choice, with "match" deferring to the figure-wide one.
    layer_palette <- function(choice, levels) {
      nm <- if (is.null(choice) || identical(choice, "match")) color_choice
            else choice
      setNames(palette_values(nm, length(levels)), levels)
    }

    # The gridlines, axis lines, ticks and panel border are in
    # apply_house_theme() - they name no axis by role and every tool wants the
    # same ones. What stays here is the half that DOES name an axis.
    #
    # y_title_el IS THE MEASUREMENT-AXIS TITLE, and it stays because "the
    # measurement axis" is not always y. On a ridgeline the measurement is on x
    # and the categories are on y, so a shared helper that wrote axis.title.y
    # would label the stack of condition names with the measurement's name.
    y_title_el   <- if (show_titles) element_text(size = y_size_pt, color = "black",
                                                   margin = margin(r = 0.6 * y_size_pt))
                    else element_blank()

    dodge_w <- bar_w + 0.02

    # ---- Build plot ----
    #
    # ONE LAYER STACK, NOT ONE PER PLOT TYPE.
    #
    # Three near-identical branches stood here, each rebuilding the whole plot
    # from scratch, and they had drifted: the error bars existed only in the bar
    # branch, so ticking "Error bars" on Box or Violin did nothing and said
    # nothing. They belong on those types especially - a box or violin shows the
    # per-CELL distribution while every statistic this app reports is Mean and
    # SEM, and drawing them on top is what stops a reader taking the box for the
    # summary.
    #
    # The plot type now decides only WHICH MAIN GEOM is drawn. Every overlay -
    # points, violin, error bars, mean marker - is added once, from one place,
    # for all three types.
    #
    # --- Order mode: which variable maps to x, and which is dodged inside it --
    #   "conditions"  x = Condition, fill = Group   (default dodged layout)
    #   "groups"      x = Group,     fill = Condition (the same layout, swapped)
    #   "separated"   x = Condition, fill = Group, group blocks laid out along
    #                 a continuous axis rather than dodged inside a slot
    by_groups    <- identical(order_mode, "groups")
    by_separated <- identical(order_mode, "separated")

    if (by_groups) {
      x_var    <- "Group"
      fill_var <- "Condition"
    } else {
      x_var    <- "Condition"
      fill_var <- "Group"
    }
    n_fill   <- length(unique(summ[[fill_var]]))
    draw_as  <- plot_type

    # --- Resolve every layer's color into the data ---------------------------
    #
    # One column per layer, holding the literal color each row should be drawn
    # in. A layer whose "Color by group" tick is off gets the neutral tone
    # repeated, which is how it opts out without needing a second code path.
    #
    # The legend variable is fill_var in the two dodged modes and Group in the
    # side-by-side one, where Group is carried by position instead.
    legend_var  <- if (by_separated) "Group" else fill_var
    lv_levels   <- levels(summ[[legend_var]])
    if (is.null(lv_levels)) lv_levels <- sort(unique(as.character(summ[[legend_var]])))

    main_cols   <- layer_palette("match",    lv_levels)   # bar / box
    points_cols <- layer_palette(pal_points, lv_levels)
    violin_cols <- layer_palette(pal_violin, lv_levels)
    mean_cols   <- layer_palette(pal_mean,   lv_levels)

    # Looks a row's legend value up in a palette, or hands back a single fixed
    # color when the layer is neutral.
    col_of <- function(df, pal, on, neutral) {
      if (!on) return(rep(neutral, nrow(df)))
      unname(pal[as.character(df[[legend_var]])])
    }

    summ$.main_col <- col_of(summ, main_cols,   TRUE,     NEUTRAL_MARK)
    summ$.mean_col <- col_of(summ, mean_cols,   col_mean, "black")
    raw$.pt_col    <- col_of(raw,  points_cols, col_points, NEUTRAL_MARK)
    raw$.vi_col    <- col_of(raw,  violin_cols, col_violin, NEUTRAL_VIOLIN)
    # .main_col GOES ON BOTH FRAMES. The bar reads summ, the box reads raw, and
    # they are the same layer as far as the palette is concerned - putting it
    # only on summ left the box plot aborting with "object '.main_col' not
    # found", which surfaces as a failure to build the plot at all.
    raw$.main_col  <- col_of(raw,  main_cols,   TRUE,     NEUTRAL_MARK)

    if (by_separated) {
      # ----- Side-by-side: Group encoded by POSITION on a continuous axis -----
      #
      # WHY THIS LAYOUT EXISTS. Dodging puts Group inside a condition's slot and
      # distinguishes the members by fill. Switch every "Color by group" tick
      # off and that distinction is gone - the bars are adjacent and identical.
      # Position is the one encoding that survives an entirely neutral figure,
      # and it is what published figures reach for when color is spoken for.
      #
      # EVERY LAYER NEEDS AN EXPLICIT group=. On a continuous x axis ggplot
      # cannot infer grouping, and without it a violin collapses into one shape
      # spanning the whole axis - silently, with no warning and a plausible
      # picture. Measured in the cross app; it is the single most expensive trap
      # in this branch.
      facet_gap   <- num_or(input$facet_spacing, pd$facet_spacing)

      # THIS APP'S GROUPS ARE NOT INDEPENDENT OF ITS CONDITIONS. cond_group maps
      # each condition to exactly ONE group, so only n_conditions of the
      # n_conditions x n_groups grid cells are ever populated, and a layout
      # over the full grid would be mostly holes. See block_slots().
      cell_pos <- block_slots(summ, dodge_w, facet_gap)
      xy      <- cell_pos[, c("Condition", "Group", "x_pos")]
      summ_s  <- merge(summ, xy, by = c("Condition", "Group"))
      raw_s   <- merge(raw,  xy, by = c("Condition", "Group"))

      # One label slot per bar, which is what Auto sizes the angle against.
      # Auto measures the names as wrapped upright (see wrap_label()), and an
      # angled name then goes on its longer line (see wrap_x_label()).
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

      show_violin <- inc_viol || draw_as == "violin"
      draw_swarm  <- show_dots

      p <- ggplot() +
        scale_x_continuous(breaks = cell_pos$x_pos, labels = x_labels,
                           expand = expansion(0)) +
        block_x_extent(cell_pos$x_pos)

      # Every layer reads its own pre-resolved color column, so each carries
      # its own palette without competing for a scale. See the scales section.

      # (a) main filled geom
      if (draw_as == "bar") {
        p <- p + geom_col(
          data = summ_s, aes(x = x_pos, y = Mean, fill = .main_col),
          width = bar_w, color = "black", linewidth = 0.3 * lw)
      } else if (draw_as == "box") {
        p <- p + geom_boxplot(
          data = raw_s,
          aes(x = x_pos, y = .data[[measure]], fill = .main_col, group = x_pos),
          width = bar_w, color = "black", linewidth = 0.3 * lw, outlier.shape = NA)
      }

      # (b) violin, same single implementation as the dodged branch
      if (show_violin) {
        p <- p + geom_violin(
          data = raw_s,
          aes(x = x_pos, y = .data[[measure]], fill = .vi_col, group = x_pos),
          width = bar_w, colour = VIOLIN_OUTLINE, alpha = violin_alpha,
          linewidth = 0.3 * lw, scale = "width", trim = TRUE)
      }

      # (c) individual cells. No dodge.width here: each slot already has its own
      # x_pos, so the swarm spreads about that position directly and the
      # allowance is the bar width rather than a share of a dodged slot.
      if (draw_swarm) {
        spread_w <- (bar_w * swarm_frac) / 2
        p <- p + geom_quasirandom(
          data = raw_s,
          mapping = aes(x = x_pos, y = .data[[measure]], colour = .pt_col,
                        group = x_pos),
          inherit.aes = FALSE, width = spread_w, method = "quasirandom",
          size = dot_sz * lw, alpha = dot_alpha, shape = 16)
      }

      # (d) error bars
      if (show_errorbars) {
        p <- p + geom_errorbar(
          data = summ_s,
          aes(x = x_pos, ymin = Mean - SEM, ymax = Mean + SEM, group = x_pos,
              colour = .mean_col),
          width = errbar_cap, linewidth = 0.45 * lw)
      }

      # (e) the mean crossbar, on the same terms as the dodged branch
      if (show_errorbars && show_mean_mk && draw_as != "bar") {
        p <- p + geom_errorbar(
          data = summ_s,
          aes(x = x_pos, ymin = Mean, ymax = Mean, group = x_pos,
              colour = .mean_col),
          width = bar_w * 0.7, linewidth = 0.7 * lw)
      }

    } else {

    # One label slot per category on the axis, wrapped as drawn.
    x_labels <- wrap_label(levels(droplevels(summ[[x_var]])))
    n_slots  <- length(x_labels)
    x_angle  <- label_angle(x_choice, x_labels, x_size_pt, fig$width, n_slots)
    blk      <- NULL

    # EVERY LAYER SITS AT ITS MEMBER'S CENTRE FROM dodge_slots(), one width for
    # all of them, and none uses position_dodge() - see dodge_slots() for why.
    # The blank layer trains the discrete axis first, so the slots are labelled
    # with the categories rather than numbered 1, 2, 3.
    #
    # THE SCALE WRAPS THE LABELS IT DRAWS, and the categories stay the names:
    # every layer places its marks by the unwrapped level, so a wrap cannot
    # merge two conditions.
    p <- ggplot() + geom_blank(data = summ, aes(x = .data[[x_var]], y = Mean)) +
      scale_x_discrete(labels = function(x) wrap_x_label(x, x_angle))

    slots    <- dodge_slots(summ, x_var, fill_var, dodge_w)
    n_max    <- max(slots$n)
    mark_w   <- bar_w / n_max
    summ$.xd <- dodge_x(summ, slots, x_var, fill_var)
    raw$.xd  <- dodge_x(raw,  slots, x_var, fill_var)

    # (a) Main filled geom.
    #
    # THERE IS NO "violin" BRANCH HERE, DELIBERATELY. Choosing the Violin plot
    # type and ticking the Violin checkbox used to build two DIFFERENT layers,
    # with different outlines and no opacity control on one of them, so the same
    # figure looked different depending on which route produced it. The plot
    # type now means only "no bar or box underneath" and the violin is drawn by
    # the one implementation in (b), whichever way it was asked for.
    if (draw_as == "bar") {
      p <- p + geom_col(
        data = summ, aes(x = .xd, y = Mean, fill = .main_col, group = .xd),
        color = "black", linewidth = 0.3 * lw, width = mark_w)
    } else if (draw_as == "box") {
      p <- p + geom_boxplot(
        data = raw,
        aes(x = .xd, y = .data[[measure]], fill = .main_col, group = .xd),
        width = mark_w, color = "black", linewidth = 0.3 * lw,
        outlier.shape = NA)
    }

    # (b) The violin. ONE implementation, reached two ways: the Violin
    # checkbox, or the Violin plot type (which is exactly "this, with nothing
    # underneath"). The outline is always VIOLIN_OUTLINE; the body takes the
    # Group fill, or a neutral grey when the operator has switched that off.
    show_violin <- inc_viol || draw_as == "violin"
    if (show_violin) {
      # ONE FORM, NOT TWO. The neutral case is not a separate geom_violin
      # call with a fixed fill: the fill comes from .vi_col either way, which is
      # the neutral tone repeated when the tick is off.
      p <- p + geom_violin(
        data = raw,
        aes(x = .xd, y = .data[[measure]], fill = .vi_col, group = .xd),
        width = mark_w, colour = VIOLIN_OUTLINE,
        alpha = violin_alpha, linewidth = 0.3 * lw,
        scale = "width", trim = TRUE)
    }

    # (c) Individual cells, spread by local density so the cloud follows the
    # violin's shape rather than a packing artifact.
    #
    # position_jitterdodge(jitter.width = 0.1) STOOD HERE, and 0.1 is an
    # ABSOLUTE x distance: the slot each group occupies narrows as groups are
    # added, so a spread that looked right with two groups overlaps its
    # neighbour with four. The swarm width is a fraction of its own slot now.
    #
    # geom_quasirandom's `width` is a HALF-width - measured in the cross app,
    # 0.18 produced a 0.352 total spread - so it takes half the slot allowance.
    #
    # THE PACKED BEESWARM IS NOT AN OPTION, and that is settled by measurement
    # in the cross app rather than taste: its envelope follows how many points
    # had to fit side by side, not the density, so a block of tied values became
    # a straight bar exactly where the violin is narrowest.
    #
    # THE SLOT IS THE MEMBER'S SHARE, dodge_w / n_max, the same for every
    # member. It was dodge_w / n_fill, the number of groups in the whole figure,
    # which with each condition in one group made every swarm a narrow strip
    # inside a full-width violin.
    draw_swarm <- show_dots
    if (draw_swarm) {
      slot_w   <- dodge_w / n_max
      spread_w <- (slot_w * swarm_frac) / 2

      # The color comes from .pt_col, which is the points palette per group or
      # the neutral tone repeated. One form rather than the two branches this
      # used to need.
      p <- p + geom_quasirandom(
        data = raw,
        mapping = aes(x = .xd, y = .data[[measure]], colour = .pt_col,
                      group = .xd),
        inherit.aes = FALSE, width = spread_w, method = "quasirandom",
        size = dot_sz * lw, alpha = dot_alpha, shape = 16)
    }

    # (d) Error bars, Mean ± SEM, on every plot type.
    #
    # BLACK BY DEFAULT, AND THE ARGUMENT FOR THAT STILL STANDS. An error bar is
    # a statement about uncertainty in the summary, not a category, so coloring
    # it by group encodes nothing the position does not already say. It is
    # colorable because the operator asked for it; color_mean_by_group defaults
    # to FALSE so the figure is unchanged unless they opt in.
    if (show_errorbars) {
      p <- p + geom_errorbar(
        data = summ,
        aes(x = .xd, ymin = Mean - SEM, ymax = Mean + SEM, group = .xd,
            colour = .mean_col),
        width = errbar_cap / n_max, linewidth = 0.45 * lw)
    }

    # (e) The mean marker: a wide horizontal crossbar at the mean.
    #
    # NOT DRAWN ON A BAR, whatever the tick says. A bar's top edge IS the mean,
    # so a crossbar there draws a line along an edge that is already on the
    # figure. The control is hidden on that plot type for the same reason, and
    # this guard is the half that holds when a settings file arrives carrying
    # mean_marker = TRUE alongside plot_type = "bar".
    #
    # On box and violin it is the only mark showing the mean at all - those
    # geoms show a median and a density respectively, neither of which is what
    # this app summarises or exports.
    if (show_errorbars && show_mean_mk && draw_as != "bar") {
      p <- p + geom_errorbar(
        data = summ,
        aes(x = .xd, ymin = Mean, ymax = Mean, group = .xd,
            colour = .mean_col),
        width = mark_w * 0.7, linewidth = 0.7 * lw)
    }

    }  # end of the dodged branch

    # ---- Scales and legend ----
    #
    # A SCALE IS ADDED ONLY WHEN SOME LAYER ACTUALLY MAPS THAT AESTHETIC.
    # Adding one otherwise reserves a legend guide for a variable nothing on the
    # panel encodes - which shows colored keys beside an entirely black
    # figure.
    #
    # Group rides `fill` on the bar, box or violin. The violin only counts when
    # it is actually filled by group rather than left neutral. It rides `color`
    # on the points, and only when their own tick is on.
    fills_by_group   <- draw_as %in% c("bar", "box") || (show_violin && col_violin)
    colors_by_group <- (draw_swarm && col_points) || col_mean

    # BOTH IDENTITY SCALES ARE ALWAYS ADDED, because every layer now maps a
    # color column whether or not it is group-colored - a neutral layer maps
    # a column of one repeated value. Without the scale ggplot would treat those
    # hex strings as categories and invent a palette for them.
    #
    # THE LEGEND HAS TO BE BUILT BY HAND. An identity scale passes values
    # through and infers no guide, so the keys are named explicitly.
    #
    # ONE LAYER CARRIES THE LEGEND, chosen by precedence: the main geom if it is
    # drawn, else the violin, else the points. With three independent palettes
    # there is no single set of colors that describes them all, and drawing one
    # legend per layer would put three near-identical blocks beside the panel.
    # The legend keys the mark a reader looks at first.
    legend_aes <- if (draw_as %in% c("bar", "box")) "fill"
                  else if (show_violin && col_violin) "fill"
                  else if (draw_swarm && col_points) "colour"
                  else NA_character_

    legend_pal <- switch(legend_aes %||% "",
                         "fill"   = if (draw_as %in% c("bar", "box")) main_cols
                                    else violin_cols,
                         "colour" = points_cols,
                         NULL)

    # THE GROUPS ARE NAMED ONCE, by the colored legend or by the row under the
    # axis. By groups has neither to choose: its legend keys the conditions.
    names_as <- input$group_names_as %||% pd$group_names_as
    has_group_guide <- !is.na(legend_aes) && n_fill > 1 &&
                       (fills_by_group || colors_by_group) &&
                       (by_groups || identical(names_as, "legend"))

    # The Legend tick decides whether they are named at all. A legend would key
    # nothing when no mark is colored by group, so the row names them then,
    # whichever was chosen.
    if (by_separated && (has_group_guide || !show_legend)) blk <- NULL

    # Groups dodged inside each condition, with no legend naming them: name each
    # member on the group row instead. See dodge_members().
    if (show_legend && !by_separated && !by_groups && n_fill > 1 &&
        !has_group_guide) {
      blk <- dodge_members(slots, bar_w)
      # Wrapped after dodge_members() merges neighbours by name, never before.
      if (!is.null(blk)) blk$label <- wrap_label(blk$label)
    }

    # The legend's keys are group names too, wrapped the same way.
    key_names <- wrap_label(names(legend_pal))
    guide_for <- function(aes_name) {
      if (has_group_guide && identical(aes_name, legend_aes)) {
        legend_guide(key_names, grp_size_pt, fig$width, legend_pos)
      } else "none"
    }
    p <- p +
      scale_fill_identity(guide = guide_for("fill"),
                          breaks = if (identical(legend_aes, "fill")) unname(legend_pal),
                          labels = if (identical(legend_aes, "fill")) key_names) +
      scale_colour_identity(guide = guide_for("colour"),
                            breaks = if (identical(legend_aes, "colour")) unname(legend_pal),
                            labels = if (identical(legend_aes, "colour")) key_names)

    p <- p +
      labs(
        x = NULL,
        y = {
          ytitle <- input$y_axis_title
          units  <- input$plot_units
          label  <- if (!is.null(ytitle) && nchar(trimws(ytitle)) > 0)
            trimws(ytitle)
          else
            meas_label(measure)
          if (show_units && !is.null(units) && nchar(trimws(units)) > 0)
            paste0(label, " (", trimws(units), ")")
          else
            label
        }
      )

    # THE SHARED THEME GOES ON FIRST, AND THAT ORDER IS LOAD-BEARING.
    # apply_house_theme() calls theme_classic(), which REPLACES the theme
    # wholesale rather than adding to it. Any theme() set before it is silently
    # erased - the figure simply comes back with default fonts and no explanation.
    p <- apply_house_theme(
      p,
      title       = title,        title_pt  = title_size_pt,
      axis_pt     = y_ax_size_pt, strip_pt  = x_size_pt,
      legend_pt   = grp_size_pt,  n_pt      = n_size_pt,
      grid_choice = grid_choice,  show_lines = show_lines,
      border_choice = border_choice,
      show_legend = show_legend,  has_guide = has_group_guide,
      legend_pos  = legend_pos,
      subtitle    = if (show_n) n_label else NULL
    )

    # The axis half, which CANNOT be shared: every element here names y as the
    # measurement axis and x as the category axis, and a ridgeline swaps them.
    x_hjust <- if (x_angle == 0) 0.5 else 1
    x_vjust <- if (x_angle == 0) 1 else if (x_angle == 90) 0.5 else 1
    p <- p +
      theme(
        axis.title.y     = y_title_el,
        axis.text.x      = element_text(angle = x_angle, hjust = x_hjust,
                                        vjust = x_vjust,
                                        size = x_size_pt, color = "black"),
        axis.text.y      = if (show_y_values)
          element_text(size = y_ax_size_pt, color = "black") else element_blank()
      )

    # ---- The y axis: set limits, and the truncation if one is typed --------
    #
    # FROM WHAT IS DRAWN. The scale used to find its range from the layers and
    # expand it; the limits are worked out here instead, from the same values,
    # so they can be exact and a truncation knows where its gap falls. Bars
    # anchor the floor at their base; box, violin and any swarm get a little
    # room below so the lowest cells are not clipped at the axis.
    y_ext <- c(if (draw_as == "bar") c(0, summ$Mean),
               if (show_errorbars) c(summ$Mean - summ$SEM, summ$Mean + summ$SEM),
               if (draw_swarm || show_violin || draw_as == "box") raw[[measure]])
    plan <- y_axis_auto(y_ext, draw_as == "bar", y_min_val, y_max_val,
                        input$y_cut_from, input$y_cut_to,
                        pd$y_cut_share)
    p <- p + scale_y_continuous(breaks = plan$breaks,
                                labels = axis_value_labels(y_percent)) +
      y_axis_coord(plan)

    # The truncation mark, for save_figure() to draw; see add_axis_cut().
    if (!is.null(plan$cut)) {
      p@meta$fluoromap_cut <- list(npc = plan$npc, lw = 0.45 * lw)
    }

    # THE GROUP ROW, recorded for save_figure() to draw under the axis: the
    # side-by-side blocks, or the dodged members when nothing else names the
    # groups. finish_figure() ignores fewer than two.
    if (!is.null(blk)) {
      p@meta$fluoromap_blocks <- list(blocks = blk, size_pt = grp_size_pt,
                                      lw = 0.45 * lw)
    }

    p
  }

  # =========================================================================
  # TOOL 2 - DISTRIBUTION (ridgeline)
  # =========================================================================
  # Answers "what shape is this distribution", which is the question per-cell
  # measurement exists to answer and that a violin only hints at.
  #
  # THE ASSIGNMENT, AND WHY IT COLLIDES WITH NOTHING:
  #
  #   x    = the measurement
  #   y    = one row per Group x Condition pair
  #   fill = the measurement VALUE, as a CONTINUOUS gradient
  #
  # Nothing here encodes a category by color. That is what lets this tool
  # coexist with the comparison plot's identity scales and the scatter's, under
  # the one-scale-per-aesthetic rule: those two spend fill and color on Group
  # and Condition, and this one spends fill on a continuous variable instead.
  # Group is carried by the ROW LABEL.
  #
  # IT ADDS ITS OWN FILL SCALE when the fill is a gradient, so
  # apply_house_theme() must never add one. A solid fill adds none.
  build_distribution_plot <- function() {
    req(analysis_pipeline(), input$selected_measurement)

    pd <- PLOT_DEFAULTS

    measure <- input$selected_measurement
    inc_raw <- included_raw_conditions()
    req(length(inc_raw) > 0)

    dat <- analysis_pipeline()$data |>
      filter(raw_Condition %in% inc_raw) |>
      mutate(Condition = droplevels(Condition),
             Group     = droplevels(Group))

    # SAME LEVEL RESOLUTION AS THE COMPARISON PLOT. Both read the drag orders,
    # and a tool that resolved them differently would order its rows differently
    # from the bars next door with nothing on screen to say why. One function,
    # display_levels(), so they cannot.
    lv  <- display_levels(dat)
    dat <- dat |>
      mutate(Condition = factor(Condition, levels = lv$condition),
             Group     = factor(Group,     levels = lv$group))

    # ---- Styling reads ----
    title        <- input$experiment_title
    show_titles  <- isTRUE(input$plot_y_title   %||% pd$y_title)
    show_units   <- isTRUE(input$plot_y_units   %||% pd$y_units)
    show_values  <- isTRUE(input$plot_y_values  %||% pd$y_values)
    y_percent    <- isTRUE(input$plot_y_percent %||% pd$y_percent)
    show_n       <- isTRUE(input$plot_n_count   %||% pd$n_count)
    show_legend  <- isTRUE(input$plot_legend    %||% pd$legend)
    n_case       <- input$n_count_case          %||% pd$n_case
    n_descriptor <- n_unit(input$n_count_descriptor %||% pd$n_descriptor)

    title_size_pt <- num_or(input$plot_title_size, pd$title_size)
    y_size_pt     <- num_or(input$y_font_size, pd$y_title_size)
    y_ax_size_pt  <- num_or(input$y_axis_text_size, pd$y_axis_size)
    x_size_pt     <- num_or(input$x_font_size, pd$x_size)
    grp_size_pt   <- num_or(input$group_font_size, pd$group_size)

    grid_choice   <- input$plot_gridlines %||% pd$gridlines
    show_lines    <- isTRUE(input$plot_axis_lines %||% pd$axis_lines)
    border_choice <- input$plot_border    %||% pd$border
    legend_pos    <- input$legend_pos     %||% pd$legend_pos

    palette_name  <- input$dist_palette    %||% pd$dist_palette
    overlap       <- num_or(input$dist_overlap, pd$dist_overlap)
    show_baseline <- isTRUE(input$dist_baselines %||% pd$dist_baselines)

    # A PERCENT ON THE CONTROL, A FRACTION IN THE GEOM. Clamped as well as
    # divided: a hand-edited settings file carrying 400 would otherwise draw
    # nothing at all, and an empty panel is the hardest kind of wrong to read.
    trim_pct   <- suppressWarnings(as.numeric(num_or(input$dist_trim_pct, pd$dist_trim_pct)))
    if (length(trim_pct) != 1L || is.na(trim_pct)) trim_pct <- pd$dist_trim_pct
    min_height <- max(0, min(trim_pct, 25)) / 100

    # THE SMOOTHING MULTIPLIER, AND WHY EXACTLY 1 TAKES A DIFFERENT PATH.
    #
    # At 1 the bandwidth argument is omitted entirely and ggridges applies its
    # own joint-bandwidth rule, so the default figure is what it always was
    # rather than a close approximation of it. Any other value multiplies the
    # bandwidth this app computes the same way - the mean of each row's
    # bw.nrd0 - which is what ggridges itself picks across the rows.
    smooth_mult <- suppressWarnings(as.numeric(num_or(input$dist_smoothing, pd$dist_smoothing)))
    if (length(smooth_mult) != 1L || is.na(smooth_mult) || smooth_mult <= 0) {
      smooth_mult <- pd$dist_smoothing
    }
    smooth_mult <- max(0.2, min(smooth_mult, 5))

    # SAME LENGTH GUARD AS y_min/y_max, AND FOR THE SAME REASON.
    # as.numeric("") is numeric(0), not NA; !is.na() on it yields logical(0),
    # and `if (logical(0))` errors and takes the whole plot with it.
    parse_num <- function(x) {
      v <- suppressWarnings(as.numeric(x))
      if (length(v) != 1L) NA_real_ else v
    }
    x_min_val <- parse_num(input$y_min)
    x_max_val <- parse_num(input$y_max)
    has_xlim  <- !is.na(x_min_val) || !is.na(x_max_val)

    # ---- One row per Group x Condition pair -----------------------------
    #
    # DEGENERATE ROWS ARE DROPPED AND NAMED, NOT DROPPED SILENTLY.
    # density() needs at least two finite values and a non-zero spread; a
    # condition where every cell measured the same number, or where one cell
    # survived the outlier filter, produces no curve. A row that simply vanished
    # would be indistinguishable from a condition that was never in the file.
    stats <- dat |>
      group_by(Group, Condition) |>
      summarise(n       = sum(is.finite(.data[[measure]])),
                spread  = {
                  v <- .data[[measure]][is.finite(.data[[measure]])]
                  if (length(v) < 2) 0 else diff(range(v))
                },
                .groups = "drop")

    drawable <- stats$n >= 2 & stats$spread > 0
    skipped  <- stats[!drawable, , drop = FALSE]
    stats    <- stats[drawable, , drop = FALSE]
    shiny::validate(shiny::need(nrow(stats) > 0, paste0(
      "No curve can be drawn. Every condition has too few selections or only one value")))

    # GROUP GOES IN THE LABEL, NOT ON A COLOR SCALE - it is the whole reason
    # this tool needs no categorical aesthetic. Prefixed only when there is more
    # than one group: build_group_lookup() fills an unnamed group with
    # "Group 1", so with a single group the prefix would add a meaningless word
    # to every row rather than distinguishing anything.
    multi_group <- nlevels(dat$Group) > 1
    roi_suffix  <- if (nchar(trimws(n_descriptor)) > 0)
                     paste0(" ", trimws(n_descriptor)) else ""

    stats$.base <- if (multi_group) {
      paste0(as.character(stats$Group), " – ", as.character(stats$Condition))
    } else {
      as.character(stats$Condition)
    }
    # The N-count tick governs the row labels here, because this tool has no
    # corner annotation for it to govern - see the n note further down.
    stats$.row <- if (show_n) {
      paste0(stats$.base, " (", n_case, " = ", stats$n, roi_suffix, ")")
    } else {
      stats$.base
    }

    dat <- dat |>
      inner_join(stats[, c("Group", "Condition", ".row")],
                 by = c("Group", "Condition")) |>
      filter(is.finite(.data[[measure]]))

    # ROW ORDER IS REVERSED ON PURPOSE. A discrete y scale puts its FIRST level
    # at the BOTTOM, so feeding the drag order straight in prints the operator's
    # list upside down. Reversing the levels makes the topmost row the first
    # item they arranged, which is the only reading that matches the control.
    row_order <- stats[order(stats$Group, stats$Condition), ".row", drop = TRUE]
    dat$.row  <- factor(dat$.row, levels = rev(row_order))

    # THE ROWS AS DRAWN, BROKEN THE WAY THE COMPARISON PLOT'S AXIS IS: the
    # group and the condition each start a line, and wrap_label() holds each
    # name to LABEL_WRAP_CHARS a line. Run together on one line, a group, a
    # separator, a condition and a count took most of a single-column figure's
    # width; the squeezed panel pushed the centred title off the right edge,
    # and longer names pushed the right-hand ridges off it too.
    #
    # THE COUNT STAYS ON THE NAME'S LAST LINE. The limit is on the name. Given a
    # line of its own whenever the two passed the limit together, the count
    # doubled the height of every "Condition12 (n = 25)", and the labels of a
    # figure that fitted shrank to make room for lines it did not need.
    #
    # A lookup from the row's own name, which stays unwrapped because it places
    # the row's data - two names that wrapped to the same text would otherwise
    # share one row.
    lab_base <- wrap_label(as.character(stats$Condition))
    if (multi_group) {
      lab_base <- paste0(wrap_label(as.character(stats$Group)), " ",
                         intToUtf8(0x2013), "\n", lab_base)
    }
    row_labs <- setNames(if (show_n) {
      paste0(lab_base, " (", n_case, " = ", stats$n, roi_suffix, ")")
    } else {
      lab_base
    }, stats$.row)
    row_label <- function(b) {
      l <- unname(row_labs[b])
      ifelse(is.na(l), b, l)
    }

    # ---- Build ----------------------------------------------------------
    #
    # SOLID OR GRADIENT. A gradient maps the value onto fill; a solid fill maps
    # nothing, adds no scale and offers no legend.
    #
    # after_stat(x) IS THE CURRENT SPELLING. stat(x) and ..x.. are deprecated in
    # ggplot2 4.x and warn into a console shinylive already paints entirely red,
    # so the warning would never be seen.
    solid <- identical(palette_name, "solid")
    lw    <- line_scale(y_ax_size_pt)
    p <- if (solid) {
      ggplot(dat, aes(x = .data[[measure]], y = .row))
    } else {
      ggplot(dat, aes(x = .data[[measure]], y = .row, fill = after_stat(x)))
    }

    # BASELINES GO ON FIRST, UNDER THE RIDGES.
    #
    # Drawn as a layer rather than as panel.grid.major.y, for two reasons. The
    # gridline is governed by the figure-wide Gridlines dropdown, which an
    # operator may well want off while still needing these; and a gridline is
    # drawn behind the panel but ALSO behind nothing else, so at high overlap it
    # would be buried under the curve of the row below rather than reading as
    # that row's own floor.
    #
    # yintercept comes from the factor's integer positions, which is what a
    # discrete scale maps each row to.
    if (show_baseline) {
      p <- p + geom_hline(yintercept = seq_along(levels(dat$.row)),
                          colour = "grey75", linewidth = 0.3 * lw)
    }

    # THE ARGUMENTS ARE A LIST SO THAT "NO BANDWIDTH" CAN BE AN OMISSION.
    # stat_density_ridges applies its own rule only when the argument is absent,
    # and there is no value that means "unset". The list holds plain values and
    # no aes(), which is never assembled programmatically here.
    #
    # from/to BOUND EVERY CURVE TO THE DATA'S RANGE. The kernel otherwise runs a
    # tail past the extreme cells - below zero for an intensity, which no cell
    # measured. The violins are trimmed to their data for the same reason.
    rng <- range(dat[[measure]])
    ridge_args <- list(scale = overlap, rel_min_height = min_height,
                       colour = "black", linewidth = 0.3 * lw,
                       from = rng[1], to = rng[2])
    if (solid) {
      ridge_args$fill <- "grey80"
    } else {
      # ggridges draws a gradient as one sliver per grid step, and at its
      # default 0.5 the seams between slivers show as vertical stripes.
      ridge_args$gradient_lwd <- 1
    }
    ridge_geom <- if (solid) geom_density_ridges else geom_density_ridges_gradient

    if (isTRUE(all.equal(smooth_mult, 1))) {
      # ggridges' own rule, untouched.
      p <- p + do.call(ridge_geom, ridge_args)
    } else {
      # THE JOINT BANDWIDTH, COMPUTED THE WAY ggridges COMPUTES IT: the mean of
      # each row's own bw.nrd0. Multiplying that is what makes the control mean
      # the same thing on an intensity in the thousands and a circularity
      # between 0 and 1.
      #
      # bw.nrd0 needs at least two distinct values, and a row that fails is not
      # possible here - the degenerate ones were dropped above - but a zero
      # would still be a fatal argument to density(), so the floor stands.
      per_row <- vapply(split(dat[[measure]], dat$.row), function(v) {
        v <- v[is.finite(v)]
        if (length(v) < 2) NA_real_ else suppressWarnings(stats::bw.nrd0(v))
      }, numeric(1))
      bw_auto <- mean(per_row[is.finite(per_row) & per_row > 0])
      bw_use  <- if (is.finite(bw_auto) && bw_auto > 0) bw_auto * smooth_mult else NA_real_

      if (!is.na(bw_use)) ridge_args$bandwidth <- bw_use
      p <- p + do.call(ridge_geom, ridge_args)
    }

    # THE GRADIENT IS CONTINUOUS, AND IT IS THE ONLY FILL SCALE ON THIS PLOT.
    # scale_fill_identity() from the comparison plot would collide with it;
    # that is why apply_house_theme() adds no scale at all.
    if (!solid) {
      guide_kind <- if (show_legend) "colourbar" else "none"
      p <- p + switch(palette_name,
        "magma"     = scale_fill_viridis_c(option = "magma",   guide = guide_kind),
        "plasma"    = scale_fill_viridis_c(option = "plasma",  guide = guide_kind),
        "cividis"   = scale_fill_viridis_c(option = "cividis", guide = guide_kind),
        "blues"     = scale_fill_distiller(palette = "Blues", direction = 1,
                                           guide = guide_kind),
        "grayscale" = scale_fill_gradient(low = "grey85", high = "grey20",
                                          guide = guide_kind),
        scale_fill_viridis_c(option = "viridis", guide = guide_kind)
      )
    }

    # ---- What is drawn fits the figure, not the other way round ---------
    #
    # THE FIGURE IS THE SIZE THE OPERATOR SET. The export fields, or the
    # journal preset that filled them, say how big it is, and the preview and
    # the download are drawn at that size; so the rows, the title and the
    # caption are fitted to it.
    #
    # ROW LABELS SHRINK UNTIL EACH FITS ITS ROW. The rows share the panel's
    # height, and a label taller than its row printed over its neighbours and
    # ran off the top and bottom of the figure. The label size is a maximum on
    # this tool: a label keeps it whenever its row has room, and gives way down
    # to row_min_pt, below which it would not be read.
    #
    # THE PANEL'S HEIGHT IS ESTIMATED, NOT MEASURED. Measuring it needs a drawn
    # table, which needs a device, and this runs in a reactive. Everything
    # else in the height is added up from the sizes it is drawn at, and
    # overcounted by a tenth, so the estimate errs toward a smaller label.
    # A label of k lines needs 1.1 x its size x k: measured under grid, each
    # line after the first adds 1.08 of the size at the 0.9 line height the
    # axis text has.
    #
    # THE TITLE AND THE CAPTION ARE WRAPPED TO THE FIGURE'S WIDTH, at 0.6 and
    # 0.5 of their size a character (the title is bold), and centred on the
    # figure below rather than on the panel. The row labels push this panel
    # right, and a title centred over it ran off the right edge.
    row_min_pt <- 5
    fig        <- figure_size(input$export_width, input$export_height, pd)
    s          <- line_scale(y_ax_size_pt)
    base       <- y_ax_size_pt * 13 / 12
    width_pt   <- fig$width * 72 - 20 * s
    fit_text   <- function(txt, size_pt, em) {
      if (is.null(txt) || !nzchar(trimws(txt))) return(NULL)
      paste(strwrap(txt, width = max(10, floor(width_pt / (size_pt * em)))),
            collapse = "\n")
    }
    text_lines <- function(txt) {
      if (is.null(txt)) 0 else length(strsplit(txt, "\n", fixed = TRUE)[[1]])
    }

    # The dropped rows are named on the figure itself. A notification would
    # be gone by the time anyone read the plot, and an export carries none.
    caption_pt  <- max(5, x_size_pt - 1)
    caption_txt <- fit_text(if (nrow(skipped) > 0) {
      paste0("No curve for ",
             paste(if (multi_group)
                     paste0(skipped$Group, " ", intToUtf8(0x2013), " ",
                            skipped$Condition)
                   else as.character(skipped$Condition), collapse = ", "),
             ", with too few selections or only one value")
    } else NULL, caption_pt, 0.5)
    title_txt <- fit_text(title, title_size_pt, 0.6)

    other_pt <- (8 + 6) * s +
      text_lines(title_txt) * title_size_pt * 1.2 +
      (if (!is.null(title_txt)) 0.5 * base else 0) +
      (if (show_values) y_ax_size_pt * 1.2 + 0.4 * base else 0) +
      0.15 / 2.54 * 72 * s +
      (if (show_titles) y_size_pt * 1.8 else 0) +
      text_lines(caption_txt) * caption_pt * 1.2 +
      (if (!is.null(caption_txt)) 0.5 * base else 0)
    # The discrete scale spans the rows plus its expansion below, 0.4 of a
    # row, and above, 0.6 plus the overlap.
    row_pitch <- (fig$height * 72 - 1.1 * other_pt) / (nrow(stats) + overlap)
    lab_lines <- max(lengths(strsplit(unname(row_labs), "\n", fixed = TRUE)))
    row_pt    <- max(row_min_pt, min(x_size_pt, row_pitch / (1.1 * lab_lines)))

    # HEADROOM AT THE TOP SCALES WITH THE OVERLAP. The tallest ridge rides up by
    # roughly `scale` rows, so a fixed expansion clips it the moment the
    # operator raises the overlap - silently, since a clipped ridge still looks
    # like a ridge.
    p <- p +
      scale_y_discrete(labels = row_label,
                       expand = expansion(add = c(0.4, 0.6 + overlap))) +
      labs(
        y = NULL,
        x = {
          xtitle <- input$y_axis_title
          units  <- input$plot_units
          label  <- if (!is.null(xtitle) && nchar(trimws(xtitle)) > 0)
            trimws(xtitle)
          else
            meas_label(measure)
          if (show_units && !is.null(units) && nchar(trimws(units)) > 0)
            paste0(label, " (", trimws(units), ")")
          else
            label
        },
        caption = caption_txt
      )

    # THE COLORBAR CANNOT GO ABOVE OR BELOW THE PANEL.
    #
    # A continuous guide laid out horizontally is a wide bar with its tick
    # numbers underneath, and at the top or bottom of a ridgeline it collides
    # with the panel and with the axis labels - measured on screen, the numbers
    # printed over the bar itself. The other two tools take a categorical key,
    # which is a short stack of swatches and lays out fine either way.
    #
    # Coerced here rather than only hidden in the UI, and both halves are wanted:
    # the dropdown offers only Left and Right on this tool, and this is what
    # holds when a settings file arrives carrying "top" - the same split the
    # mean-marker tick uses on Bar.
    dist_legend_pos <- if (legend_pos %in% c("left", "right")) legend_pos else "right"

    p <- apply_house_theme(
      p,
      title       = title_txt,    title_pt  = title_size_pt,
      axis_pt     = y_ax_size_pt, strip_pt  = x_size_pt,
      legend_pt   = grp_size_pt,  n_pt      = x_size_pt,
      grid_choice = grid_choice,  show_lines = show_lines,
      border_choice = border_choice,
      show_legend = show_legend,  has_guide = !solid,
      legend_pos  = dist_legend_pos
    )

    # THE AXIS CONTROLS ARE REMAPPED, AND THIS IS THE HALF THAT MAKES THEM MEAN
    # WHAT THEIR LABELS SAY. Every axis control in this app was written when the
    # measurement was always on y. Here it is on X and the categories are on Y,
    # so each one is applied to the axis it is ABOUT rather than the axis it is
    # named after:
    #
    #   "Y-axis title"  -> the measurement axis title, now axis.title.x
    #   "Y-axis values" -> the measurement tick labels, now axis.text.x
    #   "X-axis labels" -> the category labels, now axis.text.y
    #   "Y-axis min/max"-> limits on the measurement axis, now xlim
    #
    # The x-label ANGLE is deliberately not carried over: it exists to stop long
    # condition names colliding along a horizontal axis, and stacked row labels
    # on the left have no such problem.
    p <- p +
      theme(
        axis.title.x = if (show_titles)
          element_text(size = y_size_pt, color = "black",
                       margin = margin(t = 0.6 * y_size_pt))
          else element_blank(),
        axis.title.y = element_blank(),
        axis.text.x  = if (show_values)
          element_text(size = y_ax_size_pt, color = "black") else element_blank(),
        # row_pt: the label size, or less where the rows are too short for it.
        axis.text.y  = element_text(size = row_pt, color = "black"),
        plot.title.position   = "plot",
        plot.caption.position = "plot"
      )

    # The measurement runs across here, so the percent tick labels x. Only
    # when ticked: unticked, the axis keeps the default scale it always had.
    if (y_percent) p <- p + scale_x_continuous(labels = axis_value_labels(TRUE))

    if (has_xlim) {
      p <- p + coord_cartesian(xlim = c(
        if (is.na(x_min_val)) NA else x_min_val,
        if (is.na(x_max_val)) NA else x_max_val
      ))
    }

    p
  }

  # =========================================================================
  # TOOL 3 - SCATTER
  # =========================================================================
  # Two measurements per cell, one against the other. This is what makes the
  # cross-routine join visible, and it is the analysis behind the paper's
  # proof-of-principle figure.
  #
  #   x, y   = two measurements, picked for the FIGURE only
  #   color = Condition, resolved to hex and passed through an identity scale
  #   facet  = Condition by default
  #
  # THE AXIS PICKS NEVER REACH THE ANALYSIS. selected_measurement still drives
  # analysis_pipeline(), the outlier fence, the math operations, the summary
  # table and every exported column name. A cell removed by the outlier test is
  # absent here too - exclusion is a property of the analysis, not of a figure -
  # and because the fence is computed on selected_measurement alone, changing
  # that dropdown changes which cells exist in a scatter of two OTHER
  # measurements. That is intended, and the panel says so.
  build_scatter_plot <- function() {
    req(analysis_pipeline(), input$selected_measurement)

    pd <- PLOT_DEFAULTS
    ms <- Measurements()
    req(length(ms) > 0)

    # The pickers are a renderUI, so on the first draw after switching tools
    # they may not have echoed a value back yet. Falling back to the first two
    # DISTINCT columns matches what the renderUI itself defaults to; falling
    # back to one column twice would draw a perfect diagonal.
    pick_axis <- function(want, fallback) {
      if (!is.null(want) && nzchar(want) && want %in% ms) want else fallback
    }

    # THE SAME PRECEDENCE AS THE PICKERS' renderUI, AND IT HAS TO BE.
    #
    # A restore records the axes in scatter_axis_override, which is state R owns.
    # Reading input$scatter_x first would draw the PRE-RESTORE axes until the
    # browser echoed the new value back - and if the restored value happens to
    # equal what the input already held, Shiny sends no echo at all and the
    # figure would keep the wrong axes indefinitely, with the pickers showing
    # the right ones. The picker and the plot must resolve this identically or
    # they disagree about what is on screen.
    ov <- scatter_axis_override()
    x_var <- pick_axis(ov$x, pick_axis(input$scatter_x, ms[1]))
    y_var <- pick_axis(ov$y, pick_axis(input$scatter_y,
                                       if (length(ms) > 1) ms[2] else ms[1]))

    inc_raw <- included_raw_conditions()
    req(length(inc_raw) > 0)

    dat <- analysis_pipeline()$data |>
      filter(raw_Condition %in% inc_raw) |>
      mutate(Condition = droplevels(Condition),
             Group     = droplevels(Group))

    # The same level resolution as the other two tools. See display_levels().
    lv  <- display_levels(dat)
    dat <- dat |>
      mutate(Condition = factor(Condition, levels = lv$condition),
             Group     = factor(Group,     levels = lv$group))

    # COMPLETE CASES OVER THE TWO CHOSEN COLUMNS, COMPUTED HERE AND NOT
    # INHERITED. The math operations map a divide-by-zero to NA_real_, so a
    # scatter's n can be lower than the same upload's ridgeline n. Taking the
    # count from anywhere else would put a number on the figure that describes a
    # different set of cells than the points do.
    n_before <- nrow(dat)
    dat <- dat |> filter(is.finite(.data[[x_var]]), is.finite(.data[[y_var]]))
    n_dropped <- n_before - nrow(dat)
    req(nrow(dat) > 0)

    # ---- Styling reads ----
    title        <- input$experiment_title
    show_titles  <- isTRUE(input$plot_y_title  %||% pd$y_title)
    show_units   <- isTRUE(input$plot_y_units  %||% pd$y_units)
    show_values  <- isTRUE(input$plot_y_values %||% pd$y_values)
    y_percent    <- isTRUE(input$plot_y_percent %||% pd$y_percent)
    show_n       <- isTRUE(input$plot_n_count  %||% pd$n_count)
    show_legend  <- isTRUE(input$plot_legend   %||% pd$legend)
    n_case       <- input$n_count_case         %||% pd$n_case
    n_descriptor <- n_unit(input$n_count_descriptor %||% pd$n_descriptor)

    title_size_pt <- num_or(input$plot_title_size, pd$title_size)
    y_size_pt     <- num_or(input$y_font_size, pd$y_title_size)
    y_ax_size_pt  <- num_or(input$y_axis_text_size, pd$y_axis_size)
    x_size_pt     <- num_or(input$x_font_size, pd$x_size)
    grp_size_pt   <- num_or(input$group_font_size, pd$group_size)
    n_size_pt     <- num_or(input$n_font_size, pd$n_size)

    grid_choice   <- input$plot_gridlines %||% pd$gridlines
    show_lines    <- isTRUE(input$plot_axis_lines %||% pd$axis_lines)
    border_choice <- input$plot_border    %||% pd$border
    legend_pos    <- input$legend_pos     %||% pd$legend_pos
    color_choice  <- input$plot_color     %||% pd$color
    ntone         <- NEUTRAL_TONES[[input$neutral_tone %||% pd$neutral_tone]] %||%
                       NEUTRAL_TONES$dark

    layout        <- input$scatter_layout   %||% pd$scatter_layout
    show_fit      <- isTRUE(input$scatter_fit %||% pd$scatter_fit)
    pt_size       <- num_or(input$scatter_size, pd$scatter_size)
    pt_alpha      <- num_or(input$scatter_alpha, pd$scatter_alpha, 0, 1)
    show_contours <- isTRUE(input$scatter_contours %||% pd$scatter_contours)

    parse_num <- function(x) {
      v <- suppressWarnings(as.numeric(x))
      if (length(v) != 1L) NA_real_ else v
    }
    y_lo <- parse_num(input$y_min);         y_hi <- parse_num(input$y_max)
    x_lo <- parse_num(input$scatter_x_min); x_hi <- parse_num(input$scatter_x_max)
    has_lim <- !is.na(y_lo) || !is.na(y_hi) || !is.na(x_lo) || !is.na(x_hi)

    # ---- Color, by the same identity mechanism as the comparison plot ----
    #
    # THE PANEL DECIDES WHETHER A LEGEND MEANS ANYTHING. Faceting by condition
    # puts one condition in each panel and labels the strip with its name, so a
    # legend listing all twelve beside twelve named panels encodes nothing the
    # figure does not already say. Only the layouts that mix conditions inside a
    # panel get one.
    lv       <- levels(dat$Condition)
    cond_pal <- setNames(palette_values(color_choice, length(lv)), lv)

    # COLOR AND LEGEND ARE TWO SEPARATE QUESTIONS, AND TYING THEM TOGETHER WAS
    # A MISTAKE. This used to fall back to the neutral tone whenever the legend
    # was suppressed, which meant the Group palette did nothing at all in the
    # default facet-by-condition layout - a live control with no effect, and the
    # figure came out uniformly grey.
    #
    # Points are colored by condition whenever there is more than one; whether
    # a legend KEY is worth drawing is decided separately below, on whether a
    # single panel mixes conditions.
    # The tick is the operator's opt-out; the level count is the one the data
    # imposes. One condition has nothing to distinguish, so it stays neutral
    # whatever the tick says.
    col_by_cond      <- isTRUE(input$scatter_color_by_cond %||% pd$scatter_color_by_cond)
    colors_by_cond  <- col_by_cond && length(lv) > 1
    mixes_conditions <- colors_by_cond && layout != "facet_condition"
    dat$.pt_col <- if (colors_by_cond) {
      unname(cond_pal[as.character(dat$Condition)])
    } else {
      rep(ntone$mark, nrow(dat))
    }

    lw <- line_scale(y_ax_size_pt)
    p <- ggplot(dat, aes(x = .data[[x_var]], y = .data[[y_var]])) +
      geom_point(aes(colour = .pt_col), size = pt_size * lw, alpha = pt_alpha,
                 shape = 16)

    # ---- 2D density contours ------------------------------------------------
    #
    # THE `MASS::` BELOW IS LOAD-BEARING IN TWO WAYS AT ONCE, and neither is
    # obvious. geom_density_2d calls MASS::kde2d from inside ggplot2, where no
    # scanner can see it, and ggplot2 carries MASS on SUGGESTS rather than
    # Imports - so MASS does not ride into the bundle as a dependency. shinylive
    # bundles a package only if the SOURCE names it, and this reference is the
    # only place it is named. Delete it and the contours fail at run time in the
    # deployed app with a check_installed() error, while working perfectly
    # locally.
    #
    # NEVER WRITE library(MASS). Both MASS and dplyr export select(), and this
    # file calls dplyr's about twenty times; attaching MASS masks it and every
    # one of those calls silently changes meaning. The :: form is what the
    # scanner needs and the only form that is safe.
    #
    # The try() also makes it a runtime guard: a bundle somehow without MASS
    # loses its contours rather than its whole plot.
    if (show_contours) {
      have_mass <- !inherits(try(MASS::kde2d, silent = TRUE), "try-error")
      if (have_mass) {
        p <- p + geom_density_2d(colour = ntone$mark, linewidth = 0.3 * lw,
                                 alpha = 0.7)
      }
    }

    # ---- The fit, and the r-squared -----------------------------------------
    #
    # method = "lm" IS PASSED EXPLICITLY AND MUST STAY THAT WAY.
    #
    # The default method = "auto" chooses gam once n >= 1000, and per-cell data
    # is routinely over 1000 rows. gam needs mgcv - which IS in the webR repo but
    # is NOT in the bundle, because nothing in this source names it and ggplot2
    # carries it on Suggests. So "auto" would boot, render every other tool, and
    # fail only on a large scatter. Under 1000 rows it picks loess, which is in
    # stats and works - meaning the fault hides on every small fixture and
    # appears only on real data.
    #
    # NO p-VALUE, ON ANY LAYOUT. Per-cell n inside one biological replicate is
    # not a biological n; 2000 cells across one experiment would read as
    # overwhelming significance where the true n is 1. A full statistical
    # comparison is the Multi-replicate analysis app's job. r-squared describes the
    # scatter in front of you and claims nothing about a population.
    panel_var <- switch(layout,
      "facet_group" = "Group",
      "single"      = NULL,
      "Condition"
    )

    fit_rows <- NULL
    if (show_fit) {
      # A FIT NEEDS 3 POINTS AND SOME SPREAD IN X. lm() on fewer, or on a column
      # with no variance, returns no usable slope and geom_smooth warns into a
      # console shinylive already paints entirely red. The degenerate groups are
      # dropped from the fit layer and named on the figure instead.
      fit_rows <- dat |>
        group_by(Condition, Group) |>
        summarise(
          n_pts = dplyr::n(),
          varx  = stats::var(.data[[x_var]]),
          r2    = if (dplyr::n() >= 3 && stats::var(.data[[x_var]]) > 0) {
                    suppressWarnings(
                      summary(stats::lm(.data[[y_var]] ~ .data[[x_var]]))$r.squared)
                  } else NA_real_,
          .groups = "drop"
        )
      fit_rows$ok <- is.finite(fit_rows$r2)

      good <- fit_rows[fit_rows$ok, c("Condition", "Group"), drop = FALSE]
      fit_dat <- dat |> inner_join(good, by = c("Condition", "Group"))

      if (nrow(fit_dat) > 0) {
        p <- p + geom_smooth(
          data = fit_dat,
          aes(x = .data[[x_var]], y = .data[[y_var]],
              colour = .pt_col, group = interaction(Condition, Group)),
          method = "lm", formula = y ~ x, se = TRUE,
          linewidth = 0.6 * lw, alpha = 0.15)
      }
    }

    # ---- The r-squared and the n count, OFF THE DATA -------------------------
    #
    # Both were text inside each panel's corners, where they sat on top of the
    # points - an r-squared in the top-left corner of a panel whose points
    # cluster there, drawn in the condition's own pale color. They now go where
    # no data can be:
    #
    #   facet by condition  the facet title: name, then "n = 16, R² = 0.31"
    #   facet by group      the facet title carries the group's n; each
    #                       condition's r-squared is in its legend key
    #   single panel        the n range is the subtitle, as on the comparison
    #                       plot; each r-squared is in its legend key
    #
    # Without a legend to carry them - the operator switched it off, or the
    # points are monochrome so there is no key - the r-squared lines stay in the
    # panel, prefixed with the condition, in the neutral tone rather than a
    # pale palette color.
    #
    # THE COMPLETE-CASE COUNT, not the upload's cell count. Cells missing either
    # chosen measurement are not on this figure and must not be counted by it.
    #
    # ONE TOTAL ACROSS EVERY CONDITION IS THE WRONG NUMBER ON A FACETED FIGURE,
    # and it is wrong in the direction that flatters. A panel showing 23 cells
    # labelled "n = 286" claims the whole experiment for one condition. Each
    # panel carries its own count, and the pooled layout carries the RANGE - the
    # same form the comparison plot uses.
    roi_suffix <- if (nchar(trimws(n_descriptor)) > 0)
                    paste0(" ", trimws(n_descriptor)) else ""
    # ONE FIT PER CONDITION AND GROUP, SO ONE LABEL MAY HOLD SEVERAL. A facet
    # title or a legend key stands for a condition, which can be in more than one
    # group, each with its own line: then every r-squared is there with its
    # group's name. The first one alone was shown for all of them.
    r2_num <- function(v) formatC(v, format = "f", digits = 2)
    r2_txt <- character(0)
    if (show_fit && !is.null(fit_rows) && any(fit_rows$ok)) {
      ok     <- fit_rows[fit_rows$ok, , drop = FALSE]
      r2_txt <- vapply(unique(as.character(ok$Condition)), function(cn) {
        mine <- ok[as.character(ok$Condition) == cn, , drop = FALSE]
        if (sum(as.character(fit_rows$Condition) == cn) == 1L) {
          return(paste0("R² = ", r2_num(mine$r2)))
        }
        paste0("R² = ", paste0(r2_num(mine$r2), " in ", mine$Group, collapse = ", "))
      }, character(1))
    }

    # SCALE ADDED HERE, NOT IN apply_house_theme(). Every color above is
    # already a literal hex, so the identity scale passes them through; the
    # ridgeline needs a CONTINUOUS fill scale instead, which is why the shared
    # helper adds none.
    #
    # An identity scale infers no guide, so the keys are named by hand.
    has_guide  <- mixes_conditions
    # Condition names wrapped as drawn (wrap_label()); the r-squared is looked
    # up by the name itself and follows on the last line.
    key_names  <- names(cond_pal)
    key_labels <- wrap_label(key_names)
    r2_in_key  <- has_guide && show_legend && length(r2_txt) > 0
    if (r2_in_key) {
      has_r2 <- key_names %in% names(r2_txt)
      key_labels[has_r2] <- paste0(key_labels[has_r2], " (",
                                   r2_txt[key_names[has_r2]], ")")
    }
    fig <- figure_size(input$export_width, input$export_height, pd)
    p <- p + scale_colour_identity(
      guide  = if (has_guide && show_legend)
                 legend_guide(key_labels, grp_size_pt, fig$width, legend_pos)
               else "none",
      breaks = if (has_guide) unname(cond_pal),
      labels = if (has_guide) key_labels)

    subtitle <- NULL
    if (!is.null(panel_var)) {
      panels <- levels(droplevels(dat[[panel_var]]))
      second <- setNames(rep("", length(panels)), panels)
      if (show_n) {
        per <- table(droplevels(dat[[panel_var]]))
        second[names(per)] <- paste0(n_case, " = ", as.integer(per), roi_suffix)
      }
      if (identical(panel_var, "Condition") && length(r2_txt) > 0) {
        hit <- panels[panels %in% names(r2_txt)]
        second[hit] <- ifelse(nzchar(second[hit]),
                              paste0(second[hit], ", ", r2_txt[hit]), r2_txt[hit])
      }
      # Keyed by the panel's own name; only the drawn title is wrapped.
      strip_lab <- setNames(ifelse(nzchar(second),
                                   paste0(wrap_label(panels), "\n", second),
                                   wrap_label(panels)), panels)
      p <- p + facet_wrap(as.formula(paste0("~ ", panel_var)),
                          labeller = as_labeller(strip_lab))
    } else if (show_n) {
      per <- as.integer(table(droplevels(dat$Condition)))
      rng <- range(per)
      subtitle <- if (rng[1] == rng[2]) paste0(n_case, " = ", rng[1], roi_suffix)
                  else paste0(n_case, " = ", rng[1], "–", rng[2], roi_suffix)
    }

    # The fallback: r-squared inside the panel, only where neither the facet
    # title nor a legend key can carry it.
    r2_in_panel <- length(r2_txt) > 0 && !identical(panel_var, "Condition") &&
                   !r2_in_key
    if (r2_in_panel) {
      lab <- fit_rows[fit_rows$ok, , drop = FALSE]
      # In one panel holding every group, the group is named too
      lab$.txt <- paste0(if (is.null(panel_var) && nlevels(droplevels(dat$Group)) > 1)
                           paste0(lab$Group, " "),
                         lab$Condition, ": R² = ", r2_num(lab$r2))
      # Stack the lines within whichever panel they belong to.
      lab <- lab[order(lab$Group, lab$Condition), , drop = FALSE]
      key <- if (is.null(panel_var)) rep(1L, nrow(lab))
             else as.integer(factor(as.character(lab[[panel_var]])))
      lab$.i <- ave(seq_len(nrow(lab)), key, FUN = seq_along)

      p <- p + geom_text(
        data = lab, inherit.aes = FALSE,
        aes(x = -Inf, y = Inf, label = .txt, vjust = 1.4 + 1.35 * (.i - 1)),
        colour = ntone$mark, hjust = -0.08, size = n_size_pt / .pt,
        fontface = "italic", show.legend = FALSE)
    }

    notes <- character(0)
    if (identical(x_var, y_var)) {
      notes <- c(notes, paste0("Both axes show ", meas_label(x_var),
                               ", so the points fall on a line"))
    }
    if (n_dropped > 0) {
      notes <- c(notes, paste0(n_dropped,
                               if (n_dropped == 1) " selection" else " selections",
                               " left out, with a blank for one of the two measurements"))
    }
    if (show_fit && !is.null(fit_rows) && any(!fit_rows$ok)) {
      bad <- fit_rows[!fit_rows$ok, , drop = FALSE]
      bad_names <- as.character(bad$Condition)
      if (nlevels(droplevels(dat$Group)) > 1) bad_names <- paste(bad$Group, bad_names)
      notes <- c(notes, paste0("No line for ", paste(bad_names, collapse = ", "),
                               ", with under 3 selections or only one X value"))
    }

    # THE AXIS TITLES ARE THE SCATTER'S OWN FIELDS, OR THE CHOSEN MEASUREMENTS
    # WHEN THOSE ARE BLANK, NEVER input$y_axis_title. That field is kept in sync
    # with selected_measurement, which is neither of these two axes - using it
    # would label the Y axis with the name of a third measurement.
    axis_title <- function(typed, measurement) {
      typed <- trimws(typed %||% "")
      label <- if (nzchar(typed)) typed else measurement
      u <- input$plot_units
      if (show_units && !is.null(u) && nchar(trimws(u)) > 0)
        paste0(label, " (", trimws(u), ")") else label
    }
    p <- p + labs(
      x = axis_title(input$scatter_x_title, meas_label(x_var)),
      y = axis_title(input$scatter_y_title, meas_label(y_var)),
      caption = if (length(notes) > 0) paste(notes, collapse = ". ") else NULL
    )

    p <- apply_house_theme(
      p,
      title       = title,        title_pt  = title_size_pt,
      axis_pt     = y_ax_size_pt, strip_pt  = x_size_pt,
      legend_pt   = grp_size_pt,  n_pt      = n_size_pt,
      grid_choice = grid_choice,  show_lines = show_lines,
      border_choice = border_choice,
      show_legend = show_legend,  has_guide = has_guide,
      legend_pos  = legend_pos,   subtitle  = subtitle
    )

    # BOTH AXES CARRY A MEASUREMENT HERE, so both take the measurement-axis
    # styling - unlike the other two tools, where one axis is categorical.
    axis_title_el <- if (show_titles)
      element_text(size = y_size_pt, color = "black") else element_blank()

    # THE X-LABEL ANGLE APPLIES HERE TOO. It was written for the comparison
    # plot's condition names, but this axis carries numbers that can be long
    # enough to collide at 12 facets wide, and a control that does nothing on
    # the tool in front of you is the fault this pass is fixing.
    #
    # AUTO KEEPS NUMBERS LEVEL AND DROPS THE ONES THAT WOULD OVERLAP. Tick
    # numbers are not known until the scale is trained, so Auto cannot size an
    # angle against them; guide_axis(check.overlap) thins them instead, which
    # reads better than tilting "1000 2000 3000" anyway. A chosen angle still
    # applies as chosen.
    x_choice <- input$x_label_angle %||% pd$x_label_angle
    x_auto   <- identical(x_choice, "auto")
    x_angle  <- if (x_auto) 0 else label_angle(x_choice, character(0), y_ax_size_pt, 0, 0)
    x_hjust  <- if (x_angle == 0) 0.5 else 1
    x_vjust  <- if (x_angle == 0) 1 else if (x_angle == 90) 0.5 else 1
    if (x_auto) p <- p + guides(x = guide_axis(check.overlap = TRUE))

    p <- p +
      theme(
        axis.title.x = axis_title_el,
        axis.title.y = axis_title_el,
        axis.text.x  = if (show_values)
          element_text(size = y_ax_size_pt, color = "black",
                       angle = x_angle, hjust = x_hjust, vjust = x_vjust)
          else element_blank(),
        axis.text.y  = if (show_values)
          element_text(size = y_ax_size_pt, color = "black") else element_blank()
      )

    # The Y axis section's tick labels the Y measurement. The X measurement is
    # another quantity, which need not be a fraction. Only when ticked.
    if (y_percent) p <- p + scale_y_continuous(labels = axis_value_labels(TRUE))

    if (has_lim) {
      p <- p + coord_cartesian(
        xlim = c(if (is.na(x_lo)) NA else x_lo, if (is.na(x_hi)) NA else x_hi),
        ylim = c(if (is.na(y_lo)) NA else y_lo, if (is.na(y_hi)) NA else y_hi))
    }

    p
  }

  # The one stored plot object. The preview (output$summary_plot, a renderImage
  # drawn by save_figure()) and the download handler both read it, so they
  # cannot disagree about what was drawn.
  #
  # IT DISPATCHES; IT HOLDS NO PLOT CODE. Each tool's builder is a plain
  # function, so the switch costs one stack frame rather than the ~30 a nested
  # reactive would - see the note on the builders above for why that matters
  # here specifically.
  #
  # The default arm is comparison, and it is the LAST arm rather than a named
  # one deliberately: a settings file naming a tool this build does not have
  # restores to a working figure instead of an empty panel.
  summary_plot_obj <- reactive({
    switch(input$plot_tool %||% PLOT_DEFAULTS$plot_tool,
      distribution = build_distribution_plot(),
      scatter      = build_scatter_plot(),
      build_comparison_plot()
    )
  })

  # Keep y-axis title in sync when the user switches measurements.
  # Also handles initial value — the static UI starts y_axis_title as ""
  # and this observer populates it once a measurement is selected.
  #
  # DOES NOT OVERWRITE A TITLE SOMEONE CHOSE. It used to overwrite
  # unconditionally, which quietly discarded any custom title the moment the
  # measurement changed — including a title just restored from a settings file,
  # since a restore changes the measurement too. Measured: loading a settings
  # file carrying y_axis_title "Restored Y title" left the field reading "Mean".
  #
  # ytitle_chosen IS SET IN R, NOT READ BACK OUT OF THE INPUT. The obvious
  # version of this guard compares input$y_axis_title against the measurement
  # name, and it does not work: updateTextInput changes the BROWSER, and R's
  # copy of the input does not catch up until the browser echoes it. At the
  # moment the measurement echo arrives, R still holds the old title. Every
  # decision here is therefore made from state R already owns — the same rule
  # the condition settings now follow.
  ytitle_chosen <- reactiveVal(FALSE)

  # THE TITLE IS THE MEASUREMENT'S SHOWN NAME, so this watches the name as
  # well as the choice: renaming the selected measurement retitles the axis,
  # and the Replicate Data column with it, unless a title was typed. The
  # expression re-runs on any rename, and pushes the same name again: the
  # browser sends nothing back for an unchanged value. Not skipped by comparing
  # with input$y_axis_title, which lags a push that has not echoed yet.
  observeEvent(meas_label(input$selected_measurement), {
    if (isolate(ytitle_chosen())) return()
    updateTextInput(session, "y_axis_title",
                    value = meas_label(input$selected_measurement))
  })

  # A title typed by the operator is a chosen one. Typing the measurement name
  # exactly is treated as "still the default", which is harmless: it is the
  # value the sync would have written anyway.
  observeEvent(input$y_axis_title, {
    if (isolate(restore_step()) != "idle") return()
    v <- input$y_axis_title
    ytitle_chosen(!is.null(v) && nzchar(v) &&
                  !identical(v, meas_label(isolate(input$selected_measurement))))
  })

  # --- Reset all plot styling controls to defaults ---
  observeEvent(input$reset_plot_defaults, {
    pd <- PLOT_DEFAULTS
    # THE ONE CONTROL RESET DOES NOT TAKE FROM THE LIST. pd$y_axis_title is "",
    # which is the field's INITIAL value, not its reset value: the
    # measurement-sync observer fills it from the selected measurement, and
    # writing "" here would leave the axis unlabelled until the measurement
    # changed. Clearing ytitle_chosen is what hands it back to that observer.
    updateTextInput(session,    "y_axis_title",
                    value = meas_label(input$selected_measurement))
    ytitle_chosen(FALSE)
    updateTextInput(session,    "plot_units",          value = pd$units)
    # Shadow and state move with the push, same reason as the restore path
    # below: the reconciler must not fire on the echo and re-derive a layer the
    # defaults have already stated.
    seen_plot_type <<- pd$plot_type
    plot_layers$violin <- isTRUE(pd$include_violin)
    # RESET DOES NOT CHANGE WHICH TOOL YOU ARE LOOKING AT, and that is the
    # point of it. It restores every SETTING to its default; the tool is not a
    # setting, it is which figure you are working on. Sending an operator who
    # was refining a ridgeline back to a bar chart discards their place rather
    # than their styling, and the control that undoes styling should not do
    # that. `plot_tool` is therefore deliberately absent from this list - it is
    # in PLOT_DEFAULTS for the settings restore, which is a different question.
    updateSelectInput(session,  "plot_type",           selected = pd$plot_type)
    # Tool 2
    updateSelectInput(session,  "dist_palette",      selected = pd$dist_palette)
    updateNumericInput(session, "dist_smoothing",       value = pd$dist_smoothing)
    updateNumericInput(session, "dist_overlap",         value = pd$dist_overlap)
    updateNumericInput(session, "dist_trim_pct",        value = pd$dist_trim_pct)
    updateCheckboxInput(session, "dist_baselines",    value = pd$dist_baselines)
    # Tool 3. scatter_x and scatter_y are NOT pushed: they are rendered from the
    # uploaded columns, and PLOT_DEFAULTS holds "" for them, which names no
    # column. Writing that would blank a picker that renderUI then has to refill
    # from a value R has not been told about yet. The renderUI's own fallback -
    # first two distinct measurements - is the reset.
    updateCheckboxInput(session, "scatter_fit",         value = pd$scatter_fit)
    updateSelectInput(session,  "scatter_layout",    selected = pd$scatter_layout)
    updateNumericInput(session, "scatter_size",         value = pd$scatter_size)
    updateNumericInput(session, "scatter_alpha",        value = pd$scatter_alpha)
    updateCheckboxInput(session, "scatter_contours",    value = pd$scatter_contours)
    updateCheckboxInput(session, "scatter_color_by_cond", value = pd$scatter_color_by_cond)
    updateTextInput(session,    "scatter_x_min",        value = pd$scatter_x_min)
    updateTextInput(session,    "scatter_x_max",        value = pd$scatter_x_max)
    updateTextInput(session,    "scatter_x_title",      value = pd$scatter_x_title)
    updateTextInput(session,    "scatter_y_title",      value = pd$scatter_y_title)
    updateSelectInput(session,  "plot_order_mode",
                      selected = if (safe_group_count(n_groups_state()) > 1L) "separated" else pd$order_mode)
    updateNumericInput(session, "facet_spacing",         value = pd$facet_spacing)
    updateSelectInput(session,  "plot_color",          selected = pd$color)
    updateSelectInput(session,  "plot_gridlines",      selected = pd$gridlines)
    updateSelectInput(session,  "plot_border",         selected = pd$border)
    # State first, then the list for the tool on screen. A bare "top" pushed
    # at the ridgeline's Right/Left list empties the box and leaves the server
    # holding the old value (Shiny rulebook, the selectInput table).
    legend_pos_chosen(pd$legend_pos)
    push_legend_pos(identical(input$plot_tool, "distribution"))
    updateSelectInput(session,  "group_names_as",      selected = pd$group_names_as)
    updateSelectInput(session,  "x_label_angle",       selected = pd$x_label_angle)
    updateNumericInput(session, "plot_title_size",      value = pd$title_size)
    updateNumericInput(session, "y_font_size",          value = pd$y_title_size)
    updateNumericInput(session, "y_axis_text_size",     value = pd$y_axis_size)
    updateNumericInput(session, "x_font_size",          value = pd$x_size)
    updateNumericInput(session, "group_font_size",      value = pd$group_size)
    updateNumericInput(session, "n_font_size",          value = pd$n_size)
    updateSelectInput(session,  "n_count_case",         selected = pd$n_case)
    updateTextInput(session,    "n_count_descriptor",   value = pd$n_descriptor)
    updateNumericInput(session, "bar_width",             value = pd$bar_width)
    updateNumericInput(session, "dot_size",              value = pd$dot_size)
    updateNumericInput(session, "dot_opacity",           value = pd$dot_opacity)
    updateNumericInput(session, "swarm_width",           value = pd$swarm_width)
    updateNumericInput(session, "errbar_cap_width",      value = pd$errbar_cap)
    updateSelectInput(session,  "neutral_tone",       selected = pd$neutral_tone)
    updateNumericInput(session, "violin_opacity",        value = pd$violin_opacity)
    updateCheckboxInput(session, "include_violin",       value = pd$include_violin)
    updateCheckboxInput(session, "color_points_by_group", value = pd$color_points_by_group)
    updateCheckboxInput(session, "color_violin_by_group", value = pd$color_violin_by_group)
    updateCheckboxInput(session, "color_mean_by_group",  value = pd$color_mean_by_group)
    updateCheckboxInput(session, "mean_marker",          value = pd$mean_marker)
    updateSelectInput(session,  "points_color",       selected = pd$points_color)
    updateSelectInput(session,  "violin_color",       selected = pd$violin_color)
    updateSelectInput(session,  "mean_color",         selected = pd$mean_color)
    updateTextInput(session,    "y_min",                 value = pd$y_min)
    updateTextInput(session,    "y_max",                 value = pd$y_max)
    updateTextInput(session,    "y_cut_from",            value = pd$y_cut_from)
    updateTextInput(session,    "y_cut_to",              value = pd$y_cut_to)
    updateCheckboxInput(session, "plot_axis_lines",     value = pd$axis_lines)
    updateCheckboxInput(session, "plot_y_title",        value = pd$y_title)
    updateCheckboxInput(session, "plot_y_values",       value = pd$y_values)
    updateCheckboxInput(session, "plot_y_percent",      value = pd$y_percent)
    updateCheckboxInput(session, "plot_y_units",        value = pd$y_units)
    updateCheckboxInput(session, "plot_errorbars",      value = pd$errorbars)
    updateCheckboxInput(session, "plot_dots",           value = pd$dots)
    updateCheckboxInput(session, "plot_n_count",        value = pd$n_count)
    updateCheckboxInput(session, "plot_legend",         value = pd$legend)
    updateNumericInput(session, "export_width",          value = pd$export_width)
    updateNumericInput(session, "export_height",         value = pd$export_height)
    updateSelectInput(session,  "export_dpi",            selected = pd$export_dpi)
    updateSelectInput(session,  "export_format",         selected = pd$export_format)
  })

  # --- Plot size preset ------------------------------------------------------
  #
  # NOT A SETTING, and not in the settings file, PLOT_DEFAULTS or the reset:
  # the dropdown names whichever preset the size and text-size fields match,
  # and those fields are what the figure, the settings file and a restore
  # read. See matching_preset() in the shared block.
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
  # from is a change and reapplies it. Measured in the browser.
  observe({
    v <- lapply(PRESET_FIELD_KEYS, function(id) input[[id]])
    k <- matching_preset(v, prefer = isolate(shown_preset()))
    if (!identical(k, isolate(shown_preset()))) {
      shown_preset(k)
      updateSelectizeInput(session, "plot_size_preset",
                           selected = if (identical(k, "custom")) character(0) else k)
    }
  })

  # DROPDOWN -> FIELDS. A preset chosen by hand pushes its values; the fields'
  # echo then reaches the observer above, which finds them matching and does
  # nothing.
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
  }, ignoreInit = TRUE)

  # --- plot type -> layer state ---------------------------------------------
  #
  # The policy itself is reconcile_layers() at the top of the file. This is
  # only the wiring, and two details in it are load-bearing.
  #
  # priority = 100 SO THIS SETTLES THE STATE BEFORE ANYTHING DRAWS. Outputs are
  # created by ShinySession$defineOutput with a plain observe() and therefore
  # sit at priority 0, so a higher number is guaranteed to run first within the
  # same flush. Without it the order is registration order, which would invert
  # silently if either block moved. This is what collapses the type switch from
  # two renders to one, and the render it removes is the inconsistent one.
  #
  # THE SHADOW, NOT ignoreInit, IS WHAT STOPS A SPURIOUS FIRST RUN — though
  # ignoreInit is kept, so PLOT_DEFAULTS$include_violin must still agree with
  # PLOT_DEFAULTS$plot_type on its own. It is FALSE to match the default Bar.
  #
  # The shadow is updated BEFORE the restore guard, deliberately: during a
  # restore the type genuinely has changed and the shadow must track it.
  #
  # restore_step is read plainly rather than through isolate() because an
  # observeEvent handler body is already isolated; it is a check, not a
  # dependency.
  observeEvent(input$plot_type, {
    ty <- input$plot_type
    if (is.null(ty) || identical(ty, seen_plot_type)) return()
    seen_plot_type <<- ty

    # A restore pushes plot_type and the checkbox together and is entitled to
    # combinations this function would override — "Bar with a violin overlay"
    # is a legitimate saved figure.
    if (restore_step() != "idle") return()

    want <- reconcile_layers(ty, list(violin = plot_layers$violin))

    # State first: from here the figure is already correct.
    plot_layers$violin <- want$violin

    # Then cosmetics. Nothing downstream waits on this landing.
    updateCheckboxInput(session, "include_violin", value = want$violin)
  }, ignoreInit = TRUE, priority = 100)

  # --- checkbox -> layer state ----------------------------------------------
  #
  # The only place input$include_violin is read. One way, and deliberately
  # unguarded by restore_step: an echo is an echo, and if it carries a restored
  # value then applying it is exactly right. Guarding here would be a silent
  # data loss rather than a safety net — input_news() assigns its shadow BEFORE
  # returning, so a discarded echo is marked seen and never arrives anywhere.
  #
  # Nothing loops. The echo of a value this session just pushed is identical to
  # what plot_layers already holds, and ReactiveValues$set returns early on an
  # identical value, so the state -> UI -> state trip dies on the first repeat.
  observe({
    v <- input_news("include_violin")
    if (is.null(v)) return()
    plot_layers$violin <- isTRUE(v)
  })

  # THE PREVIEW IS THE EXPORT, drawn by save_figure() at screen resolution - see
  # preview_spec() in the shared block. A renderImage rather than a renderPlot,
  # because renderPlot's resolution is fixed when the output is created and so
  # could only ever preview an 8 x 6 in figure.
  output$summary_plot <- renderImage({
    # Same guard, same reason as output$summary_table above. summary_plot_obj()
    # sits on the same six-deep chain, so the cheap check comes first.
    req(analysis_complete())
    # NEVER DRAW WHILE THE CONTAINER IS HIDDEN.
    #
    # A container the conditionalPanel is still hiding reports width 0 to the
    # client whatever its CSS says - a display:none element has no box. When
    # this was a renderPlot, the device it opened there failed with "invalid
    # 'width' argument" and took the webR process down with it. This output's
    # device is now sized from the export, not the container, so that failure
    # cannot recur here; the guard stays because drawing a figure nobody can
    # see is a wasted render under webR, and a render is the slowest thing
    # this app does.
    #
    # THE SAME GUARD IS IN THE MULTI-REPLICATE ANALYSIS APP.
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

  # THIS OUTPUT SUSPENDS WHILE HIDDEN, AND IT MUST. The notes below apply to a
  # renderPlot, whose device takes its size from the container;
  # the renderImage sizes its own, but a hidden render is still wasted work.
  #
  # It carried outputOptions(suspendWhenHidden = FALSE) so the plot would be
  # "ready when the panel appears on the first Run Analysis click". The cost of
  # that is a render into a container the conditionalPanel is still hiding -
  # which is ZERO PIXELS WIDE - and under webR the png/cairo device that
  # renderPlot opens there fails with "invalid 'width' argument".
  #
  # THAT ERROR KILLS R IN THE DEPLOYED BUNDLE. Traced with stderr markers: the
  # whole chain succeeds - run_analysis completes, summary_plot_obj builds, the
  # renderPlot body reaches "about to draw" - and then R goes silent and answers
  # nothing further. The websocket stays open, so the page looks alive and every
  # later click does nothing.
  #
  # It cannot be reproduced locally: runApp renders through agg_png (ragg),
  # which is not in the webR bundle, and that device tolerates the zero width.
  # Only a run against the real bundle shows it.
  #
  # Suspending costs a short delay on the first Run Analysis while the plot
  # renders after the panel appears. The busy overlay already covers exactly
  # that window. A slower first plot is worth more than a dead R process.
  #
  # summary_table keeps suspendWhenHidden = FALSE deliberately: a DT needs no
  # graphics device, so a hidden render costs nothing and opens no device.


  # ===========================================================================
  # EXPORT
  # ===========================================================================
  # One download: a zip named for the experiment title, holding
  #
  #   Plot.<format>                 the figure, " - Distribution" or " - Scatter"
  #                                 after "Plot" when another tool drew it
  #   Summary.csv                   the per-condition statistics
  #   Replicate Data (<date>).csv   the per-cell values the plot draws; what
  #                                 Multi-replicate analysis reads
  #   Settings.json                 everything a restore needs
  #   Source data.csv               the data the run started from, which this
  #                                 app reads back as an input
  #   Outliers.csv                  only when the outlier test removed cells
  # ===========================================================================

  output$download_ui <- renderUI({
    req(analysis_complete())

    # THE DOWNLOAD BUTTON IS NOT RENDERED AT ALL UNTIL THE DATE PARSES.
    #
    # Rendering it and hoping nobody presses it is not the same thing: a
    # downloadHandler is reached by an ordinary browser GET, so a disabled-
    # looking button with a live href is still a live download. Withholding the
    # element is the only form of this that actually holds.
    #
    # The replacement says WHAT is missing and WHERE it goes, because a button
    # that is simply absent reads as the app being broken.
    # THE TWO STATES ARE THE SAME BOX. Only the words and the color differ.
    #
    # This slot swaps between a button and a message every time the date field
    # changes, and it sits in a fixed bar beside three other controls. Anything
    # that changes SIZE as it swaps shoves the whole row sideways while somebody
    # is typing - the field they are typing into moves under the cursor. So both
    # states are built from one geometry: same tag, same class, same padding,
    # same font, and the same explicit width, which is what stops a longer
    # message from stretching it.
    #
    # THE WIDTH IS SHARED RATHER THAN GUESSED TWICE. Whatever it is, both states
    # get it, so they cannot disagree - and the messages are kept short enough
    # to sit inside it rather than the width being grown to fit them.
    # THE WIDTH IS SET BY THE LONGEST LABEL, WHICH IS NOT THE BUTTON'S.
    #
    # "Enter date to download" is more than twice the length of "Download", and
    # the whole point of this slot is that it does not change size - so the box
    # is sized for the longest thing that can appear in it and the short states
    # sit centred inside. Widening it makes the green button roomier than it
    # strictly needs to be; that is the cost of the row never moving, and it is
    # the cheaper of the two.
    #
    # IF A LONGER MESSAGE IS EVER ADDED, WIDEN THIS RATHER THAN LETTING IT WRAP
    # OR STRETCH. white-space: nowrap means an over-long label would push the
    # box wider and shove the date field sideways, which is exactly what this
    # was built to stop.
    slot_geom <- paste0("white-space: nowrap; flex-shrink: 0; ",
                        "font-size: 16px; padding: 10px 22px; ",
                        "font-weight: 600; width: 306px; text-align: center; ")

    # SAVE TO EXPERIMENT, BESIDE DOWNLOAD AND NEVER INSTEAD OF IT.
    # It is there only when the page holds a save token Fiji
    # accepted (save_target(), sent by the SAVE TO EXPERIMENT script), so an
    # app opened any other way shows Download alone, exactly as before. It
    # takes Download's states from the same two gates.
    #
    # IT SHARES THE SLOT'S 306 PX, NEVER ADDS TO THE BAR:
    # a 240 px button beside a 246 px slot ran the bar's
    # last control, Upload settings JSON, past the window's edge by 13 px at
    # 1440 wide, 87 at 1366 and 173 at 1280. At 306 px the bar's right edge is
    # 1248 px in a 1280 window. So while there is something to export the slot
    # holds the
    # pair, Download and Save to experiment folder, in the slot's own width; while the date
    # is missing it holds the message, as before. The tooltip names the
    # experiment in full and the notification names the folder written, so a
    # save into another experiment's folder is seen before and after the click.
    target <- save_target()
    # ONE LINE EACH. The two widths and the gap between them add up to the
    # slot's width, and the height is the single-line button's, so the bar does
    # not grow.
    pair_geom <- paste0("white-space: nowrap; flex-shrink: 0; ",
                        "display: inline-flex; align-items: center; ",
                        "justify-content: center; ",
                        "font-size: 14px; line-height: 1.15; padding: 4px 6px; ",
                        "font-weight: 600; text-align: center; height: 46px; ")
    # Download without its icon here: the label has no width to spare for one.
    pair_download <- paste0(pair_geom, "width: 118px; ")
    pair_save <- paste0(pair_geom, "width: 178px; ",
                        "background-color: #2c3e50; border-color: #1a252f; color: #fff; ")
    save_where <- paste0("Saves the same files as the zip into ", target,
                         ", in its _FluoroMAP Results folder, under _RESULTS - Measurement processing")

    if (is.null(valid_experiment_date())) {
      # BLANK AND UNREADABLE ARE DIFFERENT PROBLEMS AND GET DIFFERENT WORDS.
      #
      # One message for both would tell somebody who had just typed 2026-08-26
      # to "enter a date", which they plainly did. The full explanation is in
      # the tooltip and in the field's own placeholder; the box itself only has
      # room for which of the two problems it is.
      typed <- trimws(input$experiment_date %||% "")
      lbl <- if (nzchar(typed)) "Check date format" else "Enter date to download"
      tip <- if (nzchar(typed)) {
        "Write the date as MM/DD/YYYY or YYYY-MM-DD"
      } else {
        "Enter the experiment date to download"
      }
      # THE TITLE IS ON A WRAPPER, NOT ON THE BUTTON. It sat on the button, and
      # Bootstrap gives a disabled .btn pointer-events: none, so the element
      # under the pointer was the div around it and this tooltip never showed.
      # Measured: elementFromPoint() at the button's centre returned the
      # untitled div. The same fix as the grayed Download below.
      return(div(style = "display: flex; align-items: center; gap: 10px;",
        tags$span(
          title = tip,
          style = "display: inline-block; cursor: not-allowed;",
          tags$button(type = "button", class = "btn btn-lg", disabled = NA,
                      style = paste0(slot_geom,
                                     "background-color: #fcf8e3; ",
                                     "border-color: #faebcc; color: #8a6d3b; ",
                                     "cursor: not-allowed; opacity: 1;"),
                      lbl))
      ))
    }

    # THE DISPLAY IS OUT OF DATE: DOWNLOAD STAYS, GRAYED, AND IS NOT LIVE.
    #
    # A zip taken now would mix two moments. The summary, the replicate data
    # and the plot are the last run; settings.json is written from state, which
    # is the next one, so its settings would not reproduce its own figure. The
    # button stays where it is, slightly grayed, and says why on hover.
    #
    # AFTER THE DATE CHECK, NOT BEFORE IT. A missing date is the state that
    # needs words, and the Run Analysis button beside this one already says
    # the settings have changed.
    #
    # A REAL DISABLED ELEMENT, NEVER THE LIVE LINK STYLED GRAY. The download is
    # an ordinary GET behind the link's href - see the date gate's comment - so
    # a gray link would still be a live download.
    #
    # THE TITLE IS ON A WRAPPER. Bootstrap gives a disabled .btn
    # pointer-events: none, which also stops the browser showing a title
    # tooltip on it, so the hover has to land on the span around it.
    if (isTRUE(run_stale())) {
      if (!is.null(target)) {
        return(div(style = "display: flex; align-items: center; gap: 10px;",
          tags$span(
            title = "Run analysis to download or save",
            style = "display: inline-flex; gap: 10px; cursor: not-allowed;",
            tags$button(type = "button", class = "btn btn-lg", disabled = NA,
                        style = paste0(pair_download,
                                       "background-color: #27ae60; ",
                                       "border-color: #1e8449; color: #fff; ",
                                       "filter: grayscale(60%); opacity: 0.65;"),
                        "Download as zip"),
            tags$button(type = "button", class = "btn btn-lg", disabled = NA,
                        style = paste0(pair_save, "filter: grayscale(60%); opacity: 0.65;"),
                        "Save to experiment folder"))
        ))
      }
      return(div(style = "display: flex; align-items: center; gap: 10px;",
        tags$span(
          title = "Run analysis to download",
          style = "display: inline-block; cursor: not-allowed;",
          tags$button(type = "button", class = "btn btn-lg", disabled = NA,
                      style = paste0(slot_geom,
                                     "background-color: #27ae60; ",
                                     "border-color: #1e8449; color: #fff; ",
                                     "filter: grayscale(60%); opacity: 0.65;"),
                      "Download as zip"))
      ))
    }

    if (!is.null(target)) {
      return(div(style = "display: flex; align-items: center; gap: 10px;",
        chromium_download_button("download_summary", "Download as zip",
                       class = "btn-lg", icon = NULL,
                       style = paste0(pair_download,
                         "background-color: #27ae60; border-color: #1e8449; color: #fff;"
                       )),
        tags$span(
          title = save_where,
          style = "display: inline-block;",
          tags$button(id = "save_to_experiment", type = "button",
                      class = "btn btn-lg", style = pair_save, "Save to experiment folder"))
      ))
    }

    div(style = "display: flex; align-items: center; gap: 10px;",
        chromium_download_button("download_summary", "Download as zip",
                       class = "btn-lg",
                       style = paste0(slot_geom,
                         "background-color: #27ae60; border-color: #1e8449; color: #fff;"
                       ))
    )
  })

  # What Save to experiment did, as the page reports it: the folder written, or
  # why not. The page does the work (the SAVE TO EXPERIMENT script); R only says
  # so, in the app's own notifications.
  # The page was opened to save but Fiji refused its token: spent, expired, or
  # used by another window first. Said once, so a missing Save button is never
  # a mystery, and a token someone else used first does not pass unnoticed.
  observeEvent(input$save_unavailable, {
    showNotification(paste0("Save to experiment folder and Load from folder are not available in this ",
                            "window. To use them, open Measurement processing again from the ",
                            "FluoroMAP menu. Download as zip and uploading files work as usual."),
                     type = "warning", duration = 15)
  })

  observeEvent(input$save_result, {
    r <- input$save_result
    text <- as.character(r$text %||% "")[1]
    if (isTRUE(r$ok)) {
      showNotification(paste0("Saved to ", text), type = "message", duration = 10)
    } else {
      showNotification(paste0("Not saved. ", text), type = "error", duration = 15)
    }
  })

  # --- The download: its contents are listed under EXPORT above ---
  output$download_summary <- downloadHandler(
    filename = function() {
      base <- sanitize_export_base(input$experiment_title)
      # The measurement as shown, which a rename lets the operator type. Only
      # the characters no filename may carry are replaced, so a name the data
      # supplied names the zip exactly as it always has.
      meas <- gsub("[/\\\\:*?\"<>|]", "_", meas_label(input$selected_measurement))
      paste0(base, "_", meas, ".zip")
    },
    content = function(file) {
      # THE GATE IS HERE AS WELL AS ON THE BUTTON, AND BOTH ARE WANTED.
      #
      # A downloadHandler is served over an ordinary GET at a stable URL. Not
      # rendering the button removes the way in that anyone would find, but it
      # does not close the route - a reload, a bookmarked link, or the browser
      # restoring a tab can all reach this function with no button on screen.
      # The half that actually holds is the one in the handler.
      #
      # req() rather than stop(): a halted download is silent, and there is
      # nothing useful to say to a request that should not have been made.
      req(valid_experiment_date())
      # And not while the display is out of date: the zip would carry a
      # settings file that does not reproduce its own figure. Same reasoning as
      # the grayed button in download_ui, and the same two halves.
      req(!isTRUE(run_stale()))
      req(transformed_summary(), analysis_pipeline(), summary_plot_obj())

      # The title names the zip (filename above) and nothing inside it.
      title   <- input$experiment_title
      measure <- input$selected_measurement

      tmpdir  <- file.path(tempdir(), paste0("fluoromap_", format(Sys.time(), "%Y%m%d%H%M%S")))
      dir.create(tmpdir, showWarnings = FALSE, recursive = TRUE)
      on.exit(unlink(tmpdir, recursive = TRUE), add = TRUE)

      # --- 1. Plot ---
      exp_fmt <- input$export_format %||% pd$export_format
      exp_w   <- input$export_width  %||% pd$export_width
      exp_h   <- input$export_height %||% pd$export_height
      exp_dpi <- as.numeric(input$export_dpi %||% pd$export_dpi)
      # THE FILE IS NAMED FOR THE TOOL THAT DREW IT.
      #
      # One download used to mean one possible figure, so "Plot.png" was
      # unambiguous. It is not any more: an operator who exports a comparison
      # plot, switches tool and exports again gets two files with the SAME name,
      # and the second silently replaces the first in their downloads folder -
      # the export that survives being the one they did not mean to keep.
      #
      # The comparison plot keeps the plain name.
      tool_tag <- switch(input$plot_tool %||% pd$plot_tool,
        "distribution" = " - Distribution",
        "scatter"      = " - Scatter",
        ""
      )
      # Written by save_figure(), THE SAME CALL THE PREVIEW MAKES, so the file
      # is the figure that was on screen. figure_size() keeps a half-typed width
      # from reaching the device.
      exp_size  <- figure_size(exp_w, exp_h, pd)
      plot_name <- save_figure_or_png(summary_plot_obj(), tmpdir,
                                      paste0("Plot", tool_tag), exp_fmt,
                                      exp_size$width, exp_size$height, exp_dpi)

      # --- 2. Summary CSV ---
      csv_name <- "Summary.csv"
      csv_path <- file.path(tmpdir, csv_name)

      export_summary <- transformed_summary() |>
        arrange(Condition) |>
        mutate(Experiment_Date = input$experiment_date) |>
        relocate(Experiment_Date)
      write.csv(export_summary, csv_path, row.names = FALSE)

      # --- 3. Replicate data CSV (per-cell values of the analyzed measurement) ---
      # Constructed here at download time so the exported file carries exactly
      # ONE value column: the selected measurement with math operations already
      # applied and excluded conditions removed — i.e. the identical per-cell
      # values drawn as dots in the plot (see summary_plot_obj's `raw`). The
      # Multi-replicate analysis app consumes this file; a single, fully-transformed
      # column means there is no ambiguity about which measurement to analyze
      # and math propagates correctly (cross-channel math is matched per cell by
      # Image+CellNumber upstream in analyzed_data's pivot). Image and CellNumber
      # are also retained here (placed right after Experiment_Date) so every
      # exported value stays traceable back to a specific cell in a specific image.
      #
      # The value column is named after the y-axis title (which defaults to the
      # measurement name), falling back to the measurement if the title is blank
      # and suffixed if it would collide with an identifier column name.
      #
      # THE ONE FILE NAMED FOR SOMETHING, AND IT IS THE EXPERIMENT DATE. Every
      # other file stays inside its zip; this one is carried out of it, beside
      # the same file from the other replicates, because Multi-replicate
      # analysis's batch upload takes them from one folder. With a plain name
      # they would all be "Replicate Data.csv" and could not share it. The title
      # would not separate them either, since replicates of one experiment
      # usually share it; the date does, and Download cannot be reached without
      # one. Slashes become hyphens, since they cannot be in a filename.
      indiv_name <- paste0("Replicate Data (",
                           gsub("/", "-", valid_experiment_date(), fixed = TRUE),
                           ").csv")
      indiv_path <- file.path(tmpdir, indiv_name)

      value_name <- trimws(input$y_axis_title %||% "")
      if (!nzchar(value_name)) value_name <- meas_label(measure)
      # Tested against the SHARED IDENTIFIER_COLS, not a hand-written list.
      # This guard and the Multi-replicate analysis app's value-column detection are the
      # same contract read from opposite ends, and while they were written
      # separately this copy omitted "Replicate": a y-axis title of "Replicate"
      # exported a column the importer could not see as a measurement, and the
      # file was rejected as malformed. The fault was here, in the writer.
      if (value_name %in% IDENTIFIER_COLS) {
        value_name <- paste0(value_name, "_value")
      }

      # THE OUTLIER TEST THESE VALUES WENT THROUGH, ON EVERY ROW, "none"
      # included. Multi-replicate analysis reads it to refuse fencing a
      # replicate twice, and to complete a set where only some replicates were
      # fenced; an export without the column counts there as no test, so an
      # explicit "none" is what tells a new file from an old one.
      #
      # From the run that produced these rows - the pipeline's own fence, Within
      # and math - not from the controls, for the reason the Outliers CSV below
      # gives. A raw-data fence the math did not change is recorded as
      # post-math: it classified exactly the values exported here.
      p <- analysis_pipeline()
      fenced_on <- if (identical(p$mode, "raw") && isTRUE(p$math_changed)) {
        "raw"
      } else {
        "post_math"
      }
      outlier_marker <- outlier_test_marker(p$fence, fenced_on)

      # AND WHAT THE SELECTIONS ARE, on every row, blank when the set does not
      # record it: Multi-replicate analysis names a pool of different kinds on
      # its rows.
      set_obj <- set_object()
      inc_raw <- included_raw_conditions()
      export_individual <- p$data |>
        filter(raw_Condition %in% inc_raw) |>
        select(any_of(c("Image", "CellNumber")),
               Group, Condition, all_of(measure)) |>
        rename(!!value_name := !!sym(measure)) |>
        arrange(Group, Condition) |>
        mutate(Experiment_Date = input$experiment_date,
               !!OUTLIER_TEST_COL := outlier_marker,
               !!OBJECT_COL := if (is.na(set_obj)) "" else set_obj) |>
        relocate(Experiment_Date, all_of(OUTLIER_TEST_COL), all_of(OBJECT_COL),
                 any_of(c("Image", "CellNumber")))
      write.csv(export_individual, indiv_path, row.names = FALSE)

      # --- 4. Settings JSON for reproducibility ---
      # Written from state, which is what a restore reads it back into. While
      # this read the inputs, save and restore went through different doors:
      # anything the browser had not echoed back was absent from the file, and
      # the file was the only record.
      uc         <- unique_conditions()
      ga         <- cond_group()
      disp       <- cond_display()
      inc        <- cond_include()
      gnames     <- group_names()
      n_grps     <- safe_group_count(n_groups_state())
      ops        <- math_ops()
      n_math     <- length(ops)
      src_records <- loaded_sources()
      src_labels  <- source_labels()

      # The scatter's axes in the order its pickers and its plot resolve them: a
      # restored pick first. The pickers are only drawn on the scatter, so after
      # a restore onto another tool the inputs do not exist yet.
      axis_pick <- function(ax) {
        ov <- as.character(scatter_axis_override()[[ax]] %||% "")[1]
        if (!is.na(ov) && nzchar(ov)) return(ov)
        id <- paste0("scatter_", ax)
        input[[id]] %||% pd[[id]]
      }

      settings <- list(
        # 2.9 adds `sources` (the merged upload set) and two fingerprint keys.
        # 2.8 added the Visualization strip's controls and the three x-axis
        # layouts. AN OLDER FILE STILL RESTORES: every read on the way back in
        # goes through `%||% PLOT_DEFAULTS$<key>`, so a key the file predates
        # supplies the current default rather than leaving whatever the session
        # happened to be set to - and saved_sources() turns a pre-2.9 file's
        # lone `csv_source` into the one-row set it describes. Nothing reads
        # this string to decide anything: it is a record, and the defaulting is
        # what makes it safe.
        # 2.10 adds the three plotting tools: the tool selector, the ridgeline's
        # four controls and the scatter's nine.
        #
        # 2.10 IS LATER THAN 2.9, AND THAT IS SAFE ONLY BECAUSE NOTHING COMPARES
        # THESE STRINGS. Read as a number 2.10 < 2.9; read as a version it is
        # the next one. Every restore path defaults through PLOT_DEFAULTS rather
        # than branching on this value, so the ordering never has to be decided.
        # If anything ever does compare it, make it compare components.
        # 2.12 adds `outlier_test`, the fence and its Within, which no earlier
        # file saved; restoring one of those leaves the outlier test off.
        # 2.13 adds no key but two values: x_label_angle "auto" and
        # dist_palette "solid". An older build offers neither choice.
        # 2.14 adds the y-axis truncation: y_cut_from, y_cut_to, y_cut_share.
        # y_cut_share is not written: its field is gone, the
        # cap is fixed, and a file carrying it restores to the fixed cap. No
        # version change, since an older build reading a file without it falls
        # back to the same 30.
        # A file without them restores to no cut.
        # 2.15 adds the scatter's axis titles, scatter_x_title and
        # scatter_y_title. A file without them titles both axes by their
        # measurements, as before.
        # 2.16 adds `measurement_renames`, the Rename measurements rows. A
        # file without it restores to no renames. Every other key that names
        # a measurement still names its original column.
        # 2.17 adds `plot_y_percent`, the Values as percent tick. A file
        # without it restores to plain values.
        # 1.0 IS THE FIRST RELEASE. The numbers above are the development
        # versions a file saved before it carries, and those files still restore.
        fluoromap_version = "1.0",
        # WHEN THIS EXPORT WAS BUILT, in UTC so it reads the same wherever it
        # is opened. A record, like `sources`: nothing restores it, so no
        # version change. Repeat analysis lists the saved results in a folder
        # by it, since a copied folder's own time is the copy's.
        exported_at       = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
        experiment_title  = title %||% "",
        experiment_date   = input$experiment_date %||% "",
        groups = list(
          count = n_grps,
          names = setNames(
            lapply(seq_len(n_grps), function(i) {
              if (i <= length(gnames)) gnames[[i]] else ""
            }),
            as.character(seq_len(n_grps))
          )
        ),
        conditions = setNames(
          lapply(as.character(uc), function(c) {
            list(
              display_name = pick(disp, c, c),
              group        = as.integer(pick(ga, c, 1L)),
              plot_include = isTRUE(pick(inc, c, TRUE))
            )
          }),
          uc
        ),
        condition_order      = cond_order(),
        # The group drag order, alongside the condition one. Both are how the
        # operator organised the data rather than how they styled the plot,
        # which is why neither lives under `plot` and neither is touched by
        # Reset to defaults.
        group_order          = group_order(),
        # The ORIGINAL column name, as every measurement reference in this
        # file is; the rows below say what each is shown as.
        selected_measurement = measure,
        # The rows as the operator left them, refused ones included, so a
        # restore puts back exactly what was on screen.
        measurement_renames  = lapply(meas_renames(), function(r) {
          list(from = as.character(r$from %||% ""),
               to   = as.character(r$to   %||% ""))
        }),
        # THE SOURCE IS PER FILE NOW, so this records the whole upload set in
        # row order. `csv_source` is kept alongside it, holding the first
        # file's parser, PURELY so a file written here still restores in an
        # older build - and so this build can read a file written by one, where
        # `sources` does not exist. Neither side has to know about the other.
        csv_source          = (src_records[[1]]$source %||% "imagej"),
        sources = lapply(seq_along(src_records), function(i) {
          list(
            label      = src_labels[i],
            file       = src_records[[i]]$name %||% "",
            csv_source = src_records[[i]]$source %||% "imagej",
            n_cells    = as.integer(src_records[[i]]$n_cells %||% 0L)
          )
        }),
        data_fingerprint = list(
          conditions       = uc,
          channels         = detected_channels(),
          sub_measurements = detected_measurements(),
          measurements     = Measurements(),
          # The joined size, so a restore can say "this is not the same merge"
          # rather than only "these measurement columns differ".
          n_sources        = length(src_records),
          n_cells_joined   = as.integer(nrow(tidy_data()))
        ),
        math_operations = if (n_math > 0) {
          lapply(ops, function(op) {
            list(
              within   = op$within   %||% "Conditions",
              type     = op$type     %||% "Divide",
              operand1 = op$operand1 %||% "All",
              operand2 = op$operand2 %||% "All",
              ref_scope = op$ref_scope %||% "pooled"
            )
          })
        } else {
          list()
        },
        # THE OUTLIER TEST, BESIDE THE MATH IT RUNS BEFORE OR AFTER. Analysis,
        # not styling, so not under `plot`. Written from state - the fence the
        # pipeline filters with and the Within it reads - not from the controls,
        # which a collapsed panel leaves holding stale values. Leaving it out,
        # as every file before 2.12 did, restored an analysis without the
        # filter it was run with.
        outlier_test = list(
          fence  = outlier_fence(),
          within = outlier_mode()
        ),
        plot = list(
          y_axis_title    = input$y_axis_title %||% pd$y_axis_title,
          plot_units      = input$plot_units %||% pd$units,
          plot_title_size = num_or(input$plot_title_size, pd$title_size),
          y_font_size     = num_or(input$y_font_size, pd$y_title_size),
          y_axis_text_size = num_or(input$y_axis_text_size, pd$y_axis_size),
          x_font_size     = num_or(input$x_font_size, pd$x_size),
          group_font_size = num_or(input$group_font_size, pd$group_size),
          n_font_size     = num_or(input$n_font_size, pd$n_size),
          n_count_case    = input$n_count_case %||% pd$n_case,
          n_count_descriptor = input$n_count_descriptor %||% pd$n_descriptor,
          plot_type       = input$plot_type %||% pd$plot_type,
          plot_order_mode = input$plot_order_mode %||% pd$order_mode,
          facet_spacing   = num_or(input$facet_spacing, pd$facet_spacing),
          plot_color      = input$plot_color %||% pd$color,
          neutral_tone    = input$neutral_tone %||% pd$neutral_tone,
          swarm_width     = num_or(input$swarm_width, pd$swarm_width),
          # Saved from state, so a settings file records what was DRAWN rather
          # than what the browser happened to be showing.
          include_violin  = isTRUE(plot_layers$violin),
          violin_opacity  = num_or(input$violin_opacity, pd$violin_opacity, 0, 1),
          color_points_by_group = input$color_points_by_group %||%
                                    pd$color_points_by_group,
          color_violin_by_group = input$color_violin_by_group %||%
                                    pd$color_violin_by_group,
          color_mean_by_group   = input$color_mean_by_group %||%
                                    pd$color_mean_by_group,
          points_color    = input$points_color %||% pd$points_color,
          violin_color    = input$violin_color %||% pd$violin_color,
          mean_color      = input$mean_color   %||% pd$mean_color,
          mean_marker     = input$mean_marker %||% pd$mean_marker,
          plot_gridlines  = input$plot_gridlines %||% pd$gridlines,
          plot_border     = input$plot_border %||% pd$border,
          legend_pos      = input$legend_pos %||% pd$legend_pos,
          group_names_as  = input$group_names_as %||% pd$group_names_as,
          x_label_angle   = input$x_label_angle %||% pd$x_label_angle,
          bar_width       = num_or(input$bar_width, pd$bar_width),
          dot_size        = num_or(input$dot_size, pd$dot_size),
          dot_opacity     = num_or(input$dot_opacity, pd$dot_opacity, 0, 1),
          errbar_cap_width = num_or(input$errbar_cap_width, pd$errbar_cap),
          y_min           = input$y_min %||% pd$y_min,
          y_max           = input$y_max %||% pd$y_max,
          y_cut_from      = input$y_cut_from %||% pd$y_cut_from,
          y_cut_to        = input$y_cut_to %||% pd$y_cut_to,
          plot_axis_lines = input$plot_axis_lines %||% pd$axis_lines,
          plot_y_title    = input$plot_y_title %||% pd$y_title,
          plot_y_values   = input$plot_y_values %||% pd$y_values,
          plot_y_percent  = input$plot_y_percent %||% pd$y_percent,
          plot_y_units    = input$plot_y_units %||% pd$y_units,
          plot_errorbars  = input$plot_errorbars %||% pd$errorbars,
          plot_dots       = input$plot_dots %||% pd$dots,
          plot_n_count    = input$plot_n_count %||% pd$n_count,
          plot_legend     = input$plot_legend %||% pd$legend,

          # --- Which tool the figure is, and the two tools' own controls -----
          #
          # WRITTEN WHATEVER TOOL IS SHOWING. A settings file records the whole
          # panel, not the active half of it: an operator who saves from the
          # scatter and later restores expects their ridgeline bandwidth back
          # too. Every key defaults through PLOT_DEFAULTS on the way in, so a
          # file that predates a control still restores to the current default
          # rather than to whatever the session happened to hold.
          plot_tool       = input$plot_tool %||% pd$plot_tool,

          dist_palette    = input$dist_palette %||% pd$dist_palette,
          dist_smoothing  = num_or(input$dist_smoothing, pd$dist_smoothing),
          dist_overlap    = num_or(input$dist_overlap, pd$dist_overlap),
          dist_trim_pct   = num_or(input$dist_trim_pct, pd$dist_trim_pct),
          dist_baselines  = input$dist_baselines %||% pd$dist_baselines,

          # THE AXIS PICKS ARE SAVED AS COLUMN NAMES, which is the only thing
          # that can survive a different upload. On restore they are checked
          # against the measurements actually present and fall back to the first
          # two distinct columns if the file no longer carries them - a picker
          # naming a column that does not exist matches nothing, silently.
          scatter_x       = axis_pick("x"),
          scatter_y       = axis_pick("y"),
          scatter_fit     = input$scatter_fit %||% pd$scatter_fit,
          scatter_layout  = input$scatter_layout %||% pd$scatter_layout,
          scatter_size    = num_or(input$scatter_size, pd$scatter_size),
          scatter_alpha   = num_or(input$scatter_alpha, pd$scatter_alpha, 0, 1),
          scatter_contours = input$scatter_contours %||% pd$scatter_contours,
          scatter_color_by_cond = input$scatter_color_by_cond %||% pd$scatter_color_by_cond,
          scatter_x_min   = input$scatter_x_min %||% pd$scatter_x_min,
          scatter_x_max   = input$scatter_x_max %||% pd$scatter_x_max,
          scatter_x_title = input$scatter_x_title %||% pd$scatter_x_title,
          scatter_y_title = input$scatter_y_title %||% pd$scatter_y_title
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

      files_to_zip <- c(csv_name, indiv_name, plot_name, json_name)

      # --- 5. Outliers CSV (only when outlier test is active and found hits) ---
      oc <- active_outlier_result()
      if (!is.null(oc$outliers) && nrow(oc$outliers) > 0) {
        # The fence the pipeline actually ran with, not the control's current
        # reading - a collapsed panel leaves input$outlier_cutoff holding the
        # value it had when it was destroyed, and the CSV would then name a
        # fence that produced none of the rows in it.
        cutoff_val <- outlier_fence()
        fence_label <- if (identical(cutoff_val, "inner")) {
          "Inner fence (1.5xIQR)"
        } else {
          "Outer fence (3.0xIQR)"
        }
        outlier_csv_name <- "Outliers.csv"
        outlier_export <- oc$outliers |>
          mutate(
            Fence = fence_label,
            Experiment_Date = input$experiment_date
          ) |>
          relocate(Experiment_Date) |>
          select(Experiment_Date, Group, Condition,
                 any_of(c("Image", "CellNumber")),
                 all_of(measure), Fence) |>
          # Headed with the measurement's shown name, which a rename cannot
          # make collide with the columns beside it; see
          # measurement_rename_reserved().
          rename(!!meas_label(measure) := !!sym(measure)) |>
          arrange(Group, Condition)
        write.csv(outlier_export, file.path(tmpdir, outlier_csv_name),
                  row.names = FALSE)
        files_to_zip <- c(files_to_zip, outlier_csv_name)
      }

      # --- 6. Source data: what the run started from ---
      #
      # tidy_data() whole: every condition under its raw name and every
      # measurement under its original one, with no group, exclusion, math
      # operation or fence - the upload, parsed and joined, and nothing the
      # operator did to it. The measurement renames travel in Settings.json. Loaded back into this app with
      # Settings.json beside it, it reproduces this analysis; see
      # parse_source_data().
      #
      # IT IS THE UPLOAD SET THE RUN USED. Any change to an upload clears the
      # run (the observer on file_store), and a rename that requalifies a column
      # marks the display out of date, so either one closes the gate at the top
      # of this handler before this file could pair with another run's figure.
      write_source_data(tidy_data(), file.path(tmpdir, "Source data.csv"),
                        set_object(), set_selection_set())
      files_to_zip <- c(files_to_zip, "Source data.csv")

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
  #   propagating   validate the fingerprint, then ASSIGN the condition, math
  #                 and outlier-test state, and run the analysis. No waiting,
  #                 no verifying.
  #   phase2_apply  push plot styling and export settings. Fire and forget.
  #
  # WHY THERE IS ALMOST NOTHING LEFT HERE. This was 526 lines: eight states,
  # eight observers, four invalidateLater polls, six reactiveVals and two
  # expected-value lists. All of it existed to answer one question — "have the
  # values I pushed to the browser come back yet?" — which had to be asked
  # because the analysis read its settings out of browser inputs.
  #
  # It could not work. Phase 1 set analysis_complete(FALSE), which hid the
  # panel holding the drag list, which was the only thing that produced
  # input$condition_levels, which Phase 1 then blocked on: the restore switched
  # off the panel feeding the input it waited for. It timed out after ~6 s and
  # applied nothing, and could only ever have succeeded when the saved settings
  # already matched what was on screen.
  #
  # The condition settings and the math operations now live in reactiveVals
  # that R owns, so there is nothing to verify: the analysis cannot run before
  # the state is right, because it reads the state. See the CONDITION STATE
  # block above, and math_ops alongside it.
  #
  # THE 6 s BUDGETS WOULD NOT HAVE SURVIVED DEPLOYMENT EITHER. They were tuned
  # locally; a single flush under webR has been measured at over two minutes,
  # so every gate here would have timed out in the browser even once the bug
  # above was fixed. Raising the numbers is not the fix — not needing them is.
  #
  # pending_settings holds the parsed JSON for the duration and is cleared when
  # restoration completes. The renderers do not read it; state does.
  # ===========================================================================

  # --- JSON upload handler ---
  # The JSON fileInput is hidden until at least one CSV has parsed
  # (conditionalPanel on output.csv_uploaded), so there is always a loaded
  # source by the time this runs.
  observeEvent(input$json_file, {
    ps <- tryCatch({
      json_text <- paste(readLines(input$json_file$datapath, warn = FALSE),
                         collapse = "\n")
      fromJSON(json_text, simplifyVector = TRUE, simplifyDataFrame = FALSE)
    }, error = function(e) NULL)
    # WHOSE FILE IT IS, BEFORE ANYTHING CHANGES. Both apps name theirs
    # Settings.json, and the other one's cleared this app's groups, math and
    # outlier test and then said "Settings applied."
    refusal <- if (!is.list(ps) || is.null(names(ps))) {
      "This is not a FluoroMAP settings file, or it is damaged. Nothing was changed"
    } else if (!is.null(ps$fluoromap_replicates_version)) {
      "These settings are from Multi-replicate analysis. Load them there"
    } else if (is.null(ps$fluoromap_version)) {
      "This is not a Settings.json from Measurement processing. Nothing was changed"
    }
    want <- tryCatch(saved_sources(ps), error = function(e) NULL)
    if (is.null(refusal) && is.null(want)) {
      refusal <- "This settings file is damaged. Nothing was changed"
    }
    if (!is.null(refusal)) {
      showNotification(refusal, type = "error", duration = 12)
      return()
    }

    pending_settings(ps)

    # --- Apply the saved file names ------------------------------------------
    #
    # THERE IS NOTHING TO RESTORE ABOUT THE CSV SOURCE ANY MORE, and a
    # substantial piece of machinery went with it. A settings file still
    # RECORDS which parser read each file, but that is now a fact about the
    # file rather than a setting: read_source() establishes it by parsing, so
    # a restore cannot disagree with it and there is nothing to push, nothing
    # to echo back, and nothing to wait for. The gate this observer used to
    # open with - and the notification telling the operator their source had
    # been changed for them - are both gone.
    #
    # THE FILES THEMSELVES CANNOT BE RESTORED. No browser will let a page
    # populate a file field, so a settings file records what the upload set
    # WAS and this matches it up by row position against what the operator has
    # actually uploaded. A different number of rows is worth saying out loud:
    # the measurement columns will not be the ones the settings were saved
    # against, and the fingerprint check below will say so in more detail.
    #
    # NOT ONTO A SOURCE DATA FILE. It stands in for the whole set it was written
    # from, and its columns already carry the names those files' labels gave
    # them, so there is nothing to match by position: file 1's label would name
    # the row after one of the files it stands for, and a set of three would read
    # as a row-count mismatch when it is not one. The settings loader is shown
    # only once a file has loaded, so what the row holds is known here.
    keys <- slot_keys()
    if (length(want) > 0 && !loaded_is_source_data()) {
      n <- min(length(want), length(keys))
      ov <- label_override()
      for (i in seq_len(n)) {
        lab <- trimws(want[[i]]$label %||% "")
        if (nzchar(lab)) {
          updateTextInput(session, paste0("src_name_", keys[i]), value = lab)
          ov[[keys[i]]] <- lab
        }
      }
      label_override(ov)

      if (length(want) != length(keys)) {
        showNotification(
          paste0("These settings were saved from ", length(want), " file",
                 if (length(want) != 1) "s" else "", " and there ",
                 if (length(keys) == 1) "is 1 upload row" else
                   paste0("are ", length(keys), " upload rows"),
                 ". Files are matched by their order, so check the ",
                 "measurement and the math"),
          type = "warning", duration = 12
        )
      }
    }

    updateTextInput(session, "experiment_title",
                    value = ps$experiment_title %||% "")
    # A DATE ALREADY TYPED STAYS. It belongs to the files on screen, and these
    # settings may come from another day's experiment. One filled in from the
    # file is said, for the same reason.
    file_date <- as.character(ps$experiment_date %||% "")[1]
    if (!nzchar(trimws(input$experiment_date %||% "")) && !is.na(file_date) && nzchar(file_date)) {
      updateTextInput(session, "experiment_date", value = file_date)
      showNotification(paste0("Experiment date set to ", file_date,
                              " from the settings file. Change it if these files are from another day"),
                       type = "message", duration = 10)
    }

    restore_step("propagating")
  })

  # A settings file that parses but holds something in a shape this app never
  # writes: say so and let go, rather than end the session.
  settings_damaged <- function(e) {
    if (inherits(e, "shiny.silent.error")) stop(e)
    pending_settings(NULL)
    restore_step("done")
    showNotification(
      paste0("This settings file is damaged, so only some of it was applied. ",
             "Check the groups, math and outlier test"),
      type = "error", duration = NULL)
  }

  # --- Propagation: validate, assign state, run ---
  # Fires when CSV arrives while settings are pending, or when JSON was
  # loaded after CSV. Validates the saved data fingerprint, then pushes
  # condition renames/groups/order and auto-fires Run Analysis.
  observe({
    ps   <- pending_settings()
    step <- restore_step()
    req(ps, step == "propagating")
    tryCatch(propagate_settings(ps), error = settings_damaged)
  })

  # A plain function, called by the observer above alone, whose dependencies
  # its reads therefore are.
  propagate_settings <- function(ps) {
    # THE GATE THAT STOOD HERE IS GONE, and nothing replaced it.
    #
    # It waited for each row to have been re-read under the parser the settings
    # file named, because the restore used to push a CSV-source control and had
    # to know when the re-parse had landed. With the format established by
    # parsing there is no push, so there is nothing to wait for: a file that is
    # loaded has already been read correctly, and one that is not never will
    # be. Both of the restore's stalling failures lived in that gate.
    want <- saved_sources(ps)

    # A missing condition list therefore means the files genuinely cannot be
    # read, not that they have not been tried yet. Say so and stop, rather than
    # sitting behind the overlay forever waiting for data that is never coming.
    uc <- tryCatch(unique_conditions(), error = function(e) NULL)
    if (is.null(uc) || length(uc) == 0) {
      j <- tryCatch(joined_sources(), error = function(e) NULL)
      why <- if (!is.null(j) && !is.null(j$err)) {
        j$err
      } else {
        "none of the loaded files could be read"
      }
      showNotification(
        paste0("Settings not applied: ", why),
        type = "error", duration = 12
      )
      pending_settings(NULL)
      restore_step("done")
      return()
    }

    # --- Data fingerprint validation ---
    fp       <- ps$data_fingerprint
    warnings <- character(0)

    # Upload-set mismatch. Reported BEFORE the fingerprint checks because it
    # explains most of them: a settings file saved from three merged files,
    # restored onto one, produces a different set of measurement columns and
    # every check below then fires about a consequence rather than the cause.
    #
    # A SOURCE DATA FILE IS THE SAVED MERGE, NOT A DIFFERENT UPLOAD SET. It is
    # one file standing in for however many were joined, so the file count, the
    # channel count and the sub-region count all differ from the saved set by
    # construction, and none of those differences reaches a measurement name.
    # What it has to match is the merge itself: its size here, and its
    # conditions and measurement columns below.
    cur_src <- loaded_sources()
    from_sd <- loaded_is_source_data()
    if (length(want) > 0 && length(cur_src) != length(want) && !from_sd) {
      warnings <- c(warnings, paste0(
        "These settings were saved with ", length(want), " file",
        if (length(want) != 1) "s" else "", ", and ", length(cur_src),
        if (length(cur_src) != 1) " are" else " is",
        " loaded now. Check the measurement and the math"
      ))
    } else if (length(want) > 0 && !is.null(fp$n_cells_joined)) {
      joined_now <- tryCatch(nrow(tidy_data()), error = function(e) NA_integer_)
      saved_join <- suppressWarnings(as.integer(fp$n_cells_joined))
      if (!is.na(joined_now) && !is.na(saved_join) && joined_now != saved_join) {
        warnings <- c(warnings, paste0(
          "These settings were saved with ", saved_join, " selections, and ",
          joined_now, " are loaded now"
        ))
      }
    }

    if (!is.null(fp)) {
      saved_conds <- fp$conditions
      saved_chans <- fp$channels
      saved_meas  <- fp$measurements
      saved_subs  <- fp$sub_measurements

      # Condition name mismatch
      if (!is.null(saved_conds) && !setequal(saved_conds, uc)) {
        new_conds <- setdiff(uc, saved_conds)
        dropped   <- setdiff(saved_conds, uc)
        if (length(new_conds) > 0)
          warnings <- c(warnings, paste0(
            if (length(new_conds) == 1) "A condition" else "Conditions",
            " not in these settings start", if (length(new_conds) == 1) "s",
            " with ", if (length(new_conds) == 1) "its own name" else "their own names",
            ", in group 1: ", paste(new_conds, collapse = ", ")))
        if (length(dropped) > 0)
          warnings <- c(warnings, paste0(
            "In the settings but not in these files: ", paste(dropped, collapse = ", ")))
      }

      # Channel count mismatch. Not for Source data, whose channels are already
      # folded into its column names; see from_sd above.
      cur_chans <- tryCatch(detected_channels(), error = function(e) NULL)
      if (!from_sd && !is.null(saved_chans) && !is.null(cur_chans) &&
          length(saved_chans) != length(cur_chans)) {
        warnings <- c(warnings, paste0(
          "These settings were saved with ", length(saved_chans),
          if (length(saved_chans) == 1) " channel, and " else " channels, and ",
          length(cur_chans), if (length(cur_chans) == 1) " is" else " are",
          " loaded now. Check the measurement and the math"
        ))
      }

      # Sub-region (Measurement) count mismatch. Measurement is a faceting
      # dimension now, so a change in it renames every measurement column and
      # therefore invalidates the saved selection and any math operations. Not
      # for Source data, for the same reason as the channels.
      cur_subs <- tryCatch(detected_measurements(), error = function(e) NULL)
      if (!from_sd && !is.null(saved_subs) && !is.null(cur_subs) &&
          !setequal(saved_subs, cur_subs)) {
        warnings <- c(warnings, paste0(
          "These settings were saved with region ",
          paste(saved_subs, collapse = ", "), ", and region ",
          paste(cur_subs, collapse = ", "),
          " is loaded now. Check the measurement and the math"
        ))
      }

      # Measurement column mismatch
      cur_meas <- tryCatch(Measurements(), error = function(e) NULL)
      if (!is.null(saved_meas) && !is.null(cur_meas) &&
          !setequal(saved_meas, cur_meas)) {
        added   <- setdiff(cur_meas, saved_meas)
        removed <- setdiff(saved_meas, cur_meas)
        parts <- character(0)
        if (length(added) > 0)
          parts <- c(parts, paste0("new: ", paste(added, collapse = ", ")))
        if (length(removed) > 0)
          parts <- c(parts, paste0("missing: ", paste(removed, collapse = ", ")))
        warnings <- c(warnings, paste0(
          "The measurements are not the ones these settings were saved with (",
          paste(parts, collapse = ". "), "). Check the measurement and the math"
        ))
      }
    }

    if (length(warnings) > 0) {
      showNotification(
        tags$div(
          tags$strong("Settings applied. Check these:"),
          tags$ul(lapply(warnings, tags$li))
        ),
        type = "warning", duration = 15
      )
    }

    # The CSV source was applied by the upload handler above, before this
    # observer could run — see the comment there for why it cannot live here.

    # --- Apply group count and group names ---
    saved_group_count <- safe_group_count(ps$groups$count %||% 1)
    n_groups_state(saved_group_count)
    group_count_seen <<- saved_group_count
    saved_gnames <- ps$groups$names
    group_names(vapply(seq_len(saved_group_count), function(i) {
      v <- pick(saved_gnames, as.character(i))
      if (is.null(v) || v == "") paste("Group", i) else as.character(v)
    }, character(1)))

    # The group drag order. STATE R OWNS, so it is assigned here in phase 1
    # rather than pushed to the browser in phase 2 - the same reason the
    # condition order is. A file written before 2.8 carries no group_order at
    # all, and NULL is exactly right for that: effective_group_levels() then
    # falls back to the group names in index order.
    #
    # Not reconciled here on purpose. The names it must agree with come from
    # group_names() assigned immediately above, and effective_group_levels()
    # already discards an order that does not match what is present - doing it
    # in two places invites the two rules to drift.
    group_order(ps$group_order)

    # --- Apply condition renames, groups, inclusion and order ---
    saved_cond_settings <- ps$conditions
    full_order <- NULL   # set below if condition_order + conditions are available
    if (!is.null(saved_cond_settings) && !is.null(ps$condition_order)) {
      matching_raw <- intersect(names(saved_cond_settings), uc)
      new_raw      <- setdiff(uc, names(saved_cond_settings))

      saved_display <- vapply(matching_raw, function(c) {
        saved_cond_settings[[c]]$display_name %||% c
      }, character(1))

      valid_order <- intersect(ps$condition_order, unique(saved_display))
      new_display <- new_raw
      full_order  <- c(valid_order, setdiff(new_display, valid_order))

      all_display <- c(saved_display, setNames(new_raw, new_raw))
      all_groups  <- c(
        vapply(matching_raw, function(c) {
          as.integer(saved_cond_settings[[c]]$group %||% 1L)
        }, integer(1)),
        setNames(rep(1L, length(new_raw)), new_raw)
      )

      raw_info <- data.frame(
        raw     = names(all_display),
        display = as.character(all_display),
        group   = as.integer(all_groups[names(all_display)]),
        stringsAsFactors = FALSE
      )
      raw_info$display_pos <- match(raw_info$display, full_order)
      raw_info$display_pos[is.na(raw_info$display_pos)] <- nrow(raw_info) + 1L
      raw_info <- raw_info[condition_row_order(raw_info$display,
                                               raw_info$display_pos,
                                               raw_info$group), ]

      all_include <- vapply(as.character(uc), function(c) {
        cs <- saved_cond_settings[[c]]
        if (is.null(cs) || is.null(cs$plot_include)) TRUE else isTRUE(cs$plot_include)
      }, logical(1))

      # THE ASSIGNMENT THAT REPLACES THE WHOLE PHASE 1 GATE.
      cond_display(setNames(as.character(all_display), names(all_display)))
      cond_group(setNames(as.list(as.integer(all_groups[names(all_display)])),
                          names(all_display)))
      cond_include(setNames(all_include, as.character(uc)))
      cond_order(full_order)
      display_order(raw_info$raw)
    } else {
      # No condition block in the file: keep whatever is on screen, but still
      # seed state so nothing downstream reads a NULL.
      cur_disp <- cond_display()
      if (is.null(cur_disp)) {
        cond_display(setNames(as.character(uc), as.character(uc)))
        cond_group(setNames(as.list(rep(1L, length(uc))), as.character(uc)))
        cond_include(setNames(rep(TRUE, length(uc)), as.character(uc)))
        cond_order(unique(as.character(uc)))
      }
      display_order(uc)
    }

    # Re-render the condition panel and the drag list FROM the state just
    # assigned. Without this the DOM keeps the old values whenever the restore
    # changed something that invalidates neither renderer — a reordering with
    # no renames invalidates nothing at all — and the next input event writes
    # those stale values straight back over the restore.
    ui_resync(isolate(ui_resync()) + 1L)

    # --- Apply the measurement renames ---
    # An assignment, as the math is; rename_ui renders the rows from it on the
    # ui_resync bump above. A file before 2.16 carries none and restores to
    # none. A row naming a column this data lacks is kept and shows as
    # missing, as a math operand does. is.list() first, for a hand-edited file.
    saved_renames <- if (is.list(ps$measurement_renames)) ps$measurement_renames
    meas_renames(lapply(saved_renames %||% list(), function(r) {
      if (!is.list(r)) r <- list()
      list(from = as.character(r$from %||% "")[1],
           to   = as.character(r$to   %||% "")[1])
    }))

    # --- Apply selected measurement ---
    # STATE FIRST, THEN THE PUSH. measurement_intent is what measurement_select
    # renders from, so recording it here is what survives the renderUI rebuild
    # that a changed measurement list triggers; the updateSelectInput only
    # makes the control LOOK right in the case where no rebuild happens.
    #
    # A SAVED MEASUREMENT THESE RESULTS DO NOT HAVE IS REFUSED, NOT REPLACED.
    # The select would fall back to its first entry and the run below would
    # analyze that column under the saved settings with nothing on screen
    # saying so (a column renamed since the save). So the saved
    # measurement is left unset, the run is skipped, and a message that stays
    # until it is closed names the column and asks for a choice. The
    # fingerprint's warning above still lists every missing column.
    meas_missing <- NULL
    if (!is.null(ps$selected_measurement)) {
      eff_meas <- tryCatch(effective_measurements(), error = function(e) NULL)
      saved_meas <- as.character(ps$selected_measurement)[1]
      if (!is.null(eff_meas) && saved_meas %in% eff_meas) {
        measurement_intent(saved_meas)
        updateSelectInput(session, "selected_measurement",
                          selected = saved_meas)
      } else if (!is.null(eff_meas) && !is.na(saved_meas) && nzchar(saved_meas)) {
        meas_missing <- saved_meas
      }
    }

    # --- Run the analysis ---
    # Directly, in this same observer. Everything it reads is now state that
    # was assigned above, so there is nothing to wait for and nothing to
    # verify.
    #
    # NOTE WHAT IS NOT HERE: analysis_complete(FALSE). Setting it was half the
    # original bug — it hid the panel containing the drag list, which was the
    # only producer of the input the gate then blocked on. Nothing needs the
    # panel torn down; the analysis is simply re-run.
    # --- Apply math operations ---
    # An assignment, like everything else. math_ui renders from this.
    saved_ops <- ps$math_operations
    math_ops(if (is.null(saved_ops)) list() else lapply(saved_ops, function(op) {
      list(within   = op$within   %||% "Conditions",
           type     = op$type     %||% "Divide",
           operand1 = op$operand1 %||% "All",
           operand2 = op$operand2 %||% "All",
           # A FILE WRITTEN BEFORE 2.11 CARRIES NO ref_scope, AND IT DEFAULTS
           # TO THE NEW BEHAVIOUR RATHER THAN THE OLD ONE. Restoring it to
           # "exclude" would faithfully reproduce what that file used to
           # produce - whole groups silently absent from the plot wherever the
           # reference condition was missing from them - which is not a figure
           # anyone published, and not one worth reconstructing. See
           # apply_math_ops() for what the two values mean.
           ref_scope = op$ref_scope %||% "pooled")
    }))

    # --- Apply the outlier test ---
    # STATE, AND BEFORE THE RUN BELOW, because this restore's own run has to
    # filter with it. A file written before 2.12 carries no outlier_test and
    # restores to no fence - the current default, which is the rule every
    # other restored key follows. A value that is not one of the known ones is
    # treated the same way rather than trusted.
    # is.list() first: `$` on anything else in a hand-edited file is an error,
    # and an error here would stop the whole restore rather than this part.
    #
    # A SAVED Within IS RESTORED ONLY UNDER A SAVED FENCE. With no fence it
    # governed nothing and was never chosen: every older file wrote
    # the old default, "raw", there. Restoring that would bring the old default
    # back to the panel, so a file with no fence takes the current one.
    ot            <- if (is.list(ps$outlier_test)) ps$outlier_test else NULL
    saved_fence   <- as.character(ot$fence  %||% "disabled")
    saved_within  <- as.character(ot$within %||% OUTLIER_WITHIN_DEFAULT)
    if (length(saved_fence) != 1L ||
        !saved_fence %in% c("disabled", "inner", "outer")) saved_fence <- "disabled"
    if (length(saved_within) != 1L ||
        !saved_within %in% c("raw", "post_math") ||
        identical(saved_fence, "disabled")) saved_within <- OUTLIER_WITHIN_DEFAULT
    outlier_fence(saved_fence)
    outlier_mode(saved_within)
    # AN ACTIVE FENCE OPENS THE PANEL. A filter must never run with its panel
    # shut and nothing on screen saying so, the invariant the upload reset
    # states. outlier_panel renders its selects from the state just assigned,
    # on the ui_resync bump above, so they show the restored values.
    fence_on <- !identical(saved_fence, "disabled")
    outlier_expanded(fence_on)
    session$sendCustomMessage("update_outlier_btn", list(expanded = fence_on))

    # The saved measurement is missing: every setting above is in place, and
    # nothing is run until the operator chooses (see Apply selected measurement)
    if (!is.null(meas_missing)) {
      showNotification(
        tags$div(
          tags$strong("No analysis was run."),
          tags$p(paste0(
            "This analysis was saved on “", meas_missing, "”, which ",
            "these results do not have. It may have been renamed. Choose the ",
            "measurement to analyze, then press Run Analysis."))
        ),
        type = "error", duration = NULL
      )
      restore_step("phase2_apply")
      return()
    }

    analysis_complete(TRUE)
    last_run_math(isolate(math_ops()))
    plot_trigger(plot_trigger() + 1)
    # The restore's run is a run like any other, so it takes the snapshot the
    # Run Analysis button does. isolate(), because this is an observe() and
    # the snapshot's reads must not become this observer's dependencies. Taken
    # after every assignment above, so it describes the state the run reads.
    last_run_inputs(tryCatch(isolate(run_inputs()), error = function(e) NULL))

    restore_step("phase2_apply")
  }

  # --- Phase 2: push plot styling and export settings ---
  #
  # FIRE AND FORGET, AND DELIBERATELY SO. These are static inputs that exist in
  # the DOM from page load, and nothing downstream is WRONG if one of them
  # lands a flush late — the plot simply re-renders when it arrives. Verifying
  # them bought nothing and cost a polling gate with a 6 s budget that webR
  # would have blown through anyway.
  observe({
    req(restore_step() == "phase2_apply")

    ps <- isolate(pending_settings())
    if (is.null(ps)) {
      restore_step("done")
      return()
    }
    tryCatch(push_plot_settings(ps), error = settings_damaged)
  })

  push_plot_settings <- function(ps) {
    # --- Apply plot styling ---
    p <- ps$plot
    if (!is.null(p)) {
      # Recorded in R the moment it is pushed, so the measurement-sync observer
      # knows a chosen title is in force without waiting for the browser to
      # echo one back. See that observer for why reading the input cannot work.
      # EVERY READ DEFAULTS THROUGH PLOT_DEFAULTS, WHICH IS WHAT MAKES AN OLD
      # SETTINGS FILE SAFE TO LOAD. A file written before a control existed
      # carries no key for it, and the %||% then supplies the current default
      # rather than leaving whatever the previous session happened to set.
      #
      # A saved title that is the restored measurement's shown name is the
      # default, not a choice, the rule the sync observer's reader applies:
      # left chosen, it would stop following a later rename.
      #
      # COMPARED WITH THE MEASUREMENT THE FILE NAMES, NOT THE ONE NOW SELECTED.
      # When the saved measurement is not in these results the two differ, and
      # its name was taken for a title someone typed: it then stood on the axis
      # and in Replicate Data over another measurement's values.
      saved_title <- p$y_axis_title %||% pd$y_axis_title
      now_meas  <- isolate(measurement_intent()) %||%
                     isolate(input$selected_measurement)
      file_meas <- as.character(ps$selected_measurement %||% now_meas %||% "")[1]
      present   <- tryCatch(isolate(effective_measurements()), error = function(e) NULL)
      refused   <- !is.null(present) && !(file_meas %in% present)
      renamed   <- if (is.list(ps$measurement_renames)) {
        unlist(lapply(ps$measurement_renames, function(m) {
          if (is.list(m) && identical(as.character(m$from %||% "")[1], file_meas))
            as.character(m$to %||% "")[1]
        }))
      }
      own_names <- c(file_meas, renamed, if (!refused) isolate(meas_label(file_meas)))
      chosen    <- nzchar(saved_title) && !(saved_title %in% own_names)
      ytitle_chosen(chosen)
      if (refused && !chosen && !is.null(now_meas)) {
        saved_title <- isolate(meas_label(now_meas))
      }
      updateTextInput(session,    "y_axis_title",      value = saved_title)
      updateTextInput(session,    "plot_units",         value = p$plot_units %||% pd$units)
      updateNumericInput(session, "plot_title_size",    value = p$plot_title_size %||% pd$title_size)
      updateNumericInput(session, "y_font_size",        value = p$y_font_size %||% pd$y_title_size)
      updateNumericInput(session, "y_axis_text_size",   value = p$y_axis_text_size %||% pd$y_axis_size)
      updateNumericInput(session, "x_font_size",        value = p$x_font_size %||% pd$x_size)
      updateNumericInput(session, "group_font_size",    value = p$group_font_size %||% pd$group_size)
      updateNumericInput(session, "n_font_size",        value = p$n_font_size %||% pd$n_size)
      updateSelectInput(session,  "n_count_case",       selected = p$n_count_case %||% pd$n_case)
      updateTextInput(session,    "n_count_descriptor", value = p$n_count_descriptor %||% pd$n_descriptor)
      # MOVE THE SHADOW WITH THE PUSH, OR THE RESTORE UNDOES ITSELF.
      #
      # restore_step alone does not protect this, and the comment below that
      # used to say the ordering was what saved it was wrong. The guard is
      # checked when the plot_type ECHO arrives, which is a later flush — by
      # which time this observer has already run "done" -> "idle" and the flag
      # reads idle. The reconciler then fires on a legitimately restored "Bar
      # with a violin overlay" and strips the violin back off.
      #
      # Assigning the shadow here makes the echo identical to what the
      # reconciler has already seen, so it returns without touching the layer.
      # State is restored in the same flush, for the same reason: nothing waits
      # on a browser round trip.
      seen_plot_type <<- p$plot_type %||% pd$plot_type
      plot_layers$violin <- isTRUE(p$include_violin %||% pd$include_violin)
      updateSelectInput(session,  "plot_type",          selected = p$plot_type %||% pd$plot_type)
      updateSelectInput(session,  "plot_order_mode",    selected = p$plot_order_mode %||% pd$order_mode)
      updateNumericInput(session, "facet_spacing",         value = p$facet_spacing %||% pd$facet_spacing)
      updateSelectInput(session,  "plot_color",         selected = p$plot_color %||% pd$color)
      updateSelectInput(session,  "neutral_tone",       selected = p$neutral_tone %||% pd$neutral_tone)
      updateNumericInput(session, "swarm_width",           value = p$swarm_width %||% pd$swarm_width)
      updateNumericInput(session, "violin_opacity",        value = p$violin_opacity %||% pd$violin_opacity)
      # COSMETIC. The restored layer state was assigned above, next to the
      # plot_type push; this only makes the tick agree with it.
      #
      # The ordering here is not load-bearing: restore_step reads "idle"
      # again by the time the plot_type echo arrives. What protects the restore
      # now is seen_plot_type, assigned above. Push order is free.
      updateCheckboxInput(session, "include_violin",      value = p$include_violin %||% pd$include_violin)
      updateCheckboxInput(session, "color_points_by_group", value = p$color_points_by_group %||% pd$color_points_by_group)
      updateCheckboxInput(session, "color_violin_by_group", value = p$color_violin_by_group %||% pd$color_violin_by_group)
      updateCheckboxInput(session, "color_mean_by_group",  value = p$color_mean_by_group %||% pd$color_mean_by_group)
      updateSelectInput(session,  "points_color",      selected = p$points_color %||% pd$points_color)
      updateSelectInput(session,  "violin_color",      selected = p$violin_color %||% pd$violin_color)
      updateSelectInput(session,  "mean_color",        selected = p$mean_color %||% pd$mean_color)
      updateCheckboxInput(session, "mean_marker",         value = p$mean_marker %||% pd$mean_marker)
      updateSelectInput(session,  "plot_gridlines",     selected = p$plot_gridlines %||% pd$gridlines)
      updateSelectInput(session,  "plot_border",        selected = p$plot_border %||% pd$border)
      # State first, then the list for the tool this file restores, which is
      # pushed below. input$plot_tool still names the tool on screen now.
      legend_pos_chosen(p$legend_pos %||% pd$legend_pos)
      push_legend_pos(identical(p$plot_tool %||% pd$plot_tool, "distribution"))
      updateSelectInput(session,  "group_names_as",     selected = p$group_names_as %||% pd$group_names_as)
      updateSelectInput(session,  "x_label_angle",      selected = p$x_label_angle %||% pd$x_label_angle)
      updateNumericInput(session, "bar_width",           value = p$bar_width %||% pd$bar_width)
      updateNumericInput(session, "dot_size",            value = p$dot_size %||% pd$dot_size)
      updateNumericInput(session, "dot_opacity",         value = p$dot_opacity %||% pd$dot_opacity)
      updateNumericInput(session, "errbar_cap_width",    value = p$errbar_cap_width %||% pd$errbar_cap)
      updateTextInput(session,    "y_min",               value = p$y_min %||% pd$y_min)
      updateTextInput(session,    "y_max",               value = p$y_max %||% pd$y_max)
      updateTextInput(session,    "y_cut_from",          value = p$y_cut_from %||% pd$y_cut_from)
      updateTextInput(session,    "y_cut_to",            value = p$y_cut_to %||% pd$y_cut_to)
      updateCheckboxInput(session, "plot_axis_lines",   value = p$plot_axis_lines %||% pd$axis_lines)
      updateCheckboxInput(session, "plot_y_title",      value = p$plot_y_title %||% pd$y_title)
      updateCheckboxInput(session, "plot_y_values",     value = p$plot_y_values %||% pd$y_values)
      updateCheckboxInput(session, "plot_y_percent",    value = p$plot_y_percent %||% pd$y_percent)
      updateCheckboxInput(session, "plot_y_units",      value = p$plot_y_units %||% pd$y_units)
      updateCheckboxInput(session, "plot_errorbars",    value = p$plot_errorbars %||% pd$errorbars)
      updateCheckboxInput(session, "plot_dots",         value = p$plot_dots %||% pd$dots)
      updateCheckboxInput(session, "plot_n_count",      value = p$plot_n_count %||% pd$n_count)
      updateCheckboxInput(session, "plot_legend",       value = p$plot_legend %||% pd$legend)

      # --- The tool, and the two tools' own controls -------------------------
      #
      # THE TOOL IS PUSHED FIRST. Every row set below it is inside a
      # conditionalPanel keyed on this value, and a conditionalPanel HIDES its
      # contents rather than removing them - so the controls exist and accept
      # their values whichever tool is showing, and the order is a readability
      # choice rather than a correctness one. It is stated because the plot_type
      # ordering next to it IS load-bearing, and the difference is worth naming.
      updateRadioButtons(session, "plot_tool",       selected = p$plot_tool %||% pd$plot_tool)

      updateSelectInput(session,  "dist_palette",    selected = p$dist_palette %||% pd$dist_palette)
      updateNumericInput(session, "dist_smoothing",    value = p$dist_smoothing %||% pd$dist_smoothing)
      updateNumericInput(session, "dist_overlap",      value = p$dist_overlap %||% pd$dist_overlap)
      updateNumericInput(session, "dist_trim_pct",     value = p$dist_trim_pct %||% pd$dist_trim_pct)
      updateCheckboxInput(session, "dist_baselines",  value = p$dist_baselines %||% pd$dist_baselines)

      updateCheckboxInput(session, "scatter_fit",       value = p$scatter_fit %||% pd$scatter_fit)
      updateSelectInput(session,  "scatter_layout",  selected = p$scatter_layout %||% pd$scatter_layout)
      updateNumericInput(session, "scatter_size",       value = p$scatter_size %||% pd$scatter_size)
      updateNumericInput(session, "scatter_alpha",      value = p$scatter_alpha %||% pd$scatter_alpha)
      updateCheckboxInput(session, "scatter_contours",  value = p$scatter_contours %||% pd$scatter_contours)
      updateCheckboxInput(session, "scatter_color_by_cond", value = p$scatter_color_by_cond %||% pd$scatter_color_by_cond)
      updateTextInput(session,    "scatter_x_min",      value = p$scatter_x_min %||% pd$scatter_x_min)
      updateTextInput(session,    "scatter_x_max",      value = p$scatter_x_max %||% pd$scatter_x_max)
      updateTextInput(session,    "scatter_x_title",    value = p$scatter_x_title %||% pd$scatter_x_title)
      updateTextInput(session,    "scatter_y_title",    value = p$scatter_y_title %||% pd$scatter_y_title)

      # THE AXIS PICKS GO INTO STATE R OWNS, NOT INTO THE BROWSER.
      #
      # scatter_x and scatter_y are rendered by a renderUI over the measurement
      # columns, so pushing them with updateSelectInput would push at controls
      # that renderUI is entitled to destroy and rebuild - and R's copy of an
      # input does not catch up until the browser echoes it back, so the
      # re-render could read the OLD value and overwrite the restore with it.
      # This is the same trap the source labels already solve the same way: an
      # override recorded at the moment of the push, which the renderUI reads
      # ahead of the input. See label_override.
      #
      # A saved column name that the current upload does not carry is simply
      # not honoured - the renderUI falls back to the first two distinct
      # measurements, because a picker naming a column that does not exist
      # matches nothing and matches it silently.
      scatter_axis_override(list(
        x = as.character(p$scatter_x %||% pd$scatter_x),
        y = as.character(p$scatter_y %||% pd$scatter_y)
      ))
    }

    # --- Apply export settings ---
    e <- ps$export
    if (!is.null(e)) {
      updateNumericInput(session, "export_width",  value = e$width %||% pd$export_width)
      updateNumericInput(session, "export_height", value = e$height %||% pd$export_height)
      updateSelectInput(session,  "export_dpi",    selected = e$dpi %||% pd$export_dpi)
      updateSelectInput(session,  "export_format", selected = e$format %||% pd$export_format)
    }

    # Math operations were assigned into math_ops() during propagation, and
    # math_ui renders from that. Nothing left to push, nothing to wait for.
    # A saved measurement these results lack was refused during propagation,
    # with its own message, so no "applied" line contradicts it.
    saved_sel <- as.character(ps$selected_measurement %||% "")[1]
    eff_now   <- tryCatch(isolate(effective_measurements()), error = function(e) NULL)
    sel_gone  <- !is.na(saved_sel) && nzchar(saved_sel) && !is.null(eff_now) &&
                 !(saved_sel %in% eff_now)
    pending_settings(NULL)
    restore_step("done")
    if (!sel_gone) showNotification("Settings applied", type = "message", duration = 3)
  }

  # THERE IS NO THIRD OBSERVER. What stood here was the math gate: a
  # 30-attempt invalidateLater(200) poll that waited for op_within_1 to exist,
  # pushed the operation values, waited another cycle, compared them, and
  # warned "Math operation inputs could not be fully restored" if they had not
  # arrived. It was the last of four such gates, and the last reason this
  # section needed expected_phase2, verify_attempts and math_inputs_pushed.
  #
  # It could not have worked anyway: it ended by re-running the analysis, and
  # math_ui depends on analyzed_data(), so the re-render read the dropdowns
  # back out of a DOM that had not yet applied the push and reset every operand
  # to the first choice. Measured — a saved second operand of "Treated 1" came
  # back "All", with no warning, because the gate's own check only compared
  # `within` and `type`.
  #
  # A settling gate followed it, polling input$plot_color to decide when the
  # plot had "settled". That was never a correctness question either.

  # Reset restore_step to idle after "done" so the overlay clears, the input
  # bridges above resume, and the flag is ready for the next restoration.
  observe({
    req(restore_step() == "done")
    restore_step("idle")
  })


}


shinyApp(ui, server)
