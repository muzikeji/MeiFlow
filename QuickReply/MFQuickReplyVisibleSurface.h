#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
/// Current App-owned UIKit surface. Identity and native route admission remain
/// the responsibility of each platform adapter.
FOUNDATION_EXPORT UIViewController * _Nullable MFQuickReplyCurrentVisibleController(void);
/// Current visible subtree, including native child controllers. Requires an
/// active App/Scene and a visible ancestor chain all the way to its window.
FOUNDATION_EXPORT BOOL MFQuickReplyControllerIsOnCurrentVisibleSurface(UIViewController * _Nullable controller);
NS_ASSUME_NONNULL_END
