# 04_fig_evaluations.R
# The nine evaluations behind the Artificial Analysis Intelligence Index (v5),
# one panel each, because they are on different scales (accuracy in %,
# AA-Briefcase in Elo, AA-Omniscience as an index from -100 to 100).
# Bars for the headline setting of each model; the thin orange tick range is
# Haiku across its effort levels.
#
# Output: figs/fig03_evaluations.png

.args <- grep("^--file=", commandArgs(FALSE), value = TRUE)
source(file.path(if (length(.args)) dirname(sub("^--file=", "", .args[1])) else "scripts", "00_setup.R"))

m <- load_metrics() |> filter(group == "Evaluation")

unit_lab <- c("%" = "accuracy, %", "Elo" = "Elo", "index" = "index, -100 to 100")
panel_of <- function(metric, unit) paste0(metric, "\n(", unit_lab[unit], ")")

# Panels ordered by topic: agentic work, coding, knowledge and reasoning.
order_metrics <- c("AA-Briefcase v1.1", "AutomationBench-AA", "GDP.pdf",
                   "Terminal-Bench 4.1", "FrontierCode-AA 2.0", "Terminal-Bench-Science 0.1",
                   "HLE-Diamond", "CritPt v2 (Hard Subset)", "AA-Omniscience v1.1")
panel_levels <- m |> distinct(metric, unit) |>
  mutate(metric = factor(metric, levels = order_metrics)) |>
  arrange(metric) |>
  transmute(p = panel_of(as.character(metric), unit)) |> pull(p)

pts <- headline_metrics(m) |>
  mutate(panel = factor(panel_of(metric, unit), levels = panel_levels))

haiku_range <- m |>
  filter(model == "Claude Haiku 5.5") |>
  group_by(metric, unit) |>
  summarise(lo = min(value), hi = max(value), .groups = "drop") |>
  mutate(panel = factor(panel_of(metric, unit), levels = panel_levels),
         # Haiku's bar is the top row (y = 3); draw its range just above the bar.
         y = 3.42)

# Elo bars start at 1000 rather than 0 so differences are visible; the panel says so.
pts <- pts |> mutate(base = if_else(unit == "Elo", 1000, 0))
baselines <- pts |> distinct(panel, base)
fmt <- function(v, u) case_when(u == "%" ~ sprintf("%.1f", v),
                                TRUE ~ sprintf("%.0f", v))

p <- ggplot(pts, aes(y = fct_rev(label))) +
  geom_vline(data = baselines, aes(xintercept = base), colour = "grey70", linewidth = 0.3) +
  geom_segment(aes(x = base, xend = value, yend = fct_rev(label), colour = label),
               linewidth = 5) +
  geom_errorbar(data = haiku_range, aes(xmin = lo, xmax = hi, y = y),
                orientation = "y", width = 0.14, colour = "grey25", linewidth = 0.35,
                inherit.aes = FALSE) +
  geom_text(aes(x = value, label = fmt(value, unit),
                hjust = if_else(value < base, 1.15, -0.15)),
            size = 2.9, colour = "grey20") +
  facet_wrap(~ panel, ncol = 3, scales = "free_x") +
  scale_colour_manual(values = LABEL_COLS) +
  scale_x_continuous(expand = expansion(mult = c(0.12, 0.22))) +
  labs(title = "Intelligence Index evaluations",
       subtitle = paste("Bars: headline setting of each model. Thin line above the orange bar: Claude Haiku 5.5",
                        "from effort low to max.\nAA-Briefcase bars start at Elo 1000."),
       x = NULL, y = NULL,
       caption = paste0(SOURCE_NOTE, SETTINGS_NOTE)) +
  guides(colour = guide_legend(override.aes = list(linewidth = 4))) +
  theme_appendix(base_size = 10) +
  theme(axis.text.y = element_blank(), panel.grid.major.y = element_blank(),
        panel.spacing.x = unit(1.2, "lines"))

save_fig(p, "fig03_evaluations", width = 8.5, height = 6.5)
