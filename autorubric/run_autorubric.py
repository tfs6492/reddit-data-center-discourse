"""Autorubric experiments on the data-center codebook.

Subcommands (run from the project root; key in ANTHROPIC_API_KEY or the root .env):

  meta     Meta-rubric check of a rubric: no data needed. Writes an HTML report and a
           JSON list of the issues found.
             python autorubric/run_autorubric.py meta --rubric autorubric/rubric_v0.json

  grade    Code pilot comments with one judge model and the rubric, one call per comment
           (llm_calls="per_item", like the production pipeline). Optional few-shot
           examples from a hand-labeled CSV. Writes <out>/labels.csv.
             python autorubric/run_autorubric.py grade --rubric autorubric/rubric_v0.json \
                 --model anthropic/claude-haiku-5-5 --ids autorubric/ids_dev.txt \
                 --out autorubric/runs/v0_haiku
             ... --fewshot autorubric/worked_examples_reddit.csv --n-examples 6

  pilot    Export the existing pilot labels (data/pilot*/results.jsonl) to the same
           labels.csv format, for comparison.
             python autorubric/run_autorubric.py pilot data/pilot autorubric/runs/pilot_r1

  agree    Per-field agreement between two or more labels.csv files, or against hand
           labels (any CSV with doc_id and field columns).
             python autorubric/run_autorubric.py agree autorubric/runs/v0_haiku autorubric/runs/v0_sonnet

The pilot sample is data/pilot/pilot_sample.csv (git-ignored); comments are formatted
exactly as scripts/05_pilot_batch.py formats them for the model.
"""
import argparse
import asyncio
import csv
import json
import os
import sys
from itertools import combinations
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MC_FIELDS = ["relevant", "stance", "framing", "awareness", "confidence"]
REASONS = ["energy_prices", "grid_reliability", "water", "noise", "land_use", "jobs",
           "taxes_revenue", "tax_incentives", "climate", "ai_link", "corporate_power", "economic_competitiveness", "other"]
BIN_FIELDS = ["mentions_ai"] + [f"reason_{r}" for r in REASONS]
ALL_FIELDS = MC_FIELDS + BIN_FIELDS
CORE = ["relevant", "stance", "framing", "awareness"]
PARENT_MAX_CHARS = 800  # same as scripts/05_pilot_batch.py

TASK_PROMPT = (
    "Code one Reddit comment (with its thread title, subreddit, month, parent text and any "
    "quoted text as context) for a social-science study of how online communities perceive "
    "data centers. The codes are: whether the comment is about data centers (relevant), the "
    "commenter's stance toward data centers, the reasons they give (multi-label), the "
    "geographic framing, what the comment reveals about the commenter's familiarity with data "
    "centers (awareness), whether it mentions AI, and the coder's confidence. The labels feed "
    "statistical analysis, so the categories must be mutually exclusive, applied consistently "
    "by different coders and by repeated runs of the same model, and decidable from the "
    "comment text."
)


# ----------------------------------------------------------------------------- helpers
def load_dotenv():
    f = ROOT / ".env"
    if f.exists():
        for line in f.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                k, v = line.split("=", 1)
                os.environ.setdefault(k.strip(), v.strip().strip('"').strip("'"))
    if not os.environ.get("ANTHROPIC_API_KEY"):
        sys.exit("No ANTHROPIC_API_KEY: export it or put it in the git-ignored .env in the project root.")


def user_message(row):
    month = (row.get("month") or "")[:7]
    parent = (row.get("context_parent") or "")[:PARENT_MAX_CHARS]
    parts = ["Thread: {} (r/{}, {})".format(row["post_title"], row["community"], month),
             "Replying to: {}".format(parent)]
    if (row.get("quoted_text") or "").strip():
        parts.append("Quoted (NOT the commenter's own words): {}".format(row["quoted_text"]))
    parts.append("Comment: {}".format(row["own_text"]))
    return "\n".join(parts)


