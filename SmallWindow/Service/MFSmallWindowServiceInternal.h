// Shared by MFSmallWindowService.m and MFSmallWindowAdmissionController.m
// (audit D14, 2026-10-22): the constants and helpers the Router slice used
// from the service file. Internal to SmallWindow/Service.
#import <Foundation/Foundation.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "MFSmallWindowOrientationGeometry.h"
#import "QuickReply/Shared/MFPlatformQuickReplyTransport.h"
#import "QuickReply/Shared/MFQuickReplyPlatform.h"
#import "QuickReply/Shared/MFQuickReplyLimits.h"

static NSTimeInterval const
    MFSmallWindowNotificationConversationActivationRetryInterval = 0.25;
static NSUInteger const
    MFSmallWindowNotificationConversationActivationMaximumAttempts = 48;
// Covers the App's ready wait (<= 1.5 s) plus its settle deadline (3 s);
// the contract is spelled out in QuickReply/MFQuickReplyLimits.h (B36).
static NSTimeInterval const
    MFSmallWindowNotificationConversationActivationTimeToLive =
        MFQuickReplyNotificationActivationTimeToLive;
static NSTimeInterval const MFLauncherIntentMaximumAgeSeconds = 10.0;
static NSTimeInterval const MFLauncherIntentRecheckInterval = 0.10;

static inline BOOL MFSmallWindowBundleSupportsConversation(
    NSString *bundleIdentifier
) {
    return MFQuickReplyPlatformFromBundleIdentifier(bundleIdentifier) !=
        MFQuickReplyPlatformUnknown;
}

static inline BOOL MFSmallWindowConversationHandleExists(
    NSString *bundleIdentifier,
    NSString *opaqueHandle
) {
    // Every conversation platform names a notification's conversation by a
    // one-time challenge (Douyin too since 425).
    return opaqueHandle.length > 0 &&
        MFSmallWindowBundleSupportsConversation(bundleIdentifier) &&
        [MFPlatformQuickReplyTransport
            notificationIdentityChallengeExists:opaqueHandle
            bundleIdentifier:bundleIdentifier];
}

static inline NSDictionary<NSString *, id> *MFSmallWindowConversationSnapshot(
    NSString *bundleIdentifier
) {
    return [MFPlatformQuickReplyTransport
        latestSpringBoardSnapshotForBundleIdentifier:bundleIdentifier];
}

