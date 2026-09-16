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
// Platform-isolated stores persist whether avatarData came from a
// version-locked App-native provider. Legacy QQ/Douyin records migrate to NO;
// the established WeChat store remains verified by its synchronous provider.
@property (nonatomic, assign, readonly) BOOL avatarVerified;
// Value-only unread presentation state. The Store never persists a message,
// notification payload, username-derived unread key, or native session object.
@property (nonatomic, assign, readonly) BOOL hasUnread;

- (instancetype)init NS_UNAVAILABLE;

@end

@interface MFQuickReplySpringBoardStore : NSObject

+ (instancetype)sharedStore;
+ (nullable instancetype)storeForPlatformBundleIdentifier:
    (NSString *)bundleIdentifier;

- (instancetype)init NS_UNAVAILABLE;

// The injectable initializer is also the single production constructor for
// the three explicitly whitelisted, platform-isolated files. WeChat keeps its
// existing sessions-v2.plist unchanged; QQ and Douyin use independent v1
// files in the same protected SpringBoard-owned directory.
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

// Atomic bounded batch form used by the authenticated rebind request. A value
// dictionary contains internalUsername, nickname, avatarData, and
// activationCount. Platform adapters additionally supply avatarVerified. A
// current WeChat inventory supplies the paired CFBooleans
// hasUnread/unreadStateKnown. Unknown unread state preserves the existing
// value; duplicate usernames reject the whole batch.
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

// Blacklisted opaque handles retain their value record even when absent from
// the current native inventory. This preserves the stable handle boundary so
// a temporarily absent conversation cannot return under a new handle and
// bypass the Dock blacklist.
- (nullable NSArray<MFQuickReplySpringBoardRecord *> *)replaceValues:
    (NSArray<NSDictionary<NSString *, id> *> *)values
    preservingOpaqueHandles:(NSSet<NSString *> *)preservingOpaqueHandles
    error:(NSError * _Nullable * _Nullable)error;

// Destructive clearing is reserved for a platform-authenticated,
// authoritative-empty publication. It is not a generic reset API.
- (BOOL)clearAllRecords:(NSError * _Nullable * _Nullable)error;

// Monotonically merges process-local activity counters from an authenticated
// client snapshot. Every key must identify an existing opaque record. The
// store writes at most once and performs no disk write when nothing increased.
- (BOOL)mergeActivationCountsByOpaqueHandle:
    (NSDictionary<NSString *, NSNumber *> *)activationCounts
    error:(NSError * _Nullable * _Nullable)error;

// SpringBoard-owned notification/activation fast path. The opaque handle must
// already exist; changing unread state rewrites the bounded value file once.
- (BOOL)setUnreadState:(BOOL)hasUnread
       forOpaqueHandle:(NSString *)opaqueHandle
                 error:(NSError * _Nullable * _Nullable)error;

// Atomic handle-only form used by current-generation foreground unread
// deltas. Every value must be CFBoolean and every handle must already exist.
// The Store validates the complete batch before writing at most once.
- (BOOL)setUnreadStatesByOpaqueHandle:
    (NSDictionary<NSString *, NSNumber *> *)unreadStates
    error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
