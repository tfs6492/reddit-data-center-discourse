# Messy Data and Machine Learning Project Proposal

**Team:** Thomas Szymanski, Chuyuan Ma, and Genie Kwak

## Research Questions:

Primarily, we would like to understand how members of online communities, specifically Reddit and Bluesky, perceive data centers during the time frame from 2020 to present. To complement our main research question, we would also like to explore the following research questions:

- How did people’s attitude towards data centers change or didn’t change over time?
- What are the top ten keywords that people used to describe data centers each year, and how did they change or didn’t change over the years?
- Considering the composition of keywords, what is the current, general discourse surrounding data centers (i.e., negative, positive, neutral)? Why do they feel that way?
- What keywords do people use when they are less or more favorable towards data centers?
- What keywords show up together and what is the relationship between those keywords?

## Data Sources:

For our data source, we plan on using Python-based web-scraping tools to create a dataset from Reddit comments and Bluesky posts time stamped from 2020 to present. We plan to gather approximately 10,000 comments from Reddit and 10,000 posts from Bluesky. To capture a range of orientations concerning datacenters, we will manually choose a couple of popular Reddit posts to scrape comments from. We classify a Reddit post as being popular if it has at least 100 comments. For Bluesky, we will gather the top 10,000 posts with the most number of likes. After web-scraping, we plan on cleaning the dataset using R to make it usable for analysis.

## Planned Methods:

As explored above, our driving tool in assembling the dataset for this project will be web-scraping. The web-scraping will be executed in Python using GitHub-based packages for utility. Once we have constructed the raw dataset, we will clean the data using conventional data cleaning methods like deduplication, handling missing values, standardizing formats, and cleaning text. We plan to do this using the Tidyverse in R, most of all Tidy packages such as `rvest`, `dplyr` and `stringr`. Following the cleaning of the dataset, we will be training a number of supervised machine learning models for the classification-based research questions we defined above. We intend to train a recurrent neural network (RNN) on the text data, as well as a random forest. Over the process of training and fine-tuning these models, we will use standard model evaluation methods such as k-fold cross-validation. The goal of employing both models would be to compare their results for the classification and make conclusions on the strengths and limitations of both models in this context. Bolstering that process and introducing additional depth to our classification research, we would employ (local?) LLMs for annotating the data and predictions made by the supervised ML models. We will also employ extensions of those supervised methods for time-series analysis.
