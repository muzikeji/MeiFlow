// The App half of the session transport (2026-11-25 audit D24): the client's
// connection state, handshake, command fetch / acknowledgement and the
// publications. It shares only MFPlatformQuickReplyTransportWire.h with the
// SpringBoard half in MFPlatformQuickReplyTransport.m.
#import "MFPlatformQuickReplyTransportWire.h"

NSNotificationName const MFPlatformQuickReplyClientConnectionDidChangeNotification =
    @"com.xcode.meiflow.platform-quick-reply.client.connection-changed";

static NSUInteger const MFPlatformQuickReplyMaximumClientAttempts = 4;

static NSString * const MFPlatformQuickReplyQQProfileName =
    MF_NS(MF_SANDBOX_PROFILE_QUICK_REPLY_QQ);

static NSString * const MFPlatformQuickReplyDouyinProfileName =
    MF_NS(MF_SANDBOX_PROFILE_QUICK_REPLY_DOUYIN);

static NSString * const MFPlatformQuickReplyWeChatProfileName =
    MF_NS(MF_SANDBOX_PROFILE_QUICK_REPLY_WECHAT);

static BOOL MFPlatformClientStarted;

static NSString *MFPlatformClientBundleIdentifier;

static NSString *MFPlatformClientIdentifier;

static NSString *MFPlatformClientGeneration;

static NSString *MFPlatformClientNonce;

static NSString *MFPlatformClientServerNonce;

static NSString *MFPlatformClientLastEstablishedServerNonce;

static BOOL MFPlatformClientRevalidationInFlight;

static dispatch_queue_t MFPlatformClientQueue;

static MFPlatformQuickReplyClientCommandHandler
    MFPlatformClientCommandHandlerBlock;

static MFPlatformQuickReplyClientNotificationIdentityHandler
    MFPlatformClientNotificationIdentityHandlerBlock;

static NSString *MFPlatformClientActiveRequestIdentifier;

// Client-queue-owned wakeup, not a second native command queue.
static BOOL MFPlatformClientFetchDeferred;

static NSString *MFPlatformClientLastCompletedActivationIdentifier;

static NSString *MFPlatformClientLastCompletedActivationHandle;

static NSDictionary *MFPlatformClientLastCompletedActivationAcknowledgement;

static BOOL MFPlatformClientProfileApplied;

static BOOL MFPlatformClientProfileApplying;

static CFStringRef MFPlatformClientPortName;

static NSString *MFPlatformClientProfileName;

static void MFPlatformClientPrepareHandshakeAttempt(NSUInteger attempt);

static void MFPlatformClientPublishLiveDisplayAttempt(
    NSArray<NSDictionary<NSString *, id> *> *items,
    NSString *pseudonymKeyID,
    uint64_t revision,
    BOOL inventoryAvailable,
    MFPlatformQuickReplyLiveDisplayCompletion completion,
    NSUInteger attempt
);

static NSDictionary *MFPlatformClientAuthenticatedRequest(
    NSString *operation,
    NSDictionary *extra
);

static NSDictionary<NSString *, NSString *> *
MFPlatformConfigurationForCurrentProcess(void) {
    NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier ?: @"";
    MFQuickReplyPlatform platform =
        MFQuickReplyPlatformFromBundleIdentifier(bundleIdentifier);
    if (!MFQuickReplyCurrentProcessMatchesPlatform(platform)) {
        return nil;
    }
    return MFPlatformConfigurationForBundle(bundleIdentifier);
}

static NSString *MFPlatformQuickReplyProfileNameForPlatform(
    MFQuickReplyPlatform platform
) {
    switch (platform) {
        case MFQuickReplyPlatformWeChat:
            return MFPlatformQuickReplyWeChatProfileName;
        case MFQuickReplyPlatformQQ:
            return MFPlatformQuickReplyQQProfileName;
        case MFQuickReplyPlatformDouyin:
            return MFPlatformQuickReplyDouyinProfileName;
        case MFQuickReplyPlatformUnknown:
            return nil;
    }
    return nil;
}

