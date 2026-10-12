#!/usr/bin/env python3
"""Bounded, read-only USB camera diagnostics; never authenticates over SSH.

Run from any directory. Only camera/lifecycle MeiFlow messages are persisted.
The user operates the phone and marks steps 1..4; q stops capture. Generated
evidence stays in the ignored device-access directory, not in production code.
"""
from __future__ import annotations

import argparse
import codecs
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import re
import selectors
import shutil
import signal
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
KEEP = re.compile(r"\[MeiFlow\] (?:camera[- ]|app-lifecycle-(?:diagnostic|server|surface))")
HEADER = re.compile(r"^(?:[A-Z][a-z]{2}\s+\d{1,2}\s+\d{2}:|\d{4}-\d{2}-\d{2}[ T])")
STEPS = {
    "1": "fullscreen_same_camera_entry",
    "2": "lightweight_same_camera_entry",
    "3": "same_camera_back_to_fullscreen",
    "4": "close_camera_and_small_window",
}


def now() -> str:
    return dt.datetime.now().astimezone().isoformat(timespec="milliseconds")


def query(argv: list[str], timeout: float = 8) -> dict:
    try:
        p = subprocess.run(argv, cwd=ROOT, capture_output=True, text=True,
                           encoding="utf-8", errors="replace", timeout=timeout)
        return {"exit": p.returncode, "stdout": p.stdout[:12000], "stderr": p.stderr[:1500]}
    except (OSError, subprocess.TimeoutExpired) as error:
        return {"error": type(error).__name__, "detail": str(error)[:300]}


