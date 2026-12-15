# Technical Appendix

Chuyuan Ma, Thomas Szymanski, Genie Kwak

> Markdown version of [`Technical_Appendix.pdf`](Technical_Appendix.pdf). The text, tables and figures are the same as in the PDF; footnotes are numbered as in the PDF.

## Introduction

Until recently, data centers were specialized infrastructure that most of the public paid little attention to. A data center is a facility that houses information technology infrastructure for building, running, and delivering applications and services.[^1] They run websites and cloud storage, and they increasingly provide the computing infrastructure for artificial intelligence (AI). As computing power demand for AI has grown, these facilities have grown in number, physical footprint, and electricity load. In the last few years, they have become an object of local and national political conflict.

Four developments point to why data centers became a public issue. First, their usage share of the nation’s electricity is fast-growing. Data centers consumed about 4.4% of total U.S. electricity in 2023.[^2] A more recent report from 2026 estimates that this could reach 11.8% by 2030.[^3] Second, data centers are one of the drivers of rising household power bills. The average residential price is expected to rise from 17.3 cents per kilowatt-hour in 2025 to 18.2 cents in 2026.[^4] For example, in Maryland, one estimate finds that due to the data center boom households pay between $168 to $216 more per year.[^5] Third, communities are pushing back. Between April and June 2025, one tracking group counted 20 proposed data center projects, worth $98 billion in 11 states, that were blocked or delayed by local opposition and state-level pushback.[^6] That is more than in the previous two years combined.[^7] Lastly, opposition has also reached the ballot box. In the 2026 midterms, voters in states sided against data centers in all 40 local measures on data centers but one. In one CNBC survey, 56% of voters said data centers were a crucial or major factor in how they voted for Congress.[^8]

Data centers do have their proponents, however. Supporters of data centers and big tech firms point to new jobs, national competitiveness in AI, and property tax revenue, and some companies are spending heavily to make that case.[^9] In late 2025, Meta spent $6.4 million on an ad campaign promoting its data centers as job creators and economic lifelines for local communities.[^10] On the other hand, critics are concerned with higher power bills, water use, noise pollution, lost farmland, and lack of transparency of deals between developers and local governments.[^11]

Therefore, our project seeks to measure how public discussion of data centers developed over this period and what reasons people give for their positions. We break this into four parts:

- *Familiarity:* Do people understand what a data center is? Has the conversation spread from technology communities into local, political, and general-interest ones?
- *Attitudes Over Time:* Are people mostly for data centers, against them, or undecided? Has this changed since 2020, and does it differ between types of communities?
- *Reasons:* Why do people feel the way they do? Which concerns and benefits come up most: power bills, water, noise, land use, jobs, tax revenue, tax breaks for developers, climate, or the link to AI? Which goes with support and which with opposition, and has the mix shifted over time?
- *Local vs. National:* Do people talk differently about a data center in their own community than about data centers in general? How often is AI part of the conversation?

Opinion polls can show whether people approve or disapprove of data centers, but they rarely show why, in people’s own words, or how those reasons changed as AI took off. We believe online discussion can fill that gap. On Reddit, residents of hundreds of U.S. cities and states discuss local issues in community forums, called subreddits, including specific data center proposals. National news, political, and technology subreddits regularly turn data center headlines into large, contentious threads. Some subreddits such as r/datacenter, are even devoted to the industry itself. The result is a large body of naturally occurring text, timestamped and tied to various communities, in which people state positions and reasons in their own words. These data have known limitations that we acknowledge throughout. Mainly, Reddit users are not a representative sample of the U.S. population, and our thread-based collection over-represents high-engagement discussions. We therefore treat our estimates as describing Reddit discourse, not public opinion in general.

Our corpus contains 92,735 Reddit comments from 342 discussion threads between 2020 and 2026. Instead of counting keywords, we treat coding as a supervised measurement task. We wrote a codebook that maps each research question to one or more variables. We then prompt a large language model (LLM) to code every comment. Because LLM labels are imperfect and their accuracy varies by task, we validate them against a human-coded gold set. That set is split into a prompt-development portion and a held-out evaluation portion. To answer our research questions, we then compiled frequency tables and fit a Bayesian multi-level logistic regression, Bayesian multi-level logit regression, and a random forest.

## Literature Review

Survey research on data centers is recently growing and pointing to opposition. According to the Pew Research Center’s survey on the topic, fielded in January 2026 with 8,512 adults, three-quarters of Americans have heard about data centers and were more likely to see benefits than harms for local jobs and tax revenue.[^12] By their July to August 2026 wave, the shares of Americans who say data centers are mostly bad for local jobs (from 15% to 24%) and local tax revenue (from 12% to 21%) had each risen by 9 points.[^13] Separately, in a March 2026 survey conducted by Gallup, 7 in 10 Americans oppose constructing data centers for AI in their local area, including nearly half, who are strongly opposed. That is higher than the 53% of Americans who oppose building a nuclear energy plant in their area.[^14] The University of Virginia’s National Security Institute reported that based on a survey of around 3,200 adults showed that 2 in 3 Americans oppose a data center being built in their local area, and this opinion holds across party lines and age groups.[^15]

