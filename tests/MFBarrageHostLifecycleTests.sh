#!/bin/sh
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_TMP=$(mktemp -d /private/tmp/mf-barrage-host-lifecycle.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM
python3 - "$MF_ROOT" "$MF_TMP/test.m" <<'PY'
from pathlib import Path
import sys
r,out=map(Path,sys.argv[1:]);s=(r/'Barrage/MFBarrageController.m').read_text()
def method(name):
 a=s.index(name);b=s.find('\n- (',a+2);return s[a:b if b>=0 else s.index('\n@end',a)]
overlay=''
if '@interface MFBarrageOverlayView' in s:
 a=s.index('@interface MFBarrageOverlayView');b=s.index('@interface MFActiveBarrageItem',a);overlay=s[a:b]
names=[
 '- (id)preferenceValueForKey:', '- (NSUInteger)configuredLaneCount',
 '- (NSUInteger)configuredMaximumCharacters', '- (CGFloat)configuredMaximumWidthRatio',
 '- (CGFloat)configuredPointsPerSecond', '- (CGFloat)configuredHeightRatio',
 '- (NSString *)configuredColorMode', '- (UIFont *)currentDeviceBarrageFont',
 '- (NSString *)truncatedText:', '- (BOOL)hidesContentWhenCaptured', '- (NSString *)displayTextForEvent:',
 '- (void)enqueueNotificationEvent:', '- (void)cancelAndClear',
 '- (void)cancelVisualsKeepingQueuedEvents', '- (UIView *)prepareForegroundOverlayView',
 '- (MFActiveBarrageItem *)activeItemAtPoint:', '- (MFActiveBarrageItem *)lastActiveItemInLane:', '- (NSUInteger)availableLaneCountForRootView:',
 '- (void)displayNextEventIfPossible',
]
body='\n'.join(method(name) for name in names).replace('MFNotificationEvent', 'Event')
fixture=(r/'tests/MFBarrageHostLifecycleTests.m.in').read_text();out.write_text(fixture.replace('/* OVERLAY_CLASS */',overlay).replace('/* CONTROLLER_METHODS */',body))
PY
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics "$MF_TMP/test.m" -o "$MF_TMP/test"
if [ "$#" -gt 0 ]; then "$MF_TMP/test" "$1"; else
 for MF_CASE in layout portrait replacement unchanged floating no-host-retain enqueue-replacement enqueue-size-change enqueue-portrait enqueue-ineligible no-host-ttl; do "$MF_TMP/test" "$MF_CASE"; done
fi
