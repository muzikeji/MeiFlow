#import "MFQQRemoteNotificationRoutePassiveProbe.h"
#import "../Runtime/MFVerboseLogging.h"

#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdint.h>
#import <string.h>

#if __has_feature(ptrauth_calls)
#import <ptrauth.h>
#endif

#if __has_include(<substrate.h>)
#import <substrate.h>
#else
extern void MSHookMessageEx(Class _class, SEL message, IMP hook, IMP *old);
#endif

typedef void (*MFQQRemoteBasicIMP)(Class, SEL, id, uint64_t);
typedef void (*MFQQRemoteBodyIMP)(Class, SEL, id, uint64_t, id);
typedef void (*MFQQRemoteFullIMP)(Class, SEL, id, uint64_t, id, id);

static MFQQRemoteBasicIMP MFQQRemoteOriginalBasic;
static MFQQRemoteBodyIMP MFQQRemoteOriginalBody;
static MFQQRemoteFullIMP MFQQRemoteOriginalFull;

@interface MFQQRemoteNotificationRoutePassiveProbe ()
@property (nonatomic, assign) BOOL installAttempted;
@property (nonatomic, assign) BOOL basicRouteInstalled;
@property (nonatomic, assign) uint64_t sequence;
@property (nonatomic, copy, nullable) NSString *pendingCandidate;
@property (nonatomic, assign) uint64_t pendingSequence;
@property (nonatomic, strong, nullable) NSDate *pendingExpiration;
- (uint64_t)noteInvocation:(NSString *)candidate
                    target:(nullable id)target
                originType:(uint64_t)originType
                      body:(nullable id)body
                  userInfo:(nullable id)userInfo;
- (void)noteForwarded:(NSString *)candidate sequence:(uint64_t)sequence;
- (void)observeTimeoutForSequence:(uint64_t)sequence;
@end

static const void *MFQQRemoteNormalizedIMP(IMP implementation) {
#if __has_feature(ptrauth_calls)
    return ptrauth_strip((const void *)implementation,
                         ptrauth_key_function_pointer);
#else
    return (const void *)implementation;
#endif
}

static NSString *MFQQRemoteImplementationImage(IMP implementation) {
    const void *address = MFQQRemoteNormalizedIMP(implementation);
    Dl_info info = {0};
    if (address == NULL || dladdr(address, &info) == 0 ||
        info.dli_fname == NULL) {
        return @"";
    }
    NSString *imagePath = [NSString stringWithUTF8String:info.dli_fname];
    return imagePath.lastPathComponent ?: @"";
}

static Class MFQQRemoteDirectMethodOwner(Class candidateClass,
                                          SEL selector) {
    for (Class current = candidateClass;
         current != Nil;
         current = class_getSuperclass(current)) {
        unsigned int methodCount = 0;
        Method *methods = class_copyMethodList(current, &methodCount);
        BOOL found = NO;
        for (unsigned int index = 0; index < methodCount; index += 1) {
            if (method_getName(methods[index]) == selector) {
                found = YES;
                break;
            }
        }
        free(methods);
        if (found) {
            return current;
        }
    }
    return Nil;
}

static UIViewController *MFQQRemoteVisibleController(
    UIViewController *controller
) {
    UIViewController *current = controller;
    while (current != nil) {
        UIViewController *next = current.presentedViewController;
        if ([current isKindOfClass:UINavigationController.class]) {
            next = ((UINavigationController *)current).topViewController;
        } else if ([current isKindOfClass:UITabBarController.class]) {
            next = ((UITabBarController *)current).selectedViewController;
        }
        if (next == nil || next == current) {
            return current;
        }
        current = next;
    }
    return nil;
}

static UIViewController *MFQQRemoteCurrentTopController(void) {
    if (!NSThread.isMainThread) {
        return nil;
    }
    UIApplication *application = UIApplication.sharedApplication;
    UIWindow *selectedWindow = nil;
    for (UIScene *scene in application.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) {
            continue;
        }
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        for (UIWindow *window in windowScene.windows) {
            if (window.isKeyWindow) {
                selectedWindow = window;
                break;
            }
            if (selectedWindow == nil && !window.hidden &&
                window.alpha > 0.0) {
                selectedWindow = window;
            }
        }
        if (selectedWindow.isKeyWindow) {
            break;
        }
    }
    return MFQQRemoteVisibleController(selectedWindow.rootViewController);
}

static void MFQQRemoteHookBasic(Class receiver, SEL selector,
                                id target, uint64_t originType) {
    MFQQRemoteNotificationRoutePassiveProbe *probe =
        [MFQQRemoteNotificationRoutePassiveProbe sharedProbe];
    uint64_t sequence = [probe noteInvocation:@"c2c-basic"
                                           target:target
                                       originType:originType
                                             body:nil
                                         userInfo:nil];
    MFQQRemoteOriginalBasic(receiver, selector, target, originType);
    [probe noteForwarded:@"c2c-basic" sequence:sequence];
}

