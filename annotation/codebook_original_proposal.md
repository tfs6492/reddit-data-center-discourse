# Codebook: Online Perceptions of Data Centers (Reddit & Bluesky, 2020–present)

> **Status (2026-12-03): superseded for annotation.** The annotation rules in section 3 (Part B), section 4 and section 5 of this document were reconciled with the pilot prompt and the autorubric revision into the final codebook, **`annotation/codebook_system_prompt.md` (version 2.0)**. Use that file for coding. The Bluesky material, Part A (data variables) and Part C (keyword preprocessing) are kept here for reference only and are out of scope for the current analysis. See `planning-docs/codebook_reconciliation.md`. The text below is unchanged.

## 1. Purpose and scope

This codebook defines every variable in the project dataset and the rules for coding each one. Human coders and the LLM annotator apply the same rules, so their labels can be compared and used to train and evaluate the RNN and random forest.

**Unit of analysis.** One Reddit comment or one Bluesky post. Each unit is coded on its own, with its thread used only as context.

**Corpus.** About 10,000 Reddit comments from data-center posts with 100+ comments, and about 10,000 of the most-liked Bluesky posts matching data-center search terms, from 1 Jan 2020 to the end of collection.

**The codebook has three parts:**

- **Part A, data variables:** what the scrapers collect and what cleaning derives (section 2).
- **Part B, annotation variables:** what humans and the LLM code by hand (sections 3–5).
- **Part C, preprocessing rules:** how the text is prepared for keyword analysis (section 6).

**How the variables map to the research questions**

| Research question | Variables used |
| --- | --- |
| How do Reddit and Bluesky users perceive data centers? | `stance`, `reasons`, `framing`, `platform` |
| How did attitudes change over time? | `stance` by `year` / `year_month` |
| Top ten keywords per year | `text_clean`, `tokens`, `year` (Part C) |
| General discourse and why people feel that way | `stance` distribution, `reasons` |
| Keywords of more vs. less favorable users | `tokens` × `stance` |
| Which keywords occur together | `tokens` co-occurrence (Part C) |
| Supporting / control | `relevant`, `awareness`, `mentions_ai`, `confidence` |

## 2. Part A: Data variables

These are collected by the Python scrapers or derived in R during cleaning. They are never hand-coded. Use the same names and types on both platforms. Fields that only exist on one platform are `NA` on the other.

### 2.1 Collected fields

| Variable | Type | Description | Reddit source | Bluesky source |
| --- | --- | --- | --- | --- |
| `unit_id` | string | Project ID: platform prefix + native ID, e.g. `rd_k3x9a1`, `bs_3kq2...` | comment `id` | post `uri` (record key) |
| `platform` | factor | `reddit` or `bluesky` | constant | constant |
| `created_utc` | datetime (UTC) | When the unit was posted | `created_utc` | `createdAt` |
| `author_hash` | string | SHA-256 hash of the username. Raw usernames are not stored. | `author` | `handle` / `did` |
| `text_raw` | string | Unit text exactly as scraped | `body` | `record.text` |
| `thread_id` | string | ID of the Reddit post, or the root of the Bluesky thread | `link_id` | `reply.root` (else own ID) |
| `thread_title` | string | Reddit post title | post `title` | NA |
| `subreddit` | string | Subreddit name | `subreddit` | NA |
| `parent_id` | string | ID of the comment or post this replies to. NA if top-level. | `parent_id` | `reply.parent` |
| `parent_text` | string | Text of the parent, kept for coding context | lookup | lookup |
| `quoted_text` | string | Quoted text: Reddit `>` blocks, or the text of a Bluesky quote-post's embedded post | parsed from `body` | `embed.record` |
| `has_link` | logical | Unit contains a URL or link card | regex | `embed.external` |
| `score` | integer | Reddit score / Bluesky like count at scrape time | `score` | `likeCount` |
| `reply_count` | integer | Direct replies | computed | `replyCount` |
| `repost_count` | integer | Bluesky reposts | NA | `repostCount` |
| `depth` | integer | 0 = top-level comment or Bluesky root post | computed | computed |
| `search_term` | string | The query or post selection that produced the unit | post chosen | query string |
| `scraped_at` | datetime (UTC) | When the unit was collected | scraper | scraper |

### 2.2 Derived fields (created in R)

