# =============================================================================
# 19_random_forest.R
# Random-forest comparison for RQ2-RQ4: predict a comment's stance (favorable / neutral_mixed /
# unfavorable) from the same coded variables the descriptive charts and the mixed models use, then
# read off which variables matter (permutation importance) and how (partial dependence), and set
# these against scripts/16_mixed_models.R (stance) and scripts/17_reasons_models.R (reasons).
# Findings: planning-docs/random_forest_comparison.md
#
# Features: time (year + month / 12, continuous), community_type (8 types), framing, mentions_ai,
#   and the 13 reason flags, all as coded by the same labeler as the stance. No text and no thread
#   id: the forest sees only the coded variables, as the charts and the regression models do.
# Sample: stance-bearing comments with a framing (the RQ2 sample), per labeler of record.
#
# Why thread-grouped cross-validation: comments in a thread share topic and tone. A random split
# would put comments from the same thread in training and test, and the forest would learn the
# thread (through time x community) rather than the variables. Every metric, importance and partial
# dependence below is computed on held-out threads (5 folds by thread).
#
# Outputs (git-ignored, data/models/rf/):
#   metrics.csv       per labeler x fold: accuracy, macro-F1, log loss, Brier, one-vs-rest AUC for the
#                     forest, a multinomial logit on the same features, and the majority class
#   importance.csv    grouped permutation importance on held-out threads (increase in log loss)
#   pd.csv            partial dependence on held-out threads: P(favorable), P(unfavorable) at each
#                     value of each feature, per labeler x fold; for 0/1 features also the
#                     conditional odds ratio favorable vs unfavorable
#   pd_year_group.csv partial dependence of time within each community group
#
# Usage (from the project root): Rscript scripts/19_random_forest.R   (about 10-20 min on 8 threads)
# Needs: tidyverse, ranger, nnet.
# =============================================================================
suppressPackageStartupMessages({ library(tidyverse); library(ranger); library(nnet) })

args <- commandArgs(trailingOnly = TRUE)
opt <- function(name, default = NULL) { i <- match(paste0("--", name), args); if (is.na(i) || i == length(args)) default else args[i + 1] }
out_dir  <- opt("out-dir", "data/models/rf")
corpus   <- opt("corpus", "data/clean/reddit_comments_clean.csv")
threads  <- as.integer(opt("threads", "8"))
seed     <- as.integer(opt("seed", "2026"))
k_folds  <- as.integer(opt("folds", "5"))
n_trees  <- as.integer(opt("trees", "500"))
runs <- c(haiku = "data/runs/full_r1", mimo = "data/runs/mimo_full_r1", ember = "data/runs/ember_full_r1")
labelers <- strsplit(opt("labelers", paste(names(runs), collapse = ",")), ",")[[1]]
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
tab <- function(x, f) { write_csv(x, file.path(out_dir, f)); cat("  wrote", file.path(out_dir, f), "\n") }
rd <- \(f) read_csv(f, col_types = cols(.default = col_character()), show_col_types = FALSE, progress = FALSE)

reasons  <- c("energy_prices", "grid_reliability", "water", "noise", "land_use", "jobs", "taxes_revenue",
              "tax_incentives", "climate", "ai_link", "corporate_power", "economic_competitiveness", "other")
rcols    <- paste0("reason_", reasons)
stances  <- c("neutral_mixed", "favorable", "unfavorable")
features <- c("time", "community_type", "framing", "mentions_ai", rcols)
# features permuted together: community_type alone; each other feature on its own
perm_groups <- c(list(time = "time", community = "community_type", framing = "framing", mentions_ai = "mentions_ai"),
                 set_names(as.list(rcols), reasons))

meta <- rd(corpus) |> select(doc_id, thread_id, community_type, community_group, month)
comment_data <- function(l) {
  lab <- rd(file.path(runs[[l]], "labels.csv")) |> filter(valid == "TRUE") |>
    select(doc_id, stance, framing, mentions_ai, all_of(rcols))
  meta |> inner_join(lab, by = "doc_id") |>
    filter(stance %in% stances, framing %in% c("local_specific_facility", "regional_state", "national_abstract")) |>
    mutate(stance = factor(stance, levels = stances),
           time = as.integer(substr(month, 1, 4)) + (as.integer(substr(month, 6, 7)) - 1) / 12,
           community_type = factor(community_type), community_group = factor(community_group),
           framing = factor(framing, levels = c("national_abstract", "regional_state", "local_specific_facility")),
           mentions_ai = factor(mentions_ai, levels = c("no", "yes")),
           across(all_of(rcols), as.integer))
}

# ---- metrics --------------------------------------------------------------------------------------
clip <- \(p) pmin(pmax(p, 1e-6), 1 - 1e-6)
logloss <- \(P, y) -mean(log(clip(P[cbind(seq_along(y), as.integer(y))])))
brier <- \(P, y) mean(rowSums((P - outer(as.integer(y), seq_len(ncol(P)), `==`))^2))
auc <- function(score, pos) { r <- rank(score); n1 <- sum(pos); n0 <- sum(!pos); (sum(r[pos]) - n1 * (n1 + 1) / 2) / (n1 * n0) }
macro_f1 <- function(pred, y) mean(map_dbl(levels(y), \(k) { tp <- sum(pred == k & y == k); p <- sum(pred == k); a <- sum(y == k)
  if (tp == 0) 0 else 2 * tp / (p + a) }))
