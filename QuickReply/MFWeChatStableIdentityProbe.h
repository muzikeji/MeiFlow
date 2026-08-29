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

// Value-only result. The host identifier never leaves the probe call; only its
// device-local-keyed HMAC is exposed. The HMAC may be used by the WeChat
// adapter to merge replacement CContact instances after the exact private ABI
// contract succeeds. It is not the SpringBoard opaque handle or schema-v2
// persistence identity, and is never a display value, message field, native
// pointer, or general-purpose caller identity.
@interface MFWeChatStableIdentityProbeResult : NSObject

@property (nonatomic, assign, readonly) BOOL contractMatched;
@property (nonatomic, assign, readonly) BOOL privateInvocationPerformed;
@property (nonatomic, assign, readonly) BOOL identifierAccepted;
@property (nonatomic, assign, readonly) BOOL resultWasNil;
@property (nonatomic, copy, readonly) NSString *resultClassName;
@property (nonatomic, assign, readonly)
    MFWeChatStableIdentityLengthBucket lengthBucket;
@property (nonatomic, copy, readonly, nullable)
    // Historical property name retained for ABI/source compatibility. This
    // value is the stable opaque session identifier, not a raw username.
    NSString *diagnosticHMACToken;
@property (nonatomic, copy, readonly) NSString *diagnosticKeySource;
@property (nonatomic, assign, readonly) BOOL diagnosticKeyAvailable;
@property (nonatomic, assign, readonly)
    MFWeChatStableIdentityProbeReason reason;

@end

// Process-identity-gated, main-thread-only, read-only probe for the exact
// CContact delivered by WeChat's returned native chat-navigation route. A
// successful result provides a keyed value suitable for adapter-local rebind;
// any private capability contract mismatch fails closed and must fall back to
// a generation-local UUID.
FOUNDATION_EXPORT MFWeChatStableIdentityProbeResult *
MFWeChatProbeStableIdentity(id _Nullable conversationObject);

NS_ASSUME_NONNULL_END
