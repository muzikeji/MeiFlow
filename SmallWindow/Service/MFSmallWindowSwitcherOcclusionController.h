#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "MFSmallWindowService.h"

@class MFSmallWindowRouter;

NS_ASSUME_NONNULL_BEGIN

// The AppSwitcher's visual occlusion of the small windows (the Router command
// interface, second step, 2026-10-27): one object the root Router owns, the
// lock-recovery recipe. The exact SBMainSwitcherWindow evidence and the
// suppression it arms were the Router's `visibleSwitcherWindow` /
// `switcherVisualOcclusionActive` plus three Lifecycle slice methods; they
// live here verbatim. The composition root keeps observing through the
// service's one-line forwarders; other slices read
// `self.switcherOcclusion.visualOcclusionActive`.
@interface MFSmallWindowSwitcherOcclusionController : NSObject
- (instancetype)initWithService:(MFSmallWindowService *)service router:(MFSmallWindowRouter *)router;
@property (nonatomic, weak, readonly, nullable) MFSmallWindowService *service;
@property (nonatomic, strong, readonly) MFSmallWindowRouter *routingComponent;

/// The main Switcher window currently evidenced visible or key, if any.
@property (nonatomic, weak, nullable) UIWindow *visibleWindow;
/// Whether that evidence plus the semantic AppSwitcher authority suppress
/// MeiFlow's visuals right now.
@property (nonatomic, assign) BOOL visualOcclusionActive;

- (void)handleSwitcherWindowVisibilityNotification:(NSNotification *)notification;
- (void)handleSystemAppSwitcherStateDidChangeNotification:(NSNotification *)notification;
- (void)reconcileSwitcherVisualOcclusionForReason:(NSString *)reason
                                          occluded:(BOOL)occluded
                                             level:(CGFloat)level;
@end

NS_ASSUME_NONNULL_END
