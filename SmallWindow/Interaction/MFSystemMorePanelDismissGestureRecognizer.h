#import "MFSystemMiniGestureRecognizer.h"
NS_ASSUME_NONNULL_BEGIN
// Modal outside-tap ownership reuses the verified system registration and
// assertion lifetime. The panel itself is supplied as an excluded rectangle.
@interface MFSystemMorePanelDismissGestureRecognizer : MFSystemMiniGestureRecognizer
+ (instancetype)sharedRecognizer;
@end
NS_ASSUME_NONNULL_END
