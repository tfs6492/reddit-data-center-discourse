# 03_fig_domain_dots.R
# Dot plot of the Intelligence Index and the six capability indexes. Same data
# as the radar (fig01), but on a common linear axis, which is easier to read
# exactly. The grey bar spans Haiku's five effort levels (low to max), so the
# reader can see how much of the gap to Muse Ember is Haiku's effort setting.
#
# Output: figs/fig02_domain_dots.png

.args <- grep("^--file=", commandArgs(FALSE), value = TRUE)
source(file.path(if (length(.args)) dirname(sub("^--file=", "", .args[1])) else "scripts", "00_setup.R"))

m <- load_metrics() |> filter(group %in% c("Index", "Domain"))

# Order domains by Haiku (max), Intelligence Index on top.
ord <- m |>
  filter(model == "Claude Haiku 5.5", setting == "max") |>
  arrange(group != "Index", value) |>
  pull(metric)
ord <- c(setdiff(ord, "Intelligence Index"), "Intelligence Index")

haiku_range <- m |>
  filter(model == "Claude Haiku 5.5") |>
  group_by(metric) |>
  summarise(lo = min(value), hi = max(value), .groups = "drop") |>
  mutate(metric = factor(metric, levels = ord))

pts <- headline_metrics(m) |> mutate(metric = factor(metric, levels = ord))

p <- ggplot() +
  geom_segment(data = haiku_range,
               aes(x = lo, xend = hi, y = metric, yend = metric),
               colour = MODEL_COLS[["Claude Haiku 5.5"]], alpha = 0.25,
               linewidth = 4, lineend = "round") +
  geom_point(data = pts, aes(value, metric, colour = label, shape = label),
             size = 3, position = position_dodge(width = 0)) +
  geom_hline(yintercept = length(ord) - 0.5, colour = "grey80", linewidth = 0.3) +
  scale_colour_manual(values = LABEL_COLS) +
  scale_shape_manual(values = setNames(MODEL_SHAPES, HEADLINE$label)) +
  scale_x_continuous(limits = c(15, 55), breaks = seq(20, 50, 10)) +
  labs(title = "Capability indexes by domain",
       subtitle = "Shaded bar: range of Claude Haiku 5.5 across effort levels low to max",
       x = "Artificial Analysis index (higher is better)", y = NULL,
       caption = paste0(SOURCE_NOTE, SETTINGS_NOTE)) +
  theme_appendix() +
  theme(panel.grid.major.y = element_blank())

save_fig(p, "fig02_domain_dots", width = 7.5, height = 4.8)
