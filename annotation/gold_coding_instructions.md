# Gold-set coding instructions

For Thomas, Chuyuan and Genie. You each code the same 400 Reddit comments independently. The results become the gold standard that Haiku's labels are scored against, so the rules below matter more than speed.

## Files (in `data/gold/`, git-ignored)

| File | Who |
|---|---|
| `practice_sheet.csv` | Everyone, same 30 comments. Calibration round (step 2 below) |
| `coding_sheet_ts.csv`, `coding_sheet_cm.csv`, `coding_sheet_gk.csv` | One per coder (initials in the name), 400 comments each, in a different random order |
| `gold_master.csv` | **Not for coders.** Holds the sampling strata, weights, and the dev/test split. Don't open it before coding is finished |

## Rules

1. **Code independently and blind.** Don't discuss specific comments with each other until everyone has finished, and don't look at the model's labels (including `data/pilot/results.jsonl`) while coding.
2. **No LLM help** for any label, including for hard comments. The point is human judgment.
3. **Use the codebook.** The definitions are in [`codebook_system_prompt.md`](codebook_system_prompt.md). It is written to the model, but its definitions and decision rules apply to you too. Everyone should use the same, revised version (§ Before you start).
4. **Code only the commenter's own words (`comment`).** `replying_to` and `quoted_text` are context. Code what you see, nothing else: you get the same information the model gets.
5. **When unsure, say so** with `confidence = low` rather than guessing silently. Add a note in `notes` if a rule is unclear. Those notes drive the codebook revision.

## What to fill in

Fill in these columns for every row. Type the value exactly as shown (lowercase, underscores, no spaces):

| Column | Allowed values |
|---|---|
| `relevant` | `about_data_centers`, `related_context`, `off_topic` |
| `stance` | `favorable`, `unfavorable`, `neutral_mixed`, `none` |
| `framing` | `local_specific_facility`, `regional_state`, `national_abstract`, `unclear` |
| `awareness` | `asks_what_dc_is`, `explains_concept`, `assumes_familiarity`, `none_apparent` |
| `mentions_ai` | `yes` or `no` (does the comment itself mention AI, LLMs, GPUs or AI companies) |
| `confidence` | `low`, `medium`, `high` |
| `reason_*` (12 columns) | Type `1` for each reason present in the comment. Leave the others blank (blank means no) |
| `seconds_spent` | Optional but valuable: roughly how long you spent on this comment, in seconds. It checks the time estimate |
| `notes` | Optional free text |

If `relevant = off_topic`, use `stance = none`, `framing = unclear`, `awareness = none_apparent`, and leave all `reason_*` blank.

## Before you start (once, as a team)

1. **Revise the codebook** after reading about 50 pilot labels against their comments (step 1 of the roadmap in the planning document). Freeze the revised version before anyone codes the gold set, and note its date. Changing the rules halfway through ruins the agreement numbers.
2. **Calibration round:** each person codes `practice_sheet.csv` (30 comments, never part of the gold set), then you compare answers together and settle ambiguous rules. Update the codebook. This round is about the rules, not about getting the same answers.

## Working method

- Code in blocks of about 50 comments (roughly an hour), with breaks. Quality drifts when you rush.
- Use Excel or Google Sheets. Save as **CSV UTF-8** and keep the same file name and column names. Don't add, remove, rename or reorder columns, and don't sort the rows.
- Don't edit the `item_id`, `subreddit`, `month`, `thread_title`, `replying_to`, `quoted_text` or `comment` columns.

## After coding

1. Save your finished sheet as `coding_sheet_<initials>_done.csv` in `data/gold/`.
2. The team merges the three sheets, computes Krippendorff's α per field, and adjudicates. Adjudication rule: **a 2-of-3 majority on a field is final.** Only items with no majority on a core field (`relevant`, `stance`, `framing`, `awareness`) are discussed together. For `reason_*` flags, majority vote is also final.
3. The adjudicated labels become the gold standard. The 150 `dev` comments are for tuning the prompt, and the 250 `test` comments stay untouched until the final evaluation.

Run the merge with `Rscript scripts/07_merge_gold.R`. It lists every missing, misspelled or inconsistent value in `data/gold/validation_issues.csv` (fix those in your sheet and re-run), computes agreement, and writes `adjudication_sheet.csv`. Fill in its `final_*` columns during the meeting, save it as `adjudication_done.csv`, and run the script once more to produce `gold_final.csv`.