static BOOL MFPlatformEnsureClientProfile(void) {
    BOOL shouldApply = NO;
    NSString *profileName = nil;
    @synchronized (MFPlatformQuickReplyTransport.class) {
        if (MFPlatformClientProfileApplied) {
            return YES;
        }
        if (MFPlatformClientProfileApplying) {
            return NO;
        }
        if (MFPlatformConfigurationForCurrentProcess() == nil ||
            MFPlatformClientProfileName.length == 0 ||
            MFPlatformClientPortName == NULL) {
            return NO;
        }
        MFPlatformClientProfileApplying = YES;
        profileName = MFPlatformClientProfileName;
        shouldApply = YES;
    }
    if (!shouldApply) {
        return NO;
    }

    // Shared RootHide-aware loader (Runtime/MFSandboxProfile.h); it resolves
    // the device-proven `libSandy_applyProfile` export. 78 looked up the
    // nonexistent `SandyApplyProfile`, so neither QQ nor Douyin could send hello.
    MFSandboxProfileAttempt attempt;
    BOOL success = MFSandboxApplyProfile(profileName.UTF8String, &attempt);
    @synchronized (MFPlatformQuickReplyTransport.class) {
        if (success) {
            MFPlatformClientProfileApplied = YES;
        }
        MFPlatformClientProfileApplying = NO;
    }
    NSLog(@"[MeiFlow] platform-quick-reply event=libsandy-profile platform=%@ result=%d loaded=%d symbolPresent=%d",
          MFPlatformClientIdentifier ?: @"", attempt.result,
          attempt.libraryLoaded, attempt.symbolPresent);
    return success;
}

static NSDictionary *MFPlatformClientSend(SInt32 messageID,
                                           NSDictionary *request,
                                           CFIndex requestLimit,
                                           CFIndex responseLimit) {
    NSData *data = MFPlatformEncode(request, requestLimit);
    if (data.length == 0 || !MFPlatformEnsureClientProfile()) {
        return nil;
    }
    CFStringRef portName = MFPlatformClientPortName;
    if (portName == NULL) {
        return nil;
    }
    CFMessagePortRef remote = CFMessagePortCreateRemote(
        kCFAllocatorDefault, portName);
    if (remote == NULL) {
        return nil;
    }
    CFDataRef replyData = NULL;
    CFTimeInterval sendTimeout = requestLimit >
        MFPlatformQuickReplyMaximumControlBytes ? 2.0 : 0.50;
    CFTimeInterval receiveTimeout = responseLimit >
        MFPlatformQuickReplyMaximumControlBytes ? 2.0 : 0.50;
    SInt32 status = CFMessagePortSendRequest(
        remote, messageID, (__bridge CFDataRef)data,
        sendTimeout, receiveTimeout, kCFRunLoopDefaultMode, &replyData);
    CFRelease(remote);
    if (status != kCFMessagePortSuccess || replyData == NULL ||
        CFDataGetLength(replyData) <= 0 ||
        CFDataGetLength(replyData) > responseLimit) {
        if (replyData != NULL) {
            CFRelease(replyData);
        }
        return nil;
    }
    NSData *reply = CFBridgingRelease(replyData);
    id decoded = [NSPropertyListSerialization
        propertyListWithData:reply
                     options:NSPropertyListImmutable
                      format:NULL
                       error:NULL];
    return [decoded isKindOfClass:NSDictionary.class] ? decoded : nil;
}

static BOOL MFPlatformClientHandshake(void) {
    @synchronized (MFPlatformQuickReplyTransport.class) {
        if (!MFPlatformClientRevalidationInFlight &&
            MFPlatformIsUUID(MFPlatformClientServerNonce)) {
            return YES;
        }
    }
    NSDictionary *configuration = MFPlatformConfigurationForCurrentProcess();
    if (configuration == nil) {
        return NO;
    }
    NSDictionary *request = @{
        @"protocolVersion": @(MFPlatformQuickReplyProtocolVersion),
        @"op": @"hello",
        @"platform": configuration[@"platform"],
        @"bundleIdentifier": configuration[@"bundle"],
        @"processName": configuration[@"process"],
        @"processGeneration": MFPlatformClientGeneration ?: @"",
        @"clientNonce": MFPlatformClientNonce ?: @""
    };
    NSDictionary *reply = MFPlatformClientSend(
        MFPlatformQuickReplyHelloMessageID, request,
        MFPlatformQuickReplyMaximumControlBytes,
        MFPlatformQuickReplyMaximumControlBytes);
    NSString *serverNonce = reply[@"serverNonce"];
    BOOL valid = [reply[@"status"] isEqualToString:@"ok"] &&
        [reply[@"platform"] isEqualToString:configuration[@"platform"]] &&
        [reply[@"processGeneration"]
            isEqualToString:MFPlatformClientGeneration] &&
        [reply[@"clientNonce"] isEqualToString:MFPlatformClientNonce] &&
        MFPlatformIsUUID(serverNonce);
    if (valid) {
        // First successful connection also wakes producers whose startup sends
        // may already have exhausted their retry budget while the server was down.
        BOOL initial = MFPlatformClientLastEstablishedServerNonce.length == 0;
        BOOL changed = ![MFPlatformClientLastEstablishedServerNonce isEqualToString:serverNonce];
        @synchronized (MFPlatformQuickReplyTransport.class) {
            MFPlatformClientServerNonce = [serverNonce copy];
            MFPlatformClientLastEstablishedServerNonce = [serverNonce copy];
        }
        if (changed) dispatch_async(dispatch_get_main_queue(), ^{
            [NSNotificationCenter.defaultCenter postNotificationName:
                MFPlatformQuickReplyClientConnectionDidChangeNotification object:nil
                userInfo:@{@"initialConnection": @(initial)}];
        });
    }
    return valid;
}

