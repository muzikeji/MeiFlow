#!/bin/sh
# Source test: one package identity. Reports and diagnostics name the
# generated package version (control Version) instead of a hand-written
# product version; MFVersion.h keeps only the report schema.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 - "$MF_ROOT" <<'PY'
import pathlib, re, sys
r = pathlib.Path(sys.argv[1])
version = (r / 'MFVersion.h').read_text()
assert '#define MFMeiFlowReportSchema' in version and 'MFMeiFlowVersion' not in version
for path in list(r.glob('Runtime/**/*')) + list(r.glob('SmallWindow/**/*')) + list(r.glob('QuickReply/*')) + \
        list(r.glob('Barrage/*')) + list(r.glob('prefs/*.m')) + [r / 'Tweak.xm']:
    if path.suffix in {'.m', '.h', '.inc', '.xm'}:
        assert 'MFMeiFlowVersion' not in path.read_text(), f'{path} uses the retired hand-written version'
reporting = (r / 'SmallWindow/Service/MFSmallWindowReportingController.inc').read_text() + (r / 'SmallWindow/Service/MFSmallWindowBundleSession+Reporting.inc').read_text()
assert reporting.count('@"packageVersion": MFCandidatePackageVersion,') == 2
provider = (r / 'SmallWindow/Scene/MFIOS17SceneSessionProvider.m').read_text()
assert '@"packageVersion": MFCandidatePackageVersion,' in provider
generator = (r / 'scripts/generate_build_identity.py').read_text()
assert "line.startswith('Version:')" in generator, 'the generated version is the control Version'
# 2026-11-25 audit F13: nested agent worktrees under .claude/ are not source;
# the identity, the bump and the build copy all leave them out.
assert "'.claude'" in generator, 'the source SHA must not walk .claude/'
assert '".claude"' in (r / 'scripts/bump.py').read_text(), 'bump.py must select the same files as the generator'
assert '--exclude .claude' in (r / 'build.sh').read_text(), 'build.sh must not copy .claude/ into the build root'
assert '".claude"' in (r / 'tools/verify_diagnostic_package.py').read_text(), 'the package verifier must digest the same files as the generator'
print('PASS version identity: reports and diagnostics use the generated package version; MFVersion.h keeps only the schema')
PY
