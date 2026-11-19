#import "MFKeyboardClientRuntime.h"
#import "MFPrivateABI.h"

#import "MFKeyboardStateBridge.h"

#import <objc/message.h>
#import <objc/runtime.h>

static CGRect MFKeyboardClientPhysicalReferenceBounds;
static BOOL MFKeyboardClientPhysicalReferenceBoundsAvailable;
static id MFKeyboardClientFrameChangeObserver;
static id MFKeyboardClientDidChangeFrameObserver;
static id MFKeyboardClientDidShowObserver;
static id MFKeyboardClientHideObserver;
static id MFKeyboardClientDismissObserver;
static id MFKeyboardClientForegroundObserver;
static NSUInteger MFKeyboardClientScreenReferenceLogCount;
static NSUInteger MFKeyboardClientSceneReferenceLogCount;
static NSUInteger MFKeyboardClientIntersectionLogCount;
static BOOL MFKeyboardClientStarted;
static NSNotification *MFKeyboardClientLastKeyboardNotification;
static unsigned long long MFKeyboardClientLastPublishedGeneration;
static BOOL MFKeyboardClientHasPublishedGeneration;
static id MFKeyboardClientStateObserver;
static __weak UIWindow *MFKeyboardClientKeyboardWindow;
static NSHashTable<UIView *> *MFKeyboardClientMaskedInputSets;

static id MFKeyboardClientObjectGetter(id object, NSString *selectorName) {
    return MFPrivateABIObjectGetter(object, selectorName);
}

static BOOL MFKeyboardClientExternalizationActive(void) {
    NSDictionary<NSString *, id> *state = [MFKeyboardStateBridge
        latestExternalizationState];
    return [state[@"active"] boolValue] &&
        [state[@"bundleIdentifier"] isEqualToString:
            NSBundle.mainBundle.bundleIdentifier];
}

static NSString *MFKeyboardClientSceneIdentifier(UIWindowScene *scene) {
    id workspaceScene = MFKeyboardClientObjectGetter(scene, @"_scene");
    id identifier = MFKeyboardClientObjectGetter(
        workspaceScene, @"identifier");
    return [identifier isKindOfClass:NSString.class] ? identifier : @"";
}

