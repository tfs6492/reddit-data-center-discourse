#!/usr/bin/env python3
"""
09_run_batches.py - annotate any set of comments (full corpus, gold dev/test, replicate runs)
with Claude through SEVERAL Message Batches, then merge, retry, export and combine.

Each run lives in its own directory (e.g. data/runs/full_r1). Typical full-corpus run:

  python3 scripts/09_run_batches.py build  --run-dir data/runs/full_r1          # offline
  python3 scripts/09_run_batches.py submit --run-dir data/runs/full_r1          # API key, billable
  python3 scripts/09_run_batches.py status --run-dir data/runs/full_r1 --wait   # API key
  python3 scripts/09_run_batches.py fetch  --run-dir data/runs/full_r1          # API key
  python3 scripts/09_run_batches.py submit --run-dir data/runs/full_r1 --retry  # only if fetch reported failures
  python3 scripts/09_run_batches.py export --run-dir data/runs/full_r1 --propagate-dups   # offline -> labels.csv
  python3 scripts/05_pilot_batch.py --dir data/runs/full_r1 analyze             # offline cache/cost report

Gold-set runs (prompt tuning on dev, final score on test):

  python3 scripts/09_run_batches.py build --input data/gold/gold_master.csv --split dev --run-dir data/runs/gold_dev_v1
  ... submit / status / fetch / export as above, then:
  Rscript scripts/08_score_model.R --labels data/runs/gold_dev_v1/labels.csv --split dev

Replicate runs for the no-human contingency (plan section 10), or a 10% replicate subsample:

  python3 scripts/09_run_batches.py build --run-dir data/runs/sub_r2 --sample 8269 --seed 2026

  python3 scripts/09_run_batches.py combine --runs data/runs/full_r1 data/runs/full_r2 data/runs/full_r3 --out data/runs/full_combined

API key: only submit/status/fetch call the API (see scripts/05_pilot_batch.py for how to
provide it: environment variable or the git-ignored .env file). Python 3.9+.
"""
import argparse
import csv
import glob
import hashlib
import importlib.util
import json
import random
import sys
import time
from collections import Counter, defaultdict
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("pilot", ROOT / "scripts" / "05_pilot_batch.py")
pilot = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(pilot)          # reuse prompt assembly, prices, client and key handling

csv.field_size_limit(sys.maxsize)
SCHEMA = json.loads(pilot.SCHEMA_FILE.read_text(encoding="utf-8"))
FIELDS = list(SCHEMA["properties"])
REASONS = SCHEMA["properties"]["reasons"]["items"]["enum"]
CORE = ["relevant", "stance", "framing", "awareness"]
MAX_REQUESTS_PER_BATCH = 100000


# ----------------------------------------------------------------------------- helpers
def now():
    return datetime.now(timezone.utc).isoformat()


def load_meta(run_dir):
    f = Path(run_dir) / "run_meta.json"
    if not f.exists():
        sys.exit("No run_meta.json in {} - run `build` first.".format(run_dir))
    return json.loads(f.read_text())


def save_meta(run_dir, meta):
    (Path(run_dir) / "run_meta.json").write_text(json.dumps(meta, indent=2))


def all_batches(meta):
    return [c for c in meta["chunks"] if c.get("batch_id")] + meta.get("retry_chunks", [])


def validate(text):
    """Return the parsed label dict if `text` matches the schema exactly, else None."""
    try:
        obj = json.loads(text)
    except (ValueError, TypeError):
        return None
    if not isinstance(obj, dict) or set(obj) != set(FIELDS):
        return None
    for k, spec in SCHEMA["properties"].items():
        v = obj[k]
        if "enum" in spec and v not in spec["enum"]:
            return None
        if spec.get("type") == "array" and not (isinstance(v, list) and all(x in REASONS for x in v)):
            return None
        if spec.get("type") == "boolean" and not isinstance(v, bool):
            return None
    return obj


def eligible(row):
    """Annotation-eligible filter, applied only if the input has the cleaning flags."""
    need = {"is_canonical_dup": "TRUE", "is_very_short": "FALSE", "is_media_only": "FALSE", "likely_non_english": "FALSE"}
    return all(row.get(k, v) == v for k, v in need.items())