static NSTimeInterval MFPlatformClientRetryDelay(NSUInteger attempt) {
    switch (attempt) {
        case 0: return 0.15;
        case 1: return 0.35;
        case 2: return 0.70;
        default: return 1.20;
    }
}

static void MFPlatformClientFetchCommand(void);

static void MFPlatformClientPrepareHandshakeAttempt(NSUInteger attempt) {
    if (MFPlatformClientHandshake()) {
        MFPlatformClientRevalidationInFlight = NO;
        NSLog(@"[MeiFlow] platform-quick-reply event=handshake-ready platform=%@ attempt=%lu",
              MFPlatformClientIdentifier ?: @"", (unsigned long)attempt);
        return;
    }
    if (attempt + 1 >= MFPlatformQuickReplyMaximumClientAttempts) {
        MFPlatformClientRevalidationInFlight = NO;
        NSLog(@"[MeiFlow] platform-quick-reply event=handshake-failed platform=%@ attempts=%lu failClosed=1",
              MFPlatformClientIdentifier ?: @"",
              (unsigned long)(attempt + 1));
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFPlatformClientRetryDelay(attempt) * NSEC_PER_SEC)),
        MFPlatformClientQueue, ^{
        MFPlatformClientPrepareHandshakeAttempt(attempt + 1);
    });
}

static void MFPlatformClientPublishLiveDisplayAttempt(
    NSArray<NSDictionary<NSString *, id> *> *items,
    NSString *pseudonymKeyID,
    uint64_t revision,
    BOOL inventoryAvailable,
    MFPlatformQuickReplyLiveDisplayCompletion completion,
    NSUInteger attempt
) {
    BOOL accepted = NO;
    BOOL notificationLookupReady = NO;
    NSArray<NSDictionary<NSString *, NSString *> *> *acceptedMappings = @[];
    NSString *reason = @"transport-exhausted";
    if (MFPlatformClientHandshake()) {
        NSDictionary *reply = MFPlatformClientSend(
            MFPlatformQuickReplyLiveDisplayMessageID,
            MFPlatformClientAuthenticatedRequest(@"publish-live-display-v2", @{
                @"pseudonymKeyID": pseudonymKeyID,
                @"revision": @(revision),
                @"rebindComplete": @(inventoryAvailable),
                @"items": items
            }),
            MFPlatformQuickReplyMaximumWireBytes,
            MFPlatformQuickReplyMaximumWireBytes);
        NSArray *mappings = reply[@"mappings"];
        BOOL validMappings = [mappings isKindOfClass:NSArray.class] &&
            mappings.count == items.count;
        if (validMappings) {
            NSMutableSet<NSString *> *recordIDs = [NSMutableSet set];
            NSMutableSet<NSString *> *handles = [NSMutableSet set];
            for (id value in mappings) {
                NSDictionary *mapping =
                    [value isKindOfClass:NSDictionary.class] ? value : nil;
                NSString *recordID = mapping[@"clientRecordID"];
                NSString *handle = mapping[@"opaqueHandle"];
                if (!MFPlatformDictionaryHasExactlyKeys(mapping, @[
                        @"clientRecordID", @"opaqueHandle"
                    ]) || !MFPlatformIsUUID(recordID) ||
                    !MFPlatformIsUUID(handle) ||
                    [recordIDs containsObject:recordID] ||
                    [handles containsObject:handle]) {
                    validMappings = NO;
                    break;
                }
                [recordIDs addObject:recordID];
                [handles addObject:handle];
            }
        }
        if ([reply[@"status"] isEqualToString:@"ok"] && validMappings) {
            accepted = YES;
            acceptedMappings = mappings;
            notificationLookupReady =
                MFPlatformIsBoolean(reply[@"notificationLookupReady"]) &&
                [reply[@"notificationLookupReady"] boolValue];
            reason = @"accepted";
        } else if ([reply[@"status"] isEqualToString:@"session-invalid"]) {
            reason = @"session-invalid";
            @synchronized (MFPlatformQuickReplyTransport.class) {
                MFPlatformClientServerNonce = nil;
            }
        } else if (reply != nil) {
            reason = @"rejected";
        }
    }
    if (accepted || attempt + 1 >= MFPlatformQuickReplyMaximumClientAttempts) {
        // Install the producer's accepted mappings before any resumed lookup
        // handler enters the main queue. Darwin fetches queued during this
        // serial client attempt also run after this completion is enqueued.
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(accepted, acceptedMappings, reason);
        });
        if (accepted && notificationLookupReady) {
            MFPlatformClientFetchCommand();
        }
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFPlatformClientRetryDelay(attempt) * NSEC_PER_SEC)),
        MFPlatformClientQueue, ^{
        MFPlatformClientPublishLiveDisplayAttempt(
            items, pseudonymKeyID, revision, inventoryAvailable, completion, attempt + 1);
    });
}

