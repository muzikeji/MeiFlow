#!/bin/sh
set -eu

MF_TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
MF_PROJECT_DIR=$(dirname "$MF_TEST_DIR")
MF_TRANSPORT="$MF_PROJECT_DIR/QuickReply/MFQuickReplyTransport.m"
MF_COORDINATOR="$MF_PROJECT_DIR/QuickReply/MFQuickSessionDockCoordinator.m"
MF_AVATAR="$MF_PROJECT_DIR/QuickReply/MFWeChatAvatarProvider.m"
MF_CONNECTOR="$MF_PROJECT_DIR/QuickReply/MFWeChatExistingSurfaceConnector.m"
MF_ADAPTER="$MF_PROJECT_DIR/QuickReply/MFWeChatConversationAdapter.m"
MF_PROBE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyProbe.m"
MF_PASSIVE="$MF_PROJECT_DIR/QuickReply/MFWeChatQuickReplyPassiveNavigationProbe.m"
MF_SESSION_CONTEXT="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowSessionContext.m"
MF_SERVICE="$MF_PROJECT_DIR/SmallWindow/MFSmallWindowService.m"
MF_TWEAK="$MF_PROJECT_DIR/Tweak.xm"
MF_PROFILE="$MF_PROJECT_DIR/layout/Library/libSandy/MeiFlowQuickReply.plist"
MF_MAKEFILE="$MF_PROJECT_DIR/Makefile"

fail() {
    echo "MFQuickReply integration source test failed: $1" >&2
    exit 1
}

contains() {
    grep -Fq -- "$2" "$1" || fail "$3"
}

excludes() {
    if grep -Fq -- "$2" "$1"; then
        fail "$3"
    fi
}

count_exactly() {
    actual=$(grep -Fc -- "$2" "$1" || true)
    [ "$actual" -eq "$3" ] ||
        fail "$4 (expected $3, found $actual)"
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
    awk -v first="$first" -v second="$second" -v third="$third" \
        -v fourth="$fourth" -v fifth="$fifth" '
        stage == 0 && index($0, first) > 0 { stage = 1; next }
        stage == 1 && index($0, second) > 0 { stage = 2; next }
        stage == 2 && index($0, third) > 0 { stage = 3; next }
        stage == 3 && index($0, fourth) > 0 { stage = 4; next }
        stage == 4 && index($0, fifth) > 0 { stage = 5 }
        END { if (stage != 5) exit 1 }
    ' "$file" || fail "$label"
}

for file in "$MF_TRANSPORT" "$MF_COORDINATOR" "$MF_AVATAR" \
            "$MF_CONNECTOR" "$MF_ADAPTER" "$MF_PROBE" "$MF_PASSIVE" \
            "$MF_SESSION_CONTEXT" "$MF_SERVICE" "$MF_TWEAK" \
            "$MF_PROFILE" "$MF_MAKEFILE"
do
    [ -f "$file" ] || fail "required production file is missing: $file"
done

# Transport is a dedicated, versioned, strictly-shaped channel. Snapshot
# values are only opaque handles, bounded avatar bytes, counters and selection.
contains "$MF_TRANSPORT" 'CFSTR("com.xcode.meiflow.quickreply.ipc")' \
    "QuickReply must own a dedicated CFMessagePort"
contains "$MF_PROFILE" '<string>com.tencent.xin</string>' \
    "sandbox extension must be limited to the WeChat signing identifier"
excludes "$MF_PROFILE" '<string>WeChat</string>' \
    "sandbox extension must not confuse the process name with the signing identifier"
contains "$MF_PROFILE" '<string>com.xcode.meiflow.quickreply.ipc</string>' \
    "sandbox extension must expose only the QuickReply port"
contains "$MF_TRANSPORT" 'MFQuickReplyProtocolVersion = 1' \
    "transport protocol must remain explicitly versioned"
