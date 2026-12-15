# =============================================================================
# 16_mixed_models.R
# RQ2 trend model: is a stance-bearing comment unfavorable, by period, community group and framing,
# with comments clustered in threads and threads in subreddits. One fit per labeler (Haiku, MiMo,
# Ember; Bolt as a diagnostic), pooled across the three labelers of record.
# Findings and recommendations for the paper: planning-docs/mixed_models_findings.md
#
# Outcome: unfavorable (1) vs favorable or neutral_mixed (0), among comments the labeler gave a
#   stance (favorable / unfavorable / neutral_mixed) AND a framing (local / regional / national).
# Predictors: period (2020-23 ref, 2024, 2025-26), community_group (general ref, local, political,
#   technical), framing (national_abstract ref, regional_state, local_specific_facility).
#
# brms models (binomial on counts per thread x period x group x framing cell; same likelihood as the
# comment-level Bernoulli model because every predictor is categorical):
#   base    (1 | community/thread_id)
#   tdist   Student-t (df fixed at 4) intercepts for subreddit and thread
#   pslope  (1 + p2526 | community) + (1 | thread_id)          2025-26 effect varies by subreddit
#   fslope  (1 | community) + (1 + floc | thread_id)           local-framing effect varies by thread
#   combn   pslope + fslope, normal random effects
#   combt   pslope + fslope, Student-t (df = 4) random effects  <- primary model for the paper
# Why df is fixed: with df free, the degrees of freedom are barely identified (thread df 90% interval
# 5-43) and brms's scale-mixture parameterization funnels (Rhat 1.2-1.4). Fixed df = 4 samples cleanly.
#
# Steps (--step, default all):
#   data   build the cell counts from the cleaned corpus and each labeler's labels.csv
#   lme4   frequentist check: glm, glmer (1|thread), glmer (1|community/thread); Rubin's-rules pooling
#   fit    fit the brms models (cached: an existing fit is reused unless --refit)
#   pool   per-labeler coefficients, diagnostics, posterior predictive check, subreddit slopes,
#          pooling across labelers (stacked draws and Rubin's rules), predicted shares by period
#   cv     10-fold cross-validation by thread for one labeler (slow: about 4-19 min per model)
#   all    data, lme4, fit, pool (not cv)
#
# Outputs (git-ignored, under --out-dir, default data/models/):
#   cells_<labeler>.csv            aggregated counts (thread ids, no text)
#   fits/<model>_<labeler>.rds     brms fits
#   tables/lme4_coefs.csv, lme4_pooled.csv
#   tables/brms_coefs.csv          every fixed effect, SD and correlation, per model x labeler
#   tables/brms_diagnostics.csv    divergences, max Rhat, min bulk/tail ESS, run time
#   tables/brms_ppc.csv            observed vs predicted thread-level unfavorable shares (q10/q50/q90)
#   tables/subreddit_slopes.csv    subreddit-specific 2025-26 effects (pslope, combn, combt)
#   tables/pooled_coefs.csv        pooled over Haiku/MiMo/Ember: stacked draws and Rubin's rules
#   tables/shares.csv              P(unfavorable) by period, standardized and population-averaged
#                                  (per labeler, and pooled_HME = stacked draws)
#   tables/shares_rubin.csv        the same shares and changes pooled with Rubin's rules (use these)
#   tables/cv_elpd.csv, cv_pointwise_<model>.rds
#
# Usage (from the project root):
#   Rscript scripts/16_mixed_models.R                       # data + lme4 + fit + pool, ~50 min on 4 cores
#   Rscript scripts/16_mixed_models.R --step pool           # re-tabulate from cached fits
#   Rscript scripts/16_mixed_models.R --step cv --cv-models base,combn,combt
#   Rscript scripts/16_mixed_models.R --step fit --models combt --labelers haiku --refit
#
# Needs: tidyverse, lme4, brms (>= 2.21), posterior, matrixStats, and cmdstanr with CmdStan
# (falls back to rstan if cmdstanr is not installed). Tested with R 4.5.1, brms 2.23.0, CmdStan 2.40.
# =============================================================================
suppressPackageStartupMessages({
  library(tidyverse); library(lme4); library(brms); library(posterior); library(matrixStats)
})