static BOOL MFKeyboardClientTargetsAnotherContext(UIWindowScene *scene) {
    NSDictionary<NSString *, id> *state = [MFKeyboardStateBridge
        latestExternalizationState];
    NSString *targetBundle =
        [state[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
            state[@"bundleIdentifier"] : @"";
    NSString *targetScene =
        [state[@"sceneIdentifier"] isKindOfClass:NSString.class] ?
            state[@"sceneIdentifier"] : @"";
    if (![state[@"active"] boolValue] || targetBundle.length == 0 ||
        targetScene.length == 0) {
        return NO;
    }
    if (![targetBundle isEqualToString:
            NSBundle.mainBundle.bundleIdentifier]) {
        return YES;
    }
    return scene != nil &&
        ![MFKeyboardClientSceneIdentifier(scene) isEqualToString:targetScene];
}

static BOOL MFKeyboardClientMatchesScene(UIWindowScene *scene) {
    NSDictionary<NSString *, id> *state = [MFKeyboardStateBridge
        latestExternalizationState];
    NSString *targetScene =
        [state[@"sceneIdentifier"] isKindOfClass:NSString.class] ?
            state[@"sceneIdentifier"] : @"";
    return [state[@"active"] boolValue] && targetScene.length > 0 &&
        [state[@"bundleIdentifier"] isEqualToString:
            NSBundle.mainBundle.bundleIdentifier] &&
        scene != nil &&
        [MFKeyboardClientSceneIdentifier(scene) isEqualToString:targetScene];
}

// Rounds every input set under the keyboard window. The keyboard scene keeps a
// placeholder at the top of a set for an accessory view the App's own scene
// draws (Douyin's comment field: 40 pt). Nothing is drawn there, so the set's
// top corners fall on clear pixels; the set is then masked from the end of
// that band with rounded top corners. The mask has no bottom edge and no
// subview is clipped: the keyboard draws below its own view's bounds
// (1.0.4-012 clipped that view and cut the keyboard's bottom off). A later
// pass that no longer finds the band removes the mask (nil: all of them).
static void MFKeyboardClientRoundInputHostViews(UIView *rootView) {
    Class placeholderClass = NSClassFromString(@"_UIRemoteKeyboardPlaceholderView");
    NSString *maskName = @"com.xcode.meiflow.keyboard-top";
    NSHashTable<UIView *> *masked = [NSHashTable weakObjectsHashTable];
    NSMutableArray<UIView *> *queue = [NSMutableArray array];
    if ([rootView isKindOfClass:UIView.class]) {
        [queue addObject:rootView];
    }
    for (NSUInteger index = 0; index < queue.count && index < 96; index += 1) {
        UIView *view = queue[index];
        if ([view isKindOfClass:NSClassFromString(@"UIInputSetHostView")]) {
            view.layer.cornerRadius = 28.0;
            view.layer.masksToBounds = YES;
            CGFloat clearHeight = 0.0;
            for (UIView *subview in view.subviews) {
                if (placeholderClass != Nil && [subview isKindOfClass:placeholderClass] &&
                    CGRectGetMinY(subview.frame) < 0.5) {
                    clearHeight = MAX(clearHeight, CGRectGetMaxY(subview.frame));
                }
            }
            BOOL clearBand = clearHeight >= 0.5;
            for (UIView *subview in view.subviews) {
                if (!clearBand || [subview isKindOfClass:placeholderClass] ||
                    subview.hidden || CGRectGetHeight(subview.frame) < 0.5) {
                    continue;
                }
                // Drawn across the placeholder: the set's own corners show.
                clearBand = CGRectGetMinY(subview.frame) >= clearHeight - 0.5;
            }
            CAShapeLayer *mask = (CAShapeLayer *)view.layer.mask;
            BOOL ours = [mask isKindOfClass:CAShapeLayer.class] && [mask.name isEqualToString:maskName];
            if (clearBand && (ours || mask == nil)) {
                if (!ours) {
                    mask = [CAShapeLayer layer];
                    mask.name = maskName;
                    view.layer.mask = mask;
                }
                CGFloat width = CGRectGetWidth(view.bounds);
                CGMutablePathRef path = CGPathCreateMutable();
                CGPathMoveToPoint(path, NULL, 0.0, 100000.0);
                CGPathAddArcToPoint(path, NULL, 0.0, clearHeight, 28.0, clearHeight, 28.0);
                CGPathAddArcToPoint(path, NULL, width, clearHeight, width, clearHeight + 28.0, 28.0);
                CGPathAddLineToPoint(path, NULL, width, 100000.0);
                CGPathCloseSubpath(path);
                mask.path = path;
                CGPathRelease(path);
                [masked addObject:view];
            }
        }
        if (queue.count < 96) {
            [queue addObjectsFromArray:view.subviews ?: @[]];
        }
    }
    for (UIView *view in MFKeyboardClientMaskedInputSets.allObjects) {
        if (![masked containsObject:view] && [view.layer.mask.name isEqualToString:maskName]) {
            view.layer.mask = nil;
        }
    }
    MFKeyboardClientMaskedInputSets = masked;
}

// Where UIKit asks nothing: a keyboard frame that has settled, or a target
// that changed under a keyboard that stayed up.
static void MFKeyboardClientRoundKeyboardWindow(void) {
    MFKeyboardClientRoundInputHostViews(MFKeyboardClientExternalizationActive() ?
        MFKeyboardClientKeyboardWindow : nil);
}

static void MFKeyboardClientPublishFrame(NSNotification *notification) {
    NSDictionary<NSString *, id> *state = [MFKeyboardStateBridge
        latestExternalizationState];
    if (![state[@"active"] boolValue] ||
        ![state[@"bundleIdentifier"] isEqualToString:
            NSBundle.mainBundle.bundleIdentifier]) {
        return;
    }
    UIWindowScene *matchedScene = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class] &&
            MFKeyboardClientMatchesScene((UIWindowScene *)scene)) {
            matchedScene = (UIWindowScene *)scene;
            break;
        }
    }
    NSValue *frameValue = notification.userInfo[
        UIKeyboardFrameEndUserInfoKey];
    if (matchedScene == nil || ![frameValue isKindOfClass:NSValue.class]) {
        return;
    }
    CGRect frame = frameValue.CGRectValue;
    CGRect referenceBounds = matchedScene.screen.bounds;
    BOOL visible = ![notification.name isEqualToString:
        UIKeyboardWillHideNotification] && !CGRectIsEmpty(frame) &&
        CGRectGetMinY(frame) < CGRectGetMaxY(referenceBounds) - 1.0;
    [MFKeyboardStateBridge publishFrame:@{
        @"bundleIdentifier": state[@"bundleIdentifier"] ?: @"",
        @"sceneIdentifier": state[@"sceneIdentifier"] ?: @"",
        @"serverIdentifier": state[@"serverIdentifier"] ?: @"",
        @"visible": @(visible),
        @"frameCoordinateSpace": @"client-keyboard-reference-v1",
        @"referenceWidth": @(referenceBounds.size.width),
        @"referenceHeight": @(referenceBounds.size.height),
        @"x": @(frame.origin.x),
        @"y": @(frame.origin.y),
        @"width": @(frame.size.width),
        @"height": @(frame.size.height),
        @"duration": notification.userInfo[
            UIKeyboardAnimationDurationUserInfoKey] ?: @0,
        @"curve": notification.userInfo[
            UIKeyboardAnimationCurveUserInfoKey] ?: @0,
        @"generation": state[@"generation"] ?: @0,
        @"capturedAt": [NSDate date]
    }];
    MFKeyboardClientLastPublishedGeneration =
        [state[@"generation"] unsignedLongLongValue];
    MFKeyboardClientHasPublishedGeneration = YES;
}

