#!/usr/bin/env python3
"""Safely unpack an idevicesyslog tar and extract only MeiFlow camera evidence."""
from __future__ import annotations

import json
import os
from pathlib import Path, PurePosixPath
import shutil
import subprocess
import sys
import tarfile


def main() -> int:
    if len(sys.argv) != 2:
        print("Usage: python3 tools/analyze_camera_archive.py <USB-log-tar>", file=sys.stderr)
        return 2
    root = Path(__file__).resolve().parents[1]
    source = Path(sys.argv[1]).resolve(strict=True)
    evidence_root = (root / "device-access").resolve()
    if evidence_root not in source.parents:
        raise ValueError("Archive must be under this project's device-access directory")
    destination = source.parent / (source.stem + "-unpacked.logarchive")
    os.umask(0o077)
    if destination.exists():
        raise FileExistsError("Refusing to overwrite an existing extracted archive")
    with tarfile.open(source, "r:*") as archive:
        members = archive.getmembers()
        total = 0
        for member in members:
            path = PurePosixPath(member.name)
            if path.is_absolute() or ".." in path.parts or not (member.isfile() or member.isdir()):
                raise ValueError(f"Unsafe archive member: {member.name!r}")
            total += member.size
        if total > 768 * 1024 * 1024 or len(members) > 50000:
            raise ValueError("Archive exceeds bounded extraction budget")
        destination.mkdir()
        for member in members:
            target = destination.joinpath(*PurePosixPath(member.name).parts)
            if member.isdir():
                target.mkdir(parents=True, exist_ok=True)
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                stream = archive.extractfile(member)
                if stream is None:
                    raise ValueError("Missing archive member bytes")
                with stream, target.open("xb") as output:
                    shutil.copyfileobj(stream, output)
    predicate = " OR ".join(
        'eventMessage CONTAINS "[MeiFlow] ' + prefix + '"'
        for prefix in ("camera-", "app-lifecycle-diagnostic", "app-lifecycle-server", "app-lifecycle-surface")
    )
    selected = source.parent / "archive-camera.ndjson"
    diagnostics = source.parent / "archive-reader.txt"
    command = ["/usr/bin/log", "show", "--archive", str(destination), "--style", "ndjson",
               "--info", "--debug", "--predicate", predicate]
    with selected.open("w", encoding="utf-8") as output, diagnostics.open("w", encoding="utf-8") as errors:
        result = subprocess.run(command, stdout=output, stderr=errors, timeout=40)
    count = 0
    counts: dict[str, int] = {}
    samples = []
    first = last = None
    with selected.open(encoding="utf-8", errors="replace") as lines:
        for line in lines:
            try:
                event = json.loads(line)
            except json.JSONDecodeError:
                continue
            message = event.get("eventMessage", "")
            if not isinstance(message, str) or "[MeiFlow]" not in message:
                continue
            count += 1
            first = first or event.get("timestamp")
            last = event.get("timestamp")
            category = message.split("[MeiFlow]", 1)[1].strip().split(" ", 1)[0]
            counts[category] = counts.get(category, 0) + 1
            if len(samples) < 20:
                samples.append({"timestamp": event.get("timestamp"),
                                "process": Path(event.get("processImagePath", "")).name,
                                "message": message[:2200]})
    summary = {"logReaderExit": result.returncode, "archiveBytes": source.stat().st_size,
               "unpackedBytes": total, "selectedMessages": count, "first": first, "last": last,
               "categories": counts, "samples": samples,
               "limitations": ["An archive's requested size/age limits are not proof of actual output bounds",
                                "Historical records are not live loaded-image proof",
                                "Zero selected records do not prove camera health or module absence"]}
    (source.parent / "archive-summary.json").write_text(
        json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False, indent=2))
    return result.returncode


if __name__ == "__main__":
    raise SystemExit(main())