args <- commandArgs(trailingOnly = TRUE)
opt <- function(name, default = NULL) {
  i <- match(paste0("--", name), args)
  if (is.na(i) || i == length(args)) default else args[i + 1]
}
flag     <- function(name) paste0("--", name) %in% args
splitc   <- function(x) strsplit(x, ",")[[1]]
step     <- opt("step", "all")
out_dir  <- opt("out-dir", "data/models")
corpus   <- opt("corpus", "data/clean/reddit_comments_clean.csv")
cores    <- as.integer(opt("cores", "4"))
seed     <- as.integer(opt("seed", "2026"))
refit    <- flag("refit")
stopifnot(step %in% c("data", "lme4", "fit", "pool", "cv", "all"))

runs <- c(haiku = "data/runs/full_r1", mimo = "data/runs/mimo_full_r1",
          ember = "data/runs/ember_full_r1", bolt = "data/runs/full_bolt_e4b_v2_2")
of_record  <- c("haiku", "mimo", "ember")                  # the labelers pooled for the paper
all_models <- c("base", "tdist", "pslope", "fslope", "combn", "combt")
labelers   <- splitc(opt("labelers", "haiku,mimo,ember,bolt"))
models     <- splitc(opt("models", paste(all_models, collapse = ",")))
bolt_models <- c("base")                                  # Bolt is a diagnostic labeler: base model only
cv_labeler <- opt("cv-labeler", "haiku")
cv_models  <- splitc(opt("cv-models", paste(all_models, collapse = ",")))
cv_k       <- as.integer(opt("cv-k", "10"))

dir.create(file.path(out_dir, "fits"), recursive = TRUE, showWarnings = FALSE)
dir.create(file.path(out_dir, "tables"), recursive = TRUE, showWarnings = FALSE)
tab <- function(x, f) { write_csv(x, file.path(out_dir, "tables", f)); cat("  wrote", file.path(out_dir, "tables", f), "\n") }
fit_path <- function(m, l) file.path(out_dir, "fits", sprintf("%s_%s.rds", m, l))
options(mc.cores = cores,
        brms.backend = if (requireNamespace("cmdstanr", quietly = TRUE)) "cmdstanr" else "rstan")
rd <- \(f) read_csv(f, col_types = cols(.default = col_character()), show_col_types = FALSE, progress = FALSE)

# ---- data -------------------------------------------------------------------------------------
period_of <- function(year) {
  y <- pmax(as.integer(year), 2020L)                       # the corpus starts in 2020
  factor(case_when(y <= 2023 ~ "2020-23", y == 2024 ~ "2024", TRUE ~ "2025-26"),
         levels = c("2020-23", "2024", "2025-26"))
}
comment_data <- function(l) {
  meta <- rd(corpus) |> select(doc_id, thread_id, community, community_group, year)
  lab  <- rd(file.path(runs[[l]], "labels.csv")) |> filter(valid == "TRUE") |> select(doc_id, stance, framing)
  meta |> inner_join(lab, by = "doc_id") |>
    filter(stance %in% c("favorable", "unfavorable", "neutral_mixed"),
           framing %in% c("local_specific_facility", "regional_state", "national_abstract")) |>
    mutate(y = as.integer(stance == "unfavorable"), period = period_of(year),
           group = relevel(factor(community_group), ref = "general"),
           framing = relevel(factor(framing), ref = "national_abstract"))
}
cells_of <- function(d) {
  d |> group_by(community, thread_id, group, period, framing) |>
    summarise(k = sum(y), n = n(), .groups = "drop") |>
    mutate(p2526 = as.integer(period == "2025-26"), floc = as.integer(framing == "local_specific_facility"))
}
load_cells <- function(l) {
  f <- file.path(out_dir, sprintf("cells_%s.csv", l))
  read_csv(f, show_col_types = FALSE, col_types = cols(community = "c", thread_id = "c", .default = col_guess())) |>
    mutate(period = factor(period, levels = c("2020-23", "2024", "2025-26")),
           group = relevel(factor(group), ref = "general"),
           framing = relevel(factor(framing), ref = "national_abstract"))
}
if (step %in% c("data", "all")) {
  cat("== data ==\n")
  for (l in labelers) {
    d <- comment_data(l); a <- cells_of(d)
    write_csv(a, file.path(out_dir, sprintf("cells_%s.csv", l)))
    span <- a |> group_by(community) |> summarise(s = any(p2526 == 1) & any(p2526 == 0)) |> pull(s) |> sum()
    cat(sprintf("  %-6s %6d comments, %4d cells, %d threads, %d subreddits (%d with threads before and after 2025)\n",
                l, nrow(d), nrow(a), n_distinct(a$thread_id), n_distinct(a$community), span))
  }
}

