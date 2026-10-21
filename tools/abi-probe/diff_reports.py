#!/usr/bin/env python3
"""Compare two MeiFlow ABI probe reports (baseline vs candidate build).

Usage: python3 diff_reports.py <baseline.plist|json> <candidate.plist|json> <contracts.json> [markdown-out]
Prints a Markdown summary: classes missing, selectors missing or re-typed per class,
source-declared encodings that match on the baseline but not on the candidate, ivar changes.
Each broken item lists the MeiFlow source files that reference it (from contracts.json).
"""
import json, plistlib, sys
from pathlib import Path

def load(path):
    p = Path(path)
    if p.suffix == ".json": return json.loads(p.read_text(encoding="utf-8"))
    with open(p, "rb") as f: return plistlib.load(f)

base, cand, contracts = load(sys.argv[1]), load(sys.argv[2]), json.loads(Path(sys.argv[3]).read_text(encoding="utf-8"))
out = []
def line(s=""): out.append(s)
def srcs(sel): return ", ".join(x.replace(" (hook)", "†") for x in contracts["selectors"].get(sel, [])[:4])
bl, cl = base["classes"], cand["classes"]
line(f"# ABI diff: baseline {base['osBuild']} ({base['osVersion']}, {base['machine']}) → candidate {cand['osBuild']} ({cand['osVersion']}, {cand['machine']})")
line()
missing = sorted(c for c in bl if bl[c]["present"] and not cl.get(c, {}).get("present"))
newonly = sorted(c for c in cl if cl[c]["present"] and not bl.get(c, {}).get("present"))
line(f"## Classes: {len(missing)} present on baseline but missing on candidate; {len(newonly)} only on candidate")
for c in missing: line(f"- MISSING `{c}` (image {bl[c].get('image','')}; sources: {', '.join(contracts['classes'].get(c, [])[:3])})")
for c in newonly: line(f"- candidate-only `{c}`")
moved = [(c, bl[c].get("superclass"), cl[c].get("superclass")) for c in bl if bl[c]["present"] and cl.get(c, {}).get("present") and bl[c].get("superclass") != cl[c].get("superclass")]
if moved:
    line(f"\n### Superclass changed ({len(moved)})")
    for c, a, b in moved: line(f"- `{c}`: {a} → {b}")
line()
sel_missing, sel_retyped, sel_same, sel_candonly = [], [], 0, []
for c in sorted(bl):
    if not bl[c]["present"] or not cl.get(c, {}).get("present"): continue
    bm, cm = bl[c].get("methods", {}), cl[c].get("methods", {})
    for sel in sorted(bm):
        for kind in ("instance", "class"):
            if kind not in bm[sel]: continue
            if kind not in cm.get(sel, {}): sel_missing.append((c, sel, kind, bm[sel][kind]))
            elif cm[sel][kind] != bm[sel][kind]: sel_retyped.append((c, sel, kind, bm[sel][kind], cm[sel][kind]))
            else: sel_same += 1
    for sel in sorted(cm):
        for kind in ("instance", "class"):
            if kind in cm[sel] and kind not in bm.get(sel, {}): sel_candonly.append((c, sel, kind))
line(f"## Selectors on shared classes: {sel_same} identical, {len(sel_missing)} missing on candidate, {len(sel_retyped)} re-typed, {len(sel_candonly)} candidate-only")
line("\n### Missing on candidate")
for c, sel, kind, types in sel_missing: line(f"- `{c}` {kind} `{sel}` ({types}) — {srcs(sel)}")
line("\n### Type encoding differs")
for c, sel, kind, a, b in sel_retyped: line(f"- `{c}` {kind} `{sel}`: {a} → {b} — {srcs(sel)}")
line("\n### Candidate-only (selector gone in the baseline build)")
for c, sel, kind in sel_candonly: line(f"- `{c}` {kind} `{sel}`")
line()
be = {(e["selector"], e["expected"]): e for e in base["encodingChecks"]}
ce = {(e["selector"], e["expected"]): e for e in cand["encodingChecks"]}
broken = [k for k in be if be[k]["matches"] and not ce.get(k, {}).get("matches")]
fixed = [k for k in be if not be[k]["matches"] and ce.get(k, {}).get("matches")]
line(f"## Source-declared encodings: {sum(1 for k in be if be[k]['matches'])} match on baseline, {len(broken)} of them break on candidate, {len(fixed)} match only on candidate")
for sel, exp in sorted(broken):
    actual = ce.get((sel, exp), {}).get("actual", [])
    line(f"- `{sel}` expected `{exp}` — candidate: {'; '.join(actual) if actual else 'not implemented'} — {srcs(sel)}")
line()
bi, ci = base.get("ivarOwners", {}), cand.get("ivarOwners", {})
line(f"## Ivars: {len(bi)} found on baseline, {len(ci)} on candidate")
for v in sorted(set(bi) | set(ci)):
    bo, co = sorted(bi.get(v, [])), sorted(ci.get(v, []))
    detail = []
    for c in sorted(set(bo) | set(co)):
        a = bl.get(c, {}).get("ivars", {}).get(v); b = cl.get(c, {}).get("ivars", {}).get(v)
        if a and not b: detail.append(f"{c}: missing on candidate")
        elif b and not a: detail.append(f"{c}: candidate-only")
        elif a and b and (a["offset"] != b["offset"] or a["types"] != b["types"]): detail.append(f"{c}: {a['types']}@{a['offset']} → {b['types']}@{b['offset']}")
    line(f"- `{v}`: {'; '.join(detail) if detail else 'same'}")
text = "\n".join(out)
if len(sys.argv) > 4: Path(sys.argv[4]).write_text(text + "\n", encoding="utf-8")
print(text)
