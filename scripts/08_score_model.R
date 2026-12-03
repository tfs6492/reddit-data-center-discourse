# =============================================================================
# 08_score_model.R
# Score model labels against the human gold labels, per field.
#
# Inputs:
#   --labels  <run_dir>/labels.csv   model labels, written by `09_run_batches.py export`
#   --gold    data/gold/gold_final.csv   from 07_merge_gold.R
#   --split   dev | test | all       which gold items to score (default dev)
#   --tag     a name for this run, e.g. "haiku_low_v2"   (default: the run dir name)
# Outputs (in data/gold/scores/):
#   scores_<split>_<tag>.csv          per field: n, accuracy, weighted accuracy, macro-F1, Cohen's kappa
#   classes_<split>_<tag>.csv         per field x class: precision, recall, F1, support
#   confusion_<split>_<tag>.csv       long-format confusion matrices
#   scores_log.csv                    appended: when each split was scored (makes re-use of 'test' visible)
#
# Usage (from the project root):
#   Rscript scripts/08_score_model.R --labels data/runs/gold_dev_v1/labels.csv --split dev
#   Rscript scripts/08_score_model.R --labels data/runs/gold_test_final/labels.csv --split test --tag final
#
# The 250 'test' items are for the FINAL evaluation only: tune on 'dev', score 'test' once.
# =============================================================================
suppressPackageStartupMessages(library(tidyverse))

args <- commandArgs(trailingOnly = TRUE)
opt <- function(name, default = NULL) {
  i <- match(paste0("--", name), args)
  if (is.na(i) || i == length(args)) default else args[i + 1]
}
labels_file <- opt("labels"); if (is.null(labels_file)) stop("--labels <run_dir>/labels.csv is required")
gold_file   <- opt("gold", "data/gold/gold_final.csv")
split_sel   <- opt("split", "dev")
tag         <- opt("tag", basename(dirname(labels_file)))
out_dir     <- opt("out-dir", file.path(dirname(gold_file), "scores"))
stopifnot(split_sel %in% c("dev", "test", "all"))

cat_fields  <- c("relevant", "stance", "framing", "awareness", "mentions_ai", "confidence")
reason_cols <- str_c("reason_", c("energy_prices", "grid_reliability", "water", "noise", "land_use", "jobs",
                                  "taxes_revenue", "tax_incentives", "climate", "ai_link", "corporate_power", "economic_competitiveness", "other"))

rd <- \(f) read_csv(f, col_types = cols(.default = col_character()), show_col_types = FALSE, progress = FALSE)
gold  <- rd(gold_file)
model <- rd(labels_file)
if (split_sel != "all") gold <- gold |> filter(split == split_sel)
if (split_sel == "test") message("NOTE: scoring the held-out TEST split. Do this once, for the final number.")

gold <- gold |> filter(!unresolved %in% "TRUE")
joined <- gold |> select(doc_id, split, weight, all_of(c(cat_fields, reason_cols))) |>
  inner_join(model |> filter(valid %in% "TRUE") |> select(doc_id, all_of(c(cat_fields, reason_cols))),
             by = "doc_id", suffix = c("_gold", "_model"))
n_missing <- nrow(gold) - nrow(joined)
cat(sprintf("Scoring %s split: %d gold items, %d with a valid model label (%d missing or invalid)\n\n",
            split_sel, nrow(gold), nrow(joined), n_missing))
if (!nrow(joined)) stop("Nothing to score: check that the labels file covers the chosen split.")