// B28 (444): UIKit posts keyboard notifications only when the keyboard moves.
// SpringBoard retires and re-publishes the externalization target with a new
// generation around every window transition, and the carrier mounts again
// only from a frame that carries the new generation. Keep the last keyboard
// notification so a keyboard that simply stayed up is published again.
static void MFKeyboardClientRememberKeyboardNotification(
    NSNotification *notification) {
    if (notification == nil) {
        return;
    }
    MFKeyboardClientLastKeyboardNotification = [NSNotification
        notificationWithName:notification.name
                      object:nil
                    userInfo:notification.userInfo];
    MFKeyboardClientPublishFrame(notification);
}

static void MFKeyboardClientRepublishLastFrameForState(
    NSDictionary<NSString *, id> *state) {
    NSNotification *last = MFKeyboardClientLastKeyboardNotification;
    if (![state isKindOfClass:NSDictionary.class] ||
        ![state[@"active"] boolValue] ||
        ![state[@"bundleIdentifier"] isEqualToString:
            NSBundle.mainBundle.bundleIdentifier] ||
        last == nil ||
        [last.name isEqualToString:UIKeyboardWillHideNotification]) {
        return;
    }
    unsigned long long generation =
        [state[@"generation"] unsignedLongLongValue];
    if (MFKeyboardClientHasPublishedGeneration &&
        generation == MFKeyboardClientLastPublishedGeneration) {
        return;
    }
    MFKeyboardClientPublishFrame(last);
    NSLog(@"[MeiFlow] keyboard-client route=republish-frame generation=%llu previousGeneration=%llu identityLogged=0 contentCaptured=0",
          generation, MFKeyboardClientLastPublishedGeneration);
}

