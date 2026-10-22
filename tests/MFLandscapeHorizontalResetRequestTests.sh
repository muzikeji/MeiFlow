#!/bin/sh
# Behavior test of the SpringBoard landscape-reset request, plus the wiring:
# Settings only writes the request and waits for SpringBoard's answer.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
TMP=$(mktemp -d /private/tmp/mf-horizontal-reset-request.XXXXXX)
trap 'rm -rf "$TMP"' EXIT HUP INT TERM
cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation -I "$ROOT" \
    "$ROOT/SmallWindow/Service/MFLandscapeHorizontalResetRequest.m" "$MF_PROJECT_DIR/Runtime/MFPreferences.m" \
    "$ROOT/tests/MFLandscapeHorizontalResetRequestTests.m" -o "$TMP/test"
"$TMP/test"
python3 - "$ROOT" <<'PY'
import pathlib, sys
r = pathlib.Path(sys.argv[1])
settings = (r / 'prefs/MFRootListController.m').read_text()
assert 'MFResetLandscapeHorizontalPosition' not in settings, 'Settings no longer edits the keys SpringBoard owns'
assert 'CFSTR("LandscapeHorizontalResetRequest")' in settings and 'MF_NOTIFY_LANDSCAPE_HORIZONTAL_RESET_REQUEST' in settings
assert 'CFSTR("LandscapeHorizontalResetResult")' in settings
lifecycle = (r / 'SmallWindow/Service/MFSmallWindowService+Lifecycle.inc').read_text()
assert '[[MFLandscapeHorizontalResetRequest sharedRequest] startWithFloatingActive:' in lifecycle
reporting = (r / 'SmallWindow/Service/MFSmallWindowService+Reporting.inc').read_text()
start = reporting.index('- (void)persistRootActiveSessionIndex {')
body = reporting[start:reporting.index('\n}\n', start)]
assert body.index('if (!self.routerMode)') < body.index('[[MFLandscapeHorizontalResetRequest sharedRequest] runPendingIfIdle];'), \
    'the root checks for a runnable reset whenever floating roles change'
assert 'SmallWindow/Service/MFLandscapeHorizontalResetRequest.m' in (r / 'Makefile').read_text()
print('PASS landscape reset wiring: Settings requests, SpringBoard starts the handler and rechecks on every role change')
PY