static NSDictionary *MFPlatformClientAuthenticatedRequest(NSString *op,
                                                           NSDictionary *extra) {
    NSMutableDictionary *request = [@{
        @"protocolVersion": @(MFPlatformQuickReplyProtocolVersion),
        @"op": op,
        @"platform": MFPlatformClientIdentifier ?: @"",
        @"bundleIdentifier": MFPlatformClientBundleIdentifier ?: @"",
        @"processGeneration": MFPlatformClientGeneration ?: @"",
        @"clientNonce": MFPlatformClientNonce ?: @"",
        @"serverNonce": MFPlatformClientServerNonce ?: @""
    } mutableCopy];
    [request addEntriesFromDictionary:extra ?: @{}];
    return request;
}

static void MFPlatformClientFinishCommand(NSString *requestID,
                                          BOOL explicitNextCommandReady) {
    if (![MFPlatformClientActiveRequestIdentifier isEqualToString:requestID]) {
        return;
    }
    MFPlatformClientActiveRequestIdentifier = nil;
    BOOL shouldFetch = explicitNextCommandReady || MFPlatformClientFetchDeferred;
    MFPlatformClientFetchDeferred = NO;
    if (shouldFetch) {
        MFPlatformClientFetchCommand();
    }
}

static BOOL MFPlatformClientCommandCanExecute(NSString *serverNonce, NSDate *expiresAt) {
    @synchronized (MFPlatformQuickReplyTransport.class) {
        return [serverNonce isEqualToString:MFPlatformClientServerNonce] &&
            [expiresAt timeIntervalSinceNow] > 0.0;
    }
}

// The native handler runs once. Only its sealed acknowledgement is retried,
// on the serial client queue, within the server-issued command lifetime.
static void MFPlatformClientSendCommandAcknowledgement(
    SInt32 messageID, NSDictionary *request, NSDate *expiresAt,
    NSUInteger attempt, void (^completion)(NSDictionary *reply)
) {
    if (![MFPlatformClientActiveRequestIdentifier isEqualToString:request[@"requestID"]]) return;
    if (!MFPlatformClientCommandCanExecute(request[@"serverNonce"], expiresAt)) {
        completion(nil);
        return;
    }
    NSDictionary *reply = MFPlatformClientSend(messageID, request,
        MFPlatformQuickReplyMaximumControlBytes, MFPlatformQuickReplyMaximumControlBytes);
    if (reply == nil && attempt + 1 < 3 && [expiresAt timeIntervalSinceNow] > 0.10) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.10 * NSEC_PER_SEC)),
            MFPlatformClientQueue, ^{
                MFPlatformClientSendCommandAcknowledgement(messageID, request, expiresAt,
                    attempt + 1, completion);
            });
        return;
    }
    // A concrete rejection is authoritative; transport uncertainty alone retries.
    completion(reply);
}

