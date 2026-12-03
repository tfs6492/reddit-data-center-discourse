"""Iteratively improve the codebook rubric: category definitions AND decision rules.

Autorubric's own improve_rubric() only rewrites each criterion's question and weight: it
never changes the rubric's guidelines (our decision rules), and in its default mode it drops
multi-choice options. Our ambiguity lives in exactly those parts, so this script keeps
Autorubric's loop design but lets the reviser edit them:

  each iteration
    1. meta-rubric check (Autorubric's in-context meta-rubric) -> list of issues
    2. code the validation comments with two or more judges (one call per comment)
       -> per-field agreement between the judges, and the comments they disagree on.
       The validation comments are split in half: the reviser only sees disagreements
       from the "tune" half, and acceptance is judged on the unseen "check" half, so a
       revision cannot win by memorising specific comments
    3. a revision model rewrites guidelines and option definitions from 1 and 2.
       Field names and option codes are frozen, so the output schema never changes.
    4. keep the revision only if core-field agreement does not drop (Pareto rule,
       as in Autorubric) ; otherwise retry from the best rubric so far

Agreement between judges is a reliability signal, NOT accuracy: two models can agree on
the same wrong label. Only the human gold set can show accuracy.

Usage (from the project root, ANTHROPIC_API_KEY in the environment or .env):
  python autorubric/improve_codebook.py --rubric autorubric/rubric_v1.json --n 120 \
      --iterations 3 --out autorubric/improve_run1
  Judges default to Haiku 5.5 twice (= run-to-run agreement, the pilot's metric);
  use --judges anthropic/claude-haiku-5-5 anthropic/claude-sonnet-5-5 for cross-model.
"""
import argparse
import asyncio
import json
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import run_autorubric as ra  # noqa: E402

REVISION_SYSTEM = """\
You revise a content-analysis codebook that an LLM applies to Reddit comments about data \
centers. The labels feed statistical analysis, so the goal is that different coders, and \
repeated runs of the same model, choose the same category for the same comment, while the \
categories keep their research meaning.
You may rewrite: the guidelines (general instructions and numbered decision rules) and the \
definition text of each option. You may add tie-break rules and short inline examples.
You must NOT: rename, add or remove fields; rename, add or remove option codes (the part \
before the first colon in each option label); change what a category is meant to capture."""

REVISION_USER = """\
## Current codebook (JSON)
{rubric}

## Problems found by an automated rubric-quality review
{issues}

## Where independent coders disagreed on real comments
Agreement by field: {agreement}
Disagreements (comment, then coder A -> coder B):
{examples}

## Revision history
{history}

## Your task
Revise the guidelines and option definitions to remove the ambiguity that produces these \
disagreements, focusing on the boundaries that flip most often. Prefer a concrete test the \
coder can apply to the comment text ("if the comment contains no evaluative word about data \
centers or their effects, ...") over adjectives. Keep it concise: do not let the codebook \
grow by more than about 30%. Do not tailor rules to single comments.

Return ONLY the full revised codebook as one JSON object with the same structure \
("guidelines" string and "criteria" list, every criterion with the same name, weight, \
requirement or revised requirement, scale_type and options with the same codes)."""


def option_codes(rubric_dict):
    return {c["name"]: [ra.code_of(o["label"]) for o in c.get("options", [])]
            for c in rubric_dict["criteria"]}


def check_frozen(old, new):
    """Raise if the revision changed field names or option codes."""
    if [c["name"] for c in old["criteria"]] != [c["name"] for c in new["criteria"]]:
        raise ValueError("fields were renamed, added or removed")
    if option_codes(old) != option_codes(new):
        raise ValueError("option codes were changed")
    if not isinstance(new.get("guidelines"), str):
        raise ValueError("guidelines missing")


# Meta-rubric criteria written for scoring rubrics that do not apply to a classification
# codebook (we never use weights or the aggregate score; the off-topic cascade and the
# confidence field depend on other fields by design; many reason flags are inherent).
IGNORED_META = {"reasonable_count", "balanced_weights", "appropriate_emphasis", "no_negative_criteria",
                "independently_verifiable", "distinguishes_quality", "avoids_trivial",
                "verbosity_rewarding", "counting_dependent", "excessive_overlap"}


async def meta_issues(rubric, model):
    from autorubric.meta import evaluate_rubric_in_context
    res = await evaluate_rubric_in_context(rubric, task_prompt=ra.TASK_PROMPT, llm_config=ra.llm(model))
    issues = []
    for cr in res.report or []:
        name, weight, v, reason, _, _ = ra.cr_fields(cr)
        if name not in IGNORED_META and ((weight > 0 and v == "UNMET") or (weight < 0 and v == "MET")):
            issues.append(f"- {name}: {reason}")
    return res.score, issues


async def code_with(rubric, rows, model, seed, tag, out_dir):
    from autorubric import evaluate
    from autorubric.graders import CriterionGrader
    grader = CriterionGrader(judge_model_config=ra.llm(model), llm_calls="per_item", seed=seed)
    res = await evaluate(ra.build_dataset(rubric, rows), grader, show_progress=False,
                         experiment_name=tag, experiments_dir=str(out_dir / "_experiments"))
    labels = {}
    for ir in res.item_results:
        if ir.error is None:
            labels[ir.item.description] = ra.report_to_labels(ir.report)
    return labels