The closest prior work is Koyama, Chen and Saxena (2026), who analyze 798 Reddit posts and 102,328 comments about data centers, collected by platform-wide keyword search.[^16] They compared four open-source LLMs (DeepSeek v3.1, DeepSeek R1, Llama 4, and Llama 3) against 300 human-labeled posts and used the best performer, DeepSeek v3.1, to classify the stance of each post. They found that opposing posts outnumbered supporting posts 2.6 to 1, attracted 8.5 times as many comments, and grew faster over an 86-week window. Topic modeling of opposing posts identified four argument clusters: resource consumption and scarcity, contested siting processes and secrecy, political opposition to data centers, and political and corporate accountability. Our study complements theirs in three different ways. First, we code stance at the comment level, whereas they classify only posts and group each comment under the stance of the post that started its thread, which the authors acknowledge reduces diverse comment threads to a single position. Second, we measure reasons with a fixed multi-label scheme applied to every comment, rather than identifying reasons by clustering a subset of opposing posts. Third, we add variables for geographic framing and awareness, and our sample is also built from local city and state subreddits where specific facilities are debated.

Reddit is widely used by researchers as it provides them with a qualitatively and quantitatively more expansive dataset. Proferes et al. (2021) reviewed 727 research studies that used Reddit data published between 2010 and 2020.[^17] Reddit has many of the features that once made Twitter a common choice for social science research: public posts, accessible data, and users who react to events as they happen. It also has two further advantages. Its topic-based communities called subreddits make relevant discussions easier to find, and it has no strict length limit, so posts and comments tend to be longer and more detailed. However, the study cautioned that researchers need to consider the impact of Reddit's algorithms, affordances, and generalizability of the scientific knowledge produced using Reddit data.

Using LLMs to label text has become a standard alternative to crowd coding and dictionary methods. Gilardi, Alizadeh, and Kubli (2023) found that zero-shot ChatGPT was more accurate than crowd workers on relevance, stance, and frame detection tasks they tested, which are similar tasks as ours.[^18] Furthermore, Törnberg (2024) found that LLMs outperformed both expert coders and supervised classifiers when labeling political social media posts.[^19] A study by Rathje et al. (2024) found that GPT substantially outperformed dictionary-based methods at detecting psychological constructs in text.[^20] Performance varies widely, however. Ziems et al. (2024) found that LLMs did not surpass the best fine-tuned models on classification, but can still achieve adequate levels of agreement with humans.[^21] Across 113 annotation tasks, Egami et al. (forthcoming) report F1 scores ranging from about 20% to above 95%.[^22] Pangakis and Wolken (2025) find that LLM performance varies across tasks and stress the importance of automated annotation being grounded in human-generated validation labels.[^23] Accurate labels are also not enough on their own. Egami et al. (forthcoming) show that treating LLM labels as error-free biases downstream regressions even at 90-95% accuracy, and that conclusions can change depending on which model is used.[^24] Carlson and Burbano (2026) likewise find that reasonable choices of model and prompt can substantially change downstream estimates, and that higher labeling accuracy does not guarantee a more accurate estimate. In their study, one configuration with 87.6% accuracy produced a negative point estimate for a relationship the authors expected to be positive. They recommend testing several models and reporting the range of results.[^25] Our project design follows these findings: we validate labels against a hand-coded gold set, and we label the full corpus with three models from different providers so that our conclusions do not rest on any single model.

## Data and Data Processing Description

Having secured and processed the web-scraped data, the next stage of the study was to label the comments. Raw text cannot serve as input to the statistical models we sought to fit in line with our research questions. However, given the volume of the data, we decided to use LLMs for the annotation due to their scalability. We wrote a codebook to define fields for the LLMs to fill with their labels. Our codebook asks the researcher to label each comment on four main dimensions: whether it is relevant to data centers, the commenter's stance toward data centers (i.e., favorable, unfavorable, neutral or mixed, or none), the geographic scale of the discussion (i.e., a specific local facility or national data center), and how familiar the commenter appears to be with data centers.

