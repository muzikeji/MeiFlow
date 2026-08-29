#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_D1_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatOneShotActivationProbe.h"
MF_D1_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatOneShotActivationProbe.m"
MF_PASSIVE_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyPassiveNavigationProbe.h"
MF_PASSIVE_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyPassiveNavigationProbe.m"
MF_ADAPTER_HEADER="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.h"
MF_ADAPTER_SOURCE="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.m"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFWeChat one-shot activation probe source test failed: $1" >&2
    exit 1
}

contains() {
    file=$1
    needle=$2
    label=$3
    grep -Fq -- "$needle" "$file" || fail "$label"
}

excludes() {
    file=$1
    needle=$2
    label=$3
    if grep -Fq -- "$needle" "$file"; then
        fail "$label"
    fi
}

count_exactly() {
    file=$1
    needle=$2
    expected=$3
    label=$4
    actual=$(grep -Fc -- "$needle" "$file" || true)
    [ "$actual" -eq "$expected" ] ||
        fail "$label (expected $expected, found $actual)"
}

assert_sequence() {
    file=$1
    first=$2
    second=$3
    third=$4
    fourth=$5
    label=$6
    awk -v first="$first" -v second="$second" \
        -v third="$third" -v fourth="$fourth" '
        stage == 0 && index($0, first) > 0 { stage = 1; next }
        stage == 1 && index($0, second) > 0 { stage = 2; next }
        stage == 2 && index($0, third) > 0 { stage = 3; next }
        stage == 3 && index($0, fourth) > 0 { stage = 4 }
        END { if (stage != 4) exit 1 }
    ' "$file" || fail "$label"
}

assert_sequence_five() {
    file=$1
    first=$2
    second=$3
    third=$4
    fourth=$5
    fifth=$6
    label=$7
    awk -v first="$first" -v second="$second" \
        -v third="$third" -v fourth="$fourth" -v fifth="$fifth" '
        stage == 0 && index($0, first) > 0 { stage = 1; next }
        stage == 1 && index($0, second) > 0 { stage = 2; next }
        stage == 2 && index($0, third) > 0 { stage = 3; next }
        stage == 3 && index($0, fourth) > 0 { stage = 4; next }
        stage == 4 && index($0, fifth) > 0 { stage = 5 }
        END { if (stage != 5) exit 1 }
    ' "$file" || fail "$label"
}

assert_exact_short_invocation() {
    file=$1
    awk '
        index($0, "invokeShortPush(manager,") > 0 {
            if (found) exit 1
            found = 1
            inside = 1
        }
        inside { invocation = invocation $0 }
        inside && index($0, ");") > 0 {
            inside = 0
            gsub(/[[:space:]]/, "", invocation)
        }
        END {
            expected = "invokeShortPush(manager,selector,targetContact,navigationController,YES,nil);"
            if (!found || inside || invocation != expected) exit 1
        }
    ' "$file" || fail \
        "the sole private invocation must use short IMP with animated YES and nil jump"
}

assert_d1_log_keys_are_allowlisted() {
    file=$1
    awk '
        BEGIN {
            split("event phase sequence reason stage generation notification timeoutSeconds defaultArmed persistence main hostMatches fullHookAdmitted oneShotConsumed alreadyArmed listenerRemoved retryAllowed fallbackAttempted privateInvocation contentCaptured fieldRead managerClass managerToken contactClass contactToken currentContactClass currentContactToken targetContactClass targetContactToken targetAlive contactsDiffer navigationClass navigationToken windowClass windowToken sceneClass sceneToken stackCount topClass topToken topUnchangedSinceASettled topChanged topStillCurrent rootClassMatches topClassMatches animated jumpPresent weakAnchors bounded beforeStackCount settledStackCount noLaterPushObserved hookAdmitted verifiedDockEligible classAvailable shortMethodAvailable shortTypes shortArgs shortOwner shortImage shortOffset expectedShortOffset sixMethodAvailable sixTypes sixArgs sixOwner sixImage sixOffset expectedSixOffset shortContractMatched shortImplementationImage shortImplementationOffset sixArgumentContractMatched sixArgumentImplementationImage sixArgumentImplementationOffset fullHookStillAdmitted staticShortForwardingVerified invocationReturned exceptionCaught managerSame navigationSame windowSame sceneSame activeFullSequenceObserved expectedActiveSequence observedLatestSequence delayMilliseconds accepted managerAlive navigationAlive stackDidNotGrow noInterveningFullPush armDelayMilliseconds", keys, " ")
            for (i in keys) allowed[keys[i]] = 1
        }
        index($0, "[MeiFlow] quick-reply-d1 event=") > 0 {
            found += 1
            count = split($0, fields, " ")
            for (i = 1; i <= count; i += 1) {
                equals = index(fields[i], "=")
                if (equals == 0) continue
                key = substr(fields[i], 1, equals - 1)
                gsub(/^[^A-Za-z]+/, "", key)
                if (!allowed[key]) exit 1
            }
        }
        END { if (found != 14) exit 1 }
    ' "$file" || fail \
        "D1 logs must contain only approved bounded metadata fields"
}

