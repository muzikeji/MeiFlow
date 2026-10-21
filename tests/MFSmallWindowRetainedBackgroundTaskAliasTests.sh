#!/bin/sh
# Exercise the three production cleanup paths with the Router and Worker
# facades deliberately pointing at the same Router-owned dictionary.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_ALIAS_TMP=$(mktemp -d /private/tmp/mf-retained-alias.XXXXXX)
trap 'rm -rf "$MF_ALIAS_TMP"' EXIT HUP INT TERM

python3 - "$MF_PROJECT_DIR" "$MF_ALIAS_TMP" <<'PY'
from pathlib import Path
import sys

root, out = map(Path, sys.argv[1:])
roles = (root / 'SmallWindow/Service/MFSmallWindowService+RoleContracts.inc').read_text()
external = (root / 'SmallWindow/Service/MFSmallWindowService+ExternalHandoff.inc').read_text()
template = (root / 'tests/MFSmallWindowRetainedBackgroundTaskAliasTests.m.in').read_text()

def section(source, start, end):
    a = source.index(start)
    b = source.index(end, a)
    return source[a:b]

retire = section(
    roles,
    '- (void)retireWorkspaceFullRecordToBackgroundTask:',
    '\n- (void)reconcileWorkspaceFullRecordsForFrontmostBundleIdentifier:'
)
terminal = section(
    roles,
    '    if (presentationClosed || indeterminateFullscreenPresentationGone) {',
    '    if (record.isTransitionInFlight) {'
)
external_cleanup = section(
    external,
    '        NSString *preservedSceneToken = MFSmallWindowObjectToken(',
    '        NSError *recordRemovalError = nil;'
)

# The extracted block lives inside the production completion closure, hence its
# indentation is cosmetic after inserting it into this synchronous fixture.
template = template.replace('/* RETIRE_METHOD */', retire)
template = template.replace('/* TERMINAL_BLOCK */', terminal)
template = template.replace('/* EXTERNAL_BLOCK */', external_cleanup)
(out / 'retained_alias.m').write_text(template)
PY

cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    -I "$MF_PROJECT_DIR/SmallWindow/Core" \
    "$MF_ALIAS_TMP/retained_alias.m" \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowSurfaceLease.c" \
    -o "$MF_ALIAS_TMP/retained_alias"

if [ "$#" -eq 0 ]; then
    set -- retire-exact terminal-exact external-exact \
        retire-mismatch terminal-mismatch terminal-closed external-mismatch
fi
for MF_ALIAS_CASE in "$@"; do
    "$MF_ALIAS_TMP/retained_alias" "$MF_ALIAS_CASE"
done
