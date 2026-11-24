#!/usr/bin/env python3
"""
05_pilot_batch.py - run the 500-comment annotation pilot as ONE Message Batch and
measure prompt-cache behaviour from the usage data.

Workflow (run from the project root):

  Rscript scripts/04_build_pilot_sample.R           # -> data/pilot/pilot_sample.csv
  python3 scripts/05_pilot_batch.py build           # offline: writes requests.jsonl, no API key
  python3 scripts/05_pilot_batch.py submit          # needs API key; asks for confirmation
  python3 scripts/05_pilot_batch.py status --wait   # needs API key; polls until ended
  python3 scripts/05_pilot_batch.py fetch           # needs API key; saves results.jsonl
  python3 scripts/05_pilot_batch.py analyze         # offline: cache hit rate, cost, verdict

API KEY: only `submit`, `status` and `fetch` talk to the API. Provide the key
either as an environment variable in your own terminal

    export ANTHROPIC_API_KEY="sk-ant-..."

or in a file named `.env` in the project root containing the single line
ANTHROPIC_API_KEY=sk-ant-...   (`.env` is git-ignored). Never paste it into chat
or commit it. `build` and `analyze` never need it.

Compatible with Python 3.9+; needs the `anthropic` package (pip install anthropic).
"""
import argparse
import csv
import json
import os
import statistics
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_DIR = ROOT / "data" / "pilot"
PROMPT_FILE = ROOT / "annotation" / "codebook_system_prompt.md"
SCHEMA_FILE = ROOT / "annotation" / "annotation_schema.json"

FULL_CORPUS_N = 82693          # annotation-eligible comments (scripts/01_clean_reddit.R)
CHARS_PER_TOKEN = 3.5          # heuristic, same as the R cost scripts
PARENT_MAX_CHARS = 800
MIN_CACHEABLE_TOKENS = 512     # per shared prompt-caching docs for the 5.5 models; verify

# Standard (non-batch) USD per 1M tokens: (input, output, cache_read_multiplier).
# Source: Anthropic first-party rates cached 2026-11-03 - re-check the live price page.
# Cache-read multipliers: Opus 5.5 / Sonnet 5.5 = 0.05x (from their published cache-read
# prices). Haiku 5.5 = 0.10x (pricing page: cache hits $0.01/MTok on $0.10 input), confirmed 2026-11-24.
PRICES = {
    "claude-haiku-5-5": (0.10, 0.50, 0.10),
    "claude-sonnet-5-5": (2.00, 10.00, 0.05),
    "claude-opus-5-5": (4.00, 20.00, 0.05),
    "claude-fable-5-2": (8.00, 40.00, 0.025),
}
BATCH_DISCOUNT = 0.5
WRITE_MULT = {"5m": 1.25, "1h": 2.0}


# ----------------------------------------------------------------------------- helpers
def load_dotenv():
    """Minimal .env loader (KEY=VALUE per line); never overrides real env vars."""
    f = ROOT / ".env"
    if not f.exists():
        return
    for line in f.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        os.environ.setdefault(k.strip(), v.strip().strip('"').strip("'"))


def get_client():
    load_dotenv()
    if not (os.environ.get("ANTHROPIC_API_KEY") or os.environ.get("ANTHROPIC_AUTH_TOKEN")):
        sys.exit(
            "No API key found. Set ANTHROPIC_API_KEY in your terminal "
            "(export ANTHROPIC_API_KEY=...) or put ANTHROPIC_API_KEY=... in the "
            "git-ignored .env file in the project root. Do not paste it into chat."
        )
    try:
        import anthropic
    except ImportError:
        sys.exit("The `anthropic` package is missing: pip install anthropic")
    return anthropic.Anthropic()


def est_tokens(text):
    return int(len(text) / CHARS_PER_TOKEN) + 1


def user_message(row):
    month = (row.get("month") or "")[:7]
    parent = (row.get("context_parent") or "")[:PARENT_MAX_CHARS]
    parts = [
        "Thread: {} (r/{}, {})".format(row["post_title"], row["community"], month),
        "Replying to: {}".format(parent),
    ]
    if (row.get("quoted_text") or "").strip():
        parts.append("Quoted (NOT the commenter's own words): {}".format(row["quoted_text"]))
    parts.append("Comment: {}".format(row["own_text"]))
    return "\n".join(parts)


def paths(d):
    d = Path(d)
    return {
        "sample": d / "pilot_sample.csv",
        "requests": d / "requests.jsonl",
        "meta": d / "batch_meta.json",
        "results": d / "results.jsonl",
        "report": d / "pilot_report.json",
    }


