#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TEST_BINARY=$(mktemp /private/tmp/mf-app-client-flags.XXXXXX)
trap 'rm -f "$MF_TEST_BINARY"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation -I "$MF_PROJECT_DIR" \
    "$MF_PROJECT_DIR/Runtime/MFAppClientFlags.m" \
    "$MF_PROJECT_DIR/Runtime/MFPreferences.m" \
    "$MF_TEST_DIR/MFAppClientFlagsTests.m" \
    -o "$MF_TEST_BINARY"

"$MF_TEST_BINARY"

# SpringBoard publishes before anything else starts; Apps read the flags in
# their own branch. The publisher is linked into the main dylib.
python3 - "$MF_PROJECT_DIR" <<'PY'
import pathlib, sys
root = pathlib.Path(sys.argv[1])
tweak = (root / 'Tweak.xm').read_text()
make = (root / 'Makefile').read_text()
assert make.count('Runtime/MFAppClientFlags.m') == 1, 'the flag publisher must be linked once'
call = 'MFAppClientFlagsStartPublishing();'
assert tweak.count(call) == 1, 'SpringBoard must start publishing exactly once'
apps_return = tweak.index('                    break;\n            }\n            return;\n        }')
assert apps_return < tweak.index(call) < tweak.index('[MFCameraAccessState registerSpringBoardProvider];'), \
    'publishing must start first in the SpringBoard branch'
ctor = tweak.index('%ctor {')
app_read = tweak.index('MFAppClientFlagsRead(&flags)', ctor)
assert tweak.index('MFShouldStartApplicationSceneClientForBundle(bundleIdentifier,bundlePathExtension,') < app_read < apps_return, \
    'App clients read the published flags in their own branch'
print('PASS App client flags are published first in SpringBoard and read in Apps')

# 432 (audit B9): App hooks follow the flags.
def body(name):
    text = tweak[tweak.index(name):]
    return text[:text.index('\n}\n')]
install = body('static void MFInstallKeyboardExternalizationHooks(')
assert tweak.count('%init(MFUIKitKeyboardExternalizationHooks);') == 1 and \
    '%init(MFUIKitKeyboardExternalizationHooks);' in install and \
    'if (MFKeyboardExternalizationHooksInstalled) {' in install, 'keyboard hooks install once, from one place'
changed = body('static void MFAppClientFlagsDidChange(')
assert 'MFAppClientFlagKeyboardExternalization' in changed and \
    'MFInstallKeyboardExternalizationHooks(@"flags-changed");' in changed, 'turning the switch on installs the hooks in running Apps'
branch = tweak[app_read:apps_return]
keyboard = branch.index('BOOL keyboardHooks = MFAppClientFlagsPermit(flagsPublished, flags,\n                    MFAppClientFlagKeyboardExternalization);')
assert branch.index('[MFKeyboardClientRuntime') < keyboard, 'the keyboard client starts regardless (shrink dismissal)'
assert keyboard < branch.index('MFInstallKeyboardExternalizationHooks(@"launch");') < branch.index('CFSTR(MF_NOTIFY_APP_CLIENT_FLAGS)'), \
    'launch installs when permitted, otherwise waits for the flags notification'
barrage = branch.index('MFAppClientFlagsPermit(flagsPublished, flags, MFAppClientFlagBarrage);')
assert tweak.count('[MFForegroundBarrageClient start];') == 1 and barrage < branch.index('[MFForegroundBarrageClient start];'), \
    'the barrage client starts only when barrage is permitted'
print('PASS App keyboard hooks and barrage client follow the published flags')
PY