assert_sequence_five "$MF_TRANSPORT" \
    'MFQuickReplyWeChatBundleIdentifier =' \
    'MFQuickReplyWeChatVersion = @"8.0.75"' \
    'MFQuickReplyWeChatBuild = @"8.0.75.33"' \
    'MFQuickReplyWeChatProcessName = @"WeChat"' \
    'MFQuickReplyMaximumSnapshotItemCount = 32' \
    "transport must pin the inspected host before bounded snapshot state"
assert_sequence_five "$MF_TRANSPORT" \
    'MFQuickReplyDictionaryHasExactlyKeys(item, @[' \
    '@"opaqueHandle", @"avatarData", @"activationCount",' \
    '@"firstObservedSequence", @"selected"' \
    '[handles containsObject:handle]' \
    'selectedCount > 1' \
    "snapshot validation must enforce its exact five-field, deduplicated, single-selected schema"
contains "$MF_TRANSPORT" \
    'avatarData.length > MFQuickReplyMaximumAvatarBytes' \
    "each avatar payload must be bounded"
contains "$MF_TRANSPORT" \
    'MFQuickReplyMaximumSnapshotAvatarBytes - totalAvatarBytes' \
    "aggregate avatar bytes must be bounded before addition"
for forbidden in displayName userName username nickname messageContent \
                 messageText m_nsUsrName databasePath
do
    excludes "$MF_TRANSPORT" "$forbidden" \
        "transport schema must not contain identity or message field: $forbidden"
done

# Hello binds exact host/build + generation + client nonce and creates a server
# nonce. Every later operation must match all three session values.
assert_sequence_five "$MF_TRANSPORT" \
    'static CFDataRef MFQuickReplyHandleHello(' \
    'MFQuickReplyWeChatBundleIdentifier' \
    'MFQuickReplyWeChatVersion' \
    'MFQuickReplyWeChatBuild' \
    'MFQuickReplyServerNonce = NSUUID.UUID.UUIDString;' \
    "hello must bind exact WeChat identity before issuing the server nonce"
assert_sequence "$MF_TRANSPORT" \
    'MFQuickReplyServerAuthenticationMatches(' \
    'request[@"processGeneration"]' \
    'request[@"clientNonce"]' \
    'request[@"serverNonce"]' \
    "all authenticated operations must match generation and both nonces"
assert_sequence_five "$MF_TRANSPORT" \
    'MFQuickReplyServerPendingRequestIdentifier.length > 0' \
    'if (!found || selected)' \
    'MFQuickReplyServerPendingRequestIdentifier = requestIdentifier;' \
    'MFQuickReplyServerPendingExpiration = expiration;' \
    'MFQuickReplyServerPendingCompletion = [completion copy];' \
    "SpringBoard activation must be single-flight, present in snapshot and not already selected"
contains "$MF_TRANSPORT" \
    'timeToLive < MFQuickReplyMinimumActivationTTL' \
    "activation TTL must reject values below the supported range"
contains "$MF_TRANSPORT" \
    'timeToLive > MFQuickReplyMaximumActivationTTL' \
    "activation TTL must reject values above the supported range"
assert_sequence_five "$MF_TRANSPORT" \
    'NSObject *acknowledgementLock = [NSObject new];' \
    '__block BOOL acknowledgementConsumed = NO;' \
    'if (acknowledgementConsumed)' \
    'acknowledgementConsumed = YES;' \
    'MFQuickReplyClientTerminalRequestIdentifier =' \
    "client acknowledgement must be consumed at most once"
assert_sequence_five "$MF_TRANSPORT" \
    'BOOL duplicateTerminalAcknowledgement = NO;' \
    'MFQuickReplyServerTerminalRequestIdentifier' \
    'success == MFQuickReplyServerTerminalSuccess' \
    'MFQuickReplyServerTerminalReasonCode' \
    'if (duplicateTerminalAcknowledgement)' \
    "server must recognize only an exact cached terminal ACK replay"
assert_sequence_five "$MF_TRANSPORT" \
    'NSDate *terminalExpiration =' \
    'dateByAddingTimeInterval:1.0' \
    'MFQuickReplyServerTerminalRequestIdentifier =' \
    'MFQuickReplyServerPendingCompletion = nil;' \
    'MFQuickReplyDeliverServerCompletion(' \
    "the first ACK must cache terminal identity before consuming completion"
