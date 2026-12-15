# Gold-set coding instructions

For Thomas, Chuyuan and Genie. The 400-comment gold set is **split between you: each of you codes your own, different 133 or 134 comments**, and nobody codes anyone else's. Your labels therefore become the gold standard for those comments (there is no second reader to correct them) and Haiku's labels are scored against them, so the rules below matter more than speed.

## Files (in `data/gold/`, git-ignored)

| File | Who |
|---|---|
| `practice_sheet.csv` | Everyone, the same 30 comments. Calibration round (step 2 below). This is the only time three people code the same comments, so it is the only measure of how much you agree |
| `coding_sheet_ts.csv`, `coding_sheet_cm.csv`, `coding_sheet_gk.csv` | One per coder (initials in the name): `ts` has 134 comments, `cm` and `gk` have 133, a different set for each person, in random order. Each sheet has the same mix of years, communities and development/test comments |
| `gold_master.csv` | **Not for coders.** Holds the sampling strata, weights, and the dev/test split. Don't open it before coding is finished |

## Rules

1. **Don't look at the model's labels** (including `data/pilot/results.jsonl`) while coding. You may ask each other what a *rule* means, but keep it general and don't pass individual comments around. The exception is the practice round: code that on your own first.
2. **No LLM help** for any label, including for hard comments. The point is human judgment.
3. **Use the codebook.** The definitions are in [`codebook_system_prompt.md`](codebook_system_prompt.md) (version 2.0, the final codebook; it combines the pilot prompt, Genie's [`codebook_original_proposal.md`](codebook_original_proposal.md) and Chuyuan's autorubric revision, see [`planning-docs/codebook_reconciliation.md`](../planning-docs/codebook_reconciliation.md)). It is written to the model, but its definitions, decision rules and worked examples apply to you too. Everyone should use the same, frozen version (§ Before you start).
4. **Code only the commenter's own words (`comment`).** `replying_to` and `quoted_text` are context. Code what you see, nothing else: you get the same information the model gets.
5. **When unsure, say so** with `confidence = low` rather than guessing silently. Add a note in `notes` if a rule is unclear. Those notes drive the codebook revision. No one else will read your comments, so apply the rules as written even when you would have chosen differently.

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
| `reason_*` (13 columns: energy_prices, grid_reliability, water, noise, land_use, jobs, taxes_revenue, tax_incentives, climate, ai_link, corporate_power, economic_competitiveness, other) | Type `1` for each reason present in the comment. Leave the others blank (blank means no). If you use `other`, say what it is in `notes` |
| `seconds_spent` | Optional but valuable: roughly how long you spent on this comment, in seconds. It checks the time estimate |
| `notes` | Optional free text |

**Two rules that differ from the pilot prompt (codebook 2.0):**

- If `relevant = off_topic`, use `stance = none`, `framing = unclear`, `awareness = none_apparent`, and leave all `reason_*` blank.
- The reverse also holds. For a comment that is `about_data_centers` or `related_context`, **`stance` is never `none`** (use `favorable`, `unfavorable` or `neutral_mixed`; `related_context` comments are `neutral_mixed` unless they evaluate data centers themselves) and **`framing` is never `unclear`** (use `local_specific_facility`, `regional_state` or `national_abstract`; if unsure, choose the broader scale). The only exception is a bare link whose title is about data centers, which takes `stance = none`. The merge script flags violations.
- `awareness = none_apparent` is for off-topic comments, or on-topic comments that contain only a bare reference, denial or link. Any other on-topic statement, opinion, recommendation or reaction is `assumes_familiarity`.

## Before you start (once, as a team)

1. **Revise the codebook** after reading about 50 pilot labels against their comments (step 1 of the roadmap in the planning document). Freeze the revised version before anyone codes the gold set, and note its date. Changing the rules halfway through ruins the agreement numbers.
2. **Calibration round:** each person codes `practice_sheet.csv` (30 comments, never part of the gold set) **independently**, saves it as `practice_sheet_<initials>_done.csv` in `data/gold/`, and then run

   ```bash
   Rscript scripts/07_merge_gold.R --practice
   ```

   to see how well you agree on each field and which comments split you. Compare answers together and settle ambiguous rules, and update the codebook only if a rule really needs changing (a changed codebook means re-running the model pilots). Because the real sheets don't overlap, this round is the only agreement figure you will get, so don't compare notes before you have finished it.

## Working method

**Recommended: label in the terminal, one comment at a time.** From the project root:

```bash
python3 scripts/12_label_gold.py --coder ts
```

(use your own initials: `ts`, `cm` or `gk`; add `--practice` for the practice round). It shows one comment with its thread, parent and quote and asks each field in turn. **Most answers are a single keypress, with no Enter:**

| Question | Keys |
|---|---|
| relevant, stance, framing, awareness | the option's number |
| reasons | letters `a` to `m` tick and untick reasons; **Enter** when done (Enter with nothing ticked = no reasons) |
| mentions_ai | `y` or `n` |
| confidence | `h`, `m` or `l` |
| summary line | **Enter** or space = save and next; **`1`–`7` = change just that answer** (1 relevant, 2 stance, 3 framing, 4 awareness, 5 reasons, 6 mentions_ai, 7 confidence) and come back to the summary; `p` = save and previous; `g` = save and go to a number; `q` = save and quit; `r` = redo the whole comment; `s` = skip; `n` = add a note |
| any question | `?` = the codebook's definitions for that field; **`<`, Backspace or the Up/Left arrow = back one question** (the answer you gave is pre-selected, so Enter keeps it); `s` = skip; `q` = quit (at the reasons question use capital `S` and `Q`) |