def read_csv(p):
    with open(p, encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def code_of(label):
    """'neutral_mixed: describes, asks...' -> 'neutral_mixed'."""
    return label.split(":", 1)[0].strip() if label else ""


def truthy(v):
    return str(v).strip().lower() in {"1", "true", "t", "yes", "y", "met"}


def load_rubric(path):
    from autorubric import Rubric
    return Rubric.from_file(str(path))


def llm(model, effort=None, max_tokens=4096, timeout=120.0):
    from autorubric import LLMConfig
    kw = {"model": model, "max_parallel_requests": 8, "max_tokens": max_tokens, "timeout": timeout}
    if effort:
        kw["thinking"] = effort
    return LLMConfig(**kw)


def build_dataset(rubric, rows, labels=None):
    """Rows of the pilot sample -> RubricDataset; labels (doc_id -> row) add ground truth."""
    from autorubric import CriterionVerdict, RubricDataset
    from autorubric.dataset import DataItem
    ds = RubricDataset(prompt=TASK_PROMPT, rubric=rubric, name="datacenter-codebook")
    for r in rows:
        gt = None
        if labels is not None:
            lab = labels[r["doc_id"]]
            gt = []
            for c in rubric.rubric:
                if c.is_multi_choice:
                    want = lab[c.name].strip()
                    match = [o.label for o in c.options if code_of(o.label) == want]
                    if not match:
                        sys.exit(f"{r['doc_id']}: '{want}' is not an option of {c.name}")
                    gt.append(match[0])
                else:
                    gt.append(CriterionVerdict.MET if truthy(lab.get(c.name, "")) else CriterionVerdict.UNMET)
        ds.items.append(DataItem(submission=user_message(r), description=r["doc_id"], ground_truth=gt))
    return ds


def cr_fields(cr):
    """(name, weight, verdict str, reason, multi-choice label) for a plain or ensemble criterion report."""
    crit = getattr(cr, "criterion", None) or cr
    verdict = getattr(cr, "final_verdict", None) if hasattr(cr, "final_verdict") else getattr(cr, "verdict", None)
    mc = getattr(cr, "final_multi_choice_verdict", None) if hasattr(cr, "final_multi_choice_verdict") \
        else getattr(cr, "multi_choice_verdict", None)
    reason = getattr(cr, "final_reason", None) if hasattr(cr, "final_reason") else getattr(cr, "reason", None)
    v = str(getattr(verdict, "value", verdict) or "").upper()
    return crit.name, crit.weight, v, reason, (mc.selected_label if mc is not None else None), mc is not None


def report_to_labels(report):
    out = {}
    for cr in report.report or []:
        name, _, v, _, label, is_mc = cr_fields(cr)
        out[name] = code_of(label or "") if is_mc else {"MET": "1", "UNMET": "0"}.get(v, "NA")
    return out


def write_labels(path, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["doc_id"] + ALL_FIELDS, extrasaction="ignore")
        w.writeheader()
        w.writerows(rows)
    print(f"wrote {len(rows)} rows -> {path}")


def load_labels(p):
    p = Path(p)
    if p.is_dir():
        p = p / "labels.csv"
    rows = read_csv(p)
    for r in rows:  # hand-label sheets may use 1/blank or TRUE/FALSE for flags
        for f in BIN_FIELDS:
            if f in r:
                r[f] = "1" if truthy(r[f]) else "0"
    return {r["doc_id"]: r for r in rows}


# ----------------------------------------------------------------------------- commands
async def cmd_meta(a):
    from autorubric.meta import evaluate_rubric_in_context
    load_dotenv()
    rubric = load_rubric(a.rubric)
    out = Path(a.out or Path(a.rubric).with_suffix("")).with_suffix("")
    res = await evaluate_rubric_in_context(
        rubric, task_prompt=TASK_PROMPT, llm_config=llm(a.model, a.effort),
        display="html", output_html_path=str(out) + "_meta.html")
    issues = []
    for cr in res.report or []:
        name, weight, v, reason, _, _ = cr_fields(cr)
        flagged = (weight > 0 and v == "UNMET") or (weight < 0 and v == "MET")
        issues.append({"meta_criterion": name, "weight": weight, "verdict": v,
                       "is_issue": flagged, "reason": reason})
    Path(str(out) + "_meta.json").write_text(json.dumps(
        {"score": res.score, "issues": issues}, indent=2, ensure_ascii=False))
    print(f"meta-rubric score {res.score}; {sum(i['is_issue'] for i in issues)} issues; "
          f"report {out}_meta.html, details {out}_meta.json")


async def cmd_grade(a):
    from autorubric import FewShotConfig, evaluate
    from autorubric.graders import CriterionGrader
    load_dotenv()
    rubric = load_rubric(a.rubric)
    rows = read_csv(ROOT / a.sample)
    if a.ids:
        keep = [l.strip() for l in open(a.ids) if l.strip()]
        by = {r["doc_id"]: r for r in rows}
        rows = [by[i] for i in keep if i in by]
    elif a.n:
        rows = rows[: a.n]
    kw = {}
    if a.fewshot:
        labels = load_labels(a.fewshot)
        train_ids = set(labels) - {r["doc_id"] for r in rows}  # never show a test item as an example
        # a labeled row that carries its own comment text (own_text, post_title, ...) is used
        # as is, e.g. the codebook's worked examples; otherwise its text comes from the sample
        all_rows = {r["doc_id"]: r for r in read_csv(ROOT / a.sample)}
        train_rows = [labels[i] if labels[i].get("own_text") else all_rows[i]
                      for i in sorted(train_ids) if labels[i].get("own_text") or i in all_rows]
        kw["training_data"] = build_dataset(rubric, train_rows, labels)
        kw["few_shot_config"] = FewShotConfig(n_examples=a.n_examples, balance_verdicts=True,
                                              include_reason=False, seed=a.seed)
        print(f"few-shot pool: {len(train_rows)} hand-labeled comments, {a.n_examples} shown per call")
    grader = CriterionGrader(judge_model_config=llm(a.model, a.effort), llm_calls="per_item",
                             seed=a.seed, **kw)
    ds = build_dataset(rubric, rows)
    out = Path(a.out)
    res = await evaluate(ds, grader, show_progress=True, experiment_name=out.name,
                         experiments_dir=str(out.parent / "_autorubric_experiments"))
    labeled = []
    for ir in res.item_results:
        lab = {"doc_id": ir.item.description}
        if ir.error is None:
            lab.update(report_to_labels(ir.report))
        labeled.append(lab)
    write_labels(out / "labels.csv", labeled)
    cost = getattr(res, "total_cost", None)
    if cost is not None:
        print(f"cost: ${cost:.3f}")


def cmd_pilot(a):
    rows = []
    for line in open(Path(a.run_dir) / "results.jsonl", encoding="utf-8"):
        r = json.loads(line)
        if r.get("type") != "succeeded":
            continue
        try:
            lab = json.loads(r["text"])
        except (json.JSONDecodeError, KeyError):
            continue
        row = {"doc_id": r["custom_id"], **{f: lab.get(f, "") for f in MC_FIELDS}}
        row["mentions_ai"] = "1" if lab.get("mentions_ai") else "0"
        for k in REASONS:
            row[f"reason_{k}"] = "1" if k in (lab.get("reasons") or []) else "0"
        rows.append(row)
    write_labels(Path(a.out) / "labels.csv", rows)


def cmd_agree(a):
    runs = {}
    for i, p in enumerate(a.runs):
        name = Path(p).name if Path(p).is_dir() else Path(p).stem
        runs[name if name not in runs else f"{name}#{i + 1}"] = load_labels(p)
    names = list(runs)
    common = set.intersection(*(set(v) for v in runs.values()))
    print(f"{len(common)} comments in all of: {', '.join(names)}\n")
    fields = [f for f in ALL_FIELDS if all(f in next(iter(v.values())) for v in runs.values())]
    for x, y in combinations(names, 2):
        print(f"== {x} vs {y}")
        for f in fields:
            same = sum(runs[x][d][f] == runs[y][d][f] for d in common)
            print(f"  {f:22s} {same / len(common):6.1%}")
        core = sum(all(runs[x][d][f] == runs[y][d][f] for f in CORE) for d in common)
        print(f"  {'ALL 4 CORE':22s} {core / len(common):6.1%}\n")
        if a.confusions:
            from collections import Counter
            for f in CORE:
                c = Counter((runs[x][d][f], runs[y][d][f]) for d in common if runs[x][d][f] != runs[y][d][f])
                if c:
                    print(f"  {f} disagreements: " + "; ".join(f"{p}->{q} {n}" for (p, q), n in c.most_common(5)))
            print()


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sp = ap.add_subparsers(dest="cmd", required=True)
    m = sp.add_parser("meta")
    m.add_argument("--rubric", required=True)
    m.add_argument("--model", default="anthropic/claude-sonnet-5-5")
    m.add_argument("--effort", default=None, help="thinking level: low/medium/high")
    m.add_argument("--out", default=None)
    g = sp.add_parser("grade")
    g.add_argument("--rubric", required=True)
    g.add_argument("--model", default="anthropic/claude-haiku-5-5")
    g.add_argument("--effort", default=None)
    g.add_argument("--sample", default="data/pilot/pilot_sample.csv")
    g.add_argument("--ids", help="file with one doc_id per line")
    g.add_argument("--n", type=int, help="first N comments of the sample")
    g.add_argument("--fewshot", help="hand-labeled CSV (doc_id + field columns) for few-shot examples")
    g.add_argument("--n-examples", type=int, default=8)
    g.add_argument("--seed", type=int, default=42)
    g.add_argument("--out", required=True)
    p = sp.add_parser("pilot")
    p.add_argument("run_dir")
    p.add_argument("out")
    ag = sp.add_parser("agree")
    ag.add_argument("runs", nargs="+")
    ag.add_argument("--confusions", action="store_true")
    a = ap.parse_args()
    if a.cmd == "meta":
        asyncio.run(cmd_meta(a))
    elif a.cmd == "grade":
        asyncio.run(cmd_grade(a))
    elif a.cmd == "pilot":
        cmd_pilot(a)
    else:
        cmd_agree(a)


if __name__ == "__main__":
    main()