| Variable | Label | Definition |
|---|---|---|
| Relevance (relevant) | about_data_centers | Refers to data centers, a specific facility or project, its hardware, or its owner’s plans, including replies that confirm, deny or correct a claim about the project. |
| | related_context | Within a data-center thread, discusses a connected issue (electricity prices, grid, water, power plants, tax breaks, zoning, local politics) without referring to any data center. |
| | off_topic | Does not engage with data centers or connected issues (unrelated jokes, tangents, personal attacks, meta-discussion). |
| Stance (stance) | favorable | Supports building or operating data centers, praises their benefits, or rebuts concerns raised about them. |
| | unfavorable | Opposes, criticizes or expresses worry about data centers or their effects, or supports blocking, pausing, taxing or regulating them. |
| | neutral_mixed | On-topic but without a one-sided evaluation: describes, reports, asks or informs, or contains signals on both sides. |
| | none | Off-topic comments only. |
| Reasons (reasons; multi-label, may be empty) | energy_prices | Electricity prices, power bills, rate increases, or who pays for power. |
| | grid_reliability | Outages, grid strain, electricity demand, supply capacity, new plants, transmission lines, or backup generators. |
| | water | Water use, cooling water, drought, aquifers, water quality, or water bills. |
| | noise | Noise, light, heat, or other nuisance to neighbors. |
| | land_use | Land, farmland, zoning, sprawl, proximity to homes, property values or rights, or appearance. |
| | jobs | Employment, wages, construction versus permanent jobs, or staffing levels. |
| | taxes_revenue | Local tax revenue, public budgets, schools, or community benefit payments. |
| | tax_incentives | Subsidies, abatements, tax breaks, or favorable deals for developers. |
| | climate | Emissions, fossil fuels, renewables, nuclear power, or wider environmental impact such as pollution. |
| | ai_link | Ties data centers to AI or the AI boom as their cause or purpose. |
| | corporate_power | Big-tech power, lack of democratic input, secrecy, NDAs, shell companies, or lobbying. |
| | economic_competitiveness | National or regional competitiveness, or attracting or losing industry and investment. |
| | other | Privacy, surveillance, e-waste, AI bubble or financial risk, security risk, or wasteful facility design. |
| Framing (framing) | local_specific_facility | A single facility or project, named in the comment or referred to as the thread’s project. |
| | regional_state | Data centers as a group within a state, county, city or region, or that jurisdiction’s policies, utilities or politics. |
| | national_abstract | Data centers as a national or global phenomenon, an industry or technology, or general claims with no place named. |
| | unclear | Off-topic comments only. |
| Awareness (awareness) | asks_what_dc_is | Asks what a data center is or how it works, or shows basic confusion about it. |
| | explains_concept | States a technical fact about how data centers work (cooling, power, hardware, staffing). |
| | assumes_familiarity | Offers opinions, reactions or practical discussion that treat data centers as familiar, without explaining them. |
| | none_apparent | Off-topic, or on-topic with only a bare reference, denial or link. |
| AI mention (mentions_ai) | true / false | True if the comment’s own text names AI, machine learning, chatbots, LLMs, GPUs, AI compute, or an AI company or product. |

## Methods

This task demanded that we make our codebook as robust as possible. First, we used Autorubric (version 1.7.0), an open-source Python package for scoring text against a set of written criteria with a language model. Autorubric also includes a "meta-rubric," a checklist that a model uses to review the criteria themselves and point out definitions that are vague or overlap. We had Claude Haiku 5.5 label the same sample of comments twice and measured how often the two runs agreed on all four main dimensions (relevance, stance, geographic scale, and familiarity). Claude Sonnet 5.5 then reviewed the disagreements and rewrote unclear definitions, and a revision was kept only if agreement improved on a held-out half of the sample. After three rounds, agreement on a separate test sample rose from 58% with the original codebook to 72%. The main change was that "none" or "unclear" labels are now reserved for off-topic comments.

Then, with this optimized codebook, we created a “gold set” from a subset of the comments by randomly sampling a subset of comments, manually labeling them, and then testing the LLMs’ agreement rate with our labels on the gold set. By determining what failure types drove any disagreement with the gold set labels, we would adjust the codebook and run the model again on the gold set. In line with this plan, we began by isolating 400 comments from the full corpus and labeling those comments ourselves in agreement with the codebook. Given time constraints, we could not opt for each team member labeling all 400 comments, which would have been the best-practice approach in anticipation of eventual inconsistencies between labels. Instead, we divided the gold set annotation task amongst ourselves into randomly sampled thirds.

Upon joining our labels for the gold set, we were confronted with difficulties relating to time constraints. Our automated auditing tooling detected a large number of codebook violations within each coder’s own sheet. Manually resolving these inconsistencies demanded more time and resources than we were prepared to allocate to this stage of the study. In recognition of this, we opted to have them resolved automatically by Claude Opus 5.5 inside a Claude Code session, with the agent providing full disclosure of its approach and decision-making. Opus changed 658 labels on 224 of the 400 gold set comments. It is worth acknowledging the methodological weakness of this approach: the gold set, used to score LLMs, was partially labeled by an LLM (granted, a much stronger model than those tested). We randomly split the gold set into a train set of 150 comments and a test set of 250 comments. Then, we executed trial runs of both Haiku and MiMo, tuning on the train set and measuring their performance on the test set. A Claude Code session helped automatically determine edge cases in the models’ initial passes and room for improvement in the codebook. One revision in the codebook was still insufficient to ensure better performance on the gold set, but by the second revision we saw some improvement. Both Haiku and MiMo achieved roughly the same performance of agreement with the partially Opus-corrected manual labels for the gold set. After finalizing the codebook, we employed three cloud-based LLMs and a locally installed open-source model to annotate the full corpus.

*Table 1. The four models used for full-corpus annotation.*

