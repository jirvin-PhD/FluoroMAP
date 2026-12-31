library(tidyverse)

# --- Config ----------------------------------------------------------------
input_file  <- "CellProfiler ResultsSelectionMask.csv"
output_file <- "CellProfiler Results_Tidy.csv"

# --- Read -------------------------------------------------------------------
df <- read_csv(input_file, show_col_types = FALSE) %>%
  filter(!is.na(Metadata_ImageID))

# --- Identify column groups -------------------------------------------------
# Order-agnostic: works whether measurements come before or after metadata.
#
# THE FileName_/PathName_ EXCLUSION IS LOAD-BEARING. CellProfiler writes one
# bookkeeping column per loaded image:
#
#   FileName_Channel1   "Cell 1 Snap-39325 Channel1.tif"
#   PathName_Channel1   "C:\...\CellProfiler Images"
#   FileName_Mask       ...
#
# Those NAMES contain "Channel1" and "Channel2". Without this exclusion the
# channel detection below counts them as single-channel measurements, which
# forces CASE 3 - one row per channel per cell, with the real colocalization
# values copied across every row. On the 343-cell export in this folder that
# produced 686 rows: every n doubled, and SEM computed over duplicated values,
# so it read as roughly 1/sqrt(2) of the truth. No error, no warning.
#
# The numeric filter is the backstop rather than the main rule: a measurement is
# a number, and CellProfiler may add bookkeeping columns this prefix list has
# never heard of.
all_cols         <- colnames(df)
drop_cols        <- c("ImageNumber", "ObjectNumber")
measurement_cols <- all_cols[!grepl("^Metadata_", all_cols) &
                             !grepl("^(FileName|PathName|URL)_", all_cols) &
                             !all_cols %in% drop_cols]
measurement_cols <- measurement_cols[map_lgl(df[measurement_cols], is.numeric)]

# --- Channel detection ------------------------------------------------------
# CellProfiler default channel naming: Channel1, Channel2, etc.
# Each measurement column is classified by how many distinct channels it names.
channel_pattern <- "Channel\\d+"

channel_refs <- set_names(
  str_extract_all(measurement_cols, channel_pattern),
  measurement_cols
)

n_per_col       <- map_int(channel_refs, length)
multi_cols      <- measurement_cols[n_per_col >= 2]
single_cols     <- measurement_cols[n_per_col == 1]
single_channels <- unique(unlist(channel_refs[single_cols]))

# --- Helpers ----------------------------------------------------------------
strip_channel <- function(col_names, ch) {
  str_replace(col_names, paste0("_", ch), "")
}

# CellProfiler measurement columns follow Module_Metric_Channel_Object.
# The first segment (module) and last segment (object) are redundant once
# data is selected; the interior carries the actual metric name.
# The last segment is only stripped if it is NOT a channel identifier,
# so multi-channel columns like Manders_Channel1_Channel2 stay intact.
trim_measurement_name <- function(col_names) {
  trimmed  <- str_replace(col_names, "^[^_]+_", "")
  last_seg <- str_extract(trimmed, "[^_]+$")
  if_else(
    str_detect(last_seg, paste0("^", channel_pattern, "$")),
    trimmed,
    str_replace(trimmed, "_[^_]+$", "")
  )
}

# --- Tidy -------------------------------------------------------------------
#
# CASE 1 – No single-channel columns exist.
#   All measurement columns are multi-channel (e.g., colocalization) or
#   contain no channel reference at all.
#   Channel stays as Metadata_ImageType (typically NA for colocalization).
#
# CASE 2 – All single-channel columns reference the SAME channel.
#   Populate Channel with that identifier; strip it from column names.
#   Any multi-channel columns present are carried through unchanged.
#
# CASE 3 – Single-channel columns reference DIFFERENT channels.
#   Split so each cell x channel is its own row.
#   Channel identifier populates the Channel column and is stripped from
#   column names. Multi-channel columns (if present) are duplicated across
#   channel rows since they are not attributable to one channel.

if (length(single_cols) == 0) {
  # CASE 1
  #
  # Channel is set to 1 rather than read from Metadata_ImageType, for two
  # reasons measured against the real export in this folder:
  #
  #   - Metadata_ImageType is EMPTY there, so Channel came out NA for every
  #     row - the "Channel comes out blank" limitation this script used to
  #     carry. A blank Channel is not usable downstream.
  #   - An export that lacks the column entirely made select() stop with
  #     "Column `Metadata_ImageType` doesn't exist".
  #
  # A pure colocalization run has no single channel to attribute a row to; the
  # pair stays in the measurement name (Manders_Channel1_Channel2), so nothing
  # is lost by fixing Channel at 1. This matches what the FluoroMAP app
  # produces from the same file, so the two agree column for column.
  df_tidy <- df %>%
    select(
      Condition  = Metadata_Condition,
      Image      = Metadata_ImageID,
      CellNumber = Metadata_CellID,
      all_of(measurement_cols)
    ) %>%
    mutate(Channel = "1", .before = 1)

} else if (length(single_channels) == 1) {
  # CASE 2
  ch <- single_channels

  df_tidy <- df %>%
    select(
      Condition  = Metadata_Condition,
      Image      = Metadata_ImageID,
      CellNumber = Metadata_CellID,
      all_of(single_cols),
      any_of(multi_cols)
    ) %>%
    rename_with(~ strip_channel(.x, ch), all_of(single_cols)) %>%
    mutate(Channel = ch, .before = 1)

} else {
  # CASE 3
  single_channels <- str_sort(single_channels, numeric = TRUE)

  split_by_channel <- function(ch) {
    ch_cols    <- single_cols[map_chr(channel_refs[single_cols], 1) == ch]
    base_names <- strip_channel(ch_cols, ch)
    rename_map <- set_names(ch_cols, base_names)

    df %>%
      select(
        Condition  = Metadata_Condition,
        Image      = Metadata_ImageID,
        CellNumber = Metadata_CellID,
        all_of(ch_cols),
        any_of(multi_cols)
      ) %>%
      rename(!!!rename_map) %>%
      mutate(Channel = ch, .before = 1)
  }

  df_tidy <- map(single_channels, split_by_channel) %>%
    bind_rows() %>%
    arrange(Image, CellNumber, Channel)
}

# --- Post-process: clean values and measurement names -----------------------
meta_cols_out <- c("Channel", "Measurement", "Condition", "Image", "CellNumber")

df_tidy <- df_tidy %>%
  mutate(
    Channel     = if (is.character(Channel)) parse_number(Channel) else NA_real_,
    Measurement = 1L,
    CellNumber  = parse_number(CellNumber),
    .before     = Condition
  ) %>%
  rename_with(trim_measurement_name, .cols = !all_of(meta_cols_out))

# --- Write ------------------------------------------------------------------
write_csv(df_tidy, output_file)
