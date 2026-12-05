#!/usr/bin/env python3
"""
13_audit_sheet.py - rule-based audit of a coder's finished gold-set sheet, a blind re-test
for intra-coder reliability, and a change log. No model reads or labels any comment: every
check is a codebook rule applied mechanically (keyword patterns, word counts, label pairs).

    python3 scripts/13_audit_sheet.py freeze --coder ts         # 1. read-only copy of the first pass
    python3 scripts/13_audit_sheet.py retest --coder ts         # 2. blind re-test sheet (20 comments)
    python3 scripts/12_label_gold.py --coder ts --retest        #    ... label it in the tool
    python3 scripts/13_audit_sheet.py retest-score --coder ts   #    ... agreement with your first pass
    python3 scripts/13_audit_sheet.py audit --coder ts          # 3. flag list + on-topic list
    python3 scripts/12_label_gold.py --coder ts --review data/gold/audit_ts_flags.csv
    python3 scripts/12_label_gold.py --coder ts --review data/gold/audit_ts_ontopic.csv --fields reasons,confidence
    python3 scripts/13_audit_sheet.py log --coder ts            # 4. what changed since the first pass

Files (all in data/gold/, git-ignored):
    coding_sheet_<c>_v1.csv           frozen first pass (read-only)
    retest_sheet_<c>.csv / _done.csv  the blind re-test sheet and your answers
    retest_<c>_comparison.csv         per comment: first pass vs re-test
    audit_<c>_flags.csv               flagged comments with rule codes and explanations
    audit_<c>_ontopic.csv             every on-topic comment (for the reasons + confidence pass)
    changes_<c>.csv                   every changed value: old, new, and the first-pass flags

Do the re-test BEFORE the review passes: once you have reviewed a comment, re-coding it is
no longer a test of your first pass. Standard library only.
"""
import argparse
import csv
import hashlib
import json
import os
import random
import re
import stat
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GOLD = ROOT / "data" / "gold"
SCHEMA = json.loads((ROOT / "annotation" / "annotation_schema.json").read_text(encoding="utf-8"))
REASONS = SCHEMA["properties"]["reasons"]["items"]["enum"]
CORE = ["relevant", "stance", "framing", "awareness", "mentions_ai", "confidence"]
LABELS = CORE + ["reason_" + r for r in REASONS]
ON_TOPIC = ("about_data_centers", "related_context")
VALID = {
    "relevant": {"about_data_centers", "related_context", "off_topic"},
    "stance": {"favorable", "unfavorable", "neutral_mixed", "none"},
    "framing": {"local_specific_facility", "regional_state", "national_abstract", "unclear"},
    "awareness": {"asks_what_dc_is", "explains_concept", "assumes_familiarity", "none_apparent"},
    "mentions_ai": {"yes", "no"},
    "confidence": {"high", "medium", "low"},
}

# The same patterns as scripts/01_clean_reddit.R (dc_regex, ai_regex), with the AI product names
# matched case-insensitively; the bare "AI" stays case-sensitive so words like "ai" in "Thai" don't hit.
DC_RE = re.compile(r"data[\s-]?cent(er|re)s?|datacent(er|re)s?|server[\s-]?farms?|"
                   r"hyper[\s-]?scal(e|er|ers)\b|\bai (campus|factory|factories)\b", re.I)
AI_RE = re.compile(r"\bA\.?I\.?\b|(?i:artificial intelligence|\bLLMs?\b|chat ?gpt|openai|\bgpt-?\d|"
                   r"gemini|\bgrok\b|anthropic|claude|copilot|machine learning|\bnvidia\b|\bGPUs?\b|chatbots?)")
URL_RE = re.compile(r"https?://\S+|www\.\S+", re.I)
# the closed `other` list (codebook 2.0): privacy, surveillance, e-waste, AI bubble or financial risk,
# military or security risk, wasteful design of the facilities
OTHER_OK = re.compile(r"privacy|surveil|e-?waste|electronic waste|bubble|financ|hype|military|"
                      r"security|defen[cs]e|wasteful|design", re.I)

