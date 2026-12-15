# Reasons models for RQ3: findings and what to report

Last updated 2026-12-13. Every number here comes from `scripts/17_reasons_models.R`; its tables are in `data/models/reasons/tables/` (git-ignored with the rest of `data/`). Rebuild with `Rscript scripts/17_reasons_models.R`: about 6 minutes for data, descriptives and lme4, about 1–1.5 hours per brms fit (6 fits; run the two models in parallel, 4 cores each), and about 20 minutes for the pool step.

**Question.** Why do people feel the way they do? Which concerns and benefits come up most, which go with support and which with opposition, and has the mix shifted over time?

## Bottom line

1. **What comes up most (2025–26, share of stance-bearing comments):** water (15%), grid and power demand (13%), climate (12%), power bills (10%), land use (9%) and corporate power (9%; this one depends on the labeler). Jobs, noise and AI come next at 6–7% each. Tax breaks and tax revenue are each under 3%.
2. **Reasons on the opposition side** (odds of citing the reason, favorable vs unfavorable comments):
   - corporate power: OR 0.07, almost never cited by supporters
   - tax breaks for developers: 0.31
   - power bills: 0.49
   - climate: 0.74
   - grid: 0.86
3. **Reasons on the support side:**
   - local tax revenue: 1.90
   - water: 1.19. Supporters raise water mainly to rebut the concern ("the water doesn't disappear").
4. **Reasons both sides use equally: jobs (1.00) and noise (0.96).** Both are cited about twice as often by stance-taking comments as by neutral ones. They are what the two sides argue about, not what divides them.
5. **The mix shifted from local economics toward energy and AI:**
   - **Power bills** tripled, from 3% to 10% of comments (+6.4 points, 95% CI 4.5–8.3). The rise is almost entirely on the opposition side: unfavorable comments citing bills went from 1.7% to 10.7%.
   - **AI** went from almost never (0.5%) to 5–6%, already by 2024.
   - **Grid and climate** doubled in 2024 and stayed high.
   - **Jobs** halved (12% → 7%) on both sides. Supporters cited jobs in 22% of their comments in 2020–23 and in 9% in 2025–26.
   - **Tax revenue, tax breaks and land use** each lost 2–5 points of the mix.
6. **Directions are robust; sizes are not.** All three labelers agree on the direction of every support/opposition contrast. They disagree on magnitude, especially for corporate power, AI, land use and `other`. With only three labelers, that makes those four Rubin intervals wide enough to include 1.

## Data and outcome

|  |  |
|----|----|
| Unit | Comment the labeler gave a stance (favorable / unfavorable / neutral_mixed): every on-topic or related-context comment. No framing filter (unlike RQ2) |
| Outcome | Reason *r* cited (1/0), for 12 reasons stacked in long format (comment × reason) |
| Reasons modelled | energy_prices (power bills), grid_reliability, water, noise, land_use, jobs, taxes_revenue, tax_incentives (tax breaks for developers), climate, ai_link, corporate_power, other |
| Left out | `economic_competitiveness`: no labeler detected it on the gold set (0 of 7), so its labels are unvalidated. It is tabulated descriptively only (see below) |
| Comments per labeler | Haiku 51,038, MiMo 58,657, Ember 52,371 |
| Clusters | 338–340 threads in 92 subreddits |
| Predictors, each interacted with reason | stance (**neutral_mixed**, favorable, unfavorable); period (**2020–23**, 2024, 2025–26); community group (**general**, local, political, technical). Reference levels in bold |
| Estimation | Binomial counts per thread × period × group × stance cell, for each reason (989–993 cells × 12 = about 11,900 rows). Same likelihood as the comment × reason Bernoulli model |
| Denominator for every share | Stance-bearing comments. "Mix" = a reason's share of all reason mentions in that period |

**Why reason is the outcome and stance a predictor.** The codebook codes reasons "whether the commenter is for or against", so a reason can be cited on either side. With reason as the outcome, one model gives:
- **prevalence** from the reason intercepts;
- **the link to support or opposition** from reason × stance;
- **the shift** from reason × period.

A 2×2 odds ratio is symmetric, so "citing water goes with favorable" is the same quantity whichever variable is the outcome. The reverse model (stance on 12 reason flags) is included as an lme4 complement; see below.

