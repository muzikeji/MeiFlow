#import "MFGlobalDockActivationCoordinator.h"

#import <UIKit/UIKit.h>

@interface MFGlobalDockActivationCoordinator ()
@property (nonatomic, assign) BOOL requestInFlight;
@property (nonatomic, assign) uint64_t requestSequence;
@end

static BOOL MFGlobalDockContainsController(UIViewController *root,
                                           UIViewController *target) {
    if (root == nil || target == nil) {
        return NO;
    }
    NSMutableArray<UIViewController *> *queue =
        [NSMutableArray arrayWithObject:root];
    NSHashTable<UIViewController *> *visited = [NSHashTable
        hashTableWithOptions:NSHashTableObjectPointerPersonality];
    for (NSUInteger index = 0; index < queue.count && index < 64;
         index += 1) {
        UIViewController *controller = queue[index];
        if (controller == target) {
            return YES;
        }
        if ([visited containsObject:controller]) {
            continue;
        }
        [visited addObject:controller];
        for (UIViewController *child in controller.childViewControllers) {
            if (child != nil && queue.count < 64) {
                [queue addObject:child];
            }
        }
    }
    return NO;
}

static UIWindow *MFGlobalDockForegroundWindow(UITabBarController *tab) {
    UIWindow *tabWindow = tab.viewIfLoaded.window;
    if (tabWindow != nil && tabWindow.windowScene != nil) {
        return tabWindow;
    }
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            scene.activationState != UISceneActivationStateForegroundActive) {
            continue;
        }
        UIWindow *candidate = nil;
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if (window.hidden || window.alpha <= 0.01 ||
                window.windowLevel != UIWindowLevelNormal) {
                continue;
            }
            if (candidate == nil || window.isKeyWindow) {
                candidate = window;
            }
            if (MFGlobalDockContainsController(
                    window.rootViewController, tab)) {
                return window;
            }
        }
        if (candidate != nil) {
            return candidate;
        }
    }
    return nil;
}

static UIViewController *MFGlobalDockTargetTabChild(
    UITabBarController *tab,
    UINavigationController *navigation
) {
    for (UIViewController *child in tab.viewControllers ?: @[]) {
        if (MFGlobalDockContainsController(child, navigation)) {
            return child;
        }
    }
    return nil;
}

static UIViewController *MFGlobalDockPresentedController(
    UIViewController *root,
    UIWindow *window,
    UIViewController **presenterOut
) {
    if (presenterOut != NULL) {
        *presenterOut = nil;
    }
    if (root == nil || window == nil) {
        return nil;
    }
    NSMutableArray<UIViewController *> *queue =
        [NSMutableArray arrayWithObject:root];
    NSHashTable<UIViewController *> *visited = [NSHashTable
        hashTableWithOptions:NSHashTableObjectPointerPersonality];
    UIViewController *matchedPresenter = nil;
    UIViewController *matchedPresented = nil;
    for (NSUInteger index = 0; index < queue.count && index < 64;
         index += 1) {
        UIViewController *controller = queue[index];
        if ([visited containsObject:controller]) {
            continue;
        }
        [visited addObject:controller];
        UIViewController *presented = controller.presentedViewController;
        if (presented != nil && presented.viewIfLoaded.window == window) {
            if (matchedPresented == nil) {
                matchedPresenter = controller;
                matchedPresented = presented;
            }
        }
        for (UIViewController *child in controller.childViewControllers) {
            if (child != nil && queue.count < 64) {
                [queue addObject:child];
            }
        }
    }
    if (presenterOut != NULL) {
        *presenterOut = matchedPresenter;
    }
    return matchedPresented;
}

static BOOL MFGlobalDockIsAppOwnedController(UIViewController *controller) {
    if (controller == nil) {
        return NO;
    }
    NSBundle *owner = [NSBundle bundleForClass:controller.class];
    NSString *ownerIdentifier = owner.bundleIdentifier ?: @"";
    NSString *appIdentifier = NSBundle.mainBundle.bundleIdentifier ?: @"";
    NSString *ownerPath = owner.bundlePath.stringByStandardizingPath ?: @"";
    NSString *appPath = NSBundle.mainBundle.bundlePath
        .stringByStandardizingPath ?: @"";
    return owner == NSBundle.mainBundle ||
        (ownerIdentifier.length > 0 &&
         [ownerIdentifier isEqualToString:appIdentifier]) ||
        (appPath.length > 0 &&
         [ownerPath hasPrefix:[appPath stringByAppendingString:@"/"]]);
}

@implementation MFGlobalDockActivationCoordinator

