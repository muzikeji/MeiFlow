#!/usr/bin/env python3
"""Extract MeiFlow's private-ABI touchpoints from the source into a probe manifest.

Collected from Runtime/, SmallWindow/, Barrage/, QuickReply/, Notification/ and Tweak.xm:
  classes   : ObjC class-name literals with system prefixes (SB, FB, FBS, RBS, UI, _UI, BB, BK, UN, Fig, ...)
  selectors : selector literals (@"name:" / @selector(...) / NSSelectorFromString / %hook method heads)
  encodings : (selector, type encoding) pairs that appear in one statement
  ivars     : underscore names used with class_getInstanceVariable / ivar lookups
Outputs contracts.h (C arrays for the probe) and contracts.json (for the diff tool).
Read-only over the source; nothing is executed.
"""
import json, re, sys
from pathlib import Path

ROOT = Path(sys.argv[1]).resolve()
OUT = Path(sys.argv[2]).resolve()
SCAN_DIRS = ["Runtime", "SmallWindow", "Barrage", "QuickReply", "Notification"]
SCAN_FILES = ["Tweak.xm"]
SUFFIXES = {".m", ".h", ".inc", ".xm", ".c"}
CLASS_PREFIXES = ("SB", "FB", "FBS", "RBS", "BS", "BK", "BB", "UN", "UI", "_UI", "LS", "AX", "Fig", "CA", "CM", "PS", "SA", "NC", "TU", "_SB", "AV")
OWN_PREFIX = "MF"

cls_re = re.compile(r'(?:@"|NSClassFromString\(@"|objc_getClass\("|%hook\s+)(_?[A-Z][A-Za-z0-9_]{2,})"?')
sel_lit_re = re.compile(r'@"(_?[a-z][A-Za-z0-9_]*(?::[A-Za-z0-9_:]*)?)"')
sel_at_re = re.compile(r'@selector\(([A-Za-z0-9_:]+)\)')
enc_re = re.compile(r'@"([vBcCsSiIlLqQfdb@#:*?\[\]{}()^0-9"=]+)"')
hook_head_re = re.compile(r'^\s*[-+]\s*\(([^)]*)\)\s*([A-Za-z0-9_]+(?::\s*\([^)]*\)\s*[A-Za-z0-9_]*\s*)*)')
ivar_re = re.compile(r'@"(_[A-Za-z0-9_]+)"')

def looks_like_encoding(s):
    return bool(re.fullmatch(r'[vBcCsSiIlLqQfdb@#:*?\[\]{}()^0-9=]+', s)) and any(ch in s for ch in "@:") and any(ch.isdigit() for ch in s)

def is_system_class(name):
    if name.startswith(OWN_PREFIX): return False
    if name in ("NSObject", "YES", "NO"): return False
    return name.startswith(CLASS_PREFIXES) and not name.startswith("NS")

files = []
for d in SCAN_DIRS:
    files += [p for p in (ROOT / d).rglob("*") if p.suffix in SUFFIXES]
files += [ROOT / f for f in SCAN_FILES if (ROOT / f).exists()]

classes, selectors, encodings, ivars = {}, {}, {}, {}
def note(d, key, src):
    d.setdefault(key, set()).add(src)

for path in sorted(files):
    rel = str(path.relative_to(ROOT))
    text = path.read_text(encoding="utf-8", errors="replace")
    for m in cls_re.finditer(text):
        name = m.group(1)
        if is_system_class(name): note(classes, name, rel)
    in_hook = False
    for line in text.splitlines():
        if line.startswith("%hook "):
            in_hook = True; continue
        if line.startswith("%end"):
            in_hook = False; continue
        if in_hook:
            h = hook_head_re.match(line)
            if h:
                sel = "".join(re.findall(r'([A-Za-z0-9_]+:?)', re.sub(r'\([^)]*\)', '', h.group(2)).replace(" ", "")))
                if sel: note(selectors, sel, rel + " (hook)")
        for m in sel_at_re.finditer(line):
            note(selectors, m.group(1), rel)
        line_sels = []
        for m in sel_lit_re.finditer(line):
            s = m.group(1)
            if looks_like_encoding(s): continue
            if re.fullmatch(r'[a-z]+', s) and len(s) < 3: continue
            note(selectors, s, rel); line_sels.append(s)
        for m in enc_re.finditer(line):
            e = m.group(1)
            if looks_like_encoding(e):
                for s in line_sels: note(encodings, (s, e), rel)
        if "class_getInstanceVariable" in text or "ivar_getOffset" in text or "object_getInstanceVariable" in text:
            for m in ivar_re.finditer(line):
                v = m.group(1)
                if ":" not in v and not v.startswith("_U") and v.count("_") < 4: note(ivars, v, rel)

# selectors that are obviously our own notification/key strings are harmless; keep everything that parses as a selector.
# v4: classes reached only at runtime (listed by hand in runtime-classes.txt).
runtime_list = OUT / "runtime-classes.txt"
if runtime_list.exists():
    for raw in runtime_list.read_text(encoding="utf-8").splitlines():
        name = raw.strip()
        if name and not name.startswith("#"): note(classes, name, "runtime-classes.txt")
classes_s = sorted(classes); selectors_s = sorted(selectors); ivars_s = sorted(ivars)
enc_pairs = sorted(encodings)
manifest = {
    "classes": {c: sorted(classes[c]) for c in classes_s},
    "selectors": {s: sorted(selectors[s]) for s in selectors_s},
    "encodings": [{"selector": s, "types": e, "sources": sorted(encodings[(s, e)])} for (s, e) in enc_pairs],
    "ivars": {v: sorted(ivars[v]) for v in ivars_s},
}
(OUT / "contracts.json").write_text(json.dumps(manifest, indent=1, ensure_ascii=False), encoding="utf-8")
def carr(name, items):
    body = ",\n".join('    "%s"' % i.replace('\\', '\\\\').replace('"', '\\"') for i in items)
    return "static const char *const %s[] = {\n%s\n};\nstatic const unsigned %sCount = %d;\n" % (name, body, name, len(items))
h = "// Generated by extract_contracts.py; do not edit.\n"
h += carr("MFProbeClasses", classes_s) + carr("MFProbeSelectors", selectors_s) + carr("MFProbeIvars", ivars_s)
h += "typedef struct { const char *selector; const char *types; } MFProbeEncoding;\n"
h += "static const MFProbeEncoding MFProbeEncodings[] = {\n" + ",\n".join('    {"%s", "%s"}' % (s, e) for (s, e) in enc_pairs) + "\n};\n"
h += "static const unsigned MFProbeEncodingsCount = %d;\n" % len(enc_pairs)
(OUT / "contracts.h").write_text(h, encoding="utf-8")
print("classes", len(classes_s), "selectors", len(selectors_s), "encodings", len(enc_pairs), "ivars", len(ivars_s))
