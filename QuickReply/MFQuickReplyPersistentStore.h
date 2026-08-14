#import <Foundation/Foundation.h>

#import "MFQuickReplyLimits.h"

NS_ASSUME_NONNULL_BEGIN

// The store is intentionally independent from the in-process registry and
// transport. It contains only value data that can be safely rebuilt after a
// WeChat process generation changes; native contacts, navigation objects,
// usernames and message content are never accepted by this API.
FOUNDATION_EXPORT NSUInteger const MFQuickReplyPersistentMaximumSessionCount;
FOUNDATION_EXPORT NSUInteger const MFQuickReplyPersistentStableIdentifierLength;

@interface MFQuickReplyPersistentSession : NSObject <NSCopying>

@property (nonatomic, copy, readonly) NSString *stableIdentifier;
@property (nonatomic, copy, readonly) NSData *avatarData;
@property (nonatomic, assign, readonly) uint64_t activationCount;
@property (nonatomic, assign, readonly) uint64_t firstObservedSequence;
@property (nonatomic, assign, readonly) uint64_t lastObservedSequence;

- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithStableIdentifier:(NSString *)stableIdentifier
                                        avatarData:(NSData *)avatarData
                                   activationCount:(uint64_t)activationCount
                               firstObservedSequence:(uint64_t)firstObservedSequence
                                lastObservedSequence:(uint64_t)lastObservedSequence
    NS_DESIGNATED_INITIALIZER;

@end

@interface MFQuickReplyPersistentStore : NSObject

+ (instancetype)sharedStore;

- (instancetype)init NS_UNAVAILABLE;

// The directory and file name are injectable so the value contract can be
// tested without touching the real application container. Production uses a
// private Application Support directory with 0700/0600 permissions.
- (nullable instancetype)initWithDirectoryURL:(NSURL *)directoryURL
                                      fileName:(NSString *)fileName
    NS_DESIGNATED_INITIALIZER;

@property (nonatomic, copy, readonly) NSURL *directoryURL;
@property (nonatomic, copy, readonly) NSURL *fileURL;

- (NSArray<MFQuickReplyPersistentSession *> *)sessions;
- (nullable MFQuickReplyPersistentSession *)sessionForStableIdentifier:
    (NSString *)stableIdentifier;

// Writes atomically and returns NO when the value or filesystem contract is
// invalid. A failed write leaves the previously committed file untouched.
- (BOOL)upsertSession:(MFQuickReplyPersistentSession *)session
                error:(NSError * _Nullable * _Nullable)error;

@end

NS_ASSUME_NONNULL_END
