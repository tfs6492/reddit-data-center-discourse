# =============================================================================
# 06_build_gold_set.R
# Draw the human gold set (400 comments), SPLIT it between the coders, and write one coding sheet per coder.
#
# Input : data/clean/reddit_comments_clean.csv, data/pilot/pilot_sample.csv
# Output: data/gold/gold_master.csv                 (strata, weights, dev/test split, assigned coder; NOT for coders)
#         data/gold/coding_sheet_<coder>.csv        (one per coder: that coder's own comments, random row order)
#         data/gold/practice_sheet.csv              (30 pilot comments for the calibration round)
#
# Design
#  * Pool = annotation-eligible comments (canonical, not very short, not media-only,
#    not non-English) MINUS the 500 pilot comments. The pilot was read while revising
#    the codebook, so keeping it out protects the held-out evaluation from leakage.
#  * Strata = period x community_group x mentions_dc. Allocation is proportional to
#    sqrt(stratum size) (oversamples sparse early years and small community types),
#    with a floor of 8 per stratum where available.
#  * Each sampled comment carries weight = N_stratum / n_stratum, so accuracy and
#    label shares estimated on the gold set can be re-weighted to the full corpus.
#  * Split: 150 dev (prompt tuning) / 250 test (final evaluation), stratified.
#  * Coder assignment (default): each comment is coded by ONE coder, 400 / 3 = 134, 133 and 133
#    comments each. Comments are dealt out in turn after sorting by dev/test split and stratum,
#    so every coder gets the same mix of strata, periods and dev/test comments (to within a couple of
#    comments per stratum). `--overlap N` additionally gives N comments (spread evenly over the
#    same ordering) to ALL coders, which is the only way the gold set can measure how much the
#    coders agree with each other. Default 0.
#  * Coders see exactly what the model sees (thread title, month, subreddit, parent text
#    truncated to 800 chars, quote, comment) and NO model labels, strata or split.
#
# Run from the project root: Rscript scripts/06_build_gold_set.R [--overlap 30]
# =============================================================================
suppressPackageStartupMessages(library(tidyverse))

args <- commandArgs(trailingOnly = TRUE)
n_overlap <- { i <- match("--overlap", args); if (is.na(i) || i == length(args)) 0L else as.integer(args[i + 1]) }
coders      <- c("ts", "cm", "gk")   # initials: Thomas Szymanski, Chuyuan Ma, Genie Kwak
n_total     <- 400
n_dev       <- 150
min_per_cell <- 8
seed        <- 2026

reason_cols <- c("energy_prices", "grid_reliability", "water", "noise", "land_use", "jobs",
                 "taxes_revenue", "tax_incentives", "climate", "ai_link", "corporate_power", "economic_competitiveness", "other")

# ---- helpers ----------------------------------------------------------------
# Largest-remainder rounding of `x` to integers summing to `total`, capped at `cap`.
alloc_lr <- function(x, total, cap) {
  out <- pmin(floor(x), cap); left <- total - sum(out)
  while (left > 0) {
    room <- which(out < cap)
    if (!length(room)) break
    frac <- (x - out)[room]
    pick <- room[order(-frac)][seq_len(min(left, length(room)))]
    out[pick] <- out[pick] + 1; left <- total - sum(out)
  }
  out
}
# Allocate `total` over strata proportional to sqrt(N), floor min_per, cap N.
allocate <- function(N, total, min_per) {
  base <- pmin(N, min_per)
  repeat {
    left <- total - sum(base); room <- N - base
    if (left <= 0 || sum(room) == 0) break
    w <- sqrt(N) * (room > 0)
    add <- alloc_lr(left * w / sum(w), left, room)
    base <- base + add
  }
  base
}

# ---- pool -------------------------------------------------------------------
cols_chr <- cols(.default = col_character())
d <- read_csv("data/clean/reddit_comments_clean.csv", col_types = cols_chr, show_col_types = FALSE, progress = FALSE) |>
  mutate(across(c(is_very_short, is_media_only, likely_non_english, is_canonical_dup, mentions_dc), \(x) x == "TRUE"),
         year = as.integer(year))
pilot_ids <- read_csv("data/pilot/pilot_sample.csv", col_types = cols_chr, show_col_types = FALSE, progress = FALSE)$doc_id

pool <- d |>
  filter(is_canonical_dup, !is_very_short, !is_media_only, !likely_non_english, !doc_id %in% pilot_ids) |>
  mutate(period = case_when(year <= 2023 ~ "2020-23", year == 2024 ~ "2024", year == 2025 ~ "2025", .default = "2026"),
         stratum = str_c(period, " | ", community_group, " | dc=", mentions_dc))
message("Pool: ", nrow(pool), " comments (", length(pilot_ids), " pilot comments excluded)")

# ---- allocate and sample ----------------------------------------------------
cells <- pool |> count(stratum, name = "N") |> arrange(stratum)
cells$n <- allocate(cells$N, n_total, min_per_cell)
stopifnot(sum(cells$n) == n_total, all(cells$n <= cells$N))
# dev count per stratum: proportional, summing to n_dev
cells$n_dev <- alloc_lr(cells$n * n_dev / n_total, n_dev, cells$n)
stopifnot(sum(cells$n_dev) == n_dev)

set.seed(seed)
gold <- pool |>
  inner_join(cells, by = "stratum") |>
  slice_sample(prop = 1) |>                      # shuffle once (seeded), then take the first n per stratum
  group_by(stratum) |>
  filter(row_number() <= n) |>
  mutate(split = if_else(row_number() <= n_dev, "dev", "test")) |>
  ungroup() |>
  mutate(weight = N / n)
