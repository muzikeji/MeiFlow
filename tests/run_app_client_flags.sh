#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TEST_BINARY=$(mktemp /private/tmp/mf-app-client-flags.XXXXXX)
trap 'rm -f "$MF_TEST_BINARY"' EXIT HUP INT TERM

xcrun --sdk macosx clang -fobjc-arc -fblocks -Wall -Wextra -Werror \
    -framework Foundation -I "$MF_PROJECT_DIR" \
    "$MF_PROJECT_DIR/Runtime/MFAppClientFlags.m" \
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
app_read = tweak.index('MFAppClientFlagsRead(&flags)')
assert tweak.index('MFShouldStartApplicationSceneClient(bundleIdentifier,bundlePathExtension,') < app_read < apps_return, \
    'App clients read the published flags in their own branch'
print('PASS App client flags are published first in SpringBoard and read in Apps')
PY
