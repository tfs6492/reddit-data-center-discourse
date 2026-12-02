#!/usr/bin/env python3
"""
11_run_mimo.py - annotate comments with Xiaomi MiMo (mimo-v2.6-flash / -pro), as a second
model for triangulation against Claude Haiku. Same codebook, same user message, same
results.jsonl format as 09_run_batches.py, so these scripts work on a MiMo run directory
unchanged:   09_run_batches.py export | 10_compare_runs.py | 08_score_model.R

Two ways to run a set of comments (both use the same request file):
  batch     OpenAI-style Batch API (50% price, but runs off-peak: up to 24 h). Needs real-name
            verification and a funded balance. Base URL: your console's "Batch tasks" page.
  realtime  ordinary chat-completions requests, a few in parallel with retry. Twice the price,
            but minutes not hours. Right for a 5,000-comment triangulation sample (~$0.5).

Recommended order (run from the project root):

  python3 scripts/11_run_mimo.py smoke                          # ~$0.01: does the API accept our request, is the JSON valid?
  python3 scripts/11_run_mimo.py build --run-dir data/mimo_pilot --input data/pilot/pilot_sample.csv --no-eligible-filter
  python3 scripts/11_run_mimo.py realtime --run-dir data/mimo_pilot        # or:  submit / status --wait / fetch
  python3 scripts/11_run_mimo.py report --run-dir data/mimo_pilot
  python3 scripts/10_compare_runs.py data/pilot data/mimo_pilot            # MiMo vs Haiku agreement

  # triangulation sample: the same 5,000 comments you give Haiku (reuse the seed)
  python3 scripts/11_run_mimo.py build --run-dir data/mimo_tri --sample 5000 --seed 2026
  python3 scripts/11_run_mimo.py realtime --run-dir data/mimo_tri
  python3 scripts/09_run_batches.py export --run-dir data/mimo_tri --propagate-dups

KEY: the script reads MIMO_API_KEY from the environment or the git-ignored .env file in the
project root (never printed). Python 3.9+, standard library only.
"""
import argparse
import concurrent.futures
import csv
import hashlib
import importlib.util
import json
import os
import random
import re
import sys
import threading
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("rb", ROOT / "scripts" / "09_run_batches.py")
rb = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(rb)          # reuse: prompt assembly, schema, validation, merge/retry helpers
pilot = rb.pilot

csv.field_size_limit(sys.maxsize)
SCHEMA = rb.SCHEMA
RT_BASE = "https://api.xiaomimimo.com/v1"
BATCH_BASE = "https://batch-api-sgp.xiaomimimo.com/v1"    # as shown on the console's Batch tasks page for this account
MAX_FILE_BYTES = 128 * 1000 * 1000                         # batch guide: "Default maximum file size is 128 MB"

# USD per 1M tokens, overseas pay-as-you-go: (cache-miss input, cache-hit input, output)
PRICES = {
    "mimo-v2.6-flash": {"batch": (0.07, 0.0014, 0.14), "realtime": (0.14, 0.0028, 0.28)},
    "mimo-v2.6-pro": {"batch": (0.2175, 0.0018, 0.435), "realtime": (0.435, 0.0036, 0.87)},
}
FULL_CORPUS_N = pilot.FULL_CORPUS_N


# ----------------------------------------------------------------------------- http
def get_key():
    pilot.load_dotenv()
    k = os.environ.get("MIMO_API_KEY")
    if not k:
        sys.exit("No MiMo key found. Put MIMO_API_KEY=... in the git-ignored .env file in the project "
                 "root, or export it in your terminal. Do not paste it into chat.")
    return k


def redact(text, key):
    return text.replace(key, "[key]") if key else text


