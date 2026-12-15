# =============================================================================
# 17_reasons_models.R
# RQ3 reasons model: which concerns and benefits come up, which go with support and which with
# opposition, and whether the mix shifted over time. Comments clustered in threads, threads in
# subreddits. One fit per labeler of record (Haiku, MiMo, Ember), pooled with Rubin's rules, as in
# scripts/16_mixed_models.R (whose conventions, priors and pooling this script follows).
# Findings and recommendations for the paper: planning-docs/reasons_models_findings.md
#
# Unit: a comment the labeler gave a stance (favorable / unfavorable / neutral_mixed), i.e. every
#   on-topic or related-context comment. Denominator for every share: stance-bearing comments.
# Outcome: reason r cited (1/0), stacked over 12 reasons (long format: comment x reason).
#   economic_competitiveness is left out of the model: no labeler detected it on the gold set
#   (0 of 7), so its labels are unvalidated. It is tabulated descriptively only.
# Predictors (each interacted with reason, so every reason has its own effect):
#   stance (neutral_mixed ref, favorable, unfavorable), period (2020-23 ref, 2024, 2025-26),
#   community_group (general ref, local, political, technical).
#
# brms models (binomial on counts per thread x period x group x stance x reason cell; the same
# likelihood as a comment x reason Bernoulli model, because every predictor is categorical):
#   main   k | trials(n) ~ 0 + reason + reason:stance + reason:period + reason:group
#            + (1 | community/thread_id)      shared: some threads cite more reasons of every kind
#            + (1 | reason:thread_id)         thread-specific topics (the water-permit thread)
#            + (1 | reason:community)         subreddit-specific topics
#   shift  main + reason:stance:period        has each side's mix of reasons changed?
# Aggregating to cells drops the dependence between reasons within one comment (a comment citing
# water and noise). That affects only the covariance between reasons' estimates, not any single
# reason's coefficients or shares.
#
# Steps (--step, default all):
#   data    build the long-format cell counts from the cleaned corpus and each labeler's labels.csv
#   desc    descriptive tables: raw prevalence by period and by stance, per labeler
#   lme4    frequentist check of `main` (glmer) and the stance-on-reasons complement (comment level):
#           unfavorable vs not and favorable vs not ~ period + group + framing + 12 reason flags
#   fit     fit the brms models (cached unless --refit)
#   pool    coefficients, diagnostics, posterior predictive check, standardized shares (by period, by
#           stance, by stance x period), the mix, and Rubin's-rules pooling over the labelers
#   rubin   re-pool shares.csv into shares_rubin.csv (seconds; after a change to the pooling only)
#   all     data, desc, lme4, fit, pool
#
# Outputs (git-ignored, under --out-dir, default data/models/reasons/):
#   cells_<labeler>.csv, fits/<model>_<labeler>.rds
#   tables/desc_prevalence.csv            raw shares per labeler x reason x period / stance
#   tables/lme4_main.csv, lme4_stance.csv, lme4_stance_pooled.csv
#   tables/brms_coefs.csv, brms_diagnostics.csv, brms_ppc.csv
#   tables/pooled_coefs.csv               Rubin's rules (and stacked draws) on every fixed effect and
#                                         on derived contrasts (favorable minus unfavorable)
#   tables/shares.csv                     per labeler: standardized P(cite r) by period, by stance,
#                                         by stance x period (shift only), and the mix (share of all
#                                         reason mentions), with changes vs 2020-23
#   tables/shares_rubin.csv               the same, pooled with Rubin's rules (use these)
#
# Usage (from the project root):
#   Rscript scripts/17_reasons_models.R
#   Rscript scripts/17_reasons_models.R --step pool
#   Rscript scripts/17_reasons_models.R --step fit --models main --labelers haiku --refit
#
# Needs: tidyverse, lme4, brms (>= 2.21), posterior, and cmdstanr with CmdStan (falls back to rstan).
# =============================================================================
suppressPackageStartupMessages({
  library(tidyverse); library(lme4); library(brms); library(posterior)
})