# ---- lme4 check -------------------------------------------------------------------------------
rubin <- function(est, var) {                             # est, var: terms x labelers
  M <- ncol(est); qbar <- rowMeans(est); ubar <- rowMeans(var); b <- apply(est, 1, var)
  tt <- ubar + (1 + 1/M) * b; r <- (1 + 1/M) * b / ubar; df <- pmin((M - 1) * (1 + 1/r)^2, 9999)
  tibble(term = rownames(est), est = qbar, se_within = sqrt(ubar), se_between = sqrt(b), se_total = sqrt(tt),
         frac_labeler = (1 + 1/M) * b / tt, df = df, p = 2 * pt(-abs(qbar / sqrt(tt)), df))
}
if (step %in% c("lme4", "all")) {
  cat("== lme4 ==\n")
  ctl <- glmerControl(optimizer = "bobyqa")
  res <- list(); coefs <- list()
  for (l in labelers) {
    d <- comment_data(l)
    f_glm  <- glm(y ~ period + group + framing, family = binomial, data = d)
    f_th   <- glmer(y ~ period + group + framing + (1 | thread_id), family = binomial, data = d, control = ctl)
    f_nest <- glmer(y ~ period + group + framing + (1 | community/thread_id), family = binomial, data = d, control = ctl)
    for (nm in c("naive", "thread", "nested")) {
      f <- list(naive = f_glm, thread = f_th, nested = f_nest)[[nm]]
      b <- if (nm == "naive") coef(f) else fixef(f)
      coefs[[paste(l, nm)]] <- tibble(labeler = l, model = nm, term = names(b), est = b, se = sqrt(diag(as.matrix(vcov(f)))))
    }
    vc <- as.data.frame(VarCorr(f_nest))
    cat(sprintf("  %-6s 2025-26: naive %.3f, thread %.3f, nested %.3f (SE %.3f); var thread %.3f, subreddit %.3f; latent ICC %.3f\n",
                l, coef(f_glm)["period2025-26"], fixef(f_th)["period2025-26"], fixef(f_nest)["period2025-26"],
                sqrt(vcov(f_nest)["period2025-26", "period2025-26"]),
                vc$vcov[vc$grp == "thread_id:community"], vc$vcov[vc$grp == "community"], sum(vc$vcov) / (sum(vc$vcov) + pi^2/3)))
    res[[l]] <- list(b = fixef(f_nest), V = diag(as.matrix(vcov(f_nest))))
  }
  tab(bind_rows(coefs), "lme4_coefs.csv")
  if (all(of_record %in% names(res))) {
    p <- rubin(sapply(res[of_record], `[[`, "b"), sapply(res[of_record], `[[`, "V"))
    tab(p, "lme4_pooled.csv"); print(p |> mutate(across(where(is.numeric), \(x) round(x, 3))), n = Inf)
  }
}

# ---- brms specs -------------------------------------------------------------------------------
pri <- c(prior(normal(0, 1.5), class = b), prior(student_t(3, 0, 2.5), class = Intercept),
         prior(student_t(3, 0, 1), class = sd))
pri_cor <- c(pri, prior(lkj(2), class = cor))
df4 <- c(prior(constant(4), class = df, group = community), prior(constant(4), class = df, group = thread_id))
fx <- "k | trials(n) ~ period + group + framing + "
specs <- list(
  base   = list(f = paste0(fx, "(1 | community/thread_id)"), p = pri),
  tdist  = list(f = paste0(fx, "(1 | gr(community, dist = 'student')) + (1 | gr(thread_id, dist = 'student'))"), p = c(pri, df4)),
  pslope = list(f = paste0(fx, "(1 + p2526 | community) + (1 | thread_id)"), p = pri_cor),
  fslope = list(f = paste0(fx, "(1 | community) + (1 + floc | thread_id)"), p = pri_cor),
  combn  = list(f = paste0(fx, "(1 + p2526 | community) + (1 + floc | thread_id)"), p = pri_cor),
  combt  = list(f = paste0(fx, "(1 + p2526 | gr(community, dist = 'student')) + (1 + floc | gr(thread_id, dist = 'student'))"), p = c(pri_cor, df4))
)
fit_one <- function(m, a, iter = 3000, warmup = 1000, ...) {
  brm(bf(as.formula(specs[[m]]$f)), data = a, family = binomial(), prior = specs[[m]]$p,
      chains = 4, iter = iter, warmup = warmup, seed = seed,
      control = list(adapt_delta = if (m == "base") 0.95 else 0.97, max_treedepth = 12),
      refresh = 0, silent = 2, ...)
}
todo <- function() {
  x <- expand_grid(labeler = labelers, model = models)
  x |> filter(model %in% all_models, labeler %in% of_record | model %in% bolt_models)
}