| Model | Released | Weights | Parameters (total/active) | Access |
|---|---|---|---|---|
| Claude Haiku 5.5 (Anthropic) | Oct. 2026 | Closed | Not disclosed | Anthropic Batch API |
| MiMo-V2.6-Flash (Xiaomi) | Sep. 2026 | Open | 309B/15B | Xiaomi MiMo Batch API |
| Muse Ember 1.1 | Dec. 2026 | Closed | Not disclosed | Meta Model API |
| NVIDIA Nemotron 3.5 Bolt E4B 4GB | Oct. 2026 | Open | 8B/4B | Local (llama.cpp) |

1. Claude Haiku 5.5 (Anthropic) is the cheapest and fastest model from the Claude 5.5 model family, designed for high-volume, cost-sensitive tasks.[^26]
2. MiMo-V2.6-Flash (Xiaomi) is the MiMo-V2.6 family’s sparse MoE model best suited for high-volume automation and cost-sensitive agent loops.[^27] [^28]
3. Muse Ember 1.1 (Meta) is the smallest and most efficient Muse model designed for repeatable coding and agentic tasks at scale.[^29]
4. Nemotron 3.5 Bolt E4B 4GB (NVIDIA), a fine-tune of Google’s Gemma4 E4B model, is an open small language model optimized for speed and intelligence per GB in conversational agents.[^30]

![Figure 1: radar chart of six domain capability indexes for Claude Haiku 5.5, Muse Ember 1.1 and MiMo-V2.6-Flash](figures/fig1_domain_capability.png)

*Figure 1. Domain capability indexes by cloud-based LLM at max reasoning/thinking. Serves to show the models’ comparability in terms of domain expertise, relevant to annotation tasks.*[^31]

![Figure 2: price and speed panels for Claude Haiku 5.5, Muse Ember 1.1 and MiMo-V2.6-Flash](figures/fig2_price_speed.png)

*Figure 2. Price and speed by cloud-based LLM at max reasoning/thinking.*

With thinking on for MiMo-V2.6-Flash and reasoning set to “medium” for Haiku 5.5, the full corpus annotation run cost just under $15 for Haiku 5.5 and $6.5 for MiMo-V2.6-Flash under Anthropic’s and Xiaomi MiMo’s Batch API (a cheaper inference service) access.[^32] [^33] Higher levels of reasoning for Haiku were not selected due to cost constraints. Muse Ember 1.1, which was released December 8, 2026 enjoyed a period of rate-limited free access on Muse Code and Meta Model API until December 15th, 2026. We used the model through the API during this period. We set Muse Ember 1.1 to “medium” reasoning in an effort to standardize the reasoning effort applied to each model. We installed and ran NVIDIA Nemotron Bolt E4B 4GB (BF16 quantization) on a NVIDIA RTX 4090 with 24GB VRAM.

## Results

We chose to approach answering the first research question on familiarity and breakdown of how the discussion on data centers on Reddit has shifted over time across types of subreddits by constructing frequency tables. We see a surge in the count of stance-bearing comments on data centers in the 2025-26 period. However, it cannot at this stage be determined to what extent this truly reflects more discussion on the topic of data centers and to what extent it reflects our scraping methodology. Using the “assumes familiarity” label as a proxy for the commenter’s own level of familiarity with data centers, we also find that familiarity rose over time across all measured types of subreddits in the pooled table. However, some cells are too small to be reliably analyzed. One cell, intended for comments expressing a stance on data centers scraped from political subreddits, is empty.

*Table 2. Mean count of stance-bearing comments across the three cloud-based LLMs, with the pooled share of comments labeled as assuming awareness. In brackets: lowest and highest share among the three.*

| Group | 2020-23 | 2024 | 2025-26 | All |
|---|---|---|---|---|
| general | 1,012 · 67.3% [60.8-71.0] | 858 · 75.1% [55.4-84.5] | 30,913 · 85.4% [75.9-90.4] | 32,783 · 84.5% [74.9-89.7] |
| local | 2,076 · 78.9% [71.5-82.9] | 1,796 · 81.6% [73.4-87.5] | 14,874 · 84.0% [74.4-88.8] | 18,746 · 83.2% [74.0-88.1] |
| political | 0 | 127 · 82.9% [63.8-92.8] | 1,222 · 89.1% [79.5-94.2] | 1,349 · 88.6% [78.2-94.0] |
| technical | 135 · 76.5% [69.7-80.8] | 7 · 76.2% [50.0-87.5] | 1,002 · 88.2% [81.1-91.8] | 1,144 · 86.7% [81.1-90.1] |
| All | 3,223 · 75.1% [68.6-78.9] | 2,788 · 79.6% [67.5-86.8] | 48,011 · 85.1% [75.6-90.1] | 54,022 · 84.2% [74.7-89.3] |

