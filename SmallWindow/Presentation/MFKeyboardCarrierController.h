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

/// Screen-space top band owned by the main-display system recognizer while the
/// carrier is mounted. Shell and Mini gestures only use this query to yield.
- (BOOL)ownsPriorityInteractionAtScreenPoint:(CGPoint)screenPoint;

/// The mounted keyboard body and its management controls own these points.
/// The caller supplies the point's coordinate space; the full-screen carrier
/// window's empty area is excluded. This does not widen top-drag admission.
- (BOOL)ownsKeyboardInteractionAtPoint:(CGPoint)point
                    inCoordinateSpace:(id<UICoordinateSpace>)coordinateSpace;

/// The display-level recognizer is the sole keyboard move entry. Geometry,
/// clamping, persistence, and logs remain carrier-owned.
- (void)handleSystemTopDragState:(UIGestureRecognizerState)state
                      translation:(CGPoint)translation;

- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
