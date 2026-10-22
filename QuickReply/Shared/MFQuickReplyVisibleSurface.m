#import "MFQuickReplyVisibleSurface.h"
#import "../../Runtime/MFSceneHostSelection.h"

UIViewController *MFQuickReplyCurrentVisibleController(void) {
    MFSceneHostSelectionResult selection = MFSceneHostSelection();
    UIWindow *selectedWindow = selection.ambiguous ? nil : selection.window;
    if (selectedWindow == nil) {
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

BOOL MFQuickReplyControllerIsSettledOnScreen(UIViewController *controller) {
    if (controller == nil ||
        UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return NO;
    UIView *view = controller.viewIfLoaded;
    UIWindow *window = view.window;
    if (view == nil || window == nil || window.hidden || window.alpha <= 0.01 ||
        window.windowScene == nil ||
        window.windowScene.activationState != UISceneActivationStateForegroundActive) return NO;
    UIView *ancestor = view;
    for (NSUInteger depth = 0; ancestor != nil && ancestor != window; depth += 1) {
        if (depth >= 64 || ancestor.hidden || ancestor.alpha <= 0.01) return NO;
        ancestor = ancestor.superview;
    }
    if (ancestor != window) return NO;
    UINavigationController *navigation = controller.navigationController;
    if (navigation == nil) return NO;
    UIViewController *top = navigation.topViewController;
    BOOL insideTop = NO;
    UIViewController *node = controller;
    for (NSUInteger depth = 0; node != nil && depth < 16; depth += 1) {
        if (node == top) {
            insideTop = YES;
            break;
        }
        node = node.parentViewController;
    }
    return insideTop && navigation.presentedViewController == nil;
}
