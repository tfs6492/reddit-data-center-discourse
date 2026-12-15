# =============================================================================
# 20_regression_tables.R
# Paper-ready regression tables for the two primary multilevel logits, pooled over the three
# labelers of record (Haiku, MiMo, Ember):
#   Table 1  RQ2 stance model `combt` (scripts/16_mixed_models.R): unfavorable vs not
#   Table 2  RQ3 reasons model `main` (scripts/17_reasons_models.R): reason cited, by reason
#
# Fixed effects: odds ratios with Rubin's-rules 95% CIs (each labeler's posterior mean and variance,
#   total variance W + (1 + 1/M) B, t quantile with Rubin's df), as in the findings docs.
# Random-effect SDs and correlations: also Rubin's rules, SDs on the log scale and correlations on
#   the Fisher z scale, back-transformed, so the intervals stay in range.
# Intercepts: baseline probability at the reference levels for a typical thread and subreddit
#   (random effects at zero).
#
# Outputs:
#   planning-docs/regression_tables.md          both tables, formatted (aggregates only, no text)
#   data/models/paper_tables/table1_rq2.csv, table2_rq3.csv   unformatted numbers
# Usage (from the project root): Rscript scripts/20_regression_tables.R   (about 3-5 min, loads 6 fits)
# =============================================================================
suppressPackageStartupMessages({ library(tidyverse); library(brms); library(posterior) })

labelers <- c(haiku = "Haiku", mimo = "MiMo", ember = "Ember")
M <- length(labelers)
csv_dir <- "data/models/paper_tables"; dir.create(csv_dir, recursive = TRUE, showWarnings = FALSE)
md_path <- "planning-docs/regression_tables.md"

# draws of the parameters we tabulate, per labeler; derived contrasts added by `extra`
get_draws <- function(path, extra = NULL) {
  f <- readRDS(path); dr <- as_draws_df(f)
  keep <- grep("^(b_|sd_|cor_)", names(dr), value = TRUE)
  out <- as_tibble(as.data.frame(dr)[, keep])
  if (!is.null(extra)) out <- bind_cols(out, extra(out))
  d <- f$data
  n <- list(comments = sum(d$n) / if ("reason" %in% names(d)) nlevels(d$reason) else 1,
            threads = n_distinct(d$thread_id), subreddits = n_distinct(d$community), rows = nrow(d))
  rm(f); gc(verbose = FALSE); list(draws = out, n = n)
}
rubin <- function(D, terms) {
  map_dfr(terms, function(t) {
    mu <- map_dbl(D, \(d) mean(d[[t]])); W <- mean(map_dbl(D, \(d) var(d[[t]]))); B <- var(mu)
    tt <- W + (1 + 1/M) * B; r <- (1 + 1/M) * B / W; df <- min((M - 1) * (1 + 1/r)^2, 9999)
    tibble(term = t, est = mean(mu), se = sqrt(tt), df = df, frac_labeler = (1 + 1/M) * B / tt,
           lo = mean(mu) - qt(.975, df) * sqrt(tt), hi = mean(mu) + qt(.975, df) * sqrt(tt),
           per_labeler = paste(sprintf("%.2f", exp(mu)), collapse = " / "))
  })
}
# Random effects, also by Rubin's rules: SDs on the log scale, correlations on the Fisher z scale,
# back-transformed, so intervals stay in range (SD > 0, -1 < r < 1)
rubin_re <- function(D, terms) {
  map_dfr(terms, function(t) {
    is_sd <- grepl("^sd_", t); g <- if (is_sd) log else atanh; ginv <- if (is_sd) exp else tanh
    x <- map(D, \(d) g(d[[t]])); mu <- map_dbl(x, mean); W <- mean(map_dbl(x, var)); B <- var(mu)
    tt <- W + (1 + 1/M) * B; r <- (1 + 1/M) * B / W; df <- min((M - 1) * (1 + 1/r)^2, 9999)
    q <- mean(mu); h <- qt(.975, df) * sqrt(tt)
    tibble(term = t, est = ginv(q), df = df, frac_labeler = (1 + 1/M) * B / tt, lo = ginv(q - h), hi = ginv(q + h),
           per_labeler = paste(sprintf("%.2f", map_dbl(D, \(d) mean(d[[t]]))), collapse = " / "))
  })
}
fmt_or <- \(e, l, h) sprintf("%s%.2f (%.2f–%.2f)%s", ifelse(l > 0 | h < 0, "**", ""), exp(e), exp(l), exp(h), ifelse(l > 0 | h < 0, "**", ""))
fmt_sd <- \(e, l, h) sprintf("%.2f (%.2f to %.2f)", e, l, h)
fmt_p  <- \(e, l, h) sprintf("%.1f%% (%.1f–%.1f)", 100 * plogis(e), 100 * plogis(l), 100 * plogis(h))
n_line <- function(N) {
  r <- \(k) { v <- map_dbl(N, k); if (min(v) == max(v)) format(min(v), big.mark = ",") else
    sprintf("%s–%s", format(min(v), big.mark = ","), format(max(v), big.mark = ",")) }
  sprintf("Comments %s; threads %s; subreddits %s (range over Haiku, MiMo, Ember).", r("comments"), r("threads"), r("subreddits"))
}

