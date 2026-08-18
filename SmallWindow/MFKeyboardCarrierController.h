#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// SpringBoard-owned keyboard surface carrier. It never owns App content and
/// never moves the Lightweight shell; it only relocates the active keyboard
/// layer host into a sibling UIWindow that belongs to that host's UIWindowScene.
@interface MFKeyboardCarrierController : NSObject

+ (instancetype)sharedController;

- (void)start;

/// Called from the private host hook after UIKit finishes its own callback.
/// The method only records a weak candidate and schedules reconciliation for a
/// later main-run-loop turn; it must not mutate the view hierarchy inline.
- (void)registerKeyboardLayerHostViewCandidate:(UIView *)hostView;

/// The AppSwitcher remains visually authoritative over every MeiFlow surface.
- (void)setSystemSwitcherVisuallyOccluded:(BOOL)occluded
                                    reason:(NSString *)reason;

/// Screen-space priority region used by sibling MeiFlow windows. While the
/// carrier is mounted, overlapping pass-through windows must yield only this
/// exact top interaction band so the keyboard drag keeps one input owner.
- (BOOL)ownsPriorityInteractionAtScreenPoint:(CGPoint)screenPoint;

/// Proxy entry used only by an overlapping MeiFlow shell that won the UIKit
/// touch route. Geometry, clamping, persistence, and logs remain carrier-owned.
- (void)handlePriorityTopDragState:(UIGestureRecognizerState)state
                        translation:(CGPoint)translation;

- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
