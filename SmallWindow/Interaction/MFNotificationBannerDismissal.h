#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// After an admitted pull-down, takes the banner off screen at once without
// running any notification action. Preferred: BannerKit's own revoke of the
// banner's presentable, through an object the banner destination holds that
// answers the revoke selector with the exact expected signature. Otherwise the
// destination's withdrawNotificationRequest:. Every step is checked against the
// runtime before it runs. The first calls of a SpringBoard session also log what
// the runtime offers (selector and ivar names, never notification content).
// Main thread only.
FOUNDATION_EXPORT void MFNotificationBannerDismissConsumed(id requestPresenter,
                                                           id destination);

// Bounded diagnostic of one banner stage transition: the stage argument's
// runtime type (and its value when it is a SpringBoard string or number
// constant) and the trigger. `stage` is the raw argument bits.
FOUNDATION_EXPORT void MFNotificationBannerLogTransition(id destination,
                                                         const void * _Nullable stage,
                                                         long trigger,
                                                         BOOL consumed);

NS_ASSUME_NONNULL_END
