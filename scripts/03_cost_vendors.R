# =============================================================================
# 03_cost_vendors.R
# ONE price table for every API vendor we have rate sheets for, and ONE cost model,
# used to (re)generate every doc in planning-docs/api_pricing_docs/ in the same format.
#
#   Rscript scripts/03_cost_vendors.R          # from the project root
#
# Writes : planning-docs/api_pricing_docs/<vendor>_api_pricing.md  (one per vendor)
#          planning-docs/api_pricing_docs/API_pricing.md             (overview + comparison)
# Prints : the alternative-vendor contingency table used in
#          planning-docs/cleaning_and_annotation_plan.md (§11)
#
# To update a price: edit the `prices` table below and re-run. Do not hand-edit the docs.
# Supersedes 02_cost_estimate.R / 03_cost_gemini.R / 03_cost_mistral.R, which used the
# pre-pilot workload guess (2,000-token prompt) and an unverified Haiku cache price.
# =============================================================================
suppressPackageStartupMessages(library(tidyverse))

out_dir <- "planning-docs/api_pricing_docs"

# ---- 1. WORKLOAD (measured in the 500-comment Haiku pilot) -------------------
N         <- 82693   # annotation-eligible comments
P         <- 3063    # codebook prefix tokens (cached)            - measured
V         <- 189     # comment + context tokens per request         - measured 182, x1.04 corpus scaling
O         <- 94      # output tokens per request at low effort      - measured
retry     <- 1.03    # ~3% of rows re-run
medium_extra <- 300  # extra output tokens assumed for medium effort (tuning/eval runs)
stages <- tribble(   # rows and output tokens per stage of the plan
  ~stage,                ~rows,     ~out,
  "pilot",                 500,     O,
  "tuning",               1500,     O + medium_extra,   # 150 dev x 5 iterations x 2 effort settings
  "heldout",               750,     O + medium_extra,   # 250 test x 3 runs
  "full",               N * retry,  O,
  "effort_rule",           500,     O + medium_extra,   # contingency: pilot re-run at medium effort
  "sensitivity",          5000,     O)                  # contingency: paraphrased-prompt subsample

