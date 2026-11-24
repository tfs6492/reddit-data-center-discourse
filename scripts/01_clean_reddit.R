# =============================================================================
# 01_clean_reddit.R
# Clean the web-collected Reddit comments in data/raw/selected_and_origin.csv into an
# analysis- and annotation-ready table.
#
# Input : data/raw/selected_and_origin.csv     (raw, one row per comment)
# Output: data/clean/reddit_comments_clean.csv (kept comments + flags)
#         data/clean/reddit_posts.csv          (one row per thread)
#         data/clean/reddit_dropped_log.csv    (every dropped row + reason)
#
# Design rules
#   * HARD filters drop rows that carry no usable opinion text (deleted,
#     removed, bots/mods, empty, outside the 2020+ study window, exact
#     double-posts). Every drop is logged with a reason.
#   * SOFT issues (copypasta, very short, quoted text, likely non-English,
#     media-only) are FLAGGED, not dropped, so the team can decide later and
#     the LLM step can skip or deduplicate them.
#   * The raw `body` is kept untouched; `text_clean` is the version an LLM or
#     a human coder should read.
#
# Run from the project root:  Rscript scripts/01_clean_reddit.R
# =============================================================================

suppressPackageStartupMessages({
  library(tidyverse)   # dplyr, readr, stringr, tidyr, purrr
  library(lubridate)
})

in_file   <- "data/raw/selected_and_origin.csv"
out_dir   <- "data/clean"
study_start <- ymd_hms("2020-01-01 00:00:00", tz = "UTC")
if (!file.exists(in_file))
  stop("Input not found: ", in_file, " (run from the project root; raw data lives in data/raw/)")
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)

# -----------------------------------------------------------------------------
# 1. Read everything as character first, so nothing is silently coerced
# -----------------------------------------------------------------------------
raw <- read_csv(in_file,
                col_types = cols(.default = col_character()),
                show_col_types = FALSE, progress = FALSE)
stopifnot(nrow(problems(raw)) == 0, !anyDuplicated(raw$comment_id))
message("Read ", nrow(raw), " rows x ", ncol(raw), " cols")

as_lgl <- function(x) case_when(x == "True" ~ TRUE, x == "False" ~ FALSE,
                                .default = NA)

# -----------------------------------------------------------------------------
# 2. Types: timestamps, booleans, numbers
#    `edited` is either "False" or a Unix epoch of the edit time.
# -----------------------------------------------------------------------------
typed <- raw |>
  mutate(
    created_at      = ymd_hms(created_at_utc, tz = "UTC"),
    post_created_at = ymd_hms(post_created_at_utc, tz = "UTC"),
    month           = floor_date(created_at, "month") |> as_date(),
    year            = year(created_at),
    edited_at       = if_else(str_detect(edited, "^\\d+$"),
                              as_datetime(suppressWarnings(as.numeric(edited)), tz = "UTC"),
                              as_datetime(NA, tz = "UTC")),
    is_edited       = case_when(!is.na(edited_at) ~ TRUE,
                                edited == "False" ~ FALSE, .default = NA),
    across(c(score_hidden, is_submitter, stickied, within_study_window,
             post_meets_original_popularity_threshold,
             in_user_supplied_55_posts, retrieved_this_round,
             in_previous_delivery), as_lgl),
    across(c(score, depth, controversiality, post_reported_comment_count),
           as.integer),
    is_top_level    = str_starts(parent_id, "t3_"),
    parent_comment_id = if_else(str_starts(parent_id, "t1_"),
                                str_remove(parent_id, "^t1_"), NA_character_)
  )
stopifnot(!any(is.na(typed$created_at)))