static void MFKeyboardClientHandleDismissal(NSNotification *notification) {
    NSDictionary<NSString *, id> *state = [MFKeyboardStateBridge
        latestExternalizationState];
    NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier ?: @"";
    if ([notification.userInfo[@"scope"] isEqual:@"fullscreen-shrink"]) {
        // SpringBoard is about to shrink this fullscreen App to Mini. A keyboard
        // that stays up would remain bound to the fullscreen presentation's
        // layer host and never show again in the small window; collapse it now
        // so a later focus brings it back under the new presenter. No
        // externalization session is required; the bundle is exact.
        NSDictionary *command = MFKeyboardDismissalAcceptedCandidate(notification.userInfo,
            nil, bundleIdentifier, [NSDate date]);
        if (command == nil) return;
        NSString *requestedScene = command[@"sceneIdentifier"];
        NSUInteger endedWindowCount = 0, sceneCount = 0;
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            if (requestedScene.length > 0 &&
                ![MFKeyboardClientSceneIdentifier((UIWindowScene *)scene) isEqualToString:requestedScene]) continue;
            sceneCount += 1;
            for (UIWindow *window in ((UIWindowScene *)scene).windows) {
                if ([window endEditing:YES]) endedWindowCount += 1;
            }
        }
        NSLog(@"[MeiFlow] keyboard-client route=dismiss-shrink bundle=%@ scenes=%lu endedWindows=%lu exactTarget=1",
              bundleIdentifier, (unsigned long)sceneCount, (unsigned long)endedWindowCount);
        return;
    }
    NSString *targetScene =
        [state[@"sceneIdentifier"] isKindOfClass:NSString.class] ?
            state[@"sceneIdentifier"] : @"";
    if (![state[@"active"] boolValue] || bundleIdentifier.length == 0 ||
        targetScene.length == 0 ||
        ![state[@"bundleIdentifier"] isEqualToString:bundleIdentifier]) {
        return;
    }
    NSDictionary *command = MFKeyboardDismissalAcceptedCandidate(notification.userInfo,
        state, bundleIdentifier, [NSDate date]);
    if (command == nil) return;
    // Freeze the requested Scene; do not retarget while endEditing callbacks
    // or a queued state update change the current keyboard owner.
    targetScene = command[@"sceneIdentifier"];
    NSUInteger endedWindowCount = 0;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            ![MFKeyboardClientSceneIdentifier((UIWindowScene *)scene) isEqualToString:targetScene]) {
            continue;
        }
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (MFKeyboardDismissalAcceptedCandidate(command,
                    [MFKeyboardStateBridge latestExternalizationState],
                    bundleIdentifier, [NSDate date]) == nil) break;
            if ([window endEditing:YES]) {
                endedWindowCount += 1;
            }
        }
    }
    NSLog(@"[MeiFlow] keyboard-client route=dismiss bundle=%@ scene=%@ generation=%@ endedWindows=%lu exactTarget=1",
          bundleIdentifier, targetScene, state[@"generation"] ?: @0,
          (unsigned long)endedWindowCount);
}

@implementation MFKeyboardClientRuntime

+ (void)startForBundleIdentifier:(NSString *)bundleIdentifier {
    if (MFKeyboardClientStarted || bundleIdentifier.length == 0) {
        return;
    }
    MFKeyboardClientStarted = YES;
    [MFKeyboardStateBridge startClientForBundleIdentifier:bundleIdentifier];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    MFKeyboardClientForegroundObserver = [center
        addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(__unused NSNotification *notification) {
        [MFKeyboardStateBridge refreshClientState];
    }];
    MFKeyboardClientFrameChangeObserver = [center
        addObserverForName:UIKeyboardWillChangeFrameNotification
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *notification) {
        MFKeyboardClientRememberKeyboardNotification(notification);
    }];
    MFKeyboardClientDidChangeFrameObserver = [center
        addObserverForName:UIKeyboardDidChangeFrameNotification
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *notification) {
        MFKeyboardClientRememberKeyboardNotification(notification);
        MFKeyboardClientRoundKeyboardWindow();
    }];
    MFKeyboardClientDidShowObserver = [center
        addObserverForName:UIKeyboardDidShowNotification
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *notification) {
        MFKeyboardClientRememberKeyboardNotification(notification);
    }];
    MFKeyboardClientHideObserver = [center
        addObserverForName:UIKeyboardWillHideNotification
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *notification) {
        MFKeyboardClientRememberKeyboardNotification(notification);
    }];
    // B28 (444): a re-published active target needs the current keyboard frame
    // under its new generation even though UIKit posts nothing.
    MFKeyboardClientStateObserver = [center
        addObserverForName:MFKeyboardExternalizationStateDidChangeNotification
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *notification) {
        MFKeyboardClientRepublishLastFrameForState(notification.userInfo);
        MFKeyboardClientRoundKeyboardWindow();
    }];
    MFKeyboardClientDismissObserver = [center
        addObserverForName:MFKeyboardDismissalRequestedNotification
                    object:nil
                     queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *notification) {
        MFKeyboardClientHandleDismissal(notification);
    }];
}

