#!/usr/bin/env python3
"""Read-only package inspection; writes a verification JSON next to the selected deb."""
from __future__ import annotations
import hashlib
import io
import json
from pathlib import Path
import plistlib
import struct
import subprocess
import sys
import tarfile
import tempfile
import uuid
import zlib

def verify_rounded_icon(data: bytes, size: int) -> dict:
    """Inspect the actual packaged PNG, independent of the asset generator."""
    assert data.startswith(b'\x89PNG\r\n\x1a\n')
    cursor=8;compressed=bytearray();info=None
    while cursor<len(data):
        count=struct.unpack_from('>I',data,cursor)[0];kind=data[cursor+4:cursor+8]
        body=data[cursor+8:cursor+8+count];cursor+=count+12
        if kind==b'IHDR':info=struct.unpack('>IIBBBBB',body)
        if kind==b'IDAT':compressed.extend(body)
        if kind==b'IEND':break
    assert info == (size,size,8,6,0,0,0), ('Expected noninterlaced 8-bit RGBA', info)
    raw=zlib.decompress(compressed);stride=size*4;previous=bytearray(stride);rows=[]
    assert len(raw)==size*(stride+1)
    def paeth(a,b,c):
        p=a+b-c;pa,pb,pc=abs(p-a),abs(p-b),abs(p-c)
        return a if pa<=pb and pa<=pc else b if pb<=pc else c
    for y in range(size):
        f=raw[y*(stride+1)];row=bytearray(raw[y*(stride+1)+1:(y+1)*(stride+1)])
        assert f in range(5)
        for x in range(stride):
            a=row[x-4] if x>=4 else 0;b=previous[x];c=previous[x-4] if x>=4 else 0
            predictor=(0,a,b,(a+b)//2,paeth(a,b,c))[f]
            row[x]=(row[x]+predictor)&255
        rows.append(row);previous=row
    corners=[rows[y][x*4+3] for x,y in ((0,0),(size-1,0),(0,size-1),(size-1,size-1))]
    assert corners==[0,0,0,0], 'Square corner pixels in packaged Settings icon'
    assert rows[size//2][(size//2)*4+3]==255
    return {'pixels':size,'cornerAlpha':corners,'sha256':hashlib.sha256(data).hexdigest()}

ROOT_HIDE_BASE_ENTITLEMENTS = (
    "platform-application",
    "com.apple.private.security.no-sandbox",
    "com.apple.private.security.storage.AppBundles",
    "com.apple.private.security.storage.AppDataContainers",
)
DIAGNOSTIC_LOG_ENTITLEMENTS = (
    "com.apple.private.logging.diagnostic",
    "com.apple.private.logging.stream",
)


def validate_diagnostic_entitlements(parsed: dict) -> None:
    """Check the signed executable, not merely the input signing plist."""
    missing = [key for key in ROOT_HIDE_BASE_ENTITLEMENTS + DIAGNOSTIC_LOG_ENTITLEMENTS
               if parsed.get(key) is not True]
    if missing:
        raise ValueError("Diagnostic executable lacks required signed entitlements: " + ", ".join(missing))


def ar_members(data: bytes) -> dict[str, bytes]:
    if not data.startswith(b"!<arch>\n"):
        raise ValueError("Not a Debian ar archive")
    result: dict[str, bytes] = {}
    offset = 8
    while offset < len(data):
        header = data[offset:offset + 60]
        if len(header) != 60 or header[58:] != b"`\n":
            raise ValueError("Invalid ar header")
        name = header[:16].decode().strip().rstrip("/")
        size = int(header[48:58])
        body = data[offset + 60:offset + 60 + size]
        if len(body) != size:
            raise ValueError("Truncated ar member")
        result[name] = body
        offset += 60 + size + size % 2
    return result


def source_hash(root: Path) -> str:
    excluded = {".git", ".theos", "packages", "device-access", "docs", "tests", "outputs", "__pycache__", ".playwright-cli", ".claude"}
    inputs = sorted(p for p in root.rglob("*") if p.is_file()
        and not excluded.intersection(p.relative_to(root).parts)
        and (p.suffix in {".m", ".c", ".h", ".xm", ".inc", ".plist", ".png"}
             or p.name in {"Makefile", "control", "build.sh", "postinst", "prerm", "generate_build_identity.py"})
        and p.name != "MFBuildIdentity.generated.h")
    digest = hashlib.sha256()
    for p in inputs:
        digest.update(str(p.relative_to(root)).encode() + b"\0" + p.read_bytes() + b"\0")
    return digest.hexdigest()


def macho_identity(data: bytes) -> dict:
    magic, cpu, subtype, _, count, size, _, _ = struct.unpack_from("<8I", data)
    if magic != 0xFEEDFACF or cpu != 0x0100000C or subtype & 0xFFFFFF != 2:
        raise ValueError("Expected a thin arm64e Mach-O")
    offset = 32
    image_uuid = None
    signed = False
    dependencies = []
    for _ in range(count):
        cmd, length = struct.unpack_from("<II", data, offset)
        if length < 8 or offset + length > 32 + size:
            raise ValueError("Invalid Mach-O load commands")
        if cmd == 0x1B:
            image_uuid = str(uuid.UUID(bytes=data[offset + 8:offset + 24])).upper()
        if cmd == 0x1D:
            location, length_of_signature = struct.unpack_from("<II", data, offset + 8)
            signed = length_of_signature > 0 and location + length_of_signature <= len(data)
        if cmd in (0xC, 0x80000018, 0x8000001F, 0x80000023, 0x20):
            name_offset = struct.unpack_from("<I", data, offset + 8)[0]
            if length < 24 or name_offset < 24 or name_offset >= length:
                raise ValueError("Invalid Mach-O dependency command")
            dependencies.append(data[offset + name_offset:offset + length].split(b"\0", 1)[0].decode("utf-8"))
        offset += length
    if not image_uuid or not signed:
        raise ValueError("Missing UUID or code signature")
    return {"architecture": "arm64e", "uuid": image_uuid, "codeSignaturePresent": signed,
            "bytes": len(data), "dependencies": dependencies}


def main() -> int:
    root = Path(__file__).resolve().parents[1]
    package = Path(sys.argv[1]).resolve()
    if root not in package.parents:
        raise ValueError("Package must be in this workspace")
    raw = package.read_bytes()
    members = ar_members(raw)
    assert members["debian-binary"].strip() == b"2.0"
    controls = next(v for k, v in members.items() if k.startswith("control.tar"))
    payload = next(v for k, v in members.items() if k.startswith("data.tar"))
    with tarfile.open(fileobj=io.BytesIO(controls), mode="r:*") as archive:
        names = {m.name.removeprefix("./"): m for m in archive.getmembers()}
        control = archive.extractfile(names["control"]).read().decode()
        for name in ("postinst", "prerm"):
            assert names[name].mode & 0o111 and not names[name].mode & 0o002
            text = archive.extractfile(names[name]).read().decode()
            subprocess.run(["sh", "-n"], input=text, text=True, check=True)
            if name == "postinst":
                assert '"$helper" --preflight' in text and '"$helper" --install' in text
            else:
                assert "failed-upgrade" in text and '"$launcher" bootout "$service"' in text
                assert "domain=user/foreground" in text and "lookup_service" in text
                assert 'Could not find service "com.xcode.meiflow.diagnostics" in domain ' in text
                assert "--uninstall" not in text, "Upgrade/removal must not require an older diagnostic executable"
    version = next(line.split(":", 1)[1].strip() for line in control.splitlines() if line.startswith("Version:"))
    expected = next(line.split(":", 1)[1].strip() for line in (root / "control").read_text().splitlines() if line.startswith("Version:"))
    assert version == expected
    digest = source_hash(root)
    images = {}
    plist_count = 0
    icon_checks = {}
    with tarfile.open(fileobj=io.BytesIO(payload), mode="r:*") as archive:
        files = {m.name: m for m in archive.getmembers() if m.isfile()}
        policies = [p for p in files if p.endswith("usr/libexec/meiflow-service-control")]
        assert len(policies) == 1, "Shared launchd lifecycle policy missing from package"
        assert archive.extractfile(files[policies[0]]).read() == (root / "layout/DEBIAN/prerm").read_bytes()
        for theme in ('icon','icon-dark'):
            for scale in (1,2,3):
                name=f'{theme}{"" if scale==1 else f"@{scale}x"}.png'
                matches=[p for p in files if p.endswith('/MeiFlowPrefs.bundle/'+name)]
                assert len(matches)==1, (name,matches)
                icon_checks[name]=verify_rounded_icon(archive.extractfile(files[matches[0]]).read(),29*scale)
        for path, entry in files.items():
            if path.endswith(".plist"):
                # Root tweak filters may use old-style (ASCII) plist syntax.
                value = archive.extractfile(entry).read()
                proc = subprocess.run(["plutil", "-lint", "-"], input=value, capture_output=True)
                assert proc.returncode == 0, (path, proc.stderr)
                plist_count += 1
        with tempfile.TemporaryDirectory(prefix="mf-package-verification-") as temp:
            for name in ("MeiFlow.dylib", "MeiFlowCamera.dylib", "MeiFlowPrefs", "meiflow-diagnostics"):
                matches = [p for p in files if Path(p).name == name]
                assert len(matches) == 1, (name, matches)
                data = archive.extractfile(files[matches[0]]).read()
                identity = macho_identity(data)
                assert digest.encode() in data, (name, "source digest not embedded or differs")
                assert version.encode() in data, (name, "version not embedded")
                images[name] = {**identity, "path": matches[0], "sourceSHA256": digest}
                if name == "meiflow-diagnostics":
                    executable = Path(temp) / name
                    executable.write_bytes(data)
                    entitlement = subprocess.check_output(["ldid", "-e", str(executable)])
                    parsed = plistlib.loads(entitlement)
                    validate_diagnostic_entitlements(parsed)
                    assert parsed == plistlib.loads((root / "Diagnostics/entitlements.plist").read_bytes()), "Signed entitlements differ from the configured source"
                    assert "@loader_path/.jbroot/usr/lib/libroothide.dylib" in identity["dependencies"], "Expected RootHide toolchain library reference missing"
                    for flag in (b"--preflight", b"--check-service", b"diagnostic-service-ready"):
                        assert flag in data, "Install preflight/health-check code missing from artifact"
                    images[name]["loggingEntitlements"] = parsed
                    images[name]["rootHideBaseEntitlementsVerified"] = True
                    images[name]["rootHidePathRequiresDeviceResolution"] = True
                    assert files[matches[0]].mode & 0o111
        definitions = [p for p in files if p.endswith("Library/LaunchDaemons/com.xcode.meiflow.diagnostics.plist")]
        assert len(definitions) == 1
        definition = plistlib.loads(archive.extractfile(files[definitions[0]]).read())
        # Audit B5: launchd holds the port and starts the service on demand; no resident root process.
        assert definition["MachServices"] == {"com.xcode.meiflow.diagnostics.ipc": True}
        assert not definition.get("KeepAlive") and not definition.get("RunAtLoad")
        profiles = [p for p in files if p.endswith("libSandy/MeiFlowDiagnostics.plist")]
        assert len(profiles) == 1
        profile = plistlib.loads(archive.extractfile(files[profiles[0]]).read())
        assert profile["AllowedProcesses"] == ["com.apple.Preferences"]
        assert all(x["mach_name"] == "com.xcode.meiflow.diagnostics.ipc" for x in profile["Extensions"])
        assert not any("MeiFlowDiagnosticsEvents" in p or "MeiFlowDiagnosticsControl" in p for p in files)
    report = {"package": str(package.relative_to(root)), "version": version, "bytes": len(raw),
        "sha256": hashlib.sha256(raw).hexdigest(), "sourceSHA256": digest, "images": images,
        "plistCount": plist_count, "settingsIcons":icon_checks, "sharedLaunchdPolicyVerified":True,
        "maintainerScriptModes": "executable", "passed": True,
        "rootHideBaseEntitlementsVerified": True, "installHealthCheckEmbedded": True,
        "deviceInstallationPerformed": False, "deviceE2EVerified": False}
    destination = package.with_suffix(".verification.json")
    destination.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
