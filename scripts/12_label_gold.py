#!/usr/bin/env python3
"""
12_label_gold.py - label your gold-set comments in the terminal, one comment at a time.

    python3 scripts/12_label_gold.py --coder ts              # your real sheet
    python3 scripts/12_label_gold.py --coder ts --practice   # the 30-comment practice round

It reads data/gold/coding_sheet_<coder>.csv (or practice_sheet.csv) and saves every comment
straight into data/gold/coding_sheet_<coder>_done.csv (or practice_sheet_<coder>_done.csv),
the file the merge script expects. It saves after EVERY comment, so you can quit any time
and pick up where you stopped: the next run starts at the first comment without a label.

ONE-KEY MODE (the default in a terminal): no Enter needed for single choices.
    relevant / stance / framing / awareness   press the option's number
    reasons                                   press letters a-m to tick/untick, Enter when done
                                              (Enter with nothing ticked = no reasons)
    mentions_ai                               y or n
    confidence                                h, m or l (or 1, 2, 3)
    summary line                              Enter or space = save + next comment
                                              p = save + previous   g = save + go to a number
                                              q = save + quit       r = redo   s = skip (not saved)
                                              n = add or edit a note
                                              1-7 = change just that answer (from the summary)
    at any question                           ? = codebook definitions   < or Backspace or Up/Left arrow = back
                                              (going back keeps the answer you gave: Enter accepts it)
                                              s = skip   q = quit (this comment not saved)
                                              (at the reasons question: capital S and Q, because
                                              lower-case letters tick reasons)
    When you revisit a labelled comment, Enter keeps the existing answer.
    `--line-mode` switches to typing each answer and pressing Enter (also used automatically
    when input is not a terminal).

REVIEW MODE (after an audit by scripts/13_audit_sheet.py):
    --review data/gold/audit_ts_flags.csv          visits only the comments listed in that file, shows
                                                  the audit flag, and pre-selects your current answers
                                                  (Enter keeps each one)
    --fields reasons,confidence                   asks only those fields (others stay as they are;
                                                  1-7 at the summary still edits any field)
    Progress is kept in <review file>_progress.json, so you can quit and resume. Review time is
    recorded there, not added to seconds_spent.
    --retest  labels the blind re-test sheet (retest_sheet_<coder>.csv) instead of your sheet.

The codebook rules are built in: an off_topic comment gets stance / framing / awareness /
reasons filled in automatically; for an on-topic comment, framing `unclear` is not offered and
stance `none` is marked as bare-link-only (codebook 2.0). `seconds_spent` is recorded per comment.
Standard library only (Python 3.9+; the one-key mode needs macOS or Linux).
"""
import argparse
import csv
import json
import os
import re
import select
import shutil
import sys
import textwrap
import time
from pathlib import Path

try:
    import readline  # noqa: F401  (line editing for the text prompts)
except ImportError:
    pass

ROOT = Path(__file__).resolve().parent.parent
GOLD = ROOT / "data" / "gold"
CODEBOOK = ROOT / "annotation" / "codebook_system_prompt.md"
SCHEMA = json.loads((ROOT / "annotation" / "annotation_schema.json").read_text(encoding="utf-8"))
REASONS = SCHEMA["properties"]["reasons"]["items"]["enum"]
REASON_KEYS = "abcdefghijklmnopqrstuvwxyz"[:len(REASONS)]
LABEL_FIELDS = ["relevant", "stance", "framing", "awareness", "mentions_ai", "confidence"] + ["reason_" + r for r in REASONS]

