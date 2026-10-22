#import "MFGlobalDockActivationCoordinator.h"
#import "../../Runtime/MFVerboseLogging.h"

#import "MFGlobalDockActivationPolicy.h"

#import <UIKit/UIKit.h>

@interface MFGlobalDockActivationCoordinator ()
@property (nonatomic, assign) BOOL requestInFlight;
@property (nonatomic, assign) uint64_t requestSequence;
@property (nonatomic, weak, nullable) UITabBarController *returnTab;
@property (nonatomic, weak, nullable) UIViewController *returnOriginChild;
@property (nonatomic, weak, nullable) UIViewController *returnTargetChild;
@property (nonatomic, weak, nullable)
    UINavigationController *returnNavigation;
@property (nonatomic, weak, nullable) UIWindow *returnWindow;
@property (nonatomic, weak, nullable) UIWindowScene *returnScene;
@property (nonatomic, assign) BOOL returnAwaitingCommit;
@property (nonatomic, assign) BOOL returnActivationInFlight;
@property (nonatomic, assign) uint64_t returnSequence;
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

- (void)clearReturnContext {
    self.returnTab = nil;
    self.returnOriginChild = nil;
    self.returnTargetChild = nil;
    self.returnNavigation = nil;
    self.returnWindow = nil;
    self.returnScene = nil;
    self.returnAwaitingCommit = NO;
    self.returnActivationInFlight = NO;
}

- (void)captureReturnContextForTab:(UITabBarController *)tab
                       originChild:(UIViewController *)originChild
                        targetChild:(UIViewController *)targetChild
                        navigation:(UINavigationController *)navigation
                            window:(UIWindow *)window {
    if (tab == nil || originChild == nil || targetChild == nil ||
        originChild == targetChild || navigation == nil || window == nil ||
        window.windowScene == nil ||
        ![tab.viewControllers containsObject:originChild] ||
        ![tab.viewControllers containsObject:targetChild]) {
        return;
    }
    [self clearReturnContext];
    self.returnSequence += 1;
    self.returnTab = tab;
    self.returnOriginChild = originChild;
    self.returnTargetChild = targetChild;
    self.returnNavigation = navigation;
    self.returnWindow = window;
    self.returnScene = window.windowScene;
    self.returnAwaitingCommit = YES;
    MFVerboseLog(@"[MeiFlow] global-dock-activation event=return-origin-captured sequence=%llu originPresent=1 targetPresent=1 sameChild=0 sameWindow=1 sameScene=1 awaitingCommit=1 identityLogged=0 contentCaptured=0",
          (unsigned long long)self.returnSequence);
}

