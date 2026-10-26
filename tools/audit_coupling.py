#!/usr/bin/env python3
"""Coupling and duplication inventory for the product sources.

Usage: python3 tools/audit_coupling.py [--pairs N] [--edges]

* Module edges: every quoted #import / #include between product files,
  grouped by module (SmallWindow split by sub-directory). An edge counts
  distinct (source file, imported file) pairs.
* Duplication: comments and blank lines removed, whitespace collapsed and the
  platform names WeChat / QQ / Douyin folded into one token; every window of
  8 consecutive lines is hashed and file pairs are ranked by shared windows.
  Windows made only of punctuation / short lines are ignored.
Counts are static text facts, not runtime reachability.
"""
from pathlib import Path
import collections
import hashlib
import json
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
PRODUCT = ['Tweak.xm', 'Runtime', 'Barrage', 'QuickReply', 'Notification', 'SmallWindow', 'prefs', 'Diagnostics']
SUFFIXES = {'.m', '.h', '.c', '.inc', '.xm', '.mm'}
WINDOW = 8


def product_files():
    result = []
    for entry in PRODUCT:
        path = ROOT / entry
        if path.is_file():
            result.append(path)
        else:
            result.extend(p for p in sorted(path.rglob('*')) if p.is_file() and p.suffix in SUFFIXES)
    return result


def module(path):
    parts = path.relative_to(ROOT).parts
    if parts[0] == 'SmallWindow' and len(parts) > 2:
        return 'SW/' + parts[1]
    if parts[0] == 'Tweak.xm':
        return 'Tweak'
    return parts[0]


def resolve(source, include, by_name, include_dirs):
    for base in [source.parent, *include_dirs]:
        candidate = (base / include).resolve()
        if candidate.is_file() and ROOT in candidate.parents:
            return candidate
    matches = by_name.get(Path(include).name, [])
    return matches[0] if len(matches) == 1 else None


# Audit D15 (2026-10-22): QuickReply/<process> directories (SpringBoard,
# WeChat, App = the QQ / Douyin runtime, Extension) import only themselves and
# QuickReply/Shared. Every other edge between two QuickReply directories is a
# violation.
def quick_reply_process_violations(files):
    include_dirs = [ROOT, ROOT / 'prefs', *(p for p in (ROOT / 'SmallWindow').iterdir() if p.is_dir())]
    by_name = {}
    for f in files:
        by_name.setdefault(f.name, []).append(f)
    violations = []
    for f in files:
        rel = f.relative_to(ROOT).parts
        if rel[0] != 'QuickReply' or len(rel) < 3 or rel[1] == 'Shared':
            continue
        for inc in re.findall(r'#(?:import|include)\s+"([^"]+)"', f.read_text(errors='ignore')):
            target = resolve(f, inc, by_name, include_dirs)
            if target is None:
                continue
            trel = target.relative_to(ROOT).parts
            if trel[0] == 'QuickReply' and len(trel) >= 3 and trel[1] not in (rel[1], 'Shared'):
                violations.append(f'{"/".join(rel)} -> {"/".join(trel)}')
    return sorted(violations)


def edges(files):
    by_name = collections.defaultdict(list)
    for f in files:
        by_name[f.name].append(f)
    include_dirs = [ROOT, ROOT / 'prefs', *(p for p in (ROOT / 'SmallWindow').iterdir() if p.is_dir())]
    detail = collections.defaultdict(set)
    for f in files:
        text = f.read_text(errors='replace')
        for inc in re.findall(r'^\s*#\s*(?:import|include)\s*"([^"]+)"', text, re.M):
            target = resolve(f, inc, by_name, include_dirs)
            if target is None:
                continue
            a, b = module(f), module(target)
            if a != b:
                detail[(a, b)].add((str(f.relative_to(ROOT)), str(target.relative_to(ROOT))))
    # An edge is a distinct (source file, imported file) pair: a header
    # imported twice by one file counts once (audit F9).
    counts = collections.Counter({pair: len(files_) for pair, files_ in detail.items()})
    return counts, detail


PLATFORM = re.compile(r'WeChat|Wechat|wechat|QQ|qq|Douyin|douyin|Aweme')


def normalized_lines(text):
    text = re.sub(r'/\*.*?\*/', '', text, flags=re.S)
    lines = []
    for line in text.splitlines():
        line = re.sub(r'//.*$', '', line)
        line = re.sub(r'\s+', ' ', line).strip()
        if not line:
            continue
        lines.append(PLATFORM.sub('P', line))
    return lines


def duplication(files):
    windows = collections.defaultdict(set)
    for f in files:
        lines = normalized_lines(f.read_text(errors='replace'))
        for i in range(len(lines) - WINDOW + 1):
            chunk = lines[i:i + WINDOW]
            if sum(len(x) for x in chunk) < 160 or sum(len(x) > 12 for x in chunk) < 5:
                continue
            digest = hashlib.sha1('\n'.join(chunk).encode()).hexdigest()
            windows[digest].add(str(f.relative_to(ROOT)))
    pairs = collections.Counter()
    for owners in windows.values():
        owners = sorted(owners)
        if 1 < len(owners) <= 4:
            for i in range(len(owners)):
                for j in range(i + 1, len(owners)):
                    pairs[(owners[i], owners[j])] += 1
    return pairs


def main():
    files = product_files()
    counts, detail = edges(files)
    pairs = duplication(files)
    limit = 40
    if '--pairs' in sys.argv:
        limit = int(sys.argv[sys.argv.index('--pairs') + 1])
    result = {
        'files': len(files),
        'lines': sum(len(f.read_text(errors='replace').splitlines()) for f in files),
        'moduleEdges': [{'from': a, 'to': b, 'edges': n} for (a, b), n in sorted(counts.items(), key=lambda x: (-x[1], x[0]))],
        'duplicatePairs': [{'a': a, 'b': b, 'sharedWindows': n} for (a, b), n in pairs.most_common(limit)],
        'quickReplyProcessViolations': quick_reply_process_violations(files),
    }
    if '--edges' in sys.argv:
        result['edgeDetail'] = {f'{a} -> {b}': sorted(f'{s} -> {t}' for s, t in v) for (a, b), v in sorted(detail.items())}
    print(json.dumps(result, ensure_ascii=False, indent=1))


if __name__ == '__main__':
    main()
