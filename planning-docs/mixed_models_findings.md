------------------------------------------------------------------------

editor_options: markdown: wrap: sentence ---

# Mixed-effects models for RQ2: findings and what to report

Last updated 2026-12-12. Every number here comes from `scripts/16_mixed_models.R`; its tables are in `data/models/tables/` (git-ignored with the rest of `data/`). Rebuild with `Rscript scripts/16_mixed_models.R` (about 50 minutes on 4 cores), plus `--step cv` for the cross-validation (about 1 hour).

## Bottom line

1.  **Unfavorable stance rose sharply in 2025–26 and did not change measurably in 2024.** This holds for every labeler, every random-effects structure, and both lme4 and brms. With the primary model, pooled over the three labelers of record, the odds of an unfavorable comment were **2.8 times** those of 2020–23 (95% interval 1.7–4.9). The unfavorable share rose by about **22 percentage points** (from 22% to 45% of stance-bearing comments; Rubin 95% interval 12–32). For 2024 the odds ratio is 1.18 (0.86–1.61), a change of +3 points (−4 to +9).
2.  **The rise happened in every subreddit we can measure.** Of the 29–30 subreddits with threads both before and after 2025, all have a positive estimated rise. It is largest in r/politics, r/technology, r/news and the Midwest state subreddits, and smallest in r/energy, r/Atlanta and r/oregon.
3.  **Comments framed around a specific local facility are more often unfavorable than nationally framed ones** (odds ratio 1.8, 1.4–2.3), in nearly every thread. The effect is weaker in threads that are negative overall. Most of its uncertainty comes from the labeler, not from sampling.
4.  **Ignoring the clustering gives wrong answers, not just intervals that are too narrow.** A plain logit says political subreddits are *more* negative (+0.45 on the logit scale). Once threads are accounted for, the effect is about zero or negative.
5.  **Primary model: `combt`, pooled over Haiku, MiMo and Ember with Rubin's rules.** The other five models are robustness checks, and they all tell the same story.

## Data and outcome

|  |  |
|----|----|
| Unit | Comment, among those the labeler gave both a stance (favorable / unfavorable / neutral_mixed) and a framing (local / regional / national) |
| Outcome | 1 = unfavorable, 0 = favorable or neutral_mixed |
| Comments per labeler | Haiku 51,038, MiMo 58,657, Ember 52,371, Bolt 51,308 |
| Clusters | 338–340 threads in 92 subreddits; 29–30 subreddits have threads both before and after 2025 |
| Predictors | Period (**2020–23**, 2024, 2025–26); community group (**general**, local, political, technical); framing (**national**, regional, local). Reference levels in bold |
| Estimation | Binomial counts per thread × period × group × framing cell (955–976 cells). This is the same likelihood as the comment-level model, because every predictor is categorical |

Each labeler has its own sample: a comment enters only if that labeler gave it a stance and a framing. The samples therefore differ by labeler (MiMo assigns more stances), which is part of the variation between labelers.

## Models

| Model | Random effects | What it tests |
|----|----|----|
| naive | none (`glm`) | Shows what goes wrong when clustering is ignored |
| lme4 nested | `(1 \| community/thread_id)` | Frequentist check of `base` |
| **base** | `(1 \| community/thread_id)` | Comments clustered in threads, threads in subreddits |
| **tdist** | Student-t intercepts (df = 4) for subreddit and thread | Whether a few extreme threads drive the results |
| **pslope** | `(1 + p2526 \| community) + (1 \| thread_id)` | Whether the 2025–26 rise differs by subreddit |
| **fslope** | `(1 \| community) + (1 + floc \| thread_id)` | Whether the local-framing effect differs by thread |
| **combn** | pslope + fslope, normal random effects | Both slopes together |
| **combt** | pslope + fslope, Student-t random effects (df = 4) | Both slopes, robust to extreme threads. **Primary** |

**Priors (brms):**

- coefficients: Normal(0, 1.5)
- intercept: Student-t(3, 0, 2.5)
- random-effect SDs: half-Student-t(3, 0, 1)
- correlations: LKJ(2)

**Sampling:** CmdStan, 4 chains × 3,000 iterations (1,000 warmup), `adapt_delta` 0.95–0.97. In an exploratory run (not part of the script), refitting `base` on Haiku labels with much wider priors (Normal(0, 5), half-t(3, 0, 2.5)) moved no estimate by more than 0.05.

