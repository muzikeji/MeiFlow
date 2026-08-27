#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Returns the exact physical-display-axis transform for `view` by converting
// basis points through UIKit. No interface-orientation enum is converted into
// an assumed clockwise/counter-clockwise angle.
FOUNDATION_EXPORT BOOL MFSmallWindowResolveDisplayTransformForView(
    UIView *view,
    UIScreen *screen,
    CGAffineTransform *transform,
    NSDictionary<NSString *, id> * _Nullable * _Nullable details
);

NS_ASSUME_NONNULL_END
