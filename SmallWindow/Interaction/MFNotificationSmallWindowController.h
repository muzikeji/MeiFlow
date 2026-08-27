#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFNotificationSmallWindowController : NSObject

+ (instancetype)sharedController;
/// SpringBoard bulletin-publish observer. A uniquely matched WeChat identity
/// marks only its existing opaque Dock record unread; system actions and
/// notification presentation remain untouched.
- (void)observePublishedBulletin:(id)bulletin
               sectionIdentifier:(nullable NSString *)sectionIdentifier;
/// Returns YES only after MeiFlow synchronously admits the notification's
/// section identifier as a Lightweight-window request. The caller may then
/// consume the system transition without invoking the notification action.
- (BOOL)handleBannerTransitionForRequestPresenter:(id)requestPresenter
                                            stage:(NSInteger)stage
                                          trigger:(NSInteger)trigger;

@end

NS_ASSUME_NONNULL_END
