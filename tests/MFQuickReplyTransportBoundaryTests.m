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
    NSDictionary<NSString *, id> *item = @{
        @"clientRecordID": recordID,
        @"ordinal": @0,
        @"avatarData": [@"avatar" dataUsingEncoding:NSUTF8StringEncoding],
        @"selected": @NO,
        @"hasUnread": @YES,
        @"activationAvailable": @NO
    };
    NSDictionary<NSString *, id> *request = @{
        @"protocolVersion": @1,
        @"op": @"publish-live-display-v1",
        @"platform": @"qq",
        @"bundleIdentifier": @"com.tencent.mqq",
        @"processGeneration": generation,
        @"clientNonce": clientNonce,
        @"serverNonce": serverNonce,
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
                  isEqualToString:@"publish-live-display-v1"] &&
                 [snapshot[@"revision"] unsignedLongLongValue] == 1 &&
                 [snapshot[@"items"] count] == 1 && handle.length == 36,
             @"SpringBoard must expose the authoritative live snapshot");
    MFAssert([MFPlatformQuickReplyTransport
                 enqueueActivationForBundleIdentifier:@"com.tencent.mqq"
                 opaqueHandle:handle
                 timeToLive:1.0
                 completion:^(__unused NSString *requestIdentifier,
                              __unused BOOL acknowledged,
                              __unused BOOL success,
                              __unused NSString *reasonCode) {}] == nil,
             @"display-only QQ item must not enqueue activation");

    NSMutableDictionary<NSString *, id> *clear = [request mutableCopy];
    clear[@"revision"] = @2;
    clear[@"items"] = @[];
    NSDictionary<NSString *, id> *clearResponse = MFDecodePlatformReply(
        MFPlatformQQReplyForRequest(105, clear, &exception));
    snapshot = [MFPlatformQuickReplyTransport
        latestSpringBoardSnapshotForBundleIdentifier:@"com.tencent.mqq"];
    MFAssert([clearResponse[@"status"] isEqualToString:@"ok"] &&
                 [snapshot[@"items"] count] == 0 &&
                 [snapshot[@"rebindComplete"] isEqual:@YES],
             @"positive empty live publication must clear the Dock");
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
