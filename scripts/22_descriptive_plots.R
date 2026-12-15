# 22_descriptive_plots.R  (formerly descriptive_plots.R)
# Descriptive statistics and plots for the research questions, using the
# per-comment majority vote of Haiku / MiMo / Ember (same rule as 21_rf_stance_majority_vote.R:
# a field needs >= 2 of 3 valid votes; ties are NA; a reason flag = 1 when
# >= 2 models set it).
#
# Usage: Rscript scripts/22_descriptive_plots.R [bundle_dir] [out_dir]   (from the project root)
#   defaults: data/share/api_labels_haiku_mimo_ember_2026-12-11, data/models/descriptive
# Packages: data.table (fast read), dplyr, tidyr, ggplot2, scales

suppressPackageStartupMessages({
  library(data.table); library(dplyr); library(tidyr)
  library(ggplot2); library(scales)
})

args <- commandArgs(trailingOnly = TRUE)
bundle  <- if (length(args) >= 1) args[1] else "data/share/api_labels_haiku_mimo_ember_2026-12-11"
out_dir <- if (length(args) >= 2) args[2] else "data/models/descriptive"
dir.create(out_dir, showWarnings = FALSE, recursive = TRUE)

reasons <- c("reason_energy_prices", "reason_grid_reliability", "reason_water",
             "reason_noise", "reason_land_use", "reason_jobs",
             "reason_taxes_revenue", "reason_tax_incentives", "reason_climate",
             "reason_ai_link", "reason_corporate_power",
             "reason_economic_competitiveness", "reason_other")
cat_fields <- c("relevant", "stance", "framing", "awareness", "mentions_ai")

# ---- majority vote -------------------------------------------------------------
lab <- rbindlist(lapply(c("haiku", "mimo", "ember"), function(m) {
  d <- fread(file.path(bundle, "full_corpus", m, "labels.csv"),
             select = c("doc_id", "valid", cat_fields, reasons),
             colClasses = list(character = "valid"))
  d[toupper(valid) == "TRUE"][, valid := NULL]
}))
vote <- function(x) {
  x <- x[!is.na(x) & x != ""]
  if (!length(x)) return(NA_character_)
  tb <- table(x); if (max(tb) >= 2) names(tb)[which.max(tb)] else NA_character_
}
mv <- lab[, c(lapply(.SD[, cat_fields, with = FALSE], vote),
              lapply(.SD[, reasons, with = FALSE], function(v) as.integer(sum(v) >= 2))),
          by = doc_id]

meta <- fread(file.path(bundle, "comments", "reddit_comments_clean.csv"),
              select = c("doc_id", "community_type", "community_group", "created_at"))

d <- as_tibble(merge(mv, meta, by = "doc_id")) %>%
  filter(!is.na(relevant), relevant != "off_topic") %>%
  mutate(year   = as.integer(substr(created_at, 1, 4)),
         period = case_when(year <= 2023 ~ "2018-2023", TRUE ~ as.character(year)),
         period = factor(period, levels = c("2018-2023", "2024", "2025", "2026")))

d3 <- d %>% filter(stance %in% c("favorable", "neutral_mixed", "unfavorable")) %>%
  mutate(stance = factor(stance, levels = c("unfavorable", "neutral_mixed", "favorable")))

cat(sprintf("On-topic comments: %d; with 3-class stance: %d\n", nrow(d), nrow(d3)))

stance_cols <- c(unfavorable = "#c0392b", neutral_mixed = "#a6a6a6", favorable = "#2e86c1")
reason_label <- function(x) gsub("_", " ", sub("^reason_", "", x))
theme_set(theme_minimal(base_size = 12) +
          theme(panel.grid.minor = element_blank(), legend.position = "bottom"))
save <- function(p, f, w = 8, h = 5) ggsave(file.path(out_dir, f), p, width = w, height = h, dpi = 150, bg = "white")