EXPLAIN = {
    "V":   "breaks a codebook 2.0 consistency rule (see the detail); the merge script will reject it",
    "R1":  "the comment's own text names a data center (or server farm / hyperscale); rule 2: ANY "
           "such sentence makes it about_data_centers",
    "R2":  "reason `other` is a closed list (privacy, surveillance, e-waste, AI bubble or financial risk, "
           "military or security risk, wasteful design); the note names something else "
           "(heat/noise/light -> noise)",
    "R3":  "a reply under 6 words with confidence above low; the low trigger is 'under 6 words AND "
           "dependent on parent' - check whether it is",
    "R4":  "related_context means NO sentence refers to a data center, yet awareness says the comment "
           "explains or asks about data centers - one of the two is likely wrong",
    "R5":  "related_context gets stance neutral_mixed unless the comment itself evaluates data centers "
           "(rule 3); if it does, check whether it is about_data_centers",
    "R6":  "coded in under 10 seconds",
    "R7":  "the comment is only a link: rule 10 (off_topic unless the title is about data centers; "
           "then stance none, awareness none_apparent; confidence low)",
    "R8":  "the comment contains an AI term (AI, LLM, GPU, ChatGPT, OpenAI ...) but mentions_ai = no, "
           "or ai_link is ticked with mentions_ai = no",
    "R9":  "awareness none_apparent on an on-topic comment of 6+ words; rule 9 keeps it for a bare "
           "reference, denial or link",
}