if (step %in% c("fit", "all")) {
  cat("== fit ==\n")
  diag <- list()
  for (i in seq_len(nrow(todo()))) {
    l <- todo()$labeler[i]; m <- todo()$model[i]; out <- fit_path(m, l)
    if (file.exists(out) && !refit) { cat(sprintf("  %-6s %-6s cached\n", l, m)); next }
    t0 <- Sys.time(); fit <- fit_one(m, load_cells(l)); secs <- as.numeric(Sys.time() - t0, units = "secs")
    fit$run_secs <- secs; saveRDS(fit, out)
    cat(sprintf("  %-6s %-6s %.0fs\n", l, m, secs))
  }
}

# ---- pool -------------------------------------------------------------------------------------
fixed_terms <- c("b_period2024", "b_period2025M26", "b_grouplocal", "b_grouppolitical", "b_grouptechnical",
                 "b_framingregional_state", "b_framinglocal_specific_facility")
summ <- function(x) tibble(mean = mean(x), sd = sd(x), q2.5 = quantile(x, .025), q97.5 = quantile(x, .975), p_gt0 = mean(x > 0))

# standardized shares: every observed cell set to period p, keeping its own thread and subreddit effects
std_shares <- function(fit, nd = 2000) {
  d <- fit$data; per <- levels(d$period)
  sapply(per, function(p) {
    x <- d; x$period <- factor(p, levels = per); if ("p2526" %in% names(x)) x$p2526 <- as.integer(p == "2025-26")
    rowSums(posterior_epred(fit, newdata = x, ndraws = nd, seed = seed)) / sum(d$n)
  })
}
# population-averaged shares (base model only): integrate over a new subreddit + thread effect,
# N(0, sd_sub^2 + sd_thread^2), within each draw; the same nodes for every period
pa_shares <- function(fit) {
  d <- fit$data; w <- d$n / sum(d$n); dr <- as_draws_df(fit); z <- qnorm(ppoints(41))
  X <- model.matrix(~ group + framing, d); bn <- c("b_Intercept", paste0("b_", colnames(X)[-1]))
  eta0 <- as.matrix(as.data.frame(dr)[, bn]) %*% t(X)
  s <- sqrt(dr$sd_community__Intercept^2 + dr$`sd_community:thread_id__Intercept`^2)
  sapply(list(`2020-23` = 0, `2024` = dr$b_period2024, `2025-26` = dr$b_period2025M26), function(bp) {
    eta <- eta0 + bp
    sapply(seq_len(nrow(eta)), function(i) mean(sapply(z, \(zz) sum(w * plogis(eta[i, ] + zz * s[i])))))
  })
}
share_rows <- function(S, labeler, model, type) {
  bind_rows(
    map_dfr(colnames(S), \(p) summ(S[, p]) |> mutate(quantity = p)),
    summ(S[, 3] - S[, 1]) |> mutate(quantity = "2025-26 minus 2020-23"),
    summ(S[, 2] - S[, 1]) |> mutate(quantity = "2024 minus 2020-23")) |>
    mutate(labeler = labeler, model = model, type = type, .before = 1)
}
# Rubin's rules on the shares (percentage-point scale), from each labeler's posterior mean and SD,
# so the share intervals are on the same footing as the pooled coefficients
rubin_shares <- function(sh, labelers = of_record) {
  M <- length(labelers)
  sh |> filter(labeler %in% labelers) |> group_by(model, type, quantity) |>
    filter(n() == M) |>
    summarise(est = mean(mean), W = mean(sd^2), B = var(mean), .groups = "drop") |>
    mutate(total_sd = sqrt(W + (1 + 1/M) * B), r = (1 + 1/M) * B / W,
           df = pmin((M - 1) * (1 + 1/r)^2, 9999), frac_labeler = (1 + 1/M) * B / total_sd^2,
           lo95 = est - qt(.975, df) * total_sd, hi95 = est + qt(.975, df) * total_sd,
           sd_within = sqrt(W), sd_between = sqrt(B)) |>
    select(model, type, quantity, est, lo95, hi95, total_sd, sd_within, sd_between, frac_labeler, df)
}

