#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFNotificationSmallWindowController : NSObject

+ (instancetype)sharedController;
/// Barrage tap. Opens the Lightweight window of the notification's App and,
/// for WeChat/QQ/Douyin with `conversationGoal`, routes to the conversation
/// through the same one-time identity challenge the pull-down uses. The
/// system notification action never runs. YES means admission only.
- (BOOL)openBarrageBulletin:(nullable id)bulletin
          sectionIdentifier:(NSString *)sectionIdentifier
           conversationGoal:(BOOL)conversationGoal;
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
/// After an admitted pull-down the system's quick-reply expansion is declined
/// and the banner would rest until its own timer; this takes it off screen on
/// the next main-loop turn (MFNotificationBannerDismissal). No notification
/// action runs, and the notification stays wherever else the system keeps it.
- (void)dismissConsumedBannerForRequestPresenter:(id)requestPresenter
                                     destination:(id)destination;

@end

NS_ASSUME_NONNULL_END