args <- commandArgs(trailingOnly = TRUE)
opt <- function(name, default = NULL) {
  i <- match(paste0("--", name), args)
  if (is.na(i) || i == length(args)) default else args[i + 1]
}
flag     <- function(name) paste0("--", name) %in% args
splitc   <- function(x) strsplit(x, ",")[[1]]
step     <- opt("step", "all")
out_dir  <- opt("out-dir", "data/models/reasons")
corpus   <- opt("corpus", "data/clean/reddit_comments_clean.csv")
cores    <- as.integer(opt("cores", "4"))
seed     <- as.integer(opt("seed", "2026"))
ndraws   <- as.integer(opt("ndraws", "1000"))
refit    <- flag("refit")
stopifnot(step %in% c("data", "desc", "lme4", "fit", "pool", "rubin", "all"))

runs <- c(haiku = "data/runs/full_r1", mimo = "data/runs/mimo_full_r1", ember = "data/runs/ember_full_r1")
of_record  <- names(runs)
all_models <- c("main", "shift")
labelers   <- splitc(opt("labelers", paste(of_record, collapse = ",")))
models     <- splitc(opt("models", paste(all_models, collapse = ",")))

all_reasons <- c("energy_prices", "grid_reliability", "water", "noise", "land_use", "jobs", "taxes_revenue",
                 "tax_incentives", "climate", "ai_link", "corporate_power", "economic_competitiveness", "other")
reasons <- setdiff(all_reasons, "economic_competitiveness")     # modelled
periods <- c("2020-23", "2024", "2025-26")
stances <- c("neutral_mixed", "favorable", "unfavorable")

dir.create(file.path(out_dir, "fits"), recursive = TRUE, showWarnings = FALSE)
dir.create(file.path(out_dir, "tables"), recursive = TRUE, showWarnings = FALSE)
tab <- function(x, f) { write_csv(x, file.path(out_dir, "tables", f)); cat("  wrote", file.path(out_dir, "tables", f), "\n") }
fit_path <- function(m, l) file.path(out_dir, "fits", sprintf("%s_%s.rds", m, l))
options(mc.cores = cores,
        brms.backend = if (requireNamespace("cmdstanr", quietly = TRUE)) "cmdstanr" else "rstan")
rd <- \(f) read_csv(f, col_types = cols(.default = col_character()), show_col_types = FALSE, progress = FALSE)

# ---- data -------------------------------------------------------------------------------------
period_of <- function(year) {
  y <- pmax(as.integer(year), 2020L)
  factor(case_when(y <= 2023 ~ "2020-23", y == 2024 ~ "2024", TRUE ~ "2025-26"), levels = periods)
}
comment_data <- function(l) {
  meta <- rd(corpus) |> select(doc_id, thread_id, community, community_group, year)
  lab  <- rd(file.path(runs[[l]], "labels.csv")) |> filter(valid == "TRUE") |>
    select(doc_id, stance, framing, all_of(paste0("reason_", all_reasons)))
  meta |> inner_join(lab, by = "doc_id") |>
    filter(stance %in% stances) |>
    mutate(across(starts_with("reason_"), as.integer),
           period = period_of(year),
           stance = factor(stance, levels = stances),
           group = relevel(factor(community_group), ref = "general"))
}
cells_of <- function(d) {
  d |> group_by(community, thread_id, group, period, stance) |>
    summarise(n = n(), across(all_of(paste0("reason_", reasons)), sum), .groups = "drop") |>
    pivot_longer(starts_with("reason_"), names_to = "reason", names_prefix = "reason_", values_to = "k")
}
factorize <- function(a) {
  a |> mutate(reason = factor(reason, levels = reasons), period = factor(period, levels = periods),
              stance = factor(stance, levels = stances), group = relevel(factor(group), ref = "general"))
}
load_cells <- function(l) {
  read_csv(file.path(out_dir, sprintf("cells_%s.csv", l)), show_col_types = FALSE,
           col_types = cols(community = "c", thread_id = "c", .default = col_guess())) |> factorize()
}
if (step %in% c("data", "all")) {
  cat("== data ==\n")
  for (l in labelers) {
    d <- comment_data(l); a <- cells_of(d)
    write_csv(a, file.path(out_dir, sprintf("cells_%s.csv", l)))
    cat(sprintf("  %-6s %6d comments, %5d cells x %d reasons = %d rows, %d threads, %d subreddits\n",
                l, nrow(d), nrow(a) / length(reasons), length(reasons), nrow(a),
                n_distinct(a$thread_id), n_distinct(a$community)))
  }
}

