#import "MFSceneSessionProviderIOS17.h"

#import "MFSmallWindowRequest.h"
#import "MFSmallWindowSceneDiscovery.h"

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
static NSString *const MFSceneSessionProviderTargetBundleIdentifier =
    @"com.tencent.xin";
static NSString *const MFSceneSessionProviderSourceBundleIdentifier =
    @"com.apple.Preferences";
static NSTimeInterval const MFSceneSessionPollInterval = 0.10;
static NSUInteger const MFSceneSessionMaximumBackgroundPolls = 50;

typedef CGRect (*MFSceneSessionRectGetterIMP)(id, SEL);
typedef void (*MFSceneSessionRectSetterIMP)(id, SEL, CGRect);

typedef NS_ERROR_ENUM(MFSceneSessionProviderErrorDomain,
                      MFSceneSessionProviderErrorCode) {
    MFSceneSessionProviderErrorUnsupportedRequest = 1,
    MFSceneSessionProviderErrorBusy,
    MFSceneSessionProviderErrorSceneUnavailable,
    MFSceneSessionProviderErrorInvalidSceneIdentifier,
    MFSceneSessionProviderErrorSceneIdentityMismatch,
    MFSceneSessionProviderErrorSceneNotLegacy,
    MFSceneSessionProviderErrorBackgroundTimeout,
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

static Method MFSceneSessionMethod(id target, NSString *selectorName) {
    return target == nil ? NULL : class_getInstanceMethod(
        object_getClass(target),
        NSSelectorFromString(selectorName)
    );
}

static NSString *MFSceneSessionMethodTypes(
    Class candidate,
    BOOL classMethod,
    NSString *selectorName
) {
    if (candidate == Nil) {
        return @"";
    }
    Method method = classMethod ?
        class_getClassMethod(candidate, NSSelectorFromString(selectorName)) :
        class_getInstanceMethod(candidate, NSSelectorFromString(selectorName));
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static BOOL MFSceneSessionHasExactMethod(
    Class candidate,
    BOOL classMethod,
    NSString *selectorName,
    NSString *types
) {
    return [MFSceneSessionMethodTypes(candidate, classMethod, selectorName)
        isEqualToString:types];
}

static BOOL MFSceneSessionHasAnyMethod(
    Class candidate,
    BOOL classMethod,
    NSString *selectorName,
    NSArray<NSString *> *types
) {
    NSString *actual = MFSceneSessionMethodTypes(
        candidate, classMethod, selectorName
    );
    return [types containsObject:actual];
}

static id MFSceneSessionObjectGetter(id target, NSString *selectorName) {
    Method method = MFSceneSessionMethod(target, selectorName);
    if (method == NULL || method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    char *returnType = method_copyReturnType(method);
    BOOL returnsObject = returnType != NULL &&
        (returnType[0] == '@' || returnType[0] == '#');
    free(returnType);
    if (!returnsObject) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    return sendObject(target, NSSelectorFromString(selectorName));
}

static id MFSceneSessionExactObjectGetter(
    id target,
    NSString *selectorName,
    NSString *types
) {
    if (target == nil || !MFSceneSessionHasExactMethod(
            [target class], NO, selectorName, types)) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    return sendObject(target, NSSelectorFromString(selectorName));
}

static id MFSceneSessionExactClassObjectGetter(
    Class candidate,
    NSString *selectorName,
    NSString *types
) {
    if (!MFSceneSessionHasExactMethod(candidate, YES, selectorName, types)) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (void *)objc_msgSend;
    return sendObject(candidate, NSSelectorFromString(selectorName));
}

static BOOL MFSceneSessionBoolGetter(
    id target,
    NSString *selectorName,
    BOOL *value
) {
    Method method = MFSceneSessionMethod(target, selectorName);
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

static BOOL MFSceneSessionSetInteger(
    id target,
    NSString *selectorName,
    NSInteger value
) {
    Method method = MFSceneSessionMethod(target, selectorName);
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

static NSString *MFSceneSessionObjectToken(id object) {
    return object == nil ? @"" : [NSString stringWithFormat:@"%p", object];
}

static NSString *MFSceneSessionClassName(id object) {
    return object == nil ? @"" : NSStringFromClass([object class]);
}

static id MFSceneSessionManager(void) {
    return MFSceneSessionExactClassObjectGetter(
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
    if (manager == nil || !MFSceneSessionHasExactMethod(
            [manager class], NO, @"sceneWithIdentifier:", @"@24@0:8@16")) {
        return nil;
    }
    id (*sendObject)(id, SEL, id) = (void *)objc_msgSend;
    return sendObject(manager,
                      NSSelectorFromString(@"sceneWithIdentifier:"),
                      identifier);
}

static BOOL MFSceneSessionValidateSourceScene(
    id scene,
    NSString **identifier,
    NSError **error
) {
    id value = MFSceneSessionObjectGetter(scene, @"identifier");
    if (![value isKindOfClass:NSString.class] || [value length] == 0) {
        if (error != NULL) {
            *error = MFSceneSessionError(
                MFSceneSessionProviderErrorInvalidSceneIdentifier,
                @"The Settings FBScene did not provide a string identifier."
            );
        }
        return NO;
    }
    id resolvedScene = MFSceneSessionResolveIdentifier(value);
    if (resolvedScene != scene) {
        if (error != NULL) {
            *error = MFSceneSessionError(
                MFSceneSessionProviderErrorSceneIdentityMismatch,
                @"FBSceneManager did not resolve the Settings identifier back to the same Scene."
            );
        }
        return NO;
    }
    BOOL legacy = NO;
    if (!MFSceneSessionBoolGetter(scene, @"_isLegacy", &legacy) || !legacy) {
        if (error != NULL) {
            *error = MFSceneSessionError(
                MFSceneSessionProviderErrorSceneNotLegacy,
                @"The Settings Scene did not pass the validated legacy background gate."
            );
        }
        return NO;
    }
    if (identifier != NULL) {
        *identifier = [value copy];
    }
    return YES;
}

static NSDictionary<NSString *, id> *MFSceneSessionSourceStateSnapshot(
    NSString *identifier
) {
    id scene = MFSceneSessionResolveIdentifier(identifier);
    id settings = MFSceneSessionObjectGetter(scene, @"settings");
    BOOL legacy = NO;
    BOOL foreground = NO;
    BOOL legacyReadable = MFSceneSessionBoolGetter(scene, @"_isLegacy", &legacy);
    BOOL foregroundReadable = MFSceneSessionBoolGetter(
        settings,
        @"isForeground",
        &foreground
    );
    return @{
        @"sceneAvailable": @(scene != nil),
        @"sceneClass": MFSceneSessionClassName(scene),
        @"sceneToken": MFSceneSessionObjectToken(scene),
        @"sceneIdentifier": identifier ?: @"",
        @"legacyReadable": @(legacyReadable),
        @"legacy": @(legacy),
        @"foregroundReadable": @(foregroundReadable),
        @"foreground": @(foreground)
    };
}

static NSDictionary<NSString *, id> *MFSceneSessionMethodContract(
    Class candidate,
    BOOL classMethod,
    NSString *selectorName,
    NSString *requiredTypes
) {
    NSString *actualTypes = MFSceneSessionMethodTypes(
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

static NSDictionary<NSString *, id> *MFSceneSessionRuntimeContracts(void) {
    Class coordinatorClass = NSClassFromString(@"SBSceneManagerCoordinator");
    Class mainDisplayClass = NSClassFromString(@"SBMainDisplaySceneManager");
    Class entityClass = NSClassFromString(@"SBDeviceApplicationSceneEntity");
    Class handleClass = NSClassFromString(@"SBDeviceApplicationSceneHandle");
    Class applicationControllerClass = NSClassFromString(@"SBApplicationController");
    return @{
        @"implementation": @"verified-workspace-process-update-transaction-owner-chain",
        @"packageVersion": @"0.7.42",
        @"runtimeEvidence": @"MeiFlow-0.7.40-schema36-and-0.7.41-schema37",
        @"referencePackage": @"TrollOpenJB-1.3.7",
        @"ownerInputContractComplete": @YES,
        @"targetBundleIdentifier": MFSceneSessionProviderTargetBundleIdentifier,
        @"sourceBackgroundGateBundleIdentifier":
            MFSceneSessionProviderSourceBundleIdentifier,
        @"generatingNewPrimarySceneIfRequired": @NO,
        @"sceneHandleProviderRole": @"SBMainDisplaySceneManager-instance",
        @"targetSceneReadiness": @"same-handle-update-transaction-completion",
        @"directFrontBoardSceneFactoryUsed": @YES,
        @"frontBoardSceneFactoryOwnership":
            @"only after system entity handle, workspace context, process identity, and mutable parameters are complete",
        @"directFrontBoardSceneDestroyUsed": @NO,
        @"ownerSceneCleanupPolicy": @"system-owned-scene-retained",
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

static BOOL MFSceneSessionSendVoidExact(
    id target,
    NSString *selectorName,
    NSError **error
) {
    if (target == nil || !MFSceneSessionHasExactMethod(
            [target class], NO, selectorName, @"v16@0:8")) {
        if (error != NULL) {
            *error = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorCloseFailed,
                @"A presenter cleanup selector did not match its verified ABI.",
                @{
                    @"receiverClass": MFSceneSessionClassName(target),
                    @"selector": selectorName,
                    @"actualTypes": target == nil ? @"" :
                        MFSceneSessionMethodTypes(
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

@interface MFHostedSceneSessionIOS17 : NSObject <MFHostedSceneSession>

@property (nonatomic, copy, readwrite) NSString *sessionIdentifier;
@property (nonatomic, copy, readwrite) NSString *bundleIdentifier;
@property (nonatomic, assign, readwrite) MFHostedSceneSessionPhase phase;
@property (nonatomic, strong, readwrite) UIView *hostView;
@property (nonatomic, strong) id sceneEntity;
@property (nonatomic, strong) id sceneHandle;
@property (nonatomic, strong) id scene;
@property (nonatomic, strong) id presentationManager;
@property (nonatomic, strong) id scenePresenter;
@property (nonatomic, copy) NSString *sceneIdentifier;
@property (nonatomic, copy) NSDictionary<NSString *, id> *hostDetails;
@property (nonatomic, copy) NSArray<NSDictionary<NSString *, id> *> *events;
@property (nonatomic, copy) NSDictionary<NSString *, id> *runtimeContracts;
@property (nonatomic, copy) NSArray *ownerObjects;

@end

@implementation MFHostedSceneSessionIOS17

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"sessionIdentifier": self.sessionIdentifier ?: @"",
        @"bundleIdentifier": self.bundleIdentifier ?: @"",
        @"phase": @(self.phase),
        @"sceneIdentifier": self.sceneIdentifier ?: @"",
        @"entityClass": MFSceneSessionClassName(self.sceneEntity),
        @"entityToken": MFSceneSessionObjectToken(self.sceneEntity),
        @"handleClass": MFSceneSessionClassName(self.sceneHandle),
        @"handleToken": MFSceneSessionObjectToken(self.sceneHandle),
        @"sceneClass": MFSceneSessionClassName(self.scene),
        @"sceneToken": MFSceneSessionObjectToken(self.scene),
        @"presentationManagerClass":
            MFSceneSessionClassName(self.presentationManager),
        @"scenePresenterClass": MFSceneSessionClassName(self.scenePresenter),
        @"hostClass": MFSceneSessionClassName(self.hostView),
        @"hostBounds": self.hostView == nil ? @"" :
            NSStringFromCGRect(self.hostView.bounds),
        @"hostWindowAttached": @(self.hostView.window != nil),
        @"ownerObjectCount": @(self.ownerObjects.count),
        @"hostDetails": self.hostDetails ?: @{},
        @"events": self.events ?: @[],
        @"runtimeContracts": self.runtimeContracts ?: @{}
    };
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
    NSError *closeError = nil;
    NSError *stepError = nil;
    if (!MFSceneSessionSendVoidExact(
            self.scenePresenter, @"deactivate", &stepError)) {
        closeError = stepError;
    }
    stepError = nil;
    if (!MFSceneSessionSendVoidExact(
            self.scenePresenter, @"invalidate", &stepError) &&
        closeError == nil) {
        closeError = stepError;
    }

    self.hostView = nil;
    self.scenePresenter = nil;
    self.presentationManager = nil;
    self.scene = nil;
    self.sceneHandle = nil;
    self.sceneEntity = nil;
    self.ownerObjects = nil;
    self.phase = closeError == nil ?
        MFHostedSceneSessionPhaseClosed : MFHostedSceneSessionPhaseFailed;
    if (completion != nil) {
        dispatch_async(dispatch_get_main_queue(), ^{ completion(closeError); });
    }
}

@end

static BOOL MFSceneSessionCreatePresenterHostView(
    id scene,
    NSString *sceneIdentifier,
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
        presentationManager = MFSceneSessionExactObjectGetter(
            scene, @"uiPresentationManager", @"@16@0:8");
        if (presentationManager == nil || !MFSceneSessionHasExactMethod(
                [presentationManager class], NO,
                @"createPresenterWithIdentifier:", @"@24@0:8@16")) {
            if (error != NULL) {
                *error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorPresenterUnavailable,
                    @"The target Scene did not expose the verified presentation manager contract.",
                    @{
                        @"sceneClass": MFSceneSessionClassName(scene),
                        @"managerClass":
                            MFSceneSessionClassName(presentationManager),
                        @"createPresenterTypes": presentationManager == nil ?
                            @"" : MFSceneSessionMethodTypes(
                                [presentationManager class], NO,
                                @"createPresenterWithIdentifier:")
                    }
                );
            }
            return NO;
        }

        id (*sendObjectWithObject)(id, SEL, id) = (void *)objc_msgSend;
        presenter = sendObjectWithObject(
            presentationManager,
            NSSelectorFromString(@"createPresenterWithIdentifier:"),
            sceneIdentifier
        );
        BOOL presenterContractComplete = presenter != nil &&
            MFSceneSessionHasExactMethod(
                [presenter class], NO,
                @"modifyPresentationContext:", @"v24@0:8@?16") &&
            MFSceneSessionHasExactMethod(
                [presenter class], NO, @"activate", @"v16@0:8") &&
            MFSceneSessionHasExactMethod(
                [presenter class], NO, @"presentationView", @"@16@0:8") &&
            MFSceneSessionHasExactMethod(
                [presenter class], NO, @"deactivate", @"v16@0:8") &&
            MFSceneSessionHasExactMethod(
                [presenter class], NO, @"invalidate", @"v16@0:8");
        if (!presenterContractComplete) {
            if (error != NULL) {
                *error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorPresenterUnavailable,
                    @"The created Scene presenter did not match the verified lifecycle ABI.",
                    @{
                        @"presenterClass": MFSceneSessionClassName(presenter),
                        @"modifyTypes": presenter == nil ? @"" :
                            MFSceneSessionMethodTypes(
                                [presenter class], NO,
                                @"modifyPresentationContext:"),
                        @"activateTypes": presenter == nil ? @"" :
                            MFSceneSessionMethodTypes(
                                [presenter class], NO, @"activate"),
                        @"presentationViewTypes": presenter == nil ? @"" :
                            MFSceneSessionMethodTypes(
                                [presenter class], NO, @"presentationView")
                    }
                );
            }
            MFSceneSessionDestroyPresenter(presenter);
            return NO;
        }

        __block BOOL appearanceStyleSet = NO;
        void (^contextMutation)(id) = ^(id context) {
            appearanceStyleSet = MFSceneSessionSetInteger(
                context, @"setAppearanceStyle:", 2);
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
                        @"viewClass": MFSceneSessionClassName(presentationView),
                        @"viewBounds": [presentationView isKindOfClass:UIView.class] ?
                            NSStringFromCGRect([presentationView bounds]) : @""
                    }
                );
            }
            MFSceneSessionDestroyPresenter(presenter);
            return NO;
        }
        hostView = presentationView;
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
            @"managerClass": MFSceneSessionClassName(presentationManager),
            @"presenterClass": MFSceneSessionClassName(presenter),
            @"presentationViewClass": MFSceneSessionClassName(hostView),
            @"presentationViewBounds": NSStringFromCGRect(hostView.bounds),
            @"presentationViewInitiallyAttached": @(hostView.window != nil),
            @"appearanceStyle": @2
        };
    }
    return YES;
}

static BOOL MFSceneSessionBuildSceneInputs(
    id sceneHandle,
    id transitionParameters,
    id processIdentity,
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
        MFSceneSessionHasExactMethod(
            [sceneHandle class], NO, @"sceneIdentifier", @"@16@0:8") &&
        MFSceneSessionHasExactMethod(
            definitionClass, YES, @"definition", @"@16@0:8") &&
        MFSceneSessionHasExactMethod(
            identityClass, YES, @"identityForIdentifier:", @"@24@0:8@16") &&
        MFSceneSessionHasExactMethod(
            clientIdentityClass, YES, @"identityForProcessIdentity:",
            @"@24@0:8@16") &&
        MFSceneSessionHasExactMethod(
            specificationClass, YES, @"specification", @"@16@0:8") &&
        MFSceneSessionHasExactMethod(
            definitionClass, NO, @"setIdentity:", @"v24@0:8@16") &&
        MFSceneSessionHasExactMethod(
            definitionClass, NO, @"setClientIdentity:", @"v24@0:8@16") &&
        MFSceneSessionHasExactMethod(
            definitionClass, NO, @"setSpecification:", @"v24@0:8@16") &&
        MFSceneSessionHasExactMethod(
            [transitionParameters class], NO, @"mutableCopy", @"@16@0:8") &&
        MFSceneSessionHasExactMethod(
            [transitionParameters class], NO, @"updateSettingsWithBlock:",
            @"v24@0:8@?16") &&
        MFSceneSessionHasExactMethod(
            [transitionParameters class], NO, @"settings", @"@16@0:8") &&
        MFSceneSessionHasExactMethod(
            screenClass, YES, @"mainScreen", @"@16@0:8") &&
        MFSceneSessionHasExactMethod(
            screenClass, NO, @"bounds", rectGetterTypes) &&
        MFSceneSessionHasExactMethod(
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
    __block NSUInteger updateInvocationCount = 0;
    __block BOOL updateRanOnMainThread = NO;
    __block BOOL mutableSettingsContractComplete = NO;
    __block CGRect updatedFrame = CGRectZero;
    __block id updatedDisplayConfiguration = nil;
    @try {
        mutableParameters = MFSceneSessionExactObjectGetter(
            transitionParameters, @"mutableCopy", @"@16@0:8"
        );
        screen = MFSceneSessionExactClassObjectGetter(
            screenClass, @"mainScreen", @"@16@0:8"
        );
        Method boundsMethod = class_getInstanceMethod(
            screenClass, NSSelectorFromString(@"bounds")
        );
        MFSceneSessionRectGetterIMP boundsIMP =
            (MFSceneSessionRectGetterIMP)method_getImplementation(boundsMethod);
        targetFrame = boundsIMP(screen, NSSelectorFromString(@"bounds"));
        displayConfiguration = MFSceneSessionExactObjectGetter(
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
            BOOL contractsComplete = MFSceneSessionHasExactMethod(
                    settingsClass, NO, @"frame", rectGetterTypes) &&
                MFSceneSessionHasExactMethod(
                    settingsClass, NO, @"setFrame:", rectSetterTypes) &&
                MFSceneSessionHasAnyMethod(
                    settingsClass, NO, @"displayConfiguration", @[
                        @"@16@0:8",
                        @"@\"FBSDisplayConfiguration\"16@0:8"
                    ]) &&
                MFSceneSessionHasAnyMethod(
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
        assignedSettings = MFSceneSessionExactObjectGetter(
            mutableParameters, @"settings", @"@16@0:8"
        );
        if (updateInvocationCount != 1 || !updateRanOnMainThread ||
            !mutableSettingsContractComplete ||
            !CGRectEqualToRect(updatedFrame, targetFrame) ||
            updatedDisplayConfiguration != displayConfiguration ||
            assignedSettings == nil) {
            if (error != NULL) {
                *error = MFSceneSessionError(
                    MFSceneSessionProviderErrorSceneTransactionFailed,
                    @"The mutable Scene settings did not retain the verified display geometry."
                );
            }
            return NO;
        }

        NSString *sceneIdentifier = MFSceneSessionExactObjectGetter(
            sceneHandle, @"sceneIdentifier", @"@16@0:8"
        );
        definition = MFSceneSessionExactClassObjectGetter(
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
        specification = MFSceneSessionExactClassObjectGetter(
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
            MFSceneSessionObjectGetter(definition, @"identity") == identity &&
            MFSceneSessionObjectGetter(definition, @"clientIdentity") ==
                clientIdentity &&
            MFSceneSessionObjectGetter(definition, @"specification") ==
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
                @"displayConfigurationClass":
                    MFSceneSessionClassName(displayConfiguration),
                @"definitionClass": MFSceneSessionClassName(definition),
                @"parametersClass":
                    MFSceneSessionClassName(mutableParameters)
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

@interface MFSceneSessionProviderIOS17 ()

@property (nonatomic, copy, nullable) NSString *activeToken;
@property (nonatomic, strong, nullable) MFSmallWindowRequest *activeRequest;
@property (nonatomic, copy, nullable) MFSceneSessionPreparationCompletion completion;
@property (nonatomic, strong, nullable) id sourceScene;
@property (nonatomic, copy, nullable) NSString *sourceSceneIdentifier;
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
@property (nonatomic, strong, nullable) id updateSceneTransaction;
@property (nonatomic, strong, nullable) id providerReturnedExecutionContext;
@property (nonatomic, assign) BOOL processLaunchIssued;
@property (nonatomic, assign) BOOL launchCompletionReceived;
@property (nonatomic, assign) BOOL updateCompletionReceived;
@property (nonatomic, strong) NSMutableArray<NSDictionary<NSString *, id> *> *events;
@property (nonatomic, strong, nullable) NSDate *startedAt;

- (void)beginVerifiedLaunchChainWithToken:(NSString *)token;
- (void)beginUpdateSceneTransactionWithToken:(NSString *)token;
- (void)finishReadyScene:(id)scene token:(NSString *)token;

@end

@implementation MFSceneSessionProviderIOS17

- (void)appendEvent:(NSString *)stage details:(NSDictionary *)details {
    if (self.events == nil) {
        self.events = [NSMutableArray array];
    }
    NSMutableDictionary<NSString *, id> *event = [@{
        @"capturedAt": [NSDate date],
        @"offsetSeconds": self.startedAt == nil ? @0 :
            @(-[self.startedAt timeIntervalSinceNow]),
        @"stage": stage ?: @"unknown",
        @"sourceState": MFSceneSessionSourceStateSnapshot(
            self.sourceSceneIdentifier
        )
    } mutableCopy];
    [event addEntriesFromDictionary:details ?: @{}];
    [self.events addObject:[event copy]];
    if (self.events.count > 30) {
        [self.events removeObjectAtIndex:0];
    }
}

- (void)clearPreparationState {
    self.completion = nil;
    self.activeToken = nil;
    self.activeRequest = nil;
    self.sourceScene = nil;
    self.sourceSceneIdentifier = nil;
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
    self.processLaunchIssued = NO;
    self.launchCompletionReceived = NO;
    self.updateCompletionReceived = NO;
    self.events = nil;
    self.startedAt = nil;
}

- (void)finishWithSession:(id<MFHostedSceneSession>)session
                     error:(NSError *)error {
    MFSceneSessionPreparationCompletion completion = self.completion;
    NSArray<NSDictionary<NSString *, id> *> *events = [self.events copy];
    NSDictionary<NSString *, id> *contracts = MFSceneSessionRuntimeContracts();
    NSError *diagnosticError = error == nil ? nil :
        MFSceneSessionErrorByAddingDiagnostics(error, events, contracts);
    [self clearPreparationState];
    if (completion != nil) {
        completion(session, diagnosticError);
    }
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
    if (![request.bundleIdentifier
            isEqualToString:MFSceneSessionProviderTargetBundleIdentifier]) {
        completion(nil, MFSceneSessionError(
            MFSceneSessionProviderErrorUnsupportedRequest,
            @"The 0.7.42 system-owner adapter only accepts the WeChat functional test."
        ));
        return;
    }

    id sourceScene = [MFSmallWindowSceneDiscovery
        sceneForBundleIdentifier:MFSceneSessionProviderSourceBundleIdentifier
                 requiringLayers:NO];
    if (sourceScene == nil) {
        completion(nil, MFSceneSessionError(
            MFSceneSessionProviderErrorSceneUnavailable,
            @"The Settings Scene required by the background safety gate is unavailable."
        ));
        return;
    }
    NSString *sourceIdentifier = nil;
    NSError *validationError = nil;
    if (!MFSceneSessionValidateSourceScene(
            sourceScene, &sourceIdentifier, &validationError)) {
        completion(nil, validationError);
        return;
    }

    self.activeToken = NSUUID.UUID.UUIDString;
    self.activeRequest = request;
    self.completion = completion;
    self.sourceScene = sourceScene;
    self.sourceSceneIdentifier = sourceIdentifier;
    self.events = [NSMutableArray array];
    self.startedAt = [NSDate date];
    [self appendEvent:@"waiting-for-settings-background" details:@{}];
    [self waitForBackgroundWithToken:self.activeToken pollIndex:0];
}

- (void)waitForBackgroundWithToken:(NSString *)token
                         pollIndex:(NSUInteger)pollIndex {
    if (![self.activeToken isEqualToString:token]) {
        return;
    }
    id sourceScene = MFSceneSessionResolveIdentifier(
        self.sourceSceneIdentifier
    );
    id settings = MFSceneSessionObjectGetter(sourceScene, @"settings");
    BOOL legacy = NO;
    BOOL foreground = YES;
    BOOL valid = sourceScene == self.sourceScene &&
        MFSceneSessionBoolGetter(sourceScene, @"_isLegacy", &legacy) && legacy &&
        MFSceneSessionBoolGetter(settings, @"isForeground", &foreground);
    if (valid && !foreground) {
        [self appendEvent:@"background-gate-passed" details:@{
            @"pollIndex": @(pollIndex)
        }];
        [self beginOwnerChainWithToken:token];
        return;
    }
    if (pollIndex + 1 >= MFSceneSessionMaximumBackgroundPolls) {
        [self finishWithSession:nil error:MFSceneSessionError(
            MFSceneSessionProviderErrorBackgroundTimeout,
            @"Return to the Home Screen before the five-second background gate expires."
        )];
        return;
    }
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(MFSceneSessionPollInterval * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        [self waitForBackgroundWithToken:token pollIndex:pollIndex + 1];
    });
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
    @try {
        id applicationController = MFSceneSessionExactClassObjectGetter(
            applicationControllerClass, @"sharedInstance", @"@16@0:8");
        if (applicationController == nil || !MFSceneSessionHasExactMethod(
                [applicationController class], NO,
                @"applicationWithBundleIdentifier:", @"@24@0:8@16")) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorApplicationUnavailable,
                @"SBApplicationController did not expose the verified WeChat lookup contract."
            );
        }
        if (error == nil) {
            id (*sendObjectWithObject)(id, SEL, id) = (void *)objc_msgSend;
            self.application = sendObjectWithObject(
                applicationController,
                NSSelectorFromString(@"applicationWithBundleIdentifier:"),
                MFSceneSessionProviderTargetBundleIdentifier
            );
            id applicationBundleIdentifier =
                MFSceneSessionExactObjectGetter(
                    self.application, @"bundleIdentifier", @"@16@0:8");
            if (self.application == nil ||
                ![applicationBundleIdentifier isEqualToString:
                    MFSceneSessionProviderTargetBundleIdentifier]) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorApplicationUnavailable,
                    @"SpringBoard did not return the verified WeChat SBApplication.",
                    @{
                        @"applicationClass": MFSceneSessionClassName(
                            self.application),
                        @"actualBundleIdentifier":
                            [applicationBundleIdentifier
                                isKindOfClass:NSString.class] ?
                                applicationBundleIdentifier : @""
                    }
                );
            }
        }
        if (error == nil) {
            self.mainDisplaySceneManager =
                MFSceneSessionExactClassObjectGetter(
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
                    @"The main-display Scene manager did not match the 0.7.8 contract.",
                    @{
                        @"managerClass": MFSceneSessionClassName(
                            self.mainDisplaySceneManager)
                    }
                );
            }
        }
        if (error == nil) {
            id externalHandles = MFSceneSessionExactObjectGetter(
                self.mainDisplaySceneManager,
                @"externalApplicationSceneHandles",
                @"@16@0:8"
            );
            if (![externalHandles conformsToProtocol:
                    @protocol(NSFastEnumeration)]) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorOwnerObjectUnavailable,
                    @"The main-display manager did not expose the verified external handle set.",
                    @{
                        @"externalHandlesClass":
                            MFSceneSessionClassName(externalHandles),
                        @"actualTypes": MFSceneSessionMethodTypes(
                            [self.mainDisplaySceneManager class], NO,
                            @"externalApplicationSceneHandles")
                    }
                );
            } else {
                NSString *targetPrefix = [NSString stringWithFormat:
                    @"sceneID:%@-",
                    MFSceneSessionProviderTargetBundleIdentifier];
                NSString *existingTargetIdentifier = nil;
                NSUInteger handleCount = 0;
                for (id handle in externalHandles) {
                    handleCount += 1;
                    id existingScene = MFSceneSessionExactObjectGetter(
                        handle, @"sceneIfExists", @"@16@0:8");
                    id existingIdentifier = MFSceneSessionObjectGetter(
                        existingScene, @"identifier");
                    if ([existingIdentifier isKindOfClass:NSString.class] &&
                        [existingIdentifier hasPrefix:targetPrefix]) {
                        existingTargetIdentifier = existingIdentifier;
                        break;
                    }
                }
                [self appendEvent:@"external-handles-checked" details:@{
                    @"externalHandlesClass":
                        MFSceneSessionClassName(externalHandles),
                    @"externalHandleCount": @(handleCount),
                    @"existingTargetSceneIdentifier":
                        existingTargetIdentifier ?: @""
                }];
                if (existingTargetIdentifier.length > 0) {
                    error = MFSceneSessionErrorWithContext(
                        MFSceneSessionProviderErrorOwnerContractUnavailable,
                        @"The 0.7.42 functional test only enables the verified cold owner branch; remove WeChat from the app switcher first.",
                        @{
                            @"existingTargetSceneIdentifier":
                                existingTargetIdentifier
                        }
                    );
                }
            }
        }
        if (error == nil) {
            self.displayIdentity = MFSceneSessionExactObjectGetter(
                self.mainDisplaySceneManager,
                @"displayIdentity",
                @"@16@0:8"
            );
            if (self.displayIdentity == nil ||
                ![self.displayIdentity isKindOfClass:
                    NSClassFromString(@"FBSDisplayIdentity")]) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorOwnerObjectUnavailable,
                    @"The main-display identity did not match the 0.7.8 contract.",
                    @{
                        @"displayIdentityClass": MFSceneSessionClassName(
                            self.displayIdentity)
                    }
                );
            }
        }
        if (error == nil && !MFSceneSessionHasExactMethod(
                entityClass, NO, initializerName,
                @"@44@0:8@16B24@28@36")) {
            error = MFSceneSessionErrorWithContext(
                MFSceneSessionProviderErrorOwnerContractUnavailable,
                @"The full system-owner Scene entity initializer ABI changed.",
                @{
                    @"actualTypes": MFSceneSessionMethodTypes(
                        entityClass, NO, initializerName)
                }
            );
        }
        if (error == nil) {
            id allocatedEntity = [entityClass alloc];
            id (*sendInitializer)(id, SEL, id, BOOL, id, id) =
                (void *)objc_msgSend;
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
        if (error == nil) {
            self.sceneHandle = MFSceneSessionExactObjectGetter(
                self.sceneEntity, @"sceneHandle", @"@16@0:8");
            BOOL handleMatches = self.sceneHandle != nil &&
                [self.sceneHandle isKindOfClass:
                    NSClassFromString(@"SBDeviceApplicationSceneHandle")];
            if (!handleMatches || !MFSceneSessionHasExactMethod(
                    [self.sceneHandle class], NO,
                    @"sceneIfExists", @"@16@0:8")) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorSceneHandleUnavailable,
                    @"The system-owner entity did not return the verified Scene handle.",
                    @{
                        @"entityClass": MFSceneSessionClassName(
                            self.sceneEntity),
                        @"handleClass": MFSceneSessionClassName(
                            self.sceneHandle),
                        @"sceneIfExistsTypes": self.sceneHandle == nil ? @"" :
                            MFSceneSessionMethodTypes(
                                [self.sceneHandle class], NO,
                                @"sceneIfExists")
                    }
                );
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

    [self appendEvent:@"owner-chain-created" details:@{
        @"applicationClass": MFSceneSessionClassName(self.application),
        @"applicationToken": MFSceneSessionObjectToken(self.application),
        @"generatingNewPrimarySceneIfRequired": @NO,
        @"sceneHandleProviderClass":
            MFSceneSessionClassName(self.mainDisplaySceneManager),
        @"sceneHandleProviderToken":
            MFSceneSessionObjectToken(self.mainDisplaySceneManager),
        @"displayIdentityClass": MFSceneSessionClassName(self.displayIdentity),
        @"displayIdentityToken": MFSceneSessionObjectToken(self.displayIdentity),
        @"entityClass": MFSceneSessionClassName(self.sceneEntity),
        @"entityToken": MFSceneSessionObjectToken(self.sceneEntity),
        @"handleClass": MFSceneSessionClassName(self.sceneHandle),
        @"handleToken": MFSceneSessionObjectToken(self.sceneHandle)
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
        self.workspace = MFSceneSessionExactClassObjectGetter(
            workspaceClass, @"sharedInstanceIfExists", @"@16@0:8"
        );
        self.screen = MFSceneSessionExactClassObjectGetter(
            UIScreen.class, @"mainScreen", @"@16@0:8"
        );
        self.displayConfiguration = MFSceneSessionExactObjectGetter(
            self.screen, @"displayConfiguration", @"@16@0:8"
        );
        if (self.workspace == nil || self.screen == nil ||
            self.displayConfiguration == nil ||
            !MFSceneSessionHasExactMethod(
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
            self.applicationContext = MFSceneSessionExactObjectGetter(
                self.workspaceRequest, @"applicationContext", @"@16@0:8"
            );
            id requestDisplayIdentity = MFSceneSessionExactObjectGetter(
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
                            MFSceneSessionClassName(self.workspaceRequest),
                        @"applicationContextClass":
                            MFSceneSessionClassName(self.applicationContext),
                        @"displayIdentityMatches": @(
                            requestDisplayIdentity == self.displayIdentity
                        )
                    }
                );
            }
        }

        Class handleClass = [self.sceneHandle class];
        NSString *applicationContextHelper =
            @"_createApplicationSceneTransitionContextFromContext:entity:";
        NSString *parametersHelper =
            @"_createParametersFromTransitionContext:entity:";
        NSString *processContextHelper =
            @"_createProcessExecutionContextFromContext:entity:";
        if (error == nil &&
            (!MFSceneSessionHasExactMethod(
                handleClass, NO, applicationContextHelper, @"@32@0:8@16@24") ||
             !MFSceneSessionHasExactMethod(
                handleClass, NO, parametersHelper, @"@32@0:8@16@24") ||
             !MFSceneSessionHasExactMethod(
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
            id actions = MFSceneSessionObjectGetter(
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
            id scene = MFSceneSessionExactObjectGetter(
                self.sceneHandle, @"sceneIfExists", @"@16@0:8"
            );
            if (self.applicationSceneTransitionContext == nil ||
                actions != nil || self.transitionParameters == nil ||
                self.processExecutionContext == nil || scene != nil) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorTransitionContextUnavailable,
                    @"The prelaunch transition helpers did not produce the verified cold-state objects.",
                    @{
                        @"transitionContextClass": MFSceneSessionClassName(
                            self.applicationSceneTransitionContext),
                        @"actionsClass": MFSceneSessionClassName(actions),
                        @"parametersClass": MFSceneSessionClassName(
                            self.transitionParameters),
                        @"processContextClass": MFSceneSessionClassName(
                            self.processExecutionContext),
                        @"sceneClass": MFSceneSessionClassName(scene)
                    }
                );
            }
        }

        Class processIdentityClass = NSClassFromString(@"RBSProcessIdentity");
        if (error == nil && !MFSceneSessionHasExactMethod(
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
                MFSceneSessionProviderTargetBundleIdentifier
            );
            if (self.processIdentity == nil ||
                ![self.processIdentity isKindOfClass:processIdentityClass]) {
                error = MFSceneSessionError(
                    MFSceneSessionProviderErrorProcessIdentityUnavailable,
                    @"The WeChat process identity factory returned an unexpected object."
                );
            }
        }

        Class processManagerClass = NSClassFromString(@"FBProcessManager");
        if (error == nil &&
            (!MFSceneSessionHasExactMethod(
                processManagerClass, YES, @"sharedInstanceIfExists",
                @"@16@0:8") ||
             !MFSceneSessionHasExactMethod(
                processManagerClass, YES, @"sharedInstance", @"@16@0:8") ||
             !MFSceneSessionHasExactMethod(
                processManagerClass, NO, @"processForIdentity:",
                @"@24@0:8@16") ||
             !MFSceneSessionHasExactMethod(
                processManagerClass, NO, @"launchProcessWithContext:",
                @"Vv24@0:8@16"))) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorProcessLaunchFailed,
                @"The verified FrontBoard process manager ABI is unavailable."
            );
        }
        if (error == nil) {
            id processManagerIfExists = MFSceneSessionExactClassObjectGetter(
                processManagerClass,
                @"sharedInstanceIfExists",
                @"@16@0:8"
            );
            self.processManager = MFSceneSessionExactClassObjectGetter(
                processManagerClass, @"sharedInstance", @"@16@0:8"
            );
            id (*processForIdentity)(id, SEL, id) = (void *)objc_msgSend;
            id existingProcess = processForIdentity(
                self.processManager,
                NSSelectorFromString(@"processForIdentity:"),
                self.processIdentity
            );
            if (processManagerIfExists == nil ||
                self.processManager != processManagerIfExists ||
                existingProcess != nil) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorProcessLaunchFailed,
                    @"The process manager did not satisfy the verified cold WeChat gate.",
                    @{
                        @"singletonMatches": @(
                            self.processManager == processManagerIfExists
                        ),
                        @"existingProcessClass":
                            MFSceneSessionClassName(existingProcess)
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

        Class sceneManagerClass = NSClassFromString(@"FBSceneManager");
        if (error == nil &&
            (!MFSceneSessionHasExactMethod(
                sceneManagerClass, YES, @"sharedInstance", @"@16@0:8") ||
             !MFSceneSessionHasExactMethod(
                sceneManagerClass, NO,
                @"createSceneWithDefinition:initialParameters:",
                @"@32@0:8@16@24"))) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorSceneTransactionFailed,
                @"The owner-bound FrontBoard Scene factory ABI is unavailable."
            );
        }
        if (error == nil) {
            id sceneManager = MFSceneSessionExactClassObjectGetter(
                sceneManagerClass, @"sharedInstance", @"@16@0:8"
            );
            id (*createScene)(id, SEL, id, id) = (void *)objc_msgSend;
            id returnedTransaction = createScene(
                sceneManager,
                NSSelectorFromString(
                    @"createSceneWithDefinition:initialParameters:"
                ),
                self.sceneDefinition,
                self.sceneParameters
            );
            id scene = MFSceneSessionExactObjectGetter(
                self.sceneHandle, @"sceneIfExists", @"@16@0:8"
            );
            if (returnedTransaction != nil || scene != nil) {
                error = MFSceneSessionErrorWithContext(
                    MFSceneSessionProviderErrorSceneTransactionFailed,
                    @"The Scene factory left the schema 37 owner-handoff branch.",
                    @{
                        @"returnedTransactionClass":
                            MFSceneSessionClassName(returnedTransaction),
                        @"sceneClass": MFSceneSessionClassName(scene)
                    }
                );
            }
        }

        Class launchClass = NSClassFromString(
            @"FBApplicationProcessLaunchTransaction"
        );
        if (error == nil &&
            (!MFSceneSessionHasExactMethod(
                launchClass, NO,
                @"initWithProcessIdentity:executionContextProvider:",
                @"@32@0:8@16@?24") ||
             !MFSceneSessionHasExactMethod(
                launchClass, NO, @"setCompletionBlock:", @"v24@0:8@?16") ||
             !MFSceneSessionHasExactMethod(
                launchClass, NO, @"begin", @"v16@0:8"))) {
            error = MFSceneSessionError(
                MFSceneSessionProviderErrorProcessLaunchFailed,
                @"The verified process launch transaction ABI is unavailable."
            );
        }
        if (error == nil) {
            __weak typeof(self) weakSelf = self;
            id (^executionContextProvider)(void) = [^id{
                __strong typeof(weakSelf) self = weakSelf;
                if (self == nil ||
                    ![self.activeToken isEqualToString:token]) {
                    return nil;
                }
                if (self.processLaunchIssued) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        __strong typeof(weakSelf) self = weakSelf;
                        if (self != nil &&
                            [self.activeToken isEqualToString:token]) {
                            [self finishWithSession:nil error:
                                MFSceneSessionError(
                                    MFSceneSessionProviderErrorProcessLaunchFailed,
                                    @"The process execution context provider ran more than once."
                                )];
                        }
                    });
                    return nil;
                }
                self.processLaunchIssued = YES;
                id (*createProcessContext)(id, SEL, id, id) =
                    (void *)objc_msgSend;
                id context = createProcessContext(
                    self.sceneHandle,
                    NSSelectorFromString(
                        @"_createProcessExecutionContextFromContext:entity:"
                    ),
                    self.applicationContext,
                    self.sceneEntity
                );
                Method launchMethod = class_getInstanceMethod(
                    [self.processManager class],
                    NSSelectorFromString(@"launchProcessWithContext:")
                );
                id (*launchProcess)(id, SEL, id) =
                    (void *)method_getImplementation(launchMethod);
                id returnedContext = context == nil || launchProcess == NULL ?
                    nil : launchProcess(
                        self.processManager,
                        NSSelectorFromString(@"launchProcessWithContext:"),
                        context
                    );
                Class expectedClass = NSClassFromString(
                    @"FBProcessExecutionContext"
                );
                if (returnedContext == nil || expectedClass == Nil ||
                    ![returnedContext isKindOfClass:expectedClass]) {
                    dispatch_async(dispatch_get_main_queue(), ^{
                        __strong typeof(weakSelf) self = weakSelf;
                        if (self != nil &&
                            [self.activeToken isEqualToString:token]) {
                            [self finishWithSession:nil error:
                                MFSceneSessionErrorWithContext(
                                    MFSceneSessionProviderErrorProcessLaunchFailed,
                                    @"The process manager did not return the verified execution context.",
                                    @{
                                        @"producedContextClass":
                                            MFSceneSessionClassName(context),
                                        @"returnedContextClass":
                                            MFSceneSessionClassName(
                                                returnedContext
                                            )
                                    }
                                )];
                        }
                    });
                    return nil;
                }
                self.providerReturnedExecutionContext = returnedContext;
                [self appendEvent:@"process-launch-issued" details:@{
                    @"producedContextClass":
                        MFSceneSessionClassName(context),
                    @"returnedContextClass":
                        MFSceneSessionClassName(returnedContext)
                }];
                return returnedContext;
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
            @"errorDescription": error.localizedDescription ?: @""
        }];
        [self finishWithSession:nil error:error];
        return;
    }

    [self appendEvent:@"verified-owner-launch-chain-ready" details:@{
        @"sceneInputs": sceneInputDetails ?: @{},
        @"launchTransactionClass":
            MFSceneSessionClassName(self.launchTransaction)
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
        if (self.providerReturnedExecutionContext == nil) {
            [self finishWithSession:nil error:MFSceneSessionError(
                MFSceneSessionProviderErrorProcessLaunchFailed,
                @"The process launch completed without the verified returned execution context."
            )];
            return;
        }
        [self appendEvent:@"process-launch-completed" details:@{}];
        [self beginUpdateSceneTransactionWithToken:token];
    } copy];
    @try {
        id launchTransaction = self.launchTransaction;
        void (*setCompletion)(id, SEL, id) = (void *)objc_msgSend;
        setCompletion(
            launchTransaction,
            NSSelectorFromString(@"setCompletionBlock:"),
            launchCompletion
        );
        void (*begin)(id, SEL) = (void *)objc_msgSend;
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

- (void)beginUpdateSceneTransactionWithToken:(NSString *)token {
    if (![self.activeToken isEqualToString:token]) {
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
        MFSceneSessionHasExactMethod(
            updateClass,
            NO,
            @"initWithSceneDefinition:parameters:transitionContext:",
            @"@40@0:8@16@24@32"
        ) &&
        MFSceneSessionHasExactMethod(
            updateClass, NO, @"setCompletionBlock:", @"v24@0:8@?16"
        ) &&
        MFSceneSessionHasExactMethod(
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
            MFSceneSessionClassName(self.updateSceneTransaction)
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
        id scene = MFSceneSessionExactObjectGetter(
            self.sceneHandle, @"sceneIfExists", @"@16@0:8"
        );
        [self appendEvent:@"update-scene-transaction-completed" details:@{
            @"sceneClass": MFSceneSessionClassName(scene),
            @"sceneToken": MFSceneSessionObjectToken(scene)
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
            id immediateScene = MFSceneSessionExactObjectGetter(
                self.sceneHandle, @"sceneIfExists", @"@16@0:8"
            );
            [self appendEvent:@"update-scene-transaction-began" details:@{
                @"immediateSceneClass":
                    MFSceneSessionClassName(immediateScene)
            }];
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
    id identifierValue = MFSceneSessionObjectGetter(scene, @"identifier");
    NSString *sceneIdentifier =
        [identifierValue isKindOfClass:NSString.class] ? identifierValue : nil;
    NSString *requiredPrefix = [NSString stringWithFormat:
        @"sceneID:%@-", MFSceneSessionProviderTargetBundleIdentifier
    ];
    id resolvedScene = MFSceneSessionResolveIdentifier(sceneIdentifier);
    BOOL legacy = NO;
    BOOL identityComplete = sceneIdentifier.length > 0 &&
        [sceneIdentifier hasPrefix:requiredPrefix] &&
        resolvedScene == scene &&
        MFSceneSessionBoolGetter(scene, @"_isLegacy", &legacy) && legacy;
    if (!identityComplete) {
        [self finishWithSession:nil error:MFSceneSessionErrorWithContext(
            MFSceneSessionProviderErrorTargetSceneMismatch,
            @"The update transaction Scene did not match its verified WeChat identity contract.",
            @{
                @"sceneClass": MFSceneSessionClassName(scene),
                @"sceneToken": MFSceneSessionObjectToken(scene),
                @"sceneIdentifier": sceneIdentifier ?: @"",
                @"resolvedSceneToken":
                    MFSceneSessionObjectToken(resolvedScene),
                @"legacy": @(legacy)
            }
        )];
        return;
    }

    id presentationManager = nil;
    id presenter = nil;
    UIView *hostView = nil;
    NSDictionary<NSString *, id> *hostDetails = nil;
    NSError *presentationError = nil;
    if (!MFSceneSessionCreatePresenterHostView(
            scene,
            sceneIdentifier,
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

    [self appendEvent:@"presenter-ready" details:@{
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
    session.sceneIdentifier = sceneIdentifier;
    session.hostDetails = hostDetails ?: @{};
    session.events = [self.events copy];
    session.runtimeContracts = MFSceneSessionRuntimeContracts();
    session.ownerObjects = [ownerObjects copy];
    [self finishWithSession:session error:nil];
}

@end
