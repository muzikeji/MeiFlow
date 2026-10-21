#import "MFIOS17SceneSessionProvider.h"
#import "Runtime/MFLiveObjects.h"

#import "MFApplicationLifecycleStore.h"
#import "MFSceneLaunchLayoutContextProbe.h"
#import "MFSceneSystemBackgroundTransition.h"
#import "MFSmallWindowEnvironment.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "MFSmallWindowInstalledOrientationPolicy.h"
#import "MFSmallWindowNativeSceneGeometry.h"
#import "MFSmallWindowOrientationGeometry.h"
#import "MFSmallWindowInterfaceOrientation.h"
#import "MFColdSceneOrientation.h"
#import "MFSceneSurfaceContainerView.h"
#import "MFExistingSceneSessionProvider.h"
#import "MFSceneSessionRuntimeProbe.h"
#import "MFSmallWindowRequest.h"
#import "Runtime/MFCandidateIdentity.h"

#import <objc/message.h>
#import <objc/runtime.h>

static NSErrorDomain const MFSceneSessionProviderErrorDomain =
    @"com.xcode.meiflow.scene-session.ios17";
static NSString *const MFSceneSessionProviderEventsErrorKey =
    @"MFSceneSessionProviderEvents";
static NSString *const MFSceneSessionRuntimeContractsErrorKey =
    @"MFSceneSessionRuntimeContracts";
static NSString *const MFSceneSessionFailureContextErrorKey =
    @"MFSceneSessionFailureContext";
static NSTimeInterval const MFSceneSessionPollInterval = 0.10;
static NSTimeInterval const MFSceneSessionColdPresenterPollInterval = 0.02;
static NSUInteger const MFSceneSessionMaximumHotReusePolls = 50;
static NSUInteger const MFSceneSessionMaximumColdPresenterPolls = 250;
static NSUInteger const MFSceneSessionMaximumObservedLayers = 8;

typedef CGRect (*MFSceneSessionRectGetterIMP)(id, SEL);
typedef void (*MFSceneSessionRectSetterIMP)(id, SEL, CGRect);

typedef NS_ERROR_ENUM(MFSceneSessionProviderErrorDomain,
                      MFSceneSessionProviderErrorCode) {
    MFSceneSessionProviderErrorUnsupportedRequest = 1,
    MFSceneSessionProviderErrorBusy,
    MFSceneSessionProviderErrorOwnerContractUnavailable,
    MFSceneSessionProviderErrorApplicationUnavailable,
    MFSceneSessionProviderErrorOwnerObjectUnavailable,
    MFSceneSessionProviderErrorEntityInitializationFailed,
    MFSceneSessionProviderErrorSceneHandleUnavailable,
    MFSceneSessionProviderErrorTargetSceneTimeout,
    MFSceneSessionProviderErrorTargetSceneMismatch,
    MFSceneSessionProviderErrorPresenterUnavailable,
    MFSceneSessionProviderErrorPresentationContextRejected,
    MFSceneSessionProviderErrorPresentationViewUnavailable,
    MFSceneSessionProviderErrorCloseFailed,
    MFSceneSessionProviderErrorWorkspaceRequestUnavailable,
    MFSceneSessionProviderErrorTransitionContextUnavailable,
    MFSceneSessionProviderErrorProcessIdentityUnavailable,
    MFSceneSessionProviderErrorProcessLaunchFailed,
    MFSceneSessionProviderErrorSceneTransactionFailed
};

static NSError *MFSceneSessionError(
    MFSceneSessionProviderErrorCode code,
    NSString *description
) {
    return [NSError errorWithDomain:MFSceneSessionProviderErrorDomain
                               code:code
                           userInfo:@{NSLocalizedDescriptionKey: description}];
}

static NSError *MFSceneSessionErrorWithContext(
    MFSceneSessionProviderErrorCode code,
    NSString *description,
    NSDictionary<NSString *, id> *context
) {
    NSMutableDictionary<NSErrorUserInfoKey, id> *userInfo =
        [NSMutableDictionary dictionaryWithObject:description
                                           forKey:NSLocalizedDescriptionKey];
    if (context.count > 0) {
        userInfo[MFSceneSessionFailureContextErrorKey] = context;
    }
    return [NSError errorWithDomain:MFSceneSessionProviderErrorDomain
                               code:code
                           userInfo:userInfo];
}

static NSError *MFSceneSessionErrorByAddingDiagnostics(
    NSError *error,
    NSArray<NSDictionary<NSString *, id> *> *events,
    NSDictionary<NSString *, id> *runtimeContracts
) {
    NSMutableDictionary<NSErrorUserInfoKey, id> *userInfo =
        [error.userInfo mutableCopy] ?: [NSMutableDictionary dictionary];
    userInfo[NSLocalizedDescriptionKey] =
        error.localizedDescription ?: @"Scene session preparation failed.";
    userInfo[MFSceneSessionProviderEventsErrorKey] = events ?: @[];
    userInfo[MFSceneSessionRuntimeContractsErrorKey] = runtimeContracts ?: @{};
    return [NSError errorWithDomain:error.domain ?: MFSceneSessionProviderErrorDomain
                               code:error.code
                           userInfo:userInfo];
}

static BOOL MFSceneSessionBoolGetter(
    id target,
    NSString *selectorName,
    BOOL *value
) {
    Method method = MFSceneSessionRuntimeMethod(target, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL returnsBool = returnType != NULL && returnType[0] == 'B';
    free(returnType);
    if (!returnsBool) {
        return NO;
    }
    BOOL (*sendBool)(id, SEL) = (void *)objc_msgSend;
    *value = sendBool(target, NSSelectorFromString(selectorName));
    return YES;
}

static BOOL MFSceneSessionIntegerGetter(
    id target,
    NSString *selectorName,
    NSInteger *value
) {
    Method method = MFSceneSessionRuntimeMethod(target, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char type = returnType == NULL ? '\0' : returnType[0];
    free(returnType);
    SEL selector = NSSelectorFromString(selectorName);
    switch (type) {
        case 'c': {
            char (*sendValue)(id, SEL) = (void *)objc_msgSend;
            *value = sendValue(target, selector);
            return YES;
        }
        case 'C':
        case 'B': {
            unsigned char (*sendValue)(id, SEL) = (void *)objc_msgSend;
            *value = sendValue(target, selector);
            return YES;
        }
        case 's': {
            short (*sendValue)(id, SEL) = (void *)objc_msgSend;
            *value = sendValue(target, selector);
            return YES;
        }
        case 'S': {
            unsigned short (*sendValue)(id, SEL) = (void *)objc_msgSend;
            *value = sendValue(target, selector);
            return YES;
        }
        case 'i': {
            int (*sendValue)(id, SEL) = (void *)objc_msgSend;
            *value = sendValue(target, selector);
            return YES;
        }
        case 'I': {
            unsigned int (*sendValue)(id, SEL) = (void *)objc_msgSend;
            *value = sendValue(target, selector);
            return YES;
        }
        case 'l': {
            long (*sendValue)(id, SEL) = (void *)objc_msgSend;
            *value = sendValue(target, selector);
            return YES;
        }
        case 'L': {
            unsigned long (*sendValue)(id, SEL) = (void *)objc_msgSend;
            *value = (NSInteger)sendValue(target, selector);
            return YES;
        }
        case 'q': {
            long long (*sendValue)(id, SEL) = (void *)objc_msgSend;
            *value = (NSInteger)sendValue(target, selector);
            return YES;
        }
        case 'Q': {
            unsigned long long (*sendValue)(id, SEL) = (void *)objc_msgSend;
            *value = (NSInteger)sendValue(target, selector);
            return YES;
        }
        default:
            return NO;
    }
}

static BOOL MFSceneSessionSetInteger(
    id target,
    NSString *selectorName,
    NSInteger value
) {
    Method method = MFSceneSessionRuntimeMethod(target, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 3) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    char *argumentType = method_copyArgumentType(method, 2);
    BOOL returnsVoid = returnType != NULL && returnType[0] == 'v';
    char type = argumentType == NULL ? '\0' : argumentType[0];
    free(returnType);
    free(argumentType);
    if (!returnsVoid) {
        return NO;
    }
    SEL selector = NSSelectorFromString(selectorName);
    switch (type) {
        case 'c': {
            void (*send)(id, SEL, char) = (void *)objc_msgSend;
            send(target, selector, (char)value);
            return YES;
        }
        case 'C':
        case 'B': {
            void (*send)(id, SEL, unsigned char) = (void *)objc_msgSend;
            send(target, selector, (unsigned char)value);
            return YES;
        }
        case 's': {
            void (*send)(id, SEL, short) = (void *)objc_msgSend;
            send(target, selector, (short)value);
            return YES;
        }
        case 'S': {
            void (*send)(id, SEL, unsigned short) = (void *)objc_msgSend;
            send(target, selector, (unsigned short)value);
            return YES;
        }
        case 'i': {
            void (*send)(id, SEL, int) = (void *)objc_msgSend;
            send(target, selector, (int)value);
            return YES;
        }
        case 'I': {
            void (*send)(id, SEL, unsigned int) = (void *)objc_msgSend;
            send(target, selector, (unsigned int)value);
            return YES;
        }
        case 'l': {
            void (*send)(id, SEL, long) = (void *)objc_msgSend;
            send(target, selector, (long)value);
            return YES;
        }
        case 'L': {
            void (*send)(id, SEL, unsigned long) = (void *)objc_msgSend;
            send(target, selector, (unsigned long)value);
            return YES;
        }
        case 'q': {
            void (*send)(id, SEL, long long) = (void *)objc_msgSend;
            send(target, selector, (long long)value);
            return YES;
        }
        case 'Q': {
            void (*send)(id, SEL, unsigned long long) = (void *)objc_msgSend;
            send(target, selector, (unsigned long long)value);
            return YES;
        }
        default:
            return NO;
    }
}

static NSString *MFSceneSessionOrientationAspectName(
    MFSmallWindowOrientationAspect aspect
) {
    switch (aspect) {
        case MFSmallWindowOrientationAspectPortrait:
            return @"portrait";
        case MFSmallWindowOrientationAspectLandscape:
            return @"landscape";
        case MFSmallWindowOrientationAspectUnresolved:
            return @"unresolved";
    }
    return @"unresolved";
}

static void MFSceneSessionLogNativeScenePlan(
    NSString *bundleIdentifier,
    NSDictionary<NSString *, id> *orientationPolicy,
    NSInteger currentOrientation,
    NSString *acquisitionMode
) {
    MFSmallWindowOrientationAspect targetAspect =
        (MFSmallWindowOrientationAspect)[
            orientationPolicy[@"aspectValue"] integerValue];
    BOOL currentOrientationResolved =
        MFSmallWindowInterfaceOrientationIsValid(currentOrientation);
    CGSize currentBounds = UIScreen.mainScreen.bounds.size;
    MFSmallWindowOrientationAspect currentAspect =
        currentOrientationResolved ?
            (UIInterfaceOrientationIsLandscape(
                (UIInterfaceOrientation)currentOrientation) ?
                    MFSmallWindowOrientationAspectLandscape :
                    MFSmallWindowOrientationAspectPortrait) :
            (currentBounds.width > currentBounds.height ?
                MFSmallWindowOrientationAspectLandscape :
                MFSmallWindowOrientationAspectPortrait);
    BOOL targetResolved = [orientationPolicy[@"constrained"] boolValue] &&
        (targetAspect == MFSmallWindowOrientationAspectPortrait ||
         targetAspect == MFSmallWindowOrientationAspectLandscape);
    BOOL crossAspect = targetResolved && targetAspect != currentAspect;
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=native-scene-plan-v129 bundle=%@ acquisition=%@ targetResolved=%d targetAspect=%@ currentOrientationResolved=%d currentOrientation=%ld currentAspect=%@ currentBounds=%.3fx%.3f crossAspect=%d requiresSystemWorkspaceBootstrap=0 directNativeScene=1 clientSurfaceRotationApplied=0 businessMutation=0",
          bundleIdentifier ?: @"",
          acquisitionMode ?: @"unknown",
          targetResolved,
          MFSceneSessionOrientationAspectName(targetAspect),
          currentOrientationResolved,
          (long)currentOrientation,
          MFSceneSessionOrientationAspectName(currentAspect),
          currentBounds.width,
          currentBounds.height,
          crossAspect);
}

static id MFSceneSessionManager(void) {
    return MFSceneSessionRuntimeExactClassObjectGetter(
        NSClassFromString(@"FBSceneManager"),
        @"sharedInstance",
        @"@16@0:8"
    );
}

static id MFSceneSessionResolveIdentifier(NSString *identifier) {
    if (identifier.length == 0) {
        return nil;
    }
    id manager = MFSceneSessionManager();
    if (manager == nil || !MFSceneSessionRuntimeHasExactMethod(
            [manager class], NO, @"sceneWithIdentifier:", @"@24@0:8@16")) {
        return nil;
    }
    id (*sendObject)(id, SEL, id) = (void *)objc_msgSend;
    return sendObject(manager,
                      NSSelectorFromString(@"sceneWithIdentifier:"),
                      identifier);
}

static NSDictionary<NSString *, id> *MFSceneSessionReadableValues(
    id target,
    NSArray<NSString *> *selectorNames
) {
    NSMutableDictionary<NSString *, id> *report =
        [NSMutableDictionary dictionary];
    for (NSString *selectorName in selectorNames) {
        Method method = MFSceneSessionRuntimeMethod(target, selectorName);
        if (method == NULL || method_getNumberOfArguments(method) != 2) {
            report[selectorName] = @{
                @"available": @NO,
                @"types": @""
            };
            continue;
        }
        const char *types = method_getTypeEncoding(method);
        char *returnType = method_copyReturnType(method);
        NSMutableDictionary<NSString *, id> *entry = [@{
            @"available": @YES,
            @"types": types == NULL ? @"" :
                [NSString stringWithUTF8String:types]
        } mutableCopy];
        if (returnType == NULL) {
            report[selectorName] = [entry copy];
            continue;
        }

        SEL selector = NSSelectorFromString(selectorName);
        @try {
            switch (returnType[0]) {
                case 'B': {
                    BOOL (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case 'c':
                case 's':
                case 'i': {
                    int (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case 'C':
                case 'S':
                case 'I': {
                    unsigned int (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case 'l':
                case 'q': {
                    long long (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case 'L':
                case 'Q': {
                    unsigned long long (*sendValue)(id, SEL) =
                        (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case 'f': {
                    float (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case 'd': {
                    double (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    entry[@"value"] = @(sendValue(target, selector));
                    break;
                }
                case '@':
                case '#': {
                    id (*sendValue)(id, SEL) = (void *)objc_msgSend;
                    id value = sendValue(target, selector);
                    if ([value isKindOfClass:NSString.class] ||
                        [value isKindOfClass:NSNumber.class]) {
                        entry[@"value"] = value;
                    } else if (value != nil) {
                        entry[@"valueClass"] = MFSceneSessionRuntimeClassName(value);
                        entry[@"valueToken"] = MFSceneSessionRuntimeObjectToken(value);
                    }
                    break;
                }
                default:
                    entry[@"skippedReturnType"] =
                        [NSString stringWithUTF8String:returnType];
                    break;
            }
        } @catch (NSException *exception) {
            entry[@"exceptionName"] = exception.name ?: @"";
            entry[@"exceptionReason"] = exception.reason ?: @"";
        }
        free(returnType);
        report[selectorName] = [entry copy];
    }
    return [report copy];
}

static NSDictionary<NSString *, id> *MFSceneSessionLayerSnapshot(id layer) {
    id identifier = MFSceneSessionRuntimeObjectGetter(layer, @"identifier");
    return @{
        @"class": MFSceneSessionRuntimeClassName(layer),
        @"token": MFSceneSessionRuntimeObjectToken(layer),
        @"identifier": [identifier isKindOfClass:NSString.class] ?
            identifier : @"",
        @"values": MFSceneSessionReadableValues(layer, @[
            @"contextId", @"contextID", @"sourceContextId",
            @"sourceContextID", @"hostContextId", @"hostContextID",
            @"context", @"sourceContext", @"hostContext", @"level",
            @"isVisible", @"visible"
        ]),
        @"readOnly": @YES,
        @"targetFactoryInvoked": @NO,
        @"layerTargetConstructed": @NO
    };
}

static void MFSceneSessionLogLayerContextLifecycleV152(
    NSString *bundleIdentifier,
    NSString *stage,
    id scene
) {
    id layerManager = MFSceneSessionRuntimeObjectGetter(scene, @"layerManager");
    id layers = MFSceneSessionRuntimeObjectGetter(layerManager, @"layers");
    id settings = MFSceneSessionRuntimeObjectGetter(scene, @"settings");
    NSMutableArray<NSDictionary<NSString *, id> *> *snapshots =
        [NSMutableArray array];
    NSUInteger observedCount = 0;
    if ([layers conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id layer in layers) {
            observedCount += 1;
            if (layer != nil &&
                snapshots.count < MFSceneSessionMaximumObservedLayers) {
                [snapshots addObject:MFSceneSessionLayerSnapshot(layer)];
            }
        }
    }
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=scene-layer-context-lifecycle-v152 bundle=%@ point=%@ scene=%@ sceneClass=%@ sceneValues=%@ settingsClass=%@ settingsValues=%@ layerManager=%@ layerManagerClass=%@ layersClass=%@ observedLayerCount=%lu capturedLayerCount=%lu layers=%@ readOnly=1 zeroArgumentGettersOnly=1 targetFactoryInvoked=0 layerTargetConstructed=0 createForLayerTargetInvoked=0 sceneMutationInvoked=0 businessMutation=0",
          bundleIdentifier ?: @"",
          stage ?: @"",
          MFSceneSessionRuntimeObjectToken(scene),
          MFSceneSessionRuntimeClassName(scene),
          MFSceneSessionReadableValues(scene, @[
              @"identifier", @"contentState", @"isForeground",
              @"foreground", @"isVisible", @"visible"
          ]),
          MFSceneSessionRuntimeClassName(settings),
          MFSceneSessionReadableValues(settings, @[
              @"interfaceOrientation", @"isForeground",
              @"isBackgrounded", @"activationState"
          ]),
          MFSceneSessionRuntimeObjectToken(layerManager),
          MFSceneSessionRuntimeClassName(layerManager),
          MFSceneSessionRuntimeClassName(layers),
          (unsigned long)observedCount,
          (unsigned long)snapshots.count,
          [snapshots copy]);
}

static NSDictionary<NSString *, id> *MFSceneSessionTargetLifecycleSnapshot(
    NSString *stage,
    id scene,
    id sceneHandle,
    id application,
    NSDate *startedAt
) {
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"stage": stage ?: @"unknown",
        @"capturedAt": [NSDate date],
        @"offsetSeconds": startedAt == nil ? @0 :
            @(-[startedAt timeIntervalSinceNow]),
        @"observationPolicy": @"read-only-zero-argument-getters",
        @"callsSceneMutation": @NO,
        @"sceneClass": MFSceneSessionRuntimeClassName(scene),
        @"sceneToken": MFSceneSessionRuntimeObjectToken(scene),
        @"handleClass": MFSceneSessionRuntimeClassName(sceneHandle),
        @"handleToken": MFSceneSessionRuntimeObjectToken(sceneHandle),
        @"applicationClass": MFSceneSessionRuntimeClassName(application),
        @"applicationToken": MFSceneSessionRuntimeObjectToken(application)
    } mutableCopy];
    @try {
        id identifier = MFSceneSessionRuntimeObjectGetter(scene, @"identifier");
        id resolvedScene = MFSceneSessionResolveIdentifier(
            [identifier isKindOfClass:NSString.class] ? identifier : nil
        );
        id handleScene = MFSceneSessionRuntimeExactObjectGetter(
            sceneHandle, @"sceneIfExists", @"@16@0:8"
        );
        id settings = MFSceneSessionRuntimeObjectGetter(scene, @"settings");
        id clientSettings = MFSceneSessionRuntimeObjectGetter(
            scene, @"clientSettings"
        );
        id parameters = MFSceneSessionRuntimeObjectGetter(scene, @"parameters");
        id clientProcess = MFSceneSessionRuntimeObjectGetter(scene, @"clientProcess");
        id layerManager = MFSceneSessionRuntimeObjectGetter(scene, @"layerManager");
        id layers = MFSceneSessionRuntimeObjectGetter(layerManager, @"layers");
        id presentationManager = MFSceneSessionRuntimeObjectGetter(
            scene, @"uiPresentationManager"
        );
        snapshot[@"sceneIdentifier"] =
            [identifier isKindOfClass:NSString.class] ? identifier : @"";
        snapshot[@"sceneResolvesToSameObject"] = @(resolvedScene == scene);
        snapshot[@"handleResolvesToSameObject"] = @(handleScene == scene);
        snapshot[@"applicationValues"] = MFSceneSessionReadableValues(
            application,
            @[
                @"isRunning", @"_isRunning", @"isForeground",
                @"isSuspended", @"processIdentifier", @"pid",
                @"visibility", @"runningReason"
            ]
        );
        snapshot[@"sceneValues"] = MFSceneSessionReadableValues(
            scene,
            @[
                @"contentState", @"lifecycleState", @"activityMode",
                @"assertionState", @"isForeground", @"foreground",
                @"isVisible", @"visible", @"isLegacy", @"_isLegacy",
                @"isActive", @"isValid", @"_transactionID",
                @"workspaceIdentifier"
            ]
        );
        snapshot[@"settingsClass"] = MFSceneSessionRuntimeClassName(settings);
        snapshot[@"settingsToken"] = MFSceneSessionRuntimeObjectToken(settings);
        snapshot[@"settingsValues"] = MFSceneSessionReadableValues(
            settings,
            @[
                @"isForeground", @"foreground", @"isBackgrounded",
                @"backgrounded", @"activationState", @"lifecycleState",
                @"activityMode", @"assertionState", @"isVisible",
                @"visible", @"hostPid", @"processIdentifier",
                @"interfaceOrientation"
            ]
        );
        snapshot[@"clientSettingsClass"] =
            MFSceneSessionRuntimeClassName(clientSettings);
        snapshot[@"clientSettingsToken"] =
            MFSceneSessionRuntimeObjectToken(clientSettings);
        snapshot[@"clientSettingsValues"] = MFSceneSessionReadableValues(
            clientSettings,
            @[
                @"isForeground", @"foreground", @"isBackgrounded",
                @"backgrounded", @"activationState", @"lifecycleState",
                @"activityMode", @"assertionState", @"isVisible",
                @"visible", @"hostPid", @"processIdentifier"
            ]
        );
        snapshot[@"parametersClass"] = MFSceneSessionRuntimeClassName(parameters);
        snapshot[@"parametersToken"] = MFSceneSessionRuntimeObjectToken(parameters);
        snapshot[@"clientProcessClass"] =
            MFSceneSessionRuntimeClassName(clientProcess);
        snapshot[@"clientProcessToken"] =
            MFSceneSessionRuntimeObjectToken(clientProcess);
        snapshot[@"clientProcessValues"] = MFSceneSessionReadableValues(
            clientProcess,
            @[
                @"pid", @"processIdentifier", @"bundleIdentifier",
                @"isRunning", @"isForeground", @"isSuspended", @"state",
                @"visibility"
            ]
        );
        snapshot[@"layerManagerClass"] =
            MFSceneSessionRuntimeClassName(layerManager);
        snapshot[@"layerManagerToken"] =
            MFSceneSessionRuntimeObjectToken(layerManager);
        snapshot[@"presentationManagerClass"] =
            MFSceneSessionRuntimeClassName(presentationManager);
        snapshot[@"presentationManagerToken"] =
            MFSceneSessionRuntimeObjectToken(presentationManager);

        NSMutableArray<NSDictionary<NSString *, id> *> *layerSnapshots =
            [NSMutableArray array];
        NSUInteger layerCount = 0;
        if ([layers conformsToProtocol:@protocol(NSFastEnumeration)]) {
            for (id layer in layers) {
                layerCount += 1;
                if (layer != nil &&
                    layerSnapshots.count < MFSceneSessionMaximumObservedLayers) {
                    [layerSnapshots addObject:
                        MFSceneSessionLayerSnapshot(layer)];
                }
            }
        }
        snapshot[@"layersClass"] = MFSceneSessionRuntimeClassName(layers);
        snapshot[@"layerCount"] = @(layerCount);
        snapshot[@"layers"] = [layerSnapshots copy];
    } @catch (NSException *exception) {
        snapshot[@"observationExceptionName"] = exception.name ?: @"";
        snapshot[@"observationExceptionReason"] = exception.reason ?: @"";
    }
    return [snapshot copy];
}

static NSDictionary<NSString *, id> *MFSceneSessionPresentationReadiness(
    id scene
) {
    id settings = MFSceneSessionRuntimeObjectGetter(scene, @"settings");
    id clientProcess = MFSceneSessionRuntimeObjectGetter(scene, @"clientProcess");
    id layerManager = MFSceneSessionRuntimeObjectGetter(scene, @"layerManager");
    id layers = MFSceneSessionRuntimeObjectGetter(layerManager, @"layers");
    BOOL foreground = NO;
    BOOL backgrounded = YES;
    BOOL processRunning = NO;
    BOOL processForeground = NO;
    NSInteger contentState = 0;
    NSInteger processVisibility = 0;
    BOOL foregroundReadable = MFSceneSessionBoolGetter(
        settings, @"isForeground", &foreground
    );
    BOOL backgroundedReadable = MFSceneSessionBoolGetter(
        settings, @"isBackgrounded", &backgrounded
    );
    BOOL processRunningReadable = MFSceneSessionBoolGetter(
        clientProcess, @"isRunning", &processRunning
    );
    BOOL processForegroundReadable = MFSceneSessionBoolGetter(
        clientProcess, @"isForeground", &processForeground
    );
    BOOL contentStateReadable = MFSceneSessionIntegerGetter(
        scene, @"contentState", &contentState
    );
    BOOL processVisibilityReadable = MFSceneSessionIntegerGetter(
        clientProcess, @"visibility", &processVisibility
    );
    NSUInteger layerCount = [layers respondsToSelector:@selector(count)] ?
        [layers count] : 0;
    NSMutableArray<NSDictionary<NSString *, id> *> *layerSnapshots =
        [NSMutableArray array];
    if ([layers conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id layer in layers) {
            if (layer != nil &&
                layerSnapshots.count < MFSceneSessionMaximumObservedLayers) {
                [layerSnapshots addObject:MFSceneSessionLayerSnapshot(layer)];
            }
        }
    }
    BOOL presenterReady = foregroundReadable && foreground &&
        backgroundedReadable && !backgrounded &&
        processRunningReadable && processRunning &&
        processForegroundReadable && processForeground &&
        contentStateReadable && contentState >= 1 &&
        processVisibilityReadable && processVisibility == 2;
    BOOL ready = presenterReady && contentState == 2 &&
        layerCount > 0;
    return @{
        @"ready": @(ready),
        @"presenterReady": @(presenterReady),
        @"foregroundReadable": @(foregroundReadable),
        @"foreground": @(foreground),
        @"backgroundedReadable": @(backgroundedReadable),
        @"backgrounded": @(backgrounded),
        @"processRunningReadable": @(processRunningReadable),
        @"processRunning": @(processRunning),
        @"processForegroundReadable": @(processForegroundReadable),
        @"processForeground": @(processForeground),
        @"contentStateReadable": @(contentStateReadable),
        @"contentState": @(contentState),
        @"processVisibilityReadable": @(processVisibilityReadable),
        @"processVisibility": @(processVisibility),
        @"clientProcessClass": MFSceneSessionRuntimeClassName(clientProcess),
        @"clientProcessToken": MFSceneSessionRuntimeObjectToken(clientProcess),
        @"layerCount": @(layerCount),
        @"layers": [layerSnapshots copy]
    };
}

static BOOL __attribute__((unused))
MFSceneSessionObjectArgumentsVoidMethod(
    id target,
    NSString *selectorName,
    NSUInteger objectArgumentCount
) {
    Method method = MFSceneSessionRuntimeMethod(target, selectorName);
    if (method == NULL ||
        method_getNumberOfArguments(method) != objectArgumentCount + 2) {
        return NO;
    }
    char *returnType = method_copyReturnType(method);
    BOOL valid = returnType != NULL && returnType[0] == 'v';
    free(returnType);
    for (NSUInteger index = 0; valid && index < objectArgumentCount;
            index += 1) {
        char *argumentType = method_copyArgumentType(method, index + 2);
        valid = argumentType != NULL && argumentType[0] == '@';
        free(argumentType);
    }
    return valid;
}

static NSString *MFSceneSessionLayerContextSignature(id scene) {
    id layerManager = MFSceneSessionRuntimeObjectGetter(scene, @"layerManager");
    id layers = MFSceneSessionRuntimeObjectGetter(layerManager, @"layers");
    NSMutableArray<NSString *> *identifiers = [NSMutableArray array];
    if ([layers conformsToProtocol:@protocol(NSFastEnumeration)]) {
        for (id layer in layers) {
            NSDictionary<NSString *, id> *snapshot =
                MFSceneSessionLayerSnapshot(layer);
            NSDictionary<NSString *, id> *values = [snapshot[@"values"]
                isKindOfClass:NSDictionary.class] ?
                    snapshot[@"values"] : @{};
            NSDictionary<NSString *, id> *context = [values[@"contextID"]
                isKindOfClass:NSDictionary.class] ?
                    values[@"contextID"] : @{};
            NSNumber *value = [context[@"value"]
                isKindOfClass:NSNumber.class] ? context[@"value"] : nil;
            if ([context[@"available"] boolValue] && value != nil) {
                [identifiers addObject:value.stringValue];
            }
        }
    }
    [identifiers sortUsingSelector:@selector(compare:)];
    return identifiers.count == 0 ? @"" :
        [identifiers componentsJoinedByString:@","];
}

static NSDictionary<NSString *, id> *
MFSceneSessionSettingsGeometrySnapshot(id settings) {
    CGRect frame = CGRectZero;
    BOOL frameReadable = NO;
    NSString *exceptionName = @"";
    NSString *exceptionReason = @"";
    NSInteger interfaceOrientation = UIInterfaceOrientationUnknown;
    BOOL interfaceOrientationReadable = MFSceneSessionIntegerGetter(
        settings, @"interfaceOrientation", &interfaceOrientation);
    NSString *rectGetterTypes = [NSString stringWithFormat:
        @"%s16@0:8", @encode(CGRect)];
    if (settings != nil && MFSceneSessionRuntimeHasExactMethod(
            [settings class], NO, @"frame", rectGetterTypes)) {
        @try {
            Method method = class_getInstanceMethod(
                [settings class], NSSelectorFromString(@"frame"));
            MFSceneSessionRectGetterIMP getter =
                (MFSceneSessionRectGetterIMP)method_getImplementation(method);
            frame = getter(settings, NSSelectorFromString(@"frame"));
            frameReadable = isfinite(frame.origin.x) &&
                isfinite(frame.origin.y) && isfinite(frame.size.width) &&
                isfinite(frame.size.height) && !CGRectIsEmpty(frame);
        } @catch (NSException *exception) {
            exceptionName = exception.name ?: @"";
            exceptionReason = exception.reason ?: @"";
        }
    }
    id displayConfiguration = MFSceneSessionRuntimeObjectGetter(
        settings, @"displayConfiguration");
    id orientationMapResolver = MFSceneSessionRuntimeObjectGetter(
        settings, @"interfaceOrientationMapResolver");
    NSDictionary<NSString *, id> *orientationValues =
        MFSceneSessionReadableValues(settings, @[
            @"angleFromHostReferenceUprightDirection"
        ]);
    NSDictionary<NSString *, id> *angleEntry =
        [orientationValues[@"angleFromHostReferenceUprightDirection"]
            isKindOfClass:NSDictionary.class] ?
            orientationValues[@"angleFromHostReferenceUprightDirection"] :
            @{};
    NSNumber *angleValue = [angleEntry[@"value"]
        isKindOfClass:NSNumber.class] ? angleEntry[@"value"] : nil;
    return @{
        @"class": MFSceneSessionRuntimeClassName(settings),
        @"settingsClass": MFSceneSessionRuntimeClassName(settings),
        @"settingsToken": MFSceneSessionRuntimeObjectToken(settings),
        @"frameReadable": @(frameReadable),
        @"frame": frameReadable ? NSStringFromCGRect(frame) : @"",
        @"interfaceOrientationReadable": @(
            interfaceOrientationReadable),
        @"interfaceOrientation": @(interfaceOrientation),
        @"displayConfigurationClass":
            MFSceneSessionRuntimeClassName(displayConfiguration),
        @"displayConfigurationToken":
            MFSceneSessionRuntimeObjectToken(displayConfiguration),
        @"orientationMapResolverClass":
            MFSceneSessionRuntimeClassName(orientationMapResolver),
        @"angleReadable": @(angleValue != nil),
        @"angle": angleValue ?: @0,
        @"frameTypes": MFSceneSessionRuntimeMethodTypes(
            [settings class], NO, @"frame"),
        @"frameGetterTypes": MFSceneSessionRuntimeMethodTypes(
            [settings class], NO, @"frame"),
        @"interfaceOrientationTypes": MFSceneSessionRuntimeMethodTypes(
            [settings class], NO, @"interfaceOrientation"),
        @"displayConfigurationTypes": MFSceneSessionRuntimeMethodTypes(
            [settings class], NO, @"displayConfiguration"),
        @"orientationMapResolverTypes": MFSceneSessionRuntimeMethodTypes(
            [settings class], NO, @"interfaceOrientationMapResolver"),
        @"angleTypes": angleEntry[@"types"] ?: @"",
        @"exceptionName": exceptionName,
        @"exceptionReason": exceptionReason,
        @"readOnly": @YES
    };
}

static NSDictionary<NSString *, id> *MFSceneSessionGeometrySnapshot(
    id scene
) {
    id settings = MFSceneSessionRuntimeObjectGetter(scene, @"settings");
    id clientSettings = MFSceneSessionRuntimeObjectGetter(scene, @"clientSettings");
    id parameters = MFSceneSessionRuntimeObjectGetter(scene, @"parameters");
    id parameterSettings = MFSceneSessionRuntimeObjectGetter(
        parameters, @"settings");
    id clientProcess = MFSceneSessionRuntimeObjectGetter(scene, @"clientProcess");
    NSDictionary<NSString *, id> *serverGeometry =
        MFSceneSessionSettingsGeometrySnapshot(settings);
    NSDictionary<NSString *, id> *clientGeometry =
        MFSceneSessionSettingsGeometrySnapshot(clientSettings);
    NSDictionary<NSString *, id> *parameterGeometry =
        MFSceneSessionSettingsGeometrySnapshot(parameterSettings);
    return @{
        @"sceneToken": MFSceneSessionRuntimeObjectToken(scene),
        @"settingsClass": serverGeometry[@"class"] ?: @"",
        @"settingsToken": MFSceneSessionRuntimeObjectToken(settings),
        @"frameReadable": serverGeometry[@"frameReadable"] ?: @NO,
        @"frame": serverGeometry[@"frame"] ?: @"",
        @"interfaceOrientationReadable":
            serverGeometry[@"interfaceOrientationReadable"] ?: @NO,
        @"interfaceOrientation":
            serverGeometry[@"interfaceOrientation"] ?: @0,
        @"displayConfigurationClass":
            serverGeometry[@"displayConfigurationClass"] ?: @"",
        @"displayConfigurationToken":
            serverGeometry[@"displayConfigurationToken"] ?: @"",
        @"clientProcessToken": MFSceneSessionRuntimeObjectToken(clientProcess),
        @"layerContextSignature":
            MFSceneSessionLayerContextSignature(scene),
        @"serverSettingsGeometry": serverGeometry,
        @"clientSettingsGeometry": clientGeometry,
        @"parameterSettingsGeometry": parameterGeometry,
        @"readOnly": @YES
    };
}

static void MFSceneSessionLogGeometryAuthoritiesV137(
    NSString *bundleIdentifier,
    NSString *stage,
    id scene,
    id transactionParameterSettings,
    UIView *hostView
) {
    NSDictionary<NSString *, id> *geometry =
        MFSceneSessionGeometrySnapshot(scene);
    NSDictionary<NSString *, id> *server =
        [geometry[@"serverSettingsGeometry"] isKindOfClass:NSDictionary.class]
            ? geometry[@"serverSettingsGeometry"] : @{};
    NSDictionary<NSString *, id> *client =
        [geometry[@"clientSettingsGeometry"] isKindOfClass:NSDictionary.class]
            ? geometry[@"clientSettingsGeometry"] : @{};
    NSDictionary<NSString *, id> *parameter =
        transactionParameterSettings == nil ?
            ([geometry[@"parameterSettingsGeometry"]
                isKindOfClass:NSDictionary.class] ?
                geometry[@"parameterSettingsGeometry"] : @{}) :
            MFSceneSessionSettingsGeometrySnapshot(
                transactionParameterSettings);
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=geometry-authority-frames-v137 bundle=%@ point=%@ serverFrameReadable=%d serverFrame=%@ clientFrameReadable=%d clientFrame=%@ parameterFrameReadable=%d parameterFrame=%@ hostBounds=%@ layer=%@ readOnly=1 businessMutation=0",
          bundleIdentifier ?: @"",
          stage ?: @"",
          [server[@"frameReadable"] boolValue],
          server[@"frame"] ?: @"",
          [client[@"frameReadable"] boolValue],
          client[@"frame"] ?: @"",
          [parameter[@"frameReadable"] boolValue],
          parameter[@"frame"] ?: @"",
          hostView == nil ? @"" : NSStringFromCGRect(hostView.bounds),
          geometry[@"layerContextSignature"] ?: @"");
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=geometry-authority-orientation-v137 bundle=%@ point=%@ serverOrientationReadable=%d serverOrientation=%ld clientOrientationReadable=%d clientOrientation=%ld parameterOrientationReadable=%d parameterOrientation=%ld serverDisplay=%@ clientDisplay=%@ parameterDisplay=%@ serverMap=%@ clientMap=%@ parameterMap=%@ serverAngleReadable=%d serverAngle=%.3f clientAngleReadable=%d clientAngle=%.3f parameterAngleReadable=%d parameterAngle=%.3f readOnly=1",
          bundleIdentifier ?: @"",
          stage ?: @"",
          [server[@"interfaceOrientationReadable"] boolValue],
          (long)[server[@"interfaceOrientation"] integerValue],
          [client[@"interfaceOrientationReadable"] boolValue],
          (long)[client[@"interfaceOrientation"] integerValue],
          [parameter[@"interfaceOrientationReadable"] boolValue],
          (long)[parameter[@"interfaceOrientation"] integerValue],
          server[@"displayConfigurationClass"] ?: @"",
          client[@"displayConfigurationClass"] ?: @"",
          parameter[@"displayConfigurationClass"] ?: @"",
          server[@"orientationMapResolverClass"] ?: @"",
          client[@"orientationMapResolverClass"] ?: @"",
          parameter[@"orientationMapResolverClass"] ?: @"",
          [server[@"angleReadable"] boolValue],
          [server[@"angle"] doubleValue],
          [client[@"angleReadable"] boolValue],
          [client[@"angle"] doubleValue],
          [parameter[@"angleReadable"] boolValue],
          [parameter[@"angle"] doubleValue]);
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=geometry-authority-abi-v137 bundle=%@ point=%@ serverFrameTypes=%@ serverOrientationTypes=%@ serverDisplayTypes=%@ serverMapTypes=%@ serverAngleTypes=%@ clientFrameTypes=%@ clientOrientationTypes=%@ parameterFrameTypes=%@ parameterOrientationTypes=%@ mutationSelectorCalled=0",
          bundleIdentifier ?: @"",
          stage ?: @"",
          server[@"frameTypes"] ?: @"",
          server[@"interfaceOrientationTypes"] ?: @"",
          server[@"displayConfigurationTypes"] ?: @"",
          server[@"orientationMapResolverTypes"] ?: @"",
          server[@"angleTypes"] ?: @"",
          client[@"frameTypes"] ?: @"",
          client[@"interfaceOrientationTypes"] ?: @"",
          parameter[@"frameTypes"] ?: @"",
          parameter[@"interfaceOrientationTypes"] ?: @"");
}

static NSDictionary<NSString *, id> *MFSceneSessionReadableEntry(
    NSDictionary<NSString *, id> *values,
    NSString *key
) {
    return [values[key] isKindOfClass:NSDictionary.class] ?
        values[key] : @{};
}

static NSUInteger MFSceneSessionCollectionCount(id value) {
    return [value respondsToSelector:@selector(count)] ?
        [value count] : 0;
}

static void MFSceneSessionLogTransitionSurfaceEvidenceV139(
    NSString *bundleIdentifier,
    NSString *stage,
    id sceneHandle,
    id scene,
    id sceneEntity,
    id applicationContext,
    id sceneTransitionContext
) {
    id actions = MFSceneSessionRuntimeObjectGetter(
        sceneTransitionContext, @"actions");
    NSDictionary<NSString *, id> *transitionValues =
        MFSceneSessionReadableValues(sceneTransitionContext, @[
            @"_lifecycleActionType", @"lifecycleActionType",
            @"animationSettings", @"isAnimated"
        ]);
    NSDictionary<NSString *, id> *contextValues =
        MFSceneSessionReadableValues(applicationContext, @[
            @"layoutState", @"previousLayoutState", @"interfaceOrientation",
            @"background", @"waitForScenes", @"display"
        ]);
    id layoutState = MFSceneSessionRuntimeObjectGetter(
        applicationContext, @"layoutState");
    id previousLayoutState = MFSceneSessionRuntimeObjectGetter(
        applicationContext, @"previousLayoutState");
    NSDictionary<NSString *, id> *layoutValues =
        MFSceneSessionReadableValues(layoutState, @[
            @"interfaceOrientation", @"primaryElementInterfaceOrientation",
            @"interfaceOrientationByLayoutElement", @"spaceConfiguration",
            @"layoutAttributes", @"unlockedEnvironmentMode"
        ]);
    NSDictionary<NSString *, id> *entityValues =
        MFSceneSessionReadableValues(sceneEntity, @[
            @"layoutRole", @"contentOrientation", @"layoutAttributes"
        ]);
    NSDictionary<NSString *, id> *transitionLifecycle =
        MFSceneSessionReadableEntry(
            transitionValues, @"_lifecycleActionType");
    if (![transitionLifecycle[@"available"] boolValue]) {
        transitionLifecycle = MFSceneSessionReadableEntry(
            transitionValues, @"lifecycleActionType");
    }
    NSDictionary<NSString *, id> *contextOrientation =
        MFSceneSessionReadableEntry(contextValues, @"interfaceOrientation");
    NSDictionary<NSString *, id> *layoutOrientation =
        MFSceneSessionReadableEntry(layoutValues, @"interfaceOrientation");
    NSDictionary<NSString *, id> *primaryOrientation =
        MFSceneSessionReadableEntry(
            layoutValues, @"primaryElementInterfaceOrientation");
    NSDictionary<NSString *, id> *spaceConfiguration =
        MFSceneSessionReadableEntry(layoutValues, @"spaceConfiguration");
    NSDictionary<NSString *, id> *layoutAttributes =
        MFSceneSessionReadableEntry(layoutValues, @"layoutAttributes");
    NSDictionary<NSString *, id> *entityLayoutRole =
        MFSceneSessionReadableEntry(entityValues, @"layoutRole");
    NSDictionary<NSString *, id> *entityContentOrientation =
        MFSceneSessionReadableEntry(entityValues, @"contentOrientation");
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=transition-actions-v139 bundle=%@ point=%@ transitionClass=%@ actionsClass=%@ actionsCount=%lu lifecycleReadable=%d lifecycleValue=%@ animationClass=%@ applicationContextClass=%@ contextOrientationReadable=%d contextOrientation=%@ readOnly=1 candidateInvoked=0",
          bundleIdentifier ?: @"",
          stage ?: @"",
          MFSceneSessionRuntimeClassName(sceneTransitionContext),
          MFSceneSessionRuntimeClassName(actions),
          (unsigned long)MFSceneSessionCollectionCount(actions),
          [transitionLifecycle[@"available"] boolValue],
          transitionLifecycle[@"value"] ?: @"",
          MFSceneSessionReadableEntry(
              transitionValues, @"animationSettings")[@"valueClass"] ?: @"",
          MFSceneSessionRuntimeClassName(applicationContext),
          [contextOrientation[@"available"] boolValue],
          contextOrientation[@"value"] ?: @"");
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=transition-layout-v139 bundle=%@ point=%@ layoutStateClass=%@ previousLayoutStateClass=%@ layoutOrientationReadable=%d layoutOrientation=%@ primaryOrientationReadable=%d primaryOrientation=%@ spaceReadable=%d space=%@ layoutAttributesClass=%@ layoutAttributesCount=%lu entityClass=%@ entityRole=%@ entityContentOrientation=%@ readOnly=1",
          bundleIdentifier ?: @"",
          stage ?: @"",
          MFSceneSessionRuntimeClassName(layoutState),
          MFSceneSessionRuntimeClassName(previousLayoutState),
          [layoutOrientation[@"available"] boolValue],
          layoutOrientation[@"value"] ?: @"",
          [primaryOrientation[@"available"] boolValue],
          primaryOrientation[@"value"] ?: @"",
          [spaceConfiguration[@"available"] boolValue],
          spaceConfiguration[@"value"] ?: @"",
          layoutAttributes[@"valueClass"] ?: @"",
          (unsigned long)MFSceneSessionCollectionCount(
              MFSceneSessionRuntimeObjectGetter(layoutState, @"layoutAttributes")),
          MFSceneSessionRuntimeClassName(sceneEntity),
          entityLayoutRole[@"value"] ?: @"",
          entityContentOrientation[@"value"] ?: @"");

    NSString *nativeViewSelector =
        @"newSceneViewWithReferenceSize:contentOrientation:containerOrientation:hostRequester:";
    // 1.0.2: iOS 16 names the single-orientation factory differently.
    NSString *legacyNativeViewSelector =
        @"newSceneViewWithReferenceSize:orientation:hostRequester:";
    NSString *clientOrientationSelector =
        @"_updateClientSettingsToInterfaceOrientation:withAnimationDuration:";
    NSString *presenterSelector = @"createPresenterWithIdentifier:";
    id presentationManager = MFSceneSessionRuntimeObjectGetter(
        scene, @"uiPresentationManager");
    NSArray<NSDictionary<NSString *, id> *> *candidates = @[
        @{ @"role": @"scene-handle", @"object": sceneHandle ?: NSNull.null },
        @{ @"role": @"scene", @"object": scene ?: NSNull.null },
        @{ @"role": @"scene-entity", @"object": sceneEntity ?: NSNull.null },
        @{ @"role": @"presentation-manager",
           @"object": presentationManager ?: NSNull.null }
    ];
    for (NSDictionary<NSString *, id> *candidate in candidates) {
        id object = candidate[@"object"];
        if (object == NSNull.null) {
            object = nil;
        }
        Class candidateClass = [object class];
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=native-surface-candidate-abi-v139 bundle=%@ point=%@ role=%@ class=%@ nativeSceneViewTypes=%@ legacyNativeSceneViewTypes=%@ clientOrientationTypes=%@ createPresenterTypes=%@ readOnly=1 candidateInvoked=0",
              bundleIdentifier ?: @"",
              stage ?: @"",
              candidate[@"role"] ?: @"",
              MFSceneSessionRuntimeClassName(object),
              MFSceneSessionRuntimeMethodTypes(
                  candidateClass, NO, nativeViewSelector),
              MFSceneSessionRuntimeMethodTypes(
                  candidateClass, NO, legacyNativeViewSelector),
              MFSceneSessionRuntimeMethodTypes(
                  candidateClass, NO, clientOrientationSelector),
              MFSceneSessionRuntimeMethodTypes(
                  candidateClass, NO, presenterSelector));
    }
}

static BOOL MFSceneSessionControllerMethodRelevantV145(
    NSString *selectorName
) {
    NSString *lower = selectorName.lowercaseString;
    for (NSString *fragment in @[
            @"init", @"scene", @"view", @"host", @"present",
            @"application", @"content", @"orientation", @"reference",
            @"activate", @"invalidate", @"size", @"frame", @"bounds",
            @"geometry", @"display", @"appearance", @"target",
            @"layer", @"transform", @"context"
        ]) {
        if ([lower containsString:fragment]) {
            return YES;
        }
    }
    return NO;
}

static NSString *MFSceneSessionFilteredMethodsV145(
    Class candidate,
    BOOL classMethods
) {
    if (candidate == Nil) {
        return @"";
    }
    Class owner = classMethods ? object_getClass(candidate) : candidate;
    unsigned int count = 0;
    Method *methods = class_copyMethodList(owner, &count);
    NSMutableArray<NSString *> *entries = [NSMutableArray array];
    for (unsigned int index = 0;
         index < count && entries.count < 32;
         index += 1) {
        SEL selector = method_getName(methods[index]);
        NSString *name = selector == NULL ? @"" :
            NSStringFromSelector(selector);
        if (!MFSceneSessionControllerMethodRelevantV145(name)) {
            continue;
        }
        const char *types = method_getTypeEncoding(methods[index]);
        [entries addObject:[NSString stringWithFormat:@"%@=%@",
            name,
            types == NULL ? @"" :
                [NSString stringWithUTF8String:types]]];
    }
    free(methods);
    return [entries componentsJoinedByString:@"|"];
}

static NSString *MFSceneSessionFilteredIvarsV145(Class candidate) {
    if (candidate == Nil) {
        return @"";
    }
    unsigned int count = 0;
    Ivar *ivars = class_copyIvarList(candidate, &count);
    NSMutableArray<NSString *> *entries = [NSMutableArray array];
    for (unsigned int index = 0;
         index < count && entries.count < 32;
         index += 1) {
        const char *rawName = ivar_getName(ivars[index]);
        const char *rawTypes = ivar_getTypeEncoding(ivars[index]);
        NSString *name = rawName == NULL ? @"" :
            [NSString stringWithUTF8String:rawName];
        if (!MFSceneSessionControllerMethodRelevantV145(name)) {
            continue;
        }
        [entries addObject:[NSString stringWithFormat:@"%@=%@",
            name,
            rawTypes == NULL ? @"" :
                [NSString stringWithUTF8String:rawTypes]]];
    }
    free(ivars);
    return [entries componentsJoinedByString:@"|"];
}

static NSString *MFSceneSessionClassHierarchyV151(Class candidate) {
    NSMutableArray<NSString *> *entries = [NSMutableArray array];
    for (Class current = candidate;
         current != Nil && entries.count < 10;
         current = class_getSuperclass(current)) {
        [entries addObject:NSStringFromClass(current) ?: @""];
    }
    return [entries componentsJoinedByString:@">"];
}

static void MFSceneSessionLogPrivateClassV151(
    NSString *bundleIdentifier,
    NSString *sceneIdentifier,
    NSString *role,
    Class candidate
) {
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=presentation-private-class-v151 bundle=%@ scene=%@ role=%@ classPresent=%d className=%@ hierarchy=%@ instanceMethods=%@ classMethods=%@ ivars=%@ readOnly=1 candidateInvoked=0 hostTransformerSetterInvoked=0 layerOverrideBlockInvoked=0 createForLayerTargetInvoked=0 businessMutation=0",
          bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          role ?: @"",
          candidate != Nil,
          candidate == Nil ? @"" : NSStringFromClass(candidate),
          MFSceneSessionClassHierarchyV151(candidate),
          MFSceneSessionFilteredMethodsV145(candidate, NO),
          MFSceneSessionFilteredMethodsV145(candidate, YES),
          MFSceneSessionFilteredIvarsV145(candidate));
}

static void MFSceneSessionLogObjectABIV151(
    NSString *bundleIdentifier,
    NSString *sceneIdentifier,
    NSString *phase,
    NSString *role,
    id object
) {
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=presentation-object-abi-v151 bundle=%@ scene=%@ phase=%@ role=%@ objectPresent=%d object=%@ class=%@ hierarchy=%@ values=%@ instanceMethods=%@ ivars=%@ readOnly=1 zeroArgumentGettersOnly=1 candidateInvoked=0 hostTransformerSetterInvoked=0 layerOverrideBlockInvoked=0 createForLayerTargetInvoked=0 businessMutation=0",
          bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          phase ?: @"",
          role ?: @"",
          object != nil,
          MFSceneSessionRuntimeObjectToken(object),
          MFSceneSessionRuntimeClassName(object),
          MFSceneSessionClassHierarchyV151([object class]),
          MFSceneSessionReadableValues(object, @[
              @"hostTransformer", @"layerPresentationOverrides",
              @"_defaultPresentationContext", @"resizesHostedContext",
              @"presentedLayerTypes", @"layerTarget",
              @"presentationLayerTarget", @"sceneLayerTarget",
              @"hostLayerTarget", @"presentationContext",
              @"layerPresentationContext", @"context", @"contextID",
              @"presentationView", @"scene", @"identifier", @"layer"
          ]),
          MFSceneSessionFilteredMethodsV145([object class], NO),
          MFSceneSessionFilteredIvarsV145([object class]));
}

static void MFSceneSessionLogPresentationClassCatalogV151(
    NSString *bundleIdentifier,
    NSString *sceneIdentifier
) {
    for (NSString *className in @[
            @"UISceneLayerPresentationContext",
            @"UIMutableSceneLayerPresentationContext",
            @"UISceneWindowLayerPresentationContext",
            @"UIMutableSceneWindowLayerPresentationContext",
            @"UISceneLayerTargetFactory",
            @"UITransformer",
            @"UIMutableTransformer"
        ]) {
        MFSceneSessionLogPrivateClassV151(
            bundleIdentifier,
            sceneIdentifier,
            className,
            NSClassFromString(className)
        );
    }
}

static void MFSceneSessionLogContextHostContractV151(
    NSString *bundleIdentifier,
    NSString *sceneIdentifier,
    NSString *phase,
    id context
) {
    id hostTransformer = nil;
    id layerPresentationOverrides = nil;
    id defaultPresentationContext = nil;
    @try {
        hostTransformer = MFSceneSessionRuntimeObjectGetter(
            context, @"hostTransformer");
        layerPresentationOverrides = MFSceneSessionRuntimeObjectGetter(
            context, @"layerPresentationOverrides");
        defaultPresentationContext = MFSceneSessionRuntimeObjectGetter(
            context, @"_defaultPresentationContext");
    } @catch (__unused NSException *exception) {
        hostTransformer = nil;
        layerPresentationOverrides = nil;
        defaultPresentationContext = nil;
    }
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=presentation-context-host-contract-v151 bundle=%@ scene=%@ phase=%@ contextClass=%@ values=%@ hostTransformer=%@ hostTransformerClass=%@ layerPresentationOverrides=%@ layerPresentationOverridesClass=%@ defaultPresentationContext=%@ defaultPresentationContextClass=%@ readOnly=1 zeroArgumentGettersOnly=1 hostTransformerSetterInvoked=0 layerOverrideBlockInvoked=0 createForLayerTargetInvoked=0 geometrySetterInvoked=0 businessMutation=0",
          bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          phase ?: @"",
          MFSceneSessionRuntimeClassName(context),
          MFSceneSessionReadableValues(context, @[
              @"hostTransformer", @"layerPresentationOverrides",
              @"_defaultPresentationContext", @"resizesHostedContext",
              @"presentedLayerTypes"
          ]),
          MFSceneSessionRuntimeObjectToken(hostTransformer),
          MFSceneSessionRuntimeClassName(hostTransformer),
          MFSceneSessionRuntimeObjectToken(layerPresentationOverrides),
          MFSceneSessionRuntimeClassName(layerPresentationOverrides),
          MFSceneSessionRuntimeObjectToken(defaultPresentationContext),
          MFSceneSessionRuntimeClassName(defaultPresentationContext));
    MFSceneSessionLogObjectABIV151(
        bundleIdentifier, sceneIdentifier, phase,
        @"host-transformer", hostTransformer);
    MFSceneSessionLogObjectABIV151(
        bundleIdentifier, sceneIdentifier, phase,
        @"layer-presentation-overrides", layerPresentationOverrides);
    MFSceneSessionLogObjectABIV151(
        bundleIdentifier, sceneIdentifier, phase,
        @"default-presentation-context", defaultPresentationContext);
}

static id MFSceneSessionFirstLayerHostV151(UIView *presentationView) {
    id rootLayer = MFSceneSessionRuntimeObjectGetter(presentationView, @"layer");
    if (rootLayer == nil) {
        return nil;
    }
    NSMutableArray *pending = [NSMutableArray arrayWithObject:rootLayer];
    for (NSUInteger index = 0;
         pending.count > 0 && index < 128;
         index += 1) {
        id layer = pending.firstObject;
        [pending removeObjectAtIndex:0];
        if ([MFSceneSessionRuntimeClassName(layer) containsString:@"LayerHost"]) {
            return layer;
        }
        id sublayers = MFSceneSessionRuntimeObjectGetter(layer, @"sublayers");
        if ([sublayers isKindOfClass:NSArray.class]) {
            [pending addObjectsFromArray:sublayers];
        }
    }
    return nil;
}

static void MFSceneSessionLogPresenterLayerContractV151(
    NSString *bundleIdentifier,
    NSString *sceneIdentifier,
    id presentationManager,
    id presenter,
    UIView *presentationView
) {
    id rootLayer = MFSceneSessionRuntimeObjectGetter(presentationView, @"layer");
    id firstLayerHost = MFSceneSessionFirstLayerHostV151(presentationView);
    NSArray<NSDictionary<NSString *, id> *> *objects = @[
        @{ @"role": @"presentation-manager",
           @"object": presentationManager ?: NSNull.null },
        @{ @"role": @"presenter", @"object": presenter ?: NSNull.null },
        @{ @"role": @"presentation-view",
           @"object": presentationView ?: NSNull.null },
        @{ @"role": @"presentation-root-layer",
           @"object": rootLayer ?: NSNull.null },
        @{ @"role": @"first-layer-host",
           @"object": firstLayerHost ?: NSNull.null }
    ];
    for (NSDictionary<NSString *, id> *entry in objects) {
        id object = entry[@"object"];
        if (object == NSNull.null) {
            object = nil;
        }
        MFSceneSessionLogObjectABIV151(
            bundleIdentifier,
            sceneIdentifier,
            @"presenter-active-hidden",
            entry[@"role"],
            object
        );
        for (NSString *getterName in @[
                @"layerTarget", @"presentationLayerTarget",
                @"sceneLayerTarget", @"hostLayerTarget"
            ]) {
            id target = nil;
            @try {
                target = MFSceneSessionRuntimeObjectGetter(object, getterName);
            } @catch (__unused NSException *exception) {
                target = nil;
            }
            if (target != nil) {
                MFSceneSessionLogObjectABIV151(
                    bundleIdentifier,
                    sceneIdentifier,
                    @"presenter-active-hidden",
                    [NSString stringWithFormat:@"%@.%@",
                        entry[@"role"] ?: @"object", getterName],
                    target
                );
            }
        }
    }
    Class managerClass = [presentationManager class];
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=presentation-layer-target-contract-v151 bundle=%@ scene=%@ managerClass=%@ presenterClass=%@ presentationViewClass=%@ rootLayerClass=%@ firstLayerHostClass=%@ createForLayerTargetTypes=%@ createForLayerTargetPriorityTypes=%@ readOnly=1 zeroArgumentGettersOnly=1 hostTransformerSetterInvoked=0 layerOverrideBlockInvoked=0 createForLayerTargetInvoked=0 presentationViewFrameMutated=0 clientOrientationMutated=0 hostRevealed=0 businessMutation=0",
          bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          MFSceneSessionRuntimeClassName(presentationManager),
          MFSceneSessionRuntimeClassName(presenter),
          MFSceneSessionRuntimeClassName(presentationView),
          MFSceneSessionRuntimeClassName(rootLayer),
          MFSceneSessionRuntimeClassName(firstLayerHost),
          MFSceneSessionRuntimeMethodTypes(
              managerClass, NO,
              @"createPresenterForLayerTarget:identifier:"),
          MFSceneSessionRuntimeMethodTypes(
              managerClass, NO,
              @"createPresenterForLayerTarget:identifier:priority:"));
}

static void __attribute__((unused))
MFSceneSessionLogSceneViewControllerABIV147(
    NSString *bundleIdentifier,
    NSString *sceneIdentifier
) {
    for (NSString *className in @[
            @"SBDeviceApplicationSceneViewController",
            @"SBApplicationSceneViewController",
            @"SBSceneViewController"
        ]) {
        Class candidate = NSClassFromString(className);
        NSMutableArray<NSString *> *hierarchy = [NSMutableArray array];
        Class current = candidate;
        for (NSUInteger depth = 0;
             current != Nil && depth < 8;
             depth += 1, current = class_getSuperclass(current)) {
            [hierarchy addObject:NSStringFromClass(current) ?: @""];
        }
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=scene-view-controller-key-abi-v147 bundle=%@ scene=%@ className=%@ classPresent=%d hierarchy=%@ initDeviceTypes=%@ initSceneViewTypes=%@ sceneViewTypes=%@ setSceneViewTypes=%@ applicationSceneViewTypes=%@ setApplicationSceneViewTypes=%@ sceneHandleTypes=%@ setSceneHandleTypes=%@ applicationSceneHandleTypes=%@ viewTypes=%@ loadViewTypes=%@ invalidateTypes=%@ readOnly=1",
              bundleIdentifier ?: @"",
              sceneIdentifier ?: @"",
              className,
              candidate != Nil,
              [hierarchy componentsJoinedByString:@">"],
              MFSceneSessionRuntimeMethodTypes(candidate, NO,
                  @"initWithApplication:generatingNewPrimarySceneIfRequired:sceneHandleProvider:displayIdentity:"),
              MFSceneSessionRuntimeMethodTypes(candidate, NO,
                  @"initWithSceneView:"),
              MFSceneSessionRuntimeMethodTypes(candidate, NO, @"sceneView"),
              MFSceneSessionRuntimeMethodTypes(candidate, NO, @"setSceneView:"),
              MFSceneSessionRuntimeMethodTypes(candidate, NO,
                  @"applicationSceneView"),
              MFSceneSessionRuntimeMethodTypes(candidate, NO,
                  @"setApplicationSceneView:"),
              MFSceneSessionRuntimeMethodTypes(candidate, NO, @"sceneHandle"),
              MFSceneSessionRuntimeMethodTypes(candidate, NO,
                  @"setSceneHandle:"),
              MFSceneSessionRuntimeMethodTypes(candidate, NO,
                  @"applicationSceneHandle"),
              MFSceneSessionRuntimeMethodTypes(candidate, NO, @"view"),
              MFSceneSessionRuntimeMethodTypes(candidate, NO, @"loadView"),
              MFSceneSessionRuntimeMethodTypes(candidate, NO, @"invalidate"));
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=scene-view-controller-methods-v147 bundle=%@ className=%@ instanceMethods=%@ classMethods=%@ ivars=%@ readOnly=1",
              bundleIdentifier ?: @"",
              className,
              MFSceneSessionFilteredMethodsV145(candidate, NO),
              MFSceneSessionFilteredMethodsV145(candidate, YES),
              MFSceneSessionFilteredIvarsV145(candidate));
    }
}

static void MFSceneSessionLogPresentationManagerHandoffABIV148(
    NSString *bundleIdentifier,
    NSString *sceneIdentifier,
    id scene,
    id sceneHandle
) {
    id presentationManager = MFSceneSessionRuntimeExactObjectGetter(
        scene, @"uiPresentationManager", @"@16@0:8"
    );
    Class managerClass = [presentationManager class];
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=presentation-manager-handoff-abi-v148 bundle=%@ scene=%@ sceneClass=%@ sceneHandleClass=%@ managerPresent=%d managerClass=%@ uiPresentationManagerTypes=%@ createPresenterTypes=%@ presentersTypes=%@ presentationSceneTypes=%@ sceneTypes=%@ ownerTypes=%@ activePresenterTypes=%@ invalidateTypes=%@ readOnly=1 createPresenterInvoked=0 ownerSetterInvoked=0 businessMutation=0",
          bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          MFSceneSessionRuntimeClassName(scene),
          MFSceneSessionRuntimeClassName(sceneHandle),
          presentationManager != nil,
          MFSceneSessionRuntimeClassName(presentationManager),
          MFSceneSessionRuntimeMethodTypes(
              [scene class], NO, @"uiPresentationManager"),
          MFSceneSessionRuntimeMethodTypes(
              managerClass, NO, @"createPresenterWithIdentifier:"),
          MFSceneSessionRuntimeMethodTypes(
              managerClass, NO, @"presenters"),
          MFSceneSessionRuntimeMethodTypes(
              managerClass, NO, @"presentationScene"),
          MFSceneSessionRuntimeMethodTypes(managerClass, NO, @"scene"),
          MFSceneSessionRuntimeMethodTypes(managerClass, NO, @"owner"),
          MFSceneSessionRuntimeMethodTypes(
              managerClass, NO, @"activePresenter"),
          MFSceneSessionRuntimeMethodTypes(managerClass, NO, @"invalidate"));
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=presentation-manager-handoff-methods-v148 bundle=%@ managerClass=%@ instanceMethods=%@ ivars=%@ readOnly=1 candidateInvoked=0 businessMutation=0",
          bundleIdentifier ?: @"",
          MFSceneSessionRuntimeClassName(presentationManager),
          MFSceneSessionFilteredMethodsV145(managerClass, NO),
          MFSceneSessionFilteredIvarsV145(managerClass));
}

static NSString *MFSceneSessionSizeGetterValueV149(
    id object,
    NSString *selectorName
) {
    if (object == nil) {
        return @"";
    }
    Method method = class_getInstanceMethod(
        [object class], NSSelectorFromString(selectorName)
    );
    char *returnType = method == NULL ? NULL : method_copyReturnType(method);
    BOOL safe = method != NULL && method_getNumberOfArguments(method) == 2 &&
        returnType != NULL && strstr(returnType, "CGSize") != NULL;
    free(returnType);
    if (!safe) {
        return @"";
    }
    @try {
        CGSize (*sendSize)(id, SEL) = (void *)objc_msgSend;
        return NSStringFromCGSize(sendSize(
            object, NSSelectorFromString(selectorName)
        ));
    } @catch (__unused NSException *exception) {
        return @"";
    }
}

static NSString *MFSceneSessionRectGetterValueV149(
    id object,
    NSString *selectorName
) {
    if (object == nil) {
        return @"";
    }
    Method method = class_getInstanceMethod(
        [object class], NSSelectorFromString(selectorName)
    );
    char *returnType = method == NULL ? NULL : method_copyReturnType(method);
    BOOL safe = method != NULL && method_getNumberOfArguments(method) == 2 &&
        returnType != NULL && strstr(returnType, "CGRect") != NULL;
    free(returnType);
    if (!safe) {
        return @"";
    }
    @try {
        CGRect (*sendRect)(id, SEL) = (void *)objc_msgSend;
        return NSStringFromCGRect(sendRect(
            object, NSSelectorFromString(selectorName)
        ));
    } @catch (__unused NSException *exception) {
        return @"";
    }
}

static void MFSceneSessionLogPresentationContextV149(
    NSString *bundleIdentifier,
    NSString *sceneIdentifier,
    id context,
    NSString *phase,
    NSString *contextMutationScope
) {
    Class contextClass = [context class];
    NSMutableArray<NSString *> *knownTypes = [NSMutableArray array];
    for (NSString *selectorName in @[
            @"appearanceStyle", @"setAppearanceStyle:",
            @"contentReferenceSize", @"referenceSize",
            @"preferredContentSize", @"size", @"frame", @"bounds",
            @"interfaceOrientation", @"contentOrientation",
            @"containerOrientation", @"displayConfiguration",
            @"scene", @"presentationView", @"viewController",
            @"sceneViewController"
        ]) {
        NSString *types = MFSceneSessionRuntimeMethodTypes(
            contextClass, NO, selectorName
        );
        if (types.length > 0) {
            [knownTypes addObject:[NSString stringWithFormat:
                @"%@=%@", selectorName, types]];
        }
    }
    NSInteger appearanceStyle = 0;
    NSInteger interfaceOrientation = 0;
    NSInteger contentOrientation = 0;
    NSInteger containerOrientation = 0;
    BOOL appearanceReadable = MFSceneSessionIntegerGetter(
        context, @"appearanceStyle", &appearanceStyle
    );
    BOOL interfaceReadable = MFSceneSessionIntegerGetter(
        context, @"interfaceOrientation", &interfaceOrientation
    );
    BOOL contentReadable = MFSceneSessionIntegerGetter(
        context, @"contentOrientation", &contentOrientation
    );
    BOOL containerReadable = MFSceneSessionIntegerGetter(
        context, @"containerOrientation", &containerOrientation
    );
    id displayConfiguration = MFSceneSessionRuntimeObjectGetter(
        context, @"displayConfiguration"
    );
    id contextScene = MFSceneSessionRuntimeObjectGetter(context, @"scene");
    id presentationView = MFSceneSessionRuntimeObjectGetter(
        context, @"presentationView"
    );
    id viewController = MFSceneSessionRuntimeObjectGetter(
        context, @"viewController"
    );
    id sceneViewController = MFSceneSessionRuntimeObjectGetter(
        context, @"sceneViewController"
    );
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=presentation-context-known-v149 bundle=%@ scene=%@ phase=%@ contextPresent=%d contextClass=%@ knownTypes=%@ contentReferenceSize=%@ referenceSize=%@ preferredContentSize=%@ size=%@ frame=%@ bounds=%@ appearanceReadable=%d appearance=%ld interfaceReadable=%d interface=%ld contentReadable=%d content=%ld containerReadable=%d container=%ld displayClass=%@ sceneClass=%@ presentationViewClass=%@ viewControllerClass=%@ sceneViewControllerClass=%@ contextMutationScope=%@ readOnly=1 newGeometrySetterInvoked=0 ownerSetterInvoked=0 presentationViewFrameMutated=0 clientOrientationMutated=0",
          bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          phase ?: @"",
          context != nil,
          MFSceneSessionRuntimeClassName(context),
          [knownTypes componentsJoinedByString:@"|"],
          MFSceneSessionSizeGetterValueV149(
              context, @"contentReferenceSize"),
          MFSceneSessionSizeGetterValueV149(context, @"referenceSize"),
          MFSceneSessionSizeGetterValueV149(
              context, @"preferredContentSize"),
          MFSceneSessionSizeGetterValueV149(context, @"size"),
          MFSceneSessionRectGetterValueV149(context, @"frame"),
          MFSceneSessionRectGetterValueV149(context, @"bounds"),
          appearanceReadable,
          (long)appearanceStyle,
          interfaceReadable,
          (long)interfaceOrientation,
          contentReadable,
          (long)contentOrientation,
          containerReadable,
          (long)containerOrientation,
          MFSceneSessionRuntimeClassName(displayConfiguration),
          MFSceneSessionRuntimeClassName(contextScene),
          MFSceneSessionRuntimeClassName(presentationView),
          MFSceneSessionRuntimeClassName(viewController),
          MFSceneSessionRuntimeClassName(sceneViewController),
          contextMutationScope ?: @"none-read-only");
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=presentation-context-methods-v149 bundle=%@ scene=%@ phase=%@ contextClass=%@ instanceMethods=%@ ivars=%@ readOnly=1 newContextSetterInvoked=0 ownerSetterInvoked=0 businessMutation=0",
          bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          phase ?: @"",
          MFSceneSessionRuntimeClassName(context),
          MFSceneSessionFilteredMethodsV145(contextClass, NO),
          MFSceneSessionFilteredIvarsV145(contextClass));
    MFSceneSessionLogContextHostContractV151(
        bundleIdentifier,
        sceneIdentifier,
        phase,
        context
    );
}

static BOOL MFSceneSessionGeometrySnapshotMatchesFrame(
    NSDictionary<NSString *, id> *snapshot,
    CGRect targetFrame
) {
    if (![snapshot[@"frameReadable"] boolValue] ||
        CGRectIsEmpty(targetFrame)) {
        return NO;
    }
    NSString *frameValue = [snapshot[@"frame"]
        isKindOfClass:NSString.class] ? snapshot[@"frame"] : @"";
    return CGRectEqualToRect(CGRectFromString(frameValue), targetFrame);
}

// Retained only as an opt-in comparison envelope for old device reports.
// Production close uses MFSceneSystemBackgroundTransition exclusively.
#if defined(MF_SCENE_LEGACY_BACKGROUND_EVIDENCE_ONLY)
// Commit the exact FBScene to the system's running-background lifecycle.
// This is a Scene settings transaction, not a local wrapper-state mutation.
// The preferred ABI mirrors the system's mutable-settings transaction; the
// block API is used only when its object/block contract is verified exactly.
static BOOL __attribute__((unused))
MFSceneSessionCommitSystemBackground(
    id scene,
    NSDictionary<NSString *, id> **detailsOut,
    NSError **error
) {
    NSDictionary<NSString *, id> *before =
        MFSceneSessionPresentationReadiness(scene);
    id expectedClientProcess = MFSceneSessionRuntimeObjectGetter(
        scene, @"clientProcess"
    );
    NSString *sceneIdentifier = MFSceneSessionRuntimeObjectGetter(
        scene, @"identifier"
    );
    id resolvedBefore = [sceneIdentifier isKindOfClass:NSString.class] ?
        MFSceneSessionResolveIdentifier(sceneIdentifier) : nil;
    id mainScreen = MFSceneSessionRuntimeExactClassObjectGetter(
        UIScreen.class, @"mainScreen", @"@16@0:8"
    );
    id displayConfiguration = MFSceneSessionRuntimeExactObjectGetter(
        mainScreen, @"displayConfiguration", @"@16@0:8"
    );
    __block NSUInteger settingsInvocationCount = 0;
    __block BOOL displayConfigurationSetterSucceeded = NO;
    __block BOOL displayConfigurationPreserved = NO;
    __block BOOL foregroundSetterSucceeded = NO;
    __block BOOL backgroundedSetterSucceeded = NO;
    __block BOOL mutableForegroundReadable = NO;
    __block BOOL mutableForeground = YES;
    __block BOOL mutableBackgroundedReadable = NO;
    __block BOOL mutableBackgrounded = NO;
    NSString *route = @"unavailable";
    NSString *exceptionName = @"";
    NSString *exceptionReason = @"";

    void (^applyBackgroundSettings)(id) = ^(id mutableSettings) {
        settingsInvocationCount += 1;
        if (settingsInvocationCount != 1 || mutableSettings == nil) {
            return;
        }
        if (displayConfiguration != nil &&
            MFSceneSessionObjectArgumentsVoidMethod(
                mutableSettings, @"setDisplayConfiguration:", 1)) {
            void (*setObject)(id, SEL, id) = (void *)objc_msgSend;
            setObject(
                mutableSettings,
                NSSelectorFromString(@"setDisplayConfiguration:"),
                displayConfiguration
            );
            displayConfigurationSetterSucceeded = YES;
            displayConfigurationPreserved = MFSceneSessionRuntimeObjectGetter(
                mutableSettings, @"displayConfiguration"
            ) == displayConfiguration;
        }
        foregroundSetterSucceeded = MFSceneSessionSetInteger(
            mutableSettings, @"setForeground:", 0
        );
        backgroundedSetterSucceeded = MFSceneSessionSetInteger(
            mutableSettings, @"setBackgrounded:", 1
        );
        mutableForegroundReadable = MFSceneSessionBoolGetter(
            mutableSettings, @"isForeground", &mutableForeground
        );
        mutableBackgroundedReadable = MFSceneSessionBoolGetter(
            mutableSettings, @"isBackgrounded", &mutableBackgrounded
        );
    };

    @try {
        if (scene != nil &&
            MFSceneSessionObjectArgumentsVoidMethod(
                scene, @"updateSettings:withTransitionContext:", 2)) {
            id mutableSettings = MFSceneSessionRuntimeObjectGetter(
                scene, @"mutableSettings"
            );
            if (mutableSettings != nil) {
                applyBackgroundSettings(mutableSettings);
                if (settingsInvocationCount == 1 &&
                    displayConfigurationSetterSucceeded &&
                    displayConfigurationPreserved &&
                    foregroundSetterSucceeded &&
                    backgroundedSetterSucceeded &&
                    mutableForegroundReadable && !mutableForeground &&
                    mutableBackgroundedReadable && mutableBackgrounded) {
                    void (*updateSettings)(id, SEL, id, id) =
                        (void *)objc_msgSend;
                    updateSettings(
                        scene,
                        NSSelectorFromString(
                            @"updateSettings:withTransitionContext:"
                        ),
                        mutableSettings,
                        nil
                    );
                    route = @"scene-update-settings-transition";
                }
            }
        }
        if ([route isEqualToString:@"unavailable"] &&
            scene != nil && MFSceneSessionObjectArgumentsVoidMethod(
                scene, @"updateSettingsWithBlock:", 1)) {
            settingsInvocationCount = 0;
            displayConfigurationSetterSucceeded = NO;
            displayConfigurationPreserved = NO;
            foregroundSetterSucceeded = NO;
            backgroundedSetterSucceeded = NO;
            mutableForegroundReadable = NO;
            mutableForeground = YES;
            mutableBackgroundedReadable = NO;
            mutableBackgrounded = NO;
            void (*updateWithBlock)(id, SEL, id) = (void *)objc_msgSend;
            updateWithBlock(
                scene,
                NSSelectorFromString(@"updateSettingsWithBlock:"),
                applyBackgroundSettings
            );
            if (settingsInvocationCount == 1 &&
                displayConfigurationSetterSucceeded &&
                displayConfigurationPreserved &&
                foregroundSetterSucceeded &&
                backgroundedSetterSucceeded &&
                mutableForegroundReadable && !mutableForeground &&
                mutableBackgroundedReadable && mutableBackgrounded) {
                route = @"scene-update-settings-block";
            }
        }
    } @catch (NSException *exception) {
        exceptionName = exception.name ?: @"";
        exceptionReason = exception.reason ?: @"";
    }

    NSDictionary<NSString *, id> *after =
        MFSceneSessionPresentationReadiness(scene);
    id observedClientProcess = MFSceneSessionRuntimeObjectGetter(
        scene, @"clientProcess"
    );
    id resolvedAfter = [sceneIdentifier isKindOfClass:NSString.class] ?
        MFSceneSessionResolveIdentifier(sceneIdentifier) : nil;
    BOOL exactIdentityPreserved = scene != nil &&
        expectedClientProcess != nil &&
        observedClientProcess == expectedClientProcess &&
        resolvedBefore == scene &&
        (resolvedAfter == scene || resolvedAfter == nil);
    BOOL systemBackgroundReadback =
        [after[@"foregroundReadable"] boolValue] &&
        ![after[@"foreground"] boolValue] &&
        [after[@"backgroundedReadable"] boolValue] &&
        [after[@"backgrounded"] boolValue];
    BOOL committed = ![route isEqualToString:@"unavailable"] &&
        exceptionName.length == 0 && exactIdentityPreserved &&
        systemBackgroundReadback;
    NSDictionary<NSString *, id> *details = @{
        @"route": route,
        @"sceneIdentifier": [sceneIdentifier isKindOfClass:NSString.class] ?
            sceneIdentifier : @"",
        @"sceneToken": MFSceneSessionRuntimeObjectToken(scene),
        @"resolvedBeforeToken": MFSceneSessionRuntimeObjectToken(resolvedBefore),
        @"resolvedAfterToken": MFSceneSessionRuntimeObjectToken(resolvedAfter),
        @"resolverAfterState": resolvedAfter == scene ? @"same-scene" :
            (resolvedAfter == nil ? @"not-enumerated" : @"replaced"),
        @"expectedClientProcessToken":
            MFSceneSessionRuntimeObjectToken(expectedClientProcess),
        @"observedClientProcessToken":
            MFSceneSessionRuntimeObjectToken(observedClientProcess),
        @"settingsInvocationCount": @(settingsInvocationCount),
        @"displayConfigurationClass":
            MFSceneSessionRuntimeClassName(displayConfiguration),
        @"displayConfigurationSetterSucceeded":
            @(displayConfigurationSetterSucceeded),
        @"displayConfigurationPreserved":
            @(displayConfigurationPreserved),
        @"foregroundSetterSucceeded": @(foregroundSetterSucceeded),
        @"backgroundedSetterSucceeded": @(backgroundedSetterSucceeded),
        @"mutableForegroundReadable": @(mutableForegroundReadable),
        @"mutableForeground": @(mutableForeground),
        @"mutableBackgroundedReadable": @(mutableBackgroundedReadable),
        @"mutableBackgrounded": @(mutableBackgrounded),
        @"exactIdentityPreserved": @(exactIdentityPreserved),
        @"systemBackgroundReadback": @(systemBackgroundReadback),
        @"systemLifecycleReadback": @NO,
        @"before": before ?: @{},
        @"after": after ?: @{},
        @"exceptionName": exceptionName,
        @"exceptionReason": exceptionReason,
        @"recurringOwnerPollUsed": @NO
    };
    if (detailsOut != NULL) {
        *detailsOut = details;
    }
    if (!committed && error != NULL) {
        *error = MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorSceneTransactionFailed,
            @"The exact App Scene did not commit the verified system background lifecycle.",
            details
        );
    }
    return committed;
}

static NSDictionary<NSString *, id> *
MFSceneSessionSystemBackgroundLifecycleReadback(
    id scene,
    id sceneHandle,
    id expectedClientProcess,
    NSString *sceneIdentifier
) {
    NSDictionary<NSString *, id> *readiness =
        MFSceneSessionPresentationReadiness(scene);
    id observedClientProcess = MFSceneSessionRuntimeObjectGetter(
        scene, @"clientProcess"
    );
    id resolvedScene = sceneIdentifier.length > 0 ?
        MFSceneSessionResolveIdentifier(sceneIdentifier) : nil;
    id handleScene = MFSceneSessionRuntimeExactObjectGetter(
        sceneHandle, @"sceneIfExists", @"@16@0:8"
    );
    BOOL resolverIdentityCompatible =
        resolvedScene == scene || resolvedScene == nil;
    BOOL exactRetainedIdentity = scene != nil && sceneHandle != nil &&
        expectedClientProcess != nil &&
        observedClientProcess == expectedClientProcess &&
        handleScene == scene && resolverIdentityCompatible;
    BOOL settingsBackgrounded =
        [readiness[@"foregroundReadable"] boolValue] &&
        ![readiness[@"foreground"] boolValue] &&
        [readiness[@"backgroundedReadable"] boolValue] &&
        [readiness[@"backgrounded"] boolValue];
    BOOL processReleasedFromForeground =
        [readiness[@"processRunningReadable"] boolValue] &&
        [readiness[@"processRunning"] boolValue] &&
        [readiness[@"processForegroundReadable"] boolValue] &&
        ![readiness[@"processForeground"] boolValue] &&
        [readiness[@"processVisibilityReadable"] boolValue] &&
        [readiness[@"processVisibility"] integerValue] != 2;
    BOOL sceneReleasedFromForeground =
        [readiness[@"contentStateReadable"] boolValue] &&
        [readiness[@"contentState"] integerValue] != 2;
    BOOL committed = exactRetainedIdentity && settingsBackgrounded &&
        processReleasedFromForeground && sceneReleasedFromForeground;
    return @{
        @"committed": @(committed),
        @"exactRetainedIdentity": @(exactRetainedIdentity),
        @"resolverIdentityCompatible": @(resolverIdentityCompatible),
        @"resolverState": resolvedScene == scene ? @"same-scene" :
            (resolvedScene == nil ? @"not-enumerated" : @"replaced"),
        @"sceneToken": MFSceneSessionRuntimeObjectToken(scene),
        @"handleToken": MFSceneSessionRuntimeObjectToken(sceneHandle),
        @"handleSceneToken": MFSceneSessionRuntimeObjectToken(handleScene),
        @"resolvedSceneToken": MFSceneSessionRuntimeObjectToken(resolvedScene),
        @"expectedClientProcessToken":
            MFSceneSessionRuntimeObjectToken(expectedClientProcess),
        @"observedClientProcessToken":
            MFSceneSessionRuntimeObjectToken(observedClientProcess),
        @"settingsBackgrounded": @(settingsBackgrounded),
        @"processReleasedFromForeground": @(
            processReleasedFromForeground),
        @"sceneReleasedFromForeground": @(
            sceneReleasedFromForeground),
        @"readiness": readiness ?: @{},
        @"readOnly": @YES
    };
}
#endif

static NSDictionary<NSString *, id> *MFSceneSessionMethodContract(
    Class candidate,
    BOOL classMethod,
    NSString *selectorName,
    NSString *requiredTypes
) {
    NSString *actualTypes = MFSceneSessionRuntimeMethodTypes(
        candidate,
        classMethod,
        selectorName
    );
    return @{
        @"selector": selectorName,
        @"requiredTypes": requiredTypes,
        @"actualTypes": actualTypes,
        @"exact": @([actualTypes isEqualToString:requiredTypes])
    };
}

static NSDictionary<NSString *, id> *MFSceneSessionRuntimeContracts(
    NSString *bundleIdentifier
) {
    Class coordinatorClass = NSClassFromString(@"SBSceneManagerCoordinator");
    Class mainDisplayClass = NSClassFromString(@"SBMainDisplaySceneManager");
    Class entityClass = NSClassFromString(@"SBDeviceApplicationSceneEntity");
    Class handleClass = NSClassFromString(@"SBDeviceApplicationSceneHandle");
    Class applicationControllerClass = NSClassFromString(@"SBApplicationController");
    return @{
        @"implementation": @"system-scene-resolver-plus-owner-cold-launch",
        @"packageVersion": MFCandidatePackageVersion,
        @"runtimeEvidence": @"0.8.8-offline-contracts-device-runtime-pending",
        @"ownerInputContractComplete": @YES,
        @"targetBundleIdentifier": bundleIdentifier ?: @"",
        @"sourceBackgroundGate": @"none-production-requests-resolve-target-system-state",
        @"generatingNewPrimarySceneIfRequired": @NO,
        @"sceneHandleProviderRole": @"SBMainDisplaySceneManager-instance",
        @"targetSceneReadiness": @"cold-owner-launch-or-adopt-existing-foreground-or-retained-owner-resume; missing-owner-background-stops-for-diagnostics",
        @"directFrontBoardSceneFactoryUsed": @YES,
        @"frontBoardSceneFactoryOwnership":
            @"only after system entity handle, workspace context, process identity, and mutable parameters are complete",
        @"directFrontBoardSceneDestroyUsed": @NO,
        @"ownerSceneCleanupPolicy": @"presenter-only-close; cold owner lease retained when available; existing system Scene remains authoritative",
        @"presenterCloseOrder": @[@"deactivate", @"invalidate"],
        @"applicationController": MFSceneSessionMethodContract(
            applicationControllerClass, YES, @"sharedInstance", @"@16@0:8"),
        @"applicationLookup": MFSceneSessionMethodContract(
            applicationControllerClass, NO,
            @"applicationWithBundleIdentifier:", @"@24@0:8@16"),
        @"mainDisplaySceneManager": MFSceneSessionMethodContract(
            coordinatorClass, YES,
            @"mainDisplaySceneManager", @"@16@0:8"),
        @"displayIdentity": MFSceneSessionMethodContract(
            mainDisplayClass, NO, @"displayIdentity", @"@16@0:8"),
        @"externalApplicationSceneHandles": MFSceneSessionMethodContract(
            mainDisplayClass, NO,
            @"externalApplicationSceneHandles", @"@16@0:8"),
        @"sceneEntityInitializer": MFSceneSessionMethodContract(
            entityClass, NO,
            @"initWithApplication:generatingNewPrimarySceneIfRequired:sceneHandleProvider:displayIdentity:",
            @"@44@0:8@16B24@28@36"),
        @"entitySceneHandle": MFSceneSessionMethodContract(
            entityClass, NO, @"sceneHandle", @"@16@0:8"),
        @"handleSceneIfExists": MFSceneSessionMethodContract(
            handleClass, NO, @"sceneIfExists", @"@16@0:8")
    };
}

static NSDictionary<NSString *, id> *
MFSceneSessionExactExistingAdoptionContracts(NSString *bundleIdentifier) {
    Class coordinatorClass = NSClassFromString(@"SBSceneManagerCoordinator");
    Class mainDisplayClass = NSClassFromString(@"SBMainDisplaySceneManager");
    Class handleClass = NSClassFromString(@"SBDeviceApplicationSceneHandle");
    Class applicationControllerClass = NSClassFromString(
        @"SBApplicationController"
    );
    return @{
        @"implementation": @"exact-existing-scene-owner-resume-and-presenter",
        @"targetBundleIdentifier": bundleIdentifier ?: @"",
        @"identityPolicy":
            @"unique-external-handle-plus-exact-scene-handle-process-pointers",
        @"allowedMutationScope":
            @"exact-owner-reconciliation-plus-existing-scene-update-plus-floating-presenter",
        @"callsSceneEntityInitializer": @YES,
        @"entityInitializerPolicy":
            @"only-if-owner-record-missing-and-returned-handle-scene-match-exact-expected-identity",
        @"callsProcessLaunch": @NO,
        @"callsWorkspaceRequest": @YES,
        @"workspaceRequestPolicy": @"transition-inputs-only-never-bundle-open",
        @"callsOwnerDefinitionTransaction": @YES,
        @"callsFBUpdateSceneTransaction": @YES,
        @"callsFrontBoardSceneFactory": @NO,
        @"callsDirectSceneActivation": @NO,
        @"createsFloatingScenePresenter": @YES,
        @"applicationController": MFSceneSessionMethodContract(
            applicationControllerClass, YES, @"sharedInstance", @"@16@0:8"),
        @"applicationLookup": MFSceneSessionMethodContract(
            applicationControllerClass, NO,
            @"applicationWithBundleIdentifier:", @"@24@0:8@16"),
        @"mainDisplaySceneManager": MFSceneSessionMethodContract(
            coordinatorClass, YES,
            @"mainDisplaySceneManager", @"@16@0:8"),
        @"externalApplicationSceneHandles": MFSceneSessionMethodContract(
            mainDisplayClass, NO,
            @"externalApplicationSceneHandles", @"@16@0:8"),
        @"handleSceneIfExists": MFSceneSessionMethodContract(
            handleClass, NO, @"sceneIfExists", @"@16@0:8")
    };
}

static BOOL MFSceneSessionSendVoidExact(
    id target,
    NSString *selectorName,
    NSError **error
) {
    if (target == nil || !MFSceneSessionRuntimeHasExactMethod(
            [target class], NO, selectorName, @"v16@0:8")) {
        if (error != NULL) {
            *error = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorCloseFailed,
                @"A presenter cleanup selector did not match its verified ABI.",
                @{
                    @"receiverClass": MFSceneSessionRuntimeClassName(target),
                    @"selector": selectorName,
                    @"actualTypes": target == nil ? @"" :
                        MFSceneSessionRuntimeMethodTypes(
                            [target class], NO, selectorName)
                }
            );
        }
        return NO;
    }
    @try {
        void (*sendVoid)(id, SEL) = (void *)objc_msgSend;
        sendVoid(target, NSSelectorFromString(selectorName));
        return YES;
    } @catch (NSException *exception) {
        if (error != NULL) {
            *error = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorCloseFailed,
                @"The system presenter raised an exception during cleanup.",
                @{
                    @"selector": selectorName,
                    @"exceptionName": exception.name ?: @"",
                    @"exceptionReason": exception.reason ?: @""
                }
            );
        }
        return NO;
    }
}

static void MFSceneSessionDestroyPresenter(id presenter) {
    if (presenter == nil) {
        return;
    }
    MFSceneSessionSendVoidExact(presenter, @"deactivate", NULL);
    MFSceneSessionSendVoidExact(presenter, @"invalidate", NULL);
}

static BOOL MFSceneSessionInvalidateSceneViewController(
    id sceneViewController,
    NSError **error
) {
    if (sceneViewController == nil) {
        return YES;
    }
    return MFSceneSessionSendVoidExact(
        sceneViewController, @"invalidate", error
    );
}

static BOOL MFSceneSessionCreatePresenterHostView(
    id scene,
    NSString *bundleIdentifier,
    NSString *sceneIdentifier,
    CGSize referenceSize,
    NSInteger contentOrientation,
    NSInteger containerOrientation,
    BOOL crossOrientationPresentation,
    id *presentationManagerOut,
    id *presenterOut,
    UIView **hostViewOut,
    NSDictionary<NSString *, id> **detailsOut,
    NSError **error
);

@interface MFHostedSceneSessionIOS17 : NSObject <MFHostedSceneSession>

@property (nonatomic, strong) MFScenePreservationResult *preservationResult;
@property (nonatomic, copy, readwrite) NSString *sessionIdentifier;
@property (nonatomic, copy, readwrite) NSString *bundleIdentifier;
@property (nonatomic, assign, readwrite) MFHostedSceneSessionPhase phase;
@property (nonatomic, strong, readwrite) UIView *hostView;
@property (nonatomic, strong) id sceneEntity;
@property (nonatomic, strong) id sceneHandle;
@property (nonatomic, strong) id scene;
@property (nonatomic, strong) id presentationManager;
@property (nonatomic, strong) id scenePresenter;
@property (nonatomic, strong) id sceneViewController;
@property (nonatomic, strong) UIView *sceneViewControllerRootView;
@property (nonatomic, strong) UIView *nativeContentView;
@property (nonatomic, assign) BOOL sceneViewControllerInvalidated;
@property (nonatomic, copy) NSString *sceneIdentifier;
@property (nonatomic, copy) NSDictionary<NSString *, id> *hostDetails;
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, id> *> *events;
@property (nonatomic, copy) NSDictionary<NSString *, id> *runtimeContracts;
@property (nonatomic, copy) NSArray *ownerObjects;
@property (nonatomic, strong) id application;
@property (nonatomic, strong) NSDate *lifecycleStartedAt;
@property (nonatomic, strong)
    NSMutableArray<NSDictionary<NSString *, id> *> *lifecycleSnapshots;
#if defined(MF_SCENE_LEGACY_BACKGROUND_EVIDENCE_ONLY)
@property (nonatomic, assign) NSUInteger
    keepAliveBackgroundVerificationGeneration;
#endif

- (void)captureLifecycleSnapshotWithStage:(NSString *)stage;
- (BOOL)invalidateSceneViewControllerIfNeeded:(NSError **)error;
#if defined(MF_SCENE_LEGACY_BACKGROUND_EVIDENCE_ONLY)
- (void)verifyKeepAliveSystemBackgroundWithInitialDetails:
            (NSDictionary<NSString *, id> *)initialDetails
                                      expectedScene:(id)expectedScene
                                     expectedHandle:(id)expectedHandle
                              expectedClientProcess:(id)expectedClientProcess
                                         generation:(NSUInteger)generation
                                            attempt:(NSUInteger)attempt
                                          startedAt:(NSDate *)startedAt
                                         completion:
    (MFHostedSceneSessionCloseCompletion)completion;
#endif

@end

@implementation MFHostedSceneSessionIOS17
MF_LIVE_OBJECTS_TRACK(MFHostedSceneSessionIOS17)

- (id)sceneObject {
    return self.scene;
}

- (id)sceneHandleObject {
    return self.sceneHandle;
}

- (id)sceneEntityObject {
    return self.sceneEntity;
}

- (id)scenePresenterObject {
    return self.scenePresenter;
}

- (id)sceneViewControllerObject {
    return self.sceneViewController;
}

- (UIView *)sceneViewControllerRootViewObject {
    return self.sceneViewControllerRootView;
}

- (UIView *)nativeContentViewObject {
    return self.nativeContentView;
}

- (id)applicationObject {
    return self.application;
}

- (NSString *)sceneIdentifierValue {
    return self.sceneIdentifier ?: @"";
}

- (BOOL)usesDirectNativeSceneViewHost {
    return [self.hostDetails[@"directNativeSceneViewHost"] boolValue] &&
        [self.hostDetails[@"controllerOwnedNativeSceneViewHost"]
            boolValue] &&
        [self.hostDetails[@"nativeSceneViewHandleIdentityVerified"]
            boolValue] && self.sceneViewController != nil &&
        !self.sceneViewControllerInvalidated;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"sessionIdentifier": self.sessionIdentifier ?: @"",
        @"bundleIdentifier": self.bundleIdentifier ?: @"",
        @"phase": @(self.phase),
        @"sceneIdentifier": self.sceneIdentifier ?: @"",
        @"entityClass": MFSceneSessionRuntimeClassName(self.sceneEntity),
        @"entityToken": MFSceneSessionRuntimeObjectToken(self.sceneEntity),
        @"handleClass": MFSceneSessionRuntimeClassName(self.sceneHandle),
        @"handleToken": MFSceneSessionRuntimeObjectToken(self.sceneHandle),
        @"sceneClass": MFSceneSessionRuntimeClassName(self.scene),
        @"sceneToken": MFSceneSessionRuntimeObjectToken(self.scene),
        @"presentationManagerClass":
            MFSceneSessionRuntimeClassName(self.presentationManager),
        @"scenePresenterClass": MFSceneSessionRuntimeClassName(self.scenePresenter),
        @"sceneViewControllerClass":
            MFSceneSessionRuntimeClassName(self.sceneViewController),
        @"sceneViewControllerToken":
            MFSceneSessionRuntimeObjectToken(self.sceneViewController),
        @"sceneViewControllerInvalidated": @(
            self.sceneViewControllerInvalidated),
        @"sceneViewControllerRootViewClass":
            MFSceneSessionRuntimeClassName(self.sceneViewControllerRootView),
        @"sceneViewControllerRootViewToken":
            MFSceneSessionRuntimeObjectToken(self.sceneViewControllerRootView),
        @"nativeContentViewClass":
            MFSceneSessionRuntimeClassName(self.nativeContentView),
        @"nativeContentViewToken":
            MFSceneSessionRuntimeObjectToken(self.nativeContentView),
        @"hostClass": MFSceneSessionRuntimeClassName(self.hostView),
        @"hostBounds": self.hostView == nil ? @"" :
            NSStringFromCGRect(self.hostView.bounds),
        @"hostWindowAttached": @(self.hostView.window != nil),
        @"ownerObjectCount": @(self.ownerObjects.count),
        @"hostDetails": self.hostDetails ?: @{},
        @"events": self.events ?: @[],
        @"targetLifecycleSnapshots": [self.lifecycleSnapshots copy] ?: @[],
        @"presentationReadiness":
            MFSceneSessionPresentationReadiness(self.scene),
        @"runtimeContracts": self.runtimeContracts ?: @{}
    };
}

- (BOOL)invalidateSceneViewControllerIfNeeded:(NSError **)error {
    id sceneViewController = self.sceneViewController;
    if (sceneViewController == nil || self.sceneViewControllerInvalidated) {
        self.sceneViewController = nil;
        self.sceneViewControllerRootView = nil;
        self.nativeContentView = nil;
        return YES;
    }
    self.sceneViewControllerInvalidated = YES;
    self.sceneViewController = nil;
    self.sceneViewControllerRootView = nil;
    self.nativeContentView = nil;
    return MFSceneSessionInvalidateSceneViewController(
        sceneViewController, error
    );
}

- (void)captureLifecycleSnapshotWithStage:(NSString *)stage {
    if (self.lifecycleSnapshots == nil) {
        self.lifecycleSnapshots = [NSMutableArray array];
    }
    [self.lifecycleSnapshots addObject:MFSceneSessionTargetLifecycleSnapshot(
        stage,
        self.scene,
        self.sceneHandle,
        self.application,
        self.lifecycleStartedAt
    )];
}

- (void)refreshOpeningPresentationWithCompletion:
        (MFHostedSceneSessionPresentationRefreshCompletion)completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self refreshOpeningPresentationWithCompletion:completion];
        });
        return;
    }
    if (self.phase != MFHostedSceneSessionPhaseReady || self.scene == nil ||
        self.sceneHandle == nil || self.scenePresenter == nil ||
        self.sceneIdentifier.length == 0) {
        NSError *error = MFSceneSessionError(
            MFSceneSessionProviderErrorBusy,
            @"The Scene presenter is unavailable for an opening refresh."
        );
        if (completion != nil) {
            completion(nil, error);
        }
        return;
    }

    id expectedScene = self.scene;
    id expectedHandle = self.sceneHandle;
    id expectedApplication = self.application;
    id expectedClientProcess = MFSceneSessionRuntimeObjectGetter(
        expectedScene, @"clientProcess");
    UIView *oldHostView = self.hostView;
    id oldPresenter = self.scenePresenter;
    MFSceneSessionLogGeometryAuthoritiesV137(
        self.bundleIdentifier,
        @"replacement-before-invalidate",
        expectedScene,
        nil,
        oldHostView);
    [self captureLifecycleSnapshotWithStage:
        @"opening-native-presenter-refresh-before-close"];

    NSError *deactivateError = nil;
    if (!MFSceneSessionSendVoidExact(
            oldPresenter, @"deactivate", &deactivateError)) {
        NSLog(@"[MeiFlow] small-window opening-presenter-refresh stage=deactivate-failed bundle=%@ error=%@ systemBackgroundMutation=0",
              self.bundleIdentifier ?: @"",
              deactivateError.localizedDescription ?: @"");
        if (completion != nil) {
            completion(nil, deactivateError);
        }
        return;
    }
    NSError *invalidateError = nil;
    if (!MFSceneSessionSendVoidExact(
            oldPresenter, @"invalidate", &invalidateError)) {
        NSError *reactivateError = nil;
        BOOL reactivated = MFSceneSessionSendVoidExact(
            oldPresenter, @"activate", &reactivateError);
        self.phase = reactivated ? MFHostedSceneSessionPhaseReady :
            MFHostedSceneSessionPhaseFailed;
        NSLog(@"[MeiFlow] small-window opening-presenter-refresh stage=invalidate-failed bundle=%@ reactivated=%d error=%@ reactivateError=%@ systemBackgroundMutation=0",
              self.bundleIdentifier ?: @"",
              reactivated,
              invalidateError.localizedDescription ?: @"",
              reactivateError.localizedDescription ?: @"");
        if (completion != nil) {
            completion(nil, invalidateError ?: reactivateError);
        }
        return;
    }

    self.scenePresenter = nil;
    self.presentationManager = nil;
    self.hostView = nil;
    dispatch_async(dispatch_get_main_queue(), ^{
        id resolvedScene = MFSceneSessionResolveIdentifier(
            self.sceneIdentifier);
        id handleScene = MFSceneSessionRuntimeExactObjectGetter(
            expectedHandle, @"sceneIfExists", @"@16@0:8");
        id observedClientProcess = MFSceneSessionRuntimeObjectGetter(
            expectedScene, @"clientProcess");
        BOOL sameScene = self.scene == expectedScene &&
            resolvedScene == expectedScene;
        BOOL sameHandle = self.sceneHandle == expectedHandle &&
            handleScene == expectedScene;
        BOOL sameApplication = self.application == expectedApplication;
        BOOL sameClientProcess = expectedClientProcess != nil &&
            observedClientProcess == expectedClientProcess;
        if (!sameScene || !sameHandle || !sameApplication ||
            !sameClientProcess) {
            self.phase = MFHostedSceneSessionPhaseFailed;
            NSError *error = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorTargetSceneMismatch,
                @"The opening presenter refresh changed the exact App task identity.",
                @{
                    @"sameScene": @(sameScene),
                    @"sameHandle": @(sameHandle),
                    @"sameApplication": @(sameApplication),
                    @"sameClientProcess": @(sameClientProcess)
                });
            NSLog(@"[MeiFlow] small-window opening-presenter-refresh stage=identity-rejected bundle=%@ sameScene=%d sameHandle=%d sameApplication=%d sameClientProcess=%d systemBackgroundMutation=0",
                  self.bundleIdentifier ?: @"",
                  sameScene,
                  sameHandle,
                  sameApplication,
                  sameClientProcess);
            if (completion != nil) {
                completion(nil, error);
            }
            return;
        }

        id replacementManager = nil;
        id replacementPresenter = nil;
        UIView *replacementHost = nil;
        NSDictionary<NSString *, id> *replacementDetails = nil;
        NSError *replacementError = nil;
        BOOL created = MFSceneSessionCreatePresenterHostView(
            expectedScene,
            self.bundleIdentifier,
            self.sceneIdentifier,
            CGSizeZero,
            UIInterfaceOrientationUnknown,
            UIInterfaceOrientationUnknown,
            NO,
            &replacementManager,
            &replacementPresenter,
            &replacementHost,
            &replacementDetails,
            &replacementError);
        if (!created || replacementHost == nil) {
            self.phase = MFHostedSceneSessionPhaseFailed;
            NSLog(@"[MeiFlow] small-window opening-presenter-refresh stage=create-failed bundle=%@ sameScene=1 sameHandle=1 sameApplication=1 sameClientProcess=1 error=%@ systemBackgroundMutation=0",
                  self.bundleIdentifier ?: @"",
                  replacementError.localizedDescription ?: @"");
            if (completion != nil) {
                completion(nil, replacementError ?: MFSceneSessionError(
                    MFSceneSessionProviderErrorPresentationViewUnavailable,
                    @"The opening refresh did not return a replacement presentation view."));
            }
            return;
        }

        self.presentationManager = replacementManager;
        self.scenePresenter = replacementPresenter;
        self.hostView = replacementHost;
        NSMutableDictionary<NSString *, id> *updatedDetails =
            [self.hostDetails mutableCopy] ?:
                [NSMutableDictionary dictionary];
        updatedDetails[@"openingNativePresentationRefresh"] =
            replacementDetails ?: @{};
        updatedDetails[@"openingNativePresentationRefreshUsed"] = @YES;
        updatedDetails[@"openingNativePresentationRefreshSystemBackgroundMutation"] = @NO;
        self.hostDetails = [updatedDetails copy];
        self.phase = MFHostedSceneSessionPhaseReady;
        [self captureLifecycleSnapshotWithStage:
            @"opening-native-presenter-refresh-completed"];
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=opening-refresh-result-v120 bundle=%@ sameScene=1 sameHandle=1 sameApplication=1 sameClientProcess=1 oldPresenter=%@ replacementPresenter=%@ oldHost=%@ replacementHost=%@ oldHostBounds=%@ replacementHostBounds=%@ systemBackgroundMutation=0 businessMutation=0",
              self.bundleIdentifier ?: @"",
              MFSceneSessionRuntimeObjectToken(oldPresenter),
              MFSceneSessionRuntimeObjectToken(replacementPresenter),
              MFSceneSessionRuntimeObjectToken(oldHostView),
              MFSceneSessionRuntimeObjectToken(replacementHost),
              oldHostView == nil ? @"" :
                NSStringFromCGRect(oldHostView.bounds),
              NSStringFromCGRect(replacementHost.bounds));
        MFSceneSessionLogGeometryAuthoritiesV137(
            self.bundleIdentifier,
            @"replacement-after-create",
            expectedScene,
            nil,
            replacementHost);
        if (completion != nil) {
            completion(replacementHost, nil);
        }
    });
}

- (void)closeWithCompletion:(MFHostedSceneSessionCloseCompletion)completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self closeWithCompletion:completion];
        });
        return;
    }
    if (self.phase == MFHostedSceneSessionPhaseClosed) {
        if (completion != nil) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(nil); });
        }
        return;
    }
    if (self.phase == MFHostedSceneSessionPhaseClosing) {
        NSError *error = MFSceneSessionError(
            MFSceneSessionProviderErrorBusy,
            @"The Scene presenter is already closing."
        );
        if (completion != nil) {
            dispatch_async(dispatch_get_main_queue(), ^{ completion(error); });
        }
        return;
    }

    self.phase = MFHostedSceneSessionPhaseClosing;
    [self captureLifecycleSnapshotWithStage:@"close-before-deactivate"];
    NSError *closeError = nil;
    BOOL directNativeHost = [self usesDirectNativeSceneViewHost];
    if (directNativeHost) {
        @try {
            [self.hostView removeFromSuperview];
        } @catch (NSException *exception) {
            closeError = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorCloseFailed,
                @"The direct native Scene view could not be detached.",
                @{
                    @"exceptionName": exception.name ?: @"",
                    @"exceptionReason": exception.reason ?: @""
                });
        }
        [self captureLifecycleSnapshotWithStage:
            @"close-after-direct-native-host-detach"];
        NSError *controllerError = nil;
        if (![self invalidateSceneViewControllerIfNeeded:
                &controllerError] && closeError == nil) {
            closeError = controllerError;
        }
        [self captureLifecycleSnapshotWithStage:
            @"close-after-scene-view-controller-invalidate"];
    } else {
        NSError *stepError = nil;
        if (!MFSceneSessionSendVoidExact(
                self.scenePresenter, @"deactivate", &stepError)) {
            closeError = stepError;
        }
        [self captureLifecycleSnapshotWithStage:@"close-after-deactivate"];
        stepError = nil;
        if (!MFSceneSessionSendVoidExact(
                self.scenePresenter, @"invalidate", &stepError) &&
            closeError == nil) {
            closeError = stepError;
        }
        [self captureLifecycleSnapshotWithStage:@"close-after-invalidate"];
    }

    self.hostView = nil;
    self.scenePresenter = nil;
    self.presentationManager = nil;
    self.sceneViewController = nil;
    self.scene = nil;
    self.sceneHandle = nil;
    self.sceneEntity = nil;
    self.application = nil;
    self.ownerObjects = nil;
    self.phase = closeError == nil ?
        MFHostedSceneSessionPhaseClosed : MFHostedSceneSessionPhaseFailed;
    if (completion != nil) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(closeError); });
    }
}

#if defined(MF_SCENE_LEGACY_BACKGROUND_EVIDENCE_ONLY)
- (void)verifyKeepAliveSystemBackgroundWithInitialDetails:
            (NSDictionary<NSString *, id> *)initialDetails
                                      expectedScene:(id)expectedScene
                                     expectedHandle:(id)expectedHandle
                              expectedClientProcess:(id)expectedClientProcess
                                         generation:(NSUInteger)generation
                                            attempt:(NSUInteger)attempt
                                          startedAt:(NSDate *)startedAt
                                         completion:
            (MFHostedSceneSessionCloseCompletion)completion {
    if (generation != self.keepAliveBackgroundVerificationGeneration) {
        return;
    }
    NSDictionary<NSString *, id> *verification =
        MFSceneSessionSystemBackgroundLifecycleReadback(
            expectedScene,
            expectedHandle,
            expectedClientProcess,
            self.sceneIdentifier ?: @"");
    NSTimeInterval elapsed = MAX(0.0, -startedAt.timeIntervalSinceNow);
    BOOL committed = self.scene == expectedScene &&
        self.sceneHandle == expectedHandle &&
        [verification[@"committed"] boolValue];
    if (committed) {
        NSMutableDictionary<NSString *, id> *systemBackground =
            [initialDetails mutableCopy] ?:
                [NSMutableDictionary dictionary];
        systemBackground[@"verification"] = verification;
        systemBackground[@"verificationAttempt"] = @(attempt);
        systemBackground[@"verificationElapsedSeconds"] = @(elapsed);
        systemBackground[@"systemLifecycleReadback"] = @YES;
        systemBackground[@"exactIdentityPreserved"] = @YES;
        systemBackground[@"boundedCompletionVerificationUsed"] = @YES;
        NSMutableDictionary<NSString *, id> *updatedDetails =
            [self.hostDetails mutableCopy] ?:
                [NSMutableDictionary dictionary];
        updatedDetails[@"keepAliveSystemBackground"] =
            [systemBackground copy];
        self.hostDetails = [updatedDetails copy];
        self.hostView = nil;
        self.scenePresenter = nil;
        self.presentationManager = nil;
        self.phase = MFHostedSceneSessionPhaseBackgrounded;
        [self captureLifecycleSnapshotWithStage:
            @"keepalive-system-background-committed-owner-retained"];
        NSLog(@"[MeiFlow] small-window scene-background stage=committed bundle=%@ route=%@ attempt=%lu elapsed=%.3f settingsBackgrounded=1 processReleased=1 sceneReleased=1 exactRetainedIdentity=1 resolverState=%@",
              self.bundleIdentifier ?: @"",
              systemBackground[@"route"] ?: @"",
              (unsigned long)attempt,
              elapsed,
              verification[@"resolverState"] ?: @"");
        if (completion != nil) {
            completion(nil);
        }
        return;
    }
    if (elapsed < 1.5 && self.scene == expectedScene &&
        self.sceneHandle == expectedHandle) {
        NSTimeInterval delay = elapsed < 0.30 ? 0.02 : 0.05;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(delay * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [self verifyKeepAliveSystemBackgroundWithInitialDetails:
                    initialDetails
                                                  expectedScene:expectedScene
                                                 expectedHandle:expectedHandle
                                          expectedClientProcess:
                    expectedClientProcess
                                                     generation:generation
                                                        attempt:attempt + 1
                                                      startedAt:startedAt
                                                     completion:completion];
        });
        return;
    }

    NSMutableDictionary<NSString *, id> *systemBackground =
        [initialDetails mutableCopy] ?: [NSMutableDictionary dictionary];
    systemBackground[@"verification"] = verification;
    systemBackground[@"verificationAttempt"] = @(attempt);
    systemBackground[@"verificationElapsedSeconds"] = @(elapsed);
    systemBackground[@"systemLifecycleReadback"] = @NO;
    systemBackground[@"boundedCompletionVerificationUsed"] = @YES;
    NSMutableDictionary<NSString *, id> *updatedDetails =
        [self.hostDetails mutableCopy] ?: [NSMutableDictionary dictionary];
    updatedDetails[@"keepAliveSystemBackground"] =
        [systemBackground copy];
    self.hostDetails = [updatedDetails copy];
    self.phase = MFHostedSceneSessionPhaseFailed;
    [self captureLifecycleSnapshotWithStage:
        @"keepalive-system-background-completion-timeout"];
    NSError *verificationError = MFSceneSessionErrorWithContext(
        MFSceneSessionProviderErrorSceneTransactionFailed,
        @"The exact App Scene did not complete the system background lifecycle.",
        systemBackground);
    NSLog(@"[MeiFlow] small-window scene-background stage=completion-timeout bundle=%@ route=%@ attempt=%lu elapsed=%.3f settingsBackgrounded=%d processReleased=%d sceneReleased=%d exactRetainedIdentity=%d resolverState=%@",
          self.bundleIdentifier ?: @"",
          systemBackground[@"route"] ?: @"",
          (unsigned long)attempt,
          elapsed,
          [verification[@"settingsBackgrounded"] boolValue],
          [verification[@"processReleasedFromForeground"] boolValue],
          [verification[@"sceneReleasedFromForeground"] boolValue],
          [verification[@"exactRetainedIdentity"] boolValue],
          verification[@"resolverState"] ?: @"");
    if (completion != nil) {
        completion(verificationError);
    }
}
#endif

- (void)preserveApplicationTaskWithCompletion:
        (MFHostedSceneSessionCloseCompletion)completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self preserveApplicationTaskWithCompletion:completion];
        });
        return;
    }
    BOOL directNativeHost = [self usesDirectNativeSceneViewHost];
    if (self.phase != MFHostedSceneSessionPhaseReady || self.scene == nil ||
        self.sceneHandle == nil ||
        (!directNativeHost && self.scenePresenter == nil) ||
        (directNativeHost && self.hostView == nil)) {
        NSError *error = MFSceneSessionError(
            MFSceneSessionProviderErrorBusy,
            @"The Scene owner is not ready for a keep-alive close."
        );
        if (completion != nil) {
            completion(error);
        }
        return;
    }
    id expectedScene = self.scene;
    id expectedHandle = self.sceneHandle;
    id expectedClientProcess = MFSceneSessionRuntimeObjectGetter(
        expectedScene, @"clientProcess"
    );
    self.phase = MFHostedSceneSessionPhaseClosing;
    self.preservationResult = nil;
    [self captureLifecycleSnapshotWithStage:
        @"keepalive-before-presenter-close"];
    if (directNativeHost) {
        @try {
            [self.hostView removeFromSuperview];
        } @catch (NSException *exception) {
            self.phase = MFHostedSceneSessionPhaseReady;
            if (completion != nil) {
                completion(MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorCloseFailed,
                    @"The direct native Scene view could not be detached before backgrounding.",
                    @{
                        @"exceptionName": exception.name ?: @"",
                        @"exceptionReason": exception.reason ?: @""
                    }));
            }
            return;
        }
        [self captureLifecycleSnapshotWithStage:
            @"keepalive-after-direct-native-host-detach"];
        NSError *controllerError = nil;
        if (![self invalidateSceneViewControllerIfNeeded:
                &controllerError]) {
            self.phase = MFHostedSceneSessionPhaseFailed;
            [self captureLifecycleSnapshotWithStage:
                @"keepalive-scene-view-controller-invalidate-failed"];
            if (completion != nil) {
                completion(controllerError);
            }
            return;
        }
        [self captureLifecycleSnapshotWithStage:
            @"keepalive-after-scene-view-controller-invalidate"];
    } else {
        NSError *deactivateError = nil;
        if (!MFSceneSessionSendVoidExact(
                self.scenePresenter, @"deactivate", &deactivateError)) {
            self.phase = MFHostedSceneSessionPhaseReady;
            [self captureLifecycleSnapshotWithStage:
                @"keepalive-deactivate-failed-owner-retained"];
            if (completion != nil) {
                completion(deactivateError);
            }
            return;
        }
        NSError *invalidateError = nil;
        if (!MFSceneSessionSendVoidExact(
                self.scenePresenter, @"invalidate", &invalidateError)) {
            NSError *reactivateError = nil;
            BOOL reactivated = MFSceneSessionSendVoidExact(
                self.scenePresenter, @"activate", &reactivateError);
            self.phase = reactivated ? MFHostedSceneSessionPhaseReady :
                MFHostedSceneSessionPhaseFailed;
            [self captureLifecycleSnapshotWithStage:(reactivated
                ? @"keepalive-invalidate-failed-presenter-reactivated"
                : @"keepalive-invalidate-failed-reactivation-failed")];
            if (completion != nil) {
                completion(invalidateError ?: reactivateError);
            }
            return;
        }
    }
    MFSceneSystemBackgroundTransitionPerform(
        expectedScene,
        expectedHandle,
        expectedClientProcess,
        1.5,
        ^(NSDictionary<NSString *, id> *details,
          NSError *backgroundError) {
            NSMutableDictionary<NSString *, id> *updatedDetails =
                [self.hostDetails mutableCopy] ?:
                    [NSMutableDictionary dictionary];
            BOOL backgroundVerified = backgroundError == nil &&
                [details[@"systemBackgroundReadback"] boolValue] &&
                [details[@"systemLifecycleReadback"] boolValue] &&
                [details[@"exactIdentityPreserved"] boolValue];
            self.preservationResult = [MFScenePreservationResult resultWithDisposition:
                (backgroundVerified ? MFScenePreservationDispositionBackgrounded : MFScenePreservationDispositionFailed)
                scene:expectedScene handle:expectedHandle clientProcess:expectedClientProcess];
            updatedDetails[@"keepAliveSystemBackground"] = details ?: @{};
            self.hostDetails = [updatedDetails copy];
            if (backgroundError == nil) {
                self.hostView = nil;
                self.scenePresenter = nil;
                self.presentationManager = nil;
                self.phase = MFHostedSceneSessionPhaseBackgrounded;
                [self captureLifecycleSnapshotWithStage:
                    @"keepalive-system-background-committed-owner-retained-v167"];
            } else {
                self.phase = MFHostedSceneSessionPhaseFailed;
                [self captureLifecycleSnapshotWithStage:
                    @"keepalive-system-background-rejected-v167"];
            }
            NSLog(@"[MeiFlow] small-window scene-background stage=%@ bundle=%@ route=%@ attempt=%@ elapsed=%@ exactIdentity=%d systemBackground=%d systemLifecycle=%d verificationPerformed=%d settingsRouteAccepted=%d error=%@",
                  backgroundError == nil ? @"committed-v167" :
                      @"rejected-v167",
                  self.bundleIdentifier ?: @"",
                  details[@"route"] ?: @"",
                  details[@"verificationAttempt"] ?: @0,
                  details[@"verificationElapsedSeconds"] ?: @0,
                  [details[@"exactIdentityPreserved"] boolValue],
                  [details[@"systemBackgroundReadback"] boolValue],
                  [details[@"systemLifecycleReadback"] boolValue],
                  [details[@"boundedCompletionVerificationUsed"] boolValue],
                  [details[@"settingsRouteAccepted"] boolValue],
                  backgroundError.localizedDescription ?: @"");
            if (completion != nil) completion(backgroundError);
        });
}

- (void)relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:
        (MFHostedSceneSessionCloseCompletion)completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self
                relinquishFloatingPresenterAfterWorkspaceCommitWithCompletion:
                    completion];
        });
        return;
    }
    if (self.phase == MFHostedSceneSessionPhaseBackgrounded &&
        self.scenePresenter == nil && self.hostView == nil) {
        if (completion != nil) {
            completion(nil);
        }
        return;
    }

    self.phase = MFHostedSceneSessionPhaseClosing;
    [self captureLifecycleSnapshotWithStage:
        @"workspace-commit-cleanup-before-detach"];
    UIView *hostView = self.hostView;
    id presenter = self.scenePresenter;
    BOOL directNativeHost = [self usesDirectNativeSceneViewHost];
    NSError *cleanupError = nil;
    BOOL detachSucceeded = YES;
    @try {
        [hostView removeFromSuperview];
    } @catch (NSException *exception) {
        detachSucceeded = NO;
        cleanupError = MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorCloseFailed,
            @"The committed Workspace cleanup could not detach the floating host view.",
            @{
                @"exceptionName": exception.name ?: @"",
                @"exceptionReason": exception.reason ?: @""
            }
        );
    }

    NSError *deactivateError = nil;
    BOOL deactivateSucceeded = directNativeHost ||
        MFSceneSessionSendVoidExact(
            presenter, @"deactivate", &deactivateError
        );
    if (!deactivateSucceeded && cleanupError == nil) {
        cleanupError = deactivateError;
    }
    NSError *invalidateError = nil;
    BOOL invalidateSucceeded = directNativeHost ||
        MFSceneSessionSendVoidExact(
            presenter, @"invalidate", &invalidateError
        );
    if (!invalidateSucceeded && cleanupError == nil) {
        cleanupError = invalidateError;
    }
    NSError *controllerError = nil;
    BOOL controllerInvalidateSucceeded = !directNativeHost ||
        [self invalidateSceneViewControllerIfNeeded:&controllerError];
    if (!controllerInvalidateSucceeded && cleanupError == nil) {
        cleanupError = controllerError;
    }

    NSMutableDictionary<NSString *, id> *updatedDetails =
        [self.hostDetails mutableCopy] ?: [NSMutableDictionary dictionary];
    updatedDetails[@"workspaceCommitPresenterCleanup"] = @{
        @"irreversible": @YES,
        @"hostDetachAttempted": @(hostView != nil),
        @"hostDetachSucceeded": @(detachSucceeded),
        @"presenterDeactivateAttempted": @(
            !directNativeHost && presenter != nil),
        @"presenterDeactivateSucceeded": @(deactivateSucceeded),
        @"presenterInvalidateAttempted": @(
            !directNativeHost && presenter != nil),
        @"presenterInvalidateSucceeded": @(invalidateSucceeded),
        @"presenterReactivateAttempted": @NO,
        @"directNativeSceneViewHost": @(directNativeHost),
        @"directHostDetached": @(directNativeHost && detachSucceeded),
        @"sceneViewControllerInvalidateAttempted": @(
            directNativeHost),
        @"sceneViewControllerInvalidateSucceeded": @(
            controllerInvalidateSucceeded),
        @"retainsApplication": @(self.application != nil),
        @"retainsScene": @(self.scene != nil),
        @"retainsSceneHandle": @(self.sceneHandle != nil),
        @"callsSceneEntityInitializer": @NO,
        @"callsProcessLaunch": @NO,
        @"callsFBUpdateSceneTransaction": @NO,
        @"callsFrontBoardSceneFactory": @NO
    };
    self.hostDetails = [updatedDetails copy];
    self.hostView = nil;
    self.scenePresenter = nil;
    self.presentationManager = nil;
    self.sceneViewController = nil;
    // Workspace is authoritative now. Even a private cleanup failure must
    // fail closed: never recreate or reactivate the floating presenter.
    self.phase = MFHostedSceneSessionPhaseBackgrounded;
    [self captureLifecycleSnapshotWithStage:(cleanupError == nil ?
        @"workspace-commit-cleanup-complete-owner-retained" :
        @"workspace-commit-cleanup-partial-owner-retained-no-reactivation")];
    if (completion != nil) {
        completion(cleanupError);
    }
}

@end

static BOOL __attribute__((unused))
MFSceneSessionCreateControllerOwnedHostView(
    id scene,
    id sceneHandle,
    NSString *sceneIdentifier,
    CGSize referenceSize,
    NSInteger contentOrientation,
    NSInteger containerOrientation,
    id *sceneViewControllerOut,
    UIView **hostViewOut,
    NSDictionary<NSString *, id> **detailsOut,
    NSError **error
) {
    Class controllerClass = NSClassFromString(
        @"SBDeviceApplicationSceneViewController"
    );
    NSString *initSelector = @"initWithSceneHandle:";
    NSString *geometrySelector =
        @"setContentReferenceSize:withContentOrientation:andContainerOrientation:";
    NSString *geometryTypes = @"v48@0:8{CGSize=dd}16q32q40";
    // 1.0.2 (iOS 16, compat/20A380): the controller takes one interface
    // orientation and derives the container from its own layout; the dual
    // canvas setter arrived with iOS 17 (21B91). The generation is chosen by
    // the exact method contract, never by the system version.
    BOOL singleOrientationGeometry = NO;
    if (!MFSceneSessionRuntimeHasExactMethod(
            controllerClass, NO, geometrySelector, geometryTypes) &&
        MFSceneSessionRuntimeHasExactMethod(
            controllerClass, NO, @"setContentReferenceSize:withInterfaceOrientation:",
            @"v40@0:8{CGSize=dd}16q32")) {
        geometrySelector = @"setContentReferenceSize:withInterfaceOrientation:";
        geometryTypes = @"v40@0:8{CGSize=dd}16q32";
        singleOrientationGeometry = YES;
    }
    BOOL inputValid = scene != nil && sceneHandle != nil &&
        referenceSize.width > 0.0 && referenceSize.height > 0.0 &&
        UIInterfaceOrientationIsPortrait(
            (UIInterfaceOrientation)contentOrientation) !=
        UIInterfaceOrientationIsPortrait(
            (UIInterfaceOrientation)containerOrientation) &&
        controllerClass != Nil &&
        MFSceneSessionRuntimeHasExactMethod(
            controllerClass, NO, initSelector, @"@24@0:8@16") &&
        MFSceneSessionRuntimeHasExactMethod(
            controllerClass, NO, geometrySelector, geometryTypes) &&
        MFSceneSessionRuntimeHasExactMethod(
            controllerClass, NO, @"sceneHandle", @"@16@0:8") &&
        MFSceneSessionRuntimeHasExactMethod(
            controllerClass, NO, @"view", @"@16@0:8") &&
        MFSceneSessionRuntimeHasExactMethod(
            controllerClass, NO, @"_sceneView", @"@16@0:8") &&
        MFSceneSessionRuntimeHasExactMethod(
            controllerClass, NO, @"invalidate", @"v16@0:8");
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=scene-view-controller-dual-canvas-input-v147 scene=%@ controllerClass=%@ handleClass=%@ referenceSize=%@ contentOrientation=%ld containerOrientation=%ld inputValid=%d singleOrientationGeometry=%d initTypes=%@ geometryTypes=%@ handleTypes=%@ viewTypes=%@ ownedSceneViewTypes=%@ invalidateTypes=%@ createsSecondScene=0 clientSurfaceRotationApplied=0 hostRequesterNil=0 instanceCreated=0 candidateInvoked=0 evidenceOnly=1",
          sceneIdentifier ?: @"",
          NSStringFromClass(controllerClass) ?: @"",
          MFSceneSessionRuntimeClassName(sceneHandle),
          NSStringFromCGSize(referenceSize),
          (long)contentOrientation,
          (long)containerOrientation,
          inputValid,
          singleOrientationGeometry,
          MFSceneSessionRuntimeMethodTypes(
              controllerClass, NO, initSelector),
          MFSceneSessionRuntimeMethodTypes(
              controllerClass, NO, geometrySelector),
          MFSceneSessionRuntimeMethodTypes(
              controllerClass, NO, @"sceneHandle"),
          MFSceneSessionRuntimeMethodTypes(
              controllerClass, NO, @"view"),
          MFSceneSessionRuntimeMethodTypes(
              controllerClass, NO, @"_sceneView"),
          MFSceneSessionRuntimeMethodTypes(
              controllerClass, NO, @"invalidate"));
    if (!inputValid) {
        if (error != NULL) {
            *error = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorPresenterUnavailable,
                @"The system Scene view controller contract is unavailable for the exact cross-orientation Scene.",
                @{
                    @"controllerClass":
                        NSStringFromClass(controllerClass) ?: @"",
                    @"handleClass": MFSceneSessionRuntimeClassName(sceneHandle),
                    @"referenceSize": NSStringFromCGSize(referenceSize),
                    @"contentOrientation": @(contentOrientation),
                    @"containerOrientation": @(containerOrientation),
                    @"initTypes": MFSceneSessionRuntimeMethodTypes(
                        controllerClass, NO, initSelector),
                    @"geometryTypes": MFSceneSessionRuntimeMethodTypes(
                        controllerClass, NO, geometrySelector)
                }
            );
        }
        return NO;
    }

    id sceneViewController = nil;
    @try {
        // alloc/init family through objc_msgSend: alloc returns +1 that init
        // consumes, and init returns +1. Keep both outside ARC until the
        // initialized object is taken over, or the controller leaks one
        // retain per window and outlives it with its Scene view (B25).
        void *(*sendAllocRaw)(id, SEL) = (void *)objc_msgSend;
        void *allocatedController = sendAllocRaw(
            (id)controllerClass, NSSelectorFromString(@"alloc")
        );
        void *(*sendInitRaw)(void *, SEL, id) = (void *)objc_msgSend;
        sceneViewController = (__bridge_transfer id)sendInitRaw(
            allocatedController,
            NSSelectorFromString(initSelector),
            sceneHandle
        );
        MFLiveSystemObjectTrack(sceneViewController, @"sceneViewController");
        if (sceneViewController == nil) {
            if (error != NULL) {
                *error = MFSceneSessionError(
                    MFSceneSessionProviderErrorPresenterUnavailable,
                    @"The system Scene view controller initializer returned nil."
                );
            }
            return NO;
        }

        if (singleOrientationGeometry) {
            void (*sendSingleGeometry)(id, SEL, CGSize, NSInteger) =
                (void *)objc_msgSend;
            sendSingleGeometry(
                sceneViewController,
                NSSelectorFromString(geometrySelector),
                referenceSize,
                contentOrientation
            );
        } else {
            void (*sendGeometry)(id, SEL, CGSize, NSInteger, NSInteger) =
                (void *)objc_msgSend;
            sendGeometry(
                sceneViewController,
                NSSelectorFromString(geometrySelector),
                referenceSize,
                contentOrientation,
                containerOrientation
            );
        }

        id returnedHandle = MFSceneSessionRuntimeExactObjectGetter(
            sceneViewController, @"sceneHandle", @"@16@0:8"
        );
        id controllerView = MFSceneSessionRuntimeExactObjectGetter(
            sceneViewController, @"view", @"@16@0:8"
        );
        id ownedSceneView = MFSceneSessionRuntimeExactObjectGetter(
            sceneViewController, @"_sceneView", @"@16@0:8"
        );
        id ownedSceneHandle = MFSceneSessionRuntimeExactObjectGetter(
            ownedSceneView, @"sceneHandle", @"@16@0:8"
        );
        id ownedApplicationSceneHandle = MFSceneSessionRuntimeExactObjectGetter(
            ownedSceneView, @"applicationSceneHandle", @"@16@0:8"
        );
        id handleScene = MFSceneSessionRuntimeExactObjectGetter(
            sceneHandle, @"sceneIfExists", @"@16@0:8"
        );
        BOOL controllerViewIsUIView = [controllerView
            isKindOfClass:UIView.class];
        BOOL ownedSceneViewIsUIView = [ownedSceneView
            isKindOfClass:UIView.class];
        BOOL ownedSceneViewBelongsToController =
            controllerViewIsUIView && ownedSceneViewIsUIView &&
            (controllerView == ownedSceneView ||
             [(UIView *)ownedSceneView
                 isDescendantOfView:(UIView *)controllerView]);
        CGRect controllerBounds = controllerViewIsUIView ?
            [(UIView *)controllerView bounds] : CGRectZero;
        CGRect ownedSceneViewBounds = ownedSceneViewIsUIView ?
            [(UIView *)ownedSceneView bounds] : CGRectZero;
        BOOL exactHandleIdentity = returnedHandle == sceneHandle &&
            (ownedSceneHandle == sceneHandle ||
             ownedApplicationSceneHandle == sceneHandle) &&
            handleScene == scene;
        BOOL controllerRootHasGeometry = controllerViewIsUIView &&
            !CGRectIsEmpty(controllerBounds);
        BOOL controllerRootMatchesContainerAspect =
            controllerRootHasGeometry &&
            (UIInterfaceOrientationIsPortrait(
                (UIInterfaceOrientation)containerOrientation) ==
             (controllerBounds.size.height >=
              controllerBounds.size.width));
        BOOL ownedContentGeometryExact = ownedSceneViewIsUIView &&
            CGSizeEqualToSize(
                ownedSceneViewBounds.size, referenceSize
            );
        BOOL controllerRootUnattached = controllerViewIsUIView &&
            [(UIView *)controllerView superview] == nil &&
            [(UIView *)controllerView window] == nil;
        BOOL admitted = exactHandleIdentity &&
            controllerRootMatchesContainerAspect &&
            ownedContentGeometryExact &&
            ownedSceneViewBelongsToController &&
            controllerRootUnattached;
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=scene-view-controller-dual-canvas-result-v147 scene=%@ admitted=%d controllerClass=%@ controllerHandleExact=%d controllerViewClass=%@ controllerViewFrame=%@ controllerViewBounds=%@ controllerViewCenter=%@ controllerViewTransform=%@ controllerRootMatchesContainerAspect=%d controllerRootUnattached=%d ownedSceneViewClass=%@ ownedSceneViewFrame=%@ ownedSceneViewBounds=%@ ownedSceneViewCenter=%@ ownedSceneViewTransform=%@ ownedContentGeometryExact=%d ownedSceneViewBelongsToController=%d ownedSceneViewHandleExact=%d handleSceneExact=%d geometryMutationInvoked=1 hostRequesterNil=0 instanceCreated=1 candidateInvoked=1 controllerRetained=1 controllerInvalidated=0 hostAttached=0 hostRevealed=0 createsSecondScene=0 clientSurfaceRotationApplied=0 evidenceOnly=1",
              sceneIdentifier ?: @"",
              admitted,
              MFSceneSessionRuntimeClassName(sceneViewController),
              returnedHandle == sceneHandle,
              MFSceneSessionRuntimeClassName(controllerView),
              controllerViewIsUIView ? NSStringFromCGRect(
                  [(UIView *)controllerView frame]) : @"",
              controllerViewIsUIView ?
                  NSStringFromCGRect(controllerBounds) : @"",
              controllerViewIsUIView ? NSStringFromCGPoint(
                  [(UIView *)controllerView center]) : @"",
              controllerViewIsUIView ? NSStringFromCGAffineTransform(
                  [(UIView *)controllerView transform]) : @"",
              controllerRootMatchesContainerAspect,
              controllerRootUnattached,
              MFSceneSessionRuntimeClassName(ownedSceneView),
              ownedSceneViewIsUIView ? NSStringFromCGRect(
                  [(UIView *)ownedSceneView frame]) : @"",
              ownedSceneViewIsUIView ?
                  NSStringFromCGRect(ownedSceneViewBounds) : @"",
              ownedSceneViewIsUIView ? NSStringFromCGPoint(
                  [(UIView *)ownedSceneView center]) : @"",
              ownedSceneViewIsUIView ? NSStringFromCGAffineTransform(
                  [(UIView *)ownedSceneView transform]) : @"",
              ownedContentGeometryExact,
              ownedSceneViewBelongsToController,
              ownedSceneHandle == sceneHandle ||
                  ownedApplicationSceneHandle == sceneHandle,
              handleScene == scene);
        if (!admitted) {
            NSError *invalidateError = nil;
            BOOL invalidated =
                MFSceneSessionInvalidateSceneViewController(
                    sceneViewController, &invalidateError
                );
            NSLog(@"[MeiFlow] small-window evidence stage=scene-view-controller-dual-canvas-rejected-v147 scene=%@ invalidated=%d error=%@ hostAttached=0 hostRevealed=0 fallbackToDefaultPresenterAllowed=0 evidenceOnly=1",
                  sceneIdentifier ?: @"",
                  invalidated,
                  invalidateError.localizedDescription ?: @"");
            sceneViewController = nil;
            if (error != NULL) {
                *error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorPresentationViewUnavailable,
                    @"The system Scene view controller did not produce an exact dual-canvas evidence host.",
                    @{
                        @"controllerHandleExact": @(
                            returnedHandle == sceneHandle),
                        @"controllerViewClass":
                            MFSceneSessionRuntimeClassName(controllerView),
                        @"controllerViewBounds": controllerViewIsUIView ?
                            NSStringFromCGRect(controllerBounds) : @"",
                        @"controllerRootMatchesContainerAspect": @(
                            controllerRootMatchesContainerAspect),
                        @"controllerRootUnattached": @(
                            controllerRootUnattached),
                        @"ownedSceneViewClass":
                            MFSceneSessionRuntimeClassName(ownedSceneView),
                        @"ownedSceneViewBounds": ownedSceneViewIsUIView ?
                            NSStringFromCGRect(ownedSceneViewBounds) : @"",
                        @"ownedContentGeometryExact": @(
                            ownedContentGeometryExact),
                        @"ownedSceneViewBelongsToController": @(
                            ownedSceneViewBelongsToController),
                        @"ownedSceneViewHandleExact": @(
                            ownedSceneHandle == sceneHandle ||
                            ownedApplicationSceneHandle == sceneHandle),
                        @"handleSceneExact": @(handleScene == scene),
                        @"controllerInvalidated": @(invalidated),
                        @"invalidateError":
                            invalidateError.localizedDescription ?: @""
                    }
                );
            }
            return NO;
        }

        UIView *hostView = [[UIView alloc] initWithFrame:(CGRect){
            .origin = CGPointZero,
            .size = referenceSize
        }];
        hostView.backgroundColor = UIColor.clearColor;
        hostView.opaque = NO;
        hostView.clipsToBounds = NO;
        [hostView addSubview:(UIView *)controllerView];
        MFLiveSystemObjectTrack(controllerView, @"controllerView");
        MFLiveSystemObjectTrack(hostView, @"controllerHostView");
        if (sceneViewControllerOut != NULL) {
            *sceneViewControllerOut = sceneViewController;
        }
        if (hostViewOut != NULL) {
            *hostViewOut = hostView;
        }
        if (detailsOut != NULL) {
            *detailsOut = @{
                @"hostStrategy":
                    @"system-scene-view-controller-dual-canvas-evidence-envelope",
                @"validatedSceneIdentifier": sceneIdentifier ?: @"",
                @"presentationViewClass":
                    MFSceneSessionRuntimeClassName(hostView),
                @"presentationViewBounds":
                    NSStringFromCGRect(hostView.bounds),
                @"presentationViewInitiallyAttached": @(
                    hostView.window != nil),
                @"directNativeSceneViewHost": @YES,
                @"controllerOwnedNativeSceneViewHost": @YES,
                @"controllerOwnedDualCanvasEvidenceOnly": @YES,
                @"remoteSurfaceRevealAllowed": @NO,
                @"nativeSceneViewHandleIdentityVerified": @YES,
                @"sceneViewControllerHandleIdentityVerified": @YES,
                @"sceneViewControllerSceneViewIdentityVerified": @YES,
                @"sceneViewControllerClass":
                    MFSceneSessionRuntimeClassName(sceneViewController),
                @"sceneViewControllerRootViewClass":
                    MFSceneSessionRuntimeClassName(controllerView),
                @"sceneViewControllerRootViewBounds":
                    NSStringFromCGRect(controllerBounds),
                @"ownedSceneViewClass":
                    MFSceneSessionRuntimeClassName(ownedSceneView),
                @"ownedSceneViewBounds":
                    NSStringFromCGRect(ownedSceneViewBounds),
                @"attachmentEnvelopeClass":
                    MFSceneSessionRuntimeClassName(hostView),
                @"attachmentEnvelopeBounds":
                    NSStringFromCGRect(hostView.bounds),
                @"fallbackToDefaultPresenterAllowed": @NO,
                @"nativeSceneViewReferenceSize":
                    NSStringFromCGSize(referenceSize),
                @"contentOrientation": @(contentOrientation),
                @"containerOrientation": @(containerOrientation),
                @"hostRequesterNil": @NO,
                @"createsSecondScene": @NO,
                @"clientSurfaceRotationApplied": @NO
            };
        }
        return YES;
    } @catch (NSException *exception) {
        NSError *invalidateError = nil;
        BOOL invalidated = MFSceneSessionInvalidateSceneViewController(
            sceneViewController, &invalidateError
        );
        NSLog(@"[MeiFlow] small-window evidence stage=scene-view-controller-dual-canvas-exception-v147 scene=%@ exceptionName=%@ invalidated=%d invalidateError=%@ hostAttached=0 hostRevealed=0 fallbackToDefaultPresenterAllowed=0 evidenceOnly=1",
              sceneIdentifier ?: @"",
              exception.name ?: @"",
              invalidated,
              invalidateError.localizedDescription ?: @"");
        if (error != NULL) {
            *error = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorPresenterUnavailable,
                @"The system Scene view controller raised an Objective-C exception.",
                @{
                    @"exceptionName": exception.name ?: @"",
                    @"exceptionReason": exception.reason ?: @"",
                    @"controllerInvalidated": @(invalidated),
                    @"invalidateError":
                        invalidateError.localizedDescription ?: @""
                }
            );
        }
        return NO;
    }
}

static BOOL MFSceneSessionCreatePresenterHostView(
    id scene,
    NSString *bundleIdentifier,
    NSString *sceneIdentifier,
    CGSize referenceSize,
    NSInteger contentOrientation,
    NSInteger containerOrientation,
    BOOL crossOrientationPresentation,
    id *presentationManagerOut,
    id *presenterOut,
    UIView **hostViewOut,
    NSDictionary<NSString *, id> **detailsOut,
    NSError **error
) {
    id presentationManager = nil;
    id presenter = nil;
    UIView *hostView = nil;
    @try {
        presentationManager = MFSceneSessionRuntimeExactObjectGetter(
            scene, @"uiPresentationManager", @"@16@0:8");
        if (presentationManager == nil || !MFSceneSessionRuntimeHasExactMethod(
                [presentationManager class], NO,
                @"createPresenterWithIdentifier:", @"@24@0:8@16")) {
            if (error != NULL) {
                *error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorPresenterUnavailable,
                    @"The target Scene did not expose the verified presentation manager contract.",
                    @{
                        @"sceneClass": MFSceneSessionRuntimeClassName(scene),
                        @"managerClass":
                            MFSceneSessionRuntimeClassName(presentationManager),
                        @"crossOrientationPresentation": @(
                            crossOrientationPresentation),
                        @"createPresenterTypes": presentationManager == nil ?
                            @"" : MFSceneSessionRuntimeMethodTypes(
                                [presentationManager class], NO,
                                @"createPresenterWithIdentifier:")
                    }
                );
            }
            return NO;
        }

        MFSceneSessionLogPresentationClassCatalogV151(
            bundleIdentifier,
            sceneIdentifier
        );

        id defaultPresentationContext = MFSceneSessionRuntimeExactObjectGetter(
            presentationManager,
            @"defaultPresentationContext",
            @"@16@0:8"
        );
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=presentation-manager-default-context-v150 bundle=%@ scene=%@ crossOrientationPresentation=%d managerClass=%@ getterTypes=%@ contextPresent=%d contextClass=%@ readOnly=1 managerCreatePresenterInvoked=0 controllerOwnedHostInvoked=0 fallbackToControllerAllowed=0 businessMutation=0",
              bundleIdentifier ?: @"",
              sceneIdentifier ?: @"",
              crossOrientationPresentation,
              MFSceneSessionRuntimeClassName(presentationManager),
              MFSceneSessionRuntimeMethodTypes(
                  [presentationManager class], NO,
                  @"defaultPresentationContext"),
              defaultPresentationContext != nil,
              MFSceneSessionRuntimeClassName(defaultPresentationContext));
        MFSceneSessionLogPresentationContextV149(
            bundleIdentifier,
            sceneIdentifier,
            defaultPresentationContext,
            @"manager-default-before-create",
            @"none-read-only"
        );
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=presentation-manager-route-v150 bundle=%@ scene=%@ crossOrientationPresentation=%d managerClass=%@ createPresenterTypes=%@ managerCreatePresenterInvoked=0 controllerOwnedHostInvoked=0 fallbackToControllerAllowed=0 hostRevealed=0 createsSecondScene=0 clientSurfaceRotationApplied=0",
              bundleIdentifier ?: @"",
              sceneIdentifier ?: @"",
              crossOrientationPresentation,
              MFSceneSessionRuntimeClassName(presentationManager),
              MFSceneSessionRuntimeMethodTypes(
                  [presentationManager class], NO,
                  @"createPresenterWithIdentifier:"));

        id (*sendObjectWithObject)(id, SEL, id) = (void *)objc_msgSend;
        presenter = sendObjectWithObject(
            presentationManager,
            NSSelectorFromString(@"createPresenterWithIdentifier:"),
            sceneIdentifier
        );
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=presentation-manager-create-result-v150 bundle=%@ scene=%@ crossOrientationPresentation=%d managerClass=%@ presenterPresent=%d presenterClass=%@ managerCreatePresenterInvoked=1 controllerOwnedHostInvoked=0 fallbackToControllerAllowed=0 hostRevealed=0 createsSecondScene=0 clientSurfaceRotationApplied=0",
              bundleIdentifier ?: @"",
              sceneIdentifier ?: @"",
              crossOrientationPresentation,
              MFSceneSessionRuntimeClassName(presentationManager),
              presenter != nil,
              MFSceneSessionRuntimeClassName(presenter));
        BOOL presenterContractComplete = presenter != nil &&
            MFSceneSessionRuntimeHasExactMethod(
                [presenter class], NO,
                @"modifyPresentationContext:", @"v24@0:8@?16") &&
            MFSceneSessionRuntimeHasExactMethod(
                [presenter class], NO, @"activate", @"v16@0:8") &&
            MFSceneSessionRuntimeHasExactMethod(
                [presenter class], NO, @"presentationView", @"@16@0:8") &&
            MFSceneSessionRuntimeHasExactMethod(
                [presenter class], NO, @"deactivate", @"v16@0:8") &&
            MFSceneSessionRuntimeHasExactMethod(
                [presenter class], NO, @"invalidate", @"v16@0:8");
        if (!presenterContractComplete) {
            if (error != NULL) {
                *error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorPresenterUnavailable,
                    @"The created Scene presenter did not match the verified lifecycle ABI.",
                    @{
                        @"presenterClass": MFSceneSessionRuntimeClassName(presenter),
                        @"modifyTypes": presenter == nil ? @"" :
                            MFSceneSessionRuntimeMethodTypes(
                                [presenter class], NO,
                                @"modifyPresentationContext:"),
                        @"activateTypes": presenter == nil ? @"" :
                            MFSceneSessionRuntimeMethodTypes(
                                [presenter class], NO, @"activate"),
                        @"presentationViewTypes": presenter == nil ? @"" :
                            MFSceneSessionRuntimeMethodTypes(
                                [presenter class], NO, @"presentationView")
                    }
                );
            }
            MFSceneSessionDestroyPresenter(presenter);
            return NO;
        }

        __block BOOL appearanceStyleSet = NO;
        void (^contextMutation)(id) = ^(id context) {
            MFSceneSessionLogPresentationContextV149(
                bundleIdentifier,
                sceneIdentifier,
                context,
                @"before-existing-appearance-style",
                @"existing-appearance-style-only"
            );
            appearanceStyleSet = MFSceneSessionSetInteger(
                context, @"setAppearanceStyle:", 2);
            MFSceneSessionLogPresentationContextV149(
                bundleIdentifier,
                sceneIdentifier,
                context,
                @"after-existing-appearance-style",
                @"existing-appearance-style-only"
            );
        };
        void (*sendBlock)(id, SEL, id) = (void *)objc_msgSend;
        sendBlock(presenter,
                  NSSelectorFromString(@"modifyPresentationContext:"),
                  contextMutation);
        if (!appearanceStyleSet) {
            if (error != NULL) {
                *error = MFSceneSessionError(
                    MFSceneSessionProviderErrorPresentationContextRejected,
                    @"The Scene presentation context rejected appearanceStyle=2."
                );
            }
            MFSceneSessionDestroyPresenter(presenter);
            return NO;
        }

        void (*sendVoid)(id, SEL) = (void *)objc_msgSend;
        sendVoid(presenter, NSSelectorFromString(@"activate"));
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id presentationView = sendObject(
            presenter,
            NSSelectorFromString(@"presentationView")
        );
        if (![presentationView isKindOfClass:UIView.class] ||
            CGRectIsEmpty([presentationView bounds])) {
            if (error != NULL) {
                *error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorPresentationViewUnavailable,
                    @"The active Scene presenter did not provide a usable presentation view.",
                    @{
                        @"viewClass": MFSceneSessionRuntimeClassName(presentationView),
                        @"viewBounds": [presentationView isKindOfClass:UIView.class] ?
                            NSStringFromCGRect([presentationView bounds]) : @""
                    }
                );
            }
            MFSceneSessionDestroyPresenter(presenter);
            return NO;
        }
        hostView = presentationView;
        MFSceneSessionLogPresenterLayerContractV151(
            bundleIdentifier,
            sceneIdentifier,
            presentationManager,
            presenter,
            presentationView
        );
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=native-cross-orientation-manager-result-v140 bundle=%@ scene=%@ requested=%d managerClass=%@ presenterClass=%@ hostClass=%@ hostBounds=%@ referenceSize=%@ contentOrientation=%ld containerOrientation=%ld exactCreatePresenterABI=1 managerCreatePresenterInvoked=1 controllerOwnedHostInvoked=0 fallbackToControllerAllowed=0 hostRevealed=0 createsSecondScene=0 clientSurfaceRotationApplied=0",
              bundleIdentifier ?: @"",
              sceneIdentifier ?: @"",
              crossOrientationPresentation,
              MFSceneSessionRuntimeClassName(presentationManager),
              MFSceneSessionRuntimeClassName(presenter),
              MFSceneSessionRuntimeClassName(hostView),
              NSStringFromCGRect(hostView.bounds),
              NSStringFromCGSize(referenceSize),
              (long)contentOrientation,
              (long)containerOrientation);
    } @catch (NSException *exception) {
        MFSceneSessionDestroyPresenter(presenter);
        if (error != NULL) {
            *error = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorPresenterUnavailable,
                @"The system Scene presenter chain raised an Objective-C exception.",
                @{
                    @"exceptionName": exception.name ?: @"",
                    @"exceptionReason": exception.reason ?: @""
                }
            );
        }
        return NO;
    }

    if (presentationManagerOut != NULL) {
        *presentationManagerOut = presentationManager;
    }
    if (presenterOut != NULL) {
        *presenterOut = presenter;
    }
    if (hostViewOut != NULL) {
        *hostViewOut = hostView;
    }
    if (detailsOut != NULL) {
        *detailsOut = @{
            @"hostStrategy": @"system-owner-ui-scene-presenter-view",
            @"validatedSceneIdentifier": sceneIdentifier ?: @"",
            @"managerClass": MFSceneSessionRuntimeClassName(presentationManager),
            @"presenterClass": MFSceneSessionRuntimeClassName(presenter),
            @"presentationViewClass": MFSceneSessionRuntimeClassName(hostView),
            @"presentationViewBounds": NSStringFromCGRect(hostView.bounds),
            @"presentationViewInitiallyAttached": @(hostView.window != nil),
            @"appearanceStyle": @2,
            @"crossOrientationPresentation": @(
                crossOrientationPresentation),
            @"managerCreatePresenterInvoked": @YES,
            @"controllerOwnedHostInvoked": @NO,
            @"fallbackToControllerAllowed": @NO,
            @"referenceSize": NSStringFromCGSize(referenceSize),
            @"contentOrientation": @(contentOrientation),
            @"containerOrientation": @(containerOrientation),
            @"hostRequesterNil": @YES,
            @"createsSecondScene": @NO,
            @"clientSurfaceRotationApplied": @NO
        };
    }
    return YES;
}

static BOOL MFSceneSessionBuildSceneInputs(
    id sceneHandle,
    id transitionParameters,
    id processIdentity,
    NSDictionary<NSString *, id> *targetOrientationPolicy,
    id existingScene,
    BOOL nativeColdOrientation,
    id *definitionOut,
    id *parametersOut,
    NSDictionary<NSString *, id> **detailsOut,
    NSError **error
) {
    Class definitionClass = NSClassFromString(@"FBSMutableSceneDefinition");
    Class identityClass = NSClassFromString(@"FBSSceneIdentity");
    Class clientIdentityClass = NSClassFromString(@"FBSSceneClientIdentity");
    Class specificationClass = NSClassFromString(
        @"UIApplicationSceneSpecification"
    );
    Class screenClass = UIScreen.class;
    NSString *rectGetterTypes = [NSString stringWithFormat:
        @"%s16@0:8", @encode(CGRect)
    ];
    NSString *rectSetterTypes = [NSString stringWithFormat:
        @"v48@0:8%s16", @encode(CGRect)
    ];
    BOOL baseContractsComplete = sceneHandle != nil &&
        transitionParameters != nil && processIdentity != nil &&
        definitionClass != Nil && identityClass != Nil &&
        clientIdentityClass != Nil && specificationClass != Nil &&
        MFSceneSessionRuntimeHasExactMethod(
            [sceneHandle class], NO, @"sceneIdentifier", @"@16@0:8") &&
        MFSceneSessionRuntimeHasExactMethod(
            definitionClass, YES, @"definition", @"@16@0:8") &&
        MFSceneSessionRuntimeHasExactMethod(
            identityClass, YES, @"identityForIdentifier:", @"@24@0:8@16") &&
        MFSceneSessionRuntimeHasExactMethod(
            clientIdentityClass, YES, @"identityForProcessIdentity:",
            @"@24@0:8@16") &&
        MFSceneSessionRuntimeHasExactMethod(
            specificationClass, YES, @"specification", @"@16@0:8") &&
        MFSceneSessionRuntimeHasExactMethod(
            definitionClass, NO, @"setIdentity:", @"v24@0:8@16") &&
        MFSceneSessionRuntimeHasExactMethod(
            definitionClass, NO, @"setClientIdentity:", @"v24@0:8@16") &&
        MFSceneSessionRuntimeHasExactMethod(
            definitionClass, NO, @"setSpecification:", @"v24@0:8@16") &&
        MFSceneSessionRuntimeHasExactMethod(
            [transitionParameters class], NO, @"mutableCopy", @"@16@0:8") &&
        MFSceneSessionRuntimeHasExactMethod(
            [transitionParameters class], NO, @"updateSettingsWithBlock:",
            @"v24@0:8@?16") &&
        MFSceneSessionRuntimeHasExactMethod(
            [transitionParameters class], NO, @"settings", @"@16@0:8") &&
        MFSceneSessionRuntimeHasExactMethod(
            screenClass, YES, @"mainScreen", @"@16@0:8") &&
        MFSceneSessionRuntimeHasExactMethod(
            screenClass, NO, @"bounds", rectGetterTypes) &&
        MFSceneSessionRuntimeHasExactMethod(
            screenClass, NO, @"displayConfiguration", @"@16@0:8");
    if (!baseContractsComplete) {
        if (error != NULL) {
            *error = MFSceneSessionError(
                MFSceneSessionProviderErrorSceneTransactionFailed,
                @"The verified Scene definition or parameter ABI is unavailable."
            );
        }
        return NO;
    }

    id mutableParameters = nil;
    id screen = nil;
    id displayConfiguration = nil;
    id definition = nil;
    id identity = nil;
    id clientIdentity = nil;
    id specification = nil;
    id assignedSettings = nil;
    CGRect targetFrame = CGRectZero;
    CGRect fixedDisplayBounds = CGRectZero;
    CGRect currentDisplayBounds = CGRectZero;
    MFSmallWindowNativeSceneGeometry nativeSceneGeometry = {0};
    NSInteger existingInterfaceOrientation =
        UIInterfaceOrientationUnknown;
    BOOL existingInterfaceOrientationReadable = NO;
    MFSmallWindowOrientationAspect targetAspect =
        MFSmallWindowOrientationAspectUnresolved;
    NSString *targetAspectSource = @"current-screen-bounds-fallback";
    __block NSUInteger updateInvocationCount = 0;
    __block BOOL updateRanOnMainThread = NO;
    __block BOOL mutableSettingsContractComplete = NO;
    __block CGRect updatedFrame = CGRectZero;
    __block id updatedDisplayConfiguration = nil;
    __block BOOL nativeColdSeedAccepted = !nativeColdOrientation;
    __block NSDictionary *nativeColdSeedDetails = nil;
    @try {
        // copy family returns +1; a direct message keeps ARC ownership exact
        // (the "@16@0:8" contract was verified above).
        mutableParameters = [transitionParameters mutableCopy];
        screen = MFSceneSessionRuntimeExactClassObjectGetter(
            screenClass, @"mainScreen", @"@16@0:8"
        );
        Method boundsMethod = class_getInstanceMethod(
            screenClass, NSSelectorFromString(@"bounds")
        );
        MFSceneSessionRectGetterIMP boundsIMP =
            (MFSceneSessionRectGetterIMP)method_getImplementation(boundsMethod);
        currentDisplayBounds = boundsIMP(
            screen, NSSelectorFromString(@"bounds"));
        targetFrame = currentDisplayBounds;
        id<UICoordinateSpace> fixedCoordinateSpace =
            [(UIScreen *)screen fixedCoordinateSpace];
        fixedDisplayBounds = fixedCoordinateSpace.bounds;
        MFSmallWindowOrientationAspect declaredAspect =
            (MFSmallWindowOrientationAspect)[
                targetOrientationPolicy[@"aspectValue"] integerValue];
        if ([targetOrientationPolicy[@"constrained"] boolValue] &&
            (declaredAspect == MFSmallWindowOrientationAspectPortrait ||
             declaredAspect == MFSmallWindowOrientationAspectLandscape)) {
            targetAspect = declaredAspect;
            targetAspectSource = @"target-app-declared-constrained-mask";
        } else if (existingScene != nil) {
            id existingSettings = MFSceneSessionRuntimeObjectGetter(
                existingScene, @"settings");
            existingInterfaceOrientationReadable =
                MFSceneSessionIntegerGetter(
                    existingSettings,
                    @"interfaceOrientation",
                    &existingInterfaceOrientation) &&
                MFSmallWindowInterfaceOrientationIsValid(
                    existingInterfaceOrientation);
            if (existingInterfaceOrientationReadable) {
                targetAspect = UIInterfaceOrientationIsLandscape(
                    (UIInterfaceOrientation)existingInterfaceOrientation)
                    ? MFSmallWindowOrientationAspectLandscape
                    : MFSmallWindowOrientationAspectPortrait;
                targetAspectSource =
                    @"existing-scene-settings-interfaceOrientation";
            }
        }
        MFSmallWindowOrientationAspect existingAspect =
            existingInterfaceOrientationReadable
                ? (UIInterfaceOrientationIsLandscape(
                    (UIInterfaceOrientation)existingInterfaceOrientation)
                    ? MFSmallWindowOrientationAspectLandscape
                    : MFSmallWindowOrientationAspectPortrait)
                : MFSmallWindowOrientationAspectUnresolved;
        nativeSceneGeometry = MFSmallWindowResolveNativeSceneGeometry(
            (MFSmallWindowGeometryRect){
                fixedDisplayBounds.origin.x,
                fixedDisplayBounds.origin.y,
                fixedDisplayBounds.size.width,
                fixedDisplayBounds.size.height
            },
            (MFSmallWindowGeometryRect){
                currentDisplayBounds.origin.x,
                currentDisplayBounds.origin.y,
                currentDisplayBounds.size.width,
                currentDisplayBounds.size.height
            },
            ([targetOrientationPolicy[@"constrained"] boolValue]
                ? declaredAspect
                : MFSmallWindowOrientationAspectUnresolved),
            existingAspect);
        if (!nativeSceneGeometry.valid) {
            if (error != NULL) {
                *error = MFSceneSessionError(
                    MFSceneSessionProviderErrorSceneTransactionFailed,
                    @"The target App native Scene geometry could not be resolved."
                );
            }
            return NO;
        }
        targetAspect = nativeSceneGeometry.aspect;
        switch (nativeSceneGeometry.aspectSource) {
            case MFSmallWindowNativeSceneAspectSourceInstalledPolicy:
                targetAspectSource =
                    @"target-app-declared-constrained-mask";
                break;
            case MFSmallWindowNativeSceneAspectSourceExistingScene:
                targetAspectSource =
                    @"existing-scene-settings-interfaceOrientation";
                break;
            case MFSmallWindowNativeSceneAspectSourceCurrentDisplayFallback:
                targetAspectSource = @"current-display-cold-fallback";
                break;
            case MFSmallWindowNativeSceneAspectSourceUnresolved:
                targetAspectSource = @"unresolved";
                break;
        }
        targetFrame = CGRectMake(
            nativeSceneGeometry.nativeSceneFrame.x,
            nativeSceneGeometry.nativeSceneFrame.y,
            nativeSceneGeometry.nativeSceneFrame.width,
            nativeSceneGeometry.nativeSceneFrame.height);
        if (nativeColdOrientation) {
            if (existingScene != nil || MFSceneSessionRuntimeObjectGetter(sceneHandle, @"sceneIfExists") != nil) {
                if (error != NULL) *error = MFSceneSessionError(
                    MFSceneSessionProviderErrorTargetSceneMismatch,
                    @"Cold parameters cannot be applied to an existing Scene.");
                return NO;
            }
            targetFrame = fixedDisplayBounds;
        }
        displayConfiguration = MFSceneSessionRuntimeExactObjectGetter(
            screen, @"displayConfiguration", @"@16@0:8"
        );
        if (mutableParameters == nil || screen == nil ||
            displayConfiguration == nil || CGRectIsEmpty(targetFrame)) {
            if (error != NULL) {
                *error = MFSceneSessionError(
                    MFSceneSessionProviderErrorSceneTransactionFailed,
                    @"The main-display Scene parameter inputs are incomplete."
                );
            }
            return NO;
        }

        void (^settingsBlock)(id) = ^(id mutableSettings) {
            updateInvocationCount += 1;
            updateRanOnMainThread = [NSThread isMainThread];
            if (updateInvocationCount != 1 || mutableSettings == nil) {
                return;
            }
            Class settingsClass = [mutableSettings class];
            BOOL contractsComplete = MFSceneSessionRuntimeHasExactMethod(
                    settingsClass, NO, @"frame", rectGetterTypes) &&
                MFSceneSessionRuntimeHasExactMethod(
                    settingsClass, NO, @"setFrame:", rectSetterTypes) &&
                MFSceneSessionRuntimeHasAnyMethod(
                    settingsClass, NO, @"displayConfiguration", @[
                        @"@16@0:8",
                        @"@\"FBSDisplayConfiguration\"16@0:8"
                    ]) &&
                MFSceneSessionRuntimeHasAnyMethod(
                    settingsClass, NO, @"setDisplayConfiguration:", @[
                        @"v24@0:8@16",
                        @"v24@0:8@\"FBSDisplayConfiguration\"16"
                    ]);
            if (!contractsComplete) {
                return;
            }
            Method frameMethod = class_getInstanceMethod(
                settingsClass, NSSelectorFromString(@"frame")
            );
            Method setFrameMethod = class_getInstanceMethod(
                settingsClass, NSSelectorFromString(@"setFrame:")
            );
            MFSceneSessionRectGetterIMP frameIMP =
                (MFSceneSessionRectGetterIMP)method_getImplementation(
                    frameMethod
                );
            MFSceneSessionRectSetterIMP setFrameIMP =
                (MFSceneSessionRectSetterIMP)method_getImplementation(
                    setFrameMethod
                );
            void (*setObject)(id, SEL, id) = (void *)objc_msgSend;
            id (*getObject)(id, SEL) = (void *)objc_msgSend;
            setObject(
                mutableSettings,
                NSSelectorFromString(@"setDisplayConfiguration:"),
                displayConfiguration
            );
            setFrameIMP(
                mutableSettings,
                NSSelectorFromString(@"setFrame:"),
                targetFrame
            );
            if (nativeColdOrientation) {
                NSInteger workspaceOrientation = UIInterfaceOrientationUnknown;
                MFResolveMainDisplayInterfaceOrientation(&workspaceOrientation, NULL);
                nativeColdSeedAccepted = MFSeedColdSceneSettings(
                    mutableSettings,
                    [targetOrientationPolicy[@"orientationMask"] unsignedIntegerValue],
                    workspaceOrientation, fixedDisplayBounds, &nativeColdSeedDetails);
            }
            updatedDisplayConfiguration = getObject(
                mutableSettings,
                NSSelectorFromString(@"displayConfiguration")
            );
            updatedFrame = frameIMP(
                mutableSettings, NSSelectorFromString(@"frame")
            );
            mutableSettingsContractComplete = YES;
        };
        void (*sendBlock)(id, SEL, id) = (void *)objc_msgSend;
        sendBlock(
            mutableParameters,
            NSSelectorFromString(@"updateSettingsWithBlock:"),
            settingsBlock
        );
        assignedSettings = MFSceneSessionRuntimeExactObjectGetter(
            mutableParameters, @"settings", @"@16@0:8"
        );
        if (updateInvocationCount != 1 || !updateRanOnMainThread || !nativeColdSeedAccepted ||
            !mutableSettingsContractComplete ||
            !CGRectEqualToRect(updatedFrame, targetFrame) ||
            updatedDisplayConfiguration != displayConfiguration ||
            assignedSettings == nil) {
            // 1.0.2-002: every read-back check is named, so a device record
            // says which one failed (20A380 failed the cold seed: no host
            // reference angle pair) instead of one opaque sentence.
            if (error != NULL) {
                *error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorSceneTransactionFailed,
                    @"The mutable Scene settings did not retain the verified display geometry.",
                    @{
                        @"updateInvocationCount": @(updateInvocationCount),
                        @"updateRanOnMainThread": @(updateRanOnMainThread),
                        @"nativeColdOrientation": @(nativeColdOrientation),
                        @"nativeColdSeedAccepted": @(nativeColdSeedAccepted),
                        @"nativeColdOrientationSeed": nativeColdSeedDetails ?: @{},
                        @"mutableSettingsContractComplete": @(mutableSettingsContractComplete),
                        @"frameRetained": @(CGRectEqualToRect(updatedFrame, targetFrame)),
                        @"displayConfigurationRetained": @(updatedDisplayConfiguration == displayConfiguration),
                        @"settingsAssigned": @(assignedSettings != nil),
                        @"settingsClass": MFSceneSessionRuntimeClassName(assignedSettings),
                        @"targetFrame": NSStringFromCGRect(targetFrame),
                        @"updatedFrame": NSStringFromCGRect(updatedFrame)
                    }
                );
            }
            return NO;
        }

        NSString *sceneIdentifier = MFSceneSessionRuntimeExactObjectGetter(
            sceneHandle, @"sceneIdentifier", @"@16@0:8"
        );
        definition = MFSceneSessionRuntimeExactClassObjectGetter(
            definitionClass, @"definition", @"@16@0:8"
        );
        id (*sendClassObject)(id, SEL, id) = (void *)objc_msgSend;
        identity = sendClassObject(
            identityClass,
            NSSelectorFromString(@"identityForIdentifier:"),
            sceneIdentifier
        );
        clientIdentity = sendClassObject(
            clientIdentityClass,
            NSSelectorFromString(@"identityForProcessIdentity:"),
            processIdentity
        );
        specification = MFSceneSessionRuntimeExactClassObjectGetter(
            specificationClass, @"specification", @"@16@0:8"
        );
        if (![sceneIdentifier isKindOfClass:NSString.class] ||
            sceneIdentifier.length == 0 || definition == nil ||
            identity == nil || clientIdentity == nil || specification == nil) {
            if (error != NULL) {
                *error = MFSceneSessionError(
                    MFSceneSessionProviderErrorSceneTransactionFailed,
                    @"The verified Scene definition inputs are incomplete."
                );
            }
            return NO;
        }
        void (*setObject)(id, SEL, id) = (void *)objc_msgSend;
        setObject(definition, NSSelectorFromString(@"setIdentity:"), identity);
        setObject(
            definition,
            NSSelectorFromString(@"setClientIdentity:"),
            clientIdentity
        );
        setObject(
            definition,
            NSSelectorFromString(@"setSpecification:"),
            specification
        );
        BOOL readbackComplete =
            MFSceneSessionRuntimeObjectGetter(definition, @"identity") == identity &&
            MFSceneSessionRuntimeObjectGetter(definition, @"clientIdentity") ==
                clientIdentity &&
            MFSceneSessionRuntimeObjectGetter(definition, @"specification") ==
                specification;
        if (!readbackComplete) {
            if (error != NULL) {
                *error = MFSceneSessionError(
                    MFSceneSessionProviderErrorSceneTransactionFailed,
                    @"The Scene definition readback did not match its owner inputs."
                );
            }
            return NO;
        }
        if (detailsOut != NULL) {
            *detailsOut = @{
                @"sceneIdentifier": sceneIdentifier,
                @"frame": NSStringFromCGRect(targetFrame),
                @"currentDisplayBounds":
                    NSStringFromCGRect(currentDisplayBounds),
                @"fixedDisplayBounds":
                    NSStringFromCGRect(fixedDisplayBounds),
                @"targetOrientationPolicy":
                    targetOrientationPolicy ?: @{},
                @"targetAspect":
                    MFSceneSessionOrientationAspectName(targetAspect),
                @"targetAspectValue": @(targetAspect),
                @"targetAspectSource": targetAspectSource,
                @"existingInterfaceOrientationReadable": @(
                    existingInterfaceOrientationReadable),
                @"existingInterfaceOrientation": @(
                    existingInterfaceOrientation),
                @"sceneFramePolicy": nativeColdOrientation ?
                    @"natural-display-frame-with-native-content-orientation" :
                    @"target-native-aspect-from-fixed-display",
                @"targetAspectReadOnly": @NO,
                @"targetAspectAppliedToSceneFrame": @(!nativeColdOrientation),
                @"usesFixedCoordinateSpace": @YES,
                @"privateOrientationSetterUsed": @(nativeColdOrientation),
                @"frameMutationVerified": @YES,
                @"displayConfigurationMutationVerified": @YES,
                @"parameterSettingsAssigned": @YES,
                @"mutationReadbackStage":
                    @"transition-parameters-updateSettingsWithBlock",
                @"displayConfigurationClass":
                    MFSceneSessionRuntimeClassName(displayConfiguration),
                @"definitionClass": MFSceneSessionRuntimeClassName(definition),
                @"parametersClass":
                    MFSceneSessionRuntimeClassName(mutableParameters),
                @"nativeColdOrientationSeed": nativeColdSeedDetails ?: @{},
                @"nativeColdOrientationApplied": @(nativeColdOrientation)
            };
        }
    } @catch (NSException *exception) {
        if (error != NULL) {
            *error = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorSceneTransactionFailed,
                @"The verified Scene input construction raised an exception.",
                @{
                    @"exceptionName": exception.name ?: @"",
                    @"exceptionReason": exception.reason ?: @""
                }
            );
        }
        return NO;
    }
    if (definitionOut != NULL) {
        *definitionOut = definition;
    }
    if (parametersOut != NULL) {
        *parametersOut = mutableParameters;
    }
    return definition != nil && mutableParameters != nil;
}

@interface MFIOS17SceneSessionProvider ()

@property (nonatomic, assign) BOOL nativeColdOrientationEnabled;
@property (nonatomic, assign) BOOL nativeColdCancelled;
@property (nonatomic, assign) BOOL nativeColdFinishing;
@property (nonatomic, assign) BOOL nativeColdCleanupDone;
@property (nonatomic, strong) id nativeColdProcess;
@property (nonatomic, strong) id<MFHostedSceneSession> nativeColdDeliveredSession;
@property (nonatomic, copy) MFHostedSceneSessionCloseCompletion nativeColdCancellationCompletion;
@property (nonatomic, strong) NSError *nativeColdCleanupError;

@property (nonatomic, copy, nullable) NSString *activeToken;
@property (nonatomic, strong, nullable) MFSmallWindowRequest *activeRequest;
@property (nonatomic, copy, nullable) MFSceneSessionPreparationCompletion completion;
@property (nonatomic, strong, nullable) id application;
@property (nonatomic, strong, nullable) id mainDisplaySceneManager;
@property (nonatomic, strong, nullable) id displayIdentity;
@property (nonatomic, strong, nullable) id sceneEntity;
@property (nonatomic, strong, nullable) id sceneHandle;
@property (nonatomic, strong, nullable) id workspace;
@property (nonatomic, strong, nullable) id screen;
@property (nonatomic, strong, nullable) id displayConfiguration;
@property (nonatomic, strong, nullable) id workspaceRequest;
@property (nonatomic, strong, nullable) id applicationContext;
@property (nonatomic, strong, nullable) id applicationSceneTransitionContext;
@property (nonatomic, strong, nullable) id transitionParameters;
@property (nonatomic, strong, nullable) id processExecutionContext;
@property (nonatomic, strong, nullable) id processIdentity;
@property (nonatomic, strong, nullable) id processManager;
@property (nonatomic, strong, nullable) id sceneDefinition;
@property (nonatomic, strong, nullable) id sceneParameters;
@property (nonatomic, strong, nullable) id launchTransaction;
@property (nonatomic, copy, nullable) MFSceneStartupPresentationHandler startupPresentationHandler;
@property (nonatomic, strong, nullable) id updateSceneTransaction;
@property (nonatomic, strong, nullable) id providerReturnedExecutionContext;
@property (nonatomic, copy, nullable) NSString *sceneAcquisitionMode;
@property (nonatomic, assign) BOOL processLaunchIssued;
@property (nonatomic, assign) BOOL launchCompletionReceived;
@property (nonatomic, assign) BOOL updateCompletionReceived;
@property (nonatomic, strong) NSMutableArray<NSDictionary<NSString *, id> *> *events;
@property (nonatomic, strong)
    NSMutableArray<NSDictionary<NSString *, id> *> *targetLifecycleSnapshots;
@property (nonatomic, strong, nullable) NSDate *startedAt;
@property (nonatomic, strong) MFApplicationLifecycleStore *lifecycleStore;
@property (nonatomic, assign) NSUInteger ownerHandleEnumerationAttempt;
@property (nonatomic, assign) BOOL exactExistingPreparationActive;
@property (nonatomic, strong, nullable) id exactExpectedScene;
@property (nonatomic, strong, nullable) id exactExpectedHandle;
@property (nonatomic, strong, nullable) id exactExpectedClientProcess;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *targetOrientationPolicy;
@property (nonatomic, assign) CGRect exactHotReuseTargetFrame;
@property (nonatomic, assign) BOOL exactHotReuseGeometryRequired;
@property (nonatomic, copy) NSString *exactHotReuseInitialLayerContextSignature;

- (void)beginVerifiedLaunchChainWithToken:(NSString *)token;
- (void)beginUpdateSceneTransactionWithToken:(NSString *)token;
- (void)beginHotReuseExistingProcessResumeForScene:(id)scene
                                             token:(NSString *)token;
- (void)beginHotReuseOwnerDefinitionTransactionForScene:(id)scene
                                                    token:(NSString *)token;
- (void)pollHotReuseScene:(id)scene
                    token:(NSString *)token
                pollIndex:(NSUInteger)pollIndex;
- (void)beginSystemExistingSceneResume:(id)scene
                                 token:(NSString *)token;
- (BOOL)reconcileOwnerRecordForExistingScene:(id)scene
                               existingHandle:(id)existingHandle
                               sceneIdentifier:(NSString *)sceneIdentifier
                                         error:(NSError **)error;
- (void)pollColdPresenterReadinessWithToken:(NSString *)token
                                   pollIndex:(NSUInteger)pollIndex;
- (void)finishReadyScene:(id)scene token:(NSString *)token;
- (void)finishExactExistingWithSession:
    (id<MFHostedSceneSession> _Nullable)session
                                  error:(NSError * _Nullable)error;

@end

@implementation MFIOS17SceneSessionProvider
MF_LIVE_OBJECTS_TRACK(MFIOS17SceneSessionProvider)

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _lifecycleStore = [[MFApplicationLifecycleStore alloc]
            initWithCapacity:6];
    }
    return self;
}

- (instancetype)initForNativeColdStart {
    self = [self init];
    if (self != nil) _nativeColdOrientationEnabled = YES;
    return self;
}

// Ask the same native provider used by SBSceneView for its launch content.
// The temporary SceneView supplies the exact handle/display/orientation; it
// stays in displayMode=0 and is invalidated before process issuance. It never
// activates a second presenter. The returned system UIView is kept as-is;
// MeiFlow does not load a storyboard, rasterize it, or substitute an App icon.
- (void)recordNativeStartupOutcome:(NSString *)reason view:(UIView *)view orientation:(NSInteger)orientation {
    NSDictionary *details=@{@"bundleIdentifier":self.activeRequest.bundleIdentifier ?: @"",
        @"requestIdentifier":self.activeRequest.requestIdentifier ?: @"",@"reason":reason ?: @"unknown",
        @"available":@(view != nil),@"viewClass":MFSceneSessionRuntimeClassName(view),
        @"bounds":view ? NSStringFromCGRect(view.bounds) : @"",@"orientation":@(orientation),
        @"policy":@"shared-system-native-provider",@"visualPixelsVerified":@NO,@"localRasterization":@NO};
    [self appendEvent:@"native-startup-decision" details:details];
    NSData *json=[NSJSONSerialization dataWithJSONObject:details options:0 error:NULL];
    if (json) NSLog(@"[MeiFlow] native-startup-decision-v350 %@",[[NSString alloc] initWithData:json encoding:NSUTF8StringEncoding]);
}

- (UIView *)nativeStartupViewBeforeProcessLaunch {
    id handle = self.sceneHandle;
    id settings = MFSceneSessionRuntimeObjectGetter(self.sceneParameters, @"settings");
    NSInteger orientation = 0;
    NSString *factory = @"newSceneViewWithReferenceSize:contentOrientation:containerOrientation:hostRequester:";
    NSString *contextFactory = @"newScenePlaceholderContentContextWithActivationSettings:";
    NSString *rejection=nil;
    if (!MFSceneSessionIntegerGetter(settings,@"interfaceOrientation",&orientation) ||
        !MFSmallWindowInterfaceOrientationIsValid(orientation)) rejection=@"orientation-unavailable";
    else if (MFSceneSessionRuntimeObjectGetter(handle,@"sceneIfExists") != nil) rejection=@"scene-already-exists";
    else if (!MFSceneSessionRuntimeHasExactMethod([handle class],NO,factory,@"@56@0:8{CGSize=dd}16q32q40@48")) rejection=@"scene-view-factory-abi-unavailable";
    else if (!MFSceneSessionRuntimeHasExactMethod([handle class],NO,contextFactory,@"@24@0:8@16")) rejection=@"placeholder-context-factory-abi-unavailable";
    if (rejection) {
        [self recordNativeStartupOutcome:rejection view:nil orientation:orientation];
        return nil;
    }
    CGSize fixedSize = UIScreen.mainScreen.fixedCoordinateSpace.bounds.size;
    CGSize referenceSize = CGSizeMake(MIN(fixedSize.width, fixedSize.height), MAX(fixedSize.width, fixedSize.height));
    id sceneView = nil;
    UIView *result = nil;
    NSString *outcome=@"scene-view-or-provider-contract-unavailable";
    @try {
        // Both factories are "new" family and return +1. Taking the +1 over
        // lets the temporary Scene view (with the launch placeholder image it
        // hands out) and the context go away with this call; a plain id
        // return leaked one full-screen surface per window open (B25).
        sceneView = (__bridge_transfer id)((void *(*)(id, SEL, CGSize, NSInteger, NSInteger, id))objc_msgSend)(
            handle, NSSelectorFromString(factory), referenceSize, orientation, orientation, nil);
        MFLiveSystemObjectTrack(sceneView, @"temporarySceneView");
        NSString *contentSelector = @"sceneView:requestsPlaceholderContentViewWithContext:";
        id provider = MFSceneSessionRuntimeObjectGetter(sceneView, @"placeholderContentProvider");
        id activationSettings = MFSceneSessionRuntimeObjectGetter(self.applicationContext, @"activationSettings");
        id context = (__bridge_transfer id)((void *(*)(id, SEL, id))objc_msgSend)(handle, NSSelectorFromString(contextFactory), activationSettings);
        if (context == nil) outcome=@"placeholder-context-unavailable";
        if ([sceneView isKindOfClass:UIView.class] && context != nil &&
            MFSceneSessionRuntimeObjectGetter(sceneView, @"sceneHandle") == handle &&
            MFSceneSessionRuntimeHasExactMethod([sceneView class], NO, @"invalidate", @"v16@0:8") &&
            MFSceneSessionRuntimeHasExactMethod([provider class], NO, contentSelector, @"@32@0:8@16@24")) {
            outcome=@"provider-returned-nil-or-invalid-bounds";
            id content = ((id (*)(id, SEL, id, id))objc_msgSend)(provider, NSSelectorFromString(contentSelector), sceneView, context);
            if ([content isKindOfClass:UIView.class] && !CGRectIsEmpty([(UIView *)content bounds])) {
                result = content;
                MFLiveSystemObjectTrack(result, @"placeholderContentView");
                result.userInteractionEnabled = NO;
                outcome=@"native-view-returned";
            }
        }
        NSLog(@"[MeiFlow] native-startup stage=system-view-created bundle=%@ available=%d viewClass=%@ bounds=%@ providerClass=%@ orientation=%ld sceneAbsent=%d presenterAllocated=%d localRasterization=0",
              self.activeRequest.bundleIdentifier, result != nil, MFSceneSessionRuntimeClassName(result),
              result == nil ? @"" : NSStringFromCGRect(result.bounds), MFSceneSessionRuntimeClassName(provider),
              (long)orientation, MFSceneSessionRuntimeObjectGetter(handle, @"sceneIfExists") == nil,
              MFSceneSessionRuntimeObjectGetter(sceneView, @"presenter") != nil);
    } @catch (NSException *exception) {
        NSLog(@"[MeiFlow] native-startup stage=system-view-unavailable exception=%@", exception.name);
        outcome=@"provider-exception";
        result = nil;
    } @finally {
        // No process has been launched, so the temporary view cannot own the
        // live Scene. Release its observer before the launch can create one.
        if (sceneView != nil && !MFSceneSessionSendVoidExact(sceneView, @"invalidate", NULL)) {
            result = nil;
            outcome=@"temporary-view-invalidation-failed";
        }
    }
    [self recordNativeStartupOutcome:outcome view:result orientation:orientation];
    return result;
}

- (void)appendEvent:(NSString *)stage details:(NSDictionary *)details {
    if (self.events == nil) {
        self.events = [NSMutableArray array];
    }
    NSMutableDictionary<NSString *, id> *event = [@{
        @"capturedAt": [NSDate date],
        @"offsetSeconds": self.startedAt == nil ? @0 :
            @(-[self.startedAt timeIntervalSinceNow]),
        @"stage": stage ?: @"unknown",
        @"targetBundleIdentifier":
            self.activeRequest.bundleIdentifier ?: @""
    } mutableCopy];
    [event addEntriesFromDictionary:details ?: @{}];
    [self.events addObject:[event copy]];
    if (self.events.count > 30) {
        [self.events removeObjectAtIndex:0];
    }
}

- (void)clearPreparationState {
    self.completion = nil;
    self.startupPresentationHandler = nil;
    self.activeToken = nil;
    self.activeRequest = nil;
    self.application = nil;
    self.mainDisplaySceneManager = nil;
    self.displayIdentity = nil;
    self.sceneEntity = nil;
    self.sceneHandle = nil;
    self.workspace = nil;
    self.screen = nil;
    self.displayConfiguration = nil;
    self.workspaceRequest = nil;
    self.applicationContext = nil;
    self.applicationSceneTransitionContext = nil;
    self.transitionParameters = nil;
    self.processExecutionContext = nil;
    self.processIdentity = nil;
    self.processManager = nil;
    self.sceneDefinition = nil;
    self.sceneParameters = nil;
    self.launchTransaction = nil;
    self.updateSceneTransaction = nil;
    self.providerReturnedExecutionContext = nil;
    self.sceneAcquisitionMode = nil;
    self.processLaunchIssued = NO;
    self.launchCompletionReceived = NO;
    self.updateCompletionReceived = NO;
    self.ownerHandleEnumerationAttempt = 0;
    self.exactExistingPreparationActive = NO;
    self.exactExpectedScene = nil;
    self.exactExpectedHandle = nil;
    self.exactExpectedClientProcess = nil;
    self.targetOrientationPolicy = nil;
    self.exactHotReuseTargetFrame = CGRectZero;
    self.exactHotReuseGeometryRequired = NO;
    self.exactHotReuseInitialLayerContextSignature = @"";
    self.events = nil;
    self.targetLifecycleSnapshots = nil;
    self.startedAt = nil;
}

- (void)finishWithSession:(id<MFHostedSceneSession>)session
                     error:(NSError *)error {
    if (self.nativeColdFinishing) return;
    if (self.nativeColdOrientationEnabled && session == nil && !self.nativeColdCleanupDone &&
        self.updateSceneTransaction != nil && self.nativeColdProcess != nil) {
        id scene = MFSceneSessionRuntimeObjectGetter(self.sceneHandle, @"sceneIfExists");
        if (scene != nil && MFSceneSessionRuntimeObjectGetter(scene, @"clientProcess") == self.nativeColdProcess) {
            self.nativeColdFinishing = YES;
            MFBackgroundPreparedScene(scene, self.sceneHandle, self.nativeColdProcess, ^(NSError *cleanupError) {
                self.nativeColdFinishing = NO;
                self.nativeColdCleanupDone = YES;
                self.nativeColdCleanupError = cleanupError;
                [self appendEvent:@"cold-preparation-cleanup" details:@{
                    @"error": cleanupError.localizedDescription ?: @"", @"workspaceActivation": @NO
                }];
                [self finishWithSession:nil error:error ?: cleanupError];
            });
            return;
        }
    }
    MFSceneSessionPreparationCompletion completion = self.completion;
    NSArray<NSDictionary<NSString *, id> *> *events = [self.events copy];
    NSString *bundleIdentifier = self.activeRequest.bundleIdentifier ?: @"";
    BOOL exactExisting = self.exactExistingPreparationActive;
    NSError *resultError = error;
    if (resultError == nil && exactExisting && session != nil) {
        id sessionScene = [session respondsToSelector:@selector(sceneObject)] ?
            session.sceneObject : nil;
        id sessionHandle =
            [session respondsToSelector:@selector(sceneHandleObject)] ?
                session.sceneHandleObject : nil;
        id sessionProcess = MFSceneSessionRuntimeExactObjectGetter(
            sessionScene, @"clientProcess", @"@16@0:8"
        );
        id handleScene = MFSceneSessionRuntimeExactObjectGetter(
            sessionHandle, @"sceneIfExists", @"@16@0:8"
        );
        BOOL exactIdentity = sessionScene == self.exactExpectedScene &&
            sessionHandle == self.exactExpectedHandle &&
            sessionProcess == self.exactExpectedClientProcess &&
            handleScene == self.exactExpectedScene;
        if (!exactIdentity) {
            resultError = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorTargetSceneMismatch,
                @"The resumed floating session no longer matched the exact pre-Home App task identity.",
                @{
                    @"sameScene": @(sessionScene == self.exactExpectedScene),
                    @"sameHandle": @(sessionHandle == self.exactExpectedHandle),
                    @"sameClientProcess": @(
                        sessionProcess == self.exactExpectedClientProcess
                    ),
                    @"handleStillResolvesExpectedScene": @(
                        handleScene == self.exactExpectedScene
                    )
                }
            );
            [session closeWithCompletion:^(__unused NSError *closeError) {}];
            session = nil;
        }
    }
    NSDictionary<NSString *, id> *contracts = exactExisting ?
        MFSceneSessionExactExistingAdoptionContracts(bundleIdentifier) :
        MFSceneSessionRuntimeContracts(bundleIdentifier);
    NSError *diagnosticError = resultError == nil ? nil :
        MFSceneSessionErrorByAddingDiagnostics(resultError, events, contracts);
    MFHostedSceneSessionCloseCompletion cancellation = self.nativeColdCancellationCompletion;
    self.nativeColdCancellationCompletion = nil;
    if (self.nativeColdOrientationEnabled) self.nativeColdDeliveredSession = session;
    [self clearPreparationState];
    if (completion != nil) {
        completion(session, diagnosticError);
    }
    if (cancellation != nil) cancellation(self.nativeColdCleanupError);
}

- (void)cancelPreparationWithCompletion:(MFHostedSceneSessionCloseCompletion)completion {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self cancelPreparationWithCompletion:completion]; });
        return;
    }
    if (!self.nativeColdOrientationEnabled) {
        if (completion) completion(nil);
        return;
    }
    self.nativeColdCancelled = YES;
    if (self.activeToken == nil) {
        id<MFHostedSceneSession> session = self.nativeColdDeliveredSession;
        if (session == nil) { if (completion) completion(nil); return; }
        id scene = session.sceneObject, handle = session.sceneHandleObject;
        id process = MFSceneSessionRuntimeObjectGetter(scene, @"clientProcess");
        [session closeWithCompletion:^(__unused NSError *error) {
            MFBackgroundPreparedScene(scene, handle, process, completion);
        }];
        return;
    }
    self.nativeColdCancellationCompletion = completion;
    NSArray *transactions = @[self.launchTransaction ?: NSNull.null, self.updateSceneTransaction ?: NSNull.null];
    for (id transaction in transactions) {
        if (transaction == NSNull.null) continue;
        BOOL interruptible = NO;
        if (MFSceneSessionBoolGetter(transaction, @"isInterruptible", &interruptible) && interruptible) {
            MFSceneSessionSendVoidExact(transaction, @"interrupt", NULL);
        }
    }
    if (self.activeToken != nil && !self.processLaunchIssued && self.updateSceneTransaction == nil) {
        [self finishWithSession:nil error:MFSceneSessionError(
            MFSceneSessionProviderErrorUnsupportedRequest, @"Cold preparation cancelled before issuance.")];
    }
}

- (void)finishExactExistingWithSession:
        (id<MFHostedSceneSession>)session
                                  error:(NSError *)error {
    [self finishWithSession:session error:error];
}

// Evidence-only legacy envelope. No production caller or public declaration
// exists after 167; retain it solely to compare future private-ABI reports.
- (void)collectLegacyExactExistingSessionEvidenceForRequest:
        (MFSmallWindowRequest *)request
                                expectedScene:(id)expectedScene
                               expectedHandle:(id)expectedHandle
                        expectedClientProcess:(id)expectedClientProcess
                                   completion:
        (MFSceneSessionPreparationCompletion)completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self collectLegacyExactExistingSessionEvidenceForRequest:request
                                                        expectedScene:
                expectedScene
                                                       expectedHandle:
                expectedHandle
                                                expectedClientProcess:
                expectedClientProcess
                                                           completion:
                completion];
        });
        return;
    }

    NSString *bundleIdentifier = request.bundleIdentifier ?: @"";
    NSDictionary<NSString *, id> *contracts =
        MFSceneSessionExactExistingAdoptionContracts(bundleIdentifier);
    if (self.activeToken != nil) {
        NSError *error = MFSceneSessionErrorByAddingDiagnostics(
            MFSceneSessionError(
                MFSceneSessionProviderErrorBusy,
                @"A system-owner Scene session preparation is already active."
            ),
            @[],
            contracts
        );
        if (completion != nil) {
            completion(nil, error);
        }
        return;
    }
    if (![request isValid] || bundleIdentifier.length == 0 ||
        expectedScene == nil || expectedHandle == nil ||
        expectedClientProcess == nil) {
        NSError *error = MFSceneSessionErrorByAddingDiagnostics(
            MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorUnsupportedRequest,
                @"Exact-existing adoption requires a valid request and a complete expected Scene identity.",
                @{
                    @"requestValid": @([request isValid]),
                    @"bundleIdentifier": bundleIdentifier,
                    @"hasExpectedScene": @(expectedScene != nil),
                    @"hasExpectedHandle": @(expectedHandle != nil),
                    @"hasExpectedClientProcess":
                        @(expectedClientProcess != nil)
                }
            ),
            @[],
            contracts
        );
        if (completion != nil) {
            completion(nil, error);
        }
        return;
    }

    self.activeToken = NSUUID.UUID.UUIDString;
    self.activeRequest = request;
    self.completion = completion;
    self.events = [NSMutableArray array];
    self.targetLifecycleSnapshots = [NSMutableArray array];
    self.startedAt = [NSDate date];
    self.exactExistingPreparationActive = YES;
    self.exactExpectedScene = expectedScene;
    self.exactExpectedHandle = expectedHandle;
    self.exactExpectedClientProcess = expectedClientProcess;
    NSString *token = self.activeToken;
    [self appendEvent:@"exact-existing-adoption-started" details:@{
        @"source": MFSmallWindowRequestSourceName(request.source),
        @"expectedSceneToken": MFSceneSessionRuntimeObjectToken(expectedScene),
        @"expectedHandleToken": MFSceneSessionRuntimeObjectToken(expectedHandle),
        @"expectedClientProcessToken":
            MFSceneSessionRuntimeObjectToken(expectedClientProcess),
        @"callsSceneEntityInitializer": @YES,
        @"sceneEntityInitializerIsConditional": @YES,
        @"callsProcessLaunch": @NO,
        @"callsWorkspaceRequest": @YES,
        @"callsOwnerDefinitionTransaction": @YES,
        @"callsFBUpdateSceneTransaction": @YES,
        @"callsFrontBoardSceneFactory": @NO,
        @"callsDirectSceneActivation": @NO
    }];

    NSError *error = nil;
    id application = nil;
    id mainDisplaySceneManager = nil;
    id matchedScene = nil;
    id matchedHandle = nil;
    id matchedClientProcess = nil;
    NSString *matchedSceneIdentifier = nil;
    NSUInteger targetSceneCount = 0;
    NSUInteger externalHandleCount = 0;
    @try {
        Class applicationControllerClass = NSClassFromString(
            @"SBApplicationController"
        );
        id applicationController = MFSceneSessionRuntimeExactClassObjectGetter(
            applicationControllerClass, @"sharedInstance", @"@16@0:8"
        );
        if (applicationController == nil || !MFSceneSessionRuntimeHasExactMethod(
                [applicationController class], NO,
                @"applicationWithBundleIdentifier:", @"@24@0:8@16")) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorApplicationUnavailable,
                @"SBApplicationController did not expose the verified App lookup contract."
            );
        }
        if (error == nil) {
            id (*sendObjectWithObject)(id, SEL, id) =
                (void *)objc_msgSend;
            application = sendObjectWithObject(
                applicationController,
                NSSelectorFromString(@"applicationWithBundleIdentifier:"),
                bundleIdentifier
            );
            id applicationBundleIdentifier = MFSceneSessionRuntimeExactObjectGetter(
                application, @"bundleIdentifier", @"@16@0:8"
            );
            if (application == nil ||
                ![applicationBundleIdentifier isKindOfClass:NSString.class] ||
                ![applicationBundleIdentifier isEqualToString:
                    bundleIdentifier]) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorApplicationUnavailable,
                    @"SpringBoard did not return the exact requested system application.",
                    @{
                        @"applicationClass":
                            MFSceneSessionRuntimeClassName(application),
                        @"expectedBundleIdentifier": bundleIdentifier,
                        @"actualBundleIdentifier":
                            [applicationBundleIdentifier
                                isKindOfClass:NSString.class] ?
                                applicationBundleIdentifier : @""
                    }
                );
            }
        }
        if (error == nil) {
            mainDisplaySceneManager = MFSceneSessionRuntimeExactClassObjectGetter(
                NSClassFromString(@"SBSceneManagerCoordinator"),
                @"mainDisplaySceneManager",
                @"@16@0:8"
            );
            if (mainDisplaySceneManager == nil ||
                ![mainDisplaySceneManager isKindOfClass:
                    NSClassFromString(@"SBMainDisplaySceneManager")]) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorOwnerObjectUnavailable,
                    @"The exact-existing path could not resolve the verified main-display Scene manager.",
                    @{
                        @"managerClass":
                            MFSceneSessionRuntimeClassName(mainDisplaySceneManager)
                    }
                );
            }
        }
        if (error == nil) {
            id externalHandles = MFSceneSessionRuntimeExactObjectGetter(
                mainDisplaySceneManager,
                @"externalApplicationSceneHandles",
                @"@16@0:8"
            );
            if (![externalHandles conformsToProtocol:
                    @protocol(NSFastEnumeration)]) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorOwnerObjectUnavailable,
                    @"The exact-existing path could not enumerate the verified external Scene handles.",
                    @{
                        @"externalHandlesClass":
                            MFSceneSessionRuntimeClassName(externalHandles)
                    }
                );
            } else {
                NSString *requiredPrefix = [NSString stringWithFormat:
                    @"sceneID:%@-", bundleIdentifier
                ];
                for (id candidateHandle in externalHandles) {
                    externalHandleCount += 1;
                    id candidateScene = MFSceneSessionRuntimeExactObjectGetter(
                        candidateHandle, @"sceneIfExists", @"@16@0:8"
                    );
                    id identifierValue = MFSceneSessionRuntimeExactObjectGetter(
                        candidateScene, @"identifier", @"@16@0:8"
                    );
                    if (![identifierValue isKindOfClass:NSString.class] ||
                        ![identifierValue hasPrefix:requiredPrefix]) {
                        continue;
                    }
                    targetSceneCount += 1;
                    matchedHandle = candidateHandle;
                    matchedScene = candidateScene;
                    matchedSceneIdentifier = identifierValue;
                    matchedClientProcess = MFSceneSessionRuntimeExactObjectGetter(
                        candidateScene, @"clientProcess", @"@16@0:8"
                    );
                }
            }
        }
        if (error == nil) {
            BOOL handleClassMatches = matchedHandle != nil &&
                [matchedHandle isKindOfClass:NSClassFromString(
                    @"SBDeviceApplicationSceneHandle"
                )];
            id expectedHandleScene = MFSceneSessionRuntimeExactObjectGetter(
                expectedHandle, @"sceneIfExists", @"@16@0:8"
            );
            id resolvedScene = MFSceneSessionResolveIdentifier(
                matchedSceneIdentifier
            );
            BOOL identityMatches = targetSceneCount == 1 &&
                handleClassMatches && matchedHandle == expectedHandle &&
                matchedScene == expectedScene &&
                expectedHandleScene == expectedScene &&
                resolvedScene == expectedScene &&
                matchedClientProcess == expectedClientProcess;
            [self appendEvent:@"exact-existing-identity-revalidated"
                       details:@{
                @"externalHandleCount": @(externalHandleCount),
                @"targetSceneCount": @(targetSceneCount),
                @"sceneIdentifier": matchedSceneIdentifier ?: @"",
                @"matchedSceneToken":
                    MFSceneSessionRuntimeObjectToken(matchedScene),
                @"matchedHandleToken":
                    MFSceneSessionRuntimeObjectToken(matchedHandle),
                @"matchedClientProcessToken":
                    MFSceneSessionRuntimeObjectToken(matchedClientProcess),
                @"sameScene": @(matchedScene == expectedScene),
                @"sameHandle": @(matchedHandle == expectedHandle),
                @"sameClientProcess":
                    @(matchedClientProcess == expectedClientProcess),
                @"expectedHandleStillResolvesExpectedScene":
                    @(expectedHandleScene == expectedScene),
                @"identifierResolvesExpectedScene":
                    @(resolvedScene == expectedScene),
                @"systemApplicationBundleMatches": @YES,
                @"callsSceneEntityInitializer": @NO,
                @"callsProcessLaunch": @NO,
                @"callsWorkspaceRequest": @NO,
                @"callsOwnerDefinitionTransaction": @NO,
                @"callsFBUpdateSceneTransaction": @NO,
                @"callsFrontBoardSceneFactory": @NO,
                @"callsDirectSceneActivation": @NO
            }];
            if (!identityMatches) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorTargetSceneMismatch,
                    @"The system no longer exposes exactly the caller's expected App Scene identity.",
                    @{
                        @"externalHandleCount": @(externalHandleCount),
                        @"targetSceneCount": @(targetSceneCount),
                        @"sceneIdentifier":
                            matchedSceneIdentifier ?: @"",
                        @"sameScene": @(matchedScene == expectedScene),
                        @"sameHandle": @(matchedHandle == expectedHandle),
                        @"sameClientProcess":
                            @(matchedClientProcess == expectedClientProcess),
                        @"expectedHandleStillResolvesExpectedScene":
                            @(expectedHandleScene == expectedScene),
                        @"identifierResolvesExpectedScene":
                            @(resolvedScene == expectedScene),
                        @"handleClassMatches": @(handleClassMatches)
                    }
                );
            }
        }
    } @catch (NSException *exception) {
        error = MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorTargetSceneMismatch,
            @"Exact-existing Scene identity revalidation raised an Objective-C exception.",
            @{
                @"exceptionName": exception.name ?: @"",
                @"exceptionReason": exception.reason ?: @""
            }
        );
    }

    if (error != nil || ![self.activeToken isEqualToString:token]) {
        [self appendEvent:@"exact-existing-adoption-rejected" details:@{
            @"errorDescription": error.localizedDescription ?: @"",
            @"callsSceneEntityInitializer": @NO,
            @"callsProcessLaunch": @NO,
            @"callsFBUpdateSceneTransaction": @NO,
            @"callsFrontBoardSceneFactory": @NO
        }];
        [self finishExactExistingWithSession:nil error:error ?:
            MFSceneSessionError(
                MFSceneSessionProviderErrorBusy,
                @"The exact-existing adoption was superseded."
            )];
        return;
    }

    self.application = application;
    NSInteger currentOrientation = UIInterfaceOrientationUnknown;
    MFResolveMainDisplayInterfaceOrientation(&currentOrientation, NULL);
    self.targetOrientationPolicy =
        MFSmallWindowInstalledOrientationPolicy(
            bundleIdentifier, currentOrientation);
    MFSceneSessionLogNativeScenePlan(
        bundleIdentifier,
        self.targetOrientationPolicy,
        currentOrientation,
        @"exact-existing");
    NSLog(@"[MeiFlow] small-window target-orientation-policy bundle=%@ resolved=%d constrained=%d aspect=%@ mask=%@ preferred=%@ source=%@ sourceKey=%@ failureReason=%@ contentCaptured=0",
          bundleIdentifier,
          [self.targetOrientationPolicy[@"resolved"] boolValue],
          [self.targetOrientationPolicy[@"constrained"] boolValue],
          self.targetOrientationPolicy[@"aspect"] ?: @"",
          self.targetOrientationPolicy[@"orientationMask"] ?: @0,
          self.targetOrientationPolicy[@"preferredOrientation"] ?: @0,
          self.targetOrientationPolicy[@"source"] ?: @"",
          self.targetOrientationPolicy[@"sourceKey"] ?: @"",
          self.targetOrientationPolicy[@"failureReason"] ?: @"");
    self.mainDisplaySceneManager = mainDisplaySceneManager;
    self.sceneHandle = matchedHandle;
    self.displayIdentity = MFSceneSessionRuntimeExactObjectGetter(
        mainDisplaySceneManager, @"displayIdentity", @"@16@0:8"
    );
    NSDictionary<NSString *, id> *readiness =
        MFSceneSessionPresentationReadiness(matchedScene);
    BOOL verifiedRunningBackground =
        [readiness[@"foregroundReadable"] boolValue] &&
        ![readiness[@"foreground"] boolValue] &&
        [readiness[@"backgroundedReadable"] boolValue] &&
        [readiness[@"backgrounded"] boolValue] &&
        [readiness[@"processRunningReadable"] boolValue] &&
        [readiness[@"processRunning"] boolValue] &&
        [readiness[@"processForegroundReadable"] boolValue] &&
        ![readiness[@"processForeground"] boolValue] &&
        [readiness[@"processVisibilityReadable"] boolValue] &&
        [readiness[@"processVisibility"] integerValue] != 2;
    if (!verifiedRunningBackground) {
        [self appendEvent:@"exact-existing-background-contract-rejected"
                   details:@{
            @"readiness": readiness,
            @"sameScene": @(matchedScene == expectedScene),
            @"sameHandle": @(matchedHandle == expectedHandle),
            @"sameClientProcess": @(
                matchedClientProcess == expectedClientProcess
            ),
            @"floatingPresenterCreated": @NO
        }];
        [self finishExactExistingWithSession:nil error:
            MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorSceneTransactionFailed,
                @"The exact existing App task was not in a fully released running-background lifecycle immediately before floating-owner resume.",
                @{@"readiness": readiness}
            )];
        return;
    }

    MFApplicationLifecycleRecord *record =
        [self.lifecycleStore recordForBundleIdentifier:bundleIdentifier];
    id recordHandle = MFSceneSessionRuntimeExactObjectGetter(
        record.sceneEntity, @"sceneHandle", @"@16@0:8"
    );
    BOOL exactOwnerRecord = record != nil &&
        [record.sceneIdentifier isEqualToString:matchedSceneIdentifier] &&
        record.application == application &&
        record.mainDisplaySceneManager == mainDisplaySceneManager &&
        record.sceneHandle == matchedHandle && recordHandle == matchedHandle;
    BOOL ownerRecordReconciled = NO;
    NSError *reconciliationError = nil;
    if (!exactOwnerRecord) {
        exactOwnerRecord = [self reconcileOwnerRecordForExistingScene:
            matchedScene
                                                     existingHandle:
            matchedHandle
                                                     sceneIdentifier:
            matchedSceneIdentifier
                                                               error:
            &reconciliationError];
        ownerRecordReconciled = exactOwnerRecord;
        record = [self.lifecycleStore recordForBundleIdentifier:
            bundleIdentifier];
    }
    if (!exactOwnerRecord || record.sceneEntity == nil ||
        self.displayIdentity == nil) {
        [self appendEvent:@"exact-existing-owner-record-rejected" details:@{
            @"errorDescription":
                reconciliationError.localizedDescription ?: @"",
            @"sameScene": @(matchedScene == expectedScene),
            @"sameHandle": @(matchedHandle == expectedHandle),
            @"sameClientProcess": @(
                matchedClientProcess == expectedClientProcess
            ),
            @"floatingPresenterCreated": @NO
        }];
        [self finishExactExistingWithSession:nil error:
            reconciliationError ?: MFSceneSessionError(
                MFSceneSessionProviderErrorOwnerContractUnavailable,
                @"The exact existing Scene owner record could not be reconstructed without changing task identity."
            )];
        return;
    }

    self.sceneEntity = record.sceneEntity;
    self.displayIdentity = record.displayIdentity;
    self.sceneAcquisitionMode = @"exact-hot-reuse-owner-transaction";
    [self.targetLifecycleSnapshots addObject:
        MFSceneSessionTargetLifecycleSnapshot(
            @"exact-existing-before-owner-resume",
            matchedScene,
            matchedHandle,
            application,
            self.startedAt
        )];
    [self appendEvent:@"exact-existing-owner-resume-started" details:@{
        @"readiness": readiness,
        @"sameScene": @YES,
        @"sameHandle": @YES,
        @"sameClientProcess": @YES,
        @"ownerRecordReconciled": @(ownerRecordReconciled),
        @"callsProcessLaunch": @NO,
        @"callsFrontBoardSceneFactory": @NO,
        @"callsFBUpdateSceneTransaction": @YES
    }];
    [self beginHotReuseExistingProcessResumeForScene:matchedScene token:token];
}

- (void)prepareSessionForRequest:(MFSmallWindowRequest *)request
                       completion:(MFSceneSessionPreparationCompletion)completion {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self prepareSessionForRequest:request completion:completion];
        });
        return;
    }
    if (self.activeToken != nil) {
        completion(nil, MFSceneSessionError(
            MFSceneSessionProviderErrorBusy,
            @"A system-owner Scene session preparation is already active."
        ));
        return;
    }
    if (![request isValid] || request.bundleIdentifier.length == 0) {
        completion(nil, MFSceneSessionError(
            MFSceneSessionProviderErrorUnsupportedRequest,
            @"The system Scene adapter requires a valid App bundle identifier."
        ));
        return;
    }

    self.activeToken = NSUUID.UUID.UUIDString;
    self.activeRequest = request;
    self.completion = completion;
    self.nativeColdCancelled = NO;
    self.nativeColdCleanupDone = NO;
    self.nativeColdCleanupError = nil;
    self.nativeColdProcess = nil;
    self.nativeColdDeliveredSession = nil;
    self.events = [NSMutableArray array];
    self.targetLifecycleSnapshots = [NSMutableArray array];
    self.startedAt = [NSDate date];
    self.ownerHandleEnumerationAttempt = 0;
    [self appendEvent:@"system-target-resolution-started" details:@{
        @"source": MFSmallWindowRequestSourceName(request.source),
        @"lifecycleRecordCount":
            @([self.lifecycleStore diagnosticSnapshot].count),
        @"requiresSettingsScene": @NO,
        @"requiresRetainedOwnerLeaseForForegroundScene": @NO
    }];
    [self beginOwnerChainWithToken:self.activeToken];
}

- (void)beginOwnerChainWithToken:(NSString *)token {
    if (![self.activeToken isEqualToString:token]) {
        return;
    }

    Class applicationControllerClass = NSClassFromString(
        @"SBApplicationController"
    );
    Class coordinatorClass = NSClassFromString(@"SBSceneManagerCoordinator");
    Class entityClass = NSClassFromString(@"SBDeviceApplicationSceneEntity");
    NSString *initializerName =
        @"initWithApplication:generatingNewPrimarySceneIfRequired:sceneHandleProvider:displayIdentity:";
    NSError *error = nil;
    __block id existingTargetHandle = nil;
    __block id existingTargetScene = nil;
    __block NSString *existingTargetIdentifier = nil;
    __block NSUInteger existingTargetCount = 0;
    BOOL sceneEntityInitializerCalled = NO;
    @try {
        id applicationController = MFSceneSessionRuntimeExactClassObjectGetter(
            applicationControllerClass, @"sharedInstance", @"@16@0:8");
        if (applicationController == nil || !MFSceneSessionRuntimeHasExactMethod(
                [applicationController class], NO,
                @"applicationWithBundleIdentifier:", @"@24@0:8@16")) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorApplicationUnavailable,
                @"SBApplicationController did not expose the verified App lookup contract."
            );
        }
        if (error == nil) {
            id (*sendObjectWithObject)(id, SEL, id) = (void *)objc_msgSend;
            self.application = sendObjectWithObject(
                applicationController,
                NSSelectorFromString(@"applicationWithBundleIdentifier:"),
                self.activeRequest.bundleIdentifier
            );
            id applicationBundleIdentifier =
                MFSceneSessionRuntimeExactObjectGetter(
                    self.application, @"bundleIdentifier", @"@16@0:8");
            if (self.application == nil ||
                ![applicationBundleIdentifier isEqualToString:
                    self.activeRequest.bundleIdentifier]) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorApplicationUnavailable,
                    @"SpringBoard did not return the requested SBApplication.",
                    @{
                        @"applicationClass": MFSceneSessionRuntimeClassName(
                            self.application),
                        @"actualBundleIdentifier":
                            [applicationBundleIdentifier
                                isKindOfClass:NSString.class] ?
                                applicationBundleIdentifier : @""
                    }
                );
            }
            if (error == nil) {
                NSInteger currentOrientation =
                    UIInterfaceOrientationUnknown;
                MFResolveMainDisplayInterfaceOrientation(
                    &currentOrientation, NULL);
                self.targetOrientationPolicy =
                    MFSmallWindowInstalledOrientationPolicy(
                        self.activeRequest.bundleIdentifier,
                        currentOrientation);
                MFSceneSessionLogNativeScenePlan(
                    self.activeRequest.bundleIdentifier,
                    self.targetOrientationPolicy,
                    currentOrientation,
                    @"owner-chain");
                NSLog(@"[MeiFlow] small-window target-orientation-policy bundle=%@ resolved=%d constrained=%d aspect=%@ mask=%@ preferred=%@ source=%@ sourceKey=%@ failureReason=%@ contentCaptured=0",
                      self.activeRequest.bundleIdentifier,
                      [self.targetOrientationPolicy[@"resolved"] boolValue],
                      [self.targetOrientationPolicy[@"constrained"] boolValue],
                      self.targetOrientationPolicy[@"aspect"] ?: @"",
                      self.targetOrientationPolicy[@"orientationMask"] ?: @0,
                      self.targetOrientationPolicy[@"preferredOrientation"] ?: @0,
                      self.targetOrientationPolicy[@"source"] ?: @"",
                      self.targetOrientationPolicy[@"sourceKey"] ?: @"",
                      self.targetOrientationPolicy[@"failureReason"] ?: @"");
            }
        }
        if (error == nil) {
            self.mainDisplaySceneManager =
                MFSceneSessionRuntimeExactClassObjectGetter(
                    coordinatorClass,
                    @"mainDisplaySceneManager",
                    @"@16@0:8"
                );
            BOOL managerMatches = self.mainDisplaySceneManager != nil &&
                [self.mainDisplaySceneManager isKindOfClass:
                    NSClassFromString(@"SBMainDisplaySceneManager")];
            if (!managerMatches) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorOwnerObjectUnavailable,
                    @"The main-display Scene manager did not match the supported contract.",
                    @{
                        @"managerClass": MFSceneSessionRuntimeClassName(
                            self.mainDisplaySceneManager)
                    }
                );
            }
        }
        if (error == nil) {
            NSString *handlesGetterTypes = MFSceneSessionRuntimeMethodTypes(
                [self.mainDisplaySceneManager class], NO,
                @"externalApplicationSceneHandles"
            );
            BOOL handlesGetterContractComplete =
                [handlesGetterTypes isEqualToString:@"@16@0:8"];
            BOOL handlesGetterInvoked = NO;
            id externalHandles = nil;
            if (!handlesGetterContractComplete) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorOwnerContractUnavailable,
                    @"The external Scene handle getter ABI is unavailable.",
                    @{
                        @"handlesResolutionState": @"unavailable",
                        @"handlesGetterTypes": handlesGetterTypes ?: @"",
                        @"handlesGetterInvoked": @NO,
                        @"handlesReturnedNil": @NO,
                        @"enumerationCompleted": @NO,
                        @"callsSceneEntityInitializer": @NO
                    }
                );
            } else {
                handlesGetterInvoked = YES;
                id (*sendObject)(id, SEL) = (void *)objc_msgSend;
                externalHandles = sendObject(
                    self.mainDisplaySceneManager,
                    NSSelectorFromString(@"externalApplicationSceneHandles")
                );
            }

            if (error == nil && externalHandles == nil) {
                if (self.ownerHandleEnumerationAttempt < 5) {
                    self.ownerHandleEnumerationAttempt += 1;
                    [self appendEvent:@"external-handles-nil-retry-scheduled"
                              details:@{
                        @"attempt": @(self.ownerHandleEnumerationAttempt),
                        @"maximumRetries": @5,
                        @"handlesResolutionState": @"getter-succeeded-nil",
                        @"handlesGetterTypes": handlesGetterTypes,
                        @"handlesGetterInvoked": @(handlesGetterInvoked),
                        @"handlesReturnedNil": @YES,
                        @"enumerationCompleted": @NO,
                        @"callsSceneEntityInitializer": @NO
                    }];
                    dispatch_after(dispatch_time(
                        DISPATCH_TIME_NOW,
                        (int64_t)(0.04 * NSEC_PER_SEC)
                    ), dispatch_get_main_queue(), ^{
                        [self beginOwnerChainWithToken:token];
                    });
                    return;
                }
                self.sceneAcquisitionMode =
                    @"cold-or-existing-owner-provider-resolution";
                [self appendEvent:@"external-handles-nil-provider-arbitration"
                          details:@{
                    @"attempt": @(self.ownerHandleEnumerationAttempt),
                    @"handlesResolutionState": @"getter-succeeded-nil",
                    @"handlesGetterTypes": handlesGetterTypes,
                    @"handlesGetterInvoked": @(handlesGetterInvoked),
                    @"handlesReturnedNil": @YES,
                    @"enumerationCompleted": @NO,
                    @"providerRoute":
                        @"entity-handle-will-arbitrate-cold-or-existing",
                    @"callsSceneEntityInitializer": @NO,
                    @"createsSecondScene": @NO
                }];
            } else if (error == nil && ![externalHandles conformsToProtocol:
                    @protocol(NSFastEnumeration)]) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorOwnerObjectUnavailable,
                    @"The external Scene handle getter returned a non-enumerable object.",
                    @{
                        @"handlesResolutionState": @"unavailable",
                        @"handlesGetterTypes": handlesGetterTypes,
                        @"handlesGetterInvoked": @(handlesGetterInvoked),
                        @"handlesReturnedNil": @NO,
                        @"externalHandlesClass":
                            MFSceneSessionRuntimeClassName(externalHandles),
                        @"enumerationCompleted": @NO,
                        @"callsSceneEntityInitializer": @NO
                    }
                );
            } else if (error == nil) {
                NSString *targetPrefix = [NSString stringWithFormat:
                    @"sceneID:%@-",
                    self.activeRequest.bundleIdentifier];
                NSUInteger handleCount = 0;
                NSUInteger handleContractFailureCount = 0;
                for (id handle in externalHandles) {
                    handleCount += 1;
                    BOOL handleContractComplete =
                        [handle isKindOfClass:NSClassFromString(
                            @"SBDeviceApplicationSceneHandle")] &&
                        MFSceneSessionRuntimeHasExactMethod(
                            [handle class], NO,
                            @"sceneIdentifier", @"@16@0:8") &&
                        MFSceneSessionRuntimeHasExactMethod(
                            [handle class], NO,
                            @"sceneIfExists", @"@16@0:8");
                    if (!handleContractComplete) {
                        handleContractFailureCount += 1;
                        continue;
                    }
                    id handleIdentifier = MFSceneSessionRuntimeExactObjectGetter(
                        handle, @"sceneIdentifier", @"@16@0:8");
                    if (![handleIdentifier isKindOfClass:NSString.class]) {
                        handleContractFailureCount += 1;
                        continue;
                    }
                    if (![handleIdentifier hasPrefix:targetPrefix]) {
                        continue;
                    }
                    existingTargetCount += 1;
                    if (existingTargetHandle == nil) {
                        existingTargetHandle = handle;
                        existingTargetIdentifier = handleIdentifier;
                    }
                    id candidateScene = MFSceneSessionRuntimeExactObjectGetter(
                        handle, @"sceneIfExists", @"@16@0:8");
                    if (candidateScene == nil) {
                        continue;
                    }
                    id sceneIdentifier = MFSceneSessionRuntimeExactObjectGetter(
                        candidateScene, @"identifier", @"@16@0:8");
                    id clientProcess = MFSceneSessionRuntimeExactObjectGetter(
                        candidateScene, @"clientProcess", @"@16@0:8");
                    if (![sceneIdentifier isEqual:handleIdentifier] ||
                        clientProcess == nil) {
                        handleContractFailureCount += 1;
                        continue;
                    }
                    if (existingTargetScene == nil) {
                        existingTargetScene = candidateScene;
                    }
                }
                [self appendEvent:@"external-handles-checked" details:@{
                    @"handlesResolutionState":
                        handleContractFailureCount == 0 ?
                            @"enumerable" : @"unavailable",
                    @"handlesGetterTypes": handlesGetterTypes,
                    @"handlesGetterInvoked": @(handlesGetterInvoked),
                    @"handlesReturnedNil": @NO,
                    @"externalHandlesClass":
                        MFSceneSessionRuntimeClassName(externalHandles),
                    @"externalHandleCount": @(handleCount),
                    @"existingTargetHandleCount": @(existingTargetCount),
                    @"existingTargetSceneCount":
                        @(existingTargetScene == nil ? 0 : 1),
                    @"existingTargetSceneIdentifier":
                        existingTargetIdentifier ?: @"",
                    @"handleContractFailureCount":
                        @(handleContractFailureCount),
                    @"enumerationCompleted": @YES,
                    @"callsSceneEntityInitializer": @NO
                }];
                if (handleContractFailureCount > 0) {
                    error = MFSceneSessionErrorWithContext(
                        MFSceneSessionProviderErrorOwnerContractUnavailable,
                        @"The external Scene handle enumeration was incomplete.",
                        @{
                            @"handlesResolutionState": @"unavailable",
                            @"externalHandleCount": @(handleCount),
                            @"handleContractFailureCount":
                                @(handleContractFailureCount),
                            @"enumerationCompleted": @YES
                        }
                    );
                } else if (existingTargetCount > 1) {
                    error = MFSceneSessionErrorWithContext(
                        MFSceneSessionProviderErrorOwnerContractUnavailable,
                        @"More than one target Scene handle matched the main-display owner.",
                        @{
                            @"existingTargetHandleCount":
                                @(existingTargetCount),
                            @"existingTargetSceneIdentifier":
                                existingTargetIdentifier ?: @""
                        }
                    );
                } else if (existingTargetScene != nil) {
                    self.sceneAcquisitionMode = @"existing-system-scene";
                } else if (existingTargetHandle != nil) {
                    self.sceneAcquisitionMode =
                        @"existing-handle-owner-provider-resolution";
                } else {
                    self.sceneAcquisitionMode = @"cold-create";
                }
            }
        }
        if (error == nil && existingTargetScene == nil) {
            self.displayIdentity = MFSceneSessionRuntimeExactObjectGetter(
                self.mainDisplaySceneManager,
                @"displayIdentity",
                @"@16@0:8"
            );
            if (self.displayIdentity == nil ||
                ![self.displayIdentity isKindOfClass:
                    NSClassFromString(@"FBSDisplayIdentity")]) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorOwnerObjectUnavailable,
                    @"The main-display identity did not match the supported contract.",
                    @{
                        @"displayIdentityClass": MFSceneSessionRuntimeClassName(
                            self.displayIdentity)
                    }
                );
            }
        }
        if (error == nil && existingTargetScene == nil &&
            !MFSceneSessionRuntimeHasExactMethod(
                entityClass, NO, initializerName,
                @"@44@0:8@16B24@28@36")) {
            error = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorOwnerContractUnavailable,
                @"The full system-owner Scene entity initializer ABI changed.",
                @{
                    @"actualTypes": MFSceneSessionRuntimeMethodTypes(
                        entityClass, NO, initializerName)
                }
            );
        }
        if (error == nil && existingTargetScene == nil) {
            id allocatedEntity = [entityClass alloc];
            id (*sendInitializer)(id, SEL, id, BOOL, id, id) =
                (void *)objc_msgSend;
            sceneEntityInitializerCalled = YES;
            self.sceneEntity = sendInitializer(
                allocatedEntity,
                NSSelectorFromString(initializerName),
                self.application,
                NO,
                self.mainDisplaySceneManager,
                self.displayIdentity
            );
            if (self.sceneEntity == nil) {
                error = MFSceneSessionError(
                    MFSceneSessionProviderErrorEntityInitializationFailed,
                    @"The system-owner Scene entity initializer returned nil."
                );
            }
        }
        if (error == nil && existingTargetScene == nil) {
            self.sceneHandle = MFSceneSessionRuntimeExactObjectGetter(
                self.sceneEntity, @"sceneHandle", @"@16@0:8");
            BOOL handleMatches = self.sceneHandle != nil &&
                [self.sceneHandle isKindOfClass:
                    NSClassFromString(@"SBDeviceApplicationSceneHandle")];
            BOOL handleContractComplete = handleMatches &&
                MFSceneSessionRuntimeHasExactMethod(
                    [self.sceneHandle class], NO,
                    @"sceneIdentifier", @"@16@0:8") &&
                MFSceneSessionRuntimeHasExactMethod(
                    [self.sceneHandle class], NO,
                    @"sceneIfExists", @"@16@0:8");
            if (!handleContractComplete) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorSceneHandleUnavailable,
                    @"The system-owner entity did not return the verified Scene handle.",
                    @{
                        @"entityClass": MFSceneSessionRuntimeClassName(
                            self.sceneEntity),
                        @"handleClass": MFSceneSessionRuntimeClassName(
                            self.sceneHandle),
                        @"sceneIdentifierTypes": self.sceneHandle == nil ? @"" :
                            MFSceneSessionRuntimeMethodTypes(
                                [self.sceneHandle class], NO,
                                @"sceneIdentifier"),
                        @"sceneIfExistsTypes": self.sceneHandle == nil ? @"" :
                            MFSceneSessionRuntimeMethodTypes(
                                [self.sceneHandle class], NO,
                                @"sceneIfExists")
                    }
                );
            } else if (existingTargetHandle != nil &&
                       self.sceneHandle != existingTargetHandle) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorSceneHandleUnavailable,
                    @"The provider returned a different handle for an already observed target owner.",
                    @{
                        @"observedHandleToken":
                            MFSceneSessionRuntimeObjectToken(existingTargetHandle),
                        @"providerHandleToken":
                            MFSceneSessionRuntimeObjectToken(self.sceneHandle),
                        @"createsSecondScene": @NO
                    }
                );
            } else {
                id returnedIdentifier = MFSceneSessionRuntimeExactObjectGetter(
                    self.sceneHandle, @"sceneIdentifier", @"@16@0:8");
                NSString *requiredPrefix = [NSString stringWithFormat:
                    @"sceneID:%@-", self.activeRequest.bundleIdentifier];
                if (![returnedIdentifier isKindOfClass:NSString.class] ||
                    ![returnedIdentifier hasPrefix:requiredPrefix]) {
                    error = MFSceneSessionErrorWithContext(
                        MFSceneSessionProviderErrorSceneHandleUnavailable,
                        @"The provider handle identity did not match the requested application.",
                        @{
                            @"returnedSceneIdentifier":
                                [returnedIdentifier
                                    isKindOfClass:NSString.class] ?
                                    returnedIdentifier : @"",
                            @"requiredPrefix": requiredPrefix
                        }
                    );
                } else {
                    id returnedScene = MFSceneSessionRuntimeExactObjectGetter(
                        self.sceneHandle, @"sceneIfExists", @"@16@0:8");
                    NSString *providerRoute = @"cold";
                    if (returnedScene != nil) {
                        id returnedSceneIdentifier =
                            MFSceneSessionRuntimeExactObjectGetter(
                                returnedScene, @"identifier", @"@16@0:8");
                        id returnedClientProcess =
                            MFSceneSessionRuntimeExactObjectGetter(
                                returnedScene, @"clientProcess", @"@16@0:8");
                        if (![returnedSceneIdentifier
                                isEqual:returnedIdentifier] ||
                            returnedClientProcess == nil) {
                            error = MFSceneSessionErrorWithContext(
                                MFSceneSessionProviderErrorSceneHandleUnavailable,
                                @"The provider handle resolved an incomplete existing Scene identity.",
                                @{
                                    @"handleSceneIdentifier":
                                        returnedIdentifier,
                                    @"sceneIdentifier":
                                        [returnedSceneIdentifier
                                            isKindOfClass:NSString.class] ?
                                            returnedSceneIdentifier : @"",
                                    @"hasClientProcess":
                                        @(returnedClientProcess != nil)
                                }
                            );
                        } else {
                            providerRoute = @"existing";
                            existingTargetHandle = self.sceneHandle;
                            existingTargetScene = returnedScene;
                            existingTargetIdentifier = returnedIdentifier;
                            existingTargetCount = 1;
                            MFApplicationLifecycleRecord *record =
                                [[MFApplicationLifecycleRecord alloc]
                                    initWithBundleIdentifier:
                                        self.activeRequest.bundleIdentifier];
                            record.sceneIdentifier = returnedIdentifier;
                            record.application = self.application;
                            record.mainDisplaySceneManager =
                                self.mainDisplaySceneManager;
                            record.displayIdentity = self.displayIdentity;
                            record.sceneEntity = self.sceneEntity;
                            record.sceneHandle = self.sceneHandle;
                            [self.lifecycleStore setRecord:record];
                            self.sceneAcquisitionMode =
                                @"provider-arbitrated-existing-owner";
                        }
                    }
                    if (error == nil) {
                        [self appendEvent:
                            @"post-initializer-owner-arbitrated"
                                  details:@{
                            @"providerRoute": providerRoute,
                            @"sceneAcquisitionMode":
                                self.sceneAcquisitionMode ?: @"",
                            @"sceneIdentifier": returnedIdentifier,
                            @"handleToken": MFSceneSessionRuntimeObjectToken(
                                self.sceneHandle),
                            @"sceneToken": MFSceneSessionRuntimeObjectToken(
                                returnedScene),
                            @"callsSceneEntityInitializer":
                                @(sceneEntityInitializerCalled),
                            @"callsFrontBoardSceneFactory": @NO,
                            @"createsSecondScene": @NO
                        }];
                    }
                }
            }
        }
    } @catch (NSException *exception) {
        error = MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorEntityInitializationFailed,
            @"The verified system-owner acquisition chain raised an Objective-C exception.",
            @{
                @"exceptionName": exception.name ?: @"",
                @"exceptionReason": exception.reason ?: @""
            }
        );
    }

    if (error != nil) {
        [self appendEvent:@"owner-chain-failed" details:@{
            @"errorDescription": error.localizedDescription ?: @""
        }];
        [self finishWithSession:nil error:error];
        return;
    }

    if (existingTargetScene != nil) {
        if (self.nativeColdOrientationEnabled) {
            [self finishWithSession:nil error:MFSceneSessionError(
                MFSceneSessionProviderErrorTargetSceneMismatch,
                @"A Scene appeared before the native cold launch could be issued.")];
            return;
        }
        self.sceneHandle = existingTargetHandle;
        self.displayIdentity = MFSceneSessionRuntimeExactObjectGetter(
            self.mainDisplaySceneManager,
            @"displayIdentity",
            @"@16@0:8"
        );
        MFApplicationLifecycleRecord *record =
            [self.lifecycleStore recordForBundleIdentifier:
                self.activeRequest.bundleIdentifier];
        id leasedHandle = MFSceneSessionRuntimeExactObjectGetter(
            record.sceneEntity, @"sceneHandle", @"@16@0:8"
        );
        BOOL leaseComplete = record != nil &&
            [record.sceneIdentifier isEqualToString:existingTargetIdentifier] &&
            record.application == self.application &&
            record.mainDisplaySceneManager == self.mainDisplaySceneManager &&
            record.sceneHandle == existingTargetHandle &&
            leasedHandle == existingTargetHandle;
        NSDictionary<NSString *, id> *readiness =
            MFSceneSessionPresentationReadiness(existingTargetScene);
        if (!leaseComplete) {
            NSError *reconciliationError = nil;
            BOOL ownerReconciled =
                [self reconcileOwnerRecordForExistingScene:
                    existingTargetScene
                                             existingHandle:
                    existingTargetHandle
                                             sceneIdentifier:
                    existingTargetIdentifier
                                                       error:
                    &reconciliationError];
            self.sceneAcquisitionMode = ownerReconciled ?
                ([readiness[@"presenterReady"] boolValue]
                    ? @"adopt-existing-foreground-owner-reconciled"
                    : @"hot-reuse-owner-reconciled") :
                ([readiness[@"presenterReady"] boolValue]
                    ? @"adopt-existing-foreground"
                    : @"existing-background-owner-record-missing");
            [self appendEvent:@"system-existing-scene-selected" details:@{
                @"sceneAcquisitionMode": self.sceneAcquisitionMode,
                @"sceneIdentifier": existingTargetIdentifier ?: @"",
                @"sceneToken": MFSceneSessionRuntimeObjectToken(
                    existingTargetScene
                ),
                @"handleToken": MFSceneSessionRuntimeObjectToken(
                    existingTargetHandle
                ),
                @"readiness": readiness,
                @"retainedOwnerLeaseAvailable": @(ownerReconciled),
                @"ownerReconciliationError":
                    reconciliationError.localizedDescription ?: @"",
                @"requiresSettingsScene": @NO,
                @"attemptsExactOwnerReconciliation": @YES,
                @"callsProcessLaunch": @NO,
                @"callsOwnerDefinitionTransaction": @(ownerReconciled)
            }];
            if (ownerReconciled &&
                ![readiness[@"presenterReady"] boolValue]) {
                [self beginHotReuseExistingProcessResumeForScene:
                    existingTargetScene token:token];
            } else if ([readiness[@"presenterReady"] boolValue]) {
                [self finishReadyScene:existingTargetScene token:token];
            } else {
                self.sceneEntity = nil;
                [self beginSystemExistingSceneResume:existingTargetScene
                                               token:token];
            }
            return;
        }
        self.sceneEntity = record.sceneEntity;
        self.displayIdentity = record.displayIdentity;
        self.sceneAcquisitionMode = @"hot-reuse-owner-lease";
        [self appendEvent:@"hot-owner-scene-selected" details:@{
            @"sceneAcquisitionMode": self.sceneAcquisitionMode ?: @"",
            @"sceneIdentifier": existingTargetIdentifier ?: @"",
            @"sceneClass": MFSceneSessionRuntimeClassName(existingTargetScene),
            @"sceneToken": MFSceneSessionRuntimeObjectToken(existingTargetScene),
            @"handleClass": MFSceneSessionRuntimeClassName(existingTargetHandle),
            @"handleToken": MFSceneSessionRuntimeObjectToken(existingTargetHandle),
            @"callsEntityInitializer": @NO,
            @"callsProcessLaunch": @NO,
            @"callsUpdateSceneTransaction": @YES,
            @"ownerLeaseEntityToken": MFSceneSessionRuntimeObjectToken(
                self.sceneEntity
            ),
            @"ownerLeasePolicy": @"same-provider-cold-entity-and-handle",
            @"updateSceneTransactionPolicy":
                @"same-owner-definition-and-parameters"
        }];
        [self beginHotReuseExistingProcessResumeForScene:
            existingTargetScene token:token];
        return;
    }

    [self appendEvent:@"owner-chain-created" details:@{
        @"sceneAcquisitionMode": self.sceneAcquisitionMode ?: @"",
        @"applicationClass": MFSceneSessionRuntimeClassName(self.application),
        @"applicationToken": MFSceneSessionRuntimeObjectToken(self.application),
        @"generatingNewPrimarySceneIfRequired": @NO,
        @"sceneHandleProviderClass":
            MFSceneSessionRuntimeClassName(self.mainDisplaySceneManager),
        @"sceneHandleProviderToken":
            MFSceneSessionRuntimeObjectToken(self.mainDisplaySceneManager),
        @"displayIdentityClass": MFSceneSessionRuntimeClassName(self.displayIdentity),
        @"displayIdentityToken": MFSceneSessionRuntimeObjectToken(self.displayIdentity),
        @"entityClass": MFSceneSessionRuntimeClassName(self.sceneEntity),
        @"entityToken": MFSceneSessionRuntimeObjectToken(self.sceneEntity),
        @"handleClass": MFSceneSessionRuntimeClassName(self.sceneHandle),
        @"handleToken": MFSceneSessionRuntimeObjectToken(self.sceneHandle),
        @"callsSceneEntityInitializer": @(sceneEntityInitializerCalled),
        @"callsFrontBoardSceneFactory": @NO,
        @"createsSecondScene": @NO
    }];
    [self beginVerifiedLaunchChainWithToken:token];
}

- (void)beginVerifiedLaunchChainWithToken:(NSString *)token {
    if (![self.activeToken isEqualToString:token]) {
        return;
    }

    NSError *error = nil;
    NSDictionary<NSString *, id> *sceneInputDetails = nil;
    @try {
        Class workspaceClass = NSClassFromString(@"SBMainWorkspace");
        self.workspace = MFSceneSessionRuntimeExactClassObjectGetter(
            workspaceClass, @"sharedInstanceIfExists", @"@16@0:8"
        );
        self.screen = MFSceneSessionRuntimeExactClassObjectGetter(
            UIScreen.class, @"mainScreen", @"@16@0:8"
        );
        self.displayConfiguration = MFSceneSessionRuntimeExactObjectGetter(
            self.screen, @"displayConfiguration", @"@16@0:8"
        );
        if (self.workspace == nil || self.screen == nil ||
            self.displayConfiguration == nil ||
            !MFSceneSessionRuntimeHasExactMethod(
                [self.workspace class], NO,
                @"createRequestWithOptions:displayConfiguration:",
                @"@32@0:8Q16@24")) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorWorkspaceRequestUnavailable,
                @"The verified main-workspace request factory is unavailable."
            );
        }
        if (error == nil) {
            id (*createRequest)(id, SEL, unsigned long long, id) =
                (void *)objc_msgSend;
            self.workspaceRequest = createRequest(
                self.workspace,
                NSSelectorFromString(
                    @"createRequestWithOptions:displayConfiguration:"
                ),
                0,
                self.displayConfiguration
            );
            self.applicationContext = MFSceneSessionRuntimeExactObjectGetter(
                self.workspaceRequest, @"applicationContext", @"@16@0:8"
            );
            id requestDisplayIdentity = MFSceneSessionRuntimeExactObjectGetter(
                self.workspaceRequest, @"displayIdentity", @"@16@0:8"
            );
            Class contextClass = NSClassFromString(
                @"SBWorkspaceApplicationSceneTransitionContext"
            );
            if (self.workspaceRequest == nil ||
                self.applicationContext == nil || contextClass == Nil ||
                ![self.applicationContext isKindOfClass:contextClass] ||
                requestDisplayIdentity != self.displayIdentity) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorWorkspaceRequestUnavailable,
                    @"The workspace request did not retain the verified application context and display identity.",
                    @{
                        @"requestClass":
                            MFSceneSessionRuntimeClassName(self.workspaceRequest),
                        @"applicationContextClass":
                            MFSceneSessionRuntimeClassName(self.applicationContext),
                        @"displayIdentityMatches": @(
                            requestDisplayIdentity == self.displayIdentity
                        )
                    }
                );
            }
        }
        if (error == nil) {
            [[MFSceneLaunchLayoutContextProbe sharedProbe]
                observeProviderWorkspaceRequest:self.workspaceRequest
                              applicationContext:self.applicationContext
                                     sceneEntity:self.sceneEntity
                                bundleIdentifier:
                                    self.activeRequest.bundleIdentifier
                                           stage:@"cold-generic-request"];
        }

        Class handleClass = [self.sceneHandle class];
        NSString *applicationContextHelper =
            @"_createApplicationSceneTransitionContextFromContext:entity:";
        NSString *parametersHelper =
            @"_createParametersFromTransitionContext:entity:";
        NSString *processContextHelper =
            @"_createProcessExecutionContextFromContext:entity:";
        if (error == nil &&
            (!MFSceneSessionRuntimeHasExactMethod(
                handleClass, NO, applicationContextHelper, @"@32@0:8@16@24") ||
             !MFSceneSessionRuntimeHasExactMethod(
                handleClass, NO, parametersHelper, @"@32@0:8@16@24") ||
             !MFSceneSessionRuntimeHasExactMethod(
                handleClass, NO, processContextHelper, @"@32@0:8@16@24"))) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorTransitionContextUnavailable,
                @"The verified Scene handle helper ABI is unavailable."
            );
        }
        if (error == nil) {
            id (*sendTwoObjects)(id, SEL, id, id) = (void *)objc_msgSend;
            self.applicationSceneTransitionContext = sendTwoObjects(
                self.sceneHandle,
                NSSelectorFromString(applicationContextHelper),
                self.applicationContext,
                self.sceneEntity
            );
            id actions = MFSceneSessionRuntimeObjectGetter(
                self.applicationSceneTransitionContext, @"actions"
            );
            self.transitionParameters = sendTwoObjects(
                self.sceneHandle,
                NSSelectorFromString(parametersHelper),
                self.applicationContext,
                self.sceneEntity
            );
            self.processExecutionContext = sendTwoObjects(
                self.sceneHandle,
                NSSelectorFromString(processContextHelper),
                self.applicationContext,
                self.sceneEntity
            );
            id scene = MFSceneSessionRuntimeExactObjectGetter(
                self.sceneHandle, @"sceneIfExists", @"@16@0:8"
            );
            if (self.applicationSceneTransitionContext == nil ||
                actions != nil || self.transitionParameters == nil ||
                self.processExecutionContext == nil || scene != nil) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorTransitionContextUnavailable,
                    @"The prelaunch transition helpers did not produce the verified cold-state objects.",
                    @{
                        @"transitionContextClass": MFSceneSessionRuntimeClassName(
                            self.applicationSceneTransitionContext),
                        @"actionsClass": MFSceneSessionRuntimeClassName(actions),
                        @"parametersClass": MFSceneSessionRuntimeClassName(
                            self.transitionParameters),
                        @"processContextClass": MFSceneSessionRuntimeClassName(
                            self.processExecutionContext),
                        @"sceneClass": MFSceneSessionRuntimeClassName(scene)
                    }
                );
            }
        }

        Class processIdentityClass = NSClassFromString(@"RBSProcessIdentity");
        if (error == nil && !MFSceneSessionRuntimeHasExactMethod(
                processIdentityClass,
                YES,
                @"identityForEmbeddedApplicationIdentifier:",
                @"@24@0:8@16")) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorProcessIdentityUnavailable,
                @"The embedded application process identity factory is unavailable."
            );
        }
        if (error == nil) {
            id (*sendObject)(id, SEL, id) = (void *)objc_msgSend;
            self.processIdentity = sendObject(
                processIdentityClass,
                NSSelectorFromString(
                    @"identityForEmbeddedApplicationIdentifier:"
                ),
                self.activeRequest.bundleIdentifier
            );
            if (self.processIdentity == nil ||
                ![self.processIdentity isKindOfClass:processIdentityClass]) {
                error = MFSceneSessionError(
                    MFSceneSessionProviderErrorProcessIdentityUnavailable,
                    @"The App process identity factory returned an unexpected object."
                );
            }
        }

        Class processManagerClass = NSClassFromString(@"FBProcessManager");
        if (error == nil &&
            (!MFSceneSessionRuntimeHasExactMethod(
                processManagerClass, YES, @"sharedInstanceIfExists",
                @"@16@0:8") ||
             !MFSceneSessionRuntimeHasExactMethod(
                processManagerClass, YES, @"sharedInstance", @"@16@0:8") ||
             !MFSceneSessionRuntimeHasExactMethod(
                processManagerClass, NO, @"processForIdentity:",
                @"@24@0:8@16"))) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorProcessLaunchFailed,
                @"The verified FrontBoard process manager ABI is unavailable."
            );
        }
        if (error == nil) {
            id processManagerIfExists = MFSceneSessionRuntimeExactClassObjectGetter(
                processManagerClass,
                @"sharedInstanceIfExists",
                @"@16@0:8"
            );
            self.processManager = MFSceneSessionRuntimeExactClassObjectGetter(
                processManagerClass, @"sharedInstance", @"@16@0:8"
            );
            id (*processForIdentity)(id, SEL, id) = (void *)objc_msgSend;
            id existingProcess = processForIdentity(
                self.processManager,
                NSSelectorFromString(@"processForIdentity:"),
                self.processIdentity
            );
            // 1.0.2-004: the process manager may still hold a process object
            // for an App that has exited (20A380, device 2026-10-21 13:54:
            // WeChat absent from launchd's list, processForIdentity: non-nil).
            // A verified cold open needs no *running* process; a stale record
            // is launched over by the launch transaction. An unreadable state
            // still refuses.
            BOOL existingProcessRunning = NO;
            BOOL existingProcessRunningReadable = existingProcess != nil &&
                MFSceneSessionBoolGetter(existingProcess, @"isRunning", &existingProcessRunning);
            if (processManagerIfExists == nil ||
                self.processManager != processManagerIfExists ||
                (existingProcess != nil && (!existingProcessRunningReadable || existingProcessRunning))) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorProcessLaunchFailed,
                    @"The process manager did not satisfy the verified cold App gate.",
                    @{
                        @"singletonMatches": @(
                            self.processManager == processManagerIfExists
                        ),
                        @"existingProcessClass":
                            MFSceneSessionRuntimeClassName(existingProcess),
                        @"existingProcessToken":
                            MFSceneSessionRuntimeObjectToken(existingProcess),
                        @"existingProcessRunningReadable": @(existingProcessRunningReadable),
                        @"existingProcessRunning": @(existingProcessRunning)
                    }
                );
            } else if (existingProcess != nil) {
                [self appendEvent:@"cold-process-gate-stale-record" details:@{
                    @"existingProcessClass": MFSceneSessionRuntimeClassName(existingProcess),
                    @"existingProcessToken": MFSceneSessionRuntimeObjectToken(existingProcess),
                    @"existingProcessRunning": @NO,
                    @"policy": @"stale-record-launched-over"
                }];
            }
        }

        id sceneDefinition = nil;
        id sceneParameters = nil;
        if (error == nil && !MFSceneSessionBuildSceneInputs(
                self.sceneHandle,
                self.transitionParameters,
                self.processIdentity,
                self.targetOrientationPolicy,
                nil,
                self.nativeColdOrientationEnabled,
                &sceneDefinition,
                &sceneParameters,
                &sceneInputDetails,
                &error)) {
            if (error == nil) {
                error = MFSceneSessionError(
                    MFSceneSessionProviderErrorSceneTransactionFailed,
                    @"The verified Scene inputs could not be built."
                );
            }
        }
        if (error == nil) {
            self.sceneDefinition = sceneDefinition;
            self.sceneParameters = sceneParameters;
        }
        if (error == nil && self.nativeColdOrientationEnabled) {
            NSString *clientHelper = @"_createApplicationSceneClientSettingsFromContext:entity:initialSceneSettings:";
            id seededSettings = MFSceneSessionRuntimeObjectGetter(self.sceneParameters, @"settings");
            if (!MFSceneSessionRuntimeHasExactMethod([self.sceneHandle class], NO, clientHelper, @"@40@0:8@16@24@32") ||
                !MFSceneSessionRuntimeHasExactMethod([self.sceneParameters class], NO, @"setClientSettings:", @"v24@0:8@16")) {
                error = MFSceneSessionError(MFSceneSessionProviderErrorSceneTransactionFailed,
                    @"The initial client-settings derivation ABI is unavailable.");
            } else {
                id initialClient = ((id (*)(id, SEL, id, id, id))objc_msgSend)(self.sceneHandle,
                    NSSelectorFromString(clientHelper), self.applicationContext, self.sceneEntity, seededSettings);
                if (initialClient == nil) {
                    error = MFSceneSessionError(MFSceneSessionProviderErrorSceneTransactionFailed,
                        @"The native handle did not derive initial client settings.");
                } else {
                    ((void (*)(id, SEL, id))objc_msgSend)(self.sceneParameters,
                        NSSelectorFromString(@"setClientSettings:"), initialClient);
                }
            }
            NSLog(@"[MeiFlow] small-window cold-native stage=parameters-ready-v290 bundle=%@ seed=%@ clientDerived=%d workspaceActivation=0 sceneCreated=0",
                  self.activeRequest.bundleIdentifier, sceneInputDetails[@"nativeColdOrientationSeed"] ?: @{}, error == nil);
        }


        // FBUpdateSceneTransaction creates the owner-bound Scene after the
        // process launch. A pre-process scene-factory call has no useful result
        // for a remote application and must not be treated as a nil-success gate.
        Class launchClass = NSClassFromString(
            @"FBApplicationProcessLaunchTransaction"
        );
        if (error == nil &&
            (!MFSceneSessionRuntimeHasExactMethod(
                launchClass, NO,
                @"initWithProcessIdentity:executionContextProvider:",
                @"@32@0:8@16@?24") ||
             !MFSceneSessionRuntimeHasExactMethod(
                launchClass, NO, @"setCompletionBlock:", @"v24@0:8@?16") ||
             !MFSceneSessionRuntimeHasExactMethod(
                launchClass, NO, @"begin", @"v16@0:8"))) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorProcessLaunchFailed,
                @"The verified process launch transaction ABI is unavailable."
            );
        }
        if (error == nil) {
            id suppliedContext = self.processExecutionContext;
            Class contextClass = NSClassFromString(@"FBProcessExecutionContext");
            if (contextClass == Nil || ![suppliedContext isKindOfClass:contextClass]) {
                [self finishWithSession:nil error:MFSceneSessionError(
                    MFSceneSessionProviderErrorProcessLaunchFailed,
                    @"The native execution context is unavailable before process launch.")];
                return;
            }
            self.providerReturnedExecutionContext = suppliedContext;
            // The native launch transaction copies this context and launches the
            // process itself. Never issue a second launch from this callback or
            // read an object result from launchProcessWithContext:'s void ABI.
            // An already issued transaction retains its valid context even if
            // the higher-level request is cancelled before Scene creation.
            id (^executionContextProvider)(void) = [^id{
                return suppliedContext;
            } copy];
            id (*initializeLaunch)(id, SEL, id, id) = (void *)objc_msgSend;
            self.launchTransaction = initializeLaunch(
                [launchClass alloc],
                NSSelectorFromString(
                    @"initWithProcessIdentity:executionContextProvider:"
                ),
                self.processIdentity,
                executionContextProvider
            );
            if (self.launchTransaction == nil ||
                ![self.launchTransaction isKindOfClass:launchClass]) {
                error = MFSceneSessionError(
                    MFSceneSessionProviderErrorProcessLaunchFailed,
                    @"The process launch transaction initializer returned an unexpected object."
                );
            }
        }
    } @catch (NSException *exception) {
        error = MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorSceneTransactionFailed,
            @"The verified workspace/process owner chain raised an exception.",
            @{
                @"exceptionName": exception.name ?: @"",
                @"exceptionReason": exception.reason ?: @""
            }
        );
    }

    if (error != nil) {
        [self appendEvent:@"verified-owner-launch-chain-failed" details:@{
            @"errorDescription": error.localizedDescription ?: @"",
            // 1.0.2-002: the named read-back checks travel with the event.
            @"failureContext": error.userInfo[MFSceneSessionFailureContextErrorKey] ?: @{}
        }];
        [self finishWithSession:nil error:error];
        return;
    }

    [self appendEvent:@"verified-owner-launch-chain-ready" details:@{
        @"sceneInputs": sceneInputDetails ?: @{},
        @"launchTransactionClass":
            MFSceneSessionRuntimeClassName(self.launchTransaction)
    }];
    __weak typeof(self) weakSelf = self;
    void (^launchCompletion)(void) = [^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || ![self.activeToken isEqualToString:token]) {
            return;
        }
        if (self.launchCompletionReceived) {
            [self finishWithSession:nil error:MFSceneSessionError(
                MFSceneSessionProviderErrorProcessLaunchFailed,
                @"The process launch transaction completion ran more than once."
            )];
            return;
        }
        self.launchCompletionReceived = YES;
        if (self.nativeColdCancelled) {
            [self finishWithSession:nil error:MFSceneSessionError(
                MFSceneSessionProviderErrorUnsupportedRequest, @"Cold process launch was cancelled before Scene creation.")];
            return;
        }
        if (self.providerReturnedExecutionContext == nil) {
            [self finishWithSession:nil error:MFSceneSessionError(
                MFSceneSessionProviderErrorProcessLaunchFailed,
                @"The process launch completed without its supplied execution context."
            )];
            return;
        }
        BOOL failedLaunch = NO;
        BOOL exited = NO;
        id launchedProcess = MFSceneSessionRuntimeObjectGetter(self.launchTransaction, @"process");
        BOOL running = NO;
        if (!MFSceneSessionBoolGetter(self.launchTransaction, @"failedLaunch", &failedLaunch) ||
            !MFSceneSessionBoolGetter(self.launchTransaction, @"exited", &exited) ||
            failedLaunch || exited || launchedProcess == nil ||
            !MFSceneSessionBoolGetter(launchedProcess, @"isRunning", &running) || !running) {
            [self finishWithSession:nil error:MFSceneSessionError(
                MFSceneSessionProviderErrorProcessLaunchFailed,
                @"The native process launch did not produce a running application.")];
            return;
        }
        [self appendEvent:@"process-launch-completed" details:@{
            @"processClass": MFSceneSessionRuntimeClassName(launchedProcess),
            @"processToken": MFSceneSessionRuntimeObjectToken(launchedProcess),
            @"manualProcessLaunchUsed": @NO
        }];
        if (self.nativeColdOrientationEnabled) self.nativeColdProcess = launchedProcess;
        [self beginUpdateSceneTransactionWithToken:token];
    } copy];
    if (![self.activeToken isEqualToString:token]) return;
    if (self.nativeColdCancelled) {
        [self finishWithSession:nil error:MFSceneSessionError(
            MFSceneSessionProviderErrorUnsupportedRequest, @"Cold launch cancelled before process issuance.")];
        return;
    }
    @try {
        id launchTransaction = self.launchTransaction;
        if (self.nativeColdOrientationEnabled && self.startupPresentationHandler != nil) {
            UIView *startupView = [self nativeStartupViewBeforeProcessLaunch];
            BOOL staged = startupView != nil && self.startupPresentationHandler(startupView);
            [self appendEvent:@"native-startup-view-staged" details:@{
                @"available": @(startupView != nil), @"staged": @(staged),
                @"beforeProcessLaunch": @YES, @"localRasterization": @NO
            }];
            NSLog(@"[MeiFlow] native-startup stage=prelaunch-staged bundle=%@ available=%d staged=%d processIssued=0",
                  self.activeRequest.bundleIdentifier, startupView != nil, staged);
            if (![self.activeToken isEqualToString:token] || self.nativeColdCancelled) return;
        }
        void (*setCompletion)(id, SEL, id) = (void *)objc_msgSend;
        setCompletion(
            launchTransaction,
            NSSelectorFromString(@"setCompletionBlock:"),
            launchCompletion
        );
        void (*begin)(id, SEL) = (void *)objc_msgSend;
        self.processLaunchIssued = YES;
        begin(launchTransaction, NSSelectorFromString(@"begin"));
        if ([self.activeToken isEqualToString:token]) {
            [self appendEvent:@"process-launch-transaction-began" details:@{}];
        }
    } @catch (NSException *exception) {
        if ([self.activeToken isEqualToString:token]) {
            [self finishWithSession:nil error:MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorProcessLaunchFailed,
                @"The public process launch transaction begin raised an exception.",
                @{
                    @"exceptionName": exception.name ?: @"",
                    @"exceptionReason": exception.reason ?: @""
                }
            )];
        }
    }
}

- (BOOL)reconcileOwnerRecordForExistingScene:(id)scene
                               existingHandle:(id)existingHandle
                               sceneIdentifier:(NSString *)sceneIdentifier
                                         error:(NSError **)error {
    Class entityClass = NSClassFromString(@"SBDeviceApplicationSceneEntity");
    NSString *initializerName =
        @"initWithApplication:generatingNewPrimarySceneIfRequired:sceneHandleProvider:displayIdentity:";
    BOOL contractsComplete = scene != nil && existingHandle != nil &&
        sceneIdentifier.length > 0 && self.application != nil &&
        self.mainDisplaySceneManager != nil && self.displayIdentity != nil &&
        [self.displayIdentity isKindOfClass:
            NSClassFromString(@"FBSDisplayIdentity")] &&
        MFSceneSessionRuntimeHasExactMethod(
            entityClass, NO, initializerName, @"@44@0:8@16B24@28@36"
        );
    if (!contractsComplete) {
        if (error != NULL) {
            *error = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorOwnerContractUnavailable,
                @"The existing Scene owner-reconciliation ABI was incomplete.",
                @{
                    @"entityInitializerTypes": MFSceneSessionRuntimeMethodTypes(
                        entityClass, NO, initializerName
                    ),
                    @"displayIdentityClass":
                        MFSceneSessionRuntimeClassName(self.displayIdentity)
                }
            );
        }
        [self appendEvent:@"existing-owner-reconciliation-unavailable"
                   details:@{
            @"callsEntityInitializer": @NO,
            @"callsSceneFactory": @NO,
            @"callsProcessLaunch": @NO,
            @"callsDirectSceneActivation": @NO
        }];
        return NO;
    }

    id reconciledEntity = nil;
    id reconciledHandle = nil;
    id reconciledScene = nil;
    id reconciledIdentifier = nil;
    NSException *caughtException = nil;
    @try {
        id (*sendInitializer)(id, SEL, id, BOOL, id, id) =
            (void *)objc_msgSend;
        reconciledEntity = sendInitializer(
            [entityClass alloc],
            NSSelectorFromString(initializerName),
            self.application,
            NO,
            self.mainDisplaySceneManager,
            self.displayIdentity
        );
        reconciledHandle = MFSceneSessionRuntimeExactObjectGetter(
            reconciledEntity, @"sceneHandle", @"@16@0:8"
        );
        reconciledScene = MFSceneSessionRuntimeExactObjectGetter(
            reconciledHandle, @"sceneIfExists", @"@16@0:8"
        );
        reconciledIdentifier = MFSceneSessionRuntimeExactObjectGetter(
            reconciledHandle, @"sceneIdentifier", @"@16@0:8"
        );
    } @catch (NSException *exception) {
        caughtException = exception;
    }

    BOOL entityClassMatches = reconciledEntity != nil &&
        [reconciledEntity isKindOfClass:entityClass];
    BOOL exactOwnerIdentity = caughtException == nil &&
        entityClassMatches && reconciledHandle == existingHandle &&
        reconciledScene == scene &&
        [reconciledIdentifier isKindOfClass:NSString.class] &&
        [reconciledIdentifier isEqualToString:sceneIdentifier];
    [self appendEvent:@"existing-owner-reconciliation-observed"
               details:@{
        @"callsEntityInitializer": @YES,
        @"generatingNewPrimarySceneIfRequired": @NO,
        @"callsSceneFactory": @NO,
        @"callsProcessLaunch": @NO,
        @"callsSceneTransaction": @NO,
        @"callsDirectSceneActivation": @NO,
        @"entityClass": MFSceneSessionRuntimeClassName(reconciledEntity),
        @"entityToken": MFSceneSessionRuntimeObjectToken(reconciledEntity),
        @"existingHandleToken": MFSceneSessionRuntimeObjectToken(existingHandle),
        @"reconciledHandleToken": MFSceneSessionRuntimeObjectToken(reconciledHandle),
        @"handleIdentityMatches": @(reconciledHandle == existingHandle),
        @"sceneIdentityMatches": @(reconciledScene == scene),
        @"identifierMatches": @(
            [reconciledIdentifier isKindOfClass:NSString.class] &&
            [reconciledIdentifier isEqualToString:sceneIdentifier]
        ),
        @"exceptionName": caughtException.name ?: @"",
        @"exceptionReason": caughtException.reason ?: @""
    }];
    if (!exactOwnerIdentity) {
        if (error != NULL) {
            *error = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorOwnerContractUnavailable,
                @"The reconstructed owner did not preserve the exact existing Scene handle.",
                @{
                    @"entityClass": MFSceneSessionRuntimeClassName(reconciledEntity),
                    @"handleIdentityMatches": @(
                        reconciledHandle == existingHandle
                    ),
                    @"sceneIdentityMatches": @(reconciledScene == scene),
                    @"sceneIdentifier": sceneIdentifier,
                    @"reconciledIdentifier":
                        [reconciledIdentifier isKindOfClass:NSString.class] ?
                            reconciledIdentifier : @"",
                    @"exceptionName": caughtException.name ?: @"",
                    @"exceptionReason": caughtException.reason ?: @""
                }
            );
        }
        return NO;
    }

    self.sceneEntity = reconciledEntity;
    self.sceneHandle = reconciledHandle;
    MFApplicationLifecycleRecord *record =
        [[MFApplicationLifecycleRecord alloc]
            initWithBundleIdentifier:self.activeRequest.bundleIdentifier];
    record.sceneIdentifier = sceneIdentifier;
    record.application = self.application;
    record.mainDisplaySceneManager = self.mainDisplaySceneManager;
    record.displayIdentity = self.displayIdentity;
    record.sceneEntity = reconciledEntity;
    record.sceneHandle = reconciledHandle;
    [self.lifecycleStore setRecord:record];
    [self appendEvent:@"existing-owner-reconciliation-accepted"
               details:@{
        @"sceneIdentifier": sceneIdentifier,
        @"entityToken": MFSceneSessionRuntimeObjectToken(reconciledEntity),
        @"handleToken": MFSceneSessionRuntimeObjectToken(reconciledHandle),
        @"sameExistingScene": @YES,
        @"lifecycleRecordCapacity": @(self.lifecycleStore.capacity)
    }];
    return YES;
}

- (void)beginSystemExistingSceneResume:(id)scene
                                 token:(NSString *)token {
    if (![self.activeToken isEqualToString:token] || scene == nil) {
        return;
    }
    NSDictionary<NSString *, id> *readiness =
        MFSceneSessionPresentationReadiness(scene);
    id handleScene = MFSceneSessionRuntimeExactObjectGetter(
        self.sceneHandle, @"sceneIfExists", @"@16@0:8"
    );
    [self appendEvent:@"existing-background-owner-contract-required"
               details:@{
        @"readiness": readiness,
        @"sceneToken": MFSceneSessionRuntimeObjectToken(scene),
        @"handleToken": MFSceneSessionRuntimeObjectToken(self.sceneHandle),
        @"sameSceneFromHandle": @(handleScene == scene),
        @"lifecycleStore": [self.lifecycleStore diagnosticSnapshot],
        @"callsSystemWorkspaceOpen": @NO,
        @"callsDirectSceneActivation": @NO,
        @"callsEntityInitializer": @NO,
        @"callsOwnerDefinitionTransaction": @NO
    }];
    [self finishWithSession:nil error:MFSceneSessionErrorWithContext(
        MFSceneSessionProviderErrorOwnerContractUnavailable,
        @"The existing background App Scene has no retained per-bundle Owner record; a verified SpringBoard Owner transition is required.",
        @{
            @"bundleIdentifier": self.activeRequest.bundleIdentifier ?: @"",
            @"sceneToken": MFSceneSessionRuntimeObjectToken(scene),
            @"handleToken": MFSceneSessionRuntimeObjectToken(self.sceneHandle),
            @"sameSceneFromHandle": @(handleScene == scene),
            @"readiness": readiness,
            @"legacyWorkspaceOpenFallbackRemoved": @YES
        }
    )];
}

- (void)beginHotReuseExistingProcessResumeForScene:(id)scene
                                             token:(NSString *)token {
    if (![self.activeToken isEqualToString:token] || scene == nil) {
        return;
    }

    NSError *error = nil;
    id existingProcess = nil;
    id sceneClientProcess = nil;
    @try {
        Class processIdentityClass = NSClassFromString(@"RBSProcessIdentity");
        if (error == nil && !MFSceneSessionRuntimeHasExactMethod(
                processIdentityClass,
                YES,
                @"identityForEmbeddedApplicationIdentifier:",
                @"@24@0:8@16")) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorProcessIdentityUnavailable,
                @"The hot-reuse process identity factory contract is unavailable."
            );
        }
        if (error == nil) {
            id (*sendObject)(id, SEL, id) = (void *)objc_msgSend;
            self.processIdentity = sendObject(
                processIdentityClass,
                NSSelectorFromString(
                    @"identityForEmbeddedApplicationIdentifier:"
                ),
                self.activeRequest.bundleIdentifier
            );
            if (self.processIdentity == nil ||
                ![self.processIdentity isKindOfClass:processIdentityClass]) {
                error = MFSceneSessionError(
                    MFSceneSessionProviderErrorProcessIdentityUnavailable,
                    @"The hot-reuse App process identity factory returned an unexpected object."
                );
            }
        }

        Class processManagerClass = NSClassFromString(@"FBProcessManager");
        if (error == nil &&
            (!MFSceneSessionRuntimeHasExactMethod(
                processManagerClass, YES, @"sharedInstanceIfExists",
                @"@16@0:8") ||
             !MFSceneSessionRuntimeHasExactMethod(
                processManagerClass, YES, @"sharedInstance", @"@16@0:8") ||
             !MFSceneSessionRuntimeHasExactMethod(
                processManagerClass, NO, @"processForIdentity:",
                @"@24@0:8@16"))) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorProcessLaunchFailed,
                @"The hot-reuse FrontBoard process manager ABI is unavailable."
            );
        }
        if (error == nil) {
            id processManagerIfExists = MFSceneSessionRuntimeExactClassObjectGetter(
                processManagerClass,
                @"sharedInstanceIfExists",
                @"@16@0:8"
            );
            self.processManager = MFSceneSessionRuntimeExactClassObjectGetter(
                processManagerClass, @"sharedInstance", @"@16@0:8"
            );
            id (*processForIdentity)(id, SEL, id) = (void *)objc_msgSend;
            existingProcess = processForIdentity(
                self.processManager,
                NSSelectorFromString(@"processForIdentity:"),
                self.processIdentity
            );
            sceneClientProcess = MFSceneSessionRuntimeObjectGetter(
                scene, @"clientProcess"
            );
            BOOL processRunning = NO;
            BOOL processComplete = processManagerIfExists != nil &&
                self.processManager == processManagerIfExists &&
                existingProcess != nil &&
                existingProcess == sceneClientProcess &&
                MFSceneSessionBoolGetter(
                    existingProcess, @"isRunning", &processRunning
                ) && processRunning;
            if (!processComplete) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorProcessLaunchFailed,
                    @"The existing App process did not match the retained Scene owner chain.",
                    @{
                        @"singletonMatches": @(
                            self.processManager == processManagerIfExists
                        ),
                        @"existingProcessClass": MFSceneSessionRuntimeClassName(
                            existingProcess
                        ),
                        @"existingProcessToken": MFSceneSessionRuntimeObjectToken(
                            existingProcess
                        ),
                        @"sceneClientProcessToken":
                            MFSceneSessionRuntimeObjectToken(sceneClientProcess),
                        @"processRunning": @(processRunning)
                    }
                );
            }
        }

    } @catch (NSException *exception) {
        error = MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorProcessLaunchFailed,
            @"The retained-owner existing-process validation raised an exception.",
            @{
                @"exceptionName": exception.name ?: @"",
                @"exceptionReason": exception.reason ?: @""
            }
        );
    }

    if (error != nil) {
        [self appendEvent:@"hot-owner-existing-process-failed" details:@{
            @"errorDescription": error.localizedDescription ?: @""
        }];
        [self finishWithSession:nil error:error];
        return;
    }

    [self.targetLifecycleSnapshots addObject:
        MFSceneSessionTargetLifecycleSnapshot(
            @"hot-owner-existing-process-accepted",
            scene,
            self.sceneHandle,
            self.application,
            self.startedAt
        )];
    [self appendEvent:@"hot-owner-existing-process-ready" details:@{
        @"readiness": MFSceneSessionPresentationReadiness(scene),
        @"existingProcessToken": MFSceneSessionRuntimeObjectToken(existingProcess),
        @"sceneClientProcessToken":
            MFSceneSessionRuntimeObjectToken(sceneClientProcess),
        @"ownerResumePolicy":
            @"retained-entity-handle-with-system-running-process",
        @"callsApplicationProcessLaunchTransaction": @NO,
        @"callsProcessManagerLaunch": @NO
    }];
    [self beginHotReuseOwnerDefinitionTransactionForScene:scene token:token];
}

- (void)beginHotReuseOwnerDefinitionTransactionForScene:(id)scene
                                                    token:(NSString *)token {
    if (![self.activeToken isEqualToString:token] || scene == nil) {
        return;
    }

    NSString *sceneIdentifier = MFSceneSessionRuntimeObjectGetter(
        scene, @"identifier"
    );
    NSString *requiredPrefix = [NSString stringWithFormat:
        @"sceneID:%@-", self.activeRequest.bundleIdentifier
    ];
    id resolvedScene = MFSceneSessionResolveIdentifier(sceneIdentifier);
    NSString *legacyContract = @"";
    BOOL legacy = MFSceneSessionSceneIsLegacy(scene, &legacyContract);
    BOOL identityComplete =
        [sceneIdentifier isKindOfClass:NSString.class] &&
        sceneIdentifier.length > 0 &&
        [sceneIdentifier hasPrefix:requiredPrefix] &&
        resolvedScene == scene &&
        legacy;
    if (!identityComplete) {
        [self finishWithSession:nil error:MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorTargetSceneMismatch,
            @"The hot-reuse Scene failed identity validation before its owner-definition transaction.",
            @{
                @"sceneIdentifier": sceneIdentifier ?: @"",
                @"sceneToken": MFSceneSessionRuntimeObjectToken(scene),
                @"resolvedSceneToken": MFSceneSessionRuntimeObjectToken(resolvedScene),
                @"legacy": @(legacy),
                @"legacyContract": legacyContract ?: @""
            }
        )];
        return;
    }

    NSDictionary<NSString *, id> *beforeReadiness =
        MFSceneSessionPresentationReadiness(scene);
    [self.targetLifecycleSnapshots addObject:
        MFSceneSessionTargetLifecycleSnapshot(
            @"hot-before-owner-definition-transaction",
            scene,
            self.sceneHandle,
            self.application,
            self.startedAt
        )];
    if ([beforeReadiness[@"ready"] boolValue]) {
        [self appendEvent:@"hot-scene-already-ready" details:@{
            @"readiness": beforeReadiness
        }];
        [self finishReadyScene:scene token:token];
        return;
    }
    if ([beforeReadiness[@"presenterReady"] boolValue]) {
        [self appendEvent:@"hot-scene-lifecycle-already-ready" details:@{
            @"readiness": beforeReadiness,
            @"allowsPresenterBeforeLayer": @YES
        }];
        [self finishReadyScene:scene token:token];
        return;
    }

    BOOL validBackgroundState =
        [beforeReadiness[@"foregroundReadable"] boolValue] &&
        ![beforeReadiness[@"foreground"] boolValue] &&
        [beforeReadiness[@"backgroundedReadable"] boolValue] &&
        [beforeReadiness[@"backgrounded"] boolValue] &&
        [beforeReadiness[@"processRunningReadable"] boolValue] &&
        [beforeReadiness[@"processRunning"] boolValue];
    if (!validBackgroundState) {
        [self finishWithSession:nil error:MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorSceneTransactionFailed,
            @"The existing App Scene was neither presentation-ready nor in the verified running background state.",
            @{
                @"readiness": beforeReadiness
            }
        )];
        return;
    }

    NSError *error = nil;
    NSDictionary<NSString *, id> *sceneInputDetails = nil;
    NSDictionary<NSString *, id> *transactionGeometryDetails = nil;
    @try {
        Class workspaceClass = NSClassFromString(@"SBMainWorkspace");
        self.workspace = MFSceneSessionRuntimeExactClassObjectGetter(
            workspaceClass, @"sharedInstanceIfExists", @"@16@0:8"
        );
        self.screen = MFSceneSessionRuntimeExactClassObjectGetter(
            UIScreen.class, @"mainScreen", @"@16@0:8"
        );
        self.displayConfiguration = MFSceneSessionRuntimeExactObjectGetter(
            self.screen, @"displayConfiguration", @"@16@0:8"
        );
        if (self.workspace == nil || self.screen == nil ||
            self.displayConfiguration == nil ||
            !MFSceneSessionRuntimeHasExactMethod(
                [self.workspace class], NO,
                @"createRequestWithOptions:displayConfiguration:",
                @"@32@0:8Q16@24")) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorWorkspaceRequestUnavailable,
                @"The hot-reuse main-workspace request factory is unavailable."
            );
        }
        if (error == nil) {
            id (*createRequest)(id, SEL, unsigned long long, id) =
                (void *)objc_msgSend;
            self.workspaceRequest = createRequest(
                self.workspace,
                NSSelectorFromString(
                    @"createRequestWithOptions:displayConfiguration:"
                ),
                0,
                self.displayConfiguration
            );
            self.applicationContext = MFSceneSessionRuntimeExactObjectGetter(
                self.workspaceRequest, @"applicationContext", @"@16@0:8"
            );
            id requestDisplayIdentity = MFSceneSessionRuntimeExactObjectGetter(
                self.workspaceRequest, @"displayIdentity", @"@16@0:8"
            );
            id currentManagerDisplayIdentity =
                MFSceneSessionRuntimeExactObjectGetter(
                    self.mainDisplaySceneManager,
                    @"displayIdentity",
                    @"@16@0:8"
                );
            Class contextClass = NSClassFromString(
                @"SBWorkspaceApplicationSceneTransitionContext"
            );
            BOOL workspaceContextComplete = self.workspaceRequest != nil &&
                self.applicationContext != nil && contextClass != Nil &&
                [self.applicationContext isKindOfClass:contextClass] &&
                requestDisplayIdentity == self.displayIdentity &&
                currentManagerDisplayIdentity == self.displayIdentity;
            if (!workspaceContextComplete) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorWorkspaceRequestUnavailable,
                    @"The hot-reuse workspace request did not preserve the retained owner's display context.",
                    @{
                        @"requestClass":
                            MFSceneSessionRuntimeClassName(self.workspaceRequest),
                        @"applicationContextClass":
                            MFSceneSessionRuntimeClassName(self.applicationContext),
                        @"requestDisplayIdentityMatches": @(
                            requestDisplayIdentity == self.displayIdentity
                        ),
                        @"managerDisplayIdentityMatches": @(
                            currentManagerDisplayIdentity ==
                                self.displayIdentity
                        )
                    }
                );
            }
        }
        if (error == nil) {
            [[MFSceneLaunchLayoutContextProbe sharedProbe]
                observeProviderWorkspaceRequest:self.workspaceRequest
                              applicationContext:self.applicationContext
                                     sceneEntity:self.sceneEntity
                                bundleIdentifier:
                                    self.activeRequest.bundleIdentifier
                                           stage:@"hot-generic-request"];
        }

        NSString *applicationContextHelper =
            @"_createApplicationSceneTransitionContextFromContext:entity:";
        NSString *parametersHelper =
            @"_createParametersFromTransitionContext:entity:";
        Class handleClass = [self.sceneHandle class];
        if (error == nil &&
            (!MFSceneSessionRuntimeHasExactMethod(
                handleClass, NO, applicationContextHelper,
                @"@32@0:8@16@24") ||
             !MFSceneSessionRuntimeHasExactMethod(
                handleClass, NO, parametersHelper,
                @"@32@0:8@16@24"))) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorTransitionContextUnavailable,
                @"The retained Scene handle no longer exposes the verified owner-definition helper ABI."
            );
        }
        if (error == nil) {
            id (*sendTwoObjects)(id, SEL, id, id) = (void *)objc_msgSend;
            self.applicationSceneTransitionContext = sendTwoObjects(
                self.sceneHandle,
                NSSelectorFromString(applicationContextHelper),
                self.applicationContext,
                self.sceneEntity
            );
            id actions = MFSceneSessionRuntimeObjectGetter(
                self.applicationSceneTransitionContext, @"actions"
            );
            self.transitionParameters = sendTwoObjects(
                self.sceneHandle,
                NSSelectorFromString(parametersHelper),
                self.applicationContext,
                self.sceneEntity
            );
            id handleScene = MFSceneSessionRuntimeExactObjectGetter(
                self.sceneHandle, @"sceneIfExists", @"@16@0:8"
            );
            id handleIdentifier = MFSceneSessionRuntimeExactObjectGetter(
                self.sceneHandle, @"sceneIdentifier", @"@16@0:8"
            );
            BOOL helperOutputsComplete =
                self.applicationSceneTransitionContext != nil &&
                actions == nil && self.transitionParameters != nil &&
                handleScene == scene &&
                [handleIdentifier isKindOfClass:NSString.class] &&
                [handleIdentifier isEqualToString:sceneIdentifier];
            if (!helperOutputsComplete) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorTransitionContextUnavailable,
                    @"The retained owner helpers did not reproduce the existing Scene's exact transition inputs.",
                    @{
                        @"transitionContextClass": MFSceneSessionRuntimeClassName(
                            self.applicationSceneTransitionContext
                        ),
                        @"actionsClass": MFSceneSessionRuntimeClassName(actions),
                        @"parametersClass": MFSceneSessionRuntimeClassName(
                            self.transitionParameters
                        ),
                        @"handleSceneMatches": @(handleScene == scene),
                        @"handleIdentifier":
                            [handleIdentifier isKindOfClass:NSString.class] ?
                                handleIdentifier : @"",
                        @"sceneIdentifier": sceneIdentifier
                    }
                );
            }
        }

        id sceneDefinition = nil;
        id sceneParameters = nil;
        if (error == nil && !MFSceneSessionBuildSceneInputs(
                self.sceneHandle,
                self.transitionParameters,
                self.processIdentity,
                self.targetOrientationPolicy,
                scene,
                NO,
                &sceneDefinition,
                &sceneParameters,
                &sceneInputDetails,
                &error)) {
            if (error == nil) {
                error = MFSceneSessionError(
                    MFSceneSessionProviderErrorSceneTransactionFailed,
                    @"The hot-reuse owner-definition inputs could not be built."
                );
            }
        }
        if (error == nil) {
            self.sceneDefinition = sceneDefinition;
            self.sceneParameters = sceneParameters;
        }
        if (error == nil) {
            CGRect targetFrame = CGRectFromString(
                [sceneInputDetails[@"frame"]
                    isKindOfClass:NSString.class] ?
                    sceneInputDetails[@"frame"] : @"");
            NSDictionary<NSString *, id> *currentGeometry =
                MFSceneSessionGeometrySnapshot(scene);
            id parameterSettings = MFSceneSessionRuntimeObjectGetter(
                self.sceneParameters, @"settings");
            NSDictionary<NSString *, id> *parameterGeometry =
                MFSceneSessionSettingsGeometrySnapshot(parameterSettings);
            BOOL parameterFrameMatch =
                MFSceneSessionGeometrySnapshotMatchesFrame(
                    parameterGeometry, targetFrame);
            BOOL parameterDisplayGetterMatch = MFSceneSessionRuntimeObjectGetter(
                parameterSettings, @"displayConfiguration") ==
                    self.displayConfiguration;
            BOOL parameterDisplayMutationVerified =
                [sceneInputDetails[
                    @"displayConfigurationMutationVerified"] boolValue];
            id handleScene = MFSceneSessionRuntimeExactObjectGetter(
                self.sceneHandle, @"sceneIfExists", @"@16@0:8");
            id resolvedScene = MFSceneSessionResolveIdentifier(
                sceneIdentifier);
            id clientProcess = MFSceneSessionRuntimeObjectGetter(
                scene, @"clientProcess");
            BOOL exactIdentity = handleScene == scene &&
                resolvedScene == scene && clientProcess != nil;
            BOOL inputContractComplete = !CGRectIsEmpty(targetFrame) &&
                parameterSettings != nil && parameterFrameMatch &&
                parameterDisplayMutationVerified && exactIdentity;
            transactionGeometryDetails = @{
                @"targetFrame": NSStringFromCGRect(targetFrame),
                @"currentSceneGeometry": currentGeometry ?: @{},
                @"parameterGeometry": parameterGeometry ?: @{},
                @"parameterFrameMatch": @(parameterFrameMatch),
                @"parameterDisplayGetterMatch": @(
                    parameterDisplayGetterMatch),
                @"parameterDisplayMutationVerified": @(
                    parameterDisplayMutationVerified),
                @"exactIdentity": @(exactIdentity),
                @"inputContractComplete": @(inputContractComplete),
                @"usesSceneMutableSettings": @NO,
                @"usesFBUpdateSceneTransaction": @YES,
                @"createsSecondScene": @NO,
                @"clientSurfaceRotationApplied": @NO
            };
            self.exactHotReuseTargetFrame = targetFrame;
            self.exactHotReuseGeometryRequired = YES;
            self.exactHotReuseInitialLayerContextSignature =
                [currentGeometry[@"layerContextSignature"]
                    isKindOfClass:NSString.class] ?
                    currentGeometry[@"layerContextSignature"] : @"";
            MFVerboseLog(@"[MeiFlow] small-window evidence stage=exact-owner-transaction-input-v135 bundle=%@ accepted=%d targetFrame=%@ currentSceneFrame=%@ parameterSettings=%@ parameterFrame=%@ parameterFrameMatch=%d parameterDisplayGetterMatch=%d parameterDisplayMutationVerified=%d scene=%@ handle=%@ process=%@ exactIdentity=%d usesSceneMutableSettings=0 usesFBUpdateSceneTransaction=1 createsSecondScene=0 clientSurfaceRotationApplied=0",
                  self.activeRequest.bundleIdentifier ?: @"",
                  inputContractComplete,
                  NSStringFromCGRect(targetFrame),
                  currentGeometry[@"frame"] ?: @"",
                  parameterGeometry[@"settingsClass"] ?: @"",
                  parameterGeometry[@"frame"] ?: @"",
                  parameterFrameMatch,
                  parameterDisplayGetterMatch,
                  parameterDisplayMutationVerified,
                  MFSceneSessionRuntimeObjectToken(scene),
                  MFSceneSessionRuntimeObjectToken(self.sceneHandle),
                  MFSceneSessionRuntimeObjectToken(clientProcess),
                  exactIdentity);
            MFSceneSessionLogLayerContextLifecycleV152(
                self.activeRequest.bundleIdentifier,
                @"transaction-input",
                scene
            );
            MFSceneSessionLogGeometryAuthoritiesV137(
                self.activeRequest.bundleIdentifier,
                @"transaction-input",
                scene,
                parameterSettings,
                nil);
            if (!inputContractComplete) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorSceneTransactionFailed,
                    @"The exact owner transaction did not contain target-native Scene settings.",
                    transactionGeometryDetails);
            }
        }

        Class updateClass = NSClassFromString(@"FBUpdateSceneTransaction");
        Class transitionContextClass = NSClassFromString(
            @"FBSSceneTransitionContext"
        );
        BOOL contractsComplete = error == nil && updateClass != Nil &&
            transitionContextClass != Nil && self.sceneDefinition != nil &&
            self.sceneParameters != nil &&
            [self.applicationSceneTransitionContext
                isKindOfClass:transitionContextClass] &&
            MFSceneSessionRuntimeHasExactMethod(
                updateClass, NO,
                @"initWithSceneDefinition:parameters:transitionContext:",
                @"@40@0:8@16@24@32"
            ) &&
            MFSceneSessionRuntimeHasExactMethod(
                updateClass, NO, @"setCompletionBlock:", @"v24@0:8@?16"
            ) &&
            MFSceneSessionRuntimeHasExactMethod(
                updateClass, NO, @"begin", @"v16@0:8"
            );
        if (error == nil && !contractsComplete) {
            error = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorSceneTransactionFailed,
                @"The verified existing-Scene owner-definition transaction contract was incomplete.",
                @{
                    @"definitionClass": MFSceneSessionRuntimeClassName(
                        self.sceneDefinition
                    ),
                    @"parametersClass": MFSceneSessionRuntimeClassName(
                        self.sceneParameters
                    ),
                    @"transitionContextClass":
                        MFSceneSessionRuntimeClassName(
                            self.applicationSceneTransitionContext
                        ),
                    @"transactionInitializerTypes":
                        MFSceneSessionRuntimeMethodTypes(
                            updateClass, NO,
                            @"initWithSceneDefinition:parameters:transitionContext:"
                        )
                }
            );
        }
        if (error == nil) {
            id (*initializeUpdate)(id, SEL, id, id, id) =
                (void *)objc_msgSend;
            self.updateSceneTransaction = initializeUpdate(
                [updateClass alloc],
                NSSelectorFromString(
                    @"initWithSceneDefinition:parameters:transitionContext:"
                ),
                self.sceneDefinition,
                self.sceneParameters,
                self.applicationSceneTransitionContext
            );
            if (self.updateSceneTransaction == nil ||
                ![self.updateSceneTransaction isKindOfClass:updateClass]) {
                error = MFSceneSessionError(
                    MFSceneSessionProviderErrorSceneTransactionFailed,
                    @"The existing-Scene owner-definition transaction initializer returned an unexpected object."
                );
            }
        }
    } @catch (NSException *exception) {
        error = MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorSceneTransactionFailed,
            @"The existing-Scene owner-definition transaction preparation raised an exception.",
            @{
                @"exceptionName": exception.name ?: @"",
                @"exceptionReason": exception.reason ?: @""
            }
        );
    }
    if (error != nil) {
        [self appendEvent:@"hot-owner-definition-transaction-failed" details:@{
            @"errorDescription": error.localizedDescription ?: @""
        }];
        [self finishWithSession:nil error:error];
        return;
    }

    [self appendEvent:@"hot-owner-definition-transaction-ready" details:@{
        @"sceneIdentifier": sceneIdentifier,
        @"beforeReadiness": beforeReadiness,
        @"sceneInputs": sceneInputDetails ?: @{},
        @"exactOwnerTransactionGeometry":
            transactionGeometryDetails ?: @{},
        @"transitionContextClass": MFSceneSessionRuntimeClassName(
            self.applicationSceneTransitionContext
        ),
        @"transactionClass":
            MFSceneSessionRuntimeClassName(self.updateSceneTransaction),
        @"callsDirectSceneActivation": @NO,
        @"callsProcessLaunch": @NO,
        @"callsSceneFactory": @NO,
        @"callsIdentifierOnlyUpdate": @NO
    }];
    MFSceneSessionLogTransitionSurfaceEvidenceV139(
        self.activeRequest.bundleIdentifier,
        @"transaction-ready",
        self.sceneHandle,
        scene,
        self.sceneEntity,
        self.applicationContext,
        self.applicationSceneTransitionContext);

    __weak typeof(self) weakSelf = self;
    void (^completion)(void) = [^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || ![self.activeToken isEqualToString:token]) {
            return;
        }
        if (self.updateCompletionReceived) {
            [self finishWithSession:nil error:MFSceneSessionError(
                MFSceneSessionProviderErrorSceneTransactionFailed,
                @"The hot-reuse owner-definition transaction completion ran more than once."
            )];
            return;
        }
        self.updateCompletionReceived = YES;
        id handleScene = MFSceneSessionRuntimeExactObjectGetter(
            self.sceneHandle, @"sceneIfExists", @"@16@0:8"
        );
        id resolvedScene = MFSceneSessionResolveIdentifier(sceneIdentifier);
        if (handleScene != scene || resolvedScene != scene) {
            [self finishWithSession:nil error:MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorTargetSceneMismatch,
                @"The owner-definition transaction did not preserve the exact existing App Scene.",
                @{
                    @"sceneIdentifier": sceneIdentifier,
                    @"expectedSceneToken": MFSceneSessionRuntimeObjectToken(scene),
                    @"handleSceneToken":
                        MFSceneSessionRuntimeObjectToken(handleScene),
                    @"resolvedSceneToken":
                        MFSceneSessionRuntimeObjectToken(resolvedScene)
                }
            )];
            return;
        }
        [self.targetLifecycleSnapshots addObject:
            MFSceneSessionTargetLifecycleSnapshot(
                @"hot-owner-definition-transaction-completed",
                scene,
                self.sceneHandle,
                self.application,
                self.startedAt
            )];
        NSDictionary<NSString *, id> *geometry =
            MFSceneSessionGeometrySnapshot(scene);
        BOOL geometryReady = !self.exactHotReuseGeometryRequired ||
            MFSceneSessionGeometrySnapshotMatchesFrame(
                geometry, self.exactHotReuseTargetFrame);
        NSString *currentLayer = [geometry[@"layerContextSignature"]
            isKindOfClass:NSString.class] ?
            geometry[@"layerContextSignature"] : @"";
        BOOL layerContextChanged =
            self.exactHotReuseInitialLayerContextSignature.length > 0 &&
            currentLayer.length > 0 &&
            ![currentLayer isEqualToString:
                self.exactHotReuseInitialLayerContextSignature];
        [self appendEvent:@"hot-owner-definition-transaction-completed"
                   details:@{
            @"readiness": MFSceneSessionPresentationReadiness(scene),
            @"preservedExistingScene": @YES,
            @"geometry": geometry ?: @{},
            @"targetFrame": NSStringFromCGRect(
                self.exactHotReuseTargetFrame),
            @"targetFrameReady": @(geometryReady),
            @"layerContextChanged": @(layerContextChanged)
        }];
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=exact-owner-transaction-completion-v135 bundle=%@ scene=%@ targetFrame=%@ sceneFrame=%@ frameMatch=%d initialLayer=%@ currentLayer=%@ layerContextChanged=%d sameScene=1 sameProcess=1",
              self.activeRequest.bundleIdentifier ?: @"",
              sceneIdentifier ?: @"",
              NSStringFromCGRect(self.exactHotReuseTargetFrame),
              geometry[@"frame"] ?: @"",
              geometryReady,
              self.exactHotReuseInitialLayerContextSignature ?: @"",
              currentLayer,
              layerContextChanged);
        MFSceneSessionLogLayerContextLifecycleV152(
            self.activeRequest.bundleIdentifier,
            @"transaction-completion",
            scene
        );
        MFSceneSessionLogGeometryAuthoritiesV137(
            self.activeRequest.bundleIdentifier,
            @"transaction-completion",
            scene,
            MFSceneSessionRuntimeObjectGetter(self.sceneParameters, @"settings"),
            nil);
        MFSceneSessionLogTransitionSurfaceEvidenceV139(
            self.activeRequest.bundleIdentifier,
            @"transaction-completion",
            self.sceneHandle,
            scene,
            self.sceneEntity,
            self.applicationContext,
            self.applicationSceneTransitionContext);
        [self pollHotReuseScene:scene token:token pollIndex:0];
    } copy];
    @try {
        id transaction = self.updateSceneTransaction;
        void (*setCompletion)(id, SEL, id) = (void *)objc_msgSend;
        setCompletion(
            transaction,
            NSSelectorFromString(@"setCompletionBlock:"),
            completion
        );
        void (*begin)(id, SEL) = (void *)objc_msgSend;
        begin(transaction, NSSelectorFromString(@"begin"));
        if ([self.activeToken isEqualToString:token]) {
            [self appendEvent:@"hot-owner-definition-transaction-began"
                       details:@{
                @"transactionGeometry":
                    transactionGeometryDetails ?: @{},
                @"matchesVerified129OwnerTransactionTiming": @YES
            }];
        }
    } @catch (NSException *exception) {
        if ([self.activeToken isEqualToString:token]) {
            [self finishWithSession:nil error:
                MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorSceneTransactionFailed,
                    @"The existing-Scene owner-definition transaction begin raised an exception.",
                    @{
                        @"exceptionName": exception.name ?: @"",
                        @"exceptionReason": exception.reason ?: @""
                    }
                )];
        }
        return;
    }
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFSceneSessionMaximumHotReusePolls *
                  MFSceneSessionPollInterval * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self != nil && [self.activeToken isEqualToString:token] &&
            !self.updateCompletionReceived) {
            [self finishWithSession:nil error:MFSceneSessionError(
                MFSceneSessionProviderErrorSceneTransactionFailed,
                @"The hot-reuse owner-definition transaction did not complete within five seconds."
            )];
        }
    });
}

- (void)pollHotReuseScene:(id)scene
                    token:(NSString *)token
                pollIndex:(NSUInteger)pollIndex {
    if (![self.activeToken isEqualToString:token]) {
        return;
    }
    NSDictionary<NSString *, id> *readiness =
        MFSceneSessionPresentationReadiness(scene);
    NSDictionary<NSString *, id> *geometry =
        MFSceneSessionGeometrySnapshot(scene);
    BOOL geometryReady = !self.exactHotReuseGeometryRequired ||
        MFSceneSessionGeometrySnapshotMatchesFrame(
            geometry, self.exactHotReuseTargetFrame);
    if ([readiness[@"presenterReady"] boolValue] && geometryReady) {
        NSString *currentLayer = [geometry[@"layerContextSignature"]
            isKindOfClass:NSString.class] ?
            geometry[@"layerContextSignature"] : @"";
        BOOL layerContextChanged =
            self.exactHotReuseInitialLayerContextSignature.length > 0 &&
            currentLayer.length > 0 &&
            ![currentLayer isEqualToString:
                self.exactHotReuseInitialLayerContextSignature];
        [self.targetLifecycleSnapshots addObject:
            MFSceneSessionTargetLifecycleSnapshot(
                @"hot-foreground-lifecycle-ready-before-presenter",
                scene,
                self.sceneHandle,
                self.application,
                self.startedAt
            )];
        [self appendEvent:@"hot-foreground-lifecycle-ready" details:@{
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"geometry": geometry ?: @{},
            @"targetFrame": NSStringFromCGRect(
                self.exactHotReuseTargetFrame),
            @"targetFrameReady": @YES,
            @"layerContextChanged": @(layerContextChanged),
            @"allowsPresenterBeforeLayer": @YES
        }];
        MFVerboseLog(@"[MeiFlow] small-window evidence stage=exact-owner-lifecycle-ready-v135 bundle=%@ targetFrame=%@ sceneFrame=%@ frameMatch=1 initialLayer=%@ currentLayer=%@ layerContextChanged=%d poll=%lu",
              self.activeRequest.bundleIdentifier ?: @"",
              NSStringFromCGRect(self.exactHotReuseTargetFrame),
              geometry[@"frame"] ?: @"",
              self.exactHotReuseInitialLayerContextSignature ?: @"",
              currentLayer,
              layerContextChanged,
              (unsigned long)pollIndex);
        MFSceneSessionLogLayerContextLifecycleV152(
            self.activeRequest.bundleIdentifier,
            @"foreground-lifecycle-ready",
            scene
        );
        MFSceneSessionLogGeometryAuthoritiesV137(
            self.activeRequest.bundleIdentifier,
            @"foreground-lifecycle-ready",
            scene,
            MFSceneSessionRuntimeObjectGetter(self.sceneParameters, @"settings"),
            nil);
        [self finishReadyScene:scene token:token];
        return;
    }
    if (pollIndex + 1 >= MFSceneSessionMaximumHotReusePolls) {
        NSDictionary<NSString *, id> *lifecycle =
            MFSceneSessionTargetLifecycleSnapshot(
                @"hot-foreground-lifecycle-timeout",
                scene,
                self.sceneHandle,
                self.application,
                self.startedAt
            );
        [self.targetLifecycleSnapshots addObject:lifecycle];
        [self appendEvent:@"hot-foreground-lifecycle-timeout" details:@{
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"geometry": geometry ?: @{},
            @"targetFrame": NSStringFromCGRect(
                self.exactHotReuseTargetFrame),
            @"targetFrameReady": @(geometryReady),
            @"targetLifecycle": lifecycle
        }];
        [self finishWithSession:nil error:MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorTargetSceneTimeout,
            @"The existing App Scene did not restore its foreground client lifecycle within five seconds.",
            @{
                @"readiness": readiness,
                @"geometry": geometry ?: @{},
                @"targetFrame": NSStringFromCGRect(
                    self.exactHotReuseTargetFrame),
                @"targetFrameReady": @(geometryReady)
            }
        )];
        return;
    }
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFSceneSessionPollInterval * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        [self pollHotReuseScene:scene
                         token:token
                     pollIndex:pollIndex + 1];
    });
}

- (void)pollColdPresenterReadinessWithToken:(NSString *)token
                                   pollIndex:(NSUInteger)pollIndex {
    if (![self.activeToken isEqualToString:token] ||
        self.updateCompletionReceived) {
        return;
    }
    id scene = MFSceneSessionRuntimeExactObjectGetter(
        self.sceneHandle, @"sceneIfExists", @"@16@0:8"
    );
    id manager = scene == nil ? nil : MFSceneSessionRuntimeExactObjectGetter(
        scene, @"uiPresentationManager", @"@16@0:8"
    );
    BOOL managerReady = manager != nil && MFSceneSessionRuntimeHasExactMethod(
        [manager class], NO,
        @"createPresenterWithIdentifier:", @"@24@0:8@16"
    );
    if (managerReady) {
        [self appendEvent:@"cold-presentation-manager-ready-before-update-completion"
                   details:@{
            @"pollIndex": @(pollIndex),
            @"sceneClass": MFSceneSessionRuntimeClassName(scene),
            @"sceneToken": MFSceneSessionRuntimeObjectToken(scene),
            @"managerClass": MFSceneSessionRuntimeClassName(manager),
            @"callsPresenterBeforeUpdateCompletion": @YES,
            @"callsDirectSceneActivation": @NO
        }];
        [self finishReadyScene:scene token:token];
        return;
    }
    if (pollIndex + 1 >= MFSceneSessionMaximumColdPresenterPolls) {
        [self appendEvent:@"cold-presentation-manager-early-window-ended"
                   details:@{
            @"pollIndex": @(pollIndex),
            @"sceneClass": MFSceneSessionRuntimeClassName(scene),
            @"managerClass": MFSceneSessionRuntimeClassName(manager),
            @"fallsBackToUpdateCompletion": @YES
        }];
        return;
    }
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFSceneSessionColdPresenterPollInterval * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        [self pollColdPresenterReadinessWithToken:token
                                        pollIndex:pollIndex + 1];
    });
}

- (void)beginUpdateSceneTransactionWithToken:(NSString *)token {
    if (![self.activeToken isEqualToString:token]) {
        return;
    }
    if (self.nativeColdCancelled) {
        [self finishWithSession:nil error:MFSceneSessionError(
            MFSceneSessionProviderErrorUnsupportedRequest, @"Cold Scene creation was cancelled before issuance.")];
        return;
    }
    Class updateClass = NSClassFromString(@"FBUpdateSceneTransaction");
    Class transitionContextClass = NSClassFromString(
        @"FBSSceneTransitionContext"
    );
    BOOL contractsComplete = updateClass != Nil &&
        transitionContextClass != Nil && self.sceneDefinition != nil &&
        self.sceneParameters != nil &&
        [self.applicationSceneTransitionContext
            isKindOfClass:transitionContextClass] &&
        MFSceneSessionRuntimeHasExactMethod(
            updateClass,
            NO,
            @"initWithSceneDefinition:parameters:transitionContext:",
            @"@40@0:8@16@24@32"
        ) &&
        MFSceneSessionRuntimeHasExactMethod(
            updateClass, NO, @"setCompletionBlock:", @"v24@0:8@?16"
        ) &&
        MFSceneSessionRuntimeHasExactMethod(
            updateClass, NO, @"begin", @"v16@0:8"
        );
    if (!contractsComplete) {
        [self finishWithSession:nil error:MFSceneSessionError(
            MFSceneSessionProviderErrorSceneTransactionFailed,
            @"The verified update Scene transaction ABI is unavailable."
        )];
        return;
    }

    @try {
        id (*initializeUpdate)(id, SEL, id, id, id) =
            (void *)objc_msgSend;
        self.updateSceneTransaction = initializeUpdate(
            [updateClass alloc],
            NSSelectorFromString(
                @"initWithSceneDefinition:parameters:transitionContext:"
            ),
            self.sceneDefinition,
            self.sceneParameters,
            self.applicationSceneTransitionContext
        );
    } @catch (NSException *exception) {
        [self finishWithSession:nil error:MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorSceneTransactionFailed,
            @"The update Scene transaction initializer raised an exception.",
            @{
                @"exceptionName": exception.name ?: @"",
                @"exceptionReason": exception.reason ?: @""
            }
        )];
        return;
    }
    if (self.updateSceneTransaction == nil ||
        ![self.updateSceneTransaction isKindOfClass:updateClass]) {
        [self finishWithSession:nil error:MFSceneSessionError(
            MFSceneSessionProviderErrorSceneTransactionFailed,
            @"The update Scene transaction initializer returned an unexpected object."
        )];
        return;
    }

    [self appendEvent:@"update-scene-transaction-ready" details:@{
        @"transactionClass":
            MFSceneSessionRuntimeClassName(self.updateSceneTransaction)
    }];
    __weak typeof(self) weakSelf = self;
    void (^updateCompletion)(void) = [^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || ![self.activeToken isEqualToString:token]) {
            return;
        }
        if (self.updateCompletionReceived) {
            [self finishWithSession:nil error:MFSceneSessionError(
                MFSceneSessionProviderErrorSceneTransactionFailed,
                @"The update Scene transaction completion ran more than once."
            )];
            return;
        }
        self.updateCompletionReceived = YES;
        id scene = MFSceneSessionRuntimeExactObjectGetter(
            self.sceneHandle, @"sceneIfExists", @"@16@0:8"
        );
        [self appendEvent:@"update-scene-transaction-completed" details:@{
            @"sceneClass": MFSceneSessionRuntimeClassName(scene),
            @"sceneToken": MFSceneSessionRuntimeObjectToken(scene)
        }];
        if (scene == nil) {
            [self finishWithSession:nil error:MFSceneSessionError(
                MFSceneSessionProviderErrorTargetSceneTimeout,
                @"The update Scene transaction completed without attaching a Scene to its owner handle."
            )];
            return;
        }
        [self finishReadyScene:scene token:token];
    } copy];

    @try {
        id updateTransaction = self.updateSceneTransaction;
        void (*setCompletion)(id, SEL, id) = (void *)objc_msgSend;
        setCompletion(
            updateTransaction,
            NSSelectorFromString(@"setCompletionBlock:"),
            updateCompletion
        );
        void (*begin)(id, SEL) = (void *)objc_msgSend;
        begin(updateTransaction, NSSelectorFromString(@"begin"));
        if ([self.activeToken isEqualToString:token]) {
            id immediateScene = MFSceneSessionRuntimeExactObjectGetter(
                self.sceneHandle, @"sceneIfExists", @"@16@0:8"
            );
            [self appendEvent:@"update-scene-transaction-began" details:@{
                @"immediateSceneClass":
                    MFSceneSessionRuntimeClassName(immediateScene)
            }];
            if (immediateScene != nil) {
                [self pollColdPresenterReadinessWithToken:token pollIndex:0];
            }
        }
    } @catch (NSException *exception) {
        if ([self.activeToken isEqualToString:token]) {
            [self finishWithSession:nil error:MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorSceneTransactionFailed,
                @"The public update Scene transaction begin raised an exception.",
                @{
                    @"exceptionName": exception.name ?: @"",
                    @"exceptionReason": exception.reason ?: @""
                }
            )];
        }
    }
}

- (void)finishReadyScene:(id)scene token:(NSString *)token {
    if (![self.activeToken isEqualToString:token] || scene == nil) {
        return;
    }
    if (self.nativeColdCancelled) {
        [self finishWithSession:nil error:MFSceneSessionError(
            MFSceneSessionProviderErrorUnsupportedRequest, @"Cold presentation was cancelled before presenter creation.")];
        return;
    }
    id identifierValue = MFSceneSessionRuntimeObjectGetter(scene, @"identifier");
    NSString *sceneIdentifier =
        [identifierValue isKindOfClass:NSString.class] ? identifierValue : nil;
    NSString *requiredPrefix = [NSString stringWithFormat:
        @"sceneID:%@-", self.activeRequest.bundleIdentifier
    ];
    id resolvedScene = MFSceneSessionResolveIdentifier(sceneIdentifier);
    NSString *legacyContract = @"";
    BOOL legacy = MFSceneSessionSceneIsLegacy(scene, &legacyContract);
    BOOL identityComplete = sceneIdentifier.length > 0 &&
        [sceneIdentifier hasPrefix:requiredPrefix] &&
        resolvedScene == scene &&
        legacy;
    if (!identityComplete) {
        [self finishWithSession:nil error:MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorTargetSceneMismatch,
            @"The target Scene did not match the requested App identity contract.",
            @{
                @"sceneClass": MFSceneSessionRuntimeClassName(scene),
                @"sceneToken": MFSceneSessionRuntimeObjectToken(scene),
                @"sceneIdentifier": sceneIdentifier ?: @"",
                @"resolvedSceneToken":
                    MFSceneSessionRuntimeObjectToken(resolvedScene),
                @"legacy": @(legacy),
                @"legacyContract": legacyContract ?: @""
            }
        )];
        return;
    }

    if (self.exactExistingPreparationActive) {
        id clientProcess = MFSceneSessionRuntimeExactObjectGetter(
            scene, @"clientProcess", @"@16@0:8"
        );
        id handleScene = MFSceneSessionRuntimeExactObjectGetter(
            self.sceneHandle, @"sceneIfExists", @"@16@0:8"
        );
        BOOL exactIdentity = scene == self.exactExpectedScene &&
            self.sceneHandle == self.exactExpectedHandle &&
            clientProcess == self.exactExpectedClientProcess &&
            handleScene == self.exactExpectedScene;
        if (!exactIdentity) {
            [self finishWithSession:nil error:MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorTargetSceneMismatch,
                @"The existing-Scene owner transaction changed the exact App task identity before presenter creation.",
                @{
                    @"sameScene": @(scene == self.exactExpectedScene),
                    @"sameHandle": @(
                        self.sceneHandle == self.exactExpectedHandle
                    ),
                    @"sameClientProcess": @(
                        clientProcess == self.exactExpectedClientProcess
                    ),
                    @"handleStillResolvesExpectedScene": @(
                        handleScene == self.exactExpectedScene
                    )
                }
            )];
            return;
        }
    }

    [self.targetLifecycleSnapshots addObject:
        MFSceneSessionTargetLifecycleSnapshot(
            @"ready-before-presenter-creation",
            scene,
            self.sceneHandle,
            self.application,
            self.startedAt
        )];

    NSDictionary<NSString *, id> *prePresenterGeometry =
        MFSceneSessionGeometrySnapshot(scene);
    BOOL prePresenterFrameReady =
        !self.exactHotReuseGeometryRequired ||
        MFSceneSessionGeometrySnapshotMatchesFrame(
            prePresenterGeometry, self.exactHotReuseTargetFrame);
    if (!prePresenterFrameReady) {
        NSLog(@"[MeiFlow] small-window evidence stage=exact-presenter-preflight-rejected-v135 bundle=%@ scene=%@ targetFrame=%@ sceneFrame=%@ frameMatch=0 presenterCreated=0",
              self.activeRequest.bundleIdentifier ?: @"",
              sceneIdentifier ?: @"",
              NSStringFromCGRect(self.exactHotReuseTargetFrame),
              prePresenterGeometry[@"frame"] ?: @"");
        [self finishWithSession:nil error:MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorSceneTransactionFailed,
            @"The exact App Scene lost its target-native frame before presenter creation.",
            @{
                @"geometry": prePresenterGeometry ?: @{},
                @"targetFrame": NSStringFromCGRect(
                    self.exactHotReuseTargetFrame),
                @"presenterCreated": @NO
            }
        )];
        return;
    }

    id presentationManager = nil;
    id presenter = nil;
    id sceneViewController = nil;
    UIView *hostView = nil;
    NSDictionary<NSString *, id> *hostDetails = nil;
    NSError *presentationError = nil;
    NSInteger contentOrientation = UIInterfaceOrientationUnknown;
    NSInteger containerOrientation = UIInterfaceOrientationUnknown;
    id sceneSettings = MFSceneSessionRuntimeObjectGetter(scene, @"settings");
    id layoutState = MFSceneSessionRuntimeObjectGetter(
        self.applicationContext, @"layoutState");
    BOOL contentOrientationReadable = MFSceneSessionIntegerGetter(
        sceneSettings, @"interfaceOrientation", &contentOrientation);
    BOOL containerOrientationReadable = MFSceneSessionIntegerGetter(
        layoutState, @"interfaceOrientation", &containerOrientation);
    CGRect referenceFrame = self.exactHotReuseGeometryRequired ?
        self.exactHotReuseTargetFrame : CGRectFromString(
            prePresenterGeometry[@"frame"] ?: @"");
    CGSize referenceSize = referenceFrame.size;
    BOOL validContentOrientation = contentOrientationReadable &&
        MFSmallWindowInterfaceOrientationIsValid(contentOrientation);
    BOOL validContainerOrientation = containerOrientationReadable &&
        MFSmallWindowInterfaceOrientationIsValid(containerOrientation);
    BOOL crossOrientationPresentation =
        validContentOrientation && validContainerOrientation &&
        UIInterfaceOrientationIsPortrait(
            (UIInterfaceOrientation)contentOrientation) !=
        UIInterfaceOrientationIsPortrait(
            (UIInterfaceOrientation)containerOrientation) &&
        !CGSizeEqualToSize(referenceSize, CGSizeZero);
    NSLog(@"[MeiFlow] small-window evidence stage=presentation-route-decision-v149 bundle=%@ scene=%@ contentReadable=%d content=%ld containerReadable=%d container=%ld validContent=%d validContainer=%d referenceSize=%@ crossOrientationPresentation=%d nativeManagerRequired=1 controllerOwnedHostAllowed=0 readOnly=1 businessMutation=0",
          self.activeRequest.bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          contentOrientationReadable,
          (long)contentOrientation,
          containerOrientationReadable,
          (long)containerOrientation,
          validContentOrientation,
          validContainerOrientation,
          NSStringFromCGSize(referenceSize),
          crossOrientationPresentation);
    MFSceneSessionLogPresentationManagerHandoffABIV148(
        self.activeRequest.bundleIdentifier,
        sceneIdentifier,
        scene,
        self.sceneHandle);
    if (!MFSceneSessionCreatePresenterHostView(
            scene,
            self.activeRequest.bundleIdentifier,
            sceneIdentifier,
            referenceSize,
            contentOrientation,
            containerOrientation,
            crossOrientationPresentation,
            &presentationManager,
            &presenter,
            &hostView,
            &hostDetails,
            &presentationError)) {
        [self appendEvent:@"presenter-failed" details:@{
            @"errorDescription":
                presentationError.localizedDescription ?: @""
        }];
        [self finishWithSession:nil error:presentationError];
        return;
    }
    MFSceneSessionLogLayerContextLifecycleV152(
        self.activeRequest.bundleIdentifier,
        @"floating-presenter-active-hidden",
        scene
    );
    UIView *sceneViewControllerRootView = nil;
    UIView *nativeContentView = nil;
    if (sceneViewController != nil) {
        id rootView = MFSceneSessionRuntimeExactObjectGetter(
            sceneViewController, @"view", @"@16@0:8"
        );
        id contentView = MFSceneSessionRuntimeExactObjectGetter(
            sceneViewController, @"_sceneView", @"@16@0:8"
        );
        sceneViewControllerRootView = [rootView
            isKindOfClass:UIView.class] ? rootView : nil;
        nativeContentView = [contentView
            isKindOfClass:UIView.class] ? contentView : nil;
        MFLiveSystemObjectTrack(sceneViewControllerRootView, @"controllerRootView");
        MFLiveSystemObjectTrack(nativeContentView, @"sceneView");
    }

    if (self.nativeColdOrientationEnabled) {
        if (!validContentOrientation) {
            MFSceneSessionDestroyPresenter(presenter);
            [self finishWithSession:nil error:MFSceneSessionError(
                MFSceneSessionProviderErrorPresentationViewUnavailable,
                @"The cold Scene has no concrete native content orientation.")];
            return;
        }
        MFSceneSurfaceContainerView *container = [[MFSceneSurfaceContainerView alloc] initWithPresentationView:hostView];
        container.nativeContentOrientation = (UIInterfaceOrientation)contentOrientation;
        if (!container.orientationNormalizationSupported) {
            [hostView removeFromSuperview];
            MFSceneSessionDestroyPresenter(presenter);
            [self finishWithSession:nil error:MFSceneSessionError(
                MFSceneSessionProviderErrorPresentationViewUnavailable,
                @"The cold native presentation transform is unsupported.")];
            return;
        }
        hostView = container;
        NSMutableDictionary *nativeDetails = [hostDetails mutableCopy] ?: [NSMutableDictionary dictionary];
        nativeDetails[@"sceneSurfaceContainerView"] = @YES;
        nativeDetails[@"nativeColdScene"] = @YES;
        nativeDetails[@"nativeContentOrientation"] = @(contentOrientation);
        hostDetails = [nativeDetails copy];
        NSLog(@"[MeiFlow] small-window cold-native stage=presenter-ready-v290 bundle=%@ scene=%@ orientation=%ld hostBounds=%@ workspaceActivation=0",
              self.activeRequest.bundleIdentifier, sceneIdentifier, (long)contentOrientation, NSStringFromCGRect(hostView.bounds));
    }

    CGSize hostSize = hostView.bounds.size;
    BOOL hostFrameReady = !self.exactHotReuseGeometryRequired ||
        CGSizeEqualToSize(hostSize, self.exactHotReuseTargetFrame.size);
    NSDictionary<NSString *, id> *postPresenterGeometry =
        MFSceneSessionGeometrySnapshot(scene);
    BOOL sceneFrameStillReady = !self.exactHotReuseGeometryRequired ||
        MFSceneSessionGeometrySnapshotMatchesFrame(
            postPresenterGeometry, self.exactHotReuseTargetFrame);
    BOOL requiresOpeningPresenterRefresh = sceneFrameStillReady &&
        !hostFrameReady;
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=exact-presenter-host-staged-v135 bundle=%@ scene=%@ targetFrame=%@ sceneFrame=%@ hostBounds=%@ sceneFrameMatch=%d hostFrameMatch=%d requiresOpeningPresenterRefresh=%d layer=%@ hostRevealed=0",
          self.activeRequest.bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          NSStringFromCGRect(self.exactHotReuseTargetFrame),
          postPresenterGeometry[@"frame"] ?: @"",
          NSStringFromCGRect(hostView.bounds),
          sceneFrameStillReady,
          hostFrameReady,
          requiresOpeningPresenterRefresh,
          postPresenterGeometry[@"layerContextSignature"] ?: @"");
    MFSceneSessionLogGeometryAuthoritiesV137(
        self.activeRequest.bundleIdentifier,
        @"first-presenter-created",
        scene,
        MFSceneSessionRuntimeObjectGetter(self.sceneParameters, @"settings"),
        hostView);
    MFSceneSessionLogTransitionSurfaceEvidenceV139(
        self.activeRequest.bundleIdentifier,
        @"first-presenter-created",
        self.sceneHandle,
        scene,
        self.sceneEntity,
        self.applicationContext,
        self.applicationSceneTransitionContext);
    if (!sceneFrameStillReady) {
        MFSceneSessionDestroyPresenter(presenter);
        MFSceneSessionInvalidateSceneViewController(
            sceneViewController, NULL
        );
        [self appendEvent:@"exact-presenter-scene-geometry-rejected-v135"
                   details:@{
            @"geometry": postPresenterGeometry ?: @{},
            @"targetFrame": NSStringFromCGRect(
                self.exactHotReuseTargetFrame),
            @"hostBounds": NSStringFromCGRect(hostView.bounds),
            @"sceneFrameMatch": @(sceneFrameStillReady),
            @"hostFrameMatch": @(hostFrameReady),
            @"sameScene": @YES,
            @"sameProcess": @YES
        }];
        [self finishWithSession:nil error:MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorPresentationViewUnavailable,
            @"The system presenter did not expose the exact Scene target-native canvas.",
            @{
                @"geometry": postPresenterGeometry ?: @{},
                @"targetFrame": NSStringFromCGRect(
                    self.exactHotReuseTargetFrame),
                @"hostBounds": NSStringFromCGRect(hostView.bounds),
                @"sceneFrameMatch": @(sceneFrameStillReady),
                @"hostFrameMatch": @(hostFrameReady)
            }
        )];
        return;
    }
    if (requiresOpeningPresenterRefresh) {
        [self appendEvent:@"exact-presenter-stale-host-staged-v135"
                   details:@{
            @"geometry": postPresenterGeometry ?: @{},
            @"targetFrame": NSStringFromCGRect(
                self.exactHotReuseTargetFrame),
            @"hostBounds": NSStringFromCGRect(hostView.bounds),
            @"sameScene": @YES,
            @"sameProcess": @YES,
            @"hostRevealed": @NO,
            @"requiresOpeningPresenterRefresh": @YES,
            @"finalHostGateDelegatedToSurfaceReadiness": @YES
        }];
    }

    [self.targetLifecycleSnapshots addObject:
        MFSceneSessionTargetLifecycleSnapshot(
            @"ready-after-presenter-activation",
            scene,
            self.sceneHandle,
            self.application,
            self.startedAt
        )];

    NSMutableDictionary<NSString *, id> *sessionHostDetails =
        [hostDetails mutableCopy] ?: [NSMutableDictionary dictionary];
    sessionHostDetails[@"sceneAcquisitionMode"] =
        self.sceneAcquisitionMode ?: @"unknown";
    sessionHostDetails[@"targetOrientationPolicy"] =
        self.targetOrientationPolicy ?: @{};
    sessionHostDetails[@"initialSceneFrameMatchesTarget"] = @(
        sceneFrameStillReady);
    sessionHostDetails[@"initialHostFrameMatchesTarget"] = @(
        hostFrameReady);
    sessionHostDetails[@"requiresOpeningPresenterRefresh"] = @(
        requiresOpeningPresenterRefresh);
    sessionHostDetails[@"initialHostRevealed"] = @NO;
    hostDetails = [sessionHostDetails copy];
    if ([self.sceneAcquisitionMode isEqualToString:@"cold-create"]) {
        MFApplicationLifecycleRecord *record =
            [[MFApplicationLifecycleRecord alloc]
                initWithBundleIdentifier:self.activeRequest.bundleIdentifier];
        record.sceneIdentifier = sceneIdentifier;
        record.application = self.application;
        record.mainDisplaySceneManager = self.mainDisplaySceneManager;
        record.displayIdentity = self.displayIdentity;
        record.sceneEntity = self.sceneEntity;
        record.sceneHandle = self.sceneHandle;
        [self.lifecycleStore setRecord:record];
        [self appendEvent:@"cold-owner-lease-retained" details:@{
            @"sceneIdentifier": sceneIdentifier,
            @"entityToken": MFSceneSessionRuntimeObjectToken(
                record.sceneEntity
            ),
            @"handleToken": MFSceneSessionRuntimeObjectToken(
                record.sceneHandle
            ),
            @"leaseLifetime": @"bounded-per-bundle-lifecycle-record",
            @"lifecycleRecordCapacity": @(self.lifecycleStore.capacity)
        }];
    } else if ([self.sceneAcquisitionMode
            isEqualToString:@"hot-reuse-owner-lease"]) {
        MFApplicationLifecycleRecord *record =
            [self.lifecycleStore recordForBundleIdentifier:
                self.activeRequest.bundleIdentifier];
        [self appendEvent:@"hot-owner-lease-active" details:@{
            @"sceneIdentifier": record.sceneIdentifier ?: @"",
            @"entityToken": MFSceneSessionRuntimeObjectToken(
                record.sceneEntity
            ),
            @"handleToken": MFSceneSessionRuntimeObjectToken(
                record.sceneHandle
            )
        }];
    }
    [self appendEvent:@"presenter-ready" details:@{
        @"sceneAcquisitionMode": self.sceneAcquisitionMode ?: @"unknown",
        @"sceneIdentifier": sceneIdentifier,
        @"hostDetails": hostDetails ?: @{}
    }];
    NSMutableArray *ownerObjects = [NSMutableArray array];
    for (id object in @[
        self.application ?: NSNull.null,
        self.mainDisplaySceneManager ?: NSNull.null,
        self.displayIdentity ?: NSNull.null,
        self.sceneEntity ?: NSNull.null,
        self.sceneHandle ?: NSNull.null,
        sceneViewController ?: NSNull.null,
        self.workspace ?: NSNull.null,
        self.screen ?: NSNull.null,
        self.displayConfiguration ?: NSNull.null,
        self.workspaceRequest ?: NSNull.null,
        self.applicationContext ?: NSNull.null,
        self.applicationSceneTransitionContext ?: NSNull.null,
        self.transitionParameters ?: NSNull.null,
        self.processExecutionContext ?: NSNull.null,
        self.processIdentity ?: NSNull.null,
        self.processManager ?: NSNull.null,
        self.sceneDefinition ?: NSNull.null,
        self.sceneParameters ?: NSNull.null,
        self.launchTransaction ?: NSNull.null,
        self.updateSceneTransaction ?: NSNull.null,
        self.providerReturnedExecutionContext ?: NSNull.null
    ]) {
        if (object != NSNull.null) {
            [ownerObjects addObject:object];
        }
    }

    MFHostedSceneSessionIOS17 *session = [MFHostedSceneSessionIOS17 new];
    session.sessionIdentifier = NSUUID.UUID.UUIDString;
    session.bundleIdentifier = self.activeRequest.bundleIdentifier;
    session.phase = MFHostedSceneSessionPhaseReady;
    session.hostView = hostView;
    session.sceneEntity = self.sceneEntity;
    session.sceneHandle = self.sceneHandle;
    session.scene = scene;
    session.presentationManager = presentationManager;
    session.scenePresenter = presenter;
    session.sceneViewController = sceneViewController;
    session.sceneViewControllerRootView = sceneViewControllerRootView;
    session.nativeContentView = nativeContentView;
    session.sceneViewControllerInvalidated = NO;
    session.sceneIdentifier = sceneIdentifier;
    session.hostDetails = hostDetails ?: @{};
    session.events = [self.events copy];
    NSMutableDictionary<NSString *, id> *runtimeContracts =
        [MFSceneSessionRuntimeContracts(self.activeRequest.bundleIdentifier)
            mutableCopy];
    runtimeContracts[@"lifecycleStore"] =
        [self.lifecycleStore diagnosticSnapshot];
    runtimeContracts[@"targetOrientationPolicy"] =
        self.targetOrientationPolicy ?: @{};
    session.runtimeContracts = [runtimeContracts copy];
    session.ownerObjects = [ownerObjects copy];
    session.application = self.application;
    session.lifecycleStartedAt = self.startedAt;
    session.lifecycleSnapshots =
        [self.targetLifecycleSnapshots mutableCopy] ?:
            [NSMutableArray array];
    __weak MFHostedSceneSessionIOS17 *weakSession = session;
    for (NSNumber *delay in @[@0.5, @2.0]) {
        dispatch_after(dispatch_time(
            DISPATCH_TIME_NOW,
            (int64_t)(delay.doubleValue * NSEC_PER_SEC)
        ), dispatch_get_main_queue(), ^{
            MFHostedSceneSessionIOS17 *strongSession = weakSession;
            if (strongSession == nil ||
                strongSession.phase != MFHostedSceneSessionPhaseReady) {
                return;
            }
            [strongSession captureLifecycleSnapshotWithStage:
                [NSString stringWithFormat:@"ready-plus-%.1fs",
                                           delay.doubleValue]];
        });
    }
    [self finishWithSession:session error:nil];
}

@end
