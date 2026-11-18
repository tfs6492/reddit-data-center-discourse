# Messy Data and Machine Learning Project Proposal (Revised)

**Team:** Thomas Szymanski, Chuyuan Ma, and Genie Kwak

> **What changed in this revision.** Following instructor feedback, we (1) kept the research questions at the center and added basic questions about awareness and volume of discussion, (2) replaced the keyword and word-cloud questions with questions answered by programmatically coding the text with LLMs, (3) committed to official APIs and public data archives instead of HTML scraping, and replaced the fixed 10,000-item samples with "collect everything that matches," and (4) reframed the models as tools for answering the questions rather than as objects to compare.

------------------------------------------------------------------------

## Research Questions

Our central question is: **how have members of online communities, specifically Reddit and Bluesky, perceived data centers from 2020 to the present?** Data centers moved from a niche infrastructure topic to a public issue over this period, driven by the AI boom, local fights over new facilities, and concerns about electricity and water. Online discussion lets us trace that shift as it happened.

We break the central question into four groups of sub-questions.

**1. Awareness and volume: is the public talking about data centers at all?**

- How much are people talking about data centers, and how has that volume changed month to month since 2020? Does discussion spike around identifiable events (for example, the release of ChatGPT in late 2022, major facility announcements, or utility rate disputes)?
- How familiar does the public appear to be with the concept? We will measure this through signals such as posts asking what a data center is, posts that explain the concept to others, and whether discussion spreads from technical communities (e.g., sysadmin and hardware subreddits) into general-interest, political, and local city or state communities.

**2. Attitudes and change over time**

- What is the overall stance toward data centers (favorable, unfavorable, neutral or mixed), and how has it changed, or not changed, over time?
- Do attitudes differ across platforms (Reddit vs. Bluesky) and across types of communities (technical, general-interest, local)?

**3. Reasons: why do people feel the way they do?**

- What reasons do people give for their views? Examples include energy use and electricity prices, water use, noise, land use, jobs and tax revenue, tax incentives for developers, climate impact, and the connection to AI.
- Which reasons are associated with favorable versus unfavorable attitudes, and how has the mix of reasons shifted over time (for example, from economic benefits toward resource concerns)?

**4. Framing and context**

- Is a data center discussed as a local issue (a facility near the speaker), or as an abstract or national one? Do people who discuss a nearby facility hold different views?
- How often are data centers discussed in connection with AI, and has that link changed how people talk about them?

These questions replace the original keyword questions (top ten keywords per year, keyword co-occurrence, and keywords linked to favorability). Rather than counting words, we will have an LLM read each post and code it for stance, reasons, and framing, which answers the underlying question of *what people are saying and why* more directly.

------------------------------------------------------------------------

## Data Sources

We will build a corpus of Reddit posts and comments and Bluesky posts that mention data centers, from 2020 to the present. We will collect data through official APIs and established public archives rather than scraping HTML. Both platforms' terms restrict automated scraping, and the APIs and archives are both more reliable and better documented.

**Reddit.** Reddit's official API returns only a limited window of recent results for any listing or search, so it cannot reach back to 2020 on its own. For historical coverage we will use the public Reddit data dumps derived from the former Pushshift archive (distributed through Academic Torrents, with per-subreddit and monthly files) or the Arctic Shift archive, which covers the full 2020-to-present period. We will use the official API (via PRAW) to fill in the most recent months if the archive lags. Our first task is to confirm which archive months are available and download a pilot month to check coverage.

**Bluesky.** Bluesky became publicly available only in early 2024 (it was invite-only from 2023), so Bluesky data will cover roughly 2023 onward rather than 2020. We will collect posts through the AT Protocol's post search endpoint using the official Python SDK (`atproto`), querying each keyword in date windows to page through all results. This is a limitation for the time-series questions, so Reddit will carry the 2020 to 2023 trend, and Bluesky will serve as a comparison platform for recent years.

**What we collect and how much.** Instead of a fixed sample of 10,000 items per platform, or comments from a couple of hand-picked popular threads, we will collect **every post and comment that matches our search terms** across the full period. Hand-picking threads would bias the sample toward whatever discussions were most visible, and a fixed cap would leave some years too thin to say anything about change over time. Our search terms will include "data center," "data centre," "datacenter," "server farm," and "hyperscale," plus related terms we find in a pilot read of the data. For Reddit we will also keep the parent post of each matching comment for context.