assert_sequence_five "$MF_TRANSPORT" \
    'static void MFQuickReplyClientAttemptTerminalAcknowledgement(' \
    'MFQuickReplyClientSendAcknowledgement(requestIdentifier,' \
    'MFQuickReplyClientActiveRequestIdentifier = nil;' \
    'if (attempt >= 3)' \
    'NSTimeInterval delay = attempt == 1 ? 0.20 : 0.60;' \
    "client must clear active only after accepted ACK and retry at most three times"
assert_sequence_five "$MF_TRANSPORT" \
    'BOOL terminalReplay = NO;' \
    'MFQuickReplyClientTerminalRequestIdentifier' \
    'if (terminalReplay)' \
    'MFQuickReplyClientAttemptTerminalAcknowledgement(requestIdentifier, 1);' \
    'return;' \
    "a duplicate fetch must replay the cached ACK without re-entering the native handler"
count_exactly "$MF_TRANSPORT" 'handler(opaqueHandle,' 1 \
    "one fetched request may enter the native handler at only one call site"
assert_sequence_five "$MF_TRANSPORT" \
    'MFQuickReplyClientTerminalRequestIdentifier =' \
    'MFQuickReplyClientTerminalSuccess = success;' \
    'MFQuickReplyClientTerminalReasonCode =' \
    'MFQuickReplyClientTerminalExpiration = expiresAt;' \
    'MFQuickReplyClientAttemptTerminalAcknowledgement(' \
    "native completion must cache terminal ACK state before the first send"

# Coordinator is platform-neutral value/UI glue: weak Presenter, no native
# contact object, no names, bounded avatar decode, and ACK-driven selection.
contains "$MF_COORDINATOR" \
    '@property (nonatomic, weak, nullable) MFFlymeWindowShellPresenter *presenter;' \
    "Coordinator must not retain the Presenter"
assert_sequence_five "$MF_COORDINATOR" \
    'handle.length == 0 || handle.length > 128' \
    'avatarData.length == 0 ||' \
    'avatarData.length > MFQuickReplyMaximumAvatarBytes' \
    '[seen containsObject:handle]' \
    'UIImage *image = [UIImage imageWithData:avatarData scale:1.0];' \
    'image == nil || image.CGImage == NULL' \
    "Coordinator must reject missing, oversized, duplicate or undecodable avatars"
assert_sequence_five "$MF_COORDINATOR" \
    'BOOL generationChanged =' \
    'self.pinnedHandle = nil;' \
    'self.pendingHandle = nil;' \
    'self.pendingRequestIdentifier = nil;' \
    'self.selectedHandle = nil;' \
    "a new client generation must clear every process-local Dock role"
contains "$MF_COORDINATOR" 'self.latestRemoteSelectedHandle = nil;' \
    "a new client generation must clear stale authoritative selection"
assert_sequence_five "$MF_COORDINATOR" \
    'NSString *remoteSelected = [self selectedHandleInItems:self.rawItems];' \
    'self.latestRemoteSelectedHandle = remoteSelected;' \
    'if (self.pendingHandle.length == 0)' \
    'self.selectedHandle = remoteSelected;' \
    '[self publishPresentationAnimated:' \
    "every snapshot must retain latest remote selection while pending freezes only the ring"
assert_sequence_five "$MF_COORDINATOR" \
    'self.pendingHandle.length > 0 ||' \
    '[handle isEqualToString:self.selectedHandle]' \
    'self.pendingHandle = handle;' \
    'enqueueActivationForOpaqueSessionHandle:handle' \
    'timeToLive:MFQuickSessionActivationTimeToLive' \
    "current selection and a pending request must no-op before one bounded command"
assert_sequence_five "$MF_COORDINATOR" \
    '![strongSelf.pendingRequestIdentifier' \
    'isEqualToString:completedRequestID]' \
    'strongSelf.pendingHandle = nil;' \
    'if (acknowledged && success)' \
    'strongSelf.selectedHandle = target;' \
    "only the exact successful ACK may move the selected ring"
