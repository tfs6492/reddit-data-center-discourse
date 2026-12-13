# 06_fig_cost_speed.R
# Price and speed of the three models at their headline settings: list prices
# per million tokens, cost and time per Intelligence Index task, output speed
# and time to the first answer token.
#
# Output: figs/fig05_cost_speed.png

.args <- grep("^--file=", commandArgs(FALSE), value = TRUE)
source(file.path(if (length(.args)) dirname(sub("^--file=", "", .args[1])) else "scripts", "00_setup.R"))

panels <- tribble(
  ~metric,                       ~panel,                                         ~fmt,
  "Input price",                 "Input price\n(USD per 1M tokens)",             "$%.2f",
  "Output price",                "Output price\n(USD per 1M tokens)",            "$%.2f",
  "Cost per task",               "Cost per task\n(USD, lower is better)",        "$%.3f",
  "Time per task",               "Time per task\n(minutes, lower is better)",    "%.1f",
  "Output speed",                "Output speed\n(tokens/s, higher is better)",   "%.0f",
  "Time to first answer token",  "Time to first answer token\n(s, lower is better)", "%.1f"
)

d <- headline_metrics() |>
  inner_join(panels, by = "metric") |>
  mutate(panel = factor(panel, levels = panels$panel),
         txt = sprintf(fmt, value))

p <- ggplot(d, aes(value, fct_rev(label), fill = label)) +
  geom_col(width = 0.7) +
  geom_text(aes(label = txt), hjust = -0.15, size = 3, colour = "grey20") +
  facet_wrap(~ panel, ncol = 3, scales = "free_x") +
  scale_fill_manual(values = LABEL_COLS) +
  scale_x_continuous(expand = expansion(mult = c(0, 0.3))) +
  labs(title = "Price and speed",
       x = NULL, y = NULL,
       caption = paste0(SOURCE_NOTE,
                        "\nList prices before batch or caching discounts. Speed at each",
                        " model's own endpoint or the median across providers.",
                        SETTINGS_NOTE)) +
  theme_appendix(base_size = 10) +
  theme(axis.text.y = element_blank(), panel.grid.major.y = element_blank(),
        axis.text.x = element_blank(), panel.grid.major.x = element_blank(),
        panel.spacing.x = unit(1.2, "lines"))

save_fig(p, "fig05_cost_speed", width = 8.5, height = 5)
