#import "../SmallWindow/Interaction/MFNotificationConversationLookup.h"

#import <Foundation/Foundation.h>

// Transport stand-in: the lookup only asks it these four things.
static NSMutableArray<NSString *> *MFRegisteredChallenges;
static NSMutableArray<NSString *> *MFDiscardedChallenges;
static NSUInteger MFRegisteredTokenCount;

@interface MFPlatformQuickReplyTransport : NSObject
@end

@implementation MFPlatformQuickReplyTransport
+ (NSString *)registerNotificationIdentityChallengeForBundleIdentifier:(NSString *)bundleIdentifier
                                                          challengeKey:(NSData *)challengeKey
                                                       candidateTokens:(NSArray<NSData *> *)candidateTokens
                                                            timeToLive:(NSTimeInterval)timeToLive {
    (void)bundleIdentifier; (void)challengeKey; (void)timeToLive;
    NSString *identifier = [NSString stringWithFormat:@"challenge-%lu",
                            (unsigned long)MFRegisteredChallenges.count + 1];
    MFRegisteredTokenCount = candidateTokens.count;
    [MFRegisteredChallenges addObject:identifier];
    return identifier;
}
+ (BOOL)discardNotificationIdentityChallenge:(NSString *)challengeIdentifier
                            bundleIdentifier:(NSString *)bundleIdentifier {
    (void)bundleIdentifier;
    [MFDiscardedChallenges addObject:challengeIdentifier];
    return YES;
}
+ (NSString *)opaqueHandleForNotificationThreadIdentifier:(NSString *)threadIdentifier
                                         bundleIdentifier:(NSString *)bundleIdentifier {
    return [threadIdentifier isEqualToString:@"thread-0123456789-abcd"] &&
        [bundleIdentifier isEqualToString:@"com.ss.iphone.ugc.Aweme"] ? @"handle-by-thread" : nil;
}
+ (NSString *)opaqueHandleForNotificationIdentityCandidate:(NSString *)candidate
                                          bundleIdentifier:(NSString *)bundleIdentifier {
    (void)bundleIdentifier;
    return [candidate isEqualToString:@"conversation-7654321098"] ? @"handle-by-field" : nil;
}
@end

// A pulled banner: request presenter -> NCNotificationRequest.threadIdentifier.
@interface MFFakeRequest : NSObject
@property (nonatomic, copy) NSString *threadIdentifier;
@end
@implementation MFFakeRequest @end
@interface MFFakePresenter : NSObject
@property (nonatomic, strong) MFFakeRequest *notificationRequest;
@end
@implementation MFFakePresenter @end

// A barrage / publication: BBBulletin.threadID, plus fields the fallback reads.
@interface MFFakeBulletin : NSObject
@property (nonatomic, copy) NSString *threadID;
@property (nonatomic, copy) NSString *publisherBulletinID;
@property (nonatomic, copy) NSDictionary *context;
@end
@implementation MFFakeBulletin @end

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        fprintf(stderr, "MFNotificationConversationLookup test failed: %s\n", message.UTF8String);
        exit(1);
    }
}