| Variable | Type | Rule |
| --- | --- | --- |
| `year` | integer | `year(created_utc)` |
| `year_month` | date | First day of the posting month, for time series |
| `text_clean` | string | `text_raw` after the Part C cleaning steps |
| `tokens` | list | Tokens of `text_clean` after Part C normalization |
| `n_words` | integer | Word count of `text_raw` |
| `lang` | factor | Detected language (e.g. `cld3`). Non-`en` is kept and flagged. |
| `is_deleted` | logical | Text is `[deleted]`, `[removed]` or empty |
| `is_bot` | logical | Author is AutoModerator, a known bot, or the text matches bot templates |
| `is_duplicate` | logical | Same `text_clean` as an earlier unit (keep the first one) |
| `in_sample` | logical | Selected for the annotation sample (section 7) |

**Exclusions before annotation:** `is_deleted`, `is_bot`, `is_duplicate` and units outside 2020-01-01 – end of collection. Keep these rows in the raw file, but filter them out of the analysis file.

## 3. Part B: Annotation variables

Coders label seven variables per unit. They code only what the unit's author expresses in **Comment / Post** text. Thread title, parent and quoted text are context, never the author's opinion.

**What the coder sees for each unit**

- **Thread:** Reddit post title, subreddit and month. On Bluesky, the root post of the thread if the unit is a reply, otherwise "standalone post" and the month.
- **Replying to:** the parent text (the post title for a top-level Reddit comment). NA for a standalone Bluesky post.
- **Quoted:** text quoted with `>` on Reddit, or the embedded post in a Bluesky quote-post.
- **Text:** the author's own words. This is what gets coded.

Use the context to interpret short or elliptical replies ("Good.", "Exactly", "Source?"). For example, "Good." under a post about a data center being cancelled supports the cancellation, so it is **unfavorable** toward data centers.

### 3.1 `relevant` (single choice)

Is the unit about data centers?

| Value | Definition | Include | Exclude |
| --- | --- | --- | --- |
| `about_data_centers` | The unit itself discusses data centers, server farms, hyperscale or AI campuses: their existence, siting, construction, operation, ownership or effects | Pronoun references ("they", "it", "this thing") when the thread makes the referent a data center | Passing use of "the cloud" with no facility meant |
| `related_context` | Sits in a data-center thread and discusses a closely connected issue (electricity prices, the grid, water, AI companies, tax breaks, zoning, local politics) in a way that bears on data centers, without naming them | "Our power bill went up 30% this year" under a data-center post | The same issue discussed with no link to data centers (e.g. a general argument about a governor) |
| `off_topic` | Does not engage with data centers or connected issues | Jokes, tangents, personal attacks, meta-talk about the subreddit, replies about something else in the thread | |

### 3.2 `stance` (single choice)

The author's attitude **toward data centers**, not toward the poster, the article, a politician or AI in general.

| Value | Definition | Typical cues |
| --- | --- | --- |
| `favorable` | Supports building or running data centers, or praises their benefits | "Build them", defends against critics, cites jobs or tax revenue approvingly |
| `unfavorable` | Opposes, criticises or worries about data centers or their effects. This includes supporting blocking, pausing, taxing or regulating them, and celebrating a cancellation. | "Not in my town", complaints about bills, water or noise, sarcasm about jobs |
| `neutral_mixed` | Describes, asks or informs, or gives a clearly balanced or conditional view with no lean | Factual corrections, questions, "fine if they pay their own power" |
| `none` | No stance can be inferred, or the unit is `off_topic` | |

**Sarcasm:** code the intended meaning. "Great, another job-creating warehouse with 12 employees" is `unfavorable`.

**AI vs. data centers:** criticism of AI alone ("AI art is theft") is not a data-center stance. Code `unfavorable` only if the author ties the criticism to the facilities ("burning a lake to make AI slop").

### 3.3 `reasons` (multi-label, may be empty)

Every reason the author gives or clearly implies, whatever the stance. Code `reasons` for a `neutral_mixed` or `favorable` unit too (e.g. a favorable unit citing `jobs`). Only code reasons present in the unit's text. Never infer them from the thread title.

| Code | Covers |
| --- | --- |
| `energy_prices` | Electricity demand, higher power bills for residents, who pays for power |
| `grid_reliability` | Outages, grid strain, capacity, new power plants or transmission lines, backup generators |
| `water` | Water use, cooling water, drought, aquifers, water bills |
| `noise` | Noise, light, heat or other nuisance to neighbours |
| `land_use` | Land, farmland, zoning, sprawl, closeness to homes, property values, appearance |
| `jobs` | Employment, wages, construction vs. permanent jobs |
| `taxes_revenue` | Local tax revenue, public budgets, schools, community benefit payments |
| `tax_incentives` | Subsidies, abatements, tax breaks, sweetheart deals for developers |
| `climate` | Emissions, fossil fuels, renewables, nuclear, wider environmental impact |
| `ai_link` | The reason is tied to AI, AI demand or the AI boom (e.g. "all for chatbots", "AI needs compute") |
| `corporate_power` | Big-tech power, lack of democratic say, secrecy, NDAs, shell companies |
| `economic_competitiveness` | National or regional competitiveness, "falling behind China", attracting industry |
| `other` | Any other substantive reason (e.g. privacy, surveillance, e-waste, an AI bubble). Note it in `reasons_other_text`. |

