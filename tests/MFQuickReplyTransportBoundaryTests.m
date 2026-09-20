#import <Foundation/Foundation.h>

#import "../QuickReply/MFQuickReplyTransport.h"
#import "../QuickReply/MFPlatformQuickReplyTransport.h"
#import "../QuickReply/MFQuickReplyPlatform.h"

// tests/run.sh links this boundary binary from the two transports; compile the
// shared production identity mapping into this target so the real handler is
// exercised with the same endpoint configuration it uses in SpringBoard.
#import "../QuickReply/MFQuickReplyPlatform.m"

@interface MFQuickReplyTransport (MFQuickReplyTransportBoundaryTests)

+ (nullable CFDataRef)handleServerMessageID:(SInt32)messageID
                                        data:(nullable CFDataRef)data
    CF_RETURNS_RETAINED;

@end

@interface MFPlatformQuickReplyTransport (MFQuickReplyTransportBoundaryTests)

+ (BOOL)cancelPendingRequestForBundleIdentifier:(NSString *)bundleIdentifier
    requestIdentifier:(NSString *)requestIdentifier;

+ (nullable CFDataRef)handleSpringBoardMessageID:(SInt32)messageID
                                             data:(nullable CFDataRef)data
                                 expectedPlatform:(MFQuickReplyPlatform)expectedPlatform
    CF_RETURNS_RETAINED;

@end

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQuickReplyTransportBoundaryTests failed: %@", message);
        exit(1);
    }
}

static CFDataRef MFPlatformQQReplyForRequest(
    SInt32 messageID,
    NSDictionary<NSString *, id> *request,
    NSException **exceptionOut
) {
    NSError *error = nil;
    NSData *wire = [NSPropertyListSerialization
        dataWithPropertyList:request
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0
                       error:&error];
    MFAssert(error == nil && wire.length > 0,
             @"boundary request must serialize as a property list");
    if (exceptionOut != NULL) {
        *exceptionOut = nil;
    }
    @try {
        return [MFPlatformQuickReplyTransport
            handleSpringBoardMessageID:messageID
                                   data:(__bridge CFDataRef)wire
                       expectedPlatform:MFQuickReplyPlatformQQ];
    } @catch (NSException *exception) {
        if (exceptionOut != NULL) {
            *exceptionOut = exception;
        }
        return NULL;
    }
}

static CFDataRef MFPlatformWeChatReplyForRequest(
    SInt32 messageID,
    NSDictionary<NSString *, id> *request,
    NSException **exceptionOut
) {
    NSError *error = nil;
    NSData *wire = [NSPropertyListSerialization
        dataWithPropertyList:request
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0 error:&error];
    MFAssert(error == nil && wire.length > 0,
             @"WeChat platform request must serialize");
    if (exceptionOut != NULL) {
        *exceptionOut = nil;
    }
    @try {
        return [MFPlatformQuickReplyTransport
            handleSpringBoardMessageID:messageID
                                   data:(__bridge CFDataRef)wire
                       expectedPlatform:MFQuickReplyPlatformWeChat];
    } @catch (NSException *exception) {
        if (exceptionOut != NULL) {
            *exceptionOut = exception;
        }
        return NULL;
    }
}

static NSDictionary<NSString *, id> *MFDecodePlatformReply(CFDataRef reply) {
    NSData *data = CFBridgingRelease(reply);
    NSError *error = nil;
    id decoded = [NSPropertyListSerialization
        propertyListWithData:data
                     options:NSPropertyListImmutable
                      format:NULL
                       error:&error];
    MFAssert(error == nil && [decoded isKindOfClass:NSDictionary.class],
             @"platform reply must be a property-list dictionary");
    return decoded;
}

static CFDataRef MFWeChatReplyForRequest(
    NSDictionary<NSString *, id> *request,
    NSException **exceptionOut
) {
    NSError *error = nil;
    NSData *wire = [NSPropertyListSerialization
        dataWithPropertyList:request
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0
                       error:&error];
    MFAssert(error == nil && wire.length > 0,
             @"WeChat boundary request must serialize as a property list");
    if (exceptionOut != NULL) {
        *exceptionOut = nil;
    }
    @try {
        return [MFQuickReplyTransport handleServerMessageID:1
                                                        data:(__bridge CFDataRef)wire];
    } @catch (NSException *exception) {
        if (exceptionOut != NULL) {
            *exceptionOut = exception;
        }
        return NULL;
    }
}

static NSDictionary<NSString *, id> *MFWeChatHelloRequest(
    NSString *generation,
    NSString *clientNonce
) {
    return @{
        @"protocolVersion": @1,
        @"operation": @"hello",
        @"bundleIdentifier": @"com.tencent.xin",
        @"processName": @"WeChat",
        @"processGeneration": generation,
        @"clientNonce": clientNonce
    };
}

static void MFAssertWeChatTransportRejectsMalformedHelloStrings(void) {
    NSString *generation = NSUUID.UUID.UUIDString;
    NSString *clientNonce = NSUUID.UUID.UUIDString;
    NSDictionary<NSString *, id> *hello = MFWeChatHelloRequest(
        generation,
        clientNonce
    );

    NSException *exception = nil;
    CFDataRef firstReply = MFWeChatReplyForRequest(hello, &exception);
    MFAssert(exception == nil && firstReply != NULL,
             @"valid WeChat hello must not throw and must return a response");
    NSDictionary<NSString *, id> *firstResponse =
        MFDecodePlatformReply(firstReply);
    NSString *serverNonce = firstResponse[@"serverNonce"];
    MFAssert([firstResponse[@"status"] isEqualToString:@"ok"] &&
                 [serverNonce isKindOfClass:NSString.class] &&
                 serverNonce.length == 36,
             @"valid WeChat hello must establish a server nonce");

    CFDataRef duplicateReply = MFWeChatReplyForRequest(hello, &exception);
    MFAssert(exception == nil && duplicateReply != NULL,
             @"duplicate WeChat hello must not throw and must return a response");
    NSDictionary<NSString *, id> *duplicateResponse =
        MFDecodePlatformReply(duplicateReply);
    MFAssert([duplicateResponse[@"serverNonce"] isEqualToString:serverNonce],
             @"duplicate WeChat hello must retain its same-session server nonce");

    NSArray<NSString *> *stringFields = @[
        @"bundleIdentifier", @"processName"
    ];
    NSArray *nonStringPropertyListValues = @[
        @1, @[@"WeChat"]
    ];
    for (NSUInteger index = 0; index < stringFields.count; index += 1) {
        NSMutableDictionary<NSString *, id> *malformed = [hello mutableCopy];
        malformed[stringFields[index]] = nonStringPropertyListValues[index];
        exception = nil;
        CFDataRef malformedReply = MFWeChatReplyForRequest(
            malformed,
            &exception
        );
        MFAssert(exception == nil && malformedReply != NULL,
                 [NSString stringWithFormat:
                     @"malformed WeChat hello field %@ must not throw and must return a response (%@)",
                     stringFields[index], exception.name ?: @"unknown"]);
        MFAssert(CFDataGetLength(malformedReply) > 0 &&
                     CFDataGetLength(malformedReply) <= 16 * 1024,
                 @"malformed WeChat hello must receive a bounded response");
        NSDictionary<NSString *, id> *malformedResponse =
            MFDecodePlatformReply(malformedReply);
        MFAssert([malformedResponse[@"status"] isEqualToString:@"invalid"],
                 @"malformed WeChat hello must receive an invalid response");
    }

    CFDataRef stateNeutralReply = MFWeChatReplyForRequest(hello, &exception);
    MFAssert(exception == nil && stateNeutralReply != NULL,
             @"rejected malformed hello must not disrupt the WeChat session");
    NSDictionary<NSString *, id> *stateNeutralResponse =
        MFDecodePlatformReply(stateNeutralReply);
    MFAssert([stateNeutralResponse[@"serverNonce"]
                  isEqualToString:serverNonce],
             @"rejected malformed hello must retain the WeChat server nonce");
}