**Why the t models fix df at 4.** With df estimated, the data barely identify it (thread df 90% interval 5–43). The sampler then fails: Rhat 1.2–1.4, effective sample size about 10. With df fixed at 4 (clearly heavy-tailed), sampling is clean. Treat the t models as a check of whether heavy tails change the conclusions, not as an estimate of how heavy the tails are.

**Labelers.** Haiku, MiMo and Ember are the labelers of record and are fitted with every model. Bolt has significantly lower accuracy on the test set, so it gets only `base`, as a diagnostic.

## Sampling diagnostics

All 19 brms fits passed:

- **Divergences:** 0 for the normal models; 1–6 out of 8,000 for the t models.
- **Tree depth:** no fit hit the maximum.
- **Rhat:** ≤ 1.02 everywhere. The worst parameters are the subreddit slope SD and its correlation (Rhat ≤ 1.015 and ≤ 1.02).
- **Effective sample size:** bulk ≥ 322, tail ≥ 623.

**Predicted vs. observed thread shares.** The observed 10th, 50th and 90th percentiles of thread-level unfavorable shares fall inside the predicted 90% intervals for Haiku, MiMo and Bolt. For Ember they sit at the edges: under `base`, the observed q10 and q90 fall just outside the interval (tail probabilities 1.6% and 2.0%). `combt` moves the replicates partly toward the observed values (3.1% and 4.0%). These tail probabilities move by a few tenths of a point between runs of the pool step, because the replicates are simulated. There is mild residual tail misfit for Ember. It does not affect the coefficients.

Details: `data/models/tables/brms_diagnostics.csv` and `brms_ppc.csv`.

## Results by model

### Naive logit vs. lme4 (Haiku shown; logit scale, SE in parentheses)

| Term            | Naive           | Thread only  | Thread in subreddit |
|-----------------|-----------------|--------------|---------------------|
| 2024            | 0.10 (0.06)     | 0.12 (0.15)  | 0.07 (0.15)         |
| 2025–26         | 1.00 (0.04)     | 0.92 (0.11)  | 0.82 (0.12)         |
| local group     | 0.02 (0.02)     | 0.16 (0.08)  | 0.21 (0.11)         |
| political group | **0.45 (0.06)** | −0.27 (0.26) | −0.18 (0.30)        |
| technical group | −0.79 (0.08)    | −1.28 (0.28) | −1.19 (0.31)        |
| local framing   | 0.65 (0.02)     | 0.61 (0.03)  | 0.60 (0.03)         |

- **Standard errors** are 3–5 times too small in the naive model.
- **Political group:** the naive estimate flips sign. A few large, very negative political threads dominate it.
- **Variance split:** threads account for most of the clustering (variance 0.18–0.29), subreddits for less (0.06–0.10). The latent-scale ICC is 0.07–0.10.
- **lme4 vs. brms:** lme4 and `base` agree to within 0.01.

### base (brms; 95% credible intervals)

| Term | Haiku | MiMo | Ember |
|----|----|----|----|
| 2024 | 0.06 [−0.23, 0.36] | 0.14 [−0.16, 0.44] | 0.09 [−0.20, 0.40] |
| 2025–26 | 0.81 [0.58, 1.05] | 1.06 [0.82, 1.30] | 1.10 [0.86, 1.35] |
| local group | 0.22 [−0.03, 0.47] | 0.30 [0.06, 0.55] | 0.18 [−0.05, 0.41] |
| political group | −0.17 [−0.79, 0.46] | 0.01 [−0.60, 0.60] | −0.15 [−0.74, 0.45] |
| technical group | −1.15 [−1.79, −0.53] | −1.51 [−2.18, −0.85] | −1.46 [−2.11, −0.81] |
| regional framing | 0.12 [0.06, 0.18] | 0.10 [0.04, 0.16] | 0.18 [0.12, 0.24] |
| local framing | 0.60 [0.55, 0.65] | 0.54 [0.50, 0.59] | 0.66 [0.61, 0.71] |
| SD between subreddits | 0.34 [0.18, 0.52] | 0.34 [0.19, 0.51] | 0.27 [0.12, 0.44] |
| SD between threads | 0.50 [0.44, 0.56] | 0.52 [0.47, 0.59] | 0.54 [0.48, 0.61] |