static void MFQQRemoteHookBody(Class receiver, SEL selector,
                               id target, uint64_t originType, id body) {
    MFQQRemoteNotificationRoutePassiveProbe *probe =
        [MFQQRemoteNotificationRoutePassiveProbe sharedProbe];
    uint64_t sequence = [probe noteInvocation:@"c2c-body"
                                           target:target
                                       originType:originType
                                             body:body
                                         userInfo:nil];
    MFQQRemoteOriginalBody(receiver, selector, target, originType, body);
    [probe noteForwarded:@"c2c-body" sequence:sequence];
}

static void MFQQRemoteHookFull(Class receiver, SEL selector,
                               id target, uint64_t originType,
                               id body, id userInfo) {
    MFQQRemoteNotificationRoutePassiveProbe *probe =
        [MFQQRemoteNotificationRoutePassiveProbe sharedProbe];
    uint64_t sequence = [probe noteInvocation:@"c2c-full"
                                           target:target
                                       originType:originType
                                             body:body
                                         userInfo:userInfo];
    MFQQRemoteOriginalFull(
        receiver, selector, target, originType, body, userInfo);
    [probe noteForwarded:@"c2c-full" sequence:sequence];
}

@implementation MFQQRemoteNotificationRoutePassiveProbe

+ (instancetype)sharedProbe {
    static MFQQRemoteNotificationRoutePassiveProbe *probe;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        probe = [MFQQRemoteNotificationRoutePassiveProbe new];
    });
    return probe;
}

- (void)installIfPossible {
    NSAssert(NSThread.isMainThread,
             @"QQ remote notification route hooks install on main.");
    if (self.installAttempted) {
        return;
    }
    Class routeClass = NSClassFromString(@"RemoteNotificationCommonUtil");
    Class routeMetaClass = object_getClass(routeClass);
    if (routeClass == Nil || routeMetaClass == Nil) {
        NSLog(@"[MeiFlow] qq-remote-notification-route-passive event=install-deferred owner=RemoteNotificationCommonUtil classAvailable=%d metaClassAvailable=%d installAttempted=0 observerOnly=1 versionRead=0 offsetGated=0 identityLogged=0 contentLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
              routeClass != Nil, routeMetaClass != Nil);
        return;
    }
    self.installAttempted = YES;

    struct {
        __unsafe_unretained NSString *selectorName;
        __unsafe_unretained NSString *types;
        unsigned int arguments;
        IMP hook;
        IMP *original;
    } descriptors[] = {
        {@"jumpToAIOVC:originType:", @"v32@0:8@16Q24", 4,
         (IMP)MFQQRemoteHookBasic, (IMP *)&MFQQRemoteOriginalBasic},
        {@"jumpToAIOVC:originType:bodyContent:",
         @"v40@0:8@16Q24@32", 5,
         (IMP)MFQQRemoteHookBody, (IMP *)&MFQQRemoteOriginalBody},
        {@"jumpToAIOVC:originType:bodyContent:userInfo:",
         @"v48@0:8@16Q24@32@40", 6,
         (IMP)MFQQRemoteHookFull, (IMP *)&MFQQRemoteOriginalFull},
    };

    // The basic route is production: MFObservedQQCommonUtilRouteContract
    // requires its hook before a C2C activation calls through it. The body
    // and full routes are evidence only, installed with verbose diagnostics
    // (431; App relaunch to change).
    NSUInteger expectedCount = MFVerboseLoggingEnabled() ? 3 : 1;
    NSUInteger admittedCount = 0;
    NSUInteger installedCount = 0;
    for (NSUInteger index = 0;
         index < expectedCount;
         index += 1) {
        SEL selector = NSSelectorFromString(descriptors[index].selectorName);
        Method method = routeMetaClass == Nil ? NULL :
            class_getInstanceMethod(routeMetaClass, selector);
        const char *types = method == NULL ? NULL :
            method_getTypeEncoding(method);
        IMP implementation = method == NULL ? NULL :
            method_getImplementation(method);
        BOOL admitted = routeMetaClass != Nil && method != NULL &&
            types != NULL && strcmp(types, descriptors[index].types.UTF8String) == 0 &&
            method_getNumberOfArguments(method) == descriptors[index].arguments &&
            MFQQRemoteDirectMethodOwner(routeMetaClass, selector) ==
                routeMetaClass &&
            [MFQQRemoteImplementationImage(implementation)
                isEqualToString:@"QQ"];
        if (!admitted) {
            continue;
        }
        admittedCount += 1;
        *descriptors[index].original = implementation;
        IMP returnedOriginal = NULL;
        MSHookMessageEx(routeMetaClass, selector, descriptors[index].hook,
                        &returnedOriginal);
        if (returnedOriginal != NULL) {
            *descriptors[index].original = returnedOriginal;
        }
        Method installedMethod = class_getInstanceMethod(
            routeMetaClass, selector);
        IMP installedImplementation = installedMethod == NULL ? NULL :
            method_getImplementation(installedMethod);
        if (installedImplementation == descriptors[index].hook &&
            *descriptors[index].original != NULL) {
            installedCount += 1;
            if (index == 0) {
                self.basicRouteInstalled = YES;
            }
        }
    }
    NSLog(@"[MeiFlow] qq-remote-notification-route-passive event=installed owner=RemoteNotificationCommonUtil admitted=%lu installed=%lu expected=%lu main=%d observerOnly=1 versionRead=0 offsetGated=0 identityLogged=0 contentLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
          (unsigned long)admittedCount,
          (unsigned long)installedCount,
          (unsigned long)expectedCount,
          NSThread.isMainThread);
}

