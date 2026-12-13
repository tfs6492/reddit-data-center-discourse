# make_all.R
# Rebuilds data/aa_metrics.csv and every figure in figs/.
#   Rscript planning-docs/model-comparison/scripts/make_all.R

.args <- grep("^--file=", commandArgs(FALSE), value = TRUE)
script_dir <- if (length(.args)) dirname(sub("^--file=", "", .args[1])) else "scripts"

for (s in c("01_build_data.R", "02_fig_domain_radar.R", "03_fig_domain_dots.R",
            "04_fig_evaluations.R", "05_fig_intelligence_cost.R", "06_fig_cost_speed.R")) {
  message("== ", s)
  status <- system2("Rscript", shQuote(file.path(script_dir, s)))
  if (status != 0) stop(s, " failed")
}
