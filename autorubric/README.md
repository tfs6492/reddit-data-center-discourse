# Autorubric experiments on the codebook

Uses [Autorubric](https://github.com/delip/autorubric) (`pip install autorubric`, tested with 1.7.0)
to check and improve the codebook. Run everything from the project root; the API key goes in
`ANTHROPIC_API_KEY` or the git-ignored `.env`.

## Results (run of 2026-12-02)

**Summary.** The revised codebook makes Haiku 5.5 label more *consistently*: on 120 fresh comments
that played no part in the revision, the share of comments where two independent Haiku runs give
identical labels on all four core fields (relevant, stance, framing, awareness) rose from
**58% to 72%** (30 comments improved, 14 got worse; exact McNemar test p ≈ 0.02). No human labels
were used anywhere, so this says nothing yet about *accuracy*.

### What was done

1. **Meta-rubric check.** Autorubric's in-context meta-rubric (Sonnet 5.5 as reviewer) scored
   codebook v1.0 at 0.27 and flagged 15 issues (`rubric_v1_meta.html`). The useful ones:
   `neutral_mixed` vs `none` overlap, local vs regional framing, `assumes_familiarity` vs
   `none_apparent`, `energy_prices` vs `grid_reliability`, the undefined "clearly implies", and a
   subjective `confidence` scale. Complaints that only apply to scoring rubrics (weights, number of
   criteria, no negative criteria) were filtered out of the loop.
2. **Improvement loop** (`improve_codebook.py`). 120 stratified comments (`val_sample.csv`; pilot and
   gold *test* excluded). Each round: Haiku labels them twice, Sonnet rewrites the decision rules and
   category definitions from the meta-rubric issues and the comments the two runs disagreed on.
   Field names and category codes are frozen. Sonnet only sees disagreements from half of the
   comments; a revision is kept only if agreement on the other half does not drop.
3. **Confirmation** on 120 new comments (`confirm_sample.csv`): v1.0 and the best revision, each run
   twice by Haiku (`confirm/`).

### Numbers

Loop (check half, 60 comments, all four core fields identical):

| Round | All 4 identical | relevant | stance | framing | awareness | |
|---|---|---|---|---|---|---|
| 0 (v1.0) | 53% | 93% | 78% | 83% | 75% | start |
| 1 | 57% | 82% | 83% | 80% | 80% | kept |
| 2 | **70%** | 92% | 85% | 83% | 92% | kept, best |
| 3 | 67% | 95% | 90% | 83% | 85% | rejected |

Confirmation (120 fresh comments, agreement between two Haiku runs):

| Field | v1.0 | Revised |
|---|---|---|
| relevant | 92.5% | 95.0% |
| stance | **86.7%** | **80.0%** |
| framing | 81.7% | 90.0% |
| awareness | 81.7% | 89.2% |
| confidence | 77.5% | 59.2% |
| All 4 core identical | 58.3% | 71.7% |

The disagreements moved. With v1.0 the most common flips were awareness `none_apparent` /
`assumes_familiarity` (19) and framing `national_abstract` / `unclear` (13). With the revision these
mostly disappear, and the main stance flip becomes `neutral_mixed` / `unfavorable` (11), because the
new rule says a one-sided signal, however mild, decides the side.

The label distribution also shifts (first confirmation run, 120 comments): framing
`national_abstract` 35 → 55, awareness `assumes_familiarity` 44 → 67, stance `none` 45 → 33,
relevant `about_data_centers` 67 → 79. These shifts would carry into the analysis.

### Proposed changes: adopt directly (clarify boundaries, same meaning)

- **Relevance test:** `about_data_centers` if any sentence refers to a data center, the thread's
  project or its hardware (pronouns count when they point to the project), or confirms, denies or
  corrects a claim about it; only otherwise consider `related_context`.
- **Stance test:** look for an evaluative word or claim about data centers or their effects, with
  examples for each side; judging only a connected topic (nuclear cost, a company's finances) is
  `neutral_mixed`; "I was for them until this" is not favorable.
- **Rhetorical questions** take the stance they imply.
- **Reasons:** "clearly implies" becomes "the comment's own words name the topic or a direct
  synonym"; clear split between `energy_prices` (prices, bills, who pays) and `grid_reliability`
  (demand, capacity, plants, outages), and between `climate` and `grid_reliability`. An AI bubble
  goes to `other`, not `ai_link`.
- **Confidence:** checkable low-triggers (non-English, bare link, emoji, bot text, under 6 words and
  dependent on the parent, ambiguous sarcasm); medium only when the tie-break rule was used. Note
  that confidence agreement *fell* (78% → 59%), so this one needs a second look.

### Proposed changes: the group should decide (they change what a category means)

1. `stance = none` only for off-topic comments (and bare links); every on-topic or related comment
   must be favorable, unfavorable or neutral_mixed. In v1.0, `none` also meant "no stance can be
   inferred".
2. `framing = unclear` only for off-topic comments; an on-topic comment with no identifiable scale
   defaults to `national_abstract`, and "if unsure, choose the broader scale". This drives the rise
   in `national_abstract` and affects any local-vs-national comparison.
3. `awareness = none_apparent` only for off-topic comments or a bare reference/denial/link; other
   on-topic comments default to `assumes_familiarity`, which lowers the field's discrimination.
4. Rebutting a critic ("water doesn't disappear lol") counts as `favorable`, not a neutral factual
   correction.
5. `related_context` comments get stance `neutral_mixed` unless they evaluate data centers themselves.
6. `reason_other` becomes a closed list (privacy, surveillance, e-waste, AI bubble or financial
   risk, military/security risk, wasteful design).

The full revised codebook is `improve_run1/rubric_best.json`; as a system prompt,
`improve_run1/codebook_system_prompt_autorubric_v2.md`. Diff it against `rubric_v1.json`.

### Limits

- **Consistency is not accuracy.** Two runs that make the same mistake agree. Only the human gold set
  can tell which version is right.
- **Autorubric's call format differs from our pipeline.** Production makes one schema-constrained
  JSON call per comment (pilot run-to-run agreement 84.8%); here each field is a rubric criterion
  without the schema, so the baseline is lower (58%), a few rows failed to parse (1–8 per run), and
  the off-topic cascade was sometimes violated. The direction should carry over; the levels are not
  comparable to the pilot.
- **The meta-rubric score is noisy:** the same v1.0 scored 0.27 and 0.16 on two reviews, so it was
  used to find issues, never to accept a revision.
- **Small samples:** 60 or 120 comments per comparison, one pair of runs each. The 58% → 72%
  difference is significant, but its size is uncertain by roughly ±10 points.
- The revised guidelines are about 2.4× longer (≈2,500 → 6,200 characters); with prompt caching the
  cost impact is small.

### Next steps

1. Group review of the six meaning-changing items above.
2. Write the accepted changes into `annotation/codebook_original_proposal.md` and `annotation/codebook_system_prompt.md`, and add
   `economic_competitiveness` to `annotation/annotation_schema.json`.
3. Run the new prompt twice on the 500 pilot comments with the real pipeline
   (`scripts/09_run_batches.py`, Batches API) and compare with the pilot's 84.8% agreement.
4. Human gold set as planned (all 400, ~55 team hours, or at least the 150 dev comments) to compare
   the two versions on accuracy.

### Note on the data

`data/pilot/pilot_sample.csv` and `data/gold/` were regenerated by re-running `scripts/04` and
`scripts/06` (same seeds) on the uploaded `reddit_comments_clean.csv`; see `data/REGENERATED.md`.

## Files

| File | What it is |
|---|---|
| `build_rubric_v0.py` → `rubric_v0.json` | The current model prompt (`annotation/codebook_system_prompt.md`) as an Autorubric rubric |
| `build_rubric_v1.py` → `rubric_v1.json` | `annotation/codebook_original_proposal.md` v1.0 (newer: adds `economic_competitiveness` and rules 6–12; Bluesky rule left out) |
| `worked_examples_reddit.csv` | The 11 Reddit worked examples from `annotation/codebook_original_proposal.md` §5, as few-shot examples |
| `run_autorubric.py` | `meta` (meta-rubric check, no data), `grade` (code pilot comments, optional few-shot), `pilot` (export old pilot labels), `agree` (agreement between label files) |
| `make_val_sample.py` → `val_sample.csv` | 120 validation comments, stratified by period × community group × mentions_dc; excludes the pilot and the gold test split |
| `improve_codebook.py` | Improvement loop that rewrites category definitions and decision rules (Autorubric's own `improve_rubric()` cannot: it never edits guidelines and drops multi-choice options) |
| `rubric_v1_meta.html`, `rubric_v1_meta.json` | Meta-rubric review of v1.0 |
| `improve_run1/` | The loop's output: `rubric_iterNN.json`, `rubric_best.json`, `log.json`, every label, and `codebook_system_prompt_autorubric_v2.md` |
| `confirm_sample.csv`, `confirm/` | Confirmation sample and the four confirmation runs |
| `rubric_to_prompt.py` | Turns the best rubric back into a system prompt for `scripts/09_run_batches.py --prompt-file` |

How the rubric maps the codebook: each single-choice field is a nominal multi-choice criterion
whose option labels are `code: definition`; `mentions_ai` and each reason are yes/no criteria;
the general instructions and decision rules are the rubric's `guidelines`. Weights and option
values are unused (we never use the aggregate score).

Limits: agreement between judges or runs measures reliability, not accuracy. Few-shot and
Autorubric's `held_out` strategy need human labels to mean anything; the worked examples are
hand-written and barely touch the pilot's fuzzy boundaries.

## How to run

```bash
python -m venv .venv-ar && source .venv-ar/bin/activate
pip install "autorubric==1.7.0" jinja2
# ANTHROPIC_API_KEY in .env at the project root

# 1. meta-rubric check only (no data, a few cents)
python autorubric/run_autorubric.py meta --rubric autorubric/rubric_v1.json

# 2. the improvement loop: 120 comments, Haiku twice per iteration, Sonnet as reviewer and reviser
python autorubric/improve_codebook.py --rubric autorubric/rubric_v1.json --n 120 \
    --iterations 3 --out autorubric/improve_run1
#    cross-model instead of run-to-run:
#    --judges anthropic/claude-haiku-5-5 anthropic/claude-sonnet-5-5

# 3. back to a production prompt
python autorubric/rubric_to_prompt.py autorubric/improve_run1/rubric_best.json \
    annotation/codebook_system_prompt_v2.md
```

Outputs of step 2: `rubric_iterNN.json` (each version), `iterNN_judgeK/labels.csv` (every label),
`log.json` (meta score, agreement on the tune and check halves, most frequent flips, accepted or
not), `rubric_best.json`. Review the diff between `rubric_iter00.json` and `rubric_best.json`
as a team before adopting anything: the reviser may sharpen a boundary in a direction you
disagree with substantively, and agreement cannot tell.

`rubric_v1` adds `economic_competitiveness`; add it to `annotation/annotation_schema.json`
before a production run.