# stacked-share helper with n labels
stance_share_plot <- function(df, x, title, xlab, ...) {
  tab <- df %>% count(..., {{ x }}, stance) %>% group_by(..., {{ x }}) %>%
    mutate(share = n / sum(n), total = sum(n)) %>% ungroup()
  ntab <- tab %>% distinct(..., {{ x }}, total)
  ggplot(tab, aes({{ x }}, share, fill = stance)) +
    geom_col(width = 0.75) +
    geom_text(data = ntab, aes({{ x }}, 1.03, label = paste0("n=", comma(total))),
              inherit.aes = FALSE, size = 3.2, vjust = 0) +
    scale_y_continuous(labels = percent, limits = c(0, 1.08)) +
    scale_fill_manual(values = stance_cols, name = NULL) +
    labs(title = title, x = xlab, y = "Share of comments")
}

# ---- RQ2: stance over time and by community ------------------------------------
t1 <- d3 %>% count(year, stance) %>% group_by(year) %>% mutate(share = n / sum(n))
fwrite(t1, file.path(out_dir, "stance_by_year.csv"))
save(stance_share_plot(d3 %>% mutate(year = factor(year)), year,
                       "Stance toward data centers by year", "Year"),
     "01_stance_by_year.png")

t2 <- d3 %>% count(community_type, stance) %>% group_by(community_type) %>% mutate(share = n / sum(n))
fwrite(t2, file.path(out_dir, "stance_by_community_type.csv"))
ord <- t2 %>% filter(stance == "unfavorable") %>% arrange(share) %>% pull(community_type)
save(stance_share_plot(d3 %>% mutate(community_type = factor(community_type, levels = ord)),
                       community_type, "Stance by community type", NULL) + coord_flip() +
       geom_blank(), "02_stance_by_community_type.png", w = 9, h = 5)

save(stance_share_plot(d3, period, "Stance by period, by community group", "Period", community_group) +
       facet_wrap(~community_group), "03_stance_by_period_community_group.png", w = 10, h = 7)

# ---- RQ3: reasons ------------------------------------------------------------
long <- d3 %>% select(doc_id, stance, period, all_of(reasons)) %>%
  pivot_longer(all_of(reasons), names_to = "reason", values_to = "flag") %>%
  mutate(reason = reason_label(reason))

t3 <- long %>% group_by(reason) %>% summarise(n = sum(flag), share = mean(flag)) %>% arrange(share)
fwrite(t3, file.path(out_dir, "reason_share.csv"))
save(ggplot(t3, aes(factor(reason, levels = reason), share)) +
       geom_col(fill = "#5d6d7e") +
       geom_text(aes(label = percent(share, 0.1)), hjust = -0.1, size = 3.2) +
       scale_y_continuous(labels = percent, expand = expansion(mult = c(0, 0.15))) +
       coord_flip() + labs(title = "Share of on-topic comments giving each reason",
                           x = NULL, y = "Share of comments"),
     "04_reason_share.png")

t4 <- long %>% filter(flag == 1) %>% count(reason, stance) %>% group_by(reason) %>%
  mutate(share = n / sum(n), total = sum(n)) %>% ungroup()
fwrite(t4, file.path(out_dir, "stance_within_reason.csv"))
base <- d3 %>% count(stance) %>% mutate(share = n / sum(n))
ord4 <- t4 %>% filter(stance == "favorable") %>% arrange(share) %>% pull(reason)
p4 <- ggplot(t4 %>% mutate(reason = factor(reason, levels = ord4)), aes(reason, share, fill = stance)) +
  geom_col(width = 0.75) +
  geom_text(data = distinct(t4, reason, total), aes(reason, 1.02, label = paste0("n=", comma(total))),
            inherit.aes = FALSE, size = 3, hjust = 0) +
  geom_hline(yintercept = cumsum(base$share)[1:2], linetype = "dashed", linewidth = 0.3) +
  scale_y_continuous(labels = percent, limits = c(0, 1.2), breaks = seq(0, 1, .25)) +
  scale_fill_manual(values = stance_cols, name = NULL) + coord_flip() +
  labs(title = "Stance among comments that give each reason",
       subtitle = "Dashed lines: overall stance split of on-topic comments",
       x = NULL, y = "Share of comments giving the reason")
