#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSErrorDomain const MFQuickReplyLiveDisplayErrorDomain;
FOUNDATION_EXPORT NSString * const MFQuickReplyLiveDisplayChannelIdentifier;

typedef NS_ENUM(NSInteger, MFQuickReplyLiveDisplayErrorCode) {
    MFQuickReplyLiveDisplayErrorInvalidGeneration = 1,
    MFQuickReplyLiveDisplayErrorInvalidRevision,
    MFQuickReplyLiveDisplayErrorInvalidItemCount,
    MFQuickReplyLiveDisplayErrorInvalidItemShape,
    MFQuickReplyLiveDisplayErrorInvalidItemValue,
    MFQuickReplyLiveDisplayErrorDuplicateRecord,
    MFQuickReplyLiveDisplayErrorDuplicateOrdinal,
    MFQuickReplyLiveDisplayErrorMultipleSelected,
    MFQuickReplyLiveDisplayErrorAggregateAvatarLimit,
    MFQuickReplyLiveDisplayErrorGenerationMappingLimit,
    MFQuickReplyLiveDisplayErrorStaleRevision,
    MFQuickReplyLiveDisplayErrorDivergentReplay,
    MFQuickReplyLiveDisplayErrorDuplicatePseudonym,
    MFQuickReplyLiveDisplayErrorInvalidPseudonymKeyID,
    MFQuickReplyLiveDisplayErrorKeyIDChanged,
    MFQuickReplyLiveDisplayErrorInvalidSelectionRecord,
    MFQuickReplyLiveDisplayErrorUnknownSelectionRecord,
};

FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> * _Nullable
MFQuickReplyNormalizeLiveDisplayItems(
    id candidate,
    NSError * _Nullable * _Nullable error
);

@interface MFQuickReplyLiveDisplayPublishResult : NSObject

@property (nonatomic, copy, readonly)
    NSArray<NSDictionary<NSString *, NSString *> *> *mappings;
@property (nonatomic, copy, readonly)
    NSDictionary<NSString *, id> *snapshot;
@property (nonatomic, assign, readonly) BOOL didChange;
@property (nonatomic, assign, readonly) BOOL idempotent;

@end

@interface MFQuickReplyLiveDisplayClientRegistry : NSObject

@property (nonatomic, copy, readonly) NSString *processGeneration;
@property (nonatomic, assign, readonly) NSUInteger recordCount;

- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithProcessGeneration:
    (NSString *)processGeneration NS_DESIGNATED_INITIALIZER;
- (nullable NSString *)clientRecordIDForNativeSessionKey:
    (id<NSCopying>)nativeSessionKey
    createIfMissing:(BOOL)createIfMissing;

@end

@interface MFQuickReplyLiveDisplayState : NSObject

@property (nonatomic, copy, readonly) NSString *processGeneration;
@property (nonatomic, assign, readonly) uint64_t latestRevision;
@property (nonatomic, copy, readonly)
    NSDictionary<NSString *, id> *latestSnapshot;

- (BOOL)resetForProcessGeneration:(NSString *)processGeneration;
- (nullable MFQuickReplyLiveDisplayPublishResult *)applyRevision:
    (uint64_t)revision
    items:(NSArray<NSDictionary<NSString *, id> *> *)items
    pseudonymKeyID:(NSString *)pseudonymKeyID
    error:(NSError * _Nullable * _Nullable)error;
- (BOOL)applySelectedClientRecordID:
        (nullable NSString *)clientRecordID
                          didChange:(BOOL * _Nullable)didChange
                              error:(NSError * _Nullable * _Nullable)error;
- (nullable NSString *)currentOpaqueHandleForClientRecordID:
    (NSString *)clientRecordID;

@end

NS_ASSUME_NONNULL_END
