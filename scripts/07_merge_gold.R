# =============================================================================
# 07_merge_gold.R
# Merge the coders' finished gold-set sheets, validate them, compute inter-annotator
# agreement, apply the majority rule, and produce the adjudication sheet and the final
# gold labels.
#
# Inputs (in --dir, default data/gold/):
#   gold_master.csv                     from 06_build_gold_set.R
#   coding_sheet_<coder>_done.csv       one per coder (see annotation/gold_coding_instructions.md)
#   adjudication_done.csv               OPTIONAL: the adjudication sheet with final_* filled in
# Outputs (in --dir):
#   validation_issues.csv               every missing / misspelled / inconsistent value
#   agreement_by_field.csv              Krippendorff's alpha (nominal) + % agreement per field
#   adjudication_sheet.csv              items with no majority on a core field (to discuss)
#   gold_final.csv                      one row per item: final labels + split + weight
#
# Usage (from the project root):
#   Rscript scripts/07_merge_gold.R
#   Rscript scripts/07_merge_gold.R --dir data/gold --coders ts,cm,gk
#   Rscript scripts/07_merge_gold.R --suffix ""        # read coding_sheet_<coder>.csv instead
#
# Re-run it after filling in adjudication_done.csv: overrides are applied automatically.
# =============================================================================
suppressPackageStartupMessages(library(tidyverse))

# ---- arguments ---------------------------------------------------------------
args <- commandArgs(trailingOnly = TRUE)
opt <- function(name, default) {
  i <- match(paste0("--", name), args)
  if (is.na(i) || i == length(args)) default else args[i + 1]
}
gold_dir <- opt("dir", "data/gold")
coders   <- str_split(opt("coders", "ts,cm,gk"), ",")[[1]]
suffix   <- opt("suffix", "_done")

core_fields <- c("relevant", "stance", "framing", "awareness")
allowed <- list(
  relevant   = c("about_data_centers", "related_context", "off_topic"),
  stance     = c("favorable", "unfavorable", "neutral_mixed", "none"),
  framing    = c("local_specific_facility", "regional_state", "national_abstract", "unclear"),
  awareness  = c("asks_what_dc_is", "explains_concept", "assumes_familiarity", "none_apparent"),
  mentions_ai = c("yes", "no"),
  confidence = c("low", "medium", "high"))
reason_cols <- str_c("reason_", c("energy_prices", "grid_reliability", "water", "noise", "land_use", "jobs",
                                  "taxes_revenue", "tax_incentives", "climate", "ai_link", "corporate_power", "economic_competitiveness", "other"))
label_fields <- c(names(allowed), reason_cols)

# ---- Krippendorff's alpha, nominal, any number of coders, missing allowed -----
# values: matrix units x coders (character, NA = missing). Units with < 2 values are skipped.
kripp_alpha_nominal <- function(values) {
  cats <- sort(unique(na.omit(as.vector(values))))
  if (length(cats) < 2) return(if (length(cats) == 1) 1 else NA_real_)   # no variation: perfect (or nothing)
  o <- matrix(0, length(cats), length(cats), dimnames = list(cats, cats))
  for (u in seq_len(nrow(values))) {
    v <- na.omit(values[u, ]); m <- length(v)
    if (m < 2) next
    tab <- table(factor(v, levels = cats))
    # coincidences within unit: n_c*n_k / (m-1) for c != k, n_c*(n_c-1)/(m-1) on the diagonal
    o <- o + (outer(tab, tab) - diag(as.numeric(tab))) / (m - 1)
  }
  n_c <- rowSums(o); n <- sum(n_c)
  if (n <= 1) return(NA_real_)
  d_o <- (n - sum(diag(o))) / n
  d_e <- (n^2 - sum(n_c^2)) / (n * (n - 1))
  if (d_e == 0) return(NA_real_)
  1 - d_o / d_e
}

# ---- read and normalise --------------------------------------------------------
master <- read_csv(file.path(gold_dir, "gold_master.csv"), col_types = cols(.default = col_character()),
                   show_col_types = FALSE, progress = FALSE)
norm_text <- \(x) x |> replace_na("") |> str_trim() |> str_to_lower() |> str_replace_all("[\\s-]+", "_")
norm_flag <- \(x) { y <- norm_text(x); case_when(y %in% c("", "0", "no", "n", "false") ~ "0",
                                                y %in% c("1", "yes", "y", "x", "true") ~ "1", .default = paste0("INVALID:", y)) }
norm_yesno <- \(x) { y <- norm_text(x); case_when(y %in% c("yes", "y", "true", "1") ~ "yes",
                                                 y %in% c("no", "n", "false", "0") ~ "no", y == "" ~ "", .default = paste0("INVALID:", y)) }

