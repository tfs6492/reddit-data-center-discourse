# =============================================================================
# 03_cost_haiku_plan.R
# Comprehensive cost estimate for the whole annotation program on Claude Haiku 5.5,
# calibrated with the MEASURED usage of the 500-comment pilot (batch, 1h cache).
#
# Inputs : data/clean/reddit_comments_clean.csv, data/pilot/pilot_sample.csv,

# Output : markdown tables on stdout (pasted into planning-docs/cleaning_and_annotation_plan.md)
# Run from the project root: Rscript scripts/03_cost_haiku_plan.R
# =============================================================================
suppressPackageStartupMessages(library(tidyverse))

# ---- measured in the pilot (analyze output, 500 requests) -------------------
pilot_n        <- 500
sys_tok        <- 3063      # cached prefix = codebook prompt
pilot_var_tok  <- 91110 / pilot_n   # uncached remainder = comment + context tokens per request
pilot_out_tok  <- 46974 / pilot_n   # output tokens per request

# ---- prices: Claude Haiku 5.5, USD per 1M tokens ----------------------------
# Standard $0.10 in / $0.50 out; batch = 50% (docs: $0.05 / $0.25 for prompts <= 100K).
# Pricing page (checked 2026-11-24): cache hits $0.01/MTok = 0.10x input; 1-hour cache write
# $0.20/MTok = 2x input; multipliers stack with the batch discount.
in_std <- 0.10; out_std <- 0.50; batch <- 0.5
write_mult_1h <- 2.0; read_mult_haiku <- 0.10
pilot_cost_usd <- batch * (91110 * in_std + 3063 * in_std * write_mult_1h +
                           1528437 * in_std * read_mult_haiku + 46974 * out_std) / 1e6

# ---- scale pilot per-comment tokens to the full corpus ----------------------
read_cols <- cols(.default = col_character())
est <- \(df) mean((str_length(df$post_title) + pmin(str_length(df$context_parent), 800) +
                   coalesce(str_length(df$quoted_text), 0L) + str_length(df$own_text)) / 3.5 + 40, na.rm = TRUE)
corp <- read_csv("data/clean/reddit_comments_clean.csv", col_types = read_cols, show_col_types = FALSE, progress = FALSE) |>
  mutate(across(c(is_very_short, is_media_only, likely_non_english, is_canonical_dup), \(x) x == "TRUE")) |>
  filter(is_canonical_dup, !is_very_short, !is_media_only, !likely_non_english) |>
  mutate(own_text = replace_na(own_text, ""))
pil  <- read_csv("data/pilot/pilot_sample.csv", col_types = read_cols, show_col_types = FALSE, progress = FALSE)
N    <- nrow(corp)
scale <- est(corp) / est(pil)
var_tok <- pilot_var_tok * scale
cat(sprintf("Corpus eligible N = %s; pilot sample comments are %.0f%% as long as the corpus average\n",
            format(N, big.mark = ","), 100 / scale))
cat(sprintf("Per-request tokens used below: prefix %d (cached), comment+context %.0f (pilot %.0f x %.2f), output %.0f\n\n",
            sys_tok, var_tok, pilot_var_tok, scale, pilot_out_tok))

# ---- cost function -----------------------------------------------------------
# hit = share of requests whose prefix is read from cache; misses with caching ON pay the write.
# cache = FALSE removes cache_control entirely (prefix billed at normal input price).
cost <- function(rows, out_tok = pilot_out_tok, hit = 1, cache = TRUE, batch_mode = TRUE,
                 read_mult = read_mult_haiku, var = var_tok) {
  d <- if (batch_mode) batch else 1
  p_in <- in_std * d; p_out <- out_std * d
  prefix <- if (cache) sys_tok * p_in * (hit * read_mult + (1 - hit) * write_mult_1h) else sys_tok * p_in
  rows * (var * p_in + prefix + out_tok * p_out) / 1e6
}
f <- \(x) map_chr(x, \(v) sprintf("$%s", formatC(v, format = "f", digits = if (v < 10) 2 else 0, big.mark = ",")))
tab <- function(df) { cat("|", paste(names(df), collapse = " | "), "|\n|", paste(rep("---", ncol(df)), collapse = " | "), "|\n")
  for (r in seq_len(nrow(df))) cat("|", paste(df[r, ], collapse = " | "), "|\n"); cat("\n") }

