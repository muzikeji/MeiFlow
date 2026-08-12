#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFWeChatStableIdentityLengthBucket) {
    MFWeChatStableIdentityLengthBucketUnknown = 0,
    MFWeChatStableIdentityLengthBucketEmpty,
    MFWeChatStableIdentityLengthBucket1To16,
    MFWeChatStableIdentityLengthBucket17To32,
    MFWeChatStableIdentityLengthBucket33To64,
    MFWeChatStableIdentityLengthBucket65To128,
    MFWeChatStableIdentityLengthBucket129OrMore
};

typedef NS_ENUM(NSUInteger, MFWeChatStableIdentityProbeReason) {
    MFWeChatStableIdentityProbeReasonNone = 0,
    MFWeChatStableIdentityProbeReasonWrongExecutionContext,
    MFWeChatStableIdentityProbeReasonHostMismatch,
    MFWeChatStableIdentityProbeReasonClassUnavailable,
    MFWeChatStableIdentityProbeReasonReceiverMismatch,
    MFWeChatStableIdentityProbeReasonInheritanceMismatch,
    MFWeChatStableIdentityProbeReasonBaseMethodUnavailable,
    MFWeChatStableIdentityProbeReasonContactOverridePresent,
    MFWeChatStableIdentityProbeReasonTypeEncodingMismatch,
    MFWeChatStableIdentityProbeReasonArgumentCountMismatch,
    MFWeChatStableIdentityProbeReasonImplementationMismatch,
    MFWeChatStableIdentityProbeReasonImplementationImageMismatch,
    MFWeChatStableIdentityProbeReasonImplementationOffsetMismatch,
    MFWeChatStableIdentityProbeReasonInvocationException,
    MFWeChatStableIdentityProbeReasonReturnedNil,
    MFWeChatStableIdentityProbeReasonReturnedNonString,
    MFWeChatStableIdentityProbeReasonReturnedEmptyString,
    MFWeChatStableIdentityProbeReasonKeyUnavailable,
    MFWeChatStableIdentityProbeReasonEncodingUnavailable
};

// Diagnostic-only result. The host identifier never leaves the probe call;
// only its device-local-keyed HMAC is exposed. This result is deliberately not
// a registry identity, capability, persisted contact record, or IPC payload.
@interface MFWeChatStableIdentityProbeResult : NSObject

@property (nonatomic, assign, readonly) BOOL contractMatched;
@property (nonatomic, assign, readonly) BOOL privateInvocationPerformed;
@property (nonatomic, assign, readonly) BOOL identifierAccepted;
@property (nonatomic, assign, readonly) BOOL resultWasNil;
@property (nonatomic, copy, readonly) NSString *resultClassName;
@property (nonatomic, assign, readonly)
    MFWeChatStableIdentityLengthBucket lengthBucket;
@property (nonatomic, copy, readonly, nullable)
    NSString *diagnosticHMACToken;
@property (nonatomic, copy, readonly) NSString *diagnosticKeySource;
@property (nonatomic, assign, readonly) BOOL diagnosticKeyAvailable;
@property (nonatomic, assign, readonly)
    MFWeChatStableIdentityProbeReason reason;

@end

// Version-pinned, main-thread-only, read-only probe for the exact CContact
// delivered by WeChat's returned native chat-navigation route.
FOUNDATION_EXPORT MFWeChatStableIdentityProbeResult *
MFWeChatProbeStableIdentity(id _Nullable conversationObject);

NS_ASSUME_NONNULL_END