static void MFPlatformClientFetchCommand(void) {
    static NSString *lookupRecoveryProbedIdentifier;
    // Fetch marks an activation as dispatched on the server. Do not claim it
    // until this serial client can actually hand it to the native handler.
    if (MFPlatformClientActiveRequestIdentifier.length > 0) {
        MFPlatformClientFetchDeferred = YES;
        return;
    }
    if (!MFPlatformClientHandshake()) {
        return;
    }
    NSString *commandServerNonce = [MFPlatformClientServerNonce copy];
    NSDictionary *reply = MFPlatformClientSend(
        MFPlatformQuickReplyFetchMessageID,
        MFPlatformClientAuthenticatedRequest(@"fetch", @{}),
        MFPlatformQuickReplyMaximumControlBytes,
        MFPlatformQuickReplyMaximumControlBytes);
    if ([reply[@"status"] isEqualToString:@"session-invalid"]) {
        [MFPlatformQuickReplyTransport revalidateClientConnection:nil];
        return;
    }
    if (![reply[@"status"] isEqualToString:@"ok"] ||
        ![reply[@"hasCommand"] boolValue]) {
        return;
    }
    NSString *requestID = reply[@"requestID"];
    NSString *commandKind = reply[@"commandKind"];
    NSDate *expiresAt = reply[@"expiresAt"];
    if (!MFPlatformIsUUID(requestID) ||
        ![expiresAt isKindOfClass:NSDate.class] ||
        [expiresAt timeIntervalSinceNow] <= 0.0) {
        return;
    }

    if ([commandKind isEqualToString:MFPlatformCommandKindActivation] &&
        [requestID isEqualToString:MFPlatformClientLastCompletedActivationIdentifier]) {
        // A still-valid server redelivery asks for the result, never another
        // native invocation. The cached payload retains its original auth tuple.
        if ([MFPlatformClientLastCompletedActivationHandle isEqual:reply[@"opaqueHandle"]] &&
            MFPlatformClientLastCompletedActivationAcknowledgement != nil) {
            MFPlatformClientActiveRequestIdentifier = requestID;
            MFPlatformClientSendCommandAcknowledgement(MFPlatformQuickReplyAckMessageID,
                MFPlatformClientLastCompletedActivationAcknowledgement, expiresAt, 0,
                ^(__unused NSDictionary *ackReply) {
                    MFPlatformClientFinishCommand(requestID, NO);
                });
        }
        return;
    }

    if ([commandKind isEqualToString:
            MFPlatformCommandKindNotificationLookup]) {
        NSData *challengeKey = reply[@"challengeKey"];
        NSArray<NSData *> *candidateTokens = reply[@"candidateTokens"];
        if (!MFPlatformNotificationChallengeValuesValid(
                challengeKey, candidateTokens)) {
            return;
        }
        MFPlatformClientActiveRequestIdentifier = requestID;
        MFPlatformQuickReplyClientNotificationIdentityHandler handler =
            MFPlatformClientNotificationIdentityHandlerBlock;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!MFPlatformClientCommandCanExecute(commandServerNonce, expiresAt)) {
                dispatch_async(MFPlatformClientQueue, ^{ MFPlatformClientFinishCommand(requestID, NO); });
                return;
            }
            NSObject *lock = [NSObject new];
            __block BOOL consumed = NO;
            void (^completeLookup)(NSString *, NSString *) = ^(
                NSString *clientRecordID,
                NSString *reasonCode
            ) {
                @synchronized (lock) {
                    if (consumed) {
                        return;
                    }
                    consumed = YES;
                }
                BOOL matched = MFPlatformIsUUID(clientRecordID) &&
                    [reasonCode isEqualToString:@"matched"];
                NSString *normalizedRecordID = matched ?
                    clientRecordID : @"";
                NSString *normalizedReason = matched ? @"matched" :
                    (MFPlatformNotificationLookupReasonValid(reasonCode) &&
                     ![reasonCode isEqualToString:@"matched"] ?
                        reasonCode : @"not-ready");
                dispatch_async(MFPlatformClientQueue, ^{
                    if (!MFPlatformClientCommandCanExecute(commandServerNonce, expiresAt)) {
                        MFPlatformClientFinishCommand(requestID, NO);
                        return;
                    }
                    NSDictionary *ackRequest = [MFPlatformClientAuthenticatedRequest(
                        @"notification-lookup-ack", @{
                            @"requestID": requestID,
                            @"clientRecordID": normalizedRecordID,
                            @"reasonCode": normalizedReason
                        }) copy];
                    MFPlatformClientSendCommandAcknowledgement(
                        MFPlatformQuickReplyNotificationLookupAckMessageID, ackRequest,
                        expiresAt, 0, ^(NSDictionary *ackReply) {
                        BOOL accepted = [ackReply[@"status"]
                            isEqualToString:@"ok"];
                        BOOL notificationLookupReady = accepted &&
                            MFPlatformIsBoolean(
                                ackReply[@"notificationLookupReady"]) &&
                            [ackReply[@"notificationLookupReady"] boolValue];
                        BOOL activationCommandReady = accepted && matched &&
                            [ackReply[@"nextCommand"] isKindOfClass:
                                NSString.class] &&
                            [ackReply[@"nextCommand"] isEqualToString:
                                MFPlatformCommandKindActivation];
                        NSLog(@"[MeiFlow] platform-quick-reply event=client-notification-lookup-ack platform=%@ accepted=%d matched=%d reason=%@ notificationLookupReady=%d activationCommandReady=%d identityLogged=0 recordIDLogged=0 tokenLogged=0",
                              MFPlatformClientIdentifier ?: @"", accepted,
                              matched, normalizedReason,
                              notificationLookupReady,
                              activationCommandReady);
                        // A lost reply may hide a lookup -> activation transition
                        // already committed on the server. Re-read its authoritative
                        // command once; persistent failure must not hot-loop lookup.
                        BOOL recoverCommand = !accepted &&
                            ![lookupRecoveryProbedIdentifier isEqualToString:requestID];
                        if (accepted) lookupRecoveryProbedIdentifier = nil;
                        else if (recoverCommand) lookupRecoveryProbedIdentifier = [requestID copy];
                        MFPlatformClientFinishCommand(requestID,
                            notificationLookupReady || activationCommandReady || recoverCommand);
                    });
                });
            };
            if (handler == nil) {
                completeLookup(nil, @"not-ready");
                return;
            }
            handler(challengeKey, candidateTokens, completeLookup);
        });
        return;
    }

    NSString *handle = reply[@"opaqueHandle"];
    if (![commandKind isEqualToString:MFPlatformCommandKindActivation] ||
        !MFPlatformIsUUID(handle)) {
        return;
    }
    MFPlatformClientActiveRequestIdentifier = requestID;
    MFPlatformQuickReplyClientCommandHandler handler =
        MFPlatformClientCommandHandlerBlock;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (handler == nil || !MFPlatformClientCommandCanExecute(commandServerNonce, expiresAt)) {
            dispatch_async(MFPlatformClientQueue, ^{
                MFPlatformClientFinishCommand(requestID, NO);
            });
            return;
        }
        NSObject *lock = [NSObject new];
        __block BOOL consumed = NO;
        handler(handle, ^(BOOL success, NSString *reasonCode) {
            @synchronized (lock) {
                if (consumed) {
                    return;
                }
                consumed = YES;
            }
            NSString *normalized = success ? @"completed" :
                (MFPlatformBoundedString(reasonCode, NO, 64, 128) ?
                    reasonCode : @"native-failed");
            dispatch_async(MFPlatformClientQueue, ^{
                if (![MFPlatformClientActiveRequestIdentifier isEqualToString:requestID]) return;
                if (!MFPlatformClientCommandCanExecute(commandServerNonce, expiresAt)) {
                    MFPlatformClientFinishCommand(requestID, NO);
                    return;
                }
                NSDictionary *ackRequest = [MFPlatformClientAuthenticatedRequest(@"ack", @{
                    @"requestID": requestID, @"success": @(success), @"reasonCode": normalized
                }) copy];
                MFPlatformClientLastCompletedActivationIdentifier = requestID;
                MFPlatformClientLastCompletedActivationHandle = [handle copy];
                MFPlatformClientLastCompletedActivationAcknowledgement = ackRequest;
                MFPlatformClientSendCommandAcknowledgement(MFPlatformQuickReplyAckMessageID,
                    ackRequest, expiresAt, 0, ^(NSDictionary *ackReply) {
                    BOOL accepted = [ackReply[@"status"]
                        isEqualToString:@"ok"];
                    NSLog(@"[MeiFlow] platform-quick-reply event=client-ack platform=%@ accepted=%d success=%d reason=%@ identityLogged=0",
                          MFPlatformClientIdentifier ?: @"", accepted, success,
                          normalized);
                    MFPlatformClientFinishCommand(requestID, NO);
                });
            });
        });
    });
}

static void MFPlatformCommandDarwinCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    if (MFPlatformClientQueue != nil) {
        dispatch_async(MFPlatformClientQueue, ^{
            MFPlatformClientFetchCommand();
        });
    }
}

static void MFPlatformServerReadyDarwinCallback(
    __unused CFNotificationCenterRef center, __unused void *observer,
    __unused CFStringRef name, __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    [MFPlatformQuickReplyTransport revalidateClientConnection:nil];
}

@implementation MFPlatformQuickReplyTransport (Client)

+ (void)observeClientConnectionChangesForObserver:(id)observer
    selector:(SEL)selector foregroundNotificationName:(NSNotificationName)name {
    [NSNotificationCenter.defaultCenter addObserver:observer selector:selector
        name:MFPlatformQuickReplyClientConnectionDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self
        selector:@selector(revalidateClientConnection:) name:name object:nil];
}

+ (void)revalidateClientConnection:(NSNotification *)notification {
    (void)notification;
    if (MFPlatformClientQueue == nil) return;
    dispatch_async(MFPlatformClientQueue, ^{
        if (MFPlatformClientRevalidationInFlight) return;
        // Bypass the handshake cache without erasing the established auth tuple.
        // A failed probe must not corrupt ACKs for an already-issued command.
        MFPlatformClientRevalidationInFlight = YES;
        MFPlatformClientPrepareHandshakeAttempt(0);
    });
}