# ---- 2. PRICES (USD per 1M tokens) ------------------------------------------
# cwrite = NA means the sheet states no cache-write premium: a miss pays normal input.
# hit = expected share of requests whose prefix is a cache hit. Claude is MEASURED in the
# pilot (~100%); every other vendor is an ASSUMPTION (0.9) until piloted.
# modeled = FALSE rows are listed in the rate table but don't apply to this workload.
prices <- tribble(
  ~vendor,   ~id,                 ~model,                           ~mode,                          ~input, ~cread,  ~cwrite, ~output, ~hit, ~modeled, ~sibling,             ~credit,
  # Anthropic (verified on the pricing page 2026-11-24)
  "claude",  "haiku_batch",       "Claude Haiku 5.5",               "Batch, 1-hour cache",           0.05,   0.005,   0.10,    0.25,   1.0,  TRUE,     "sonnet_batch",      FALSE,
  "claude",  "haiku_std",         "Claude Haiku 5.5",               "Standard, 1-hour cache",        0.10,   0.01,    0.20,    0.50,   1.0,  TRUE,     NA,                  FALSE,
  "claude",  "haiku_long",        "Claude Haiku 5.5, prompts > 100K", "Standard",                   0.50,   0.05,    1.00,    2.50,   NA,   FALSE,    NA,                  FALSE,
  "claude",  "sonnet_batch",      "Claude Sonnet 5.5",              "Batch, 1-hour cache",           1.00,   0.05,    2.00,    5.00,   1.0,  TRUE,     NA,                  FALSE,
  "claude",  "opus_batch",        "Claude Opus 5.5",                "Batch, 1-hour cache",           2.00,   0.10,    4.00,   10.00,   1.0,  TRUE,     NA,                  FALSE,
  # Google Gemini (team rate sheet)
  "gemini",  "g4_neon",           "Gemini 4 Neon",                  "Standard",                      3.00,   0.15,    NA,     15.00,   0.9,  TRUE,     NA,                  FALSE,
  "gemini",  "g4_carbon",         "Gemini 4 Carbon",                "Standard, until 2026-11-30",    2.00,   0.10,    NA,     10.00,   0.9,  TRUE,     NA,                  FALSE,
  "gemini",  "g4_carbon_dec",     "Gemini 4 Carbon",                "Standard, from 2026-12-01",     4.00,   0.20,    NA,     20.00,   0.9,  TRUE,     NA,                  FALSE,
  "gemini",  "g4_argon",          "Gemini 4 Argon",                 "Standard, until 2026-11-30",    2.00,   0.10,    NA,     10.00,   0.9,  TRUE,     NA,                  FALSE,
  "gemini",  "g4_argon_dec",      "Gemini 4 Argon",                 "Standard, from 2026-12-01",     4.00,   0.20,    NA,     20.00,   0.9,  TRUE,     NA,                  FALSE,
  "gemini",  "g4_hydrogen",       "Gemini 4 Hydrogen",              "Standard",                      1.50,   0.075,   NA,      7.50,   0.9,  TRUE,     NA,                  FALSE,
  "gemini",  "g31_pro",           "Gemini 3.1 Pro Preview",         "Standard, prompts <= 200K",     2.00,   0.20,    NA,     12.00,   0.9,  TRUE,     NA,                  FALSE,
  "gemini",  "g31_pro_long",      "Gemini 3.1 Pro Preview",         "Standard, prompts > 200K",      4.00,   NA,      NA,     18.00,   NA,   FALSE,    NA,                  FALSE,
  "gemini",  "g38_flash",         "Gemini 3.8 Flash",               "Standard, until 2026-12-31",    0.75,   0.075,   NA,      3.75,   0.9,  TRUE,     NA,                  FALSE,
  "gemini",  "g38_flash_jan",     "Gemini 3.8 Flash",               "Standard, from 2027-01-01",     1.50,   0.15,    NA,      7.50,   0.9,  TRUE,     NA,                  FALSE,
  # Mistral Vibe / Mistral Studio (team rate sheet; student plan credits)
  "mistral", "mis_small",         "Mistral Small 4",                "Standard",                      0.15,   0.015,   NA,      0.60,   0.9,  TRUE,     "mis_large_low",     TRUE,
  "mistral", "mis_glm",           "Z.ai GLM 5.3 Flash, hosted by Mistral", "Standard",              0.15,   0.03,    NA,      0.50,   0.9,  TRUE,     "mis_large_low",     TRUE,
  "mistral", "mis_dsflash",       "DeepSeek V4.1 Flash, via Mistral", "Standard, peak-rate metering", 0.30,  0.007,   NA,      1.20,   0.9,  TRUE,     "mis_large_low",     TRUE,
  "mistral", "mis_large_low",     "Mistral Large 4 Preview",      "Standard, docs rate",           0.70,   0.07,    NA,      2.10,   0.9,  TRUE,     NA,                  TRUE,
  "mistral", "mis_large_high",    "Mistral Large 4 Preview",      "Standard, list rate",           1.36,   0.14,    NA,      4.18,   0.9,  TRUE,     NA,                  TRUE,
  # DeepSeek direct API (team rate sheet)
  "deepseek", "ds_flash_off",     "DeepSeek-V4.1-Flash",            "Off-peak",                      0.15,   0.003,   NA,      0.60,   0.9,  TRUE,     "ds_pro_off",        FALSE,
  "deepseek", "ds_flash_peak",    "DeepSeek-V4.1-Flash",            "Peak",                          0.30,   0.006,   NA,      1.20,   0.9,  TRUE,     "ds_pro_peak",       FALSE,
  "deepseek", "ds_pro_off",       "DeepSeek-V4-Pro",                "Off-peak",                      0.66,   0.022,   NA,      1.98,   0.9,  TRUE,     NA,                  FALSE,
  "deepseek", "ds_pro_peak",      "DeepSeek-V4-Pro",                "Peak",                          1.32,   0.044,   NA,      3.96,   0.9,  TRUE,     NA,                  FALSE,
  # MiniMax (team rate sheet)
  "minimax", "mm_flash",          "MiniMax-M3.1-Flash",             "Standard",                      0.15,   0.015,   NA,      0.60,   0.9,  TRUE,     "mm_m3",             FALSE,
  "minimax", "mm_flash_prio",     "MiniMax-M3.1-Flash",             "Priority (1.5x)",               0.225,  0.0225,  NA,      0.90,   NA,   FALSE,    NA,                  FALSE,
  "minimax", "mm_m3",             "MiniMax-M3",                     "Standard, input <= 512K",       0.30,   0.06,    NA,      1.20,   0.9,  TRUE,     NA,                  FALSE,
  "minimax", "mm_m3_prio",        "MiniMax-M3",                     "Priority (1.5x), input <= 512K", 0.45,  0.09,    NA,      1.80,   NA,   FALSE,    NA,                  FALSE,
  "minimax", "mm_m3_long",        "MiniMax-M3",                     "Standard, input > 512K",        0.60,   0.12,    NA,      2.40,   NA,   FALSE,    NA,                  FALSE,
  # Xiaomi MiMo (team rate sheet; cache writes free for a limited time)
  "mimo",    "mimo_flash_batch",  "mimo-v2.6-flash",                "Batch",                         0.07,   0.0014,  NA,      0.14,   0.9,  TRUE,     "mimo_pro_batch",    FALSE,
  "mimo",    "mimo_flash_rt",     "mimo-v2.6-flash",                "Real-time",                     0.14,   0.0028,  NA,      0.28,   0.9,  TRUE,     "mimo_pro_rt",       FALSE,
  "mimo",    "mimo_pro_batch",    "mimo-v2.6-pro",                  "Batch",                         0.2175, 0.0018,  NA,      0.435,  0.9,  TRUE,     NA,                  FALSE,
  "mimo",    "mimo_pro_rt",       "mimo-v2.6-pro",                  "Real-time",                     0.435,  0.0036,  NA,      0.87,   0.9,  TRUE,     NA,                  FALSE,
  "mimo",    "mimo_ultra",        "mimo-v2.6-pro-ultraspeed",       "Real-time only (no batch)",     4.35,   0.036,   NA,      8.70,   NA,   FALSE,    NA,                  FALSE
)
stopifnot(!anyDuplicated(prices$id), all(is.na(prices$sibling) | prices$sibling %in% prices$id))
mistral_credit <- 15  # USD per month, Mistral Vibe student plan (Mistral Studio + API)

