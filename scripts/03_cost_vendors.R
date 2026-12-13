# =============================================================================
# 03_cost_vendors.R
# ONE price table for every API vendor we have rate sheets for, ONE cost model, and the
# MEASURED cost of the runs we actually made. Regenerates every doc in
# planning-docs/api_pricing_docs/ in the same format.
#
#   Rscript scripts/03_cost_vendors.R          # from the project root
#
# Writes : planning-docs/api_pricing_docs/<vendor>_api_pricing.md  (one per vendor)
#          planning-docs/api_pricing_docs/API_pricing.md             (overview + comparison)
#
# To update a price: edit the `prices` table below and re-run. Do not hand-edit the docs.
#
# Revised 2026-12-12 to match the annotation procedure as run (planning doc §7 steps 3-4b):
# frozen codebook v2.2, Haiku at effort `medium`, MiMo with thinking on, Muse Ember 1.1 at
# reasoning `medium`. The earlier version modeled the v0 pilot prompt at effort `low`
# (3,063-token prefix, 94 output tokens), which understated a full Haiku run by 3.5x
# ($4.11 modeled vs $14.44 measured).
# =============================================================================
suppressPackageStartupMessages(library(tidyverse))

out_dir <- "planning-docs/api_pricing_docs"

# ---- 1. WORKLOADS (tokens per request; measured on the full-corpus runs) ------------------
# Every run sends one request per unique comment text: 82,693 requests for the 82,735 eligible
# comments (42 duplicate-text comments get their group's label). Measured with the per-request
# `usage` in data/runs/<run>/results.jsonl (kept replies only).
N <- 82693
# P = shared codebook prefix (cacheable); V = uncached tokens (comment, context, partial cache
# blocks); O = mean output incl. thinking/reasoning; hit = share of the prefix read from cache;
# retry = extra requests allowed for (1 = none: the measured runs needed almost no re-sends).
workloads <- tribble(
  ~wl,        ~P,    ~V,   ~O,    ~hit,   ~retry, ~basis,
  # Claude tokenizer, codebook v2.2, Haiku effort medium: data/runs/full_r1
  # (6,986 cache-read + 188 uncached per request, 521 output, 1 cache write in the whole run)
  "haiku",    6986,  188,  521,   1.0,    1.00,   "measured: Haiku full run (`full_r1`)",
  # Same Claude-measured workload as a stand-in for vendors we never ran: +3% retries, 90% hit
  "proxy",    6986,  188,  521,   0.9,    1.03,   "assumed: Haiku's measured tokens, 90% cache hit, 3% retries",
  # MiMo tokenizer (about 38% fewer prompt tokens than Claude's), v2.2 + output-key list,
  # thinking on: data/runs/mimo_full_r1 (4,456 prompt tokens, 97.5% cached, 436 output)
  "mimo",     4340,  116,  436,   1.0,    1.00,   "measured: MiMo full run (`mimo_full_r1`)",
  # Meta Muse Ember 1.1, reasoning medium: data/runs/ember_full_r1
  # (4,464 prompt tokens, 96.1% cached, 1,327 output incl. reasoning)
  "ember",    4340,  124,  1327,  0.989,  1.00,   "measured: Muse Ember full run (`ember_full_r1`)"
)

# Requests per stage when a model is added as a labeler, as was done for Muse Ember:
# two settings tried on the 150 gold dev comments, one scoring on the 250 held-out comments,
# then one full-corpus run.
stage_rows <- c(dev = 300, test = 250)