# -----------------------------------------------------------------------------
# 3. Text normalisation -> text_clean
#    Keep the meaning, strip the Reddit markup. Quoted lines ("> ...") are
#    split off into quoted_text because they are someone ELSE's words; an
#    annotator should code the commenter's own text, with the quote as context.
# -----------------------------------------------------------------------------
decode_entities <- function(x) {
  x |>
    str_replace_all("&amp;", "&") |>
    str_replace_all("&lt;", "<") |>
    str_replace_all("&gt;", ">") |>
    str_replace_all("&quot;", "\"") |>
    str_replace_all("&#39;|&#x27;", "'") |>
    str_replace_all("&nbsp;|&#x200B;|&#009;|\u200b", " ")
}

strip_markdown <- function(x) {
  x |>
    str_replace_all("!\\[(gif|img)\\]\\([^)]*\\)", " ") |>        # embedded gifs/images
    str_replace_all("\\[([^\\]]+)\\]\\((https?://[^)]+|/[^)]*)\\)", "\\1") |> # [text](url) -> text
    str_replace_all("(?m)^#{1,6}\\s*", "") |>                      # headings
    str_replace_all("(\\*\\*|__|~~)", "") |>                       # bold / strike
    str_replace_all("(?<![\\w*])\\*(?!\\s)([^*\\n]+)(?<!\\s)\\*(?![\\w*])", "\\1") |> # *italic*
    str_replace_all(">!(.*?)!<", "\\1") |>                         # spoilers
    str_replace_all("\\^\\(([^)]*)\\)", "\\1") |>                  # ^(superscript)
    str_replace_all("(?m)^\\s*[-*_]{3,}\\s*$", " ") |>             # horizontal rules
    str_replace_all("\\\\([*_\\[\\]()#>~^])", "\\1")               # escaped chars
}

squish_keep_paragraphs <- function(x) {
  x |>
    str_replace_all("\r\n?", "\n") |>
    str_replace_all("[ \t]+", " ") |>
    str_replace_all(" *\n *", "\n") |>
    str_replace_all("\n{3,}", "\n\n") |>
    str_trim()
}

split_quotes <- function(x) {
  lines  <- str_split(replace_na(x, ""), "\n")
  quoted <- map_chr(lines, \(l) str_c(str_remove(l[str_detect(l, "^\\s*>")], "^\\s*>+\\s?"),
                                      collapse = "\n"))
  own    <- map_chr(lines, \(l) str_c(l[!str_detect(l, "^\\s*>")], collapse = "\n"))
  tibble(own = own, quoted = quoted)
}

dc_regex <- regex(paste0(
  "data[\\s-]?cent(er|re)s?|datacent(er|re)s?|server[\\s-]?farms?|",
  "hyper[\\s-]?scal(e|er|ers)\\b|\\bai (campus|factory|factories)\\b"),
  ignore_case = TRUE)

ai_regex <- regex(paste0(
  "\\bA\\.?I\\.?\\b|artificial intelligence|\\bLLMs?\\b|chat ?gpt|openai|",
  "\\bgpt-?\\d|gemini|\\bgrok\\b|anthropic|claude|copilot|machine learning|",
  "\\bnvidia\\b|\\bGPUs?\\b"), ignore_case = FALSE)

text <- typed |>
  mutate(body_norm = body |> replace_na("") |> decode_entities() |>
           str_replace_all("\r\n?", "\n"))

q <- split_quotes(text$body_norm)

text <- text |>
  mutate(
    own_text     = q$own    |> strip_markdown() |> squish_keep_paragraphs(),
    quoted_text  = q$quoted |> strip_markdown() |> squish_keep_paragraphs() |> na_if(""),
    text_clean   = body_norm |> strip_markdown() |> squish_keep_paragraphs(),
    # URLs kept as their domain so the LLM sees "(link: wsj.com)" not a long URL
    across(c(own_text, text_clean),
           \(x) str_replace_all(x, "https?://(?:www\\.)?([^/\\s)]+)[^\\s)]*", "(link: \\1)")),
    n_chars      = str_length(own_text),
    n_words      = str_count(own_text, "\\S+"),
    has_quote    = !is.na(quoted_text),
    has_url      = str_detect(body_norm, "https?://"),
    is_media_only = str_detect(body_norm, "!\\[(gif|img)\\]|giphy\\|") &
                    str_length(str_remove_all(own_text, "\\s|\\(link: [^)]+\\)")) == 0,
    mentions_dc  = str_detect(text_clean, dc_regex),
    mentions_ai  = str_detect(text_clean, ai_regex)
  )