assert_adapter_gate_is_value_only() {
    file=$1
    awk '
        index($0, "- (BOOL)isVerifiedDockEligibleNativeConversationObject:") > 0 {
            if (found) exit 1
            found = 1
            inside = 1
        }
        inside {
            body = body $0 "\n"
            if (index($0, "objectToKey") > 0) object_to_key = 1
            if (index($0, "keyToObject") > 0) key_to_object = 1
            if (index($0, "conversationRegistry.snapshot") > 0) snapshot = 1
            if (index($0, "MFQuickReplyEvidenceStateVerified") > 0) verified = 1
            if (index($0, "MFQuickReplyDockEligibilityEligible") > 0) eligible = 1
        }
        inside && /^}/ {
            inside = 0
            completed = 1
        }
        END {
            if (!found || !completed || !object_to_key || !key_to_object ||
                !snapshot || !verified || !eligible) exit 1
            if (body ~ /(MFWeChatProbe|isChatroom|isBrand|m_ns|objc_msgSend|performSelector|NSInvocation|valueForKey|object_getIvar|sqlite|WCDB|FMDatabase)/) exit 1
        }
    ' "$file" || fail \
        "Adapter D1 admission must read only cached Verified+Eligible value evidence"
}

assert_stale_pre_arm_callback_is_direct_return() {
    file=$1
    awk '
        index($0, "if (sequence <= self.armBaselineSequence) {") > 0 {
            if (found) exit 1
            found = 1
            awaiting_return = 1
            next
        }
        awaiting_return && $0 ~ /^[[:space:]]*$/ { next }
        awaiting_return {
            if ($0 !~ /^[[:space:]]*return;[[:space:]]*$/) exit 1
            awaiting_return = 0
            awaiting_close = 1
            next
        }
        awaiting_close && $0 ~ /^[[:space:]]*$/ { next }
        awaiting_close {
            if ($0 !~ /^[[:space:]]*}[[:space:]]*$/) exit 1
            awaiting_close = 0
            completed = 1
        }
        END {
            if (!found || !completed || awaiting_return || awaiting_close)
                exit 1
        }
    ' "$file" || fail \
        "a pre-arm stale settled callback must directly return without state mutation or consumption"
}

[ -f "$MF_D1_HEADER" ] || fail "D1 header is missing"
[ -f "$MF_D1_SOURCE" ] || fail "D1 implementation is missing"
[ -f "$MF_PASSIVE_HEADER" ] || fail "passive probe header is missing"
[ -f "$MF_PASSIVE_SOURCE" ] || fail "passive probe source is missing"
[ -f "$MF_ADAPTER_HEADER" ] || fail "WeChat adapter header is missing"
[ -f "$MF_ADAPTER_SOURCE" ] || fail "WeChat adapter source is missing"

# Integration is deliberately process-local: one implementation is linked and
# the existing exact full-Push observer is the sole source of D1 candidates.
count_exactly "$MF_MAKEFILE" \
    "QuickReply/MFWeChatOneShotActivationProbe.m" 1 \
    "Makefile must link exactly one D1 implementation"
count_exactly "$MF_PASSIVE_SOURCE" \
    '#import "MFWeChatOneShotActivationProbe.h"' 1 \
    "the passive probe must import D1 exactly once"
