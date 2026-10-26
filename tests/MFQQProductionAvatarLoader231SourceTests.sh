#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_CONTROL="$MF_PROJECT_DIR/control"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"
MF_RUNTIME="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime.m"
# Audit D6: the runtime's state is declared in its private header.
MF_RUNTIME_PRIVATE="$MF_PROJECT_DIR/QuickReply/App/MFPlatformQuickReplyRuntime+Private.h"
MF_QQ_ADAPTER="$MF_PROJECT_DIR/QuickReply/App/MFQQQuickReplyAdapter.m"
MF_INVENTORY="$MF_PROJECT_DIR/QuickReply/App/MFQQQuickReplyAdapter+Inventory.inc"
MF_LOADER="$MF_PROJECT_DIR/QuickReply/App/MFQQAvatarProductionLoader.inc"
MF_PIPELINE="$MF_PROJECT_DIR/QuickReply/App/MFQuickReplyAvatarPipeline.inc"

fail() {
    echo "MFQQ production avatar loader 231 source test failed: $1" >&2
    exit 1
}

grep -Eq '^Version: [0-9]+\.[0-9]+\.[0-9]+-[0-9]+$' "$MF_CONTROL" ||
    fail 'candidate version is outside the numbered package series'
[ -f "$MF_LOADER" ] || fail 'production avatar loader slice is missing'

for required in \
    'MFQQProductionMaximumConcurrentAvatarLoads = 4' \
    'MFObservedMaximumConcurrentAvatarLoads = 2' \
    'maximumConcurrentAvatarLoads =' \
    'MFQQProductionMaximumConcurrentAvatarLoads :' \
    'MFObservedMaximumConcurrentAvatarLoads;' \
    '#include "MFQQAvatarProductionLoader.inc"' \
    'scheduleQQProductionAvatarLoadsIfPossible' \
    'cancelQQProductionAvatarLoadsForChatType:' \
    'MFQQAvatarParameterForChatType' \
    'MFQQAvatarParameterMatchesBuilder' \
    'invokeAdmittedQQAvatarListBindForView:' \
    'invokeAdmittedQQAvatarLoadForView:' \
    'qqAvatarLoadTasksByIdentity' \
    'pollQQProductionAvatarLoadTask:' \
    'finishQQProductionAvatarLoadTask:' \
    'MFQQProductionAvatarPollInterval = 0.10' \
    'MFQQProductionAvatarTimeout = 2.0' \
    'activeAvatarLoads=%lu' \
    'maximumConcurrent=4' \
    'parameterKeysLogged=0' \
    'parameterValuesLogged=0' \
    'identityLogged=0' \
    'avatarBytesLogged=0'; do
    grep -Fq "$required" "$MF_RUNTIME" "$MF_RUNTIME_PRIVATE" "$MF_QQ_ADAPTER" "$MF_INVENTORY" \
        "$MF_LOADER" "$MF_PIPELINE" ||
        fail "production loader evidence is missing: $required"
done

grep -Fq '[self scheduleQQProductionAvatarLoadsIfPossible];' \
    "$MF_INVENTORY" ||
    fail 'v2 inventory does not enqueue missing production avatars'

for forbidden in \
    'MFQQAvatarTemplateCanonicalEvidenceOnly' \
    'event=parameter-template-canonical' \
    'canonicalJSON=%@' \
    'parameterKeysLogged=1' \
    'parameterValuesLogged=1' \
    'source=controlled-offscreen-explicit-load' \
    'oneSession=1' \
    'scrollToItemAtIndexPath' \
    'scrollToRowAtIndexPath' \
    'setContentOffset'; do
    if grep -Fq "$forbidden" "$MF_RUNTIME" "$MF_INVENTORY" \
            "$MF_LOADER" 2>/dev/null; then
        fail "production loader contains forbidden diagnostic/scroll behavior: $forbidden"
    fi
done

if grep -Fq 'loadAvatarImageWithIdentity:type:size:shape:completeBlock:' \
        "$MF_LOADER" "$MF_PIPELINE"; then
    fail 'production loader reintroduced the rejected async selector'
fi

if grep -Fq 'QuickReply/MFQQAvatarViewSpikePolicy.c' "$MF_MAKEFILE"; then
    fail 'retired one-session Spike policy remains compiled'
fi

echo 'MFQQ production avatar loader 231 source tests passed'