metrics <- function(P, y, method) {
  pred <- factor(levels(y)[max.col(P, ties.method = "first")], levels = levels(y))
  tibble(method = method, accuracy = mean(pred == y), macro_f1 = macro_f1(pred, y), logloss = logloss(P, y), brier = brier(P, y),
         auc_favorable = auc(P[, "favorable"], y == "favorable"), auc_unfavorable = auc(P[, "unfavorable"], y == "unfavorable"))
}
rf_prob <- function(fit, x) { P <- predict(fit, data = x, num.threads = threads)$predictions; P[, stances, drop = FALSE] }

# partial dependence on rows x: set feature to each value, average predicted probabilities
pd_one <- function(fit, x, feat, values) {
  map_dfr(values, function(v) {
    z <- x; z[[feat]] <- if (is.factor(x[[feat]])) factor(v, levels = levels(x[[feat]])) else v
    P <- rf_prob(fit, z); tibble(feature = feat, value = as.character(v), p_fav = mean(P[, "favorable"]),
                                 p_unf = mean(P[, "unfavorable"]), p_neu = mean(P[, "neutral_mixed"]))
  })
}

res_m <- list(); res_imp <- list(); res_pd <- list(); res_yg <- list()
for (l in labelers) {
  d <- comment_data(l); set.seed(seed)
  th <- unique(d$thread_id); fold_of <- setNames(sample(rep(seq_len(k_folds), length.out = length(th))), th)
  d$fold <- fold_of[d$thread_id]
  cat(sprintf("== %s: %d comments, %d threads ==\n", l, nrow(d), length(th)))
  for (k in seq_len(k_folds)) {
    tr <- d[d$fold != k, ]; te <- d[d$fold == k, ]
    fit <- ranger(x = tr[, features], y = tr$stance, num.trees = n_trees, probability = TRUE,
                  respect.unordered.factors = "order", num.threads = threads, seed = seed + k)
    P <- rf_prob(fit, te[, features])
    mn <- multinom(as.formula(paste("stance ~", paste(features, collapse = " + "))), data = tr, trace = FALSE, maxit = 500)
    Pm <- predict(mn, newdata = te, type = "probs")[, stances]
    Pb <- matrix(as.numeric(prop.table(table(tr$stance))[stances]), nrow(te), 3, byrow = TRUE, dimnames = list(NULL, stances))
    res_m[[length(res_m) + 1]] <- bind_rows(metrics(P, te$stance, "random_forest"), metrics(Pm, te$stance, "multinomial_logit"),
                                            metrics(Pb, te$stance, "base_rate")) |> mutate(labeler = l, fold = k, n_test = nrow(te), .before = 1)
    # grouped permutation importance on the held-out threads
    base_ll <- logloss(P, te$stance); set.seed(seed + 100 * k)
    res_imp[[length(res_imp) + 1]] <- imap_dfr(perm_groups, function(cols, g) {
      z <- te[, features]; idx <- sample(nrow(z)); for (cc in cols) z[[cc]] <- z[[cc]][idx]
      tibble(labeler = l, fold = k, feature = g, d_logloss = logloss(rf_prob(fit, z), te$stance) - base_ll)
    })
    # partial dependence on the held-out threads
    x <- te[, features]
    pd <- bind_rows(
      pd_one(fit, x, "time", seq(2020.5, 2026.5, by = 0.5)),
      pd_one(fit, x, "community_type", levels(d$community_type)),
      pd_one(fit, x, "framing", levels(d$framing)),
      pd_one(fit, x, "mentions_ai", c("no", "yes")),
      map_dfr(rcols, \(r) pd_one(fit, x, r, c(0L, 1L))))
    res_pd[[length(res_pd) + 1]] <- pd |> mutate(labeler = l, fold = k, .before = 1)
    for (g in levels(d$community_group)) {
      xg <- te[te$community_group == g, features]; if (nrow(xg) < 30) next
      res_yg[[length(res_yg) + 1]] <- pd_one(fit, xg, "time", c(2021.5, 2024.5, 2025.5, 2026.5)) |>
        mutate(labeler = l, fold = k, group = g, n = nrow(xg), .before = 1)
    }
    cat(sprintf("  fold %d: n_test %5d, RF acc %.3f, logit acc %.3f, base %.3f\n", k, nrow(te),
                mean(stances[max.col(P)] == te$stance), mean(stances[max.col(Pm)] == te$stance), mean(te$stance == "neutral_mixed")))
  }
}
m <- bind_rows(res_m); tab(m, "metrics.csv")
tab(bind_rows(res_imp), "importance.csv")
pd <- bind_rows(res_pd) |> group_by(labeler, fold, feature) |>
  mutate(or_fav_vs_unf = if (all(value %in% c("0", "1", "no", "yes"))) {
    o <- p_fav / p_unf; o / o[value %in% c("0", "no")] } else NA_real_) |> ungroup()
tab(pd, "pd.csv"); tab(bind_rows(res_yg), "pd_year_group.csv")

cat("\nHeld-out threads, mean over folds and labelers:\n")
print(m |> group_by(method) |> summarise(across(accuracy:auc_unfavorable, mean)) |> mutate(across(where(is.numeric), \(x) round(x, 3))))
cat("\nPermutation importance (increase in held-out log loss), mean over folds:\n")
print(bind_rows(res_imp) |> group_by(feature, labeler) |> summarise(v = mean(d_logloss), .groups = "drop") |>
        pivot_wider(names_from = labeler, values_from = v) |> arrange(desc(.data[[labelers[1]]])) |>
        mutate(across(where(is.numeric), \(x) round(x, 4))), n = Inf)
cat("done\n")