## Models

| Model | Formula | What it answers |
|----|----|----|
| **main** | `k \| trials(n) ~ 0 + reason + reason:stance + reason:period + reason:group + (1 \| community/thread_id) + (1 \| reason:thread_id) + (1 \| reason:community)` | Prevalence, link to support or opposition, and the shift. **Primary** |
| **shift** | main + `reason:stance:period` | Did each side's own mix change? |
| lme4 main | the same as main, `glmer(nAGQ = 0)` | Frequentist check |
| lme4 stance | `unfavorable` (or `favorable`) `~ period + group + framing + 12 reason flags + (1 \| community/thread_id)`, comment level | Complement: the link to stance net of the other reasons cited |

**Random effects.** There are three:
- a **shared thread and subreddit intercept**, for threads that cite more reasons of every kind;
- a **reason × thread intercept**, for thread-specific topics, like the water-permit thread;
- a **reason × subreddit intercept**, for subreddit-specific topics.

The reason × thread SD is the largest by far, at 0.92–0.97 on the logit scale, against 0.57–0.59 for reason × subreddit, 0.28–0.35 for the thread and 0.09–0.11 for the subreddit. Which reasons come up depends mostly on the individual thread. A model without the reason × thread term would treat one water-permit thread with 500 comments as 500 independent observations about water.

**Priors.** Reason intercepts: Normal(−2.5, 1.5), centered on a rare reason. All other coefficients: Normal(0, 1.5). SDs: half-Student-t(3, 0, 1). These match RQ2, except for the intercept prior.

**Sampling.** CmdStan, 4 chains × 2,000 iterations (1,000 warmup), `adapt_delta` 0.95.

**Labelers and pooling.** One fit per labeler of record (Haiku, MiMo, Ember), pooled with Rubin's rules as in RQ2:
- **Coefficients and differences:** pooled on their own scale (logit, or percentage points).
- **Share levels:** pooled on the logit scale with the delta method, then back-transformed. With df ≈ 2, pooling on the probability scale gave intervals below 0%. Bolt is not used.

## Sampling diagnostics

All 6 fits:

| | Divergences | Tree-depth hits | Max R̂ | Min bulk / tail ESS | Run time |
|---|---|---|---|---|---|
| main (Haiku / MiMo / Ember) | 0 | 0 | 1.009 / 1.009 / **1.023** | 416–523 / 961–1,152 | 51–97 min |
| shift | 0 | 0 | 1.013 / 1.019 / 1.007 | 300–462 / 633–1,116 | 57–91 min |

- **The one R̂ above 1.02** is Ember `main`'s subreddit-intercept SD, a nuisance parameter close to zero (0.09–0.11). No coefficient has R̂ above 1.02.
- **Run time:** every chain hits about 255 leapfrog steps per iteration, because the step size is small (about 0.016). That's slow but clean. The Haiku fits took longer only because they shared cores with a duplicate run.
- **Posterior predictive check:** the observed median and 90th percentile of thread-level shares for each reason fall inside the predicted 90% interval in 31–35 of 36 reason × quantile checks per model. The misses are small:
  - Observed **median thread shares** for AI and corporate power are slightly above the intervals. The model spreads these reasons a little too evenly across threads.
  - **Climate q90** is slightly below the interval for MiMo.
- **lme4 vs brms:** the random-effect SDs agree to within 0.06 (reason × thread 0.91 vs 0.92).

Details: `brms_diagnostics.csv`, `brms_ppc.csv`.

## Results

All results below are standardized predicted shares (every observed cell set to the period or stance in question, keeping its own thread and subreddit effects) or odds ratios, pooled over Haiku, MiMo and Ember with Rubin's rules, with 95% CIs.

### 1. Which reasons come up most