static NSDictionary<NSString *, id> *MFQQHelloRequest(
    NSString *generation,
    NSString *clientNonce
) {
    return @{
        @"protocolVersion": @1,
        @"op": @"hello",
        @"platform": @"qq",
        @"bundleIdentifier": @"com.tencent.mqq",
        @"processName": @"QQ",
        @"processGeneration": generation,
        @"clientNonce": clientNonce
    };
}

static void MFAssertQQPlatformTransportRejectsMalformedStrings(void) {
    NSString *generation = NSUUID.UUID.UUIDString;
    NSString *clientNonce = NSUUID.UUID.UUIDString;
    NSDictionary<NSString *, id> *hello = MFQQHelloRequest(
        generation, clientNonce
    );

    NSException *exception = nil;
    CFDataRef firstReply = MFPlatformQQReplyForRequest(
        100, hello, &exception
    );
    MFAssert(exception == nil && firstReply != NULL,
             @"valid QQ hello must not throw and must return a response");
    NSDictionary<NSString *, id> *firstResponse =
        MFDecodePlatformReply(firstReply);
    NSString *serverNonce = firstResponse[@"serverNonce"];
    MFAssert([firstResponse[@"status"] isEqualToString:@"ok"] &&
                 [serverNonce isKindOfClass:NSString.class] &&
                 serverNonce.length == 36,
             @"valid QQ hello must establish a server nonce");

    CFDataRef duplicateReply = MFPlatformQQReplyForRequest(
        100, hello, &exception
    );
    MFAssert(exception == nil && duplicateReply != NULL,
             @"duplicate QQ hello must not throw and must return a response");
    NSDictionary<NSString *, id> *duplicateResponse =
        MFDecodePlatformReply(duplicateReply);
    MFAssert([duplicateResponse[@"serverNonce"] isEqualToString:serverNonce],
             @"duplicate QQ hello must retain its same-session server nonce");

    NSArray<NSString *> *stringFields = @[
        @"op", @"platform", @"bundleIdentifier", @"processName"
    ];
    NSArray *nonStringPropertyListValues = @[
        @1, @[@"qq"], @{@"unexpected": @"value"}, @0
    ];
    for (NSUInteger index = 0; index < stringFields.count; index += 1) {
        NSMutableDictionary<NSString *, id> *malformed = [hello mutableCopy];
        malformed[stringFields[index]] = nonStringPropertyListValues[index];
        exception = nil;
        CFDataRef malformedReply = MFPlatformQQReplyForRequest(
            100, malformed, &exception
        );
        MFAssert(exception == nil,
                 [NSString stringWithFormat:
                     @"malformed QQ hello field %@ must not throw (%@)",
                     stringFields[index], exception.name ?: @"unknown"]);
        MFAssert(malformedReply == NULL,
                 [NSString stringWithFormat:
                     @"malformed QQ hello field %@ must be rejected",
                     stringFields[index]]);
        if (malformedReply != NULL) {
            CFRelease(malformedReply);
        }
    }

    NSMutableDictionary<NSString *, id> *malformedFetch = [@{
        @"protocolVersion": @1,
        @"op": @"fetch",
        @"platform": @"qq",
        @"bundleIdentifier": @"com.tencent.mqq",
        @"processGeneration": generation,
        @"clientNonce": clientNonce,
        @"serverNonce": serverNonce
    } mutableCopy];
    malformedFetch[@"op"] = @[@"fetch"];
    exception = nil;
    CFDataRef malformedFetchReply = MFPlatformQQReplyForRequest(
        102, malformedFetch, &exception
    );
    MFAssert(exception == nil,
             [NSString stringWithFormat:
                 @"malformed authenticated QQ operation must not throw (%@)",
                 exception.name ?: @"unknown"]);
    if (malformedFetchReply != NULL) {
        NSDictionary<NSString *, id> *malformedFetchResponse =
            MFDecodePlatformReply(malformedFetchReply);
        MFAssert([malformedFetchResponse[@"status"]
                      isEqualToString:@"session-invalid"] ||
                     [malformedFetchResponse[@"status"]
                      isEqualToString:@"rejected"],
                 @"malformed authenticated QQ operation must receive a bounded rejection");
    }

    CFDataRef stateNeutralReply = MFPlatformQQReplyForRequest(
        100, hello, &exception
    );
    MFAssert(exception == nil && stateNeutralReply != NULL,
             @"rejected malformed requests must not disrupt the QQ session");
    NSDictionary<NSString *, id> *stateNeutralResponse =
        MFDecodePlatformReply(stateNeutralReply);
    MFAssert([stateNeutralResponse[@"serverNonce"]
                  isEqualToString:serverNonce],
             @"rejected malformed requests must retain the QQ server nonce");
}