- (BOOL)restoreCapturedOriginAndClearWithEvent:(NSString *)event {
    UITabBarController *tab = self.returnTab;
    UIViewController *originChild = self.returnOriginChild;
    UIViewController *targetChild = self.returnTargetChild;
    UIWindow *window = self.returnWindow;
    UIWindowScene *scene = self.returnScene;
    BOOL contract = tab != nil && originChild != nil &&
        targetChild != nil && window != nil && scene != nil &&
        [tab.viewControllers containsObject:originChild] &&
        [tab.viewControllers containsObject:targetChild] &&
        tab.selectedViewController == targetChild &&
        tab.viewIfLoaded.window == window &&
        window.windowScene == scene;
    if (contract) {
        [UIView performWithoutAnimation:^{
            tab.selectedViewController = originChild;
            [tab.view layoutIfNeeded];
        }];
    }
    BOOL restored = contract && tab.selectedViewController == originChild;
    NSLog(@"[MeiFlow] global-dock-activation event=%@ sequence=%llu contract=%d restored=%d originPresent=%d targetPresent=%d sameWindow=%d sameScene=%d identityLogged=0 contentCaptured=0",
          event ?: @"return-origin-cleared",
          (unsigned long long)self.returnSequence,
          contract,
          restored,
          originChild != nil,
          targetChild != nil,
          tab.viewIfLoaded.window == window,
          window.windowScene == scene);
    [self clearReturnContext];
    return restored;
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

- (BOOL)prepareNativeRouteContextForSurface:(id)navigationController {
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
    BOOL tabPresent = tab != nil;
    BOOL targetChildPresent = targetChild != nil;
    BOOL selectedChildPresent = tab.selectedViewController != nil;
    BOOL foregroundWindowPresent = window != nil;
    BOOL scenePresent = window.windowScene != nil;
    BOOL foregroundSceneActive = scenePresent &&
        window.windowScene.activationState ==
            UISceneActivationStateForegroundActive;
    BOOL tabWindowMatches = foregroundWindowPresent &&
        tab.viewIfLoaded.window == window;
    BOOL navigationWindowPresent =
        navigation.viewIfLoaded.window != nil;
    BOOL navigationWindowMatches = foregroundWindowPresent &&
        navigation.viewIfLoaded.window == window;
    BOOL rootContainsTab = foregroundWindowPresent &&
        MFGlobalDockContainsController(window.rootViewController, tab);
    BOOL targetSelected = selectedChildPresent &&
        tab.selectedViewController == targetChild;
    BOOL surfaceContractReady =
        MFGlobalDockNativeRouteSurfaceContractReady(
            tabPresent,
            targetChildPresent,
            selectedChildPresent,
            foregroundWindowPresent,
            foregroundSceneActive,
            tabWindowMatches,
            navigationWindowPresent,
            navigationWindowMatches,
            rootContainsTab,
            targetSelected);
    MFGlobalDockNativeRoutePreparation decision =
        MFGlobalDockNativeRoutePreparationMake(
            surfaceContractReady, targetSelected, presented != nil);
    if (decision.capture_origin) {
        [self captureReturnContextForTab:tab
                            originChild:tab.selectedViewController
                             targetChild:targetChild
                             navigation:navigation
                                 window:window];
    }
    BOOL originCaptured = !decision.capture_origin ||
        (self.returnTab == tab &&
         self.returnOriginChild == tab.selectedViewController &&
         self.returnTargetChild == targetChild &&
         self.returnNavigation == navigation &&
         self.returnWindow == window &&
         self.returnScene == window.windowScene &&
         self.returnAwaitingCommit);
    BOOL ready = decision.route_ready && originCaptured;
    MFVerboseLog(@"[MeiFlow] global-dock-activation event=native-route-context-prepared sequence=%llu tabPresent=%d targetChildPresent=%d selectedChildPresent=%d foregroundWindowPresent=%d scenePresent=%d foregroundSceneActive=%d tabWindowMatches=%d navigationWindowPresent=%d navigationWindowMatches=%d rootContainsTab=%d surfaceContractReady=%d targetSelected=%d modalPresent=%d originCaptureRequested=%d originCaptured=%d ready=%d behaviorMutated=%d identityLogged=0 contentCaptured=0",
          (unsigned long long)self.returnSequence,
          tabPresent,
          targetChildPresent,
          selectedChildPresent,
          foregroundWindowPresent,
          scenePresent,
          foregroundSceneActive,
          tabWindowMatches,
          navigationWindowPresent,
          navigationWindowMatches,
          rootContainsTab,
          surfaceContractReady,
          targetSelected,
          presented != nil,
          decision.capture_origin,
          originCaptured,
          ready,
          decision.mutate_selected_tab);
    return ready;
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
    MFVerboseLog(@"[MeiFlow] global-dock-activation event=prepare sequence=%llu platformBundle=%@ targetTabPresent=1 targetChildPresent=1 tabSwitchNeeded=%d modalPresent=%d modalClass=%@ modalAppOwned=%d sameWindow=1 behaviorMutated=0 identityLogged=0 contentCaptured=0",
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
    if (tabSwitchNeeded) {
        [self captureReturnContextForTab:tab
                            originChild:tab.selectedViewController
                             targetChild:targetChild
                             navigation:navigation
                                 window:window];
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
                if (!ready && settledSelf.returnAwaitingCommit &&
                    settledSelf.returnNavigation == navigation) {
                    [settledSelf
                        restoreCapturedOriginAndClearWithEvent:
                            @"return-origin-prepare-rollback"];
                }
            }
            MFVerboseLog(@"[MeiFlow] global-dock-activation event=surface-settled sequence=%llu tabSwitched=%d modalDismissed=%d ready=%d navigationWindowPresent=%d sameWindow=%d identityLogged=0 contentCaptured=0",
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

- (void)beginNavigationActivationForSurface:(id)navigationController {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf beginNavigationActivationForSurface:
                navigationController];
        });
        return;
    }
    if (self.returnNavigation != navigationController ||
        self.returnTab == nil) {
        return;
    }
    self.returnActivationInFlight = YES;
    MFVerboseLog(@"[MeiFlow] global-dock-activation event=return-activation-began sequence=%llu awaitingCommit=%d originPreserved=1 identityLogged=0 contentCaptured=0",
          (unsigned long long)self.returnSequence,
          self.returnAwaitingCommit);
}

