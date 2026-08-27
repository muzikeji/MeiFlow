#import "MFInterprocessBridgeCore.h"

#import <CommonCrypto/CommonDigest.h>
#import <CommonCrypto/CommonHMAC.h>
#import <dlfcn.h>
#include <math.h>
#include <stdlib.h>

static CFStringRef const MFBridgePortName = CFSTR("com.xcode.meiflow.ipc");
static CFStringRef const MFBridgeEventNotificationName =
    CFSTR("com.xcode.meiflow.barrage-event");
static CFStringRef const MFInterprocessKeyboardStateNotificationName =
    CFSTR("com.xcode.meiflow.keyboard-state");
static const CFIndex MFBridgeFetchEventsMessageID = 1;
static const CFIndex MFBridgePublishForegroundStateMessageID = 2;
static const CFIndex MFBridgeFetchKeyboardStateMessageID = 3;
static const CFIndex MFBridgePublishKeyboardFrameMessageID = 4;
static const CFIndex MFBridgeFetchConversationDiagnosticKeyMessageID = 5;
static const CFIndex MFBridgeCompareConversationDiagnosticMessageID = 6;
static const CFIndex MFBridgeMaximumForegroundStatePayloadBytes = 4096;
static const NSTimeInterval MFBridgePayloadLifetime = 3.0;
static const NSUInteger MFBridgeMaximumBufferedEvents = 40;

static CFMessagePortRef MFBridgeServerPort;
static CFRunLoopSourceRef MFBridgeServerSource;
static NSMutableArray<NSDictionary<NSString *, id> *> *MFBridgeBufferedEvents;
static uint64_t MFBridgeNextSequence;
static MFInterprocessEventHandler MFBridgeClientEventHandler;
static MFInterprocessClientEligibilityHandler MFInterprocessClientEligibilityHandlerBlock;
static void *MFBridgeLibSandyHandle;
static BOOL MFBridgeClientProfileApplied;
// Dynamic loading/profile application must not run while the bridge state
// lock is held. It can enter dyld/libSandy and re-enter injected code.
static BOOL MFBridgeClientProfileApplying;
static BOOL MFBridgeClientStarted;
static dispatch_queue_t MFBridgeClientFetchQueue;
static uint64_t MFBridgeClientLastSequence;
static NSUInteger MFBridgeExpiredEventCountTotal;
static NSUInteger MFBridgeOverflowEventCountTotal;
static NSUInteger MFBridgeClientIPCFailureCount;
static NSDictionary<NSString *, id> *MFBridgeLatestForegroundState;
static dispatch_queue_t MFBridgeClientStateQueue;
static NSDictionary<NSString *, id> *MFBridgeLatestKeyboardState;
static NSString *MFInterprocessKeyboardServerIdentifier;
static NSDictionary<NSString *, id> *MFBridgeClientLatestKeyboardState;
static dispatch_queue_t MFInterprocessKeyboardClientFetchQueue;
static NSString *MFInterprocessKeyboardClientBundleIdentifier;
static BOOL MFInterprocessKeyboardClientStarted;
static NSData *MFBridgeConversationDiagnosticFingerprintKey;
static NSString *MFBridgeConversationDiagnosticServerIdentifier;
static NSString *MFBridgeConversationDiagnosticClientPlatform;
static NSMutableDictionary<NSString *, NSDictionary<NSString *, id> *> *
    MFBridgeConversationDiagnosticThreads;

NSNotificationName const MFInterprocessForegroundStateDidChangeNotification =
    @"com.xcode.meiflow.foreground-state.changed";
NSNotificationName const
    MFInterprocessKeyboardExternalizationStateDidChangeNotification =
        @"com.xcode.meiflow.keyboard-state.changed";
NSNotificationName const MFInterprocessKeyboardFrameDidChangeNotification =
    @"com.xcode.meiflow.keyboard-frame.changed";
NSNotificationName const MFInterprocessKeyboardDismissalRequestedNotification =
    @"com.xcode.meiflow.keyboard-dismiss.requested";
static CFStringRef const MFInterprocessKeyboardDismissDarwinNotificationName =
    CFSTR("com.xcode.meiflow.keyboard-dismiss");

static const NSTimeInterval MFBridgeForegroundMaximumCaptureAge = 2.0;
static const NSTimeInterval MFBridgeForegroundMaximumFutureSkew = 0.5;
static const double MFBridgeForegroundMaximumDimension = 10000.0;
static const NSTimeInterval MFInterprocessKeyboardMaximumFutureSkew = 0.5;
static const NSTimeInterval MFBridgeConversationDiagnosticThreadTTL = 120.0;

static NSString *MFBridgeConversationDiagnosticPlatform(
    NSString *bundleIdentifier,
    NSString *processName,
    NSString *version,
    NSString *build
) {
    if ([bundleIdentifier isEqualToString:@"com.tencent.mqq"] &&
        [processName isEqualToString:@"QQ"] &&
        [version isEqualToString:@"9.3.35"] &&
        [build isEqualToString:@"9.3.35.609"]) {
        return @"qq";
    }
    if ([bundleIdentifier isEqualToString:@"com.ss.iphone.ugc.Aweme"] &&
        [processName isEqualToString:@"Aweme"] &&
        [version isEqualToString:@"39.9.0"] &&
        [build isEqualToString:@"399017"]) {
        return @"douyin";
    }
    return nil;
}

static BOOL MFBridgeConversationDiagnosticCandidateString(
    NSString *candidate
) {
    return [candidate isKindOfClass:NSString.class] &&
        candidate.length > 0 && candidate.length <= 512 &&
        [candidate lengthOfBytesUsingEncoding:NSUTF8StringEncoding] <= 1024 &&
        [candidate rangeOfCharacterFromSet:
            NSCharacterSet.controlCharacterSet].location == NSNotFound;
}

static NSDictionary<NSString *, id> *
MFBridgeConversationDiagnosticRelationship(
    NSString *threadIdentifier,
    NSString *candidate
) {
    if (!MFBridgeConversationDiagnosticCandidateString(threadIdentifier) ||
        !MFBridgeConversationDiagnosticCandidateString(candidate)) {
        return nil;
    }
    BOOL exact = [threadIdentifier isEqualToString:candidate];
    BOOL threadHasPrefix = candidate.length >= 4 &&
        [threadIdentifier hasPrefix:candidate];
    BOOL threadHasSuffix = candidate.length >= 4 &&
        [threadIdentifier hasSuffix:candidate];
    BOOL threadContains = candidate.length >= 4 &&
        [threadIdentifier containsString:candidate];
    BOOL candidateContainsThread = threadIdentifier.length >= 4 &&
        [candidate containsString:threadIdentifier];
    return @{
        @"exact": @(exact),
        @"sameLength": @(threadIdentifier.length == candidate.length),
        @"threadHasPrefix": @(threadHasPrefix),
        @"threadHasSuffix": @(threadHasSuffix),
        @"threadContains": @(threadContains),
        @"candidateContainsThread": @(candidateContainsThread),
        @"candidateLength": @(candidate.length),
        @"threadLength": @(threadIdentifier.length)
    };
}

typedef int (*MFLibSandyApplyProfileFunction)(const char *profileName);

static BOOL MFBridgeBooleanNumberIsValid(NSNumber *value) {
    if (![value isKindOfClass:NSNumber.class]) {
        return NO;
    }
    double numericValue = value.doubleValue;
    return isfinite(numericValue) &&
        (numericValue == 0.0 || numericValue == 1.0);
}

static BOOL MFBridgeDimensionNumberIsValid(NSNumber *value) {
    if (![value isKindOfClass:NSNumber.class]) {
        return NO;
    }
    double numericValue = value.doubleValue;
    return isfinite(numericValue) && numericValue >= 0.0 &&
        numericValue <= MFBridgeForegroundMaximumDimension;
}

static BOOL MFBridgeUnsignedGenerationNumberIsValid(NSNumber *value) {
    if (![value isKindOfClass:NSNumber.class]) {
        return NO;
    }
    double numericValue = value.doubleValue;
    return isfinite(numericValue) && numericValue >= 1.0 &&
        numericValue <= 9007199254740991.0 &&
        floor(numericValue) == numericValue;
}