# ---- 2. PRICES (USD per 1M tokens) ------------------------------------------
# cwrite = NA means no cache-write premium is stated: a cache miss pays normal input.
# modeled = FALSE rows are listed in the rate table but not costed (don't apply, or expired).
# wl = which workload above the row is costed with.
prices <- tribble(
  ~vendor,   ~id,                 ~model,                           ~mode,                          ~input, ~cread,  ~cwrite, ~output, ~wl,     ~modeled, ~credit,
  # Anthropic (pricing page checked 2026-11-24; rate card unchanged on 2026-12-12)
  "claude",  "haiku_batch",       "Claude Haiku 5.5",               "Batch, 1-hour cache",           0.05,   0.005,   0.10,    0.25,  "haiku",  TRUE,     FALSE,
  "claude",  "haiku_std",         "Claude Haiku 5.5",               "Standard, 1-hour cache",        0.10,   0.01,    0.20,    0.50,  "haiku",  TRUE,     FALSE,
  "claude",  "haiku_long",        "Claude Haiku 5.5, prompts > 100K", "Standard",                   0.50,   0.05,    1.00,    2.50,  NA,       FALSE,    FALSE,
  "claude",  "sonnet_batch",      "Claude Sonnet 5.5",              "Batch, 1-hour cache",           1.00,   0.05,    2.00,    5.00,  "haiku",  TRUE,     FALSE,
  "claude",  "opus_batch",        "Claude Opus 5.5",                "Batch, 1-hour cache",           2.00,   0.10,    4.00,   10.00,  "haiku",  TRUE,     FALSE,
  # Meta Model API (adapter header from Meta's pricing page; matches Artificial Analysis 2026-12-12)
  "meta",    "ember_rt",          "Muse Ember 1.1",                 "Real-time, list price",        0.07,   0.002,   NA,      0.35,  "ember",  TRUE,     FALSE,
  # Xiaomi MiMo (checked against Xiaomi's pricing page 2026-12-02; cache writes free for a limited time)
  "mimo",    "mimo_flash_batch",  "mimo-v2.6-flash",                "Batch",                         0.07,   0.0014,  NA,      0.14,  "mimo",   TRUE,     FALSE,
  "mimo",    "mimo_flash_rt",     "mimo-v2.6-flash",                "Real-time",                     0.14,   0.0028,  NA,      0.28,  "mimo",   TRUE,     FALSE,
  "mimo",    "mimo_pro_batch",    "mimo-v2.6-pro",                  "Batch",                         0.2175, 0.0018,  NA,      0.435, "mimo",   TRUE,     FALSE,
  "mimo",    "mimo_pro_rt",       "mimo-v2.6-pro",                  "Real-time",                     0.435,  0.0036,  NA,      0.87,  "mimo",   TRUE,     FALSE,
  "mimo",    "mimo_ultra",        "mimo-v2.6-pro-ultraspeed",       "Real-time only (no batch)",     4.35,   0.036,   NA,      8.70,  NA,       FALSE,    FALSE,
  # Mistral Vibe / Mistral Studio (team rate sheet; student plan credits)
  "mistral", "mis_small",         "Mistral Small 4",                "Standard",                      0.15,   0.015,   NA,      0.60,  "proxy",  TRUE,     TRUE,
  "mistral", "mis_glm",           "Z.ai GLM 5.3 Flash, hosted by Mistral", "Standard",              0.15,   0.03,    NA,      0.50,  "proxy",  TRUE,     TRUE,
  "mistral", "mis_dsflash",       "DeepSeek V4.1 Flash, via Mistral", "Standard, peak-rate metering", 0.30,  0.007,   NA,      1.20,  "proxy",  TRUE,     TRUE,
  "mistral", "mis_large_low",     "Mistral Large 4 Preview",        "Standard, docs rate",           0.70,   0.07,    NA,      2.10,  "proxy",  TRUE,     TRUE,
  "mistral", "mis_large_high",    "Mistral Large 4 Preview",        "Standard, list rate",           1.36,   0.14,    NA,      4.18,  "proxy",  TRUE,     TRUE,
  # DeepSeek direct API (team rate sheet)
  "deepseek", "ds_flash_off",     "DeepSeek-V4.1-Flash",            "Off-peak",                      0.15,   0.003,   NA,      0.60,  "proxy",  TRUE,     FALSE,
  "deepseek", "ds_flash_peak",    "DeepSeek-V4.1-Flash",            "Peak",                          0.30,   0.006,   NA,      1.20,  "proxy",  TRUE,     FALSE,
  "deepseek", "ds_pro_off",       "DeepSeek-V4-Pro",                "Off-peak",                      0.66,   0.022,   NA,      1.98,  "proxy",  TRUE,     FALSE,
  "deepseek", "ds_pro_peak",      "DeepSeek-V4-Pro",                "Peak",                          1.32,   0.044,   NA,      3.96,  "proxy",  TRUE,     FALSE,
  # MiniMax (team rate sheet)
  "minimax", "mm_flash",          "MiniMax-M3.1-Flash",             "Standard",                      0.15,   0.015,   NA,      0.60,  "proxy",  TRUE,     FALSE,
  "minimax", "mm_flash_prio",     "MiniMax-M3.1-Flash",             "Priority (1.5x)",               0.225,  0.0225,  NA,      0.90,  NA,       FALSE,    FALSE,
  "minimax", "mm_m3",             "MiniMax-M3",                     "Standard, input <= 512K",       0.30,   0.06,    NA,      1.20,  "proxy",  TRUE,     FALSE,
  "minimax", "mm_m3_prio",        "MiniMax-M3",                     "Priority (1.5x), input <= 512K", 0.45,  0.09,    NA,      1.80,  NA,       FALSE,    FALSE,
  "minimax", "mm_m3_long",        "MiniMax-M3",                     "Standard, input > 512K",        0.60,   0.12,    NA,      2.40,  NA,       FALSE,    FALSE,
  # Google Gemini (team rate sheet; ruled out). Rows whose price window has ended are not costed.
  "gemini",  "g4_neon",           "Gemini 4 Neon",                  "Standard",                      3.00,   0.15,    NA,     15.00,  "proxy",  TRUE,     FALSE,
  "gemini",  "g4_carbon",         "Gemini 4 Carbon",                "Standard, until 2026-11-30 (expired)", 2.00, 0.10, NA,     10.00,  NA,       FALSE,    FALSE,
  "gemini",  "g4_carbon_dec",     "Gemini 4 Carbon",                "Standard, from 2026-12-01",     4.00,   0.20,    NA,     20.00,  "proxy",  TRUE,     FALSE,
  "gemini",  "g4_argon",          "Gemini 4 Argon",                 "Standard, until 2026-11-30 (expired)", 2.00, 0.10, NA,     10.00,  NA,       FALSE,    FALSE,
  "gemini",  "g4_argon_dec",      "Gemini 4 Argon",                 "Standard, from 2026-12-01",     4.00,   0.20,    NA,     20.00,  "proxy",  TRUE,     FALSE,
  "gemini",  "g4_hydrogen",       "Gemini 4 Hydrogen",              "Standard",                      1.50,   0.075,   NA,      7.50,  "proxy",  TRUE,     FALSE,
  "gemini",  "g31_pro",           "Gemini 3.1 Pro Preview",         "Standard, prompts <= 200K",     2.00,   0.20,    NA,     12.00,  "proxy",  TRUE,     FALSE,
  "gemini",  "g31_pro_long",      "Gemini 3.1 Pro Preview",         "Standard, prompts > 200K",      4.00,   NA,      NA,     18.00,  NA,       FALSE,    FALSE,
  "gemini",  "g38_flash",         "Gemini 3.8 Flash",               "Standard, until 2026-12-31",    0.75,   0.075,   NA,      3.75,  "proxy",  TRUE,     FALSE,
  "gemini",  "g38_flash_jan",     "Gemini 3.8 Flash",               "Standard, from 2027-01-01",     1.50,   0.15,    NA,      7.50,  "proxy",  TRUE,     FALSE
)
stopifnot(!anyDuplicated(prices$id), all(is.na(prices$wl) | prices$wl %in% workloads$wl),
          all(!prices$modeled | !is.na(prices$wl)))
