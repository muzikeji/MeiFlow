#!/usr/bin/env python3
"""Exercise the shipped 348 terminal helper with fake dpkg; never install anything."""
from pathlib import Path
import os
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / 'packages/install-meiflow-348.sh'
EXPECTED = 'dcdc475f371626b74e6e83ded69302a31330f2813a2af26f42ba3b07c2300462'

with tempfile.TemporaryDirectory(prefix='mf-terminal-recovery-') as name:
    base = Path(name)
    tools = base / 'bin'; tools.mkdir()
    calls = base / 'calls'
    package = base / 'candidate with spaces.deb'; package.write_bytes(b'fixture')
    for command in ('awk', 'find', 'mktemp', 'rm'):
        source = shutil.which(command)
        assert source
        (tools / command).symlink_to(source)
    implementations = {
        'id': 'echo "${TEST_UID:-0}"',
        'sha256sum': 'printf "%s  %s\\n" "$TEST_HASH" "$1"',
        'dpkg-deb': '''case "$3" in
Package) echo com.xcode.meiflow;; Version) echo "${TEST_VERSION:-0.8.8-348}";; Architecture) echo iphoneos-arm64e;; *) exit 99;; esac''',
        'dpkg-query': '''case "$2" in
*Status*) echo '0.8.8-348 install ok installed';; *) echo 0.8.8-347;; esac''',
        'dpkg': '''printf '%s\\n' "$1" >> "$TEST_CALLS"
case "$1" in --compare-versions) exit 1;; --unpack) exit "${TEST_UNPACK:-0}";; --configure) exit "${TEST_CONFIGURE:-0}";; *) exit 99;; esac''',
    }
    for command, body in implementations.items():
        path = tools / command; path.write_text('#!/bin/sh\n' + body + '\n'); path.chmod(0o755)
    env = {**os.environ, 'PATH': str(tools), 'TEST_CALLS': str(calls), 'TEST_HASH': EXPECTED}
    def run(**overrides):
        calls.write_text('')
        result = subprocess.run(['/bin/sh', str(SCRIPT), str(package)], env={**env, **overrides}, text=True, capture_output=True, timeout=10)
        return result, calls.read_text().splitlines()
    result, trace = run()
    assert result.returncode == 0, result.stderr + result.stdout
    assert trace == ['--compare-versions', '--unpack', '--configure']
    for overrides in ({'TEST_UID':'501'}, {'TEST_HASH':'wrong'}, {'TEST_VERSION':'0.8.8-347'}):
        result, trace = run(**overrides)
        assert result.returncode != 0 and '--unpack' not in trace
    result, trace = run(TEST_UNPACK='113')
    assert result.returncode == 113 and '--configure' not in trace
    result, trace = run(TEST_CONFIGURE='69')
    assert result.returncode == 69 and '--configure' in trace
    assert package.read_bytes() == b'fixture'
print('PASS terminal recovery: exact candidate, spaces, root/hash/version guards, unpack-before-configure, failure propagation, no real dpkg')
