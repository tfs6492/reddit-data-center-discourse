#!/usr/bin/env python3
"""
14_apply_corrections.py
Apply data/gold/gold_corrections.csv to the coders' finished sheets without editing them.

Reads   data/gold/coding_sheet_<coder>_done.csv   (the coders' own labels, left untouched)
        data/gold/gold_corrections.csv            (item_id, annotator, field, old, new, tier, decided_by, note)
Writes  data/gold/coding_sheet_<coder>_resolved.csv

Every correction must name the value it replaces (`old`); if the sheet no longer holds that value
(a coder edited it since), the script stops instead of overwriting the coder's newer label.

Then merge the resolved sheets:
    python3 scripts/14_apply_corrections.py
    Rscript scripts/07_merge_gold.R --suffix _resolved
"""
import argparse
import csv
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(path):
    with open(path, encoding="utf-8-sig", newline="") as f:
        r = csv.DictReader(f)
        return r.fieldnames, list(r)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dir", default=str(ROOT / "data" / "gold"))
    ap.add_argument("--coders", default="ts,cm,gk")
    ap.add_argument("--corrections", default="gold_corrections.csv")
    a = ap.parse_args()
    gold = Path(a.dir)

    _, corr = read(gold / a.corrections)
    by_coder = {}
    for c in corr:
        by_coder.setdefault(c["annotator"], []).append(c)

    errors, total = [], 0
    for coder in a.coders.split(","):
        fields, rows = read(gold / f"coding_sheet_{coder}_done.csv")
        idx = {r["item_id"]: r for r in rows}
        n = 0
        for c in by_coder.get(coder, []):
            row = idx.get(c["item_id"])
            if row is None:
                errors.append(f"{coder} {c['item_id']}: item not in sheet")
                continue
            if c["field"] not in fields:
                errors.append(f"{coder} {c['item_id']}: unknown field {c['field']}")
                continue
            if (row[c["field"]] or "") != (c["old"] or ""):
                errors.append(f"{coder} {c['item_id']} {c['field']}: sheet has {row[c['field']]!r}, correction expects {c['old']!r}")
                continue
            row[c["field"]] = c["new"]
            n += 1
        out = gold / f"coding_sheet_{coder}_resolved.csv"
        with open(out, "w", encoding="utf-8", newline="") as f:
            w = csv.DictWriter(f, fieldnames=fields, quoting=csv.QUOTE_MINIMAL)
            w.writeheader()
            w.writerows(rows)
        print(f"{coder}: {n} corrections applied -> {out.relative_to(ROOT)}")
        total += n

    if errors:
        print(f"\n{len(errors)} corrections NOT applied (sheet changed since the correction was written):", file=sys.stderr)
        for e in errors:
            print("  " + e, file=sys.stderr)
        sys.exit(1)
    print(f"total: {total}")


if __name__ == "__main__":
    main()
