#import "MFWeChatNotificationIdentityActivationPolicy.h"

@interface MFWeChatNotificationIdentityActivationDecision ()
@property (nonatomic, copy, readwrite, nullable) NSString *clientRecordID;
@property (nonatomic, copy, readwrite) NSString *reasonCode;
@property (nonatomic, assign, readwrite) BOOL resolverMatched;
@property (nonatomic, assign, readwrite) BOOL activationAllowed;
- (instancetype)initPrivate;
@end

@implementation MFWeChatNotificationIdentityActivationDecision

- (instancetype)initPrivate {
    self = [super init];
    if (self != nil) {
        _reasonCode = @"not-ready";
    }
    return self;
}

@end

static BOOL MFWeChatNotificationActivationUUID(id value) {
    return [value isKindOfClass:NSString.class] &&
        [(NSString *)value length] == 36 &&
        [[NSUUID alloc] initWithUUIDString:value] != nil;
}

static NSString *MFWeChatNotificationActivationNegativeReason(
    NSString *reason
) {
    static NSSet<NSString *> *reasons;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        reasons = [NSSet setWithArray:@[
            @"not-found", @"ambiguous", @"not-ready",
            @"invalid-challenge", @"invalid-records"
        ]];
    });
    return [reasons containsObject:reason] ? reason : @"not-ready";
}

MFWeChatNotificationIdentityActivationDecision *
MFWeChatNotificationIdentityActivationPolicyDecision(
    NSString *resolvedClientRecordID,
    NSString *resolverReason
) {
    MFWeChatNotificationIdentityActivationDecision *decision =
        [[MFWeChatNotificationIdentityActivationDecision alloc] initPrivate];
    BOOL recordProvided =
        [resolvedClientRecordID isKindOfClass:NSString.class] &&
        resolvedClientRecordID.length > 0;
    BOOL recordValid =
        MFWeChatNotificationActivationUUID(resolvedClientRecordID);
    BOOL resolverMatched = [resolverReason isEqualToString:@"matched"];
    if (recordValid && resolverMatched) {
        decision.clientRecordID = [resolvedClientRecordID copy];
        decision.reasonCode = @"matched";
        decision.resolverMatched = YES;
        decision.activationAllowed = YES;
        return decision;
    }
    if (recordProvided || resolverMatched) {
        decision.reasonCode = @"invalid-records";
        return decision;
    }
    decision.reasonCode =
        MFWeChatNotificationActivationNegativeReason(resolverReason);
    return decision;
}
