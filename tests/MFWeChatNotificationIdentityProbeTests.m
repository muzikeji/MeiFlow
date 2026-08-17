#import <Foundation/Foundation.h>

#import "../SmallWindow/MFWeChatNotificationIdentityProbe.h"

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
    }
    NSLog(@"MFWeChatNotificationIdentityProbeTests passed");
    return 0;
}
