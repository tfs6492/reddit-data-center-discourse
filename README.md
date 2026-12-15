# How Reddit Talks About Data Centers, 2020–2026

**APSTA-GE 2047 Messy Data and Machine Learning, Fall 2026, final project**
**Team:** Chuyuan Ma, Thomas Szymanski, Genie Kwak

We measure how Reddit users have discussed data centers since 2020 and why. The corpus is 92,218 collected Reddit comments from 342 threads in 93 subreddits. After cleaning, 85,629 remain, and 82,735 of them are eligible for annotation. An LLM codes each comment with a codebook we wrote. The fields are relevance, stance, reasons (13 multi-label flags), geographic framing, familiarity, and whether the comment mentions AI. Three cloud LLMs (Claude Haiku 5.5, MiMo-V2.6-Flash, Muse Ember 1.1) label the full corpus. We validate them against a 400-comment hand-coded gold set (150 for prompt development, 250 held out). We then answer the research questions with frequency tables, two Bayesian multilevel logistic regressions pooled across labelers with Rubin's rules, and a random forest.

| Research question | Technical Appendix | Code |
|---|---|---|
| RQ1 Familiarity: do people understand what a data center is, and has the topic spread beyond tech communities? | Table 2 | [`scripts/18_familiarity_tables.R`](scripts/18_familiarity_tables.R) |
| RQ2 Attitudes over time and by community type | Tables 3–6 | [`scripts/16_mixed_models.R`](scripts/16_mixed_models.R), [`scripts/20_regression_tables.R`](scripts/20_regression_tables.R) |
| RQ3 Reasons: which concerns and benefits come up, and which go with support or opposition? | Random forest, Figures 3–4, multilevel reasons logit | [`scripts/21_rf_stance_majority_vote.R`](scripts/21_rf_stance_majority_vote.R), [`scripts/22_descriptive_plots.R`](scripts/22_descriptive_plots.R), [`scripts/17_reasons_models.R`](scripts/17_reasons_models.R) |
| RQ4 Local vs national framing, and the role of AI | Framing coefficients in Tables 3–4 | [`scripts/16_mixed_models.R`](scripts/16_mixed_models.R) |


## Headline findings

