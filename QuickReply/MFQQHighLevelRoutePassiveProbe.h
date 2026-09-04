#import <Foundation/Foundation.h>

@class UIViewController;

NS_ASSUME_NONNULL_BEGIN

@interface MFQQHighLevelRoutePassiveProbe : NSObject

+ (instancetype)sharedProbe;
- (void)installIfPossible;
- (void)observeViewControllerDidAppear:(UIViewController *)controller;

@end

NS_ASSUME_NONNULL_END
