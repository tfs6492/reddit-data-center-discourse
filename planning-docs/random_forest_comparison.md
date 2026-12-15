# Random forest vs the descriptive charts and the mixed models

Last updated 2026-12-13. Numbers come from `scripts/19_random_forest.R` (outputs in `data/models/rf/`, git-ignored; about 5 minutes). They are compared with:

- the descriptive charts circulated on 2026-12-13 (stance by year, by community type, by period × group; reason shares; stance by reason; reason mix over time; stance by framing; AI mentions);
- `16_mixed_models.R` (RQ2 stance), in [mixed_models_findings.md](mixed_models_findings.md);
- `17_reasons_models.R` (RQ3 reasons), in [reasons_models_findings.md](reasons_models_findings.md).

## Bottom line

1. **The forest confirms the mixed models on every point both can address:**
   - no change before 2025, then a rise in unfavorable comments of about 20 points;
   - local framing about 14 points more unfavorable;
   - technical communities least unfavorable;
   - the same ordering of reasons from the opposition side to the support side (Spearman ρ = 0.97 with the brms odds ratios).
2. **Where a raw chart and the models disagree, the forest sides with the models.** The community-type chart shows political subreddits as the most unfavorable (57%). Holding time and the other variables fixed, the forest puts them level with the general subreddits (42%), as the mixed models do. Political threads come almost entirely from 2026, so the chart mixes up community with year.
3. **The forest adds three things the regressions didn't model:**
   - **Favorable comments fell after 2023.** They peaked at about 21% in mid-2023 and fell to 13% by 2026. The RQ2 model merges favorable with neutral, so it can't show this.
   - **The rise continued within 2025–26:** about 38% unfavorable in early 2025, 47% by mid-2026.
   - **Mentioning AI differs from linking data centers to AI.** Comments that merely mention AI are about 10 points *less* unfavorable. Comments whose reason is the AI link are about 18 points *more* unfavorable.
4. **The coded variables predict stance only weakly.** On held-out threads the forest reaches 55% accuracy against 43% for always guessing "neutral", with AUC 0.67–0.69. A linear multinomial logit on the same features is almost as good (54%, AUC 0.66–0.68). The forest finds little nonlinear or interaction structure beyond what additive models capture, which supports using additive regressions for inference.
5. **Use the forest as a robustness check, not as the main analysis.** It gives no standard errors and ignores the clustering of comments in threads. Its "importance" ranks variables by predictive value, not by size of effect.

## Setup

| | |
|---|---|
| Outcome | Stance, 3 classes (favorable / neutral_mixed / unfavorable) |
| Features | Time (year + month, continuous), community type (8), framing, mentions_ai, 13 reason flags. All coded by the same labeler. No text and no thread id |
| Sample | The RQ2 sample: comments with a stance and a framing. Haiku 51,038, MiMo 58,657, Ember 52,371 |
| Model | `ranger`, 500 trees, probability forest, one per labeler of record |
| Validation | 5-fold cross-validation **by thread**. Every metric, importance and partial dependence is computed on held-out threads. A random split would let the forest learn individual threads through time × community |
| Importance | Permutation on held-out threads: increase in log loss when one feature is shuffled |
| Effects | Partial dependence on held-out threads: set every comment to a value of the feature, average the predicted probabilities. For 0/1 features, the conditional odds ratio of favorable vs unfavorable, (P(fav)/P(unf) at 1) ÷ (at 0) |