def agreement(runs, rows):
    a, b = runs[0], runs[1]
    ids = [r["doc_id"] for r in rows if r["doc_id"] in a and r["doc_id"] in b]
    per = {f: sum(a[d][f] == b[d][f] for d in ids) / max(len(ids), 1) for f in ra.CORE}
    per["all_core"] = sum(all(a[d][f] == b[d][f] for f in ra.CORE) for d in ids) / max(len(ids), 1)
    by = {r["doc_id"]: r for r in rows}
    ex, flips = [], Counter()
    for d in ids:
        diff = [f for f in ra.CORE if a[d][f] != b[d][f]]
        for f in diff:
            flips[(f, *sorted([a[d][f], b[d][f]]))] += 1
        if diff:
            ex.append("* " + ra.user_message(by[d]).replace("\n", " | ")[:700] + "\n  " +
                      "; ".join(f"{f}: {a[d][f]} -> {b[d][f]}" for f in diff))
    return per, ex, flips


async def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=__import__("argparse").RawDescriptionHelpFormatter)
    ap.add_argument("--rubric", required=True)
    ap.add_argument("--sample", default="autorubric/val_sample.csv")
    ap.add_argument("--ids", help="validation doc_ids, one per line (default: first --n)")
    ap.add_argument("--n", type=int, default=100)
    ap.add_argument("--judges", nargs="+", default=["anthropic/claude-haiku-5-5"] * 2)
    ap.add_argument("--meta-model", default="anthropic/claude-sonnet-5-5")
    ap.add_argument("--revision-model", default="anthropic/claude-sonnet-5-5")
    ap.add_argument("--iterations", type=int, default=3)
    ap.add_argument("--max-examples", type=int, default=25)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()
    ra.load_dotenv()
    from autorubric import Rubric
    from autorubric.llm import LLMClient

    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    rows = ra.read_csv(ra.ROOT / a.sample)
    if a.ids:
        keep = [l.strip() for l in open(a.ids) if l.strip()]
        by = {r["doc_id"]: r for r in rows}
        rows = [by[i] for i in keep if i in by]
    else:
        rows = rows[: a.n]
    import random
    shuffled = rows[:]
    random.Random(7).shuffle(shuffled)
    tune, check = shuffled[: len(rows) // 2], shuffled[len(rows) // 2:]
    print(f"{len(rows)} validation comments ({len(tune)} tune, {len(check)} check); "
          f"judges: {', '.join(a.judges)}")

    current = json.loads(Path(a.rubric).read_text())
    best, best_agree, history, log = current, None, [], []
    for it in range(a.iterations + 1):
        rubric = Rubric.from_dict(current)
        (out / f"rubric_iter{it:02d}.json").write_text(json.dumps(current, indent=2, ensure_ascii=False))
        score, issues = await meta_issues(rubric, a.meta_model)
        runs = [await code_with(rubric, rows, m, seed=100 + j, tag=f"iter{it:02d}_judge{j}", out_dir=out)
                for j, m in enumerate(a.judges)]
        for j, labels in enumerate(runs):
            ra.write_labels(out / f"iter{it:02d}_judge{j}" / "labels.csv",
                            [{"doc_id": d, **v} for d, v in labels.items()])
        per, ex, flips = agreement(runs, tune)
        per_check, _, _ = agreement(runs, check)
        entry = {"iteration": it, "meta_score": score, "n_issues": len(issues),
                 "agreement_tune": per, "agreement_check": per_check,
                 "top_flips": [f"{k[0]}: {k[1]} / {k[2]} x{n}" for k, n in flips.most_common(8)]}
        accepted = best_agree is None or per_check["all_core"] >= best_agree
        entry["accepted"] = accepted
        if accepted:
            best, best_agree = current, per_check["all_core"]
        log.append(entry)
        print(json.dumps(entry, indent=1))
        (out / "log.json").write_text(json.dumps(log, indent=2, ensure_ascii=False))
        if it == a.iterations:
            break
        history.append(f"iteration {it}: meta score {score}, core agreement {per_check['all_core']:.1%}"
                       + ("" if accepted else " (REJECTED: agreement fell; revising the best version again)"))
        base = best
        prompt = REVISION_USER.format(
            rubric=json.dumps(base, indent=2, ensure_ascii=False),
            issues="\n".join(issues) or "(none)",
            agreement=", ".join(f"{k} {v:.1%}" for k, v in per.items()),
            examples="\n".join(ex[: a.max_examples]) or "(none)",
            history="\n".join(history))
        client = LLMClient(ra.llm(a.revision_model, max_tokens=16000, timeout=600.0))
        for attempt in range(3):
            text = await client.generate(REVISION_SYSTEM, prompt, use_cache=False)
            try:
                new = json.loads(text[text.find("{"): text.rfind("}") + 1])
                check_frozen(base, new)
                Rubric.from_dict(new)
                break
            except (ValueError, json.JSONDecodeError) as e:
                print(f"revision attempt {attempt + 1} rejected: {e}")
        else:
            print("no valid revision; stopping")
            break
        current = new

    (out / "rubric_best.json").write_text(json.dumps(best, indent=2, ensure_ascii=False))
    print(f"best rubric (check-half core agreement {best_agree:.1%}) -> {out / 'rubric_best.json'}")


if __name__ == "__main__":
    asyncio.run(main())
