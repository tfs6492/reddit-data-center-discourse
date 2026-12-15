# Cleaning and LLM Annotation Plan: `data/raw/selected_and_origin.csv`

*Last updated 2026-12-11 (Muse Ember 1.1 and Nemotron Bolt E4B full-corpus runs done, four-model comparison against the gold set, modeling plan revised: §7 steps 4b and 5; earlier: Haiku and MiMo full-corpus runs; gold-set evaluation, codebook v2.2 frozen, MiMo setting chosen). Supersedes the first version of this plan.*

## Where things stand

| Decision or status | State |
|------------------------------------|------------------------------------|
| **Platform scope** | **Reddit only. Bluesky is dropped from the analysis.** |
| Cleaning | Done: [`scripts/01_clean_reddit.R`](../scripts/01_clean_reddit.R) |
| Annotation model | **Claude Haiku 5.5** (`claude-haiku-5-5`) at **effort `medium`**, via the Message Batches API with prompt caching. Effort chosen on the gold dev set (§7, step 3 results) |
| Codebook | **Frozen: version 2.2** (`annotation/codebook_system_prompt_v2_2.md`, frozen 2026-12-08). v2.2 is v2.0 with the wording of the `related_context` / `off_topic` boundary clarified, no rule changes; v2.1 (an over-correction) is kept as a record (§7, step 3 results). **Version 2.0** (`annotation/codebook_system_prompt.md`): Chuyuan's autorubric revision of Genie's v1.0, with all six of its meaning-changing proposals and the 13th reason `economic_competitiveness`, and its examples corrected. The pilot prompt (v0) and an intermediate v1.1 are kept as records. Both pilots ran on v0 and must be re-run on v2.0, and the gold sheets rebuilt. See [codebook_reconciliation.md](codebook_reconciliation.md) |
| 500-comment pilot | Done twice with identical requests. Cache hit rate and output format are fine. **Run-to-run agreement measured: 84.8% of comments get identical labels on all four core fields in both runs** (§6) |
| Human gold set | **Coded, audited and merged: `data/gold/gold_final.csv`** (150 dev, 250 test; corrections logged in `data/gold/change_log_resolution.md`). **The 400 comments are split between the three coders, about 133 each, with no overlap.** About 25 team hours (§9). No inter-annotator agreement can be measured on the gold set itself (only on the practice round) unless a shared overlap is added (§7 step 2). A no-human fallback is in §10 |
| Full-corpus run | **Haiku: done 2026-12-09** (`data/runs/full_r1/labels.csv`). Frozen v2.2 at effort `medium`. 82,733 of 82,735 comments labelled (2 refused by the model); **\$14.44**, about 16 minutes (§7 step 4). **MiMo: done 2026-12-09** (`data/runs/mimo_full_r1/labels.csv`). v2.2, thinking on. 82,682 of 82,735 labelled (53 left: 51 refused by MiMo's content filter, 2 invalid); about **\$6.5** including two retry batches |
| Further labelers (2026-12-10/11) | **Muse Ember 1.1** (Meta Model API, real-time, reasoning `medium` chosen on dev): `data/runs/ember_full_r1`, 82,730 of 82,735 labelled (5 refused by Meta's content filter). **Nemotron 3.5 Bolt E4B** (BF16, local llama.cpp on an RTX 4090, thinking on, no tuning on dev): `data/runs/full_bolt_e4b_v2_2`, 82,735 of 82,735 labelled. Both on v2.2 with the output-key list in the prompt, as MiMo. **Ember is level with Haiku and MiMo against the human labels; Bolt is clearly worse and biased** (§7 step 4b) |
| Alternatives | Single-run variant (§10.8) and other API vendors (§11), costed |
| Triangulation (second model) | Xiaomi MiMo adapter built and used on the real API: smoke test and three 500-comment pilots (thinking on, thinking off with and without the API's JSON mode). MiMo matches Haiku on all four core fields for 46% / 36% / 33% of comments, against Haiku's 85% with itself. **Decided 2026-12-08: MiMo with thinking on** (accuracy against the human labels on dev, §11.9). Held-out test accuracy is level with Haiku's, and the two models' agreement flags unreliable labels (§7, step 3 results). **Full corpus chosen (2026-12-09)**, about \$7 in batch, and Xiaomi's data terms accepted by the team. The 150-comment batch test passed (2026-12-09) and the full run is done (§7 step 4). Haiku and MiMo agree on all four core fields for 59% of the corpus |

Script and file reference:

| Script / file | Purpose | Status |
|------------------------|------------------------|------------------------|
| `scripts/01_clean_reddit.R` | Clean the raw Reddit comments, write `data/clean/` | done |
| `scripts/03_cost_vendors.R` | One price table and cost model for every vendor; regenerates all docs in [`api_pricing_docs/`](api_pricing_docs/API_pricing.md) (§11) | done |
| `scripts/02_cost_estimate.R` | First generic cost calculator. Superseded (pre-pilot assumptions); kept for reference | superseded |
| `scripts/03_cost_haiku_plan.R` | Haiku price estimate for the whole program, calibrated on the pilot (§8) | done |
| `scripts/04_build_pilot_sample.R` | Draw the 500-comment pilot sample | done |
| `scripts/05_pilot_batch.py` | Build, submit, fetch and analyze the single pilot batch; its `analyze` also works on any `09` run directory | done |
| `annotation/codebook_system_prompt.md` (v2.0, final), `annotation/codebook_pilot_v0.md` and `annotation/codebook_v1_1.md` (earlier versions, kept as records), `annotation/annotation_schema.json` (13 reasons) | The final codebook (the system prompt, which coders read too), the versions it replaces, and the output schema | final; the group has been told it adopts all of Chuyuan's proposals |
| `autorubric/` (Chuyuan) | Automated codebook-improvement experiments (meta-rubric check, improvement loop, confirmation runs); its revised prompt is the source of codebook v2.0 | experiment; adopted in v2.0 |
| `scripts/06_build_gold_set.R` | Draw the 400-comment gold set, split it between the coders (`--overlap N` optionally adds N shared comments), write the coding sheets and a practice sheet | done |
| `annotation/gold_coding_instructions.md` | Instructions for the three coders | done |
| `scripts/12_label_gold.py` | Terminal labelling tool: one comment at a time, single-keypress answers (no Enter for single choices), codebook definitions on `?`, off-topic rule built in, saves to the `_done` sheet after every comment, records `seconds_spent` | done (tested with scripted input) |
| `scripts/03_time_estimate_gold.R` | Human-time estimate for the gold set (§9) | done |
| `scripts/07_merge_gold.R` | Validate and merge the coders' sheets into `gold_final.csv`; agreement, majority rule and adjudication sheet for any comment coded by two or more people; `--practice` mode for the practice round | done (tested on synthetic data, all designs) |
| `scripts/08_score_model.R` | Score model labels against the gold labels: accuracy, weighted accuracy, macro-F1, Cohen's κ, per-class metrics, confusion matrices | done (tested on synthetic data) |
| `scripts/11_run_mimo.py` | Xiaomi MiMo adapter for triangulation: `smoke`, `build`, `submit`/`status`/`fetch` (batch) or `realtime`, `report`. Writes the same results format as `09`, so `09 export`, `10_compare_runs.py` and `08_score_model.R` work on its runs. Checks that the codebook matches the Haiku pilot's | built; real-time path used on MiMo's real API (smoke test, 60-comment checks, three 500-comment pilots); batch path used on the real API for a 150-comment dev test and the full corpus (2026-12-09). Real-time path also used for the gold dev and test runs on v2.2 (2026-12-08) |
| `scripts/15_run_muse_ember.py` | Meta Muse Ember 1.1 adapter (wraps `11`; real-time only, paced under the rate limit, retries read timeouts) | used for the gold dev/test runs and the full corpus (2026-12-10/11) |
| `scripts/16_mixed_models.R` | RQ2 stance trend: lme4 check and six brms random-effects structures per labeler, Rubin pooling, predicted shares, cross-validation by thread; findings in `planning-docs/mixed_models_findings.md` | run 2026-12-12 |
| Nemotron Bolt E4B run | `11_run_mimo.py realtime --rt-base http://127.0.0.1:8097/v1` against a local llama.cpp server (32 slots); `resume_run.ps1` and `server.log` in the run directory | full corpus done (2026-12-11), in `data/runs/full_bolt_e4b_v2_2` (provenance note in §7 step 4b) |
| `scripts/10_compare_runs.py` | Run-to-run agreement between two or more runs of the same comments (% identical with 95% intervals, Krippendorff's α, how disagreements look, example comments) | done (used on the pilot) |
| `scripts/09_run_batches.py` | Multi-batch runs for the full corpus, gold dev/test and replicates: `build`, `submit`, `status`, `fetch` (with retry file), `export` (labels.csv, duplicate propagation), `combine` (majority across runs) | done; used on the real API for the gold dev and test runs (2026-12-08). Full corpus and `combine` not yet run |
| Tier 1 automatic-check script for the contingency (§10.3) |  | to build |

Cleaned outputs in `data/clean/` are git-ignored by the `*.csv` rule:

| File | Rows | What it is |
|------------------------|------------------------|------------------------|
| `reddit_comments_clean.csv` | 85,629 | Kept comments, with cleaned text, conversational context, and soft-issue flags |
| `reddit_posts.csv` | 342 | One row per thread: title, subreddit, coverage ratio, selection basis |
| `reddit_dropped_log.csv` | 6,589 | Every removed row, with its `drop_reason` (for the methods section) |

------------------------------------------------------------------------

## 1. Scope change: Bluesky is out

The analysis uses Reddit data only. `data/raw/all_retrieved.csv` (the Bluesky collection) is not cleaned, annotated or analysed. Consequences for the research questions in the README:

- **RQ2 loses its platform comparison.** "Do attitudes differ across platforms (Reddit vs. Bluesky)" is dropped. The comparison across community types (technical, general-interest, local, political) stays.
- **The Bluesky time-series role disappears.** The README planned Reddit for 2020 to 2023 and Bluesky as the comparison for recent years. Now only Reddit remains, and it is thin before 2024 (see §2).
- **RQ1 (volume over time) is still not answerable** from this file, and Bluesky can no longer fill the gap. This needs a team decision (§12).
- **No Bluesky cleaning script is needed.** Earlier text about a shared schema for `bind_rows()` with a Bluesky table no longer applies.
- **The README has been updated** to match (Reddit only, thread-based corpus, Haiku, status of the feasibility checks). Its data-collection wording still needs the team's check (§12).

## 2. What the raw data actually is

- **Reddit only.** There are 92,218 comments from 342 threads in 93 subreddits.
- **The sample is thread-based, not keyword-based.** The comments are every reply in threads *about* data centers. Only 18% of kept comments contain a data-center keyword themselves. This is a deliberate change from the README's plan to collect every matching post, so the report has to say so:
  - **RQ1 (volume over time) cannot be answered from this file.** Comment counts per month mostly show which threads were picked.
  - **RQ2 to RQ4 (stance, reasons, framing) work well** on thread-based data, as long as each reply is coded *together with its context* (see §5).
- **The data is heavily recent.** 2026 has 50,052 kept rows and 2025 has 26,668, against fewer than 1,000 a year in 2020 to 2022. r/technology alone is 37% of the data. Trend models need weights or a stratified analysis, otherwise "change over time" is really change in which threads were sampled. With Bluesky gone, there is no second source for the early years.
- **Two deliveries are merged.** `source_scope_status` separates threads that were screened as US-relevant (`previous_us_selected_delivery`) from the 55 user-supplied threads that were *not* US-screened. Seven threads appear under both labels; the posts table collapses them.
- **Authors are hashed.** You cannot detect bots by name (for example "AutoModerator"), so bot detection works from text patterns and author behavior instead.

## 3. Cleaning steps (what the script does and why)

The script follows one rule: **drop** only rows that carry no usable opinion text, and **flag** everything that is a judgment call, so the team can decide later and the decision can be reversed.

### Hard filters (rows dropped and logged)

| Order | Reason | n | Rationale |
|------------------|------------------|------------------|------------------|
| 1 | `before_study_window_2020` | 1,919 | All from one 2018 r/todayilearned thread; the study period is 2020 onward |
| 2 | `deleted_or_removed` | 3,758 | `[deleted]`, `[removed]`, `[ Removed by Reddit ]`: no text left |
| 3 | `mass_deleted_redact` | 192 | Text overwritten by deletion tools such as Redact.dev (boilerplate or random words) |
| 4 | `empty_or_media_only` | 376 | Only a GIF embed, or nothing left after stripping markup |
| 5 | `exact_double_post` | 177 | Same author, same text, same thread; the earliest copy is kept |
| 6 | `bot_or_moderator` | 167 | Comments with `distinguished == "moderator"`, known bot or moderator boilerplate, and hashed authors whose comments are at least 80% boilerplate |

Each row gets the *first* reason that applies, so the counts add up exactly: 92,218 = 85,629 + 6,589. The script checks this with `stopifnot()`.

### Type and structure fixes

- Timestamps are parsed as UTC `POSIXct`, with `month` and `year` derived from them. `edited` is a mix of `"False"` and Unix epochs, so it is split into `is_edited` and `edited_at`.
- `"True"`/`"False"` strings become logicals, and numeric fields become integers.
- Columns that carry no information are dropped: constants (`depth_semantics`, `parent_id_status`), `body_html`, and `imported_at` (100% empty).
- Columns are renamed to a simpler schema (`doc_id`, `platform`, `community`, `thread_id`, `created_at`, `text_clean`).

### Text normalization

The raw text stays untouched in `body_raw`. On top of it the script:

- decodes HTML entities and zero-width spaces, and strips Markdown: `[text](url)` becomes the link text, and bold, italics, headings, spoilers, superscripts and escapes are removed.
- replaces URLs with `(link: domain.com)`. This saves tokens and keeps the source signal.
- **splits quoted lines (`> ...`) into `quoted_text`**, separate from the commenter's own words in `own_text`. A user quoting a pro-data-center article in order to rebut it is a common pattern, and coding the quote as the commenter's stance would invert the label.

### Context columns (built for the LLM step)

- `context_parent` holds the post title for top-level comments, or the parent comment's text for replies. All parents were found. A parent that was deleted shows up as `[deleted]`.
- `community_type` is a draft 8-level typology: local, technical, tech_ai_news, political_legal, finance_investing, energy_climate, news, general_interest. `community_group` collapses it to 4 levels: local, technical, political, general. This drives the community comparison in RQ2. **The team should review this mapping.** The script stops if it meets a subreddit that is not mapped.

### Soft flags (kept, but marked)

| Flag | n | Suggested use |
|------------------------|------------------------|------------------------|
| `is_very_short` (\<3 words) | 2,840 | Currently excluded from LLM coding ("Lol", "Source?"); the team can decide to code them with parent context instead |
| `likely_non_english` | 55 | Exclude. Heuristic: share of Latin letters plus English function words; uses `cld2` automatically if installed |
| `is_dup_text` / `dup_group_id` / `is_canonical_dup` | 72 | Copy-pasted text: annotate only the canonical row, then copy its label to the rest of the group |
| `has_quote` | 2,263 | Tell the LLM which text is quoted |
| `mentions_dc`, `mentions_ai` | 15,770 / 7,906 | Descriptive, and used for stratification. **Not a relevance filter** (see §4) |
| `author_missing` | 3,051 | Fine for text analysis; matters only for author-level statistics |

Rows eligible for annotation are canonical, not very short, not media-only and not likely non-English: **82,693 comments**.

**Known residual noise:** some text that Redact overwrote with random words *without* its boilerplate footer is still in the data. A few are caught by the non-English flag; the LLM relevance label will catch the rest.

## 4. LLM annotation comes after cleaning, with three caveats

Cleaning first is right for four reasons:

1.  **Cost and effort:** don't pay to code 6,589 deleted, bot or empty rows, or the same copypasta many times.
2.  **Stable units:** labels join back on `doc_id`, and the drop log proves what was excluded.
3.  **Better input:** the LLM sees the Markdown-free `own_text`, with the quote and parent separated. Raw `body` would hide who is saying what.
4.  **Sampling:** the gold set and any subsample are drawn from the *cleaned* population, so the sample frame matches the analysis frame.

The caveats:

- **Relevance is an annotation task, not a cleaning filter.** Do not drop the 82% of comments without a keyword. A reply like "They'll just pass the electricity cost to us" in a data-center thread is on-topic. Keep that judgment for the LLM, which sees the context. The pilot found about a third of comments off-topic (§6), which this step removes.
- **The pipeline is iterative, not strictly linear.** Cleaning, then a pilot annotation, will reveal new junk categories (for example new bot templates or spam). Add those to the script's regexes and re-run. The script is deterministic and fast, so this is cheap.
- **There is a post-annotation cleaning step.** Validate the JSON, re-run failed or refused rows, copy labels to duplicate groups, and filter to relevant comments *before* the RQ2 to RQ4 analysis.

## 5. Annotation design

### Unit of analysis and input format

The unit is one comment. Each request contains the codebook as a cached system prompt, then:

```         
Thread: {post_title} (r/{community}, {YYYY-MM})
Replying to: {context_parent}                 # truncated to 800 chars
Quoted (NOT the commenter's own words): {quoted_text}    # only if present
Comment: {own_text}
```

### Codebook and output schema

These fields are defined in `annotation/annotation_schema.json`. The definitions, decision rules and worked examples are in `annotation/codebook_system_prompt.md` (version 2.0, the final codebook), which is also the system prompt; how it was built from the other codebook texts is in [codebook_reconciliation.md](codebook_reconciliation.md).

| Field | Type | Values |
|------------------------|------------------------|------------------------|
| `relevant` | enum | `about_data_centers`, `related_context` (for example electricity prices in a data-center thread), `off_topic` |
| `stance` | enum | `favorable`, `unfavorable`, `neutral_mixed`, `none` (**only** for off-topic comments, or a bare link with a data-center title; every on-topic or related-context comment gets one of the other three) |
| `reasons` | multi-label | energy_prices, grid_reliability, water, noise, land_use, jobs, taxes_revenue, tax_incentives, climate, ai_link, corporate_power, economic_competitiveness, other (13; `economic_competitiveness` is new in versions 1.1 and 2.0, and `other` is a closed list in 2.0) |
| `framing` | enum | `local_specific_facility`, `regional_state`, `national_abstract`, `unclear` (**only** for off-topic comments; an on-topic comment with no identifiable scale gets `national_abstract`) |
| `awareness` | enum | `asks_what_dc_is`, `explains_concept`, `assumes_familiarity`, `none_apparent` (off-topic, or only a bare reference, denial or link; other on-topic comments default to `assumes_familiarity`) |
| `mentions_ai` | bool | Compare with the regex flag as a check |
| `confidence` | enum | `low`, `medium`, `high`; used for robustness checks |

### Model and API settings

- **Model:** Claude Haiku 5.5. Price is no longer the deciding factor at this scale (§8), so its quality on the gold set is what the human evaluation has to show.
- **Mode:** Message Batches API (50% discount, results typically within an hour) with prompt caching on the codebook, which repeats in every request. Use the 1-hour cache lifetime, as the batch documentation recommends.
- **Structured output:** responses are constrained to the JSON schema. The pilot returned 500 of 500 valid outputs.
- **Effort:** the pilot used `low`, which is a deliberate cost choice and **not Haiku's default (`medium`)**. Thinking was left at its default (adaptive, on), but at low effort it is rarely used: the median reply was 76 output tokens, against about 62 for a bare JSON label, and a few replies used far more (the maximum was 647). Test `medium` too on the dev gold set, since thinking tokens are the main cost risk (§8). Which Haiku setting is used is therefore also undecided until the gold set (§11.9).
- **Reliability:** log the model ID, effort and prompt version for every row. Check `stop_reason` and re-run refused, errored or malformed rows. Store raw responses as well as parsed labels.
- **Data handling:** requests send Reddit comment text to Anthropic. Batch results are kept for 29 days, and batches aren't eligible for zero data retention.

## 6. Pilot results (500 comments, Haiku 5.5, 1-hour cache, effort low)

Measured with `scripts/05_pilot_batch.py analyze`. The pilot is a stratified sample, so the label shares are **not** population estimates.

| Measure | Result |
|------------------------------------|------------------------------------|
| Requests succeeded | 500 / 500 |
| Cache: share of total prompt read from cache | 94.2% (about 99.8% of the shared codebook prefix) |
| Requests with a cache read / that wrote to cache | 499 / 1 |
| Hit rate by quarter of the batch | 94.4%, 94.5%, 94.4%, 93.5% |
| Cached prefix size (the codebook) | 3,063 tokens (my estimate was 2,000) |
| Uncached comment + context tokens per request | about 182 |
| Mean output tokens per request | 94 (max 647) |
| Schema-valid JSON | 500 / 500 |
| Stop reasons | all `end_turn` |
| Pilot cost (batch, with the confirmed Haiku prices) | about \$0.024 computed; **the Anthropic console shows \$0.02** (it rounds to the cent), so the two agree |
| Labels: relevant | 224 about data centers, 92 related context, 184 off-topic |
| Labels: stance | 200 none, 154 neutral or mixed, 102 unfavorable, 44 favorable |

- **Batch beats the standard API by a wide margin.** The hit rate is far above the break-even point of about 84% for this prompt, so caching in batches works.
- **My earlier token estimates were low** (a 3.5-characters-per-token heuristic). The cost model in §8 uses the measured numbers.
- **Haiku 5.5 cache prices are confirmed** on Anthropic's pricing page (checked 2026-11-24): cache reads \$0.01/MTok (10% of input), 1-hour cache writes \$0.20/MTok (2×), and these multipliers stack with the batch discount. An earlier version of this plan assumed a 5% read price, which understated costs slightly; all figures here use the confirmed 10%.
- **Not verified at all:** the correctness of the labels. That is what the gold set is for.

### Run-to-run agreement (the pilot run twice)

The same 500 requests (byte-identical: same comments, codebook, model, effort and cache setting) were submitted a second time as a separate batch. Haiku 5.5 doesn't accept non-default sampling settings, so the runs differ only through its default randomness. The second run cost about \$0.024 and had the same cache hit rate (94.2%), 500 of 500 valid outputs and a mean of 91 output tokens. Compared with `python3 scripts/10_compare_runs.py data/pilot data/pilot_r2`, over all 500 comments:

| Field | Identical in both runs | 95% interval | Krippendorff's α |
|---|---|---|---|
| `relevant` | 95.4% | 93.2–96.9% | 0.927 |
| `stance` | 93.4% | 90.9–95.3% | 0.905 |
| `framing` | 93.2% | 90.6–95.1% | 0.896 |
| `awareness` | 93.4% | 90.9–95.3% | 0.880 |
| `mentions_ai` | 99.2% | 98.0–99.7% | 0.946 |
| `confidence` | 89.4% | 86.4–91.8% | 0.822 |
| **All 4 core fields identical** | **84.8%** | 81.4–87.7% | n/a |
| Whole set of `reasons` identical | 86.8% | 83.6–89.5% | n/a |

- **Individual reason flags** agree 98–100% of the time, except `reason_other` (92.4%, α 0.68, the weakest field). Most of the 12 flags are rare, so high agreement partly reflects both runs mostly saying "not present".
- **76 of 500 comments (15%)** got a different label on at least one core field. Applied to the full corpus, that is roughly 12,500 comments (between about 10,000 and 15,000 given the interval); it is an extrapolation from a stratified sample, not a measurement of the corpus.
- **By the usual rule of thumb** (α of 0.80 or more reliable, 0.67 to 0.80 tentative, written for human coders) every core field passes. This is reliability only. It cannot show whether a label is right, because an error the model makes every time looks like agreement.
- **Where the disagreements are:** these are the boundaries the codebook leaves fuzzy, and the same ones human coders are likely to split on.
  - `stance`: 20 of 33 flips are between `neutral_mixed` and `none`.
  - `awareness`: 26 of 33 are between `none_apparent` and `assumes_familiarity`.
  - `framing`: mostly `unclear` against a specific scale (national or local).
  - `relevant`: mostly `related_context` against `off_topic`, and against `about_data_centers`.
  - Short reactive comments (for example "^ omfg so much this! ^") flip across several fields at once.
- **Overall shares barely moved** between the runs. The unfavorable count was 102 and 105, and the `none` stance count was 200 and 200. Random flips largely cancel in totals, so aggregate shares are far more stable than individual labels. Comparisons within small groups (one community in one year) and any analysis of single labels are more exposed.
- **`confidence` is the least stable field** (89.4%). Of the 114 comments labeled `high` in both runs, 99.1% had identical core labels. That is reassuring but partly circular, because it selects on consistency, and it covers only about a quarter of the comments. Restricting analyses to high-confidence labels trades much of the data for less noise, and the confidence field itself is noisy.
- **Implications:** (1) tighten the codebook rules on the boundaries above (§7 step 1); (2) the 3-run contingency (§10) would flag roughly 15% of comments as `unstable`; (3) a single run is a reasonable default if the gold set measures accuracy, but reliability should still be reported (§10.8).

## 7. Roadmap from here

### Step 1: Revise the codebook (team)

- Read about 50 pilot labels in `data/pilot/results.jsonl` against the comments in `pilot_sample.csv`, and note where the model's reading differs from yours.
- The codebook is now **version 2.0** (see [codebook_reconciliation.md](codebook_reconciliation.md)). Read the pilot labels and the revised rules against each other, change `annotation/codebook_system_prompt.md` if something is wrong, and re-run both pilots on the version you freeze. Note that version 2.0 changes what `none` and `unclear` mean (they are now for off-topic comments only).
- Decide the open rules: whether very short comments are annotated; how to code criticism of a company that doesn't oppose the data center itself; where "related context" ends and "about data centers" begins.
- **Use the pilot's disagreements as the agenda.** The two pilot runs disagree on a core field for 76 comments. Those are the comments where the codebook is ambiguous enough that the model itself wavers. `python3 scripts/10_compare_runs.py data/pilot data/pilot_r2 --examples 76` lists them. The boundaries to settle first (§6): `neutral_mixed` against `none` for stance, `none_apparent` against `assumes_familiarity` for awareness, when `framing` is `unclear`, `related_context` against `off_topic`, and what counts as `reason_other`. The MiMo pilots (§11.8) disagree with Haiku on the same boundaries but far more widely (over half of comments differ on at least one core field), so comment-by-comment review of those disagreements is not practical; use them to see which categories are least stable rather than as a to-do list.

### Step 2: Human gold set (all three team members)

**Built:** run with `Rscript scripts/06_build_gold_set.R`. It writes to `data/gold/` (git-ignored). Instructions for the coders are in [`annotation/gold_coding_instructions.md`](../annotation/gold_coding_instructions.md).

- **Sample:** 400 comments from the annotation-eligible pool **minus the 500 pilot comments** (the pilot is read while revising the codebook, so excluding it keeps the held-out evaluation clean), in 26 strata of period × `community_group` × `mentions_dc`. The allocation is proportional to the square root of stratum size, with a floor of 8 per stratum where available, so early years and small community types are oversampled (75 comments from 2020–23 and 72 from 2024, against 106 from 2025 and 147 from 2026). Every comment carries a weight (stratum size divided by stratum sample), so accuracy can be re-weighted to the whole corpus. Report weighted and unweighted accuracy: a few strata carry large weights (up to about 830), so weighted estimates are noisy.

- **Split:** 150 `dev` comments for prompt tuning and 250 `test` comments held out, stratified, recorded in `gold_master.csv`. Coders don't see the split.

- **Coding sheets, split between the coders:** one CSV per coder (`coding_sheet_ts.csv`, `_cm`, `_gk`) with **that coder's own comments only**: 134, 133 and 133 comments, in random order. The comments are dealt out in turn after sorting by dev/test split and stratum, so every coder gets the same mix of periods (about 25 comments from 2020 to 2023, 24 from 2024, 35 from 2025, 49 from 2026) and the same split (50 `dev` and 83 or 84 `test` comments). Coders see exactly what the model sees (thread title, month, subreddit, parent text truncated to 800 characters, quote, comment) and no model labels. Reasons are 13 separate 1/blank columns, and a `seconds_spent` column lets coders time themselves.

- **Practice sheet:** 30 pilot comments (never in the gold set), coded by **all three** before the real coding. This is the only time three people code the same comments, so it is the only agreement figure the split design gives.

- **Consequences of the split.** It cuts the human time from about 55 team hours to about 25 (§9), and it changes what the gold set can tell us:
  - **No inter-annotator agreement on the gold set.** Krippendorff's α, the 2-of-3 majority rule and the adjudication meeting need comments coded by several people, so they no longer apply. Each comment has one human label, which is that coder's reading.
  - **Coder differences become noise in the accuracy figures.** If one coder is stricter or looser than another, the model's accuracy on that coder's comments is affected, and we cannot separate the two. The assignment is balanced across strata and across dev/test (each coder has 50 dev comments), so these differences are spread evenly instead of piling up in one place. The calibration round and the merge script's checks reduce them but cannot remove them.
  - **No measured human ceiling.** Without agreement among coders on the gold comments, we cannot say how well a model "should" do; the practice round (30 comments) gives only a rough figure.
  - **Recommended safeguard:** a shared overlap. `Rscript scripts/06_build_gold_set.R --overlap 30` gives 30 of the 400 comments to all three coders (about 20 more comments each, about 1 hour more per coder). That yields a real agreement figure on gold-set comments and a majority label for those 30. The real sheets were built **without** an overlap, as requested; adding one means rebuilding them before coding starts.

- **Merge and agreement (built):** after coding, run

  ``` bash
  Rscript scripts/07_merge_gold.R
  ```

  It reads `coding_sheet_<initials>_done.csv`, writes `validation_issues.csv` (missing, misspelled and inconsistent values; common spellings such as "Off Topic" or "Yes" are normalized; and on-topic comments coded `stance = none` or `framing = unclear`), `agreement_by_field.csv` (Krippendorff's α, nominal, plus % agreement, for comments coded by two or more people), `adjudication_sheet.csv` (shared comments with no majority on a core field) and `gold_final.csv`. With the split design every comment has one coder, so `gold_final.csv` is simply the coders' labels (plus the weights and split), and the agreement and adjudication outputs are empty. Run `Rscript scripts/07_merge_gold.R --practice` for the agreement on the practice round. If comments are shared (an overlap, or the old design where everyone codes everything), fill in the `final_*` columns of the adjudication sheet for the comments with no majority, save it as `adjudication_done.csv`, and re-run: the overrides are applied automatically. The α code reproduces Krippendorff's published reference example (0.743).

### Step 3: Tune Haiku on the 150 dev comments

- Run them as a batch, score against the gold labels (precision, recall, F1 per field), and iterate on the prompt until the scores plateau.

- Compare effort `low` and `medium`.

- Score once on the 250 held-out comments. That number goes in the report.

- **Run and score (built):**

  ``` bash
  python3 scripts/09_run_batches.py build --input data/gold/gold_master.csv --split dev --run-dir data/runs/gold_dev_v1
  ```

  then `submit`, `status --wait`, `fetch` and `export` with the same `--run-dir`, then

  ``` bash
  Rscript scripts/08_score_model.R --labels data/runs/gold_dev_v1/labels.csv --split dev
  ```

  Scores go to `data/gold/scores/`, next to the human α for comparison. Every scoring is logged in `scores_log.csv`, and the script warns if the `test` split is scored more than once. Use a new `--run-dir` (and a new codebook file via `--prompt-file`) for each prompt version.


### Step 3 results (2026-12-08)

All runs use the frozen gold set (`data/gold/gold_final.csv`) and are stored in `data/runs/`; scores, per-class metrics and confusion matrices are in `data/gold/scores/`, and every scoring is logged in `scores_log.csv`. Accuracy is unweighted; "weighted" re-weights to the corpus (§7 step 2). With 150 dev comments a difference of 1 to 3 comments (up to about 2 points) is within run-to-run noise.

**Effort level (Haiku, codebook v2.0, 150 dev comments).** Accuracy (macro-F1):

| Field | `low` | `medium` |
|---|---|---|
| relevant | 0.820 (0.661) | 0.840 (0.709) |
| stance | 0.713 (0.702) | 0.740 (0.739) |
| framing | 0.707 (0.674) | 0.747 (0.693) |
| awareness | 0.780 (0.750) | 0.793 (0.756) |
| reasons, micro-F1 | 0.690 | 0.729 |

`medium` is slightly better on almost every field, so it is the chosen effort. It costs more: 476 against 206 output tokens per comment. Under v2.0 even `low` writes far more than in the v0 pilot (76 tokens), so the §8 estimate is too low for both settings.

**Prompt tuning (Haiku `medium`, 150 dev comments).** The main error under v2.0 was comments the coders marked `off_topic` labelled `related_context` (9), which cascades into stance `none` labelled `neutral_mixed` (11). Only wording was changed, never a rule, so the gold labels stay valid:

- **v2.1** defined "discusses a connected issue" (the comment's own words must name the issue). It cut the target error from 9 to 5 but over-corrected: short replies about the project itself were now labelled `off_topic` (0 to 7), against rule 2 ("Good." under a cancellation is on-topic).
- **v2.2** applies the on-topic test first and limits the v2.1 wording to comments that fail it. Target error 4, the over-correction undone (1).

| Field | v2.0 | v2.1 | v2.2 |
|---|---|---|---|
| relevant | 0.840 | 0.833 | **0.866** |
| stance | **0.740** | 0.733 | 0.720 |
| framing | 0.746 | 0.740 | **0.780** |
| awareness | **0.793** | 0.780 | 0.786 |
| reasons, micro-F1 | **0.728** | 0.717 | 0.723 |

The stance dip in v2.2 is in `neutral_mixed` against favorable and unfavorable, which v2.2 does not touch; it is read as noise. All new examples in v2.1 and v2.2 are invented and checked not to occur in any of the 400 gold comments. Some `off_topic` against `related_context` disagreements are cases where the coders arguably departed from rule 2 as written; they were left in the gold set. If the team corrects them, it goes through `gold_corrections.csv`, dev comments only, and is disclosed (the corrections would be prompted by model disagreements).

**MiMo setting (codebook v2.2, 150 dev comments), applying the §11.9 criterion.** Accuracy:

| Field | Haiku `medium` | MiMo, thinking on | MiMo, thinking off |
|---|---|---|---|
| relevant | **0.866** | 0.833 | 0.793 |
| stance | 0.720 | **0.733** | 0.666 |
| framing | **0.780** | 0.753 | 0.653 |
| awareness | 0.786 | **0.820** | 0.773 |
| reasons, micro-F1 | **0.723** | 0.693 | 0.712 |

Thinking off is worse on every core field, so **MiMo runs with thinking on**. MiMo's prompt also lists the output keys and allowed values (Haiku's output is schema-constrained instead); report this with any comparison.

**Held-out test scores (250 comments; each model scored once).** These are the numbers for the report. Accuracy (weighted / macro-F1):

| Field | Haiku v2.2 `medium` | MiMo v2.2, thinking on |
|---|---|---|
| relevant | 0.856 (0.775 / 0.724) | 0.852 (0.801 / 0.709) |
| stance | 0.760 (0.720 / 0.762) | 0.764 (0.738 / 0.765) |
| framing | 0.780 (0.701 / 0.749) | 0.740 (0.689 / 0.707) |
| awareness | 0.728 (0.682 / 0.529) | 0.776 (0.753 / 0.569) |
| mentions_ai | 0.964 | 0.960 |
| reasons, micro-F1 | 0.656 | 0.679 |
| confidence, Cohen's κ | 0.19 | 0.09 |

- 95% intervals are about ±4 to ±6 points, so the two models are level on relevance and stance.
- Haiku's test scores match its dev scores, so tuning on dev did not over-fit.
- Weighted accuracy is 5 to 8 points below unweighted for Haiku on every core field: errors fall more in the large 2025–26 strata. Report both.
- **Awareness is weak for both models** (macro-F1 under 0.57): `assumes_familiarity` against `none_apparent` and against `explains_concept`. Report RQ1 awareness results with this caveat, or collapse the categories.
- **Weak reasons:** `economic_competitiveness` is never detected by either model (0 of 7). `land_use`, `corporate_power`, `ai_link` and the two tax reasons have F1 under about 0.75 for at least one model, several on 3 to 8 test cases. `water`, `energy_prices`, `noise` and `jobs` are reliable.
- **Don't filter on `confidence`.** It barely tracks the coders for either model. *(Revisited in step 4b: this κ measures agreement with the coders' own confidence, not calibration; Haiku's `high` stance labels are 94% correct.)*
- **Model agreement flags reliable labels.** Where Haiku and MiMo agree on stance (205 of 250), they match the coders 84% of the time; where they disagree (45), each model is right only about 40% of the time. For relevance: 91% on the 223 agreements, 41 to 44% on the 27 disagreements. Use "both models agree" for the robustness checks in step 5, not `confidence`. *(Extended to three models in step 4b.)*
- `scores_log.csv` warns that the test split was scored twice; that is one scoring per model.

**Cost of these runs:** about \$0.21 in total (Haiku about \$0.13 in batch, MiMo about \$0.08 real-time).

### Step 4: Full-corpus run

- **Settings (frozen 2026-12-08):** `--prompt-file annotation/codebook_system_prompt_v2_2.md --effort medium`. Measured on the gold runs: about 500 output tokens per comment and 97% of the prompt cached, so **expect about \$14**, not the \$4.1 of §8. Most batches end within an hour; with 4 batches of about 22,000 requests plan on a few hours, 24 hours at most (expired requests go to the retry file). Submit early in the day.
- **Done 2026-12-09** (`data/runs/full_r1`). Submitted as **9 batches**, not 4: v2.2 requests are about 21 KB each, 1.7 GB in total, at 200 MB per file. Prompt sha `b34a320e579828b8`, the same as the test scoring.
  - **Time:** about 16 minutes from submit until all 9 batches ended (13:38 to 13:55 UTC), plus a one-request retry batch.
  - **Result:** no request errored or expired. 3 were refused by the model (`stop_reason: refusal`); one succeeded on retry, and **`ornztyb` and `p0c0p4i` were refused twice and left unlabelled** (blank rows). 42 duplicate-text comments got their group's label (`label_source = copied_from:…`). `labels.csv` has 82,735 rows, 82,733 with labels.
  - **Cost:** **\$14.44** measured (`05_pilot_batch.py analyze`), with 97.4% of the prompt cached and a mean of 521 output tokens per comment (maximum 1,800, below the 2,048 cap, so nothing was truncated). The script's own pre-submit estimate (\$6.6) used outdated output lengths.
  - **Raw label shares (unweighted, not corrected for model error):** relevant 51% about data centers, 11% related context, 38% off-topic; stance 26% unfavorable, 26% neutral or mixed, 9% favorable, 38% `none`. The test confusion matrix shows `neutral_mixed` traded with both sides, so correct these shares before reporting (step 5).
  - The 400 gold comments are in this run too, so they have model labels as well as human ones. Decide which to use for them in the analysis.
- **MiMo full run done 2026-12-09** (`data/runs/mimo_full_r1`). Frozen v2.2, thinking on, `max_completion_tokens` 2,048; prompt sha `d3071e1a42c2896f`, the same as the MiMo test scoring.
  - **Batch test first** (`data/runs/mimo_dev_v2_2_think_batch`, 150 dev comments): all valid, 88% of the prompt cached, and dev scores within run-to-run noise of the real-time run (relevant 0.820 vs 0.833, stance 0.753 vs 0.733, framing 0.733 vs 0.753, awareness 0.773 vs 0.820, reasons micro-F1 0.690 vs 0.657). The two runs give the same label on 90 to 95% of comments per field. Submitted 13:27 UTC; it sat in `validating` until MiMo's off-peak window, which in practice opened about 17:00 UTC (01:00 Singapore time).
  - **Full run:** 18 batches of at most 100 MB (the script's default; the API limit is 128 MB), submitted about 18:45 UTC inside the off-peak window. All 18 ended by about 20:50 UTC.
  - **Failures and retries:** the first pass left 1,892 requests without a valid label: 1,274 hit the token cap (thinking used it up), 439 were refused by MiMo's content filter ("considered high risk"), 51 got server or 400 errors, and the rest returned unparseable output. Two retry batches, with `max_completion_tokens` raised to 4,096 by editing `retry_requests.jsonl`, brought this down to **53 unlabelled comments (51 content-filter refusals, 2 invalid)**. The filter is not deterministic: most refused comments passed on a retry. The 53 keep their Haiku labels but have no agreement flag. 222 replies needed the adapter's repair (unquoted label words, `mentions_ai` as a string).
  - **Cost:** about **\$6.5** in total (`11_run_mimo.py report`: \$6.19 for the replies kept, plus the failed first attempts and retries). 97.5% of the prompt cached; mean output 437 tokens per comment including thinking. Check against the console's usage page (Inference Type: Batch Inference).
  - **Agreement with Haiku** (82,601 comments labelled by both): relevant 83.5%, stance 76.7%, framing 76.3%, awareness 76.7%; **all four core fields 59.0%** (62.4% on the test set).
  - **Raw label shares differ:** MiMo labels 61% about data centers (Haiku 51%), 10% related context (11%), 29% off-topic (38%); stance 31% unfavorable (26%), 30% neutral or mixed (26%), 10% favorable (9%). The two models scored about the same on relevant in the test set, so neither model's raw shares should be reported as they are; use the agreement flag and a correction based on the gold set (step 5).

- `09_run_batches.py build --run-dir data/runs/full_r1` splits the 82,693 requests into **4 batch files of at most 200 MB** (22,336 + 22,338 + 22,425 + 15,594 requests; 705 MB in total) against the API limit of 256 MB per batch. Use `--n-batches 5` for smaller batches.
- `submit` sends all the batch files in one go, so the 1-hour cache stays warm across them, and records each batch ID immediately, so a crash mid-way can be resumed.
- `fetch` merges all batches, checks every output against the schema, and writes `retry_requests.jsonl` for errored, expired or malformed rows; `submit --retry` sends them as one more batch, and the next `fetch` merges them in.
- `export --propagate-dups` writes `labels.csv` and copies each label to the duplicate-text comments in its group (42 comments). Join `labels.csv` to the cleaned data on `doc_id`.
- `python3 scripts/05_pilot_batch.py --dir data/runs/full_r1 analyze` reports cache use and cost for the full run.

### Step 4b: Two more labelers and the four-model comparison (2026-12-11)

Two further full-corpus runs on frozen v2.2, scored against the gold set and compared with Haiku and MiMo. All figures below use each model's **full-run labels** (the 400 gold comments are in every full run), so the four models are scored on identical footing. Because of this, Haiku's and MiMo's test numbers differ slightly from the separate test runs in step 3 (Haiku relevant 0.880 here vs 0.856 there): a model agrees with its own repeat run on all four core fields for only 74 to 79% of the gold comments.

**The runs.**
- **Muse Ember 1.1** (`data/runs/ember_full_r1`, `scripts/15_run_muse_ember.py`). Reasoning effort `medium`, chosen over `low` on the 150 dev comments (`ember_dev_v2_2`, `ember_dev_v2_2_medium`); test scored once (`ember_test_final`). Real-time, free window. The first pass crashed on an uncaught read timeout at 46,494 results and was resumed; 54 requests that ran out of tokens were re-sent with `max_completion_tokens` 8,192 (logged in `run_meta.json`). **5 comments left unlabelled** (Meta content filter); 33 replies needed the adapter's repair. Median output 1,217 tokens including reasoning.
- **Nemotron 3.5 Bolt E4B** (`data/runs/full_bolt_e4b_v2_2`), BF16 GGUF on local llama.cpp (build b13075), thinking on, 32 parallel slots on an RTX 4090; about 20 hours of generation. **All 82,735 labelled**, no truncation in the server log, no repairs. Median output 891 tokens. **No dev tuning and no separate test run**: its gold scores come from the full run.
- **Provenance (fixed 2026-12-11):** the run directory was moved from `data/` to `data/runs/full_bolt_e4b_v2_2`, where the scripts and `server.log` expect it, and `batch_meta.json` now names the Bolt model instead of `mimo-v2.6-flash`. The request bodies in `requests_*.jsonl` still say `mimo-v2.6-flash`: that is what was sent (llama.cpp ignores the field), so they are left unedited; `run_meta.json` records the change.

**Accuracy on the 250 held-out comments** (accuracy; weighted accuracy / macro-F1 in brackets):

| Field | Haiku | MiMo | Ember | Bolt |
|---|---|---|---|---|
| relevant | 0.880 (0.796 / 0.768) | 0.848 (0.780 / 0.728) | 0.856 (0.784 / 0.735) | **0.788** (0.740 / 0.577) |
| stance | 0.780 (0.731 / 0.781) | 0.788 (0.749 / 0.782) | 0.788 (0.742 / 0.792) | **0.652** (0.625 / 0.611) |
| framing | 0.768 (0.678 / 0.737) | 0.732 (0.649 / 0.699) | 0.756 (0.662 / 0.731) | **0.600** (0.569 / 0.573) |
| awareness | 0.752 (0.702 / 0.552) | 0.736 (0.698 / 0.536) | 0.764 (0.712 / 0.560) | 0.700 (0.671 / 0.497) |
| mentions_ai | 0.976 | 0.960 | 0.968 | 0.964 |
| all four core fields | 0.552 | 0.568 | 0.584 | 0.400 |
| reasons, micro-F1 | 0.665 | 0.650 | 0.683 | 0.586 |

- **Haiku, MiMo and Ember are level.** Paired bootstrap 95% intervals for the difference from Haiku include zero on every core field for MiMo and Ember.
- **Bolt is significantly worse** on relevance (−0.09, CI −0.14 to −0.05), stance (−0.13, −0.19 to −0.07) and framing (−0.17, −0.23 to −0.11), and its errors are **one-sided**: on the 400 gold comments it predicts `local_specific_facility` 161 times against 72 in the human labels, `favorable` F1 is 0.41, `related_context` F1 0.14. It also breaks codebook rules the other models keep (214 off-topic comments with reasons; 1,173 `related_context` comments labelled `unfavorable` rather than `neutral_mixed`), and its `confidence` is degenerate (79,370 `high`, 1 `medium`).
- **No model ever detects `asks_what_dc_is`** (0 of 4 gold cases); `economic_competitiveness` stays undetected.

**Agreement across the full corpus** (82,675 comments labelled by all four). Pairwise agreement on all four core fields: Haiku–MiMo 59.0%, Haiku–Ember 64.2%, MiMo–Ember 69.1%, any model with Bolt 48 to 52%. Ember sits between Haiku and MiMo (stance κ 0.72 with both). Within-model replicate agreement on the gold comments is 74 to 79%, so **the choice of model is a real source of variation beyond run-to-run noise.**

**More models do not raise accuracy; their agreement flags reliability.**
- A field-wise majority of Haiku, MiMo and Ember scores 0.790 on stance (all 400 gold) against 0.792 for Ember alone and 0.760 for Haiku; adding Bolt changes nothing. The models' errors are correlated: they fail on the same codebook boundaries, so the ceiling (about 0.80 on stance) is set by the codebook and the human coding, not by model noise.
- Unanimity is informative:

| Field | Corpus share where Haiku, MiMo, Ember agree | Shared label correct (gold) | Majority correct when they split |
|---|---|---|---|
| relevant | 78.9% | 0.92 (n=350) | 0.46 (n=48) |
| stance | 69.5% | 0.87 (n=299) | 0.56 (n=99) |
| framing | 69.7% | 0.83 (n=309) | 0.52 (n=85) |
| awareness | 72.3% | 0.83 (n=313) | 0.66 (n=86) |

  All four core fields are unanimous for 51.5% of the corpus; there the joint label is fully correct for 73.5% of gold comments, against 40.7% elsewhere.
- Bolt adds no signal: when it dissents from a three-model consensus, the consensus is still right 67 to 77% of the time.
- A field-wise majority can produce incoherent label sets (for example `framing = unclear` with an on-topic stance). Take majorities over whole label sets, or derive the dependent fields from the majority `relevant`.
- **`confidence` revisited.** Step 3 judged `confidence` by agreement with the coders' own confidence (κ 0.19), which is a different question from calibration. Against stance correctness, Haiku's `high` labels are 94% right (n=112), `medium` 71% (n=228), `low` 62% (n=60); MiMo and Ember `high` about 83%. Confidence is a usable secondary weight for Haiku; Bolt's is useless.

**Label shares against the humans** (weighted, 400 gold comments). Stance: humans 23.3% unfavorable, 7.8% favorable; Haiku, MiMo and Ember are within about 3 points, Bolt under-calls favorable (4.5%) and over-calls neutral (34.4% vs 26.8%). Framing: humans 15.1% local facility; Haiku 18.1%, MiMo 23.3%, **Ember 25.4%**, Bolt 33.4%. Ember's accuracy does not make its *shares* unbiased.

**Which research-question findings depend on the labeler** (unweighted, full corpus):

| Finding | Haiku | MiMo | Ember | Bolt | Robust? |
|---|---|---|---|---|---|
| RQ2: % unfavorable among stance-bearing comments, 2020–23 → 2024 → 2025–26 | 24 → 28 → 45 | 21 → 26 → 47 | 19 → 22 → 44 | 21 → 29 → 43 | **Yes** for the 2025–26 rise |
| RQ2: logit, 2025–26 vs 2020–23 (thread-clustered SE) | +0.96 (0.12) | +1.16 (0.13) | +1.19 (0.15) | +1.03 (0.15) | **Yes** |
| RQ2: logit, 2024 vs 2020–23 | +0.14 (0.17) | +0.19 (0.19) | +0.12 (0.21) | +0.38 (0.17) | **No**: only Bolt makes 2024 significant |
| RQ2: technical communities least unfavorable | 23% | 18% | 19% | 28% | Direction yes; 9 threads |
| RQ3: energy prices, noise, AI link go with unfavorable | yes | yes | yes | yes (favorable under-called) | Direction yes |
| RQ3: `corporate_power` prevalence 2025–26 (% of about-DC) | 7.9 | 6.7 | 12.7 | 7.7 | **No**: Ember-inflated (also `ai_link`) |
| RQ4: % unfavorable, local vs national framing | 54 vs 39 | 53 vs 40 | 50 vs 37 | 45 vs 35 | **Yes** |
| RQ4: % local-facility framing, 2025–26 | 22 | 31 | 31 | 49 | **No**: correct with the gold set |

**The design, not the labels, limits precision.** The corpus is 340 threads (median 108 comments; the 10 largest hold 24% of comments). Only 42 threads fall in 2020–23 and 51 in 2024; the political group has 11 threads, technical 9. Thread-clustered standard errors are about three times the naive ones, and the spread of the 2025–26 coefficient across labelers (about 0.23) is as large as its clustered SE. Both uncertainties have to be carried into the report.

### Step 5: Analysis (RQ2 to RQ4)

Revised 2026-12-11 in light of step 4b.

- **Labelers.** Haiku, MiMo and Ember are the labelers of record. Bolt is excluded from analysis labels (biased, adds no information to a vote) and kept as the zero-shot baseline for fine-tuning (below).
- **Unit and design.** Filter to relevant comments. Model comments as nested in threads: mixed-effects logit (or multinomial) with random intercepts for thread (and subreddit if it adds anything), or at minimum thread-clustered SEs. Never report comment-level naive SEs. Say plainly that 2020–23, political and technical estimates rest on a few dozen threads or fewer. Correct for the 2025–26 skew with weights or strata.
- **Main model.** `stance ~ period (or smooth time) + community_group + framing`, plus RQ3 models of each reason on stance and period, and RQ4 contrasts of local vs national framing and AI-linked vs not.
- **Status (2026-12-12): RQ2 stance model fitted** (`scripts/16_mixed_models.R`; results and paper recommendations in `planning-docs/mixed_models_findings.md`). Primary model: unfavorable vs not, with Student-t subreddit and thread effects, a subreddit slope on 2025–26 and a thread slope on local framing, pooled over Haiku, MiMo and Ember with Rubin's rules. 2025–26 odds ratio 2.84 (1.66–4.86), about +22 points; no 2024 change among the labelers of record (only Bolt finds one); local framing odds ratio 1.79 (1.41–2.27). Still to do: gold-set calibration (DSL or imputation), the RQ4 models.
- **Status (2026-12-13): RQ3 reasons model fitted** (`scripts/17_reasons_models.R`; results in `planning-docs/reasons_models_findings.md`). A stacked multilevel logit with reason as the outcome (12 reasons; `economic_competitiveness` descriptive only), with reason × stance, reason × period and reason × group effects, plus shared, reason × thread and reason × subreddit random intercepts, pooled over Haiku, MiMo and Ember with Rubin's rules. Opposition reasons: corporate power, tax breaks, power bills. Support reasons: tax revenue, water (as rebuttal). Jobs and noise are contested. The mix shifted from jobs and land toward power bills, grid, climate and AI. Not yet done: gold-set correction of reason prevalences, and the stance-from-one-labeler / reasons-from-another check.
- **Propagate labeler uncertainty.** Fit every main model once per labeler of record and combine the fits like multiple imputations (Rubin's rules: average the estimates, add the between-labeler variance to the within-fit variance). As the preferred correction, use the gold set through design-based supervised learning (DSL) or prediction-powered inference, with the three labelers' predictions as inputs; the gold set's known sampling weights make both valid. Report any finding that changes sign or significance by labeler (the 2024 stance step does) as not robust.
- **Shares.** Correct reported prevalences (stance, framing, reasons) with the gold-set confusion matrices, per period where the gold strata allow (only 75 gold comments in 2020–23). Framing levels need this most.
- **Robustness checks.** (a) Comments where Haiku, MiMo and Ember agree on the fields used, with the caveat that this keeps easier comments and shifts shares (unanimous comments run about 52% unfavorable in 2025–26, against 45% overall); (b) each labeler alone; (c) Haiku `high`-confidence labels. Not Bolt's confidence, and not a confidence filter as the headline.
- **Weak fields.** Collapse `awareness` (drop `asks_what_dc_is` as its own category: never detected) and drop or merge `economic_competitiveness`.
- **Evaluation section.** Precision, recall and F1 per field for each labeler against the gold set (the table above), plus agreement on the practice round only: the gold set has no overlap, so it gives no inter-annotator agreement.

### Fine-tuning a smaller model (README Step 4): now recommended

Step 4b turns this from optional into the natural machine-learning component, still to be confirmed with the instructor (§12). Zero-shot Bolt E4B shows that a small open model given the codebook is not good enough (stance 0.652 against about 0.78 for the API models), which makes the question well posed: **can fine-tuning close that gap?**

- **Base model:** Nemotron Bolt E4B, LoRA, on the local RTX 4090 (no API cost; its zero-shot run is the baseline). A DeBERTa-v3 or RoBERTa encoder with one head per field (sigmoid outputs for the 13 reasons) is the cheap second student.
- **Targets:** soft labels from Haiku, MiMo and Ember (each comment's share of votes per class), so the student learns where the teachers disagree; or hard labels from unanimous comments only as a variant.
- **Input:** the same thread title, parent comment, quote and comment the labelers saw.
- **Leakage rules:** exclude all 400 gold comments from training; split train/validation by thread.
- **Evaluation:** on the 250 held-out comments against the human labels, compared with zero-shot Bolt and with each teacher. Success means teacher-level accuracy (about 0.78 stance, 0.76 framing). The student's class probabilities can then feed the measurement-error correction in step 5.
- **Not the goal:** ranking architectures. One student per teacher is not needed for the classifier; per-labeler fits belong in the analysis stage (step 5).

## 8. Price estimate: full corpus on Claude Haiku 5.5

> **Out of date for the frozen settings (2026-12-08).** This section assumes the v0 pilot prompt at effort `low` (about 76 output tokens per comment). The frozen setting (codebook v2.2, effort `medium`) measured about 500 output tokens and a cached prefix of about 7,000 tokens on the gold runs, which puts one full run at **about \$14** (§7, step 3 results). The price basis below still applies.

Generated by [`scripts/03_cost_haiku_plan.R`](../scripts/03_cost_haiku_plan.R) from the pilot's measured usage. Prices are USD per 1M tokens.

### Price basis

| Item | Value |
|------------------------------------|------------------------------------|
| Haiku 5.5, standard | \$0.10 input, \$0.50 output |
| Haiku 5.5, batch (50% off) | \$0.05 input, \$0.25 output (the batch documentation confirms these for prompts up to 100K tokens) |
| Cache read | 10% of the input price (\$0.01/MTok standard, so \$0.005/MTok in a batch). Confirmed on the pricing page |
| Cache write, 1-hour lifetime | 2× the input price (\$0.20/MTok standard). Confirmed |
| Long prompts | Haiku 5.5 charges higher rates only for prompts over 100,000 tokens. Ours are about 3,300 tokens, so this never applies |

### Workload (82,693 eligible comments)

| Per request | Tokens | Source |
|------------------------|------------------------|------------------------|
| Codebook prefix (cached) | 3,063 | measured in the pilot |
| Comment + context (uncached) | about 189 | measured 182 in the pilot, scaled by 1.04 because the full corpus has slightly longer comments than the pilot sample |
| Output | 94 | measured in the pilot |

Retries are assumed at 3% of rows. As a check, the same method applied to the 500 pilot requests gives about \$0.024, matching the pilot's measured token usage priced at the confirmed rates.

### A. Full corpus: cache and API-mode scenarios (no thinking beyond the pilot's output)

| Scenario | Full corpus | Per 1,000 comments |
|------------------------|------------------------|------------------------|
| **Expected: batch, 1-hour cache, about 100% prefix hit (as in the pilot)** | **\$4.11** | \$0.05 |
| Batch, 1-hour cache, 90% hit | \$6.59 | \$0.08 |
| Batch, 1-hour cache, 50% hit (pessimistic) | \$17 | \$0.20 |
| Standard API, ideal caching (no batch discount) | \$8.22 | \$0.10 |
| Batch, caching off | \$16 | \$0.19 |
| Standard API, caching off (worst case) | \$32 | \$0.38 |

A cache miss in a batch with caching on pays the 2× write price, so a 50% hit rate costs about the same as no caching. The pilot's 99.8% prefix hit rate puts the expected case at the first row.

### B. Effect of thinking (batch, 1-hour cache, about 100% hit)

Thinking tokens are billed as output. This is the largest cost risk, and the reason to test `medium` effort on the gold set rather than assume it.

| Extra thinking tokens per comment | Output tokens per comment | Full corpus |
|------------------------|------------------------|------------------------|
| 0 (the pilot at `low`)            | 94                        | \$4.11      |
| 100                               | 194                       | \$6.24      |
| 300                               | 394                       | \$10        |
| 1,000                             | 1,094                     | \$25        |
| 3,000                             | 3,094                     | \$68        |

### C. The whole annotation program (expected scenario)

| Stage | Requests | Cost |
|------------------------|------------------------|------------------------|
| Pilot (done, measured) | 500 | \$0.024 |
| Prompt tuning on the gold dev set (150 comments × 5 iterations × 2 effort settings, medium effort assumed at +300 output tokens) | 1,500 | \$0.18 |
| Held-out evaluation (250 comments × 3 runs) | 750 | \$0.09 |
| Full corpus run, including about 3% retries | 82,693 | \$4.11 |
| Contingency: a second full run after a codebook change | 82,693 | \$4.11 |
| **Total (expected)** | **168,136** | **\$8.52** |

**Ceiling:** two full runs with caching off and 1,000 extra thinking tokens per comment would cost about **\$75**. A budget cap of \$25 to \$50 covers every realistic case.

### Logistics for the full run

About 8.5 KB per request, 705 MB in total (measured by building the full run). The limits are 256 MB and 100,000 requests per batch; `09_run_batches.py` writes 4 batch files of at most 200 MB by default.

### What this estimate does not cover

- **Human time** for the gold set: about 25 team hours in the typical case (§9), not included here.
- **Prices** are Anthropic's published rates as cached on 2026-11-03. Re-check the live price page before the full run.
- **Codebook growth:** a longer codebook raises the cached prefix size, and the cost scales roughly with it when the cache hit rate is low. At the pilot's hit rate the effect is small.
- **Other vendors** are costed in §11 and in [`api_pricing_docs/`](api_pricing_docs/API_pricing.md). Gemini is ruled out as too expensive.

## 9. Human time for the gold set

Generated by [`scripts/03_time_estimate_gold.R`](../scripts/03_time_estimate_gold.R) from the actual text in the built gold set. Every speed and decision time below is an **assumption** in three scenarios, not a measurement.

### What a coder reads

Each coder reads the thread title, the parent comment (up to 800 characters), any quote and the comment: **93 words on average per comment** (median 73, 90th percentile 184). The decision depends on whether the comment is off-topic (relevance forces the other fields, so it is quick) or on-topic (relevance, stance, framing, awareness, up to 12 reason flags, AI mention, confidence). The off-topic share, 37%, comes from the Haiku pilot and is a proxy.

| Assumption | Fast | Typical | Slow |
|------------------|------------------|------------------|------------------|
| Reading speed (careful reading) | 250 wpm | 200 wpm | 150 wpm |
| Decision time, on-topic comment | 25 s | 45 s | 75 s |
| Decision time, off-topic comment | 8 s | 15 s | 25 s |
| Breaks and fatigue overhead on coding time | 10% | 15% | 20% |
| Read codebook and instructions, per coder | 30 min | 45 min | 60 min |
| Calibration discussion after 30 practice comments (all coders) | 60 min | 90 min | 120 min |
| Shared comments needing group discussion (no 2-of-3 majority on a core field; only with an overlap) | 15% | 25% | 40% |
| Time per discussed comment | 2 min | 3 min | 5 min |
| Codebook revision after the gold set | 1 h | 2 h | 3 h |
| Fixing the values the merge script flags in one's own sheet | 20 min | 20 min | 20 min |

### Estimate for the planned design: 400 comments split between 3 coders, no overlap

| Scenario | Comments per coder | Seconds per comment | Coding per coder | Everything else per coder | Total per coder | **Team total** |
|---|---|---|---|---|---|---|
| Fast | 134 | 41 | 1.7 h | 3.2 h | 4.9 h | **16 h** |
| **Typical** | **134** | **62** | **2.6 h** | **5.2 h** | **7.8 h** | **25 h** |
| Slow | 134 | 94 | 4.2 h | 7.3 h | 11.5 h | **36 h** |

"Everything else" is reading the codebook, the 30-comment practice round with its calibration discussion (attended by all three), fixing flagged values in one's own sheet, and the post-gold codebook revision. With no shared comments there is no adjudication meeting. The team total includes 1.5 hours of one person merging sheets and running the merge script. Version 2.0 of the codebook is about 2.5 times longer than the pilot prompt, so reading it may take longer than the assumed 45 minutes.

### Design options (typical scenario)

| Design | Comments per coder | Per coder | Team total | Agreement measurable on the gold set? |
|---|---|---|---|---|
| **Split, no overlap (planned)** | 134 | 7.8 h | 25 h | no (practice round only) |
| Split + 30 comments coded by all three | 154 | 8.6 h | 27 h | yes, on 30 comments |
| Split + 60 comments coded by all three | 174 | 9.4 h | 30 h | yes, on 60 comments |
| Everyone codes all 400 (the earlier design) | 400 | 18.1 h | 56 h | yes, on all 400 |
| Split, 300 comments | 100 | 7.1 h | 23 h | no (practice round only) |
| Split, 250 comments | 84 | 6.8 h | 22 h | no (practice round only) |

The fixed costs (codebook, practice round, revision) are about 5 hours per coder whatever the design, which is why shrinking the gold set saves little: the held-out part would get smaller for a few hours' gain.

### Practical notes

- **Per coder in the typical scenario:** 3 blocks of about 45 comments (about 53 minutes each), plus setup, calibration and cleanup, so roughly 1 to 2 weeks at a few hours a week.
- **Recalibrate after the practice round.** Coders can record `seconds_spent` per comment in the sheet. Replace the assumed speeds in the script with your own, and re-run it before the real coding.
- **A faster option exists, but it weakens the gold set.** Coders could review and correct Haiku's labels instead of labeling from scratch, which would roughly halve the coding time. This anchors coders to the model's answers and inflates the measured agreement, so it isn't recommended for the held-out part.
- **Compared with the API cost:** the whole program costs about \$9 to \$12.5 in API fees against roughly 25 hours of human time. The gold set is where the project's cost really is, and it is also what makes the results defensible.

## 10. Contingency plan: no human annotation (trusting Haiku)

Use this only if the team cannot do the human coding in §7 step 2. It is a fallback, not the recommendation. The sections below say what is lost, what stays, and how to carry it out.

### 10.1 What changes against the main plan

| Main plan step | In the contingency |
|------------------------------------|------------------------------------|
| Codebook revision after reading pilot labels | **Kept in a lighter form.** The team reads the draft codebook once and freezes it (1–2 hours). No labeling is involved |
| Human gold set (400 comments split between 3 coders) | **Dropped** |
| Krippendorff's α | **Dropped** (nothing to measure it on) |
| Tuning the prompt on 150 dev comments | **Dropped.** The prompt is frozen after the codebook read-through; effort level is chosen by a rule (§10.4, step 1) |
| Precision, recall, F1 on 250 held-out comments | **Dropped.** Replaced by reliability checks that do not need human labels |
| Error correction from the gold-set confusion matrix | **Dropped** |
| Full-corpus run | **Kept, but run 3 times** to measure and reduce noise |

### 10.2 What this costs the project (read before choosing it)

- **No measured accuracy.** Without human labels you cannot say how often Haiku's stance or reason labels are right. Every result becomes "according to Claude Haiku 5.5", and the report can't give precision, recall or F1.
- **Systematic errors are invisible.** Repeating the run reveals random inconsistency only. If Haiku misreads sarcasm or a community's slang the same way every time, no automatic check will show it, and the trends can still be wrong.
- **It departs from the proposal.** The README promises a human gold set, inter-annotator agreement and an evaluation against it, and the instructor's feedback says the models should be "fit and evaluated carefully". Skipping that should be agreed with the instructor and stated openly in the report.
- **What survives:** descriptive and relative claims are more defensible than absolute ones. "Unfavorable stance rose from 2024 to 2026 in local subreddits" is more robust than "34% of comments are unfavorable", because a constant bias cancels in a comparison but not in a level.

### 10.3 Safeguards that need no human labels

**Tier 1: automatic checks on every run (free).** These need a script that does not exist yet.

| Check | What it tests | Warning sign |
|------------------------|------------------------|------------------------|
| Schema validity and `stop_reason` | The output is usable | Anything other than 100% valid and `end_turn`; the pilot was 500 of 500 |
| Logical consistency | Off-topic comments have `stance = none`, no reasons and `framing = unclear` | Any violations beyond a fraction of a percent |
| `mentions_ai` against the regex flag in the cleaned data | An independent, rule-based measure | Agreement well below about 90% |
| Relevance against `mentions_dc` | Comments with a data-center term should usually be relevant | Many keyword comments labeled off-topic |
| Reason labels against keyword lists | For example "water" labels should contain water terms far more often than other comments do | A reason with no keyword lift |
| Share of `low` confidence and of `other` reasons | The codebook covers the data | Large shares |
| Label shares by month and community | No sudden jumps that coincide with a change of batch or prompt | Discontinuities that are not in the data |

**Tier 2: cheap repeated runs.** Baseline from the pilot run twice (§6): about 85% of comments get identical labels on all four core fields, so expect about 15% of comments to be flagged `unstable` in a three-run comparison, and a run-to-run α of about 0.88 to 0.93 on the core fields.

| Audit | What it measures | Cost |
|------------------------|------------------------|------------------------|
| Run the full corpus 3 times | Run-to-run reliability, per field (agreement between runs). Take the majority label per field across the 3 runs as the final label; flag rows where runs disagree as `unstable`. Haiku 5.5 doesn't accept non-default sampling settings, so the runs differ through its default randomness | about \$12 for 3 runs |
| Prompt-sensitivity run: paraphrase and reorder the codebook, then code a 5,000-comment random subsample | How much labels depend on the exact wording | about \$0.25 |
| Cross-model audit: code the same 5,000-comment subsample with a stronger model (Sonnet 5.5 about \$4, Opus 5.5 about \$8, approximate, before any extra thinking) | Where Haiku and a stronger model disagree. Disagreement flags ambiguous items. It is not a measure of correctness, because the stronger model can be wrong too | about \$4 to \$8 |

**Tier 3: a minimal human check (recommended even in the contingency).** One person reads 100 randomly chosen comments (stratified by period and community) with Haiku's labels and marks each label set as plausible, doubtful or wrong. This takes about 1.5 to 2 hours, against about 25 for the gold set. It is a face-validity check, not a gold set: it can't support F1 or error correction, but it can support a sentence such as "a reviewer judged 91 of 100 sampled label sets plausible (95% CI 84–95%)" and it can catch a gross failure the automatic checks can't see. Skip it only if the team accepts reporting no human review at all.

### 10.4 How to execute it (in order)

1.  **Freeze the codebook.** The team reads `annotation/codebook_system_prompt.md` once, fixes obvious errors and records the date. Version the file; do not change it after the full run starts.
2.  **Choose the effort level by a rule, not by tuning.** Re-run the 500-comment pilot at `medium` effort (`python3 scripts/05_pilot_batch.py build --effort medium` in a separate pilot folder, about \$0.05) and compare with the `low` results. Compare it with the baseline from running `low` twice (§6: 95.4% identical on `relevant`, 93.4% on `stance`). If `medium` against `low` agrees about as often as `low` against `low` (within about two points on those fields), effort isn't changing the labels, so keep `low` and its lower cost. If agreement is clearly lower, the effort level changes the labels; then choose by reading the comments that differ, and use `medium` only if it looks better. Use `python3 scripts/10_compare_runs.py data/pilot data/pilot_medium` to compare. This is a heuristic of mine, not an established threshold, and it can't tell you which effort level is more accurate.
3.  **Build the three runs** (built): `python3 scripts/09_run_batches.py build --run-dir data/runs/full_r1`, and the same with `full_r2` and `full_r3`. Each run directory holds its own 4 batch files and results.
4.  **Submit run 1, check it, then runs 2 and 3.** `submit`, `status --wait`, `fetch` and `export --propagate-dups` for `full_r1`; run the Tier 1 checks; if they pass, repeat for `full_r2` and `full_r3`. Each full run takes about an hour of batch time and costs about \$4.1.
5.  **Merge the runs** (built): `python3 scripts/09_run_batches.py combine --runs data/runs/full_r1 data/runs/full_r2 data/runs/full_r3 --out data/runs/full_combined`. It takes the per-field majority (per-flag for the 12 reasons), marks rows as `unstable` where the runs disagree on a core field, and writes Krippendorff's α across runs for every field to `run_agreement.csv`. The prompt-sensitivity subsample is built with `--sample 5000 --prompt-file <paraphrased codebook>`.
6.  **Run the optional audits** (prompt sensitivity, cross-model, the 100-comment review) as time and budget allow.
7.  **Re-run the cleaning-dependent steps:** copy labels to duplicate-text groups and join to the cleaned data on `doc_id`.
8.  **Analyse with sensitivity checks.** Run each main analysis four ways: majority labels (the headline), only rows that are not `unstable`, each single run, and only `high`-confidence rows. Report whether the conclusions hold. Use weights or a stratified design for the 2025–26 skew as in the main plan.
9.  **Write it up** with the limitations in §10.5.

### 10.5 What the report must say

- That labels were produced by Claude Haiku 5.5 with a frozen codebook and **were not validated against human coding**.
- The reliability numbers: run-to-run agreement per field, the share of `unstable` rows, and the Tier 1 check results.
- The results of any audit actually run (prompt sensitivity, cross-model, the 100-comment review), described as what they are.
- That findings are strongest as comparisons over time and across community types, and weaker as absolute prevalence.
- That the departure from the proposed human gold set was a deliberate decision, and why. Get the instructor's agreement first.

### 10.6 Cost and time of the contingency

| Item | API cost | Human time |
|------------------------|------------------------|------------------------|
| Codebook read-through and freeze | none | 1–2 h (team) |
| Effort-level rule (pilot at medium) | about \$0.05 | under 1 h |
| 3 full runs | about \$12 | about 1 h to submit and merge |
| Prompt-sensitivity run (5,000 comments) | about \$0.25 | under 1 h |
| Cross-model audit (5,000 comments, optional) | about \$4–8 | under 1 h |
| 100-comment human review (Tier 3, recommended) | none | 1.5–2 h (one person) |
| **Total** | **about \$17–21** | **about 5–8 h** |

Compare the main plan: about \$9 in API fees (about \$12.5 with codebook 2.0, §8) and about 25 hours of human time. The contingency spends a little more on the API and saves roughly 17 to 20 hours of human time.

### 10.7 When to switch to this plan

Decide before the gold set coding starts, not after. Reasonable triggers: the team cannot commit about 8 hours each over the next few weeks, or the instructor agrees that an LLM-coded corpus with reliability checks is acceptable. If coding has already started and agreement turns out to be poor, the contingency is a worse answer than fixing the codebook.

### 10.8 Variant: a single full run, no replicates

The cheapest form of the contingency: one full run of Haiku 5.5 over the cleaned dataset (about **\$4.11**, or \$4.14 including the pilot), no human labels and no repeat runs. It saves about \$8 and an hour of handling compared with three runs. What it gives up is the only evidence the contingency has about the labels.

**What a single run loses**

- **No reliability estimate for the full corpus itself.** Haiku 5.5 rejects non-default sampling settings, so the run can't be made deterministic: repeating it changes some labels. **The pilot, run twice, now gives a measured figure** (§6): 84.8% of the 500 comments had identical labels on all four core fields (95% interval 81–88%), and 5 to 7% differed per field. That is a good baseline, but it comes from a stratified sample of 500, not from the corpus, and says nothing about which of the 82,693 comments are the unstable ones.
- **No way to find unstable comments.** The three-run plan flags comments where the runs disagree and re-runs every analysis without them. With one run, borderline comments get whatever label that run happened to give, and nothing marks them.
- **No noise reduction.** A majority over three runs smooths random label noise. A single run keeps all of it. In the synthetic test of `combine`, a 3-run majority raised relevance accuracy from about 84% to about 96%. That test used independent noise; real model errors are partly correlated across runs, so the true gain is smaller, but it isn't zero.
- **Weaker results, especially where data is thin.** Random misclassification pulls associations toward zero, for example the link between reasons and stance, or the slope of stance over time. It can also create apparent jumps. Small cells suffer most: 2020 to 2023 have fewer than 1,000 comments a year, so a few hundred noisy labels can move a yearly share by several points.
- **Nothing at all to report on label quality.** With no human labels and no replicates, the report can't give a validity figure or a reliability figure. Only the Tier 1 automatic checks (§10.3) and, if done, the 100-comment human review would remain.
- **One run is a single point of failure.** A problem that affects the whole run, such as a codebook error or one degraded batch, has nothing to be compared against. Tier 1 checks catch some of these, but not label drift that still looks plausible.

**What it does not lose**

- The cost saving is real but small: \$8.22, against about \$12.3 for three full runs.
- Systematic errors are invisible under both variants. Three runs of the same model with the same prompt repeat the same misreadings, so replicates measure noise, not bias. That is why the human review in Tier 3 matters more than the number of runs.
- **In the main plan (with the human gold set) a single full run is the default and is fine.** Accuracy is measured on the gold set there, so replicates are only an extra; the main plan budgets one full run plus one repeat in case the codebook changes.

**Cheaper middle grounds** (all built into `09_run_batches.py`)

| Option | What you get | Extra cost |
|------------------------|------------------------|------------------------|
| Re-run the 500-comment pilot once (`05_pilot_batch.py` in a new folder) | A first run-to-run agreement figure. **Done:** §6 | about \$0.02 (spent) |
| One full run plus a 10% replicate subsample (`build --sample 8269 --seed 2026`, then `combine` with the matching rows of run 1) | Run-to-run agreement per field with a usable confidence interval for the report. It can't flag every unstable comment | about \$0.40 |
| Two full runs | Disagreement flags for every comment (sensitivity analysis without them), but no majority to break ties | about \$4.11 |
| Three full runs (§10.4) | Agreement figures, unstable flags and majority labels | about \$8.22 |

**Recommendation:** if the team chooses a single run, add at least the 10% replicate subsample. The pilot already gives a reliability figure for 500 comments; the replicate would give it for a random tenth of the corpus itself, with a much tighter interval, for well under a dollar. With the replicate and the 100-comment review, the single-run variant costs about \$4.5 in total and 4 to 6 hours of human time.

## 11. Contingency plan: alternative API vendors

> **Cost tables out of date (2026-12-12).** §11.1 to §11.4 and §11.7 cost the v0 pilot workload at effort `low` (3,063-token prefix, 94 output tokens). The regenerated [`api_pricing_docs/`](api_pricing_docs/API_pricing.md) use the workload as run (codebook v2.2, Haiku `medium`: 6,986-token prefix, 521 output tokens) and the measured cost of every run: Haiku \$14.62 in total, MiMo about \$6.7, Muse Ember \$0 (free window; \$40 at list price). Estimates for the unused vendors there are about three times the figures below.

This section covers switching the annotation model away from Claude Haiku 5.5, to Mistral (through the student plan), DeepSeek, MiniMax or Xiaomi MiMo. Gemini is not considered: the team has ruled it out as too expensive. Claude Haiku 5.5 stays the recommendation. These are fallbacks if Anthropic access, billing or rate limits become a problem, or sources for a cheap second-opinion audit.

All numbers come from [`scripts/03_cost_vendors.R`](../scripts/03_cost_vendors.R), which holds one price table for every vendor and regenerates the standardized docs in [`api_pricing_docs/`](api_pricing_docs/API_pricing.md). The rates come from the team's rate sheets (kept unchanged in `api_pricing_docs/source_sheets/`) and have not been independently verified; only the Claude prices were checked against the vendor's page.

### 11.1 Assumptions

- **The same workload as Haiku:** 82,693 comments, a 3,063-token cached codebook prefix, about 189 tokens of comment and context, 94 output tokens at low effort, plus 3% retries. These counts were measured on Claude. Other tokenizers can count the same text 10 to 30% differently, and other models may write longer outputs or more thinking, so treat every non-Claude number as ±30% until piloted.
- **Caching:** 90% of requests are assumed to hit the cache for every vendor except Claude (measured at about 100%). The "No cache" column is the bound if caching doesn't engage.
- **Batch discounts** are applied only where the sheet states one: Claude and MiMo. Mistral, DeepSeek and MiniMax are priced at their standard rates.
- **Stages** are the same as for Haiku: pilot (500), prompt tuning (1,500 requests at medium effort), held-out evaluation (750), full run, and one repeat full run in the main plan; the no-human plan adds an effort-rule pilot, three full runs and a 5,000-comment prompt-sensitivity run.

### 11.2 One run over the full cleaned dataset

| Model (mode) | Expected | No cache | +300 thinking | +1,000 thinking |
|---------------|---------------|---------------|---------------|---------------|
| **Claude Haiku 5.5 (batch, 1-hour cache): current choice** | **\$4.11** | \$16 | \$10 | \$25 |
| Mistral Small 4 | \$15 | \$46 | \$30 | \$66 |
| Z.ai GLM 5.3 Flash, hosted by Mistral | \$17 | \$46 | \$30 | \$60 |
| DeepSeek V4.1 Flash, via Mistral (peak-rate metering) | \$24 | \$93 | \$55 | \$126 |
| Mistral Large 4 Preview, docs rate | \$63 | \$211 | \$116 | \$242 |
| Mistral Large 4 Preview, list rate | \$124 | \$410 | \$231 | \$480 |
| DeepSeek-V4.1-Flash, off-peak | \$12 | \$46 | \$27 | \$63 |
| DeepSeek-V4.1-Flash, peak | \$24 | \$93 | \$54 | \$126 |
| DeepSeek-V4-Pro, off-peak | \$49 | \$199 | \$99 | \$218 |
| DeepSeek-V4-Pro, peak | \$98 | \$397 | \$199 | \$435 |
| MiniMax-M3.1-Flash | \$15 | \$46 | \$30 | \$66 |
| MiniMax-M3 (input ≤ 512K) | \$36 | \$93 | \$67 | \$139 |
| mimo-v2.6-flash, batch | \$4.40 | \$21 | \$7.98 | \$16 |
| mimo-v2.6-flash, real-time | \$8.81 | \$41 | \$16 | \$33 |
| mimo-v2.6-pro, batch | \$13 | \$64 | \$24 | \$50 |
| mimo-v2.6-pro, real-time | \$26 | \$127 | \$48 | \$100 |

### 11.3 By stage of the process

The cross-model audit codes 5,000 comments with the vendor's stronger sibling model: Claude Sonnet 5.5 for Haiku, Mistral Large 4 (docs rate) for the cheaper Mistral-hosted models, DeepSeek-V4-Pro for V4.1-Flash, MiniMax-M3 for M3.1-Flash, and mimo-v2.6-pro for mimo-v2.6-flash.

| Model (mode) | Pilot | Tuning | Held-out | Full run | **Main plan** | **Single-run plan** | **No-human plan** | Cross-model audit (5k) |
|--------|--------|--------|--------|--------|--------|--------|--------|--------|
| **Claude Haiku 5.5 (batch)** | \$0.024 | \$0.18 | \$0.092 | \$4.11 | **\$8.52** | **\$4.14** | **\$13** | \$4.06 |
| Mistral Small 4 | \$0.086 | \$0.53 | \$0.26 | \$15 | \$30 | \$15 | \$45 | \$3.69 |
| Z.ai GLM 5.3 Flash (Mistral) | \$0.10 | \$0.53 | \$0.27 | \$17 | \$36 | \$17 | \$53 | \$3.69 |
| DeepSeek V4.1 Flash (via Mistral, peak) | \$0.14 | \$0.96 | \$0.48 | \$24 | \$49 | \$24 | \$74 | \$3.69 |
| Mistral Large 4 Preview, docs rate | \$0.37 | \$2.05 | \$1.03 | \$63 | \$129 | \$63 | \$193 | n/a |
| Mistral Large 4 Preview, list rate | \$0.73 | \$4.06 | \$2.03 | \$124 | \$254 | \$124 | \$380 | n/a |
| DeepSeek-V4.1-Flash, off-peak | \$0.069 | \$0.48 | \$0.24 | \$12 | \$24 | \$12 | \$36 | \$2.87 |
| DeepSeek-V4.1-Flash, peak | \$0.14 | \$0.96 | \$0.48 | \$24 | \$49 | \$24 | \$73 | \$5.74 |
| DeepSeek-V4-Pro, off-peak | \$0.29 | \$1.75 | \$0.88 | \$49 | \$101 | \$49 | \$150 | n/a |
| DeepSeek-V4-Pro, peak | \$0.57 | \$3.50 | \$1.75 | \$98 | \$201 | \$98 | \$301 | n/a |
| MiniMax-M3.1-Flash | \$0.086 | \$0.53 | \$0.26 | \$15 | \$30 | \$15 | \$45 | \$2.13 |
| MiniMax-M3 | \$0.21 | \$1.18 | \$0.59 | \$36 | \$75 | \$37 | \$112 | n/a |
| mimo-v2.6-flash, batch | \$0.026 | \$0.14 | \$0.070 | \$4.40 | \$9.04 | \$4.43 | \$14 | \$0.77 |
| mimo-v2.6-flash, real-time | \$0.052 | \$0.28 | \$0.14 | \$8.81 | \$18 | \$8.86 | \$27 | \$1.54 |
| mimo-v2.6-pro, batch | \$0.077 | \$0.43 | \$0.21 | \$13 | \$27 | \$13 | \$40 | n/a |
| mimo-v2.6-pro, real-time | \$0.15 | \$0.85 | \$0.43 | \$26 | \$54 | \$26 | \$80 | n/a |

### 11.4 Mistral Vibe on the student plan (\$15/month API credit)

The student subscription includes \$15 a month in API credits for Mistral Studio and the API. If the credit covers these models and doesn't roll over:

| Model | Single-run plan | Months of credit | Main plan | Months | No-human plan | Months |
|-----------|-----------|-----------|-----------|-----------|-----------|-----------|
| Mistral Small 4 | \$14.74 | 0.98 | \$30.19 | 2.01 | \$45.08 | 3.01 |
| Z.ai GLM 5.3 Flash | \$17.48 | 1.17 | \$35.65 | 2.38 | \$53.42 | 3.56 |
| DeepSeek V4.1 Flash (via Mistral) | \$24.05 | 1.60 | \$49.40 | 3.29 | \$73.59 | 4.91 |
| Mistral Large 4 Preview, docs rate | \$63.15 | 4.21 | \$129.00 | 8.60 | \$193.08 | 12.87 |
| Mistral Large 4 Preview, list rate | \$124.44 | 8.30 | \$254.24 | 16.95 | \$380.48 | 25.37 |

- **Mistral Small 4 is the only option that fits a single run in one month's credit, and only just** (\$14.74 of \$15). A 10% tokenizer difference, more thinking, or a few retries would push it over. Plan for two months, or split the full run into two halves in consecutive months.
- **The main plan needs about 2 months of credit on Small 4** (about 2.4 on GLM), and the no-human plan about 3. Mistral Large 4 is not realistic within the credit.
- **Routing DeepSeek through Mistral costs twice as much** as DeepSeek's own API off-peak (\$24 against \$12), because Mistral reportedly bills peak rates.
- **To confirm before relying on the credit:** which models it covers, whether unused credit carries over, whether spending above \$15 is billed or blocked, and whether the plan allows research use at this volume.

### 11.5 What else changes if you switch vendor

- **Code.** `05_pilot_batch.py` and `09_run_batches.py` use Anthropic's Message Batches API. Another vendor needs its own submit, status and fetch layer. **For Xiaomi MiMo that is built** (`scripts/11_run_mimo.py`, §11.8). For Mistral, DeepSeek and MiniMax it is not; their sheets mention no batch API, so those would run as individual real-time requests with rate limits to manage, which `11_run_mimo.py realtime` already does for any OpenAI-style chat endpoint with a different base URL and key. `export`, `combine`, `07_merge_gold.R`, `08_score_model.R` and `10_compare_runs.py` work unchanged, as long as an adapter writes the same `results.jsonl` format.
- **Structured output.** Our pipeline asks for schema-constrained JSON. If a vendor offers only "JSON mode" or plain text, expect some malformed outputs. `fetch` and `export` already validate every output and write retry files, so this costs retries, not correctness.
- **Caching** behavior, minimum cacheable length and any cache-write fees differ by vendor. The re-pilot will show whether the 90% assumption holds.
- **Quality is unknown.** None of these models has been tested on our codebook. Under the main plan, the human gold set is vendor-independent, so evaluating a new model costs only the gold runs (cents to a few dollars), with the same `08_score_model.R`.
- **Data handling.** Submitting sends Reddit comment text to the vendor. DeepSeek, MiniMax and Xiaomi MiMo are based outside the US; check whether NYU or the course has rules on where research data may be sent.
- **Scheduling (DeepSeek).** Off-peak prices apply outside 01:00–04:00 and 06:00–10:00 UTC on weekdays. A real-time run of 82,693 requests has to be paced to stay off-peak, or it is billed at twice the rate.

### 11.6 How to execute a vendor switch

1.  **Choose the vendor and model** from §11.2 to §11.4. On cost and features alone, the order is: mimo-v2.6-flash batch (about \$4.40, close to Haiku and the only alternative with a stated batch discount); DeepSeek-V4.1-Flash off-peak (\$12); mimo-v2.6-pro batch (\$13); then Mistral Small 4 or MiniMax-M3.1-Flash (\$15), where Mistral Small 4 can be paid from the student credit.
2.  **Build the adapter** for that vendor's API (submit, poll, fetch), writing results in the same format as `09_run_batches.py`. Done for MiMo (§11.8).
3.  **Re-pilot on the same 500 comments** (`data/pilot/pilot_sample.csv`). Measure real tokens, cache hits and cost, and compare the labels with Haiku's pilot labels for a first view of agreement.
4.  **Evaluate on the gold set** (main plan) with `08_score_model.R`, exactly as for Haiku. Under the no-human plan, use the Tier 1 checks and the replicate subsample instead.
5.  **Run the full corpus** and post-process with `export --propagate-dups` and, for replicates, `combine`.
6.  **Report** which vendor and model produced the labels, why it replaced Haiku, and its evaluation results.

### 11.7 A cheaper use of these vendors: a second-opinion audit

The alternatives are most useful alongside Haiku rather than instead of it. Coding the same 5,000-comment subsample with a different vendor's model costs very little: mimo-v2.6-flash batch about \$0.26, DeepSeek-V4.1-Flash off-peak about \$0.69, Mistral Small 4 about \$0.86 (a small fraction of one month's student credit). Disagreements between two independent model families flag ambiguous comments more usefully than a sibling model from the same vendor. It still needs the adapter from §11.6, step 2.

**What the MiMo pilots showed about this use (§11.8).** The two model families split on over half of the comments (at least one core field differs), far more than the 15% where Haiku disagrees with itself. A model-disagreement flag would therefore mark most of the corpus and cannot be used as a list of comments to review. Its value is as a sensitivity check on conclusions and as a pointer to the categories the codebook leaves open.

### 11.8 Xiaomi MiMo as the triangulation model: what the documentation says, and the runbook

Sources: MiMo's quick-start, pay-as-you-go pricing page and Batch API user guide, read on 2026-12-02, plus the console's Batch tasks page. A third-party review (MyClaw) repeats the batch discount but adds nothing, and gives no sources.

**Confirmed by Xiaomi's documentation**

- **Prices.** The overseas USD rates on the pay-as-you-go page match the table in §11.2: mimo-v2.6-flash \$0.14 in / \$0.28 out real-time, \$0.07 / \$0.14 batch; cache hits \$0.0028 real-time and \$0.0014 batch. mimo-v2.6-pro is \$0.435 / \$0.87 real-time and \$0.2175 / \$0.435 batch. Cache writes are free for a limited time.
- **The Batch API is OpenAI-style.** Upload a JSONL file (`POST /v1/files`, purpose `batch`), create a batch (`POST /v1/batches` with `input_file_id`, `endpoint`, `completion_window`), poll `GET /v1/batches/{id}`, then download the output and error files from `/v1/files/{id}/content`. Each input line has `custom_id`, `method`, `url` and `body`; for chat completions `url` is `/v1/chat/completions`. Auth is a Bearer key. The account's batch base URL is `https://batch-api-sgp.xiaomimimo.com/v1` (as shown on the console's Batch tasks page).
- **Limits and timing.** Input files up to 128 MB (the number of requests per batch is not stated). The window is `24h` through the API, or 1 to 14 days in the console. Jobs run off-peak (documented as 01:00 to 08:00), so a batch may take hours. Input and result files are kept 30 days, then deleted. Failed requests aren't charged, and a job can't be resumed: a failed request needs a new job.
- **Other.** Batch is pay-as-you-go from the account balance (not the Token Plan). Real-name verification is required. Streaming isn't supported in batch. Only `mimo-v2.6-flash` and `mimo-v2.6-pro` can be batched. In thinking mode, temperature and top-p are fixed at 1.0 and 0.95, so runs aren't deterministic.

**Smoke test on the real API (2026-12-02: 5 comments with default settings, plus one comment each with `response_format` set to `json_object` and `json_schema`; real-time, under a cent)**

- **The API works and the output is valid.** All 7 requests returned HTTP 200 with JSON that passed our schema check, in all three modes. The `api-key`/Bearer header handling and the OpenAI-style request body are confirmed.
- **Structured output is accepted** (`json_object` and `json_schema` both returned 200 with valid labels). It was tried on one comment each, so whether `json_schema` strictly enforces the schema is not shown.
- **Thinking is on by default and is billed inside the output tokens.** With default settings every reply carried a reasoning trace (about 650 to 1,400 characters) and used 193 to 342 completion tokens (mean 300), against about 94 for Haiku. The usage field reports `reasoning_tokens: 0`, so the reasoning is not itemised, but the totals show it is counted in `completion_tokens`.
- **Setting `response_format` turned the thinking off.** The `json_object` and `json_schema` replies had no reasoning trace and used 63 and 64 tokens, and answered in about 3 seconds instead of 7 to 10. This is observed on one comment, not documented. It also changed the labels for that comment (stance `none` with thinking on, `neutral_mixed` with it off, which is what Haiku said), so the two modes may not label alike.
- **MiMo's tokenizer is much more compact:** the same prompt counted as about 1,760 tokens, against about 3,250 for Claude, roughly 46% fewer. My earlier ±30% allowance for tokenizer differences went the favorable way.
- **Prompt caching works, with a delay.** The first five identical-prefix requests showed no cache hits (the field was `null` or 0), but the later two reported 1,728 of 1,759 prompt tokens cached (98%), in whole blocks of 64 tokens. So hits appear a short time after the first requests, and the cached-token count sits in `usage.prompt_tokens_details.cached_tokens`, which the adapter already reads.
- **Anecdotal comparison with Haiku (5 comments, thinking on):** MiMo matched Haiku's labels on 2 of 5 for `relevant`, 3 of 5 for `stance`, 4 of 5 for `framing` and 4 of 5 for `awareness`. Haiku's own two runs matched each other on 3, 3, 5 and 5 of the same 5. Five comments say almost nothing; the 500-comment pilot is the real test.

**Cost with MiMo's measured token counts** (about 1,730 cached prefix tokens, 32 uncached, flash prices from §11.2; full run includes 3% retries, the full plan is the main plan's stages with two full runs)

| Mode | Per 500-comment pilot | 5,000-comment sample | One full run | Full plan |
|---|---|---|---|---|
| Batch, thinking on (about 300 output tokens) | \$0.02 | \$0.23 | \$3.97 | \$8.08 |
| Real-time, thinking on | \$0.05 | \$0.47 | \$7.95 | \$16.15 |
| Batch, `response_format` set (about 64 tokens) | \$0.01 | \$0.07 | \$1.16 | \$2.36 |
| Real-time, `response_format` set | \$0.01 | \$0.14 | \$2.32 | \$4.71 |

If caching never engages, one full run would be \$11 to \$28 depending on the mode, so the cache hit rate remains the biggest cost lever. Real-time requests take 3 to 10 seconds each, so with 4 workers 500 comments take about 6 minutes (no thinking) to 19 minutes (thinking), and 5,000 comments about 1 to 3 hours; more workers (`--workers 8`) will shorten this if the API doesn't answer 429.

**The 500-comment MiMo pilot, in both modes (2026-12-02, real-time, mimo-v2.6-flash, same 500 comments and the same codebook as the Haiku pilot)**

| | Thinking on (default) | `response_format` = `json_schema` |
|---|---|---|
| Valid labels | 498 of 500 (2 refused by MiMo's content filter, "considered high risk"; 1 repaired: `mentions_ai` written as the string "true") | 500 of 500, no refusals |
| Mean output tokens per comment | 213 | 62 |
| Time with 8 workers | 476 s | 201 s |
| Share of the prompt served from cache | **24%** (125 requests had any hit) | **96%** (490 requests) |
| Cost of the run (real-time prices) | \$0.127 | \$0.016 |
| Extrapolated to the full corpus, one run | about \$21.7 real-time (about \$11 at batch price) | about \$2.7 real-time (about \$1.4 at batch price) |

The cache difference is confounded: the second run started after the first had already warmed the cache with the same prefix, so it may not reflect the mode. Re-running the thinking mode now would separate the two. The first run's poor cache use is why its cost was twice my estimate.

**Agreement with Haiku** (share of comments with identical labels; Krippendorff's α in brackets; Haiku's two runs against each other for reference)

| Field | Haiku run 1 vs run 2 | Haiku vs MiMo thinking | Haiku vs MiMo json | MiMo thinking vs json |
|---|---|---|---|---|
| `relevant` | 95.4% (0.93) | 71.5% (0.55) | 58.6% (0.37) | 65.5% (0.47) |
| `stance` | 93.4% (0.91) | 71.3% (0.60) | 66.2% (0.53) | 74.1% (0.64) |
| `framing` | 93.2% (0.90) | 75.3% (0.63) | 65.8% (0.51) | 77.5% (0.68) |
| `awareness` | 93.4% (0.88) | 77.3% (0.60) | 72.8% (0.52) | 78.5% (0.62) |
| `mentions_ai` | 99.2% (0.95) | 98.4% (0.89) | 93.8% (0.67) | 94.2% (0.70) |
| `confidence` | 89.4% (0.82) | 61.0% (0.33) | 60.2% (0.26) | 68.7% (0.41) |
| **All 4 core fields identical** | **84.8%** | **46.2%** | **33.2%** | **43.2%** |

- **MiMo disagrees with Haiku far more than Haiku disagrees with itself.** On the 424 comments where Haiku's two runs agreed on all four core fields, MiMo in thinking mode matched Haiku on all four 50.8% of the time (74 to 80% per field), and in json mode 37.0%. On the 76 comments where Haiku's own runs disagreed, MiMo matched Haiku's labels only 20 to 24% of the time.
- **The thinking mode is closer to Haiku than the no-thinking mode.** Setting `response_format` (which also switches thinking off) makes MiMo read the comments quite differently: `off_topic` falls from Haiku's 37% to 18%, `related_context` rises from 18% to 43%, and `none` stance falls from 40% to 26%.
- **Label shares differ by model.** Stance (favorable / unfavorable / neutral or mixed / none): Haiku about 9 / 20 / 31 / 40%; MiMo thinking 12 / 26 / 28 / 34%; MiMo json 8 / 33 / 33 / 26%. So absolute shares depend on the model, while Haiku's two runs differ by a point or two. Comparisons over time or across communities should be checked under both models.
- **What this means:** the two models split on borderline comments the codebook leaves open (the same boundaries as in Haiku's own disagreements, now wider). The agreement figures cannot say which model is closer to the truth; only the human gold set can. For triangulation, MiMo is useful as a flag for ambiguous comments and as a robustness check on conclusions. Which MiMo setting to use is not decided (§11.9).
- **Caveats:** MiMo's prompt has the output keys appended, while Haiku's output was constrained by a JSON schema; the models also think differently (MiMo's thinking is on by default, Haiku ran at low effort). The pilot is a stratified sample of 500.

**Testing MiMo's reasoning setting (2026-12-02)**

- **Probe on 3 comments each:** `reasoning_effort: "none"`, `reasoning: {"effort": "none"}` and `thinking: {"type": "disabled"}` all switch thinking off (no reasoning trace, 42 to 63 output tokens, about 2.5 s per call). `enable_thinking: false` does nothing. All were accepted with HTTP 200, so an ignored setting gives no error.
- **There is no light-thinking setting.** On 60 comments, `reasoning_effort: "low"` and `reasoning: {"effort": "low"}` gave 181 and 206 output tokens and 599 and 720 reasoning characters, against 180 tokens and 595 characters for the default. MiMo accepts "low" and ignores it, so as far as I could test it offers thinking on or thinking off, nothing in between. Haiku at low effort sits in between, so MiMo cannot be set up to match it exactly.
- **500-comment run with thinking disabled and no API JSON mode** (`thinking: {"type": "disabled"}`, schema listed in the prompt only): 500 of 500 valid after repair, mean 57 output tokens, 192 s with 8 workers, 94% of the prompt cached, cost \$0.018 (about \$3.1 for a full corpus run in real time). Without thinking and without enforced JSON, 43 of 500 replies (8.6%) had label words written without quotes (`"stance": none`), and 3 of those also had a stray closing quote. The adapter repairs only these slips, quoting known label words and never guessing a value.
- **Turning thinking off, not the JSON mode, is what changes the labels.** The two no-thinking runs (with and without the API's JSON mode) resemble each other more (all four core fields identical on 45.8%, stance 80.6%) than either resembles the thinking run (41.8% with the no-JSON-mode run, 43.2% with the JSON-mode run) or Haiku. The no-thinking, no-JSON-mode run matches Haiku on all four core fields only 35.6% of the time (relevant 59.2%, stance 68.8%, framing 69.2%, awareness 74.4%), against 46.2% for the thinking run. It also reads comments as less off-topic (22% against Haiku's 37%) and more `related_context` (47% against 18%). **Thinking on is the closest to Haiku in the labels it produces. That is a statement about similarity, not about which setting is better.**
- **MiMo is less consistent with itself than Haiku, tentatively.** The two "low" runs behave like replicates of the default (the setting had no effect). Against the default run on the same 60 comments they matched on all four core fields for 42 and 45 comments (70% and 75%; per field 83 to 92%), against Haiku's 84.8% on 500. Sixty comments give an interval of roughly plus or minus 11 points, so this is suggestive only.

**Still not stated or untested**

- Whether `json_schema` enforces the schema strictly. (Thinking can be controlled separately from `response_format`, as tested above, but only on or off.)
- Batch mode itself: `submit`, `status` and `fetch` have not run against the real batch endpoint, and neither have the batch's usage and cache fields. The real-time path has now run over 1,000 requests.
- Rate limits, maximum requests per batch, data-use or training policy, and data location. The `-sgp` host name suggests Singapore, but the documentation doesn't say so.

**Runbook** (`scripts/11_run_mimo.py`; key in the git-ignored `.env` as `MIMO_API_KEY`)

1. `python3 scripts/11_run_mimo.py smoke --try-formats` (real-time, 5 comments plus two API-mode probes, about \$0.01). Check for HTTP 200, `valid_json=True`, a cached-token field inside `usage` on the second request, and which `response_format` options the API accepts.
2. **Done 2026-12-02 (results above).** Pilot on the same 500 comments in three modes: thinking on (default), thinking off with the API's JSON mode, and thinking off without it. Each costs a few cents in real time:

   ```bash
   python3 scripts/11_run_mimo.py build --run-dir data/mimo_think --input data/pilot/pilot_sample.csv --no-eligible-filter
   python3 scripts/11_run_mimo.py realtime --run-dir data/mimo_think --workers 8
   python3 scripts/11_run_mimo.py build --run-dir data/mimo_json --input data/pilot/pilot_sample.csv --no-eligible-filter --response-format json_schema
   python3 scripts/11_run_mimo.py realtime --run-dir data/mimo_json --workers 8
   python3 scripts/11_run_mimo.py report --run-dir data/mimo_think
   python3 scripts/11_run_mimo.py report --run-dir data/mimo_json
   python3 scripts/10_compare_runs.py data/pilot data/mimo_think
   python3 scripts/10_compare_runs.py data/pilot data/mimo_json
   python3 scripts/11_run_mimo.py build --run-dir data/mimo_nothink --input data/pilot/pilot_sample.csv --no-eligible-filter --extra-body '{"thinking":{"type":"disabled"}}'
   python3 scripts/11_run_mimo.py realtime --run-dir data/mimo_nothink --workers 8
   python3 scripts/10_compare_runs.py data/mimo_think data/mimo_json
   ```

   The comparisons show whether MiMo disagrees with Haiku more than Haiku disagrees with itself (84.8% identical on the four core fields), and whether the thinking mode changes the labels. Do not pick a mode yet (§11.9).
3. Triangulation sample: the same seeded 5,000 comments you give Haiku. `build --sample 5000 --seed 2026` picks the same comments as `09_run_batches.py build --sample 5000 --seed 2026`, because both sample from the same file with the same seed. About \$0.5 real-time.
4. Score against the human gold set with `09 export` and `08_score_model.R` once the gold set exists.

**Same codebook as the Haiku pilot.** A like-for-like comparison needs the identical codebook. `build`, `smoke` and `report` therefore compare `annotation/codebook_system_prompt.md` with the system text stored in the Haiku pilot's `data/pilot/requests.jsonl` and print whether they are identical (sha `d0bb1b05a480bc0e` for the pilot), and `build` stores the answer in the run's metadata. If the codebook is ever edited, the warning appears, and the MiMo and Haiku runs have to be repeated on the same new version before they are compared.

**What the adapter changes in the request.** The same codebook and user message as Haiku, with one addition: because MiMo's structured-output support is undocumented, the system prompt gets an explicit list of the output keys and allowed values appended (`--no-schema-in-prompt` turns this off). That means MiMo's prompt is slightly longer than Haiku's, which should be stated when reporting agreement. The reply is cleaned of any `<think>` block or markdown fence before validation, two unambiguous slips are repaired (label words written without quotes, `mentions_ai` as the string "true"), and invalid replies go to the same retry file as in `09`. Replies refused by MiMo's content filter get no label and are not retried.

**Test status.** The adapter's real-time path has run against MiMo's real API: the 7 smoke-test requests, the reasoning-setting checks (3 comments per variant, then 60 for the two "low" variants) and three 500-comment pilots. The batch path (`submit`, `status`, `fetch`) was tested only against a local mock of the API. Details that only a real batch will show, such as its status values and usage fields, are untested.

### 11.9 The MiMo setting: decided on the gold set (and why the earlier rule was withdrawn)

**Decision (2026-12-08).** Both settings were chosen by the criterion below (accuracy against the human labels on the 150 dev comments, both models on the frozen codebook v2.2): **Haiku at effort `medium`, MiMo with thinking on.** MiMo with thinking off was worse on every core field. On the 250 held-out comments the two are level on relevance and stance, MiMo is better on awareness and Haiku on framing (§7, step 3 results). The rest of this section is the reasoning that led to the criterion, kept as a record.

**Status before the decision.** No MiMo setting was chosen, and neither was Haiku's effort level. Both were to be decided together, after the revised codebook was frozen and the gold set coded.

**The rule that was withdrawn.** An earlier version of this section chose MiMo with thinking on because it is MiMo's vendor default, and presented that as consistent with Haiku. It was not consistent:

- **Haiku was not run at its defaults either.** The pilot set effort to `low`; Haiku 5.5's default is `medium`. Thinking was left on (adaptive, the default), but at low effort it is rarely engaged (median reply 76 output tokens, against about 62 for a bare JSON label). So "use the vendor default" was applied to MiMo and not to Haiku. Applying it to both would mean running Haiku at `medium`, which has not been tested.
- **MiMo's default is heavy thinking** (median 178 output tokens), Haiku's pilot setting is almost none. The two defaults are not comparable amounts of reasoning.
- **"It is the default" is not a methodological argument anyway.** It only says what an uninformed user would run.

**What we know now**
- The model effect dominates the setting effect. Haiku agrees with itself on all four core fields 84.8% of the time; MiMo thinking on 46.2%, MiMo thinking off without the JSON mode 35.6%, with it 33.2%. MiMo thinking on against thinking off: 41.8%.
- MiMo's setting matters about as much as the model: toggling thinking changes agreement by about 10 points.
- The prompts differ too (MiMo's lists the output keys, Haiku's output was schema-constrained), and neither model's reasoning can be matched (MiMo offers only thinking on or off, §11.8).
- The disagreements sit on the boundaries the draft codebook leaves open, and no human has tested that codebook. The revision will change these numbers.
- Agreement is not accuracy, and Haiku is not a reference standard. "Closer to Haiku" means only "more similar".

**The dilemma stays open.** Choosing the MiMo setting closest to Haiku risks using Haiku as the reference and losing the independence a second model is for; choosing a farther one makes comparability harder to defend. Neither argument settles it before there is a human benchmark.

**What is needed before deciding**
1. The final codebook (version 2.0), frozen after both pilots are re-run on it (§7 step 1; [codebook_reconciliation.md](codebook_reconciliation.md)).
2. The human gold set, coded (and, for any shared comments, adjudicated) (§7 step 2).
3. More testing on the dev part of the gold set, with **both models treated the same way**:
   - Haiku at effort `low` and `medium`; MiMo with thinking on and off.
   - The same prompt for both (give both the output-key list, or neither). Giving Haiku the list costs about \$0.02 on the 500-comment pilot.
   - Replicate runs per configuration, since MiMo's self-consistency (70 to 75% on a 60-comment check) and Haiku's (84.8% on 500) were measured on different samples.
   - MiMo's real batch endpoint, its cache behavior there, and whether `json_schema` enforces the schema (§11.8, still untested).
   - Whether the model disagreement shrinks once the codebook is revised.
4. **The criterion, fixed before anyone looks at the held-out split:** compare each configuration's labels with the human labels on the 150 dev comments, field by field; confirm the leading configurations once on the 250 held-out comments. The criterion is accuracy against humans, applied the same way to both models. Cost and speed break ties only.

**Commitments that stand now** (none of them depends on a choice)
- Call the model comparison *inter-model agreement*, never accuracy, and never call Haiku the reference.
- Report the model, its settings, the prompt and the codebook version for every run. The configuration is part of the instrument.
- **Disclosure:** all configurations were examined on the pilot, so agreement figures have already been seen; any later choice has to rest on the gold set, not on the pilot's agreement with Haiku.
- No larger MiMo run (such as the 5,000-comment sample) before the codebook is frozen. Waiting costs nothing, and the current agreement figures will change.

**A practical note on cost (not a methodological argument).** On the full plan (pilot, tuning, held-out evaluation and two full runs, in batch), Haiku as configured costs about \$8.5 (measured, caching about 100%). MiMo with thinking on looked about the same in my first estimate (about \$8, assuming 300 output tokens and 98% cache hits). The pilot measured 213 output tokens per comment but only 24% of the prompt cached in thinking mode, which would put the plan at about \$22 in batch; if the cache works as it did in the JSON-mode run (96%), it is about \$6.4. MiMo's batch cache behavior is untested, so the two are comparable in price only if MiMo's cache works. MiMo with thinking off is cheaper (about \$2.8 for the plan, from the pilot's measured tokens), but the saving is a few dollars. None of this is a reason to prefer a setting. It does mean there is no budget pressure either way, so the decision can rest on quality alone.

**What would reopen this:** the gold set showing a clearly different ranking; MiMo's data terms turning out to be unacceptable; or the revised codebook removing most of the model disagreement, in which case the comparison should be repeated from scratch.

## 12. Decisions the team needs to make

1.  **RQ1 (volume of discussion over time).** With Bluesky dropped, this file can't answer it. Options: (a) drop or reframe RQ1 as a description of the sampled threads only; (b) collect a keyword-matched Reddit archive for volume (extra collection, cleaning and annotation work).
2.  **Check the README's data-collection wording.** The README has been updated for Bluesky and the thread-based corpus. Its original text committed to official APIs and archives, while the data's own provenance fields record public JSON and rendered public pages. The team should confirm how the collection is described, since the instructor asked specifically whether the data can be accessed legitimately.
3.  Approve or edit the **community typology** in the cleaning script (§3).
4.  Confirm that the **2018 thread** should be dropped. It is set by `study_start` in the script.
5.  Decide whether **very short comments** are coded with their parent context or skipped.
6.  Agree the **codebook** rules listed in step 1 of §7.
7.  Ask the instructor whether a **fine-tuned model** is needed (§7; now recommended: LoRA on Bolt E4B against its zero-shot baseline, step 4b and "Fine-tuning a smaller model"), and whether the **no-human-annotation contingency** (§10) is acceptable if the gold set can't be done.
8.  Commit to the **gold-set time** (§9): about 8 hours per coder (134 or 133 comments each) in the typical scenario, and decide whether to add a shared overlap of 30 to 60 comments so that the coders' agreement can be measured on the gold set (about 1 to 2 hours more per coder; the split alone gives no agreement figure on the gold set).
9.  If the no-human contingency is chosen, decide between **three full runs and a single run** (§10.8). At minimum, replicate a 10% subsample.
10. Keep **Claude Haiku 5.5** unless there is a reason to switch vendor (§11). If you switch, check the Mistral student plan's terms first and plan to build an adapter for the new API.
11. **Codebook version 2.0.** The codebooks were combined into one final version, which adopts all six of Chuyuan's meaning-changing proposals at once (`stance = none`, `framing = unclear` and `awareness = none_apparent` only for off-topic comments; rebuttals count as `favorable`; related-context comments are `neutral_mixed`; `other` is a closed list) together with `economic_competitiveness`. The team should be told, confirm or change it, re-run both pilots on it, and freeze it before human coding. Her test measured only consistency (58% to 72%), with `confidence` and `stance` agreement falling, and the defaults shift the label shares. Whether the version 2.0 wording or the pilot wording is more accurate is for the gold set to show. Details in [codebook_reconciliation.md](codebook_reconciliation.md).
12. ~~Defer the choice of MiMo setting and Haiku effort level.~~ **Decided 2026-12-08** on the gold dev set: Haiku `medium`, MiMo thinking on (§11.9). Still open: whether both models should get the same output-key list in the prompt (MiMo has it, Haiku doesn't).
13. ~~Full MiMo run or the 5,000-comment sample.~~ **Decided 2026-12-09: the full corpus**, in batch (about \$7), because model agreement is the best reliability flag found (§7, step 3 results). **Xiaomi's data terms were reviewed and accepted by the team** (2026-12-09). Batch test passed; the full run is done (about \$6.5, §7 step 4).
14. **Weak fields.** Decide how to report `awareness` (collapse categories or caveat) and whether to drop or merge reasons neither model detects reliably (`economic_competitiveness`).
15. **Labelers of record (from step 4b).** Proposed: Haiku, MiMo and Ember for analysis labels, with labeler uncertainty propagated (per-labeler fits combined, or DSL/PPI on the gold set); Bolt excluded from analysis labels and used as the fine-tuning baseline. Confirm, and decide which of DSL/PPI or the multiple-imputation combination is the headline method.
16. **Thread-level design.** Agree to model comments as nested in threads (mixed-effects or clustered SEs) and to report 2020–23, political and technical results as resting on 42, 11 and 9 threads.
17. ~~Fix the Bolt run's provenance.~~ **Done 2026-12-11:** moved to `data/runs/full_bolt_e4b_v2_2`; `batch_meta.json` corrected (§7 step 4b).
18. **Gold comments in the analysis.** The 400 gold comments now have four model labels and a human one. Proposed: use the human label for them in descriptive results, and keep them out of any fine-tuning training set.