+ (BOOL)startClientWithProcessGeneration:(NSString *)processGeneration
                           commandHandler:
        (MFPlatformQuickReplyClientCommandHandler)commandHandler {
    NSDictionary *configuration = MFPlatformConfigurationForCurrentProcess();
    MFQuickReplyPlatform platform = MFQuickReplyPlatformFromBundleIdentifier(
        configuration[@"bundle"]
    );
    CFStringRef portName = MFPlatformQuickReplyPortNameForPlatform(platform);
    NSString *profileName =
        MFPlatformQuickReplyProfileNameForPlatform(platform);
    if (configuration == nil || !MFPlatformIsUUID(processGeneration) ||
        commandHandler == nil || portName == NULL || profileName.length == 0) {
        return NO;
    }
    @synchronized (self) {
        if (MFPlatformClientStarted) {
            return [MFPlatformClientGeneration
                isEqualToString:processGeneration];
        }
        MFPlatformClientStarted = YES;
        MFPlatformClientBundleIdentifier = configuration[@"bundle"];
        MFPlatformClientIdentifier = configuration[@"platform"];
        MFPlatformClientGeneration = [processGeneration copy];
        MFPlatformClientNonce = NSUUID.UUID.UUIDString;
        MFPlatformClientPortName = portName;
        MFPlatformClientProfileName = profileName;
        MFPlatformClientCommandHandlerBlock = [commandHandler copy];
        MFPlatformClientQueue = dispatch_queue_create(
            "com.xcode.meiflow.platform-quick-reply.client",
            DISPATCH_QUEUE_SERIAL);
    }
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(), NULL,
        MFPlatformCommandDarwinCallback,
        MFPlatformQuickReplyCommandNotificationName, NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(), NULL,
        MFPlatformServerReadyDarwinCallback,
        MFPlatformQuickReplyServerReadyNotificationName, NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    [self revalidateClientConnection:nil];
    NSLog(@"[MeiFlow] platform-quick-reply event=client-started platform=%@ protocol=1",
          MFPlatformClientIdentifier);
    return YES;
}

+ (BOOL)setClientNotificationIdentityHandler:
        (MFPlatformQuickReplyClientNotificationIdentityHandler)handler {
    if (handler == nil) {
        return NO;
    }
    @synchronized (self) {
        BOOL liveIdentityPlatform =
            [MFPlatformClientIdentifier isEqualToString:@"qq"] ||
            [MFPlatformClientIdentifier isEqualToString:@"wechat"] ||
            [MFPlatformClientIdentifier isEqualToString:@"douyin"];
        if (!MFPlatformClientStarted || !liveIdentityPlatform ||
            !MFPlatformIsUUID(MFPlatformClientGeneration)) {
            return NO;
        }
        MFPlatformClientNotificationIdentityHandlerBlock = [handler copy];
    }
    return YES;
}

+ (BOOL)publishLiveDisplayItems:
        (NSArray<NSDictionary<NSString *, id> *> *)items
        pseudonymKeyID:(NSString *)pseudonymKeyID
        revision:(uint64_t)revision
        completion:(MFPlatformQuickReplyLiveDisplayCompletion)completion {
    return [self publishLiveDisplayItems:items pseudonymKeyID:pseudonymKeyID
        revision:revision inventoryAvailable:YES completion:completion];
}

