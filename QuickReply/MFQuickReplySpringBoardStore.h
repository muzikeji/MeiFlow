#import <Foundation/Foundation.h>

#import "MFQuickReplyLimits.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSErrorDomain const MFQuickReplySpringBoardStoreErrorDomain;
FOUNDATION_EXPORT NSUInteger const MFQuickReplySpringBoardMaximumRecordCount;

// Value-only long-term state owned by SpringBoard. Native WeChat objects and
// process-generation data are deliberately excluded from this type.
@interface MFQuickReplySpringBoardRecord : NSObject <NSCopying>

@property (nonatomic, copy, readonly) NSString *opaqueHandle;
@property (nonatomic, copy, readonly) NSString *internalUsername;
@property (nonatomic, copy, readonly) NSString *nickname;
@property (nonatomic, copy, readonly) NSData *avatarData;
@property (nonatomic, assign, readonly) uint64_t activationCount;
@property (nonatomic, assign, readonly) uint64_t createdOrder;

- (instancetype)init NS_UNAVAILABLE;

@end

@interface MFQuickReplySpringBoardStore : NSObject

+ (instancetype)sharedStore;

- (instancetype)init NS_UNAVAILABLE;

// The injectable initializer exists only for bounded Foundation tests.
// Production uses sessions-v2.plist in a SpringBoard-owned mobile directory
// and never reads or migrates the WeChat-container sessions-v1 store.
- (nullable instancetype)initWithDirectoryURL:(NSURL *)directoryURL
                                      fileName:(NSString *)fileName
    NS_DESIGNATED_INITIALIZER;

@property (nonatomic, copy, readonly) NSURL *directoryURL;
@property (nonatomic, copy, readonly) NSURL *fileURL;

- (NSArray<MFQuickReplySpringBoardRecord *> *)records;
- (nullable MFQuickReplySpringBoardRecord *)recordForInternalUsername:
    (NSString *)internalUsername;
- (nullable MFQuickReplySpringBoardRecord *)recordForOpaqueHandle:
    (NSString *)opaqueHandle;

// Creates a stable opaque handle on first observation and preserves it on
// subsequent process generations. Raw source strings never enter logs here.
- (nullable MFQuickReplySpringBoardRecord *)upsertInternalUsername:
    (NSString *)internalUsername
    nickname:(NSString *)nickname
    avatarData:(NSData *)avatarData
    activationCount:(uint64_t)activationCount
    error:(NSError * _Nullable * _Nullable)error;

// Atomic bounded batch form used by the authenticated rebind request. Every
// value dictionary must contain exactly internalUsername, nickname,
// avatarData, and activationCount. Duplicate usernames reject the whole batch.
- (nullable NSArray<MFQuickReplySpringBoardRecord *> *)upsertValues:
    (NSArray<NSDictionary<NSString *, id> *> *)values
    error:(NSError * _Nullable * _Nullable)error;

// Atomically synchronizes the store to one complete current visible-session
// inventory. Existing usernames preserve their opaque handles and counters;
// records absent from the new inventory are removed. Empty inventories are
// rejected so a private-ABI/filter failure cannot erase the last complete set.
- (nullable NSArray<MFQuickReplySpringBoardRecord *> *)replaceValues:
    (NSArray<NSDictionary<NSString *, id> *> *)values
    error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