NSDictionary<NSString *, id> *MFInterprocessAcceptedForegroundStateCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> *previousState,
    NSDate *receivedAt
) {
    if (![candidate isKindOfClass:NSDictionary.class] ||
        ![receivedAt isKindOfClass:NSDate.class]) {
        return nil;
    }

    NSString *bundleIdentifier =
        [candidate[@"bundleIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"bundleIdentifier"] : nil;
    NSString *sceneIdentifier =
        [candidate[@"sceneIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"sceneIdentifier"] : nil;
    NSNumber *active = candidate[@"active"];
    NSNumber *landscape = candidate[@"landscape"];
    NSNumber *interfaceOrientation = candidate[@"interfaceOrientation"];
    NSNumber *width = candidate[@"width"];
    NSNumber *height = candidate[@"height"];
    NSNumber *geometryGeneration = candidate[@"geometryGeneration"];
    NSDate *capturedAt =
        [candidate[@"capturedAt"] isKindOfClass:NSDate.class]
            ? candidate[@"capturedAt"] : nil;
    if (bundleIdentifier.length == 0 || bundleIdentifier.length > 255 ||
        [bundleIdentifier rangeOfCharacterFromSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet].location !=
                NSNotFound ||
        !MFBridgeBooleanNumberIsValid(active) ||
        !MFBridgeBooleanNumberIsValid(landscape) ||
        ![interfaceOrientation isKindOfClass:NSNumber.class] ||
        !MFBridgeDimensionNumberIsValid(width) ||
        !MFBridgeDimensionNumberIsValid(height) ||
        !MFBridgeUnsignedGenerationNumberIsValid(geometryGeneration) ||
        capturedAt == nil) {
        return nil;
    }

    NSTimeInterval captureAge = [receivedAt timeIntervalSinceDate:capturedAt];
    if (!isfinite(captureAge) ||
        captureAge < -MFBridgeForegroundMaximumFutureSkew ||
        captureAge > MFBridgeForegroundMaximumCaptureAge) {
        return nil;
    }

    BOOL isActive = active.boolValue;
    BOOL isLandscape = landscape.boolValue;
    double orientationNumericValue = interfaceOrientation.doubleValue;
    if (!isfinite(orientationNumericValue) ||
        floor(orientationNumericValue) != orientationNumericValue ||
        orientationNumericValue < 0.0 || orientationNumericValue > 4.0) {
        return nil;
    }
    NSInteger orientationValue = (NSInteger)orientationNumericValue;
    double widthValue = width.doubleValue;
    double heightValue = height.doubleValue;
    if (isActive) {
        BOOL orientationLandscape = orientationValue == 3 ||
            orientationValue == 4;
        BOOL orientationPortrait = orientationValue == 1 ||
            orientationValue == 2;
        if (sceneIdentifier.length == 0 || sceneIdentifier.length > 512 ||
            [sceneIdentifier rangeOfCharacterFromSet:
                NSCharacterSet.whitespaceAndNewlineCharacterSet].location !=
                    NSNotFound ||
            widthValue <= 0.0 || heightValue <= 0.0 ||
            isLandscape != (widthValue > heightValue) ||
            (!orientationLandscape && !orientationPortrait)) {
            return nil;
        }
    } else if (sceneIdentifier.length != 0 || orientationValue != 0 ||
            isLandscape || widthValue != 0.0 || heightValue != 0.0) {
        return nil;
    }

    NSDate *previousDate =
        [previousState[@"capturedAt"] isKindOfClass:NSDate.class]
            ? previousState[@"capturedAt"] : nil;
    if (previousDate != nil &&
        [capturedAt compare:previousDate] == NSOrderedAscending) {
        return nil;
    }
    NSString *previousBundle =
        [previousState[@"bundleIdentifier"] isKindOfClass:NSString.class]
            ? previousState[@"bundleIdentifier"] : @"";
    if (!isActive &&
        (previousBundle.length == 0 ||
         ![previousBundle isEqualToString:bundleIdentifier])) {
        return nil;
    }

    return @{
        @"bundleIdentifier": bundleIdentifier,
        @"sceneIdentifier": sceneIdentifier ?: @"",
        @"active": @(isActive),
        @"landscape": @(isLandscape),
        @"interfaceOrientation": @(orientationValue),
        @"width": @(widthValue),
        @"height": @(heightValue),
        @"geometryGeneration": geometryGeneration,
        @"capturedAt": capturedAt,
        @"receivedAt": receivedAt
    };
}

BOOL MFInterprocessForegroundStateSemanticallyEqual(
    NSDictionary<NSString *, id> *first,
    NSDictionary<NSString *, id> *second
) {
    if (![first isKindOfClass:NSDictionary.class] ||
        ![second isKindOfClass:NSDictionary.class]) {
        return NO;
    }
    NSString *firstBundle =
        [first[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
            first[@"bundleIdentifier"] : @"";
    NSString *secondBundle =
        [second[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
            second[@"bundleIdentifier"] : @"";
    NSString *firstScene =
        [first[@"sceneIdentifier"] isKindOfClass:NSString.class] ?
            first[@"sceneIdentifier"] : @"";
    NSString *secondScene =
        [second[@"sceneIdentifier"] isKindOfClass:NSString.class] ?
            second[@"sceneIdentifier"] : @"";
    return [firstBundle isEqualToString:secondBundle] &&
        [firstScene isEqualToString:secondScene] &&
        [first[@"active"] boolValue] == [second[@"active"] boolValue] &&
        [first[@"landscape"] boolValue] ==
            [second[@"landscape"] boolValue] &&
        [first[@"interfaceOrientation"] integerValue] ==
            [second[@"interfaceOrientation"] integerValue] &&
        [first[@"width"] doubleValue] ==
            [second[@"width"] doubleValue] &&
        [first[@"height"] doubleValue] ==
            [second[@"height"] doubleValue] &&
        [first[@"geometryGeneration"] unsignedLongLongValue] ==
            [second[@"geometryGeneration"] unsignedLongLongValue];
}

NSDictionary<NSString *, id> *
MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> *previousState,
    NSDate *receivedAt
) {
    if (![candidate isKindOfClass:NSDictionary.class] ||
        ![receivedAt isKindOfClass:NSDate.class]) {
        return nil;
    }
    NSString *bundleIdentifier =
        [candidate[@"bundleIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"bundleIdentifier"] : nil;
    NSString *sceneIdentifier =
        [candidate[@"sceneIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"sceneIdentifier"] : nil;
    NSString *serverIdentifier =
        [candidate[@"serverIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"serverIdentifier"] : nil;
    NSNumber *active = candidate[@"active"];
    NSNumber *generation = candidate[@"generation"];
    NSDate *publishedAt =
        [candidate[@"publishedAt"] isKindOfClass:NSDate.class]
            ? candidate[@"publishedAt"] : nil;
    double generationValue = [generation isKindOfClass:NSNumber.class]
        ? generation.doubleValue : NAN;
    BOOL bundleValid = bundleIdentifier != nil &&
        bundleIdentifier.length <= 255 &&
        [bundleIdentifier rangeOfCharacterFromSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet].location ==
                NSNotFound;
    BOOL sceneValid = sceneIdentifier != nil &&
        sceneIdentifier.length <= 512 &&
        [sceneIdentifier rangeOfCharacterFromSet:
            NSCharacterSet.newlineCharacterSet].location == NSNotFound;
    if (!bundleValid || !sceneValid || serverIdentifier.length == 0 ||
        serverIdentifier.length > 128 ||
        !MFBridgeBooleanNumberIsValid(active) ||
        ![generation isKindOfClass:NSNumber.class] ||
        !isfinite(generationValue) || generationValue < 0.0 ||
        generationValue > 9007199254740991.0 ||
        floor(generationValue) != generationValue || publishedAt == nil) {
        return nil;
    }
    NSTimeInterval futureSkew = [publishedAt timeIntervalSinceDate:receivedAt];
    if (!isfinite(futureSkew) ||
        futureSkew > MFInterprocessKeyboardMaximumFutureSkew) {
        return nil;
    }
    if (active.boolValue) {
        if (bundleIdentifier.length == 0 || sceneIdentifier.length == 0) {
            return nil;
        }
    } else if (sceneIdentifier.length != 0) {
        return nil;
    }

    NSNumber *previousGeneration =
        [previousState[@"generation"] isKindOfClass:NSNumber.class]
            ? previousState[@"generation"] : nil;
    NSString *previousServerIdentifier =
        [previousState[@"serverIdentifier"] isKindOfClass:NSString.class]
            ? previousState[@"serverIdentifier"] : @"";
    if (previousGeneration != nil &&
        [previousServerIdentifier isEqualToString:serverIdentifier] &&
        generation.unsignedLongLongValue <=
            previousGeneration.unsignedLongLongValue) {
        return nil;
    }
    return @{
        @"bundleIdentifier": bundleIdentifier,
        @"sceneIdentifier": sceneIdentifier,
        @"serverIdentifier": serverIdentifier,
        @"active": @(active.boolValue),
        @"generation": @(generation.unsignedLongLongValue),
        @"publishedAt": publishedAt,
        @"receivedAt": receivedAt
    };
}

NSDictionary<NSString *, id> *MFInterprocessAcceptedKeyboardFrameCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> *keyboardState,
    NSDate *receivedAt
) {
    if (![candidate isKindOfClass:NSDictionary.class] ||
        ![keyboardState[@"active"] boolValue]) {
        return nil;
    }
    NSString *bundleIdentifier =
        [candidate[@"bundleIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"bundleIdentifier"] : @"";
    NSString *sceneIdentifier =
        [candidate[@"sceneIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"sceneIdentifier"] : @"";
    NSString *serverIdentifier =
        [candidate[@"serverIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"serverIdentifier"] : @"";
    NSNumber *generation = candidate[@"generation"];
    NSNumber *visible = candidate[@"visible"];
    NSNumber *x = candidate[@"x"];
    NSNumber *y = candidate[@"y"];
    NSNumber *width = candidate[@"width"];
    NSNumber *height = candidate[@"height"];
    NSNumber *duration = candidate[@"duration"];
    NSNumber *curve = candidate[@"curve"];
    NSDate *capturedAt =
        [candidate[@"capturedAt"] isKindOfClass:NSDate.class]
            ? candidate[@"capturedAt"] : nil;
    if (![x isKindOfClass:NSNumber.class] ||
        ![y isKindOfClass:NSNumber.class] ||
        ![width isKindOfClass:NSNumber.class] ||
        ![height isKindOfClass:NSNumber.class]) {
        return nil;
    }
    NSArray<NSNumber *> *geometry = @[x, y, width, height];
    for (NSNumber *number in geometry) {
        if (![number isKindOfClass:NSNumber.class] ||
            !isfinite(number.doubleValue) ||
            fabs(number.doubleValue) > MFBridgeForegroundMaximumDimension) {
            return nil;
        }
    }
    double generationValue = [generation isKindOfClass:NSNumber.class]
        ? generation.doubleValue : NAN;
    NSTimeInterval captureAge = capturedAt == nil ? INFINITY :
        [receivedAt timeIntervalSinceDate:capturedAt];
    if (![bundleIdentifier isEqualToString:
            keyboardState[@"bundleIdentifier"]] ||
        ![sceneIdentifier isEqualToString:
            keyboardState[@"sceneIdentifier"]] ||
        ![serverIdentifier isEqualToString:
            keyboardState[@"serverIdentifier"]] ||
        !isfinite(generationValue) || generationValue < 0.0 ||
        floor(generationValue) != generationValue ||
        generation.unsignedLongLongValue !=
            [keyboardState[@"generation"] unsignedLongLongValue] ||
        !MFBridgeBooleanNumberIsValid(visible) ||
        ![duration isKindOfClass:NSNumber.class] ||
        !isfinite(duration.doubleValue) || duration.doubleValue < 0.0 ||
        duration.doubleValue > 5.0 ||
        ![curve isKindOfClass:NSNumber.class] ||
        !isfinite(curve.doubleValue) ||
        floor(curve.doubleValue) != curve.doubleValue ||
        curve.integerValue < 0 || curve.integerValue > 10 ||
        width.doubleValue < 0.0 || height.doubleValue < 0.0 ||
        !isfinite(captureAge) ||
        captureAge < -MFInterprocessKeyboardMaximumFutureSkew ||
        captureAge > MFBridgeForegroundMaximumCaptureAge) {
        return nil;
    }
    return @{
        @"bundleIdentifier": bundleIdentifier,
        @"sceneIdentifier": sceneIdentifier,
        @"visible": @(visible.boolValue),
        @"x": @(x.doubleValue),
        @"y": @(y.doubleValue),
        @"width": @(width.doubleValue),
        @"height": @(height.doubleValue),
        @"duration": @(duration.doubleValue),
        @"curve": @(curve.integerValue),
        @"generation": @(generation.unsignedLongLongValue),
        @"capturedAt": capturedAt,
        @"receivedAt": receivedAt
    };
}

static NSUInteger MFBridgeRemoveExpiredEventsLocked(void) {
    NSDate *now = [NSDate date];
    NSIndexSet *expiredIndexes = [MFBridgeBufferedEvents
        indexesOfObjectsPassingTest:^BOOL(NSDictionary<NSString *,id> *event,
                                          __unused NSUInteger index,
                                          __unused BOOL *stop) {
            NSDate *expiration = event[@"bridgeExpiration"];
            return ![expiration isKindOfClass:NSDate.class] ||
                [expiration compare:now] != NSOrderedDescending;
        }];
    if (expiredIndexes.count > 0) {
        [MFBridgeBufferedEvents removeObjectsAtIndexes:expiredIndexes];
    }
    return expiredIndexes.count;
}

static BOOL MFBridgeEnsureClientProfileApplied(void) {
    BOOL shouldApply = NO;
    @synchronized (MFInterprocessBridgeCore.class) {
        if (MFBridgeClientProfileApplied) {
            return YES;
        }
        if (MFBridgeClientProfileApplying) {
            return NO;
        }
        MFBridgeClientProfileApplying = YES;
        shouldApply = YES;
    }
    if (!shouldApply) {
        return NO;
    }

    // Keep dynamic loading and profile application outside the bridge state
    // lock. dyld/libSandy may execute constructors or re-enter injected code.
    void *loadedHandle = NULL;
    MFLibSandyApplyProfileFunction applyProfile = NULL;
    int result = -1;
    @synchronized (MFInterprocessBridgeCore.class) {
        loadedHandle = MFBridgeLibSandyHandle;
    }
    NSMutableArray<NSString *> *candidatePaths = [NSMutableArray array];
    if (loadedHandle == NULL) {
        Dl_info imageInfo = {0};
        if (dladdr((const void *)&MFBridgeEnsureClientProfileApplied,
                   &imageInfo) != 0 &&
            imageInfo.dli_fname != NULL) {
            NSString *imagePath = [NSString stringWithUTF8String:
                imageInfo.dli_fname];
            NSString *usrLibDirectory =
                [[imagePath stringByDeletingLastPathComponent]
                    stringByDeletingLastPathComponent];
            [candidatePaths addObject:[usrLibDirectory
                stringByAppendingPathComponent:@"libsandy.dylib"]];
        }
        [candidatePaths addObject:@"/usr/lib/libsandy.dylib"];

        for (NSString *candidatePath in candidatePaths) {
            loadedHandle = dlopen(candidatePath.fileSystemRepresentation,
                                   RTLD_NOW | RTLD_LOCAL);
            if (loadedHandle != NULL) {
                break;
            }
        }
    }
    applyProfile = loadedHandle == NULL ? NULL :
        (MFLibSandyApplyProfileFunction)dlsym(
            loadedHandle, "libSandy_applyProfile");
    result = applyProfile == NULL ? -1 : applyProfile("MeiFlow");
    BOOL applied = applyProfile != NULL && result == 0;

    @synchronized (MFInterprocessBridgeCore.class) {
        if (loadedHandle != NULL) {
            MFBridgeLibSandyHandle = loadedHandle;
        }
        MFBridgeClientProfileApplied = applied;
        MFBridgeClientProfileApplying = NO;
    }
    if (loadedHandle == NULL) {
        NSLog(@"[MeiFlow] bridge event=libsandy-load-failed error=%s",
              dlerror());
    } else if (applyProfile == NULL) {
        NSLog(@"[MeiFlow] bridge event=libsandy-symbol-missing error=%s",
              dlerror());
    } else {
        NSLog(@"[MeiFlow] bridge event=libsandy-profile result=%d process=%@",
              result,
              NSProcessInfo.processInfo.processName);
    }
    return applied;
}

static CFDataRef MFBridgeServerCallback(__unused CFMessagePortRef local,
                                        SInt32 messageID,
                                        CFDataRef data,
                                        __unused void *info) {
    if (messageID == MFBridgeCompareConversationDiagnosticMessageID) {
        if (data == NULL ||
            CFDataGetLength(data) >
                MFBridgeMaximumForegroundStatePayloadBytes) {
            return NULL;
        }
        id decoded = [NSPropertyListSerialization
            propertyListWithData:(__bridge NSData *)data
                         options:NSPropertyListImmutable
                          format:NULL
                           error:NULL];
        if (![decoded isKindOfClass:NSDictionary.class] ||
            [(NSDictionary *)decoded count] != 5) {
            return NULL;
        }
        NSDictionary<NSString *, id> *request = decoded;
        NSString *platform = MFBridgeConversationDiagnosticPlatform(
            request[@"bundleIdentifier"], request[@"processName"],
            request[@"bundleVersion"], request[@"bundleBuild"]);
        NSDictionary<NSString *, NSString *> *candidates =
            request[@"candidates"];
        if (platform.length == 0 ||
            ![candidates isKindOfClass:NSDictionary.class] ||
            candidates.count == 0 || candidates.count > 8) {
            return NULL;
        }
        for (id key in candidates) {
            if (![key isKindOfClass:NSString.class] ||
                [(NSString *)key length] == 0 ||
                [(NSString *)key length] > 64 ||
                !MFBridgeConversationDiagnosticCandidateString(
                    candidates[key])) {
                return NULL;
            }
        }
        NSDictionary<NSString *, id> *threadRecord = nil;
        @synchronized (MFInterprocessBridgeCore.class) {
            threadRecord = [MFBridgeConversationDiagnosticThreads[platform]
                copy];
        }
        NSString *threadIdentifier = threadRecord[@"threadIdentifier"];
        NSDate *capturedAt = threadRecord[@"capturedAt"];
        NSTimeInterval age = [capturedAt isKindOfClass:NSDate.class] ?
            -[capturedAt timeIntervalSinceNow] : INFINITY;
        BOOL threadAvailable =
            MFBridgeConversationDiagnosticCandidateString(threadIdentifier) &&
            isfinite(age) && age >= 0.0 &&
            age <= MFBridgeConversationDiagnosticThreadTTL;
        NSMutableDictionary<NSString *, id> *relationships =
            [NSMutableDictionary dictionary];
        if (threadAvailable) {
            for (NSString *key in candidates) {
                NSDictionary *relationship =
                    MFBridgeConversationDiagnosticRelationship(
                        threadIdentifier, candidates[key]);
                if (relationship != nil) {
                    relationships[key] = relationship;
                }
            }
        }
        NSString *threadFingerprint = threadAvailable ?
            [MFInterprocessBridgeCore
                conversationDiagnosticFingerprintForCandidate:
                    threadIdentifier] : nil;
        NSDictionary *response = @{
            @"platform": platform,
            @"threadAvailable": @(threadAvailable),
            @"threadFingerprint": threadFingerprint ?: @"",
            @"relationships": relationships
        };
        NSData *reply = [NSPropertyListSerialization
            dataWithPropertyList:response
                          format:NSPropertyListBinaryFormat_v1_0
                         options:0
                           error:NULL];
        NSLog(@"[MeiFlow] conversation-diagnostic event=candidates-compared platform=%@ threadAvailable=%d candidateCount=%lu rawValueLogged=0 identityLogged=0 contentCaptured=0",
              platform,
              threadAvailable,
              (unsigned long)candidates.count);
        return reply.length == 0 ? NULL : CFBridgingRetain(reply);
    }
    if (messageID == MFBridgeFetchConversationDiagnosticKeyMessageID) {
        if (data == NULL ||
            CFDataGetLength(data) >
                MFBridgeMaximumForegroundStatePayloadBytes) {
            return NULL;
        }
        id decoded = [NSPropertyListSerialization
            propertyListWithData:(__bridge NSData *)data
                         options:NSPropertyListImmutable
                          format:NULL
                           error:NULL];
        if (![decoded isKindOfClass:NSDictionary.class] ||
            [(NSDictionary *)decoded count] != 4) {
            return NULL;
        }
        NSDictionary<NSString *, id> *request = decoded;
        NSString *bundleIdentifier = request[@"bundleIdentifier"];
        NSString *processName = request[@"processName"];
        NSString *version = request[@"bundleVersion"];
        NSString *build = request[@"bundleBuild"];
        NSString *platform = MFBridgeConversationDiagnosticPlatform(
            bundleIdentifier, processName, version, build
        );
        if (platform.length == 0 ||
            MFBridgeConversationDiagnosticFingerprintKey.length != 32 ||
            MFBridgeConversationDiagnosticServerIdentifier.length != 36) {
            return NULL;
        }
        NSData *reply = [NSPropertyListSerialization
            dataWithPropertyList:@{
                @"platform": platform,
                @"serverIdentifier":
                    MFBridgeConversationDiagnosticServerIdentifier,
                @"fingerprintKey":
                    MFBridgeConversationDiagnosticFingerprintKey
            }
                          format:NSPropertyListBinaryFormat_v1_0
                         options:0
                           error:NULL];
        NSLog(@"[MeiFlow] conversation-diagnostic event=key-issued platform=%@ keyLogged=0 identityLogged=0 contentCaptured=0",
              platform);
        return reply.length == 0 ? NULL : CFBridgingRetain(reply);
    }
    if (messageID == MFBridgePublishKeyboardFrameMessageID) {
        if (data == NULL ||
            CFDataGetLength(data) > MFBridgeMaximumForegroundStatePayloadBytes) {
            return NULL;
        }
        id decoded = [NSPropertyListSerialization
            propertyListWithData:(__bridge NSData *)data
                         options:NSPropertyListImmutable
                          format:NULL
                           error:NULL];
        NSDictionary<NSString *, id> *accepted = nil;
        @synchronized (MFInterprocessBridgeCore.class) {
            accepted = MFInterprocessAcceptedKeyboardFrameCandidate(
                decoded,
                MFBridgeLatestKeyboardState,
                [NSDate date]
            );
        }
        if (accepted != nil) {
            [[NSNotificationCenter defaultCenter]
                postNotificationName:MFInterprocessKeyboardFrameDidChangeNotification
                              object:MFInterprocessBridgeCore.class
                            userInfo:accepted];
            NSLog(@"[MeiFlow] bridge event=keyboard-frame bundle=%@ visible=%@ frame={%@,%@,%@,%@} generation=%@",
                  accepted[@"bundleIdentifier"],
                  [accepted[@"visible"] boolValue] ? @"yes" : @"no",
                  accepted[@"x"], accepted[@"y"], accepted[@"width"],
                  accepted[@"height"], accepted[@"generation"]);
        }
        return NULL;
    }
    if (messageID == MFBridgeFetchKeyboardStateMessageID) {
        NSDictionary<NSString *, id> *state = nil;
        @synchronized (MFInterprocessBridgeCore.class) {
            state = [MFBridgeLatestKeyboardState copy];
        }
        NSData *reply = state.count == 0 ? nil :
            [NSPropertyListSerialization dataWithPropertyList:state
                format:NSPropertyListBinaryFormat_v1_0
                options:0
                error:NULL];
        return reply.length == 0 ? NULL : CFBridgingRetain(reply);
    }
    if (messageID == MFBridgePublishForegroundStateMessageID) {
        if (data == NULL ||
            CFDataGetLength(data) > MFBridgeMaximumForegroundStatePayloadBytes) {
            return NULL;
        }
        id decoded = data == NULL ? nil : [NSPropertyListSerialization
            propertyListWithData:(__bridge NSData *)data
                         options:NSPropertyListImmutable
                          format:NULL
                           error:NULL];
        if (![decoded isKindOfClass:NSDictionary.class]) {
            return NULL;
        }
        NSDictionary<NSString *, id> *candidate = decoded;
        NSDictionary<NSString *, id> *publishedState = nil;
        BOOL semanticStateChanged = NO;
        @synchronized (MFInterprocessBridgeCore.class) {
            publishedState = MFInterprocessAcceptedForegroundStateCandidate(
                candidate,
                MFBridgeLatestForegroundState,
                [NSDate date]
            );
            if (publishedState != nil) {
                semanticStateChanged =
                    !MFInterprocessForegroundStateSemanticallyEqual(
                        MFBridgeLatestForegroundState,
                        publishedState
                    );
                MFBridgeLatestForegroundState = publishedState;
            }
        }
        if (publishedState != nil && semanticStateChanged) {
            [[NSNotificationCenter defaultCenter]
                postNotificationName:
                    MFInterprocessForegroundStateDidChangeNotification
                              object:MFInterprocessBridgeCore.class
                            userInfo:publishedState];
            NSLog(@"[MeiFlow] bridge event=foreground-state bundle=%@ scene=%@ active=%@ landscape=%@ interfaceOrientation=%@ bounds=%@x%@ geometryGeneration=%@",
                  publishedState[@"bundleIdentifier"],
                  publishedState[@"sceneIdentifier"],
                  [publishedState[@"active"] boolValue] ? @"yes" : @"no",
                  [publishedState[@"landscape"] boolValue] ? @"yes" : @"no",
                  publishedState[@"interfaceOrientation"],
                  publishedState[@"width"],
                  publishedState[@"height"],
                  publishedState[@"geometryGeneration"]);
        }
        return NULL;
    }
    if (messageID != MFBridgeFetchEventsMessageID) {
        return NULL;
    }

    uint64_t lastSequence = 0;
    if (data != NULL) {
        id request = [NSPropertyListSerialization
            propertyListWithData:(__bridge NSData *)data
                         options:NSPropertyListImmutable
                          format:NULL
                           error:NULL];
        if ([request isKindOfClass:NSDictionary.class] &&
            [request[@"lastSequence"] isKindOfClass:NSNumber.class]) {
            lastSequence = [request[@"lastSequence"] unsignedLongLongValue];
        }
    }

    NSMutableArray<NSDictionary<NSString *, id> *> *events = [NSMutableArray array];
    @synchronized (MFInterprocessBridgeCore.class) {
        MFBridgeRemoveExpiredEventsLocked();
        for (NSDictionary<NSString *, id> *event in MFBridgeBufferedEvents) {
            if ([event[@"bridgeSequence"] unsignedLongLongValue] <= lastSequence) {
                continue;
            }
            NSMutableDictionary<NSString *, id> *publicEvent = [event mutableCopy];
            [publicEvent removeObjectForKey:@"bridgeExpiration"];
            [events addObject:publicEvent];
        }
    }

    NSData *reply = [NSPropertyListSerialization dataWithPropertyList:events
                                                                format:NSPropertyListBinaryFormat_v1_0
                                                               options:0
                                                                 error:NULL];
    return reply.length == 0 ? NULL : CFBridgingRetain(reply);
}

static NSArray<NSDictionary<NSString *, id> *> *MFBridgeCopyEventsFromServer(
    uint64_t lastSequence
) {
    CFMessagePortRef remotePort = CFMessagePortCreateRemote(kCFAllocatorDefault,
                                                            MFBridgePortName);
    if (remotePort == NULL) {
        MFBridgeClientIPCFailureCount += 1;
        NSLog(@"[MeiFlow] bridge event=fetch-failed reason=no-port failures=%lu",
              (unsigned long)MFBridgeClientIPCFailureCount);
        return nil;
    }

    NSData *requestData = [NSPropertyListSerialization dataWithPropertyList:@{
        @"lastSequence": @(lastSequence)
    } format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];

    CFDataRef replyData = NULL;
    SInt32 status = CFMessagePortSendRequest(remotePort,
                                             MFBridgeFetchEventsMessageID,
                                             (__bridge CFDataRef)requestData,
                                             0.35,
                                             0.35,
                                             kCFRunLoopDefaultMode,
                                             &replyData);
    CFRelease(remotePort);
    if (status != kCFMessagePortSuccess || replyData == NULL) {
        if (replyData != NULL) {
            CFRelease(replyData);
        }
        MFBridgeClientIPCFailureCount += 1;
        NSLog(@"[MeiFlow] bridge event=fetch-failed status=%d failures=%lu",
              (int)status,
              (unsigned long)MFBridgeClientIPCFailureCount);
        return nil;
    }

    NSData *payload = CFBridgingRelease(replyData);
    NSError *error = nil;
    id propertyList = [NSPropertyListSerialization propertyListWithData:payload
                                                                options:NSPropertyListImmutable
                                                                 format:NULL
                                                                  error:&error];
    if (![propertyList isKindOfClass:NSArray.class]) {
        NSLog(@"[MeiFlow] bridge event=decode-failed error=%@", error);
        return nil;
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *events = [NSMutableArray array];
    for (id event in (NSArray *)propertyList) {
        if ([event isKindOfClass:NSDictionary.class]) {
            [events addObject:event];
        }
    }
    return events;
}

static NSDictionary<NSString *, id> *
MFBridgeCopyKeyboardStateFromServer(void) {
    CFMessagePortRef remotePort = CFMessagePortCreateRemote(kCFAllocatorDefault,
                                                            MFBridgePortName);
    if (remotePort == NULL) {
        return nil;
    }
    CFDataRef replyData = NULL;
    SInt32 status = CFMessagePortSendRequest(
        remotePort,
        MFBridgeFetchKeyboardStateMessageID,
        NULL,
        0.20,
        0.20,
        kCFRunLoopDefaultMode,
        &replyData
    );
    CFRelease(remotePort);
    if (status != kCFMessagePortSuccess || replyData == NULL) {
        if (replyData != NULL) {
            CFRelease(replyData);
        }
        return nil;
    }
    NSData *payload = CFBridgingRelease(replyData);
    id decoded = [NSPropertyListSerialization propertyListWithData:payload
        options:NSPropertyListImmutable
        format:NULL
        error:NULL];
    return [decoded isKindOfClass:NSDictionary.class] ? decoded : nil;
}

static void MFBridgeFetchKeyboardStateForClient(void) {
    if (!MFBridgeEnsureClientProfileApplied()) {
        return;
    }
    NSDictionary<NSString *, id> *candidate =
        MFBridgeCopyKeyboardStateFromServer();
    if (candidate == nil) {
        return;
    }
    NSDictionary<NSString *, id> *accepted = nil;
    @synchronized (MFInterprocessBridgeCore.class) {
        accepted = MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
            candidate,
            MFBridgeClientLatestKeyboardState,
            [NSDate date]
        );
        if (accepted != nil) {
            MFBridgeClientLatestKeyboardState = accepted;
        }
    }
    if (accepted == nil) {
        return;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter]
            postNotificationName:
                MFInterprocessKeyboardExternalizationStateDidChangeNotification
                          object:MFInterprocessBridgeCore.class
                        userInfo:accepted];
        NSLog(@"[MeiFlow] bridge event=keyboard-state-received processBundle=%@ targetBundle=%@ active=%@ generation=%@",
              MFInterprocessKeyboardClientBundleIdentifier ?: @"",
              accepted[@"bundleIdentifier"] ?: @"",
              [accepted[@"active"] boolValue] ? @"yes" : @"no",
              accepted[@"generation"] ?: @0);
    });
}

static void MFInterprocessKeyboardDarwinNotificationCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_async(MFInterprocessKeyboardClientFetchQueue, ^{
        MFBridgeFetchKeyboardStateForClient();
    });
}

static void MFInterprocessKeyboardDismissDarwinNotificationCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_async(MFInterprocessKeyboardClientFetchQueue, ^{
        MFBridgeFetchKeyboardStateForClient();
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter]
                postNotificationName:
                    MFInterprocessKeyboardDismissalRequestedNotification
                              object:MFInterprocessBridgeCore.class];
        });
    });
}

static void MFBridgeDarwinNotificationCallback(__unused CFNotificationCenterRef center,
                                                __unused void *observer,
                                                __unused CFStringRef name,
                                                __unused const void *object,
                                                __unused CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        MFInterprocessClientEligibilityHandler eligibilityHandler =
            MFInterprocessClientEligibilityHandlerBlock;
        if (eligibilityHandler == nil || !eligibilityHandler()) {
            return;
        }

        dispatch_async(MFBridgeClientFetchQueue, ^{
            if (!MFBridgeEnsureClientProfileApplied()) {
                return;
            }

            NSArray<NSDictionary<NSString *, id> *> *events =
                MFBridgeCopyEventsFromServer(MFBridgeClientLastSequence);
            if (events.count == 0) {
                return;
            }
            for (NSDictionary<NSString *, id> *event in events) {
                MFBridgeClientLastSequence = MAX(
                    MFBridgeClientLastSequence,
                    [event[@"bridgeSequence"] unsignedLongLongValue]
                );
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                MFInterprocessEventHandler handler = MFBridgeClientEventHandler;
                if (handler != nil) {
                    for (NSDictionary<NSString *, id> *event in events) {
                        handler(event);
                    }
                }
            });
        });
    });
}

@implementation MFInterprocessBridgeCore

+ (BOOL)startServer {
    if (MFBridgeServerPort != NULL) {
        return YES;
    }
    MFBridgeBufferedEvents = [NSMutableArray array];
    NSMutableData *fingerprintKey = [NSMutableData dataWithLength:32];
    arc4random_buf(fingerprintKey.mutableBytes, fingerprintKey.length);
    MFBridgeConversationDiagnosticFingerprintKey = [fingerprintKey copy];
    MFBridgeConversationDiagnosticServerIdentifier = NSUUID.UUID.UUIDString;
    MFBridgeConversationDiagnosticThreads = [NSMutableDictionary dictionary];
    MFInterprocessKeyboardServerIdentifier = NSUUID.UUID.UUIDString;
    MFBridgeLatestKeyboardState = @{
        @"bundleIdentifier": @"",
        @"sceneIdentifier": @"",
        @"serverIdentifier": MFInterprocessKeyboardServerIdentifier,
        @"active": @NO,
        @"generation": @0,
        @"publishedAt": [NSDate date],
        @"receivedAt": [NSDate date]
    };

    Boolean shouldFreeInfo = false;
    CFMessagePortContext context = {0, NULL, NULL, NULL, NULL};
    MFBridgeServerPort = CFMessagePortCreateLocal(kCFAllocatorDefault,
                                                  MFBridgePortName,
                                                  MFBridgeServerCallback,
                                                  &context,
                                                  &shouldFreeInfo);
    if (MFBridgeServerPort == NULL) {
        NSLog(@"[MeiFlow] bridge event=server-start-failed");
        return NO;
    }

    MFBridgeServerSource = CFMessagePortCreateRunLoopSource(kCFAllocatorDefault,
                                                            MFBridgeServerPort,
                                                            0);
    CFRunLoopAddSource(CFRunLoopGetMain(),
                       MFBridgeServerSource,
                       kCFRunLoopCommonModes);
    NSLog(@"[MeiFlow] bridge event=server-started name=%@",
          (__bridge NSString *)MFBridgePortName);
    return YES;
}

+ (void)publishEventDictionary:(NSDictionary<NSString *, id> *)eventDictionary {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self publishEventDictionary:eventDictionary];
        });
        return;
    }

    uint64_t sequence = 0;
    NSUInteger bufferedCount = 0;
    NSUInteger expiredCount = 0;
    NSUInteger overflowCount = 0;
    NSData *encodedEvent = nil;
    @synchronized (self) {
        expiredCount = MFBridgeRemoveExpiredEventsLocked();
        sequence = ++MFBridgeNextSequence;
        NSMutableDictionary<NSString *, id> *bufferedEvent = [eventDictionary mutableCopy];
        bufferedEvent[@"bridgeSequence"] = @(sequence);
        bufferedEvent[@"bridgeExpiration"] =
            [NSDate dateWithTimeIntervalSinceNow:MFBridgePayloadLifetime];
        encodedEvent = [NSPropertyListSerialization dataWithPropertyList:bufferedEvent
                                                                   format:NSPropertyListBinaryFormat_v1_0
                                                                  options:0
                                                                    error:NULL];
        if (encodedEvent.length == 0) {
            return;
        }
        [MFBridgeBufferedEvents addObject:bufferedEvent];
        while (MFBridgeBufferedEvents.count > MFBridgeMaximumBufferedEvents) {
            [MFBridgeBufferedEvents removeObjectAtIndex:0];
            overflowCount += 1;
        }
        MFBridgeExpiredEventCountTotal += expiredCount;
        MFBridgeOverflowEventCountTotal += overflowCount;
        bufferedCount = MFBridgeBufferedEvents.count;
    }
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         MFBridgeEventNotificationName,
                                         NULL,
                                         NULL,
                                         true);
    NSLog(@"[MeiFlow] bridge event=published id=%@ sequence=%llu buffered=%lu bytes=%lu",
          eventDictionary[@"eventIdentifier"],
          (unsigned long long)sequence,
          (unsigned long)bufferedCount,
          (unsigned long)encodedEvent.length);
    if (expiredCount > 0 || overflowCount > 0) {
        NSLog(@"[MeiFlow] bridge event=buffer-pruned expired=%lu overflow=%lu expiredTotal=%lu overflowTotal=%lu",
              (unsigned long)expiredCount,
              (unsigned long)overflowCount,
              (unsigned long)MFBridgeExpiredEventCountTotal,
              (unsigned long)MFBridgeOverflowEventCountTotal);
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(MFBridgePayloadLifetime * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        @synchronized (self) {
            NSUInteger removedCount = MFBridgeRemoveExpiredEventsLocked();
            if (removedCount > 0) {
                MFBridgeExpiredEventCountTotal += removedCount;
                NSLog(@"[MeiFlow] bridge event=buffer-expired count=%lu expiredTotal=%lu",
                      (unsigned long)removedCount,
                      (unsigned long)MFBridgeExpiredEventCountTotal);
            }
        }
    });
}

+ (void)startClientWithEligibilityHandler:(MFInterprocessClientEligibilityHandler)eligibilityHandler
                             eventHandler:(MFInterprocessEventHandler)eventHandler {
    @synchronized (self) {
        if (MFBridgeClientStarted) {
            return;
        }
        MFBridgeClientStarted = YES;
        if (MFBridgeClientFetchQueue == nil) {
            MFBridgeClientFetchQueue = dispatch_queue_create(
                "com.xcode.meiflow.client-fetch",
                DISPATCH_QUEUE_SERIAL
            );
        }
        MFInterprocessClientEligibilityHandlerBlock = [eligibilityHandler copy];
        MFBridgeClientEventHandler = [eventHandler copy];
    }
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    MFBridgeDarwinNotificationCallback,
                                    MFBridgeEventNotificationName,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    NSLog(@"[MeiFlow] bridge event=client-started process=%@",
          NSProcessInfo.processInfo.processName);
}

+ (void)publishForegroundStateDictionary:
        (NSDictionary<NSString *, id> *)stateDictionary {
    if (![stateDictionary isKindOfClass:NSDictionary.class] ||
        stateDictionary.count == 0) {
        return;
    }
    @synchronized (self) {
        if (MFBridgeClientStateQueue == nil) {
            MFBridgeClientStateQueue = dispatch_queue_create(
                "com.xcode.meiflow.client-foreground-state",
                DISPATCH_QUEUE_SERIAL
            );
        }
    }
    NSMutableDictionary<NSString *, id> *filteredState =
        [NSMutableDictionary dictionaryWithCapacity:10];
    for (NSString *key in @[
        @"bundleIdentifier", @"sceneIdentifier", @"active", @"landscape",
        @"interfaceOrientation", @"width", @"height",
        @"geometryGeneration", @"capturedAt"
    ]) {
        id value = stateDictionary[key];
        if (value != nil) {
            filteredState[key] = value;
        }
    }
    NSDictionary<NSString *, id> *snapshot = [filteredState copy];
    dispatch_async(MFBridgeClientStateQueue, ^{
        if (!MFBridgeEnsureClientProfileApplied()) {
            return;
        }
        NSData *payload = [NSPropertyListSerialization
            dataWithPropertyList:snapshot
                          format:NSPropertyListBinaryFormat_v1_0
                         options:0
                           error:NULL];
        if (payload.length == 0) {
            return;
        }
        CFMessagePortRef remotePort = CFMessagePortCreateRemote(
            kCFAllocatorDefault,
            MFBridgePortName
        );
        if (remotePort == NULL) {
            return;
        }
        SInt32 status = CFMessagePortSendRequest(
            remotePort,
            MFBridgePublishForegroundStateMessageID,
            (__bridge CFDataRef)payload,
            0.20,
            0.0,
            NULL,
            NULL
        );
        CFRelease(remotePort);
        if (status != kCFMessagePortSuccess) {
            NSLog(@"[MeiFlow] bridge event=foreground-state-send-failed status=%d process=%@",
                  (int)status,
                  NSProcessInfo.processInfo.processName);
        }
    });
}

+ (NSDictionary<NSString *, id> *)latestForegroundStateDictionary {
    @synchronized (self) {
        return [MFBridgeLatestForegroundState copy];
    }
}

+ (void)publishKeyboardExternalizationStateDictionary:
        (NSDictionary<NSString *, id> *)stateDictionary {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self publishKeyboardExternalizationStateDictionary:
                stateDictionary];
        });
        return;
    }
    if (![stateDictionary isKindOfClass:NSDictionary.class] ||
        MFInterprocessKeyboardServerIdentifier.length == 0) {
        return;
    }
    NSMutableDictionary<NSString *, id> *candidate =
        [NSMutableDictionary dictionaryWithCapacity:6];
    for (NSString *key in @[
        @"bundleIdentifier", @"sceneIdentifier", @"active", @"generation",
        @"publishedAt"
    ]) {
        id value = stateDictionary[key];
        if (value != nil) {
            candidate[key] = value;
        }
    }
    candidate[@"serverIdentifier"] = MFInterprocessKeyboardServerIdentifier;
    NSDictionary<NSString *, id> *accepted = nil;
    @synchronized (self) {
        accepted = MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
            candidate,
            MFBridgeLatestKeyboardState,
            [NSDate date]
        );
        if (accepted != nil) {
            MFBridgeLatestKeyboardState = accepted;
        }
    }
    if (accepted == nil) {
        NSLog(@"[MeiFlow] bridge event=keyboard-state-rejected generation=%@",
              stateDictionary[@"generation"] ?: @0);
        return;
    }
    [[NSNotificationCenter defaultCenter]
        postNotificationName:
            MFInterprocessKeyboardExternalizationStateDidChangeNotification
                      object:MFInterprocessBridgeCore.class
                    userInfo:accepted];
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        MFInterprocessKeyboardStateNotificationName,
        NULL,
        NULL,
        true
    );
    NSLog(@"[MeiFlow] bridge event=keyboard-state-published bundle=%@ scene=%@ active=%@ generation=%@",
          accepted[@"bundleIdentifier"] ?: @"",
          accepted[@"sceneIdentifier"] ?: @"",
          [accepted[@"active"] boolValue] ? @"yes" : @"no",
          accepted[@"generation"] ?: @0);
}