count_exactly "$MF_PASSIVE_SOURCE" \
    'observeSettledUserNavigationWithSequence:' 1 \
    "only one returned-native-navigation path may feed D1"
contains "$MF_PASSIVE_HEADER" \
    '- (BOOL)isD1FullNavigationHookCurrentlyAdmitted;' \
    "D1 needs a call-time full-hook admission recheck"

# D1 is inert by default. Only the exact one-use Darwin diagnostic arm can
# admit A/B/A collection, and the notification callback itself only hops to
# main before the exact host/build/current-hook gates run.
contains "$MF_D1_SOURCE" \
    'CFSTR("com.xcode.meiflow.quickreply.d1.arm")' \
    "D1 arm notification name must be exact and versioned"
contains "$MF_D1_SOURCE" \
    'MFQRD1ArmTimeToLive = 120.0' \
    "D1 arm must expire after a fixed 120 seconds"
contains "$MF_D1_SOURCE" \
    '@property (nonatomic, assign) BOOL diagnosticArmed;' \
    "D1 must default to an explicit in-memory armed bit"
contains "$MF_D1_SOURCE" \
    '@property (nonatomic, assign) uint64_t armBaselineSequence;' \
    "each explicit arm must own a full-Push sequence baseline"
contains "$MF_D1_SOURCE" \
    'defaultArmed=0 persistence=0' \
    "startup diagnostics must state the default-off nonpersistent contract"
assert_sequence "$MF_D1_SOURCE" \
    'static void MFQRD1ArmNotificationCallback(' \
    'dispatch_async(dispatch_get_main_queue(), ^{' \
    '[probe handleArmNotificationOnMainThread];' \
    '- (void)handleArmNotificationOnMainThread {' \
    "the Darwin callback may only transfer the arm decision to main"
assert_sequence_five "$MF_D1_SOURCE" \
    '- (void)handleArmNotificationOnMainThread {' \
    'NSParameterAssert(NSThread.isMainThread);' \
    'BOOL hostMatches = [self hostMatches];' \
    'isD1FullNavigationHookCurrentlyAdmitted' \
    'self.diagnosticArmed = YES;' \
    "main-thread exact-host and live-hook gates must precede arm acceptance"
assert_sequence "$MF_D1_SOURCE" \
    '[self resetPatternAnchors];' \
    'self.armBaselineSequence = atomic_load_explicit(' \
    'memory_order_acquire);' \
    'self.diagnosticArmed = YES;' \
    "arm acceptance must synchronously snapshot the latest full-Push sequence before becoming armed"
assert_sequence "$MF_D1_SOURCE" \
    'self.diagnosticArmed = YES;' \
    '[self removeArmListener];' \
    'MFQRD1ArmTimeToLive * NSEC_PER_SEC' \
    'strongSelf.oneShotConsumed = YES;' \
    "an accepted arm must be one-use and expire consumed"
assert_sequence "$MF_D1_SOURCE" \
    '- (void)observeSettledUserNavigationWithSequence:' \
    'self.oneShotConsumed || !self.diagnosticArmed ||' \
    'return;' \
    'BOOL baseMatches =' \
    "unarmed, expired, consumed, or active D1 must not accumulate A/B/A"
assert_sequence "$MF_D1_SOURCE" \
    'self.oneShotConsumed || !self.diagnosticArmed ||' \
    'if (sequence <= self.armBaselineSequence) {' \
    'return;' \
    'UIWindow *currentWindow = nil;' \
    "pre-arm settled callbacks must be rejected before candidate evaluation"
assert_stale_pre_arm_callback_is_direct_return "$MF_D1_SOURCE"
assert_sequence "$MF_D1_SOURCE" \
    'if (self.patternStage == MFQRD1PatternStageWaitingForFirstA) {' \
    'if (sequence != self.armBaselineSequence + 1) {' \
    '[self consumeWithReason:@"first-post-arm-sequence-gap"' \
    'self.managerAnchor = manager;' \
    "the first accepted A must be exactly the first full Push after arm"
for forbidden in \
    NSUserDefaults CFPreferences writeToFile writeToURL \
    setObject:forKey: synchronize
do
    excludes "$MF_D1_SOURCE" "$forbidden" \
        "D1 arm state must never persist: $forbidden"
done

