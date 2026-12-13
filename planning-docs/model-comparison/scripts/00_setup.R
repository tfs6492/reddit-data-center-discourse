# 00_setup.R
# Shared setup for the model-comparison figures: packages, paths, palette, theme.
# Every other script sources this file first.
#
# Run any script from anywhere with Rscript, e.g.
#   Rscript planning-docs/model-comparison/scripts/make_all.R
# or interactively with the working directory set to model-comparison/.

suppressPackageStartupMessages({
  library(ggplot2)
  library(see)       # Okabe-Ito colour-blind-safe palette
  library(dplyr)
  library(tidyr)
  library(readr)
  library(forcats)
  library(scales)
  library(ggrepel)
})

# ---- Paths -------------------------------------------------------------------
.args <- grep("^--file=", commandArgs(FALSE), value = TRUE)
SCRIPT_DIR <- if (length(.args)) dirname(normalizePath(sub("^--file=", "", .args[1]))) else normalizePath("scripts")
ROOT_DIR <- dirname(SCRIPT_DIR)
DATA_DIR <- file.path(ROOT_DIR, "data")
FIG_DIR  <- file.path(ROOT_DIR, "figs")
dir.create(FIG_DIR, showWarnings = FALSE)

# ---- Models and colours ------------------------------------------------------
# Okabe-Ito via `see`: Haiku orange, Muse Ember blue, MiMo bluish green.
# The three differ in hue and in lightness, so they stay apart under
# deuteranopia, protanopia and tritanopia, and in greyscale print.
MODEL_LEVELS <- c("Claude Haiku 5.5", "Muse Ember 1.1", "MiMo-V2.6-Flash")
MODEL_COLS <- setNames(okabeito_colors("orange", "blue", "green", original_names = FALSE),
                       MODEL_LEVELS)
MODEL_SHAPES <- setNames(c(16, 17, 15), MODEL_LEVELS)

# Headline setting per model. Artificial Analysis reports Muse Ember only at
# `max`, so Haiku is shown at `max` too, putting the two on the same footing;
# MiMo has a single setting. These are not the settings of our annotation runs
# (Haiku effort `medium`, Muse Ember reasoning `medium`, MiMo thinking on,
# planning doc §7): the figures give a general picture of how the models
# compare, not the exact configurations we ran.
HEADLINE <- tibble(
  model   = MODEL_LEVELS,
  setting = c("max", "max", "default"),
  label   = c("Claude Haiku 5.5 (max)", "Muse Ember 1.1 (max)", "MiMo-V2.6-Flash")
)
LABEL_COLS <- setNames(MODEL_COLS, HEADLINE$label)

SOURCE_NOTE <- "Source: Artificial Analysis model comparisons, accessed 2026-12-12."
# Starts with a line break so captions can paste0() it after SOURCE_NOTE.
SETTINGS_NOTE <- paste0("\nHaiku and Muse Ember at max reasoning effort (the only setting AA reports for Ember),",
                        "\nnot the medium settings used for annotation; MiMo at its single setting.")

# ---- Data --------------------------------------------------------------------
load_metrics <- function() {
  read_csv(file.path(DATA_DIR, "aa_metrics.csv"), show_col_types = FALSE) |>
    mutate(model = factor(model, levels = MODEL_LEVELS))
}

# Headline setting of each model, labelled for legends.
headline_metrics <- function(m = load_metrics()) {
  m |>
    inner_join(HEADLINE, by = c("model", "setting")) |>
    mutate(label = factor(label, levels = HEADLINE$label))
}

# ---- Theme -------------------------------------------------------------------
theme_appendix <- function(base_size = 11) {
  theme_minimal(base_size = base_size) +
    theme(
      plot.title.position = "plot",
      plot.caption.position = "plot",
      plot.title    = element_text(face = "bold", size = rel(1.15)),
      plot.subtitle = element_text(colour = "grey30", margin = margin(b = 8)),
      plot.caption  = element_text(colour = "grey45", size = rel(0.75), hjust = 0),
      panel.grid.minor = element_blank(),
      panel.grid.major = element_line(colour = "grey90", linewidth = 0.3),
      legend.position = "top",
      legend.justification = "left",
      legend.title = element_blank(),
      strip.text = element_text(face = "bold", hjust = 0),
      plot.background = element_rect(fill = "white", colour = NA)
    )
}

save_fig <- function(plot, name, width = 7, height = 5, dpi = 300) {
  path <- file.path(FIG_DIR, paste0(name, ".png"))
  ggsave(path, plot, width = width, height = height, dpi = dpi, bg = "white")
  message("Saved ", path)
  invisible(path)
}