score_field <- function(fld) {
  g <- joined[[paste0(fld, "_gold")]]; m <- joined[[paste0(fld, "_model")]]; w <- as.numeric(joined$weight)
  keep <- !is.na(g) & !is.na(m) & g != "" & m != ""
  g <- g[keep]; m <- m[keep]; w <- w[keep]
  classes <- sort(union(g, m))
  per <- map_dfr(classes, \(k) {
    tp <- sum(g == k & m == k); fp <- sum(g != k & m == k); fn <- sum(g == k & m != k)
    p <- if (tp + fp) tp / (tp + fp) else NA_real_; r <- if (tp + fn) tp / (tp + fn) else NA_real_
    tibble(field = fld, class = k, support = sum(g == k), precision = p, recall = r,
           f1 = if (!is.na(p) && !is.na(r) && p + r > 0) 2 * p * r / (p + r) else 0)
  })
  po <- mean(g == m)
  pe <- sum(map_dbl(classes, \(k) mean(g == k) * mean(m == k)))
  list(summary = tibble(field = fld, n = length(g), accuracy = po, weighted_accuracy = sum(w * (g == m)) / sum(w),
                        macro_f1 = mean(per$f1[per$support > 0]), cohen_kappa = if (pe < 1) (po - pe) / (1 - pe) else NA_real_),
       classes = per,
       confusion = as_tibble(table(gold = factor(g, classes), model = factor(m, classes))) |> mutate(field = fld, .before = 1))
}
res <- map(c(cat_fields, reason_cols), score_field)
summ <- map_dfr(res, "summary"); classes <- map_dfr(res, "classes"); conf <- map_dfr(res, "confusion")

# reasons: positive-class metrics are what matter (most flags are 0)
reason_pos <- classes |> filter(field %in% reason_cols, class == "1")
cnt <- function(gv, mv) sum(map_int(reason_cols, \(r)
  sum(joined[[paste0(r, "_gold")]] == gv & joined[[paste0(r, "_model")]] == mv, na.rm = TRUE)))
tp <- cnt("1", "1"); fp <- cnt("0", "1"); fn <- cnt("1", "0")
micro_f1 <- if (tp == 0) 0 else 2 * tp / (2 * tp + fp + fn)
summ <- bind_rows(summ, tibble(field = "reasons (micro-F1, positive class)", n = nrow(joined),
                               macro_f1 = mean(reason_pos$f1, na.rm = TRUE), accuracy = NA, weighted_accuracy = NA,
                               cohen_kappa = NA) |> mutate(micro_f1 = micro_f1))

# human agreement for comparison, if 07 has been run
agr_file <- file.path(dirname(gold_file), "agreement_by_field.csv")
if (file.exists(agr_file)) {
  agr <- rd(agr_file) |> transmute(field, human_alpha = as.numeric(alpha), human_pairwise_agree = as.numeric(mean_pairwise_agree))
  summ <- summ |> left_join(agr, by = "field")
}

dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)
write_csv(summ, file.path(out_dir, sprintf("scores_%s_%s.csv", split_sel, tag)))
write_csv(classes, file.path(out_dir, sprintf("classes_%s_%s.csv", split_sel, tag)))
write_csv(conf, file.path(out_dir, sprintf("confusion_%s_%s.csv", split_sel, tag)))
log_row <- tibble(scored_at = format(Sys.time(), tz = "UTC", usetz = TRUE), split = split_sel, tag = tag,
                  labels_file = labels_file, n_scored = nrow(joined))
log_file <- file.path(out_dir, "scores_log.csv")
write_csv(log_row, log_file, append = file.exists(log_file))
prior_test <- if (file.exists(log_file)) sum(rd(log_file)$split == "test") else 0
if (split_sel == "test" && prior_test > 1) warning("The test split has now been scored ", prior_test, " times. Report the first, or say how many times it was used.")

cat("Per field (accuracy and macro-F1 on unweighted items; weighted accuracy re-weights to the corpus):\n")
print(summ |> mutate(across(where(is.numeric), \(x) round(x, 3))), n = Inf, width = 200)
cat("\nReason flags, positive class:\n")
print(reason_pos |> select(field, support, precision, recall, f1) |> mutate(across(where(is.numeric), \(x) round(x, 3))), n = Inf)
cat(sprintf("\nWrote scores, per-class metrics and confusion matrices to %s/ (tag: %s)\n", out_dir, tag))
