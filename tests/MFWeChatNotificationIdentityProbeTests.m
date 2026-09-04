#import <Foundation/Foundation.h>

#import "../SmallWindow/Interaction/MFWeChatNotificationIdentityProbe.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"FAILED: %@", message);
        exit(1);
    }
}

static NSString *MFMatchKnownIdentities(NSString *candidate) {
    if ([candidate isEqualToString:@"wxid_secret_alpha"]) {
        return @"11111111-1111-1111-1111-111111111111";
    }
    if ([candidate isEqualToString:@"wxid_secret_beta"]) {
        return @"22222222-2222-2222-2222-222222222222";
    }
    return nil;
}

int main(void) {
    @autoreleasepool {
        NSDictionary *unique = MFWeChatNotificationIdentityDiagnostic(@{
            @"context": @{
                @"username": @"wxid_secret_alpha",
                @"payload": @"ordinary-value"
            }
        }, ^NSString *(NSString *candidate) {
            return MFMatchKnownIdentities(candidate);
        });
        MFAssert([unique[@"uniqueMatchCount"] unsignedIntegerValue] == 1,
                 @"one internal identity must produce one unique match");
        MFAssert([unique[@"matchedOpaqueHandle"] isEqualToString:
                    @"11111111-1111-1111-1111-111111111111"],
                 @"the unique opaque handle must be retained internally");
        NSString *uniqueDescription = unique.description;
        MFAssert([uniqueDescription rangeOfString:@"wxid_secret_alpha"].location ==
                    NSNotFound,
                 @"diagnostics must not expose the matched identity");
        MFAssert([uniqueDescription rangeOfString:@"ordinary-value"].location ==
                    NSNotFound,
                 @"diagnostics must not expose unrelated string values");

        NSDictionary *missing = MFWeChatNotificationIdentityDiagnostic(@{
            @"context": @{ @"username": @"unknown-secret" }
        }, ^NSString *(NSString *candidate) {
            return MFMatchKnownIdentities(candidate);
        });
        MFAssert([missing[@"uniqueMatchCount"] unsignedIntegerValue] == 0,
                 @"unknown identities must not match");
        MFAssert(missing[@"matchedOpaqueHandle"] == nil,
                 @"zero matches must not produce an opaque handle");
        MFAssert([missing.description rangeOfString:@"unknown-secret"].location ==
                    NSNotFound,
                 @"unknown candidates must remain private");

        NSDictionary *ambiguous = MFWeChatNotificationIdentityDiagnostic(@{
            @"context": @[
                @"wxid_secret_alpha",
                @"wxid_secret_beta"
            ]
        }, ^NSString *(NSString *candidate) {
            return MFMatchKnownIdentities(candidate);
        });
        MFAssert([ambiguous[@"uniqueMatchCount"] unsignedIntegerValue] == 2,
                 @"multiple identities must remain explicitly ambiguous");
        MFAssert(ambiguous[@"matchedOpaqueHandle"] == nil,
                 @"ambiguous matches must fail closed");
        MFAssert([ambiguous.description rangeOfString:@"wxid_secret_"].location ==
                    NSNotFound,
                 @"ambiguous candidates must remain private");

        NSURL *URL = [NSURL URLWithString:
            @"weixin://notification/open?username=wxid_secret_alpha"];
        NSDictionary *URLMatch = MFWeChatNotificationIdentityDiagnostic(@{
            @"defaultAction": @{ @"launchURL": URL }
        }, ^NSString *(NSString *candidate) {
            return MFMatchKnownIdentities(candidate);
        });
        MFAssert([URLMatch[@"uniqueMatchCount"] unsignedIntegerValue] == 1,
                 @"URL query values must participate in exact matching");
        MFAssert([URLMatch[@"URLComponentCandidateCount"] unsignedIntegerValue] > 0,
                 @"URL component inspection must be reported");
        MFAssert([URLMatch.description rangeOfString:@"wxid_secret_alpha"].location ==
                    NSNotFound,
                 @"URL candidate values must remain private");

        NSDictionary *metadataOnly =
            MFWeChatNotificationIdentityDiagnostic(@{
                @"context": @{
                    @"url": @"aweme%3A%2F%2Fmessage%2Fconversation"
                }
            }, nil);
        MFAssert([metadataOnly[@"stringCandidateCount"]
                    unsignedIntegerValue] > 0,
                 @"metadata-only inspection must still count candidates");
        MFAssert([metadataOnly[@"uniqueMatchCount"] unsignedIntegerValue] == 0,
                 @"nil matcher must never produce an identity match");
        MFAssert(metadataOnly[@"matchedOpaqueHandle"] == nil,
                 @"nil matcher must never produce an opaque handle");
        MFAssert([metadataOnly.description
                    rangeOfString:@"aweme%3A%2F%2F"].location == NSNotFound,
                 @"metadata-only diagnostics must not expose encoded values");

        NSDictionary *fingerprinted =
            MFWeChatNotificationIdentityDiagnosticWithFingerprintProvider(@{
                @"context": @{
                    @"threadIdentifier": @"private-thread-value",
                    @"payload": @"private-message-body"
                }
            }, nil, ^NSString *(NSString *candidate) {
                (void)candidate;
                return @"0123456789abcdef01234567";
            });
        NSArray *fingerprints = fingerprinted[@"candidateFingerprints"];
        MFAssert(fingerprints.count == 1,
                 @"only identity-shaped paths may emit fingerprints");
        MFAssert([fingerprints.firstObject[@"path"]
                    containsString:@"threadIdentifier"],
                 @"fingerprint diagnostics must retain the value-free path");
        MFAssert([fingerprints.firstObject[@"fingerprint"] isEqualToString:
                    @"0123456789abcdef01234567"],
                 @"fingerprint diagnostics must retain only provider tokens");
        MFAssert([fingerprinted.description
                    rangeOfString:@"private-thread-value"].location ==
                    NSNotFound,
                 @"fingerprint diagnostics must not expose identities");
        MFAssert([fingerprinted.description
                    rangeOfString:@"private-message-body"].location ==
                    NSNotFound,
                 @"fingerprint diagnostics must not expose message bodies");

        NSMutableData *challengeToken = [NSMutableData dataWithLength:32];
        memset(challengeToken.mutableBytes, 0x6b, challengeToken.length);
        NSDictionary *challenged = MFNotificationIdentityChallengeDiagnostic(@{
            @"context": @{
                @"threadIdentifier": @"private-thread-value",
                @"payload": @"private-message-body"
            }
        }, ^NSArray<NSData *> *(NSString *candidate, NSString *path) {
            (void)candidate;
            (void)path;
            return @[challengeToken];
        });
        NSArray *candidateTokens = challenged[@"candidateTokens"];
        MFAssert(candidateTokens.count == 1 &&
                     [candidateTokens.firstObject isEqualToData:challengeToken],
                 @"production challenge traversal must return one deduplicated identity token");
        MFAssert([challenged.description
                    rangeOfString:@"private-thread-value"].location ==
                    NSNotFound &&
                 [challenged.description
                    rangeOfString:@"private-message-body"].location ==
                    NSNotFound,
                 @"production challenge traversal must not return raw values");

        NSDictionary *QQChallenge = MFNotificationIdentityChallengeDiagnostic(@{
            @"context": @{
                @"peerUid": @"qq-private-peer",
                @"payload": @"private-message-body"
            }
        }, ^NSArray<NSData *> *(NSString *candidate, NSString *path) {
            (void)path;
            if ([candidate isEqualToString:@"qq-private-peer"]) {
                return @[challengeToken];
            }
            return nil;
        });
        MFAssert([QQChallenge[@"candidateTokens"] count] == 1,
                 @"QQ peerUid must be admitted without tokenizing payload text");
        NSArray *candidateShapes = QQChallenge[@"candidateShapes"];
        MFAssert(candidateShapes.count == 1 &&
                     [candidateShapes.firstObject[@"path"]
                        containsString:@"peerUid"] &&
                     [candidateShapes.firstObject[@"length"]
                        unsignedIntegerValue] == 15 &&
                     [candidateShapes.firstObject[@"decimalRunLengths"]
                        count] == 0,
                 @"challenge diagnostics must expose only bounded path and shape metadata");
        MFAssert([candidateShapes.description
                    rangeOfString:@"qq-private-peer"].location == NSNotFound,
                 @"challenge shape diagnostics must not expose candidate values");

    }
    NSLog(@"MFWeChatNotificationIdentityProbeTests passed");
    return 0;
}