**Bolt** (diagnostic only): 2025–26 is 0.91 [0.70, 1.11], consistent with the others. For 2024 it gives 0.31 [0.05, 0.57], P(\> 0) = 0.99, the only labeler whose 2024 interval excludes zero. Its regional-framing effect is also much larger (0.36). Both fit its known error pattern: too many comments labeled local, and related-context comments labeled unfavorable. Do not use Bolt as evidence for a 2024 shift.

### tdist (heavy-tailed intercepts)

- **2025–26, framing and 2024:** about unchanged; 2024 rises slightly (0.13–0.20, all intervals include zero).
- **Technical group:** shrinks for every labeler (Haiku −1.15 → −0.76, MiMo −1.51 → −1.27, Ember −1.46 → −1.16) and its intervals widen. Only 9 technical threads exist, and a few very favorable ones were pulling the group mean down.
- **Political group:** turns more negative (−0.33 to −0.59). Its intervals still include zero.
- **Random-effect SDs:** smaller (thread 0.39–0.41, subreddit 0.19–0.23), because the tails absorb the extreme clusters.

### pslope (2025–26 effect varies by subreddit)

- **Fixed effects:** almost unchanged; the 2025–26 effect is now the average rise across subreddits (0.85–1.13).
- **Slope SD:** 0.44–0.46 [0.11, 0.78], with the normal distribution assumed.
- **Starting level vs. rise:** the correlation is negative but very uncertain (−0.21 to −0.43, intervals roughly −0.9 to +0.6).
- **Per subreddit:** every subreddit that spans the periods shows a positive rise (`subreddit_slopes.csv`).

### fslope (local-framing effect varies by thread)

- **Thread SD of the local-framing effect:** 0.37–0.55, clearly above zero for every labeler.
- **Correlation with the thread intercept:** −0.30 to −0.41, with intervals that exclude zero. In threads that are negative overall, local and national comments differ less.
- **Uncertainty:** the interval on the average local-framing effect widens from about ±0.05 to ±0.09. The models without this slope treat each comment as independent evidence for the framing contrast, which overstates its precision.

### combn (both slopes, normal)

Same as pslope and fslope combined; nothing new interacts. The local group is now significant for all three labelers (0.28–0.37), but this disappears again under combt.

### combt (both slopes, Student-t) — primary model

| Term | Haiku | MiMo | Ember |
|----|----|----|----|
| 2024 | 0.13 [−0.15, 0.42] | 0.18 [−0.14, 0.49] | 0.18 [−0.14, 0.51] |
| 2025–26 | 0.88 [0.64, 1.13] | 1.11 [0.85, 1.39] | 1.14 [0.89, 1.43] |
| local group | 0.23 [−0.00, 0.46] | 0.29 [0.05, 0.55] | 0.19 [−0.03, 0.44] |
| political group | −0.35 [−1.02, 0.37] | −0.22 [−0.85, 0.51] | −0.44 [−1.07, 0.26] |
| technical group | −0.79 [−1.59, −0.10] | −1.35 [−2.27, −0.56] | −1.26 [−2.24, −0.42] |
| regional framing | 0.14 [0.08, 0.20] | 0.10 [0.04, 0.16] | 0.18 [0.12, 0.25] |
| local framing | 0.61 [0.51, 0.70] | 0.51 [0.44, 0.59] | 0.63 [0.54, 0.72] |
| SD subreddit intercept | 0.22 [0.04, 0.44] | 0.25 [0.07, 0.46] | 0.21 [0.02, 0.45] |
| SD subreddit 2025–26 slope | 0.21 [0.01, 0.49] | 0.24 [0.01, 0.53] | 0.24 [0.02, 0.53] |
| SD thread intercept | 0.40 [0.34, 0.46] | 0.41 [0.35, 0.48] | 0.42 [0.35, 0.48] |
| SD thread local-framing slope | 0.44 [0.35, 0.53] | 0.30 [0.23, 0.37] | 0.37 [0.29, 0.45] |
| Correlation, thread intercept × framing slope | −0.36 [−0.55, −0.15] | −0.27 [−0.49, −0.02] | −0.33 [−0.53, −0.10] |