+ (instancetype)sharedCoordinator {
    static MFGlobalDockActivationCoordinator *coordinator;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ coordinator = [self new]; });
    return coordinator;
}

- (BOOL)isNavigationSurfaceReady:(id)navigationController {
    if (!NSThread.isMainThread ||
        ![navigationController isKindOfClass:UINavigationController.class]) {
        return NO;
    }
    UINavigationController *navigation = navigationController;
    UITabBarController *tab = navigation.tabBarController;
    UIViewController *targetChild = MFGlobalDockTargetTabChild(tab, navigation);
    UIWindow *window = MFGlobalDockForegroundWindow(tab);
    UIViewController *presented = MFGlobalDockPresentedController(
        window.rootViewController, window, NULL);
    return tab != nil && targetChild != nil &&
        tab.selectedViewController == targetChild &&
        navigation.viewIfLoaded.window == window &&
        window.windowScene != nil && presented == nil;
}

- (void)prepareNavigationSurface:(id)navigationController
                       completion:(MFGlobalDockSurfaceCompletion)completion {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf prepareNavigationSurface:navigationController
                                     completion:completion];
        });
        return;
    }
    if (![navigationController isKindOfClass:UINavigationController.class] ||
        completion == nil) {
        if (completion != nil) {
            completion(NO, @"invalid-navigation");
        }
        return;
    }
    if (self.requestInFlight) {
        completion(NO, @"surface-request-in-flight");
        return;
    }
    UINavigationController *navigation = navigationController;
    UITabBarController *tab = navigation.tabBarController;
    UIViewController *targetChild = MFGlobalDockTargetTabChild(tab, navigation);
    UIWindow *window = MFGlobalDockForegroundWindow(tab);
    if (tab == nil || targetChild == nil || window == nil ||
        window.windowScene == nil || !MFGlobalDockContainsController(
            window.rootViewController, tab)) {
        completion(NO, @"surface-contract");
        return;
    }
    self.requestInFlight = YES;
    uint64_t sequence = ++self.requestSequence;
    UIViewController *presenter = nil;
    UIViewController *presented = MFGlobalDockPresentedController(
        window.rootViewController, window, &presenter);
    BOOL modalPresent = presented != nil;
    BOOL modalAppOwned = !modalPresent ||
        MFGlobalDockIsAppOwnedController(presented);
    BOOL tabSwitchNeeded = tab.selectedViewController != targetChild;
    NSLog(@"[MeiFlow] global-dock-activation event=prepare sequence=%llu platformBundle=%@ targetTabPresent=1 targetChildPresent=1 tabSwitchNeeded=%d modalPresent=%d modalClass=%@ modalAppOwned=%d sameWindow=1 behaviorMutated=0 identityLogged=0 contentCaptured=0",
          (unsigned long long)sequence,
          NSBundle.mainBundle.bundleIdentifier ?: @"",
          tabSwitchNeeded,
          modalPresent,
          presented == nil ? @"" : NSStringFromClass(presented.class),
          modalAppOwned);
    if (!modalAppOwned) {
        self.requestInFlight = NO;
        completion(NO, @"unsafe-modal");
        return;
    }
    __weak typeof(self) weakSelf = self;
    void (^reveal)(void) = ^{
        typeof(self) strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf.requestSequence != sequence) {
            return;
        }
        if (tab.selectedViewController != targetChild) {
            tab.selectedViewController = targetChild;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) settledSelf = weakSelf;
            BOOL ready = settledSelf != nil &&
                settledSelf.requestSequence == sequence &&
                tab.selectedViewController == targetChild &&
                navigation.viewIfLoaded.window == window &&
                tab.viewIfLoaded.window == window &&
                window.windowScene != nil;
            if (settledSelf != nil &&
                settledSelf.requestSequence == sequence) {
                settledSelf.requestInFlight = NO;
            }
            NSLog(@"[MeiFlow] global-dock-activation event=surface-settled sequence=%llu tabSwitched=%d modalDismissed=%d ready=%d navigationWindowPresent=%d sameWindow=%d identityLogged=0 contentCaptured=0",
                  (unsigned long long)sequence,
                  tabSwitchNeeded,
                  modalPresent,
                  ready,
                  navigation.viewIfLoaded.window != nil,
                  navigation.viewIfLoaded.window == window);
            completion(ready, ready ? @"ready" : @"surface-not-ready");
        });
    };
    if (modalPresent) {
        [presenter dismissViewControllerAnimated:NO completion:reveal];
    } else {
        reveal();
    }
}

@end
