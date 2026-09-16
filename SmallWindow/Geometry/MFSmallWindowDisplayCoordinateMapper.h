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

// Shared physical display contract for system input and presentation geometry.
FOUNDATION_EXPORT CGRect MFSmallWindowPhysicalRectForView(UIView *view, CGRect rect);
FOUNDATION_EXPORT CGPoint MFSmallWindowPhysicalPointForView(UIView *view, CGPoint point);
FOUNDATION_EXPORT CGPoint MFSmallWindowViewPointForPhysicalPoint(UIView *view, CGPoint point);
FOUNDATION_EXPORT CGPoint MFSmallWindowPhysicalVectorForView(UIView *view, CGPoint vector);
FOUNDATION_EXPORT CGRect MFSmallWindowPhysicalSafeBoundsForView(UIView *view);

NS_ASSUME_NONNULL_END
