# =============================================================================
# 04_build_pilot_sample.R
# Draw the 500-comment pilot sample used to test annotation cost and prompt
# caching (see scripts/05_pilot_batch.py).
#
# Input : data/clean/reddit_comments_clean.csv
# Output: data/pilot/pilot_sample.csv
#
# Design: stratify by period x community_group so that sparse early years and
# small community types are represented (a plain random sample would be ~90%
# 2025-26). Up to 31 comments per cell, then top up at random to exactly 500.
# This is a COST/PLUMBING pilot, not the human gold set (the gold set is drawn
# separately, see planning-docs/cleaning_and_annotation_plan.md, step C).
# Run from the project root: Rscript scripts/04_build_pilot_sample.R
# =============================================================================
suppressPackageStartupMessages(library(tidyverse))

set.seed(42)
n_target <- 500; per_cell <- 31

d <- read_csv("data/clean/reddit_comments_clean.csv", show_col_types = FALSE, progress = FALSE,
              col_types = cols(.default = col_character())) |>
  mutate(across(c(is_very_short, is_media_only, likely_non_english, is_canonical_dup),
                \(x) x == "TRUE"),
         year = as.integer(year))

pool <- d |>
  filter(is_canonical_dup, !is_very_short, !is_media_only, !likely_non_english) |>
  mutate(period = case_when(year <= 2023 ~ "2020-23", year == 2024 ~ "2024",
                            year == 2025 ~ "2025", .default = "2026"),
         stratum = str_c(period, " | ", community_group))

core <- pool |> group_by(stratum) |> slice_sample(n = per_cell) |> ungroup()
topup <- pool |> anti_join(core, by = "doc_id") |> slice_sample(n = max(0, n_target - nrow(core)))
pilot <- bind_rows(core, topup) |> slice_head(n = n_target) |> slice_sample(prop = 1)  # shuffle

stopifnot(nrow(pilot) == n_target, !anyDuplicated(pilot$doc_id),
          all(str_detect(pilot$doc_id, "^[A-Za-z0-9_-]{1,64}$")))  # valid batch custom_id

dir.create("data/pilot", showWarnings = FALSE, recursive = TRUE)
pilot |>
  select(doc_id, community, community_type, community_group, year, month, thread_id,
         post_title, context_parent, own_text, quoted_text, n_words, stratum) |>
  write_csv("data/pilot/pilot_sample.csv", na = "")

message("Wrote data/pilot/pilot_sample.csv: ", nrow(pilot), " comments")
print(count(pilot, stratum) |> arrange(stratum), n = Inf)
message("Words per comment: median ", median(as.integer(pilot$n_words)),
        ", max ", max(as.integer(pilot$n_words)))