save(p4, "05_stance_within_reason.png", w = 9, h = 6)

t5 <- long %>% group_by(period, reason) %>% summarise(share = mean(flag), .groups = "drop")
fwrite(t5, file.path(out_dir, "reason_share_by_period.csv"))
top_r <- t3 %>% filter(reason != "other") %>% slice_max(share, n = 7) %>% pull(reason)
save(ggplot(t5 %>% filter(reason %in% top_r), aes(period, share, colour = reason, group = reason)) +
       geom_line(linewidth = 0.9) + geom_point() +
       scale_y_continuous(labels = percent) +
       labs(title = "Reason mix over time (top 7 reasons)",
            subtitle = paste0("n per period: ",
                              paste(d3 %>% count(period) %>% mutate(s = paste0(period, " ", comma(n))) %>% pull(s), collapse = ", ")),
            x = "Period", y = "Share of on-topic comments", colour = NULL),
     "06_reason_mix_over_time.png", w = 9, h = 5.5)

# ---- RQ4: framing and AI -----------------------------------------------------
dfr <- d3 %>% filter(!is.na(framing)) %>%
  mutate(framing = factor(framing, levels = c("local_specific_facility", "regional_state",
                                              "national_abstract", "unclear")))
t6 <- dfr %>% count(framing, stance) %>% group_by(framing) %>% mutate(share = n / sum(n))
fwrite(t6, file.path(out_dir, "stance_by_framing.csv"))
save(stance_share_plot(dfr, framing, "Stance by geographic framing", NULL),
     "07_stance_by_framing.png")

t7 <- d %>% filter(!is.na(mentions_ai)) %>% group_by(year) %>%
  summarise(n = n(), ai_share = mean(mentions_ai == "yes"))
fwrite(t7, file.path(out_dir, "ai_share_by_year.csv"))
save(ggplot(t7, aes(year, ai_share)) + geom_line(linewidth = 0.9, colour = "#6c3483") +
       geom_point(aes(size = n), colour = "#6c3483") +
       scale_y_continuous(labels = percent, limits = c(0, NA)) +
       scale_size_area(labels = comma, name = "Comments") +
       labs(title = "Share of on-topic comments that mention AI", x = "Year", y = NULL),
     "08_ai_share_by_year.png")

dai <- d3 %>% filter(mentions_ai %in% c("yes", "no"))
save(stance_share_plot(dai, mentions_ai, "Stance by whether the comment mentions AI", "Mentions AI"),
     "09_stance_by_ai.png", w = 6, h = 5)

# ---- RQ1: awareness ------------------------------------------------------------
t8 <- d %>% filter(!is.na(awareness)) %>% count(community_group, awareness) %>%
  group_by(community_group) %>% mutate(share = n / sum(n))
fwrite(t8, file.path(out_dir, "awareness_by_community_group.csv"))
save(ggplot(t8, aes(community_group, share, fill = awareness)) + geom_col(width = 0.75) +
       scale_y_continuous(labels = percent) +
       scale_fill_brewer(palette = "Set2", name = NULL) +
       labs(title = "Familiarity signals by community group", x = NULL, y = "Share of on-topic comments"),
     "10_awareness_by_community_group.png")

t9 <- d %>% filter(!is.na(awareness)) %>% count(period, awareness) %>%
  group_by(period) %>% mutate(share = n / sum(n))
fwrite(t9, file.path(out_dir, "awareness_by_period.csv"))

cat("Done. Files in", out_dir, "\n")