# ---- Table 1: RQ2 combt ----------------------------------------------------------------------------
cat("Table 1: loading combt fits\n")
F1 <- map(names(labelers), \(l) get_draws(sprintf("data/models/fits/combt_%s.rds", l)))
D1 <- map(F1, "draws")
lab1 <- c(b_Intercept = "Intercept: P(unfavorable) at reference levels",
          b_period2024 = "Period: 2024 (vs 2020–23)", b_period2025M26 = "Period: 2025–26 (vs 2020–23)",
          b_grouplocal = "Community: local (vs general)", b_grouppolitical = "Community: political",
          b_grouptechnical = "Community: technical",
          b_framingregional_state = "Framing: regional / state (vs national)",
          b_framinglocal_specific_facility = "Framing: local facility (vs national)")
re1 <- c(sd_community__Intercept = "SD subreddit intercept", sd_community__p2526 = "SD subreddit 2025–26 slope",
         cor_community__Intercept__p2526 = "Corr. subreddit intercept × 2025–26 slope",
         sd_thread_id__Intercept = "SD thread intercept", sd_thread_id__floc = "SD thread local-framing slope",
         cor_thread_id__Intercept__floc = "Corr. thread intercept × local-framing slope")
fx1 <- rubin(D1, names(lab1)); rx1 <- rubin_re(D1, names(re1))
t1 <- bind_rows(fx1 |> mutate(block = "fixed"), rx1 |> mutate(block = "random")) |>
  mutate(label = c(lab1, re1)[term])
write_csv(t1, file.path(csv_dir, "table1_rq2.csv"))
md1 <- c(
  "## Table 1. Unfavorable stance (RQ2): multilevel logistic regression",
  "",
  "Outcome: comment is unfavorable (1) vs favorable or neutral (0), among comments with a stance and a framing. Model `combt`: Student-t (df = 4) random effects, with a 2025–26 slope varying by subreddit and a local-framing slope varying by thread. Odds ratios with 95% CIs pooled over the three labelers by Rubin's rules; **bold** = CI excludes 1. Random effects (logit scale) pooled the same way, with SDs on the log scale and correlations on the Fisher z scale, back-transformed.",
  "",
  "| Term | Odds ratio (95% CI) | Per labeler (Haiku / MiMo / Ember) | Share of variance from labeler |",
  "|---|---|---|---|",
  fx1 |> filter(term != "b_Intercept") |>
    transmute(s = sprintf("| %s | %s | %s | %.0f%% |", lab1[term], fmt_or(est, lo, hi), per_labeler, 100 * frac_labeler)) |> pull(s),
  fx1 |> filter(term == "b_Intercept") |>
    transmute(s = sprintf("| %s | %s | | %.0f%% |", lab1[term], fmt_p(est, lo, hi), 100 * frac_labeler)) |> pull(s),
  "| *Random effects* | | | |",
  rx1 |> transmute(s = sprintf("| %s | %s | %s | %.0f%% |", re1[term], fmt_sd(est, lo, hi), per_labeler, 100 * frac_labeler)) |> pull(s),
  "",
  n_line(map(F1, "n")) |> paste("Reference levels: 2020–23, general community, national framing."),
  "")

# ---- Table 2: RQ3 reasons main ---------------------------------------------------------------------
cat("Table 2: loading reasons main fits\n")
reasons <- c("water", "grid_reliability", "climate", "energy_prices", "land_use", "corporate_power", "jobs",
             "noise", "ai_link", "tax_incentives", "taxes_revenue", "other")
rlab <- c(water = "Water", grid_reliability = "Grid / power demand", climate = "Climate", energy_prices = "Power bills",
          land_use = "Land use", corporate_power = "Corporate power", jobs = "Jobs", noise = "Noise", ai_link = "AI link",
          tax_incentives = "Tax breaks for developers", taxes_revenue = "Local tax revenue", other = "Other")
