# Model comparison (technical appendix figures)

Benchmark, price and speed figures for the three labelers of record: Claude Haiku 5.5, Muse Ember 1.1 and MiMo-V2.6-Flash. A BenchLeader domain-comparison chart was the proof of concept. Figure 1 redraws that idea in ggplot2 with the Artificial Analysis capability indexes and adds MiMo.

## Rebuild

```bash
Rscript model-comparison/scripts/make_all.R
```

Needs ggplot2, see, dplyr, tidyr, readr, forcats, scales and ggrepel.

## Files

| Path | What |
|---|---|
| `data/aa_metrics.csv` | Every value used in the figures, in long format (model, setting, group, metric, unit, value) |
| `scripts/00_setup.R` | Packages, paths, palette, theme. Sourced by every script |
| `scripts/01_build_data.R` | Values transcribed from the Artificial Analysis comparison tables, written to the CSV |
| `scripts/02_fig_domain_radar.R` | `figs/fig01_domain_radar.png`: radar of the six capability indexes (the ggplot2 version of the BenchLeader chart) |
| `scripts/03_fig_domain_dots.R` | `figs/fig02_domain_dots.png`: the same indexes plus the Intelligence Index as a dot plot, with Haiku's range across effort levels |
| `scripts/04_fig_evaluations.R` | `figs/fig03_evaluations.png`: the nine evaluations behind the Intelligence Index |
| `scripts/05_fig_intelligence_cost.R` | `figs/fig04_intelligence_vs_cost.png`: Intelligence Index against cost per task, with Haiku's effort levels |
| `scripts/06_fig_cost_speed.R` | `figs/fig05_cost_speed.png`: list prices, cost and time per task, output speed, time to first answer token |
| `scripts/make_all.R` | Runs all of the above in order |

## Source and settings

Source pages (Artificial Analysis), read on 2026-12-12:

- [Muse Ember 1.1 vs Claude Haiku 5.5](https://artificialanalysis.ai/models/comparisons/muse-ember-1-1-vs-claude-haiku-5-5)
- [Claude Haiku 5.5 vs MiMo-V2.6-Flash](https://artificialanalysis.ai/models/comparisons/claude-haiku-5-5-vs-mimo-v2-6-flash)
- [Muse Ember 1.1 vs MiMo-V2.6-Flash](https://artificialanalysis.ai/models/comparisons/muse-ember-1-1-vs-mimo-v2-6-flash)

The pages are live and may have changed since; the values used are frozen in `scripts/01_build_data.R`.

- Values are from the "Expand all" tables on the Artificial Analysis comparison pages (Muse Ember vs Haiku, Haiku vs MiMo), read on 2026-12-12. Haiku's values are identical on both pages.
- **Haiku and Muse Ember are both shown at `max`.** Artificial Analysis reports Muse Ember only at `max`, so Haiku is shown at `max` too, which puts the two on the same footing. This is not what we ran: both models annotated at `medium`. The figures give a general picture of how the models compare, not scores for our exact configurations. Figures 2 to 4 also show Haiku's range from `low` to `max`, and figure 4 marks the `medium` setting used for annotation.
- MiMo-V2.6-Flash has a single setting on Artificial Analysis. We ran it with thinking on.
- The BenchLeader domains in the proof of concept (Reasoning, Coding, Agents & tools, Maths, Knowledge) cover only Haiku and Muse Ember, and the chart gives no exact values. The figures therefore use the Artificial Analysis domains, which cover all three models.
- Colours are from the Okabe-Ito palette in `see`: Haiku orange, Muse Ember blue, MiMo bluish green. Each model also has its own marker shape, so the figures still work in greyscale.