- (void)completeNavigationActivationForSurface:(id)navigationController
                                       accepted:(BOOL)accepted {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf completeNavigationActivationForSurface:
                navigationController accepted:accepted];
        });
        return;
    }
    if (self.returnNavigation != navigationController ||
        self.returnTab == nil) {
        return;
    }
    self.returnActivationInFlight = NO;
    if (self.returnAwaitingCommit) {
        if (accepted) {
            self.returnAwaitingCommit = NO;
            NSLog(@"[MeiFlow] global-dock-activation event=return-origin-committed sequence=%llu accepted=1 originPreserved=1 identityLogged=0 contentCaptured=0",
                  (unsigned long long)self.returnSequence);
        } else {
            [self restoreCapturedOriginAndClearWithEvent:
                @"return-origin-route-rollback"];
        }
        return;
    }
    NSLog(@"[MeiFlow] global-dock-activation event=return-activation-completed sequence=%llu accepted=%d originPreserved=1 identityLogged=0 contentCaptured=0",
          (unsigned long long)self.returnSequence,
          accepted);
    if (!accepted) {
        [self restoreOriginIfNavigationReturnedToRoot:navigationController];
    }
}

- (BOOL)restoreOriginIfNavigation:(id)navigationController
             rootObservationEvent:(NSString *)rootObservationEvent
                 restorationEvent:(NSString *)restorationEvent {
    if (!NSThread.isMainThread ||
        ![navigationController isKindOfClass:UINavigationController.class]) {
        return NO;
    }
    UINavigationController *navigation = navigationController;
    BOOL contextReady = self.returnNavigation == navigation &&
        self.returnTab != nil;
    if (!contextReady) {
        return NO;
    }
    UITabBarController *tab = self.returnTab;
    UIViewController *targetChild = self.returnTargetChild;
    UIWindow *window = self.returnWindow;
    UIWindowScene *scene = self.returnScene;
    NSArray<UIViewController *> *stack = navigation.viewControllers;
    BOOL exactRoot = stack.count == 1 && stack.firstObject != nil &&
        stack.firstObject == navigation.topViewController;
    BOOL targetSelected = tab.selectedViewController == targetChild;
    BOOL sameWindow = navigation.viewIfLoaded.window == window &&
        tab.viewIfLoaded.window == window;
    BOOL sameScene = window.windowScene == scene;
    BOOL restoreAdmitted = MFGlobalDockReturnRestoreAdmitted(
        contextReady,
        self.returnAwaitingCommit,
        self.returnActivationInFlight,
        exactRoot,
        targetSelected,
        sameWindow,
        sameScene);
    NSLog(@"[MeiFlow] global-dock-activation event=%@ sequence=%llu exactRoot=%d activationInFlight=%d awaitingCommit=%d targetSelected=%d sameWindow=%d sameScene=%d restoreAdmitted=%d identityLogged=0 contentCaptured=0",
          rootObservationEvent ?: @"return-root-observed",
          (unsigned long long)self.returnSequence,
          exactRoot,
          self.returnActivationInFlight,
          self.returnAwaitingCommit,
          targetSelected,
          sameWindow,
          sameScene,
          restoreAdmitted);
    if (!restoreAdmitted) {
        return NO;
    }
    return [self restoreCapturedOriginAndClearWithEvent:
        restorationEvent];
}

- (BOOL)restoreOriginIfNavigationWillRevealRoot:
        (id)navigationController {
    return [self restoreOriginIfNavigation:navigationController
                      rootObservationEvent:
                          @"return-root-will-appear-observed"
                          restorationEvent:
                          @"return-origin-restored-before-list-appear"];
}

- (BOOL)restoreOriginIfNavigationReturnedToRoot:
        (id)navigationController {
    return [self restoreOriginIfNavigation:navigationController
                      rootObservationEvent:@"return-root-observed"
                          restorationEvent:@"return-origin-restored"];
}

@end
