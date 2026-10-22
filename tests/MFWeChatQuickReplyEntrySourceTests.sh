#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_PROBE_HEADER="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatQuickReplyEntry.h"
MF_PROBE_SOURCE="$MF_PROJECT_DIR/QuickReply/WeChat/MFWeChatQuickReplyEntry.m"
MF_TWEAK_SOURCE="$MF_PROJECT_DIR/Tweak.xm"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWeChat quick-reply probe source test failed: $1" >&2
    exit 1
}

contains() {
    file=$1
    needle=$2
    label=$3
    grep -Fq "$needle" "$file" || fail "$label"
}

excludes() {
    file=$1
    needle=$2
    label=$3
    if grep -Fq "$needle" "$file"; then
        fail "$label"
    fi
}

count_exactly() {
    file=$1
    needle=$2
    expected=$3
    label=$4
    actual=$(grep -Fc "$needle" "$file" || true)
    [ "$actual" -eq "$expected" ] ||
        fail "$label (expected $expected, found $actual)"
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

assert_wechat_platform_dispatch() {
    file=$1
    awk '
        index($0, "case MFQuickReplyPlatformWeChat:") > 0 {
            if (found) exit 1
            found = 1
            stage = 1
            next
        }
        stage > 0 && $0 ~ /^[[:space:]]*$/ { next }
        stage == 1 {
            if (index($0, "[[MFWeChatQuickReplyEntry sharedProbe] start];") == 0) exit 1
            stage = 2
            next
        }
        stage == 2 {
            if ($0 !~ /^[[:space:]]*break;[[:space:]]*$/) exit 1
            stage = 3
        }
        END { if (!found || stage != 3) exit 1 }
    ' "$file" || fail \
        "WeChat adapter startup must be isolated in its platform case"
}

assert_log_formats_exclude_sensitive_values() {
    file=$1
    awk '
        index($0, "NSLog(") > 0 { in_log = 1; entry = $0 }
        in_log && index($0, "NSLog(") == 0 { entry = entry " " $0 }
        in_log && index($0, ");") > 0 {
            lower = tolower(entry)
            if (lower ~ /(conversation|contact|message|content|body|text|user|session|avatar)=%@/) {
                exit 1
            }
            in_log = 0
            entry = ""
        }
    ' "$file" || fail \
        "logs must not interpolate raw conversation, contact, message, content, user, session, or avatar values"
}

[ -f "$MF_PROBE_HEADER" ] || fail "probe header is missing"
[ -f "$MF_PROBE_SOURCE" ] || fail "probe source is missing"

# Integration is deliberately narrow: the probe is linked once and starts once,
# only inside the existing non-SpringBoard branch for the exact WeChat process.
count_exactly "$MF_MAKEFILE" "QuickReply/WeChat/MFWeChatQuickReplyEntry.m" 1 \
    "Makefile must link exactly one probe implementation"
count_exactly "$MF_TWEAK_SOURCE" '#import "QuickReply/WeChat/MFWeChatQuickReplyEntry.h"' 1 \
    "Tweak must import the probe exactly once"
count_exactly "$MF_TWEAK_SOURCE" \
    '[[MFWeChatQuickReplyEntry sharedProbe] start];' 1 \
    "Tweak must have exactly one probe startup call"
assert_wechat_platform_dispatch "$MF_TWEAK_SOURCE"
assert_sequence "$MF_TWEAK_SOURCE" \
    'if (![bundleIdentifier isEqualToString:@"com.apple.springboard"]) {' \
    'case MFQuickReplyPlatformWeChat:' \
    '[[MFWeChatQuickReplyEntry sharedProbe] start];' \
    "WeChat adapter startup must remain inside the non-SpringBoard platform dispatch"
contains "$MF_PROBE_SOURCE" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "probe must use centralized platform process identity"
contains "$MF_PROBE_SOURCE" 'MFQuickReplyPlatformWeChat' \
    "probe must request exact WeChat process identity"
assert_sequence "$MF_PROBE_SOURCE" \
    '- (void)start {' \
    'MFQuickReplyCurrentProcessMatchesPlatform(' \
    'MFQuickReplyPlatformWeChat)) {' \
    "probe start must independently enforce exact process identity"
assert_sequence "$MF_PROBE_SOURCE" \
    'BOOL producerStarted = [[MFWeChatLiveDisplayProducer sharedProducer] start];' \
    'if (!producerStarted)' \
    'MFPrivateABIInstallHook(@"wechat-quick-reply-entry", controllerClass, didAppear,' \
    "runtime observer hook must follow producer readiness"
for obsolete in MFWeChatBundleIdentifier CFBundleShortVersionString \
                CFBundleVersion 'version=%@' 'build=%@'; do
    excludes "$MF_PROBE_SOURCE" "$obsolete" \
        "probe must not retain version/build startup token $obsolete"
done
contains "$MF_PROBE_SOURCE" 'processIdentity=1 capabilityDiscovery=started versionRead=0' \
    "probe startup log must state versionless capability discovery"
contains "$MF_PROBE_SOURCE" 'stage=runtime-observer observerOnly=0 privateInvocation=1' \
    "runtime observer startup must not claim observation-only semantics"
excludes "$MF_PROBE_HEADER" 'exact installed WeChat build' \
    "probe header must describe capability discovery without an App build gate"

# The production probe has a bounded runtime-observer stage after producer readiness.
# Capability inventory remains metadata-only; the lifecycle hook must be exact and
# must forward the original implementation before observation.
contains "$MF_PROBE_SOURCE" "class_getInstanceMethod" \
    "capability inventory must inspect instance-method ABI"
contains "$MF_PROBE_SOURCE" "class_getClassMethod" \
    "capability inventory must inspect class-method ABI"
contains "$MF_PROBE_SOURCE" "method_getTypeEncoding" \
    "capability inventory must record the method encoding before any future hook"
contains "$MF_PROBE_SOURCE" "method_getNumberOfArguments" \
    "capability inventory must record the ABI argument count"
contains "$MF_PROBE_SOURCE" "method_getImplementation" \
    "capability inventory must identify the current implementation"
contains "$MF_PROBE_SOURCE" "MFPrivateABIInstallHook(@\"wechat-quick-reply-entry\", controllerClass, didAppear" \
    "runtime observer must install only the exact viewDidAppear hook"
contains "$MF_PROBE_SOURCE" "MFWeChatOriginalViewDidAppear(controller, selector, animated);" \
    "runtime observer must forward the original lifecycle call"
contains "$MF_PROBE_SOURCE" "dladdr" \
    "capability inventory must identify the implementation image"

for forbidden in \
    MSHookFunction \
    method_setImplementation \
    method_exchangeImplementations \
    class_replaceMethod \
    class_addMethod \
    objc_msgSend \
    method_invoke \
    performSelector \
    NSInvocation \
    rebind_symbols \
    '%hook' \
    '%orig'
do
    excludes "$MF_PROBE_SOURCE" "$forbidden" \
        "Stage-A probe must not invoke or swizzle private behavior: $forbidden"
done

# No navigation/open/send path is legal in the observation-only stage.  Static
# selector names in the candidate inventory are allowed; executable UIKit and
# message mutation APIs are not.
for forbidden in \
    openURL \
    openBundleIdentifier \
    pushViewController \
    popViewController \
    presentViewController \
    dismissViewController \
    sendMessage \
    SendMessage \
    SendMsg \
    addMessage
do
    excludes "$MF_PROBE_SOURCE" "$forbidden" \
        "observer-only probe contains a navigation/message mutation API: $forbidden"
done

for selector in \
    'p_notifyNewMsg:withNotifyFlag:' \
    'OnAddMsgListForSession:NotifyUsrName:' \
    'ChangeSessionUnReadCount:to:' \
    'OnUnReadCountChange:' \
    'AddOrModifySession:targetContactUserName:withNotifyFlag:immediateRefresh:' \
    'onSessionChanged:' \
    'onNewMsgArriving:NotifyFlag:'
do
    contains "$MF_PROBE_SOURCE" "$selector" \
        "foreground unread event candidate must be inventoried: $selector"
done

# The probe must not read a database, object ivars/KVC, or message-body getters.
# It may only inspect Method metadata and the public UIKit hierarchy.
for forbidden in \
    sqlite3_ \
    WCDB \
    FMDatabase \
    MMDB \
    NSPersistentStore \
    NSManagedObjectContext \
    object_getIvar \
    valueForKey: \
    dictionaryWithContentsOfFile \
    writeToFile: \
    m_nsContent \
    messageContent \
    msgContent \
    contentText \
    conversationIdentifier
do
    excludes "$MF_PROBE_SOURCE" "$forbidden" \
        "probe must not access DB, ivars/KVC, or conversation/message content: $forbidden"
done

# Diagnostic output is schema/ABI-only.  No raw identity/content value may be
# interpolated or bridged out of process.
assert_log_formats_exclude_sensitive_values "$MF_PROBE_SOURCE"
contains "$MF_PROBE_SOURCE" "observerOnly=1 privateInvocation=0" \
    "capability inventory logs must identify the read-only contract"
contains "$MF_PROBE_SOURCE" \
    "stage=runtime-observer observerOnly=0 privateInvocation=1 contentCaptured=0" \
    "runtime observer diagnostics must explicitly declare its hook contract"
excludes "$MF_PROBE_SOURCE" "%p" \
    "completed Stage-A diagnostics must not expose raw object addresses"
for forbidden in \
    MFInterprocessBridgeCore \
    publishEventDictionary \
    CFMessagePort \
    CPDistributedMessagingCenter \
    NSDistributedNotificationCenter
do
    excludes "$MF_PROBE_SOURCE" "$forbidden" \
        "Stage-A diagnostic data must not leave the WeChat process: $forbidden"
done

# Stage-A hierarchy evidence is already complete.  The next diagnostic package
# must not leave a 4 Hz UIKit sampler or raw UI identity logger running.
for forbidden in \
    NSTimer \
    UIApplication \
    connectedScenes \
    hierarchy-change \
    MFWeChatProbeHierarchySnapshot \
    MFWeChatProbeObjectToken \
    startSamplingIfNeeded
do
    excludes "$MF_PROBE_SOURCE" "$forbidden" \
        "completed Stage-A hierarchy sampler must be removed: $forbidden"
done
contains "$MF_PROBE_SOURCE" 'self.capabilityScanSequence += 1;' \
    "capability inventory must expose a bounded scan sequence"

# The inventory neither throws explicitly nor mutates SpringBoard/small-window
# business state.
excludes "$MF_PROBE_SOURCE" "@throw" \
    "probe exceptions must never escape into the host App"
for forbidden in \
    SpringBoard \
    MFSmallWindow \
    MFFlymeWindow \
    MFSceneSession \
    MFApplicationLifecycleStore \
    CFPreferences
do
    excludes "$MF_PROBE_SOURCE" "$forbidden" \
        "WeChat probe must not mutate SpringBoard/small-window business state: $forbidden"
done

echo "MFWeChat quick-reply probe source tests passed"
