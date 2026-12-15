# 05_fig_intelligence_cost.R
# Intelligence Index against cost per task (log scale). Haiku's five effort
# levels are joined in order, so the plot shows what each step up in effort
# buys and costs. Muse Ember and MiMo appear as single points.
#
# Output: figs/fig04_intelligence_vs_cost.png

.args <- grep("^--file=", commandArgs(FALSE), value = TRUE)
source(file.path(if (length(.args)) dirname(sub("^--file=", "", .args[1])) else "scripts", "00_setup.R"))

effort_levels <- c("low", "medium", "high", "xhigh", "max")

d <- load_metrics() |>
  filter(metric %in% c("Intelligence Index", "Cost per task")) |>
  select(model, setting, metric, value) |>
  pivot_wider(names_from = metric, values_from = value) |>
  rename(intel = `Intelligence Index`, cost = `Cost per task`) |>
  mutate(used = case_when(model == "Claude Haiku 5.5" & setting == "max" ~ TRUE,
                          model != "Claude Haiku 5.5" ~ TRUE, TRUE ~ FALSE),
         pt_label = case_when(model == "Claude Haiku 5.5" ~ setting,
                              model == "Muse Ember 1.1" ~ "Muse Ember 1.1 (max)",
                              TRUE ~ as.character(model)))

haiku <- d |> filter(model == "Claude Haiku 5.5") |>
  mutate(setting = factor(setting, levels = effort_levels)) |> arrange(setting)

p <- ggplot(d, aes(cost, intel, colour = model, shape = model)) +
  geom_path(data = haiku, linewidth = 0.6, alpha = 0.6) +
  geom_point(aes(alpha = used), size = 3.2) +
  geom_point(data = filter(d, model == "Claude Haiku 5.5", setting == "medium"),
             shape = 21, size = 5.5, stroke = 0.9, colour = MODEL_COLS[["Claude Haiku 5.5"]],
             fill = NA) +
  geom_text_repel(aes(label = pt_label), size = 3.2, show.legend = FALSE,
                  box.padding = 0.5, point.padding = 0.3, seed = 1,
                  min.segment.length = 0.3) +
  scale_colour_manual(values = MODEL_COLS) +
  scale_shape_manual(values = MODEL_SHAPES) +
  scale_alpha_manual(values = c(`TRUE` = 1, `FALSE` = 0.55), guide = "none") +
  scale_x_log10(labels = label_dollar(accuracy = 0.01),
                breaks = c(0.05, 0.1, 0.2, 0.5, 1, 2)) +
  scale_y_continuous(limits = c(15, 45)) +
  labs(title = "Intelligence against cost per task",
       subtitle = paste("Haiku's effort levels joined in order; max (solid) is the setting shown in the other figures.",
                        "\nRinged point: effort medium, the setting used for annotation."),
       x = "Cost per Intelligence Index task (USD, log scale)",
       y = "Intelligence Index",
       caption = SOURCE_NOTE) +
  theme_appendix()

save_fig(p, "fig04_intelligence_vs_cost", width = 7.5, height = 5)
