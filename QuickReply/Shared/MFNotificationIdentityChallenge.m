#import "MFNotificationIdentityChallenge.h"
#import "../../Runtime/MFConstants.h"
#import "MFQuickReplyLimits.h"

#import <CommonCrypto/CommonHMAC.h>

static NSUInteger const MFNotificationChallengeKeyLength = 32;
static NSUInteger const MFNotificationChallengeTokenLength = 32;
static NSUInteger const MFNotificationChallengeMaximumTokens = 24;
static NSUInteger const MFNotificationChallengeMaximumCandidatesPerRecord = 8;

static NSString *MFNotificationChallengeDomain(NSString *bundleIdentifier) {
    if ([bundleIdentifier isEqualToString:MF_NS(MF_BUNDLE_ID_WECHAT)]) {
        return @"com.xcode.meiflow.notification-identity.wechat.v1";
    }
    if ([bundleIdentifier isEqualToString:MF_NS(MF_BUNDLE_ID_QQ)]) {
        return @"com.xcode.meiflow.notification-identity.qq.v1";
    }
    if ([bundleIdentifier isEqualToString:MF_NS(MF_BUNDLE_ID_DOUYIN)]) {
        return @"com.xcode.meiflow.notification-identity.douyin.v1";
    }
    return nil;
}

static BOOL MFNotificationChallengeBoundedCandidate(id value) {
    if (![value isKindOfClass:NSString.class]) {
        return NO;
    }
    NSString *candidate = value;
    return candidate.length > 0 && candidate.length <= 512 &&
        [candidate lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 1024 &&
        [candidate rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

static BOOL MFNotificationChallengeUUID(id value) {
    return [value isKindOfClass:NSString.class] &&
        [(NSString *)value length] == 36 &&
        [[NSUUID alloc] initWithUUIDString:value] != nil;
}

static void MFNotificationChallengeSetReason(
    NSString * _Nullable * _Nullable reasonCode,
    NSString *reason
) {
    if (reasonCode != NULL) {
        *reasonCode = reason;
    }
}

NSData *MFNotificationIdentityChallengeToken(
    NSData *challengeKey,
    NSString *candidate,
    NSString *bundleIdentifier
) {
    NSString *domain = MFNotificationChallengeDomain(bundleIdentifier);
    if (![challengeKey isKindOfClass:NSData.class] ||
        challengeKey.length != MFNotificationChallengeKeyLength ||
        !MFNotificationChallengeBoundedCandidate(candidate) ||
        domain.length == 0) {
        return nil;
    }
    NSData *domainData = [domain dataUsingEncoding:NSUTF8StringEncoding];
    NSData *candidateData = [candidate dataUsingEncoding:NSUTF8StringEncoding];
    if (domainData.length == 0 || candidateData.length == 0) {
        return nil;
    }
    NSMutableData *message = [NSMutableData dataWithCapacity:
        domainData.length + 1 + candidateData.length];
    [message appendData:domainData];
    const uint8_t separator = 0;
    [message appendBytes:&separator length:1];
    [message appendData:candidateData];

    uint8_t digest[CC_SHA256_DIGEST_LENGTH] = {0};
    CCHmac(kCCHmacAlgSHA256,
           challengeKey.bytes,
           challengeKey.length,
           message.bytes,
           message.length,
           digest);
    return [NSData dataWithBytes:digest length:sizeof(digest)];
}

static BOOL MFNotificationChallengeTokensValid(
    NSArray<NSData *> *candidateTokens
) {
    if (![candidateTokens isKindOfClass:NSArray.class] ||
        candidateTokens.count == 0 ||
        candidateTokens.count > MFNotificationChallengeMaximumTokens) {
        return NO;
    }
    NSMutableSet<NSData *> *seen = [NSMutableSet set];
    for (id value in candidateTokens) {
        if (![value isKindOfClass:NSData.class] ||
            [(NSData *)value length] != MFNotificationChallengeTokenLength ||
            [seen containsObject:value]) {
            return NO;
        }
        [seen addObject:[value copy]];
    }
    return YES;
}

NSString *MFNotificationIdentityResolveUniqueClientRecordID(
    NSData *challengeKey,
    NSArray<NSData *> *candidateTokens,
    NSArray<NSDictionary<NSString *, id> *> *currentRecords,
    NSString *bundleIdentifier,
    NSString * _Nullable * _Nullable reasonCode
) {
    MFNotificationChallengeSetReason(reasonCode, @"invalid-challenge");
    if (![challengeKey isKindOfClass:NSData.class] ||
        challengeKey.length != MFNotificationChallengeKeyLength ||
        !MFNotificationChallengeTokensValid(candidateTokens) ||
        MFNotificationChallengeDomain(bundleIdentifier).length == 0) {
        return nil;
    }
    if (![currentRecords isKindOfClass:NSArray.class] ||
        currentRecords.count > MFQuickReplySessionCountSafetyLimit) {
        MFNotificationChallengeSetReason(reasonCode, @"invalid-records");
        return nil;
    }

    NSMutableSet<NSString *> *recordIDs = [NSMutableSet set];
    NSString *matchedRecordID = nil;
    for (id value in currentRecords) {
        NSDictionary<NSString *, id> *record =
            [value isKindOfClass:NSDictionary.class] ? value : nil;
        NSString *recordID = record[@"clientRecordID"];
        NSArray<NSString *> *identityCandidates =
            [record[@"identityCandidates"] isKindOfClass:NSArray.class] ?
                record[@"identityCandidates"] : nil;
        if (record.count != 2 || !MFNotificationChallengeUUID(recordID) ||
            identityCandidates.count == 0 ||
            identityCandidates.count >
                MFNotificationChallengeMaximumCandidatesPerRecord ||
            [recordIDs containsObject:recordID]) {
            MFNotificationChallengeSetReason(reasonCode, @"invalid-records");
            return nil;
        }
        [recordIDs addObject:recordID];

        NSMutableSet<NSString *> *seenCandidates = [NSMutableSet set];
        BOOL recordMatched = NO;
        for (id candidateValue in identityCandidates) {
            if (!MFNotificationChallengeBoundedCandidate(candidateValue) ||
                [seenCandidates containsObject:candidateValue]) {
                MFNotificationChallengeSetReason(
                    reasonCode, @"invalid-records");
                return nil;
            }
            NSString *candidate = candidateValue;
            [seenCandidates addObject:candidate];
            NSData *token = MFNotificationIdentityChallengeToken(
                challengeKey, candidate, bundleIdentifier);
            if ([candidateTokens containsObject:token]) {
                recordMatched = YES;
            }
        }
        if (!recordMatched) {
            continue;
        }
        if (matchedRecordID != nil) {
            MFNotificationChallengeSetReason(reasonCode, @"ambiguous");
            return nil;
        }
        matchedRecordID = recordID;
    }

    if (matchedRecordID == nil) {
        MFNotificationChallengeSetReason(reasonCode, @"not-found");
        return nil;
    }
    MFNotificationChallengeSetReason(reasonCode, @"matched");
    return [matchedRecordID copy];
}