# ---- descriptive ------------------------------------------------------------------------------
if (step %in% c("desc", "all")) {
  cat("== desc ==\n")
  out <- map_dfr(labelers, function(l) {
    d <- comment_data(l)
    long <- d |> select(doc_id, thread_id, period, stance, starts_with("reason_")) |>
      pivot_longer(starts_with("reason_"), names_to = "reason", names_prefix = "reason_", values_to = "cited")
    bind_rows(
      long |> group_by(reason) |> summarise(share = mean(cited), comments = sum(cited),
                                            threads = n_distinct(thread_id[cited == 1]), .groups = "drop") |>
        mutate(by = "all", level = "all"),
      long |> group_by(reason, level = as.character(period)) |> summarise(share = mean(cited), comments = sum(cited),
                                                                         threads = n_distinct(thread_id[cited == 1]), .groups = "drop") |>
        mutate(by = "period"),
      long |> group_by(reason, level = as.character(stance)) |> summarise(share = mean(cited), comments = sum(cited),
                                                                         threads = n_distinct(thread_id[cited == 1]), .groups = "drop") |>
        mutate(by = "stance"),
      # the reverse direction, for the text: stance mix among comments citing the reason
      long |> filter(cited == 1) |> group_by(reason) |>
        summarise(fav = mean(stance == "favorable"), unf = mean(stance == "unfavorable"), .groups = "drop") |>
        pivot_longer(c(fav, unf), names_to = "level", values_to = "share") |>
        mutate(by = "stance_given_reason", level = c(fav = "favorable", unf = "unfavorable")[level])
    ) |> mutate(labeler = l, .before = 1)
  })
  tab(out, "desc_prevalence.csv")
}

