# =============================================================================
# 02_cost_estimate.R
# SUPERSEDED: for current numbers use 03_cost_vendors.R (all vendors) and
# 03_cost_haiku_plan.R (Haiku program). This script predates the pilot: it assumes a
# 2,000-token prompt and a 0.05x cache-read price for every Claude model (Haiku 5.5 is 0.10x).
# Translate "USD per 1M tokens" price sheets into project-specific cost.
#
# Input : data/clean/reddit_comments_clean.csv   (from 01_clean_reddit.R)
# Output: data/clean/cost_estimate_scenarios.csv (model x mode grid)
#         prints a summary + sensitivity tables
#
# HOW IT WORKS
#   cost = (input_tokens * price_in + output_tokens * price_out) / 1e6
#   1. Measure the real workload: one request per annotation-eligible comment,
#      each = [codebook system prompt] + [title, parent, quote, comment].
#   2. Convert characters -> tokens with a heuristic (no tokenizer in R).
#   3. Apply any price pair, with optional batch discount and prompt caching.
#
# EDIT THE "ASSUMPTIONS" BLOCK, and the `prices` table to match whatever price
# sheet you are looking at. Run from the project root:
#   Rscript scripts/02_cost_estimate.R
# =============================================================================

suppressPackageStartupMessages(library(tidyverse))

# ---- ASSUMPTIONS (all editable) ---------------------------------------------
chars_per_token   <- 3.5    # English prose ~4; newer tokenizers + slang/URLs -> use
                            # 3.5 to be conservative. CALIBRATE: see note at bottom.
system_prompt_tok <- 2000   # codebook + instructions + few-shot examples (guess;
                            # replace with the real count once codebook.md exists)
wrapper_tok       <- 40     # per-request template text ("Thread title:", labels...)
parent_max_chars  <- 800    # context_parent is truncated to this in the prompt
output_visible_tok <- 90    # the JSON labels (7 fields) ~ 60-120 tokens
thinking_tok_grid <- c(0, 300, 1000)  # extra BILLED output tokens if thinking is on
batch_discount    <- 0.5    # Message Batches API: 50% off input and output
cache_read_mult   <- 0.05   # cache READ price as a fraction of the input price
                            # (derived from the Opus 5.5 / Sonnet 5.5 cache-read prices)
cache_write_mult  <- 1.25   # ASSUMPTION: cache write premium; verify on the price page
cache_hit_rate    <- 0.90   # share of requests whose system prompt is a cache hit
                            # (batch caching is best-effort, so < 1)
pilot_rows        <- 500    # pilot run size
gold_dev_rows     <- 150    # prompt-development gold set (re-run several times)
prompt_iterations <- 5      # how many times the dev set is re-run while tuning

# ---- PRICE TABLE: USD per 1M tokens (edit / add rows) ------------------------
# Source: Anthropic first-party API rates as cached 2026-11-03. Prices change:
# re-check the vendor price page, then edit here. Add any other vendor's models
# by appending rows; the rest of the script is vendor-agnostic.
prices <- tribble(
  ~model,            ~in_per_m, ~out_per_m,
  "claude-haiku-5-5",   0.10,     0.50,   # $0.50/$2.50 beyond 100K-token prompts (n/a here)
  "claude-sonnet-5-5",  2.00,    10.00,
  "claude-opus-5-5",    4.00,    20.00,
  "claude-fable-5-2",   8.00,    40.00
  # , "my-other-model",  1.00,     3.00
)

# ---- 1. MEASURE THE WORKLOAD -------------------------------------------------
f <- "data/clean/reddit_comments_clean.csv"
if (!file.exists(f)) stop("Run scripts/01_clean_reddit.R first: ", f, " not found")
d <- read_csv(f, show_col_types = FALSE, progress = FALSE,
              col_types = cols(.default = col_character())) |>
  mutate(across(c(is_very_short, is_media_only, likely_non_english, is_canonical_dup,
                  has_quote), \(x) x == "TRUE"))

eligible <- d |>
  filter(is_canonical_dup, !is_very_short, !is_media_only, !likely_non_english)

req <- eligible |>
  mutate(
    c_title  = str_length(post_title),
    c_parent = pmin(str_length(context_parent), parent_max_chars),
    c_quote  = coalesce(str_length(quoted_text), 0L),
    c_body   = str_length(own_text),
    var_tok  = (c_title + c_parent + c_quote + c_body) / chars_per_token + wrapper_tok
  )

n_req <- nrow(req)
var_in_tok_total <- sum(req$var_tok)
cat(sprintf("\nAnnotation-eligible comments: %s of %s kept (%s%%)\n",
            format(n_req, big.mark = ","), format(nrow(d), big.mark = ","),
            round(100 * n_req / nrow(d), 1)))
cat(sprintf("Variable input per request: mean %.0f tokens, median %.0f, p95 %.0f, max %.0f\n",
            mean(req$var_tok), median(req$var_tok), quantile(req$var_tok, .95), max(req$var_tok)))
cat(sprintf("System prompt (assumed): %s tokens, repeated in every request\n",
            format(system_prompt_tok, big.mark = ",")))