# ----------------------------------------------------------------------------- build
def cmd_build(a):
    run = Path(a.run_dir)
    run.mkdir(parents=True, exist_ok=True)
    if list(run.glob("requests_*.jsonl")) and not a.overwrite:
        sys.exit("{} already has requests. Use a new --run-dir, or --overwrite.".format(run))
    for f in run.glob("requests_*.jsonl"):
        f.unlink()
    prompt_file = Path(a.prompt_file)
    system_text = prompt_file.read_text(encoding="utf-8").strip()
    cache_control = {"type": "ephemeral"} if a.ttl == "5m" else {"type": "ephemeral", "ttl": "1h"}
    system = [{"type": "text", "text": system_text, "cache_control": cache_control}]

    with open(a.input, encoding="utf-8-sig", newline="") as f:
        rows = csv.DictReader(f)
        selected = []
        for r in rows:
            if not a.no_eligible_filter and not eligible(r):
                continue
            if a.split and r.get("split") != a.split:
                continue
            selected.append(r)
            if a.limit and len(selected) >= a.limit:
                break
    if not selected:
        sys.exit("No rows selected from {}.".format(a.input))
    if a.sample:
        if a.sample > len(selected):
            sys.exit("--sample {} is larger than the {} selected rows.".format(a.sample, len(selected)))
        selected = random.Random(a.seed).sample(selected, a.sample)
    ids = [r["doc_id"] for r in selected]
    if len(set(ids)) != len(ids):
        sys.exit("Duplicate doc_id values in the input.")

    n = len(selected)
    if a.n_batches:
        per_chunk = -(-n // a.n_batches)
    else:
        per_chunk = MAX_REQUESTS_PER_BATCH
    max_bytes = int(a.max_mb * 1e6)
    chunks, fh, cur_n, cur_bytes, user_tok = [], None, 0, 0, 0

    def open_chunk():
        name = "requests_{:03d}.jsonl".format(len(chunks) + 1)
        chunks.append({"file": name, "n": 0, "bytes": 0, "batch_id": None})
        return open(run / name, "w", encoding="utf-8")

    for r in selected:
        msg = pilot.user_message(r)
        user_tok += pilot.est_tokens(msg)
        line = json.dumps({"custom_id": r["doc_id"], "params": {
            "model": a.model, "max_tokens": a.max_tokens, "system": system,
            "messages": [{"role": "user", "content": msg}],
            "output_config": {"effort": a.effort, "format": {"type": "json_schema", "schema": SCHEMA}},
        }}, ensure_ascii=False) + "\n"
        b = len(line.encode("utf-8"))
        if fh is None or cur_n >= per_chunk or cur_bytes + b > max_bytes:
            if fh:
                fh.close()
            fh, cur_n, cur_bytes = open_chunk(), 0, 0
        fh.write(line)
        cur_n += 1
        cur_bytes += b
        chunks[-1]["n"] = cur_n
        chunks[-1]["bytes"] = cur_bytes
    fh.close()

    meta = {"model": a.model, "ttl": a.ttl, "effort": a.effort, "max_tokens": a.max_tokens,
            "input": str(a.input), "split": a.split, "n": n, "sample": a.sample, "seed": a.seed,
            "prompt_file": str(prompt_file), "prompt_sha256": hashlib.sha256(system_text.encode()).hexdigest()[:16],
            "est_system_tokens": pilot.est_tokens(system_text), "est_user_tokens_total": user_tok,
            "chunks": chunks, "retry_chunks": [], "built_at": now()}
    save_meta(run, meta)
    print("Built {} requests in {} batch file(s) -> {}".format(n, len(chunks), run))
    for c in chunks:
        print("  {}  {:>7,} requests  {:>7.1f} MB".format(c["file"], c["n"], c["bytes"] / 1e6))
    print("  model={} ttl={} effort={} prompt={} (sha {})".format(a.model, a.ttl, a.effort, prompt_file.name, meta["prompt_sha256"]))
    print("Next: python3 scripts/09_run_batches.py submit --run-dir {}".format(run))


# ----------------------------------------------------------------------------- submit
def estimate_cost(meta, n, user_tok):
    if meta["model"] not in pilot.PRICES:
        return None, None
    pi, po, rm = pilot.PRICES[meta["model"]]
    sys_tok = meta["est_system_tokens"] * 1.5      # the heuristic undercounted the prompt by ~50% in the pilot
    var_tok = user_tok / max(n, 1) * 1.25
    out_tok = 120
    d = pilot.BATCH_DISCOUNT
    expected = d * n * (var_tok * pi + sys_tok * pi * rm + out_tok * po) / 1e6
    worst = d * n * ((var_tok + sys_tok) * pi * pilot.WRITE_MULT[meta["ttl"]] + out_tok * po) / 1e6
    return expected, worst


def read_lines(path):
    with open(path, encoding="utf-8") as f:
        return [json.loads(line) for line in f if line.strip()]


def cmd_submit(a):
    run = Path(a.run_dir)
    meta = load_meta(run)
    if a.retry:
        f = run / "retry_requests.jsonl"
        if not f.exists():
            sys.exit("No retry_requests.jsonl - run `fetch` first (it writes one only if something failed).")
        todo = [{"file": f.name, "n": sum(1 for _ in open(f)), "retry": True}]
    else:
        todo = [c for c in meta["chunks"] if not c.get("batch_id")]
        if not todo:
            sys.exit("All batch files are already submitted. Use `status`.")
    n = sum(c["n"] for c in todo)
    exp, worst = estimate_cost(meta, n, meta["est_user_tokens_total"] * n / meta["n"])
    print("About to submit {} batch(es), {:,} requests, model {}, ttl {}.".format(len(todo), n, meta["model"], meta["ttl"]))
    if exp is not None:
        print("Rough cost: ~${:.2f} expected with caching; up to ~${:.2f} if caching never engages.".format(exp, worst))
    if not a.yes and input("Type 'yes' to submit: ").strip().lower() != "yes":
        sys.exit("Aborted.")
    client = pilot.get_client()
    for c in todo:
        reqs = read_lines(run / c["file"])
        batch = client.messages.batches.create(requests=reqs)
        if c.get("retry"):
            meta["retry_chunks"].append({"file": c["file"], "n": c["n"], "batch_id": batch.id, "submitted_at": now()})
            (run / c["file"]).rename(run / "retry_requests_submitted_{}.jsonl".format(len(meta["retry_chunks"])))
            meta["retry_chunks"][-1]["file"] = "retry_requests_submitted_{}.jsonl".format(len(meta["retry_chunks"]))
        else:
            c["batch_id"], c["submitted_at"] = batch.id, now()
        save_meta(run, meta)                         # record each id immediately: safe to re-run after a crash
        print("  submitted {} -> {} ({})".format(c["file"], batch.id, batch.processing_status))
    print("Next: python3 scripts/09_run_batches.py status --run-dir {} --wait".format(run))


# ----------------------------------------------------------------------------- status
def cmd_status(a):
    meta = load_meta(a.run_dir)
    batches = all_batches(meta)
    if not batches:
        sys.exit("Nothing submitted yet.")
    client = pilot.get_client()
    while True:
        ended = 0
        for c in batches:
            b = client.messages.batches.retrieve(c["batch_id"])
            k = b.request_counts
            ended += b.processing_status == "ended"
            print("{} {:<11} processing={} succeeded={} errored={} canceled={} expired={}".format(
                c["batch_id"], b.processing_status, k.processing, k.succeeded, k.errored, k.canceled, k.expired))
        if ended == len(batches) or not a.wait:
            break
        print("-- {}/{} batches ended; checking again in 60 s".format(ended, len(batches)))
        time.sleep(60)
    if ended == len(batches):
        print("All ended. Next: python3 scripts/09_run_batches.py fetch --run-dir {}".format(a.run_dir))


# ----------------------------------------------------------------------------- fetch
def merge_result(best, row):
    """Keep the best result per custom_id: a valid success beats anything; later retries win ties."""
    cur = best.get(row["custom_id"])
    if cur is None or not cur.get("valid"):
        best[row["custom_id"]] = row


def write_retry(run, meta, failed_ids):
    """Pull the original request lines for failed ids into retry_requests.jsonl."""
    failed = set(failed_ids)
    out = run / "retry_requests.jsonl"
    n = 0
    with open(out, "w", encoding="utf-8") as fh:
        for c in meta["chunks"]:
            with open(run / c["file"], encoding="utf-8") as f:
                for line in f:
                    if json.loads(line)["custom_id"] in failed:
                        fh.write(line)
                        n += 1
    return out, n


def cmd_fetch(a):
    run = Path(a.run_dir)
    meta = load_meta(run)
    batches = all_batches(meta)
    if not batches:
        sys.exit("Nothing submitted yet.")
    client = pilot.get_client()
    best, not_ended = {}, []
    for c in batches:                                   # original batches first, retries after
        b = client.messages.batches.retrieve(c["batch_id"])
        if b.processing_status != "ended":
            not_ended.append(c["batch_id"])
            continue
        for r in client.messages.batches.results(c["batch_id"]):
            row = {"custom_id": r.custom_id, "type": r.result.type, "batch_id": c["batch_id"]}
            if r.result.type == "succeeded":
                m = r.result.message
                row["stop_reason"] = m.stop_reason
                row["usage"] = m.usage.model_dump()
                row["text"] = next((x.text for x in m.content if x.type == "text"), "")
                row["valid"] = validate(row["text"]) is not None
            else:
                row["valid"] = False
            merge_result(best, row)
    if not_ended:
        print("WARNING: not ended yet, skipped: {}".format(", ".join(not_ended)))
    finish_fetch(run, meta, best)


def finish_fetch(run, meta, best):
    with open(run / "results.jsonl", "w", encoding="utf-8") as fh:
        for row in best.values():
            fh.write(json.dumps(row, ensure_ascii=False) + "\n")
    # compatibility with `05_pilot_batch.py --dir <run> analyze`
    (run / "batch_meta.json").write_text(json.dumps({"model": meta["model"], "ttl": meta["ttl"], "effort": meta["effort"],
                                                     "n": meta["n"], "batch_id": "multi"}, indent=2))
    all_ids = []
    for c in meta["chunks"]:
        with open(run / c["file"], encoding="utf-8") as f:
            all_ids.extend(json.loads(line)["custom_id"] for line in f)
    failed = [i for i in all_ids if not best.get(i, {}).get("valid")]
    kinds = Counter("missing" if i not in best else ("invalid output" if best[i]["type"] == "succeeded" else best[i]["type"])
                    for i in failed)
    print("Results: {:,} of {:,} requests have a valid label.".format(len(all_ids) - len(failed), len(all_ids)))
    if failed:
        out, n = write_retry(run, meta, failed)
        print("Failed or invalid: {:,} ({}). Wrote {} for a retry batch:".format(
            len(failed), ", ".join("{} {}".format(v, k) for k, v in kinds.items()), out.name))
        print("  python3 {} submit --run-dir {} --retry".format(meta.get("script", "scripts/09_run_batches.py"), run))
    else:
        stale = run / "retry_requests.jsonl"
        if stale.exists():
            stale.unlink()
        print("Nothing to retry. Next: python3 scripts/09_run_batches.py export --run-dir {}".format(run))


# ----------------------------------------------------------------------------- export
LABEL_COLS = ["doc_id", "valid", "relevant", "stance", "framing", "awareness", "mentions_ai", "confidence"] + \
             ["reason_" + r for r in REASONS] + ["stop_reason", "label_source", "model", "effort", "prompt_sha256"]


def label_row(doc_id, obj, meta, stop_reason, source):
    row = {"doc_id": doc_id, "valid": "TRUE" if obj else "FALSE", "stop_reason": stop_reason or "",
           "label_source": source, "model": meta["model"], "effort": meta["effort"], "prompt_sha256": meta["prompt_sha256"]}
    for k in ["relevant", "stance", "framing", "awareness", "confidence"]:
        row[k] = obj[k] if obj else ""
    row["mentions_ai"] = ("yes" if obj["mentions_ai"] else "no") if obj else ""
    for r in REASONS:
        row["reason_" + r] = ("1" if r in obj["reasons"] else "0") if obj else ""
    return row


def cmd_export(a):
    run = Path(a.run_dir)
    meta = load_meta(run)
    results = read_lines(run / "results.jsonl")
    out_rows = {}
    for r in results:
        obj = validate(r.get("text", "")) if r["type"] == "succeeded" else None
        out_rows[r["custom_id"]] = label_row(r["custom_id"], obj, meta, r.get("stop_reason"), "model")
    n_copied = 0
    if a.propagate_dups:
        clean = a.clean
        groups, members = {}, defaultdict(list)
        with open(clean, encoding="utf-8-sig", newline="") as f:
            for r in csv.DictReader(f):
                g = r.get("dup_group_id") or ""
                if not g:
                    continue
                if r.get("is_canonical_dup") == "TRUE":
                    groups[g] = r["doc_id"]
                else:
                    members[g].append(r["doc_id"])
        for g, canon in groups.items():
            if canon in out_rows:
                for d in members.get(g, []):
                    if d not in out_rows:
                        row = dict(out_rows[canon])
                        row.update({"doc_id": d, "label_source": "copied_from:" + canon})
                        out_rows[d] = row
                        n_copied += 1
    with open(run / "labels.csv", "w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=LABEL_COLS)
        w.writeheader()
        w.writerows(out_rows.values())
    valid = sum(r["valid"] == "TRUE" for r in out_rows.values())
    print("Wrote {}/labels.csv: {:,} rows ({:,} valid; {:,} copied to duplicate-text comments)".format(
        run, len(out_rows), valid, n_copied))


# ----------------------------------------------------------------------------- combine
def kripp_alpha_nominal(units):
    """units: list of lists of values (None = missing)."""
    o = defaultdict(float)
    for vals in units:
        v = [x for x in vals if x not in (None, "")]
        m = len(v)
        if m < 2:
            continue
        cnt = Counter(v)
        for c in cnt:
            for k in cnt:
                o[(c, k)] += (cnt[c] * (cnt[k] - (1 if c == k else 0))) / (m - 1)
    n_c = Counter()
    for (c, _k), val in o.items():
        n_c[c] += val
    n = sum(n_c.values())
    if n <= 1 or len(n_c) < 2:
        return 1.0 if len(n_c) == 1 else None
    d_o = (n - sum(o[(c, c)] for c in n_c)) / n
    d_e = (n * n - sum(v * v for v in n_c.values())) / (n * (n - 1))
    return None if d_e == 0 else 1 - d_o / d_e


def cmd_combine(a):
    runs = [Path(r) for r in a.runs]
    tables = []
    for r in runs:
        with open(r / "labels.csv", encoding="utf-8", newline="") as f:
            tables.append({row["doc_id"]: row for row in csv.DictReader(f)})
    ids = sorted(set().union(*[t.keys() for t in tables]))
    fields = ["relevant", "stance", "framing", "awareness", "mentions_ai", "confidence"] + ["reason_" + r for r in REASONS]
    out_dir = Path(a.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    combined, per_field_units = [], defaultdict(list)
    for d in ids:
        rows = [t.get(d) for t in tables]
        rows = [r if (r and r["valid"] == "TRUE") else None for r in rows]
        res = {"doc_id": d, "n_valid_runs": sum(r is not None for r in rows)}
        unstable = False
        for fld in fields:
            vals = [r[fld] if r else None for r in rows]
            per_field_units[fld].append(vals)
            present = [v for v in vals if v]
            top = Counter(present).most_common()
            if not top or (len(top) > 1 and top[0][1] == top[1][1]):
                res[fld] = ""                                    # no majority
            else:
                res[fld] = top[0][0] if top[0][1] * 2 > len(present) else ""
            if fld in CORE and len(set(present)) > 1:
                unstable = True
        res["unstable"] = "TRUE" if unstable else "FALSE"
        res["valid"] = "TRUE" if all(res[f] for f in CORE) else "FALSE"
        combined.append(res)
    cols = ["doc_id", "valid", "unstable", "n_valid_runs"] + fields
    with open(out_dir / "labels.csv", "w", encoding="utf-8", newline="") as f:
        w = csv.DictWriter(f, fieldnames=cols)
        w.writeheader()
        w.writerows(combined)
    with open(out_dir / "run_agreement.csv", "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f)
        w.writerow(["field", "alpha_across_runs", "share_unanimous"])
        print("Run-to-run agreement ({} runs):".format(len(runs)))
        for fld in fields:
            units = per_field_units[fld]
            full = [u for u in units if all(u)]
            unanimous = sum(len(set(u)) == 1 for u in full) / len(full) if full else float("nan")
            alpha = kripp_alpha_nominal(units)
            w.writerow([fld, "" if alpha is None else round(alpha, 4), round(unanimous, 4)])
            print("  {:<24} alpha {:>6}  unanimous {:.1%}".format(fld, "n/a" if alpha is None else "{:.3f}".format(alpha), unanimous))
    n_unstable = sum(r["unstable"] == "TRUE" for r in combined)
    print("Wrote {}/labels.csv ({:,} comments; {:,} unstable = runs disagree on a core field)".format(out_dir, len(combined), n_unstable))


# ----------------------------------------------------------------------------- main
def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)

    b = sub.add_parser("build", help="offline: write batch request files for a run")
    b.add_argument("--run-dir", required=True)
    b.add_argument("--input", default=str(ROOT / "data" / "clean" / "reddit_comments_clean.csv"))
    b.add_argument("--split", choices=["dev", "test"], help="only gold rows with this split (needs a `split` column)")
    b.add_argument("--no-eligible-filter", action="store_true", help="don't apply the annotation-eligible filter")
    b.add_argument("--model", default="claude-haiku-5-5")
    b.add_argument("--ttl", choices=["5m", "1h"], default="1h")
    b.add_argument("--effort", choices=["low", "medium", "high"], default="low")
    b.add_argument("--max-tokens", type=int, default=2048)
    b.add_argument("--prompt-file", default=str(pilot.PROMPT_FILE), help="system prompt (codebook) file")
    b.add_argument("--max-mb", type=float, default=200.0, help="max size per batch file (API limit 256 MB)")
    b.add_argument("--n-batches", type=int, default=0, help="split evenly into this many batches")
    b.add_argument("--limit", type=int, default=0, help="only the first N rows (smoke test)")
    b.add_argument("--sample", type=int, default=0, help="random sample of N rows (e.g. a replicate subsample)")
    b.add_argument("--seed", type=int, default=2026, help="seed for --sample (reuse it to get the same rows)")
    b.add_argument("--overwrite", action="store_true")
    b.set_defaults(fn=cmd_build)

    s = sub.add_parser("submit", help="send unsubmitted batch files (API key, billable)")
    s.add_argument("--run-dir", required=True)
    s.add_argument("--retry", action="store_true", help="submit retry_requests.jsonl written by fetch")
    s.add_argument("--yes", action="store_true")
    s.set_defaults(fn=cmd_submit)

    st = sub.add_parser("status", help="progress of every batch in the run (API key)")
    st.add_argument("--run-dir", required=True)
    st.add_argument("--wait", action="store_true")
    st.set_defaults(fn=cmd_status)

    f = sub.add_parser("fetch", help="download and merge results; write retry file (API key)")
    f.add_argument("--run-dir", required=True)
    f.set_defaults(fn=cmd_fetch)

    e = sub.add_parser("export", help="offline: results.jsonl -> labels.csv")
    e.add_argument("--run-dir", required=True)
    e.add_argument("--propagate-dups", action="store_true", help="copy labels to duplicate-text comments")
    e.add_argument("--clean", default=str(ROOT / "data" / "clean" / "reddit_comments_clean.csv"))
    e.set_defaults(fn=cmd_export)

    c = sub.add_parser("combine", help="offline: majority labels + agreement across replicate runs")
    c.add_argument("--runs", nargs="+", required=True)
    c.add_argument("--out", required=True)
    c.set_defaults(fn=cmd_combine)

    a = ap.parse_args()
    a.fn(a)


if __name__ == "__main__":
    main()
