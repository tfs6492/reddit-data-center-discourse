import json

with open("all_posts_data.json") as f:
    posts = json.load(f)

# Sort by num_comments descending, then score descending
posts_sorted = sorted(posts, key=lambda x: (x["num_comments"], x["score"]), reverse=True)

# Domain mapping for clean presentation
domain_names = {
    "tomshardware.com": "Tom's Hardware",
    "theguardian.com": "The Guardian",
    "techcrunch.com": "TechCrunch",
    "fortune.com": "Fortune",
    "vice.com": "Vice News",
    "macrumors.com": "MacRumors",
    "techspot.com": "TechSpot",
    "thenationalnews.com": "The National (UAE)",
    "techradar.com": "TechRadar Pro",
    "yahoo.com": "Yahoo News / The Independent",
    "finance.yahoo.com": "Yahoo Finance",
    "barchart.com": "Barchart",
    "techxplore.com": "Tech Xplore",
    "gadgetreview.com": "Gadget Review",
    "news.bgov.com": "Bloomberg Government (BGOV)",
    "livemint.com": "Livemint",
    "motherjones.com": "Mother Jones",
    "fox59.com": "FOX59 News (Indianapolis)",
    "kcbd.com": "KCBD NewsChannel 11 (NBC)",
    "thejournal.ie": "TheJournal.ie (Investigates)",
    "gizmodo.com": "Gizmodo",
    "newrepublic.com": "The New Republic",
    "wkrn.com": "WKRN News 2 (ABC Nashville)",
}

doc = []
doc.append("# Data Centers & AI Infrastructure: Reddit Posts Ranked by Traction\n")
doc.append("This document reviews and indexes the **57 Reddit posts** referenced in the source document, ranked primarily on the basis of **post traction (total number of comments received)**.\n")
doc.append("For every entry, the post title and Reddit link remain completely intact, accompanied by verified comment counts, upvote scores, community subreddits, and notes identifying the original news site, investigative article, or media source linked by the poster.\n")

doc.append("## Overview & Key Insights\n")
total_comments = sum(p["num_comments"] for p in posts_sorted)
total_score = sum(p["score"] for p in posts_sorted)
doc.append(f"- **Total Tracked Posts:** 57\n")
doc.append(f"- **Cumulative Comments (Traction):** {total_comments:,}\n")
doc.append(f"- **Cumulative Upvotes (Score):** {total_score:,}\n")
doc.append("- **Ranking Metric:** Total comments received on Reddit (highest to lowest). In cases of identical comment counts, posts are ordered by upvote score.\n")
doc.append("- **Data Discrepancy Note:** In the original document, several entries included approximate shorthand annotations (e.g., `26K`, `5.4K`, `>1k`), some of which reflected upvote scores rather than comments, or copy-paste artifacts. Both the original document notation and the verified live archive comment/upvote figures are reported below for clarity.\n")

doc.append("### Major Themes Identified Across the Posts\n")
doc.append("1. **Grassroots Resistance & Zoning Clashes:** From Kentucky farmland owners rejecting $26M buyouts (#1) to residents protesting in New Jersey (#5), Salem bringing mock guillotines (#16), and heated town halls resulting in citizen arrests (#21, #30).\n")
doc.append("2. **Resource Consumption & Grid Strain:** Staggering water usage (Ireland consuming 1B liters, Meta water discharge contamination in Cheyenne, drought impacts) and electricity grid redistribution (Lake Tahoe residents facing outages, Wyoming mega-facilities using 5x state residential power).\n")
doc.append("3. **Legislative & Policy Pushback:** Midterm election ballot initiatives banning data centers (#38, #49), Massachusetts clean energy mandates (#39), Tennessee's law requiring tech companies to pay for grid infrastructure (#52), and federal pauses proposed by Bernie Sanders (#11).\n")
doc.append("4. **Geopolitics & Physical Threats:** Ukraine drone strikes knocking out Yandex data centers and curtailing Russian disinformation bots (#2), Iranian retaliation and missile threats targeting hyperscale facilities in the Gulf (#4, #15), and physical copper theft (#9).\n")

doc.append("---\n")
doc.append("## Ranked List of Entries (By Comment Traction)\n")

for rank, p in enumerate(posts_sorted, 1):
    oidx = p["original_index"]
    title = p["actual_title"] or p["original_title"]
    orig_link = p["original_link"]
    cmts = p["num_comments"]
    sc = p["score"]
    doc_note = p["doc_comments_str"]
    sub = p["subreddit"]
    dom = p.get("domain", "")
    art_url = p.get("article_url", "")
    
    doc.append(f"### {rank}. {title}\n")
    doc.append(f"- **Reddit Post Link:** [{orig_link}]({orig_link})\n")
    doc.append(f"- **Community:** `r/{sub}`\n")
    doc.append(f"- **Traction (Comments):** **{cmts:,} comments**\n")
    doc.append(f"- **Score (Upvotes):** {sc:,} upvotes\n")
    if doc_note:
        doc.append(f"- **Original Document Note:** `{doc_note}`\n")
    doc.append(f"- **Original PDF Entry #:** #{oidx}\n")
    
    # Note on source
    if dom in domain_names:
        pub_name = domain_names[dom]
        doc.append(f"- **Linked Source:** **{pub_name}** (`{dom}`)\n")
        doc.append(f"  - **Article URL:** [{art_url}]({art_url})\n")
    elif dom == "v.redd.it" or "/r/" in dom:
        doc.append(f"- **Linked Source:** **Reddit Native Video Upload** (`v.redd.it`)\n")
        doc.append(f"  - **Direct Media Link:** [{art_url}]({art_url})\n")
    elif dom == "i.redd.it":
        doc.append(f"- **Linked Source:** **Reddit Direct Image / Photograph** (`i.redd.it`)\n")
        doc.append(f"  - **Direct Image Link:** [{art_url}]({art_url})\n")
    elif dom.startswith("self."):
        doc.append(f"- **Linked Source:** **Reddit Community Discussion / Self-Post** (`{dom}`)\n")
    else:
        doc.append(f"- **Linked Source:** **{dom}**\n")
        if art_url:
            doc.append(f"  - **Link:** [{art_url}]({art_url})\n")
            
    doc.append("\n")

doc.append("---\n")
doc.append("## Summary Reference Table\n")
doc.append("| Rank | Comments | Upvotes | Subreddit | Post Title | Source Outlet | Original # |\n")
doc.append("| :---: | :---: | :---: | :---: | :--- | :--- | :---: |\n")

for rank, p in enumerate(posts_sorted, 1):
    cmts = f"{p['num_comments']:,}"
    sc = f"{p['score']:,}"
    sub = f"r/{p['subreddit']}"
    t_clean = (p['actual_title'] or p['original_title']).replace("|", "\\|")
    if len(t_clean) > 85:
        t_clean = t_clean[:82] + "..."
    
    link_md = f"[{t_clean}]({p['original_link']})"
    dom = p.get("domain", "")
    src = domain_names.get(dom, "Reddit Native Media" if "redd.it" in dom else ("Community Discussion" if dom.startswith("self.") else dom))
    oidx = p["original_index"]
    doc.append(f"| {rank} | **{cmts}** | {sc} | `{sub}` | {link_md} | {src} | #{oidx} |\n")

with open("reddit_data_centers_ranked_by_traction.md", "w") as f:
    f.writelines(doc)

print("Generated reddit_data_centers_ranked_by_traction.md successfully.")