+ (BOOL)publishLiveDisplayItems:
        (NSArray<NSDictionary<NSString *, id> *> *)items
        pseudonymKeyID:(NSString *)pseudonymKeyID
        revision:(uint64_t)revision
        inventoryAvailable:(BOOL)inventoryAvailable
        completion:(MFPlatformQuickReplyLiveDisplayCompletion)completion {
    NSError *error = nil;
    NSArray<NSDictionary<NSString *, id> *> *normalized =
        MFQuickReplyNormalizeLiveDisplayItems(items, &error);
    if (completion == nil) {
        return NO;
    }
    MFPlatformQuickReplyLiveDisplayCompletion completionCopy =
        [completion copy];
    if (normalized == nil || (!inventoryAvailable && normalized.count != 0) ||
        !MFPlatformIsUUID(pseudonymKeyID) || revision == 0 || !MFPlatformClientStarted ||
        MFPlatformClientQueue == nil ||
        (![MFPlatformClientIdentifier isEqualToString:@"wechat"] &&
         ![MFPlatformClientIdentifier isEqualToString:@"qq"] &&
         ![MFPlatformClientIdentifier isEqualToString:@"douyin"])) {
        NSString *reason = normalized == nil ? @"normalization" :
            @"not-started";
        dispatch_async(dispatch_get_main_queue(), ^{
            completionCopy(NO, @[], reason);
        });
        return NO;
    }
    dispatch_async(MFPlatformClientQueue, ^{
        MFPlatformClientPublishLiveDisplayAttempt(
            normalized, [pseudonymKeyID copy], revision, inventoryAvailable, completionCopy, 0);
    });
    return YES;
}

+ (BOOL)publishLiveSelectionForClientRecordID:(NSString *)clientRecordID
                              processGeneration:(NSString *)processGeneration
                                     completion:
        (MFPlatformQuickReplySelectionCompletion)completion {
    BOOL recordIDValid = clientRecordID == nil ||
        MFPlatformIsUUID(clientRecordID);
    if (!recordIDValid || !MFPlatformIsUUID(processGeneration) ||
        completion == nil || !MFPlatformClientStarted ||
        MFPlatformClientQueue == nil ||
        ![MFPlatformClientIdentifier isEqualToString:@"wechat"] ||
        ![MFPlatformClientGeneration isEqualToString:processGeneration]) {
        return NO;
    }
    NSString *selectedRecordID = clientRecordID ?: @"";
    MFPlatformQuickReplySelectionCompletion completionCopy =
        [completion copy];
    dispatch_async(MFPlatformClientQueue, ^{
        BOOL accepted = NO;
        NSString *reason = @"transport";
        if (MFPlatformClientHandshake()) {
            NSDictionary *reply = MFPlatformClientSend(
                MFPlatformQuickReplyLiveSelectionMessageID,
                MFPlatformClientAuthenticatedRequest(
                    @"publish-live-selection-v1", @{
                        @"selectedClientRecordID": selectedRecordID
                    }),
                MFPlatformQuickReplyMaximumControlBytes,
                MFPlatformQuickReplyMaximumControlBytes);
            accepted = [reply[@"status"] isEqualToString:@"ok"];
            reason = accepted ? @"completed" :
                (reply == nil ? @"transport" : @"rejected");
            if ([reply[@"status"] isEqualToString:@"session-invalid"]) {
                reason = @"session-invalid";
                @synchronized (MFPlatformQuickReplyTransport.class) {
                    MFPlatformClientServerNonce = nil;
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            completionCopy(accepted, reason);
        });
    });
    return YES;
}

+ (BOOL)publishClientUnreadStateChanges:
        (NSArray<NSDictionary<NSString *, id> *> *)changes
                              completion:
        (MFPlatformQuickReplyUnreadCompletion)completion {
    NSArray *normalized = MFPlatformNormalizeUnreadChanges(changes);
    if (normalized == nil || completion == nil ||
        !MFPlatformClientStarted || MFPlatformClientQueue == nil) {
        return NO;
    }
    MFPlatformQuickReplyUnreadCompletion completionCopy = [completion copy];
    dispatch_async(MFPlatformClientQueue, ^{
        BOOL accepted = NO;
        if (MFPlatformClientHandshake()) {
            NSDictionary *reply = MFPlatformClientSend(
                MFPlatformQuickReplyUnreadMessageID,
                MFPlatformClientAuthenticatedRequest(@"unread-update", @{
                    @"changes": normalized
                }),
                MFPlatformQuickReplyMaximumControlBytes,
                MFPlatformQuickReplyMaximumControlBytes);
            accepted = [reply[@"status"] isEqualToString:@"ok"];
            if ([reply[@"status"] isEqualToString:@"session-invalid"]) {
                @synchronized (MFPlatformQuickReplyTransport.class) {
                    MFPlatformClientServerNonce = nil;
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            completionCopy(accepted);
        });
    });
    return YES;
}

@end
