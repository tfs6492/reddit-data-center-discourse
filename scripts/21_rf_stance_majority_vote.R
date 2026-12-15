# 21_rf_stance_majority_vote.R  (formerly rf_stance.R)
# Random forest (ranger) explaining 3-class stance toward data centers.
#
# Labels: per-comment majority vote of Claude Haiku 5.5, MiMo-V2.6-Flash and
#         Muse Ember 1.1 (Bolt excluded). A field needs >= 2 of 3 valid votes;
#         1:1:1 ties are dropped.
# Sample: comments whose majority `relevant` is not off_topic, with a majority
#         stance in favorable / unfavorable / neutral_mixed.
# X:      metadata + other coded fields (time, community, framing, AI mention,
#         13 reason flags, score, depth, length). The model is explanatory:
#         importance shows association with stance, not cause.
#
# Usage:  Rscript scripts/21_rf_stance_majority_vote.R [bundle_dir] [out_dir]   (from the project root)
#   bundle_dir = data/share/api_labels_haiku_mimo_ember_2026-12-11 (default); out_dir default data/models/rf_majority
#   needs packages: data.table, ranger

suppressPackageStartupMessages({
  library(data.table)
  library(ranger)
})

args <- commandArgs(trailingOnly = TRUE)
bundle  <- if (length(args) >= 1) args[1] else "data/share/api_labels_haiku_mimo_ember_2026-12-11"
out_dir <- if (length(args) >= 2) args[2] else "data/models/rf_majority"
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
set.seed(2026)
n_threads <- max(1, parallel::detectCores() - 1)
t0 <- Sys.time()

# ---- 1. Majority-vote labels -------------------------------------------------
models  <- c("haiku", "mimo", "ember")
reasons <- c("reason_energy_prices", "reason_grid_reliability", "reason_water",
             "reason_noise", "reason_land_use", "reason_jobs",
             "reason_taxes_revenue", "reason_tax_incentives", "reason_climate",
             "reason_ai_link", "reason_corporate_power",
             "reason_economic_competitiveness", "reason_other")
cat_fields <- c("relevant", "stance", "framing", "mentions_ai")

lab <- rbindlist(lapply(models, function(m) {
  d <- fread(file.path(bundle, "full_corpus", m, "labels.csv"),
             select = c("doc_id", "valid", cat_fields, reasons),
             colClasses = list(character = "valid"))
  d[toupper(valid) == "TRUE"][, model := m][, valid := NULL]
}))

# majority of a categorical field: value with >= 2 votes, else NA
vote <- function(x) {
  x <- x[!is.na(x) & x != ""]
  if (!length(x)) return(NA_character_)
  tb <- table(x)
  if (max(tb) >= 2) names(tb)[which.max(tb)] else NA_character_
}
mv <- lab[, c(lapply(.SD[, cat_fields, with = FALSE], vote),
              # reason flag = 1 if at least 2 models flagged it
              lapply(.SD[, reasons, with = FALSE], function(v) as.integer(sum(v) >= 2)),
              n_votes = .N),
          by = doc_id]
fwrite(mv, file.path(out_dir, "majority_vote_labels.csv"))

# ---- 2. Join metadata --------------------------------------------------------
meta <- fread(file.path(bundle, "comments", "reddit_comments_clean.csv"),
              select = c("doc_id", "community", "community_type", "community_group",
                         "created_at", "year", "depth", "is_top_level", "score",
                         "n_words", "mentions_dc", "has_url", "is_submitter"))
# fread reads some numeric columns as text in this file; coerce them
for (v in c("year", "depth", "score", "n_words"))
  set(meta, j = v, value = suppressWarnings(as.numeric(meta[[v]])))
gold <- fread(file.path(bundle, "test_set_eval", "gold_final.csv"))

d <- merge(mv, meta, by = "doc_id")
d <- d[!is.na(relevant) & relevant != "off_topic" &
       stance %in% c("favorable", "unfavorable", "neutral_mixed")]
# keep the 400 human-coded comments out of training
d <- d[!doc_id %in% gold$doc_id]

d[, `:=`(
  stance        = factor(stance, levels = c("favorable", "neutral_mixed", "unfavorable")),
  time_q        = as.integer(substr(created_at, 1, 4)) + (as.integer(substr(created_at, 6, 7)) - 1) %/% 3 / 4,  # e.g. 2025.25
  framing       = factor(fifelse(is.na(framing), "no_majority", framing)),
  mentions_ai   = factor(fifelse(is.na(mentions_ai), "no_majority", mentions_ai)),
  relevant      = factor(relevant),
  community     = factor(community),
  community_type  = factor(community_type),
  community_group = factor(community_group),
  log_words     = log1p(n_words),
  is_top_level  = as.integer(as.logical(is_top_level)),
  mentions_dc   = as.integer(as.logical(mentions_dc)),
  has_url       = as.integer(as.logical(has_url)),
  is_submitter  = as.integer(as.logical(is_submitter))
)]

features <- c("time_q", "community", "community_type", "community_group",
              "relevant", "framing", "mentions_ai", reasons,
              "score", "depth", "is_top_level", "log_words",
              "mentions_dc", "has_url", "is_submitter")
