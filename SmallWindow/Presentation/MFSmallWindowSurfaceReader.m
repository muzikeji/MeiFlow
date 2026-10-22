#import "MFSmallWindowSurfaceReader.h"

#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>

NSArray<NSString *> *MFSmallWindowSurfaceSubviewClassNames(UIView *view) {
    if (view == nil) {
        return @[];
    }
    NSMutableArray<NSString *> *classNames = [NSMutableArray array];
    for (UIView *subview in view.subviews) {
        if (classNames.count >= 8) {
            break;
        }
        [classNames addObject:NSStringFromClass(subview.class)];
    }
    return [classNames copy];
}

NSString *MFSmallWindowSurfaceObjectToken(id object) {
    return object == nil ? @"" :
        [NSString stringWithFormat:@"%p", (__bridge void *)object];
}

NSDictionary<NSString *, id> *MFSmallWindowSurfaceLayerSnapshot(CALayer *layer,
                                                           NSUInteger depth) {
    if (layer == nil) {
        return @{};
    }
    CALayer *presentationLayer = layer.presentationLayer;
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"class": NSStringFromClass(layer.class),
        @"token": MFSmallWindowSurfaceObjectToken(layer),
        @"frame": NSStringFromCGRect(layer.frame),
        @"bounds": NSStringFromCGRect(layer.bounds),
        @"position": NSStringFromCGPoint(layer.position),
        @"opacity": @(layer.opacity),
        @"hidden": @(layer.hidden),
        @"contentsAvailable": @(layer.contents != nil),
        @"sublayerCount": @(layer.sublayers.count),
        @"delegateClass": layer.delegate == nil ? @"" :
            NSStringFromClass([layer.delegate class]),
        @"presentationToken": MFSmallWindowSurfaceObjectToken(presentationLayer),
        @"presentationFrame": presentationLayer == nil ? @"" :
            NSStringFromCGRect(presentationLayer.frame),
        @"presentationOpacity": presentationLayer == nil ? @(-1) :
            @(presentationLayer.opacity),
        @"presentationHidden": presentationLayer == nil ? @NO :
            @(presentationLayer.hidden),
        @"presentationContentsAvailable": presentationLayer == nil ? @NO :
            @(presentationLayer.contents != nil)
    } mutableCopy];
    if (depth > 0) {
        NSMutableArray<NSDictionary<NSString *, id> *> *children =
            [NSMutableArray array];
        for (CALayer *child in layer.sublayers) {
            if (children.count >= 6) {
                break;
            }
            [children addObject:MFSmallWindowSurfaceLayerSnapshot(child, depth - 1)];
        }
        snapshot[@"sublayers"] = [children copy];
    }
    return [snapshot copy];
}

BOOL MFSmallWindowSurfaceHasExactObjectGetter(id object, SEL selector) {
    if (object == nil || selector == NULL) {
        return NO;
    }
    Method method = class_getInstanceMethod([object class], selector);
    if (method == NULL) {
        return NO;
    }
    const char *types = method_getTypeEncoding(method);
    return types != NULL && strcmp(types, "@16@0:8") == 0;
}

UIView *MFSmallWindowSurfaceReadPresentationView(id presenter,
                                           BOOL *abiAvailable,
                                           BOOL *readSucceeded,
                                           NSString **exceptionName,
                                           NSString **exceptionReason) {
    SEL selector = NSSelectorFromString(@"presentationView");
    BOOL abiMatches = MFSmallWindowSurfaceHasExactObjectGetter(presenter, selector);
    if (abiAvailable != NULL) {
        *abiAvailable = abiMatches;
    }
    if (readSucceeded != NULL) {
        *readSucceeded = NO;
    }
    if (!abiMatches) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id value = sendObject(presenter, selector);
        if (readSucceeded != NULL) {
            *readSucceeded = [value isKindOfClass:UIView.class];
        }
        return [value isKindOfClass:UIView.class] ? value : nil;
    } @catch (NSException *exception) {
        if (exceptionName != NULL) {
            *exceptionName = exception.name ?: @"";
        }
        if (exceptionReason != NULL) {
            *exceptionReason = exception.reason ?: @"";
        }
        return nil;
    }
}