# Exact WeChat process identity and both native forwarding contracts are pinned.
contains "$MF_D1_SOURCE" '#import "MFQuickReplyPlatform.h"' \
    "D1 must import centralized platform identity"
contains "$MF_D1_SOURCE" 'MFQuickReplyCurrentProcessMatchesPlatform(' \
    "D1 must use centralized platform process identity"
contains "$MF_D1_SOURCE" 'MFQuickReplyPlatformWeChat' \
    "D1 must request exact WeChat process identity"
contains "$MF_D1_SOURCE" '- (BOOL)hostMatches {' \
    "D1 must retain an independently reusable host helper"
for obsolete in MFQRD1WeChatBundleIdentifier MFQRD1WeChatVersion \
                MFQRD1WeChatBuild hostVersionMatches \
                CFBundleShortVersionString CFBundleVersion 8.0.75 \
                host-version; do
    excludes "$MF_D1_SOURCE" "$obsolete" \
        "D1 must not retain version admission token $obsolete"
done
excludes "$MF_D1_HEADER" 'version-pinned' \
    "D1 header must describe capability admission"
contains "$MF_D1_SOURCE" \
    '@"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:"' \
    "the invoked short selector must be exact"
contains "$MF_D1_SOURCE" '"v44@0:8@16@24B32@36"' \
    "short selector encoding must be exact"
contains "$MF_D1_SOURCE" \
    'MFQRD1ShortPushExpectedArgumentCount = 6' \
    "short selector argument count must be exact"
contains "$MF_D1_SOURCE" \
    'MFQRD1ShortPushExpectedImageOffset = 0x3d68c58' \
    "short selector image offset must be exact"
contains "$MF_D1_SOURCE" \
    '@"PushLogicControllerByContact:navigationController:animated:jumpToLocationNode:reuse:extraInfo:"' \
    "the statically verified six-argument forwarding selector must be exact"
contains "$MF_D1_SOURCE" '"v56@0:8@16@24B32@36B44@48"' \
    "six-argument forwarding encoding must be exact"
contains "$MF_D1_SOURCE" \
    'MFQRD1SixArgumentPushExpectedArgumentCount = 8' \
    "six-argument forwarding ABI count must be exact"
contains "$MF_D1_SOURCE" \
    'MFQRD1SixArgumentPushExpectedImageOffset = 0x3d69744' \
    "six-argument forwarding image offset must be exact"
count_exactly "$MF_D1_SOURCE" 'NSSelectorFromString(' 2 \
    "D1 may resolve only the short and six-argument forwarding selectors"
contains "$MF_D1_SOURCE" 'owner == targetClass' \
    "short selector must have the direct MMMsgLogicManager owner"
contains "$MF_D1_SOURCE" 'sixArgumentOwner == targetClass' \
    "six-argument selector must have the direct MMMsgLogicManager owner"
count_exactly "$MF_D1_SOURCE" \
    '[implementationImage isEqualToString:@"WeChat"]' 1 \
    "short implementation must resolve to the WeChat image"
count_exactly "$MF_D1_SOURCE" \
    '[sixArgumentImplementationImage isEqualToString:@"WeChat"]' 1 \
    "six-argument implementation must resolve to the WeChat image"
contains "$MF_D1_SOURCE" 'ptrauth_strip((const void *)implementation,' \
    "arm64e IMP evidence must strip PAC"
contains "$MF_D1_SOURCE" 'ptrauth_key_function_pointer' \
    "PAC stripping must use the function-pointer key"
contains "$MF_D1_SOURCE" \
    '(uintptr_t)address - (uintptr_t)info.dli_fbase' \
    "IMP admission must compare an ASLR-independent image offset"

# The full hooked selector is revalidated at the actual D1 call boundary. A
# missing/mismatched Substrate predecessor can never become D1 admission.
assert_sequence "$MF_PASSIVE_SOURCE" \
    'BOOL returnedOriginalMatchesPre =' \
    'BOOL verifiedInstalled = hookPublished &&' \
    'self.hookInstalled = verifiedInstalled;' \
    'setFullNavigationHookAdmission:verifiedInstalled' \
    "full-hook install admission must require the exact returned predecessor"
excludes "$MF_PASSIVE_SOURCE" 'setFullNavigationHookAdmission:YES' \
    "no unconditional full-hook D1 admission is allowed"
