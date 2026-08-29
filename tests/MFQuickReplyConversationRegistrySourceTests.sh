#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_HEADER="$MF_PROJECT_DIR/QuickReply/MFInProcessConversationRegistry.h"
MF_SOURCE="$MF_PROJECT_DIR/QuickReply/MFInProcessConversationRegistry.m"
MF_PROJECTION_HEADER="$MF_PROJECT_DIR/QuickReply/MFQuickReplyDockProjectionPolicy.h"
MF_PROJECTION_SOURCE="$MF_PROJECT_DIR/QuickReply/MFQuickReplyDockProjectionPolicy.m"
MF_ADAPTER="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.m"
MF_PROBE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyPassiveNavigationProbe.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFQuickReply registry source test failed: $1" >&2
    exit 1
}

contains() {
    grep -Fq "$2" "$1" || fail "$3"
}

excludes() {
    if grep -Fq "$2" "$1"; then
        fail "$3"
    fi
}

count_exactly() {
    actual=$(grep -Fc "$2" "$1" || true)
    [ "$actual" -eq "$3" ] ||
        fail "$4 (expected $3, found $actual)"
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

[ -f "$MF_HEADER" ] || fail "registry header missing"
[ -f "$MF_SOURCE" ] || fail "registry implementation missing"
[ -f "$MF_ADAPTER" ] || fail "WeChat adapter missing"
[ -f "$MF_PROJECTION_HEADER" ] || fail "Dock projection policy header missing"
[ -f "$MF_PROJECTION_SOURCE" ] || fail "Dock projection policy implementation missing"

count_exactly "$MF_MAKEFILE" \
    "QuickReply/MFInProcessConversationRegistry.m" 1 \
    "Makefile must link the value registry exactly once"
count_exactly "$MF_MAKEFILE" \
    "QuickReply/MFWeChatConversationAdapter.m" 1 \
    "Makefile must link the WeChat adapter exactly once"
count_exactly "$MF_MAKEFILE" \
    "QuickReply/MFQuickReplyDockProjectionPolicy.m" 1 \
    "Makefile must link the Dock projection policy exactly once"

contains "$MF_SOURCE" 'MFQuickReplySessionCountSafetyLimit' \
    "candidate pool must follow the complete-session safety ceiling"
contains "$MF_PROJECTION_SOURCE" \
    'MFQuickReplyDockVisibleSlotCount = 5' \
    "linear Dock must expose five visible slots"
contains "$MF_PROJECTION_SOURCE" \
    'MFQuickReplyDockMaximumPinnedSlotCount = 1' \
    "linear projection must allow at most one optional pinned slot"
contains "$MF_PROJECTION_SOURCE" 'MFQuickReplyDockFrequentSlotCount = 2' \
    "linear projection must reserve two frequent slots"
contains "$MF_PROJECTION_SOURCE" \
    'MFQuickReplyProjectLinearDockKeys(' \
    "projection must return one continuous key order"
excludes "$MF_PROJECTION_HEADER" 'pageIndex' \
    "continuous projection must not own page state"
excludes "$MF_HEADER" 'MFQuickReplyDockVisibleSlotCount' \
    "candidate registry must not own Dock presentation rules"
contains "$MF_SOURCE" 'MFConversationPlatformWeChatIdentifier' \
    "core must namespace WeChat"
excludes "$MF_HEADER" 'MFConversationPlatformQQIdentifier' \
    "current core must not advertise an unwired QQ adapter"
excludes "$MF_HEADER" 'MFConversationPlatformDouyinIdentifier' \
    "current core must not advertise an unwired Douyin adapter"
contains "$MF_SOURCE" 'processGenerationIdentifier' \
    "identity must include process generation"
contains "$MF_SOURCE" 'opaqueSessionToken' \
    "identity must use an opaque local token"
contains "$MF_SOURCE" \
    'evictLeastRecentlyObservedSessionKeyProtectingKeys:' \
    "core must expose an explicit protected eviction policy"
contains "$MF_SOURCE" 'self.activeKeyStorage' \
    "capacity policy must protect the registry active key"
contains "$MF_SOURCE" 'recentKeys' \
    "candidate recency must be explicit"
contains "$MF_SOURCE" 'activeKeyStorage' \
    "selected state must be independent from candidate order"
contains "$MF_HEADER" 'MFQuickReplyDockEligibilityUnknown' \
    "core must represent unknown Dock eligibility explicitly"
contains "$MF_HEADER" 'MFQuickReplyDockEligibilityEligible' \
    "core must represent verified Dock admission explicitly"
contains "$MF_HEADER" 'MFQuickReplyDockEligibilityIneligible' \
    "core must represent verified Dock exclusion explicitly"
contains "$MF_HEADER" \
    'only Verified + Eligible may enter a Dock projection' \
    "Unknown and Unsupported eligibility must fail closed at projection"
contains "$MF_SOURCE" 'commitDockEligibility:' \
    "registry must commit typed Dock-eligibility evidence"
contains "$MF_SOURCE" \
    'Dock eligibility cannot change within one process generation.' \
    "Dock eligibility must reject evidence flips within one generation"

for forbidden in \
    UIKit UIView UIWindow UINavigationController UIWindowScene CContact \
    NSMapTable NSPointerFunctionsWeakMemory __weak MFInterprocessBridgeCore \
    NSUserDefaults CFPreferences sqlite WCDB FMDatabase dispatch_sync; do
    excludes "$MF_SOURCE" "$forbidden" \
        "value registry must not depend on $forbidden"
done
excludes "$MF_HEADER" 'stableSlotIndex' \
    "candidate records must not pretend to be presentation slots"
excludes "$MF_HEADER" 'nativeConversationObject' \
    "core header must not expose platform-native objects"
excludes "$MF_HEADER" 'navigationContextObject' \
    "core header must not expose navigation objects"
excludes "$MF_HEADER" 'dockKeys' \
    "Dock projection must remain outside the candidate registry"

contains "$MF_ADAPTER" 'MFWeChatConversationClassName = @"CContact"' \
    "WeChat adapter must use only the class proven by Stage C"
contains "$MF_ADAPTER" \
    'MFWeChatConversationAdapterIdentifier =' \
    "WeChat adapter must retain a stable process-local registry identifier"
contains "$MF_ADAPTER" '@"wechat-observed-contact-v1"' \
    "WeChat adapter identifier must be stable, nonempty, and version-neutral"
excludes "$MF_ADAPTER" '@"wechat-8.0.75.33-observed-contact-v1"' \
    "WeChat adapter identifier must not encode an App version"
excludes "$MF_HEADER" 'version-pinned' \
    "registry header must describe capability evidence without App-version admission"
excludes "$MF_SOURCE" 'version-pinned' \
    "registry restore path must describe capability evidence without App-version admission"
contains "$MF_ADAPTER" 'NSPointerFunctionsObjectPointerPersonality' \
    "native identity must use object pointer personality"
count_exactly "$MF_ADAPTER" 'NSPointerFunctionsWeakMemory' 4 \
    "native, navigation, and activation-manager anchors must be weak"
contains "$MF_ADAPTER" 'objectToKey' \
    "adapter must map weak native objects to value keys"
contains "$MF_ADAPTER" 'keyToObject' \
    "adapter must resolve value keys through weak native objects"
contains "$MF_ADAPTER" 'dispatch_async(dispatch_get_main_queue()' \
    "hook observations must enqueue registry work on main"
contains "$MF_ADAPTER" 'MFQuickReplySessionCapabilityObserved' \
    "current adapter may declare only the proven observed capability"
for forbidden in \
    valueForKey object_getIvar class_getInstanceVariable description \
    getContactByName '@"userName"' '@"username"' '@"nickName"' \
    '@"avatar"' '@"message"' '@"content"' MFInterprocessBridgeCore \
    NSUserDefaults CFPreferences sqlite WCDB FMDatabase; do
    excludes "$MF_ADAPTER" "$forbidden" \
        "adapter must not read or persist unverified field $forbidden"
done
excludes "$MF_ADAPTER" 'opaqueSessionToken=%@' \
    "opaque session tokens must never be logged"
excludes "$MF_ADAPTER" 'capabilityIdentifier=%@' \
    "capability identifiers must never be logged"

assert_sequence "$MF_PROBE" \
    'originalReturned = YES;' \
    'if (outermost && originalReturned) {' \
    'observeNativeConversationObject:contact' \
    "registry observation must occur only after the host original returns"

echo "MFQuickReplyConversationRegistrySourceTests passed"
