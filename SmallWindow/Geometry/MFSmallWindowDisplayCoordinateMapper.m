#import "MFSmallWindowDisplayCoordinateMapper.h"
#import <QuartzCore/QuartzCore.h>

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

CGRect MFSmallWindowPhysicalRectForView(UIView *view, CGRect rect) {
    UIWindow *window = view.window;
    if (window == nil || CGRectIsNull(rect) || CGRectIsEmpty(rect)) {
        return CGRectZero;
    }
    CALayer *source = view.layer;
    CALayer *destination = window.layer;
    if (source.presentationLayer != nil && destination.presentationLayer != nil) {
        source = source.presentationLayer;
        destination = destination.presentationLayer;
    }
    CGRect local = [source convertRect:rect toLayer:destination];
    return [window convertRect:local toCoordinateSpace:window.screen.coordinateSpace];
}

CGPoint MFSmallWindowPhysicalPointForView(UIView *view, CGPoint point) {
    return [view convertPoint:point toCoordinateSpace:view.window.screen.coordinateSpace];
}

CGPoint MFSmallWindowViewPointForPhysicalPoint(UIView *view, CGPoint point) {
    return [view convertPoint:point fromCoordinateSpace:view.window.screen.coordinateSpace];
}

CGPoint MFSmallWindowPhysicalVectorForView(UIView *view, CGPoint vector) {
    CGPoint zero = MFSmallWindowPhysicalPointForView(view, CGPointZero);
    CGPoint tip = MFSmallWindowPhysicalPointForView(view, vector);
    return CGPointMake(tip.x - zero.x, tip.y - zero.y);
}

CGRect MFSmallWindowPhysicalSafeBoundsForView(UIView *view) {
    CGRect display = view.window.screen.coordinateSpace.bounds;
    CGRect local = view.safeAreaLayoutGuide.layoutFrame;
    CGRect safe = CGRectIsEmpty(local) ? display :
        [view convertRect:local toCoordinateSpace:view.window.screen.coordinateSpace];
    CGRect intersection = CGRectIntersection(display, safe);
    return CGRectIsEmpty(intersection) ? display : intersection;
}
