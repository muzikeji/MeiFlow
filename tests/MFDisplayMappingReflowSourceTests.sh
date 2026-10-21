#!/bin/sh
# 460 (B34): a reflow can run before UIKit rotates the overlay window (the
# foreground bridge reports the flip first; device 2026-10-20 18:06:14, one
# flip in ten). It places the shell correctly for that instant, but once the
# window finishes rotating, orientation, bounds and size all read "unchanged"
# and the shell stayed on the far side. The root-view-to-display mapping of the
# last committed landscape layout is remembered, and a different mapping at
# the next scene-size update is a change that forces a relayout.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PRESENTER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_GEOMETRY="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.h"
fail() { echo "display mapping reflow source test failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
count() { grep -Fc -- "$2" "$1" || true; }
require "$MF_GEOMETRY" 'static inline bool MFSmallWindowRotationBasisAgrees(' 'the basis comparison is not a pure geometry helper'
require "$MF_PRESENTER" '@property (nonatomic, assign) CGAffineTransform committedDisplayMappingTransform;' 'the committed mapping is not remembered'
require "$MF_PRESENTER" '@property (nonatomic, assign) BOOL committedDisplayMappingValid;' 'the committed mapping has no validity flag'
require "$MF_PRESENTER" 'BOOL mappingChanged = NO;' 'the scene-size update does not evaluate a mapping change'
require "$MF_PRESENTER" 'mappingChanged = !MFSmallWindowRotationBasisAgrees(' 'the mapping change is not decided by the basis comparison'
grep -A1 -F -- 'if (!sceneSizeChanged && !workspaceChanged && !orientationChanged &&' "$MF_PRESENTER" | grep -Fq -- '!mappingChanged' || fail 'a mapping change does not defeat the no-change early return'
[ "$(count "$MF_PRESENTER" 'self.committedDisplayMappingValid = NO;')" -ge 2 ] || fail 'the committed mapping is not cleared when leaving the landscape workspace and on detach'
[ "$(count "$MF_PRESENTER" 'self.committedDisplayMappingValid = YES;')" -ge 1 ] || fail 'the committed mapping is never recorded by a landscape commit'
require "$MF_PRESENTER" '@"mappingChanged": @(mappingChanged)' 'the commit event does not say whether the mapping changed'
echo 'display mapping reflow source tests passed'