It saves straight into `coding_sheet_<initials>_done.csv` (or `practice_sheet_<initials>_done.csv`) after every comment, so you can stop at any point and run the same command to continue. The off-topic rule is applied for you, choosing `other` as a reason asks what it is, and `seconds_spent` is recorded automatically. When you revisit a labelled comment, Enter keeps each existing answer. If you prefer typing each answer and pressing Enter, add `--line-mode`.

**Or edit the CSV directly**, if you prefer a spreadsheet:

- Code in blocks of about 50 comments (roughly an hour), with breaks. Quality drifts when you rush.
- Use Excel or Google Sheets. Save as **CSV UTF-8** and keep the same file name and column names. Don't add, remove, rename or reorder columns, and don't sort the rows.
- Don't edit the `item_id`, `subreddit`, `month`, `thread_title`, `replying_to`, `quoted_text` or `comment` columns.

## Common first-pass problems (watch for these while coding)

Found in the first finished sheet by the audit below:

- **Too few reasons.** Tick every reason the comment's own words name; two or three is normal for an argument. One reason on almost every comment is a warning sign.
- **Confidence near the ceiling.** `low` is required for non-English, bare links, emoji only, automated text, replies under 6 words that depend on their parent, and ambiguous sarcasm. `medium` when you had to choose between two plausible codes.
- **The relevance test.** If any sentence of the comment names a data center (or "it/they/this" pointing to the project), it is `about_data_centers`, never `related_context`. A `related_context` comment can't `explain` or `ask about` data centers, and its stance is `neutral_mixed` unless it judges data centers.
- **`other` is a closed list.** Heat, light and humming are `noise`.
- **Drift.** Take a break every 30 to 40 comments; time per comment halving after the first block is a sign of rushing.

## Self-audit after coding (no LLM involved)

`scripts/13_audit_sheet.py` checks your finished sheet against the codebook rules mechanically (keyword patterns, word counts, label combinations). It never suggests a label: you re-read each flagged comment and decide. Run the steps in this order:

```bash
python3 scripts/13_audit_sheet.py freeze --coder ts        # read-only copy of your first pass (_v1)
python3 scripts/13_audit_sheet.py retest --coder ts        # 20 comments, labels blank, for a blind re-test
python3 scripts/12_label_gold.py --coder ts --retest       # label them without looking at your first pass
python3 scripts/13_audit_sheet.py retest-score --coder ts  # your agreement with yourself, per field
python3 scripts/13_audit_sheet.py audit --coder ts         # flag list + list of on-topic comments
python3 scripts/12_label_gold.py --coder ts --review data/gold/audit_ts_flags.csv
python3 scripts/12_label_gold.py --coder ts --review data/gold/audit_ts_ontopic.csv --fields reasons,confidence
python3 scripts/13_audit_sheet.py log --coder ts           # every change since the first pass
```

- **Re-test first.** Once you have reviewed a comment, re-coding it no longer tests your first pass.
- In review mode the tool shows the audit flag and pre-selects your current answers (Enter keeps them); `1`–`7` at the summary still edits any field. Progress is saved, so you can stop and resume.
- The change log (`changes_<initials>.csv`) and re-test figures go into the report.
- **Update (2026-12-08):** the team chose to have an LLM (Claude) adjudicate the remaining codebook violations across all three sheets, so the report can no longer say "no LLM judged any label". The adjudication is logged in `data/gold/gold_corrections.csv`. See [§ Resolution](#resolution-of-codebook-violations-llm-adjudicated) below and `data/gold/consistency_report.md` for the disclosure wording.

## After coding

1. Save your finished sheet as `coding_sheet_<initials>_done.csv` in `data/gold/`.
2. Run the merge:

   ```bash
   Rscript scripts/07_merge_gold.R
   ```

   It lists every missing, misspelled or inconsistent value in `data/gold/validation_issues.csv`. Fix those in your own sheet (a comment coded as on-topic with `stance = none` or `framing = unclear` is flagged) and run it again until the list is empty.
3. Because every comment has exactly one coder, there is no majority vote and no adjudication meeting: **your labels are the gold labels** for your comments. `data/gold/gold_final.csv` joins all three sheets with the sampling weights and the development/test split. The 150 `dev` comments are for tuning the prompt, and the 250 `test` comments stay untouched until the final evaluation.
4. The script cannot compute inter-annotator agreement from the real sheets (nobody codes the same comment). If the team later decides to add a shared set of comments, it is built with `Rscript scripts/06_build_gold_set.R --overlap 30`, which also rebuilds the sheets, so do it before anyone starts coding.

## Resolution of codebook violations (LLM-adjudicated)

The finished sheets (`coding_sheet_<initials>_done.csv`) are left as the coders saved them. Corrections live in `data/gold/gold_corrections.csv`, one row per changed field. Each row has the old and new value, a tier (`mechanical` or `adjudicated`), who decided (`rule` or `claude (LLM)`) and a note. Build the final gold set from the corrected copies:

```bash
python3 scripts/14_apply_corrections.py               # writes coding_sheet_<initials>_resolved.csv
Rscript scripts/07_merge_gold.R --suffix _resolved    # validation + gold_final.csv
```

If a coder edits their `_done.csv` afterwards, `14_apply_corrections.py` stops on every correction whose `old` value no longer matches, rather than overwriting the coder's edit. To reject a correction, delete its row. `data/gold/gold_joined.csv` marks each comment `llm_adjudicated = yes/no`, for a sensitivity analysis on the comments no LLM touched.
