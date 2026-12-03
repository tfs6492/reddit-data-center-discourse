"""Draw the validation sample for the codebook-improvement loop.

Pool = annotation-eligible comments, the same filter as scripts/04 and 06 (canonical,
not very short, not media-only, not likely non-English). Strata = period x
community_group x mentions_dc, equal allocation (capped by stratum size), so rare
strata and comments without the word "data center" are well represented.

Excludes any doc_id listed in the optional exclusion files (the pilot sample and the
gold TEST split must not be used for prompt tuning). Pass them when available:
  python autorubric/make_val_sample.py data/clean/reddit_comments_clean.csv \
      --exclude data/pilot/pilot_sample.csv data/gold/gold_master.csv --n 120
For gold_master.csv only rows with split == "test" are excluded (dev may be tuned on).
"""
import argparse, csv, random
from collections import defaultdict
from pathlib import Path

ap = argparse.ArgumentParser()
ap.add_argument("clean_csv")
ap.add_argument("--exclude", nargs="*", default=[])
ap.add_argument("--n", type=int, default=120)
ap.add_argument("--seed", type=int, default=20261202)
ap.add_argument("--out", default=str(Path(__file__).with_name("val_sample.csv")))
a = ap.parse_args()

excl = set()
for p in a.exclude:
    if Path(p).exists():
        for r in csv.DictReader(open(p, encoding="utf-8-sig")):
            if "split" not in r or r["split"] == "test":
                excl.add(r["doc_id"])
    else:
        print(f"warning: {p} not found, not excluded")

def period(y):
    y = int(y); return "2020-23" if y <= 2023 else str(y) if y <= 2025 else "2026"

strata = defaultdict(list)
cols = None
for r in csv.DictReader(open(a.clean_csv, encoding="utf-8-sig")):
    cols = cols or list(r)
    if (r["is_canonical_dup"] == "TRUE" and r["is_very_short"] != "TRUE" and r["is_media_only"] != "TRUE"
            and r["likely_non_english"] != "TRUE" and r["doc_id"] not in excl):
        strata[(period(r["year"]), r["community_group"], r["mentions_dc"])].append(r)

rng = random.Random(a.seed)
alloc = {k: 0 for k in strata}
left = a.n
while left > 0:  # round-robin equal allocation, capped at stratum size
    open_k = [k for k in sorted(strata) if alloc[k] < len(strata[k])]
    if not open_k: break
    for k in open_k:
        if left == 0: break
        alloc[k] += 1; left -= 1
sample = []
for k in sorted(strata):
    for r in rng.sample(strata[k], alloc[k]):
        r["stratum"] = " | ".join(k); sample.append(r)
rng.shuffle(sample)
keep = ["doc_id", "stratum", "community", "community_group", "month", "year", "mentions_dc", "mentions_ai",
        "post_title", "context_parent", "quoted_text", "own_text"]
with open(a.out, "w", newline="", encoding="utf-8") as f:
    w = csv.DictWriter(f, fieldnames=keep, extrasaction="ignore"); w.writeheader(); w.writerows(sample)
print(f"pool {sum(map(len, strata.values()))} comments in {len(strata)} strata; "
      f"excluded {len(excl)} ids; wrote {len(sample)} -> {a.out}")