assert_sequence_five "$MF_COORDINATOR" \
    'if (acknowledged && success)' \
    'strongSelf.selectedHandle = target;' \
    '} else {' \
    'strongSelf.latestRemoteSelectedHandle;' \
    '[strongSelf publishPresentationAnimated:YES];' \
    "negative ACK or timeout must restore the latest authoritative remote selection"
for forbidden in CContact MMMsgLogicManager WeChat QQ Douyin displayName \
                 userName username messageContent messageText
do
    excludes "$MF_COORDINATOR" "$forbidden" \
        "shared Coordinator must not contain platform-private or text field: $forbidden"
done
assert_sequence_five "$MF_COORDINATOR" \
    '- (void)detachPresenterIfCurrent:' \
    'self.presenter != presenter' \
    'presenter.quickSessionSelectionRequestHandler = nil;' \
    'presenter.quickSessionPinRequestHandler = nil;' \
    'self.presenter = nil;' \
    "detach must clear handlers only for the currently owned Presenter"

# Avatar provider is the only avatar getter path and fails closed on exact
# host, direct owner, ABI, image and offset before its sole typed invocation.
assert_sequence_five "$MF_AVATAR" \
    'MFWeChatAvatarBundleIdentifier = @"com.tencent.xin"' \
    'MFWeChatAvatarVersion = @"8.0.75"' \
    'MFWeChatAvatarBuild = @"8.0.75.33"' \
    'MFWeChatAvatarContactClassName = @"CContact"' \
    'MFWeChatAvatarBaseContactClassName = @"CBaseContact"' \
    "avatar getter must pin exact host and class ownership"
contains "$MF_AVATAR" \
    'MFWeChatAvatarSelectorName = @"getContactHeadImage"' \
    "avatar provider must use only the inspected avatar getter"
contains "$MF_AVATAR" 'MFWeChatAvatarExpectedTypes = "@16@0:8"' \
    "avatar getter ABI must remain exact"
contains "$MF_AVATAR" \
    'MFWeChatAvatarExpectedImageOffset = 0x00cacfd0' \
    "avatar getter IMP must retain the inspected image offset"
count_exactly "$MF_AVATAR" \
    '((MFWeChatAvatarGetterIMP)(void *)dispatchImplementation)' 1 \
    "avatar provider must have one typed private call site"
assert_sequence_five "$MF_AVATAR" \
    'implementationReason != MFWeChatAvatarProviderReasonNone' \
    'result.contractMatched = YES;' \
    'result.privateInvocationPerformed = YES;' \
    '((MFWeChatAvatarGetterIMP)(void *)dispatchImplementation)' \
    '[value isKindOfClass:UIImage.class]' \
    "the sole private call must follow the full contract and return UIImage"
contains "$MF_AVATAR" 'MFWeChatAvatarEncodedSide = 96.0' \
    "avatar bytes must be normalized to a bounded square"
contains "$MF_AVATAR" 'MFQuickReplyMaximumAvatarBytes' \
    "avatar payload must remain capped at the shared 32 KiB limit"
for forbidden in m_nsUsrName m_nsNickName displayName userName valueForKey \
                 object_getIvar sqlite WCDB FMDatabase messageText m_nsContent
do
    excludes "$MF_AVATAR" "$forbidden" \
        "avatar provider must not read identity, database or messages: $forbidden"
done

# Existing-surface activation admits one exact short call (YES, nil), while
# six-argument/full routes are verification-only. Chat-to-chat is fail-closed
# because UIKit stack restoration cannot prove WeChat's internal session state.
contains "$MF_CONNECTOR" 'MFQRConnectorShortTypes = "v44@0:8@16@24B32@36"' \
    "connector short selector ABI must remain exact"
contains "$MF_CONNECTOR" \
    '"v56@0:8@16@24B32@36B44@48"' \
    "connector full selector ABI must remain exact verification evidence"
contains "$MF_CONNECTOR" 'MFQRConnectorShortOffset = 0x3d68c58' \
    "connector short IMP offset must remain pinned"