Quoted verbatim from the Results section of the [Technical Appendix](reports/Technical_Appendix.md#results).

**RQ1 Familiarity**

> We see a surge in the count of stance-bearing comments on data centers in the 2025-26 period. However, it cannot at this stage be determined to what extent this truly reflects more discussion on the topic of data centers and to what extent it reflects our scraping methodology. Using the “assumes familiarity” label as a proxy for the commenter’s own level of familiarity with data centers, we also find that familiarity rose over time across all measured types of subreddits in the pooled table.

**RQ2 Attitudes over time**

> In the pooled results, the model estimated that 22.5% of comments that take a stand on data centers in 2020-23 were unfavorable, 25.1% in 2024, and 44.8% in 2025-26. The pooled results do not allow us to definitively state that the recent increase in unfavorability toward data centers began already in 2024, since the confidence interval on that estimate does not fall entirely above zero. However, the confidence interval on the estimated increase in the share of unfavorable comments from 2020-23 to 2025-26 of 22.3 percentage points does fall entirely above zero.

> We were not able to recover a statistically significant result with regards to community type from the pooled results, though it is worth noting that the individual, unpooled model results show that every model reported that technical subreddits were significantly less likely to be unfavorable toward data centers.

**RQ3 Reasons**

> The random forest reached 0.65 accuracy on the held-out majority-vote labels and 0.52 accuracy on 166 on-topic comments sampled from the gold set. The most important predictors were the comment’s degree of relevance, the subreddit, the posting period, and the number of upvotes on a comment.

> The multi-level logit regression agreed with the random forest on (a) unfavorable comments remaining stable at 22-26% through 2024 and jump in 2025, (b) comments about a local or specific facility being about 14 points more unfavorable, (c) technical communities being the least unfavorable, and (d) the ranking of the reasons from opposition to support (rank correlation 0.97).

**RQ4 Local vs. national**

> First, relative to comments with a national or abstract framing, comments regarding a local or specific facility were significantly more likely to be unfavorable toward data centers. This captures our intuition, given the aforementioned results of opinion polling on Americans’ views on the prospect of data center construction in their locality. However, it is also near certain that the effect is partially a labeling artifact. In our gold set testing, we found that all three cloud-based LLMs assigned the local framing label more often than we did.

![Figure 3. Random forest-estimated stance share toward data centers by year.](reports/figures/fig3_stance_by_year.png)

---

## What's in this repository

| Component | Where |
|---|---|
| Executive summary (non-technical, 5 pages) | [Markdown](reports/Executive_Summary.md) · [PDF](reports/Executive_Summary.pdf) |
| Technical appendix (17 pages) | [Markdown](reports/Technical_Appendix.md) · [PDF](reports/Technical_Appendix.pdf) |
| Code | [`scripts/`](scripts/) (main pipeline), [`model-comparison/`](model-comparison/) (Figures 1–2), [`autorubric/`](autorubric/) (codebook refinement), [`thread-seeds/`](thread-seeds/) (thread list helper) |
| Codebook and annotation materials | [`annotation/`](annotation/) |
| Working notes behind the appendix's numbers | [`planning-docs/`](planning-docs/) |

**Data is not included.** The corpus is Reddit comment text, which we do not redistribute, and one raw file is over 100 MB. `data/` and every `.csv` are git-ignored. The scripts expect the data under `data/` as described in [Data layout](#data-layout), so the analysis code can be read and adapted but not re-run end to end from this repository alone.

---

## Repository layout

```
README.md                    this file
requirements.txt             Python dependencies
reports/                     Executive_Summary and Technical_Appendix (.md and .pdf), figures/

scripts/                     the analysis pipeline, numbered in run order (R and Python)
annotation/                  codebook: final system prompt (v2.2), earlier versions, JSON output schema,
                             gold-set coding instructions, the original proposal codebook
autorubric/                  automated codebook refinement with Autorubric (self-consistency 58% -> 72%)
model-comparison/            Technical Appendix Figures 1-2: capability, price and speed of the three cloud LLMs
thread-seeds/                ranked list of the 57 Reddit posts used to seed thread collection
planning-docs/               design decisions, run logs, costs and model findings (see below)

data/                        NOT in the repository (git-ignored); see "Data layout"
```

### `scripts/`: the pipeline

Run every script from the project root. Each script's header states its inputs, outputs and usage.

| # | Script | Stage (Technical Appendix section) | What it does |
|---|---|---|---|
| 01 | `01_clean_reddit.R` | Data and data processing | Cleans the raw comments (deleted/removed, bots, empty, out-of-window, duplicates; language and media flags; community-type coding). 92,218 raw rows in, 85,629 kept, every drop logged with a reason |
| 02 | `02_cost_estimate.R` | (planning) | First cost calculator. *Superseded by 03* |
| 03 | `03_cost_vendors.R` | Methods: model selection | Price table for every vendor considered and the measured cost of each run. Regenerates `planning-docs/api_pricing_docs/` |
| 03 | `03_cost_haiku_plan.R`, `03_time_estimate_gold.R` | (planning) | Pre-run Haiku program estimate (outdated) and human time estimate for the gold set |
| 04–05 | `04_build_pilot_sample.R`, `05_pilot_batch.py` | Methods | 500-comment stratified pilot through the Anthropic Message Batches API (cost, caching, valid JSON) |
| 06 | `06_build_gold_set.R` | Methods: gold set | Draws the 400-comment stratified gold set, the 150/250 dev/test split, survey weights, and one coding sheet per coder |
| 12 | `12_label_gold.py` | Methods: gold set | Terminal labeling tool for the coders (single-key entry, saves after each comment, review and re-test modes) |
| 13 | `13_audit_sheet.py` | Methods: gold set | Rule-based audit of a coding sheet for codebook violations (no LLM) |
| 14 | `14_apply_corrections.py` | Methods: gold set | Applies the logged corrections (`gold_corrections.csv`) to the coders' sheets without overwriting them |
| 07 | `07_merge_gold.R` | Methods: gold set | Merges and validates the sheets, writes the final gold labels (and practice-round agreement) |
| 08 | `08_score_model.R` | Methods: evaluation | Scores any model run against the gold set: accuracy, weighted accuracy, macro-F1, kappa, per-class P/R/F1, confusion matrices |
| 09 | `09_run_batches.py` | Methods: annotation | Claude Haiku 5.5 annotation through several Message Batches: build, submit, fetch, retry, export, combine |
| 10 | `10_compare_runs.py` | Methods: annotation | Run-to-run and model-to-model agreement |
| 11 | `11_run_mimo.py` | Methods: annotation | MiMo-V2.6-Flash adapter (batch or real-time). With `--rt-base` pointed at a local llama.cpp server it also ran **Nemotron Bolt E4B** |
| 15 | `15_run_muse_ember.py` | Methods: annotation | Muse Ember 1.1 adapter for the Meta Model API (wraps `11_run_mimo.py`) |
| 18 | `18_familiarity_tables.R` | Results: RQ1 | **Table 2**: stance-bearing comments by community group and period, with the share coded `assumes_familiarity`, per labeler and pooled |
| 16 | `16_mixed_models.R` | Results: RQ2, RQ4 | **Bayesian multilevel logit** (brms): P(unfavorable) by period, community group and framing; subreddit and thread random intercepts and slopes with Student-t (df = 4) random effects (`combt`, the primary model). One fit per labeler, pooled with Rubin's rules; lme4 check; predicted shares. **Tables 3, 5, 6** |
| 17 | `17_reasons_models.R` | Results: RQ3 | **Bayesian multilevel logit for reasons**: reason cited × reason-specific effects of stance and period, with community, thread, reason×thread and reason×community intercepts. Pooled with Rubin's rules |
| 20 | `20_regression_tables.R` | Results | Formatted pooled regression tables for 16 and 17 (**Table 4**), written to `planning-docs/regression_tables.md` |
| 21 | `21_rf_stance_majority_vote.R` | Results: RQ3 | **Random forest** (ranger, 1,000 trees, `mtry` tuned on OOB error, inverse-frequency class weights) on the three-model majority-vote stance; 80/20 split; scored on held-out labels and on the gold test set; permutation importance |
| 22 | `22_descriptive_plots.R` | Results: RQ2–RQ4 | Majority-vote descriptive charts and tables. **Figure 3** = `01_stance_by_year.png`, **Figure 4** = `05_stance_within_reason.png` |
| 19 | `19_random_forest.R` | Results: robustness | Per-labeler random forest with 5-fold thread-grouped cross-validation and partial dependence, compared against the multilevel models (rank correlation 0.97 on reasons). Findings in `planning-docs/random_forest_comparison.md` |

Scripts 21 and 22 were added late and were previously named `rf_stance.R` and `descriptive_plots.R`. They read the shared label bundle (`data/share/api_labels_haiku_mimo_ember_2026-12-11/`) instead of `data/runs/`.

### Where each table and figure in the Technical Appendix comes from

| Appendix item | Produced by | Output file (git-ignored unless noted) |
|---|---|---|
| Codebook table (variables, labels, definitions) | `annotation/codebook_system_prompt_v2_2.md` | tracked |
| Table 1 (four annotation models) | `planning-docs/cleaning_and_annotation_plan.md` §7 | tracked |
| Figure 1 (capability indexes) | `model-comparison/scripts/02_fig_domain_radar.R` | `model-comparison/figs/fig01_domain_radar.png` (tracked) |
| Figure 2 (price and speed) | `model-comparison/scripts/06_fig_cost_speed.R` | `model-comparison/figs/fig05_cost_speed.png` (tracked) |
| Annotation costs (Haiku ≈ $15, MiMo ≈ $6.5) | `scripts/03_cost_vendors.R` | `planning-docs/api_pricing_docs/API_pricing.md` (tracked) |
| Gold-set accuracy, Opus corrections (658 labels on 224 comments) | `scripts/08_score_model.R`, `14_apply_corrections.py` | `data/gold/scores/`, `data/gold/gold_corrections.csv`; summary in `planning-docs/cleaning_and_annotation_plan.md` |
| Table 2 (familiarity by group and period) | `scripts/18_familiarity_tables.R` | `data/models/tables/familiarity_tables.md` |
| Table 3 (per-labeler coefficients) | `scripts/16_mixed_models.R` | `data/models/tables/brms_coefs.csv` |
| Table 4 (pooled coefficients, odds ratios) | `scripts/16_mixed_models.R`, `20_regression_tables.R` | `data/models/tables/pooled_coefs.csv`; `planning-docs/regression_tables.md` (tracked) |
| Tables 5–6 (predicted unfavorable shares) | `scripts/16_mixed_models.R` | `data/models/tables/shares.csv`, `shares_rubin.csv` |
| Random forest metrics (0.65 held-out, 0.52 gold), importance | `scripts/21_rf_stance_majority_vote.R` | `data/models/rf_majority/` |
| Figures 3–4 | `scripts/22_descriptive_plots.R` | `data/models/descriptive/` |
| Multilevel reasons logit and agreement with the forest | `scripts/17_reasons_models.R`, `19_random_forest.R` | `data/models/reasons/`, `data/models/rf/`; `planning-docs/reasons_models_findings.md`, `random_forest_comparison.md` (tracked) |

### `annotation/`

| File | What |
|---|---|
| `codebook_system_prompt_v2_2.md` | **Final, frozen codebook (v2.2)**. Every model received it as its system prompt; the coders used it as their reference |
| `annotation_schema.json` | JSON schema every model's output was constrained to |
| `gold_coding_instructions.md` | Instructions for the human coders |
| `codebook_system_prompt.md`, `_v2_1.md`, `codebook_v1_1.md`, `codebook_pilot_v0.md` | Earlier versions (v2.0, v2.1, v1.1, pilot) |
| `codebook_original_proposal.md` | The codebook written for the original proposal (Reddit and Bluesky), kept for the record |

### `planning-docs/`

Working notes written while the project ran. They hold the numbers behind the appendix.

| File | What |
|---|---|
| `cleaning_and_annotation_plan.md` | Main log: cleaning rules and counts, annotation design, gold set, every model run, four-model comparison (§7) |
| `codebook_reconciliation.md` | How the codebook versions were merged into v2.0 |
| `mixed_models_findings.md` | RQ2 model: specifications, diagnostics, pooled results |
| `reasons_models_findings.md` | RQ3 reasons model results |
| `random_forest_comparison.md` | Random forest vs descriptive charts vs multilevel models |
| `regression_tables.md` | Formatted pooled regression tables (generated by script 20) |
| `appendix_factcheck.md` | Error report on the appendix draft, checked against the repository (flags only, no rewrites; see the appendix's genAI section) |
| `api_pricing_docs/` | Standardized API pricing for every vendor considered (generated by script 03) |
| `proposal/` | Original proposal and the revised proposal with status updates (the previous README) |

---

## How to reproduce

### Requirements

- **R ≥ 4.5** with `tidyverse`, `data.table`, `lubridate`, `cld2` (cleaning); `brms` (≥ 2.21), `cmdstanr` + CmdStan, `posterior`, `matrixStats`, `lme4` (multilevel models); `ranger`, `nnet` (random forests); `ggplot2`, `scales`, `see`, `ggrepel`, `forcats` (figures). Tested with R 4.5.1, brms 2.23.0, CmdStan 2.40.
- **Python ≥ 3.9**: `pip install -r requirements.txt` (`anthropic`; `autorubric` only for `autorubric/`). The MiMo and Ember adapters use only the standard library.
- **API keys** (only to re-run annotation), in the environment or a git-ignored `.env` in the project root: `ANTHROPIC_API_KEY` (Haiku, Autorubric), `MIMO_API_KEY` (MiMo), `MODEL_API_KEY` (Meta Model API, Ember).

### Data layout

```
data/raw/selected_and_origin.csv     raw collected comments (input to 01)
data/clean/                          output of 01: reddit_comments_clean.csv, reddit_posts.csv, reddit_dropped_log.csv
data/pilot/                          500-comment pilot (04-05)
data/gold/                           gold-set sheets, corrections, gold_final.csv, scores/ (06, 07, 08, 12-14)
data/runs/<run>/                     one directory per annotation run: requests, results, labels.csv
    full_r1 (Haiku), mimo_full_r1, ember_full_r1, full_bolt_e4b_v2_2 (Bolt); gold dev/test runs
data/share/api_labels_haiku_mimo_ember_2026-12-11/   label bundle read by 21 and 22
data/models/                         model outputs (16-22)
```

### Order of execution

```bash
# 1. Clean
Rscript scripts/01_clean_reddit.R

# 2. Gold set: sample, code, audit, correct, merge
Rscript scripts/06_build_gold_set.R
python3 scripts/12_label_gold.py            # each coder labels their sheet
python3 scripts/13_audit_sheet.py audit --coder <id>   # rule-based audit (also freeze / retest / log)
python3 scripts/14_apply_corrections.py
Rscript scripts/07_merge_gold.R --suffix _resolved

# 3. Annotate (billable; see each script's header for every sub-command)
python3 scripts/09_run_batches.py build  --run-dir data/runs/full_r1     # then submit / status / fetch / export
python3 scripts/11_run_mimo.py   ...     --run-dir data/runs/mimo_full_r1
python3 scripts/15_run_muse_ember.py ... --run-dir data/runs/ember_full_r1
Rscript scripts/08_score_model.R --labels data/runs/gold_test_final/labels.csv --split test

# 4. Analysis
Rscript scripts/18_familiarity_tables.R     # Table 2
Rscript scripts/16_mixed_models.R           # Tables 3, 5, 6 (~50 min on 4 cores)
Rscript scripts/17_reasons_models.R         # reasons model
Rscript scripts/20_regression_tables.R      # Table 4
Rscript scripts/21_rf_stance_majority_vote.R
Rscript scripts/22_descriptive_plots.R      # Figures 3-4
Rscript scripts/19_random_forest.R          # robustness check

# Figures 1-2
Rscript model-comparison/scripts/make_all.R
```

The brms fits are cached in `data/models/fits/`. `--step pool` re-tabulates without refitting.

---

## Notes

- **Data collection.** The comments were collected from public Reddit JSON endpoints and rendered pages, thread by thread, with an AI coding assistant (OpenAI Codex) writing and running the collection scripts (Technical Appendix, genAI section). Each row's capture method is recorded in the `capture_provenance` column. The collection code is not part of this repository. `thread-seeds/` holds the ranked list of seed posts and the helper that ranked them by comment count (its input, `all_posts_data.json`, is not published because it lists post authors).
- **Labelers of record.** Haiku, MiMo and Ember. Nemotron Bolt E4B (run locally through `11_run_mimo.py` against llama.cpp on an RTX 4090) labeled the full corpus too. It was excluded from the pooled analysis because it scored clearly worse on the gold set and broke codebook rules.
- **Gold set caveat.** Claude Opus 5.5 corrected codebook violations in the coders' sheets, and every change is logged in `data/gold/gold_corrections.csv`. The gold set is therefore not purely human-labeled; see the Technical Appendix.
- **Generative AI use** is described in full in the last section of the Technical Appendix.

## License

Code is released under the [MIT License](LICENSE). The reports in `reports/` are the authors' work; please cite them if you use the findings.
