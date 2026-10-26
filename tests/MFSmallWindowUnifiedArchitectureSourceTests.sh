#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Scene/MFIOS17SceneSessionProvider.m"
MF_PRESENTER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"
MF_OPEN="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowBundleSession+OpenPipeline.inc"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_SCENE_PUBLISHER="$MF_PROJECT_DIR/Runtime/MFAppSceneStatePublisher.m"
MF_BARRAGE_CLIENT="$MF_PROJECT_DIR/Barrage/MFForegroundBarrageClient.m"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"

fail() {
    echo "MF unified small-window architecture source test failed: $1" >&2
    exit 1
}

require() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

reject() {
    if grep -Fq -- "$2" "$1"; then
        fail "$3"
    fi
}

require "$MF_MAKEFILE" 'SmallWindow/Geometry/MFSmallWindowNativeSceneGeometry.c' \
    "native Scene geometry must be linked"
require "$MF_MAKEFILE" 'SmallWindow/Geometry/MFSmallWindowPresentationGeometry.c' \
    "unified presentation geometry must be linked"
require "$MF_MAKEFILE" 'SmallWindow/Geometry/MFSmallWindowStartupRoleGeometry.c' \
    "startup Lightweight/Mini role geometry must be linked"
require "$MF_MAKEFILE" 'SmallWindow/Core/MFSmallWindowOpenRoutePolicy.c' \
    "the explicit Scene acquisition policy must be linked"
require "$MF_MAKEFILE" 'Runtime/MFAppSceneStatePublisher.m' \
    "event-driven App Scene publisher must be linked"
reject "$MF_BARRAGE_CLIENT" '[MFAppSceneStatePublisher start];' \
    "Scene publisher ownership must stay in Tweak app admission"
reject "$MF_BARRAGE_CLIENT" 'publishForegroundStateDictionary:' \
    "Barrage UI client must not own Scene state publication"
reject "$MF_SCENE_PUBLISHER" 'MFBarrageController' \
    "Scene state publisher must not own barrage UI"
python3 - "$MF_TWEAK" <<'PY'
from pathlib import Path
import sys
body = Path(sys.argv[1]).read_text().split('%ctor', 1)[1]
settings = body.index('%init(MFSettingsIconHooks)')
generic = body.index('MFShouldStartApplicationSceneClient')
assert settings < generic, 'Preferences hook must precede generic UIKit admission'
assert body.count('[MFExternalApplicationRouter installHooksIfNeeded]') == 2
assert '[MFExternalApplicationRouter start]' not in body
print('PASS narrow Preferences admission and explicit diagnostics installation source wiring')
PY
require "$MF_PROVIDER" 'MFSmallWindowResolveNativeSceneGeometry(' \
    "Provider must resolve target-native Scene geometry"
require "$MF_PROVIDER" 'target-native-aspect-from-fixed-display' \
    "Provider must report the target-native frame policy"
require "$MF_PROVIDER" 'targetAspectAppliedToSceneFrame' \
    "target aspect must be applied instead of remaining diagnostic-only"
# Audit D1: the geometry witness helper lives in the internal header the service units share.
require "$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowServiceInternal.h" 'BOOL ready = windowGeometryReady;' \
    "exact active target-window bounds must be the native surface geometry authority"
reject "$MF_SERVICE" 'BOOL ready = windowGeometryReady && orientationMatches;' \
    "a lagging UIWindowScene orientation enum must not reject matching native bounds"

require "$MF_OPEN" 'MFSmallWindowOpenRouteCrossAspectBootstrapHandoff' \
    "scheme A must route cross-aspect acquisition through exact Handoff"
require "$MF_OPEN" 'assignmentTimeHandoff=%d' \
    "cross-aspect bootstrap must declare assignment-time owner transfer"
reject "$MF_MAKEFILE" 'MFSmallWindowCrossAspectBootstrapTransaction.m' \
    "the removed frame/orientation bootstrap transaction must not return"

require "$MF_PRESENTER" 'shellTransformForScale:' \
    "all roles must retain the shared display-basis transform helper"
reject "$MF_PRESENTER" 'self.shellView.transform = CGAffineTransformMakeScale' \
    "no presentation role may bypass the shared display-basis transform"
require "$MF_PRESENTER" '@"unifiedPresentationGeometry"' \
    "Presenter diagnostics must publish the unified geometry snapshot"
require "$MF_PRESENTER" 'self.presentationGeometry = presentationGeometry;' \
    "display reflow must atomically replace the shared geometry snapshot"
require "$MF_PRESENTER" 'bottomIndicatorDoubleTapLocalHitFrame' \
    "white-bar ownership must be authored in the untransformed shell space"
require "$MF_PRESENTER" '@"bottomDoubleTapPhysicalEdge": self.whiteBarOnRight ?' \
    "white-bar diagnostics must follow actual content-aware physical placement"
reject "$MF_PRESENTER" 'CGFloat chromeTop = MAX(CGRectGetMinY(shellVisualFrame)' \
    "input validation must not mix transformed shell and window coordinate spaces"

echo "MF unified small-window architecture source tests passed"
