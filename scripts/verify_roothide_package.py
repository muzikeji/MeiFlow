#!/usr/bin/env python3
"""校验 Theos 产出的 deb 包：期间不需要 dpkg。

macOS runner 上没有 dpkg，而 deb 只是 ar 归档，成员为
debian-binary / control.tar.* / data.tar.*，所以这里按 ar 头直接拆。

检查项：
  1. ar 魔数与成员齐全
  2. Architecture 必须是 iphoneos-arm64e（RootHide 方案）
  3. Package / Version 与 control 文件一致
  4. 关键产物存在：MeiFlow.dylib、MeiFlowCamera.dylib、
     MeiFlowPrefs.bundle、meiflow-diagnostics、LaunchDaemons
  5. dylib 的 Mach-O 架构包含 arm64e
"""
from __future__ import annotations

import gzip
import io
import lzma
import re
import struct
import sys
import tarfile

ARM64E_CPU_SUBTYPE = 0x80000002
ARM64_CPU_TYPE = 0x0100000C
CPU_TYPE_ANY = 0xFFFFFFFF
MH_MAGIC_64 = 0xFEEDFACF

REQUIRED_ARTIFACTS = (
    "Library/MobileSubstrate/DynamicLibraries/MeiFlow.dylib",
    "Library/MobileSubstrate/DynamicLibraries/MeiFlowCamera.dylib",
    "Library/PreferenceBundles/MeiFlowPrefs.bundle",
    "usr/bin/meiflow-diagnostics",
)


def fail(msg: str) -> None:
    print(f"FAIL: {msg}", file=sys.stderr)
    raise SystemExit(1)


def ok(msg: str) -> None:
    print(f"ok: {msg}")


def read_ar(data: bytes) -> dict[str, bytes]:
    if not data.startswith(b"!<arch>\n"):
        fail("不是 ar 归档，deb 头部异常")
    pos, members = 8, {}
    while pos + 60 <= len(data):
        header = data[pos : pos + 60]
        name = header[0:16].decode("utf-8", "replace").strip().rstrip("/")
        size_field = header[48:58].decode("utf-8", "replace").strip()
        if not size_field.isdigit():
            break
        size = int(size_field)
        members[name] = data[pos + 60 : pos + 60 + size]
        pos += 60 + size + (size % 2)
    return members


def decompress(blob: bytes) -> bytes | None:
    for opener in (lzma.decompress, gzip.decompress, lambda b: b):
        try:
            return opener(blob)
        except Exception:  # noqa: BLE001 - 逐个尝试压缩格式
            continue
    return None


def open_member(blob: bytes, label: str) -> tuple[tarfile.TarFile, bytes]:
    raw = decompress(blob)
    if raw is None:
        fail(f"{label} 无法解压（未知压缩格式）")
    return tarfile.open(fileobj=io.BytesIO(raw)), raw


def parse_control(raw: bytes) -> dict[str, str]:
    fields: dict[str, str] = {}
    for line in raw.decode("utf-8", "replace").splitlines():
        if line[:1] in (" ", "\t") and fields:
            continue  # 续行
        if ":" in line:
            key, value = line.split(":", 1)
            fields[key.strip().lower()] = value.strip()
    return fields


def macho_arches(blob: bytes) -> list[int]:
    """返回 Mach-O 里的 cpusubtype 列表（fat 或 thin）。"""
    if len(blob) < 8:
        return []
    magic_be = struct.unpack(">I", blob[:4])[0]
    magic_le = struct.unpack("<I", blob[:4])[0]
    if magic_be in (0xCAFEBABE, 0xCAFEBABF):  # fat
        count = struct.unpack(">I", blob[4:8])[0]
        step = 20 if magic_be == 0xCAFEBABE else 32
        subtypes = []
        for index in range(count):
            base = 8 + index * step
            subtype = struct.unpack(">I", blob[base + 8 : base + 12])[0]
            subtypes.append(subtype & 0x00FFFFFF)
        return subtypes
    if magic_le == MH_MAGIC_64:
        cputype, cpusubtype = struct.unpack("<II", blob[4:12])
        if cputype == ARM64_CPU_TYPE:
            return [cpusubtype & 0x00FFFFFF]
    return []


def main() -> int:
    if len(sys.argv) < 3:
        print("用法: verify_roothide_package.py <deb> <expected-version>", file=sys.stderr)
        return 2
    deb_path, expected_version = sys.argv[1], sys.argv[2]

    with open(deb_path, "rb") as handle:
        members = read_ar(handle.read())
    if "debian-binary" not in members:
        fail("缺少 debian-binary 成员")
    if members["debian-binary"].strip() != b"2.0":
        fail(f"debian-binary 版本异常: {members['debian-binary']!r}")
    ok(f"deb 结构完整，成员 {len(members)} 个")

    control_member = next((k for k in members if k.startswith("control.tar")), None)
    data_member = next((k for k in members if k.startswith("data.tar")), None)
    if not control_member or not data_member:
        fail("缺少 control.tar 或 data.tar")

    subprocess_tar, _ = open_member(members[control_member], control_member)
    control_files = subprocess_tar.getnames()
    control_raw = subprocess_tar.extractfile("./control") or subprocess_tar.extractfile("control")
    if control_raw is None:
        fail("control.tar 里没有 control 文件")
    fields = parse_control(control_raw.read())
    ok(f"control: {fields.get('package')} {fields.get('version')} [{fields.get('architecture')}]")

    if fields.get("architecture") != "iphoneos-arm64e":
        fail(f"架构不是 iphoneos-arm64e，而是 {fields.get('architecture')!r}（RootHide 包必须是 arm64e）")
    ok("架构为 iphoneos-arm64e（RootHide）")

    if fields.get("version") != expected_version:
        fail(f"control 版本 {fields.get('version')!r} 与仓库 control {expected_version!r} 不一致")
    ok(f"版本与仓库一致: {expected_version}")

    for script in ("postinst", "prerm"):
        entry = f"./{script}"
        if entry in control_files or script in control_files:
            ok(f"维护脚本存在: {script}")
        else:
            fail(f"缺少维护脚本: {script}")

    data_tar, _ = open_member(members[data_member], data_member)
    names = [n.lstrip("./") for n in data_tar.getnames()]
    ok(f"数据文件 {len(names)} 个")

    for artifact in REQUIRED_ARTIFACTS:
        if not any(name.startswith(artifact) for name in names):
            fail(f"缺少产物: {artifact}")
    ok("四个核心产物齐全")

    daemons = [n for n in names if "LaunchDaemons" in n]
    if not daemons:
        fail("缺少 LaunchDaemons（诊断服务）")
    ok(f"LaunchDaemon: {daemons[0]}")

    checked = 0
    for wanted in ("MeiFlow.dylib", "MeiFlowCamera.dylib", "meiflow-diagnostics"):
        entry = next((n for n in names if n.endswith(wanted)), None)
        if not entry:
            continue
        blob = data_tar.extractfile(entry)
        if blob is None:
            continue
        arches = macho_arches(blob.read())
        if ARM64E_CPU_SUBTYPE not in arches:
            fail(f"{wanted} 不含 arm64e slice（实际 {[hex(a) for a in arches]}）")
        ok(f"{wanted} 含 arm64e slice")
        checked += 1
    if checked == 0:
        fail("没有找到可校验的 Mach-O 二进制")

    print("\n全部检查通过")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
