#import "MFQuickReplyVisibleSurface.h"

UIViewController *MFQuickReplyCurrentVisibleController(void) {
    UIWindow *selectedWindow = nil;
    UIWindowScene *selectedScene = nil;
    BOOL ambiguousActiveScene = NO;
    NSUInteger activeKeyWindowCount = 0;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) {
            continue;
        }
        UIWindow *keyWindow = nil;
        UIWindow *fallbackWindow = nil;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.hidden || window.alpha <= 0.01 ||
                window.windowLevel != UIWindowLevelNormal ||
                window.rootViewController == nil) {
                continue;
            }
            fallbackWindow = fallbackWindow ?: window;
            if (window.isKeyWindow) {
                keyWindow = window;
                activeKeyWindowCount += 1;
            }
        }
        UIWindow *candidateWindow = keyWindow ?: fallbackWindow;
        if (candidateWindow == nil) {
            continue;
        }
        if (keyWindow != nil) {
            if (selectedWindow != nil && selectedScene != scene &&
                selectedWindow.isKeyWindow) {
                ambiguousActiveScene = YES;
            }
            if (selectedWindow == nil || !selectedWindow.isKeyWindow) {
                selectedWindow = candidateWindow;
                selectedScene = (UIWindowScene *)scene;
            }
        } else if (selectedWindow == nil) {
            selectedWindow = candidateWindow;
            selectedScene = (UIWindowScene *)scene;
        }
    }
    if (ambiguousActiveScene || activeKeyWindowCount > 1) {
        return nil;
    }
    UIViewController *controller = selectedWindow.rootViewController;
    for (NSUInteger depth = 0; controller != nil && depth < 16;
         depth += 1) {
        UIViewController *next = controller.presentedViewController;
        if (next == nil &&
            [controller isKindOfClass:UINavigationController.class]) {
            next = ((UINavigationController *)controller).visibleViewController;
        }
        if (next == nil &&
            [controller isKindOfClass:UITabBarController.class]) {
            next = ((UITabBarController *)controller).selectedViewController;
        }
        if (next == nil || next == controller) {
            return controller;
        }
        controller = next;
    }
    return nil;
}

BOOL MFQuickReplyControllerIsOnCurrentVisibleSurface(UIViewController *controller) {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return NO;
    UIViewController *visible = MFQuickReplyCurrentVisibleController();
    UIView *view = controller.viewIfLoaded;
    UIView *visibleView = visible.viewIfLoaded;
    UIWindow *window = view.window;
    if (view == nil || visibleView == nil || window == nil || window != visibleView.window ||
        window.hidden || window.alpha <= 0.01 || window.windowScene == nil ||
        window.windowScene.activationState != UISceneActivationStateForegroundActive) return NO;
    BOOL inVisibleSubtree = NO;
    UIView *ancestor = view;
    for (NSUInteger depth = 0; ancestor != nil && depth < 64; depth += 1) {
        if (ancestor.hidden || ancestor.alpha <= 0.01) return NO;
        if (ancestor == visibleView) inVisibleSubtree = YES;
        if (ancestor == window) return inVisibleSubtree;
        ancestor = ancestor.superview;
    }
    return NO;
}