retry <- 1.03   # ~3% of rows re-run (errors, refusals, malformed output)

cat("### A. Full corpus: cache and API-mode scenarios (no thinking beyond pilot's ~94 output tokens)\n\n")
sc <- tribble(
  ~Scenario,                                                        ~cost,
  "Expected: batch, 1h cache, ~100% prefix hit (as in pilot)",       cost(N, hit = 1) * retry,
  "Batch, 1h cache, 90% hit",                                        cost(N, hit = 0.9) * retry,
  "Batch, 1h cache, 50% hit (pessimistic)",                          cost(N, hit = 0.5) * retry,
  "Standard API, ideal caching (~100% hit, no batch discount)",      cost(N, hit = 1, batch_mode = FALSE) * retry,
  "Batch, caching OFF",                                              cost(N, cache = FALSE) * retry,
  "Standard API, caching OFF (worst case)",                          cost(N, cache = FALSE, batch_mode = FALSE) * retry)
tab(sc |> transmute(Scenario, `Full corpus` = f(cost), `Per 1,000 comments` = f(cost / N * 1000)))

cat("### B. Full corpus: effect of effort / thinking (batch, 1h cache, ~100% hit)\n\n")
th <- tibble(extra = c(0, 100, 300, 1000, 3000))
tab(th |> transmute(`Extra thinking tokens per comment` = extra,
                    `Output tokens per comment` = round(pilot_out_tok + extra),
                    `Full corpus` = f(cost(N, out_tok = pilot_out_tok + extra) * retry)))

cat("### C. Whole annotation program (expected scenario)\n\n")
dev_runs <- 150 * 5 * 2       # 150 dev comments x 5 prompt iterations x 2 effort settings
test_runs <- 250 * 3          # 250 held-out comments x 3 evaluations
med_out <- pilot_out_tok + 300 # assume medium effort ~ +300 output tokens for the tuning runs
prog <- tribble(
  ~Stage, ~rows, ~cost,
  "Pilot (done, 500 comments, measured)",                     500,       pilot_cost_usd,
  "Prompt tuning on gold dev set (150 x 5 iterations x 2 effort settings)", dev_runs,
      cost(dev_runs, out_tok = med_out),
  "Held-out evaluation (250 x 3 runs)",                        test_runs, cost(test_runs, out_tok = med_out),
  "Full corpus run, incl. ~3% retries",                        N,         cost(N, hit = 1) * retry,
  "Contingency: second full run after a codebook change",      N,         cost(N, hit = 1) * retry)
tab(bind_rows(prog |> transmute(Stage, Requests = format(rows, big.mark = ","), Cost = f(cost)),
              tibble(Stage = "**Total (expected)**", Requests = format(sum(prog$rows), big.mark = ","), Cost = f(sum(prog$cost)))))

budget_ceiling <- cost(N, out_tok = pilot_out_tok + 1000, cache = FALSE) * retry * 2 + sum(prog$cost[1:3])
cat(sprintf("Ceiling (two full runs, caching off AND +1,000 thinking tokens/comment): %s\n", f(budget_ceiling)))

cat("\n### D. Batching logistics for the full run\n\n")
bytes_per_req <- 4457583 / 500   # measured pilot requests.jsonl size
tot_mb <- bytes_per_req * N / 1e6
cat(sprintf("Request size ~%.1f KB each -> ~%.0f MB total (limit 256 MB and 100,000 requests per batch): minimum %d batches; plan %d (~%s each)\n",
            bytes_per_req / 1e3, tot_mb, ceiling(tot_mb / 256), 5, format(ceiling(N / 5), big.mark = ",")))