- **Subreddit slope SD:** halves compared with pslope (0.44 → 0.21–0.24), and its interval reaches almost to zero. Much of the apparent variation in the rise across subreddits came from a few unusual subreddits. The rise is more uniform than pslope suggested.
- **Per subreddit (combt):**
  - **Smallest rises:** r/energy, r/Atlanta, r/oregon or r/Columbus (0.50–0.71).
  - **Largest rises:** r/politics, r/technology, r/news, r/Indiana and r/Ohio (up to 1.32–1.53).
  - In 28 of 29 subreddits (Haiku) and in all of them for MiMo and Ember, P(rise \> 0) exceeds 0.9.

## Pooling across labelers

Each labeler's labels are one fallible measurement of the true stance. Rubin's rules treat the three fits like multiple imputations:

- total variance = within-model variance + (1 + 1/3) × between-labeler variance;
- t reference distribution with Barnard–Rubin-style degrees of freedom.

The simpler alternative, stacking equal numbers of posterior draws, omits the (1 + 1/M) factor and the t quantile. With three labelers it is noticeably narrower.

**combt pooled over Haiku, MiMo and Ember (logit scale):**

| Term | Estimate | Rubin 95% CI | Odds ratio (Rubin CI) | Stacked 95% CrI | Share of variance from labeler | df |
|----|----|----|----|----|----|----|
| 2024 | 0.16 | [−0.16, 0.48] | 1.18 (0.86–1.61) | [−0.15, 0.48] | 4% | \>100 |
| **2025–26** | **1.04** | **[0.51, 1.58]** | **2.84 (1.66–4.86)** | [0.70, 1.38] | 61% | 5.4 |
| local group | 0.24 | [−0.03, 0.50] | 1.27 (0.97–1.66) | [−0.00, 0.50] | 17% | 68 |
| political group | −0.33 | [−1.07, 0.40] | 0.72 (0.34–1.49) | [−1.01, 0.40] | 13% | 126 |
| technical group | −1.13 | [−2.31, 0.05] | 0.32 (0.10–1.05) | [−2.17, −0.24] | 39% | 13 |
| regional framing | 0.14 | [−0.00, 0.28] | 1.15 (1.00–1.33) | [0.06, 0.23] | 65% | 4.7 |
| **local framing** | **0.58** | **[0.35, 0.82]** | **1.79 (1.41–2.27)** | [0.46, 0.70] | 73% | 3.8 |

**The same terms under every model** (Rubin estimate [95% CI]):

| Model | 2024 | 2025–26 | technical | local framing |
|----|----|----|----|----|
| lme4 nested | 0.10 [−0.21, 0.42] | 1.00 [0.42, 1.58] | −1.42 [−2.24, −0.59] | 0.60 [0.34, 0.87] |
| base | 0.10 [−0.21, 0.41] | 0.99 [0.40, 1.58] | −1.37 [−2.20, −0.54] | 0.60 [0.34, 0.86] |
| tdist | 0.17 [−0.14, 0.49] | 1.00 [0.45, 1.55] | −1.06 [−2.15, 0.03] | 0.61 [0.34, 0.87] |
| pslope | 0.13 [−0.19, 0.44] | 1.03 [0.44, 1.61] | −1.34 [−2.18, −0.50] | 0.60 [0.34, 0.86] |
| fslope | 0.09 [−0.23, 0.41] | 0.99 [0.44, 1.54] | −1.39 [−2.16, −0.62] | 0.57 [0.36, 0.78] |
| combn | 0.11 [−0.21, 0.43] | 1.03 [0.45, 1.60] | −1.35 [−2.17, −0.52] | 0.57 [0.36, 0.77] |
| **combt** | 0.16 [−0.16, 0.48] | 1.04 [0.51, 1.58] | −1.13 [−2.31, 0.05] | 0.58 [0.35, 0.82] |

**Reading the pooled results:**

- **Where the uncertainty comes from:** the 2025–26 effect and the framing effects are dominated by disagreement between labelers (61–89% of the variance), not by sampling. More data would not narrow them much; better labels (gold-set calibration) would. The 2024 and community-group effects are dominated by sampling, and there the labeler barely matters.
- **Low degrees of freedom:** with only three labelers, the effects the labelers disagree on get few degrees of freedom (3.8–5.4), so the t quantile is large (about 2.6). That is why the Rubin intervals for 2025–26 and framing are much wider than the stacked ones.
- **Rubin vs. stacked:** the two methods differ on two conclusions. Under Rubin, regional framing and (under combt and tdist) the technical group touch zero; under stacking they don't. Everything else agrees.

