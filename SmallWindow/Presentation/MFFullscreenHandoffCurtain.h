#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// A still of the fullscreen App, raised above every window while SpringBoard
// adopts the Scene from the floating presenter. Below it, the floating canvas
// may already be empty and SpringBoard's own canvas may not have drawn yet;
// neither is ever seen. It is lowered only after SpringBoard has had several
// frames to draw, and always within a bounded lifetime.
@interface MFFullscreenHandoffCurtain : NSObject

+ (instancetype)sharedCurtain;

@property (nonatomic, assign, readonly, getter=isRaised) BOOL raised;

// Captures `window` as pixels (static, including remote App layers) and shows
// it in the curtain window at the same on-screen frame.
- (BOOL)raiseWithStillOfWindow:(UIWindow *)window reason:(NSString *)reason;
// Fades the curtain out after `delay`.
- (void)lowerAfterDelay:(NSTimeInterval)delay reason:(NSString *)reason;
// The hand-over failed: the live floating card is shown again at once.
- (void)dropWithReason:(NSString *)reason;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