cat(sprintf("Total variable input: %.1fM tokens; total system-prompt input if uncached: %.1fM tokens\n",
            var_in_tok_total / 1e6, n_req * system_prompt_tok / 1e6))

# ---- 2. COST FUNCTION (works for ANY price pair) -----------------------------
# rows        : number of requests
# in_price/out_price : USD per 1M tokens, as shown on the price sheet
# thinking    : extra billed output tokens per request
# batch       : apply batch discount?   cache : cache the system prompt?
estimate_cost <- function(rows, in_price, out_price, thinking = 0,
                          batch = TRUE, cache = TRUE,
                          var_tok_per_row = mean(req$var_tok)) {
  disc <- if (batch) batch_discount else 1
  sys_cost_per_req <- if (cache) {
    # hits pay the cheap read rate; misses pay the write premium
    (cache_hit_rate * cache_read_mult + (1 - cache_hit_rate) * cache_write_mult) *
      system_prompt_tok * in_price
  } else system_prompt_tok * in_price
  in_cost  <- (var_tok_per_row * in_price) + sys_cost_per_req
  out_cost <- (output_visible_tok + thinking) * out_price
  rows * (in_cost + out_cost) / 1e6 * disc
}

# ---- 3. SCENARIO GRID: model x thinking x batch/cache ------------------------
grid <- crossing(prices, thinking = thinking_tok_grid,
                 mode = c("standard, no cache", "standard + cache",
                          "batch, no cache", "batch + cache")) |>
  mutate(batch = str_detect(mode, "^batch"), cache = str_detect(mode, "\\+ cache"),
         full_corpus_usd = pmap_dbl(list(in_per_m, out_per_m, thinking, batch, cache),
                                    \(i, o, t, b, c) estimate_cost(n_req, i, o, t, b, c)),
         usd_per_1k_comments = full_corpus_usd / n_req * 1000,
         pilot_usd = pmap_dbl(list(in_per_m, out_per_m, thinking, batch, cache),
                              \(i, o, t, b, c) estimate_cost(pilot_rows, i, o, t, b, c)),
         tuning_usd = pmap_dbl(list(in_per_m, out_per_m, thinking, batch, cache),
                               \(i, o, t, b, c)
                               estimate_cost(gold_dev_rows * prompt_iterations, i, o, t, b, c)))

dir.create("data/clean", showWarnings = FALSE, recursive = TRUE)
write_csv(grid, "data/clean/cost_estimate_scenarios.csv")

cat("\n=== FULL-CORPUS COST (USD), best mode = batch + cache ===\n")
grid |> filter(mode == "batch + cache") |>
  select(model, thinking_tokens = thinking, full_corpus_usd, usd_per_1k_comments) |>
  mutate(across(where(is.numeric), \(x) round(x, 2))) |> print(n = Inf)

cat("\n=== SAME, but standard (non-batch) with no caching = worst case ===\n")
grid |> filter(mode == "standard, no cache") |>
  select(model, thinking_tokens = thinking, full_corpus_usd) |>
  mutate(full_corpus_usd = round(full_corpus_usd, 2)) |> print(n = Inf)

cat("\n=== PROJECT BUDGET LINES, batch + cache, thinking = 0 ===\n")
grid |> filter(mode == "batch + cache", thinking == 0) |>
  transmute(model,
            pilot_500_usd = round(pilot_usd, 2),
            tuning_5x150_usd = round(tuning_usd, 2),
            full_corpus_usd = round(full_corpus_usd, 2),
            total_usd = round(pilot_usd + tuning_usd + full_corpus_usd, 2)) |> print()

# ---- 4. WHERE DOES THE MONEY GO? (for one model) -----------------------------
m <- prices |> filter(model == "claude-opus-5-5")
cat("\n=== Cost anatomy, claude-opus-5-5, standard, no cache, thinking = 0 ===\n")
cat(sprintf("  per-request input (comment+context): $%.5f\n", mean(req$var_tok) * m$in_per_m / 1e6))
cat(sprintf("  per-request input (system prompt)  : $%.5f\n", system_prompt_tok * m$in_per_m / 1e6))
cat(sprintf("  per-request output (labels)        : $%.5f\n", output_visible_tok * m$out_per_m / 1e6))
cat("  -> the repeated system prompt, and any thinking tokens, usually dominate;\n",
    "    that is why caching and effort level matter more than the headline $/1M.\n")

# ---- 5. BREAK-EVEN: price sheet -> "how many comments per dollar" ------------
cat("\n=== Quick converter: comments per $1 for any price pair (batch + cache, thinking 0) ===\n")
conv <- function(in_p, out_p) round(1 / (estimate_cost(1, in_p, out_p) ), 0)
cat(sprintf("  e.g. $1 in / $3 out per 1M  -> %s comments per dollar\n", format(conv(1, 3), big.mark = ",")))
cat("  call estimate_cost(rows, in_price, out_price, thinking, batch, cache) for your own numbers\n")

# CALIBRATION NOTE
# chars_per_token is a heuristic. For exact numbers, send ~200 sampled prompts
# to the provider's token-counting endpoint (Anthropic: messages.count_tokens,
# which is free) and set chars_per_token = total_chars / total_tokens. Then
# the real `usage` fields of the 500-row pilot replace this whole estimate.
