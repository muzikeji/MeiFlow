#import "MFSmallWindowPresentationMetrics.h"
#include <stdatomic.h>
#import "../../Runtime/MFConstants.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowInterfaceOrientation.h"

#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <math.h>
#include <string.h>

static CFStringRef const MFSmallWindowEnvironmentPreferencesDomain =
    CFSTR(MF_PREFERENCES_DOMAIN);

NSNotificationName const MFSystemAppSwitcherActiveStateDidChangeNotification =
    @"MFSystemAppSwitcherActiveStateDidChangeNotification";
NSNotificationName const
    MFSystemMainTransitionPrepareDidObserveNotification =
        @"MFSystemMainTransitionPrepareDidObserveNotification";

static BOOL MFSystemAppSwitcherObserverInstalled = NO;
static BOOL MFSystemAppSwitcherStateResolved = NO;
static BOOL MFSystemAppSwitcherActive = NO;
static NSUInteger MFSystemAppSwitcherClassifiedTransitionCount = 0;
static NSString *MFSystemAppSwitcherObserverMethodTypes = @"";
static NSString *MFSystemAppSwitcherStateRoute =
    @"transition-observer-not-installed";
static NSString *MFSystemAppSwitcherTransitionIdentifier = @"";
static NSString *MFSystemAppSwitcherTargetMode = @"";
static BOOL MFSystemOverlayLockStateObserved = NO;
static BOOL MFSystemOverlayLastUnlocked = NO;
static NSTimeInterval MFSystemOverlayUnlockGraceDeadlineUptime = 0.0;
static NSTimeInterval const MFSystemOverlayUnlockGraceSeconds = 3.0;

CGFloat MFSmallWindowStablePresentationBaseWindowLevel(void) {
    // The target display contract places fullscreen App content at level 1
    // and the floating Dock at level 25. Keep every persistent MeiFlow shell
    // in one narrow tier immediately above that Dock. CoverSheet, Control
    // Center and LockScreen remain protected by the system-overlay gate;
    // AppSwitcher remains protected by its semantic visual gate.
    return 25.01;
}

static NSDictionary<NSString *, id> *MFSystemAppSwitcherStateDetails(void) {
    return @{
        @"observerInstalled": @(MFSystemAppSwitcherObserverInstalled),
        @"observerMethodTypes":
            MFSystemAppSwitcherObserverMethodTypes ?: @"",
        @"resolved": @(MFSystemAppSwitcherStateResolved),
        @"active": @(MFSystemAppSwitcherActive),
        @"route": MFSystemAppSwitcherStateRoute ?: @"",
        @"transitionIdentifier":
            MFSystemAppSwitcherTransitionIdentifier ?: @"",
        @"targetEnvironmentMode": MFSystemAppSwitcherTargetMode ?: @"",
        @"classifiedTransitionCount":
            @(MFSystemAppSwitcherClassifiedTransitionCount),
        @"mainThread": @(NSThread.isMainThread)
    };
}

static void MFSystemAppSwitcherPublishState(BOOL active,
                                            BOOL resolved,
                                            NSString *route,
                                            NSString *transitionIdentifier,
                                            NSString *targetMode) {
    NSCAssert(NSThread.isMainThread,
              @"AppSwitcher authority must publish on the main thread.");
    BOOL changed = MFSystemAppSwitcherActive != active ||
        MFSystemAppSwitcherStateResolved != resolved;
    MFSystemAppSwitcherActive = active;
    MFSystemAppSwitcherStateResolved = resolved;
    MFSystemAppSwitcherStateRoute = [route copy] ?: @"";
    MFSystemAppSwitcherTransitionIdentifier =
        [transitionIdentifier copy] ?: @"";
    MFSystemAppSwitcherTargetMode = [targetMode copy] ?: @"";
    NSDictionary<NSString *, id> *state = MFSystemAppSwitcherStateDetails();
    NSLog(@"[MeiFlow] app-switcher-authority stage=state-published "
          "changed=%d details=%@", changed, state);
    if (changed) {
        [NSNotificationCenter.defaultCenter
            postNotificationName:
                MFSystemAppSwitcherActiveStateDidChangeNotification
                          object:nil
                        userInfo:state];
    }
}

void MFSystemAppSwitcherSetTransitionObserverContract(BOOL installed,
                                                       NSString *methodTypes,
                                                       NSString *route) {
    void (^apply)(void) = ^{
        MFSystemAppSwitcherObserverInstalled = installed;
        MFSystemAppSwitcherObserverMethodTypes = [methodTypes copy] ?: @"";
        MFSystemAppSwitcherStateRoute = [route copy] ?: @"";
        if (!installed) {
            MFSystemAppSwitcherStateResolved = NO;
            MFSystemAppSwitcherActive = NO;
        }
        NSLog(@"[MeiFlow] app-switcher-authority stage=observer-contract "
              "details=%@", MFSystemAppSwitcherStateDetails());
    };
    if (NSThread.isMainThread) {
        apply();
    } else {
        dispatch_async(dispatch_get_main_queue(), apply);
    }
}