+ (void)startKeyboardExternalizationClientForBundleIdentifier:
        (NSString *)bundleIdentifier {
    NSString *normalized = [bundleIdentifier
        stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (normalized.length == 0 || normalized.length > 255 ||
        ![normalized isEqualToString:bundleIdentifier]) {
        return;
    }
    @synchronized (self) {
        if (MFInterprocessKeyboardClientStarted) {
            return;
        }
        MFInterprocessKeyboardClientStarted = YES;
        MFInterprocessKeyboardClientBundleIdentifier = [normalized copy];
        MFInterprocessKeyboardClientFetchQueue = dispatch_queue_create(
            "com.xcode.meiflow.client-keyboard-state",
            DISPATCH_QUEUE_SERIAL
        );
    }
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        NULL,
        MFInterprocessKeyboardDarwinNotificationCallback,
        MFInterprocessKeyboardStateNotificationName,
        NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately
    );
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        NULL,
        MFInterprocessKeyboardDismissDarwinNotificationCallback,
        MFInterprocessKeyboardDismissDarwinNotificationName,
        NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately
    );
    dispatch_async(MFInterprocessKeyboardClientFetchQueue, ^{
        MFBridgeFetchKeyboardStateForClient();
    });
    NSLog(@"[MeiFlow] bridge event=keyboard-client-started bundle=%@",
          normalized);
}

