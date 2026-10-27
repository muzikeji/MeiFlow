#import "../Notification/MFNotificationConversationLookup.h"
#import "../QuickReply/Shared/MFDouyinSessionIdentity.h"
#import "../QuickReply/Shared/MFNotificationIdentityChallenge.h"
#import "../QuickReply/Shared/MFNotificationIdentityEnvelope.h"
#import "../QuickReply/Shared/MFNotificationIdentityMaterial.h"
#include <string.h>

#import <Foundation/Foundation.h>

// Transport stand-in: the lookup only asks it these four things.
static NSMutableArray<NSString *> *MFRegisteredChallenges;
static NSMutableArray<NSString *> *MFDiscardedChallenges;
static NSUInteger MFRegisteredTokenCount;
static NSData *MFRegisteredKey;
static NSArray<NSData *> *MFRegisteredTokens;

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
    MFRegisteredKey = challengeKey;
    MFRegisteredTokens = candidateTokens;
    [MFRegisteredChallenges addObject:identifier];
    return identifier;
}
+ (BOOL)discardNotificationIdentityChallenge:(NSString *)challengeIdentifier
                            bundleIdentifier:(NSString *)bundleIdentifier {
    (void)bundleIdentifier;
    [MFDiscardedChallenges addObject:challengeIdentifier];
    return YES;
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
// A threadID that is not an object getter: the strict getter refuses it.
@interface MFFakeClassThreadBulletin : NSObject
@end
@implementation MFFakeClassThreadBulletin
- (Class)threadID { return NSString.class; }
@end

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
                     MFNotificationConversationReferenceKindChallenge &&
                 MFNotificationConversationReferenceKindForBundleIdentifier(@"com.apple.MobileSMS") ==
                     MFNotificationConversationReferenceKindNone &&
                 MFNotificationConversationReferenceKindForBundleIdentifier(nil) ==
                     MFNotificationConversationReferenceKindNone,
                 @"WeChat, QQ and Douyin take a challenge, other Apps nothing");
        MFAssert(MFNotificationConversationReferenceKindForBundleIdentifier(@"com.tencent.xin.extra") ==
                     MFNotificationConversationReferenceKindNone &&
                 MFNotificationConversationReferenceKindForBundleIdentifier(@"xcom.tencent.mqq") ==
                     MFNotificationConversationReferenceKindNone &&
                 MFNotificationConversationReferenceKindForBundleIdentifier(@"COM.TENCENT.XIN") ==
                     MFNotificationConversationReferenceKindNone,
                 @"the platform comparison is exact: no prefix, suffix or case variant");
        MFAssert(MFNotificationThreadIdentifier([MFFakeClassThreadBulletin new]) == nil,
                 @"the lookup reads only through the strict getter: a Class-returning threadID is not read");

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

        // Douyin (425): SpringBoard turns the thread into one-time tokens; Douyin
        // matches them against its own conversations, in both object shapes.
        NSArray *douyinRecords = @[
            @{@"clientRecordID": @"11111111-1111-1111-1111-111111111111",
              @"identityCandidates": MFDouyinNotificationIdentityCandidates(@"0:1:1001:2002", @"7300000000000000001")},
            @{@"clientRecordID": @"22222222-2222-2222-2222-222222222222",
              @"identityCandidates": MFDouyinNotificationIdentityCandidates(@"0:1:1001:2003", @"7300000000000000002")}
        ];
        MFFakePresenter *douyinBanner = [MFFakePresenter new];
        douyinBanner.notificationRequest = [MFFakeRequest new];
        douyinBanner.notificationRequest.threadIdentifier = @"0:07300000000000000001";
        MFFakeBulletin *douyinBulletin = [MFFakeBulletin new];
        douyinBulletin.threadID = @"0:07300000000000000002";
        for (NSArray *pair in @[@[douyinBanner, @"11111111-1111-1111-1111-111111111111"],
                                @[douyinBulletin, @"22222222-2222-2222-2222-222222222222"]]) {
            MFNotificationConversationReference *reference =
                MFNotificationConversationReferenceResolve(pair[0], douyin);
            NSString *reason = nil;
            NSString *matched = MFNotificationIdentityResolveUniqueClientRecordID(
                MFRegisteredKey, MFRegisteredTokens, douyinRecords, douyin, &reason);
            MFAssert(reference.kind == MFNotificationConversationReferenceKindChallenge &&
                         [reference.platform isEqualToString:@"douyin"] &&
                         reference.identifier.length > 0 &&
                         [reference.details[@"threadPresent"] boolValue] &&
                         [matched isEqualToString:pair[1]] && [reason isEqualToString:@"matched"],
                     @"a Douyin thread names exactly its conversation inside Douyin");
        }
        MFFakeBulletin *strangerBulletin = [MFFakeBulletin new];
        strangerBulletin.threadID = @"0:07300000000000000009";
        MFNotificationConversationReference *stranger =
            MFNotificationConversationReferenceResolve(strangerBulletin, douyin);
        NSString *strangerReason = nil;
        MFAssert(stranger.identifier.length > 0 &&
                     MFNotificationIdentityResolveUniqueClientRecordID(
                         MFRegisteredKey, MFRegisteredTokens, douyinRecords, douyin, &strangerReason) == nil &&
                     [strangerReason isEqualToString:@"not-found"],
                 @"an unknown Douyin thread matches nothing");
        // Field fallback: a notification without a thread still offers its fields.
        MFFakeBulletin *fieldOnly = [MFFakeBulletin new];
        fieldOnly.context = @{@"conversationID": @"7300000000000000002"};
        MFNotificationConversationReference *byField = MFNotificationConversationReferenceResolve(fieldOnly, douyin);
        NSString *fieldReason = nil;
        MFAssert(byField.identifier.length > 0 && ![byField.details[@"threadPresent"] boolValue] &&
                     [MFNotificationIdentityResolveUniqueClientRecordID(
                         MFRegisteredKey, MFRegisteredTokens, douyinRecords, douyin, &fieldReason)
                         isEqualToString:@"22222222-2222-2222-2222-222222222222"],
                 @"Douyin falls back to the notification's own fields");
        [MFRegisteredChallenges removeAllObjects];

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

        // QQ with its identity envelope (436): the pseudonym candidate becomes
        // the one token of the challenge; QQ matches it from its inventory.
        NSMutableData *pseudonym = [NSMutableData dataWithLength:32];
        memset(pseudonym.mutableBytes, 0x42, 32);
        NSDictionary *qqUserInfo = MFNotificationUserInfoByAddingIdentityEnvelope(
            MFQuickReplyPlatformQQ, @{@"aps": @{@"alert": @"x"}}, @"8B6E4F1C-2D3A-4B5C-9E7F-0A1B2C3D4E5F", pseudonym);
        NSString *qqCandidate = MFNotificationPseudonymCandidateFromUserInfo(MFQuickReplyPlatformQQ, qqUserInfo);
        MFAssert(qqUserInfo != nil && qqCandidate.length > 0, @"the envelope builder and its candidate agree");
        MFFakeBulletin *qqEnvelopeBulletin = [MFFakeBulletin new];
        qqEnvelopeBulletin.context = @{@"userInfo": qqUserInfo};
        MFNotificationConversationReference *qqEnvelope =
            MFNotificationConversationReferenceResolve(qqEnvelopeBulletin, @"com.tencent.mqq");
        NSString *qqReason = nil;
        MFAssert(qqEnvelope.kind == MFNotificationConversationReferenceKindChallenge &&
                     [qqEnvelope.identifier isEqualToString:@"challenge-2"] &&
                     [qqEnvelope.details[@"envelopeCount"] unsignedIntegerValue] == 1 &&
                     [qqEnvelope.details[@"validEnvelopeCount"] unsignedIntegerValue] == 1 &&
                     ![qqEnvelope.details[@"envelopeAmbiguous"] boolValue] &&
                     [qqEnvelope.details[@"tokenCount"] unsignedIntegerValue] == 1 &&
                     MFRegisteredTokens.count == 1 &&
                     [MFRegisteredTokens.firstObject isEqualToData:
                         MFNotificationIdentityChallengeToken(MFRegisteredKey, qqCandidate, @"com.tencent.mqq")] &&
                     [MFNotificationIdentityResolveUniqueClientRecordID(
                         MFRegisteredKey, MFRegisteredTokens,
                         @[@{@"clientRecordID": @"33333333-3333-3333-3333-333333333333",
                             @"identityCandidates": @[qqCandidate]}],
                         @"com.tencent.mqq", &qqReason)
                         isEqualToString:@"33333333-3333-3333-3333-333333333333"] &&
                     [qqReason isEqualToString:@"matched"],
                 @"a QQ envelope becomes exactly one token that QQ matches from its inventory");
        // WeChat with its envelope: the envelope wins over the generic fields.
        NSDictionary *wechatUserInfo = MFNotificationUserInfoByAddingIdentityEnvelope(
            MFQuickReplyPlatformWeChat, @{@"username": @"test_user_0123456789"}, @"1F2E3D4C-5B6A-4798-8A9B-0C1D2E3F4A5B", pseudonym);
        NSString *wechatCandidate = MFNotificationPseudonymCandidateFromUserInfo(MFQuickReplyPlatformWeChat, wechatUserInfo);
        MFFakeBulletin *wechatEnvelopeBulletin = [MFFakeBulletin new];
        wechatEnvelopeBulletin.context = @{@"userInfo": wechatUserInfo};
        MFNotificationConversationReference *wechatEnvelope =
            MFNotificationConversationReferenceResolve(wechatEnvelopeBulletin, @"com.tencent.xin");
        // (The WeChat branch reports its envelope counts in its log line, not in
        // the reference's details; the token proves which path was taken.)
        MFAssert([wechatEnvelope.identifier isEqualToString:@"challenge-3"] &&
                     [wechatEnvelope.details[@"tokenCount"] unsignedIntegerValue] == 1 &&
                     [MFRegisteredTokens.firstObject isEqualToData:
                         MFNotificationIdentityChallengeToken(MFRegisteredKey, wechatCandidate, @"com.tencent.xin")],
                 @"a WeChat envelope is the one token; the generic fields are not added");
        // Two envelopes in one notification are ambiguous: nothing is registered.
        NSMutableData *otherPseudonym = [NSMutableData dataWithLength:32];
        memset(otherPseudonym.mutableBytes, 0x43, 32);
        NSDictionary *secondUserInfo = MFNotificationUserInfoByAddingIdentityEnvelope(
            MFQuickReplyPlatformQQ, @{}, @"8B6E4F1C-2D3A-4B5C-9E7F-0A1B2C3D4E5F", otherPseudonym);
        MFFakeBulletin *ambiguousBulletin = [MFFakeBulletin new];
        ambiguousBulletin.context = @{@"a": qqUserInfo, @"b": secondUserInfo};
        MFNotificationConversationReference *ambiguous =
            MFNotificationConversationReferenceResolve(ambiguousBulletin, @"com.tencent.mqq");
        MFAssert(ambiguous.identifier == nil &&
                     [ambiguous.details[@"envelopeCount"] unsignedIntegerValue] == 2 &&
                     [ambiguous.details[@"envelopeAmbiguous"] boolValue] &&
                     [ambiguous.details[@"tokenCount"] unsignedIntegerValue] == 0 &&
                     MFRegisteredChallenges.count == 3,
                 @"two envelopes are ambiguous and register nothing");

        // Only a registered challenge has material to release.
        MFNotificationConversationReferenceDiscard(wechat, @"com.tencent.xin");
        MFNotificationConversationReferenceDiscard(qq, @"com.tencent.mqq");
        MFNotificationConversationReferenceDiscard(other, @"com.apple.MobileSMS");
        MFNotificationConversationReferenceDiscard(nil, douyin);
        MFNotificationConversationReferenceDiscard(ambiguous, @"com.tencent.mqq");
        MFNotificationConversationReferenceDiscard(qqEnvelope, @"com.tencent.mqq");
        MFNotificationConversationReferenceDiscard(wechatEnvelope, @"com.tencent.xin");
        MFAssert([MFDiscardedChallenges isEqualToArray:@[@"challenge-1", @"challenge-2", @"challenge-3"]],
                 @"discard releases exactly the registered challenges");
        puts("MFNotificationConversationLookup tests passed");
    }
    return 0;
}
