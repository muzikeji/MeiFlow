#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFNotificationSmallWindowController : NSObject

+ (instancetype)sharedController;
- (void)attachToNotificationView:(UIView *)view
                        lookView:(nullable UIView *)lookView
               sectionIdentifier:(nullable NSString *)sectionIdentifier;

@end

NS_ASSUME_NONNULL_END