`ai_link` vs. `mentions_ai`: `mentions_ai` records whether AI is named at all. `ai_link` records whether AI is part of the author's *reason*. "Who cares, it's just storage for AI" is `mentions_ai = true` with an empty `reasons`.

### 3.4 `framing` (single choice)

The geographic scale the author talks about.

| Value | Definition |
| --- | --- |
| `local_specific_facility` | A particular facility or project, near the speaker or in a named place (including the project the thread is about) |
| `regional_state` | Data centers in a state, county, city or region in general ("Virginia's data center alley", "Arizona can't afford the water") |
| `national_abstract` | Data centers as a national or global phenomenon, an industry, or an idea |
| `unclear` | Scale cannot be determined, or the unit is `off_topic` |

Use the thread to resolve the referent. A reply about "this one" under a post about a named project is `local_specific_facility`.

### 3.5 `awareness` (single choice)

What the unit reveals about the author's familiarity with data centers.

| Value | Definition |
| --- | --- |
| `asks_what_dc_is` | Asks what a data center is or how it works, or shows clear confusion about the basics (e.g. thinks it is an office building full of workers) |
| `explains_concept` | Explains or teaches how data centers work (cooling, power, backup, what they store) |
| `assumes_familiarity` | Talks about data centers as a familiar thing without explaining |
| `none_apparent` | No signal either way, or `off_topic` |

A factual claim that is wrong is still `explains_concept` if it is offered as teaching. Accuracy is not coded.

### 3.6 `mentions_ai` (true / false)

`true` if the unit's own text mentions AI, machine learning, chatbots, LLMs, GPUs, "compute" for AI, or an AI company or product (OpenAI, ChatGPT, Anthropic, xAI, Gemini, Copilot…). Judge the text only, never the thread.

### 3.7 `confidence` (single choice)

| Value | Use when |
| --- | --- |
| `high` | The labels follow clearly from the text |
| `medium` | Reasonable coders could differ on one variable |
| `low` | Very short, ambiguous, sarcastic beyond reliable reading, depends on missing context, non-English, or bot-like |

### 3.8 Optional free-text fields

- `reasons_other_text`: a few words describing an `other` reason.
- `coder_note`: anything that should go to adjudication, under 30 words.

## 4. Decision rules and edge cases

Apply these rules in order. When two of them conflict, the lower number wins.

1. **Code only the author's text.** Parent, thread title and quoted text are context. A unit that only quotes an article with no comment of its own is coded as `neutral_mixed` at most. The quoted opinion is not the author's.
2. **Off-topic cascade.** If `relevant = off_topic`, set `stance = none`, `reasons = []`, `framing = unclear`, `awareness = none_apparent`. `mentions_ai` is still coded from the text.
3. **Do not default to `neutral_mixed`.** Use it only for truly balanced, conditional or purely informational units. A small lean is still a lean.
4. **Hostility is not a stance.** Profanity or insults tell you nothing until you know what they are aimed at. An insult aimed at another commenter is usually `off_topic`.
5. **Actors vs. facilities.** A unit that criticises the companies, politicians or utilities behind a project while accepting data centers in principle is `neutral_mixed`. Its reasons, e.g. `corporate_power` or `tax_incentives`, are still coded. If it also opposes the facility, code `unfavorable`.
6. **Conditional support.** "Build them, but make them pay for their own power" is `neutral_mixed` with `energy_prices`. "Build them" with the condition as an aside is `favorable`.
7. **Questions.** A neutral question ("How much water does one use?") is `neutral_mixed`. A leading or rhetorical question ("And who do you think pays for the new substation?") takes the stance it implies.
8. **Celebrating outcomes.** Approving a cancellation, a moratorium, a lawsuit or a rejected rezoning is `unfavorable`. Approving an approval or an opening is `favorable`.
9. **Mixed content.** If a unit has an off-topic part and an on-topic part, code the on-topic part.
10. **Low-information units.** Non-English text, a bare link, an emoji only, or bot-like text: code as well as you can and set `confidence = low`. A bare link with no text is `relevant = off_topic` unless the link title in `quoted_text` makes it about data centers, in which case use `stance = none`.
11. **Bluesky specifics.** Hashtags count as text (`#NoDataCenters` signals `unfavorable`). Treat a repost with no added text as not a unit; these are dropped during cleaning. A quote-post is coded on the author's added text only.
12. **Uncertainty.** When torn between two values, choose the one the text supports most directly, set `confidence = medium` and add a `coder_note`.