measured_ids <- c("haiku_batch", "haiku_std", "mimo_flash_batch", "mimo_flash_rt", "ember_rt")  # rows costed with their own measured tokens
mistral_credit <- 15  # USD per month, Mistral Vibe student plan (Mistral Studio + API)

# ---- 3. MEASURED SPEND (what the runs cost; kept replies, priced at the rates above) -----------
# Summed from usage in results.jsonl of every run directory. Failed first attempts are not in
# results.jsonl: for MiMo they added about $0.3 (planning doc §7 step 4).
measured <- tribble(
  ~vendor,  ~stage,                                                      ~requests, ~cost,
  "claude", "500-comment pilot, twice (codebook v0, effort low)",          1000,     0.048,
  "claude", "Gold dev runs: v2.0 low, v2.0 / v2.1 / v2.2 medium",          600,     0.090,
  "claude", "Gold held-out test (v2.2, medium)",                           250,     0.043,
  "claude", "Full corpus (v2.2, medium), 9 batches + 1 retry",           82693,    14.439,
  "mimo",   "Three 500-comment pilots, two 60-comment checks (smoke test not logged)", 1618,    0.170,
  "mimo",   "Gold dev runs: thinking on, thinking off, batch test",         450,     0.051,
  "mimo",   "Gold held-out test (thinking on, real-time)",                  250,     0.039,
  "mimo",   "Full corpus (batch, thinking on), 18 batches + 2 retries",   82642,     6.181,
  "meta",   "Gold dev runs: reasoning low, reasoning medium",               300,     0.187,
  "meta",   "Gold held-out test (reasoning medium)",                        250,     0.116,
  "meta",   "Full corpus (real-time, reasoning medium)",                  82688,    40.121
)

# ---- 4. COST MODEL -----------------------------------------------------------
# per request = V*input + P*(hit*cread + (1-hit)*miss) + O*output ; miss = cwrite or input
req_cost <- function(p, w, out = w$O, hit = w$hit, cache = TRUE) {
  miss <- coalesce(p$cwrite, p$input)
  prefix <- if (cache) w$P * (hit * p$cread + (1 - hit) * miss) else w$P * p$input
  (w$V * p$input + prefix + out * p$output) / 1e6
}
row_costs <- function(p) {
  w <- workloads[workloads$wl == p$wl, ]
  full_n <- N * w$retry
  tibble(
    per_req = req_cost(p, w),
    dev = stage_rows[["dev"]] * req_cost(p, w), test = stage_rows[["test"]] * req_cost(p, w),
    full = full_n * req_cost(p, w),
    add_total = (stage_rows[["dev"]] + stage_rows[["test"]]) * req_cost(p, w) + full_n * req_cost(p, w),
    full_nocache = full_n * req_cost(p, w, cache = FALSE),
    full_hit50 = full_n * req_cost(p, w, hit = 0.5),
    full_out1000 = full_n * req_cost(p, w, out = w$O + 1000))
}
est <- prices |> filter(modeled) |>
  mutate(costs = map(seq_len(n()), \(i) row_costs(pick(everything())[i, ]))) |> unnest(costs)

