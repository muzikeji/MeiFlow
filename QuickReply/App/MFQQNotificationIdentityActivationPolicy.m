#import "MFQQNotificationIdentityActivationPolicy.h"

@interface MFQQNotificationIdentityActivationDecision ()
@property (nonatomic, copy, readwrite, nullable) NSString *clientRecordID;
@property (nonatomic, copy, readwrite) NSString *reasonCode;
@property (nonatomic, assign, readwrite) BOOL activationAllowed;
@property (nonatomic, assign, readwrite) BOOL matchedC2C;
@property (nonatomic, assign, readwrite) BOOL matchedGroup;
- (instancetype)initPrivate;
@end

@implementation MFQQNotificationIdentityActivationDecision

- (instancetype)initPrivate {
    self = [super init];
    if (self != nil) {
        _reasonCode = @"not-ready";
    }
    return self;
}

- (NSString *)description {
    return [NSString stringWithFormat:
        @"activationAllowed=%d matchedC2C=%d matchedGroup=%d reason=%@ recordIDPresent=%d recordIDLogged=0",
        self.activationAllowed,
        self.matchedC2C,
        self.matchedGroup,
        self.reasonCode,
        self.clientRecordID.length > 0];
}

@end

static BOOL MFQQNotificationActivationUUID(id value) {
    return [value isKindOfClass:NSString.class] &&
        [(NSString *)value length] == 36 &&
        [[NSUUID alloc] initWithUUIDString:value] != nil;
}

static NSString *MFQQNotificationNormalizedNegativeReason(
    NSString *reason
) {
    static NSSet<NSString *> *negativeReasons;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        negativeReasons = [NSSet setWithArray:@[
            @"not-found", @"ambiguous", @"not-ready",
            @"invalid-challenge", @"invalid-records"
        ]];
    });
    return [negativeReasons containsObject:reason] ? reason : @"not-ready";
}

MFQQNotificationIdentityActivationDecision *
MFQQNotificationIdentityActivationPolicyDecision(
    NSString *resolvedClientRecordID,
    NSString *resolverReason,
    NSDictionary<NSString *, NSNumber *> *chatTypesByClientRecordID
) {
    MFQQNotificationIdentityActivationDecision *decision =
        [[MFQQNotificationIdentityActivationDecision alloc] initPrivate];
    if (!MFQQNotificationActivationUUID(resolvedClientRecordID)) {
        decision.reasonCode =
            MFQQNotificationNormalizedNegativeReason(resolverReason);
        return decision;
    }
    if (![resolverReason isEqualToString:@"matched"]) {
        decision.reasonCode = @"invalid-records";
        return decision;
    }
    NSNumber *chatType =
        [chatTypesByClientRecordID[resolvedClientRecordID]
            isKindOfClass:NSNumber.class] ?
            chatTypesByClientRecordID[resolvedClientRecordID] : nil;
    if (chatType.intValue == 1) {
        decision.clientRecordID = [resolvedClientRecordID copy];
        decision.reasonCode = @"matched";
        decision.activationAllowed = YES;
        decision.matchedC2C = YES;
        return decision;
    }
    if (chatType.intValue == 2) {
        decision.clientRecordID = [resolvedClientRecordID copy];
        decision.reasonCode = @"matched";
        decision.activationAllowed = YES;
        decision.matchedGroup = YES;
        return decision;
    }
    decision.reasonCode = @"invalid-records";
    return decision;
}
