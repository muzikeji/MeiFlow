#!/usr/bin/env python3
"""Reproducible statistics for tests/ (docs/BASELINE.md "测试现状").

Classification, as BASELINE defines it:
  compiles   the script invokes cc / clang / xcrun (it builds real code)
  slice      a compiling script that first cuts text out of a production
             source file (index / sed -n / awk over Runtime|SmallWindow|
             QuickReply|Barrage|prefs|Diagnostics) before compiling it
  textOnly   no compiler: a source-text guard rail
  unreferenced  a tests/*.sh that neither tests/run.sh nor a script run.sh
             names ever names (run.sh invokes every test script explicitly;
             there is no glob; a helper such as materialize_*.sh is reached
             through the scripts that call it)

Usage: python3 tools/audit_tests.py [--list]
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TESTS = os.path.join(ROOT, "tests")
PRODUCTION = r"(Runtime|SmallWindow|QuickReply|Barrage|Notification|prefs|Diagnostics)/"
COMPILER = re.compile(r"(^|[\s(;&|])(cc|clang|xcrun)\b")
SLICER = re.compile(r"\bindex\(|\bsed -n\b|\bawk\b")


def read(path):
    with open(path, encoding="utf-8", errors="ignore") as handle:
        return handle.read()


def main(argv):
    listing = "--list" in argv
    names = sorted(os.listdir(TESTS))
    scripts = [n for n in names if n.endswith(".sh")]
    templates = [n for n in names if n.endswith(".m.in")]
    run_text = read(os.path.join(TESTS, "run.sh"))
    bodies = {name: read(os.path.join(TESTS, name)) for name in scripts}
    # Reached from run.sh directly, or through a script run.sh names (helpers).
    referenced = {n for n in scripts if n == "run.sh" or n in run_text}
    referenced |= {n for n in scripts if any(n in bodies[r] for r in referenced if r != n)}
    compiles, slices, text_only, unreferenced = [], [], [], []
    for name in scripts:
        body = bodies[name]
        if COMPILER.search(body):
            compiles.append(name)
            if SLICER.search(body) and re.search(PRODUCTION, body):
                slices.append(name)
        else:
            text_only.append(name)
        if name not in referenced:
            unreferenced.append(name)
    candidate = re.compile(r"[0-9]{3}")
    named_after_candidate = [n for n in scripts + templates if candidate.search(n)]
    result = {
        "files": len(names),
        "shellScripts": len(scripts),
        "compiles": len(compiles),
        "slices": len(slices),
        "textOnly": len(text_only),
        "templates": len(templates),
        "unreferencedByRunSh": unreferenced,
        "namesWithCandidateNumber": len(named_after_candidate),
    }
    if listing:
        result["compileList"] = compiles
        result["sliceList"] = slices
        result["textOnlyList"] = text_only
    json.dump(result, sys.stdout, ensure_ascii=False, indent=2)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
