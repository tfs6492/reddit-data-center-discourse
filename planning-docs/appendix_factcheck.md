# Fact-check: Technical Appendix draft, "Data and Data Processing Description" and "Results"

Checked 2026-12-13 against the repository: `planning-docs/cleaning_and_annotation_plan.md`, `planning-docs/mixed_models_findings.md`, `data/gold/consistency_report.md`, `data/gold/change_log_resolution.md`, `planning-docs/api_pricing_docs/`, `annotation/codebook_system_prompt_v2_2.md` and the model outputs in `data/models/tables/` (`shares.csv`, `shares_rubin.csv`, `pooled_coefs.csv`, `brms_coefs.csv`, `familiarity_tables.md`).

Severity: **[E]** factual or numerical error · **[M]** misrepresentation or overclaim · **[O]** omission · **[V]** could not verify from the repo, so check it.

---

## A. Numbers that are wrong in the tables

| # | Where | Draft | Source | Fix |
|---|---|---|---|---|
| A1 | Per-labeler unfavorable shares table, Haiku 2020-23 | 22.5% [20.9, 29.9] | 25.5% [20.9, 29.9] (`shares.csv`, haiku/combt) | 25.5%. As printed, the Haiku row doesn't add up: 44.7 − 22.5 ≠ +19.3 |
| A2 | Familiarity table, All / 2024 | 2,778 | 2,788 | Typo |
| A3 | Familiarity table, technical / 2025-26 bracket | [88.1–91.8] | [81.1%–91.8%] (Haiku 81.1, MiMo 91.8) | The printed lower bound is also below the pooled 88.2% |
| A4 | Pooled coefficient table, 2025-26 odds ratio | 2.83 | exp(1.0444) = 2.84; `mixed_models_findings.md` gives 2.84 | 2.84 |
| A5 | Per-labeler shares table, Ember "2024 change" | +2.8 | | Add "pts." to match the other cells |

Everything else in the four model tables matches the output files: all per-labeler combt coefficients and intervals, all pooled Rubin estimates, CIs and odds ratios, the pooled shares, and the per-labeler MiMo and Ember shares. So does the bolding, except as noted in C3.

---

## B. Data and Data Processing Description

### Misrepresentations of the process