static void MFAssertQQLiveDisplayBoundary(void) {
    NSString *generation = NSUUID.UUID.UUIDString;
    NSString *clientNonce = NSUUID.UUID.UUIDString;
    NSException *exception = nil;
    NSDictionary<NSString *, id> *helloResponse = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(100,
            MFQQHelloRequest(generation, clientNonce), &exception));
    NSString *serverNonce = helloResponse[@"serverNonce"];
    MFAssert(exception == nil &&
                 [helloResponse[@"status"] isEqualToString:@"ok"] &&
                 serverNonce.length == 36,
             @"QQ live boundary requires an authenticated hello");

    NSString *recordID = NSUUID.UUID.UUIDString;
    NSString *pseudonymKeyID = NSUUID.UUID.UUIDString;
    NSMutableData *stablePseudonym = [NSMutableData dataWithLength:32];
    memset(stablePseudonym.mutableBytes, 0x5a, stablePseudonym.length);
    NSDictionary<NSString *, id> *item = @{
        @"clientRecordID": recordID,
        @"stableSessionPseudonym": stablePseudonym,
        @"ordinal": @0,
        @"avatarData": [@"avatar" dataUsingEncoding:NSUTF8StringEncoding],
        @"nickname": @"QQ 当前会话",
        @"selected": @NO,
        @"hasUnread": @YES,
        @"activationAvailable": @NO
    };
    NSDictionary<NSString *, id> *request = @{
        @"protocolVersion": @1,
        @"op": @"publish-live-display-v2",
        @"platform": @"qq",
        @"bundleIdentifier": @"com.tencent.mqq",
        @"processGeneration": generation,
        @"clientNonce": clientNonce,
        @"serverNonce": serverNonce,
        @"pseudonymKeyID": pseudonymKeyID,
        @"revision": @1,
        @"rebindComplete": @YES,
        @"items": @[item]
    };
    CFDataRef replyData = MFPlatformQQReplyForRequest(
        105, request, &exception);
    MFAssert(exception == nil && replyData != NULL,
             @"message 105 must return a bounded response");
    NSDictionary<NSString *, id> *response = MFDecodePlatformReply(replyData);
    NSArray<NSDictionary<NSString *, id> *> *mappings = response[@"mappings"];
    MFAssert([response[@"status"] isEqualToString:@"ok"] &&
                 mappings.count == 1 && mappings.firstObject.count == 2,
             @"valid live display must return value-only mappings");

    NSDictionary<NSString *, id> *snapshot =
        [MFPlatformQuickReplyTransport
            latestSpringBoardSnapshotForBundleIdentifier:@"com.tencent.mqq"];
    NSString *handle = mappings.firstObject[@"opaqueHandle"];
    MFAssert([snapshot[@"channel"]
                  isEqualToString:@"publish-live-display-v2"] &&
                 [snapshot[@"pseudonymKeyID"]
                    isEqualToString:pseudonymKeyID] &&
                 [snapshot[@"items"][0]
                    [@"stableSessionPseudonym"] length] == 32 &&
                 [snapshot[@"items"][0][@"nickname"]
                    isEqualToString:@"QQ 当前会话"] &&
                 [snapshot[@"revision"] unsignedLongLongValue] == 1 &&
                 [snapshot[@"items"] count] == 1 && handle.length == 36,
             @"SpringBoard must expose the authoritative live snapshot");

    NSDictionary<NSString *, id> *previewRequest = @{
        @"protocolVersion": @1,
        @"op": @"read-blacklist-live-preview-v1",
        @"platform": @"qq",
        @"bundleIdentifier": @"com.tencent.mqq",
        @"pseudonymKeyID": pseudonymKeyID,
        @"blacklistedPseudonyms": @[stablePseudonym]
    };
    CFDataRef previewReplyData = MFPlatformQQReplyForRequest(
        106, previewRequest, &exception);
    MFAssert(exception == nil && previewReplyData != NULL,
             @"message 106 must return a bounded QQ blacklist preview");
    NSDictionary<NSString *, id> *previewResponse =
        MFDecodePlatformReply(previewReplyData);
    NSArray<NSDictionary<NSString *, id> *> *previewItems =
        previewResponse[@"items"];
    MFAssert([previewResponse[@"status"] isEqualToString:@"ok"] &&
                 [previewResponse[@"pseudonymKeyID"]
                    isEqualToString:pseudonymKeyID] &&
                 previewItems.count == 1 &&
                 [previewItems[0][@"nickname"]
                    isEqualToString:@"QQ 当前会话"] &&
                 [previewItems[0][@"avatarData"]
                    isEqual:item[@"avatarData"]] &&
                 previewItems[0][@"opaqueHandle"] == nil &&
                 [[NSSet setWithArray:previewItems[0].allKeys]
                    isEqualToSet:[NSSet setWithArray:@[
                        @"stableSessionPseudonym", @"avatarData",
                        @"nickname", @"ordinal"
                    ]]],
             @"preview must return only the current blacklisted avatar and nickname");
    MFAssert([MFPlatformQuickReplyTransport
                 enqueueActivationForBundleIdentifier:@"com.tencent.mqq"
                 opaqueHandle:handle
                 timeToLive:1.0
                 completion:^(__unused NSString *requestIdentifier,
                              __unused BOOL acknowledged,
                              __unused BOOL success,
                              __unused NSString *reasonCode) {}] == nil,
             @"display-only QQ item must not enqueue activation");

    NSMutableDictionary<NSString *, id> *badItem = [item mutableCopy];
    badItem[@"stableSessionPseudonym"] = [NSMutableData dataWithLength:31];
    NSMutableDictionary<NSString *, id> *badRequest = [request mutableCopy];
    badRequest[@"revision"] = @2;
    badRequest[@"items"] = @[badItem];
    NSDictionary<NSString *, id> *badResponse = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(105, badRequest, &exception));
    MFAssert([badResponse[@"status"] isEqualToString:@"rejected"],
             @"wrong-length stable pseudonym must be rejected");

    NSMutableDictionary<NSString *, id> *clear = [request mutableCopy];
    clear[@"revision"] = @3;
    clear[@"items"] = @[];
    NSDictionary<NSString *, id> *clearResponse = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(105, clear, &exception));
    snapshot = [MFPlatformQuickReplyTransport
        latestSpringBoardSnapshotForBundleIdentifier:@"com.tencent.mqq"];
    MFAssert([clearResponse[@"status"] isEqualToString:@"ok"] &&
                 [snapshot[@"items"] count] == 0 &&
                 [snapshot[@"rebindComplete"] isEqual:@YES],
             @"positive empty live publication must clear the Dock");

    NSMutableDictionary *unavailable = [request mutableCopy];
    unavailable[@"revision"] = @4;
    unavailable[@"rebindComplete"] = @NO;
    unavailable[@"items"] = @[];
    NSDictionary *unavailableResponse = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(105, unavailable, &exception));
    snapshot = [MFPlatformQuickReplyTransport
        latestSpringBoardSnapshotForBundleIdentifier:@"com.tencent.mqq"];
    MFAssert([unavailableResponse[@"status"] isEqual:@"ok"] &&
        [snapshot[@"rebindComplete"] isEqual:@NO] &&
        [snapshot[@"items"] count] == 0,
        @"authenticated unavailable inventory must hide the live Dock");
    NSMutableDictionary *partialUnavailable = [unavailable mutableCopy];
    partialUnavailable[@"revision"] = @5;
    partialUnavailable[@"items"] = @[item];
    NSDictionary *partialResponse = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(105, partialUnavailable, &exception));
    MFAssert([partialResponse[@"status"] isEqual:@"rejected"],
        @"unavailable payload must not carry partial records");
    NSMutableDictionary *divergent = [unavailable mutableCopy];
    divergent[@"rebindComplete"] = @YES;
    NSDictionary *divergentResponse = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(105, divergent, &exception));
    MFAssert([divergentResponse[@"status"] isEqual:@"rejected"],
        @"same revision must not change unavailable into authoritative empty");
    NSDictionary *lateResponse = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(105, request, &exception));
    MFAssert([lateResponse[@"status"] isEqual:@"rejected"],
        @"late available publication cannot reenable invalidated inventory");

    NSMutableDictionary *actionableItem = [item mutableCopy];
    actionableItem[@"activationAvailable"] = @YES;
    NSMutableDictionary *actionable = [request mutableCopy];
    actionable[@"revision"] = @5;
    actionable[@"items"] = @[actionableItem];
    NSDictionary *actionableReply = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(105, actionable, &exception));
    NSString *actionableHandle = actionableReply[@"mappings"][0][@"opaqueHandle"];
    __block BOOL pendingCompleted = NO, pendingSuccess = YES;
    NSString *pendingID = [MFPlatformQuickReplyTransport
        enqueueActivationForBundleIdentifier:@"com.tencent.mqq"
        opaqueHandle:actionableHandle timeToLive:2.0
        completion:^(__unused NSString *identifier, __unused BOOL acknowledged,
            BOOL success, __unused NSString *reason) {
            pendingCompleted = YES; pendingSuccess = success;
        }];
    MFAssert(pendingID.length == 36, @"current actionable handle must enqueue before invalidation");
    unavailable[@"revision"] = @6;
    MFDecodePlatformReply(MFPlatformQQReplyForRequest(105, unavailable, &exception));
    NSMutableDictionary *lateAck = [request mutableCopy];
    [lateAck removeObjectsForKeys:@[@"pseudonymKeyID",@"revision",@"rebindComplete",@"items"]];
    lateAck[@"op"] = @"ack"; lateAck[@"requestID"] = pendingID;
    lateAck[@"success"] = @YES; lateAck[@"reasonCode"] = @"completed";
    NSDictionary *lateAckReply = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(103, lateAck, &exception));
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    MFAssert([lateAckReply[@"status"] isEqual:@"rejected"] && pendingCompleted && !pendingSuccess &&
        ![MFPlatformQuickReplyTransport recordExistsForOpaqueHandle:actionableHandle
            bundleIdentifier:@"com.tencent.mqq"],
        @"unavailable must cancel pending activation and reject late positive ACK");

    MFAssert([MFPlatformQuickReplyTransport respondsToSelector:
        @selector(cancelPendingRequestForBundleIdentifier:requestIdentifier:)],
        @"transport needs exact request cancellation before activation dispatch");
    actionable[@"revision"] = @7;
    actionableReply = MFDecodePlatformReply(MFPlatformQQReplyForRequest(105, actionable, &exception));
    actionableHandle = actionableReply[@"mappings"][0][@"opaqueHandle"];
    __block NSString *cancelReason = nil;
    NSString *cancelID = [MFPlatformQuickReplyTransport
        enqueueActivationForBundleIdentifier:@"com.tencent.mqq"
        opaqueHandle:actionableHandle timeToLive:2.0
        completion:^(__unused NSString *identifier, __unused BOOL acknowledged,
            __unused BOOL success, NSString *reason) { cancelReason = reason; }];
    MFAssert(![MFPlatformQuickReplyTransport cancelPendingRequestForBundleIdentifier:@"com.tencent.mqq"
        requestIdentifier:NSUUID.UUID.UUIDString] &&
        [MFPlatformQuickReplyTransport cancelPendingRequestForBundleIdentifier:@"com.tencent.mqq"
        requestIdentifier:cancelID], @"wrong ID must not consume the cancellable request");
    NSMutableDictionary *fetch = [lateAck mutableCopy];
    [fetch removeObjectsForKeys:@[@"requestID",@"success",@"reasonCode"]];
    fetch[@"op"] = @"fetch";
    NSDictionary *afterCancel = MFDecodePlatformReply(MFPlatformQQReplyForRequest(102, fetch, &exception));
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    MFAssert(![afterCancel[@"hasCommand"] boolValue] &&
        [cancelReason isEqual:@"superseded-before-dispatch"],
        @"cancelled unissued activation must disappear from fetch and complete once");

    __block BOOL issuedCompleted = NO, issuedSuccess = YES;
    NSString *issuedID = [MFPlatformQuickReplyTransport
        enqueueActivationForBundleIdentifier:@"com.tencent.mqq"
        opaqueHandle:actionableHandle timeToLive:2.0
        completion:^(__unused NSString *identifier, __unused BOOL acknowledged,
            BOOL success, __unused NSString *reason) { issuedCompleted = YES; issuedSuccess = success; }];
    NSDictionary *issued = MFDecodePlatformReply(MFPlatformQQReplyForRequest(102, fetch, &exception));
    MFAssert([issued[@"requestID"] isEqual:issuedID] &&
        ![MFPlatformQuickReplyTransport cancelPendingRequestForBundleIdentifier:@"com.tencent.mqq"
            requestIdentifier:issuedID], @"already-fetched activation cannot claim cancellation");
    unavailable[@"revision"] = @8;
    MFDecodePlatformReply(MFPlatformQQReplyForRequest(105, unavailable, &exception));
    lateAck[@"requestID"] = issuedID;
    NSDictionary *issuedAck = MFDecodePlatformReply(MFPlatformQQReplyForRequest(103, lateAck, &exception));
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    MFAssert([issuedAck[@"status"] isEqual:@"ok"] && issuedCompleted && !issuedSuccess,
        @"dispatched activation retains ACK ownership but cannot succeed after invalidation");

    actionable[@"revision"] = @9;
    MFDecodePlatformReply(MFPlatformQQReplyForRequest(105, actionable, &exception));
    NSData *challenge = [NSMutableData dataWithLength:32];
    NSString *challengeID = [MFPlatformQuickReplyTransport
        registerNotificationIdentityChallengeForBundleIdentifier:@"com.tencent.mqq"
        challengeKey:challenge candidateTokens:@[challenge] timeToLive:12.0];
    NSString *lookupID = [MFPlatformQuickReplyTransport
        enqueueNotificationActivationForBundleIdentifier:@"com.tencent.mqq"
        challengeIdentifier:challengeID timeToLive:2.0
        completion:^(__unused NSString *identifier, __unused BOOL acknowledged,
            __unused BOOL success, __unused NSString *reason) {}];
    NSDictionary *lookup = MFDecodePlatformReply(MFPlatformQQReplyForRequest(102, fetch, &exception));
    MFAssert(lookupID.length == 36 && [lookup[@"commandKind"] isEqual:@"notification-lookup"] &&
        [MFPlatformQuickReplyTransport cancelPendingRequestForBundleIdentifier:@"com.tencent.mqq"
            requestIdentifier:lookupID], @"read-only lookup remains cancellable after fetch");
    NSMutableDictionary *lookupAck = [fetch mutableCopy];
    lookupAck[@"op"] = @"notification-lookup-ack"; lookupAck[@"requestID"] = lookupID;
    lookupAck[@"clientRecordID"] = recordID; lookupAck[@"reasonCode"] = @"matched";
    NSDictionary *lookupAckReply = MFDecodePlatformReply(MFPlatformQQReplyForRequest(108, lookupAck, &exception));
    NSDictionary *afterLookupCancel = MFDecodePlatformReply(MFPlatformQQReplyForRequest(102, fetch, &exception));
    MFAssert([lookupAckReply[@"status"] isEqual:@"rejected"] &&
        ![afterLookupCancel[@"hasCommand"] boolValue],
        @"late lookup ACK must not turn a cancelled request into activation");
}

