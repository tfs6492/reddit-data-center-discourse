# =============================================================================
# 03_time_estimate_gold.R
# Human-time estimate for the gold set, built from the ACTUAL text each coder will read
# (data/gold/gold_master.csv, produced by scripts/06_build_gold_set.R).
#
# time per comment = reading time (words shown / reading speed) + decision time
# Decision time depends on whether the comment is off-topic (quick: relevance=off_topic
# forces the other fields) or on-topic (relevance, stance, framing, awareness,
# up to 13 reason flags, mentions_ai, confidence). The off-topic share comes from the
# Haiku pilot (184 of 500 = 37%); it is a proxy, not a measurement of the gold set.
#
# All speeds and times below are ASSUMPTIONS in three scenarios; replace them with
# your own after the 30-comment practice round (the sheets have a `seconds_spent` column).
# Run from the project root: Rscript scripts/03_time_estimate_gold.R
# =============================================================================
suppressPackageStartupMessages(library(tidyverse))

g <- read_csv("data/gold/gold_master.csv", col_types = cols(.default = col_character()),
              show_col_types = FALSE, progress = FALSE)
words <- \(x) str_count(replace_na(x, ""), "\\S+")
read_words <- words(g$post_title) + words(str_sub(g$context_parent, 1, 800)) +
              words(g$quoted_text) + words(g$own_text)
cat(sprintf("Gold set: %d comments. Words a coder must read per comment: mean %.0f, median %.0f, p90 %.0f\n\n",
            nrow(g), mean(read_words), median(read_words), quantile(read_words, .9)))

off_share <- 0.37   # pilot (Haiku) share of off-topic comments

scen <- tribble(
  ~scenario, ~wpm, ~dec_on, ~dec_off, ~overhead, ~read_codebook_min, ~practice_discuss_min, ~dis3, ~dis2, ~dis_min, ~revise_min,
  "Fast",     250,   25,      8,       0.10,      30,                 60,                    0.15,  0.30,  2,        60,
  "Typical",  200,   45,     15,       0.15,      45,                 90,                    0.25,  0.45,  3,       120,
  "Slow",     150,   75,     25,       0.20,      60,                120,                    0.40,  0.60,  5,       180)

# Design: `total` comments in the gold set, `n_coders` coders. Each coder codes his or her own share
# (total - overlap) / n_coders, plus the `overlap` comments that everybody codes (0 = a pure split).
# Only the overlap comments can need a group discussion, because a comment coded by one person has
# no one to disagree with. qa_min = time to fix the values the merge script flags in a coder's sheet.
est <- function(total, n_coders, overlap, s, qa_min = 20) {
  items_each <- ceiling((total - overlap) / n_coders) + overlap
  rw <- mean(read_words)
  per_item_s <- rw / s$wpm * 60 + (1 - off_share) * s$dec_on + off_share * s$dec_off
  code_h_each <- items_each * per_item_s * (1 + s$overhead) / 3600
  practice_h_each <- (30 * per_item_s * (1 + s$overhead) / 3600) + s$practice_discuss_min / 60  # 30 practice comments + group talk
  setup_h_each <- s$read_codebook_min / 60
  # Overlap comments only: a 2-of-3 majority is final, and only comments with NO majority on a core
  # field (relevant, stance, framing, awareness) are discussed (dis3 = share of them); with 2 coders every
  # core-field disagreement is discussed (dis2). The meeting is attended by every coder.
  dshare <- if (n_coders == 2) s$dis2 else s$dis3
  adjud_h_each <- overlap * dshare * s$dis_min / 60
  revise_h_each <- s$revise_min / 60
  qa_h_each <- qa_min / 60
  admin_h_total <- 1.5   # merge sheets, run the merge script, write up (one person)
  each <- setup_h_each + practice_h_each + code_h_each + adjud_h_each + revise_h_each + qa_h_each
  tibble(items_each = items_each, per_comment_s = per_item_s, coding_h_each = code_h_each,
         other_h_each = each - code_h_each, h_each = each, total_h = each * n_coders + admin_h_total)
}

fmt_h <- \(x) sprintf("%.1f h", x)
cat("### A. Planned design: 400 comments split between 3 coders (about 133 each), no overlap\n\n")
rows <- map_dfr(seq_len(nrow(scen)), \(i) bind_cols(Scenario = scen$scenario[i], est(400, 3, 0, scen[i, ])))
cat("| Scenario | Comments per coder | Seconds per comment | Coding hours per coder | Other hours per coder | Total per coder | **Team total** |\n|---|---|---|---|---|---|---|\n")
for (i in seq_len(nrow(rows))) with(rows[i, ], cat(sprintf("| %s | %d | %.0f | %s | %s | %s | **%s** |\n", Scenario,
  items_each, per_comment_s, fmt_h(coding_h_each), fmt_h(other_h_each), fmt_h(h_each), fmt_h(total_h))))

cat("\n'Other hours' = reading the codebook, the 30 practice comments and the calibration discussion, fixing flagged values in the sheet (20 minutes), the post-gold codebook revision, and (only with an overlap) the discussion of comments the coders could not settle.\n\n")

cat("### B. Design options (typical scenario)\n\n")
typ <- scen |> filter(scenario == "Typical")
opts <- tribble(~label, ~total, ~coders, ~overlap,
  "Split, no overlap (planned)", 400, 3, 0,
  "Split + 30 comments coded by all three", 400, 3, 30,
  "Split + 60 comments coded by all three", 400, 3, 60,
  "Everyone codes all 400 (the earlier design)", 400, 3, 400,
  "Split, 300 comments", 300, 3, 0,
  "Split, 250 comments", 250, 3, 0)
cat("| Design | Comments per coder | Per coder | Team total | Agreement measurable on the gold set? |\n|---|---|---|---|---|\n")
for (i in seq_len(nrow(opts))) { o <- opts[i, ]; e <- est(o$total, o$coders, o$overlap, typ)
  cat(sprintf("| %s | %d | %s | %s | %s |\n", o$label, e$items_each, fmt_h(e$h_each), fmt_h(e$total_h),
              if (o$overlap == 0) "no (practice round only)" else sprintf("yes, on %d comments", o$overlap))) }

cat("\n### C. Suggested session plan (typical, planned design): per coder\n\n")
t <- est(400, 3, 0, typ)
cat(sprintf("About %.0f seconds per comment -> %d comments per coder in blocks of 45 (about %.0f minutes each) -> %d blocks, plus setup, practice and cleanup.\n",
            t$per_comment_s, t$items_each, 45 * t$per_comment_s * 1.15 / 60, ceiling(t$items_each / 45)))
