#import <Foundation/Foundation.h>

#import "../QuickReply/Shared/MFNotificationIdentityChallenge.h"

#include <string.h>

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFNotificationIdentityChallengeTests failed: %@", message);
        exit(1);
    }
}

static NSData *MFChallengeKey(uint8_t byte) {
    NSMutableData *key = [NSMutableData dataWithLength:32];
    memset(key.mutableBytes, byte, key.length);
    return key;
}

static void MFTestDomainSeparatedTokens(void) {
    NSData *key = MFChallengeKey(0x41);
    NSData *first = MFNotificationIdentityChallengeToken(
        key, @"wxid-current", @"com.tencent.xin");
    NSData *repeated = MFNotificationIdentityChallengeToken(
        key, @"wxid-current", @"com.tencent.xin");
    NSData *qq = MFNotificationIdentityChallengeToken(
        key, @"wxid-current", @"com.tencent.mqq");
    MFAssert(first.length == 32 && [first isEqualToData:repeated],
             @"same key/platform/candidate must produce one stable token");
    MFAssert(qq.length == 32 && ![qq isEqualToData:first],
             @"QQ and WeChat tokens must be domain separated");
    MFAssert(MFNotificationIdentityChallengeToken(
                 key, @"bad\nidentity", @"com.tencent.xin") == nil &&
             MFNotificationIdentityChallengeToken(
                 [NSMutableData dataWithLength:31], @"wxid-current",
                 @"com.tencent.xin") == nil &&
             MFNotificationIdentityChallengeToken(
                 key, @"wxid-current", @"com.example.other") == nil,
             @"malformed values and other Apps must fail closed");
    // Douyin answers challenges too (425), in its own domain.
    NSData *douyin = MFNotificationIdentityChallengeToken(
        key, @"wxid-current", @"com.ss.iphone.ugc.Aweme");
    MFAssert(douyin.length == 32 && ![douyin isEqualToData:first] &&
             ![douyin isEqualToData:qq],
             @"Douyin tokens must be domain separated from QQ and WeChat");
}

static void MFTestUniqueCurrentRecordResolution(void) {
    NSData *key = MFChallengeKey(0x52);
    NSString *recordA = NSUUID.UUID.UUIDString;
    NSString *recordB = NSUUID.UUID.UUIDString;
    NSData *targetToken = MFNotificationIdentityChallengeToken(
        key, @"20000000002", @"com.tencent.mqq");
    NSString *reason = nil;
    NSString *resolved = MFNotificationIdentityResolveUniqueClientRecordID(
        key,
        @[targetToken],
        @[
            @{
                @"clientRecordID": recordA,
                @"identityCandidates": @[@"uid-a", @"10000000001"]
            },
            @{
                @"clientRecordID": recordB,
                @"identityCandidates": @[@"uid-b", @"20000000002"]
            }
        ],
        @"com.tencent.mqq",
        &reason);
    MFAssert([resolved isEqualToString:recordB] &&
                 [reason isEqualToString:@"matched"],
             @"one current QQ record must resolve by either native component");

    NSData *sharedToken = MFNotificationIdentityChallengeToken(
        key, @"shared", @"com.tencent.mqq");
    resolved = MFNotificationIdentityResolveUniqueClientRecordID(
        key,
        @[sharedToken],
        @[
            @{
                @"clientRecordID": recordA,
                @"identityCandidates": @[@"shared"]
            },
            @{
                @"clientRecordID": recordB,
                @"identityCandidates": @[@"shared"]
            }
        ],
        @"com.tencent.mqq",
        &reason);
    MFAssert(resolved == nil && [reason isEqualToString:@"ambiguous"],
             @"a token matching multiple current records must fail closed");

    resolved = MFNotificationIdentityResolveUniqueClientRecordID(
        key,
        @[targetToken],
        @[@{
            @"clientRecordID": recordA,
            @"identityCandidates": @[@"not-the-target"]
        }],
        @"com.tencent.mqq",
        &reason);
    MFAssert(resolved == nil && [reason isEqualToString:@"not-found"],
             @"zero current matches must be distinguishable from ambiguity");
}

static void MFTestWholeInputValidation(void) {
    NSData *key = MFChallengeKey(0x63);
    NSData *token = MFNotificationIdentityChallengeToken(
        key, @"wxid-one", @"com.tencent.xin");
    NSString *reason = nil;
    NSString *resolved = MFNotificationIdentityResolveUniqueClientRecordID(
        key,
        @[token, token],
        @[@{
            @"clientRecordID": NSUUID.UUID.UUIDString,
            @"identityCandidates": @[@"wxid-one"]
        }],
        @"com.tencent.xin",
        &reason);
    MFAssert(resolved == nil && [reason isEqualToString:@"invalid-challenge"],
             @"duplicate challenge tokens must reject the whole request");

    resolved = MFNotificationIdentityResolveUniqueClientRecordID(
        key,
        @[token],
        @[@{
            @"clientRecordID": @"not-a-uuid",
            @"identityCandidates": @[@"wxid-one"]
        }],
        @"com.tencent.xin",
        &reason);
    MFAssert(resolved == nil && [reason isEqualToString:@"invalid-records"],
             @"malformed current records must reject the whole lookup");
}

static void MFTestCurrentQQInventoryAboveDockProjectionSize(void) {
    NSData *key = MFChallengeKey(0x74);
    NSMutableArray<NSDictionary<NSString *, id> *> *records =
        [NSMutableArray array];
    NSString *targetRecordID = nil;
    NSString *targetCandidate = nil;
    for (NSUInteger index = 0; index < 62; index += 1) {
        NSString *recordID = NSUUID.UUID.UUIDString;
        NSString *candidate = [NSString stringWithFormat:@"qq-peer-%03lu",
            (unsigned long)index];
        [records addObject:@{
            @"clientRecordID": recordID,
            @"identityCandidates": @[candidate]
        }];
        if (index == 61) {
            targetRecordID = recordID;
            targetCandidate = candidate;
        }
    }
    NSData *targetToken = MFNotificationIdentityChallengeToken(
        key, targetCandidate, @"com.tencent.mqq");
    NSString *reason = nil;
    NSString *resolved = MFNotificationIdentityResolveUniqueClientRecordID(
        key, @[targetToken], records, @"com.tencent.mqq", &reason);
    MFAssert([resolved isEqualToString:targetRecordID] &&
                 [reason isEqualToString:@"matched"],
             @"notification lookup must admit the full current 62-session QQ inventory");
}

int main(void) {
    @autoreleasepool {
        MFTestDomainSeparatedTokens();
        MFTestUniqueCurrentRecordResolution();
        MFTestWholeInputValidation();
        MFTestCurrentQQInventoryAboveDockProjectionSize();
        NSLog(@"MFNotificationIdentityChallengeTests passed");
    }
    return 0;
}
