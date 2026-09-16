#import "MFQuickReplyVisibleSurface.h"

UIViewController *MFQuickReplyCurrentVisibleController(void) {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) {
            continue;
        }
        UIWindow *candidateWindow = nil;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (!window.hidden && window.alpha > 0.01 &&
                window.windowLevel == UIWindowLevelNormal &&
                window.rootViewController != nil &&
                (candidateWindow == nil || window.isKeyWindow)) {
                candidateWindow = window;
            }
        }
        UIViewController *controller = candidateWindow.rootViewController;
        for (NSUInteger depth = 0; controller != nil && depth < 16;
             depth += 1) {
            UIViewController *next = controller.presentedViewController;
            if (next == nil &&
                [controller isKindOfClass:UINavigationController.class]) {
                next = ((UINavigationController *)controller)
                    .visibleViewController;
            }
            if (next == nil &&
                [controller isKindOfClass:UITabBarController.class]) {
                next = ((UITabBarController *)controller)
                    .selectedViewController;
            }
            if (next == nil || next == controller) {
                return controller;
            }
            controller = next;
        }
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
