#!/usr/bin/env python3
"""
15_run_muse_ember.py - annotate comments with Meta's Muse Ember 1.1 (muse-ember-1.1) as another
triangulation model next to Claude Haiku and Xiaomi MiMo. A thin wrapper around 11_run_mimo.py:
the same codebook, user message, parsing/repair and results.jsonl format, so 10_compare_runs.py,
09_run_batches.py export and 08_score_model.R work on the run directory unchanged.

Only real-time requests: the Meta Model API docs describe no Batch API.

FREE WINDOW: muse-ember-1.1 is free on the Meta Model API until 11:59pm PT, 2026-12-15, at
150 requests/min and 3M tokens/min per team. After that: $0.07 input / $0.002 cached input /
$0.35 output per 1M tokens (prices below; cost lines print list prices even while it's free).
Re-check https://dev.meta.ai/docs/pricing-rate-limits before relying on this.

Reasoning: Muse Ember always reasons (reasoning_effort "none" -> HTTP 400) and defaults to "max".
This script sends reasoning_effort "low" by default to keep output tokens and latency small;
change it with --reasoning-effort (minimal|low|medium|high|xhigh|max). Reasoning tokens count
against --max-tokens.

Pilot = the human gold set, scored exactly like Haiku (data/runs/gold_test_final) and MiMo
(data/runs/mimo_*_v2_2_*, mimo_test_final_think), with codebook v2.2 (the default here).
From the project root:

  python3 scripts/15_run_muse_ember.py smoke                    # 5 comments: key works, JSON valid, cache reported?
  python3 scripts/15_run_muse_ember.py build --run-dir data/runs/ember_dev_v2_2 --input data/gold/gold_master.csv --split dev --no-eligible-filter
  python3 scripts/15_run_muse_ember.py realtime --run-dir data/runs/ember_dev_v2_2
  python3 scripts/15_run_muse_ember.py report --run-dir data/runs/ember_dev_v2_2
  python3 scripts/09_run_batches.py export --run-dir data/runs/ember_dev_v2_2
  Rscript scripts/08_score_model.R --labels data/runs/ember_dev_v2_2/labels.csv --split dev
  # then the same four steps with --split test and data/runs/ember_test_v2_2 (score with --split test)
  python3 scripts/10_compare_runs.py data/runs/gold_test_final data/runs/ember_test_v2_2   # Ember vs Haiku

KEY: reads MODEL_API_KEY (the name Meta's docs use) from the environment or the git-ignored .env
file in the project root; never printed. Python 3.9+, standard library only.
"""
import importlib.util
import json
import os
import sys
import threading
import time
import urllib.error
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
_spec = importlib.util.spec_from_file_location("mimo", ROOT / "scripts" / "11_run_mimo.py")
m = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(m)
rb = m.rb

MODEL = "muse-ember-1.1"
REASONING_EFFORTS = ["minimal", "low", "medium", "high", "xhigh", "max"]

# Point the MiMo adapter at Meta's Model API.
m.__doc__ = __doc__
m.RT_BASE = "https://api.meta.ai/v1"
# USD per 1M tokens: (input, cached input, output). No batch tier; the same numbers fill both slots
# because 11_run_mimo's cost helpers look up both.
_P = (0.07, 0.002, 0.35)
m.PRICES = {MODEL: {"batch": _P, "realtime": _P}}
# Compare the codebook with the current Haiku reference run (v2.2 gold test), not the old 500-comment pilot.
m.HAIKU_PILOT_REQUESTS = ROOT / "data" / "runs" / "gold_test_final" / "requests_001.jsonl"
CODEBOOK = ROOT / "annotation" / "codebook_system_prompt_v2_2.md"

_http = m.http

# Pace every API call (first tries and retries alike) under the per-team request limit (150 RPM while free),
# so a full run with many workers doesn't live on 429s. Override with EMBER_RPM=<n> in the environment.
RPM = float(os.environ.get("EMBER_RPM", "140"))
_pace_lock = threading.Lock()
_next_slot = [0.0]


def _pace():
    with _pace_lock:
        now = time.monotonic()
        slot = max(now, _next_slot[0])
        _next_slot[0] = slot + 60.0 / RPM
    if slot > now:
        time.sleep(slot - now)


