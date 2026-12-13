# 01_build_data.R
# Transcribes the Artificial Analysis comparison tables into one tidy CSV.
#
# Source: the "Expand all" comparison tables on
#   https://artificialanalysis.ai/models/comparisons/muse-ember-1-1-vs-claude-haiku-5-5
#   https://artificialanalysis.ai/models/comparisons/claude-haiku-5-5-vs-mimo-v2-6-flash
# read on 2026-12-12, the same day as the PDF snapshots in this folder.
# The Haiku values are identical on both pages.
#
# Output: data/aa_metrics.csv (long format: model, setting, group, metric, unit, value)

.args <- grep("^--file=", commandArgs(FALSE), value = TRUE)
source(file.path(if (length(.args)) dirname(sub("^--file=", "", .args[1])) else "scripts", "00_setup.R"))

settings <- c("Muse Ember 1.1|max",
              "Claude Haiku 5.5|max", "Claude Haiku 5.5|xhigh", "Claude Haiku 5.5|high",
              "Claude Haiku 5.5|medium", "Claude Haiku 5.5|low",
              "MiMo-V2.6-Flash|default")

# One row per metric, one column per setting in the order above.
# AA-Omniscience is an index from -100 to 100 (correct minus incorrect answers),
# not a percentage. Elo values are AA-Briefcase ratings.
raw <- tribble(
  ~group,         ~metric,                       ~unit,       ~v,
  "Index",        "Intelligence Index",          "index",     c(41, 37, 35, 30, 25, 19, 27),
  "Domain",       "Finance & Accounting",        "index",     c(47, 44, 41, 38, 35, 29, 37),
  "Domain",       "Strategy & Ops",              "index",     c(52, 39, 39, 37, 33, 27, 46),
  "Domain",       "Legal",                       "index",     c(40, 39, 37, 35, 33, 27, 34),
  "Domain",       "Healthcare & Medical",        "index",     c(43, 37, 34, 32, 31, 25, 35),
  "Domain",       "Engineering",                 "index",     c(46, 43, 41, 37, 32, 27, 31),
  "Domain",       "Economics",                   "index",     c(44, 43, 41, 38, 34, 29, 32),
  "Evaluation",   "AA-Briefcase v1.1",           "Elo",       c(1569, 1568, 1518, 1436, 1361, 1110, 1487),
  "Evaluation",   "AutomationBench-AA",          "%",         c(71.6, 35.4, 36.0, 33.7, 28.6, 22.9, 64.1),
  "Evaluation",   "Terminal-Bench 4.1",          "%",         c(54.0, 33.3, 28.8, 22.7, 15.2, 12.6, 23.7),
  "Evaluation",   "FrontierCode-AA 2.0",         "%",         c(29.7, 34.9, 29.9, 23.2, 16.1, 8.0, 21.6),
  "Evaluation",   "AA-Omniscience v1.1",         "index",     c(7, 12, 8, 5, 4, 2, -11),
  "Evaluation",   "GDP.pdf",                     "%",         c(27.4, 20.8, 18.2, 17.2, 15.2, 11.2, 9.0),
  "Evaluation",   "HLE-Diamond",                 "%",         c(29.0, 29.6, 28.8, 23.7, 16.8, 14.1, 13.7),
  "Evaluation",   "CritPt v2 (Hard Subset)",     "%",         c(46.5, 43.5, 47.5, 45.0, 30.5, 21.5, 29.5),
  "Evaluation",   "Terminal-Bench-Science 0.1",  "%",         c(27.1, 20.0, 18.1, 10.0, 7.1, 1.9, 4.3),
  "Cost",         "Cost per task",               "USD",       c(0.0773, 1.87, 1.09, 0.66, 0.34, 0.12, 0.13),
  "Cost",         "Input price",                 "USD/1M",    c(0.07, 0.10, 0.10, 0.10, 0.10, 0.10, 0.14),
  "Cost",         "Output price",                "USD/1M",    c(0.35, 0.50, 0.50, 0.50, 0.50, 0.50, 0.28),
  "Cost",         "Cache hit price",             "USD/1M",    c(0.002, 0.01, 0.01, 0.01, 0.01, 0.01, 0.0028),
  "Performance",  "Time per task",               "min",       c(6.2, 14.6, 9.7, 6.5, 4.1, 2.2, 60.9),
  "Performance",  "Output speed",                "tok/s",     c(256, 257, 233, 226, 214, 215, 36),
  "Performance",  "Time to first answer token",  "s",         c(13.20, 167.85, 42.74, 17.13, 9.67, 5.69, 36.46),
  "Performance",  "End-to-end time",             "s",         c(35.37, 301.54, 86.40, 42.88, 29.03, 23.95, 134.10)
)

metrics <- raw |>
  mutate(setting = list(settings)) |>
  unnest(c(v, setting)) |>
  separate_wider_delim(setting, "|", names = c("model", "setting")) |>
  rename(value = v) |>
  select(model, setting, group, metric, unit, value)

stopifnot(nrow(metrics) == nrow(raw) * length(settings))
dir.create(DATA_DIR, showWarnings = FALSE)
write_csv(metrics, file.path(DATA_DIR, "aa_metrics.csv"))
message("Wrote ", nrow(metrics), " rows to ", file.path(DATA_DIR, "aa_metrics.csv"))