## 5. Worked examples

The first five examples come from the annotation prompt. The rest cover Bluesky and the edge cases in section 4. Columns: relevant (R), stance, reasons, framing, awareness, mentions_ai (AI), confidence (Conf).

| # | Context | Text | R | Stance | Reasons | Framing | Awareness | AI | Conf |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | Reddit: company buys land for data centers | "They better budget for a power plant next to the data center." | about | unfavorable | grid_reliability | local | assumes | F | medium |
| 2 | Reply to #1 | "Data centers always have backup power." | about | neutral_mixed | grid_reliability | unclear | explains | F | medium |
| 3 | Reddit: county approves project | "5 jobs on-site, the rest will be remote from other states. That's what they sold us for a billion in tax breaks." | about | unfavorable | jobs, tax_incentives | local | assumes | F | high |
| 4 | Reply to a joke about a cat | "Lol" | off_topic | none | — | unclear | none | F | high |
| 5 | Reddit: national AI build-out | "AI needs this stuff to run, and the alternative is falling behind China. Build them." | about | favorable | ai_link, economic_competitiveness | national | assumes | T | high |
| 6 | Reddit: data center project cancelled | "Good." | about | unfavorable | — | local | none | F | medium |
| 7 | Bluesky, standalone | "Georgia Power wants ratepayers to fund 10 GW of new gas plants so Meta and Google can run AI data centers. #gapol" | about | unfavorable | energy_prices, grid_reliability, climate, ai_link, corporate_power | regional | assumes | T | high |
| 8 | Bluesky, standalone | "Wait, what actually happens inside a data center? Is it just hard drives?" | about | neutral_mixed | — | national | asks | F | high |
| 9 | Reddit: town council vote | "I don't mind the data center, I mind the council signing an NDA and not telling anyone for a year." | about | neutral_mixed | corporate_power | local | assumes | F | high |
| 10 | Bluesky quote-post of an article praising tax revenue | "lol sure, and my water bill tripled" | about | unfavorable | water | unclear | assumes | F | medium |
| 11 | Reddit: data center thread | "Closed-loop cooling reuses the same water; the evaporative ones are the thirsty kind." | about | neutral_mixed | water | national | explains | F | high |
| 12 | Reddit: data center thread | "ChatGPT wrote my wedding speech lmao" | off_topic | none | — | unclear | none | T | high |
| 13 | Reddit: data center tax revenue post | "Our school district got $40M from the one off Route 50. Wish we had three more." | about | favorable | taxes_revenue | local | assumes | F | high |
| 14 | Reddit: data center thread | "Our electric bill went up 25% since last summer." | related_context | unfavorable | energy_prices | unclear | none | F | medium |

Short forms: about = `about_data_centers`, local = `local_specific_facility`, regional = `regional_state`, national = `national_abstract`, assumes = `assumes_familiarity`, explains = `explains_concept`, asks = `asks_what_dc_is`, none = `none_apparent`.

## 6. Part C: Text preprocessing for keyword analysis

Keywords are computed from text, not hand-coded. Run these steps in the order below, once, and reuse the output for the keyword, co-occurrence and model-feature analyses. Suggested R tools: `stringr`, `tidytext`, `textstem`.

1. **Strip markup.** Remove Reddit markdown, `>` quote blocks (already saved to `quoted_text`), HTML entities (`&amp;`), and zero-width characters.
2. **Replace, don't delete.** Swap URLs for `<url>`, user mentions (`u/name`, `@handle`) for `<user>`, and numbers for `<num>`. Keep hashtags as words, without the `#`.
3. **Lowercase** and normalise curly quotes and dashes.
4. **Normalise key phrases into single tokens**, so the term of interest is counted once:

   | Variants | Token |
   | --- | --- |
   | data center, data centre, datacenter, datacentre, data-center, DC (when it means a data center) | `data_center` |
   | hyperscale, hyperscaler(s) | `hyperscale` |
   | artificial intelligence, A.I., AI | `ai` |
   | power bill, electric bill, electricity bill, utility bill | `power_bill` |
   | tax break, tax abatement, tax incentive | `tax_break` |
   | server farm(s) | `server_farm` |

