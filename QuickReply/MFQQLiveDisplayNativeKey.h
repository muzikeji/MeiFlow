#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFQQLiveDisplayNativeKey : NSObject <NSCopying>

@property (nonatomic, assign, readonly) int32_t chatType;
@property (nonatomic, copy, readonly) NSString *peerUID;
@property (nonatomic, assign, readonly) int64_t peerUIN;

- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithChatType:(int32_t)chatType
                                  peerUID:(NSString *)peerUID
                                  peerUIN:(int64_t)peerUIN
    NS_DESIGNATED_INITIALIZER;

@end

NS_ASSUME_NONNULL_END