static void MFAssertWeChatPlatformLiveDisplayBoundary(void) {
    NSString *generation = NSUUID.UUID.UUIDString;
    NSString *clientNonce = NSUUID.UUID.UUIDString;
    NSDictionary *hello = @{
        @"protocolVersion": @1,
        @"op": @"hello",
        @"platform": @"wechat",
        @"bundleIdentifier": @"com.tencent.xin",
        @"processName": @"WeChat",
        @"processGeneration": generation,
        @"clientNonce": clientNonce
    };
    NSException *exception = nil;
    CFDataRef helloReplyData = MFPlatformWeChatReplyForRequest(
        100, hello, &exception);
    MFAssert(exception == nil && helloReplyData != NULL,
             @"WeChat platform hello did not reach SpringBoard state");
    NSDictionary *helloReply = MFDecodePlatformReply(helloReplyData);
    NSString *serverNonce = helloReply[@"serverNonce"];
    MFAssert([helloReply[@"status"] isEqualToString:@"ok"] &&
             serverNonce.length == 36,
             @"WeChat platform hello was not accepted");

    NSMutableData *pseudonym = [NSMutableData dataWithLength:32];
    memset(pseudonym.mutableBytes, 0x77, pseudonym.length);
    NSString *keyID = NSUUID.UUID.UUIDString;
    NSDictionary *item = @{
        @"clientRecordID": NSUUID.UUID.UUIDString,
        @"stableSessionPseudonym": pseudonym,
        @"ordinal": @0,
        @"avatarData": [@"wechat-avatar"
            dataUsingEncoding:NSUTF8StringEncoding],
        @"nickname": @"微信当前会话",
        @"selected": @NO,
        @"hasUnread": @YES,
        @"activationAvailable": @NO
    };
    NSDictionary *request = @{
        @"protocolVersion": @1,
        @"op": @"publish-live-display-v2",
        @"platform": @"wechat",
        @"bundleIdentifier": @"com.tencent.xin",
        @"processGeneration": generation,
        @"clientNonce": clientNonce,
        @"serverNonce": serverNonce,
        @"pseudonymKeyID": keyID,
        @"revision": @1,
        @"rebindComplete": @YES,
        @"items": @[item]
    };
    CFDataRef replyData = MFPlatformWeChatReplyForRequest(
        105, request, &exception);
    MFAssert(exception == nil && replyData != NULL,
             @"WeChat live-display message did not return a response");
    NSDictionary *reply = MFDecodePlatformReply(replyData);
    MFAssert([reply[@"status"] isEqualToString:@"ok"],
             @"WeChat live-display message was rejected");
    NSString *handle = reply[@"mappings"][0][@"opaqueHandle"];
    NSDictionary *snapshot = [MFPlatformQuickReplyTransport
        latestSpringBoardSnapshotForBundleIdentifier:@"com.tencent.xin"];
    MFAssert([snapshot[@"channel"]
                isEqualToString:@"publish-live-display-v2"] &&
             [snapshot[@"pseudonymKeyID"] isEqualToString:keyID] &&
             [snapshot[@"items"] count] == 1 &&
             [snapshot[@"items"][0][@"nickname"]
                isEqualToString:@"微信当前会话"] &&
             ![snapshot[@"items"][0][@"activationAvailable"] boolValue],
             @"SpringBoard did not retain the WeChat display-only snapshot");

    NSString *clientRecordID = item[@"clientRecordID"];
    NSDictionary *selectionSet = @{
        @"protocolVersion": @1,
        @"op": @"publish-live-selection-v1",
        @"platform": @"wechat",
        @"bundleIdentifier": @"com.tencent.xin",
        @"processGeneration": generation,
        @"clientNonce": clientNonce,
        @"serverNonce": serverNonce,
        @"selectedClientRecordID": clientRecordID
    };
    NSDictionary *selectionSetResponse = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(
            107, selectionSet, &exception));
    snapshot = [MFPlatformQuickReplyTransport
        latestSpringBoardSnapshotForBundleIdentifier:@"com.tencent.xin"];
    MFAssert([selectionSetResponse[@"status"] isEqualToString:@"ok"] &&
             [snapshot[@"items"][0][@"selected"] boolValue] &&
             [snapshot[@"items"][0][@"opaqueHandle"]
                isEqualToString:handle] &&
             [snapshot[@"revision"] isEqual:@1],
             @"current WeChat conversation did not update as a lightweight selection delta");

    NSMutableDictionary *staleSelection = [selectionSet mutableCopy];
    staleSelection[@"selectedClientRecordID"] = NSUUID.UUID.UUIDString;
    NSDictionary *staleResponse = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(107, staleSelection, &exception));
    MFAssert([staleResponse[@"status"] isEqualToString:@"rejected"],
             @"an unknown client record selected a live conversation");

    NSMutableDictionary *selectionClear = [selectionSet mutableCopy];
    selectionClear[@"selectedClientRecordID"] = @"";
    NSDictionary *selectionClearResponse = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(107, selectionClear, &exception));
    snapshot = [MFPlatformQuickReplyTransport
        latestSpringBoardSnapshotForBundleIdentifier:@"com.tencent.xin"];
    MFAssert([selectionClearResponse[@"status"] isEqualToString:@"ok"] &&
             ![snapshot[@"items"][0][@"selected"] boolValue] &&
             [snapshot[@"revision"] isEqual:@1],
             @"visible non-chat page did not clear WeChat selection by delta");
}