When considering the statistical models that best suited the structure of the annotated data and answering our second research question, we realized that the data presented a naturally nested problem. Comments are nested in threads, which are nested in subreddits. This motivated the use of a multi-level model, where we could implement random effects that reflected our research questions. We were also aware of the extremity of a number of threads and conscious of the effect that this could have on a multi-level model. Multi-level models typically assume random effects follow a normal distribution. For this reason, we investigated how to force a Student t-distribution (4 df) on the random effects in order to gain robustness against these outliers. This can be done through Bayesian hierarchical modeling: a Student’s t prior on random effects downweights extreme group-level deviations.

Finally, given the context of our research question, the outcome we aimed to predict was binary. Accordingly, we aimed to model the conditional probability of the outcome using logistic regression, which bounds predicted probabilities between 0 and 1 and provides interpretable effect estimates. This necessitated subsetting the model input to comments with valid labels assigned both a stance (favorable, unfavorable, or neutral/mixed) and a framing (local, regional, or national). Applying this subsetting approach to each of the three cloud-based LLM-annotated full corpus sets dropped a different number of comments, however. For instance, Haiku’s annotated set was reduced to ~51,000 comments, whereas MiMo’s was reduced to ~59,000 comments.

We agglomerated all the above facets into a Bayesian multi-level logistic regression that predicts the probability of a comment being unfavorable. The model has an intercept and seven fixed-effect coefficients from three categorical predictors: period, group, and framing. The random effects consisted of two grouping factors: subreddit and thread. Each has a random intercept and one random slope, and both use a Student t-distribution (4 df). We fit the model using Bayesian estimation in R. We fitted the model separately to each of the analytical samples pruned from Haiku’s, MiMo’s, and Ember’s annotations and pooled the fixed-effect coefficients and the predicted shares of favorable, unfavorable, and neutral/mixed comments from each model using Rubin’s rules.[^34] Under that framework, each LLM’s labels are treated as one imputation of the unobserved true stance. We also fit the model to Bolt’s subsetted annotations, but left it out of the pooling to avoid introducing bias resulting from Bolt’s deficiencies.

Observing both the separate and pooled results from this model confirmed that disagreement between LLM raters and the pooling construction heavily limited the number of coefficient estimates with reported 95% confidence intervals falling entirely above or below zero, an indicator of statistical significance. Nonetheless, two signals stayed robust to both model disagreement and pooling.

First, relative to comments with a national or abstract framing, comments regarding a local or specific facility were significantly more likely to be unfavorable toward data centers. This captures our intuition, given the aforementioned results of opinion polling on Americans’ views on the prospect of data center construction in their locality. However, it is also near certain that the effect is partially a labeling artifact. In our gold set testing, we found that all three cloud-based LLMs assigned the local framing label more often than we did. If the frequency of this label throughout the full corpus was indeed biased upward, this would translate into an overstated effect. However, we cannot reliably predict whether accounting for this bias would be sufficient to push the confidence interval on the pooled estimate to touch zero. All that being said, this coefficient estimate does serve as partial evidence towards answering the fourth research question: there is a signal toward variance in favorability that is explained by the geographic framing of comments.

Second, relative to the 2020-23 period, comments from the 2025-26 period were significantly more likely to be unfavorable toward data centers. We were not able to recover a statistically significant result with regards to community type from the pooled results, though it is worth noting that the individual, unpooled model results show that every model reported that technical subreddits were significantly less likely to be unfavorable toward data centers. Similarly, comments with a regional framing were predictive of higher odds of unfavorability under each individual model fit, though with a much lower magnitude estimated than for local/specific facility-framed comments. However, this did not carry over to the pooled results.

*Table 3. Separate Haiku, MiMo, Ember analytic sample-fit fixed effects coefficient estimates from the Bayesian multi-level logistic regression. 95% CIs reported for each coefficient estimate. Estimates with credible intervals falling entirely above or entirely below zero are bolded; column names bolded if all underlying rows meet this criterion.*

| LLM | 2024 (vs. 2020-23) | **2025-26 (vs. 2020-23)** | Local (vs. general) | Political (vs. general) | **Technical (vs. general)** | **Regional (vs. national/abstract)** | **Local (vs. national/abstract)** |
|---|---|---|---|---|---|---|---|
| Haiku | 0.13 [-0.15, 0.42] | **0.88 [0.64, 1.13]** | 0.23 [-0.00, 0.46] | -0.35 [-1.02, 0.37] | **-0.79 [-1.59, -0.10]** | **0.14 [0.08, 0.20]** | **0.61 [0.51, 0.70]** |
| MiMo | 0.18 [-0.14, 0.49] | **1.11 [0.85, 1.39]** | **0.29 [0.05, 0.55]** | -0.22 [-0.85, 0.51] | **-1.35 [-2.27, -0.56]** | **0.10 [0.04, 0.16]** | **0.51 [0.44, 0.59]** |
| Ember | 0.18 [-0.14, 0.51] | **1.14 [0.89, 1.43]** | 0.19 [-0.03, 0.44] | -0.44 [-1.07, 0.26] | **-1.26 [-2.24, -0.42]** | **0.18 [0.12, 0.25]** | **0.63 [0.54, 0.72]** |

