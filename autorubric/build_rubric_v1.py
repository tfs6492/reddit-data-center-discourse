"""Translate annotation/codebook_original_proposal.md (codebook.md) v1.0 (2026-11-29, Reddit only) into an Autorubric rubric.

One multi-choice nominal criterion per categorical field, one binary criterion per
reason flag and for mentions_ai. The general instructions and decision rules go into
the rubric's `guidelines`, which every judge call sees. Weights and option values are
irrelevant for a classification codebook (we never use the aggregate score), so they
are all equal.

Usage: python build_rubric_v1.py  -> writes rubric_v1.json next to this file
"""
import json
from pathlib import Path

GUIDELINES = """\
You are coding ONE Reddit comment for a study of how online communities perceive data \
centers (2020 to present). The submission contains: Thread (post title, subreddit, month), \
Replying to (parent text, context only), Quoted (optional, NOT the commenter's words) and \
Comment (the commenter's own words, the text you code).
Code only what the commenter expresses in the Comment. Use the thread and parent to interpret \
short or elliptical replies: "Good." under a post about a data center being cancelled supports \
the cancellation, so it is UNFAVORABLE toward data centers.
Decision rules, in order; when two conflict, the lower number wins:
1. Code only the author's text. Parent, thread title and quoted text are context. A comment that \
only quotes an article with no comment of its own is neutral_mixed at most.
2. Off-topic cascade: if relevant is off_topic, stance is none, no reasons apply, framing is \
unclear, awareness is none_apparent. mentions_ai is still coded from the text.
3. Do not default to neutral_mixed. Use it only for truly balanced, conditional or purely \
informational comments. A small lean is still a lean.
4. Hostility is not a stance. An insult aimed at another commenter is usually off_topic.
5. Actors vs. facilities: criticising the companies, politicians or utilities behind a project \
while accepting data centers in principle is neutral_mixed (still code its reasons). If it also \
opposes the facility, unfavorable.
6. Conditional support: "Build them, but make them pay for their own power" is neutral_mixed \
with energy_prices. "Build them" with the condition as an aside is favorable.
7. Questions: a neutral question is neutral_mixed. A leading or rhetorical question takes the \
stance it implies.
8. Celebrating outcomes: approving a cancellation, moratorium, lawsuit or rejected rezoning is \
unfavorable. Approving an approval or an opening is favorable.
9. Mixed content: if a comment has an off-topic part and an on-topic part, code the on-topic part.
10. Low-information comments (non-English, bare link, emoji only, bot-like): code as well as \
you can, confidence low. A bare link is off_topic unless the quoted link title makes it about \
data centers, in which case stance is none.
11. When torn between two values, choose the one the text supports most directly and set \
confidence medium.
AI vs. data centers: criticism of AI alone ("AI art is theft") is not a data-center stance; \
it is unfavorable only if tied to the facilities ("burning a lake to make AI slop").
Sarcasm: code the intended meaning."""

def mc(name, question, options):
    return {
        "name": name, "weight": 10, "requirement": question,
        "scale_type": "nominal",
        "options": [{"label": f"{k}: {v}", "value": 0.5} for k, v in options],
    }

def binary(name, requirement):
    return {"name": name, "weight": 10, "requirement": requirement}

