#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// After an admitted pull-down, takes the banner off screen at once without
// running any notification action: once the finger lets go, the destination
// dismisses the banner it presents, forced past "sticky", only when that is
// the pulled request (416). Fallbacks when that selector does not match this
// build: BannerKit revoke of the banner's presentable, then the destination's
// withdrawNotificationRequest:. Every step is checked against the runtime
// before it runs. Main thread only.
FOUNDATION_EXPORT void MFNotificationBannerDismissConsumed(id requestPresenter,
                                                           id destination);

// Verbose-only, bounded diagnostic of one banner stage transition: the stage argument's
// runtime type (and its value when it is a SpringBoard string or number
// constant) and the trigger. `stage` is the raw argument bits.
FOUNDATION_EXPORT void MFNotificationBannerLogTransition(id destination,
                                                         const void * _Nullable stage,
                                                         long trigger,
                                                         BOOL consumed);

NS_ASSUME_NONNULL_END
