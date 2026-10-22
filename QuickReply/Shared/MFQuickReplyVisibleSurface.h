#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
/// Current App-owned UIKit surface. Identity and native route admission remain
/// the responsibility of each platform adapter.
FOUNDATION_EXPORT UIViewController * _Nullable MFQuickReplyCurrentVisibleController(void);
/// Current visible subtree, including native child controllers. Requires an
/// active App/Scene and a visible ancestor chain all the way to its window.
FOUNDATION_EXPORT BOOL MFQuickReplyControllerIsOnCurrentVisibleSurface(UIViewController * _Nullable controller);
/// Settle evidence that does not depend on picking one host window: the App
/// and the controller's Scene are active, every view up to its window is
/// visible, and the controller is (inside) the top of its own navigation stack
/// with nothing presented over that stack.
FOUNDATION_EXPORT BOOL MFQuickReplyControllerIsSettledOnScreen(UIViewController * _Nullable controller);
NS_ASSUME_NONNULL_END