BOOL MFSmallWindowSurfaceViewHasVisibleGeometry(UIView *view, UIWindow *window,
                                          CGRect *frameInWindowOut) {
    if (frameInWindowOut != NULL) {
        *frameInWindowOut = CGRectNull;
    }
    if (view == nil || window == nil || view.window != window ||
        CGRectIsEmpty(view.bounds) || CGRectIsNull(view.bounds) ||
        CGRectIsInfinite(view.bounds)) {
        return NO;
    }
    CGRect frameInWindow = [view convertRect:view.bounds toView:window];
    if (frameInWindowOut != NULL) {
        *frameInWindowOut = frameInWindow;
    }
    if (CGRectIsEmpty(frameInWindow) || CGRectIsNull(frameInWindow) ||
        CGRectIsInfinite(frameInWindow)) {
        return NO;
    }
    CGRect intersection = CGRectIntersection(frameInWindow, window.bounds);
    return !CGRectIsEmpty(intersection) && !CGRectIsNull(intersection);
}

BOOL MFSmallWindowSurfaceClassDescribesClientSurface(Class candidateClass) {
    if (candidateClass == Nil) {
        return NO;
    }
    NSString *name = NSStringFromClass(candidateClass);
    for (NSString *fragment in @[
            @"Remote", @"Scene", @"LayerHost", @"Context", @"IOSurface"
        ]) {
        if ([name rangeOfString:fragment
                        options:NSCaseInsensitiveSearch].location != NSNotFound) {
            return YES;
        }
    }
    return NO;
}

