#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFWeChatPseudonymKeyMaterial : NSObject

@property (nonatomic, copy, readonly) NSData *key;
@property (nonatomic, copy, readonly) NSString *keyID;

- (instancetype)init NS_UNAVAILABLE;

+ (nullable instancetype)loadOrCreateInDirectoryURL:(NSURL *)directoryURL
                                               error:
    (NSError * _Nullable * _Nullable)error;
+ (nullable instancetype)loadOrCreateInUserDefaults:(NSUserDefaults *)defaults
                                               error:
    (NSError * _Nullable * _Nullable)error;
+ (nullable instancetype)loadOrCreateForCurrentWeChatContainer:
    (NSError * _Nullable * _Nullable)error;

@end

FOUNDATION_EXPORT NSData * _Nullable MFWeChatStableSessionPseudonym(
    NSData *key,
    NSString *internalUsername
);

NS_ASSUME_NONNULL_END