| Reason | 2020–23 | 2024 | 2025–26 | Change, 2025–26 vs 2020–23 (pts) | OR, 2025–26 vs 2020–23 |
|---|---|---|---|---|---|
| water | 13.7 [10.1, 18.4] | 7.8 [5.5, 10.9] | **14.5** [12.0, 17.5] | +0.8 [−3.1, 4.6] | 1.10 (0.72–1.69) |
| grid_reliability | 6.1 [2.4, 14.5] | **16.3** [9.3, 27.1] | 13.2 [6.5, 24.8] | **+7.1** [4.6, 9.5] | 2.57 (1.59–4.17) |
| climate | 6.1 [3.5, 10.5] | **12.6** [5.2, 27.4] | 11.5 [3.5, 31.8] | +5.5 [−0.9, 12.0] | 2.19 (1.28–3.75) |
| energy_prices (power bills) | 3.1 [2.0, 4.8] | 6.7 [4.2, 10.5] | **9.6** [6.9, 13.1] | **+6.4** [4.5, 8.3] | **4.07** (2.52–6.58) |
| land_use | 11.5 [5.7, 21.8] | 7.0 [3.6, 13.2] | 9.0 [4.2, 18.0] | −2.6 [−6.7, 1.5] | 0.73 (0.45–1.19) |
| corporate_power | 4.7 [1.1, 17.7] | 5.0 [1.1, 19.6] | 8.6 [1.5, 36.9] | +4.0 [−0.9, 9.0] | 2.03 (1.23–3.33) |
| jobs | **12.1** [8.1, 17.6] | 10.4 [6.0, 17.5] | 6.7 [3.3, 13.4] | **−5.3** [−8.9, −1.7] | 0.49 (0.31–0.76) |
| other | 5.3 [0.9, 26.1] | 4.0 [1.1, 13.7] | 6.3 [1.6, 21.4] | +0.8 [−1.8, 3.3] | 1.23 (0.59–2.56) |
| noise | 5.8 [3.6, 9.2] | 2.2 [1.1, 4.6] | 6.1 [4.5, 8.4] | +0.3 [−1.9, 2.5] | 1.10 (0.62–1.97) |
| ai_link | 0.5 [0.2, 1.2] | 4.6 [2.0, 10.6] | 5.6 [1.9, 15.4] | +5.2 [−0.6, 11.0] | **14.5** (5.8–36.3) |
| tax_incentives (tax breaks) | 4.9 [3.4, 6.9] | 3.3 [2.3, 4.9] | 2.9 [1.8, 4.6] | −2.0 [−3.9, −0.1] | 0.56 (0.31–0.98) |
| taxes_revenue | 4.5 [2.8, 7.1] | 2.5 [1.5, 4.2] | 2.6 [1.5, 4.4] | −1.9 [−3.6, −0.2] | 0.55 (0.34–0.88) |

**Reading the table:**
- **Level intervals are wide; change intervals are narrow.** As in RQ2, the labelers disagree most about levels (Haiku and Ember code climate and grid more often than MiMo; Ember codes corporate power 12% of the time against 6–8%). Within each labeler, the change over time is consistent. For the shift, report changes and odds ratios. For "which comes up most", report the ranking and say it is a range.
- **AI's change interval crosses zero on the point scale while its odds ratio is 14.5.** It starts from 0.5%, so the odds ratio is precise while the point change inherits the wide 2025–26 level. It is the largest relative shift in the data. Its 2020–23 rate rests on a handful of comments.
- **The 2024 dip in water and noise and the 2024 peak in grid and climate** are period effects estimated across the 50 threads in 2024. The model can't separate them from the specific 2024 threads:
  - The two Three Mile Island / Microsoft threads (r/technology, r/stocks) hold about a quarter of 2024's grid and climate mentions (Haiku: 258 of 1,047).
  - Two Dominion / Virginia power-demand threads in r/nova hold another 17%.

  So "2024" largely means "the year of the nuclear-restart news".

### 2. Which reasons go with support and which with opposition