issues <- list()
add_issue <- function(coder, item, field, value, problem)
  issues[[length(issues) + 1]] <<- tibble(coder, item_id = item, field, value = as.character(value), problem)

long <- map_dfr(coders, function(cdr) {
  f <- file.path(gold_dir, sprintf("coding_sheet_%s%s.csv", cdr, suffix))
  if (!file.exists(f)) stop("Missing coder sheet: ", f)
  sh <- read_csv(f, col_types = cols(.default = col_character()), show_col_types = FALSE, progress = FALSE)
  miss_cols <- setdiff(c("item_id", label_fields), names(sh))
  if (length(miss_cols)) stop(f, " is missing columns: ", str_c(miss_cols, collapse = ", "))
  dups <- sh$item_id[duplicated(sh$item_id)]
  walk(dups, \(i) add_issue(cdr, i, "item_id", i, "duplicate item"))
  walk(setdiff(sh$item_id, master$doc_id), \(i) add_issue(cdr, i, "item_id", i, "not in gold_master"))
  walk(setdiff(master$doc_id, sh$item_id), \(i) add_issue(cdr, i, "item_id", i, "item missing from sheet"))
  sh <- sh |> filter(item_id %in% master$doc_id, !duplicated(item_id))
  out <- sh |> select(item_id, all_of(label_fields)) |>
    mutate(across(all_of(setdiff(names(allowed), "mentions_ai")), norm_text),
           mentions_ai = norm_yesno(mentions_ai),
           across(all_of(reason_cols), norm_flag)) |>
    pivot_longer(-item_id, names_to = "field", values_to = "value") |>
    mutate(coder = cdr)
  # validate
  for (r in seq_len(nrow(out))) {
    fld <- out$field[r]; val <- out$value[r]
    if (str_starts(val, "INVALID:")) { add_issue(cdr, out$item_id[r], fld, str_remove(val, "INVALID:"), "invalid value"); out$value[r] <- NA }
    else if (fld %in% names(allowed)) {
      if (val == "") { add_issue(cdr, out$item_id[r], fld, "", "missing"); out$value[r] <- NA }
      else if (!val %in% allowed[[fld]]) { add_issue(cdr, out$item_id[r], fld, val, "invalid value"); out$value[r] <- NA }
    }
  }
  # consistency rule: off_topic -> stance none, framing unclear, awareness none_apparent, no reasons
  w <- out |> pivot_wider(names_from = field, values_from = value)
  bad <- w |> filter(relevant %in% "off_topic",
                     !(stance %in% c("none", NA)) | !(framing %in% c("unclear", NA)) | !(awareness %in% c("none_apparent", NA)) |
                       if_any(all_of(reason_cols), \(x) x %in% "1"))
  walk(bad$item_id, \(i) add_issue(cdr, i, "relevant", "off_topic", "off_topic but other fields not set to none/unclear/blank"))
  # codebook 2.0: stance `none` and framing `unclear` are for off-topic comments only
  # (the one exception is a bare link with a data-center title, which should be rare)
  bad_on <- w |> filter(relevant %in% c("about_data_centers", "related_context"),
                        stance %in% "none" | framing %in% "unclear")
  walk(bad_on$item_id, \(i) add_issue(cdr, i, "stance/framing", "none/unclear",
                                      "on-topic comment with stance none or framing unclear (codebook 2.0: only for off_topic, or a bare link with a data-center title)"))
  out
})

issues_df <- bind_rows(issues)
if (!nrow(issues_df)) issues_df <- tibble(coder = character(), item_id = character(), field = character(), value = character(), problem = character())
write_csv(issues_df, file.path(gold_dir, "validation_issues.csv"), na = "")

# ---- agreement -----------------------------------------------------------------
agree_field <- function(fld) {
  m <- long |> filter(field == fld) |> select(item_id, coder, value) |>
    pivot_wider(names_from = coder, values_from = value) |> select(all_of(coders)) |> as.matrix()
  complete <- m[rowSums(!is.na(m)) == length(coders), , drop = FALSE]
  pair_agree <- combn(length(coders), 2, \(ij) mean(complete[, ij[1]] == complete[, ij[2]]))
  tibble(field = fld, n_items_all_coded = nrow(complete),
         alpha = kripp_alpha_nominal(m),
         pct_all_agree = mean(apply(complete, 1, \(r) length(unique(r)) == 1)),
         mean_pairwise_agree = mean(pair_agree))
}
agreement <- map_dfr(label_fields, agree_field)
agreement <- bind_rows(agreement,
  agreement |> filter(field %in% reason_cols) |>
    summarise(field = "reasons (mean of 13 flags)", n_items_all_coded = min(n_items_all_coded),
              alpha = mean(alpha, na.rm = TRUE), pct_all_agree = mean(pct_all_agree), mean_pairwise_agree = mean(mean_pairwise_agree)))