assert_sequence_five "$MF_PASSIVE_SOURCE" \
    '- (BOOL)isD1FullNavigationHookCurrentlyAdmitted {' \
    'strcmp(types, MFQRPushExpectedTypes) == 0' \
    'owner == targetClass' \
    'currentImplementation == (IMP)MFQRHookPushLogicController' \
    'MFQRPushExpectedImageOffset;' \
    "call-time admission must recheck full ABI, direct owner, live hook, and original image offset"
assert_sequence "$MF_D1_SOURCE" \
    'BOOL sixArgumentContractMatches =' \
    'BOOL fullHookStillAdmitted =' \
    'if (!shortContractMatches || !sixArgumentContractMatches ||' \
    'event=activation phase=before' \
    "short, six-argument, and current full-hook contracts must all gate invocation"

# Every A/B/A candidate must be a cached Verified+Eligible registry record.
# The call boundary repeats that value-only check for current A and target B.
contains "$MF_ADAPTER_HEADER" \
    '- (BOOL)isVerifiedDockEligibleNativeConversationObject:' \
    "Adapter must expose the narrow cached-evidence admission"
assert_adapter_gate_is_value_only "$MF_ADAPTER_SOURCE"
count_exactly "$MF_D1_SOURCE" \
    'isVerifiedDockEligibleNativeConversationObject:' 4 \
    "D1 must check every candidate plus call-time current and target eligibility"
assert_sequence "$MF_D1_SOURCE" \
    'noLaterPushObserved &&' \
    'isVerifiedDockEligibleNativeConversationObject:contact' \
    '- (void)logPatternProgress:' \
    '- (void)attemptActivationForSequence:' \
    "candidate admission must consume cached eligibility before any pattern progress"
assert_sequence "$MF_D1_SOURCE" \
    'currentContact == self.firstContactAnchor &&' \
    'isVerifiedDockEligibleNativeConversationObject:currentContact' \
    'isVerifiedDockEligibleNativeConversationObject:targetContact' \
    'navigationController != nil' \
    "call-time current A and target B must both remain Verified+Eligible"
for forbidden in \
    MFWeChatConversationKindProbe MFWeChatDockEligibilityProbe \
    MFWeChatProbeConversationKind MFWeChatProbeDockEligibility \
    isChatroom isBrand m_nsUsrName m_nsNickName
do
    excludes "$MF_D1_SOURCE" "$forbidden" \
        "D1 must not invoke or name a kind/brand/identity getter: $forbidden"
done

# A/B/A is three contiguous user-native list(1)->chat(2) observations with
# animated YES, nil jump, the same manager/nav/window/scene, A1==A2, and B!=A.
for weak_anchor in \
    '@property (nonatomic, weak) id managerAnchor;' \
    '@property (nonatomic, weak) id firstContactAnchor;' \
    '@property (nonatomic, weak) id targetContactAnchor;' \
    '@property (nonatomic, weak) id navigationAnchor;' \
    '@property (nonatomic, weak) UIWindow *windowAnchor;' \
    '@property (nonatomic, weak) UIWindowScene *sceneAnchor;'
do
    contains "$MF_D1_SOURCE" "$weak_anchor" \
        "D1 native anchors must be weak: $weak_anchor"
done
contains "$MF_D1_SOURCE" 'MFQRD1ExpectedListStackCount = 1' \
    "each native candidate must begin at list stack 1"
contains "$MF_D1_SOURCE" 'MFQRD1ExpectedChatStackCount = 2' \
    "each native candidate must settle at chat stack 2"
contains "$MF_D1_SOURCE" '@"NewMainFrameViewController"' \
    "candidate root class must be the verified list controller"
contains "$MF_D1_SOURCE" '@"BaseMsgContentViewController"' \
    "candidate settled-top class must be the verified chat controller"
count_exactly "$MF_D1_SOURCE" \
    '.viewControllers.firstObject;' 1 \
    "D1 must read the real navigation-stack root object exactly once"
count_exactly "$MF_D1_SOURCE" \
    '.topViewController;' 1 \
    "D1 must read the real navigation-stack top object exactly once"