# ---- lme4 check -------------------------------------------------------------------------------
rubin_vec <- function(est, var) {                          # est, var: terms x labelers
  M <- ncol(est); qbar <- rowMeans(est); ubar <- rowMeans(var); b <- apply(est, 1, var)
  tt <- ubar + (1 + 1/M) * b; r <- (1 + 1/M) * b / ubar; df <- pmin((M - 1) * (1 + 1/r)^2, 9999)
  tibble(term = rownames(est), est = qbar, se_within = sqrt(ubar), se_between = sqrt(b), se_total = sqrt(tt),
         frac_labeler = (1 + 1/M) * b / tt, df = df,
         lo95 = qbar - qt(.975, df) * sqrt(tt), hi95 = qbar + qt(.975, df) * sqrt(tt),
         p = 2 * pt(-abs(qbar / sqrt(tt)), df))
}
fx_main <- "0 + reason + reason:stance + reason:period + reason:group"
re_main <- "(1 | community/thread_id) + (1 | reason:thread_id) + (1 | reason:community)"
if (step %in% c("lme4", "all")) {
  cat("== lme4 ==\n")
  ctl <- glmerControl(optimizer = "bobyqa", calc.derivs = FALSE)
  main <- list(); st <- list(); res <- list()
  for (l in labelers) {
    a <- load_cells(l)
    t0 <- Sys.time()
    f <- glmer(as.formula(paste("cbind(k, n - k) ~", fx_main, "+", re_main)), family = binomial, data = a,
               control = ctl, nAGQ = 0)
    vc <- as.data.frame(VarCorr(f))
    main[[l]] <- tibble(labeler = l, term = names(fixef(f)), est = fixef(f), se = sqrt(diag(as.matrix(vcov(f))))) |>
      bind_rows(tibble(labeler = l, term = paste0("sd_", vc$grp), est = vc$sdcor, se = NA_real_))
    cat(sprintf("  %-6s main glmer %.0fs; SDs: %s\n", l, as.numeric(Sys.time() - t0, units = "secs"),
                paste(sprintf("%s %.2f", vc$grp, vc$sdcor), collapse = ", ")))
    # complement: stance on reason flags (comment level, as the RQ2 sample: stance and framing)
    d <- comment_data(l) |>
      filter(framing %in% c("local_specific_facility", "regional_state", "national_abstract")) |>
      mutate(framing = relevel(factor(framing), ref = "national_abstract"))
    rf <- paste(paste0("reason_", reasons), collapse = " + ")
    for (y in c("unfavorable", "favorable")) {
      d$y <- as.integer(d$stance == y)
      g <- glmer(as.formula(paste("y ~ period + group + framing +", rf, "+ (1 | community/thread_id)")),
                 family = binomial, data = d, control = ctl)
      st[[paste(l, y)]] <- tibble(labeler = l, outcome = y, term = names(fixef(g)), est = fixef(g),
                                  se = sqrt(diag(as.matrix(vcov(g)))))
      res[[y]][[l]] <- list(b = fixef(g), V = diag(as.matrix(vcov(g))))
    }
  }
  tab(bind_rows(main), "lme4_main.csv"); tab(bind_rows(st), "lme4_stance.csv")
  if (all(of_record %in% labelers)) {
    p <- map_dfr(c("unfavorable", "favorable"), \(y)
                 rubin_vec(sapply(res[[y]][of_record], `[[`, "b"), sapply(res[[y]][of_record], `[[`, "V")) |>
                   mutate(outcome = y, .before = 1))
    tab(p, "lme4_stance_pooled.csv")
    cat("\nStance on reasons, pooled odds ratios (reason flags only):\n")
    print(p |> filter(grepl("^reason_", term)) |>
            transmute(outcome, term = sub("reason_", "", term), OR = sprintf("%.2f (%.2f-%.2f)", exp(est), exp(lo95), exp(hi95)),
                      frac_labeler = round(frac_labeler, 2)), n = Inf)
  }
}

# ---- brms specs -------------------------------------------------------------------------------
# Reason intercepts are prevalences on the logit scale (about -1.5 to -4), so they get their own
# prior centred on a rare reason; every other coefficient gets Normal(0, 1.5) as in the RQ2 models.
pri <- c(prior(normal(0, 1.5), class = b), prior(student_t(3, 0, 1), class = sd),
         do.call(c, map(reasons, \(r) set_prior("normal(-2.5, 1.5)", class = "b", coef = paste0("reason", r)))))
specs <- list(
  main  = paste("k | trials(n) ~", fx_main, "+", re_main),
  shift = paste("k | trials(n) ~", fx_main, "+ reason:stance:period +", re_main)
)
fit_one <- function(m, a, iter = 2000, warmup = 1000) {
  brm(bf(as.formula(specs[[m]])), data = a, family = binomial(), prior = pri,
      chains = 4, iter = iter, warmup = warmup, seed = seed,
      control = list(adapt_delta = 0.95, max_treedepth = 12), refresh = 0, silent = 2)
}
todo <- function() expand_grid(labeler = labelers, model = models) |> filter(model %in% all_models)