static void MFAssertQQLiveNotificationChallengeBoundary(void) {
    NSString *generation = NSUUID.UUID.UUIDString;
    NSString *clientNonce = NSUUID.UUID.UUIDString;
    NSException *exception = nil;
    NSDictionary *helloResponse = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(100, @{
            @"protocolVersion": @1,
            @"op": @"hello",
            @"platform": @"qq",
            @"bundleIdentifier": @"com.tencent.mqq",
            @"processName": @"QQ",
            @"processGeneration": generation,
            @"clientNonce": clientNonce
        }, &exception));
    NSString *serverNonce = helloResponse[@"serverNonce"];
    MFAssert(exception == nil && serverNonce.length == 36,
             @"notification challenge requires a current QQ generation");

    NSString *pseudonymKeyID = NSUUID.UUID.UUIDString;
    NSDictionary *emptyPublished = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(105, @{
            @"protocolVersion": @1,
            @"op": @"publish-live-display-v2",
            @"platform": @"qq",
            @"bundleIdentifier": @"com.tencent.mqq",
            @"processGeneration": generation,
            @"clientNonce": clientNonce,
            @"serverNonce": serverNonce,
            @"pseudonymKeyID": pseudonymKeyID,
            @"revision": @1,
            @"rebindComplete": @YES,
            @"items": @[]
        }, &exception));
    MFAssert([emptyPublished[@"status"] isEqualToString:@"ok"] &&
                 [emptyPublished[@"mappings"] count] == 0,
             @"a cold QQ generation must admit its first empty observation");

    NSString *recordID = NSUUID.UUID.UUIDString;
    NSMutableData *pseudonym = [NSMutableData dataWithLength:32];
    memset(pseudonym.mutableBytes, 0x39, pseudonym.length);

    NSMutableData *challengeKey = [NSMutableData dataWithLength:32];
    NSMutableData *challengeToken = [NSMutableData dataWithLength:32];
    memset(challengeKey.mutableBytes, 0x51, challengeKey.length);
    memset(challengeToken.mutableBytes, 0x62, challengeToken.length);
    NSString *challengeID = [MFPlatformQuickReplyTransport
        registerNotificationIdentityChallengeForBundleIdentifier:
            @"com.tencent.mqq"
        challengeKey:challengeKey
        candidateTokens:@[challengeToken]
        timeToLive:12.0];
    MFAssert(challengeID.length == 36 &&
                 [MFPlatformQuickReplyTransport
                     notificationIdentityChallengeExists:challengeID
                     bundleIdentifier:@"com.tencent.mqq"],
             @"bounded notification challenge was not retained before routing");
    MFAssert([MFPlatformQuickReplyTransport notificationIdentityChallengeCanBeEnqueued:challengeID bundleIdentifier:@"com.tencent.mqq"],
        @"a prepared challenge must expose usable lifetime without consuming it");

    __block BOOL completionCalled = NO;
    __block BOOL completionSucceeded = NO;
    __block NSString *requestID = nil;
    requestID = [MFPlatformQuickReplyTransport
        enqueueNotificationActivationForBundleIdentifier:@"com.tencent.mqq"
        challengeIdentifier:challengeID
        timeToLive:4.0
        completion:^(NSString *completedRequestID,
                     BOOL acknowledged,
                     BOOL success,
                     NSString *reasonCode) {
            completionCalled = [completedRequestID isEqualToString:requestID];
            completionSucceeded = acknowledged && success &&
                [reasonCode isEqualToString:@"completed"];
        }];
    MFAssert(requestID.length == 36,
             @"current generation did not admit the notification lookup");
    MFAssert(![MFPlatformQuickReplyTransport notificationIdentityChallengeCanBeEnqueued:challengeID bundleIdentifier:@"com.tencent.mqq"],
        @"a consumed challenge cannot be reused by a later waiting cycle");

    NSDictionary *authenticated = @{
        @"protocolVersion": @1,
        @"platform": @"qq",
        @"bundleIdentifier": @"com.tencent.mqq",
        @"processGeneration": generation,
        @"clientNonce": clientNonce,
        @"serverNonce": serverNonce
    };
    NSMutableDictionary *fetchRequest = [authenticated mutableCopy];
    fetchRequest[@"op"] = @"fetch";
    NSDictionary *lookup = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(102, fetchRequest, &exception));
    MFAssert([lookup[@"status"] isEqualToString:@"ok"] &&
                 [lookup[@"commandKind"] isEqualToString:
                    @"notification-lookup"] &&
                 [lookup[@"requestID"] isEqualToString:requestID] &&
                 [lookup[@"challengeKey"] isEqualToData:challengeKey] &&
                 [lookup[@"candidateTokens"] isEqualToArray:
                    @[challengeToken]],
             @"client did not receive the authenticated one-time lookup phase");

    NSMutableDictionary *lookupAck = [authenticated mutableCopy];
    lookupAck[@"op"] = @"notification-lookup-ack";
    lookupAck[@"requestID"] = requestID;
    lookupAck[@"clientRecordID"] = @"";
    lookupAck[@"reasonCode"] = @"not-found";
    NSDictionary *notFoundAckResponse = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(108, lookupAck, &exception));
    [[NSRunLoop currentRunLoop]
        runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    MFAssert([notFoundAckResponse[@"status"] isEqualToString:@"ok"] &&
                 ![notFoundAckResponse[@"notificationLookupReady"]
                    boolValue] &&
                 !completionCalled,
             @"cold-start not-found must wait for a newer current-generation snapshot");

    NSDictionary *unchangedFetch = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(102, fetchRequest, &exception));
    MFAssert([unchangedFetch[@"status"] isEqualToString:@"ok"] &&
                 ![unchangedFetch[@"hasCommand"] boolValue],
             @"not-found must not busy-loop against the same live revision");

    NSDictionary *published = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(105, @{
            @"protocolVersion": @1,
            @"op": @"publish-live-display-v2",
            @"platform": @"qq",
            @"bundleIdentifier": @"com.tencent.mqq",
            @"processGeneration": generation,
            @"clientNonce": clientNonce,
            @"serverNonce": serverNonce,
            @"pseudonymKeyID": pseudonymKeyID,
            @"revision": @2,
            @"rebindComplete": @YES,
            @"items": @[@{
                @"clientRecordID": recordID,
                @"stableSessionPseudonym": pseudonym,
                @"ordinal": @0,
                @"avatarData": [NSData data],
                @"nickname": @"QQ 通知目标",
                @"selected": @YES,
                @"hasUnread": @NO,
                @"activationAvailable": @YES
            }]
        }, &exception));
    NSString *handle = published[@"mappings"][0][@"opaqueHandle"];
    MFAssert([published[@"status"] isEqualToString:@"ok"] &&
                 [published[@"notificationLookupReady"] boolValue] &&
                 handle.length == 36 &&
                 [MFPlatformQuickReplyTransport
                     recordExistsForOpaqueHandle:handle
                     bundleIdentifier:@"com.tencent.mqq"] &&
                 [MFPlatformQuickReplyTransport
                     setSpringBoardUnreadState:YES
                     forOpaqueHandle:handle
                     bundleIdentifier:@"com.tencent.mqq"],
             @"newer live-v2 snapshot must provide the current target handle");
    NSDictionary *snapshot = [MFPlatformQuickReplyTransport
        latestSpringBoardSnapshotForBundleIdentifier:@"com.tencent.mqq"];
    MFAssert([snapshot[@"items"][0][@"hasUnread"] boolValue],
             @"live-v2 unread update did not reach the current snapshot");

    NSDictionary *retriedLookup = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(102, fetchRequest, &exception));
    MFAssert([retriedLookup[@"status"] isEqualToString:@"ok"] &&
                 [retriedLookup[@"commandKind"] isEqualToString:
                    @"notification-lookup"] &&
                 [retriedLookup[@"requestID"] isEqualToString:requestID] &&
                 [retriedLookup[@"challengeKey"] isEqualToData:
                    challengeKey] &&
                 [retriedLookup[@"candidateTokens"] isEqualToArray:
                    @[challengeToken]],
             @"a newer revision must retry the same bounded lookup request");

    lookupAck[@"clientRecordID"] = recordID;
    lookupAck[@"reasonCode"] = @"matched";
    NSDictionary *lookupAckResponse = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(108, lookupAck, &exception));
    MFAssert([lookupAckResponse[@"status"] isEqualToString:@"ok"] &&
                 [lookupAckResponse[@"nextCommand"]
                    isEqualToString:@"activation"],
             @"selected display state must still dispatch native activation for current-request confirmation");
    NSDictionary *duplicateLookupAck = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(108, lookupAck, &exception));
    MFAssert([duplicateLookupAck[@"status"] isEqualToString:@"rejected"],
        @"a lost lookup ACK reply must be reconciled by fetching the actual next phase");
    MFAssert(!completionCalled && [[MFPlatformQuickReplyTransport
        latestSpringBoardSnapshotForBundleIdentifier:@"com.tencent.mqq"][@"items"][0][@"hasUnread"] boolValue],
        @"identity lookup must not complete navigation or clear unread from a cached selected flag");

    NSDictionary *activation = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(102, fetchRequest, &exception));
    MFAssert([activation[@"commandKind"] isEqualToString:@"activation"] &&
                 [activation[@"opaqueHandle"] isEqualToString:handle],
             @"lookup did not advance to normal current-handle activation");

    NSMutableDictionary *activationAck = [authenticated mutableCopy];
    activationAck[@"op"] = @"ack";
    activationAck[@"requestID"] = requestID;
    activationAck[@"success"] = @YES;
    activationAck[@"reasonCode"] = @"completed";
    NSDictionary *activationAckResponse = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(103, activationAck, &exception));
    MFAssert([activationAckResponse[@"status"] isEqualToString:@"ok"],
             @"normal activation ACK rejected the resolved notification target");
    [[NSRunLoop currentRunLoop]
        runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    snapshot = [MFPlatformQuickReplyTransport
        latestSpringBoardSnapshotForBundleIdentifier:@"com.tencent.mqq"];
    MFAssert(completionCalled && completionSucceeded &&
                 ![snapshot[@"items"][0][@"hasUnread"] boolValue],
             @"settled notification activation did not complete and clear unread");
    MFAssert([snapshot[@"items"][0][@"selected"] boolValue],
        @"confirmation fixture must retain its cached selected flag");
    NSString *confirmation = [MFPlatformQuickReplyTransport
        enqueueActivationForBundleIdentifier:@"com.tencent.mqq" opaqueHandle:handle
        timeToLive:4 completion:^(__unused NSString *rid, __unused BOOL acknowledged,
            __unused BOOL success, __unused NSString *reason) {}];
    MFAssert(confirmation.length == 36,
        @"cached selected must not prevent an explicit current native confirmation command");
    NSDictionary *confirmationFetch = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(102, fetchRequest, &exception));
    MFAssert([confirmationFetch[@"requestID"] isEqual:confirmation] &&
        [confirmationFetch[@"opaqueHandle"] isEqual:handle],
        @"explicit confirmation must reach the App even for a selected snapshot");
    activationAck[@"requestID"] = confirmation;
    MFAssert([MFDecodePlatformReply(MFPlatformQQReplyForRequest(103,activationAck,&exception))[@"status"] isEqual:@"ok"],
        @"confirmation command still requires its exact native ACK");

}

