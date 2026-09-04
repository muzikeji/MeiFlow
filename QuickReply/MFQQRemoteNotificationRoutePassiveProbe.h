#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFQQRemoteNotificationRoutePassiveProbe : NSObject

+ (instancetype)sharedProbe;
- (void)installIfPossible;
- (BOOL)isBasicRouteInstalled;
- (void)observeViewControllerDidAppear:(UIViewController *)controller;

@end

NS_ASSUME_NONNULL_END