# ---- 3. COST MODEL -----------------------------------------------------------
# per request = V*input + P*(hit*cread + (1-hit)*miss) + out*output ; miss = cwrite or input
req_cost <- function(p, out, hit = p$hit, cache = TRUE) {
  miss <- coalesce(p$cwrite, p$input)
  prefix <- if (cache) P * (hit * p$cread + (1 - hit) * miss) else P * p$input
  (V * p$input + prefix + out * p$output) / 1e6
}
stage_costs <- function(p) {
  s <- setNames(map_dbl(seq_len(nrow(stages)), \(i) stages$rows[i] * req_cost(p, stages$out[i])), stages$stage)
  sib <- if (!is.na(p$sibling)) prices[prices$id == p$sibling, ] else NULL
  tibble(
    pilot = s[["pilot"]], tuning = s[["tuning"]], heldout = s[["heldout"]], full = s[["full"]],
    main_total = s[["pilot"]] + s[["tuning"]] + s[["heldout"]] + 2 * s[["full"]],
    single_plan = s[["pilot"]] + s[["full"]],
    nohuman_total = s[["pilot"]] + s[["effort_rule"]] + 3 * s[["full"]] + s[["sensitivity"]],
    cross_model = if (is.null(sib)) NA_real_ else 5000 * req_cost(sib, O),
    full_nocache = N * retry * req_cost(p, O, cache = FALSE),
    full_think300 = N * retry * req_cost(p, O + 300),
    full_think1000 = N * retry * req_cost(p, O + 1000),
    full_hit50 = N * retry * req_cost(p, O, hit = 0.5))
}
est <- prices |> filter(modeled) |>
  mutate(costs = map(seq_len(n()), \(i) stage_costs(pick(everything())[i, ]))) |> unnest(costs)

