#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFQQPseudonymKeyMaterial : NSObject

@property (nonatomic, copy, readonly) NSData *key;
@property (nonatomic, copy, readonly) NSString *keyID;

- (instancetype)init NS_UNAVAILABLE;

+ (nullable instancetype)loadOrCreateInDirectoryURL:(NSURL *)directoryURL
                                               error:
    (NSError * _Nullable * _Nullable)error;
+ (nullable instancetype)loadOrCreateForCurrentQQContainer:
    (NSError * _Nullable * _Nullable)error;

@end

FOUNDATION_EXPORT NSData * _Nullable MFQQStableSessionPseudonym(
    NSData *key,
    int32_t chatType,
    NSString *peerUID,
    int64_t peerUIN
);

NS_ASSUME_NONNULL_END
