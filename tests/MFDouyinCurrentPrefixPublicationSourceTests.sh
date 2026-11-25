#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m"
# Audit D6: the runtime's state is declared in its private header.
MF_RUNTIME_PRIVATE="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime+Private.h"
# Audit D6, second step: the Douyin state is declared in the Douyin adapter's private header.
MF_DOUYIN_PRIVATE="$MF_PROJECT_DIR/QuickReply/App/MFDouyinQuickReplyAdapter+Private.h"
MF_ADAPTER="$MF_PROJECT_DIR/QuickReply/App/MFDouyinQuickReplyAdapter.inc"
MF_LIVE="$MF_PROJECT_DIR/QuickReply/App/MFDouyinQuickReplyAdapter+Live.inc"
# 2026-11-25 audit D24: the transport is a wire header, a server and a client unit.
MF_TRANSPORT=$(mktemp /private/tmp/mf-transport-text.XXXXXX)
trap 'rm -f "$MF_TRANSPORT"' EXIT HUP INT TERM
sh "$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/materialize_transport_text.sh" > "$MF_TRANSPORT"
MF_LIVE_STATE="$MF_PROJECT_DIR/QuickReply/Shared/MFQuickReplyLiveDisplayState.m"

fail() {
    echo "MFDouyinCurrentPrefixPublication source test failed: $1" >&2
    exit 1
}

require() {
    file=$1
    text=$2
    message=$3
    grep -Fq -- "$text" "$file" || fail "$message"
}

for file in "$MF_RUNTIME" "$MF_ADAPTER" "$MF_TRANSPORT"; do
    [ -s "$file" ] || fail "required source is missing: $file"
done

require "$MF_DOUYIN_PRIVATE" 'douyinCurrentPrefixPublished' \
    'the process has no one-shot current-prefix state'
require "$MF_ADAPTER" 'publishDouyinCurrentPrefixIfPossibleFromBaseController:' \
    'the runtime does not declare the current-prefix publisher'

require "$MF_ADAPTER" 'phase=current-prefix' \
    'the current-prefix commit is not independently observable'
require "$MF_ADAPTER" 'phase=final-full' \
    'the final authoritative commit is not independently observable'
require "$MF_ADAPTER" 'requireCompleteInventory:NO' \
    'the current-prefix path is not separated from final completeness'
require "$MF_ADAPTER" 'requireCompleteInventory:YES' \
    'the final full path lost its strict completeness gate'
require "$MF_ADAPTER" 'currentProcessModels=1' \
    'the prefix does not prove current-process native model ownership'
require "$MF_ADAPTER" 'prefixPrunedMissingSessions=0' \
    'the prefix may delete sessions that later pages have not loaded'
require "$MF_ADAPTER" 'finalPrunedMissingSessions=%lu' \
    'the final inventory no longer reports stale-session cleanup'
require "$MF_ADAPTER" 'eligibleCount == expectedConversationCount' \
    'the final full inventory lost exact global/refactor count matching'

MF_START_REGION=$(sed -n \
    '/^- (BOOL)startDouyinFullInventoryLoadIfPossible/,/^- (void)scheduleDouyinVisibleSelectionReconcile/p' \
    "$MF_ADAPTER")
printf '%s\n' "$MF_START_REGION" | grep -Fq \
    'publishDouyinCurrentPrefixIfPossibleFromBaseController:' ||
    fail 'the full loader never publishes the ready first-page prefix'
printf '%s\n' "$MF_START_REGION" | grep -Fq \
    'prefixTrigger:@"preflight"' ||
    fail 'a nonempty ready prefix is not attempted before paging'
printf '%s\n' "$MF_START_REGION" | grep -Fq \
    'trigger:@"page-completed"' ||
    fail 'a loaded page does not reach the Dock (426: every page merges)'
printf '%s\n' "$MF_START_REGION" | grep -Fq \
    'trigger:@"load-finished"' ||
    fail 'what loaded is dropped when the strict full inventory is not reached'

preflight_prefix_line=$(printf '%s\n' "$MF_START_REGION" |
    grep -nF 'prefixTrigger:@"preflight"' | head -n 1 | cut -d: -f1)
first_page_invocation_line=$(printf '%s\n' "$MF_START_REGION" |
    grep -nF '    runPage();' |
    head -n 1 | cut -d: -f1)
[ -n "$preflight_prefix_line" ] &&
    [ -n "$first_page_invocation_line" ] &&
    [ "$preflight_prefix_line" -lt "$first_page_invocation_line" ] ||
    fail 'the initial prefix is not attempted before the first extra page'

MF_COMMIT_REGION=$(sed -n \
    '/^- (BOOL)commitDouyinInventoryFromBaseController:/,/^- (BOOL)startDouyinFullInventoryLoadIfPossible/p' \
    "$MF_ADAPTER")
printf '%s\n' "$MF_COMMIT_REGION" | grep -Fq \
    '    if (pruneMissing) {' ||
    fail 'stale-session cleanup is not gated by pruneMissing'
printf '%s\n' "$MF_COMMIT_REGION" | grep -Fq \
    'pruneMissing:requireCompleteInventory];' ||
    fail 'the strict full commit no longer prunes'
printf '%s\n' "$MF_START_REGION" | grep -Fq \
    'pruneMissing:NO' ||
    fail 'a loaded page must never remove conversations'
printf '%s\n' "$MF_START_REGION" | grep -Fq \
    'pruneMissing:finalExhausted' ||
    fail 'only a list Douyin reports fully loaded may remove conversations'
if printf '%s\n' "$MF_COMMIT_REGION" |
        sed -n '/phase=current-prefix/,/phase=final-full/p' |
        grep -Fq 'MFQuickReplySpringBoardStore'; then
    fail 'the current prefix bootstraps from stale SpringBoard Store state'
fi

require "$MF_RUNTIME" 'if (self.publishInFlight)' \
    'prefix/final publication lost the shared single-flight guard'
require "$MF_LIVE" 'self.runtime.publishPending = YES;' \
    'prefix/final overlap no longer retains the latest publication'
# Douyin publishes live-v2 (425); the record Store path is gone (429).
require "$MF_LIVE_STATE" '@"rebindComplete": @(inventoryAvailable)' \
    'the current prefix cannot become an interactive current-generation snapshot'
# No reader ever acted on persistedInventoryComplete (always NO since 429):
# the field is gone from the snapshot (434, audit F4).
if grep -Fq 'persistedInventoryComplete' "$MF_LIVE_STATE" "$MF_TRANSPORT"; then
    fail 'the retired persistedInventoryComplete snapshot field came back'
fi
if grep -Fq 'MFPlatformQuickReplyPublishMessageID' "$MF_TRANSPORT"; then
    fail 'the retired record publication (101) is still served'
fi

for forbidden in \
    'createChildDataControllersIfNeeded),(' \
    'setupIMDataWithContext:),(' \
    'MFQuickReplySpringBoardStore latestSnapshot' \
    'rootViewController ='; do
    if grep -Fq -- "$forbidden" "$MF_ADAPTER"; then
        fail "the prefix adds an unauthorized initializer/UI path: $forbidden"
    fi
done

echo 'MFDouyinCurrentPrefixPublication source tests passed'