# ---- 5. FORMATTING -----------------------------------------------------------
usd <- \(x) map_chr(x, \(v) if (is.na(v)) "n/a" else if (v < 0.1) sprintf("$%.3f", v) else if (v < 10) sprintf("$%.2f", v)
                     else sprintf("$%s", formatC(v, format = "f", digits = 0, big.mark = ",")))
rate <- \(x) map_chr(x, \(v) {            # at least 2 decimals, up to 4 significant ones
  if (is.na(v)) return("not stated")
  s <- sub("0+$", "", sprintf("%.4f", v)); dec <- nchar(sub("^[^.]*\\.?", "", s))
  sprintf("$%.*f", max(2, dec), v)
})
cents <- \(x) sprintf("$%.2f", x)
md_table <- function(df) {
  df <- mutate(df, across(everything(), as.character))
  c(paste0("| ", paste(names(df), collapse = " | "), " |"),
    paste0("|", paste(rep("---", ncol(df)), collapse = "|"), "|"),
    apply(df, 1, \(r) paste0("| ", paste(r, collapse = " | "), " |")))
}
label <- \(d) paste0(d$model, " (", d$mode, ")")
fmt_n <- \(x) format(x, big.mark = ",", trim = TRUE)
wl_line <- function(w) sprintf("%s-token cached codebook prefix, about %s uncached tokens of comment and context, %s output tokens (including thinking), %s of the prefix read from cache, %s",
  fmt_n(w$P), fmt_n(w$V), fmt_n(w$O), paste0(round(100 * w$hit), "%"),
  if (w$retry > 1) sprintf("%d%% retries", round(100 * (w$retry - 1))) else "no retry allowance")