## Predicted shares by period

`shares.csv` gives two kinds of predicted share. They answer different questions, and both are valid.

- **Standardized** (all models): every observed cell is assigned to each period in turn, keeping its own fitted thread and subreddit effects, and shares are weighted by comment count. This answers "what share of these threads' comments would be unfavorable in period p". Large threads, especially r/technology with about 30% of the comments, weigh heavily. The intervals cover only the uncertainty about these specific threads, not about new ones.
- **Population-averaged** (base only): the share for a typical new thread in a typical subreddit, averaging over the fitted thread and subreddit variation. This is the right estimand for "Reddit discussion in general". Within one labeler its intervals are wider than the standardized ones; after pooling, disagreement between labelers dominates both.

**Pooling.** The shares and changes are pooled with Rubin's rules (`shares_rubin.csv`), like the coefficients: each labeler's posterior mean and SD of the share, total variance W + (1 + 1/3) B, t quantile with Rubin's df. The `pooled_HME` rows in `shares.csv` are stacked draws and are narrower; they are shown in the last column for comparison only. Use the Rubin intervals in the paper, so the percentage-point change and the odds ratio rest on the same pooling.

| Pooled over Haiku, MiMo, Ember (Rubin 95% CI) | 2020–23 | 2024 | 2025–26 | 2025–26 change | 2024 change | 2025–26 change, stacked |
|----|----|----|----|----|----|----|
| combt, standardized | 22.5% [11.5, 33.4] | 25.1% [15.3, 35.0] | 44.8% [38.1, 51.4] | **+22.3 pts [12.5, 32.1]** | +2.7 [−4.1, 9.4] | [15.8, 27.7] |
| base, standardized | 24.6% [13.1, 36.0] | 26.3% [15.1, 37.5] | 44.8% [38.4, 51.2] | +20.2 [10.1, 30.3] | +1.7 [−3.8, 7.3] | [14.0, 25.2] |
| base, population-averaged | 21.3% [10.5, 32.1] | 22.8% [12.7, 32.9] | 39.8% [35.9, 43.7] | **+18.5 pts [10.1, 27.0]** | +1.6 [−3.4, 6.5] | [12.9, 23.3] |

**Reading the Rubin share intervals:**

- **The 2025–26 change** is dominated by labeler disagreement (62% of the variance under combt, df 5.1), as for the 2025–26 coefficient (61%, df 5.4). The interval widens from 12 to 20 points but stays far from zero.
- **The 2024 change** is almost all sampling uncertainty (labeler share 1%), so Rubin and stacking agree.
- **The 2025–26 level** has df ≈ 2: within one labeler it is pinned down tightly by the many 2025–26 comments, so nearly all its variance is the spread between the three labelers (combt: 43.4–46.2%), and with M = 3 the t quantile is about 4.3. Report the level without overinterpreting its interval width; the change is the quantity of interest.
- **The early-period levels** are wide (about ±11 points) because the labelers disagree most about how unfavorable 2020–23 was (combt: Haiku 25.5%, MiMo 22.3%, Ember 19.6%).

**By labeler:**

- **combt standardized 2025–26 change:** Haiku +19.3, MiMo +23.9, Ember +23.7 points.
- **base population-averaged 2025–26 change:** Haiku +15.9, MiMo +19.7, Ember +19.9 points.
- **Bolt, 2024:** +5.4 points [0.9, 10.0] population-averaged, the outlier again.

## Model comparison: 10-fold cross-validation by thread (Haiku)

Folds hold out whole threads, which tests prediction for unseen threads. Held-out threads were predicted by resampling the fitted thread effects (`sample_new_levels = "uncertainty"`) for every model, so the normal and t models are compared on equal terms.