if (step %in% c("pool", "all")) {
  cat("== pool ==\n")
  have <- todo() |> filter(file.exists(fit_path(model, labeler)))
  fits <- pmap(have, \(labeler, model) readRDS(fit_path(model, labeler))) |> set_names(paste(have$model, have$labeler))
  coefs <- list(); diags <- list(); ppc <- list(); slopes <- list(); shares <- list(); draws <- list()
  for (i in seq_len(nrow(have))) {
    l <- have$labeler[i]; m <- have$model[i]; f <- fits[[paste(m, l)]]; dr <- as_draws_df(f)
    v <- c(fixed_terms, grep("^(sd_|cor_)", names(dr), value = TRUE))
    coefs[[i]] <- map_dfr(v, \(t) summ(dr[[t]]) |> mutate(term = t, .before = 1)) |> mutate(labeler = l, model = m, .before = 1)
    np <- nuts_params(f); sd_ <- summarise_draws(f, "rhat", "ess_bulk", "ess_tail") |> filter(!grepl("^(z_|udf|dfm|lprior|lp__)", variable))
    diags[[i]] <- tibble(labeler = l, model = m, cells = nrow(f$data), comments = sum(f$data$n),
                         divergences = sum(np$Value[np$Parameter == "divergent__"]),
                         max_treedepth_hits = sum(np$Value[np$Parameter == "treedepth__"] >= 12),
                         max_rhat = max(sd_$rhat, na.rm = TRUE), worst_param = sd_$variable[which.max(sd_$rhat)],
                         min_ess_bulk = min(sd_$ess_bulk, na.rm = TRUE), min_ess_tail = min(sd_$ess_tail, na.rm = TRUE),
                         run_secs = if (is.null(f$run_secs)) NA_real_ else f$run_secs)
    # posterior predictive check: thread-level unfavorable shares
    yrep <- posterior_predict(f, ndraws = 1000, seed = seed); th <- f$data$thread_id
    agg <- \(k) tapply(k, th, sum) / tapply(f$data$n, th, sum)
    obs <- quantile(agg(f$data$k), c(.1, .5, .9)); rep <- t(apply(yrep, 1, \(k) quantile(agg(k), c(.1, .5, .9))))
    ppc[[i]] <- tibble(labeler = l, model = m, quantile = c("q10", "q50", "q90"), observed = obs,
                       pred_lo90 = apply(rep, 2, quantile, .05), pred_hi90 = apply(rep, 2, quantile, .95),
                       p_rep_below_obs = colMeans(sweep(rep, 2, obs, "<")))
    if (m %in% c("pslope", "combn", "combt")) {
      r <- ranef(f, summary = FALSE)$community[, , "p2526"]
      span <- f$data |> group_by(community) |> summarise(ok = any(p2526 == 1) & any(p2526 == 0), n = sum(n)) |> filter(ok)
      eff <- sapply(span$community, \(cn) dr$b_period2025M26 + r[, cn])
      slopes[[i]] <- tibble(labeler = l, model = m, community = span$community, comments = span$n,
                            mean = colMeans(eff), q5 = apply(eff, 2, quantile, .05), q95 = apply(eff, 2, quantile, .95), p_gt0 = colMeans(eff > 0))
    }
    S <- std_shares(f); shares[[length(shares) + 1]] <- share_rows(S, l, m, "standardized")
    draws[[paste(m, l)]] <- list(std = S)
    if (m == "base") { P <- pa_shares(f); shares[[length(shares) + 1]] <- share_rows(P, l, m, "population_averaged"); draws[[paste(m, l)]]$pa <- P }
    cat(sprintf("  %-6s %-6s tabulated\n", l, m))
  }
  tab(bind_rows(coefs), "brms_coefs.csv"); tab(bind_rows(diags), "brms_diagnostics.csv")
  tab(bind_rows(ppc), "brms_ppc.csv"); tab(bind_rows(slopes), "subreddit_slopes.csv")
  # pooled over the labelers of record: stacked draws (equal draws per labeler) and Rubin's rules
  pooled <- list()
  for (m in unique(have$model)) {
    if (!all(paste(m, of_record) %in% names(fits))) next
    D <- map(paste(m, of_record), \(k) as_draws_df(fits[[k]]))
    for (t in fixed_terms) {
      x <- unlist(map(D, \(d) d[[t]])); mu <- map_dbl(D, \(d) mean(d[[t]])); W <- mean(map_dbl(D, \(d) var(d[[t]]))); B <- var(mu)
      tt <- W + (1 + 1/3) * B; r <- (1 + 1/3) * B / W; df <- min(2 * (1 + 1/r)^2, 9999)
      pooled[[length(pooled) + 1]] <- summ(x) |> rename_with(\(n) paste0("stacked_", n)) |>
        mutate(model = m, term = t, .before = 1) |>
        mutate(rubin_est = mean(mu), sd_within = sqrt(W), sd_between = sqrt(B), rubin_sd = sqrt(tt),
               frac_labeler = (1 + 1/3) * B / tt, rubin_df = df,
               rubin_lo95 = mean(mu) - qt(.975, df) * sqrt(tt), rubin_hi95 = mean(mu) + qt(.975, df) * sqrt(tt))
    }
    for (ty in c("std", "pa")) {
      if (is.null(draws[[paste(m, of_record[1])]][[ty]])) next
      S <- do.call(rbind, map(paste(m, of_record), \(k) draws[[k]][[ty]]))
      shares[[length(shares) + 1]] <- share_rows(S, "pooled_HME", m, c(std = "standardized", pa = "population_averaged")[[ty]])
    }
  }
  tab(bind_rows(pooled), "pooled_coefs.csv"); tab(bind_rows(shares), "shares.csv")
  tab(rubin_shares(bind_rows(shares)), "shares_rubin.csv")
  cat("\nPooled (Haiku+MiMo+Ember), stacked mean [95% CrI] and Rubin SD:\n")
  bind_rows(pooled) |> filter(term %in% c("b_period2024", "b_period2025M26", "b_framinglocal_specific_facility")) |>
    transmute(model, term, est = sprintf("%.2f [%.2f, %.2f]", stacked_mean, stacked_q2.5, stacked_q97.5), rubin_sd = round(rubin_sd, 3)) |>
    print(n = Inf)
}