*Table 4. Pooled (Haiku, MiMo, Ember; Rubin’s rules) fixed effects coefficient estimates from the Bayesian multi-level logistic regression. Estimates with confidence intervals falling entirely above or entirely below zero are bolded.*

| Predictor | Reference level | Coefficients | Pooled estimate [Rubin 95% CI], logit scale | Odds ratio [95% CI] |
|---|---|---|---|---|
| Period | 2020-2023 | 2024 | 0.16 [-0.16, 0.48] | 1.18 [0.86, 1.61] |
| | | 2025-2026 | **1.04 [0.51, 1.58]** | **2.84 [1.66, 4.86]** |
| Community group (subreddit type) | general | local | 0.24 [-0.03, 0.50] | 1.27 [0.97, 1.66] |
| | | political | -0.33 [-1.07, 0.40] | 0.72 [0.34, 1.49] |
| | | technical | -1.13 [-2.31, 0.05] | 0.32 [0.10, 1.05] |
| Geographic framing (comment-level label) | national/abstract | regional/state | 0.14 [-0.00, 0.28] | 1.15 [1.00, 1.33] |
| | | local/specific facility | **0.58 [0.35, 0.82]** | **1.79 [1.41, 2.27]** |

To investigate how attitudes have changed since 2020, which is a part of the second research question, we also leveraged this model to recover predictions for the share of stance-bearing comments that are unfavorable. We computed these figures separately using each of the three cloud-based LLM-annotated analytic samples and then pooled the results, again using Rubin’s rules, for each of the three measured periods (2020-2023, 2024, 2025-2026). In the pooled results, the model estimated that 22.5% of comments that take a stand on data centers in 2020-23 were unfavorable, 25.1% in 2024, and 44.8% in 2025-26. The pooled results do not allow us to definitively state that the recent increase in unfavorability toward data centers began already in 2024, since the confidence interval on that estimate does not fall entirely above zero. However, the confidence interval on the estimated increase in the share of unfavorable comments from 2020-23 to 2025-26 of 22.3 percentage points does fall entirely above zero. If we make the admittedly strong assumption that the early periods, which rest on 41 and 50 threads respectively, are reflective of attitudes in those periods, we would state that attitudes toward data centers substantially changed within the past two years.

*Table 5. Shares of stance-bearing comments that are unfavorable, as predicted by the Bayesian multi-level logistic regression fit separately to each cloud-based LLM-derived analytic sample, with 95% credible intervals reported.*

| Quantity | Haiku | MiMo | Ember |
|---|---|---|---|
| 2020-23 | 25.5% [20.9, 29.9] | 22.3% [18.0, 27.0] | 19.6% [15.6, 24.3] |
| 2024 | 27.7% [22.9, 32.8] | 25.2% [20.0, 30.5] | 22.5% [17.5, 28.1] |
| 2025-26 | 44.7% [44.1, 45.3] | 46.2% [45.6, 46.8] | 43.4% [42.8, 44.0] |
| **2025-2026 change** | **+19.3 pts. [14.7, 23.9]** | **+23.9 pts. [18.9, 28.2]** | **+23.7 pts. [19.0, 27.9]** |
| 2024 change | +2.3 pts. [-4.4, 8.8] | +2.9 pts. [-3.7, 9.9] | +2.8 [-3.7, 9.6] |

*Table 6. Pooled (Haiku, MiMo, Ember; Rubin’s rules) shares of stance-bearing comments that are unfavorable, as predicted by the Bayesian multi-level logistic regression.*

| Quantity | Estimate | Rubin 95% CI |
|---|---|---|
| 2020-2023 | 22.5% | [11.5, 33.4] |
| 2024 | 25.1% | [15.3, 35.0] |
| 2025-26 | 44.8% | [38.1, 51.4] |
| **2025-26 change** | **+22.3 pts.** | **[12.5, 32.1]** |
| 2024 change | +2.7 pts. | [-4.1, 9.4] |

To answer the third research question, we employed a random forest. The model predicted each comment’s stance (favorable, unfavorable, or mixed/neutral), using a majority-vote label from the three LLM annotators. That is to say, we merged the three annotated datasets into one and passed that to the model as input. We excluded off-topic comments and comments that all three models disagreed on. This yielded 51,672 comments, of which 80% were used for training and 20% were for testing. The predictors included the timestamp, the subreddit and its community type, the geographic characteristics, whether the comments relate to AI, and indicators for each of the reasons in the codebook. Because favorable comments made up only 14% of the sample, we weighted each class by the inverse of its frequency. We grew 1,000 trees and chose the number of predictors considered at each split (`mtry = 8`). The random forest reached 0.65 accuracy on the held-out majority-vote labels and 0.52 accuracy on 166 on-topic comments sampled from the gold set. The most important predictors were the comment’s degree of relevance, the subreddit, the posting period, and the number of upvotes on a comment.

![Figure 3: stacked bars of unfavorable, neutral/mixed and favorable shares of comments by year, 2020 to 2026](figures/fig3_stance_by_year.png)

