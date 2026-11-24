#!/usr/bin/env python3
"""
10_compare_runs.py - run-to-run agreement between two (or more) annotation runs of the
SAME comments, from their results.jsonl files (written by `fetch` in 05_pilot_batch.py or
09_run_batches.py). Offline: no API key.

  python3 scripts/10_compare_runs.py data/pilot data/pilot_r2
  python3 scripts/10_compare_runs.py data/runs/full_r1 data/runs/full_r2 data/runs/full_r3 --out data/runs/agreement.csv

Per field it reports, over comments with a valid label in every run:
  - % identical, Krippendorff's alpha (nominal; Cohen-equivalent for two runs),
  - for reasons: per-flag alpha plus an "any reason differs" rate,
  - disagreement patterns for the core fields, and a Wilson 95% interval for % identical.
It also lists the comments where the runs disagree on a core field (`--examples N`).
This measures RELIABILITY (consistency), not validity: it can't see an error the model
makes the same way every time.
"""
import argparse
import csv
import importlib.util
import json
import math
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("rb", ROOT / "scripts" / "09_run_batches.py")
rb = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(rb)

FIELDS = ["relevant", "stance", "framing", "awareness", "mentions_ai", "confidence"]


def load_labels(run_dir):
    f = Path(run_dir) / "results.jsonl"
    out = {}
    with open(f, encoding="utf-8") as fh:
        for line in fh:
            if not line.strip():
                continue
            r = json.loads(line)
            if r.get("type") != "succeeded":
                continue
            obj = rb.validate(r.get("text", ""))
            if obj:
                out[r["custom_id"]] = obj
    return out


def wilson(k, n, z=1.96):
    if n == 0:
        return (float("nan"), float("nan"))
    p = k / n
    d = 1 + z * z / n
    c = p + z * z / (2 * n)
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))
    return ((c - h) / d, (c + h) / d)


def flat(obj, field):
    if field.startswith("reason_"):
        return "1" if field[7:] in obj["reasons"] else "0"
    v = obj[field]
    return ("yes" if v else "no") if field == "mentions_ai" else v


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("runs", nargs="+", help="run directories, each with a results.jsonl")
    ap.add_argument("--out", help="write the per-field table to this CSV")
    ap.add_argument("--examples", type=int, default=8, help="show up to N core-field disagreements")
    a = ap.parse_args()
    if len(a.runs) < 2:
        ap.error("need at least two runs")

    tables = [load_labels(r) for r in a.runs]
    for r, t in zip(a.runs, tables):
        print("{}: {} valid labels".format(r, len(t)))
    ids = sorted(set.intersection(*[set(t) for t in tables]))
    print("Compared on {} comments with a valid label in every run\n".format(len(ids)))
    if not ids:
        raise SystemExit("No comments in common.")

    reason_fields = ["reason_" + x for x in rb.REASONS]
    rows = []
    for fld in FIELDS + reason_fields:
        units = [[flat(t[i], fld) for t in tables] for i in ids]
        ident = sum(len(set(u)) == 1 for u in units)
        lo, hi = wilson(ident, len(ids))
        alpha = rb.kripp_alpha_nominal(units)
        rows.append({"field": fld, "n": len(ids), "pct_identical": ident / len(ids), "ci95_low": lo, "ci95_high": hi,
                     "alpha": "" if alpha is None else alpha})
    any_reason = sum(len({tuple(sorted(t[i]["reasons"])) for t in tables}) == 1 for i in ids)
    lo, hi = wilson(any_reason, len(ids))
    rows.append({"field": "reasons (whole set identical)", "n": len(ids), "pct_identical": any_reason / len(ids),
                 "ci95_low": lo, "ci95_high": hi, "alpha": ""})
    core_ok = sum(all(len({t[i][f] for t in tables}) == 1 for f in rb.CORE) for i in ids)
    lo, hi = wilson(core_ok, len(ids))
    rows.append({"field": "all 4 core fields identical", "n": len(ids), "pct_identical": core_ok / len(ids),
                 "ci95_low": lo, "ci95_high": hi, "alpha": ""})

    print("{:<34} {:>6} {:>10} {:>16} {:>8}".format("field", "n", "identical", "95% CI", "alpha"))
    for r in rows:
        al = "" if r["alpha"] == "" else "{:.3f}".format(r["alpha"])
        print("{:<34} {:>6} {:>9.1%} {:>7.1%}-{:<7.1%} {:>8}".format(
            r["field"], r["n"], r["pct_identical"], r["ci95_low"], r["ci95_high"], al))

    print("\nHow the disagreements look (first run -> second run), core fields:")
    for fld in rb.CORE:
        pairs = Counter((tables[0][i][fld], tables[1][i][fld]) for i in ids if tables[0][i][fld] != tables[1][i][fld])
        print("  {}: {} disagreements".format(fld, sum(pairs.values())))
        for (x, y), c in pairs.most_common(4):
            print("      {:<26} -> {:<26} {}".format(x, y, c))

    if a.examples:
        meta_text = {}
        src = Path(a.runs[0]) / "pilot_sample.csv"
        if src.exists():
            csv.field_size_limit(10 ** 9)
            with open(src, encoding="utf-8-sig", newline="") as fh:
                meta_text = {r["doc_id"]: r["own_text"] for r in csv.DictReader(fh)}
        bad = [i for i in ids if any(len({t[i][f] for t in tables}) > 1 for f in rb.CORE)]
        print("\nExamples where the runs disagree on a core field ({} shown of {}):".format(min(a.examples, len(bad)), len(bad)))
        for i in bad[:a.examples]:
            diffs = ["{}: {}".format(f, " / ".join(t[i][f] for t in tables)) for f in rb.CORE
                     if len({t[i][f] for t in tables}) > 1]
            txt = meta_text.get(i, "").replace("\n", " ")
            print("  [{}] {}".format(i, (txt[:110] + "...") if len(txt) > 110 else txt))
            print("        " + "; ".join(diffs))

    if a.out:
        with open(a.out, "w", encoding="utf-8", newline="") as fh:
            w = csv.DictWriter(fh, fieldnames=list(rows[0]))
            w.writeheader()
            w.writerows(rows)
        print("\nWrote", a.out)


if __name__ == "__main__":
    main()