def read_jsonl(p):
    with open(p, encoding="utf-8") as f:
        return [json.loads(line) for line in f if line.strip()]


# ----------------------------------------------------------------------------- build
def cmd_build(a):
    p = paths(a.dir)
    if not p["sample"].exists():
        sys.exit("Missing {} - run: Rscript scripts/04_build_pilot_sample.R".format(p["sample"]))
    system_text = PROMPT_FILE.read_text(encoding="utf-8").strip()
    schema = json.loads(SCHEMA_FILE.read_text(encoding="utf-8"))
    cache_control = {"type": "ephemeral"} if a.ttl == "5m" else {"type": "ephemeral", "ttl": "1h"}
    system = [{"type": "text", "text": system_text, "cache_control": cache_control}]

    with open(p["sample"], encoding="utf-8-sig", newline="") as f:
        rows = list(csv.DictReader(f))
    if a.limit:
        rows = rows[: a.limit]

    n_user_tok = 0
    with open(p["requests"], "w", encoding="utf-8") as out:
        for r in rows:
            msg = user_message(r)
            n_user_tok += est_tokens(msg)
            params = {
                "model": a.model,
                "max_tokens": a.max_tokens,
                "system": system,
                "messages": [{"role": "user", "content": msg}],
                "output_config": {"effort": a.effort,
                                  "format": {"type": "json_schema", "schema": schema}},
            }
            out.write(json.dumps({"custom_id": r["doc_id"], "params": params}, ensure_ascii=False) + "\n")

    sys_tok = est_tokens(system_text)
    size_mb = p["requests"].stat().st_size / 1e6
    n = len(rows)
    print("Built {} requests -> {}".format(n, p["requests"]))
    print("  model={}  ttl={}  effort={}  max_tokens={}".format(a.model, a.ttl, a.effort, a.max_tokens))
    print("  file size {:.2f} MB (batch limits: 100,000 requests / 256 MB)".format(size_mb))
    print("  system prompt ~{} tokens (cacheable minimum ~{}); per-comment input ~{} tokens avg".format(
        sys_tok, MIN_CACHEABLE_TOKENS, n_user_tok // max(n, 1)))
    if sys_tok < MIN_CACHEABLE_TOKENS:
        print("  WARNING: system prompt is below the cacheable minimum - caching will silently not engage.")
    if a.model not in PRICES:
        print("  NOTE: no price entry for {}; cost lines in `analyze` will be skipped.".format(a.model))
    else:
        pi, po, _ = PRICES[a.model]
        upper = BATCH_DISCOUNT * (n * (sys_tok + n_user_tok / max(n, 1)) * pi
                                  + n * 120 * po) / 1e6
        print("  worst-case cost with NO cache hits at all: ~${:.2f}".format(upper))
    json.dump({"model": a.model, "ttl": a.ttl, "effort": a.effort, "n": n,
               "built_at": datetime.now(timezone.utc).isoformat(), "batch_id": None},
              open(p["meta"], "w"), indent=2)
    print("Next: python3 scripts/05_pilot_batch.py submit")


# ----------------------------------------------------------------------------- submit
def cmd_submit(a):
    p = paths(a.dir)
    if not p["requests"].exists():
        sys.exit("Run `build` first.")
    meta = json.load(open(p["meta"]))
    if meta.get("batch_id"):
        sys.exit("A batch was already submitted ({}). Delete {} to resubmit.".format(
            meta["batch_id"], p["meta"]))
    reqs = read_jsonl(p["requests"])
    print("About to submit ONE batch: {} requests, model {}, ttl {} (billable, ~$1 or less).".format(
        len(reqs), meta["model"], meta["ttl"]))
    if not a.yes and input("Type 'yes' to submit: ").strip().lower() != "yes":
        sys.exit("Aborted.")
    client = get_client()
    batch = client.messages.batches.create(requests=reqs)
    meta.update({"batch_id": batch.id, "submitted_at": datetime.now(timezone.utc).isoformat()})
    json.dump(meta, open(p["meta"], "w"), indent=2)
    print("Submitted batch {} (status: {})".format(batch.id, batch.processing_status))
    print("Next: python3 scripts/05_pilot_batch.py status --wait")


# ----------------------------------------------------------------------------- status
def cmd_status(a):
    p = paths(a.dir)
    meta = json.load(open(p["meta"]))
    if not meta.get("batch_id"):
        sys.exit("Nothing submitted yet.")
    client = get_client()
    while True:
        b = client.messages.batches.retrieve(meta["batch_id"])
        c = b.request_counts
        print("{}  processing={} succeeded={} errored={} canceled={} expired={}".format(
            b.processing_status, c.processing, c.succeeded, c.errored, c.canceled, c.expired))
        if b.processing_status == "ended" or not a.wait:
            break
        time.sleep(30)
    if b.processing_status == "ended":
        print("Done. Next: python3 scripts/05_pilot_batch.py fetch")


# ----------------------------------------------------------------------------- fetch
def cmd_fetch(a):
    p = paths(a.dir)
    meta = json.load(open(p["meta"]))
    client = get_client()
    n = 0
    with open(p["results"], "w", encoding="utf-8") as out:
        for r in client.messages.batches.results(meta["batch_id"]):
            row = {"custom_id": r.custom_id, "type": r.result.type}
            if r.result.type == "succeeded":
                m = r.result.message
                row["stop_reason"] = m.stop_reason
                row["usage"] = m.usage.model_dump()
                row["text"] = next((b.text for b in m.content if b.type == "text"), "")
            elif r.result.type == "errored":
                row["error"] = r.result.error.model_dump() if hasattr(r.result.error, "model_dump") else str(r.result.error)
            out.write(json.dumps(row, ensure_ascii=False) + "\n")
            n += 1
    print("Saved {} results -> {}".format(n, p["results"]))
    print("Next: python3 scripts/05_pilot_batch.py analyze")


# ----------------------------------------------------------------------------- analyze
def pct(x, d):
    return "n/a" if not d else "{:.1f}%".format(100.0 * x / d)


def cmd_analyze(a):
    p = paths(a.dir)
    meta = json.load(open(p["meta"]))
    results = read_jsonl(p["results"])
    # request order: requests.jsonl (pilot) or requests_*.jsonl (multi-batch runs from 09_run_batches.py)
    req_files = [p["requests"]] if p["requests"].exists() else sorted(Path(a.dir).glob("requests_*.jsonl"))
    order, i = {}, 0
    for rf in req_files:
        with open(rf, encoding="utf-8") as f:
            for line in f:
                if line.strip():
                    order[json.loads(line)["custom_id"]] = i
                    i += 1
    schema = json.loads(SCHEMA_FILE.read_text(encoding="utf-8"))
    model, ttl = meta["model"], meta["ttl"]

    ok = [r for r in results if r["type"] == "succeeded"]
    bad = [r for r in results if r["type"] != "succeeded"]
    for r in ok:
        u = r["usage"]
        r["_in"] = u.get("input_tokens", 0) or 0
        r["_cre"] = u.get("cache_creation_input_tokens", 0) or 0
        r["_rd"] = u.get("cache_read_input_tokens", 0) or 0
        r["_out"] = u.get("output_tokens", 0) or 0
        r["_tot"] = r["_in"] + r["_cre"] + r["_rd"]
        r["_pos"] = order.get(r["custom_id"], -1)
    n = len(ok)
    if not n:
        sys.exit("No succeeded results to analyze.")

    S_in = sum(r["_in"] for r in ok)
    S_cre = sum(r["_cre"] for r in ok)
    S_rd = sum(r["_rd"] for r in ok)
    S_out = sum(r["_out"] for r in ok)
    S_tot = S_in + S_cre + S_rd

    print("=== Results: {} succeeded, {} not succeeded (errored/canceled/expired) ===".format(n, len(bad)))
    print("model {}  ttl {}\n".format(model, ttl))

    print("=== Token totals (usage fields) ===")
    print("  input_tokens (UNCACHED remainder only) : {:>12,}".format(S_in))
    print("  cache_creation_input_tokens            : {:>12,}".format(S_cre))
    print("  cache_read_input_tokens                : {:>12,}".format(S_rd))
    print("  output_tokens                          : {:>12,}".format(S_out))
    print("  total prompt = input + creation + read : {:>12,}".format(S_tot))
    print("\n  NOTE: input_tokens excludes cached tokens, so the hit rate is read / TOTAL prompt,")
    print("  not read / input_tokens (that ratio is shown too, for reference).\n")

    hit_total = S_rd / S_tot if S_tot else 0
    print("=== Cache effectiveness ===")
    print("  cache_read / total prompt              : {}".format(pct(S_rd, S_tot)))
    print("  cache_read / input_tokens              : {:.2f}x".format(S_rd / S_in if S_in else float("inf")))
    print("  requests with any cache read           : {} ({})".format(
        sum(1 for r in ok if r["_rd"] > 0), pct(sum(1 for r in ok if r["_rd"] > 0), n)))
    print("  requests that wrote to cache           : {} ({})".format(
        sum(1 for r in ok if r["_cre"] > 0), pct(sum(1 for r in ok if r["_cre"] > 0), n)))

    cached_reqs = [r["_cre"] + r["_rd"] for r in ok if r["_cre"] + r["_rd"] > 0]
    sys_tok = int(statistics.median(cached_reqs)) if cached_reqs else 0
    print("  cached prefix size (median)            : {} tokens".format(sys_tok or "none - caching never engaged"))
    if not cached_reqs:
        print("  -> No request wrote or read the cache. Likely causes: prompt below the cacheable")
        print("     minimum, cache_control missing/mis-placed, or the model does not cache. Check before scaling.")

    ordered = sorted(ok, key=lambda r: r["_pos"])
    q = max(1, n // 4)
    print("\n  Hit rate by position in the batch (cache warms up as requests complete):")
    for i in range(4):
        chunk = ordered[i * q:(i + 1) * q if i < 3 else n]
        t = sum(r["_tot"] for r in chunk)
        print("    quartile {}: {}".format(i + 1, pct(sum(r["_rd"] for r in chunk), t)))
    steady = ordered[n // 2:]
    hit_steady = (sum(r["_rd"] for r in steady) / max(1, sum(r["_tot"] for r in steady)))

    # ---- cost
    print("\n=== Cost (USD) ===")
    if model in PRICES and sys_tok:
        pi, po, rm = PRICES[model]
        wm = WRITE_MULT[ttl]
        pm = 1e6
        actual = BATCH_DISCOUNT * (S_in * pi + S_cre * pi * wm + S_rd * pi * rm + S_out * po) / pm
        batch_nocache = BATCH_DISCOUNT * (S_tot * pi + S_out * po) / pm
        # standard API with ideal caching: one cache write, every other request reads the prefix
        var_tok_total = S_tot - n * sys_tok
        std_cache = (var_tok_total * pi + (n - 1) * sys_tok * pi * rm + sys_tok * pi * wm + S_out * po) / pm
        print("  pilot, ACTUAL (batch, as measured)       : ${:.4f}".format(actual))
        print("  pilot, batch with NO caching             : ${:.4f}".format(batch_nocache))
        print("  pilot, standard API with ideal caching   : ${:.4f}  (assumes prefix cached after 1st request)".format(std_cache))
        avg_out = S_out / n
        avg_var = var_tok_total / n

        def full(n_full, hit):
            """Full-corpus batch cost at a given cache hit share of the shared prefix."""
            sys_cost = sys_tok * pi * (hit * rm + (1 - hit) * wm)
            return BATCH_DISCOUNT * n_full * (avg_var * pi + sys_cost + avg_out * po) / pm

        full_std = (FULL_CORPUS_N * avg_var * pi + (FULL_CORPUS_N - 1) * sys_tok * pi * rm
                    + sys_tok * pi * wm + FULL_CORPUS_N * avg_out * po) / pm
        # share of (requests x prefix tokens) actually served from cache; robust to misses
        # that neither read nor write
        sys_share_hit_all = min(1.0, S_rd / (n * sys_tok))
        sys_share_hit_steady = min(1.0, sum(r["_rd"] for r in steady) / (len(steady) * sys_tok))
        print("\n  Extrapolation to the full corpus ({:,} comments), no thinking tokens beyond pilot's usage:".format(FULL_CORPUS_N))
        print("    batch, hit share as measured overall ({:.0%})   : ${:,.2f}".format(sys_share_hit_all, full(FULL_CORPUS_N, sys_share_hit_all)))
        print("    batch, hit share in 2nd half of pilot ({:.0%})  : ${:,.2f}  <- best guide to steady state".format(sys_share_hit_steady, full(FULL_CORPUS_N, sys_share_hit_steady)))
        print("    batch, no caching                             : ${:,.2f}".format(BATCH_DISCOUNT * FULL_CORPUS_N * ((avg_var + sys_tok) * pi + avg_out * po) / pm))
        print("    standard API with ideal caching               : ${:,.2f}".format(full_std))

        # break-even prefix hit share where batch == standard+cache
        lo, hi = 0.0, 1.0
        for _ in range(40):
            mid = (lo + hi) / 2
            if full(FULL_CORPUS_N, mid) > full_std:
                lo = mid
            else:
                hi = mid
        print("    break-even: batch beats standard+cache once the prefix hit share is >= {:.0%}".format(hi))
        verdict = ("BATCH is cheaper" if full(FULL_CORPUS_N, sys_share_hit_steady) < full_std
                   else "STANDARD API with caching is cheaper")
        print("\n  VERDICT at the measured steady-state hit share: {}".format(verdict))
        if abs(sys_share_hit_steady - hi) < 0.10:
            print("  CAUTION: within 10 points of break-even - the choice is close; hit rates in")
            print("  batches are best-effort and can vary between runs. Consider re-running the pilot.")
        print("  (Extrapolation is from a 500-comment stratified sample and the pilot's own output")
        print("  length; real thinking/effort settings or a longer codebook change it.)")
    else:
        print("  skipped (unknown model price or no caching observed).")

    # ---- output quality / plumbing checks
    print("\n=== Output checks ===")
    stops = {}
    for r in ok:
        stops[r.get("stop_reason")] = stops.get(r.get("stop_reason"), 0) + 1
    print("  stop_reason counts: {}".format(stops))
    props = schema["properties"]
    valid = 0
    counts = {"relevant": {}, "stance": {}}
    for r in ok:
        try:
            obj = json.loads(r["text"])
            good = set(obj) == set(props)
            for k, spec in props.items():
                v = obj.get(k)
                if "enum" in spec:
                    good &= v in spec["enum"]
                elif spec["type"] == "array":
                    good &= isinstance(v, list) and all(x in spec["items"]["enum"] for x in v)
                elif spec["type"] == "boolean":
                    good &= isinstance(v, bool)
            valid += int(good)
            for k in counts:
                counts[k][obj.get(k)] = counts[k].get(obj.get(k), 0) + 1
        except (ValueError, TypeError):
            pass
    print("  schema-valid JSON: {} / {} ({})".format(valid, n, pct(valid, n)))
    print("  relevant: {}".format(counts["relevant"]))
    print("  stance  : {}".format(counts["stance"]))
    print("  mean output tokens/request: {:.0f}  (max {})".format(S_out / n, max(r["_out"] for r in ok)))
    if bad:
        print("  non-succeeded request types: {}".format(
            {t: sum(1 for r in bad if r["type"] == t) for t in set(r["type"] for r in bad)}))

    json.dump({"model": model, "ttl": ttl, "n_succeeded": n, "input_tokens": S_in,
               "cache_creation": S_cre, "cache_read": S_rd, "output_tokens": S_out,
               "hit_rate_total_prompt": hit_total, "hit_rate_steady_state": hit_steady,
               "cached_prefix_tokens": sys_tok, "schema_valid": valid},
              open(p["report"], "w"), indent=2)
    print("\nSaved summary -> {}".format(p["report"]))


# ----------------------------------------------------------------------------- main
def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--dir", default=str(DEFAULT_DIR), help="pilot working directory")
    sub = ap.add_subparsers(dest="cmd", required=True)

    b = sub.add_parser("build", help="offline: write requests.jsonl from pilot_sample.csv")
    b.add_argument("--model", default="claude-opus-5-5", help="e.g. claude-haiku-5-5, claude-sonnet-5-5")
    b.add_argument("--ttl", choices=["5m", "1h"], default="1h",
                   help="cache lifetime; docs recommend 1h for batches (write costs 2x vs 1.25x)")
    b.add_argument("--effort", choices=["low", "medium", "high"], default="low")
    b.add_argument("--max-tokens", type=int, default=2048,
                   help="thinking counts toward max_tokens on these models")
    b.add_argument("--limit", type=int, default=0, help="only the first N rows (smoke test)")
    b.set_defaults(fn=cmd_build)

    s = sub.add_parser("submit", help="send the batch (API key, billable)")
    s.add_argument("--yes", action="store_true", help="skip the confirmation prompt")
    s.set_defaults(fn=cmd_submit)

    st = sub.add_parser("status", help="check batch progress (API key)")
    st.add_argument("--wait", action="store_true", help="poll every 30 s until ended")
    st.set_defaults(fn=cmd_status)

    sub.add_parser("fetch", help="download results to results.jsonl (API key)").set_defaults(fn=cmd_fetch)
    sub.add_parser("analyze", help="offline: cache hit rate, cost, verdict").set_defaults(fn=cmd_analyze)

    a = ap.parse_args()
    a.fn(a)


if __name__ == "__main__":
    main()