**Which labels the charts use.** The circulated charts appear to use Haiku labels with a slightly different filter (yearly n within about 2% of Haiku's). They are compared here with the forest and models fitted on Haiku, MiMo and Ember. Differences between labelers are small next to the patterns discussed.

## Predictive performance (held-out threads, mean of 5 folds)

| | Accuracy | Macro-F1 | Log loss | AUC favorable | AUC unfavorable |
|---|---|---|---|---|---|
| Always the base rate | 0.43 | 0.20 | 1.00 | 0.50 | 0.50 |
| Multinomial logit, same features | 0.54 | 0.41 | 0.93 | 0.67 | 0.67 |
| **Random forest** | **0.55** | **0.42** | **0.92** | **0.68** | **0.69** |

The forest beats the logit by about 1 point of accuracy for every labeler. Folds differ by up to 5 points, so the gap is small next to the variation between threads. Most of what decides stance is in the text, not in these coded variables.

## Importance

Increase in held-out log loss when the feature is shuffled. The rank is similar across labelers:

| Rank | Feature | Haiku / MiMo / Ember |
|---|---|---|
| 1 | time | 0.032 / 0.038 / 0.042 |
| 2 | framing | 0.029 / 0.028 / 0.032 |
| 3 | corporate_power | 0.029 / 0.022 / 0.031 |
| 4 | mentions_ai | 0.021 / 0.020 / 0.022 |
| 5 | water | 0.023 / 0.019 / 0.019 |
| 6 | ai_link | 0.013 / 0.026 / 0.025 |
| 7–9 | noise, energy_prices, other | 0.009–0.018 |
| 10–12 | community type, jobs, land_use | 0.007–0.013 |
| 13–17 | climate, grid, economic_competitiveness, tax_incentives, taxes_revenue | 0.003–0.010 |

**Reading the ranking:**
- **Time and framing lead,** matching RQ2's two largest effects (2025–26 and local framing).
- **Water and noise rank high without leaning to either side.** Citing them raises both P(unfavorable) and P(favorable) against a neutral comment (water +7 and +6 points, noise +14 and +5). This is the "contested reasons" finding from the reasons model: they separate stance-taking from neutral comments, not supporters from opponents.
- **Community type ranks low** once time is in the model. Most of the raw community differences in the charts come from when each community's threads took place.
- **Rare reasons rank low** because they are rare (tax breaks and tax revenue are 2–3% of comments), not because they don't matter. The reasons model shows tax breaks among the most one-sided reasons.

## Comparison, finding by finding

### Time (chart: stance by year; RQ2 model)

Partial dependence, % (mean of the three labelers):

| | 2020.5 | 2022 | 2023.5 | 2024.5 | 2025 | 2025.5 | 2026 | 2026.5 |
|---|---|---|---|---|---|---|---|---|
| P(unfavorable) | 22 | 23 | 24 | 26 | 38 | 41 | 45 | 47 |
| P(favorable) | 13 | 15 | 21 | 16 | 15 | 14 | 14 | 13 |

- **Agreement:** the curve is flat through 2024 and jumps at the start of 2025, as in RQ2. The RQ2 estimates were 22% → 25% → 45%, with no 2024 change and +22 points in 2025–26.
- **New:** the rise continues within 2025–26, by about 9 points from early 2025 to mid-2026. The chart shows the same thing (44% → 48%). RQ2 merges 2025 and 2026, so it averages over this.
- **New:** favorable comments rose to a peak in 2023 and then fell. The chart shows the same (23–26% favorable in 2022–23, 13–15% after). It's worth a sentence in the paper, but it rests on 41 threads before 2024.

### Community (charts: stance by community type, and by period × group)

Partial dependence of P(unfavorable), %, holding time and the other features fixed:

| Community type | Forest | Raw chart |
|---|---|---|
| political_legal | 42 | **57** |
| general_interest | 43 | 50 |
| news | 43 | 44 |
| tech_ai_news | 43 | 43 |
| local | 43 | 42 |
| technical | **28** | 19 |
| energy_climate | **27** | 13 |
| finance_investing | **25** | 10 |

- **Political:** the chart's highest bar disappears once time is held fixed. This matches the mixed models: political is about zero in base and slightly negative but uncertain in combt, and only the naive logit made it positive. Use the models' result, not the chart's ranking.
- **Technical, energy/climate and finance:** these really are less unfavorable, in the forest and in the models (technical OR 0.32). The model's "general" group currently contains energy_climate and finance_investing. Together they hold only 549 comments, so this changes little, but it is worth one sentence.
- **Period × group** (forest, P(unfavorable) 2021 → mid-2026):
  - general 22 → 48
  - local 24 → 46
  - political 20 → 43
  - technical 16 → 23

  This matches combt: the rise appears in every group and is smallest in technical communities. The chart's 2025 technical bar (40% favorable, n = 141) is a few threads. The forest shows no such spike (17% favorable).

### Framing (chart: stance by framing; RQ2 model)

| | Local facility | Regional | National |
|---|---|---|---|
| Forest P(unfavorable) | 53 | 41 | 39 |
| Raw chart | 53 | 40 | 39 |
| Forest P(favorable) | 13.5 | 13 | 15 |

The forest, the chart and RQ2 (OR 1.79 for local vs national) agree. Local framing moves comments from neutral to unfavorable without making them less favorable.

### Reasons (charts: share by reason, stance by reason; reasons model)

Odds ratio, favorable vs unfavorable, when the reason is cited:

| Reason | Forest (conditional, range over labelers) | Reasons model (brms, pooled) | Chart: % favorable among comments citing it |
|---|---|---|---|
| economic_competitiveness | 3.1–3.6 | not modelled | 47 |
| taxes_revenue | 1.42–1.76 | 1.90 | 31 |
| water | 1.21–1.27 | 1.19 | 21 |
| noise | 0.97–1.11 | 0.96 | 20 |
| jobs | 0.92–1.00 | 1.00 | 19 |
| grid_reliability | 0.90–0.95 | 0.86 | 12 |
| land_use | 0.75–0.94 | 0.64 | 16 |
| climate | 0.79–0.81 | 0.74 | 13 |
| ai_link | 0.50–0.84 | 0.67 | 14 |
| energy_prices | 0.54–0.63 | 0.49 | 9 |
| tax_incentives | 0.50–0.57 | 0.31 | 7 |
| other | 0.27–0.52 | 0.23 | 4 |
| corporate_power | 0.11–0.18 | 0.07 | 1 |

- **Same order and the same directions** for all 12 modelled reasons (Spearman ρ = 0.97).
- **The forest's odds ratios sit closer to 1.** That is expected:
  - they are conditional on the other reasons, time and community, while the brms contrast conditions only on period and group;
  - forest probabilities are smoothed;
  - they are computed on held-out threads.
- **The labelers disagree on the same reasons in both methods:** AI, land use and `other`. This is the magnitude disagreement flagged in the reasons model.
- **Economic competitiveness is the most support-leaning reason** in both the forest and the chart. It is still unvalidated against the gold set.

### AI (charts: AI mentions over time, stance by AI mention)

- **Mentioning AI:** P(unfavorable) 35% vs 45% without, with P(favorable) unchanged. The conditional odds ratio, favorable vs unfavorable, is 1.26–1.36. The chart shows the same (38% vs 44%).
- **Linking data centers to AI** (the `ai_link` reason): P(unfavorable) +18 points; odds ratio 0.50–0.84.

So a comment that brings up AI is not, by itself, more hostile. Many such comments are technical or neutral talk about compute. The comments that cast data centers as *built for AI* are the hostile ones. Neither mixed model includes `mentions_ai`. The RQ4 AI contrast should use both variables and report them separately.

### Reason mix over time (chart: reason mix, 2018–2023 / 2024 / 2025 / 2026)

The forest predicts stance, not reasons, so it can't address this chart. One caution belongs here because the chart splits 2025 from 2026 and the reasons model doesn't. The chart shows power bills, grid, climate and jobs falling sharply from 2025 to 2026 (power bills 15% → 6%). Two things drive that drop:
- **The communities change.** 2025 is mostly local subreddits (13,238 of 18,168 Haiku comments) and 2026 mostly general ones (23,924 of 27,043). Local subreddits cite power bills 3.5 times as often (reasons model, OR 3.54).
- **A few threads dominate 2026.** The five largest 2026 threads hold 26% of its comments. The drop also appears within groups (general subreddits: power bills 9.3% → 4.0%, grid 21% → 8%), but there are too few 2026 threads per group to say whether it is a trend or those threads.

Before the paper claims a 2025 → 2026 reversal, refit the reasons model with 2025 and 2026 as separate periods. Its reason × thread effects handle exactly this. Until then, report the 2020–23 → 2025–26 change, where the chart and the model agree on direction.

### Familiarity (chart: familiarity by community group)

Not part of the forest. `awareness` is a label of the same comment, and its rare category `asks_what_dc_is` is never detected on the gold set. See `18_familiarity_tables.R`.

## What to report

- **Methods, one paragraph:** "As a nonparametric check, we fitted a random forest predicting stance from the same coded variables, evaluated on held-out threads (5-fold, grouped by thread)."
- **Results:** the importance table and the reason table (forest beside brms), in the appendix.
- **Main-text sentences**, if space allows:
  - the decline in favorable comments after 2023;
  - the AI-mention vs AI-link contrast.
- **Do not** present the forest's accuracy as a finding about public opinion. It measures how much of stance the coded variables capture (little), not how well stance was measured.

## Limitations

1. **No uncertainty.** The ranges shown are across labelers (and folds), not confidence intervals. The forest ignores clustering, so its estimates for small groups (political, technical, energy_climate, finance) rest on a handful of threads.
2. **Partial dependence assumes the feature can vary independently of the others.** Time and community type are strongly linked (political threads exist almost only in 2026), so their partial dependence extrapolates. The mixed models face the same limit in a different form.
3. **Same-labeler features.** Stance, framing, reasons and AI mention all come from one labeler, as in the regressions, so shared labeling errors inflate their associations.

## Files

| Path | What |
|---|---|
| `scripts/19_random_forest.R` | Forest, logit baseline, grouped CV, importance, partial dependence |
| `data/models/rf/metrics.csv` | Per labeler × fold × method |
| `data/models/rf/importance.csv` | Permutation importance per labeler × fold |
| `data/models/rf/pd.csv`, `pd_year_group.csv` | Partial dependence (and odds ratios for 0/1 features) |