int main(void) {
    @autoreleasepool {
        MFRegisteredChallenges = [NSMutableArray array];
        MFDiscardedChallenges = [NSMutableArray array];
        NSString *douyin = @"com.ss.iphone.ugc.Aweme";

        MFAssert(MFNotificationConversationReferenceKindForBundleIdentifier(@"com.tencent.xin") ==
                     MFNotificationConversationReferenceKindChallenge &&
                 MFNotificationConversationReferenceKindForBundleIdentifier(@"com.tencent.mqq") ==
                     MFNotificationConversationReferenceKindChallenge &&
                 MFNotificationConversationReferenceKindForBundleIdentifier(douyin) ==
                     MFNotificationConversationReferenceKindOpaqueHandle &&
                 MFNotificationConversationReferenceKindForBundleIdentifier(@"com.apple.MobileSMS") ==
                     MFNotificationConversationReferenceKindNone &&
                 MFNotificationConversationReferenceKindForBundleIdentifier(nil) ==
                     MFNotificationConversationReferenceKindNone,
                 @"WeChat / QQ take a challenge, Douyin a handle, other Apps nothing");

        // The thread, in both object shapes.
        MFFakePresenter *banner = [MFFakePresenter new];
        banner.notificationRequest = [MFFakeRequest new];
        banner.notificationRequest.threadIdentifier = @"thread-0123456789-abcd";
        MFFakeBulletin *bulletin = [MFFakeBulletin new];
        bulletin.threadID = @"thread-0123456789-abcd";
        MFAssert([MFNotificationThreadIdentifier(banner) isEqualToString:@"thread-0123456789-abcd"] &&
                     [MFNotificationThreadIdentifier(banner.notificationRequest) isEqualToString:@"thread-0123456789-abcd"] &&
                     [MFNotificationThreadIdentifier(bulletin) isEqualToString:@"thread-0123456789-abcd"],
                 @"threadIdentifier through a presenter or directly, threadID on a bulletin");
        MFFakeBulletin *malformed = [MFFakeBulletin new];
        malformed.threadID = @"line\nbreak";
        MFAssert(MFNotificationThreadIdentifier(malformed) == nil &&
                     MFNotificationThreadIdentifier([MFFakeBulletin new]) == nil &&
                     MFNotificationThreadIdentifier(nil) == nil &&
                     MFNotificationThreadIdentifier(@"not-a-notification") == nil,
                 @"absent or malformed threads resolve to nothing");

        // Douyin by thread: the same handle from a pulled banner and a barrage.
        MFNotificationConversationReference *fromBanner = MFNotificationConversationReferenceResolve(banner, douyin);
        MFNotificationConversationReference *fromBulletin = MFNotificationConversationReferenceResolve(bulletin, douyin);
        MFAssert(fromBanner.kind == MFNotificationConversationReferenceKindOpaqueHandle &&
                     [fromBanner.platform isEqualToString:@"douyin"] &&
                     [fromBanner.identifier isEqualToString:@"handle-by-thread"] &&
                     [fromBulletin.identifier isEqualToString:@"handle-by-thread"] &&
                     [fromBulletin.details[@"threadPresent"] boolValue] &&
                     ![fromBulletin.details[@"fallbackUsed"] boolValue],
                 @"Douyin resolves by thread in both object shapes");

        // Douyin fallback: no usable thread, a unique stored conversation among the fields.
        MFFakeBulletin *fieldOnly = [MFFakeBulletin new];
        fieldOnly.context = @{@"conversationID": @"conversation-7654321098"};
        MFNotificationConversationReference *byField = MFNotificationConversationReferenceResolve(fieldOnly, douyin);
        MFAssert([byField.identifier isEqualToString:@"handle-by-field"] &&
                     ![byField.details[@"threadPresent"] boolValue] &&
                     [byField.details[@"fallbackUsed"] boolValue],
                 @"Douyin falls back to the notification's own fields");
        MFNotificationConversationReference *unknown = MFNotificationConversationReferenceResolve([MFFakeBulletin new], douyin);
        MFAssert(unknown.kind == MFNotificationConversationReferenceKindOpaqueHandle && unknown.identifier == nil,
                 @"an unknown Douyin conversation keeps the kind, without an identifier");

        // WeChat without an envelope: generic field tokens become a challenge.
        MFFakeBulletin *wechatBulletin = [MFFakeBulletin new];
        wechatBulletin.context = @{@"userInfo": @{@"username": @"test_user_0123456789"}};
        MFNotificationConversationReference *wechat =
            MFNotificationConversationReferenceResolve(wechatBulletin, @"com.tencent.xin");
        MFAssert(wechat.kind == MFNotificationConversationReferenceKindChallenge &&
                     [wechat.platform isEqualToString:@"wechat"] &&
                     [wechat.identifier isEqualToString:@"challenge-1"] &&
                     MFRegisteredTokenCount > 0 &&
                     [wechat.details[@"tokenCount"] unsignedIntegerValue] == MFRegisteredTokenCount,
                 @"WeChat registers a one-time challenge from the notification's tokens");
        // QQ requires its envelope: nothing is registered without one.
        MFNotificationConversationReference *qq =
            MFNotificationConversationReferenceResolve(wechatBulletin, @"com.tencent.mqq");
        MFAssert(qq.kind == MFNotificationConversationReferenceKindChallenge &&
                     [qq.platform isEqualToString:@"qq"] && qq.identifier == nil &&
                     MFRegisteredChallenges.count == 1,
                 @"QQ without an envelope registers nothing");
        MFNotificationConversationReference *missing =
            MFNotificationConversationReferenceResolve(nil, @"com.tencent.xin");
        MFAssert(missing.kind == MFNotificationConversationReferenceKindChallenge && missing.identifier == nil &&
                     MFRegisteredChallenges.count == 1,
                 @"no notification object, no challenge");
        MFNotificationConversationReference *other =
            MFNotificationConversationReferenceResolve(bulletin, @"com.apple.MobileSMS");
        MFAssert(other.kind == MFNotificationConversationReferenceKindNone && other.identifier == nil,
                 @"other Apps name no conversation");

        // Only a registered challenge has material to release.
        MFNotificationConversationReferenceDiscard(wechat, @"com.tencent.xin");
        MFNotificationConversationReferenceDiscard(qq, @"com.tencent.mqq");
        MFNotificationConversationReferenceDiscard(fromBulletin, douyin);
        MFNotificationConversationReferenceDiscard(nil, douyin);
        MFAssert([MFDiscardedChallenges isEqualToArray:@[@"challenge-1"]],
                 @"discard releases exactly the registered challenge");
        puts("MFNotificationConversationLookup tests passed");
    }
    return 0;
}