static inline id MFSmallWindowInstalledApplicationForBundleIdentifier(
    NSString *bundleIdentifier
) {
    Class controllerClass = NSClassFromString(@"SBApplicationController");
    Method sharedMethod = class_getClassMethod(
        controllerClass, NSSelectorFromString(@"sharedInstance"));
    Method lookupMethod = class_getInstanceMethod(
        controllerClass,
        NSSelectorFromString(@"applicationWithBundleIdentifier:"));
    const char *sharedTypes = sharedMethod == NULL ? NULL :
        method_getTypeEncoding(sharedMethod);
    const char *lookupTypes = lookupMethod == NULL ? NULL :
        method_getTypeEncoding(lookupMethod);
    if (sharedTypes == NULL || lookupTypes == NULL ||
        sharedTypes[0] != '@' || lookupTypes[0] != '@' ||
        method_getNumberOfArguments(sharedMethod) != 2 ||
        method_getNumberOfArguments(lookupMethod) != 3) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id controller = sendObject(
            controllerClass, NSSelectorFromString(@"sharedInstance"));
        id (*sendObjectArgument)(id, SEL, id) = (void *)objc_msgSend;
        return sendObjectArgument(
            controller,
            NSSelectorFromString(@"applicationWithBundleIdentifier:"),
            bundleIdentifier
        );
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

// Audit D1 (2026-10-26): what the bundle-session slices used from the service file.
static NSUInteger const MFSmallWindowMaximumOwnerResolutionRetries = 5;
static NSTimeInterval const MFSmallWindowOwnerResolutionRetryInterval = 0.04;
static NSTimeInterval const MFBootstrapHandoffMaximumDuration = 8.0;
static NSTimeInterval const MFBootstrapHandoffPollInterval = 0.05;
static NSTimeInterval const MFBootstrapHandoffReservationDuration = 10.0;

static inline NSString *MFSmallWindowNativeLayerSignature(
    NSDictionary<NSString *, id> *sessionSnapshot
) {
    NSDictionary<NSString *, id> *readiness =
        [sessionSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
            sessionSnapshot[@"presentationReadiness"] : @{};
    NSArray *layers = [readiness[@"layers"] isKindOfClass:NSArray.class] ?
        readiness[@"layers"] : @[];
    NSMutableArray<NSString *> *contextIdentifiers = [NSMutableArray array];
    for (id candidate in layers) {
        if (![candidate isKindOfClass:NSDictionary.class]) {
            continue;
        }
        NSDictionary *values = [candidate[@"values"]
            isKindOfClass:NSDictionary.class] ? candidate[@"values"] : @{};
        NSDictionary *context = [values[@"contextID"]
            isKindOfClass:NSDictionary.class] ? values[@"contextID"] : @{};
        NSNumber *value = [context[@"value"] isKindOfClass:NSNumber.class] ?
            context[@"value"] : nil;
        if ([context[@"available"] boolValue] && value != nil) {
            [contextIdentifiers addObject:value.stringValue];
        }
    }
    [contextIdentifiers sortUsingSelector:@selector(compare:)];
    return contextIdentifiers.count == 0 ? @"" :
        [contextIdentifiers componentsJoinedByString:@","];
}

static inline NSDictionary<NSString *, id> *MFSmallWindowClientGeometryWitness(
    id<MFHostedSceneSession> session,
    NSString *bundleIdentifier,
    MFSmallWindowOrientationAspect requiredAspect
) {
    NSDictionary<NSString *, id> *sample =
        [MFSceneStateBridge latestForegroundState] ?: @{};
    NSString *sampleBundle = [sample[@"bundleIdentifier"]
        isKindOfClass:NSString.class] ? sample[@"bundleIdentifier"] : @"";
    NSString *sampleScene = [sample[@"sceneIdentifier"]
        isKindOfClass:NSString.class] ? sample[@"sceneIdentifier"] : @"";
    NSString *expectedScene =
        [session respondsToSelector:@selector(sceneIdentifierValue)] ?
            session.sceneIdentifierValue : @"";
    NSDate *receivedAt = [sample[@"receivedAt"] isKindOfClass:NSDate.class] ?
        sample[@"receivedAt"] : nil;
    NSTimeInterval receiveAge = receivedAt == nil ? DBL_MAX :
        -receivedAt.timeIntervalSinceNow;
    NSInteger interfaceOrientation =
        [sample[@"interfaceOrientation"] integerValue];
    BOOL orientationMatches = requiredAspect ==
            MFSmallWindowOrientationAspectLandscape ?
        UIInterfaceOrientationIsLandscape(
            (UIInterfaceOrientation)interfaceOrientation) :
        (requiredAspect == MFSmallWindowOrientationAspectPortrait &&
         UIInterfaceOrientationIsPortrait(
            (UIInterfaceOrientation)interfaceOrientation));
    MFSmallWindowOrientationSize clientSize = {
        [sample[@"width"] doubleValue],
        [sample[@"height"] doubleValue]
    };
    BOOL boundsMatch = MFSmallWindowOrientationAspectMatchesSize(
        requiredAspect, clientSize);
    BOOL exactIdentity = bundleIdentifier.length > 0 &&
        [sampleBundle isEqualToString:bundleIdentifier] &&
        expectedScene.length > 0 &&
        [sampleScene isEqualToString:expectedScene];
    BOOL fresh = isfinite(receiveAge) && receiveAge >= 0.0 &&
        receiveAge <= 2.0;
    BOOL windowGeometryReady = [sample[@"active"] boolValue] &&
        exactIdentity && boundsMatch;
    // The target UIWindow bounds are the rendered client coordinate space.
    // UIWindowScene.interfaceOrientation may lag that geometry while a Scene
    // is hosted by an external presenter (observed on iOS 17 as 852x393 with
    // interfaceOrientation still reporting portrait).  Keep the semantic
    // orientation as diagnostics, but never reject an exact active Scene whose
    // native window bounds already match the target App aspect.
    BOOL ready = windowGeometryReady;
    return @{
        @"ready": @(ready),
        @"windowGeometryReady": @(windowGeometryReady),
        @"active": @([sample[@"active"] boolValue]),
        @"exactIdentity": @(exactIdentity),
        @"fresh": @(fresh),
        @"receiveAgeSeconds": isfinite(receiveAge) ? @(receiveAge) : @(-1),
        @"expectedSceneIdentifier": expectedScene,
        @"sampleSceneIdentifier": sampleScene,
        @"interfaceOrientation": @(interfaceOrientation),
        @"orientationMatches": @(orientationMatches),
        @"orientationIsAdvisory": @YES,
        @"geometryAuthority": @"exact-active-window-bounds",
        @"boundsMatches": @(boundsMatch),
        @"width": sample[@"width"] ?: @0,
        @"height": sample[@"height"] ?: @0,
        @"geometryGeneration": sample[@"geometryGeneration"] ?: @0
    };
}
