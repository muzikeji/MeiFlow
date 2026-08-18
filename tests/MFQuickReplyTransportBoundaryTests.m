#import <Foundation/Foundation.h>

#import "../QuickReply/MFQuickReplyTransport.h"
#import "../QuickReply/MFPlatformQuickReplyTransport.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQuickReplyTransportBoundaryTests failed: %@", message);
        exit(1);
    }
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

        BOOL typedUnread = items.count > 0 && avatar.length > 0;
        NSNumber *boxedUnread = @(typedUnread);
        MFAssert(CFGetTypeID((__bridge CFTypeRef)boxedUnread) ==
                     CFBooleanGetTypeID(),
                 @"a typed BOOL overlay must serialize as CFBoolean");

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
                     latestSpringBoardSnapshotDictionary] == nil,
                 @"rejected wrong-host calls must not create server state");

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