assert_sequence "$MF_D1_SOURCE" \
    'static UIViewController *MFQRD1NavigationRoot(id navigationController) {' \
    '![navigationController isKindOfClass:UINavigationController.class]' \
    'return ((UINavigationController *)navigationController)' \
    '.viewControllers.firstObject;' \
    "the root helper must return the real first stack object"
assert_sequence "$MF_D1_SOURCE" \
    'static UIViewController *MFQRD1NavigationTop(id navigationController) {' \
    '![navigationController isKindOfClass:UINavigationController.class]' \
    'return ((UINavigationController *)navigationController)' \
    '.topViewController;' \
    "the top helper must return the real current stack object"
assert_sequence "$MF_D1_SOURCE" \
    'UIViewController *root = MFQRD1NavigationRoot(navigationController);' \
    '[root isKindOfClass:listControllerClass]' \
    '[top isKindOfClass:chatControllerClass]' \
    'isVerifiedDockEligibleNativeConversationObject:contact' \
    "candidate admission must use real root/top objects and subclass-aware gates"
assert_sequence "$MF_D1_SOURCE" \
    'UIViewController *currentRoot = MFQRD1NavigationRoot(' \
    '[currentRoot isKindOfClass:listControllerClass]' \
    '[currentTop isKindOfClass:chatControllerClass]' \
    'if (!preconditionsMatch) {' \
    "call-time admission must repeat subclass-aware root/top gates"
assert_sequence "$MF_D1_SOURCE" \
    'UIViewController *settledRoot =' \
    '[settledRoot isKindOfClass:settledListControllerClass]' \
    '[settledTop isKindOfClass:settledChatControllerClass]' \
    'rootClassMatches && topClassMatches && topChanged' \
    "settled acceptance must repeat subclass-aware root/top gates"
count_exactly "$MF_D1_SOURCE" 'isKindOfClass:listControllerClass' 3 \
    "candidate, call-time, and bounded-diagnostic list checks must remain subclass-aware"
count_exactly "$MF_D1_SOURCE" 'isKindOfClass:chatControllerClass' 3 \
    "candidate, call-time, and bounded-diagnostic chat checks must remain subclass-aware"
count_exactly "$MF_D1_SOURCE" \
    'isKindOfClass:settledListControllerClass' 1 \
    "settled list gate must remain subclass-aware"
count_exactly "$MF_D1_SOURCE" \
    'isKindOfClass:settledChatControllerClass' 1 \
    "settled chat gate must remain subclass-aware"
contains "$MF_D1_SOURCE" \
    'managerClass != Nil && object_getClass(manager) == managerClass' \
    "manager exact-class gate must remain intact"
contains "$MF_D1_SOURCE" \
    'contactClass != Nil && object_getClass(contact) == contactClass' \
    "contact exact-class gate must remain intact"
contains "$MF_D1_SOURCE" \
    'manager != nil && object_getClass(manager) == managerClass' \
    "call-time manager exact-class gate must remain intact"
contains "$MF_D1_SOURCE" \
    'targetContact != nil && object_getClass(targetContact) == contactClass' \
    "call-time target contact exact-class gate must remain intact"
contains "$MF_D1_SOURCE" \
    'object_getClass(currentContact) == contactClass' \
    "call-time current contact exact-class gate must remain intact"
if grep -Eq 'object_getClass\([^)]*(root|Root|top|Top)' "$MF_D1_SOURCE"; then
    fail "navigation controller admission must never exact-match a root/top runtime class"
fi
for source in "$MF_D1_HEADER" "$MF_D1_SOURCE" \
              "$MF_PASSIVE_HEADER" "$MF_PASSIVE_SOURCE"
do
    for forbidden in \
        NSKVONotifying_ beforeTopClass hasPrefix: containsString: rangeOfString:
    do
        excludes "$source" "$forbidden" \
            "controller admission must not use a KVO-name or exact-class shortcut: $forbidden"
    done
done
contains "$MF_D1_SOURCE" 'BOOL baseMatches = animated && !jumpWasPresent &&' \
    "candidate admission must prove animated YES and absent jump"
contains "$MF_D1_SOURCE" 'noLaterPushObserved &&' \
    "each candidate must reject an intervening full Push"
contains "$MF_D1_SOURCE" 'sequence != self.lastPatternSequence + 1' \
    "A/B/A full-Push sequences must be contiguous"
