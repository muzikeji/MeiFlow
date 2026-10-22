#import "MFSmallWindowOverlayState.h"
#import "../Geometry/MFSmallWindowPresentationMetrics.h"
#import "../../Runtime/MFPrivateABI.h"
#include <stdatomic.h>
#import "../../Runtime/MFConstants.h"
#import "../Geometry/MFSmallWindowInterfaceOrientation.h"

#import <dlfcn.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <math.h>
#include <string.h>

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