OPTIONS = {                                   # (value, extra keys that also pick it in one-key mode)
    "relevant": [("about_data_centers", ""), ("related_context", ""), ("off_topic", "")],
    "stance": [("favorable", ""), ("unfavorable", ""), ("neutral_mixed", ""), ("none", "")],
    "framing": [("local_specific_facility", ""), ("regional_state", ""), ("national_abstract", "")],
    "awareness": [("asks_what_dc_is", ""), ("explains_concept", ""), ("assumes_familiarity", ""), ("none_apparent", "")],
    "mentions_ai": [("yes", "y"), ("no", "n")],
    "confidence": [("high", "h"), ("medium", "m"), ("low", "l")],
}
NOTES_ON_OPTION = {("stance", "none"): "bare link only"}
OFF_TOPIC_FILL = {"stance": "none", "framing": "unclear", "awareness": "none_apparent"}
STEPS = ["relevant", "stance", "framing", "awareness", "reasons", "mentions_ai", "confidence"]
AUTO_FIELDS = ["stance", "framing", "awareness", "reasons"]      # filled by the off-topic rule
ENTER, BACKSPACE = ("\r", "\n"), ("\x7f", "\x08")


class Quit(Exception):
    pass


class Skip(Exception):
    pass


class Back(Exception):
    pass


# ----------------------------------------------------------------------------- keyboard
def getch():
    """One keypress without Enter (POSIX). Arrow keys and other escape sequences are ignored."""
    import termios
    import tty
    fd = sys.stdin.fileno()
    old = termios.tcgetattr(fd)
    try:
        tty.setcbreak(fd)                      # no echo, no line buffering; Ctrl-C still works
        ch = os.read(fd, 1).decode("utf-8", "ignore")
        if ch == "\x1b":                       # escape sequence: Up / Left arrow = back, others ignored
            seq = ""
            while select.select([fd], [], [], 0.02)[0]:
                seq += os.read(fd, 8).decode("utf-8", "ignore")
            return "UP" if seq in ("[A", "OA", "[D", "OD") else ""
        return ch
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, old)


# ----------------------------------------------------------------------------- display
class Style:
    def __init__(self, on):
        c = (lambda code: "\033[" + code + "m") if on else (lambda code: "")
        self.b, self.dim, self.cyan, self.yellow, self.green, self.red, self.end = (
            c("1"), c("2"), c("36"), c("33"), c("32"), c("31"), c("0"))


def width():
    return max(60, min(shutil.get_terminal_size((100, 30)).columns, 110))


def wrap(text, indent="   "):
    w = width() - len(indent)
    out = []
    for para in (text or "").split("\n"):
        out.extend(textwrap.wrap(para, w) or [""])
    return "\n".join(indent + line for line in out)


def codebook_definitions():
    """field -> (intro lines, [(value, definition)]) parsed from the codebook's '## field' sections."""
    defs, field = {}, None
    if not CODEBOOK.exists():
        return defs
    for line in CODEBOOK.read_text(encoding="utf-8").splitlines():
        m = re.match(r"^## (\w+)", line)
        if m:
            field = m.group(1)
            defs[field] = ([], [])
            continue
        if line.startswith("# "):
            field = None
            continue
        if field and line.strip():
            m = re.match(r"^- ([a-z_]+): (.*)$", line)
            if m:
                defs[field][1].append((m.group(1), m.group(2)))
            else:
                defs[field][0].append(line.strip())
    return defs


# ----------------------------------------------------------------------------- the sheet
def load_sheet(src, dst):
    path = dst if dst.exists() else src
    with open(path, encoding="utf-8-sig", newline="") as f:
        rows = list(csv.DictReader(f))
        fields = list(rows[0].keys()) if rows else []
    missing = [c for c in LABEL_FIELDS + ["seconds_spent", "notes", "item_id", "comment"] if c not in fields]
    if missing:
        sys.exit("{} is missing columns: {}".format(path, ", ".join(missing)))
    return rows, fields


def save_sheet(rows, fields, dst):
    tmp = dst.with_suffix(".tmp")
    with open(tmp, "w", encoding="utf-8-sig", newline="") as f:     # BOM: Excel reads it as UTF-8
        w = csv.DictWriter(f, fieldnames=fields, quoting=csv.QUOTE_ALL)
        w.writeheader()
        w.writerows(rows)
    os.replace(tmp, dst)                                              # atomic: never a half-written file


def is_labelled(row):
    return bool((row.get("relevant") or "").strip())


