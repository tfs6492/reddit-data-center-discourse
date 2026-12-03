"""Translate annotation/codebook_system_prompt.md (v0) into an Autorubric rubric.

One multi-choice nominal criterion per categorical field, one binary criterion per
reason flag and for mentions_ai. The general instructions and decision rules go into
the rubric's `guidelines`, which every judge call sees. Weights and option values are
irrelevant for a classification codebook (we never use the aggregate score), so they
are all equal.

Usage: python build_rubric_v0.py  -> writes rubric_v0.json next to this file
"""
import json
from pathlib import Path

GUIDELINES = """\
You are coding ONE Reddit comment for a study of how online communities perceive data \
centers (2020 to present). The submission contains: Thread (post title, subreddit, month), \
Replying to (parent text, context only), Quoted (optional, NOT the commenter's words) and \
Comment (the commenter's own words, the text you code).
Code what the commenter themselves expresses. Use the thread and parent to interpret short \
or elliptical replies: "Good." under a post about a data center being cancelled is \
UNFAVORABLE toward data centers.
Decision rules:
1. Code only what is in the Comment. Parent and quoted text are context.
2. If relevant is off_topic, stance is none, no reasons apply, framing is unclear, awareness is none_apparent.
3. Do not default to neutral_mixed. Use it only when the comment is truly balanced or purely informational.
4. Hostile or profane language is not itself a stance. Code what the hostility is directed at.
5. A comment criticising the companies, politicians or utilities involved in a project, while \
accepting data centers in principle, is neutral_mixed unless it also opposes the facility.
6. Non-English text, links with no commentary and bot-like text: confidence low, code as best you can.
Sarcasm: judge the intended meaning."""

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
        ("about_data_centers", "the comment itself discusses data centers, server farms, hyperscale or AI campuses: their existence, siting, construction, operation, ownership, or effects"),
        ("related_context", "the comment is in a data-center thread and discusses closely connected issues (electricity prices, the grid, water use, AI companies, tax breaks, zoning, local politics) in a way that bears on data centers, without necessarily using the term"),
        ("off_topic", "the comment does not engage with data centers or their connected issues (jokes, tangents, personal attacks, unrelated politics, replies about something else in the thread)"),
    ]),
    mc("stance", "What is the commenter's attitude toward data centers (not toward the poster or the article)?", [
        ("favorable", "supports building or operating data centers, or praises their benefits"),
        ("unfavorable", "opposes, criticises, or expresses worry about data centers or their effects, including support for blocking, pausing, taxing or regulating them"),
        ("neutral_mixed", "describes, asks, informs, or expresses clearly balanced or conditional views without a lean"),
        ("none", "no stance can be inferred, or the comment is off_topic"),
    ]),
    mc("framing", "At what scale does the comment frame data centers?", [
        ("local_specific_facility", "about a particular facility or project near the speaker or in a named place"),
        ("regional_state", "about data centers in a state, county, city, or region generally"),
        ("national_abstract", "about data centers as a national or global phenomenon, an industry, or an idea"),
        ("unclear", "the scale cannot be determined"),
    ]),
    mc("awareness", "What does the comment reveal about the commenter's familiarity with the concept of a data center?", [
        ("asks_what_dc_is", "asks what a data center is or how it works, or shows clear confusion about the basics"),
        ("explains_concept", "explains or teaches how data centers work to others"),
        ("assumes_familiarity", "talks about data centers as a familiar thing without explaining"),
        ("none_apparent", "no awareness signal either way, or off_topic"),
    ]),
    mc("confidence", "How confidently do the labels follow from the comment?", [
        ("high", "the labels follow clearly from the text"),
        ("medium", "reasonable people could differ on one field"),
        ("low", "the comment is very short, ambiguous, sarcastic beyond reliable reading, or depends heavily on missing context"),
    ]),
    binary("mentions_ai", "The comment itself mentions AI, machine learning, chatbots, LLMs, GPUs or AI companies (judge the comment text only, not the thread)."),
]

REASONS = {
    "energy_prices": "electricity demand or higher power bills for residents",
    "grid_reliability": "outages, grid strain, capacity, new power plants or transmission",
    "water": "water consumption, cooling water, drought, aquifers",
    "noise": "noise, light, or other nuisance to neighbors",
    "land_use": "land, farmland, zoning, sprawl, proximity to homes, property values",
    "jobs": "employment, wages, how many permanent jobs a facility creates",
    "taxes_revenue": "local tax revenue, public budgets, schools, community benefits",
    "tax_incentives": "subsidies, abatements, tax breaks or secret deals for developers",
    "climate": "emissions, fossil fuels, renewables, environmental impact",
    "ai_link": "the reason is tied to artificial intelligence, AI demand, or the AI boom",
    "corporate_power": "big-tech power, lack of democratic say, secrecy, non-disclosure agreements",
    "other": "any other substantive reason not covered by the other reason categories",
}
for k, v in REASONS.items():
    criteria.append(binary(f"reason_{k}",
        f"The comment gives or clearly implies this reason in its own text: {v}. "
        "Do not infer reasons from the thread title."))

out = Path(__file__).with_name("rubric_v0.json")
out.write_text(json.dumps({"guidelines": GUIDELINES, "criteria": criteria}, indent=2, ensure_ascii=False))
print(f"wrote {out} with {len(criteria)} criteria")