# ---- 4. FORMATTING -----------------------------------------------------------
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

# ---- 5. VENDOR METADATA (source + billing notes, cleaned from the team's sheets) ----
meta <- list(
  claude = list(title = "Anthropic Claude", file = "claude_api_pricing.md",
    source = "Anthropic's public pricing page and Message Batches documentation, **verified 2026-11-24**. Haiku 5.5 is the chosen annotation model; Sonnet 5.5 and Opus 5.5 are listed for the optional cross-model audit.",
    notes = c("**Batch discount:** 50% off input and output; it stacks with prompt caching.",
              "**Caching:** 1-hour cache writes cost 2x input, cache reads 0.1x input for Haiku 5.5 (0.05x for Sonnet 5.5 and Opus 5.5). Measured in the pilot: 499 of 500 requests read the cache (about 99.8% of the prefix).",
              "**Long prompts:** Haiku 5.5 prompts over 100,000 tokens pay higher rates. Ours are about 3,300 tokens, so this never applies.",
              "**Batch limits:** 100,000 requests or 256 MB per batch; results kept 29 days; not eligible for zero data retention.",
              "**Thinking:** Haiku 5.5 thinks by default and thinking is billed as output; non-default sampling settings (such as temperature) are rejected.")),
  gemini = list(title = "Google Gemini", file = "gemini_api_pricing.md",
    source = "Team rate sheet `filtered_gemini_api_rates.md` (November 2026), not independently verified. **The team has ruled Gemini out as too expensive**; this doc is kept for the record.",
    notes = c("**Output includes thinking tokens.**",
              "**Announced increases:** Gemini 4 Carbon and Argon double to $4.00 / $20.00 from 2026-12-01; Gemini 3.8 Flash doubles to $1.50 / $7.50 from 2027-01-01. The sheet gives no cached-input price after a change; the same cached/input ratio is assumed.",
              "**Gemini 3.1 Pro Preview** charges $4.00 / $18.00 for prompts over 200K tokens; ours are far below that.",
              "**No batch discount** is stated in the sheet, and cache storage fees are not stated.")),
  mistral = list(title = "Mistral Vibe / Mistral Studio", file = "mistral_vibe_api_pricing.md",
    source = "Team rate sheet `filtered_mistral_vibe_model_rates.md` (November 2026), not independently verified.",
    notes = c("**Student plan:** the subscription includes **$15/month in API credits** for use via Mistral Studio and the API. Not confirmed: whether credits cover every model listed here (including the hosted DeepSeek and GLM models), whether unused credit rolls over, and what happens when it runs out.",
              "**Mistral Large 4** is a preview model with a price range: the docs list $0.70 / $2.10 while list pricing has shown up to $1.36 / $4.18. Both ends are modeled.",
              "**DeepSeek V4.1 Flash via Mistral** reportedly bills at peak rates (no off-peak discount). The same model costs half as much off-peak on DeepSeek's own API (see the DeepSeek doc). The cached-input price on this sheet ($0.007) also differs slightly from DeepSeek's own peak price ($0.006).",
              "**No batch discount** and no cache-write premium are stated.")),
  deepseek = list(title = "DeepSeek", file = "deepseek_api_pricing.md",
    source = "Team rate sheet `deepseek_api_pricing.md` (November 2026), not independently verified. Model IDs: `deepseek-flash` (DeepSeek-V4.1-Flash-1017) and `deepseek-v4-pro` (DeepSeek-V4-Pro-0813); 1M context, 384K max output.",
    notes = c("**Peak vs. off-peak:** peak rates are 2x off-peak. Peak windows are 01:00-04:00 and 06:00-10:00 UTC, Monday to Friday (excluding Chinese public holidays); all other times bill off-peak. Running the full corpus outside those windows is what makes the off-peak rows achievable.",
              "**Thinking tokens** are billed at the output rate.",
              "**Legacy aliases** (`deepseek-v4-flash`, `deepseek-v4-flash-vision-exp`) route to V4.1-Flash and bill at Flash rates.",
              "**No batch discount** and no cache-write premium are stated.",
              "Not relevant here: search/fetch, OCR, TTS and ASR endpoints are billed separately.")),
  minimax = list(title = "MiniMax", file = "minimax_api_pricing.md",
    source = "Team rate sheet `minimax_api_pricing.md` (November 2026), not independently verified.",
    notes = c("**Standard tier:** MiniMax-M3's standard rate is a 50% discount off its $0.60 / $2.40 list rate.",
              "**Priority tier** (`service_tier = priority`) costs 1.5x for faster, more reliable responses. Not needed for an offline annotation run, so it is listed but not modeled.",
              "**Thinking tokens** are billed at the output rate.",
              "**Older models** (M2, M2.5, M2.7) are closed to new users.",
              "**No batch discount** and no cache-write premium are stated.",
              "Not relevant here: video, speech and voice-cloning endpoints.")),
  mimo = list(title = "Xiaomi MiMo", file = "xiaomi_mimo_api_pricing.md",
    source = "Team rate sheet `xiaomi_mimo_api_pricing.md` (overseas pay-as-you-go rates, updated 2026-11-17). **The overseas USD rates were checked against Xiaomi's pay-as-you-go pricing page and Batch API guide on 2026-12-02** and match; the batch and caching behavior is described in the plan (section 11.8).",
    notes = c("**Batch API:** 50% off real-time rates for mimo-v2.6-pro and mimo-v2.6-flash (not for the ultraspeed variant). OpenAI-style file upload and batch calls; files up to 128 MB; jobs run off-peak with a 24 h API window (1 to 14 days in the console); results kept 30 days; real-name verification required.",
              "**Caching:** cache hits are about 98-99% cheaper than cache misses, and **cache writes are free for a limited time**. Once that ends, a write premium may apply.",
              "**Ultraspeed** is a 10x-priced high-speed serving variant of Pro without batch support. Listed but not modeled.",
              "**Separate quotas:** pay-as-you-go balances do not share quota with MiMo Token Plan packages.",
              "**Measured in a smoke test (2026-12-02):** thinking is on by default and billed within the output tokens (about 300 per comment, against about 64 when `response_format` is set); the tokenizer is about 46% more compact than Claude's; prompt caching works in 64-token blocks after a short delay. The cost tables above use Claude's token counts, which overstate MiMo's input cost but understate its output in thinking mode (about 213 tokens per comment) and assume a 90% cache hit that MiMo reached in only some of the pilots (24% of the prompt in thinking mode, 94 to 96% with thinking off); see section 11.8 of the plan for MiMo-measured figures.",
              "Not relevant here: ASR, TTS and web search/parsing add-ons."))
)

