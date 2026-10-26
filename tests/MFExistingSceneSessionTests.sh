#!/bin/sh
set -eu
MF_EXISTING_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_EXISTING_TMP=$(mktemp -d /private/tmp/mf-existing-scene.XXXXXX)
trap 'rm -rf "$MF_EXISTING_TMP"' EXIT HUP INT TERM
python3 - "$MF_EXISTING_ROOT" "$MF_EXISTING_TMP/consumer.inc" <<'PY'
from pathlib import Path
import re,sys
root=Path(sys.argv[1])
source=(root/'SmallWindow/Service/MFSmallWindowBundleSession+OpenPipeline.inc').read_text()
expression=re.search(r'exactSceneOnly:(openRoute\s*==.*?)\];',source,re.S).group(1)
shell=(root/'SmallWindow/Presentation/MFSmallWindowShellPresenter.m').read_text()
a=shell.index('    NSInteger nativeContentOrientation =')
b=shell.index('    UIScreen *screen =',a)
body=shell[a:b]
Path(sys.argv[2]).write_text('static BOOL MFTestExactArgument(MFSmallWindowOpenRoute openRoute) { return '+expression+'; }\n'+
    'static NSDictionary *MFTestNativeCanvas(UIView *hostView, CGSize nativeHostSize, NSDictionary *installed) {\n'+
    'MFTestLayoutReceiver *self=[MFTestLayoutReceiver new];\nNSDictionary *targetOrientationPolicy=installed;\n'+body+
    'return @{ @"width":@(targetContentSize.width), @"height":@(targetContentSize.height), @"aspect":@(targetAspect), @"native":@(usesExistingNativeCanvas) };\n}\n')
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
    -I "$MF_EXISTING_ROOT/tests/fixtures/ExistingSceneUIKit" -I "$MF_EXISTING_ROOT" -I "$MF_EXISTING_TMP" \
    -I "$MF_EXISTING_ROOT/SmallWindow/Core" -I "$MF_EXISTING_ROOT/SmallWindow/Geometry" \
    -I "$MF_EXISTING_ROOT/SmallWindow/Presentation" -I "$MF_EXISTING_ROOT/SmallWindow/Scene" \
    -I "$MF_EXISTING_ROOT/SmallWindow/Service" -I "$MF_EXISTING_ROOT/SmallWindow/System" \
    "$MF_EXISTING_ROOT/tests/MFExistingSceneSessionTests.m" \
    "$MF_EXISTING_ROOT/SmallWindow/Core/MFSmallWindowRequest.m" \
    "$MF_EXISTING_ROOT/SmallWindow/Core/MFSmallWindowCoordinator.m" \
    "$MF_EXISTING_ROOT/SmallWindow/Scene/MFScenePresentationLease.m" \
    "$MF_EXISTING_ROOT/SmallWindow/Scene/MFScenePreservationResult.m" \
    "$MF_EXISTING_ROOT/Runtime/MFLiveObjects.m" \
    -o "$MF_EXISTING_TMP/test"
"$MF_EXISTING_TMP/test"
