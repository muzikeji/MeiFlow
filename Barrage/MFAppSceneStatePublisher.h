#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Event-driven, value-only publisher for the current App's exact UIWindowScene
// identity and native geometry. It does not receive barrage payloads or own UI.
@interface MFAppSceneStatePublisher : NSObject

+ (void)start;

@end

NS_ASSUME_NONNULL_END