assert_sequence "$MF_D1_SOURCE" \
    'self.patternStage = MFQRD1PatternStageWaitingForB;' \
    'if (sequence != self.lastPatternSequence + 1)' \
    'contact == firstContact' \
    'self.patternStage = MFQRD1PatternStageWaitingForSecondA;' \
    "first A must be followed by a distinct contiguous B"
assert_sequence "$MF_D1_SOURCE" \
    'self.patternStage = MFQRD1PatternStageWaitingForSecondA;' \
    'if (contact != self.firstContactAnchor)' \
    'event=activation-armed' \
    'attemptActivationForSequence:sequence' \
    "B must be followed by the same A before one activation is armed"
assert_sequence "$MF_D1_SOURCE" \
    'BOOL sharedAnchorsMatch = manager == self.managerAnchor &&' \
    'navigationController == self.navigationAnchor &&' \
    'currentWindow == self.windowAnchor &&' \
    'currentScene == self.sceneAnchor;' \
    "all three user-native candidates must share manager/nav/window/scene"
for stage in first-a target-b second-a
do
    count_exactly "$MF_D1_SOURCE" "@\"$stage\"" 1 \
        "the A/B/A pattern stage must be emitted exactly once: $stage"
done

# The attempt is consumed before its 100 ms arm check; weak current anchors,
# current top, and the global full-Push sequence are rechecked before calling.
assert_sequence_five "$MF_D1_SOURCE" \
    'self.oneShotConsumed = YES;' \
    '__weak id weakCurrentContact = contact;' \
    'MFQRD1ActivationArmDelay * NSEC_PER_SEC' \
    'latestSequence != sequence' \
    '[strongSelf attemptActivationForSequence:sequence' \
    "the one attempt must arm from weak state only after no-intervening revalidation"
contains "$MF_D1_SOURCE" \
    'currentTop != nil && currentTop == observedCurrentTop' \
    "the call boundary must preserve the third-A settled top object"
contains "$MF_D1_SOURCE" \
    'targetContact != nil && object_getClass(targetContact) == contactClass' \
    "the target B weak anchor must still be alive and exact at call time"
contains "$MF_D1_SOURCE" \
    'targetContact != currentContact' \
    "the active target must remain distinct from current A"

# There is one typed private call site. It invokes only the short selector,
# fixes animated to YES and jump to nil, and cannot fall back to the inspected
# six-argument or full selectors.
count_exactly "$MF_D1_SOURCE" 'invokeShortPush(' 1 \
    "D1 must have exactly one private activation call site"
assert_exact_short_invocation "$MF_D1_SOURCE"
assert_sequence_five "$MF_D1_SOURCE" \
    'event=activation phase=before' \
    'self.activationInvocationInProgress = YES;' \
    'invokeShortPush(manager,' \
    '} @finally {' \
    'self.activationInvocationInProgress = NO;' \
    "the active reentrancy guard must cover exactly the short invocation"
excludes "$MF_D1_SOURCE" 'sixArgumentImplementation(' \
    "the six-argument selector is verification-only and must never be called"
excludes "$MF_D1_SOURCE" 'extraInfo =' \
    "D1 must not construct or reuse extraInfo"
excludes "$MF_D1_SOURCE" 'completion' \
    "D1 must not construct, copy, retain, or invoke completion"
for forbidden in objc_msgSend method_invoke performSelector NSInvocation
do
    excludes "$MF_D1_SOURCE" "$forbidden" \
        "D1 must not have an alternate dynamic invocation path: $forbidden"
done

# The active full-Push caused by the short route is tagged before the passive
# original and cannot recursively feed the A/B/A state machine. No additional
# full Push may intervene through returned or settled validation.
assert_sequence "$MF_PASSIVE_SOURCE" \
    'BOOL diagnosticActivation = outermost &&' \
    'isActivationInvocationInProgress' \
    'noteFullNavigationSequence:sequence' \
    'MFQRPushLogicControllerIMP original =' \
    "active-call tagging and sequence publication must precede the full original"