- (BOOL)isBasicRouteInstalled {
    return NSThread.isMainThread && self.basicRouteInstalled;
}

- (uint64_t)noteInvocation:(NSString *)candidate
                    target:(id)target
                originType:(uint64_t)originType
                      body:(id)body
                  userInfo:(id)userInfo {
    // Sequence 0: nothing recorded, nothing to settle (431).
    if (!MFVerboseLoggingEnabled()) {
        return 0;
    }
    UIViewController *beforeTop = MFQQRemoteCurrentTopController();
    uint64_t sequence = 0;
    @synchronized (self) {
        self.sequence += 1;
        sequence = self.sequence;
        self.pendingCandidate = candidate;
        self.pendingSequence = sequence;
        self.pendingExpiration = [NSDate dateWithTimeIntervalSinceNow:6.0];
    }
    NSLog(@"[MeiFlow] qq-remote-notification-route-passive event=invoked candidate=%@ sequence=%llu targetPresent=%d targetClass=%@ originType=%llu bodyPresent=%d bodyClass=%@ userInfoPresent=%d userInfoClass=%@ beforeTopClass=%@ beforeNavigationDepth=%lu main=%d observerOnly=1 systemNotificationRoute=1 versionRead=0 offsetGated=0 identityLogged=0 contentLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
          candidate,
          (unsigned long long)sequence,
          target != nil,
          target == nil ? @"" : NSStringFromClass([target class]),
          (unsigned long long)originType,
          body != nil,
          body == nil ? @"" : NSStringFromClass([body class]),
          userInfo != nil,
          userInfo == nil ? @"" : NSStringFromClass([userInfo class]),
          beforeTop == nil ? @"" : NSStringFromClass(beforeTop.class),
          (unsigned long)beforeTop.navigationController.viewControllers.count,
          NSThread.isMainThread);

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(6.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf observeTimeoutForSequence:sequence];
    });
    return sequence;
}

- (void)noteForwarded:(NSString *)candidate sequence:(uint64_t)sequence {
    if (sequence == 0) {
        return;
    }
    NSLog(@"[MeiFlow] qq-remote-notification-route-passive event=forwarded candidate=%@ sequence=%llu originalForwarded=1 observerOnly=1 versionRead=0 offsetGated=0 identityLogged=0 contentLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
          candidate, (unsigned long long)sequence);
}

- (void)observeTimeoutForSequence:(uint64_t)sequence {
    NSString *candidate = nil;
    @synchronized (self) {
        if (self.pendingSequence != sequence ||
            self.pendingCandidate.length == 0) {
            return;
        }
        candidate = self.pendingCandidate;
        self.pendingCandidate = nil;
        self.pendingExpiration = nil;
    }
    NSLog(@"[MeiFlow] qq-remote-notification-route-passive event=timeout candidate=%@ sequence=%llu settled=0 observerOnly=1 versionRead=0 offsetGated=0 identityLogged=0 contentLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
          candidate, (unsigned long long)sequence);
}

- (void)observeViewControllerDidAppear:(UIViewController *)controller {
    if (controller == nil || !MFVerboseLoggingEnabled()) {
        return;
    }
    NSString *controllerClass = NSStringFromClass(controller.class);
    BOOL c2cClassMatches =
        [controllerClass isEqualToString:@"C2CAIOChatViewController"] ||
        [controllerClass hasSuffix:@".C2CAIOChatViewController"];
    BOOL groupClassMatches =
        [controllerClass isEqualToString:@"GroupAIOChatViewController"] ||
        [controllerClass hasSuffix:@".GroupAIOChatViewController"];
    if (!c2cClassMatches && !groupClassMatches) {
        return;
    }

    NSString *candidate = nil;
    uint64_t sequence = 0;
    @synchronized (self) {
        if (self.pendingCandidate.length == 0 ||
            [self.pendingExpiration timeIntervalSinceNow] <= 0.0) {
            return;
        }
        candidate = self.pendingCandidate;
        sequence = self.pendingSequence;
        self.pendingCandidate = nil;
        self.pendingExpiration = nil;
    }
    UINavigationController *navigation = controller.navigationController;
    BOOL viewInWindow = controller.viewIfLoaded.window != nil;
    BOOL topMatches = navigation.topViewController == controller;
    NSLog(@"[MeiFlow] qq-remote-notification-route-passive event=settled candidate=%@ sequence=%llu settled=%d controllerClass=%@ topMatches=%d navigationDepth=%lu viewInWindow=%d observerOnly=1 versionRead=0 offsetGated=0 identityLogged=0 contentLogged=0 selectorInvokedByProbe=0 navigationMutated=0",
          candidate,
          (unsigned long long)sequence,
          viewInWindow && topMatches,
          controllerClass,
          topMatches,
          (unsigned long)navigation.viewControllers.count,
          viewInWindow);
}

@end
