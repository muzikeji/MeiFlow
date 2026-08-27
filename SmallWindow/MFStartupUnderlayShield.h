#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Creates one transition-only visual copy of the complete Home underlay by
// composing every visible same-scene window at or below the current key Home
// window. It never names or invokes a private wallpaper class/selector.
FOUNDATION_EXPORT UIView * _Nullable MFStartupUnderlayShieldCreateView(
    UIWindowScene *scene,
    UIWindow *coverWindow,
    CGRect coverBounds,
    NSDictionary<NSString *, id> * _Nullable * _Nullable diagnostics
);

NS_ASSUME_NONNULL_END