# -----------------------------------------------------------------------------
# 4. Row-status classification (drives the HARD filters)
# -----------------------------------------------------------------------------
removed_regex <- regex("^\\s*\\[\\s*(removed|deleted)( by reddit)?\\s*\\]\\s*$",
                       ignore_case = TRUE)
# Self-deleted via mass-deletion tools (Redact etc.) - text is boilerplate.
redact_regex  <- regex("redact\\.dev|mass[- ]deleted|this (post|comment) was (mass )?deleted|anonymized and mass deleted",
                       ignore_case = TRUE)
bot_regex     <- regex(paste0(
  "i am a bot|this action was performed automatically|",
  "contact the moderators of this subreddit|your (comment|submission|post) has been (automatically )?removed|",
  "accounts must be at least \\d+ days old|commenting on political posts requires|",
  "as a reminder, this subreddit|this submission has been flaired|",
  "due to the high volume of spam|^\\s*removed per rule"),
  ignore_case = TRUE)

flagged <- text |>
  mutate(
    is_deleted_removed = body_status %in% c("deleted", "removed") |
                         str_detect(body_norm, removed_regex),
    is_redacted        = str_detect(body_norm, redact_regex),
    is_mod_or_bot_text = distinguished %in% "moderator" | str_detect(body_norm, bot_regex)
  )

# Authors are hashed, so we cannot match "AutoModerator" by name. Instead:
# an author whose comments are mostly bot boilerplate is treated as a bot.
bot_authors <- flagged |>
  filter(!is.na(author_key)) |>
  group_by(author_key) |>
  summarise(n = n(), share_bot = mean(is_mod_or_bot_text), .groups = "drop") |>
  filter(n >= 3, share_bot >= 0.8) |>
  pull(author_key)

flagged <- flagged |>
  mutate(is_bot = is_mod_or_bot_text | author_key %in% bot_authors)

# -----------------------------------------------------------------------------
# 5. Thread (post) table: posts can appear with >1 scope label because some
#    comments came from both deliveries; collapse to one row per post.
# -----------------------------------------------------------------------------
posts <- flagged |>
  group_by(post_id) |>
  summarise(
    subreddit           = first(subreddit),
    post_title          = first(post_title),
    post_url            = first(post_url),
    post_created_at     = first(post_created_at),
    post_reported_comment_count = first(post_reported_comment_count),
    n_comments_collected = n(),
    coverage_ratio      = n() / first(post_reported_comment_count),
    source_scope_status = str_c(sort(unique(source_scope_status)), collapse = "|"),
    post_sampling_group = first(na.omit(post_sampling_group)),
    us_selection_basis  = first(na.omit(us_selection_basis)),
    title_mentions_dc   = str_detect(first(post_title), dc_regex),
    title_mentions_ai   = str_detect(first(post_title), ai_regex),
    .groups = "drop"
  )