common_caveats <- c(
  "**Workload is measured on Claude.** The token counts come from the Claude Haiku pilot. Other vendors' tokenizers can count the same text 10-30% differently, and their models may write longer outputs or more thinking. Re-pilot 500 comments on any vendor before relying on these numbers.",
  "**Cache behavior is assumed (90% hit) for every vendor except Claude**, which was measured. The no-cache column is the bound if caching doesn't engage.",
  "**Quality is unknown.** None of these models has been tested on our codebook. Any switch needs its own pilot and, under the main plan, its own gold-set evaluation.",
  "**Prices change.** Re-check the vendor's page before a full run.")

# ---- 6. WRITE ONE DOC PER VENDOR ----------------------------------------------
vendor_doc <- function(v) {
  m <- meta[[v]]; pr <- prices |> filter(vendor == v); e <- est |> filter(vendor == v)
  rates <- pr |> transmute(Model = model, Mode = mode, Input = rate(input), `Cached input (read)` = rate(cread),
                           `Cache write` = if_else(is.na(cwrite), if_else(vendor == "mimo", "free (limited time)", "none stated"), rate(cwrite)),
                           `Output (incl. thinking)` = rate(output),
                           Modeled = if_else(modeled, "yes", "no: doesn't apply"))
  single <- e |> transmute(`Model (mode)` = label(e), `Expected` = usd(full), `Cache 50% hit` = usd(full_hit50),
                           `No cache` = usd(full_nocache), `+300 thinking` = usd(full_think300), `+1,000 thinking` = usd(full_think1000),
                           `Per 1,000 comments` = usd(full / (N * retry) * 1000))
  plan <- e |> transmute(`Model (mode)` = label(e), Pilot = usd(pilot), Tuning = usd(tuning), `Held-out eval` = usd(heldout),
                         `Full run` = usd(full), `Main plan total` = usd(main_total),
                         `Single-run plan` = usd(single_plan), `No-human plan` = usd(nohuman_total))
  lines <- c(
    sprintf("# %s: API pricing and cost estimates", m$title), "",
    "Part of the standardized API pricing set (see [API_pricing.md](API_pricing.md)). **Generated by [`scripts/03_cost_vendors.R`](../../scripts/03_cost_vendors.R); edit the price table there and re-run instead of editing this file.**", "",
    sprintf("**Source:** %s", m$source), "",
    "## Rates (USD per 1M tokens)", "", md_table(rates), "",
    "## Billing notes that matter for this project", "", paste0("- ", m$notes), "",
    "## Cost estimates for this project", "",
    sprintf("Workload (measured in the Claude Haiku pilot): %s annotation-eligible comments; per request a %s-token cached codebook prefix, about %d tokens of comment and context, and %d output tokens at low effort; plus 3%% retries. Expected cache hit: %s.",
            format(N, big.mark = ","), format(P, big.mark = ","), V, O, if (v == "claude") "measured, about 100%" else "assumed 90%"), "",
    "### A. One run over the full cleaned dataset", "", md_table(single), "",
    "### B. By stage of the plan", "",
    "Main plan = pilot + prompt tuning (1,500 requests at medium effort) + held-out evaluation (750) + full run + one repeat full run. Single-run plan = pilot + one full run, nothing else. No-human plan = pilot + effort-rule pilot (500 at medium) + three full runs + a 5,000-comment prompt-sensitivity run.", "",
    md_table(plan), "")
  if (v == "mistral") {
    cr <- e |> transmute(`Model (mode)` = label(e), `Single-run plan` = cents(single_plan),
                         `Months of $15 credit` = sprintf("%.2f", single_plan / mistral_credit),
                         `Main plan total` = cents(main_total), `Months (main plan)` = sprintf("%.2f", main_total / mistral_credit),
                         `Fits in one month's credit?` = if_else(single_plan <= mistral_credit, "single run: yes", "single run: no"))
    lines <- c(lines, "### C. Against the student plan's $15/month credit", "",
               "Assumes the credit covers the model and does not roll over. Months are total cost divided by $15.", "", md_table(cr), "")
  }
  if (v == "gemini") lines <- c(lines, "Gemini was costed for completeness only: the team has ruled it out as too expensive.", "")
  lines <- c(lines, "## Caveats", "", paste0("- ", common_caveats), "")
  writeLines(lines, file.path(out_dir, m$file))
}
walk(names(meta), vendor_doc)