def http(method, url, key, body=None, content_type="application/json", timeout=180, realtime_headers=False):
    headers = {"Authorization": "Bearer " + key, "Accept": "application/json"}
    if realtime_headers:
        headers["api-key"] = key                      # the quick-start curl example uses this header
    data = None
    if body is not None:
        data = body if isinstance(body, bytes) else json.dumps(body).encode("utf-8")
        headers["Content-Type"] = content_type
    req = urllib.request.Request(url, data=data, method=method, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.status, r.read(), dict(r.headers)
    except urllib.error.HTTPError as e:
        return e.code, e.read(), dict(e.headers)


def http_json(method, url, key, body=None, **kw):
    status, raw, hdrs = http(method, url, key, body, **kw)
    try:
        obj = json.loads(raw.decode("utf-8")) if raw else None
    except ValueError:
        obj = {"_non_json": raw[:300].decode("utf-8", "replace")}
    return status, obj, hdrs


def multipart(fields, filename, content):
    b = uuid.uuid4().hex
    parts = []
    for k, v in fields.items():
        parts.append('--{}\r\nContent-Disposition: form-data; name="{}"\r\n\r\n{}\r\n'.format(b, k, v).encode())
    parts.append('--{}\r\nContent-Disposition: form-data; name="file"; filename="{}"\r\n'
                 'Content-Type: application/jsonl\r\n\r\n'.format(b, filename).encode() + content + b"\r\n")
    parts.append("--{}--\r\n".format(b).encode())
    return b"".join(parts), "multipart/form-data; boundary=" + b


# ----------------------------------------------------------------------------- prompt / requests
def schema_block():
    lines = ["", "", "# Output format (strict)", "",
             "Return ONLY one JSON object, with no markdown fences, no commentary and no extra keys. "
             "It must have exactly these keys:"]
    for k, spec in SCHEMA["properties"].items():
        if spec.get("type") == "array":
            lines.append('- "{}": an array of zero or more of: {}'.format(k, ", ".join(spec["items"]["enum"])))
        elif spec.get("type") == "boolean":
            lines.append('- "{}": true or false'.format(k))
        else:
            lines.append('- "{}": one of: {}'.format(k, ", ".join(spec["enum"])))
    return "\n".join(lines) + "\n"


def system_text(a):
    text = Path(a.prompt_file).read_text(encoding="utf-8").strip()
    return text + (schema_block() if a.schema_in_prompt else "")


HAIKU_PILOT_REQUESTS = ROOT / "data" / "pilot" / "requests.jsonl"


def codebook_check(prompt_file):
    """Is the codebook identical to the one the Haiku pilot was run with? Returns (sha, True/False/None)."""
    text = Path(prompt_file).read_text(encoding="utf-8").strip()
    sha = hashlib.sha256(text.encode()).hexdigest()[:16]
    if not HAIKU_PILOT_REQUESTS.exists():
        return sha, None
    with open(HAIKU_PILOT_REQUESTS, encoding="utf-8") as f:
        ref = json.loads(f.readline())["params"]["system"][0]["text"]
    return sha, ref == text


def print_codebook_status(prompt_file):
    sha, same = codebook_check(prompt_file)
    if same is True:
        print("  codebook {} is IDENTICAL to the one in the Haiku pilot ({}): a like-for-like comparison".format(Path(prompt_file).name, sha))
    elif same is False:
        print("  WARNING: codebook {} ({}) DIFFERS from the one in the Haiku pilot. Agreement with data/pilot "
              "would mix a codebook change with a model change. Pass the original file with --prompt-file, "
              "or re-run Haiku on the new codebook first.".format(Path(prompt_file).name, sha))
    else:
        print("  (no Haiku pilot requests found to compare the codebook with; codebook sha {})".format(sha))
    return sha, same


def request_body(row, a, sys_text):
    body = {"model": a.model,
            "messages": [{"role": "system", "content": sys_text},
                         {"role": "user", "content": pilot.user_message(row)}],
            a.max_tokens_param: a.max_tokens,
            "stream": False}
    if a.response_format == "json_object":
        body["response_format"] = {"type": "json_object"}
    elif a.response_format == "json_schema":
        body["response_format"] = {"type": "json_schema",
                                   "json_schema": {"name": "annotation", "strict": True, "schema": SCHEMA}}
    if a.extra_body:
        body.update(json.loads(a.extra_body))
    return body


def select_rows(a):
    with open(a.input, encoding="utf-8-sig", newline="") as f:
        rows = [r for r in csv.DictReader(f)
                if (a.no_eligible_filter or rb.eligible(r)) and (not a.split or r.get("split") == a.split)]
    if not rows:
        sys.exit("No rows selected from {}.".format(a.input))
    ids = [r["doc_id"] for r in rows]
    if len(set(ids)) != len(ids):
        sys.exit("Duplicate doc_id values in the input.")
    if a.sample:
        if a.sample > len(rows):
            sys.exit("--sample {} is larger than the {} selected rows.".format(a.sample, len(rows)))
        rows = random.Random(a.seed).sample(rows, a.sample)    # same seed + same input = same comments as 09
    if a.limit:
        rows = rows[:a.limit]
    return rows


# ----------------------------------------------------------------------------- result parsing
def extract_json(text):
    """Pull the JSON object out of a reply that may carry <think> blocks or markdown fences."""
    t = re.sub(r"<think>.*?</think>", "", text or "", flags=re.S).strip()
    t = re.sub(r"^```(?:json)?\s*|\s*```$", "", t, flags=re.S).strip()
    i, j = t.find("{"), t.rfind("}")
    return t[i:j + 1] if i != -1 and j > i else t


def normalize_usage(u):
    u = u or {}
    cached = ((u.get("prompt_tokens_details") or {}).get("cached_tokens")
              or u.get("prompt_cache_hit_tokens") or u.get("cache_read_input_tokens") or 0)
    prompt = u.get("prompt_tokens", u.get("input_tokens", 0)) or 0
    return {"input_tokens": max(prompt - cached, 0), "cache_creation_input_tokens": 0,
            "cache_read_input_tokens": cached,
            "output_tokens": u.get("completion_tokens", u.get("output_tokens", 0)) or 0}


ENUM_VALUES = set(rb.REASONS)
for _spec in SCHEMA["properties"].values():
    ENUM_VALUES.update(_spec.get("enum", []))
ENUM_VALUES -= {"true", "false"}


def repair_text(text):
    """Fix two unambiguous slips: (1) label values written without quotes, e.g. "stance": none, "reasons": [ai_link];
    (2) mentions_ai written as the string "true"/"false". Never guesses a value: only known label words are quoted."""
    changed = False
    try:
        o = json.loads(text)
    except ValueError:
        def quote(m):
            return m.group(1) + ('"{}"'.format(m.group(2)) if m.group(2) in ENUM_VALUES else m.group(2)) + m.group(3)
        fixed = re.sub(r'([:\[,]\s*)([a-z_]+)"?(\s*(?=[,\]}]))', quote, text)   # also drops a stray closing quote: about_data_centers",
        try:
            o = json.loads(fixed)
            changed = True
        except ValueError:
            return text, False
    if not isinstance(o, dict):
        return text, False
    v = o.get("mentions_ai")
    if isinstance(v, str) and v.strip().lower() in ("true", "false"):
        o["mentions_ai"] = v.strip().lower() == "true"
        changed = True
    return (json.dumps(o, ensure_ascii=False), True) if changed else (text, False)


def result_row(custom_id, status_code, body, error=None):
    if error or status_code != 200 or not isinstance(body, dict) or not body.get("choices"):
        return {"custom_id": custom_id, "type": "errored", "valid": False, "status_code": status_code,
                "error": error or (body if body else "empty response")}
    ch = body["choices"][0]
    msg = ch.get("message") or {}
    if ch.get("finish_reason") == "content_filter":      # MiMo's safety filter refused this comment; retrying won't help
        return {"custom_id": custom_id, "type": "errored", "valid": False, "filtered": True, "stop_reason": "content_filter",
                "error": "content_filter: " + (msg.get("content") or "")[:120]}
    text = extract_json(msg.get("content") or "")
    repaired = False
    if rb.validate(text) is None:
        fixed, changed = repair_text(text)
        if changed and rb.validate(fixed) is not None:
            text, repaired = fixed, True
    row = {"custom_id": custom_id, "type": "succeeded", "stop_reason": ch.get("finish_reason"),
           "usage": normalize_usage(body.get("usage")), "usage_raw": body.get("usage"),
           "text": text, "reasoning_chars": len(msg.get("reasoning_content") or ""),
           "valid": rb.validate(text) is not None}
    if repaired:
        row["repaired"] = True
    return row


# ----------------------------------------------------------------------------- build
def cmd_build(a):
    run = Path(a.run_dir)
    run.mkdir(parents=True, exist_ok=True)
    if list(run.glob("requests_*.jsonl")) and not a.overwrite:
        sys.exit("{} already has requests. Use a new --run-dir, or --overwrite.".format(run))
    for f in run.glob("requests_*.jsonl"):
        f.unlink()
    sys_text = system_text(a)
    rows = select_rows(a)
    chunks, fh, cur_n, cur_bytes, user_tok = [], None, 0, 0, 0
    max_bytes = int(a.max_mb * 1e6)
    for r in rows:
        body = request_body(r, a, sys_text)
        user_tok += pilot.est_tokens(body["messages"][1]["content"])
        line = json.dumps({"custom_id": r["doc_id"], "method": "POST", "url": "/v1/chat/completions", "body": body},
                          ensure_ascii=False) + "\n"
        b = len(line.encode("utf-8"))
        if fh is None or cur_bytes + b > max_bytes or (a.n_per_file and cur_n >= a.n_per_file):
            if fh:
                fh.close()
            name = "requests_{:03d}.jsonl".format(len(chunks) + 1)
            chunks.append({"file": name, "n": 0, "bytes": 0, "batch_id": None})
            fh, cur_n, cur_bytes = open(run / name, "w", encoding="utf-8"), 0, 0
        fh.write(line)
        cur_n += 1
        cur_bytes += b
        chunks[-1].update(n=cur_n, bytes=cur_bytes)
    fh.close()
    cb_sha, cb_same = print_codebook_status(a.prompt_file)
    meta = {"vendor": "mimo", "script": "scripts/11_run_mimo.py", "codebook_sha256": cb_sha,
            "codebook_matches_haiku_pilot": cb_same, "model": a.model, "ttl": "auto", "effort": "n/a", "max_tokens": a.max_tokens,
            "input": str(a.input), "split": a.split, "n": len(rows), "sample": a.sample, "seed": a.seed,
            "prompt_file": a.prompt_file, "schema_in_prompt": a.schema_in_prompt,
            "response_format": a.response_format, "extra_body": a.extra_body,
            "prompt_sha256": hashlib.sha256(sys_text.encode()).hexdigest()[:16],
            "est_system_tokens": pilot.est_tokens(sys_text), "est_user_tokens_total": user_tok,
            "chunks": chunks, "retry_chunks": [], "built_at": rb.now()}
    rb.save_meta(run, meta)
    print("Built {:,} requests in {} file(s) -> {}".format(len(rows), len(chunks), run))
    for c in chunks:
        print("  {}  {:>7,} requests  {:>6.1f} MB".format(c["file"], c["n"], c["bytes"] / 1e6))
    if any(c["bytes"] > MAX_FILE_BYTES for c in chunks):
        print("  WARNING: a file exceeds the 128 MB batch limit; lower --max-mb.")
    print("  model={} schema_in_prompt={} response_format={} (prompt sha {})".format(
        a.model, a.schema_in_prompt, a.response_format, meta["prompt_sha256"]))
    est_cost(meta, len(rows), user_tok)


# Measured in the 2026-12-02 smoke test: MiMo counts an English text at about 4.6 characters per token
# (an ~8,000-character system prompt was ~1,730 tokens, ~46% fewer than Claude's tokenizer for the same text),
# and writes ~300 output tokens per comment with thinking on (the default) but ~64 with response_format set.
MIMO_CHARS_PER_TOKEN = 4.6
MIMO_OUT_TOKENS = {"thinking": 300, "no_thinking": 64}


def est_cost(meta, n, user_tok):
    """user_tok is the heuristic (3.5 chars/token) token estimate summed over the n requests."""
    p = PRICES.get(meta["model"])
    if not p:
        return
    scale = 3.5 / MIMO_CHARS_PER_TOKEN
    sys_tok = meta["est_system_tokens"] * scale
    var_tok = user_tok / max(n, 1) * scale
    out_tok = MIMO_OUT_TOKENS["thinking" if meta.get("response_format", "none") == "none" else "no_thinking"]
    for mode in ("batch", "realtime"):
        i, c, o = p[mode]
        exp = n * (var_tok * i + sys_tok * (0.9 * c + 0.1 * i) + out_tok * o) / 1e6
        worst = n * ((var_tok + sys_tok) * i + out_tok * o) / 1e6
        print("  rough {} cost: ~${:.3f} with caching, up to ~${:.3f} if caching never engages "
              "(assumes ~{} output tokens/comment)".format(mode, exp, worst, out_tok))


# ----------------------------------------------------------------------------- batch: submit / status / fetch
def batch_base(a):
    return (a.batch_base or os.environ.get("MIMO_BATCH_BASE_URL") or BATCH_BASE).rstrip("/")


def upload_and_create(a, key, path, name):
    base = batch_base(a)
    content = Path(path).read_bytes()
    if len(content) > MAX_FILE_BYTES:
        sys.exit("{} is over the 128 MB limit; rebuild with a smaller --max-mb.".format(path))
    body, ctype = multipart({"purpose": "batch"}, Path(path).name, content)
    st, obj, _ = http_json("POST", base + "/files", key, body, content_type=ctype)
    if st >= 300 or not obj or "id" not in obj:
        sys.exit("File upload failed ({}): {}".format(st, redact(json.dumps(obj)[:400], key)))
    file_id = obj["id"]
    for _ in range(60):                                 # wait until the file is active
        st, obj, _ = http_json("GET", "{}/files/{}".format(base, file_id), key)
        state = (obj or {}).get("status") if st < 300 else "active"   # no metadata endpoint documented: don't block on it
        if state in ("active", None):
            break
        if state == "error":
            sys.exit("File {} failed validation: {}".format(file_id, redact(json.dumps(obj)[:400], key)))
        time.sleep(2)
    st, obj, _ = http_json("POST", base + "/batches", key, {
        "input_file_id": file_id, "endpoint": "/v1/chat/completions",
        "completion_window": a.window, "name": name})
    if st >= 300 or not obj or "id" not in obj:
        sys.exit("Batch creation failed ({}): {}".format(st, redact(json.dumps(obj)[:400], key)))
    return file_id, obj["id"], obj.get("status")


def cmd_submit(a):
    run = Path(a.run_dir)
    meta = rb.load_meta(run)
    if a.retry:
        f = run / "retry_requests.jsonl"
        if not f.exists():
            sys.exit("No retry_requests.jsonl - run `fetch` first (it writes one only if something failed).")
        todo = [{"file": f.name, "n": sum(1 for _ in open(f, encoding="utf-8")), "retry": True}]
    else:
        todo = [c for c in meta["chunks"] if not c.get("batch_id")]
        if not todo:
            sys.exit("All files are already submitted. Use `status`.")
    n = sum(c["n"] for c in todo)
    print("About to submit {} batch(es), {:,} requests, model {} via {}.".format(len(todo), n, meta["model"], batch_base(a)))
    est_cost(meta, n, meta["est_user_tokens_total"] * n / meta["n"])
    print("Note: batches run off-peak (docs: 01:00-08:00) and may take up to the completion window ({}).".format(a.window))
    if not a.yes and input("Type 'yes' to submit: ").strip().lower() != "yes":
        sys.exit("Aborted.")
    key = get_key()
    for c in todo:
        file_id, batch_id, status = upload_and_create(a, key, run / c["file"], "{}-{}".format(run.name, c["file"]))
        if c.get("retry"):
            meta["retry_chunks"].append({"file": c["file"], "n": c["n"], "batch_id": batch_id, "file_id": file_id,
                                         "submitted_at": rb.now()})
            new = "retry_requests_submitted_{}.jsonl".format(len(meta["retry_chunks"]))
            (run / c["file"]).rename(run / new)
            meta["retry_chunks"][-1]["file"] = new
        else:
            c.update(batch_id=batch_id, file_id=file_id, submitted_at=rb.now())
        rb.save_meta(run, meta)                         # record each id immediately
        print("  submitted {} -> {} ({})".format(c["file"], batch_id, status))
    print("Next: python3 scripts/11_run_mimo.py status --run-dir {} --wait".format(run))


def get_batch(a, key, batch_id):
    st, obj, _ = http_json("GET", "{}/batches/{}".format(batch_base(a), batch_id), key)
    if st >= 300 or not obj:
        sys.exit("Status check failed ({}): {}".format(st, redact(json.dumps(obj)[:300], key)))
    return obj


def cmd_status(a):
    meta = rb.load_meta(a.run_dir)
    batches = rb.all_batches(meta)
    if not batches:
        sys.exit("Nothing submitted yet.")
    key = get_key()
    terminal = ("completed", "failed", "expired", "cancelled")
    while True:
        done = 0
        for c in batches:
            b = get_batch(a, key, c["batch_id"])
            rc = b.get("request_counts") or {}
            done += b.get("status") in terminal
            print("{} {:<12} total={} completed={} failed={}".format(
                c["batch_id"], b.get("status"), rc.get("total"), rc.get("completed"), rc.get("failed")))
        if done == len(batches) or not a.wait:
            break
        print("-- {}/{} batches finished; checking again in {} s".format(done, len(batches), a.interval))
        time.sleep(a.interval)
    if done == len(batches):
        print("All finished. Next: python3 scripts/11_run_mimo.py fetch --run-dir {}".format(a.run_dir))


def parse_output_lines(raw):
    rows = []
    for line in raw.decode("utf-8").splitlines():
        if not line.strip():
            continue
        o = json.loads(line)
        resp = o.get("response") or {}
        rows.append(result_row(o.get("custom_id"), resp.get("status_code"), resp.get("body"), error=o.get("error")))
    return rows


def cmd_fetch(a):
    run = Path(a.run_dir)
    meta = rb.load_meta(run)
    batches = rb.all_batches(meta)
    if not batches:
        sys.exit("Nothing submitted yet.")
    key = get_key()
    base = batch_base(a)
    best, pending = {}, []
    for c in batches:
        b = get_batch(a, key, c["batch_id"])
        if b.get("status") not in ("completed", "failed", "expired", "cancelled"):
            pending.append(c["batch_id"])
            continue
        for fid_key in ("output_file_id", "error_file_id"):
            fid = b.get(fid_key)
            if not fid:
                continue
            st, raw, _ = http("GET", "{}/files/{}/content".format(base, fid), key)
            if st >= 300:
                print("WARNING: could not download {} ({}): {}".format(fid_key, st, redact(raw[:200].decode("utf-8", "replace"), key)))
                continue
            for row in parse_output_lines(raw):
                row["batch_id"] = c["batch_id"]
                rb.merge_result(best, row)
    if pending:
        print("WARNING: not finished yet, skipped: {}".format(", ".join(pending)))
    rb.finish_fetch(run, meta, best)


# ----------------------------------------------------------------------------- realtime
def call_realtime(key, base, body, tries=6):
    delay = 2.0
    for k in range(tries):
        try:
            st, obj, hdrs = http_json("POST", base + "/chat/completions", key, body, realtime_headers=True, timeout=300)
        except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
            st, obj, hdrs = 0, {"_network_error": str(e)[:200]}, {}
        if st == 200 or st in (400, 401, 402, 403, 404, 421):      # success, or an error retrying can't fix
            return st, obj
        wait = float(hdrs.get("Retry-After", 0) or 0) or delay
        time.sleep(min(wait, 60))
        delay = min(delay * 2, 60)
    return st, obj


def cmd_realtime(a):
    run = Path(a.run_dir)
    meta = rb.load_meta(run)
    key, base = get_key(), (a.rt_base or RT_BASE).rstrip("/")
    partial = run / "results_realtime.jsonl"
    best = {}
    if partial.exists():                                # resume: keep what already succeeded
        for line in open(partial, encoding="utf-8"):
            if line.strip():
                r = json.loads(line)
                if r.get("type") == "succeeded" and not r.get("valid"):
                    if r.get("stop_reason") == "content_filter":          # stored by an earlier version of this script
                        r = {"custom_id": r["custom_id"], "type": "errored", "valid": False, "filtered": True,
                             "stop_reason": "content_filter", "error": "content_filter: " + (r.get("text") or "")[:120]}
                    else:
                        fixed, changed = repair_text(r.get("text") or "")
                        if changed and rb.validate(fixed) is not None:
                            r.update(text=fixed, valid=True, repaired=True)
                rb.merge_result(best, r)
    n_filtered = sum(1 for r in best.values() if r.get("filtered"))
    if n_filtered:
        print("{} request(s) were refused by MiMo's content filter; they are not retried.".format(n_filtered))
    reqs = []
    for c in meta["chunks"]:
        for r in rb.read_lines(run / c["file"]):
            cur = best.get(r["custom_id"], {})
            if not cur.get("valid") and not cur.get("filtered"):
                reqs.append(r)
    print("{:,} requests to send ({:,} already valid), {} workers".format(len(reqs), len(best), a.workers))
    if not a.yes:
        est_cost(meta, len(reqs), meta["est_user_tokens_total"] * len(reqs) / meta["n"])
        if input("Type 'yes' to send: ").strip().lower() != "yes":
            sys.exit("Aborted.")
    lock, done, t0 = threading.Lock(), [0], time.time()
    fh = open(partial, "a", encoding="utf-8")

    def work(r):
        st, obj = call_realtime(key, base, r["body"])
        row = result_row(r["custom_id"], st, obj, error=None if st == 200 else obj)
        with lock:
            fh.write(json.dumps(row, ensure_ascii=False) + "\n")
            fh.flush()
            rb.merge_result(best, row)
            done[0] += 1
            if done[0] % a.progress == 0:
                print("  {:,}/{:,} done ({:.0f}s)".format(done[0], len(reqs), time.time() - t0), flush=True)
    with concurrent.futures.ThreadPoolExecutor(max_workers=a.workers) as ex:
        list(ex.map(work, reqs))
    fh.close()
    meta["mode"] = "realtime"
    rb.save_meta(run, meta)
    rb.finish_fetch(run, meta, best)


# ----------------------------------------------------------------------------- smoke test
def cmd_smoke(a):
    if not Path(a.input).exists():
        sys.exit("Missing {} - run scripts/04_build_pilot_sample.R first.".format(a.input))
    key, base = get_key(), (a.rt_base or RT_BASE).rstrip("/")
    a.sample, a.split, a.no_eligible_filter = 0, None, True
    rows = select_rows(a)[:a.n]
    print_codebook_status(a.prompt_file)
    sys_text = system_text(a)
    formats = ["none", "json_object", "json_schema"] if a.try_formats else [a.response_format]
    print("Smoke test: {} comment(s), model {}, formats {} (real-time, a fraction of a cent each)\n".format(
        len(rows), a.model, formats))
    out = Path(a.run_dir)
    out.mkdir(parents=True, exist_ok=True)
    log = open(out / "smoke_results.jsonl", "w", encoding="utf-8")
    for fmt in formats:
        a.response_format = fmt
        n_ok = 0
        for r in rows if fmt == formats[0] else rows[:1]:
            body = request_body(r, a, sys_text)
            t0 = time.time()
            st, obj = call_realtime(key, base, body, tries=2)
            dt = time.time() - t0
            row = result_row(r["doc_id"], st, obj, error=None if st == 200 else obj)
            log.write(json.dumps({"format": fmt, **row}, ensure_ascii=False) + "\n")
            if row["type"] == "succeeded":
                u = row["usage_raw"] or {}
                n_ok += row["valid"]
                print("[{:<11}] {} HTTP {} {:.1f}s finish={} valid_json={} reasoning_chars={}".format(
                    fmt, r["doc_id"], st, dt, row["stop_reason"], row["valid"], row["reasoning_chars"]))
                print("              usage: {}".format(json.dumps(u)))
                if not row["valid"]:
                    print("              reply head: {!r}".format(row["text"][:200]))
            else:
                print("[{:<11}] {} HTTP {} -> {}".format(fmt, r["doc_id"], st, redact(json.dumps(row["error"])[:300], key)))
        print()
    log.close()
    print("Raw results: {}/smoke_results.jsonl\nLook for: HTTP 200, valid_json=True, and a cached-token field "
          "inside `usage` on the 2nd+ request (that shows whether caching works).".format(out))


# ----------------------------------------------------------------------------- report
def cmd_report(a):
    run = Path(a.run_dir)
    meta = rb.load_meta(run)
    rows = rb.read_lines(run / "results.jsonl")
    ok = [r for r in rows if r.get("type") == "succeeded"]
    n = len(ok)
    if not n:
        sys.exit("No succeeded results.")
    S = {k: sum(r["usage"][k] for r in ok) for k in ("input_tokens", "cache_read_input_tokens", "output_tokens")}
    tot_prompt = S["input_tokens"] + S["cache_read_input_tokens"]
    valid = sum(bool(r["valid"]) for r in ok)
    filtered = sum(1 for r in rows if r.get("filtered"))
    repaired = sum(1 for r in rows if r.get("repaired"))
    print("=== MiMo run {} ({}), model {} ===".format(run, meta.get("mode", "batch/unknown"), meta["model"]))
    print("requests: {:,} succeeded, {:,} not succeeded; valid labels: {:,} ({:.1%})".format(
        n, len(rows) - n, valid, valid / n))
    if filtered or repaired:
        print("refused by MiMo's content filter (no label): {}; repaired (unquoted label words / mentions_ai string): {}".format(filtered, repaired))
    print("finish reasons: {}".format(dict(__import__("collections").Counter(r.get("stop_reason") for r in ok))))
    print("tokens: uncached input {:,}, cache-hit input {:,}, output {:,}  (mean output {:.0f}/request)".format(
        S["input_tokens"], S["cache_read_input_tokens"], S["output_tokens"], S["output_tokens"] / n))
    print("cache-hit share of prompt: {:.1%}   ({} requests with any cache hit)".format(
        S["cache_read_input_tokens"] / tot_prompt if tot_prompt else 0,
        sum(r["usage"]["cache_read_input_tokens"] > 0 for r in ok)))
    rc = [r.get("reasoning_chars", 0) for r in ok]
    print("reasoning_content present in {:,} replies (mean {:.0f} chars)".format(sum(1 for x in rc if x), sum(rc) / n))
    p = PRICES.get(meta["model"])
    if p:
        mode = a.mode or ("realtime" if meta.get("mode") == "realtime" else "batch")
        i, c, o = p[mode]
        cost = (S["input_tokens"] * i + S["cache_read_input_tokens"] * c + S["output_tokens"] * o) / 1e6
        per = cost / n
        print("\ncost at {} prices (assumes no cache-write fee): ${:.4f} for {:,} requests".format(mode, cost, n))
        print("extrapolated: full corpus one run (x{:,} x 1.03 retries) ~ ${:,.2f}".format(FULL_CORPUS_N, per * FULL_CORPUS_N * 1.03))
        print("check the console's usage page (Inference Type: {}) against this.".format("Batch Inference" if mode == "batch" else "real-time"))
    if meta.get("codebook_matches_haiku_pilot") is False:
        print("\nWARNING: this run used a different codebook from the Haiku pilot; agreement with it is not like-for-like.")
    print("\nNext: python3 scripts/10_compare_runs.py data/pilot {}   # agreement with Haiku".format(run))


# ----------------------------------------------------------------------------- main
def add_request_args(p):
    p.add_argument("--model", default="mimo-v2.6-flash", choices=sorted(PRICES), help="lowercase model ID")
    p.add_argument("--prompt-file", default=str(pilot.PROMPT_FILE))
    p.add_argument("--schema-in-prompt", dest="schema_in_prompt", action="store_true", default=True,
                   help="append the output keys and allowed values to the system prompt (default: on)")
    p.add_argument("--no-schema-in-prompt", dest="schema_in_prompt", action="store_false")
    p.add_argument("--response-format", choices=["none", "json_object", "json_schema"], default="none",
                   help="API-level JSON mode; docs don't say it's supported - test with `smoke --try-formats` first")
    p.add_argument("--max-tokens", type=int, default=2048, help="includes any thinking tokens")
    p.add_argument("--max-tokens-param", choices=["max_completion_tokens", "max_tokens"], default="max_completion_tokens")
    p.add_argument("--extra-body", help='JSON merged into every request body, e.g. a thinking/reasoning setting '
                                        'from the docs: \'{"reasoning": {"effort": "none"}}\'')


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)

    s = sub.add_parser("smoke", help="real-time test on a few pilot comments (API key, ~$0.01)")
    add_request_args(s)
    s.add_argument("--input", default=str(ROOT / "data" / "pilot" / "pilot_sample.csv"))
    s.add_argument("--n", type=int, default=5)
    s.add_argument("--limit", type=int, default=0)
    s.add_argument("--seed", type=int, default=2026)
    s.add_argument("--try-formats", action="store_true", help="also try json_object and json_schema on one comment")
    s.add_argument("--run-dir", default=str(ROOT / "data" / "mimo_smoke"))
    s.add_argument("--rt-base")
    s.set_defaults(fn=cmd_smoke)

    b = sub.add_parser("build", help="offline: write the request files for a run")
    add_request_args(b)
    b.add_argument("--run-dir", required=True)
    b.add_argument("--input", default=str(ROOT / "data" / "clean" / "reddit_comments_clean.csv"))
    b.add_argument("--split", choices=["dev", "test"])
    b.add_argument("--no-eligible-filter", action="store_true")
    b.add_argument("--sample", type=int, default=0)
    b.add_argument("--seed", type=int, default=2026)
    b.add_argument("--limit", type=int, default=0)
    b.add_argument("--max-mb", type=float, default=100.0, help="max size per request file (batch limit 128 MB)")
    b.add_argument("--n-per-file", type=int, default=0)
    b.add_argument("--overwrite", action="store_true")
    b.set_defaults(fn=cmd_build)

    for name, fn, h in [("submit", cmd_submit, "upload and create batches (API key, billable)"),
                        ("status", cmd_status, "progress of every batch (API key)"),
                        ("fetch", cmd_fetch, "download and merge results (API key)")]:
        p = sub.add_parser(name, help=h)
        p.add_argument("--run-dir", required=True)
        p.add_argument("--batch-base", help="batch base URL (default: the one on your console's Batch tasks page)")
        if name == "submit":
            p.add_argument("--retry", action="store_true")
            p.add_argument("--yes", action="store_true")
            p.add_argument("--window", default="24h", help="completion_window sent to the API")
        if name == "status":
            p.add_argument("--wait", action="store_true")
            p.add_argument("--interval", type=int, default=120)
        p.set_defaults(fn=fn)

    r = sub.add_parser("realtime", help="send the run's requests as ordinary chat calls (API key, billable)")
    r.add_argument("--run-dir", required=True)
    r.add_argument("--workers", type=int, default=4)
    r.add_argument("--progress", type=int, default=100)
    r.add_argument("--rt-base")
    r.add_argument("--yes", action="store_true")
    r.set_defaults(fn=cmd_realtime)

    rp = sub.add_parser("report", help="offline: validity, cache use, tokens and cost of a finished run")
    rp.add_argument("--run-dir", required=True)
    rp.add_argument("--mode", choices=["batch", "realtime"], help="price list to use (default: how the run was sent)")
    rp.set_defaults(fn=cmd_report)

    a = ap.parse_args()
    a.fn(a)


if __name__ == "__main__":
    main()