# -----------------------------------------------------------------------------
# 6. Community typology (draft - review as a team; maps to RQ 1 & 2).
#    Script stops if a new subreddit appears that is not mapped.
# -----------------------------------------------------------------------------
community_map <- tribble(
  ~community_type,     ~subs,
  "local",             c("NorthCarolina","nova","wisconsin","oregon","Atlanta","Columbus",
                         "minnesota","wyoming","fortwayne","texas","memphis","mississippi",
                         "sanantonio","southcarolina","Harrisburg","Ohio","Louisiana","Indiana",
                         "Austin","Georgia","Portland","Pennsylvania","maryland","Michigan",
                         "indianapolis","Washington","arizona","Seattle","Utah","Colorado",
                         "Kentucky","Virginia","chicago","newjersey","kansascity","Iowa",
                         "SeattleWA","phoenix","bayarea","NewMexico","milwaukee","oklahoma",
                         "ChicagoSuburbs","massachusetts","Detroit","California","illinois",
                         "nashville","Tennessee"),
  "technical",         c("datacenter","homelab","sysadmin","pcmasterrace"),
  "tech_ai_news",      c("technology","artificial","singularity","Futurology","aiecosystem","antiai"),
  "political_legal",   c("democrats","neoliberal","politics","EnoughMuskSpam","musked","law"),
  "finance_investing", c("stocks","teslainvestorsclub","UraniumSqueeze","SMCIDiscussion",
                         "Superstonk","EconomyCharts","HouseBuyers"),
  "energy_climate",    c("ClimateActionPlan","nuclear","energy"),
  "news",              c("news","USNewsHub","whennews","UpliftingNews"),
  "general_interest",  c("nextfuckinglevel","interestingasfuck","mildlyinfuriating",
                         "Damnthatsinteresting","NoStupidQuestions","pics","Wellthatsucks",
                         "SipsTea","clevercomebacks","PoursTea","todayilearned",
                         "explainlikeimfive","dataisbeautiful","ObscurePatentDangers")
) |>
  unnest_longer(subs, values_to = "subreddit") |>
  mutate(community_group = case_match(community_type,
    "local" ~ "local",
    "technical" ~ "technical",
    "political_legal" ~ "political",
    .default = "general"))

unmapped <- setdiff(unique(flagged$subreddit), community_map$subreddit)
if (length(unmapped)) stop("Unmapped subreddits: ", str_c(unmapped, collapse = ", "))
stopifnot(!anyDuplicated(community_map$subreddit))

# -----------------------------------------------------------------------------
# 7. Apply HARD filters in a fixed order; first matching reason is logged
# -----------------------------------------------------------------------------
staged <- flagged |>
  arrange(created_at) |>
  mutate(
    # exact double-post: same author, same text, same thread -> keep earliest
    is_double_post = !is.na(author_key) &
      duplicated(tibble(author_key, post_id, body_sha256)),
    drop_reason = case_when(
      created_at < study_start                 ~ "before_study_window_2020",
      is_deleted_removed                       ~ "deleted_or_removed",
      is_redacted                              ~ "mass_deleted_redact",
      is_bot                                   ~ "bot_or_moderator",
      is.na(body) | str_length(own_text) == 0 & !has_quote ~ "empty_or_media_only",
      is_double_post                           ~ "exact_double_post",
      .default = NA_character_
    )
  )

dropped <- staged |>
  filter(!is.na(drop_reason)) |>
  select(comment_id, post_id, subreddit, created_at, body_status, drop_reason,
         body = body_norm)

kept <- staged |> filter(is.na(drop_reason))

# -----------------------------------------------------------------------------
# 8. SOFT flags on the kept rows
# -----------------------------------------------------------------------------
latin_share <- function(x) {
  letters_all <- str_count(x, "\\p{L}")
  if_else(letters_all == 0, NA_real_, str_count(x, "[A-Za-z]") / letters_all)
}
# Broad English function-word list: a 10+ word comment with none of these is
# very unlikely to be English. (Short comments are left to latin_share only.)
en_stop <- regex(paste0("\\b(the|a|an|and|or|but|if|so|is|are|was|were|be|been|to|of|in|on|at|",
                        "for|with|as|by|from|about|that|this|it|its|i|you|we|they|he|she|my|our|",
                        "your|their|not|no|do|does|did|have|has|had|can|will|would|just|all|",
                        "what|who|how|why|there|here|than|then|up|out|get|me|us|them)\\b"),
                 ignore_case = TRUE)

