#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_INVENTORY="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatSessionInventory.m"
MF_PROBE="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatQuickReplyEntry.m"
MF_RUN_REGION=$(mktemp /private/tmp/mf-wechat-hotpath-run.XXXXXX)
MF_START_REGION=$(mktemp /private/tmp/mf-wechat-hotpath-start.XXXXXX)
trap 'rm -f "$MF_RUN_REGION" "$MF_START_REGION"' EXIT HUP INT TERM

fail() {
    echo "MFWeChat inventory hot-path 247 source test failed: $1" >&2
    exit 1
}

require() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

exclude() {
    if grep -Fq -- "$2" "$1"; then
        fail "$3"
    fi
}

assert_sequence() {
    file=$1
    first=$2
    second=$3
    third=$4
    label=$5
    awk -v first="$first" -v second="$second" -v third="$third" '
        stage == 0 && index($0, first) > 0 { stage = 1; next }
        stage == 1 && index($0, second) > 0 { stage = 2; next }
        stage == 2 && index($0, third) > 0 { stage = 3 }
        END { if (stage != 3) exit 1 }
    ' "$file" || fail "$label"
}

sed -n '/^- (void)runInventoryAttempt:/,/^- (void)scheduleInventoryAttempt:/p' \
    "$MF_INVENTORY" > "$MF_RUN_REGION"
sed -n '/^- (void)start {/,/^}/p' "$MF_PROBE" > "$MF_START_REGION"

require "$MF_INVENTORY" \
    '@property (nonatomic, strong, nullable) MFWeChatDisplayCapabilityRegistry *displayCapabilities;' \
    'the admitted display capability registry is not cached per process'
assert_sequence "$MF_RUN_REGION" \
    'MFWeChatDisplayCapabilityRegistry *displayCapabilities =' \
    'if (displayCapabilities == nil)' \
    'self.displayCapabilities = displayCapabilities;' \
    'inventory refresh does not resolve only on a cache miss and retain the admitted registry'

require "$MF_INVENTORY" \
    '@property (nonatomic, assign) BOOL activationSurfaceMetadataEmitted;' \
    'activation surface metadata lacks a one-shot gate'
assert_sequence "$MF_RUN_REGION" \
    'if (!self.activationSurfaceMetadataEmitted)' \
    'self.activationSurfaceMetadataEmitted = YES;' \
    'MFInventoryEmitActivationSurfaceSnapshot();' \
    'controller topology is still traversed on every inventory refresh'

require "$MF_INVENTORY" \
    '@property (nonatomic, assign) BOOL runtimeShapeMetadataEmitted;' \
    'runtime method/property metadata lacks a one-shot gate'
assert_sequence "$MF_RUN_REGION" \
    'if (!self.runtimeShapeMetadataEmitted' \
    'self.runtimeShapeMetadataEmitted = YES;' \
    'MFInventoryEmitSessionInfoABIMetadata(observedSessionInfoClass);' \
    'runtime method/property metadata is still scanned on every refresh'

emit_count=$(grep -Fc '[self emitCapabilitySnapshot];' "$MF_START_REGION" || true)
[ "$emit_count" -eq 1 ] ||
    fail "startup capability snapshot must run exactly once (found $emit_count)"
exclude "$MF_START_REGION" 'for (NSNumber *delay in' \
    'startup still schedules repeated one- and four-second capability dumps'

echo 'MFWeChat inventory hot-path 247 source tests passed'