| Reason | P(cited \| favorable) | P(cited \| neutral) | P(cited \| unfavorable) | OR favorable vs unfavorable | Labeler share of variance |
|---|---|---|---|---|---|
| corporate_power | 0.9 | 7.3 | 11.3 | **0.07** (0.01–0.32) | 0.90 |
| other | 2.5 | 4.8 | 8.7 | 0.23 (0.04–1.23) | 0.95 |
| tax_incentives | 1.5 | 2.3 | 4.2 | **0.31** (0.24–0.41) | 0.33 |
| energy_prices | 6.6 | 7.0 | 11.3 | **0.49** (0.40–0.59) | 0.51 |
| land_use | 8.0 | 7.0 | 11.2 | 0.64 (0.26–1.57) | 0.95 |
| ai_link | 5.4 | 3.0 | 7.8 | 0.67 (0.37–1.20) | 0.88 |
| climate | 9.6 | 10.6 | 12.2 | **0.74** (0.67–0.82) | 0.13 |
| grid_reliability | 11.1 | 13.5 | 12.5 | **0.86** (0.74–0.99) | 0.50 |
| noise | 7.0 | 4.0 | 7.2 | 0.96 (0.66–1.40) | 0.78 |
| jobs | 8.7 | 5.1 | 8.7 | 1.00 (0.80–1.24) | 0.65 |
| water | 17.0 | 11.5 | 15.2 | **1.19** (1.03–1.39) | 0.58 |
| taxes_revenue | 4.9 | 1.9 | 2.8 | **1.90** (1.11–3.24) | 0.82 |

**The same contrast for each labeler** (posterior mean, 95% CrI). These show that every direction agrees:

| Reason | Haiku | MiMo | Ember |
|---|---|---|---|
| corporate_power | 0.07 [0.05, 0.09] | 0.04 [0.03, 0.06] | 0.09 [0.07, 0.11] |
| other | 0.23 [0.19, 0.27] | 0.16 [0.13, 0.20] | 0.33 [0.28, 0.38] |
| land_use | 0.57 [0.51, 0.63] | 0.58 [0.52, 0.64] | 0.80 [0.73, 0.87] |
| ai_link | 0.59 [0.52, 0.67] | 0.64 [0.57, 0.72] | 0.77 [0.70, 0.85] |
| taxes_revenue | 1.64 [1.43, 1.89] | 2.11 [1.84, 2.43] | 1.98 [1.72, 2.28] |

**Reading the tables:**
- **Three kinds of reason:**
  - **Opposition reasons** are corporate power, tax breaks, power bills, `other` (surveillance, e-waste, AI-bubble risk), land use and AI. Supporters almost never raise them.
  - **Support reasons** are local tax revenue and, more weakly, water.
  - **Contested reasons** are jobs and noise, cited equally by both sides and about twice as often as by neutral comments. Grid and climate sit close to this group. Both sides discuss power demand: supporters argue the grid can handle it, opponents that it can't.
- **Water** is the most-cited reason on *both* sides. Its slight lean to the support side reflects rebuttals. The codebook codes "water doesn't disappear lol" as favorable with reason water.
- **Within-labeler intervals are tight** (n ≈ 50,000). The Rubin intervals are wide where the labelers disagree on size (labeler share of variance 0.88–0.95, df about 2–3). For land use, AI and `other`, each labeler on its own clearly puts the reason on the opposition side, but the pooled interval includes 1. The paper should say "every labeler places it on the opposition side; the size is uncertain", not "no association".

**Complement: stance on the reasons cited, net of each other** (lme4, comment level, RQ2 sample, pooled; `lme4_stance_pooled.csv`):
- **Favorable vs not:** more likely with tax revenue (OR 2.69), water (1.43) and jobs (1.28). Less likely with corporate power (0.08), tax breaks (0.38), power bills (0.64), grid (0.79) and climate (0.80).
- **Unfavorable vs not:** every within-labeler estimate is positive except grid and tax revenue. Most Rubin intervals include 1, again because of labeler magnitude (labeler share of variance 0.76–0.99).

This confirms the pattern above, holding the other reasons constant.

### 3. Has the mix shifted?

Mix = a reason's share of all reason mentions (shares sum to 100% per period). Pooled change, 2025–26 vs 2020–23, in points:

| Up | | Down | |
|---|---|---|---|
| power bills | **+5.9** [3.9, 7.9] | jobs | **−8.4** [−12.6, −4.1] |
| grid | +5.8 [2.4, 9.3] | land use | −5.4 [−9.5, −1.2] |
| AI | +5.2 [1.3, 9.2] | tax breaks | −3.2 [−6.2, −0.3] |
| climate | +4.1 [−0.0, 8.3] | tax revenue | −3.0 [−5.1, −0.9] |
| corporate power | +2.9 [0.2, 5.6] | water | −2.5 [−6.6, 1.7] |