kept <- kept |>
  add_count(body_sha256, name = "n_same_text") |>
  mutate(
    # copypasta / identical replies by different people: annotate once, reuse label
    is_dup_text       = n_same_text > 1 & n_words >= 5,
    dup_group_id      = if_else(is_dup_text, body_sha256, NA_character_),
    is_canonical_dup  = !is_dup_text | !duplicated(body_sha256),
    is_very_short     = n_words < 3,
    latin_share       = latin_share(own_text),
    likely_non_english = (latin_share < 0.5) |
                         (n_words >= 10 & str_count(own_text, en_stop) == 0),
    likely_non_english = replace_na(likely_non_english, FALSE)
  )

# Optional: real language ID if cld2 is installed (install.packages("cld2"))
if (requireNamespace("cld2", quietly = TRUE)) {
  kept <- kept |>
    mutate(lang_cld2 = cld2::detect_language(own_text),
           likely_non_english = likely_non_english |
             (!is.na(lang_cld2) & lang_cld2 != "en" & n_words >= 8))
}

# Parent text gives the LLM the conversational context it needs to read a
# reply like "Good." or "Source?" correctly. Taken from the RAW table so that
# a parent that was later filtered (e.g. a bot) is still visible as context.
parent_lookup <- flagged |>
  transmute(parent_comment_id = comment_id,
            parent_text = case_when(is_deleted_removed | is_redacted ~ "[deleted]",
                                    text_clean == "" ~ "[image/gif only]",
                                    .default = text_clean))

kept <- kept |>
  left_join(parent_lookup, by = "parent_comment_id") |>
  left_join(community_map |> select(subreddit, community_type, community_group),
            by = "subreddit") |>
  mutate(context_parent = if_else(is_top_level, post_title,
                                  coalesce(parent_text, "[parent not collected]")))

# -----------------------------------------------------------------------------
# 9. Final schema. Names chosen so a cleaned Bluesky table can be bind_rows()'d
#    later: doc_id / platform / community / thread_id / created_at / text_clean.
# -----------------------------------------------------------------------------
clean <- kept |>
  transmute(
    doc_id = comment_id, platform, community = subreddit, community_type,
    community_group, thread_id = post_id, parent_id, parent_comment_id,
    is_top_level, depth, created_at, month, year,
    post_title, context_parent,
    text_clean, own_text, quoted_text,
    n_words, n_chars, score, score_hidden, controversiality,
    is_submitter, is_edited, edited_at, stickied,
    author_key, author_missing = is.na(author_key),
    mentions_dc, mentions_ai, has_quote, has_url,
    is_very_short, is_media_only, likely_non_english,
    is_dup_text, dup_group_id, is_canonical_dup,
    source_scope_status, post_sampling_group,
    body_sha256, url, body_raw = body
  ) |>
  arrange(created_at, thread_id)

# -----------------------------------------------------------------------------
# 10. Sanity checks + write
# -----------------------------------------------------------------------------
stopifnot(
  !anyDuplicated(clean$doc_id),
  nrow(clean) + nrow(dropped) == nrow(raw),
  all(clean$created_at >= study_start),
  !any(is.na(clean$community_type))
)

write_csv(clean,   file.path(out_dir, "reddit_comments_clean.csv"), na = "")
write_csv(posts,   file.path(out_dir, "reddit_posts.csv"),          na = "")
write_csv(dropped, file.path(out_dir, "reddit_dropped_log.csv"),    na = "")

message("\n--- Cleaning summary ---")
message("Raw rows:  ", nrow(raw))
message("Kept rows: ", nrow(clean), "  (", n_distinct(clean$thread_id), " threads, ",
        n_distinct(clean$community), " subreddits)")
print(count(dropped, drop_reason, sort = TRUE))
message("Soft flags among kept rows:")
clean |>
  summarise(across(c(is_very_short, is_media_only, likely_non_english, is_dup_text,
                     has_quote, mentions_dc, mentions_ai, author_missing), sum)) |>
  pivot_longer(everything(), names_to = "flag", values_to = "n") |>
  print()
message("Candidate rows for LLM annotation (canonical, not very short, not media-only, English): ",
        sum(clean$is_canonical_dup & !clean$is_very_short & !clean$is_media_only &
              !clean$likely_non_english))
