#!/bin/sh
# 459/461 (B34): the shell overlay window is not built from SpringBoard's
# main scene coordinate space (which lagged the display on the device,
# 2026-10-20 17:47:11, and put the portrait layout 90° off until the input
# contract failed): since 461 it is built in the screen's fixed coordinate
# space and never resized (459 used the screen's oriented space and ignored
# UIKit's two-part rotation sizes; a locked window has neither). Every reflow
# outcome change and every commit is recorded in the session as
# display-workspace-reflow through the interaction event handler directly.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PRESENTER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_GEOMETRY="$MF_PROJECT_DIR/SmallWindow/Geometry/MFSmallWindowPresentationGeometry.h"
fail() { echo "overlay window display space source test failed: $1" >&2; exit 1; }
require() { grep -Fq -- "$2" "$1" || fail "$3"; }
count() { grep -Fc -- "$2" "$1" || true; }
line_of() { grep -Fn -- "$2" "$1" | head -1 | cut -d: -f1; }
require "$MF_PRESENTER" 'CGRect sceneBounds = windowFixedBounds;' 'the lightweight scene bounds are not the fixed window bounds'
[ "$(count "$MF_PRESENTER" 'CGRect sceneBounds = windowScene.coordinateSpace.bounds;')" -eq 0 ] || fail 'the overlay window is still built from the scene coordinate space'
require "$MF_PRESENTER" '@"overlay-window-display-mismatch"' 'a window built in a size other than the display is not recorded'
[ -z "$(line_of "$MF_PRESENTER" 'self.overlayWindow.frame = CGRectMake(')" ] || fail 'the scene-size update still resizes the locked window'
require "$MF_PRESENTER" '- (void)recordDisplayWorkspaceReflowOutcome:(NSString *)outcome' 'reflow outcomes have no recorder'
require "$MF_PRESENTER" 'handler(@"display-workspace-reflow", [expanded copy]);' 'reflow outcomes do not reach the session record'
[ "$(count "$MF_PRESENTER" 'recordDisplayWorkspaceReflowOutcome:@"committed"')" -ge 1 ] || fail 'reflow commits are not recorded'
[ "$(count "$MF_PRESENTER" 'recordDisplayWorkspaceReflowOutcome:@"deferred-')" -ge 3 ] || fail 'not every reflow deferral is recorded'
echo 'overlay window display space source tests passed'
