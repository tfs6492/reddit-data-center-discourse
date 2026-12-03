"""Turn a (revised) rubric JSON back into a system prompt for the production pipeline.

  python autorubric/rubric_to_prompt.py autorubric/improve_run1/rubric_best.json \
      annotation/codebook_system_prompt_v2.md
then: python scripts/09_run_batches.py build ... --prompt-file annotation/codebook_system_prompt_v2.md

The worked examples are copied from the current prompt (annotation/codebook_system_prompt.md,
section "# Examples"). NOTE: rubric_v1 has the reason economic_competitiveness (codebook v1.0),
which annotation/annotation_schema.json does not list yet: add it to the schema's reasons enum
before a production run, or the model cannot output it.
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
src, dst = Path(sys.argv[1]), Path(sys.argv[2])
rub = json.loads(src.read_text())
crit = {c["name"]: c for c in rub["criteria"]}

out = ["You are a careful research annotator for a study of how members of online communities "
       "perceive data centers from 2020 to the present. You read ONE Reddit comment at a time, "
       "with the thread it belongs to, and code it using the codebook below. Your labels are used "
       "for statistical analysis, so consistency matters more than cleverness. Return only the "
       "structured JSON object requested; never add commentary.", "",
       "# Instructions and decision rules", "", rub["guidelines"].strip(), "", "# Field definitions", ""]
for name in ["relevant", "stance", "framing", "awareness"]:
    c = crit[name]
    out += [f"## {name}", c["requirement"]]
    out += [f"- {o['label']}" for o in c["options"]] + [""]
reasons = [c for n, c in crit.items() if n.startswith("reason_")]
out += ["## reasons (multi-label; include every reason the commenter gives or clearly implies; an empty list is allowed)"]
for c in reasons:
    out.append(f"- {c['name'][len('reason_'):]}: " + c["requirement"].split(": ", 1)[-1]
               .replace(" Do not infer reasons from the thread title.", ""))
out += ["Only code reasons actually present in the comment's text. Do not infer reasons from the thread title.", ""]
out += ["## mentions_ai", "true if: " + crit["mentions_ai"]["requirement"], ""]
c = crit["confidence"]
out += ["## confidence"] + [f"- {o['label']}" for o in c["options"]] + [""]

cur = (ROOT / "annotation/codebook_system_prompt.md").read_text()
if "# Examples" in cur:
    out += [cur[cur.index("# Examples"):].strip()]
else:
    out += ["Return exactly one JSON object matching the schema. Do not wrap it in markdown."]
dst.write_text("\n".join(out) + "\n")
print(f"wrote {dst} ({len(out)} lines)")