d <- d[complete.cases(d[, c("stance", features), with = FALSE])]
cat(sprintf("Modelling sample: %d comments\n", nrow(d)))
print(d[, .N, by = stance][order(stance)])

# ---- 3. Train / test split (stratified 80/20) ---------------------------------
d[, fold := fifelse(runif(.N) < 0.8, "train", "test"), by = stance]
tr <- d[fold == "train"]; te <- d[fold == "test"]

# class weights: inverse frequency, so favorable (~14%) is not ignored
w_tab <- tr[, .N, by = stance][, w := sum(N) / (3 * N)]
tr[w_tab, case_w := i.w, on = "stance"]

fml <- as.formula(paste("stance ~", paste(features, collapse = " + ")))

# ---- 4. Tune mtry on OOB error (no extra CV needed) --------------------------
grid <- c(3, 5, 8, 12)
oob <- sapply(grid, function(m) {
  f <- ranger(fml, data = tr, num.trees = 500, mtry = m, min.node.size = 5,
              case.weights = tr$case_w, respect.unordered.factors = "order",
              num.threads = n_threads, seed = 2026)
  cat(sprintf("mtry=%2d  OOB error=%.4f\n", m, f$prediction.error))
  f$prediction.error
})
best_mtry <- grid[which.min(oob)]
fwrite(data.table(mtry = grid, oob_error = oob), file.path(out_dir, "tuning_oob.csv"))

# ---- 5. Final model with permutation importance -----------------------------
rf <- ranger(fml, data = tr, num.trees = 1000, mtry = best_mtry, min.node.size = 5,
             case.weights = tr$case_w, respect.unordered.factors = "order",
             importance = "permutation", num.threads = n_threads, seed = 2026)
saveRDS(rf, file.path(out_dir, "rf_stance.rds"))

imp <- data.table(feature = names(rf$variable.importance),
                  importance = rf$variable.importance)[order(-importance)]
fwrite(imp, file.path(out_dir, "importance.csv"))

# ---- 6. Evaluate --------------------------------------------------------------
score <- function(truth, pred, name) {
  cm <- table(truth = truth, pred = pred)
  per <- rbindlist(lapply(levels(truth), function(k) {
    tp <- cm[k, k]; p <- tp / sum(cm[, k]); r <- tp / sum(cm[k, ])
    data.table(set = name, class = k, precision = p, recall = r,
               f1 = 2 * p * r / (p + r), n = sum(cm[k, ]))
  }))
  cat(sprintf("\n[%s] accuracy=%.3f  macro-F1=%.3f\n", name,
              sum(diag(cm)) / sum(cm), mean(per$f1, na.rm = TRUE)))
  print(cm)
  list(cm = cm, per = per, acc = sum(diag(cm)) / sum(cm))
}

res_te <- score(te$stance, predict(rf, te, num.threads = n_threads)$predictions,
                "held-out majority vote")

# Human gold test: on-topic gold comments with a 3-class stance
gd <- merge(gold[split == "test" & relevant != "off_topic" &
                 stance %in% levels(d$stance), .(doc_id, gold_stance = stance)],
            mv[, !c("stance"), with = FALSE], by = "doc_id")
gd <- merge(gd, meta, by = "doc_id")
gd[, `:=`(
  time_q = as.integer(substr(created_at, 1, 4)) + (as.integer(substr(created_at, 6, 7)) - 1) %/% 3 / 4,
  framing = factor(fifelse(is.na(framing), "no_majority", framing), levels = levels(d$framing)),
  mentions_ai = factor(fifelse(is.na(mentions_ai), "no_majority", mentions_ai), levels = levels(d$mentions_ai)),
  relevant = factor(fifelse(is.na(relevant) | relevant == "off_topic", "related_context", relevant),
                    levels = levels(d$relevant)),
  community = factor(community, levels = levels(d$community)),
  community_type = factor(community_type, levels = levels(d$community_type)),
  community_group = factor(community_group, levels = levels(d$community_group)),
  log_words = log1p(n_words),
  is_top_level = as.integer(as.logical(is_top_level)),
  mentions_dc = as.integer(as.logical(mentions_dc)),
  has_url = as.integer(as.logical(has_url)),
  is_submitter = as.integer(as.logical(is_submitter)),
  gold_stance = factor(gold_stance, levels = levels(d$stance))
)]
gd <- gd[complete.cases(gd[, features, with = FALSE])]
res_gold <- score(gd$gold_stance, predict(rf, gd, num.threads = n_threads)$predictions,
                  "human gold test")

fwrite(rbind(res_te$per, res_gold$per), file.path(out_dir, "per_class_metrics.csv"))
fwrite(as.data.table(res_te$cm), file.path(out_dir, "confusion_heldout.csv"))
fwrite(as.data.table(res_gold$cm), file.path(out_dir, "confusion_gold.csv"))

cat("\nTop 15 features (permutation importance):\n")
print(head(imp, 15))
cat(sprintf("\nbest mtry=%d, OOB error=%.4f, total time %.1f min\n",
            best_mtry, rf$prediction.error,
            as.numeric(difftime(Sys.time(), t0, units = "mins"))))
