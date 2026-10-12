#!/usr/bin/env python3
"""Run actual maintainer scripts with isolated executables; never touch a device or launchd."""
from __future__ import annotations

import importlib.util
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("package_verifier", ROOT / "tools/verify_diagnostic_package.py")
assert spec and spec.loader
verifier = importlib.util.module_from_spec(spec)
spec.loader.exec_module(verifier)


def main() -> None:
    entitlements = plistlib.loads((ROOT / "Diagnostics/entitlements.plist").read_bytes())
    verifier.validate_diagnostic_entitlements(entitlements)
    for key in verifier.ROOT_HIDE_BASE_ENTITLEMENTS + verifier.DIAGNOSTIC_LOG_ENTITLEMENTS:
        for absent in (True, False):
            broken = dict(entitlements)
            if absent:
                broken.pop(key)
            else:
                broken[key] = False
            try:
                verifier.validate_diagnostic_entitlements(broken)
            except ValueError as error:
                assert key in str(error)
            else:
                raise AssertionError("Missing or false entitlement accepted: " + key)

    with tempfile.TemporaryDirectory(prefix="mf-install-tests-") as temp:
        directory = Path(temp)
        calls = directory / "calls"
        tools = directory / "bin"
        tools.mkdir()
        # Only controlled tools are on PATH; commands cannot reach host launchd.
        launcher = tools / "launchctl"
        launcher.write_text('''#!/bin/sh
printf 'launchctl %s %s\n' "${1:-}" "${2:-}" >> "$MF_TEST_CALLS"
case "${1:-}:${2:-}" in
  print:user/foreground)
    read -r previous < "$MF_TEST_DOMAIN_COUNT"
    printf '%s\n' "$((previous+1))" > "$MF_TEST_DOMAIN_COUNT"
    if [ "$previous" -gt 0 ] && [ "${MF_DOMAIN_LOST:-0}" != 0 ]; then exit "$MF_DOMAIN_LOST"; fi
    exit "${MF_FOREGROUND:-0}" ;;
  print:system) exit "${MF_DOMAIN:-0}" ;;
  print:*/com.xcode.meiflow.diagnostics)
    if [ "${MF_LOOKUP:-0}" != 0 ]; then exit "$MF_LOOKUP"; fi
    read -r present < "$MF_TEST_STATE"
    if [ "$present" = 1 ]; then exit 0; fi
    if [ "${MF_MISSING_CODE:-3}" = 113 ]; then
      if [ "${MF_MISSING_TEXT+x}" = x ]; then printf '%s\n' "$MF_MISSING_TEXT" >&2
      else printf '%s\n' 'Could not find service "com.xcode.meiflow.diagnostics" in domain for uid: 501' >&2; fi
    fi
    exit "${MF_MISSING_CODE:-3}" ;;
  bootout:*/com.xcode.meiflow.diagnostics)
    case "${MF_BOOTOUT:-0}" in 0|3|113) ;; *) exit "$MF_BOOTOUT" ;; esac
    if [ "${MF_STUCK:-0}" = 0 ]; then printf '0\n' > "$MF_TEST_STATE"; fi
    exit "${MF_BOOTOUT:-0}" ;;
  bootstrap:*) exit "${MF_BOOTSTRAP:-0}" ;;
  *) exit 99 ;;
esac
''')
        launcher.chmod(0o755)
        sleeper=tools / 'sleep'
        sleeper.write_text('#!/bin/sh\nexit 0\n');sleeper.chmod(0o755)
        helper = tools / "meiflow-diagnostics"
        helper.write_text('''#!/bin/sh
printf 'helper %s\n' "${1:-}" >> "$MF_TEST_CALLS"
case "${1:-}" in
  --preflight) exit "${MF_PREFLIGHT:-0}" ;;
  --install) exit "${MF_INSTALL:-0}" ;;
  *) exit 134 ;;
esac
''')
        helper.chmod(0o755)
        evidence = directory / "must-keep-report.log"
        evidence.write_bytes(b"user diagnostic evidence\n")
        service_state=directory / 'service-state'
        domain_count=directory / 'domain-count'
        base = {**os.environ, "PATH": str(tools), "MF_TEST_CALLS": str(calls), "MF_TEST_STATE":str(service_state),"MF_TEST_DOMAIN_COUNT":str(domain_count)}

        def run(script: str, args: list[str], overrides: dict[str, str] | None = None):
            calls.write_text("")
            service_state.write_text((overrides or {}).get('MF_PRESENT','1')+'\n')
            domain_count.write_text('0\n')
            result = subprocess.run(["/bin/sh", str(ROOT / "layout/DEBIAN" / script), *args],
                                    env={**base, **(overrides or {})}, capture_output=True, text=True, timeout=10)
            assert evidence.read_bytes() == b"user diagnostic evidence\n"
            return result, calls.read_text().splitlines()

        for action in ("remove", "upgrade", "deconfigure", "failed-upgrade"):
            result, trace = run("prerm", [action, "0.8.8-344", "0.8.8-345"])
            assert result.returncode == 0, (action, result.stderr)
            assert trace[0] == 'launchctl print user/foreground'
            assert trace.count('launchctl bootout user/foreground/com.xcode.meiflow.diagnostics')==1
            assert not any(' system' in item for item in trace)
            result, trace = run('prerm',[action],{'MF_PRESENT':'0'})
            assert result.returncode==0 and not any('bootout' in item for item in trace)
            result, trace = run("prerm", [action], {"MF_BOOTOUT": "3"})
            assert result.returncode == 0 and not any(x.startswith("helper ") for x in trace)
            result, _ = run("prerm", [action], {"MF_BOOTOUT": "1"})
            assert result.returncode != 0
            result, _ = run("prerm", [action], {"MF_FOREGROUND": "1"})
            assert result.returncode != 0
            result, _ = run('prerm',[action],{'MF_LOOKUP':'1'})
            assert result.returncode==1
            result, _ = run('prerm',[action],{'MF_STUCK':'1'})
            assert result.returncode!=0
            result, trace = run('prerm',[action],{'MF_FOREGROUND':'64'})
            assert result.returncode==0 and 'launchctl bootout system/com.xcode.meiflow.diagnostics' in trace
        definition=directory/'launch.plist';definition.write_text('fixture')
        # The actual 347 device failed here: print service returns 113, not ESRCH=3.
        result, trace=run('prerm',['--bootstrap',str(definition)],{'MF_PRESENT':'0','MF_MISSING_CODE':'113'})
        assert result.returncode==0, ('actual-device-113-regression',result.stderr)
        assert trace[-1]=='launchctl bootstrap user/foreground'
        assert not any('bootout' in item for item in trace)
        # Exercise the installed control script and maintainer-script recovery.
        for action in ('upgrade','failed-upgrade','remove','--stop'):
            for present in ('0','1'):
                result, trace=run('prerm',[action],{'MF_PRESENT':present,'MF_MISSING_CODE':'113'})
                assert result.returncode==0,(action,present,result.stderr)
                assert sum('bootout' in item for item in trace)==int(present)
        for missing_text in ('Could not find service "other.service" in domain for uid: 501',
                             'Operation not permitted', '', 'Could not find domain for uid: 501'):
            result, trace=run('prerm',['--bootstrap',str(definition)],{'MF_PRESENT':'0','MF_MISSING_CODE':'113','MF_MISSING_TEXT':missing_text})
            assert result.returncode==113 and not any('bootstrap' in item for item in trace)
        for lost_code in ('1','3','113'):
            result, trace=run('prerm',['--bootstrap',str(definition)],{'MF_PRESENT':'0','MF_MISSING_CODE':'113','MF_DOMAIN_LOST':lost_code})
            assert result.returncode==int(lost_code) and not any('bootstrap' in item for item in trace)
        result, trace=run('prerm',['--bootstrap',str(definition)],{'MF_BOOTOUT':'113','MF_MISSING_CODE':'113'})
        assert result.returncode==0 and trace[-1]=='launchctl bootstrap user/foreground'
        result, trace=run('prerm',['--bootstrap',str(definition)],{'MF_BOOTOUT':'113','MF_STUCK':'1'})
        assert result.returncode==113 and not any('bootstrap' in item for item in trace)
        result, trace=run('prerm',['--bootstrap',str(definition)],{'MF_PRESENT':'0'})
        assert result.returncode==0 and trace[-1]=='launchctl bootstrap user/foreground'
        assert not any('bootout' in item for item in trace)
        result, _=run('prerm',['--bootstrap',str(definition)],{'MF_PRESENT':'0','MF_BOOTSTRAP':'5'})
        assert result.returncode==5
        for _ in range(2):
            result, trace = run("postinst", ["configure", "0.8.8-344"])
            assert result.returncode == 0
            assert trace == ["helper --preflight", "helper --install"]
        result, trace = run("postinst", ["configure"], {"MF_PREFLIGHT": "134"})
        assert result.returncode == 134 and trace == ["helper --preflight"]
        result, trace = run("postinst", ["configure"], {"MF_INSTALL": "69"})
        assert result.returncode == 69 and trace[-1] == "helper --install"
        for script in ("postinst", "prerm"):
            result, trace = run(script, ["abort-upgrade"])
            assert result.returncode == 0 and not trace

    print("PASS installation: actual-device 113, ESRCH, exact missing-service diagnostic, domain loss, race/residual/permission failures, bootstrap and failed-upgrade recovery; reports preserved")


if __name__ == "__main__":
    main()