# ---- 7. API_pricing.md: overview and cross-vendor comparison ------------------------
cmp <- est |> left_join(map_dfr(names(meta), \(v) tibble(vendor = v, Vendor = meta[[v]]$title)), by = "vendor") |>
  arrange(full) |>
  transmute(Vendor, `Model (mode)` = label(pick(everything())), `Single full run` = usd(full), `No cache` = usd(full_nocache),
            `+1,000 thinking` = usd(full_think1000), `Main plan total` = usd(main_total), `No-human plan` = usd(nohuman_total))
readme <- c(
  "# API pricing docs", "",
  "Standardized rate sheets and cost estimates for every API vendor considered for the LLM annotation step. All docs here are **generated by [`scripts/03_cost_vendors.R`](../../scripts/03_cost_vendors.R)** from one price table and one cost model, so the numbers are comparable. The team's original rate sheets are kept unchanged in [`source_sheets/`](source_sheets/).", "",
  "| Vendor | Doc | Status |", "|---|---|---|",
  "| Anthropic Claude | [claude_api_pricing.md](claude_api_pricing.md) | **Chosen: Claude Haiku 5.5**, prices verified |",
  "| Mistral Vibe / Studio | [mistral_vibe_api_pricing.md](mistral_vibe_api_pricing.md) | Alternative (student plan: $15/month credit) |",
  "| DeepSeek | [deepseek_api_pricing.md](deepseek_api_pricing.md) | Alternative |",
  "| MiniMax | [minimax_api_pricing.md](minimax_api_pricing.md) | Alternative |",
  "| Xiaomi MiMo | [xiaomi_mimo_api_pricing.md](xiaomi_mimo_api_pricing.md) | Alternative |",
  "| Google Gemini | [gemini_api_pricing.md](gemini_api_pricing.md) | Ruled out (too expensive) |", "",
  "## Common method", "",
  sprintf("- **Workload:** %s comments; %s-token cached codebook prefix, about %d input tokens of comment and context, %d output tokens per comment, 3%% retries. Measured in the 500-comment Claude Haiku pilot.", format(N, big.mark = ","), format(P, big.mark = ","), V, O),
  "- **Cost per request** = context tokens x input price + prefix tokens x (hit x cached price + miss x input price, or the cache-write price where one is stated) + output tokens x output price.",
  "- **Cache hit:** measured about 100% for Claude; assumed 90% for every other vendor.",
  "- **Columns:** prices are USD per 1M tokens; output prices include thinking tokens; \"not stated\" means the vendor's sheet doesn't give the number.", "",
  "## Comparison: all modeled options, cheapest single full run first", "", md_table(cmp), "",
  "## Caveats", "", paste0("- ", common_caveats), "")