**Each side's own mix** (`shift` model; share of comments on that side citing the reason, 2020–23 → 2025–26):

| Reason | Favorable comments | Unfavorable comments | OR 2025–26 vs 2020–23, favorable / unfavorable |
|---|---|---|---|
| energy_prices | 3.1 → 8.5 | **1.7 → 10.7** | 4.2 (2.2–8.1) / **12.4** (5.9–25.7) |
| ai_link | 0.5 → 6.9 | 0.4 → 7.2 | 24 (4–133) / 28 (7–101) |
| grid_reliability | 5.5 → 13.7 | 5.7 → 11.2 | 3.7 (1.5–9.4) / 2.8 (1.6–4.8) |
| climate | 6.2 → 11.8 | 8.6 → 11.0 | 2.7 (1.3–5.8) / 1.7 (1.0–3.2) |
| jobs | **22.3 → 9.3** | 17.1 → 7.0 | 0.42 (0.24–0.72) / 0.40 (0.23–0.68) |
| taxes_revenue | 9.5 → 5.6 | 5.4 → 2.2 | 0.69 (0.40–1.22) / 0.45 (0.23–0.88) |
| tax_incentives | 4.6 → 1.5 | 7.6 → 3.4 | 0.37 (0.19–0.73) / 0.49 (0.25–0.96) |
| water | 17.0 → 21.2 | 13.7 → 13.6 | 1.9 (1.0–3.6) / 1.3 (0.8–2.2) |

**Reading the shift:**
- **The early debate was about local economics.** Jobs, land, tax revenue and tax breaks were what both sides talked about.
- **By 2025–26 it is about energy and AI.**
- **Power bills are the clearest new opposition argument.** Among unfavorable comments the share rose about sixfold, against about threefold among favorable ones.
- **Supporters lost their main argument.** Jobs fell from 22% to 9% of favorable comments, and tax revenue also declined. Water became supporters' most-cited reason (21%), mostly as rebuttal.

### Community groups (main model, OR vs general subreddits)

- **Local subreddits (state and city)** are much more likely to cite the local-economy reasons and power bills:
  - tax breaks 4.7 (2.9–7.8), tax revenue 4.2 (2.5–6.9), jobs 4.2 (2.4–7.2)
  - power bills 3.5 (2.2–5.6), water 2.2 (1.4–3.6)

  They are less likely to cite AI (0.50) and noise (0.45).
- **Technical subreddits** rarely cite climate (0.10, 0.02–0.41) or land use (0.26). This rests on 9 threads.

## economic_competitiveness (descriptive only)

1–2% of stance-bearing comments (Haiku 660, MiMo 417, Ember 875), flat across periods. 40–57% of the comments citing it are favorable, against 16–20% unfavorable. It is the most support-leaning reason of all. But no labeler found it in any of the 7 gold comments the human coders marked, so treat these as the labelers' reading, not a validated measure. Report it in one sentence with that caveat, or merge it into `other` for tables.

## Recommendations for the paper

### What to report

**Main text**

1. **One figure for "what comes up and has it shifted":** standardized prevalence by period for the 12 reasons (`shares_rubin.csv`, `by = period`, `what = prevalence`), ordered by 2025–26 level, with each labeler as a faint point. Or a slope chart of the mix, 2020–23 → 2025–26.
2. **One figure or table for support vs opposition:** P(cited | favorable) against P(cited | unfavorable) per reason, with the pooled odds ratio. A dot plot with two dots per reason reads well.
3. **Headline sentences:** see the wording below.
4. **One sentence on robustness:** every labeler agrees on every direction, and the uncertainty is in the magnitude.

**Appendix**

- The full table of pooled main-model odds ratios (stance, period, group).
- The per-labeler table.
- The `shift` model's each-side table.
- The lme4 complement (stance on reasons).
- Diagnostics and posterior predictive check.
- Descriptive shares (`desc_prevalence.csv`).

### Results sentences (adapt)