extra2 <- function(d) as_tibble(set_names(map(reasons, \(r)
  d[[sprintf("b_reason%s:stancefavorable", r)]] - d[[sprintf("b_reason%s:stanceunfavorable", r)]]),
  sprintf("d_reason%s:fav_vs_unf", reasons)))
F2 <- map(names(labelers), \(l) get_draws(sprintf("data/models/reasons/fits/main_%s.rds", l), extra2))
D2 <- map(F2, "draws")
cols2 <- c(base = "", fav = ":stancefavorable", unf = ":stanceunfavorable", fvu = ":fav_vs_unf",
           p24 = ":period2024", p2526 = ":period2025M26", loc = ":grouplocal", pol = ":grouppolitical", tec = ":grouptechnical")
terms2 <- expand_grid(reason = reasons, col = names(cols2)) |>
  mutate(term = paste0(if_else(col == "fvu", "d_reason", "b_reason"), reason, cols2[col]))
fx2 <- rubin(D2, terms2$term) |> left_join(terms2, by = "term")
re2 <- c(`sd_reason:thread_id__Intercept` = "SD reason × thread intercept",
         `sd_reason:community__Intercept` = "SD reason × subreddit intercept",
         `sd_community:thread_id__Intercept` = "SD thread intercept (shared across reasons)",
         sd_community__Intercept = "SD subreddit intercept (shared across reasons)")
rx2 <- rubin_re(D2, names(re2))
write_csv(bind_rows(fx2 |> mutate(block = "fixed"), rx2 |> mutate(block = "random")), file.path(csv_dir, "table2_rq3.csv"))
cell <- function(r, k) { x <- fx2 |> filter(reason == r, col == k); if (k == "base") fmt_p(x$est, x$lo, x$hi) else fmt_or(x$est, x$lo, x$hi) }
hdr <- c(base = "Baseline P(cited)", fav = "Favorable vs neutral", unf = "Unfavorable vs neutral",
         fvu = "Favorable vs unfavorable", p24 = "2024 vs 2020–23", p2526 = "2025–26 vs 2020–23",
         loc = "Local vs general", pol = "Political vs general", tec = "Technical vs general")
row_md <- \(ks) map_chr(reasons, \(r) paste0("| ", rlab[[r]], " | ", paste(map_chr(ks, \(k) cell(r, k)), collapse = " | "), " |"))
md2 <- c(
  "## Table 2. Reasons cited (RQ3): stacked multilevel logistic regression",
  "",
  "Outcome: comment cites the reason (1/0), 12 reasons stacked; every predictor is interacted with reason, so each row is that reason's own effects. Random intercepts: shared thread and subreddit, reason × thread, reason × subreddit. Odds ratios with 95% CIs pooled over the three labelers by Rubin's rules; **bold** = CI excludes 1. *Favorable vs unfavorable* is the difference of the two stance coefficients: above 1, supporters cite the reason more than opponents. Baseline: probability that a neutral comment in a general subreddit in 2020–23 cites the reason, for a typical thread.",
  "",
  "**2a. Stance: who cites the reason**",
  "",
  paste0("| Reason | ", paste(hdr[c("base", "fav", "unf", "fvu")], collapse = " | "), " |"), "|---|---|---|---|---|",
  row_md(c("base", "fav", "unf", "fvu")),
  "",
  "**2b. Period and community: when and where the reason is cited**",
  "",
  paste0("| Reason | ", paste(hdr[c("p24", "p2526", "loc", "pol", "tec")], collapse = " | "), " |"), "|---|---|---|---|---|---|",
  row_md(c("p24", "p2526", "loc", "pol", "tec")),
  "",
  "**2c. Random effects** (SD, logit scale, Rubin's rules on the log scale with 95% CI; per labeler Haiku / MiMo / Ember)",
  "",
  "| Term | SD (95% CI) | Per labeler | Share of variance from labeler |", "|---|---|---|---|",
  rx2 |> transmute(s = sprintf("| %s | %s | %s | %.0f%% |", re2[term], fmt_sd(est, lo, hi), per_labeler, 100 * frac_labeler)) |> pull(s),
  "",
  n_line(map(F2, "n")) |> paste("`economic_competitiveness` is not modelled (undetected on the gold set)."),
  "")

writeLines(c("# Regression tables: multilevel logits for RQ2 and RQ3", "",
             "Generated by `scripts/20_regression_tables.R` from the saved brms fits. Interpretation and caveats: [mixed_models_findings.md](mixed_models_findings.md) (Table 1) and [reasons_models_findings.md](reasons_models_findings.md) (Table 2).", "",
             md1, md2), md_path)
cat("wrote", md_path, "and", csv_dir, "\n")