+ (void)publishKeyboardFrameDictionary:
        (NSDictionary<NSString *, id> *)frameDictionary {
    if (![frameDictionary isKindOfClass:NSDictionary.class]) {
        return;
    }
    @synchronized (self) {
        if (MFBridgeClientStateQueue == nil) {
            MFBridgeClientStateQueue = dispatch_queue_create(
                "com.xcode.meiflow.client-foreground-state",
                DISPATCH_QUEUE_SERIAL
            );
        }
    }
    NSMutableDictionary<NSString *, id> *filtered =
        [NSMutableDictionary dictionaryWithCapacity:12];
    for (NSString *key in @[
        @"bundleIdentifier", @"sceneIdentifier", @"serverIdentifier",
        @"visible", @"x", @"y", @"width", @"height", @"duration",
        @"curve", @"generation", @"capturedAt"
    ]) {
        id value = frameDictionary[key];
        if (value != nil) {
            filtered[key] = value;
        }
    }
    NSDictionary<NSString *, id> *snapshot = [filtered copy];
    dispatch_async(MFBridgeClientStateQueue, ^{
        if (!MFBridgeEnsureClientProfileApplied()) {
            return;
        }
        NSData *payload = [NSPropertyListSerialization
            dataWithPropertyList:snapshot
                          format:NSPropertyListBinaryFormat_v1_0
                         options:0
                           error:NULL];
        if (payload.length == 0 ||
            payload.length > MFBridgeMaximumForegroundStatePayloadBytes) {
            return;
        }
        CFMessagePortRef remotePort = CFMessagePortCreateRemote(
            kCFAllocatorDefault, MFBridgePortName);
        if (remotePort == NULL) {
            return;
        }
        SInt32 status = CFMessagePortSendRequest(
            remotePort,
            MFBridgePublishKeyboardFrameMessageID,
            (__bridge CFDataRef)payload,
            0.20,
            0.0,
            NULL,
            NULL
        );
        CFRelease(remotePort);
        if (status != kCFMessagePortSuccess) {
            NSLog(@"[MeiFlow] bridge event=keyboard-frame-send-failed status=%d process=%@",
                  (int)status,
                  NSProcessInfo.processInfo.processName);
        }
    });
}