stopifnot(nrow(gold) == n_total, !anyDuplicated(gold$doc_id),
          sum(gold$split == "dev") == n_dev)

# ---- assign comments to coders ---------------------------------------------------
stopifnot(n_overlap >= 0, n_overlap < n_total)
set.seed(seed + 7)
gold <- gold |> mutate(.r = runif(n())) |> arrange(split, stratum, .r) |> select(-.r)
ov_pos <- if (n_overlap > 0) unique(round(seq(1, n_total, length.out = n_overlap))) else integer(0)
solo_pos <- setdiff(seq_len(n_total), ov_pos)
gold$assigned <- NA_character_
gold$assigned[ov_pos] <- str_c(coders, collapse = "|")          # coded by everyone
gold$assigned[solo_pos] <- coders[(seq_along(solo_pos) - 1) %% length(coders) + 1]   # dealt out in turn
stopifnot(!anyDuplicated(gold$doc_id), !any(is.na(gold$assigned)))

dir.create("data/gold", showWarnings = FALSE, recursive = TRUE)
gold |>
  select(doc_id, split, assigned, stratum, N, n, weight, year, month, community, community_type, community_group,
         thread_id, mentions_dc, mentions_ai, n_words, post_title, context_parent, quoted_text, own_text) |>
  write_excel_csv("data/gold/gold_master.csv", na = "")

# ---- blind coding sheets ----------------------------------------------------
view <- gold |>
  transmute(item_id = doc_id, subreddit = community, month = str_sub(month, 1, 7),
            thread_title = post_title, replying_to = str_sub(context_parent, 1, 800),
            quoted_text = replace_na(quoted_text, ""), comment = own_text)

label_cols <- tibble(relevant = "", stance = "", framing = "", awareness = "", mentions_ai = "",
                     confidence = "") |>
  bind_cols(as_tibble(setNames(rep(list(""), length(reason_cols)), str_c("reason_", reason_cols)))) |>
  mutate(seconds_spent = "", notes = "")

orders <- list()
is_assigned <- \(cdr) str_detect(gold$assigned, str_c("(^|\\|)", cdr, "($|\\|)"))
for (i in seq_along(coders)) {
  set.seed(seed + i)                      # a different shuffle for every coder
  mine <- view[is_assigned(coders[i]), ]
  sheet <- mine |> slice_sample(prop = 1) |> bind_cols(label_cols[rep(1, nrow(mine)), ])
  orders[[coders[i]]] <- sheet$item_id
  write_excel_csv(sheet, sprintf("data/gold/coding_sheet_%s.csv", coders[i]), na = "")  # BOM so Excel reads UTF-8
}

# ---- practice sheet: 30 PILOT comments (never in the gold pool), same order for everyone ----
# For the calibration round before the real coding. Coders may compare answers on these.
set.seed(seed + 99)
practice <- read_csv("data/pilot/pilot_sample.csv", col_types = cols_chr, show_col_types = FALSE, progress = FALSE) |>
  slice_sample(n = 30) |>
  transmute(item_id = doc_id, subreddit = community, month = str_sub(month, 1, 7),
            thread_title = post_title, replying_to = str_sub(context_parent, 1, 800),
            quoted_text = replace_na(quoted_text, ""), comment = own_text) |>
  bind_cols(label_cols[rep(1, 30), ])
stopifnot(!any(practice$item_id %in% gold$doc_id))
write_excel_csv(practice, "data/gold/practice_sheet.csv", na = "")

# ---- checks and summary -----------------------------------------------------
all_ids <- unlist(orders)
solo_ids <- gold$doc_id[gold$assigned %in% coders]
shared_ids <- gold$doc_id[!gold$assigned %in% coders]
stopifnot(setequal(all_ids, gold$doc_id),                                 # every comment is coded by someone
          !anyDuplicated(all_ids[all_ids %in% solo_ids]),                 # a solo comment is in exactly one sheet
          all(table(all_ids[all_ids %in% shared_ids]) == length(coders)), # a shared comment is in every sheet
          !any(is.na(gold$own_text) | gold$own_text == ""))

message("\nAllocation by stratum (N = pool, n = sampled, dev = in dev split):")
print(cells |> mutate(weight = round(N / n, 1)), n = Inf)
message("\nSample by period:"); print(count(gold, period))
message("Split: ", sum(gold$split == "dev"), " dev / ", sum(gold$split == "test"), " test")
message("Median words per comment: ", median(as.integer(gold$n_words)),
        "; share mentioning a data-center term: ", round(mean(gold$mentions_dc), 2))
message("\nCoder workload (", n_overlap, " comments are shared by all coders):")
load <- map_dfr(coders, \(cdr) {
  d <- gold[is_assigned(cdr), ]
  tibble(coder = cdr, comments = nrow(d), alone = sum(d$assigned == cdr), dev = sum(d$split == "dev"), test = sum(d$split == "test"),
         `2020-23` = sum(d$period == "2020-23"), `2024` = sum(d$period == "2024"), `2025` = sum(d$period == "2025"),
         `2026` = sum(d$period == "2026"), median_words = median(as.integer(d$n_words)))
})
print(load)
spread <- gold |> filter(assigned %in% coders) |> count(stratum, assigned) |> group_by(stratum) |> summarise(spread = max(n) - min(n), .groups = "drop")
message("Largest difference between coders within any stratum: ", max(spread$spread), " comment(s)")
message("Wrote data/gold/gold_master.csv, ", length(coders), " coding sheets and practice_sheet.csv.")