The practical limits on collection are storage and processing time for the Reddit archives, API rate limits on Bluesky, and, most importantly, the cost of running LLMs over every document (see Planned Methods). We will report the final counts by platform and year. If the full corpus is too large to code affordably, we will code a large stratified random sample by month and platform, so that every period is represented, and we will state the sample size and the reasoning in the report.

**The messy data problem.** The raw keyword matches will be noisy, which is a core part of the project:

- **Relevance:** many matches will be off-topic or only incidental (job postings, technical troubleshooting, product ads, "data center" used in an unrelated sense). We will use an LLM pass to label relevance, not just keyword matching.
- **Duplicates and bots:** cross-posts, reposts, quoted text, and bot or AutoModerator comments.
- **Missing and deleted content:** `[deleted]` and `[removed]` comments, missing authors, edited text.
- **Format differences:** the two platforms have different schemas, timestamps, and length limits, and some posts will not be in English.
- **Changing base rates:** both platforms' total activity changes over time (Bluesky grew from almost nothing), so raw counts of mentions are misleading. We will normalize volume by overall activity where we can measure it, for example matching comments as a share of all comments in the same subreddits and months.

We will clean the combined dataset in R with the Tidyverse (`dplyr`, `stringr`, `lubridate`).

------------------------------------------------------------------------

## Planned Methods

Our methods center on using LLMs programmatically to read and code the text. The models are a means to answer the research questions, so the report will focus on what the coded data shows, with model fitting and evaluation covered carefully but briefly.

**Step 1: Collection and cleaning.** Collect data as described above (Python for API and archive access), then clean and harmonize it in R: deduplication, removing bots and deleted content, standardizing timestamps and fields across platforms, and filtering by language.

**Step 2: Codebook and human-labeled gold set.** We will write a codebook that maps directly onto our research questions. Each document will be coded for:

- relevance (is it actually about data centers?)
- awareness signals (asks what a data center is, explains the concept, or assumes familiarity)
- stance toward data centers (favorable, unfavorable, neutral or mixed)
- reasons given (multi-label: energy and electricity prices, water, noise, land use, jobs and taxes, incentives, climate, AI, other)
- framing (local facility vs. abstract or national) and whether AI is mentioned

All three team members will independently hand-code a stratified sample of several hundred documents. We will measure inter-annotator agreement (e.g., Krippendorff's alpha), resolve disagreements, and use the result as our gold-standard set.

**Step 3: LLM coding.** We will prompt a pretrained LLM (hosted or local) with the codebook to produce structured labels for each document, with output returned as JSON for reliable parsing. We will refine the prompt on part of the gold set and report its accuracy against the held-out part.

**Step 4: Fine-tuning our own model.** Running a large hosted LLM over the full corpus may be too expensive or slow. To cover the whole dataset and satisfy the machine learning component, we will fine-tune a smaller open model (for example, a 7 to 8 billion parameter open-weight model with LoRA, or a smaller encoder model such as RoBERTa) on labels produced by the large LLM, checked against our human-coded set. We will evaluate the fine-tuned model on the held-out human-coded data and compare it with the large prompted LLM. If it performs comparably, we will use it to code the full corpus. This replaces our original plan to train and compare an RNN and a random forest. Simple baselines, such as a logistic regression on text features, may appear as a reference point, but comparing model architectures is not a goal of the project.

**Step 5: Answering the research questions.** With every document coded, we will:

- plot monthly volume of discussion, raw and normalized, and mark major events, testing for shifts with change-point detection or interrupted time-series models
- track the share of awareness signals over time and the spread of discussion across community types
- estimate stance over time by platform and community type, for example with a regression of stance on time, platform, and community, which gives uncertainty estimates
- tabulate which reasons are linked to favorable and unfavorable stances, and how that mix changes by year
- compare local and abstract framing, and AI-linked and non-AI discussion

We will propagate labeling error into our conclusions where possible, for example by checking that trends hold using only high-confidence labels, or by correcting estimated proportions using the model's error rates on the gold set.

**Evaluation.** We will report precision, recall, and F1 for each coded variable against the human gold set, along with inter-annotator agreement, in one compact section. The body of the report will focus on what the results tell us about how public perception of data centers has changed.

------------------------------------------------------------------------

## Feasibility Checks (first two weeks)

1. Download one month of the Reddit archive and confirm coverage, size, and fields.
2. Run Bluesky searches for each keyword over a single month and confirm we can page through all results.
3. Count matches per month for the pilot data to estimate total corpus size and LLM coding cost.
4. Draft the codebook and hand-code a first batch of 100 documents to test it.