if (step %in% c("fit", "all")) {
  cat("== fit ==\n")
  for (i in seq_len(nrow(todo()))) {
    l <- todo()$labeler[i]; m <- todo()$model[i]; out <- fit_path(m, l)
    if (file.exists(out) && !refit) { cat(sprintf("  %-6s %-6s cached\n", l, m)); next }
    t0 <- Sys.time(); fit <- fit_one(m, load_cells(l)); secs <- as.numeric(Sys.time() - t0, units = "secs")
    fit$run_secs <- secs; saveRDS(fit, out)
    cat(sprintf("  %-6s %-6s %.0fs\n", l, m, secs))
  }
}

# ---- pool -------------------------------------------------------------------------------------
summ <- function(x) tibble(mean = mean(x), sd = sd(x), q2.5 = quantile(x, .025), q97.5 = quantile(x, .975), p_gt0 = mean(x > 0))
b_name <- function(r, rest = NULL) paste0("b_", paste(c(paste0("reason", r), rest), collapse = ":"))
# derived contrasts: favorable vs unfavorable (log OR of citing r), and, for `shift`, each side's
# 2025-26 change
derived <- function(dr, m) {
  out <- list()
  for (r in reasons) {
    fav <- dr[[b_name(r, "stancefavorable")]]; unf <- dr[[b_name(r, "stanceunfavorable")]]
    out[[paste0("d_", r, ":fav_minus_unf")]] <- fav - unf
    if (m == "shift") {
      p <- dr[[b_name(r, "period2025M26")]]
      out[[paste0("d_", r, ":p2526_in_favorable")]] <- p + dr[[paste0(b_name(r, "stancefavorable"), ":period2025M26")]]
      out[[paste0("d_", r, ":p2526_in_unfavorable")]] <- p + dr[[paste0(b_name(r, "stanceunfavorable"), ":period2025M26")]]
    }
  }
  out
}

# standardized shares: every observed cell set to the given period and/or stance, keeping its own
# thread and subreddit effects; P(cite r) = sum over r's cells of predicted counts / sum of n.
# Returns a draws x reasons matrix per setting.
std_shares <- function(fit, set) {
  d <- fit$data; x <- d
  for (v in names(set)) x[[v]] <- factor(set[[v]], levels = levels(d[[v]]))
  E <- posterior_epred(fit, newdata = x, ndraws = ndraws, seed = seed)
  R <- sapply(reasons, \(r) as.numeric(d$reason == r))
  (E %*% R) / matrix(colSums(R * d$n), nrow(E), length(reasons), byrow = TRUE)
}
share_rows <- function(S, labeler, model, by, level, what) {
  map_dfr(colnames(S), \(r) summ(S[, r]) |> mutate(reason = r, .before = 1)) |>
    mutate(labeler = labeler, model = model, by = by, level = level, what = what, .before = 1)
}
# Levels (a share in [0, 1]) are pooled on the logit scale (delta method: sd / (p (1 - p))) and back-
# transformed, so intervals stay inside [0, 1] even with df near 2; differences are pooled on the
# percentage-point scale, as in 16_mixed_models.R.
rubin_shares <- function(sh, labelers = of_record) {
  M <- length(labelers)
  sh |> filter(labeler %in% labelers) |>
    mutate(is_level = !grepl("minus", level), pc = pmin(pmax(mean, 1e-9), 1 - 1e-9),
           m = if_else(is_level, qlogis(pc), mean), s = if_else(is_level, sd / (pc * (1 - pc)), sd)) |>
    group_by(model, by, level, what, reason, is_level) |> filter(n() == M) |>
    summarise(q = mean(m), W = mean(s^2), B = var(m), .groups = "drop") |>
    mutate(total_sd = sqrt(W + (1 + 1/M) * B), r = (1 + 1/M) * B / W,
           df = pmin((M - 1) * (1 + 1/r)^2, 9999), frac_labeler = (1 + 1/M) * B / total_sd^2,
           lo = q - qt(.975, df) * total_sd, hi = q + qt(.975, df) * total_sd,
           est = if_else(is_level, plogis(q), q), lo95 = if_else(is_level, plogis(lo), lo),
           hi95 = if_else(is_level, plogis(hi), hi), scale = if_else(is_level, "logit", "difference")) |>
    select(model, by, level, what, reason, est, lo95, hi95, scale, total_sd, frac_labeler, df)
}
if (step == "rubin") {                                     # re-pool the shares without recomputing them
  tab(rubin_shares(read_csv(file.path(out_dir, "tables", "shares.csv"), show_col_types = FALSE)), "shares_rubin.csv")
}