# ---- 6. VENDOR METADATA (status, source, billing notes) --------------------------------------
meta <- list(
  claude = list(title = "Anthropic Claude", file = "claude_api_pricing.md",
    status = "**Used: Claude Haiku 5.5 is a labeler of record** (full corpus done 2026-12-09)",
    source = "Anthropic's pricing page and Message Batches documentation, checked 2026-11-24; the current rate card (2026-12-12) gives the same prices. Haiku 5.5 is the main labeler; Sonnet 5.5 and Opus 5.5 were never run and are listed for reference only.",
    notes = c("**As run:** `claude-haiku-5-5`, effort `medium` (chosen over `low` on the gold dev set), adaptive thinking (the default), output constrained to the JSON schema, Message Batches API, codebook cached with the 1-hour lifetime, `max_tokens` 2,048. Haiku 5.5 rejects non-default sampling settings such as temperature.",
              "**Batch discount:** 50% off input and output; it stacks with prompt caching.",
              "**Caching:** 1-hour cache writes cost 2x input; cache reads cost 0.1x input for Haiku 5.5 (0.05x for Sonnet 5.5 and Opus 5.5). In the full run only the first request wrote the cache; every other request read the 6,986-token codebook from it (97.4% of all prompt tokens).",
              "**Thinking** is billed as output. At effort `medium` it is most of the bill: 521 output tokens per comment, of which most are thinking, against 94 at effort `low` on the v0 pilot prompt.",
              "**Long prompts:** Haiku 5.5 charges more above 100,000 prompt tokens. Ours are about 7,200, so this never applies.",
              "**Batch limits:** 100,000 requests or 256 MB per batch; v2.2 requests are about 21 KB each, so the full run went out as 9 batches of at most 200 MB. Results are kept 29 days; batches are not eligible for zero data retention.")),
  meta = list(title = "Meta Muse Ember 1.1", file = "meta_muse_ember_api_pricing.md",
    status = "**Used: labeler of record** (full corpus done 2026-12-11, in Meta's free window)",
    source = "Meta Model API pricing and rate-limits page, as recorded in the header of [`scripts/15_run_muse_ember.py`](../../scripts/15_run_muse_ember.py); the same list prices appear on the Artificial Analysis comparison pages saved on 2026-12-12 (`planning-docs/model-comparison/`). Re-check https://dev.meta.ai/docs/pricing-rate-limits before paying for a run.",
    notes = c("**Free until 11:59 pm PT on 2026-12-15** on the Meta Model API, at 150 requests a minute and 3M tokens a minute per team. **All our Ember runs fell inside this window, so they cost nothing.** The list prices here are what the same runs would cost after it ends.",
              "**As run:** `muse-ember-1.1`, `reasoning_effort` `medium` (chosen over `low` on the gold dev set), real-time requests paced under the rate limit, the codebook v2.2 with the output-key list appended (as for MiMo), `max_completion_tokens` raised to 8,192 for 54 requests that ran out of tokens.",
              "**No batch API** is described in Meta's docs, so there is no batch discount; every request is real-time.",
              "**Reasoning is always on** (`reasoning_effort: none` returns HTTP 400) and defaults to `max`. Reasoning tokens are billed as output and are most of the cost: 1,327 output tokens per comment on average, about three times Haiku's.",
              "**Caching** works without a write fee: 96.1% of prompt tokens were read from cache in the full run (in the 150-comment dev runs only 14 to 16%, before the cache warmed).",
              "**Content filter:** 5 of 82,735 comments were refused and left unlabelled.")),
  mimo = list(title = "Xiaomi MiMo", file = "xiaomi_mimo_api_pricing.md",
    status = "**Used: mimo-v2.6-flash is a labeler of record** (full corpus done 2026-12-09)",
    source = "Team rate sheet `xiaomi_mimo_api_pricing.md` (overseas pay-as-you-go rates, updated 2026-11-17), **checked against Xiaomi's pay-as-you-go pricing page and Batch API guide on 2026-12-02**; the flash rates also match the Artificial Analysis page saved on 2026-12-12. The documentation and the runbook are in the planning doc, section 11.8.",
    notes = c("**As run:** `mimo-v2.6-flash`, thinking on (chosen over thinking off on the gold dev set), codebook v2.2 with the output-key list appended, full corpus through the Batch API (18 batches), `max_completion_tokens` 2,048, raised to 4,096 for the two retry batches. Gold dev and test runs were real-time.",
              "**Batch API:** 50% off real-time rates for mimo-v2.6-pro and mimo-v2.6-flash (not ultraspeed). OpenAI-style file upload; files up to 128 MB; jobs run in an off-peak window (in practice from about 17:00 UTC); results kept 30 days; failed requests are not charged; real-name verification required.",
              "**Thinking** is billed inside the output tokens (the usage field reports no separate reasoning count): 436 output tokens per comment on average in the full run. Thinking can only be on or off; `reasoning_effort: low` is accepted and ignored.",
              "**Caching:** cache hits cost about 2% of a miss, and **cache writes are free for a limited time**. MiMo's tokenizer counts our prompt as about 4,460 tokens against Claude's 7,170; caching works in 64-token blocks after a short delay, and the full batch run read 97.5% of prompt tokens from cache.",
              "**Failures cost a little extra:** the first batch pass left 1,892 requests without a label (mostly thinking hitting the token cap); two retry batches brought this to 53 (51 content-filter refusals). The failed first attempts added about $0.3 to the $6.18 below.",
              "**Ultraspeed** is a 10x-priced serving variant of Pro without batch support. Listed but not costed.",
              "Not relevant here: ASR, TTS and web search/parsing add-ons; MiMo Token Plan packages (pay-as-you-go balances do not share their quota).")),
  mistral = list(title = "Mistral Vibe / Mistral Studio", file = "mistral_vibe_api_pricing.md",
    status = "Costed, not used",
    source = "Team rate sheet `filtered_mistral_vibe_model_rates.md` (November 2026), not independently verified.",
    notes = c("**Student plan:** the subscription includes **$15/month in API credits** for use via Mistral Studio and the API. Not confirmed: whether credits cover every model listed here (including the hosted DeepSeek and GLM models), whether unused credit rolls over, and what happens when it runs out.",
              "**Mistral Large 4** is a preview model with a price range: the docs list $0.70 / $2.10 while list pricing has shown up to $1.36 / $4.18. Both ends are costed.",
              "**DeepSeek V4.1 Flash via Mistral** reportedly bills at peak rates (no off-peak discount). The same model costs half as much off-peak on DeepSeek's own API (see the DeepSeek doc). The cached-input price on this sheet ($0.007) also differs slightly from DeepSeek's own peak price ($0.006).",
              "**No batch discount** and no cache-write premium are stated.")),
  deepseek = list(title = "DeepSeek", file = "deepseek_api_pricing.md",
    status = "Costed, not used",
    source = "Team rate sheet `deepseek_api_pricing.md` (November 2026), not independently verified. Model IDs: `deepseek-flash` (DeepSeek-V4.1-Flash-1017) and `deepseek-v4-pro` (DeepSeek-V4-Pro-0813); 1M context, 384K max output.",
    notes = c("**Peak vs. off-peak:** peak rates are 2x off-peak. Peak windows are 01:00-04:00 and 06:00-10:00 UTC, Monday to Friday (excluding Chinese public holidays); all other times bill off-peak. A real-time run would have to be paced to stay off-peak.",
              "**Thinking tokens** are billed at the output rate.",
              "**Legacy aliases** (`deepseek-v4-flash`, `deepseek-v4-flash-vision-exp`) route to V4.1-Flash and bill at Flash rates.",
              "**No batch discount** and no cache-write premium are stated.",
              "Not relevant here: search/fetch, OCR, TTS and ASR endpoints are billed separately.")),
  minimax = list(title = "MiniMax", file = "minimax_api_pricing.md",
    status = "Costed, not used",
    source = "Team rate sheet `minimax_api_pricing.md` (November 2026), not independently verified.",
    notes = c("**Standard tier:** MiniMax-M3's standard rate is a 50% discount off its $0.60 / $2.40 list rate.",
              "**Priority tier** (`service_tier = priority`) costs 1.5x for faster, more reliable responses. Not needed for an offline annotation run, so it is listed but not costed.",
              "**Thinking tokens** are billed at the output rate.",
              "**Older models** (M2, M2.5, M2.7) are closed to new users.",
              "**No batch discount** and no cache-write premium are stated.",
              "Not relevant here: video, speech and voice-cloning endpoints.")),
  gemini = list(title = "Google Gemini", file = "gemini_api_pricing.md",
    status = "Ruled out (too expensive)",
    source = "Team rate sheet `filtered_gemini_api_rates.md` (November 2026), not independently verified. **The team ruled Gemini out as too expensive**; this doc is kept for the record.",
    notes = c("**Output includes thinking tokens.**",
              "**Price changes:** Gemini 4 Carbon and Argon doubled to $4.00 / $20.00 on 2026-12-01 (the old rows are listed as expired and not costed); Gemini 3.8 Flash doubles to $1.50 / $7.50 on 2027-01-01. The sheet gives no cached-input price after a change; the same cached/input ratio is assumed.",
              "**Gemini 3.1 Pro Preview** charges $4.00 / $18.00 for prompts over 200K tokens; ours are far below that.",
              "**No batch discount** is stated in the sheet, and cache storage fees are not stated."))
)
stopifnot(setequal(names(meta), unique(prices$vendor)))

