#!/bin/sh
# Run extracted production restoration and intent methods against Workspace spies.
set -eu
MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RESTORE_TMP=$(mktemp -d /private/tmp/mf-workspace-restoration.XXXXXX)
trap 'rm -rf "$MF_RESTORE_TMP"' EXIT HUP INT TERM
python3 - "$MF_PROJECT_DIR" "$MF_RESTORE_TMP" <<'PY'
from pathlib import Path
import sys
root, out = map(Path, sys.argv[1:])
def method(path, selector):
    source = (root / path).read_text()
    start = source.find(selector)
    if start < 0:
        return ''  # Baseline has no context cancellation owner yet.
    end = source.find('\n- (', start + len(selector))
    return source[start:] if end < 0 else source[start:end]
context = method('SmallWindow/Core/MFSmallWindowSessionContext.m', '- (void)cancelPendingWorkspaceRestorationWithReason:')
rollback = method('SmallWindow/Service/MFSmallWindowBundleSession+OpenFailure.inc', '- (void)restoreFullscreenAfterFloatingOpenFailureForBundleIdentifier:')
close = method('SmallWindow/Service/MFSmallWindowBundleSession+Close.inc', '- (void)preserveCurrentWorkspaceForKeepAliveCloseBundleIdentifier:')
supersede = method('SmallWindow/Service/MFSmallWindowService+Router.inc', '- (void)supersedePendingOpenContinuationsWithReason:')
intent = method('SmallWindow/Service/MFSmallWindowService+Router.inc', '- (void)capturePendingLauncherIntentForBundleIdentifier:')
underlay = method('SmallWindow/Service/MFSmallWindowBundleSession+UnderlayHandoff.inc', '- (void)requestExpectedBootstrapUnderlayForBundleIdentifier:')
underlay_failure = method('SmallWindow/Service/MFSmallWindowBundleSession+UnderlayHandoff.inc', '- (void)restoreExpectedUnderlayAfterBootstrapFailureForBundleIdentifier:')
source = (root / 'tests/MFSmallWindowWorkspaceRestorationTests.m.in').read_text()
source = source.replace('/* CONTEXT_METHOD */', context).replace('/* RESTORATION_METHODS */', rollback + close + supersede + intent + underlay + underlay_failure)
(out / 'restoration.m').write_text(source)
PY
cc -I "$(dirname -- "$0")/fixtures" -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    -I "$MF_PROJECT_DIR/SmallWindow/Core" -I "$MF_PROJECT_DIR" \
    "$MF_RESTORE_TMP/restoration.m" \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowWorkspaceIssuanceGate.m" \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowRequest.m" \
    "$MF_PROJECT_DIR/SmallWindow/Core/MFSmallWindowBootstrapUnderlayPolicy.c" \
    -o "$MF_RESTORE_TMP/restoration"
if [ "$#" -eq 0 ]; then
    set -- bootstrap-cancel bootstrap-delayed delayed-rollback deadline issued-deadline close-cancel rollback-intent already-issued stale-home current-close current-rollback new-intent-delayed-role new-intent-delayed-close new-intent-delayed-role-bootstrap new-intent-delayed-close-bootstrap
fi
for MF_CASE in "$@"; do
    "$MF_RESTORE_TMP/restoration" "$MF_CASE"
done