if (step %in% c("pool", "all")) {
  cat("== pool ==\n")
  have <- todo() |> filter(file.exists(fit_path(model, labeler)))
  coefs <- list(); diags <- list(); ppc <- list(); shares <- list(); terms_by <- list()
  for (i in seq_len(nrow(have))) {
    l <- have$labeler[i]; m <- have$model[i]; f <- readRDS(fit_path(m, l)); dr <- as_draws_df(f)
    fx <- grep("^b_", names(dr), value = TRUE)
    vals <- c(map(set_names(c(fx, grep("^sd_", names(dr), value = TRUE))), \(t) dr[[t]]), derived(dr, m))
    terms_by[[paste(m, l)]] <- map(vals, \(x) c(mean = mean(x), var = var(x)))
    coefs[[i]] <- imap_dfr(vals, \(x, t) summ(x) |> mutate(term = t, .before = 1)) |> mutate(labeler = l, model = m, .before = 1)
    np <- nuts_params(f)
    sd_ <- summarise_draws(f, "rhat", "ess_bulk", "ess_tail") |> filter(grepl("^(b_|sd_)", variable))
    diags[[i]] <- tibble(labeler = l, model = m, rows = nrow(f$data), comments = sum(f$data$n) / length(reasons),
                         divergences = sum(np$Value[np$Parameter == "divergent__"]),
                         max_treedepth_hits = sum(np$Value[np$Parameter == "treedepth__"] >= 12),
                         max_rhat = max(sd_$rhat, na.rm = TRUE), worst_param = sd_$variable[which.max(sd_$rhat)],
                         min_ess_bulk = min(sd_$ess_bulk, na.rm = TRUE), min_ess_tail = min(sd_$ess_tail, na.rm = TRUE),
                         run_secs = if (is.null(f$run_secs)) NA_real_ else f$run_secs)
    # posterior predictive check: per reason, thread-level share of comments citing it (q50, q90)
    yrep <- posterior_predict(f, ndraws = 500, seed = seed); d <- f$data
    ppc[[i]] <- map_dfr(reasons, function(r) {
      j <- which(d$reason == r); th <- d$thread_id[j]; nn <- tapply(d$n[j], th, sum)
      agg <- \(k) tapply(k, th, sum) / nn
      obs <- quantile(agg(d$k[j]), c(.5, .9)); rep <- t(apply(yrep[, j], 1, \(k) quantile(agg(k), c(.5, .9))))
      tibble(labeler = l, model = m, reason = r, quantile = c("q50", "q90"), observed = obs,
             pred_lo90 = apply(rep, 2, quantile, .05), pred_hi90 = apply(rep, 2, quantile, .95),
             p_rep_below_obs = colMeans(sweep(rep, 2, obs, "<")))
    })
    # shares
    Sp <- map(set_names(periods), \(p) std_shares(f, list(period = p)))
    tot <- map(Sp, rowSums)
    for (p in periods) {
      shares[[length(shares) + 1]] <- share_rows(Sp[[p]], l, m, "period", p, "prevalence")
      shares[[length(shares) + 1]] <- share_rows(Sp[[p]] / tot[[p]], l, m, "period", p, "mix")
      if (p != "2020-23") {
        shares[[length(shares) + 1]] <- share_rows(Sp[[p]] - Sp[["2020-23"]], l, m, "period", paste(p, "minus 2020-23"), "prevalence")
        shares[[length(shares) + 1]] <- share_rows(Sp[[p]] / tot[[p]] - Sp[["2020-23"]] / tot[["2020-23"]], l, m, "period",
                                                   paste(p, "minus 2020-23"), "mix")
      }
    }
    Ss <- map(set_names(stances), \(s) std_shares(f, list(stance = s)))
    for (s in stances) shares[[length(shares) + 1]] <- share_rows(Ss[[s]], l, m, "stance", s, "prevalence")
    shares[[length(shares) + 1]] <- share_rows(Ss$favorable - Ss$unfavorable, l, m, "stance", "favorable minus unfavorable", "prevalence")
    if (m == "shift") {
      for (s in c("favorable", "unfavorable")) {
        Q <- map(set_names(periods), \(p) std_shares(f, list(stance = s, period = p)))
        for (p in periods) {
          shares[[length(shares) + 1]] <- share_rows(Q[[p]], l, m, "stance x period", paste(s, p), "prevalence")
          shares[[length(shares) + 1]] <- share_rows(Q[[p]] / rowSums(Q[[p]]), l, m, "stance x period", paste(s, p), "mix")
        }
        shares[[length(shares) + 1]] <- share_rows(Q[["2025-26"]] / rowSums(Q[["2025-26"]]) - Q[["2020-23"]] / rowSums(Q[["2020-23"]]),
                                                   l, m, "stance x period", paste(s, "2025-26 minus 2020-23"), "mix")
      }
    }
    rm(f, yrep); gc(verbose = FALSE)
    cat(sprintf("  %-6s %-6s tabulated\n", l, m))
  }
  tab(bind_rows(coefs), "brms_coefs.csv"); tab(bind_rows(diags), "brms_diagnostics.csv"); tab(bind_rows(ppc), "brms_ppc.csv")
  sh <- bind_rows(shares); tab(sh, "shares.csv")
  # Rubin's rules on coefficients and derived contrasts
  pooled <- list()
  for (m in unique(have$model)) {
    if (!all(paste(m, of_record) %in% names(terms_by))) next
    tt <- names(terms_by[[paste(m, of_record[1])]])
    est <- sapply(of_record, \(l) sapply(tt, \(t) terms_by[[paste(m, l)]][[t]][["mean"]]))
    var <- sapply(of_record, \(l) sapply(tt, \(t) terms_by[[paste(m, l)]][[t]][["var"]]))
    rownames(est) <- rownames(var) <- tt
    pooled[[m]] <- rubin_vec(est, var) |> mutate(model = m, .before = 1)
  }
  tab(bind_rows(pooled), "pooled_coefs.csv")
  rs <- rubin_shares(sh); tab(rs, "shares_rubin.csv")
  if ("main" %in% names(pooled)) {
    cat("\nmain, pooled: P(cite) by period and stance (standardized, %), Rubin estimate\n")
    rs |> filter(model == "main", what == "prevalence", by %in% c("period", "stance"), !grepl("minus", level)) |>
      transmute(reason, col = level, v = round(100 * est, 1)) |> pivot_wider(names_from = col, values_from = v) |> print(n = Inf)
    cat("\nmain, pooled odds ratios: unfavorable vs neutral, favorable vs neutral, 2025-26 vs 2020-23\n")
    pooled$main |> filter(grepl("stance(un)?favorable$|period2025M26$", term)) |>
      transmute(reason = str_match(term, "reason([a-z_]+):")[, 2], what = sub(".*:", "", term),
                OR = sprintf("%.2f (%.2f-%.2f)", exp(est), exp(lo95), exp(hi95))) |>
      pivot_wider(names_from = what, values_from = OR) |> print(n = Inf)
  }
}
cat("done\n")