> Across 2020–2026, the most frequently cited considerations were water, grid capacity and climate, followed by electricity prices and land use. Reasons divided sharply by side: commenters opposed to data centers far more often cited corporate power (odds ratio, favorable vs unfavorable, 0.07, 95% CI 0.01–0.32), tax breaks for developers (0.31, 0.24–0.41) and electricity bills (0.49, 0.40–0.59), while supporters more often cited local tax revenue (1.90, 1.11–3.24). Jobs and noise were cited equally by both sides, and water was the most-cited reason among supporters and opponents alike, often to rebut the other side.

> The mix of reasons shifted from local economics toward energy and AI. Between 2020–23 and 2025–26, the share of comments citing electricity prices tripled (3% to 10%; +6.4 points, 95% CI 4.5–8.3), driven by opponents, and AI went from almost never to 6% of comments. Jobs fell from 12% to 7% (−5.3 points, −8.9 to −1.7); among supporters, jobs dropped from 22% to 9% of favorable comments.

### Conventions

Same as RQ2:
- **Scale:** percentage points in the text, odds ratios in tables.
- **Intervals:** "95% CI" for Rubin intervals.
- **Which share:** say "standardized to the observed threads" for every share.
- **Not causal:** say "was cited more often", not "drove opposition". Reasons and stance are measured together, so neither causes the other in this design.

### What not to say

- **"Land use / AI / `other` are not associated with opposition."** Each labeler places them on the opposition side. Only their size is uncertain.
- **"Corporate power concerns doubled."** The direction holds for every labeler, but Ember codes it almost twice as often as MiMo, so its level and change are the least reliable in the table.
- **A precise ranking of the top three** (water, grid, climate). Their level intervals overlap heavily. Say "the most frequent were water, grid and climate".
- **"Economic competitiveness is a major support argument"** as a measured fact (unvalidated; see above).
- **"Water is a support reason"** without the rebuttal caveat.

### Limitations to state

1. **Reason accuracy is modest:** micro-F1 0.65–0.68 against the gold set. Land use, corporate power, AI and the two tax reasons are below 0.75 F1 for at least one labeler, on 3–8 test cases each. Prevalence levels have not yet been corrected with the gold-set confusion matrices. Contrasts and changes are less affected than levels.
2. **Reasons and stance come from the same labeler,** so their errors are correlated, as with framing in RQ2. This can inflate the support/opposition contrasts. A check that pairs one labeler's stance with another's reasons has not been run yet.
3. **Only three labelers:** reasons where they disagree on magnitude get df ≈ 2–3, so those intervals are wide. That is honest, but a fourth comparable labeler or gold-set calibration would narrow them.
4. **Few early threads:** 2020–23 rests on 41 threads and 2024 on 50. AI's 2020–23 rate rests on a handful of comments. Period effects can't be separated from the specific threads of each period (for example, the 2024 nuclear-deal threads).
5. **Within-comment dependence:** aggregating to cells ignores that one comment can cite several reasons. This does not bias any single reason's estimates, but contrasts *between* reasons (water vs grid prevalence) treat them as independent.

## Files

| Path | What |
|----|----|
| `scripts/17_reasons_models.R` | All steps: data, descriptives, lme4, brms, pooling |
| `data/models/reasons/cells_<labeler>.csv` | Long-format counts per thread × period × group × stance × reason |
| `data/models/reasons/fits/<model>_<labeler>.rds` | brms fits (6, about 175 MB each) |
| `tables/desc_prevalence.csv` | Raw shares by period and stance, and stance among comments citing each reason |
| `tables/lme4_main.csv`, `lme4_stance.csv`, `lme4_stance_pooled.csv` | lme4 check and the stance-on-reasons complement |
| `tables/brms_coefs.csv` | Every fixed effect, SD and derived contrast, per model × labeler |
| `tables/pooled_coefs.csv` | Rubin's rules on all coefficients and contrasts (`d_<reason>:fav_minus_unf`, `d_<reason>:p2526_in_<side>`) |
| `tables/shares.csv` | Per-labeler standardized shares: by period, by stance, by stance × period (`shift`), and the mix |
| `tables/shares_rubin.csv` | The same, pooled with Rubin's rules (levels on the logit scale). Use these in the paper |
| `tables/brms_diagnostics.csv`, `brms_ppc.csv` | Sampling diagnostics and posterior predictive check |