NSDictionary<NSString *, id> *MFSmallWindowSurfaceClientSurfaceEvidence(
    UIView *hostView
) {
    if (hostView == nil) {
        return @{
            @"available": @NO,
            @"live": @NO,
            @"reason": @"host-view-unavailable"
        };
    }

    static NSUInteger const maximumViews = 64;
    static NSUInteger const maximumLayers = 128;
    NSMutableArray<UIView *> *pendingViews =
        [NSMutableArray arrayWithArray:hostView.subviews ?: @[]];
    NSMutableArray<NSNumber *> *pendingViewAncestorVisibility =
        [NSMutableArray arrayWithCapacity:pendingViews.count];
    for (NSUInteger index = 0; index < pendingViews.count; index += 1) {
        [pendingViewAncestorVisibility addObject:@YES];
    }
    NSMutableArray<CALayer *> *pendingLayers =
        [NSMutableArray arrayWithArray:hostView.layer.sublayers ?: @[]];
    NSMutableArray<NSNumber *> *pendingLayerAncestorVisibility =
        [NSMutableArray arrayWithCapacity:pendingLayers.count];
    for (NSUInteger index = 0; index < pendingLayers.count; index += 1) {
        [pendingLayerAncestorVisibility addObject:@YES];
    }
    NSMutableArray<NSString *> *candidateViewClasses = [NSMutableArray array];
    NSMutableArray<NSString *> *candidateLayerClasses = [NSMutableArray array];
    NSUInteger viewCount = 0;
    NSUInteger visibleViewCount = 0;
    NSUInteger layerCount = 0;
    NSUInteger visibleLayerCount = 0;
    NSUInteger visibleCandidateCount = 0;
    NSUInteger visibleCandidateViewCount = 0;
    NSUInteger visibleCandidateLayerCount = 0;
    NSUInteger visibleContentsLayerCount = 0;
    BOOL viewTraversalTruncated = NO;
    BOOL layerTraversalTruncated = NO;

    while (pendingViews.count > 0) {
        if (viewCount >= maximumViews) {
            viewTraversalTruncated = YES;
            break;
        }
        UIView *view = pendingViews.firstObject;
        [pendingViews removeObjectAtIndex:0];
        BOOL ancestorsVisible =
            pendingViewAncestorVisibility.firstObject.boolValue;
        [pendingViewAncestorVisibility removeObjectAtIndex:0];
        viewCount += 1;
        BOOL visible = ancestorsVisible && !view.hidden && view.alpha > 0.01 &&
            !CGRectIsEmpty(view.bounds) && !CGRectIsNull(view.bounds) &&
            !CGRectIsInfinite(view.bounds);
        if (visible) {
            visibleViewCount += 1;
        }
        if (MFSmallWindowSurfaceClassDescribesClientSurface(view.class)) {
            if (candidateViewClasses.count < 12) {
                [candidateViewClasses addObject:NSStringFromClass(view.class)];
            }
            if (visible) {
                visibleCandidateCount += 1;
                visibleCandidateViewCount += 1;
            }
        }
        NSArray<UIView *> *subviews = view.subviews ?: @[];
        [pendingViews addObjectsFromArray:subviews];
        for (NSUInteger index = 0; index < subviews.count; index += 1) {
            [pendingViewAncestorVisibility addObject:@(visible)];
        }
    }

    while (pendingLayers.count > 0) {
        if (layerCount >= maximumLayers) {
            layerTraversalTruncated = YES;
            break;
        }
        CALayer *layer = pendingLayers.firstObject;
        [pendingLayers removeObjectAtIndex:0];
        BOOL ancestorsVisible =
            pendingLayerAncestorVisibility.firstObject.boolValue;
        [pendingLayerAncestorVisibility removeObjectAtIndex:0];
        layerCount += 1;
        BOOL visible = ancestorsVisible && !layer.hidden &&
            layer.opacity > 0.01 &&
            !CGRectIsEmpty(layer.bounds) && !CGRectIsNull(layer.bounds) &&
            !CGRectIsInfinite(layer.bounds);
        if (visible) {
            visibleLayerCount += 1;
        }
        if (visible && layer.contents != nil) {
            visibleContentsLayerCount += 1;
        }
        if (MFSmallWindowSurfaceClassDescribesClientSurface(layer.class)) {
            if (candidateLayerClasses.count < 12) {
                [candidateLayerClasses addObject:NSStringFromClass(layer.class)];
            }
            if (visible) {
                visibleCandidateCount += 1;
                visibleCandidateLayerCount += 1;
            }
        }
        NSArray<CALayer *> *sublayers = layer.sublayers ?: @[];
        [pendingLayers addObjectsFromArray:sublayers];
        for (NSUInteger index = 0; index < sublayers.count; index += 1) {
            [pendingLayerAncestorVisibility addObject:@(visible)];
        }
    }

    BOOL available = hostView.layer != nil &&
        (viewCount > 0 || layerCount > 0);
    BOOL live = available &&
        (visibleCandidateCount > 0 || visibleContentsLayerCount > 0);
    return @{
        @"available": @(available),
        @"live": @(live),
        @"descendantViewCount": @(viewCount),
        @"visibleDescendantViewCount": @(visibleViewCount),
        @"descendantLayerCount": @(layerCount),
        @"visibleDescendantLayerCount": @(visibleLayerCount),
        @"visibleClientCandidateCount": @(visibleCandidateCount),
        @"visibleClientCandidateViewCount": @(
            visibleCandidateViewCount),
        @"visibleClientCandidateLayerCount": @(
            visibleCandidateLayerCount),
        @"visibleContentsLayerCount": @(visibleContentsLayerCount),
        @"candidateViewClasses": [candidateViewClasses copy],
        @"candidateLayerClasses": [candidateLayerClasses copy],
        @"viewTraversalTruncated": @(viewTraversalTruncated),
        @"layerTraversalTruncated": @(layerTraversalTruncated),
        @"evidenceSource":
            @"public-view-layer-hierarchy-and-visible-nonempty-client-candidates"
    };
}