static void MFAssertWeChatLiveNotificationRecoveryBoundary(void) {
    NSString *generation = NSUUID.UUID.UUIDString;
    NSString *clientNonce = NSUUID.UUID.UUIDString;
    NSException *exception = nil;
    NSDictionary *hello = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(100, @{
            @"protocolVersion": @1,
            @"op": @"hello",
            @"platform": @"wechat",
            @"bundleIdentifier": @"com.tencent.xin",
            @"processName": @"WeChat",
            @"processGeneration": generation,
            @"clientNonce": clientNonce
        }, &exception));
    NSString *serverNonce = hello[@"serverNonce"];
    MFAssert(exception == nil && serverNonce.length == 36,
             @"WeChat notification recovery requires a current generation");
    NSDictionary *auth = @{
        @"protocolVersion": @1,
        @"platform": @"wechat",
        @"bundleIdentifier": @"com.tencent.xin",
        @"processGeneration": generation,
        @"clientNonce": clientNonce,
        @"serverNonce": serverNonce
    };
    NSString *keyID = NSUUID.UUID.UUIDString;
    NSDictionary *empty = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(105, @{
            @"protocolVersion": @1,
            @"op": @"publish-live-display-v2",
            @"platform": @"wechat",
            @"bundleIdentifier": @"com.tencent.xin",
            @"processGeneration": generation,
            @"clientNonce": clientNonce,
            @"serverNonce": serverNonce,
            @"pseudonymKeyID": keyID,
            @"revision": @1,
            @"rebindComplete": @YES,
            @"items": @[]
        }, &exception));
    MFAssert([empty[@"status"] isEqualToString:@"ok"],
             @"WeChat revision 1 must retain a confirmed empty observation");

    NSMutableData *challengeKey = [NSMutableData dataWithLength:32];
    NSMutableData *challengeToken = [NSMutableData dataWithLength:32];
    NSString *challengeID = [MFPlatformQuickReplyTransport
        registerNotificationIdentityChallengeForBundleIdentifier:
            @"com.tencent.xin"
        challengeKey:challengeKey
        candidateTokens:@[challengeToken]
        timeToLive:2.0];
    __block BOOL completionCalled = NO;
    __block NSString *completionReason = nil;
    __block NSString *requestID = nil;
    requestID = [MFPlatformQuickReplyTransport
        enqueueNotificationActivationForBundleIdentifier:@"com.tencent.xin"
        challengeIdentifier:challengeID
        timeToLive:1.0
        completion:^(NSString *completedRequestID,
                     BOOL acknowledged,
                     BOOL success,
                     NSString *reasonCode) {
            completionCalled = [completedRequestID isEqualToString:requestID];
            completionReason = reasonCode;
            MFAssert(!acknowledged && !success,
                     @"replacement must not complete stale native work");
        }];
    MFAssert(requestID.length == 36,
             @"confirmed-empty WeChat revision did not admit lookup wait");
    NSMutableDictionary *fetch = [auth mutableCopy];
    fetch[@"op"] = @"fetch";
    NSDictionary *lookup = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(102, fetch, &exception));
    MFAssert([lookup[@"requestID"] isEqualToString:requestID] &&
                 [lookup[@"commandKind"]
                    isEqualToString:@"notification-lookup"],
             @"WeChat lookup did not reach the real transport");
    NSMutableDictionary *notFound = [auth mutableCopy];
    notFound[@"op"] = @"notification-lookup-ack";
    notFound[@"requestID"] = requestID;
    notFound[@"clientRecordID"] = @"";
    notFound[@"reasonCode"] = @"not-found";
    NSDictionary *deferred = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(108, notFound, &exception));
    MFAssert([deferred[@"status"] isEqualToString:@"ok"] &&
                 !completionCalled,
             @"WeChat not-found must wait for a newer revision");

    NSString *recordID = NSUUID.UUID.UUIDString;
    NSMutableData *pseudonym = [NSMutableData dataWithLength:32];
    NSDictionary *published = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(105, @{
            @"protocolVersion": @1,
            @"op": @"publish-live-display-v2",
            @"platform": @"wechat",
            @"bundleIdentifier": @"com.tencent.xin",
            @"processGeneration": generation,
            @"clientNonce": clientNonce,
            @"serverNonce": serverNonce,
            @"pseudonymKeyID": keyID,
            @"revision": @2,
            @"rebindComplete": @YES,
            @"items": @[@{
                @"clientRecordID": recordID,
                @"stableSessionPseudonym": pseudonym,
                @"ordinal": @0,
                @"avatarData": [NSData data],
                @"nickname": @"",
                @"selected": @NO,
                @"hasUnread": @YES,
                @"activationAvailable": @YES
            }]
        }, &exception));
    MFAssert([published[@"notificationLookupReady"] boolValue],
             @"WeChat revision 2 did not resume the retained lookup");
    lookup = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(102, fetch, &exception));
    MFAssert([lookup[@"requestID"] isEqualToString:requestID],
             @"WeChat retained lookup changed identity after revision advance");

    NSString *replacementGeneration = NSUUID.UUID.UUIDString;
    NSString *replacementNonce = NSUUID.UUID.UUIDString;
    NSDictionary *replacement = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(100, @{
            @"protocolVersion": @1,
            @"op": @"hello",
            @"platform": @"wechat",
            @"bundleIdentifier": @"com.tencent.xin",
            @"processName": @"WeChat",
            @"processGeneration": replacementGeneration,
            @"clientNonce": replacementNonce
        }, &exception));
    [[NSRunLoop currentRunLoop]
        runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    MFAssert([replacement[@"status"] isEqualToString:@"ok"] &&
                 completionCalled &&
                 [completionReason isEqualToString:@"superseded"],
             @"generation replacement revived or leaked the old WeChat request");

    NSString *replacementServerNonce = replacement[@"serverNonce"];
    NSDictionary *replacementAuth = @{
        @"protocolVersion": @1,
        @"platform": @"wechat",
        @"bundleIdentifier": @"com.tencent.xin",
        @"processGeneration": replacementGeneration,
        @"clientNonce": replacementNonce,
        @"serverNonce": replacementServerNonce
    };
    NSString *replacementKeyID = NSUUID.UUID.UUIDString;
    empty = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(105, @{
            @"protocolVersion": @1,
            @"op": @"publish-live-display-v2",
            @"platform": @"wechat",
            @"bundleIdentifier": @"com.tencent.xin",
            @"processGeneration": replacementGeneration,
            @"clientNonce": replacementNonce,
            @"serverNonce": replacementServerNonce,
            @"pseudonymKeyID": replacementKeyID,
            @"revision": @1,
            @"rebindComplete": @YES,
            @"items": @[]
        }, &exception));
    MFAssert([empty[@"status"] isEqualToString:@"ok"],
             @"replacement generation did not accept empty revision 1");
    challengeID = [MFPlatformQuickReplyTransport
        registerNotificationIdentityChallengeForBundleIdentifier:
            @"com.tencent.xin"
        challengeKey:challengeKey
        candidateTokens:@[challengeToken]
        timeToLive:1.0];
    __block BOOL timeoutCalled = NO;
    __block NSString *timeoutReason = nil;
    __block NSString *timeoutRequestID = nil;
    timeoutRequestID = [MFPlatformQuickReplyTransport
        enqueueNotificationActivationForBundleIdentifier:@"com.tencent.xin"
        challengeIdentifier:challengeID
        timeToLive:0.55
        completion:^(NSString *completedRequestID,
                     BOOL acknowledged,
                     BOOL success,
                     NSString *reasonCode) {
            timeoutCalled = [completedRequestID
                isEqualToString:timeoutRequestID];
            timeoutReason = reasonCode;
            MFAssert(!acknowledged && !success,
                     @"expired lookup must not report native completion");
        }];
    NSMutableDictionary *replacementFetch = [replacementAuth mutableCopy];
    replacementFetch[@"op"] = @"fetch";
    lookup = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(
            102, replacementFetch, &exception));
    MFAssert([lookup[@"requestID"] isEqualToString:timeoutRequestID],
             @"short-lived WeChat lookup was not issued");
    notFound = [replacementAuth mutableCopy];
    notFound[@"op"] = @"notification-lookup-ack";
    notFound[@"requestID"] = timeoutRequestID;
    notFound[@"clientRecordID"] = @"";
    notFound[@"reasonCode"] = @"not-found";
    deferred = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(108, notFound, &exception));
    MFAssert([deferred[@"status"] isEqualToString:@"ok"],
             @"short-lived WeChat not-found was not deferred");
    [[NSRunLoop currentRunLoop]
        runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.65]];
    MFAssert(timeoutCalled && [timeoutReason isEqualToString:@"timed-out"],
             @"expired WeChat lookup remained live after its TTL");
    NSMutableDictionary *latePublication = [@{
        @"protocolVersion": @1,
        @"op": @"publish-live-display-v2",
        @"platform": @"wechat",
        @"bundleIdentifier": @"com.tencent.xin",
        @"processGeneration": replacementGeneration,
        @"clientNonce": replacementNonce,
        @"serverNonce": replacementServerNonce,
        @"pseudonymKeyID": replacementKeyID,
        @"revision": @2,
        @"rebindComplete": @YES,
        @"items": @[]
    } mutableCopy];
    NSDictionary *lateResponse = MFDecodePlatformReply(
        MFPlatformWeChatReplyForRequest(
            105, latePublication, &exception));
    MFAssert(![lateResponse[@"notificationLookupReady"] boolValue],
             @"a later revision revived the expired WeChat lookup");
}

