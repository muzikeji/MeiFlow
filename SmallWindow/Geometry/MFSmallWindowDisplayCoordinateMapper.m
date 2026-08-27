#import "MFSmallWindowDisplayCoordinateMapper.h"

#import "MFSmallWindowDisplayBasisGeometry.h"

BOOL MFSmallWindowResolveDisplayTransformForView(
    UIView *view,
    UIScreen *screen,
    CGAffineTransform *transform,
    NSDictionary<NSString *, id> **details
) {
    if (transform != NULL) {
        *transform = CGAffineTransformIdentity;
    }
    id<UICoordinateSpace> displaySpace = screen.coordinateSpace;
    CGRect displayBounds = displaySpace.bounds;
    if (view == nil || screen == nil || view.window == nil ||
        CGRectIsEmpty(displayBounds)) {
        if (details != NULL) {
            *details = @{
                @"resolved": @NO,
                @"reason": @"view-or-display-unavailable"
            };
        }
        return NO;
    }
    CGPoint displayOrigin = displayBounds.origin;
    CGPoint localOrigin = [view convertPoint:displayOrigin
                         fromCoordinateSpace:displaySpace];
    CGPoint localX = [view convertPoint:CGPointMake(
        displayOrigin.x + 100.0, displayOrigin.y)
                         fromCoordinateSpace:displaySpace];
    CGPoint localY = [view convertPoint:CGPointMake(
        displayOrigin.x, displayOrigin.y + 100.0)
                         fromCoordinateSpace:displaySpace];
    MFSmallWindowDisplayBasisGeometry basis =
        MFSmallWindowCalculateDisplayBasisGeometry(
            (MFSmallWindowDisplayPoint){localOrigin.x, localOrigin.y},
            (MFSmallWindowDisplayPoint){localX.x, localX.y},
            (MFSmallWindowDisplayPoint){localY.x, localY.y});
    if (!basis.valid) {
        if (details != NULL) {
            *details = @{
                @"resolved": @NO,
                @"reason": @"display-basis-invalid",
                @"localOrigin": NSStringFromCGPoint(localOrigin),
                @"localX": NSStringFromCGPoint(localX),
                @"localY": NSStringFromCGPoint(localY),
                @"determinant": @(basis.determinant),
                @"orthogonalityError": @(basis.orthogonalityError)
            };
        }
        return NO;
    }
    CGAffineTransform resolved = CGAffineTransformMake(
        basis.a, basis.b, basis.c, basis.d, 0.0, 0.0);
    if (transform != NULL) {
        *transform = resolved;
    }
    if (details != NULL) {
        *details = @{
            @"resolved": @YES,
            @"source": @"UIKit-coordinate-space-basis",
            @"displayBounds": NSStringFromCGRect(displayBounds),
            @"localOrigin": NSStringFromCGPoint(localOrigin),
            @"localX": NSStringFromCGPoint(localX),
            @"localY": NSStringFromCGPoint(localY),
            @"transform": NSStringFromCGAffineTransform(resolved),
            @"determinant": @(basis.determinant),
            @"orthogonalityError": @(basis.orthogonalityError)
        };
    }
    return YES;
}
