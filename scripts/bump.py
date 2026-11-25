#!/usr/bin/env python3
"""Set the package version in `control` and refresh docs/BASELINE.md's identity rows.

Usage: python3 scripts/bump.py <package-version> [composition-cell]

The source SHA-256 is the one generate_build_identity.py embeds in every
build (docs/ and tests/ excluded). This script also counts the files, so it
selects them itself and then cross-checks its digest against the generator;
a mismatch means the two file lists drifted and nothing is written.
Without a composition cell the current BASELINE row is kept.
"""
import hashlib
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXCLUDED = {".git", ".theos", "packages", "device-access", "docs", "tests",
            "outputs", "__pycache__", ".playwright-cli", ".claude"}
SUFFIXES = {".m", ".c", ".h", ".xm", ".inc", ".plist", ".png"}
NAMES = {"Makefile", "control", "build.sh", "postinst", "prerm",
         "generate_build_identity.py"}


def source_paths(root):
    return sorted(
        p for p in root.rglob("*")
        if p.is_file() and not EXCLUDED.intersection(p.relative_to(root).parts)
        and (p.suffix in SUFFIXES or p.name in NAMES)
        and p.name != "MFBuildIdentity.generated.h")


def source_sha(root, paths):
    digest = hashlib.sha256()
    for path in paths:
        digest.update(str(path.relative_to(root)).encode() + b"\0" +
                      path.read_bytes() + b"\0")
    return digest.hexdigest()


def generator_sha(root):
    with tempfile.TemporaryDirectory() as directory:
        out = Path(directory) / "identity.h"
        subprocess.run([sys.executable, str(root / "scripts/generate_build_identity.py"),
                        str(root), str(out)], check=True)
        match = re.search(r'MFCandidateSourceSHA @"([0-9a-f]{64})"', out.read_text())
        if match is None:
            sys.exit("generate_build_identity.py did not report a source SHA")
        return match.group(1)


def main():
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    version = sys.argv[1]
    composition = sys.argv[2] if len(sys.argv) == 3 else None
    if not re.fullmatch(r"\d+\.\d+\.\d+-\d+", version):
        sys.exit(f"not a package version: {version}")

    control = ROOT / "control"
    text = control.read_text()
    updated = re.sub(r"^Version: .*$", f"Version: {version}", text, flags=re.M)
    if updated == text and f"Version: {version}" not in text:
        sys.exit("control has no Version line")

    # The digest covers control, so measure it as it will be written.
    control.write_text(updated)
    paths = source_paths(ROOT)
    sha = source_sha(ROOT, paths)
    expected = generator_sha(ROOT)
    if sha != expected:
        control.write_text(text)
        sys.exit(f"source SHA drifted from generate_build_identity.py: {sha} != {expected}")

    baseline = ROOT / "docs/BASELINE.md"
    lines = []
    for line in baseline.read_text().splitlines():
        if line.startswith("| control 版本 |"):
            line = f"| control 版本 | `{version}` | `control` |"
        elif line.startswith("| 组成 |") and composition is not None:
            line = f"| 组成 | {composition} | `git log --oneline` |"
        elif line.startswith("| 当前 source SHA-256 |"):
            line = (f"| 当前 source SHA-256 | `{sha}`（{len(paths)} 个文件） | "
                    "`scripts/generate_build_identity.py` 的同一算法（不含 `docs/`、`tests/`） |")
        lines.append(line)
    baseline.write_text("\n".join(lines) + "\n")
    print(version, sha, len(paths))


if __name__ == "__main__":
    main()
