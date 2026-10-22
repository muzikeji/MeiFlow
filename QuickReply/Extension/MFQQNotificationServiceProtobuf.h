#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// A process-local numeric candidate from one of the two uint64 fields proven
/// by the QQ 9.3.50.604 MsgBody field table. `value` must never be serialized,
/// logged, or sent across a process boundary.
@interface MFQQNotificationServiceProtobufCandidate : NSObject

@property (nonatomic, copy, readonly) NSString *path;
@property (nonatomic, assign, readonly) uint64_t value;
@property (nonatomic, assign, readonly) NSUInteger occurrenceCount;
@property (nonatomic, assign, readonly) BOOL consistent;
@property (nonatomic, assign, readonly) NSUInteger encodedByteCount;
@property (nonatomic, assign, readonly) NSUInteger decimalDigitCount;
@property (nonatomic, copy, readonly) NSString *numericCategory;
@property (nonatomic, assign, readonly) BOOL diagnosticOnly;

- (instancetype)init NS_UNAVAILABLE;

@end

/// Read-only result for the binary-observed ordinary-message form
/// `Base64(MsgBody)|57392`.
@interface MFQQNotificationServiceAcmeProbeResult : NSObject

@property (nonatomic, assign, readonly) BOOL acmePresent;
@property (nonatomic, assign, readonly) BOOL acmeIsString;
@property (nonatomic, assign, readonly) NSUInteger acmeLength;
@property (nonatomic, assign, readonly) NSUInteger componentCount;
@property (nonatomic, assign, readonly) BOOL ordinaryMessageFormat;
@property (nonatomic, assign, readonly) NSUInteger encodedComponentLength;
@property (nonatomic, assign, readonly) NSUInteger routeComponentLength;
@property (nonatomic, assign, readonly) BOOL routeDigitOnly;
@property (nonatomic, assign, readonly) BOOL routeMatchesOrdinaryMessage;
@property (nonatomic, assign, readonly) BOOL base64Decoded;
@property (nonatomic, assign, readonly) NSUInteger protobufByteCount;
@property (nonatomic, assign, readonly) BOOL protobufValid;
@property (nonatomic, assign, readonly) NSUInteger fieldCount;
@property (nonatomic, assign, readonly) BOOL traversalTruncated;
@property (nonatomic, copy, readonly)
    NSArray<MFQQNotificationServiceProtobufCandidate *> *candidates;
@property (nonatomic, copy, readonly)
    NSArray<MFQQNotificationServiceProtobufCandidate *> *
        diagnosticComponentCandidates;

- (instancetype)init NS_UNAVAILABLE;

@end

FOUNDATION_EXPORT MFQQNotificationServiceAcmeProbeResult *
MFQQNotificationServiceInspectAcme(id _Nullable acme);

/// Safe log rows containing only format, count, length, path, and digit-shape
/// metadata. Candidate values are deliberately omitted.
FOUNDATION_EXPORT NSArray<NSString *> *
MFQQNotificationServiceProtobufLogRows(
    MFQQNotificationServiceAcmeProbeResult *result
);

/// Elevates only the exact three-part device-observed shape into an E1a
/// process-local peer-UIN candidate. The second component must be within one
/// day of `referenceUnixTime`; the third remains a shape gate, not a chat-kind
/// decision.
FOUNDATION_EXPORT uint64_t
MFQQNotificationServiceValidatedThreePartPeerUIN(
    MFQQNotificationServiceAcmeProbeResult *result,
    uint64_t referenceUnixTime,
    NSString * _Nullable * _Nullable reasonCode
);

NS_ASSUME_NONNULL_END
