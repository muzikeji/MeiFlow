#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-visual-lifecycle.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
def method(name):
 a=s.index(name,s.index('@implementation MFSmallWindowShellPresenter'));b=s.find('\n- (',a+2);return s[a:b if b>=0 else len(s)]
body='\n'.join(method(n) for n in ['- (MFSmallWindowTransitionPose)visualPoseForCenter:', '- (MFSmallWindowTransitionPose)currentVisiblePose', '- (BOOL)shouldShowQuickSessionDock {','- (BOOL)interactiveShrinkPreviewOwnsVisualTransition', '- (MFSmallWindowTransitionPose)shellPoseForCardCenter:', '- (MFSmallWindowTransitionPose)interactiveShrinkSourcePoseForTarget:', '- (MFSmallWindowTransitionCard)drawnShrinkCard', '- (BOOL)captureShrinkPreviewForReflowCard:', '- (void)resumeShrinkPreviewAfterReflowOwned:', '- (double)interactiveShrinkReleaseVelocityTowardPose:', '- (BOOL)playHeldShrinkTrajectory:', '- (void)logShrinkTraceStage:', '- (BOOL)beginInteractiveShrinkPreview {', '- (BOOL)beginInteractiveShrinkPreviewFromDrawnCard:'])
close=method('- (void)detachHostViewForRequest:');close=close[:close.index('    [self.frozenSnapshotView removeFromSuperview]')]+'}\n'
out.write_text((r/'tests/MFVisualLifecycleTests.m.in').read_text().replace('/* METHODS */',body).replace('/* DETACH_PREFIX */',close))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics -framework QuartzCore \
 -I "$MF_ROOT" -I "$MF_ROOT/tests/fixtures/ExistingSceneUIKit" -I "$MF_ROOT/SmallWindow/Geometry" -I "$MF_ROOT/SmallWindow/Presentation" \
 "$MF_TMP/test.m" "$MF_ROOT/tests/MFVisualTransitionScheduler.m" "$MF_ROOT/SmallWindow/Geometry/MFSmallWindowTransitionGeometry.c" -o "$MF_TMP/test"
if [ "$#" -eq 0 ]; then set -- taps radius repeated-preview held-handover landed-reentry reflow-resume teardown; fi
for MF_CASE in "$@"; do "$MF_TMP/test" "$MF_CASE"; done