writeLines(readme, file.path(out_dir, "API_pricing.md"))

# ---- 8. STDOUT: the alternative-vendor contingency tables for the plan ------------
alt <- est |> filter(vendor %in% c("mistral", "deepseek", "minimax", "mimo") | id == "haiku_batch") |>
  arrange(match(vendor, c("claude", "mistral", "deepseek", "minimax", "mimo")), full)
cat("### Single full run\n\n")
cat(md_table(alt |> transmute(`Model (mode)` = label(pick(everything())), Expected = usd(full), `No cache` = usd(full_nocache),
                              `+300 thinking` = usd(full_think300), `+1,000 thinking` = usd(full_think1000))), sep = "\n")
cat("\n\n### By stage\n\n")
cat(md_table(alt |> transmute(`Model (mode)` = label(pick(everything())), Pilot = usd(pilot), Tuning = usd(tuning),
                              `Held-out` = usd(heldout), `Full run` = usd(full), `Main plan` = usd(main_total),
                              `Single-run plan` = usd(single_plan), `No-human plan` = usd(nohuman_total),
                              `Cross-model audit (5k, stronger sibling)` = usd(cross_model))), sep = "\n")
cat("\n\n### Mistral credit\n\n")
cat(md_table(alt |> filter(credit) |> transmute(`Model (mode)` = label(pick(everything())), `Single-run plan` = cents(single_plan),
                              `Months of credit` = sprintf("%.2f", single_plan / mistral_credit),
                              `Main plan` = cents(main_total), `Months (main)` = sprintf("%.2f", main_total / mistral_credit),
                              `No-human plan` = cents(nohuman_total), `Months (no-human)` = sprintf("%.2f", nohuman_total / mistral_credit))), sep = "\n")
cat("\n")
message("Wrote ", length(meta), " vendor docs and API_pricing.md to ", out_dir)