contains "$MF_CONNECTOR" 'MFQRConnectorSixOffset = 0x3d69744' \
    "connector full IMP offset must remain pinned"
count_exactly "$MF_CONNECTOR" '((MFQRConnectorShortIMP)(void *)' 1 \
    "connector must have exactly one private call site"
assert_sequence_five "$MF_CONNECTOR" \
    'BOOL fullHookMatches =' \
    'isD1FullNavigationHookCurrentlyAdmitted' \
    'BOOL preflightAccepted = sourceMode != MFQRConnectorSourceModeInvalid &&' \
    'if (!preflightAccepted)' \
    'atomic_store_explicit(&MFQRConnectorInvocationInProgress,' \
    "full-hook and exact method evidence must gate the invocation"
contains "$MF_CONNECTOR" 'MFQRConnectorListStackCount = 1' \
    "list-to-chat activation must require the verified list stack depth"
contains "$MF_CONNECTOR" 'MFQRConnectorChatStackCount = 2' \
    "chat replacement must retain the verified chat stack depth"
assert_sequence_five "$MF_CONNECTOR" \
    'BOOL listPushMatches = commonIdentityMatches &&' \
    'stackCount == MFQRConnectorListStackCount && root == top && topIsList;' \
    'MFQRConnectorSourceModeListPush :' \
    'if (!preflightAccepted)' \
    '((MFQRConnectorShortIMP)(void *)shortImplementation)(' \
    "list mode must prove the real list root/top before the sole native call"
contains "$MF_CONNECTOR" \
    'Chat-to-chat requires a private pop followed by a private push.' \
    "chat switching must fail closed without device rollback evidence"
excludes "$MF_CONNECTOR" '[navigation popToRootViewControllerAnimated:NO];' \
    "production connector must not mutate the chat stack before native Push"
assert_sequence_five "$MF_CONNECTOR" \
    'targetContact,' \
    'navigation,' \
    'YES,' \
    'nil' \
    '} @catch (__unused NSException *exception)' \
    "the one call must use only the short six-argument route with animated YES and nil jump"
assert_sequence_five "$MF_CONNECTOR" \
    'uint64_t expectedSequence = beforeSequence + 1;' \
    'returnedSequence != expectedSequence' \
    'settledWindow == weakWindow' \
    'settledScene == weakScene' \
    'latestFullNavigationSequence == expectedSequence' \
    "returned and settled validation must preserve surface identity and exactly one Push"
excludes "$MF_CONNECTOR" 'MFQRConnectorRestoreControllers' \
    "production connector must not claim UIKit-only rollback restores native session state"
contains "$MF_PASSIVE" \
    '[MFWeChatExistingSurfaceConnector isInvocationInProgress]' \
    "passive navigation must tag connector-originated Pushes"
contains "$MF_PASSIVE" '!settledExistingSurfaceActivation' \
    "connector-originated Pushes must not recursively become D1 candidates"
contains "$MF_ADAPTER" 'MFWeChatListVisibilityObservationInterval = 0.50' \
    "list visibility observation must remain low-frequency and bounded to the active surface"
assert_sequence_five "$MF_ADAPTER" \
    'BOOL listVisible = sameSurface && rootVisible && listClass != Nil &&' \
    'stack.count == 1 && currentRoot == currentTop &&' \
    '[currentRoot isKindOfClass:listClass];' \
    'strongSelf.publishedActiveKey = nil;' \
    '[strongSelf publishQuickReplySnapshotIfConfigured];' \
    "returning to the real list root must clear stale selected state and republish"
excludes "$MF_ADAPTER" 'if (targetKey == nil || currentKey == nil)' \
    "list mode must not require a stale current conversation key"
assert_sequence_five "$MF_ADAPTER" \
    'if (targetKey == nil)' \
    'MFQuickReplySessionRecord *currentRecord = currentKey == nil ? nil :' \
    'id currentContact = currentKey == nil ? nil :' \
    'BOOL currentAnchorVerified = currentKey == nil ||' \
    'activateTargetContact:targetContact' \
    "adapter must allow target-only list activation while preserving chat current-anchor checks"