def write_json(path: Path, value: dict) -> None:
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--udid", help="Optional when exactly one USB device is paired")
    parser.add_argument("--seconds", type=int, default=600, help="Capture bound: 1..600 seconds")
    parser.add_argument("--label", default="camera-ab", help="Evidence label; letters/digits/-/_ only")
    parser.add_argument("--no-input", action="store_true", help="Passive capture without operator markers")
    args = parser.parse_args()
    if not 1 <= args.seconds <= 600 or not re.fullmatch(r"[A-Za-z0-9_-]{1,48}", args.label):
        parser.error("Invalid duration or label")
    for tool in ("idevice_id", "ideviceinfo", "idevicesyslog"):
        if not shutil.which(tool):
            parser.error(f"Missing required local tool: {tool}")
    devices = query(["idevice_id", "-l"])
    ids = devices.get("stdout", "").splitlines()
    udid = args.udid
    if not udid:
        if len(ids) != 1:
            parser.error("Expected one USB device; specify --udid explicitly")
        udid = ids[0]
    if udid not in ids:
        parser.error("Requested USB device is not currently discovered")

    os.umask(0o077)
    stamp = dt.datetime.now().strftime("%Y%m%d-%H%M%S-%f")
    directory = ROOT / "device-access" / f"{args.label}-{stamp}"
    directory.mkdir(parents=True, exist_ok=False)
    manifest = {
        "startedAt": now(), "deviceUDID": udid, "durationLimitSeconds": args.seconds,
        "gitHead": query(["git", "rev-parse", "HEAD"]),
        "control": (ROOT / "control").read_text(encoding="utf-8"),
        "device": {key: query(["ideviceinfo", "-u", udid, "-k", key])
                   for key in ("ProductType", "ProductVersion", "BuildVersion")},
        "filter": KEEP.pattern,
        "limitations": ["No SSH authentication or device mutation", "No UI automation or image capture",
                        "No loaded-UUID proof unless emitted by the running module",
                        "Missing events do not prove a module is absent",
                        "Only selected project camera/lifecycle messages and bounded continuations retained"],
    }
    write_json(directory / "manifest.json", manifest)
    command = ["idevicesyslog", "-u", udid, "--no-colors", "-m", "[MeiFlow]"]
    child = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    mux = selectors.DefaultSelector()
    for stream, name in ((child.stdout, "stdout"), (child.stderr, "stderr")):
        assert stream is not None
        mux.register(stream, selectors.EVENT_READ, name)
    interactive = not args.no_input and sys.stdin.isatty()
    if interactive:
        mux.register(sys.stdin, selectors.EVENT_READ, "marker")
    buffers = {"stdout": "", "stderr": ""}
    decoders = {key: codecs.getincrementaldecoder("utf-8")("replace") for key in buffers}
    stats = {"selectedMessages": 0, "continuationLines": 0, "ignoredLines": 0, "markers": 0}
    carry = 0
    stopped = "duration-limit"
    started = time.monotonic()
    deadline = started + args.seconds
    print(f"EVIDENCE_DIR={directory}", flush=True)
    print("USB 日志采集启动。操作前在本终端输入步骤号并回车：", flush=True)
    print("1 全屏同一相机入口；2 Lightweight 同一入口；3 保留相机页面切回全屏；4 关闭；q 结束。", flush=True)
    if not interactive:
        print("被动采样模式：不记录人工步骤，也不会自动操作手机。", flush=True)
    with (directory / "events.jsonl").open("w", encoding="utf-8") as events, \
            (directory / "camera.log").open("w", encoding="utf-8") as log:
        def emit(kind: str, text: str) -> None:
            events.write(json.dumps({"receivedAt": now(), "elapsedSeconds": round(time.monotonic()-started, 3),
                                     "kind": kind, "text": text}, ensure_ascii=False) + "\n")
            events.flush()
            if kind in ("message", "continuation"):
                log.write(text + "\n")
                log.flush()

        def consume(name: str, line: str) -> None:
            nonlocal carry
            line = line.rstrip("\r")[:32768]
            if name == "stderr" or line.startswith(("[connected:", "[disconnected:")):
                emit("transport", line)
            elif KEEP.search(line):
                stats["selectedMessages"] += 1
                carry = 64
                emit("message", line)
            elif "[MeiFlow]" in line or HEADER.search(line):
                carry = 0
                stats["ignoredLines"] += 1
            elif carry and (line.startswith((" ", "\t")) or line in ("}", ")", ");", "}")):
                carry -= 1
                stats["continuationLines"] += 1
                emit("continuation", line)
            else:
                carry = 0
                stats["ignoredLines"] += 1
        try:
            while time.monotonic() < deadline:
                ready = mux.select(min(.3, max(0, deadline-time.monotonic())))
                for key, _ in ready:
                    name = key.data
                    if name == "marker":
                        text = sys.stdin.readline()
                        if not text:
                            mux.unregister(sys.stdin)
                            continue
                        mark = text.strip().lower()
                        if mark == "q":
                            stopped = "operator-stop"
                            deadline = 0
                            break
                        if mark in STEPS:
                            stats["markers"] += 1
                            emit("operator-marker", f"{mark}:{STEPS[mark]}")
                            print(f"已标记 {mark}，现在进行该手机操作。", flush=True)
                        else:
                            print("仅接受 1/2/3/4/q；不要输入密码或聊天内容。", flush=True)
                        continue
                    chunk = os.read(key.fileobj.fileno(), 65536)
                    if not chunk:
                        mux.unregister(key.fileobj)
                        continue
                    buffers[name] += decoders[name].decode(chunk)
                    while "\n" in buffers[name]:
                        line, buffers[name] = buffers[name].split("\n", 1)
                        consume(name, line)
                    if len(buffers[name]) > 65536:
                        emit("transport", "Oversize incomplete log line dropped")
                        buffers[name] = ""
                if child.poll() is not None and not any(k.data != "marker" for k in mux.get_map().values()):
                    stopped = "log-process-exited"
                    break
        except KeyboardInterrupt:
            stopped = "operator-interrupt"
        finally:
            if child.poll() is None:
                child.send_signal(signal.SIGINT)
            try:
                tail_out, tail_err = child.communicate(timeout=3)
            except subprocess.TimeoutExpired:
                child.kill()
                tail_out, tail_err = child.communicate(timeout=3)
            for name, tail in (("stdout", tail_out), ("stderr", tail_err)):
                text = buffers[name] + decoders[name].decode(tail or b"", final=True)
                for line in text.splitlines():
                    consume(name, line)
            mux.close()
    summary = {**stats, "finishedAt": now(), "stopReason": stopped, "logProcessExit": child.returncode,
               "elapsedSeconds": round(time.monotonic()-started, 3),
               "cameraLogSHA256": hashlib.sha256((directory / "camera.log").read_bytes()).hexdigest(),
               "businessTestPassed": None}
    write_json(directory / "summary.json", summary)
    print(json.dumps(summary, ensure_ascii=False, indent=2), flush=True)
    print(f"日志已停止。返回本次 EVIDENCE_DIR 和 1/2/3/4 的观察结果；没有事件不等于插件未加载。", flush=True)
    return 0 if child.returncode in (0, -signal.SIGINT) and stopped != "log-process-exited" else 1


if __name__ == "__main__":
    raise SystemExit(main())