write_csv(agreement, file.path(gold_dir, "agreement_by_field.csv"))

# ---- majority rule -------------------------------------------------------------
majority <- function(v) {
  v <- na.omit(v); if (!length(v)) return(NA_character_)
  t <- sort(table(v), decreasing = TRUE)
  if (length(t) > 1 && t[1] == t[2]) return(NA_character_)        # tie
  if (t[1] < 2 && length(coders) > 2) return(NA_character_)       # no 2-of-3 majority
  if (length(coders) == 2 && t[1] < 2) return(NA_character_)      # 2 coders must agree
  names(t)[1]
}
maj <- long |> group_by(item_id, field) |> summarise(value = majority(value), .groups = "drop") |>
  pivot_wider(names_from = field, values_from = value)
maj$needs_discussion <- apply(is.na(maj[, core_fields]), 1, any)

# adjudication sheet: each coder's value + majority + empty final_* for core fields
by_coder <- long |> filter(field %in% core_fields) |>
  pivot_wider(names_from = c(field, coder), values_from = value, names_glue = "{field}_{coder}")
adj <- maj |> filter(needs_discussion) |> select(item_id) |>
  left_join(master |> transmute(item_id = doc_id, subreddit = community, thread_title = post_title,
                                replying_to = str_sub(context_parent, 1, 800), quoted_text, comment = own_text), by = "item_id") |>
  left_join(by_coder, by = "item_id") |>
  left_join(maj |> select(item_id, all_of(core_fields)) |> rename_with(\(x) paste0("majority_", x), -item_id), by = "item_id")
for (fld in core_fields) adj[[paste0("final_", fld)]] <- ""
adj$adjudication_note <- ""
write_excel_csv(adj, file.path(gold_dir, "adjudication_sheet.csv"), na = "")

# apply adjudication if it exists
adj_file <- file.path(gold_dir, "adjudication_done.csv")
n_override <- 0
if (file.exists(adj_file)) {
  done <- read_csv(adj_file, col_types = cols(.default = col_character()), show_col_types = FALSE, progress = FALSE)
  for (fld in core_fields) {
    col <- paste0("final_", fld)
    if (!col %in% names(done)) next
    d <- done |> transmute(item_id, v = norm_text(.data[[col]])) |> filter(v != "")
    bad <- d |> filter(!v %in% allowed[[fld]])
    if (nrow(bad)) warning("adjudication_done.csv: invalid ", col, " for ", str_c(bad$item_id, collapse = ", "))
    d <- d |> filter(v %in% allowed[[fld]])
    idx <- match(d$item_id, maj$item_id)
    maj[[fld]][idx[!is.na(idx)]] <- d$v[!is.na(idx)]
    n_override <- n_override + nrow(d)
  }
}

# enforce the off_topic rule on final labels
off <- maj$relevant %in% "off_topic"
n_fixed <- sum(off & (!maj$stance %in% "none" | !maj$framing %in% "unclear" | !maj$awareness %in% "none_apparent"))
maj$stance[off] <- "none"; maj$framing[off] <- "unclear"; maj$awareness[off] <- "none_apparent"
for (rc in reason_cols) maj[[rc]][off] <- "0"

final <- master |> select(doc_id, split, stratum, weight) |>
  left_join(maj |> rename(doc_id = item_id), by = "doc_id") |>
  mutate(unresolved = if_any(all_of(core_fields), is.na))
write_csv(final, file.path(gold_dir, "gold_final.csv"), na = "")

# ---- report ----------------------------------------------------------------------
cat(sprintf("Coders: %s | items: %d\n", str_c(coders, collapse = ", "), nrow(master)))
cat(sprintf("Validation issues: %d (see validation_issues.csv)\n", nrow(issues_df)))
if (nrow(issues_df)) print(count(issues_df, coder, problem), n = Inf)
cat("\nAgreement (Krippendorff's alpha, nominal; >= 0.80 good, 0.67-0.80 tentative, < 0.67 weak):\n")
print(agreement |> mutate(across(where(is.numeric), \(x) round(x, 3))), n = Inf)
cat(sprintf("\nItems needing discussion (no majority on a core field): %d -> adjudication_sheet.csv\n", sum(maj$needs_discussion)))
cat(sprintf("Adjudication overrides applied: %d%s\n", n_override, if (file.exists(adj_file)) "" else " (no adjudication_done.csv yet)"))
cat(sprintf("Off-topic consistency fixes on final labels: %d\n", n_fixed))
cat(sprintf("Unresolved items in gold_final.csv: %d (dev %d, test %d)\n", sum(final$unresolved),
            sum(final$unresolved & final$split == "dev"), sum(final$unresolved & final$split == "test")))