- **B1 [M] "randomly sampling" the gold set.** The 400 comments were a **stratified** sample: 26 strata of period × community group × mentions-DC, allocated by the square root of stratum size with a floor of 8. Early years and small groups were oversampled (75 from 2020–23, 72 from 2024). The 500 pilot comments were excluded, and every comment carries a weight (up to about 830). Say so, and say that accuracy is reported both unweighted and weighted.
- **B2 [M] "divided … into randomly sampled thirds."** The comments were dealt out in turn after sorting by dev/test split and stratum (134 / 133 / 133). That balances each coder's mix of periods and splits, so it was not a random three-way split. The consequence is missing from the draft: with no overlap, **inter-annotator agreement can't be measured on the gold set**, only on the 30-comment practice round. The intro's "best practice" aside should name this cost.
- **B3 [M] "inconsistencies between our work" / "between-rater inconsistencies."** Because no comment was coded twice, there were no between-rater disagreements on the same items to resolve. The audit found **127 codebook-consistency violations within the coders' own sheets**, plus systematic differences between coders (for example off-topic rates and use of `none`). Opus 5.5 then **changed 497 fields on 168 of the 400 comments (42%)**, and rule-based fixes made another 161 format-only changes. Each change is logged with its old value and rationale in `gold_corrections.csv`. "Full disclosure of its approach" should become these numbers. `consistency_report.md` §6 has ready-made wording.
- **B4 [M] Tuning described as running "again on the gold set."** Prompt revisions were tuned on the **150 dev comments only**. The 250 test comments were scored **once**, after the codebook was frozen. As written, the draft suggests the whole gold set was used for tuning, which would make your test scores look contaminated when they aren't. State the 150/250 split here.
- **B5 [M] "One revision … insufficient … by the second revision we saw substantial improvement."** The history is v0 pilot → v1.1 → v2.0 (Chuyuan's autorubric revision, which added `economic_competitiveness`) → v2.1 → v2.2. v2.1 over-corrected the off-topic/related-context boundary. v2.2 undid that and changed wording only, no rules. On dev, the gains from v2.0 to v2.2 are small and mixed: framing 0.746 → 0.780, but stance 0.740 → 0.720 (within noise). "Substantial improvement" overstates this.
- **B6 [M] "trial runs of both Haiku and MiMo" drove the revisions.** The codebook revisions were driven by Haiku's dev runs. MiMo's dev runs, on v2.2, were used to choose thinking on over thinking off. Ember was tuned the same way, with medium effort chosen over low.
- **B7 [E/M] "roughly the same performance of 75% agreement."** No single field gives 75%. On the 250 test comments, Haiku and MiMo score: relevance 0.856 / 0.852, stance 0.760 / 0.764, framing 0.780 / 0.740, awareness 0.728 / 0.776. Scored from the full-run labels: stance 0.78 to 0.79 for all three API models and 0.652 for Bolt. All four core fields are jointly correct for only 0.55 to 0.58 of comments. Report a per-field table, as the intro promises ("per variable precision, recall, and F1"). Right now that table doesn't appear anywhere.
- **B8 [M] Reasoning settings.** "Higher levels of reasoning for Haiku were not selected due to cost constraints": the documented reason is that **medium beat low on dev accuracy**. Higher effort was never tested. Ember's "medium … to standardize the reasoning effort applied to each model": Ember's medium was also **chosen over low on dev**. "Standardize" can't hold across all four models anyway, because MiMo has only thinking on or off. Its `reasoning_effort` setting is accepted and ignored.
- **B9 [E] Costs.** Haiku's "just under \$15" is fine (\$14.44 full run, \$14.62 all runs). MiMo's "\$7" should be **about \$6.5** for the full run (\$6.18 for kept replies plus about \$0.3 in failed attempts); \$6.7 covers all MiMo runs. Ember ran **real-time with no batch API**, so it doesn't belong under "each provider's Batch API". It was free, about \$40 at list price. The total is about \$21.
- **B10 [E] Bolt setup.** The model table says "Local (LM Studio)", but the repo records a **llama.cpp server** (build b13075, BF16 GGUF, 32 parallel slots, about 20 h). "BF16 quantization" is a misnomer, because BF16 is the unquantized 16-bit format. Also check the "4GB" in the name against BF16: at the table's 8B total parameters, BF16 weights are about 16 GB.
- **B11 [V] Model table specs.** The repo doesn't record release dates, parameter counts, MiMo's "Open" weights or Ember's Dec 8 release. One spec looks doubtful: the "E" in Gemma "E4B" names usually means *effective* parameters (per-layer embeddings), not a mixture of experts, so "8B/4B (MoE)" for Bolt may be wrong. "Muse Code" free access isn't in the repo either. What the repo does record is that the window was free until 11:59 pm PT on 2026-12-15 on the Meta Model API, rate-limited to 150 requests/min.
- **B12 [M] "Raw text cannot serve as input to the statistical models."** Text models obviously can take raw text. Say instead that the research questions need structured variables (stance, reasons, framing), which the LLMs supply.

### Omissions

- **B13 [O] The corpus itself.** Fill the intro's X placeholders and describe the data here: 92,218 comments from 342 threads in 93 subreddits. Cleaning kept 85,629 and dropped 6,589 (deleted, bots, empty, duplicates, non-English), and 82,693 comments are eligible for coding. Collection was **thread-based** (every reply in selected threads), not keyword-matched. Only about 18% of comments mention a data-center term, and about 90% are from 2025–26. Fewer than 1,000 comments a year come from 2020–22, and only 42 threads fall in 2020–23. The modeled sample is 340 threads in 92 subreddits. Also settle a repo inconsistency: the pricing docs say "82,735 eligible comments, 42 duplicate texts labelled once", while the cleaning plan says 82,693 eligible.
- **B14 [O] The codebook.** Still a placeholder. At minimum list the fields: relevance (3 values), stance (4), 13 multi-label reasons, framing (4), awareness (4), `mentions_ai`, confidence. Haiku's output was schema-constrained, while MiMo, Ember and Bolt received an output-key list in the prompt.
- **B15 [O] Circularity of the gold set.** 42% of gold comments carry LLM-adjudicated labels, and the models being evaluated are LLMs (Haiku from the same vendor as the adjudicator). The planned sensitivity check, accuracy on the **232 comments the LLM didn't change**, is not in any scores file I found. Run it or drop the promise.
- **B16 [O] Annotation reliability.** Report:
  - run-to-run agreement: 84.8% of pilot comments identical on all four core fields across two Haiku runs
  - between-model agreement on the corpus: 59% (Haiku–MiMo) to 69% (MiMo–Ember)
  - that a three-model majority vote doesn't raise accuracy, because the models err on the same comments
  - unlabelled comments: Haiku 2, MiMo 53, Ember 5, all content-filter refusals or invalid output.
- **B17 [O] Why Bolt is excluded.** Results only says "Bolt's deficiencies". Give the evidence here: stance 0.652 vs about 0.78, significantly worse on relevance, stance and framing, and it labels local framing 161 times on the gold set against 72 by the humans.
- **B18 [O] The two cost/speed figures** show Haiku and Ember at `max`, not the `medium` used. Your captions' footnote says this, but the text calls the radar "comparability". The "cost per task" panel (Haiku \$1.87 vs Ember \$0.08) is an Artificial Analysis benchmark cost that bears no relation to your annotation costs. Say so or drop that panel.

---

## C. Results

### Familiarity (RQ1)

- **C1 [M] "We see a surge in the count of stance-bearing comments in 2025-26."** That's an artifact of thread-based collection (about 90% of comments are 2025–26 by construction). The README says outright that this sample can't measure volume. The counts describe your sample, not discussion volume.
- **C2 [M] "assumes familiarity" as a proxy for the commenter's own familiarity.** Under codebook rule 9, `assumes_familiarity` is the **default for any opinion or reaction**. The alternatives are `explains_concept` (technical statements), `asks_what_dc_is` (confusion) and `none_apparent` (bare references). Among Haiku's 51,038 stance-bearing comments the split is 38,146 assumes, 8,713 none_apparent, 3,987 explains and **192 asks_what (0.4%)**. A higher "assumes" share mostly means fewer bare references and fewer technical explanations, not more understanding. The direct answer to "do people understand what a data center is" is the `asks_what_dc_is` share, which is tiny in every period. Report that.
- **C3 [M] "familiarity rose over time across all measured types."**
  - Technical: 76.5% → 76.2% → 88.2%, flat into 2024, and the 2024 cell has n = 7.
  - Haiku alone has general falling 60.8% → 55.4% in 2024, and local flat (71.5 → 73.4 → 74.4).
  - The gap *between labelers* is larger than the change over time: Haiku 74.7% vs MiMo 89.3% overall.
  - Awareness is the weakest field: test macro-F1 0.54–0.57.
  Say "rose in the pooled shares, but labeler-dependent and on the least reliable field".
- **C4 [E] Labels.** The caption says "assuming awareness"; the label is `assumes_familiarity`. The empty cell is political × 2020-23: say there are **no political threads before 2024** in the collection.

### Mixed model (RQ2): description

- **C5 [E] Shares of three categories.** "Pooled … the predicted shares of favorable, unfavorable and neutral/mixed": the model is binary and predicts **only the unfavorable share**. Also define the outcome explicitly as 1 = unfavorable vs 0 = favorable or neutral_mixed. The draft never says what the zero class is.
- **C6 [M] Subsetting attributed to logistic regression.** Logistic regression doesn't require the subsetting. It follows from using framing as a predictor and stance as the outcome. Comments with framing `unclear` or stance `none` are excluded. Add Ember's n: Haiku 51,038, MiMo 58,657, **Ember 52,371**.
- **C7 [O] Random-effects structure.** Name the slopes: a **2025-26 slope by subreddit** and a **local-framing slope by thread**. Without them, "one random slope" is unspecified.
- **C8 [O] The fitting details.** Add:
  - brms 2.23 / CmdStan, 4 chains × 3,000 iterations
  - priors: Normal(0, 1.5) on coefficients, half-t(3, 0, 1) on SDs, LKJ(2)
  - estimation on binomial counts per thread × period × group × framing cell, an equivalent likelihood
  - convergence: R̂ ≤ 1.02, bulk ESS ≥ 322, 0–6 divergences out of 8,000
  - **df was fixed at 4 because estimating it failed** (R̂ 1.2–1.4). The draft implies 4 was chosen on principle.
- **C9 [O] Model selection and robustness.** combt is one of seven models. Report the robustness table (same conclusions under all seven), the thread-level 10-fold cross-validation (combt best, but by only 1.6 SE over base), and the naive-logit sign flip for political subreddits (+0.45 naive, ≤ 0 mixed). That flip is your strongest justification for the multilevel model.

### Mixed model (RQ2): interpretation

- **C10 [E/M] "95% confidence intervals … an indicator of statistical significance."** The per-labeler intervals are Bayesian **95% credible intervals**. Only the Rubin-pooled intervals are CIs. Your own conventions (`mixed_models_findings.md`) say to call them CrI and not to use significance language for posterior intervals. Rephrase as "intervals excluding zero".
- **C11 [M] "disagreement between raters."** "Raters" reads as the human coders. Say "labelers" or "the three LLMs".
- **C12 [O] The framing effect is partly a labeling artifact.** All three LLMs over-label local framing against the humans (18–25% vs 15%). Because stance and framing come from the same labeler, their errors are correlated: pairing one labeler's framing with another's stance shrinks the coefficient from about 0.55–0.67 to 0.31–0.33. Rubin pooling doesn't capture errors that all labelers share. This belongs next to the "robust" local-framing claim.
- **C13 [O] Technical subreddits** rest on only 9 threads, and the effect shrinks under heavy tails (−1.37 → −1.13 pooled). "Every model reported … significantly less likely" is true per labeler, but give the thread count.
- **C14 [O] Bolt's 2024 result** (0.31 [0.05, 0.57], the only labeler with a 2024 effect) belongs here as the diagnostic finding. Stating it explains why Bolt is excluded.

### Predicted shares

- **C15 [E] "increase … of 22.3%"** should be **22.3 percentage points**. In relative terms the share roughly doubled.
- **C16 [M] "The break from the predicted trend across 2020-23 and 2024 is undeniable."** No trend was modeled; period is a 3-level factor. The early periods rest on 41 and 50 threads, and the period contrast compares mostly different threads, so thread composition is confounded with time. Replace with something like: "a rise of 22 points (95% CI 12–32) with no detectable change in 2024 (+2.7, −4.1 to 9.4)".
- **C17 [M] "attitudes toward data centers substantially changed."** That generalizes beyond what this estimand covers. These are **standardized** shares: the share among comments in *these* threads. r/technology alone holds about 30% of comments. Say "standardized to the observed threads", per your own conventions. For a claim about Reddit discussion in general, use the population-averaged estimate (+18.5 pts, 10.1–27.0).
- **C18 [O] Interval widths.** The pooled 2025-26 *level* has Rubin df ≈ 2, so its interval [38.1, 51.4] is mostly the spread between labelers (43.4–46.2%). Explain why the per-labeler intervals are a point wide and the pooled one is thirteen. Likewise, 61–73% of the variance in the 2025-26 and framing coefficients comes from the labelers, not sampling.
- **C19 [E] Inconsistent labels.** "2020-2023" vs "2020-23" and "2025-2026 change" vs "2025-26 change". Write "change from 2020-23" so it's clear what the baseline is.

---

## D. Highest-priority fixes

1. A1 (the Haiku 2020-23 share), A3 and A2.
2. B3 and B15: describe the Opus adjudication accurately (42% of gold comments changed, no overlap, so no between-rater disagreements).
3. B4: tuning used only the dev split. As written, the draft undercuts your own held-out evaluation.
4. C2 and C1: the familiarity proxy and the "surge" in counts.
5. C5, C10, C15 and C16: the three-category shares, the CI/CrI wording, "%" vs points, and "undeniable".
6. B7 and B17: add the per-field accuracy table, including Bolt.
7. C12: the framing-artifact caveat.