def _http_bearer_only(method, url, key, body=None, content_type="application/json", timeout=180, realtime_headers=False):
    # 11_run_mimo adds MiMo's extra "api-key" header for real-time calls; Meta only uses Authorization: Bearer.
    _pace()
    try:
        return _http(method, url, key, body, content_type=content_type, timeout=timeout, realtime_headers=False)
    except urllib.error.URLError:
        raise
    except OSError as e:
        # On Python 3.9 a read timeout is socket.timeout, which 11_run_mimo's retry loop doesn't catch:
        # one slow reply killed the 2026-12-10 full run. Re-raise it as URLError so it is retried.
        raise urllib.error.URLError(e)


_result_row = m.result_row


def result_row(custom_id, status_code, body, error=None):
    row = _result_row(custom_id, status_code, body, error)
    code = ((error or {}).get("error") or {}).get("code") if isinstance(error, dict) else None
    if status_code == 400 and code == "content_policy_violation":
        # Meta refused the prompt itself; resending gives the same answer, so mark it like MiMo's content filter.
        row.update(filtered=True, stop_reason="content_filter")
    return row


m.result_row = result_row


m.http = _http_bearer_only


def get_key():
    rb.pilot.load_dotenv()
    k = os.environ.get("MODEL_API_KEY")
    if not k:
        sys.exit("No Meta Model API key found. Put MODEL_API_KEY=... in the git-ignored .env file in the "
                 "project root, or export it in your terminal. Do not paste it into chat.")
    return k


m.get_key = get_key


def add_request_args(p):
    p.add_argument("--model", default=MODEL, choices=[MODEL])
    p.add_argument("--prompt-file", default=str(CODEBOOK), help="default: codebook v2.2, as in the Haiku and MiMo final runs")
    p.add_argument("--schema-in-prompt", dest="schema_in_prompt", action="store_true", default=True,
                   help="append the output keys and allowed values to the system prompt (default: on)")
    p.add_argument("--no-schema-in-prompt", dest="schema_in_prompt", action="store_false")
    p.add_argument("--response-format", choices=["none", "json_object", "json_schema"], default="none",
                   help="json_schema is documented by Meta; json_object is not. Default none = same as the MiMo pilots")
    p.add_argument("--reasoning-effort", choices=REASONING_EFFORTS, default="low",
                   help="Ember always reasons; API default is max (default here: low)")
    p.add_argument("--max-tokens", type=int, default=4096, help="max_completion_tokens; includes reasoning tokens")
    p.add_argument("--max-tokens-param", choices=["max_completion_tokens", "max_tokens"], default="max_completion_tokens")
    p.add_argument("--extra-body", help="JSON merged into every request body (applied after --reasoning-effort)")


m.add_request_args = add_request_args

_request_body = m.request_body


def request_body(row, a, sys_text):
    body = _request_body(row, a, sys_text)
    if getattr(a, "reasoning_effort", None):
        body["reasoning_effort"] = a.reasoning_effort
        if a.extra_body:                      # let an explicit --extra-body win
            body.update(json.loads(a.extra_body))
    return body


m.request_body = request_body

_cmd_build = m.cmd_build


def cmd_build(a):
    _cmd_build(a)
    meta = rb.load_meta(a.run_dir)
    meta.update(vendor="meta", script="scripts/15_run_muse_ember.py", reasoning_effort=a.reasoning_effort)
    rb.save_meta(a.run_dir, meta)
    print("  reasoning_effort={}  (free on the Model API until 11:59pm PT 2026-12-15; cost lines above are list prices)"
          .format(a.reasoning_effort))


m.cmd_build = cmd_build


def _refuse(a):
    sys.exit("The Meta Model API docs describe no Batch API. Use `realtime` instead.")


m.cmd_submit = m.cmd_status = m.cmd_fetch = _refuse


if __name__ == "__main__":
    argv = sys.argv[1:]
    if argv[:1] == ["smoke"] and "--run-dir" not in argv:
        sys.argv.extend(["--run-dir", str(ROOT / "data" / "ember_smoke")])
    m.main()
