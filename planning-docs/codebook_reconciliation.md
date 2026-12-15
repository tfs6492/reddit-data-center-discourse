# Codebook reconciliation: the final codebook (2026-12-03)

Four codebook texts existed in the repository. This note records how they were combined into **one final codebook, version 2.0**, what it changes compared with the pilot, and what to keep in mind because nothing here uses human labels. It describes what the codebook says, not whether it is right: only the human gold set can show which wording is more accurate.

## 1. The final codebook

**`annotation/codebook_system_prompt.md` is the one codebook** (version 2.0, fingerprint `afdadddac74cca81`). It is both the model's system prompt and the reference the human coders read: it holds the definitions, the decision rules and the worked examples. Genie's `codebook.md` (now `annotation/codebook_original_proposal.md`) now carries a status note saying its annotation sections are superseded.

| File | What it is | Status |
|---|---|---|
| `annotation/codebook_system_prompt.md` | **Version 2.0, the final codebook.** | **Use this.** |
| `annotation/codebook_pilot_v0.md` | Frozen copy of the prompt used in both pilots (fingerprint `d0bb1b05a480bc0e`). | Record. Use with `--prompt-file` to reproduce the pilots. |
| `annotation/codebook_v1_1.md` | Intermediate version: the pilot prompt plus Genie's v1.0 content, without the autorubric changes (fingerprint `05947f2021e54690`). | Record. Useful as a middle point when comparing versions. |
| `annotation/codebook_original_proposal.md` (formerly `codebook.md`; Genie, v1.0) | The codebook for the original proposal (Reddit and Bluesky, data variables, keyword preprocessing, procedure). | Kept for reference, with a status note; text unchanged. |
| `autorubric/improve_run1/codebook_system_prompt_autorubric_v2.md` (Chuyuan) | The machine-revised proposal that v2.0 is built from. | Left unchanged as the source. |

## 2. How version 2.0 was built

Chuyuan's revision was itself made from Genie's v1.0 (including `economic_competitiveness`, the Reddit rules and the examples), so it already contains everything that v1.1 took from v1.0. Version 2.0 is therefore **her revised text with three corrections**, and with all six of her meaning-changing proposals and her clarifications adopted:

1. **Examples recoded.** Her file kept the pilot's five examples, two of which contradicted her own rules (example 2 gave an on-topic comment `framing = unclear`; example 5 gave `[ai_link]` without `economic_competitiveness`). The examples are now ten, each recoded under the new rules, including one that shows a rebuttal counting as `favorable`, and the confidence values follow the new confidence rules (for example, a four-word reply that depends on its parent is `low`).
2. **Column names removed from the prompt.** Two definitions referred to the sheet columns `reason_grid_reliability` and `reason_other`; the model now sees the codes `grid_reliability` and `other`.
3. **A version line** at the top, so each label can be traced to a codebook version.

**What changed in meaning, compared with the pilot prompt** (the six items from the autorubric work, all adopted):

| # | Rule in version 2.0 | Effect |
|---|---|---|
| 1 | `stance = none` only for off-topic comments (and a bare link with a data-center title). Every on-topic or related-context comment is favorable, unfavorable or neutral_mixed. | `none` no longer means "no stance can be inferred" |
| 2 | `framing = unclear` only for off-topic comments. An on-topic comment with no identifiable scale gets `national_abstract` ("if unsure, choose the broader one"). | More `national_abstract`; affects any local-versus-national comparison |
| 3 | `awareness = none_apparent` only for off-topic comments or a bare reference, denial or link. Other on-topic comments default to `assumes_familiarity`. | Lower discrimination in this field |
| 4 | Rebutting a critic ("water doesn't disappear lol") is `favorable`, not a neutral correction. | Some `neutral_mixed` become `favorable` |
| 5 | `related_context` comments get `neutral_mixed` unless they evaluate data centers themselves. | Fixes the stance of related-context comments |
| 6 | `other` is a closed list: privacy, surveillance, e-waste, AI bubble or financial risk, military or security risk, wasteful design. | Narrows `other` |

