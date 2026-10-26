#!/bin/sh
set -eu

MF_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
MF_SOURCE_ROOT=${MF_DOUYIN_SOURCE_ROOT:-$MF_ROOT}
MF_TMP=$(mktemp -d /private/tmp/mf-douyin-steady-wiring.XXXXXX)
trap 'rm -rf "$MF_TMP"' EXIT HUP INT TERM

python3 - "$MF_ROOT" "$MF_SOURCE_ROOT" "$MF_TMP/test.m" <<'PYCODE'
from pathlib import Path
import sys

root, source_root, output = map(Path, sys.argv[1:])
source = (source_root / "QuickReply/App/MFDouyinQuickReplyAdapter.inc").read_text()
template = (root / "tests/MFDouyinSteadyInventoryWiringTests.m.in").read_text()

preflight_prefix_gate = """if (!refreshState.hasCommittedFullInventory &&
        [initialState[@\"baseArrayCount\"] unsignedLongValue] > 0)"""
page_prefix_gate = """[completionSelf mergeDouyinInventoryFromBaseController:weakBaseController
                                                              pruneMissing:NO
                                                                   trigger:@"page-completed"]"""
if preflight_prefix_gate not in source:
    raise SystemExit(
        "steady inventory wiring test failed: preflight prefix gate missing")
if page_prefix_gate not in source:
    raise SystemExit(
        "steady inventory wiring test failed: every loaded page must merge into the Dock")

observe_start = source.index("- (void)observeDouyinChatsDidUpdate:")
observe_end = source.index(
    "- (void)scheduleDouyinGlobalBootstrapAttempt:", observe_start)
try:
    revision_start = source.index(
        "- (BOOL)canCommitDouyinFullInventoryRefreshRevision:")
    revision_end = source.index(
        "- (BOOL)startDouyinFullInventoryLoadIfPossible", revision_start)
    revision_methods = source[revision_start:revision_end]
except ValueError:
    revision_methods = """
- (BOOL)canCommitDouyinFullInventoryRefreshRevision:(uint64_t)revision {
    (void)revision;
    return NO;
}
- (BOOL)finishDouyinFullInventoryRefreshRevision:(uint64_t)revision
                                         committed:(BOOL)committed {
    (void)revision;
    (void)committed;
    return NO;
}
"""
try:
    empty_start = source.index(
        "- (BOOL)commitDouyinAuthoritativeEmptyIfPossibleForKnownEmptyDictionary:")
    empty_end = source.index("- (BOOL)refreshDouyinGlobalInventory", empty_start)
    empty_method = source[empty_start:empty_end]
except ValueError:
    empty_method = """
- (BOOL)commitDouyinAuthoritativeEmptyIfPossibleForKnownEmptyDictionary:
        (BOOL)dictionaryKnownEmpty {
    (void)dictionaryKnownEmpty;
    return NO;
}
"""

generated = template.replace(
    "/* REFRESH_REVISION_METHODS */", revision_methods
).replace(
    "/* OBSERVE_METHOD */", source[observe_start:observe_end]
).replace(
    "/* AUTHORITATIVE_EMPTY_METHOD */", empty_method
)
output.write_text(generated)
PYCODE

cc -fobjc-arc -fblocks -Wall -Wextra -Werror -framework Foundation \
    -I "$MF_ROOT/tests/fixtures" -I "$MF_ROOT/QuickReply/Shared" -I "$MF_ROOT/QuickReply/SpringBoard" -I "$MF_ROOT/QuickReply/WeChat" -I "$MF_ROOT/QuickReply/App" -I "$MF_ROOT/QuickReply/Extension" \
    "$MF_TMP/test.m" \
    "$MF_ROOT/QuickReply/App/MFDouyinInventoryRefreshPolicy.c" \
    -o "$MF_TMP/test"
"$MF_TMP/test"
