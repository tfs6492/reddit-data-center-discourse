# 02_fig_domain_radar.R
# Radar chart of the six Artificial Analysis capability indexes, one polygon per
# model: the ggplot2 counterpart of benchleader-compare-by-domain.png, with
# MiMo added. Drawn on Cartesian coordinates so the grid and the polygons have
# straight edges, as in the original.
#
# Output: figs/fig01_domain_radar.png

.args <- grep("^--file=", commandArgs(FALSE), value = TRUE)
source(file.path(if (length(.args)) dirname(sub("^--file=", "", .args[1])) else "scripts", "00_setup.R"))

dom <- headline_metrics() |> filter(group == "Domain")

axes <- c("Finance & Accounting", "Strategy & Ops", "Engineering",
          "Economics", "Healthcare & Medical", "Legal")
n_ax <- length(axes)
# First axis at 12 o'clock, then clockwise.
ang <- tibble(metric = axes, theta = pi / 2 - 2 * pi * (seq_len(n_ax) - 1) / n_ax)

R_MAX  <- 60
RINGS  <- c(20, 40, 60)

# Grid: one closed hexagon per ring, plus the spokes.
grid <- tidyr::crossing(r = RINGS, ang) |>
  arrange(r, desc(theta)) |>
  mutate(x = r * cos(theta), y = r * sin(theta)) |>
  group_by(r) |>
  group_modify(~ bind_rows(.x, .x[1, ])) |>
  ungroup()
spokes <- ang |> mutate(x = R_MAX * cos(theta), y = R_MAX * sin(theta))
ring_labels <- tibble(r = RINGS, x = 1.5, y = RINGS)
axis_labels <- ang |>
  mutate(x = (R_MAX + 9) * cos(theta), y = (R_MAX + 8) * sin(theta),
         hjust = case_when(abs(cos(theta)) < 0.1 ~ 0.5, cos(theta) > 0 ~ 0, TRUE ~ 1))

pts <- dom |>
  inner_join(ang, by = "metric") |>
  mutate(x = value * cos(theta), y = value * sin(theta)) |>
  arrange(label, desc(theta))
polys <- pts |> group_by(label) |> group_modify(~ bind_rows(.x, .x[1, ])) |> ungroup()

p <- ggplot() +
  geom_path(data = grid, aes(x, y, group = r), colour = "grey85", linewidth = 0.35) +
  geom_segment(data = spokes, aes(x = 0, y = 0, xend = x, yend = y),
               colour = "grey85", linewidth = 0.35) +
  geom_polygon(data = polys, aes(x, y, fill = label, group = label), alpha = 0.06) +
  geom_path(data = polys, aes(x, y, colour = label, group = label), linewidth = 0.9) +
  geom_point(data = pts, aes(x, y, colour = label, shape = label), size = 2.4,
             stroke = 0.6) +
  # Ring labels go on top, centred on their ring, with a white backing so a
  # data point sitting near a ring does not hide them.
  geom_label(data = ring_labels, aes(x, y, label = r), colour = "grey45",
             size = 2.6, hjust = 0, vjust = 0.5, fill = alpha("white", 0.85),
             linewidth = 0, label.padding = unit(0.08, "lines")) +
  geom_text(data = axis_labels, aes(x, y, label = metric, hjust = hjust),
            size = 3.5, colour = "grey25") +
  scale_colour_manual(values = LABEL_COLS) +
  scale_fill_manual(values = LABEL_COLS) +
  scale_shape_manual(values = setNames(MODEL_SHAPES, HEADLINE$label)) +
  coord_equal(xlim = c(-R_MAX - 30, R_MAX + 30), ylim = c(-R_MAX - 12, R_MAX + 12),
              clip = "off") +
  labs(title = "Compare by domain: Claude Haiku 5.5, Muse Ember 1.1, MiMo-V2.6-Flash",
       subtitle = "Artificial Analysis capability indexes (0 to 100, higher is better)",
       caption = paste0(SOURCE_NOTE, SETTINGS_NOTE)) +
  theme_appendix() +
  theme(axis.text = element_blank(), axis.title = element_blank(),
        panel.grid = element_blank(), panel.grid.major = element_blank())

save_fig(p, "fig01_domain_radar", width = 7.5, height = 7)