# ---- cv ---------------------------------------------------------------------------------------
if (step == "cv") {
  cat(sprintf("== cv: %d-fold by thread, labeler %s ==\n", cv_k, cv_labeler))
  a <- load_cells(cv_labeler); set.seed(seed)
  th <- sort(unique(as.character(a$thread_id))); fold_of <- setNames(sample(rep(seq_len(cv_k), length.out = length(th))), th)
  res <- list()
  for (m in cv_models) {
    pf <- file.path(out_dir, "tables", sprintf("cv_pointwise_%s_%s.rds", m, cv_labeler))
    if (file.exists(pf) && !refit) { res[[m]] <- readRDS(pf); cat(sprintf("  %-6s cached\n", m)); next }
    t0 <- Sys.time(); fo <- fold_of[as.character(a$thread_id)]; elpd <- numeric(nrow(a)); tmpl <- NULL
    for (k in seq_len(cv_k)) {
      tr <- a[fo != k, ]
      fk <- if (is.null(tmpl)) fit_one(m, tr, iter = 2000, warmup = 1000)
            else update(tmpl, newdata = tr, chains = 4, iter = 2000, warmup = 1000, seed = seed, refresh = 0, silent = 2, recompile = FALSE)
      tmpl <- fk
      # held-out threads are new levels; resample fitted levels so normal and Student-t models are treated alike
      ll <- log_lik(fk, newdata = a[fo == k, ], allow_new_levels = TRUE, sample_new_levels = "uncertainty")
      elpd[fo == k] <- colLogSumExps(ll) - log(nrow(ll))
    }
    res[[m]] <- tibble(thread_id = a$thread_id, elpd = elpd); saveRDS(res[[m]], pf)
    cat(sprintf("  %-6s elpd %.1f (%.0f min)\n", m, sum(elpd), as.numeric(Sys.time() - t0, units = "mins")))
  }
  tl <- sapply(res, \(x) tapply(x$elpd, as.character(x$thread_id), sum)); best <- names(which.max(colSums(tl)))
  out <- map_dfr(colnames(tl), \(m) {
    db <- tl[, m] - tl[, best]; d0 <- if ("base" %in% colnames(tl)) tl[, m] - tl[, "base"] else NA
    tibble(labeler = cv_labeler, model = m, elpd = sum(tl[, m]), diff_vs_best = sum(db), se_vs_best = sd(db) * sqrt(nrow(tl)),
           diff_vs_base = sum(d0), se_vs_base = sd(d0) * sqrt(nrow(tl)), threads = nrow(tl))
  }) |> arrange(desc(elpd))
  tab(out, sprintf("cv_elpd_%s.csv", cv_labeler)); print(out |> mutate(across(where(is.numeric), \(x) round(x, 1))))
}
cat("done\n")