+ (CGSize)keyboardScreenReferenceSizeUsingOriginal:(CGSize)original {
    BOOL active = MFKeyboardClientExternalizationActive();
    CGSize result = active && MFKeyboardClientPhysicalReferenceBoundsAvailable ?
        MFKeyboardClientPhysicalReferenceBounds.size : original;
    if (MFKeyboardClientScreenReferenceLogCount < 12) {
        MFKeyboardClientScreenReferenceLogCount += 1;
        NSLog(@"[MeiFlow] keyboard-client route=screen-reference active=%d physicalAvailable=%d callOriginal=%d result=%@ sample=%lu",
              active, MFKeyboardClientPhysicalReferenceBoundsAvailable,
              !(active && MFKeyboardClientPhysicalReferenceBoundsAvailable),
              NSStringFromCGSize(result),
              (unsigned long)MFKeyboardClientScreenReferenceLogCount);
    }
    return result;
}

+ (void)observeReferenceBoundsForScene:(UIWindowScene *)scene
                               original:(CGRect)original {
    UIScreen *screen = scene.screen ?: UIScreen.mainScreen;
    CGFloat nativeScale = screen.nativeScale;
    CGRect nativeBounds = screen.nativeBounds;
    if (nativeScale > 0.0 && !CGRectIsEmpty(nativeBounds)) {
        MFKeyboardClientPhysicalReferenceBounds = CGRectMake(
            nativeBounds.origin.x / nativeScale,
            nativeBounds.origin.y / nativeScale,
            nativeBounds.size.width / nativeScale,
            nativeBounds.size.height / nativeScale);
        MFKeyboardClientPhysicalReferenceBoundsAvailable = YES;
    }
    if (MFKeyboardClientSceneReferenceLogCount < 12) {
        MFKeyboardClientSceneReferenceLogCount += 1;
        NSLog(@"[MeiFlow] keyboard-client route=scene-reference original=%@ nativeBounds=%@ nativeScale=%.3f physicalAvailable=%d physical=%@ sample=%lu",
              NSStringFromCGRect(original), NSStringFromCGRect(nativeBounds),
              nativeScale, MFKeyboardClientPhysicalReferenceBoundsAvailable,
              NSStringFromCGRect(MFKeyboardClientPhysicalReferenceBounds),
              (unsigned long)MFKeyboardClientSceneReferenceLogCount);
    }
}

+ (CGFloat)intersectionHeightForRemoteKeyboards:(id)remoteKeyboards
                                     windowScene:(UIWindowScene *)windowScene
                                        original:(CGFloat)original {
    BOOL sceneMatched = MFKeyboardClientMatchesScene(windowScene);
    if (!sceneMatched) {
        BOOL suppress = MFKeyboardClientTargetsAnotherContext(windowScene);
        CGFloat result = suppress ? 0.0 : original;
        if (MFKeyboardClientIntersectionLogCount < 12) {
            MFKeyboardClientIntersectionLogCount += 1;
            NSLog(@"[MeiFlow] keyboard-client route=intersection-non-target suppressed=%d original=%.3f result=%.3f sample=%lu",
                  suppress, original, result,
                  (unsigned long)MFKeyboardClientIntersectionLogCount);
        }
        return result;
    }

    UIWindow *keyboardWindow = MFKeyboardClientObjectGetter(
        remoteKeyboards, @"keyboardWindow");
    if ([keyboardWindow isKindOfClass:UIWindow.class]) {
        MFKeyboardClientKeyboardWindow = keyboardWindow;
        MFKeyboardClientRoundInputHostViews(keyboardWindow);
    }
    if (UIInterfaceOrientationIsLandscape(windowScene.interfaceOrientation)) {
        return 0.0;
    }
    UIWindow *keyWindow = MFKeyboardClientObjectGetter(windowScene, @"keyWindow");
    if (!MFKeyboardClientPhysicalReferenceBoundsAvailable ||
        ![keyWindow isKindOfClass:UIWindow.class]) {
        return original;
    }
    CGFloat result = MAX(0.0, original +
        CGRectGetHeight(MFKeyboardClientPhysicalReferenceBounds) -
        CGRectGetHeight(keyWindow.frame));
    if (MFKeyboardClientIntersectionLogCount < 12) {
        MFKeyboardClientIntersectionLogCount += 1;
        NSLog(@"[MeiFlow] keyboard-client route=intersection-target original=%.3f keyWindow=%@ physical=%@ result=%.3f sample=%lu",
              original, NSStringFromCGRect(keyWindow.frame),
              NSStringFromCGRect(MFKeyboardClientPhysicalReferenceBounds),
              result, (unsigned long)MFKeyboardClientIntersectionLogCount);
    }
    return result;
}

@end