assert_sequence_five "$MF_PASSIVE_SOURCE" \
    'BOOL settledDiagnosticActivation = diagnosticActivation;' \
    'if (!settledDiagnosticActivation &&' \
    '!settledExistingSurfaceActivation) {' \
    'observeSettledUserNavigationWithSequence:' \
    '} @catch (__unused NSException *exception) {' \
    "active diagnostic or connector full-Push must not recursively become a user D1 candidate"
contains "$MF_D1_SOURCE" 'expectedActiveSequence = sequence + 1' \
    "the short route must cause exactly one expected active full Push"
contains "$MF_D1_SOURCE" \
    'returnedLatestSequence == expectedActiveSequence' \
    "returned validation must reject a missing or additional full Push"
contains "$MF_D1_SOURCE" \
    'settledLatestSequence == expectedActiveSequence' \
    "settled validation must reject an intervening full Push"

# Before/returned/settled diagnostics are bounded metadata only. Native
# objects are represented by weak, randomized, capped process-local tokens.
assert_d1_log_keys_are_allowlisted "$MF_D1_SOURCE"
count_exactly "$MF_D1_SOURCE" 'event=activation phase=before' 1 \
    "D1 must emit one before format"
count_exactly "$MF_D1_SOURCE" 'event=activation phase=returned' 1 \
    "D1 must emit one returned format"
count_exactly "$MF_D1_SOURCE" 'event=activation phase=settled' 1 \
    "D1 must emit one settled format"
contains "$MF_D1_SOURCE" 'retryAllowed=0 fallbackAttempted=0' \
    "D1 rejection/activation logs must declare no retry or fallback"
contains "$MF_D1_SOURCE" 'NSPointerFunctionsWeakMemory' \
    "diagnostic token keys must not retain host objects"
contains "$MF_D1_SOURCE" 'NSPointerFunctionsObjectPointerPersonality' \
    "diagnostic tokens must use pointer identity without host equality/hash"
contains "$MF_D1_SOURCE" 'MFQRD1MaximumObjectTokenCount = 64' \
    "D1 token allocation must be hard bounded"
contains "$MF_D1_SOURCE" 'arc4random()' \
    "D1 tokens must carry a per-process random prefix"
excludes "$MF_D1_SOURCE" '%p' \
    "D1 logs must not expose raw pointers"
for raw_field in \
    'manager=%@' 'contact=%@' 'currentContact=%@' 'targetContact=%@' \
    'navigation=%@' 'window=%@' 'scene=%@' 'message=%@' 'content=%@' \
    'username=%@' 'name=%@'
do
    excludes "$MF_D1_SOURCE" "$raw_field" \
        "D1 logs contain a raw identity/content field: $raw_field"
done

# Hard boundary: D1 may read the already-mounted UIKit nav/window/scene only.
# It cannot create/open a Scene or window, mutate SmallWindow state, read DB or
# private fields, send content, add another hook, or cross an IPC boundary.
for forbidden in \
    openURL openBundleIdentifier requestSceneSessionActivation \
    requestSceneSessionDestruction activateScene createScene connectScene \
    '[[UIWindow alloc]' 'new UIWindow' makeKeyAndVisible \
    pushViewController popViewController setViewControllers \
    presentViewController dismissViewController \
    MFSmallWindow SurfaceLease WorkspaceHandoff \
    valueForKey: valueForKeyPath: object_getIvar class_getInstanceVariable \
    ivar_getOffset sqlite3_ WCDB FMDatabase MMDB NSPersistentStore \
    NSManagedObjectContext dictionaryWithContentsOfFile \
    sendMessage SendMessage SendMsg AddMsg addMsg m_nsContent \
    messageContent msgContent contentText UIPasteboard \
    MSHookMessageEx MSHookFunction method_setImplementation \
    method_exchangeImplementations class_replaceMethod class_addMethod \
    MFInterprocessBridgeCore CFMessagePort CPDistributedMessagingCenter \
    NSDistributedNotificationCenter xpc_connection NSURLSession NSURLConnection \
    description debugDescription
do
    excludes "$MF_D1_SOURCE" "$forbidden" \
        "D1 crossed a forbidden behavior/data boundary: $forbidden"
done
excludes "$MF_D1_SOURCE" '#if 0' \
    "D1 safety or invocation contracts must not be hidden in disabled code"

echo "MFWeChat one-shot activation probe source tests passed"