caveats_for <- function(v) {
  used <- v %in% c("claude", "meta", "mimo")
  c(if (used) "**The token counts are measured** on our own full-corpus run with the frozen settings. A different effort or thinking setting changes the output length, which is most of the cost: Haiku wrote 206 output tokens per comment at effort `low` and 476 at `medium` on the same 150 dev comments."
    else "**The token counts are Haiku's**, measured on our full run (Claude tokenizer, effort `medium`). We never ran this vendor. MiMo's tokenizer counted our prompt about 38% shorter than Claude's, and the three reasoning models we ran wrote 436 to 1,327 output tokens per comment, so treat these figures as rough (the +1,000 output column is the realistic upper case). Re-pilot on the 150 gold dev comments before relying on them.",
    if (!used) "**Cache behavior is assumed** (90% of the prefix read from cache). The three models we ran all cached 96 to 98% of prompt tokens in their full runs; the no-cache column is the bound if caching doesn't engage." ,
    if (used) "**Quality is measured** against the 250 held-out human labels (planning doc §7 step 4b): Haiku, MiMo and Muse Ember are statistically level (stance accuracy 0.78 to 0.79)."
    else "**Quality is unknown.** This model has not been tested on our codebook. Any use needs the gold dev and test runs, scored with `08_score_model.R` (costed in table C).",
    "**Prices change.** Re-check the vendor's page before paying for a run.")
}

