> *Archived: this was the repository README until 2026-12-14 (revised proposal plus status updates). The current README is in the project root; paths in the layout section below predate the reorganization.*


# Messy Data and Machine Learning Project Proposal (Revised)

**Team:** Thomas Szymanski, Chuyuan Ma, and Genie Kwak

> **What changed in this revision.** Following instructor feedback, we (1) kept the research questions at the center and added basic questions about awareness and volume of discussion, (2) replaced the keyword and word-cloud questions with questions answered by programmatically coding the text with LLMs, (3) committed to official APIs and public data archives instead of HTML scraping, and replaced the fixed 10,000-item samples with "collect everything that matches," and (4) reframed the models as tools for answering the questions rather than as objects to compare.

> **Update after data collection and the annotation pilot (November 2026).**
>
> - **Bluesky is dropped from the analysis.** The study uses Reddit only. There is no Reddit-versus-Bluesky comparison, and no Bluesky data is cleaned or coded.
> - **The Reddit corpus is thread-based.** We hold 92,218 comments from 342 threads about data centers in 93 subreddits (85,629 after cleaning), collected as every reply in each thread. It is not the keyword-matched archive described under Data Sources below, and it is heavily weighted to 2025 and 2026. See "Data as collected".
> - **The LLM coding model is Claude Haiku 5.5**, run through the Message Batches API with prompt caching. A 500-comment pilot returned valid structured output for every comment, and the full corpus is expected to cost about \$4 to code. *(That estimate used the pilot's effort `low`; the full run at the effort finally chosen, `medium`, cost \$14.44. See the December update.)*
> - **Volume over time (question 1) is open.** A thread-based sample cannot show how much people talk about data centers month to month; the team has to decide how to handle this question.
>
> Details, scripts, costs and the roadmap are in `../cleaning_and_annotation_plan.md`.

> **Update after annotation (December 2026).**
>
> - **Four LLMs have coded the full corpus** with the frozen codebook v2.2: Claude Haiku 5.5, Xiaomi MiMo, Meta Muse Ember 1.1 and NVIDIA Nemotron Bolt E4B (run locally). The 400-comment human gold set is coded.
> - **Haiku, MiMo and Ember are equally accurate** against the 250 held-out human labels (stance about 0.78 to 0.79, relevance 0.85 to 0.88). **Bolt is clearly worse** (stance 0.65) and systematically biased, so it is not used for analysis labels.
> - **Agreement between models flags reliable labels** (when all three agree, they match the coders 83 to 92% of the time; when they split, about 50%), but a majority vote does not raise accuracy, because the models err on the same comments.
> - **The rise in unfavorable stance in 2025–26 holds under every labeler**; some other results (a 2024 shift, how much discussion is local) depend on the labeler and must be corrected with the gold set.
> - **Coding the corpus cost about \$21 in API fees in total:** Haiku \$14.62 for every run (\$14.44 for the full corpus), MiMo about \$6.7, and Muse Ember nothing, because it ran in Meta's free window (about \$40 at list price). Bolt ran on our own GPU. Costs are in `../api_pricing_docs/API_pricing.md`.
> - **The corpus is 340 threads**, so the statistical models treat comments as nested in threads. Fine-tuning a small open model (Bolt) on the three models' labels is now the planned machine-learning component.

------------------------------------------------------------------------

## Research Questions

Our central question is: **how have members of online communities, specifically Reddit, perceived data centers from 2020 to the present?** Data centers moved from a niche infrastructure topic to a public issue over this period, driven by the AI boom, local fights over new facilities, and concerns about electricity and water. Online discussion lets us trace that shift as it happened.

We break the central question into four groups of sub-questions.

**1. Awareness and volume: is the public talking about data centers at all?**

- How much are people talking about data centers, and how has that volume changed month to month since 2020? Does discussion spike around identifiable events (for example, the release of ChatGPT in late 2022, major facility announcements, or utility rate disputes)? *(Open: our thread-based sample cannot measure this, so this question needs a different data source or a reframing.)*
- How familiar does the public appear to be with the concept? We will measure this through signals such as posts asking what a data center is, posts that explain the concept to others, and whether discussion spreads from technical communities (e.g., sysadmin and hardware subreddits) into general-interest, political, and local city or state communities.

**2. Attitudes and change over time**

- What is the overall stance toward data centers (favorable, unfavorable, neutral or mixed), and how has it changed, or not changed, over time?
- Do attitudes differ across types of communities (technical, general-interest, local, political)?

**3. Reasons: why do people feel the way they do?**

- What reasons do people give for their views? Examples include energy use and electricity prices, water use, noise, land use, jobs and tax revenue, tax incentives for developers, climate impact, and the connection to AI.
- Which reasons are associated with favorable versus unfavorable attitudes, and how has the mix of reasons shifted over time (for example, from economic benefits toward resource concerns)?

**4. Framing and context**

- Is a data center discussed as a local issue (a facility near the speaker), or as an abstract or national one? Do people who discuss a nearby facility hold different views?
- How often are data centers discussed in connection with AI, and has that link changed how people talk about them?

These questions replace the original keyword questions (top ten keywords per year, keyword co-occurrence, and keywords linked to favorability). Rather than counting words, we will have an LLM read each post and code it for stance, reasons, and framing, which answers the underlying question of *what people are saying and why* more directly.

------------------------------------------------------------------------

## Data Sources

We will build a corpus of Reddit comments about data centers, from 2020 to the present. Reddit's terms restrict automated scraping, and official APIs and established public archives are both more reliable and better documented than HTML scraping.

**Reddit.** Reddit's official API returns only a limited window of recent results for any listing or search, so it cannot reach back to 2020 on its own. For historical coverage we will use the public Reddit data dumps derived from the former Pushshift archive (distributed through Academic Torrents, with per-subreddit and monthly files) or the Arctic Shift archive, which covers the full 2020-to-present period. We will use the official API (via PRAW) to fill in the most recent months if the archive lags. Our first task is to confirm which archive months are available and download a pilot month to check coverage.

**Data as collected.** The corpus we have is thread-based. It holds 92,218 comments from 342 Reddit threads about data centers across 93 subreddits: threads in the US regional and city subreddits that discuss local facilities, plus a set of 55 user-supplied threads that were not screened by region. The data records how each row was captured (for example, public JSON and rendered public pages, in the `capture_provenance` column). This differs from the plan above in two ways, and the report has to say so:

- **Not every matching post and comment.** The original plan was to collect everything matching our search terms ("data center," "data centre," "datacenter," "server farm," "hyperscale") across the period. What we hold is every reply within selected threads. Only about 18% of cleaned comments mention a data-center term themselves, so relevance has to be labeled, not assumed.
- **Heavily recent.** About 90% of cleaned comments are from 2025 and 2026, against fewer than 1,000 a year for 2020 to 2022. Trend analysis will need weights or a stratified design, and there is no second platform to cover the early years.

The practical limit on coding the corpus is no longer cost. Coding every eligible comment (82,693 after cleaning) with Claude Haiku 5.5 cost \$14.44 at the chosen settings, so we coded the whole corpus rather than a sample.

**The messy data problem.** The raw keyword matches will be noisy, which is a core part of the project:

- **Relevance:** many matches will be off-topic or only incidental (job postings, technical troubleshooting, product ads, "data center" used in an unrelated sense). We will use an LLM pass to label relevance, not just keyword matching.
- **Duplicates and bots:** cross-posts, reposts, quoted text, and bot or AutoModerator comments.
- **Missing and deleted content:** `[deleted]` and `[removed]` comments, missing authors, edited text.
- **Format quirks:** Reddit Markdown and HTML entities, quoted text, links, edit times stored as Unix timestamps, and a few comments that are not in English.
- **Changing base rates:** Reddit activity changes over time and our threads are concentrated in 2025 and 2026, so raw counts are misleading. Any volume comparison would have to be normalized by overall activity, for example as a share of all comments in the same subreddits and months, which this thread-based data cannot provide.

The dataset is cleaned in R with the Tidyverse (`dplyr`, `stringr`, `lubridate`) in `scripts/01_clean_reddit.R`; the cleaning rules and counts are in the planning document.

------------------------------------------------------------------------

## Planned Methods

Our methods center on using LLMs programmatically to read and code the text. The models are a means to answer the research questions, so the report will focus on what the coded data shows, with model fitting and evaluation covered carefully but briefly.

**Step 1: Collection and cleaning.** *Done.* Data was collected as described under Data as collected, then cleaned and harmonized in R: deduplication, removing bots and deleted content, standardizing timestamps and fields, and filtering by language. Of 92,218 comments, 85,629 were kept.

**Step 2: Codebook and human-labeled gold set.** We will write a codebook that maps directly onto our research questions. Each document will be coded for:

- relevance (is it actually about data centers?)
- awareness signals (asks what a data center is, explains the concept, or assumes familiarity)
- stance toward data centers (favorable, unfavorable, neutral or mixed)
- reasons given (multi-label: energy and electricity prices, water, noise, land use, jobs and taxes, incentives, climate, AI, other)
- framing (local facility vs. abstract or national) and whether AI is mentioned

The team hand-codes a stratified sample of 400 comments, split between the three team members (about 133 comments each, no overlap) to keep the human effort to about 25 team hours. Each comment therefore has one human label, so inter-annotator agreement (Krippendorff's alpha) is measured only on a 30-comment practice round that all three code, unless a shared overlap is added. The result is our gold-standard set, split into 150 comments for prompt development and 250 held-out comments for evaluation.

**Step 3: LLM coding.** *Done.* We prompted Claude Haiku 5.5 with the codebook to produce structured labels for each comment, with output constrained to a JSON schema, through the Message Batches API with the codebook cached. The prompt and settings were tuned on the 150 development comments of the gold set and the codebook frozen (v2.2). The full corpus was then coded by Haiku and by three further models with the same codebook: Xiaomi MiMo, Meta Muse Ember 1.1 and NVIDIA Nemotron Bolt E4B (run locally on a GPU). On the 250 held-out comments, Haiku, MiMo and Ember are statistically level (stance accuracy 0.78 to 0.79); Bolt is significantly worse and biased toward local framing and neutral stance. Haiku, MiMo and Ember are the labelers of record; their agreement serves as a reliability flag, and their disagreement as a measure of how much our conclusions depend on the choice of model.

**Step 4: Fine-tuning our own model (recommended; to confirm with the instructor).** Cost is no longer the reason for this step: the hosted models coded the corpus for a few dollars. The reason is the instructor's suggestion that fine-tuning an LLM ourselves would satisfy the machine learning component, and the four-model comparison gives it a clear question. The small open model Nemotron Bolt E4B, given only the codebook, reaches 0.65 stance accuracy against about 0.78 for the hosted models. We will fine-tune it with LoRA on our own GPU, using as targets the soft labels of Haiku, MiMo and Ember (each comment's share of votes per category), and test whether it closes the gap. A RoBERTa or DeBERTa encoder trained on the same targets is a cheaper second model. All 400 human-coded comments are kept out of training and the training data is split by thread, so the evaluation on the 250 held-out comments is clean. The fine-tuned model's class probabilities can also feed the correction for labeling error in Step 5. This replaces our original plan to train and compare an RNN and a random forest. Simple baselines, such as a logistic regression on text features, may appear as a reference point, but comparing model architectures is not a goal of the project.

**Step 5: Answering the research questions.** With every document coded, we will:

- plot monthly volume of discussion, raw and normalized, and mark major events, testing for shifts with change-point detection or interrupted time-series models *(open: depends on how we resolve question 1; the thread-based sample cannot support this as it stands)*
- track the share of awareness signals over time and the spread of discussion across community types
- estimate stance over time by community type with a regression of stance on time, community type and framing. Comments are nested in 340 threads (only 42 before 2024), so the models include thread random effects or thread-clustered standard errors
- tabulate which reasons are linked to favorable and unfavorable stances, and how that mix changes by year
- compare local and abstract framing, and AI-linked and non-AI discussion

We will propagate labeling error into our conclusions. Each main model is fitted once per labeler of record and the fits are combined so that the spread between labelers enters the uncertainty; where possible we correct estimates with the gold set (design-based supervised learning or prediction-powered inference) and correct reported proportions with each model's error rates on the gold set. Robustness checks use the comments on which all three labelers agree. Findings that change with the labeler, such as a shift in 2024, are reported as not robust.

**Evaluation.** We will report precision, recall, and F1 for each coded variable against the human gold set, for each of the four models, along with inter-annotator agreement on the practice round (the gold set itself has one coder per comment), in one compact section. The body of the report will focus on what the results tell us about how public perception of data centers has changed.

------------------------------------------------------------------------

## Feasibility Checks (status)

1.  **Reddit coverage, size and fields.** *Done.* The corpus is 92,218 comments from 342 threads; coverage by year and community is summarized in the planning document.
2.  **Bluesky searches.** *Dropped with Bluesky.*
3.  **Corpus size and LLM coding cost.** *Done.* 82,693 comments are eligible for coding. The pilot's estimate (about \$4 per full run) assumed effort `low`; at the chosen effort `medium` the Haiku full run cost \$14.44 and all Haiku runs together \$14.62. MiMo cost about \$6.7 and Muse Ember nothing (free window), about \$21 in API fees in all (`../api_pricing_docs/API_pricing.md`).
4.  **Codebook and hand-coded first batch.** *Done: codebook frozen as v2.2 (`annotation/codebook_system_prompt_v2_2.md`) and the 400-comment gold set coded and merged; the history below is kept as a record.* The final codebook (version 2.0, in `annotation/codebook_system_prompt.md`) combines the pilot prompt, Genie's `codebook.md` and Chuyuan's automated revision, and adds the `economic_competitiveness` reason (13 reasons). It changes what `none` and `unclear` mean, so both model pilots must be re-run on it before it is frozen; `planning-docs/codebook_reconciliation.md` explains the changes and the caveats. The gold-set sampler and coding sheets are built (13 reasons; the 400 comments are split between the coders, about 133 each).
5.  **Multi-model triangulation.** *Done.* MiMo, Muse Ember 1.1 and Nemotron Bolt E4B coded the full corpus next to Haiku. Two good models agree on all four core fields for 59% to 69% of comments, against 74% to 79% for a model with its own repeat run, so the choice of model matters and is carried into the uncertainty. Accuracy against the gold set and the effect on each research question are in the planning document (§7, step 4b).

------------------------------------------------------------------------

## Repository layout and how to run

```
README.md                          this proposal and project status
requirements.txt                   Python dependency (anthropic)
annotation/                        final codebook v2.0 (the model's system prompt), earlier versions, output schema, gold-set coding instructions
autorubric/                        automated codebook-improvement experiments (Chuyuan)
codebook.md                        full codebook for the original proposal (Genie)
scripts/                           numbered pipeline scripts (R and Python), see below
planning-docs/
  cleaning_and_annotation_plan.md  cleaning, annotation plan, costs, contingencies, decisions (start here)
  api_pricing_docs/                standardized API pricing docs for every vendor considered
  proposal/                        the original proposal and instructor feedback
data-augmentation/                 earlier Reddit thread-ranking material
data/                              NOT in the repository (git-ignored): raw/, clean/, pilot*/, gold/, runs/
```

**Data is not in the repository.** The raw Reddit CSVs are too large for GitHub (one is over 100 MB) and contain comment text, so `data/` and every `.csv` are git-ignored. Put the raw files in `data/raw/` (`selected_and_origin.csv`) and the pipeline recreates everything else. Share the raw data through the team's shared drive.

**API key.** The annotation scripts read `ANTHROPIC_API_KEY` from the environment or from a git-ignored `.env` file in the project root. Never commit it.

**Scripts** (run from the project root; R needs the `tidyverse`, Python needs `pip install -r requirements.txt`):

| Script | Purpose |
|---|---|
| `01_clean_reddit.R` | Clean the raw comments into `data/clean/` |
| `02_cost_estimate.R` | First cost calculator (superseded) |
| `03_cost_vendors.R`, `03_cost_haiku_plan.R`, `03_time_estimate_gold.R` | Measured run costs and price estimates for every vendor (regenerates `api_pricing_docs/`), the pre-pilot Haiku program estimate (outdated), and the human time for the gold set |
| `04_build_pilot_sample.R`, `05_pilot_batch.py` | Draw and run the 500-comment pilot batch |
| `06_build_gold_set.R`, `07_merge_gold.R`, `08_score_model.R` | Gold set: sample and coding sheets, merge and agreement, score the model |
| `09_run_batches.py` | Multi-batch annotation runs (full corpus, gold dev and test, replicates) |
| `10_compare_runs.py` | Run-to-run agreement between annotation runs |
| `11_run_mimo.py` | Xiaomi MiMo adapter (smoke test, batch or real-time runs, report) for triangulation against Haiku |
| `12_label_gold.py` | Terminal tool for coders: label your gold-set (or practice) comments one at a time, saving after each; `--review` and `--retest` modes for the self-audit |
| `15_run_muse_ember.py` | Meta Muse Ember 1.1 adapter (wraps `11_run_mimo.py`; real-time only, key `MODEL_API_KEY`). Free on Meta's Model API until 2026-12-15; usage in the script's header |
| `13_audit_sheet.py` | Rule-based self-audit of a finished coding sheet (no LLM): freeze the first pass, blind re-test, flag list, change log |

