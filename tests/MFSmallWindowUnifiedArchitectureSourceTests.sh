#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PROVIDER="$MF_PROJECT_DIR/SmallWindow/Scene/MFIOS17SceneSessionProvider.m"
MF_PRESENTER="$MF_PROJECT_DIR/SmallWindow/Presentation/MFSmallWindowShellPresenter.m"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService.m"
MF_OPEN="$MF_PROJECT_DIR/SmallWindow/Service/MFSmallWindowService+OpenPipeline.inc"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_SCENE_PUBLISHER="$MF_PROJECT_DIR/Barrage/MFAppSceneStatePublisher.m"
MF_BARRAGE_CLIENT="$MF_PROJECT_DIR/Barrage/MFForegroundBarrageClient.m"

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
require "$MF_MAKEFILE" 'Barrage/MFAppSceneStatePublisher.m' \
    "event-driven App Scene publisher must be linked"
require "$MF_BARRAGE_CLIENT" '[MFAppSceneStatePublisher start];' \
    "Barrage client must delegate Scene publication to its own component"
reject "$MF_BARRAGE_CLIENT" 'publishForegroundStateDictionary:' \
    "Barrage UI client must not own Scene state publication"
reject "$MF_SCENE_PUBLISHER" 'MFBarrageController' \
    "Scene state publisher must not own barrage UI"
require "$MF_PROVIDER" 'MFSmallWindowResolveNativeSceneGeometry(' \
    "Provider must resolve target-native Scene geometry"
require "$MF_PROVIDER" 'target-native-aspect-from-fixed-display' \
    "Provider must report the target-native frame policy"
require "$MF_PROVIDER" 'targetAspectAppliedToSceneFrame' \
    "target aspect must be applied instead of remaining diagnostic-only"
require "$MF_SERVICE" 'BOOL ready = windowGeometryReady;' \
    "exact active target-window bounds must be the native surface geometry authority"
reject "$MF_SERVICE" 'BOOL ready = windowGeometryReady && orientationMatches;' \
    "a lagging UIWindowScene orientation enum must not reject matching native bounds"

for file in "$MF_SERVICE" "$MF_OPEN" "$MF_MAKEFILE"
do
    reject "$file" 'CrossAspectBootstrap' \
        "visible cross-aspect Workspace bootstrap type must be absent"
    reject "$file" 'cross-aspect-bootstrap' \
        "visible cross-aspect Workspace bootstrap route must be absent"
done
reject "$MF_MAKEFILE" 'MFSmallWindowCrossAspectBootstrapTransaction.m' \
    "removed bootstrap transaction must not be linked"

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
require "$MF_PRESENTER" '@"bottomDoubleTapPhysicalEdge": self.landscapeWorkspaceActive ?' \
    "landscape workspace diagnostics must expose the physical right-side white bar"
reject "$MF_PRESENTER" 'CGFloat chromeTop = MAX(CGRectGetMinY(shellVisualFrame)' \
    "input validation must not mix transformed shell and window coordinate spaces"

echo "MF unified small-window architecture source tests passed"
