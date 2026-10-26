#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 - "$MF_ROOT" <<'PY'
from pathlib import Path
import sys
r=Path(sys.argv[1])
make=(r/'Makefile').read_text()
assert 'MFStartupPlaceholderProvider.m' not in make
assert 'MFStartupPlaceholderController.m' not in make
production='\n'.join(p.read_text() for p in (r/'SmallWindow').rglob('*') if p.suffix in {'.m','.h','.inc'})
for retired in ['startupPlaceholderController','showStartupPlaceholderForBundleIdentifier:','reconcileStartupPlaceholderForBundleIdentifier:','hideStartupPlaceholder','MFStartupPlaceholderProvider','MFStartupPlaceholderController']:
    assert retired not in production, retired
opening=(r/'SmallWindow/Service/MFSmallWindowBundleSession+OpenPipeline.inc').read_text()
readiness=(r/'SmallWindow/Service/MFSmallWindowBundleSession+SurfaceReadiness.inc').read_text()
assert 'initForNativeColdStart' in opening
assert 'presenter.defersInitialRevealUntilClientLayer = YES;' in opening
assert 'presenter.initialRevealPreservesGeometry = nativeColdPresentation;' in opening
assert 'liveSurfaceBinding && nativeSurfaceReady && stagedGeometryReady' in readiness
assert 'revealClientLayerForRequest:' in readiness
assert '[self.context.openTransaction markCommittedAtDate:' in readiness
print('PASS startup has no static renderer/controller path; native preparation, real Surface reveal and owner commit remain wired')
PY
