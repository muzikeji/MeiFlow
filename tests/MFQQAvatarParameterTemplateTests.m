#import <Foundation/Foundation.h>

#import "../QuickReply/MFQQAvatarParameterTemplate.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQQAvatarParameterTemplateTests failed: %@", message);
        exit(1);
    }
}

static NSDictionary *MFSafeParameter(void) {
    return @{
        @"scene": @100,
        @"options": @[@"round", @YES],
        @"nested": @{ @"shape": @0 },
    };
}

int main(void) {
    @autoreleasepool {
        MFQQAvatarParameterTemplateTracker *tracker =
            [MFQQAvatarParameterTemplateTracker new];
        NSDictionary *first = [tracker observeParameter:MFSafeParameter()
                                                identity:@"peer-A"
                                                    peer:@"peer-A"];
        MFAssert([first[@"parameterDictionary"] boolValue] &&
                     [first[@"safeScalarTree"] boolValue] &&
                     ![first[@"comparisonAvailable"] boolValue] &&
                     ![first[@"templateReady"] boolValue],
                 [NSString stringWithFormat:
                     @"first safe parameter must establish only a baseline: %@",
                     first]);
        MFAssert([tracker copyCanonicalJSONIfReady] == nil,
                 @"unverified baseline must not export parameter content");

        NSDictionary *second = [tracker observeParameter:MFSafeParameter()
                                                 identity:@"peer-B"
                                                     peer:@"peer-B"];
        MFAssert([second[@"comparisonAvailable"] boolValue] &&
                     [second[@"identityDistinctFromFirst"] boolValue] &&
                     [second[@"dictionaryEqual"] boolValue] &&
                     [second[@"keySetEqual"] boolValue] &&
                     [second[@"valueShapeEqual"] boolValue] &&
                     [second[@"templateReady"] boolValue] && tracker.ready,
                 @"equal scalar dictionaries from distinct identities must become ready");
        NSDictionary *template = [tracker copyTemplateIfReady];
        MFAssert(template != nil && [template isEqualToDictionary:MFSafeParameter()],
                 @"ready tracker must return an equal copied template");
        NSString *canonical = [tracker copyCanonicalJSONIfReady];
        MFAssert([canonical isEqualToString:
            @"{\"nested\":{\"shape\":0},\"options\":[\"round\",true],\"scene\":100}"],
            [NSString stringWithFormat:
                @"ready tracker must export deterministic generic JSON: %@",
                canonical]);

        MFQQAvatarParameterTemplateTracker *sameIdentity =
            [MFQQAvatarParameterTemplateTracker new];
        [sameIdentity observeParameter:MFSafeParameter()
                              identity:@"peer-A" peer:@"peer-A"];
        NSDictionary *sameIdentityResult =
            [sameIdentity observeParameter:MFSafeParameter()
                                  identity:@"peer-A" peer:@"peer-A"];
        MFAssert(![sameIdentityResult[@"identityDistinctFromFirst"] boolValue] &&
                     !sameIdentity.ready,
                 @"same identity cannot prove a reusable template");

        MFQQAvatarParameterTemplateTracker *identityCoupled =
            [MFQQAvatarParameterTemplateTracker new];
        NSDictionary *identityResult = [identityCoupled observeParameter:
            @{ @"peer": @"peer-A" } identity:@"peer-A" peer:@"peer-A"];
        MFAssert([identityResult[@"identityCoupled"] boolValue] &&
                     ![identityResult[@"safeScalarTree"] boolValue],
                 @"identity-coupled values must fail closed");
        MFAssert([identityCoupled copyCanonicalJSONIfReady] == nil,
                 @"identity-coupled parameter must never export JSON");

        MFQQAvatarParameterTemplateTracker *customValue =
            [MFQQAvatarParameterTemplateTracker new];
        NSDictionary *customResult = [customValue observeParameter:
            @{ @"object": [NSObject new] } identity:@"peer-A" peer:@"peer-A"];
        MFAssert([customResult[@"customObjectPresent"] boolValue] &&
                     ![customResult[@"safeScalarTree"] boolValue],
                 @"custom objects must fail closed");

        MFQQAvatarParameterTemplateTracker *mutableValue =
            [MFQQAvatarParameterTemplateTracker new];
        NSMutableArray *mutableArray = [NSMutableArray arrayWithObject:@1];
        NSDictionary *mutableResult = [mutableValue observeParameter:
            @{ @"array": mutableArray } identity:@"peer-A" peer:@"peer-A"];
        MFAssert([mutableResult[@"mutableObjectPresent"] boolValue] &&
                     ![mutableResult[@"safeScalarTree"] boolValue],
                 @"mutable collection values must fail closed");

        NSArray *tooMany = @[
            @0, @1, @2, @3, @4, @5, @6, @7, @8,
            @9, @10, @11, @12, @13, @14, @15, @16,
        ];
        MFQQAvatarParameterTemplateTracker *overLimit =
            [MFQQAvatarParameterTemplateTracker new];
        NSDictionary *limitResult = [overLimit observeParameter:
            @{ @"items": tooMany } identity:@"peer-A" peer:@"peer-A"];
        MFAssert([limitResult[@"overLimit"] boolValue] &&
                     ![limitResult[@"safeScalarTree"] boolValue],
                 [NSString stringWithFormat:
                     @"oversized immutable trees must fail closed: %@",
                     limitResult]);

        NSLog(@"MFQQAvatarParameterTemplateTests passed");
    }
    return 0;
}