| Model     | elpd    | vs combt        | vs base         |
|-----------|---------|-----------------|-----------------|
| **combt** | −2544.7 | 0               | +20.4 (SE 12.9) |
| combn     | −2551.0 | −6.3 (SE 6.7)   | +14.1 (SE 10.3) |
| pslope    | −2554.3 | −9.6 (SE 7.7)   | +10.8 (SE 9.7)  |
| tdist     | −2555.1 | −10.3 (SE 9.5)  | +10.0 (SE 8.0)  |
| fslope    | −2557.3 | −12.6 (SE 8.3)  | +7.8 (SE 6.7)   |
| base      | −2565.1 | −20.4 (SE 12.9) | 0               |

- **The ranking is coherent:** both combined models beat each single structure, and t beats normal.
- **The gaps are not decisive:** combt beats base by 1.6 standard errors and the other models by 0.9–1.5.
- **Run-to-run noise:** an earlier exploratory run with the same folds gave the same ranking, with values within 1.4 points for five models. For base it gave −2580.4, 15 points lower. Treat base's gap as uncertain beyond its SE; either way, base predicts worst.
- **Why combt is primary anyway:** it is the most honest about the clustering, it gives the most conservative technical-group interval, and its main estimates match every simpler model. Predictive gains alone don't justify it.

## Recommendations for the paper

### What to report

**Main text**

1.  **One model table:** combt, pooled over Haiku, MiMo and Ember with Rubin's rules. Give odds ratios with 95% CIs for every fixed effect, the random-effect SDs and correlations (pooled means with stacked 95% CrIs are fine for these), and n (comments, threads, subreddits). Use the combt pooled table above.
2.  **One figure:** predicted share of unfavorable comments by period. Show the pooled combt standardized share with Rubin 95% intervals (`shares_rubin.csv`), with each labeler's estimate as a faint point beside it, so readers can see how much the labelers disagree.
3.  **The headline sentence**, with the percentage-point change and the odds ratio. See the wording below.
4.  **One sentence on heterogeneity:** the rise appears in every subreddit we can measure. Optionally add a small forest plot of the subreddit rises in the appendix.
5.  **One sentence on the framing effect**, including that it varies across threads and is mostly labeler uncertainty.

**Appendix / supplement**

1.  **Robustness table:** the 2024, 2025–26, technical and local-framing rows for all seven models (the "same terms under every model" table above). This is the strongest robustness evidence: the conclusions don't depend on the model.
2.  **Per-labeler combt table:** shows that each labeler alone gives the same answer.
3.  **Naive vs. mixed comparison** for the political group, to justify the mixed model.
4.  **Population-averaged shares** from base (21% → 23% → 40%).
5.  **Sampling diagnostics** (one line per fit: divergences, max Rhat, min ESS), the posterior predictive check, and the prior-sensitivity result.
6.  **Cross-validation table.**
7.  **Bolt's results**, labeled as a diagnostic: a weaker labeler that over-labels local framing finds a 2024 effect the stronger labelers don't.

### How to report it

**Methods paragraph (adapt):**

> We modeled whether a stance-bearing comment was unfavorable using Bayesian multilevel logistic regression (brms 2.23, CmdStan 2.40) with fixed effects for period (2020–23, 2024, 2025–26), community group and geographic framing. Comments are nested in threads and threads in subreddits. The primary model allows the 2025–26 effect to vary across subreddits and the local-framing effect to vary across threads, with Student-t (df = 4) random effects to limit the influence of atypical threads. Priors were weakly informative (Normal(0, 1.5) on coefficients, half-Student-t(3, 0, 1) on standard deviations, LKJ(2) on correlations); results were insensitive to wider priors. We fitted the model separately to labels from each of three LLM annotators (Claude Haiku 5.5, MiMo-V2.6-Flash, Muse Ember 1.1) and combined the coefficients and predicted shares with Rubin's rules, treating each annotator's labels as one imputation of the unobserved true stance. All chains converged (R̂ ≤ 1.02, bulk ESS ≥ 322).

**Results sentences (adapt):**

> Unfavorable comments became markedly more common in 2025–26. Holding community type and framing constant, the odds that a stance-bearing comment was unfavorable were 2.8 times those of 2020–23 (95% CI 1.7–4.9), a rise from 22% to 45% of stance-bearing comments (+22 percentage points, 95% CI 12–32). We find no evidence of a change in 2024 (OR 1.18, 0.86–1.61). The increase appears in all 29 subreddits observed in both periods, and is largest in political and technology communities.