5. **Tokenise** into words with `unnest_tokens()`. Bigrams are built in a separate pass for the co-occurrence analysis.
6. **Remove stopwords:** the `tidytext` `stop_words` list plus a project list. The project list covers Reddit and Bluesky words (`lol`, `edit`, `deleted`, `removed`, `op`, `thread`, `<url>`, `<user>`, `<num>`) and search-term words that would dominate every year (`data_center`). Report keyword results with and without `data_center`.
7. **Lemmatise** with `textstem::lemmatize_words()`, so "building/builds/built" become `build`. Do not stem.
8. **Drop** tokens under 2 characters and tokens that appear fewer than 5 times in the whole corpus.

**Keyword definitions used in the analysis**

- *Top-ten keywords per year:* rank by TF-IDF with each `year` as a document, plus raw frequency. Report both.
- *Keywords by favourability:* log-odds ratio (e.g. `tidylo`) of tokens in `favorable` vs. `unfavorable` units.
- *Co-occurrence:* pairwise counts and phi correlation within a unit (`widyr::pairwise_cor`), keeping pairs that co-occur in at least 20 units.

## 7. Annotation procedure

Humans build a gold set, the LLM is checked against it, and only then does the LLM label the full corpus. The sample sizes below are proposals for the team to confirm.

1. **Pilot (50 units).** All three coders (Thomas, Chuyuan, Genie) code the same 50 units, then meet to discuss disagreements. Add any new rule to section 4 and log it in the changelog.
2. **Gold set (300 units).** Draw a stratified sample: 150 Reddit and 150 Bluesky units, spread across years. All three coders code it independently, blind to each other's labels.
3. **Reliability.** Compute Krippendorff's alpha per variable (nominal for single-choice variables, and per reason code for `reasons`). Target alpha ≥ 0.67 for every variable, and ≥ 0.80 for `stance` and `relevant`. Below target: revise the definitions, re-code a fresh 100 units, and check again.
4. **Adjudication.** Majority vote decides the final gold label. A three-way split is settled by discussion and recorded in `coder_note`.
5. **LLM validation.** Run the annotation prompt on the gold set with a fixed model version and temperature 0. Report accuracy, macro-F1 and Cohen's kappa against the gold labels per variable. Proceed only if LLM–gold agreement is close to human–human agreement.
6. **Full annotation.** The LLM labels the remaining units. Store `model_name`, `prompt_version` and `annotated_at` with every label.
7. **Spot-check.** A human re-codes a random 5% of LLM labels, oversampling `confidence = low`. Report the agreement.
8. **Model training.** Train the RNN and random forest on the labels from steps 4–6, using k-fold cross-validation. The gold set is held out as the final test set and is never used for training.

**Keep the codebook and prompt in sync.** Any change to this codebook bumps `prompt_version`, and the LLM prompt is regenerated from sections 3–5. Labels from different prompt versions are not mixed without re-validation.

## 8. Output schema and changelog

The LLM returns exactly this object, and human coding sheets use the same field names. Each label is joined back to the data on `unit_id`.

```json
{
  "type": "object",
  "additionalProperties": false,
  "required": ["unit_id", "relevant", "stance", "reasons", "framing", "awareness", "mentions_ai", "confidence"],
  "properties": {
    "unit_id":     {"type": "string"},
    "relevant":    {"enum": ["about_data_centers", "related_context", "off_topic"]},
    "stance":      {"enum": ["favorable", "unfavorable", "neutral_mixed", "none"]},
    "reasons": {
      "type": "array", "uniqueItems": true,
      "items": {"enum": ["energy_prices", "grid_reliability", "water", "noise", "land_use", "jobs",
                          "taxes_revenue", "tax_incentives", "climate", "ai_link", "corporate_power",
                          "economic_competitiveness", "other"]}
    },
    "reasons_other_text": {"type": ["string", "null"]},
    "framing":     {"enum": ["local_specific_facility", "regional_state", "national_abstract", "unclear"]},
    "awareness":   {"enum": ["asks_what_dc_is", "explains_concept", "assumes_familiarity", "none_apparent"]},
    "mentions_ai": {"type": "boolean"},
    "confidence":  {"enum": ["high", "medium", "low"]},
    "coder_note":  {"type": ["string", "null"]}
  }
}
```

**Changelog**

| Version | Date | Change |
| --- | --- | --- |
| v1.0 | 2026-11-29 | First full codebook, built from the draft LLM annotation prompt. Adds: Bluesky context and rules; Part A data variables; Part C preprocessing; the `economic_competitiveness` reason (example 5 recoded to include it); an explicit AI-vs-data-center stance rule; and rules 6–12 in section 4. |