**Clarifications adopted too:** a relevance test (any sentence that refers to a data center or the thread's project makes the comment `about_data_centers`), a stance test with examples for each side, checkable triggers for `confidence`, and "the comment's own words name the topic or a direct synonym" for reasons, with a clearer split between `energy_prices`, `grid_reliability` and `climate`. From Genie's v1.0 it also keeps the 13th reason `economic_competitiveness`, the rule that criticism of AI alone is not a data-center stance, and the `ai_link` versus `mentions_ai` distinction.

**Left out on purpose:** Bluesky rules, Genie's data-variable and keyword-preprocessing parts, her procedure (superseded by the planning document), and the free-text fields `reasons_other_text` and `coder_note` as schema fields (coders use the `notes` column).

## 3. What to keep in mind

- **Agreement is not accuracy.** On 120 fresh comments, two Haiku runs agreed on all four core fields 58% of the time with v1.0 and 72% with the revised text (30 comments improved, 14 got worse). That measures consistency. A rule can make a model more consistent and less right, for example by forcing a default.
- **Parts of the revision did worse.** In Chuyuan's test, agreement on `confidence` fell from 78% to 59% and on `stance` from 87% to 80%. Her README says the `confidence` rewrite "needs a second look".
- **The label distribution shifts.** In her first confirmation run (120 comments): `national_abstract` 35 to 55, `assumes_familiarity` 44 to 67, stance `none` 45 to 33, `about_data_centers` 67 to 79. These shifts would carry into the analysis. The defaults in items 1 to 3 are choices about what the labels mean, so the final report should state them.
- **Her test used a different calling format** from the production pipeline (one criterion at a time, no schema), so her agreement levels are not comparable with the pilot's 84.8%. The direction may carry over; the levels do not.
- **The pilots no longer apply.** Both pilots (Haiku and MiMo) ran on the old prompt. Their agreement figures describe version 0, not 2.0. The scripts warn when a run's codebook differs from the pilot's.

## 4. Consequences for the project

- **Schema and scripts:** `annotation/annotation_schema.json` has 13 reasons; scripts 06, 07 and 08 carry the same list, and the Python scripts read it from the schema. The merge script now also flags an on-topic comment coded `stance = none` or `framing = unclear` (a violation of the new rules, except for a bare link).
- **The gold-set sheets have been rebuilt** (13 reason columns; the same 400 comments and split as before, now divided between the three coders instead of being coded by everyone). The coding instructions describe the version 2.0 rules.
- **Cost:** the final prompt is about 2.5 times longer than the pilot's (17,694 against 7,060 characters). With the same cache behavior as the pilot, that is roughly 7,700 cached tokens instead of 3,063 for Haiku (an estimate from the character ratio), which adds about \$2 to a full corpus run (about \$6 instead of \$4) and about \$4 to the whole plan (about \$12.5 instead of \$8.5). Output length may also change. MiMo's compact tokenizer makes its increase smaller.
- **Re-run the pilots on version 2.0** (about \$0.03 for Haiku in batch, a few cents for MiMo), for example:

  ```bash
  python3 scripts/09_run_batches.py build --run-dir data/runs/pilot_v20_r1 --input data/pilot/pilot_sample.csv --no-eligible-filter
  python3 scripts/09_run_batches.py build --run-dir data/runs/pilot_v20_r2 --input data/pilot/pilot_sample.csv --no-eligible-filter
  ```

  then `submit`, `status --wait`, `fetch` and `export` for each, and `python3 scripts/10_compare_runs.py data/runs/pilot_v20_r1 data/runs/pilot_v20_r2`. This gives a new run-to-run baseline to put next to the pilot's 84.8%. To run an older version the same way, add `--prompt-file annotation/codebook_pilot_v0.md` (or `codebook_v1_1.md`).

## 5. What the team should be told

Version 2.0 adopts all of Chuyuan's proposals at once, including six that change what categories mean, so the team should be told that this was decided rather than debated. The plan keeps the safeguard that makes this reversible: the older versions are preserved, and the human gold set will compare version 0, 1.1 and 2.0 against human labels on the dev comments. If the gold set shows that a default (for example `framing = national_abstract` for unsure cases) is wrong more often than it helps, the wording can be changed and the pilots re-run for a few cents.