> Comments framed around a specific local facility were more often unfavorable than nationally framed comments (OR 1.79, 1.41–2.27). The effect held in almost every thread, but it was weaker in threads that were already negative overall. Most of its uncertainty reflects disagreement among the annotators, not sampling.

**Conventions:**

- **Scale:** odds ratios in tables; percentage points in the text and figure. Never log-odds in the main text.
- **Interval terms:** call Rubin intervals "95% CI" and posterior intervals "95% CrI". Use one kind per table.
- **Precision:** odds ratios to two decimals; shares to whole percentages in the text and one decimal in tables.
- **Which share:** say "standardized to the observed threads" whenever you report the standardized share. If you instead want a claim about Reddit in general, report the population-averaged numbers (+18.5 points) and say so.
- **Probability statements:** you can say "the probability that the 2024 effect is positive is 0.85" (stacked posterior). Don't turn a posterior probability into significance language.

### What not to say

- **"Opinion shifted in 2024."** No labeler of record supports it; only Bolt does, and Bolt is the weakest labeler.
- **"Political subreddits are more negative."** That comes from the naive model. The mixed models put the political effect at about zero (base) or slightly negative (combt), with wide intervals.
- **"Technical subreddits are far more favorable"** as a precise claim. The direction is robust; the size is not. It shrinks from −1.37 to −1.13 under heavy tails, and its Rubin interval touches zero. Say "less unfavorable", and give the interval.
- **"Regional framing has an effect."** The stacked interval excludes zero, but the Rubin interval does not, and Bolt's estimate is twice the others'. Leave it at that, or report it as inconclusive.
- **Causal language.** Period is time, not a treatment. Say "rose" or "was more common", not "caused" or "led to".
- **A claim that the effects are measured without bias.** The labels contain error. Disagreement between labelers is in the intervals, but errors the three labelers share are not (see below).

### Limitations to state

1.  **Few early threads:** with stance-bearing comments, only 41 threads fall in 2020–23 and 50 in 2024, against 250 in 2025–26 (Haiku; the other labelers are within one or two). The period effects rest on comparisons between threads. Use the uncertainty in the "2024 change" row; don't treat 2024 as a precise zero.
2.  **Errors the labelers share:** pooling captures how much the labelers disagree, not errors they all make. On the gold set, all three label local framing more often than the human coders (18–25% vs 15%). A gold-set calibration step, such as the multiple imputation of true labels from the plan, would fix this. Until then, the framing effect may be slightly overstated.
3.  **Stance and framing come from the same labeler,** so their errors are correlated. Pairing one labeler's framing with another's stance gives smaller framing coefficients (0.31–0.33 vs 0.55–0.67). The framing effect is partly a labeling artifact.
4.  **Sampling of threads:** threads were selected by the project's collection criteria, not drawn at random from Reddit. The estimates describe discussions that mention data centers in the sampled subreddits.
5.  **Only three labelers:** Rubin's degrees of freedom for the effects they disagree on are about 4–5, so those intervals are wide. That is honest, but a fourth labeler of comparable quality would narrow them.

## Files

| Path | What |
|----|----|
| `scripts/16_mixed_models.R` | All models, pooling, shares and cross-validation |
| `data/models/cells_<labeler>.csv` | Aggregated counts per thread × period × group × framing cell |
| `data/models/fits/<model>_<labeler>.rds` | brms fits (19) |
| `data/models/tables/lme4_coefs.csv`, `lme4_pooled.csv` | lme4 coefficients and Rubin pooling |
| `data/models/tables/brms_coefs.csv` | Every fixed effect, SD and correlation, per model × labeler |
| `data/models/tables/pooled_coefs.csv` | Pooled estimates: stacked and Rubin |
| `data/models/tables/shares.csv` | Standardized and population-averaged shares, per labeler and pooled by stacking |
| `data/models/tables/shares_rubin.csv` | The same shares and changes pooled with Rubin's rules (use these in the paper) |
| `data/models/tables/subreddit_slopes.csv` | Subreddit-specific 2025–26 effects |
| `data/models/tables/brms_diagnostics.csv`, `brms_ppc.csv` | Sampling diagnostics and posterior predictive check |
| `data/models/tables/cv_elpd_haiku.csv` | Cross-validation by thread |
