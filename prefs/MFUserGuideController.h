#import <UIKit/UIKit.h>
#import "MFUserGuideModel.h"

NS_ASSUME_NONNULL_BEGIN

// 1.0.3-001: the centered, swipeable user-guide card. It opens by itself the
// first time the settings page appears after install (once per guide content
// version) and from the 使用说明 row at the top of the settings root.
@interface MFUserGuideController : UIViewController
// The guide shipped in the preference bundle (UserGuide.plist); nil if the
// resource is missing or malformed.
+ (nullable MFUserGuideModel *)loadedModel;
// Presents the card over the host; records the guide version as seen when
// the user closes it (关闭 or 开始使用), not when it merely appears.
+ (void)presentFromViewController:(UIViewController *)host model:(MFUserGuideModel *)model;
@end

NS_ASSUME_NONNULL_END