for forbidden in openURL requestSceneSessionActivation UIWindow.alloc \
                 pushViewController UIViewController.alloc \
                 messageText m_nsContent sqlite WCDB FMDatabase
do
    excludes "$MF_CONNECTOR" "$forbidden" \
        "connector must not mutate external scene/navigation/message surface: $forbidden"
done

# WeChat adapter owns private anchors and avatar bytes; the shared transport
# sees only the immutable value snapshot and returns a bounded ACK reason.
assert_sequence_five "$MF_PROBE" \
    'startWeChatClientWithProcessGeneration:' \
    'conversationAdapter.processGenerationIdentifier' \
    'activateOpaqueSessionHandle:opaqueSessionHandle' \
    'ack(accepted, reasonCode);' \
    'publishClientSnapshotItems:items' \
    "WeChat probe must bridge snapshots and ACKs through the dedicated transport"
contains "$MF_ADAPTER" 'MFWeChatAvatarMaximumAttemptCount = 3' \
    "avatar capture must stop after three bounded attempts"
assert_sequence_five "$MF_ADAPTER" \
    '- (BOOL)avatarFailureCanRetry:' \
    'result.contractMatched && result.privateInvocationPerformed' \
    'MFWeChatAvatarProviderReasonResultMismatch' \
    'MFWeChatAvatarProviderReasonEncodingFailed' \
    '- (void)attemptAvatarForKey:' \
    "only transient admitted result/encoding failures may retry"
assert_sequence_five "$MF_ADAPTER" \
    'priorAttempts >= MFWeChatAvatarMaximumAttemptCount' \
    'self.avatarAttemptCountByKey[key] = @(attempt);' \
    'MFWeChatCopyConversationAvatar(conversationObject)' \
    'result.avatarAccepted && result.avatarData.length > 0' \
    'self.avatarDataByKey[key] = result.avatarData;' \
    "each admitted attempt must count before one avatar call and cache only accepted bytes"
assert_sequence_five "$MF_ADAPTER" \
    '[self avatarFailureCanRetry:result]' \
    'attempt >= MFWeChatAvatarMaximumAttemptCount' \
    '[self.avatarRetryPendingKeys containsObject:key]' \
    'NSTimeInterval delay = attempt == 1 ? 0.8 : 2.0;' \
    '__weak id weakConversationObject = conversationObject;' \
    "retry scheduling must be bounded, single-pending and weakly anchored"
assert_sequence_five "$MF_ADAPTER" \
    '[strongSelf.keyToObject objectForKey:key] !=' \
    'record.dockEligibilityEvidenceState !=' \
    'MFQuickReplyEvidenceStateVerified' \
    'MFQuickReplyDockEligibilityEligible' \
    'publishOnSuccess:YES' \
    "a delayed retry must revalidate the same weak anchor and current eligibility"
assert_sequence_five "$MF_ADAPTER" \
    'BOOL finalRecordEligible =' \
    'MFQuickReplyEvidenceStateVerified' \
    'MFQuickReplyDockEligibilityEligible' \
    'self.avatarDataByKey[key].length == 0' \
    '[self attemptAvatarForKey:key' \
    "only a final Verified+Eligible record missing avatar data may begin capture"
assert_sequence_five "$MF_ADAPTER" \
    '- (NSSet<NSString *> *)projectedOpaqueHandles {' \
    'NSDictionary<NSString *, id> *snapshot = [self quickReplyTransportSnapshot];' \
    'NSArray<NSDictionary<NSString *, id> *> *items = snapshot[@"items"];' \
    'NSString *handle = [item[@"opaqueHandle"] isKindOfClass:NSString.class]' \
    'return [handles copy];' \
    "cleanup decisions must compare the exact externally projected handle set"
assert_sequence_five "$MF_ADAPTER" \
    'NSSet<NSString *> *projectedHandlesBeforeCleanup =' \
    '[self pruneUnavailableAnchors];' \
    'BOOL cleanupChanged = ![projectedHandlesBeforeCleanup' \
    '[self prepareRegistryCapacityForNewSession:&evicted]' \
    'if (evicted)' \
    "weak-anchor pruning and capacity eviction must share one projection delta"