int main(void) {
    @autoreleasepool {
        MFAssert([MFQuickReplyActivationReasonCompleted
                     isEqualToString:@"completed"] &&
                     [MFQuickReplyActivationReasonRejected
                         isEqualToString:@"rejected"] &&
                     [MFQuickReplyActivationReasonTimedOut
                         isEqualToString:@"timed-out"] &&
                     [MFQuickReplyActivationReasonSuperseded
                         isEqualToString:@"superseded"],
                 @"activation reasons must be bounded protocol values");

        NSString *generation = NSUUID.UUID.UUIDString;
        __block BOOL clientHandlerCalled = NO;
        BOOL clientStarted = [MFQuickReplyTransport
            startWeChatClientWithProcessGeneration:generation
            commandHandler:^(__unused NSString *opaqueHandle,
                             __unused MFQuickReplyClientActivationAcknowledgement
                                 acknowledgement) {
                clientHandlerCalled = YES;
            }];
        MFAssert(!clientStarted && !clientHandlerCalled,
                 @"a non-WeChat test process must not start the client");

        NSData *avatar = [@"not-an-avatar" dataUsingEncoding:
            NSUTF8StringEncoding];
        NSArray<NSDictionary<NSString *, id> *> *items = @[@{
            @"opaqueHandle": @"opaque-test-handle",
            @"avatarData": avatar,
            @"activationCount": @1,
            @"firstObservedSequence": @1,
            @"selected": @NO
        }];
        MFAssert(![MFQuickReplyTransport publishClientSnapshotItems:items
                                                        revision:1
                                                 rebindComplete:NO],
                 @"a non-WeChat test process must not publish snapshots");
        __block BOOL unreadCompletionCalled = NO;
        MFAssert(![MFQuickReplyTransport publishClientUnreadStateChanges:@[@{
                    @"opaqueHandle": NSUUID.UUID.UUIDString,
                    @"hasUnread": @YES
                }]
                completion:^(__unused BOOL accepted) {
                    unreadCompletionCalled = YES;
                }] &&
            !unreadCompletionCalled,
            @"a non-WeChat process must not publish unread deltas");
        MFAssert(![MFQuickReplyTransport startSpringBoardServer],
                 @"a non-SpringBoard test process must not own the server");

        MFAssertQQPlatformTransportRejectsMalformedStrings();
        MFAssertQQLiveDisplayBoundary();
        MFAssertWeChatPlatformLiveDisplayBoundary();
        MFAssertQQLiveNotificationChallengeBoundary();
        MFAssertWeChatLiveNotificationRecoveryBoundary();
        MFAssertWeChatTransportRejectsMalformedHelloStrings();

        BOOL typedUnread = items.count > 0 && avatar.length > 0;
        NSNumber *boxedUnread = @(typedUnread);
        MFAssert(CFGetTypeID((__bridge CFTypeRef)boxedUnread) ==
                     CFBooleanGetTypeID(),
                 @"a typed BOOL overlay must serialize as CFBoolean");

        NSDictionary<NSString *, id> *snapshotBeforeWrongHostCall =
            [MFQuickReplyTransport latestSpringBoardSnapshotDictionary];
        __block BOOL completionCalled = NO;
        NSString *requestIdentifier = [MFQuickReplyTransport
            enqueueActivationForOpaqueSessionHandle:@"opaque-test-handle"
            timeToLive:4.0
            completion:^(__unused NSString *completedRequestIdentifier,
                         __unused BOOL acknowledged,
                         __unused BOOL success,
                         __unused NSString *reasonCode) {
                completionCalled = YES;
            }];
        MFAssert(requestIdentifier == nil && !completionCalled,
                 @"a non-SpringBoard process must not enqueue activation");
        MFAssert([MFQuickReplyTransport
                     latestSpringBoardSnapshotDictionary] ==
                     snapshotBeforeWrongHostCall,
                 @"rejected wrong-host calls must not mutate existing server state");

        MFAssert(MFPlatformQuickReplyNotificationThreadMatchesIdentity(
                @"qq-123456789-tail-x",
                @"qq|1|uid123456789012345678901|123456789",
                @"com.tencent.mqq"),
            @"QQ thread must match a bounded native peer component");
        MFAssert(MFPlatformQuickReplyNotificationThreadMatchesIdentity(
                @"im:1234567890123456789",
                @"douyin|0:1:1234567890123456789|1234567890123456789",
                @"com.ss.iphone.ugc.Aweme"),
            @"Douyin thread must match the verified short identity component");
        MFAssert(!MFPlatformQuickReplyNotificationThreadMatchesIdentity(
                @"unrelated-thread",
                @"qq|1|uid123456789012345678901|123456789",
                @"com.tencent.mqq") &&
            !MFPlatformQuickReplyNotificationThreadMatchesIdentity(
                @"qq-123456789-tail-x",
                @"qq|1|uid123456789012345678901|123456789",
                @"com.ss.iphone.ugc.Aweme"),
            @"notification identity matching must reject unrelated and cross-platform values");
        NSString *qqStoredIdentity =
            @"qq|1|uid123456789012345678901|123456789";
        MFAssert(
            MFPlatformQuickReplyNotificationCandidateMatchesStoredIdentity(
                @"uid123456789012345678901", qqStoredIdentity,
                @"com.tencent.mqq") &&
            MFPlatformQuickReplyNotificationCandidateMatchesStoredIdentity(
                @"123456789", qqStoredIdentity,
                @"com.tencent.mqq"),
            @"QQ notification object graph must exact-match either stable peer component");
        MFAssert(
            !MFPlatformQuickReplyNotificationCandidateMatchesStoredIdentity(
                @"prefix-123456789", qqStoredIdentity,
                @"com.tencent.mqq") &&
            !MFPlatformQuickReplyNotificationCandidateMatchesStoredIdentity(
                @"123456789", qqStoredIdentity,
                @"com.ss.iphone.ugc.Aweme"),
            @"QQ object-graph candidates must reject partial and cross-platform matches");

        NSLog(@"MFQuickReplyTransportBoundaryTests passed");
    }
    return 0;
}