# ---- 7. WRITE ONE DOC PER VENDOR ----------------------------------------------
vendor_doc <- function(v) {
  m <- meta[[v]]; pr <- prices |> filter(vendor == v); e <- est |> filter(vendor == v)
  rates <- pr |> transmute(Model = model, Mode = mode, Input = rate(input), `Cached input (read)` = rate(cread),
                           `Cache write` = if_else(is.na(cwrite), if_else(vendor == "mimo", "free (limited time)", "none stated"), rate(cwrite)),
                           `Output (incl. thinking)` = rate(output),
                           Costed = if_else(modeled, "yes", if_else(grepl("expired", mode), "no: expired", "no: doesn't apply")))
  wls <- workloads |> filter(wl %in% e$wl)
  single <- e |> transmute(`Model (mode)` = label(e), `Expected` = usd(full), `Cache 50% hit` = usd(full_hit50),
                           `No cache` = usd(full_nocache), `+1,000 output tokens` = usd(full_out1000),
                           `Per 1,000 comments` = usd(per_req * 1000))
  add <- e |> transmute(`Model (mode)` = label(e), `Dev runs (2 x 150)` = usd(dev), `Held-out test (250)` = usd(test),
                        `Full run` = usd(full), `Total` = usd(add_total))
  lines <- c(
    sprintf("# %s: API pricing and cost estimates", m$title), "",
    "Part of the standardized API pricing set (see [API_pricing.md](API_pricing.md)). **Generated by [`scripts/03_cost_vendors.R`](../../scripts/03_cost_vendors.R); edit the tables there and re-run instead of editing this file.**", "",
    sprintf("**Status:** %s.", m$status), "",
    sprintf("**Source:** %s", m$source), "",
    "## Rates (USD per 1M tokens)", "", md_table(rates), "",
    "## Billing notes that matter for this project", "", paste0("- ", m$notes), "")
  ms <- measured |> filter(vendor == v)
  if (nrow(ms) > 0) {
    tot <- sum(ms$cost)
    lines <- c(lines, "## What our runs cost (measured)", "",
      if (v == "meta") "Token usage from each run's `results.jsonl`, priced at list rates. **Nothing was billed**: every Ember run fell inside Meta's free window." else
      "Token usage from each run's `results.jsonl` (kept replies only), priced at the rates above.", "",
      md_table(bind_rows(ms |> transmute(Stage = stage, Requests = fmt_n(requests), Cost = cents(cost)),
                         tibble(Stage = "**Total**", Requests = fmt_n(sum(ms$requests)), Cost = paste0("**", cents(tot), "**")))), "")
    if (v == "claude") lines <- c(lines, "The full-run figure matches the cost reported by `05_pilot_batch.py analyze` ($14.44). Batch was used throughout; the same full run at standard rates would have cost twice as much.", "")
  }
  lines <- c(lines,
    "## Cost estimates for this project", "",
    sprintf("%s requests per full run (82,735 eligible comments, 42 duplicate texts labelled once). Per request: %s.",
            fmt_n(N), paste(sprintf("%s (%s)", map_chr(seq_len(nrow(wls)), \(i) wl_line(wls[i, ])), wls$basis), collapse = "; ")), "",
    "### A. One run over the full cleaned dataset", "", md_table(single), "",
    "### B. Adding this model as a labeler", "",
    "The steps used for Muse Ember: two settings tried on the 150 gold dev comments, one scoring on the 250 held-out comments, one full run. Gold comments are priced like corpus comments.", "",
    md_table(add), "")
  if (v == "mistral") {
    cr <- e |> transmute(`Model (mode)` = label(e), `Total` = cents(add_total),
                         `Months of $15 credit` = sprintf("%.2f", add_total / mistral_credit),
                         `Fits in one month's credit?` = if_else(add_total <= mistral_credit, "yes", "no"))
    lines <- c(lines, "### C. Against the student plan's $15/month credit", "",
               "Assumes the credit covers the model and does not roll over. Months are the table B total divided by $15.", "", md_table(cr), "")
  }
  if (v == "gemini") lines <- c(lines, "Gemini was costed for completeness only: the team ruled it out as too expensive.", "")
  lines <- c(lines, "## Caveats", "", paste0("- ", caveats_for(v)), "")
  writeLines(lines, file.path(out_dir, m$file))
}
walk(names(meta), vendor_doc)

# ---- 8. API_pricing.md: overview and cross-vendor comparison ------------------------
vt <- map_dfr(names(meta), \(v) tibble(vendor = v, Vendor = meta[[v]]$title))
spend <- measured |> group_by(vendor) |> summarise(full = cost[grepl("^Full", stage)], requests = sum(requests), cost = sum(cost), .groups = "drop")
sp <- \(v, col) cents(spend[[col]][spend$vendor == v])
cmp <- est |> left_join(vt, by = "vendor") |> arrange(full) |>
  transmute(Vendor, `Model (mode)` = label(pick(everything())),
            Basis = case_when(id %in% measured_ids ~ "measured tokens", wl == "mimo" ~ "estimate (MiMo flash's tokens)", TRUE ~ "estimate (Haiku's tokens)"),
            `Single full run` = usd(full), `No cache` = usd(full_nocache),
            `+1,000 output tokens` = usd(full_out1000), `Add as labeler` = usd(add_total))