assert_sequence_five "$MF_ADAPTER" \
    '- (BOOL)prepareRegistryCapacityForNewSession:(BOOL *)evicted {' \
    'MFQuickReplySessionKey *evictedKey =' \
    '[self removeAdapterAnchorForKey:evictedKey];' \
    '*evicted = YES;' \
    'return self.conversationRegistry.snapshot.records.count <' \
    "capacity preparation must report eviction without publishing an intermediate snapshot"
assert_sequence_five "$MF_ADAPTER" \
    '- (void)pruneUnavailableAnchors {' \
    '[self removeAdapterAnchorForKey:key];' \
    '[self.conversationRegistry invalidateSessionKey:key];' \
    'BOOL cleanupChanged = ![projectedHandlesBeforeCleanup' \
    'if (cleanupChanged || (finalRecordEligible && !deferSnapshotPublication))' \
    "weak-anchor pruning must withdraw stale handles through the unified final publish"
contains "$MF_ADAPTER" \
    'cleanupChanged || (finalRecordEligible && !deferSnapshotPublication)' \
    "deferred target selection must not suppress a stale-handle withdrawal snapshot"
assert_sequence_five "$MF_ADAPTER" \
    'BOOL targetAnchorsMatch = targetRecordEligible &&' \
    'self.avatarDataByKey[targetKey].length > 0' \
    'targetContact != nil && navigationController != nil && manager != nil;' \
    'BOOL currentAnchorVerified = currentKey == nil ||' \
    'if (!targetAnchorsMatch || !currentAnchorVerified)' \
    "activation must resolve verified weak target anchors and conditionally verify a chat current anchor"

# SpringBoard owns the server/Core. Presenter attachment belongs to the session
# context setter so every Service create, replacement and clear path shares one
# lifecycle gate; only a WeChat session may own the Dock.
assert_sequence_five "$MF_TWEAK" \
    'if (![bundleIdentifier isEqualToString:@"com.apple.springboard"])' \
    '[bundleIdentifier isEqualToString:@"com.tencent.xin"]' \
    '[[MFWeChatQuickReplyProbe sharedProbe] start];' \
    '[MFQuickReplyTransport startSpringBoardServer];' \
    '[[MFQuickSessionDockCoordinator sharedCoordinator] start];' \
    "WeChat must start only its client while SpringBoard starts server and shared Core"
assert_sequence_five "$MF_SESSION_CONTEXT" \
    '- (void)setPresenter:(MFFlymeWindowShellPresenter *)presenter {' \
    'MFQuickReplyWeChatBundleIdentifier' \
    'detachPresenterIfCurrent:previousPresenter' \
    '_presenter = presenter;' \
    'attachPresenter:presenter' \
    "the session setter must detach old then attach new only for WeChat"
contains "$MF_SESSION_CONTEXT" \
    '_presenter.quickSessionDockTransitionActive = _transitionInFlight;' \
    "new Presenter must inherit the current transition suppression state"
contains "$MF_SESSION_CONTEXT" \
    '_presenter.quickSessionDockTransitionActive = transitionInFlight;' \
    "every session transition must suppress Dock interaction"
excludes "$MF_SERVICE" 'attachPresenter:' \
    "Service must not bypass the session-context Presenter ownership setter"
excludes "$MF_SERVICE" 'detachPresenterIfCurrent:' \
    "Service must not own a partial Dock cleanup path"

# All four new components must be linked exactly once. Keep this final so a
# missing build-system wire cannot hide a more local contract regression.
for source in \
    QuickReply/MFQuickReplyTransport.m \
    QuickReply/MFQuickSessionDockCoordinator.m \
    QuickReply/MFWeChatAvatarProvider.m \
    QuickReply/MFWeChatExistingSurfaceConnector.m
do
    count_exactly "$MF_MAKEFILE" "$source" 1 \
        "Makefile must link exactly one $source"
done

echo "MFQuickReply integration source tests passed"