criteria = [
    mc("relevant", "Is the comment about data centers?", [
        ("about_data_centers", "the comment itself discusses data centers, server farms, hyperscale or AI campuses: their existence, siting, construction, operation, ownership or effects. Includes pronoun references (\"they\", \"it\", \"this thing\") when the thread makes the referent a data center. Excludes passing use of \"the cloud\" with no facility meant"),
        ("related_context", "sits in a data-center thread and discusses a closely connected issue (electricity prices, the grid, water, AI companies, tax breaks, zoning, local politics) in a way that bears on data centers, without naming them, e.g. \"Our power bill went up 30% this year\" under a data-center post. The same issue discussed with no link to data centers is off_topic"),
        ("off_topic", "does not engage with data centers or connected issues: jokes, tangents, personal attacks, meta-talk about the subreddit, replies about something else in the thread"),
    ]),
    mc("stance", "What is the commenter's attitude toward data centers (not toward the poster or the article)?", [
        ("favorable", "supports building or operating data centers, or praises their benefits"),
        ("unfavorable", "opposes, criticises or worries about data centers or their effects, including supporting blocking, pausing, taxing or regulating them, and celebrating a cancellation"),
        ("neutral_mixed", "describes, asks, informs, or expresses clearly balanced or conditional views without a lean"),
        ("none", "no stance can be inferred, or the comment is off_topic"),
    ]),
    mc("framing", "At what scale does the comment frame data centers?", [
        ("local_specific_facility", "a particular facility or project, near the speaker or in a named place, including the project the thread is about (a reply about \"this one\" under a post about a named project)"),
        ("regional_state", "about data centers in a state, county, city, or region generally"),
        ("national_abstract", "about data centers as a national or global phenomenon, an industry, or an idea"),
        ("unclear", "the scale cannot be determined, or the comment is off_topic"),
    ]),
    mc("awareness", "What does the comment reveal about the commenter's familiarity with the concept of a data center?", [
        ("asks_what_dc_is", "asks what a data center is or how it works, or shows clear confusion about the basics (e.g. thinks it is an office building full of workers)"),
        ("explains_concept", "explains or teaches how data centers work (cooling, power, backup, what they store); a wrong claim offered as teaching still counts"),
        ("assumes_familiarity", "talks about data centers as a familiar thing without explaining"),
        ("none_apparent", "no awareness signal either way, or off_topic"),
    ]),
    mc("confidence", "How confidently do the labels follow from the comment?", [
        ("high", "the labels follow clearly from the text"),
        ("medium", "reasonable people could differ on one field"),
        ("low", "very short, ambiguous, sarcastic beyond reliable reading, depends on missing context, non-English, or bot-like"),
    ]),
    binary("mentions_ai", "The comment's own text mentions AI, machine learning, chatbots, LLMs, GPUs, \"compute\" for AI, or an AI company or product (OpenAI, ChatGPT, Anthropic, xAI, Gemini, Copilot). Judge the text only, never the thread."),
]

REASONS = {
    "energy_prices": "electricity demand, higher power bills for residents, who pays for power",
    "grid_reliability": "outages, grid strain, capacity, new power plants or transmission lines, backup generators",
    "water": "water use, cooling water, drought, aquifers, water bills",
    "noise": "noise, light, heat or other nuisance to neighbours",
    "land_use": "land, farmland, zoning, sprawl, closeness to homes, property values, appearance",
    "jobs": "employment, wages, construction vs. permanent jobs",
    "taxes_revenue": "local tax revenue, public budgets, schools, community benefit payments",
    "tax_incentives": "subsidies, abatements, tax breaks, sweetheart deals for developers",
    "climate": "emissions, fossil fuels, renewables, nuclear, wider environmental impact",
    "ai_link": "the reason is tied to AI, AI demand or the AI boom (e.g. \"all for chatbots\", \"AI needs compute\"); merely naming AI is mentions_ai, not this reason",
    "corporate_power": "big-tech power, lack of democratic say, secrecy, NDAs, shell companies",
    "economic_competitiveness": "national or regional competitiveness, \"falling behind China\", attracting industry",
    "other": "any other substantive reason not covered by the other reason categories (e.g. privacy, surveillance, e-waste, an AI bubble)",
}
for k, v in REASONS.items():
    criteria.append(binary(f"reason_{k}",
        f"The comment gives or clearly implies this reason in its own text: {v}. "
        "Do not infer reasons from the thread title."))

out = Path(__file__).with_name("rubric_v1.json")
out.write_text(json.dumps({"guidelines": GUIDELINES, "criteria": criteria}, indent=2, ensure_ascii=False))
print(f"wrote {out} with {len(criteria)} criteria")