static NSString *MFSystemAppSwitcherDescriptionField(
    NSArray<NSString *> *components,
    NSString *field,
    BOOL *duplicate
) {
    NSString *prefix = [field stringByAppendingString:@":"];
    NSString *value = nil;
    for (NSString *rawComponent in components) {
        NSString *component = [rawComponent
            stringByTrimmingCharactersInSet:
                NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (![component hasPrefix:prefix]) {
            continue;
        }
        if (value != nil) {
            if (duplicate != NULL) {
                *duplicate = YES;
            }
            return nil;
        }
        value = [[component substringFromIndex:prefix.length]
            stringByTrimmingCharactersInSet:
                NSCharacterSet.whitespaceAndNewlineCharacterSet];
        while ([value hasSuffix:@">"]) {
            value = [[value substringToIndex:value.length - 1]
                stringByTrimmingCharactersInSet:
                    NSCharacterSet.whitespaceAndNewlineCharacterSet];
        }
    }
    return value;
}

void MFSystemAppSwitcherObserveTransitionDescription(NSString *description) {
    if (![description isKindOfClass:NSString.class]) {
        return;
    }
    NSString *capturedDescription = [description copy];
    BOOL sourceMainThread = NSThread.isMainThread;
    void (^classify)(void) = ^{
        BOOL exactEventClass = [capturedDescription hasPrefix:
            @"<SBTransitionSwitcherModifierEvent:"];
        NSArray<NSString *> *components =
            [capturedDescription componentsSeparatedByString:@";"];
        BOOL duplicate = NO;
        NSString *type = MFSystemAppSwitcherDescriptionField(
            components, @"type", &duplicate);
        NSString *transitionIdentifier =
            MFSystemAppSwitcherDescriptionField(
                components, @"transitionID", &duplicate);
        NSString *phase = MFSystemAppSwitcherDescriptionField(
            components, @"phase", &duplicate);
        NSString *sourceMode = MFSystemAppSwitcherDescriptionField(
            components, @"fromEnvironmentMode", &duplicate);
        NSString *targetMode = MFSystemAppSwitcherDescriptionField(
            components, @"toEnvironmentMode", &duplicate);
        NSString *sourceOrientation = MFSystemAppSwitcherDescriptionField(
            components, @"fromOrientation", &duplicate);
        NSString *targetOrientation = MFSystemAppSwitcherDescriptionField(
            components, @"toOrientation", &duplicate);
        MFSystemSwitcherTargetEnvironmentMode mode =
            MFSystemSwitcherTargetEnvironmentModeUnrecognized;
        if ([targetMode isEqualToString:@"app-switcher"]) {
            mode = MFSystemSwitcherTargetEnvironmentModeAppSwitcher;
        } else if ([targetMode isEqualToString:@"application"]) {
            mode = MFSystemSwitcherTargetEnvironmentModeApplication;
        } else if ([targetMode isEqualToString:@"home-screen"]) {
            mode = MFSystemSwitcherTargetEnvironmentModeHomeScreen;
        }
        BOOL classified = NO;
        BOOL active = MFSystemSwitcherActiveAfterPrepare(
            MFSystemAppSwitcherActive,
            exactEventClass,
            [type isEqualToString:@"MainTransition"],
            [phase isEqualToString:@"Prepare"],
            transitionIdentifier.length > 0 && !duplicate,
            mode,
            &classified
        );
        if (!MFSystemAppSwitcherObserverInstalled || !classified) {
            BOOL prepareCandidate = exactEventClass &&
                [type isEqualToString:@"MainTransition"] &&
                [phase isEqualToString:@"Prepare"];
            if (!MFSystemAppSwitcherObserverInstalled || prepareCandidate) {
                NSLog(@"[MeiFlow] app-switcher-authority "
                      "stage=transition-description-rejected "
                      "observerInstalled=%d exactEventClass=%d type=%@ "
                      "phase=%@ transitionID=%@ targetMode=%@ duplicate=%d "
                      "sourceMainThread=%d",
                      MFSystemAppSwitcherObserverInstalled,
                      exactEventClass,
                      type ?: @"", phase ?: @"",
                      transitionIdentifier ?: @"", targetMode ?: @"",
                      duplicate, sourceMainThread);
            }
            return;
        }
        MFSystemAppSwitcherClassifiedTransitionCount += 1;
        NSDictionary<NSString *, id> *prepareObservation = @{
            @"transitionIdentifier": transitionIdentifier ?: @"",
            @"type": type ?: @"",
            @"phase": phase ?: @"",
            @"fromEnvironmentMode": sourceMode ?: @"",
            @"targetEnvironmentMode": targetMode ?: @"",
            @"fromInterfaceOrientation": sourceOrientation ?: @"",
            @"targetInterfaceOrientation": targetOrientation ?: @"",
            @"sourceMainThread": @(sourceMainThread),
            @"classifiedTransitionCount":
                @(MFSystemAppSwitcherClassifiedTransitionCount),
            @"observerInstalled": @(MFSystemAppSwitcherObserverInstalled),
            @"exactEventClass": @(exactEventClass),
            @"duplicateFields": @(duplicate),
            @"readOnlyObservation": @YES
        };
        [NSNotificationCenter.defaultCenter
            postNotificationName:
                MFSystemMainTransitionPrepareDidObserveNotification
                          object:nil
                        userInfo:prepareObservation];
        MFSystemAppSwitcherPublishState(
            active,
            YES,
            @"main-transition-prepare-to-environment-mode",
            transitionIdentifier,
            targetMode
        );
    };
    if (NSThread.isMainThread) {
        classify();
    } else {
        dispatch_async(dispatch_get_main_queue(), classify);
    }
}

void MFSystemAppSwitcherObserveSwitcherWindowHidden(void) {
    void (^clear)(void) = ^{
        MFSystemAppSwitcherPublishState(
            NO,
            YES,
            @"exact-switcher-window-hidden-negative-evidence",
            MFSystemAppSwitcherTransitionIdentifier,
            @"not-app-switcher"
        );
    };
    if (NSThread.isMainThread) {
        clear();
    } else {
        dispatch_async(dispatch_get_main_queue(), clear);
    }
}

BOOL MFSystemAppSwitcherIsActive(BOOL *resolved,
                                 NSDictionary<NSString *, id> **details) {
    if (!NSThread.isMainThread) {
        if (resolved != NULL) {
            *resolved = NO;
        }
        if (details != NULL) {
            *details = @{
                @"route": @"off-main-unresolved-non-authoritative",
                @"resolved": @NO,
                @"active": @NO,
                @"mainThread": @NO
            };
        }
        return NO;
    }
    if (resolved != NULL) {
        *resolved = MFSystemAppSwitcherStateResolved &&
            MFSystemAppSwitcherObserverInstalled;
    }
    if (details != NULL) {
        *details = MFSystemAppSwitcherStateDetails();
    }
    return MFSystemAppSwitcherActive;
}

BOOL MFSystemOverlayOccludesStablePresentations(
    NSDictionary<NSString *, id> **details
) {
    const CGFloat stableBase =
        MFSmallWindowStablePresentationBaseWindowLevel();
    if (![NSThread isMainThread]) {
        if (details != NULL) {
            *details = @{
                @"route": @"off-main-fail-closed",
                @"mainThread": @NO,
                @"stablePresentationBaseWindowLevel": @(stableBase),
                @"occluding": @YES
            };
        }
        return YES;
    }

    UIWindowScene *scene = MFMainSpringBoardWindowScene();
    if (scene == nil) {
        if (details != NULL) {
            *details = @{
                @"route": @"main-window-scene-unavailable-fail-closed",
                @"mainThread": @YES,
                @"sceneAvailable": @NO,
                @"stablePresentationBaseWindowLevel": @(stableBase),
                @"recognizedWindowCount": @0,
                @"visibleWindowCount": @0,
                @"occludingWindowCount": @0,
                @"occluding": @YES,
                @"candidates": @[]
            };
        }
        return YES;
    }
    BOOL switcherResolved = NO;
    NSDictionary<NSString *, id> *switcherDetails = nil;
    BOOL switcherActive = MFSystemAppSwitcherIsActive(
        &switcherResolved, &switcherDetails);
    NSArray<NSString *> *verifiedClassNames = @[
        @"SBCoverSheetWindow", @"SBControlCenterWindow"
    ];
    NSMutableArray<NSDictionary<NSString *, id> *> *candidates =
        [NSMutableArray array];
    NSUInteger recognizedCount = 0;
    NSUInteger visibleCount = 0;
    NSUInteger occludingCount = 0;

    for (UIWindow *window in scene.windows ?: @[]) {
        NSString *className = NSStringFromClass(window.class) ?: @"";
        BOOL recognized = [verifiedClassNames containsObject:className];
        if (!recognized) {
            for (NSString *verifiedClassName in verifiedClassNames) {
                Class verifiedClass = NSClassFromString(verifiedClassName);
                if (verifiedClass != Nil &&
                    [window isKindOfClass:verifiedClass]) {
                    recognized = YES;
                    break;
                }
            }
        }
        if (!recognized) {
            continue;
        }

        recognizedCount += 1;
        BOOL visible = !window.hidden && window.alpha > 0.01;
        if (visible) {
            visibleCount += 1;
        }
        BOOL occluding = MFSmallWindowClassifySystemOverlayOcclusion(
            recognized,
            window.hidden,
            window.alpha,
            window.windowLevel,
            stableBase
        );
        if (occluding) {
            occludingCount += 1;
        }
        if (candidates.count < 8) {
            Class coverSheetClass = NSClassFromString(@"SBCoverSheetWindow");
            Class controlCenterClass = NSClassFromString(
                @"SBControlCenterWindow");
            NSString *kind = (coverSheetClass != Nil &&
                [window isKindOfClass:coverSheetClass]) ? @"cover-sheet" :
                ((controlCenterClass != Nil &&
                  [window isKindOfClass:controlCenterClass]) ?
                    @"control-center" : @"unknown");
            [candidates addObject:@{
                @"class": className,
                @"kind": kind,
                @"token": [NSString stringWithFormat:@"%p", window],
                @"hidden": @(window.hidden),
                @"alpha": @(window.alpha),
                @"windowLevel": @(window.windowLevel),
                @"frame": NSStringFromCGRect(window.frame),
                @"occluding": @(occluding)
            }];
        }
    }

    // Positive Switcher occlusion is deliberately narrower than general
    // environment fail-closed policy. An unresolved observer cannot make the
    // long-lived SBMainSwitcherWindow authoritative by proxy.
    BOOL switcherOccluding = switcherResolved && switcherActive;
    BOOL occluding = switcherOccluding || occludingCount > 0;
    [candidates insertObject:@{
        @"class": @"SBTransitionSwitcherModifierEvent",
        @"authority":
            @"main-transition-prepare-to-environment-mode",
        @"resolved": @(switcherResolved),
        @"active": @(switcherActive),
        @"occluding": @(switcherOccluding),
        @"details": switcherDetails ?: @{}
    } atIndex:0];
    if (details != NULL) {
        *details = @{
            @"route": switcherOccluding
                ? @"authoritative-app-switcher-active"
                : (occludingCount > 0
                    ? @"verified-system-overlay-visible"
                    : (switcherResolved
                        ? @"verified-system-overlays-not-occluding"
                        : @"switcher-authority-unresolved-non-authoritative")),
            @"mainThread": @YES,
            @"sceneAvailable": @YES,
            @"stablePresentationBaseWindowLevel": @(stableBase),
            @"recognizedWindowCount": @(recognizedCount),
            @"visibleWindowCount": @(visibleCount),
            @"occludingWindowCount": @(occludingCount),
            @"switcherResolved": @(switcherResolved),
            @"switcherActive": @(switcherActive),
            @"switcherAuthority": switcherDetails ?: @{},
            @"occluding": @(occluding),
            @"candidates": [candidates copy]
        };
    }
    return occluding;
}

BOOL MFSystemOverlayBlocksLauncherInput(
    BOOL explicitlyUnlocked,
    NSDictionary<NSString *, id> **details
) {
    NSDictionary<NSString *, id> *visualDetails = nil;
    BOOL visuallyOccluding = MFSystemOverlayOccludesStablePresentations(
        &visualDetails);
    NSArray<NSDictionary<NSString *, id> *> *candidates =
        [visualDetails[@"candidates"] isKindOfClass:NSArray.class] ?
            visualDetails[@"candidates"] : @[];
    BOOL sawOccludingCandidate = NO;
    BOOL onlyOutgoingCoverSheet = YES;
    for (NSDictionary<NSString *, id> *candidate in candidates) {
        if (![candidate isKindOfClass:NSDictionary.class] ||
            ![candidate[@"occluding"] boolValue]) {
            continue;
        }
        sawOccludingCandidate = YES;
        if (![candidate[@"kind"] isEqualToString:@"cover-sheet"]) {
            onlyOutgoingCoverSheet = NO;
            break;
        }
    }
    NSTimeInterval uptime = NSProcessInfo.processInfo.systemUptime;
    BOOL unlockGraceActive = MFSystemOverlayLockStateObserved &&
        MFSystemOverlayLastUnlocked &&
        uptime <= MFSystemOverlayUnlockGraceDeadlineUptime;
    BOOL authenticatedOutgoingCoverSheet = visuallyOccluding &&
        explicitlyUnlocked && sawOccludingCandidate &&
        onlyOutgoingCoverSheet && unlockGraceActive &&
        ![visualDetails[@"switcherActive"] boolValue];
    BOOL blocksLauncherInput = visuallyOccluding &&
        !authenticatedOutgoingCoverSheet;
    if (details != NULL) {
        NSMutableDictionary<NSString *, id> *launcherDetails =
            [visualDetails mutableCopy] ?: [NSMutableDictionary dictionary];
        launcherDetails[@"visualOccluding"] = @(visuallyOccluding);
        launcherDetails[@"explicitlyUnlocked"] = @(explicitlyUnlocked);
        launcherDetails[@"onlyOutgoingCoverSheet"] = @(
            onlyOutgoingCoverSheet && sawOccludingCandidate);
        launcherDetails[@"authenticatedUnlockGraceActive"] = @(
            unlockGraceActive);
        launcherDetails[@"blocksLauncherInput"] = @(blocksLauncherInput);
        launcherDetails[@"route"] = authenticatedOutgoingCoverSheet ?
            @"authenticated-outgoing-coversheet-allow" :
            (blocksLauncherInput ? @"system-overlay-reject" :
                @"launcher-overlays-clear");
        *details = [launcherDetails copy];
    }
    return blocksLauncherInput;
}

void MFSystemOverlayObserveLockState(BOOL unlocked) {
    NSCAssert(NSThread.isMainThread,
              @"System overlay lock-state evidence must be observed on main.");
    NSTimeInterval uptime = NSProcessInfo.processInfo.systemUptime;
    if (MFSystemOverlayLockStateObserved &&
        !MFSystemOverlayLastUnlocked && unlocked) {
        MFSystemOverlayUnlockGraceDeadlineUptime =
            uptime + MFSystemOverlayUnlockGraceSeconds;
    } else if (!unlocked) {
        MFSystemOverlayUnlockGraceDeadlineUptime = 0.0;
    }
    MFSystemOverlayLastUnlocked = unlocked;
    MFSystemOverlayLockStateObserved = YES;
}

void MFSystemOverlayObserveCoverSheetHidden(void) {
    NSCAssert(NSThread.isMainThread,
              @"CoverSheet hidden evidence must be observed on main.");
    MFSystemOverlayUnlockGraceDeadlineUptime = 0.0;
}

NSString *MFFrontmostApplicationResolutionStateName(
    MFFrontmostApplicationResolutionState state
) {
    switch (state) {
        case MFFrontmostApplicationResolutionStateUnresolved:
            return @"unresolved";
        case MFFrontmostApplicationResolutionStateHome:
            return @"home-nil";
        case MFFrontmostApplicationResolutionStateApplication:
            return @"application";
    }
    return @"unresolved";
}

NSString *MFMainDisplayOrientationResolutionStateName(
    MFMainDisplayOrientationResolutionState state
) {
    switch (state) {
        case MFMainDisplayOrientationResolutionStateUnresolved:
            return @"unresolved";
        case MFMainDisplayOrientationResolutionStatePortrait:
            return @"portrait";
        case MFMainDisplayOrientationResolutionStateLandscape:
            return @"landscape";
    }
    return @"unresolved";
}

NSString *MFApplicationSceneHandlesResolutionStateName(
    MFApplicationSceneHandlesResolutionState state
) {
    switch (state) {
        case MFApplicationSceneHandlesResolutionStateUnavailable:
            return @"unavailable";
        case MFApplicationSceneHandlesResolutionStateGetterSucceededNil:
            return @"getter-success-nil";
        case MFApplicationSceneHandlesResolutionStateEnumerable:
            return @"enumerable";
    }
    return @"unavailable";
}

static NSString *MFEnvironmentMethodTypes(Class candidate,
                                          NSString *selectorName,
                                          BOOL classMethod) {
    if (candidate == Nil) {
        return @"";
    }
    Method method = classMethod
        ? class_getClassMethod(candidate, NSSelectorFromString(selectorName))
        : class_getInstanceMethod(candidate, NSSelectorFromString(selectorName));
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static BOOL MFEnvironmentObjectGetterContract(Class candidate,
                                               NSString *selectorName,
                                               BOOL classMethod) {
    Method method = classMethod
        ? class_getClassMethod(candidate, NSSelectorFromString(selectorName))
        : class_getInstanceMethod(candidate, NSSelectorFromString(selectorName));
    if (method == NULL) {
        return NO;
    }
    NSMethodSignature *signature = [NSMethodSignature
        signatureWithObjCTypes:method_getTypeEncoding(method)];
    return signature != nil && signature.numberOfArguments == 2 &&
        signature.methodReturnType[0] == '@';
}

static BOOL MFEnvironmentReadBool(id object,
                                  NSString *selectorName,
                                  BOOL *valueOut) {
    if (object == nil || selectorName.length == 0) {
        return NO;
    }
    Method method = class_getInstanceMethod(
        [object class], NSSelectorFromString(selectorName));
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL safe = returnType != NULL &&
        (returnType[0] == 'B' || returnType[0] == 'c' ||
         returnType[0] == 'C');
    free(returnType);
    if (!safe) {
        return NO;
    }
    @try {
        BOOL (*sendBool)(id, SEL) = (void *)objc_msgSend;
        BOOL value = sendBool(object, NSSelectorFromString(selectorName));
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static BOOL MFEnvironmentReadInteger(id object,
                                     NSString *selectorName,
                                     NSInteger *valueOut) {
    if (object == nil || selectorName.length == 0) {
        return NO;
    }
    Method method = class_getInstanceMethod(
        [object class], NSSelectorFromString(selectorName));
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL safe = returnType != NULL &&
        strchr("qQlLiI", returnType[0]) != NULL;
    free(returnType);
    if (!safe) {
        return NO;
    }
    @try {
        NSInteger (*sendInteger)(id, SEL) = (void *)objc_msgSend;
        NSInteger value = sendInteger(
            object, NSSelectorFromString(selectorName));
        if (valueOut != NULL) {
            *valueOut = value;
        }
        return YES;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static BOOL MFEnvironmentReadRect(id object,
                                  NSString *selectorName,
                                  CGRect *valueOut) {
    if (object == nil || selectorName.length == 0) {
        return NO;
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod([object class], selector);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL safe = returnType != NULL &&
        strcmp(returnType, @encode(CGRect)) == 0;
    free(returnType);
    if (!safe) {
        return NO;
    }
    @try {
        CGRect (*readRect)(id, SEL) =
            (void *)method_getImplementation(method);
        CGRect value = readRect(object, selector);
        BOOL valid = isfinite(value.origin.x) &&
            isfinite(value.origin.y) && isfinite(value.size.width) &&
            isfinite(value.size.height) && !CGRectIsEmpty(value);
        if (valid && valueOut != NULL) {
            *valueOut = value;
        }
        return valid;
    } @catch (__unused NSException *exception) {
        return NO;
    }
}

static BOOL MFEnvironmentReadInterfaceOrientation(
    id object,
    NSString *selectorName,
    NSInteger *orientationOut,
    NSDictionary<NSString *, id> **detailsOut
) {
    SEL selector = NSSelectorFromString(selectorName ?: @"");
    Method method = object == nil ? NULL : class_getInstanceMethod(
        [object class], selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    NSString *typeEncoding = types == NULL ? @"" :
        [NSString stringWithUTF8String:types];
    char *returnType = method == NULL ? NULL : method_copyReturnType(method);
    BOOL integerGetter = method != NULL &&
        method_getNumberOfArguments(method) == 2 && returnType != NULL &&
        strchr("qQlLiI", returnType[0]) != NULL;
    BOOL invoked = NO;
    BOOL validValue = NO;
    NSInteger orientation = UIInterfaceOrientationUnknown;
    NSString *exceptionName = @"";
    @try {
        if (integerGetter) {
            invoked = YES;
            switch (returnType[0]) {
                case 'q':
                    orientation = ((long long (*)(id, SEL))(void *)objc_msgSend)(
                        object, selector);
                    break;
                case 'Q':
                    orientation = (NSInteger)
                        ((unsigned long long (*)(id, SEL))(void *)objc_msgSend)(
                            object, selector);
                    break;
                case 'l':
                    orientation = ((long (*)(id, SEL))(void *)objc_msgSend)(
                        object, selector);
                    break;
                case 'L':
                    orientation = (NSInteger)
                        ((unsigned long (*)(id, SEL))(void *)objc_msgSend)(
                            object, selector);
                    break;
                case 'i':
                    orientation = ((int (*)(id, SEL))(void *)objc_msgSend)(
                        object, selector);
                    break;
                case 'I':
                    orientation = (NSInteger)
                        ((unsigned int (*)(id, SEL))(void *)objc_msgSend)(
                            object, selector);
                    break;
                default:
                    break;
            }
            validValue = orientation == UIInterfaceOrientationPortrait ||
                orientation == UIInterfaceOrientationPortraitUpsideDown ||
                orientation == UIInterfaceOrientationLandscapeLeft ||
                orientation == UIInterfaceOrientationLandscapeRight;
        }
    } @catch (NSException *exception) {
        validValue = NO;
        exceptionName = exception.name ?: @"";
    }
    free(returnType);
    if (validValue && orientationOut != NULL) {
        *orientationOut = orientation;
    }
    if (detailsOut != NULL) {
        *detailsOut = @{
            @"selector": selectorName ?: @"",
            @"objectClass": object == nil ? @"" :
                NSStringFromClass([object class]),
            @"types": typeEncoding,
            @"integerGetterContractComplete": @(integerGetter),
            @"invoked": @(invoked),
            @"value": @(orientation),
            @"validValue": @(validValue),
            @"exceptionName": exceptionName,
            @"readOnly": @YES
        };
    }
    return validValue;
}

static BOOL MFEnvironmentTwoObjectVoidContract(Class candidate,
                                                NSString *selectorName) {
    Method method = class_getInstanceMethod(
        candidate, NSSelectorFromString(selectorName));
    if (method == NULL) {
        return NO;
    }
    NSMethodSignature *signature = [NSMethodSignature
        signatureWithObjCTypes:method_getTypeEncoding(method)];
    return signature != nil && signature.numberOfArguments == 4 &&
        signature.methodReturnType[0] == 'v' &&
        [signature getArgumentTypeAtIndex:2][0] == '@' &&
        [signature getArgumentTypeAtIndex:3][0] == '@';
}

UIWindowScene *MFMainSpringBoardWindowScene(void) {
    Class workspaceClass = NSClassFromString(@"SBMainWorkspace");
    if (![MFEnvironmentMethodTypes(workspaceClass, @"sharedInstance", YES)
            isEqualToString:@"@16@0:8"] ||
        ![MFEnvironmentMethodTypes(workspaceClass, @"mainWindowScene", NO)
            isEqualToString:@"@16@0:8"]) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    id workspace = sendObject(workspaceClass,
                              NSSelectorFromString(@"sharedInstance"));
    id scene = sendObject(workspace, NSSelectorFromString(@"mainWindowScene"));
    return [scene isKindOfClass:UIWindowScene.class] ? scene : nil;
}

static id MFSmallWindowPreferenceValue(NSString *key) {
    if (key.length == 0) {
        return nil;
    }
    CFPropertyListRef value = CFPreferencesCopyAppValue(
        (__bridge CFStringRef)key,
        MFSmallWindowEnvironmentPreferencesDomain
    );
    return value == NULL ? nil : CFBridgingRelease(value);
}

void MFSmallWindowSynchronizePreferences(void) {
    CFPreferencesAppSynchronize(MFSmallWindowEnvironmentPreferencesDomain);
}

BOOL MFSmallWindowPreferenceBool(NSString *key, BOOL defaultValue) {
    id value = MFSmallWindowPreferenceValue(key);
    return [value respondsToSelector:@selector(boolValue)]
        ? [value boolValue]
        : defaultValue;
}

CGFloat MFSmallWindowPreferenceCGFloat(NSString *key, CGFloat defaultValue) {
    id value = MFSmallWindowPreferenceValue(key);
    return [value respondsToSelector:@selector(doubleValue)]
        ? (CGFloat)[value doubleValue]
        : defaultValue;
}

// A synchronize is a round trip to cfprefsd and a plist write (10-20 ms on
// SpringBoard's main thread). Writes coalesce into one synchronize shortly
// after, off the main thread; the in-process value is current at once.
static dispatch_queue_t MFSmallWindowPreferenceSynchronizeQueue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("com.xcode.meiflow.preferences.synchronize", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

static void MFSmallWindowSchedulePreferenceSynchronize(void) {
    static atomic_int pending;
    int expected = 0;
    if (!atomic_compare_exchange_strong(&pending, &expected, 1)) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)),
                   MFSmallWindowPreferenceSynchronizeQueue(), ^{
        atomic_store(&pending, 0);
        CFPreferencesAppSynchronize(MFSmallWindowEnvironmentPreferencesDomain);
    });
}

void MFSetSmallWindowPreferenceCGFloat(NSString *key, CGFloat value) {
    if (key.length == 0 || !isfinite(value)) {
        return;
    }
    // Opening re-persists the geometry it just loaded: an unchanged value is
    // no write at all.
    id current = MFSmallWindowPreferenceValue(key);
    if ([current respondsToSelector:@selector(doubleValue)] && fabs([current doubleValue] - value) < 1e-9) {
        return;
    }
    CFPreferencesSetAppValue(
        (__bridge CFStringRef)key,
        (__bridge CFPropertyListRef)@(value),
        MFSmallWindowEnvironmentPreferencesDomain
    );
    MFSmallWindowSchedulePreferenceSynchronize();
}

NSString *MFSmallWindowGlobalGeometryPreferenceKey(NSString *component) {
    if (component.length == 0) {
        return @"";
    }
    return [NSString stringWithFormat:@"SmallWindowGeometry.Global.%@",
                                      component];
}

CGFloat MFSmallWindowGlobalGeometryPreferenceCGFloat(
    NSString *component,
    NSString *legacyBundleIdentifier,
    CGFloat defaultValue
) {
    if ([component isEqualToString:@"Scale"]) defaultValue = MF_SMALL_WINDOW_DEFAULT_SCALE;
    else if ([component isEqualToString:@"CenterXRatio"]) defaultValue = MF_SMALL_WINDOW_DEFAULT_CENTER_X_RATIO;
    else if ([component isEqualToString:@"CenterYRatio"]) defaultValue = MF_SMALL_WINDOW_DEFAULT_CENTER_Y_RATIO;
    NSString *globalKey =
        MFSmallWindowGlobalGeometryPreferenceKey(component);
    id globalValue = MFSmallWindowPreferenceValue(globalKey);
    if ([globalValue respondsToSelector:@selector(doubleValue)]) {
        return (CGFloat)[globalValue doubleValue];
    }
    if (legacyBundleIdentifier.length == 0 || component.length == 0) {
        return defaultValue;
    }
    NSString *legacyKey = [NSString stringWithFormat:
        @"SmallWindowGeometry.%@.%@",
        legacyBundleIdentifier,
        component];
    return MFSmallWindowPreferenceCGFloat(legacyKey, defaultValue);
}

void MFSetSmallWindowGlobalGeometryPreferenceCGFloat(NSString *component,
                                                       CGFloat value) {
    MFSetSmallWindowPreferenceCGFloat(
        MFSmallWindowGlobalGeometryPreferenceKey(component), value);
}

BOOL MFSetSmallWindowGlobalGeometryPreferenceValues(NSDictionary<NSString *, NSNumber *> *values) {
    if (![NSThread isMainThread] || values.count == 0) return NO;
    NSMutableDictionary *batch = [NSMutableDictionary dictionaryWithCapacity:values.count];
    for (NSString *component in values) {
        NSNumber *value = values[component];
        if (![component isKindOfClass:NSString.class] || component.length == 0 ||
            ![value isKindOfClass:NSNumber.class] || !isfinite(value.doubleValue)) return NO;
        batch[MFSmallWindowGlobalGeometryPreferenceKey(component)] = value;
    }
    CFPreferencesSetMultiple((__bridge CFDictionaryRef)batch, NULL,
        MFSmallWindowEnvironmentPreferencesDomain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost);
    return CFPreferencesAppSynchronize(MFSmallWindowEnvironmentPreferencesDomain);
}

UIImage *MFApplicationIconImage(NSString *bundleIdentifier) {
    if (bundleIdentifier.length == 0) {
        return nil;
    }
    SEL selector = NSSelectorFromString(
        @"_applicationIconImageForBundleIdentifier:format:scale:"
    );
    Method method = class_getClassMethod(UIImage.class, selector);
    NSMethodSignature *signature = method == NULL ? nil :
        [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    if (signature == nil || signature.numberOfArguments != 5 ||
        signature.methodReturnType[0] != '@' ||
        [signature getArgumentTypeAtIndex:2][0] != '@' ||
        strchr("qQlLiI", [signature getArgumentTypeAtIndex:3][0]) == NULL ||
        strchr("df", [signature getArgumentTypeAtIndex:4][0]) == NULL) {
        return nil;
    }
    id image = nil;
    @try {
        UIImage *(*sendIcon)(id, SEL, NSString *, NSInteger, CGFloat) =
            (void *)objc_msgSend;
        image = sendIcon(UIImage.class,
                         selector,
                         bundleIdentifier,
                         2,
                         UIScreen.mainScreen.scale);
    } @catch (__unused NSException *exception) {
        return nil;
    }
    return [image isKindOfClass:UIImage.class] ? image : nil;
}

static Method MFSystemWorkspaceOpenMethod(void) {
    Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    if (workspaceClass == Nil) {
        dlopen("/System/Library/Frameworks/MobileCoreServices.framework/MobileCoreServices",
               RTLD_LAZY | RTLD_LOCAL);
        workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    }
    if (workspaceClass == Nil) {
        return NULL;
    }
    Method defaultMethod = class_getClassMethod(
        workspaceClass,
        NSSelectorFromString(@"defaultWorkspace")
    );
    Method openMethod = class_getInstanceMethod(
        workspaceClass,
        NSSelectorFromString(@"openApplicationWithBundleID:")
    );
    const char *defaultTypes = defaultMethod == NULL ? NULL :
        method_getTypeEncoding(defaultMethod);
    const char *openTypes = openMethod == NULL ? NULL :
        method_getTypeEncoding(openMethod);
    if (defaultTypes == NULL || strcmp(defaultTypes, "@16@0:8") != 0 ||
        openTypes == NULL ||
        (strcmp(openTypes, "B24@0:8@16") != 0 &&
         strcmp(openTypes, "c24@0:8@16") != 0)) {
        return NULL;
    }
    return openMethod;
}

BOOL MFSystemWorkspaceOpenContractAvailable(void) {
    return MFSystemWorkspaceOpenMethod() != NULL;
}

BOOL MFOpenApplicationWithSystemWorkspace(NSString *bundleIdentifier) {
    if (bundleIdentifier.length == 0 ||
        MFSystemWorkspaceOpenMethod() == NULL) {
        return NO;
    }
    Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    id workspace = sendObject(workspaceClass,
                              NSSelectorFromString(@"defaultWorkspace"));
    if (workspace == nil) {
        return NO;
    }
    BOOL (*sendBool)(id, SEL, id) = (void *)objc_msgSend;
    return sendBool(workspace,
                    NSSelectorFromString(@"openApplicationWithBundleID:"),
                    bundleIdentifier);
}

static BOOL MFNativeHomeMethodMatches(Method method, const char *result, NSArray<NSString *> *arguments) {
    if(method==NULL)return NO;
    NSMethodSignature *signature=[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    if(signature.numberOfArguments!=arguments.count+2 || strcmp(signature.methodReturnType,result)!=0)return NO;
    for(NSUInteger i=0;i<arguments.count;i++) {
        if(strcmp([signature getArgumentTypeAtIndex:i+2],arguments[i].UTF8String)!=0)return NO;
    }
    return YES;
}

BOOL MFReturnToHomeScreenForLiveHandoff(NSDictionary<NSString *, id> **details) {
    return MFReturnToHomeScreenForLiveHandoffAnimated(NO, details);
}

BOOL MFReturnToHomeScreenForLiveHandoffAnimated(BOOL animated, NSDictionary<NSString *, id> **details) {
    // iOS 17.1.1 21B91: the native content-controller delegate builds the
    // Workspace request through its normal coordinator and validator. The
    // old _returnToHomeScreen... helper instead drives a repeating command
    // timer, which competes with the in-flight Home gesture's cancellation.
    NSMutableDictionary *snapshot=[@{@"route":@"native-switcher-home-request",@"requestIssued":@NO,
        @"nativeAnimationDisabled":@(!animated),@"completionIsOwnerEvidence":@NO} mutableCopy];
    BOOL issued=NO;
    @try {
        Class coordinatorClass=NSClassFromString(@"SBMainSwitcherControllerCoordinator");
        Class requestClass=NSClassFromString(@"SBSwitcherTransitionRequest");
        SEL shared=NSSelectorFromString(@"sharedInstanceIfExists");
        SEL factory=NSSelectorFromString(@"requestForActivatingHomeScreen");
        SEL controllerSelector=NSSelectorFromString(@"switcherControllerForWindowScene:");
        SEL contentSelector=NSSelectorFromString(@"contentViewController");
        SEL animationSelector=NSSelectorFromString(@"setAnimationDisabled:");
        SEL perform=NSSelectorFromString(@"switcherContentController:performTransitionWithRequest:gestureInitiated:");
        BOOL factories=MFNativeHomeMethodMatches(class_getClassMethod(coordinatorClass,shared),"@",@[]) &&
            MFNativeHomeMethodMatches(class_getClassMethod(requestClass,factory),"@",@[]);
        id (*get)(id,SEL)=(void *)objc_msgSend;
        id (*getWithObject)(id,SEL,id)=(void *)objc_msgSend;
        id coordinator=factories ? get(coordinatorClass,shared) : nil;
        id request=factories ? get(requestClass,factory) : nil;
        id scene=MFMainSpringBoardWindowScene();
        id controller=(coordinator && scene && MFNativeHomeMethodMatches(class_getInstanceMethod([coordinator class],controllerSelector),"@",@[@"@"]))
            ? getWithObject(coordinator,controllerSelector,scene) : nil;
        id content=(controller && MFNativeHomeMethodMatches(class_getInstanceMethod([controller class],contentSelector),"@",@[]))
            ? get(controller,contentSelector) : nil;
        BOOL exact=content && request &&
            MFNativeHomeMethodMatches(class_getInstanceMethod([request class],animationSelector),"v",@[@"q"]) &&
            MFNativeHomeMethodMatches(class_getInstanceMethod([coordinator class],perform),"v",@[@"@",@"@",@"B"]);
        snapshot[@"contractComplete"]=@(exact);
        if(exact) {
            // BSSettingFlagIsYes(1) is verified in this device's BaseBoard.
            // The native coordinator converts it to the Workspace BOOL flag.
            void (*setFlag)(id,SEL,long long)=(void *)objc_msgSend;
            void (*send)(id,SEL,id,id,BOOL)=(void *)objc_msgSend;
            // BSSettingFlagIsNo is 2 in this device's BaseBoard.
            setFlag(request,animationSelector,animated ? 2 : 1);
            send(coordinator,perform,content,request,NO);
            issued=YES;snapshot[@"requestIssued"]=@YES;
        }
    } @catch(NSException *exception) {
        snapshot[@"exceptionName"]=exception.name ?: @"";
    }
    if(details)*details=[snapshot copy];
    NSLog(@"[MeiFlow] small-window home-handoff nativeRequest=%d details=%@",issued,snapshot);
    return issued;
}

BOOL MFReturnToHomeScreenWithCompletion(
    void (^completion)(void),
    NSDictionary<NSString *, id> **details
) {
    id application = UIApplication.sharedApplication;
    SEL selector = NSSelectorFromString(@"_returnToHomeScreenWithCompletion:");
    Method method = application == nil ? NULL : class_getInstanceMethod(
        [application class], selector);
    NSString *types = method == NULL || method_getTypeEncoding(method) == NULL ?
        @"" : [NSString stringWithUTF8String:method_getTypeEncoding(method)];
    BOOL contractComplete = method != NULL &&
        method_getNumberOfArguments(method) == 3;
    if (contractComplete) {
        char *returnType = method_copyReturnType(method);
        char *argumentType = method_copyArgumentType(method, 2);
        contractComplete = returnType != NULL && returnType[0] == 'v' &&
            argumentType != NULL && argumentType[0] == '@';
        free(returnType);
        free(argumentType);
    }
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"receiverClass": application == nil ? @"" :
            NSStringFromClass([application class]),
        @"selector": NSStringFromSelector(selector),
        @"types": types ?: @"",
        @"contractComplete": @(contractComplete),
        @"requestIssued": @NO,
        @"completionIsOwnerEvidence": @NO,
        @"purpose": @"flyme-home-underlay-only"
    } mutableCopy];
    if (!contractComplete) {
        if (details != NULL) {
            *details = [snapshot copy];
        }
        return NO;
    }
    @try {
        void (^safeCompletion)(void) = completion != nil ?
            [completion copy] : [^{} copy];
        void (*sendHome)(id, SEL, id) =
            (void *)method_getImplementation(method);
        sendHome(application, selector, safeCompletion);
        snapshot[@"requestIssued"] = @YES;
        if (details != NULL) {
            *details = [snapshot copy];
        }
        return YES;
    } @catch (NSException *exception) {
        snapshot[@"exceptionName"] = exception.name ?: @"";
        snapshot[@"exceptionReason"] = exception.reason ?: @"";
        if (details != NULL) {
            *details = [snapshot copy];
        }
        return NO;
    }
}

BOOL MFResolveUniqueApplicationSceneIdentity(
    NSString *bundleIdentifier,
    id *scene,
    id *sceneHandle,
    id *clientProcess,
    NSDictionary<NSString *, id> **details
) {
    if (scene != NULL) {
        *scene = nil;
    }
    if (sceneHandle != NULL) {
        *sceneHandle = nil;
    }
    if (clientProcess != NULL) {
        *clientProcess = nil;
    }
    id manager = nil;
    id handles = nil;
    id matchedScene = nil;
    id matchedHandle = nil;
    id matchedProcess = nil;
    NSUInteger handleCount = 0;
    NSUInteger targetHandleCount = 0;
    NSUInteger targetSceneCount = 0;
    NSUInteger handleContractFailureCount = 0;
    NSString *matchedIdentifier = @"";
    NSString *exceptionName = @"";
    NSString *exceptionReason = @"";
    NSString *managerGetterTypes = MFEnvironmentMethodTypes(
        NSClassFromString(@"SBSceneManagerCoordinator"),
        @"mainDisplaySceneManager", YES
    );
    BOOL managerContract = [managerGetterTypes isEqualToString:@"@16@0:8"];
    BOOL managerGetterInvoked = NO;
    BOOL managerClassMatches = NO;
    BOOL handlesContract = NO;
    BOOL handlesGetterInvoked = NO;
    BOOL enumerationStarted = NO;
    BOOL enumerationCompleted = NO;
    NSString *handlesGetterTypes = @"";
    MFApplicationSceneHandlesResolutionState handlesState =
        MFApplicationSceneHandlesResolutionStateUnavailable;
    @try {
        if (managerContract) {
            id (*sendObject)(id, SEL) = (void *)objc_msgSend;
            Class coordinatorClass =
                NSClassFromString(@"SBSceneManagerCoordinator");
            managerGetterInvoked = YES;
            manager = sendObject(
                coordinatorClass,
                NSSelectorFromString(@"mainDisplaySceneManager")
            );
            managerClassMatches = manager != nil && [manager isKindOfClass:
                NSClassFromString(@"SBMainDisplaySceneManager")];
            handlesGetterTypes = MFEnvironmentMethodTypes(
                [manager class], @"externalApplicationSceneHandles", NO
            );
            handlesContract = managerClassMatches &&
                [handlesGetterTypes isEqualToString:@"@16@0:8"];
            if (handlesContract) {
                handlesGetterInvoked = YES;
                handles = sendObject(
                    manager,
                    NSSelectorFromString(@"externalApplicationSceneHandles")
                );
            }
            NSString *prefix = [NSString stringWithFormat:@"sceneID:%@-",
                                                           bundleIdentifier];
            if (handlesGetterInvoked && handles == nil) {
                handlesState =
                    MFApplicationSceneHandlesResolutionStateGetterSucceededNil;
            } else if ([handles conformsToProtocol:
                    @protocol(NSFastEnumeration)]) {
                enumerationStarted = YES;
                for (id candidateHandle in handles) {
                    handleCount += 1;
                    NSString *handleIdentifierTypes = MFEnvironmentMethodTypes(
                        [candidateHandle class], @"sceneIdentifier", NO
                    );
                    NSString *sceneIfExistsTypes = MFEnvironmentMethodTypes(
                        [candidateHandle class], @"sceneIfExists", NO
                    );
                    if (![handleIdentifierTypes isEqualToString:@"@16@0:8"] ||
                        ![sceneIfExistsTypes isEqualToString:@"@16@0:8"]) {
                        handleContractFailureCount += 1;
                        continue;
                    }
                    id candidateIdentifier = sendObject(
                        candidateHandle, NSSelectorFromString(@"sceneIdentifier")
                    );
                    if (![candidateIdentifier isKindOfClass:NSString.class]) {
                        handleContractFailureCount += 1;
                        continue;
                    }
                    if (![candidateIdentifier hasPrefix:prefix]) {
                        continue;
                    }
                    targetHandleCount += 1;
                    if (targetHandleCount == 1) {
                        matchedHandle = candidateHandle;
                        matchedIdentifier = candidateIdentifier;
                    }
                    id candidateScene = sendObject(
                        candidateHandle,
                        NSSelectorFromString(@"sceneIfExists")
                    );
                    if (candidateScene == nil) {
                        continue;
                    }
                    NSString *sceneIdentifierTypes = MFEnvironmentMethodTypes(
                        [candidateScene class], @"identifier", NO
                    );
                    NSString *clientProcessTypes = MFEnvironmentMethodTypes(
                        [candidateScene class], @"clientProcess", NO
                    );
                    if (![sceneIdentifierTypes isEqualToString:@"@16@0:8"] ||
                        ![clientProcessTypes isEqualToString:@"@16@0:8"]) {
                        handleContractFailureCount += 1;
                        continue;
                    }
                    id sceneIdentifier = sendObject(
                        candidateScene,
                        NSSelectorFromString(@"identifier")
                    );
                    if (![sceneIdentifier isKindOfClass:NSString.class] ||
                        ![sceneIdentifier isEqualToString:candidateIdentifier]) {
                        handleContractFailureCount += 1;
                        continue;
                    }
                    id candidateProcess = sendObject(
                        candidateScene,
                        NSSelectorFromString(@"clientProcess")
                    );
                    if (candidateProcess == nil) {
                        handleContractFailureCount += 1;
                        continue;
                    }
                    targetSceneCount += 1;
                    if (targetSceneCount == 1) {
                        matchedScene = candidateScene;
                        matchedProcess = candidateProcess;
                    }
                }
                enumerationCompleted = YES;
                if (handleContractFailureCount == 0) {
                    handlesState =
                        MFApplicationSceneHandlesResolutionStateEnumerable;
                }
            }
        }
    } @catch (NSException *exception) {
        exceptionName = exception.name ?: @"";
        exceptionReason = exception.reason ?: @"";
        handlesState = MFApplicationSceneHandlesResolutionStateUnavailable;
        enumerationCompleted = NO;
    }
    BOOL unique = bundleIdentifier.length > 0 && managerClassMatches &&
        handlesContract && handlesState ==
            MFApplicationSceneHandlesResolutionStateEnumerable &&
        enumerationCompleted && targetHandleCount == 1 &&
        targetSceneCount == 1 && matchedScene != nil &&
        matchedHandle != nil && matchedProcess != nil &&
        exceptionName.length == 0;
    if (unique) {
        if (scene != NULL) {
            *scene = matchedScene;
        }
        if (sceneHandle != NULL) {
            *sceneHandle = matchedHandle;
        }
        if (clientProcess != NULL) {
            *clientProcess = matchedProcess;
        }
    }
    if (details != NULL) {
        *details = @{
            @"bundleIdentifier": bundleIdentifier ?: @"",
            @"managerClass": manager == nil ? @"" :
                NSStringFromClass([manager class]),
            @"managerGetterTypes": managerGetterTypes ?: @"",
            @"managerGetterInvoked": @(managerGetterInvoked),
            @"managerClassMatches": @(managerClassMatches),
            @"handlesClass": handles == nil ? @"" :
                NSStringFromClass([handles class]),
            @"managerContractComplete": @(managerContract),
            @"handlesContractComplete": @(handlesContract),
            @"handlesGetterTypes": handlesGetterTypes ?: @"",
            @"handlesGetterInvoked": @(handlesGetterInvoked),
            @"handlesReturnedNil": @(handlesGetterInvoked && handles == nil),
            @"handlesResolutionState":
                MFApplicationSceneHandlesResolutionStateName(handlesState),
            @"handlesResolutionStateValue": @(handlesState),
            @"handlesEnumerable": @(
                [handles conformsToProtocol:@protocol(NSFastEnumeration)]),
            @"enumerationStarted": @(enumerationStarted),
            @"enumerationCompleted": @(enumerationCompleted),
            @"handleContractFailureCount": @(handleContractFailureCount),
            @"externalHandleCount": @(handleCount),
            @"targetHandleCount": @(targetHandleCount),
            @"targetSceneCount": @(targetSceneCount),
            @"matchCount": @(targetHandleCount),
            @"sceneIdentifier": matchedIdentifier ?: @"",
            @"sceneToken": matchedScene == nil ? @"" :
                [NSString stringWithFormat:@"%p", (__bridge void *)matchedScene],
            @"handleToken": matchedHandle == nil ? @"" :
                [NSString stringWithFormat:@"%p", (__bridge void *)matchedHandle],
            @"clientProcessToken": matchedProcess == nil ? @"" :
                [NSString stringWithFormat:@"%p", (__bridge void *)matchedProcess],
            @"uniqueIdentityComplete": @(unique),
            @"exceptionName": exceptionName,
            @"exceptionReason": exceptionReason,
            @"readOnly": @YES
        };
    }
    return unique;
}

NSDictionary<NSString *, id> *MFApplicationSceneLifecycleSnapshot(id scene) {
    id settings = nil;
    id clientProcess = nil;
    BOOL foreground = NO;
    BOOL backgrounded = NO;
    BOOL processRunning = NO;
    BOOL processForeground = NO;
    NSInteger contentState = -1;
    NSInteger processVisibility = -1;
    CGRect sceneFrame = CGRectZero;
    BOOL settingsContract = MFEnvironmentObjectGetterContract(
        [scene class], @"settings", NO);
    BOOL processContract = MFEnvironmentObjectGetterContract(
        [scene class], @"clientProcess", NO);
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        if (settingsContract) {
            settings = sendObject(scene, NSSelectorFromString(@"settings"));
        }
        if (processContract) {
            clientProcess = sendObject(
                scene, NSSelectorFromString(@"clientProcess"));
        }
    } @catch (__unused NSException *exception) {
        settings = nil;
        clientProcess = nil;
    }
    BOOL foregroundReadable = MFEnvironmentReadBool(
        settings, @"isForeground", &foreground);
    BOOL backgroundedReadable = MFEnvironmentReadBool(
        settings, @"isBackgrounded", &backgrounded);
    BOOL contentStateReadable = MFEnvironmentReadInteger(
        scene, @"contentState", &contentState);
    BOOL processRunningReadable = MFEnvironmentReadBool(
        clientProcess, @"isRunning", &processRunning);
    BOOL processForegroundReadable = MFEnvironmentReadBool(
        clientProcess, @"isForeground", &processForeground);
    BOOL processVisibilityReadable = MFEnvironmentReadInteger(
        clientProcess, @"visibility", &processVisibility);
    BOOL sceneFrameReadable = MFEnvironmentReadRect(
        settings, @"frame", &sceneFrame);
    BOOL evidenceComplete = scene != nil && settings != nil &&
        clientProcess != nil && foregroundReadable && backgroundedReadable &&
        contentStateReadable && processRunningReadable &&
        processForegroundReadable && processVisibilityReadable;
    BOOL workspaceFullReleased = evidenceComplete && !foreground &&
        backgrounded && contentState != 2 && processRunning &&
        !processForeground && processVisibility != 2;
    return @{
        @"sceneClass": scene == nil ? @"" : NSStringFromClass([scene class]),
        @"sceneToken": scene == nil ? @"" :
            [NSString stringWithFormat:@"%p", (__bridge void *)scene],
        @"settingsClass": settings == nil ? @"" :
            NSStringFromClass([settings class]),
        @"settingsToken": settings == nil ? @"" :
            [NSString stringWithFormat:@"%p", (__bridge void *)settings],
        @"clientProcessClass": clientProcess == nil ? @"" :
            NSStringFromClass([clientProcess class]),
        @"clientProcessToken": clientProcess == nil ? @"" :
            [NSString stringWithFormat:@"%p", (__bridge void *)clientProcess],
        @"settingsContractComplete": @(settingsContract),
        @"clientProcessContractComplete": @(processContract),
        @"foregroundReadable": @(foregroundReadable),
        @"foreground": @(foreground),
        @"backgroundedReadable": @(backgroundedReadable),
        @"backgrounded": @(backgrounded),
        @"contentStateReadable": @(contentStateReadable),
        @"contentState": @(contentState),
        @"processRunningReadable": @(processRunningReadable),
        @"processRunning": @(processRunning),
        @"processForegroundReadable": @(processForegroundReadable),
        @"processForeground": @(processForeground),
        @"processVisibilityReadable": @(processVisibilityReadable),
        @"processVisibility": @(processVisibility),
        @"sceneFrameReadable": @(sceneFrameReadable),
        @"sceneFrame": sceneFrameReadable ?
            NSStringFromCGRect(sceneFrame) : @"",
        @"evidenceComplete": @(evidenceComplete),
        @"workspaceFullReleased": @(workspaceFullReleased),
        @"readOnly": @YES
    };
}

id MFMainDisplayIdentity(void) {
    Class coordinatorClass = NSClassFromString(@"SBSceneManagerCoordinator");
    if (!MFEnvironmentObjectGetterContract(
            coordinatorClass, @"mainDisplaySceneManager", YES)) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    id manager = sendObject(
        coordinatorClass,
        NSSelectorFromString(@"mainDisplaySceneManager")
    );
    if (!MFEnvironmentObjectGetterContract(
            [manager class], @"displayIdentity", NO)) {
        return nil;
    }
    return sendObject(manager, NSSelectorFromString(@"displayIdentity"));
}

BOOL MFRegisterSystemGlobalGestureRecognizer(
    UIGestureRecognizer *gestureRecognizer,
    NSDictionary<NSString *, id> **details
) {
    Class managerClass = NSClassFromString(@"_UISystemGestureManager");
    SEL sharedSelector = NSSelectorFromString(@"sharedInstance");
    SEL addSelector = NSSelectorFromString(
        @"addGestureRecognizer:toDisplayWithIdentity:"
    );
    NSString *sharedTypes = MFEnvironmentMethodTypes(
        managerClass, @"sharedInstance", YES);
    NSString *addTypes = MFEnvironmentMethodTypes(
        managerClass,
        @"addGestureRecognizer:toDisplayWithIdentity:",
        NO
    );
    id displayIdentity = MFMainDisplayIdentity();
    BOOL contractComplete = gestureRecognizer != nil &&
        MFEnvironmentObjectGetterContract(
            managerClass, @"sharedInstance", YES) &&
        MFEnvironmentTwoObjectVoidContract(
            managerClass,
            @"addGestureRecognizer:toDisplayWithIdentity:"
        ) && displayIdentity != nil;
    NSMutableDictionary<NSString *, id> *result = [@{
        @"managerClass": managerClass == Nil ? @"" :
            NSStringFromClass(managerClass),
        @"sharedInstanceTypes": sharedTypes ?: @"",
        @"addGestureRecognizerTypes": addTypes ?: @"",
        @"displayIdentityClass": displayIdentity == nil ? @"" :
            NSStringFromClass([displayIdentity class]),
        @"contractComplete": @(contractComplete),
        @"registration": @"_UISystemGestureManager-display-identity",
        @"apiInvocationSucceeded": @NO,
        @"routerObservedTouch": @NO,
        @"routerPostconditionSource":
            @"recognizer-diagnostic-acceptedTouchCount"
    } mutableCopy];
    if (!contractComplete) {
        if (details != NULL) {
            *details = [result copy];
        }
        return NO;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id manager = sendObject(managerClass, sharedSelector);
        if (manager == nil) {
            result[@"managerInstanceAvailable"] = @NO;
            if (details != NULL) {
                *details = [result copy];
            }
            return NO;
        }
        void (*sendVoidWithTwoObjects)(id, SEL, id, id) =
            (void *)objc_msgSend;
        sendVoidWithTwoObjects(
            manager, addSelector, gestureRecognizer, displayIdentity);
        result[@"managerInstanceAvailable"] = @YES;
        result[@"registrationIssued"] = @YES;
        result[@"apiInvocationSucceeded"] = @YES;
        result[@"routerObservedTouch"] = @NO;
        result[@"routerPostconditionSource"] =
            @"recognizer-diagnostic-acceptedTouchCount";
        if (details != NULL) {
            *details = [result copy];
        }
        return YES;
    } @catch (NSException *exception) {
        result[@"registrationIssued"] = @NO;
        result[@"apiInvocationSucceeded"] = @NO;
        result[@"exceptionName"] = exception.name ?: @"";
        result[@"exceptionReason"] = exception.reason ?: @"";
        if (details != NULL) {
            *details = [result copy];
        }
        return NO;
    }
}

MFMainDisplayOrientationResolutionState MFResolveMainDisplayOrientation(
    NSDictionary<NSString *, id> **details
) {
    UIApplication *application = UIApplication.sharedApplication;
    UIScreen *screen = UIScreen.mainScreen;
    NSArray<NSDictionary<NSString *, id> *> *sources = @[
        @{
            @"name": @"UIApplication.activeInterfaceOrientation",
            @"object": application ?: NSNull.null,
            @"selector": @"activeInterfaceOrientation"
        },
        @{
            @"name": @"SpringBoard._frontMostAppOrientation",
            @"object": application ?: NSNull.null,
            @"selector": @"_frontMostAppOrientation"
        },
        @{
            @"name": @"UIScreen._interfaceOrientation",
            @"object": screen ?: NSNull.null,
            @"selector": @"_interfaceOrientation"
        }
    ];
    NSMutableArray<NSDictionary<NSString *, id> *> *sourceDetails =
        [NSMutableArray arrayWithCapacity:sources.count];
    NSMutableArray<NSString *> *acceptedSources = [NSMutableArray array];
    BOOL resolvedLandscape = NO;
    BOOL hasResolvedSample = NO;
    BOOL conflictingSamples = NO;
    BOOL directionalConflict = NO;
    NSInteger primaryOrientation = UIInterfaceOrientationUnknown;

    for (NSDictionary<NSString *, id> *source in sources) {
        id object = source[@"object"] == NSNull.null ? nil : source[@"object"];
        NSString *selectorName = source[@"selector"];
        NSInteger orientation = UIInterfaceOrientationUnknown;
        NSDictionary<NSString *, id> *sampleDetails = nil;
        BOOL valid = MFEnvironmentReadInterfaceOrientation(
            object, selectorName, &orientation, &sampleDetails);
        NSMutableDictionary<NSString *, id> *entry =
            [sampleDetails mutableCopy] ?: [NSMutableDictionary dictionary];
        entry[@"name"] = source[@"name"] ?: @"";
        [sourceDetails addObject:[entry copy]];
        if (!valid) {
            continue;
        }
        BOOL landscape = UIInterfaceOrientationIsLandscape(
            (UIInterfaceOrientation)orientation);
        if (!hasResolvedSample) {
            hasResolvedSample = YES;
            resolvedLandscape = landscape;
            primaryOrientation = orientation;
        } else if (landscape != resolvedLandscape) {
            conflictingSamples = YES;
        }
        if (orientation != primaryOrientation) {
            directionalConflict = YES;
        }
        [acceptedSources addObject:source[@"name"] ?: @""];
    }

    MFMainDisplayOrientationResolutionState state =
        MFMainDisplayOrientationResolutionStateUnresolved;
    if (hasResolvedSample && !conflictingSamples) {
        state = resolvedLandscape
            ? MFMainDisplayOrientationResolutionStateLandscape
            : MFMainDisplayOrientationResolutionStatePortrait;
    }
    if (details != NULL) {
        *details = @{
            @"state": MFMainDisplayOrientationResolutionStateName(state),
            @"stateValue": @(state),
            @"resolved": @(state !=
                MFMainDisplayOrientationResolutionStateUnresolved),
            @"landscape": @(state ==
                MFMainDisplayOrientationResolutionStateLandscape),
            @"primaryOrientation": @(primaryOrientation),
            @"validSourceCount": @(acceptedSources.count),
            @"acceptedSources": [acceptedSources copy],
            @"conflictingSamples": @(conflictingSamples),
            @"directionalConflict": @(directionalConflict),
            @"sources": [sourceDetails copy],
            @"mainThread": @(NSThread.isMainThread),
            @"readOnly": @YES
        };
    }
    return state;
}

static NSInteger MFLastLandscapeMainDisplayOrientation;

NSInteger MFLastLandscapeMainDisplayInterfaceOrientation(void) {
    return MFLastLandscapeMainDisplayOrientation;
}

void MFNoteMainDisplayInterfaceOrientation(NSInteger orientation) {
    if (UIInterfaceOrientationIsLandscape((UIInterfaceOrientation)orientation)) {
        MFLastLandscapeMainDisplayOrientation = orientation;
    }
}

BOOL MFResolveMainDisplayInterfaceOrientation(
    NSInteger *orientation,
    NSDictionary<NSString *, id> **details
) {
    if (orientation != NULL) {
        *orientation = UIInterfaceOrientationUnknown;
    }
    NSDictionary<NSString *, id> *resolutionDetails = nil;
    MFMainDisplayOrientationResolutionState state =
        MFResolveMainDisplayOrientation(&resolutionDetails);
    NSInteger resolvedValue =
        [resolutionDetails[@"primaryOrientation"] integerValue];
    BOOL concrete = state !=
            MFMainDisplayOrientationResolutionStateUnresolved &&
        ![resolutionDetails[@"directionalConflict"] boolValue] &&
        MFSmallWindowInterfaceOrientationIsValid(resolvedValue);
    if (concrete && orientation != NULL) {
        *orientation = resolvedValue;
    }
    if (details != NULL) {
        NSMutableDictionary<NSString *, id> *result =
            [resolutionDetails mutableCopy] ?: [NSMutableDictionary dictionary];
        result[@"exactResolved"] = @(concrete);
        result[@"exactOrientation"] = @(concrete ? resolvedValue :
            UIInterfaceOrientationUnknown);
        *details = [result copy];
    }
    return concrete;
}

MFFrontmostApplicationResolutionState MFResolveFrontmostApplication(
    NSString **bundleIdentifier,
    NSDictionary<NSString *, id> **details
) {
    if (bundleIdentifier != NULL) {
        *bundleIdentifier = @"";
    }
    id application = UIApplication.sharedApplication;
    NSString *getterTypes = MFEnvironmentMethodTypes(
        [application class], @"_accessibilityFrontMostApplication", NO
    );
    BOOL getterContractComplete =
        [getterTypes isEqualToString:@"@16@0:8"];
    BOOL getterInvoked = NO;
    id frontmost = nil;
    NSString *resolvedBundleIdentifier = @"";
    NSString *bundleSelector = @"";
    NSString *bundleSelectorTypes = @"";
    NSString *exceptionName = @"";
    NSString *exceptionReason = @"";
    MFFrontmostApplicationResolutionState state =
        MFFrontmostApplicationResolutionStateUnresolved;
    @try {
        if (getterContractComplete) {
            id (*sendObject)(id, SEL) = (void *)objc_msgSend;
            getterInvoked = YES;
            frontmost = sendObject(
                application,
                NSSelectorFromString(@"_accessibilityFrontMostApplication")
            );
            if (frontmost == nil) {
                state = MFFrontmostApplicationResolutionStateHome;
            } else {
                for (NSString *selectorName in @[
                    @"bundleIdentifier", @"displayIdentifier"
                ]) {
                    NSString *types = MFEnvironmentMethodTypes(
                        [frontmost class], selectorName, NO
                    );
                    if (![types isEqualToString:@"@16@0:8"]) {
                        continue;
                    }
                    id value = sendObject(
                        frontmost, NSSelectorFromString(selectorName)
                    );
                    if ([value isKindOfClass:NSString.class] &&
                        [value length] > 0) {
                        resolvedBundleIdentifier = value;
                        bundleSelector = selectorName;
                        bundleSelectorTypes = types;
                        state =
                            MFFrontmostApplicationResolutionStateApplication;
                        break;
                    }
                }
            }
        }
    } @catch (NSException *exception) {
        state = MFFrontmostApplicationResolutionStateUnresolved;
        exceptionName = exception.name ?: @"";
        exceptionReason = exception.reason ?: @"";
    }
    if (bundleIdentifier != NULL) {
        *bundleIdentifier = resolvedBundleIdentifier;
    }
    if (details != NULL) {
        *details = @{
            @"resolutionState":
                MFFrontmostApplicationResolutionStateName(state),
            @"resolutionStateValue": @(state),
            @"getterTypes": getterTypes ?: @"",
            @"getterContractComplete": @(getterContractComplete),
            @"getterInvoked": @(getterInvoked),
            @"getterReturnedNil": @(getterInvoked && frontmost == nil),
            @"frontmostClass": frontmost == nil ? @"" :
                NSStringFromClass([frontmost class]),
            @"frontmostToken": frontmost == nil ? @"" :
                [NSString stringWithFormat:@"%p", (__bridge void *)frontmost],
            @"bundleSelector": bundleSelector ?: @"",
            @"bundleSelectorTypes": bundleSelectorTypes ?: @"",
            @"bundleIdentifier": resolvedBundleIdentifier ?: @"",
            @"exceptionName": exceptionName,
            @"exceptionReason": exceptionReason,
            @"readOnly": @YES
        };
    }
    return state;
}

NSString *MFFrontmostApplicationBundleIdentifier(void) {
    NSString *bundleIdentifier = @"";
    MFResolveFrontmostApplication(&bundleIdentifier, NULL);
    return bundleIdentifier ?: @"";
}
