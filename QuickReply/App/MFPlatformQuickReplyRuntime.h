#import <Foundation/Foundation.h>
#import "../Shared/MFQuickReplyPlatform.h"

NS_ASSUME_NONNULL_BEGIN

// Common lifecycle for exactly one platform adapter in the current process.
// QQ and Douyin selectors/offsets/navigation remain in their own adapter
// slices; this object owns only shared session publication and pipeline state.
@interface MFPlatformQuickReplyRuntime : NSObject
    <MFQuickReplyPlatformAdapter>

+ (instancetype)sharedRuntime;
@property (nonatomic, assign, readonly) MFQuickReplyPlatform platform;

@end

NS_ASSUME_NONNULL_END