+ (void)requestKeyboardDismissalForActiveTarget {
    NSDictionary<NSString *, id> *state = nil;
    @synchronized (self) {
        state = [MFBridgeLatestKeyboardState copy];
    }
    if (![state[@"active"] boolValue] ||
        [state[@"bundleIdentifier"] length] == 0 ||
        [state[@"sceneIdentifier"] length] == 0) {
        return;
    }
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        MFInterprocessKeyboardDismissDarwinNotificationName,
        NULL,
        NULL,
        true
    );
    NSLog(@"[MeiFlow] bridge event=keyboard-dismiss-requested bundle=%@ scene=%@ generation=%@",
          state[@"bundleIdentifier"] ?: @"",
          state[@"sceneIdentifier"] ?: @"",
          state[@"generation"] ?: @0);
}

+ (NSDictionary<NSString *, id> *)
        latestKeyboardExternalizationStateDictionary {
    @synchronized (self) {
        return [MFBridgeClientLatestKeyboardState copy];
    }
}

+ (BOOL)prepareConversationDiagnosticFingerprintForBundleIdentifier:
        (NSString *)bundleIdentifier {
    NSDictionary<NSString *, id> *info = NSBundle.mainBundle.infoDictionary;
    NSString *actualBundleIdentifier = NSBundle.mainBundle.bundleIdentifier;
    NSString *processName = NSProcessInfo.processInfo.processName;
    NSString *version = [info[@"CFBundleShortVersionString"]
        isKindOfClass:NSString.class] ?
            info[@"CFBundleShortVersionString"] : @"";
    NSString *build = [info[@"CFBundleVersion"]
        isKindOfClass:NSString.class] ? info[@"CFBundleVersion"] : @"";
    NSString *expectedPlatform = MFBridgeConversationDiagnosticPlatform(
        actualBundleIdentifier, processName, version, build
    );
    if (expectedPlatform.length == 0 ||
        ![actualBundleIdentifier isEqualToString:bundleIdentifier]) {
        return NO;
    }
    @synchronized (self) {
        if (MFBridgeConversationDiagnosticFingerprintKey.length == 32 &&
            [MFBridgeConversationDiagnosticClientPlatform
                isEqualToString:expectedPlatform]) {
            return YES;
        }
    }
    if (!MFBridgeEnsureClientProfileApplied()) {
        return NO;
    }
    NSData *request = [NSPropertyListSerialization dataWithPropertyList:@{
        @"bundleIdentifier": actualBundleIdentifier,
        @"processName": processName,
        @"bundleVersion": version,
        @"bundleBuild": build
    } format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    if (request.length == 0 ||
        request.length > MFBridgeMaximumForegroundStatePayloadBytes) {
        return NO;
    }
    CFMessagePortRef remote = CFMessagePortCreateRemote(
        kCFAllocatorDefault, MFBridgePortName);
    if (remote == NULL) {
        return NO;
    }
    CFDataRef replyData = NULL;
    SInt32 status = CFMessagePortSendRequest(
        remote,
        MFBridgeFetchConversationDiagnosticKeyMessageID,
        (__bridge CFDataRef)request,
        0.20,
        0.20,
        kCFRunLoopDefaultMode,
        &replyData
    );
    CFRelease(remote);
    if (status != kCFMessagePortSuccess || replyData == NULL) {
        if (replyData != NULL) {
            CFRelease(replyData);
        }
        return NO;
    }
    NSData *reply = CFBridgingRelease(replyData);
    id decoded = [NSPropertyListSerialization
        propertyListWithData:reply
                     options:NSPropertyListImmutable
                      format:NULL
                       error:NULL];
    if (![decoded isKindOfClass:NSDictionary.class] ||
        [(NSDictionary *)decoded count] != 3) {
        return NO;
    }
    NSDictionary<NSString *, id> *response = decoded;
    NSData *key = response[@"fingerprintKey"];
    NSString *serverIdentifier = response[@"serverIdentifier"];
    NSString *platform = response[@"platform"];
    if (![key isKindOfClass:NSData.class] || key.length != 32 ||
        ![serverIdentifier isKindOfClass:NSString.class] ||
        [[NSUUID alloc] initWithUUIDString:serverIdentifier] == nil ||
        ![platform isEqualToString:expectedPlatform]) {
        return NO;
    }
    @synchronized (self) {
        MFBridgeConversationDiagnosticFingerprintKey = [key copy];
        MFBridgeConversationDiagnosticServerIdentifier =
            [serverIdentifier copy];
        MFBridgeConversationDiagnosticClientPlatform = [platform copy];
    }
    NSLog(@"[MeiFlow] conversation-diagnostic event=key-ready platform=%@ keyLogged=0 identityLogged=0 contentCaptured=0",
          platform);
    return YES;
}

+ (NSString *)conversationDiagnosticFingerprintForCandidate:
        (NSString *)candidate {
    if (![candidate isKindOfClass:NSString.class] || candidate.length == 0 ||
        candidate.length > 2048) {
        return nil;
    }
    NSData *value = [candidate dataUsingEncoding:NSUTF8StringEncoding];
    NSData *key = nil;
    @synchronized (self) {
        key = [MFBridgeConversationDiagnosticFingerprintKey copy];
    }
    if (key.length != 32 || value.length == 0 || value.length > 4096) {
        return nil;
    }
    unsigned char digest[CC_SHA256_DIGEST_LENGTH] = {0};
    CCHmac(kCCHmacAlgSHA256,
           key.bytes,
           key.length,
           value.bytes,
           value.length,
           digest);
    NSMutableString *token = [NSMutableString stringWithCapacity:24];
    for (NSUInteger index = 0; index < 12; index += 1) {
        [token appendFormat:@"%02x", digest[index]];
    }
    return [token copy];
}

+ (void)recordConversationDiagnosticNotificationThread:
        (NSString *)threadIdentifier
        bundleIdentifier:(NSString *)bundleIdentifier {
    NSString *platform = nil;
    if ([bundleIdentifier isEqualToString:@"com.tencent.mqq"]) {
        platform = @"qq";
    } else if ([bundleIdentifier isEqualToString:
            @"com.ss.iphone.ugc.Aweme"]) {
        platform = @"douyin";
    }
    if (platform.length == 0 ||
        !MFBridgeConversationDiagnosticCandidateString(threadIdentifier)) {
        return;
    }
    @synchronized (self) {
        MFBridgeConversationDiagnosticThreads[platform] = @{
            @"threadIdentifier": [threadIdentifier copy],
            @"capturedAt": [NSDate date]
        };
    }
    NSLog(@"[MeiFlow] conversation-diagnostic event=notification-thread-recorded platform=%@ length=%lu ttl=120 rawValueLogged=0 identityLogged=0 contentCaptured=0",
          platform,
          (unsigned long)threadIdentifier.length);
}

+ (NSDictionary<NSString *, id> *)compareConversationDiagnosticCandidates:
        (NSDictionary<NSString *, NSString *> *)candidates
        bundleIdentifier:(NSString *)bundleIdentifier {
    if (![candidates isKindOfClass:NSDictionary.class] ||
        candidates.count == 0 || candidates.count > 8) {
        return nil;
    }
    for (id key in candidates) {
        if (![key isKindOfClass:NSString.class] ||
            [(NSString *)key length] == 0 ||
            [(NSString *)key length] > 64 ||
            !MFBridgeConversationDiagnosticCandidateString(candidates[key])) {
            return nil;
        }
    }
    NSDictionary<NSString *, id> *info = NSBundle.mainBundle.infoDictionary;
    NSString *actualBundleIdentifier = NSBundle.mainBundle.bundleIdentifier;
    NSString *processName = NSProcessInfo.processInfo.processName;
    NSString *version = [info[@"CFBundleShortVersionString"]
        isKindOfClass:NSString.class] ?
            info[@"CFBundleShortVersionString"] : @"";
    NSString *build = [info[@"CFBundleVersion"]
        isKindOfClass:NSString.class] ? info[@"CFBundleVersion"] : @"";
    if (MFBridgeConversationDiagnosticPlatform(
            actualBundleIdentifier, processName, version, build).length == 0 ||
        ![actualBundleIdentifier isEqualToString:bundleIdentifier]) {
        return nil;
    }
    NSData *request = [NSPropertyListSerialization dataWithPropertyList:@{
        @"bundleIdentifier": actualBundleIdentifier,
        @"processName": processName,
        @"bundleVersion": version,
        @"bundleBuild": build,
        @"candidates": candidates
    } format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    if (request.length == 0 ||
        request.length > MFBridgeMaximumForegroundStatePayloadBytes) {
        return nil;
    }
    CFMessagePortRef remote = CFMessagePortCreateRemote(
        kCFAllocatorDefault, MFBridgePortName);
    if (remote == NULL) {
        return nil;
    }
    CFDataRef replyData = NULL;
    SInt32 status = CFMessagePortSendRequest(
        remote,
        MFBridgeCompareConversationDiagnosticMessageID,
        (__bridge CFDataRef)request,
        0.20,
        0.20,
        kCFRunLoopDefaultMode,
        &replyData);
    CFRelease(remote);
    if (status != kCFMessagePortSuccess || replyData == NULL) {
        if (replyData != NULL) {
            CFRelease(replyData);
        }
        return nil;
    }
    NSData *reply = CFBridgingRelease(replyData);
    id decoded = [NSPropertyListSerialization
        propertyListWithData:reply
                     options:NSPropertyListImmutable
                      format:NULL
                       error:NULL];
    return [decoded isKindOfClass:NSDictionary.class] ? decoded : nil;
}

@end
