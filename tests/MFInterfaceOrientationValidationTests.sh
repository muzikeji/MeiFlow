#!/bin/sh
# Execute production direction resolution and provider admission expressions.
# The system getter boundary is controlled; this does not emulate an iOS Scene.
set -eu
MF_ORIENTATION_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_ORIENTATION_TMP=$(mktemp -d /private/tmp/mf-interface-orientation.XXXXXX)
trap 'rm -rf "$MF_ORIENTATION_TMP"' EXIT HUP INT TERM
python3 - "$MF_ORIENTATION_ROOT" "$MF_ORIENTATION_TMP/production.inc" <<'PY'
from pathlib import Path
import re, sys
root = Path(sys.argv[1])
env = (root / 'SmallWindow/System/MFSmallWindowSystemAdaptation.m').read_text()
provider = (root / 'SmallWindow/Scene/MFIOS17SceneSessionProvider.m').read_text()
start = env.index('BOOL MFResolveMainDisplayInterfaceOrientation(')
end = env.index('\nMFFrontmostApplicationResolutionState MFResolveFrontmostApplication(', start)
parts = [env[start:end]]
for name, argument in [('currentOrientationResolved', 'currentOrientation'),
                       ('validContentOrientation', 'contentOrientation'),
                       ('validContainerOrientation', 'containerOrientation')]:
    statement = re.search(r'BOOL ' + name + r'\s*=.*?;', provider, re.S).group()
    parts.append('static BOOL test_' + name + '(NSInteger ' + argument +
                 ', BOOL contentOrientationReadable, BOOL containerOrientationReadable) {\n' +
                 '(void)contentOrientationReadable; (void)containerOrientationReadable;\n' +
                 statement + '\nreturn ' + name + ';\n}')
statement = re.search(r'existingInterfaceOrientationReadable\s*=\s*MFSceneSessionIntegerGetter\(.*?;', provider, re.S).group()
parts.append('static BOOL test_existing(NSInteger existingInterfaceOrientation, BOOL getterReadable) {\n' +
             'id existingSettings = @(getterReadable); BOOL existingInterfaceOrientationReadable;\n' +
             statement + '\nreturn existingInterfaceOrientationReadable;\n}')
Path(sys.argv[2]).write_text('\n'.join(parts))
PY
cc -fobjc-arc -Wall -Wextra -Werror -framework Foundation -framework CoreGraphics \
    -I "$MF_ORIENTATION_ROOT/tests/fixtures/SceneStateUIKit" \
    -I "$MF_ORIENTATION_ROOT" -I "$MF_ORIENTATION_TMP" \
    "$MF_ORIENTATION_ROOT/tests/MFInterfaceOrientationValidationTests.m" \
    -o "$MF_ORIENTATION_TMP/test"
"$MF_ORIENTATION_TMP/test"
