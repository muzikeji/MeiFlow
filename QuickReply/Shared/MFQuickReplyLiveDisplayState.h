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

// Empty avatarData denotes current native membership without a display asset.
// Missing/wrong-typed data and oversized values remain invalid.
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
/// Atomically replace a validated complete inventory. Missing native keys are
/// retired; reappearing keys receive new IDs. Invalid batches preserve state.
- (BOOL)replaceCurrentNativeSessionKeys:(NSArray *)nativeSessionKeys;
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
/// Unavailable requires empty items, advances revision, hides the exported
/// inventory and retains internal mappings until a complete replacement.
- (nullable MFQuickReplyLiveDisplayPublishResult *)applyRevision:
    (uint64_t)revision
    items:(NSArray<NSDictionary<NSString *, id> *> *)items
    pseudonymKeyID:(NSString *)pseudonymKeyID
    inventoryAvailable:(BOOL)inventoryAvailable
    error:(NSError * _Nullable * _Nullable)error;
- (BOOL)applySelectedClientRecordID:
        (nullable NSString *)clientRecordID
                          didChange:(BOOL * _Nullable)didChange
                              error:(NSError * _Nullable * _Nullable)error;
- (nullable NSString *)currentOpaqueHandleForClientRecordID:
    (NSString *)clientRecordID;

@end

NS_ASSUME_NONNULL_END