# ----------------------------------------------------------------------------- io
def read(path):
    with open(path, encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def write(path, rows, fields):
    tmp = path.with_suffix(".tmp")
    with open(tmp, "w", encoding="utf-8-sig", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fields, quoting=csv.QUOTE_ALL, extrasaction="ignore")
        w.writeheader()
        w.writerows(rows)
    os.replace(tmp, path)


def paths(gold, c):
    return {"done": gold / "coding_sheet_{}_done.csv".format(c),
            "v1": gold / "coding_sheet_{}_v1.csv".format(c),
            "blank": gold / "coding_sheet_{}.csv".format(c),
            "retest": gold / "retest_sheet_{}.csv".format(c),
            "retest_done": gold / "retest_sheet_{}_done.csv".format(c),
            "retest_cmp": gold / "retest_{}_comparison.csv".format(c),
            "flags": gold / "audit_{}_flags.csv".format(c),
            "ontopic": gold / "audit_{}_ontopic.csv".format(c),
            "changes": gold / "changes_{}.csv".format(c)}


def need(p):
    if not p.exists():
        sys.exit("Missing {}".format(p.relative_to(ROOT) if str(p).startswith(str(ROOT)) else p))


def reasons_of(r):
    return [x for x in REASONS if (r.get("reason_" + x) or "").strip() in ("1", "yes", "x")]


def words(t):
    return len((t or "").split())


def is_reply(r):
    rt = (r.get("replying_to") or "").strip()
    return bool(rt) and rt != (r.get("thread_title") or "").strip()


def url_only(t):
    return bool(URL_RE.search(t or "")) and not URL_RE.sub("", t or "").strip(" \n\t.,:;()[]<>-")


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()[:16]


# ----------------------------------------------------------------------------- the rules
def flag_row(r):
    """[(code, detail)] for one labelled row. Mechanical checks only."""
    out = []
    v = {f: (r.get(f) or "").strip() for f in CORE}
    rs, text, note = reasons_of(r), r.get("comment") or "", r.get("notes") or ""
    on = v["relevant"] in ON_TOPIC
    bad = [f for f in CORE if v[f] not in VALID[f]]
    if bad:
        out.append(("V", "missing or invalid: " + ", ".join(bad)))
    if v["relevant"] == "off_topic":
        if (v["stance"], v["framing"], v["awareness"]) != ("none", "unclear", "none_apparent") or rs:
            out.append(("V", "off_topic must have stance none, framing unclear, awareness none_apparent, no reasons"))
    elif on:
        if v["stance"] == "none" and not url_only(text):
            out.append(("V", "on-topic with stance none (bare link only)"))
        if v["framing"] == "unclear":
            out.append(("V", "on-topic with framing unclear"))
    if v["relevant"] in ("related_context", "off_topic") and DC_RE.search(text):
        out.append(("R1", "matched: '{}'".format(DC_RE.search(text).group(0))))
    if "other" in rs:
        m = re.search(r"other:\s*([^;]*)", note)
        what = (m.group(1) if m else "").strip()
        if not what or not OTHER_OK.search(what):
            out.append(("R2", "note: '{}'".format(what or "(none)")))
    if v["confidence"] in ("high", "medium") and words(text) < 6 and is_reply(r) and not url_only(text):
        out.append(("R3", "{} words, confidence {}".format(words(text), v["confidence"])))
    if v["relevant"] == "related_context" and v["awareness"] in ("explains_concept", "asks_what_dc_is"):
        out.append(("R4", "related_context + " + v["awareness"]))
    if v["relevant"] == "related_context" and v["stance"] in ("favorable", "unfavorable"):
        out.append(("R5", "related_context + " + v["stance"]))
    try:
        if float(r.get("seconds_spent") or "nan") < 10:
            out.append(("R6", "{} s".format(r["seconds_spent"])))
    except ValueError:
        pass
    if url_only(text) and (v["confidence"] != "low" or (v["relevant"] == "about_data_centers" and
                                                         (v["stance"], v["awareness"]) != ("none", "none_apparent"))):
        out.append(("R7", "{} / {} / {} / {}".format(v["relevant"], v["stance"], v["awareness"], v["confidence"])))
    if v["mentions_ai"] == "no" and (AI_RE.search(text) or "ai_link" in rs):
        hit = AI_RE.search(text)
        out.append(("R8", "matched: '{}'".format(hit.group(0)) if hit else "ai_link ticked"))
    if on and v["awareness"] == "none_apparent" and words(text) >= 6 and not url_only(text):
        out.append(("R9", "{} words".format(words(text))))
    return out


def profile(rows, title):
    lab = [r for r in rows if (r.get("relevant") or "").strip()]
    on = [r for r in lab if r["relevant"] in ON_TOPIC]
    print("\n{}  ({} labelled of {})".format(title, len(lab), len(rows)))
    for f in CORE:
        c = Counter(r[f] for r in lab)
        print("  {:<12} {}".format(f, "  ".join("{} {}".format(k, n) for k, n in c.most_common())))
    nr = Counter(len(reasons_of(r)) for r in on)
    print("  reasons per on-topic comment: " + "  ".join("{}: {}".format(k, nr[k]) for k in sorted(nr)))
    q = max(1, len(rows) // 4)
    print("  by quarter of the sheet (drift):  median s | high conf | mean reasons (on-topic) | off_topic")
    for k in range(4):
        blk = rows[k * q:(k + 1) * q] if k < 3 else rows[3 * q:]
        secs = sorted(float(r["seconds_spent"]) for r in blk if (r.get("seconds_spent") or "").strip())
        o = [r for r in blk if r.get("relevant") in ON_TOPIC]
        print("    Q{}  {:>6} | {:>3}/{:<3} | {:>4} | {}".format(
            k + 1, int(secs[len(secs) // 2]) if secs else "-", sum(r.get("confidence") == "high" for r in blk), len(blk),
            round(sum(len(reasons_of(r)) for r in o) / len(o), 2) if o else "-", sum(r.get("relevant") == "off_topic" for r in blk)))
    long = [r for r in lab if (r.get("seconds_spent") or "0").replace(".", "", 1).isdigit() and float(r["seconds_spent"]) > 900]
    if long:
        print("  note: {} comment(s) over 15 minutes (a break left running?): {}".format(
            len(long), ", ".join("{} ({} s)".format(r["item_id"], r["seconds_spent"]) for r in long)))


# ----------------------------------------------------------------------------- commands
def cmd_freeze(a, P):
    need(P["done"])
    if P["v1"].exists():
        print("{} already exists (sha {}); left untouched.".format(P["v1"].name, sha(P["v1"])))
        return
    P["v1"].write_bytes(P["done"].read_bytes())
    os.chmod(P["v1"], stat.S_IRUSR | stat.S_IRGRP | stat.S_IROTH)
    print("Froze {} -> {} (read-only, sha {}).".format(P["done"].name, P["v1"].name, sha(P["v1"])))


def cmd_audit(a, P):
    src = Path(a.sheet) if a.sheet else P["done"]
    need(src)
    rows = read(src)
    flagged, ontopic, codes = [], [], Counter()
    for n, r in enumerate(rows, 1):
        if not (r.get("relevant") or "").strip():
            continue
        fl = flag_row(r)
        if r["relevant"] in ON_TOPIC:
            ontopic.append({"item_id": r["item_id"], "row": n, "flags": "", "explain": ""})
        if fl:
            cs = sorted({c for c, _ in fl}, key=lambda c: (c != "V", int(c[1:]) if c[1:].isdigit() else 0))
            codes.update(cs)
            flagged.append({"item_id": r["item_id"], "row": n, "flags": ";".join(cs),
                            "explain": " | ".join("{} {}: {}".format(c, d, EXPLAIN[c]) for c, d in fl)})
    fields = ["item_id", "row", "flags", "explain"]
    write(P["flags"], flagged, fields)
    write(P["ontopic"], ontopic, fields)
    profile(rows, "Profile of " + src.name)
    print("\nFlags ({} comments flagged; a comment can have several):".format(len(flagged)))
    for c in sorted(codes, key=lambda c: (c != "V", int(c[1:]) if c[1:].isdigit() else 0)):
        print("  {:<4} {:>3}  {}".format(c, codes[c], EXPLAIN[c][:95]))
    print("\nWrote {} ({} comments) and {} ({} on-topic comments).".format(
        P["flags"].name, len(flagged), P["ontopic"].name, len(ontopic)))
    print("Flags say a rule MAY be broken; they are not answers. Re-read each comment and decide.")


def cmd_retest(a, P):
    base = P["v1"] if P["v1"].exists() else None
    if base is None:
        sys.exit("Freeze your first pass first: python3 scripts/13_audit_sheet.py freeze --coder {}".format(a.coder))
    if (P["retest"].exists() or P["retest_done"].exists()) and not a.force:
        sys.exit("{} already exists; add --force to draw a new one (this discards the old re-test).".format(
            P["retest"].name if P["retest"].exists() else P["retest_done"].name))
    rows = read(base)
    rng = random.Random(a.seed)
    first = list(range(min(a.first_block, len(rows))))
    rest = list(range(len(first), len(rows)))
    k1 = min(len(first), (a.n + 1) // 2)
    pick = rng.sample(first, k1) + rng.sample(rest, min(len(rest), a.n - k1))
    rng.shuffle(pick)
    out = []
    for i in pick:
        r = dict(rows[i])
        for f in LABELS + ["seconds_spent", "notes"]:
            r[f] = ""
        out.append(r)
    if P["retest_done"].exists():
        P["retest_done"].unlink()
    write(P["retest"], out, list(rows[0].keys()))
    print("Wrote {}: {} comments ({} from your first {} comments, {} from the rest), labels blank, order shuffled.".format(
        P["retest"].name, len(out), k1, len(first), len(out) - k1))
    print("Label them WITHOUT looking at your first pass:  python3 scripts/12_label_gold.py --coder {} --retest".format(a.coder))


def kappa(pairs):
    n = len(pairs)
    if not n:
        return float("nan")
    po = sum(x == y for x, y in pairs) / n
    ca, cb = Counter(x for x, _ in pairs), Counter(y for _, y in pairs)
    pe = sum(ca[k] * cb[k] for k in set(ca) | set(cb)) / (n * n)
    return float("nan") if pe == 1 else (po - pe) / (1 - pe)


def cmd_retest_score(a, P):
    need(P["v1"]); need(P["retest_done"])
    v1 = {r["item_id"]: (n, r) for n, r in enumerate(read(P["v1"]), 1)}
    rt = [r for r in read(P["retest_done"]) if (r.get("relevant") or "").strip()]
    if not rt:
        sys.exit("No labelled comments in {} yet.".format(P["retest_done"].name))
    rows, by = [], {f: [] for f in CORE}
    jac, exact, nr1, nr2 = [], 0, 0, 0
    for r in rt:
        n, o = v1[r["item_id"]]
        row = {"item_id": r["item_id"], "row_in_sheet": n, "block": "first" if n <= a.first_block else "later"}
        for f in CORE:
            by[f].append((o[f], r[f], row["block"]))
            row[f + "_v1"], row[f + "_retest"] = o[f], r[f]
        s1, s2 = set(reasons_of(o)), set(reasons_of(r))
        nr1, nr2 = nr1 + len(s1), nr2 + len(s2)
        exact += s1 == s2
        jac.append(1.0 if not (s1 | s2) else len(s1 & s2) / len(s1 | s2))
        row["reasons_v1"], row["reasons_retest"] = ",".join(sorted(s1)), ",".join(sorted(s2))
        rows.append(row)
    flds = list(rows[0].keys())
    write(P["retest_cmp"], rows, flds)
    n = len(rt)
    print("Re-test vs first pass, {} comments (intra-coder agreement):".format(n))
    print("  {:<12} {:>7} {:>7}   {:>11} {:>11}".format("field", "agree", "kappa", "first block", "later"))
    for f in CORE:
        pr = [(x, y) for x, y, _ in by[f]]
        fb = [(x, y) for x, y, b in by[f] if b == "first"]
        lt = [(x, y) for x, y, b in by[f] if b == "later"]
        pct = lambda p: "{:.0%} ({})".format(sum(x == y for x, y in p) / len(p), len(p)) if p else "-"
        print("  {:<12} {:>7} {:>7.2f}   {:>11} {:>11}".format(
            f, "{:.0%}".format(sum(x == y for x, y in pr) / n), kappa(pr), pct(fb), pct(lt)))
    print("  {:<12} {:>7}  (exact same set);  mean Jaccard {:.2f}".format("reasons", "{:.0%}".format(exact / n), sum(jac) / n))
    print("  reasons ticked: {} in the first pass, {} in the re-test".format(nr1, nr2))
    print("Wrote {}. With {} comments these are rough figures (one comment = {:.0%}).".format(
        P["retest_cmp"].name, n, 1 / n))


def cmd_log(a, P):
    need(P["v1"]); need(P["done"])
    v1 = read(P["v1"])
    now = {r["item_id"]: r for r in read(P["done"])}
    out, per_field, per_item = [], Counter(), set()
    for n, o in enumerate(v1, 1):
        r = now.get(o["item_id"])
        if r is None:
            continue
        fl = ";".join(sorted({c for c, _ in flag_row(o)}))
        for f in LABELS + ["notes"]:
            if (o.get(f) or "").strip() != (r.get(f) or "").strip():
                out.append({"item_id": o["item_id"], "row": n, "field": f, "old": o.get(f, ""), "new": r.get(f, ""),
                            "first_pass_flags": fl})
                per_field[f] += 1
                per_item.add(o["item_id"])
    write(P["changes"], out, ["item_id", "row", "field", "old", "new", "first_pass_flags"])
    print("{} values changed on {} of {} comments since the first pass. Wrote {}.".format(
        len(out), len(per_item), len(v1), P["changes"].name))
    for f, k in per_field.most_common():
        print("  {:<32} {}".format(f, k))
    profile(read(P["v1"]), "First pass (v1)")
    profile(read(P["done"]), "Now")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    for name in ("freeze", "audit", "retest", "retest-score", "log"):
        s = sub.add_parser(name)
        s.add_argument("--coder", required=True)
        s.add_argument("--dir", default=str(GOLD))
        if name == "audit":
            s.add_argument("--sheet", help="audit this file instead of coding_sheet_<coder>_done.csv")
        if name in ("retest", "retest-score"):
            s.add_argument("--first-block", type=int, default=34, help="size of the 'early' block (default 34)")
        if name == "retest":
            s.add_argument("--n", type=int, default=20)
            s.add_argument("--seed", type=int, default=2027)
            s.add_argument("--force", action="store_true")
    a = ap.parse_args()
    P = paths(Path(a.dir), a.coder)
    {"freeze": cmd_freeze, "audit": cmd_audit, "retest": cmd_retest,
     "retest-score": cmd_retest_score, "log": cmd_log}[a.cmd](a, P)


if __name__ == "__main__":
    main()
