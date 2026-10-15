#!/bin/sh
# Source test: the Full -> Mini recognizer's target provider refuses the touch
# (returns nil before resolving the frontmost App) when the master small-window
# switch or the Full -> Mini switch is off, so the recognizer never joins the
# competition with the system Home gesture.
set -eu
MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
python3 - "$MF_ROOT" <<'PY'
import pathlib, plistlib, sys
r = pathlib.Path(sys.argv[1])
s = (r / 'SmallWindow/Interaction/MFSmallWindowLauncherController.m').read_text()
start = s.index('- (NSString *)eligibleFullscreenShrinkBundleIdentifier {')
body = s[start:s.index('\n}\n', start)]
gate = body.index('MFSmallWindowPreferenceBool(@"FullscreenShrinkGestureEnabledV2", YES)')
master = body.index('MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES)')
resolve = body.index('MFResolveFrontmostApplication(')
assert master < resolve and gate < resolve, 'both switches are checked before the frontmost App is resolved'
assert 'return nil;' in body[:resolve], 'a switched-off gesture refuses the touch'
assert s.count('recognizer.targetBundleProvider = ^NSString *{\n        return [weakSelf eligibleFullscreenShrinkBundleIdentifier];') == 1, \
    'the recognizer asks this provider at touch-down'
items = plistlib.loads((r / 'prefs/Resources/Root.plist').read_bytes())['items']
cell = next(i for i in items if i.get('key') == 'FullscreenShrinkGestureEnabledV2')
assert cell['default'] is True and cell['PostNotification'] == 'com.xcode.meiflow/preferences.changed'
print('PASS fullscreen-shrink switch: master and Full -> Mini switches refuse the touch before frontmost resolution; settings cell defaults on')
PY