# ----------------------------------------------------------------------------- the labeller
class Labeller:
    def __init__(self, rows, fields, dst, style, defs, fast, clear):
        self.rows, self.fields, self.dst, self.s, self.defs = rows, fields, dst, style, defs
        self.fast, self.clear = fast, clear
        self.review = None                    # review mode: dict set up by setup_review()

    # ---------------------------------------------------------------- review mode
    def setup_review(self, path, ask_fields):
        with open(path, encoding="utf-8-sig", newline="") as f:
            items = list(csv.DictReader(f))
        if not items or "item_id" not in items[0]:
            sys.exit("{} has no item_id column.".format(path))
        idx = {r["item_id"]: i for i, r in enumerate(self.rows)}
        missing = [x["item_id"] for x in items if x["item_id"] not in idx]
        if missing:
            sys.exit("{} lists comments that are not in your sheet: {}".format(path.name, ", ".join(missing[:5])))
        prog = path.with_name(path.stem + "_progress.json")
        done = json.loads(prog.read_text(encoding="utf-8")).get("reviewed", {}) if prog.exists() else {}
        self.review = {"order": [idx[x["item_id"]] for x in items],
                       "flags": {idx[x["item_id"]]: (x.get("explain") or x.get("flags") or "").strip() for x in items},
                       "fields": ask_fields, "progress": prog, "done": done}

    def save_progress(self):
        self.review["progress"].write_text(json.dumps({"reviewed": self.review["done"]}, indent=1), encoding="utf-8")

    def next_unreviewed(self, j):
        order, done = self.review["order"], self.review["done"]
        n = len(order)
        for k in list(range(j, n)) + list(range(0, min(j, n))):
            if self.rows[order[k]]["item_id"] not in done:
                return k
        return -1

    # ---------------------------------------------------------------- screen
    def show(self, i, pos=None):
        s, r = self.s, self.rows[i]
        done = sum(is_labelled(x) for x in self.rows)
        if self.clear:
            print("\033[2J\033[H", end="")
        bar = "[{:>3} / {}]  r/{}  ·  {}".format(i + 1, len(self.rows), r.get("subreddit", ""), r.get("month", ""))
        print(s.dim + "─" * width() + s.end)
        if pos is not None:
            rv = self.review
            print(s.b + "REVIEW {} of {}".format(pos + 1, len(rv["order"])) + s.end + s.dim +
                  "      reviewed {} · asking: {}".format(len(rv["done"]), ", ".join(rv["fields"])) + s.end)
        print(s.b + bar + s.end + s.dim + "      labelled {} of {}".format(done, len(self.rows)) + s.end)
        if pos is not None and self.review["flags"].get(i):
            for part in self.review["flags"][i].split(" | "):
                print(s.yellow + wrap("AUDIT " + part, "   ") + s.end)
        elif is_labelled(r):
            print(s.yellow + "   (already labelled: Enter keeps each existing answer)" + s.end)
        print(s.dim + "─" * width() + s.end)
        print(s.b + "THREAD" + s.end)
        print(wrap(r.get("thread_title", "")))
        if (r.get("replying_to") or "") and r.get("replying_to") != r.get("thread_title"):
            print(s.b + "REPLYING TO" + s.end + s.dim + "  (context only)" + s.end)
            print(s.dim + wrap(r.get("replying_to", "")) + s.end)
        if (r.get("quoted_text") or "").strip():
            print(s.b + "QUOTED" + s.end + s.yellow + "  (NOT the commenter's own words)" + s.end)
            print(s.dim + wrap(r["quoted_text"]) + s.end)
        print(s.b + s.cyan + "COMMENT  (code this)" + s.end)
        print(s.cyan + wrap(r.get("comment", "")) + s.end)
        print(s.dim + "─" * width() + s.end)

    def help(self, field):
        s = self.s
        intro, items = self.defs.get(field, ([], []))
        print("\n" + s.green + "  Codebook, {}:".format(field) + s.end)
        for line in intro[:2]:
            print(s.green + wrap(line, "    ") + s.end)
        for v, d in items:
            print(s.green + wrap("{}: {}".format(v, d), "    ") + s.end)
        if not intro and not items:
            print(s.green + "    (no definitions found in {})".format(CODEBOOK.name) + s.end)

    def key_for(self, n, extra):
        return extra if (self.fast and extra) else str(n)

    def option_line(self, field, opts):
        s = self.s
        return "   ".join("{}{}{} {}{}".format(s.b, self.key_for(n, extra), s.end, v,
                                            " (" + NOTES_ON_OPTION[(field, v)] + ")" if (field, v) in NOTES_ON_OPTION else "")
                         for n, (v, extra) in enumerate(opts, 1))

    # ---------------------------------------------------------------- one choice
    def ask_choice(self, field, opts, default):
        s = self.s
        keys = {}
        for n, (v, extra) in enumerate(opts, 1):
            keys[str(n)] = v
            for k in extra:
                keys[k] = v
        head = "{}{:<11}{} {}".format(s.b, field, s.end, self.option_line(field, opts))
        hint = s.dim + ("  [Enter = {}]".format(default) if default else "") + s.end
        while True:
            if self.fast:
                print(head + hint + "  ", end="", flush=True)
                raw = getch()
                k = raw if raw == "UP" else raw.lower()
                if k in ENTER and default:
                    print(s.green + "-> " + default + s.end)
                    return default
                if k in keys:
                    print(s.green + "-> " + keys[k] + s.end)
                    return keys[k]
                print()
            else:
                print(head)
                k = input("   > " + ("[{}] ".format(default) if default else "")).strip().lower()
                if k == "" and default:
                    return default
                if k in keys:
                    return keys[k]
                hits = [v for v, _ in opts if k and v.startswith(k)]
                if len(hits) == 1:
                    return hits[0]
            if k == "?":
                self.help(field)
            elif k in ("<", "UP") or k in BACKSPACE:
                if self.fast:
                    print()
                raise Back()
            elif k == "s":
                raise Skip()
            elif k == "q":
                raise Quit()
            elif k and k not in ENTER:
                print(s.red + "   press {}, ? for definitions, < back, s skip, q quit".format(
                    "/".join(self.key_for(n, e) for n, (_, e) in enumerate(opts, 1))) + s.end)

    # ---------------------------------------------------------------- reasons
    def ask_reasons(self, default):
        s = self.s
        picked = list(default)
        cols, colw = 3, max(len(r) for r in REASONS) + 5
        if self.fast:
            print("{}reasons{}    letters tick / untick, Enter when done (Enter with none ticked = no reasons; 0 clears)".format(s.b, s.end))
            cells = ["{}{}{} {}".format(s.b, k, s.end, r) for k, r in zip(REASON_KEYS, REASONS)]
        else:
            print("{}reasons{}    numbers separated by spaces; Enter = {}".format(s.b, s.end, "keep" if default else "none"))
            cells = ["{}{:>2}{} {}".format(s.b, n, s.end, r) for n, r in enumerate(REASONS, 1)]
        for k in range(0, len(cells), cols):
            print("   " + "".join(c + " " * (colw - len(REASONS[k + j])) for j, c in enumerate(cells[k:k + cols])))
        if not self.fast:
            while True:
                d = " ".join(str(REASONS.index(x) + 1) for x in default)
                ans = input("   > " + ("[{}] ".format(d) if default else "")).strip()
                if ans == "":
                    return list(default)
                if ans == "?":
                    self.help("reasons"); continue
                if ans == "<":
                    raise Back()
                if ans == "s":
                    raise Skip()
                if ans == "q":
                    raise Quit()
                if ans in ("0", "-", "none"):
                    return []
                parts = re.split(r"[\s,]+", ans)
                if all(p.isdigit() and 1 <= int(p) <= len(REASONS) for p in parts):
                    return sorted({REASONS[int(p) - 1] for p in parts}, key=REASONS.index)
                print(s.red + "   ? numbers 1-{} separated by spaces, 0 for none".format(len(REASONS)) + s.end)
        while True:
            shown = ", ".join(sorted(picked, key=REASONS.index)) or "none"
            print("\r\033[K   ticked: " + s.green + shown + s.end + "  ", end="", flush=True)
            k = getch()
            if k in ENTER:
                print()
                return sorted(picked, key=REASONS.index)
            if k == "S":                             # lower-case letters tick reasons, so capitals here
                print(); raise Skip()
            if k == "Q":
                print(); raise Quit()
            k = k.lower()
            if k and k in REASON_KEYS:
                r = REASONS[REASON_KEYS.index(k)]
                picked.remove(r) if r in picked else picked.append(r)
            elif k == "0":
                picked = []
            elif k == "?":
                self.help("reasons")
            elif k in ("<", "up") or k in BACKSPACE:
                print(); raise Back()

    # ---------------------------------------------------------------- one comment
    def ask_step(self, f, new, ctx):
        """Ask one field. Default = this session's answer if any (so going back keeps it), else the saved one."""
        cur, labelled = ctx
        if f == "reasons":
            default = new["reasons"] if "reasons" in new else (cur["reasons"] if labelled else [])
            new[f] = self.ask_reasons(default)
            if "other" in new[f] and "other:" not in new["notes"]:
                what = input("   what is the 'other' reason? (Enter to skip) ").strip()
                if what:
                    new["notes"] = "other: " + what + ("; " + new["notes"] if new["notes"] else "")
        else:
            opts = OPTIONS[f]                     # framing has no `unclear`: off-topic only (codebook 2.0)
            vals = [v for v, _ in opts]
            default = new[f] if new.get(f) in vals else (cur[f] if cur[f] in vals else "")
            new[f] = self.ask_choice(f, opts, default)

    def walk(self, new, ctx, steps, edit=False):
        """Ask `steps` in order. Back (<, Backspace, Up arrow) returns to the previous asked question;
        in edit mode, Back on the first question returns to the summary."""
        step = 0
        while step < len(steps):
            f = steps[step]
            try:
                if f in AUTO_FIELDS and new.get("relevant") == "off_topic":   # off-topic cascade
                    new[f] = [] if f == "reasons" else OFF_TOPIC_FILL[f]
                    new["_auto"] = True
                else:
                    self.ask_step(f, new, ctx)
                    if f == "relevant" and new["relevant"] != "off_topic" and new.pop("_auto", None):
                        for g in AUTO_FIELDS:          # values filled by the cascade are not real answers
                            new.pop(g, None)
                step += 1
            except Back:
                if edit and step == 0:
                    return
                step = max(0, step - 1)
                while step > 0 and new.get("relevant") == "off_topic" and steps[step] in AUTO_FIELDS:
                    step -= 1

    def label(self, i, pos=None):
        r = self.rows[i]
        cur = {f: (r.get(f) or "").strip() for f in ["relevant", "stance", "framing", "awareness", "mentions_ai", "confidence"]}
        cur["reasons"] = [x for x in REASONS if (r.get("reason_" + x) or "").strip() in ("1", "yes", "x")]
        ctx = (cur, is_labelled(r))
        new, t0 = {"notes": (r.get("notes") or "").strip()}, time.time()
        self.show(i, pos)
        if pos is not None and is_labelled(r):
            # review: start from the current answers and ask only the chosen fields
            new.update({f: cur[f] for f in STEPS})
            if cur["relevant"] == "off_topic":
                new["_auto"] = True
            self.summary(new, heading="current answers")
            self.walk(new, ctx, self.review["fields"])
            missing = [f for f in STEPS if f not in new]     # relevance changed to on-topic: ask these
            if missing:
                self.walk(new, ctx, missing)
        else:
            self.walk(new, ctx, STEPS)
        return new, time.time() - t0, ctx

    def edit(self, new, ctx, f):
        """Re-ask one field from the summary, keeping the off-topic rule consistent."""
        try:
            if f in AUTO_FIELDS and new.get("relevant") == "off_topic":
                print(self.s.yellow + "  {} is set by the off-topic rule; change relevant (1) first".format(f) + self.s.end)
                return
            was_off = new.get("relevant") == "off_topic"
            self.walk(new, ctx, [f], edit=True)
            if f == "relevant":
                if new["relevant"] == "off_topic":
                    for g in AUTO_FIELDS:
                        new[g] = [] if g == "reasons" else OFF_TOPIC_FILL[g]
                    new["_auto"] = True
                elif was_off:                         # now on-topic: these need real answers
                    for g in AUTO_FIELDS:
                        new.pop(g, None)
                    self.walk(new, ctx, AUTO_FIELDS)
        except (Skip, Quit):
            print(self.s.yellow + "  (back to the summary)" + self.s.end)

    def summary(self, new, heading=None):
        s = self.s
        reasons = ", ".join(new["reasons"]) or "none"
        n = lambda k: s.b + str(k) + s.end
        print(s.dim + "─" * width() + s.end)
        if heading:
            print(s.dim + "  " + heading + s.end)
        print("  {} relevant {}   {} stance {}   {} framing {}   {} awareness {}".format(
            n(1), new["relevant"], n(2), new["stance"], n(3), new["framing"], n(4), new["awareness"]))
        print("  {} reasons {}   {} mentions_ai {}   {} confidence {}{}".format(
            n(5), reasons, n(6), new["mentions_ai"], n(7), new["confidence"],
            ("   notes: " + new["notes"]) if new.get("notes") else ""))
        if new["relevant"] != "off_topic" and new["stance"] == "none":
            print(s.yellow + "  ! stance none on an on-topic comment: only for a bare link with a data-center title" + s.end)

    def confirm(self, new):
        """Returns one of: '', 'p', 'q', 'r', 's', ('g', N)."""
        s = self.s
        legend = "  Enter save + next   1-7 change that answer   p save + previous   g save + go to   q save + quit   r redo   s skip   n note"
        while True:
            self.summary(new)
            if self.fast:
                print(s.green + legend + s.end + "  ", end="", flush=True)
                k = getch().lower()
                print()
                if k in ENTER or k == " ":
                    return ""
            else:
                k = input(s.green + legend + "  > " + s.end).strip().lower()
                if k == "":
                    return ""
                m = re.match(r"^g\s*(\d+)$", k)
                if m:
                    return ("g", int(m.group(1)))
            if k in ("p", "q", "r", "s"):
                return k
            if k.isdigit() and 1 <= int(k) <= len(STEPS):
                return ("edit", STEPS[int(k) - 1])
            if k == "g":
                num = input("  go to comment number: ").strip()
                if num.isdigit():
                    return ("g", int(num))
            elif k == "n":
                note = input("  note [{}]: ".format(new.get("notes", ""))).strip()
                if note:
                    new["notes"] = note
            elif k:
                print(s.red + "  ? Enter, p, g, q, r, s or n" + s.end)

    def store(self, i, new, secs, add_time=True):
        r = self.rows[i]
        for f in ["relevant", "stance", "framing", "awareness", "mentions_ai", "confidence"]:
            r[f] = new[f]
        for x in REASONS:
            r["reason_" + x] = "1" if x in new["reasons"] else ""
        r["notes"] = new.get("notes", "") or ""
        if add_time:
            prev = float(r.get("seconds_spent") or 0)
            r["seconds_spent"] = str(int(round(prev + secs)))
        save_sheet(self.rows, self.fields, self.dst)

    def run_review(self, start_pos):
        """Visit the review list. Enter = save, mark reviewed, go to the next unreviewed comment."""
        rv, pos = self.review, start_pos
        order, n = rv["order"], len(rv["order"])
        while 0 <= pos < n:
            i = order[pos]
            try:
                new, secs, ctx = self.label(i, pos)
            except Quit:
                return False
            except Skip:
                j = self.next_unreviewed(pos + 1)
                if j in (pos, -1):
                    print(self.s.yellow + "\n  No other comment is left to review." + self.s.end)
                    return False
                pos = j
                continue
            while True:
                ans = self.confirm(new)
                if isinstance(ans, tuple) and ans[0] == "edit":
                    t1 = time.time()
                    self.edit(new, ctx, ans[1])
                    secs += time.time() - t1
                    continue
                break
            new.pop("_auto", None)
            if ans == "r":
                continue
            if ans == "s":
                j = self.next_unreviewed(pos + 1)
                if j in (pos, -1):
                    print(self.s.yellow + "  No other comment is left to review." + self.s.end)
                    return False
                pos = j
                continue
            self.store(i, new, secs, add_time=False)
            item = self.rows[i]["item_id"]
            rv["done"][item] = int(round(rv["done"].get(item, 0) + secs))
            self.save_progress()
            if ans == "":
                pos = self.next_unreviewed(pos + 1)
            elif ans == "p":
                pos = max(0, pos - 1)
            elif isinstance(ans, tuple):
                pos = min(n - 1, max(0, ans[1] - 1))
            elif ans == "q":
                return False
        return True

    def next_open(self, j):
        """next comment without a label, wrapping around once; -1 when everything is labelled."""
        n = len(self.rows)
        for k in list(range(j, n)) + list(range(0, j)):
            if not is_labelled(self.rows[k]):
                return k
        return -1

    def run(self, start):
        i, n = start, len(self.rows)
        while 0 <= i < n:
            try:
                new, secs, ctx = self.label(i)
            except Quit:
                return False
            except Skip:
                j = self.next_open(i + 1)
                if j in (i, -1):
                    print(self.s.yellow + "\n  No other comment is left without a label." + self.s.end)
                    return False
                i = j
                continue
            while True:
                ans = self.confirm(new)
                if isinstance(ans, tuple) and ans[0] == "edit":
                    t1 = time.time()
                    self.edit(new, ctx, ans[1])
                    secs += time.time() - t1
                    continue
                break
            new.pop("_auto", None)
            if ans == "r":                                   # redo: nothing saved
                continue
            if ans == "s":                                   # skip: nothing saved
                j = self.next_open(i + 1)
                if j in (i, -1):
                    print(self.s.yellow + "  No other comment is left without a label." + self.s.end)
                    return False
                i = j
                continue
            self.store(i, new, secs)                         # Enter, p, g and q all SAVE first
            if ans == "":
                i = self.next_open(i + 1)
            elif ans == "p":
                i = max(0, i - 1)
            elif isinstance(ans, tuple):
                i = min(n - 1, max(0, ans[1] - 1))
            elif ans == "q":
                return False
        return True


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--coder", required=True, help="your initials as in the file name: ts, cm or gk")
    ap.add_argument("--practice", action="store_true", help="label the 30-comment practice sheet instead")
    ap.add_argument("--start", type=int, default=0, help="start at comment N (1-based) instead of the first unlabelled one")
    ap.add_argument("--dir", default=str(GOLD), help="folder with the sheets (default data/gold)")
    ap.add_argument("--line-mode", action="store_true", help="type each answer and press Enter (no one-key input)")
    ap.add_argument("--no-color", action="store_true")
    ap.add_argument("--no-clear", action="store_true", help="don't clear the screen between comments")
    ap.add_argument("--review", help="visit only the comments in this CSV (item_id column), e.g. an audit file")
    ap.add_argument("--fields", help="with --review: ask only these fields, comma-separated ({})".format(",".join(STEPS)))
    ap.add_argument("--retest", action="store_true", help="label the blind re-test sheet retest_sheet_<coder>.csv")
    a = ap.parse_args()

    gold = Path(a.dir)
    ask_fields = STEPS
    if a.fields:
        ask_fields = [f.strip() for f in a.fields.split(",") if f.strip()]
        bad = [f for f in ask_fields if f not in STEPS]
        if bad or not a.review:
            sys.exit("--fields needs --review and fields from: {}".format(", ".join(STEPS)) if not bad else
                     "Unknown field(s): {}. Use: {}".format(", ".join(bad), ", ".join(STEPS)))
        ask_fields = [f for f in STEPS if f in ask_fields]
    if a.retest and (a.practice or a.review):
        sys.exit("--retest can't be combined with --practice or --review.")
    if a.retest:
        src, dst = gold / "retest_sheet_{}.csv".format(a.coder), gold / "retest_sheet_{}_done.csv".format(a.coder)
    elif a.practice:
        src, dst = gold / "practice_sheet.csv", gold / "practice_sheet_{}_done.csv".format(a.coder)
    else:
        src, dst = gold / "coding_sheet_{}.csv".format(a.coder), gold / "coding_sheet_{}_done.csv".format(a.coder)
    if not src.exists() and not dst.exists():
        sys.exit("Can't find {}. Check --coder (ts, cm or gk) and that you're in the project root.".format(src))
    rows, fields = load_sheet(src, dst)
    if not dst.exists():
        save_sheet(rows, fields, dst)                      # start a working copy; the blank sheet is never touched
    fast = sys.stdin.isatty() and not a.line_mode and os.name == "posix"
    style = Style(sys.stdout.isatty() and not a.no_color)
    lab = Labeller(rows, fields, dst, style, codebook_definitions(), fast, sys.stdout.isatty() and not a.no_clear)

    if a.review:
        rp = Path(a.review)
        if not rp.exists():
            sys.exit("Can't find {}. Run: python3 scripts/13_audit_sheet.py audit --coder {}".format(rp, a.coder))
        if not dst.exists():
            sys.exit("{} doesn't exist yet: review mode works on a labelled sheet.".format(dst.name))
        lab.setup_review(rp, ask_fields)
        rv = lab.review
        pos = (a.start - 1) if a.start else lab.next_unreviewed(0)
        print("Review of {} ({} comments, {} already reviewed). Asking: {}. Saving to {}.".format(
            rp.name, len(rv["order"]), len(rv["done"]), ", ".join(ask_fields), dst.name))
        if pos == -1:
            print(style.green + "Every comment in this list is reviewed. Use --start N to look at one again." + style.end)
            return
        try:
            lab.run_review(pos)
        except (KeyboardInterrupt, EOFError):
            print()
        left = sum(rows[i]["item_id"] not in rv["done"] for i in rv["order"])
        print("\n{}Saved. {} of {} reviewed{}.{}".format(style.green, len(rv["done"]), len(rv["order"]),
              "; run the same command to continue" if left else "", style.end))
        if not left:
            print("All reviewed. Next: python3 scripts/13_audit_sheet.py log --coder {}".format(a.coder))
        return

    start = (a.start - 1) if a.start else lab.next_open(0)
    done = sum(is_labelled(r) for r in rows)
    shown = dst.relative_to(ROOT) if str(dst).startswith(str(ROOT)) else dst
    print("{} {} comments, {} already labelled. Saving to {}. {}".format(
        "Practice round:" if a.practice else "Blind re-test:" if a.retest else "Coder {}:".format(a.coder), len(rows), done, shown,
        "One-key mode." if fast else "Line mode: type each answer and press Enter."))
    if start == -1:
        print(style.green + "Every comment is already labelled. Use --start N to review one." + style.end)
        return
    try:
        lab.run(start)
    except (KeyboardInterrupt, EOFError):
        print()
    done = sum(is_labelled(r) for r in rows)
    print("\n{}Saved. {} of {} comments labelled{}.{}".format(style.green, done, len(rows),
          "" if done == len(rows) else "; run the same command to continue", style.end))
    if done == len(rows):
        print("All done. Next: " + ("python3 scripts/13_audit_sheet.py retest-score --coder {}".format(a.coder) if a.retest
                                    else "Rscript scripts/07_merge_gold.R{}".format(" --practice" if a.practice else "")))


if __name__ == "__main__":
    main()