*Figure 3. Random forest-estimated stance share toward data centers by year.*

![Figure 4: stacked bars of unfavorable, neutral/mixed and favorable shares among comments giving each reason](figures/fig4_stance_by_reason.png)

*Figure 4. Random forest-estimated stance share among comments that give each reason.*

For triangulation, we also used a multi-level logit regression, which, like the previous multi-level model, was fit with Bayesian estimation. The logit regression model estimated whether a comment cited each of the reasons available as labels. The random effects component of the model was composed of a random intercept for each community, a nested random intercept for individual threads within a community, a random intercept for the interaction between a specific reason and a specific thread, and a random intercept for the interaction between a specific reason and a community. The reason intercepts help answer which reasons come up most; the interaction between reason and stance helps identify which go with favorability or unfavorability; and the interaction between reason and period helps answer whether each reason's share has shifted over time. Each reason's share of all reasons mentioned is a derived quantity computed from the posterior draws.

The multi-level logit regression agreed with the random forest on (a) unfavorable comments remaining stable at 22-26% through 2024 and jump in 2025, (b) comments about a local or specific facility being about 14 points more unfavorable, (c) technical communities being the least unfavorable, and (d) the ranking of the reasons from opposition to support (rank correlation 0.97).

## Generative AI Description

Our project has used generative AI in multiple ways. Early on, we used Claude to brainstorm research questions, variables for the codebook, and analysis strategies. However, every idea was discussed and decided on by the team.

During data collection, we used an OpenAI Codex to help write and run collection scripts and guide follow-up retrieval attempts. When requests returned only part of a discussion, the assistant inspected the responses and selected additional retrieval steps, including alternative comment orderings, requests for specific reply branches, and requests for individual comment IDs. When bulk endpoints were blocked or JSON responses were unavailable, the assistant also operated the browser to expand visible “more replies” and “more comments” controls. We manually reviewed the data collection code to ensure correctness.

We used generative AI to refine the codebook. With Autorubric (v1.7.0), Claude Haiku 5.5 labeled the same sample of comments twice. Claude Sonnet 5.5 reviewed the disagreements and rewrote unclear definitions. A revision was kept only if agreement between the two runs improved on a held-out half of the sample. Over three rounds, self-consistency on a separate test sample rose from 58% to 72%. After the gold set was built, a Claude Code session identified edge cases in Haiku's and MiMo's errors on the training portion, and we adopted Claude’s suggested revisions to the codebook twice. Every change was manually reviewed by the team before it was initiated. Claude Code reconciled these versions into the final codebook.

Generative AI was central to our measurement. We used three cloud-based LLMs to label every eligible comment for relevance, stance, reasons, framing, awareness, and AI mentions: Claude Haiku 5.5 (Anthropic), MiMo-V2.6-Flash (Xiaomi), and Muse Ember 1.1 (Meta). Claude Code played a crucial role in informing and supporting model selection for the LLM annotation part of the project. We considered a wide range of vendors and individual models, and Claude made cost and time estimates for every vendor. Claude explicitly identified which models fit within our budget and under which provider. Claude also read online documentation on Anthropic’s Batch Processing, MiMo’s Batch API, and Meta’s free Muse Ember window, and built the pipeline for accessing each model. Claude also built a pilot for verifying successful access to each of the three services, with initial results from that pilot informing the decision rule on model reasoning/thinking settings. Each ultimately selected model received the final codebook as its system prompt, along with the comment and its thread context, and returned its labels in a fixed JSON schema. Haiku and MiMo ran through each provider's Batch API, and Ember through Meta's Model API. We also labeled the full corpus with a locally run open-source model, NVIDIA Nemotron Bolt, but excluded its labels from the pooled analysis after our audits found frequent codebook violations. We manually reviewed the measurement code Claude Code wrote and ran to ensure correctness.

Generative AI was an instrumental part of the creation and review of the gold set of comments used for codebook fine-tuning. Claude Code developed a terminal tool some team members used to facilitate low-latency labeling, including single-key entry and quick corrections. Claude also wrote a script to audit labels for codebook violations. After we all finished working on our portions of the gold set annotation task, we used Claude to revise the agglomerated result of our work before it was deployed. After we combined our three sets of labels, our rule-based audit found many codebook violations within each coder's sheet. We did not have time to resolve them by hand, so Claude Opus 5.5, running in a Claude Code session, corrected them, documenting its approach and the reasoning behind each change. It changed 658 labels on 224 of the 400 gold-set comments, with 161 changes targeting codebook rule violations. As a result, the gold set is no longer purely human-labeled. Opus is a much stronger model than the ones we tested, but it may share some of their tendencies, which could inflate the agreement we report between those models and the gold set.