readme <- c(
  "# API pricing docs", "",
  "Rate sheets, measured costs and cost estimates for every model considered for the LLM annotation step. All docs here are **generated by [`scripts/03_cost_vendors.R`](../../scripts/03_cost_vendors.R)** from one price table, the measured usage of our runs and one cost model, so the numbers are comparable. The team's original rate sheets are kept unchanged in [`source_sheets/`](source_sheets/).", "",
  "*Revised 2026-12-12 to match the annotation as run: frozen codebook v2.2, Haiku at effort `medium`, MiMo with thinking on, Muse Ember at reasoning `medium` (planning doc §7). The earlier version costed the v0 pilot prompt at effort `low` and put a Haiku full run at $4.11; the real run cost $14.44.*", "",
  "## Models and status", "",
  "| Vendor | Doc | Status |", "|---|---|---|",
  "| Anthropic Claude | [claude_api_pricing.md](claude_api_pricing.md) | **Used: Claude Haiku 5.5, labeler of record** |",
  "| Xiaomi MiMo | [xiaomi_mimo_api_pricing.md](xiaomi_mimo_api_pricing.md) | **Used: mimo-v2.6-flash, labeler of record** |",
  "| Meta | [meta_muse_ember_api_pricing.md](meta_muse_ember_api_pricing.md) | **Used: Muse Ember 1.1, labeler of record** (free window) |",
  "| NVIDIA Nemotron 3.5 Bolt E4B | no doc: run locally | Used as a zero-shot baseline, not for analysis labels; no API cost |",
  "| Mistral Vibe / Studio | [mistral_vibe_api_pricing.md](mistral_vibe_api_pricing.md) | Costed, not used (student plan: $15/month credit) |",
  "| DeepSeek | [deepseek_api_pricing.md](deepseek_api_pricing.md) | Costed, not used |",
  "| MiniMax | [minimax_api_pricing.md](minimax_api_pricing.md) | Costed, not used |",
  "| Google Gemini | [gemini_api_pricing.md](gemini_api_pricing.md) | Ruled out (too expensive) |", "",
  "## What the annotation actually cost", "",
  "Measured from the token usage of every run (`results.jsonl`, kept replies), priced at each vendor's rates.", "",
  "| Model | Settings | Full-corpus run | All runs (pilots, gold dev and test, full) | Billed |", "|---|---|---|---|---|",
  sprintf("| Claude Haiku 5.5 | effort `medium`, Batch API, 1-hour cache | %s | %s | %s |", sp("claude", "full"), sp("claude", "cost"), sp("claude", "cost")),
  sprintf("| mimo-v2.6-flash | thinking on, Batch API for the full run | %s | %s | about %s (failed first attempts add about $0.3) |", sp("mimo", "full"), sp("mimo", "cost"), cents(spend$cost[spend$vendor == "mimo"] + 0.3)),
  sprintf("| Muse Ember 1.1 | reasoning `medium`, real-time | %s at list price | %s at list price | **$0**: free window until 2026-12-15 |", sp("meta", "full"), sp("meta", "cost")),
  "| Nemotron 3.5 Bolt E4B | thinking on, BF16, local llama.cpp on an RTX 4090 | about 20 hours of GPU time | no tuning runs | $0 in API fees (electricity not costed) |", "",
  sprintf("**Total billed: about %s** (Haiku %s, MiMo about %s). The output tokens, most of them thinking, are 75 to 96%% of each model's bill, so the effort setting decides the cost far more than the per-token price.",
          cents(spend$cost[spend$vendor == "claude"] + spend$cost[spend$vendor == "mimo"] + 0.3), sp("claude", "cost"), cents(spend$cost[spend$vendor == "mimo"] + 0.3)), "",
  "## Common method", "",
  sprintf("- **Requests:** %s per full run (82,735 eligible comments; 42 duplicate texts are labelled once and the label copied).", fmt_n(N)),
  "- **Tokens per request:** measured on our full runs for Haiku, MiMo and Muse Ember (each with its own tokenizer and output length). Every other vendor is costed with Haiku's measured tokens, a 90% cache hit and 3% retries.",
  sprintf("- **Haiku's measured workload:** %s.", wl_line(workloads[workloads$wl == "haiku", ])),
  "- **Cost per request** = uncached tokens x input price + prefix tokens x (hit x cached price + miss x input price, or the cache-write price where one is stated) + output tokens x output price.",
  "- **Add as labeler** = two settings on the 150 gold dev comments + one scoring on the 250 held-out comments + one full run, as was done for Muse Ember.",
  "- **Columns:** prices are USD per 1M tokens; output prices include thinking tokens; \"not stated\" means the vendor's sheet doesn't give the number.", "",
  "## Comparison: all costed options, cheapest single full run first", "", md_table(cmp), "",
  "## Caveats", "",
  "- **Estimates for vendors we never ran are rough.** They reuse Haiku's token counts; tokenizers and output lengths differ (MiMo's prompt was about 38% shorter than Claude's, and output ranged from 436 to 1,327 tokens per comment across the three models we ran). Only Claude, MiMo and Meta prices were checked against the vendor; the other rates are the team's unverified sheets.",
  "- **Quality is measured only for the models we ran.** Haiku, MiMo and Muse Ember are level against the 250 held-out human labels; Bolt is clearly worse (planning doc §7 step 4b). Nothing is known about the others on our codebook.",
  "- **Free and promotional prices end.** Muse Ember's free window closes on 2026-12-15 and MiMo's free cache writes are \"for a limited time\". Re-check the vendor's page before paying for a run.",
  "- **Not covered:** human time for the gold set (about 25 team hours, planning doc §9), Chuyuan's autorubric experiments, and the planned fine-tuning, which runs on the local GPU.", "")
writeLines(readme, file.path(out_dir, "API_pricing.md"))

# ---- 9. STDOUT: quick check against the measured runs -----------------------------
check <- est |> filter(id %in% c("haiku_batch", "mimo_flash_batch", "ember_rt")) |>
  transmute(id, modeled_full = round(full, 2)) |>
  mutate(measured_full = round(c(haiku_batch = 14.439, mimo_flash_batch = 6.181, ember_rt = 40.121)[id], 2))
print(check)
message("Wrote ", length(meta), " vendor docs and API_pricing.md to ", out_dir)
