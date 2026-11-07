# Messy Data and Machine Learning Project Proposal — Annotated with Feedback

> Each block of the original proposal is followed by the matching feedback in *italics*. Feedback that applies to more than one block is repeated where it applies, so each block can be worked on by itself. Blocks marked *No direct feedback* received no specific comment.

------------------------------------------------------------------------

**Team:** Thomas Szymanski, Chuyuan Ma, and Genie Kwak

*Overall: "Overall, this is promising. I'd encourage you to go beyond keywords and center your methodological approach on programmatic use of LLMs. I think that would satisfy the machine learning component, especially if you fine-tune an LLM yourselves."*

*Overall: "Keep the research questions at the center of the report. The models are a means to an end. You should fit and evaluate them carefully, but the details of model fitting and evaluation shouldn't be the report's main focus. What's interesting is what you learn from applying them."*

------------------------------------------------------------------------

## Research Questions

Primarily, we would like to understand how members of online communities, specifically Reddit and Bluesky, perceive data centers during the time frame from 2020 to present. To complement our main research question, we would also like to explore the following research questions:

*"Data centers are a very timely topic, and the motivation is clear. I like the focus on Reddit and Bluesky."*

*"Even more basic questions could be interesting: how many people have heard of data centers, and how much are people talking about them? If you're going back to 2020, I'm not sure how familiar the general public was with the concept."*

*"Keep the research questions at the center of the report."*

- How did people's attitude towards data centers change or didn't change over time?

  *"The question of how people's attitudes toward data centers change—or don't change—over time is interesting."*

- What are the top ten keywords that people used to describe data centers each year, and how did they change or didn't change over the years?

  *"You propose examining the keywords people on these forums use to describe data centers each year, how those keywords change, and which words are associated with more or less favorable attitudes."*

  *"The focus on keywords feels a little dated and 'word-cloudy' to me. Now that you have access to LLMs, I think you could do something more sophisticated than identify popular keywords. Consider using LLMs programmatically to process and code the text in ways that answer more interesting questions."*

- Considering the composition of keywords, what is the current, general discourse surrounding data centers (i.e., negative, positive, neutral)? Why do they feel that way?

  *"There also seems to be a sentiment analysis component, including why people feel the way they do."*

  *"The focus on keywords feels a little dated and 'word-cloudy' to me. […] Consider using LLMs programmatically to process and code the text in ways that answer more interesting questions."*

- What keywords do people use when they are less or more favorable towards data centers?

  *"[…] and which words are associated with more or less favorable attitudes."*

  *"The focus on keywords feels a little dated and 'word-cloudy' to me. […] Consider using LLMs programmatically to process and code the text in ways that answer more interesting questions."*

- What keywords show up together and what is the relationship between those keywords?

  *"The focus on keywords feels a little dated and 'word-cloudy' to me. Now that you have access to LLMs, I think you could do something more sophisticated than identify popular keywords."*

  *"I'd encourage you to go beyond keywords and center your methodological approach on programmatic use of LLMs."*

------------------------------------------------------------------------

## Data Sources

For our data source, we plan on using Python-based web-scraping tools to create a dataset from Reddit comments and Bluesky posts time stamped from 2020 to present.

*"There's a clear messy data angle in scraping and working with free text."*

*"A major question is whether you can access the data. Do you know that you can scrape these websites, or will you need to use their APIs?"*

*"I'd want you to establish the feasibility of getting these data."*

We plan to gather approximately 10,000 comments from Reddit and 10,000 posts from Bluesky.

*"Similarly, why 10,000 observations? I don't have a sense of whether that's a lot or a little in this context. Why not collect as much as you can, and what is the limiting factor? More data would probably be better, especially over a six-year period."*

To capture a range of orientations concerning datacenters, we will manually choose a couple of popular Reddit posts to scrape comments from. We classify a Reddit post as being popular if it has at least 100 comments.

*"You mention manually choosing a couple of popular Reddit posts to capture a range of orientations. Why only a couple of posts?"*

*"Why not collect as much as you can, and what is the limiting factor?"*

For Bluesky, we will gather the top 10,000 posts with the most number of likes.

*"Why 10,000 observations? I don't have a sense of whether that's a lot or a little in this context. Why not collect as much as you can, and what is the limiting factor?"*

After web-scraping, we plan on cleaning the dataset using R to make it usable for analysis.

*No direct feedback (the reviewer notes generally: "There's a clear messy data angle in scraping and working with free text.").*

------------------------------------------------------------------------

## Planned Methods

As explored above, our driving tool in assembling the dataset for this project will be web-scraping. The web-scraping will be executed in Python using GitHub-based packages for utility.

*"A major question is whether you can access the data. Do you know that you can scrape these websites, or will you need to use their APIs? […] I'd want you to establish the feasibility of getting these data."*

Once we have constructed the raw dataset, we will clean the data using conventional data cleaning methods like deduplication, handling missing values, standardizing formats, and cleaning text. We plan to do this using the Tidyverse in R, most of all Tidy packages such as rvest, dplyr and stringr.

*No direct feedback.*

Following the cleaning of the dataset, we will be training a number of supervised machine learning models for the classification-based research questions we defined above. We intend to train a recurrent neural network (RNN) on the text data, as well as a random forest.

*"You describe cleaning the data and training models, including an RNN. My sense is that the models will probably perform reasonably well, but comparing their performance isn't the most interesting part of this project. The focus should be on what you do with a good trained model: using it to answer your research questions."*

*"It's not clear to me why you need to train additional supervised models rather than use a pretrained LLM to analyze what people are saying. If you're interested in learning how to train RNNs, that's fine, but I'm not sure how much that adds to answering these questions."*

Over the process of training and fine-tuning these models, we will use standard model evaluation methods such as k-fold cross-validation.

*"You should fit and evaluate them carefully, but the details of model fitting and evaluation shouldn't be the report's main focus."*

The goal of employing both models would be to compare their results for the classification and make conclusions on the strengths and limitations of both models in this context.

*"My sense is that the models will probably perform reasonably well, but comparing their performance isn't the most interesting part of this project. The focus should be on what you do with a good trained model: using it to answer your research questions."*

*"The models are a means to an end. […] What's interesting is what you learn from applying them."*

Bolstering that process and introducing additional depth to our classification research, we would employ (local?) LLMs for annotating the data and predictions made by the supervised ML models.

*"You also mention using local LLMs to add depth by annotating the data and the predictions made by the supervised models. I agree that LLMs should be part of the project, whether they run locally or are hosted online."*

*"I'd encourage you to go beyond keywords and center your methodological approach on programmatic use of LLMs. I think that would satisfy the machine learning component, especially if you fine-tune an LLM yourselves."*

We will also employ extensions of those supervised methods for time-series analysis.

*No direct feedback (related: "The question of how people's attitudes toward data centers change—or don't change—over time is interesting." and "More data would probably be better, especially over a six-year period.").*