We also used generative AI to write all the scripts for the statistical models. For the multi-level modeling, we treated each model's labels as one imputation of the latent stance and pooled results with Rubin's rules (a framework Claude Code suggested). For the random forest, we composed a single analytic sample by consolidating labels through majority vote and excluded comments on which all three models disagreed. Claude Code helped design, coded, ran, and provided high-level interpretations of each model. Claude Code also provided frequency tables to cross-reference with modeling results. We included those tables in this document. Claude Code also offered advice on the exact random effects structures to include in each of the multi-level models and justified their relevance to the research questions when put under scrutiny. When we considered `lme4` and `brms` fits for these models, Claude Code ran both autonomously and reported how the fits differed. Claude Code wrote its findings to markdown files for quick recall and examination. We rigorously reviewed these findings and cross-referenced with our intuition for what Bayesian estimation would and would not yield over vanilla multi-level modeling in this setting. In line with this, we chose to report the Bayesian fits despite the coefficients not substantially differing from those reported by the `lme4` fits. We decided that the added robustness of the Bayesian models was worth prioritizing in anticipation of any eventual uncertainty induced by the pooling. We also used generative AI to produce our figures from detailed prompts describing the chart type, variables, and labels. We verified each figure against the tables to ensure accuracy.

For the paper itself, we used generative AI to find related literature and summarize it, alongside papers we manually found on Google Scholar and papers recommended by other computational social science faculty. For every paper we cited, we read the original and checked each claim we drew from it against the original sources. This process helped us catch several summaries that overstated or misattributed findings, and we corrected them before including them. Generative AI also provided fact-checking on our drafts of the technical appendix, flagging (only reporting the presence of an error and not rewriting or providing a suggested rewrite) instances where we omitted relevant information or partially misrepresented any step of our study. We then manually reviewed the results pertaining to that omission or misrepresentation and corrected it. Finally, we also had Generative AI parse through the final drafts for any grammatical or typographical errors, after which we manually corrected them.

[^1]: https://www.ibm.com/think/topics/data-centers
[^2]: https://newscenter.lbl.gov/2025/01/15/berkeley-lab-report-evaluates-increase-in-electricity-demand-from-data-centers/
[^3]: https://eta-publications.lbl.gov/publications/united-states-data-center-energy-2025?stream=top
[^4]: https://www.wsbtv.com/news/how-data-center/EZXZIDKMFYZ6PK7LB7OCPYQNYI/?outputType=amp
[^5]: https://www.kuow.org/npr-news/2026-10-01/ai-data-centers-how-much-are-ratepayers-on-the-hook-for
[^6]: https://www.yahoo.com/news/articles/big-techs-fast-expanding-plans-051208971.html?guccounter=1
[^7]: https://www.nbcnews.com/politics/economics/state-local-opposition-new-data-centers-gaining-steam-rcna243838
[^8]: https://www.cnbc.com/2026/11/04/data-center-ballot-measures-2026-midterm.html
[^9]: https://www.politico.com/news/2025/12/17/data-centers-have-a-political-problem-and-big-tech-wants-to-fix-it-00693695
[^10]: https://www.nytimes.com/2026/01/27/technology/meta-data-center-ads.html
[^11]: https://www.lw.com/admin/upload/SiteAttachments/The-Rise-in-Data-Centers-and-Energy-Bills-2026.pdf
[^12]: https://www.pewresearch.org/short-reads/2026/03/12/how-americans-view-data-centers-impact-in-key-areas-from-the-environment-to-jobs/
[^13]: https://www.pewresearch.org/short-reads/2026/09/22/americans-views-of-data-centers-have-turned-more-negative/
[^14]: https://news.gallup.com/poll/709772/americans-oppose-data-centers-area.aspx?ftag=YHF4eb9d17
[^15]: https://nationalsecurity.virginia.edu/research/cost-public-opposition-data-centers
[^16]: https://arxiv.org/pdf/2611.10109
[^17]: https://journals.sagepub.com/doi/10.1177/20563051211019004
[^18]: https://www.pnas.org/doi/10.1073/pnas.2305016120
[^19]: https://journals.sagepub.com/doi/10.1177/08944393241286471
[^20]: https://www.pnas.org/doi/10.1073/pnas.2308950121
[^21]: https://aclanthology.org/2024.cl-1.8/
[^22]: https://naokiegami.com/paper/dsl_ss.pdf
[^23]: https://ojs.aaai.org/index.php/ICWSM/article/view/35883
[^24]: https://naokiegami.com/paper/dsl_ss.pdf
[^25]: https://sms.onlinelibrary.wiley.com/doi/10.1002/smj.70023
[^26]: https://www.anthropic.com/claude-haiku-5-5
[^27]: https://mimo.xiaomi.com/mimo-v2-6
[^28]: https://myclaw.ai/blog/mimo-v2-6
[^29]: https://research.meta.ai/blog/muse-ember-1-1
[^30]: https://research.nvidia.com/labs/nemotron/Nemotron-3.5-Bolt-E4B-4GB/
[^31]: https://arxiv.org/pdf/2508.07827v1
[^32]: https://platform.claude.com/docs/en/build-with-claude/batch-processing
[^33]: https://mimo.mi.com/docs/en-US/quick-start/usage-guide/text-generation/batch-api
[^34]: https://bookdown.org/mwheymans/bookmi/rubins-rules.html
