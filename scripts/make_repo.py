#!/usr/bin/env python3
"""Build the static APT repo (Sileo / Zebra) from built .deb packages.

Usage: python3 scripts/make_repo.py <repo-dir> <deb> [<deb> ...]

Copies each deb into <repo-dir>/debs/, then writes Packages, Packages.gz,
Packages.bz2 and Release in <repo-dir>. Every field in Packages comes from the
deb's own control file plus the file's size and MD5 / SHA1 / SHA256; the
Release file carries the repo identity, the architectures found, and the
hashes of the Packages files. Debs already in debs/ that are not passed on
the command line stay in the index, so a new version is added, never a
replacement of history. Pure Python: no dpkg / apt tooling needed on the Mac.
"""
import bz2, gzip, hashlib, io, os, shutil, subprocess, sys, tarfile, time
from pathlib import Path

ORIGIN = "MeiFlow"
LABEL = "MeiFlow 魅流"
SUITE = "stable"
CODENAME = "ios"
DESCRIPTION = "魅流 MeiFlow：iOS 16.0–17.x RootHide 越狱插件——真实 App 浮动小窗、通知下拉直达会话、横屏通知弹幕、会话头像 Dock"


def control_of(deb: Path) -> dict:
    """Read the control file out of a .deb (ar archive; control.tar.gz/xz/zst)."""
    names = subprocess.run(["ar", "-t", str(deb)], check=True, capture_output=True, text=True).stdout.split()
    member = next(n for n in names if n.startswith("control.tar"))
    data = subprocess.run(["ar", "-p", str(deb), member], check=True, capture_output=True).stdout
    if member.endswith(".zst"):
        data = subprocess.run(["zstd", "-d", "-c"], input=data, check=True, capture_output=True).stdout
        mode = "r:"
    elif member.endswith(".xz"):
        mode = "r:xz"
    elif member.endswith(".lzma"):
        import lzma
        data = lzma.decompress(data)
        mode = "r:"
    else:
        mode = "r:gz"
    with tarfile.open(fileobj=io.BytesIO(data), mode=mode) as tar:
        control = next(m for m in tar.getmembers() if m.name in ("./control", "control"))
        text = tar.extractfile(control).read().decode("utf-8")
    fields, key = {}, None
    for line in text.splitlines():
        if not line.strip():
            continue
        if line[0] in " \t" and key:
            fields[key] += "\n" + line
        else:
            key, _, value = line.partition(":")
            fields[key.strip()] = value.strip()
    return fields


def hashes(path: Path) -> dict:
    data = path.read_bytes()
    return {"MD5sum": hashlib.md5(data).hexdigest(), "SHA1": hashlib.sha1(data).hexdigest(),
            "SHA256": hashlib.sha256(data).hexdigest(), "Size": str(len(data))}


def version_key(v: str):
    """dpkg-ish ordering for X.Y.Z-NNN: numeric pieces compare as numbers."""
    import re
    return [int(p) if p.isdigit() else p for p in re.split(r"[.\-]", v)]


def main(argv):
    if len(argv) < 2:
        print(__doc__); return 2
    repo = Path(argv[1]).resolve()
    debs_dir = repo / "debs"
    debs_dir.mkdir(parents=True, exist_ok=True)
    for arg in argv[2:]:
        src = Path(arg)
        shutil.copy2(src, debs_dir / src.name)
    entries = []
    for deb in sorted(debs_dir.glob("*.deb")):
        fields = control_of(deb)
        fields.update(hashes(deb))
        fields["Filename"] = f"debs/{deb.name}"
        entries.append(fields)
    entries.sort(key=lambda f: (f.get("Package", ""), version_key(f.get("Version", "0"))))
    order = ["Package", "Version", "Architecture", "Section", "Priority", "Maintainer", "Author", "Depends", "Pre-Depends",
             "Conflicts", "Replaces", "Provides", "Installed-Size", "Filename", "Size", "MD5sum", "SHA1", "SHA256",
             "Name", "Homepage", "Depiction", "SileoDepiction", "Icon", "Tag", "Description"]
    blocks = []
    for f in entries:
        lines = [f"{k}: {f[k]}" for k in order if k in f]
        lines += [f"{k}: {v}" for k, v in f.items() if k not in order]
        blocks.append("\n".join(lines))
    packages = "\n\n".join(blocks) + "\n"
    (repo / "Packages").write_text(packages, encoding="utf-8")
    (repo / "Packages.gz").write_bytes(gzip.compress(packages.encode("utf-8"), mtime=0))
    (repo / "Packages.bz2").write_bytes(bz2.compress(packages.encode("utf-8")))
    archs = sorted({f.get("Architecture", "") for f in entries if f.get("Architecture")})
    index_files = ["Packages", "Packages.gz", "Packages.bz2"]
    def sums(algo):
        out = []
        for name in index_files:
            data = (repo / name).read_bytes()
            out.append(f" {getattr(hashlib, algo)(data).hexdigest()} {len(data)} {name}")
        return "\n".join(out)
    release = "\n".join([
        f"Origin: {ORIGIN}", f"Label: {LABEL}", f"Suite: {SUITE}", "Version: 1.0", f"Codename: {CODENAME}",
        f"Architectures: {' '.join(archs)}", "Components: main", f"Description: {DESCRIPTION}",
        "Date: " + time.strftime("%a, %d %b %Y %H:%M:%S UTC", time.gmtime()),
        "MD5Sum:", sums("md5"), "SHA256:", sums("sha256"), ""])
    (repo / "Release").write_text(release, encoding="utf-8")
    newest = {}
    for f in entries:
        newest[f["Package"]] = f["Version"]
    print(f"{len(entries)} package entries; newest: {newest}; architectures: {archs}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
